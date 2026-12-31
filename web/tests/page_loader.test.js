// The page that brings the game (tools/web/index.loader.js), when the connection is bad: a line that breaks at the same place again and again, sounds that never come, one file that is
// not to be had. Run as a page runs it, with a clock of our own. node --test tests/page_loader.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const CODE = readFileSync(new URL('../../tools/web/index.loader.js', import.meta.url), 'utf8');
const AGENT = {
	android: 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/130.0 Mobile Safari/537.36',
	iphone: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1',
	computer: 'Mozilla/5.0 (X11; Linux x86_64; rv:130.0) Gecko/20100101 Firefox/130.0',
};
const file = (size, more = {}) => ({ size, hash: `h${size}`, ...more });
const LIST = {
	must: ['index.wasm', 'index.pck', 'late_body.pck', 'late_roll.pck'],
	later: ['late_wolves.pck', 'late_yeti.pck'],
	asked: ['late_mammoth.pck'],
	files: { 'index.wasm': file(700), 'index.pck': file(900), 'late_body.pck': file(500), 'late_roll.pck': file(100), 'late_wolves.pck': file(300), 'late_yeti.pck': file(310), 'late_mammoth.pck': file(320) },
	songs: { title: [{ name: 'title', file: 'song.mp3', ...file(200) }] },
	sounds: { list: [{ name: 'a.mp3', file: 'a.mp3', ...file(210) }, { name: 'b.mp3', file: 'b.mp3', ...file(220) }], map: {} },
};

/** A page with the loader on it. serve(name, from, nth) says what comes: a number of bytes from there on, 'never', or an HTTP status over 299; then the line breaks if it was not all. */
function page(agent, serve, { ranges = true } = {}) {
	const it = { asked: [], handed: [], started: false, now: 1_000_000, kept: {}, on: {} };
	const timers = [];
	let ids = 0;
	const element = () => ({ style: { setProperty() {} }, classList: { add() {}, contains: () => false }, addEventListener() {}, querySelector: () => element(), querySelectorAll: () => [element(), element(), element()], append() {}, appendChild: (e) => e, replaceChildren() {}, closest: () => null, setAttribute() {}, getBoundingClientRect: () => ({}), focus() {}, remove() {}, pause() {}, load() {}, removeAttribute() {}, textContent: '', className: '', hidden: true });
	const elements = {};
	const size = (name) => [...Object.entries(LIST.files).map(([n, f]) => [n, f.size]), ...LIST.songs.title.map((s) => [s.file, s.size]), ...LIST.sounds.list.map((s) => [s.file, s.size])].find(([n]) => n === name)[1];
	const window = {
		console: { warn() {}, error() {}, log() {}, info() {} },
		navigator: { userAgent: agent, maxTouchPoints: 5, onLine: true },
		location: { search: '', href: 'https://lofi.test/', origin: 'https://lofi.test' },
		document: { getElementById: (id) => (elements[id] ??= element()), createElement: () => element(), querySelector: () => null, addEventListener: (name, f) => (it.on[name] ??= []).push(f), hidden: false, documentElement: element(), body: element() },
		localStorage: { getItem: (k) => it.kept[k] ?? null, setItem: (k, v) => void (it.kept[k] = String(v)), removeItem: (k) => void delete it.kept[k] },
		WebGL2RenderingContext: class { shaderSource() {} enable() {} disable() {} getParameter() {} },
		setTimeout: (f, ms = 0) => (timers.push({ id: (ids += 1), at: it.now + ms, f }), ids),
		clearTimeout: (id) => void timers.splice(timers.findIndex((t) => t.id === id) >>> 0, 1),
		setInterval: () => 0,
		clearInterval() {},
		addEventListener() {},
		removeEventListener() {},
		screen: { width: 844, height: 390 },
		innerWidth: 844,
		innerHeight: 390,
		visualViewport: { addEventListener() {}, width: 844, height: 390, scale: 1 },
		scrollTo() {},
		matchMedia: () => ({ matches: false, addEventListener() {} }),
		AbortController,
		Blob,
		Response,
		URL,
		URLSearchParams,
		WebAssembly: { instantiateStreaming() {}, instantiate() {} },
		Engine: class {
			static getMissingFeatures = () => [];
			async init() {}
			async start() {
				it.started = true;
			}
			copyToFS(path) {
				it.handed.push(path);
			}
		},
		async fetch(address, { headers = {}, signal } = {}) {
			const name = address.split('?')[0].split('/').pop();
			if (name === 'index.files.json') return { ok: true, json: async () => JSON.parse(JSON.stringify(LIST)) };
			it.asked.push(name);
			const from = ranges ? Number(/bytes=(\d+)-/.exec(headers.Range ?? '')?.[1] ?? 0) : 0;
			const what = serve(name, from, it.asked.filter((n) => n === name).length) ?? size(name);
			if (what === 'never') return new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('aborted'))));
			if (what > 299 && what < 600 && what !== size(name)) return { ok: false, status: what, headers: new Headers() };
			const bytes = new Uint8Array(Math.min(what, size(name) - from));
			const parts = bytes.length ? [bytes] : [];
			return { ok: true, status: from ? 206 : 200, headers: new Headers(), body: { cancel: async () => {}, getReader: () => ({ read: async () => (parts.length ? { value: parts.shift(), done: false } : { done: true }) }) } };
		},
	};
	window.window = window;
	vm.createContext(window);
	vm.runInContext('globalThis.Date = class extends Date { static now() { return now(); } };', Object.assign(window, { now: () => it.now }));
	vm.runInContext(CODE, window);
	const quiet = async () => {
		for (let i = 0; i < 40; i += 1) await new Promise((ok) => setImmediate(ok));
	};
	/** So many seconds go by. */
	it.pass = async (seconds) => {
		const end = it.now + seconds * 1000;
		await quiet();
		for (;;) {
			timers.sort((a, b) => a.at - b.at);
			if (!timers.length || timers[0].at > end) break;
			const { at, f } = timers.shift();
			it.now = Math.max(it.now, at);
			f();
			await quiet();
		}
		it.now = end;
	};
	it.failed = () => elements.load?.className === 'failed';
	it.loader = window.LofiLoader;
	it.document = window.document;
	it.loader.run({}, false);
	return it;
}

test('everything comes: the game starts, and the rest comes in after it', async () => {
	for (const agent of [AGENT.android, AGENT.computer]) {
		const p = page(agent, () => undefined);
		await p.pass(20);
		assert.deepEqual([p.started, p.failed()], [true, false]);
		assert.ok(p.handed.includes('/late/late_wolves.pck') && p.handed.includes('/late/late_yeti.pck'));
		assert.ok(!p.asked.includes('late_mammoth.pck'), 'only when it is asked for');
	}
});

test('sounds that never come hold up nothing the game needs, on a phone either', async () => {
	for (const agent of [AGENT.android, AGENT.computer]) {
		const p = page(agent, (name) => (name.endsWith('.mp3') ? 'never' : undefined));
		await p.pass(12);
		assert.ok(p.asked.includes('late_roll.pck'), 'the smallest file the game can\'t start without');
		assert.equal(p.started, true, 'five seconds of patience for sounds alone');
	}
});

test('a line that breaks at the same place every time is given up, and he is told', async () => {
	const p = page(AGENT.computer, (name) => (name === 'index.pck' ? 250 : undefined), { ranges: false }); // (the server doesn't go on where it stopped: always from the beginning)
	await p.pass(600);
	assert.deepEqual([p.started, p.failed()], [false, true]);
	assert.ok(p.asked.filter((n) => n === 'index.pck').length < 14);
});

test('a slow line that gets on, however often it breaks, is never given up', async () => {
	const p = page(AGENT.computer, (name) => (name === 'index.pck' ? 30 : undefined)); // 30 bytes at a time, of 900
	await p.pass(600);
	assert.deepEqual([p.started, p.failed(), p.asked.filter((n) => n === 'index.pck').length], [true, false, 30]);
});

test('a file that is not to be had holds up nobody else', async () => {
	for (const agent of [AGENT.android, AGENT.iphone, AGENT.computer]) {
		let there = false;
		const p = page(agent, (name) => (name === 'late_wolves.pck' && !there ? 503 : undefined));
		await p.pass(5);
		if (agent === AGENT.iphone) p.loader.want('late_mammoth.pck'); // (an iPhone leaves the rest alone until he plays, or something is asked for)
		await p.pass(200);
		assert.equal(p.started, true, agent);
		assert.ok(p.handed.includes('/late/late_yeti.pck'), 'the one behind it');
		p.loader.want('late_mammoth.pck');
		await p.pass(60);
		assert.ok(p.handed.includes('/late/late_mammoth.pck'), 'and the one the game asks for');
		there = true;
		await p.pass(120);
		assert.equal(p.handed.filter((n) => n === '/late/late_wolves.pck').length, 1, 'and it is still tried for: it comes once, when it can');
	}
});

test('one that the game asks for and that fails is tried again soon, not behind everything else', async () => {
	let there = false;
	const p = page(AGENT.android, (name) => (name === 'late_mammoth.pck' && !there ? 503 : undefined));
	await p.pass(5);
	p.loader.want('late_mammoth.pck');
	await p.pass(100);
	there = true;
	await p.pass(60);
	assert.equal(p.handed.filter((n) => n === '/late/late_mammoth.pck').length, 1);
});

test('a phone: another tab in front is no accident, a page that is suddenly gone is', async () => {
	const p = page(AGENT.android, () => undefined);
	await p.pass(20);
	assert.ok(p.kept['lofi-was-here'], 'it says how far it is');
	p.document.hidden = true;
	p.on.visibilitychange.forEach((f) => f());
	assert.ok(!p.kept['lofi-was-here'], 'a second visit now finds no trace of an accident');
	p.document.hidden = false;
	p.on.visibilitychange.forEach((f) => f());
	assert.ok(p.kept['lofi-was-here']);
});
