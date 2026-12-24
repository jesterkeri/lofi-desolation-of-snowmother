shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The wave a charging mammoth pushes ahead of it: dust and fire that tear
// open at its head and lick back along both its sides. Painted like Lofi's blade (slash.gdshader), flat colours and sharp points, but in its own
// colours and much bigger. The mesh goes with it (charge_wave.gd); the flames stay behind in the world, so they run back along it as fast as it runs.
// UV.x: metres from the nose along the wave, UV.y: across it (0 = up at its body, 1 = outside, on the ground).
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.11, 0.06, 0.04);
uniform vec3 deep : source_color = vec3(0.45, 0.23, 0.10);
uniform vec3 mid : source_color = vec3(0.90, 0.60, 0.28);
uniform vec3 pale : source_color = vec3(1.0, 0.89, 0.66);
uniform vec3 hot : source_color = vec3(1.0, 0.99, 0.94);
uniform float ran = 0.0;           // metres it has run
uniform float power = 0.0;         // 0 .. 1: how much of it is there
uniform float all = 9.0;           // metres from the nose to the end
uniform float seed = 0.0;
uniform float rim = 0.60;
float hash(float n) { return fract(sin(n * 91.345 + seed * 47.0) * 47453.5453); }
float lick(float x, float k) { float c = floor(x * k); float f = fract(x * k); return pow(f, 2.2) * (0.35 + 0.65 * hash(c + k)); }
void fragment() {
	float v = UV.y; float s = UV.x / (all * (0.30 + 0.70 * power));
	if (s >= 1.0 || power <= 0.01) { discard; }
	float t = 1.0 - s; float x = ran - UV.x + seed * 3.0; float age = s * 0.90;
	vec3 n = texture(strip, vec2(x * 0.17, v * 0.62 + seed)).rgb;
	vec3 m = texture(strip, vec2(x * 0.29 + 0.31, v * 0.84 + 0.37)).rgb;
	float full = pow(t, 0.50) * pow(1.0 - age, 0.30) * (0.35 + 0.65 * power);
	float sweep = x + (v - rim) * 1.0;
	float in_ = lick(sweep, 0.85) * 0.42 + lick(sweep + 0.4, 1.9) * 0.16; float out_ = lick(x - (v - rim) * 1.2, 1.05) * 0.62 + lick(x + 0.7, 2.4) * 0.30;
	float vin = rim - (rim - 0.02) * full * (1.0 - in_);
	float vout = rim + (0.99 - rim) * clamp(full * 1.7, 0.0, 1.0) * (1.0 - (0.62 - out_ * 0.62) * (0.45 + 0.55 * age));
	float aa = max(fwidth(v) * 1.2, 0.005);
	float shape = smoothstep(vin - aa, vin + aa, v) * (1.0 - smoothstep(vout - aa, vout + aa, v));
	float hole = n.b * 0.62 + m.b * 0.38 - (age * 1.12 + s * 0.16 - 0.36);
	float ah = max(fwidth(hole) * 1.2, 0.01);
	shape *= smoothstep(0.0, ah, hole);
	float across = clamp(v < rim ? (v - vin) / max(rim - vin, 0.03) : (vout - v) / max(vout - rim, 0.02), 0.0, 1.0);
	float e = (0.20 + 0.92 * t * t) * (1.05 - 0.75 * age) - 0.30 * (1.0 - across) * (1.0 - across) + (n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42;
	e = min(e, 0.10 + hole * 3.2);
	float ae = max(fwidth(e) * 1.1, 0.012);
	vec3 c = ink;
	c = mix(c, deep, smoothstep(0.20 - ae, 0.20 + ae, e));
	c = mix(c, mid, smoothstep(0.40 - ae, 0.40 + ae, e));
	c = mix(c, pale, smoothstep(0.68 - ae, 0.68 + ae, e));
	c = mix(c, hot, smoothstep(0.90 - ae, 0.90 + ae, e));
	// a light around it, so that it stands out on snow as well
	float g = exp(-pow((v - 0.55) / 0.42, 2.0) * 2.0) * t * t * power * 0.42;
	vec4 o = vec4(mid * g * 1.1, g * 0.7);
	COLOR = o * (1.0 - shape) + vec4(c * shape, shape);
}
