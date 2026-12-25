// A stand-in for sui_bridge.js, served by tests/local_server.js only when it is started with "pretend". It never goes
// into public/, so it can't reach the real site. Same names and answers as the real one.
(() => {
	let address = '';
	const board = Array.from({ length: 6 }, (_, i) => ({ player: `0x${'beef'}${String(i).repeat(60)}`, score: 9000 - i * 1500, waves: 6 - i }));
	const profiles = { [board[0].player]: { name: 'Snow Tusk', face: 5 }, [board[2].player]: { name: 'Kike', face: 9 } };
	const reply = (callback, data) => setTimeout(() => callback(JSON.stringify({ ok: true, data })), 500);
	const short = (a) => `${a.slice(0, 6)}\u2026${a.slice(-4)}`;
	window.LofiSui = Object.freeze({
		listWallets: () => JSON.stringify([{ id: 'g', name: 'Sign in with Google', google: true }, { id: 'p', name: 'Pretend wallet', google: false }]),
		address: () => address,
		signIn(id, callback) {
			// Says whether this browser would have let the Google window open at this moment.
			console.log('pretend sign-in', id, 'window allowed:', navigator.userActivation?.isActive);
			address = `0x${'a1'.repeat(32)}`;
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
		saveProfile(name, face, callback) {
			console.log('pretend profile', JSON.stringify({ name, face }));
			reply(callback, (profiles[address] = { name, face }));
		},
		submitScore(score, waves, kills, timeMs, callback) {
			console.log('pretend submit', JSON.stringify({ score, waves, kills, timeMs }));
			board.push({ player: address, score, waves });
			board.sort((a, b) => b.score - a.score);
			reply(callback, { rank: board.findIndex((e) => e.player === address) + 1 });
		},
		readLeaderboard: (callback) => reply(callback, { entries: board.map((e) => ({ ...e, name: '', face: -1, ...profiles[e.player], short: short(e.player), you: e.player === address })) }),
	});
})();
