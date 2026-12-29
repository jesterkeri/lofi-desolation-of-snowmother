// What proof.html works out in the visitor's browser (lib/check_run.js), with runs from the stand-in Sui as its public index would give them, and with runs that somebody has tampered with.
//     node --test tests/check_run.test.js
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { checkRun, tidyPlace, tidyRun } from '../lib/check_run.js';
import { FAKE_IDS, fakeSui, id } from './fake_sui.js';
import { seedRuns } from './seed_runs.js';

const CONFIG = { network: 'testnet', packageId: FAKE_IDS.package, hallId: FAKE_IDS.hall, hallVersion: '42', storeToken: 'only-a-test-value-1111', enokiKey: 'only-a-test-value-2222' };
const ADA = id('a1');
let now;
let sui;
beforeEach(() => {
	now = Date.UTC(2026, 11, 30, 12);
	sui = fakeSui({ now: () => now });
	sui.chain(CONFIG);
});
/** As proof.js gets it: { run, senders }. */
function read(which) {
	const { object, transactions } = sui.index({ query: '', variables: { run: which } });
	return { run: tidyRun({ ...object.asMoveObject.contents.json, id: which }), senders: transactions.nodes.map((t) => t.sender.address) };
}
const check = ({ run, senders }, referee = sui.hall.referee) => Object.fromEntries(checkRun(run, { referee, senders }).checks.map(({ name, ok }) => [name, ok]));
const wave = (fallen, ms, slams = 0) => ({ fallen, slams, ms });
/** Two waves and a bit, claimed by Ada: 100 + 250, 300 + 50 + 500, 100. */
function played() {
	const run = sui.open('canyon', 7);
	now += 30_000;
	sui.tell(run, { first: 1, waves: [wave([1, 0, 0, 0, 0, 0, 0], 5_000), wave([0, 1, 0, 0, 0, 0, 0], 12_000, 1)], over: false });
	now += 10_000;
	sui.tell(run, { first: 3, waves: [wave([1, 0, 0, 0, 0, 0, 0], 20_000)], over: true });
	sui.claim(run.id, ADA);
	return run.id;
}

test('an honest run holds in every point', () => {
	const it = read(played());
	assert.deepEqual(check(it), { opened: true, told: true, clock: true, waves: true, points: true, player: true });
	assert.deepEqual([it.run.score, it.run.waves[1].fallen, it.run.player, it.run.mode], [1200, [0, 1, 0, 0, 0, 0, 0], ADA, 'canyon']);
	assert.deepEqual(checkRun(it.run), { over: true, cleared: 2, checks: ['opened', 'told', 'clock', 'waves', 'points', 'player'].map((name) => ({ name, ok: true })) }, 'also when nobody knows who sent what');
	assert.equal(tidyPlace(JSON.parse(JSON.stringify(sui.hall.canyon[0]))).run, it.run.id);
});

test('whatever somebody changes in it shows', () => {
	const which = played();
	const change = (work) => {
		const it = read(which);
		work(it.run, it);
		return Object.entries(check(it)).filter(([, ok]) => !ok).map(([name]) => name);
	};
	assert.deepEqual(change((run) => (run.score = 1_000_000)), ['points']);
	assert.deepEqual(change((run) => (run.waves[0].points += 1000) && (run.score += 1000)), ['points']);
	assert.deepEqual(change((run) => (run.waves[1].slams = 0)), ['points']);
	assert.deepEqual(change((run) => (run.waves[1].slams = 2)), ['waves', 'points']);
	assert.deepEqual(change((run) => (run.waves[0].fallen[0] = 9)), ['waves', 'points']);
	assert.deepEqual(change((run) => (run.kills = 99)), ['waves']);
	assert.deepEqual(change((run) => (run.waves[2].ms = run.ms = 600_000)), ['clock']);
	assert.deepEqual(change((run) => (run.ms = 21_000)), ['clock']);
	assert.deepEqual(change((run) => (run.waves[1].ms = 5_100)), ['waves']);
	assert.deepEqual(change((run) => (run.waves[1].toldAt -= 100_000)), ['told', 'clock']);
	assert.deepEqual(change((run) => (run.referee = ADA)), ['opened', 'told']);
	assert.deepEqual(change((_, it) => it.senders.splice(1, 0, id('66'))), ['told']);
	assert.deepEqual(change((run) => (run.closedAt = 0)), ['points', 'player']);
	assert.deepEqual(change((_, it) => it.senders.pop()), ['player']);
});

test('a run that has only just begun has nothing to add up yet', () => {
	const { id: which } = sui.open('hunt', 3);
	assert.deepEqual(check(read(which)), { opened: true });
	now += 25_000;
	sui.tell({ id: which }, { first: 1, waves: [wave([2, 0, 0, 0, 0, 0, 0], 25_000)], over: false });
	assert.deepEqual(check(read(which)), { opened: true, told: true, clock: true, waves: true }, 'and a hunt has no points at all');
	assert.equal(checkRun(read(which).run).cleared, 1);
});

test('many runs of every kind, up to the mammoth', () => {
	seedRuns(sui, (at) => (now = at ?? now), ['a1', 'c3', 'd4', 'e5'].map(id));
	assert.ok(sui.runs.size >= 9);
	for (const run of sui.runs.values()) assert.ok(Object.values(check(read(run.id))).every(Boolean), `run ${run.number}: ${JSON.stringify(check(read(run.id)))}`);
	assert.ok([...sui.runs.values()].some((run) => run.mammoths > 0));
	assert.deepEqual(sui.hall.canyon.map((p) => p.score), [...sui.hall.canyon.map((p) => p.score)].sort((a, b) => b - a));
});
