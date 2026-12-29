// Would Sui believe every honest run? Robots play the real game (tests/soak_waves.gd and tests/soak_hunt.gd, with --news=<file>) and write down what the game has told Sui. This gives
// it to the stand-in with the contract's rules (fake_sui.js) and works it out again as proof.html does.
//     node tests/robot_runs.mjs <files...>
import { readFileSync } from 'node:fs';

import { checkRun, tidyRun } from '../lib/check_run.js';
import { FAKE_IDS, fakeSui } from './fake_sui.js';

let wrong = 0;
for (const file of process.argv.slice(2)) {
	const told = JSON.parse(readFileSync(file, 'utf8'));
	let now = Date.UTC(2026, 11, 30, 12);
	const sui = fakeSui({ now: () => now });
	sui.chain({ network: 'testnet', packageId: FAKE_IDS.package, hallId: FAKE_IDS.hall, hallVersion: '42', storeToken: 'only-a-test-value-1111', enokiKey: 'only-a-test-value-2222' });
	const run = sui.open(told.mode, told.level);
	const start = now;
	const { rules } = sui.runs.get(run.id);
	let before = 0;
	let closest = Infinity; // how many times the least time the fastest wave took
	let refused = '';
	for (const [i, { over, ...wave }] of told.waves.entries()) {
		now = start + wave.ms + 700; // (Sui hears of a wave a moment after it is over)
		const many = wave.fallen.reduce((a, b) => a + b, 0);
		if (told.mode === 'canyon' && many) closest = Math.min(closest, (wave.ms - before) / (rules.least_wave_ms + (many - 1) * rules.least_enemy_ms));
		before = wave.ms;
		try {
			sui.tell(run, { first: i + 1, waves: [wave], over });
		} catch (error) {
			refused = `wave ${i + 1} REFUSED: ${error.message} ${JSON.stringify(wave)}`;
			break;
		}
	}
	const is = sui.runs.get(run.id);
	const { object } = sui.index({ query: '', variables: { run: run.id } });
	const bad = checkRun(tidyRun({ ...object.asMoveObject.contents.json, id: run.id }), { referee: sui.hall.referee }).checks.filter((c) => !c.ok).map((c) => c.name);
	const same = is.score === told.score && is.kills === told.kills;
	const fine = !refused && !bad.length && same;
	wrong += Number(!fine);
	const kinds = is.waves.reduce((all, w) => all.map((n, k) => n + w.fallen[k]), Array(7).fill(0));
	console.log(`${fine ? 'ok  ' : 'FAIL'} ${told.mode}, level ${told.level}: ${is.waves.length} waves, ${is.kills} beaten (${kinds.join(' ')}), ${told.mode === 'canyon' ? `${is.score} points, fastest wave ${closest.toFixed(2)} x the least time` : `${Math.round(is.time_ms / 1000)} s, at most ${Math.max(...is.waves.map((w) => w.fallen.reduce((a, b) => a + b, 0)))} in one wave`}${is.closed_at_ms ? '' : ' (cut off)'} ${refused} ${bad.length ? `the proof page says no to: ${bad}` : ''} ${same ? '' : `the game says ${told.score} and ${told.kills}`}`);
}
console.log(wrong ? `${wrong} of ${process.argv.length - 2} FAILED` : `all ${process.argv.length - 2} would be believed`);
process.exitCode = wrong ? 1 : 0;
