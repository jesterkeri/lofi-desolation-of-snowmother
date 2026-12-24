shader_type canvas_item;
// Hades frames every room: the screen edges fall off toward dark, so the eye stays on the fight in the middle.
// Ours falls off toward a cold night blue, never black.

uniform vec4 tint : source_color = vec4(0.05, 0.08, 0.16, 1.0);
uniform float strength = 0.42;
uniform float inner = 0.55;
uniform float outer = 1.05;

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.25, 1.0) * 2.0;
	float v = smoothstep(inner, outer, length(d));
	COLOR = vec4(tint.rgb, v * strength);
}
