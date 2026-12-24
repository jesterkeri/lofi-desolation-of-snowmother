shader_type canvas_item;
#include "res://scripts/fx/wind.gdshaderinc"
// Falling snow over the whole screen (idea from Captain Greybox's devlog, 8 Dec: flakes need no memory; each one's
// place is worked out from a random number and the time). Three depths: far flakes small and slow, near flakes big
// and fast; all blown by the wind. cam = the camera's world position, so the snow belongs to the world (parallax).

uniform vec2 cam = vec2(0.0);
uniform vec2 wind = vec2(0.35, 1.0);       // drift: sideways, down
uniform float density = 0.55;              // share of cells that hold a flake
uniform float alpha = 0.85;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return vec2(hash(p), hash(p + 17.31));
}

float layer(vec2 px, float cell, float speed, float size, float parallax, float seed) {
	vec2 p = (px + cam * parallax) / cell;
	p -= wind * TIME * speed / cell;
	p.x += sin(TIME * 0.7 + p.y * 0.6 + seed) * 0.25;   // a little flutter
	p.x -= wind_at(cam.x + px.x - 640.0, TIME) * 0.5;     // pushed sideways by the same gusts as the cloth and trees
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;
	vec2 c = (hash2(id + seed) - 0.5) * 0.6;
	float here = step(1.0 - density, hash(id * 1.37 + seed * 3.1));
	float d = length(f - c) * cell;
	return here * (1.0 - smoothstep(size * 0.5, size, d));
}

void fragment() {
	vec2 px = FRAGCOORD.xy;
	float a = 0.0;
	a += layer(px, 46.0, 38.0, 2.0, 0.6, 1.0) * 0.55;    // far
	a += layer(px, 70.0, 70.0, 3.0, 0.85, 7.0) * 0.8;     // middle
	a += layer(px, 120.0, 120.0, 4.5, 1.15, 13.0);        // near
	COLOR = vec4(0.94, 0.97, 1.0, clamp(a, 0.0, 1.0) * alpha);
}
