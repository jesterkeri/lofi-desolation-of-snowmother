shader_type canvas_item;
// The big map (scripts/ui/map_page.gd): the picture, and bare paper wherever Lofi has not been yet, with a ragged edge between them.
uniform sampler2D land : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D paper : source_color, filter_linear, repeat_disable;
uniform sampler2D seen : filter_linear, repeat_disable;          // one px a cell
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 view = vec4(0.0, 0.0, 1.0, 1.0);                    // the part of the picture that shows: x, y, w, h
uniform vec4 cells = vec4(0.0, 0.0, 1.0, 1.0);                   // where the cells lie on the picture
uniform vec3 rim = vec3(1200.0, 540.0, 0.0);                     // its size in px, and how much the sheet is cut off by the window (then its edge is shaded)

void fragment() {
	vec2 uv = view.xy + UV * view.zw;
	vec4 l = texture(land, uv);
	vec4 p = texture(paper, uv);
	float n = texture(noise_tex, uv * vec2(9.0, 4.05)).r * 0.6 + texture(noise_tex, uv * vec2(31.0, 13.9)).r * 0.4;
	float s = texture(seen, (uv - cells.xy) / cells.zw).r;
	float known = smoothstep(0.40, 0.58, s + (n - 0.5) * 0.55);
	float edge = min(min(UV.x, 1.0 - UV.x) * rim.x, min(UV.y, 1.0 - UV.y) * rim.y);
	float shade = mix(1.0, 0.42 + 0.58 * smoothstep(0.0, 26.0, edge), rim.z);
	COLOR = vec4(mix(p.rgb, l.rgb, known) * shade, l.a * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0) * COLOR.a);
}
