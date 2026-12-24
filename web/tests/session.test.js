// The remembered Google sign-in, with a stand-in for Enoki's wallet.
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { rememberedAccounts, stillSignedIn } from '../session.js';

const NOW = 1_800_000_000_000;

function wallet(accounts, session) {
	const seen = { silent: null, disconnected: 0 };
	return {
		seen,
		features: {
			'standard:connect': { connect: async (input) => ((seen.silent = input?.silent), { accounts }) },
			'standard:disconnect': { disconnect: async () => void (seen.disconnected += 1) },
			'enoki:getSession': { getSession: async () => session },
		},
	};
}

test('a good sign-in comes back without a window', async () => {
	const w = wallet([{ address: '0x1' }], { jwt: 'x', expiresAt: NOW + 3_600_000 });
	assert.deepEqual(await rememberedAccounts(w, NOW), [{ address: '0x1' }]);
	assert.equal(w.seen.silent, true);
	assert.equal(w.seen.disconnected, 0);
});

test('one that has run out, or never finished, is cleared', async () => {
	for (const session of [{ jwt: 'x', expiresAt: NOW - 1 }, { jwt: 'x', expiresAt: NOW + 5_000 }, { expiresAt: NOW + 3_600_000 }, null]) {
		const w = wallet([{ address: '0x1' }], session);
		assert.deepEqual(await rememberedAccounts(w, NOW), []);
		assert.equal(w.seen.disconnected, 1);
	}
});

test('a guest stays a guest', async () => {
	const w = wallet([], null);
	assert.deepEqual(await rememberedAccounts(w, NOW), []);
	assert.equal(w.seen.disconnected, 0);
	assert.equal(await stillSignedIn(w, NOW), false);
});
