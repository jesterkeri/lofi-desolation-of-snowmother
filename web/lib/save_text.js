// What a player signs once on a device, so that their saved game goes with their profile. The page builds it and the server builds it again, so both use this file.
// A wallet shows it to the player, so it says what it is for.
export const saveText = ({ address, at }) =>
	[
		'Lofi: Desolation of Snowmother',
		'Keep my saved game with this address, so that I can go on wherever I sign in. This costs nothing and sends no transaction.',
		`Address: ${address}`,
		`Time: ${at}`,
	].join('\n');
