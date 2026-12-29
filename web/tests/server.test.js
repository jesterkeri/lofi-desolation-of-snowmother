// What all server functions share, and the second half of a player's signature (/api/execute), each rule shown refusing the bad case. No packages and no network:
//     node --test tests/server.test.js
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { claimRun, makeTicket } from '../lib/runs.js';
import { CAPS, COMMANDS_PER_MONTH, execute } from '../lib/server.js';

const ALICE = `0x${'a1'.repeat(32)}`;
const BOB = `0x${'b0'.repeat(32)}`;
const DIGEST = 'A'.repeat(43);
const SIGNATURE = 'c2lnbmF0dXJl';
const NOON = Date.UTC(2026, 11, 26, 12);

const IDS = { network: 'testnet', package: `0x${'11'.repeat(32)}`, hall: `0x${'22'.repeat(32)}`, hallVersion: '42' };
const ENV = {
	ENOKI_PRIVATE_KEY: 'only-a-test-value-0000',
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
};
const RUN = { id: `0x${'33'.repeat(32)}`, version: '7', mode: 'canyon', openedAt: NOON };
/** The ticket of a run that began at noon that day. */
const ticket = (openedAt = NOON) => makeTicket({ storeToken: ENV.KV_REST_API_TOKEN }, { ...RUN, openedAt });

/** A tiny Redis that knows the commands we use. */
let data;
let storeWorks;
async function fetch(url, { body, headers }) {
	assert.equal(url, 'https://store.test/multi-exec');
	assert.equal(headers.Authorization, `Bearer ${ENV.KV_REST_API_TOKEN}`);
	if (!storeWorks) return new Response('{"error":"down"}', { status: 500 });
	const run = ([command, key, value]) => {
		if (command === 'GET') return data.get(key) ?? null;
		if (command === 'SET') return data.set(key, value) && 'OK';
		if (command === 'EXPIRE') return 1;
		if (command === 'GETDEL') {
			const old = data.get(key) ?? null;
			data.delete(key);
			return old;
		}
		const n = Number(data.get(key) ?? 0) + { INCR: 1, DECR: -1, INCRBY: value }[command];
		data.set(key, String(n));
		return n;
	};
	return Response.json(JSON.parse(body).map((command) => ({ result: run(command) })));
}

let calls;
let enokiSays;
const enoki = () => ({
	async createSponsoredTransaction(input) {
		calls.push(['create', input]);
		return { bytes: 'Ynl0ZXM=', digest: DIGEST };
	},
	async executeSponsoredTransaction(input) {
		calls.push(['execute', input]);
		if (enokiSays) throw enokiSays;
		return { digest: input.digest };
	},
});

beforeEach(() => {
	data = new Map();
	storeWorks = true;
	calls = [];
	enokiSays = null;
	console.log = console.error = () => {};
});

function request(body, { ip = '1.2.3.4', origin = 'https://lofi.test' } = {}) {
	const headers = new Headers({ host: 'lofi.test' });
	if (ip) headers.set('x-real-ip', ip);
	if (origin) headers.set('origin', origin);
	return { headers, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)) };
}

async function call(handler, body, { env = ENV, now = NOON, ...from } = {}) {
	const chain = (config) => ({ claim: async (run, player) => JSON.stringify([config.packageId, config.hallId, run, player]) });
	const response = await handler(request(body, from), { env, now, fetch, enoki, chain, why: () => '', ids: IDS });
	return { status: response.status, ...(await response.json()) };
}

const askToSponsor = (body = {}, from) => call(claimRun, { address: ALICE, ticket: ticket(from?.now), ...body }, from);
const askToExecute = (body = {}, from) => call(execute, { digest: DIGEST, signature: SIGNATURE, ...body }, from);
const created = () => calls.filter(([name]) => name === 'create').length;

test('a claim goes through, with the player as the sender', async () => {
	assert.deepEqual(await askToSponsor(), { status: 200, bytes: 'Ynl0ZXM=', digest: DIGEST });
	const [, input] = calls[0];
	assert.equal(input.sender, ALICE);
	assert.equal(input.network, 'testnet');
	assert.ok(!('allowedMoveCallTargets' in input) && !('allowedAddresses' in input));
	assert.deepEqual(await askToExecute(), { status: 200, digest: DIGEST });
	assert.deepEqual(calls[1], ['execute', { digest: DIGEST, signature: SIGNATURE }]);
});

test('extra fields are ignored: package, function, network and bytes come from the server only', async () => {
	await askToSponsor({ packageId: BOB, target: '0x2::coin::burn', network: 'mainnet', bytes: 'AAAA', sender: BOB, run: BOB });
	const [, input] = calls[0];
	assert.equal(input.sender, ALICE);
	assert.equal(input.network, 'testnet');
	assert.deepEqual(JSON.parse(input.transactionKindBytes), [IDS.package, IDS.hall, RUN, ALICE]);
});

for (const name of Object.keys(ENV)) {
	test(`without ${name} nothing is sponsored`, async () => {
		for (const value of [undefined, '', 'nonsense']) {
			const env = { ...ENV, [name]: value };
			assert.equal((await askToSponsor({}, { env })).status, 503);
			assert.equal((await askToExecute({}, { env })).status, 503);
		}
		assert.equal(calls.length, 0);
	});
}

test('when the counters are down nothing is sponsored', async () => {
	storeWorks = false;
	assert.deepEqual(await askToSponsor(), { status: 502, error: 'sponsor_failed' });
	assert.deepEqual(await askToExecute(), { status: 502, error: 'sponsor_failed' });
	assert.equal(calls.length, 0);
});

test('one more run than an address may send in a day is refused, and the next day is fine', async () => {
	for (let i = 0; i < CAPS.addressPerDay; i++) {
		const from = { ip: `10.0.0.${i}` };
		assert.equal((await askToSponsor({}, from)).status, 200);
		assert.equal((await askToExecute({}, from)).status, 200);
	}
	assert.deepEqual(await askToSponsor({}, { ip: '10.0.0.99' }), { status: 429, error: 'daily_limit' });
	assert.equal((await askToSponsor({ address: BOB }, { ip: '10.0.0.99' })).status, 200);
	assert.equal((await askToSponsor({}, { ip: '10.0.0.99', now: NOON + 86_400_000 })).status, 200);
});

test('asking many times before signing does not get past the day\'s limit', async () => {
	data.set(`address:2026-12-26:${ALICE}`, String(CAPS.addressPerDay));
	data.set(`pending:${DIGEST}`, ALICE);
	assert.deepEqual(await askToExecute(), { status: 429, error: 'daily_limit' });
	assert.equal(calls.length, 0);
});

test('a burst from one IP is refused', async () => {
	for (let i = 0; i < CAPS.ipPerMinute; i++) assert.equal((await askToSponsor()).status, 200);
	assert.deepEqual(await askToSponsor(), { status: 429, error: 'slow_down' });
	assert.equal(created(), CAPS.ipPerMinute);
});

test('one IP can not go on all day', async () => {
	let last;
	for (let i = 0; i <= CAPS.ipPerDay; i++) last = await askToSponsor({}, { now: NOON + i * 60_000 });
	assert.deepEqual(last, { status: 429, error: 'daily_limit' });
	assert.equal(created(), CAPS.ipPerDay);
});

test('the cap for everyone together is kept at both steps', async () => {
	data.set('all:2026-12-26', String(CAPS.everyonePerDay));
	assert.deepEqual(await askToSponsor(), { status: 429, error: 'game_daily_limit' });
	data.set(`pending:${DIGEST}`, ALICE);
	assert.deepEqual(await askToExecute(), { status: 429, error: 'game_daily_limit' });
	assert.equal(calls.length, 0);
});

test('typing someone else\'s address does not use up their runs', async () => {
	for (let i = 0; i < 20; i++) await askToSponsor({}, { ip: `10.0.1.${i}` }); // never signed
	for (let i = 0; i < 20; i++) {
		await askToSponsor({}, { ip: `10.0.2.${i}` });
		enokiSays = Object.assign(new Error('invalid signature'), { status: 400, code: 'invalid_transaction' });
		assert.deepEqual(await askToExecute({}, { ip: `10.0.2.${i}` }), { status: 502, error: 'sponsor_failed' });
		enokiSays = null;
	}
	assert.equal(data.get(`address:2026-12-26:${ALICE}`), '0');
	assert.equal(data.get('all:2026-12-26'), '0');
});

test('with no clear answer from Enoki the run stays counted', async () => {
	await askToSponsor();
	enokiSays = new Error('timeout');
	assert.equal((await askToExecute()).status, 502);
	assert.equal(data.get(`address:2026-12-26:${ALICE}`), '1');
});

test('at $2 of commands everything stops, stays stopped without costing more, and starts again next month', async () => {
	const march = Date.UTC(2027, 2, 31, 12);
	data.set('used:2027-03', String(COMMANDS_PER_MONTH - 30));
	assert.equal((await askToSponsor({}, { now: march })).status, 200);
	let last;
	for (let i = 0; i < 5; i++) last = await askToSponsor({}, { now: march, ip: `10.0.3.${i}` });
	assert.deepEqual(last, { status: 503, error: 'month_full' });
	const stopped = Number(data.get('used:2027-03'));
	assert.ok(stopped < COMMANDS_PER_MONTH + 20);
	await askToSponsor({}, { now: march, ip: '10.0.3.99' });
	assert.deepEqual(await askToExecute({}, { now: march }), { status: 503, error: 'month_full' });
	assert.equal(Number(data.get('used:2027-03')), stopped);
	assert.equal((await askToSponsor({}, { now: march + 86_400_000 })).status, 200);
});

test('only our own transactions can be executed, and only once', async () => {
	assert.deepEqual(await askToExecute(), { status: 410, error: 'expired' });
	await askToSponsor();
	assert.equal((await askToExecute()).status, 200);
	assert.deepEqual(await askToExecute(), { status: 410, error: 'expired' });
});

test('the digest can not reach another address at Enoki', async () => {
	for (const digest of ['execute', '../app', `${DIGEST}/../../app`, `${DIGEST}?x=1`, 7, null]) {
		assert.deepEqual(await askToExecute({ digest }, { ip: `ip-${digest}` }), { status: 400, error: 'bad_digest' });
	}
	assert.equal(calls.length, 0);
});

test('a guest can not claim: no address, no sponsoring', async () => {
	for (const address of [undefined, '', '0x', '0x1', 'guest', ALICE.slice(2), `${ALICE}00`]) {
		assert.deepEqual(await askToSponsor({ address }, { ip: `ip-${address}` }), { status: 400, error: 'bad_address' });
	}
	assert.equal(calls.length, 0);
});

test('other pages, no origin, no IP, broken and oversized requests are refused', async () => {
	assert.equal((await askToSponsor({}, { origin: 'https://evil.test' })).status, 403);
	assert.equal((await askToSponsor({}, { origin: null })).status, 403);
	assert.equal((await askToSponsor({}, { ip: null })).status, 400);
	assert.equal((await call(claimRun, '{nope')).status, 400);
	assert.equal((await call(claimRun, 'null')).status, 400);
	assert.equal((await call(claimRun, JSON.stringify({ x: 'y'.repeat(2000) }), { ip: '9.9.9.9' })).status, 413);
	assert.equal(calls.length, 0);
});
