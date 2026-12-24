shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The aura round the dagger yeti's portal: wisps that lick outward from the rim and drift round it, in a few flat
// tones over a soft glow. It covers what is behind it, so one sees it on bright snow as well as at night. UV: -1 .. 1, `wide` times the portal's own square.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 violet : source_color = vec3(0.33, 0.20, 0.86);
uniform vec3 blue : source_color = vec3(0.30, 0.42, 1.0);
uniform vec3 pale : source_color = vec3(0.60, 0.78, 1.0);
uniform float t = 0.0;
uniform float open = 1.0;
uniform float flare = 0.0;
uniform float seed = 0.0;
uniform float wide = 1.7;
uniform float fade = 1.0;
void fragment() {
	vec2 p = UV * wide; float r = length(p); float a = atan(p.y, p.x) / TAU; float grow = max(open, 0.001);
	float wob = 0.050 * sin(a * TAU * 3.0 + t * 1.7 + seed * 9.0) + 0.034 * sin(a * TAU * 5.0 - t * 2.9 + seed * 4.0) + 0.020 * sin(a * TAU * 8.0 + t * 4.1);      // the rim's own outline (portal.gdshader)
	float R = (0.66 + wob) * grow; float d = max(r - R, 0.0);
	float up = 0.5 - 0.5 * p.y / max(r, 0.001);                      // 1 at the top: there the wisps are longest
	float n1 = texture(strip, vec2(a * 2.0 + seed + t * 0.10 + d * 0.35, d * 0.55 - t * 0.42)).r;
	float n2 = texture(strip, vec2(a * 5.0 - seed - t * 0.16 + d * 0.60, d * 0.90 - t * 0.75 + 0.4)).g;
	float beat = 0.5 + 0.5 * sin(t * 5.2 + seed * 6.0);
	// tongues that lean the way it turns, some long, some short
	float w = a * TAU; float q = d / grow;
	float s1 = 0.5 + 0.5 * sin(w * 9.0 + 1.5 * sin(w * 4.0 - t * 1.3 + seed * 5.0) + q * 7.5 - t * 3.1); float s2 = 0.5 + 0.5 * sin(w * 15.0 - 1.2 * sin(w * 3.0 + t * 1.9) + q * 11.0 - t * 5.3 + seed * 8.0);
	float lick = pow(s1, 1.6) * 0.72 + pow(s2, 1.8) * 0.38; float some = 0.55 + 0.75 * n1;
	float reach = (0.13 + 0.36 * lick * some * (0.65 + 0.55 * up) + 0.03 * beat + 0.16 * flare) * grow; float v = 1.0 - d / max(reach, 0.001);
	float e = 0.035; float a0 = smoothstep(-e, e, v); float a1 = smoothstep(0.34 - e, 0.34 + e, v + (n2 - 0.5) * 0.3); float a2 = smoothstep(0.70 - e, 0.70 + e, v + (n1 - 0.5) * 0.35);
	float body = 0.34 * a0 + 0.24 * a1 + 0.22 * a2; vec3 c = mix(violet, blue, a1 * 0.85); c = mix(c, pale, a2 * (0.55 + 0.45 * flare));
	float soft = exp(-d * d / (0.075 * grow + 0.001)) * (0.40 + 0.10 * beat + 0.25 * flare) * grow; float all = body + soft * (1.0 - body);
	all *= (1.0 - smoothstep(0.84, 1.0, length(UV))) * clamp(open * 1.4, 0.0, 1.0);
	c = mix(violet * 0.95, c, clamp(body / max(all, 0.001), 0.0, 1.0));
	COLOR = vec4(c * all, all * 0.92) * fade;
}
