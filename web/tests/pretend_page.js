// A stand-in for sui_bridge.js, served by tests/local_server.js only when it is started with "pretend". It never goes
// into public/, so it can't reach the real site. Same names and answers as the real one. Runs go through the real /api/run, to the stand-in Sui behind it (fake_sui.js).
(() => {
	let address = '';
	const others = ['be', 'c3', 'd4', 'e5', 'f6', '9b', '7c'].map((byte) => `0x${byte.repeat(32)}`); // (seed_runs.js, local_server.js)
	const alone = new URLSearchParams(location.search).has('alone'); // ?alone: nobody else is on the two lists
	const inTheWallet = 'p'; // only the pretend wallet holds yetis (local_server.js says which), Google doesn't
	let wallet = '';
	const ask = async (path) => {
		const response = await fetch(path);
		return response.ok ? response : Promise.reject((await response.json()).error);
	};
	const profiles = { [others[0]]: { name: 'Snow Tusk', face: 5 }, [others[2]]: { name: 'Tobi', face: 9 } };
	const reply = (callback, data) => setTimeout(() => callback(JSON.stringify({ ok: true, data })), 500);
	const refuse = (callback, error) => setTimeout(() => callback(JSON.stringify({ ok: false, error })), 500);
	const keys = new Map(); // yeti -> the key to its picture
	let run = null; // { mode, ticket, id, number, waves, told, over, lost, sending }
	const send = async (method, path, body) => {
		const response = await fetch(path, { method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
		const answer = await response.json();
		return response.ok ? answer : Promise.reject(answer.error);
	};
	/** All that the game has told and Sui hasn't heard yet. */
	const tell = async (it) => {
		if (it.sending) return it.sending;
		it.sending = (async () => {
			await it.opening;
			while (!it.lost && it.told < it.waves.length) {
				const waves = it.waves.slice(it.told);
				await send('PUT', '/api/run', { ticket: it.ticket, first: it.told + 1, waves, over: it.over }).then(
					({ told }) => (it.told = told),
					(error) => (error === 'too_early' ? new Promise((ok) => setTimeout(ok, 1000)) : (it.lost = error)),
				);
			}
		})().finally(() => (it.sending = null));
		return it.sending;
	};
	const board = async (mode) => {
		const all = (await (await ask('/pretend_hall')).json())[mode].filter((p) => !alone || p.player === address);
		const entries = all.map((p, i) => ({ rank: i + 1, name: '', face: -1, ...profiles[p.player], address: p.player, short: short(p.player), you: p.player === address, score: p.score, wave: p.wave, kills: p.kills, ms: p.time_ms, level: p.level, run: p.run }));
		return { entries: entries.slice(0, 20), you: entries.find((e) => e.you) ?? null };
	};
	const short = (a) => `${a.slice(0, 6)}\u2026${a.slice(-4)}`;
	// somebody else on the board has a yeti as well
	ask(`/api/yetis?of=0x${'a1'.repeat(32)}`).then((response) => response.json()).then(({ yetis }) => (profiles[others[3]] = { name: 'Winter Mane', face: 2, yeti: yetis[4]?.key }), () => {});
	window.LofiSui = Object.freeze({
		// ?nowallet: a browser without one, as on every phone
		listWallets: () => JSON.stringify([{ id: 'g', name: 'Sign in with Google', google: true }, { id: 'p', name: 'Pretend wallet', google: false }].slice(0, new URLSearchParams(location.search).has('nowallet') ? 1 : 2)),
		address: () => address,
		signIn(id, callback) {
			// Says whether this browser would have let the Google window open at this moment.
			console.log('pretend sign-in', id, 'window allowed:', navigator.userActivation?.isActive);
			address = `0x${'a1'.repeat(32)}`;
			wallet = id;
			reply(callback, { address });
		},
		signOut(callback) {
			address = '';
			window.LofiSave.signOut().then(() => reply(callback, {}));
		},
		keepGame(callback) {
			console.log('pretend signature for the saved game');
			window.LofiSave.signIn({ address, at: window.LofiSave.time(), signature: 'cHJldGVuZA==' }).then(() => reply(callback, {}));
		},
		myProfile: (callback) => reply(callback, profiles[address] ?? { name: '', face: -1 }),
		saveProfile(name, face, yeti, callback) {
			console.log('pretend profile', JSON.stringify({ name, face, yeti }));
			reply(callback, (profiles[address] = { name, face, ...(yeti && { yeti: keys.get(yeti) }) }));
		},
		myYetis(callback) {
			if (wallet !== inTheWallet) return reply(callback, { yetis: [], frozen: 0, more: 0 });
			ask(`/api/yetis?of=${address}`).then(async (response) => {
				const answer = await response.json();
				for (const { n, key } of answer.yetis) keys.set(n, key);
				reply(callback, answer);
			}, (error) => refuse(callback, error));
		},
		yetiPicture(key, callback) {
			ask(`/api/yeti?of=${key}`).then(async (response) => {
				const bytes = new Uint8Array(await response.arrayBuffer());
				reply(callback, { picture: btoa(Array.from(bytes, (b) => String.fromCharCode(b)).join('')) });
			}, () => refuse(callback, 'no_picture'));
		},
		runBegins(mode, level) {
			const it = (run = { mode, id: '', number: 0, waves: [], told: 0, over: false, lost: '' });
			it.opening = send('POST', '/api/run', { mode, level }).then((made) => Object.assign(it, { ticket: made.ticket, id: made.run, number: made.number }), () => (it.lost = 'no_ticket'));
			console.log('pretend run', mode, level);
		},
		runWave(fallen, slams, ms, over) {
			if (!run || run.over) return;
			console.log('pretend wave', run.waves.length + 1, fallen, slams, ms, Boolean(over));
			run.waves.push({ fallen: JSON.parse(fallen), slams, ms });
			run.over = Boolean(over);
			tell(run);
		},
		runState: () => JSON.stringify(run ? { number: run.number, id: run.id, waves: run.waves.length, told: run.told, closed: run.over && run.told === run.waves.length, lost: run.lost } : { number: 0, id: '', waves: 0, told: 0, closed: false, lost: 'no_ticket' }),
		async rankRun(pressed, callback) {
			const it = run;
			if (it) await tell(it);
			if (!it || it.lost) return refuse(callback, it?.lost ?? 'no_ticket');
			if (!address) return refuse(callback, 'sign_in');
			if (wallet === 'p' && !pressed) return refuse(callback, 'prove');
			const worth = (e) => (it.mode === 'hunt' ? e.ms : e.score);
			const old = (await board(it.mode)).you;
			const { rank } = await send('POST', '/pretend_claim', { run: it.id, player: address });
			const now = (await board(it.mode)).you;
			console.log('pretend claim', it.number, rank);
			reply(callback, { rank: now.rank, best: !old || worth(now) > worth(old), run: it.id, number: it.number });
		},
		readBoard: (mode, callback) => void board(mode).then((all) => reply(callback, all), () => refuse(callback, 'offline')),
	});
})();
