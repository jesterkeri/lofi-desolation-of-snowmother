shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Grass and small flowers between Lofi's vines (vine_show.gd), all in one mesh: each corner knows how far it is from its foot (UV, px), so a blade can stand up
// as the light passes under it and sink again. COLOR.a = when (1 s).
uniform float t = 0.0;
uniform float ends = 1.9;
void vertex() {
	float u = clamp((t - COLOR.a) / 0.16, 0.0, 1.0); u = (1.0 + 0.40 * sin(u * PI)) * u * (1.0 - smoothstep(ends - 0.05, ends + 0.55, t));
	VERTEX -= UV * (1.0 - u); VERTEX.x += sin(t * 3.0 + VERTEX.y * 0.05) * -UV.y * 0.06 * u;
	COLOR.a = u > 0.02 ? 1.0 : 0.0;
}
void fragment() { COLOR = vec4(COLOR.rgb * COLOR.a, COLOR.a); }
