shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The light around the stroke: it tints what is behind it more than it brightens it, or it would vanish on snow.
uniform vec3 tint : source_color = vec3(0.08, 0.78, 0.45);
uniform float now = 0.0;
uniform float life = 0.34;
uniform float all = 1.0;
uniform float stopped = 0.0;
uniform float strength = 0.62;
varying float born;
void vertex() { born = (COLOR.r * 65280.0 + COLOR.g * 255.0) / 65535.0 * 2.0; }
void fragment() {
	float age = clamp((now - born) / life, 0.0, 1.0); float t = clamp(UV.x / all, 0.0, 1.0);
	float d = (UV.y - 0.58) / 0.40;
	float g = exp(-d * d * 2.6) * pow(1.0 - age, 1.5) * strength * smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.90, UV.y) * t * mix(1.0, smoothstep(0.0, 0.3, 1.0 - t), stopped);
	COLOR = vec4(tint * g * 1.25, g * 0.75);
}
