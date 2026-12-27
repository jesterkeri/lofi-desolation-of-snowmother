// A tiny Sui mainnet for tests and for the local server: kiosks with things in them, and who has the keys. It knows the questions of lib/yetis.js, nothing more.
import { YETI } from '../lib/yetis.js';

const hex = (n) => `0x${n.toString(16).padStart(64, '0')}`;
export const yetiId = (n) => hex(0xe710000 + n);

export function fakeChain() {
	const kiosks = new Map(); // kiosk -> what lies in it: the number of a yeti, "-7" = number 7, still frozen, anything else = some other thing
	const keys = new Map(); // address -> { plain: [kiosk], own: [kiosk] }
	let next = 0x1000;
	const page = (list, after, make) => {
		const from = Number(after ?? 0);
		const to = Math.min(from + 50, list.length);
		return { pageInfo: { hasNextPage: to < list.length, endCursor: list.length ? String(to) : null }, nodes: list.slice(from, to).map(make) };
	};
	const thing = (what) => {
		if (typeof what !== 'number') return { value: what === 'lock' ? { __typename: 'MoveValue' } : { __typename: 'MoveObject', address: hex(1), contents: { type: { repr: '0x1::other::Nft' }, json: { number: '7', name: 'Mystic Yeti #7' } } } };
		const n = Math.abs(what);
		return { value: { __typename: 'MoveObject', address: yetiId(n), contents: { type: { repr: YETI }, json: { number: String(n), name: what < 0 ? 'Mystic Yeti Frozen' : `Mystic Yeti #${n}` } } } };
	};
	const self = {
		works: true, // false: it is down. 'busy': it turns us away once
		asked: 0,
		/** A new kiosk with these things in it, and its key for this address. kind = 'plain' or 'own'. */
		kiosk(address, things, kind = 'plain') {
			const kiosk = hex(next++);
			kiosks.set(kiosk, [...things]);
			if (!keys.has(address)) keys.set(address, { plain: [], own: [] });
			keys.get(address)[kind].push(kiosk);
			return kiosk;
		},
		/** Sold: from the kiosk it lies in to another one. */
		move(n, to) {
			for (const things of kiosks.values()) if (things.includes(n)) things.splice(things.indexOf(n), 1);
			kiosks.get(to).push(n);
		},
		fetch: async (_url, { body }) => {
			self.asked += 1;
			if (self.works === 'busy') {
				self.works = true;
				return new Response('<!doctype html>Too many requests', { status: 429 });
			}
			if (!self.works) throw new Error('the pretend chain is down');
			const { variables: v } = JSON.parse(body);
			const data = {};
			if (v.who) {
				const { plain, own } = keys.get(v.who) ?? { plain: [], own: [] };
				data.address = { plain: page(plain, v.a, (kiosk) => ({ contents: { json: { for: kiosk } } })), own: page(own, v.b, (kiosk) => ({ contents: { json: { cap: { for: kiosk } } } })) };
			} else if (v.yeti) {
				const kiosk = [...kiosks].find(([, things]) => things.some((what) => typeof what === 'number' && yetiId(Math.abs(what)) === v.yeti))?.[0];
				data.object = { owner: kiosk ? { address: { asObject: { owner: { address: { address: kiosk } } } } } : {} };
			} else {
				for (let i = 0; `k${i}` in v; i += 1) data[`k${i}`] = kiosks.has(v[`k${i}`]) ? { dynamicFields: page(kiosks.get(v[`k${i}`]), v[`a${i}`], thing) } : null;
			}
			return Response.json({ data });
		},
	};
	return self;
}
