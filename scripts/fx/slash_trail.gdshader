// Lofi's sword slash: a 2D crescent drawn along the real path of the blade.
// Technique adapted from the REEBOO Stylized VFX free sample (MIT, (c) 2026 REEBOO Labs, see CREDITS.md):
// a white-hot outer rim, a body that thins out down the trail, and noise that tears it apart.
//
// UVs come from CutoutView._update_trail():
//   UV.x = age along the trail (0 = the blade right now, 1 = oldest, about to vanish)
//   UV.y = across the crescent (0 = inner edge near the hilt, 1 = outer edge at the tip)
shader_type canvas_item;
render_mode blend_mix;  // normal blending: additive turned the green cyan on the blue floor

uniform vec4 color : source_color = vec4(0.30, 0.95, 0.40, 0.9);      // Greenbreak green
uniform vec4 core_color : source_color = vec4(0.92, 1.0, 0.88, 1.0);  // white-hot rim
uniform float brightness : hint_range(0.0, 4.0) = 1.1;
uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform vec2 noise_scale = vec2(2.2, 0.7);
uniform float noise_strength : hint_range(0.0, 1.0) = 0.6;
// How hard the torn edges are (higher = crisper, more stylised).
uniform float edge_hardness : hint_range(0.01, 0.5) = 0.08;

void fragment() {
	float age = clamp(UV.x, 0.0, 1.0);
	float trail = 1.0 - smoothstep(0.0, 1.0, age);
	// the inner body thins out down the trail; the outer (blade-tip) edge lasts longest
	float inner = age * 0.85;
	float body = smoothstep(inner, inner + 0.22, UV.y);
	float rim = 1.0 - smoothstep(0.9, 1.0, UV.y);
	float n = texture(noise_texture, vec2(UV.x * noise_scale.x - TIME * 1.5, UV.y * noise_scale.y)).r;
	float m = trail * body * rim * mix(1.0, n * 1.7, noise_strength);
	// erosion: the cut-off rises as the slash ages, so it tears apart instead of fading
	float cut = 0.08 + age * 0.55;
	float a = smoothstep(cut, cut + edge_hardness, m);
	float hot = smoothstep(0.84, 0.99, UV.y) * (1.0 - age * 0.7);
	COLOR = vec4(mix(color.rgb, core_color.rgb, hot) * brightness, a * color.a);
}
