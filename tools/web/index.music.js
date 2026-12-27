// The music. The page plays it, not the engine: the browser decodes a song beside the game and repeats it on its own clock, so a
// slow moment in the game never makes the music stutter (Godot's single-threaded web build mixes its sound between two pictures).
//
// scripts/audio/music.gd says what is happening (the menu, the village, the road, a fight ...) by calling play(). Every scene has one
// song or several that take turns. They are listed in index.files.json ("songs": file, size, fingerprint, and in seconds `pre`, `loop`
// and `bar`) and kept in the browser like the game's other files.
// Every file starts a little before its loop and ends a little after it. A song is the same again after one loop, so wherever the
// decoder puts the first sample, the stretch from `pre` to `pre + loop` repeats without a seam.
'use strict';
window.LofiMusic = (() => {
	const AC = window.AudioContext || window.webkitAudioContext;
	const PHONE = window.LofiLoader?.phone;
	const APPLE = window.LofiLoader?.apple; // iPhones have little room for a page
	const HELD = APPLE ? (window.LofiLoader.light() ? 1 : 2) : 3; // decoded songs kept at once: one takes 20 to 35 MB
	const BLEND = 3; // seconds in which one song of a scene gives way to the next

	let ctx = null; // nothing sounds before the player has touched something: browsers don't allow it
	let main = null; // the volume
	let veil = null; // a menu lies over the game: the music sinks behind it
	let level = 1;
	let veiled = false;
	let want = ''; // the scene
	let now = null; // { scene, song, source, gain, began }: what plays, and when its loop would have started
	let turn = 0; // the timer that brings the scene's next song
	const held = new Map(); // file -> the promise of its sound
	const waiting = []; // the effects (index.sound.js) share this clock and want to know when it runs
	let bow = null; // the music bows for a moment to something loud
	let back = null; // it steps back while the storyteller speaks
	let aim = 0; // when the opening's song would have begun, on this clock: it goes along with the pictures (0 = none)
	const next = {}; // scene -> which of its songs comes next

	const songs = (scene) => window.LofiLoader?.songs()[scene] || [];

	const wide = () => Math.min(20000, ctx.sampleRate / 2); // the veil taken away (phones play with fewer samples, and nothing goes above half of them)
	function open() {
		if (ctx || !AC) return;
		ctx = new AC(PHONE ? { latencyHint: 'playback', sampleRate: APPLE ? 24000 : 32000 } : { latencyHint: 'playback' });
		main = ctx.createGain();
		main.gain.value = 0;
		veil = ctx.createBiquadFilter();
		veil.type = 'lowpass';
		veil.Q.value = -3; // no hump at its edge
		veil.frequency.value = wide();
		bow = ctx.createGain();
		back = ctx.createGain();
		veil.connect(bow).connect(back).connect(main).connect(ctx.destination);
		for (const f of waiting) f(ctx);
		set(0.05);
		go();
	}

	/** Volume and veil as they should be, reached in this many seconds. */
	function set(seconds) {
		if (!ctx) return;
		main.gain.setTargetAtTime(level * level * (veiled ? 0.5 : 1), ctx.currentTime, seconds / 4);
		veil.frequency.setTargetAtTime(veiled ? 700 : wide(), ctx.currentTime, seconds / 4);
	}

	const wake = () => {
		open();
		// (an iPhone calls it "interrupted" after a call or an alarm: any state but these two can be woken)
		if (ctx && !['running', 'closed'].includes(ctx.state) && !document.hidden) ctx.resume().catch(() => {});
	};
	for (const kind of ['pointerdown', 'pointerup', 'touchend', 'click', 'keydown']) addEventListener(kind, wake, { capture: true, passive: true });
	// A controller sends the page no event, yet Chrome and Edge count its button as the player's press. So until there is sound the page
	// looks for itself whether it may begin.
	const look = setInterval(() => {
		if (ctx?.state === 'running') clearInterval(look);
		else if (navigator.userActivation?.hasBeenActive && !document.hidden) wake();
	}, 250);
	document.addEventListener('visibilitychange', () => {
		if (!ctx) return;
		if (document.hidden) ctx.suspend();
		else ctx.resume().catch(() => {});
	});

	function sound(song) {
		if (!held.has(song.file)) {
			const p = window.LofiLoader.keep(song)
				.then((blob) => blob.arrayBuffer())
				.then((bytes) => ctx.decodeAudioData(bytes));
			p.catch((err) => {
				held.delete(song.file);
				console.warn(`music ${song.name}:`, err);
			});
			held.set(song.file, p);
			// the fight's song is never let go while he is on the road
			const stay = new Set([song.file, now?.song.file, ...(want === 'explore' ? songs('fight').map((s) => s.file) : [])]);
			for (const old of held.keys()) {
				if (held.size <= HELD) break;
				if (!stay.has(old)) held.delete(old);
			}
		}
		return held.get(song.file);
	}

	function hush(at, seconds) {
		clearTimeout(turn);
		now.gain.gain.cancelScheduledValues(at);
		now.gain.gain.setTargetAtTime(0, at, seconds / 4);
		now.source.stop(at + seconds * 1.6);
		now = null;
	}

	/** Goes over to the scene that is wanted. at = when, for a song that follows another of the same scene. */
	async function go(at) {
		if (!ctx || (!at && (now?.scene || '') === want)) return;
		const scene = want;
		if (!scene) {
			if (now) hush(ctx.currentTime, 2);
			return;
		}
		const list = songs(scene);
		if (!list.length) return;
		const song = list[(next[scene] || 0) % list.length];
		let buffer;
		try {
			buffer = await sound(song);
		} catch {
			return; // no connection: silence is better than a broken game
		}
		if (want !== scene || (!at && now?.scene === scene) || (at && now?.scene !== scene)) return; // it has changed meanwhile

		next[scene] = (next[scene] || 0) + 1;
		let up = 2.4;
		let down = 2.4;
		if (at) {
			up = down = BLEND;
			at = Math.max(at, ctx.currentTime + 0.05);
		} else {
			at = ctx.currentTime + 0.05;
			if (scene === 'fight') {
				up = 0.04; // a fight begins with its first beat
				down = 0.9;
			}
			if (now && now.song.clock && song.clock) {
				// these share a clock: the change falls on the next bar line of the quicker one
				const bar = Math.min(song.bar, now.song.bar);
				at = now.began + Math.ceil((at + 0.05 - now.began) / bar) * bar;
			}
		}
		if (now) hush(at, down);
		const source = ctx.createBufferSource();
		const gain = ctx.createGain();
		source.buffer = buffer;
		source.loop = true;
		source.loopStart = song.pre;
		source.loopEnd = song.pre + song.loop;
		gain.gain.setValueAtTime(0, at);
		gain.gain.linearRampToValueAtTime(1, at + up);
		source.connect(gain).connect(veil);
		const into = scene === 'story' && aim ? Math.min(Math.max(at - aim, 0), song.loop - 0.1) : 0; // (it was still being fetched when the first picture came)
		source.start(at, song.pre + into);
		now = { scene, song, source, gain, began: at - into };
		follow();
		if (scene === 'explore') for (const s of songs('fight').slice((next.fight || 0) % Math.max(songs('fight').length, 1)).slice(0, 1)) sound(s).catch(() => {}); // ready before the wolves are
	}

	/** When a scene has several songs, the next one takes over as this one has played once through. */
	function follow() {
		if (songs(now.scene).length < 2) return;
		const mine = now;
		const over = now.began + now.song.loop;
		const early = 12; // seconds to fetch and decode it
		turn = setTimeout(() => {
			if (now !== mine) return;
			if (ctx.currentTime < over - early - 1) follow(); // the page was hidden for a while: the music's clock stood still
			else go(over);
		}, Math.max(over - early - ctx.currentTime, 0) * 1000);
	}

	return Object.freeze({
		/** What is happening ('' = silence). Asking for the scene that plays does nothing. */
		play(scene) {
			want = scene;
			if (scene !== 'story') aim = 0;
			go();
		},
		/** The opening's pictures: its song should be at this second now. It is, as long as nobody presses anything; whoever goes on to the next
		 *  picture early takes the song along. */
		along(seconds) {
			if (!ctx) return;
			aim = ctx.currentTime - seconds;
			if (now?.scene !== 'story' || Math.abs(ctx.currentTime - now.began - seconds) < 0.25) return;
			const { song, scene } = now;
			const at = ctx.currentTime + 0.03;
			now.gain.gain.cancelScheduledValues(at);
			now.gain.gain.setTargetAtTime(0, at, 0.12);
			now.source.stop(at + 0.9);
			const source = ctx.createBufferSource();
			const gain = ctx.createGain();
			Object.assign(source, { buffer: now.source.buffer, loop: true, loopStart: song.pre, loopEnd: song.pre + song.loop });
			gain.gain.setValueAtTime(0, at);
			gain.gain.linearRampToValueAtTime(1, at + 0.35);
			source.connect(gain).connect(veil);
			source.start(at, song.pre + Math.min(seconds, song.loop - 0.1));
			now = { scene, song, source, gain, began: at - seconds };
		},
		/** Somebody speaks: the music steps back by this many decibels (a negative number), until under(0). later = seconds until his first word. */
		under(db, later = 0) {
			back?.gain.cancelScheduledValues(ctx.currentTime);
			back?.gain.setTargetAtTime(10 ** (db / 20), ctx.currentTime + later, db < 0 ? 0.1 : 0.2);
		},
		/** 0..1, as it is heard. */
		volume(v) {
			level = v;
			set(0.2);
		},
		/** A menu lies over the game. */
		soft(on) {
			veiled = on;
			set(0.8);
		},
		/** Is a menu open: the main one, or one that lies over the game? */
		menu: () => want === 'title' || veiled,
		/** Something loud happens: the music steps back to `depth` and returns within about `seconds`. */
		dip(depth, seconds) {
			if (!ctx) return;
			bow.gain.setTargetAtTime(depth, ctx.currentTime, 0.012);
			bow.gain.setTargetAtTime(1, ctx.currentTime + 0.09, seconds / 3);
		},
		/** Calls f(context) once there is sound. */
		opened(f) {
			if (ctx) f(ctx);
			else waiting.push(f);
		},
		/** For the tests: what plays, for how long, and what is held. */
		state: () => JSON.stringify({ sound: ctx?.state || 'not yet', want, now: now?.scene || '', song: now?.song.name || '', at: ctx && now ? +(ctx.currentTime - now.began).toFixed(2) : 0, held: [...held.keys()].map((f) => f.slice(12, -4)), under: back ? +(20 * Math.log10(back.gain.value)).toFixed(1) : 0 }),
		/** For the tests: listens for a moment and says how loud it is (dB). */
		async listen(ms = 1500) {
			if (!ctx) return -200;
			const ear = ctx.createAnalyser();
			ear.fftSize = 32768;
			main.connect(ear);
			let sum = 0;
			const x = new Float32Array(ear.fftSize);
			for (let i = 0; i < 3; i += 1) {
				await new Promise((ok) => setTimeout(ok, ms / 3));
				ear.getFloatTimeDomainData(x);
				sum += x.reduce((n, v) => n + v * v, 0) / x.length;
			}
			main.disconnect(ear);
			return +(10 * Math.log10(sum / 3 + 1e-20)).toFixed(1);
		},
		/** For the tests: jumps to this many seconds before the end of the song. */
		skip(before = 14) {
			if (!now) return;
			const { song } = now;
			const at = ctx.currentTime + 0.05;
			now.source.stop(at);
			const source = ctx.createBufferSource();
			Object.assign(source, { buffer: now.source.buffer, loop: true, loopStart: song.pre, loopEnd: song.pre + song.loop });
			source.connect(now.gain);
			source.start(at, song.pre + song.loop - before);
			now.source = source;
			now.began = at - (song.loop - before);
			clearTimeout(turn);
			follow();
		},
	});
})();
