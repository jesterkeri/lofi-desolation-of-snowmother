// The bridge between the game and Sui: puts `window.LofiSui` on the page.
//
// Godot calls it through JavaScriptBridge.get_interface("LofiSui"). Everything that takes time takes a callback as its
// last argument, and the callback gets one JSON string:
//     {"ok": true, "data": {...}} or {"ok": false, "error": "daily_limit"}
//
// If this file is missing, broken or not filled in, `window.LofiSui` doesn't exist. The game must then switch
// sign-in off and let everyone play as a guest. There is no pretend wallet in here.

import { isEnokiWallet, registerEnokiWallets } from '@mysten/enoki';
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Transaction } from '@mysten/sui/transactions';
import { formatAddress, normalizeSuiAddress } from '@mysten/sui/utils';
import { getWallets, signTransaction } from '@mysten/wallet-standard';
import { IDS, nodeOf } from './lib/ids.js';
import { profileText } from './lib/profile_text.js';
import { Hall, Run, RunClaimed } from './lib/run_types.js';
import { saveText } from './lib/save_text.js';
import { rememberedAccounts, stillSignedIn } from './session.js';

// Public values, safe in the repo and in the page. Empty = not set up yet. (Where things are on Sui stands in lib/ids.js.)
// NEVER put the Enoki PRIVATE key here. That one lives in Vercel's settings only.
const CONFIG = {
	enokiPublicKey: 'enoki_public_20e027a44371ad75a01fecd97a031cfd', // public by design; empty = no "Google" in the list
	googleClientId: '147520520800-0k875ttupm7tk9rhot939h9pugjr4m79.apps.googleusercontent.com', // public by design; every player's address is made from it, so never change it
};

const chain = `sui:${IDS.network}`;
let client;
let connection = null; // { wallet, account, stopListening }

/** An error whose code the game knows how to put into words. */
class BridgeError extends Error {
	constructor(code) {
		super(code);
		this.code = code;
	}
}

// --- Wallets ------------------------------------------------------------------------------------------------------

const walletId = (wallet) => wallet.id ?? wallet.name;

function usableWallets() {
	return getWallets()
		.get()
		.filter(
			({ chains, features }) =>
				chains.includes(chain) &&
				'standard:connect' in features &&
				('sui:signTransaction' in features || 'sui:signTransactionBlock' in features),
		);
}

function registerGoogle() {
	if (!CONFIG.enokiPublicKey || !CONFIG.googleClientId || IDS.network === 'localnet') return; // (Enoki doesn't know the network on somebody's own computer)
	registerEnokiWallets({
		clients: [client],
		getCurrentNetwork: () => IDS.network,
		apiKey: CONFIG.enokiPublicKey,
		providers: {
			google: {
				clientId: CONFIG.googleClientId,
				// A blank page. Left out, the popup would come back to the game and load all of it again.
				redirectUrl: `${window.location.origin}/auth.html`,
			},
		},
	});
}

function setConnection(wallet, accounts) {
	const account = accounts.find((a) => a.chains.includes(chain));
	if (!account) throw new BridgeError('wrong_network');
	connection?.stopListening();
	const stopListening =
		wallet.features['standard:events']?.on('change', ({ accounts: now }) => {
			if (!now || connection?.wallet !== wallet) return;
			// Another account in the same wallet, or the wallet signed us out.
			const next = now.find((a) => a.address === connection.account.address) ?? now.find((a) => a.chains.includes(chain));
			if (next) connection.account = next;
			else disconnect();
		}) ?? (() => {});
	connection = { wallet, account, stopListening };
}

function disconnect() {
	const old = connection;
	connection = null;
	old?.stopListening();
	return old;
}

/** After a refresh: a player who signed in with Google is still signed in, until it runs out (a day or two). */
async function remember() {
	for (const wallet of usableWallets().filter(isEnokiWallet)) {
		const accounts = await rememberedAccounts(wallet);
		if (connection) return; // signed in by hand meanwhile
		if (accounts.length > 0) {
			setConnection(wallet, accounts);
			// (somebody who signed in before the game kept saves, or whose browser has lost the cookie)
			for (let i = 0; i < 120 && !window.LofiSave; i += 1) await new Promise((ok) => setTimeout(ok, 500));
			return keepGame();
		}
	}
}

const address = () => (connection ? normalizeSuiAddress(connection.account.address) : '');

const who = () => ({ address: address(), short: formatAddress(address()), wallet: walletId(connection.wallet) });

// --- Our own server ------------------------------------------------------------------------------------------------

const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));

async function ask(method, path, body, patience = 20_000, failed = 'failed') {
	let response;
	try {
		response = await fetch(path, {
			method,
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify(body),
			signal: AbortSignal.timeout?.(patience), // (older Safaris don't have it)
		});
	} catch {
		throw new BridgeError('offline');
	}
	const answer = await response.json().catch(() => null);
	if (!response.ok || !answer) throw new BridgeError(typeof answer?.error === 'string' ? answer.error : failed);
	return answer;
}

async function mustStillBeSignedIn(wallet) {
	if (!isEnokiWallet(wallet) || (await stillSignedIn(wallet))) return;
	disconnect();
	throw new BridgeError('not_signed_in');
}

// --- A run of survival, written to Sui while it is played (lib/runs.js) -------------------------------------------------------------

/** Trying again would be no use after these. */
const LOST = ['no_ticket', 'bad_ticket', 'old_ticket', 'bad_run', 'run_refused', 'not_set_up'];

/**
 * One run, from its beginning to its end. The game says what happens and goes on at once. Everything here waits its turn: first Sui has to know the run, then it hears of the waves, one
 * after the other. On a bad line they pile up and go out together later. The game never waits for any of it.
 */
class Recorder {
	constructor(mode, level) {
		this.mode = mode;
		this.level = level;
		this.waves = []; // all that the game has told so far: { fallen, slams, ms }
		this.told = 0; // so many of them Sui knows
		this.ended = false; // Lofi has fallen in the last one
		this.closed = false; // and Sui knows that, too
		this.lost = ''; // why it can't be ranked: one of LOST
		this.busy = null;
		this.go();
	}

	/** Goes on with whatever there is to tell. */
	go() {
		this.busy ??= this.work().finally(() => (this.busy = null));
		return this.busy;
	}

	wave(wave, over) {
		if (this.ended) return;
		this.waves.push(wave);
		this.ended = over;
		this.go();
	}

	async work() {
		if (!this.ticket && !this.lost) await this.open();
		for (let tries = 0; !this.lost && this.told < this.waves.length; ) {
			const next = this.waves.slice(this.told, this.told + 40);
			// On a slow line the run was opened late, and to Sui it looks longer than it can be. Then as much time has to pass first.
			await sleep(Math.min(Math.max(next.at(-1).ms - (performance.now() - this.came) - 500, 0), 30_000));
			try {
				const over = this.ended && this.told + next.length === this.waves.length;
				const is = await ask('PUT', '/api/run', { ticket: this.ticket, first: this.told + 1, waves: next, over });
				Object.assign(this, { told: is.told, closed: is.over, score: is.score });
				tries = 0;
			} catch (error) {
				if (LOST.includes(error.code)) this.lost = error.code;
				else if ((tries += 1) > 4 && this.ended) return; // the player may try once more
				else await sleep(error.code === 'too_early' ? 1500 : Math.min(2000 * 2 ** (tries - 1), 20_000));
			}
		}
	}

	/** Without a connection it is tried twice more in the next seconds. After that this run can't be ranked, and nothing else happens. */
	async open() {
		for (const pause of [0, 3000, 6000]) {
			if (pause) await sleep(pause);
			try {
				const { ticket, run, number } = await ask('POST', '/api/run', { mode: this.mode, level: this.level }, 12_000);
				Object.assign(this, { ticket, id: run, number, came: performance.now() });
				return;
			} catch (error) {
				console.info('LofiSui: this run is not on Sui yet,', error.code);
				if (error.code === 'not_set_up') break;
			}
		}
		this.lost = 'no_ticket';
	}

	/** Waits until Sui knows that it is over. */
	async over(patience = 60_000) {
		const until = performance.now() + patience;
		while (!this.closed && !this.lost && performance.now() < until) {
			const working = this.go();
			await Promise.race([working, sleep(until - performance.now())]);
			if (!this.closed && !this.lost && !this.busy) break; // it has given up for now
		}
		if (this.lost) throw new BridgeError(this.lost);
		if (!this.closed) throw new BridgeError('offline');
	}
}

let run = null; // the one that is played now, or the last one

/**
 * Checks that what the server sent is one `claim` from this player and nothing else, before anyone signs it. It matters most for Google players: Enoki signs without showing them
 * anything.
 */
function checkCall(bytes, player) {
	const { sender, commands } = Transaction.from(bytes).getData();
	const call = commands.length === 1 ? commands[0].MoveCall : null;
	const ours =
		call && normalizeSuiAddress(sender) === player && normalizeSuiAddress(call.package) === normalizeSuiAddress(IDS.package) && call.module === 'runs' && call.function === 'claim';
	if (!ours) throw new BridgeError('unexpected_transaction');
}

const read = async (type, id) => type.parse((await client.getObject({ objectId: id, include: { content: true } })).object.content);

/**
 * The player's last run takes its place on its leaderboard. They sign for it: with Google they notice nothing. A wallet asks them something, so it only may when they have just pressed
 * a button. Nothing is sent for a run that isn't their best.
 */
async function rankRun(pressed) {
	const mine = run;
	if (!mine) throw new BridgeError('no_ticket');
	if (mine.lost) throw new BridgeError(mine.lost);
	if (!connection) throw new BridgeError('sign_in');
	const { wallet, account } = connection;
	const player = address();
	if (!pressed && !isEnokiWallet(wallet)) throw new BridgeError('prove');
	await mustStillBeSignedIn(wallet);
	await mine.over();

	const worth = (it) => (mine.mode === 'hunt' ? it.time_ms : it.score);
	const place = (hall) => hall[mine.mode].findIndex((p) => normalizeSuiAddress(p.player) === player);
	const answer = (hall) => ({ rank: place(hall) + 1, best: hall[mine.mode][place(hall)]?.run === mine.id, run: mine.id, number: mine.number });
	const hall = await read(Hall, IDS.hall);
	const old = hall[mine.mode][place(hall)];
	if (old && worth(old) >= worth({ score: mine.score, time_ms: mine.waves.at(-1).ms })) return answer(hall);

	try {
		const { bytes, digest } = await ask('POST', '/api/sponsor', { ticket: mine.ticket, address: player }, 30_000, 'sponsor_failed');
		checkCall(bytes, player);
		const signed = await signTransaction(wallet, { account, chain, transaction: { toJSON: async () => bytes } });
		// Enoki holds these exact bytes. A wallet that changes them makes a signature that doesn't fit.
		if (signed.bytes !== bytes) throw new BridgeError('wallet_changed_transaction');
		await ask('POST', '/api/execute', { digest, signature: signed.signature }, 30_000, 'sponsor_failed');
		const result = await client.waitForTransaction({ digest, include: { events: true } });
		const event = result.Transaction?.events.find((e) => e.eventType.endsWith('::runs::RunClaimed'));
		if (!event) throw new BridgeError('run_refused');
		const { rank } = RunClaimed.parse(event.bcs);
		return { rank, best: rank > 0, run: mine.id, number: mine.number };
	} catch (error) {
		// An answer can get lost on its way. If the run is theirs by now, all is well.
		const is = await read(Run, mine.id).catch(() => null);
		if (is?.player && normalizeSuiAddress(is.player) === player) return answer(await read(Hall, IDS.hall));
		throw error;
	}
}

// --- Profiles: a name and a picture, kept by our own server (lib/profiles.js) ----------------------------------------

/** { address: { name, face, yeti? } }. The board must never wait long for names, or fail without them. */
async function profilesOf(addresses) {
	const wanted = [...new Set(addresses)].filter(Boolean).sort();
	if (!wanted.length) return {};
	try {
		const response = await fetch(`/api/profile?of=${wanted.join(',')}`, { signal: AbortSignal.timeout(5000) });
		if (response.ok) return (await response.json()).profiles ?? {};
	} catch {
		// addresses it is, then
	}
	return null;
}

async function myProfile() {
	if (!connection) throw new BridgeError('not_signed_in');
	const me = address();
	const found = await profilesOf([me]);
	if (!found) throw new BridgeError('offline');
	return { name: '', face: -1, ...found[me] };
}

async function saveProfile(name, face, yeti) {
	if (!connection) throw new BridgeError('not_signed_in');
	const { wallet, account } = connection;
	const player = address();
	await mustStillBeSignedIn(wallet);
	const sign = wallet.features['sui:signPersonalMessage'];
	if (!sign) throw new BridgeError('wallet_cannot_sign');
	const at = Date.now();
	const text = profileText({ address: player, name, face, yeti, at });
	const { signature } = await sign.signPersonalMessage({ account, chain, message: new TextEncoder().encode(text) });
	return ask('POST', '/api/profile', { address: player, name, face, ...(yeti && { yeti }), at, signature });
}

// --- Mystic Yetis as faces (lib/yetis.js) ----------------------------------------------------------------------------------------

/**
 * Which ones lie in the player's wallet: { yetis: [{ n, key }], frozen, more }. Our server looks them up on Sui mainnet, where the wallet has the same address. The player isn't asked
 * for anything. A Google account has an address that was made for this game, so there is nothing to look for.
 */
async function myYetis() {
	if (!connection) throw new BridgeError('not_signed_in');
	if (isEnokiWallet(connection.wallet)) return { yetis: [], frozen: 0, more: 0 };
	let response;
	try {
		response = await fetch(`/api/yetis?of=${address()}`, { signal: AbortSignal.timeout?.(20_000) });
	} catch {
		throw new BridgeError('offline');
	}
	const answer = await response.json().catch(() => null);
	if (!response.ok || !answer) throw new BridgeError(typeof answer?.error === 'string' ? answer.error : 'failed');
	return answer;
}

/** The small picture that belongs to a key, as base64. The first time our server has to make it, and that can take half a minute. The game shows another face for so long. */
async function yetiPicture(key) {
	for (const pause of [0, 5000, 20_000]) {
		if (pause) await sleep(pause);
		const response = await fetch(`/api/yeti?of=${encodeURIComponent(key)}`).catch(() => null);
		if (response?.ok) {
			const bytes = new Uint8Array(await response.arrayBuffer());
			return { picture: btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join('')) };
		}
		if (response?.status === 404) break; // it isn't one of ours, so asking again is no use
	}
	throw new BridgeError('no_picture');
}

// --- The saved game goes with the profile (lib/saves.js; what happens with it on the page../tools/web/index.save.js) ------------

/**
 * The player signs once in this browser that it is theirs. A wallet asks them, Google doesn't. After that a cookie knows it, also when the sign-in itself has run out.
 * again = that cookie has gone missing, so they do it once more.
 */
async function keepGame(again = false) {
	if (!connection) throw new BridgeError('not_signed_in');
	const save = window.LofiSave;
	const { wallet, account } = connection;
	const player = address();
	if (!save?.server() || (save.whose() === player && !again)) return {};
	await mustStillBeSignedIn(wallet);
	const sign = wallet.features['sui:signPersonalMessage'];
	if (!sign) throw new BridgeError('wallet_cannot_sign');
	const at = save.time();
	const { signature } = await sign.signPersonalMessage({ account, chain, message: new TextEncoder().encode(saveText({ address: player, at })) });
	try {
		await save.signIn({ address: player, at, signature });
	} catch (error) {
		throw new BridgeError(typeof error?.code === 'string' ? error.code : 'offline'); // (one that took too long has a number there)
	}
	return {};
}

// --- Reading the leaderboards ---------------------------------------------------------------------------------------

const SHOWN = 20;

/** One of the two, straight from Sui: the first of it, and the player's own row however far down it is. Names and pictures come from our server, and nothing waits long for them. */
async function readBoard(mode) {
	const me = address();
	const all = (await read(Hall, IDS.hall))[mode].map((p, i) => ({ ...p, rank: i + 1, player: normalizeSuiAddress(p.player) }));
	const own = all.find((p) => p.player === me);
	const shown = all.slice(0, SHOWN);
	const profiles = (await profilesOf([...shown, own].filter(Boolean).map((p) => p.player))) ?? {};
	const row = (p) => ({
		rank: p.rank,
		name: profiles[p.player]?.name ?? '',
		face: profiles[p.player]?.face ?? -1,
		yeti: profiles[p.player]?.yeti ?? '',
		address: p.player,
		short: formatAddress(p.player),
		you: p.player === me,
		score: p.score,
		wave: p.wave,
		kills: p.kills,
		ms: p.time_ms,
		level: p.level,
		run: p.run,
	});
	return { entries: shown.map(row), you: own ? row(own) : null };
}

// --- What the game sees -------------------------------------------------------------------------------------------

function errorCode(error) {
	if (error instanceof BridgeError) return error.code;
	const message = String(error?.message ?? error).toLowerCase();
	if (message.includes('failed to open popup')) return 'popup_blocked';
	// "missing id token" is what Enoki says when the player answers no on Google's page.
	if (/popup closed|missing id token|reject|denied|cancel/.test(message)) return 'cancelled';
	return 'failed';
}

/** Runs `work` straight away and hands the result to the game as JSON text. */
function reply(callback, work) {
	(async () => work())()
		.then(
			(data) => ({ ok: true, data }),
			(error) => {
				const code = errorCode(error);
				if (code === 'no_picture') console.info('LofiSui: a yeti without its picture for now');
				else if (!['sign_in', 'prove', 'no_ticket'].includes(code)) console.error('LofiSui:', error); // (those only tell the player something)
				return { ok: false, error: code };
			},
		)
		.then((answer) => callback(JSON.stringify(answer)));
}

const api = {
	/** JSON text: [{ id, name, google }]. Google comes first. */
	listWallets() {
		const list = usableWallets().map((wallet) => ({
			id: walletId(wallet),
			name: wallet.name,
			google: isEnokiWallet(wallet),
		}));
		return JSON.stringify(list.sort((a, b) => Number(b.google) - Number(a.google)));
	},

	/** Opens the wallet or the Google window. Data: { address, short, wallet }. */
	signIn(id, callback) {
		reply(callback, async () => {
			const wallet = usableWallets().find((w) => walletId(w) === id);
			if (!wallet) throw new BridgeError('wallet_not_found');
			// Nothing slow may come before this line: browsers only open a window right after a tap.
			const { accounts } = await wallet.features['standard:connect'].connect();
			setConnection(wallet, accounts);
			return who();
		});
	},

	signOut(callback) {
		reply(callback, async () => {
			const old = disconnect();
			// (the saved game stays in this browser, and the profile's own copy on the server)
			await window.LofiSave?.signOut().catch((error) => console.warn('LofiSui:', error));
			await old?.wallet.features['standard:disconnect']?.disconnect();
			return {};
		});
	},

	/** The saved game goes with the profile from now on, and one played elsewhere comes here. A wallet asks the player, Google doesn't. Data: {}. */
	keepGame(callback) {
		reply(callback, keepGame);
	},

	/** The signed-in address, or "" for a guest. */
	address,

	/** Survival begins: mode = 'canyon' or 'hunt', level = Lofi's. Nobody waits for this one, so it has no callback. */
	runBegins(mode, level) {
		run = new Recorder(String(mode), Number(level));
	},

	/** A wave is over: how many of each kind have fallen (JSON text, in the order of KINDS in lib/run_types.js), how many of them to the slam, and the run's clock. over = Lofi fell in it. */
	runWave(fallen, slams, ms, over) {
		run?.wave({ fallen: JSON.parse(fallen), slams: Number(slams), ms: Number(ms) }, Boolean(over));
	},

	/** What has become of the last run, as JSON text: { number, id, waves, told, closed, lost }. number 0 and id "" = Sui doesn't know it yet. lost = why it can't be ranked, "" = it can. */
	runState: () => JSON.stringify(run ? { number: run.number ?? 0, id: run.id ?? '', waves: run.waves.length, told: run.told, closed: run.closed, lost: run.lost } : { number: 0, id: '', waves: 0, told: 0, closed: false, lost: 'no_ticket' }),

	/**
	 * The last run is over and wants its place. pressed = the player has just asked for this, so their wallet may ask them to sign. May be asked again.
	 * Data: { rank, best, run, number }: their place with their best run (0 = not among the best 100), and whether this one is their best.
	 */
	rankRun(pressed, callback) {
		reply(callback, () => rankRun(Boolean(pressed)));
	},

	/** The signed-in player's own. Data: { name, face, yeti? }, with name "" when there is none yet. yeti = the key to the picture of their Mystic Yeti, when they have chosen one. */
	myProfile(callback) {
		reply(callback, myProfile);
	},

	/** The player signs it; a wallet asks them, Google doesn't. yeti = the number of their Mystic Yeti, 0 = none. Data: { name, face, yeti? } as saved. */
	saveProfile(name, face, yeti, callback) {
		reply(callback, () => saveProfile(String(name), Number(face), Number(yeti)));
	},

	/** The player's Mystic Yetis. Data: { yetis: [{ n, key }], frozen, more }. */
	myYetis(callback) {
		reply(callback, myYetis);
	},

	/** The picture that belongs to a key. Data: { picture } as base64 of a WebP. */
	yetiPicture(key, callback) {
		reply(callback, () => yetiPicture(String(key)));
	},

	/** mode = 'canyon' or 'hunt'. Works for guests too. Data: { entries: [{ rank, name, face, yeti, address, short, you, score, wave, kills, ms, level, run }], you }; `you` = the player's own row, however far down, or null. */
	readBoard(mode, callback) {
		reply(callback, () => readBoard(mode === 'hunt' ? 'hunt' : 'canyon'));
	},
};

function start() {
	if (!IDS.package || !IDS.hall) {
		console.warn('LofiSui: not set up, so sign-in and the leaderboard are off.');
		return;
	}
	if (/private/i.test(CONFIG.enokiPublicKey)) {
		console.error('LofiSui: that is a PRIVATE Enoki key. Take it out and make a new one in the Portal.');
		return;
	}
	client = new SuiGrpcClient({ network: IDS.network, baseUrl: nodeOf(IDS) });
	getWallets(); // from now on wallets can report themselves
	registerGoogle();
	window.LofiSui = Object.freeze(api);
	remember().catch((error) => console.warn('LofiSui: could not look for an earlier sign-in', error));
}

start();
