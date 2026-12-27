// A stand-in for sui_bridge.js, served by tests/local_server.js only when it is started with "pretend". It never goes
// into public/, so it can't reach the real site. Same names and answers as the real one.
(() => {
	let address = '';
	const others = Array.from({ length: 6 }, (_, i) => ({ player: `0x${'beef'}${String(i).repeat(60)}`, score: 9000 - i * 1500, waves: 6 - i }));
	const board = new URLSearchParams(location.search).has('alone') ? [] : [...others]; // ?alone: nobody else is on the two lists
	const inTheWallet = 'p'; // only the pretend wallet holds yetis (local_server.js says which), Google doesn't
	let wallet = '';
	const ask = async (path) => {
		const response = await fetch(path);
		return response.ok ? response : Promise.reject((await response.json()).error);
	};
	const profiles = { [others[0].player]: { name: 'Snow Tusk', face: 5 }, [others[2].player]: { name: 'Tobi', face: 9 } };
	const reply = (callback, data) => setTimeout(() => callback(JSON.stringify({ ok: true, data })), 500);
	const refuse = (callback, error) => setTimeout(() => callback(JSON.stringify({ ok: false, error })), 500);
	const keys = new Map(); // yeti -> the key to its picture
	const hunts = board.slice(0, 5).map((e, i) => ({ address: e.player, ms: 412_300 - i * 71_900, kills: 47 - i * 9, level: 11 - i * 2 }));
	let began = 0; // when the hunt that runs now began, 0 = none has
	let asks = false; // a wallet that hasn't signed for the saved game yet
	const huntBoard = () => {
		const entries = hunts.map((h) => ({ ...h, rank: hunts.filter((o) => o.ms > h.ms).length + 1, wave: 1 + Math.floor(h.ms / 25_000), name: '', face: -1, ...profiles[h.address], short: short(h.address), you: h.address === address }));
		return { entries, you: entries.find((e) => e.you) ?? null };
	};
	const short = (a) => `${a.slice(0, 6)}\u2026${a.slice(-4)}`;
	// somebody else on the board has a yeti as well
	ask(`/api/yetis?of=0x${'a1'.repeat(32)}`).then((response) => response.json()).then(({ yetis }) => (profiles[others[3].player] = { name: 'Winter Mane', face: 2, yeti: yetis[4]?.key }), () => {});
	window.LofiSui = Object.freeze({
		// ?nowallet: a browser without one, as on every phone
		listWallets: () => JSON.stringify([{ id: 'g', name: 'Sign in with Google', google: true }, { id: 'p', name: 'Pretend wallet', google: false }].slice(0, new URLSearchParams(location.search).has('nowallet') ? 1 : 2)),
		address: () => address,
		signIn(id, callback) {
			// Says whether this browser would have let the Google window open at this moment.
			console.log('pretend sign-in', id, 'window allowed:', navigator.userActivation?.isActive);
			address = `0x${'a1'.repeat(32)}`;
			wallet = id;
			asks = id === 'p' && window.LofiSave?.whose() !== address;
			reply(callback, { address });
		},
		signOut(callback) {
			address = '';
			window.LofiSave.signOut().then(() => reply(callback, {}));
		},
		keepGame(callback) {
			console.log('pretend signature for the saved game');
			asks = false;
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
		submitScore(score, waves, kills, timeMs, callback) {
			console.log('pretend submit', JSON.stringify({ score, waves, kills, timeMs }));
			board.push({ player: address, score, waves });
			board.sort((a, b) => b.score - a.score);
			reply(callback, { rank: board.findIndex((e) => e.player === address) + 1 });
		},
		huntBegins() {
			console.log('pretend ticket');
			began = performance.now();
		},
		sendHunt(ms, kills, level, pressed, callback) {
			console.log('pretend hunt', JSON.stringify({ ms, kills, level, pressed }));
			if (!began) return refuse(callback, 'no_ticket');
			if (!address) return refuse(callback, 'sign_in');
			if (asks && !pressed) return refuse(callback, 'prove');
			if (ms > performance.now() - began + 2000) return refuse(callback, 'impossible_run');
			asks = false;
			const mine = hunts.find((h) => h.address === address) ?? hunts[hunts.push({ address, ms: 0 }) - 1];
			const best = ms >= mine.ms;
			if (best) Object.assign(mine, { ms, kills, level });
			hunts.sort((a, b) => b.ms - a.ms);
			const now = huntBoard();
			reply(callback, { rank: now.you.rank, best, ...now });
		},
		readHunts: (callback) => reply(callback, huntBoard()),
		readLeaderboard: (callback) => reply(callback, { entries: board.map((e) => ({ ...e, name: '', face: -1, ...profiles[e.player], short: short(e.player), you: e.player === address })) }),
	});
})();
