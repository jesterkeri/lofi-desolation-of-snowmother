shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The ground that Lofi's tornado has broken (cracks.png, tornado_show.gd): dark cracks with beads of light in them. It stays where it is when the tornado moves on, and goes out.
// UV: 0 .. 1 over four metres.
uniform sampler2D cracks : repeat_disable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float t = 0.0;                     // seconds since it broke
uniform float heat = 1.0;                  // 1 = it stands on it, 0 = gone cold
uniform float left = 1.0;                  // 1 .. 0: it fades

void fragment() {
	vec3 c = texture(cracks, UV).rgb;
	float r = length(UV - 0.5) * 4.0;
	float run = t / 0.22 * 2.0 - r;                             // they shoot outward
	float aa = clamp(fwidth(c.r) * 0.75, 0.02, 0.30);
	float open = smoothstep(0.5 - aa, 0.5 + aa, c.r + min(run, 0.0)) * smoothstep(0.0, 0.05, left);
	float line = open * (0.35 + 0.55 * left);
	// the beads flicker, each piece of crack to a time of its own
	float beat = 0.80 + 0.20 * sin(t * 17.0 + c.b * 60.0) * sin(t * 7.3 + c.b * 31.0);
	float glow = heat * beat;
	float bead = smoothstep(0.5 - aa, 0.5 + aa, c.g + min(run, 0.0) - 0.35 * (1.0 - glow)) * smoothstep(0.02, 0.15, heat);
	float around = smoothstep(0.26 - aa * 0.5, 0.26 + aa * 0.5, c.g) * glow * 0.42 * step(0.0, run);
	vec3 col = mix(ink, deep, heat * 0.5);
	vec4 o = vec4(mid * around * 0.9, around * 0.6);
	o = o * (1.0 - line) + vec4(col * line, line);
	vec3 b = mix(mid, pale, step(0.62, c.g)); b = mix(b, hot, step(0.70, glow) * step(0.57, c.g));
	COLOR = o * (1.0 - bead) + vec4(b * bead, bead);
}
