// The rules behind /api/sponsor and /api/execute. Nothing here imports a package, so the rules can
// be tested with plain Node: node --test tests/server.test.js
//
// The flow: the browser sends only numbers and an address -> we build the one call we pay for -> the player signs
// those exact bytes -> Enoki pays the gas and runs it. We never sponsor anything the browser wrote.

import { createHmac } from 'node:crypto';

/** What one person may cost us. A day is a UTC day. */
export const CAPS = {
	ipPerMinute: 6,       // requests to either endpoint
	ipPerDay: 40,
	addressPerDay: 10,    // runs that were signed and sent
	everyonePerDay: 300,
};

export const DAY = 86_400;
const PENDING_SECONDS = 600; // how long a player has to sign
const SPONSOR_BODY_MAX = 1_000;
const EXECUTE_BODY_MAX = 10_000; // a Google (zkLogin) signature is long

export class Refusal extends Error {
	constructor(status, code) {
		super(code);
		this.status = status;
		this.code = code;
	}
}

// --- Settings: anything missing or malformed stops everything ---------------------------------------------------

const ID = /^0x[0-9a-f]{64}$/;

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

export function readConfig(env) {
	const get = (name) => (env[name] ?? '').trim();
	const config = {
		network: get('SUI_NETWORK'),
		packageId: get('LOFI_PACKAGE_ID').toLowerCase(),
		boardId: get('LOFI_BOARD_ID').toLowerCase(),
		boardVersion: get('LOFI_BOARD_INITIAL_VERSION'),
		enokiKey: get('ENOKI_PRIVATE_KEY'),
	};
	const bad = [];
	if (!['testnet', 'mainnet'].includes(config.network)) bad.push('SUI_NETWORK');
	if (!ID.test(config.packageId)) bad.push('LOFI_PACKAGE_ID');
	if (!ID.test(config.boardId)) bad.push('LOFI_BOARD_ID');
	if (!/^[1-9]\d{0,18}$/.test(config.boardVersion)) bad.push('LOFI_BOARD_INITIAL_VERSION');
	if (config.enokiKey.length < 16) bad.push('ENOKI_PRIVATE_KEY');
	return { ...config, ...readStore(env, bad) }; // refuses for everything in `bad` too
}

// --- The run: the same limits as move/sources/leaderboard.move ---------------------------------------------------
// Checked here too, so we never pay for a call the contract will refuse. Change both together.

const mostEnemiesThrough = (waves) => waves * (waves + 1) + 6 * waves;

export const maxScore = (waves, kills) => kills * 400 + (250 * waves * (waves + 1)) / 2;

export function minTimeMs(waves, kills) {
	if (kills === 0) return 0;
	return Math.floor(((Math.max(waves, 1) * 3200 - 1200 + (kills - 1) * 400) * 90) / 100);
}

export function readRun(body) {
	const { address, score, waves, kills, timeMs } = body;
	if (typeof address !== 'string' || !ID.test(address)) throw new Refusal(400, 'bad_address');
	for (const n of [score, waves, kills, timeMs]) {
		if (!Number.isSafeInteger(n) || n < 0) throw new Refusal(400, 'bad_run');
	}
	const possible =
		timeMs > 0 &&
		score > 0 &&
		waves <= 100 &&
		kills >= waves &&
		kills <= mostEnemiesThrough(waves + 1) &&
		score <= maxScore(waves, kills) &&
		timeMs >= minTimeMs(waves, kills);
	if (!possible) throw new Refusal(400, 'impossible_run');
	return { address, score, waves, kills, timeMs };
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

async function countIp(config, fetch, now, ip) {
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
		// Enoki's error says why in `code` (EnokiClientError). The message never goes to the browser.
		console.error(JSON.stringify({ ...log, result: refused ? error.code : 'failed', why: refused ? undefined : (error?.code ?? error?.message) }));
		return json(refused ? error.status : 502, { error: refused ? error.code : failed });
	}
}

/**
 * POST /api/sponsor { address, score, waves, kills, timeMs } -> { bytes, digest }
 *
 * `buildCall(config, run)` gives the base64 kind bytes of our one call. `enoki(config)` gives an EnokiClient.
 */
export function sponsor(request, { env, fetch, now = Date.now(), buildCall, enoki }) {
	return answer('sponsor', async (log) => {
		const config = readConfig(env);
		const ip = (log.ip = hashIp(config, request));
		await countIp(config, fetch, now, ip);
		const run = readRun(await readBody(request, SPONSOR_BODY_MAX));
		log.address = run.address;

		// Only looked at here and counted in execute(), once the player has signed. Otherwise anyone could use up
		// someone else's runs by typing their address.
		const [mine, all] = await store(config, fetch, [
			['GET', `address:${today(now)}:${run.address}`],
			['GET', `all:${today(now)}`],
		], now);
		if (Number(mine ?? 0) >= CAPS.addressPerDay) throw new Refusal(429, 'daily_limit');
		if (Number(all ?? 0) >= CAPS.everyonePerDay) throw new Refusal(429, 'game_daily_limit');

		const { bytes, digest } = await enoki(config).createSponsoredTransaction({
			network: config.network, // Enoki uses MAINNET when this is left out
			transactionKindBytes: await buildCall(config, run),
			sender: run.address,
			// No allowedMoveCallTargets: the Portal's fixed list decides, with the per-request option switched off.
		});
		if (!bytes || !DIGEST.test(digest)) throw new Error('unexpected answer from Enoki');
		await store(config, fetch, [['SET', `pending:${digest}`, run.address, 'EX', PENDING_SECONDS]], now);
		return { bytes, digest };
	});
}

/** The digest goes into Enoki's URL, so it must be a digest and nothing else. */
const DIGEST = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;

/** POST /api/execute { digest, signature } -> { digest } */
export function execute(request, { env, fetch, now = Date.now(), enoki }) {
	return answer('execute', async (log) => {
		const config = readConfig(env);
		const ip = (log.ip = hashIp(config, request));
		await countIp(config, fetch, now, ip);
		const { digest, signature } = await readBody(request, EXECUTE_BODY_MAX);
		if (typeof digest !== 'string' || !DIGEST.test(digest)) throw new Refusal(400, 'bad_digest');
		if (typeof signature !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(signature)) throw new Refusal(400, 'bad_signature');

		// Only a transaction /api/sponsor made, and only once.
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
