// Some runs for the stand-in Sui (fake_sui.js), so that the leaderboards and proof.html have something to show on this computer. Every one of them went through the same rules as a real one.
const DAY = 86_400_000;

/** `at` sets the stand-in's clock. */
export function seedRuns(sui, at, players) {
	let state = 7;
	const dice = (n) => (state = (state * 48271) % 2147483647) % n;
	const { points, strength, wave_strength: written } = sui.hall.rules;
	/** Who comes in wave n: yetis or cowards first, wolves for the rest, as survival.gd deals them. */
	const crowd = (n) => {
		const fallen = [0, 0, 0, 0, 0, 0, 0];
		if (n % 10 === 0) return [3, 0, 0, 0, 0, 0, 1];
		let left = written[n - 1] ?? written.at(-1) + (n - written.length) * 2;
		const kinds = n < 3 ? [] : n < 5 ? [1] : n % 4 === 2 ? [4, 5] : [1, 2, 3].slice(0, n < 7 ? 2 : 3);
		for (let k = 0; kinds.length && k < 1 + Math.floor(n / 3); k += 1) {
			const kind = kinds[dice(kinds.length)];
			if (left < strength[kind]) break;
			fallen[kind] += 1;
			left -= strength[kind];
		}
		fallen[0] = left;
		return fallen;
	};
	const play = (mode, waves, level, when) => {
		let now = when;
		at(now);
		const run = sui.open(mode, level);
		let ms = -1500; // (Sui hears of a run before the first wolf comes)
		for (let n = 1; n <= waves; n += 1) {
			const last = n === waves;
			let fallen = mode === 'canyon' ? crowd(n) : [dice(3), dice(2), dice(2), 0, dice(2), dice(2), n > 14 ? 1 : 0];
			if (last) fallen = fallen.map((k) => Math.floor(k / 2));
			const many = fallen.reduce((a, b) => a + b, 0);
			ms = mode === 'hunt' ? (last ? (n - 1) * 25_000 + 2_000 + dice(22_000) : n * 25_000 + dice(15)) : Math.max(ms, 0) + 2_600 + many * 1_500 + (fallen[6] ? 26_000 : 0) + dice(2_500);
			now = when + 1_500 + ms + 700 + dice(900);
			at(now);
			sui.tell(run, { first: n, waves: [{ fallen, slams: dice(1 + Math.floor(many / 3)), ms }], over: last });
		}
		return { id: run.id, now };
	};
	const now = Date.now();
	players.forEach((player, i) => {
		for (const [mode, waves] of [['canyon', 14 - i * 2], ['hunt', 13 - i]]) {
			if (waves < 1) continue;
			const run = play(mode, waves, Math.max(18 - i * 3, 1), now - 3 * DAY + i * 5_000_000 + (mode === 'hunt' ? 1_800_000 : 0));
			at(run.now + 9_000);
			sui.claim(run.id, player);
		}
	});
	play('canyon', 6, 4, now - 3_000_000); // a guest's: on nobody's leaderboard
	at(now - 40_000);
	sui.open('hunt', 9); // and one that has just begun
	at(null);
	return points;
}
