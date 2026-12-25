shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The light round Lofi's tornado, as round a stroke of his blade (slash_glow.gdshader): it tints what is behind it more than it brightens it, or it would vanish on snow.
// VERTEX and UV: across it (-1 .. 1, twice as wide as it is) and up it.
#include "tornado.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.08, 0.78, 0.45);

void vertex() {
	float k = VERTEX.y;
	VERTEX = vec2(middle(k) + VERTEX.x * (wall(k) + 0.75), -(k * tall * 0.94 * grown) + 0.25) * px;
}

void fragment() {
	float k = UV.y; float r = wall(k); float d = max(abs(UV.x) * (r + 0.75) - r * 0.85, 0.0) / 0.42;
	float g = exp(-d * d * 2.2) * 0.34 * smoothstep(1.0, 0.72, k) * smoothstep(0.0, 0.10, k) * smoothstep(1.0, 0.86, abs(UV.x)) * smoothstep(0.0, 0.15, t) * (1.0 - gone);
	COLOR = vec4(tint * g * 1.25, g * 0.75);
}
