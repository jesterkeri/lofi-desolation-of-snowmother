// Did the owner of this address sign this text? Needs @mysten/sui, unlike lib/profiles.js, and asks a Sui node, because
// only a node can check a Google (zkLogin) signature.
import { SuiGrpcClient } from '@mysten/sui/grpc';
import { isValidPersonalMessageSignature } from '@mysten/sui/verify';

export const verify = (config, text, signature, address) =>
	isValidPersonalMessageSignature(text, signature, {
		address,
		client: new SuiGrpcClient({ network: config.network, baseUrl: `https://fullnode.${config.network}.sui.io:443` }),
	});
