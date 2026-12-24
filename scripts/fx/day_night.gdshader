shader_type canvas_item;
render_mode blend_mul, unshaded;
// The hour of the day over the painted world: everything is multiplied by one colour, except where a light stands. The paintings are
// cool and evenly lit, so this one picture over them serves every hour. Lights lie on the floor, so their pools are flat ellipses.

uniform vec3 tint = vec3(1.0);
uniform vec2 screen = vec2(1280.0, 720.0);
uniform int count = 0;
uniform vec4 lights[12];                 // where on the screen (px), how far it reaches, how strong (0..1)
uniform vec3 colors[12];

void fragment() {
	vec2 px = UV * screen;
	vec3 c = tint;
	for (int i = 0; i < count; i++) {
		vec2 d = (px - lights[i].xy) * vec2(1.0, 1.45);
		float near = clamp(1.0 - length(d) / lights[i].z, 0.0, 1.0);
		near = near * near * (3.0 - 2.0 * near);
		c += max(colors[i] - tint, vec3(0.0)) * near * lights[i].w;
	}
	COLOR = vec4(min(c, vec3(1.0)), 1.0);
}
