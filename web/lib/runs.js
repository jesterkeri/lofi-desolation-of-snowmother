// The rules behind /api/run: both kinds of survival, written to Sui while they are played. Nothing here imports a package, so they can be tested with plain Node.
//
// When a run begins the page asks for one, and the server opens it on Sui. After every wave the page says who has fallen, and at the end that Lofi has. The server passes that on and signs
// it, and Enoki pays. Sui keeps the time, adds up the points and refuses what can't be (../../move/sources/runs.move). When it is over the player signs that it is theirs (claimRun), and
// it takes its place on a leaderboard, which is on Sui too.
//
// The page proves that a run is its own with a ticket: the run's ID, sealed, so only we can make one. We keep nothing about a run ourselves.
import { createHmac, timingSafeEqual } from 'node:crypto';

import { IDS } from './ids.js';
import { askedByUs } from './profiles.js';
import { answer, CAPS, count, countIp, DAY, DIGEST, hashIp, ID, PENDING_SECONDS, readBody, readConfig, readStore, Refusal, store, today } from './server.js';

export const TOP_LEVEL = 30; // scripts/story/growth.gd
export const KINDS = 7; // as many numbers as there are kinds of enemies (run_types.js)
export const WAVES_AT_ONCE = 40; // told in one transaction
export const TICKET_MS = 12 * 3_600_000;
// (a whole room, or a mobile network, may share one internet address)
export const RUN_CAPS = { opensPerMinute: 12, opensPerDay: 400, everyonePerDay: 2_000, newsPerMinute: 150 };

const minute = (now) => Math.floor(now / 60_000);
const whole = (n, most) => Number.isSafeInteger(n) && n >= 0 && n <= most;

// --- The ticket ----------------------------------------------------------------------------------------------------

const TICKET = /^(0x[0-9a-f]{64})\.(\d{1,19})\.(canyon|hunt)\.(\d{13})\.([0-9a-f]{40})$/;
const seal = (config, text) => createHmac('sha256', config.storeToken).update(`a run on Sui: ${text}`).digest('hex').slice(0, 40);

export function makeTicket(config, { id, version, mode, openedAt }) {
	const text = [id, version, mode, openedAt].join('.');
	return `${text}.${seal(config, text)}`;
}

/** -> { id, version, mode, openedAt } */
export function readTicket(config, ticket, now) {
	const [, id, version, mode, openedAt, sealed] = TICKET.exec(typeof ticket === 'string' ? ticket : '') ?? [];
	if (!id || !timingSafeEqual(Buffer.from(sealed), Buffer.from(seal(config, [id, version, mode, openedAt].join('.'))))) throw new Refusal(400, 'bad_ticket');
	if (now - Number(openedAt) > TICKET_MS) throw new Refusal(410, 'old_ticket');
	return { id, version, mode, openedAt: Number(openedAt) };
}

// --- What the page tells -------------------------------------------------------------------------------------------

/** { first, waves: [{ fallen, slams, ms }], over }: the waves from number `first` on. Only the shape is looked at here. Whether it can be true is for Sui to say. */
export function readNews({ first, waves, over }) {
	const fine =
		whole(first, 100_000) && first >= 1 && typeof over === 'boolean' && Array.isArray(waves) && waves.length >= 1 && waves.length <= WAVES_AT_ONCE &&
		waves.every((w) => w && Array.isArray(w.fallen) && w.fallen.length === KINDS && w.fallen.every((n) => whole(n, 255)) && whole(w.slams, 255) && whole(w.ms, 86_400_000));
	if (!fine) throw new Refusal(400, 'bad_run');
	return { first, over, waves: waves.map(({ fallen, slams, ms }) => ({ fallen: [...fallen], slams, ms })) };
}

/** What the page needs to know of a run on Sui. */
const told = (run) => ({ told: run.waves.length, over: run.closed_at_ms > 0, score: run.score, kills: run.kills });

/** Does this run have that wave already, just as it is told now? Then only our answer was lost on its way. */
const has = (run, number, { fallen, slams, ms }) => {
	const wave = run.waves[number - 1];
	return wave !== undefined && wave.time_ms === ms && wave.slams === slams && fallen.every((n, i) => wave.fallen[i] === n);
};

/** Tells Sui, and gives back the run as it stands there then. What it has already is left out, and what it can't believe is refused. */
async function pass(sui, run, news, why, log) {
	const { first, waves, over } = news;
	try {
		await sui.tell(run, news);
		return await sui.look(run);
	} catch (error) {
		const reason = (log.refused = why(error) || undefined);
		const is = await sui.look(run);
		const known = is.waves.length - (first - 1); // so many of these waves it has
		if (known > 0 && waves.slice(0, known).every((wave, i) => has(is, first + i, wave))) {
			if (known < waves.length) return pass(sui, run, { over, first: first + known, waves: waves.slice(known) }, why, log);
			const ended = is.closed_at_ms > 0 && known === waves.length;
			if (ended === over) return is;
		}
		if (reason === 'EAheadOfTheClock') throw new Refusal(425, 'too_early'); // (in a moment it will be true)
		if (reason) throw new Refusal(400, 'run_refused');
		throw error;
	}
}

// --- The requests --------------------------------------------------------------------------------------------------

/** GET /api/run -> { referee, key }: the address that writes the runs, and its public key. The hall on Sui says the same. */
export function whoIsTheReferee(request, { env, referee }) {
	return answer(
		'referee',
		async () => {
			const { address, key } = referee(readStore(env));
			return { referee: address, key };
		},
		'failed',
	);
}

/** POST /api/run { mode, level } -> { ticket, run, number, openedAt }: survival begins. */
export function openRun(request, { env, fetch, now = Date.now(), chain, ids = IDS }) {
	return answer(
		'run-open',
		async (log) => {
			const config = readConfig(env, ids);
			const { mode, level } = await readBody(request, 200);
			if (!['canyon', 'hunt'].includes(mode) || !whole(level, TOP_LEVEL) || level < 1) throw new Refusal(400, 'bad_run');
			const ip = hashIp(config, request);
			await count(config, fetch, [
				{ key: `run-min:${minute(now)}:${ip}`, seconds: 120, max: RUN_CAPS.opensPerMinute, code: 'slow_down' },
				{ key: `run-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: RUN_CAPS.opensPerDay, code: 'daily_limit' },
				{ key: `run-all:${today(now)}`, seconds: 2 * DAY, max: RUN_CAPS.everyonePerDay, code: 'game_daily_limit' },
			], now);
			const run = await chain(config).open(mode, level);
			log.run = run.id;
			return { ticket: makeTicket(config, { ...run, mode }), run: run.id, number: run.number, openedAt: run.openedAt };
		},
		'run_failed',
	);
}

/**
 * PUT /api/run { ticket, first, waves, over } -> { told, over, score, kills }: how many waves Sui knows now, and what it has added up.
 * An answer can get lost on its way, so the page may send the same waves again: what Sui has already is left out.
 */
export function tellRun(request, { env, fetch, now = Date.now(), chain, why, ids = IDS }) {
	return answer(
		'run-news',
		async (log) => {
			const config = readConfig(env, ids);
			const body = await readBody(request, 20_000);
			const run = readTicket(config, body.ticket, now);
			const news = readNews(body);
			Object.assign(log, { run: run.id, first: news.first, waves: news.waves.length, over: news.over });
			await count(config, fetch, [{ key: `run-news:${minute(now)}:${hashIp(config, request)}`, seconds: 120, max: RUN_CAPS.newsPerMinute, code: 'slow_down' }], now);
			return told(await pass(chain(config), run, news, why, log));
		},
		'run_failed',
	);
}

/**
 * POST /api/sponsor { ticket, address } -> { bytes, digest }: a player takes a run that is over. They sign these bytes and send them to /api/execute.
 * Whoever holds the ticket has played the run, so whoever they say it was may have it. `enoki(config)` gives an EnokiClient.
 */
export function claimRun(request, { env, fetch, now = Date.now(), chain, enoki, why, ids = IDS }) {
	return answer('sponsor', async (log) => {
		const config = readConfig(env, ids);
		const ip = (log.ip = hashIp(config, request));
		await countIp(config, fetch, now, ip);
		const { ticket, address } = await readBody(request, 1_000);
		if (typeof address !== 'string' || !ID.test(address)) throw new Refusal(400, 'bad_address');
		const run = readTicket(config, ticket, now);
		Object.assign(log, { address, run: run.id });

		// Only looked at here and counted in execute(), once the player has signed. Otherwise anyone could use up
		// someone else's runs by typing their address.
		const [mine, all] = await store(config, fetch, [
			['GET', `address:${today(now)}:${address}`],
			['GET', `all:${today(now)}`],
		], now);
		if (Number(mine ?? 0) >= CAPS.addressPerDay) throw new Refusal(429, 'daily_limit');
		if (Number(all ?? 0) >= CAPS.everyonePerDay) throw new Refusal(429, 'game_daily_limit');

		let made;
		try {
			made = await enoki(config).createSponsoredTransaction({
				network: config.network, // Enoki uses MAINNET when this is left out
				transactionKindBytes: await chain(config).claim(run, address),
				sender: address,
				// No allowedMoveCallTargets: the Portal's fixed list decides, with the per-request option switched off.
			});
		} catch (error) {
			if (!why(error)) throw error;
			log.refused = why(error);
			throw new Refusal(400, 'run_refused'); // (taken already, or not over yet)
		}
		const { bytes, digest } = made;
		if (!bytes || !DIGEST.test(digest)) throw new Error('unexpected answer from Enoki');
		await store(config, fetch, [['SET', `pending:${digest}`, address, 'EX', PENDING_SECONDS]], now);
		return { bytes, digest };
	});
}

/** DELETE /api/run { address, mode }, with the numbers page's password: takes a player's run off a leaderboard. They may claim another one. */
export function removeRun(request, { env, fetch, now = Date.now(), chain, ids = IDS }) {
	return answer(
		'run-remove',
		async (log) => {
			const config = readConfig(env, ids);
			const { address, mode } = await askedByUs(config, request, { env, fetch, now });
			if (!['canyon', 'hunt'].includes(mode)) throw new Refusal(400, 'bad_run');
			Object.assign(log, { address, mode });
			await chain(config).remove(mode, address);
			return {};
		},
		'run_failed',
	);
}
