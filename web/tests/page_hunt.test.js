// What the page makes of the hunt's ranking: our real bridge (sui_bridge.js) with the page's saved games (tools/web/index.save.js), run as a browser runs them, against our real rules
// (lib/hunts.js). Google and wallets, a slow line and none at all. Time goes by only when a test says so. node --test tests/page_hunt.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';
import { buildSync } from 'esbuild';

import { beginHunt, endHunt, readHunts } from '../lib/hunts.js';
import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { fakeStore } from './fake_store.js';

const SAVES = readFileSync(new URL('../../tools/web/index.save.js', import.meta.url), 'utf8');
const [{ text: BRIDGE }] = buildSync({ entryPoints: [fileURLToPath(new URL('../sui_bridge.js', import.meta.url))], bundle: true, format: 'iife', target: 'es2022', write: false }).outputFiles;
const NOON = Date.UTC(2026, 11, 26, 12);
const SECOND = 1000;
const MINUTE = 60_000;
const HOUR = 3_600_000;
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = { KV_REST_API_URL: 'https://store.test', KV_REST_API_TOKEN: 'only-a-test-value-1111', SUI_NETWORK: 'testnet', LOFI_PACKAGE_ID: id('11'), LOFI_BOARD_ID: id('22'), LOFI_BOARD_INITIAL_VERSION: '42', ENOKI_PRIVATE_KEY: 'only-a-test-value-2222' };
const API = {
	'GET /api/save': readSave, 'PUT /api/save': writeSave, 'POST /api/save': login, 'DELETE /api/save': logout,
	'GET /api/save/hunt': readHunts, 'POST /api/save/hunt': beginHunt, 'PUT /api/save/hunt': endHunt,
};
const verify = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();
const ADA = ada.toSuiAddress();

let world;
beforeEach(() => {
	world = { store: fakeStore(), now: NOON, timers: [] };
	console.log = console.error = () => {};
});

const settle = async () => {
	for (let i = 0; i < 12; i += 1) await new Promise((ok) => setImmediate(ok));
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
			'sui:signTransaction': { version: '2.0.0', signTransaction: async () => assert.fail('no transaction is needed for this') },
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
				const response = await API[what]({ url, headers: head, text: async () => body }, { env: ENV, now: world.now, fetch: world.store.fetch, verify });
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
		/** A hunt of so many ms, up to his end. */
		async hunt(ms) {
			self.page.LofiSui.huntBegins();
			await pass(ms);
		},
		end: (ms, pressed = false) => self.ask('sendHunt', ms, 12, 5, pressed),
		count: (what) => self.asked.filter((a) => a === what).length,
	};
	return self;
}
const signIn = async (it, name) => {
	const answer = await it.ask('signIn', name);
	assert.equal(answer.ok, true);
};
const no = (error) => ({ ok: false, error });

test('signed in with Google: the hunt goes through without a word', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame'); // the game does this right after the sign-in
	assert.equal(google.signed.length, 1);
	await pc.hunt(200 * SECOND);
	const { ok, data } = await pc.end(200 * SECOND);
	const row = { rank: 1, address: ADA, name: '', face: -1, ms: 200_000, wave: 9, kills: 12, level: 5, short: `${ADA.slice(0, 6)}\u2026${ADA.slice(-4)}`, you: true };
	assert.deepEqual([ok, data], [true, { rank: 1, best: true, entries: [row], you: row }]);
	assert.equal(google.signed.length, 1);
	assert.deepEqual(await pc.ask('readHunts'), { ok: true, data: { entries: [row], you: row } });
	assert.deepEqual(pc.problems, []);
});

test('with Google, and this browser has not signed for the saved game yet: that happens on the way, without a question', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.hunt(100 * SECOND);
	assert.equal(pc.cookie, '');
	assert.equal((await pc.end(100 * SECOND)).data.rank, 1);
	assert.match(pc.cookie, new RegExp(`^lofi_game=p${ADA.slice(2)}`));
	assert.equal(pc.page.LofiSave.whose(), ADA, 'and from now on the saved game goes with the profile too');
	assert.deepEqual([google.signed.length, pc.problems], [1, []]);
});

test('a wallet only opens when the player has pressed something, and only once', async () => {
	const slush = wallet('W', ada);
	const pc = await browser(slush).open();
	await signIn(pc, 'W');
	await pc.hunt(100 * SECOND);
	assert.deepEqual(await pc.end(100 * SECOND), no('prove'));
	assert.deepEqual([slush.signed.length, pc.count('PUT /api/save/hunt'), pc.problems], [0, 0, []], 'nothing was shown, nothing sent, and it is no error');
	slush.says = 'User rejected the request';
	assert.deepEqual(await pc.end(100 * SECOND, true), no('cancelled'));
	slush.says = null;
	assert.equal((await pc.end(100 * SECOND, true)).data.rank, 1);
	assert.match(slush.signed[1], /Keep my saved game with this address/);
	await pc.hunt(150 * SECOND);
	assert.deepEqual([(await pc.end(150 * SECOND)).data.best, slush.signed.length], [true, 2], 'the next hunt needs no question');
});

test('a guest is told to sign in, and the hunt they have just had still counts then', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await pc.hunt(100 * SECOND);
	assert.deepEqual(await pc.end(100 * SECOND, true), no('sign_in'));
	assert.deepEqual([pc.count('PUT /api/save/hunt'), pc.problems], [0, []]);
	await pass(40 * SECOND);
	await signIn(pc, 'G');
	assert.deepEqual((await pc.end(100 * SECOND)).data.you.ms, 100_000);
	assert.deepEqual((await (await browser().open()).ask('readHunts')).data.entries.map((e) => [e.rank, e.you]), [[1, false]], 'a guest reads it as well');
});

test('back after a few days: the sign-in has run out, but the browser knows whose hunts they are', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	google.until = world.now - 1;
	await pc.open();
	assert.equal(pc.page.LofiSui.address(), '');
	await pc.hunt(100 * SECOND);
	const { data } = await pc.end(100 * SECOND);
	assert.deepEqual([data.rank, data.you.you, data.entries[0].you], [1, true, true]);
	assert.equal((await pc.ask('readHunts')).data.entries[0].you, true);
	assert.equal(google.signed.length, 1);
});

test('two players at one computer: each hunt goes to whoever is signed in', async () => {
	const [hers, his] = [wallet('A', ada), wallet('B', bola)];
	const pc = await browser(hers, his).open();
	await signIn(pc, 'A');
	await pc.ask('keepGame');
	await pc.hunt(150 * SECOND);
	assert.equal((await pc.end(150 * SECOND)).data.you.address, ADA);
	await signIn(pc, 'B');
	await pc.hunt(100 * SECOND);
	assert.deepEqual(await pc.end(100 * SECOND), no('prove'), 'the cookie is still hers');
	const { entries, you } = (await pc.ask('readHunts')).data;
	assert.deepEqual([entries.map((e) => [e.address, e.you]), you], [[[ADA, false]], null], 'and her row is not his');
	const { data } = await pc.end(100 * SECOND, true);
	assert.deepEqual([data.rank, data.you.address, data.entries.map((e) => e.you)], [2, bola.toSuiAddress(), [false, true]]);
});

test('no connection when it begins: it tries again, and the player notices nothing', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	let lost = 2;
	pc.line = async (what) => {
		if (what.startsWith('POST /api/save/hunt') && lost-- > 0) throw new TypeError('Failed to fetch');
	};
	await pc.hunt(60 * SECOND); // the ticket comes after 9 seconds, so to the server this hunt is 51 seconds long
	assert.equal(pc.count('POST /api/save/hunt'), 3);
	const it = pc.say('sendHunt', 60 * SECOND, 12, 5, false);
	await pass(7 * SECOND);
	assert.equal(it.answer, null, 'so it waits until the time has passed there as well');
	await pass(SECOND);
	assert.equal(it.answer.data.rank, 1);
	assert.equal(pc.count('PUT /api/save/hunt'), 1);
});

test('no connection for longer: this hunt has no place, the next one has', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	assert.deepEqual(await pc.end(5000), no('no_ticket'), 'none has begun');
	pc.line = async () => {
		throw new TypeError('Failed to fetch');
	};
	await pc.hunt(5 * MINUTE);
	pc.line = null;
	assert.equal(pc.count('POST /api/save/hunt'), 3, 'it gives up');
	assert.deepEqual(await pc.end(5 * MINUTE), no('no_ticket'));
	assert.equal(pc.count('PUT /api/save/hunt'), 0);
	await pc.hunt(MINUTE);
	assert.equal((await pc.end(MINUTE)).data.you.ms, MINUTE);
});

test('a slow line: a ticket that comes late is waited for, however short the hunt was', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	pc.line = async (what, way) => {
		if (what.startsWith('POST /api/save/hunt')) await wait(way === 'there' ? 4000 : 500);
	};
	await pc.hunt(3 * SECOND);
	const it = pc.say('sendHunt', 3 * SECOND, 0, 5, false);
	await pass(SECOND);
	assert.equal(it.answer, null);
	await pass(4 * SECOND);
	assert.equal(it.answer.data.rank, 1);
	await pc.hunt(100 * SECOND);
	const longer = pc.say('sendHunt', 100 * SECOND, 3, 5, false);
	await pass(4 * SECOND);
	assert.deepEqual([longer.answer?.ok, longer.answer?.data.best], [true, true], 'the server says yes to this one as well');
});

test('no connection when it ends: it says so, and the same hunt goes through later', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	await pc.hunt(100 * SECOND);
	pc.line = async () => {
		throw new TypeError('Failed to fetch');
	};
	assert.deepEqual(await pc.end(100 * SECOND), no('offline'));
	assert.deepEqual(await pc.ask('readHunts'), no('offline'));
	// it arrives, but the answer is lost
	pc.line = async (what, way) => {
		if (way === 'back') throw new TypeError('Failed to fetch');
	};
	assert.deepEqual(await pc.end(100 * SECOND), no('offline'));
	pc.line = null;
	const { data } = await pc.end(100 * SECOND);
	assert.deepEqual([data.rank, data.best, data.entries.length], [1, true, 1]);
	assert.deepEqual(await pc.end(100 * SECOND), { ok: true, data }, 'as often as they like');
});

test('a server that never answers: after twelve seconds the player hears of it', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	await pc.hunt(100 * SECOND);
	pc.line = () => new Promise(() => {});
	const [end, board] = [pc.say('sendHunt', 100 * SECOND, 3, 5, false), pc.say('readHunts')];
	await pass(11 * SECOND);
	assert.deepEqual([end.answer, board.answer], [null, null]);
	await pass(SECOND);
	assert.deepEqual([end.answer, board.answer], [no('offline'), no('offline')]);
	// nor does it hang where the sign-in for the saved game comes first
	pc.line = null;
	await pc.ask('signOut');
	await signIn(pc, 'G');
	pc.line = () => new Promise(() => {});
	const proof = pc.say('sendHunt', 100 * SECOND, 3, 5, false);
	await pass(20 * SECOND);
	assert.deepEqual(proof.answer, no('offline'));
	// and at the beginning nothing hangs either
	pc.page.LofiSui.huntBegins();
	const early = pc.say('sendHunt', 1000, 0, 5, false);
	await pass(27 * SECOND);
	assert.deepEqual(early.answer, no('no_ticket'));
});

test('the cookie has gone missing, and the page does not know: Google signs again by itself, a wallet asks first', async () => {
	for (const google of [true, false]) {
		world.store = fakeStore();
		const one = wallet('X', ada, google);
		const pc = await browser(one).open();
		await signIn(pc, 'X');
		await pc.ask('keepGame');
		pc.cookie = '';
		await pc.hunt(100 * SECOND);
		const first = await pc.end(100 * SECOND);
		if (!google) assert.deepEqual([first, one.signed.length], [no('prove'), 1]);
		const { data } = google ? first : await pc.end(100 * SECOND, true);
		assert.deepEqual([data.rank, one.signed.length], [1, 2]);
	}
	// nobody is signed in any more, and the cookie is gone
	const pc = await browser(wallet('X', ada)).open();
	await signIn(pc, 'X');
	await pc.ask('keepGame');
	await pc.open();
	pc.cookie = '';
	await pc.hunt(50 * SECOND);
	assert.deepEqual(await pc.end(50 * SECOND), no('sign_in'));
});

test('the Google sign-in runs out during the hunt: they are told, and nothing is lost', async () => {
	const google = wallet('G', ada, true);
	const pc = await browser(google).open();
	await signIn(pc, 'G');
	await pc.hunt(100 * SECOND);
	google.until = world.now - 1;
	assert.deepEqual(await pc.end(100 * SECOND), no('not_signed_in'));
	await signIn(pc, 'G');
	assert.equal((await pc.end(100 * SECOND)).data.rank, 1);
});

test('what the server refuses comes to the game with the same word, and at once', async () => {
	const pc = await browser(wallet('G', ada, true)).open();
	await signIn(pc, 'G');
	await pc.ask('keepGame');
	await pc.hunt(20 * SECOND);
	assert.deepEqual(await pc.end(6 * MINUTE), no('impossible_run'), 'as after localhost/?wave=15: nobody waits for that long');
	assert.equal((await pc.ask('sendHunt', 20 * SECOND, 9999, 5, false)).error, 'impossible_run');
	world.now += 8 * HOUR;
	assert.deepEqual(await pc.end(20 * SECOND), no('old_ticket'));
	world.store.works = false;
	await pc.hunt(20 * SECOND);
	assert.deepEqual([await pc.end(20 * SECOND), await pc.ask('readHunts')], [no('failed'), no('failed')]);
});
