// The sound effects: steps, strikes, wolves, fires, menus. Like the music (index.music.js) the page plays them, on the browser's own
// clock, so they never crackle when the game is busy. scripts/audio/sound.gd calls play() with a name, how loud, how far to the left or
// right, and how fast; loop() keeps the wind, the fires and the brook going and moves them as he walks.
// index.sound.json says where in the two files each take of each effect is. The files begin with a tick, and all places are counted from
// it: some browsers put a little silence in front of a decoded file.
'use strict';
window.LofiSound = (() => {
	const MOST = 28; // voices at once
	const APART = 0.03; // seconds between two of the same name

	let ctx = null;
	let out = null; // the volume
	let veil = null;
	let level = 1;
	let veiled = false;
	let map = null; // index.sound.json
	const bank = []; // the two decoded files: { buffer, tick }, and after them those that only some players need (also)
	const asked = {}; // which of those are on their way
	const last = {}; // name -> { take, at }
	const loops = {}; // name -> { gain, pan }
	const heard = {}; // name -> how often (for the tests)
	let voices = 0;

	async function load() {
		// (he may press something before the page knows its own list of files: wait for it, or the whole visit stays silent)
		while (window.LofiLoader && !window.LofiLoader.sounds()) await new Promise((ok) => setTimeout(ok, 200));
		const files = window.LofiLoader?.sounds();
		if (!files) return;
		map = files.map;
		for (let i = 0; i < files.list.length; i += 1) {
			const buffer = await ctx.decodeAudioData(await (await window.LofiLoader.keep(files.list[i])).arrayBuffer());
			bank[i] = { buffer, tick: tickOf(buffer) - map.mark };
		}
	}

	// The storyteller (scripts/story/picture_story.gd): one file with all his lines, only decoded while he tells.
	let speech = null; // the promise of it
	let told = null; // { buffer, tick } once it is there
	let line = null; // { s, g }: what he says now
	let turn = 0;

	function fetchSpeech() {
		const v = window.LofiLoader?.sounds()?.voice;
		if (!v || !ctx) return null;
		speech ||= window.LofiLoader.keep(v)
			.then((blob) => blob.arrayBuffer())
			.then((bytes) => ctx.decodeAudioData(bytes))
			.then((buffer) => (told = { buffer, tick: tickOf(buffer) - v.mark }))
			.catch((err) => {
				console.warn('the storyteller:', err);
				speech = null;
			});
		return speech;
	}

	/** Sounds that only some players need (Lofi's golem): a file of its own, fetched once somebody asks for it. */
	async function also(id) {
		if (asked[id]) return;
		asked[id] = true;
		while (!map || bank.length < 2) await new Promise((ok) => setTimeout(ok, 300));
		const f = window.LofiLoader?.sounds()?.more?.[id];
		if (!f) return;
		const buffer = await ctx.decodeAudioData(await (await window.LofiLoader.keep(f)).arrayBuffer());
		bank.push({ buffer, tick: tickOf(buffer) - map.mark });
		for (const [name, takes] of Object.entries(f.takes)) map.takes[name] = [bank.length - 1, ...takes];
	}

	/** Where the file's tick is (some browsers put a little silence in front of a decoded file). */
	function tickOf(buffer) {
		const x = buffer.getChannelData(0);
		let top = 0;
		const until = Math.min(x.length, buffer.sampleRate * 0.33);
		for (let k = 1; k < until; k += 1) if (Math.abs(x[k]) > Math.abs(x[top])) top = k;
		return top / buffer.sampleRate;
	}

	const wide = () => Math.min(20000, ctx.sampleRate / 2); // (as in index.music.js)
	window.LofiMusic?.opened((c) => {
		ctx = c;
		out = ctx.createGain();
		out.gain.value = level * level;
		veil = ctx.createBiquadFilter();
		veil.type = 'lowpass';
		veil.frequency.value = wide();
		const roof = ctx.createDynamicsCompressor(); // many blows at once: pressed together, never torn
		roof.threshold.value = -9;
		roof.ratio.value = 8;
		roof.attack.value = 0.002;
		roof.release.value = 0.12;
		veil.connect(out).connect(roof).connect(ctx.destination);
		load().catch((err) => console.warn('sounds:', err));
	});

	function wire(gain, pan, through) {
		const g = ctx.createGain();
		g.gain.value = gain;
		if (ctx.createStereoPanner) {
			const p = ctx.createStereoPanner();
			p.pan.value = pan;
			g.connect(p).connect(through);
			return [g, p];
		}
		g.connect(through);
		return [g, null];
	}

	return Object.freeze({
		also: (id) => {
			also(id).catch((err) => console.warn('sounds:', id, err));
		},
		/** through = 'menu': a sound of the menus themselves, not dulled while one is open. */
		play(name, gain = 1, pan = 0, rate = 1, through = '') {
			heard[name] = (heard[name] || 0) + 1;
			const t = map?.takes[name];
			const b = t && bank[t[0]];
			if (!b || ctx.state !== 'running' || level <= 0 || gain < 0.004 || voices >= MOST) return;
			const was = last[name];
			if (was && ctx.currentTime - was.at < APART) return;
			const n = t.length - 1;
			let take = Math.floor(Math.random() * n);
			if (n > 1 && take === was?.take) take = (take + 1) % n;
			last[name] = { take, at: ctx.currentTime };
			const [from, long] = t[take + 1];
			const s = ctx.createBufferSource();
			s.buffer = b.buffer;
			s.playbackRate.value = rate;
			const [g] = wire(gain, pan, through === 'menu' ? out : veil);
			s.connect(g);
			voices += 1;
			s.onended = () => {
				voices -= 1;
				g.disconnect();
			};
			s.start(0, Math.max(from + b.tick, 0), long + 0.02);
		},
		/** Sets how loud a loop is (0 = it fades and stops) and where it comes from. */
		loop(name, gain, pan = 0) {
			if (!map || !ctx) return;
			const l = map.loops[name];
			const b = l && bank[l[0]];
			if (!b) return;
			let v = loops[name];
			if (!v) {
				if (gain <= 0.003) return;
				const s = ctx.createBufferSource();
				s.buffer = b.buffer;
				s.loop = true;
				s.loopStart = l[1] + b.tick;
				s.loopEnd = l[1] + b.tick + l[2];
				const [g, p] = wire(0, pan, veil);
				s.connect(g);
				s.start(0, s.loopStart + Math.random() * l[2]);
				v = loops[name] = { s, g, p };
			}
			v.g.gain.setTargetAtTime(gain, ctx.currentTime, 0.25);
			v.p?.pan.setTargetAtTime(pan, ctx.currentTime, 0.25);
			if (gain <= 0.003) {
				v.s.stop(ctx.currentTime + 1.5);
				delete loops[name];
			}
		},
		/** The storyteller: ready() fetches his file ('' = there is none, or no sound yet), say() lets him speak one line and stops
		 *  the last one, say('') stops him, tell(false) lets go of the file. */
		ready() {
			if (told) return 'yes';
			return fetchSpeech() ? 'coming' : '';
		},
		say(name) {
			const mine = ++turn;
			if (line) {
				line.g.gain.setTargetAtTime(0, ctx.currentTime, 0.05);
				line.s.stop(ctx.currentTime + 0.4);
				line = null;
				window.LofiMusic?.under?.(0);
			}
			const at = name && window.LofiLoader?.sounds()?.voice?.lines[name];
			if (!at || !ctx) return;
			heard[name] = (heard[name] || 0) + 1;
			fetchSpeech()?.then(() => {
				if (mine !== turn || !told) return;
				const s = ctx.createBufferSource();
				const g = ctx.createGain();
				s.buffer = told.buffer;
				s.connect(g).connect(out);
				s.start(0, Math.max(at[0] + told.tick, 0), at[1] + 0.05);
				line = { s, g };
				window.LofiMusic?.under?.(at[2] || 0, at[3] || 0);
				s.onended = () => {
					if (line?.s !== s) return;
					line = null;
					window.LofiMusic?.under?.(0);
				};
			});
		},
		quiet() {
			speech = null;
			told = null;
		},
		/** 0..1, as it is heard. */
		volume(v) {
			level = v;
			if (ctx) out.gain.setTargetAtTime(v * v, ctx.currentTime, 0.05);
		},
		/** A menu lies over the game. */
		soft(on) {
			veiled = on;
			if (ctx) veil.frequency.setTargetAtTime(veiled ? 480 : wide(), ctx.currentTime, 0.12);
		},
		/** For the tests. */
		state: () => JSON.stringify({ loaded: bank.length, telling: !!line, ticks: bank.map((b) => +b.tick.toFixed(4)), voices, heard, loops: Object.fromEntries(Object.entries(loops).map(([k, v]) => [k, +v.g.gain.value.toFixed(3)])) }),
	});
})();
