// The site on this computer: an exported game, public/ and the /api functions, at http://localhost:3000.
//     node tests/local_server.js <folder with the exported game> [pretend]
//     node tests/local_server.js <folder made by make_site.js> site as Vercel will serve it, with its headers
// The counters are kept in memory (fake_store.js) and are gone when it stops. "pretend" puts a stand-in wallet on the
// page. Without it the page gets public/sui_bridge.bundle.js if that has been built. /api/sponsor and /api/execute need
// real keys and are not served here.
import { createReadStream } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

import { beginHunt, endHunt, readHunts, removeHunt } from '../lib/hunts.js';
import { play, stats } from '../lib/players.js';
import { readProfiles, removeProfile, saveProfile } from '../lib/profiles.js';
import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { verify as realVerify } from '../lib/verify.js';
import { smallPicture } from '../lib/yeti_picture.js';
import { listYetis, readPicture } from '../lib/yetis.js';
import { fakeChain } from './fake_chain.js';
import { fakeStore } from './fake_store.js';

const here = fileURLToPath(new URL('.', import.meta.url));
const [game, mode] = process.argv.slice(2);
if (!game) throw new Error('say which folder the exported game is in');
const PORT = Number(process.argv[4] ?? 3000); // Google sign-in only works on 3000
const PUBLIC = join(here, '..', 'public');
const site = mode === 'site' ? JSON.parse(await readFile(join(game, 'vercel.json'), 'utf8')) : null;
const roots = site ? [join(game, 'public')] : [game, PUBLIC];
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.wasm': 'application/wasm', '.png': 'image/png' };
const env = {
	KV_REST_API_URL: 'https://in-memory.test',
	KV_REST_API_TOKEN: 'kept-in-memory-only',
	LOFI_STATS_PASSWORD: 'local-test-numbers', // for this server only
	// Profiles want the whole setup to be there. Only the network is really used here.
	SUI_NETWORK: 'testnet',
	LOFI_PACKAGE_ID: `0x${'1'.repeat(64)}`,
	LOFI_BOARD_ID: `0x${'2'.repeat(64)}`,
	LOFI_BOARD_INITIAL_VERSION: '1',
	ENOKI_PRIVATE_KEY: 'none-on-this-computer',
};
const store = fakeStore();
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
	'GET /api/save/hunt': readHunts,
	'POST /api/save/hunt': beginHunt,
	'PUT /api/save/hunt': endHunt,
	'DELETE /api/save/hunt': removeHunt,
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
	if (handler) {
		const chunks = [];
		for await (const chunk of request) chunks.push(chunk);
		const headers = new Headers({ ...request.headers, 'x-real-ip': request.socket.remoteAddress });
		const answer = await handler({ url: request.url, headers, text: async () => Buffer.concat(chunks).toString() }, { env, fetch: net, verify, small: smallPicture });
		response.writeHead(answer.status, Object.fromEntries(answer.headers)).end(Buffer.from(await answer.arrayBuffer()));
		return;
	}
	const file = await find(pathname === '/' ? '/index.html' : decodeURIComponent(pathname));
	if (!file) return response.writeHead(404).end();
	const headers = { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'no-store' };
	// The size matters: without it the game takes far longer to read its late_*.pck files.
	for (const { key, value } of site?.headers[0].headers ?? []) headers[key] = value;
	if (site || !file.endsWith('index.html')) headers['Content-Length'] = (await stat(file)).size;
	response.writeHead(200, headers);
	if (!site && file.endsWith('index.html')) {
		const page = await readFile(file, 'utf8');
		response.end(page.replace('</head>', `<meta name="lofi-server" content="yes">\n${SCRIPTS.map((s) => `<script src="${s}"></script>`).join('\n')}\n</head>`));
	} else createReadStream(file).pipe(response);
}).listen(PORT, '127.0.0.1', () => console.log(`http://localhost:${PORT}`, mode ?? ''));
