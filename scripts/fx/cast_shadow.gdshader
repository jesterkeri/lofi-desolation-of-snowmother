shader_type canvas_item;
// A hard-edged, dark navy shadow on the ground, from a small shape: the soft
// edge that comes from stretching a small picture is turned back into a hard one here, at any size.
// Shadows never add up: where the world's own shade already lies (world_mask), only the missing darkness is drawn.
uniform vec4 tint : source_color = vec4(0.07, 0.106, 0.243, 0.62);
uniform bool from_alpha = false;             // the shape is the picture's alpha (a sprite); otherwise its brightness
uniform sampler2D world_mask : filter_linear, repeat_disable, hint_default_black;
uniform vec4 world_rect = vec4(0.0, 0.0, 1.0, 1.0);   // where the mask lies: x, y, width, height in the world
uniform float world_dark = 0.0;              // how dark the world's shade is there (0 = this IS the world's shade)
varying vec2 at;
varying float fade;

float hard(float v, float w) {
	return smoothstep(0.5 - w, 0.5 + w, v);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	fade = COLOR.a;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float v = from_alpha ? t.a : t.r;
	float want = tint.a * fade * hard(v, clamp(fwidth(v) * 0.8, 0.04, 0.5));
	if (world_dark > 0.0) {
		vec2 uv = (at - world_rect.xy) / world_rect.zw;
		if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
			float m = texture(world_mask, uv).r;
			float have = world_dark * hard(m, clamp(fwidth(m) * 0.8, 0.04, 0.5));
			want = max(want - have, 0.0) / (1.0 - have);
		}
	}
	COLOR = vec4(tint.rgb, want);
}
