shader_type canvas_item;
// Meltwater puddles and streams: deep teal with slow drifting light, and small glints that come and go.

uniform vec4 deep : source_color = vec4(0.19, 0.32, 0.42, 1.0);
uniform vec4 shallow : source_color = vec4(0.38, 0.57, 0.65, 1.0);
uniform vec4 glint : source_color = vec4(0.84, 0.92, 0.95, 1.0);
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float flow = 1.0;

varying vec2 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float t = TIME * flow;
	float n = texture(noise, wpos / 220.0 + vec2(t * 0.012, t * 0.008)).r;
	float n2 = texture(noise, wpos / 70.0 - vec2(t * 0.025, t * 0.01)).r;
	vec3 c = mix(deep.rgb, shallow.rgb, smoothstep(0.3, 0.8, n));
	float g = smoothstep(0.74, 0.8, n2 * 0.6 + n * 0.5);
	c = mix(c, glint.rgb, g * 0.7);
	COLOR = vec4(c, 0.95);
}
