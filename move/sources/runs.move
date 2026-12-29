/// Both leaderboards of "Lofi: Desolation of Snowmother", and the proof behind every place on them.
///
/// Survival comes in two kinds: the canyon (the most points win) and the hunt (the longest time wins). Every run of
/// either is an object of its own on Sui, made the moment the run begins. While somebody plays, this contract is told
/// wave by wave who has fallen, and it
///   - keeps the time. When the run began and when each wave was told is Sui's own clock. So nobody can claim half an
///     hour that was ten minutes, or write a whole run down at once afterwards;
///   - adds up the points itself, from who has fallen and from what `Rules` says they are worth;
///   - refuses what the game can't do, whatever comes out of order, and whatever comes after the end;
///   - gives a run one place, once, to the player who signs for it.
/// There is no function that takes a score. Everything a place says can be worked out again from its run.
///
/// WHO WRITES. Only the game's own server, the `referee`. It passes on what the player's browser tells it. It can't
/// change a wave that has been told, and it can't put a run on the board without the player's own signature.
///
/// WHAT THIS DOES NOT PROVE: that a person played. The news comes from a browser, and a program could make it up. But
/// it would have to do so while Sui's clock is running, wave after wave, for as long as such a run takes.
module lofi_game::runs;

use lofi_game::leaderboard::AdminCap;
use sui::address;
use sui::clock::Clock;
use sui::ed25519;
use sui::event;
use sui::hash;

/// The code version that may write into the hall (see `Hall.version`).
const VERSION: u64 = 1;

/// The two kinds of survival: `Run.mode`.
const CANYON: u8 = 0;
const HUNT: u8 = 1;

/// The kinds of enemies, in the order of `fallen`: wolf, club yeti, dagger yeti, shield yeti, coward with a club,
/// coward with a spear, mammoth.
const MAMMOTH: u64 = 6;

/// How many players each leaderboard holds.
const PLACES: u64 = 100;

/// A ceiling that keeps a run small. The hunt would need seven hours for it, and the canyon has never got near 100.
const MAX_WAVES: u64 = 1_000;

/// Lofi's highest level.
const TOP_LEVEL: u8 = 30;

/// The game's clock and Sui's are never quite the same.
const SPARE_MS: u64 = 2_000;

/// A hunt shorter than this is none.
const SHORTEST_HUNT_MS: u64 = 1_000;

/// What the referee signs to let a player have a run: this, the run's ID and the player's address.
const PERMIT: vector<u8> = b"Lofi: this run belongs to ";

// === Errors ===

#[error]
const EWrongVersion: vector<u8> = b"This version of the game's contract is out of date";
#[error]
const ENotTheReferee: vector<u8> = b"Only the game's server writes runs";
#[error]
const EWrongKey: vector<u8> = b"An Ed25519 public key has 32 bytes";
#[error]
const EWrongRules: vector<u8> = b"Every kind of enemy needs its points and its strength";
#[error]
const EUnknownMode: vector<u8> = b"0 is the canyon, 1 is the hunt";
#[error]
const EUnknownLevel: vector<u8> = b"Lofi has no such level";
#[error]
const ERunIsOver: vector<u8> = b"This run is over";
#[error]
const ERunGoesOn: vector<u8> = b"This run is not over yet";
#[error]
const EWrongWave: vector<u8> = b"Waves are told one after the other, each of them once";
#[error]
const ETooManyWaves: vector<u8> = b"More waves than a run can have";
#[error]
const EWrongKinds: vector<u8> = b"One number for every kind of enemy";
#[error]
const ETooManyFallen: vector<u8> = b"More enemies than this wave brings";
#[error]
const ETooManyMammoths: vector<u8> = b"More mammoths than have come so far";
#[error]
const ETooManySlams: vector<u8> = b"More slams than enemies";
#[error]
const ENobodyFell: vector<u8> = b"A wave is only cleared when somebody has fallen";
#[error]
const ETooFast: vector<u8> = b"Nobody is this fast";
#[error]
const EAheadOfTheClock: vector<u8> = b"That is longer than the time that has passed on Sui";
#[error]
const EWaveMissing: vector<u8> = b"A wave of this hunt was never told";
#[error]
const ENothingToRank: vector<u8> = b"There is nothing in this run to rank";
#[error]
const EAlreadyClaimed: vector<u8> = b"This run has its player";
#[error]
const EWrongPermit: vector<u8> = b"This run was not played by you";
#[error]
const ENotOnTheBoard: vector<u8> = b"That player is not on the board";

// === Types ===

/// The shared object with both leaderboards in it.
public struct Hall has key {
    id: UID,
    /// Must equal `VERSION`. Old versions of a package can be called forever, so an upgrade moves this on.
    version: u64,
    /// The only address that may open runs and write into them.
    referee: address,
    /// Its Ed25519 public key.
    referee_key: vector<u8>,
    /// What new runs are measured by.
    rules: Rules,
    /// How many runs have been opened in all.
    opened: u64,
    /// The best run of each player, the most points first.
    canyon: vector<Place>,
    /// The best hunt of each player, the longest first.
    hunt: vector<Place>,
}

/// What the game can do. The numbers are the game's own (scripts/modes/survival.gd, scripts/modes/hunt.gd and
/// data/survival_waves.json; tests/test_sui.gd compares them). They stand in here and not in the code because the game
/// still grows. Every run keeps the ones it was played by.
public struct Rules has copy, drop, store {
    /// The canyon: points for each kind of enemy, 50 more for one beaten with the slam, and 250 times the wave's
    /// number for clearing it.
    points: vector<u64>,
    slam_points: u64,
    wave_points: u64,
    /// How much each kind counts for when a wave is made up: a wolf 1, a shield yeti 3. (Mammoths are counted apart.)
    strength: vector<u64>,
    /// The canyon: all of wave n together, for the first waves, and what each one after them has more.
    wave_strength: vector<u64>,
    more_strength: u64,
    /// So many mammoths at most for every ten waves of the canyon.
    mammoths: u64,
    /// The canyon: no wave takes less time than this, and this more for every enemy after its first.
    least_wave_ms: u64,
    least_enemy_ms: u64,
    /// The hunt: how long a wave lasts, and how many can fall in one.
    hunt_wave_ms: u64,
    hunt_most: u64,
}

/// One run, from its first second to its last. Shared, so that everybody can look at it.
public struct Run has key {
    id: UID,
    /// The how-manieth run of all.
    number: u64,
    mode: u8,
    /// Lofi's level.
    level: u8,
    referee: address,
    rules: Rules,
    /// Sui's clock when it began, and when it was over (0 = it goes on).
    opened_at_ms: u64,
    closed_at_ms: u64,
    /// Every wave as it was told. Once the run is over the last one is the wave Lofi fell in.
    waves: vector<Wave>,
    /// Added up from the waves. The hunt has no points.
    score: u64,
    kills: u64,
    mammoths: u64,
    /// The game's clock, which stands still in a pause.
    time_ms: u64,
    /// Who has signed for it.
    player: Option<address>,
}

/// One wave of a run.
public struct Wave has copy, drop, store {
    /// Sui's clock when it was told.
    told_at_ms: u64,
    /// The game's clock when it was over.
    time_ms: u64,
    /// How many of each kind have fallen, and how many of them to the slam.
    fallen: vector<u8>,
    slams: u8,
    /// What this wave has brought, worked out here.
    points: u64,
}

/// One player's best run on a leaderboard.
public struct Place has copy, drop, store {
    player: address,
    /// The proof: the `Run` this place comes from.
    run: ID,
    number: u64,
    score: u64,
    /// The wave Lofi fell in.
    wave: u64,
    kills: u64,
    time_ms: u64,
    level: u8,
    /// Sui's clock when the run was over.
    closed_at_ms: u64,
}

public struct RunOpened has copy, drop {
    run: ID,
    number: u64,
    mode: u8,
    level: u8,
    opened_at_ms: u64,
}

public struct WaveTold has copy, drop {
    run: ID,
    wave: u64,
    points: u64,
    score: u64,
    time_ms: u64,
    told_at_ms: u64,
}

public struct RunClosed has copy, drop {
    run: ID,
    mode: u8,
    wave: u64,
    score: u64,
    kills: u64,
    time_ms: u64,
    closed_at_ms: u64,
}

/// `rank` is the place this run took, 1 is the top. 0 = the player has a better one there, or the board is full of
/// better ones.
public struct RunClaimed has copy, drop {
    run: ID,
    mode: u8,
    player: address,
    rank: u64,
}

public struct PlaceRemoved has copy, drop {
    mode: u8,
    player: address,
    run: ID,
}

// === Setting it up (whoever holds the `AdminCap`) ===

/// Makes the hall. (An upgrade doesn't run `init`, so this has to be called once.)
public fun create_hall(_: &AdminCap, referee_key: vector<u8>, ctx: &mut TxContext) {
    transfer::share_object(Hall {
        id: object::new(ctx),
        version: VERSION,
        referee: address_of(&referee_key),
        referee_key,
        rules: Rules {
            points: vector[100, 200, 250, 300, 150, 150, 1_000],
            slam_points: 50,
            wave_points: 250,
            strength: vector[1, 2, 2, 3, 2, 2, 0],
            wave_strength: vector[1, 2, 3, 4, 5, 7, 8, 10, 11, 13, 15, 17],
            more_strength: 2,
            mammoths: 2,
            least_wave_ms: 1_500,
            least_enemy_ms: 400,
            hunt_wave_ms: 25_000,
            hunt_most: 60,
        },
        opened: 0,
        canyon: vector[],
        hunt: vector[],
    });
}

/// Another server key. Runs that go on right now belong to the old one.
public fun set_referee(_: &AdminCap, hall: &mut Hall, referee_key: vector<u8>) {
    hall.check_version();
    hall.referee = address_of(&referee_key);
    hall.referee_key = referee_key;
}

/// The game has changed. Runs that have begun keep the rules they began with.
public fun set_rules(
    _: &AdminCap,
    hall: &mut Hall,
    points: vector<u64>,
    slam_points: u64,
    wave_points: u64,
    strength: vector<u64>,
    wave_strength: vector<u64>,
    more_strength: u64,
    mammoths: u64,
    least_wave_ms: u64,
    least_enemy_ms: u64,
    hunt_wave_ms: u64,
    hunt_most: u64,
) {
    hall.check_version();
    assert!(points.length() > MAMMOTH && points.length() == strength.length(), EWrongRules);
    assert!(wave_strength.length() > 0 && hunt_wave_ms > 0, EWrongRules);
    hall.rules =
        Rules {
            points,
            slam_points,
            wave_points,
            strength,
            wave_strength,
            more_strength,
            mammoths,
            least_wave_ms,
            least_enemy_ms,
            hunt_wave_ms,
            hunt_most,
        };
}

// === A run (only the referee) ===

/// A run begins. From here on Sui's clock counts.
public fun open(hall: &mut Hall, mode: u8, level: u8, clock: &Clock, ctx: &mut TxContext) {
    hall.check_version();
    assert!(ctx.sender() == hall.referee, ENotTheReferee);
    assert!(mode == CANYON || mode == HUNT, EUnknownMode);
    assert!(level >= 1 && level <= TOP_LEVEL, EUnknownLevel);

    hall.opened = hall.opened + 1;
    let run = Run {
        id: object::new(ctx),
        number: hall.opened,
        mode,
        level,
        referee: hall.referee,
        rules: hall.rules,
        opened_at_ms: clock.timestamp_ms(),
        closed_at_ms: 0,
        waves: vector[],
        score: 0,
        kills: 0,
        mammoths: 0,
        time_ms: 0,
        player: option::none(),
    };
    event::emit(RunOpened {
        run: object::id(&run),
        number: run.number,
        mode,
        level,
        opened_at_ms: run.opened_at_ms,
    });
    transfer::share_object(run);
}

/// Wave number `wave` is over, and Lofi still stands. In the canyon everyone in it has fallen. In the hunt its 25
/// seconds have passed. `time_ms` is the game's clock.
public fun mark(
    run: &mut Run,
    wave: u64,
    fallen: vector<u8>,
    slams: u8,
    time_ms: u64,
    clock: &Clock,
    ctx: &TxContext,
) {
    run.write(wave, fallen, slams, time_ms, true, clock, ctx);
}

/// Lofi has fallen in wave number `wave`. `fallen` = who he had beaten in it by then.
public fun close(
    run: &mut Run,
    wave: u64,
    fallen: vector<u8>,
    slams: u8,
    time_ms: u64,
    clock: &Clock,
    ctx: &TxContext,
) {
    run.write(wave, fallen, slams, time_ms, false, clock, ctx);
    run.closed_at_ms = clock.timestamp_ms();
    event::emit(RunClosed {
        run: object::id(run),
        mode: run.mode,
        wave,
        score: run.score,
        kills: run.kills,
        time_ms,
        closed_at_ms: run.closed_at_ms,
    });
}

/// Checks one wave and writes it down. `cleared` = he is through with it.
fun write(
    run: &mut Run,
    wave: u64,
    fallen: vector<u8>,
    slams: u8,
    time_ms: u64,
    cleared: bool,
    clock: &Clock,
    ctx: &TxContext,
) {
    assert!(ctx.sender() == run.referee, ENotTheReferee);
    assert!(run.closed_at_ms == 0, ERunIsOver);
    assert!(wave == run.waves.length() + 1, EWrongWave);
    assert!(wave <= MAX_WAVES, ETooManyWaves);
    assert!(fallen.length() == run.rules.points.length(), EWrongKinds);

    let now = clock.timestamp_ms();
    assert!(time_ms <= now - run.opened_at_ms + SPARE_MS, EAheadOfTheClock);
    let many = fallen.fold!(0u64, |sum, n| sum + (n as u64));
    assert!(slams as u64 <= many, ETooManySlams);

    let points = if (run.mode == CANYON) {
        run.check_canyon(wave, &fallen, many, time_ms, cleared);
        let mut sum = slams as u64 * run.rules.slam_points;
        fallen.length().do!(|kind| sum = sum + (fallen[kind] as u64) * run.rules.points[kind]);
        if (cleared) sum + run.rules.wave_points * wave else sum
    } else {
        run.check_hunt(wave, many, time_ms, cleared);
        0
    };

    run.score = run.score + points;
    run.kills = run.kills + many;
    run.mammoths = run.mammoths + (fallen[MAMMOTH] as u64);
    run.time_ms = time_ms;
    run.waves.push_back(Wave { told_at_ms: now, time_ms, fallen, slams, points });
    event::emit(WaveTold {
        run: object::id(run),
        wave,
        points,
        score: run.score,
        time_ms,
        told_at_ms: now,
    });
}

/// Can wave n of the canyon bring these, and can they be beaten this fast?
fun check_canyon(run: &Run, wave: u64, fallen: &vector<u8>, many: u64, time_ms: u64, cleared: bool) {
    let rules = &run.rules;
    let mut strength = 0;
    fallen.length().do!(|kind| strength = strength + (fallen[kind] as u64) * rules.strength[kind]);
    assert!(strength <= rules.strength_of(wave), ETooManyFallen);
    assert!(run.mammoths + (fallen[MAMMOTH] as u64) <= wave / 10 * rules.mammoths, ETooManyMammoths);
    assert!(!cleared || many > 0, ENobodyFell);

    let least = if (many == 0) 0 else rules.least_wave_ms + (many - 1) * rules.least_enemy_ms;
    assert!(time_ms >= run.time_ms + least, ETooFast);
}

/// A wave of the hunt lasts as long as every other, so its number and the time have to fit together.
fun check_hunt(run: &Run, wave: u64, many: u64, time_ms: u64, cleared: bool) {
    let long = run.rules.hunt_wave_ms;
    assert!(many <= run.rules.hunt_most, ETooManyFallen);
    assert!(time_ms >= run.time_ms, ETooFast);
    if (cleared) {
        assert!(time_ms >= wave * long, ETooFast);
    } else {
        assert!(time_ms >= (wave - 1) * long, ETooFast);
        assert!(time_ms <= wave * long, EWaveMissing);
    }
}

/// All of wave n together, in wolves.
fun strength_of(rules: &Rules, wave: u64): u64 {
    let written = rules.wave_strength.length();
    if (wave <= written) return rules.wave_strength[wave - 1];
    rules.wave_strength[written - 1] + (wave - written) * rules.more_strength
}

// === The leaderboards ===

/// The player takes a run that is over, and it gets its place if it is their best. They sign for it themselves, and
/// `permit` is the referee's word that it was they who played it. A run can be taken once.
public fun claim(hall: &mut Hall, run: &mut Run, permit: vector<u8>, ctx: &TxContext) {
    let player = ctx.sender();
    let text = permit_text(object::id(run), player);
    assert!(ed25519::ed25519_verify(&permit, &hall.referee_key, &text), EWrongPermit);
    hall.rank(run, player);
}

fun rank(hall: &mut Hall, run: &mut Run, player: address) {
    hall.check_version();
    assert!(run.closed_at_ms > 0, ERunGoesOn);
    assert!(run.player.is_none(), EAlreadyClaimed);
    let mode = run.mode;
    let something = if (mode == CANYON) run.score > 0 else run.time_ms >= SHORTEST_HUNT_MS;
    assert!(something, ENothingToRank);

    run.player.fill(player);
    let place = Place {
        player,
        run: object::id(run),
        number: run.number,
        score: run.score,
        wave: run.waves.length(),
        kills: run.kills,
        time_ms: run.time_ms,
        level: run.level,
        closed_at_ms: run.closed_at_ms,
    };
    let rank = if (mode == CANYON) {
        put!(&mut hall.canyon, place, |p| p.score)
    } else {
        put!(&mut hall.hunt, place, |p| p.time_ms)
    };
    event::emit(RunClaimed { run: object::id(run), mode, player, rank });
}

/// Puts a run on a board if it belongs there. Returns its place, 1 is the top, or 0 if nothing changed. With equal
/// ones, whoever got there first stays ahead.
macro fun put($board: &mut vector<Place>, $place: Place, $worth: |&Place| -> u64): u64 {
    let board = $board;
    let place = $place;
    let worth = $worth(&place);
    let old = board.find_index!(|p| p.player == place.player);
    let index = board.find_index!(|p| $worth(p) < worth).destroy_with_default(board.length());
    if (old.is_some_and!(|i| $worth(&board[*i]) >= worth) || index == PLACES) {
        0
    } else {
        // The player's old one is worth less, so it stands at `index` or below: taking it out moves nothing above.
        old.do!(|i| { board.remove(i); });
        board.insert(place, index);
        if (board.length() > PLACES) { board.pop_back(); };
        index + 1
    }
}

/// Takes a player's run off a board: made-up ones, or for a player who wants to be gone. Everybody can see that it
/// happened. That run can't come back, but another one of theirs can.
public fun remove(hall: &mut Hall, mode: u8, player: address, ctx: &TxContext) {
    hall.check_version();
    assert!(ctx.sender() == hall.referee, ENotTheReferee);
    assert!(mode == CANYON || mode == HUNT, EUnknownMode);
    let board = if (mode == CANYON) &mut hall.canyon else &mut hall.hunt;
    let index = board.find_index!(|p| p.player == player);
    assert!(index.is_some(), ENotOnTheBoard);
    let place = board.remove(index.destroy_some());
    event::emit(PlaceRemoved { mode, player, run: place.run });
}

// === Small things ===

fun check_version(hall: &Hall) {
    assert!(hall.version == VERSION, EWrongVersion);
}

/// The Sui address of an Ed25519 public key: the hash of a zero byte and the key.
fun address_of(key: &vector<u8>): address {
    assert!(key.length() == 32, EWrongKey);
    let mut bytes = vector[0u8];
    bytes.append(*key);
    address::from_bytes(hash::blake2b256(&bytes))
}

fun permit_text(run: ID, player: address): vector<u8> {
    let mut text = PERMIT;
    text.append(run.to_bytes());
    text.append(player.to_bytes());
    text
}

// === Reading ===

/// The best runs in the canyon, best first.
public fun canyon(hall: &Hall): &vector<Place> { &hall.canyon }

/// The longest hunts, longest first.
public fun hunt(hall: &Hall): &vector<Place> { &hall.hunt }

public fun referee(hall: &Hall): address { hall.referee }

public fun opened(hall: &Hall): u64 { hall.opened }

public fun player(place: &Place): address { place.player }

public fun run(place: &Place): ID { place.run }

public fun score(place: &Place): u64 { place.score }

public fun wave(place: &Place): u64 { place.wave }

public fun time_ms(place: &Place): u64 { place.time_ms }

public fun level(place: &Place): u8 { place.level }

/// Points, kills and time of a run so far, and how many waves it has been told.
public fun numbers(run: &Run): (u64, u64, u64, u64) { (run.score, run.kills, run.time_ms, run.waves.length()) }

public fun is_over(run: &Run): bool { run.closed_at_ms > 0 }

public fun claimed_by(run: &Run): Option<address> { run.player }

// === For tests ===

#[test_only]
public fun claim_for_testing(hall: &mut Hall, run: &mut Run, ctx: &TxContext) { hall.rank(run, ctx.sender()) }

#[test_only]
public fun set_version_for_testing(hall: &mut Hall, version: u64) { hall.version = version }

#[test_only]
public fun rank_of(event: &RunClaimed): u64 { event.rank }

#[test_only]
public fun wave_points_for_testing(run: &Run, wave: u64): u64 { run.waves[wave - 1].points }
