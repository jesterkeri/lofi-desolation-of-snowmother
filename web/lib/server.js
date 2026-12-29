// What all of our server functions share: settings, the counter store, limits, reading a request and answering it. And /api/execute.
// Nothing here imports a package, so it can be tested with plain Node: node --test tests/server.test.js
//
// How a player signs something we pay for: the browser sends a ticket and an address -> we build the one call (lib/runs.js, claimRun) -> the player signs those exact bytes ->
// Enoki pays the gas and runs it (execute, below). We never sponsor anything the browser wrote.

import { createHmac } from 'node:crypto';

import { IDS } from './ids.js';

/** What one person may cost us by signing. A day is a UTC day. */
export const CAPS = {
	ipPerMinute: 12,      // requests to /api/sponsor and /api/execute
	ipPerDay: 200,
	addressPerDay: 40,    // runs that were signed for and sent
	everyonePerDay: 1_000,
};

export const DAY = 86_400;
export const PENDING_SECONDS = 600; // how long a player has to sign
const EXECUTE_BODY_MAX = 10_000; // a Google (zkLogin) signature is long

export class Refusal extends Error {
	constructor(status, code) {
		super(code);
		this.status = status;
		this.code = code;
	}
}

// --- Settings: anything missing or malformed stops everything ---------------------------------------------------

export const ID = /^0x[0-9a-f]{64}$/;

/** Only the counter store: all that counting players needs (lib/players.js). */
export function readStore(env, bad = []) {
	const get = (name) => (env[name] ?? '').trim();
	// The names the Upstash integration on Vercel uses, then Upstash's own.
	const storeUrl = get('KV_REST_API_URL') || get('UPSTASH_REDIS_REST_URL');
	const storeToken = get('KV_REST_API_TOKEN') || get('UPSTASH_REDIS_REST_TOKEN');
	if (!storeUrl.startsWith('https://')) bad.push('KV_REST_API_URL');
	if (storeToken.length < 16) bad.push('KV_REST_API_TOKEN');
	refuseIfBad(bad);
	return { storeUrl, storeToken };
}

function refuseIfBad(bad) {
	if (!bad.length) return;
	console.error('not set up, check', bad.join(', ')); // names only, never values
	throw new Refusal(503, 'not_set_up');
}

/** Everything that writing to Sui needs. Where things are there is public (lib/ids.js); only Enoki's key and the store's are secrets, and they live in Vercel. */
export function readConfig(env, ids = IDS) {
	const enokiKey = (env.ENOKI_PRIVATE_KEY ?? '').trim();
	const bad = [];
	if (enokiKey.length < 16) bad.push('ENOKI_PRIVATE_KEY');
	if (!['testnet', 'mainnet', 'localnet'].includes(ids.network)) bad.push('network in lib/ids.js');
	if (!ID.test(ids.package)) bad.push('package in lib/ids.js');
	if (!ID.test(ids.hall)) bad.push('hall in lib/ids.js');
	if (!/^[1-9]\d{0,18}$/.test(ids.hallVersion)) bad.push('hallVersion in lib/ids.js');
	return { network: ids.network, node: ids.node, packageId: ids.package, hallId: ids.hall, hallVersion: ids.hallVersion, enokiKey, ...readStore(env, bad) }; // refuses for everything in `bad` too
}

// --- The counters (Upstash Redis over REST) ----------------------------------------------------------------------

/** The most the store may cost: Upstash takes $0.20 for 100,000 commands, so this is $2 a month. */
export const COMMANDS_PER_MONTH = 1_000_000;
export const monthKey = (now) => `used:${new Date(now).toISOString().slice(0, 7)}`;
let fullMonth = ''; // once the month is used up, this server doesn't even ask any more

/**
 * Runs commands as one transaction. Any problem is an error, so a broken counter means no sponsoring. Every call also
 * adds up what it costs, and past the month's limit everything here is refused: scores and counting, never the game.
 */
export async function store(config, fetch, commands, now) {
	const used = monthKey(now);
	if (used === fullMonth) throw new Refusal(503, 'month_full');
	commands = [['INCRBY', used, commands.length + 1], ...commands];
	const response = await fetch(`${config.storeUrl.replace(/\/$/, '')}/multi-exec`, {
		method: 'POST',
		headers: { Authorization: `Bearer ${config.storeToken}`, 'Content-Type': 'application/json' },
		body: JSON.stringify(commands),
		signal: AbortSignal.timeout(4000),
	});
	const results = await response.json();
	if (!response.ok || !Array.isArray(results) || results.length !== commands.length || results.some((r) => r.error)) {
		throw new Error('counter store failed');
	}
	const [total, ...answers] = results.map((r) => r.result);
	if (!Number.isInteger(total)) throw new Error('counter store failed');
	if (total > COMMANDS_PER_MONTH) {
		fullMonth = used;
		throw new Refusal(503, 'month_full');
	}
	return answers;
}

export const today = (now) => new Date(now).toISOString().slice(0, 10);

/**
 * Adds one to each counter and refuses if any goes over. Counting comes first, so a burst can't slip through.
 * `more`: commands that go along in the same request, which is cheaper than another one. Their answers come back.
 */
export async function count(config, fetch, counters, now, more = []) {
	const results = await store(
		config,
		fetch,
		[
			...counters.flatMap(({ key, seconds }) => [
				['INCR', key],
				['EXPIRE', key, seconds],
			]),
			...more,
		],
		now,
	);
	counters.forEach(({ max, code }, i) => {
		const n = results[i * 2];
		if (!Number.isInteger(n)) throw new Error('counter store failed');
		if (n > max) throw new Refusal(429, code);
	});
	return results.slice(counters.length * 2);
}

export async function countIp(config, fetch, now, ip) {
	await count(config, fetch, [
		{ key: `ip-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: CAPS.ipPerMinute, code: 'slow_down' },
		{ key: `ip-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: CAPS.ipPerDay, code: 'daily_limit' },
	], now);
}

/** An IPv6 home gets billions of addresses, so they count as one by their first four groups. IPv4 stays as it is. */
export function network(ip) {
	const v4 = /^(?:::ffff:)?(\d+\.\d+\.\d+\.\d+)$/i.exec(ip);
	if (v4 || !ip.includes(':')) return v4?.[1] ?? ip;
	const [start, end] = ip.toLowerCase().split('::');
	const groups = start ? start.split(':') : [];
	if (end !== undefined) {
		const last = end ? end.split(':') : [];
		while (groups.length + last.length < 8) groups.push('0');
		groups.push(...last);
	}
	return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, '')).join(':');
}

/** Keeps the visitor's IP out of the logs and the store. The key is a secret, so the hash can't be guessed back. */
export function hashIp(config, request) {
	// Vercel sets this one itself and overwrites whatever a visitor sends.
	const ip = network((request.headers.get('x-real-ip') ?? request.headers.get('x-forwarded-for') ?? '').split(',')[0].trim());
	if (!ip) throw new Refusal(400, 'no_ip');
	return createHmac('sha256', config.storeToken).update(ip).digest('hex').slice(0, 24);
}

// --- Requests ----------------------------------------------------------------------------------------------------

/** Only our own page. This stops other websites, not scripts: the caps are what limit those. */
export function ourPage(request) {
	const origin = request.headers.get('origin');
	const host = request.headers.get('host');
	let from = '';
	try {
		from = new URL(origin).host;
	} catch {
		// left empty: refused below
	}
	if (!host || from !== host) throw new Refusal(403, 'wrong_origin');
}

export async function readBody(request, max) {
	ourPage(request);
	const text = await request.text();
	if (text.length > max) throw new Refusal(413, 'too_big');
	try {
		const body = JSON.parse(text);
		if (body && typeof body === 'object') return body;
	} catch {
		// refused below
	}
	throw new Refusal(400, 'bad_json');
}

const json = (status, body, more) =>
	new Response(JSON.stringify(body), {
		status,
		headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', ...more },
	});

/** `work` gets what goes into the log, and more headers for a good answer (a cookie), which never do. */
export async function answer(name, work, failed = 'sponsor_failed') {
	const log = { at: name };
	const headers = {};
	try {
		const body = await work(log, headers);
		console.log(JSON.stringify({ ...log, result: 'ok' }));
		return json(200, body, headers);
	} catch (error) {
		const refused = error instanceof Refusal;
		// Enoki's error says why in `code` and in words (EnokiClientError). Neither goes to the browser.
		console.error(JSON.stringify({ ...log, result: refused ? error.code : 'failed', why: refused ? undefined : [error?.code, error?.errors?.[0]?.message ?? error?.message].filter(Boolean).join(': ').slice(0, 300) }));
		return json(refused ? error.status : 502, { error: refused ? error.code : failed });
	}
}

/** The digest goes into Enoki's URL, so it must be a digest and nothing else. */
export const DIGEST = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;

/** POST /api/execute { digest, signature } -> { digest } */
export function execute(request, { env, fetch, now = Date.now(), enoki, ids = IDS }) {
	return answer('execute', async (log) => {
		const config = readConfig(env, ids);
		const ip = (log.ip = hashIp(config, request));
		await countIp(config, fetch, now, ip);
		const { digest, signature } = await readBody(request, EXECUTE_BODY_MAX);
		if (typeof digest !== 'string' || !DIGEST.test(digest)) throw new Refusal(400, 'bad_digest');
		if (typeof signature !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(signature)) throw new Refusal(400, 'bad_signature');

		// Only a transaction that /api/sponsor made, and only once.
		const [address] = await store(config, fetch, [['GETDEL', `pending:${digest}`]], now);
		if (typeof address !== 'string') throw new Refusal(410, 'expired');
		log.address = address;
		const mine = `address:${today(now)}:${address}`;
		const all = `all:${today(now)}`;
		await count(config, fetch, [
			{ key: mine, seconds: 2 * DAY, max: CAPS.addressPerDay, code: 'daily_limit' },
			{ key: all, seconds: 2 * DAY, max: CAPS.everyonePerDay, code: 'game_daily_limit' },
		], now);
		try {
			await enoki(config).executeSponsoredTransaction({ digest, signature });
		} catch (error) {
			// Enoki said no (a wrong signature, for example), so nothing was spent: give the run back. Otherwise
			// false signatures could use up someone else's runs. With no clear answer the run stays counted.
			if (error?.status >= 400 && error.status < 500) {
				await store(config, fetch, [
					['DECR', mine],
					['DECR', all],
				], now);
			}
			throw error;
		}
		return { digest };
	});
}
