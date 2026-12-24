shader_type canvas_item;
// The minimap: a round window onto the map painting, centred on Lofi (GameHud sets centre and span each frame).
// Outside the painted map it shows plain paper.

uniform sampler2D map_tex : filter_linear_mipmap;
uniform vec2 centre = vec2(0.5);          // map uv under the minimap's middle (Lofi)
uniform vec2 span = vec2(0.25);           // map uv across the whole minimap, x and y
uniform vec4 paper : source_color = vec4(0.80, 0.72, 0.58, 1.0);
uniform float ink = 0.0;                  // 1 = the HUD design's dark ink map (from the painting, until its own map exists)
uniform vec4 ink_dark : source_color = vec4(0.13, 0.14, 0.16, 1.0);
uniform vec4 ink_light : source_color = vec4(0.52, 0.54, 0.56, 1.0);

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d);
	if (r > 0.5) discard;
	vec2 uv = centre + d * span;
	vec4 c = texture(map_tex, uv);
	bool inside = uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0;
	vec3 col = inside ? c.rgb : paper.rgb;
	if (ink > 0.0) {
		float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		vec3 inked = mix(ink_dark.rgb, ink_light.rgb, smoothstep(0.35, 0.85, l));
		col = mix(col, inside ? inked : ink_dark.rgb, ink);
	}
	COLOR = vec4(col, smoothstep(0.5, 0.485, r));
}
