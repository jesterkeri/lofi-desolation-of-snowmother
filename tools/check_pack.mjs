// Looks into the main file of a finished build and stops the release when something lies in it that isn't the game's.
//   node tools/check_pack.mjs build/web [build before]
// (31 Dec 2026: nine test screenshots had slipped into a release out of a test copy without its .gdignore, 16 MB that every new player had to download.)
// With the build before it also says what has become bigger, and stops at more than 3 MB: such a step should be meant.
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const OURS = /^(art|data|scenes|scripts|\.godot)\/|^(project\.binary|icon\.\w+|default_bus_layout\.tres)$/;
const MOST = 3e6;

/** What is in a .pck: source file -> bytes (a picture's imported form counts for the picture). */
function inside(path) {
	const b = readFileSync(path);
	if (b.toString('latin1', 0, 4) !== 'GDPC') throw new Error(`${path}: another kind of file`);
	const base = Number(b.readBigUInt64LE(24));
	let p = Number(b.readBigUInt64LE(32));
	const files = new Map();
	for (let n = b.readUInt32LE(p), i = ((p += 4), 0); i < n; i += 1) {
		const l = b.readUInt32LE(p);
		const name = b.toString('utf8', p + 4, p + 4 + l).replace(/\0+$/, '').replace(/^res:\/\//, '');
		p += 4 + l;
		const from = base + Number(b.readBigUInt64LE(p));
		files.set(name, b.subarray(from, from + Number(b.readBigUInt64LE(p + 8))));
		p += 36;
	}
	const of = new Map();
	const made = new Set();
	for (const [name, f] of files) {
		if (!/\.(import|remap)$/.test(name)) continue;
		let size = f.length;
		for (const [, q] of f.toString('utf8').matchAll(/"res:\/\/([^"]+)"/g)) {
			if (files.has(q) && !made.has(q)) size += files.get(q).length;
			made.add(q);
		}
		made.add(name);
		of.set(name.replace(/\.(import|remap)$/, ''), size);
	}
	for (const [name, f] of files) if (!made.has(name)) of.set(name, f.length);
	return { of, size: b.length };
}

const mb = (n) => (n / 1e6).toFixed(1);
const [folder, before] = process.argv.slice(2);
let bad = 0;
for (const name of ['index.pck', 'index_s.pck']) {
	if (!existsSync(join(folder, name))) continue;
	const now = inside(join(folder, name));
	const foreign = [...now.of].filter(([f]) => !OURS.test(f));
	console.log(`${name}: ${mb(now.size)} MB, ${now.of.size} files${foreign.length ? '' : ', all the game\'s own'}`);
	for (const [f, s] of foreign.sort((a, b) => b[1] - a[1]).slice(0, 12)) console.log(`   NOT THE GAME'S: ${f} (${mb(s)} MB)`);
	bad += foreign.length;
	const old = before && existsSync(join(before, name)) && inside(join(before, name));
	if (!old) continue;
	const more = now.size - old.size;
	console.log(`   ${more < 0 ? 'smaller' : 'bigger'} than before by ${mb(Math.abs(more))} MB`);
	for (const [f, s] of [...now.of].map(([f, s]) => [f, s - (old.of.get(f) || 0)]).filter(([, s]) => s > 3e5).sort((a, b) => b[1] - a[1]).slice(0, 8)) console.log(`   grew: ${f} (+${mb(s)} MB)`);
	if (more > MOST && !process.argv.includes('--bigger')) {
		console.log('   that is a big step: if it is meant, say --bigger');
		bad += 1;
	}
}
// Does the list the page goes by (index.files.json) fit the files? A wrong fingerprint or size there, and nobody gets past the loading screen.
const list = join(folder, 'index.files.json');
if (existsSync(list)) {
	const { files, songs, sounds } = JSON.parse(readFileSync(list, 'utf8'));
	const named = [
		...Object.entries(files).flatMap(([name, f]) => [{ file: name, ...f }, f.phone, f.apple]),
		...Object.values(songs || {}).flat(),
		...(sounds?.list || []),
		...Object.values(sounds?.more || {}),
		sounds?.voice,
	].filter(Boolean);
	let wrong = 0;
	for (const f of named) {
		const b = existsSync(join(folder, f.file)) && readFileSync(join(folder, f.file));
		if (b && b.length === f.size && createHash('sha256').update(b).digest('hex').startsWith(f.hash)) continue;
		console.log(`   NOT AS THE LIST SAYS: ${f.file}`);
		wrong += 1;
	}
	console.log(`the list names ${named.length} files${wrong ? '' : ', and every one is as it says'}`);
	bad += wrong;
}
process.exit(bad ? 1 : 0);
