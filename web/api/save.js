// /api/save: a player's saved game. The rules are in lib/saves.js.
import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { verify } from '../lib/verify.js';

export const GET = (request) => readSave(request, { env: process.env, fetch });
export const PUT = (request) => writeSave(request, { env: process.env, fetch });
export const POST = (request) => login(request, { env: process.env, fetch, verify });
export const DELETE = (request) => logout(request);
