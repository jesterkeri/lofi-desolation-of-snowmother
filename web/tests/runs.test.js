// The rules behind /api/run and /api/sponsor (lib/runs.js): a run is opened, told wave by wave, ended and claimed, with a stand-in for Sui and Enoki (fake_sui.js).
//     node --test tests/runs.test.js (the real contract, on a real network: on_chain.mjs)
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';

import { publicReferee, refusal } from '../lib/chain.js';
import { KINDS as NAMES } from '../lib/run_types.js';
import { claimRun, KINDS, openRun, removeRun, RUN_CAPS, tellRun, TICKET_MS, TOP_LEVEL, WAVES_AT_ONCE, whoIsTheReferee } from '../lib/runs.js';
import { CAPS, execute } from '../lib/server.js';
import { FAKE_IDS, fakeSui } from './fake_sui.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 30, 12);
const SECOND = 1000;
const ENV = { KV_REST_API_URL: 'https://store.test', KV_REST_API_TOKEN: 'only-a-test-value-1111', ENOKI_PRIVATE_KEY: 'only-a-test-value-2222', LOFI_STATS_PASSWORD: 'only-a-test-word' };
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();
const ADA = ada.toSuiAddress();
const BOLA = bola.toSuiAddress();

let now;
let sui;
let store;
let log;
beforeEach(() => {
	now = NOON;
	sui = fakeSui({ now: () => now });
	store = fakeStore();
	log = [];
	console.log = console.error = (line) => log.push(line);
});

async function ask(handler, body, { ip = '1.2.3.4', origin = 'https://lofi.test', password, env = ENV, ids = FAKE_IDS } = {}) {
	const headers = new Headers({ host: 'lofi.test' });
	if (ip) headers.set('x-real-ip', ip);
	if (origin) headers.set('origin', origin);
	if (password) headers.set('authorization', `Bearer ${password}`);
	const request = { url: 'https://lofi.test/api/run', headers, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)) };
	const response = await handler(request, { env, now, fetch: store.fetch, chain: sui.chain, enoki: sui.enoki, why: refusal, referee: publicReferee, ids });
	return { status: response.status, ...(await response.json()) };
}
const wolves = (n) => [n, 0, 0, 0, 0, 0, 0];
const wave = (fallen, ms, slams = 0) => ({ fallen, slams, ms });
const no = (status, error) => ({ status, error });
async function begin(mode = 'canyon', level = 7, from) {
	const run = await ask(openRun, { mode, level }, from);
	assert.equal(run.status, 200);
	return run;
}
const tell = (run, first, waves, over = false, from) => ask(tellRun, { ticket: run.ticket, first, waves, over }, from);
/** A run in the canyon that is over: one wolf, two wolves, and he falls in the third wave. 350 + 700 points. */
async function played(from) {
	const run = await begin('canyon', 7, from);
	now += 30 * SECOND;
	assert.equal((await tell(run, 1, [wave(wolves(1), 5000), wave(wolves(2), 12_000), wave(wolves(0), 20_000)], true, from)).over, true);
	return run;
}
async function claim(run, pair, from) {
	const asked = await ask(claimRun, { ticket: run.ticket, address: pair.toSuiAddress() }, from);
	if (asked.status !== 200) return asked;
	return ask(execute, { digest: asked.digest, signature: (await pair.signTransaction(Buffer.from(asked.bytes, 'base64'))).signature }, from);
}

test('from the first second to the leaderboard', async () => {
	const run = await begin('canyon', 12);
	assert.deepEqual([run.number, run.openedAt, sui.runs.get(run.run).level], [1, NOON, 12]);
	now += 6 * SECOND;
	assert.deepEqual(await tell(run, 1, [wave(wolves(1), 5000)]), { status: 200, told: 1, over: false, score: 350, kills: 1 });
	now += 8 * SECOND;
	assert.deepEqual(await tell(run, 2, [wave([1, 0, 0, 0, 0, 0, 0], 12_000, 1)]), { status: 200, told: 2, over: false, score: 1000, kills: 2 });
	now += 8 * SECOND;
	assert.deepEqual(await tell(run, 3, [wave(wolves(2), 19_000)], true), { status: 200, told: 3, over: true, score: 1200, kills: 4 });
	assert.deepEqual((await claim(run, ada)).status, 200);
	assert.deepEqual(sui.hall.canyon.map((p) => [p.player, p.run, p.score, p.wave, p.level]), [[ADA, run.run, 1200, 3, 12]]);
	assert.deepEqual(sui.done.map((d) => d.sender === ADA), [false, false, false, false, true], 'the server writes the run, and the player signs for it');
});

test('a hunt goes the same way', async () => {
	const run = await begin('hunt', 5);
	now += 25 * SECOND;
	assert.equal((await tell(run, 1, [wave(wolves(3), 25_000)])).told, 1);
	now += 10 * SECOND;
	assert.deepEqual(await tell(run, 2, [wave([0, 0, 0, 0, 1, 0, 0], 34_500)], true), { status: 200, told: 2, over: true, score: 0, kills: 4 });
	assert.equal((await claim(run, bola)).status, 200);
	assert.deepEqual([sui.hall.hunt.map((p) => [p.player, p.time_ms]), sui.hall.canyon], [[[BOLA, 34_500]], []]);
});

test('there is no way to send a score', async () => {
	const run = await begin();
	now += 60 * SECOND;
	await tell(run, 1, [{ ...wave(wolves(1), 5000), points: 1_000_000, score: 1_000_000 }]);
	await ask(tellRun, { ticket: run.ticket, first: 2, waves: [wave(wolves(0), 9000)], over: true, score: 1_000_000, kills: 999 });
	assert.deepEqual([sui.runs.get(run.run).score, sui.runs.get(run.run).kills], [350, 1]);
});

test('what can not be is refused, and nothing of it is written down', async () => {
	const run = await begin();
	now += 60 * SECOND;
	for (const [first, waves, why] of [
		[1, [wave(wolves(2), 5000)], 'ETooManyFallen'],
		[1, [wave([0, 0, 0, 0, 0, 0, 1], 5000)], 'ETooManyMammoths'],
		[1, [wave(wolves(1), 5000, 2)], 'ETooManySlams'],
		[1, [wave(wolves(0), 5000)], 'ENobodyFell'],
		[1, [wave(wolves(1), 1499)], 'ETooFast'],
		[2, [wave(wolves(1), 5000)], 'EWrongWave'],
		[1, [wave(wolves(1), 5000), wave(wolves(2), 6000)], 'ETooFast'],
	]) {
		assert.deepEqual(await tell(run, first, waves), no(400, 'run_refused'), why);
		assert.equal(JSON.parse(log.at(-1)).refused, why, 'and our own log says why');
	}
	assert.equal(sui.runs.get(run.run).waves.length, 0);
});

test('nobody can write a long run down in a minute', async () => {
	const run = await begin();
	now += 10 * SECOND;
	const waves = [wave(wolves(1), 5000), wave(wolves(2), 12_001)];
	assert.deepEqual(await tell(run, 1, waves), no(425, 'too_early'));
	now += 5 * SECOND;
	assert.equal((await tell(run, 1, waves)).told, 2, 'only when that much time has really passed');
	const hunt = await begin('hunt');
	now += 20 * SECOND;
	assert.deepEqual(await tell(hunt, 1, [wave(wolves(0), 25_000)]), no(425, 'too_early'));
});

test('only the shape is looked at here, and nonsense never reaches Sui', async () => {
	const run = await begin();
	const before = sui.done.length;
	const good = wave(wolves(1), 5000);
	for (const news of [
		{}, { first: 1, over: false }, { first: 0, waves: [good], over: false }, { first: 1.5, waves: [good], over: false }, { first: 1, waves: [], over: false }, { first: 1, waves: [good] },
		{ first: 1, waves: [good], over: 1 }, { first: 1, waves: Array(WAVES_AT_ONCE + 1).fill(good), over: false }, { first: 1, waves: [null], over: false }, { first: 1, waves: [{ ...good, ms: -1 }], over: false },
		{ first: 1, waves: [{ ...good, ms: '5000' }], over: false }, { first: 1, waves: [{ ...good, slams: 256 }], over: false }, { first: 1, waves: [{ ...good, fallen: [1] }], over: false },
		{ first: 1, waves: [{ ...good, fallen: [1, 0, 0, 0, 0, 0, 1.5] }], over: false }, { first: 1, waves: [{ ...good, fallen: 'wolf' }], over: false },
	]) {
		assert.deepEqual(await ask(tellRun, { ticket: run.ticket, ...news }, { ip: String(Math.random()) }), no(400, 'bad_run'), JSON.stringify(news));
	}
	for (const [mode, level] of [['yard', 5], [undefined, 5], ['canyon', 0], ['canyon', TOP_LEVEL + 1], ['canyon', 2.5], ['canyon', '5']]) {
		assert.deepEqual(await ask(openRun, { mode, level }, { ip: `ip-${mode}-${level}` }), no(400, 'bad_run'));
	}
	assert.equal(sui.done.length, before);
});

// --- Lost answers ------------------------------------------------------------------------------------------------------------------

test('an answer got lost: the same waves again change nothing, and new ones among them go through', async () => {
	const run = await begin();
	now += 60 * SECOND;
	const [a, b, c] = [wave(wolves(1), 5000), wave(wolves(2), 12_000, 1), wave(wolves(1), 20_000)];
	await tell(run, 1, [a, b]);
	assert.deepEqual(await tell(run, 1, [a, b]), { status: 200, told: 2, over: false, score: 1100, kills: 3 });
	assert.deepEqual(await tell(run, 1, [a, b, c], true), { status: 200, told: 3, over: true, score: 1200, kills: 4 });
	assert.deepEqual(await tell(run, 1, [a, b, c], true), { status: 200, told: 3, over: true, score: 1200, kills: 4 });
	assert.equal(sui.done.length, 3, 'one opening and two that were news');
	assert.deepEqual(await tell(run, 1, [a, b, c]), no(400, 'run_refused'), 'he has fallen, and that stays so');
	assert.deepEqual(await tell(run, 1, [a, { ...b, slams: 2 }, c], true), no(400, 'run_refused'), 'nor can a wave become another one');
});

test('when Sui or Enoki does not answer, the page hears that and tries again', async () => {
	sui.works = false;
	assert.deepEqual(await ask(openRun, { mode: 'canyon', level: 5 }), no(502, 'run_failed'));
	sui.works = true;
	const run = await begin();
	now += 20 * SECOND;
	sui.works = false;
	assert.deepEqual(await tell(run, 1, [wave(wolves(1), 5000)]), no(502, 'run_failed'));
	sui.works = true;
	assert.equal((await tell(run, 1, [wave(wolves(1), 5000)], true)).over, true);
	sui.works = false;
	assert.deepEqual(await claim(run, ada), no(502, 'sponsor_failed'));
	sui.works = true;
	assert.equal((await claim(run, ada)).status, 200);
});

// --- Whose run -----------------------------------------------------------------------------------------------------------------------

test('a ticket is good for its own run only, and nobody can make one', async () => {
	const [mine, other] = [await begin(), await begin('hunt')];
	now += 60 * SECOND;
	const news = { first: 1, waves: [wave(wolves(1), 5000)], over: false };
	const last = mine.ticket.at(-1) === '0' ? '1' : '0';
	for (const ticket of [undefined, null, 7, '', 'x', mine.ticket.slice(0, -1) + last, mine.ticket.replace(mine.run, other.run), mine.ticket.replace('canyon', 'hunt'), `${mine.ticket}0`]) {
		assert.deepEqual(await ask(tellRun, { ticket, ...news }, { ip: `a-${ticket}` }), no(400, 'bad_ticket'));
		assert.deepEqual(await ask(claimRun, { ticket, address: ADA }, { ip: `b-${ticket}` }), no(400, 'bad_ticket'));
	}
	now += TICKET_MS;
	assert.deepEqual(await ask(tellRun, { ticket: mine.ticket, ...news }), no(410, 'old_ticket'));
});

test('a run is claimed once, when it is over, by a real signature', async () => {
	const run = await begin();
	now += 60 * SECOND;
	await tell(run, 1, [wave(wolves(1), 5000)]);
	assert.deepEqual(await claim(run, ada), no(400, 'run_refused'), 'it goes on');
	await tell(run, 2, [wave(wolves(0), 9000)], true);
	const asked = await ask(claimRun, { ticket: run.ticket, address: ADA });
	const forged = (await bola.signTransaction(Buffer.from(asked.bytes, 'base64'))).signature;
	assert.deepEqual(await ask(execute, { digest: asked.digest, signature: forged }), no(502, 'sponsor_failed'), 'somebody else signs for her');
	assert.equal(sui.hall.canyon.length, 0);
	assert.equal((await claim(run, ada)).status, 200);
	assert.deepEqual(await claim(run, ada, { ip: '9.9.9.9' }), no(400, 'run_refused'));
	assert.deepEqual(await claim(run, bola, { ip: '8.8.8.8' }), no(400, 'run_refused'));
	assert.deepEqual(sui.hall.canyon.map((p) => p.player), [ADA]);
});

test('no address, no claim', async () => {
	const run = await played();
	for (const address of [undefined, '', '0x', '0x1', 'guest', ADA.slice(2), `${ADA}00`]) {
		assert.deepEqual(await ask(claimRun, { ticket: run.ticket, address }, { ip: `ip-${address}` }), no(400, 'bad_address'));
	}
});

// --- Limits --------------------------------------------------------------------------------------------------------------------------

test('one network can not open runs without end', async () => {
	for (let i = 0; i < RUN_CAPS.opensPerMinute; i++) await begin();
	assert.deepEqual(await ask(openRun, { mode: 'hunt', level: 5 }), no(429, 'slow_down'));
	await begin('hunt', 5, { ip: '4.4.4.4' });
	store.data.set([...store.data.keys()].find((k) => k.startsWith('run-day:2026-12-30:')), String(RUN_CAPS.opensPerDay));
	now += 60 * SECOND;
	assert.deepEqual(await ask(openRun, { mode: 'hunt', level: 5 }), no(429, 'daily_limit'));
	store.data.set('run-all:2026-12-30', String(RUN_CAPS.everyonePerDay));
	assert.deepEqual(await ask(openRun, { mode: 'hunt', level: 5 }, { ip: '5.5.5.5' }), no(429, 'game_daily_limit'));
	now += 86_400 * SECOND;
	await begin();
});

test('nor tell them of waves without end', async () => {
	const run = await begin();
	now += 60 * SECOND;
	for (let i = 0; i < RUN_CAPS.newsPerMinute; i++) await tell(run, 5, [wave(wolves(1), 5000)]);
	assert.deepEqual(await tell(run, 1, [wave(wolves(1), 5000)]), no(429, 'slow_down'));
	assert.equal((await tell(run, 1, [wave(wolves(1), 5000)], false, { ip: '4.4.4.4' })).told, 1);
});

test('a player signs for so many runs a day, and typing somebody\'s address does not use them up', async () => {
	const runs = [];
	for (let i = 0; i < CAPS.addressPerDay + 1; i++) runs.push(await played({ ip: `10.0.0.${i}` }));
	for (let i = 0; i < 20; i++) await ask(claimRun, { ticket: runs[0].ticket, address: ADA }, { ip: `10.0.1.${i}` }); // never signed
	for (let i = 0; i < CAPS.addressPerDay; i++) assert.equal((await claim(runs[i], ada, { ip: `10.0.2.${i}` })).status, 200);
	assert.deepEqual(await claim(runs.at(-1), ada, { ip: '10.0.3.1' }), no(429, 'daily_limit'));
	assert.equal((await claim(runs.at(-1), bola, { ip: '10.0.3.2' })).status, 200);
	store.data.set('all:2026-12-30', String(CAPS.everyonePerDay));
	assert.deepEqual(await claim(await played({ ip: '10.0.3.3' }), bola, { ip: '10.0.3.4' }), no(429, 'game_daily_limit'));
});

test('other websites, no address of a network, broken and oversized requests are refused', async () => {
	const body = { mode: 'canyon', level: 5 };
	assert.deepEqual(await ask(openRun, body, { origin: 'https://evil.test' }), no(403, 'wrong_origin'));
	assert.deepEqual(await ask(openRun, body, { origin: null }), no(403, 'wrong_origin'));
	assert.deepEqual(await ask(openRun, body, { ip: null }), no(400, 'no_ip'));
	assert.deepEqual(await ask(openRun, '{nope'), no(400, 'bad_json'));
	assert.deepEqual(await ask(openRun, { ...body, x: 'y'.repeat(300) }), no(413, 'too_big'));
	assert.deepEqual(await ask(tellRun, { x: 'y'.repeat(30_000) }), no(413, 'too_big'));
	assert.equal(sui.done.length, 0);
});

test('whatever is missing in the settings, nothing is written and nothing is paid', async () => {
	const run = await played();
	const before = sui.done.length;
	for (const what of ['KV_REST_API_URL', 'KV_REST_API_TOKEN', 'ENOKI_PRIVATE_KEY']) {
		const env = { ...ENV, [what]: '' };
		for (const [handler, body] of [[openRun, { mode: 'canyon', level: 5 }], [tellRun, { ticket: run.ticket }], [claimRun, { ticket: run.ticket, address: ADA }], [execute, {}]]) {
			assert.deepEqual(await ask(handler, body, { env }), no(503, 'not_set_up'));
		}
	}
	for (const change of [{ package: '' }, { hall: '0x1' }, { hallVersion: '' }, { network: 'devnet' }]) {
		assert.deepEqual(await ask(openRun, { mode: 'canyon', level: 5 }, { ids: { ...FAKE_IDS, ...change } }), no(503, 'not_set_up'));
	}
	store.works = false;
	assert.equal((await ask(openRun, { mode: 'canyon', level: 5 })).status, 502);
	assert.equal(sui.done.length, before);
});

// --- Us --------------------------------------------------------------------------------------------------------------------------------

test('taking a run off a leaderboard needs the password, and the player may send another one', async () => {
	await claim(await played(), ada);
	const body = { address: ADA, mode: 'canyon' };
	assert.deepEqual(await ask(removeRun, body, { password: 'something else' }), no(401, 'wrong_password'));
	assert.deepEqual(await ask(removeRun, { ...body, mode: 'yard' }, { password: ENV.LOFI_STATS_PASSWORD }), no(400, 'bad_run'));
	assert.deepEqual(await ask(removeRun, body, { password: ENV.LOFI_STATS_PASSWORD }), { status: 200 });
	assert.deepEqual(sui.hall.canyon, []);
	assert.equal((await claim(await played(), ada)).status, 200);
	assert.equal(sui.hall.canyon.length, 1);
});

test('everybody may know who the referee is, and it is always the same one', async () => {
	const first = await ask(whoIsTheReferee);
	assert.deepEqual(await ask(whoIsTheReferee), first);
	assert.match(first.referee, /^0x[0-9a-f]{64}$/);
	assert.match(first.key, /^[0-9a-f]{64}$/);
	await begin();
	assert.equal(sui.runs.values().next().value.referee, first.referee, 'the one that writes the runs');
	const { KV_REST_API_URL } = ENV;
	assert.notEqual((await ask(whoIsTheReferee, null, { env: { KV_REST_API_URL, KV_REST_API_TOKEN: 'another-test-value-333' } })).referee, first.referee, 'another store, another referee; and it needs nothing else');
});

/** The game, the page, the server and the contract count the same kinds in the same order. */
test('the numbers of the game fit', () => {
	const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8');
	const kinds = /const KINDS: Array\[String\] = \[([^\]]+)\]/.exec(read('scripts/modes/run_news.gd'))[1];
	assert.deepEqual(kinds.match(/\w+/g), NAMES);
	assert.equal(KINDS, NAMES.length);
	assert.equal(Number(/const TOP := (\d+)/.exec(read('scripts/story/growth.gd'))[1]), TOP_LEVEL);
	const contract = read('move/sources/runs.move');
	assert.equal(/points: vector\[([^\]]+)\]/.exec(contract)[1].split(',').length, KINDS);
	assert.equal(Number(/const TOP_LEVEL: u8 = (\d+)/.exec(contract)[1]), TOP_LEVEL);
});
