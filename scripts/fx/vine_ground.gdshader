shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The ground where Lofi's vines come up (vine_show.gd): a flat patch of green, as if put on the snow with a broad brush: two greens, a torn edge, a bright rim while it spreads.
// UV: metres from the middle of the patch (x to his right, y ahead of him).
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 deep : source_color = vec3(0.02, 0.34, 0.29);
uniform vec3 soft : source_color = vec3(0.05, 0.49, 0.37);
uniform vec3 pale : source_color = vec3(0.62, 1.0, 0.72);
uniform float t = 0.0;
uniform float ends = 3.0;
uniform float wide = 1.62;         // metres: half the patch
uniform vec2 from = vec2(0.0, -0.8);          // where the sword stands
uniform float seed = 0.0;
void fragment() {
	vec2 p = UV; float r = length(p) / wide; float far = length(p - from);
	if (r > 1.35) { discard; }
	vec3 n = texture(strip, vec2(p.x * 0.17 + p.y * 0.05 + seed, 0.5 + 0.42 * sin(p.y * 1.30 - p.x * 0.45 + seed * 9.0))).rgb; vec3 m = texture(strip, vec2(p.y * 0.23 - p.x * 0.09 + seed * 3.0, 0.5 + 0.42 * sin(p.x * 1.70 + p.y * 0.60 + seed * 5.0))).rgb;
	float lap = (n.r - 0.5) * 0.46 + (m.r - 0.5) * 0.30; float wave = t / 0.34 * 3.4; float edge = min((1.0 - r) * 1.9 + lap, (wave - far) * 2.2 + lap); float left = 1.0 - smoothstep(ends - 0.1, ends + 0.55, t);
	edge -= (1.0 - left) * 2.0; float aa = max(fwidth(edge), 0.01); float solid = smoothstep(-aa, aa, edge);
	vec3 c = mix(deep, soft, smoothstep(0.50, 0.515, n.g * 0.6 + m.r * 0.4 - r * 0.10)); c = mix(c, pale, step(wave - far, 0.55) * step(t, 0.6));
	float s = solid * 0.72; COLOR = vec4(c * s, s);
}
