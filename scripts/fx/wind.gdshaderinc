// One wind for the whole village. A steady breeze plus gust fronts that travel left to right across the world, so things further right feel a gust a
// moment later. Every swaying thing (cloth, trees) and the falling snow read the same function with their own world x, then answer it with their own
// stiffness, lag and flutter.

float wind_at(float world_x, float t) {
	float p = world_x / 1100.0 - t * 0.18;                 // gust fronts move right about 200 px a second
	float g = 0.5 + 0.5 * sin(p * 6.2831853);
	g = g * g * g;                                          // short strong gusts, longer calm between
	float g2 = 0.5 + 0.5 * sin(p * 2.3 * 6.2831853 + 1.7);
	float breeze = 0.35 + 0.12 * sin(t * 0.43);
	return breeze + 0.75 * g + 0.25 * g2 * g2;              // about 0.25 .. 1.35
}
