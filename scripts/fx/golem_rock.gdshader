shader_type canvas_item;
render_mode skip_vertex_transform;
// One rock of the golem's road of spikes (golem_road.gd), whole, or a piece of it, or a chip that flies. Everything it does it does here by the clock
// `now`, so a hundred and fifty of them cost the game nothing: it shoots out of the ground as pure light, cools down from its point to his own stone,
// stands with its foot still burning, loses the rest of the light and breaks. What each one has to know comes in its colour. Whole: when it comes, when
// it falls, half as wide at the ground (px), as tall (px of its picture; + 2 = it breaks into pieces). Piece: when the whole one breaks, half as wide +
// how much later its turn is, how high it hangs (px), luck. Chip: when it flies, minus how long, how fast upwards (m/s), luck.
uniform sampler2D heat_map : filter_linear, repeat_disable;      // art_3d/giant_road.py: how much light his paint puts on this spot, whether it lies in the sun, cracks in the light
uniform sampler2D unrest : filter_linear, repeat_enable;
uniform float now = -100.0;                                      // thirtieths of a second since the ground burst
uniform float low = -2.7;                                        // what red in heat_map means: low + span * red
uniform float span = 4.4;
uniform float px = 140.0;                                        // a metre of the road
uniform bool pieces = false;
varying float light;
varying vec2 off;                                                // from its foot, px on the screen
varying float wide;
varying float luck;

void vertex() {
	mat2 m = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy);
	vec2 at = MODEL_MATRIX[3].xy;
	vec2 v = VERTEX;
	light = -9.0;
	wide = 1.0;
	luck = fract(at.x * 0.0137 + at.y * 0.0311);
	if (!pieces) {
		float falls = COLOR.g * 256.0;
		float x = now - COLOR.r * 256.0;
		bool breaks = COLOR.a > 1.5;
		float tall = (COLOR.a - (breaks ? 2.0 : 0.0)) * 1024.0;
		wide = COLOR.b * 512.0;
		float up = 1.0 - pow(1.0 - clamp(x / 2.3, 0.0, 1.0), 2.0);
		float swing = x > 2.0 ? exp(-(x - 2.0) / 2.2) * cos((x - 2.0) * 1.25) : up;      // it shoots up long and thin and settles
		v *= vec2(1.0 - 0.15 * swing, 1.0 + 0.22 * swing);
		float w = max(now - falls - 1.4, 0.0);                                         // a small one just crumbles away
		v *= clamp(1.0 - (w - 3.0) / 9.0, 0.0, 1.0);
		v.y += (tall * 1.06 + 30.0) * (1.0 - up);
		light = 1.9 * pow(1.0 - clamp(x / 17.0, 0.0, 1.0), 1.4) + 3.0 * (1.0 - smoothstep(1.2, 3.4, x)) - 2.4 * (1.0 - clamp((falls - now - 1.0) / 15.0, 0.0, 1.0));
		if (x <= 0.0 || (breaks && w > 0.0)) {
			v = vec2(0.0);
		}
		off = m * v;
		VERTEX = at + off;
	} else if (COLOR.g < 0.0) {
		float x = (now - COLOR.r * 256.0) / 30.0;
		float gone = x * 30.0 / -COLOR.g;
		float a = COLOR.a * 40.0;
		float s = x <= 0.0 || gone >= 1.0 ? 0.0 : 1.0 - max(gone - 0.65, 0.0) / 0.35;
		float turn = x * (COLOR.a - 0.5) * 26.0;
		vec2 q = m * v * s;
		off = vec2(0.0, -99.0);
		VERTEX = at + vec2(q.x * cos(turn) - q.y * sin(turn), q.x * sin(turn) + q.y * cos(turn)) + vec2(cos(a) * 1.7 * x, sin(a) * 0.85 * x - max(COLOR.b * 16.0 * x - 9.5 * x * x, 0.0) * 0.866) * px;
	} else {
		float broke = COLOR.r * 256.0;
		wide = floor(COLOR.g);
		float w = max(now - broke - fract(COLOR.g) * 16.0, 0.0);
		float high = COLOR.b * 1024.0;
		float z = clamp(high / (2.6 * px), 0.0, 1.0);
		float s = clamp(1.0 - (w - 4.0 - 1.5 * z) / 10.0, 0.0, 1.0);
		float side = normalize(-m[1]).x * 1.4 + (COLOR.a - 0.5) * 1.5;
		float turn = sign(side) * min(w * 0.087 * (0.25 + z), 1.75);
		vec2 q = m * v * s;
		vec2 fly = vec2(side * 0.030 * w * (0.3 + z) * px, min((0.0105 * w * w + 0.01 * w) * 0.866 * px, max(high - 0.04 * px, 0.0)) + (1.0 - s) * 0.09 * px);
		q = vec2(q.x * cos(turn) - q.y * sin(turn), q.x * sin(turn) + q.y * cos(turn)) + fly;
		if (now <= broke) {
			q = vec2(0.0);
		}
		off = q - vec2(0.0, high);
		VERTEX = at + q;
	}
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec3 h = texture(heat_map, UV).rgb;
	float e = low + span * h.r + light;
	float s = clamp(fwidth(e) * 0.7, 0.004, 0.2);
	float sun = smoothstep(0.42, 0.58, h.g);
	float stone = smoothstep(0.172, 0.238, max(t.r, max(t.g, t.b)));      // (his ink stays ink)
	vec3 col = t.rgb;
	col = mix(col, mix(vec3(0.149, 0.290, 0.243), vec3(0.180, 0.353, 0.282), sun), stone * smoothstep(-s, s, e - 0.02));
	col = mix(col, mix(vec3(0.125, 0.408, 0.290), vec3(0.157, 0.494, 0.337), sun), stone * smoothstep(-s, s, e - 0.20));
	col = mix(col, mix(vec3(0.173, 0.573, 0.369), vec3(0.220, 0.675, 0.424), sun), stone * smoothstep(-s, s, e - 0.44));
	col = mix(col, mix(vec3(0.259, 0.722, 0.455), vec3(0.337, 0.816, 0.525), sun), stone * smoothstep(-s, s, e - 0.74));
	col = mix(col, vec3(0.620, 0.965, 0.745), stone * max(smoothstep(0.40, 0.60, h.b) * smoothstep(-s, s, e - 0.44), smoothstep(-s, s, e - 2.9 + 0.7 * sun)));      // the first moment is nearly white
	// it stands in the ground: what is below the line where it goes in is hidden, and the line is ragged
	float k = clamp(off.x / wide, -1.0, 1.0);
	float line = 0.5 * wide * sqrt(1.0 - k * k) + (texture(unrest, vec2(off.x / 210.0 + luck, luck)).g - 0.5) * 9.0 - off.y;
	float aa = max(fwidth(off.y), 0.5);
	col = mix(vec3(0.169, 0.145, 0.149), col, smoothstep(0.8 * aa, 1.8 * aa, line));
	COLOR = vec4(col, t.a * clamp(line / aa + 0.5, 0.0, 1.0));
}
