shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// One of Lofi's vines (vine_show.gd), drawn flat like everything else in the game: an ink line round it, dark green, a bright line along both edges that breaks off
// here and there, a few strokes of a lighter green. It shoots out white, holds, and slides back into the ground.
// UV.x: how far along it (0 the root, 1 the tip), UV.y: across. COLOR: r = its own luck, g = when it starts (1 s), b = how long it is (10 m), a: 1 the vine, 0.75 a thin
// tendril, 0.5 a thorn (UV.y from its foot to its point), 0.25 the thorn's ink.
uniform vec3 ink : source_color = vec3(0.01, 0.09, 0.11);
uniform vec3 deep : source_color = vec3(0.00, 0.29, 0.25);
uniform vec3 mid : source_color = vec3(0.10, 0.80, 0.45);
uniform vec3 soft : source_color = vec3(0.02, 0.45, 0.33);
uniform vec3 pale : source_color = vec3(0.74, 1.0, 0.78);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float t = 0.0;
uniform float quick = 0.42;
uniform float ends = 3.0;
uniform float sway = 5.0;          // px
uniform float shade = 0.0;         // 1 = only its shadow on the snow
uniform float bite = 0.0;          // 1 = its thorns go in, just now
varying flat vec4 own;
float hash(float n) { return fract(sin(n * 91.345 + 3.7) * 47453.5453); }
void vertex() {
	own = COLOR; float age = max(t - COLOR.g, 0.0); float still = 1.0 - clamp((t - ends) / 0.35, 0.0, 1.0);
	// a wave runs through it from the root to the tip: a big one while it whips out, a soft one as long as it holds
	float wave = UV.x * 6.5 - age * 5.2 + COLOR.r * 20.0; float big = sway * UV.x * (1.0 + 4.2 * exp(-age * 3.4)) * still;
	VERTEX += vec2(cos(wave), sin(wave + 1.1) * 0.75) * big;
}
void fragment() {
	float age = t - own.g; float dry = clamp((t - ends - own.r * 0.15) / 0.50, 0.0, 1.0); float len = own.b * 10.0; float x = UV.x * len;
	if (age <= 0.0 || dry >= 1.0) { discard; }
	float grown = (1.0 - pow(1.0 - clamp(age / quick, 0.0, 1.0), 2.6)) * (1.0 - dry * dry); float left = (grown - UV.x) * len;
	if (left <= 0.0) { discard; }
	float fresh = clamp(1.0 - (age - 0.05 - quick * UV.x) / 0.22, 0.0, 1.0); vec3 c; float a = 1.0;
	if (own.a < 0.6) {
		if (UV.y > clamp(left / 0.12, 0.0, 1.0)) { discard; }
		c = own.a < 0.4 ? ink : mix(soft, pale, step(0.30, UV.y)); c = mix(c, hot, step(0.35, fresh) * step(0.4, own.a));
	} else {
		bool thin = own.a < 0.9; float v = UV.y * 2.0 - 1.0; float knob = 0.5 + 0.5 * sin(x * 6.0 + own.r * 40.0);                        // a little thicker here and thinner there
		float w = (thin ? 1.0 : 0.90 + 0.10 * knob) * pow(clamp(left / (thin ? 0.40 : 0.75), 0.0, 1.0), 0.62); w *= 0.25 + 0.75 * smoothstep(0.0, 0.07, UV.x); float d = abs(v) / max(w, 0.001); float px = clamp(fwidth(d), 0.001, 0.5);
		a = 1.0 - smoothstep(1.0 - px, 1.0, d);
		float line = 1.0 - (thin ? 1.2 : 2.8) * px;                                      // where the ink begins
		c = thin ? soft : deep;
		if (!thin) {
			float cell = x * 1.7 + own.r * 13.0; float f = fract(cell); float luck = hash(floor(cell));                  // strokes of lighter green, pointed at both ends, slanting along it
			float s = abs(f - 0.5) * 2.0; float at = mix(-0.30, 0.26, luck) + (f - 0.5) * 0.40; c = mix(c, soft, step(abs(v - at), 0.24 * (1.0 - s * s)) * step(0.18, luck));
			float gap = step(0.14, abs(fract(x * 0.85 + own.r * 5.0 + (v > 0.0 ? 0.37 : 0.0)) - 0.5) * 2.0);                                            // the bright edge breaks off now and then
			c = mix(c, mid, step(line - 4.0 * px, d) * step(v < 0.0 ? 0.0 : 0.62, hash(floor(x * 0.85 + own.r * 5.0 + (v > 0.0 ? 0.37 : 0.0)) + (v > 0.0 ? 9.0 : 0.0)) + (v < 0.0 ? 1.0 : 0.0)) * gap);
		} else {
			c = mix(c, mid, step(v, -0.1));
		}
		float e = fresh * 1.2 - d * 0.35; c = mix(c, mid, step(0.18, e)); c = mix(c, pale, step(0.42, e)); c = mix(c, hot, step(0.66, e));
		c = mix(c, pale, step(d, 0.62) * bite * 0.65);
		c = mix(c, ink, smoothstep(line - px, line, d));
	}
	c = mix(c, ink, step(0.12, dry) * 0.45);
	COLOR = shade > 0.5 ? vec4(vec3(0.07, 0.106, 0.243) * a * 0.40, a * 0.40) : vec4(c * a, a);
}
