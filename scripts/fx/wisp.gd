extends RefCounted
## How a small soft light looks that flies over the ground with a thin tail behind it: the blue one that shows the way (way_light.gd) and
## the green ones that carry points to Lofi (points_flow.gd). (No class_name: whoever uses it preloads it.)

const DOT := preload("res://art/fx/glow_soft.png")
const ICE := [Color(0.20, 0.60, 1.0), Color(0.45, 0.80, 1.0), Color(0.90, 0.98, 1.0)]        ## its glow, its tail, its heart: deep enough to be seen on snow
const GREEN := [Color(0.06, 0.74, 0.38), Color(0.31, 0.92, 0.55), Color(0.88, 1.0, 0.90)]    ## his blade's green


## On the CanvasItem `n`, from its _draw. tail: where the light is and where it was just before (n's own px, the newest first). ground: the glow
## it throws on the floor under it (Vector2.INF = none). a: how much of it is there. size: 1 = 118 px of glow.
static func paint(n: CanvasItem, tail: PackedVector2Array, ground: Vector2, a: float, size: float, colors: Array) -> void:
	if tail.is_empty() or a <= 0.0:
		return
	if ground != Vector2.INF:
		blot(n, ground, Vector2(190, 84) * size, Color(colors[0], 0.30 * a))
	var many := float(tail.size())
	for k in range(tail.size() - 1, 0, -1):
		var f := 1.0 - k / many
		blot(n, tail[k], Vector2.ONE * lerpf(10.0, 36.0, f) * size, Color(colors[1], 0.30 * f * a))
	if tail.size() > 2:
		var ink := PackedColorArray()
		for k in tail.size():
			ink.append(Color((colors[2] as Color).lerp(colors[1], 0.25), 0.60 * a * (1.0 - k / many)))
		n.draw_polyline_colors(tail, ink, 3.0 * size, true)
	blot(n, tail[0], Vector2(118, 118) * size, Color(colors[0], 0.52 * a))
	blot(n, tail[0], Vector2(48, 48) * size, Color(colors[1], 0.90 * a))
	blot(n, tail[0], Vector2(26, 26) * size, Color(colors[2], a))


static func blot(n: CanvasItem, at: Vector2, s: Vector2, c: Color) -> void:
	n.draw_texture_rect(DOT, Rect2(at - s * 0.5, s), false, c)
