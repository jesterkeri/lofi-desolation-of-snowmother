shader_type canvas_item;
// Puts a character sprite into the painted scene's light. The paintings are lit by cool dusk with deep darks and bold outlines, plus warm firelight near
// the fire; the sprites were rendered in plain daylight. This shades them the same way at draw time:
//   ambient / value / contrast / saturation the dusk light on the whole body
//   outline_px a bold dark edge like the painted props (texels of the atlas)
//   warm_amount / warm_dir firelight on the side facing the fire
// region (x, y, w, h in atlas texels) tells the shader where the current frame sits, for the firelight's gradient.

#include "res://scripts/fx/fine.gdshaderinc"

uniform vec3 ambient : source_color = vec3(1.0);
uniform float value = 1.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
uniform float outline_px = 0.0;
uniform vec4 outline_color : source_color = vec4(0.07, 0.08, 0.12, 1.0);
uniform vec3 warm : source_color = vec3(1.0, 0.6, 0.3);
uniform float warm_amount = 0.0;
uniform vec2 warm_dir = vec2(1.0, 0.0);
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float grain = 0.0;               // fine darker dots, like the concept art's grime speckle
// Highlight roll-off: brightness above `knee` (0-1 luminance) climbs at `knee_slope`. It scales R, G and B together,
// so each character keeps its own hue and saturation; only the
// near-white fur that glowed against the dusk painting comes down. Dark fur (the hunter) sits below the knee, untouched.
uniform float knee = 1.0;
uniform float knee_slope = 1.0;
// Coloured lines: every near-black ink pixel (the render's line art and the ring added when packing) is redrawn as a darker shade of the fur or skin
// right next to it, so lines read like a 2D drawing's coloured lines instead of black. line_soft 0 = lines as rendered, 1 = fully recoloured; line_dark =
// how dark against that colour. ring_keep fades the packed ring at the silhouette (pixels the packer left part-transparent).
uniform float line_soft = 0.0;
uniform float line_dark = 0.55;
uniform float line_thr = 0.24;
uniform float line_reach = 2.0;
uniform float ring_keep = 1.0;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void fragment() {
	vec4 c;
	FINE(c, UV)
	vec3 col = c.rgb;
	float alpha = c.a;
	if (line_soft > 0.0 && c.a > 0.01) {
		float w = 1.0 - smoothstep(line_thr * 0.5, line_thr, luma(col));
		if (w > 0.0) {
			vec3 acc = vec3(0.0);
			float ws = 0.0;
			for (int i = 0; i < 12; i++) {
				float a = float(i) * 6.2831853 / 12.0;
				for (int j = 1; j <= 2; j++) {
					vec4 s = texture(TEXTURE, UV + vec2(cos(a), sin(a)) * line_reach * float(j) * TEXTURE_PIXEL_SIZE);
					float k = s.a * smoothstep(line_thr, line_thr * 1.5, luma(s.rgb));
					acc += s.rgb * k;
					ws += k;
				}
			}
			if (ws > 0.05) {
				col = mix(col, acc / ws * line_dark, w * line_soft);
			}
		}
		alpha = c.a * mix(1.0, ring_keep, 1.0 - smoothstep(0.7, 0.98, c.a));
	}
	float l = luma(col);
	col = mix(vec3(l), col, saturation);
	col = clamp((col - 0.5) * contrast + 0.5, 0.0, 1.0);
	col *= ambient * value;
	float lv = luma(col);
	if (lv > knee) {
		col *= (knee + (lv - knee) * knee_slope) / lv;
	}
	vec2 tp = floor(UV / TEXTURE_PIXEL_SIZE);
	float h = fract(sin(dot(tp, vec2(12.9898, 78.233))) * 43758.5453);
	col *= 1.0 - grain * step(0.82, h);
	vec2 local = (UV / TEXTURE_PIXEL_SIZE - region.xy) / max(region.zw, vec2(1.0));
	float side = smoothstep(-0.15, 0.55, dot(local - vec2(0.5), normalize(warm_dir)));
	col = mix(col, col * warm * 1.55, warm_amount * side);
	float edge = 0.0;
	if (outline_px > 0.0) {
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 6.2831853 / 12.0;
			edge = max(edge, texture(TEXTURE, UV + vec2(cos(a), sin(a)) * outline_px * TEXTURE_PIXEL_SIZE).a);
		}
	}
	vec4 body = vec4(col, alpha);
	COLOR = mix(vec4(outline_color.rgb, edge * outline_color.a), body, alpha);
	COLOR.a = max(alpha, edge * outline_color.a);
}
