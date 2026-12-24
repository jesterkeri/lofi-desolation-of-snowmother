shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Healing light lying on the floor round Lofi's feet (heal_aura.gd): green mist with a torn edge, and brush strokes that run outward in it.
// It tints the ground more than it brightens it, or it would vanish on snow.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 tint : source_color = vec3(0.18, 0.80, 0.46);        // his blade's green
uniform vec3 light : source_color = vec3(0.80, 1.0, 0.86);
uniform float strength = 0.0;                                      // 0..1
uniform float grown = 1.0;                                         // 0..1: it opens from the middle
uniform float now = 0.0;                                           // seconds, its own clock

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;                                     // the quad is twice as wide as high: a circle on the floor
	float r = length(p) / max(grown, 0.05);
	float a = atan(p.y, p.x) / 6.2831853;
	float slow = texture(noise_tex, vec2(a * 2.0 + now * 0.05, r * 0.45 - now * 0.11)).r - 0.5;
	float fine = texture(noise_tex, vec2(a * 5.0 - now * 0.08, r * 0.9 - now * 0.17 + 0.3)).r - 0.5;
	float body = 1.0 - smoothstep(0.52, 0.94, r + slow * 0.55);
	// strokes: rings on their way out, thin, open here and there like a brush running dry
	float way = r * 2.1 - now * 0.62 + slow * 0.55;
	float ring = smoothstep(0.62, 0.80, fract(way)) * smoothstep(1.0, 0.93, fract(way));
	ring *= smoothstep(-0.10, 0.16, fine + slow * 0.6) * smoothstep(0.16, 0.40, r) * (1.0 - smoothstep(0.62, 0.92, r));
	float core = 1.0 - smoothstep(0.0, 0.62, r);
	float mist = body * (0.40 + 0.34 * core + 0.34 * slow);
	float all = clamp(mist + ring * 0.60, 0.0, 1.0) * strength;
	vec3 col = mix(tint, light, clamp(ring * 0.85 + core * 0.28, 0.0, 1.0));
	COLOR = vec4(col * all, all * 0.80);
}
