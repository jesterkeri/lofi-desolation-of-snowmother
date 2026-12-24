// The real @mysten packages against what our code expects of them. Needs `npm install`, no network and no keys:
//     node --test tests/packages.test.js
import assert from 'node:assert/strict';
import { test } from 'node:test';

import { EnokiClient } from '@mysten/enoki/client';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { Transaction } from '@mysten/sui/transactions';
import { fromBase64 } from '@mysten/sui/utils';

import * as execute from '../api/execute.js';
import * as sponsor from '../api/sponsor.js';
import { buildCall } from '../lib/call.js';

const id = (byte) => `0x${byte.repeat(32)}`;
const CONFIG = { packageId: id('11'), boardId: id('22'), boardVersion: '42' };
const RUN = { score: 550, waves: 1, kills: 2, timeMs: 39_718 };

/** What Enoki does with our call: adds the player as the sender and itself as the one who pays. */
async function sponsored(player) {
	const tx = Transaction.fromKind(await buildCall(CONFIG, RUN));
	tx.setSender(player);
	tx.setGasOwner(id('33'));
	tx.setGasPrice(1000);
	tx.setGasBudget(5_000_000);
	tx.setGasPayment([{ objectId: id('44'), version: '1', digest: '4vJ9JU1bJJE96FWSJKvHsmmFADCg4gpZQff4P3bkLKi' }]);
	return Buffer.from(await tx.build()).toString('base64');
}

test('the call is one submit_score with our board, the run and the clock', async () => {
	const { commands, inputs } = Transaction.fromKind(await buildCall(CONFIG, RUN)).getData();
	assert.equal(commands.length, 1);
	const call = commands[0].MoveCall;
	assert.deepEqual([call.package, call.module, call.function], [CONFIG.packageId, 'leaderboard', 'submit_score']);
	assert.equal(call.arguments.length, 6);
	const shared = inputs.map((i) => i.Object?.SharedObject).filter(Boolean);
	assert.deepEqual(shared.map((o) => [o.objectId, Boolean(o.mutable)]), [[CONFIG.boardId, true], [id('00').slice(0, -1) + '6', false]]);
	const numbers = inputs.filter((i) => i.Pure).map((i) => Number(Buffer.from(fromBase64(i.Pure.bytes)).readBigUInt64LE()));
	assert.deepEqual(numbers, [550, 1, 2, 39_718]);
});

test('signing does not change the bytes Enoki holds', async () => {
	const player = new Ed25519Keypair();
	const bytes = await sponsored(player.toSuiAddress());
	// What the Google wallet does: reads them, builds them again, signs the result.
	const signed = await player.signTransaction(await Transaction.from(bytes).build());
	assert.equal(signed.bytes, bytes);
});

test('the functions and the Enoki client have the parts we call', () => {
	assert.equal(typeof sponsor.POST, 'function');
	assert.equal(typeof execute.POST, 'function');
	const enoki = new EnokiClient({ apiKey: 'enoki_private_only-a-test-value' });
	assert.equal(typeof enoki.createSponsoredTransaction, 'function');
	assert.equal(typeof enoki.executeSponsoredTransaction, 'function');
});
