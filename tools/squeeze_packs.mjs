// Makes the packs beside the web build smaller.
//   node tools/squeeze_packs.mjs build/web [late_mammoth late_band ...] (none named: all of them)
// The drawings are KTX2 files inside Godot's own texture files, squeezed with Zstandard at a middling level. This does it again at the highest one: the same data, only packed tighter.
// They also lose their shrunken copies (mipmaps, more than a quarter of the file and of the graphics card's memory). On phones, and with the mammoth and the golem, the card hardly ever read
// them: those are shown at the size they were made, or larger. Where a drawing is shown smaller, scripts/fx/fine.gdshaderinc reads it at four spots for every px of the screen, and that
// comes nearer to a perfect picture than the copies did (tools/probe_fine.gd, 31 Dec 2026: Lofi in a browser window on a 1080p screen 60 dB instead of 44).
// Run it after tools/pack_late.gd and before tools/web/files_json.py. A pack that went through it once is known by its fingerprint and left alone the next time.
import { readFileSync, writeFileSync, renameSync, existsSync, readdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { promisify } from 'node:util';
import zlib from 'node:zlib';
import { join } from 'node:path';

const squeeze = promisify(zlib.zstdCompress);
const open = promisify(zlib.zstdDecompress);
const Z = zlib.constants;
/** The highest level, with tables no bigger than the picture needs (by itself it would take 600 MB for each). */
const hard = (size) => {
	const log = Math.min(Math.max(Math.ceil(Math.log2(size)), 10), 24);
	return { params: { [Z.ZSTD_c_compressionLevel]: 22, [Z.ZSTD_c_windowLog]: log, [Z.ZSTD_c_chainLog]: log + 1, [Z.ZSTD_c_hashLog]: log } };
};
const AT_ONCE = 12;
const MAGIC = Buffer.from([0xab, 0x4b, 0x54, 0x58, 0x20, 0x32, 0x30, 0xbb]);
const [folder, ...named] = process.argv.slice(2);
const packs = named.length ? named : readdirSync(folder).filter((f) => /^late_\w+\.pck$/.test(f)).map((f) => f.slice(0, -4));
// The fingerprints of those that are done, beside the builds.
const BOOK = join(folder, '..', 'squeezed.json');
const read = () => (existsSync(BOOK) ? JSON.parse(readFileSync(BOOK, 'utf8')) : {});
const print = (b) => createHash('sha256').update(b).digest('hex').slice(0, 16);

const u32 = (n) => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b; };
const u64 = (n) => { const b = Buffer.alloc(8); b.writeBigUInt64LE(BigInt(n)); return b; };
const pad = (n, to) => Buffer.alloc((to - (n % to)) % to);

/** One of Godot's texture files: GST2, 36 bytes about the picture, 16 about its data, the size, and then the KTX2 behind four bytes of Godot's own. */
async function texture(file) {
	const at = 60;
	if (file.toString('latin1', 0, 4) !== 'GST2' || !file.subarray(at, at + 8).equals(MAGIC)) return file;
	const k = file.subarray(at);
	if (k.readUInt32LE(44) !== 2) return file; // not Zstandard
	const had = k.readUInt32LE(40);
	const levels = 1;
	const data = await Promise.all(Array.from({ length: levels }, async (_, i) => {
		const [from, size, full] = [0, 8, 16].map((o) => Number(k.readBigUInt64LE(80 + i * 24 + o)));
		const was = k.subarray(from, from + size);
		const plain = await open(was);
		if (plain.length !== full) throw new Error('a picture of another size than it says');
		const now = await squeeze(plain, hard(full));
		if (!(await open(now)).equals(plain)) throw new Error('it does not open to the same picture');
		return { bytes: now.length < was.length ? now : was, full };
	}));
	const part = (o) => k.subarray(k.readUInt32LE(o), k.readUInt32LE(o) + k.readUInt32LE(o + 4));
	const about = part(48);
	const more = part(56);
	const head = Buffer.from(k.subarray(0, 80));
	const start = 80 + levels * 24;
	head.writeUInt32LE(levels, 40);
	head.writeUInt32LE(start, 48);
	head.writeUInt32LE(more.length ? start + about.length : 0, 56);
	let end = start + about.length + more.length;
	const index = [];
	const body = [];
	for (let i = levels - 1; i >= 0; i--) { // (the smallest comes first in the file)
		index[i] = Buffer.concat([u64(end), u64(data[i].bytes.length), u64(data[i].full)]);
		body.push(data[i].bytes);
		end += data[i].bytes.length;
	}
	const ktx = Buffer.concat([head, ...index, about, more, ...body]);
	const top = Buffer.from(file.subarray(0, at));
	top.writeUInt32LE(top.readUInt32LE(16) & ~0x800000, 16); // no mipmaps
	top.writeUInt32LE(0, 44);
	if (had > 1) lighter += 1;
	top.writeUInt32LE(ktx.length + 4, 52);
	return Buffer.concat([top, ktx]);
}

let lighter = 0; // pictures that lost their copies
async function pack(name) {
	const path = join(folder, `${name}.pck`);
	if (!existsSync(path)) return console.log(`${name}: not there`);
	const b = readFileSync(path);
	if (read()[print(b)]) return console.log(`${name.padEnd(18)} is done already`);
	lighter = 0;
	if (b.toString('latin1', 0, 4) !== 'GDPC' || b.readUInt32LE(4) < 3) throw new Error(`${name}: another kind of pack`);
	const base = Number(b.readBigUInt64LE(24));
	let p = Number(b.readBigUInt64LE(32));
	const n = b.readUInt32LE(p);
	p += 4;
	const files = [];
	for (let i = 0; i < n; i++) {
		const l = b.readUInt32LE(p);
		const title = b.subarray(p, p + 4 + l);
		p += 4 + l;
		const from = base + Number(b.readBigUInt64LE(p));
		files.push({ title, was: b.subarray(from, from + Number(b.readBigUInt64LE(p + 8))), flags: b.subarray(p + 32, p + 36) });
		p += 36;
	}
	const queue = [...files];
	const line = async () => {
		for (let f; (f = queue.shift()); ) f.now = await texture(f.was);
	};
	await Promise.all(Array.from({ length: AT_ONCE }, line));
	const out = [Buffer.from(b.subarray(0, base))];
	const list = [u32(n)];
	let at = 0;
	for (const f of files) {
		list.push(f.title, u64(at), u64(f.now.length), createHash('md5').update(f.now).digest(), f.flags);
		const gap = pad(f.now.length, 32);
		out.push(f.now, gap);
		at += f.now.length + gap.length;
	}
	out[0].writeBigUInt64LE(BigInt(base + at), 32);
	const all = Buffer.concat([...out, ...list]);
	const done = (bytes) => writeFileSync(BOOK, JSON.stringify({ ...read(), [print(bytes)]: name }, null, '\t') + '\n');
	if (all.length > b.length * 0.995) { // nothing to gain: it stays as it is, or everybody who has it would download it again
		done(b);
		return console.log(`${name.padEnd(18)} stays as it is, ${(b.length / 1e6).toFixed(1)} MB`);
	}
	writeFileSync(`${path}.new`, all);
	renameSync(`${path}.new`, path);
	done(all);
	console.log(`${name.padEnd(18)} ${(b.length / 1e6).toFixed(1)} -> ${(all.length / 1e6).toFixed(1)} MB${lighter ? `, ${lighter} pictures without mipmaps` : ''}`);
}

for (const name of packs) await pack(name);
