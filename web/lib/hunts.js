// The hunt's ranking: who has held out the longest (scripts/modes/hunt.gd). It is kept in our own store, not on the chain, and everybody can read it.
//
// A hunt is timed twice. When it begins, the page asks for a ticket. That says when it was, and it is sealed, so only we can make one. When the hunt is over the ticket comes back
// with the game's numbers. No hunt can be longer than the time that has really passed since then, and a ticket is good for one hunt. The numbers themselves come from the player's
// browser, as the canyon's do, so somebody can still make one up. But whoever makes up half an hour has to wait half an hour first.
//
// Whose hunt it is stands in the cookie of the saved games (saves.js). Only a player who has signed once gets a place. A guest signs in first.
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';

import { askedByUs, profileKey } from './profiles.js';
import { whose } from './saves.js';
import { answer, count, DAY, hashIp, readBody, readStore, Refusal, store, today } from './server.js';
import { checkAgain, shownYeti, yetiKey } from './yetis.js';

// From the game: scripts/modes/hunt.gd and scripts/story/growth.gd. tests/hunt.test.js reads them there, so that nobody can change one side alone.
export const WAVE_MS = 25_000;
export const TOP_LEVEL = 30;
const PARTY = 5; // the largest party
const WAIT_MS = 2_000; // the shortest wait between two parties
const GIANTS_MS = 14 * WAVE_MS; // when the wave of the first mammoth begins
const GIANT_MS = 14_000; // from one mammoth to the next

export const SHOWN = 20; // rows of the ranking
export const PLACES = 500; // players who are kept in it
export const LONGEST_MS = 6 * 3_600_000;
export const TICKET_MS = 7 * 3_600_000; // an hour more than the longest hunt, for a rest in between and for signing in at the end
const SHORTEST_MS = 1_000;
const SPARE_MS = 2_000; // two clocks are never quite the same
const KEEP = 400 * DAY; // since their last hunt
// (a whole room, or a mobile network, may share one internet address)
export const HUNT_CAPS = { perMinute: 60, perNetworkPerDay: 2000, perPlayerPerDay: 60, readsPerMinute: 60 };

const BOARD = 'hunt:board'; // address -> ms of their best hunt
const key = (address) => `hunt:of:${address}`; // { ms, kills, level, at } of that same hunt
const LIST = ['ZRANGE', BOARD, 0, SHOWN - 1, 'REV', 'WITHSCORES'];

const parse = (text) => (typeof text === 'string' ? JSON.parse(text) : null);
const minute = (now) => Math.floor(now / 60_000);

/** The address of the player behind this request, "" for a guest and for nobody. */
function ranked(config, request) {
	const id = whose(config, request);
	return id[0] === 'p' ? `0x${id.slice(1)}` : '';
}

// --- What a hunt can be -------------------------------------------------------------------------------------------

/** The wave he fell in. A new one comes every WAVE_MS, so the game doesn't have to send it. */
export const waveAt = (ms) => 1 + Math.floor(ms / WAVE_MS);

/**
 * More than this a hunt can't send him. Party follows party, with five in the largest. The next one waits at least two seconds, and so little only when one of those before has lost his
 * trail. That one is gone and can't be beaten, so there are at most four new ones for every wait. From the mammoths' wave on the waits may go by twice as fast, and every 14 seconds a
 * mammoth may come too. Nobody gets near this: the strongest robot (tests/soak_hunt.gd) beat 219 in ten minutes, and this lets 1,723 through. It only keeps silly numbers out.
 */
export function mostKills(ms) {
	const late = Math.max(ms - GIANTS_MS, 0);
	return PARTY + Math.ceil((ms + late) / WAIT_MS) * (PARTY - 1) + Math.ceil(late / GIANT_MS);
}

/** `passed` = ms since the ticket. The game's clock stands still in a pause, so a real hunt is never longer than that. */
export function readHunt({ ms, kills, level }, passed) {
	for (const n of [ms, kills, level]) {
		if (!Number.isSafeInteger(n) || n < 0) throw new Refusal(400, 'bad_run');
	}
	const possible = ms >= SHORTEST_MS && ms <= LONGEST_MS && ms <= passed + SPARE_MS && kills <= mostKills(ms) && level >= 1 && level <= TOP_LEVEL;
	if (!possible) throw new Refusal(400, 'impossible_run');
	return { ms, kills, level };
}

// --- The ticket: when a hunt began ---------------------------------------------------------------------------------

const TICKET = /^(\d{13})\.([0-9a-f]{32})\.([0-9a-f]{40})$/;
const seal = (config, text) => createHmac('sha256', config.storeToken).update(`a hunt began: ${text}`).digest('hex').slice(0, 40);

/** POST /api/save/hunt { begin: true } -> { ticket }. Anybody may ask: whose hunt it is counts only at the end. It costs no store command. */
export function beginHunt(request, { env, now = Date.now() }) {
	return answer(
		'hunt-begin',
		async () => {
			const config = readStore(env);
			const { begin } = await readBody(request, 100);
			if (begin !== true) throw new Refusal(400, 'bad_json');
			const text = `${now}.${randomBytes(16).toString('hex')}`;
			return { ticket: `${text}.${seal(config, text)}` };
		},
		'failed',
	);
}

function readTicket(config, ticket, now) {
	const [, at, id, sealed] = TICKET.exec(typeof ticket === 'string' ? ticket : '') ?? [];
	if (!at || !timingSafeEqual(Buffer.from(sealed), Buffer.from(seal(config, `${at}.${id}`)))) throw new Refusal(400, 'bad_ticket');
	const passed = now - Number(at);
	if (passed > TICKET_MS) throw new Refusal(410, 'old_ticket');
	return { id, passed };
}

// --- The ranking ---------------------------------------------------------------------------------------------------

/**
 * { entries, you }: the first of the ranking with their names and faces, and the row of whoever asks, however far down it is. `top` = the answer to LIST, `me` = { address, ms } or null.
 * Whoever has the same time has the same place. A hunt whose 400 days are over is taken out as soon as it would be shown.
 */
async function ranking(config, fetch, now, top, me) {
	const flat = top.flat(); // address, ms, address, ms, ...
	const first = Array.from({ length: flat.length / 2 }, (_, i) => ({ address: flat[i * 2], ms: Number(flat[i * 2 + 1]) }));
	const below = me && !first.some(({ address }) => address === me.address) ? [me] : [];
	const all = [...first, ...below];
	if (!all.length) return { entries: [], you: null };

	const [found, better] = await store(config, fetch, [
		['MGET', ...[key, profileKey, yetiKey].flatMap((name) => all.map(({ address }) => name(address)))],
		...below.map(({ ms }) => ['ZCOUNT', BOARD, `(${ms}`, '+inf']),
	], now);
	const rows = all.map(({ address, ms }, i) => {
		const hunt = parse(found[i]);
		const profile = parse(found[all.length + i]);
		const yeti = shownYeti(config, profile, found[all.length * 2 + i], now);
		return hunt && { rank: 0, address, name: profile?.name ?? '', face: profile?.face ?? -1, ...(yeti && { yeti }), ms, wave: waveAt(ms), kills: hunt.kills, level: hunt.level };
	});
	const over = all.filter((_, i) => !rows[i]).map(({ address }) => address);
	if (over.length) await store(config, fetch, [['ZREM', BOARD, ...over]], now);
	await checkAgain(config, fetch, now, all.map(({ address }, i) => ({ address, known: found[all.length * 2 + i] })));

	const own = below.length ? rows.pop() : null;
	if (own) own.rank = Number(better) + 1;
	const entries = rows.filter(Boolean);
	entries.forEach((entry, i) => (entry.rank = entries[i - 1]?.ms === entry.ms ? entries[i - 1].rank : i + 1));
	return { entries, you: own ?? entries.find(({ address }) => address === me?.address) ?? null };
}

/**
 * PUT /api/save/hunt { ticket, ms, kills, level } -> { rank, best, entries, you }
 * rank = the player's place in the whole ranking, with their best hunt; 0 = not among the best 500. best = this one is their best. entries and you as in readHunts.
 * An answer can get lost on its way. So the same player may send the same hunt again: it changes nothing, and the answer is the same. Any other hunt with that ticket is refused.
 */
export function endHunt(request, { env, fetch, now = Date.now() }) {
	return answer(
		'hunt-end',
		async (log) => {
			const config = readStore(env);
			const body = await readBody(request, 500);
			const address = ranked(config, request);
			if (!address) throw new Refusal(401, 'sign_in');
			log.address = address;
			const ticket = readTicket(config, body.ticket, now);
			const run = readHunt(body, ticket.passed);

			const ip = hashIp(config, request);
			const used = `hunt-ticket:${ticket.id}`;
			const mine = [address, run.ms, run.kills, run.level].join(' ');
			const [, first, text] = await count(config, fetch, [
				{ key: `hunt-min:${minute(now)}:${ip}`, seconds: 120, max: HUNT_CAPS.perMinute, code: 'slow_down' },
				{ key: `hunt-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: HUNT_CAPS.perNetworkPerDay, code: 'daily_limit' },
				{ key: `hunt-by:${today(now)}:${address}`, seconds: 2 * DAY, max: HUNT_CAPS.perPlayerPerDay, code: 'daily_limit' },
			], now, [
				['SET', used, mine, 'NX', 'EX', TICKET_MS / 1000],
				['GET', used],
				['GET', key(address)],
			]);
			if (first !== mine) throw new Refusal(409, 'used_ticket');

			const old = parse(text);
			const keep = old && old.ms >= run.ms ? old : { ...run, at: now };
			// (Their time and what belongs to it are written together, so they always fit.)
			const [, , , there, top] = await store(config, fetch, [
				['ZADD', BOARD, keep.ms, address],
				['SET', key(address), JSON.stringify(keep), 'EX', KEEP],
				['ZREMRANGEBYRANK', BOARD, 0, -1 - PLACES],
				['ZSCORE', BOARD, address],
				LIST,
			], now);
			const board = await ranking(config, fetch, now, top, there === null ? null : { address, ms: keep.ms });
			return { rank: board.you?.rank ?? 0, best: run.ms === keep.ms, ...board };
		},
		'failed',
	);
}

/** GET /api/save/hunt -> { entries: [{ rank, address, name, face, yeti?, ms, wave, kills, level }], you }. Public. you = the same for whoever asks, when we know them and they have a place, or null. */
export function readHunts(request, { env, fetch, now = Date.now() }) {
	return answer(
		'hunts',
		async () => {
			const config = readStore(env);
			const address = ranked(config, request);
			const [top, ms = null] = await count(config, fetch, [
				{ key: `hunts-min:${minute(now)}:${hashIp(config, request)}`, seconds: 120, max: HUNT_CAPS.readsPerMinute, code: 'slow_down' },
			], now, [LIST, ...(address ? [['ZSCORE', BOARD, address]] : [])]);
			return ranking(config, fetch, now, top, ms === null ? null : { address, ms: Number(ms) });
		},
		'failed',
	);
}

/** DELETE /api/save/hunt { address }, with the numbers page's password: takes a player's hunt off the ranking. They may send another one. */
export function removeHunt(request, { env, fetch, now = Date.now() }) {
	return answer(
		'hunt-remove',
		async (log) => {
			const config = readStore(env);
			const address = (log.address = await askedByUs(config, request, { env, fetch, now }));
			await store(config, fetch, [
				['ZREM', BOARD, address],
				['DEL', key(address)],
			], now);
			return {};
		},
		'failed',
	);
}
