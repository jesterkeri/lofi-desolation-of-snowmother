// GET /api/stats: the numbers for public/numbers.html, behind a password. The rules are in lib/players.js.
import { stats } from '../lib/players.js';

export function GET(request) {
	return stats(request, { env: process.env, fetch });
}
