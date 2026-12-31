// Shows the leaderboards and the runs behind them, straight from Sui's public index, and works every run out again (check_run.js). Our server is only asked for the players' names.
import { checkRun, tidyPlace, tidyRun } from './check_run.js';
import { IDS } from './ids.js';

const INDEX = IDS.index ?? `https://graphql.${IDS.network}.sui.io/graphql`;
const SCAN = `https://suiscan.xyz/${IDS.network}`;
const FOES = [['wolf', 'wolves'], ['club yeti', 'club yetis'], ['dagger yeti', 'dagger yetis'], ['shield yeti', 'shield yetis'], ['coward with a club', 'cowards with clubs'], ['coward with a spear', 'cowards with spears'], ['mammoth', 'mammoths']];
const FACES = 15; // faces.webp, four in a row
const ABOUT = { canyon: 'Whoever has the most points. One best run for each player.', hunt: 'Whoever holds out the longest. One best hunt for each player.', latest: 'Everybody\'s, whether or not they were put on a leaderboard.' };
const EMPTY = { canyon: 'Nobody is on it yet. The first run that a player signs for takes the top.', hunt: 'Nobody is on it yet. The first hunt that a player signs for takes the top.', latest: 'No run has been played yet.' };

const $ = (id) => document.getElementById(id);
const make = (tag, props = {}, ...children) => {
	const { data, ...rest } = props;
	const it = Object.assign(document.createElement(tag), rest);
	Object.assign(it.dataset, data);
	it.append(...children);
	return it;
};
const commas = (n) => n.toLocaleString('en');
const clock = (ms) => `${Math.floor(ms / 60_000)}:${String(Math.floor(ms / 1000) % 60).padStart(2, '0')}`;
const time = (ms) => new Date(ms).toLocaleTimeString('en-GB');
const day = (ms) => new Date(ms).toLocaleDateString('en-GB', { day: 'numeric', month: 'long' });
const short = (address) => `${address.slice(0, 6)}\u2026${address.slice(-4)}`;
const some = (n, [one, many]) => `${commas(n)} ${n === 1 ? one : many}`;

// --- What Sui knows ------------------------------------------------------------------------------------------------

async function ask(query, variables) {
	const response = await fetch(INDEX, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ query, variables }), signal: AbortSignal.timeout?.(20_000) });
	const { data } = await response.json();
	if (!data) throw new Error('Sui\'s index did not answer');
	return data;
}

const RUN = 'address asMoveObject { contents { json } }';

async function readHall() {
	const { object } = await ask(`query($hall: SuiAddress!) { object(address: $hall) { ${RUN} } }`, { hall: IDS.hall });
	const { referee, canyon, hunt } = object.asMoveObject.contents.json;
	return { referee, canyon: canyon.map(tidyPlace), hunt: hunt.map(tidyPlace) };
}

/** The last twenty that began, the newest first. */
async function readLatest() {
	const { events } = await ask('query($type: String!, $last: Int!) { events(last: $last, filter: { type: $type }) { nodes { contents { json } } } }', { type: `${IDS.package}::runs::RunOpened`, last: 20 });
	const keys = events.nodes.map(({ contents }) => ({ address: contents.json.run })).reverse();
	if (!keys.length) return [];
	const { multiGetObjects } = await ask(`query($keys: [ObjectKey!]!) { multiGetObjects(keys: $keys) { ${RUN} } }`, { keys });
	return multiGetObjects.filter(Boolean).map((o) => tidyRun({ ...o.asMoveObject.contents.json, id: o.address }));
}

/** A run, and every transaction that has touched it: { run, sent: [{ digest, sender, at }] }, or null when there is no such run. */
async function readRun(id) {
	const sent = [];
	let run;
	for (let after = null; ; ) {
		const { object, transactions } = await ask(
			`query($run: SuiAddress!, $after: String) { object(address: $run) { ${RUN} } transactions(first: 50, after: $after, filter: { affectedObject: $run }) { pageInfo { hasNextPage endCursor } nodes { digest sender { address } effects { timestamp } } } }`,
			{ run: id, after },
		);
		const json = object?.asMoveObject?.contents.json;
		if (!json?.opened_at_ms) return null;
		run = tidyRun({ ...json, id });
		sent.push(...transactions.nodes.map((t) => ({ digest: t.digest, sender: t.sender?.address, at: Date.parse(t.effects.timestamp) })));
		if (!transactions.pageInfo.hasNextPage) return { run, sent };
		after = transactions.pageInfo.endCursor;
	}
}

// --- Names, from our own server. Without them the addresses stand there ---------------------------------------------

const profiles = {};
async function namesOf(addresses) {
	const missing = [...new Set(addresses)].filter((a) => a && !(a in profiles));
	for (let i = 0; i < missing.length; i += 20) {
		try {
			const response = await fetch(`/api/profile?of=${missing.slice(i, i + 20).join(',')}`);
			if (response.ok) Object.assign(profiles, (await response.json()).profiles);
		} catch {
			return;
		}
	}
}
const nameOf = (address) => profiles[address]?.name || short(address);
const faceOf = (address) => {
	const face = profiles[address]?.face ?? parseInt(address.slice(-4), 16) % FACES;
	return `${(face % 4) * (100 / 3)}% ${Math.floor(face / 4) * (100 / 3)}%`;
};

// --- The lists -----------------------------------------------------------------------------------------------------

let hall;
let open = 'canyon';
let shown = ''; // the run on the right
let free = true; // nobody has asked for a list, so the page takes the one that fits

async function showList(which) {
	open = which;
	for (const tab of document.querySelectorAll('[role=tab]')) {
		tab.setAttribute('aria-selected', String(tab.dataset.list === which));
		tab.tabIndex = tab.dataset.list === which ? 0 : -1;
	}
	$('list').setAttribute('aria-labelledby', `tab-${which}`);
	$('about').textContent = ABOUT[which];
	$('list').replaceChildren();
	$('list-note').textContent = 'Asking Sui';
	try {
		hall ??= readHall();
		const [{ [which]: places }, runs] = await Promise.all([hall, which === 'latest' ? readLatest() : null]);
		const rows = places ?? runs;
		if (open !== which) return;
		if (free && places && !rows.length) return showList('latest'); // nobody is on that leaderboard yet, but there are runs to look at
		await Promise.race([namesOf(rows.map((r) => r.player)), new Promise((ok) => setTimeout(ok, 2500))]);
		if (open !== which) return;
		$('list-note').textContent = rows.length ? '' : EMPTY[which];
		$('list').replaceChildren(...rows.map((row, i) => (places ? place(row, i, which) : latest(row))));
		mark();
		if (!shown && rows.length) go(places ? rows[0].run : rows[0].id, false);
	} catch {
		hall = undefined;
		if (open === which) $('list-note').replaceChildren('Sui doesn\'t answer right now.', make('button', { type: 'button', textContent: 'Ask again', onclick: () => showList(which) }));
	}
}

const row = (id, first, face, name, value) =>
	make('li', {}, make('button', { type: 'button', onclick: () => go(id), data: { run: id } }, make('span', { className: 'rank', textContent: first }), face, make('span', { className: 'name', textContent: name }), make('span', { className: 'value', textContent: value })));
const face = (address) => {
	const it = make('span', { className: 'face' });
	if (address) it.style.backgroundPosition = faceOf(address);
	else it.style.visibility = 'hidden';
	return it;
};
const place = (p, i, which) => row(p.run, String(i + 1), face(p.player), nameOf(p.player), which === 'hunt' ? clock(p.ms) : commas(p.score));
const latest = (r) => row(r.id, '', face(r.player), `${r.mode === 'hunt' ? 'Hunt' : 'Canyon'}, run ${commas(r.number)}`, r.closedAt ? (r.mode === 'hunt' ? clock(r.ms) : commas(r.score)) : 'open');

function mark() {
	for (const button of $('list').querySelectorAll('button')) button.setAttribute('aria-current', String(button.dataset.run === shown));
}

// --- One run ---------------------------------------------------------------------------------------------------------

const TICK = 'M4 12.5l5 5L20 6.5';
const CROSS = 'M6 6l12 12M18 6L6 18';
function sign(path) {
	const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
	svg.setAttribute('viewBox', '0 0 24 24');
	svg.setAttribute('aria-hidden', 'true');
	svg.append(Object.assign(document.createElementNS('http://www.w3.org/2000/svg', 'path')));
	svg.firstChild.setAttribute('d', path);
	return svg;
}
const sentence = (it, i, { ok, words }) => {
	const li = make('li', { className: ok ? 'holds' : 'fails' }, sign(ok ? TICK : CROSS), ...words);
	li.style.setProperty('--i', i);
	return li;
};
const transaction = (digest, text) => (digest ? make('a', { href: `${SCAN}/tx/${digest}`, target: '_blank', rel: 'noopener', textContent: text }) : text);

/** What the checks say, in words. `told` = the transactions that told of its waves, `claimed` = the one the player signed. */
function inWords(run, { cleared, over }, sent, told, claimed) {
	const last = run.waves.at(-1);
	return {
		opened: [[transaction(sent[0]?.digest, `Sui opened this run on ${day(run.openedAt)} at ${time(run.openedAt)}`), ', the moment it began.'], ['This run was not opened by the game\'s own referee.']],
		told: [
			[last ? `It heard of ${some(run.waves.length, ['wave', 'waves'])} one after the other while they were played, in ${some(told.length, ['message', 'messages'])} over ${clock(last.toldAt - run.openedAt)}.` : 'It has not heard of a wave yet.'],
			['Its waves don\'t follow one after the other, or somebody else has written into it.'],
		],
		clock: [['The game\'s clock never ran more than two seconds ahead of Sui\'s.'], ['The game\'s clock ran more than two seconds ahead of Sui\'s.']],
		waves: [['No wave has more enemies than the game sends, and none was over faster than anyone can be.'], ['A wave has more enemies than the game sends, or was over faster than anyone can be.']],
		points: [[`${some(run.kills, ['enemy', 'enemies'])} and ${some(cleared, ['cleared wave', 'cleared waves'])} add up to ${some(run.score, ['point', 'points'])}${over ? '' : ' so far'}.`], ['The points don\'t add up.']],
		player: [[transaction(claimed?.digest, `${nameOf(run.player)} signed for it`), profiles[run.player]?.name ? ` with the address ${short(run.player)}.` : '.'], ['Its player has not signed for it.']],
	};
}

function showRun({ run, sent }, referee, anew = true) {
	const result = checkRun(run, { referee, senders: sent.length ? sent.map((t) => t.sender) : undefined });
	const canyon = run.mode === 'canyon';
	const claimed = run.player ? sent.findLast((t) => t.sender === run.player) : null;
	const told = sent.slice(1).filter((t) => t !== claimed);
	// (several waves that came late may have gone out together: then Sui has heard of them in the same moment)
	const moments = [...new Set(run.waves.map((w) => w.toldAt))];

	$('who').textContent = run.player ? `${nameOf(run.player)} ${canyon ? 'in the canyon' : 'on the run'}` : `Run ${commas(run.number)}, ${canyon ? 'in the canyon' : 'a hunt'}`;
	$('worth').textContent = `${canyon ? some(run.score, ['point', 'points']) : clock(run.ms)}${result.over ? '.' : ' so far.'}`;
	$('how').textContent = result.over ? `Lofi fell in wave ${run.waves.length}${canyon ? ` after ${clock(run.ms)}` : ''}, at level ${run.level}.` : `Lofi is at level ${run.level}. The run goes on, or its player has left.`;

	const words = inWords(run, result, sent, told, claimed);
	$('checks').replaceChildren(...result.checks.map(({ name, ok }, i) => sentence(name, i, { ok, words: words[name][ok ? 0 : 1] })));

	const from = result.checks.length;
	const room = innerWidth > 640 ? 340 : innerWidth - 60;
	$('trail').replaceChildren(
		...run.waves.map((wave, i) => {
			const many = wave.fallen.map((n, kind) => n && some(n, FOES[kind])).filter(Boolean).join(', ');
			const figures = wave.fallen.flatMap((n, kind) => Array.from({ length: n }, () => {
				const it = make('i', { className: `foe k${kind}` });
				it.style.backgroundPositionX = `${(kind * 100) / (FOES.length - 1)}%`;
				return it;
			}));
			// A crowd stands closer together, so that it stays in one line, or two.
			const step = Math.round(Math.min(Math.max((room - 88) / Math.max(figures.length - 1, 1), 25), 54));
			const row = make('li', {},
				make('span', { textContent: `Wave ${i + 1}` }),
				make('span', { className: 'foes', title: many }, ...figures, make('span', { className: many ? 'hidden' : 'nobody', textContent: many || 'Nobody' })),
				make('span', { className: 'n points', textContent: `+${commas(wave.points)}`, data: { what: '' } }),
				make('span', { className: 'n', textContent: clock(wave.ms), data: { what: 'Game' } }),
				make('span', { className: 'n', data: { what: 'Sui' } }, transaction(told[moments.indexOf(wave.toldAt)]?.digest, time(wave.toldAt))),
			);
			row.style.setProperty('--i', from + i);
			row.style.setProperty('--step', `${step}px`);
			return row;
		}),
		...(result.over ? [make('li', { className: 'end', textContent: 'And there he fell.' })] : []),
	);
	$('found').className = canyon ? '' : 'no-points';
	void $('found').offsetWidth; // (so that it goes by anew for the next run)
	$('found').classList.toggle('plays', anew);
	$('on-suiscan').href = `${SCAN}/object/${run.id}`;
	$('copy').textContent = 'Copy the link to this proof';
}

/** Another run on the right. pressed = somebody has asked for it, so on a phone the page goes there. */
async function go(id, pressed = true, tries = 4) {
	clearTimeout(later);
	shown = id;
	mark();
	if (pressed) history.replaceState(null, '', `#${id}`);
	$('found').hidden = true;
	$('run-note').textContent = 'Getting this run from Sui';
	try {
		hall ??= readHall();
		const [found, { referee }] = await Promise.all([readRun(id), hall]);
		if (shown !== id) return;
		if (!found) {
			if (tries > 0) later = setTimeout(() => shown === id && go(id, false, tries - 1), 1500); // (it may only just have begun)
			else $('run-note').textContent = 'There is no such run on Sui.';
			return;
		}
		await Promise.race([namesOf([found.run.player]), new Promise((ok) => setTimeout(ok, 2500))]);
		if (shown !== id) return;
		$('run-note').textContent = '';
		$('found').hidden = false;
		showRun(found, referee);
		if (free && !['latest', found.run.mode].includes(open)) showList(found.run.mode); // a link to a hunt: the hunts beside it
		follow(id, found.run, referee);
		if (pressed && matchMedia('(max-width: 62rem)').matches) $('run').scrollIntoView({ block: 'start' });
	} catch (error) {
		console.error(error);
		hall = undefined;
		if (shown === id) $('run-note').replaceChildren('Sui doesn\'t answer right now.', make('button', { type: 'button', textContent: 'Ask again', onclick: () => go(id, false) }));
	}
}

/** This run still goes on, or Sui's index is a moment behind: look again every few seconds, and show every new wave. Not for ever: its player may have left. */
let later = 0;
function follow(id, run, referee, looks = 60) {
	if (run.closedAt || looks === 0) return;
	later = setTimeout(async () => {
		const now = document.hidden ? null : await readRun(id).catch(() => null);
		if (shown !== id) return;
		const more = now && (now.run.waves.length > run.waves.length || now.run.closedAt);
		if (more) {
			showRun(now, referee, false);
			if (now.run.closedAt) showList(open);
		}
		follow(id, more ? now.run : run, referee, more ? 60 : looks - 1);
	}, 3000);
}

// --- Go ----------------------------------------------------------------------------------------------------------------

const tabs = [...document.querySelectorAll('[role=tab]')];
for (const [i, tab] of tabs.entries()) {
	tab.addEventListener('click', () => {
		free = false;
		shown = '';
		history.replaceState(null, '', `#${tab.dataset.list}`);
		showList(tab.dataset.list);
	});
	tab.addEventListener('keydown', ({ key }) => {
		const by = { ArrowRight: 1, ArrowLeft: -1 }[key];
		if (!by) return;
		const next = tabs[(i + by + tabs.length) % tabs.length];
		next.focus();
		next.click();
	});
}
$('copy').addEventListener('click', async () => {
	const link = `${location.origin}${location.pathname}#${shown}`;
	await navigator.clipboard.writeText(link).then(() => ($('copy').textContent = 'Copied'), () => ($('copy').textContent = link));
});
$('hall').href = `${SCAN}/object/${IDS.hall}`;

function start() {
	const asked = decodeURIComponent(location.hash.slice(1));
	const run = /^0x[0-9a-f]{64}$/.test(asked) ? asked : '';
	shown = '';
	free = !['canyon', 'hunt', 'latest'].includes(asked);
	if (run) go(run, false);
	showList(free ? 'canyon' : asked);
}
addEventListener('hashchange', start);
if (!IDS.package || !IDS.hall) {
	$('list-note').textContent = 'The leaderboards are not on Sui yet.';
} else start();
