// Safari's engine for the browser checks: `node tools/web_probe.mjs <what> --safari` and `node tools/save_probe.mjs <which> --safari`.
// It takes the same orders as Chrome does there, so every check runs in both. The engine is Playwright's WebKit in its build for Windows:
// the same code for pages, script, graphics and touch as in Safari and in every browser on an iPhone.
// It can't say how much memory a phone gives a page, and it has neither the phone's own bars nor a wallet's app nor Safari's rule about windows
// (that one is played here, see WINDOWS). For those somebody has to try a real iPhone.
// Needs a folder with playwright-core and its WebKit in `browsers`: LOFI_WEBKIT, otherwise Tools/webkit-test in the home folder.
import { execFileSync } from 'node:child_process';
import { homedir } from 'node:os';
import { basename, join } from 'node:path';
import { pathToFileURL } from 'node:url';

const HOME = process.env.LOFI_WEBKIT || join(homedir(), 'Tools', 'webkit-test');
process.env.PLAYWRIGHT_BROWSERS_PATH ||= join(HOME, 'browsers');
const { webkit } = await import(pathToFileURL(join(HOME, 'node_modules', 'playwright-core', 'index.mjs')).href);

const MAC = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Safari/605.1.15';
const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Mobile/15E148 Safari/604.1';

// Safari only lets a page open a window while it is still busy with the player's own press (or within a second of it, by a timer that was set there).
// Playwright's build lets every window through, so the page asks itself here and refuses as Safari would. A finger that goes down doesn't count, one that is lifted does.
const WINDOWS = `(() => {
	if (window.top !== window) return;
	let by = '';
	const soon = new MessageChannel();
	let turn = 0;
	soon.port1.onmessage = (e) => { if (e.data === turn) by = ''; };
	const during = (what, run) => { const was = by; by = what; try { return run(); } finally { by = was; } };
	for (const type of ['touchend', 'pointerup', 'mousedown', 'mouseup', 'click', 'keydown', 'keyup']) {
		window.addEventListener(type, (e) => { if (e.isTrusted) { by = type; turn += 1; soon.port2.postMessage(turn); } }, true);
	}
	const later = window.setTimeout;
	window.setTimeout = function (run, ms, ...more) {
		if (!by || typeof run !== 'function' || ms > 1000) return later.call(window, run, ms, ...more);
		const what = by + ', by a timer';
		return later.call(window, (...a) => during(what, () => run(...a)), ms, ...more);
	};
	const open = window.open;
	window.__windows = [];
	window.open = function (...a) {
		window.__windows.push([by || 'NOBODY PRESSED', String(a[0]).slice(0, 80)]);
		return by ? open.apply(window, a) : null;
	};
})();`;

/** Opens the engine. kind: 'iphone', 'ipad' or 'mac'. home: a folder for what the pages keep, '' = forgotten at the end. problem(text), said(text): what the page complains about and what it writes. */
export async function drive({ kind = 'mac', width, height, home = '', problem = () => {}, said = () => {} }) {
	const touch = kind !== 'mac';
	const options = {
		viewport: { width, height },
		...(kind === 'iphone' ? { screen: { width: 393, height: 852 } } : {}),
		deviceScaleFactor: { iphone: 3, ipad: 2, mac: 1 }[kind],
		isMobile: touch,
		hasTouch: touch,
		userAgent: kind === 'iphone' ? IPHONE : MAC,
	};
	const browser = home ? null : await webkit.launch();
	const context = home ? await webkit.launchPersistentContext(home, options) : await browser.newContext(options);
	await context.addInitScript(WINDOWS);
	if (touch) await context.addInitScript("if (!navigator.maxTouchPoints) Object.defineProperty(Navigator.prototype, 'maxTouchPoints', { get: () => 5 });");
	let page = context.pages()[0] ?? null;
	const windows = [];
	const listen = (p) => {
		p.on('console', (m) => {
			said(m.text());
			// (this build shows pages a drawing extension that is still a draft, and warns of it each time)
			if (['error', 'warning', 'assert'].includes(m.type()) && !m.text().includes('non-portable extension enabled')) problem(m.text().slice(0, 700));
		});
		p.on('pageerror', (e) => problem(`EXCEPTION ${String(e.stack || e).slice(0, 3000)}`));
		p.on('crash', () => problem('THE PAGE CRASHED'));
		p.on('popup', (w) => windows.push(w));
	};
	const fresh = async () => {
		page = await context.newPage();
		listen(page);
	};
	if (page) listen(page);
	else await fresh();

	const told = new Set();
	const cannot = (what) => {
		if (!told.has(what)) console.log(`(Safari's engine can't be told: ${what})`);
		told.add(what);
		return {};
	};
	/** The fingers that are down now, as Chrome takes them: new ones went down, others moved, missing ones were lifted. The page gets the events, but they are not trusted ones: a tap is a real one (Input.tap). */
	const fingers = (points) =>
		page.evaluate((points) => {
			const down = (window.__down ||= new Map());
			const tell = (name, changed) => {
				for (const target of new Set(changed.map((t) => t.target))) {
					const all = [...down.values()];
					const e = new Event(name, { bubbles: true, cancelable: true }); // (this build lets nobody make a TouchEvent)
					const lists = { touches: all, targetTouches: all.filter((t) => t.target === target), changedTouches: changed.filter((t) => t.target === target) };
					for (const [k, v] of Object.entries(lists)) Object.defineProperty(e, k, { value: v });
					target.dispatchEvent(e);
				}
			};
			const at = (id, target, { x, y }) => ({ identifier: id + 1, target, clientX: x, clientY: y, pageX: x + scrollX, pageY: y + scrollY });
			const now = new Map(points.map((p, i) => [p.id ?? i, p]));
			for (const [id, t] of [...down]) if (!now.has(id)) { down.delete(id); tell('touchend', [t]); }
			for (const [id, p] of now) {
				const old = down.get(id);
				if (old && old.clientX === p.x && old.clientY === p.y) continue;
				const t = at(id, old?.target ?? document.elementFromPoint(p.x, p.y), p);
				down.set(id, t);
				tell(old ? 'touchmove' : 'touchstart', [t]);
			}
		}, points);

	const orders = {
		'Runtime.evaluate': async ({ expression }) => {
			try {
				return { result: { value: await page.evaluate(expression) } };
			} catch (e) {
				return { exceptionDetails: { text: e.message } };
			}
		},
		'Page.navigate': async ({ url }) => {
			await page.goto(url, { waitUntil: 'commit', timeout: 60000 });
			return {};
		},
		'Page.captureScreenshot': async ({ quality }) => ({ data: (await page.screenshot({ type: 'jpeg', quality: quality ?? 80, scale: 'css', timeout: 30000 })).toString('base64') }),
		'Page.addScriptToEvaluateOnNewDocument': ({ source }) => context.addInitScript(source),
		'Page.close': () => page.close(),
		// (only where it went: an address may carry somebody's data behind the question mark)
		'Lofi.windows': async () => ({ windows: windows.map((w) => `${w.isClosed() ? 'closed, ' : ''}${w.url().includes('/proof.html') ? w.url() : w.url().split(/[?#]/)[0]}`) }), // (Google's address is long and nobody's business)
		'Browser.close': () => close(),
		'Target.createTarget': async () => {
			if (page.isClosed() || page.url() !== 'about:blank') await fresh();
			return { targetId: 'page' };
		},
		'Target.attachToTarget': async () => ({ sessionId: 'page' }),
		'Input.tap': ({ x, y }) => page.touchscreen.tap(x, y),
		'Input.dispatchTouchEvent': ({ touchPoints }) => fingers(touchPoints),
		'Input.dispatchMouseEvent': async ({ type, x, y }) => {
			if (type === 'mouseMoved') return page.mouse.move(x, y);
			return type === 'mousePressed' ? page.mouse.down() : page.mouse.up();
		},
		'Input.dispatchKeyEvent': ({ type, code }) => (type === 'keyUp' ? page.keyboard.up(code) : page.keyboard.down(code)),
		'Network.setBlockedURLs': async ({ urls }) => {
			for (const url of urls) await context.route(new RegExp(url.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*')), (route) => route.abort());
		},
		'Network.emulateNetworkConditions': ({ offline }) => context.setOffline(offline),
		'Storage.clearDataForOrigin': async ({ origin }) => {
			await page.goto(`${origin}/privacy.html`); // (away from the game, which holds its database open)
			await page.evaluate(async () => {
				localStorage.clear();
				sessionStorage.clear();
				for (const { name } of await indexedDB.databases()) await new Promise((ok) => { const r = indexedDB.deleteDatabase(name); r.onsuccess = r.onerror = r.onblocked = ok; });
				for (const name of (await globalThis.caches?.keys()) ?? []) await caches.delete(name);
			});
		},
		'Emulation.setDeviceMetricsOverride': ({ width: w, height: h }) => page.setViewportSize({ width: w, height: h }),
		'Emulation.setCPUThrottlingRate': ({ rate }) => (rate > 1 ? cannot('to be a slower processor') : {}),
		// it is all set above, or always on
		...Object.fromEntries(['Page.enable', 'Runtime.enable', 'Network.enable', 'Emulation.setTouchEmulationEnabled', 'Emulation.setUserAgentOverride'].map((n) => [n, async () => ({})])),
	};
	const send = async (method, params = {}) => {
		if (!orders[method]) throw new Error(`Safari's engine has nothing like ${method}`);
		return (await orders[method](params)) ?? {};
	};
	const close = async () => {
		await context.close().catch(() => {});
		await browser?.close().catch(() => {});
	};
	/** As when the computer goes off. */
	const kill = async () => {
		const mine = `Get-CimInstance Win32_Process -Filter "Name='Playwright.exe'" | Where-Object { $_.CommandLine -like '*${basename(home)}*' } | ForEach-Object { taskkill /PID $_.ProcessId /T /F }`;
		execFileSync('powershell', ['-NoProfile', '-Command', mine], { stdio: 'ignore' });
		await close();
	};
	return { send, close, kill };
}
