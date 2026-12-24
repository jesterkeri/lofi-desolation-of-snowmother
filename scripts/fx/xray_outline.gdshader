shader_type canvas_item;
// The outline of somebody who is hidden: a thin pale ring just outside his
// silhouette, only where the thing in front of him is solid. Fed by scripts/world/see_through.gd, which lays his current drawing over the
// thing that hides him.

uniform vec4 line_color : source_color = vec4(0.80, 0.89, 1.0, 1.0);
uniform vec4 on_snow : source_color = vec4(0.13, 0.22, 0.46, 1.0);   // a pale line would be lost on something bright
uniform float opacity = 0.6;
uniform float width_px = 3.0;     // ring width in px of his sheet (about 2.5 game px)
uniform float amount = 1.0;       // fades the outline in and out
uniform vec4 drawing = vec4(0.0, 0.0, 1.0, 1.0);   // his drawing's own part of its sheet (from, to): the neighbours don't count
uniform sampler2D thing : filter_linear;           // what hides him ...
uniform vec3 thing_x = vec3(1.0, 0.0, 0.0);        // ... and how a place in the world lands on it (0 to 1 across, down)
uniform vec3 thing_y = vec3(0.0, 1.0, 0.0);
uniform vec4 thing_part = vec4(0.0, 0.0, 1.0, 1.0);   // which part of its picture it is (somebody who moves is a piece of a big sheet: cover.gd)

varying vec2 place;

#define SOLID(u) (texture(TEXTURE, u).a * step(drawing.x, (u).x) * step((u).x, drawing.z) * step(drawing.y, (u).y) * step((u).y, drawing.w))

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 on = vec2(dot(thing_x, vec3(place, 1.0)), dot(thing_y, vec3(place, 1.0)));
	vec4 front = texture(thing, on);
	float covered = front.a * step(thing_part.x, on.x) * step(on.x, thing_part.z) * step(thing_part.y, on.y) * step(on.y, thing_part.w);
	vec2 d = TEXTURE_PIXEL_SIZE * width_px;
	float m = SOLID(UV + vec2(d.x, 0.0));
	m = max(m, SOLID(UV - vec2(d.x, 0.0)));
	m = max(m, SOLID(UV + vec2(0.0, d.y)));
	m = max(m, SOLID(UV - vec2(0.0, d.y)));
	m = max(m, SOLID(UV + d * 0.7071));
	m = max(m, SOLID(UV - d * 0.7071));
	m = max(m, SOLID(UV + vec2(d.x, -d.y) * 0.7071));
	m = max(m, SOLID(UV + vec2(-d.x, d.y) * 0.7071));
	float ring = clamp(m - SOLID(UV), 0.0, 1.0);
	vec3 line = mix(line_color.rgb, on_snow.rgb, smoothstep(0.42, 0.62, dot(front.rgb, vec3(0.3, 0.59, 0.11))));
	COLOR = vec4(line, ring * opacity * amount * covered);
}
