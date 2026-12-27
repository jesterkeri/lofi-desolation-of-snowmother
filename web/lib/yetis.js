// Mystic Yetis as players' faces. They are Lofi's own NFTs and live on Sui MAINNET, while our leaderboard is on testnet. A wallet has the same address on both.
// Nothing here asks the player for anything. What an address holds is public, and we only read it.
//
// - All of them lie in Sui kiosks (5,555 of 5,555 on 27 Dec 2026), never directly in a wallet. Whoever has a kiosk's key has what is in it. The kiosk also names an owner, but that
//   is often an old one, so it is never asked.
// - Some are still frozen. The chain says which ones, and they can't be a face yet: only a yeti that the chain has shown us as revealed gets a picture here. That is what the seal in
//   its key is for.
// - Where the pictures are is written in the collection's display record (PICTURES).
import { createHmac, timingSafeEqual } from 'node:crypto';

import { answer, count, DAY, hashIp, readStore, Refusal, store, today } from './server.js';

const INDEX = 'https://graphql.mainnet.sui.io/graphql';
export const YETI = '0xb07b09b016d28f989b6adda8069096da0c0a0ff6490f6e0866858c023b061bee::mystic_yeti::MysticYeti';
const KEY = '0x2::kiosk::KioskOwnerCap';
const OWN_KEY = '0x0cb4bcc0560340eb1a1b929cabe56b33fc6449820ec8c1980d69bb98b649b802::personal_kiosk::PersonalKioskCap'; // the kind most marketplaces give
const PICTURES = 'https://mysticyetinft.wal.app/images/'; // <number>.png
export const YETIS = 5555;

export const YETI_CAPS = { asksPerMinute: 12, asksPerDay: 300, picturesPerMinute: 240 };
const SHOWN = 60; // yetis in one answer
const MOST_KIOSKS = 80;
const PAGES = 12; // of 50 things each, in one kiosk
const KIOSKS_AT_ONCE = 8; // in one question: the index only takes so many questions in a minute
const CHECK_EVERY = DAY * 1000; // is it still theirs?
const GOOD_FOR = 8 * DAY * 1000; // how long the last check counts when nobody can be asked
const KEEP = 400 * DAY;
const PICTURE_MAX = 60_000; // letters; one has about 10,000

const ID = /^0x[0-9a-f]{64}$/;
export const isYeti = (n) => Number.isInteger(n) && n >= 1 && n <= YETIS;
/** What we know of the yeti a player has chosen: { n, id, at }. It stands beside the profile, so that the daily check never writes over a profile the player is just changing. */
export const yetiKey = (address) => `yeti-of:${address}`;
const pictureKey = (n) => `yeti-pic:${n}`;

// --- What the chain says ------------------------------------------------------------------------------------------

/** One question to Sui's public index. `until` = when we stop waiting, in the clock of performance.now(). It turns people away when it gets too many questions, so it is asked twice. */
async function ask(fetch, query, variables, until) {
	for (let again = false; ; again = true) {
		const response = await fetch(INDEX, {
			method: 'POST',
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify({ query, variables }),
			signal: AbortSignal.timeout(Math.max(Math.round(until - performance.now()), 1)),
		});
		if (!again && (response.status === 429 || response.status >= 500) && until - performance.now() > 2000) {
			await new Promise((ok) => setTimeout(ok, 900));
			continue;
		}
		const { data, errors } = response.ok ? await response.json() : {};
		if (!data || errors?.length) throw new Error(`no answer from the index (${response.status})`);
		return data;
	}
}

const LIST = '{ pageInfo { hasNextPage endCursor } nodes { contents { json } } }';
const KEYS = `query($who: SuiAddress!, $a: String, $b: String) { address(address: $who) {
	plain: objects(first: 50, after: $a, filter: { type: "${KEY}" }) ${LIST}
	own: objects(first: 50, after: $b, filter: { type: "${OWN_KEY}" }) ${LIST} } }`;
/** What lies in several kiosks: k0, k1, ... with a page each, from a0, a1, ... on. */
const things = (many) => `query(${Array.from({ length: many }, (_, i) => `$k${i}: SuiAddress!, $a${i}: String`).join(', ')}) {${Array.from({ length: many }, (_, i) => `
	k${i}: object(address: $k${i}) { dynamicFields(first: 50, after: $a${i}) { ...page } }`).join('')} }
	fragment page on DynamicFieldConnection { pageInfo { hasNextPage endCursor } nodes { value { __typename ... on MoveObject { address contents { type { repr } json } } } } }`;
const WHERE = `query($yeti: SuiAddress!) { object(address: $yeti) { owner { ... on ObjectOwner { address { asObject { owner { ... on ObjectOwner { address { address } } } } } } } } }`;

/** The kiosks this address has a key to, page by page. */
async function* kiosksOf(fetch, who, until) {
	let [a, b] = [null, null];
	for (let page = 0; page < 6; page += 1) {
		const { plain, own } = (await ask(fetch, KEYS, { who, a, b }, until)).address;
		yield [...plain.nodes.map((n) => n.contents.json.for), ...own.nodes.map((n) => n.contents.json.cap?.for)].filter(Boolean);
		if (!plain.pageInfo.hasNextPage && !own.pageInfo.hasNextPage) return;
		a = plain.pageInfo.endCursor ?? a;
		b = own.pageInfo.endCursor ?? b;
	}
}

/** All yetis of an address: [{ n, id, frozen }], the lowest number first. A collector with very many may get only some of them. An error means that we don't know. */
export async function yetisOf(fetch, who, seconds = 10) {
	const until = performance.now() + seconds * 1000;
	const kiosks = new Set();
	for await (const page of kiosksOf(fetch, who, until)) {
		for (const kiosk of page) kiosks.add(kiosk);
		if (kiosks.size >= MOST_KIOSKS) break;
	}
	const found = new Map();
	let open = [...kiosks].slice(0, MOST_KIOSKS).map((kiosk) => ({ kiosk, from: null }));
	for (let page = 0; page < PAGES && open.length; page += 1) {
		const groups = [];
		for (let i = 0; i < open.length; i += KIOSKS_AT_ONCE) groups.push(open.slice(i, i + KIOSKS_AT_ONCE));
		open = (await Promise.all(groups.map(async (group) => {
			const answers = await ask(fetch, things(group.length), Object.fromEntries(group.flatMap(({ kiosk, from }, i) => [[`k${i}`, kiosk], [`a${i}`, from]])), until);
			return group.map(({ kiosk }, i) => {
				const list = answers[`k${i}`]?.dynamicFields;
				for (const { value } of list?.nodes ?? []) {
					if (value?.__typename !== 'MoveObject' || value.contents.type.repr !== YETI) continue;
					const { number, name } = value.contents.json;
					const n = Number(number);
					// (Only a name with its own number in it is a revealed one. Anything else counts as frozen.)
					if (isYeti(n)) found.set(n, { n, id: value.address, frozen: name !== `Mystic Yeti #${n}` });
				}
				return list?.pageInfo.hasNextPage ? { kiosk, from: list.pageInfo.endCursor } : null;
			});
		}))).flat().filter(Boolean);
	}
	return [...found.values()].sort((x, y) => x.n - y.n);
}

/** Does this address still have it? Where the yeti lies now, and whether they have the key to that. An error means that we don't know. */
export async function stillHas(fetch, who, id, seconds = 2.5) {
	const until = performance.now() + seconds * 1000;
	const { object } = await ask(fetch, WHERE, { yeti: id }, until);
	const kiosk = object?.owner?.address?.asObject?.owner?.address?.address;
	if (!kiosk) return false; // not in a kiosk any more
	for await (const page of kiosksOf(fetch, who, until)) if (page.includes(kiosk)) return true;
	return false;
}

// --- The key to a picture: only for a yeti that is revealed -------------------------------------------------------

const seal = (config, n) => createHmac('sha256', config.storeToken).update(`the picture of yeti ${n}`).digest('hex').slice(0, 16);
export const sealed = (config, n) => `${n}-${seal(config, n)}`;

function unsealed(config, key) {
	const [, n, given] = /^([1-9]\d{0,3})-([0-9a-f]{16})$/.exec(key ?? '') ?? [];
	if (!n || !isYeti(Number(n)) || !timingSafeEqual(Buffer.from(given), Buffer.from(seal(config, Number(n))))) throw new Refusal(404, 'no_picture');
	return Number(n);
}

/** What everybody may see of the yeti a player has chosen: the key to its picture, or "" when it doesn't count (any more). `known` = what stands under yetiKey, as text. */
export function shownYeti(config, profile, known, now) {
	const yeti = profile?.yeti && typeof known === 'string' ? JSON.parse(known) : null;
	return yeti && yeti.n === profile.yeti && now - yeti.at < GOOD_FOR ? sealed(config, yeti.n) : '';
}

/**
 * A yeti can be sold. So once a day we look again, when somebody reads the names: at most one player in one request, and nobody waits long for it. `players` = [{ address, known }].
 * When Sui can't be asked, the last check goes on counting for a week. Afterwards their other face is shown, until it can be asked again.
 */
export async function checkAgain(config, fetch, now, players) {
	const [due] = players
		.map(({ address, known }) => ({ address, yeti: typeof known === 'string' ? JSON.parse(known) : null }))
		.filter(({ yeti }) => yeti && now - yeti.at > CHECK_EVERY)
		.sort((a, b) => a.yeti.at - b.yeti.at);
	if (!due) return;
	try {
		// (the first one who comes by does it, the others go on)
		const [mine] = await store(config, fetch, [['SET', `yeti-check:${due.address}`, '1', 'NX', 'EX', 900]], now);
		if (!mine) return;
		const has = await stillHas(fetch, due.address, due.yeti.id);
		const key = yetiKey(due.address);
		await store(config, fetch, [has ? ['SET', key, JSON.stringify({ ...due.yeti, at: now }), 'EX', KEEP] : ['DEL', key]], now);
	} catch (error) {
		console.warn(JSON.stringify({ at: 'yeti-check', result: 'unknown', why: error?.code ?? error?.message }));
	}
}

/** The player wants this one as their face. Gives the command that notes it, or refuses. */
export async function claimYeti(fetch, address, n, now) {
	let yetis;
	try {
		yetis = await yetisOf(fetch, address);
	} catch {
		throw new Refusal(503, 'yeti_unknown');
	}
	const yeti = yetis.find((y) => y.n === n);
	if (!yeti) throw new Refusal(403, 'not_your_yeti');
	if (yeti.frozen) throw new Refusal(403, 'yeti_frozen');
	return ['SET', yetiKey(address), JSON.stringify({ n, id: yeti.id, at: now }), 'EX', KEEP];
}

// --- Requests ------------------------------------------------------------------------------------------------------

/** GET /api/yetis?of=0x.. -> { yetis: [{ n, key }], frozen, more }: the revealed ones with the keys to their pictures, and how many are still frozen. It is public anyway. */
export function listYetis(request, { env, fetch, now = Date.now() }) {
	return answer(
		'yetis',
		async () => {
			const config = readStore(env);
			const address = new URL(request.url, 'https://game.test').searchParams.get('of') ?? '';
			if (!ID.test(address)) throw new Refusal(400, 'bad_address');
			const ip = hashIp(config, request);
			await count(config, fetch, [
				{ key: `yetis-min:${Math.floor(now / 60_000)}:${ip}`, seconds: 120, max: YETI_CAPS.asksPerMinute, code: 'slow_down' },
				{ key: `yetis-day:${today(now)}:${ip}`, seconds: 2 * DAY, max: YETI_CAPS.asksPerDay, code: 'slow_down' },
			], now);
			let all;
			try {
				all = await yetisOf(fetch, address);
			} catch {
				throw new Refusal(503, 'yeti_unknown');
			}
			const revealed = all.filter((y) => !y.frozen);
			return { yetis: revealed.slice(0, SHOWN).map(({ n }) => ({ n, key: sealed(config, n) })), frozen: all.length - revealed.length, more: Math.max(revealed.length - SHOWN, 0) };
		},
		'failed',
	);
}

const kept = new Map(); // the pictures this server has had in its hands lately

/**
 * GET /api/yeti?of=<key> -> the small round picture (WebP). `small(bytes)` makes it from the big one (yeti_picture.js). It is made once and then kept in our own store: the big ones are
 * far too big for a leaderboard, and one can take half a minute to come.
 */
export async function readPicture(request, { env, fetch, now = Date.now(), small }) {
	let picture = null;
	const told = await answer(
		'yeti-picture',
		async (log) => {
			const config = readStore(env);
			const n = (log.yeti = unsealed(config, new URL(request.url, 'https://game.test').searchParams.get('of')));
			const key = pictureKey(n);
			let text = kept.get(key);
			if (!text) {
				[text] = await count(config, fetch, [
					{ key: `yeti-pic-min:${Math.floor(now / 60_000)}:${hashIp(config, request)}`, seconds: 120, max: YETI_CAPS.picturesPerMinute, code: 'slow_down' },
				], now, [['GET', key]]);
			}
			if (typeof text !== 'string') {
				log.made = true;
				const response = await fetch(`${PICTURES}${n}.png`, { signal: AbortSignal.timeout(45_000) });
				if (!response.ok || Number(response.headers.get('content-length')) > 12_000_000) throw new Refusal(503, 'no_picture');
				text = Buffer.from(await small(Buffer.from(await response.arrayBuffer()))).toString('base64');
				if (text.length > PICTURE_MAX) throw new Error('the picture is too big');
				await store(config, fetch, [['SET', key, text, 'EX', KEEP]], now);
			}
			if (kept.size > 300) kept.clear();
			kept.set(key, text);
			picture = Buffer.from(text, 'base64');
			return {};
		},
		'no_picture',
	);
	if (!picture) return told;
	// A yeti never changes its looks, so browsers and Vercel may keep it for a year.
	return new Response(picture, { headers: { 'Content-Type': 'image/webp', 'Cache-Control': 'public, max-age=31536000, s-maxage=31536000, immutable' } });
}

/** For tests: a server that has just started. */
export const forgetPictures = () => kept.clear();
