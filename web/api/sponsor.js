// POST /api/sponsor: builds the one call we pay for and gives it to the player to sign. The rules are in lib/server.js.
import { EnokiClient } from '@mysten/enoki/client';

import { buildCall } from '../lib/call.js';
import { sponsor } from '../lib/server.js';

export function POST(request) {
	return sponsor(request, {
		env: process.env,
		fetch,
		buildCall,
		enoki: (config) => new EnokiClient({ apiKey: config.enokiKey }),
	});
}
