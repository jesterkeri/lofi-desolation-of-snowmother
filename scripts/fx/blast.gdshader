shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The fire where the slam comes down, seen from its middle outward (blast.gd): flat on the ground as a wide sheet with a glowing crack in it, and once
// more standing up as the white-hot heart. Flat colours, sharp points, like the slash it belongs to.
// UV: metres from the middle, x to the right, y the way he struck.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float t = 0.0;             // seconds since the blade came down
uniform float life = 0.55;
uniform float quick = 0.30;       // seconds until it is all the way out
uniform float flame = 0.13;         // metres: half a flame
uniform float seed = 0.0;
uniform vec3 reach = vec3(1.9, 1.6, 1.2);     // metres: ahead, to the sides, behind
uniform float body_ : hint_range(0.0, 1.0) = 0.40;      // how much of it is solid in the first moments
uniform float heat = 1.0;
uniform float white = 0.30;        // how far out the white goes, a share of the reach
uniform float halo = 0.6;
uniform float dusk = 0.62;         // the darker air around the light
uniform float crack = 1.0;
float hash(float n) { return fract(sin(n * 91.345 + seed * 47.0) * 47453.5453); }
float jag(float y, float k) { float c = floor(y * k); return mix(hash(c + k * 3.0), hash(c + 1.0 + k * 3.0), fract(y * k)) - 0.5; }
// one crack: from the origin, straight up y. How deep inside it we are, in metres (minus = beside it)
float split(vec2 p, float len, float wide, float k) {
	float y = p.y / len; float over = max(max(-y - 0.08, y - 1.0), 0.0) * len;
	float w = wide * (y < 0.0 ? clamp(1.0 + y / 0.08, 0.0, 1.0) : pow(clamp(1.0 - y, 0.0, 1.0), 0.7)) * (0.45 + 1.1 * abs(jag(p.y + 3.0, k * 2.3) + 0.2));
	return w - abs(p.x - (jag(p.y, k) * 0.20 + jag(p.y + 1.7, k * 2.7) * 0.07) * smoothstep(0.0, 0.25, abs(y))) - over;
}
vec2 turned(vec2 p, vec2 o, float a) { p -= o; float s = sin(a); float c = cos(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
// one ring of flames: each shoots from the middle to its own reach and leaves the middle behind. x = how deep inside one we are (0 .. 1), y = how far along
vec2 ring(float a, float r, float far, float n, float age, float go, float wide) {
	float x = fract(a) * n; float c = floor(x); float off = abs(fract(x) - 0.5) * TAU * r / n;       // metres beside its middle line
	float luck = hash(c + n); float edge = far * (0.36 + 0.64 * luck) * go; float tail = edge * pow(clamp((age - 0.06 - 0.14 * hash(c + n * 2.0)) / 0.80, 0.0, 1.0), 0.62);
	float s = (r - tail) / max(edge - tail, 0.001);
	if (s <= 0.0 || s >= 1.0) { return vec2(-1.0, s); }
	float w = wide * (0.6 + 0.6 * hash(c * 3.0 + n)) * mix(1.0, pow(s, 0.55) * 1.35, smoothstep(0.0, 0.25, age)) * pow(1.0 - s, 0.75) * pow(1.0 - age, 1.25) * 1.6;
	return vec2(1.0 - off / max(w, 0.0005), s);
}
void fragment() {
	vec2 p = UV; float r = length(p); float th = atan(p.x, p.y); float c = cos(th); float a = th / TAU + 0.5;
	float far = c > 0.0 ? mix(reach.y, reach.x, c * c) : mix(reach.y, reach.z, c * c);
	if (r > far * 1.55 || (t > life * 1.5 && abs(p.x) > 1.3)) { discard; }        // nothing there: cheap for phones
	float age = clamp(t / life, 0.0, 1.0); float go = 1.0 - pow(1.0 - clamp(t / quick, 0.0, 1.0), 2.8);
	float side = abs(fract(a * 3.0 + seed) * 2.0 - 1.0);
	vec3 n = texture(strip, vec2(r * 0.34 - t * 0.9 + seed, side * 0.9)).rgb;
	vec3 m = texture(strip, vec2(r * 0.62 - t * 1.5 + 0.31, abs(fract(a * 5.0 + seed * 2.0) * 2.0 - 1.0) * 0.8 + 0.1)).rgb;
	float bent = a + seed + (n.g - 0.5) * 0.020 / (0.4 + r);
	vec2 q = ring(bent, r, far, 17.0, age, go, flame); vec2 q2 = ring(bent + 0.021, r, far * 0.92, 27.0, age, go, flame * 0.6); vec2 q3 = ring(bent + 0.043, r, far * 0.66, 9.0, age, go, flame * 1.25);
	if (q2.x > q.x) { q = q2; } if (q3.x > q.x) { q = q3; }
	float body = go * far * body_ * (1.0 - smoothstep(0.15, 0.80, age)) * (0.86 + 0.5 * (m.r - 0.5) + 0.35 * (n.g - 0.5)); float heart = (body - r) / max(body, 0.01);     // the solid middle, gone soon
	float d = max(q.x + (n.b - 0.5) * 0.16, heart * 1.4);
	float aa = clamp(fwidth(d) * 0.9, 0.015, 0.30);
	float shape = smoothstep(0.0, aa, d) * step(age, 0.999) * step(0.0001, t);
	// painted like the slash: white only in the heart of it, for a moment
	float core = exp(-pow(r / max(far * white, 0.01), 2.0)) * (1.0 - smoothstep(0.10, 0.55, age));
	float e = 0.17 + min(d, 0.8) * 0.62 * heat - 0.46 * age + core * 0.80 + (n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42;
	float ae = max(fwidth(e) * 1.1, 0.012);
	vec3 col = ink;
	col = mix(col, deep, smoothstep(0.16 - ae, 0.16 + ae, e));
	col = mix(col, mid, smoothstep(0.38 - ae, 0.38 + ae, e));
	col = mix(col, pale, smoothstep(0.70 - ae, 0.70 + ae, e));
	col = mix(col, hot, smoothstep(0.90 - ae, 0.90 + ae, e));
	// its light on whatever is around it: bright close by, and a darker air around that, or white fire would not show on snow
	float left = pow(1.0 - clamp(t / (life * 1.5), 0.0, 1.0), 1.5) * smoothstep(0.0, 0.02, t); float k = r / far;
	float g = exp(-k * k * 2.6) * halo * left; float shade = exp(-pow(k, 4.0)) * halo * dusk * left;
	vec4 o = vec4(mix(deep * 0.8, mid * 1.15, clamp(g / max(shade, 0.001) * 0.8, 0.0, 1.0)) * max(g, shade) * 0.95, max(g, shade) * 0.86);
	if (crack > 0.0) {
		float len = 1.0 - pow(1.0 - clamp(t / 0.10, 0.0, 1.0), 2.0) + 0.01;
		float f = split(p + vec2(0.0, 0.25), 3.0 * len, 0.060, 3.1);
		f = max(f, split(turned(p, vec2(0.03, 0.30), 0.75), 1.25 * len, 0.032, 4.3)); f = max(f, split(turned(p, vec2(-0.02, 0.05), -1.0), 1.35 * len, 0.036, 3.7));
		f = max(f, split(turned(p, vec2(0.0, 1.05), -0.62), 0.95 * len, 0.026, 5.1)); f = max(f, split(turned(p, vec2(0.0, 1.45), 0.55), 0.8 * len, 0.022, 5.9));
		float ad = max(fwidth(f) * 0.9, 0.004); float cool = clamp(t / 1.05, 0.0, 1.0); float gone = 1.0 - smoothstep(0.80, 1.45, t);
		float w = clamp(f / 0.04, 0.0, 1.0); float h = 1.30 * (1.0 - cool) + w * 0.35 - 0.25 + (n.r - 0.5) * 0.35 * (1.0 - cool);
		vec3 cc = mix(vec3(0.10, 0.17, 0.30), deep, smoothstep(0.10, 0.16, h)); cc = mix(cc, mid, smoothstep(0.26, 0.32, h)); cc = mix(cc, pale, smoothstep(0.52, 0.58, h)); cc = mix(cc, hot, smoothstep(0.74, 0.80, h));
		float rim = smoothstep(-0.018 - ad, -0.018 + ad, f) * gone * 0.8; float in_ = smoothstep(-ad, ad, f) * gone;
		o = o * (1.0 - rim) + vec4(mix(ink, deep, 0.6) * rim, rim); o = o * (1.0 - in_) + vec4(cc * in_, in_);
	}
	COLOR = o * (1.0 - shape) + vec4(col * shape, shape);
}
