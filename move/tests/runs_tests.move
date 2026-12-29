#[test_only]
module lofi_game::runs_tests;

use lofi_game::leaderboard::{Self, AdminCap};
use lofi_game::runs::{Self, Hall, PlaceRemoved, Run, RunClaimed, RunClosed, RunOpened, WaveTold};
use std::unit_test::assert_eq;
use sui::clock::{Self, Clock};
use sui::event;
use sui::test_scenario::{Self as ts, Scenario};

const PUBLISHER: address = @0xA11CE;
const NOON: u64 = 1_767_092_400_000;

/// A key pair made up for these tests (its secret half is 32 times the byte 7), and the address Sui gives to it.
const KEY: vector<u8> = x"ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c";
const REFEREE: address = @0xa0ccc8bcc83f6c628340134f8546a21e0618fd1aaa02432bba454c4a2c2233da;

const CANYON: u8 = 0;
const HUNT: u8 = 1;

// === Helpers ===

fun start(): (Scenario, Clock) {
    let mut scenario = ts::begin(PUBLISHER);
    leaderboard::init_for_testing(scenario.ctx());
    let mut clock = clock::create_for_testing(scenario.ctx());
    clock.set_for_testing(NOON);
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>();
    runs::create_hall(&cap, KEY, scenario.ctx());
    scenario.return_to_sender(cap);
    (scenario, clock)
}

fun finish(scenario: Scenario, clock: Clock) {
    clock.destroy_for_testing();
    scenario.end();
}

/// So many wolves, club yetis, dagger yetis, shield yetis, cowards with a club, cowards with a spear, mammoths.
fun wolves(n: u8): vector<u8> { vector[n, 0, 0, 0, 0, 0, 0] }

fun nobody(): vector<u8> { wolves(0) }

fun open_as(scenario: &mut Scenario, clock: &Clock, who: address, mode: u8, level: u8): ID {
    scenario.next_tx(who);
    let mut hall = scenario.take_shared<Hall>();
    hall.open(mode, level, clock, scenario.ctx());
    ts::return_shared(hall);
    assert_eq!(event::events_by_type<RunOpened>().length(), 1);
    scenario.next_tx(REFEREE);
    ts::most_recent_id_shared<Run>().destroy_some()
}

fun open(scenario: &mut Scenario, clock: &Clock, mode: u8): ID { open_as(scenario, clock, REFEREE, mode, 7) }

fun mark_as(
    scenario: &mut Scenario,
    clock: &Clock,
    who: address,
    id: ID,
    wave: u64,
    fallen: vector<u8>,
    slams: u8,
    time_ms: u64,
) {
    scenario.next_tx(who);
    let mut run = scenario.take_shared_by_id<Run>(id);
    run.mark(wave, fallen, slams, time_ms, clock, scenario.ctx());
    ts::return_shared(run);
    assert_eq!(event::events_by_type<WaveTold>().length(), 1);
}

fun mark(scenario: &mut Scenario, clock: &Clock, id: ID, wave: u64, fallen: vector<u8>, slams: u8, time_ms: u64) {
    mark_as(scenario, clock, REFEREE, id, wave, fallen, slams, time_ms);
}

fun close_as(
    scenario: &mut Scenario,
    clock: &Clock,
    who: address,
    id: ID,
    wave: u64,
    fallen: vector<u8>,
    slams: u8,
    time_ms: u64,
) {
    scenario.next_tx(who);
    let mut run = scenario.take_shared_by_id<Run>(id);
    run.close(wave, fallen, slams, time_ms, clock, scenario.ctx());
    ts::return_shared(run);
    assert_eq!(event::events_by_type<RunClosed>().length(), 1);
}

fun close(scenario: &mut Scenario, clock: &Clock, id: ID, wave: u64, fallen: vector<u8>, slams: u8, time_ms: u64) {
    close_as(scenario, clock, REFEREE, id, wave, fallen, slams, time_ms);
}

/// The player takes it, and this is the place it took (0 = the board did not change). (The permit has its own tests.)
fun claim(scenario: &mut Scenario, id: ID, player: address): u64 {
    scenario.next_tx(player);
    let mut hall = scenario.take_shared<Hall>();
    let mut run = scenario.take_shared_by_id<Run>(id);
    hall.claim_for_testing(&mut run, scenario.ctx());
    ts::return_shared(run);
    ts::return_shared(hall);
    let events = event::events_by_type<RunClaimed>();
    assert_eq!(events.length(), 1);
    events[0].rank_of()
}

/// Points, kills, time and waves told so far.
fun numbers(scenario: &mut Scenario, id: ID): vector<u64> {
    scenario.next_tx(PUBLISHER);
    let run = scenario.take_shared_by_id<Run>(id);
    let (score, kills, time_ms, waves) = run.numbers();
    ts::return_shared(run);
    vector[score, kills, time_ms, waves]
}

/// A hunt that is over within its first wave, after so many ms, and the place it takes.
fun short_hunt(scenario: &mut Scenario, clock: &mut Clock, player: address, ms: u64): u64 {
    let id = open(scenario, clock, HUNT);
    clock.increment_for_testing(ms);
    close(scenario, clock, id, 1, nobody(), 0, ms);
    claim(scenario, id, player)
}

/// A canyon run through so many waves of wolves (one in each), and the place it takes. Its points: 100 for each wave
/// and 250, 500, 750...
fun canyon(scenario: &mut Scenario, clock: &mut Clock, player: address, waves: u64): u64 {
    let id = open(scenario, clock, CANYON);
    waves.do!(|n| {
        clock.increment_for_testing(5_000);
        mark(scenario, clock, id, n + 1, wolves(1), 0, (n + 1) * 5_000);
    });
    close(scenario, clock, id, waves + 1, nobody(), 0, waves * 5_000);
    claim(scenario, id, player)
}

fun hunters(scenario: &mut Scenario): vector<address> {
    scenario.next_tx(PUBLISHER);
    let hall = scenario.take_shared<Hall>();
    let list = hall.hunt().map_ref!(|p| p.player());
    ts::return_shared(hall);
    list
}

fun player(n: u64): address { sui::address::from_u256((0x1000 + n) as u256) }

// === The hall ===

#[test]
fun starts_empty_and_knows_the_referee_by_its_key() {
    let (mut scenario, clock) = start();
    scenario.next_tx(PUBLISHER);
    let hall = scenario.take_shared<Hall>();
    assert_eq!(hall.referee(), REFEREE);
    assert_eq!(hall.opened(), 0);
    assert!(hall.canyon().is_empty() && hall.hunt().is_empty());
    ts::return_shared(hall);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::EWrongKey)]
fun refuses_a_key_that_is_none() {
    let (mut scenario, _clock) = start();
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>();
    runs::create_hall(&cap, b"too short", scenario.ctx());
    abort
}

// === A run in the canyon ===

/// From the first second to the leaderboard: nobody ever says how many points it has.
#[test]
fun adds_up_a_whole_run_by_itself() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(6_000);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 5_000); // 100 + 250
    assert_eq!(numbers(&mut scenario, id), vector[350, 1, 5_000, 1]);
    clock.increment_for_testing(8_000);
    mark(&mut scenario, &clock, id, 2, wolves(2), 1, 12_500); // 200 + 50 for the slam + 500
    assert_eq!(numbers(&mut scenario, id), vector[1_100, 3, 12_500, 2]);
    clock.increment_for_testing(9_000);
    mark(&mut scenario, &clock, id, 3, vector[1, 1, 0, 0, 0, 0, 0], 0, 21_000); // 100 + 200 + 750
    clock.increment_for_testing(5_000);
    close(&mut scenario, &clock, id, 4, wolves(2), 2, 26_000); // 200 + 100, and no wave bonus
    assert_eq!(numbers(&mut scenario, id), vector[2_450, 7, 26_000, 4]);

    assert_eq!(claim(&mut scenario, id, @0x1), 1);
    scenario.next_tx(PUBLISHER);
    let hall = scenario.take_shared<Hall>();
    let place = &hall.canyon()[0];
    assert_eq!(place.player(), @0x1);
    assert_eq!(place.run(), id);
    assert_eq!(place.score(), 2_450);
    assert_eq!(place.wave(), 4); // the one he fell in
    assert_eq!(place.time_ms(), 26_000);
    assert_eq!(place.level(), 7);
    assert!(hall.hunt().is_empty());
    ts::return_shared(hall);
    finish(scenario, clock);
}

/// Every kind of enemy has its own worth.
#[test]
fun knows_what_each_of_them_is_worth() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    9u64.do!(|n| {
        clock.increment_for_testing(5_000);
        mark(&mut scenario, &clock, id, n + 1, wolves(1), 0, (n + 1) * 5_000);
    });
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 10, vector[1, 1, 1, 1, 1, 1, 1], 0, 105_000);
    scenario.next_tx(PUBLISHER);
    let run = scenario.take_shared_by_id<Run>(id);
    assert_eq!(run.wave_points_for_testing(9), 100 + 9 * 250);
    assert_eq!(run.wave_points_for_testing(10), 100 + 200 + 250 + 300 + 150 + 150 + 1_000 + 10 * 250);
    ts::return_shared(run);
    finish(scenario, clock);
}

/// The most a wave can bring, for the first twenty: data/survival_waves.json, a yeti counted as two wolves.
#[test]
fun lets_through_what_the_game_brings_at_the_most() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    let most = vector[1, 2, 3, 4, 5, 7, 8, 10, 11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31, 33];
    let mut time = 0;
    most.length().do!(|n| {
        clock.increment_for_testing(30_000);
        time = time + 30_000;
        mark(&mut scenario, &clock, id, n + 1, wolves(most[n]), 0, time);
    });
    assert_eq!(numbers(&mut scenario, id)[1], 304);
    finish(scenario, clock);
}

/// The fastest robot (tests/wave_times.gd, a Lofi of level 30 with everything there is) needed 2,667 ms for the first
/// wave and 13,382 ms for fourteen enemies. The least time is about half of that.
#[test]
fun lets_the_fastest_player_through() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(1_500);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 1_500);
    clock.increment_for_testing(1_900);
    mark(&mut scenario, &clock, id, 2, wolves(2), 0, 3_400);
    finish(scenario, clock);
}

/// On a slow line several waves arrive at once: they are told in one go, one after the other.
#[test]
fun takes_waves_that_come_late() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(40_000);
    scenario.next_tx(REFEREE);
    let mut run = scenario.take_shared_by_id<Run>(id);
    run.mark(1, wolves(1), 0, 5_000, &clock, scenario.ctx());
    run.mark(2, wolves(2), 0, 12_000, &clock, scenario.ctx());
    run.close(3, wolves(1), 0, 15_000, &clock, scenario.ctx());
    let (score, kills, time_ms, waves) = run.numbers();
    assert_eq!(vector[score, kills, time_ms, waves], vector[1_150, 4, 15_000, 3]);
    assert!(run.is_over());
    ts::return_shared(run);
    finish(scenario, clock);
}

// === A hunt ===

#[test]
fun times_a_whole_hunt() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(25_500);
    mark(&mut scenario, &clock, id, 1, wolves(2), 0, 25_010);
    clock.increment_for_testing(25_000);
    mark(&mut scenario, &clock, id, 2, vector[0, 1, 0, 0, 2, 1, 0], 1, 50_000);
    clock.increment_for_testing(10_000);
    close(&mut scenario, &clock, id, 3, nobody(), 0, 60_100);
    assert_eq!(numbers(&mut scenario, id), vector[0, 6, 60_100, 3]); // time counts there, not points
    assert_eq!(claim(&mut scenario, id, @0x1), 1);
    scenario.next_tx(PUBLISHER);
    let hall = scenario.take_shared<Hall>();
    let place = &hall.hunt()[0];
    assert_eq!(place.time_ms(), 60_100);
    assert_eq!(place.wave(), 3);
    assert!(hall.canyon().is_empty());
    ts::return_shared(hall);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::EAheadOfTheClock)]
fun refuses_a_hunt_longer_than_the_time_that_has_passed() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(10_000);
    close(&mut scenario, &clock, id, 1, nobody(), 0, 12_001);
    abort
}

#[test]
fun two_clocks_may_differ_by_two_seconds() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(10_000);
    close(&mut scenario, &clock, id, 1, nobody(), 0, 12_000);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::ETooFast)]
fun refuses_a_wave_of_the_hunt_before_its_time() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(25_000);
    mark(&mut scenario, &clock, id, 1, nobody(), 0, 24_999);
    abort
}

/// Half an hour that was never told while it went on.
#[test, expected_failure(abort_code = runs::EWaveMissing)]
fun refuses_a_hunt_nobody_heard_of_on_the_way() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(1_800_000);
    close(&mut scenario, &clock, id, 1, nobody(), 0, 1_800_000);
    abort
}

#[test, expected_failure(abort_code = runs::ETooFast)]
fun refuses_a_time_that_does_not_fit_the_wave() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(30_000);
    mark(&mut scenario, &clock, id, 1, nobody(), 0, 25_000);
    close(&mut scenario, &clock, id, 2, nobody(), 0, 24_000);
    abort
}

#[test, expected_failure(abort_code = runs::ETooManyFallen)]
fun refuses_more_than_a_wave_of_the_hunt_can_send() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(25_000);
    mark(&mut scenario, &clock, id, 1, wolves(61), 0, 25_000);
    abort
}

// === What the canyon can't bring ===

#[test, expected_failure(abort_code = runs::ETooManyFallen)]
fun refuses_a_wolf_too_many() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, wolves(2), 0, 60_000);
    abort
}

/// Four shield yetis are as much as twelve wolves, and the ninth wave has eleven.
#[test, expected_failure(abort_code = runs::ETooManyFallen)]
fun refuses_a_wave_that_is_too_strong() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    8u64.do!(|n| {
        clock.increment_for_testing(5_000);
        mark(&mut scenario, &clock, id, n + 1, wolves(1), 0, (n + 1) * 5_000);
    });
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 9, vector[0, 0, 0, 4, 0, 0, 0], 0, 100_000);
    abort
}

#[test, expected_failure(abort_code = runs::ETooManyMammoths)]
fun refuses_a_mammoth_before_the_tenth_wave() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, vector[0, 0, 0, 0, 0, 0, 1], 0, 60_000);
    abort
}

#[test, expected_failure(abort_code = runs::ETooManySlams)]
fun refuses_more_slams_than_enemies() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, wolves(1), 2, 60_000);
    abort
}

#[test, expected_failure(abort_code = runs::ENobodyFell)]
fun refuses_a_cleared_wave_without_enemies() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, nobody(), 0, 60_000);
    abort
}

#[test, expected_failure(abort_code = runs::ETooFast)]
fun refuses_a_wave_nobody_can_clear_that_fast() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 10_000);
    mark(&mut scenario, &clock, id, 2, wolves(2), 0, 11_899); // 1,500 + 400 at the least
    abort
}

/// A whole run at once, right after it was opened: Sui's clock hasn't moved.
#[test, expected_failure(abort_code = runs::EAheadOfTheClock)]
fun refuses_a_run_that_is_made_up_in_one_go() {
    let (mut scenario, clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 1_500);
    mark(&mut scenario, &clock, id, 2, wolves(2), 0, 3_400);
    abort
}

#[test, expected_failure(abort_code = runs::EWrongKinds)]
fun refuses_kinds_it_does_not_know() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, vector[1, 0, 0, 0, 0, 0, 0, 0], 0, 60_000);
    abort
}

// === One after the other, and nothing after the end ===

#[test, expected_failure(abort_code = runs::EWrongWave)]
fun refuses_a_wave_twice() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 10_000);
    mark(&mut scenario, &clock, id, 1, wolves(1), 0, 20_000);
    abort
}

#[test, expected_failure(abort_code = runs::EWrongWave)]
fun refuses_to_skip_a_wave() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark(&mut scenario, &clock, id, 5, wolves(1), 0, 10_000);
    abort
}

#[test, expected_failure(abort_code = runs::ERunIsOver)]
fun refuses_a_wave_after_he_has_fallen() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    close(&mut scenario, &clock, id, 1, wolves(1), 0, 10_000);
    mark(&mut scenario, &clock, id, 2, wolves(1), 0, 20_000);
    abort
}

// === Who may do it ===

#[test, expected_failure(abort_code = runs::ENotTheReferee)]
fun only_the_referee_opens_runs() {
    let (mut scenario, clock) = start();
    open_as(&mut scenario, &clock, @0x1, CANYON, 7);
    abort
}

#[test, expected_failure(abort_code = runs::ENotTheReferee)]
fun only_the_referee_tells_of_waves() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    mark_as(&mut scenario, &clock, @0x1, id, 1, wolves(1), 0, 10_000);
    abort
}

#[test, expected_failure(abort_code = runs::ENotTheReferee)]
fun only_the_referee_ends_a_run() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(60_000);
    close_as(&mut scenario, &clock, @0x1, id, 1, wolves(1), 0, 10_000);
    abort
}

#[test, expected_failure(abort_code = runs::EUnknownMode)]
fun refuses_a_kind_of_survival_there_is_not() {
    let (mut scenario, clock) = start();
    open(&mut scenario, &clock, 2);
    abort
}

#[test, expected_failure(abort_code = runs::EUnknownLevel)]
fun refuses_a_level_lofi_can_not_have() {
    let (mut scenario, clock) = start();
    open_as(&mut scenario, &clock, REFEREE, CANYON, 31);
    abort
}

#[test]
fun a_new_referee_takes_over() {
    let (mut scenario, clock) = start();
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>();
    let mut hall = scenario.take_shared<Hall>();
    runs::set_referee(&cap, &mut hall, x"0000000000000000000000000000000000000000000000000000000000000001");
    let new = hall.referee();
    assert!(new != REFEREE);
    ts::return_shared(hall);
    scenario.return_to_sender(cap);
    open_as(&mut scenario, &clock, new, CANYON, 1);
    finish(scenario, clock);
}

// === Whose run it is ===

/// The permit is a real signature, made outside of these tests with the key above: over the words in `runs::PERMIT`,
/// the run's ID and the player's address.
const PLAYER: address = @0xBEEF;
const RUN_ID: address = @0xdba72804cc9504a82bbaa13ed4a83a0e2c6219d7e45125cf57fd10cbab957a97;
const PERMIT: vector<u8> =
    x"1ec7c5203fd86653877466e133854bd9edae2eeefe141f6fc153489db510652f42339733f8747f4e635f364fcfbda727f015c56446e48047cf8ba3b20093c608";

fun a_hunt_of_ten_seconds(scenario: &mut Scenario, clock: &mut Clock): ID {
    let id = open(scenario, clock, HUNT);
    clock.increment_for_testing(10_000);
    close(scenario, clock, id, 1, nobody(), 0, 10_000);
    id
}

fun claim_with(scenario: &mut Scenario, id: ID, who: address, permit: vector<u8>) {
    scenario.next_tx(who);
    let mut hall = scenario.take_shared<Hall>();
    let mut run = scenario.take_shared_by_id<Run>(id);
    hall.claim(&mut run, permit, scenario.ctx());
    assert_eq!(run.claimed_by(), option::some(who));
    ts::return_shared(run);
    ts::return_shared(hall);
}

#[test]
fun whoever_played_it_takes_it_with_the_referees_word() {
    let (mut scenario, mut clock) = start();
    let id = a_hunt_of_ten_seconds(&mut scenario, &mut clock);
    assert_eq!(id.to_address(), RUN_ID); // (another one? then the signature above has to be made again)
    claim_with(&mut scenario, id, PLAYER, PERMIT);
    assert_eq!(hunters(&mut scenario), vector[PLAYER]);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::EWrongPermit)]
fun nobody_else_can_use_that_word() {
    let (mut scenario, mut clock) = start();
    let id = a_hunt_of_ten_seconds(&mut scenario, &mut clock);
    claim_with(&mut scenario, id, @0xBAD, PERMIT);
    abort
}

#[test, expected_failure(abort_code = runs::EWrongPermit)]
fun it_is_no_good_for_another_run() {
    let (mut scenario, mut clock) = start();
    a_hunt_of_ten_seconds(&mut scenario, &mut clock);
    let id = a_hunt_of_ten_seconds(&mut scenario, &mut clock);
    claim_with(&mut scenario, id, PLAYER, PERMIT);
    abort
}

#[test, expected_failure(abort_code = runs::EAlreadyClaimed)]
fun a_run_has_one_player() {
    let (mut scenario, mut clock) = start();
    let id = a_hunt_of_ten_seconds(&mut scenario, &mut clock);
    claim(&mut scenario, id, @0x1);
    claim(&mut scenario, id, @0x2);
    abort
}

#[test, expected_failure(abort_code = runs::ERunGoesOn)]
fun a_run_that_goes_on_has_no_place_yet() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, HUNT);
    clock.increment_for_testing(30_000);
    mark(&mut scenario, &clock, id, 1, nobody(), 0, 25_000);
    claim(&mut scenario, id, @0x1);
    abort
}

#[test, expected_failure(abort_code = runs::ENothingToRank)]
fun a_run_without_a_point_has_no_place() {
    let (mut scenario, mut clock) = start();
    let id = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(30_000);
    close(&mut scenario, &clock, id, 1, nobody(), 0, 20_000);
    claim(&mut scenario, id, @0x1);
    abort
}

// === The leaderboards ===

#[test]
fun the_most_points_come_first_in_the_canyon() {
    let (mut scenario, mut clock) = start();
    assert_eq!(canyon(&mut scenario, &mut clock, @0x1, 2), 1);
    assert_eq!(canyon(&mut scenario, &mut clock, @0x2, 4), 1);
    assert_eq!(canyon(&mut scenario, &mut clock, @0x3, 1), 3);
    assert_eq!(canyon(&mut scenario, &mut clock, @0x4, 3), 2);
    assert_eq!(canyon(&mut scenario, &mut clock, @0x5, 3), 3); // the same score: behind whoever was there first
    scenario.next_tx(PUBLISHER);
    let hall = scenario.take_shared<Hall>();
    assert_eq!(hall.canyon().map_ref!(|p| p.score()), vector[2_900, 1_800, 1_800, 950, 350]);
    assert_eq!(hall.canyon().map_ref!(|p| p.player()), vector[@0x2, @0x4, @0x5, @0x1, @0x3]);
    assert_eq!(hall.opened(), 5);
    ts::return_shared(hall);
    finish(scenario, clock);
}

#[test]
fun one_place_for_each_player_and_only_a_better_run_takes_it() {
    let (mut scenario, mut clock) = start();
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x1, 9_000), 1);
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 5_000), 2);
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 4_000), 0); // worse
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 5_000), 0); // the same
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 7_000), 2); // better, still second
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 12_000), 1);
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0x2, 13_000), 1); // the first beats their own best
    assert_eq!(hunters(&mut scenario), vector[@0x2, @0x1]);
    finish(scenario, clock);
}

#[test]
fun a_full_board_keeps_the_best_hundred() {
    let (mut scenario, mut clock) = start();
    100u64.do!(|n| assert_eq!(short_hunt(&mut scenario, &mut clock, player(n), 20_000 - n * 100), n + 1));
    assert_eq!(short_hunt(&mut scenario, &mut clock, player(100), 10_100), 0); // as long as the last one: too late
    assert_eq!(hunters(&mut scenario).length(), 100);
    assert_eq!(short_hunt(&mut scenario, &mut clock, player(101), 10_101), 100); // the last one has to go
    assert_eq!(short_hunt(&mut scenario, &mut clock, player(102), 20_001), 1);
    let now = hunters(&mut scenario);
    assert_eq!(now.length(), 100);
    assert!(now[0] == player(102) && !now.contains(&player(99)) && !now.contains(&player(101)));
    // somebody who is on it moves up, and nobody drops out
    assert_eq!(short_hunt(&mut scenario, &mut clock, player(98), 21_000), 1);
    assert_eq!(hunters(&mut scenario).length(), 100);
    finish(scenario, clock);
}

// === Cleaning up ===

fun remove_as(scenario: &mut Scenario, who: address, player: address) {
    scenario.next_tx(who);
    let mut hall = scenario.take_shared<Hall>();
    hall.remove(HUNT, player, scenario.ctx());
    ts::return_shared(hall);
    assert_eq!(event::events_by_type<PlaceRemoved>().length(), 1);
}

#[test]
fun a_made_up_run_can_be_taken_off() {
    let (mut scenario, mut clock) = start();
    short_hunt(&mut scenario, &mut clock, @0x1, 5_000);
    short_hunt(&mut scenario, &mut clock, @0xBAD, 20_000);
    remove_as(&mut scenario, REFEREE, @0xBAD);
    assert_eq!(hunters(&mut scenario), vector[@0x1]);
    assert_eq!(short_hunt(&mut scenario, &mut clock, @0xBAD, 4_000), 2); // not a ban
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::ENotTheReferee)]
fun players_can_not_take_each_other_off() {
    let (mut scenario, mut clock) = start();
    short_hunt(&mut scenario, &mut clock, @0x1, 5_000);
    remove_as(&mut scenario, @0x2, @0x1);
    abort
}

#[test, expected_failure(abort_code = runs::ENotOnTheBoard)]
fun nobody_is_taken_off_who_is_not_there() {
    let (mut scenario, _clock) = start();
    remove_as(&mut scenario, REFEREE, @0x1);
    abort
}

// === The game changes ===

fun set_rules(scenario: &mut Scenario, points: vector<u64>, strength: vector<u64>) {
    scenario.next_tx(PUBLISHER);
    let cap = scenario.take_from_sender<AdminCap>();
    let mut hall = scenario.take_shared<Hall>();
    runs::set_rules(&cap, &mut hall, points, 60, 300, strength, vector[4, 8], 5, 1, 1_000, 100, 20_000, 9);
    ts::return_shared(hall);
    scenario.return_to_sender(cap);
}

/// An eighth kind of enemy, and other numbers: a run that goes on keeps the rules it began with.
#[test]
fun a_run_keeps_the_rules_it_began_with() {
    let (mut scenario, mut clock) = start();
    let old = open(&mut scenario, &clock, CANYON);
    set_rules(&mut scenario, vector[10, 20, 30, 40, 50, 60, 70, 80], vector[1, 1, 1, 1, 1, 1, 1, 1]);
    let new = open(&mut scenario, &clock, CANYON);
    clock.increment_for_testing(30_000);
    mark(&mut scenario, &clock, old, 1, wolves(1), 1, 5_000);
    assert_eq!(numbers(&mut scenario, old)[0], 100 + 50 + 250);
    mark(&mut scenario, &clock, new, 1, vector[1, 0, 0, 0, 0, 0, 0, 3], 1, 5_000);
    assert_eq!(numbers(&mut scenario, new)[0], 10 + 3 * 80 + 60 + 300);
    finish(scenario, clock);
}

#[test, expected_failure(abort_code = runs::EWrongRules)]
fun refuses_rules_that_do_not_fit_together() {
    let (mut scenario, _clock) = start();
    set_rules(&mut scenario, vector[10, 20, 30, 40, 50, 60, 70, 80], vector[1, 1, 1, 1, 1, 1, 1]);
    abort
}

/// Once an upgrade has moved the hall on, this version of the code can't write into it any more.
#[test, expected_failure(abort_code = runs::EWrongVersion)]
fun refuses_a_hall_of_another_version() {
    let (mut scenario, clock) = start();
    scenario.next_tx(REFEREE);
    let mut hall = scenario.take_shared<Hall>();
    hall.set_version_for_testing(2);
    ts::return_shared(hall);
    open(&mut scenario, &clock, CANYON);
    abort
}
