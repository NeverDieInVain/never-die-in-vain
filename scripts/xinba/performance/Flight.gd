extends Node
## Companion to the 0.7.13 data mod. Never activate without its native stats.
const DATA_VERSION := "4.1.7"
const PACK_ID := "ndiv_performance"
const MEMBER := "xinba/data/ndiv_performance/profiles.json"
const REQUIRED := ["leg", "thrust", "turn", "fuel", "armor"]
const OPTIONAL := ["heat_gain", "cooling"]
const SPEEDS := ["walk_mps", "run_mps", "jump_mps", "skim_mps", "hover_mps", "hover_boost_mps", "hover_acc", "hover_wet_acc", "noe_cruise", "noe_boost", "haf_cruise", "haf_boost"]
const TEXT := ["name", "generation", "role"]
var _adapter: Script
var _profiles: Dictionary = {}
var _root: String
var _balance:Dictionary={}

func _enter_tree() -> void:
	_root = "res://xinba"
	# Reading ZIP contents directly would activate the residual curves without native movement.
	if not FileAccess.file_exists("res://"+MEMBER):
		print("ABM disabled: enable ",PACK_ID," in Mods first.")
		return
	print("ABM source: mounted ",PACK_ID)
	var text := FileAccess.get_file_as_string("res://"+MEMBER)
	if text.is_empty():
		print("ABM disabled: no active data. Stock handling.")
		return
	var decoded: Variant = _json(text, MEMBER)
	if not decoded is Dictionary or not decoded.has("f4"):
		print("ABM invalid base table. Stock handling.")
		return
	for id in decoded:
		var issue := _validate(decoded[id])
		if not issue.is_empty():
			print("ABM invalid base ", id, " / ", issue, ". Stock handling.")
			return
	var source:="res://xinba/data/ndiv_performance/balance.json"
	if not FileAccess.file_exists(source):return
	var model:Variant=_json(FileAccess.get_file_as_string(source),source)
	if not model is Dictionary or str(model.get("version",""))!=DATA_VERSION or not model.has("roster") or not model.has("generations"):
		print("ABM disabled: install the matching native data pack ",DATA_VERSION)
		return
	_profiles = decoded
	_balance = model
	_custom(OS.get_executable_path().get_base_dir().path_join("NDIV_Performance/Custom"))  # (a player's own tables, where his mod reads them)
	_adapter = load("res://scripts/xinba/performance/Tuning.gd") as Script
	if _adapter == null or not _adapter.can_instantiate():
		print("ABM cannot load the local adapter. Stock handling.")
		return
	print("ABM profiles ready: ", _profiles.size())

func _json(source: String, label: String) -> Variant:
	var doc := JSON.new()
	if doc.parse(source.trim_prefix("\ufeff")) != OK:
		print("ABM invalid JSON ", label, " line ", doc.get_error_line(), " ", doc.get_error_message())
		return null
	return doc.data

func _validate(row: Variant) -> String:
	if not row is Dictionary:
		return "expected one JSON object"
	for key in row:
		if key in TEXT:
			if not row[key] is String:
				return "invalid text " + str(key)
		elif key not in REQUIRED and key not in OPTIONAL and key not in SPEEDS:
			return "unknown key " + str(key)
	for key in REQUIRED + OPTIONAL + SPEEDS:
		var v: Variant = row.get(key, null if key in REQUIRED else (0.0 if key in SPEEDS else 1.0))
		if not (v is int or v is float) or not is_finite(float(v)):
			return "missing or non-numeric " + str(key)
		var lo := 0.0 if key in SPEEDS else (0.10 if key == "heat_gain" else 0.60)
		if float(v) < lo or float(v) > (700.0 if key in SPEEDS else (2.50 if key in ["fuel","turn","armor"] else 1.50)):
			return "out of range " + str(key)
	for mode in ["noe", "haf"]:
		var dry := float(row.get(mode + "_cruise", 0.0))
		var wet := float(row.get(mode + "_boost", 0.0))
		if not ((dry == 0.0 and wet == 0.0) or (0.0 < dry and dry <= wet)):
			return "invalid pair " + str(mode)
	return ""

func _custom(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for filename in DirAccess.get_files_at(folder):
		if filename.get_extension().to_lower() != "json":
			continue
		var id := filename.get_basename()
		var path := folder.path_join(filename)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > 65536 or id.is_empty():
			print("ABM skipped ", filename, " / unreadable, empty ID or over 64 KiB")
			continue
		var patch: Variant = _json(file.get_as_text(), filename)
		file.close()
		if not patch is Dictionary or patch.is_empty():
			print("ABM skipped ", filename, " / expected a nonempty JSON object")
			continue
		var exists := _profiles.has(id)
		var result: Dictionary = _profiles.get(id, {}).duplicate(true)
		result.merge(patch, true)
		var issue := _validate(result)
		if not issue.is_empty():
			print("ABM skipped ", filename, " / ", issue)
			continue
		_profiles[id] = result
		print("ABM custom ", "updated " if exists else "added ", id)

## Built in: does the player's machine in this level fly on his figures? (XinbaMake.pilot asks before it is made.)
func flies(level:Node)->bool:
	if _adapter==null or level==null or not level.has_method("my_tsf"):return false
	var net := get_node_or_null("/root/Net")
	if not is_instance_valid(net) or not net.has_method("online"):
		return false
	if net.call("online") != false:
		var pilot := get_node_or_null("/root/Xinba/XinbaResearch")
		if pilot == null or pilot.get("started") != true or pilot.get("cooperates") != true:
			return false
	var requested: String = str(level.call("my_tsf"))
	return not (requested in ["a10","a10k"] and not is_instance_valid(get_node_or_null("/root/Xinba/XinbaResearch/SpecialWeapons")))

## As it enters the level, before its _ready. Native stats are applied by the game afterwards.
func begin(actor:Node,level:Node)->void:
	actor.call("abm_start",get_node("/root/Net"),_profiles,str(level.call("my_tsf")),_balance)
