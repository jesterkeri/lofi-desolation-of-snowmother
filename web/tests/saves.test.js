// The players' saved games on our server: a guest's, a profile's, two devices, and what is refused. node --test tests/saves.test.js
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';

import { saveText } from '../lib/save_text.js';
import { GAME_MAX, login, logout, OVER_MAX, readSave, SAVE_CAPS, writeSave } from '../lib/saves.js';
import { monthKey } from '../lib/server.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 26, 12);
const DAY = 86_400_000;
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = {
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
	SUI_NETWORK: 'testnet',
	LOFI_PACKAGE_ID: id('11'),
	LOFI_BOARD_ID: id('22'),
	LOFI_BOARD_INITIAL_VERSION: '42',
	ENOKI_PRIVATE_KEY: 'only-a-test-value-2222',
};
const verify = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();

let store;
let said;
beforeEach(() => {
	store = fakeStore();
	said = [];
	console.log = console.error = (text) => said.push(String(text));
});

const game = (level, more = {}) => ({ game: JSON.stringify({ level, learned: 12, lit: ['camp'] }), more });
const tag = (n) => String(n).padStart(16, '0'); // a browser makes them up; here they are easy to read

/** One browser: it keeps its cookie as a real one does. (What a page makes of the answers: page_save.test.js.) */
function browser({ ip = '1.2.3.4', host = 'lofi.test', origin = `https://${host}` } = {}) {
	const self = {
		cookie: '',
		set: '',
		async call(handler, body, { now = NOON } = {}) {
			const headers = new Headers({ host, 'x-real-ip': ip });
			if (origin) headers.set('origin', origin);
			if (self.cookie) headers.set('cookie', `other=1; ${self.cookie}`);
			const response = await handler({ url: '/api/save', headers, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)) }, { env: ENV, now, fetch: store.fetch, verify });
			self.set = response.headers.get('set-cookie') ?? '';
			if (self.set) self.cookie = /Max-Age=0/.test(self.set) ? '' : self.set.split(';')[0];
			return { status: response.status, ...(await response.json()) };
		},
		read: (more) => self.call(readSave, undefined, more),
		keep: (all, n = 1, over = [], { now, before } = {}) => self.call(writeSave, { all, tag: tag(n), over: over.map(tag), before }, { now }),
		leave: () => self.call(logout),
		async signIn(who, { at = NOON, address = who.toSuiAddress(), now = NOON } = {}) {
			const { signature } = await who.signPersonalMessage(new TextEncoder().encode(saveText({ address, at })));
			return self.call(login, { address, at, signature }, { now });
		},
	};
	return self;
}

test('a guest gets their game back weeks later, though the browser has forgotten everything but the cookie', async () => {
	const phone = browser();
	assert.deepEqual(await phone.read(), { status: 200, who: '', mark: '', now: NOON, tag: '', at: 0 });
	const first = await phone.keep(game(4));
	assert.equal(first.status, 200);
	assert.deepEqual([first.kept, first.who, first.tag, first.all], [true, 'guest', tag(1), undefined]);
	assert.match(phone.set, /^lofi_game=g[0-9a-f]{32}\.[0-9a-f]{40}; Path=\/api\/save; Max-Age=34560000; HttpOnly; SameSite=Strict; Secure$/);
	await phone.keep(game(5, { 'hunt.json': '{"time_ms":90000}' }), 2, [1]);
	const back = await phone.read({ now: NOON + 40 * DAY });
	assert.deepEqual([back.tag, back.at, back.now, back.all], [tag(2), NOON, NOON + 40 * DAY, game(5, { 'hunt.json': '{"time_ms":90000}' })]);
	assert.equal(back.mark, first.mark);
	assert.equal(store.expires.get([...store.expires.keys()].find((k) => k.startsWith('game:g'))), 400 * 86_400, 'and from that day on it is kept for 400 days again');
});

test('another browser never sees it, and a made-up cookie is worth nothing', async () => {
	const phone = browser();
	await phone.keep(game(9));
	const other = browser();
	assert.equal((await other.read()).tag, '');
	const [name, sealed] = phone.cookie.split('.');
	for (const forged of [name, `${name}.`, `${name}.${'0'.repeat(40)}`, `lofi_game=g${'a'.repeat(32)}.${sealed}`, `lofi_game=p${'a'.repeat(64)}.${sealed}`, 'lofi_game=..']) {
		other.cookie = forged;
		assert.equal((await other.read()).tag, '', forged);
	}
	assert.equal(said.some((line) => line.includes(sealed) || line.includes(name.slice(10))), false, 'and the logs never say whose it is');
});

test('a player with a profile signs in on a new device and goes on there', async () => {
	const phone = browser();
	assert.deepEqual([(await phone.signIn(ada)).who, (await phone.read()).tag], ['profile', '']);
	assert.equal((await phone.keep(game(12), 7)).mark, ada.toSuiAddress(), 'that browser may know whose it is: it has signed for it');
	const laptop = browser({ ip: '5.6.7.8' });
	await laptop.keep(game(1)); // he has tried it there as a guest
	const found = await laptop.signIn(ada);
	assert.deepEqual([found.who, found.tag, found.all], ['profile', tag(7), game(12)]);
	assert.equal((await laptop.keep(game(13), 8, [7])).kept, true);
	assert.deepEqual((await phone.read()).all, game(13));
	// somebody else signs in and gets their own
	assert.equal((await browser().signIn(bola)).tag, '');
});

test('only the owner gets a profile\'s game', async () => {
	const thief = browser();
	assert.equal((await thief.signIn(bola, { address: ada.toSuiAddress() })).error, 'bad_signature');
	assert.equal((await thief.signIn(ada, { at: NOON - 6 * 60_000 })).error, 'expired');
	assert.equal((await thief.call(login, { address: 'ada', at: NOON, signature: 'AAAA' })).error, 'bad_address');
	assert.equal((await thief.call(login, { address: ada.toSuiAddress(), at: NOON, signature: '<b>' })).error, 'bad_signature');
	assert.equal(thief.cookie, '');
});

test('two devices: an older game never lands on a newer one', async () => {
	const phone = browser();
	const laptop = browser();
	await phone.signIn(ada);
	await laptop.signIn(ada);
	await phone.keep(game(6), 1);
	const late = await laptop.keep(game(3), 2); // made before the phone's came in
	assert.deepEqual([late.kept, late.tag, late.all], [false, tag(1), game(6)]);
	assert.deepEqual((await phone.read()).all, game(6), 'nothing has changed');
	const same = await laptop.keep(game(6), 3);
	assert.deepEqual([same.kept, same.tag], [true, tag(1)], 'the very same game is no other game');
	// the player says which one: the other is put aside, not lost
	assert.deepEqual([(await laptop.keep(game(3), 4, [1], { before: true })).tag, (await phone.read()).all], [tag(4), game(3)]);
	const aside = [...store.data.entries()].find(([key]) => key.startsWith('game-before:'));
	assert.deepEqual(JSON.parse(aside[1]).all, game(6));
});

test('both send in the same second: one of them hears that it was not the last', async () => {
	const phone = browser();
	const laptop = browser();
	await phone.signIn(ada);
	await laptop.signIn(ada);
	await phone.keep(game(5), 1);
	// both have read number 1 when they write: the later one stays, and the other's next one is refused instead of landing on it
	const both = await Promise.all([phone.keep(game(6), 2, [1]), laptop.keep(game(7), 3, [1])]);
	assert.deepEqual(both.map((b) => b.kept), [true, true]);
	const there = (await phone.read()).tag;
	const loser = there === tag(3) ? [phone, 2] : [laptop, 3];
	assert.equal((await loser[0].keep(game(8), 4, [1, loser[1]])).kept, false);
});

test('a browser that has lost only its cookie starts a new copy with the game it has', async () => {
	const phone = browser();
	await phone.keep(game(7));
	phone.cookie = '';
	const again = await phone.keep(game(8), 6, [5]);
	assert.deepEqual([again.kept, again.tag, (await phone.read()).all], [true, tag(6), game(8)]);
});

test('signing out: the browser is nobody\'s, the profile keeps its game', async () => {
	const phone = browser();
	await phone.signIn(ada);
	await phone.keep(game(5));
	assert.equal((await phone.leave()).status, 200);
	assert.equal(phone.cookie, '');
	assert.equal((await phone.read()).tag, '');
	assert.deepEqual((await browser().signIn(ada)).all, game(5));
	assert.equal((await browser({ origin: 'https://else.test' }).leave()).error, 'wrong_origin');
});

test('playing on keeps the name and picture from running out as well', async () => {
	const phone = browser();
	await phone.signIn(ada);
	await phone.read();
	assert.equal(store.expires.get(`profile:${ada.toSuiAddress()}`), 400 * 86_400);
});

test('what is no saved game is refused', async () => {
	const phone = browser();
	for (const bad of [null, 'x', [], {}, { game: '' }, { game: 3, more: {} }, { game: '{', more: {} }, { game: '[]', more: {} }, { game: '{"level":0}', more: {} }, { game: '{"level":31}', more: {} },
		{ game: '', more: { '../x.json': '' } }, { game: '', more: { 'a.exe': '' } }, { game: '', more: { 'a.json': 3 } }, { game: '', more: [] }]) {
		assert.equal((await phone.keep(bad)).error, 'bad_game', JSON.stringify(bad));
	}
	for (const bad of [{ tag: 'x', over: [] }, { tag: tag(1), over: 'x' }, { tag: tag(1), over: ['x'] }, { tag: tag(1), over: Array(OVER_MAX + 1).fill(tag(1)) }, { tag: tag(1) }, { over: [] }]) {
		assert.equal((await phone.call(writeSave, { all: game(2), ...bad })).error, 'bad_game', JSON.stringify(bad).slice(0, 60));
	}
	assert.equal((await phone.keep(game(2, { 'hunt.json': 'x'.repeat(GAME_MAX) }))).status, 413);
	assert.equal((await phone.call(writeSave, 'x'.repeat(GAME_MAX * 3))).status, 413);
	assert.equal((await phone.call(writeSave, 'no json')).error, 'bad_json');
	assert.equal(phone.cookie, '');
	assert.equal((await phone.keep({ game: '', more: { 'sound.cfg': '[sound]' } })).kept, true, 'somebody who has only played survival has settings, and no story yet');
	assert.equal((await browser({ origin: 'https://else.test' }).keep(game(2))).error, 'wrong_origin');
	assert.equal((await browser({ origin: '' }).keep(game(2))).error, 'wrong_origin');
});

test('nobody can fill the store', async () => {
	const phone = browser();
	let last;
	for (let i = 1; i <= SAVE_CAPS.perMinute + 1; i += 1) last = await phone.keep(game(2), i, [i - 1]);
	assert.equal(last.error, 'slow_down');
	assert.equal((await phone.keep(game(2), 50, [SAVE_CAPS.perMinute], { now: NOON + 60_000 })).kept, true, 'a minute later it goes on');
	store.works = false;
	assert.equal((await phone.keep(game(3), 51, [50], { now: NOON + 120_000 })).status, 502);
	store.works = true;
	// a script that throws its cookie away each time
	for (let i = 0; i < SAVE_CAPS.newPerNetworkPerDay; i += 1) last = await browser({ ip: '9.9.9.9' }).keep(game(2), 1, [], { now: NOON + i * 2000 });
	assert.equal(last.kept, true);
	assert.equal((await browser({ ip: '9.9.9.9' }).keep(game(2), 1, [], { now: NOON + 3_000_000 })).error, 'save_limit');
	assert.equal((await phone.keep(game(3), 53, [50], { now: NOON + 3_000_000 })).kept, true, 'others go on');
	const later = NOON + 40 * DAY; // (a month of its own: the server remembers that it was full)
	store.data.set(monthKey(later), '1000001');
	assert.equal((await phone.keep(game(3), 54, [53], { now: later })).error, 'month_full');
});

test('what it costs: a game kept is eleven commands, a visit six', async () => {
	const phone = browser();
	await phone.keep(game(2));
	const used = () => Number(store.data.get(monthKey(NOON)));
	let before = used();
	await phone.keep(game(3), 2, [1]);
	assert.equal(used() - before, 11);
	before = used();
	await phone.read();
	assert.equal(used() - before, 6);
});

test('on one\'s own computer there is no https, so the cookie does without', async () => {
	const here = browser({ host: 'localhost:3000', origin: 'http://localhost:3000' });
	await here.keep(game(2));
	assert.doesNotMatch(here.set, /Secure/);
	assert.match(here.set, /HttpOnly; SameSite=Strict/);
});
