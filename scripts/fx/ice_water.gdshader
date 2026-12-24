shader_type canvas_item;
// Open water under broken ice (ice_sheet.gd): the painting, moved a little by rings that run out from every piece that goes in.
uniform float clock = 0.0;
uniform vec4 rings[12];            // x, y (world px), when it began, how strong
uniform int ring_count = 0;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 push = vec2(0.0);
	float light = 0.0;
	for (int i = 0; i < ring_count; i++) {
		vec2 v = (at - rings[i].xy) * vec2(1.0, 2.3);        // lying flat, seen from the tilted camera
		float r = length(v) + 0.001;
		float age = clock - rings[i].z;
		float far = 14.0 + age * 170.0;
		float w = cos((r - far) * 0.15) * exp(-pow((r - far) / 34.0, 2.0)) * exp(-age * 1.25) * rings[i].w;
		push += v / r * w;
		light += w;
	}
	vec4 c = texture(TEXTURE, UV + push * vec2(1.0, 0.45) * 7.0 * TEXTURE_PIXEL_SIZE);
	c.rgb += clamp(light, -0.35, 1.0) * vec3(0.16, 0.25, 0.30);
	COLOR = c;
}
