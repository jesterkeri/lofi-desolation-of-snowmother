// POST /api/sponsor: a player takes a survival run that is over. Builds the one call they sign, and Enoki pays for it. The rules are in lib/runs.js.
import { EnokiClient } from '@mysten/enoki/client';

import { chain, refusal } from '../lib/chain.js';
import { claimRun } from '../lib/runs.js';

export function POST(request) {
	return claimRun(request, {
		env: process.env,
		fetch,
		chain,
		why: refusal,
		enoki: (config) => new EnokiClient({ apiKey: config.enokiKey }),
	});
}
