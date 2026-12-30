shader_type canvas_item;
// The torn ground under the golem's road of spikes (golem_road.gd): a dark scar with a ragged rim, light in its clefts, and the cracks that branch off it. It opens from near to far, cools
// down, and closes again when the rocks have fallen. Two nets of triangles out of the 3D (art_3d/giant_road.py): VERTEX = metres to his right and ahead of him, UV = when this spot opens and
// closes, COLOR = 0 in the middle ... 1 at the rim, and the lane it lies in (from his left to his right).
uniform sampler2D unrest : filter_linear, repeat_enable;
uniform float now = -100.0;                  // thirtieths of a second since the ground burst
uniform bool crack = false;
uniform vec4 far = vec4(99.0);               // metres ahead to where something solid stands, in five lanes
uniform float far_right = 99.0;
varying vec2 p;
varying vec2 when;
varying vec2 rim;

float reach(float lane) {
	float q = clamp(lane, 0.0, 1.0) * 4.0;
	if (q < 1.0) return mix(far.x, far.y, q);
	if (q < 2.0) return mix(far.y, far.z, q - 1.0);
	if (q < 3.0) return mix(far.z, far.w, q - 2.0);
	return mix(far.w, far_right, q - 3.0);
}

void vertex() {
	p = VERTEX;
	when = UV;
	rim = COLOR.rg;
}

void fragment() {
	vec3 n = texture(unrest, p * 0.17).rgb;
	float fine = texture(unrest, p * 0.31 + 0.37).g;
	float age = now - when.x;
	float left = when.y - now;
	vec3 col;
	float shown;
	if (crack) {
		shown = step(0.0, age) * step(0.0, left);
		float hot = step(age + n.r * 34.0, 40.0);
		col = mix(vec3(0.169, 0.145, 0.149), mix(vec3(0.620, 0.965, 0.745), vec3(0.204, 0.612, 0.392), smoothstep(0.45, 0.60, rim.x)), hot);
	} else {
		float wob = (n.r - 0.5) * 3.0;
		float r = rim.x + (fine - 0.5) * 0.75;
		shown = smoothstep(0.0, max(fwidth(r) * 1.2, 0.01), 0.90 - r) * step(0.0, age + wob) * step(0.0, left + wob * 5.0);
		float tone = n.r * 0.75 + fine * 0.25 + rim.x * 0.10;
		float s = max(fwidth(tone), 0.004);
		col = mix(vec3(0.169, 0.145, 0.149), vec3(0.216, 0.180, 0.176), smoothstep(-s, s, tone - 0.46));
		col = mix(col, vec3(0.275, 0.239, 0.224), smoothstep(-s, s, tone - 0.57));
		col = mix(col, vec3(0.345, 0.306, 0.278), smoothstep(-s, s, tone - 0.67));
		float cleft = texture(unrest, p * 0.24 + 0.11).b;
		float deep = max(texture(unrest, p * 0.09 + 0.6).r - 0.46, 0.0) * 0.6;
		float c = max(fwidth(cleft), 0.01);
		col = mix(col, mix(vec3(0.361, 0.871, 0.565), vec3(0.204, 0.612, 0.392), step(24.0, age)), (1.0 - smoothstep(deep - c, deep + c, cleft)) * step(0.001, deep) * step(14.0, left));
		float glow = step(age + fine * 9.0, 9.5);                // in the first third of a second the whole ground burns
		col = mix(col, tone < 0.47 ? vec3(0.173, 0.573, 0.369) : (tone < 0.60 ? vec3(0.337, 0.816, 0.525) : vec3(0.620, 0.965, 0.745)), glow);
	}
	COLOR = vec4(col, shown * step(p.y + (fine - 0.5) * 0.5, reach(rim.y)));
}
