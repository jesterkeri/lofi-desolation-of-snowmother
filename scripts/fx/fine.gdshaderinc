// How the drawing of a character is read (31 Dec 2026, for a smaller download: the drawing files no longer carry shrunken copies of every sheet, tools/squeeze_packs.mjs).
// Where one px of the screen covers more than one px of the drawing, because the camera sits far back or the window is small, it takes the drawing at four spots of that
// px instead of one. That comes nearer to a perfect picture than the copies did (tools/probe_fine.gd). Where the drawing is shown at its own size or larger, it reads once.
// What is see-through has no say in the colour. It sets in gently, so nothing jumps while the camera moves back.
//   vec4 c; FINE(c, UV) (a macro, because the engine without a screen, as in the tests, can't hand TEXTURE to a function)
#define FINE(INTO, SPOT) \
	{ \
		vec2 f_right = dFdx(SPOT); \
		vec2 f_down = dFdy(SPOT); \
		vec2 f_size = vec2(textureSize(TEXTURE, 0)); \
		float f_covers = max(length(f_right * f_size), length(f_down * f_size)); \
		if (f_covers <= 1.0) { \
			INTO = textureLod(TEXTURE, SPOT, 0.0); \
		} else { \
			float f_far = min((f_covers - 1.0) * 8.0, 1.0) * 0.125; \
			f_right *= f_far; \
			f_down *= f_far; \
			vec4 f_a = textureLod(TEXTURE, SPOT - f_right - f_down * 3.0, 0.0); \
			vec4 f_b = textureLod(TEXTURE, SPOT + f_right * 3.0 - f_down, 0.0); \
			vec4 f_c = textureLod(TEXTURE, SPOT + f_right + f_down * 3.0, 0.0); \
			vec4 f_d = textureLod(TEXTURE, SPOT - f_right * 3.0 + f_down, 0.0); \
			float f_solid = f_a.a + f_b.a + f_c.a + f_d.a; \
			INTO = vec4((f_a.rgb * f_a.a + f_b.rgb * f_b.a + f_c.rgb * f_c.a + f_d.rgb * f_d.a) / max(f_solid, 0.001), f_solid * 0.25); \
		} \
	}
