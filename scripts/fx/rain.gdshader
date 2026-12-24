shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/fx/wind.gdshaderinc"
// Rain over the whole screen, drawn like the falling snow (snowfall.gdshader): nothing is remembered, every drop's place comes from a
// random number and the time. Three depths of slanted streaks, and small flat splash rings on the ground, which belong to the world.

uniform vec2 cam = vec2(0.0);
uniform vec2 screen = vec2(1280.0, 720.0);
uniform float amount = 1.0;                 // 0 = dry, 1 = steady rain, up to 1.6 in a storm
uniform float slant = 0.24;                 // sideways per px down

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float streaks(vec2 px, float wide, float tall, float speed, float len, float thick, float parallax, float seed) {
	vec2 p = px + cam * parallax;
	p.x -= p.y * slant;                     // along the fall
	float col = floor(p.x / wide);
	float r = hash(vec2(col, seed));
	float y = p.y - TIME * speed * (0.85 + 0.3 * r) + r * 977.0;
	float row = floor(y / tall);
	float r2 = hash(vec2(col * 1.7 + seed, row));
	float here = step(1.0 - 0.62 * min(amount, 1.4), r2);
	float at = fract(y / tall) * tall;
	float x = abs(fract(p.x / wide) - 0.25 - 0.5 * hash(vec2(row, col + seed))) * wide;
	float l = len * (0.6 + 0.8 * r2);
	return here * smoothstep(thick, thick * 0.35, x) * smoothstep(0.0, l * 0.7, at) * (1.0 - smoothstep(l * 0.9, l, at));
}

float splashes(vec2 px, float cell, float seed) {
	vec2 p = (px + cam) / vec2(cell, cell * 0.62);
	vec2 id = floor(p);
	float when = TIME * 1.9 + hash(id + seed) * 7.0;
	float turn = floor(when);
	float t = fract(when);
	float here = step(1.0 - 0.42 * min(amount, 1.3), hash(id * 1.3 + turn * 0.37 + seed));
	vec2 c = vec2(hash(id + turn + seed), hash(id * 2.1 + turn - seed)) * 0.7 + 0.15;
	vec2 d = (fract(p) - c) * vec2(cell, cell * 0.62 * 2.0);
	float rad = mix(1.5, 9.0, sqrt(t));
	float ring = smoothstep(1.5, 0.4, abs(length(d) - rad));
	return here * ring * (1.0 - t) * (1.0 - t);
}

void fragment() {
	vec2 px = UV * screen;
	float gust = wind_at(cam.x + px.x - 640.0, TIME) * 26.0;
	vec2 q = px + vec2(gust * px.y / screen.y, 0.0);
	float a = 0.0;
	a += streaks(q, 9.0, 150.0, 1050.0, 46.0, 0.75, 0.6, 3.0) * 0.30;     // far
	a += streaks(q, 17.0, 230.0, 1350.0, 78.0, 1.05, 0.9, 11.0) * 0.42;   // middle
	a += streaks(q, 46.0, 420.0, 1750.0, 130.0, 1.5, 1.2, 23.0) * 0.5;    // near
	a += (splashes(px, 34.0, 1.0) + splashes(px + 13.0, 47.0, 5.0)) * 0.55;
	COLOR = vec4(0.78, 0.86, 0.97, clamp(a * min(amount * 1.4, 1.0), 0.0, 0.85));
}
