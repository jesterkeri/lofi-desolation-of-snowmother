// The site on this computer: an exported game, public/ and the /api functions, at http://localhost:3000.
//     node tests/local_server.js <folder with the exported game> [pretend]
//     node tests/local_server.js <folder made by make_site.js> site as Vercel will serve it, with its headers
// The counters are kept in memory (fake_store.js) and are gone when it stops, and so is Sui (fake_sui.js): the leaderboards here are made up. "pretend" puts a stand-in wallet on the
// page. Without it the page gets the real sui_bridge.js.
//     LOFI_CHAIN=tests/on_chain.json node tests/local_server.js ... with the Sui network that runs on this computer instead (on_chain.mjs keep)
import { createReadStream, readFileSync } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

import { SuiGrpcClient } from '@mysten/sui/grpc';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';

import { chain as realChain, publicReferee, refusal } from '../lib/chain.js';
import { play, stats } from '../lib/players.js';
import { readProfiles, removeProfile, saveProfile } from '../lib/profiles.js';
import { claimRun, openRun, removeRun, tellRun, whoIsTheReferee } from '../lib/runs.js';
import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { execute } from '../lib/server.js';
import { verify as realVerify } from '../lib/verify.js';
import { smallPicture } from '../lib/yeti_picture.js';
import { listYetis, readPicture } from '../lib/yetis.js';
import { fakeChain } from './fake_chain.js';
import { fakeStore } from './fake_store.js';
import { FAKE_IDS, fakeSui } from './fake_sui.js';
import { seedRuns } from './seed_runs.js';
import { station } from './station.js';

const here = fileURLToPath(new URL('.', import.meta.url));
const [game, mode] = process.argv.slice(2);
if (!game) throw new Error('say which folder the exported game is in');
const PORT = Number(process.argv[4] ?? 3000); // Google sign-in only works on 3000
const PUBLIC = join(here, '..', 'public');
const site = mode === 'site' ? JSON.parse(await readFile(join(game, 'vercel.json'), 'utf8')) : null;
const roots = site ? [join(game, 'public')] : [game, PUBLIC];
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.wasm': 'application/wasm', '.png': 'image/png', '.webp': 'image/webp', '.woff': 'font/woff' };
const env = {
	KV_REST_API_URL: 'https://in-memory.test',
	KV_REST_API_TOKEN: 'kept-in-memory-only',
	LOFI_STATS_PASSWORD: 'local-test-numbers', // for this server only
	ENOKI_PRIVATE_KEY: 'none-on-this-computer',
};
const store = fakeStore();
// Sui: a stand-in with some runs in it, or the network on this computer.
let at = null;
const sui = fakeSui({ now: () => at ?? Date.now() });
const PLAYERS = ['a1', 'c3', 'd4', 'e5', 'f6', '9b', '7c'].map((byte, i) => (i ? `0x${byte.repeat(32)}` : `0x${'be'.repeat(32)}`));
sui.chain({ network: 'testnet', packageId: FAKE_IDS.package, hallId: FAKE_IDS.hall, hallVersion: FAKE_IDS.hallVersion, storeToken: env.KV_REST_API_TOKEN, enokiKey: env.ENOKI_PRIVATE_KEY });  // (so that it knows its referee)
seedRuns(sui, (time) => (at = time), PLAYERS);
if (process.env.EMPTY) sui.hall[process.env.EMPTY].length = 0; // EMPTY=canyon: nobody is on that leaderboard yet, as on its first evening
let onSui = { ids: { ...FAKE_IDS, index: '/pretend_index' }, chain: sui.chain, enoki: sui.enoki };
if (process.env.LOFI_CHAIN) {
	const { ids, station: key } = JSON.parse(readFileSync(process.env.LOFI_CHAIN, 'utf8'));
	const ours = station(new SuiGrpcClient({ network: ids.network, baseUrl: ids.node }), Ed25519Keypair.fromSecretKey(key));
	env.KV_REST_API_TOKEN = 'only-for-this-computer'; // (the referee's key is made from it: as in on_chain.mjs)
	onSui = { ids, chain: (config) => realChain(config, { pay: ours.pay }), enoki: ours.enoki };
}
const API = {
	'POST /api/play': play,
	'GET /api/stats': stats,
	'GET /api/profile': readProfiles,
	'POST /api/profile': saveProfile,
	'DELETE /api/profile': removeProfile,
	'GET /api/save': readSave,
	'PUT /api/save': writeSave,
	'POST /api/save': login,
	'DELETE /api/save': logout,
	'GET /api/run': whoIsTheReferee,
	'POST /api/run': openRun,
	'PUT /api/run': tellRun,
	'DELETE /api/run': removeRun,
	'POST /api/sponsor': claimRun,
	'POST /api/execute': execute,
	'GET /api/yetis': listYetis,
	'GET /api/yeti': readPicture,
};
// The stand-in wallet holds these, one of them still frozen. Their pictures are the real ones, from the team's website. (Without "pretend" Sui itself is asked.)
const chain = fakeChain();
chain.kiosk(`0x${'a1'.repeat(32)}`, [1418, 1541, 758, -4321]);
chain.kiosk(`0x${'a1'.repeat(32)}`, [4796, 77, 3333, 2024], 'own');
// LOFI_YETIS=1418,77,-4321: whoever asks holds these (the last one still frozen), so that the real page can be tried with them too (tools/save_probe.mjs yeti).
const gifts = process.env.LOFI_YETIS?.split(',').map(Number);
const given = new Set();
const mainnet = (url, options) => {
	const { who } = JSON.parse(options.body).variables;
	if (gifts && who && !given.has(who)) chain.kiosk(who, gifts);
	given.add(who);
	return chain.fetch(url, options);
};
const net = (url, options) => {
	if (url.startsWith(env.KV_REST_API_URL)) return store.fetch(url, options);
	return (gifts || mode === 'pretend') && url.includes('graphql.mainnet') ? mainnet(url, options) : fetch(url, options);
};
// The stand-in wallet can't sign, so its word is enough here.
const verify = mode === 'pretend' ? async (config, text, signature) => signature === 'cHJldGVuZA==' : realVerify;
const SCRIPTS = ['challenge.js', 'play_count.js', mode === 'pretend' ? 'pretend_page.js' : 'sui_bridge.bundle.js'];

/** What is not a file here: Sui's index for proof.html, two shortcuts for the stand-in wallet, and scripts that have to know where things are on this Sui. */
const EXTRA = {
	'/pretend_index': async (body) => ['application/json', JSON.stringify({ data: sui.index(JSON.parse(body)) })],
	'/pretend_hall': async () => ['application/json', JSON.stringify({ canyon: sui.hall.canyon, hunt: sui.hall.hunt })],
	'/pretend_claim': async (body) => {
		const { run, player } = JSON.parse(body);
		return ['application/json', JSON.stringify(sui.claim(run, player))];
	},
	'/ids.js': async () => ['text/javascript', `export const IDS = ${JSON.stringify(onSui.ids)};`],
	'/check_run.js': async () => ['text/javascript', await readFile(join(here, '..', 'lib', 'check_run.js'), 'utf8')],
	...(process.env.LOFI_CHAIN && {
		'/sui_bridge.bundle.js': async () => {
			const { build } = await import('esbuild');
			const ids = { name: 'ids', setup: (it) => it.onLoad({ filter: /lib[\\/]ids\.js$/ }, () => ({ contents: `export const IDS = ${JSON.stringify(onSui.ids)}; export const nodeOf = () => IDS.node;` })) };
			return ['text/javascript', (await build({ entryPoints: [join(here, '..', 'sui_bridge.js')], bundle: true, format: 'iife', target: 'es2022', write: false, plugins: [ids] })).outputFiles[0].text];
		},
	}),
};

const find = async (path) => {
	for (const root of [...roots, ...(mode === 'pretend' && path === '/pretend_page.js' ? [here] : [])]) {
		const file = normalize(join(root, path));
		if (!file.startsWith(normalize(root + sep))) continue;
		if ((await stat(file).catch(() => null))?.isFile()) return file;
	}
};

createServer(async (request, response) => {
	const { pathname } = new URL(request.url, 'http://localhost');
	const handler = API[`${request.method} ${pathname}`];
	const chunks = [];
	if (request.method !== 'GET') for await (const chunk of request) chunks.push(chunk);
	if (EXTRA[pathname]) {
		const [type, text] = await EXTRA[pathname](Buffer.concat(chunks).toString()).catch((error) => ['text/plain', String(error)]);
		return response.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store' }).end(text);
	}
	if (handler) {
		const headers = new Headers({ ...request.headers, 'x-real-ip': request.socket.remoteAddress });
		const answer = await handler({ url: request.url, headers, text: async () => Buffer.concat(chunks).toString() }, { env, fetch: net, verify, small: smallPicture, why: refusal, referee: publicReferee, ...onSui });
		response.writeHead(answer.status, Object.fromEntries(answer.headers)).end(Buffer.from(await answer.arrayBuffer()));
		return;
	}
	const file = await find(pathname === '/' ? '/index.html' : decodeURIComponent(pathname));
	if (!file) return response.writeHead(404).end();
	const headers = { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'no-store' };
	// The size matters: without it the game takes far longer to read its late_*.pck files.
	for (const { key, value } of site?.headers[0].headers ?? []) headers[key] = onSui.ids.node ? value.replace("connect-src 'self'", `connect-src 'self' ${onSui.ids.node}`) : value;
	if (file.endsWith('.br')) Object.assign(headers, { 'Content-Encoding': 'br', 'Content-Type': 'application/wasm' }); // (the engine, squeezed beforehand: vercel.json says the same)
	if (site || !file.endsWith('index.html')) headers['Content-Length'] = (await stat(file)).size;
	response.writeHead(200, headers);
	if (!site && file.endsWith('index.html')) {
		const page = await readFile(file, 'utf8');
		response.end(page.replace('</head>', `<meta name="lofi-server" content="yes">\n${SCRIPTS.map((s) => `<script src="${s}"></script>`).join('\n')}\n</head>`));
	} else createReadStream(file).pipe(response);
}).listen(PORT, '127.0.0.1', () => console.log(`http://localhost:${PORT}`, mode ?? ''));
