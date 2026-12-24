shader_type canvas_item;
// The rune stone's painted runes. While the stone sleeps its runes are
// dull carved grooves; when Lofi wakes it they light up from the bottom rune to the top and then breathe with `pulse`.
// rune_mask: the painted rune strokes, cut from the same painting (tools/art/cut_street.py).

uniform sampler2D rune_mask;
uniform float wake : hint_range(0.0, 1.0) = 0.0;     // 0 asleep .. 1 lit
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;    // the moment it wakes

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float m = texture(rune_mask, UV).r;
	float grey = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 dull = vec3(grey) * 0.42 + vec3(0.035, 0.045, 0.06);           // a dark carved groove in the stone
	float lit = clamp(wake * 1.45 - (1.0 - UV.y) * 0.45, 0.0, 1.0);     // the lowest rune lights first
	vec3 bright = c.rgb * (1.05 + 0.3 * pulse) + vec3(0.25, 0.45, 0.55) * flash;
	vec3 rune = mix(dull, bright, lit);
	COLOR = vec4(mix(c.rgb, rune, m), c.a);
}
