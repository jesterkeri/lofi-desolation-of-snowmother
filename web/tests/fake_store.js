// A tiny Redis for tests and for the local server (tests/local_server.js). It knows the commands we use, nothing more.
export function fakeStore() {
	const data = new Map();
	const expires = new Map();
	const set = (key) => data.get(key) ?? data.set(key, new Set()).get(key);
	const commands = {
		GET: (key) => data.get(key) ?? null,
		SET: (key, value) => data.set(key, value) && 'OK',
		EXPIRE: (key, seconds) => (expires.set(key, seconds), 1),
		GETDEL(key) {
			const old = data.get(key) ?? null;
			data.delete(key);
			return old;
		},
		MGET: (...keys) => keys.map((key) => data.get(key) ?? null),
		DEL: (key) => Number(data.delete(key)),
		INCR: (key) => add(key, 1),
		INCRBY: (key, by) => add(key, by),
		DECR: (key) => add(key, -1),
		PFADD(key, ...ids) {
			const before = set(key).size;
			for (const id of ids) set(key).add(id);
			return Number(set(key).size > before);
		},
		PFCOUNT: (...keys) => new Set(keys.flatMap((key) => [...(data.get(key) ?? [])])).size,
	};
	function add(key, by) {
		const n = Number(data.get(key) ?? 0) + by;
		data.set(key, String(n));
		return n;
	}
	const self = {
		data,
		expires,
		works: true,
		async fetch(url, { body }) {
			if (!url.endsWith('/multi-exec')) throw new Error(`the stand-in store does not know ${url}`);
			if (!self.works) return new Response('{"error":"down"}', { status: 500 });
			return Response.json(JSON.parse(body).map(([name, ...rest]) => ({ result: commands[name](...rest) })));
		},
	};
	return self;
}
