shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// The portal's light on the snow under it (portal.gd). UV: -1 .. 1.
uniform vec3 tint : source_color = vec3(0.24, 0.28, 0.85);
uniform float strength = 0.6;
void fragment() { float r = length(UV); float g = exp(-r * r * 3.2) * (1.0 - smoothstep(0.75, 1.0, r)) * strength; COLOR = vec4(tint * g * 0.9, g * 0.8); }
