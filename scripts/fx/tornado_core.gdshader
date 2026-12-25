shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The light inside Lofi's tornado: one flat shape with an ink line round it that one sees in the gaps between the dark strokes. The fire of his blade, cut out hard in the same five
// colours: it lies along the strokes, climbs with them and races round.
// UV: across it (0 .. 1) and up it (0 = its foot).
#include "tornado.gdshaderinc"
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
varying vec2 at;

void vertex() {
	float s = UV.x * 2.0 - 1.0; float k = UV.y * 0.86 + 0.08 * UV.y * (s * 0.5 + 0.5);
	at = vec2(s, k);
	VERTEX = place(s * 0.90, k, gone * 0.4 * k - (1.0 - s * s) * 0.18 * (1.0 - smoothstep(0.0, 0.20, k)));      // (its foot is round)
}

void fragment() {
	float s = at.x; float k = at.y; float r = wall(k);
	float k0 = k - slant(s, k);                                                    // the stroke through here began at this height
	float climb = k0 - t * CLIMB * WAY;
	float n = texture(strip, vec2(s * r * 0.15 - t * 1.35, fold(climb * 3.4))).r; float m = texture(strip, vec2(s * r * 0.24 + 0.4 - t * 1.90, fold(climb * 5.6 + 0.7))).g;
	float there = smoothstep(0.0, 0.08, t) * (1.0 - gone);
	float side = (1.0 - abs(s)) * r; float topp = UV.y > 0.5 ? (1.0 - UV.y) * tall : 9.0; float foot = (UV.y * tall + 0.02) / 0.10;
	float torn = lick(climb * tall + 3.0 * step(0.0, s), 1.25) * 1.5 + lick(climb * tall + 0.5, 3.1) * 0.6;      // its walls are torn along the strokes and climb with them
	float rim = min(side / 0.24 - torn, topp / 0.40 - 0.9 * lick(s * r - t * 6.0, 1.6));      // how far inside we are
	rim = min(rim, foot);
	float e = 0.41 + 0.22 * min(side / 0.6, 1.0) + (n - 0.5) * 1.10 + (m - 0.5) * 0.46 - 0.10 * smoothstep(0.70, 0.95, UV.y);
	float ae = max(fwidth(e) * 0.8, 0.008); float ar = max(fwidth(rim) * 0.8, 0.01);
	vec3 c = mix(ink, deep, smoothstep(0.26 - ae, 0.26 + ae, e));
	c = mix(c, mid, smoothstep(0.40 - ae, 0.40 + ae, e));
	c = mix(c, pale, smoothstep(0.64 - ae, 0.64 + ae, e));
	c = mix(c, hot, smoothstep(0.80 - ae, 0.80 + ae, e));
	c = mix(ink, c, smoothstep(0.16 - ar, 0.16 + ar, rim));                       // its ink line
	float shape = smoothstep(-ar, ar, rim) * step(0.01, there) * step(gone, 0.55);
	COLOR = vec4(c * shape, shape);
}
