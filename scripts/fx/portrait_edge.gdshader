shader_type canvas_item;
// The talk box's portraits are cut off straight where the drawing ends (a shoulder): on the bar's side that edge fades into the dark.

void fragment() {
	COLOR.a *= smoothstep(0.0, 0.12, 1.0 - UV.x);
}
