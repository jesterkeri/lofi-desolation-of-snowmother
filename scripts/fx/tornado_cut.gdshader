shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The cuts that whip round Lofi's tornado, one after the other, all the time. Each is a stroke of his blade (slash.gdshader): white at its head, his
// green behind it, burning out to a dark tail with sharp points. The head shoots across from the left wall to the right one, is gone round the corner,
// and the next one comes at another height. UV: along it (0 = where it begins) and across it (0 = above). COLOR: r = how high up its place is, g = its
// luck, b = 1 a cut, 0 a thin line of wind further out.
#include "tornado.gdshaderinc"
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec3 ink : source_color = vec3(0.01, 0.10, 0.13);
uniform vec3 deep : source_color = vec3(0.00, 0.36, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.84, 0.46);
uniform vec3 pale : source_color = vec3(0.66, 1.0, 0.74);
uniform vec3 hot : source_color = vec3(1.0, 1.0, 0.96);
varying flat vec4 own;                     // its luck, metres long, metres wide, seconds since it began
varying flat vec3 pace;                    // seconds it needs to cross, seconds it burns, 1 = a cut

void vertex() {
	float every = 0.44 + 0.18 * COLOR.g; float run = (t + 3.0) / every + COLOR.g * 7.0; float lap = floor(run); float a = (run - lap) * every;
	float luck = hash(lap * 3.7 + COLOR.r * 91.0); float more = hash(luck * 13.0 + 1.0); bool cut = COLOR.b > 0.5;
	float k0 = COLOR.r + (luck - 0.5) * 0.11 + 0.20 * a - 0.10; float r0 = wall(k0 + 0.10);
	float u = UV.x;
	float s = mix(u * 2.0 - 1.0, -cos(u * PI), 0.55) * (cut ? 1.10 + 0.10 * more : 1.30 + 0.25 * more);      // it is fastest in the middle, as if it came round
	float w = cut ? 0.16 + (0.36 + 0.26 * more) * pow(r0, 0.8) : 0.10 + 0.05 * r0;
	w *= (1.0 - 0.9 * gone) * smoothstep(-0.12, 0.05, k0 + 0.10);
	float k = k0 + slant(s, k0) * (0.90 + 0.25 * luck) * (cut ? 1.0 : 0.8);
	own = vec4(luck, r0 * 2.3, w, a);
	pace = vec3(mix(0.13, 0.21, clamp(k0, 0.0, 1.0)), 0.24 + 0.10 * more, COLOR.b);
	VERTEX = place(s, k, (0.5 - UV.y) * w + gone * 0.4 * k - (cut ? 0.0 : 0.12));
}

void fragment() {
	float u = UV.x; float v = 1.0 - UV.y; float a = own.w; bool cut = pace.z > 0.5;
	float age = (a - u * pace.x) / pace.y;
	if (age < 0.0 || age >= 1.0) { discard; }
	float head = min(a / pace.x, 1.0); float along = u / max(head, 0.001); float stopped = smoothstep(0.0, 0.05, a - pace.x);
	float x = u * own.y + own.x * 11.0; float y = v * own.z;
	vec3 n = texture(strip, vec2(x * 0.19 - age * 0.14, y * 0.80 + own.x)).rgb; vec3 m = texture(strip, vec2(x * 0.33 - age * 0.20 + 0.31, y * 1.15 + 0.37)).rgb;      // (drawn out along its way)
	float full = pow(along, 0.70) * pow(1.0 - age, 0.40) * pow(clamp((1.0 - along) / mix(0.48, 0.62, stopped), 0.0, 1.0), 0.95) * smoothstep(0.05, 0.50, head);      // a point at both ends, thin as it begins
	float rim = cut ? 0.26 : 0.5; float back = x - (v - rim) * 0.45 * own.z;
	float in_ = lick(back, 2.3) * 0.34 + lick(back + 0.4, 5.1) * 0.13; float out_ = lick(x + v * 0.4, 2.9) * 0.62 + lick(x + 0.7, 6.3) * 0.30;
	float top = rim + (0.97 - rim) * full * (1.0 - in_); float low = rim - (rim - 0.02) * clamp(full * 1.25, 0.0, 1.0) * (1.0 - (0.62 - out_ * 0.62) * (0.55 + 0.45 * age));
	float aa = max(fwidth(v) * 1.2, 0.005);
	float shape = smoothstep(low - aa, low + aa, v) * (1.0 - smoothstep(top - aa, top + aa, v)) * (1.0 - smoothstep(0.20, 0.45, fwidth(v)));
	float hole = n.b * 0.62 + m.b * 0.38 - (age * 1.32 + (1.0 - along) * 0.34 - 0.40); float ah = max(fwidth(hole) * 1.2, 0.01);
	shape *= smoothstep(0.0, ah, hole);
	float across = clamp(v > rim ? (top - v) / max(top - rim, 0.03) : (v - low) / max(rim - low, 0.02), 0.0, 1.0);
	float e = (0.16 + 0.88 * along) * (1.08 - 1.02 * age) * (cut ? 1.0 : 0.80) - 0.34 * (1.0 - across) * (1.0 - across) + (n.r - 0.52) * 0.92 + (m.g - 0.5) * 0.42;
	e = min(e, 0.10 + hole * 3.2);                                                 // dark round every hole
	float ae = max(fwidth(e) * 1.1, 0.012);
	vec3 c = mix(ink, deep, smoothstep(0.22 - ae, 0.22 + ae, e));
	c = mix(c, mid, smoothstep(0.40 - ae, 0.40 + ae, e));
	c = mix(c, pale, smoothstep(0.66 - ae, 0.66 + ae, e));
	c = mix(c, hot, smoothstep(0.86 - ae, 0.86 + ae, e));
	COLOR = vec4(c * shape, shape);
}
