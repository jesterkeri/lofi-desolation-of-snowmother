// Mystic Yetis as faces: finding them, who may use which, what happens when one is sold, and their pictures. node --test tests/yetis.test.js
// The chain is a pretend one (fake_chain.js), the signatures are real. Against the real chain it was tried by hand, see README.md.
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';
import sharp from 'sharp';

import { beginHunt, endHunt, readHunts } from '../lib/hunts.js';
import { profileText } from '../lib/profile_text.js';
import { readProfiles, removeProfile, saveProfile } from '../lib/profiles.js';
import { login } from '../lib/saves.js';
import { saveText } from '../lib/save_text.js';
import { forgetPictures, listYetis, readPicture, sealed, stillHas, YETI_CAPS, yetiKey, yetisOf } from '../lib/yetis.js';
import { smallPicture } from '../lib/yeti_picture.js';
import { fakeChain, yetiId } from './fake_chain.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 27, 12);
const DAY = 86_400_000;
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = {
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
	LOFI_STATS_PASSWORD: 'only-a-test-password',
	SUI_NETWORK: 'testnet',
	LOFI_PACKAGE_ID: id('11'),
	LOFI_BOARD_ID: id('22'),
	LOFI_BOARD_INITIAL_VERSION: '42',
	ENOKI_PRIVATE_KEY: 'only-a-test-value-2222',
};
const CONFIG = { storeToken: ENV.KV_REST_API_TOKEN };
const verify = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();
const [ADA, BOLA] = [ada.toSuiAddress(), bola.toSuiAddress()];

let store, chain, pictures;
beforeEach(() => {
	store = fakeStore();
	chain = fakeChain();
	pictures = { asked: [], answer: () => new Response('a big picture') };
	forgetPictures();
	console.log = console.error = console.warn = () => {};
});

const net = (url, options) => {
	if (url.startsWith('https://store.test')) return store.fetch(url, options);
	if (url === 'https://graphql.mainnet.sui.io/graphql') return chain.fetch(url, options);
	pictures.asked.push(url);
	return Promise.resolve(pictures.answer());
};

async function call(handler, { body, url = '/', ip = '1.2.3.4', now = NOON, password, cookie, raw, ...more } = {}) {
	const headers = new Headers({ host: 'lofi.test', 'x-real-ip': ip, origin: 'https://lofi.test' });
	if (password) headers.set('authorization', `Bearer ${password}`);
	if (cookie) headers.set('cookie', cookie);
	const response = await handler({ url, headers, text: async () => JSON.stringify(body) }, { env: ENV, now, fetch: net, verify, ...more });
	return raw ? response : { status: response.status, ...(await response.json()) };
}

async function save(who, { name = 'Snow Tusk', face = 3, yeti, now = NOON, sent = {}, ip } = {}) {
	const body = { address: who.toSuiAddress(), name, face, ...(yeti !== undefined && { yeti }), at: now };
	const { signature } = await who.signPersonalMessage(new TextEncoder().encode(profileText(body)));
	return call(saveProfile, { body: { ...body, signature, ...sent }, now, ip });
}
const read = async (address, now = NOON, ip = '9.9.9.9') => (await call(readProfiles, { url: `/api/profile?of=${address}`, now, ip })).profiles[address];

// --- Finding them ---------------------------------------------------------------------------------------------------

test('yetis are found behind both kinds of keys, in every kiosk and on every page of it', async () => {
	chain.kiosk(ADA, ['hat', 1418, 'lock', -4321]);
	for (let i = 0; i < 11; i += 1) chain.kiosk(ADA, ['hat'], 'own');
	chain.kiosk(ADA, [...Array(120).fill('hat'), 77], 'own');
	chain.kiosk(BOLA, [5]);
	assert.deepEqual(await yetisOf(net, ADA), [
		{ n: 77, id: yetiId(77), frozen: false },
		{ n: 1418, id: yetiId(1418), frozen: false },
		{ n: 4321, id: yetiId(4321), frozen: true },
	]);
	assert.ok(chain.asked <= 6, `few questions, or the index turns us away (${chain.asked})`);
});

test('a wallet without a kiosk costs one question, and more than fifty keys are read to the end', async () => {
	assert.deepEqual(await yetisOf(net, ADA), []);
	assert.equal(chain.asked, 1);
	for (let i = 0; i < 60; i += 1) chain.kiosk(BOLA, i === 59 ? [5555] : []);
	assert.deepEqual((await yetisOf(net, BOLA)).map((y) => y.n), [5555]);
});

test('when the index is busy it is asked once more, when it is down we say that we do not know', async () => {
	chain.kiosk(ADA, [9]);
	chain.works = 'busy';
	assert.deepEqual((await yetisOf(net, ADA)).map((y) => y.n), [9]);
	chain.works = false;
	await assert.rejects(yetisOf(net, ADA));
	await assert.rejects(stillHas(net, ADA, yetiId(9)));
	assert.deepEqual(await call(listYetis, { url: `/api/yetis?of=${ADA}` }), { status: 503, error: 'yeti_unknown' });
});

test('the list gives keys to the pictures of revealed yetis only', async () => {
	chain.kiosk(ADA, [12, -13, 14, -15]);
	assert.deepEqual(await call(listYetis, { url: `/api/yetis?of=${ADA}` }), { status: 200, yetis: [{ n: 12, key: sealed(CONFIG, 12) }, { n: 14, key: sealed(CONFIG, 14) }], frozen: 2, more: 0 });
	for (const of of ['', '0x1', `${ADA},${BOLA}`]) assert.equal((await call(listYetis, { url: `/api/yetis?of=${of}` })).error, 'bad_address');
	for (let i = 0; i < YETI_CAPS.asksPerMinute; i += 1) await call(listYetis, { url: `/api/yetis?of=${BOLA}`, ip: '5.5.5.5' });
	assert.equal((await call(listYetis, { url: `/api/yetis?of=${BOLA}`, ip: '5.5.5.5' })).error, 'slow_down');
});

// --- Who may use which ------------------------------------------------------------------------------------------------

test('a player takes their own yeti, and everybody sees it, with the other face underneath', async () => {
	chain.kiosk(ADA, [1418, 7]);
	assert.deepEqual(await save(ada, { yeti: 1418 }), { status: 200, name: 'Snow Tusk', face: 3, yeti: sealed(CONFIG, 1418) });
	assert.deepEqual(await read(ADA), { name: 'Snow Tusk', face: 3, yeti: sealed(CONFIG, 1418) });
	// Back to an ordinary face: nothing of the yeti is left.
	assert.deepEqual(await save(ada, { face: 5 }), { status: 200, name: 'Snow Tusk', face: 5 });
	assert.deepEqual(await read(ADA), { name: 'Snow Tusk', face: 5 });
	assert.equal(store.data.has(yetiKey(ADA)), false);
});

test('nobody takes a yeti of somebody else, a frozen one, or one they did not sign for', async () => {
	chain.kiosk(ADA, [1418, 20]);
	chain.kiosk(BOLA, [-21]);
	assert.deepEqual(await save(bola, { yeti: 1418 }), { status: 403, error: 'not_your_yeti' });
	assert.deepEqual(await save(bola, { yeti: 21 }), { status: 403, error: 'yeti_frozen' });
	assert.equal((await save(ada, { yeti: 1418, sent: { yeti: 20 } })).error, 'bad_signature');
	assert.equal((await save(ada, { yeti: 1418, sent: { yeti: 0 } })).error, 'bad_signature');
	assert.equal((await save(ada, { yeti: 1418, sent: { face: 4 } })).error, 'bad_signature');
	for (const [i, yeti] of [-1, 5556, 1.5, '7', null].entries()) assert.equal((await save(ada, { sent: { yeti }, ip: `3.3.3.${i}` })).error, 'bad_face');
	assert.equal(await read(BOLA), undefined);
});

test('when Sui cannot be asked, nothing is saved and the old profile stays', async () => {
	chain.kiosk(ADA, [30]);
	await save(ada, { name: 'Ada' });
	chain.works = false;
	assert.deepEqual(await save(ada, { yeti: 30 }), { status: 503, error: 'yeti_unknown' });
	assert.deepEqual(await read(ADA), { name: 'Ada', face: 3 });
	assert.equal((await save(ada, { name: 'Ada two' })).status, 200, 'an ordinary face needs no chain');
});

test('taking a name away takes the yeti away too', async () => {
	chain.kiosk(ADA, [31]);
	await save(ada, { yeti: 31 });
	assert.equal((await call(removeProfile, { body: { address: ADA }, password: ENV.LOFI_STATS_PASSWORD })).status, 200);
	assert.equal(store.data.has(yetiKey(ADA)), false);
	assert.equal((await save(ada, { yeti: 31 })).error, 'name_refused');
});

// --- Sold ----------------------------------------------------------------------------------------------------------------

test('a sold yeti is gone from the leaderboard after a day, and the new owner can use it at once', async () => {
	chain.kiosk(ADA, [40]);
	const hers = chain.kiosk(BOLA, []);
	await save(ada, { yeti: 40 });
	chain.move(40, hers);
	assert.equal((await save(bola, { name: 'Bola', yeti: 40 })).status, 200);
	const asked = chain.asked;
	assert.ok((await read(ADA, NOON + DAY - 1000)).yeti, 'nobody looks again before a day is over');
	assert.equal(chain.asked, asked);
	await read(ADA, NOON + DAY + 1000); // this one looks
	assert.deepEqual(await read(ADA, NOON + DAY + 2000), { name: 'Snow Tusk', face: 3 });
	await read(BOLA, NOON + DAY + 1000);
	assert.ok((await read(BOLA, NOON + 2 * DAY)).yeti, 'she still has it');
});

test('moved into another kiosk of the same player it is still theirs', async () => {
	chain.kiosk(ADA, [41]);
	await save(ada, { yeti: 41 });
	chain.move(41, chain.kiosk(ADA, [], 'own'));
	await read(ADA, NOON + 2 * DAY);
	assert.ok((await read(ADA, NOON + 2 * DAY + 1000)).yeti);
	assert.equal(JSON.parse(store.data.get(yetiKey(ADA))).at, NOON + 2 * DAY, 'and the day begins anew');
});

test('when nobody can be asked, the last look counts for a week', async () => {
	chain.kiosk(ADA, [42]);
	await save(ada, { yeti: 42 });
	chain.works = false;
	assert.ok((await read(ADA, NOON + 7 * DAY)).yeti);
	assert.deepEqual(await read(ADA, NOON + 8 * DAY + 1000), { name: 'Snow Tusk', face: 3 });
	chain.works = true;
	store.data.delete(`yeti-check:${ADA}`); // (a quarter of an hour later)
	await read(ADA, NOON + 8 * DAY + 2000);
	assert.ok((await read(ADA, NOON + 8 * DAY + 3000)).yeti, 'once Sui answers again it is back');
});

test('one reader looks again for one player, the others do not wait', async () => {
	chain.kiosk(ADA, [43]);
	await save(ada, { yeti: 43 });
	const asked = chain.asked;
	await Promise.all(Array.from({ length: 5 }, (_, i) => read(ADA, NOON + 2 * DAY, `7.7.7.${i}`)));
	assert.equal(chain.asked - asked, 2);
});

test("the hunt's ranking shows the yeti as well", async () => {
	chain.kiosk(ADA, [44]);
	await save(ada, { yeti: 44 });
	const at = NOON;
	const { signature } = await ada.signPersonalMessage(new TextEncoder().encode(saveText({ address: ADA, at })));
	const cookie = (await call(login, { body: { address: ADA, at, signature }, raw: true })).headers.get('set-cookie').split(';')[0];
	const { ticket } = await call(beginHunt, { body: { begin: true } });
	const done = await call(endHunt, { body: { ticket, ms: 60_000, kills: 3, level: 2 }, cookie, now: NOON + 61_000 });
	assert.deepEqual([done.rank, done.you.yeti, done.you.face], [1, sealed(CONFIG, 44), 3]);
	assert.equal((await call(readHunts)).entries[0].yeti, sealed(CONFIG, 44));
});

// --- The pictures ----------------------------------------------------------------------------------------------------------

const picture = (key, more) => call(readPicture, { url: `/api/yeti?of=${key}`, raw: true, small: async (bytes) => Buffer.from(`small ${bytes}`), ...more });

test('a picture is made once, then it comes from our own store, and browsers may keep it', async () => {
	const key = sealed(CONFIG, 1418);
	const first = await picture(key);
	assert.deepEqual([first.status, first.headers.get('content-type'), await first.text()], [200, 'image/webp', 'small a big picture']);
	assert.match(first.headers.get('cache-control'), /immutable/);
	forgetPictures(); // another server
	pictures.answer = () => new Response('gone', { status: 404 });
	assert.equal(await (await picture(key)).text(), 'small a big picture');
	assert.deepEqual(pictures.asked, ['https://mysticyetinft.wal.app/images/1418.png']);
});

test('nobody gets a picture without its key', async () => {
	for (const key of ['', '4321', '4321-0000000000000000', sealed({ storeToken: 'another' }, 4321), `${sealed(CONFIG, 1)}x`, sealed(CONFIG, 1).replace(/^1/, '2')]) {
		const answer = await picture(key);
		assert.deepEqual([answer.status, (await answer.json()).error], [404, 'no_picture'], key);
	}
	assert.deepEqual(pictures.asked, []);
});

test('a picture that fails is not kept: the next one asks again', async () => {
	const key = sealed(CONFIG, 50);
	pictures.answer = () => new Response('busy', { status: 503 });
	const failed = await picture(key);
	assert.deepEqual([failed.status, failed.headers.get('cache-control')], [503, 'no-store']);
	pictures.answer = () => new Response('not a picture');
	assert.equal((await picture(key, { small: smallPicture })).status, 502);
	pictures.answer = () => new Response('a big picture');
	assert.equal((await picture(key)).status, 200);
});

test('the small picture is a round one of the right size, from a PNG or a JPEG', async () => {
	const big = sharp({ create: { width: 1024, height: 1024, channels: 3, background: '#7aa6ff' } });
	for (const bytes of [await big.png().toBuffer(), await big.jpeg().toBuffer()]) {
		const { data, info } = await sharp(await smallPicture(bytes)).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
		assert.deepEqual([info.width, info.height], [192, 192]);
		const alpha = (x, y) => data[(y * 192 + x) * 4 + 3];
		assert.ok(alpha(2, 2) === 0 && alpha(96, 96) === 255 && alpha(96, 14) === 255 && alpha(20, 20) === 0);
		assert.ok(data[(96 * 192 + 96) * 4 + 2] > 230, 'in its own colours');
		assert.ok(alpha(96, 2) > 180 && alpha(2, 96) > 180 && alpha(189, 96) > 180 && alpha(96, 6) < 20, 'in the thin ring of our own faces, which stands a little away from it');
	}
	for (const odd of [sharp({ create: { width: 900, height: 300, channels: 3, background: '#fff' } }).png(), sharp({ create: { width: 64, height: 64, channels: 3, background: '#fff' } }).png()]) {
		await assert.rejects(smallPicture(await odd.toBuffer()));
	}
	await assert.rejects(smallPicture(Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="900" height="900"/>')));
});
