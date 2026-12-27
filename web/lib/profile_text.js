// What a player signs to set their profile. The page builds it and the server builds it again, so both use this file.
// A wallet shows it to the player, so it says what it is for.
// `yeti` = the number of the Mystic Yeti they want as their picture, or nothing. The other picture is shown whenever the yeti can't be.
export const profileText = ({ address, name, face, yeti, at }) =>
	[
		'Lofi: Desolation of Snowmother',
		'My player profile. This costs nothing and sends no transaction.',
		`Name: ${name}`,
		yeti ? `Picture: Mystic Yeti #${yeti} (without it: ${face})` : `Picture: ${face}`,
		`Address: ${address}`,
		`Time: ${at}`,
	].join('\n');
