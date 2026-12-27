// /api/yetis: which Mystic Yetis an address holds. The rules are in lib/yetis.js.
import { listYetis } from '../lib/yetis.js';

export const GET = (request) => listYetis(request, { env: process.env, fetch });
