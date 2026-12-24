// The "beat my score" link, run as the page runs it. node --test tests/challenge.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const CODE = readFileSync(new URL('../public/challenge.js', import.meta.url), 'utf8');
const BY = `0x${'ab'.repeat(32)}`;

function page(search, { agent = 'Windows', share, copy = async () => {}, profiles = {} } = {}) {
	const seen = { asked: [], copied: '' };
	const window = {};
	vm.runInNewContext(CODE, {
		window,
		URL,
		URLSearchParams,
		location: { search, origin: 'https://lofi.test' },
		navigator: { userAgent: agent, maxTouchPoints: 0, share, clipboard: { writeText: async (text) => ((seen.copied = text), copy()) } },
		fetch: async (url) => (seen.asked.push(url), { ok: true, json: async () => ({ profiles }) }),
	});
	return { ...window.LofiChallenge, seen };
}
const target = (p) => JSON.parse(p.target());
const settle = () => new Promise((ok) => setTimeout(ok, 5));

test('a link gives the score, and the name from the profile of whoever sent it', async () => {
	const p = page(`?beat=11950&by=${BY}`, { profiles: { [BY]: { name: 'Jester', face: 11 } } });
	await settle();
	assert.deepEqual(target(p), { score: 11950, name: 'Jester', face: 11 });
	assert.deepEqual(p.seen.asked, [`/api/profile?of=${BY}`]);
});

test('nonsense in the link is no challenge, and nobody is asked about it', async () => {
	for (const search of ['', '?beat=0', '?beat=-5', '?beat=1e9', '?beat=99999999', '?beat=<b>', `?by=${BY}`]) {
		const p = page(search);
		await settle();
		assert.equal(target(p).score, 0, search);
		assert.equal(p.seen.asked.length, 0, search);
	}
	const p = page('?beat=500&by=Rude%20Name&name=Rude');
	await settle();
	assert.deepEqual(target(p), { score: 500, name: '', face: -1 });
	assert.equal(p.seen.asked.length, 0);
});

test('a computer copies the link, a phone opens its share sheet', async () => {
	const pc = page('');
	assert.equal(await new Promise((ok) => pc.share(11950, BY, ok)), 'copied');
	assert.equal(pc.seen.copied, `I reached 11,950 points in Lofi: Desolation of Snowmother. Can you beat me? https://lofi.test/?beat=11950&by=${BY}`);
	let sent;
	const phone = page('', { agent: 'Android', share: async (what) => void (sent = what) });
	assert.equal(await new Promise((ok) => phone.share(300, '', ok)), 'shared');
	assert.equal(sent.url, 'https://lofi.test/?beat=300');
});

test('closing the share sheet and a browser that says no are told apart', async () => {
	const fail = (name) => async () => {
		throw Object.assign(new Error(name), { name });
	};
	const closed = page('', { agent: 'iPhone', share: fail('AbortError') });
	assert.equal(await new Promise((ok) => closed.share(300, '', ok)), 'cancelled');
	const no = page('', { copy: fail('NotAllowedError') });
	assert.equal(await new Promise((ok) => no.share(300, '', ok)), 'blocked');
});
