shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// All the light that surrounds the golem's beam (golem_beam.gd): Lofi's own swipe (slash.gdshader), because that looks like fire.
// White where it is being drawn, green behind that, burning out to a black tail full of holes, its edges licking back in points. What is drawn stays where it was drawn, only the
// head runs on: that is what makes it fire.
// A ribbon: UV.x = 0 .. 1 from its beginning to its end. The ring round the beginning of the blast: UV.x = 0 .. 1 once round, two swipes chase each other on it.
// UV.y: across, 0 = where its flames trail to, 1 = past its bright edge.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float now = 0.0;           // seconds: since this ribbon began, or the ring's own clock
uniform float far = 5.0;           // metres: how long it is
uniform float life = 0.36;         // seconds until a bit of a ribbon is burnt out
uniform float seed = 0.0;
uniform float dark = 0.0;          // less light in it
uniform float ring = 0.0;          // 1 = the ring
uniform float there = 1.0;         // 0 .. 1 while the ring closes
uniform float gone = 0.0;          // 0 .. 1 while it burns out
const float RIM = 0.72;
const float RUNS = 0.233;          // seconds until the head of a ribbon has run through
const float WHEEL = 0.917;         // turns of the ring in a second
float hash(float n) { return fract(sin(n * 91.345 + seed * 47.0) * 47453.5453); }
float lick(float x, float k) { float c = floor(x * k); float f = fract(x * k); return pow(f, 2.4) * (0.35 + 0.65 * hash(c + k)); }
// one swipe: X metres along (where it was drawn), u = 0 at its beginning .. 1 at its head, v across, old = 0 just drawn .. 1 burnt out -> x = how hot, y = how much of it is there
vec2 swipe(float X, float u, float v, float old, float full_, vec3 n, vec3 m, float av) {
	if (u <= 0.0 || u >= 1.0 || old <= 0.0 || old >= 1.0) { return vec2(0.0); }
	float full = pow(u, 0.62) * pow(1.0 - old, 0.40) * smoothstep(0.0, 0.20, 1.0 - u) * full_;
	float bent = X + (n.g - 0.47) * 0.55;                                                  // fewer, larger and less even points than on a sword's swipe, or it looks like leaves
	float in_ = lick(bent + (v - RIM) * 0.70, 1.25) * 0.52 + lick(bent + (v - RIM) * 0.60 + 0.4, 2.9) * 0.14; float out_ = lick(bent - (v - RIM) * 0.9, 1.1) * 0.62 + lick(bent + 0.7, 2.6) * 0.14 + 0.16;
	float vin = RIM - (RIM - 0.03) * full * (1.0 - in_); float vout = RIM + (0.98 - RIM) * clamp(full * 1.7, 0.0, 1.0) * (1.0 - (0.62 - out_ * 0.62) * (0.55 + 0.45 * old));
	float hole = n.b * 0.62 + m.b * 0.38 - (old * 1.32 + (1.0 - u) * 0.34 - 0.40);
	float shape = smoothstep(vin - av, vin + av, v) * (1.0 - smoothstep(vout - av, vout + av, v)) * smoothstep(0.0, 0.03, hole) * step(vin, vout);
	float across = clamp(v < RIM ? (v - vin) / max(RIM - vin, 0.03) : (vout - v) / max(vout - RIM, 0.02), 0.0, 1.0);
	float e = (0.16 + 0.88 * u) * (1.08 - 1.02 * old) - 0.34 * (1.0 - across) * (1.0 - across) + (n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42;
	return vec2(min(e, 0.10 + hole * 3.2), shape);
}
vec3 tones(float e) {
	float ae = 0.022; vec3 c = ink; c = mix(c, deep, smoothstep(0.22 - ae, 0.22 + ae, e)); c = mix(c, mid, smoothstep(0.40 - ae, 0.40 + ae, e)); c = mix(c, pale, smoothstep(0.66 - ae, 0.66 + ae, e));
	return mix(c, hot, smoothstep(0.86 - ae, 0.86 + ae, e));
}
void fragment() {
	float v = UV.y; float av = clamp(fwidth(v) * 1.1, 0.006, 0.12); vec4 o = vec4(0.0);
	if (ring < 0.5) {
		float x = UV.x; float head = pow(clamp(now / RUNS, 0.001, 1.0), 0.8); float old = (now - RUNS * pow(x, 1.25)) / life; float X = x * far + seed * 17.0; float o_ = clamp(old, 0.0, 1.0);
		vec3 n = texture(strip, vec2(X * 0.36 - o_ * 0.12, v * 0.66 + seed)).rgb; vec3 m = texture(strip, vec2(X * 0.60 - o_ * 0.18 + 0.31, v * 0.86 + 0.37)).rgb;
		vec2 f = swipe(X, x / head, v, old, 1.0, n, m, av); o = vec4(tones(f.x - dark) * f.y, f.y);
	} else {
		for (int i = 0; i < 2; i++) {                                                          // the dark one first, the light one over it
			float light = float(i); float span = mix(0.622, 0.628, light); float back = fract(now * WHEEL + (1.0 - light) * 0.494 - UV.x + 8.0) / span;
			if (back >= 1.0) { continue; }
			float X = (now * WHEEL + 8.0 - back * span) * far + light * 3.7; float old = back * 0.64 + 0.02 + gone * 1.1; float o_ = clamp(old, 0.0, 1.0); float v_ = (v - 0.5) * mix(1.16, 1.0, light) + 0.5;
			vec3 n = texture(strip, vec2(X * 0.36 - o_ * 0.12, v_ * 0.66 + seed + light * 0.4)).rgb; vec3 m = texture(strip, vec2(X * 0.60 - o_ * 0.18 + 0.31, v_ * 0.86 + 0.37 + light * 0.2)).rgb;
			vec2 f = swipe(X, 1.0 - back, v_, old, there, n, m, av); o = o * (1.0 - f.y) + vec4(tones(f.x - dark - (1.0 - light) * 0.20) * f.y, f.y);
		}
	}
	COLOR = o;
}
