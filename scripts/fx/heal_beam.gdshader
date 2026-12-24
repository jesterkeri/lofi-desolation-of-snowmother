shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The soft beam of healing light Lofi stands in (heal_aura.gd): widest at the floor, streaks running up in it, gone above his head.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 tint : source_color = vec3(0.24, 0.84, 0.50);
uniform vec3 light : source_color = vec3(0.86, 1.0, 0.90);
uniform float strength = 0.0;
uniform float now = 0.0;

void fragment() {
	float up = 1.0 - UV.y;                                         // 0 at the floor, 1 at the top
	float x = (UV.x - 0.5) * 2.0;
	float foot = up * 5.2 + sqrt(max(0.0, 1.0 - x * x * 1.6)) - 0.95;   // its lower end is round, like the pool
	float wide = mix(0.62, 0.44, up);
	float across = exp(-pow(abs(x) / wide, 2.6) * 1.6);
	float s1 = texture(noise_tex, vec2(UV.x * 1.3, UV.y * 0.22 + now * 0.34)).r;
	float s2 = texture(noise_tex, vec2(UV.x * 3.1 + 0.4, UV.y * 0.34 + now * 0.62)).r;
	float streak = smoothstep(0.50, 0.80, s1) * 0.6 + smoothstep(0.60, 0.86, s2) * 0.5;
	float a = across * smoothstep(0.0, 0.5, foot) * pow(max(1.0 - up, 0.0), 1.15) * (0.55 + 0.75 * streak) * strength;
	a = clamp(a, 0.0, 1.0);
	vec3 col = mix(tint, light, clamp(streak * 0.55 + (1.0 - abs(x)) * 0.12, 0.0, 1.0));
	COLOR = vec4(col * a, a * 0.72);
}
