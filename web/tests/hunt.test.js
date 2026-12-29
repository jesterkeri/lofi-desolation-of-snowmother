// The hunt's ranking on our server: from the ticket to a place in it, and everything that is refused. node --test tests/hunt.test.js
// (What the page and the sign-in do around it: page_hunt.test.js.)
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';

import * as route from '../api/save/hunt.js';
import { beginHunt, endHunt, HUNT_CAPS, LONGEST_MS, mostKills, PLACES, readHunts, removeHunt, SHOWN, TICKET_MS, TOP_LEVEL, WAVE_MS, waveAt } from '../lib/hunts.js';
import { profileText } from '../lib/profile_text.js';
import { removeProfile, saveProfile } from '../lib/profiles.js';
import { saveText } from '../lib/save_text.js';
import { login, readSave, writeSave } from '../lib/saves.js';
import { monthKey } from '../lib/server.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 26, 12);
const SECOND = 1000;
const MINUTE = 60_000;
const HOUR = 3_600_000;
const DAY = 86_400_000;
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = {
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
	LOFI_STATS_PASSWORD: 'only-a-test-password',
	SUI_NETWORK: 'testnet',
	LOFI_PACKAGE_ID: id('11'),
	LOFI_BOARD_ID: id('22'),
	LOFI_BOARD_INITIAL_VERSION: '42',
	ENOKI_PRIVATE_KEY: 'only-a-test-value-2222',
};
const realOnes = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();
const ADA = ada.toSuiAddress();
const BOLA = bola.toSuiAddress();

let store;
let said;
beforeEach(() => {
	store = fakeStore();
	said = [];
	console.log = console.error = (text) => said.push(String(text));
});
const used = (now = NOON) => Number(store.data.get(monthKey(now)) ?? 0);

/** One browser with its cookie, as in saves.test.js. */
function browser({ ip = '1.2.3.4', host = 'lofi.test', origin = `https://${host}`, env = ENV } = {}) {
	const self = {
		cookie: '',
		async call(handler, body, { now = NOON, password, verify = realOnes } = {}) {
			const headers = new Headers({ host, 'x-real-ip': ip });
			if (origin) headers.set('origin', origin);
			if (self.cookie) headers.set('cookie', self.cookie);
			if (password) headers.set('authorization', `Bearer ${password}`);
			const response = await handler({ url: '/api/save/hunt', headers, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)) }, { env, now, fetch: store.fetch, verify });
			const set = response.headers.get('set-cookie');
			if (set) self.cookie = set.split(';')[0];
			return { status: response.status, ...(await response.json()) };
		},
		begin: (now = NOON) => self.call(beginHunt, { begin: true }, { now }),
		end: (body, now) => self.call(endHunt, body, { now }),
		/** A hunt that really takes so long, and its end is sent a moment later. */
		async hunt(ms, { kills = 3, level = 5, now = NOON } = {}) {
			const { ticket } = await self.begin(now);
			return self.end({ ticket, ms, kills, level }, now + ms + 300);
		},
		board: (now = NOON) => self.call(readHunts, undefined, { now }),
		remove: (address, password, now = NOON) => self.call(removeHunt, { address }, { now, password }),
		async signIn(who, now = NOON) {
			const address = who.toSuiAddress();
			const { signature } = await who.signPersonalMessage(new TextEncoder().encode(saveText({ address, at: now })));
			return self.call(login, { address, at: now, signature }, { now });
		},
		async name(who, name, face, now = NOON) {
			const address = who.toSuiAddress();
			const { signature } = await who.signPersonalMessage(new TextEncoder().encode(profileText({ address, name, face, at: now })));
			return self.call(saveProfile, { address, name, face, at: now, signature }, { now });
		},
		/** For tests with many players: signed in without a real signature. */
		be: (address) => self.call(login, { address, at: NOON, signature: 'AAAA' }, { verify: async () => true }),
	};
	return self;
}
async function player(who, more) {
	const it = browser(more);
	await it.signIn(who);
	return it;
}

test('from the ticket to the ranking: two players, their names and pictures, and everybody can read it', async () => {
	const [phone, laptop] = [await player(ada), await player(bola, { ip: '5.6.7.8' })];
	await phone.name(ada, 'Snow Tusk', 5);
	const first = await phone.hunt(200 * SECOND, { kills: 21, level: 9 });
	const row = { rank: 1, address: ADA, name: 'Snow Tusk', face: 5, ms: 200_000, wave: 9, kills: 21, level: 9 };
	assert.deepEqual(first, { status: 200, rank: 1, best: true, entries: [row], you: row });
	const second = await laptop.hunt(300 * SECOND, { kills: 40, level: 12 });
	assert.deepEqual([second.rank, second.best, second.entries.map((e) => [e.rank, e.address, e.name, e.face, e.wave])], [1, true, [[1, BOLA, '', -1, 13], [2, ADA, 'Snow Tusk', 5, 9]]]);
	const everybody = await browser().board();
	assert.deepEqual(everybody.entries, second.entries);
	assert.equal(everybody.you, null);
	assert.deepEqual((await phone.board()).you, { ...row, rank: 2 }, 'she finds herself');
	assert.deepEqual((await laptop.board()).you.address, BOLA);
});

test('a better one takes the place of the old one, a worse one changes nothing', async () => {
	const [phone, laptop] = [await player(ada), await player(bola)];
	await laptop.hunt(250 * SECOND);
	assert.deepEqual([(await phone.hunt(200 * SECOND, { kills: 20, level: 5 })).rank], [2]);
	const worse = await phone.hunt(90 * SECOND, { kills: 60, level: 6, now: NOON + HOUR });
	assert.deepEqual([worse.rank, worse.best, worse.you.ms, worse.you.kills], [2, false, 200_000, 20], 'the place she has, with her best');
	const better = await phone.hunt(260 * SECOND, { kills: 30, level: 7, now: NOON + 2 * HOUR });
	assert.deepEqual([better.rank, better.best, better.entries.length, better.you.ms, better.you.kills, better.you.level], [1, true, 2, 260_000, 30, 7], 'one row for each player');
	const kept = JSON.parse(store.data.get(`hunt:of:${ADA}`));
	assert.deepEqual(kept, { ms: 260_000, kills: 30, level: 7, at: NOON + 2 * HOUR + 260_300 });
	assert.equal(store.expires.get(`hunt:of:${ADA}`), 400 * 86_400);
});

test('the same time is the same place', async () => {
	const all = ['a1', 'b2', 'c3', 'd4', 'e5'].map(id);
	for (const [i, seconds] of [100, 90, 90, 90, 80].entries()) {
		const one = browser();
		await one.be(all[i]);
		await one.hunt(seconds * SECOND);
	}
	const { entries } = await browser().board();
	assert.deepEqual(entries.map((e) => [e.rank, e.ms]), [[1, 100_000], [2, 90_000], [2, 90_000], [2, 90_000], [5, 80_000]]);
	const again = browser();
	await again.be(all[2]);
	const same = await again.hunt(90 * SECOND, { kills: 50, now: NOON + HOUR });
	assert.deepEqual([same.rank, same.best, same.you.kills], [2, true, 3], 'as good as their best, and the first of the two stays');
});

test('only a player who has signed once gets a place', async () => {
	const guest = browser();
	assert.deepEqual(await guest.hunt(100 * SECOND), { status: 401, error: 'sign_in' }, 'nobody');
	await guest.call(writeSave, { all: { game: '{"level":3}', more: {} }, tag: '1'.padStart(16, '0'), over: [] });
	assert.match(guest.cookie, /^lofi_game=g/);
	assert.deepEqual(await guest.hunt(100 * SECOND), { status: 401, error: 'sign_in' }, 'a guest with a saved game');
	const phone = await player(ada);
	const [name, sealed] = phone.cookie.split('.');
	for (const forged of [name, `${name}.`, `${name}.${'0'.repeat(40)}`, `lofi_game=p${BOLA.slice(2)}.${sealed}`]) {
		guest.cookie = forged;
		assert.equal((await guest.hunt(100 * SECOND)).error, 'sign_in', forged);
	}
	assert.equal(store.data.has('hunt:board'), false);
	// somebody who signs in at the end keeps the hunt they have just had
	const late = browser();
	const { ticket } = await late.begin();
	await late.signIn(bola, NOON + 100 * SECOND);
	assert.equal((await late.end({ ticket, ms: 95_000, kills: 2, level: 1 }, NOON + 130 * SECOND)).rank, 1);
});

test('a ticket is ours, not too old, and good for one hunt', async () => {
	const phone = await player(ada);
	const { ticket } = await phone.begin();
	assert.match(ticket, /^\d{13}\.[0-9a-f]{32}\.[0-9a-f]{40}$/);
	const run = { ms: 100_000, kills: 3, level: 5 };
	const later = NOON + 101 * SECOND;
	const [at, number, sealed] = ticket.split('.');
	const made = [undefined, null, 7, '', 'x', {}, `${at}.${number}`, `${at}.${number}.${'0'.repeat(40)}`, `${Number(at) - HOUR}.${number}.${sealed}`, `${at}.${'a'.repeat(32)}.${sealed}`, `${ticket}0`, ticket.toUpperCase()];
	for (const other of made) assert.deepEqual(await phone.end({ ...run, ticket: other }, later), { status: 400, error: 'bad_ticket' }, String(other));
	const elsewhere = browser({ env: { ...ENV, KV_REST_API_TOKEN: 'only-a-test-value-9999' } });
	assert.equal((await phone.end({ ...run, ticket: (await elsewhere.begin()).ticket }, later)).error, 'bad_ticket', 'sealed with another secret');

	assert.equal((await phone.end({ ...run, ticket }, NOON + TICKET_MS + 1)).error, 'old_ticket');
	assert.equal((await phone.end({ ...run, ticket }, NOON + TICKET_MS)).rank, 1, 'seven hours, and no longer');
	assert.equal((await phone.end({ ...run, ms: 99_000, ticket }, NOON + TICKET_MS)).error, 'used_ticket', 'for another hunt');
	assert.equal((await phone.end({ ...run, kills: 4, ticket }, NOON + TICKET_MS)).error, 'used_ticket');
	assert.equal((await (await player(bola)).end({ ...run, ticket }, NOON + TICKET_MS)).error, 'used_ticket', 'or for somebody else');
	assert.equal(store.expires.get(`hunt-ticket:${number}`) * 1000, TICKET_MS, 'and that is known for as long as the ticket would be good');
	assert.equal((await browser().board()).entries.length, 1);
	assert.notEqual((await phone.begin()).ticket, (await phone.begin()).ticket);
});

test('no hunt is longer than the time that has really passed', async () => {
	const phone = await player(ada);
	const { ticket } = await phone.begin();
	const end = (ms, passed) => phone.end({ ticket, ms, kills: 3, level: 5 }, NOON + passed);
	assert.equal((await end(3 * MINUTE, 2 * MINUTE)).error, 'impossible_run', 'three minutes after two');
	assert.equal((await end(3 * MINUTE, 3 * MINUTE - 2001)).error, 'impossible_run');
	assert.equal((await end(3 * MINUTE, 3 * MINUTE - 2000)).rank, 1, 'two seconds are let go: two clocks are never quite the same');
	assert.equal((await phone.hunt(MINUTE, { now: NOON + HOUR })).status, 200);
	const { ticket: early } = await phone.begin(NOON + 2 * HOUR);
	assert.equal((await phone.end({ ticket: early, ms: 5000, kills: 0, level: 5 }, NOON + 2 * HOUR - MINUTE)).error, 'impossible_run', 'or one that begins in the future');
	assert.equal((await phone.end({ ticket: early, ms: 5000, kills: 0, level: 5 }, NOON + 3 * HOUR)).status, 200, 'a long pause is no harm');
});

test('what no hunt can be is refused, and costs nothing', async () => {
	const phone = await player(ada);
	const { ticket } = await phone.begin();
	const good = { ticket, ms: 2 * HOUR, kills: 900, level: 12 };
	const now = NOON + 6 * HOUR + 30 * MINUTE;
	const before = used();
	for (const field of ['ms', 'kills', 'level']) {
		for (const odd of [-1, 1.5, '90000', null, undefined, NaN, [], {}, true, 2 ** 60]) assert.deepEqual(await phone.end({ ...good, [field]: odd }, now), { status: 400, error: 'bad_run' }, `${field} ${String(odd)}`);
	}
	for (const change of [{ ms: 0, kills: 0 }, { ms: 999, kills: 0 }, { ms: LONGEST_MS + 1 }, { kills: mostKills(good.ms) + 1 }, { level: 0 }, { level: TOP_LEVEL + 1 }]) {
		assert.deepEqual(await phone.end({ ...good, ...change }, now), { status: 400, error: 'impossible_run' }, JSON.stringify(change));
	}
	assert.equal((await phone.end('no json', now)).error, 'bad_json');
	assert.equal((await phone.end('null', now)).error, 'bad_json');
	assert.equal((await phone.end({ ...good, more: 'x'.repeat(600) }, now)).status, 413);
	assert.equal(used(), before, 'the store was never asked');
	assert.equal((await phone.end({ ...good, ms: LONGEST_MS, kills: mostKills(LONGEST_MS), level: TOP_LEVEL }, now)).rank, 1, 'the very longest, with the most that can come');
	assert.equal((await phone.hunt(1000, { kills: 0, level: 1 })).status, 200);
	for (const begin of [{}, { begin: 'yes' }, { begin: false }, []]) assert.equal((await phone.call(beginHunt, begin)).error, 'bad_json');
});

test('an answer that got lost: the same hunt again changes nothing and gets the same answer', async () => {
	const phone = await player(ada);
	await (await player(bola)).hunt(500 * SECOND);
	const { ticket } = await phone.begin();
	const run = { ticket, ms: 100_000, kills: 3, level: 5 };
	const first = await phone.end(run, NOON + 101 * SECOND);
	assert.deepEqual(await phone.end(run, NOON + 180 * SECOND), first);
	assert.deepEqual([first.rank, first.best], [2, true]);
	// the store breaks down after the ticket has been used, and before the hunt is written
	const { ticket: next } = await phone.begin(NOON + HOUR);
	const better = { ticket: next, ms: 600_000, kills: 9, level: 5 };
	const { fetch } = store;
	let asked = 0;
	store.fetch = (...all) => ((asked += 1) === 2 ? new Response('{"error":"down"}', { status: 500 }) : fetch(...all));
	assert.deepEqual(await phone.end(better, NOON + 2 * HOUR), { status: 502, error: 'failed' });
	assert.equal((await phone.end(better, NOON + 2 * HOUR)).rank, 1);
});

test('only our own page may begin, send or take off a hunt', async () => {
	for (const origin of ['https://else.test', '']) {
		const other = browser({ origin });
		assert.deepEqual(await other.begin(), { status: 403, error: 'wrong_origin' });
		assert.equal((await other.end({}, NOON)).error, 'wrong_origin');
		assert.equal((await other.remove(ADA, ENV.LOFI_STATS_PASSWORD)).error, 'wrong_origin');
	}
});

test('nobody can fill the store, or go on all day', async () => {
	const phone = await player(ada);
	let last;
	for (let i = 0; i < HUNT_CAPS.perMinute; i += 1) last = await phone.hunt(SECOND, { kills: 0 });
	assert.equal(last.status, 200);
	const { ticket } = await phone.begin();
	const run = { ticket, ms: 1000, kills: 0, level: 5 };
	assert.deepEqual(await phone.end(run, NOON + 2000), { status: 429, error: 'slow_down' });
	assert.deepEqual(await phone.end(run, NOON + 70_000), { status: 429, error: 'daily_limit' }, 'sixty a day for one player');
	const laptop = await player(bola);
	assert.equal((await laptop.hunt(SECOND, { kills: 0, now: NOON + 2 * MINUTE })).status, 200, 'others go on');
	assert.equal((await phone.hunt(SECOND, { kills: 0, now: NOON + DAY })).status, 200, 'and tomorrow is another day');
	// one network with very many players
	for (const key of store.data.keys()) if (key.startsWith('hunt-day:2026-12-27')) store.data.set(key, String(HUNT_CAPS.perNetworkPerDay));
	assert.equal((await laptop.hunt(SECOND, { kills: 0, now: NOON + DAY + HOUR })).error, 'daily_limit');
	assert.equal((await (await player(bola, { ip: '9.9.9.9' })).hunt(SECOND, { kills: 0, now: NOON + DAY + HOUR })).status, 200);
	for (let i = 0; i <= HUNT_CAPS.readsPerMinute; i += 1) last = await browser().board();
	assert.equal(last.error, 'slow_down');
	assert.equal((await browser().board(NOON + MINUTE)).status, 200);
});

test('slowed down in a full room, the same hunt goes through a minute later', async () => {
	const phone = await player(ada);
	const { ticket } = await phone.begin();
	const run = { ticket, ms: 30_000, kills: 1, level: 5 };
	const crowd = await player(bola);
	for (let i = 0; i < HUNT_CAPS.perMinute; i += 1) await crowd.hunt(SECOND, { kills: 0, now: NOON + 60 * SECOND });
	assert.equal((await phone.end(run, NOON + 65 * SECOND)).error, 'slow_down');
	assert.equal((await phone.end(run, NOON + 125 * SECOND)).rank, 1);
});

test('without the store there is no ranking, and it says so', async () => {
	const phone = await player(ada);
	store.works = false;
	assert.equal((await phone.begin()).status, 200, 'a hunt begins all the same');
	assert.deepEqual(await phone.hunt(100 * SECOND), { status: 502, error: 'failed' });
	assert.deepEqual(await phone.board(), { status: 502, error: 'failed' });
	store.works = true;
	const bare = browser({ env: { ...ENV, KV_REST_API_TOKEN: '' } });
	for (const answer of [await bare.begin(), await bare.end({}, NOON), await bare.board()]) assert.deepEqual(answer, { status: 503, error: 'not_set_up' });
	const later = NOON + 70 * DAY; // (a month of its own: the server remembers that it was full)
	store.data.set(monthKey(later), '1000001');
	assert.equal((await phone.hunt(100 * SECOND, { now: later })).error, 'month_full');
	assert.equal((await phone.board(later)).error, 'month_full');
});

test('five hundred players: the first twenty are shown, everybody finds their own row, and who is not among the best 500 has no place', async () => {
	const many = Array.from({ length: PLACES }, (_, i) => `0x${String(i).padStart(64, '0')}`);
	let last;
	for (const [i, address] of many.entries()) {
		const one = browser({ ip: `10.0.${i >> 8}.${i & 255}` });
		await one.be(address);
		last = await one.hunt((100 + i) * SECOND, { kills: i % 50 });
		assert.equal(last.rank, 1, 'each one better than all before');
	}
	assert.deepEqual([last.entries.length, last.entries[0].ms, last.entries[19].ms, last.entries[19].rank], [SHOWN, 599_000, 580_000, 20]);
	const [first, middle] = [browser({ ip: '11.0.0.1' }), browser({ ip: '11.0.0.2' })];
	await first.be(many[0]);
	await middle.be(many[250]);
	const seen = await middle.board();
	assert.deepEqual([seen.entries.length, seen.you.rank, seen.you.ms, seen.you.kills, seen.you.wave], [SHOWN, 250, 350_000, 0, 15]);
	assert.equal(seen.entries.some((e) => e.address === many[250]), false);
	assert.equal((await first.board()).you.rank, 500);

	const late = await player(ada, { ip: '11.0.0.3' });
	const low = await late.hunt(99 * SECOND);
	assert.deepEqual([low.rank, low.best, low.you, low.entries.length], [0, true, null, SHOWN], 'her best, but not good enough');
	assert.equal((await late.board()).you, null);
	const high = await late.hunt(400.5 * SECOND, { now: NOON + HOUR });
	assert.deepEqual([high.rank, high.best], [200, true]);
	assert.equal(store.data.get('hunt:board').size, PLACES);
	assert.equal((await first.board(NOON + MINUTE)).you, null, 'the last one had to go');
	assert.equal((await first.hunt(90 * SECOND, { now: NOON + HOUR })).rank, 0);
	assert.equal(store.data.get('hunt:board').size, PLACES);
	assert.equal((await first.hunt(1000 * SECOND, { now: NOON + 2 * HOUR })).rank, 1, 'and may come back');
});

test('a name that was taken away is gone from the ranking too; the hunt stays', async () => {
	const phone = await player(ada);
	await phone.name(ada, 'Bad Name', 4);
	await phone.hunt(100 * SECOND);
	assert.equal((await browser().board()).entries[0].name, 'Bad Name');
	assert.equal((await phone.call(removeProfile, { address: ADA }, { password: ENV.LOFI_STATS_PASSWORD })).status, 200);
	assert.deepEqual((await browser().board()).entries.map((e) => [e.name, e.face, e.ms]), [['', -1, 100_000]]);
});

test('the password takes a hunt off the ranking, and nothing else does', async () => {
	const phone = await player(ada);
	await phone.hunt(100 * SECOND);
	await (await player(bola)).hunt(50 * SECOND);
	assert.equal((await phone.remove(ADA)).error, 'wrong_password');
	assert.equal((await phone.remove(ADA, 'a-wrong-password')).error, 'wrong_password');
	assert.equal((await phone.remove('ada', ENV.LOFI_STATS_PASSWORD)).error, 'bad_address');
	const open = browser({ env: { ...ENV, LOFI_STATS_PASSWORD: '' } });
	assert.equal((await open.remove(ADA, '')).error, 'not_set_up');
	assert.equal((await browser().board()).entries.length, 2);
	assert.deepEqual(await phone.remove(ADA, ENV.LOFI_STATS_PASSWORD), { status: 200 });
	assert.deepEqual([...store.data.get('hunt:board').keys()], [BOLA]);
	assert.deepEqual((await phone.board()).entries.map((e) => [e.rank, e.address]), [[1, BOLA]]);
	assert.equal((await phone.board()).you, null);
	assert.equal(store.data.has(`hunt:of:${ADA}`), false);
	const again = await phone.hunt(20 * SECOND, { now: NOON + HOUR });
	assert.deepEqual([again.rank, again.best], [2, true], 'the one that was taken off is no longer her best');
});

test('after 400 days without a hunt a player leaves the ranking', async () => {
	const [phone, laptop] = [await player(ada), await player(bola)];
	await phone.hunt(300 * SECOND);
	await laptop.hunt(100 * SECOND);
	store.data.delete(`hunt:of:${ADA}`); // what the store does when the time is over
	assert.deepEqual((await laptop.board()).entries.map((e) => [e.rank, e.address]), [[1, BOLA]]);
	assert.equal(store.data.get('hunt:board').has(ADA), false);
	const back = await phone.hunt(50 * SECOND, { now: NOON + HOUR });
	assert.deepEqual([back.rank, back.best], [2, true]);
	// a worse hunt keeps the old one alive
	store.expires.set(`hunt:of:${ADA}`, 5);
	await phone.hunt(40 * SECOND, { now: NOON + 2 * HOUR });
	assert.equal(store.expires.get(`hunt:of:${ADA}`), 400 * 86_400);
	// and somebody far down whose time is over doesn't find themselves
	for (let i = 0; i < SHOWN; i += 1) {
		const one = browser({ ip: `10.0.0.${i}` });
		await one.be(`0x${String(i).padStart(64, '0')}`);
		await one.hunt((500 + i) * SECOND);
	}
	assert.equal((await phone.board()).you.rank, SHOWN + 2);
	store.data.delete(`hunt:of:${ADA}`);
	assert.deepEqual([(await phone.board()).you, (await phone.board()).entries.length], [null, SHOWN]);
});

test('what it costs: a ticket nothing, a hunt eighteen commands or nineteen, a look at the ranking six to eight', async () => {
	const phone = await player(ada);
	assert.deepEqual(await browser().board(), { status: 200, entries: [], you: null });
	let before = used();
	const cost = () => {
		const was = before;
		before = used();
		return before - was;
	};
	await phone.begin();
	assert.equal(cost(), 0);
	await phone.hunt(100 * SECOND);
	assert.equal(cost(), 18);
	await browser().board();
	assert.equal(cost(), 6, 'a guest');
	await phone.board();
	assert.equal(cost(), 7, 'a player with a place among the first');
	for (let i = 0; i < SHOWN; i += 1) {
		const one = browser({ ip: `10.0.0.${i}` });
		await one.be(`0x${String(i).padStart(64, '0')}`);
		await one.hunt((500 + i) * SECOND);
	}
	cost();
	await phone.board();
	assert.equal(cost(), 8, 'or further down');
	await phone.hunt(90 * SECOND, { now: NOON + HOUR });
	assert.equal(cost(), 19, 'and a hunt from down there');
	await browser().hunt(100 * SECOND);
	assert.equal(cost(), 0, 'whoever has not signed in');
});

test('the logs say whose hunt it was, and nothing secret', async () => {
	const phone = await player(ada);
	said = [];
	const { ticket } = await phone.begin();
	await phone.end({ ticket, ms: 100_000, kills: 3, level: 5 }, NOON + 101 * SECOND);
	assert.deepEqual(said.map((line) => JSON.parse(line)), [{ at: 'hunt-begin', result: 'ok' }, { at: 'hunt-end', address: ADA, result: 'ok' }]);
});

test('the saved game and the hunt share a cookie, and leave each other alone', async () => {
	const phone = await player(ada);
	const cookie = phone.cookie;
	await phone.hunt(100 * SECOND);
	await phone.board();
	assert.equal(phone.cookie, cookie, 'the ranking gives out no cookies');
	assert.deepEqual([(await phone.call(readSave)).who, (await phone.call(readSave)).tag], ['profile', '']);
});

test('the function itself: four ways to ask, and nothing without the store\'s settings', async () => {
	assert.deepEqual(Object.keys(route).sort(), ['DELETE', 'GET', 'POST', 'PUT']);
	const names = ['KV_REST_API_URL', 'KV_REST_API_TOKEN', 'UPSTASH_REDIS_REST_URL', 'UPSTASH_REDIS_REST_TOKEN'];
	const was = names.map((name) => process.env[name]);
	for (const name of names) delete process.env[name];
	for (const ask of Object.values(route)) assert.equal((await ask(new Request('https://lofi.test/api/save/hunt'))).status, 503);
	names.forEach((name, i) => was[i] !== undefined && (process.env[name] = was[i]));
});

// --- The game's own numbers. When one of these fails somebody has changed the game: change lib/hunts.js too ---------------------------------------
const HUNT = readFileSync(new URL('../../scripts/modes/hunt.gd', import.meta.url), 'utf8').replace(/\r\n/g, '\n'); // (Git on Windows checks files out with its own line ends)
const number = (name, of = HUNT) => Number(new RegExp(`^const ${name} := ([\\d.]+)`, 'm').exec(of)?.[1]);

test('the waves are the game\'s waves', () => {
	assert.equal(WAVE_MS, number('WAVE') * 1000);
	assert.match(HUNT, /func wave\(\) -> int:\n\treturn 1 \+ floori\(t \/ WAVE\)/);
	assert.deepEqual([1000, 24_999, 25_000, 49_999, 50_000, 350_000, LONGEST_MS].map(waveAt), [1, 1, 2, 2, 3, 15, 865]);
});

test('Lofi\'s highest level is the game\'s', () => {
	assert.equal(TOP_LEVEL, number('TOP', readFileSync(new URL('../../scripts/story/growth.gd', import.meta.url), 'utf8')));
});

test('no hunt can have more beaten enemies than the game sends', () => {
	// what the limit was worked out from
	const parties = /const PARTIES := \[([\s\S]*?)\n\]/.exec(HUNT)[1];
	const sizes = [...parties.matchAll(/\[\d+, \[([^\]]*)\]\]/g)].map(([, who]) => who.split(',').length);
	assert.equal(Math.max(...sizes), 5, 'the largest party');
	assert.ok(sizes.length > 10);
	const waits = [...HUNT.matchAll(/_gap = (.+)/g)].map(([, how]) => how.split('#')[0].trim());
	assert.deepEqual(waits, ['1.0', '1.5', 'lerpf(13.0, 5.5, clampf(wave() / 12.0, 0.0, 1.0)) + 1.2 * who.size()', 'minf(_gap, 2.0)'], 'the first two send nobody, the third is far longer than two seconds, the last is the two');
	assert.match(HUNT, /_gap -= delta \* \(2\.0 if hides else 1\.0\)/);
	assert.match(HUNT, /var hides := wave\(\) >= GIANTS_FROM/);
	const [from, again] = [number('GIANTS_FROM'), number('GIANTS_AGAIN')];

	// the quickest hunt there could be: whoever comes is beaten at once, somebody loses his trail in every wait, and all parties are as large as can be
	for (const ms of [SECOND, 5 * SECOND, MINUTE, 5 * MINUTE, (from - 1) * WAVE_MS, (from - 1) * WAVE_MS + 1, 10 * MINUTE, HOUR, LONGEST_MS]) {
		let beaten = 0;
		for (let t = number('GRACE') * 1000; t <= ms; t += waveAt(t) >= from ? 1000 : 2000) beaten += beaten ? 4 : 5;
		for (let t = (from - 1) * WAVE_MS; t <= ms; t += again * 1000) beaten += 1;
		assert.ok(mostKills(ms) >= beaten, `${ms} ms: ${beaten} come, ${mostKills(ms)} are believed`);
		assert.ok(mostKills(ms) <= beaten + 25, `${ms} ms: and not many more (${beaten}, ${mostKills(ms)})`);
	}
	assert.equal(mostKills(MINUTE), 125);
});
