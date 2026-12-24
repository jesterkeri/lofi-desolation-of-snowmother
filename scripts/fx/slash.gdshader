shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// One stroke of Lofi's blade, drawn like a flame in flat colours: white at the blade, his green behind it, burning
// out to a dark tail with tiny lights in it. Its edges lick backwards in sharp points. The mesh is laid down once; here it only ages.
// UV.x: metres along the stroke, UV.y: across (0 at the guard, 1 past the tip). COLOR.rg: when this bit was drawn.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float now = 0.0;           // seconds since the blow began
uniform float life = 0.34;
uniform float late = 0.0;
uniform float all = 1.0;           // how long the whole stroke is so far, metres
uniform vec2 part = vec2(0.0, 1.0);        // which stretch of it this one covers
uniform float stopped = 0.0;       // 0 .. 1 once the blade has stopped
uniform float seed = 0.0;
uniform float rim = 0.72;
uniform float inner = 0.04;
uniform float heat = 1.0;
uniform float licks = 1.0;
varying float born;
void vertex() { born = (COLOR.r * 65280.0 + COLOR.g * 255.0) / 65535.0 * 2.0; }
float hash(float n) { return fract(sin(n * 91.345 + seed * 47.0) * 47453.5453); }
// a row of flame points that lean back towards the tail
float lick(float x, float k) { float c = floor(x * k); float f = fract(x * k); return pow(f, 2.4) * (0.35 + 0.65 * hash(c + k)); }
void fragment() {
	float v = UV.y; float x = UV.x + seed * 3.0;
	float age = (now - born - late) / life;
	float t = (UV.x / all - part.x) / (part.y - part.x);
	if (age < 0.0 || age >= 1.0 || t < 0.0 || t > 1.0) { discard; }
	vec3 n = texture(strip, vec2(x * 0.36 - age * 0.12, v * 0.66 + seed)).rgb;
	vec3 m = texture(strip, vec2(x * 0.60 - age * 0.18 + 0.31, v * 0.86 + 0.37)).rgb;
	float full = pow(t, 0.62) * pow(1.0 - age, 0.40) * mix(1.0, smoothstep(0.0, 0.30, 1.0 - t + 0.02), stopped);
	float sweep = x + (v - rim) * 0.45;                         // the points are drawn out sideways as well
	float in_ = lick(sweep, 2.3) * 0.34 + lick(sweep + 0.4, 5.1) * 0.13; float out_ = lick(x - (v - rim) * 0.5, 2.9) * 0.62 + lick(x + 0.7, 6.3) * 0.30;
	float vin = rim - (rim - inner) * full * (1.0 - in_ * licks) ;
	float vout = rim + (0.98 - rim) * clamp(full * 1.7, 0.0, 1.0) * (1.0 - (0.62 - out_ * 0.62) * licks * (0.55 + 0.45 * age));
	float aa = max(fwidth(v) * 1.2, 0.005);
	float shape = smoothstep(vin - aa, vin + aa, v) * (1.0 - smoothstep(vout - aa, vout + aa, v));
	float hole = n.b * 0.62 + m.b * 0.38 - (age * 1.32 + (1.0 - t) * 0.34 - 0.40);
	float ah = max(fwidth(hole) * 1.2, 0.01);
	shape *= smoothstep(0.0, ah, hole);
	float across = clamp(v < rim ? (v - vin) / max(rim - vin, 0.03) : (vout - v) / max(vout - rim, 0.02), 0.0, 1.0);
	// how hot: along it, across it, and the flame's own shapes
	float e = (0.16 + 0.88 * t) * (1.08 - 1.02 * age) * heat - 0.34 * (1.0 - across) * (1.0 - across) + (n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42;
	e = min(e, 0.10 + hole * 3.2);                              // dark round every hole
	float ae = max(fwidth(e) * 1.1, 0.012);
	vec3 c = ink;
	float dark = 1.0 - smoothstep(0.20, 0.24, e);
	vec2 cell = floor(vec2(x * 34.0, v * 17.0)); float star = step(0.955, hash(cell.x * 7.1 + cell.y * 13.7)); vec2 p = fract(vec2(x * 34.0, v * 17.0)) - 0.5;
	c = mix(c, pale, star * dark * smoothstep(0.30, 0.18, length(p)));
	c = mix(c, deep, smoothstep(0.22 - ae, 0.22 + ae, e));
	c = mix(c, mid, smoothstep(0.40 - ae, 0.40 + ae, e));
	c = mix(c, pale, smoothstep(0.66 - ae, 0.66 + ae, e));
	c = mix(c, hot, smoothstep(0.86 - ae, 0.86 + ae, e));
	COLOR = vec4(c * shape, shape);
}
