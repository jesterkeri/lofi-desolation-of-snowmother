// Loads the game.
//
// 1. index.files.json says which files there are, how big, and a fingerprint of each (tools/web/files_json.py, at every export).
// 2. "must": what the game can't start without (engine, village, Lofi with his strikes, the villagers). The bar shows these, all of
//    them: when the main menu opens he can play.
// 3. Every file is kept in the browser's own storage under its fingerprint. The next start reads it from there, and a new
//    version of the game only downloads the files that changed.
// 4. The game starts behind the picture, draws its first pictures and says ready() (scripts/boot/boot.gd): its main menu, on the
//    same painting, takes over. On a phone it waits for a tap first.
// 5. "later": the rest (enemies, extra angles) comes in while the player is already in the village. The game finds each file
//    under /late/ as soon as it is complete (scripts/boot/late_art.gd).
//    "asked": what only some players get to see (the hunter in the yard, the boss) comes when the game asks for it: want().
// 6. The music (index.music.js) and the effects (index.sound.js) ask for their files when they need them, and they are kept in the
//    same way ("songs", "sounds").
// Phones get their own, smaller drawings (the "phone" entry of a file).
'use strict';
// Once a frame the engine's web wrapper asks the graphics card whether "scissor" is switched on (Emscripten, blitOffscreenFramebuffer), and the
// answer only comes when everything drawn so far is finished: two thirds of the page's time were spent on that waiting, on a phone or a weak laptop
// more (measured 24 Dec with tools/web_probe.mjs cost). But the page sees every one of these switches being set, so it can answer by itself.
(() => {
	const KNOWN = new Set([0x0c11, 0x0be2, 0x0b44, 0x0b71, 0x0b90]); // scissor, blend, cull face, depth test, stencil test: all off at first
	const on = new WeakMap(); // drawing context -> those that are on
	const of = (gl) => on.get(gl) || on.set(gl, new Set()).get(gl);
	for (const kind of [window.WebGL2RenderingContext, window.WebGLRenderingContext]) {
		if (!kind) continue;
		const P = kind.prototype;
		const { enable, disable, getParameter } = P;
		P.enable = function (k) {
			if (KNOWN.has(k)) of(this).add(k);
			enable.call(this, k);
		};
		P.disable = function (k) {
			if (KNOWN.has(k)) of(this).delete(k);
			disable.call(this, k);
		};
		P.getParameter = function (k) {
			return KNOWN.has(k) ? of(this).has(k) : getParameter.call(this, k);
		};
	}
})();

window.LofiLoader = (() => {
	const ua = navigator.userAgent;
	const PHONE = /Android|iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
	const STORE = 'lofi-game';
	const PANE = /\bClaude\//.test(ua); // the browser pane of the Claude app
	const QUIET = 20000; // ms without a single byte before a download is started again
	const $ = (id) => document.getElementById(id);
	const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
	const mb = (n) => Math.max(1, Math.round(n / 1e6));

	let list = null;
	let store = null; // the browser's storage, or null when it has none (some private windows)
	let engine = null;
	let isReady = false;
	let landed = 0; // files handed over to the game so far
	let gone = false; // this screen has let him through to the game's own menu
	const bar = { have: 0, all: 1, fresh: 0 }; // bytes: in, needed, and how many of the needed ones have to come over the network
	const later = {}; // file -> 0..1
	const inHand = {}; // the menu's song and the effects, loaded with the rest on the slider: file -> blob
	const wanted = []; // files the game has asked for: they go before the others
	let awake = () => {};

	// That pane keeps a page silent until there has been a click or a key in its tab, and it doesn't count a controller. The page can't hear it: its
	// music runs, to nobody (24 Dec, the app had been started anew and the whole game was silent with the controller alone). So there the first
	// screen asks for one click. It is remembered for as long as the tab is open, like the pane does.
	const PRESSED = 'lofi-pressed';
	let pressed = !PANE;
	if (PANE) {
		try {
			pressed = sessionStorage.getItem(PRESSED) === 'yes';
		} catch {
			// no storage here: it asks every time
		}
		const seen = (event) => {
			if (!event.isTrusted) return;
			pressed = true;
			try {
				sessionStorage.setItem(PRESSED, 'yes');
			} catch {
				// (the same)
			}
		};
		for (const kind of ['pointerdown', 'keydown']) addEventListener(kind, seen, { capture: true, passive: true });
	}

	// --- the screen ---------------------------------------------------------------------------

	// The title picture alive. Where the browser won't play it by itself, the still picture stays.
	const film = $('load-film');
	film.addEventListener('playing', () => film.classList.add('on'), { once: true });

	/** The game's own menu takes over. */
	function leave() {
		gone = true;
		$('load').classList.add('gone');
		$('canvas').focus();
		setTimeout(() => {
			film.pause();
			film.removeAttribute('src'); // lets go of it
			film.load();
			$('load').remove();
		}, 900);
	}

	function show(text, note) {
		$('load-text').textContent = text;
		if (note !== undefined) $('load-note').textContent = note;
	}

	function paint() {
		const p = Math.min(1, bar.have / bar.all);
		$('load-way').style.setProperty('--p', p.toFixed(4));
		if (bar.fresh) show(`Loading ${mb(bar.have)} of ${mb(bar.all)} MB`);
	}

	function failed(err) {
		console.error(err);
		$('load').className = 'failed';
		show(navigator.onLine === false ? 'No internet connection' : "The game couldn't load", 'Check your connection, then load the page again. What is already here is kept.');
	}

	const controls = () =>
		PHONE
			? 'Left thumb: run.  Right side: attack, roll, flash step, sprint.'
			: 'Mouse: left runs, right attacks.  Keys: W A S D and J.  Space: roll.  Q: flash step.  Controllers work too.';

	// --- the files ----------------------------------------------------------------------------

	const pick = (name) => {
		const f = list.files[name];
		return { name, file: name, ...f, ...(PHONE && f.phone ? f.phone : {}) };
	};
	const key = (f) => `${f.file}?${f.hash}`;

	async function openStore() {
		try {
			store = await caches.open(STORE);
			// ask the browser not to throw it away when space gets short (Firefox would ask the player, so not there)
			if (navigator.storage?.persist && !/Firefox/.test(ua)) navigator.storage.persist().catch(() => {});
		} catch {
			store = null;
		}
	}

	async function saved(f) {
		if (!store) return null;
		try {
			const hit = await store.match(key(f));
			const blob = hit && (await hit.blob());
			if (blob && blob.size === f.size) return blob;
			if (hit) await store.delete(key(f));
		} catch {
			// storage trouble is never a reason not to play
		}
		return null;
	}

	/** Downloads a file; picks up where it stopped when the connection breaks. onBytes(n) counts the bytes that came in.
	 *  (It stands on its own, with QUIET and wait: a worker runs this very text, see besides().) */
	async function download(f, onBytes) {
		let parts = [];
		let have = 0;
		for (let tries = 0; ; ) {
			const stop = new AbortController();
			let quiet = setTimeout(() => stop.abort(), QUIET);
			try {
				const r = await fetch(`${f.at || ''}${f.file}?v=${f.hash}`, {
					cache: 'no-store', // we keep it ourselves
					signal: stop.signal,
					headers: have && !f.down ? { Range: `bytes=${have}-` } : {},
				});
				if (!r.ok) throw new Error(`${f.file}: ${r.status}`);
				if (have && r.status !== 206) {
					onBytes(-have);
					parts = [];
					have = 0;
				}
				const from = r.body.getReader();
				for (;;) {
					const { done, value } = await from.read();
					if (done) break;
					clearTimeout(quiet);
					quiet = setTimeout(() => stop.abort(), QUIET);
					parts.push(value);
					have += value.length;
					onBytes(value.length);
					tries = 0;
				}
				if (have === f.size) return new Blob(parts);
				if (have > f.size) {
					onBytes(-have);
					parts = [];
					have = 0;
				}
				throw new Error(`${f.file}: ${have} of ${f.size} bytes`);
			} catch (err) {
				tries += 1;
				if (tries > 8) throw err;
				await wait(Math.min(400 * 2 ** tries, 8000));
			} finally {
				clearTimeout(quiet);
			}
		}
	}

	/** The same in a worker beside the page: while the game wakes up the page itself is busy for seconds and would read nothing. */
	function besides(f, onBytes) {
		return new Promise((ok) => {
			const alone = () => ok(download(f, onBytes)); // no workers here: then on the page after all
			let one;
			try {
				const text = `const QUIET = ${QUIET}, wait = ${wait}, download = ${download}; onmessage = async ({ data }) => { let n = 0, told = 0; const say = (v) => { n += v; if (Date.now() - told > 200) { told = Date.now(); postMessage({ n }); n = 0; } }; try { const blob = await download(data, say); postMessage({ n, blob }); } catch (err) { postMessage({ n: 0, bad: String(err) }); } };`;
				one = new Worker(URL.createObjectURL(new Blob([text], { type: 'text/javascript' })));
			} catch {
				alone();
				return;
			}
			let had = 0;
			const back = () => {
				one.terminate();
				onBytes(-had);
				alone();
			};
			one.onerror = back;
			one.onmessage = ({ data }) => {
				if (data.bad) return back();
				had += data.n;
				onBytes(data.n);
				if (data.blob) {
					one.terminate();
					ok(data.blob);
				}
			};
			const { file, hash, size, down } = f;
			one.postMessage({ file, hash, size, down, at: new URL('.', location.href).href });
		});
	}

	async function take(f, onBytes, how = download) {
		const kept = await saved(f);
		if (kept) {
			onBytes(f.size);
			return kept;
		}
		const blob = await how(f, onBytes);
		if (store) store.put(key(f), new Response(blob)).catch(() => {}); // a full disk: play without saving
		return blob;
	}

	/** Files of older versions go. */
	async function tidy() {
		if (!store) return;
		const now = new Set([...Object.values(list.files).flatMap((f) => [f, f.phone]), ...Object.values(list.songs || {}).flat(), ...(list.sounds?.list || []), list.sounds?.voice].filter(Boolean).map((f) => f.hash));
		for (const old of await store.keys()) {
			if (!now.has(new URL(old.url).search.slice(1))) await store.delete(old);
		}
	}

	/** Godot makes two programs of its 3D shader as it starts. This game is flat and never draws with them, but the browser worked on them
	 *  for more than four seconds of every first visit (23 Dec, `node tools/web_probe.mjs boot --shaders`). It gets two tiny ones instead. */
	function no3D() {
		const real = WebGL2RenderingContext.prototype.shaderSource;
		WebGL2RenderingContext.prototype.shaderSource = function (shader, text) {
			if (text.includes('MAX_FORWARD_LIGHTS') && text.includes('MAX_ROUGHNESS_LOD')) {
				text = text.includes('gl_Position')
					? '#version 300 es\nvoid main() { gl_Position = vec4(0.0, 0.0, 0.0, 1.0); }'
					: '#version 300 es\nprecision mediump float;\nout vec4 colour;\nvoid main() { colour = vec4(0.0); }';
			}
			return real.call(this, shader, text);
		};
	}

	// --- starting -----------------------------------------------------------------------------

	async function start(config, threads) {
		const missing = Engine.getMissingFeatures({ threads });
		if (missing.length) {
			$('load').className = 'failed';
			show("This browser can't run the game", missing.join('  '));
			return;
		}
		// (a shaky connection may lose this first small file: try a few times before giving up)
		for (let tries = 1; !list; tries += 1) {
			try {
				const answer = await fetch('index.files.json', { cache: 'no-store' });
				if (!answer.ok) throw new Error(`index.files.json: ${answer.status}`);
				list = await answer.json();
			} catch (err) {
				if (tries >= 5) throw err;
				await wait(500 * tries);
			}
		}
		await openStore();

		// How much is there to do? A file's share of the bar is what it weighs on the wire.
		const first = [...list.must];
		// somebody sent him a score to beat: he goes straight to the wolves, so they belong on the slider too
		if (new URLSearchParams(location.search).has('beat') && list.files['late_wolves.pck']) first.push('late_wolves.pck');
		for (const name of first) later[name] = 1; // (rest() leaves these alone)
		// The menu's song and the sound effects too, so that they are there when the menu opens (24 Dec: the song came five seconds after it).
		const tunes = [(list.songs?.title || [])[0], ...(list.sounds?.list || [])].filter(Boolean).map((f) => ({ ...f, name: f.file, tune: true }));
		const must = [...first.map(pick), ...tunes];
		const weight = (f) => f.down || f.size;
		const here = await Promise.all(must.map(async (f) => !!(store && (await store.match(key(f)).catch(() => null)))));
		bar.all = must.reduce((n, f) => n + weight(f), 0);
		bar.fresh = must.reduce((n, f, i) => n + (here[i] ? 0 : weight(f)), 0);
		if (bar.fresh) show('Loading', store ? 'Only the first time. It is saved in your browser, so next time is quick.' : '');
		else show('Loading from your browser', controls());

		// Three at a time, the big ones first.
		const got = {};
		const queue = [...must].sort((a, b) => weight(b) - weight(a));
		const line = async () => {
			for (let f; (f = queue.shift()); ) {
				const k = weight(f) / f.size;
				const got1 = take(f, (n) => {
					bar.have += n * k;
					paint();
				});
				if (!f.tune) got[f.name] = await got1;
				else if (await got1.catch(() => null)) inHand[f.file] = await got1; // (without its music the game still starts)
			}
		};
		await Promise.all([line(), line(), line()]);
		bar.have = bar.all;
		bar.fresh = 0;
		paint();
		show('Waking up the village', controls());
		let started;
		const running = new Promise((ok) => (started = ok));
		rest(running);

		// The engine asks for its own file: hand it the one we have.
		no3D();
		engine = new Engine({ ...config, focusCanvas: false });
		const net = window.fetch;
		window.fetch = (what, how) => (what === 'index.wasm' ? Promise.resolve(new Response(got['index.wasm'], { headers: { 'Content-Type': 'application/wasm' } })) : net.call(window, what, how));
		try {
			await engine.init('index');
		} finally {
			window.fetch = net;
		}
		delete got['index.wasm'];
		for (const name of Object.keys(got)) {
			engine.copyToFS(name === 'index.pck' ? name : `/late/${name}`, await got[name].arrayBuffer());
			landed += 1;
			delete got[name];
		}
		await engine.start({ args: ['--main-pack', 'index.pck', ...(config.args || [])] });
		started();
		tidy().catch(() => {});
	}

	/** The rest, one after another, while he already walks about; what the game asks for (want) goes first. Never gives up, and never ends.
	 *  running: from when on the game can take a file. */
	async function rest(running) {
		const queue = [...list.later];
		for (;;) {
			const name = wanted.shift() || queue.shift();
			if (!name) {
				await new Promise((ok) => (awake = ok));
				continue;
			}
			if (later[name] === 1) continue;
			const f = pick(name);
			for (;;) {
				let n = 0;
				try {
					const blob = await take(f, (b) => {
						n += b;
						later[name] = Math.min(n / f.size, 0.999);
					}, besides);
					const bytes = await blob.arrayBuffer();
					await running;
					engine.copyToFS(`/late/${name}`, bytes);
					landed += 1;
					later[name] = 1;
					break;
				} catch (err) {
					console.warn(`${name}: trying again`, err);
					await wait(5000);
				}
			}
		}
	}

	/** Is a button of a controller held down just now? */
	const padDown = () => !PHONE && [...(navigator.getGamepads?.() || [])].some((p) => p?.buttons.some((b) => b.pressed));

	/** The game calls this when its first pictures are drawn. */
	function ready() {
		if (isReady) return;
		isReady = true;
		// A page has to be touched once before it may make a sound, or fill a phone's whole screen.
		if (!PHONE && pressed && navigator.userActivation?.hasBeenActive) {
			leave();
			return;
		}
		$('load').className = 'ready';
		show(PHONE ? 'Tap to start' : 'Press any key', controls());
		const KINDS = ['pointerup', 'keydown'];
		// A controller's button starts the game too. Chrome and Edge count it as a press, so the sound comes with it (index.music.js looks
		// for that). Where the browser doesn't, the sound needs one click or key: he is told so once, and may go on without it.
		let down = false;
		let told = false;
		const pads = PHONE
			? 0
			: setInterval(() => {
					const was = down;
					down = padDown();
					if (down && !was) setTimeout(byPad, 120); // (the browser needs a moment to count it)
				}, 60);
		function byPad() {
			if (gone) return;
			if (told || (pressed && navigator.userActivation?.hasBeenActive !== false)) go();
			else {
				told = true;
				show('Click or press a key once for the sound', 'Or press the button again and play without it.');
			}
		}
		function go(event) {
			clearInterval(pads);
			for (const k of KINDS) removeEventListener(k, go, true);
			event?.stopPropagation(); // this press is for this screen, not for the game
			event?.preventDefault();
			// a browser sends a tap once more as a mouse click, a moment later: this screen still catches it, or it would choose
			// whatever lies under the finger in the main menu
			$('load').style.pointerEvents = 'auto';
			setTimeout(() => ($('load').style.pointerEvents = 'none'), 450);
			if (PHONE) wholeScreen();
			leave();
		}
		for (const k of KINDS) addEventListener(k, go, true);
	}

	/** Phones: no browser bars, lying on the side. iPhones only allow it from the home screen; there nothing happens. */
	async function wholeScreen() {
		try {
			await document.documentElement.requestFullscreen({ navigationUI: 'hide' });
			await screen.orientation.lock('landscape');
		} catch {
			// not allowed here: the game asks to turn the phone if it has to
		}
	}

	// While he plays: full screen from the game's menu, and whether he was away.
	const page = document.documentElement;
	const CAN_FILL = !!(document.fullscreenEnabled && page.requestFullscreen); // (not on iPhones)
	let left = false; // the page was hidden: another tab, or a locked phone
	document.addEventListener('visibilitychange', () => {
		if (document.hidden) left = true;
	});

	async function setFull(on) {
		try {
			if (!on) return await document.exitFullscreen();
			await page.requestFullscreen({ navigationUI: 'hide' });
			await navigator.keyboard?.lock?.(['Escape']); // Esc opens the game's menu; holding it leaves full screen
		} catch {
			// the browser said no: the menu keeps saying "Off"
		}
	}

	return {
		run: (config, threads) => start(config, threads).catch(failed),
		ready,
		/** 0..1: how much of a later file is here (late_wolves.pck ...). */
		progress: (name) => later[name] || 0,
		/** The game is near something whose drawings only come when they are asked for ("asked" in index.files.json). */
		want: (name) => {
			if (!list?.files[name] || later[name] || wanted.includes(name)) return;
			wanted.push(name);
			awake();
		},
		/** How many files the game has been given: it only looks for new ones when this has changed (late_art.gd). */
		landed: () => landed,
		phone: PHONE,
		/** The songs of every scene (index.music.js), and one of them, from the browser's storage or the network. */
		songs: () => list?.songs || {},
		/** The sound effects' two files, and what is where in them (index.sound.js). */
		sounds: () => list?.sounds,
		keep: (f) => (inHand[f.file] ? Promise.resolve(inHand[f.file]) : take({ ...f, name: f.file }, () => {})),
		/** 'yes' while this screen lies over the game's menu, which the engine doesn't know: a controller's press reaches both. Also until
		 *  that button is up again: in a slow moment the game sees the press later than this page, and it would choose the menu's first line. */
		covers: () => (gone && !padDown() ? '' : 'yes'),
		/** Where the living picture is just now (seconds): the menu's own film goes on from there. */
		film: () => (film.isConnected && film.classList.contains('on') ? film.currentTime : 0),
		full: () => (CAN_FILL ? (document.fullscreenElement ? 'on' : 'off') : ''),
		setFull,
		/** 'yes' once after the page was hidden. */
		away: () => {
			const was = left ? 'yes' : '';
			left = false;
			return was;
		},
	};
})();
