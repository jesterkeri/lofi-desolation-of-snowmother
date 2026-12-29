// The contract and the server together, on a real Sui network that runs on this computer only. Nothing here touches testnet, Enoki or our store.
//   1. in one window: sui start --force-regenesis --with-faucet=127.0.0.1:9123 (with SUI_CONFIG_DIR set to an empty folder, so it leaves your own keys alone)
//   2. in another one: node tests/on_chain.mjs <path to sui> [keep] (about a minute; "keep" writes the IDs to on_chain.json for a look with the page)
// It publishes the first version of the package as it is on testnet, upgrades it to this one, makes the hall, and then plays: through lib/runs.js and lib/chain.js, as on Vercel.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { requestSuiFromFaucetV2 } from '@mysten/sui/faucet';
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { Transaction, UpgradePolicy } from '@mysten/sui/transactions';
import { fromHex, normalizeSuiAddress } from '@mysten/sui/utils';

import { chain as realChain, publicReferee, refereeOf, refusal } from '../lib/chain.js';
import { Hall, Run, RunClaimed } from '../lib/run_types.js';
import { claimRun, openRun, removeRun, tellRun, whoIsTheReferee } from '../lib/runs.js';
import { execute } from '../lib/server.js';
import { fakeStore } from './fake_store.js';
import { station } from './station.js';

const [SUI, keep] = process.argv.slice(2);
if (!SUI) throw new Error('say where the sui program is');
const NODE = 'http://127.0.0.1:9000';
const FAUCET = 'http://127.0.0.1:9123';
const MOVE = fileURLToPath(new URL('../../move', import.meta.url));
const client = new SuiGrpcClient({ network: 'localnet', baseUrl: NODE });
const began = Date.now();
const say = (text) => console.info(`${((Date.now() - began) / 1000).toFixed(1).padStart(5)} s  ${text}`);
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
const fund = (...pairs) => Promise.all(pairs.map((pair) => requestSuiFromFaucetV2({ host: FAUCET, recipient: pair.toSuiAddress() })));

/** Signs, pays and sends it, and waits until the node knows. */
async function send(signer, fill) {
	const tx = new Transaction();
	fill(tx);
	const result = await client.signAndExecuteTransaction({ transaction: tx, signer, include: { effects: true, events: true, objectTypes: true } });
	const done = result.Transaction ?? result.FailedTransaction;
	assert.ok(done.status.success, JSON.stringify(done.status.error));
	await client.waitForTransaction({ digest: done.digest });
	const made = (type) => done.effects.changedObjects.find((o) => o.idOperation === 'Created' && done.objectTypes[o.objectId]?.endsWith(type));
	const pack = done.effects.changedObjects.find((o) => o.outputState === 'PackageWrite')?.objectId;
	return { ...done, made, pack };
}

// --- The package: first as it is on testnet since 23 December, then this one ----------------------------------------
const work = mkdtempSync(join(tmpdir(), 'lofi-chain-'));
function build(name, files) {
	const dir = join(work, name);
	mkdirSync(join(dir, 'sources'), { recursive: true });
	for (const file of ['Move.toml', ...files]) cpSync(join(MOVE, file), join(dir, file));
	const text = execFileSync(SUI, ['move', 'build', '--path', dir, '--build-env', 'testnet', '--dump-bytecode-as-base64'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, SUI_CONFIG_DIR: work } });
	return JSON.parse(text.slice(text.indexOf('{')));
}
const maker = new Ed25519Keypair();
const payer = new Ed25519Keypair(); // stands for Enoki (station.js)
const env = { KV_REST_API_URL: 'https://store.test', KV_REST_API_TOKEN: 'only-for-this-computer', ENOKI_PRIVATE_KEY: 'there-is-no-enoki-here', LOFI_STATS_PASSWORD: 'local-test-numbers' };
const referee = refereeOf({ storeToken: env.KV_REST_API_TOKEN });
await fund(maker, payer);

const v1 = build('v1', ['sources/leaderboard.move']);
const first = await send(maker, (tx) => tx.transferObjects([tx.publish(v1)], maker.toSuiAddress()));
const cap = first.made('::leaderboard::AdminCap').objectId;
say(`first version published: ${first.pack.slice(0, 10)}`);
await send(payer, (tx) => tx.moveCall({ target: '0x2::coin::send_funds', typeArguments: ['0x2::sui::SUI'], arguments: [tx.splitCoins(tx.gas, [50_000_000_000])[0], tx.pure.address(payer.toSuiAddress())] }));
const v2 = build('v2', ['sources/leaderboard.move', 'sources/runs.move']);
const second = await send(maker, (tx) => {
	const upgrade = tx.object(first.made('::package::UpgradeCap').objectId);
	const ticket = tx.moveCall({ target: '0x2::package::authorize_upgrade', arguments: [upgrade, tx.pure.u8(UpgradePolicy.COMPATIBLE), tx.pure.vector('u8', v2.digest)] });
	const receipt = tx.upgrade({ ...v2, package: first.pack, ticket });
	tx.moveCall({ target: '0x2::package::commit_upgrade', arguments: [upgrade, receipt] });
});
const hall = await send(maker, (tx) => tx.moveCall({ target: `${second.pack}::runs::create_hall`, arguments: [tx.object(cap), tx.pure.vector('u8', referee.getPublicKey().toRawBytes())] }));
const place = hall.made('::runs::Hall');
const ids = { network: 'localnet', node: NODE, first: first.pack, package: second.pack, hall: place.objectId, hallVersion: place.outputOwner.Shared.initialSharedVersion };
say(`upgraded to ${second.pack.slice(0, 10)}, hall ${ids.hall.slice(0, 10)}`);

// --- The server, as on Vercel, only that our own station pays --------------------------------------------------------
const ours = station(client, payer);
const chain = (config) => realChain(config, { pay: ours.pay });
const { enoki } = ours;
const store = fakeStore();
let log = [];
async function ask(handler, body, { password, ip = '1.2.3.4' } = {}) {
	const headers = new Headers({ host: 'lofi.test', origin: 'https://lofi.test', 'x-real-ip': ip, ...(password && { authorization: `Bearer ${password}` }) });
	const response = await handler({ url: 'https://lofi.test/', headers, text: async () => JSON.stringify(body) }, { env, fetch: store.fetch, chain, why: refusal, enoki, referee: publicReferee, ids });
	return { status: response.status, ...(await response.json()) };
}
console.log = console.error = (line) => log.push(line);

const wolves = (n) => [n, 0, 0, 0, 0, 0, 0];
const theHall = async () => Hall.parse((await client.getObject({ objectId: ids.hall, include: { content: true } })).object.content);
const theRun = async (id) => Run.parse((await client.getObject({ objectId: id, include: { content: true } })).object.content);
const begin = async (mode, level = 5) => {
	const run = await ask(openRun, { mode, level });
	assert.equal(run.status, 200, log.slice(-3).join('\n'));
	return { ...run, at: Date.now() };
};
const tell = (run, first, waves, over = false) => ask(tellRun, { ticket: run.ticket, first, waves, over });
async function claim(run, player) {
	const asked = await ask(claimRun, { ticket: run.ticket, address: player.toSuiAddress() });
	if (asked.status !== 200) return asked;
	const { signature } = await player.signTransaction(Buffer.from(asked.bytes, 'base64'));
	const sent = await ask(execute, { digest: asked.digest, signature });
	if (sent.status !== 200) return sent;
	const result = await client.waitForTransaction({ digest: sent.digest, include: { events: true } });
	return { ...sent, ...RunClaimed.parse(result.Transaction.events.find((e) => e.eventType.endsWith('::runs::RunClaimed')).bcs) };
}
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();

assert.deepEqual(await ask(whoIsTheReferee), { status: 200, referee: referee.toSuiAddress(), key: Buffer.from(referee.getPublicKey().toRawBytes()).toString('hex') });
assert.equal((await theHall()).referee, referee.toSuiAddress());

async function aRunInTheCanyon() {
	const run = await begin('canyon', 12);
	const open = Date.now() - run.at;
	assert.deepEqual(await ask(claimRun, { ticket: run.ticket, address: ada.toSuiAddress() }), { status: 400, error: 'run_refused' }); // it goes on
	assert.deepEqual(await tell(run, 1, [{ fallen: wolves(1), slams: 0, ms: 600_000 }]), { status: 425, error: 'too_early' });
	await sleep(1500);
	const at = Date.now();
	assert.deepEqual(await tell(run, 1, [{ fallen: wolves(1), slams: 0, ms: 1500 }]), { status: 200, told: 1, over: false, score: 350, kills: 1 });
	say(`a wave is told in ${Date.now() - at} ms`);
	await sleep(1500);
	const more = [{ fallen: wolves(2), slams: 1, ms: 3400 }, { fallen: [1, 1, 0, 0, 0, 0, 0], slams: 0, ms: 5400 }];
	await sleep(1500);
	assert.deepEqual(await tell(run, 2, more), { status: 200, told: 3, over: false, score: 2150, kills: 5 });
	// the answer got lost: the same again, and then with one more
	assert.deepEqual(await tell(run, 2, more), { status: 200, told: 3, over: false, score: 2150, kills: 5 });
	assert.deepEqual(await tell(run, 2, [...more, { fallen: wolves(2), slams: 2, ms: 6000 }], true), { status: 400, error: 'run_refused' }); // nobody is that fast
	const end = [...more, { fallen: wolves(2), slams: 2, ms: 7300 }];
	assert.deepEqual(await tell(run, 2, end, true), { status: 200, told: 4, over: true, score: 2450, kills: 7 });
	assert.deepEqual(await tell(run, 2, end, true), { status: 200, told: 4, over: true, score: 2450, kills: 7 });
	// what is on Sui stays as it is
	assert.deepEqual(await tell(run, 1, [{ fallen: wolves(1), slams: 1, ms: 1500 }]), { status: 400, error: 'run_refused' });
	assert.deepEqual(await tell(run, 5, [{ fallen: wolves(1), slams: 1, ms: 9000 }]), { status: 400, error: 'run_refused' });
	const sui = await theRun(run.run);
	assert.deepEqual([sui.number, sui.mode, sui.level, sui.player, sui.waves.length, sui.waves[1].points, sui.waves[2].fallen], [run.number, 0, 12, null, 4, 750, [1, 1, 0, 0, 0, 0, 0]]);
	assert.ok(sui.opened_at_ms === run.openedAt && sui.closed_at_ms > sui.waves[1].told_at_ms && sui.waves[1].told_at_ms > sui.opened_at_ms);
	const taken = await claim(run, ada);
	assert.deepEqual([taken.status, taken.rank, taken.player, taken.mode], [200, 1, ada.toSuiAddress(), 0]);
	assert.deepEqual(await claim(run, ada), { status: 400, error: 'run_refused' }); // once is enough
	assert.equal((await theRun(run.run)).player, ada.toSuiAddress());
	return `a run in the canyon: opened in ${open} ms, 2,450 points, claimed with a real signature`;
}

async function madeUpRuns() {
	const run = await begin('canyon');
	assert.deepEqual(await tell(run, 1, [{ fallen: wolves(2), slams: 0, ms: 1500 }]), { status: 400, error: 'run_refused' }); // one too many
	assert.deepEqual(await tell(run, 2, [{ fallen: wolves(1), slams: 0, ms: 1500 }]), { status: 400, error: 'run_refused' }); // where is the first?
	assert.deepEqual(await tell(run, 1, [{ fallen: wolves(1), slams: 0, ms: 900 }]), { status: 400, error: 'run_refused' }); // too fast
	assert.deepEqual(await tell({ ticket: run.ticket.replace('canyon', 'hunt') }, 1, [{ fallen: wolves(1), slams: 0, ms: 1500 }]), { status: 400, error: 'bad_ticket' });
	const why = log.map((l) => JSON.parse(l)).filter((l) => l.run === run.run && l.refused).map((l) => l.refused);
	assert.deepEqual(why, ['ETooManyFallen', 'EWrongWave', 'ETooFast']);
	return `made-up waves are refused, each for its own reason: ${why.join(', ')}`;
}

async function hunts() {
	const [long, short] = await Promise.all([begin('hunt', 9), begin('hunt', 3)]);
	assert.notEqual(long.number, short.number);
	await sleep(3000);
	assert.equal((await tell(short, 1, [{ fallen: wolves(2), slams: 0, ms: 3000 }], true)).over, true);
	assert.equal((await claim(short, bola)).rank, 1);
	await sleep(long.at + 25_000 - Date.now());
	assert.deepEqual(await tell(long, 1, [{ fallen: [3, 0, 0, 0, 1, 1, 0], slams: 1, ms: 25_000 }]), { status: 200, told: 1, over: false, score: 0, kills: 5 });
	assert.equal((await tell(long, 2, [{ fallen: wolves(0), slams: 0, ms: 26_500 }], true)).over, true);
	assert.equal((await claim(long, ada)).rank, 1);
	const board = (await theHall()).hunt;
	assert.deepEqual(board.map((p) => [p.player, p.run, p.time_ms, p.wave, p.level]), [[ada.toSuiAddress(), long.run, 26_500, 2, 9], [bola.toSuiAddress(), short.run, 3000, 1, 3]]);
	// and one taken off
	assert.deepEqual(await ask(removeRun, { address: bola.toSuiAddress(), mode: 'hunt' }, { password: 'wrong' }), { status: 401, error: 'wrong_password' });
	assert.deepEqual(await ask(removeRun, { address: bola.toSuiAddress(), mode: 'hunt' }, { password: env.LOFI_STATS_PASSWORD }), { status: 200 });
	assert.deepEqual((await theHall()).hunt.map((p) => p.player), [ada.toSuiAddress()]);
	return 'two hunts at once, one of them through its first 25 seconds, and one taken off again';
}

for (const done of await Promise.all([aRunInTheCanyon(), madeUpRuns(), hunts()])) say(`ok: ${done}`);
assert.equal((await theHall()).opened, 4);
const wrong = log.map((l) => JSON.parse(l)).filter((l) => l.result === 'failed');
assert.deepEqual(wrong, []);
if (keep) writeFileSync(join(MOVE, '..', 'web', 'tests', 'on_chain.json'), JSON.stringify({ ids, cap, maker: maker.getSecretKey(), station: payer.getSecretKey() }, null, '\t'));
rmSync(work, { recursive: true });
say('all of it holds on a real Sui network');
