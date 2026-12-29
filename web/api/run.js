// /api/run: a survival run on Sui, from its beginning to its end. The rules are in lib/runs.js, and what happens on Sui in lib/chain.js.
import { chain, publicReferee, refusal } from '../lib/chain.js';
import { openRun, removeRun, tellRun, whoIsTheReferee } from '../lib/runs.js';

const deps = () => ({ env: process.env, fetch, chain, why: refusal, referee: publicReferee });

export const GET = (request) => whoIsTheReferee(request, deps());
export const POST = (request) => openRun(request, deps());
export const PUT = (request) => tellRun(request, deps());
export const DELETE = (request) => removeRun(request, deps());
