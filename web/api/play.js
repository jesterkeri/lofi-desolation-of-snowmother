// POST /api/play: counts a player or a survival run. The rules are in lib/players.js.
import { play } from '../lib/players.js';

export function POST(request) {
	return play(request, { env: process.env, fetch });
}
