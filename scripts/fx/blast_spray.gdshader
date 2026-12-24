shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The tongues of fire that shoot out of the slam (blast.gd): each is a strip from its root to its point. The fire runs along it and leaves the root behind.
// UV.x: along it, UV.y: across. COLOR: r = its own luck, g = how late it starts (0.25 s), b = how long it lives (1 s).
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float t = 0.0;
varying flat vec4 own;
void vertex() { own = COLOR; }
void fragment() {
	float age = (t - own.g * 0.25) / max(own.b, 0.02);
	if (age <= 0.0 || age >= 1.0) { discard; }
	float x = UV.x; float v = UV.y * 2.0 - 1.0; float d; float shape; float e; vec3 n;
	float tip = 1.0 - pow(1.0 - clamp(age / 0.45, 0.0, 1.0), 2.6); float tail = pow(clamp((age - 0.10) / 0.90, 0.0, 1.0), 0.72) * 0.96;
	float s = (x - tail) / max(tip - tail, 0.001);
	if (s <= 0.0 || s >= 1.0) { discard; }
	n = texture(strip, vec2(x * 0.40 - t * 1.3 + own.r * 7.0, v * 0.16 + own.r * 3.0)).rgb;
	float w = pow(s, mix(0.30, 0.75, age)) * pow(1.0 - s, 0.95) * 1.62;
	w *= pow(1.0 - age, 0.95) * 1.1 * (0.78 + 0.5 * (n.g - 0.2) * (0.4 + 0.6 * s));
	d = abs(v) / max(w, 0.001);
	float aa = clamp(fwidth(d) * 1.1, 0.02, 0.30);
	shape = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, d);
	e = 0.74 - 0.42 * d - 0.50 * age + 0.50 * (1.0 - s) * (1.0 - smoothstep(0.05, 0.40, age)) + (n.r - 0.52) * 0.85;
	float ae = max(fwidth(e), 0.02);
	vec3 c = ink;
	c = mix(c, deep, smoothstep(0.18 - ae, 0.18 + ae, e)); c = mix(c, mid, smoothstep(0.38 - ae, 0.38 + ae, e));
	c = mix(c, pale, smoothstep(0.68 - ae, 0.68 + ae, e)); c = mix(c, hot, smoothstep(0.88 - ae, 0.88 + ae, e));
	COLOR = vec4(c * shape, shape);
}
