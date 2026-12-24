// The one call we pay for. Needs @mysten/sui, unlike lib/server.js.
import { Transaction } from '@mysten/sui/transactions';
import { toBase64 } from '@mysten/sui/utils';

/** leaderboard::submit_score for our board, and nothing else. Needs no network. */
export async function buildCall(config, run) {
	const tx = new Transaction();
	tx.moveCall({
		target: `${config.packageId}::leaderboard::submit_score`,
		arguments: [
			tx.sharedObjectRef({
				objectId: config.boardId,
				initialSharedVersion: config.boardVersion,
				mutable: true,
			}),
			tx.pure.u64(run.score),
			tx.pure.u64(run.waves),
			tx.pure.u64(run.kills),
			tx.pure.u64(run.timeMs),
			tx.object.clock(),
		],
	});
	return toBase64(await tx.build({ onlyTransactionKind: true }));
}
