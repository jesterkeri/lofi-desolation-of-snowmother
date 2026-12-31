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
	const APPLE = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1); // every browser there is Safari inside
	const STORE = 'lofi-game';
	const PANE = /\bClaude\//.test(ua); // the browser pane of the Claude app
	// <site>/?judge: for whoever judges the game and has a few minutes (scripts/story/judge.gd, scripts/ui/judge_page.gd). (?survival=open is the link from before.)
	const link = new URLSearchParams(location.search);
	const JUDGE = link.has('judge') || link.get('survival') === 'open';
	// The hackathon's form holds the normal link and can't be changed any more. So as long as the game is judged, that one shows the way over: a plate on this screen, and
	// "For judges" in the game's menu (Judge.door). Not for a friend's challenge.
	const JUDGING = true; // false once the results are out
	const DOOR = JUDGING && !JUDGE && !link.has('beat');
	// On a computer the people of the village and the opening come after the menu there, because the story is only one of the stops. First comes what the other stops need.
	const STOPS = ['late_arena.pck', 'late_mammoth.pck', 'late_band.pck', 'late_wolves.pck', 'late_vine.pck', 'late_story.pck', 'late_villagers.pck', 'late_road.pck', 'late_open.pck'];
	// The mammoth and those who fight it come as phones get them then: a third of the size, and at the size they are shown hardly softer.
	const SMALL = JUDGE ? ['late_mammoth.pck', 'late_band.pck'] : [];
	const QUIET = 20000; // ms without a single byte before a download is started again
	const PART = 4 * 1024 * 1024; // iPhones: a file is kept in parts of this many bytes
	const CALM = 5; // iPhones: seconds in the menu or the game before the rest of the drawings comes in
	const $ = (id) => document.getElementById(id);
	const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
	const mb = (n) => Math.max(1, Math.round(n / 1e6));

	let list = null;
	let store = null; // the browser's storage, or null when it has none (some private windows)
	let engine = null;
	let isReady = false;
	let landed = 0; // files handed over to the game so far
	let gone = false; // this screen has let him through to the game's own menu
	// An iPhone closes a page that takes too much memory (about 1.5 GB, older ones less) and opens it again by itself; when that happens twice it says
	// "A problem repeatedly occurred" (24 Dec: the game never started there). So the page notes how far it got. When it finds a note only seconds old,
	// it has just been closed: it starts again with less, and says so.
	const NOTE = 'lofi-was-here';
	const LESS = 'lofi-light';
	let light = 0; // 0 as made for phones, 1 less, 2 as little as it can
	let stopped = ''; // how far it got the last time
	let far = '';
	function note(where) {
		if (!PHONE) return;
		far = where;
		try {
			if (where && !document.hidden) localStorage.setItem(NOTE, JSON.stringify({ where, light, at: Date.now() }));
			else localStorage.removeItem(NOTE);
		} catch {
			// no storage: then it can't know
		}
	}
	if (PHONE) {
		try {
			const last = JSON.parse(localStorage.getItem(NOTE) || 'null');
			const kept = JSON.parse(localStorage.getItem(LESS) || 'null');
			if (kept && Date.now() < kept.until) light = kept.light;
			if (last && Date.now() - last.at < 25000) {
				light = Math.min(Math.max(last.light, light) + 1, 2);
				stopped = last.where;
				localStorage.setItem(LESS, JSON.stringify({ light, until: Date.now() + 14 * 864e5 })); // this phone: two weeks without trying the full one again
			}
		} catch {
			// (the same)
		}
		setInterval(() => far && !document.hidden && note(far), 5000);
		addEventListener('pagehide', () => note('')); // he leaves: that is no accident
		document.addEventListener('visibilitychange', () => note(far)); // (nor is another tab in front: a second visit seconds later must not take this one for closed by the phone)
		addEventListener('pageshow', (event) => event.persisted && note('playing'));
	}
	// The screen of an iPhone has three dots for every point. Everything the size of the screen is there several times over, and nobody sees the third dot.
	if (APPLE || light) {
		const real = window.devicePixelRatio || 1;
		const most = [2, 1.5, 1][light];
		if (real > most) Object.defineProperty(window, 'devicePixelRatio', { get: () => most, configurable: true });
	}

	const bar = { have: 0, all: 1, fresh: 0 }; // bytes: in, needed, and how many of the needed ones have to come over the network
	const later = {}; // file -> 0..1
	const inHand = {}; // the menu's song and the effects, loaded with the rest on the slider: file -> blob
	const onWay = {}; // the same while they come: file -> [promise of its blob or null, what fulfils it]
	const SOUND_WAIT = 5000; // ms: nobody waits longer than that for sounds alone (29 Dec: a broken line brought the last 4 MB of them in two minutes)
	const wanted = []; // files the game has asked for: they go before the others
	const ahead = {}; // later files that are fetched before their turn: file -> promise of its bytes
	const underway = new Set(); // later files that somebody is fetching
	const sleepers = []; // lines with nothing to do: want() wakes them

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
	if (JUDGE) $('load-judge').hidden = false; // what there is to see, to be read meanwhile
	$('load-judges').hidden = !DOOR;
	film.addEventListener('playing', () => film.classList.add('on'), { once: true });
	if (light) film.remove();

	/** The game's own menu takes over. */
	function leave() {
		gone = true;
		$('load').classList.add('gone');
		$('canvas').focus();
		note('playing');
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
		$('load-way')?.style.setProperty('--p', p.toFixed(4)); // (sounds that come late find it gone)
		if (bar.fresh) show(`Loading ${mb(bar.have)} of ${mb(bar.all)} MB`);
	}

	function failed(err) {
		console.error(err);
		$('load').className = 'failed';
		show(navigator.onLine === false ? 'No internet connection' : "The game couldn't load", 'Check your connection, then load the page again. What is already here is kept.');
	}

	// A phone that is held upright. The game lies on its side, and in the menu there is nothing to be read that way.
	const upright = () => PHONE && Math.min(screen.width, screen.height) < 600 && innerHeight > innerWidth * 1.1;
	const controls = () =>
		upright()
			? 'Turn your phone sideways to play.'
			: PHONE
			? 'Left thumb: run.  Right side: attack, roll, flash step, sprint.'
			: 'Mouse: left runs, right attacks.  Keys: W A S D and J.  Space: roll.  Q: flash step.  Controllers work too.';

	// --- the files ----------------------------------------------------------------------------

	const pick = (name) => {
		const f = list.files[name];
		return { name, file: name, ...f, ...((PHONE || SMALL.includes(name)) && f.phone ? f.phone : {}), ...(APPLE && f.apple ? f.apple : {}) };
	};
	const key = (f) => `${f.file}?${f.hash}`;

	/** Gives the game a file. Its file system would make a second copy of all these megabytes and leave the first to the browser to clear away. */
	function hand(path, bytes) {
		const P = Uint8Array.prototype;
		const real = P.slice;
		P.slice = function (a = 0, b = this.length) {
			return a === 0 && b === this.length ? this : real.call(this, a, b);
		};
		try {
			engine.copyToFS(path, bytes);
		} finally {
			delete P.slice;
		}
		landed += 1;
	}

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
		let best = 0; // as far as it has ever come: only what goes beyond that is progress (a line that always breaks at the same place would try for ever)
		let tight = f.br; // the same file, squeezed harder beforehand; the browser opens it, if the server says what it is
		for (let tries = 0; ; ) {
			const stop = new AbortController();
			let quiet = setTimeout(() => stop.abort(), QUIET);
			try {
				let r = await fetch(`${f.at || ''}${tight || f.file}?v=${f.hash}`, {
					cache: 'no-store', // we keep it ourselves
					signal: stop.signal,
					headers: have && !f.down ? { Range: `bytes=${have}-` } : {},
				});
				if (tight && !(r.ok && r.headers.get('content-encoding') === 'br')) {
					r.body?.cancel().catch(() => {});
					r = await fetch(`${f.at || ''}${f.file}?v=${f.hash}`, { cache: 'no-store', signal: stop.signal });
				}
				tight = ''; // (whatever goes wrong now: the next try takes the plain one)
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
					if (have > best) {
						best = have;
						tries = 0;
					}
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

	/** The same in a worker beside the page: while the game wakes up the page itself is busy for seconds and would read nothing.
	 *  read: its bytes come along, read by the worker too. Gives [blob, bytes]. */
	function besides(f, onBytes, read = false) {
		return new Promise((ok, no) => {
			const alone = () => download(f, onBytes).then((blob) => ok([blob]), no); // no workers here: then on the page after all
			let one;
			try {
				const text = `const QUIET = ${QUIET}, wait = ${wait}, download = ${download}; onmessage = async ({ data }) => { let n = 0, told = 0; const say = (v) => { n += v; if (Date.now() - told > 200) { told = Date.now(); postMessage({ n }); n = 0; } }; try { const blob = await download(data, say); const bytes = data.read && (await blob.arrayBuffer().catch(() => null)); postMessage({ n, blob, bytes }, bytes ? [bytes] : []); } catch (err) { postMessage({ n: 0, bad: String(err) }); } };`;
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
				if (data.bad && !had) return back();
				if (data.bad) { // it did come in, and then the connection was gone for good
					one.terminate();
					onBytes(-had);
					return no(new Error(data.bad));
				}
				had += data.n;
				onBytes(data.n);
				if (data.blob) {
					one.terminate();
					ok([data.blob, data.bytes]);
				}
			};
			const { file, hash, size, down, br } = f;
			one.postMessage({ file, hash, size, down, br, read, at: new URL('.', location.href).href });
		});
	}

	/** iPhones: a file as one piece of memory, and no second copy of it anywhere (24 Dec: in Safari every byte lay there about five times: as the
	 *  pieces that came in, as a blob, as what goes into the browser's storage, as what the game gets, and as waste nobody had cleared away yet).
	 *  All of that now happens in a worker of its own that is closed when the file is there, so whatever it leaves behind is gone at once. It keeps the
	 *  file in the browser's storage in parts, which are small enough to go there without more copies, and picks up after the last part it finds. */
	function whole(f, onBytes) {
		const text = `const QUIET = ${QUIET}, STORE = ${JSON.stringify(STORE)}, PART = ${PART}, wait = ${wait};
			onmessage = async ({ data: f }) => {
				let told = 0, n = 0;
				const say = (v) => { n += v; if (Date.now() - told > 150) { told = Date.now(); postMessage({ n }); n = 0; } };
				const store = await caches.open(STORE).catch(() => null);
				const name = (i) => f.key + '&part=' + i;
				const all = new Uint8Array(f.size);
				let have = 0, safe = 0; // bytes here, and how many of them are in the browser's storage
				let best = 0; // as far as it has ever come (see download)
				while (store && have < f.size) {
					const hit = await store.match(name(have / PART)).catch(() => null);
					const part = hit && new Uint8Array(await hit.arrayBuffer().catch(() => new ArrayBuffer(0)));
					if (!part || part.length !== Math.min(PART, f.size - have)) break;
					all.set(part, have);
					have += part.length;
					say(part.length);
				}
				safe = have;
				const save = async () => {
					while (store && (have - safe >= PART || (have === f.size && safe < have))) {
						const end = Math.min(safe + PART, f.size);
						await store.put(name(safe / PART), new Response(all.slice(safe, end))).catch(() => {});
						safe = end;
					}
				};
				for (let tries = 0; have < f.size; ) {
					const stop = new AbortController();
					let quiet = setTimeout(() => stop.abort(), QUIET);
					try {
						const r = await fetch(f.at + f.file + '?v=' + f.hash, { cache: 'no-store', signal: stop.signal, headers: have && !f.down ? { Range: 'bytes=' + have + '-' } : {} });
						if (!r.ok) throw new Error(f.file + ': ' + r.status);
						if (have && r.status !== 206) { say(-have); have = safe = 0; }
						const from = r.body.getReader();
						for (;;) {
							const { done, value } = await from.read();
							if (done) break;
							clearTimeout(quiet);
							quiet = setTimeout(() => stop.abort(), QUIET);
							if (have + value.length > f.size) { say(-have); have = safe = 0; throw new Error(f.file + ': too long'); }
							all.set(value, have);
							have += value.length;
							say(value.length);
							if (have > best) { best = have; tries = 0; }
							if (have - safe >= PART) { clearTimeout(quiet); await save(); quiet = setTimeout(() => stop.abort(), QUIET); }
						}
						if (have < f.size) throw new Error(f.file + ': ' + have + ' of ' + f.size);
					} catch (err) {
						tries += 1;
						if (tries > 8) { postMessage({ n: -have, bad: String(err) }); return; }
						await wait(Math.min(400 * 2 ** tries, 8000));
					} finally {
						clearTimeout(quiet);
					}
				}
				await save();
				postMessage({ n, bytes: all.buffer }, [all.buffer]);
			};`;
		return new Promise((ok, no) => {
			let had = 0;
			const alone = () => {
				onBytes(-had);
				take(f, onBytes).then((blob) => blob.arrayBuffer()).then(ok, no);
			};
			let one;
			try {
				one = new Worker(URL.createObjectURL(new Blob([text], { type: 'text/javascript' })));
			} catch {
				alone(); // no workers here
				return;
			}
			one.onerror = () => {
				one.terminate();
				alone();
			};
			one.onmessage = ({ data }) => {
				had += data.n;
				onBytes(data.n);
				if (!data.bad && !data.bytes) return;
				one.terminate();
				if (data.bytes) ok(data.bytes);
				else no(new Error(data.bad));
			};
			const { file, hash, size, down } = f;
			one.postMessage({ file, hash, size, down, key: new URL(key(f), location.href).href, at: new URL('.', location.href).href });
		});
	}

	/** A file, from the browser's storage or the network. read: as bytes; they are read before the file is saved, for the disk is slow while it writes. */
	async function take(f, onBytes, how = download, read = false) {
		const kept = await saved(f);
		if (kept) {
			onBytes(f.size);
			return read ? kept.arrayBuffer() : kept;
		}
		const [blob, all] = how === besides ? await besides(f, onBytes, read) : [await how(f, onBytes)];
		const bytes = read ? all || (await blob.arrayBuffer()) : blob;
		if (store) store.put(key(f), new Response(blob)).catch(() => {}); // a full disk: play without saving
		return bytes;
	}

	/** Files of older versions go. */
	async function tidy() {
		if (!store) return;
		const now = new Set([...Object.values(list.files).flatMap((f) => [f, f.phone, f.apple]), ...Object.values(list.songs || {}).flat(), ...(list.sounds?.list || []), ...Object.values(list.sounds?.more || {}), list.sounds?.voice].filter(Boolean).map((f) => f.hash));
		for (const old of await store.keys()) {
			if (!now.has(new URL(old.url).search.slice(1).split('&')[0])) await store.delete(old);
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

	/** Chrome and Edge on a computer: they keep every shader program they have made, for the whole browser. So while the files still come in, a worker makes
	 *  the ones the game needs at its start, in a drawing context that nobody sees, and the engine finds them ready (index.shaders.json, written by
	 *  tools/shaders_json.mjs). A program that isn't among them, or was made for another graphics card, is made by the engine as before. */
	function shadersAhead() {
		if (PHONE || !/Chrome\//.test(ua) || !window.Worker || !window.OffscreenCanvas) return;
		const text = `onmessage = async ({ data }) => {
			try {
				const gl = new OffscreenCanvas(4, 4).getContext('webgl2', { alpha: false, depth: true, stencil: false, antialias: false, preserveDrawingBuffer: true, powerPreference: 'default' });
				const how = gl && gl.getExtension('KHR_parallel_shader_compile');
				if (!how) return;
				const list = await (await fetch(data)).json();
				for (const name of list.extensions) gl.getExtension(name); // (the very ones the engine asks for: they count for whether it is the same program)
				const texts = list.texts.map((t) => t.map(([from, n]) => list.lines.slice(from, from + n).join('\\n')).join('\\n'));
				const wait = () => new Promise((ok) => setTimeout(ok, 4));
				const make = async ([v, f]) => {
					const p = gl.createProgram();
					const both = [[gl.VERTEX_SHADER, v], [gl.FRAGMENT_SHADER, f]].map(([kind, i]) => {
						const s = gl.createShader(kind);
						gl.shaderSource(s, texts[i]);
						gl.compileShader(s);
						gl.attachShader(p, s);
						return s;
					});
					gl.linkProgram(p);
					gl.flush();
					while (!gl.isContextLost() && !gl.getProgramParameter(p, how.COMPLETION_STATUS_KHR)) await wait();
					gl.getProgramParameter(p, gl.LINK_STATUS);
					both.forEach((s) => gl.deleteShader(s));
					gl.deleteProgram(p);
				};
				const line = async () => { while (list.programs.length) await make(list.programs.shift()); };
				await Promise.all([line(), line(), line()]);
				gl.getExtension('WEBGL_lose_context')?.loseContext();
			} catch {}
			close();
		};`;
		try {
			new Worker(URL.createObjectURL(new Blob([text], { type: 'text/javascript' }))).postMessage(new URL('index.shaders.json', location.href).href);
		} catch {
			// then the engine makes them all itself
		}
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
				const stop = new AbortController();
				const quiet = setTimeout(() => stop.abort(), QUIET);
				try {
					const answer = await fetch('index.files.json', { cache: 'no-store', signal: stop.signal });
					if (!answer.ok) throw new Error(`index.files.json: ${answer.status}`);
					list = await answer.json();
				} finally {
					clearTimeout(quiet);
				}
			} catch (err) {
				if (tries >= 5) throw err;
				await wait(500 * tries);
			}
		}
		await openStore();

		// How much is there to do? A file's share of the bar is what it weighs on the wire.
		let first = list.must.filter((name) => !(light && name === 'late_title.pck')); // (the menu then shows the still picture)
		if (JUDGE && !PHONE) {
			const soon = STOPS.filter((name) => list.files[name]);
			first = first.filter((name) => !soon.includes(name));
			list.later = [...soon, ...list.later.filter((name) => !soon.includes(name))];
		}
		if (light) list.later = list.later.filter((name) => name !== 'late_turns.pck');
		// somebody sent him a score to beat: he goes straight to the wolves, so they belong on the slider too
		if (link.has('beat') && list.files['late_wolves.pck'] && !first.includes('late_wolves.pck')) first.push('late_wolves.pck');
		// the judges' link: what the mammoth needs is under way before the engine wakes up
		const soon = JUDGE && !PHONE ? STOPS.slice(0, 3).filter((name) => list.files[name]) : [];
		for (const name of first) later[name] = 1; // (rest() leaves these alone)
		// The menu's song and the sound effects too, so that they are there when the menu opens (24 Dec: the song came five seconds after it).
		const tunes = [(list.songs?.title || [])[0], ...(list.sounds?.list || [])].filter(Boolean).map((f) => ({ ...f, name: f.file, tune: true }));
		const must = [...first.map(pick), ...tunes];
		const weight = (f) => (!APPLE && f.wire) || f.down || f.size;
		const here = await Promise.all(must.map(async (f) => !!(store && (await store.match(APPLE ? `${key(f)}&part=${Math.ceil(f.size / PART) - 1}` : key(f)).catch(() => null)))));
		bar.all = must.reduce((n, f) => n + weight(f), 0);
		bar.fresh = must.reduce((n, f, i) => n + (here[i] ? 0 : weight(f)), 0);
		if (bar.fresh) show('Loading', store ? 'Only the first time. It is saved in your browser, so next time is quick.' : '');
		else show('Loading from your browser', controls());
		if (stopped) show('Loading', `The phone closed the game (${stopped}). It starts again with smaller pictures.`);
		note('while loading');
		for (const f of tunes) {
			let fulfil;
			onWay[f.file] = [new Promise((ok) => (fulfil = ok)), fulfil];
		}
		const heard = (f, blob) => {
			if (blob) inHand[f.file] = blob;
			onWay[f.file][1](blob || null);
		};

		let started;
		const running = new Promise((ok) => (started = ok));
		if (APPLE) {
			const go = (f) => whole(f, (n) => {
				bar.have += (n * weight(f)) / f.size;
				paint();
			});
			no3D();
			engine = new Engine({ ...config, focusCanvas: false });
			await wake(await go(pick('index.wasm')));
			for (const f of must) {
				if (f.name === 'index.wasm' || f.tune) continue;
				hand(f.name === 'index.pck' ? f.name : `/late/${f.name}`, await go(f));
			}
			const sounds = async () => {
				for (const f of tunes) {
					const bytes = await go(f).catch(() => null); // (without its music the game still starts)
					heard(f, bytes && new Blob([bytes]));
				}
			};
			await Promise.race([sounds(), wait(SOUND_WAIT)]);
			bar.have = bar.all;
			bar.fresh = 0;
			paint();
			show('Waking up the village', controls());
			await begin(config);
			started();
			rest(running);
			tidy().catch(() => {});
			return;
		}

		// Three at a time, the engine first (it can wake up while the rest comes in), then the big ones, and the sounds last: the game can start without them, and on a phone
		// three slow songs held up the last file it can't start without. On computers in workers beside the page: it stands still now and then, and would read nothing meanwhile.
		const got = {};
		const queue = [...must].sort((a, b) => !!a.tune - !!b.tune || weight(b) - weight(a));
		if (!PHONE) {
			queue.unshift(...queue.splice(queue.findIndex((f) => f.name === 'index.wasm'), 1));
			if (bar.fresh > 2e7) shadersAhead();
		}
		const come = (f) => take(f, (n) => {
			bar.have += (n * weight(f)) / f.size;
			paint();
		}, PHONE ? download : besides, !PHONE && !f.tune && f.name !== 'index.wasm');
		let awake;
		let lacking = must.length - tunes.length; // so many are not here yet without which there is no game
		let enough;
		const playable = new Promise((ok) => (enough = ok));
		const line = async () => {
			for (let f; (f = queue.shift()); ) {
				const got1 = come(f);
				if (f.tune) {
					heard(f, await got1.catch(() => null)); // (without its music the game still starts)
					continue;
				}
				if (f.name === 'index.wasm' && !PHONE) {
					const program = await got1;
					no3D();
					engine = new Engine({ ...config, focusCanvas: false });
					awake = wake(program);
					awake.catch(() => {}); // (waited for below)
				} else got[f.name] = await got1;
				lacking -= 1;
				if (!lacking) enough();
			}
		};
		await Promise.race([Promise.all([line(), line(), line()]), playable.then(() => wait(SOUND_WAIT))]);
		bar.have = bar.all;
		bar.fresh = 0;
		paint();
		show('Waking up the village', controls());
		for (const name of soon) (ahead[name] = fetchLater(name)).catch(() => {}); // (all at once: until the engine is awake the page has no time to begin another)
		rest(running);
		await wait(40); // (the browser draws this once more before the engine takes all its time)
		for (let i = 0; i < 40 && soon.some((name) => !later[name]); i += 1) await wait(20); // (and those have to be under way by then)

		if (PHONE) {
			no3D();
			engine = new Engine({ ...config, focusCanvas: false });
			awake = wake(got['index.wasm']);
			delete got['index.wasm'];
		}
		await awake;
		for (const name of Object.keys(got)) {
			hand(name === 'index.pck' ? name : `/late/${name}`, PHONE ? await got[name].arrayBuffer() : got[name]);
			delete got[name];
		}
		await begin(config);
		started();
		tidy().catch(() => {});
	}

	/** The engine asks for its own file: hand it the one we have. */
	async function wake(program) {
		note('while the engine started');
		const net = window.fetch;
		window.fetch = (what, how) => {
			if (what !== 'index.wasm') return net.call(window, what, how);
			return Promise.resolve(new Response(APPLE ? '' : program, { headers: { 'Content-Type': 'application/wasm' } }));
		};
		// Safari keeps three copies of a program that comes to it as a stream (110 MB more, 24 Dec): on iPhones it gets it in one piece
		const stream = WebAssembly.instantiateStreaming;
		if (APPLE) {
			WebAssembly.instantiateStreaming = (_, imports) => {
				const bytes = program;
				program = null;
				return WebAssembly.instantiate(bytes, imports);
			};
		}
		try {
			await engine.init('index');
		} finally {
			window.fetch = net;
			WebAssembly.instantiateStreaming = stream;
		}
	}

	async function begin(config) {
		note('while the village woke up');
		// (the page plays all music and sounds itself: the engine's own sound machine would only mix silence, and Safari has trouble with it)
		await engine.start({ args: ['--main-pack', 'index.pck', ...(APPLE ? ['--audio-driver', 'Dummy'] : []), ...(config.args || [])] });
	}

	/** One of the files for later, in one piece. */
	async function fetchLater(name) {
		const f = pick(name);
		let n = 0;
		const in_ = (b) => {
			n += b;
			later[name] = Math.min(n / f.size, 0.999);
		};
		return APPLE ? whole(f, in_) : take(f, in_, besides, true);
	}

	/** The rest, one after another, while he already walks about; what the game asks for (want) goes first. Never gives up, and never ends.
	 *  running: from when on the game can take a file. asked: a second line beside it, only for what the game asks for (and what of that didn't come at once), so that a big file
	 *  which nobody waits for doesn't hold it up. Computers only: two files at once take more memory. */
	async function rest(running, asked = false) {
		const queue = asked ? [] : [...list.later];
		if (!asked && !PHONE) rest(running, true);
		if (APPLE) {
			// starting takes the most memory of all, and Safari needs some seconds to clear it away: the rest waits for that
			const calm = [];
			await running;
			while (calm.length < CALM && !wanted.length) {
				await wait(1000);
				if (gone && !document.hidden) calm.push(1);
			}
		}
		for (;;) {
			const asked1 = wanted.shift();
			const name = asked1 || queue.shift();
			if (!name) {
				await new Promise((ok) => sleepers.push(ok));
				continue;
			}
			if (later[name] === 1 || underway.has(name)) continue;
			underway.add(name);
			try {
				const bytes = await (ahead[name] || fetchLater(name));
				delete ahead[name];
				await running;
				hand(`/late/${name}`, bytes);
				later[name] = 1;
			} catch (err) {
				// It holds up nobody else: the others may well be there. One that the game has asked for comes again after the next, the rest at the end of the line.
				delete ahead[name];
				underway.delete(name);
				later[name] = 0;
				console.warn(`${name}: trying again`, err);
				queue.splice(asked1 ? 1 : queue.length, 0, name);
				if (!wanted.length && queue.length === 1) await Promise.race([wait(5000), new Promise((ok) => sleepers.push(ok))]); // (nothing else to do)
			}
		}
	}

	/** Is a button of a controller held down just now? */
	const padDown = () => !PHONE && [...(navigator.getGamepads?.() || [])].some((p) => p?.buttons.some((b) => b.pressed));

	/** The game calls this when its first pictures are drawn. */
	function ready() {
		if (isReady) return;
		isReady = true;
		note('in the menu');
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
			if (event?.target?.closest?.('#fill, #fill-how, #fill-swipe, #load-judges')) return; // (that is for the other button)
			clearInterval(pads);
			for (const k of KINDS) removeEventListener(k, go, true);
			event?.stopPropagation(); // this press is for this screen, not for the game
			event?.preventDefault();
			// a browser sends a tap once more as a mouse click, a moment later: this screen still catches it, or it would choose
			// whatever lies under the finger in the main menu
			$('load').style.pointerEvents = 'auto';
			setTimeout(() => ($('load').style.pointerEvents = 'none'), 450);
			if (PHONE) {
				// One that is busy just then, going full screen, can send that click much later. So at first the game hears no mouse there, only fingers.
				const copies = ['mousemove', 'mousedown', 'mouseup', 'click'];
				const catchIt = (e) => e.target === $('canvas') && e.stopImmediatePropagation();
				for (const k of copies) addEventListener(k, catchIt, true);
				setTimeout(() => copies.forEach((k) => removeEventListener(k, catchIt, true)), 4000);
				wholeScreen();
			}
			leave();
		}
		for (const k of KINDS) addEventListener(k, go, true);
	}

	/** Phones: no browser bars, lying on the side. iPhones allow it to no page: there one swipe helps (bars). */
	async function wholeScreen() {
		if (bars) return;
		try {
			if (page.requestFullscreen) await page.requestFullscreen({ navigationUI: 'hide' });
			else await page.webkitRequestFullscreen(); // (older iPads)
			await screen.orientation.lock('landscape');
		} catch {
			// not allowed here: the game asks to turn the phone if it has to
		}
	}

	// While he plays: full screen from the game's menu, and whether he was away.
	const page = document.documentElement;
	const CAN_FILL = !!(document.fullscreenEnabled && page.requestFullscreen); // (not on iPhones)

	// An iPhone gives no page the whole screen, only videos get that (Safari 27.3, December 2026). But its browsers put their bars away, all but a thin strip, once the page is
	// scrolled. So the page is taller than the screen there (html.tall in index.loading.css), and one swipe up does it. It is asked for once, in the first menu, and again whenever
	// he presses "Full screen".
	let bars = null;
	if (/iPhone|iPod/i.test(ua) && navigator.standalone !== true) {
		page.classList.add('tall');
		const [most, least] = ['fill-most', 'fill-least'].map((id) => {
			const ruler = document.body.appendChild(Object.assign(document.createElement('div'), { id }));
			return () => ruler.offsetHeight;
		});
		const sheet = $('fill-swipe');
		const [later_, none] = sheet.querySelectorAll('button');
		let asked = false; // it was he who asked for it
		let before = 0; // how high the page was then
		let grew = [0, 0]; // [width, height] after a swipe that helped: that counts more than what the browser promises
		let settled = 0;
		const close = () => {
			clearTimeout(settled);
			sheet.hidden = true;
			page.classList.remove('swipe');
			$('canvas').focus();
		};
		bars = {
			lying: () => innerWidth > innerHeight,
			/** Can they go away at all? (In the browser inside another app they often can't.) */
			can: () => most() - least() > 8,
			away: () => most() - least() > 8 && innerHeight >= (grew[0] === innerWidth ? grew[1] : most()) - 3,
			ask: (byHim) => {
				asked = byHim;
				before = innerHeight;
				scrollTo(0, 0);
				sheet.hidden = false;
				page.classList.add('swipe');
			},
		};
		addEventListener('scroll', () => {
			if (sheet.hidden || scrollY < 40) return;
			clearTimeout(settled);
			settled = setTimeout(() => {
				close(); // the finger is off again, and the browser has made its room
				if (innerHeight > before + 8) grew = [innerWidth, innerHeight];
				if (asked && !bars.away()) $('fill-how').hidden = false; // it didn't: the other way, then
			}, 500);
		}, { passive: true });
		later_.addEventListener('click', close);
		none.addEventListener('click', () => {
			close();
			$('fill-how').hidden = false;
		});
	}

	// The "Full screen" button of phones. The first tap already fills the screen where the browser lets it; whoever left that again, or whose browser didn't,
	// finds the button in the corner of every menu. On iPhones it asks for the swipe, and where that can't help it says how the game gets onto the home
	// screen, where there are no bars.
	let taken = false; // the game's own page has something in that corner
	let look = () => {};
	if (PHONE) {
		const fill = $('fill');
		const how = $('fill-how');
		const whole_ = () => !!(document.fullscreenElement || document.webkitFullscreenElement) || navigator.standalone === true || matchMedia('(display-mode: fullscreen), (display-mode: standalone)').matches || !!bars?.away();
		let owed = !!bars; // the swipe is asked for once by itself, as soon as he is in the menu with the phone on its side
		look = () => {
			const menu = isReady && (!gone || window.LofiMusic?.menu?.());
			fill.hidden = whole_() || !menu || taken;
			if (owed && gone && menu && bars.lying()) {
				owed = false;
				if (bars.can() && !bars.away()) bars.ask(false);
			}
		};
		setInterval(look, 300);
		for (const kind of ['fullscreenchange', 'webkitfullscreenchange']) document.addEventListener(kind, look);
		const STEPS = APPLE
			? ['Open Safari\'s menu beside the address and tap "Share". (Do you see a square with an arrow? That is Share.)', 'Scroll down to "Add to Home Screen" and tap "Add".', 'Start Lofi from your home screen: no bars at all.']
			: ['This browser keeps its bars. Open its menu (three dots).', 'Choose "Open in Chrome" or "Open in browser".', 'Tap "Full screen" there.'];
		how.querySelector('ol').replaceChildren(...STEPS.map((text) => Object.assign(document.createElement('li'), { textContent: text })));
		fill.addEventListener('click', async () => {
			if (bars?.can() && !bars.away()) return bars.ask(true);
			if (page.requestFullscreen || page.webkitRequestFullscreen) await wholeScreen();
			look();
			if (!whole_()) how.hidden = false;
			else $('canvas').focus();
		});
		how.querySelector('button').addEventListener('click', () => {
			how.hidden = true;
			$('canvas').focus();
		});
	}
	// Upright: the first tap turns the screen where a page may do that. Everywhere else, on iPhones and in the browsers inside other apps, the player has to, and some of those can't turn at all.
	if (PHONE) {
		const sheet = $('turn');
		let fine = false; // he goes on like this
		const see = () => {
			sheet.hidden = fine || !gone || !upright() || !window.LofiMusic?.menu?.();
			const note = $('load-note');
			if (note && !gone && /^(Left thumb|Turn your)/.test(note.textContent)) note.textContent = controls();
		};
		sheet.querySelector('p').textContent = `Nothing happens? Take off the rotation lock, or open this page in ${APPLE ? 'Safari' : 'Chrome'} itself.`;
		sheet.querySelector('button').addEventListener('click', () => {
			fine = true;
			see();
			$('canvas').focus();
		});
		addEventListener('resize', see);
		setInterval(see, 300);
	}
	// Phones: no browser there has a wallet in it, the wallet is an app of its own. Slush opens a page inside itself for a link like this one (sdk.mystenlabs.com/slush-wallet/deep-linking),
	// and there the game finds the wallet as it does on a computer. It has to be a real link under the finger: a phone doesn't open an app for less.
	if (PHONE) {
		const sheet = $('wallet-app');
		sheet.querySelector('a').href = `https://my.slush.app/browse/${location.origin}`;
		sheet.querySelector('button').addEventListener('click', () => {
			sheet.hidden = true;
			$('canvas').focus();
		});
	}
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
		/** A page of the game has something in the top left corner: the "Full screen" button stays away from there. */
		corner: (yes) => {
			taken = yes;
			look();
		},
		/** "yes" where a wallet is an app of its own (phones). open: says how the game gets into it. */
		wallet: (open) => {
			if (PHONE && open) $('wallet-app').hidden = false;
			return PHONE ? 'yes' : '';
		},
		/** 0..1: how much of a later file is here (late_wolves.pck ...). */
		progress: (name) => later[name] || 0,
		/** The game is near something whose drawings only come when they are asked for ("asked" in index.files.json). */
		want: (name) => {
			if (!list?.files[name] || later[name] || underway.has(name) || wanted.includes(name)) return;
			wanted.push(name);
			for (const wake_ of sleepers.splice(0)) wake_();
		},
		/** 0..1: how much of these files is here, weighed by their size (the judges' page). */
		part: (names) => {
			const files = names.filter((name) => list?.files[name]).map((name) => [pick(name).size, later[name] || 0]);
			const all = files.reduce((n, [size]) => n + size, 0);
			return all ? files.reduce((n, [size, have]) => n + size * have, 0) / all : 0;
		},
		/** These come before all others that have not begun yet. */
		hurry: (names) => {
			const now = names.filter((name) => list?.files[name] && !later[name] && !underway.has(name));
			for (const name of now) if (wanted.includes(name)) wanted.splice(wanted.indexOf(name), 1);
			wanted.unshift(...now);
			for (const wake_ of sleepers.splice(0)) wake_();
		},
		/** How many files the game has been given: it only looks for new ones when this has changed (late_art.gd). */
		landed: () => landed,
		phone: PHONE,
		apple: APPLE,
		/** 'yes' while the game's menu has a line that leads judges to their link. */
		door: DOOR ? 'yes' : '',
		/** 0, or 1 and 2 when the phone has just closed the page: do with less. */
		light: () => light,
		/** The songs of every scene (index.music.js), and one of them, from the browser's storage or the network. */
		songs: () => list?.songs || {},
		/** The sound effects' two files, and what is where in them (index.sound.js). */
		sounds: () => list?.sounds,
		keep: async (f) => inHand[f.file] || (await onWay[f.file]?.[0]) || take({ ...f, name: f.file }, () => {}),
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
