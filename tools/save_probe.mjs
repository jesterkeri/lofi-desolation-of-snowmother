// Are the players' saved games safe? The real pages in real browsers that are closed, killed, updated, emptied and used side by side.
//   node tools/save_probe.mjs <which> [--old=build/site_sui] [--new=build/web_try] [--out=build/clips]
// which: update he played the build before this one (--old) and comes back when the new one is there
//        restart the page is closed; the browser is killed, as when the computer goes off; he comes back a little later
//        forget everything the page has stored is gone, only the cookie is left: Safari does that after seven days without a visit
//        devices he signs in on one device and then on another; then he plays on both, one of them without a connection
//        tabs the game is open in two tabs: the older one must not save its older game over the newer one, says so, and can take it over (Chrome only)
//        left he leaves the page open on the phone, plays on on the laptop, and comes back to the phone (takes a minute and a half)
//        wallet the whole site as it goes online (--site), with its real sign-in code, its security policy and a real signature (web/tests/test_wallet.js)
//        runs the whole site again, with a real Sui network behind it: survival written down wave by wave (web/lib/runs.js), as a guest, claimed with a wallet, with the connection gone in
//                 between, and the proof of it. Needs that network on this computer first: web/tests/on_chain.mjs, with "keep"
//        yeti the same site and network: a wallet that holds Mystic Yetis takes one as its picture, and somebody else sees it (web/lib/yetis.js). Its yetis are made up, their pictures real
//        offline no server there at all: the game goes on as before
// --safari: all of it in Safari's engine instead of Chrome's (tools/safari.mjs).
// Each has its own server (web/tests/local_server.js, saved games in memory) and its own browsers, so they can run side by side. Nobody's browser or game is touched.
import { execFileSync, spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const args = process.argv.slice(2);
const which = args.find((a) => !a.startsWith('--')) || 'restart';
const opt = (name, or) => (args.find((a) => a.startsWith(`--${name}=`)) || `=${or}`).split('=').slice(1).join('=');
const [OLD, NEW, OUT] = [opt('old', 'build/site_sui'), opt('new', 'build/web_try'), opt('out', 'build/clips')];
const PORT = 3100 + ['update', 'restart', 'forget', 'devices', 'left', 'offline', 'wallet', 'runs', 'yeti', 'tabs'].indexOf(which);
const ON_CHAIN = { LOFI_CHAIN: 'web/tests/on_chain.json' };
const SITE = `http://localhost:${PORT}/`;
const [W, H] = [1280, 720];
const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
const SAFARI = args.includes('--safari') && (await import('./safari.mjs'));
mkdirSync(OUT, { recursive: true });

const going = []; // what has to be stopped at the end
const homes = [];
let bad = 0;
const check = (good, what) => {
	if (!good) bad += 1;
	console.log(`${good ? '  ok  ' : '  FAIL'}  ${what}`);
};
function stop(code) {
	for (const p of going) p.kill();
	setTimeout(() => {
		for (const h of homes) rmSync(h, { recursive: true, force: true, maxRetries: 8, retryDelay: 250 });
		process.exit(code);
	}, 1500);
}
process.on('uncaughtException', (err) => {
	console.log('STOPPED:', err.stack);
	stop(1);
});
for (const sign of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(sign, () => stop(3));
setTimeout(() => {
	console.log('TOO LONG, stopped');
	stop(2);
}, Number(opt('most', 170)) * 1000);

async function serve(folder, mode, more = {}) {
	const p = spawn(process.execPath, ['web/tests/local_server.js', folder, mode, String(PORT)], { stdio: ['ignore', 'pipe', 'inherit'], env: { ...process.env, ...more } });
	going.push(p);
	await new Promise((ok) => p.stdout.on('data', (d) => String(d).includes('http://localhost') && ok()));
	return p;
}

/** A browser with a memory of its own, as on one device. `extra`: a script that is on every page before anything else. */
function device(name, extra = '') {
	const home = mkdtempSync(join(tmpdir(), 'lofi-saves-'));
	homes.push(home);
	const self = { name, problems: [] };
	let ws, chrome, session, targetId, engine; // engine: Safari's
	if (SAFARI) going.push({ kill: () => engine?.close() });
	let next = 1;
	const open = new Map();
	const send = (method, params = {}, to = session) =>
		SAFARI ? engine.send(method, params) : new Promise((ok, no) => {
			const id = next++;
			open.set(id, (d) => (d.error ? no(new Error(`${method}: ${d.error.message}`)) : ok(d.result)));
			ws.send(JSON.stringify({ id, method, params, ...(to ? { sessionId: to } : {}) }));
		});
	self.js = async (code) => {
		const r = await send('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true, userGesture: true });
		if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
		return r.result.value;
	};
	/** The browser starts and opens the game, up to its main menu. */
	self.open = async () => {
		if (SAFARI) engine ||= await SAFARI.drive({ kind: 'mac', width: W, height: H, home, problem: (text) => self.problems.push(text.slice(0, 800)) });
		else if (!chrome) {
			chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${home}`, '--no-first-run', '--no-default-browser-check', '--mute-audio', '--enable-gpu', '--ignore-gpu-blocklist', '--use-angle=d3d11', `--window-size=${W},${H}`, 'about:blank']);
			going.push(chrome);
			const address = await new Promise((ok) => {
				let said = '';
				chrome.stderr.on('data', (d) => {
					said += d;
					const hit = said.match(/DevTools listening on (ws:\S+)/);
					if (hit) ok(hit[1]);
				});
			});
			ws = new WebSocket(address);
			await new Promise((ok) => (ws.onopen = ok));
			ws.onmessage = (m) => {
				const d = JSON.parse(m.data);
				if (d.id && open.has(d.id)) {
					open.get(d.id)(d);
					open.delete(d.id);
				}
				if (d.method === 'Runtime.consoleAPICalled' && ['error', 'warning', 'assert'].includes(d.params.type)) self.problems.push(d.params.args.map((a) => a.value ?? a.description ?? '').join(' ').slice(0, 400));
				if (d.method === 'Runtime.exceptionThrown') self.problems.push(`EXCEPTION ${d.params.exceptionDetails.exception?.description?.slice(0, 800) || d.params.exceptionDetails.text}`);
			};
		}
		session = undefined;
		targetId = (await send('Target.createTarget', { url: 'about:blank', newWindow: true, width: W, height: H }, null)).targetId;
		session = (await send('Target.attachToTarget', { targetId, flatten: true }, null)).sessionId;
		(self.tabs ||= []).push([targetId, session]);
		await send('Page.enable');
		await send('Runtime.enable');
		await send('Network.enable');
		await send('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false });
		if (extra) await send('Page.addScriptToEvaluateOnNewDocument', { source: extra });
		await send('Page.navigate', { url: SITE });
		await self.starts();
	};
	/** To one of the tabs that are open already. */
	self.turnTo = async (i) => {
		[targetId, session] = self.tabs[i];
		await send('Target.activateTarget', { targetId }, null);
		await wait(900);
	};
	/** The page loads, up to the main menu. */
	self.starts = async () => {
		for (const t = Date.now(); ; ) {
			await wait(200);
			const c = await self.js("(() => { const l = document.getElementById('load'); return l ? l.className : 'gone'; })()").catch(() => '');
			if (c === 'failed' || Date.now() - t > 90000) throw new Error(`${name}: the page did not start (${c})`);
			if (c === 'ready') await self.click(W / 2, H / 2);
			if (c === 'gone') break;
		}
		await wait(1200); if (process.env.PICS) await self.picture('list');
	};
	self.click = async (x, y) => {
		for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) {
			await send('Input.dispatchMouseEvent', { type, x, y, ...(type === 'mouseMoved' ? {} : { button: 'left', clickCount: 1 }) });
			await wait(60);
		}
		await wait(300);
	};
	self.key = async (code, held = 70, vk = { Enter: 13, Escape: 27, ArrowDown: 40, ArrowUp: 38, KeyD: 68, KeyS: 83, KeyE: 69 }[code]) => {
		const it = { key: code.replace('Key', '').toLowerCase().replace('enter', 'Enter').replace('escape', 'Escape').replace('arrowdown', 'ArrowDown').replace('arrowup', 'ArrowUp'), code, windowsVirtualKeyCode: vk };
		await send('Input.dispatchKeyEvent', { type: 'keyDown', ...it });
		await wait(held);
		await send('Input.dispatchKeyEvent', { type: 'keyUp', ...it });
		await wait(220);
	};
	/** Chooses a line of the menu that is open: so many lines down from the one that is chosen. */
	self.line = async (down) => {
		for (let i = 0; i < down; i += 1) await self.key('ArrowDown');
		await self.key('Enter');
	};
	self.picture = async (what) => {
		const { data } = await send('Page.captureScreenshot', { format: 'jpeg', quality: 80 });
		writeFileSync(join(OUT, `save_${which}_${name}_${what}.jpg`), Buffer.from(data, 'base64'));
	};
	/** New Game, past the opening; the chief calls him, and he hears him out. */
	self.newGame = async (again = false) => {
		if (again) await self.key('ArrowDown');
		await self.key('Enter');
		if (again) await self.key('Enter');
		await wait(3200);
		await self.key('Escape');
		// "called" stands in the save as soon as he has heard him out
		for (let i = 0; i < 60 && !(await self.game())?.told.includes('called') && !(await self.said()); i += 1) await self.key('KeyE');
		await wait(600);
	};
	/** The build before this one keeps no copy, so there the file itself has to say it. */
	self.said = async () => ((await self.js('!!window.LofiSave')) ? false : ((await self.file()) ?? '').includes('"called"'));
	/** Runs a little way, so that he stands somewhere else. */
	self.walk = async (code = 'KeyD', ms = 1300) => {
		await self.key(code, ms);
		await wait(500);
	};
	/** The game as the page has it: { level, x, y, at, told } or null. */
	self.game = async () => {
		const all = JSON.parse((await self.js("localStorage.getItem('lofi-game')")) || 'null')?.all;
		if (!all?.game) return null;
		const g = JSON.parse(all.game);
		return { level: g.level, x: g.here?.at?.[0], y: g.here?.at?.[1], at: g.at, told: g.told, more: Object.keys(all.more) };
	};
	/** The game's own file, out of the browser's database. */
	self.file = () => self.js(`new Promise((ok) => { const r = indexedDB.open('/userfs'); r.onerror = () => ok(null); r.onsuccess = () => { try { const q = r.result.transaction('FILE_DATA').objectStore('FILE_DATA').openCursor(); q.onsuccess = () => { const c = q.result; if (!c) ok(null); else if (String(c.key).endsWith('/progress.json')) ok(new TextDecoder().decode(c.value.contents)); else c.continue(); }; } catch { ok(null); } }; })`);
	/** He closes the tab, as people do: the page is told. */
	self.close = async () => {
		await send('Page.close').catch(() => {});
		await wait(900);
	};
	/** The computer goes off. */
	self.kill = async () => {
		if (SAFARI) {
			await engine.kill();
			engine = null;
			return wait(1200);
		}
		const gone = new Promise((ok) => chrome.once('exit', ok));
		spawn('taskkill', ['/PID', String(chrome.pid), '/T', '/F'], { stdio: 'ignore' });
		await gone;
		chrome = null;
		await wait(1200); if (process.env.PICS) await self.picture('list');
	};
	/** The browser is closed as usual: it writes everything down first, the cookies too. */
	self.quit = async () => {
		if (SAFARI) {
			await engine.close();
			engine = null;
			return wait(800);
		}
		const gone = new Promise((ok) => chrome.once('exit', ok));
		send('Browser.close', {}, null).catch(() => {});
		await gone;
		chrome = null;
		await wait(800);
	};
	/** What Safari does after a week. */
	self.forget = () => send('Storage.clearDataForOrigin', { origin: SITE.slice(0, -1), storageTypes: 'indexeddb,local_storage,cache_storage,service_workers,file_systems,websql' });
	self.connection = (on) => send('Network.emulateNetworkConditions', { offline: !on, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
	/** The menu's Sign in, with Google; the first time he skips the name. */
	self.signIn = async (down, first, who = 0) => {
		await self.line(down);
		await wait(1200); if (process.env.PICS) await self.picture('list');
		await self.line(who);
		await wait(700); if (process.env.PICS) await self.picture('chosen'); await wait(2300);
		if (first) await self.line(4);
		await wait(900);
		await self.picture('profile');
		await self.key('Escape');
		await wait(900);
	};
	return self;
}
/** The wallet of web/tests/test_wallet.js, as one script for a page. */
function testWallet(seed = 7) {
	const made = join(tmpdir(), `lofi-test-wallet-${process.pid}.js`);
	execFileSync(process.execPath, ['web/node_modules/esbuild/bin/esbuild', 'web/tests/test_wallet.js', '--bundle', '--format=iife', `--define:SEED=${seed}`, `--outfile=${made}`, '--log-level=error']);
	const code = readFileSync(made, 'utf8');
	rmSync(made);
	return code;
}
const near = (a, b, px = 40) => !!a && !!b && Math.hypot(a.x - b.x, a.y - b.y) < px;
const at = (g) => (g ? `${Math.round(g.x)}, ${Math.round(g.y)}, level ${g.level}` : 'nothing');
const onServer = async (d) => d.js("fetch('/api/save').then((r) => r.json()).then((s) => s.all ? JSON.parse(s.all.game || 'null') : null)");

if (which === 'update') {
	const pc = device('pc');
	const old = await serve(OLD, 'site');
	await pc.open();
	console.log(`        the build before this one ${(await pc.js('!!window.LofiSave')) ? 'keeps games on the server too' : 'only knows the game\'s own file'}`);
	await pc.newGame();
	await pc.walk();
	await pc.key('Escape');
	await pc.line(1); // Save
	await wait(700);
	const before = JSON.parse(await pc.file());
	check(!!before && before.told.includes('called'), `a game is saved there: he stands at ${Math.round(before.here.at[0])}, ${Math.round(before.here.at[1])}`);
	await pc.close();
	old.kill();
	await wait(600);
	await serve(NEW, 'pretend');
	await pc.open();
	await pc.picture('menu');
	const there = await pc.game();
	check(near(there, { x: before.here.at[0], y: before.here.at[1] }, 2) && there.told.join() === before.told.join(), `the new build finds it (${at(there)})`);
	await pc.key('Enter');
	await wait(1800);
	await pc.picture('goes_on');
	await pc.walk('KeyD', 700);
	await pc.close();
	await pc.open();
	const now = await pc.game();
	check(!!now && now.x > before.here.at[0] + 20 && now.told.join() === before.told.join(), `Continue went on with it, and what he did since is there as well (${at(now)})`);
	check((await onServer(pc))?.here?.at?.[0] === now.x, 'on the server too');
	console.log(pc.problems.length ? `console: ${pc.problems.join('\n')}` : 'console: clean');
}

if (which === 'restart') {
	await serve(NEW, 'pretend');
	const pc = device('pc');
	await pc.open();
	await pc.newGame();
	await pc.walk();
	const seen = await pc.game();
	await pc.close();
	await pc.open();
	const closed = await pc.game();
	check(!!closed && closed.at > (seen?.at ?? 0), `the tab is closed: the game was saved in that moment (${at(closed)})`);
	const file = JSON.parse(await pc.file());
	check(file.at === closed.at, 'the file in the browser\'s database and the copy beside it say the same');
	await pc.key('Enter');
	await wait(1600);
	await pc.walk('KeyD', 900);
	await pc.js("window.__long = []; new PerformanceObserver((l) => __long.push(...l.getEntries().map((e) => Math.round(e.duration)))).observe({ entryTypes: ['longtask'] }); 1");
	await wait(20500);
	console.log(`        what took the page longer than 50 ms in those 20 seconds: ${JSON.stringify(await pc.js('__long'))}`);
	const quiet = await pc.game();
	check(quiet.at > closed.at && quiet.x > closed.x + 20, `while he plays it is saved by itself (${at(quiet)})`);
	await pc.kill();
	await pc.open();
	const back = await pc.game();
	check(near(back, quiet, 60) && back.at >= quiet.at, `the computer goes off in the middle of it: he is back at ${at(back)}`);
	await pc.key('Enter');
	await wait(1800);
	await pc.picture('after_the_crash');
	console.log(pc.problems.length ? `console: ${pc.problems.join('\n')}` : 'console: clean');
}

if (which === 'tabs') {
	await serve(NEW, 'pretend');
	const pc = device('pc');
	const says = () => pc.js("document.getElementById('elsewhere')?.innerText.replace(/\\s+/g, ' ') ?? ''");
	await pc.open();
	await pc.newGame();
	await pc.walk();
	await pc.key('Escape');
	await pc.line(1); // Save
	await pc.key('Escape');
	const first = await pc.game();
	await pc.open(); // a second tab
	await pc.key('Enter'); // Continue
	await wait(1800);
	await pc.walk('KeyD', 1500);
	await pc.key('Escape');
	await pc.line(1);
	await wait(600);
	const newer = await pc.game();
	check(!!newer && newer.x > first.x + 40 && !(await says()), `in the second tab he goes on: from ${at(first)} to ${at(newer)}`);
	await pc.turnTo(0);
	await pc.picture('elsewhere');
	check(/open in another tab/.test(await says()), `the first tab says: "${await says()}"`);
	await pc.js("dispatchEvent(new Event('pagehide')); 1");
	await wait(21500); // (every twenty seconds a game that runs is saved by itself)
	const still = await pc.game();
	const file = JSON.parse(await pc.file());
	check(near(still, newer, 3) && near({ x: file.here.at[0], y: file.here.at[1] }, newer, 3), `and saves nothing: the newer game is still there, in both places (${at(still)})`);
	check(near(await onServer(pc).then((g) => ({ x: g.here.at[0], y: g.here.at[1] })), newer, 3), 'on the server too');
	pc.js("document.querySelector('#elsewhere button').click(); 1").catch(() => {});
	await wait(1500);
	await pc.starts();
	await pc.key('Enter');
	await wait(1800);
	await pc.walk('KeyD', 900);
	await pc.key('Escape');
	await pc.line(1);
	await wait(600);
	const last = await pc.game();
	check(last.at > newer.at && near(last, newer, 400) && !(await says()), `"Go on here" goes on with the newest game (${at(last)})`);
	await pc.turnTo(1);
	check(/open in another tab/.test(await says()), 'and now the other tab says it');
	console.log(pc.problems.length ? `console: ${pc.problems.join('\n')}` : 'console: clean');
}

if (which === 'forget') {
	await serve(NEW, 'pretend');
	const phone = device('phone');
	await phone.open();
	await phone.newGame();
	await phone.walk();
	await phone.close();
	await phone.open();
	const before = await phone.game();
	await phone.forget();
	check((await phone.js("localStorage.getItem('lofi-game')")) === null && (await phone.file()) === null, 'everything the page has stored is gone');
	await phone.quit();
	await phone.open();
	await phone.picture('menu');
	const after = await phone.game();
	check(near(after, before, 2) && after.told.join() === before.told.join(), `a week later his game is there again (${at(after)})`);
	await phone.key('Enter');
	await wait(1800);
	await phone.picture('goes_on');
	await phone.walk('KeyD', 700);
	await phone.close();
	await phone.open();
	check((await phone.game()).x > before.x + 20, 'and he plays on with it');
	console.log(phone.problems.length ? `console: ${phone.problems.join('\n')}` : 'console: clean');
}

if (which === 'devices') {
	await serve(NEW, 'pretend');
	const [laptop, phone] = [device('laptop'), device('phone')];
	await Promise.all([laptop.open(), phone.open()]);
	await laptop.newGame();
	await laptop.walk();
	await laptop.key('Escape');
	await laptop.line(3); // Main menu: it saves and leaves
	await wait(2600);
	await laptop.signIn(4, true);
	const first = await laptop.game();
	check((await onServer(laptop))?.here?.at?.[0] === first.x, `on the laptop he signs in, and his game goes with the profile (${at(first)})`);
	await laptop.close();
	check((await phone.game()) === null, 'on the phone he has never played');
	await phone.signIn(3, false);
	await phone.picture('menu');
	const second = await phone.game();
	check(near(second, first, 2) && second.told.join() === first.told.join(), `he signs in there, and his game is there (${at(second)})`);
	await phone.key('Enter');
	await wait(1800);
	await phone.walk('KeyD', 900);
	await phone.picture('goes_on');
	await phone.close();
	await laptop.open();
	const third = await laptop.game();
	check(third.x > first.x + 20, `back on the laptop: what he did on the phone is there (${at(third)})`);
	// now both, and one of them without a connection
	await laptop.key('Enter');
	await wait(1600);
	await laptop.connection(false);
	await laptop.walk('KeyD', 900);
	await laptop.js("Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); delete document.hidden; 1");
	await wait(500);
	const lonely = await laptop.game();
	await phone.open();
	await phone.key('Enter');
	await wait(1600);
	await phone.walk('KeyS', 700);
	await phone.close();
	await laptop.connection(true);
	await laptop.close();
	await laptop.open();
	await wait(1200);
	await laptop.picture('two_games');
	const two = JSON.parse(await laptop.js('LofiSave.offer()'));
	const spot = (all) => (all?.game ? { x: JSON.parse(all.game).here.at[0], y: JSON.parse(all.game).here.at[1], level: JSON.parse(all.game).level } : null);
	check(near(spot(two.here?.all), lonely, 80) && two.profile, `played on both, one without a connection: he is asked which game shall count (here ${at(spot(two.here?.all))}, there ${at(spot(two.there?.all))}; alone he got to ${at(lonely)})`);
	const other = JSON.parse(two.there.all.game);
	const rows = two.there.ago < two.here.ago ? ['there', 'here'] : ['here', 'there'];
	await laptop.line(rows.indexOf('there'));
	await laptop.key('Enter');
	await wait(1500);
	await laptop.picture('chosen');
	const chosen = await laptop.game();
	check(Math.abs(chosen.x - other.here.at[0]) < 1, `he takes the phone's (${at(chosen)})`);
	const aside = JSON.parse(await laptop.js("localStorage.getItem('lofi-game-before')"));
	check(near(spot(aside.all), lonely, 80), `and the other one is put aside (${at(spot(aside.all))})`);
	for (const d of [laptop, phone]) console.log(d.problems.length ? `console of the ${d.name}: ${d.problems.join('\n')}` : `console of the ${d.name}: clean`);
}

if (which === 'wallet') {
	await serve(opt('site', 'build/site_sui'), 'site');
	const code = testWallet();
	const [laptop, phone] = [device('laptop', code), device('phone', code)];
	await Promise.all([laptop.open(), phone.open()]);
	const names = JSON.parse(await laptop.js('LofiSui.listWallets()')).map((w) => w.name);
	check(names.includes('Test wallet') && names.length === 2, `the site's own sign-in code offers ${names.join(' and ')}`);
	await laptop.newGame();
	await laptop.walk();
	await laptop.key('Escape');
	await laptop.line(3);
	await wait(2600);
	const guest = await laptop.js("fetch('/api/save').then((r) => r.json())");
	await laptop.signIn(4, true, 1);
	const first = await laptop.game();
	const [mine, me] = [await laptop.js("fetch('/api/save').then((r) => r.json())"), await laptop.js('LofiSui.address()')];
	check(guest.who === 'guest' && mine.who === 'profile' && mine.mark === me && JSON.parse(mine.all.game).here.at[0] === first.x, `he signs with the wallet, and his game goes from the guest's place to the one of ${me.slice(0, 8)} (${at(first)})`);
	const signed = await laptop.js('__signed');
	check(signed.length === 1 && signed[0].includes('Keep my saved game with this address') && signed[0].includes(me), 'the wallet showed him one plain text about it');
	await laptop.close();
	await phone.signIn(3, true, 1);
	await phone.picture('menu');
	check(near(await phone.game(), first, 2), `on the other device he signs in with the same wallet, and there it is (${at(await phone.game())})`);
	await phone.line(4);
	await wait(900);
	await phone.line(4); // (he has no name yet, so it asks for one again: Not now)
	await wait(900);
	await phone.line(5); // Sign out
	await wait(2500);
	check((await phone.js("fetch('/api/save').then((r) => r.json())")).who === '' && near(await phone.game(), first, 2), 'he signs out: this browser is nobody\'s again, and the game stays on it');
	await laptop.open();
	const again = await laptop.js("fetch('/api/save').then((r) => r.json())");
	check(again.who === 'profile' && (await laptop.js('LofiSui.address()')) === '', 'back on the first one the wallet is no longer connected, but the game still goes with the profile');
	for (const d of [laptop, phone]) console.log(d.problems.length ? `console of the ${d.name}: ${d.problems.join('\n')}` : `console of the ${d.name}: clean`);
}

if (which === 'left') {
	await serve(NEW, 'pretend');
	const [phone, laptop] = [device('phone'), device('laptop')];
	await phone.open();
	await phone.newGame();
	await phone.walk();
	await phone.key('Escape');
	await phone.line(3);
	await wait(2600);
	await phone.signIn(4, true);
	for (let i = 0; i < 4; i += 1) await phone.key('ArrowUp'); // from Profile to Continue
	await phone.key('Enter');
	await wait(1800);
	await phone.key('Escape'); // the game stands still, as it does in a page nobody sees
	await phone.picture('pause_before');
	const hidden = (yes) => phone.js(`Object.defineProperty(document, 'hidden', { value: ${yes}, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); 1`);
	await hidden(true);
	const since = Date.now();
	await wait(800);
	const left = await phone.game();
	await laptop.open();
	await laptop.signIn(3, false);
	await laptop.key('Enter');
	await wait(1800);
	await laptop.walk('KeyD', 900);
	await laptop.close();
	const newest = await onServer(phone);
	check(newest.here.at[0] > left.x + 20, `on the laptop he went on (${Math.round(newest.here.at[0])}, ${Math.round(newest.here.at[1])})`);
	await wait(Math.max(0, 62000 - (Date.now() - since)));
	await hidden(false);
	const came = Date.now();
	while ((await phone.js('LofiSave.look()')) === '' && Date.now() - came < 15000) await wait(100);
	check((await phone.js('LofiSave.look()')) === 'take', `back on the phone, where the old game still stands: the page has noticed it (${await phone.js('LofiSave.look()')} after ${Date.now() - came} ms)`);
	await wait(400);
	await phone.picture('pause');
	await phone.line(1); // "Go to your newer game"
	await wait(3000);
	await phone.picture('menu');
	const there = await phone.game();
	check(Math.abs(there.x - newest.here.at[0]) < 1 && (await phone.js('LofiSave.look()')) === '', `one line in the pause menu brings him there (${at(there)}), and nobody asks him anything`);
	await phone.key('Enter');
	await wait(1800);
	await phone.picture('goes_on');
	for (const d of [phone, laptop]) console.log(d.problems.length ? `console of the ${d.name}: ${d.problems.join('\n')}` : `console of the ${d.name}: clean`);
}

if (which === 'runs') {
	await serve(opt('site', 'build/site_sui'), 'site', ON_CHAIN);
	const pc = device('pc', testWallet(1 + (Date.now() % 1_000_000_000))); // (a new player every time: the runs of the last time are still on that network)
	await pc.open();
	/** As the game does it (scripts/net/sui_link.gd): it asks the page, and one text comes back. */
	const ask = async (name, ...more) => JSON.parse(await pc.js(`new Promise((ok) => LofiSui.${name}(${[...more.map((m) => JSON.stringify(m)), 'ok'].join(', ')}))`));
	const state = async () => JSON.parse(await pc.js('LofiSui.runState()'));
	const tell = (fallen, slams, ms, over) => pc.js(`LofiSui.runWave('${JSON.stringify(fallen)}', ${slams}, ${ms}, ${over})`);
	const until = async (what) => {
		const t0 = Date.now();
		while (!what(await state()) && Date.now() - t0 < 20_000) await wait(100);
		return Date.now() - t0;
	};
	const wolves = (n) => [n, 0, 0, 0, 0, 0, 0];
	const t0 = Date.now();
	await pc.js("LofiSui.runBegins('canyon', 5)");
	await until((is) => is.number > 0);
	console.log(`Sui has opened the run after ${Date.now() - t0} ms: ${JSON.stringify(await state())}`);
	await wait(2600);
	await tell(wolves(1), 0, 2500, false);
	console.log(`it knows of the first wave after ${await until((is) => is.told === 1)} ms`);
	await wait(2600);
	await tell(wolves(2), 1, 5000, false);
	await tell(wolves(0), 0, 5200, true);
	await until((is) => is.closed);
	check((await ask('rankRun', true)).error === 'sign_in', 'a guest is told to sign in, and the run is on Sui all the same');
	const me = (await ask('signIn', 'Test wallet')).data.address;
	check((await ask('rankRun', false)).error === 'prove' && (await pc.js('__sent')) === 0, 'the wallet does not open by itself');
	const first = await ask('rankRun', true);
	check(first.data?.rank >= 1 && first.data.best && (await pc.js('__sent')) === 1, `they press, sign once, and the run has its place (${JSON.stringify(first)})`);
	const board = (await ask('readBoard', 'canyon')).data;
	check(board.you?.address === me && board.you.score === 1100 && board.you.wave === 3 && board.you.level === 5, `Sui has added it up: ${board.you?.score} points, wave ${board.you?.wave}`);
	check((await ask('rankRun', false)).error === 'prove' && (await ask('rankRun', true)).data?.best && (await pc.js('__sent')) === 1, 'asked again nothing more is signed');
	// a hunt that begins without a connection
	await pc.connection(false);
	await pc.js("LofiSui.runBegins('hunt', 5)");
	check((await ask('readBoard', 'hunt')).error, 'without a connection the leaderboard says so');
	await wait(1000);
	await pc.connection(true);
	await wait(5500);
	await tell(wolves(3), 0, 6400, true);
	const late = await ask('rankRun', true);
	check(late.data?.best && (await ask('readBoard', 'hunt')).data.you.ms === 6400, `the connection came back a second after a hunt had begun: that one counts as well (${JSON.stringify(late)})`);
	const wrong = pc.problems.filter((p) => !/ERR_INTERNET_DISCONNECTED|offline|Failed to fetch|failed/i.test(p));
	console.log(wrong.length ? `console: ${wrong.join('\n')}` : 'console: clean');
}

if (which === 'yeti') {
	await serve(opt('site', 'build/site_sui'), 'site', { LOFI_YETIS: '1418,77,-4321', ...ON_CHAIN });
	const [holder, guest] = [device('holder', testWallet()), device('guest')];
	await Promise.all([holder.open(), guest.open()]);
	const asks = (d) => async (name, ...more) => JSON.parse(await d.js(`new Promise((ok) => LofiSui.${name}(${[...more.map((m) => JSON.stringify(m)), 'ok'].join(', ')}))`));
	const [ask, guestAsks] = [asks(holder), asks(guest)];
	const signed = async () => holder.js('__signed');
	check((await guestAsks('myYetis')).error === 'not_signed_in', 'a guest is asked to sign in first');
	const me = (await ask('signIn', 'Test wallet')).data.address;
	const { yetis, frozen } = (await ask('myYetis')).data;
	check(yetis.map((y) => y.n).join() === '77,1418' && frozen === 1 && (await signed()).length === 0, `their wallet holds ${yetis.map((y) => `#${y.n}`).join(' and ')} and a frozen one, and it wasn't asked for anything`);
	const key = yetis[1].key;
	const { data } = await ask('yetiPicture', key);
	check(data?.picture.startsWith('UklGR') && data.picture.length > 8000, `the picture of #1418 comes, small (${Math.round((data?.picture.length ?? 0) * 0.75 / 1024)} KB)`);
	check((await ask('saveProfile', 'Ada', 3, 4321)).error === 'yeti_frozen' && (await ask('saveProfile', 'Ada', 3, 5)).error === 'not_your_yeti', 'the frozen one and somebody else\'s are refused');
	const saved = await ask('saveProfile', 'Ada', 3, 1418);
	const text = (await signed()).at(-1);
	check(saved.data?.yeti === key && saved.data.face === 3 && text.includes('Mystic Yeti #1418'), `they sign for it once (${text.split('\n').find((l) => l.includes('Yeti'))})`);
	const seen = async () => (await guest.js(`fetch('/api/profile?of=${me}').then((r) => r.json())`)).profiles[me];
	check((await seen()).yeti === key && (await seen()).name === 'Ada', 'everybody sees it beside their name');
	await holder.js("LofiSui.runBegins('hunt', 3)");
	await wait(4200);
	await holder.js("LofiSui.runWave('[2,0,0,0,0,0,0]', 0, 4000, true)");
	await ask('rankRun', true);
	const [own, board] = [(await ask('readBoard', 'hunt')).data, (await guestAsks('readBoard', 'hunt')).data];
	check(own.you?.yeti === key && board.entries.find((e) => e.address === me)?.yeti === key, 'and on the leaderboard');
	await holder.open();
	await holder.signIn(3, false, 0); // (as a player does it; the picture shows their profile. There is no Google in the list on this network)
	const back = await ask('myProfile');
	check(back.data?.yeti === key, 'the next time they sign in it is still their picture');
	const ours = await ask('saveProfile', 'Ada', 5, 0);
	check(ours.data?.face === 5 && !ours.data.yeti && !(await seen()).yeti, 'one of our own pictures again: the yeti is gone, for everybody');
	for (const d of [holder, guest]) {
		const wrong = d.problems.filter((p) => !/^LofiSui: .*(yeti_frozen|not_your_yeti|not_signed_in)/.test(p) && !/status of 403/.test(p));
		console.log(wrong.length ? `console of the ${d.name}: ${wrong.join('\n')}` : `console of the ${d.name}: clean`);
	}
}

if (which === 'offline') {
	// the plain export, as on http://localhost:4341: no server, no word about one
	const p = spawn('python', ['-m', 'http.server', String(PORT), '--bind', '127.0.0.1', '--directory', NEW], { stdio: 'ignore' });
	going.push(p);
	await wait(1500);
	const pc = device('pc');
	await pc.open();
	await pc.newGame();
	await pc.walk();
	await pc.close();
	await pc.open();
	const closed = await pc.game();
	check(!!closed && (await pc.js('LofiSave.server()')) === '', `without a server the game is kept in the browser all the same (${at(closed)})`);
	check((await pc.js("performance.getEntriesByType('resource').filter((r) => r.name.includes('/api/')).length")) === 0, 'and nobody is asked for one');
	await pc.key('Enter');
	await wait(1600);
	await pc.picture('goes_on');
	console.log(pc.problems.length ? `console: ${pc.problems.join('\n')}` : 'console: clean');
}

console.log(bad ? `${which}: ${bad} FAILED` : `${which}: all fine`);
stop(bad ? 1 : 0);
