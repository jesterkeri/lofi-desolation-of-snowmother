shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The golem's beam (golem_beam.gd): ONE round body of light. A half ball in front of his chest that runs on as the ray, never two things.
// Light and dark bands wind round it like the strands of a rope and turn, dark strokes wind along outside it. And it is rough: its edges are torn by the speed, surges run along it, the bands are dry brush strokes that flicker. Before the shot it is only the ball. The colours are those of Lofi's slash. The same as in 3D: art_3d/giant_moves.py, class Light.
// UV.x: metres ahead from its beginning, UV.y: metres beside its middle line.
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
uniform float t = 0.0;             // seconds since the shot
uniform float reach = 4.6;         // metres to where it meets the ground
uniform float out_ = 9.0;          // how far it has shot by now
uniform float wide = 1.0;          // 1 = as wide as it is
uniform float body = 0.40;         // metres from its middle to its edge
uniform float ball = 0.0;          // metres: before the shot it is only a ball, so large
uniform float heat = 0.0;          // more light in it (at the shot, and when it swells)
uniform float fade = 0.0;          // 0 .. 1 while it dies
uniform float drawn = 0.0;         // which drawing it is on (fifteen a second): what flickers, flickers with it
uniform float shorter = 1.0;       // the view shortens it: metres on the screen for a metre along it
uniform vec3 frame = vec3(0.0);    // the dark frame round the picture (vignette.gdshader: inner, outer, strength). Set = this is the copy that lies over it and gives back what it takes from the light
const float TIP = 0.94;            // its beginning is a touch narrower than the ray
const float TWIST = 0.28;          // turns round it in a metre
const float SPIN = 1.2;            // turns in a second
const float BANDS = 3.0;           // light ones, and as many dark ones between them
const float TURN = 6.28318;
float hash(float n) { return fract(sin(n * 91.345) * 47453.5453); }
// a row of flame points that lean back to where the light comes from, some long, most of them short
float back(float x, float k, float s) { float c = x * k; return pow(1.0 - fract(c), 2.0) * pow(hash(floor(c) + s * 31.0 + k), 1.6); }
void fragment() {
	float dim = 0.0; if (frame.z > 0.0) { dim = smoothstep(frame.x, frame.y, length((SCREEN_UV - 0.5) * vec2(2.5, 2.0))) * frame.z; if (dim < 0.012) { discard; } }
	float only = step(0.0001, ball); float v = UV.y;
	float R = mix(body * TIP * min(wide, sqrt(max(wide, 0.0))), ball, only);              // half its beginning: it swells less than the ray, and forwards, so that it never comes nearer to him
	float x = UV.x * shorter - mix(R, body * TIP, only); float y = x / shorter;           // from the middle of the ball, as it looks on the screen (so that round is round) and in metres
	float w = mix(mix(R, body * wide, smoothstep(0.0, 1.45, y)), ball, only);
	float side = step(0.0, v); float beyond = abs(v) / max(w, 0.0005) - 1.0; float rough = smoothstep(-0.05, 0.42, y) * (1.0 - only) * smoothstep(0.10, 0.60, wide);
	vec3 edge = texture(strip, vec2(y * 0.40 - t * 3.0, side * 0.5 + 0.13)).rgb; float run = y - t * 6.4 + clamp(beyond, -0.2, 1.0) * 0.60 + side * 0.41 + (edge.g - 0.5) * 0.55;
	float torn = (edge.r - 0.5) * 0.30 + back(run, 0.80, side) * 0.62 + back(run + 0.33, 2.0, side) * 0.30 + back(run, 4.6, side) * 0.09 - 0.17 + 0.055 * sin(y * 2.7 - t * 25.0) + 0.03 * sin(y * 6.1 - t * 41.0 + side * 2.0);
	float w_ = w * (1.0 + torn * rough);                                                  // how far it reaches here with its torn edge
	float in_ball = max(step(x, 0.0), only); float half_ = mix(w, sqrt(max(R * R - x * x, 0.0)), in_ball);      // half as wide as it is here
	float th = atan(v, -x); vec3 crust = texture(strip, vec2(th * 0.30 + t * 0.55, 0.37 + t * 0.21)).rgb;      // (its round beginning stays round, but it is no billiard ball)
	float dist = mix(abs(v) - w_, length(vec2(x, v)) - R * (1.0 + (crust.r - 0.52) * 0.16 + (crust.b - 0.49) * 0.10), in_ball); float px = max(fwidth(UV.y), 0.0005);
	float twist = TWIST * mix(1.0, 3.2, only);
	float s = clamp(v / max(half_, 0.0005), -1.0, 1.0); float round_ = asin(s) / TURN + y * twist - t * SPIN;                                 // where on its surface we are: once round = 1
	vec3 a = texture(strip, vec2(y * 0.11 - t * 1.5 + 0.2, round_ + 0.2)).rgb; vec3 b = texture(strip, vec2(y * 0.21 - t * 2.4 + 0.6, round_ * 2.0 + 0.55)).rgb;
	float end = min(reach + 0.30 - 0.55 * s * s + (a.g - 0.5) * 1.3 + (b.r - 0.5) * 0.7, out_ + (a.g - 0.5) * 0.9 - 0.8 * s * s);                                // no straight cut: it ends in tongues
	float tip = mix(smoothstep(0.0, 0.05, end - UV.x), 1.0, only);
	float hole = a.b * 0.60 + b.b * 0.40 - (fade * 1.45 - 0.42); float whole = smoothstep(0.0, max(fwidth(hole) * 1.2, 0.02), hole);           // it burns out in holes

	// the bands: broad strokes of a dry brush, their edges broken
	vec3 hair = texture(strip, vec2(y * 0.55 - t * 4.2 + drawn * 0.137, round_ * 5.0 + drawn * 0.231)).rgb;
	float band = cos(TURN * (round_ * BANDS + (a.g - 0.47) * 0.60 + (b.r - 0.54) * 0.34 + (hair.g - 0.47) * 0.16)); band = sign(band) * pow(abs(band), 0.62);
	float e = 0.50 + 0.40 * band + (b.g - 0.47) * 0.62 + (a.r - 0.54) * 0.45 + (hair.r - 0.54) * 0.50 - 0.18 * s * s + heat + 0.55 * (1.0 - only) * smoothstep(end - 1.2, end - 0.10, UV.x);      // (white-hot where it hits)
	float rim = smoothstep(-3.2 * px, -1.6 * px, dist); e -= 0.70 * rim * mix(smoothstep(0.38, 0.50, edge.b), smoothstep(0.30, 0.42, crust.g), 1.0 - rough);              // a dark line along its edge, broken off here and there
	e = mix(e, 0.46 - beyond * 1.15 + (b.r - 0.5) * 0.55 + (hair.r - 0.5) * 0.4, smoothstep(-0.02, 0.10, beyond) * rough * (1.0 - in_ball));       // what flies off burns out to black
	float ae = clamp(fwidth(e) * 0.9, 0.008, 0.12);
	vec3 c = ink; c = mix(c, deep, smoothstep(0.24 - ae, 0.24 + ae, e)); c = mix(c, mid, smoothstep(0.42 - ae, 0.42 + ae, e)); c = mix(c, pale, smoothstep(0.66 - ae, 0.66 + ae, e)); c = mix(c, hot, smoothstep(0.84 - ae, 0.84 + ae, e));
	float shape = (1.0 - smoothstep(-px, px, dist)) * tip * whole;

	// the dark strokes that wind along just outside it, pointed at both ends
	float s2 = v / max(half_ * 1.12, 0.0005); float stroke = 0.0; vec3 dc = ink;
	if (abs(s2) < 1.0 && only < 0.5 && x > 0.0) {
		float r2 = (asin(s2) / TURN + y * twist - t * SPIN) * 3.0; float row = floor(r2); float z = y * 0.62 - t * 3.15 + hash(row + 0.37); float q = fract(z);
		float thin = pow(q * (1.0 - q) * 4.0, 0.8) * (0.35 + 0.65 * hash(floor(z) + row * 3.0 + 0.61)) * 0.58 * smoothstep(0.15, 0.9, y); float off = abs(fract(r2) - 0.5 + (a.g - 0.47) * 0.5) * 2.0;
		float ao = clamp(fwidth(off), 0.01, 0.2); stroke = (1.0 - smoothstep(thin - ao, thin + ao, off)) * step(0.02, thin) * tip * whole * (1.0 - smoothstep(0.96, 1.0, abs(s2))); dc = mix(ink, deep, step(0.58, b.g));
	}

	// all of it together, from the back to the front (premultiplied); round it the air is tinted, but never behind it, where he stands
	float hz = max(mix(abs(v) - w, dist, in_ball), 0.0); float halo = exp(-hz * hz / (0.16 * (0.30 + w * w * 2.6))) * 0.44 * mix(smoothstep(-0.10, 0.9, y) * smoothstep(min(out_, reach) + 0.7, min(out_, reach) - 0.5, UV.x), smoothstep(0.0, 0.25, ball), only) * (1.0 - fade);
	vec4 o = vec4(mix(deep, mid, 0.50) * halo, halo * 0.82);
	o = o * (1.0 - shape) + vec4(c * shape, shape); o = o * (1.0 - stroke) + vec4(dc * stroke, stroke);
	COLOR = frame.z > 0.0 ? vec4(o.rgb * dim, 0.0) : o;
}
