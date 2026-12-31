// How the drawing of a character is read (31 Dec 2026, for a smaller download: the drawing files no longer carry shrunken copies of every sheet, tools/squeeze_packs.mjs).
// Where one px of the screen covers more than one px of the drawing, because the camera sits far back or the window is small, it takes the drawing at four spots of that
// px instead of one. That comes nearer to a perfect picture than the copies did (tools/probe_fine.gd). Where the drawing is shown at its own size or larger, it reads once.
//   vec4 c; FINE(c, UV)
// (FINE is a macro, because the engine without a screen, as in the tests, can't hand TEXTURE to a function. And it stays on one line: with Windows' line endings, as Git makes
// them there, Godot can't read a macro that goes on over the next line.)

// So many px of the drawing lie on one px of the screen.
float fine_covers(vec2 right, vec2 down, vec2 size) {
	return max(length(right * size), length(down * size));
}

// How far the four spots lie apart: it sets in gently, so nothing jumps while the camera moves back.
float fine_far(float covers) {
	return min((covers - 1.0) * 8.0, 1.0) * 0.125;
}

// What is see-through has no say in the colour.
vec4 fine_mean(vec4 a, vec4 b, vec4 c, vec4 d) {
	float solid = a.a + b.a + c.a + d.a;
	return vec4((a.rgb * a.a + b.rgb * b.a + c.rgb * c.a + d.rgb * d.a) / max(solid, 0.001), solid * 0.25);
}

#define FINE_LOOK(SPOT) textureLod(TEXTURE, SPOT, 0.0)
#define FINE_FOUR(SPOT, R, D) fine_mean(FINE_LOOK(SPOT - R - D * 3.0), FINE_LOOK(SPOT + R * 3.0 - D), FINE_LOOK(SPOT + R + D * 3.0), FINE_LOOK(SPOT - R * 3.0 + D))
#define FINE(INTO, SPOT) { vec2 f_r = dFdx(SPOT); vec2 f_d = dFdy(SPOT); float f_n = fine_covers(f_r, f_d, vec2(textureSize(TEXTURE, 0))); if (f_n <= 1.0) { INTO = FINE_LOOK(SPOT); } else { f_r *= fine_far(f_n); f_d *= fine_far(f_n); INTO = FINE_FOUR(SPOT, f_r, f_d); } }
