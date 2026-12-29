/// The FIRST survival leaderboard of "Lofi: Desolation of Snowmother". Since 30 December 2026 the game uses both of
/// those in `runs`, where Sui itself keeps the time of every run and adds up its points.
///
/// One shared board keeps the best 20 runs, one per player. Anyone may submit a run for their own address.
///
/// The numbers come from the player's own browser, so this is a COMMUNITY BOARD, NOT PROOF. The checks below
/// refuse runs the game could never produce. They can't tell an honest run from a made-up one that is possible.
///
/// Whoever holds the `AdminCap` (the game's maker) can take a player OFF the board, because made-up runs could
/// otherwise fill all 20 places for good. Every removal sends an event. Nobody can write or change a score for
/// someone else.
module lofi_game::leaderboard;

use sui::clock::Clock;
use sui::event;

// === The board ===

/// The code version this package speaks (see `Leaderboard.version`).
const VERSION: u64 = 1;

/// How many players the board holds.
const MAX_ENTRIES: u64 = 20;

// === What a run can be ===
//
// These are ROOMY on purpose. A published contract can't be changed (every new one gets a new ID, and wallets
// warn about new IDs for days), while the game still grows: on 23 Dec 2026 survival has wolves (100 points), club
// yetis (200) and 50 more for a slam kill; the waves have 1, 2, 2, 3, 3, 4, 4, 5 and 5 enemies, then one more each time. So the
// limits leave space above LofiGame/scripts/modes/survival.gd. LofiGame/tests/test_sui.gd checks that they fit.

/// The most one enemy may be worth, bonuses included. Today: 250.
const MAX_POINTS_PER_KILL: u64 = 400;

/// survival.gd: `wave_points`. Clearing wave n gives this times n.
const POINTS_PER_WAVE: u64 = 250;

/// The most enemies wave n may have: 2 x n + 6. Today: 5 at most up to wave 9, then one more each.
const ENEMIES_PER_WAVE_NUMBER: u64 = 2;
const ENEMIES_IN_EVERY_WAVE: u64 = 6;

/// The least time a wave takes before its first enemy is there (2.4 s break, 0.3 s wait, 0.5 s of snow).
const LEAST_WAVE_MS: u64 = 3_200;

/// The first break is shorter than the others: 1.2 s instead of 2.4 s.
const FIRST_BREAK_SAVES_MS: u64 = 1_200;

/// The least time between two enemies. Today the shortest is 700 ms.
const LEAST_ENEMY_MS: u64 = 400;

/// A run may be this share of the fastest time. The slack covers frame rounding, so an honest run is never refused.
const TIME_SLACK_PERCENT: u64 = 90;

/// A ceiling that keeps the sums small. Nobody gets near it: wave 100 has 100 enemies with 15 times the health of
/// the first ones.
const MAX_WAVES: u64 = 100;

// === Errors ===

#[error]
const EWrongVersion: vector<u8> = b"This version of the game's contract is out of date";
#[error]
const EZeroTime: vector<u8> = b"A run can't take no time";
#[error]
const EZeroScore: vector<u8> = b"A run with no points can't go on the board";
#[error]
const ETooManyWaves: vector<u8> = b"More waves than the board accepts";
#[error]
const EImpossibleKills: vector<u8> = b"The number of enemies doesn't fit the waves cleared";
#[error]
const EImpossibleScore: vector<u8> = b"More points than these waves and enemies can give";
#[error]
const EImpossibleTime: vector<u8> = b"These waves can't be cleared this fast";
#[error]
const ENotOnTheBoard: vector<u8> = b"That player is not on the board";

// === Types ===

/// The shared board. `init` makes the only one.
public struct Leaderboard has key {
    id: UID,
    /// Must equal `VERSION`. Old versions of a package can be called forever, so if the limits ever change in an
    /// upgrade, that upgrade can move this number on and shut the old limits out. Nothing changes it today.
    version: u64,
    /// Best first. Never longer than `MAX_ENTRIES`, never two entries for one player.
    entries: vector<Entry>,
}

/// Lets its holder take a player off the board, and nothing else. `init` gives the only one to the publisher.
public struct AdminCap has key, store {
    id: UID,
}

/// One player's best run.
public struct Entry has copy, drop, store {
    player: address,
    score: u64,
    /// Waves CLEARED, not the wave Lofi fell in.
    waves: u64,
    kills: u64,
    time_ms: u64,
    /// The chain's clock when the run was submitted.
    submitted_at_ms: u64,
}

/// Sent for every run that passes the checks, whether or not it gets on the board.
public struct ScoreSubmitted has copy, drop {
    board: ID,
    player: address,
    score: u64,
    waves: u64,
    kills: u64,
    time_ms: u64,
    submitted_at_ms: u64,
    /// The place this run took, 1 to 20. 0 means the board did not change.
    rank: u64,
}

/// Sent when the holder of the `AdminCap` takes a run off the board.
public struct EntryRemoved has copy, drop {
    board: ID,
    player: address,
    score: u64,
}

fun init(ctx: &mut TxContext) {
    transfer::share_object(Leaderboard {
        id: object::new(ctx),
        version: VERSION,
        entries: vector[],
    });
    transfer::transfer(AdminCap { id: object::new(ctx) }, ctx.sender());
}

// === Submitting ===

/// Submits one survival run for the sender. With sponsored gas the sender is still the player.
///
/// `waves` is the number of waves CLEARED: `Survival.wave - 1` when Lofi falls.
public fun submit_score(
    board: &mut Leaderboard,
    score: u64,
    waves: u64,
    kills: u64,
    time_ms: u64,
    clock: &Clock,
    ctx: &mut TxContext,
) {
    assert!(board.version == VERSION, EWrongVersion);
    check_run(score, waves, kills, time_ms);

    let player = ctx.sender();
    let submitted_at_ms = clock.timestamp_ms();
    let rank = board.place(Entry { player, score, waves, kills, time_ms, submitted_at_ms });

    event::emit(ScoreSubmitted {
        board: object::id(board),
        player,
        score,
        waves,
        kills,
        time_ms,
        submitted_at_ms,
        rank,
    });
}

/// Puts a run on the board if it belongs there. Returns its place (1 is the top), or 0 if nothing changed.
/// With equal scores, whoever got there first stays ahead.
fun place(board: &mut Leaderboard, entry: Entry): u64 {
    let entries = &mut board.entries;
    let mut old = entries.find_index!(|e| e.player == entry.player);
    if (old.is_some() && entries[*old.borrow()].score >= entry.score) return 0;

    let index = entries.find_index!(|e| e.score < entry.score).destroy_with_default(entries.length());
    if (index == MAX_ENTRIES) return 0;

    // The player's old entry has a lower score, so it sits at `index` or below it: taking it out moves nothing
    // above.
    if (old.is_some()) {
        entries.remove(old.extract());
    };
    entries.insert(entry, index);
    if (entries.length() > MAX_ENTRIES) {
        entries.pop_back();
    };
    index + 1
}

// === Cleaning up ===

/// Takes a player's run off the board. They may submit again: this is for made-up runs, not a ban.
public fun remove_entry(_: &AdminCap, board: &mut Leaderboard, player: address) {
    assert!(board.version == VERSION, EWrongVersion);
    let index = board.entries.find_index!(|e| e.player == player);
    assert!(index.is_some(), ENotOnTheBoard);
    let entry = board.entries.remove(index.destroy_some());
    event::emit(EntryRemoved { board: object::id(board), player, score: entry.score });
}

/// Shuts this board for good, for old versions of the code too: from here on it takes no more scores. It believed what
/// a player's browser said, and the boards in `runs` don't. What stands on it can still be read.
public fun retire(_: &AdminCap, board: &mut Leaderboard) {
    board.version = 0;
}

// === The checks ===

fun check_run(score: u64, waves: u64, kills: u64, time_ms: u64) {
    assert!(time_ms > 0, EZeroTime);
    assert!(score > 0, EZeroScore);
    assert!(waves <= MAX_WAVES, ETooManyWaves);
    // A cleared wave had at least one enemy, and some of the next wave's may be dead too.
    assert!(kills >= waves && kills <= most_enemies_through(waves + 1), EImpossibleKills);
    assert!(score <= max_score(waves, kills), EImpossibleScore);
    assert!(time_ms >= min_time_ms(waves, kills), EImpossibleTime);
}

/// The most enemies waves 1 to `waves` can have together.
fun most_enemies_through(waves: u64): u64 {
    ENEMIES_PER_WAVE_NUMBER * waves * (waves + 1) / 2 + ENEMIES_IN_EVERY_WAVE * waves
}

/// The most points a run can have: every enemy worth the most, plus the bonus of every cleared wave.
fun max_score(waves: u64, kills: u64): u64 {
    kills * MAX_POINTS_PER_KILL + POINTS_PER_WAVE * waves * (waves + 1) / 2
}

/// The least time a run can take, as if every enemy fell the moment it appeared.
fun min_time_ms(waves: u64, kills: u64): u64 {
    if (kills == 0) return 0; // then no wave is cleared either
    let started = waves.max(1);
    let total = started * LEAST_WAVE_MS - FIRST_BREAK_SAVES_MS + (kills - 1) * LEAST_ENEMY_MS;
    total * TIME_SLACK_PERCENT / 100
}

// === Reading ===

/// The runs on the board, best first.
public fun entries(board: &Leaderboard): &vector<Entry> { &board.entries }

public fun player(entry: &Entry): address { entry.player }

public fun score(entry: &Entry): u64 { entry.score }

public fun waves(entry: &Entry): u64 { entry.waves }

public fun kills(entry: &Entry): u64 { entry.kills }

public fun time_ms(entry: &Entry): u64 { entry.time_ms }

public fun submitted_at_ms(entry: &Entry): u64 { entry.submitted_at_ms }

// === For tests ===

#[test_only]
public fun init_for_testing(ctx: &mut TxContext) { init(ctx) }

#[test_only]
public fun set_version_for_testing(board: &mut Leaderboard, version: u64) { board.version = version }

#[test_only]
public fun rank(event: &ScoreSubmitted): u64 { event.rank }

#[test_only]
public fun min_time_for_testing(waves: u64, kills: u64): u64 { min_time_ms(waves, kills) }
