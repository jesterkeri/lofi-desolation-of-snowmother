shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Where Lofi's tornado stands, seen from above (tornado_show.gd): a flat patch of green light, a few bold strokes of white light that race round its foot, and dark ones round those.
// UV: metres from its middle.
#include "tornado.gdshaderinc"
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);

// how deep inside one stroke of the ring we are: minus = beside it
float stroke(float r, float th, float at, float wide, float share, float pace, float luck) {
	float f = 1.0 - fract(th / TAU + t * pace + luck);                              // 0 at its tail, 1 at its head; it covers this share of the ring
	f = f / share;
	if (f >= 1.0) { return -9.0; }
	float w = wide * pow(f, 0.85) * pow(1.0 - f, 0.40) * 1.75;
	float q = r - at - 0.07 * (f - 0.5) - 0.03 * sin(th * 2.0 + luck * 5.0);
	return w * (1.0 - 0.55 * lick(f * share * 9.0 + luck * 7.0, 1.0) * step(0.0, q)) - abs(q);
}

void fragment() {
	float r = length(UV) / (0.30 + 0.70 * grown) / (1.0 + 0.45 * gone);
	if (r > 1.75) { discard; }
	float th = atan(UV.y, UV.x);
	float there = step(0.01, t) * (1.0 - gone);
	vec3 n = texture(strip, vec2(th / TAU * 2.0 + t * 0.35, 0.35)).rgb;
	// its light on the ground: a flat patch with a torn edge
	float edge = 1.18 + (n.r - 0.5) * 0.6 - r; float ad = max(fwidth(edge), 0.005);
	float a1 = smoothstep(-ad, ad, edge) * 0.50 * there;
	vec4 col = vec4(mix(deep, mid, 0.25) * a1, a1);
	float ink_ = max(stroke(r, th, 1.20, 0.095, 0.44, 0.95, 0.30), max(stroke(r, th, 1.05, 0.070, 0.36, 1.25, 0.82), stroke(r, th, 0.52, 0.090, 0.55, 1.70, 0.45))) - (1.0 - there) * 0.1;
	float aa = max(fwidth(r), 0.002);
	float d = smoothstep(-aa, aa, ink_); col = col * (1.0 - d) + vec4(ink * d, d);
	float light = max(stroke(r, th, 0.86, 0.105, 0.58, 1.45, 0.10), max(stroke(r, th, 0.68, 0.060, 0.42, 1.85, 0.62), stroke(r, th, 1.02, 0.040, 0.34, 1.70, 0.80))) - (1.0 - there) * 0.12;
	float l1 = smoothstep(-0.024 - aa, -0.024 + aa, light); col = col * (1.0 - l1) + vec4(ink * l1, l1);
	float l2 = smoothstep(-aa, aa, light); vec3 c = mix(mid, hot, smoothstep(0.020 - aa, 0.020 + aa, light));
	col = col * (1.0 - l2) + vec4(c * l2, l2);
	COLOR = col;
}
