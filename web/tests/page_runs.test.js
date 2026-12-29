// What the page does while somebody plays survival: our real bridge (sui_bridge.js), run as a browser runs it, against our real rules (lib/runs.js) and a stand-in for Sui
// (fake_sui.js). Google and wallets, a slow line and none at all. Time goes by only when a test says so. node --test tests/page_runs.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';
import { Transaction } from '@mysten/sui/transactions';
import { toBase64 } from '@mysten/sui/utils';
import { build } from 'esbuild';

import { refusal } from '../lib/chain.js';
import { claimRun, openRun, tellRun } from '../lib/runs.js';
import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { execute } from '../lib/server.js';
import { FAKE_IDS, fakeSui } from './fake_sui.js';
import { fakeStore } from './fake_store.js';

const SAVES = readFileSync(new URL('../../tools/web/index.save.js', import.meta.url), 'utf8');
const { outputFiles: [{ text: BRIDGE }] } = await build({
	entryPoints: [fileURLToPath(new URL('../sui_bridge.js', import.meta.url))],
	bundle: true,
	format: 'iife',
	target: 'es2022',
	write: false,
	alias: { '@mysten/sui/grpc': fileURLToPath(new URL('./stub_grpc.js', import.meta.url)) },
	plugins: [{ name: 'other-ids', setup: (it) => it.onLoad({ filter: /lib[\\/]ids\.js$/ }, () => ({ contents: `export const IDS = ${JSON.stringify(FAKE_IDS)}; export const nodeOf = () => '';` })) }],
});
const NOON = Date.UTC(2026, 11, 26, 12);
const SECOND = 1000;
const MINUTE = 60_000;
const HOUR = 3_600_000;
const ENV = { KV_REST_API_URL: 'https://store.test', KV_REST_API_TOKEN: 'only-a-test-value-1111', ENOKI_PRIVATE_KEY: 'only-a-test-value-2222' };
const API = {
	'GET /api/save': readSave, 'PUT /api/save': writeSave, 'POST /api/save': login, 'DELETE /api/save': logout,
	'POST /api/run': openRun, 'PUT /api/run': tellRun, 'POST /api/sponsor': claimRun, 'POST /api/execute': execute,
};
const verify = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();
const ADA = ada.toSuiAddress();

let world;
beforeEach(() => {
	world = { store: fakeStore(), sui: fakeSui({ now: () => world.now }), now: NOON, timers: [] };
	console.log = console.error = () => {};
});

const settle = async () => {
	for (let i = 0; i < 25; i += 1) await new Promise((ok) => setImmediate(ok));
};
const after = (f, ms = 0, every = 0) => {
	const timer = { f, at: world.now + Math.max(ms, 0), every };
	world.timers.push(timer);
	return timer;
};
const stopTimer = (timer) => void (world.timers = world.timers.filter((t) => t !== timer));
const wait = (ms) => new Promise((ok) => after(ok, ms));
/** So much time goes by, and everything happens that was to happen in it. */
async function pass(ms) {
	const end = world.now + ms;
	for (;;) {
		await settle();
		const [next] = world.timers.filter((t) => t.at <= end).sort((a, b) => a.at - b.at);
		if (!next) break;
		world.now = next.at;
		if (next.every) next.at += next.every;
		else stopTimer(next);
		next.f();
	}
	world.now = end;
}

/** A wallet with a key of its own. Google's looks like Enoki's: it signs without a question, for as long as the sign-in is good. */
function wallet(name, pair, google = false) {
	const account = { address: pair.toSuiAddress(), publicKey: pair.getPublicKey().toRawBytes(), chains: ['sui:testnet'], features: ['sui:signPersonalMessage', 'sui:signTransaction'] };
	const self = {
		signed: [], // the texts it was asked to sign
		sent: 0, // the transactions it has signed
		changes: false, // it signs something else than it was given
		says: null, // an error, when the player says no
		until: 0, // Google: how long the sign-in is good for
		version: '1.0.0',
		name,
		icon: 'data:image/svg+xml;base64,PHN2Zy8+',
		chains: account.chains,
		accounts: [account],
		features: {
			'standard:connect': {
				version: '1.0.0',
				async connect({ silent } = {}) {
					if (!silent) self.until = world.now + 24 * HOUR;
					return { accounts: silent && !self.until ? [] : [account] };
				},
			},
			'standard:disconnect': { version: '1.0.0', disconnect: async () => void (self.until = 0) },
			'standard:events': { version: '1.0.0', on: () => () => {} },
			'sui:signTransaction': {
				version: '2.0.0',
				async signTransaction({ transaction }) {
					if (self.says) throw new Error(self.says);
					const tx = Transaction.from(await transaction.toJSON());
					if (self.changes) tx.setGasBudget(1);
					const bytes = await tx.build();
					self.sent += 1;
					return { bytes: toBase64(bytes), signature: (await pair.signTransaction(bytes)).signature };
				},
			},
			'sui:signPersonalMessage': {
				version: '1.1.0',
				async signPersonalMessage({ message }) {
					self.signed.push(new TextDecoder().decode(message));
					if (self.says) throw new Error(self.says);
					return pair.signPersonalMessage(message);
				},
			},
			...(google && {
				'enoki:getMetadata': { version: '1.0.0', getMetadata: () => ({ provider: 'google' }) },
				'enoki:getSession': { version: '1.0.0', getSession: async () => (self.until ? { jwt: 'x', expiresAt: self.until } : null) },
			}),
		},
	};
	return self;
}

/** One browser. The page in it is loaded with open(). */
function browser(...wallets) {
	const self = {
		stored: {},
		cookie: '',
		asked: [], // every question to our server
		problems: [], // what the page has written into the console
		line: null, // a test may slow the line down, or cut it: async (what, way)
		page: null,
		async open() {
			const events = new EventTarget();
			const window = {
				__sui: world.sui.node,
				console: { log() {}, info() {}, warn() {}, error: (...all) => self.problems.push(all.map(String).join(' ')) },
				addEventListener: events.addEventListener.bind(events),
				removeEventListener: events.removeEventListener.bind(events),
				dispatchEvent: events.dispatchEvent.bind(events),
				location: { origin: 'https://lofi.test', href: 'https://lofi.test/' },
				document: { hidden: false, addEventListener() {}, querySelector: (what) => (what.includes('lofi-server') ? {} : null) },
				localStorage: { getItem: (k) => self.stored[k] ?? null, setItem: (k, v) => void (self.stored[k] = String(v)), removeItem: (k) => delete self.stored[k] },
				performance: { now: () => world.now - NOON },
				setTimeout: (f, ms) => after(f, ms),
				setInterval: (f, ms) => after(f, ms, ms),
				clearTimeout: stopTimer,
				clearInterval: stopTimer,
				AbortSignal: {
					timeout(ms) {
						const stop = new AbortController();
						after(() => stop.abort(new DOMException('it took too long', 'TimeoutError')), ms);
						return stop.signal;
					},
				},
				fetch: (url, options) => self.fetch(url, options),
				...{ AbortController, URL, URLSearchParams, Headers, Request, Response, Event, CustomEvent, EventTarget, TextEncoder, TextDecoder, crypto, atob, btoa, queueMicrotask, structuredClone },
			};
			window.window = window;
			vm.createContext(window);
			vm.runInContext('{ const real = Date; const now = clock; globalThis.Date = class extends real { static now() { return now(); } }; }', Object.assign(window, { clock: () => world.now }));
			events.addEventListener('wallet-standard:app-ready', ({ detail }) => wallets.forEach((w) => detail.register(w)));
			vm.runInContext(BRIDGE, window); // (it stands in the page's head, so it comes first)
			vm.runInContext(SAVES, window);
			self.page = window;
			await pass(SECOND);
			return self;
		},
		async fetch(url, { method = 'GET', headers = {}, body, signal } = {}) {
			const what = `${method} ${url}`;
			self.asked.push(what);
			const cut = new Promise((_, no) => signal?.addEventListener('abort', () => no(signal.reason)));
			const work = async () => {
				await self.line?.(what, 'there');
				const head = new Headers({ ...headers, host: 'lofi.test', 'x-real-ip': '1.2.3.4', origin: 'https://lofi.test' });
				if (self.cookie) head.set('cookie', self.cookie);
				const route = API[what.split('?')[0]];
				if (!route) return new Response('{}', { status: 404 }); // (names and pictures: they have tests of their own)
				const response = await route({ url, headers: head, text: async () => body }, { env: ENV, now: world.now, fetch: world.store.fetch, verify, chain: world.sui.chain, enoki: world.sui.enoki, why: refusal, ids: FAKE_IDS });
				await self.line?.(what, 'back');
				const set = response.headers.get('set-cookie');
				if (set) self.cookie = /Max-Age=0/.test(set) ? '' : set.split(';')[0];
				return response;
			};
			return Promise.race([work(), cut]);
		},
		/** What the game does: it asks, and gets one text back. */
		say(name, ...args) {
			const it = { answer: null };
			self.page.LofiSui[name](...args, (text) => (it.answer = JSON.parse(text)));
			return it;
		},
		async ask(name, ...args) {
			const it = self.say(name, ...args);
			await pass(0);
			return it.answer;
		},
		/** He plays, and falls: each part is [seconds since the last one, who has fallen]. The last part is the wave he falls in. */
		async play(mode, ...parts) {
			const { LofiSui } = self.page;
			LofiSui.runBegins(mode, 7);
			let ms = 0;
			for (const [i, [seconds, fallen]] of parts.entries()) {
				await pass(seconds * SECOND);
				ms += seconds * SECOND;
				LofiSui.runWave(JSON.stringify(fallen), 0, ms, i === parts.length - 1);
			}
		},
		state: () => JSON.parse(self.page.LofiSui.runState()),
		rank: (pressed = false) => self.ask('rankRun', pressed),
		count: (what) => self.asked.filter((a) => a === what).length,
	};
	return self;
}
const signIn = async (it, name) => {
	const answer = await it.ask('signIn', name);
	assert.equal(answer.ok, true);
};
const no = (error) => ({ ok: false, error });

const wolves = (n) => [n, 0, 0, 0, 0, 0, 0];
/** 350 + 700 + 100 points in three waves, 40 seconds. */
const CANYON = ['canyon', [10, wolves(1)], [15, wolves(2)], [15, wolves(1)]];
/** 60 seconds. */
const HUNT = ['hunt', [25, wolves(2)], [25, wolves(3)], [10, wolves(0)]];
const cut = async () => {
	throw new TypeError('Failed to fetch');
};
const the = (mode) => world.sui.hall[mode].map((p) => [p.player, mode === 'hunt' ? p.time_ms : p.score]);

test('signed in with Google: it is written down while he plays, and goes on the leaderboard without a word', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	pc.page.LofiSui.runBegins('canyon', 9);
	await pass(10 * SECOND);
	const [id] = world.sui.runs.keys();
	assert.deepEqual(pc.state(), { number: 1, id, waves: 0, told: 0, closed: false, lost: '' }, 'the game knows where the run is on Sui, for the way to its proof');
	pc.page.LofiSui.runWave(JSON.stringify(wolves(1)), 1, 10_000, false);
	await pass(SECOND);
	assert.deepEqual(pc.state(), { number: 1, id, waves: 1, told: 1, closed: false, lost: '' }, 'Sui hears of a wave as soon as it is over');
	await pass(14 * SECOND);
	pc.page.LofiSui.runWave(JSON.stringify(wolves(2)), 0, 25_000, true);
	await pass(0);
	assert.deepEqual([pc.state().closed, world.sui.runs.get(world.sui.done[0].run).level], [true, 9]);
	const { ok, data } = await pc.rank();
	assert.deepEqual([ok, data.rank, data.best, data.number], [true, 1, true, 1]);
	assert.deepEqual([the('canyon'), google.sent, google.signed, pc.problems], [[[ADA, 600]], 1, [], []]);
	const { entries, you } = (await pc.ask('readBoard', 'canyon')).data;
	assert.deepEqual(entries, [{ rank: 1, name: '', face: -1, yeti: '', address: ADA, short: `${ADA.slice(0, 6)}\u2026${ADA.slice(-4)}`, you: true, score: 600, wave: 2, kills: 3, ms: 25_000, level: 9, run: data.run }]);
	assert.deepEqual(you, entries[0]);
});

test('a wallet only opens when the player has pressed something', async () => {
	const slush = wallet('W', ada);
	const pc = await browser(slush).open();
	await signIn(pc, 'W');
	await pc.play(...HUNT);
	assert.deepEqual(await pc.rank(), no('prove'));
	assert.deepEqual([slush.sent, pc.count('POST /api/sponsor'), pc.problems], [0, 0, []], 'nothing was shown, nothing asked for, and it is no error');
	slush.says = 'User rejected the request';
	assert.deepEqual(await pc.rank(true), no('cancelled'));
	slush.says = null;
	assert.equal((await pc.rank(true)).data.rank, 1);
	assert.deepEqual([slush.sent, the('hunt')], [1, [[ADA, 60_000]]]);
});

test('a guest is told to sign in, and the run they have just had still counts then', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await pc.play(...HUNT);
	assert.deepEqual(await pc.rank(true), no('sign_in'));
	assert.deepEqual([pc.state().closed, pc.problems], [true, []], 'Sui knows all of it, whoever it was');
	await pass(40 * SECOND);
	await signIn(pc, 'G');
	assert.deepEqual([(await pc.rank()).data.rank, the('hunt')], [1, [[ADA, 60_000]]]);
	const other = await browser().open();
	assert.deepEqual((await other.ask('readBoard', 'hunt')).data.entries.map((e) => [e.rank, e.you, e.ms]), [[1, false, 60_000]], 'a guest reads it as well');
	assert.equal((await other.ask('readBoard', 'hunt')).data.you, null);
});

test('a run that is not their best is never signed for', async () => {
	const slush = wallet('W', ada);
	const pc = await browser(slush).open();
	await signIn(pc, 'W');
	await pc.play(...CANYON);
	await pc.rank(true);
	await pc.play('canyon', [10, wolves(1)], [15, wolves(1)]);
	assert.deepEqual(await pc.rank(true).then(({ data }) => [data.rank, data.best]), [1, false], 'they read where their best one is');
	assert.deepEqual([slush.sent, the('canyon')], [1, [[ADA, 1150]]]);
	await pc.play('canyon', [10, wolves(1)], [15, wolves(2)], [15, wolves(3)], [9, wolves(1)]);
	assert.deepEqual(await pc.rank(true).then(({ data }) => [data.rank, data.best]), [1, true]);
	assert.deepEqual([slush.sent, the('canyon')], [2, [[ADA, 2200]]]);
});

test('two players at one computer: each run goes to whoever is signed in', async () => {
	const pc = await browser(wallet('A', ada, true), wallet('B', bola, true)).open();
	await signIn(pc, 'A');
	await pc.play(...HUNT);
	await pc.rank();
	await signIn(pc, 'B');
	await pc.play('hunt', [25, wolves(1)], [5, wolves(0)]);
	assert.equal((await pc.rank()).data.rank, 2);
	assert.deepEqual(the('hunt'), [[ADA, 60_000], [bola.toSuiAddress(), 30_000]]);
	assert.deepEqual((await pc.ask('readBoard', 'hunt')).data.entries.map((e) => e.you), [false, true]);
});

// --- A bad line --------------------------------------------------------------------------------------------------------------------------

test('no connection when it begins: it tries again, and the player notices nothing', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	let lost = 2;
	pc.line = async (what) => {
		if (what === 'POST /api/run' && lost-- > 0) await cut();
	};
	await pc.play(...HUNT); // Sui hears of it after 9 seconds, so to Sui this hunt is 51 seconds long
	assert.equal(pc.count('POST /api/run'), 3);
	const it = pc.say('rankRun', false);
	await pass(7 * SECOND);
	assert.equal(it.answer, null, 'so it waits until the time has passed there as well');
	await pass(3 * SECOND);
	assert.deepEqual([it.answer.data.rank, the('hunt'), pc.problems], [1, [[ADA, 60_000]], []]);
});

test('no connection for longer: this run has no place, the next one has', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	assert.deepEqual(await pc.rank(), no('no_ticket'), 'none has begun');
	pc.line = cut;
	await pc.play(...HUNT);
	pc.line = null;
	assert.deepEqual([pc.count('POST /api/run'), pc.state()], [3, { number: 0, id: '', waves: 3, told: 0, closed: false, lost: 'no_ticket' }], 'it gives up, and the game may say so');
	assert.deepEqual(await pc.rank(), no('no_ticket'));
	await pc.play(...HUNT);
	assert.equal((await pc.rank()).data.rank, 1);
});

test('the line is gone for some waves: they pile up and go out together, in their order', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	const { LofiSui } = pc.page;
	LofiSui.runBegins('canyon', 7);
	await pass(5 * SECOND);
	pc.line = cut;
	for (let n = 1; n <= 4; n += 1) {
		LofiSui.runWave(JSON.stringify(wolves(1)), 0, n * 10_000, false);
		await pass(10 * SECOND);
	}
	assert.deepEqual([pc.state().told, pc.state().lost], [0, '']);
	pc.line = null;
	await pass(20 * SECOND);
	assert.deepEqual([pc.state().told, world.sui.done.length], [4, 2], 'four waves in one transaction');
	LofiSui.runWave(JSON.stringify(wolves(2)), 0, 63_000, true);
	await pass(SECOND);
	assert.equal((await pc.rank()).data.rank, 1);
	assert.deepEqual(the('canyon'), [[ADA, 4 * 100 + 2500 + 200]]);
});

test('an answer gets lost: the wave is told again, and counts once', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	let lost = 1;
	pc.line = async (what, way) => {
		if (what === 'PUT /api/run' && way === 'back' && lost-- > 0) await cut();
	};
	await pc.play(...CANYON);
	assert.equal((await pc.rank()).data.rank, 1);
	assert.deepEqual([the('canyon'), pc.count('PUT /api/run')], [[[ADA, 1150]], 4]);
});

test('no connection when it ends: the player hears of it, and may try again as often as they like', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	pc.page.LofiSui.runBegins('hunt', 7);
	await pass(20 * SECOND);
	pc.line = cut;
	pc.page.LofiSui.runWave(JSON.stringify(wolves(0)), 0, 20_000, true);
	const it = pc.say('rankRun', false);
	await pass(20 * SECOND);
	assert.equal(it.answer, null, 'it tries for a while by itself');
	await pass(41 * SECOND);
	assert.deepEqual(it.answer, no('offline'));
	assert.deepEqual([pc.state().lost, await pc.ask('readBoard', 'hunt').then((a) => a.ok)], ['', true]);
	pc.line = null;
	assert.equal((await pc.rank()).data.rank, 1);
	assert.deepEqual(await pc.rank().then(({ data }) => [data.rank, data.best]), [1, true], 'the same run once more: nothing changes');
	assert.equal(world.sui.done.filter((d) => d.sender === ADA).length, 1);
});

test('signed, sent, and the answer got lost: the run is theirs all the same', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.play(...HUNT);
	pc.line = async (what, way) => {
		if (what === 'POST /api/execute' && way === 'back') await cut();
	};
	assert.deepEqual(await pc.rank().then(({ data }) => [data.rank, data.best]), [1, true]);
	assert.deepEqual([google.sent, the('hunt')], [1, [[ADA, 60_000]]]);
});

test('a server that never answers does not hang the game', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	pc.line = () => new Promise(() => {});
	pc.page.LofiSui.runBegins('hunt', 7);
	pc.page.LofiSui.runWave(JSON.stringify(wolves(0)), 0, 5000, true);
	const it = pc.say('rankRun', false);
	await pass(50 * SECOND);
	assert.deepEqual([it.answer, pc.state().lost], [no('no_ticket'), 'no_ticket']);
});

// --- What must not happen ----------------------------------------------------------------------------------------------------------------

test('only one claim of this run is ever signed, whatever the server sends', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.play(...HUNT);
	const real = API['POST /api/sponsor'];
	const send = async (change) => {
		API['POST /api/sponsor'] = async (...all) => {
			const answer = await (await real(...all)).json();
			const tx = Transaction.from(answer.bytes);
			change(tx);
			return Response.json({ ...answer, bytes: toBase64(await tx.build()) });
		};
		const answer = await pc.rank();
		API['POST /api/sponsor'] = real;
		return answer;
	};
	assert.deepEqual(await send((tx) => tx.moveCall({ target: `${FAKE_IDS.first}::leaderboard::something` })), no('unexpected_transaction'));
	assert.deepEqual(await send((tx) => tx.setSender(bola.toSuiAddress())), no('unexpected_transaction'));
	assert.deepEqual(await send((tx) => tx.transferObjects([tx.gas], bola.toSuiAddress())), no('unexpected_transaction'));
	assert.equal(google.sent, 0);
	google.changes = true;
	assert.deepEqual(await pc.rank(), no('wallet_changed_transaction'));
	google.changes = false;
	assert.equal((await pc.rank()).data.rank, 1);
});

test('the Google sign-in runs out during a run: they are told, and nothing is lost', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.play(...HUNT);
	google.until = world.now - 1;
	assert.deepEqual(await pc.rank(), no('not_signed_in'));
	await signIn(pc, 'G');
	assert.equal((await pc.rank()).data.rank, 1);
});

test('a run that Sui refuses is lost, and the game may say so', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.play('canyon', [10, wolves(5)], [10, wolves(0)]);
	await pass(SECOND);
	assert.deepEqual([pc.state().lost, pc.state().told], ['run_refused', 0]);
	assert.deepEqual(await pc.rank(), no('run_refused'));
	await pc.play(...CANYON);
	assert.equal((await pc.rank()).data.rank, 1, 'the next one is a new one');
});

test('"Try again" before the last run is over: that one stays as it is, and the new one counts', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	pc.page.LofiSui.runBegins('canyon', 7);
	await pass(5 * SECOND);
	await pc.play(...HUNT);
	assert.equal((await pc.rank()).data.number, 2);
	assert.deepEqual([...world.sui.runs.values()].map((run) => [run.number, run.waves.length, run.closed_at_ms > 0]), [[1, 0, false], [2, 3, true]]);
});
