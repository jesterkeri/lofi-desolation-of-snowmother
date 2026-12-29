// Writes tools/web/index.shaders.json: every shader program the game makes on its way to the main menu, for the page's loader, which makes them ahead
// of time while the files still come in (shadersAhead in tools/web/index.loader.js).
//   node tools/shaders_json.mjs http://localhost:4341/ the address of an exported build, on this computer
// It opens the game in a hidden Chrome of its own, listens to what the engine asks the graphics card for, and closes it again. To be done again when a
// shader in scripts/fx/ or the engine has changed; until then the changed ones are simply made by the engine as before.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [url = 'http://localhost:4341/', out = fileURLToPath(new URL('./web/index.shaders.json', import.meta.url))] = process.argv.slice(2);
const home = mkdtempSync(join(tmpdir(), 'lofi-shaders-'));
const chrome = spawn(process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${home}`, '--no-first-run', '--no-default-browser-check', '--mute-audio', '--enable-gpu', '--ignore-gpu-blocklist', '--window-size=1600,900', 'about:blank']);
const end = (code) => {
	chrome.once('exit', () => {
		try {
			rmSync(home, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 });
		} catch {
			// (the system clears it away some day)
		}
		process.exit(code);
	});
	chrome.kill();
};
setTimeout(() => {
	console.error('the menu did not come');
	end(1);
}, 150000);
const address = await new Promise((ok) => {
	let text = '';
	chrome.stderr.on('data', (d) => {
		text += d;
		const hit = text.match(/DevTools listening on (ws:\S+)/);
		if (hit) ok(hit[1]);
	});
});
const ws = new WebSocket(address);
await new Promise((ok) => (ws.onopen = ok));
const open = new Map();
let next = 1;
let session;
ws.onmessage = (m) => {
	const d = JSON.parse(m.data);
	open.get(d.id)?.(d);
	open.delete(d.id);
};
const send = (method, params = {}) => new Promise((ok, no) => {
	open.set(next, (d) => (d.error ? no(new Error(`${method}: ${d.error.message}`)) : ok(d.result)));
	ws.send(JSON.stringify({ id: next++, method, params, ...(session ? { sessionId: session } : {}) }));
});
const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
session = (await send('Target.attachToTarget', { targetId, flatten: true })).sessionId;
await send('Page.enable');
await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
	const P = WebGL2RenderingContext.prototype, text = new WeakMap(), kind = new WeakMap(), parts = new WeakMap();
	window.__made = [];
	window.__extensions = []; // in the engine's own drawing context: they count for whether it is the same program (it asks for one only after its first shader)
	const hear = (name, what) => { const real = P[name]; P[name] = function (...a) { const r = real.apply(this, a); what(a, r); return r; }; };
	const asked = new WeakMap();
	const real = P.getExtension;
	P.getExtension = function (name) { asked.set(this, [...(asked.get(this) || []), name]); return real.call(this, name); };
	const make = P.createShader;
	P.createShader = function (k) { window.__extensions = [...new Set(asked.get(this) || [])]; const s = make.call(this, k); kind.set(s, k); return s; };
	hear('shaderSource', (a) => text.set(a[0], a[1]));
	hear('attachShader', (a) => { const both = parts.get(a[0]) || {}; both[kind.get(a[1]) === 0x8b31 ? 'v' : 'f'] = text.get(a[1]); parts.set(a[0], both); });
	hear('linkProgram', (a) => window.__made.push(parts.get(a[0])));
})()` });
await send('Page.navigate', { url });
const js = async (code) => (await send('Runtime.evaluate', { expression: code, returnByValue: true })).result.value;
while (!(await js("/ready|gone/.test(document.getElementById('load')?.className || '')"))) await new Promise((ok) => setTimeout(ok, 300));
const made = await js('window.__made');
const extensions = await js('window.__extensions');

// Most of the lines are the same in all of them: each text becomes a few pieces of one long list of lines.
const lines = [];
const where = new Map(); // line -> all its places in the list
const pieces = (text) => {
	const l = text.split('\n');
	const found = [];
	for (let i = 0; i < l.length; ) {
		let best = [0, 0];
		for (const at of where.get(l[i]) || []) {
			let n = 0;
			while (i + n < l.length && lines[at + n] === l[i + n]) n += 1;
			if (n > best[1]) best = [at, n];
		}
		if (!best[1]) {
			best = [lines.length, 1];
			where.set(l[i], [...(where.get(l[i]) || []), lines.length]);
			lines.push(l[i]);
		}
		const last = found[found.length - 1];
		if (last && last[0] + last[1] === best[0]) last[1] += best[1];
		else found.push(best);
		i += best[1];
	}
	return found;
};
const known = new Map();
const texts = [];
const number = (text) => {
	if (!known.has(text)) {
		known.set(text, texts.length);
		texts.push(pieces(text));
	}
	return known.get(text);
};
const seen = new Set();
const programs = made.map(({ v, f }) => [number(v), number(f)]).filter((p) => !seen.has(String(p)) && seen.add(String(p)));
for (const [text, i] of known) if (texts[i].map(([at, n]) => lines.slice(at, at + n).join('\n')).join('\n') !== text) throw new Error('a text does not come out the same');
const json = JSON.stringify({ extensions, lines, texts, programs });
writeFileSync(out, json);
console.log(`${programs.length} programs of ${texts.length} texts, ${extensions.length} extensions, ${(json.length / 1000).toFixed(0)} KB -> ${out}`);
end(0);
