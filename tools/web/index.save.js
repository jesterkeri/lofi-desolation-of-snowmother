// The player's saved game, kept safe.
//
// The game writes its own files, which the engine puts into the browser's database a moment later. Beside them there are two more copies:
//   1. here in the browser, in localStorage. It is written at once, so it is right even when the page is closed in that very moment.
//   2. on our server (web/lib/saves.js), where the site has one: <meta name="lofi-server">. Safari throws away everything a page has stored after seven days without a visit, but
//      not the cookie which says whose game that is. And whoever signs in finds the game on any device.
// The game comes to its files in the main menu only (scripts/net/save_link.gd): meet() when the menu opens, then look() until something is chosen there.
//
// Which one counts? Every game that is sent gets a tag, and we note the tags this game has grown out of. Is the one on the server among them, then this one goes on from it and
// may take its place. If not, somebody has played elsewhere: that one is taken when nothing has happened here since the two were the same, and otherwise the player is asked.
// Whichever is given up is put aside, here and on the server.
'use strict';
window.LofiSave = (() => {
	const KEY = 'lofi-game';
	const ASIDE = 'lofi-game-before'; // the furthest game that was given up on this device
	const API = '/api/save';
	const SERVER = !!document.querySelector('meta[name="lofi-server"]');
	const EVERY = 300_000; // ms between two games sent while he plays (when he leaves, the last one goes out at once)
	const LOOK = 5_000;
	const PATIENCE = 20_000; // ms for one answer
	const AGAIN = 60_000; // back on this page after so long: has he played elsewhere meanwhile?
	const MOST = 20; // tags kept of each kind

	// --- a game: { game: "<the story's save>" or "", more: { "<file>": "<text>" } } ------------------------------------
	const parse = (text) => {
		try {
			const it = JSON.parse(text);
			return it && typeof it === 'object' ? it : null;
		} catch {
			return null;
		}
	};
	const isGame = (all) => !!all && typeof all.game === 'string' && !!all.more && typeof all.more === 'object' && (!all.game || !!parse(all.game));
	const story = (all) => (all.game && parse(all.game)) || {};
	const level = (all) => Number(story(all).level) || 0;
	const when = (all) => Number(story(all).at) || 0;
	const sorted = (it) => Object.entries(it).sort(([a], [b]) => (a < b ? -1 : 1));
	/** What it says: without the moment it was written, and without the settings (.cfg). Those go along, but they belong to a device and are no reason to send anything. */
	const core = (all) => JSON.stringify([sorted({ ...story(all), at: 0 }), sorted(all.more).filter(([name]) => name.endsWith('.json'))]);
	const same = (a, b) => core(a) === core(b);
	const some = (all) => !!all.game || Object.keys(all.more).some((name) => name.endsWith('.json'));

	/** The smaller things of two devices in one: the better hunt, all that either of them has learned, and the settings of this one where it has some. */
	function merge(mine, theirs) {
		const more = { ...theirs, ...mine };
		const both = (name) => [parse(mine[name]), parse(theirs[name])];
		const [a, b] = both('hunt.json');
		if (a && b && (Number(b.time_ms) || 0) > (Number(a.time_ms) || 0)) more['hunt.json'] = theirs['hunt.json'];
		for (const name of ['first_steps.json', 'tips.json']) {
			const [x, y] = both(name);
			if (Array.isArray(x) && Array.isArray(y)) more[name] = JSON.stringify([...new Set([...x, ...y])].sort()); // (sorted, or two devices would send each other the same things for ever)
		}
		return more;
	}

	// --- the copy in the browser, and what we know about it -------------------------------------------------------------
	const NEW = () => ({
		all: { game: '', more: {} },
		mark: '', // whose place on the server it has: a profile's address, some letters for a guest, '' nobody's yet
		dirty: false, // something has happened that the server doesn't have
		other: false, // this browser belongs to another owner than when this game was sent the last time
		past: [], // the tags of those it has grown out of, as the server has confirmed them
		sent: [], // ... and of those that went out after that, with no answer yet. They may have arrived all the same
		given: [], // the tags of the game that was given up for this one. It may take their place as well, as long as the owner stays the same
	});
	const known = (it) => [...it.past, ...it.sent, ...it.given];
	/** The server has this one: what went out before it can't take its place any more. */
	const confirm = (it, tag) => ({ past: [...it.past.filter((t) => t !== tag), tag], sent: it.sent.slice(it.sent.indexOf(tag) + 1) });
	let inHand = null; // where the browser lets a page store nothing
	let stuck = false; // the last one didn't go into the browser's storage: then the one in hand counts, or an older one would be taken for it
	/** Read anew every time: the game may be open in two tabs. */
	function read() {
		if (stuck) return inHand;
		let kept = null;
		try {
			kept = parse(localStorage.getItem(KEY));
		} catch {
			// no storage here
		}
		return kept && isGame(kept.all) ? { ...NEW(), ...kept } : inHand;
	}
	function write(it) {
		inHand = { ...it, past: it.past.slice(-MOST), sent: it.sent.slice(-MOST), given: it.given.slice(-MOST) };
		try {
			localStorage.setItem(KEY, JSON.stringify(inHand));
			stuck = false;
		} catch {
			stuck = true; // (then the one in hand has to do)
		}
	}
	function putAside(all) {
		try {
			const old = parse(localStorage.getItem(ASIDE));
			if (all.game && !(old && isGame(old.all) && level(old.all) > level(all))) localStorage.setItem(ASIDE, JSON.stringify({ all, at: Date.now() }));
		} catch {
			// (the same)
		}
	}

	// --- one tab at a time ----------------------------------------------------------------------------------------------
	// The game may be open in two tabs, and the one from yesterday has yesterday's game in it. It would save that over the newer one, in every copy (found by a review, 31 Dec 2026).
	// So only the tab in which he began to play last may keep the game. The other one says so and offers to go on there: with the newest game, because the page is loaded anew.
	const TAB = 'lofi-game-tab';
	const me = Array.from(crypto.getRandomValues(new Uint8Array(8)), (b) => b.toString(16).padStart(2, '0')).join('');
	let playing = false; // he plays his own game here, or did
	let alone = false; // nothing can be stored: then no tab knows of another
	function mine() {
		if (alone) return true;
		try {
			return localStorage.getItem(TAB) === me;
		} catch {
			return true;
		}
	}
	function elsewhere() {
		if (!playing || mine() || document.getElementById('elsewhere')) return;
		const make = (tag, what) => Object.assign(document.createElement(tag), what);
		const button = make('button', { type: 'button', textContent: 'Go on here' });
		const text = make('div', {});
		text.append(make('h2', { textContent: 'Your game is open in another tab' }), make('p', { textContent: 'You can play in one tab at a time.' }), button);
		const sheet = make('div', { id: 'elsewhere' });
		sheet.append(text);
		document.body.append(sheet);
		const here = () => location.reload();
		button.addEventListener('click', here);
		button.focus();
		// (a controller presses no buttons of a page)
		let was = true;
		setInterval(() => {
			const down = document.hasFocus() && [...(navigator.getGamepads?.() || [])].some((p) => p?.buttons.some((b) => b.pressed));
			if (down && !was) here();
			was = down;
		}, 80);
	}
	addEventListener('storage', (event) => event.key === TAB && elsewhere());

	// --- the one on the server ------------------------------------------------------------------------------------------
	let there = null; // its last answer: { who, mark, tag, at, all }
	let met = false; // the game has shown its files
	let state = ''; // what the main menu has to do: '' | 'take' | 'ask'
	let off = !SERVER; // nothing more is sent in this visit
	let onWay = ''; // the game that is being sent just now
	let sentAt = 0;
	let askedAt = 0;
	let wait = 0; // no questions before this moment
	let trouble = 0; // how many failed, one after another
	let ahead = 0; // how far the server's clock is ahead of ours
	let guest = ''; // the place we were given in this visit
	let tail = Promise.resolve();
	/** One question after the other: a sign-in and a game on its way must not overtake each other. */
	const line = (work) => (tail = tail.then(work, work));

	async function ask(method, body, leaving = false) {
		const stop = new AbortController();
		const clock = setTimeout(() => stop.abort(), PATIENCE);
		try {
			const response = await fetch(API, { method, keepalive: leaving, signal: stop.signal, ...(body && { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }) });
			const answer = await response.json().catch(() => null);
			if (!response.ok || !answer) throw Object.assign(new Error(`saved game: ${answer?.error ?? response.status}`), { code: answer?.error ?? 'failed' });
			if (answer.now) ahead = answer.now - Date.now();
			trouble = 0;
			return answer;
		} finally {
			clearTimeout(clock);
		}
	}
	function failed(error) {
		trouble += 1;
		if (['month_full', 'save_limit', 'not_set_up', 'too_big', 'bad_game', 'wrong_origin'].includes(error.code)) off = true;
		wait = Date.now() + Math.min(LOOK * 2 ** trouble, 900_000);
		console.info(error.message);
	}

	/** The server has said what it has. What does that mean for the game here? */
	function settle() {
		state = '';
		if (!there || !met) return;
		const it = read() ?? NEW();
		if (it.mark !== there.mark) Object.assign(it, { mark: there.mark, other: true, given: [] });
		if (!there.tag) {
			it.dirty = some(it.all);
			it.other = false;
		} else if (known(it).includes(there.tag)) {
			if (!it.given.includes(there.tag)) Object.assign(it, confirm(it, there.tag));
			it.dirty = !same(it.all, there.all);
			it.other = false;
		} else if (same(it.all, there.all)) {
			Object.assign(it, confirm(it, there.tag), { dirty: false, other: false, given: [] });
		} else if (it.all.game && !there.all.game) {
			// (only a hunt, hints and settings: this game takes them along)
			Object.assign(it, confirm(it, there.tag), { all: { game: it.all.game, more: merge(it.all.more, there.all.more) }, dirty: true, other: false });
		} else state = !it.all.game || (!it.other && !it.dirty && level(there.all) >= level(it.all)) ? 'take' : 'ask';
		write(it);
	}

	async function get() {
		askedAt = Date.now();
		try {
			there = await ask('GET');
			settle();
		} catch (error) {
			failed(error);
		}
	}

	/** Sends the game if something has happened since the last time. */
	async function send(leaving) {
		const it = read();
		if (off || state || !it?.dirty || !some(it.all) || core(it.all) === onWay) return;
		const { all } = it;
		const tag = Array.from(crypto.getRandomValues(new Uint8Array(8)), (b) => b.toString(16).padStart(2, '0')).join('');
		write({ ...it, sent: [...it.sent, tag] }); // before it goes out: should the answer never come, it is known all the same
		sentAt = Date.now();
		onWay = core(all);
		try {
			const answer = await ask('PUT', { all, tag, over: known(it), before: it.given.length > 0 }, leaving);
			if (!answer.kept) {
				there = answer;
				settle();
				return;
			}
			if (answer.who === 'guest' && guest && guest !== answer.mark) off = true; // this browser doesn't keep our cookie: every game would get a new place
			guest = answer.who === 'guest' ? answer.mark : '';
			there = { ...answer, all };
			const now = read() ?? it; // he has played on meanwhile, or even begun anew
			Object.assign(now, { mark: answer.mark, other: false, dirty: !same(now.all, all) });
			// (answer.tag is another one than ours if the server had the very same game already)
			if (now.sent.includes(tag)) write({ ...now, ...confirm({ ...now, sent: confirm(now, tag).sent }, answer.tag), given: [] });
			else write({ ...now, given: [...now.given, answer.tag] }); // begun anew: the one that has just arrived is given up as well
		} catch (error) {
			failed(error);
		} finally {
			onWay = '';
		}
	}

	if (SERVER) {
		line(get);
		setInterval(() => {
			if (off || Date.now() < wait) return;
			if (!there) line(get);
			else if (Date.now() - sentAt > EVERY && read()?.dirty) line(() => send(false));
		}, LOOK);
	}

	// --- he leaves: another tab, a locked phone, the end ------------------------------------------------------------------
	let lastWord = null;
	function leaving() {
		try {
			lastWord?.();
		} catch (error) {
			console.warn('saved game:', error);
		}
		send(true); // (not in the line: there may be no later)
	}
	document.addEventListener('visibilitychange', () => {
		if (!document.hidden) elsewhere();
		if (document.hidden) leaving();
		else if (!off && Date.now() - Math.max(askedAt, sentAt) > AGAIN) line(get);
	});
	addEventListener('pagehide', leaving);
	addEventListener('online', () => (wait = 0));

	/** Is what was just written safe? In the browser's storage, or else it goes to the server at once. */
	function safe() {
		if (!stuck) return 'yes';
		if (off) return '';
		line(() => send(false));
		return 'yes';
	}

	// --- what the game asks, always with text -------------------------------------------------------------------------------
	return Object.freeze({
		/** The main menu opens, and these are the game's files. The answer is what it should write over them first, or ''. */
		meet(text) {
			const own = parse(text);
			if (!isGame(own)) return '';
			met = true;
			const it = read() ?? NEW();
			// The files are gone, or older than the copy: the page was closed before the browser had put them away.
			const lost = it.all.game && (!own.game || when(it.all) > when(own));
			const all = { game: lost ? it.all.game : own.game, more: merge(own.more, it.all.more) };
			write({ ...it, all, dirty: it.dirty || !same(all, it.all) });
			settle();
			return same(all, own) ? '' : JSON.stringify(all);
		},

		/** From here on he plays his own game in this tab. Another one in which he did can't keep it any more. */
		play() {
			playing = true;
			try {
				localStorage.setItem(TAB, me);
				alone = localStorage.getItem(TAB) !== me;
			} catch {
				alone = true;
			}
		},
		/** 'yes' as long as this tab may write the game. */
		mine: () => (!playing || mine() ? 'yes' : ''),

		/** The game has written its files. anew = it is a new game, and the old one is given up. The answer: 'yes' when it is safe, here or because it goes to the server now. */
		keep(text, anew) {
			const own = parse(text);
			if (!isGame(own)) return '';
			const it = read() ?? NEW();
			if (!mine()) {
				// The game itself belongs to another tab. The smaller things of this one go along: a hunt from the main menu, settings.
				const all = { game: it.all.game || own.game, more: merge(own.more, it.all.more) };
				write({ ...it, all, dirty: it.dirty || !same(all, it.all) });
				elsewhere();
				return playing ? '' : safe();
			}
			if (anew) {
				putAside(it.all);
				Object.assign(it, { given: known(it), past: [], sent: [] });
			}
			write({ ...it, all: own, dirty: it.dirty || !!anew || !same(own, it.all) });
			return safe();
		},

		/** For the main menu: '' nothing to do, 'take' a newer one has come from elsewhere, 'ask' there are two. */
		look: () => state,

		/** Those two, for the player to choose from. */
		offer() {
			if (!state) return '{}';
			const now = Date.now();
			const { all } = read();
			return JSON.stringify({ here: { all, ago: now - when(all) }, there: { all: there.all, ago: now + ahead - there.at }, profile: there.who === 'profile' });
		},

		/** 'there': the one from elsewhere counts from now on, and the answer is what the game writes into its files. 'here': this one stays. */
		choose(which) {
			if (!state) return '';
			const it = read();
			const asked = state === 'ask';
			state = '';
			if (which === 'there') {
				if (asked) putAside(it.all);
				// (stamped as the newest of the two: were the page closed before the browser has put the files away, the copy here is the one that counts)
				const at = Math.max(when(it.all), when(there.all)) + 1;
				const all = { game: there.all.game ? JSON.stringify({ ...story(there.all), at }) : it.all.game, more: merge(it.all.more, there.all.more) };
				write({ ...it, all, dirty: !same(all, there.all), other: false, past: [there.tag], sent: [], given: [] });
				return JSON.stringify(all);
			}
			putAside(there.all);
			write({ ...it, dirty: true, other: false, given: [...it.given, there.tag] });
			line(() => send(false));
			return '';
		},

		/** Called just before the page goes away: the game may save once more. */
		onLeave: (callback) => void (lastWord = callback),

		/** Does this site keep games at all? */
		server: () => (SERVER ? 'yes' : ''),
		/** Whose is this one: a profile's address, some letters for a guest, '' nobody's yet. */
		whose: () => (there ?? read())?.mark ?? '',

		/** For the bridge (web/sui_bridge.js): the clock that a signature is checked against, signing in and out. */
		time: () => Date.now() + ahead,
		signIn: (signed) =>
			line(async () => {
				if (!SERVER) return;
				if (/^0x/.test(there?.mark ?? '')) await send(false); // the last of whoever was signed in here before
				there = await ask('POST', signed);
				off = false;
				guest = '';
				settle();
				await send(false);
			}),
		signOut: () =>
			line(async () => {
				if (!SERVER) return;
				await send(false);
				await ask('DELETE');
				there = { who: '', mark: '', tag: '', at: 0 };
				state = '';
				const it = read();
				if (it) write({ ...it, mark: '', dirty: false, other: false, given: [] });
			}),
	});
})();
