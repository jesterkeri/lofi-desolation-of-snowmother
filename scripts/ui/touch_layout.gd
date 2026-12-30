class_name TouchLayout
## Where the phone controls sit and how big they are, set by the player in the control editor and kept on the phone (user://touch_layout.cfg, which the
## web build keeps in the browser's storage). Each control is kept as an offset from the screen's bottom edge and from its nearer side (left or right), so
## a layout made on one phone still sits right on a wider or narrower one (the game screen is always 720 high). "move" is the thumbstick: its resting ring
## (the stick still appears under the thumb wherever it lands on that side).

const FILE := "user://touch_layout.cfg"
const NAMES := ["move", "attack", "roll", "dash", "sprint", "vine", "tornado", "golem", "flask", "talk"]
## size at scale 1 (radius in screen px); the stick's knob is KNOB_R
const BASE_R := {"move": 92.0, "attack": 74.0, "roll": 50.0, "dash": 46.0, "sprint": 42.0, "vine": 44.0, "tornado": 44.0, "golem": 44.0, "flask": 44.0, "talk": 46.0}
const KNOB_R := 38.0
const MIN_SCALE := 0.6
const MAX_SCALE := 1.6
const MIN_OPACITY := 0.35
## the starting layout: offset from the bottom edge (y) and the given side (x, px in from that side)
const DEFAULTS := {
	"move": {"x": 190.0, "y": 175.0, "right": false},
	"attack": {"x": 150.0, "y": 145.0, "right": true},
	"roll": {"x": 322.0, "y": 104.0, "right": true},             # round the attack button, the everyday dodge nearest the thumb
	"dash": {"x": 286.0, "y": 246.0, "right": true},
	"sprint": {"x": 146.0, "y": 324.0, "right": true},
	"vine": {"x": 264.0, "y": 362.0, "right": true},             # once he has bought the vines
	"tornado": {"x": 146.0, "y": 434.0, "right": true},          # once he has bought the tornado: beside the vines, over the sprint
	"golem": {"x": 264.0, "y": 474.0, "right": true},            # once he has bought the golem: over the vines
	"flask": {"x": 382.0, "y": 332.0, "right": true},            # his flask, in the story
	"talk": {"x": 424.0, "y": 218.0, "right": true},
}

static var spots := {}                 ## name -> {"x", "y", "right", "scale"}
static var opacity := 1.0              ## all controls (1 = as drawn)
static var _loaded := false


static func ensure_loaded() -> void:
	if not _loaded:
		read()


static func read() -> void:
	_loaded = true
	reset()
	var cf := ConfigFile.new()
	if cf.load(FILE) != OK or not cf.has_section("roll"):        # (a layout from before the roll had a button: its spots overlap now)
		return
	opacity = clampf(float(cf.get_value("all", "opacity", 1.0)), MIN_OPACITY, 1.0)
	for n in NAMES:
		if cf.has_section(n):
			spots[n] = {
				"x": float(cf.get_value(n, "x", DEFAULTS[n]["x"])),
				"y": float(cf.get_value(n, "y", DEFAULTS[n]["y"])),
				"right": bool(cf.get_value(n, "right", DEFAULTS[n]["right"])),
				"scale": clampf(float(cf.get_value(n, "scale", 1.0)), MIN_SCALE, MAX_SCALE),
			}


## Back to the starting layout (not saved until save()).
static func reset() -> void:
	spots = {}
	for n in NAMES:
		var d: Dictionary = DEFAULTS[n]
		spots[n] = {"x": d["x"], "y": d["y"], "right": d["right"], "scale": 1.0}
	opacity = 1.0


static func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("all", "opacity", opacity)
	for n in NAMES:
		var p: Dictionary = spots[n]
		for k in ["x", "y", "right", "scale"]:
			cf.set_value(n, k, p[k])
	cf.save(FILE)


## Forget the saved file too (tests).
static func forget() -> void:
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)
	_loaded = false
	ensure_loaded()


## The controls this player has: the vines and the tornado get their buttons once Lofi has bought them, the flask where he carries one.
static func shown() -> Array:
	return NAMES.filter(func(n: String) -> bool: return (n != "vine" or Vines.known()) and (n != "tornado" or Tornado.known()) and (n != "golem" or Golem.known()) and (n != "flask" or Lofi.flasks_full > 0))


static func centre(n: String, screen: Vector2) -> Vector2:
	ensure_loaded()
	var p: Dictionary = spots[n]
	var x: float = screen.x - p["x"] if p["right"] else p["x"]
	return Vector2(x, screen.y - p["y"])


static func scale_of(n: String) -> float:
	ensure_loaded()
	return spots[n]["scale"]


static func radius(n: String) -> float:
	return BASE_R[n] * scale_of(n)


## Puts a control's centre at `pos`, kept whole on the screen; it counts from the nearer side from now on.
static func place(n: String, pos: Vector2, screen: Vector2) -> void:
	ensure_loaded()
	var r := radius(n)
	pos.x = clampf(pos.x, r, screen.x - r)
	pos.y = clampf(pos.y, r, screen.y - r)
	var right := pos.x > screen.x * 0.5
	spots[n]["right"] = right
	spots[n]["x"] = screen.x - pos.x if right else pos.x
	spots[n]["y"] = screen.y - pos.y


static func set_scale(n: String, s: float, screen: Vector2) -> void:
	ensure_loaded()
	var c := centre(n, screen)
	spots[n]["scale"] = clampf(s, MIN_SCALE, MAX_SCALE)
	place(n, c, screen)                  # a bigger control near an edge moves in to stay whole


static func set_opacity(a: float) -> void:
	ensure_loaded()
	opacity = clampf(a, MIN_OPACITY, 1.0)


## Which side the thumbstick lives on (a free touch on that side moves him, on the other side it aims).
static func stick_on_left(screen: Vector2) -> bool:
	return centre("move", screen).x < screen.x * 0.5
