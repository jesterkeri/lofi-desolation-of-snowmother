// /api/yeti: the small round picture of a Mystic Yeti. The rules are in lib/yetis.js.
import { smallPicture } from '../lib/yeti_picture.js';
import { readPicture } from '../lib/yetis.js';

export const GET = (request) => readPicture(request, { env: process.env, fetch, small: smallPicture });
