// The bridge between the game and Sui: puts `window.LofiSui` on the page.
//
// Godot calls it through JavaScriptBridge.get_interface("LofiSui"). Everything that takes time takes a callback as its
// last argument, and the callback gets one JSON string:
//     {"ok": true, "data": {...}} or {"ok": false, "error": "daily_limit"}
//
// If this file is missing, broken or not filled in, `window.LofiSui` doesn't exist. The game must then switch
// sign-in off and let everyone play as a guest. There is no pretend wallet in here.

import { isEnokiWallet, registerEnokiWallets } from '@mysten/enoki';
import { bcs } from '@mysten/sui/bcs';
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Transaction } from '@mysten/sui/transactions';
import { formatAddress, normalizeSuiAddress } from '@mysten/sui/utils';
import { getWallets, signTransaction } from '@mysten/wallet-standard';
import { profileText } from './lib/profile_text.js';
import { saveText } from './lib/save_text.js';
import { rememberedAccounts, stillSignedIn } from './session.js';

// Public values, safe in the repo and in the page. Empty = not set up yet.
// NEVER put the Enoki PRIVATE key here. That one lives in Vercel's settings only.
const CONFIG = {
	network: 'testnet',
	packageId: '0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14',
	boardId: '0x4bbf4e7ba93fe11a2979052853370e99842de143e5eb6a278e7e29214fe8aa49',
	enokiPublicKey: 'enoki_public_20e027a44371ad75a01fecd97a031cfd', // public by design; empty = no "Google" in the list
	googleClientId: '147520520800-0k875ttupm7tk9rhot939h9pugjr4m79.apps.googleusercontent.com', // public by design; every player's address is made from it, so never change it
};

const NODES = {
	testnet: 'https://fullnode.testnet.sui.io:443',
	mainnet: 'https://fullnode.mainnet.sui.io:443',
};

const chain = `sui:${CONFIG.network}`;
let client;
let connection = null; // { wallet, account, stopListening }

/** An error whose code the game knows how to put into words. */
class BridgeError extends Error {
	constructor(code) {
		super(code);
		this.code = code;
	}
}

// --- The board, as the contract stores it (move/sources/leaderboard.move) -----------------------------------------

const Entry = bcs.struct('Entry', {
	player: bcs.Address,
	score: bcs.u64(),
	waves: bcs.u64(),
	kills: bcs.u64(),
	time_ms: bcs.u64(),
	submitted_at_ms: bcs.u64(),
});

const Leaderboard = bcs.struct('Leaderboard', {
	id: bcs.Address,
	version: bcs.u64(),
	entries: bcs.vector(Entry),
});

const ScoreSubmitted = bcs.struct('ScoreSubmitted', {
	board: bcs.Address,
	player: bcs.Address,
	score: bcs.u64(),
	waves: bcs.u64(),
	kills: bcs.u64(),
	time_ms: bcs.u64(),
	submitted_at_ms: bcs.u64(),
	rank: bcs.u64(),
});

/** u64 comes as text. The contract doesn't limit the time, so a silly number must not break the page. */
const number = (text) => Math.min(Number(text), Number.MAX_SAFE_INTEGER);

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
	if (!CONFIG.enokiPublicKey || !CONFIG.googleClientId) return;
	registerEnokiWallets({
		clients: [client],
		getCurrentNetwork: () => CONFIG.network,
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

// --- Submitting ---------------------------------------------------------------------------------------------------

async function post(path, body) {
	let response;
	try {
		response = await fetch(path, {
			method: 'POST',
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify(body),
		});
	} catch {
		throw new BridgeError('offline');
	}
	const answer = await response.json().catch(() => null);
	if (!response.ok) throw new BridgeError(typeof answer?.error === 'string' ? answer.error : 'sponsor_failed');
	return answer;
}

/**
 * Checks that what the server sent is one submit_score call from this player, before anyone signs it. It matters most
 * for Google players: Enoki signs without showing them anything.
 */
function checkCall(bytes, player) {
	const { sender, commands } = Transaction.from(bytes).getData();
	const call = commands.length === 1 ? commands[0].MoveCall : null;
	const ours =
		call &&
		normalizeSuiAddress(sender) === player &&
		normalizeSuiAddress(call.package) === normalizeSuiAddress(CONFIG.packageId) &&
		call.module === 'leaderboard' &&
		call.function === 'submit_score';
	if (!ours) throw new BridgeError('unexpected_transaction');
}

async function mustStillBeSignedIn(wallet) {
	if (!isEnokiWallet(wallet) || (await stillSignedIn(wallet))) return;
	disconnect();
	throw new BridgeError('not_signed_in');
}

async function submitScore({ score, waves, kills, timeMs }) {
	if (!connection) throw new BridgeError('not_signed_in');
	const { wallet, account } = connection;
	const player = address();
	await mustStillBeSignedIn(wallet);

	const { bytes, digest } = await post('/api/sponsor', { address: player, score, waves, kills, timeMs });
	checkCall(bytes, player);
	const signed = await signTransaction(wallet, { account, chain, transaction: { toJSON: async () => bytes } });
	// Enoki holds these exact bytes. A wallet that changes them makes a signature that doesn't fit.
	if (signed.bytes !== bytes) throw new BridgeError('wallet_changed_transaction');
	await post('/api/execute', { digest, signature: signed.signature });

	const result = await client.waitForTransaction({ digest, include: { events: true } });
	const transaction = result.Transaction ?? result.FailedTransaction;
	if (!transaction.status.success) {
		console.error('LofiSui: the contract refused the run', transaction.status.error);
		throw new BridgeError('run_refused');
	}
	const event = transaction.events.find((e) => e.eventType.endsWith('::leaderboard::ScoreSubmitted'));
	return { digest, rank: event ? number(ScoreSubmitted.parse(event.bcs).rank) : 0 };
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
	return post('/api/profile', { address: player, name, face, ...(yeti && { yeti }), at, signature });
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

// --- The hunt's ranking, on our own server (lib/hunts.js) -------------------------------------------------------------------------

const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
let hunt = null; // the hunt that runs now, or the last one: a promise of { ticket, came }, or of null when there was no connection

async function askHunt(method, body, patience = 12_000) {
	let response;
	try {
		response = await fetch('/api/save/hunt', {
			method,
			signal: AbortSignal.timeout?.(patience), // (older Safaris don't have it)
			...(body && { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }),
		});
	} catch {
		throw new BridgeError('offline');
	}
	const answer = await response.json().catch(() => null);
	if (!response.ok || !answer) throw new BridgeError(typeof answer?.error === 'string' ? answer.error : 'failed');
	return answer;
}

/**
 * The server notes when a hunt began, so that nobody can send one that is longer than it really was. The game doesn't wait for this. Without a connection it is tried twice more in the
 * next seconds. After that this hunt can't be ranked, and nothing else happens.
 */
async function askForTicket() {
	for (const pause of [0, 3000, 6000]) {
		if (pause) await sleep(pause);
		try {
			const { ticket } = await askHunt('POST', { begin: true }, 6000);
			return { ticket, came: performance.now() };
		} catch (error) {
			console.info('LofiSui: no ticket for this hunt yet,', error.code);
		}
	}
	return null;
}

/**
 * Whose hunt is it? The server asks the cookie that keepGame brings. Somebody who has signed in here but not for the saved game does that now: with Google they notice nothing. A wallet
 * asks them something, so it only may when they have just pressed a button.
 */
async function proveWhose(pressed, again) {
	const known = window.LofiSave?.whose() ?? '';
	if (!connection) {
		if (known.startsWith('0x') && !again) return; // the sign-in has run out, but this browser has signed once
		throw new BridgeError('sign_in');
	}
	if (known === address() && !again) return;
	if (!pressed && !isEnokiWallet(connection.wallet)) throw new BridgeError('prove');
	await keepGame(again);
}

async function sendHunt({ ms, kills, level, pressed }) {
	const began = await hunt;
	if (!began) throw new BridgeError('no_ticket');
	for (let again = false; ; again = true) {
		await proveWhose(pressed, again);
		// On a slow line the ticket came late, and to the server the hunt looks longer than it can be. Then as much time has to pass first. (No ticket comes later than this.)
		const missing = ms - (performance.now() - began.came) - 1000;
		if (missing > 0 && missing < 30_000) await sleep(missing);
		try {
			return huntRows(await askHunt('PUT', { ticket: began.ticket, ms, kills, level }));
		} catch (error) {
			if (error.code !== 'sign_in' || again) throw error; // (else the cookie has gone missing, and this page didn't know)
		}
	}
}

const readHunts = async () => huntRows(await askHunt('GET'));

/** The server's rows, with what the game shows of an address. `you` also marks the player's own row in the list. */
function huntRows({ entries, you, ...more }) {
	const me = address() || you?.address;
	const row = (entry) => ({ ...entry, short: formatAddress(entry.address), you: entry.address === me });
	return { ...more, entries: entries.map(row), you: you && you.address === me ? row(you) : null };
}

// --- Reading ------------------------------------------------------------------------------------------------------

async function readLeaderboard() {
	const { object } = await client.getObject({ objectId: CONFIG.boardId, include: { content: true } });
	const me = address();
	const { entries } = Leaderboard.parse(object.content);
	const profiles = (await profilesOf(entries.map((entry) => entry.player))) ?? {};
	return {
		entries: entries.map((entry, i) => ({
			rank: i + 1,
			name: profiles[entry.player]?.name ?? '',
			face: profiles[entry.player]?.face ?? -1,
			yeti: profiles[entry.player]?.yeti ?? '',
			player: entry.player,
			short: formatAddress(entry.player),
			you: entry.player === me,
			score: number(entry.score),
			waves: number(entry.waves),
			kills: number(entry.kills),
			timeMs: number(entry.time_ms),
			submittedAtMs: number(entry.submitted_at_ms),
		})),
	};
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
				else if (code !== 'sign_in' && code !== 'prove') console.error('LofiSui:', error); // (those two only ask the player for something)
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

	/** `waves` = waves CLEARED. Data: { digest, rank }; rank 0 = it didn't get on the board. */
	submitScore(score, waves, kills, timeMs, callback) {
		reply(callback, () => submitScore({ score, waves, kills, timeMs }));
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

	/** Works for guests too. Data: { entries: [{ rank, name, face, yeti, player, short, you, score, waves, kills, timeMs, submittedAtMs }] }. */
	readLeaderboard(callback) {
		reply(callback, readLeaderboard);
	},

	/** A hunt begins. Nobody waits for this one, so it has no callback. */
	huntBegins() {
		hunt = askForTicket();
	},

	/**
	 * The hunt that began last is over. pressed = the player has just asked for this, so their wallet may ask them to sign. The same hunt may be sent again.
	 * Data: { rank, best, entries, you }: their place with their best hunt (0 = not among the best 500), whether this one is their best, and the rest as in readHunts.
	 */
	sendHunt(ms, kills, level, pressed, callback) {
		reply(callback, () => sendHunt({ ms, kills, level, pressed }));
	},

	/** Works for guests too. Data: { entries: [{ rank, name, face, yeti?, address, short, you, ms, wave, kills, level }], you }; `you` = the player's own row, however far down, or null. */
	readHunts(callback) {
		reply(callback, readHunts);
	},
};

function start() {
	if (!NODES[CONFIG.network] || !CONFIG.packageId || !CONFIG.boardId) {
		console.warn('LofiSui: not set up, so sign-in and the leaderboard are off.');
		return;
	}
	if (/private/i.test(CONFIG.enokiPublicKey)) {
		console.error('LofiSui: that is a PRIVATE Enoki key. Take it out and make a new one in the Portal.');
		return;
	}
	client = new SuiGrpcClient({ network: CONFIG.network, baseUrl: NODES[CONFIG.network] });
	getWallets(); // from now on wallets can report themselves
	registerGoogle();
	window.LofiSui = Object.freeze(api);
	remember().catch((error) => console.warn('LofiSui: could not look for an earlier sign-in', error));
}

start();
