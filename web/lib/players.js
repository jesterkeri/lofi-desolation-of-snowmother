// Counting players. Guests count too.
//
// The page makes up a random number for each browser and sends only that, once when someone starts playing and once for
// every survival run. No names, no wallet addresses, no IP addresses. Unique players are counted with Redis's
// HyperLogLog, which keeps a small sketch instead of the list of numbers, so it is right to about 1%.
//
// These are honest-page numbers: a script can still invent players, up to `newPerNetworkPerDay` from one network.

import { createHash, timingSafeEqual } from 'node:crypto';

import { answer, COMMANDS_PER_MONTH, count, DAY, hashIp, monthKey, readBody, readStore, Refusal, store, today } from './server.js';

export const PLAY_CAPS = {
	perMinute: 20, // requests from one network
	newPerNetworkPerDay: 200, // different players from one network; phone companies put many people behind one
	statsPerMinute: 10, // tries at the numbers page
};

const KEEP_DAYS = 400;
const NOW_SECONDS = 300; // "playing now" = seen in this piece of 5 minutes or the one before
const SHOW_DAYS = 14;

const piece = (now) => Math.floor(now / 1000 / NOW_SECONDS);

/** POST /api/play { id, what: "open" | "run" } -> {} */
export function play(request, { env, fetch, now = Date.now() }) {
	return answer(
		'play',
		async (log) => {
			const config = readStore(env);
			const ip = hashIp(config, request);
			await count(config, fetch, [
				{ key: `play-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: PLAY_CAPS.perMinute, code: 'slow_down' },
			], now);
			const { id, what } = await readBody(request, 200);
			if (typeof id !== 'string' || !/^[0-9a-f]{32}$/.test(id)) throw new Refusal(400, 'bad_id');
			if (what !== 'open' && what !== 'run') throw new Refusal(400, 'bad_event');
			log.what = what;

			const day = today(now);
			const fromHere = `play-from:${day}:${ip}`;
			const [, , players] = await store(config, fetch, [
				['PFADD', fromHere, id],
				['EXPIRE', fromHere, 2 * DAY],
				['PFCOUNT', fromHere],
			], now);
			if (players > PLAY_CAPS.newPerNetworkPerDay) throw new Refusal(429, 'daily_limit');

			const recent = `players:now:${piece(now)}`;
			const commands = [
				['PFADD', 'players:all', id],
				['PFADD', `players:day:${day}`, id],
				['EXPIRE', `players:day:${day}`, KEEP_DAYS * DAY],
				['PFADD', recent, id],
				['EXPIRE', recent, 3 * NOW_SECONDS],
			];
			if (what === 'run') {
				commands.push(['INCR', 'runs:all'], ['INCR', `runs:day:${day}`], ['EXPIRE', `runs:day:${day}`, KEEP_DAYS * DAY]);
			}
			await store(config, fetch, commands, now);
			return {};
		},
		'not_counted',
	);
}

export const digest = (text) => createHash('sha256').update(text).digest();

/** GET /api/stats, with the password from LOFI_STATS_PASSWORD -> { players, runs, now, days: [{ day, players, runs }] } */
export function stats(request, { env, fetch, now = Date.now() }) {
	return answer(
		'stats',
		async () => {
			const config = readStore(env);
			const password = (env.LOFI_STATS_PASSWORD ?? '').trim();
			if (password.length < 12) {
				console.error('not set up, check LOFI_STATS_PASSWORD (12 letters or more)');
				throw new Refusal(503, 'not_set_up');
			}
			await count(config, fetch, [
				{
					key: `stats-min:${Math.floor(now / 60_000)}:${hashIp(config, request)}`,
					seconds: 120,
					max: PLAY_CAPS.statsPerMinute,
					code: 'slow_down',
				},
			], now);
			const given = /^Bearer (.+)$/.exec(request.headers.get('authorization') ?? '')?.[1] ?? '';
			if (!timingSafeEqual(digest(given), digest(password))) throw new Refusal(401, 'wrong_password');

			const days = Array.from({ length: SHOW_DAYS }, (_, i) => today(now - i * DAY * 1000));
			const [used, players, runs, playing, ...perDay] = await store(config, fetch, [
				['GET', monthKey(now)],
				['PFCOUNT', 'players:all'],
				['GET', 'runs:all'],
				['PFCOUNT', `players:now:${piece(now)}`, `players:now:${piece(now) - 1}`],
				...days.flatMap((day) => [
					['PFCOUNT', `players:day:${day}`],
					['GET', `runs:day:${day}`],
				]),
			], now);
			return {
				players: Number(players),
				runs: Number(runs ?? 0),
				now: Number(playing),
				usedPercent: Math.ceil((Number(used) * 100) / COMMANDS_PER_MONTH),
				days: days.map((day, i) => ({ day, players: Number(perDay[i * 2]), runs: Number(perDay[i * 2 + 1] ?? 0) })),
			};
		},
		'failed',
	);
}
