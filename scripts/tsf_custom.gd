class_name TsfCustom
## CUSTOM TSFs (MODS > TSF BUILDER; the Developer 2026-12-15, for 0.7.6): a machine registered from DATA beside the built-in ones
## (MechModel.STYLES). One entry: an id, a display name, a BASE machine (BASES: it lends its animations, cockpit, stats, hands and
## pylons) and a joint table in MechModel.RIGS' own keys, laid over the base's. Everything that asks about a style takes a
## registered id and falls back to its base: a MechModel built with a registered id keeps `style` = the base (so every id-keyed
## table in the game answers as for the base) and `custom` = the id (its own rig, its own meshes: MechV3.plates).
##
## Where they come from: every enabled mod's res://tsf/<id>/tsf.json (load_mods, once, the first time anything asks), and the
## TSF BUILDER's own saves this session (register_file: picked at once, no restart).
##
## tsf.json: {"format": 1, "id": "my_tsf", "name": "MY TSF", "base": "f4", "model": "my_tsf.glb", "scale": 1.0,
##   "rig": {"hip_height": 10.4, "torso": [0, 1.16, -0.58], ...}}   (a Vector3 as [x, y, z], a Vector2 as [x, y]; RIG_KEYS only)
##   "materials": "own" (optional, moistbobo's request 2026-12-18): the model wears its own materials and textures, not the livery
##   (own_of). Left out, or "livery": the livery paints it by its material names, as before.
##   "livery_colours": {"Armour": "lt", "Frame": "dk", "Decoration": "none"} (optional, 0.7.12, moistbobo's request): which livery
##   colour a material (or an object) takes, by its name, for one not named for it (COLOURS). "none": a model in its own materials
##   keeps that one whatever's painted (parse_colours).
##   "flight": {"drag_fwd": 1.0, "drag_side": 3.0} (optional, 0.7.10): its drag in THE AIR DRAG TRIAL (TsfStats); left out, its
##   base machine's. "armour": {"torso": 200, ...} and "move": {"run_speed": 1.1, ...} (optional, 0.7.10, TSF STATS): its parts'
##   HP and movement multipliers, checked by TsfStats; left out, data/tsf_stats/<id>.json's, else its base machine's.
##   "cockpit": "hide" (optional, 0.7.10, C_C's request): the base machine's cockpit block, bay and hatch face aren't drawn from outside
##   (first person is a separate interior, unaffected). "cockpit_offset": [x, y, z] (optional, metres, torso frame) moves the block instead.
##   "nozzle" (optional, 0.7.10, C_C's request): {"r": {"x","y","z" (m), "pitch","yaw" (deg), "size"}, "l": {...}}: where each jump unit's
##   plume sits and points (TsfNozzle); one side given: the other its mirror. A turned JOINT_nozzlel / r empty sets "rig" "nozzle_dir".
##   "pauldron_mounts" (optional, 0.7.10, list item 32): where a pauldron rack hangs on each shoulder (PauldronRack.parse_mounts);
##   left out, its base machine's (data/tsf_stats/<base>.json), and none there: no rack slot.
##   "aux_pylons" (optional, 0.7.10): THE EXTRA PYLON ARMS, a second pair of gun arms (AuxPylons.parse_mounts); left out, its base
##   machine's, and none there: none. "pylon_fcs" (optional): its shoulder pylons' auto fire control profile, an id or [left, right]
##   (PylonFcs: data/pylon_fcs.json); left out, its base machine's, else "standard".
##   "cockpit_voice" (optional, 0.7.10, list item 46): the language its system voice speaks, "japanese", "american", "russian",
##   "german" or "chinese" (VOICES: SysVoice.LANGS' codes), used while SETTINGS > AUDIO > COCKPIT VOICE is on JAPANESE; left out, Japanese.

const TsfPaint := preload("res://scripts/tsf_paint.gd")
const DIR := "res://tsf"
## "cockpit_voice": a word (or SysVoice's code) -> SysVoice's language code. Its own table, so the registry needs nothing of SysVoice.
const VOICES := {"japanese": "ja", "american": "en", "russian": "ru", "german": "de", "chinese": "zh", "ja": "ja", "en": "en", "ru": "ru", "de": "de", "zh": "zh"}
const BASES := ["f4", "f15", "t94"]
const ID_OK := "abcdefghijklmnopqrstuvwxyz0123456789_"
## The joint-table keys a custom machine may set (the rest stay the base's: its animations, boarding, pylon layouts).
const RIG_KEYS := {"hip_height": TYPE_FLOAT, "torso": TYPE_VECTOR3, "head": TYPE_VECTOR3, "arm": TYPE_VECTOR3, "elbow": TYPE_VECTOR3,
	"grip": TYPE_VECTOR3, "leg": TYPE_VECTOR3, "thigh_l": TYPE_FLOAT, "shin_l": TYPE_FLOAT, "ankle_h": TYPE_FLOAT, "toe": TYPE_FLOAT,
	"heel": TYPE_FLOAT, "splay": TYPE_FLOAT, "unit": TYPE_VECTOR3, "unit_nozzle": TYPE_VECTOR3, "unit_arm": TYPE_VECTOR3, "nozzle_dir": TYPE_VECTOR3,
	"pylon_at": TYPE_VECTOR3, "jian_shift": TYPE_VECTOR3, "sword_shift": TYPE_VECTOR3}

static var reg := {}  # id -> {id, name, base, rig (the base's with its own laid over), own (its own keys only), glb, scale, rev, mod, notes}
static var _loaded := false
static var _rev := 0


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	load_mods()


static func has(id: String) -> bool:
	_ensure()
	return reg.has(id)


## Every registered id, in the order registered (the hangar's and the settings' pick, after the built-in machines).
static func ids() -> Array:
	_ensure()
	return reg.keys().filter(func(id): return not bool(reg[id]["hidden"]))


## The built-in machine a style stands on: a registered id's base, any other style itself.
static func base_of(st: String) -> String:
	_ensure()
	return String(reg[st]["base"]) if reg.has(st) else st


static func name_of(id: String) -> String:
	_ensure()
	return String(reg[id]["name"]) if reg.has(id) else id.to_upper()


static func entry(id: String) -> Dictionary:
	_ensure()
	return reg.get(id, {})


## The cache key for anything worked out from a machine's own shape: changes when the id is registered again (the builder's sliders).
static func key(id: String) -> String:
	return "%s#%d" % [id, int(reg[id]["rev"])] if reg.has(id) else id


## A safe id from any text ("My TSF!" -> "my_tsf"), never a built-in style's.
static func make_id(text: String) -> String:
	var id := ""
	for c in text.to_lower():
		id += c if c in ID_OK else ("_" if not id.ends_with("_") else "")
	id = id.trim_prefix("_").trim_suffix("_").left(32)
	if id == "" or id in MechModel.STYLES:
		id = "tsf_" + id
	return id


## Registers a machine from data (a tsf.json's Dictionary; "glb" the model's path, "mod" who brought it). "" or why not.
## The same id again replaces it (a new rev: every cache keyed by key() starts over).
static func register(d: Dictionary) -> String:
	var id := String(d.get("id", ""))
	if id == "" or id != make_id(id):
		return "a custom TSF needs an \"id\" of lower case letters, digits and _ (not a built-in machine's)"
	var base := String(d.get("base", "f4"))
	if not base in BASES:
		return "%s: its base machine must be one of %s" % [id, ", ".join(BASES)]
	var notes: Array = (d.get("notes", []) as Array).duplicate()
	if not MechModel.in_build(base):
		notes.append("its base machine %s isn't in this build: on the F-4" % base)
		base = "f4"
	var own := {}
	var src = d.get("rig", {})
	if src is Dictionary:
		for k: String in src:
			if not RIG_KEYS.has(k):
				continue
			var v = _value(src[k], RIG_KEYS[k])
			if v != null:
				own[k] = v
	var rig: Dictionary = (MechModel.RIGS[base] as Dictionary).duplicate(true)
	for k in own:
		rig[k] = own[k]
	var hide: bool = String(d.get("cockpit", "")) == "hide"  # ("cockpit": "hide": the base's cockpit block, bay and hatch face aren't drawn from outside)
	var off := Vector3.ZERO
	var od = d.get("cockpit_offset", null)
	if od is Vector3:
		off = od
	elif od is Array and (od as Array).size() == 3:
		off = Vector3(float(od[0]), float(od[1]), float(od[2]))
	off = off.clamp(Vector3(-10, -10, -10), Vector3(10, 10, 10))
	var vw := str(d.get("cockpit_voice", "")).strip_edges().to_lower()
	var voice := String(VOICES.get(vw, ""))  # (list item 46: its system voice's language; "" none)
	if voice == "" and vw != "":
		notes.append("\"cockpit_voice\" %s isn't one of japanese, american, russian, german, chinese: left Japanese" % vw)
		print("TSF CUSTOM %s: %s" % [id, notes[-1]])
	if hide:
		rig["cockpit_hide"] = true
	if off != Vector3.ZERO:  # (the block moved instead: torso frame, metres)
		rig["cockpit"] = (rig.get("cockpit", Vector3.ZERO) as Vector3) + off
		if rig.has("block_out"):
			rig["block_out"] = (rig["block_out"] as Vector3) + off
	var nz := TsfNozzle.parse(d.get("nozzle", null))  # (0.7.10, C_C's request: the plumes' place, way and size per unit)
	if not nz.is_empty() or own.has("nozzle_dir"):
		rig["nozzle_fx"] = TsfNozzle.fx(nz, own.get("nozzle_dir", null))
	_rev += 1
	reg[id] = {"id": id, "name": String(d.get("name", id)).strip_edges().left(48).to_upper(), "base": base, "rig": rig, "own": own,
		"glb": String(d.get("glb", "")), "scale": clampf(float(d.get("scale", 1.0)), 0.2, 5.0), "rev": _rev, "mod": String(d.get("mod", "")), "notes": notes,
		"nozzle": nz, "hidden": bool(d.get("hidden", false)),  # (hidden: the TSF BUILDER's machine on show, in no pick)
		"own_mats": String(d.get("materials", "")) == "own", "colours": parse_colours(d.get("livery_colours", null), notes),
		"cockpit_hide": hide, "cockpit_offset": off, "cockpit_voice": voice,
		"flight": (d["flight"] as Dictionary).duplicate() if d.get("flight", null) is Dictionary else null,  # (TsfStats: THE AIR DRAG TRIAL's drag, checked there)
		"armour": (d["armour"] as Dictionary).duplicate() if d.get("armour", null) is Dictionary else null,  # (TSF STATS, list item 13: its parts' HP, checked there)
		"move": (d["move"] as Dictionary).duplicate() if d.get("move", null) is Dictionary else null,  # (TSF STATS: its movement multipliers, checked there)
		"pauldron_mounts": PauldronRack.parse_mounts(d.get("pauldron_mounts", null), notes),  # (list item 32: where its pauldron racks hang; [] none)
		"aux_pylons": AuxPylons.parse_mounts(d.get("aux_pylons", null), notes),  # (THE EXTRA PYLON ARMS; [] none: the base machine's)
		"pylon_fcs": d.get("pylon_fcs", null) if d.get("pylon_fcs", null) is String or d.get("pylon_fcs", null) is Array else null}  # (PylonFcs.of_machine checks it)
	TsfStats.forget(id)  # (registered again: its drag, armour and movement read afresh)
	return ""


## Is this a machine's id at all: a built-in one's, or one a custom machine could have (its mod may be off, or on another player's PC
## only)? What a livery's "marks" and "paint" are listed by, in a save and off the wire.
static func id_ok(st: String) -> bool:
	return st in MechModel.STYLES or (st != "" and st.length() <= 32 and make_id(st) == st)


## "livery_colours" read and checked: {material or object name (lower case): one of COLOURS or "none"}. A bad one is left out, with a note.
static func parse_colours(v, notes: Array) -> Dictionary:
	var out := {}
	if not v is Dictionary:
		return out
	for k in v:
		var c := str(v[k]).strip_edges().to_lower()
		if not k is String or not (c in COLOURS or c == "none"):
			notes.append("\"livery_colours\" %s: %s isn't one of %s, none: left out" % [k, v[k], ", ".join(COLOURS)])
			print("TSF CUSTOM: ", notes[-1])
		elif out.size() < 256:
			out[(k as String).to_lower()] = c
	return out


static func unregister(id: String) -> void:
	reg.erase(id)


static func _value(v, type: int):
	if type == TYPE_FLOAT:
		return float(v) if v is float or v is int else null
	if v is Vector3 and type == TYPE_VECTOR3:
		return v
	if v is Array and (v as Array).size() == 3 and type == TYPE_VECTOR3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null


## A rig's own keys as JSON (Vector3 -> [x, y, z]), rounded to the millimetre.
static func rig_json(own: Dictionary) -> Dictionary:
	var out := {}
	for k: String in own:
		if not RIG_KEYS.has(k):
			continue
		var v = own[k]
		out[k] = [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)] if v is Vector3 else snappedf(float(v), 0.001)
	return out


## One tsf.json (a res:// path in a loaded mod, or a file on disk in a folder mod). "" or why it was skipped.
static func register_file(path: String, mod := "") -> String:
	if not FileAccess.file_exists(path):
		return "no " + path
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return path + " isn't valid JSON"
	var e: Dictionary = (d as Dictionary).duplicate()
	var model := String(e.get("model", "")).get_file()  # (beside its tsf.json, never a path elsewhere)
	e["glb"] = path.get_base_dir().path_join(model) if model != "" else ""
	e["mod"] = mod
	return register(e)


## Every loaded mod's machines: res://tsf/<id>/tsf.json. A bad one is skipped with a line in the log, never an error.
static func load_mods() -> void:
	_load_dir(XinbaContent.dir("tsf"))  # (XINBA'S MOD, BUILT IN: first, so a player's mod with the same id stands)
	_load_dir(DIR)


static func _load_dir(top: String) -> void:
	if top == "" or not DirAccess.dir_exists_absolute(top):
		return
	for sub in DirAccess.get_directories_at(top):
		var p := top.path_join(sub).path_join("tsf.json")
		if not FileAccess.file_exists(p):
			continue
		var why := register_file(p, "mod")
		print("TSF CUSTOM %s: %s" % [sub, "registered" if why == "" else "skipped: " + why])
		if why != "" and Mods != null:
			Mods.problem_in(p, "%s: skipped" % why.trim_prefix(p + " "))


# --- THE MODEL: one .glb read at run time (no Godot import), its parts and its joints ---

## A custom machine's model: ONE .glb built on the kit's skeleton (reference/tsf_f4_skeleton.glb in the modding kit), the limbs
## hanging straight down. Every joint is a node (an empty) or an armature bone named JOINT_<part>; a part's meshes are either
## objects parented to its joint (anywhere under it) or one skinned mesh whose triangles go to the bone that weighs most on
## them (rigid parts, as the game's own machines: no bending skin). A piece's material name picks how the livery paints it
## (COLOURS; else the object name's _<colour> ending; else the main colour).
##   REQUIRED joints: the body's (a missing one keeps the base machine's measure, and is named in "missing").
##   OPTIONAL: JOINT_palml / r (the grip), JOINT_unitl / r (the jump units), JOINT_uarml / r (their arms' ball joints),
##   JOINT_nozzlel / r (a unit's exhaust), JOINT_padl / r (pauldrons).
## The hands, the pylons, the weapons and (with no unit parts of its own) the jump units are the base machine's.
const JOINTS := {"hips": "hips", "torso_waist": "torso", "head": "head", "arml": "arml", "armr": "armr", "forel": "forel", "forer": "forer",
	"thighl": "thighl", "thighr": "thighr", "shinl": "shinl", "shinr": "shinr", "footl": "footl", "footr": "footr",
	"unitl": "unitl", "unitr": "unitr", "uarml": "uarml", "uarmr": "uarmr", "padl": "padl", "padr": "padr",
	"palml": "", "palmr": "", "nozzlel": "", "nozzler": ""}  # joint -> the part its meshes are ("": a place only, no meshes)
const REQUIRED := ["hips", "torso_waist", "head", "arml", "armr", "forel", "forer", "thighl", "thighr", "shinl", "shinr", "footl", "footr"]
## The kit skeleton's other joints: the base machine's own (hands, guns, pylons, the shield). Known, never needed, their meshes left out.
const BASE_JOINTS := ["handl", "handr", "gunl", "gunr", "shield", "pylarm1l", "pylarm1r", "pylarm2l", "pylarm2r", "pylplatel", "pylplater",
	"pylgunl", "pylgunr", "swhingel", "swhinger", "swplatel", "swplater", "swpyll", "swpylr", "sword", "sword2"]
const COLOURS := ["lt", "dk", "red", "fr", "groove", "glow", "visor", "intake", "slot", "amber", "lamp", "nose", "hazard", "bay"]
const FILE_MAX := 200 * 1024 * 1024
const TRIS_MAX := 400000

static var _models := {}  # "<path>|<size>|<time>|<scale>" -> load_model's result


## Reads a model. {"error": why} or {"meshes": {"<part>_<colour>": ArrayMesh}, "joints": {joint: Vector3 (metres, the machine's
## frame)}, "own": the joint table its bones give (RIG_KEYS), "missing": [required joints not found], "unknown": [JOINT_ names
## that aren't the skeleton's], "notes": [what else a modder should know], "tris": int}. Never throws: a bad file is an error line.
## own (the model's own materials): its textures are read too, every piece's "<part>_own" mesh carries its material's colour in
## its vertices (what the far silhouette and the wreck show), and "own_meshes" is {part: ArrayMesh, a surface per material, the file's}.
## The "<part>_own" mesh also says, a triangle each, its livery colour group ("roles") and where it is in the own mesh ("own_src":
## surface << 24 | triangle): what TsfPaint needs to paint over it. colours: the machine's "livery_colours" (parse_colours).
static func load_model(path: String, scale := 1.0, own := false, colours := {}) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "no file " + path}
	var ck := "%s|%d|%d|%.4f|%s|%s" % [path, FileAccess.get_size(path), FileAccess.get_modified_time(path), scale, own, colours]
	if not _models.has(ck):
		_models[ck] = _read(path, scale, own, colours)
	return _models[ck]


static func _read(path: String, scale: float, own := false, colours := {}) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() > FILE_MAX:
		return {"error": "the file is over %d MB" % (FILE_MAX / 1048576)}
	if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
		return {"error": "not a .glb (export glTF Binary from Blender)"}
	var n := bytes.decode_u32(12)
	var js = JSON.parse_string(bytes.slice(20, 20 + n).get_string_from_utf8()) if n > 0 and 20 + n <= bytes.size() else null
	if not js is Dictionary:
		return {"error": "not a .glb the game can read"}
	for k in ["buffers", "images"]:
		for x in js.get(k, []):
			if x is Dictionary and x.has("uri") and not String(x["uri"]).begins_with("data:"):
				return {"error": "its data is in separate files: export it as one .glb"}
	for e in js.get("extensionsRequired", []):
		if String(e) in ["KHR_draco_mesh_compression", "EXT_meshopt_compression"]:
			return {"error": "it's compressed (%s): export it without" % e}
	var st := GLTFState.new()
	st.create_animations = false
	# (the livery paints it: its pictures aren't read; its own materials: they are)
	st.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED if own else GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
	var doc := GLTFDocument.new()
	if doc.append_from_buffer(bytes, "", st) != OK:
		return {"error": "not a .glb the game can read"}
	var root := doc.generate_scene(st)
	if root == null:
		return {"error": "there's no model in it"}
	var out := _parts(root, scale, own, colours)
	root.free()
	return out


## "JOINT_ArmL.001" -> "arml" ("" if the name isn't a joint's).
static func _joint_name(nm: String) -> String:
	var s := nm.to_lower()
	if not s.begins_with("joint"):
		return ""
	s = s.substr(5).trim_prefix("_").trim_prefix("-").trim_prefix(" ")
	var dot := s.find(".")
	if dot > 0 and s.substr(dot + 1).is_valid_int():
		s = s.left(dot)  # (Blender's .001)
	return s.replace(" ", "_")


## A node's place in the file's frame. A node hung on an armature bone (a BoneAttachment3D: it only moves in the tree) takes the bone's rest.
static func _global(nd: Node, root: Node) -> Transform3D:
	var t := Transform3D()
	while nd != null and nd is Node3D:
		if nd is BoneAttachment3D and nd.get_parent() is Skeleton3D:
			var sk := nd.get_parent() as Skeleton3D
			var bi := sk.find_bone((nd as BoneAttachment3D).bone_name)
			t = (sk.get_bone_global_rest(bi) if bi >= 0 else (nd as Node3D).transform) * t
		else:
			t = (nd as Node3D).transform * t
		if nd == root:
			break
		nd = nd.get_parent()
	return t


static func _colour(mat_name: String, obj_name: String, colours := {}) -> String:
	for src in [mat_name, obj_name]:
		var s := String(src).to_lower()
		if colours.has(s):
			return colours[s]
		var dot := s.find(".")
		if dot > 0 and s.substr(dot + 1).is_valid_int():
			s = s.left(dot)
			if colours.has(s):
				return colours[s]
		if s in COLOURS:
			return s
		var tail := s.get_slice("_", s.get_slice_count("_") - 1)
		if tail in COLOURS:
			return tail
	return "lt"


static func _parts(root: Node, scale: float, own := false, colours := {}) -> Dictionary:
	var joints := {}  # joint -> Vector3 (the file's frame, scaled)
	var unknown: Array = []
	var notes: Array = []
	var node_joint := {}  # a joint's Node -> its name
	var nozzle_dirs := {}  # JOINT_nozzlel / r as an empty: the way it points (its +z, the file's frame; unturned: straight back)
	var bone_joint := {}  # Skeleton3D id -> {bone index: joint name, nearest up the chain}
	var take := func(nm: String, at: Vector3, src: String) -> String:
		var j := _joint_name(nm)
		if j == "":
			return ""
		if not JOINTS.has(j) and not j in BASE_JOINTS:
			if not nm in unknown:
				unknown.append(nm)
			return ""
		if joints.has(j) and joints[j].distance_to(at * scale) > 0.001:
			notes.append("JOINT_%s is in the file twice (%s): the first is used" % [j, src])
			return j
		joints[j] = at * scale
		return j
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "Node3D", true, false))
	for nd: Node in nodes:
		if nd is Skeleton3D:
			var sk := nd as Skeleton3D
			var g := _global(sk, root)
			var map := {}
			for bi in sk.get_bone_count():
				var j: String = take.call(sk.get_bone_name(bi), (g * sk.get_bone_global_rest(bi)).origin, "a bone")
				var par := sk.get_bone_parent(bi)
				map[bi] = j if j != "" else (String(map.get(par, "")) if par >= 0 else "")  # (bones come parents first)
			bone_joint[sk.get_instance_id()] = map
		elif not nd is BoneAttachment3D and not nd is MeshInstance3D:
			var j: String = take.call(String(nd.name), _global(nd, root).origin, "an object")
			if j != "":
				node_joint[nd] = j
				if (j == "nozzlel" or j == "nozzler") and nd.get_parent() == root:  # (a top-level empty only: one hung under a unit or the hips carries their turn, not its own)
					nozzle_dirs[j] = (_global(nd, root).basis.orthonormalized() * Vector3(0, 0, 1)).normalized()
	# every mesh, its triangles sorted into "<part>_<colour>" about that part's joint
	var by := {}  # "<part>_<colour>" -> [verts, normals, colours (own materials: each vertex's material colour)]
	var own_st := {}  # (own materials) "<part>|<material>|<uv>|<colour>" -> [part, SurfaceTool, material, its surface's number on the part, triangles so far]
	var own_n := {}  # (own materials) a part -> its surfaces so far
	var own_col := {}  # (own materials) a material -> its colour for the painted copy
	var turned: Array = []  # objects found inside out, turned the right way out
	var foot_lo := {"footl": Vector3(1e9, 1e9, -1e9), "footr": Vector3(1e9, 1e9, -1e9)}  # (min z, min y, max z of each foot, its joint's frame)
	var tris := 0
	var loose := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var g := _global(mi, root)
		var gb := g.basis.inverse().transposed()  # (normals)
		# (a mirrored object, negative scale, as an agent makes a left side from the right: Godot turns its faces at draw time, but
		# here its place is baked into the vertices, which reverses its triangles: they're put back. moistbobo 2026-12-18)
		var mirrored := g.basis.determinant() < 0.0
		var own_joint := ""  # the joint this object hangs on (rigid), nearest up the tree
		var up: Node = mi.get_parent()
		while up != null and own_joint == "":
			if node_joint.has(up):
				own_joint = node_joint[up]
			elif up is BoneAttachment3D and up.get_parent() is Skeleton3D:
				var sk := up.get_parent() as Skeleton3D
				own_joint = String((bone_joint.get(sk.get_instance_id(), {}) as Dictionary).get(sk.find_bone((up as BoneAttachment3D).bone_name), ""))
				break
			if up == root:
				break
			up = up.get_parent()
		var skin_map := {}  # the mesh's skin index -> joint name
		if mi.skin != null and mi.get_parent() is Skeleton3D:
			var sk := mi.get_parent() as Skeleton3D
			var bj: Dictionary = bone_joint.get(sk.get_instance_id(), {})
			for si in mi.skin.get_bind_count():
				var bi := mi.skin.get_bind_bone(si)
				if bi < 0:
					bi = sk.find_bone(mi.skin.get_bind_name(si))
				skin_map[si] = String(bj.get(bi, ""))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if v.is_empty() or arr[Mesh.ARRAY_NORMAL] == null:
				continue
			var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var order := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				order = arr[Mesh.ARRAY_INDEX]
			else:
				for q in v.size():
					order.append(q)
			var face := _facing(v, nr, order, g, gb, mirrored)
			if bool(face["turn"]):
				for q in range(0, order.size() - 2, 3):
					var t := order[q + 1]
					order[q + 1] = order[q + 2]
					order[q + 2] = t
			if bool(face["inside_out"]) and not String(mi.name) in turned:
				turned.append(String(mi.name))
			var nk := -1.0 if bool(face["normals_in"]) else 1.0
			var mat := mi.get_active_material(si)
			var col := _colour(mat.resource_name if mat != null else "", String(mi.name), colours)
			var role := TsfPaint.role_of(col)
			if own:
				col = "own"
			elif col == "none":
				col = "lt"  # (the livery paints all of it: there's no material of its own to keep)
			var uv = arr[Mesh.ARRAY_TEX_UV] if own else null
			var uv2 = arr[Mesh.ARRAY_TEX_UV2] if own else null
			var vc = arr[Mesh.ARRAY_COLOR] if own else null
			var mc := Color.WHITE
			if own:
				if not own_col.has(mat):
					own_col[mat] = _own_colour(mat)
				mc = own_col[mat]
			var use_vc: bool = own and vc != null and mat is BaseMaterial3D and (mat as BaseMaterial3D).vertex_color_use_as_albedo
			var vj: Array = []  # each vertex's joint, a skinned mesh's: the bone that weighs most on it
			if not skin_map.is_empty() and arr[Mesh.ARRAY_BONES] != null and arr[Mesh.ARRAY_WEIGHTS] != null:
				var bones = arr[Mesh.ARRAY_BONES]
				var wts = arr[Mesh.ARRAY_WEIGHTS]
				var per: int = bones.size() / v.size()
				vj.resize(v.size())
				for q in v.size():
					var best := 0
					for w in per:
						if wts[q * per + w] > wts[q * per + best]:
							best = w
					vj[q] = String(skin_map.get(int(bones[q * per + best]), ""))
			for q in range(0, order.size() - 2, 3):
				var j := own_joint
				if not vj.is_empty():
					j = vj[order[q]]
					if j != vj[order[q + 1]] and vj[order[q + 1]] == vj[order[q + 2]]:
						j = vj[order[q + 1]]  # (two of its three corners agree)
				var part := String(JOINTS.get(j, ""))
				if part == "" or not joints.has(j):
					loose += 1
					continue
				var key := part + "_" + col
				if not by.has(key):
					by[key] = [[], [], [], [], []]  # (plain arrays: a packed one inside an Array is handed out as a copy)
				var ost: SurfaceTool = null
				if own:
					var ok := "%s|%d|%s|%s" % [part, mat.get_instance_id() if mat != null else 0, uv != null, uv2 != null]
					if not own_st.has(ok):
						var nst := SurfaceTool.new()
						nst.begin(Mesh.PRIMITIVE_TRIANGLES)
						own_st[ok] = [part, nst, mat, int(own_n.get(part, 0)), 0]
						own_n[part] = int(own_n.get(part, 0)) + 1
					ost = own_st[ok][1]
					(by[key][3] as Array).append(role)
					(by[key][4] as Array).append(int(own_st[ok][3]) << 24 | int(own_st[ok][4]))
					own_st[ok][4] += 1
				var at: Vector3 = joints[j]
				for c in 3:
					var w := order[q + c]
					var p: Vector3 = (g * v[w]) * scale - at
					var n: Vector3 = (gb * nr[w]).normalized() * nk
					(by[key][0] as Array).append(p)
					(by[key][1] as Array).append(n)
					if own:
						var vcol: Color = (vc as PackedColorArray)[w] if use_vc else Color.WHITE
						(by[key][2] as Array).append(Color(mc.r * vcol.r, mc.g * vcol.g, mc.b * vcol.b, 1.0))
						ost.set_normal(n)
						if uv != null:
							ost.set_uv((uv as PackedVector2Array)[w])
						if uv2 != null:
							ost.set_uv2((uv2 as PackedVector2Array)[w])
						ost.set_color(vcol)
						ost.add_vertex(p)
					if foot_lo.has(part):
						var f: Vector3 = foot_lo[part]
						foot_lo[part] = Vector3(minf(f.x, p.z), minf(f.y, p.y), maxf(f.z, p.z))
				tris += 1
	if tris > TRIS_MAX:
		return {"error": "%d triangles: over the limit of %d" % [tris, TRIS_MAX]}
	if tris == 0:
		return {"error": "no part of it hangs on a JOINT_<part> (its objects parented to the joints, or one mesh weighted to the bones)" if unknown.is_empty() and joints.is_empty()
			else "its joints were found but no mesh hangs on one"}
	if loose > 0:
		notes.append("%d triangles hang on no joint the game uses: left out" % loose)
	if not turned.is_empty():
		notes.append("%d piece%s inside out (faces pointing in), turned the right way out: %s" % [turned.size(), " was" if turned.size() == 1 else "s were",
			", ".join(turned.slice(0, 6)) + (" ..." if turned.size() > 6 else "")])
	var meshes := {}
	for key: String in by:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array(by[key][0])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array(by[key][1])
		if not (by[key][2] as Array).is_empty():
			a[Mesh.ARRAY_COLOR] = PackedColorArray(by[key][2])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if own:
			am.set_meta("roles", PackedByteArray(by[key][3]))
			am.set_meta("own_src", PackedInt32Array(by[key][4]))
		meshes[key] = am
	var own_meshes := {}  # part -> ArrayMesh, a surface per material
	var slimmed := {}
	for ok: String in own_st:
		var part := String(own_st[ok][0])
		var ost: SurfaceTool = own_st[ok][1]
		var mat: Material = own_st[ok][2]
		if mat == null:
			mat = StandardMaterial3D.new()
		elif not slimmed.has(mat):
			slimmed[mat] = true
			_slim(mat)
		ost.index()
		if ok.ends_with("|true|false") or ok.ends_with("|true|true"):
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).normal_enabled:
				ost.generate_tangents()  # (its normal map needs them)
		ost.set_material(mat)
		own_meshes[part] = ost.commit(own_meshes.get(part))
	var missing: Array = REQUIRED.filter(func(j): return not joints.has(j))
	var out := {"meshes": meshes, "joints": joints, "own": _rig_of(joints, foot_lo, notes), "missing": missing.map(func(j): return "JOINT_" + j),
		"unknown": unknown, "notes": notes, "tris": tris}
	if own:
		out["own_meshes"] = own_meshes
	if nozzle_dirs.has("nozzler"):  # (a turned nozzle empty: the plume points its way; the right's, else the left's mirrored)
		out["own"]["nozzle_dir"] = nozzle_dirs["nozzler"]
	elif nozzle_dirs.has("nozzlel"):
		out["own"]["nozzle_dir"] = Vector3(-nozzle_dirs["nozzlel"].x, nozzle_dirs["nozzlel"].y, nozzle_dirs["nozzlel"].z)
	return out


## Which way a mesh's faces point, for _parts. The game draws a triangle's front only, so a piece inside out (its faces wound
## inwards, as a scripted model can come out: moistbobo 2026-12-18) shows its inside and hides its outside. A CLOSED piece's
## signed volume says which: wound outwards (Godot's order) below 0, inside out above. An open one is left as it is, whatever
## its sign: an intake's walls or a recess face inwards on purpose (the F-4's own intakes, grooves and pad trims would read as
## inside out). "turn": reverse every triangle (inside out, or mirrored, not both); "normals_in": its normals point the other
## way from its faces as they'll be drawn (so they're reversed too, or it's lit from behind).
static func _facing(v: PackedVector3Array, nr: PackedVector3Array, order: PackedInt32Array, g: Transform3D, gb: Basis, mirrored: bool) -> Dictionary:
	var wp := PackedVector3Array()
	wp.resize(v.size())
	var mid := Vector3.ZERO
	for i in v.size():
		wp[i] = g * v[i]
		mid += wp[i]
	mid /= maxf(1.0, float(v.size()))
	var sv := 0.0
	var av := 0.0
	for q in range(0, order.size() - 2, 3):
		var x := (wp[order[q]] - mid).dot((wp[order[q + 1]] - mid).cross(wp[order[q + 2]] - mid))
		sv += x
		av += absf(x)
	if mirrored:
		sv = -sv  # (as it will be wound once put back)
	var inside := av > 1e-9 and sv > 0.25 * av and _closed(wp, order)
	var turn := mirrored != inside
	var agree := 0
	var against := 0
	for q in range(0, order.size() - 2, 3):
		var a := wp[order[q]]
		var b := wp[order[q + 2] if turn else order[q + 1]]
		var c := wp[order[q + 1] if turn else order[q + 2]]
		var fn := (a - c).cross(a - b)  # (Godot's front: Plane(a, b, c)'s normal)
		var vn := gb * (nr[order[q]] + nr[order[q + 1]] + nr[order[q + 2]])
		var d := fn.dot(vn)
		if d > 0.0:
			agree += 1
		elif d < 0.0:
			against += 1
	return {"turn": turn, "inside_out": inside, "normals_in": against > agree}


## True if a mesh is closed: its corners welded by place (a tenth of a millimetre; a UV or normal seam splits a vertex, not the
## surface), nearly every edge is shared by two triangles (1% open allowed: a small hole, a stray edge).
static func _closed(wp: PackedVector3Array, order: PackedInt32Array) -> bool:
	var weld := {}  # Vector3i -> id
	var ids := PackedInt32Array()
	ids.resize(wp.size())
	for i in wp.size():
		var k := Vector3i((wp[i] * 10000.0).round())
		if not weld.has(k):
			weld[k] = weld.size()
		ids[i] = weld[k]
	var edges := {}  # (lower id << 32 | higher id) -> triangles using it
	for q in range(0, order.size() - 2, 3):
		for c in 3:
			var a := ids[order[q + c]]
			var b := ids[order[q + (c + 1) % 3]]
			if a == b:
				continue
			var e := (mini(a, b) << 32) | maxi(a, b)
			edges[e] = int(edges.get(e, 0)) + 1
	if edges.is_empty():
		return false
	var open := 0
	for e in edges:
		if int(edges[e]) == 1:
			open += 1
	return open <= edges.size() / 100


## A material's colour for its painted copy (the far silhouette, the wreck's pieces, the cockpit's own arms): its albedo, times its
## texture's average (sRGB, as the livery's paint).
static func _own_colour(mat: Material) -> Color:
	var m := mat as BaseMaterial3D
	if m == null:
		return Color(0.6, 0.6, 0.6)
	var c := m.albedo_color
	var t := m.albedo_texture
	if t != null:
		var img := t.get_image()
		if img != null and not img.is_empty():
			img = img.duplicate() as Image
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			while img.get_width() > 8 or img.get_height() > 8:  # (halving: each step a 2 x 2 average)
				img.resize(maxi(1, img.get_width() / 2), maxi(1, img.get_height() / 2), Image.INTERPOLATE_BILINEAR)
			var s := Color(0, 0, 0, 0)
			for y in img.get_height():
				for x in img.get_width():
					s += img.get_pixel(x, y)
			s /= float(img.get_width() * img.get_height())
			c = Color(c.r * s.r, c.g * s.g, c.b * s.b, 1.0)
	return Color(c, 1.0)


## A material's pictures as the game keeps them: no side over 2048 px (a 4K one held uncompressed is 85 MB), with mipmaps (no
## shimmer far off).
static func _slim(mat: Material) -> void:
	var m := mat as BaseMaterial3D
	if m == null:
		return
	for ti in BaseMaterial3D.TEXTURE_MAX:
		var t := m.get_texture(ti)
		if t == null:
			continue
		var img := t.get_image()
		if img == null or img.is_empty():
			continue
		img = img.duplicate() as Image
		if img.is_compressed():
			img.decompress()
		var big := maxi(img.get_width(), img.get_height())
		if big > 2048:
			var k := 2048.0 / float(big)
			img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		if not img.has_mipmaps():
			img.generate_mipmaps()
		m.set_texture(ti, ImageTexture.create_from_image(img))


## The joint table the bones give (MechModel.RIGS' keys, the right side's; a left-only joint mirrored). Only what was found.
static func _rig_of(J: Dictionary, foot_lo: Dictionary, notes: Array) -> Dictionary:
	var side := func(j: String):  # the right's, else the left's mirrored
		if J.has(j + "r"):
			return J[j + "r"]
		if J.has(j + "l"):
			return Vector3(-J[j + "l"].x, J[j + "l"].y, J[j + "l"].z)
		return null
	var rel := func(a, b):
		return (a as Vector3) - (b as Vector3) if a != null and b != null else null
	var own := {}
	var put := func(k: String, v) -> void:
		if v != null:
			own[k] = v
	var hips = J.get("hips")
	var torso = J.get("torso_waist")
	if hips != null:
		own["hip_height"] = (hips as Vector3).y
	put.call("torso", rel.call(torso, hips))
	put.call("head", rel.call(J.get("head"), torso))
	put.call("arm", rel.call(side.call("arm"), torso))
	put.call("elbow", rel.call(side.call("fore"), side.call("arm")))
	put.call("grip", rel.call(side.call("palm"), side.call("fore")))
	put.call("leg", rel.call(side.call("thigh"), hips))
	put.call("unit", rel.call(side.call("unit"), hips))
	put.call("unit_arm", rel.call(side.call("uarm"), hips))
	put.call("unit_nozzle", rel.call(side.call("nozzle"), side.call("unit")))
	var th = rel.call(side.call("shin"), side.call("thigh"))
	var sh = rel.call(side.call("foot"), side.call("shin"))
	if th != null:
		own["thigh_l"] = (th as Vector3).length()
	if sh != null:
		own["shin_l"] = (sh as Vector3).length()
	for pair in [["the upper arms", own.get("elbow")], ["the thighs", th], ["the shins", sh]]:
		var d = pair[1]
		if d != null and Vector2(d.x, d.z).length() > 0.08 * absf(d.y) + 0.05:
			notes.append("%s don't hang straight down in the file (%.2f m off over %.2f m): the game hangs them straight, so the parts will sit a little off" % [pair[0], Vector2(d.x, d.z).length(), absf(d.y)])
	if own.has("elbow"):
		own["elbow"] = Vector3(0, -(own["elbow"] as Vector3).length(), 0)  # (the game's arms hang straight: the length)
	var f: Vector3 = foot_lo["footr"] if foot_lo["footr"].y < 1e8 else foot_lo["footl"]
	if f.y < 1e8:  # (the foot's own shape: its sole under the ankle, how far it runs ahead and behind)
		own["ankle_h"] = maxf(-f.y, 0.1)
		own["heel"] = maxf(-f.x, 0.2)  # (MechModel's "heel": the sole AHEAD of the ankle; "toe": behind it)
		own["toe"] = maxf(f.z, 0.2)
	return own


## The model as MechV3._glb_meshes wants a Blender build: a node of MeshInstance3Ds named "<part>_<colour>", each in its part's frame.
static func scene_of(id: String) -> Node:
	var e := entry(id)
	var root := Node3D.new()
	if e.is_empty() or String(e["glb"]) == "":
		return root
	var r := load_model(String(e["glb"]), float(e["scale"]), bool(e["own_mats"]), e["colours"])
	if r.has("error"):
		if not e.get("warned", false):
			e["warned"] = true
			push_warning("TSF CUSTOM %s: %s (its base machine's model shown)" % [id, r["error"]])
		return root
	for key: String in r["meshes"]:
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = r["meshes"][key]
		root.add_child(mi)
	return root


## The parts a custom model brings ({} if it can't be read): MechV3.plates fills the rest from the base machine.
static func parts_of(id: String) -> Dictionary:
	var e := entry(id)
	if e.is_empty() or String(e["glb"]) == "":
		return {}
	var r := load_model(String(e["glb"]), float(e["scale"]), bool(e["own_mats"]), e["colours"])
	var out := {}
	for key: String in r.get("meshes", {}):
		out[key.get_slice("_", 0)] = true
	return out


## A machine wearing its own materials ("materials": "own"): {part: ArrayMesh, its surfaces in the file's materials}, drawn in
## place of the painted parts (MechV3.plates). {} for a livery-painted one, or one that can't be read.
static func own_of(id: String) -> Dictionary:
	var e := entry(id)
	if e.is_empty() or String(e["glb"]) == "" or not bool(e["own_mats"]):
		return {}
	return load_model(String(e["glb"]), float(e["scale"]), true, e["colours"]).get("own_meshes", {})
