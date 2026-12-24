shader_type canvas_item;
render_mode blend_add;
// The camp fire's flame, flickering over the painted one (8 Dec, "no life in the environment"). Flat painted colour
// bands (amber outside, pale gold core), a tongue shape that licks upward, stepped at 12 drawings a second.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec4 outer : source_color = vec4(0.95, 0.45, 0.12, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.86, 0.50, 1.0);
uniform float strength = 0.85;
uniform float steps_per_second = 12.0;
uniform float round_foot = 0.0;                          // 1 = the foot draws in like a drop (the save fires: nothing painted hides a flat edge there)

void fragment() {
	float t = floor(TIME * steps_per_second) / steps_per_second;
	float h = 1.0 - UV.y;                                    // 0 at the foot, 1 at the tip
	float n = texture(noise_tex, vec2(UV.x * 0.9 + 0.2, UV.y * 0.8 + t * 1.3)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 1.7 + 0.6, UV.y * 1.4 + t * 2.1)).r;
	float x = UV.x - 0.5 + (n - 0.5) * 0.35 * h;            // the tongue sways more near the tip
	float width = 0.42 * (1.0 - h) + 0.03;                   // narrows toward the tip
	width *= mix(1.0, sqrt(max(1.0 - pow(1.0 - min(h / 0.26, 1.0), 2.0), 0.0)), round_foot);
	float body = step(abs(x), width) * step(h, 0.55 + n2 * 0.45);
	float inner = step(abs(x), width * 0.45) * step(h, 0.35 + n * 0.25);
	vec3 col = mix(outer.rgb, core.rgb, inner);
	COLOR = vec4(col * strength, body * (0.65 + 0.35 * inner));
}
