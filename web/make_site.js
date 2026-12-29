// Puts the whole site together in one folder, ready for `vercel deploy`: the exported game, our page scripts and the
// server functions. It deploys nothing.
//     node make_site.js <folder with the exported game> <folder to make>
// The folder to make is emptied first, so it must be a new one or one this script made.
import { createHash } from 'node:crypto';
import { cp, mkdir, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = fileURLToPath(new URL('.', import.meta.url));
const [game, out] = process.argv.slice(2).map((p) => resolve(p));
if (!game || !out) throw new Error('usage: node make_site.js <exported game> <folder to make>');
const MARK = '.made_by_make_site';
const exists = (path) => stat(path).then(() => true, () => false);

if (await exists(out)) {
	if (!(await exists(join(out, MARK)))) throw new Error(`${out} was not made by this script, so it is left alone`);
	await rm(out, { recursive: true });
}
const site = join(out, 'public');
await mkdir(site, { recursive: true });
await writeFile(join(out, MARK), '');

// The game: only what the page loads.
for (const file of await readdir(game)) {
	if (/^(index\..+|index_s\.pck|late_\w+\.pck)$/.test(file)) await cp(join(game, file), join(site, file));
}
// Our own page files, by name, so nothing else can slip in (the stand-in wallet above all).
const PAGE = ['auth.html', 'privacy.html', 'play_count.js', 'challenge.js', 'share.jpg', 'numbers.html', 'numbers.css', 'numbers.js', 'sui_bridge.bundle.js'];
const PROOF = ['proof.html', 'proof.css', 'proof.js', 'foes.webp', 'faces.webp', 'canyon.webp', 'crimson-medium.woff', 'crimson-semibold.woff'];
for (const file of [...PAGE, ...PROOF]) await cp(join(here, 'public', file), join(site, file));
for (const file of ['ids.js', 'check_run.js']) await cp(join(here, 'lib', file), join(site, file)); // (the proof page works with the very same two as the server)
// The functions. Vercel installs the packages itself, from the lock file.
await cp(join(here, 'api'), join(out, 'api'), { recursive: true });
await cp(join(here, 'lib'), join(out, 'lib'), { recursive: true });
await cp(join(here, 'package-lock.json'), join(out, 'package-lock.json'));
const { scripts, ...pack } = JSON.parse(await readFile(join(here, 'package.json'), 'utf8'));
await writeFile(join(out, 'package.json'), JSON.stringify(pack, null, '\t') + '\n'); // no scripts: nothing to build there

// Our two scripts go in before the game's own.
const page = join(site, 'index.html');
let html = await readFile(page, 'utf8');
if (html.split('</head>').length !== 2) throw new Error('index.html is not as expected');
// What X, WhatsApp and the others show for a link to the game.
const SITE = 'https://lofi-snowmother.vercel.app';
const CARD = {
	'og:type': 'website',
	'og:url': `${SITE}/`,
	'og:title': 'Lofi: Desolation of Snowmother',
	'og:description': 'Hold out against waves of wolves as Lofi the Yeti, right in your browser. Can you beat the score?',
	'og:image': `${SITE}/share.jpg`,
	'og:image:width': '1200',
	'og:image:height': '630',
	'twitter:card': 'summary_large_image',
};
const card = Object.entries(CARD).map(([name, value]) => `\t\t<meta ${name.startsWith('og:') ? 'property' : 'name'}="${name}" content="${value}">`).join('\n');
html = html.replace('</head>', `${card.trimStart()}\n\t</head>`);
// What a search engine shows for it, and which address is the real one.
const ABOUT = 'A free action game in your browser. You are Lofi the Yeti: the ice age is ending, your best friend Ullr wants to freeze the world again, and you have to stop him.';
html = html.replace('</head>', `\t<meta name="description" content="${ABOUT}">\n\t\t<link rel="canonical" href="${SITE}/">\n\t</head>`);
// The page's saved games have a server here (tools/web/index.save.js); the plain export has none.
html = html.replace('</head>', '\t<meta name="lofi-server" content="yes">\n\t</head>');
// (defer: the first picture doesn't wait for them, and the game asks for them only when it runs)
html = html.replace('</head>', '\t<script defer src="challenge.js"></script>\n\t\t<script defer src="play_count.js"></script>\n\t\t<script defer src="sui_bridge.bundle.js"></script>\n\t</head>');
await writeFile(page, html);

// The security policy. Scripts only from our own site; the one written into Godot's page is
// allowed by its fingerprint, so this is worked out anew for every export. 'unsafe-eval' is there because the game asks
// the page things through JavaScriptBridge.eval, always with text of our own.
const inline = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => `'sha256-${createHash('sha256').update(m[1]).digest('base64')}'`);
const bridge = await readFile(join(here, 'sui_bridge.js'), 'utf8');
const { IDS } = await import('./lib/ids.js');
if (!IDS.package || !IDS.hall) console.warn('!! lib/ids.js has no package or hall yet: there will be no leaderboards on this site');
// The bundle must have been made from the same IDs (npm run build).
if (!(await readFile(join(here, 'public', 'sui_bridge.bundle.js'), 'utf8')).includes(IDS.hall)) throw new Error('sui_bridge.bundle.js is older than lib/ids.js: npm run build');
const network = IDS.network;
const POLICY = [
	"default-src 'self'",
	`script-src 'self' 'unsafe-eval' ${inline.join(' ')}`,
	"style-src 'self' 'unsafe-inline'",
	"img-src 'self' data: blob:",
	"media-src 'self' blob:",
	"worker-src 'self' blob:",
	`connect-src 'self' blob: data: https://fullnode.${network}.sui.io https://graphql.${network}.sui.io https://api.enoki.mystenlabs.com`,
	"object-src 'none'",
	"base-uri 'none'",
	"form-action 'self'",
	"frame-ancestors 'self'",
].join('; ');
const header = (key, value) => ({ key, value });
await writeFile(
	join(out, 'vercel.json'),
	JSON.stringify(
		{
			$schema: 'https://openapi.vercel.sh/vercel.json',
			framework: null,
			installCommand: 'npm ci --ignore-scripts',
			buildCommand: '',
			// (A yeti's big picture can take half a minute to come, the first time. And Sui may take its time when it is busy.)
			functions: { 'api/yeti.js': { maxDuration: 60 }, 'api/run.js': { maxDuration: 60 }, 'api/sponsor.js': { maxDuration: 60 }, 'api/execute.js': { maxDuration: 60 } },
			outputDirectory: 'public',
			redirects: [{ source: '/judge', destination: '/?judge', permanent: false }], // the judges' link, for whoever types it
			headers: [
				{
					source: '/(.*)',
					headers: [
						header('Content-Security-Policy', POLICY),
						header('X-Content-Type-Options', 'nosniff'),
						header('Referrer-Policy', 'no-referrer'),
					],
				},
				{ source: '/(.*)\\.(pck|wasm|js|css|json|html)', headers: [header('Cache-Control', 'public, max-age=0, must-revalidate')] },
				// The engine squeezed beforehand, harder than the server does it (tools/squeeze_wasm.mjs): the browser has to be told.
				{ source: '/index.wasm.br', headers: [header('Content-Encoding', 'br'), header('Content-Type', 'application/wasm'), header('Cache-Control', 'public, max-age=0, must-revalidate')] },
				// Search engines may list the game (since 24 Dec 2026), but not what is only for us or only a step on the way.
				...['/numbers.html', '/auth.html', '/api/(.*)'].map((source) => ({ source, headers: [header('X-Robots-Tag', 'noindex, nofollow')] })),
				{ source: '/index.files.json', headers: [header('Cache-Control', 'no-store')] }, // says which game files changed
			],
		},
		null,
		'\t',
	) + '\n',
);
await writeFile(join(out, '.vercelignore'), ['.env*', '.vercel', '.gitignore', MARK, ''].join('\n'));

// Nothing secret and nothing pretend may be in it.
for (const file of await readdir(out, { recursive: true })) {
	if (/\.env|client_secret|pretend|slush|signin|node_modules/i.test(file)) throw new Error(`${file} must not be in the site`);
	if (/\.(js|json|html)$/.test(file) && /enoki_private_|suiprivkey1/.test(await readFile(join(out, file), 'utf8'))) throw new Error(`a private key is in ${file}`);
}
const missing = [/googleClientId: ''/.test(bridge) && 'Google client ID (no Google sign-in yet)'].filter(Boolean);
console.log(`made ${out}`, missing.length ? `\nstill missing: ${missing.join(', ')}` : '');
