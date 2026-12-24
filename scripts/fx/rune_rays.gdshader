shader_type canvas_item;
render_mode blend_add;
// Light rays rising from the rune stone's ring, from the bottom to the top, so the waypoint draws players in. Thin streaks of ice-blue light, stretched
// up and drifting upward, strongest at the ring, fading out high above the stone and toward the sides.

uniform vec4 tint : source_color = vec4(0.55, 0.9, 1.0, 1.0);
uniform float strength = 0.5;
uniform float speed = 0.22;
uniform sampler2D noise_tex : repeat_enable, filter_linear;

void fragment() {
	vec2 uv = UV;                                     // x across the ring, y 0 = top .. 1 = the ring
	float x = uv.x - 0.5;
	// streaks: noise stretched tall (low frequency up the column), scrolled so it travels upward
	float a1 = texture(noise_tex, vec2(uv.x * 1.7, uv.y * 0.3 + TIME * speed)).r;
	float a2 = texture(noise_tex, vec2(uv.x * 3.4 + 0.37, uv.y * 0.5 + TIME * speed * 1.6)).r;
	float a3 = texture(noise_tex, vec2(uv.x * 6.2 + 0.71, uv.y * 0.75 + TIME * speed * 2.3)).r;
	float streak = smoothstep(0.52, 0.86, a1) * 0.55 + smoothstep(0.58, 0.9, a2) * 0.45 + smoothstep(0.62, 0.93, a3) * 0.3;
	float up = smoothstep(0.0, 0.9, uv.y) * smoothstep(1.0, 0.94, uv.y);     // fade out high up, soft at the ring
	float across = 1.0 - smoothstep(0.18, 0.5, abs(x));
	float base = smoothstep(0.6, 1.0, uv.y) * across * 0.45;                   // a soft column of light at the ring
	float a = (streak * up * across + base) * strength;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 1.0));       // blend_add scales by alpha itself
}
