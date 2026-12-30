// Plays the exported game in its own, invisible Chrome and says how it went, so nobody's browser is touched.
//   node tools/web_probe.mjs <what> [--phone] [--slow=4] [--no=late_title] [--url=http://localhost:4341/] [--out=build/clips]
// what: loading what a first visit looks like while the files come in (a picture)
//        menu the living main menu: how long each frame takes
//        pause New Game, Esc, Save, Main menu, Continue; full screen; coming back from another tab
//        talk the hunter in his camp, from the first line to the last: by touch with --phone
//        village what the village asks of him at the beginning of a game, every line of it with a picture: by touch with --phone, by controller
//                alone with --pad. --talks=chief,child: only these (their names in data/dialogue/village.json)
//        hunt Survival, The hunt: he runs and strikes for --for=40 seconds, then the map
//        board the leaderboard from the main menu, both tabs, as a guest (also on the live site: it only reads)
//        ranking a guest falls in the hunt, signs in for it (with the stand-in wallet) and finds the hunt on the leaderboard; then the canyon's tab. By controller with --pad, by touch with --phone.
//                --yeti: with the wallet that holds Mystic Yetis, and takes one as the picture (by keys or --pad)
//                Needs: node web/tests/local_server.js build/web_try pretend 3112, and --url=http://localhost:3112/
//        stick by controller alone, with the stick and not the d-pad: is one push one step, in the main menu, in the list of the profile and in its pictures? Needs the same
//                server as ranking. --menu: only the main menu, which needs no sign-in (also on the live site)
//        tap phones: does the first tap ("Tap to start") also press something in the menu behind it? --slow=8: on a phone that is busy just then,
//                --stuck=900: on one that stands still for so many ms while the finger is lifted
//        thumbs phones: the left thumb runs, the right one strikes meanwhile (Chrome's test touches only bring the first of the three taps, --safari all of them), rolls, flashes and drinks; then the pause button and the small map, each with a picture and what was heard
//        yeti signs in from the main menu with the stand-in wallet, which holds Mystic Yetis, takes one as the picture, and looks at both leaderboards.
//                By keys, by controller alone with --pad, by touch with --phone; --google: signs in with Google, which holds none. Needs the same server as ranking
//        turn a phone that is held upright, as after a tap on a link in another app: is he told to turn it, on the loading screen and in the menu, and is that gone once he has?
//        wallet phones have no wallet in their browser: does the sign-in list lead into the wallet's app, with a real link? And does the leaderboard have its corner to itself?
//                Needs the same server as ranking, and --url=http://localhost:3112/?nowallet
//        window does Google's sign-in window open, under the browser's own rule about windows? By touch with --iphone, by keys, with --mouse, by controller with --pad (then with a
//                click, as the page asks for). Most of use with --safari, whose rule is the strictest. It only opens it, nobody signs in. Needs the page as it goes online:
//                node web/tests/local_server.js build/site_sui site 4346, and --url=http://localhost:4346/
//        wave how long after choosing Survival the first wave comes (with ?beat=5000 in the address: a challenge from a friend; ?wave=6: it begins with the sixth)
//        again Survival, Start again, a strike; back to the main menu, New Game, a strike: is he drawn the second time too?
//        full main menu, Settings, Full screen on and off
//        pad from the first screen on with a (pretend) controller only: the menus, and is there music and sound? --strict: in a browser
//                that does not count a controller's button as a press
//        pane the same in the browser pane of the Claude app, which stays silent until a click or a key: does the first screen ask for one?
//        spar by controller alone: up to the hunter in the training yard, his few words, and a bout with him
//        ice by controller alone: over the frozen lake and back, "Break the ice", one press
//        boss by controller alone: in through the cleft at the end of the trail, the scene with the hunters, and half a minute of the fight
//                (--url=...?weak=1: one blow is enough, and it goes on to the last page and the menu)
//        judge the judges' link: the loading screen with what there is to see, the page, and its stops one after another, each with pictures and how long it took to begin:
//                --stops=mammoth,canyon,hunt,map,story,board (all of them if left out). By keys, by controller alone with --pad, by touch with --phone
//        door the normal link shows judges the way to theirs: "For judges" in the main menu (by keys, by controller alone with --pad, by touch with --phone), and then the plate on
//                the loading screen, once while it loads and once when it waits for a press. Does the judges' page open each time?
//        run a whole run in the canyon from the judges' link, as a guest (--hunt: in the hunt): he strikes for --for=60 seconds, then stands still until he falls. Does "See the
//                proof on Sui" open the proof of that very run, and what does it say? By keys, by controller alone with --pad, by touch with --phone. Also on the live site, where
//                every run is written down on Sui like anybody's: --most=400 --url=https://lofi-snowmother.vercel.app/ (on localhost the server of ranking, with ... site)
//                --film=300: a picture every so many milliseconds while he plays, named by the time, to cut a film from
//        roll a dodge roll on the snowfield, and a flash step from the same spot
//        fight starts on the road before the wolves and measures frames while they come
//        tornado he lets the tornado loose on the wolves in the forest: how long does a frame take while it spins? Four pictures of it
//        boot where the time goes until the menu is there ("args":["--verbose"] in the page tells more). --shaders: what each one costs
//        land runs from the hunter's camp out into the open land and lists every frame that took long: does new land hold the game up?
//        music which song plays in the menu, the village, on the road, with the wolves and in survival, how loud, and how it goes over
//        sound which effects sound in the menu, the village, on the snow and with the wolves, and how loud the wind, fires and brook are
//        story the opening on New Game: is the voice there when the words are, does the music play, does Skip work
//        look pictures of places at hours and in weathers: --spots=1500,1700,23 or 1500,1700,12,rain (several with)
//        watch a place for some seconds, a picture every half second: --at=5080,1560 --shots=16 (--every=400 ms)
//        still pictures of whatever the address shows (--url=http://localhost:4341/?wave=30&level=26): --after=6000 --every=1500 --shots=8
//        first what somebody sees who starts a new game for the first time
//        memory what the page holds in memory, piece by piece, from the loading screen to the forest and the wolves (an iPhone closes a page at
//                about 1.5 GB, older ones earlier): node tools/web_probe.mjs memory --iphone (--hunt: in the hunt instead of the story)
//        fill phones: the "Full screen" button on the first screen, in the menus and not while he plays; with --iphone the browser can't do it, and it says how
//        swipe an iPhone whose browser puts its bars away when the page is scrolled (played by this probe: Chrome has no such bars): the offer in the first menu, a finger's swipe,
//                the bars back again and "Full screen" once more, "Not now", and a finger on the game never scrolls the page (always as --iphone)
//        twice a second visit: does anything come over the network again? Then as if the phone had just closed the page: does it come back lighter?
//        soak a robot plays survival for --minutes=5 in the build made by tools/web_soak.ps1, with a (pretend) controller plugged in;
//                says every half minute how the page is, and what it was doing when it stopped. --hide: he leaves for another window now and then
// --phone: an Android phone lying on its side, with touch. --iphone: an iPhone. --ipad: an iPad, which calls itself a Mac. --slow=4: a processor four times slower.
// --bars: an iPhone with Safari's bars there, as nearly everybody has it (734 by 343 instead of the whole 844 by 390).
// --size=1920x972: a window of that size.
// --small: a window of 800 by 450, which Safari's engine draws twice as fast here.
// --safari: the same in Safari's engine instead of Chrome's (tools/safari.mjs), alone as on a Mac, or with --iphone or --ipad. Every browser on an iPhone has that engine.
// The profile is thrown away afterwards, and what earlier runs left behind when the next one starts. It stops itself after --most seconds: don't cut it off from outside, or its browser stays open.
// Three at a time are plenty for one machine. Needs the localhost server (.claude/launch.json, lofi-game-web).
import { spawn } from 'node:child_process';
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const args = process.argv.slice(2);
const what = args.find((a) => !a.startsWith('--')) || 'menu';
const opt = (name, or) => (args.find((a) => a.startsWith(`--${name}=`)) || `=${or}`).split('=').slice(1).join('=');
const IPAD = args.includes('--ipad');
const IPHONE = args.includes('--iphone') || what === 'swipe';
const PHONE = IPAD || IPHONE || args.includes('--phone');
const SAFARI = args.includes('--safari') && (await import('./safari.mjs'));
const BYPAD = args.includes('--pad');
const SLOW = Number(opt('slow', 1));
const STUCK = Number(opt('stuck', 0));
const URL_ = opt('url', 'http://localhost:4341/');
// Survival opens only after the story. These begin there, so their browser is let in the way a judge is (--shut: not).
const LET_IN = ['wave', 'again', 'hunt', 'ranking', 'music', 'fight', 'soak'].includes(what) && !args.includes('--shut');
const OUT = opt('out', 'build/clips'); // (another folder for runs side by side)
const TAG = `web_${what}${PHONE ? '_phone' : ''}`;
const BARS = !IPAD && PHONE && (SAFARI || args.includes('--bars'));
const SMALL = args.includes('--small');
const [SW, SH] = opt('size', '0x0').split('x').map(Number);
const W = SW || (IPAD ? 1180 : BARS ? 734 : PHONE ? 844 : SMALL ? 800 : 1600);
const H = SH || (IPAD ? 820 : BARS ? 343 : PHONE ? 390 : SMALL ? 450 : 900);
const wait = (ms) => new Promise((ok) => setTimeout(ok, SAFARI && ms >= 100 && ms < 4000 ? ms * 2 : ms)); // (Safari's engine draws about eleven pictures a second here: give it time)
const VILLAGE = JSON.parse(readFileSync(new URL('../data/dialogue/village.json', import.meta.url), 'utf8'));

mkdirSync(OUT, { recursive: true });
sweep();
const home = SAFARI ? '' : mkdtempSync(join(tmpdir(), 'lofi-probe-'));
let safari;
const chrome = SAFARI ? null : spawn(CHROME, [
	'--headless=new', '--remote-debugging-port=0', `--user-data-dir=${home}`, '--no-first-run', '--no-default-browser-check',
	'--mute-audio', '--enable-gpu', '--ignore-gpu-blocklist', '--use-angle=d3d11', `--window-size=${W},${H}`, 'about:blank',
]);

// Cut off from outside (Ctrl+C, a time limit): take the browser along.
for (const sign of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(sign, () => goAway(3));

// Profiles of earlier runs that could not be thrown away (cut off, or the browser still held a file): 300 MB each, 19 GB in one day.
// A running Chrome holds its "lockfile" open, so it can't be removed: that profile is in use. Young ones may only just be starting.
function sweep() {
	let gone = 0;
	for (const d of readdirSync(tmpdir(), { withFileTypes: true })) {
		if (!d.isDirectory() || !/^lofi-probe-\w{6}$/.test(d.name)) continue;
		const old = join(tmpdir(), d.name);
		try {
			if (Date.now() - statSync(old).birthtimeMs < 10 * 60 * 1000) continue;
			rmSync(join(old, 'lockfile'), { force: true });
			rmSync(old, { recursive: true, force: true, maxRetries: 4, retryDelay: 100 });
			gone++;
		} catch {} // in use: a later run gets it
	}
	if (gone) console.log(`(cleared ${gone} old browser profile${gone > 1 ? 's' : ''})`);
}

function goAway(code) {
	if (SAFARI) {
		setTimeout(() => process.exit(code), 8000);
		return void Promise.resolve(safari?.close()).finally(() => process.exit(code));
	}
	chrome.once('exit', () => {
		try {
			rmSync(home, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 });
		} catch {}
		process.exit(code);
	});
	chrome.kill();
	setTimeout(() => process.exit(code), 20000); // (after a heavy run Chrome can take longer than 5 s to close, and its profile stayed behind)
}
process.on('uncaughtException', (err) => {
	console.log('STOPPED:', err.message);
	goAway(1);
});
setTimeout(() => {
	console.log('TOO LONG, stopped');
	goAway(2);
}, Number(opt('most', 100)) * 1000);

const problems = [];
const born = Date.now(), first = new Map(); // when each of them came for the first time
problems.push = (text) => { if (!first.has(text)) first.set(text, (Date.now() - born) / 1000); return Array.prototype.push.call(problems, text); };
const said = []; // everything the game wrote, and when (the 'land' probe: with "args":["--verbose"] in the page it names each file as it loads)
let step = 'loading'; // the last picture taken: where in the run a message came
let ws, session, targetId; // Chrome's
async function toChrome() {
	const address = await new Promise((ok) => {
		let said = '';
		chrome.stderr.on('data', (d) => {
			said += d;
			const hit = said.match(/DevTools listening on (ws:\S+)/);
			if (hit) ok(hit[1]);
		});
	});
	ws = new WebSocket(address);
	await new Promise((ok) => (ws.onopen = ok));
	let next = 1;
	const open = new Map();
	ws.onmessage = (m) => {
		const d = JSON.parse(m.data);
		if (d.id && open.has(d.id)) {
			open.get(d.id)(d);
			open.delete(d.id);
		}
		if (d.method === 'Runtime.consoleAPICalled') said.push([d.params.timestamp, d.params.args.map((a) => a.value ?? '').join(' ')]);
		if (d.method === 'Runtime.consoleAPICalled' && ['error', 'warning', 'assert'].includes(d.params.type)) {
			problems.push(`[after ${step}] ${d.params.args.map((a) => a.value ?? a.description ?? '').join(' ').slice(0, 700)}`);
		}
		if (d.method === 'Runtime.exceptionThrown') problems.push(`EXCEPTION ${d.params.exceptionDetails.exception?.description?.slice(0, 6000) || d.params.exceptionDetails.text}`);
		if (d.method === 'Log.entryAdded' && ['error', 'warning'].includes(d.params.entry.level)) problems.push(`[after ${step}] ${d.params.entry.text.slice(0, 300)}`); // (what the graphics complain about only comes this way)
	};
	const send = (method, params = {}) =>
		new Promise((ok, no) => {
			const id = next++;
			open.set(id, (d) => (d.error ? no(new Error(`${method}: ${d.error.message}`)) : ok(d.result)));
			ws.send(JSON.stringify({ id, method, params, ...(session ? { sessionId: session } : {}) }));
		});
	({ targetId } = await send('Target.createTarget', { url: 'about:blank', newWindow: true, width: W, height: H }));
	session = (await send('Target.attachToTarget', { targetId, flatten: true })).sessionId;
	await send('Log.enable');
	return send;
}
async function toSafari() {
	safari = await SAFARI.drive({
		kind: IPAD ? 'ipad' : PHONE ? 'iphone' : 'mac', width: W, height: H,
		problem: (text) => problems.push(`[after ${step}] ${text}`),
		said: (text) => said.push([Date.now(), text]),
	});
	return safari.send;
}
const send = await (SAFARI ? toSafari() : toChrome());
const js = async (code, touched = true) => { // touched: the browser takes it for the player's own press, as it does for a click
	const r = await send('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true, userGesture: touched });
	if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
	return r.result.value;
};
await send('Page.enable');
await send('Runtime.enable');
if (!PHONE) await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false });
if (PHONE) {
	await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: IPHONE ? 3 : 2.6, mobile: true, screenOrientation: { type: 'landscapePrimary', angle: 90 } });
	await send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
	if (IPAD) await send('Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Safari/605.1.15', platform: 'MacIntel' });
	else if (IPHONE) await send('Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Mobile/15E148 Safari/604.1', platform: 'iPhone' });
	else await send('Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (Linux; Android 15; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36', platform: 'Android' });
}
// --no=late_title: that file never arrives (what does it cost?)
// On the live site a test is not a player: the counter (web/public/play_count.js) is never told, and no saved game of ours fills the store.
const away = !/localhost|127\.0\.0\.1/.test(URL_);
if (opt('no', '') || away) {
	await send('Network.enable');
	await send('Network.setBlockedURLs', { urls: [...(opt('no', '') ? [`*${opt('no', '')}*`] : []), ...(away ? ['*/api/play*', ...(what === 'board' ? [] : ['*/api/save*'])] : [])] });
}
if (what === 'cost') {
	await send('Page.addScriptToEvaluateOnNewDocument', { source: `
		(() => { const P = WebGL2RenderingContext.prototype; window.__ask = {}; const names = {};
			for (const k in P) { try { const v = P[k]; if (typeof v === 'number' && !(v in names)) names[v] = k; } catch {} }
			for (const f of ['getParameter', 'getSyncParameter', 'getError', 'clientWaitSync', 'getBufferSubData', 'readPixels', 'finish', 'getQueryParameter', 'checkFramebufferStatus', 'getInternalformatParameter']) {
				const real = P[f]; if (!real) continue;
				P[f] = function (...a) { const t = performance.now(); const r = real.apply(this, a); const d = performance.now() - t;
					const k = f + ' ' + (f === 'getParameter' ? names[a[0]] || a[0] : ''); const o = __ask[k] ||= { n: 0, ms: 0, stack: '' }; o.n++; o.ms += d; if (!o.stack || (o.n === 50)) o.stack = new Error().stack.split('\\n').slice(2, 9).map((s) => s.trim().replace(/https?:[^ )]*\\//g, '')).join(' < '); return r; }; } })();` });
}
if (['fill', 'swipe'].includes(what) && IPHONE) await send('Page.addScriptToEvaluateOnNewDocument', { source: `for (const k of ['requestFullscreen', 'webkitRequestFullscreen', 'webkitRequestFullScreen']) delete Element.prototype[k]; for (const k of ['fullscreenEnabled', 'webkitFullscreenEnabled']) Object.defineProperty(Document.prototype, k, { get: () => false, configurable: true });` });
if (what === 'memory') {
	await send('Page.addScriptToEvaluateOnNewDocument', { source: `
		(() => {
			const P = WebGL2RenderingContext.prototype, tex = new Map(), rb = new Map(), buf = new Map(), M = window.__m = { files: 0, audio: [], wasm: null, peak: 0, biggest: [] };
			const BPP = { 0x8058: 4, 0x8C43: 4, 0x8229: 1, 0x822B: 2, 0x881A: 8, 0x8814: 16, 0x822F: 4, 0x822D: 2, 0x8C3A: 4, 0x8D62: 2, 0x8056: 2, 0x8057: 2, 0x8051: 3, 0x81A6: 4, 0x81A5: 2, 0x88F0: 4, 0x8CAC: 4, 0x1908: 4, 0x1907: 3, 0x1909: 1, 0x190A: 2, 0x8D48: 1, 0x8230: 8, 0x8227: 2 };
			const now = {}; const at = (gl) => now[gl.getParameter(gl.ACTIVE_TEXTURE)] ||= {};
			const sum = (m) => { let n = 0; for (const v of m.values()) for (const k in v) n += v[k].b; return n; };
			let bound = new WeakMap(); const bind = P.bindTexture; P.bindTexture = function (t, x) { let u = bound.get(this) || {}; u[t] = x; bound.set(this, u); return bind.call(this, t, x); };
			const cur = (gl, t) => (bound.get(gl) || {})[t >= 0x8515 && t <= 0x851A ? 0x8513 : t];
			const put = (gl, t, level, b, w, h, f) => { const x = cur(gl, t); if (!x) return; const o = tex.get(x) || {}; o[t + '/' + level] = { b, w, h, f }; tex.set(x, o); };
			const wrap = (n, f) => { const real = P[n]; if (real) P[n] = function (...a) { try { f(this, a); } catch (e) { M.err = String(e); } return real.apply(this, a); }; };
			wrap('texImage2D', (g, a) => { const [t, l, f] = a; const w = a.length > 6 ? a[3] : a[5]?.width, h = a.length > 6 ? a[4] : a[5]?.height; put(g, t, l, w * h * (BPP[f] || 4), w, h, f); });
			wrap('texImage3D', (g, a) => put(g, a[0], a[1], a[3] * a[4] * a[5] * (BPP[a[2]] || 4), a[3], a[4], a[2]));
			wrap('texStorage2D', (g, a) => { let w = a[3], h = a[4]; for (let l = 0; l < a[1]; l++) { put(g, a[0], l, w * h * (BPP[a[2]] || 1), w, h, a[2]); w = Math.max(w >> 1, 1); h = Math.max(h >> 1, 1); } });
			wrap('compressedTexImage2D', (g, a) => put(g, a[0], a[1], typeof a[6] === 'number' ? a[6] : (a[8] || a[6].byteLength), a[3], a[4], a[2]));
			wrap('deleteTexture', (g, a) => tex.delete(a[0]));
			let rbb = null; wrap('bindRenderbuffer', (g, a) => (rbb = a[1])); wrap('renderbufferStorage', (g, a) => rb.set(rbb, { 0: { b: a[2] * a[3] * (BPP[a[1]] || 4) } })); wrap('renderbufferStorageMultisample', (g, a) => rb.set(rbb, { 0: { b: a[1] * a[3] * a[4] * (BPP[a[2]] || 4) } })); wrap('deleteRenderbuffer', (g, a) => rb.delete(a[0]));
			const bb = {}; wrap('bindBuffer', (g, a) => (bb[a[0]] = a[1])); wrap('bufferData', (g, a) => buf.set(bb[a[0]], { 0: { b: typeof a[1] === 'number' ? a[1] : a.length > 4 ? a[4] : a[1]?.byteLength || 0 } })); wrap('deleteBuffer', (g, a) => buf.delete(a[0]));
			const dec = AudioContext.prototype.decodeAudioData; AudioContext.prototype.decodeAudioData = async function (...a) { const r = await dec.apply(this, a); M.audio.push([new WeakRef(r), r.length * r.numberOfChannels * 4]); return r; };
			const Mem = WebAssembly.Memory; WebAssembly.Memory = function (o) { const m = new Mem(o); M.wasm = m; M.asked = o; return m; }; WebAssembly.Memory.prototype = Mem.prototype;
			for (const n of ['instantiate', 'instantiateStreaming']) { const real = WebAssembly[n]; WebAssembly[n] = async (...a) => { const r = await real.apply(WebAssembly, a); const i = r.instance || r; for (const v of Object.values(i.exports || {})) if (v instanceof Mem) M.wasm = v; return r; }; }
			const watch = setInterval(() => { if (!window.Engine) return; clearInterval(watch); const E = window.Engine, real = E.prototype?.copyToFS; if (real) E.prototype.copyToFS = function (p, b) { M.files += b.byteLength; return real.call(this, p, b); }; }, 5);
			M.now = () => { const t = sum(tex); const big = [...tex.values()].map((v) => ({ b: Object.values(v).reduce((n, x) => n + x.b, 0), w: Object.values(v)[0].w, h: Object.values(v)[0].h, f: Object.values(v)[0].f, m: Object.keys(v).length })).sort((a, b) => b.b - a.b); const by = {}; for (const x of big) { const k = '0x' + (x.f || 0).toString(16); by[k] = (by[k] || 0) + x.b; }
				return { textures: t, n: tex.size, render: sum(rb), buffers: sum(buf), audio: M.audio.reduce((n, [r, b]) => n + (r.deref() ? b : 0), 0), wasm: M.wasm?.buffer.byteLength || 0, asked: M.asked && { initial: M.asked.initial, maximum: M.asked.maximum }, files: M.files, js: performance.memory?.usedJSHeapSize || 0, by, big: big.slice(0, 14).map((x) => [x.w + 'x' + x.h, '0x' + x.f.toString(16), x.m, Math.round(x.b / 1e5) / 10]), canvas: [...document.querySelectorAll('canvas')].map((c) => c.width + 'x' + c.height), err: M.err }; };
		})();` });
}
if (BYPAD || ['pad', 'stick', 'pane', 'soak', 'spar', 'ice', 'boss'].includes(what)) {
	await send('Page.addScriptToEvaluateOnNewDocument', { source: `
		window.__pad = { id: 'Xbox 360 Controller (XInput STANDARD GAMEPAD)', index: 0, connected: true, mapping: 'standard', timestamp: 0, axes: [0, 0, 0, 0], buttons: Array.from({ length: 17 }, () => ({ pressed: false, touched: false, value: 0 })) };
		navigator.getGamepads = () => [window.__pad, null, null, null];` });
}
if (LET_IN) await send('Page.addScriptToEvaluateOnNewDocument', { source: "try { localStorage.setItem('lofi-survival', 'open'); } catch {}" });
// how long the game works on each frame, and how far apart the frames are
await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => { const real = window.requestAnimationFrame.bind(window); window.__f = []; window.requestAnimationFrame = (cb) => real((t) => { const a = performance.now(); cb(t); __f.push([t, performance.now() - a]); if (__f.length > 6000) __f.shift(); }); })()` });

// --shaders: how long the browser takes over each shader program the engine makes
if (args.includes('--shaders')) {
	await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
		const P = WebGL2RenderingContext.prototype, src = new WeakMap(), of = new WeakMap(), cost = new WeakMap(); window.__sh = [];
		const timed = (name, pick) => { const real = P[name]; P[name] = function (...a) { const t = performance.now(); const r = real.apply(this, a); const d = performance.now() - t; pick(d, a, r); return r; }; };
		const add = (p, d, what) => { let c = cost.get(p); if (!c) { c = { ms: 0, by: {}, at: performance.now(), v: '', f: '' }; cost.set(p, c); __sh.push(c); } c.ms += d; c.by[what] = (c.by[what] || 0) + d; return c; };
		timed('shaderSource', (d, a) => src.set(a[0], a[1]));
		timed('attachShader', (d, a) => { const c = add(a[0], d, 'attach'); const s = src.get(a[1]) || ''; if (/gl_Position/.test(s)) c.v = s; else c.f = s; of.set(a[1], a[0]); });
		timed('compileShader', (d, a) => src.set(a[0], (src.get(a[0]) || '') + '\\n//compile ' + d.toFixed(0)));
		for (const n of ['linkProgram', 'getProgramParameter', 'getProgramInfoLog', 'useProgram', 'getUniformLocation', 'getUniformBlockIndex']) timed(n, (d, a) => a[0] && add(a[0], d, n));
		window.__other = {}; for (const n of ['getShaderParameter', 'getShaderInfoLog', 'texImage2D', 'texSubImage2D', 'compressedTexImage2D', 'drawArraysInstanced', 'drawElementsInstanced', 'drawArrays', 'readPixels', 'bufferData', 'clientWaitSync', 'getError', 'checkFramebufferStatus', 'generateMipmap']) timed(n, (d) => { __other[n] = (__other[n] || 0) + d; });
	})()` });
}

const picture = async (name) => {
	step = name;
	const { data } = await send('Page.captureScreenshot', { format: 'jpeg', quality: 80 });
	writeFileSync(join(OUT, `${TAG}_${name}.jpg`), Buffer.from(data, 'base64'));
};
const key = async (name, code, vk) => {
	for (const type of ['keyDown', 'keyUp']) {
		await send('Input.dispatchKeyEvent', { type, key: name, code, windowsVirtualKeyCode: vk });
		await wait(70);
	}
	await wait(250);
};
const press = async (x, y) => {
	if (PHONE && SAFARI) await send('Input.tap', { x, y });
	else if (PHONE) {
		await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
		await wait(60);
		await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
	} else {
		await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
		await wait(60);
		await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
		await wait(60);
		await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
	}
	await wait(350);
};
/** Frames for some seconds: gaps and work in ms. */
async function frames(label, seconds) {
	await js('window.__f.length = 0');
	await wait(seconds * 1000);
	const f = await js('window.__f.slice(1)');
	const q = (a, p) => a.sort((x, y) => x - y)[Math.floor((a.length - 1) * p)]?.toFixed(1);
	const gaps = f.slice(1).map((x, i) => x[0] - f[i][0]);
	const work = f.map((x) => x[1]);
	console.log(`${label}: ${(f.length / seconds).toFixed(0)} frames a second | gap p50 ${q(gaps, 0.5)} p95 ${q(gaps, 0.95)} worst ${q(gaps, 1)} ms | work p50 ${q(work, 0.5)} p95 ${q(work, 0.95)} worst ${q(work, 1)} ms`);
}
/** The pretend controller. Chrome counts a real one's button as the player's press, though the page gets no event: so does js() here. */
const hit = async (button, held = 130) => {
	for (const v of [1, 0]) {
		await js(`__pad.buttons[${button}] = { pressed: ${!!v}, touched: ${!!v}, value: ${v} }; __pad.timestamp = performance.now(); 1`, !args.includes('--strict'));
		await wait(held);
	}
	await wait(350);
};
/** One push of the pretend controller's left stick as a real one comes: a fifth of a second, in pieces, a little crooked, never quite still. The page does it by itself, so it isn't slower than a thumb. */
const stick = async (x, y) => {
	await js(`new Promise((ok) => { const far = [0.15, 0.31, 0.64, 0.93, 1, 0.97, 1, 0.98, 0.7, 0.44, 0.61, 0.2, 0]; const go = (i) => { if (i === far.length) return ok(1);
		__pad.axes[0] = ${x} * far[i] + ${y} * far[i] * 0.3; __pad.axes[1] = ${y} * far[i] - ${x} * far[i] * 0.3; __pad.timestamp = performance.now(); setTimeout(go, 16, i + 1); }; go(0); })`, false);
	await wait(300);
};
/** Loads the page and waits for its own "ready". byPad: nobody touches a key or the mouse. */
async function start(url, byPad = false) {
	const t = Date.now();
	let told = 0;
	await send('Page.navigate', { url });
	for (;;) {
		await wait(200);
		const [c, says] = await js("(() => { const l = document.getElementById('load'); return l ? [l.className, document.getElementById('load-text').textContent] : [document.readyState === 'complete' && window.LofiLoader ? 'removed' : '', '']; })()", false).catch(() => ['', '']);
		if (Date.now() - t > told + 15000) {
			told = Date.now() - t;
			console.log(`  after ${Math.round(told / 1000)} s: ${says}`);
		}
		if (/gone|removed|ready|failed/.test(c)) {
			console.log(`${c === 'failed' ? 'FAILED' : 'ready'} after ${((Date.now() - t) / 1000).toFixed(1)} s`);
			if (what === 'tap' || args.includes('--events')) {
				await js("window.__got = []; window.__tap = performance.now(); for (const k of ['touchstart', 'touchend', 'mousedown', 'mouseup', 'click']) addEventListener(k, (e) => { const p = e.changedTouches?.[0] || e; (e.target.id === 'canvas' ? __got : (window.__seen ||= [])).push(k + ' ' + Math.round(p.clientX) + ',' + Math.round(p.clientY) + ' at ' + Math.round(performance.now() - __tap)); }, true); addEventListener('pointerup', () => { window.__tap = performance.now(); while (performance.now() < __tap + " + STUCK + "); }, { capture: true, once: true }); 1", false);
				if (what === 'tap') await send('Emulation.setCPUThrottlingRate', { rate: SLOW });
			}
			if (c === 'ready' && !byPad) await press(W / 2, H / 2);
			if (c === 'ready' && byPad) {
				await hit(0);
				const still = await js("document.getElementById('load') && !document.getElementById('load').classList.contains('gone') ? document.getElementById('load-text').textContent : ''", false);
				if (still) {
					console.log(`  after the controller's button the page says: ${still}`);
					await picture('0_no_sound_yet');
					await hit(0);
				}
			}
			break;
		}
	}
	if (SLOW > 1) await send('Emulation.setCPUThrottlingRate', { rate: SLOW });
	await wait(1500);
}

/** Waits until a later file is there; says how long that took. */
async function here(name) {
	const t = Date.now();
	while ((await js(`LofiLoader.progress('${name}')`, false)) !== 1) await wait(200);
	console.log(`${name} was there after ${((Date.now() - t) / 1000).toFixed(1)} s`);
}

// how high the game's own picture is: 720 lines, more on a screen that is nearly square, like an iPad's (the project's "expand")
const VH = Math.max(720, (1280 * H) / W);
// where the main menu's words are (title_screen.gd): the painting covers the screen, first word at 478, one every 50 / 58
function word(i, rows) {
	const vh = VH;
	const vw = Math.max((W / H) * vh, 1280);
	const k = Math.max(vw / 1536, vh / 1024);
	const top = (vh - 1024 * k) * 0.45 + 478 * k;
	const step = Math.min(PHONE ? 58 : 50, (vh - 34 - top) / rows);
	return [((vw - 1536 * k) / 2 + 740 * k) * (W / vw), (top + step * i) * (H / vh)];
}
/** How many lines have been spoken so far. "Talk" and "on" by whatever the player has in his hands. */
const lines = async () => {
	const h = JSON.parse(await js('LofiSound.state()', false)).heard || {};
	return (h.talk_deep || 0) + (h.talk_small || 0);
};
const ask = async () => (BYPAD ? hit(3) : PHONE ? press(W - 424 * (H / 720), H - 218 * (H / 720)) : key('e', 'KeyE', 69));
const on = async () => (BYPAD ? hit(0) : PHONE ? press(W * 0.6, H * 0.5) : key('e', 'KeyE', 69));
/** Hears one of the village's talks out: a press shows the whole line (a short one is there by itself), the next one goes on. Waits for its first line.
 *  How many there were. */
const hearOut = async (about, was, name = '') => {
	for (let i = 0; i < 30 && (await lines()) === was; i += 1) await wait(150);
	if ((await lines()) === was) return 0;
	await wait(350);
	for (const [i, line] of VILLAGE[about].entries()) {
		if (line.text.length > 60) await on();
		else await wait((line.text.length / 45) * 1000);           // 45 letters a second (dialogue_box.gd)
		if (name) await picture(`${name}_${i + 1}`);
		await on();
	}
	return (await lines()) - was;
};
/** New Game. The old yeti's story comes first (since 24 Dec): it is skipped, with Esc, or on a phone with the word "Skip" in the corner. Then the chief calls him. */
const newGame = async (rows = 4) => {
	await press(...word(0, rows));
	for (let i = 0; i < 12; i++) {
		await wait(250);
		if (JSON.parse(await js('LofiMusic.state()', false)).want !== 'story') continue;
		await wait(2600);
		if (PHONE) await press(W - 60 * (H / 720), 48 * (H / 720));
		else await key('Escape', 'Escape', 27);
		break;
	}
	await hearOut('wakes', await lines(), args.includes('--chief') ? 'chief_calls' : '');
	await wait(500);
};
// a row of the pause menu (pause_menu.gd): one block, centred on the height
const row = (i, rows) => [200 * (H / 720), ((720 - (96 + (rows - 1) * 47)) / 2 + 78 + 47 * i) * (H / 720)];

try {
	const gl = "(() => { const g = document.createElement('canvas').getContext('webgl2'); const e = g.getExtension('WEBGL_debug_renderer_info'); return e ? g.getParameter(e.UNMASKED_RENDERER_WEBGL) : '?'; })()";
	console.log(`${W}x${H}${PHONE ? ' phone' : ''}, processor ${SLOW}x slower | ${await js(gl)}`);
	if (what === 'loading') {
		await send('Network.enable');
		await send('Network.emulateNetworkConditions', { offline: false, latency: 20, downloadThroughput: 12e6, uploadThroughput: 5e6 });
		await send('Page.navigate', { url: URL_ });
		await wait(5200);
		await picture('1');
		await send('Network.emulateNetworkConditions', { offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
		while (!/gone|ready|failed/.test(await js("document.getElementById('load')?.className || 'gone'", false))) await wait(40);
		await wait(900);
		await picture('2_press_any_key');
		await press(W / 2, H / 2);
		await picture('2_hand_over');
		await wait(1400);
		await picture('3_menu');
	}
	if (what === 'twice') {
		await send('Network.enable');
		let bytes = 0;
		let names = [];
		ws.addEventListener('message', (m) => {
			const d = JSON.parse(m.data);
			if (d.method === 'Network.responseReceived' && /\.(pck|wasm|mp3)/.test(d.params.response.url)) names.push(d.params.response.url.replace(/.*\//, '').replace(/\?.*/, ''));
			if (d.method === 'Network.loadingFinished') bytes += d.params.encodedDataLength;
		});
		const visit = async (label) => {
			bytes = 0;
			names = [];
			const t = Date.now();
			await send('Page.navigate', { url: URL_ });
			while (!/ready|failed/.test(await js("document.getElementById('load')?.className || ''", false).catch(() => ''))) await wait(150);
			const s = ((Date.now() - t) / 1000).toFixed(1);
			await wait(300);
			await picture(label.replace(/\W+/g, '_'));
			console.log(`${label}: there after ${s} s, ${(bytes / 1e6).toFixed(1)} MB over the network, ${names.length} files (${names.slice(0, 4).join(' ')}) | ${await js("JSON.stringify({ light: LofiLoader.light(), dots: devicePixelRatio, canvas: canvas.width + 'x' + canvas.height, film: !!document.getElementById('load-film'), says: document.getElementById('load-note')?.textContent })", false)}`);
			await press(W / 2, H * 0.3);
		};
		await visit('first visit');
		for (let i = 0; i < 40 && (await js("LofiLoader.progress('late_turns.pck')", false)) !== 1; i++) await wait(500);
		await wait(1500);
		console.log('kept in the browser:', await js("caches.open('lofi-game').then((c) => c.keys()).then((k) => k.length + ' pieces')", false), '| note:', await js("localStorage.getItem('lofi-was-here')", false));
		await visit('second visit');
		await wait(1000);
		await js("window.addEventListener('pagehide', (e) => { localStorage.setItem('lofi-was-here', JSON.stringify({ where: 'while the village woke up', light: 0, at: Date.now() })); })"); // (as if it had been closed there)
		await visit('after it was closed');
		await wait(2500);
		await picture('light_menu');
		await newGame();
		await wait(3000);
		await picture('light_village');
	}
	if (what === 'fill') {
		const see = () => js("(() => { const f = document.getElementById('fill'), h = document.getElementById('fill-how'), r = f.getBoundingClientRect(); return { button: !f.hidden, at: [r.x + r.width / 2, r.y + r.height / 2].map(Math.round), size: [r.width, r.height].map(Math.round), how: !h.hidden, full: !!document.fullscreenElement, first: !!document.getElementById('load') && !document.getElementById('load').classList.contains('gone') }; })()", false);
		const say = async (label) => { await wait(700); const s = await see(); console.log(label.padEnd(34), JSON.stringify(s)); return s; };
		await send('Page.navigate', { url: URL_ });
		while (!/ready|failed/.test(await js("document.getElementById('load')?.className || ''", false).catch(() => ''))) await wait(200);
		let s = await say('first screen');
		await picture('1_first');
		await press(...s.at);
		s = await say('pressed there');
		await picture('2_pressed');
		if (s.how) {
			await js("document.querySelector('#fill-how button').click()");
			s = await say('Got it');
		}
		if (s.first) await press(W / 2, H * 0.3);
		s = await say('main menu');
		await picture('3_menu');
		if (s.full) {
			await js('document.exitFullscreen()');
			s = await say('he left the full screen');
			await picture('4_left');
			await press(...s.at);
			s = await say('pressed again');
		}
		await newGame();
		await wait(2500);
		await say('he plays');
		if (s.full) await js('document.exitFullscreen()');
		await say('he plays, with the bars');
		await press(0.885 * W, 0.072 * H);
		await say('pause menu');
		await picture('5_pause');
	}
	if (what === 'swipe') {
		const FULL = H, BARS = H - 50;
		const size = (h) => send('Emulation.setDeviceMetricsOverride', { width: W, height: h, deviceScaleFactor: 3, mobile: true, screenWidth: W, screenHeight: FULL, screenOrientation: { type: 'landscapePrimary', angle: 90 } });
		const rulers = () => js(`{ const s = document.createElement('style'); s.textContent = '#fill-most { height: ${FULL}px !important } #fill-least { height: ${BARS}px !important }'; document.head.append(s); } 1`, false);
		const see = () => js(`(() => { const q = (i) => document.getElementById(i), c = q('canvas').getBoundingClientRect(); return { button: !q('fill').hidden, swipe: !q('fill-swipe').hidden, how: !q('fill-how').hidden, scrolled: Math.round(scrollY), high: innerHeight, game: [c.x, c.y, c.width, c.height].map(Math.round), touch: getComputedStyle(document.body).touchAction }; })()`);
		const say = async (label) => { const s = await see(); console.log(label.padEnd(46), JSON.stringify(s)); return s; };
		const finger = async (x, y, up) => {                     // a finger runs over the glass; the "browser" puts its bars away once the page has moved, and brings them back at its top
			await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
			for (let i = 1; i <= 12; i += 1) { await send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x, y: y - (up * i) / 12 }] }); await wait(16); }
			await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
			await wait(120);
			if ((await js('scrollY')) > 40) await size(FULL);
			await wait(900);
		};
		const must = (yes, words) => console.log(yes ? '  ok   ' : '  FAIL ', words);
		await size(BARS);
		await send('Page.navigate', { url: URL_ });
		while (!/ready|failed/.test(await js("document.getElementById('load')?.className || ''", false).catch(() => ''))) await wait(200);
		await rulers();
		await say('first screen, with the bars');
		await press(W / 2, BARS * 0.35);
		await wait(1500);
		let s = await say('after the first tap');
		must(s.swipe && s.touch === 'pan-y', 'the swipe is asked for by itself');
		await picture('1_asked');
		await finger(W * 0.5, BARS * 0.75, 190);
		s = await say('one swipe up');
		must(!s.swipe && !s.how && !s.button && s.high === FULL && s.game.join() === `0,0,${W},${FULL}` && s.touch === 'none', 'the bars are gone, and the game has the whole screen');
		await picture('2_whole');
		const at = s.scrolled;
		await finger(W * 0.12, FULL * 0.8, 150);                  // (where no line of the menu is)
		s = await say('a finger on the game');
		must(s.scrolled === at && s.game[1] === 0, 'it does not scroll the page');
		await newGame(await js("typeof window.LofiSui") === 'undefined' ? 4 : 5); // (with "Sign in" the menu has a line more)
		await wait(2500);
		s = await say('he plays');
		must(!s.button && !s.swipe, 'nothing of it while he plays');
		await picture('3_plays');
		await size(BARS);
		await wait(900);
		s = await say('the bars are back');
		must(!s.button && s.game[3] === BARS, 'the game fits what is left, and nothing is asked in the middle of it');
		await press(0.885 * W, 0.072 * BARS);
		await wait(900);
		s = await say('pause menu');
		must(s.button, '"Full screen" is there again');
		await picture('4_pause');
		const b = await js("(() => { const r = document.getElementById('fill').getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()");
		await press(...b);
		await wait(500);
		s = await say('pressed');
		must(s.swipe && s.scrolled === 0, 'it asks for the swipe');
		await finger(W * 0.5, BARS * 0.75, 190);
		s = await say('swiped again');
		must(!s.swipe && s.high === FULL, 'and the bars are gone again');
		await size(BARS);
		await wait(700);
		await press(...b);
		await wait(400);
		await js("document.querySelectorAll('#fill-swipe button')[0].click()");
		s = await say('Not now');
		must(!s.swipe && !s.how && s.button, 'it goes away, and can be had again');
		await press(...b);
		await wait(400);
		await js("document.querySelectorAll('#fill-swipe button')[1].click()");
		s = await say('No bars at all');
		must(!s.swipe && s.how, 'it says how the game gets onto the home screen');
		await picture('5_home_screen');
	}
	if (what === 'memory') {
		// the browser's own processes: this page's, and the one that draws
		const { execFileSync } = await import('node:child_process');
		const whole = async () => {
			const keep = session;
			session = undefined;
			const { processInfo } = await send('SystemInfo.getProcessInfo');
			session = keep;
			const ids = processInfo.filter((p) => ['renderer', 'GPU'].includes(p.type));
			const out = execFileSync('powershell', ['-NoProfile', '-Command', `Get-Process -Id ${ids.map((p) => p.id).join(',')} -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $($_.PrivateMemorySize64)" }; exit 0`]).toString().trim().split(/\r?\n/).map((l) => l.split(' ').map(Number));
			const of = (kind) => Math.max(0, ...out.filter(([id]) => ids.find((p) => p.id === id)?.type === kind).map(([, n]) => n));
			return [of('renderer'), of('GPU')];
		};
		const mb = (n) => String(Math.round(n / 1e6)).padStart(4);
		const tell = async (label, more = false) => {
			const m = await js('__m.now()', false);
			const [page, gpu] = await whole();
			console.log(`${label.padEnd(34)} page process ${mb(page)} MB, drawing process ${mb(gpu)} | game ${mb(m.wasm)}  files ${mb(m.files)}  sound ${mb(m.audio)}  pictures ${mb(m.textures)} in ${m.n}  screens ${mb(m.render)}  shapes ${mb(m.buffers)}${m.err ? ' ERR ' + m.err : ''}`);
			if (more) console.log('     canvas', m.canvas.join(' '), '| kinds', JSON.stringify(Object.fromEntries(Object.entries(m.by).map(([k, v]) => [k, Math.round(v / 1e6)]))), '| biggest', JSON.stringify(m.big), '| memory asked', JSON.stringify(m.asked));
			return m;
		};
		await send('Page.navigate', { url: URL_ });
		let peak = 0;
		for (const t = Date.now(); ; ) {
			await wait(900);
			const [page] = await whole();
			peak = Math.max(peak, page);
			const c = await js("document.getElementById('load')?.className || ''", false).catch(() => '');
			if (/ready|failed/.test(c)) {
				console.log(`the first screen after ${((Date.now() - t) / 1000).toFixed(0)} s: ${c}; most until then: page process ${mb(peak)} MB`);
				break;
			}
		}
		await tell('before the first tap', true);
		await press(W / 2, H / 2);
		await wait(3000);
		await tell('main menu', true);
		if (args.includes('--hunt')) {                           // with the mammoths: --url=http://localhost:4341/?wave=19&level=30
			await press(...word(1, 4));
			await wait(350);
			await press(...word(1, 3));
			for (let i = 1; i <= 8; i += 1) {
				await wait(7000);
				await tell(`hunted for ${i * 7} s`, i === 8);
			}
			await picture('hunt');
		} else {
			await newGame();
			await wait(4000);
			await tell('in the village', true);
			for (let i = 0; i < 40 && !(await js("['late_open.pck', 'late_turns.pck'].every((n) => LofiLoader.progress(n) === 1)", false)); i++) await wait(1000);
			await wait(1500);
			await tell('everything has come in', true);
			await picture('1');
		}
	}
	if (what === 'menu') {
		await start(URL_);
		await frames('menu', 10);
		await picture('1');
	}
	if (what === 'pause') {
		await start(URL_);
		await newGame();                          // New Game (no save yet, and no sign-in on localhost)
		await wait(1600);
		await picture('1_playing');
		if (PHONE) await press(0.885 * W, 0.072 * H);
		else await key('Escape', 'Escape', 27);
		await picture('2_menu');
		await press(...row(1, 4));
		await picture('3_saved');
		console.log('saved file:', await js("new Promise((ok) => { const r = indexedDB.open('/userfs'); r.onsuccess = () => { const s = r.result.transaction('FILE_DATA').objectStore('FILE_DATA').getAllKeys(); s.onsuccess = () => ok(s.result.filter((k) => /progress/.test(k)).join(' ')); }; r.onerror = () => ok('none'); setTimeout(() => ok('no answer'), 3000); })"));
		await press(...row(3, 4));
		await wait(2500);
		await picture('4_main_menu');
		await press(...word(0, 5));
		await wait(1800);
		await picture('5_continued');
		await js("Object.defineProperty(document, 'hidden', { get: () => true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); delete document.hidden; const t = performance.now(); while (performance.now() - t < 1300); 1");
		await wait(700);
		await picture('6_was_away');
	}
	if (what === 'talk') {                                   // the hunter at his fire: on a phone with the Talk button and taps, else with E
		await start(`${URL_}${URL_.includes('?') ? '&' : '?'}at=${opt('at', '11130,330')}&hour=12`);
		const heard = async () => JSON.parse(await js('LofiSound.state()')).heard?.talk_deep || 0;
		await wait(1500);
		await picture('0_beside_him');
		if (PHONE) await press(W - 424 * (H / 720), H - 218 * (H / 720));
		else await key('e', 'KeyE', 69);
		await wait(600);
		const first = await heard();
		await picture('1_first_line');
		let last = first;
		for (let i = 0; i < 40; i += 1) {
			if (PHONE) await press(W * 0.6, H * 0.5);
			else await key('e', 'KeyE', 69);
			await wait(250);
			last = await heard();
			if (i === Number(opt('press', 5))) await picture('2_later');
		}
		await picture('3_after');
		console.log(first === 0 ? 'NOBODY SPOKE' : `lines spoken after the first press ${first}, after forty more ${last}${last <= first ? ': STUCK' : ''}`);
	}
	if (what === 'village') {                                // straight to where each of them speaks (?at= and ?told=, only on this computer)
		const WHERE = { not_yet: ['1400,1530', 'called'], child_before: ['1070,1500', 'called'], merchant_before: ['3640,2470', 'called'], trained: ['3560,120', 'called,training'], chief: ['1400,1530', 'called,training,sent'],
			child: ['1070,1500', 'called,training,sent,chief'], merchant: ['3640,2470', 'called,training,sent,chief,child'], chief_again: ['1400,1530', 'called,training,sent,chief,child,merchant'], hold_training: ['4900,1610', 'called'] };
		for (const about of opt('talks', 'trained,chief,child,merchant').split(',')) {
			await start(`${URL_}${URL_.includes('?') ? '&' : '?'}at=${WHERE[about][0]}&told=${WHERE[about][1]}&hour=12`, BYPAD);
			if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
			await wait(900);
			const was = await lines();
			await picture(`${about}_0`);
			if (about === 'trained') {                           // the lessons first: the roll and the flash step
				for (const [k, code, vk, b] of [[' ', 'Space', 32, 1], ['q', 'KeyQ', 81, 0]]) {
					if (BYPAD) await hit(b);
					else await key(k, code, vk);
					await wait(2300);
				}
			} else if (!about.startsWith('hold')) await ask();
			const said = await hearOut(about, was, about);
			console.log(`${about}: ${said} of ${VILLAGE[about].length} lines${said === VILLAGE[about].length ? '' : '  !!'}`);
			await wait(1200);
			await picture(`${about}_after`);
		}
	}
	const survival = async (which = 0) => {                  // Survival, and there the canyon (0) or the hunt (1)
		await press(...word(1, 4));
		await wait(350);
		await press(...word(which, 3));
	};
	if (what === 'hunt') {
		await start(URL_);
		await survival(1);
		await wait(2500);
		await picture('1_begins');
		await js('window.__f.length = 0');
		const until = Date.now() + Number(opt('for', 40)) * 1000;
		for (let i = 0; Date.now() < until; i += 1) {        // he runs in a wide circle, striking
			const [k, code, vk] = [['d', 'KeyD', 68], ['w', 'KeyW', 87], ['a', 'KeyA', 65], ['s', 'KeyS', 83]][Math.floor(i / 5) % 4];
			await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk });
			await key('j', 'KeyJ', 74);
			await wait(170);
			await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk });
			if (i % 40 === 39) await picture(`2_hunted_${(i + 1) / 40}`);
		}
		const f = await js('window.__f.slice(1)');
		const gaps = f.slice(1).map((x, i) => x[0] - f[i][0]).sort((a, b) => a - b);
		console.log(`the hunt: ${(f.length / ((f[f.length - 1][0] - f[0][0]) / 1000)).toFixed(0)} frames a second, 95 of 100 under ${gaps[Math.floor(gaps.length * 0.95)].toFixed(0)} ms, the longest ${gaps.slice(-4).map((g) => g.toFixed(0)).join(', ')} ms`);
		const t0 = f[0][0], long = f.slice(1).map((x, i) => [x[0] - f[i][0], (x[0] - t0) / 1000]).filter((x) => x[0] > 60);
		console.log('longer than 60 ms:', long.map((x) => `${x[0].toFixed(0)} ms at ${x[1].toFixed(1)} s`).join(', ') || 'none');
		const files = await js('performance.getEntriesByType("resource").filter((r) => /\\.pck/.test(r.name)).map((r) => [r.name.split("/").pop().split("?")[0], Math.round(r.responseEnd - performance.now()) / 1000])');
		console.log('files, seconds before the end:', files.slice(-7).map((x) => x.join(' ')).join(', '));
		await key('m', 'KeyM', 77);
		await wait(900);
		await picture('3_map');
	}
	if (what === 'board') {
		await start(URL_);
		const rows = (await js('typeof window.LofiSui')) === 'undefined' ? 4 : 5;
		await press(...word(2, rows));                        // Leaderboard
		await wait(3500);
		await picture('1_the_canyon');
		if (PHONE) await press(W - 105 * (H / 720), 52 * (H / 720) + 6); else await key('e', 'KeyE', 69);
		await wait(3500);
		await picture('2_the_hunt');
	}
	if (what === 'tap') {
		await start(URL_);
		await send('Emulation.setCPUThrottlingRate', { rate: 1 });
		const chose = async () => (JSON.parse(await js('LofiSound.state()', false)).heard || {}).ui_choose || 0;
		// the browser's own copy of that tap, a mouse click, comes late
		for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x: W / 2, y: H / 2, button: 'left', clickCount: 1 });
		await wait(1200);
		console.log((await chose()) ? 'A LATE COPY OF THE FIRST TAP CHOSE SOMETHING IN THE MENU' : 'a late copy of the first tap chooses nothing in the menu');
		await picture('0_after_a_late_copy');
		await press(...word(4, 5));                           // Settings, with the finger
		await wait(900);
		console.log((await chose()) === 1 ? 'and a finger works at once' : 'BUT A FINGER DOES NOT WORK');
		const got = JSON.parse(await js('JSON.stringify(__got)', false)).filter((e) => e.startsWith('touch') && Number(e.split(' at ')[1]) < 500);
		console.log(got.length ? `THE GAME GOT THE FIRST TAP TOO: ${got.join(', ')} ms after it` : 'the first tap stays on the loading screen');
		console.log('the page had:', await js("(window.__seen || []).join(' | ')", false));
		await picture('1_after_the_tap');
	}
	if (what === 'stick') {
		await start(URL_, true);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		const moves = async () => (JSON.parse(await js('LofiSound.state()', false)).heard || {}).ui_move || 0;
		const steps = [];
		const push = async (x, y) => {
			const was = await moves();
			await stick(x, y);
			steps.push((await moves()) - was);
		};
		const say = (where) => console.log(`${where}: ${steps.splice(0).join(', ')} steps`);
		if (!args.includes('--menu')) {
			for (let i = 0; i < 3; i += 1) await hit(13, 60);             // down to Sign in, with the d-pad
			await hit(0);
			await wait(700);
			await hit(13, 60);
			await hit(0);                                                 // the stand-in wallet
			await wait(4500);
			await picture('1_profile');
			for (let i = 0; i < 2; i += 1) await push(0, 1);
			await picture('2_two_down');
			say('profile, two pushes down');
			await hit(0);                                                 // A on Picture
			for (const [x, y] of [[0, 1], [0, 1], [-1, 0]]) await push(x, y);
			await picture('3_in_the_pictures');
			say('A, and in the pictures down, down, left');
			await hit(1);                                                 // B
			await push(0, 1);
			await picture('4_back_in_the_list');
			say('B, and then one push down');
			await hit(1);
			await wait(500);
			await hit(1);
			await wait(900);
		}
		for (let i = 0; i < 3; i += 1) await push(0, 1);
		await picture('5_main_menu');
		say('main menu, three pushes down');
	}
	if (what === 'thumbs') {
		const u = H / 720;
		const heard = async () => JSON.parse(await js('LofiSound.state()', false)).heard || {};
		let was = {};
		const say = async (did) => {
			const now = await heard();
			const more = Object.keys(now).filter((k) => now[k] !== was[k] && !/^(wind|fire|brook|wolf|raven)/.test(k)).map((k) => `${k} ${now[k] - (was[k] || 0)}`);
			was = now;
			console.log(`${did}: ${more.join(', ') || 'NOTHING HEARD'}`);
		};
		const down = (...at) => send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: at.map(([x, y, id]) => ({ x, y, id })) });
		const [sx, sy] = [188 * u, 545 * u];
		const thumb = [sx + 62 * u, sy, 0];
		// (touch_layout.gd: from the right edge and from the top, on 720 lines)
		const [strike, roll, flash, flask, pause, map] = [[149, 574], [324, 617], [288, 473], [382, 389], [177, 52], [79, 72]].map(([x, y]) => [W - x * u, y * u, 1]);
		await start(URL_.includes('?') ? URL_ : `${URL_}?at=1700,1900&told=called,training,sent&hour=12`);
		await wait(1500);
		await heard().then((h) => (was = h));
		await picture('1_stands');
		await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: sx, y: sy, id: 0 }] });
		await wait(60);
		await down(thumb);
		await wait(1200);
		await picture('2_runs');
		await say('the left thumb runs');
		for (const [dx, dy] of [[-48, -22], [-20, 50], [-52, 26]]) {      // (as thumbs do, beside its middle: until 30 Dec that sent the blow off that way. He must strike to the right, where he runs)
			await down(thumb, [strike[0] + dx * u, strike[1] + dy * u, 1]);
			await wait(120);
			await down(thumb);
			await wait(260);
		}
		await picture('3_strikes_while_he_runs');
		await say('and the right one strikes three times');
		if (args.includes('--events')) console.log('the game got:', await js('__got.join(" | ")', false));
		await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
		await wait(2500);
		was = await heard();
		for (const [did, at] of [['roll', roll], ['flash step', flash], ['flask', flask]]) {
			await press(at[0], at[1]);
			await wait(1500);
			await say(did);
		}
		await picture('4_after_them');
		await press(pause[0], pause[1]);
		await wait(900);
		await say('the pause button');
		await picture('5_paused');
		await press(...row(0, 4));
		await wait(900);
		await press(map[0], map[1]);
		await wait(1200);
		await say('the small map');
		await picture('6_map');
	}
	if (what === 'turn') {
		const must = (yes, words, more = '') => console.log(`${yes ? '  ok  ' : '  FAIL'}  ${words}${more ? ` (${more})` : ''}`);
		const size = (w, h) => send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 3, mobile: true, screenWidth: BARS ? 393 : H, screenHeight: BARS ? 852 : W });
		const [uw, uh] = BARS ? [393, 660] : [H, W];
		const see = async () => JSON.parse(await js("(() => { const t = document.getElementById('turn'), b = t.querySelector('button').getBoundingClientRect(), d = t.firstElementChild.getBoundingClientRect(); return JSON.stringify({ there: !t.hidden, says: t.innerText.replace(/\\s+/g, ' '), b: [b.x + b.width / 2, b.y + b.height / 2], wide: Math.round(d.width), high: Math.round(d.height), note: document.getElementById('load-note')?.textContent, big: document.getElementById('load-note') ? parseFloat(getComputedStyle(document.getElementById('load-note')).fontSize) : 0 }); })()", false));
		await size(uw, uh);
		await send('Page.navigate', { url: URL_ });
		for (let i = 0; i < 200 && !/ready/.test(await js("document.getElementById('load')?.className || ''", false).catch(() => '')); i += 1) await wait(300);
		let t = await see();
		await picture('1_loading_upright');
		must(/^Turn your phone/.test(t.note) && t.big >= 9, 'the loading screen says it, big enough to read', `"${t.note}", ${t.big} px`);
		await size(W, H);
		await wait(700);
		must(/^Left thumb/.test((await see()).note), 'turned already: there it tells him the controls instead');
		await size(uw, uh);
		await wait(700);
		await press(uw / 2, uh / 2);
		await wait(2500);
		t = await see();
		await picture('2_menu_upright');
		must(t.there && t.wide <= uw && t.high <= uh, 'in the menu he is asked to turn it', `${t.says} | ${t.wide} x ${t.high} of ${uw} x ${uh}`);
		await size(W, H);
		await wait(900);
		await picture('3_turned');
		must(!(await see()).there, 'and as soon as he has, the menu is there');
		await size(uw, uh);
		await wait(900);
		t = await see();
		await press(...t.b);
		await wait(900);
		must(t.there && !(await see()).there, 'whose phone can\'t turn goes on as it is');
		await picture('4_goes_on_upright');
	}
	if (what === 'wallet') {
		const k = H / 720;
		const must = (yes, words, more = '') => console.log(`${yes ? '  ok  ' : '  FAIL'}  ${words}${more ? ` (${more})` : ''}`);
		const chosen = async () => (JSON.parse(await js('LofiSound.state()', false)).heard || {}).ui_choose || 0;
		const see = async () => JSON.parse(await js("(() => { const q = (i) => document.getElementById(i), s = q('wallet-app'), box = (e) => { const r = e.getBoundingClientRect(); return [r.x, r.y, r.width, r.height].map(Math.round); }; const a = s.querySelector('a'); return JSON.stringify({ open: !s.hidden, link: a.href, a: box(a), no: box(s.querySelector('button')), fill: !q('fill').hidden, high: s.firstElementChild.scrollHeight }); })()", false));
		await start(URL_);
		must((await see()).fill || !IPHONE, 'the first menu has its "Full screen" button');
		await press(...word(3, 5));
		await wait(900);
		await picture('1_sign_in');
		await press(300 * k, (224 + 60 + 59 + 24) * k);
		await wait(700);
		await picture('2_the_way_over');
		let s = await see();
		must(s.open, 'the second line, "Sui wallet", opens a sheet');
		must(s.link === `https://my.slush.app/browse/${new URL(URL_).origin}`, 'with a real link into the Slush app', s.link);
		must(s.a[1] > 0 && s.a[1] + s.a[3] < H && s.no[1] + s.no[3] < H && s.high <= H, 'and everything on it fits the screen', `link at ${s.a}, "Not now" at ${s.no}, the sheet ${s.high} of ${H} high`);
		await press(s.no[0] + s.no[2] / 2, s.no[1] + s.no[3] / 2);
		await wait(500);
		s = await see();
		must(!s.open, '"Not now" closes it');
		const was = await chosen();
		await press(W - 130 * k, H - 49 * k);                                      // Back
		await wait(700);
		await press(...word(2, 5));                                               // Leaderboard
		await wait(1600);
		must((await chosen()) > was, 'and the game hears the finger again');
		s = await see();
		must(!s.fill, 'on the leaderboard the corner belongs to the heading');
		await picture('3_leaderboard');
		await press(W - 130 * k, H - 49 * k);
		await wait(900);
		must((await see()).fill || !IPHONE, 'back in the menu the button is there again');
	}
	if (what === 'window') {
		const k = H / 720;
		await start(URL_, BYPAD);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		const mouse = PHONE || args.includes('--mouse');
		if (mouse) await press(...word(3, 5)); else for (let i = 0; i < 4; i += 1) await (BYPAD ? hit(i < 3 ? 13 : 0, 60) : i < 3 ? key('ArrowDown', 'ArrowDown', 40) : key('Enter', 'Enter', 13));
		await wait(1500);
		await picture('1_sign_in');
		if (mouse) await press(300 * k, (224 + 60 + 24) * k); else await (BYPAD ? hit(0) : key('Enter', 'Enter', 13));
		await wait(BYPAD ? 700 : 3500);
		await picture('2_after_google');
		if (BYPAD) { await press(W / 2, H * 0.8); await wait(3500); await picture('3_after_the_click'); }
		const asked = await js('window.__windows || null', false);
		console.log(asked === null ? '(this browser keeps no list of windows)' : asked.length ? asked.map(([by, to]) => `a window was asked for (${to}) in: ${by}`).join('\n') : 'NO WINDOW WAS ASKED FOR');
		console.log('it went to:', (await send('Lofi.windows').catch(() => ({ windows: [] }))).windows.join(' , ') || '(unknown)');
	}
	if (what === 'yeti') {
		const k = H / VH;                                     // (score_screens.gd draws in the game's own lines, in the middle of the height)
		const low = (VH - 720) / 2;
		const go = async (dir) => { if (BYPAD) await hit(dir > 0 ? 13 : 12, 60); else await key(dir > 0 ? 'ArrowDown' : 'ArrowUp', dir > 0 ? 'ArrowDown' : 'ArrowUp', dir > 0 ? 40 : 38); await wait(200); };
		const right = async () => { if (BYPAD) await hit(15, 60); else await key('ArrowRight', 'ArrowRight', 39); await wait(150); };
		const yes = async () => { if (BYPAD) await hit(0); else await key('Enter', 'Enter', 13); await wait(400); };
		const line = async (i, top) => press(300 * k, (top + low + 60 + i * 59 + 24) * k);
		const came = async () => js("performance.getEntriesByType('resource').filter((e) => e.name.includes('/api/yeti?')).length", false);
		await start(URL_, BYPAD);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await picture('0_menu');
		if (PHONE) await press(...word(3, 5)); else { for (let i = 0; i < 3; i += 1) await go(1); await yes(); }       // Sign in
		await wait(900);
		await picture('1_sign_in');
		if (args.includes('--events')) console.log('the game got:', await js("__got.join(' | ') + ' || canvas ' + document.getElementById('canvas').width + 'x' + document.getElementById('canvas').height + ' in ' + innerWidth + 'x' + innerHeight", false));
		const google = args.includes('--google');
		if (PHONE) await line(google ? 0 : 1, 224); else { if (!google) await go(1); await yes(); }
		if (google && BYPAD) { await wait(400); await press(W / 2, H * 0.8); }
		await wait(google ? 6000 : 3500);
		await picture('2_at_once');
		const t0 = Date.now();
		while (!google && (await came()) < 5 && Date.now() - t0 < 45000) await wait(300);
		await wait(900);
		console.log(`${await came()} pictures of yetis after ${((Date.now() - t0) / 1000).toFixed(1)} s`);
		await picture('3_with_yetis');
		if (!google) {
			// Name, Another name, Picture. The stand-in's own face is the eighth of our fifteen.
			if (PHONE) await press((Math.max(W / k - 480, 640) + 72 + 32) * k, (95 + low + 432) * k);
			else { await go(1); await go(1); await yes(); await go(1); await go(1); await right(); await picture('4_in_the_pictures'); await yes(); }        // A leads into them, then down, down, right
			await wait(400);
			await picture('4_chosen');
			if (PHONE) await line(3, 95); else { await go(1); await yes(); }                                          // Save and go on
			await wait(2500);
			await picture('5_saved');
			// a run and a hunt of theirs, so that both boards have a row with the yeti
			await js("(async () => { for (const mode of ['canyon', 'hunt']) { LofiSui.runBegins(mode, 4); await new Promise((ok) => setTimeout(ok, 3500)); LofiSui.runWave('[1,0,0,0,0,0,0]', 0, 3000, true); await new Promise((ok) => LofiSui.rankRun(true, ok)); } window.__ran = 1; })(); 1", false);
			for (let i = 0; i < 60 && !(await js('window.__ran || 0', false)); i += 1) await wait(250);
			if (PHONE) await line(3, 95); else { for (let i = 0; i < 3; i += 1) await go(1); await yes(); }           // See the leaderboard
			await wait(3000);
			await picture('6_the_canyon');
			if (PHONE) await press(W - 105 * k, (52 + low) * k + 6); else if (BYPAD) await hit(5); else await key('e', 'KeyE', 69);
			await wait(3000);
			await picture('7_the_hunt');
		}
	}
	if (what === 'ranking') {
		await start(URL_, BYPAD);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		const heard = async () => JSON.parse(await js('LofiSound.state()', false)).heard || {};
		const go = async (dir) => { if (BYPAD) await hit(dir > 0 ? 13 : 12); else await key(dir > 0 ? 'ArrowDown' : 'ArrowUp', dir > 0 ? 'ArrowDown' : 'ArrowUp', dir > 0 ? 40 : 38); await wait(250); };
		const yes = async () => { if (BYPAD) await hit(0); else await key('Enter', 'Enter', 13); await wait(400); };
		const u = H / 720;
		if (PHONE) await survival(1);
		else {
			await go(1);                                      // Survival
			await yes();
			await go(1);                                      // The hunt
			await yes();
		}
		const t0 = Date.now();
		while (!(await heard()).you_died && Date.now() - t0 < 95000) await wait(400);      // (he just stands there)
		console.log((await heard()).you_died ? `he fell after ${((Date.now() - t0) / 1000).toFixed(0)} s` : 'HE STILL STANDS');
		await wait(2600);
		await picture('1_he_fell');
		if (PHONE) await press(...row(1, 5));                 // Put it on the leaderboard
		else {
			await go(1);
			await picture('2_asked');
			await yes();
		}
		await wait(900);
		await picture('3_sign_in');
		const yeti = args.includes('--yeti');
		if (yeti) await go(1);
		await (PHONE ? press(...row(0, 2)) : yes());          // Google, or the wallet
		if (BYPAD) { await wait(500); await press(W / 2, H * 0.8); }      // (no browser opens its window for a controller: one click)
		await wait(4500);
		if (yeti) {
			for (let i = 0; i < 100 && (await js("performance.getEntriesByType('resource').filter((e) => e.name.includes('/api/yeti?')).length", false)) < 5; i += 1) await wait(300);
			await wait(900);
			for (const d of [1, 1]) await go(d);              // Name, Another name, Picture
			await yes();                                      // into them, then down, down, right: one of the yetis
			for (const d of [1, 1]) await go(d);
			if (BYPAD) await hit(15); else await key('ArrowRight', 'ArrowRight', 39);
			await wait(250);
			await yes();
		}
		await picture('4_signed_in');
		if (args.includes('--new')) { if (PHONE) await press(200 * u, 344 * u); else { for (let i = yeti ? 2 : 0; i < 3; i += 1) await go(1); await yes(); } await wait(1800); await picture('5_named'); }      // the first time: Save and go on
		console.log((await heard()).level_up ? 'the sign with his place sprang up' : 'NO SIGN OF HIS PLACE');
		await (PHONE ? press(...row(1, 4)) : yes());          // See the leaderboard: it is the chosen row by now
		await wait(2500);
		await picture('6_the_hunts');
		if (PHONE) await press(W - 210 * u, 52 * u); else if (BYPAD) await hit(4); else await key('q', 'KeyQ', 81);
		await wait(2500);
		await picture('7_the_canyon');
		console.log('the run:', await js('LofiSui.runState()', false));
		console.log('page:', await js("new Promise((ok) => LofiSui.readBoard('hunt', ok)).then((text) => { const a = JSON.parse(text).data; return JSON.stringify({ rows: a.entries.length, first: a.entries[0] && [a.entries[0].rank, a.entries[0].ms, a.entries[0].wave, a.entries[0].level], you: a.you && a.you.rank }); })"));
	}
	if (what === 'run') {
		const hunt = args.includes('--hunt'), u = H / 720;
		const heard = async () => JSON.parse(await js('LofiSound.state()', false)).heard || {};
		const told = async () => JSON.parse(await js('LofiSui.runState()', false));
		const down = async (n) => { for (let i = 0; i < n; i += 1) await (BYPAD ? hit(13, 60) : key('ArrowDown', 'ArrowDown', 40)); };
		await send('Page.addScriptToEvaluateOnNewDocument', { source: "{ const real = window.fetch; window.fetch = (to, how) => { if (String(to).endsWith('/api/run') && how?.method === 'POST') window.__begun = how.body; return real(to, how); }; }" }); // (what the page asks our server for)
		await start(`${URL_}?judge`, BYPAD);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await wait(600);
		if (PHONE) await press(...row(hunt ? 2 : 1, 6));
		else { await down(hunt ? 2 : 1); await (BYPAD ? hit(0) : key('Enter', 'Enter', 13)); }
		for (let i = 0; i < 300 && !(await told()).number; i += 1) await wait(200);
		const { number, id } = await told();
		console.log(`run number ${number} is open on Sui: ${await js('window.__begun', false)}, ${id}`);
		const every = Number(opt('film', 0));
		let filming = every > 0;
		const film = (async () => {
			while (filming) {
				const t = Date.now();
				const { data } = await send('Page.captureScreenshot', { format: 'jpeg', quality: 88 });
				writeFileSync(join(OUT, `film_${t}.jpg`), Buffer.from(data, 'base64'));
				await wait(Math.max(0, every - (Date.now() - t)));
			}
		})();
		const until = Date.now() + Number(opt('for', 60)) * 1000;
		for (let i = 0; Date.now() < until && !(await heard()).you_died; i += 1) {
			if (PHONE) await press(W - 149 * u, 574 * u);
			else if (BYPAD) await hit(2, 60);
			else {
				const [k, code, vk] = [['d', 'KeyD', 68], ['w', 'KeyW', 87], ['a', 'KeyA', 65], ['s', 'KeyS', 83]][Math.floor(i / 4) % 4];
				await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk });
				await key('j', 'KeyJ', 74);
				await wait(150);
				await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk });
				if (i % 9 === 4) await key('r', 'KeyR', 82); // vines
				if (i % 24 === 8) await key('t', 'KeyT', 84); // tornado
			}
			if (i % 60 === 59) await picture(`1_plays_${(i + 1) / 60}`);
		}
		const stood = Date.now();
		while (!(await heard()).you_died && Date.now() - stood < 240000) await wait(400);
		console.log((await heard()).you_died ? `he fell ${((Date.now() - stood) / 1000).toFixed(0)} s after he stopped` : 'HE STILL STANDS');
		await wait(2600);
		filming = false;
		await film;
		await picture('2_he_fell');
		// "See the proof on Sui" is the fourth line, for a guest. The browser opens it beside the game: right away for a key or a finger, for a controller after one click
		if (PHONE) await press(...row(3, hunt ? 5 : 6));
		else { await down(3); await (BYPAD ? hit(0) : key('Enter', 'Enter', 13)); }
		await wait(700);
		if (BYPAD) { await picture('3_asks_for_a_click'); await press(W / 2, H * 0.8); }
		await wait(2500);
		await picture('4_behind_it');
		const windows = SAFARI ? (await send('Lofi.windows')).windows : (await fetch(`http://127.0.0.1:${new URL(ws.url).port}/json/list`).then((r) => r.json())).filter((t) => t.type === 'page').map((t) => t.url);
		console.log(windows.some((w) => w.includes(`proof.html#${id}`)) ? 'the proof of this very run has opened beside the game' : `THE PROOF DID NOT OPEN: ${windows.join(' , ')}`);
		for (let i = 0; i < 60 && !(await told()).closed; i += 1) await wait(500);
		console.log('the page says:', JSON.stringify(await told()));
		if (!SAFARI) await send('Page.bringToFront'); // (the new page lies over it)
		await send('Page.navigate', { url: `${URL_}proof.html#${id}` });
		await wait(6000);
		await picture('5_proof');
		console.log('the proof page:', await js("[document.getElementById('worth')?.textContent + document.getElementById('how')?.textContent, ...[...document.querySelectorAll('#checks li')].map((l) => l.textContent.trim())].join(' | ')", false));
	}
	if (what === 'wave') {
		await start(URL_);
		const t0 = Date.now();
		if (!URL_.includes('beat=')) await survival();
		else await picture('0_asked');
		let there = false;
		for (let n = 0; Date.now() - t0 < 60000; n += 1) {
			await wait(150);
			if (URL_.includes('beat=') && n === 8) await key('Enter', 'Enter', 13); // the challenge card
			const heard = JSON.parse(await js('LofiSound.state()')).heard || {};
			if (heard.wave) {
				there = true;
				break;
			}
		}
		console.log(there ? `the first wave comes ${((Date.now() - t0) / 1000).toFixed(1)} s after choosing Survival` : 'NO WAVE within a minute');
		await wait(2500);
		await picture('1_first_wave');
		if (URL_.includes('wave=')) for (const s of [2, 3, 4]) { // (?wave=6 on localhost: it begins with that one)
			await wait(1700);
			await picture(`${s}_it_goes_on`);
		}
	}
	if (what === 'again') {
		await start(URL_);
		await survival();
		await wait(3500);
		await key('Escape', 'Escape', 27);
		await press(...row(1, 3));
		await picture('1_asks');
		await press(...row(1, 3));
		await wait(3500);
		const strike = async (name) => {
			await send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'j', code: 'KeyJ', windowsVirtualKeyCode: 74 });
			await wait(130);
			await picture(name);
			await send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'j', code: 'KeyJ', windowsVirtualKeyCode: 74 });
			await wait(1500);
		};
		await strike('2_strike_second_run');
		await key('Escape', 'Escape', 27);
		await press(...row(2, 3));
		await press(...row(2, 3));
		await wait(2500);
		await picture('3_main_menu');
		await newGame();
		await wait(2500);
		await strike('4_strike_in_the_village');
	}
	if (what === 'full') {
		await start(URL_);
		await press(...word(2, 4));                          // Leaderboard
		await wait(500);
		await picture('0_board');
		if (PHONE) await press(W - 0.12 * H, H * 0.915);
		else await key('Escape', 'Escape', 27);
		await press(...word(3, 4));                          // Settings
		await picture('1_settings');
		for (const now of ['on', 'off']) {
			await press(...row(2, PHONE ? 5 : 4));
			await wait(700);
			console.log(`pressed: the page says "${await js("LofiLoader.full()")}" (should be ${now}), really full: ${await js('!!document.fullscreenElement')}`);
			await picture(`2_${now}`);
		}
	}
	if (what === 'pad') {
		const [A, B, DOWN, START] = [0, 1, 13, 9];
		const ears = async (label) => console.log(`${label}: ${await js('LofiMusic.state()', false)} | heard at ${await js('LofiMusic.listen()', false)} dB | effects loaded: ${await js('JSON.parse(LofiSound.state()).loaded', false)}`);
		await start(URL_, true);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await wait(3500);
		await ears('in the menu, by controller alone');
		await picture('0_menu');
		await hit(DOWN);
		await hit(DOWN);
		await hit(DOWN);
		await hit(A);
		await picture('1_settings_by_A');
		await hit(B);
		for (let i = 0; i < 3; i += 1) await hit(12);         // up again to New Game
		await hit(A);
		await wait(4500);
		if (JSON.parse(await js('LofiMusic.state()', false)).want === 'story') { // the old yeti's story: he can be heard, A goes on, B goes into the game
			await ears('the opening');
			await picture('2_opening');
			await hit(A);
			await wait(1500);
			await ears('A: the next picture');
			const was = await lines();
			await hit(B);
			for (let i = 0; i < 30 && (await lines()) === was; i += 1) await wait(150);
			if ((await lines()) > was) {                         // the chief calls him: A goes through it
				await wait(300);
				await picture('2_the_chief_calls');
				for (let i = 0; i < 2 * VILLAGE.wakes.length; i += 1) await hit(A);
				console.log(`the chief: ${(await lines()) - was} of ${VILLAGE.wakes.length} lines`);
			}
			await wait(700);
		}
		await ears('in the village');
		await picture('2_new_game_by_A');
		await hit(START);
		await hit(DOWN);
		await hit(A);
		await picture('3_saved_by_A');
		await hit(B);
		await wait(300);
		await picture('4_back_by_B');
	}
	if (what === 'pane') {                                    // the browser pane of the Claude app: silent until a click or a key, whatever the controller does
		const UA = `${await js('navigator.userAgent', false)}`.replace('HeadlessChrome', 'Chrome').replace('Chrome/', 'Claude/20.1351.0 Chrome/');
		const says = () => js("(() => { const l = document.getElementById('load'); return l && !l.classList.contains('gone') ? `${l.className}: ${document.getElementById('load-text').textContent}` : 'the menu'; })()", false);
		const load = async () => {
			await send('Page.navigate', { url: URL_ });
			await wait(300);
			while (!/^ready|menu/.test(await says()) || (await js("document.readyState !== 'complete' || !window.LofiLoader", false))) await wait(150);
			await wait(300);
			await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		};
		const wrong = [];
		const must = async (when, want) => {
			const is = await says();
			console.log(`${want.test(is) ? 'ok  ' : 'NOT '} ${when}: ${is}`);
			if (!want.test(is)) wrong.push(when);
		};
		await load();
		await hit(0);
		await must('any other browser, controller alone', /the menu/);
		await send('Emulation.setUserAgentOverride', { userAgent: UA });
		await load();
		await must('the pane, loaded', /Press any key/);
		await hit(0);
		await must('the pane, first press of the controller', /Click or press a key once for the sound/);
		await picture('1_asks_for_a_click');
		await hit(0);
		await must('the pane, second press of the controller', /the menu/);
		await load();
		await hit(0);
		await must('loaded again, still no click', /Click or press a key once for the sound/);
		await press(W / 2, H / 2);
		await must('the pane, one click', /the menu/);
		await wait(2500);
		console.log(`heard: ${await js('LofiMusic.state()', false)} at ${await js('LofiMusic.listen()', false)} dB`);
		await picture('2_after_the_click');
		await load();
		await hit(0);
		await must('loaded again in the same tab, controller alone', /the menu/);
		console.log(wrong.length ? `WRONG: ${wrong.join(' | ')}` : 'all as it should be');
	}
	if (what === 'spar') {
		const [A, X, Y] = [0, 2, 3];
		await start(`${URL_}?at=3720,-190&hour=12`);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await here('late_spar.pck');                          // his drawings are only fetched now that Lofi is near him
		await wait(3500);
		await picture('1_prompt');
		await hit(Y);
		await wait(900);
		await picture('2_words');
		for (let i = 0; i < 6; i += 1) await hit(A);
		await js('window.__f.length = 0');
		await wait(1900);
		await picture('3_bout');
		for (let i = 0; i < 10; i += 1) await hit(X, 60);
		await picture('4_strikes');
		const f = await js('window.__f.slice(1)');
		const gaps = f.slice(1).map((x, i) => x[0] - f[i][0]).sort((a, b) => a - b);
		console.log(`in the bout: ${(f.length / ((f[f.length - 1][0] - f[0][0]) / 1000)).toFixed(0)} frames a second, half of them under ${gaps[Math.floor(gaps.length / 2)].toFixed(0)} ms, the longest ${gaps.slice(-3).map((g) => g.toFixed(0)).join(', ')} ms | effects ${await js('LofiSound.state()', false)}`);
		await wait(4000);
		await picture('5_later');
	}
	if (what === 'cost') {                                    // --at=6900,1150: what the page's processor time goes into while he stands there (V8's own profiler)
		await start(`${URL_}?at=${opt('at', '6900,1150')}&hour=12`);
		await wait(6000);
		await js('for (const k in __ask) __ask[k] = { n: 0, ms: 0, stack: "" }; window.__f.length = 0; 1', false);
		await wait(4000);
		const [ask, n] = await js('[__ask, window.__f.length]', false);
		for (const [k, o] of Object.entries(ask).filter(([, o]) => o.n).sort((a, b) => b[1].ms - a[1].ms)) console.log(`${k}: ${(o.n / n).toFixed(1)} times a frame, ${(o.ms / n).toFixed(2)} ms a frame | ${o.stack.slice(0, 420)}`);
		await frames('frames', 4);
		await send('Profiler.enable');
		await send('Profiler.setSamplingInterval', { interval: 200 });
		await send('Profiler.start');
		await wait(5000);
		const { profile } = await send('Profiler.stop');
		const self = new Map();
		const step = (profile.endTime - profile.startTime) / profile.samples.length;
		const by = new Map(profile.nodes.map((n) => [n.id, n]));
		for (const id of profile.samples) {
			const c = by.get(id).callFrame;
			const k = `${c.functionName || '(no name)'} ${c.url.split('/').pop().split('?')[0]}`;
			self.set(k, (self.get(k) || 0) + step / 1000);
		}
		const all = [...self.values()].reduce((a, b) => a + b, 0);
		for (const [k, v] of [...self].sort((a, b) => b[1] - a[1]).slice(0, Number(opt('top', 34)))) console.log(`${((v / all) * 100).toFixed(1).padStart(5)}%  ${k}`);
	}
	if (what === 'door') {
		const where = () => js("location.search + ' ' + (document.getElementById('load') ? document.getElementById('load').className : 'away') + ' ' + !!(document.getElementById('load-judge') && !document.getElementById('load-judge').hidden) + ' ' + (window.LofiLoader ? LofiLoader.door : '-')", false).catch(() => '');
		const till = async (yes, most = 60000) => { for (const t = Date.now(); Date.now() - t < most; await wait(150)) if (yes((await where()) || '')) return true; return false; };
		// after the judges' own loading screen their page comes up over the menu
		const arrives = async (how, name) => {
			const t = Date.now();
			const over = await till((s) => s.startsWith('?judge') && / true /.test(s), 8000);
			await wait(500);
			await picture(`${name}_loading`);
			const there = over && (await till((s) => s.startsWith('?judge') && /ready|gone|away/.test(s)));
			if (/ready/.test((await where()) || '')) { if (BYPAD) await hit(0); else await press(W / 2, H / 2); }
			await wait(2200);
			await picture(`${name}_page`);
			console.log(there ? `${how}: the judges' link after ${((Date.now() - t) / 1000).toFixed(1)} s` : `${how}: IT DID NOT LEAD THERE (${await where()})`);
		};
		await start(URL_, BYPAD);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await wait(500);
		await picture('1_menu');
		console.log('the menu has the line:', await js('LofiLoader.door', false));
		if (PHONE) await press(...word(5, 6));                 // New Game, Survival, Leaderboard, Sign in, Settings, For judges
		else if (BYPAD) { await hit(12); await picture('2_chosen'); await hit(0); }
		else { await key('ArrowUp', 'ArrowUp', 38); await wait(250); await picture('2_chosen'); await key('Enter', 'Enter', 13); }
		await arrives('the line in the menu', '3');
		const plate = async () => JSON.parse(await js("(() => { const r = document.getElementById('load-judges')?.getBoundingClientRect(); return JSON.stringify(r && r.width ? [r.x + r.width / 2, r.y + r.height / 2, r.width, r.height] : null); })()", false));
		for (const [how, name, soon] of [['the plate while it loads', '4', true], ['the plate when it waits for a press', '5', false]]) {
			await send('Page.navigate', { url: 'about:blank' });
			await wait(300);
			await send('Page.navigate', { url: URL_ });
			let at = null;
			for (let i = 0; i < 100 && !at; i += 1) { await wait(60); at = await plate().catch(() => null); }
			if (!soon) { await till((s) => /ready/.test(s)); await wait(300); }
			await picture(`${name}_plate`);
			if (!at) { console.log(`${how}: NO PLATE`); continue; }
			await press(at[0], at[1]);
			await arrives(`${how} (${at[2].toFixed(0)} x ${at[3].toFixed(0)} px)`, name);
		}
	}
	if (what === 'judge') {
		const STOPS = ['mammoth', 'canyon', 'hunt', 'map', 'story', 'board'];
		const NEEDS = { mammoth: ['late_arena.pck', 'late_mammoth.pck', 'late_band.pck'], canyon: ['late_arena.pck', 'late_wolves.pck'], hunt: ['late_road.pck', 'late_open.pck', 'late_wolves.pck'], map: ['late_road.pck', 'late_open.pck', 'late_villagers.pck'], story: ['late_story.pck', 'late_villagers.pck'], board: [] };
		const song = async () => JSON.parse(await js('LofiMusic.state()', false)).want;
		// a line of the page (its block is centred on the height, 47 px from line to line)
		const go = async (id) => {
			const i = STOPS.indexOf(id);
			if (PHONE) return press(...row(i, STOPS.length));
			if (BYPAD) {
				for (let n = 0; n < STOPS.length; n += 1) await hit(12, 40); // up to the first line ...
				for (let n = 0; n < STOPS.length; n += 1) await hit(12, 40);
			}
			return press(...row(i, STOPS.length));
		};
		const choose = async (id, on) => {
			let at = on; // which line it points to
			const i = STOPS.indexOf(id);
			while (!PHONE && at !== i) {
				if (BYPAD) await hit(13, 60);
				else await key('ArrowDown', 'ArrowDown', 40);
				at = (at + 1) % STOPS.length;
			}
			if (PHONE) await go(id);
			else if (BYPAD) await hit(0);
			else await key('Enter', 'Enter', 13);
		};
		const early = setTimeout(() => picture('0_loading').catch(() => {}), Number(opt('early', 1200)));
		await start(`${URL_}${URL_.includes('?') ? '&' : '?'}judge`, BYPAD);
		clearTimeout(early);
		if (BYPAD) await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await wait(600);
		await picture('1_page');
		if (!PHONE) {
			if (BYPAD) await hit(5);
			else await key('e', 'KeyE', 69);
			await picture('2_controls');
			if (BYPAD) await hit(4);
			else await key('q', 'KeyQ', 81);
		}
		let on = 0;
		for (const id of opt('stops', STOPS.join(',')).split(',')) {
			const t = Date.now();
			const was = await js(`Math.round(100 * LofiLoader.part(${JSON.stringify(NEEDS[id])}))`, false);
			await choose(id, on);
			on = (STOPS.indexOf(id) + 1) % STOPS.length;
			if (NEEDS[id].length && was < 100) await picture(`${id}_waits`);
			const sung = { mammoth: 'boss', canyon: 'fight', hunt: '', map: 'explore', story: 'story', board: 'title' }[id];
			let files = 0; // when all of them were there
			for (let i = 0; i < 400; i += 1) {
				const here = NEEDS[id].length ? await js(`LofiLoader.part(${JSON.stringify(NEEDS[id])}) >= 1`, false) : true;
				if (here) files ||= Date.now();
				if (here && (!sung || String(await song()).startsWith(sung))) break;
				await wait(150);
			}
			console.log(`${id}: ${was}% of its files were here, all of them after ${((files - t) / 1000).toFixed(1)} s, it began after ${((Date.now() - t) / 1000).toFixed(1)} s (music: ${await song()})`);
			if (opt('golem', '') && ['canyon', 'hunt', 'map'].includes(id)) { // --golem=60: he calls his golem, as soon as he can within so many seconds
				const t1 = Date.now();
				let there = false;
				while (!there && Date.now() - t1 < Number(opt('golem', '')) * 1000) {
					if (PHONE) await press(W - (264 * H) / 720, H - (474 * H) / 720);
					else await key('g', 'KeyG', 71);
					await wait(500);
					there = (await js('JSON.parse(LofiSound.state()).heard.golem_rise || 0')) > 0;
				}
				console.log(there ? `  his golem comes ${((Date.now() - t1) / 1000).toFixed(1)} s after the first press` : "  HIS GOLEM DIDN'T COME");
			}
			for (let i = 1; i <= Number(opt('looks', 3)); i += 1) {
				await wait(Number(opt('every', 2500)));
				await picture(`${id}_${i}`);
			}
			if (id === 'board') {
				if (BYPAD) await hit(1);
				else if (PHONE) await press(W - 60 * (H / 720), H - 62 * (H / 720));
				else await key('Escape', 'Escape', 27);
				await wait(900);
				await picture('board_back');
				continue;
			}
			if (id === 'story') break; // (his own game begins: that is what the other checks are for)
			// back: the game's menu, its last line, which asks once more in a run. A phone has its own buttons for all of it (a key would tell the game that there is a keyboard)
			const u = H / 720, inRun = ['canyon', 'hunt'].includes(id);
			if (id === 'mammoth') { // out of the scene first
				if (BYPAD) await hit(1);
				else if (PHONE) await press(W - 71 * u, 48 * u);
				else await key('Escape', 'Escape', 27);
				await wait(2500);
				await picture('mammoth_fight');
			}
			if (BYPAD) await hit(9);
			else if (PHONE) await press(W - 177 * u, 52 * u);
			else await key('Escape', 'Escape', 27);
			await wait(500);
			await picture(`${id}_menu`);
			if (BYPAD) await hit(12);
			else if (!PHONE) await key('ArrowUp', 'ArrowUp', 38);
			for (let i = 0; i < (inRun ? 2 : 1); i += 1) await (BYPAD ? hit(0) : PHONE ? press(...row(inRun ? 2 : 1, inRun ? 3 : 2)) : key('Enter', 'Enter', 13));
			await wait(3500);
			await picture(`${id}_back`);
		}
	}
	if (what === 'boss') {
		const push = (x, y) => js(`__pad.axes[0] = ${x}; __pad.axes[1] = ${y}; __pad.timestamp = performance.now(); 1`, false);
		const song = async () => JSON.parse(await js('LofiMusic.state()', false));
		const tell = async (label) => {
			const f = await js('window.__f.slice(1)');
			const gaps = f.slice(1).map((x, i) => x[0] - f[i][0]).sort((a, b) => a - b);
			console.log(`${label}: ${(f.length / ((f[f.length - 1][0] - f[0][0]) / 1000)).toFixed(0)} frames a second, half of them under ${gaps[Math.floor(gaps.length / 2)].toFixed(0)} ms, 95 of 100 under ${gaps[Math.floor(gaps.length * 0.95)].toFixed(0)} ms, the longest ${gaps.slice(-4).map((g) => g.toFixed(0)).join(', ')} ms`);
		};
		await start(`${URL_}${URL_.includes('?') ? '&' : '?'}at=18214,-4572&hour=12`);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		for (const f of ['late_open.pck', 'late_arena.pck', 'late_mammoth.pck', 'late_band.pck']) await here(f);
		await js('window.__f.length = 0');
		await wait(5000);                                     // the drawings are unpacked, a page every few frames
		await tell('while the drawings are unpacked');
		await picture('1_cleft');
		const t = Date.now();
		for (let i = 0; i < 40; i += 1) {                    // "Go in"; as long as something is still loading it says so (the drawings are unpacked a few in each picture, so a slow engine needs long)
			await hit(3);
			await wait(1400);
			if ((await song()).want === 'boss') break;
		}
		console.log(`in after ${((Date.now() - t) / 1000).toFixed(1)} s, the music: ${JSON.stringify(await song()).slice(0, 160)}`);
		await js('window.__f.length = 0');
		await wait(900);
		await picture('2_scene');
		await wait(2100);
		await picture('3_scene');
		await wait(2300);
		await picture('4_scene');
		await wait(2300);
		await picture('5_scene');
		await wait(4200);
		await tell('the scene');
		await picture('6_fight');
		await js('window.__f.length = 0');
		const until = Date.now() + Number(opt('fight', 25)) * 1000;
		for (let i = 0; Date.now() < until; i += 1) {        // round it, striking
			await push(Math.cos(i * 0.9), Math.sin(i * 0.9));
			await hit(2, 60);
			if (i % 14 === 13) await picture(`7_fight_${(i + 1) / 14}`);
			if (URL_.includes('weak=1') && i % 3 === 2 && (await song()).want !== 'boss') break;      // (it is down: from here on nothing may be pressed)
		}
		await push(0, 0);
		await tell('the fight');
		await picture('8_later');
		if (URL_.includes('weak=1')) {                       // one blow was enough: it lies there, and then the last page
			for (let i = 0; i < 80 && (await song()).want !== 'title'; i += 1) await wait(250);
			await wait(3500);
			await picture('9_last_page');
			await hit(0);
			await wait(3000);
			await picture('10_main_menu');
		}
	}
	if (what === 'ice') {
		const push = async (x, y, ms) => {
			await js(`__pad.axes[0] = ${x}; __pad.axes[1] = ${y}; __pad.timestamp = performance.now(); 1`, false);
			await wait(ms);
		};
		await start(`${URL_}?at=15840,905&hour=12`);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1", false);
		await here('late_open.pck');
		await wait(5000);                                     // the land and the ice come into the picture
		await push(-1, 0, 1100);
		await push(0, 0, 60);
		await picture('1_on_the_ice');
		await push(1, 0, 1050);
		await push(0, 0, 500);
		await picture('2_prompt');
		await js('window.__f.length = 0');
		await hit(3, 80);
		await wait(250);
		await picture('3_slam');
		await wait(1300);
		await picture('4_breaking');
		await wait(3000);
		await picture('5_open_water');
		const f = await js('window.__f.slice(1)');
		const gaps = f.slice(1).map((x, i) => x[0] - f[i][0]).sort((a, b) => a - b);
		console.log(`while it breaks: ${(f.length / ((f[f.length - 1][0] - f[0][0]) / 1000)).toFixed(0)} frames a second, the longest ${gaps.slice(-3).map((g) => g.toFixed(0)).join(', ')} ms | heard ${JSON.stringify(JSON.parse(await js('LofiSound.state()', false)).heard)}`);
	}
	if (what === 'roll') {
		for (const [name, k, code, vk] of [['roll', ' ', 'Space', 32], ['flash', 'q', 'KeyQ', 81]]) {
			await start(`${URL_}?at=5450,1700`);
			await wait(1200);
			await send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
			await wait(500);
			await picture(`${name}_1`);
			await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk });
			await wait(550);
			await picture(`${name}_2`);
			await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk });
			await send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		}
	}
	if (what === 'music') {
		const song = async (label) => {
			const s = JSON.parse(await js('LofiMusic.state()'));
			console.log(`${label.padEnd(34)} ${JSON.stringify(s)} ${s.now ? `${await js('LofiMusic.listen()')} dB` : ''}`);
			return s;
		};
		const until = async (label, name, seconds) => {
			for (let i = 0; i < seconds * 4; i += 1) {
				if (JSON.parse(await js('LofiMusic.state()')).now === name) break;
				await wait(250);
			}
			await wait(1200);
			const s = await song(label);
			if (s.now !== name) console.log(`   !! should be "${name}"`);
		};
		await start(URL_);
		await song('main menu, nothing touched yet');
		await press(60, 60);
		await until('main menu, after a click', 'title', 8);
		await press(...word(3, 4));                          // Settings
		await picture('1_settings');
		await press(...row(1, 4));                           // Music
		await picture('2_a_step_quieter');
		await song('one step quieter');
		for (let i = 0; i < 5; i += 1) await press(...row(1, 4));
		await song('all the way round');
		await key('Escape', 'Escape', 27);
		await newGame();                          // New Game
		await until('the village', 'village', 8);
		await key('Escape', 'Escape', 27);
		await wait(2500);
		await song('its menu open (softer)');
		await key('Escape', 'Escape', 27);
		await start(`${URL_}?at=6650,1150`);
		await key('w', 'KeyW', 87);
		await until('on the road', 'explore', 8);
		await send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		await until('the wolves have seen him', 'fight', 12);
		await picture('3_wolves');
		await send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		await until('he is down (silence), or they are', JSON.parse(await js('LofiMusic.state()')).want === 'fight' ? '' : 'explore', 45);
		await picture('4_after');
		await start(`${URL_}?at=6300,1150`);
		await key('w', 'KeyW', 87);
		await until('on the road again', 'explore', 8);
		const first = JSON.parse(await js('LofiMusic.state()')).song;
		await js('LofiMusic.skip(14); 1');
		for (let i = 0; i < 5; i += 1) {
			await wait(3500);
			await song(i ? '  ' : 'the end of the song comes near');
		}
		const then = JSON.parse(await js('LofiMusic.state()')).song;
		console.log(then === first ? '   !! the next song did not come' : `one song gave way to the next: ${first} to ${then}`);
	}
	if (what === 'sound') {
		const say = async (label) => console.log(`${label.padEnd(26)} ${await js('LofiSound.state()')}`);
		await start(URL_);
		await press(60, 60);
		await wait(2500);
		for (const dir of [['ArrowDown', 40], ['ArrowUp', 38]]) await key(dir[0], dir[0], dir[1]);
		await say('main menu');
		await newGame();                          // New Game
		await wait(1500);
		await send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		await wait(1500);
		await send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		await say('running in the village');
		await key('Escape', 'Escape', 27);
		await picture('1_menu');
		await key('Escape', 'Escape', 27);
		await start(`${URL_}?at=6650,1150`);
		await key('w', 'KeyW', 87);
		await wait(2500);
		await send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		await wait(3500);
		await send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'd', code: 'KeyD', windowsVirtualKeyCode: 68 });
		for (let i = 0; i < 26; i += 1) await key('j', 'KeyJ', 74);
		await say('with the wolves');
		await frames('and the frames meanwhile', 4);
		await js("LofiSound.play('slam'); LofiMusic.dip(0.4, 0.5); 1");
		await say('after it');
	}
	if (what === 'story') {
		await start(URL_);
		await press(PHONE ? W / 2 : 60, PHONE ? H - 12 : 60);                          // (on phones the corner is the "Full screen" button)
		await wait(1500);
		await press(...word(0, 4));                          // New Game
		const t0 = Date.now();
		const now = () => ((Date.now() - t0) / 1000).toFixed(1).padStart(5);
		const tune = async () => { const m = JSON.parse(await js('LofiMusic.state()')); return `${m.song || '-'} at ${m.at} s, ${m.under} dB`; }; // where the song is, and how far it has stepped back for him
		for (const at of (opt('at', '2.5,7,10,21,23,36')).split(',')) {
			await wait(Math.max(0, +at * 1000 - (Date.now() - t0)));
			const heard = await js('LofiMusic.listen(300)');
			console.log(`${now()} s  music ${await tune()}  sound ${JSON.stringify(heard)} dB  ${JSON.stringify(Object.fromEntries(Object.entries(JSON.parse(await js('LofiSound.state()'))).filter(([k]) => ['telling', 'heard'].includes(k))))}`);
			await picture(`story_${at}`);
		}
		await frames('frames in the opening', 2);
		await key(' ', 'Space', 32);
		await wait(1700);
		console.log(`${now()} s  after a press: music ${await tune()}  ${JSON.stringify(JSON.parse(await js('LofiSound.state()')).heard)}`);
		await picture('story_next');
		await key('Escape', 'Escape', 27);
		await wait(2600);
		console.log(`${now()} s  after Skip: music ${JSON.parse(await js('LofiMusic.state()')).song}  ${await js('LofiSound.state()')}`);
		await picture('story_game');
	}
	if (what === 'look') {
		for (const [i, spot] of opt('spots', '1500,1700,23').split(';').entries()) {
			const [x, y, hour, weather] = spot.split(',');
			await start(`${URL_}?at=${x},${y}&hour=${hour}${weather ? `&weather=${weather}` : ''}`);
			await key('w', 'KeyW', 87);
			await wait(weather ? 7000 : 1200);
			await picture(`${i}_${x}_${y}_${hour}${weather || ''}`);
			if (i === 0) await frames('frames', 2);
		}
	}
	if (what === 'still') {                                  // whatever the address shows: after --after=6000 ms a picture every --every=1500 ms, --shots=8 of them
		await start(URL_);
		await wait(Number(opt('after', 6000)));
		for (let i = 0; i < Number(opt('shots', 8)); i += 1) {
			await picture(String(i).padStart(2, '0'));
			await wait(Number(opt('every', 1500)));
		}
	}
	if (what === 'watch') {                                  // --at=5080,1560: a picture every half second, --shots=16 of them (somebody who runs away)
		await start(`${URL_}?at=${opt('at', '5080,1560')}&hour=${opt('hour', '12')}`);
		for (let i = 0; i < Number(opt('shots', 16)); i += 1) {
			await picture(String(i).padStart(2, '0'));
			await wait(Number(opt('every', 400)));
		}
	}
	if (what === 'first') {
		await start(URL_);
		await newGame();                          // New Game
		await wait(2600);
		await picture('1_begin');
		const run = async (k, code, vk, ms) => {
			await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk });
			await wait(ms);
			await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk });
		};
		await run('d', 'KeyD', 68, 1700);
		await wait(900);
		await picture('2_the_way');
		await start(`${URL_}?at=3380,190&told=called`);
		await run('d', 'KeyD', 68, 120);
		await wait(1500);
		await picture('3_the_dummy');
		for (let i = 0; i < 16; i += 1) await run('j', 'KeyJ', 74, 90);
		await wait(1500);
		await picture('4_after_it');
		await start(`${URL_}?at=6900,1150`);
		await run('d', 'KeyD', 68, 1200);
		await wait(500);
		await picture('5_the_wolf');
	}
	if (what === 'soak') {
		// the engine's memory: whichever WebAssembly memory it makes or brings
		await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => { const M = WebAssembly.Memory; window.__mem = []; WebAssembly.Memory = function (d) { const m = new M(d); __mem.push(m); return m; }; WebAssembly.Memory.prototype = M.prototype;
			const I = WebAssembly.instantiate; WebAssembly.instantiate = async (...a) => { const r = await I(...a); const e = (r.instance || r).exports; for (const k in e) if (e[k] instanceof M) __mem.push(e[k]); return r; };
			const S = WebAssembly.instantiateStreaming; WebAssembly.instantiateStreaming = async (...a) => { const r = await S(...a); for (const k in r.instance.exports) if (r.instance.exports[k] instanceof M) __mem.push(r.instance.exports[k]); return r; };
			window.__lost = 0; addEventListener('webglcontextlost', () => { __lost += 1; }, true); window.__errors = 0; const E = console.error.bind(console); console.error = (...a) => { __errors += 1; E(...a); }; })()` });
		await start(URL_);
		await js("{ const e = new Event('gamepadconnected'); e.gamepad = __pad; window.dispatchEvent(e); } 1");
		await survival();                                    // from there the robot plays
		const began = Date.now();
		const minutes = Number(opt('minutes', 5));
		let was = -1;
		let still = 0;
		let shown = 0;
		while (Date.now() - began < minutes * 60000) {
			await wait(5000);
			const look = js("({ ...(window.__soak || {}), ticks: __f.length ? __f[__f.length - 1][0] : 0, mem: Math.round(Math.max(0, ...__mem.map((m) => m.buffer.byteLength)) / 1e6), heap: Math.round(performance.memory.usedJSHeapSize / 1e6), lost: __lost, errors: __errors })");
			const s = await Promise.race([look, wait(12000).then(() => null)]);
			if (!s) {
				console.log(`!! the page has not answered for 12 s, ${Math.round((Date.now() - began) / 1000)} s into the fight: it is stuck in a loop`);
				await send('Debugger.enable').catch(() => {});
				break;
			}
			still = s.frames === was ? still + 1 : 0;
			was = s.frames;
			if (still === 3 || Date.now() - began > shown + 30000) {
				shown = Date.now() - began;
				await js('window.__f.length > 1200 && window.__f.splice(0, __f.length - 1200); 1');
				const f = await js('window.__f.slice(-600)');
				const work = f.map((x) => x[1]).sort((a, b) => a - b);
				console.log(`${still === 3 ? `!! STOPPED while "${s.doing}"${s.paused ? ', paused' : ''}, time scale ${s.scale}: ` : ''}${Math.round(shown / 1000)} s: wave ${s.wave}, ${s.kills} beaten, ${s.alive} alive, frame ${s.frames}, work p50 ${work[Math.floor(work.length / 2)]?.toFixed(1)} worst ${work[work.length - 1]?.toFixed(0)} ms | engine ${s.mem} MB, page ${s.heap} MB, pictures ${Math.round((s.video || 0) / 1e6)} MB, nodes ${s.nodes}, objects ${s.objects} | errors ${s.errors}, graphics lost ${s.lost}${s.bad?.length ? ` | ${s.bad.join(' ; ')}` : ''}`);
				if (still === 3) {
					await picture('stopped');
					break;
				}
			}
			if (args.includes('--hide') && Math.random() < 0.12) {
				const { windowId } = await send('Browser.getWindowForTarget', { targetId }).catch(() => ({}));
				if (windowId) {
					await send('Browser.setWindowBounds', { windowId, bounds: { windowState: 'minimized' } });
					await wait(2500);
					await send('Browser.setWindowBounds', { windowId, bounds: { windowState: 'normal' } });
				}
			}
		}
		await picture('end').catch(() => {});
	}
	if (what === 'boot') {
		const t0 = Date.now();
		await start(URL_);
		const s = said.filter((x) => x[0] >= t0);
		const name = (x) => x.replace(/ remapped.*/, '').replace('res://', '').slice(0, 110);
		const kinds = {};
		let last = s.length ? s[0][0] : 0;
		const gaps = [];
		for (const [t, m] of s) {
			const d = t - last;
			const k = m.startsWith('BasisU') || /ctex|\.png|\.webp/.test(m) ? 'pictures' : /\.gd\b/.test(m) ? 'scripts' : /\.tscn|\.scn/.test(m) ? 'scenes' : /shader/i.test(m) ? 'shaders' : 'other';
			kinds[k] = (kinds[k] || 0) + d;
			gaps.push([d, t - t0, m]);
			last = t;
		}
		console.log(`the game's first word after ${((s[0]?.[0] - t0) / 1000).toFixed(1)} s, its last before the menu after ${((last - t0) / 1000).toFixed(1)} s, ${s.length} lines`);
		if (args.includes('--shaders')) {
			const sh = await js("__sh.map((c) => ({ ms: c.ms, at: c.at, by: c.by, v: c.v.length, f: c.f.length, head: (c.v + c.f).replace(/#version.*|precision .*|#extension.*/g, '').match(/#define [A-Z_0-9]+/g)?.slice(0, 14).join(' ').replaceAll('#define ', '') })).sort((a, b) => b.ms - a.ms)");
			console.log(`${sh.length} shader programs, ${(sh.reduce((n, c) => n + c.ms, 0) / 1000).toFixed(1)} s in all; other calls: ${await js("Object.entries(__other).filter((x) => x[1] > 20).map(([k, v]) => k + ' ' + v.toFixed(0) + ' ms').join(', ')")}`);
			for (const c of sh.slice(0, 16)) console.log(`  ${c.ms.toFixed(0).padStart(5)} ms  ${Object.entries(c.by).filter((x) => x[1] > 3).map(([k, v]) => `${k} ${v.toFixed(0)}`).join(' ')}  (${c.v} + ${c.f} letters) ${c.head}`);
		}
		if (args.includes('--all')) for (const [t, m] of s) console.log(`${((t - t0) / 1000).toFixed(2)} ${name(m)}`);
		console.log(`between the lines: ${Object.entries(kinds).map(([k, v]) => `${k} ${(v / 1000).toFixed(1)} s`).join(', ')}; unpacking sheets ${(s.filter((x) => x[1].startsWith('BasisU')).reduce((n, x) => n + Number((x[1].match(/took (\d+)/) || [0, 0])[1]), 0) / 1000).toFixed(1)} s`);
		for (const [d, t, m] of gaps.sort((a, b) => b[0] - a[0]).slice(0, Number(opt('lines', 24)))) console.log(`  ${d.toFixed(0).padStart(5)} ms until ${(t / 1000).toFixed(2)} s: ${name(m)}`);
	}
	if (what === 'land') {
		await start(`${URL_}?at=${opt('from', '10700,-250')}`);
		await wait(2500);
		const hold = async (names, ms) => {
			const K = { w: ['w', 'KeyW', 87], a: ['a', 'KeyA', 65], s: ['s', 'KeyS', 83], d: ['d', 'KeyD', 68], shift: ['Shift', 'ShiftLeft', 16] };
			for (const n of names) await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: K[n][0], code: K[n][1], windowsVirtualKeyCode: K[n][2] });
			await wait(ms);
			for (const n of names) await send('Input.dispatchKeyEvent', { type: 'keyUp', key: K[n][0], code: K[n][1], windowsVirtualKeyCode: K[n][2] });
		};
		await js('window.__f.length = 0; window.__sh && (__sh.length = 0, __other = {})');
		for (const leg of opt('way', 'd:1500,wd:1800,d:1500,wd:1500,d:2000,sd:1200,d:2500').split(',')) await hold([...leg.split(':')[0], 'shift'], Number(leg.split(':')[1]));
		const f = await js('window.__f.slice(1)');
		const gaps = f.slice(1).map((x, i) => [x[0] - f[i][0], f[i][1], (x[0] - f[0][0]) / 1000]);
		const long = gaps.filter((g) => g[0] > 40);
		console.log(`${(f.length / ((f[f.length - 1][0] - f[0][0]) / 1000)).toFixed(0)} frames a second over ${((f[f.length - 1][0] - f[0][0]) / 1000).toFixed(0)} s | ${long.length} frames longer than 40 ms${long.length ? ': ' + long.map((g) => `${g[0].toFixed(0)} ms at ${g[2].toFixed(1)} s`).join(', ') : ''}`);
		if (args.includes('--shaders')) console.log(`in that time: ${await js("[`${__sh.length} new shader programs ${__sh.reduce((n, c) => n + c.ms, 0).toFixed(0)} ms`, ...Object.entries(__other).filter((x) => x[1] > 5).map(([k, v]) => k + ' ' + v.toFixed(0) + ' ms')].join(', ')")}`);
		const from = (await js('performance.timeOrigin')) + f[0][0];
		for (const g of long.filter((x) => x[0] > Number(opt('over', 60)))) {
			const end = from + g[2] * 1000;
			const in_it = said.filter((s) => s[0] > end - g[0] - 2 && s[0] <= end + g[1] + 2).map((s) => s[1]);
			const files = in_it.filter((s) => s.startsWith('Completed load')).map((s) => s.replace(/.*remapped '([^']*)'.*/, '$1').replace('res://art/', ''));
			const basis = in_it.filter((s) => s.startsWith('BasisU')).reduce((n, s) => n + Number((s.match(/took (\d+)/) || [0, 0])[1]), 0);
			console.log(`  ${g[2].toFixed(1)} s: ${g[0].toFixed(0)} ms (the game's own work before it ${g[1].toFixed(0)})${basis ? `, unpacking sheets ${basis} ms` : ''}: ${files.slice(0, 9).join(' ')}${files.length > 9 ? ` and ${files.length - 9} more` : ''} ${in_it.filter((s) => s.startsWith('LAND')).join(' ')}`);
		}
		await picture('there');
	}
	if (what === 'tornado') {
		await start(`${URL_}?at=6900,1150&hour=${opt('hour', '12')}&level=${opt('level', '8')}&own=vine,tornado`);
		await wait(2500);
		await frames('before it', 3);
		if (PHONE) await press(W - 81, 154); // (its button, where it stands on a phone of this size)
		else await key('t', 'KeyT', 84);
		const spins = frames('while it spins', 7);
		for (let i = 1; i <= 4; i += 1) {
			await wait(1300);
			await picture(String(i));
		}
		await spins;
		await frames('afterwards', 3);
	}
	if (what === 'golem') {
		// Lofi calls his golem among the wolves in the forest: does he come, are his drawings and his sounds here, how long does a frame take? (--url of a build with him in it)
		await start(`${URL_}?${opt('wave', '') ? `wave=${opt('wave', '')}` : `at=${opt('at', '6900,1150')}`}&hour=${opt('hour', '12')}&level=${opt('level', '8')}&own=vine,tornado,golem${opt('great', '') ? `&great=${opt('great', '')}` : ''}`);
		await wait(2500);
		await frames('before he comes', 3);
		const t0 = Date.now();
		const own = [W - (264 * H) / 720, H - (474 * H) / 720];          // (his button on a phone, and the middle of the left thumb's: touch_layout.gd)
		const thumb = [(190 * H) / 720, H - (175 * H) / 720];
		for (let i = 0; i < Number(opt('calls', 30)); i += 1) {      // (his drawings are a big file of their own, and unpacked page by page)
			if (PHONE) await press(...own);
			else await key('g', 'KeyG', 71);
			await wait(700);
			if ((await js('JSON.parse(LofiSound.state()).heard.golem_rise || 0')) > 0) break;
		}
		const there = (await js('JSON.parse(LofiSound.state()).heard.golem_rise || 0')) > 0;
		console.log(there ? `he comes ${((Date.now() - t0) / 1000).toFixed(1)} s after the first press` : `HE DIDN'T COME in ${((Date.now() - t0) / 1000).toFixed(1)} s`);
		if (opt('way', '')) {                                            // --way=wd:2500,d:1500 : Lofi walks there with him, to where the next enemies are
			const K = { w: ['w', 'KeyW', 87], a: ['a', 'KeyA', 65], s: ['s', 'KeyS', 83], d: ['d', 'KeyD', 68] };
			for (const leg of opt('way', '').split(',')) {
				const names = [...leg.split(':')[0]];
				if (PHONE) {
					const to = names.reduce((a, n) => [a[0] + { a: -1, d: 1 }[n] * 60 || a[0], a[1] + { w: -1, s: 1 }[n] * 60 || a[1]], thumb);
					await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: thumb[0], y: thumb[1], id: 0 }] });
					for (let k = 1; k <= 4; k += 1) await send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: thumb[0] + ((to[0] - thumb[0]) * k) / 4, y: thumb[1] + ((to[1] - thumb[1]) * k) / 4, id: 0 }] });
					await wait(Number(leg.split(':')[1]));
					await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
					continue;
				}
				for (const n of names) await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: K[n][0], code: K[n][1], windowsVirtualKeyCode: K[n][2] });
				await wait(Number(leg.split(':')[1]));
				for (const n of names) await send('Input.dispatchKeyEvent', { type: 'keyUp', key: K[n][0], code: K[n][1], windowsVirtualKeyCode: K[n][2] });
			}
		}
		if (opt('tell', '')) console.log(await js("JSON.stringify(performance.getEntriesByType('resource').filter((r) => /golem|late_/.test(r.name)).map((r) => [r.name.split('/').pop(), Math.round(r.startTime), Math.round(r.duration), r.transferSize]))"));
		const fight = frames('while he fights', 9);
		for (let i = 1; i <= (opt('great', '') ? 9 : 5); i += 1) {      // (--great=3: his great attacks, a picture every 0.9 seconds)
			await wait(opt('great', '') ? 900 : 1700);
			await picture(String(i));
		}
		await fight;
		if (opt('away', '')) {                                           // --away=1: he is sent away with the same button, rests, and is called back; then the menu that says so
			const button = async () => (PHONE ? press(...own) : key('g', 'KeyG', 71));
			await button();
			await wait(3600);
			await picture('away');
			await wait(1500);
			await button();
			await wait(3200);
			await picture('back');
			if (!PHONE) {
				await key('Escape', 'Escape', 27);
				await wait(900);
				await picture('menu');
				for (const page of ['map', 'lofi', 'controls']) {        // (E: the next page; down to his row)
					await key('e', 'KeyE', 69);
					await wait(700);
					if (page === 'map') continue;
					for (let i = 0; i < Number(opt(`down_${page}`, page === 'lofi' ? 10 : 7)); i += 1) await key('ArrowDown', 'ArrowDown', 40);
					await wait(300);
					await picture(page);
				}
			}
		}
		const s = JSON.parse(await js('LofiSound.state()'));
		console.log(`sound files: ${s.loaded}; his sounds asked for: ${Object.entries(s.heard).filter(([k]) => k.startsWith('golem')).map(([k, n]) => `${k} ${n}`).join(', ') || 'none'}`);
	}
	if (what === 'fight') {
		await start(`${URL_}?at=6900,1150`);
		await wait(2500);
		await frames('standing before the wolves', 4);
		await picture('1');
		await js("0");
		for (let i = 0; i < 6; i += 1) {
			await key('j', 'KeyJ', 74);
			await wait(250);
		}
		await frames('in the fight', 8);
		await picture('2');
	}
} catch (err) {
	console.log('STOPPED:', err.message);
}
if (opt('say', '')) console.log(said.filter((x) => x[1].includes(opt('say', ''))).map((x) => `${((x[0] - said[0][0]) / 1000).toFixed(1)} s: ${x[1]}`).slice(0, Number(opt('lines', 60))).join('\n') || `nothing with "${opt('say', '')}" in the console`); // --say=FOX: what the game itself wrote
if (away) console.log(`the player counter was ${await js("fetch('/api/play').then((r) => 'NOT blocked, it answered ' + r.status, () => 'never told')", false)}`); // (a GET counts nobody)
console.log(problems.length ? `console: ${problems.length} messages\n  ${[...first].slice(0, Number(opt('lines', 12))).map(([text, at]) => `${text}${problems.length > first.size ? ` (${problems.filter((p) => p === text).length} times, first after ${at.toFixed(0)} s)` : ''}`).join('\n  ')}` : 'console: clean');
goAway(0);
