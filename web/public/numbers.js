// The player numbers, for the game's makers. The password stays in this tab only and goes nowhere but our own /api/stats.
const $ = (id) => document.getElementById(id);
const WORDS = {
	wrong_password: 'That password is not right.',
	slow_down: 'Too many tries. Wait a minute.',
	month_full: 'This month\'s $2 for the counter store is used up. Counting and new scores start again next month.',
	not_set_up: 'Not set up yet: LOFI_STATS_PASSWORD or the counter store is missing in Vercel.',
};
let password = '';

async function show() {
	$('note').textContent = 'Loading';
	try {
		const response = await fetch('/api/stats', { headers: { Authorization: `Bearer ${password}` } });
		const answer = await response.json();
		if (!response.ok) {
			$('note').textContent = WORDS[answer.error] ?? 'The numbers did not come through. Try again.';
			return;
		}
		$('note').textContent = '';
		for (const name of ['players', 'runs', 'now']) $(name).textContent = answer[name].toLocaleString('en');
		$('used').textContent = `${answer.usedPercent}%`;
		$('days').replaceChildren(
			...answer.days.map((day) => {
				const row = document.createElement('tr');
				for (const text of [day.day, day.players, day.runs]) row.insertCell().textContent = text;
				return row;
			}),
		);
		$('door').hidden = true;
		$('numbers').hidden = false;
	} catch {
		$('note').textContent = 'No connection. Try again.';
	}
}

$('door').addEventListener('submit', (event) => {
	event.preventDefault();
	password = $('password').value;
	show();
});
// Without a name the runs stay: the player keeps playing under their address and can't set a name again. Without a run the name stays, and they can put another run there. The runs are on Sui, and
// so everybody can see there that one was taken off.
const DONE = { name: 'Done. The leaderboards show their address now.', canyon: 'Done. The run is off the canyon\'s leaderboard.', hunt: 'Done. The hunt is off its leaderboard.' };
$('removal').addEventListener('submit', async (event) => {
	event.preventDefault();
	const what = event.submitter.value;
	$('removed').textContent = 'Working';
	try {
		const response = await fetch(what === 'name' ? '/api/profile' : '/api/run', {
			method: 'DELETE',
			headers: { Authorization: `Bearer ${password}`, 'Content-Type': 'application/json' },
			body: JSON.stringify({ address: $('who').value.trim(), ...(what !== 'name' && { mode: what }) }),
		});
		$('removed').textContent = response.ok ? DONE[what] : 'That did not work. Try again in a minute.';
		if (response.ok) $('who').value = '';
	} catch {
		$('removed').textContent = 'No connection. Try again.';
	}
});
setInterval(() => $('numbers').hidden || show(), 60_000);
