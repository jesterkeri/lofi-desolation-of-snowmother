// The shape of Lofi's tornado (tornado_show.gd), drawn flat like a picture in a comic: a thick foot, a wide mouth, all of it leaning, swaying and
// beating. Its strokes lie across it, up to the right, and climb like the stripes of a barber's pole. Everything is measured in metres on the drawing:
// right, and up. k = how high up (share of its height), s = where across it (-1 = its left wall, 1 = its right one).
uniform float px = 186.0;
uniform float t = 0.0;                     // seconds since it rose
uniform float tall = 4.4;
uniform float grown = 1.0;                 // 0 .. 1: how far it has come out of the ground
uniform float gone = 0.0;                  // 0 .. 1: it flies apart
uniform float lean = 0.3;                  // how far its mouth hangs over to the right
const float CLIMB = 1.15;                  // times a second a stroke climbs from its foot to its mouth
const float FROM = -0.10;                  // ... from here
const float WAY = 1.10;                    // ... so far

float hash(float n) { return fract(sin(n * 91.345 + 4.7) * 47453.5453); }
// a row of points like those of his blade's fire (slash.gdshader): they rise slowly and break off
float lick(float x, float k) { float c = floor(x * k); float f = fract(x * k); return pow(f, 2.0) * (0.35 + 0.65 * hash(c + k)); }
float fold(float v) { return abs(fract(v * 0.5) * 2.0 - 1.0); }

float wall(float k) {                      // half as wide as it is there; its weight beats up through it
	k = max(k, 0.0);
	return (0.36 + 0.32 * exp(-k * 12.0) + 1.95 * pow(k, 1.7)) * (1.0 + 0.05 * sin(t * 12.0 - k * 9.0)) * mix(0.45, 1.0, grown) * (1.0 + 0.35 * gone);
}
float middle(float k) {
	k = max(k, 0.0);
	return lean * pow(k, 1.3) + (0.20 * sin(t * 2.9 + k * 3.2) + 0.09 * sin(t * 6.3 - k * 5.0)) * k;
}
// how much higher a stroke is here than where it began at the left wall
float slant(float s, float k0) {
	float u = clamp((s + 1.2) / 2.4, 0.0, 1.2);
	return mix(0.27, 0.17, clamp(k0, 0.0, 1.0)) * pow(u, 1.4);
}
vec2 place(float s, float k, float up) {   // -> the drawing, px
	return vec2(middle(k) + s * wall(k), -(k * tall * 0.94 * grown + up)) * px;
}
