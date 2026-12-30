extends SceneTree
## Puts the big drawings into files beside the web build (scripts/boot/late_art.gd opens them).
##   godot --headless --path. --script res://tools/pack_late.gd -- build/web
## The same files are left out of the main one by exclude_filter in export_presets.cfg. Each comes twice: late_<name>.pck, and
## late_<name>_s.pck for phones with the smaller drawings from art/characters_small and art/world_small (tools/art/make_small.py) under the same
## names. A small sheet says it is as big as the full one (an imported picture carries the size it reports apart from the
## pixels it holds), so the frames' places on it stay right and nothing else in the game has to know.

const CH := "characters/"
const WHAT := {                                ## name -> [folder under art/, which files (how their names begin)], ...
	"body": [CH + "lofi3d", ["lofi3d_e.", "lofi3d_ene.", "lofi3d_ese.", "lofi3d_n.", "lofi3d_ne.", "lofi3d_nne.", "lofi3d_s.", "lofi3d_se.", "lofi3d_sse.", "lofi3d_shadow."]],
	"attacks": [CH + "lofi3d", ["lofi3d_atk_"]],
	"ends": [CH + "lofi3d", ["lofi3d_ends_"]],
	"roll": [CH + "lofi3d", ["lofi3d_roll_"]],
	"vine": [CH + "lofi3d", ["lofi3d_vine_"]],
	"turns": [CH + "lofi3d", ["lofi3d_d", "lofi3d_u", "lofi3d_side_"]],
	"villagers": [CH + "villagers", [""]],
	"wolves": [CH + "dire_wolf", ["dire_wolf", "coats"]],
	"yeti": [CH + "yeti_club", ["yeti_club"]],
	"yeti_shield": [CH + "yeti_shield", ["yeti_shield"]],
	"yeti_dagger": [CH + "yeti_dagger", ["yeti_dagger"]],
	"hunters": [CH + "hunter_club", ["hunter_club"], CH + "hunter_spear", ["hunter_spear"]],
	"spar": [CH + "yeti_spar", ["yeti_spar"]],
	"shield": [CH + "yeti_spar_shield", ["yeti_spar_shield"]],
	"mammoth": [CH + "mammoth", ["mammoth"]],
	"band": [CH + "human_spearman", ["human_spearman"], CH + "human_clubber", ["human_clubber"]],
	"elk": [CH + "giant_elk", ["giant_elk"]],
	"fox": [CH + "arctic_fox", ["arctic_fox"]],
	"raven": [CH + "raven", ["raven"]],
	"golem": [CH + "stone_golem", ["stone_golem"], "fx/golem_road", [""]],
	"title": ["ui/title", ["title.ogv"]],
	"story": ["story", ["intro_"]],
	"pass": ["world/pass/parts", [""], "world/pass/props", [""], "world/pass/ice", [""], "world/shade", ["pass"]],      # (the ground paintings go in parts: tools/art/split_grounds.py)
	"arena": ["world/arena/parts", [""], "world/arena/props", [""], "world/shade", ["arena"]],
	"open": ["world/open/parts", [""], "world/open/props", [""], "world/open/lake", [""], "world/shade", ["open."]],
	"road": ["world/road/parts", [""], "world/road/props", [""], "world/road/pond", [""], "world/shade", ["road."]],
}


func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var bad := 0
	for pack: String in WHAT:
		if pack in ["story", "spar", "shield", "mammoth", "band", "arena", "hunters", "elk", "fox", "raven", "golem"] and not DirAccess.dir_exists_absolute("res://art/%s" % WHAT[pack][0]):
			continue                                # (not in yet)
		if pack == "vine" and not Vines.live:
			continue
		if pack in ["mammoth", "band", "arena"] and not Mammoth.live:
			continue
		bad += _pack(out, pack, false) + _pack(out, pack, true)
	quit(1 if bad else 0)


func _made(png: String) -> String:
	var cf := ConfigFile.new()
	return cf.get_value("remap", "path", "") if cf.load(png + ".import") == OK else ""


func _pack(out: String, pack: String, phone: bool) -> int:
	var file := "%s/late_%s%s.pck" % [out, pack, "_s" if phone else ""]
	var p := PCKPacker.new()
	p.pck_start(file)
	var n := 0
	var bad := 0
	var what: Array = WHAT[pack]
	for k in range(0, what.size(), 2):
		var dir := "res://art/%s/" % what[k]
		var small := "res://art/%s/" % String(what[k]).replace("characters/", "characters_small/").replace("world/", "world_small/")
		for f in DirAccess.get_files_at(dir):
			if not (what[k + 1] as Array).any(func(s: String) -> bool: return f.begins_with(s)):
				continue
			if f.ends_with(".ogv"):                       # a film goes in as it is; phones get the lighter one beside it (<name>_s.ogv)
				p.add_file(dir + f, ProjectSettings.globalize_path(dir + (f.replace(".ogv", "_s.ogv") if phone else f)))
				n += 1
				continue
			if not f.ends_with(".png"):
				continue
			var from := small if phone and FileAccess.file_exists(small + f + ".import") else dir
			var made := _made(from + f)
			if made == "" or not FileAccess.file_exists(made):
				printerr("%s: %s is not imported" % [pack, from + f])
				bad += 1
				continue
			var source := ProjectSettings.globalize_path(made)
			if from == small:
				source = _as_big_as(made, _made(dir + f))
			p.add_file(dir + f + ".import", ProjectSettings.globalize_path(dir + f + ".import") if from == dir else _in_the_name_of(from + f, dir + f))
			p.add_file(made, source)
			n += 1
	p.flush()
	print("%-22s %3d pictures, %5.1f MB" % [file.get_file(), n, FileAccess.get_file_as_bytes(file).size() / 1e6])
	return bad


## The small picture's import file, with the full one's number (UID): scenes that name it by number find it.
func _in_the_name_of(small: String, full: String) -> String:
	var a := ConfigFile.new()
	a.load(small + ".import")
	var b := ConfigFile.new()
	b.load(full + ".import")
	a.set_value("remap", "uid", b.get_value("remap", "uid", ""))
	var tmp := OS.get_cache_dir().path_join("lofi_small_%s.import" % small.get_file())
	a.save(tmp)
	return tmp


## A copy of the small picture that reports the full one's size (bytes 8 to 15 of Godot's texture file).
func _as_big_as(small: String, full: String) -> String:
	var b := FileAccess.get_file_as_bytes(small)
	var a := FileAccess.get_file_as_bytes(full)
	assert(b.slice(0, 4).get_string_from_ascii() == "GST2" and a.slice(0, 4).get_string_from_ascii() == "GST2")
	for i in range(8, 16):
		b[i] = a[i]
	var tmp := OS.get_cache_dir().path_join("lofi_small_%s" % small.get_file())
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()
	return tmp
