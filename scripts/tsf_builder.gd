class_name TsfBuilder
extends Control
## MODS > TSF BUILDER (the Developer 2026-12-15, for 0.7.6): a player's own TSF model as a machine to fly, with no Godot project.
## The modder rigs the model in Blender to the shared joints (JOINT_<part>: the modding kit's skeleton) and exports ONE .glb.
## Here: NEW TSF picks the .glb, a name and a base machine (it lends the animations, cockpit, stats, hands and pylons); the joints
## are read from the model (TsfCustom.load_model: what's missing or misnamed is listed, what can be loaded is); the machine is
## shown standing, walking and aiming its rifle; sliders set what the joints can't say (the grip, the pylons and the sword
## mount, the jump units and their nozzles, the foot, the overall height); SAVE TO <NAME> MOD writes tsf/<id>/<id>.glb and
## tsf/<id>/tsf.json into a folder mod (ModSavePanel, Mods.write_bytes / write_file). A saved one is in the hangar's MACHINE
## pick at once, and from the mod after a restart. Reopening one (YOUR TSFs) loads its values.
## (list item 89, moistbobo's request, 0.7.10) The sliders move the machine on show as they move (_live: no rebuild while one's
## dragged; the few a build bakes something of are built once when it's let go, AFTER); PLUMES keeps the jump units lit in every
## view; ESC or DONE with unsaved changes asks first (LEAVE / STAY).
##
## Tests: --tsfb-test=<glb>|<name>|<base>|<mod name>[|<shots dir>] imports through the same calls the buttons make, saves
## into a new mod, prints TSFB TEST lines and quits (windowed with a shots dir: builder_stand / _walk / _aim.png). --tsfb-own:
## MATERIALS: MODEL'S OWN first. --tsfb-live: then drives the sliders (each moved part on the same frame, the ms per step, live
## against a rebuild), PLUMES and ESC (shots: live_before / live_mid / live_after / plumes_stand / esc_box.png).

signal closed

const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const TEXT := Color(0.92, 0.95, 0.97)
const BAD := Color(1.0, 0.45, 0.35)
const BG := Color(0.015, 0.035, 0.055, 0.9)
const BASE_H := 720.0
const COL_W := 300.0
const PREVIEW := "builder_preview"  # the id the machine on show is registered under (never saved, never in a pick)
const BASE_NAMES := {"f4": "TYPE-77 GEKISHIN", "f15": "TYPE-89 KAGEROU", "t94": "TYPE-94 SHIRANUI"}
const VIEWS := ["STAND", "WALK", "AIM", "BURN"]
const WALK_SPEED := 7.0  # m/s
## The sliders: [rig key, axis (-1 a plain number), label, hint, lowest, highest]. Metres.
const SLIDERS := [
	["#", 0, "OVERALL", "", 0, 0],
	["scale", -1, "HEIGHT", "The whole machine bigger or smaller.", 0.5, 2.0],
	["#", 0, "HANDS", "", 0, 0],
	["grip", 1, "GRIP DOWN THE ARM", "Where the hand sits: the elbow to the palm.", -6.0, -1.5],
	["grip", 0, "GRIP OUT", "The palm out from the forearm's line.", -1.0, 1.0],
	["grip", 2, "GRIP FORWARD", "The palm ahead of (-) or behind the forearm's line.", -1.0, 1.0],
	["#", 0, "BACK PYLONS", "", 0, 0],
	["jian_shift", 0, "PYLONS OUT", "Both back pylons, out from the middle.", -2.0, 2.0],
	["jian_shift", 1, "PYLONS UP", "", -3.0, 3.0],
	["jian_shift", 2, "PYLONS BACK", "", -3.0, 3.0],
	["sword_shift", 0, "SWORD MOUNT OUT", "The sword's pylon on its own, on top of the pylons' place.", -2.0, 2.0],
	["sword_shift", 1, "SWORD MOUNT UP", "", -3.0, 3.0],
	["sword_shift", 2, "SWORD MOUNT BACK", "", -3.0, 3.0],
	["#", 0, "JUMP UNITS", "", 0, 0],
	["unit", 0, "UNITS OUT", "Where each jump unit hangs, from the hips.", 1.0, 7.0],
	["unit", 1, "UNITS UP", "", -3.0, 4.0],
	["unit", 2, "UNITS BACK", "", -1.0, 6.0],
	["unit_arm", 0, "UNIT ARM OUT", "The ball joint each unit's arm swings on, from the hips.", 0.5, 5.0],
	["unit_arm", 1, "UNIT ARM UP", "", -2.0, 4.0],
	["unit_arm", 2, "UNIT ARM BACK", "", -1.0, 5.0],
	["unit_nozzle", 1, "NOZZLE UP", "Where the flame comes out, from the unit's joint.", -2.0, 3.0],
	["unit_nozzle", 2, "NOZZLE BACK", "", 0.0, 9.0],
	["#", 0, "NOZZLE PLUME", "", 0, 0],
	["nozzle", 0, "PLUME OUT", "The flame's place, moved from the nozzle. Both units.", -3.0, 3.0],
	["nozzle", 1, "PLUME UP", "", -3.0, 3.0],
	["nozzle", 2, "PLUME BACK", "", -3.0, 3.0],
	["nozzle", 3, "PLUME PITCH", "Tip the flame up (+) or down (-), in degrees.", -60.0, 60.0],
	["nozzle", 4, "PLUME YAW", "Turn the flame outward (+) or inward (-), in degrees.", -60.0, 60.0],
	["nozzle", 5, "PLUME SIZE", "The flame's width and length, a multiple.", 0.4, 2.5],
	["nozzle", 6, "PLUME ROLL", "Spin a flat flame about its own length, in degrees: outer edge up (+) or down (-).", -90.0, 90.0],
	["nozzle", 7, "PLUME WIDTH", "The flame wider or narrower, a multiple.", 0.2, 4.0],
	["nozzle", 8, "PLUME THICKNESS", "The flame thicker or thinner, a multiple.", 0.2, 4.0],
	["#", 0, "FEET", "", 0, 0],
	["heel", -1, "SOLE AHEAD OF THE ANKLE", "How far the foot reaches forward.", 0.5, 5.0],
	["toe", -1, "SOLE BEHIND THE ANKLE", "How far it reaches back.", 0.3, 4.0],
	["ankle_h", -1, "ANKLE OVER THE GROUND", "The ankle joint's height over the sole.", 0.3, 4.0],
	["#", 0, "BASE COCKPIT BLOCK", "", 0, 0],
	["cockpit_offset", 0, "BLOCK OUT", "The base's cockpit block moved sideways.", -4.0, 4.0],
	["cockpit_offset", 1, "BLOCK UP", "", -4.0, 4.0],
	["cockpit_offset", 2, "BLOCK BACK", "", -4.0, 4.0],
]
## The sliders shown on the machine as they move (list item 89): MechV3.rig_live lays them on it, HEIGHT scales it as built. AFTER:
## those a build bakes something of (the model's own meshes at a HEIGHT, the base's lent parts at their own size; the stances off the
## ankle; the bay's box) are built once more when the slider's let go (or SETTLE s after a click or the wheel), so what's shown is what's
## saved. The rest match a fresh build as they are (--tsfb-live checks it).
const LIVE := ["scale", "grip", "jian_shift", "sword_shift", "unit", "unit_arm", "unit_nozzle", "nozzle", "heel", "toe", "ankle_h", "cockpit_offset"]
const AFTER := ["scale", "ankle_h", "cockpit_offset"]
const SETTLE := 0.3

var work := {}  # the machine on the bench: {id, name, base, src (the .glb: any path), scale, adj {rig key: value, the sliders' own}, mod (the folder mod it was opened from), own (its own materials, not the livery)}
var report := {}  # TsfCustom.load_model's last answer for it
var _said := ""
var _view := 0
var _test_nopyl := "--tsfb-nopyl" in OS.get_cmdline_user_args()  # (tests: the base's pylon guns hidden, for shots)
var _test_pintle := "bare" if _test_nopyl else ""  # (tests: the pylons' load on the machine on show; --tsfb-live's sword pylon "empty")
var _dirty := 0.0  # s until the machine is built again (a slider moved); held while one's dragged
var _sliding := false  # (a slider's held: no rebuild till it's let go)
var _rescale := false  # (HEIGHT moved: the model read again at its new size before anything reads its joints, _fresh)
var _built_scale := 1.0  # (the HEIGHT the machine on show was built at)
var _plumes := false  # PLUMES: the jump units lit in every view
var _clean := ""  # the machine as last loaded or saved (_state): ESC / DONE ask while it differs
var _ask: Control  # the LEAVE / STAY box, while it's up
var rebuilds := 0  # (tests: machines built)

var _vpc: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var mech: MechModel
var _yaw := 0.55  # (its front, a little from its left)
var _pitch := 0.14
var _dist := 52.0
var _dragging := false
var _root: Control
var _left: VBoxContainer
var _right: VBoxContainer
var _name: LineEdit
var _status: Label
var _dialog: FileDialog
var _save: ModSavePanel
var _base := "f4"
var _own := false  # MATERIALS: the model's own (moistbobo 2026-12-18), else the livery paints it


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_view()
	_build_ui()


func _ready() -> void:
	resized.connect(_layout)
	_layout()
	refresh()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tsfb-test="):
			_run_test.call_deferred(a.get_slice("=", 1))


func _exit_tree() -> void:
	TsfCustom.unregister(PREVIEW)
	MechV3.forget_custom(PREVIEW)


# ============================================================ the machine on the bench

## NEW TSF: a .glb, a name, a base machine. "" or why not (said on the page too).
func new_from(glb: String, title: String, base: String) -> String:
	title = title.strip_edges()
	if title == "":
		title = glb.get_file().get_basename().replace("_", " ")
	var id := TsfCustom.make_id(title)
	work = {"id": id, "name": title.to_upper().left(48), "base": base if base in TsfCustom.BASES and MechModel.in_build(base) else "f4", "src": glb, "scale": 1.0, "adj": {}, "mod": "", "own": _own}
	var why := _load()
	_snap()
	return why


## YOUR TSFs: one saved in a folder mod (its tsf.json on disk), its sliders as saved.
func open_saved(json_path: String, mod_id: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not d is Dictionary:
		return _fail("that tsf.json can't be read")
	var glb := json_path.get_base_dir().path_join(String(d.get("model", "")).get_file())
	work = {"id": TsfCustom.make_id(String(d.get("id", ""))), "name": String(d.get("name", "")).to_upper().left(48), "base": String(d.get("base", "f4")),
		"src": glb, "scale": clampf(float(d.get("scale", 1.0)), 0.5, 2.0), "adj": {}, "mod": mod_id, "own": String(d.get("materials", "")) == "own"}
	work["cockpit_hide"] = String(d.get("cockpit", "")) == "hide"
	var nzd := TsfNozzle.parse(d.get("nozzle", null))  # (the plume adjust: one set for both units, the right's)
	if not nzd.is_empty():
		work["nozzle"] = (nzd["r"] as Dictionary).duplicate()
	var cod = d.get("cockpit_offset", null)
	if cod is Array and (cod as Array).size() == 3:
		work["cockpit_offset"] = Vector3(float(cod[0]), float(cod[1]), float(cod[2]))
	for k in ["flight", "armour", "move"]:  # (TsfStats: THE AIR DRAG TRIAL's drag, TSF STATS' armour and movement; no slider, kept as the file has them)
		if d.get(k, null) is Dictionary:
			work[k] = d[k]
	if d.get("cockpit_voice", null) is String:  # (its system voice's language, list item 46: no control here, kept as the file has it)
		work["cockpit_voice"] = d["cockpit_voice"]
	var extra := {}  # (every other key the file has, "requires_tech", "pauldron_mounts" and any the builder doesn't edit: written back as they were)
	for k: String in d:
		if not k in EDITED_KEYS:
			extra[k] = d[k]
	if not extra.is_empty():
		work["extra"] = extra
	_own = bool(work["own"])
	var why := _load()
	if why != "":
		return why
	var bones: Dictionary = report.get("own", {})
	var saved = d.get("rig", {})
	for k: String in (saved if saved is Dictionary else {}):  # (what was saved that the model's joints don't say: the sliders')
		if not TsfCustom.RIG_KEYS.has(k):
			continue
		var v = TsfCustom._value(saved[k], TsfCustom.RIG_KEYS[k])
		if v == null:
			continue
		var b = bones.get(k)
		if b == null or (v is Vector3 and (v as Vector3).distance_to(b) > 0.002) or (v is float and absf(v - float(b)) > 0.002):
			work["adj"][k] = v
	_rebuild()
	refresh()
	_snap()
	return ""


func _fail(why: String) -> String:
	_said = why
	work = {}
	report = {}
	_clean = ""  # (nothing on the bench: nothing to lose)
	_rebuild()
	refresh()
	return why


func _load() -> String:
	report = TsfCustom.load_model(String(work["src"]), float(work["scale"]), bool(work.get("own", false)), _colours())
	if report.has("error"):
		return _fail("Couldn't use %s: %s." % [String(work["src"]).get_file(), report["error"]])
	_said = ""
	_rebuild()
	refresh()
	return ""


## The file's own "livery_colours" (no control here: kept as the file has it, in "extra").
func _colours() -> Dictionary:
	return TsfCustom.parse_colours((work.get("extra", {}) as Dictionary).get("livery_colours", null), [])


## The joint table as it stands: the model's joints, the sliders' values over them.
func own_rig() -> Dictionary:
	_fresh()
	var own: Dictionary = (report.get("own", {}) as Dictionary).duplicate()
	for k in work.get("adj", {}):
		own[k] = work["adj"][k]
	return own


## A slider's value now: its own, else the model's joint, else the base machine's.
func value_of(key: String, axis: int) -> float:
	if key == "scale":
		return float(work.get("scale", 1.0))
	if key == "cockpit_offset":
		return float((work.get("cockpit_offset", Vector3.ZERO) as Vector3)[axis])
	if key == "nozzle":
		var nk: String = TsfNozzle.KEYS[axis]
		return float((work.get("nozzle", TsfNozzle.NEUTRAL) as Dictionary).get(nk, TsfNozzle.NEUTRAL[nk]))
	var v = own_rig().get(key, (MechModel.RIGS[String(work.get("base", "f4"))] as Dictionary).get(key, Vector3.ZERO if TsfCustom.RIG_KEYS[key] == TYPE_VECTOR3 else 0.0))
	return float(v[axis]) if axis >= 0 else float(v)


func set_value(key: String, axis: int, x: float) -> void:
	if work.is_empty():
		return
	if key == "scale":
		var k := x / float(work["scale"])
		for ak in work["adj"]:  # (the sliders' own values grow with the machine)
			work["adj"][ak] = work["adj"][ak] * k
		work["scale"] = x
		_rescale = true  # (the model read at its new size once, when something needs its joints: not every step of the drag)
	elif key == "nozzle":
		var nz: Dictionary = (work.get("nozzle", TsfNozzle.NEUTRAL) as Dictionary).duplicate()
		nz[TsfNozzle.KEYS[axis]] = x
		work["nozzle"] = nz
	elif key == "cockpit_offset":
		var o: Vector3 = work.get("cockpit_offset", Vector3.ZERO)
		o[axis] = x
		work["cockpit_offset"] = o
	elif axis >= 0:
		var v: Vector3 = own_rig().get(key, (MechModel.RIGS[String(work["base"])] as Dictionary).get(key, Vector3.ZERO))
		v[axis] = x
		work["adj"][key] = v
	else:
		work["adj"][key] = x
	if not _live(key):
		_dirty = 0.2
	elif key in AFTER:
		_dirty = SETTLE


## A slider's change on the machine on show at once, no rebuild (list item 89, moistbobo's request): HEIGHT scales it as built; the
## rest are its joint table worked out as a rebuild works it out (TsfCustom.register, the same entry again) and laid on it
## (MechV3.rig_live). false: it must be built again (none on show, or one built at another HEIGHT).
func _live(key: String) -> bool:
	if mech == null or not key in LIVE:
		return false
	if key == "scale":
		mech.scale = Vector3.ONE * (float(work["scale"]) / _built_scale)
		return true
	if _rescale or not is_equal_approx(float(work["scale"]), _built_scale):
		return false
	if TsfCustom.register(_preview_data()) != "":
		return false
	MechV3.rig_live(mech, TsfCustom.entry(PREVIEW)["rig"])
	return true


## The model read again at its new HEIGHT (a HEIGHT slider moved since).
func _fresh() -> void:
	if _rescale and not work.is_empty():
		_rescale = false
		report = TsfCustom.load_model(String(work["src"]), float(work["scale"]), bool(work.get("own", false)), _colours())


## The machine as it would be saved, to tell an unsaved change ("" for none on the bench).
func _state() -> String:
	return "" if work.is_empty() or report.has("error") else JSON.stringify(_data())


func _snap() -> void:
	_clean = _state()


func unsaved() -> bool:
	return _state() != _clean


## The tsf.json keys the builder writes itself (_data); any other key of a loaded file is kept as it was (work["extra"]).
const EDITED_KEYS := ["format", "id", "name", "base", "model", "scale", "rig", "materials", "cockpit", "cockpit_offset", "flight", "armour", "move", "nozzle", "cockpit_voice"]


func _data() -> Dictionary:
	var d := {"format": 1, "id": work["id"], "name": work["name"], "base": work["base"], "model": String(work["id"]) + ".glb",
		"scale": snappedf(float(work["scale"]), 0.001), "rig": TsfCustom.rig_json(own_rig())}
	if bool(work.get("own", false)):
		d["materials"] = "own"
	if bool(work.get("cockpit_hide", false)):
		d["cockpit"] = "hide"
	var co: Vector3 = work.get("cockpit_offset", Vector3.ZERO)
	if co != Vector3.ZERO:
		d["cockpit_offset"] = [snappedf(co.x, 0.001), snappedf(co.y, 0.001), snappedf(co.z, 0.001)]
	for k in ["flight", "armour", "move"]:
		if work.get(k, null) is Dictionary:
			d[k] = work[k]
	var nzj := TsfNozzle.json({"r": work["nozzle"]}) if work.get("nozzle", null) is Dictionary else {}
	if not nzj.is_empty():
		d["nozzle"] = nzj
	if work.get("cockpit_voice", null) is String:
		d["cockpit_voice"] = work["cockpit_voice"]
	if work.get("extra", null) is Dictionary:
		for k: String in work["extra"]:
			d[k] = work["extra"][k]
	return d


func _rebuild() -> void:
	var walked := Vector2.ZERO  # (WALK: where it had got to, so a rebuild once a slider's let go doesn't send it back to the start)
	if mech != null:
		walked = Vector2(mech.position.z, mech.stride)
		mech.queue_free()
		mech = null
	_dirty = 0.0
	TsfCustom.unregister(PREVIEW)
	MechV3.forget_custom(PREVIEW)
	if work.is_empty():
		return
	var why := TsfCustom.register(_preview_data())
	if why != "":
		_said = why
		return
	var liv: Dictionary = Pilots.livery() if Pilots.has_pilot() else {}
	if _test_pintle != "":  # (tests: no pylon guns on the back)
		liv = liv.duplicate(true)
		liv["pintle"] = _test_pintle
	mech = MechModel.new(Color.WHITE, Color.WHITE, true, liv.duplicate(true), 4, PREVIEW)
	mech.rotation.y = PI
	mech.position.z = walked.x
	mech.stride = walked.y
	_holder.add_child(mech)
	_built_scale = float(work["scale"])
	rebuilds += 1


## The machine on show as TsfCustom registers it (never saved, in no pick).
func _preview_data() -> Dictionary:
	var d := _data()
	d["id"] = PREVIEW
	d["rig"] = own_rig()
	d["cockpit_offset"] = work.get("cockpit_offset", Vector3.ZERO)
	if work.get("nozzle", null) is Dictionary:
		d["nozzle"] = {"r": work["nozzle"]}
	d["glb"] = work["src"]
	d["hidden"] = true
	return d


# ============================================================ saving

## SAVE TO <NAME> MOD: the .glb and its tsf.json into the folder mod; the machine registered at once.
func save_to(mod_id: String) -> String:
	if work.is_empty() or report.has("error"):
		return "Nothing to save yet: NEW TSF first."
	var id := String(work["id"])
	var bytes := FileAccess.get_file_as_bytes(String(work["src"]))
	if bytes.is_empty():
		return "NOT SAVED: the model file %s has gone." % String(work["src"]).get_file()
	var dir := "res://tsf/%s/" % id
	var why := Mods.write_bytes(mod_id, dir + id + ".glb", bytes, "TSF BUILDER: %s, the model" % work["name"])
	if why == "":
		why = Mods.write_file(mod_id, dir + "tsf.json", JSON.stringify(_data(), "\t", false) + "\n", "TSF BUILDER: %s, its joints and settings" % work["name"])
	var nm := String(Mods.find_mod(mod_id).get("name", mod_id)).to_upper()
	if why != "":
		return "NOT SAVED to %s: %s." % [nm, why]
	_snap()  # (saved: nothing to lose on ESC)
	var disk := String(Mods.find_mod(mod_id).get("file", "")).path_join("tsf").path_join(id).path_join("tsf.json")
	why = TsfCustom.register_file(disk, mod_id)  # (in the hangar's pick now; from the mod itself after a restart)
	MechV3.forget_custom(id)
	work["mod"] = mod_id
	work["src"] = disk.get_base_dir().path_join(id + ".glb")
	print("TSFB SAVE %s -> mod %s (%s)" % [id, mod_id, "registered" if why == "" else why])
	refresh.call_deferred()
	return "SAVED %s to the %s mod. Pick it in the hangar: LOADOUT > MACHINE. The mod is ticked on the MODS page." % [work["name"], nm]


## Every custom TSF in your folder mods: [{id, name, json, mod}].
static func saved_list() -> Array:
	var out := []
	Mods.refresh()
	for m in Mods.folder_mods():
		var root := String(m.file).path_join("tsf")
		if not DirAccess.dir_exists_absolute(root):
			continue
		for sub in DirAccess.get_directories_at(root):
			var jp := root.path_join(sub).path_join("tsf.json")
			if not FileAccess.file_exists(jp):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(jp))
			if d is Dictionary:
				out.append({"id": String(d.get("id", sub)), "name": String(d.get("name", sub)).to_upper(), "json": jp, "mod": String(m.id), "mod_name": String(m.name)})
	return out


# ============================================================ the view

func _build_view() -> void:
	_vpc = SubViewportContainer.new()
	_vpc.stretch = true
	_vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vpc.mouse_filter = Control.MOUSE_FILTER_STOP
	_vpc.gui_input.connect(_view_input)
	add_child(_vpc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vpc.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.03, 0.045, 0.06)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.68, 0.78)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	_vp.add_child(env)
	for l in [[Vector3(-42, -28, 0), 1.15, Color.WHITE, true], [Vector3(-20, 150, 0), 0.35, Color(0.7, 0.8, 1.0), false], [Vector3(-10, 200, 0), 0.45, Color(0.55, 0.85, 1.0), false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 80.0
		_vp.add_child(d)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	floor_mi.mesh = pm
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(wp.xz - NODE_POSITION_WORLD.xz);
	vec2 g = abs(fract(p / 4.0 - 0.5) - 0.5) / fwidth(p / 4.0);
	float grid = 1.0 - min(min(g.x, g.y), 1.0);
	float fade = 1.0 - smoothstep(10.0, 62.0, r);
	ALBEDO = vec3(0.035, 0.05, 0.065) + vec3(0.25, 0.55, 0.7) * grid * 0.2 * fade;
	ALPHA = clamp(fade * 1.2, 0.0, 1.0);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	floor_mi.material_override = mat
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_mi.name = "floor"
	_vp.add_child(floor_mi)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_cam.near = 0.5
	_cam.far = 400.0
	_vp.add_child(_cam)
	_cam.current = true


func _process(dt: float) -> void:
	if _dirty > 0.0 and not _sliding:
		_dirty -= dt
		if _dirty <= 0.0:
			_rebuild()
			_status_text()
	if mech != null:
		mech.throttle = 0.0
		mech.stance = 0.0
		mech.grounded = true
		mech.run_mode = false
		mech.arms_up = 1.0 if _view == 2 else 0.0
		mech.plume_lit = 0.9 if _plumes else 0.0  # (PLUMES: lit in every view, the machine standing, walking or aiming as it does)
		if _view == 3:  # (BURN: the jump units lit, to see the plumes against the nozzles)
			mech.throttle = 0.9
		if _view == 1:  # (walking: the model reads its own speed off the ground it covers, so it really walks; the camera and the floor go with it)
			mech.position.z += WALK_SPEED * dt
			mech.stride += WALK_SPEED * dt / 7.0
		(_vp.get_node("floor") as Node3D).position.z = snappedf(mech.position.z, 4.0)  # (by whole grid squares: the grid stays put)
	var target := Vector3(0, 9.5 * float(work.get("scale", 1.0)), mech.position.z if mech != null else 0.0)
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_cam.global_position = target + dir * _dist
	_cam.look_at(target, Vector3.UP)


func _view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(12.0, _dist * 0.88)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(110.0, _dist / 0.88)
	elif e is InputEventMouseMotion and _dragging:
		var mm := e as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.008
		_pitch = clampf(_pitch + mm.relative.y * 0.005, -0.15, 1.1)


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _ask != null:
			_stay()  # (ESC on the box: STAY, as the pause menu's confirm and the mission builder's)
		else:
			_close()


## ESC or DONE: out of the builder, or with unsaved changes first a small box, the pause menu's confirm (its look; STAY first, so a
## stray Enter never throws work away).
func _close() -> void:
	if _ask != null:
		return
	if not unsaved():
		closed.emit()
		return
	_ask = Control.new()
	_ask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_ask)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.02, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.03, 0.05, 0.94)
	sb.border_color = Color(CYAN, 0.5)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(400, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	col.add_child(_label("// CONFIRM", 15, AMBER))
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	col.add_child(rule)
	var note := _label("Leave without saving?\nThe changes since the last save are lost.", 14, Color(1.0, 0.93, 0.8))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(380, 0)
	col.add_child(note)
	var stay := _box_button("STAY", _stay)
	col.add_child(_box_button("LEAVE", func(): closed.emit()))
	col.add_child(stay)
	stay.grab_focus.call_deferred()


func _stay() -> void:
	if _ask != null:
		_ask.queue_free()
		_ask = null


## A button in the pause menu's look (PauseMenu._button).
func _box_button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 19)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_color = Color(CYAN, 0.22)
	normal.border_width_left = 2
	normal.content_margin_left = 16
	normal.content_margin_right = 10
	normal.content_margin_top = 5
	normal.content_margin_bottom = 5
	var lit := normal.duplicate()
	lit.bg_color = Color(CYAN, 0.13)
	lit.border_color = AMBER
	lit.border_width_left = 4
	var down := lit.duplicate()
	down.bg_color = Color(AMBER, 0.25)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("hover_pressed", down)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.93, 0.8))
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.mouse_entered.connect(func(): b.grab_focus())
	b.pressed.connect(cb)
	return b


# ============================================================ the panels

func _build_ui() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var bar := HBoxContainer.new()
	bar.position = Vector2(24, 14)
	bar.add_theme_constant_override("separation", 14)
	bar.add_child(_label("TSF BUILDER", 22, CYAN))
	bar.add_child(_label("your own TSF model as a machine to fly", 12, Color(DIM, 0.7)))
	_root.add_child(bar)
	_left = _column()
	_right = _column()
	_root.add_child(_left.get_meta("scroll"))
	_root.add_child(_right.get_meta("scroll"))


func _column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.custom_minimum_size = Vector2(COL_W, 0)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pn := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = Color(CYAN, 0.3)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	pn.add_theme_stylebox_override("panel", sb)
	pn.add_child(v)
	sc.add_child(pn)
	v.set_meta("scroll", sc)
	return v


func _layout() -> void:
	if _root == null:
		return
	var k := clampf(size.y / BASE_H, 0.6, 3.0)
	UiFrame.sharp(_root, k)
	_root.size = size / k
	var h := _root.size.y - 56.0 - 16.0
	for pair in [[_left, 24.0], [_right, _root.size.x - 24.0 - COL_W - 22.0]]:
		var sc: ScrollContainer = (pair[0] as VBoxContainer).get_meta("scroll")
		sc.position = Vector2(pair[1], 56.0)
		sc.size = Vector2(COL_W + 22.0, h)


func refresh() -> void:
	if _left == null:
		return
	_sliding = false  # (the sliders are made again: none held)
	for col in [_left, _right]:
		for c in col.get_children():
			if c == _save:
				col.remove_child(c)  # (kept: its picked mod)
			else:
				c.queue_free()
	# --- left: the model ---
	_left.add_child(_head("NEW TSF"))
	_left.add_child(_small("Rig your model in Blender to the modding kit's joints (JOINT_<part>), export one .glb, and choose it here."))
	_name = LineEdit.new()
	_name.placeholder_text = "its name, e.g. TYPE-00 TAKEMIKAZUCHI"
	_name.max_length = 48
	_name.text = String(work.get("name", ""))
	_name.add_theme_font_size_override("font_size", 13)
	_name.text_changed.connect(func(t: String):
		if not work.is_empty():
			work["name"] = t.strip_edges().to_upper()
			if String(work["mod"]) == "":  # (a new one takes its id from its name; a saved one keeps its id)
				work["id"] = TsfCustom.make_id(t))
	_left.add_child(_name)
	_left.add_child(_small("BASE MACHINE: it lends the animations, cockpit, stats, hands and pylons."))
	for b: String in TsfCustom.BASES:
		if MechModel.in_build(b):
			_left.add_child(_chip(BASE_NAMES[b], String(work.get("base", _base)) == b, _pick_base.bind(b)))
	_left.add_child(_small("MATERIALS: the livery paints it (by its material names), or it wears the model's own materials and textures."))
	var mr := HBoxContainer.new()
	mr.add_theme_constant_override("separation", 4)
	for o in [[false, "LIVERY"], [true, "MODEL'S OWN"]]:
		var mc := _chip(String(o[1]), _own == bool(o[0]), _pick_own.bind(bool(o[0])))
		mc.clip_text = false
		mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mr.add_child(mc)
	_left.add_child(mr)
	if not work.is_empty():
		var hc := CheckBox.new()
		hc.text = "HIDE BASE COCKPIT"
		hc.tooltip_text = "Don't draw the base machine's cockpit block, bay and hatch face on the outside. The cockpit view is unaffected."
		hc.add_theme_font_size_override("font_size", 12)
		hc.button_pressed = bool(work.get("cockpit_hide", false))
		hc.toggled.connect(func(on: bool):
			work["cockpit_hide"] = on
			_rebuild())
		_left.add_child(hc)
	_left.add_child(_chip("CHOOSE A .GLB ..." if work.is_empty() else "CHOOSE ANOTHER .GLB ...", false, _ask_file))
	_status = _small("")
	_left.add_child(_status)
	_status_text()
	var saved := saved_list()
	if not saved.is_empty():
		_left.add_child(_head("YOUR TSFs"))
		for s: Dictionary in saved:
			_left.add_child(_chip("%s   (%s)" % [s["name"], s["mod_name"]], String(work.get("id", "")) == String(s["id"]) and String(work.get("mod", "")) == String(s["mod"]),
				func(): open_saved(String(s["json"]), String(s["mod"]))))
	_left.add_child(_chip("DONE", false, _close))
	# --- right: the view, the sliders, the save ---
	_right.add_child(_head("SHOW IT"))
	var vr := HBoxContainer.new()
	vr.add_theme_constant_override("separation", 4)
	for i in VIEWS.size():
		var vc := _chip(VIEWS[i], _view == i, func(): _view = i; refresh())
		vc.clip_text = false
		vc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vr.add_child(vc)
	_right.add_child(vr)
	var pc := _chip("PLUMES ON" if _plumes else "PLUMES OFF", _plumes, func(): _plumes = not _plumes; refresh())
	pc.tooltip_text = "The jump units' plumes lit in every view, to place them by eye."
	_right.add_child(pc)
	_right.add_child(_small("Drag to turn it, the wheel to zoom."))
	if work.is_empty() or report.has("error"):
		return
	for row: Array in SLIDERS:
		if String(row[0]) == "#":
			_right.add_child(_head(String(row[2])))
			continue
		_right.add_child(_slider(row))
	_right.add_child(_chip("BACK TO THE MODEL'S OWN JOINTS", false, func():
		work["adj"] = {}
		work.erase("nozzle")
		_rebuild()
		refresh()))
	_right.add_child(_head("SAVE"))
	if _save == null:
		_save = ModSavePanel.new().setup("the model and its settings", save_to, 12)
	_right.add_child(_save)


## MATERIALS: the livery's paint or the model's own (its textures read only then).
func _pick_own(on: bool) -> void:
	_own = on
	if not work.is_empty() and bool(work.get("own", false)) != on:
		work["own"] = on
		_load()  # (the sliders stay as they were)
		return
	refresh()


func _pick_base(b: String) -> void:
	_base = b
	if not work.is_empty():
		work["base"] = b
		_rebuild()
	refresh()


func _status_text() -> void:
	if _status == null or not is_instance_valid(_status):
		return
	var lines := PackedStringArray()
	if _said != "":
		lines.append(_said)
	if not work.is_empty() and not report.has("error"):
		lines.append("%s: %d triangles, %d of %d joints found." % [String(work["src"]).get_file(), int(report["tris"]),
			TsfCustom.REQUIRED.size() - (report["missing"] as Array).size(), TsfCustom.REQUIRED.size()])
		if not (report["missing"] as Array).is_empty():
			lines.append("MISSING: %s. Those keep the base machine's measures." % ", ".join(report["missing"]))
		if not (report["unknown"] as Array).is_empty():
			lines.append("NOT A JOINT THE GAME KNOWS (misnamed?): %s." % ", ".join(report["unknown"]))
		for n in report["notes"]:
			lines.append(String(n) + ".")
	_status.text = "\n".join(lines)
	_status.add_theme_color_override("font_color", BAD if _said != "" or not (report.get("missing", []) as Array).is_empty() else Color(DIM, 0.85))


func _ask_file() -> void:
	if _dialog == null:
		_dialog = FileDialog.new()
		_dialog.use_native_dialog = true
		_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialog.filters = PackedStringArray(["*.glb;TSF model (glTF Binary)"])
		_dialog.title = "Choose your TSF model"
		_dialog.file_selected.connect(func(p: String): new_from(p, _name.text, String(work.get("base", _base))))
		add_child(_dialog)
	_dialog.popup_centered(Vector2i(900, 600))


func _slider(row: Array) -> Control:
	var key := String(row[0])
	var axis := int(row[1])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var top := HBoxContainer.new()
	var name_l := _label(String(row[2]), 11, DIM)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var val := _label("", 11, AMBER if key == "scale" or (work["adj"] as Dictionary).has(key) or (key == "nozzle" and work.has("nozzle")) else TEXT)
	top.add_child(val)
	v.add_child(top)
	var s := HSlider.new()
	s.min_value = float(row[4])
	s.max_value = float(row[5])
	s.step = 0.01
	s.allow_lesser = true
	s.allow_greater = true
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(COL_W, 16)
	s.tooltip_text = String(row[3])
	s.set_value_no_signal(value_of(key, axis))
	val.text = _fmt(key, axis) % s.value
	s.value_changed.connect(func(x: float):
		set_value(key, axis, x)
		val.text = _fmt(key, axis) % x
		val.add_theme_color_override("font_color", AMBER))
	s.drag_started.connect(func(): _sliding = true)
	s.drag_ended.connect(func(_changed: bool):  # (let go: what a build bakes in, built now)
		_sliding = false
		if _dirty > 0.0:
			_dirty = minf(_dirty, 0.05))
	s.set_meta("row", [key, axis])  # (tests: --tsfb-live finds each slider by it)
	v.add_child(s)
	return v


## A slider's value text: a multiple, degrees or metres.
func _fmt(key: String, axis: int) -> String:
	if key == "scale" or (key == "nozzle" and axis in [5, 7, 8]):
		return "x %.2f"
	return "%.0f deg" if key == "nozzle" and axis in [3, 4, 6] else "%.2f m"


func _label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _small(t: String) -> Label:
	var l := _label(t, 11, Color(DIM, 0.8))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(COL_W, 0)
	return l


func _head(t: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_label(t, 13, AMBER))
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	return v


func _chip(t: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 12)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(AMBER, 0.14) if on else Color(0.02, 0.05, 0.075, 0.9)
	normal.border_color = AMBER if on else Color(CYAN, 0.3)
	normal.set_border_width_all(1)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.16, 0.22, 0.95)
	for k in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(k, normal if k == "normal" else hover)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", AMBER if on else DIM)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.pressed.connect(cb)
	return b


# ============================================================ the test

## --tsfb-test=<glb>|<name>|<base>|<mod name>[|<shots dir>]: NEW TSF, a slider, SAVE into a new mod, reopen it; quits.
func _run_test(arg: String) -> void:
	var p := arg.split("|")
	var shots := p[4] if p.size() > 4 else ""
	_own = "--tsfb-own" in OS.get_cmdline_user_args()
	var why := new_from(p[0], p[1], p[2])
	print("TSFB TEST new: %s  id %s  base %s  %s" % ["PASS" if why == "" else "FAIL " + why, work.get("id", ""), work.get("base", ""),
		"tris %d missing %s unknown %s notes %s" % [report["tris"], report["missing"], report["unknown"], report["notes"]] if why == "" else ""])
	if why != "":
		get_tree().quit()
		return
	print("TSFB TEST joints: %s" % TsfCustom.rig_json(report["own"]))
	if _own:
		var om: Dictionary = report.get("own_meshes", {})
		var ns := 0
		for k in om:
			ns += (om[k] as Mesh).get_surface_count()
		print("TSFB TEST own: %s  %d parts, %d surfaces" % ["PASS" if not om.is_empty() else "FAIL", om.size(), ns])
	for k in 30:
		await get_tree().process_frame
	print("TSFB TEST model: %s (style %s, custom %s)" % ["PASS" if mech != null and mech.custom == PREVIEW else "FAIL", mech.style if mech else "", mech.custom if mech else ""])
	if _own and mech != null:
		var drawn := 0
		var hidden := 0
		for h: Node3D in (mech.style_state.get("v3_own", {}) as Dictionary).values():
			for c in h.get_children():
				if c is MeshInstance3D:
					if c.has_meta("own_mesh"):
						drawn += 1
					elif (c as MeshInstance3D).layers == 0 and c in mech._part_mis:
						hidden += 1
		print("TSFB TEST own drawn: %s  %d own meshes, %d painted copies off every layer" % ["PASS" if drawn > 0 and drawn == hidden else "FAIL", drawn, hidden])
	for a in OS.get_cmdline_user_args():  # (--tsfb-nz=pitch,yaw,size,roll,width,thickness: the plume adjust set before the shots)
		if a.begins_with("--tsfb-nz="):
			var nv := a.get_slice("=", 1).split(",")
			for q in mini(nv.size(), 6):
				set_value("nozzle", 3 + q, float(nv[q]))
			_rebuild()
	for i in VIEWS.size():
		_view = i
		if i == 3 and _test_nopyl:  # (BURN from behind, both plumes in view)
			_yaw = 2.45
			_pitch = 0.3
		refresh()
		for k in 60:
			await get_tree().process_frame
		if shots != "" and DisplayServer.get_name() != "headless":
			for k in 2:
				await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute(shots)
			get_viewport().get_texture().get_image().save_png(shots.path_join("builder_%s.png" % String(VIEWS[i]).to_lower()))
	_view = 0
	set_value("jian_shift", 1, value_of("jian_shift", 1) + 0.25)  # (a slider: saved, read back below)
	var want := value_of("jian_shift", 1)
	var r := Mods.create_mod(p[3])
	if r.has("error"):
		print("TSFB TEST mod: FAIL %s" % r["error"])
		get_tree().quit()
		return
	work["extra"] = {"requires_tech": "modbugs_x"}  # (a key the builder doesn't edit: must come back after save + reopen)
	var msg := save_to(String(r["id"]))
	var id := String(work["id"])
	print("TSFB TEST save: %s  %s" % ["PASS" if msg.begins_with("SAVED") and TsfCustom.has(id) else "FAIL", msg])
	print("TSFB TEST picks: %s  %s" % ["PASS" if id in SettingsRows.tsf_picks() else "FAIL", SettingsRows.tsf_picks()])
	var list := saved_list().filter(func(s): return String(s["id"]) == id)
	why = open_saved(String(list[0]["json"]), String(list[0]["mod"])) if not list.is_empty() else "not in YOUR TSFs"
	print("TSFB TEST reopen: %s  pylons up %.3f (saved %.3f)  sliders %s  own materials %s" % ["PASS" if why == "" and absf(value_of("jian_shift", 1) - want) < 0.002
		and bool(work.get("own", false)) == _own else "FAIL " + why, value_of("jian_shift", 1), want, (work.get("adj", {}) as Dictionary).keys(), work.get("own", false)])
	print("TSFB TEST extra keys: %s" % ("PASS" if (work.get("extra", {}) as Dictionary).get("requires_tech", "") == "modbugs_x" else "FAIL"))
	for k in 10:
		await get_tree().process_frame
	if "--tsfb-live" in OS.get_cmdline_user_args():
		await _live_test(shots, String(r["id"]))  # (it closes the builder and quits)
		return
	get_tree().quit()


## --tsfb-live (list item 89): the sliders as a player drags them (the part moved on the same frame, no rebuild, the ms a step, the
## live machine against one built afresh), PLUMES, the ESC box. Ends with ESC closing a saved machine's builder, then quits.
func _live_test(shots: String, mod_id: String) -> void:
	var tree := get_tree()
	var windowed := shots != "" and DisplayServer.get_name() != "headless"
	var shot := func(nm: String) -> void:
		if windowed:
			for k in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(shots.path_join(nm + ".png"))
			print("TSFB LIVE shot %s" % shots.path_join(nm + ".png"))
	var frames := func(n: int) -> void:
		for k in n:
			await tree.process_frame
	_view = 0
	_yaw = 0.55
	_pitch = 0.14
	refresh()
	await frames.call(40)
	print("TSFB LIVE clean after reopen: %s" % ("PASS" if not unsaved() and _clean != "" else "FAIL"))
	var t0 := Time.get_ticks_usec()
	_rebuild()
	print("TSFB LIVE a rebuild (what every slider step waited for before): %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	await frames.call(60)
	var a0 := _pose_snap()
	_rebuild()
	await frames.call(60)
	var noise := _pose_diff(a0, _pose_snap())
	print("TSFB LIVE noise floor (rebuilt, nothing changed): %.4f m at %s" % [noise[0], noise[1]])
	_plumes = true  # (the plumes lit through the sliders: the nozzle's own sliders move what's seen)
	refresh()
	await frames.call(30)
	var sl := {}
	for s: HSlider in _right.find_children("*", "HSlider", true, false):
		var row: Array = s.get_meta("row", [])
		if row.size() == 2:
			sl["%s/%d" % row] = s
	var pyl := func(kind: String) -> Node3D:  # (a back pylon's base: the sword's or the gun arm's)
		for pm: Dictionary in mech.style_state.get("v3_pint", []):
			if (kind == "sword") == (String(pm.get("jian", "")) == "sword"):
				return pm["base"]
		return null
	# [key, axis, change, what it moves (read on the same frame)]
	var probes := [
		["unit", 0, 0.6, func(): return mech.units[1].position],
		["unit_arm", 1, 0.4, func(): return (mech.style_state.get("unit_arms", [null, mech])[1] as Node3D).position],
		["unit_nozzle", 2, 0.8, func(): return mech.unit_nozzle],
		["nozzle", 3, 25.0, func(): return (mech.nozzle_fx[1][1] as Basis) * Vector3(0, 0, 1) if not mech.nozzle_fx.is_empty() else Vector3.ZERO],
		["nozzle", 0, 0.5, func(): return mech.nozzle_fx[1][0] if not mech.nozzle_fx.is_empty() else Vector3.ZERO],
		["nozzle", 6, 40.0, func(): return (mech.nozzle_fx[1][3] as Basis).x if not mech.nozzle_fx.is_empty() else Vector3.RIGHT],
		["nozzle", 7, 0.6, func(): return Vector3(float(mech.nozzle_fx[1][5]), 0, 0) if not mech.nozzle_fx.is_empty() else Vector3.RIGHT],
		["nozzle", 8, 0.6, func(): return Vector3(float(mech.nozzle_fx[1][6]), 0, 0) if not mech.nozzle_fx.is_empty() else Vector3.RIGHT],
		["jian_shift", 1, 0.5, func(): return (pyl.call("gun") as Node3D).position if pyl.call("gun") != null else Vector3.ZERO],
		["sword_shift", 2, 0.5, func(): return (pyl.call("sword") as Node3D).position if pyl.call("sword") != null else Vector3.ZERO],
		["heel", -1, 0.5, func(): return Vector3(float(mech.rig["heel"]), 0, 0)],
		["toe", -1, 0.4, func(): return Vector3(float(mech.rig["toe"]), 0, 0)],
		["grip", 1, -0.4, func(): return mech.hands[1].position if mech.hands.size() == 2 else mech._grip],
		["ankle_h", -1, 0.3, func(): return Vector3(mech._ankle, 0, 0)],
		["cockpit_offset", 1, 0.6, func(): return mech.cockpit_block.position],
		["scale", -1, 0.2, func(): return mech.scale],
	]
	var all_ok := true
	for pr: Array in probes:
		var s: HSlider = sl.get("%s/%d" % [pr[0], pr[1]])
		if s == null:
			print("TSFB LIVE %s/%d: FAIL no slider" % [pr[0], pr[1]])
			all_ok = false
			continue
		var rd: Callable = pr[3]
		var pin := "empty" if pr[0] == "sword_shift" else ("bare" if _test_nopyl else "")  # (the sword alone on the right pylon: its mount to move)
		if pin != _test_pintle:
			_test_pintle = pin
			_rebuild()
			await frames.call(30)
		var was: Vector3 = rd.call()
		var v0 := s.value
		var rb := rebuilds
		var held := mech
		s.drag_started.emit()
		var t1 := Time.get_ticks_usec()
		s.value = s.value + float(pr[2])
		var ms1 := (Time.get_ticks_usec() - t1) / 1000.0
		var now: Vector3 = rd.call()
		var moved := now.distance_to(was)
		var same := mech == held and rebuilds == rb
		var worst := 0.0
		var sum := 0.0
		var stp := signf(float(pr[2])) * maxf(absf(float(pr[2])) / 40.0, 0.02)  # (a step the slider's 0.01 grid doesn't swallow)
		for k in 40:  # (a drag's sweep: 40 small steps back past where it started)
			t1 = Time.get_ticks_usec()
			s.value = s.value - stp
			var ms := (Time.get_ticks_usec() - t1) / 1000.0
			sum += ms
			worst = maxf(worst, ms)
		var ok := moved > 0.001 and same and rebuilds == rb
		all_ok = all_ok and ok
		print("TSFB LIVE %s %s/%d: %s  moved %.3f (%s -> %s) on the same frame, rebuilds +%d, first step %.2f ms, 40-step sweep avg %.2f ms max %.2f ms" % [
			"PASS" if ok else "FAIL", pr[0], pr[1], "live" if ok else "NOT LIVE", moved, was, now, rebuilds - rb, ms1, sum / 40.0, worst])
		await frames.call(45)  # (still held: no rebuild however long)
		var held_ok := rebuilds == rb
		var live := _pose_snap()
		s.drag_ended.emit(true)
		await frames.call(8)
		var after := rebuilds - rb
		print("TSFB LIVE %s/%d held 45 frames: %s rebuilds +0; let go: rebuilt %d (%s)" % [pr[0], pr[1], "PASS" if held_ok else "FAIL", after,
			("PASS" if after == 1 else "FAIL") + " AFTER key" if String(pr[0]) in AFTER else ("PASS" if after == 0 else "FAIL") + " live key"])
		if after == 0:
			_rebuild()
		await frames.call(60)
		var d := _pose_diff(live, _pose_snap())
		print("TSFB LIVE %s/%d live vs built afresh: %.4f m at %s (noise %.4f)" % [pr[0], pr[1], d[0], d[1], noise[0]])
		s.value = v0  # (back as it was, for the shots after; an AFTER key's rebuild SETTLE s on)
		await tree.create_timer(SETTLE + 0.3).timeout
		await frames.call(10)
	print("TSFB LIVE sliders: %s" % ("PASS" if all_ok else "FAIL"))
	if _test_pintle != ("bare" if _test_nopyl else ""):
		_test_pintle = "bare" if _test_nopyl else ""
		_rebuild()
	# PLUMES: lit standing and walking, the machine on its legs (not skimming); off: dark
	for on in [false, true]:
		_plumes = on
		for v in [0, 1]:
			_view = v
			refresh()
			await tree.create_timer(1.5).timeout  # (the flames fade in and out over a second)
			var lit: bool = mech.flames[0].visible and mech.flames[1].visible
			print("TSFB LIVE PLUMES %s in %s: %s  flames %s, length %.2f m, throttle %.1f, skim %.2f" % ["ON" if on else "OFF", VIEWS[v],
				"PASS" if lit == on and mech.throttle == 0.0 and mech._skim < 0.05 else "FAIL", "lit" if lit else "dark", mech.flames[1].scale.y, mech.throttle, mech._skim])
	_view = 0
	_plumes = false
	refresh()
	await frames.call(40)
	if windowed:  # (a slider mid-drag: before, held and moved, let go)
		await shot.call("live_before")
		var su: HSlider = null  # (the sliders as made again by the last refresh)
		var sb: HSlider = null
		for s in _right.find_children("*", "HSlider", true, false):
			if (s as HSlider).get_meta("row", []) == ["unit", 0]:
				su = s
			elif (s as HSlider).get_meta("row", []) == ["unit", 2]:
				sb = s
		var rb := rebuilds
		su.drag_started.emit()
		for k in 20:
			su.value += 0.08
			sb.value += 0.06
			await tree.process_frame
		await shot.call("live_mid")
		print("TSFB LIVE mid-drag shot: rebuilds +%d (want 0)" % (rebuilds - rb))
		su.drag_ended.emit(true)
		await frames.call(30)
		await shot.call("live_after")
		_plumes = true
		refresh()
		await frames.call(50)
		await shot.call("plumes_stand")
		_yaw = 2.45
		_pitch = 0.3
		await frames.call(20)
		await shot.call("plumes_stand_back")
		_yaw = 0.55
		_pitch = 0.14
		_plumes = false
		refresh()
		await frames.call(20)
	# ESC: unsaved -> the box (ESC again: STAY); DONE the same; saved -> closes
	set_value("jian_shift", 1, value_of("jian_shift", 1) + 0.3)  # (a change not saved)
	var closes := [0]
	closed.connect(func(): closes[0] += 1)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	var uns := unsaved()
	_input(esc)
	print("TSFB LIVE ESC unsaved: %s  unsaved %s, box %s, closed %d" % ["PASS" if uns and _ask != null and closes[0] == 0 else "FAIL", uns, _ask != null, closes[0]])
	await shot.call("esc_box")
	_input(esc)
	print("TSFB LIVE ESC on the box: %s  (STAY) box %s, closed %d" % ["PASS" if _ask == null and closes[0] == 0 else "FAIL", _ask != null, closes[0]])
	await frames.call(2)
	_close()
	print("TSFB LIVE DONE unsaved: %s  box %s, closed %d" % ["PASS" if _ask != null and closes[0] == 0 else "FAIL", _ask != null, closes[0]])
	_stay()
	await frames.call(2)
	var msg := save_to(mod_id)
	uns = unsaved()
	_input(esc)
	print("TSFB LIVE ESC saved: %s  %s; unsaved %s, box %s, closed %d" % ["PASS" if not uns and _ask == null and closes[0] == 1 else "FAIL", msg.left(40), uns, _ask != null, closes[0]])
	tree.quit()


## (tests) Where the machine's parts are, in the bench's frame: the bones, the hands, the units and their arms, the back pylons, the
## cockpit block, each plume's root and way.
func _pose_snap() -> Dictionary:
	var out := {}
	if mech == null:
		return out
	var inv := _holder.global_transform.affine_inverse()
	var nodes := {"hips": mech.hips, "torso": mech.torso, "head": mech.head, "block": mech.cockpit_block}
	for i in 2:
		for pair in [["arm", mech.arms], ["fore", mech.forearms], ["rifle", mech.rifles], ["leg", mech.legs], ["shin", mech.shins], ["foot", mech.feet], ["unit", mech.units], ["hand", mech.hands]]:
			if i < (pair[1] as Array).size():
				nodes["%s%d" % [pair[0], i]] = pair[1][i]
		if i < (mech.style_state.get("unit_arms", []) as Array).size():
			nodes["uarm%d" % i] = mech.style_state["unit_arms"][i]
	var pms: Array = mech.style_state.get("v3_pint", [])
	for i in pms.size():
		nodes["pylon%d" % i] = pms[i]["base"]
		nodes["pylplate%d" % i] = pms[i]["slide"]
	for k: String in nodes:
		if nodes[k] != null and is_instance_valid(nodes[k]) and (nodes[k] as Node3D).is_inside_tree():
			out[k] = inv * (nodes[k] as Node3D).global_transform
	for i in 2:
		var f: MeshInstance3D = mech.flames[i]
		if f.visible:
			var g := inv * f.global_transform
			out["plume%d" % i] = Transform3D(Basis.looking_at(g.basis.y.normalized(), Vector3.FORWARD if absf(g.basis.y.normalized().y) > 0.9 else Vector3.UP), g * Vector3(0, -0.5, 0))  # (its root and way: not its length, which flickers)
	return out


## (tests) The farthest a part sits between two _pose_snaps (m, its name): its place, or 1 m a radian of turn.
func _pose_diff(a: Dictionary, b: Dictionary) -> Array:
	var worst := [0.0, "-"]
	for k: String in a:
		if not b.has(k):
			if worst[0] < 1.0:
				worst = [1.0, k + " (gone)"]
			continue
		var ta: Transform3D = a[k]
		var tb: Transform3D = b[k]
		var d := ta.origin.distance_to(tb.origin)
		var qa := ta.basis.orthonormalized().get_rotation_quaternion()
		var qb := tb.basis.orthonormalized().get_rotation_quaternion()
		d = maxf(d, qa.angle_to(qb))
		if d > worst[0]:
			worst = [d, k]
	return worst
