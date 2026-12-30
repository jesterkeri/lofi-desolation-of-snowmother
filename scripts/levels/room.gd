class_name Room
extends Node2D
## A playable top-down room. Sets the player's camera limits to the room's edges, and puts him where he arrives when
## he came through a LevelExit (the village bridge <-> the training yard).

const LEVELS := ["res://scenes/levels/VillageSquare.tscn", "res://scenes/survival/Survival.tscn", "res://scenes/levels/TestRoom.tscn"]

@export var room_width := 2400
@export var room_height := 1500
@export var margin := 120   ## How far past the walls the camera may show (cliff tops and edges).
@export var top_extra := 180  ## Extra room above the top edge for tall cliff tops (0 for a painted ground plate).
## One map made of several paintings (the village and the training yard). The camera never shows past them (no blank corners, in any window shape) and
## never jumps. Away from a link it keeps inside the painting Lofi is in. Along a link (the path from one painting to the next) it lines up with the strip
## both paintings cover, zooming in a touch so the view fits it, slides along that strip, then settles into the next painting. It is all worked out from
## where he stands, so the camera only moves as he moves, at about his pace.
@export var zones: Array[Rect2] = []
@export var link_zones: Array[Vector2i] = []               ## the two zones each link joins (from, to)
@export var link_rails: Array[PackedVector2Array] = []     ## each link's path, from the first zone to the second
## Where along each rail (arc lengths) the camera starts changing over and has settled in the next painting. In
## between it lines up, slides and settles, each part getting a share of the path as long as the camera's move in it
## (worked out for the window's shape), so the camera keeps an even pace.
@export var link_spans: Array[Vector2] = []
@export var link_min_ramp := 300.0  ## the least stretch of a link's path over which the view is squeezed to the strip:
## where the camera hardly moves to line up (the street, 20 Dec), the squeeze used to fall into a few pixels of path and
## the view jumped for Lofi walking past beside the path
@export var link_reach := Vector2(200, 480)   ## how far from a rail its link still steers the camera (fully .. not at all)
## The same per link where it differs (missing = link_reach): two links whose reaches overlap where their frames differ
## much make the camera hurry there (21 Dec: the street's path, started further back, reached up the stairs into the
## yard path's reach)
@export var link_reaches: Array[Vector2] = []
@export var camera_follow := 8.0              ## how quickly the camera catches up (the same feel as Camera2D smoothing)

## The HUD for a story area. Empty = no HUD here (survival adds its
## own).
@export var hud_area := ""
@export var hud_objective := ""
@export var hud_map := ""                                  ## the map painting (res:// path)
@export var hud_map_rect := Rect2()                        ## the world area the map painting covers
@export var hud_fires := PackedVector2Array()              ## save fires, marked on the map
var hud: StoryHud

var _player: Node2D
var _zone := -1
var _cam_c := Vector2.ZERO                    ## where the camera looks (smoothed)
var _cam_z := 1.0                             ## its zoom (smoothed)
var _cam_off := Vector2(0, -60)               ## the camera's spot over his feet
var guest := Vector2.INF                      ## a scene shows this spot instead of him (BossFight); INF = him
var guest_pace := 3.0                         ## how quickly the camera goes there and back
var drift := Vector2.ZERO                     ## px: it looks so far past him, towards what his golem does just now (Golem._lean_along)
var _coming_home := 0.0
var wide := 1.0                               ## how far back the camera sits against usual (under 1 = further: the mammoth is big)
var company := 1.0                            ## ... and how far while Lofi's golem is with him (the further of the two counts)
var _back := 1.0
var _plans := {}                              ## each link's camera path, per window size
var _boxes: Array[Rect2] = []                 ## where each link's path can have a say at all
var _wide := {}                               ## zone -> the zone that is the same painting, but goes on further (join)


func _ready() -> void:
	LateArt.ensure()
	var player := find_child("Lofi", true, false) as Node2D
	if player == null:
		return
	if LevelExit.arrival != "":
		var mark := find_child(LevelExit.arrival, true, false) as Node2D
		LevelExit.arrival = ""
		if mark:
			player.global_position = mark.global_position
			if mark.has_meta("face") and player.has_method("face_toward"):
				player.face_toward(mark.get_meta("face"))
	_player = player
	if hud_area != "" and player is Lofi:
		hud = StoryHud.new()
		add_child(hud)
		hud.bind(player as Lofi)
		hud.set_area(hud_area)
		hud.set_objective(hud_objective)
		if hud_map != "":
			var marks: Array[Dictionary] = []
			for f in hud_fires:
				marks.append({"at": f, "kind": "fire"})
			hud.set_map(load(hud_map), hud_map_rect, marks)
	_cam_off = (player.get_node("Camera2D") as Camera2D).position
	if not zones.is_empty():
		_update_camera(0.0, true)
		# the window can change shape while the game is paused (the menu is open, or a phone turns), and the per-frame
		# fit does not run then: refit on the resize itself, or the paintings end and black shows
		get_viewport().size_changed.connect(_refit_camera)
		return
	if room_width <= 0:
		return  # room_width 0 = no camera limits
	var cam: Camera2D = player.get_node("Camera2D")
	cam.limit_left = -margin
	cam.limit_right = room_width + margin
	cam.limit_top = -margin - top_extra
	cam.limit_bottom = room_height + margin
	cam.reset_smoothing()


## A land whose pictures come later (Outland): its stretch joins the paintings the camera knows, and it gets its ways there.
## An old painting may go on further beside it from now on: away from its old ways the camera follows him there too.
func join(land: Outland) -> void:
	var own := zones.size()
	zones.append(land.zone)
	if land.widens >= 0:
		_wide[land.widens] = zones.size()
		zones.append(land.widened)
	var at := {-1: own, -2: own + 1}
	while link_reaches.size() < link_rails.size():
		link_reaches.append(link_reach)
	for i in land.rails.size():
		var z := land.rail_zones[i]
		var long := 0.0
		for k in land.rails[i].size() - 1:
			long += land.rails[i][k].distance_to(land.rails[i][k + 1])
		link_zones.append(Vector2i(at.get(z.x, z.x), at.get(z.y, z.y)))
		link_rails.append(land.rails[i])
		link_spans.append(Vector2(0, long))
		link_reaches.append(land.rail_reaches[i])
	_plans.clear()
	_boxes.clear()


func _physics_process(delta: float) -> void:     # with Lofi's movement
	if not zones.is_empty() and is_instance_valid(_player):
		_update_camera(delta, false)


func _refit_camera() -> void:
	if zones.is_empty() or not is_instance_valid(_player) or not is_inside_tree():
		return
	_update_camera(0.0, true)
	(_player.get_node("Camera2D") as Camera2D).force_update_scroll()


func _update_camera(delta: float, snap: bool) -> void:
	var cam: Camera2D = _player.get_node("Camera2D")
	var vp := cam.get_viewport_rect().size
	var at: Vector2 = _player.global_position
	var eye := cam.global_position
	var pace := camera_follow
	if guest.is_finite():
		eye = guest + (eye - at)
		at = guest
		pace = guest_pace
		_coming_home = 1.0
	elif _coming_home > 0.0:                    # back to him: slowly at first, then as always
		_coming_home = maxf(_coming_home - delta / 1.3, 0.0)
		pace = lerpf(camera_follow, guest_pace, _coming_home)
	eye += drift
	_back = minf(wide, company) if snap else lerpf(_back, minf(wide, company), 1.0 - exp(-1.6 * delta))
	var want := _frame(at, eye, vp)             # (centre x, centre y, zoom)
	var k := 1.0 if snap else 1.0 - exp(-pace * delta)
	_cam_c = _cam_c.lerp(Vector2(want.x, want.y), k)
	_cam_z = lerpf(_cam_z, want.z, k)
	var z := _cover_zoom(_cam_c, _cam_z, vp)    # the smoothed view must not show past the paintings either
	var half := vp / (2.0 * z)
	cam.zoom = Vector2.ONE * z
	cam.limit_smoothed = false                  # the limits ARE the view: the smoothing is done here
	cam.limit_left = int(round(_cam_c.x - half.x))
	cam.limit_right = int(round(_cam_c.x + half.x))
	cam.limit_top = int(round(_cam_c.y - half.y))
	cam.limit_bottom = int(round(_cam_c.y + half.y))
	if snap:
		cam.reset_smoothing()


## Where the camera wants to look, and its zoom, for Lofi standing at p (target = the camera's own spot over him).
func _frame(p: Vector2, target: Vector2, vp: Vector2) -> Vector3:
	var hits: Array[int] = []
	var prs: Array[Vector2] = []
	if _boxes.size() != link_rails.size():
		_boxes.clear()
		for i in link_rails.size():
			var box := Rect2(link_rails[i][0], Vector2.ZERO)
			for q in link_rails[i]:
				box = box.expand(q)
			_boxes.append(box.grow(_reach(i).y + 4.0))
	for i in link_rails.size():
		if not _boxes[i].has_point(p):
			continue
		var pr := _project(link_rails[i], p)
		if pr.y < _reach(i).y:
			hits.append(i)
			prs.append(pr)
	if hits.size() == 1:
		return _link_frame(hits[0], prs[0], target, vp)
	if hits.size() > 1:
		# within reach of two links' paths at once: a blend by how near he is to each, so nothing jumps where the nearer
		# one changes over (keep their reaches apart where the frames differ much: see link_reaches)
		var sum := Vector3.ZERO
		var wsum := 0.0
		var best_w := -1.0
		var best_zone := _zone
		for n in hits.size():
			var w := maxf(_near(hits[n], prs[n].y), 0.0001)
			var f := _link_frame(hits[n], prs[n], target, vp)
			if w > best_w:
				best_w = w
				best_zone = _zone
			sum += f * w
			wsum += w
		_zone = best_zone
		return sum / wsum
	_pick_zone(p)
	var r := zones[_wide.get(maxi(_zone, 0), maxi(_zone, 0))]
	var z := _fit_zoom(r, vp)
	var c := _clamp_c(r, target, vp / (2.0 * z))
	return Vector3(c.x, c.y, z)


## Along a link: the camera runs along its own path at an even pace (lined up with the strip both paintings cover, slid
## along it, settled into the next painting), carries Lofi's own steps to either side of the rail on top, and is held
## to where the view stays on the paintings at that point.
func _link_frame(i: int, pr: Vector2, target: Vector2, vp: Vector2) -> Vector3:
	var za := zones[link_zones[i].x]
	var zb := zones[link_zones[i].y]
	var plan := _link_plan(i, vp)
	var cuts: Vector4 = plan["cuts"]
	var keys: Array = plan["keys"]
	var j: int = plan["j"]
	var mid: float = plan["mid"]
	var s := pr.x
	var a := [_ramp(s, cuts.x, cuts.y), _ramp(s, cuts.y, cuts.z), _ramp(s, cuts.z, cuts.w)]
	var seg := 0 if s < cuts.y else (1 if s < cuts.z else 2)
	var key: Vector3 = (keys[seg] as Vector3).lerp(keys[seg + 1], a[seg])
	if s > cuts.w:                               # past the slide (a link whose slide ends before its path does, like the
		var zb0: float = plan["zb0"]               # street's): plain following in the second painting, from the same key
		var kb := _clamp_c(zb, _rail_at(link_rails[i], s) + _cam_off, vp / (2.0 * zb0))
		key = Vector3(kb.x, kb.y, zb0)
	var z := key.z
	var half := vp / (2.0 * z)
	var lo := za.position + half
	var hi := za.end - half
	# the strip both paintings cover, across the way: the view keeps inside it there. Where it is no wider than the view
	# it is pinned to its middle; where it is wider (the street's, once the square was painted on below, 21 Dec) the
	# camera follows him within it
	var both := za.intersection(zb)
	var s_lo := both.position[j] + half[j]
	var s_hi := both.end[j] - half[j]
	if s_lo >= s_hi:
		s_lo = mid
		s_hi = mid
	var ease := 0.0                              # how far it is squeezed toward the strip (seg 0 and 2; on the strip it is all of it)
	if seg == 1:                                 # on the strip: anywhere along it, the other way kept to it
		lo = lo.lerp(zb.position + half, a[1])
		hi = hi.lerp(zb.end - half, a[1])
		lo[j] = s_lo
		hi[j] = s_hi
	else:
		if seg == 2:
			lo = zb.position + half
			hi = zb.end - half
		ease = a[0] if seg == 0 else 1.0 - a[2]
		if absf(lo[j] - s_lo) + absf(hi[j] - s_hi) < 3000.0:      # paintings of about one size: their limits run together
			lo[j] = lerpf(lo[j], s_lo, ease)
			hi[j] = lerpf(hi[j], s_hi, ease)
			ease = 0.0
	# his steps to either side of the path carried on top of the path's camera, measured from where that camera is held:
	# where the path runs along a painting's edge its camera is held at the edge, and his whole distance from the path
	# used to be added to that held spot, so the camera ran against him (21 Dec, the street, Lofi above its path)
	var u := _rail_at(link_rails[i], s) + _cam_off
	var c := Vector2.ZERO
	for k in 2:
		c[k] = _held(Vector2(key.x, key.y)[k], target[k], u[k], lo[k], hi[k])
	if ease > 0.0:                               # the strip eases in as a second framing beside the free one (23 Dec, the open land: its
		c[j] = lerpf(c[j], _held(Vector2(key.x, key.y)[j], target[j], u[j], s_lo, s_hi), ease)     # upper limit used to run 4000 px in 350 px of path)
	# off to the side of the path: ease back to plain following in the painting on that side
	var near := _near(i, pr.y)
	# which painting's own framing to ease back to, off to the side of the path: it follows the slide (a blend, not a
	# switch, so nothing jumps where both paintings cover him), and leans fully to the other painting as he nears the
	# edge of one (20 Dec, the street: the old halfway switch jumped the view for Lofi beside the path). Where it leans
	# toward the next painting, the edge of the reach must lie off the floor (see link_reaches), or the lean drops there
	var wb := _ramp(s, cuts.y, cuts.z)
	wb = lerpf(1.0, wb, _inside(za, target, 240.0))
	wb = lerpf(0.0, wb, _inside(zb, target, 240.0))
	_zone = link_zones[i].y if wb >= 0.5 else link_zones[i].x
	if near < 1.0:
		var za0: float = plan["za0"]
		var zb0: float = plan["zb0"]
		var cf := _clamp_c(za, target, vp / (2.0 * za0)).lerp(_clamp_c(zb, target, vp / (2.0 * zb0)), wb)
		var zf := lerpf(za0, zb0, wb)
		c = cf.lerp(c, near)
		z = lerpf(zf, z, near)
	return Vector3(c.x, c.y, z)


## One axis of the camera beside a path: the path's own camera (key) and his steps from the path, kept between lo and hi.
static func _held(key: float, at: float, u: float, lo: float, hi: float) -> float:
	if lo > hi:
		return (lo + hi) * 0.5
	var cu := clampf(u, lo, hi)                  # where the path's camera is held on this axis
	var d := at - u
	if u > cu:                                   # held back from going further: steps back count from the held spot
		d = maxf(at - u, 0.0) + minf(at - cu, 0.0)
	elif u < cu:
		d = minf(at - u, 0.0) + maxf(at - cu, 0.0)
	return clampf(key + d, lo, hi)


## How fully link i steers the camera for Lofi this far from its path: 1 near it, 0 at the edge of its reach.
func _near(i: int, d: float) -> float:
	var r := _reach(i)
	return 1.0 - clampf((d - r.x) / (r.y - r.x), 0.0, 1.0)


func _reach(i: int) -> Vector2:
	return link_reaches[i] if i < link_reaches.size() else link_reach


## 1 well inside the painting, falling to 0 at its edge (and outside it), over `band` px.
static func _inside(r: Rect2, p: Vector2, band: float) -> float:
	var d := minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y))
	return clampf(d / band, 0.0, 1.0)


## The camera's path along a link for this window: four stops (start, lined up, slid across, settled) and where they
## fall along the rail, each stretch as long as the camera's move in it so the camera keeps an even pace.
func _link_plan(i: int, vp: Vector2) -> Dictionary:
	var key := "%d %d %d" % [i, int(vp.x), int(vp.y)]
	if _plans.has(key):
		return _plans[key]
	var za := zones[link_zones[i].x]
	var zb := zones[link_zones[i].y]
	var both := za.intersection(zb)
	var j := 1 if vp.y / both.size.y <= vp.x / both.size.x else 0   # the axis squeezed to the strip (y: it runs across)
	var za0 := _fit_zoom(za, vp)
	var zb0 := _fit_zoom(zb, vp)
	var zs := maxf(maxf(za0, zb0), vp[j] / (both.size[j] - 2.0))
	var rail := link_rails[i]
	var span := link_spans[i]
	# the height (or the side) the slide runs at: inside the strip, as near Lofi's own as it allows (21 Dec, the street:
	# its strip's middle sat 60 px above the square's own framing, so Lofi on the lower snow slid down to the screen's
	# bottom edge; where the strip is no wider than the view, as on the yard link, this is its middle)
	var hs0 := vp / (2.0 * zs)
	var mid_lo := both.position[j] + hs0[j]
	var mid_hi := both.end[j] - hs0[j]
	var mid := (mid_lo + mid_hi) * 0.5
	if mid_lo < mid_hi:
		mid = clampf(_rail_at(rail, (span.x + span.y) * 0.5)[j] + _cam_off[j], mid_lo, mid_hi)
	var cuts := Vector4(span.x, lerpf(span.x, span.y, 0.3), lerpf(span.x, span.y, 0.75), span.y)
	var keys: Array[Vector3] = []
	for n in 4:
		var hs := vp / (2.0 * zs)
		var k0 := _clamp_c(za, _rail_at(rail, cuts.x) + _cam_off, vp / (2.0 * za0))
		var k1 := _clamp_c(za, _rail_at(rail, cuts.y) + _cam_off, hs)
		var k2 := _clamp_c(zb, _rail_at(rail, cuts.z) + _cam_off, hs)
		var k3 := _clamp_c(zb, _rail_at(rail, cuts.w) + _cam_off, vp / (2.0 * zb0))
		k1[j] = mid
		k2[j] = mid
		keys = [Vector3(k0.x, k0.y, za0), Vector3(k1.x, k1.y, zs), Vector3(k2.x, k2.y, zs), Vector3(k3.x, k3.y, zb0)]
		if n == 3:
			break
		var d1 := k0.distance_to(k1) + (vp / (2.0 * za0) - hs).length()
		var d2 := k1.distance_to(k2)
		var d3 := k2.distance_to(k3) + (vp / (2.0 * zb0) - hs).length()
		var total := maxf(d1 + d2 + d3, 1.0)
		cuts.y = span.x + (span.y - span.x) * d1 / total
		cuts.z = cuts.y + (span.y - span.x) * d2 / total
		var ramp := minf(link_min_ramp, (span.y - span.x) * 0.25)
		# each stretch keeps some path (a very tall window's zoom change could take it all and leave the slide less than
		# none, 21 Dec)
		cuts.y = clampf(cuts.y, span.x + ramp, span.y - 2.0 * ramp)
		cuts.z = clampf(cuts.z, cuts.y + 1.0, span.y - ramp)
	var plan := {"j": j, "mid": mid, "za0": za0, "zb0": zb0, "zs": zs, "cuts": cuts, "keys": keys}
	_plans[key] = plan
	return plan


static func _rail_at(rail: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for k in rail.size() - 1:
		var l := rail[k].distance_to(rail[k + 1])
		if s <= acc + l:
			return rail[k].lerp(rail[k + 1], clampf((s - acc) / l, 0.0, 1.0))
		acc += l
	return rail[rail.size() - 1]


## Stays with the painting he is in while he is well inside it; switches once he has left it for another.
func _pick_zone(p: Vector2) -> void:
	if _zone >= 0 and zones[_zone].grow(-48.0).has_point(p):
		return
	for i in zones.size():
		if i != _zone and zones[i].grow(-48.0).has_point(p):
			_zone = i
			return
	if _zone < 0:
		_zone = 0


## The least zoom (no closer than Lofi's own camera_zoom) at which the view fits inside the painting.
func _fit_zoom(r: Rect2, vp: Vector2) -> float:
	var base: float = _player.tuning.camera_zoom if "tuning" in _player and _player.tuning else 1.0
	return maxf(base * _back, maxf(vp.x / r.size.x, vp.y / r.size.y))


func _clamp_c(r: Rect2, c: Vector2, half: Vector2) -> Vector2:
	var out := c
	for a in 2:
		var lo := r.position[a] + half[a]
		var hi := r.end[a] - half[a]
		out[a] = (lo + hi) * 0.5 if lo > hi else clampf(c[a], lo, hi)
	return out


## Zooms in only as far as needed for the view round c to stay on the paintings (a safety net: the frame above
## already keeps to them, this also covers the camera catching up and odd window shapes).
func _cover_zoom(c: Vector2, z: float, vp: Vector2) -> float:
	if _covered(Rect2(c - vp / (2.0 * z), vp / z).grow(-0.5)):
		return z
	var lo := z
	var hi := z * 4.0
	for n in 14:
		var mid := (lo + hi) * 0.5
		if _covered(Rect2(c - vp / (2.0 * mid), vp / mid).grow(-0.5)):
			hi = mid
		else:
			lo = mid
	return hi


## Is r wholly on the paintings? (r minus each painting in turn must come to nothing.)
func _covered(r: Rect2, i := 0) -> bool:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return true
	if i >= zones.size():
		return false
	var z := zones[i]
	if z.encloses(r):
		return true
	if not z.intersects(r):
		return _covered(r, i + 1)
	var top := maxf(r.position.y, z.position.y)
	var bottom := minf(r.end.y, z.end.y)
	var parts: Array[Rect2] = []
	if z.position.y > r.position.y:
		parts.append(Rect2(r.position.x, r.position.y, r.size.x, z.position.y - r.position.y))
	if z.end.y < r.end.y:
		parts.append(Rect2(r.position.x, z.end.y, r.size.x, r.end.y - z.end.y))
	if z.position.x > r.position.x:
		parts.append(Rect2(r.position.x, top, z.position.x - r.position.x, bottom - top))
	if z.end.x < r.end.x:
		parts.append(Rect2(z.end.x, top, r.end.x - z.end.x, bottom - top))
	for part in parts:
		if not _covered(part, i + 1):
			return false
	return true


## (how far along the rail the point nearest p is, p's distance from it)
static func _project(rail: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2(0.0, INF)
	var acc := 0.0
	for k in rail.size() - 1:
		var a := rail[k]
		var b := rail[k + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < best.y:
			best = Vector2(acc + a.distance_to(q), d)
		acc += a.distance_to(b)
	return best


static func _ramp(s: float, a: float, b: float) -> float:
	return clampf((s - a) / (b - a), 0.0, 1.0)


## F2 goes round the levels while we build: the village (with the training yard), the test room, survival.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		var i := LEVELS.find(get_tree().current_scene.scene_file_path)   # (a mode like survival holds a level inside it)
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file.call_deferred(LEVELS[(i + 1) % LEVELS.size()])
