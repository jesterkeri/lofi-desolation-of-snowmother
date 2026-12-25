// A tiny Redis for tests and for the local server (tests/local_server.js). It knows the commands we use, nothing more.
export function fakeStore() {
	const data = new Map();
	const expires = new Map();
	const set = (key) => data.get(key) ?? data.set(key, new Set()).get(key);
	// A sorted set, from the lowest score to the highest. The same score: by the letters of the member.
	const sorted = (key) => [...(data.get(key) ?? [])].sort(([a, x], [b, y]) => x - y || (a < b ? -1 : 1));
	/** From this place to that one, both with it. A negative one counts from the end. */
	const part = (list, from, to) => list.slice(from, to < 0 ? Math.max(list.length + to + 1, 0) : to + 1);
	const commands = {
		GET: (key) => data.get(key) ?? null,
		SET(key, value, ...how) {
			if (how.includes('NX') && data.has(key)) return null;
			data.set(key, value);
			if (how.includes('EX')) expires.set(key, how[how.indexOf('EX') + 1]);
			else expires.delete(key);
			return 'OK';
		},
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
		ZADD(key, score, member) {
			if (!data.has(key)) data.set(key, new Map());
			const before = data.get(key).size;
			data.get(key).set(member, Number(score));
			return data.get(key).size - before;
		},
		// (scores come back as text, as Redis sends them)
		ZSCORE: (key, member) => data.get(key)?.get(member)?.toString() ?? null,
		ZCOUNT(key, from, to) {
			if (from[0] !== '(' || to !== '+inf') throw new Error('the stand-in store only counts those above a score');
			return sorted(key).filter(([, n]) => n > Number(from.slice(1))).length;
		},
		ZRANGE(key, from, to, ...how) {
			const list = part(how.includes('REV') ? sorted(key).reverse() : sorted(key), from, to);
			return list.flatMap(([member, n]) => (how.includes('WITHSCORES') ? [member, String(n)] : [member]));
		},
		ZREMRANGEBYRANK: (key, from, to) => part(sorted(key), from, to).filter(([member]) => data.get(key).delete(member)).length,
		ZREM: (key, ...members) => members.filter((member) => data.get(key)?.delete(member)).length,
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
