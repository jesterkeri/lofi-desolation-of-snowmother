shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// What flashes where the golem's beam begins (golem_beam.gd; the ball itself is the beginning of the ray and belongs to golem_beam.gdshader): a small star, a large one that stretches towards the enemy,
// then the shot as in an anime: a white flash with black points, one breath later a black one with white points. Towards him all of it stays short: nothing touches him.
// UV: metres on the screen from its middle, x to the side, y ahead.
// And the fire where the beam hits (mode 1 and 2): Lofi's slam (blast.gdshader) that does not stop. Each flame shoots out of the middle, leaves
// it behind and burns out, then another one comes in its place, each in its own time. UV there: metres from the middle, x to the right, y the way the beam goes.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform int mode = 0;              // 1 = the sheet of fire flat on the ground, 2 = the white-hot heart that stands up out of it
uniform float t = 0.0;             // seconds since the shot
uniform float much = 0.0;          // how big the fire is, 1 = as long as the beam simply burns
uniform vec3 reach = vec3(1.9, 1.6, 1.1);     // metres: ahead, to the sides, back
uniform float flame = 0.16;        // metres: half a flame
uniform float body = 0.36;         // how much of it is solid
uniform float white = 0.40;        // how far out the white goes
uniform float heat = 1.0;
uniform float halo = 0.5;
uniform float glow = 0.0;          // light it throws on everything round it
uniform vec3 frame = vec3(0.0);    // the dark frame round the picture (vignette.gdshader: inner, outer, strength). Set = this is the copy that lies over it and gives back what it takes from the light
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float star = 0.0;          // metres: how far the points of the small star reach
uniform float turn = 0.0;
uniform float big = 0.0;           // 0 .. 1: the large one
uniform int flash = 0;             // 1 = the white flash, 2 = the black one
uniform float seed = 0.0;
const float TURN = 6.28318;
float hash(float n) { return fract(sin(n * 91.345 + seed * 13.0) * 47453.5453); }
void lay(inout vec4 o, vec3 c, float a) { o = o * (1.0 - a) + vec4(c * a, a); }
// a flash: n sharp points of very different length, long ahead and to the sides, short towards him -> how deep inside it we are, metres
float points(vec2 p, float n, float core, float f, float shift) {
	float a = atan(p.x, p.y) / TURN + 0.5; float x = a * n + shift; float c = mod(floor(x), n); float u = abs(fract(x) - 0.5) * 2.0; float mid_ = ((c + 0.5 - shift) / n - 0.5) * TURN; float k = cos(mid_);
	float far = 1.55 + 1.15 * max(k, 0.0) + 0.75 * pow(abs(sin(mid_)), 3.0) - 0.98 * max(-k, 0.0); float luck = hash(c * 1.7 + shift * 9.0 + n);
	float ln = max(far * f * (luck < 0.30 ? 1.0 : (luck < 0.64 ? 0.60 : 0.36)) * (0.84 + 0.28 * hash(c + 3.1 + n)), core * 1.15); float low = core * (0.80 + 0.32 * hash(c + 7.7 + n));
	return 1.0 / mix(1.0 / ln, 1.0 / low, u) - length(p);
}
// a star of four long thin points
float four(vec2 q) { q = abs(q); return pow(q.x, 0.31) + pow(q.y, 0.31); }
// the flames of one ring: x = how deep inside one we are (0 .. 1), y = how old that one is
vec2 flames(float a, float r, float far, float n, float wide, float life, float s0) {
	float x = fract(a) * n; float c = floor(x); float off = abs(fract(x) - 0.5) * TURN * r / n; float clock = t / life + hash(c + n * 2.0 + s0); float again = floor(clock); float age = fract(clock);
	float luck = hash(c + n + again * 7.3 + s0); float go = 1.0 - pow(1.0 - clamp(age / 0.42, 0.0, 1.0), 2.8); float tip = far * (0.34 + 0.66 * luck * luck) * go; float tail = tip * pow(clamp((age - 0.10) / 0.90, 0.0, 1.0), 0.62);
	float s = (r - tail) / max(tip - tail, 0.001); if (s <= 0.0 || s >= 1.0) { return vec2(-1.0, age); }
	float w = wide * (0.6 + 0.7 * hash(c * 3.0 + n + again)) * mix(1.0, pow(s, 0.55) * 1.35, smoothstep(0.0, 0.25, age)) * pow(1.0 - s, 0.72) * pow(1.0 - age, 0.95) * 1.7;
	return vec2(1.0 - off / max(w, 0.0005), age);
}
vec4 fire(vec2 p) {
	p /= max(much, 0.001); float r = length(p); float th = atan(p.x, p.y); float c = cos(th); float a = th / TURN + 0.5; float far = c > 0.0 ? mix(reach.y, reach.x, c * c) : mix(reach.y, reach.z, c * c);
	if (r > far * 1.7) { return vec4(0.0); }
	float k = r / far; float g = exp(-k * k * 2.2) * halo * clamp(much, 0.0, 1.0); vec4 o = vec4(mix(deep, mid, 0.55) * g, g * 0.84); vec3 shine = mix(mid, hot, 0.45) * glow * exp(-r * r / (reach.y * reach.y * 0.42)) * clamp(much, 0.0, 1.3);
	if (r > far * 1.05) { return vec4(o.rgb + shine, o.a); }                               // no flame reaches so far: only its light
	float side = abs(fract(a * 3.0 + seed) * 2.0 - 1.0); vec3 n = texture(strip, vec2(r * 0.34 - t * 1.1 + seed, side * 0.9)).rgb; vec3 m = texture(strip, vec2(r * 0.62 - t * 1.8 + 0.31, abs(fract(a * 5.0 + seed * 2.0) * 2.0 - 1.0) * 0.8 + 0.1)).rgb;
	float bent = a + seed + (n.g - 0.5) * 0.034 / (0.35 + r);                            // no flame is straight
	vec2 q = flames(bent, r, far, 15.0, flame, 0.40, 0.0); vec2 q2 = flames(bent + 0.021, r, far * 0.94, 24.0, flame * 0.62, 0.30, 3.0); vec2 q3 = flames(bent + 0.043, r, far * 0.74, 9.0, flame * 1.45, 0.47, 5.0);
	if (q2.x > q.x) { q = q2; } if (q3.x > q.x) { q = q3; }
	float solid = far * body * (0.86 + 0.6 * (m.r - 0.5) + 0.45 * (n.g - 0.5)); float heart = (solid - r) / max(solid, 0.01); float d = max(q.x + (n.b - 0.5) * 0.20, heart * 1.4); float age = heart > 0.0 ? 0.0 : q.y;
	float aa = clamp(fwidth(d) * 0.9, 0.015, 0.30); float shape = smoothstep(0.0, aa, d); float core = exp(-pow(r / max(far * white, 0.01), 2.0));
	float e = 0.17 + min(d, 0.8) * 0.62 * heat - 0.52 * age + core * 0.80 + ((n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42) * (1.0 - 0.75 * smoothstep(0.30, 0.75, core)); float ae = clamp(fwidth(e) * 1.1, 0.012, 0.15);
	vec3 col = ink; col = mix(col, deep, smoothstep(0.16 - ae, 0.16 + ae, e)); col = mix(col, mid, smoothstep(0.38 - ae, 0.38 + ae, e)); col = mix(col, pale, smoothstep(0.70 - ae, 0.70 + ae, e)); col = mix(col, hot, smoothstep(0.90 - ae, 0.90 + ae, e));
	o = o * (1.0 - shape) + vec4(col * shape, shape); o.rgb += shine; return o;
}
void fragment() {
	if (mode > 0) {
		float dim = 0.0; if (frame.z > 0.0) { dim = smoothstep(frame.x, frame.y, length((SCREEN_UV - 0.5) * vec2(2.5, 2.0))) * frame.z; if (dim < 0.012) { discard; } }
		vec4 f = fire(UV); COLOR = frame.z > 0.0 ? vec4(f.rgb * dim, 0.0) : f;
	} else {
	vec2 p = UV; vec4 o = vec4(0.0); float px = max(fwidth(p.x) + fwidth(p.y), 0.001) * 0.6;
	if (star > 0.001) {
		float c = cos(turn); float s = sin(turn); float d = four(vec2(c * p.x - s * p.y, s * p.x + c * p.y) / star); float ad = clamp(fwidth(d), 0.01, 0.2);
		float g = exp(-dot(p, p) / (star * star * 0.16)) * 0.5; lay(o, mid, g); lay(o, ink, 1.0 - smoothstep(1.05 - ad, 1.05 + ad, d)); lay(o, mid, 1.0 - smoothstep(0.98 - ad, 0.98 + ad, d)); lay(o, hot, 1.0 - smoothstep(0.90 - ad, 0.90 + ad, d));
	}
	if (big > 0.001) {
		vec2 q = vec2(p.x / 1.65, p.y / (p.y > 0.0 ? 2.45 : 0.62)) / big; float d = four(q); float ad = clamp(fwidth(d), 0.01, 0.2);
		lay(o, mid, exp(-dot(q, q) * 7.0) * 0.45); lay(o, ink, 1.0 - smoothstep(1.05 - ad, 1.05 + ad, d)); lay(o, mid, 1.0 - smoothstep(0.98 - ad, 0.98 + ad, d)); lay(o, hot, 1.0 - smoothstep(0.90 - ad, 0.90 + ad, d));
	}
	if (flash == 1) {
		lay(o, ink, smoothstep(-px, px, points(p, 26.0, 0.56, 1.00, 0.0))); lay(o, mid, smoothstep(-px, px, points(p, 22.0, 0.47, 0.70, 0.3))); lay(o, hot, smoothstep(-px, px, points(p, 20.0, 0.40, 0.56, 0.6)));
	} else if (flash == 2) {
		lay(o, hot, smoothstep(-px, px, points(p, 26.0, 0.58, 1.06, 0.4))); lay(o, ink, smoothstep(-px, px, points(p, 22.0, 0.48, 0.86, 0.1))); lay(o, deep, smoothstep(-px, px, points(p, 16.0, 0.26, 0.46, 0.7))); lay(o, hot, smoothstep(-px, px, points(p, 13.0, 0.12, 0.26, 0.2)));
	}
	COLOR = o; }
}
