shader_type canvas_item;
// The ink impact frame on the slam: for two frames the whole screen becomes stark
// black and white. Bright things (Lofi's fur, the smoke, the blade) turn black, the dark floor turns white.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float threshold = 0.62;

void fragment() {
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(vec3(l > threshold ? 0.04 : 0.97), 1.0);
}
