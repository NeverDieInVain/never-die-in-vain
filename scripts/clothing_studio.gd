extends Node3D
## THE CLOTHING STUDIO (the Developer 2026-11-03: "create an ingame clothing studio, similar to the devplayground, have
## selectors for model (e.g. female casual, female hardsuit), then selectors for clothing (currently just the jacket),
## and toggles for showing the skeleton of the body, and the points on the jacket model i.e. where the jacket rigs to the
## skeleton"). The main menu's CLOTHING STUDIO, SETTINGS > DEBUG SCENES > PILOTS > THE CLOTHING STUDIO
## (data/debug_scenes.json), ClothingStudio.bat or `-- --debug-scene=clothing_studio`. Off the record: no save touched.
##
## A set 4 pilot body (Set4Pilot, as in the lobby) on a grey floor, playing idle / walk / jog in place. The panel:
##   MODEL     the body: the bare rigs of assets/pilots/set4 (MODELS)
##   CLOTHING  NONE or an item built for that body (CLOTHES: the file holds the body, its rig and the item, the body
##             tucked under it: tools/blender/pilot_jacket_from_figure.py); an item with no build for the body says so
##   HAIR      (the Developer 2026-11-16) NONE or one of the body's hairstyles (Set4Pilot's HAIR_F / HAIR_M): the style's hair
##             mesh from the pilot model of that style and outfit (HAIR_PREFIX), on this body's skeleton, so it goes over
##             any CLOTHING too
##   ANIM      idle / walk / jog / paused
##   SKELETON  every bone a line from its parent, a cross at each joint, in its bone's colour (the main ones named)
##   RIG POINTS the item's vertices, skinned as the game skins them, each a dot: BY BONE in the colour of the bone
##             that moves it most (match it to the skeleton's), or WEIGHT: one bone's pull, black (none) to yellow
##             (all); BONE < > picks it (also [ and ]), the skeleton showing it white; or STRETCH: each point green
##             (its mesh edges their own length) through yellow to red (stretched or squashed by STRETCH_RED or more):
##             where the item tears, bunches or gets dragged off by a bone it shouldn't follow; or CLIP (the Developer
##             2026-11-03: "any areas where its still got the body clipping under"): red where the body comes out
##             through the item this frame, yellow within CLIP_NEAR under it, green clear, faint: no body under it
##             (the head, neck and hands left out: they come out of the collar and cuffs)
##   SCAN CLIPS the lounge's clips (SCAN_CLIPS) sampled SCAN_STEPS times each and the rest pose: each point's worst poke-through,
##             written to data/clothing_clip/<build>.json (pilot_jacket_from_figure.py --push= pushes the item out there)
##   ITEM MESH shown / hidden (the dots alone);  BODY  shown / hidden
##   POSE      (the Developer 2026-11-03: "have it so i can move a skeleton arm, and then see how the jacket rigging has
##             moved with it to find any trouble spots") ON: the clips stop, the body in its rest pose; POSE BONE < >
##             (also , and .) picks any bone, the X / Y / Z sliders turn it about its own axes (degrees off its rest),
##             each bone keeps its own turn; RESET BONE / RESET POSE. The rig points follow (STRETCH shows the damage).
##   PROP      (the Developer 2026-11-03: "give option to put a prop in hand, and let me move the prop - ill position it
##             for you e.g. a smoking position, in the hand") NONE / a hand prop (assets/iso/props/hand, the size the lobby shows) on
##             the RIGHT or LEFT hand bone; MOVE X / Y / Z (cm, the hand bone's own axes) and TURN X / Y / Z (degrees);
##             RESET PROP; SAVE HOLD writes it to data/prop_holds.json (keyed prop @ model: hand, place, turn, the
##             anim and any POSE's bone turns), read back next time. ANIM's SMOKE REST / SMOKE DRAG / HOLD play the
##             right arm's hand clips over the idle (as the lounge does).
## Keys: 1 front, 2 side, 3 rear, 4 three-quarter; drag to orbit, wheel to zoom; T turntable; Esc back to the menu.
## Shots: --cs-shots=<dir> [--cs=model:<i>,cloth:<id>,hair:<style>,anim:<a>,skel,points,weight:<bone>,stretch,pose:<bone>:<x>:<y>:<z>,
## clip,prop:<file>,hand:<l|r>,nomesh,nobody,view:<v>,zoom:<d>,look:<y>] saves <dir>/clothing_studio.png and quits (windowed: it renders).
## --cs-scan [--cs=model:<i>,cloth:<id>] runs SCAN CLIPS and quits (headless is fine).

## [name, rig file]: the bare bodies
## (2026-12-15: the "hardsuit" rigs are the Meshy suit, now the MEDIUMSUIT, its pilot files msf_ / msm_. The new lore-accurate
## hardsuit, hsd_ / mhs_, takes no wearables: too bulky, the Developer.)
const MODELS := [["FEMALE CASUAL", "apose_web_rigged.glb"], ["FEMALE MEDIUMSUIT", "hardsuit_hd_rigged.glb"],
	["FEMALE UNIFORM", "female_uniform_rigged.glb"], ["MALE CASUAL", "male_casual_rigged.glb"],
	["MALE MEDIUMSUIT", "male_hardsuit_rigged.glb"], ["MALE UNIFORM", "male_uniform_rigged.glb"]]
## id -> [name, {rig file: the build with the item on}]
## (2026-11-03: the jacket cut on the hardsuit, the bulkier suit first, fitted to each suit separately; the casual-cut one kept)
const CLOTHES := {"jacket": ["MAVERICK JACKET", {"apose_web_rigged.glb": "jk2_apose_web.glb", "hardsuit_hd_rigged.glb": "jk2_hardsuit_hd.glb",
		"male_casual_rigged.glb": "mjk_male_casual.glb", "male_hardsuit_rigged.glb": "mjk_male_hardsuit.glb"}],
	"jacket_v1": ["MAVERICK JACKET (OLD, CASUAL CUT)", {"apose_web_rigged.glb": "jk_apose_web.glb", "hardsuit_hd_rigged.glb": "jk_hardsuit_hd.glb"}],
	"bomber": ["BOMBER JACKET", {"apose_web_rigged.glb": "bm_apose_web.glb", "hardsuit_hd_rigged.glb": "bm_hardsuit_hd.glb",
		"male_casual_rigged.glb": "mbm_male_casual.glb", "male_hardsuit_rigged.glb": "mbm_male_hardsuit.glb"}],
	"puffa": ["PUFFA JACKET", {"apose_web_rigged.glb": "pf_apose_web.glb", "hardsuit_hd_rigged.glb": "pf_hardsuit_hd.glb",
		"male_casual_rigged.glb": "mpf_male_casual.glb", "male_hardsuit_rigged.glb": "mpf_male_hardsuit.glb"}],
	"cute": ["PINK SHERPA JACKET", {"apose_web_rigged.glb": "ct_apose_web.glb", "hardsuit_hd_rigged.glb": "ct_hardsuit_hd.glb",
		"male_casual_rigged.glb": "mct_male_casual.glb", "male_hardsuit_rigged.glb": "mct_male_hardsuit.glb"}],
	"bolero": ["ROSE TWEED BOLERO (SHELVED)", {"apose_web_rigged.glb": "bl_apose_web.glb", "hardsuit_hd_rigged.glb": "bl_hardsuit_hd.glb"}],
	"mbolero": ["BLACK CROPPED JACKET (SHELVED)", {"apose_web_rigged.glb": "mb_apose_web.glb", "hardsuit_hd_rigged.glb": "mb_hardsuit_hd.glb"}]}
## A body's rig file -> the prefix of its outfit's pilot models (Set4Pilot.PREFIX: <prefix><style>.glb), whose hair HAIR borrows
const HAIR_PREFIX := {"apose_web_rigged.glb": "master_", "hardsuit_hd_rigged.glb": "msf_", "female_uniform_rigged.glb": "fu_",
	"male_casual_rigged.glb": "m_", "male_hardsuit_rigged.glb": "msm_", "male_uniform_rigged.glb": "mu_"}
const ANIMS := ["idle", "walk", "jog_fwd", "paused", "smoke/Smoke_Rest", "smoke/Smoke_Drag", "hand/Hold_R"]
const ANIM_NAMES := {"jog_fwd": "JOG", "smoke/Smoke_Rest": "SMOKE REST", "smoke/Smoke_Drag": "SMOKE DRAG", "hand/Hold_R": "HOLD"}
const PROPS := [["NONE", ""], ["CIGARETTE", "cigarette"], ["CIGAR", "cigar"], ["CROAKA CAN", "croaka_can"], ["COFFEE MUG", "coffee_mug"]]
const PROP_GRIP := {"cigarette": "pinch", "cigar": "pinch", "croaka_can": "can", "coffee_mug": "mug"}  # (Set4Hold's GRIP_OF)
const PROP_DIR := "res://assets/iso/props/hand/%s.glb"
const HOLDS := "res://data/prop_holds.json"
const PROP_START := Vector3(0, 7, 0)  # cm off the hand bone, out along it (her palm, near enough to start from)
const MAIN_BONES := ["pelvis", "spine_02", "neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r",
	"upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const POINT_EVERY := 1  # (every vertex: STRETCH needs the mesh's edges; the skinning is done here in script)
const STRETCH_RED := 0.35  # an edge this much longer or shorter than at rest: red
const CLIP_NEAR := 0.002  # m (her frame) the body within this under the item: yellow
const CLIP_REACH := 0.025  # m (her frame) a body vertex looks this far for its nearest item point
const CLIP_SIDE := 0.008  # m (her frame) off that point's normal line at most (past an opening's edge is not inside)
const CLIP_FACING := 0.5  # the item's normal and the skin's at least this aligned (an opening's edge, the hem's underside, a
# lapel's lining face across or against the skin: the body beside them is not through the item)
const CLIP_CANDS := 10  # item points each body vertex is checked against: its nearest at rest (fast enough to run live)
const CLIP_SKIP := ["head", "neck_01", "hand_", "thumb", "index", "middle", "ring", "pinky"]  # (bones whose skin is meant to show)
## (the lounge's too, 2026-11-03: sitting and talking, and the right arm's smoking and holding clips over the idle)
const SCAN_CLIPS := ["idle", "walk", "jog_fwd", "sitting_idle", "sitting_talking", "idle_talking", "smoke/Smoke_Rest",
	"smoke/Smoke_Drag", "hand/Hold_R", "hand/Sip_R_f"]
const SCAN_STEPS := 24
const SCAN_DIR := "res://data/clothing_clip/"
const LOOK_Y := 0.6

var pilot: Set4Pilot
var _model := 0
var _cloth := ""
var _hair := ""  # (a Set4Pilot style id, "" none)
var _hair_mi: MeshInstance3D
var _anim := 0
var _skel := false
var _points := 0  # 0 off, 1 by bone, 2 one bone's weight, 3 stretch
var _pose_on := false
var _pose_bone := -1  # skeleton bone the sliders turn
var _pose_rot := {}  # bone -> Vector3 degrees off its rest (about its own axes)
var _sliders: Array[HSlider] = []
var _slider_lbls: Array[Label] = []
var _pose_box: VBoxContainer
var _syncing := false
var _dirty := true  # (the pose changed: the points again)
var _bone := 0  # (index into _bones: the skeleton's bones that move the item)
var _mesh_on := true
var _body_on := true
var _yaw := 35.0
var _pitch := 8.0
var _dist := 1.7
var _look_y := LOOK_Y
var _turn := false
var _drag := false
var _leaving := false
var _shots := ""
var _note := ""

var cam: Camera3D
var _label: Label
var _buttons := {}
var _skel_im: ImmediateMesh
var _skel_mi: MeshInstance3D
var _bone_label: Label3D
var _labels := {}  # bone index -> Label3D
var _item: MeshInstance3D  # the item's mesh in the loaded build (null: none)
var _pts_mm: MultiMesh
var _pts_mi: MultiMeshInstance3D
# the item's skinning, read once per build: per point its position and its 4 (skeleton bone, weight) pairs
var _pv := PackedVector3Array()
var _pb := PackedInt32Array()
var _pw := PackedFloat32Array()
var _binds: Array[Transform3D] = []  # per skin bind: its bind pose
var _bind_bone := PackedInt32Array()  # per skin bind: the skeleton bone
var _bones: Array = []  # skeleton bone indices that carry any of the item's weight, sorted by name
var _bone_col := {}  # bone index -> colour
var _edges := PackedInt32Array()  # the item's mesh edges, point index pairs
var _rest_len := PackedFloat32Array()
var _stretch_n := 0  # (points red: STRETCH_RED or worse)
var _pn := PackedVector3Array()  # the item's rest normals
var _k := 1.0  # world metres per item mesh unit (her frame's metre)
# the body under the item: its vertices near the item at rest (bar CLIP_SKIP's), skinned the same way
var _cv := PackedVector3Array()
var _cn := PackedVector3Array()  # (their normals)
var _cb := PackedInt32Array()
var _cw := PackedFloat32Array()
var _cbinds: Array[Transform3D] = []
var _cbind_bone := PackedInt32Array()
var _cc := PackedInt32Array()  # per body vertex its CLIP_CANDS item points (-1 pad)
var _clip := PackedFloat32Array()  # per item point: the body's furthest out past it this frame (her metres; -1 none)
var _clip_n := 0
var _scan_note := ""
var _prop := 0  # (index into PROPS)
var _prop_hand := "r"
var _prop_pos := PROP_START  # cm, the hand bone's axes
var _prop_rot := Vector3.ZERO  # degrees
var _prop_att: BoneAttachment3D
var _prop_node: Node3D
var _prop_box: VBoxContainer
var _prop_sl: Array[HSlider] = []
var _prop_lbls: Array[Label] = []
var _prop_note := ""
var _scanning := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cs-shots="):
			_shots = a.substr(11)
		elif a == "--cs-scan":
			_shots = "scan"
	_build_room()
	cam = Camera3D.new()
	cam.fov = 35.0
	cam.near = 0.02
	add_child(cam)
	_skel_im = ImmediateMesh.new()
	_skel_mi = MeshInstance3D.new()
	_skel_mi.mesh = _skel_im
	_skel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skel_mi.material_override = _overlay_mat(10)
	add_child(_skel_mi)
	_pts_mm = MultiMesh.new()
	_pts_mm.transform_format = MultiMesh.TRANSFORM_3D
	_pts_mm.use_colors = true
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.006
	_pts_mm.mesh = dot
	_pts_mi = MultiMeshInstance3D.new()
	_pts_mi.multimesh = _pts_mm
	_pts_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pts_mi.material_override = _overlay_mat(12)
	(_pts_mi.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # (WEIGHT: the rest faint)
	add_child(_pts_mi)
	_bone_label = _label3d(Color(1, 1, 1))
	_build_ui()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cs="):
			_apply_flags(a.substr(5))
	_load()
	if _shots == "scan":
		_scan_and_quit.call_deferred()
	elif _shots != "":
		_take_shot.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cs-modtest="):
			_modtest(a.get_slice("=", 1))
		if a == "--cs-savetest":
			_savetest()


## Tests: --cs-savetest: puts the first prop in the hand, SAVE HOLD, reads it back, quits.
func _savetest() -> void:
	for k in 30:
		await get_tree().process_frame
	_prop = 1
	_load_prop()
	_save_hold()
	print("CS SAVETEST read back: %s" % ["yes" if _holds().has(_hold_key()) else "NO"])
	get_tree().quit()


## Tests: --cs-modtest=<new mod's name>: makes that mod, puts the first prop in the hand 1.5 cm off where it was, SAVE TO
## <NAME> MOD, quits.
func _modtest(mod_name: String) -> void:
	for k in 30:
		await get_tree().process_frame
	_prop = 1
	_load_prop()
	_prop_pos += Vector3(1.5, 0, 0)
	_place_prop()
	var r := Mods.create_mod(mod_name)
	print("CS MODTEST hold %s pos_cm %s" % [_hold_key(), _prop_pos])
	print("CS MODTEST " + _save_hold_mod(String(r.get("id", ""))))
	get_tree().quit()


func _build_room() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.8, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.64)
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 160, 0)
	fill.light_energy = 0.45
	add_child(fill)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.5, 0.5, 0.5)
	grey.roughness = 1.0
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mi.mesh = plane
	floor_mi.material_override = grey
	add_child(floor_mi)


func _overlay_mat(prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true  # (over the model)
	m.vertex_color_use_as_albedo = true
	m.render_priority = prio
	return m


func _label3d(c: Color) -> Label3D:
	var lb := Label3D.new()
	lb.font_size = 28
	lb.pixel_size = 0.0012
	lb.no_depth_test = true
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.modulate = c
	lb.outline_size = 8
	lb.render_priority = 14
	lb.visible = false
	add_child(lb)
	return lb


# --- The model and its item -------------------------------------------------------------------------

## The file for the model and clothing: the item's build for this body, or the bare rig.
func _file() -> String:
	var rig := String(MODELS[_model][1])
	_note = ""
	if _cloth != "":
		var builds: Dictionary = CLOTHES[_cloth][1]
		if builds.has(rig):
			return builds[rig]
		_note = "%s: no build for %s yet" % [CLOTHES[_cloth][0], MODELS[_model][0]]
	return rig


func _load() -> void:
	if pilot != null:
		pilot.queue_free()
	for lb: Label3D in _labels.values():
		lb.queue_free()
	_labels.clear()
	pilot = Set4Pilot.new()
	add_child(pilot)
	pilot.build(Set4Pilot.DIR + _file())
	pilot.ap.seek(0.0)
	_add_hair()
	_item = null
	for m in pilot.model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).begins_with("jacket"):
			_item = m
	_read_item()
	var sk := pilot._sk
	_bone_col.clear()
	for b in sk.get_bone_count():  # (golden-angle hues: neighbours apart)
		_bone_col[b] = Color.from_hsv(fmod(b * 0.618034, 1.0), 0.8, 1.0)
	for n in MAIN_BONES:
		var b := sk.find_bone(n)
		if b >= 0:
			var lb := _label3d(Color(1.0, 0.92, 0.75))
			lb.text = n
			_labels[b] = lb
	_bone = clampi(_bone, 0, maxi(_bones.size() - 1, 0))
	_pose_rot.clear()  # (a new body: bone indices are its own)
	_pose_bone = sk.find_bone("upperarm_l")
	_load_prop()
	_apply()


## The body's hairstyles: [id, name] (none for a body with no pilot models of its own).
func _hair_list() -> Array:
	var rig := String(MODELS[_model][1])
	if not HAIR_PREFIX.has(rig):
		return []
	var male := rig.begins_with("male")
	var ids: Array = Set4Pilot.HAIR_M + Set4Pilot.SPECIAL_M if male else Set4Pilot.HAIR_F
	var names: Array = Set4Pilot.HAIR_NAMES_M + ["Receding"] if male else Set4Pilot.HAIR_NAMES_F
	var out := []
	for i in ids.size():
		if ResourceLoader.exists(Set4Pilot.DIR + String(HAIR_PREFIX[rig]) + String(ids[i]) + ".glb"):
			out.append([ids[i], String(names[i]).to_upper()])
	return out


func _next_hair(step: int) -> void:
	var ids: Array = [""]
	for h: Array in _hair_list():
		ids.append(h[0])
	_hair = ids[posmod(ids.find(_hair) + step, ids.size())]


func _hair_name() -> String:
	for h: Array in _hair_list():
		if h[0] == _hair:
			return h[1]
	return "NONE"


## HAIR: the style's hair mesh out of the pilot model of that style (the same body and rig), skinned to this body's skeleton.
## That model's head comes too: its crown is shaved down 1-2 cm under the hair (and painted the hair's colour,
## "scalp_under_hair"), so on the bare body's fuller head the hair sank in. This body's head faces (every corner weighted
## mostly to the Head bone or below it) give way to that model's.
func _add_hair() -> void:
	_hair_mi = null
	var ok := false
	for h: Array in _hair_list():
		ok = ok or h[0] == _hair
	if not ok:
		_hair = ""
		return
	var src := (load(Set4Pilot.DIR + String(HAIR_PREFIX[String(MODELS[_model][1])]) + _hair + ".glb") as PackedScene).instantiate()
	var src_body: MeshInstance3D = null
	for m in src.find_children("*", "MeshInstance3D", true, false):
		var hm := m as MeshInstance3D
		if hm.skin == null:
			continue
		if String(hm.name).begins_with("hair"):
			_hair_mi = _skinned(hm.mesh, hm.skin, "hair_studio")
		elif src_body == null or hm.mesh.get_faces().size() > src_body.mesh.get_faces().size():
			src_body = hm
	var body: MeshInstance3D = null
	for m in pilot.model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.skin != null and mi != _item and not String(mi.name).begins_with("jacket") and not String(mi.name).begins_with("hair") \
				and (body == null or mi.mesh.get_faces().size() > body.mesh.get_faces().size()):
			body = mi
	if src_body != null and body != null:
		var head := _head_bones()
		body.mesh = _keep_faces(body, head, false)
		_skinned(_keep_faces(src_body, head, true), src_body.skin, "hair_head")
	src.free()


## A mesh skinned to this body's skeleton (the same rig as the file it came from).
func _skinned(mesh: Mesh, skin: Skin, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.skin = skin
	pilot._sk.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi


## The Head bone and every bone under it, by name.
func _head_bones() -> Dictionary:
	var sk := pilot._sk
	var out := {}
	var hb := sk.find_bone("Head")
	for b in sk.get_bone_count():
		var p := b
		while p >= 0 and p != hb:
			p = sk.get_bone_parent(p)
		if p == hb:
			out[sk.get_bone_name(b)] = true
	return out


## A copy of a skinned mesh with only its head faces (head true) or all but them, each surface keeping its material.
func _keep_faces(mi: MeshInstance3D, head: Dictionary, want_head: bool) -> ArrayMesh:
	var src := mi.mesh
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(vs.size(), 1)
		var is_head := PackedByteArray()
		is_head.resize(vs.size())
		for v in vs.size():
			var best := -1
			var bw := -1.0
			for k in per:
				if wts[v * per + k] > bw:
					bw = wts[v * per + k]
					best = bones[v * per + k]
			var nm := String(mi.skin.get_bind_name(best)) if best >= 0 else ""
			if nm == "" and best >= 0:
				nm = pilot._sk.get_bone_name(mi.skin.get_bind_bone(best))
			is_head[v] = 1 if head.has(nm) else 0
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var all_head := is_head[idx[t]] == 1 and is_head[idx[t + 1]] == 1 and is_head[idx[t + 2]] == 1
			if all_head == want_head:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, src.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(out.get_surface_count() - 1, mi.get_active_material(si))
	return out


## The item's skinning, from its mesh and skin: each kept point's rest position and its bones and weights.
func _read_item() -> void:
	_pv = PackedVector3Array()
	_pn = PackedVector3Array()
	_cv = PackedVector3Array()
	_cn = PackedVector3Array()
	_clip = PackedFloat32Array()
	_pb = PackedInt32Array()
	_pw = PackedFloat32Array()
	_binds.clear()
	_bind_bone = PackedInt32Array()
	_bones = []
	if _item == null:
		return
	var sk := pilot._sk
	var skin := _item.skin
	for i in skin.get_bind_count():
		_binds.append(skin.get_bind_pose(i))
		var bb := skin.get_bind_bone(i)
		_bind_bone.append(bb if bb >= 0 else sk.find_bone(skin.get_bind_name(i)))
	var used := {}
	_edges = PackedInt32Array()
	_rest_len = PackedFloat32Array()
	var seen := {}
	for s in _item.mesh.get_surface_count():
		var arr := _item.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var base := _pv.size()
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		for t in range(0, ix.size(), 3):
			for e in [[ix[t], ix[t + 1]], [ix[t + 1], ix[t + 2]], [ix[t + 2], ix[t]]]:
				var a0: int = base + mini(e[0], e[1])
				var a1: int = base + maxi(e[0], e[1])
				var key := a0 * 1000003 + a1
				if not seen.has(key):
					seen[key] = true
					_edges.append(a0)
					_edges.append(a1)
					_rest_len.append(maxf(vs[e[0]].distance_to(vs[e[1]]), 1e-6))
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var per := bs.size() / maxi(vs.size(), 1)  # (4, or 8)
		for v in range(0, vs.size(), POINT_EVERY):
			_pv.append(vs[v])
			_pn.append(ns[v] if v < ns.size() else Vector3.UP)
			for k in 4:
				var bi := bs[v * per + k] if k < per else 0
				var w := ws[v * per + k] if k < per else 0.0
				_pb.append(bi)
				_pw.append(w)
				if w > 0.01:
					used[_bind_bone[bi]] = true
	_bones = used.keys()
	_bones.sort_custom(func(a, b): return sk.get_bone_name(a) < sk.get_bone_name(b))
	_pts_mm.instance_count = _pv.size()
	_read_body()


## The body's vertices that lie near the item at rest (bar CLIP_SKIP's bones), with their skinning.
func _read_body() -> void:
	var sk := pilot._sk
	var body: MeshInstance3D = null
	for m in pilot.model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi != _item and mi.skin != null and (body == null or mi.mesh.get_faces().size() > body.mesh.get_faces().size()):
			body = mi
	_cb = PackedInt32Array()
	_cw = PackedFloat32Array()
	_cc = PackedInt32Array()
	_cbinds.clear()
	_cbind_bone = PackedInt32Array()
	if body == null:
		return
	var rest: Array[Transform3D] = []
	for i in _binds.size():
		rest.append(sk.get_bone_global_rest(_bind_bone[i]) * _binds[i] if _bind_bone[i] >= 0 else Transform3D())
	var item_rest := PackedVector3Array()
	item_rest.resize(_pv.size())
	for i in _pv.size():
		item_rest[i] = _skin_one(_pv[i], i, _pb, _pw, rest)
	# her frame: the item's rest edges against their mesh lengths (the skeleton's space, before its node's transform)
	var rs: Array[float] = []
	for e in range(0, mini(_edges.size(), 400), 2):
		rs.append(item_rest[_edges[e]].distance_to(item_rest[_edges[e + 1]]) / _rest_len[e / 2])
	rs.sort()
	_k = (rs[rs.size() / 2] if not rs.is_empty() else 1.0) * sk.global_transform.basis.get_scale().x
	var grid := _grid(item_rest, CLIP_REACH * 2.0 * _k / sk.global_transform.basis.get_scale().x)
	var skin := body.skin
	for i in skin.get_bind_count():
		_cbinds.append(skin.get_bind_pose(i))
		var bb := skin.get_bind_bone(i)
		_cbind_bone.append(bb if bb >= 0 else sk.find_bone(skin.get_bind_name(i)))
	var skip := {}
	for b in sk.get_bone_count():
		var n := sk.get_bone_name(b).to_lower()
		for s in CLIP_SKIP:
			if n == s or (s != "head" and s != "neck_01" and n.begins_with(s)):
				skip[b] = true
	var crest: Array[Transform3D] = []
	for i in _cbinds.size():
		crest.append(sk.get_bone_global_rest(_cbind_bone[i]) * _cbinds[i] if _cbind_bone[i] >= 0 else Transform3D())
	var reach: float = grid["cell"]
	for s in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var bn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var per := bs.size() / maxi(vs.size(), 1)
		var vb := PackedInt32Array()
		var vw := PackedFloat32Array()
		vb.resize(4)
		vw.resize(4)
		for v in vs.size():
			var on_skip := 0.0
			for k in 4:
				vb[k] = bs[v * per + k] if k < per else 0
				vw[k] = ws[v * per + k] if k < per else 0.0
				if vw[k] > 0.0 and skip.has(_cbind_bone[vb[k]]):
					on_skip += vw[k]
			if on_skip > 0.5:
				continue
			var near := _near_n(grid, item_rest, _skin_one(vs[v], 0, vb, vw, crest), reach)
			if near.is_empty():
				continue
			for k in CLIP_CANDS:
				_cc.append(near[k] if k < near.size() else -1)
			_cv.append(vs[v])
			_cn.append(bn[v] if v < bn.size() else Vector3.UP)
			_cb.append_array(vb)
			_cw.append_array(vw)
	_clip.resize(_pv.size())


## A point skinned by its 4 (bind, weight) pairs at slot i of bs / ws over the binds' matrices (no node transform).
func _skin_one(v: Vector3, i: int, bs: PackedInt32Array, ws: PackedFloat32Array, m: Array[Transform3D]) -> Vector3:
	var p := Vector3.ZERO
	for k in 4:
		var w := ws[i * 4 + k]
		if w > 0.0:
			p += (m[bs[i * 4 + k]] * v) * w
	return p


func _grid(pts: PackedVector3Array, cell: float) -> Dictionary:
	var g := {"cell": cell}
	for i in pts.size():
		var c := Vector3i((pts[i] / cell).floor())
		if not g.has(c):
			g[c] = []  # (an Array: a packed one read back out of the dictionary is a copy)
		(g[c] as Array).append(i)
	return g


## The CLIP_CANDS nearest of pts to p within reach (no more than the grid's cell), nearest first.
func _near_n(g: Dictionary, pts: PackedVector3Array, p: Vector3, reach: float) -> Array:
	var cell: float = g["cell"]
	var c := Vector3i((p / cell).floor())
	var found := []
	var r2 := reach * reach
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var key := c + Vector3i(x, y, z)
				if not g.has(key):
					continue
				for j: int in g[key]:
					var d := pts[j].distance_squared_to(p)
					if d < r2:
						found.append(Vector2(d, j))
	found.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var out := []
	for f: Vector2 in found.slice(0, CLIP_CANDS):
		out.append(int(f.y))
	return out


## CLIP: the body's vertices skinned this frame, each against its nearest item point: how far out past that point's
## surface it lies (along its normal, near its normal line). Fills _clip per item point (her metres, -1 nothing).
func _measure_clip(pos: PackedVector3Array, bm: Array[Transform3D]) -> void:
	var sk := pilot._sk
	var to_world := sk.global_transform
	var cm: Array[Transform3D] = []
	for i in _cbinds.size():
		cm.append(sk.get_bone_global_pose(_cbind_bone[i]) * _cbinds[i] if _cbind_bone[i] >= 0 else Transform3D())
	_clip.fill(-1.0)
	var r2 := CLIP_REACH * _k * CLIP_REACH * _k
	var nrm := {}  # (item point -> its normal this frame, as needed)
	for c in _cv.size():  # (each against its own candidates, the nearest of them now)
		var b := to_world * _skin_one(_cv[c], c, _cb, _cw, cm)
		var j := -1
		var bd := r2
		for q in range(c * CLIP_CANDS, c * CLIP_CANDS + CLIP_CANDS):
			var jj := _cc[q]
			if jj < 0:
				break
			var d := pos[jj].distance_squared_to(b)
			if d < bd:
				bd = d
				j = jj
		if j < 0:
			continue
		var n: Vector3
		if nrm.has(j):
			n = nrm[j]
		else:
			n = Vector3.ZERO
			for k in 4:
				var w := _pw[j * 4 + k]
				if w > 0.0:
					n += (bm[_pb[j * 4 + k]].basis * _pn[j]) * w
			n = (to_world.basis * n).normalized()
			nrm[j] = n
		var sn := Vector3.ZERO
		for k in 4:
			var w := _cw[c * 4 + k]
			if w > 0.0:
				sn += (cm[_cb[c * 4 + k]].basis * _cn[c]) * w
		if n.dot((to_world.basis * sn).normalized()) < CLIP_FACING:
			continue
		var d := b - pos[j]
		var out := d.dot(n)
		if (d - n * out).length() > CLIP_SIDE * _k:
			continue
		var r := out / _k
		if r > _clip[j]:
			_clip[j] = r


func _apply() -> void:
	var a := String(ANIMS[_anim])
	_dirty = true
	_pose_box.visible = _pose_on
	if _pose_on:  # (the clips stopped: the skeleton is the sliders')
		for p: AnimationPlayer in [pilot.ap, pilot.ap_up, pilot.ap_grip]:
			p.stop()
		_set_pose()
		_sync_sliders()
	else:
		var up := a.contains("/")  # (a hand clip: the right arm's, over the idle)
		var want := "idle" if a == "paused" or up else a
		if not pilot.ap.is_playing() or pilot.ap.assigned_animation != want:
			pilot.ap.play(want)
		pilot.ap.speed_scale = 0.0 if a == "paused" else 1.0
		if up:
			var c := pilot.pack_clip(a, true, true)
			if c != "" and pilot.ap_up.assigned_animation != c:
				pilot.ap_up.play(c, 0.2)
		elif pilot.ap_up.is_playing():
			pilot.ap_up.stop()
	for m in pilot.model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.visible = _mesh_on if mi == _item else _body_on
	_skel_mi.visible = _skel
	for lb: Label3D in _labels.values():
		lb.visible = _skel
	_pts_mi.visible = _points > 0 and _item != null
	_bone_label.visible = (_points == 2 and not _bones.is_empty()) or (_pose_on and _pose_bone >= 0)
	_prop_box.visible = _prop > 0
	_grip()
	_refresh_ui()


## The skeleton at rest, each posed bone turned by its own degrees about its own axes.
func _set_pose() -> void:
	var sk := pilot._sk
	sk.reset_bone_poses()
	for b: int in _pose_rot:
		var d: Vector3 = _pose_rot[b] * (PI / 180.0)
		sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion.from_euler(d))
	_dirty = true


func _sync_sliders() -> void:
	_syncing = true
	var d: Vector3 = _pose_rot.get(_pose_bone, Vector3.ZERO)
	for i in 3:
		_sliders[i].value = d[i]
		_slider_lbls[i].text = "%s  %+d deg" % ["XYZ"[i], int(d[i])]
	_syncing = false


func _pose_step(dir: int) -> void:
	var n := pilot._sk.get_bone_count()
	_pose_bone = posmod(_pose_bone + dir, n)


# --- The overlays ---------------------------------------------------------------------------------

func _bone_world(sk: Skeleton3D, b: int) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(b)


func _draw_skeleton() -> void:
	var sk := pilot._sk
	var sel := _pose_bone if _pose_on else (int(_bones[_bone]) if _points == 2 and not _bones.is_empty() else -1)
	_skel_im.clear_surfaces()
	_skel_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for b in sk.get_bone_count():
		var a := _bone_world(sk, b).origin
		var c: Color = Color.WHITE if b == sel else _bone_col[b]
		var p := sk.get_bone_parent(b)
		if p >= 0:
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(_bone_world(sk, p).origin)
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a)
		var r := 0.03 if b == sel else (0.015 if _labels.has(b) else 0.007)
		for ax: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a - ax * r)
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a + ax * r)
	_skel_im.surface_end()
	for b: int in _labels:
		(_labels[b] as Label3D).global_position = _bone_world(sk, b).origin + Vector3(0, 0.025, 0)


## The item's points where the game's skinning puts them this frame (the skin's binds over the skeleton's pose).
func _draw_points() -> void:
	var sk := pilot._sk
	var bm: Array[Transform3D] = []
	for i in _binds.size():
		bm.append(sk.get_bone_global_pose(_bind_bone[i]) * _binds[i] if _bind_bone[i] >= 0 else Transform3D())
	var to_world := sk.global_transform
	var sel := int(_bones[_bone]) if _points == 2 and not _bones.is_empty() else -1
	var buf := PackedFloat32Array()
	buf.resize(_pv.size() * 16)
	var pos := PackedVector3Array()
	pos.resize(_pv.size())
	for i in _pv.size():
		var p := Vector3.ZERO
		var top := 0.0
		var top_b := -1
		var on_sel := 0.0
		for k in 4:
			var w := _pw[i * 4 + k]
			if w <= 0.0:
				continue
			var bi := _pb[i * 4 + k]
			p += (bm[bi] * _pv[i]) * w
			if w > top:
				top = w
				top_b = _bind_bone[bi]
			if _bind_bone[bi] == sel:
				on_sel += w
		p = to_world * p
		pos[i] = p
		var c: Color
		if sel >= 0:
			c = Color(0.1, 0.1, 0.12).lerp(Color(1.0, 0.95, 0.2), on_sel) if on_sel > 0.0 else Color(0.08, 0.08, 0.1, 0.18)
		else:
			c = _bone_col.get(top_b, Color.WHITE)
		var o := i * 16
		buf[o] = 1.0; buf[o + 1] = 0.0; buf[o + 2] = 0.0; buf[o + 3] = p.x
		buf[o + 4] = 0.0; buf[o + 5] = 1.0; buf[o + 6] = 0.0; buf[o + 7] = p.y
		buf[o + 8] = 0.0; buf[o + 9] = 0.0; buf[o + 10] = 1.0; buf[o + 11] = p.z
		buf[o + 12] = c.r; buf[o + 13] = c.g; buf[o + 14] = c.b; buf[o + 15] = c.a
	if _points == 3:  # STRETCH: each point by its worst edge, against its length at rest (world units: the pilot's scale)
		var k := (to_world.basis.get_scale().x)
		var worst := PackedFloat32Array()
		worst.resize(_pv.size())
		for e in range(0, _edges.size(), 2):
			var a0 := _edges[e]
			var a1 := _edges[e + 1]
			var r := absf(pos[a0].distance_to(pos[a1]) / (_rest_len[e / 2] * k) - 1.0)
			if r > worst[a0]:
				worst[a0] = r
			if r > worst[a1]:
				worst[a1] = r
		_stretch_n = 0
		for i in _pv.size():
			var x := clampf(worst[i] / STRETCH_RED, 0.0, 1.0)
			if x >= 1.0:
				_stretch_n += 1
			var c := Color(0.2, 0.85, 0.3).lerp(Color(1.0, 0.9, 0.15), minf(x * 2.0, 1.0)) if x < 0.5 else Color(1.0, 0.9, 0.15).lerp(Color(1.0, 0.1, 0.1), (x - 0.5) * 2.0)
			var o := i * 16
			buf[o + 12] = c.r; buf[o + 13] = c.g; buf[o + 14] = c.b; buf[o + 15] = 1.0
	if _points == 4 and not _cv.is_empty():
		_measure_clip(pos, bm)
		_clip_n = 0
		for i in _pv.size():
			var r := _clip[i]
			var c := Color(0.15, 0.15, 0.17, 0.12)
			if r > 0.0:
				c = Color(1.0, 0.1, 0.1)
				_clip_n += 1
			elif r > -CLIP_NEAR:
				c = Color(1.0, 0.85, 0.15)
			elif r > -1.0:
				c = Color(0.2, 0.8, 0.3, 0.7)
			var o := i * 16
			buf[o + 12] = c.r; buf[o + 13] = c.g; buf[o + 14] = c.b; buf[o + 15] = c.a
	_pts_mm.buffer = buf
	_dirty = false
	if sel >= 0:
		_bone_label.text = sk.get_bone_name(sel)
		_bone_label.global_position = _bone_world(sk, sel).origin + Vector3(0, 0.04, 0)


# --- The panel ------------------------------------------------------------------------------------

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	ui.add_child(_label)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -306.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.anchor_bottom = 1.0
	panel.offset_bottom = -12.0
	ui.add_child(panel)
	var scroll := ScrollContainer.new()  # (PROP's and POSE's sliders run it past the screen's foot)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	scroll.add_child(col)
	var reload := func(): _load()
	for b: Array in [
			["model", func(): _model = (_model + 1) % MODELS.size(); reload.call()],
			["model_back", func(): _model = posmod(_model - 1, MODELS.size()); reload.call()],
			["cloth", func(): _next_cloth(); reload.call()],
			["hair", func(): _next_hair(1); reload.call()],
			["hair_back", func(): _next_hair(-1); reload.call()],
			["-", null],
			["anim", func(): _anim = (_anim + 1) % ANIMS.size()],
			["skel", func(): _skel = not _skel],
			["points", func(): _points = (_points + 1) % 5],
		["scan", func(): _scan()],
			["bone_next", func(): _bone = (_bone + 1) % maxi(_bones.size(), 1)],
			["bone_back", func(): _bone = posmod(_bone - 1, maxi(_bones.size(), 1))],
			["mesh", func(): _mesh_on = not _mesh_on],
			["body", func(): _body_on = not _body_on],
			["-", null],
			["prop", func(): _prop = (_prop + 1) % PROPS.size(); _prop_clip(); _load_prop()],
			["prop_hand", func(): _prop_hand = "l" if _prop_hand == "r" else "r"; _load_prop(false)],
			["-", null],
			["pose", func(): _pose_on = not _pose_on],
			["front", func(): _view("front")],
			["side", func(): _view("side")],
			["rear", func(): _view("rear")],
			["turn", func(): _turn = not _turn],
			["-", null],
			["menu", func(): _back()]]:
		if b[0] == "-":
			col.add_child(HSeparator.new())
			continue
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var f: Callable = b[1]
		btn.pressed.connect(func():
			f.call()
			if not _leaving:
				_apply())
		col.add_child(btn)
		_buttons[b[0]] = btn
		if b[0] == "pose":
			_pose_box = _build_pose_box()
			col.add_child(_pose_box)
		if b[0] == "prop_hand":
			_prop_box = _build_prop_box()
			col.add_child(_prop_box)


## POSE's controls: the bone, its three sliders, the resets.
func _build_pose_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.visible = false
	for b: Array in [["pose_next", func(): _pose_step(1)], ["pose_back", func(): _pose_step(-1)]]:
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var f: Callable = b[1]
		btn.pressed.connect(func(): f.call(); _apply())
		box.add_child(btn)
		_buttons[b[0]] = btn
	for i in 3:
		var lb := Label.new()
		box.add_child(lb)
		_slider_lbls.append(lb)
		var sl := HSlider.new()
		sl.min_value = -180.0
		sl.max_value = 180.0
		sl.step = 1.0
		sl.focus_mode = Control.FOCUS_NONE
		sl.custom_minimum_size = Vector2(260, 20)
		sl.value_changed.connect(func(v: float):
			if _syncing or _pose_bone < 0:
				return
			var d: Vector3 = _pose_rot.get(_pose_bone, Vector3.ZERO)
			d[i] = v
			_pose_rot[_pose_bone] = d
			_slider_lbls[i].text = "%s  %+d deg" % ["XYZ"[i], int(v)]
			_set_pose())
		box.add_child(sl)
		_sliders.append(sl)
	var row := HBoxContainer.new()
	for b: Array in [["RESET BONE", func(): _pose_rot.erase(_pose_bone)], ["RESET POSE", func(): _pose_rot.clear()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		var f: Callable = b[1]
		btn.pressed.connect(func(): f.call(); _apply())
		row.add_child(btn)
	box.add_child(row)
	return box


## PROP's controls: MOVE X / Y / Z, TURN X / Y / Z, RESET PROP, SAVE HOLD.
func _build_prop_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.visible = false
	for i in 6:
		var lb := Label.new()
		box.add_child(lb)
		_prop_lbls.append(lb)
		var sl := HSlider.new()
		sl.min_value = -20.0 if i < 3 else -180.0
		sl.max_value = 20.0 if i < 3 else 180.0
		sl.step = 0.1 if i < 3 else 1.0
		sl.focus_mode = Control.FOCUS_NONE
		sl.custom_minimum_size = Vector2(260, 18)
		sl.value_changed.connect(func(v: float):
			if _syncing:
				return
			if i < 3:
				_prop_pos[i] = v
			else:
				_prop_rot[i - 3] = v
			_place_prop())
		box.add_child(sl)
		_prop_sl.append(sl)
	var row := HBoxContainer.new()
	for b: Array in [["RESET PROP", func(): _prop_pos = PROP_START; _prop_rot = Vector3.ZERO; _place_prop()], ["SAVE HOLD", func(): _save_hold()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		var f: Callable = b[1]
		btn.pressed.connect(func(): f.call(); _apply())
		row.add_child(btn)
	box.add_child(row)
	box.add_child(ModSavePanel.new().setup("this prop hold", _save_hold_mod, 13))
	return box


## The prop on the hand bone: a saved hold for this prop and model if there is one, else where it was
## (saved false: always where it was, as PROP HAND moves it to the other hand).
func _load_prop(saved := true) -> void:
	if _prop_att != null:
		_prop_att.queue_free()
		_prop_att = null
		_prop_node = null
	var file := String(PROPS[_prop][1])
	if file == "" or pilot == null or not ResourceLoader.exists(PROP_DIR % file):
		return
	_prop_note = ""
	var h: Dictionary = _holds().get(_hold_key(), {}) if saved else {}
	if not h.is_empty():
		_prop_hand = "l" if String(h.get("hand", "")).ends_with("_l") else "r"  # (the file has the bone's name, "hand_r")
		var pp: Array = h.get("pos_cm", [])
		var rr: Array = h.get("rot_deg", [])
		if pp.size() == 3 and rr.size() == 3:
			_prop_pos = Vector3(pp[0], pp[1], pp[2])
			_prop_rot = Vector3(rr[0], rr[1], rr[2])
		_prop_note = "saved hold loaded"
	_prop_att = BoneAttachment3D.new()
	_prop_att.bone_name = "hand_" + _prop_hand
	pilot._sk.add_child(_prop_att)
	_prop_node = (load(PROP_DIR % file) as PackedScene).instantiate()
	_prop_att.add_child(_prop_node)
	_place_prop()


## The lounge's clip for the prop (Set4Hold: a smoke at SMOKE REST, a can or a mug at HOLD), so it's placed in the hand
## as the lounge holds it (placed on the idle's hanging hand, a can lay on its side once the forearm came up).
func _prop_clip() -> void:
	if _prop > 0 and not _pose_on:
		_anim = ANIMS.find("smoke/Smoke_Rest" if String(PROPS[_prop][1]).begins_with("cig") else "hand/Hold_R")


## Her fingers round the prop as the lounge closes them (the model's own baked grip, the right hand's: pilot_fingers.py's
## mitten and thumb), else the open hand, so a hand clip's own finger curl doesn't bend the mitten out of shape.
func _grip() -> void:
	var gr := ""
	if _prop > 0 and _prop_hand == "r":
		gr = pilot.own_grip(String(PROP_GRIP.get(PROPS[_prop][1], "can")))
	if gr == "" and (_prop > 0 or String(ANIMS[_anim]).contains("/")):
		gr = pilot.own_grip("open")
	if gr == "":
		pilot.ap_grip.stop()
	elif pilot.ap_grip.assigned_animation != gr or not pilot.ap_grip.is_playing():
		pilot.ap_grip.play(gr, 0.2)


## Life size against the skeleton's world scale (as Set4Hold): cm and degrees in the hand bone's own axes. The studio's
## pilot stands without the lobby's LOBBY_SCALE, so it's taken off here: the prop sits and measures as it will in the lobby.
func _place_prop() -> void:
	_syncing = true
	for i in 3:
		_prop_sl[i].value = _prop_pos[i]
		_prop_lbls[i].text = "MOVE %s  %+.1f cm" % ["XYZ"[i], _prop_pos[i]]
		_prop_sl[i + 3].value = _prop_rot[i]
		_prop_lbls[i + 3].text = "TURN %s  %+d deg" % ["XYZ"[i], int(_prop_rot[i])]
	_syncing = false
	if _prop_node == null:
		return
	var k := 1.0 / maxf(pilot._sk.global_basis.get_scale().x * Set4Pilot.LOBBY_SCALE, 0.0001)
	_prop_node.transform = Transform3D(Basis.from_euler(_prop_rot * (PI / 180.0)).scaled(Vector3.ONE * k), _prop_pos * 0.01 * k)


func _hold_key() -> String:
	return "%s @ %s" % [PROPS[_prop][1], MODELS[_model][1]]


func _holds() -> Dictionary:
	if not FileAccess.file_exists(HOLDS):
		return {}
	var d: Variant = Mods.read_json(HOLDS)
	var all: Dictionary = d if d is Dictionary else {}
	if _in_build():
		all.merge(_own_holds(), true)
	return all


## An exported build can't write res:// (FileAccess.open gives null, and a call on null crashes a release build: a
## player's SCAN CLIPS, 2026-12-15): there SAVE HOLD and SCAN CLIPS write here. Only this studio reads it back; the
## lounge takes a hold from a mod (SAVE TO <NAME> MOD).
const BUILD_DIR := "user://clothing_studio/"


## An exported build? (Tests: --cs-as-build saves as one does.)
func _in_build() -> bool:
	return OS.has_feature("template") or "--cs-as-build" in OS.get_cmdline_user_args()


## A build's own saved holds (BUILD_DIR), without the game's: a later version's new holds still show.
func _own_holds() -> Dictionary:
	var path := BUILD_DIR + HOLDS.get_file()
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## Writes text to path, its folder made first; "" or why not.
func _write_text(path: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	f.store_string(text)
	f.close()
	return ""


## SAVE HOLD: this prop on this model, its hand, place and turn, with the anim and the pose it was set in.
func _save_hold() -> void:
	if _prop == 0:
		return
	var path := HOLDS
	var all := _holds_with_this()
	if _in_build():
		path = BUILD_DIR + HOLDS.get_file()
		var own := _own_holds()
		own[_hold_key()] = all[_hold_key()]
		all = own
	var why := _write_text(path, JSON.stringify(all, "\t", true))
	_prop_note = ("SAVED %s -> %s" % [_hold_key(), ProjectSettings.globalize_path(path)]) if why == "" else "NOT SAVED: %s (%s)" % [why, path]
	LogBatch.out("CLOTHING STUDIO " + _prop_note)


## SAVE TO <NAME> MOD (ModSavePanel): the whole prop_holds.json with this hold in it, into that mod.
func _save_hold_mod(id: String) -> String:
	if _prop == 0:
		return "Pick a PROP first: its hold is what's saved."
	var msg := ModSavePanel.write(id, HOLDS, JSON.stringify(_holds_with_this(), "\t", true), "prop hold: " + _hold_key())
	_prop_note = msg
	return msg


## Every saved hold, with this prop's on this model as set now.
func _holds_with_this() -> Dictionary:
	var all := _holds()
	var pose := {}
	if _pose_on:
		for b: int in _pose_rot:
			var d: Vector3 = _pose_rot[b]
			pose[pilot._sk.get_bone_name(b)] = [d.x, d.y, d.z]
	all[_hold_key()] = {"prop": PROPS[_prop][1], "model": MODELS[_model][1], "hand": "hand_" + _prop_hand,
		"pos_cm": [snappedf(_prop_pos.x, 0.1), snappedf(_prop_pos.y, 0.1), snappedf(_prop_pos.z, 0.1)],
		"rot_deg": [_prop_rot.x, _prop_rot.y, _prop_rot.z], "anim": "pose" if _pose_on else ANIMS[_anim], "pose": pose,
		"saved": Time.get_datetime_string_from_system()}
	return all


func _next_cloth() -> void:
	var ids: Array = [""] + CLOTHES.keys()
	_cloth = ids[(ids.find(_cloth) + 1) % ids.size()]


func _refresh_ui() -> void:
	if _buttons.is_empty() or pilot == null:
		return
	var bn := pilot._sk.get_bone_name(int(_bones[_bone])) if not _bones.is_empty() else "-"
	var t := {"model": "MODEL: %s  >" % MODELS[_model][0], "model_back": "<  PREVIOUS MODEL",
		"cloth": "CLOTHING: " + (String(CLOTHES[_cloth][0]) if _cloth != "" else "NONE"),
		"hair": ("HAIR: %s  >" % _hair_name()) if not _hair_list().is_empty() else "HAIR: (none for this body)", "hair_back": "<  PREVIOUS HAIR",
		"anim": "ANIM: " + String(ANIM_NAMES.get(ANIMS[_anim], String(ANIMS[_anim]).to_upper())),
		"prop": "PROP: %s  >" % PROPS[_prop][0], "prop_hand": "PROP HAND: " + ("RIGHT" if _prop_hand == "r" else "LEFT"),
		"skel": "SKELETON: " + ("ON" if _skel else "OFF"),
		"points": "RIG POINTS: " + ["OFF", "BY BONE", "WEIGHT OF ONE BONE", "STRETCH", "CLIP"][_points] + ("" if _item != null else "  (no item)"),
		"pose": "POSE: " + ("ON (clips stopped)" if _pose_on else "OFF"),
		"pose_next": "POSE BONE: %s  >  (.)" % (pilot._sk.get_bone_name(_pose_bone) if _pose_bone >= 0 else "-"),
		"pose_back": "<  PREVIOUS POSE BONE  (,)",
		"bone_next": "BONE: %s  >  (])" % bn, "bone_back": "<  PREVIOUS BONE  ([)",
		"mesh": "ITEM MESH: " + ("SHOWN" if _mesh_on else "HIDDEN"),
		"body": "BODY: " + ("SHOWN" if _body_on else "HIDDEN"),
		"front": "VIEW: FRONT  (1)", "side": "VIEW: SIDE  (2)", "rear": "VIEW: REAR  (3)",
		"scan": "SCANNING..." if _scanning else "SCAN CLIPS (all the lounge's)",
		"turn": "TURNTABLE: " + ("ON" if _turn else "OFF") + "  (T)", "menu": "BACK TO MENU  (Esc)"}
	for k in t:
		(_buttons[k] as Button).text = t[k]
	var n_on := 0
	if _points == 2 and not _bones.is_empty():
		for i in _pv.size():
			for k in 4:
				if _pw[i * 4 + k] > 0.01 and _bind_bone[_pb[i * 4 + k]] == int(_bones[_bone]):
					n_on += 1
					break
	_label.text = "THE CLOTHING STUDIO   %s%s\n%s%sdrag: orbit   wheel: zoom   1-4 views   Esc: menu" % [MODELS[_model][0],
		(("  +  " + String(CLOTHES[_cloth][0])) if _cloth != "" and _note == "" else "") + (("  +  %s (%s)" % [PROPS[_prop][0], _prop_note]) if _prop > 0 and _prop_note != "" else (("  +  " + String(PROPS[_prop][0])) if _prop > 0 else "")), (_note + "\n") if _note != "" else "",
		("%d item points, %d bones move it%s\n" % [_pv.size() * POINT_EVERY, _bones.size(), ("; %s pulls %d of them" % [bn, n_on * POINT_EVERY]) if _points == 2 else (("; %d stretched or squashed %d%%+" % [_stretch_n, int(STRETCH_RED * 100)]) if _points == 3 else (("; %d with the body through them" % _clip_n) if _points == 4 else ""))]) if _item != null else ""] + (("\n" + _scan_note) if _scan_note != "" else "")


# --- Camera and input -------------------------------------------------------------------------------

func _place_cam() -> void:
	var dir := Basis(Vector3.UP, deg_to_rad(_yaw)) * Basis(Vector3.RIGHT, -deg_to_rad(_pitch)) * Vector3(0, 0, -1)
	var at := Vector3(0, _look_y, 0)
	cam.look_at_from_position(at + dir * _dist, at)


func _process(dt: float) -> void:
	if pilot == null:
		return
	if _turn:
		_yaw = fmod(_yaw + 20.0 * dt, 360.0)
	_place_cam()
	if _skel or _points == 2 or _pose_on:
		_skel_mi.visible = true
		_draw_skeleton()
	if _points > 0 and _item != null and (_dirty or not _pose_on):  # (posed: only when the pose changes)
		_draw_points()
		if _pose_on and _points >= 3:
			_refresh_ui()


func _unhandled_input(e: InputEvent) -> void:
	if _leaving or _shots != "":
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist * 0.9, 0.4)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist * 1.1, 8.0)
	elif e is InputEventMouseMotion and _drag:
		var mm := e as InputEventMouseMotion
		_yaw = fmod(_yaw - mm.relative.x * 0.3, 360.0)
		_pitch = clampf(_pitch + mm.relative.y * 0.2, -30.0, 80.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1: _view("front")
			KEY_2: _view("side")
			KEY_3: _view("rear")
			KEY_4: _view("quarter")
			KEY_T: _turn = not _turn
			KEY_BRACKETRIGHT: _bone = (_bone + 1) % maxi(_bones.size(), 1)
			KEY_BRACKETLEFT: _bone = posmod(_bone - 1, maxi(_bones.size(), 1))
			KEY_PERIOD: _pose_step(1)
			KEY_COMMA: _pose_step(-1)
			KEY_ESCAPE:
				_back()
				return
		_apply()


func _view(v: String) -> void:
	_yaw = {"front": 0.0, "side": 90.0, "rear": 180.0, "quarter": 35.0}[v]
	_pitch = 0.0 if v != "quarter" else 8.0
	_turn = false


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	DebugScenes.clear()
	DebugScenes.menu_page = false
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


# --- Shots ----------------------------------------------------------------------------------------

func _apply_flags(s: String) -> void:
	for f in s.split(","):
		var kv := f.split(":")
		match kv[0]:
			"model": _model = int(kv[1]) % MODELS.size()
			"cloth": _cloth = kv[1] if CLOTHES.has(kv[1]) else ""
			"hair": _hair = kv[1]
			"anim": _anim = maxi(ANIMS.find(kv[1]), 0)
			"skel": _skel = true
			"points": _points = maxi(_points, 1)
			"weight":
				_points = 2
				set_meta("weight_bone", kv[1])
			"stretch": _points = 3
			"clip": _points = 4
			"prop": _prop = maxi(PROPS.map(func(e): return e[1]).find(kv[1]), 0)
			"hand": _prop_hand = "l" if kv[1] == "l" else "r"
			"pose":
				_pose_on = true
				set_meta("pose_flag", kv)
			"nomesh": _mesh_on = false
			"nobody": _body_on = false
			"view": _view(kv[1])
			"zoom": _dist = float(kv[1])
			"look": _look_y = float(kv[1])


func _take_shot() -> void:
	if has_meta("pose_flag"):
		var kv: PackedStringArray = get_meta("pose_flag")
		_pose_bone = pilot._sk.find_bone(kv[1])
		_pose_rot[_pose_bone] = Vector3(float(kv[2]), float(kv[3]), float(kv[4]))
		_apply()
	if has_meta("weight_bone"):
		var b := pilot._sk.find_bone(String(get_meta("weight_bone")))
		_bone = maxi(_bones.find(b), 0)
		_apply()
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	get_viewport().get_texture().get_image().save_png(_shots.path_join("clothing_studio.png"))
	LogBatch.out("CLOTHING STUDIO shot: %s, %d item points, %d bones" % [_label.text.split("\n")[0], _pv.size(), _bones.size()])
	get_tree().quit()


# --- The clip scan --------------------------------------------------------------------------------

## SCAN CLIPS: the rest pose and SCAN_CLIPS at SCAN_STEPS times each; per item point its worst poke-through; the points
## the body came out through or near (their mesh position and how far, her metres) written for the build's --push=.
func _scan() -> void:
	if _scanning or _item == null or _cv.is_empty():
		LogBatch.out("CLOTHING STUDIO scan: nothing to scan (%s)" % ("no item" if _item == null else "no body under the item"))
		return
	_scanning = true
	var was := [_points, _pose_on]
	_points = 4
	_pose_on = false
	var sk := pilot._sk
	var worst := PackedFloat32Array()
	worst.resize(_pv.size())
	worst.fill(-1.0)
	var per := {}
	var poses: Array = [["rest", 0.0]]
	for c: String in SCAN_CLIPS:
		var a := pilot.ap.get_animation(c) if not c.contains("/") else null
		if c.contains("/"):
			var up := pilot.pack_clip(c, true, true)
			if up == "":
				continue
			a = pilot.ap_up.get_animation(up)
		if a == null:
			continue
		for t in SCAN_STEPS:
			poses.append([c, a.length * t / SCAN_STEPS])
	for ps: Array in poses:
		for p: AnimationPlayer in [pilot.ap, pilot.ap_up, pilot.ap_grip]:
			p.stop()
		sk.reset_bone_poses()
		if ps[0] != "rest":
			var up := String(ps[0]).contains("/")
			pilot.ap.play("idle" if up else ps[0])
			pilot.ap.seek(0.0 if up else ps[1], true)
			pilot.ap.pause()
			if up:
				pilot.ap_up.play(pilot.pack_clip(ps[0], true, true))
				pilot.ap_up.seek(ps[1], true)
				pilot.ap_up.pause()
		await get_tree().process_frame  # (the players' pose on the skeleton before it's read)
		_draw_points()
		var n := 0
		for i in _pv.size():
			if _clip[i] > worst[i]:
				worst[i] = _clip[i]
			if _clip[i] > 0.0:
				n += 1
		per[String(ps[0])] = maxi(int(per.get(String(ps[0]), 0)), n)
		_scan_note = "SCANNING %s %.2f s: %d through" % [ps[0], ps[1], n]
		_refresh_ui()
	var out := []
	var hit := 0
	var deepest := 0.0
	for i in _pv.size():
		if worst[i] > -CLIP_NEAR:
			out.append([snappedf(_pv[i].x, 0.0001), snappedf(_pv[i].y, 0.0001), snappedf(_pv[i].z, 0.0001), snappedf(worst[i], 0.0001)])
			if worst[i] > 0.0:
				hit += 1
				deepest = maxf(deepest, worst[i])
	var build := _file().get_basename()
	var path := (BUILD_DIR + "clothing_clip/" if _in_build() else SCAN_DIR) + build + ".json"
	var why := _write_text(path, JSON.stringify({"build": build, "space": "item mesh (glTF, Y up)", "near": CLIP_NEAR,
		"poses": poses.size(), "worst_per_clip": per, "points": out}))
	_scan_note = "SCAN %s: %d of %d points had the body through them in some pose, deepest %.1f mm (most in one pose: %s) -> %s" % [
		build, hit, _pv.size(), deepest * 1000.0, JSON.stringify(per), ProjectSettings.globalize_path(path) if why == "" else "NOT SAVED: %s (%s)" % [why, path]]
	LogBatch.out("CLOTHING STUDIO " + _scan_note)
	_points = was[0]
	_pose_on = was[1]
	_scanning = false
	_apply()


func _scan_and_quit() -> void:
	await _scan()
	get_tree().quit()
