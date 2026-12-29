// Squeezes the engine for the page as hard as Brotli can: index.wasm.br beside index.wasm, 6.9 MB on the line instead of 9.6.
//   node tools/squeeze_wasm.mjs build/web
// It takes about three minutes, and only once: the engine is the same in every export, so a finished one is kept. After it: tools/web/files_json.py.
// The server has to send it with "Content-Encoding: br" (web/make_site.js says so). Where it doesn't, the page takes index.wasm.
import { existsSync, readFileSync, utimesSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import zlib from 'node:zlib';

const from = join(process.argv[2], 'index.wasm');
const to = `${from}.br`;
const plain = readFileSync(from);
const same = () => {
	try {
		return zlib.brotliDecompressSync(readFileSync(to)).equals(plain);
	} catch {
		return false;
	}
};
if (existsSync(to) && same()) {
	const now = new Date();
	utimesSync(to, now, now);
	console.log('index.wasm.br is right as it is');
} else {
	const Z = zlib.constants;
	writeFileSync(to, zlib.brotliCompressSync(plain, { params: { [Z.BROTLI_PARAM_QUALITY]: 11, [Z.BROTLI_PARAM_LGWIN]: 24, [Z.BROTLI_PARAM_SIZE_HINT]: plain.length } }));
	if (!same()) throw new Error('it does not open to the same file');
	console.log(`index.wasm ${(plain.length / 1e6).toFixed(1)} MB -> ${(readFileSync(to).length / 1e6).toFixed(2)} MB`);
}
