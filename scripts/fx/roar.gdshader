shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The mammoth's roar: rings of torn air that run out from its head (mammoth_fx.gd). UV: metres from the mouth, x along the way it looks (on the screen).
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 deep : source_color = vec3(0.45, 0.23, 0.10);
uniform vec3 mid : source_color = vec3(0.90, 0.60, 0.28);
uniform vec3 pale : source_color = vec3(1.0, 0.89, 0.66);
uniform vec3 hot : source_color = vec3(1.0, 0.99, 0.94);
uniform float t = 0.0;             // seconds
uniform float life = 1.5;
uniform float far = 6.0;           // metres
uniform float seed = 0.0;
void fragment() {
	float r = length(UV); float a = atan(UV.y, UV.x);
	if (r > far || t >= life) { discard; }
	float cone = smoothstep(1.55, 0.55, abs(a));                 // mostly the way it looks
	vec3 n = texture(strip, vec2(a * 0.55 + seed, r * 0.10 - t * 0.35)).rgb;
	float best = 0.0; float heat = 0.0;
	for (int i = 0; i < 5; i++) {                                 // one ring after the other
		float born = float(i) * 0.20; float age = (t - born) / 0.75;
		if (age <= 0.0 || age >= 1.0) { continue; }
		float edge = 0.5 + (far - 0.5) * (1.0 - pow(1.0 - age, 2.0)) + (n.g - 0.5) * 0.55;
		float wide = mix(0.34, 0.10, age) * (0.4 + 1.2 * n.b);
		float d = 1.0 - abs(r - edge) / max(wide, 0.01);
		float torn = smoothstep(0.30 + age * 0.45, 0.36 + age * 0.45, n.r + cone * 0.25);
		float k = clamp(d * 4.0, 0.0, 1.0) * torn * cone;
		if (k > best) { best = k; heat = 1.0 - age; }
	}
	vec3 c = mix(deep, mid, smoothstep(0.10, 0.20, heat)); c = mix(c, pale, smoothstep(0.40, 0.50, heat)); c = mix(c, hot, smoothstep(0.75, 0.85, heat));
	best *= 0.85 * smoothstep(0.35, 0.8, r);
	COLOR = vec4(c * best, best);
}
