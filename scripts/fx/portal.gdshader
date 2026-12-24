shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The dagger yeti's portal. Flat colours and an ink line, like the other effects. UV: -1 .. 1 over the whole square.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.02, 0.02, 0.09);
uniform vec3 night : source_color = vec3(0.05, 0.03, 0.16);
uniform vec3 violet : source_color = vec3(0.21, 0.13, 0.52);
uniform vec3 blue : source_color = vec3(0.27, 0.36, 0.90);
uniform vec3 pale : source_color = vec3(0.58, 0.74, 1.0);
uniform vec3 hot : source_color = vec3(0.94, 0.97, 1.0);
uniform float t = 0.0;
uniform float open = 1.0;          // 0 = shut, 1 = open
uniform float flare = 0.0;         // 1 = somebody is about to come out
uniform float seed = 0.0;
uniform float fade = 1.0;          // 0 = not there, 1 = there
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453); }
void fragment() {
	vec2 p = UV; float r = length(p); float a = atan(p.y, p.x) / TAU; float grow = max(open, 0.001);
	// an uneven, slowly turning outline
	float wob = 0.050 * sin(a * TAU * 3.0 + t * 1.7 + seed * 9.0) + 0.034 * sin(a * TAU * 5.0 - t * 2.9 + seed * 4.0) + 0.020 * sin(a * TAU * 8.0 + t * 4.1);
	float R = (0.66 + wob) * grow; float aa = max(fwidth(r), 0.002) * 1.2;
	// the rim: brush strokes that run round it, wide on one side and thin on the other
	float turn = a - t * 0.22; float wide = (0.115 + 0.085 * sin(a * TAU + t * 0.9 + seed * 6.0) + 0.05 * flare) * grow; float k = (r - R) / max(wide, 0.001);
	vec3 n = texture(strip, vec2(turn * 1.0 + seed, 0.5 + 0.30 * k + 0.12 * sin(a * TAU * 2.0))).rgb;
	float rag = (n.g - 0.5) * 0.55; float rim = smoothstep(-0.55 - aa / wide, -0.55 + aa / wide, k + rag * 0.4) * (1.0 - smoothstep(0.62 - aa / wide, 0.62 + aa / wide, k + rag));
	float inside = 1.0 - smoothstep(R - aa, R + aa, r + 0.30 * wide);
	// the night in there: violet at the edge, stars drawn toward the middle
	float deep = clamp(r / max(R, 0.001), 0.0, 1.0); vec3 c = mix(night * 0.5, night, step(0.45, deep)); c = mix(c, violet * 0.75, step(0.80, deep + (n.r - 0.5) * 0.20));
	for (int i = 0; i < 2; i++) {
		float f = float(i); float fall = fract(t * (0.10 + 0.06 * f) + f * 0.5); vec2 q = p / max(R, 0.001) * (0.55 + 0.75 * fall) * (7.0 + 5.0 * f); q = mat2(vec2(cos(t * 0.25 + f), sin(t * 0.25 + f)), vec2(-sin(t * 0.25 + f), cos(t * 0.25 + f))) * q;
		vec2 cell = floor(q); vec2 in_ = fract(q) - 0.5 - (vec2(hash(cell), hash(cell + 7.3)) - 0.5) * 0.7; float star = step(0.62, hash(cell + 3.1 + f)) * step(length(in_), 0.055 + 0.05 * hash(cell + 9.9)); c = mix(c, hot, star * sin(fall * PI) * step(deep, 0.86));
	}
	float e = 0.52 - 0.42 * abs(k) + (n.r - 0.5) * 1.0 + 0.55 * flare; vec3 rc = mix(violet, blue, step(0.20, e)); rc = mix(rc, pale, step(0.52, e)); rc = mix(rc, hot, step(0.80, e));
	float line = smoothstep(-0.80 - aa / wide, -0.80 + aa / wide, k) * (1.0 - smoothstep(0.86 - aa / wide, 0.86 + aa / wide, k + rag * 0.9)); float shape = max(inside, line);
	c = mix(c, ink, line * (1.0 - inside * step(k, -0.80))); c = mix(c, rc, rim);
	float glow = exp(-pow(max(r - R, 0.0) / (0.20 * grow + 0.01), 2.0)) * 0.42 * grow * (0.8 + 0.6 * flare) * (1.0 - smoothstep(0.86, 1.0, r));
	COLOR = (vec4(blue * glow, glow * 0.75) * (1.0 - shape) + vec4(c * shape, shape)) * fade;
}
