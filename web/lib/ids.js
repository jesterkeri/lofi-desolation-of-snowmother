// Where the game's things are on Sui. All of it is public, and the server, the page and proof.html all read it from here.
export const IDS = {
	network: 'testnet',
	/** The package as it was first published, on 23 December 2026, with the first leaderboard in it. */
	first: '0x5e9f8a1f83d9af140a7a0b82c9487fba22af47e6fa156057441c46327b9fbd14',
	/** Its second version, with `runs` in it. */
	package: '0x382fb10a89e91daf5e52c834318eb267a347ba9d7b4057e5fa91069686aec3e9',
	/** The shared `Hall` with both leaderboards, and the version it was shared at. */
	hall: '0x9358eec4690f03f9cede268f2bfafe886babb336f9c60699ee4c0845aae4f8f9',
	hallVersion: '2',
};

/** Sui's own public nodes. */
export const nodeOf = ({ network, node }) => node ?? `https://fullnode.${network}.sui.io:443`;
