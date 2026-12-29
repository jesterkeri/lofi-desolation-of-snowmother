// The players' profiles: a name they choose and one of our yeti faces, or their own Mystic Yeti (yetis.js). Kept in our own store under their Sui address, because the published contract
// has no room for a name.
//
// Nobody can name somebody else: the player signs the name with the wallet or Google account that owns the address.
// Names are public, so they are kept short and plain, a few words are refused, and we can take one away.
import { timingSafeEqual } from 'node:crypto';

import { digest } from './players.js';
import { profileText } from './profile_text.js';
import { IDS } from './ids.js';
import { answer, count, DAY, hashIp, readBody, readStore, Refusal, store, today } from './server.js';
import { checkAgain, claimYeti, isYeti, sealed, shownYeti, yetiKey } from './yetis.js';

export const FACES = 15; // web/tools/make_faces.py
export const NAME_MIN = 3;
export const NAME_MAX = 16;
export const PROFILE_CAPS = { perMinute: 6, perNetworkPerDay: 60, perPlayerPerDay: 10, readsPerMinute: 30, removalsPerMinute: 10 };

const KEEP = 400 * DAY;
const MOST_AT_ONCE = 21; // the board and the player's own
const SIGNED_FOR_MS = 5 * 60_000; // how old a signed name may be
const ID = /^0x[0-9a-f]{64}$/;
export const profileKey = (address) => `profile:${address}`;
const bannedKey = (address) => `profile-off:${address}`;

// Slurs and the worst insults, and names that pretend to be us. Looked for in the name without spaces, with 1 as i, 3
// as e and so on. Kept short on purpose: we can remove what gets through.
// (Kike, Nazir and "therapist" are fine: words that sit inside real names are only refused alone, or not at all.)
const NOT_ANYWHERE = ['nigger', 'nigga', 'faggot', 'retard', 'hitler', 'tranny', 'fuck', 'cunt', 'porn'];
const NOT_ALONE = ['admin', 'moderator', 'official', 'support', 'lofi', 'eyezenhour', 'jesterkeri', 'rape', 'rapist', 'nazi', 'coon', 'spic', 'fag'];
const LOOKALIKE = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', 8: 'b' };

export function readName(name) {
	if (typeof name !== 'string') throw new Refusal(400, 'bad_name');
	const plain = name.normalize('NFC').trim().replace(/ +/g, ' ');
	// Latin letters (with accents, and Yoruba's and Igbo's dots), digits, space, _ -. and '. It must have a letter, and must not look like an address.
	if (plain.length < NAME_MIN || plain.length > NAME_MAX) throw new Refusal(400, 'bad_name');
	if (!/^[A-Za-zÀ-ÖØ-öø-ɏḀ-ỿ0-9 _.'-]+$/.test(plain) || !/\p{L}/u.test(plain) || /^0x/i.test(plain)) throw new Refusal(400, 'bad_name');
	const bare = plain.normalize('NFD').toLowerCase().replace(/[0134578]/g, (c) => LOOKALIKE[c]).replace(/[^a-z]/g, '');
	if (NOT_ANYWHERE.some((word) => bare.includes(word)) || NOT_ALONE.includes(bare)) throw new Refusal(400, 'name_refused');
	return plain;
}

function readFace(face) {
	if (!Number.isInteger(face) || face < 0 || face >= FACES) throw new Refusal(400, 'bad_face');
	return face;
}

/** The number of a Mystic Yeti, or 0 for a player who wants none (and for a page from before there were any). */
function readYeti(yeti = 0) {
	if (yeti !== 0 && !isYeti(yeti)) throw new Refusal(400, 'bad_face');
	return yeti;
}

/**
 * POST /api/profile { address, name, face, yeti?, at, signature } -> { name, face, yeti? }
 * Sent with a yeti's number, answered with the key to its picture. The player must have it at this moment, and it must be revealed. `face` is kept underneath.
 * `verify(config, text, signature, address)` says whether the owner of the address signed this text.
 */
export function saveProfile(request, { env, fetch, now = Date.now(), verify }) {
	return answer(
		'profile',
		async (log) => {
			const config = { ...readStore(env), network: IDS.network };
			const ip = (log.ip = hashIp(config, request));
			await count(config, fetch, [
				{ key: `profile-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: PROFILE_CAPS.perMinute, code: 'slow_down' },
				{ key: `profile-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: PROFILE_CAPS.perNetworkPerDay, code: 'profile_limit' },
			], now);
			const body = await readBody(request, 10_000);
			const { address, at, signature } = body;
			if (typeof address !== 'string' || !ID.test(address)) throw new Refusal(400, 'bad_address');
			const name = readName(body.name);
			const face = readFace(body.face);
			const yeti = readYeti(body.yeti);
			if (!Number.isSafeInteger(at) || Math.abs(now - at) > SIGNED_FOR_MS) throw new Refusal(400, 'expired');
			if (typeof signature !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(signature)) throw new Refusal(400, 'bad_signature');
			// (Signed as typed, saved tidied up.)
			if (!(await verify(config, profileText({ address, name: body.name, face, yeti, at }), signature, address))) throw new Refusal(403, 'bad_signature');
			log.address = address;

			// Counted once it is really theirs, so nobody can use up someone else's changes.
			await count(config, fetch, [
				{ key: `profile-of:${today(now)}:${address}`, seconds: 2 * DAY, max: PROFILE_CAPS.perPlayerPerDay, code: 'profile_limit' },
			], now);
			const [off] = await store(config, fetch, [['GET', bannedKey(address)]], now);
			if (off) throw new Refusal(403, 'name_refused');
			// (Asked last: it takes a moment, and only the owner of the address gets this far.)
			const note = yeti ? await claimYeti(fetch, address, yeti, now) : ['DEL', yetiKey(address)];
			await store(config, fetch, [['SET', profileKey(address), JSON.stringify({ name, face, ...(yeti && { yeti }) }), 'EX', KEEP], note], now);
			return { name, face, ...(yeti && { yeti: sealed(config, yeti) }) };
		},
		'failed',
	);
}

/** GET /api/profile?of=0x..,0x.. -> { profiles: { "0x..": { name, face, yeti? } } }. Public, as the board is. yeti = the key to its picture. */
export function readProfiles(request, { env, fetch, now = Date.now() }) {
	return answer(
		'profiles',
		async () => {
			const config = readStore(env);
			const of = [...new Set((new URL(request.url, 'https://game.test').searchParams.get('of') ?? '').split(','))];
			if (of.length > MOST_AT_ONCE || !of.every((a) => ID.test(a))) throw new Refusal(400, 'bad_address');
			await count(config, fetch, [
				{ key: `profiles-min:${Math.floor(now / 60_000)}:${hashIp(config, request)}`, seconds: 120, max: PROFILE_CAPS.readsPerMinute, code: 'slow_down' },
			], now);
			const [found] = await store(config, fetch, [['MGET', ...of.map(profileKey), ...of.map(yetiKey)]], now);
			const known = (i) => found?.[of.length + i];
			const profiles = {};
			of.forEach((address, i) => {
				if (typeof found?.[i] !== 'string') return;
				const profile = JSON.parse(found[i]);
				const yeti = shownYeti(config, profile, known(i), now);
				profiles[address] = { name: profile.name, face: profile.face, ...(yeti && { yeti }) };
			});
			await checkAgain(config, fetch, now, of.map((address, i) => ({ address, known: known(i) })));
			return { profiles };
		},
		'failed',
	);
}

/** Only for us: the numbers page's password, and then what the page sends: { address } of whoever something is to be taken from, and maybe more. Tries are counted, so nobody can guess it. */
export async function askedByUs(config, request, { env, fetch, now }) {
	const password = (env.LOFI_STATS_PASSWORD ?? '').trim();
	if (password.length < 12) throw new Refusal(503, 'not_set_up');
	await count(config, fetch, [
		{ key: `profile-off-min:${Math.floor(now / 60_000)}:${hashIp(config, request)}`, seconds: 120, max: PROFILE_CAPS.removalsPerMinute, code: 'slow_down' },
	], now);
	const given = /^Bearer (.+)$/.exec(request.headers.get('authorization') ?? '')?.[1] ?? '';
	if (!timingSafeEqual(digest(given), digest(password))) throw new Refusal(401, 'wrong_password');
	const body = await readBody(request, 200);
	if (typeof body.address !== 'string' || !ID.test(body.address)) throw new Refusal(400, 'bad_address');
	return body;
}

/** DELETE /api/profile { address }, with the numbers page's password: takes a name away and keeps it away. */
export function removeProfile(request, { env, fetch, now = Date.now() }) {
	return answer(
		'profile-remove',
		async (log) => {
			const config = readStore(env);
			const { address } = await askedByUs(config, request, { env, fetch, now });
			log.address = address;
			await store(config, fetch, [
				['DEL', profileKey(address)],
				['DEL', yetiKey(address)],
				['SET', bannedKey(address), '1', 'EX', KEEP],
			], now);
			return {};
		},
		'failed',
	);
}
