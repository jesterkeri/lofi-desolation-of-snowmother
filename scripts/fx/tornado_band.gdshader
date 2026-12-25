shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The big dark strokes of Lofi's tornado: flat, clean shapes from strokes.png that lie across it, up to the
// right, and climb from its foot to its mouth, growing as it grows. Up there they fly off. They are its weight; the light of his blade (tornado_cut.gdshader) whips over them.
// UV: along it (1 = its tongues) and across it (0 = above). COLOR: r = how far ahead of the first one it is (share of the way up), g = its luck.
#include "tornado.gdshaderinc"
uniform sampler2D strokes : repeat_disable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
varying flat vec2 own;                     // which stroke, its luck

void vertex() {
	float run = t * CLIMB + COLOR.r + 3.0; float p = fract(run); float lap = floor(run); float luck = hash(lap * 7.3 + COLOR.g * 57.0); float more = hash(luck * 9.0 + 2.0);
	float k0 = FROM + WAY * p; float u = UV.x; float r0 = wall(k0 + 0.12);
	float s = mix(-1.16 - 0.24 * luck, 0.98 + 0.30 * more, u) + 0.16 * (p - 0.5);
	float k = k0 + slant(s, k0) * (0.86 + 0.36 * more);                           // no two at the same slant
	float w = 0.20 + (0.30 + 0.30 * luck * luck) * r0;
	w *= smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.90, 1.0, p)) * (1.0 - 0.9 * gone);
	w *= smoothstep(0.0, 0.22, t + 0.16 - 0.24 * p);                              // as it rises: from its foot up
	float hook = max(-s - 0.95, 0.0); float fling = max(s - 0.92, 0.0);
	own = vec2(floor(luck * 3.999), luck);
	VERTEX = place(s, k, (hook * hook * 1.6 * more + fling * fling * 0.7) * wall(k) + gone * 0.4 * k + (0.5 - UV.y) * w);
}

void fragment() {
	float at = own.x + clamp(UV.y, 0.02, 0.98);
	float d = texture(strokes, vec2(UV.x, at / 4.0)).r;
	float aa = clamp(fwidth(d) * 0.75, 0.008, 0.2);
	float shape = smoothstep(0.5 - aa, 0.5 + aa, d) * (1.0 - smoothstep(0.12, 0.30, fwidth(UV.y)));      // (too thin to draw: a dotted hair)
	// one lighter leaf along its upper half, and a thin light on its upper edge, both pointed at their ends: nothing else
	float above = texture(strokes, vec2(UV.x, max(at - 0.10, own.x + 0.02) / 4.0)).r; float below = texture(strokes, vec2(UV.x, min(at + 0.05, own.x + 0.98) / 4.0)).r;
	float ends = smoothstep(0.06, 0.34, UV.x) * (1.0 - smoothstep(0.42, 0.84, UV.x));
	float sheen = min(d - 0.60, 0.80 - above) - 0.30 * (1.0 - ends);
	float al = clamp(fwidth(sheen) * 0.75, 0.005, 0.2);
	vec3 c = mix(ink, deep, smoothstep(-al, al, sheen));
	float edge = (1.0 - smoothstep(-aa, aa, d - 0.5 - 0.075 * ends)) * step(d + 0.02, below) * step(UV.y, 0.5) * step(0.05, ends);
	c = mix(c, mid, edge);
	COLOR = vec4(c * shape, shape);
}
