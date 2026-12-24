// /api/profile: the players' names and pictures. The rules are in lib/profiles.js.
import { readProfiles, removeProfile, saveProfile } from '../lib/profiles.js';
import { verify } from '../lib/verify.js';

export const GET = (request) => readProfiles(request, { env: process.env, fetch });
export const POST = (request) => saveProfile(request, { env: process.env, fetch, verify });
export const DELETE = (request) => removeProfile(request, { env: process.env, fetch });
