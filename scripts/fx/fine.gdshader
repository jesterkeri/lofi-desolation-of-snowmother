shader_type canvas_item;
// A character's drawing as it is, read finely (fine.gdshaderinc). Fine.paint() in fine.gd hands it out.
#include "res://scripts/fx/fine.gdshaderinc"

varying vec4 tint;               // in fragment() COLOR already has the picture multiplied in, so the tint comes from here

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c;
	FINE(c, UV)
	COLOR = c * tint;
}
