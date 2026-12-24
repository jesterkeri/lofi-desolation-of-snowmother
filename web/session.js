// Is a Google (Enoki) sign-in still good? Enoki keeps it in the browser, but only half checks it: once it has run out,
// connect() still hands back the old account, and the Google window then opens in the middle of sending a score, where
// browsers block it.

const SPARE_MS = 60_000; // one that runs out within a minute is no use for sending a run

/** True if this wallet can sign without asking. If not, the leftovers are cleared, so the next sign-in starts fresh. */
export async function stillSignedIn(wallet, now = Date.now()) {
	const session = await wallet.features['enoki:getSession'].getSession();
	if (session?.jwt && now + SPARE_MS < session.expiresAt) return true;
	await wallet.features['standard:disconnect'].disconnect();
	return false;
}

/** The accounts from last time, or [] when there are none or they have run out. Never opens a window. */
export async function rememberedAccounts(wallet, now = Date.now()) {
	const { accounts } = await wallet.features['standard:connect'].connect({ silent: true });
	return accounts.length > 0 && (await stillSignedIn(wallet, now)) ? accounts : [];
}
