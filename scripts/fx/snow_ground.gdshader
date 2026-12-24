shader_type canvas_item;
// The village floor: the painting's own snow, tiled in world space. Two samples at different scales, mixed by
// slow noise, hide the repeat; broad soft shade and light patches keep the floor calm (Hades: a quiet floor).

uniform sampler2D snow : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D variation : repeat_enable, filter_linear;
uniform vec2 tile_px = vec2(283.0, 191.0);
uniform vec4 shade : source_color = vec4(0.62, 0.68, 0.82, 1.0);
uniform vec4 light : source_color = vec4(0.93, 0.95, 0.98, 1.0);
uniform float shade_amt = 0.35;
uniform float light_amt = 0.10;
uniform float brightness = 1.0;

varying vec2 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 uv = wpos / tile_px;
	vec3 a = texture(snow, uv).rgb;
	vec3 b = texture(snow, uv * 0.61 + vec2(0.37, 0.71)).rgb;
	float n = texture(variation, wpos / 1500.0).r;
	float n2 = texture(variation, wpos / 560.0 + vec2(0.31, 0.62)).r;
	vec3 c = mix(a, b, smoothstep(0.38, 0.62, n2));
	c = mix(c, c * shade.rgb, smoothstep(0.52, 0.22, n) * shade_amt);
	c = mix(c, light.rgb, smoothstep(0.62, 0.9, n) * light_amt);
	COLOR = vec4(c * brightness, 1.0);
}
