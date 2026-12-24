shader_type canvas_item;
// The river, alive. Not 3D water: no surface, reflection or shine. The painting's OWN water (its painted highlight lines included) streams downstream in
// a seamless loop (two copies, each sliding along the current and cross-fading as the other resets: the usual flow-map trick), plus a few flat foam
// flecks riding the same current. Stepped at 12 drawings a second like hand animation; faster inside the waterfall step. Samples that would land on the
// bank keep the still painting, so rock never smears into the water. The sprite carries a crop of the painting over the river (TEXTURE); mask_tex says
// which pixels are water.

uniform sampler2D mask_tex : filter_linear;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec2 flow = vec2(0.6, 0.8);        // screen direction the water runs
uniform vec2 fall_dir = vec2(0.45, 0.89);
uniform vec4 fall_uv = vec4(0.35, 0.47, 0.55, 0.60);   // the waterfall step, in this sprite's UV
uniform float reach = 0.055;               // how far the paint slides per loop (UV, about 60 game px)
uniform float cycle = 1.0;                 // seconds per loop (so about 60 game px/s)
uniform float ripple = 0.003;              // a little wobble on top (UV)
uniform float steps_per_second = 12.0;
uniform vec4 foam : source_color = vec4(0.82, 0.92, 0.97, 1.0);
uniform float foam_amt = 0.5;

void fragment() {
	float m = texture(mask_tex, UV).r;
	if (m < 0.02) {
		discard;
	}
	float t = floor(TIME * steps_per_second) / steps_per_second;   // drawn on twos, not smooth
	float fall = step(fall_uv.x, UV.x) * step(UV.x, fall_uv.z) * step(fall_uv.y, UV.y) * step(UV.y, fall_uv.w);
	vec2 dir = normalize(mix(flow, fall_dir, fall));
	float cyc = cycle / mix(1.0, 2.5, fall);
	float n = texture(noise_tex, UV * 4.0 - dir * t * 0.05).r;
	vec2 wob = (vec2(n, texture(noise_tex, UV * 6.0 + 0.3).r) - 0.5) * ripple;
	float ph0 = fract(t / cyc + n * 0.15);                        // the noise breaks the loop up so it never pulses
	float ph1 = fract(ph0 + 0.5);
	vec3 still = texture(TEXTURE, UV).rgb;
	vec2 u0 = UV - dir * reach * ph0 + wob;                         // sample upstream, so the paint moves downstream
	vec2 u1 = UV - dir * reach * ph1 + wob;
	vec3 a = mix(still, texture(TEXTURE, u0).rgb, smoothstep(0.3, 0.8, texture(mask_tex, u0).r));   // bank stays still
	vec3 b = mix(still, texture(TEXTURE, u1).rgb, smoothstep(0.3, 0.8, texture(mask_tex, u1).r));
	vec3 c = mix(a, b, abs(0.5 - ph0) * 2.0);
	// flat foam flecks riding the same current, cut hard like brush marks
	vec2 perp = vec2(-dir.y, dir.x);
	float along = dot(UV, dir) - t * reach / cyc;
	float s = texture(noise_tex, vec2(dot(UV, perp) * 11.0, along * 4.0)).r;
	float fleck = step(0.84, s) * mix(0.6, 1.4, fall);
	c = mix(c, foam.rgb, clamp(fleck * foam_amt, 0.0, 1.0));
	COLOR = vec4(c, m);
}
