// POST /api/execute: has Enoki run a transaction the player signed. The rules are in lib/server.js.
import { EnokiClient } from '@mysten/enoki/client';

import { execute } from '../lib/server.js';

export function POST(request) {
	return execute(request, {
		env: process.env,
		fetch,
		enoki: (config) => new EnokiClient({ apiKey: config.enokiKey }),
	});
}
