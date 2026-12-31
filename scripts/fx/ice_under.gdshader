shader_type canvas_item;
// Somebody who has fallen into the water (ice_patch.gd): what lies under the waterline is gone. The fur colours are those of coat.gdshader.
#include "res://scripts/fx/fine.gdshaderinc"
uniform float line = 100000.0;     // world y of the waterline
uniform sampler2D strip : filter_nearest, repeat_disable;
uniform int row = -1;
uniform float clock = 0.0;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; }
void fragment() {
	vec4 c;
	FINE(c, UV)
	if (row >= 0 && c.a > 0.004) {
		float l = clamp(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0) * 255.0;
		int i = int(floor(l));
		vec3 fur = mix(texelFetch(strip, ivec2(i, row), 0).rgb, texelFetch(strip, ivec2(min(i + 1, 255), row), 0).rgb, fract(l));
		c.rgb = mix(fur, c.rgb, clamp(((c.r - max(c.g, c.b)) / max(c.r, 0.004) - 0.15) / 0.08, 0.0, 1.0));
	}
	float y = at.y + sin(at.x * 0.075 + clock * 5.0) * 2.6 + sin(at.x * 0.19 - clock * 7.5) * 1.5 + sin(at.x * 0.031 - clock * 2.6) * 3.0;      // the water laps along the fur
	c.a *= 1.0 - smoothstep(line - 2.0, line + 1.0, y);
	c.rgb = mix(c.rgb, c.rgb * vec3(0.55, 0.70, 0.85), smoothstep(line - 34.0, line - 6.0, y) * 0.7);      // wet fur is darker
	c.rgb = mix(c.rgb, vec3(0.75, 0.88, 0.95), smoothstep(line - 7.0, line, y) * 0.6);
	COLOR = c;
}
