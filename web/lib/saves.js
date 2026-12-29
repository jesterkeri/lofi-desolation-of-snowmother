// The players' saved games. The browser has its own two copies (tools/web/index.save.js); this one is for when they are gone, and for another device.
//
// Whose game it is stands in a cookie that only this server can make. No script on the page can read it.
//   g + 32 letters a guest: made up here when a browser sends its first game. Safari throws away everything a page has stored after seven days without a visit, but not a
//                    cookie from the server, so a guest who comes back after a month still finds their game.
//   p + 64 letters a profile: a Sui address. Only somebody who has signed for it gets this one (login), as with names (profiles.js).
//
// A saved game is only ever given back to whoever holds its cookie. Every one has a tag that the browser made up for it, and a browser that sends a new one says which ones that game
// has grown out of (over). So a game never lands on one from another device that it doesn't know, not even when both send in the same second. Then the page asks the player.
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';

import { saveText } from './save_text.js';
import { IDS } from './ids.js';
import { answer, count, DAY, hashIp, ourPage, readBody, readStore, Refusal, store, today } from './server.js';

export const GAME_MAX = 24_000; // letters of a whole game: one with everybody on the trail beaten has about 4,000
// (a whole room, or a mobile network, may share one internet address)
export const SAVE_CAPS = { perMinute: 60, newPerNetworkPerDay: 300, perNetworkPerDay: 3000, perPlayerPerDay: 400, loginsPerMinute: 6, loginsPerNetworkPerDay: 60, loginsPerPlayerPerDay: 30 };

const KEEP = 400 * DAY; // since they last played
const SIGNED_FOR_MS = 5 * 60_000;
const NAME = 'lofi_game';
const WHO = /^(?:g[0-9a-f]{32}|p[0-9a-f]{64})$/;
const ADDRESS = /^0x[0-9a-f]{64}$/;
const TAG = /^[0-9a-f]{16}$/;
export const OVER_MAX = 60;
const key = (id) => `game:${id}`;
const oldKey = (id) => `game-before:${id}`; // the one a player gave up for another: only we can bring it back

// --- Whose game: the cookie ---------------------------------------------------------------------------------------

const seal = (config, id) => createHmac('sha256', config.storeToken).update(`whose game: ${id}`).digest('hex').slice(0, 40);

/** Tells the page whether two answers are about the same owner: a profile's address (that browser has signed for it), and for a guest some letters that say nothing. */
const mark = (config, id) => (id[0] === 'p' ? `0x${id.slice(1)}` : createHmac('sha256', config.storeToken).update(`mark: ${id}`).digest('hex').slice(0, 12));

/** The id in this browser's cookie, "" = none, or one that we didn't make. */
export function whose(config, request) {
	const sent = (request.headers.get('cookie') ?? '').split(/;\s*/).find((c) => c.startsWith(`${NAME}=`));
	const [id, sealed = ''] = (sent ?? '').slice(NAME.length + 1).split('.');
	if (!WHO.test(id)) return '';
	const right = seal(config, id);
	return sealed.length === right.length && timingSafeEqual(Buffer.from(sealed), Buffer.from(right)) ? id : '';
}

function cookie(request, value, seconds) {
	const local = /^localhost(:\d+)?$/.test(request.headers.get('host') ?? ''); // (there is no https on one's own computer)
	return `${NAME}=${value}; Path=/api/save; Max-Age=${seconds}; HttpOnly; SameSite=Strict${local ? '' : '; Secure'}`;
}

const give = (config, request, id) => cookie(request, `${id}.${seal(config, id)}`, KEEP);

// --- The game itself ----------------------------------------------------------------------------------------------

/** { game: "<text of the story's save>" or "", more: { "<file>": "<text>" } }, as tools/web/index.save.js keeps it. The game checks everything in it again when it reads it. */
export function readGame(all) {
	const files = all && typeof all === 'object' && all.more && typeof all.more === 'object' && !Array.isArray(all.more) ? Object.entries(all.more) : null;
	const fine =
		files && typeof all.game === 'string' && files.length <= 12 && files.every(([name, text]) => /^[a-z_]{1,24}\.(?:json|cfg)$/.test(name) && typeof text === 'string');
	if (!fine) throw new Refusal(400, 'bad_game');
	if (all.game) {
		let story;
		try {
			story = JSON.parse(all.game);
		} catch {
			// refused below
		}
		if (!story || typeof story !== 'object' || Array.isArray(story) || !(story.level >= 1 && story.level <= 30)) throw new Refusal(400, 'bad_game');
	}
	const kept = { game: all.game, more: Object.fromEntries(files) };
	if (JSON.stringify(kept).length > GAME_MAX) throw new Refusal(413, 'too_big');
	return kept;
}

const parse = (text) => (typeof text === 'string' ? JSON.parse(text) : null);
const told = (config, id, now, kept) => ({ who: id[0] === 'p' ? 'profile' : 'guest', mark: mark(config, id), now, tag: kept?.tag ?? '', at: kept?.at ?? 0, ...(kept?.all && { all: kept.all }) });

/** The commands that keep a player's things from running out while they still play. */
const stillHere = (id) => [['EXPIRE', key(id), KEEP], ...(id[0] === 'p' ? [['EXPIRE', `profile:0x${id.slice(1)}`, KEEP]] : [])];

/** GET /api/save -> { who, mark, now, tag, at, all }, or { who: "", tag: "" } for a browser that has never sent one. (now = our clock: a signature must be fresh, and some devices' clocks are wrong.) */
export function readSave(request, { env, fetch, now = Date.now() }) {
	return answer(
		'game-read',
		async (log, headers) => {
			const config = readStore(env);
			const id = whose(config, request);
			if (!id) return { who: '', mark: '', now, tag: '', at: 0 }; // (costs nothing)
			await count(config, fetch, [{ key: `game-min:${Math.floor(now / 60_000)}:${hashIp(config, request)}`, seconds: 120, max: SAVE_CAPS.perMinute, code: 'slow_down' }], now);
			const [kept] = await store(config, fetch, [['GET', key(id)], ...stillHere(id)], now);
			headers['Set-Cookie'] = give(config, request, id); // from today on it counts anew
			return told(config, id, now, parse(kept));
		},
		'failed',
	);
}

/**
 * PUT /api/save { all, tag, over, before } -> { kept: true, who, mark, now, tag, at }
 * tag = made up by the browser for this one. over = the tags of those it has grown out of. Is there one here that is not among them: { kept: false, ..., all }, and nothing is changed.
 * before = the player gave the old one up (another game chosen, or a new one begun): it is put aside.
 */
export function writeSave(request, { env, fetch, now = Date.now() }) {
	return answer(
		'game-keep',
		async (log, headers) => {
			const config = readStore(env);
			const ip = hashIp(config, request);
			const body = await readBody(request, GAME_MAX * 2 + 500);
			const all = readGame(body.all);
			const { tag, over } = body;
			const isTag = (t) => typeof t === 'string' && TAG.test(t);
			if (!isTag(tag) || !Array.isArray(over) || over.length > OVER_MAX || !over.every(isTag)) throw new Refusal(400, 'bad_game');
			const known = whose(config, request);
			const id = known || `g${randomBytes(16).toString('hex')}`;
			await count(config, fetch, [
				{ key: `game-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: SAVE_CAPS.perMinute, code: 'slow_down' },
				{ key: `game-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: SAVE_CAPS.perNetworkPerDay, code: 'save_limit' },
				{ key: `game-of:${today(now)}:${id}`, seconds: 2 * DAY, max: SAVE_CAPS.perPlayerPerDay, code: 'save_limit' },
				...(known ? [] : [{ key: `game-new:${today(now)}:${ip}`, seconds: 2 * DAY, max: SAVE_CAPS.newPerNetworkPerDay, code: 'save_limit' }]), // or a script could fill the store
			], now);
			const [text] = known ? await store(config, fetch, [['GET', key(id)]], now) : [null];
			const kept = parse(text);
			if (kept && !over.includes(kept.tag)) {
				if (JSON.stringify(kept.all) !== JSON.stringify(all)) return { kept: false, ...told(config, id, now, kept) };
				return { kept: true, ...told(config, id, now, { tag: kept.tag, at: kept.at }) }; // the very same game is no other game
			}
			const next = { tag, at: now, all };
			await store(config, fetch, [
				['SET', key(id), JSON.stringify(next), 'EX', KEEP],
				...(body.before === true && kept?.all.game ? [['SET', oldKey(id), text, 'EX', KEEP]] : []),
			], now);
			headers['Set-Cookie'] = give(config, request, id);
			return { kept: true, ...told(config, id, now, { tag, at: now }) };
		},
		'failed',
	);
}

/** POST /api/save { address, at, signature } -> as readSave: from now on this browser's game goes with that profile. */
export function login(request, { env, fetch, now = Date.now(), verify }) {
	return answer(
		'game-login',
		async (log, headers) => {
			const config = { ...readStore(env), network: IDS.network };
			const ip = (log.ip = hashIp(config, request));
			await count(config, fetch, [
				{ key: `game-in-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: SAVE_CAPS.loginsPerMinute, code: 'slow_down' },
				{ key: `game-in-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: SAVE_CAPS.loginsPerNetworkPerDay, code: 'save_limit' },
			], now);
			const { address, at, signature } = await readBody(request, 10_000);
			if (typeof address !== 'string' || !ADDRESS.test(address)) throw new Refusal(400, 'bad_address');
			if (!Number.isSafeInteger(at) || Math.abs(now - at) > SIGNED_FOR_MS) throw new Refusal(400, 'expired');
			if (typeof signature !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(signature)) throw new Refusal(400, 'bad_signature');
			if (!(await verify(config, saveText({ address, at }), signature, address))) throw new Refusal(403, 'bad_signature');
			log.address = address;
			const id = `p${address.slice(2)}`;
			await count(config, fetch, [{ key: `game-in-of:${today(now)}:${id}`, seconds: 2 * DAY, max: SAVE_CAPS.loginsPerPlayerPerDay, code: 'save_limit' }], now);
			const [kept] = await store(config, fetch, [['GET', key(id)], ...stillHere(id)], now);
			headers['Set-Cookie'] = give(config, request, id);
			return told(config, id, now, parse(kept));
		},
		'failed',
	);
}

/** DELETE /api/save: signed out. This browser is nobody's any more; the profile's game stays where it is. */
export function logout(request) {
	return answer(
		'game-logout',
		async (log, headers) => {
			ourPage(request);
			headers['Set-Cookie'] = cookie(request, '', 0);
			return {};
		},
		'failed',
	);
}
