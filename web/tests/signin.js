// Local only (http://localhost:3000/signin.html): the real bridge without having to finish a survival run first.
const say = (text) => (document.getElementById('note').textContent = text);
const draw = () => {
	if (!window.LofiSui) return say('The bridge is not on the page.');
	document.getElementById('wallets').replaceChildren(
		...JSON.parse(LofiSui.listWallets()).map(({ id, name }) => {
			const button = document.createElement('button');
			button.textContent = name;
			button.addEventListener('click', () => {
				say('Waiting for the window');
				LofiSui.signIn(id, (text) => {
					const { ok, data, error } = JSON.parse(text);
					say(ok ? `Signed in. Your Sui address: ${data.address}` : `Not signed in: ${error}`);
				});
			});
			return button;
		}),
	);
};
draw();
setTimeout(draw, 1000); // wallets can report themselves a little later
