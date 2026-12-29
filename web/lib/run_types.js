// The shapes of ../../move/sources/runs.move, for reading them from Sui. Change both together: tests/on_chain.mjs reads real ones with these.
import { bcs } from '@mysten/sui/bcs';

/** u64 comes as text. No number in a run is too big for JavaScript; if one ever were, it must not break the page. */
const whole = bcs.u64().transform({ input: (n) => n, output: (text) => Math.min(Number(text), Number.MAX_SAFE_INTEGER) });

export const MODES = ['canyon', 'hunt']; // Run.mode
/** The order of `fallen`. scripts/modes/run_news.gd has the same one. */
export const KINDS = ['wolf', 'yeti', 'dagger', 'shield', 'clubber', 'spearman', 'mammoth'];

export const Rules = bcs.struct('Rules', {
	points: bcs.vector(whole),
	slam_points: whole,
	wave_points: whole,
	strength: bcs.vector(whole),
	wave_strength: bcs.vector(whole),
	more_strength: whole,
	mammoths: whole,
	least_wave_ms: whole,
	least_enemy_ms: whole,
	hunt_wave_ms: whole,
	hunt_most: whole,
});

export const Wave = bcs.struct('Wave', {
	told_at_ms: whole,
	time_ms: whole,
	fallen: bcs.vector(bcs.u8()),
	slams: bcs.u8(),
	points: whole,
});

export const Run = bcs.struct('Run', {
	id: bcs.Address,
	number: whole,
	mode: bcs.u8(),
	level: bcs.u8(),
	referee: bcs.Address,
	rules: Rules,
	opened_at_ms: whole,
	closed_at_ms: whole,
	waves: bcs.vector(Wave),
	score: whole,
	kills: whole,
	mammoths: whole,
	time_ms: whole,
	player: bcs.option(bcs.Address),
});

export const Place = bcs.struct('Place', {
	player: bcs.Address,
	run: bcs.Address,
	number: whole,
	score: whole,
	wave: whole,
	kills: whole,
	time_ms: whole,
	level: bcs.u8(),
	closed_at_ms: whole,
});

export const Hall = bcs.struct('Hall', {
	id: bcs.Address,
	version: whole,
	referee: bcs.Address,
	referee_key: bcs.vector(bcs.u8()),
	rules: Rules,
	opened: whole,
	canyon: bcs.vector(Place),
	hunt: bcs.vector(Place),
});

export const RunOpened = bcs.struct('RunOpened', { run: bcs.Address, number: whole, mode: bcs.u8(), level: bcs.u8(), opened_at_ms: whole });
export const RunClaimed = bcs.struct('RunClaimed', { run: bcs.Address, mode: bcs.u8(), player: bcs.Address, rank: whole });
