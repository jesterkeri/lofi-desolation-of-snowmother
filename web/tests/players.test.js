// Counting players: what is kept, what is refused. No packages and no network: node --test tests/players.test.js
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { play, PLAY_CAPS, stats } from '../lib/players.js';
import { network } from '../lib/server.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 26, 12);
const DAY = 86_400_000;
const ENV = {
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
	LOFI_STATS_PASSWORD: 'only-a-test-password',
};
const player = (n) => n.toString(16).padStart(32, '0');

let store;
beforeEach(() => {
	store = fakeStore();
	console.log = console.error = () => {};
});

async function tell(body, { ip = '1.2.3.4', origin = 'https://lofi.test', now = NOON, env = ENV } = {}) {
	const headers = new Headers({ host: 'lofi.test', 'x-real-ip': ip });
	if (origin) headers.set('origin', origin);
	const text = typeof body === 'string' ? body : JSON.stringify(body);
	const response = await play({ headers, text: async () => text }, { env, now, fetch: store.fetch });
	return { status: response.status, ...(await response.json()) };
}

async function look({ password = ENV.LOFI_STATS_PASSWORD, now = NOON, env = ENV, ip = '5.5.5.5' } = {}) {
	const headers = new Headers({ 'x-real-ip': ip });
	if (password) headers.set('authorization', `Bearer ${password}`);
	const response = await stats({ headers }, { env, now, fetch: store.fetch });
	return { status: response.status, ...(await response.json()) };
}

test('counts players once, runs every time, per day and in total', async () => {
	await tell({ id: player(1), what: 'open' });
	await tell({ id: player(1), what: 'run' });
	await tell({ id: player(1), what: 'run' });
	await tell({ id: player(2), what: 'open' });
	await tell({ id: player(1), what: 'run' }, { now: NOON + DAY });
	const seen = await look({ now: NOON + DAY });
	assert.deepEqual([seen.players, seen.runs, seen.now], [2, 3, 1]);
	assert.deepEqual(seen.days.slice(0, 2), [
		{ day: '2026-12-27', players: 1, runs: 1 },
		{ day: '2026-12-26', players: 2, runs: 2 },
	]);
	assert.deepEqual([seen.days.length, seen.days.at(-1)], [4, { day: '2026-12-24', players: 0, runs: 0 }]); // the list begins with the first day of counting
	assert.equal((await look({ now: NOON + 30 * DAY })).days.length, 14); // and later shows two weeks
	assert.equal(seen.usedPercent, 1); // rounded up, so the first command already shows
});

test('playing now: the last 5 to 10 minutes', async () => {
	await tell({ id: player(1), what: 'open' });
	assert.equal((await look({ now: NOON + 9 * 60_000 })).now, 1);
	assert.equal((await look({ now: NOON + 10 * 60_000 })).now, 0);
});

test('no IP address is kept, and everything tied to a network goes away by itself', async () => {
	await tell({ id: player(1), what: 'run' }, { ip: '203.0.113.77' });
	const written = JSON.stringify([...store.data]);
	assert.ok(!written.includes('203.0.113'));
	for (const key of store.data.keys()) {
		if (/^play-/.test(key)) assert.ok(store.expires.get(key) <= 2 * 86_400, key);
	}
});

test('nonsense is refused and counts nothing', async () => {
	for (const body of [{}, { id: 'me', what: 'open' }, { id: player(1).toUpperCase().replace('0', 'G'), what: 'open' }, { id: 7, what: 'open' }]) {
		assert.equal((await tell(body)).error, 'bad_id');
	}
	assert.equal((await tell({ id: player(1), what: 'win' })).error, 'bad_event');
	assert.equal((await tell('{nope')).error, 'bad_json');
	assert.equal((await tell({ id: player(1), what: 'open', more: 'x'.repeat(300) })).status, 413);
	assert.equal((await tell({ id: player(1), what: 'open' }, { origin: 'https://evil.test' })).status, 403);
	assert.equal((await look()).players, 0);
});

test('a burst from one network is refused', async () => {
	for (let i = 0; i < PLAY_CAPS.perMinute; i++) assert.equal((await tell({ id: player(1), what: 'run' })).status, 200);
	assert.deepEqual(await tell({ id: player(1), what: 'run' }), { status: 429, error: 'slow_down' });
});

test('one network can not invent endless players', async () => {
	const extra = 20;
	for (let i = 0; i < PLAY_CAPS.newPerNetworkPerDay + extra; i++) {
		await tell({ id: player(i), what: 'open' }, { now: NOON + i * 10_000 });
	}
	assert.equal((await look()).players, PLAY_CAPS.newPerNetworkPerDay);
});

test('the numbers need the password, and a missing one never means open', async () => {
	assert.deepEqual(await look({ password: 'wrong-but-long-enough' }), { status: 401, error: 'wrong_password' });
	assert.equal((await look({ password: '' })).status, 401);
	for (const LOFI_STATS_PASSWORD of [undefined, '', 'short']) {
		assert.deepEqual(await look({ password: LOFI_STATS_PASSWORD, env: { ...ENV, LOFI_STATS_PASSWORD } }), { status: 503, error: 'not_set_up' });
	}
});

test('guessing the password is slow', async () => {
	for (let i = 0; i < PLAY_CAPS.statsPerMinute; i++) assert.equal((await look({ password: `guess-number-${i}` })).status, 401);
	assert.deepEqual(await look(), { status: 429, error: 'slow_down' });
});

test('without the store there is an error and no crash', async () => {
	store.works = false;
	assert.deepEqual(await tell({ id: player(1), what: 'open' }), { status: 502, error: 'not_counted' });
	assert.equal((await tell({ id: player(1), what: 'open' }, { env: {} })).status, 503);
});

test('an IPv6 home counts as one network', () => {
	const home = network('2001:db8:1:2:aaaa:bbbb:cccc:dddd');
	assert.equal(home, '2001:db8:1:2');
	assert.equal(network('2001:0DB8:0001:0002::1'), home);
	assert.notEqual(network('2001:db8:1:3::1'), home);
	assert.equal(network('2001:db8::5'), '2001:db8:0:0');
	assert.equal(network('::ffff:1.2.3.4'), '1.2.3.4');
	assert.equal(network('1.2.3.4'), '1.2.3.4');
	assert.equal(network(''), '');
});
