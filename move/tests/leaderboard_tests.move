#[test_only]
module lofi_game::leaderboard_tests;

use lofi_game::leaderboard::{Self, AdminCap, EntryRemoved, Leaderboard, ScoreSubmitted};
use std::unit_test::assert_eq;
use sui::clock::{Self, Clock};
use sui::event;
use sui::test_scenario::{Self as ts, Scenario};

const PUBLISHER: address = @0xA11CE;

/// Long enough for any run below.
const HOUR_MS: u64 = 3_600_000;

// === Helpers ===

fun start(): (Scenario, Clock) {
    let mut scenario = ts::begin(PUBLISHER);
    leaderboard::init_for_testing(scenario.ctx());
    let clock = clock::create_for_testing(scenario.ctx());
    (scenario, clock)
}

fun finish(scenario: Scenario, clock: Clock) {
    clock.destroy_for_testing();
    scenario.end();
}

/// Submits a run as `player` and returns the place it took (0 = the board did not change).
fun submit(
    scenario: &mut Scenario,
    clock: &Clock,
    player: address,
    score: u64,
    waves: u64,
    kills: u64,
    time_ms: u64,
): u64 {
    scenario.next_tx(player);
    let mut board = scenario.take_shared<Leaderboard>();
    board.submit_score(score, waves, kills, time_ms, clock, scenario.ctx());
    let events = event::events_by_type<ScoreSubmitted>();
    assert_eq!(events.length(), 1); // one event for every run that passes, on the board or not
    ts::return_shared(board);
    events[0].rank()
}

/// A run with 1 cleared wave and 3 enemies can score up to 1,450, so this accepts any score from 1 to 1,450.
fun submit_easy(scenario: &mut Scenario, clock: &Clock, player: address, score: u64): u64 {
    submit(scenario, clock, player, score, 1, 3, HOUR_MS)
}

fun scores(scenario: &mut Scenario): vector<u64> {
    scenario.next_tx(PUBLISHER);
    let board = scenario.take_shared<Leaderboard>();
    let list = board.entries().map_ref!(|e| e.score());
    ts::return_shared(board);
    list
}

fun players(scenario: &mut Scenario): vector<address> {
    scenario.next_tx(PUBLISHER);
    let board = scenario.take_shared<Leaderboard>();
    let list = board.entries().map_ref!(|e| e.player());
    ts::return_shared(board);
    list
}

fun player(n: u64): address { sui::address::from_u256((0x1000 + n) as u256) }

/// Fills the board with 20 players: scores 200, 190, ... 10.
fun fill(scenario: &mut Scenario, clock: &Clock) {
    20u64.do!(|n| {
        let place = submit_easy(scenario, clock, player(n), 200 - n * 10);
        assert_eq!(place, n + 1);
    });
}

// === The board ===

#[test]
fun starts_empty_and_there_is_one_board() {
    let (mut scenario, clock) = start();
    assert_eq!(scores(&mut scenario), vector[]);
    finish(scenario, clock);
}

#[test]
fun keeps_the_best_first() {
    let (mut scenario, clock) = start();
    assert_eq!(submit_easy(&mut scenario, &clock, @0x1, 300), 1);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 500), 1);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x3, 100), 3);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x4, 400), 2);
    assert_eq!(scores(&mut scenario), vector[500, 400, 300, 100]);
    assert_eq!(players(&mut scenario), vector[@0x2, @0x4, @0x1, @0x3]);
    finish(scenario, clock);
}

#[test]
fun one_entry_per_player_and_only_a_better_run_replaces_it() {
    let (mut scenario, clock) = start();
    submit_easy(&mut scenario, &clock, @0x1, 300);
    submit_easy(&mut scenario, &clock, @0x2, 200);

    // worse, then the same again: nothing changes
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 150), 0);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 200), 0);
    assert_eq!(scores(&mut scenario), vector[300, 200]);

    // better but still second
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 250), 2);
    assert_eq!(scores(&mut scenario), vector[300, 250]);

    // better and first
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 400), 1);
    assert_eq!(scores(&mut scenario), vector[400, 300]);
    assert_eq!(players(&mut scenario), vector[@0x2, @0x1]);

    // the leader beats their own best
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 450), 1);
    assert_eq!(scores(&mut scenario), vector[450, 300]);
    finish(scenario, clock);
}

#[test]
fun with_equal_scores_the_first_one_stays_ahead() {
    let (mut scenario, clock) = start();
    submit_easy(&mut scenario, &clock, @0x1, 300);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x2, 300), 2);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x3, 300), 3);
    // moving up to a score someone else already has: behind them
    submit_easy(&mut scenario, &clock, @0x4, 100);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x4, 300), 4);
    assert_eq!(players(&mut scenario), vector[@0x1, @0x2, @0x3, @0x4]);
    finish(scenario, clock);
}

#[test]
fun a_full_board_ignores_a_lower_or_equal_21st_player() {
    let (mut scenario, clock) = start();
    fill(&mut scenario, &clock);
    let before = players(&mut scenario);
    assert_eq!(submit_easy(&mut scenario, &clock, player(20), 5), 0);
    assert_eq!(submit_easy(&mut scenario, &clock, player(20), 10), 0); // the same as the last one
    assert_eq!(players(&mut scenario), before);
    assert_eq!(before.length(), 20);
    finish(scenario, clock);
}

#[test]
fun a_better_21st_player_pushes_the_last_one_out() {
    let (mut scenario, clock) = start();
    fill(&mut scenario, &clock);
    assert_eq!(submit_easy(&mut scenario, &clock, player(20), 195), 2);
    let now = players(&mut scenario);
    assert_eq!(now.length(), 20);
    assert!(now[1] == player(20));
    assert!(!now.contains(&player(19)));

    // just above the last one takes the last place
    assert_eq!(submit_easy(&mut scenario, &clock, player(21), 21), 20);
    let now = players(&mut scenario);
    assert_eq!(now.length(), 20);
    assert!(now[19] == player(21));
    assert!(!now.contains(&player(18)));
    finish(scenario, clock);
}

#[test]
fun a_player_on_a_full_board_moves_up_and_nobody_drops_out() {
    let (mut scenario, clock) = start();
    fill(&mut scenario, &clock);
    assert_eq!(submit_easy(&mut scenario, &clock, player(19), 700), 1);
    let now = players(&mut scenario);
    assert_eq!(now.length(), 20);
    20u64.do!(|n| assert!(now.contains(&player(n))));
    finish(scenario, clock);
}

#[test]
fun keeps_every_number_of_the_run_and_the_chain_time() {
    let (mut scenario, mut clock) = start();
    clock.set_for_testing(1_766_000_000_000);
    submit(&mut scenario, &clock, @0x1, 1_600, 2, 6, 61_234);
    scenario.next_tx(PUBLISHER);
    let board = scenario.take_shared<Leaderboard>();
    let entry = &board.entries()[0];
    assert_eq!(entry.player(), @0x1);
    assert_eq!(entry.score(), 1_600);
    assert_eq!(entry.waves(), 2);
    assert_eq!(entry.kills(), 6);
    assert_eq!(entry.time_ms(), 61_234);
    assert_eq!(entry.submitted_at_ms(), 1_766_000_000_000);
    ts::return_shared(board);
    finish(scenario, clock);
}

// === Cleaning up ===

fun remove(scenario: &mut Scenario, player: address) {
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>(); // only the publisher has one
    let mut board = scenario.take_shared<Leaderboard>();
    cap.remove_entry(&mut board, player);
    assert_eq!(event::events_by_type<EntryRemoved>().length(), 1);
    ts::return_shared(board);
    scenario.return_to_sender(cap);
}

#[test]
fun the_maker_can_take_a_made_up_run_off_and_the_rest_stay_in_order() {
    let (mut scenario, clock) = start();
    submit_easy(&mut scenario, &clock, @0x1, 300);
    submit_easy(&mut scenario, &clock, @0xBAD, 1_450);
    submit_easy(&mut scenario, &clock, @0x2, 200);
    remove(&mut scenario, @0xBAD);
    assert_eq!(players(&mut scenario), vector[@0x1, @0x2]);
    // Not a ban: an honest run by the same player still counts.
    assert_eq!(submit_easy(&mut scenario, &clock, @0xBAD, 250), 2);
    finish(scenario, clock);
}

/// Twenty made-up runs fill the board. Without removing them nobody could ever get on it again.
#[test]
fun a_flooded_board_can_be_emptied() {
    let (mut scenario, clock) = start();
    fill(&mut scenario, &clock);
    20u64.do!(|n| remove(&mut scenario, player(n)));
    assert_eq!(scores(&mut scenario), vector[]);
    assert_eq!(submit_easy(&mut scenario, &clock, @0x1, 5), 1);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = leaderboard::ENotOnTheBoard)]
fun refuses_to_remove_someone_who_is_not_there() {
    let (mut scenario, _clock) = start();
    remove(&mut scenario, @0x1);
    abort
}

#[test, expected_failure(abort_code = ts::EEmptyInventory)]
fun a_player_has_no_cap_to_remove_anyone_with() {
    let (mut scenario, _clock) = start();
    scenario.next_tx(@0x1);
    let _cap = scenario.take_from_sender<AdminCap>();
    abort
}

// === The checks: runs the game can produce ===

/// The best runs of 23 Dec (survival_waves.json: 1, 3, 3, 5 and 5 enemies, then 6, 7...; 250 for a yeti's slam kill,
/// 150 for a wolf's, 250 x the wave), at the fastest they could possibly go.
#[test]
fun accepts_the_best_runs_of_todays_game() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 250, 0, 1, 2_000); // fell in wave 1 after its yeti
    submit(&mut scenario, &clock, @0x2, 500, 1, 1, 2_000); // wave 1 cleared
    submit(&mut scenario, &clock, @0x3, 6_700, 5, 17, 24_600); // waves 1 to 5 cleared
    submit(&mut scenario, &clock, @0x4, 10_600, 6, 30, 35_300); // wave 6 too, and all 7 enemies of wave 7
    assert_eq!(scores(&mut scenario), vector[10_600, 6_700, 500, 250]);
    finish(scenario, clock);
}

/// Room for yetis and other enemies: up to 400 points each, up to 2 x n + 6 of them in wave n.
#[test]
fun accepts_the_most_the_limits_allow() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 1_050, 1, 2, HOUR_MS); // 2 x 400 + 250
    submit(&mut scenario, &clock, @0x2, 7_450, 1, 18, HOUR_MS); // waves 1 and 2 full: 8 + 10
    submit(&mut scenario, &clock, @0x3, 11_750, 5, 20, HOUR_MS); // 20 x 400 + 250 x 15
    assert_eq!(scores(&mut scenario), vector[11_750, 7_450, 1_050]);
    finish(scenario, clock);
}

/// The least times, worked out by hand, less the 10% slack. Every one is under today's real fastest time.
#[test]
fun the_least_times_are_right() {
    assert_eq!(leaderboard::min_time_for_testing(0, 0), 0); // nothing killed: no lower limit
    assert_eq!(leaderboard::min_time_for_testing(0, 1), 1_800); // 3.2 - 1.2
    assert_eq!(leaderboard::min_time_for_testing(1, 2), 2_160); // and 0.4. The game today: 2.88
    assert_eq!(leaderboard::min_time_for_testing(2, 5), 6_120); // 6.4 - 1.2 + 4 x 0.4. Today: 7.56
    assert_eq!(leaderboard::min_time_for_testing(5, 20), 20_160); // 16 - 1.2 + 19 x 0.4. Today: 24.66
    assert_eq!(leaderboard::min_time_for_testing(6, 27), 25_560); // Today: 31.32
}

#[test]
fun accepts_a_run_at_exactly_the_least_time() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 450, 1, 2, 2_160);
    assert_eq!(scores(&mut scenario), vector[450]);
    finish(scenario, clock);
}

#[test]
fun accepts_a_hundred_waves() {
    let (mut scenario, clock) = start();
    assert_eq!(leaderboard::min_time_for_testing(100, 5_150), 2_140_560);
    submit(&mut scenario, &clock, @0x1, 1_000_000, 100, 5_150, 2_140_560);
    assert_eq!(scores(&mut scenario), vector[1_000_000]);
    finish(scenario, clock);
}

// === The checks: runs the game can't produce ===

#[test, expected_failure(abort_code = leaderboard::EImpossibleScore)]
fun refuses_one_point_too_many() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 1_051, 1, 2, HOUR_MS);
    abort
}

#[test, expected_failure(abort_code = leaderboard::EImpossibleTime)]
fun refuses_waves_faster_than_the_game_allows() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 450, 1, 2, 2_159);
    abort
}

#[test, expected_failure(abort_code = leaderboard::EImpossibleTime)]
fun refuses_many_waves_in_a_minute() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 20_000, 20, 230, 60_000);
    abort
}

#[test, expected_failure(abort_code = leaderboard::EZeroTime)]
fun refuses_a_run_that_took_no_time() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 100, 0, 1, 0);
    abort
}

#[test, expected_failure(abort_code = leaderboard::EZeroScore)]
fun refuses_a_run_with_no_points() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 0, 0, 0, HOUR_MS);
    abort
}

/// Every cleared wave had at least one enemy.
#[test, expected_failure(abort_code = leaderboard::EImpossibleKills)]
fun refuses_too_few_enemies_for_the_waves() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 500, 2, 1, HOUR_MS);
    abort
}

/// Waves 1 to 3 can have 8 + 10 + 12 = 30 enemies at the most.
#[test, expected_failure(abort_code = leaderboard::EImpossibleKills)]
fun refuses_more_enemies_than_can_have_come() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 1_000, 2, 31, HOUR_MS);
    abort
}

#[test, expected_failure(abort_code = leaderboard::ETooManyWaves)]
fun refuses_more_than_a_hundred_waves() {
    let (mut scenario, clock) = start();
    submit(&mut scenario, &clock, @0x1, 1_000, 101, 5_252, 1_000 * HOUR_MS);
    abort
}

/// Huge numbers end in a clear refusal, not in broken sums.
#[test, expected_failure(abort_code = leaderboard::ETooManyWaves)]
fun refuses_the_biggest_numbers_there_are() {
    let (mut scenario, clock) = start();
    let max = std::u64::max_value!();
    submit(&mut scenario, &clock, @0x1, max, max, max, max);
    abort
}

#[test, expected_failure(abort_code = leaderboard::EImpossibleKills)]
fun refuses_the_biggest_number_of_enemies_there_is() {
    let (mut scenario, clock) = start();
    let max = std::u64::max_value!();
    submit(&mut scenario, &clock, @0x1, max, 1, max, max);
    abort
}

/// If an upgrade ever moves the board on, this version of the code can't write to it any more.
#[test, expected_failure(abort_code = leaderboard::EWrongVersion)]
fun refuses_a_board_of_another_version() {
    let (mut scenario, clock) = start();
    scenario.next_tx(@0x1);
    let mut board = scenario.take_shared<Leaderboard>();
    board.set_version_for_testing(2);
    board.submit_score(100, 0, 1, HOUR_MS, &clock, scenario.ctx());
    abort
}

/// The game has moved on to `runs`: nobody can send this board anything any more, and it can still be read.
#[test, expected_failure(abort_code = leaderboard::EWrongVersion)]
fun a_retired_board_takes_no_more_scores() {
    let (mut scenario, clock) = start();
    submit_easy(&mut scenario, &clock, @0x1, 300);
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>();
    let mut board = scenario.take_shared<Leaderboard>();
    cap.retire(&mut board);
    ts::return_shared(board);
    scenario.return_to_sender(cap);
    assert_eq!(scores(&mut scenario), vector[300]);
    submit_easy(&mut scenario, &clock, @0x2, 400);
    abort
}
