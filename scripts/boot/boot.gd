extends Node
## The first thing that runs (autoload). In the browser the page has loaded the game's files before it starts the game (tools/web/index.loader.js). This
## opens them before the first level asks for a drawing. When the level stands, it draws every shader and effect once, still behind the loading picture,
## so nothing stutters the first time it shows in a fight. Then it tells the page.

const FX := "res://scripts/fx/"


func _init() -> void:
	LateArt.open_what_is_here()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Music.start(get_tree())
	for i in 3:
		await get_tree().process_frame
	var scene := get_tree().current_scene           # (none in the tests; the demo scenes are not a level)
	if scene is Room and not TitleScreen.shown_once and not _jump(scene as Room):
		TitleScreen.open(get_tree())                 # the village stands behind it, waiting
	if OS.has_feature("soak"):                       # only in the build that tools/web_soak.ps1 makes: a robot plays, to find faults
		add_child(load("res://tests/soak_player.gd").new())
	if not OS.has_feature("web"):
		return
	SaveLink.on_leave(func() -> void:                # he closes the page or goes somewhere else: his game is kept as it is now
		var story := get_tree().get_first_node_in_group("story") as Story
		if story:
			story.keep_quietly())
	var warm := warm_up()
	add_child(warm)
	for i in 3:
		await RenderingServer.frame_post_draw
	warm.queue_free()
	JavaScriptBridge.eval("window.LofiLoader && LofiLoader.ready()", true)


## On this computer only: http://localhost:4341/?at=5400,1650 starts there, without the menu (for trying places out).
func _jump(room: Room) -> bool:
	if not OS.has_feature("web"):
		return false
	# <site>/?judge: for whoever judges the game (Judge). This browser remembers that survival is open. (And whoever tries a wave or a place out on this computer needs no story either.)
	Judge.on = str(JavaScriptBridge.eval("(() => { const q = new URLSearchParams(location.search); return q.has('judge') || q.get('survival') === 'open' ? 'yes' : ''; })()", true)) == "yes"
	Judge.door = str(JavaScriptBridge.eval("window.LofiLoader ? LofiLoader.door : ''", true)) == "yes"
	Progress.open_to_all = str(JavaScriptBridge.eval("(() => { const q = new URLSearchParams(location.search); const judge = q.has('judge') || q.get('survival') === 'open'; try { if (judge) localStorage.setItem('lofi-survival', 'open'); if (localStorage.getItem('lofi-survival') === 'open') return 'yes'; } catch {} return judge || (['localhost', '127.0.0.1'].includes(location.hostname) && (q.has('wave') || q.has('level'))) ? 'yes' : ''; })()", true)) == "yes"
	Hunt.from_wave = maxi(int(str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('wave') || '') : ''", true))), 1)
	Survival.from_wave = maxi(int(str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('wave') || '') : ''", true))), 1)      # ?wave=6: survival begins there, in the canyon and in the hunt
	Growth.first = clampi(int(str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('level') || '') : ''", true))), 1, Growth.TOP)      # ?level=9: Lofi's
	Growth.level = Growth.first
	var great := str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('great') || '') : ''", true)).to_float()      # &great=3: the golem's great attacks every three seconds, for a single wolf too
	if great > 0.0:
		Golem.GREAT_EVERY = great
		Golem.GREAT_FOR = 1
	for id in str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('own') || '') : ''", true)).split(",", false):      # &own=vine,tornado
		Progress.given[id] = true
		Progress.owned[id] = true
		if id == "golem":                          # (on this computer he can be tried out before he is switched on for everybody)
			Golem.live = true
	var at := str(JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('at') || '') : ''", true))
	if at.count(",") != 1:
		return false
	SaveLink.off = true                              # trying a place out must not touch his game
	Progress.file = "user://try.json"
	Progress.forget()
	(room.find_child("Lofi", true, false) as Node2D).global_position = Vector2(float(at.get_slice(",", 0)), float(at.get_slice(",", 1)))
	var hour := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('hour') || ''", true))     # &hour=22: by night
	if hour.is_valid_float():
		DayNight.hour = float(hour)
	BossFight.weak = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('weak') || ''", true)) == "1"      # &weak=1: one blow beats the mammoth, to see the end
	Weather.forced = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('weather') || ''", true))     # &weather=rain
	var told := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('told') || ''", true))     # &told=called,training: as far as that in what the village asks of him (VillagePath)
	if told != "":
		VillagePath.begin()
		for id in told.split(","):
			Progress.told[id] = true
	return true


## Every canvas shader of the game on a tiny square, and the plain and glowing shapes the effects are made of.
static func warm_up() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = -100
	var mats: Array[Material] = [null]
	for f in DirAccess.get_files_at(FX):
		f = f.trim_suffix(".remap")
		if f.ends_with(".gdshader"):
			var sh := load(FX + f) as Shader
			if sh and sh.get_mode() == Shader.MODE_CANVAS_ITEM:
				var m := ShaderMaterial.new()
				m.shader = sh
				mats.append(m)
	for b in [CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_MUL]:
		var c := CanvasItemMaterial.new()
		c.blend_mode = b
		mats.append(c)
	for i in mats.size():
		var at := Vector2(i * 3, 0)
		var square := ColorRect.new()
		square.size = Vector2(2, 2)
		square.position = at
		square.material = mats[i]
		layer.add_child(square)
		var shape := Polygon2D.new()
		shape.polygon = PackedVector2Array([Vector2.ZERO, Vector2(2, 0), Vector2(0, 2)])
		shape.position = at + Vector2(0, 3)
		shape.material = mats[i]
		layer.add_child(shape)
		if not mats[i] is ShaderMaterial:
			var line := Line2D.new()
			line.points = PackedVector2Array([Vector2.ZERO, Vector2(2, 1)])
			line.width = 1.0
			line.position = at + Vector2(0, 6)
			line.material = mats[i]
			layer.add_child(line)
	return layer
