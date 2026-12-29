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
import * as run from '../api/run.js';
import { chain, refereeOf } from '../lib/chain.js';

const id = (byte) => `0x${byte.repeat(32)}`;
const CONFIG = { network: 'testnet', packageId: id('11'), hallId: id('22'), hallVersion: '42', storeToken: 'only-a-test-value-1111', enokiKey: 'only-a-test-value-2222' };
const RUN = { id: id('55'), version: '7' };

/** What Enoki does with our call: adds the player as the sender and itself as the one who pays. */
async function sponsored(player) {
	const tx = Transaction.fromKind(await chain(CONFIG).claim(RUN, player));
	tx.setSender(player);
	tx.setGasOwner(id('33'));
	tx.setGasPrice(1000);
	tx.setGasBudget(5_000_000);
	tx.setGasPayment([{ objectId: id('44'), version: '1', digest: '4vJ9JU1bJJE96FWSJKvHsmmFADCg4gpZQff4P3bkLKi' }]);
	return Buffer.from(await tx.build()).toString('base64');
}

test('what a player signs is one claim: the hall, their run, and the referee\'s word that it is theirs', async () => {
	const player = new Ed25519Keypair().toSuiAddress();
	const { commands, inputs } = Transaction.fromKind(await chain(CONFIG).claim(RUN, player)).getData();
	assert.equal(commands.length, 1);
	const call = commands[0].MoveCall;
	assert.deepEqual([call.package, call.module, call.function], [CONFIG.packageId, 'runs', 'claim']);
	assert.equal(call.arguments.length, 3);
	const shared = inputs.map((i) => i.Object?.SharedObject).filter(Boolean);
	assert.deepEqual(shared.map((o) => [o.objectId, String(o.initialSharedVersion), Boolean(o.mutable)]), [[CONFIG.hallId, '42', true], [RUN.id, '7', true]]);
	const permit = fromBase64(inputs.find((i) => i.Pure).Pure.bytes).slice(1); // (after its length)
	const text = Buffer.concat([Buffer.from('Lofi: this run belongs to '), Buffer.from(RUN.id.slice(2), 'hex'), Buffer.from(player.slice(2), 'hex')]);
	assert.ok(await refereeOf(CONFIG).getPublicKey().verify(text, permit));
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
	for (const method of ['GET', 'POST', 'PUT', 'DELETE']) assert.equal(typeof run[method], 'function');
	const enoki = new EnokiClient({ apiKey: 'enoki_private_only-a-test-value' });
	assert.equal(typeof enoki.createSponsoredTransaction, 'function');
	assert.equal(typeof enoki.executeSponsoredTransaction, 'function');
	assert.equal(typeof enoki.sponsorAndExecuteTransaction, 'function');
});
