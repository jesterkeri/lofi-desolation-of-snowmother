// Who counts as a player (public/play_count.js): somebody who presses something, with whatever they play. Not a page that was only opened.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import vm from 'node:vm';

const code = await readFile(new URL('../public/play_count.js', import.meta.url), 'utf8');

function page({ active, pads = [] } = {}) {
	const sent = [];
	const timers = new Map();
	const on = {};
	const kept = {};
	const it = { active, pads, sent, timers };
	const window = {
		location: { hostname: 'game.example', port: '' },
		crypto: globalThis.crypto,
		localStorage: { getItem: (k) => kept[k] ?? null, setItem: (k, v) => (kept[k] = v) },
		navigator: {
			get userActivation() {
				return it.active === undefined ? undefined : { hasBeenActive: it.active };
			},
			getGamepads: () => it.pads,
		},
		fetch: async (url, options) => sent.push(JSON.parse(options.body).what),
		setInterval: (f) => (timers.set(timers.size + 1, f), timers.size),
		clearInterval: (id) => timers.delete(id),
		addEventListener: (name, f) => (on[name] = f),
		removeEventListener: (name) => delete on[name],
	};
	window.window = window;
	vm.runInContext(code, vm.createContext(window));
	it.tick = (times = 1) => {
		for (let i = 0; i < times; i += 1) for (const f of [...timers.values()]) f();
	};
	it.press = (name) => on[name]?.();
	it.run = () => window.LofiPlay.run();
	return it;
}

test('a page that was only opened is nobody', () => {
	const p = page({ active: false, pads: [null, { buttons: [{ pressed: false }] }] });
	p.tick(20);
	assert.deepEqual(p.sent, []);
});

test('a click, a key or a touch counts, once', () => {
	for (const name of ['pointerdown', 'keydown', 'touchstart']) {
		const p = page({ active: false });
		p.press(name);
		p.active = true;
		p.tick(5);
		assert.deepEqual(p.sent, ['open']);
		assert.equal(p.timers.size, 0);
	}
});

test('a controller counts, where the browser takes its button for a press', () => {
	const p = page({ active: false });
	p.tick(3);
	p.active = true;
	p.tick(5);
	assert.deepEqual(p.sent, ['open']);
	assert.equal(p.timers.size, 0);
});

test('and where it does not', () => {
	const p = page({ pads: [null, { buttons: [{ pressed: false }, { pressed: false }] }] });
	p.tick(3);
	p.pads = [null, { buttons: [{ pressed: false }, { pressed: true }] }];
	p.tick(5);
	assert.deepEqual(p.sent, ['open']);
});

test('a run counts every time, and its player too', () => {
	const p = page({ active: true });
	p.run();
	p.tick(5);
	p.run();
	assert.deepEqual(p.sent, ['run', 'run']);
});
