// From the big square picture of a Mystic Yeti to a small round one, in the shape of our own faces (web/tools/make_faces.py). Needs the package sharp, unlike lib/yetis.js.
import sharp from 'sharp';

const SIZE = 192; // as one cell of art/ui/faces/faces.png
// All of them are put together from the same layers, so the head is in the same place on every one: this part of the picture, from the left and from the top.
const HEAD = { left: 0.17, top: 0.05, side: 0.71 };

const svg = (inside) => Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${SIZE}" height="${SIZE}">${inside}</svg>`);
const middle = SIZE / 2;
const hole = svg(`<circle cx="${middle}" cy="${middle}" r="${SIZE * 0.445}" fill="#fff"/>`);
// The thin ring of the game's interface (art/ui/hud/kit/ring_thin.png), a little away from the picture, with its dark outer edge.
const ring = svg(`<g fill="none"><circle cx="${middle}" cy="${middle}" r="94.7" stroke="#1c1b1a" stroke-width="1.2" opacity=".45"/><circle cx="${middle}" cy="${middle}" r="93.4" stroke="#6b6153" stroke-width="1.5"/></g>`);

/** @param {Buffer} bytes a PNG or JPEG, whatever its name says */
export async function smallPicture(bytes) {
	const picture = sharp(bytes, { limitInputPixels: 30_000_000 });
	const { width, height, format } = await picture.metadata();
	if (!['png', 'jpeg', 'webp'].includes(format) || width < 200 || Math.abs(width - height) > width * 0.02) throw new Error('not a picture of a yeti');
	const side = Math.round(width * HEAD.side);
	const head = await picture
		.extract({ left: Math.round(width * HEAD.left), top: Math.round(height * HEAD.top), width: side, height: Math.min(side, height - Math.round(height * HEAD.top)) })
		.resize(SIZE, SIZE, { fit: 'cover', kernel: 'lanczos3' })
		.flatten({ background: '#344258' }) // (a see-through one gets the backdrop of our own faces)
		.ensureAlpha()
		.composite([{ input: hole, blend: 'dest-in' }])
		.png()
		.toBuffer();
	return sharp(head).composite([{ input: ring }]).webp({ quality: 84, alphaQuality: 90, effort: 5 }).toBuffer();
}
