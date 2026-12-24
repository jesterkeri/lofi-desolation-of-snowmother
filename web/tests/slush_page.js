// Shows our contract to a wallet, so a warning about it can be flagged for review early. Runs on this computer only: http://localhost:3000/slush.html. The player's own wallet pays, not Enoki.
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Transaction } from '@mysten/sui/transactions';
import { getWallets, signAndExecuteTransaction } from '@mysten/wallet-standard';

const PACKAGE = '0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14';
const BOARD = '0x4bbf4e7ba93fe11a2979052853370e99842de143e5eb6a278e7e29214fe8aa49';
const client = new SuiGrpcClient({ network: 'testnet', baseUrl: 'https://fullnode.testnet.sui.io:443' });
const say = (text) => (document.getElementById('note').textContent = text);

function draw() {
	const wallets = getWallets().get().filter((w) => w.chains.includes('sui:testnet') && 'standard:connect' in w.features);
	document.getElementById('wallets').replaceChildren(
		...wallets.map((wallet) => {
			const button = document.createElement('button');
			button.textContent = wallet.name;
			button.addEventListener('click', () => send(wallet));
			return button;
		}),
	);
	if (!wallets.length) say('No Sui wallet found in this browser. Open this page in the browser where Slush is installed.');
	else say('');
}

async function send(wallet) {
	try {
		say('Waiting for the wallet');
		const { accounts } = await wallet.features['standard:connect'].connect();
		const account = accounts.find((a) => a.chains.includes('sui:testnet'));
		if (!account) return say('Switch the wallet to Testnet, then try again.');
		const tx = new Transaction();
		tx.setSender(account.address);
		tx.moveCall({
			target: `${PACKAGE}::leaderboard::submit_score`,
			arguments: [
				tx.sharedObjectRef({ objectId: BOARD, initialSharedVersion: '1', mutable: true }),
				tx.pure.u64(100), // one wolf, no wave cleared
				tx.pure.u64(0),
				tx.pure.u64(1),
				tx.pure.u64(20_000),
				tx.object.clock(),
			],
		});
		const { digest } = await signAndExecuteTransaction(wallet, {
			account,
			chain: 'sui:testnet',
			transaction: { toJSON: () => tx.toJSON({ client }) },
		});
		say(`Sent: ${digest}`);
	} catch (error) {
		console.error(error);
		say(`Not sent: ${error?.message ?? error}`);
	}
}

getWallets().on('register', draw);
draw();
