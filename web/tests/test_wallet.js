// A wallet for tests in a real browser (tools/save_probe.mjs wallet): it has a key of its own, made up here and worth nothing, and signs what it is asked to without a question.
// The probe puts it on the page itself, so it is never part of a site.
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import { Transaction } from '@mysten/sui/transactions';
import { toBase64 } from '@mysten/sui/utils';
import { registerWallet } from '@mysten/wallet-standard';

const pair = Ed25519Keypair.fromSecretKey(Uint8Array.from({ length: 32 }, (_, i) => (SEED >> ((i % 4) * 8)) & 255)); // (SEED: tools/save_probe.mjs puts a number there)
const account = { address: pair.toSuiAddress(), publicKey: pair.getPublicKey().toRawBytes(), chains: ['sui:testnet', 'sui:localnet'], features: ['sui:signPersonalMessage', 'sui:signTransaction'] };
window.__signed = [];
window.__sent = 0; // transactions

registerWallet({
	version: '1.0.0',
	name: 'Test wallet',
	icon: 'data:image/svg+xml;base64,PHN2Zy8+',
	chains: account.chains,
	accounts: [account],
	features: {
		'standard:connect': { version: '1.0.0', connect: async () => ({ accounts: [account] }) },
		'standard:disconnect': { version: '1.0.0', disconnect: async () => {} },
		'standard:events': { version: '1.0.0', on: () => () => {} },
		'sui:signPersonalMessage': {
			version: '1.1.0',
			signPersonalMessage: async ({ message }) => {
				window.__signed.push(new TextDecoder().decode(message));
				return pair.signPersonalMessage(message);
			},
		},
		'sui:signTransaction': {
			version: '2.0.0',
			signTransaction: async ({ transaction }) => {
				const bytes = await Transaction.from(await transaction.toJSON()).build();
				window.__sent += 1;
				return { bytes: toBase64(bytes), signature: (await pair.signTransaction(bytes)).signature };
			},
		},
	},
});
