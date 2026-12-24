// The players' profiles: who may set one, which names are fine, what is refused. node --test tests/profiles.test.js
// The signatures are real ones, made with a throwaway key; only a Google signature needs a Sui node (see README.md).
import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';

import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';

import { profileText } from '../lib/profile_text.js';
import { FACES, PROFILE_CAPS, readName, readProfiles, removeProfile, saveProfile } from '../lib/profiles.js';
import { fakeStore } from './fake_store.js';

const NOON = Date.UTC(2026, 11, 26, 12);
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = {
	KV_REST_API_URL: 'https://store.test',
	KV_REST_API_TOKEN: 'only-a-test-value-1111',
	LOFI_STATS_PASSWORD: 'only-a-test-password',
	SUI_NETWORK: 'testnet',
	LOFI_PACKAGE_ID: id('11'),
	LOFI_BOARD_ID: id('22'),
	LOFI_BOARD_INITIAL_VERSION: '42',
	a_private_reference: 'only-a-test-value-2222',
};
const verify = (_config, text, signature, address) => isValidPersonalMessageSignature(text, signature, { address, offline: true });
const ada = new Ed25519Keypair();
const bola = new Ed25519Keypair();

let store;
beforeEach(() => {
	store = fakeStore();
	console.log = console.error = () => {};
});

async function signed(who, { name = 'Snow Tusk', face = 3, at = NOON, address = who.toSuiAddress() } = {}) {
	const { signature } = await who.signPersonalMessage(new TextEncoder().encode(profileText({ address, name, face, at })));
	return { address, name, face, at, signature };
}

async function call(handler, { body, url = '/api/profile', ip = '1.2.3.4', origin = 'https://lofi.test', now = NOON, password } = {}) {
	const headers = new Headers({ host: 'lofi.test', 'x-real-ip': ip, origin });
	if (password) headers.set('authorization', `Bearer ${password}`);
	const response = await handler({ url, headers, text: async () => JSON.stringify(body) }, { env: ENV, now, fetch: store.fetch, verify });
	return { status: response.status, ...(await response.json()) };
}
const save = (body, more) => call(saveProfile, { body, ...more });
const read = (...of) => call(readProfiles, { url: `/api/profile?of=${of.join(',')}` });

test('a player sets a profile and everyone can read it', async () => {
	assert.deepEqual(await save(await signed(ada, { name: '  Snow   Tusk ' })), { status: 200, name: 'Snow Tusk', face: 3 });
	const { profiles } = await read(ada.toSuiAddress(), bola.toSuiAddress());
	assert.deepEqual(profiles, { [ada.toSuiAddress()]: { name: 'Snow Tusk', face: 3 } });
	await save(await signed(ada, { name: 'Ada', face: 0 }));
	assert.equal((await read(ada.toSuiAddress())).profiles[ada.toSuiAddress()].name, 'Ada');
});

test('nobody can name somebody else, or change what was signed', async () => {
	assert.equal((await save(await signed(bola, { address: ada.toSuiAddress() }))).error, 'bad_signature');
	const mine = await signed(ada);
	for (const change of [{ name: 'Someone' }, { face: 4 }, { at: NOON + 1 }, { address: bola.toSuiAddress() }]) {
		assert.equal((await save({ ...mine, ...change })).error, 'bad_signature');
	}
	assert.deepEqual((await read(ada.toSuiAddress())).profiles, {});
});

test('an old signature, a wrong picture and another website are refused', async () => {
	assert.equal((await save(await signed(ada, { at: NOON - 6 * 60_000 }))).error, 'expired');
	for (const [i, face] of [-1, FACES, 1.5, '3', null].entries()) assert.equal((await save({ ...(await signed(ada)), face }, { ip: `3.3.3.${i}` })).error, 'bad_face');
	assert.equal((await save(await signed(ada), { origin: 'https://other.test' })).error, 'wrong_origin');
	assert.equal((await save({ ...(await signed(ada)), signature: 'AA AA' })).error, 'bad_signature');
	assert.equal((await save({ ...(await signed(ada)), address: 'ada' })).error, 'bad_address');
});

test('names: real ones pass, whatever the language of the letters', () => {
	for (const name of ['Ada', 'Kike', 'Nazir', 'Ṣadé', 'Therapist', 'Raccoon', 'Ọlá', 'Chukwuemeka', "O'Brien", 'Müller', 'Yeti_99', 'Lofi fan', 'J.J.']) {
		assert.equal(readName(name), name);
	}
});

test('names: too short, too long, odd signs, addresses, insults and pretending to be us are refused', () => {
	for (const name of ['', 'ab', 'x'.repeat(17), 'a\nb c', 'a\u202Eb c', '12345', '...', '0x6a5fe773', '<b>hi</b>', '你好你好', 'Ada\u{1F600}', null, 7]) {
		assert.throws(() => readName(name), { code: 'bad_name' }, String(name));
	}
	for (const name of ['Admin', 'L0fi', 'f.u.c.k you', 'N1gg3r', 'jester_keri', 'Hitler 88', 'Nazi']) {
		assert.throws(() => readName(name), { code: 'name_refused' }, name);
	}
});

test('a player changes it 10 times a day, and false signatures cost them nothing', async () => {
	for (let i = 0; i < 3; i += 1) await save(await signed(bola, { address: ada.toSuiAddress() }), { ip: `9.9.9.${i}` });
	for (let i = 0; i < PROFILE_CAPS.perPlayerPerDay; i += 1) assert.equal((await save(await signed(ada), { ip: `1.1.1.${i}` })).status, 200);
	assert.equal((await save(await signed(ada), { ip: '2.2.2.2' })).error, 'profile_limit');
});

test('one network is slowed down', async () => {
	for (let i = 0; i < PROFILE_CAPS.perMinute; i += 1) await save(await signed(ada));
	assert.equal((await save(await signed(ada))).error, 'slow_down');
});

test('reading takes real addresses only, and not too many', async () => {
	assert.equal((await read('')).error, 'bad_address');
	assert.equal((await read('profile-off:x')).error, 'bad_address');
	assert.equal((await read(...Array.from({ length: 22 }, (_, i) => `0x${String(i).padStart(64, '0')}`))).error, 'bad_address');
});

test('the password takes a name away for good, and nothing else does', async () => {
	const address = ada.toSuiAddress();
	await save(await signed(ada));
	assert.equal((await call(removeProfile, { body: { address } })).error, 'wrong_password');
	assert.equal((await call(removeProfile, { body: { address }, password: 'a-wrong-password' })).error, 'wrong_password');
	assert.equal((await call(removeProfile, { body: { address }, password: ENV.LOFI_STATS_PASSWORD })).status, 200);
	assert.deepEqual((await read(address)).profiles, {});
	assert.equal((await save(await signed(ada, { name: 'Again' }))).error, 'name_refused');
});

test('a broken store saves nothing and says so', async () => {
	store.works = false;
	assert.equal((await save(await signed(ada))).status, 502);
});
