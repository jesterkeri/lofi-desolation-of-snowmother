shader_type canvas_item;
// Things moving in the village wind (scripts/fx/wind.gdshaderinc). Cloth: pixels below the hanging line slide
// downwind, more the further they hang, answering gusts at once with a quick flutter. Trees (grow_up): pixels above
// the anchor line (the trunk) bend downwind, more toward the tips, slowly and a little late, no flutter. Stepped at
// 12 drawings a second like hand animation. x_range limits the moving part, so posts and trunks stay put.

#include "res://scripts/fx/wind.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec2 x_range = vec2(0.0, 1.0);     // UV x of the part that moves
uniform vec2 hang_y = vec2(0.0, 0.0);      // UV y of the hanging line (cloth) or the anchor line (trees), at each end
uniform float drop = 1.0;                  // UV height over which the movement grows to full
uniform float amp = 0.012;                 // full movement in UV x at wind 1
uniform bool grow_up = false;              // trees: move above the line instead of below it
uniform float lag = 0.0;                   // seconds the response trails the wind (trees lean late)
uniform float flutter = 1.0;               // quick ripple on top (cloth 1, trees 0)
uniform float steps_per_second = 12.0;

varying float wx;
varying vec4 vcol;

void vertex() {
	wx = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
	vcol = COLOR;                       // modulate only: COLOR in fragment() already holds the texture too
}

void fragment() {
	float t = floor(TIME * steps_per_second) / steps_per_second;
	float inx = step(x_range.x, UV.x) * step(UV.x, x_range.y);
	float k = clamp((UV.x - x_range.x) / max(0.0001, x_range.y - x_range.x), 0.0, 1.0);
	float line = mix(hang_y.x, hang_y.y, k);
	float reach = grow_up ? (line - UV.y) : (UV.y - line);
	float w = clamp(reach / drop, 0.0, 1.0) * inx;
	float wind = wind_at(wx, t - lag);
	float bend = wind * pow(w, grow_up ? 1.6 : 2.0);
	float ripple = sin(t * 7.5 + UV.y * 22.0 + UV.x * 9.0) * 0.35 + sin(t * 4.1 + UV.y * 13.0) * 0.25;
	float sway = sin(t * 1.1 + wx * 0.01) * 0.25;           // a slow rock even between gusts
	float shift = amp * (bend + w * (ripple * wind * flutter + sway * (1.0 - flutter * 0.5)));
	vec2 uv = UV - vec2(shift, 0.0);                        // content moves downwind (to the right)
	COLOR = texture(TEXTURE, uv) * vcol;
}
