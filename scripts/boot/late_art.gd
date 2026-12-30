class_name LateArt
extends Node
## The big drawings, in files of their own beside the web build (23 Dec: the whole game was one 276 MB download). The page
## downloads them and keeps them in the browser (tools/web/index.loader.js): what Lofi can't do without before the game starts,
## the rest while he is already playing. A finished file appears under /late/, and this opens it. tools/pack_late.gd makes them.
## Everywhere else (editor, tests, desktop) the art is simply there and nothing is opened.
##   LateArt.has("wolves") is it in yet?
##   LateArt.when("wolves", callable) call this once it is (at once if it already is)
##   LateArt.want("spar") fetch it now (those the page doesn't bring by itself: ASKED in tools/web/files_json.py)

const PACKS := {                              ## name -> a file that shows it is in
	"body": "res://art/characters/lofi3d/lofi3d_e.png",
	"attacks": "res://art/characters/lofi3d/lofi3d_atk_s_0.png",
	"villagers": "res://art/characters/villagers/hunter_0.png",
	"roll": "res://art/characters/lofi3d/lofi3d_roll_s_0.png",
	"ends": "res://art/characters/lofi3d/lofi3d_ends_s_0.png",
	"vine": "res://art/characters/lofi3d/lofi3d_vine_s_0.png",                      ## his vine attack, once he has bought it
	"title": "res://art/ui/title/title.ogv",
	"road": "res://art/world/shade/road.png",
	"pass": "res://art/world/shade/pass.png",
	"open": "res://art/world/shade/open.png",
	"arena": "res://art/world/shade/arena.png",                                     ## the canyon where he fights the mammoth
	"story": "res://art/story/intro_1.png",       ## (the opening's paintings)
	"turns": "res://art/characters/lofi3d/lofi3d_d11.png",
	"wolves": "res://art/characters/dire_wolf/dire_wolf_0.png",
	"yeti": "res://art/characters/yeti_club/yeti_club_0.png",
	"yeti_shield": "res://art/characters/yeti_shield/yeti_shield_0.png",             ## Ullr's yeti with spear and shield
	"yeti_dagger": "res://art/characters/yeti_dagger/yeti_dagger_0.png",             ## his assassin with the portals
	"hunters": "res://art/characters/hunter_club/hunter_club_0.png",                ## the human hunters as enemies, both kinds
	"spar": "res://art/characters/yeti_spar/yeti_spar_0.png",                       ## the hunter in the training yard, with his spear
	"shield": "res://art/characters/yeti_spar_shield/yeti_spar_shield_0.png",      ## ... and with spear and shield
	"mammoth": "res://art/characters/mammoth/mammoth_0.png",                        ## the boss at the end of the trail
	"band": "res://art/characters/human_clubber/human_clubber_0.png",               ## the hunters who fight it
	"elk": "res://art/characters/giant_elk/giant_elk_0.png",                        ## the animals of the open land (world/wildlife.gd): each comes when Astra has drawn it
	"fox": "res://art/characters/arctic_fox/arctic_fox_0.png",
	"raven": "res://art/characters/raven/raven_0.png",
	"golem": "res://art/characters/stone_golem/stone_golem_0.png",                ## the golem Lofi calls, once he has bought him
}
const FILE := "/late/late_%s.pck"
const LOOK_EVERY := 0.25                      ## seconds between two looks for new files

signal arrived(pack: String)

static var _me: LateArt
static var _in := {}
static var _bad := {}
static var _asked := {}
static var _not_before := {}                  ## pack -> when it is worth looking again
static var _landed := -1                      ## how many files the page has handed over, at the last look

var _wait := 0.0


static func has(pack: String) -> bool:
	if _in.has(pack):
		return true
	var now := Time.get_ticks_msec()
	if now < int(_not_before.get(pack, 0)):                # (some ask every step, and in the browser every look goes through its file system)
		return false
	if ResourceLoader.exists(PACKS[pack]):
		_in[pack] = true
		return true
	if OS.has_feature("web"):
		_not_before[pack] = now + 200
	return false


## It came, but would not open: nobody should wait for it.
static func lost(pack: String) -> bool:
	return _bad.has(pack)


## Some drawings only come when somebody is near them (the hunter in the yard, the boss): whoever just plays survival never downloads them.
static func want(pack: String) -> void:
	if OS.has_feature("web") and not _asked.has(pack) and not has(pack):
		_asked[pack] = true
		ensure()
		JavaScriptBridge.eval("window.LofiLoader && LofiLoader.want && LofiLoader.want('late_%s.pck')" % pack, true)


static func when(pack: String, what: Callable) -> void:
	if has(pack):
		what.call()
		return
	ensure()
	# Whose call is it? Asked now, while they are surely there: a lambda of somebody who is gone (a level that was left) must not
	# even be asked whether it is still valid, that reads freed memory.
	var who := what.get_object() as Node
	var id := who.get_instance_id() if who else 0
	_me.arrived.connect(func(p: String) -> void:
		if p != pack:
			return
		if id != 0 and (not is_instance_id_valid(id) or not (instance_from_id(id) as Node).is_inside_tree()):
			return
		what.call())


## Opens every file that is already there. The first call comes before the first level loads (boot.gd), so what the page
## loaded beforehand is simply part of the game.
static func open_what_is_here() -> Array[String]:
	var new: Array[String] = []
	if not OS.has_feature("web"):
		return new
	for p: String in PACKS:
		if has(p) or _bad.has(p) or not FileAccess.file_exists(FILE % p):
			continue
		_not_before.erase(p)
		if ProjectSettings.load_resource_pack(FILE % p, false) and has(p):
			new.append(p)
			if p == "body":
				_introduce("res://art/characters/lofi3d/")
		else:
			_bad[p] = true
			push_warning("LateArt: %s did not open" % p)
	return new


## Lofi's exported scene names his sheets by number (UID), and the main file only knows the numbers of what is in it.
static func _introduce(folder: String) -> void:
	for v in SpriteView.info()["views"].values():
		var path := folder + str(v.get("sheet", ""))
		var cf := ConfigFile.new()
		if cf.load(path + ".import") == OK:
			var id := ResourceUID.text_to_id(str(cf.get_value("remap", "uid", "")))
			if id != ResourceUID.INVALID_ID and not ResourceUID.has_id(id):
				ResourceUID.add_id(id, path)


## Starts looking for the files that are still on their way (once; it lives across levels).
static func ensure() -> void:
	if _me and is_instance_valid(_me):
		return
	_me = LateArt.new()
	_me.name = "LateArt"
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_me)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(OS.has_feature("web"))


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var landed := int(JavaScriptBridge.eval("window.LofiLoader && LofiLoader.landed ? LofiLoader.landed() : -2", true))
	if landed == _landed and landed >= 0:                    # nothing new since the last look
		return
	_landed = landed
	for p in open_what_is_here():
		arrived.emit(p)
	if _in.size() + _bad.size() >= PACKS.size():
		set_process(false)
