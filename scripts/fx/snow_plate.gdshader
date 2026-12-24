shader_type canvas_item;
// The painted ground plate, pressed by the snow simulation (scripts/world/snow_trail.gd).
// The map: red = pressed depth, green = snow pushed up into a rim. Height = rim - depth.
// Inside a print the snow is packed (bluer, darker in the deepest pads); each wall is lit or shaded by the sun from
// the top left; the raised rim catches light; a thin soft ink edge draws the print's outline (Hades: inked shapes).

uniform sampler2D trail : hint_default_black, filter_linear;
uniform sampler2D snow_mask : hint_default_white, filter_linear;   // white = snow: prints only show there
uniform bool in_parts = false;   // the painting comes in parts (scripts/world/outland.gd): the mask lies over all of it, not over each part
uniform vec2 trail_origin = vec2(0.0);
uniform vec2 area = vec2(1766.0, 994.0);
uniform vec2 trail_texel = vec2(0.000566, 0.001006);
uniform vec4 packed : source_color = vec4(0.70, 0.77, 0.90, 1.0);
uniform vec4 deep : source_color = vec4(0.52, 0.60, 0.78, 1.0);
uniform vec4 wall_shadow : source_color = vec4(0.58, 0.65, 0.82, 1.0);
uniform vec4 rim_light : source_color = vec4(0.97, 0.98, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.16, 0.19, 0.27, 1.0);
uniform float depth_dark = 0.6;
uniform float slope_gain = 2.4;
uniform float rim = 0.45;
uniform float ink_amt = 0.1;
// Shadow cast INTO a print by its own wall (idea from Captain Greybox's snow devlog, 8 Dec): each ground point walks a
// few steps toward the sun over the height map; if the snow there stands higher than the sun's ray, it is in shadow.
uniform float shadow_step_px = 4.0;   // game px per step (6 steps = 24 px, about half a print)
uniform float sun_rise = 0.03;        // how much the sun's ray climbs per game px, in height units (low sun = long shadow)
uniform float shadow_amt = 0.55;
uniform vec4 residue : source_color = vec4(0.86, 0.90, 0.96, 1.0);   // snow carried onto stone and wood
uniform float residue_amt = 0.7;

varying vec2 wpos;

float height(vec2 uv) {
	vec2 s = texture(trail, uv).rg;      // (the snow mask is applied to the result in fragment)
	return s.g * 0.55 - s.r;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 tuv = (wpos - trail_origin) / area;
	vec2 raw = texture(trail, tuv).rg;
	float on_snow = texture(snow_mask, in_parts ? tuv : UV).r;
	vec2 s = raw * on_snow;
	float d = s.r;
	vec2 g = vec2(height(tuv + vec2(trail_texel.x, 0.0)) - height(tuv - vec2(trail_texel.x, 0.0)),
			height(tuv + vec2(0.0, trail_texel.y)) - height(tuv - vec2(0.0, trail_texel.y)));
	vec2 to_sun = normalize(vec2(-0.6, -0.8));
	float lit = -dot(g, to_sun) * slope_gain / (trail_texel.x * area.x);
	vec3 c = base.rgb;
	c = mix(c, c * packed.rgb, clamp(d * depth_dark, 0.0, 1.0));            // packed snow inside
	c = mix(c, c * deep.rgb, smoothstep(0.6, 1.0, d) * 0.2);               // deepest: heel and toe pads
	lit *= on_snow;
	c = mix(c, c * wall_shadow.rgb, clamp(-lit, 0.0, 1.0));                  // wall turned from the sun
	c = mix(c, rim_light.rgb, clamp(lit, 0.0, 1.0) * rim);                   // wall facing the sun
	c = mix(c, rim_light.rgb, clamp(s.g, 0.0, 1.0) * 0.25);                  // the pushed-up rim
	float h0 = height(tuv);
	vec2 sun_step = to_sun * shadow_step_px / area;
	float shade = 0.0;
	for (int i = 1; i <= 6; i++) {                                           // the wall's shadow on the print's floor
		float above = height(tuv + sun_step * float(i)) - (h0 + float(i) * shadow_step_px * sun_rise);
		shade = max(shade, smoothstep(0.0, 0.1, above));
	}
	c = mix(c, c * wall_shadow.rgb, shade * shadow_amt * on_snow);
	float edge = smoothstep(0.06, 0.16, d) * (1.0 - smoothstep(0.2, 0.36, d));
	c = mix(c, ink.rgb, edge * ink_amt);                                    // a soft drawn outline
	// hard ground (stairs, bridge): a flat print of the snow his feet carried, a little soft at the edge
	c = mix(c, residue.rgb, clamp(raw.r * 1.3, 0.0, 1.0) * (1.0 - on_snow) * residue_amt);
	COLOR = vec4(c, base.a);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
