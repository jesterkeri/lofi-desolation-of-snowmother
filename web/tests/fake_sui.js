// A tiny Sui for tests and for the local server: one hall and the runs in it. The rules of ../../move/sources/runs.move once more, in JavaScript, with the same names for what they
// refuse. (tests/on_chain.mjs tries the real contract, on a real network.)
import { TransactionDataBuilder, Transaction } from '@mysten/sui/transactions';
import { normalizeSuiAddress, toBase64 } from '@mysten/sui/utils';
import { verifyTransactionSignature } from '@mysten/sui/verify';

import { chain as realChain } from '../lib/chain.js';
import { Hall, MODES, Run, RunClaimed } from '../lib/run_types.js';

export const id = (byte) => `0x${byte.repeat(32)}`;
/** Where it all is, instead of lib/ids.js. */
export const FAKE_IDS = { network: 'testnet', first: id('11'), package: id('12'), hall: id('22'), hallVersion: '42' };
export const RULES = {
	points: [100, 200, 250, 300, 150, 150, 1000],
	slam_points: 50,
	wave_points: 250,
	strength: [1, 2, 2, 3, 2, 2, 0],
	wave_strength: [1, 2, 3, 4, 5, 7, 8, 10, 11, 13, 15, 17],
	more_strength: 2,
	mammoths: 2,
	least_wave_ms: 1_500,
	least_enemy_ms: 400,
	hunt_wave_ms: 25_000,
	hunt_most: 60,
};
const refuse = (name) => {
	throw Object.assign(new Error(`MoveAbort: ${name}`), { executionError: { MoveAbort: { abortCode: '1', cleverError: { constantName: name } } } });
};
const sum = (list) => list.reduce((all, n) => all + n, 0);
const GAS = [{ objectId: id('44'), version: '1', digest: '4vJ9JU1bJJE96FWSJKvHsmmFADCg4gpZQff4P3bkLKi' }];

export function fakeSui({ now = Date.now } = {}) {
	const hall = { id: FAKE_IDS.hall, version: 1, referee: id('00'), referee_key: [], rules: RULES, opened: 0, canyon: [], hunt: [] };
	const runs = new Map();
	const done = []; // every transaction: { digest, sender, at, run }
	const waiting = new Map(); // digest -> what a player is to sign
	const events = new Map(); // digest -> [{ eventType, bcs }]
	let referee; // the real chain.js, for its key and for the call a player signs

	const note = (sender, run) => {
		const digest = `${done.length + 1}`.padStart(8, '1').padEnd(43, 'A').replaceAll('0', 'z');
		done.push({ digest, sender, at: now(), run });
		return digest;
	};
	const get = (run) => runs.get(run) ?? refuse('no such object');

	/** write() in the contract. */
	function write(run, wave, { fallen, slams, ms }, cleared) {
		const { rules } = run;
		if (run.closed_at_ms) refuse('ERunIsOver');
		if (wave !== run.waves.length + 1) refuse('EWrongWave');
		if (fallen.length !== rules.points.length) refuse('EWrongKinds');
		if (ms > now() - run.opened_at_ms + 2_000) refuse('EAheadOfTheClock');
		const many = sum(fallen);
		if (slams > many) refuse('ETooManySlams');
		let points = 0;
		if (run.mode === 0) {
			const most = rules.wave_strength[wave - 1] ?? rules.wave_strength.at(-1) + (wave - rules.wave_strength.length) * rules.more_strength;
			if (sum(fallen.map((n, kind) => n * rules.strength[kind])) > most) refuse('ETooManyFallen');
			if (run.mammoths + fallen[6] > Math.floor(wave / 10) * rules.mammoths) refuse('ETooManyMammoths');
			if (cleared && !many) refuse('ENobodyFell');
			if (ms < run.time_ms + (many ? rules.least_wave_ms + (many - 1) * rules.least_enemy_ms : 0)) refuse('ETooFast');
			points = sum(fallen.map((n, kind) => n * rules.points[kind])) + slams * rules.slam_points + (cleared ? wave * rules.wave_points : 0);
		} else {
			if (many > rules.hunt_most) refuse('ETooManyFallen');
			if (ms < run.time_ms || ms < (cleared ? wave : wave - 1) * rules.hunt_wave_ms) refuse('ETooFast');
			if (!cleared && ms > wave * rules.hunt_wave_ms) refuse('EWaveMissing');
		}
		run.score += points;
		run.kills += many;
		run.mammoths += fallen[6];
		run.time_ms = ms;
		run.waves.push({ told_at_ms: now(), time_ms: ms, fallen: [...fallen], slams, points });
		if (!cleared) run.closed_at_ms = now();
	}

	const self = {
		hall,
		runs,
		done,
		works: true, // false: Sui, or Enoki, doesn't answer
		/** What a run on a leaderboard is worth there. */
		worth: (mode, it) => (mode === 0 ? it.score : it.time_ms),

		open(mode, level) {
			hall.opened += 1;
			const made = `0x${(0xe0000 + hall.opened).toString(16).padStart(64, '0')}`;
			const run = { id: made, number: hall.opened, mode: MODES.indexOf(mode), level, referee: hall.referee, rules: RULES, opened_at_ms: now(), closed_at_ms: 0, waves: [], score: 0, kills: 0, mammoths: 0, time_ms: 0, player: null };
			runs.set(made, run);
			note(hall.referee, made);
			return { id: made, version: '7', number: run.number, openedAt: run.opened_at_ms };
		},

		/** All of it, or nothing. */
		tell({ id: which }, { first, waves, over }) {
			const next = structuredClone(get(which));
			waves.forEach((wave, i) => write(next, first + i, wave, !(over && i === waves.length - 1)));
			runs.set(which, next);
			note(hall.referee, which);
		},

		claim(which, player) {
			const run = get(which);
			if (!run.closed_at_ms) refuse('ERunGoesOn');
			if (run.player) refuse('EAlreadyClaimed');
			if (run.mode === 0 ? !run.score : run.time_ms < 1000) refuse('ENothingToRank');
			run.player = player;
			const board = hall[MODES[run.mode]];
			const worth = self.worth(run.mode, run);
			const old = board.findIndex((p) => p.player === player);
			let rank = 0;
			if (old < 0 || self.worth(run.mode, board[old]) < worth) {
				if (old >= 0) board.splice(old, 1);
				const at = board.findIndex((p) => self.worth(run.mode, p) < worth);
				rank = (at < 0 ? board.length : at) + 1;
				board.splice(rank - 1, 0, { player, run: which, number: run.number, score: run.score, wave: run.waves.length, kills: run.kills, time_ms: run.time_ms, level: run.level, closed_at_ms: run.closed_at_ms });
				if (board.length > 100) board.pop();
				if (rank > 100) rank = 0;
			}
			const digest = note(player, which);
			events.set(digest, [{ eventType: `${FAKE_IDS.package}::runs::RunClaimed`, bcs: RunClaimed.serialize({ run: which, mode: run.mode, player, rank }).toBytes() }]);
			return { digest, rank };
		},

		remove(mode, player) {
			const at = hall[mode].findIndex((p) => p.player === player);
			if (at < 0) refuse('ENotOnTheBoard');
			hall[mode].splice(at, 1);
		},

		/** For lib/runs.js, in place of lib/chain.js. */
		chain(config) {
			referee ??= realChain(config);
			hall.referee = referee.referee.address;
			const working = (work) => async (...all) => {
				if (!self.works) throw new Error('Sui does not answer');
				return work(...all);
			};
			return { referee: referee.referee, open: working(self.open), tell: working(self.tell), look: working((run) => structuredClone(get(run.id))), claim: working(referee.claim), remove: working(self.remove) };
		},

		/** For lib/runs.js and lib/server.js, in place of Enoki: tries the call out, adds itself as the one who pays, and sends what has really been signed. */
		enoki: () => ({
			async createSponsoredTransaction({ transactionKindBytes, sender }) {
				if (!self.works) throw new Error('Enoki does not answer');
				const tx = Transaction.fromKind(transactionKindBytes);
				const call = tx.getData().commands[0].MoveCall;
				const which = tx.getData().inputs.map((i) => i.Object?.SharedObject?.objectId).find((o) => runs.has(o));
				if (call.function !== 'claim' || !which) throw new Error('that is no claim');
				const run = get(which);
				if (!run.closed_at_ms) refuse('ERunGoesOn');
				if (run.player) refuse('EAlreadyClaimed');
				tx.setSender(sender);
				tx.setGasOwner(id('33'));
				tx.setGasPrice(1000);
				tx.setGasBudget(5_000_000);
				tx.setGasPayment(GAS);
				const bytes = await tx.build();
				const digest = TransactionDataBuilder.getDigestFromBytes(bytes);
				waiting.set(digest, { bytes, which, sender });
				return { bytes: toBase64(bytes), digest };
			},
			async executeSponsoredTransaction({ digest, signature }) {
				if (!self.works) throw new Error('Enoki does not answer');
				const { bytes, which, sender } = waiting.get(digest);
				await verifyTransactionSignature(bytes, signature, { address: sender, offline: true });
				const { digest: noted } = self.claim(which, sender);
				events.set(digest, events.get(noted));
				done.at(-1).digest = digest;
				return { digest };
			},
		}),

		/** What the page asks a Sui node, in place of SuiGrpcClient (stub_grpc.js). */
		node: {
			async getObject({ objectId }) {
				if (!self.works) throw new Error('Sui does not answer');
				const which = normalizeSuiAddress(objectId);
				const content = which === FAKE_IDS.hall ? Hall.serialize(hall) : Run.serialize(get(which));
				return { object: { content: content.toBytes() } };
			},
			async waitForTransaction({ digest }) {
				return { Transaction: { status: { success: true }, events: events.get(digest) ?? [] } };
			},
		},

		/** Sui's public index (GraphQL), as far as proof.html asks it: numbers come as text and bytes as base64. */
		index({ query, variables: v }) {
			const text = (it) => (Array.isArray(it) ? it.map(text) : it && typeof it === 'object' ? Object.fromEntries(Object.entries(it).map(([k, x]) => [k, text(x)])) : typeof it === 'number' ? String(it) : it);
			const run = (which) => {
				const it = structuredClone(get(which));
				const json = text(it);
				json.waves.forEach((wave, i) => Object.assign(wave, { fallen: toBase64(Uint8Array.from(it.waves[i].fallen)), slams: it.waves[i].slams }));
				return { address: which, asMoveObject: { contents: { json: { ...json, mode: it.mode, level: it.level } } } };
			};
			if (query.includes('RunOpened') || v.type) {
				return { events: { nodes: [...runs.values()].slice(-v.last).map((r) => ({ contents: { json: { run: r.id, number: String(r.number), mode: r.mode } } })) } };
			}
			if (v.keys) return { multiGetObjects: v.keys.map(({ address }) => run(address)) };
			if (v.run) {
				const nodes = runs.has(v.run) ? done.filter((d) => d.run === v.run).map((d) => ({ digest: d.digest, sender: { address: d.sender }, effects: { timestamp: new Date(d.at).toISOString() } })) : [];
				return { object: runs.has(v.run) ? run(v.run) : null, transactions: { pageInfo: { hasNextPage: false, endCursor: null }, nodes } };
			}
			return { object: { address: FAKE_IDS.hall, asMoveObject: { contents: { json: text(hall) } } } };
		},
	};
	return self;
}

