shader_type canvas_item;
// One set of drawn frames, several coats. A coat is a curve from the fur's brightness to new colours, one row of `strip` (256 wide, made by
// art_3d/coats.py), so ink, painted strokes and shading stay put. The mouth keeps its own red. row < 0 = the coat it was drawn in.

#include "res://scripts/fx/fine.gdshaderinc"

uniform sampler2D strip : filter_nearest, repeat_disable;
uniform int row = -1;
varying vec4 tint;               // in fragment() COLOR already has the picture multiplied in, so the tint comes from here

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c;
	FINE(c, UV)
	if (row >= 0 && c.a > 0.004) {
		float l = clamp(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0) * 255.0;
		int i = int(floor(l));
		vec3 fur = mix(texelFetch(strip, ivec2(i, row), 0).rgb, texelFetch(strip, ivec2(min(i + 1, 255), row), 0).rgb, fract(l));
		float red = clamp(((c.r - max(c.g, c.b)) / max(c.r, 0.004) - 0.15) / 0.08, 0.0, 1.0);
		c.rgb = mix(fur, c.rgb, red);
	}
	COLOR = c * tint;
}
