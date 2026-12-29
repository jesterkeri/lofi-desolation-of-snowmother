// Stands for Enoki on a Sui network of our own: it has some coins and pays for what others sign, out of its address balance, as Enoki does. So many transactions can go at once.
import { Transaction } from '@mysten/sui/transactions';

export function station(client, pair) {
	const address = pair.toSuiAddress();
	const waiting = new Map();
	const send = async (transaction, sign, include) => {
		const { signature } = await pair.signTransaction(transaction);
		const result = await client.executeTransaction({ transaction, signatures: [sign, signature], include });
		await client.waitForTransaction({ result });
		return result;
	};
	const paid = (tx) => {
		tx.setGasOwner(address);
		tx.setGasPayment([]);
		return tx;
	};
	return {
		/** For lib/chain.js: what the referee sends. */
		async pay(_client, _config, make, signer, include) {
			const bytes = await paid(make()).build({ client });
			return send(bytes, (await signer.signTransaction(bytes)).signature, include);
		},
		/** For lib/runs.js and lib/server.js: what a player signs. */
		enoki: () => ({
			async createSponsoredTransaction({ transactionKindBytes, sender }) {
				const tx = paid(Transaction.fromKind(transactionKindBytes));
				tx.setSender(sender);
				const bytes = await tx.build({ client });
				const digest = await tx.getDigest({ client });
				waiting.set(digest, bytes);
				return { bytes: Buffer.from(bytes).toString('base64'), digest };
			},
			async executeSponsoredTransaction({ digest, signature }) {
				const result = await send(waiting.get(digest), signature);
				if (!result.Transaction?.status.success) throw new Error('Sui refused it');
				return { digest };
			},
		}),
	};
}
