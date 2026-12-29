// Works a survival run out again, from what Sui has of it (../../move/sources/runs.move). proof.html does this in the visitor's own browser, so nobody has to believe us or our server.
// Nothing is imported here, and everything a run says is checked by the rules it carries with it.

const SPARE_MS = 2_000; // SPARE_MS in the contract: two clocks are never quite the same
const MAMMOTH = 6; // MAMMOTH in the contract

const number = (n) => Number(n ?? 0);
/** Sui's index gives bytes as base64, and lists of other numbers as they are. */
const bytes = (list) => (typeof list === 'string' ? Array.from(atob(list), (c) => c.charCodeAt(0)) : list.map(Number));

/** A run or a place on a leaderboard as Sui's index gives it (numbers come as text), made easy to work with. */
export function tidyRun(raw) {
	const { rules } = raw;
	return {
		id: raw.id,
		number: number(raw.number),
		mode: ['canyon', 'hunt'][number(raw.mode)],
		level: number(raw.level),
		referee: raw.referee,
		openedAt: number(raw.opened_at_ms),
		closedAt: number(raw.closed_at_ms),
		score: number(raw.score),
		kills: number(raw.kills),
		ms: number(raw.time_ms),
		player: raw.player ?? '',
		waves: raw.waves.map((w) => ({ toldAt: number(w.told_at_ms), ms: number(w.time_ms), fallen: bytes(w.fallen), slams: number(w.slams), points: number(w.points) })),
		rules: Object.fromEntries(Object.entries(rules).map(([name, value]) => [name, Array.isArray(value) ? value.map(Number) : number(value)])),
	};
}

export const tidyPlace = (raw) => ({
	player: raw.player, run: raw.run, number: number(raw.number), score: number(raw.score), wave: number(raw.wave), kills: number(raw.kills), ms: number(raw.time_ms), level: number(raw.level), at: number(raw.closed_at_ms),
});

const sum = (list) => list.reduce((all, n) => all + n, 0);
const strengthOf = ({ wave_strength: written, more_strength: more }, wave) => written[wave - 1] ?? written.at(-1) + (wave - written.length) * more;

/**
 * `senders`: who has sent the transactions that touched this run, in their order; leave it out when they aren't known.
 * -> { over, cleared, checks: [{ name, ok }] }, the checks in the order in which proof.html shows them: opened, told, clock, waves, points, player. (Only those there is something for.)
 */
export function checkRun(run, { referee, senders } = {}) {
	const { rules, waves } = run;
	const over = run.closedAt > 0;
	const cleared = over ? waves.length - 1 : waves.length; // (he fell in the last one)
	const canyon = run.mode === 'canyon';
	let mammoths = 0;
	let points = 0;

	const each = waves.map((wave, i) => {
		const n = i + 1;
		const through = n <= cleared;
		const many = sum(wave.fallen);
		const before = waves[i - 1] ?? { toldAt: run.openedAt, ms: 0 };
		mammoths += wave.fallen[MAMMOTH];
		const worth = canyon ? sum(wave.fallen.map((k, kind) => k * rules.points[kind])) + wave.slams * rules.slam_points + (through ? n * rules.wave_points : 0) : 0;
		points += worth;
		const possible = canyon
			? sum(wave.fallen.map((k, kind) => k * rules.strength[kind])) <= strengthOf(rules, n) &&
				mammoths <= Math.floor(n / 10) * rules.mammoths &&
				(many > 0 || !through) &&
				wave.ms - before.ms >= (many ? rules.least_wave_ms + (many - 1) * rules.least_enemy_ms : 0)
			: many <= rules.hunt_most && wave.ms >= before.ms && (through ? wave.ms >= n * rules.hunt_wave_ms : wave.ms <= n * rules.hunt_wave_ms);
		return { told: wave.toldAt >= before.toldAt, clock: wave.ms <= wave.toldAt - run.openedAt + SPARE_MS, possible: possible && wave.slams <= many, points: worth === wave.points };
	});
	const all = (what) => each.every((wave) => wave[what]);
	const last = waves.at(-1);
	return {
		over,
		cleared,
		checks: [
			{ name: 'opened', ok: run.openedAt > 0 && (!referee || run.referee === referee) },
			...(last || run.score || run.kills
				? [
						{ name: 'told', ok: all('told') && (!senders || senders.every((who) => who === run.referee || who === run.player)) },
						{ name: 'clock', ok: all('clock') && run.ms === (last?.ms ?? 0) },
						{ name: 'waves', ok: all('possible') && run.kills === sum(waves.map((wave) => sum(wave.fallen))) },
						...(canyon ? [{ name: 'points', ok: all('points') && points === run.score }] : []),
					]
				: []),
			...(run.player ? [{ name: 'player', ok: over && (!senders || senders.at(-1) === run.player) }] : []),
		],
	};
}
