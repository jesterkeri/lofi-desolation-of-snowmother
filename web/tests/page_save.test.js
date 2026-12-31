// What the page makes of the saved game (tools/web/index.save.js), run as a page runs it against our real rules (lib/saves.js): closed in a hurry, forgotten by the browser, two
// devices, no connection, somebody else at the same computer. node --test tests/page_save.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import vm from 'node:vm';

import { login, logout, readSave, writeSave } from '../lib/saves.js';
import { fakeStore } from './fake_store.js';

const CODE = readFileSync(new URL('../../tools/web/index.save.js', import.meta.url), 'utf8');
const NOON = Date.UTC(2026, 11, 26, 12);
const MINUTE = 60_000;
const DAY = 86_400_000;
const id = (byte) => `0x${byte.repeat(32)}`;
const ENV = { KV_REST_API_URL: 'https://store.test', KV_REST_API_TOKEN: 'only-a-test-value-1111', ENOKI_PRIVATE_KEY: 'only-a-test-value-2222' };
const ADA = id('a1');
const BOLA = id('b2');
const API = { GET: readSave, PUT: writeSave, POST: login, DELETE: logout };

let world;
beforeEach(() => {
	world = { store: fakeStore(), now: NOON, luck: Math.random };
	console.log = console.error = () => {};
});
/** Everything that is under way comes to its end. */
const settle = async (rounds = 12) => {
	for (let i = 0; i < rounds; i += 1) await new Promise((ok) => setImmediate(ok));
};

/** One browser on one device: what it stores, its cookies, and the game on its page. The game does what scripts/net/save_link.gd and progress.gd do. beside: another tab of the same browser. */
function device({ ip = '1.2.3.4', server = true, keepsCookies = true, beside = null } = {}) {
	const self = {
		stored: beside?.stored ?? {}, // localStorage
		full: false, // it takes nothing more
		files: {}, // the game's own files, as the browser's database has them
		cookie: '',
		online: true,
		asked: [],
		lag: null, // a test may hold answers back
		page: null,

		/** The page is loaded and the game's main menu opens. */
		async open() {
			const on = {};
			const timers = [];
			const page = { on, timers, hidden: false, files: { ...self.files } };
			self.page = page;
			const window = {
				console: { info() {}, warn() {}, log() {} },
				document: {
					querySelector: (what) => (server && what.includes('lofi-server') ? {} : null),
					getElementById: (what) => (page.says === what ? {} : null),
					createElement: () => ({ append() {}, addEventListener: (_name, f) => (page.press = f), focus() {} }),
					body: { append: (sheet) => (page.says = sheet.id) },
					hasFocus: () => false,
					addEventListener: (name, f) => (on[name] = f),
					get hidden() {
						return page.hidden;
					},
				},
				location: { reload: () => (page.anew = true) },
				localStorage: { getItem: (k) => self.stored[k] ?? null, setItem: (k, v) => {
					if (self.full) throw new Error('QuotaExceededError');
					self.stored[k] = String(v);
				} },
				crypto: { getRandomValues: (a) => a.map((_, i) => (a[i] = Math.floor(world.luck() * 256))) && a },
				addEventListener: (name, f) => (on[name] = f),
				setInterval: (f, ms) => timers.push([f, ms, world.now]),
				setTimeout: () => 0, // (only for a server that never answers: tested below)
				clearTimeout() {},
				AbortController,
				fetch: (url, options) => self.fetch(page, url, options),
			};
			window.window = window;
			vm.createContext(window);
			vm.runInContext(`{ const real = Date; globalThis.Date = class extends real { static now() { return now(); } }; }`.replace('now()', 'now()'), Object.assign(window, { now: () => world.now }));
			vm.runInContext(CODE, window);
			Object.assign(page, { save: window.LofiSave, window });
			await settle();
			self.menu();
			await settle();
			return self;
		},
		async fetch(page, url, { method, headers = {}, body, keepalive }) {
			self.asked.push(method);
			assert.equal(url, '/api/save');
			if (!self.online) throw new TypeError('Failed to fetch');
			const head = new Headers({ ...headers, host: 'lofi.test', 'x-real-ip': ip, origin: 'https://lofi.test' });
			if (self.cookie) head.set('cookie', self.cookie);
			await self.lag?.(method, 'there');
			const response = await API[method]({ url, headers: head, text: async () => body }, { env: ENV, now: world.now, fetch: world.store.fetch, verify: async (_c, _t, signature, address) => signature === Buffer.from(address).toString('base64') });
			const set = response.headers.get('set-cookie');
			if (set && keepsCookies) self.cookie = /Max-Age=0/.test(set) ? '' : set.split(';')[0];
			await self.lag?.(method, 'back');
			if (self.page !== page && !keepalive) throw new TypeError('the page is gone');
			return response;
		},

		// --- the game ------------------------------------------------------------------------------------------------
		text: () => JSON.stringify({ game: self.page.files['progress.json'] ?? '', more: Object.fromEntries(Object.entries(self.page.files).filter(([name]) => name !== 'progress.json')) }),
		write(text) {
			if (!text) return;
			const all = JSON.parse(text);
			if (all.game) self.page.files['progress.json'] = all.game;
			Object.assign(self.page.files, all.more);
			self.files = { ...self.page.files };
		},
		/** The main menu opens, and after that it looks again and again. */
		menu() {
			self.write(self.page.save.meet(self.text()));
			self.look();
		},
		look() {
			if (self.page.save.look() === 'take') self.write(self.page.save.choose('there'));
		},
		choose(which) {
			assert.equal(self.page.save.look(), 'ask');
			self.write(self.page.save.choose(which));
		},
		game: () => JSON.parse(self.page.files['progress.json'] ?? 'null'),
		/** He plays on and the game saves. `lost`: the browser didn't get round to putting the files away. */
		play(change = {}, { anew = false, lost = false } = {}) {
			if (self.page.plays && self.page.save.mine() !== 'yes') return void (self.page.said = ''); // (he plays in another tab: then nothing is written at all)
			const old = anew ? { level: 1 } : self.game() ?? { level: 1 };
			self.page.files['progress.json'] = JSON.stringify({ ...old, ...change, at: Math.max(world.now, (old.at ?? 0) + 1) });
			if (!lost) self.files = { ...self.page.files };
			if (!self.page.plays) self.page.save.play(); // (Continue, or New Game)
			self.page.plays = true;
			self.page.said = self.page.save.keep(self.text(), anew);
		},
		/** Some time goes by; the page's timers run. */
		async pass(ms) {
			world.now += ms;
			for (const [f] of self.page.timers) f();
			await settle();
		},
		async hide() {
			self.page.hidden = true;
			self.page.on.visibilitychange();
			await settle();
		},
		async show() {
			self.page.hidden = false;
			self.page.on.visibilitychange();
			await settle();
		},
		async close() {
			self.page.hidden = true;
			self.page.on.visibilitychange();
			self.page.on.pagehide();
			await settle();
			self.page = null;
		},
		signIn: (address) => self.page.save.signIn({ address, at: self.page.save.time(), signature: Buffer.from(address).toString('base64') }),
		signOut: () => self.page.save.signOut(),
		/** What Safari does after seven days without a visit: everything but the cookie. */
		forget() {
			self.stored = {};
			self.files = {};
		},
	};
	return self;
}
const kept = (who) => JSON.parse([...world.store.data.entries()].find(([key]) => key.startsWith('game:') && (!who || key === `game:p${who.slice(2)}`))?.[1] ?? 'null');
const levelOn = (who) => JSON.parse(kept(who)?.all.game || '{}').level;

test('closed and opened again: he goes on where he was, even when the browser had not put the files away yet', async () => {
	const pc = device({ server: false });
	await pc.open();
	pc.play({ level: 3 });
	pc.play({ level: 4, x: 10 }, { lost: true });
	assert.equal(JSON.parse(pc.files['progress.json']).level, 3);
	await pc.close();
	await pc.open();
	assert.deepEqual([pc.game().level, pc.game().x], [4, 10]);
	assert.equal(pc.asked.length, 0, 'and where the site keeps no games, nobody is asked');
});

test('a game from before all this is taken along: into the copy, and to the server', async () => {
	const pc = device();
	pc.files = { 'progress.json': '{"level":9,"learned":40,"lit":["camp"]}', 'hunt.json': '{"time_ms":90000,"kills":4,"level":5}' };
	await pc.open();
	assert.equal(pc.game().level, 9);
	await pc.pass(MINUTE);
	assert.equal(levelOn(), 9);
	assert.equal(kept().all.more['hunt.json'], pc.files['hunt.json']);
});

test('Safari forgets everything a page has stored after a week: the game comes back with the first menu', async () => {
	const phone = device();
	await phone.open();
	phone.play({ level: 6 });
	await phone.close();
	phone.forget();
	world.now += 40 * DAY;
	await phone.open();
	assert.equal(phone.game().level, 6);
	// and he plays on as if nothing had been
	phone.play({ level: 7 });
	await phone.close();
	assert.equal(levelOn(), 7);
	assert.equal(phone.page, null);
	await phone.open();
	assert.equal(phone.page.save.look(), '');
});

test('what happens at the very end goes out as he leaves', async () => {
	const phone = device();
	await phone.open();
	phone.play({ level: 2 });
	await phone.pass(MINUTE);
	assert.equal(levelOn(), 2);
	phone.play({ level: 3 });
	await phone.pass(MINUTE);
	assert.equal(levelOn(), 2, 'while he plays not every little thing is sent');
	phone.page.save.onLeave(() => phone.play({ level: 3, x: 5 }));
	await phone.close();
	assert.equal(levelOn(), 3);
	assert.equal(JSON.parse(kept().all.game).x, 5, 'with the last word of the game itself');
	assert.equal(phone.asked.filter((m) => m === 'PUT').length, 2, 'once, though the browser says twice that he leaves');
});

test('a profile: he signs in on a new device and goes on there, and back again', async () => {
	const phone = device();
	const laptop = device({ ip: '5.6.7.8' });
	await phone.open();
	phone.play({ level: 8 });
	await phone.signIn(ADA);
	assert.equal(levelOn(ADA), 8, 'the game he had goes with the profile at once');
	await phone.close();
	await laptop.open();
	assert.equal(laptop.game(), null);
	await laptop.signIn(ADA);
	laptop.look();
	assert.equal(laptop.game().level, 8);
	laptop.play({ level: 9 });
	await laptop.close();
	await phone.open();
	assert.equal(phone.game().level, 9, 'no question asked: nothing has happened on the phone since');
	assert.equal(phone.page.save.whose(), ADA);
});

test('he left the phone lying there with the game open, and played on elsewhere', async () => {
	const phone = device();
	const laptop = device();
	await phone.open();
	phone.play({ level: 5 });
	await phone.signIn(ADA);
	await phone.hide();
	await laptop.open();
	await laptop.signIn(ADA);
	laptop.look();
	laptop.play({ level: 6 });
	await laptop.close();
	world.now += 3 * 60 * MINUTE;
	await phone.show();
	assert.equal(phone.page.save.look(), 'take');
	phone.menu();
	assert.equal(phone.game().level, 6);
});

test('played on both without a connection: the player is asked, and neither is lost', async () => {
	for (const which of ['here', 'there']) {
		world.store = fakeStore();
		const phone = device();
		const laptop = device();
		await phone.open();
		phone.play({ level: 5 });
		await phone.signIn(ADA);
		await laptop.open();
		await laptop.signIn(ADA);
		laptop.look();
		phone.online = false;
		phone.play({ level: 6, on: 'phone' });
		await phone.close();
		laptop.play({ level: 7, on: 'laptop' });
		await laptop.close();
		phone.online = true;
		world.now += DAY;
		await phone.open();
		assert.equal(phone.page.save.look(), 'ask');
		assert.equal(phone.game().on, 'phone', 'until he has chosen nothing changes');
		const two = JSON.parse(phone.page.save.offer());
		assert.deepEqual([JSON.parse(two.here.all.game).level, JSON.parse(two.there.all.game).level, two.profile, two.here.ago > DAY - MINUTE, two.there.ago > DAY - MINUTE], [6, 7, true, true, true]);
		phone.choose(which);
		await settle();
		const [on, given] = which === 'here' ? ['phone', 'laptop'] : ['laptop', 'phone'];
		assert.equal(phone.game().on, on);
		assert.equal(JSON.parse(kept(ADA).all.game).on, on);
		assert.equal(JSON.parse(JSON.parse(phone.stored['lofi-game-before']).all.game).on, given, 'the other is put aside');
		if (which === 'here') assert.equal(JSON.parse(JSON.parse(world.store.data.get(`game-before:p${ADA.slice(2)}`)).all.game).on, 'laptop', 'and on the server');
		await phone.close();
		await phone.open();
		assert.equal(phone.page.save.look(), '', 'he is asked only once');
	}
});

test('a new game takes the place of the old one, which is put aside; the other device asks before it gives up a further one', async () => {
	const phone = device();
	const laptop = device();
	await phone.open();
	phone.play({ level: 12 });
	await phone.signIn(ADA);
	await laptop.open();
	await laptop.signIn(ADA);
	laptop.look();
	await laptop.close();
	phone.play({ line: 'new' }, { anew: true });
	await phone.close();
	assert.deepEqual([levelOn(ADA), JSON.parse(JSON.parse(world.store.data.get(`game-before:p${ADA.slice(2)}`)).all.game).level], [1, 12]);
	await laptop.open();
	assert.equal(laptop.page.save.look(), 'ask');
	laptop.choose('here');
	await settle();
	assert.equal(levelOn(ADA), 12);
});

test('begun anew and closed at once: the old game is still there', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 5 });
	delete pc.page.files['progress.json']; // Progress.forget()
	pc.files = {};
	await pc.close();
	await pc.open();
	assert.equal(pc.game().level, 5);
});

test('an answer that never came back is no other game', async () => {
	const phone = device();
	await phone.open();
	phone.play({ level: 2 });
	await phone.pass(MINUTE);
	phone.play({ level: 3 });
	phone.lag = async (method, way) => {
		if (way === 'back') throw new TypeError('lost');
	};
	await phone.close(); // it arrives, but nobody hears of it
	assert.equal(levelOn(), 3);
	phone.lag = null;
	await phone.open();
	assert.equal(phone.page.save.look(), '');
	phone.play({ level: 4 });
	await phone.close();
	assert.equal(levelOn(), 4);
});

test('no connection for hours: he plays on, and it goes out when it is back', async () => {
	const phone = device();
	await phone.open();
	phone.play({ level: 2 });
	await phone.signIn(ADA);
	phone.online = false;
	for (let i = 0; i < 60; i += 1) {
		phone.play({ level: 3 + Math.floor(i / 10), i });
		await phone.hide();
		await phone.show();
		await phone.pass(10 * MINUTE);
	}
	phone.online = true;
	phone.page.on.online();
	await phone.pass(MINUTE);
	await phone.pass(MINUTE);
	assert.equal(phone.page.save.look(), '');
	assert.equal(levelOn(ADA), 8);
});

test('signing out: the game stays here, the profile keeps its own, and coming back asks nothing', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 5 });
	await pc.signIn(ADA);
	pc.play({ level: 6 });
	await pc.signOut();
	assert.deepEqual([levelOn(ADA), pc.cookie, pc.page.save.whose()], [6, '', '']);
	pc.play({ level: 7 });
	await pc.close();
	assert.equal(levelOn(ADA), 6);
	await pc.open();
	await pc.signIn(ADA);
	assert.equal(pc.page.save.look(), '');
	assert.equal(levelOn(ADA), 7);
});

test('somebody else at the same computer', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 9, of: 'ada' });
	await pc.signIn(ADA);
	await pc.signOut();
	pc.play({ of: 'bola' }, { anew: true });
	await pc.signIn(BOLA);
	assert.equal(JSON.parse(kept(BOLA).all.game).of, 'bola');
	pc.play({ level: 2 });
	await pc.signOut();
	// Ada comes back: hers is another game, so she is asked, and nothing of either is lost
	await pc.signIn(ADA);
	assert.equal(pc.page.save.look(), 'ask');
	pc.choose('there');
	await settle();
	assert.deepEqual([pc.game().of, pc.game().level], ['ada', 9]);
	assert.deepEqual([JSON.parse(kept(BOLA).all.game).level, levelOn(ADA)], [2, 9]);
});

test('somebody else begins anew here, and she comes back before any of it was sent', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 9, of: 'ada' });
	await pc.signIn(ADA);
	await pc.signOut();
	pc.play({ of: 'a guest' }, { anew: true });
	await pc.signIn(ADA);
	assert.equal(levelOn(ADA), 9, 'his new game does not land on hers');
	assert.equal(pc.page.save.look(), 'ask');
});

test('from one profile straight to another: the last of the first is sent before', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 4 });
	await pc.signIn(ADA);
	pc.play({ level: 5 });
	await pc.signIn(BOLA);
	assert.equal(levelOn(ADA), 5);
});

test('begun anew while a game was on its way', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 6 });
	await pc.signIn(ADA);
	pc.play({ level: 7 });
	let go;
	pc.lag = (method, way) => (way === 'back' ? new Promise((ok) => (go = ok)) : null);
	pc.page.on.pagehide();
	await settle();
	pc.play({ of: 'new' }, { anew: true });
	pc.lag = null;
	go();
	await settle();
	await pc.close();
	assert.deepEqual([JSON.parse(kept(ADA).all.game).of, pc.asked.at(-1)], ['new', 'PUT']);
	await pc.open();
	assert.deepEqual([pc.page.save.look(), pc.game().of], ['', 'new']);
});

test('survival only: his hunt and hints go along, and two devices put theirs together', async () => {
	const phone = device();
	const laptop = device();
	phone.files = { 'hunt.json': '{"time_ms":50000}', 'tips.json': '["attack","roll"]', 'touch_layout.cfg': 'phone' };
	laptop.files = { 'hunt.json': '{"time_ms":90000}', 'tips.json': '["attack","flash"]', 'sound.cfg': 'laptop' };
	await phone.open();
	await phone.signIn(ADA);
	await phone.close();
	await laptop.open();
	await laptop.signIn(ADA);
	laptop.look();
	assert.deepEqual(JSON.parse(laptop.files['tips.json']).sort(), ['attack', 'flash', 'roll']);
	assert.equal(laptop.files['hunt.json'], '{"time_ms":90000}');
	assert.equal(laptop.files['sound.cfg'], 'laptop', 'a device keeps its own settings');
	await laptop.close();
	const before = kept(ADA).tag;
	await phone.open();
	assert.equal(phone.files['hunt.json'], '{"time_ms":90000}');
	await phone.close();
	await laptop.open();
	await laptop.close();
	assert.equal(kept(ADA).tag, before, 'and then there is peace: nothing goes to and fro');
});

test('settings alone are no reason to send anything', async () => {
	const pc = device();
	pc.files = { 'sound.cfg': 'x' };
	await pc.open();
	await pc.pass(MINUTE);
	await pc.close();
	assert.deepEqual(pc.asked, ['GET']);
});

test('a browser that keeps no cookies fills nobody\'s store', async () => {
	const odd = device({ keepsCookies: false });
	await odd.open();
	for (let i = 2; i < 12; i += 1) {
		odd.play({ level: i });
		await odd.pass(6 * MINUTE);
	}
	assert.ok(odd.asked.filter((m) => m === 'PUT').length <= 2, String(odd.asked));
	assert.equal(odd.game().level, 11);
});

test('a server in trouble is left in peace, and the game never notices', async () => {
	const pc = device();
	world.store.works = false;
	await pc.open();
	for (let i = 2; i < 30; i += 1) {
		pc.play({ level: i });
		await pc.pass(MINUTE);
	}
	assert.ok(pc.asked.length < 14, `${pc.asked.length} questions in half an hour`);
	world.store.works = true;
	await pc.pass(20 * MINUTE);
	await pc.pass(6 * MINUTE);
	assert.equal(levelOn(), 29);
});

test('a server that never answers holds nobody up', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 4 });
	const real = pc.fetch;
	pc.fetch = (_page, _url, { signal }) => new Promise((_, no) => signal.addEventListener('abort', () => no(new Error('aborted'))));
	pc.page.window.setTimeout = (f) => setImmediate(f); // twenty seconds, in no time
	await assert.rejects(pc.signIn(ADA));
	pc.fetch = real;
	pc.page.window.setTimeout = () => 0;
	await pc.signIn(ADA);
	assert.equal(levelOn(ADA), 4);
});

test('a page that may store nothing still sends its games', async () => {
	const pc = device();
	await pc.open();
	Object.defineProperty(pc, 'stored', { get: () => {
		throw new Error('denied');
	} });
	pc.play({ level: 4 });
	await pc.close();
	assert.equal(levelOn(), 4);
});

test('two tabs: the one from yesterday never puts its old game over the newer one, in no copy', async () => {
	for (const server of [true, false]) {
		const old = device({ server });
		await old.open();
		old.play({ level: 3 });
		await old.pass(MINUTE * 6);
		const fresh = device({ server, beside: old });
		fresh.cookie = old.cookie;
		fresh.files = { ...old.files };
		await fresh.open();
		fresh.play({ level: 6 });
		await fresh.hide();
		// back to the old tab: it goes on saving by itself, and once more as he leaves
		assert.equal(old.page.save.mine(), '', 'the game asks before it writes its own file');
		await old.show();
		assert.equal(old.page.says, 'elsewhere', 'he is told');
		old.play({ learned: 5 });
		assert.equal(old.page.said, '', 'and nothing says "Saved"');
		assert.equal(old.page.save.keep(old.text(), false), '', 'and if it did hand its game over, that would change nothing');
		await old.hide();
		await old.close();
		assert.equal(JSON.parse(JSON.parse(old.stored['lofi-game']).all.game).level, 6);
		if (server) assert.equal(levelOn(), 6);
		// "Go on here" loads the page anew, with the newest game in it, and now this is the tab that keeps it
		await old.open();
		assert.equal(old.game().level, 6);
		old.play({ level: 7 });
		assert.equal(old.page.said, 'yes');
		assert.equal(JSON.parse(JSON.parse(old.stored['lofi-game']).all.game).level, 7);
		assert.equal(fresh.page.save.mine(), '');
	}
});

test('two tabs: a hunt from the menu of one goes along, the story of the other stays', async () => {
	const story = device();
	await story.open();
	story.play({ level: 5 });
	const hunt = device({ beside: story });
	hunt.files = { ...story.files };
	await hunt.open();
	story.play({ level: 6 });
	hunt.page.files['hunt.json'] = JSON.stringify({ time_ms: 90_000 });
	assert.equal(hunt.page.save.keep(hunt.text(), false), 'yes');
	const { all } = JSON.parse(story.stored['lofi-game']);
	assert.deepEqual([JSON.parse(all.game).level, JSON.parse(all.more['hunt.json']).time_ms], [6, 90_000]);
	assert.equal(story.page.says, undefined, 'nobody has taken the game away from it');
});

test('a browser that takes nothing more: the newest game goes to the server, and an older one is not taken for it', async () => {
	const pc = device();
	await pc.open();
	pc.play({ level: 3 });
	await pc.pass(MINUTE * 6);
	pc.full = true;
	pc.play({ level: 6 });
	assert.equal(pc.page.said, 'yes', 'safe: it goes out at once');
	await settle();
	assert.equal(levelOn(), 6);
	pc.full = false;
	pc.play({ level: 7 });
	assert.equal(JSON.parse(JSON.parse(pc.stored['lofi-game']).all.game).level, 7);
	// without a server there is no such place
	const alone = device({ server: false });
	await alone.open();
	alone.full = true;
	alone.play({ level: 2 });
	assert.equal(alone.page.said, '');
});

// --- by chance -----------------------------------------------------------------------------------------------------------------------------------------------
// Three devices, two people, and everything that can happen, in any order. A game is a line of steps: whoever takes the place of another one must have grown out of it, or the
// other one was given up by its player. That is what "nothing gets lost" means.
function lucky(seed) {
	let s = seed >>> 0;
	return () => {
		s = (s + 0x6d2b79f5) >>> 0;
		let t = Math.imul(s ^ (s >>> 15), 1 | s);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

async function anything(seed, steps) {
	const luck = lucky(seed);
	Object.assign(world, { store: fakeStore(), now: NOON, luck });
	const any = (list) => list[Math.floor(luck() * list.length)];
	const all = [device({ ip: '1' }), device({ ip: '2' }), device({ ip: '3' })];
	const grown = new Map(); // step -> the one before it
	const given = new Set(); // steps that their player gave up: he began anew, or chose another game
	let lines = 0;
	let count = 0;
	const log = [];
	const comesFrom = (step, old) => {
		for (let s = step; s !== undefined; s = grown.get(s)) if (s === old) return true;
		return false;
	};
	const giveUp = (step, stays) => {
		for (let s = step; s !== undefined && !(stays && comesFrom(stays, s)); s = grown.get(s)) given.add(s);
	};
	const of = (text) => (text ? JSON.parse(text) : null);
	const check = (what, old, now) => {
		if (!old || !now || old.step === now.step || given.has(old.step)) return;
		assert.ok(comesFrom(now.step, old.step), `seed ${seed}, ${what}: step ${old.step} of line ${old.line} is lost under step ${now.step} of line ${now.line}\n${log.slice(-40).join('\n')}`);
	};
	// watches the server: what takes whose place there
	const real = world.store.fetch;
	world.store.fetch = async (url, options) => {
		const before = new Map([...world.store.data].filter(([k]) => k.startsWith('game:')));
		const answer = await real(url, options);
		for (const [k, v] of world.store.data) {
			if (k.startsWith('game:') && before.has(k) && before.get(k) !== v) check(`on the server (${k.slice(0, 10)})`, of(JSON.parse(before.get(k)).all.game), of(JSON.parse(v).all.game));
		}
		return answer;
	};
	for (const [n, d] of all.entries()) {
		const write = d.write;
		d.write = (text) => {
			const old = d.game();
			write(text);
			if (text) log.push(`   ${n} now has step ${d.game()?.step}`);
			check(`on device ${n}`, old, d.game());
		};
		d.lag = async (method, way) => {
			for (let i = Math.floor(luck() * 4); i > 0; i -= 1) await new Promise((ok) => setImmediate(ok));
			if (luck() < 0.08) throw new TypeError(`lost ${way}`);
		};
	}
	const step = (d, change = {}, options = {}) => {
		count += 1;
		const old = d.game();
		const anew = options.anew || !old;
		if (anew) lines += 1;
		else grown.set(count, old.step);
		d.play({ line: anew ? lines : old.line, step: count, ...change }, options);
	};
	for (let i = 0; i < steps; i += 1) {
		const n = Math.floor(luck() * all.length);
		const d = all[n];
		world.now += Math.floor(luck() * 4 * MINUTE);
		const what = !d.page ? 'open' : any(['play', 'play', 'play', 'play', 'level', 'level', 'menu', 'menu', 'close', 'close', 'close hard', 'hide', 'pass', 'pass', 'anew', 'in', 'in', 'out', 'net', 'forget']);
		log.push(`${i} ${n} ${what} (step ${d.page && d.game()?.step})`);
		if (what === 'open') await d.open();
		else if (what === 'play') step(d, {}, { lost: luck() < 0.2 });
		else if (what === 'level') step(d, { level: Math.min((d.game()?.level ?? 1) + 1, 30) });
		else if (what === 'menu') {
			d.menu();
			if (d.page.save.look() === 'ask') {
				const two = JSON.parse(d.page.save.offer());
				const which = any(['here', 'there', 'later']);
				log.push(`   asked: here ${of(two.here.all.game)?.step}, there ${of(two.there.all.game)?.step} -> ${which}`);
				if (which !== 'later') {
					const [stays, goes] = which === 'here' ? [two.here, two.there] : [two.there, two.here];
					giveUp(of(goes.all.game).step, of(stays.all.game).step);
					d.choose(which);
				}
			}
		} else if (what === 'close') await d.close();
		else if (what === 'close hard') {
			await settle(1);
			d.page = null; // the browser has crashed
		} else if (what === 'hide') {
			await d.hide();
			await d.show();
		} else if (what === 'pass') await d.pass(any([MINUTE, 6 * MINUTE, 60 * MINUTE]));
		else if (what === 'anew' && luck() < 0.3) {
			if (d.game()) giveUp(d.game().step);
			step(d, { level: 1 }, { anew: true });
		} else if (what === 'in') await d.signIn(any([ADA, ADA, BOLA])).catch(() => {});
		else if (what === 'out') await d.signOut().catch(() => {});
		else if (what === 'net') d.online = !d.online || luck() < 0.4;
		else if (what === 'forget' && luck() < 0.3) {
			d.forget();
			d.page = null;
		}
		if (luck() < 0.7) await settle(3);
	}
	// In the end everybody is online, signs in to the same profile and answers what they are asked: then all of them have the same game.
	for (const d of all) Object.assign(d, { online: true, lag: null });
	for (let round = 0; round < 3; round += 1) {
		for (const d of all) {
			if (!d.page) await d.open();
			world.now += 30 * MINUTE;
			await d.pass(MINUTE);
			await d.signIn(ADA).catch(() => {});
			d.menu();
			if (d.page.save.look() === 'ask') {
				const two = JSON.parse(d.page.save.offer());
				giveUp(of(two.here.all.game).step, of(two.there.all.game).step);
				d.choose('there');
			}
			await settle();
			await d.close();
		}
	}
	for (const d of all) await d.open();
	const last = of(kept(ADA)?.all.game);
	for (const d of all) assert.equal(d.game()?.step, last?.step, `seed ${seed}: in the end they all have the same game`);
	return { lines, count };
}

test('anything, in any order: a game only ever gives way to one that has grown out of it, or when its player says so', async () => {
	const first = Number(process.env.SEED ?? 1);
	const rounds = Number(process.env.ROUNDS ?? 150);
	let played = 0;
	for (let seed = first; seed < first + rounds; seed += 1) played += (await anything(seed, 120)).count;
	assert.ok(played > rounds * 20, `${played} steps`);
});
