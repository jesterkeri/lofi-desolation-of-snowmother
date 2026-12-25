// /api/save/hunt: the hunt's ranking. The rules are in lib/hunts.js. It lies under /api/save because the cookie that says who somebody is only goes there.
import { beginHunt, endHunt, readHunts, removeHunt } from '../../lib/hunts.js';

export const GET = (request) => readHunts(request, { env: process.env, fetch });
export const POST = (request) => beginHunt(request, { env: process.env });
export const PUT = (request) => endHunt(request, { env: process.env, fetch });
export const DELETE = (request) => removeHunt(request, { env: process.env, fetch });
