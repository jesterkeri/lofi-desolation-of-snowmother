// What the server does on Sui, as the referee of ../../move/sources/runs.move: it opens runs, tells them of their waves, says who may claim one, and takes a place off a leaderboard.
// Enoki pays for all of it. Needs the @mysten packages, unlike lib/runs.js.
import { createHmac } from 'node:crypto';

import { EnokiClientError, enoki, isStaleTransactionError } from '@mysten/enoki/client';
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { Transaction } from '@mysten/sui/transactions';
import { fromHex, normalizeSuiAddress, toBase64 } from '@mysten/sui/utils';

import { nodeOf } from './ids.js';
import { MODES, Run, RunOpened } from './run_types.js';

const PERMIT = 'Lofi: this run belongs to '; // as in the contract
const bytesOf = (id) => fromHex(normalizeSuiAddress(id).slice(2));

/** The referee's key pair. It is made from the counter store's token, which only our server knows, so there is no other secret to look after. The hall on Sui knows its public half. */
export function refereeOf(config) {
	return Ed25519Keypair.fromSecretKey(createHmac('sha256', config.storeToken).update("the referee of Lofi's runs").digest());
}

/** What everybody may know of it. (It needs nothing but the store's token, because the hall on Sui can only be made once this is known.) */
export function publicReferee(config) {
	const pair = refereeOf(config);
	return { address: pair.toSuiAddress(), key: Buffer.from(pair.getPublicKey().toRawBytes()).toString('hex') };
}

/** Has Enoki pay and send it. It is built anew when Enoki's own address or the gas price has just changed. */
async function paidByEnoki(client, config, make, signer, include) {
	const paying = client.$extend(enoki({ apiKey: config.enokiKey }));
	try {
		return await paying.enoki.sponsorAndExecuteTransaction({ transaction: make(), signer, include });
	} catch (error) {
		if (!isStaleTransactionError(error)) throw error;
		return paying.enoki.sponsorAndExecuteTransaction({ transaction: make(), signer, include });
	}
}

/** Why Sui has refused something, by the name it has in the contract ("EWrongWave"), or "" when that isn't what went wrong. */
export function refusal(error) {
	for (let e = error; e; e = e.cause) {
		const abort = (e.executionError ?? e).MoveAbort;
		if (abort) return abort.cleverError?.constantName ?? `abort ${abort.abortCode}`;
	}
	// (Enoki tries it out as well, and answers with words)
	return error instanceof EnokiClientError && /MoveAbort/.test(JSON.stringify(error.errors)) ? 'by Enoki' : '';
}

/** `pay` is there for tests on a network of our own, where there is no Enoki. */
export function chain(config, { pay = paidByEnoki } = {}) {
	const client = new SuiGrpcClient({ network: config.network, baseUrl: nodeOf(config) });
	const referee = refereeOf(config);

	const send = async (fill, include) => {
		const make = () => {
			const tx = new Transaction();
			tx.setSender(referee.toSuiAddress());
			fill(tx);
			return tx;
		};
		const result = await pay(client, config, make, referee, include);
		const done = result.Transaction ?? result.FailedTransaction;
		if (!done.status.success) throw Object.assign(new Error('Sui refused it'), { executionError: done.status.error });
		return done;
	};
	const call = (tx, name, args) => tx.moveCall({ target: `${config.packageId}::runs::${name}`, arguments: args });
	const hall = (tx) => tx.sharedObjectRef({ objectId: config.hallId, initialSharedVersion: config.hallVersion, mutable: true });
	const shared = (tx, run) => tx.sharedObjectRef({ objectId: run.id, initialSharedVersion: run.version, mutable: true });

	return {
		referee: publicReferee(config),

		/** -> { id, version, number, openedAt } */
		async open(mode, level) {
			const done = await send((tx) => call(tx, 'open', [hall(tx), tx.pure.u8(MODES.indexOf(mode)), tx.pure.u8(level), tx.object.clock()]), { events: true, effects: true });
			const event = RunOpened.parse(done.events.find((e) => e.eventType.endsWith('::runs::RunOpened')).bcs);
			const id = normalizeSuiAddress(event.run);
			const made = done.effects.changedObjects.find((o) => normalizeSuiAddress(o.objectId) === id);
			return { id, version: made.outputOwner.Shared.initialSharedVersion, number: event.number, openedAt: event.opened_at_ms };
		},

		/** Waves from number `first` on, all in one transaction. over = Lofi has fallen in the last one. */
		async tell(run, { first, waves, over }) {
			await send((tx) => {
				const it = shared(tx, run);
				waves.forEach(({ fallen, slams, ms }, i) => {
					const name = over && i === waves.length - 1 ? 'close' : 'mark';
					call(tx, name, [it, tx.pure.u64(first + i), tx.pure.vector('u8', fallen), tx.pure.u8(slams), tx.pure.u64(ms), tx.object.clock()]);
				});
			}, {});
		},

		/** The run as it stands on Sui now (run_types.js). */
		async look(run) {
			const { object } = await client.getObject({ objectId: run.id, include: { content: true } });
			return Run.parse(object.content);
		},

		/** The one call a player signs: this run is mine. As Enoki wants it (without sender and gas), base64. Needs no network. */
		async claim(run, player) {
			const permit = await referee.sign(new Uint8Array([...new TextEncoder().encode(PERMIT), ...bytesOf(run.id), ...bytesOf(player)]));
			const tx = new Transaction();
			call(tx, 'claim', [hall(tx), shared(tx, run), tx.pure.vector('u8', permit)]);
			return toBase64(await tx.build({ onlyTransactionKind: true }));
		},

		async remove(mode, player) {
			await send((tx) => call(tx, 'remove', [hall(tx), tx.pure.u8(MODES.indexOf(mode)), tx.pure.address(player)]), {});
		},
	};
}
