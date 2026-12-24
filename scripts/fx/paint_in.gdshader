shader_type canvas_item;
render_mode unshaded;
// A picture that is painted onto the page: from one spot outward, with a ragged wet edge that is a little darker, like water colour
// running into paper. PictureStory lays the next picture over the last one with it.

uniform float shown = 1.0;                  // 0 = nothing yet, 1 = all of it
uniform vec2 heart = vec2(0.5, 0.45);       // where the brush begins (on the screen, 0..1)
uniform float wide = 1.78;                  // the screen's width against its height

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (shown >= 1.0) {
		COLOR = c;
	} else {
		vec2 p = SCREEN_UV * vec2(wide, 1.0);
		float ragged = noise(p * 3.1 + 7.0) * 0.5 + noise(p * vec2(9.0, 7.0)) * 0.3 + noise(p * 27.0) * 0.2;
		float far = length(p - heart * vec2(wide, 1.0)) / length(max(heart, 1.0 - heart) * vec2(wide, 1.0));
		float wet = shown * 1.72 - far - ragged * 0.6;
		c.rgb *= 1.0 - 0.45 * smoothstep(0.0, 0.05, wet) * (1.0 - smoothstep(0.05, 0.2, wet));
		COLOR = vec4(c.rgb, c.a * smoothstep(0.0, 0.07, wet));
	}
}
