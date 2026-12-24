// Tells /api/play that someone is playing (lib/players.js says what is kept: a random number, nothing else).
// The game never waits for this and never notices when it fails.
(() => {
	const KEY = 'lofi_player';
	const local = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname);
	if (local && location.port !== '3000') return; // our own test runs don't count; port 3000 is where this is tested

	const fresh = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join('');
	let id;
	try {
		id = localStorage.getItem(KEY);
		if (!/^[0-9a-f]{32}$/.test(id ?? '')) localStorage.setItem(KEY, (id = fresh()));
	} catch {
		id = fresh(); // storage is off (private window): counts as a new player
	}

	const tell = (what) => {
		fetch('/api/play', {
			method: 'POST',
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify({ id, what }),
			keepalive: true,
		}).catch(() => {});
	};

	// A player is someone who presses something, not a page that was only opened.
	let opened = false;
	const open = () => {
		if (opened) return;
		opened = true;
		for (const name of ['pointerdown', 'keydown', 'touchstart']) removeEventListener(name, open, true);
		tell('open');
	};
	for (const name of ['pointerdown', 'keydown', 'touchstart']) addEventListener(name, open, true);

	// The game calls this when a survival run starts (scripts/net/play_count.gd).
	window.LofiPlay = Object.freeze({
		run() {
			opened = true;
			tell('run');
		},
	});
})();
