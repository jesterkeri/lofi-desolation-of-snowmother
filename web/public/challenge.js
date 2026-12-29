// "Beat my score": makes the link a player sends to a friend, and reads the one this page was opened with. It works for
// guests and needs neither Sui nor the server, only the friend's name does.
//     https://<site>/?beat=11950&by=0x<address of whoever sent it>
// A link can hold any number, so it is only a target. A name is never in the link: it comes from the sender's own saved
// profile, so nobody can write something rude into someone else's game.
(() => {
	const MOST = 9_999_999;
	const asked = new URLSearchParams(location.search);
	const score = /^\d{1,7}$/.test(asked.get('beat') ?? '') ? Number(asked.get('beat')) : 0;
	const by = /^0x[0-9a-f]{64}$/.test(asked.get('by') ?? '') ? asked.get('by') : '';
	const target = { score, name: '', face: -1 };
	if (score && by) {
		// The game takes longer to load than this. Without an answer it is "a friend".
		fetch(`/api/profile?of=${by}`)
			.then((response) => (response.ok ? response.json() : null))
			.then((answer) => Object.assign(target, answer?.profiles?.[by]))
			.catch(() => {});
	}

	const PHONE = /Android|iPhone|iPad|iPod/i.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1);

	window.LofiChallenge = Object.freeze({
		/** JSON text: { score, name, face }, score 0 when the page wasn't opened with a challenge. */
		target: () => JSON.stringify(target),

		/** Phones open their own share sheet, computers copy the link. Tells the game "shared", "copied", "cancelled" or "blocked". */
		share(points, address, callback) {
			const link = new URL('/', location.origin);
			link.searchParams.set('beat', String(Math.min(Math.max(Math.trunc(points) || 0, 0), MOST)));
			if (/^0x[0-9a-f]{64}$/.test(address)) link.searchParams.set('by', address);
			const words = `I reached ${Number(points).toLocaleString('en')} points in Lofi: Desolation of Snowmother. Can you beat me?`;
			const copy = () => navigator.clipboard.writeText(`${words} ${link}`).then(() => 'copied');
			const work = PHONE && navigator.share ? navigator.share({ text: words, url: String(link) }).then(() => 'shared') : copy();
			work.catch((error) => (error?.name === 'AbortError' ? 'cancelled' : 'blocked')).then((how) => callback(how));
		},
	});
})();
