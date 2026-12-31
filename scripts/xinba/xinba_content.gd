class_name XinbaContent
extends RefCounted
## XINBA'S MOD, BUILT IN (the Developer 2026-12-27: "porting the mod over as is, not changing anything"): his data, models and
## textures in res://xinba/, as his v4.1.7 packs have them (tools/xinba/import_mod.py), read by the game's own loaders as a second
## place to look: TsfCustom (tsf/), Research (data/research/), Equipment (data/equipment/), TsfStats (data/tsf_stats/) and Mods'
## patches (patches/<pack>/data/). No override.cfg, no script swapped.
##
## THE SWITCH: on (the Developer 2026-12-27) unless user://settings.cfg [gameplay] xinba is false (DEFAULT); a test run (any
## command-line argument) is the plain game unless it says --xinba=on.
## Off, nothing here is read and the game is as it was. Off too while his mod itself is installed (any ndiv_ pack loaded, or his
## scripts beside the .exe started by an override.cfg), so nothing is registered twice, and in a start without mods (safe mode,
## --no-mods). Fixed for the run: the registries are read once.
##
## Saves: his names as they are (tech:xb_..., research.bal xb_sl / xb_ge, xinba_400), so a modded account carries on.
## This script names no other game script: Mods reads it before any of them (mods.gd's header).

const ROOT := "res://xinba"
const VERSION := "4.1.7"
const PACKS := "ndiv_"  # his mod's packs' ids begin with it
const AUTOLOADS := ["XinbaResearch", "FrameStats"]  # what his own mod's override.cfg starts, from folders beside the .exe
const LOADER := "XinbaModules"  # .. or since 4.1.7 the one autoload that starts them both (and his other mods: K21, XG-70D, Optics)
const LOADED := ["res://NDIV_Research/Pilot.gd", "res://NDIV_Performance/Flight.gd"]  # the two as it finds them

const DEFAULT := true  # with nothing saved

static var _on := -1  # -1 not asked yet, 0 off, 1 on


static func on() -> bool:
	if _on < 0:
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root.get_node_or_null("/root/Mods") == null:
			return false  # (too early to tell: Mods isn't in the tree yet; asked again later)
		_on = 1 if _asked() and not _mod_loaded() else 0
		if _on == 1:
			print("XINBA: built-in content on (%s)" % VERSION)
	return _on == 1


static func _asked() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--xinba=on" in args:
		return true
	if not args.is_empty():
		return OS.get_environment("NDIV_XINBA") == "on" and not "--xinba=off" in args  # (a whole test suite with it on: NDIV_XINBA=on tools/regress.py)
	if (Engine.get_main_loop() as SceneTree).root.get_node("/root/Mods").off_reason != "":
		return false  # (safe mode or --no-mods: a start with nothing added)
	return wanted()


## The join check's word on it (Version.wire "xb"; Net.xinba_mismatch_text): "on" or "off"; "" while his own mod is what keeps it
## off (then the list of mods says it: ModsDiff).
static func wire() -> String:
	return "on" if on() else ("" if _mod_loaded() else "off")


## The setting as saved (MOD SETTINGS > XINBA'S TECH TREE): what the next start will do.
static func wanted() -> bool:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		return DEFAULT  # (a first start: no file yet)
	return cf.get_value("gameplay", "xinba", DEFAULT) == true


static func _mod_loaded() -> bool:
	var mods = (Engine.get_main_loop() as SceneTree).root.get_node("/root/Mods")
	for m: Dictionary in mods.active:
		if String(m.get("id", "")).begins_with(PACKS):
			print("XINBA: his mod is loaded (%s): the built-in content stays off" % m["id"])
			return true
	var left := left_behind()
	if left != "":
		print("XINBA: his own mod's scripts are started by an override.cfg (%s): the built-in content stays off" % left)
	return left != ""


## His own mod with its packs taken out of mods/ but its override.cfg and script folders still beside the .exe: Godot starts those
## scripts all the same. "XinbaResearch, FrameStats", "XinbaModules", or "" (also when only the override.cfg is left: its files gone, nothing starts).
static func left_behind() -> String:
	var out := PackedStringArray()
	for n: String in AUTOLOADS:
		if _there(_autoload(n)):
			out.append(n)
	if _there(_autoload(LOADER)) and LOADED.any(_there):  # (there for another of his mods alone, it's no clash)
		out.append(LOADER)
	return ", ".join(out)


static func _autoload(n: String) -> String:
	return String(ProjectSettings.get_setting("autoload/" + n, "")).trim_prefix("*")


static func _there(p: String) -> bool:
	return p != "" and (ResourceLoader.exists(p) or FileAccess.file_exists(p) or FileAccess.file_exists(OS.get_executable_path().get_base_dir().path_join(p.trim_prefix("res://"))))


## Why the setting is ON but his content isn't in, for the settings row: "" or a few words.
static func held() -> String:
	if on() or not wanted():
		return ""
	var mods = (Engine.get_main_loop() as SceneTree).root.get_node("/root/Mods")
	if mods.safe_mode:
		return "SAFE MODE"
	return "HIS OWN MOD IS STILL INSTALLED" if _mod_loaded() else ""


## `rel` ("data/research") in his folder, or "" with the switch off or no such folder.
static func dir(rel: String) -> String:
	var p := ROOT.path_join(rel)
	return p if on() and DirAccess.dir_exists_absolute(p) else ""


## A res:// file as the game should read it: his when he has one at the same path (a mod's whole file replaces ours), else `path`.
static func file(path: String) -> String:
	if not on():
		return path
	var p := ROOT.path_join(path.trim_prefix("res://"))
	return p if FileAccess.file_exists(p) or ResourceLoader.exists(p) else path


## His changes to our data files, in his packs' order: [{"mod", "file", "target", "text"}].
static func patches() -> Array:
	var out: Array = []
	var top := dir("patches")
	if top == "":
		return out
	for pack in DirAccess.get_directories_at(top):
		_walk(top.path_join(pack), "", pack, out)
	return out


static func _walk(root: String, rel: String, pack: String, out: Array) -> void:
	var here := root.path_join(rel) if rel != "" else root
	for f in DirAccess.get_files_at(here):
		if f.get_extension() == "json":
			var r := rel.path_join(f)
			out.append({"mod": pack, "file": "patches/%s/%s" % [pack, r], "target": "res://" + r, "text": FileAccess.get_file_as_string(here.path_join(f))})
	for d in DirAccess.get_directories_at(here):
		_walk(root, rel.path_join(d), pack, out)
