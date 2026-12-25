shader_type canvas_item;
// The shadow Lofi's tornado throws: its strokes laid down on the ground, hard-edged navy like everybody's (CastShadow).
// VERTEX: across it (-1 .. 1) and up it (share of its height).
#include "tornado.gdshaderinc"
uniform sampler2D strip : repeat_enable, filter_linear;
uniform vec4 tint : source_color = vec4(0.07, 0.106, 0.243, 0.42);
uniform vec2 fall = vec2(0.62, 0.34);      // where the light throws a point one metre up (CastShadow.FALL)

void vertex() {
	float k = VERTEX.y;
	vec2 along = normalize(fall);
	vec2 f = vec2(middle(k), 0.0) + fall * k * tall * grown + vec2(-along.y, along.x) * VERTEX.x * wall(k) * 0.85;
	VERTEX = vec2(f.x, f.y * 0.5) * px;
}

void fragment() {
	float k = UV.y; float v = UV.x;                                // -1 .. 1 across
	float n = texture(strip, vec2(v * 0.22 - t * (0.35 + 0.3 * k), fold(k * 2.6 + v * 0.3))).g;
	float edge = 1.0 - abs(v) - 0.35 * lick(k * tall * 1.3 + 3.0 * step(0.0, v), 1.0);
	float e = min(edge * 3.0, (1.0 - k) * 6.0) - 1.4 * step(n, 0.36 + 0.10 * k) - 3.0 * gone;
	float ae = max(fwidth(e), 0.02);
	COLOR = vec4(tint.rgb, tint.a * smoothstep(-ae, ae, e) * smoothstep(0.0, 0.10, t));
}
