extends Node3D
## THE POSE LAB (the Developer 2026-11-12: "something I can easily manipulate bones to show you where the correct position for
## something should be, easily ... easy to use"). The main menu's POSE LAB, or `-- --debug-scene=pose_lab`. Off the record.
##
## A TSF in the grey room in the pose the game gives it for the weapons in its hands (LEFT / RIGHT HAND: gun, sword, shield;
## BARE HANDS: none). Click a joint (a yellow ball) or a bone to pick it, drag to swing it after the mouse; X / Y / Z picks an
## axis (drawn through the joint), the mouse wheel turns it about that axis (Shift fine, Ctrl coarse); Esc drops the axis, then
## the joint. The first edit freezes the model (its own posing stops); RESET POSE gives it back. Ctrl+Z undoes.
## SAVE SNAPSHOT (was SAVE FOR CLAUDE; renamed 2026-12-04) writes docs/poses/<date_time>/: pose.json (every joint's turn and place, the default's beside it, the note)
## and front / side / back / view .png shots. "check my pose" = read the newest folder there.
## Camera: right-drag orbit, middle-drag pan, wheel zoom (when no axis is picked), 1 front, 2 side, 3 back, 4 three-quarter.
## Tests: --pl-test=<dir> turns the left shoulder and right knee, saves into <dir> and quits (windowed: it renders).

const MECHS := [["TYPE-77 GEKISHIN (F-4J)", "f4"], ["TYPE-89 KAGEROU (F-15J)", "f15"], ["TYPE-94 SHIRANUI", "t94"], ["F-16 (TEST)", "f16"], ["J-16 (TEST)", "j16"], ["TYPE-89 KAGEROU (OLD)", "k89"],
	["A-10 THUNDERBOLT", "a10k"]]
## THE PYLONS (the Developer 2026-11-14: "allow for me to deploy pintels, and a menu to select if pintles are empty, have a sword etc",
## "whether their deploy mode is forward or up/above (i.e. the old way), for the gun pintles"): the load (Livery PINTLE_LOADS) and
## stowed / deployed, the gun arms' layout forward (the F-4's sweeper) or overhead (the old way: Livery "sweep").
const PYLON_LOADS := [["", "YOUR MACHINE'S"], ["t87", "87-P GUN BOTH"], ["t87sword", "87-P GUN LEFT, SWORD RIGHT"], ["empty", "SWORD RIGHT, LEFT EMPTY"],
	["dualsword", "SWORD BOTH"], ["ac57", "57MM BOTH"], ["ac57sword", "57MM LEFT, SWORD RIGHT"], ["ac57one", "57MM LEFT, RIGHT EMPTY"], ["bare", "EMPTY (NOTHING)"]]
## SIDE and REAR (the Developer 2026-11-17, PINTLE AUTO: "i need to add some poses for this system to use in a behind the back config, so it
## can fire behind the player"): each its save says which (pylon_guns, pylon_slot). Now in the game (MechV3.JIAN_SLOTS, from the saves
## 2026-11-17), they open as the game has them (the Developer 2026-11-18: "update pose studio e.g. the back pylon configs I did"): the
## overhead layout, the arms then swung along PINTLE AUTO's row to that layout (MechModel.pyl_slot = its place on MechV3.JIAN_CHAIN),
## to be refined from there. SWING is the game's interim (half way overhead -> SIDE, lifted) until one is posed.
const PYLON_DEPLOY := ["STOWED", "DEPLOYED: FORWARD", "DEPLOYED: OVERHEAD (OLD WAY)", "DEPLOYED: SIDE (GAME)",
	"DEPLOYED: REAR (GAME)", "DEPLOYED: SWING (GAME)"]
const PYLON_SLOT_U := {3: "side", 4: "rear", 5: "swing"}  # (_deploy -> its layout on MechV3.JIAN_CHAIN)
const PYLON_SLOT := ["stowed", "fwd", "over", "side", "rear", "swing"]  # (swing: the arm's way out to the side / behind, MechV3.JIAN_CHAIN)
var _pylons := 0
var _deploy := 0
const HAND_KINDS := ["empty", "gun", "sword", "shield", "support gun", "jian shield"]  # (support gun: the Type 87 Support, the Developer 2026-11-12)
const AXIS_COL := [Color(0.95, 0.2, 0.2), Color(0.2, 0.85, 0.25), Color(0.25, 0.45, 1.0)]
const AXIS_NAME := ["X", "Y", "Z"]
const AX0 := Vector3(10, 0.05, 10)  # (the world's axes drawn from here, beside the machine)
const VIEWS := {"front": [180.0, -6.0], "side": [-90.0, -6.0], "back": [0.0, -6.0], "quarter": [-140.0, -14.0]}

var model: MechModel
var cam: Camera3D
var _yaw := -140.0
var _pitch := -12.0
var _dist := 42.0
var _target := Vector3(0, 9, 0)
var _mech := 0
var _hands := ["empty", "empty"]  # (the Developer 2026-11-12: empty hands by default)
var _menus := {}
## The game's poses to edit the grips in (the Developer 2026-11-12: "the shield has its own block stance now, add a dropdown box
## for me to select, so I can then edit the grip on that pose"): [shown, key, the hands it needs if they don't fit (left, right)].
const POSES := [
	["READY (AS IT STANDS)", "ready", []],
	["SHIELD BLOCK", "block", ["", "shield"]],
	["SWORD, TWO-HANDED GUARD", "sword2h", ["empty", "sword"]],
	["GUN, TWO-HANDED (EITHER GUN)", "gun2h", ["empty", "gun"]],
	["SWORD, THRUST WIND-UP (HELD)", "thrust_w", ["empty", "sword"]],
	["SWORD, THRUST (THE LUNGE)", "thrust", ["empty", "sword"]],
	# (the Developer 2026-11-19: "give the pose to pose lab and i can tweak if i want"): THE PLUNGE's three keys (SwordMoves PLUNGE_*)
	["SWORD, PLUNGE: RAISED (THE FALL)", "plunge_up", ["empty", "sword"]],
	["SWORD, PLUNGE: STABBED IN", "plunge_in", ["empty", "sword"]],
	["SWORD, PLUNGE: WRENCHED OUT", "plunge_out", ["empty", "sword"]],
	["SWORDS, DUAL WIELD (ONE IN EACH HAND)", "dual", ["sword", "sword"]],  # (the Developer 2026-11-15: "let me pose the dual wield swords")
	# (the Developer 2026-11-19: "add the sword draw pose to the studio so I can tweak that, for all types of draw e.g. left to left
	# pintle, left to right pintle"): the game's draw held at the grab (SwordMoves.DRAW_TAKE, the hand closing on the hilt as the
	# pylon presents it). A reach across (a hand to the other side's pylon) is the game's: that pylon's side's hand holding a gun.
	["SWORD DRAW: LEFT HAND, LEFT PYLON", "draw_ll", []],
	["SWORD DRAW: RIGHT HAND, RIGHT PYLON", "draw_rr", []],
	["SWORD DRAW: LEFT HAND ACROSS, RIGHT PYLON", "draw_lr", []],
	["SWORD DRAW: RIGHT HAND ACROSS, LEFT PYLON", "draw_rl", []],
]
## A draw pose's [hand, pylon] (0 its left, 1 its right), or [] not a draw.
func _draw_of() -> Array:
	var k := String(POSES[_pose][1])
	if not k.begins_with("draw_"):
		return []
	return [0 if k[5] == "l" else 1, 0 if k[6] == "l" else 1]
var _pose := 0
var _skel_on := true
var _ghost_on := true
var _local := false

var _joints: Array[Dictionary] = []
var _sel := -1
var _axis := -1
var _dragging := false
var _orbit := false
var _pan := false
var _frozen := false
var _orig := {}  # key -> the joint's local transform when the edit began (the game's own pose)
var _orig_w := {}  # key -> [pivot, end] in the world then (the ghost)
var _undo: Array = []
var _wheel_undo := false
var _turned := 0.0
var _move_off := Vector3.INF
var _fingers_on := false  # (the finger bones shown and pickable: the Developer 2026-11-12, off by default, there are a lot)
var _keep_weapons := true  # (a weapon stays where it is when its hand or arm is moved: the Developer 2026-11-12)
var _wheel_move := false  # (M: the wheel slides the picked part along the axis instead of turning it)
var _recollect := 0  # (frames until the weapons are looked for again: they're fitted as the model settles)

var _im: ImmediateMesh
var _balls: Array[MeshInstance3D] = []
var _ball_mat: StandardMaterial3D
var _weap_mat: StandardMaterial3D
var _sel_mat: StandardMaterial3D
var _sel_label: Label3D
var _ui: CanvasLayer
var _status: Label
var _gizmo: Control
var _note: LineEdit
var _buttons := {}
var _test_dir := ""
var _fit_hand := -1
var _swordscan := ""  # (tools: --pl-swordscan=<out dir>: every sword move on this machine, measured and shot)
var _dump := ""  # (tools: --pl-dump=<save folder>,<out.json>: that save's grips, as TsfHands' data wants them)
var _close_dir := ""  # (tests: close-ups of the newest save's hand round its weapon, here: --pl-closeups=<dir>[,hand])
var _close_hand := 0
var _busy := false


func _ready() -> void:
	add_child(FocusGrab.new())  # (the keyboard back from a window that popped up)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pl-test="):
			_test_dir = a.substr(10)
		if a == "--pl-fingers":  # (tests: the fingers on)
			_fingers_on = true
		if a.begins_with("--pl-zoom="):  # (tests: the camera this close, looking at the chest)
			_dist = float(a.substr(10))
			_target = Vector3(0, 14, 0)
		if a.begins_with("--pl-pose="):  # (tests: a pose by key, e.g. block)
			for k in POSES.size():
				if POSES[k][1] == a.substr(10):
					_pose = k
		if a.begins_with("--pl-closeups="):
			var cs := a.substr(14).split(",")
			_close_dir = cs[0]
			_close_hand = int(cs[1]) if cs.size() > 1 else 0
		if a.begins_with("--pl-swordscan="):
			_swordscan = a.substr(15)
		if a.begins_with("--pl-dump="):
			_dump = a.substr(10)
		if a.begins_with("--pl-fitgrip="):  # (the newest save, its hand's fingers but the trigger one closed on its gun: _fit_grip)
			_fit_hand = int(a.substr(13))
		if a.begins_with("--pl-pylons="):  # (tests: the pylons by load key and deploy, e.g. t87,2)
			var pq := a.substr(12).split(",")
			_pylons = maxi(PYLON_LOADS.map(func(q): return q[0]).find(pq[0]), 0)
			_deploy = clampi(int(pq[1]), 0, PYLON_DEPLOY.size() - 1) if pq.size() > 1 else 0
		if a.begins_with("--pl-mech="):  # (tests, the modding kit's export: the machine by style, e.g. f15)
			_mech = maxi(MECHS.map(func(q): return q[1]).find(a.substr(10)), 0)
		if a.begins_with("--pl-hands="):  # (tests: the left and right hands, e.g. shield,sword)
			_hands = Array(a.substr(11).split(","))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_room()
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.01  # (close-ups of the fingers without clipping)
	add_child(cam)
	cam.current = true
	_im = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.no_depth_test = true
	lm.vertex_color_use_as_albedo = true
	lm.render_priority = 10
	mi.material_override = lm
	add_child(mi)
	_ball_mat = _flat(Color(1.0, 0.85, 0.1))
	_weap_mat = _flat(Color(0.1, 0.9, 1.0))
	_sel_mat = _flat(Color(1.0, 0.15, 0.15))
	_sel_label = Label3D.new()
	_sel_label.font_size = 56
	_sel_label.pixel_size = 0.0004
	_sel_label.fixed_size = true  # (the same size on screen when zoomed in)
	_sel_label.no_depth_test = true
	_sel_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sel_label.outline_size = 14
	_sel_label.render_priority = 12
	add_child(_sel_label)
	_build_ui()
	_spawn()
	if "--pl-swordfit" in OS.get_cmdline_user_args():
		_run_swordfit()
	elif _swordscan != "":
		_run_swordscan()
	elif _dump != "":
		_run_dump()
	elif _close_dir != "":
		_run_closeups()
	elif _fit_hand >= 0:
		_run_fit()
	elif _test_dir != "":
		_run_test()
	else:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pl-modtest=") or a == "--pl-modprobe":
				_run_modtest(a.get_slice("=", 1) if a.contains("=") else "")
			if a.begins_with("--pl-export="):
				_run_export(a.get_slice("=", 1))


## The modding kit (tools/make_modkit.py): --pl-export=<out.glb> writes this machine as the game builds it, BEFORE any posing (its
## rest pose: the limbs hanging straight from their joints), as a glTF: every part's node at its joint (hips, torso, head, arm_l ...),
## the part's meshes under it, the weapons in its hands. The node tree is the machine's skeleton for a modder; the pose is the one
## a replaced <style>_torso.glb must be modelled in. Quits.
func _run_export(out: String) -> void:
	model.set_process(false)  # (never posed: the build's own transforms)
	for k in 3:
		await get_tree().process_frame
	_clear_markers()
	model.name = "tsf_" + model.style
	var nm := PoseOffsets.nodes(model)  # (each joint named as the Pose Lab and the pose fixes call it; the game finds none by name: export-only run)
	var names := {"hips": "JOINT_hips", "torso": "JOINT_torso_waist", "head": "JOINT_head"}
	for k in nm:
		var n = nm[k]
		if n is Node3D and is_instance_valid(n) and String((n as Node3D).name).begins_with("@") or (n is Node3D and String((n as Node3D).name).begins_with("_")):
			(n as Node3D).name = String(names.get(k, "JOINT_" + k))
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_scene(model, st)
	if err == OK:
		err = doc.write_to_filesystem(st, out)
	print("PL EXPORT %s %s (%s, hands %s)" % [out, "OK" if err == OK else "FAILED %d" % err, model.style, PoseOffsets.loadout(model)])
	get_tree().quit()


## (the export: the lab's own balls and lines aren't the machine's)
func _clear_markers() -> void:
	for b in _balls:
		b.visible = false


## Tests: --pl-modtest=<new mod's name> makes that mod (Mods.create_mod), turns the shield 180 degrees about its Z, saves the
## fix into the mod (SAVE TO <NAME> MOD) and quits. --pl-modprobe prints the shield's place as posed now and the fixes in use
## (run it with --mods=<id> and without).
func _run_modtest(mod_name: String) -> void:
	for k in 40:
		await get_tree().process_frame
	var sh: Node3D = model.style_state.get("v3_shield")
	if mod_name == "":
		print("PL MODPROBE loadout %s fixes %s shield basis x %s y %s" % [PoseOffsets.loadout(model), PoseOffsets.current(model).keys(), sh.transform.basis.x.snappedf(0.001) if sh != null else "none",
			sh.transform.basis.y.snappedf(0.001) if sh != null else "none"])
		for k in 7:  # (again 7 frames on: a fix laid on twice would show)
			await get_tree().process_frame
		print("PL MODPROBE again shield basis x %s" % (sh.transform.basis.x.snappedf(0.001) if sh != null else "none"))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pl-shot=") and DisplayServer.get_name() != "headless":  # (windowed: the screen as it is, the panel too)
				for sc in _ui.find_children("*", "ScrollContainer", true, false):
					(sc as ScrollContainer).scroll_vertical = 100000  # (its foot: SAVE AS A MOD)
				for k in 3:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(a.get_slice("=", 1))
		get_tree().quit()
		return
	var r := Mods.create_mod(mod_name)
	print("PL MODTEST made %s" % r)
	for i in _joints.size():
		if _joints[i]["key"] == "shield":
			_sel = i
	_axis = 2
	_turn(180.0)
	print("PL MODTEST " + _save_mod(String(r.get("id", ""))))
	get_tree().quit()


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = true
	m.render_priority = 11
	return m


func _build_room() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.8, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.64)
	env.environment.ambient_light_energy = 0.9
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.62, 0.62, 0.62)
	env.environment.fog_density = 0.0012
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
	var fl := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	fl.mesh = plane
	fl.material_override = grey
	add_child(fl)
	# the world's axes on the floor, labelled
	var names := ["+X  (its RIGHT)", "+Y  (UP)", "+Z  (its BACK)"]
	for i in 3:
		var lb := Label3D.new()
		lb.text = names[i]
		lb.font_size = 64
		lb.pixel_size = 0.0004
		lb.fixed_size = true  # (the same size on screen when zoomed in)
		lb.modulate = AXIS_COL[i]
		lb.outline_size = 12
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.position = AX0 + [Vector3(13, 0.6, 0), Vector3(0, 13, 0), Vector3(0, 0.6, 13)][i]
		add_child(lb)
	var fwd := Label3D.new()
	fwd.text = "FRONT  (it faces -Z)"
	fwd.font_size = 64
	fwd.pixel_size = 0.0004
	fwd.fixed_size = true
	fwd.outline_size = 12
	fwd.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fwd.position = Vector3(0, 0.6, -13)
	add_child(fwd)


# --- The model ----------------------------------------------------------------------------------

func _spawn() -> void:
	if model:
		remove_child(model)
		model.queue_free()
	var liv := Pilots.livery() if Pilots.has_pilot() else Livery.normalize(Livery.DEFAULT)
	liv = liv.duplicate(true)
	liv["rifle"] = "t87s" if _hands.has("support gun") else "type87v3"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pl-rifle="):  # (tests: another rifle; "player" the pilot's own)
			liv["rifle"] = WeaponMeshes.player_type() if a.substr(11) == "player" else a.substr(11)  # (one rifle type a machine: the Support in any gun hand if either has it)
	# (an empty hand: built with a gun, then that gun holstered and its hip holster hidden: the arm hangs free, as the game has it)
	var lh: String = "gun" if _hands[0] in ["empty", "support gun"] else ("shield" if _hands[0] == "jian shield" else _hands[0])
	var rh: String = "gun" if _hands[1] in ["empty", "support gun"] else ("shield" if _hands[1] == "jian shield" else _hands[1])
	liv["shield_kind"] = "jian" if _hands.has("jian shield") else "t92"  # (the Jian 8 / 9 shield, the Developer 2026-11-13)
	liv = Livery.apply_loadout(liv, {"hands": {"left": lh, "right": rh, "grip": "one"}})
	if String(PYLON_LOADS[_pylons][0]) != "":
		liv["pintle"] = String(PYLON_LOADS[_pylons][0])
	var dr := _draw_of()
	if not dr.is_empty() and String((Livery.PYLON_SIDES.get(String(liv.get("pintle", "")), ["none", "none"]) as Array)[dr[1]]) != "sword":
		liv["pintle"] = "sword_none" if dr[1] == 0 else "empty"  # (the draw's pylon given the sword: the other bare)
	if _deploy > 0:
		liv["sweep"] = "forward" if _deploy == 1 else "overhead"  # (SIDE / REAR start from the overhead layout)
	liv["sweep_free"] = true  # (the picked layout, never forced overhead by a two-handed gun: MechV3.jian_mode)
	if not MechModel.in_build(MECHS[_mech][1]):
		_mech = 0
	model = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, MECHS[_mech][1])
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.throttle = 0.0
	model.thrust_dir = Vector3.ZERO
	model.grounded = true
	add_child(model)
	_empty_hands()
	model._hands_state()  # (which hand shows what, now the loadout's on: a gun in one hand and the shield in the other had left a gun showing in the shield's hand too, the Developer 2026-11-13)
	model.pintles_out = _deploy > 0  # (the pylons: out as the game deploys them, T)
	if PYLON_SLOT_U.has(_deploy):  # (SIDE / REAR / SWING: swung to the game's layout once out, as PINTLE AUTO swings them)
		var u := float(MechV3.JIAN_CHAIN.find(PYLON_SLOT_U[_deploy]))
		model.pyl_slot = PackedFloat32Array([u, u])
	_apply_pose()
	_collect()
	_recollect = 12 if _pose == 0 else 45  # (a pose eases in: the ghost and the balls once it's there)
	if _deploy > 0:
		_recollect = maxi(_recollect, 330 if PYLON_SLOT_U.has(_deploy) else 150)  # (the pylon guns' travel out, MechModel.PINTLE_TRAVEL and the gun arms' swing; then along PINTLE AUTO's row to its layout)
	_frozen = false
	_orig.clear()
	_pad_set.clear()
	_orig_w.clear()
	_undo.clear()
	_sel = -1
	_axis = -1
	_refresh_ui()


## The picked pose, as the game puts the machine in it.
func _apply_pose() -> void:
	if _hands.has("support gun") and POSES[_pose][1] != "gun2h":  # (the Support is two-handed in the game; one-handed here to pose its grip)
		model.gun_two_hand = false
		model.rifle_two_hand = false
		model._hands_state()
	var dr := _draw_of()
	if not dr.is_empty():
		model.sword_from = dr[1]
		model.sword_draw_hand = dr[0] if dr[0] != dr[1] else -1
		model.sword_one_hand = dr[0] != dr[1]  # (across: the other hand has its gun)
		MechV3.hold_sword(model, true, true)
		model.sword_from = dr[1]
		model.sword_act = "draw"
		model.sword_u = SwordMoves.DRAW_TAKE
		model.sword_seq += 1
		return
	match String(POSES[_pose][1]):
		"block":
			model.shield_block = true
		"sword2h":  # (the sword in hand is the one-handed grip; both hands on it: sword_one_hand off)
			MechV3.hold_sword(model, true, true)
			model.sword_one_hand = false
		"gun2h":
			model.rifle_two_hand = true
		"thrust_w", "thrust":  # (the Developer 2026-11-13: "put the thrust as a pose on the studio": the game's thrust, held at its
			# wind-up (LMB held, the mouse dragged down) or at the end of the lunge (SwordMoves FH_CUTS / THRUST_*_FH on the F-4))
			MechV3.hold_sword(model, true, true)
			model.sword_one_hand = false
			model.sword_cut_r = 180.0
			model.sword_act = "ready" if POSES[_pose][1] == "thrust_w" else "slash"
			model.sword_u = 1.0 if POSES[_pose][1] == "thrust_w" else SwordMoves.SLASH_SETTLE
			model.sword_seq += 1
		"plunge_up", "plunge_in", "plunge_out":  # (the game's plunge held at that key: SwordMoves.plunge)
			MechV3.hold_sword(model, true, true)
			model.sword_one_hand = false
			model.sword_act = "plunge"
			var st := SwordCqb.PLUNGE_STUCK
			model.sword_u = {"plunge_up": SwordCqb.PLUNGE_HOLD, "plunge_in": SwordCqb.PLUNGE_IN, "plunge_out": st + (1.0 - st) * 0.4}[String(POSES[_pose][1])]
			model.sword_seq += 1


## A pose that needs a weapon the hands don't have: those hands given it (a shield block with no shield: the right takes one).
func _pose_hands() -> void:
	var dr := _draw_of()
	if not dr.is_empty():
		_hands = ["empty", "empty"]
		if dr[0] != dr[1]:
			_hands[dr[1]] = "gun"
		return
	var need: Array = POSES[_pose][2]
	if need.is_empty():
		return
	var kind := "shield" if POSES[_pose][1] == "block" else String(need[1])
	if kind == "shield" and (_hands.has("shield") or _hands.has("jian shield")):
		return
	if kind == "sword" and _hands[1] == "sword" and _hands[0] == "empty":
		return
	if kind == "gun" and _hands[1] in ["gun", "support gun"] and _hands[0] == "empty":
		return
	for i in 2:
		if String(need[i]) != "":
			_hands[i] = String(need[i])


func _empty_hands() -> void:
	if _hands[0] == "empty" and _hands[1] == "empty":
		model.set_unarmed(true)
		return
	for i in 2:
		if _hands[i] == "empty":
			model.holster_hand(i, true, false)
			if i < model._holster_mi.size():
				(model._holster_mi[i] as Node3D).visible = false


func _collect() -> void:
	_joints.clear()
	for b in _balls:
		b.queue_free()
	_balls.clear()
	var m := model
	_add("hips", "HIPS", m.hips, m.torso, Vector3.ZERO)
	_add("torso", "WAIST", m.torso, m.head, Vector3.ZERO)
	_add("head", "HEAD", m.head, null, Vector3(0, 2.0, 0))
	for i in 2:
		var k := "l" if i == 0 else "r"
		var s := " (ITS LEFT)" if i == 0 else " (ITS RIGHT)"
		if i < m.arms.size():
			_add("arm" + k, "SHOULDER" + s, m.arms[i], m.forearms[i], Vector3.ZERO)
			_add("fore" + k, "ELBOW" + s, m.forearms[i], m.rifles[i] if i < m.rifles.size() else null, Vector3(0, -3.0, 0))
		# (the WRIST only while that hand holds something on it; a hand off it (the shield's, an empty one, the supporting hand) is the
		# FREE HAND part below: the hand you see. Both showing, the hidden wrist moved nothing visible, the Developer 2026-11-13)
		if i < m.rifles.size() and ((m.rifles[i] as Node3D).is_visible_in_tree() or i >= m.hands.size() or not (m.hands[i] as Node3D).is_visible_in_tree()):
			_add("hand" + k, "WRIST" + s, m.rifles[i], null, Vector3(0, -1.6, 0))
		if i < m.legs.size():
			_add("thigh" + k, "HIP" + s, m.legs[i], m.shins[i], Vector3.ZERO)
			_add("shin" + k, "KNEE" + s, m.shins[i], m.feet[i], Vector3.ZERO)
			_add("foot" + k, "ANKLE" + s, m.feet[i], null, Vector3(0, 0, -2.2))
		if i < m.units.size():
			_add("unit" + k, "JUMP UNIT" + s, m.units[i], null, Vector3(0, 0, 2.5))
	# the weapons, as parts of their own (picked by a ball at their middle; turned and moved about their grip)
	for i in mini(2, m.rifles.size()):
		var g: Node3D = MechV3._rifle_mesh(m.rifles[i])  # (the gun in that hand, as the game finds it)
		if g != null and g.is_visible_in_tree():
			_add("gun" + ("l" if i == 0 else "r"), "GUN" + (" (ITS LEFT)" if i == 0 else " (ITS RIGHT)"), g, null, Vector3.ZERO, true)
	var sw := m.sword_node()
	if sw != null and sw.is_visible_in_tree():
		_add("sword", "SWORD" + (" (ITS LEFT)" if m.sword_hand == 0 else " (ITS RIGHT)"), sw, null, Vector3.ZERO, true)
	var sw2 := m.sword2_node()
	if sw2 != null and sw2.is_visible_in_tree():
		_add("sword2", "SWORD (ITS LEFT)", sw2, null, Vector3.ZERO, true)
	var sh: Node3D = m.style_state.get("v3_shield")
	if sh != null and sh.is_visible_in_tree():
		_add("shield", "SHIELD", sh, null, Vector3.ZERO, true)
	# the pylon guns (the Developer 2026-11-14: "add ability to move the pylon guns (via their clamps?)"): each gun with the clamps that
	# hold it (its yoke: MechV3.build_pylon_t87), moved and turned; on the F-4 its gun arm's two links as joints too (MechV3 build_jian)
	var pgs: Array = m.style_state.get("v3_t87", [])
	var pms: Array = m.style_state.get("v3_pint", [])
	for i in mini(2, pgs.size()):
		var k := "l" if i == 0 else "r"
		var s := " (ITS LEFT)" if i == 0 else " (ITS RIGHT)"
		var pg = pgs[i]
		if pg is Node3D and (pg as Node3D).is_visible_in_tree():
			if i < pms.size() and (pms[i] as Dictionary).has("l1"):
				var pm: Dictionary = pms[i]
				_add("pylarm1" + k, "PYLON GUN ARM ROOT" + s, pm["l1"], pm["l2"], Vector3.ZERO)
				_add("pylarm2" + k, "PYLON GUN ARM ELBOW" + s, pm["l2"], pm["slide"], Vector3.ZERO)
				# the plate the white clamps sit on, swivelling on the arm's end knuckle (the Developer 2026-11-15: "add the bone in pose
				# lab so I can move it / reangle"; MechV3.pose_t87 lays the gun with it)
				_add("pylplate" + k, "PYLON GUN PLATE (SWIVEL)" + s, pm["slide"], pg, Vector3.ZERO)
			_add("pylgun" + k, "PYLON GUN + CLAMPS" + s, pg, null, Vector3.ZERO, true)
	# the F-4's sword pylons (the Developer 2026-11-19: "does the sword pylon thing have bones I can edit rotate etc"): the hinge
	# (its 90 degree step), the plate with the clamps on it, and the Type-79 on them (moved and turned)
	for i in mini(2, pms.size()):
		var spm: Dictionary = pms[i]
		if String(spm.get("jian", "")) != "sword" or not (spm["link"] as Node3D).is_visible_in_tree():
			continue
		var k := "l" if i == 0 else "r"
		var s := " (ITS LEFT)" if i == 0 else " (ITS RIGHT)"
		var psw: Node3D = spm.get("sword")
		_add("swhinge" + k, "SWORD PYLON HINGE" + s, spm["link"], spm["slide"], Vector3.ZERO)
		_add("swplate" + k, "SWORD PYLON PLATE (CLAMPS)" + s, spm["slide"], null, Vector3(0, 0.6, 0.5))
		if psw != null and psw.is_visible_in_tree():
			_add("swpyl" + k, "SWORD ON ITS PYLON" + s, psw, null, Vector3.ZERO, true)
	# the pauldrons, posed by hand (the Developer 2026-11-13: "i need to be able to move the pauldron"): turned about their pivot on the
	# shoulder and moved; once touched, the game's own follow (MechV3.pose_extra) leaves them be. Their balls sit up on the pauldron's top.
	var pads: Array = m.style_state.get("v3_pads", [])
	for i in mini(2, pads.size()):
		var sd := -1.0 if i == 0 else 1.0
		_add("pad" + ("l" if i == 0 else "r"), "PAULDRON" + (" (ITS LEFT)" if i == 0 else " (ITS RIGHT)"), pads[i], null, Vector3(sd * 1.2, 1.3, 0.0))
	# a hand off its gun (the two-handed gun's supporting hand): its own node, moved and turned (the Developer 2026-11-12: "i just
	# need to do the supporting hand")
	for i in mini(2, m.hands.size()):
		var hn: Node3D = m.hands[i]
		if hn != null and hn.is_visible_in_tree() and i < m.rifles.size() and not (m.rifles[i] as Node3D).is_visible_in_tree():
			_add("palm" + ("l" if i == 0 else "r"), "FREE HAND" + (" (ITS LEFT)" if i == 0 else " (ITS RIGHT)"), hn, null, Vector3(0, -1.2, 0))
	# the fingers (TsfHands: a skeleton per hand; each bone a part, its own turn kept in the bone's pose)
	for h: Dictionary in m.style_state.get("finger_hands", []):
		var sk: Skeleton3D = h.get("sk")
		if sk == null:
			continue
		var side := " (ITS LEFT)" if String(h.get("k", "")) == "l" else " (ITS RIGHT)"
		for bi in range(1, sk.get_bone_count()):
			var child := -1
			for c in sk.get_bone_count():
				if sk.get_bone_parent(c) == bi:
					child = c
					break
			_joints.append({"key": "finger_%s_%s" % [h.get("k", ""), sk.get_bone_name(bi)], "name": "FINGER " + sk.get_bone_name(bi).to_upper() + side,
				"sk": sk, "bone": bi, "child_bone": child, "finger": true, "node": null, "child": null, "stub": Vector3.ZERO})
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	sm.radial_segments = 12
	sm.rings = 6
	for j in _joints:
		var b := MeshInstance3D.new()
		b.mesh = sm
		b.material_override = _weap_mat if j.get("weapon", false) else _ball_mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_balls.append(b)


func _add(key: String, nm: String, node: Node3D, child: Node3D, stub: Vector3, weapon := false) -> void:
	if node == null:
		return
	_joints.append({"key": key, "name": nm, "node": node, "child": child, "stub": stub, "weapon": weapon})


## A part's place and turn in the world: a node's, or a finger bone's (its skeleton's times the bone's pose).
func _gxf(j: Dictionary) -> Transform3D:
	if j.has("sk"):
		var sk: Skeleton3D = j["sk"]
		return sk.global_transform * sk.get_bone_global_pose(int(j["bone"]))
	return (j["node"] as Node3D).global_transform


func _gpos(j: Dictionary) -> Vector3:
	return _gxf(j).origin


## Its own (local) place and turn: what's saved, undone and reset.
func _lxf(j: Dictionary) -> Transform3D:
	if j.has("sk"):
		return (j["sk"] as Skeleton3D).get_bone_pose(int(j["bone"]))
	return (j["node"] as Node3D).transform


func _set_lxf(j: Dictionary, t: Transform3D) -> void:
	if j.has("sk"):
		var sk: Skeleton3D = j["sk"]
		sk.set_bone_pose_position(int(j["bone"]), t.origin)
		sk.set_bone_pose_rotation(int(j["bone"]), t.basis.orthonormalized().get_rotation_quaternion())
		return
	(j["node"] as Node3D).transform = t


## The frame a part's own pose is in, in the world: a node's parent's, a bone's parent bone's.
func _parent_gxf(j: Dictionary) -> Transform3D:
	if j.has("sk"):
		var sk: Skeleton3D = j["sk"]
		var par := sk.get_bone_parent(int(j["bone"]))
		return sk.global_transform * (sk.get_bone_global_pose(par) if par >= 0 else Transform3D.IDENTITY)
	var pn := (j["node"] as Node3D).get_parent() as Node3D
	return pn.global_transform if pn != null else Transform3D.IDENTITY


func _set_gbasis(j: Dictionary, b: Basis) -> void:
	if j.has("sk"):
		var lb := (_parent_gxf(j).basis.inverse() * b).orthonormalized()
		(j["sk"] as Skeleton3D).set_bone_pose_rotation(int(j["bone"]), lb.get_rotation_quaternion())
		return
	(j["node"] as Node3D).global_basis = b


func _set_gpos(j: Dictionary, p: Vector3) -> void:
	if j.has("sk"):
		(j["sk"] as Skeleton3D).set_bone_pose_position(int(j["bone"]), _parent_gxf(j).affine_inverse() * p)
		return
	(j["node"] as Node3D).global_position = p


## What may be moved, not just turned (the Developer 2026-11-12: "I don't want to actually pull bones out of their position on the
## body"): the weapons and the hips (the whole body). Every other joint only turns, staying where it sits.
func _movable(j: Dictionary) -> bool:
	return j.get("weapon", false) or j.get("finger", false) or j["key"] in ["hips", "handl", "handr", "palml", "palmr", "padl", "padr", "swplatel", "swplater", "swhingel", "swhinger"]  # (fingers too: the Developer 2026-11-12, "they arent aligned sometimes after ive rotated")  # (the wrists too: the Developer 2026-11-12, "M for wrist/hand bone ... enable it")


## Shown and pickable now (the fingers only with FINGERS on).
## FINGER BONES on: the fingers ONLY, the rest of the skeleton hidden and unpickable (the Developer 2026-11-12: "so its not so cluttered").
func _live(j: Dictionary) -> bool:
	return j.get("finger", false) == _fingers_on


## Where a part's ball sits: a joint's at the joint, a weapon's at the middle of its mesh.
func _ball(j: Dictionary) -> Vector3:
	if j.has("sk"):
		return _gpos(j)
	if String(j["key"]).begins_with("pad"):  # (up on the pauldron, clear of the shoulder joint's ball under it)
		return (j["node"] as Node3D).global_transform * (j["stub"] as Vector3)
	var n: Node3D = j["node"]
	if j.get("weapon", false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null:
			mi = null
			for c in n.find_children("*", "MeshInstance3D", true, false):
				if (c as MeshInstance3D).mesh != null:
					mi = c
					break
		if mi != null and mi.mesh != null:
			return mi.global_transform * mi.mesh.get_aabb().get_center()
	return n.global_position


func _end(j: Dictionary) -> Vector3:
	if j.has("sk"):
		var sk: Skeleton3D = j["sk"]
		var p := _gpos(j)
		if int(j["child_bone"]) >= 0:
			return sk.global_transform * sk.get_bone_global_pose(int(j["child_bone"])).origin
		var par := sk.get_bone_parent(int(j["bone"]))
		var pp := sk.global_transform * sk.get_bone_global_pose(par).origin if par >= 0 else p
		return p + (p - pp) * 0.7  # (a fingertip: on along its segment)
	if j["child"] != null:
		return (j["child"] as Node3D).global_position
	return (j["node"] as Node3D).global_transform * (j["stub"] as Vector3)


## The model stops posing itself; what it showed is kept as the default (and the ghost).
var _poff_base := {}  # PoseOffsets: this machine's fixes when it froze (part -> Transform3D)
var _poff_load := ""  # its loadout then ("shield|gun")


func _freeze() -> void:
	if _frozen:
		return
	_frozen = true
	model.set_process(false)
	_poff_base = PoseOffsets.current(model)  # (a mod's fixes already on it: a save to a mod builds on them)
	_poff_load = PoseOffsets.loadout(model)
	for j in _joints:
		_orig[j["key"]] = _lxf(j)
		_orig_w[j["key"]] = [_gpos(j), _end(j)]


func _snap() -> Array:
	var s := []
	for j in _joints:
		s.append(_lxf(j))
	return s


func _push_undo() -> void:
	_undo.append(_snap())
	if _undo.size() > 200:
		_undo.pop_front()


func _undo_last() -> void:
	if _undo.is_empty():
		_say("Nothing to undo.")
		return
	var s: Array = _undo.pop_back()
	for i in mini(s.size(), _joints.size()):
		_set_lxf(_joints[i], s[i])
	_after_edit()


var _pad_set := {}  # (the pauldrons posed by hand: their keys; the game's follow leaves them be)


func _after_edit() -> void:
	if _sel >= 0 and _sel < _joints.size() and String(_joints[_sel]["key"]).begins_with("pad"):
		_pad_set[_joints[_sel]["key"]] = true
	var keep := {}
	for j in _joints:
		if _pad_set.has(j["key"]):
			keep[j["key"]] = _lxf(j)
	if MechModel.is_v3(model.style):
		MechV3.pose_extra(model)  # (the pauldrons and hip plates follow the arms and thighs)
	for j in _joints:
		if keep.has(j["key"]):
			_set_lxf(j, keep[j["key"]])


func _reset_pose() -> void:
	if _frozen:
		for j in _joints:
			if _orig.has(j["key"]):
				_set_lxf(j, _orig[j["key"]])
	_frozen = false
	model.set_process(true)
	_orig.clear()
	_pad_set.clear()
	_orig_w.clear()
	_undo.clear()
	_say("Back to the game's own pose.")


# --- Input ---------------------------------------------------------------------------------------

## Another window taking the focus (the Developer 2026-11-15: "when im modelling, and a godot window pops up from claude elsewhere,
## it breaks the M option to change between moving and rotating"): whatever was held or typing is let go, so the keys are the
## Pose Lab's again once its window is back in front (the note box no longer keeps them; a drag, orbit or pan doesn't stay on).
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		if _note != null:
			_note.release_focus()
		_dragging = false
		_orbit = false
		_pan = false


## The Pose Lab's keys, taken before anything else sees them (they were unhandled input: lost when the window came back with
## something else holding them). Typing in the note box keeps its keys (Esc or Enter leaves it).
const KEYS := [KEY_X, KEY_Y, KEY_Z, KEY_F, KEY_M, KEY_ESCAPE, KEY_1, KEY_2, KEY_3, KEY_4]
func _input(e: InputEvent) -> void:
	if _busy or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k := e as InputEventKey
	if _note != null and _note.has_focus():
		if k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_note.release_focus()
			get_viewport().set_input_as_handled()
		return
	var kc := k.keycode if k.keycode in KEYS else k.physical_keycode  # (a keyboard layout switched under it: the key's place)
	if not (kc in KEYS):
		return
	if kc == KEY_ESCAPE and _axis < 0 and _sel < 0:
		return  # (nothing picked: Esc is the game's)
	_key(kc, k.ctrl_pressed)
	get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if _busy:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_note.release_focus()
				var hit := _pick(mb.position)
				if hit >= 0:
					if hit != _sel:
						_turned = 0.0
					_sel = hit
					_freeze()
					_push_undo()
					_dragging = true
					_wheel_undo = false
					_move_off = Vector3.INF
				_refresh_ui()
			else:
				_dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_pan = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var up := mb.button_index == MOUSE_BUTTON_WHEEL_UP
			if _sel >= 0 and _axis >= 0:
				if _wheel_move and _movable(_joints[_sel]):
					var ms := 0.02 if mb.shift_pressed else (0.5 if mb.ctrl_pressed else 0.1)
					_slide(ms if up else -ms)
				else:
					var step := 1.0 if mb.shift_pressed else (15.0 if mb.ctrl_pressed else 5.0)
					_turn(step if up else -step)
			else:
				_dist = clampf(_dist * (0.9 if up else 1.1), 0.4, 160.0)  # (right in on a hand: the Developer 2026-11-12)
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _dragging and _sel >= 0:
			_drag(mm.position)
		elif _orbit:
			_yaw -= mm.relative.x * 0.3
			_pitch = clampf(_pitch - mm.relative.y * 0.3, -85.0, 85.0)
		elif _pan:
			_target += cam.global_basis * Vector3(-mm.relative.x, mm.relative.y, 0) * _dist * 0.0015


func _key(kc: int, ctrl: bool) -> void:
	match kc:
		KEY_X, KEY_Y, KEY_Z:
			if _sel < 0:
				_say("Click a joint first, then press X, Y or Z.")
			else:
				_axis = [KEY_X, KEY_Y, KEY_Z].find(kc)
				_wheel_undo = false
				_turned = 0.0
		KEY_F:  # (the view centred on the picked part: zoom right in on it)
			if _sel >= 0:
				_target = _ball(_joints[_sel])
				_dist = minf(_dist, 5.0)
		KEY_M:
			_wheel_move = not _wheel_move
			_turned = 0.0
			_wheel_undo = false
		KEY_ESCAPE:
			if _axis >= 0:
				_axis = -1
			elif _sel >= 0:
				_sel = -1
		KEY_1:
			_view("front")
		KEY_2:
			_view("side")
		KEY_3:
			_view("back")
		KEY_4:
			_view("quarter")
	if kc == KEY_Z and ctrl:
		_axis = -1
		_undo_last()
	_refresh_ui()


## The joint under the mouse: its ball first (within 24 px), else the bone it swings (within 12 px).
func _pick(mp: Vector2) -> int:
	var best := -1
	var bd := 24.0
	for i in _joints.size():
		if not _live(_joints[i]):
			continue
		var p := _ball(_joints[i])
		if cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(mp)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		return best
	bd = 12.0
	for i in _joints.size():
		if not _live(_joints[i]):
			continue
		var a := _gpos(_joints[i])
		var b := _end(_joints[i])
		if cam.is_position_behind(a) or cam.is_position_behind(b):
			continue
		var a2 := cam.unproject_position(a)
		var b2 := cam.unproject_position(b)
		var d := Geometry2D.get_closest_point_to_segment(mp, a2, b2).distance_to(mp)
		if d < bd:
			bd = d
			best = i
	return best


## Swing the picked bone so its far end points at the mouse (in the plane facing the camera). Shift on the HIPS: move the body.
func _drag(mp: Vector2) -> void:
	var j := _joints[_sel]
	var pivot := _gpos(j)
	var n := -cam.global_basis.z
	var hit: Variant = Plane(n, pivot).intersects_ray(cam.project_ray_origin(mp), cam.project_ray_normal(mp))
	if hit == null:
		return
	var h: Vector3 = hit
	if Input.is_key_pressed(KEY_SHIFT) and _movable(j):  # (Shift: move it: a weapon or the hips only; a joint stays on the body)
		if _move_off == Vector3.INF:
			_move_off = pivot - h
		var kw := _weapons_now()
		_set_gpos(j, h + _move_off)
		_weapons_back(kw)
		_after_edit()
		return
	var a := (_ball(j) if j.get("weapon", false) else _end(j)) - pivot
	a -= n * a.dot(n)
	var b := h - pivot
	if a.length() < 0.05 or b.length() < 0.4:
		return
	var kw2 := _weapons_now()
	_set_gbasis(j, Basis(Quaternion(a.normalized(), b.normalized())) * _gxf(j).basis)
	_weapons_back(kw2)
	_after_edit()


func _turn(deg: float) -> void:
	_freeze()
	if not _wheel_undo:
		_push_undo()
		_wheel_undo = true
	var j := _joints[_sel]
	var kw := _weapons_now()
	_set_gbasis(j, Basis(_axis_vec(), deg_to_rad(deg)) * _gxf(j).basis)
	_weapons_back(kw)
	_turned += deg
	_after_edit()


func _slide(m: float) -> void:
	_freeze()
	if not _wheel_undo:
		_push_undo()
		_wheel_undo = true
	var j := _joints[_sel]
	var kw := _weapons_now()
	_set_gpos(j, _gpos(j) + _axis_vec() * m)
	_weapons_back(kw)
	_turned += m
	_after_edit()


## The weapons' places now, to put them back after a body part moves (KEEP WEAPONS IN PLACE), unless a weapon is the part moving.
func _weapons_now() -> Array:
	var out := []
	if _sel >= 0 and _joints[_sel].get("weapon", false):
		return out
	if not _keep_weapons:
		# (WEAPON STAYS PUT off: the shield rides its forearm, not the hand, so a wrist moved or turned takes it along by hand,
		# the Developer 2026-11-13: "weapon stays put is off, but the shield still stays put")
		var sh: Node3D = model.style_state.get("v3_shield") if model != null else null
		var sk := "l" if model.shield_side == 0 else "r"
		if _sel >= 0 and sh != null and String(_joints[_sel]["key"]) in ["hand" + sk, "palm" + sk]:  # (the shield's hand: the free hand curled on it)
			for j in _joints:
				if j["key"] == "shield":
					out.append([j, _gxf(j), _gxf(_joints[_sel])])
		return out
	for j in _joints:
		if j.get("weapon", false):
			out.append([j, _gxf(j)])
	return out


func _weapons_back(kw: Array) -> void:
	for e: Array in kw:
		if e.size() == 3:  # (it follows the wrist: the wrist's move put on it)
			(e[0]["node"] as Node3D).global_transform = _gxf(_joints[_sel]) * (e[2] as Transform3D).affine_inverse() * (e[1] as Transform3D)
		else:
			(e[0]["node"] as Node3D).global_transform = e[1]


func _axis_vec() -> Vector3:
	if _local and _sel >= 0:
		return (_gxf(_joints[_sel]).basis[_axis] as Vector3).normalized()
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][_axis]


func _view(v: String) -> void:
	_yaw = VIEWS[v][0]
	_pitch = VIEWS[v][1]
	_target = Vector3(0, 9, 0)
	_dist = 42.0


# --- Every frame ----------------------------------------------------------------------------------

func _process(_dt: float) -> void:
	if _recollect > 0:
		_recollect -= 1
		if _recollect == 0 and not _frozen:
			_sel = -1
			_collect()
	var rot := Basis.from_euler(Vector3(deg_to_rad(_pitch), deg_to_rad(_yaw), 0))
	cam.global_position = _target + rot * Vector3(0, 0, _dist)
	cam.look_at(_target)
	_rod_i = 0
	for i in 3:  # the world's axes, beside the machine
		var d: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
		_rod(AX0, AX0 + d * 12.0, 0.12, AXIS_COL[i])
	if _frozen and _ghost_on:  # the game's own pose, in blue
		for j in _joints:
			var w: Array = _orig_w.get(j["key"], [])
			if w.size() == 2 and _live(j):
				_rod(w[0], w[1], 0.03 if j.get("finger", false) else 0.07, Color(0.3, 0.55, 1.0))
	if _skel_on:
		for i in _joints.size():
			if not _live(_joints[i]):
				continue
			var c := Color(1.0, 0.25, 0.2) if i == _sel else Color(1.0, 1.0, 0.85)
			var fr := 0.4 if _joints[i].get("finger", false) else 1.0
			_rod(_gpos(_joints[i]), _end(_joints[i]), (0.16 if i == _sel else 0.1) * fr, c)
	if _sel >= 0 and _axis >= 0:  # the axis being turned about, through the joint
		var p := _gpos(_joints[_sel])
		var ax := _axis_vec()
		_rod(p - ax * 6.0, p + ax * 6.0, 0.1, AXIS_COL[_axis])
	for k in range(_rod_i, _rods.size()):
		_rods[k].visible = false
	for i in _balls.size():
		var b := _balls[i]
		b.global_position = _ball(_joints[i])
		b.material_override = _sel_mat if i == _sel else (_weap_mat if _joints[i].get("weapon", false) else _ball_mat)
		b.scale = Vector3.ONE * (1.5 if i == _sel else 1.0) * (0.45 if _joints[i].get("finger", false) else 1.0) * _zk(b.global_position)  # (the same size on screen however close you are)
		b.visible = (_skel_on or i == _sel) and _live(_joints[i])
	_sel_label.visible = _sel >= 0
	if _sel >= 0:
		_sel_label.text = String(_joints[_sel]["name"])
		_sel_label.global_position = _ball(_joints[_sel]) + Vector3(0, 1.4, 0) * _zk(_ball(_joints[_sel]))
	_gizmo.queue_redraw()


var _rods: Array[MeshInstance3D] = []
var _rod_i := 0
var _rod_mats := {}
var _rod_mesh: CylinderMesh


## The balls' and bars' size for something at p: in step with its distance from the camera, so they stay the same size on screen
## (the Developer 2026-11-12: they were too big zoomed in). 1 at the usual 42 m view.
func _zk(p: Vector3) -> float:
	return clampf(cam.global_position.distance_to(p) / 42.0, 0.04, 3.0)


## A bar from a to b, r thick, drawn over everything.
func _rod(a: Vector3, b: Vector3, r: float, c: Color) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	if _rod_mesh == null:
		_rod_mesh = CylinderMesh.new()
		_rod_mesh.top_radius = 1.0
		_rod_mesh.bottom_radius = 1.0
		_rod_mesh.height = 1.0
		_rod_mesh.radial_segments = 6
		_rod_mesh.rings = 1
	if _rod_i >= _rods.size():
		var mi := MeshInstance3D.new()
		mi.mesh = _rod_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_rods.append(mi)
	var mi2 := _rods[_rod_i]
	_rod_i += 1
	var key := c.to_html()
	if not _rod_mats.has(key):
		var m := _flat(c)
		m.render_priority = 10
		_rod_mats[key] = m
	mi2.material_override = _rod_mats[key]
	var dn := d / l
	var q := Quaternion(Vector3.UP, dn) if dn.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	r *= _zk((a + b) * 0.5)
	mi2.global_transform = Transform3D(Basis(q) * Basis.from_scale(Vector3(r, l, r)), (a + b) * 0.5)
	mi2.visible = true


func _line(a: Vector3, b: Vector3, c: Color) -> bool:
	_im.surface_set_color(c)
	_im.surface_add_vertex(a)
	_im.surface_set_color(c)
	_im.surface_add_vertex(b)
	return true


# --- The panel ----------------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	add_child(_ui)
	var help_bg := PanelContainer.new()
	help_bg.position = Vector2(12, 12)
	_ui.add_child(help_bg)
	var help := Label.new()
	help.text = "POSE LAB\n" \
		+ "1. CLICK a yellow ball (a joint) or a bone to pick it.\n" \
		+ "2. DRAG to swing it to where it should be.\n" \
		+ "3. Or press X, Y or Z, then MOUSE WHEEL to turn it about that axis.\n" \
		+ "     (Shift + wheel: small steps.  Ctrl + wheel: big steps.)\n" \
		+ "ESC: drop the axis, then the joint.   CTRL+Z: undo.\n" \
		+ "RIGHT-DRAG: look around.  MIDDLE-DRAG: slide.  WHEEL: zoom.  F: centre on the picked part.\n" \
		+ "1 front   2 side   3 back   4 three-quarter.\n" \
		+ "SHIFT + DRAG: MOVE it instead (weapons, wrists, fingers, the sword pylon and the hips; other joints just turn).\n" \
		+ "M: the wheel MOVES it along the axis instead of turning it.\n" \
		+ "Blue balls are the weapons.\n" \
		+ "When it looks right: type a note, press SAVE SNAPSHOT.
" 		+ "Or fix it yourself: pose it in READY, then SAVE TO <YOUR> MOD (tick the mod, restart: the game uses it)."
	help.add_theme_font_size_override("font_size", 17)
	help_bg.add_child(help)
	_status = Label.new()
	_status.anchor_left = 0.5
	_status.anchor_right = 0.5
	_status.offset_left = -420.0
	_status.offset_right = 420.0
	_status.offset_top = 14.0
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 24)
	_status.add_theme_color_override("font_color", Color(0.05, 0.05, 0.08))
	_status.add_theme_color_override("font_outline_color", Color(1, 1, 1))
	_status.add_theme_constant_override("outline_size", 6)
	_ui.add_child(_status)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -330.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.anchor_bottom = 1.0  # (a scroll bar: SAVE AS A MOD runs it past a 720p screen's foot)
	panel.offset_bottom = -12.0
	_ui.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	_menu(col, "mech", "MECH", MECHS.map(func(m): return m[0] if MechModel.in_build(m[1]) else "(not in this build)"), func(k): _mech = k; _spawn())
	_menu(col, "left", "ITS LEFT HAND", HAND_KINDS.map(func(h): return String(h).to_upper()), func(k): _set_hand(0, k))
	_menu(col, "right", "ITS RIGHT HAND", HAND_KINDS.map(func(h): return String(h).to_upper()), func(k): _set_hand(1, k))
	_menu(col, "pose", "POSE", POSES.map(func(q): return q[0]), func(k): _pose = k; _pose_hands(); _spawn())
	_menu(col, "pylons", "PYLONS (ON ITS BACK)", PYLON_LOADS.map(func(q): return q[1]), func(k): _pylons = k; _spawn())
	_menu(col, "deploy", "PYLON GUNS", PYLON_DEPLOY, func(k): _deploy = k; _spawn())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	col.add_child(gap)
	for b: Array in [
			["skel", func(): _skel_on = not _skel_on],
			["fingers", func(): _fingers_on = not _fingers_on; if _sel >= 0 and not _live(_joints[_sel]): _sel = -1],
			["keepw", func(): _keep_weapons = not _keep_weapons],
			["ghost", func(): _ghost_on = not _ghost_on],
			["local", func(): _local = not _local],
			["undo", func(): _undo_last()],
			["reset", func(): _reset_pose()],
			["save", func(): _save()],
			["load", func(): _load_last()],
			["back", func(): get_tree().change_scene_to_file.call_deferred("res://menu.tscn")]]:
		var bt := Button.new()
		bt.focus_mode = Control.FOCUS_NONE
		bt.add_theme_font_size_override("font_size", 17)
		bt.custom_minimum_size = Vector2(0, 34)
		bt.pressed.connect(func(): b[1].call(); _refresh_ui())
		col.add_child(bt)
		_buttons[b[0]] = bt
		if b[0] == "local":
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(0, 8)
			col.add_child(sp)
		if b[0] == "reset":
			var nl := Label.new()
			nl.text = "NOTE (what should this show?)"
			col.add_child(nl)
			_note = LineEdit.new()
			_note.placeholder_text = "e.g. left hand should hold the shield like this"
			col.add_child(_note)
	_buttons["save"].add_theme_color_override("font_color", Color(0.5, 1.0, 0.5))
	col.add_child(ModSavePanel.new().setup("pose fixes for this machine and hands", _save_mod, 15))
	_gizmo = Control.new()
	_gizmo.anchor_top = 1.0
	_gizmo.anchor_bottom = 1.0
	_gizmo.offset_left = 12.0
	_gizmo.offset_top = -250.0
	_gizmo.offset_right = 420.0
	_gizmo.offset_bottom = -12.0
	_gizmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gizmo.draw.connect(_draw_gizmo)
	_ui.add_child(_gizmo)


## A labelled drop-down menu: pick an item, on_pick gets its index.
func _menu(col: VBoxContainer, key: String, title: String, items: Array, on_pick: Callable) -> void:
	var lb := Label.new()
	lb.text = title
	lb.add_theme_font_size_override("font_size", 15)
	col.add_child(lb)
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 17)
	ob.custom_minimum_size = Vector2(0, 34)
	ob.fit_to_longest_item = false  # (a long item never widens the panel past the screen edge, the Developer 2026-11-18)
	ob.clip_text = true
	for it in items:
		ob.add_item(String(it))
	ob.item_selected.connect(func(k): on_pick.call(k); _refresh_ui())
	col.add_child(ob)
	_menus[key] = ob


func _set_hand(i: int, k: int) -> void:
	_hands[i] = HAND_KINDS[k]
	if _hands[0] == "support gun":  # (the Support is built for its right hand only: it goes there)
		_hands[0] = "empty"
		_hands[1] = "support gun"
		_say("The Support gun is right-hand only: put in ITS RIGHT HAND.")
	if _hands[i] in ["shield", "jian shield"] and _hands[1 - i] in ["shield", "jian shield"]:  # (one shield at a time)
		_hands[1 - i] = "empty"
	_spawn()


func _refresh_ui() -> void:
	var on := func(v: bool) -> String: return "ON" if v else "OFF"
	if _menus.size() >= 4:
		if _menus.has("pylons"):
			(_menus["pylons"] as OptionButton).select(_pylons)
			(_menus["deploy"] as OptionButton).select(_deploy)
		(_menus["pose"] as OptionButton).select(_pose)
		(_menus["mech"] as OptionButton).select(_mech)
		(_menus["left"] as OptionButton).select(HAND_KINDS.find(_hands[0]))
		(_menus["right"] as OptionButton).select(HAND_KINDS.find(_hands[1]))
	_buttons["skel"].text = "SKELETON: " + on.call(_skel_on)
	_buttons["fingers"].text = "FINGER BONES: " + on.call(_fingers_on)
	_buttons["keepw"].text = "WEAPON STAYS PUT: " + on.call(_keep_weapons)
	_buttons["ghost"].text = "SHOW GAME POSE (BLUE): " + on.call(_ghost_on)
	_buttons["local"].text = "AXES: " + ("THE JOINT'S OWN" if _local else "WORLD (as drawn)")
	_buttons["undo"].text = "UNDO  (Ctrl+Z)"
	_buttons["reset"].text = "RESET POSE"
	_buttons["save"].text = "SAVE SNAPSHOT"
	_buttons["load"].text = "LOAD LAST SAVE"
	_buttons["back"].text = "BACK TO MENU"
	if _status.has_meta("msg_t") and Time.get_ticks_msec() - int(_status.get_meta("msg_t")) < 4000:
		return
	if _sel < 0:
		_status.text = "Click a joint (yellow ball) or a bone."
	elif _axis < 0:
		_status.text = "%s   drag it, or press X / Y / Z" % _joints[_sel]["name"]
	else:
		if _wheel_move and _movable(_joints[_sel]):
			_status.text = "%s   MOVING along %s: wheel   (%+.2f m)   M: turn instead" % [_joints[_sel]["name"], AXIS_NAME[_axis], _turned]
		else:
			_status.text = "%s   turning about %s: wheel   (%+.0f deg)   M: move instead" % [_joints[_sel]["name"], AXIS_NAME[_axis], _turned]


func _say(s: String) -> void:
	_status.text = s
	_status.set_meta("msg_t", Time.get_ticks_msec())


## The axes as the camera sees them, bottom left, with what each means.
func _draw_gizmo() -> void:
	var f := ThemeDB.fallback_font
	var c := Vector2(110, 110)
	_gizmo.draw_circle(c, 100.0, Color(0.1, 0.1, 0.12, 0.75))
	var inv := cam.global_basis.inverse()
	var order := [0, 1, 2]
	order.sort_custom(func(a, b): return (inv * [Vector3.RIGHT, Vector3.UP, Vector3.BACK][a]).z < (inv * [Vector3.RIGHT, Vector3.UP, Vector3.BACK][b]).z)
	for i: int in order:
		var v: Vector3 = inv * [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
		var e := c + Vector2(v.x, -v.y) * 78.0
		var w := 7.0 if i == _axis else 4.0
		_gizmo.draw_line(c, e, AXIS_COL[i], w)
		_gizmo.draw_circle(e, 13.0, AXIS_COL[i])
		_gizmo.draw_string(f, e + Vector2(-6, 7), AXIS_NAME[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	var lines := ["X+ = the mech's RIGHT", "Y+ = UP", "Z+ = the mech's BACK  (it faces -Z)"]
	for i in 3:
		_gizmo.draw_string(f, Vector2(225, 70 + i * 30), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, AXIS_COL[i].darkened(0.25))


# --- Save / load ----------------------------------------------------------------------------------

func _pose_data() -> Dictionary:
	var inv := model.global_transform.affine_inverse()
	var js := {}
	for j in _joints:
		var lt := _lxf(j)
		var d := {"name": j["name"], "rot_deg": _v(lt.basis.orthonormalized().get_euler() * (180.0 / PI)), "scale": _v(lt.basis.get_scale()), "pos": _v(lt.origin), "model_pos": _v(inv * _gpos(j)),
			"end_model_pos": _v(inv * _end(j))}
		if _orig.has(j["key"]):
			var o: Transform3D = _orig[j["key"]]
			d["game_rot_deg"] = _v(o.basis.orthonormalized().get_euler() * (180.0 / PI))
			d["game_pos"] = _v(o.origin)
			d["changed"] = not o.is_equal_approx(lt)
		js[j["key"]] = d
	return {"mech": MECHS[_mech][1], "mech_name": MECHS[_mech][0], "hands": {"left": _hands[0], "right": _hands[1]}, "pose": POSES[_pose][1],
		"pylons": String(model.livery.get("pintle", "")), "pylon_guns": PYLON_DEPLOY[_deploy], "pylon_slot": PYLON_SLOT[_deploy],
		"note": _note.text, "edited": _frozen, "frame": "model space: X its right, Y up, -Z its front; rot_deg the joint's own (local) turn",
		"joints": js}


func _v(a: Vector3) -> Array:
	return [snappedf(a.x, 0.01), snappedf(a.y, 0.01), snappedf(a.z, 0.01)]


## SAVE TO <NAME> MOD (ModSavePanel): every joint moved off the game's pose, as PoseOffsets fixes for this machine and
## what its hands hold, written as the whole data/pose_offsets.json into that mod. Fingers aren't kept (the game blends them).
func _save_mod(id: String) -> String:
	if not _frozen:
		return "Nothing to save: move a joint first."
	if String(POSES[_pose][1]) != "ready":
		return "Save fixes from the READY pose (POSE: READY): a fix holds in every action, so it's set from the stance."
	var nodes := PoseOffsets.nodes(model)
	var parts := _poff_base.duplicate()
	var skipped := 0
	for j in _joints:
		var key := String(j["key"])
		if j.has("sk") or not _orig.has(key):
			continue
		var t := (_orig[key] as Transform3D).affine_inverse() * _lxf(j)
		if nodes.get(key) != j["node"]:
			if not t.is_equal_approx(Transform3D.IDENTITY):
				skipped += 1
			continue
		parts[key] = (_poff_base.get(key, Transform3D.IDENTITY) as Transform3D) * t
	var text := PoseOffsets.set_fixes(model.style, _poff_load, parts)
	var msg := ModSavePanel.write(id, PoseOffsets.PATH, text, "pose fix: %s, hands %s" % [model.style, _poff_load.replace("|", " / ")])
	if skipped > 0:
		msg += " (%d moved part%s can't be kept: fingers or parts the game doesn't fix.)" % [skipped, "" if skipped == 1 else "s"]
	_say(msg)
	return msg


func _save(dir_override := "") -> void:
	if _busy:
		return
	_busy = true
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var rel := "docs/poses/" + stamp
	var dir := dir_override if dir_override != "" else ProjectSettings.globalize_path("res://" + rel)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("pose.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_pose_data(), " "))
	f.close()
	# (the shots through a camera of their own, off screen: the view as you have it, then front, side and back)
	var sv := SubViewport.new()
	sv.size = Vector2i(1600, 1000)
	sv.world_3d = get_viewport().world_3d
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var sc := Camera3D.new()
	sc.fov = cam.fov
	sv.add_child(sc)
	sc.current = true
	for v in ["view", "front", "side", "back"]:
		if v == "view":
			sc.global_transform = cam.global_transform
		else:
			var rot := Basis.from_euler(Vector3(deg_to_rad(VIEWS[v][1]), deg_to_rad(VIEWS[v][0]), 0))
			sc.global_position = Vector3(0, 9, 0) + rot * Vector3(0, 0, 42.0)
			sc.look_at(Vector3(0, 9, 0))
		for k in 3:
			await RenderingServer.frame_post_draw
		sv.get_texture().get_image().save_png(dir.path_join(v + ".png"))
	sv.queue_free()
	_busy = false
	_say("SNAPSHOT SAVED to %s." % rel)


func _load_last(only := "") -> void:
	var base := ProjectSettings.globalize_path("res://docs/poses")
	var dirs := Array(DirAccess.get_directories_at(base)) if DirAccess.dir_exists_absolute(base) else []
	if dirs.is_empty():
		_say("No saved poses yet.")
		return
	dirs.sort()
	if only != "":  # (a given save, by its folder's name)
		dirs = [only]
	var path := base.path_join(String(dirs[-1])).path_join("pose.json")
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		_say("Could not read " + path)
		return
	for i in MECHS.size():
		if MECHS[i][1] == d.get("mech", ""):
			_mech = i
	var h: Dictionary = d.get("hands", {})
	_hands = [String(h.get("left", "empty")), String(h.get("right", "empty"))]
	if bool(d.get("bare", false)):  # (saves from before the menus)
		_hands = ["empty", "empty"]
	_pose = 0
	for k in POSES.size():
		if POSES[k][1] == String(d.get("pose", "ready")):
			_pose = k
	_note.text = String(d.get("note", ""))
	_spawn()
	_busy = true
	for k in 20:  # (the game's own pose settles first: it's the default the ghost shows)
		await get_tree().process_frame
	_busy = false
	_freeze()
	var js: Dictionary = d.get("joints", {})
	for j in _joints:
		if js.has(j["key"]):
			if String(j["key"]).begins_with("pad") and bool(js[j["key"]].get("changed", false)):
				_pad_set[j["key"]] = true
			var r: Array = js[j["key"]]["rot_deg"]
			var p: Array = js[j["key"]]["pos"]
			var rr := Vector3(r[0], r[1], r[2]) * (PI / 180.0)
			var sc := _lxf(j).basis.get_scale()  # (a part's own size kept: the sword's is 1.25; saves before 'scale' had its turn off a scaled basis)
			_set_lxf(j, Transform3D(Basis.from_euler(rr).scaled_local(sc), Vector3(p[0], p[1], p[2])))
	_after_edit()
	_say("Loaded " + String(dirs[-1]))
	_refresh_ui()


## A save's grips for data/tsf_hand_grips.json: per hand on a gun, the gun in the frame its hand has as the game builds it
## (grip_xf: "gun_xf"); per hand off it (the two-handed gun's supporting hand), that hand in the gun's frame ("hand_in_gun"); and
## each finger bone's own turn and place.
func _run_dump() -> void:
	var a := _dump.split(",")
	for k in 20:
		await get_tree().process_frame
	await _load_last(a[0])
	for k in 3:
		await get_tree().process_frame
	var rtype := String(model.livery.get("rifle", ""))
	var out := {"from": a[0], "rifle": rtype}
	var guns := []
	for i in 2:
		var g := MechV3._rifle_mesh(model.rifles[i])
		guns.append(g if g != null and g.is_visible_in_tree() else null)
	for h: Dictionary in model.style_state.get("finger_hands", []):
		var k := String(h["k"])
		var i := 0 if k == "l" else 1
		var node: Node3D = h["node"]
		var sk: Skeleton3D = h["sk"]
		var bones := {}
		for b in range(1, sk.get_bone_count()):
			var q := sk.get_bone_pose_rotation(b)
			var p := sk.get_bone_pose_position(b)
			bones[sk.get_bone_name(b)] = {"q": [q.x, q.y, q.z, q.w], "p": [p.x, p.y, p.z]}
		if node.get_parent() == model.rifles[i] and guns[i] != null:
			var gx: Transform3D = TsfHands.grip_xf(model, k, rtype) * node.transform.affine_inverse() * (guns[i] as Node3D).transform
			out["gun_" + k] = {"gun_xf": _xf_arr(gx), "bones": bones}
		elif node.is_visible_in_tree():
			var gun: Node3D = guns[1 - i]
			if gun != null:
				out["support_" + k] = {"hand_in_gun": _xf_arr(gun.global_transform.affine_inverse() * node.global_transform), "bones": bones}
	var swn := model.sword_node()
	if swn != null and swn.is_visible_in_tree():  # (a sword save: the sword in the torso's frame, SwordMoves' "f" and its axes)
		var st := model.torso.global_transform.affine_inverse() * swn.global_transform
		st.basis = st.basis.orthonormalized()
		out["sword_in_torso"] = _xf_arr(st)
		_clip_bodies(model)
		await get_tree().physics_frame
		await get_tree().physics_frame
		out["clips"] = _clip_test(model, swn)
		for h: Dictionary in model.style_state.get("finger_hands", []):  # (the left fist: how far off the grip's line, and along it)
			if h["k"] == "l" and (h["node"] as Node3D).is_visible_in_tree():
				var fist: Vector3 = (h["node"] as Node3D).global_transform * (TsfHands.posed_fist(model, "l", "sword")[0] as Vector3)
				var ax := swn.global_basis.y.normalized()
				var t := (fist - swn.global_position).dot(ax)
				out["left_fist"] = {"off_line": (swn.global_position + ax * t).distance_to(fist), "along": t}
		var pads := []
		for pd: Node3D in model.style_state.get("v3_pads", []):
			pads.append(_xf_arr(pd.transform))
		out["pads"] = pads
	var sw2 := model.sword2_node()
	if sw2 != null and sw2.is_visible_in_tree():  # (dual swords: the left one too, torso frame)
		var st2 := model.torso.global_transform.affine_inverse() * sw2.global_transform
		st2.basis = st2.basis.orthonormalized()
		out["sword2_in_torso"] = _xf_arr(st2)
	if swn != null and swn.is_visible_in_tree() and TsfHands.has(model):  # (where the game's own grip would put each sword in the hand as posed)
		var ti := model.torso.global_transform.affine_inverse()
		out["sword_by_hand"] = _xf_arr(ti * (model.rifles[1] as Node3D).global_transform * MechV3._sword_in_hand(model, 1))
		if sw2 != null and sw2.is_visible_in_tree():
			out["sword2_by_hand"] = _xf_arr(ti * (model.rifles[0] as Node3D).global_transform * MechV3._sword_in_hand(model, 0))
	var f := FileAccess.open(a[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	get_tree().quit()


## Every sword move (SwordMoves' acts and variants) at u 0..1 on this machine: per frame, how far each arm's stretched (wrist to
## shoulder over its reach: 1 the arm straight, the IK out of reach past it), how far the left fist is off the grip (two-handed), and
## how many points of the blade and the forearms are inside the chest's or head's box; a shot of each.
func _run_swordscan() -> void:
	var out := _swordscan
	DirAccess.make_dir_recursive_absolute(out)
	for k in 30:
		await get_tree().process_frame
	_ui.visible = false
	_skel_on = false
	_ghost_on = false
	_dist = 40.0
	_target = Vector3(0, 12, 0)
	_pitch = -8.0
	_yaw = -150.0
	var acts := [["", 0], ["ready", 0], ["ready", 1], ["ready", 2], ["ready", 3], ["slash", 0], ["slash", 1], ["slash", 2], ["slash", 3], ["parry", 0], ["guard", 0], ["flourish", 1],
		["flourish", 0], ["levi", 0], ["drill", 0], ["saw", 0], ["sweep", 0], ["arc", 1], ["arc", -1], ["arc", 2], ["draw", 0], ["sheathe", 0]]
	var m := model
	var a := (m.rig["elbow"] as Vector3).length()
	var b := m._grip.length()
	var boxes := []
	var parts: Array = [[m.torso, "chest"], [m.head, "head"]]
	for pd: Node3D in m.style_state.get("v3_pads", []):  # (the pauldrons: their own boxes)
		parts.append([pd, "pad"])
	for pe: Array in parts:
		var par: Node3D = pe[0]
		var bx := AABB()
		var first := true
		for c in par.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
				var ab := (c as MeshInstance3D).transform * (c as MeshInstance3D).mesh.get_aabb()
				bx = ab if first else bx.merge(ab)
				first = false
		if not first:
			boxes.append([par, bx.grow(-0.15), pe[1]])
		# (the part's real surface for the clip test: a trimesh body on it, following it; layer 1 << 19 only)
		var faces := PackedVector3Array()
		var pms: Array = MechV3.chest_meshes(m) if par == m.torso else par.get_children()
		for c in pms:
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
				var xf := par.global_transform.affine_inverse() * (c as MeshInstance3D).global_transform
				for v in (c as MeshInstance3D).mesh.get_faces():
					faces.append(xf * v)
		if not faces.is_empty():
			var body := StaticBody3D.new()
			body.collision_layer = 1 << 19
			body.collision_mask = 0
			body.set_meta("part", pe[1])
			var cs := CollisionShape3D.new()
			var shp := ConcavePolygonShape3D.new()
			shp.backface_collision = true
			shp.set_faces(faces)
			cs.shape = shp
			body.add_child(cs)
			par.add_child(body)
	var rows := []
	var lhold: Dictionary = {}
	for h: Dictionary in m.style_state.get("finger_hands", []):
		if h["k"] == "l":
			lhold = h
	for ac: Array in acts:
		for ui in 5:
			var u := ui / 4.0
			m.sword_act = ac[0]
			m.sword_var = ac[1]
			m.sword_cut_r = [0.0, SwordCqb.SIDE_CUT, -SwordCqb.SIDE_CUT, 180.0][clampi(ac[1], 0, 3)] if ac[0] in ["ready", "slash"] else 0.0
			m.sword_u = u
			m._sword_from = {}
			m.sword_seq += 1
			for f in 3:
				await get_tree().process_frame
			var row := {"act": ac[0], "var": ac[1], "u": u}
			var st := []
			for i in 2:
				var sh := m.arms[i].global_position
				var wr := m.forearms[i].global_transform * m._grip
				st.append(snappedf(sh.distance_to(wr) / (a + b), 0.01))
			row["stretch"] = st
			row["left_w"] = snappedf(float(m._sword_pose.get("left", 1.0)), 0.01)  # (the pose's left hand: 1 on the grip)
			row["two"] = m.sword_two_hand and not m.sword_one_hand
			var sw := m.sword_node()
			if sw != null and m.sword_two_hand and not m.sword_one_hand and not lhold.is_empty() and (lhold["node"] as Node3D).is_visible_in_tree():
				var fist: Vector3 = (lhold["node"] as Node3D).global_transform * (TsfHands.posed_fist(m, "l", "sword")[0] as Vector3)
				var o := sw.global_position
				var ax := sw.global_basis.y.normalized()
				var t := clampf((fist - o).dot(ax), -4.0, 2.0)
				row["left_off"] = snappedf((o + ax * t).distance_to(fist), 0.01)
				row["left_gap"] = snappedf(fist.distance_to(o - ax * MechV3.SWORD_HANDS * MechV3.sword_scale), 0.01)  # (from its place on the grip)
			var inside := 0
			var pts := []
			if sw != null:
				for q in 8:
					pts.append(["blade", sw.global_transform * MechV3.SWORD_FORTE.lerp(MechV3.SWORD_TIP, q / 7.0)])
			for i in 2:
				for q in 4:
					pts.append(["fore" + ("l" if i == 0 else "r"), m.forearms[i].global_transform * (m._grip * (0.2 + 0.25 * q))])
			var hits := {}
			for pe: Array in pts:
				for e: Array in boxes:
					if (e[1] as AABB).has_point((e[0] as Node3D).global_transform.affine_inverse() * (pe[1] as Vector3)):
						inside += 1
						var hk := "%s in %s" % [pe[0], e[2]]
						hits[hk] = int(hits.get(hk, 0)) + 1
			row["inside"] = inside
			row["hits"] = hits
			await get_tree().physics_frame
			await get_tree().physics_frame
			row["clips"] = _clip_test(m, sw)
			rows.append(row)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("%s%d_%d.png" % [ac[0] if ac[0] != "" else "rest", ac[1], ui]))
			if sw != null:  # (close on the chest and the hands, from the front)
				_target = m.torso.global_position + Vector3(0, 1.5, 0)
				_dist = 24.0
				var yw := _yaw
				_yaw = 180.0
				for f2 in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				_yaw = yw
				get_viewport().get_texture().get_image().save_png(out.path_join("%s%d_%d_z.png" % [ac[0] if ac[0] != "" else "rest", ac[1], ui]))
				_target = Vector3(0, 12, 0)
				_dist = 40.0
	var fo := FileAccess.open(out.path_join("scan.json"), FileAccess.WRITE)
	fo.store_string(JSON.stringify(rows, " "))
	fo.close()
	get_tree().quit()


## Tools: --pl-swordfit: each of SwordMoves' two-handed keys, where its sword can go on this machine (MechV3.sword_fit_search), printed.
func _run_swordfit() -> void:
	for k in 30:
		await get_tree().process_frame
	var m := model
	var keys := {"CHOP_W": SwordMoves.CHOP_W, "CHOP_T": SwordMoves.CHOP_T, "CHOP_W_r62": SwordMoves.rolled(SwordMoves.CHOP_W, 62.0),
		"CHOP_T_r62": SwordMoves.rolled(SwordMoves.CHOP_T, 62.0), "CHOP_W_l62": SwordMoves.rolled(SwordMoves.CHOP_W, -62.0),
		"CHOP_T_l62": SwordMoves.rolled(SwordMoves.CHOP_T, -62.0), "THRUST_W": SwordMoves.THRUST_W, "THRUST_T": SwordMoves.THRUST_T,
		"PARRY": SwordMoves.PARRY, "BLOCK0": SwordMoves.BLOCKS[0], "BLOCK1": SwordMoves.BLOCKS[1], "BLOCK2": SwordMoves.BLOCKS[2],
		"BLOCK3": SwordMoves.BLOCKS[3], "OVER": SwordMoves.OVER, "FLOURISH_WHEEL": SwordMoves.FLOURISH_WHEEL, "HASSO_FH": SwordMoves.HASSO_FH}
	if "--pl-fitangles" in OS.get_cmdline_user_args():  # (the ones with no place as they are: the blade tipped a little too, from a start)
		var st := {"CHOP_W_r62": Vector3(-0.8, 5.6, -2.6), "CHOP_W_l62": Vector3(1.2, 5.6, -2.6), "CHOP_T_l62": Vector3(-0.6, 1.4, -4.4),
			"PARRY": Vector3(0.3, 4.8, -3.4), "BLOCK2": Vector3(0.6, 3.6, -3.6), "FLOURISH_WHEEL": Vector3(1.6, 2.6, -3.6)}
		for nm in st:
			var p0: Dictionary = (keys[nm] as Dictionary).duplicate()
			p0["f"] = st[nm]
			var r0 := MechV3.sword_fit_angles(m, p0)
			print("SWORDFIT+ %-14s -> %s" % [nm, r0 if not r0.is_empty() else "NONE"])
		get_tree().quit()
		return
	for nm in keys:
		var p: Dictionary = keys[nm]
		var r := MechV3.sword_fit_search(m, p)
		print("SWORDFIT %-14s f %s -> %s  moved %.2f" % [nm, p["f"], r.get("f", "NONE"), ((r["f"] as Vector3) - (p["f"] as Vector3)).length() if not r.is_empty() else -1.0])
	var obs := MechV3.sword_obstacles(m)
	for bx: AABB in obs:
		print("SWORDFIT box %s .. %s" % [bx.position, bx.end])
	for hp: Dictionary in [SwordMoves.HASSO_FH, SwordMoves.CHOP_W, SwordMoves.PARRY, SwordMoves.BLOCKS[2], SwordMoves.CHOP_T]:
		print("SWORDFIT pose f %s pitch %s" % [hp["f"], hp["pitch"]])
		for i in 2:
			var sp := MechV3.sword_pose(m, i, Basis.IDENTITY, hp)
			var sh := MechModel._sx(m.rig["arm"], -1.0 if i == 0 else 1.0)
			var el := sh + (sp[0] as Basis) * (m.rig["elbow"] as Vector3)
			var wr := el + ((sp[0] as Basis) * (sp[1] as Basis)) * m._grip
			print("SWORDFIT   arm %d reach %.2f el %s wr %s" % [i, sh.distance_to(wr) / ((m.rig["elbow"] as Vector3).length() + m._grip.length()), el, wr])
			for bx: AABB in obs:
				var d := wr - el
				if MechV3._seg_box(el + d * 0.18, el + d * 0.85, bx.grow(MechV3.SWORD_CLEAR_FORE)):
					print("SWORDFIT     fore hits %s .. %s" % [bx.position, bx.end])
				if MechV3._seg_box(wr, wr + d * 0.2, bx.grow(MechV3.SWORD_CLEAR_FIST)):
					print("SWORDFIT     fist hits %s .. %s" % [bx.position, bx.end])
	get_tree().quit()


## The clip test's bodies (_run_swordscan builds its own): trimesh on the chest (and the nose hatch), the head, the pauldrons.
func _clip_bodies(m: MechModel) -> void:
	var parts: Array = [[m.torso, "chest"], [m.head, "head"]]
	for pd: Node3D in m.style_state.get("v3_pads", []):
		parts.append([pd, "pad"])
	for pe: Array in parts:
		var par: Node3D = pe[0]
		var faces := PackedVector3Array()
		var pms: Array = MechV3.chest_meshes(m) if par == m.torso else par.get_children()
		for c in pms:
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
				var xf := par.global_transform.affine_inverse() * (c as MeshInstance3D).global_transform
				for v in (c as MeshInstance3D).mesh.get_faces():
					faces.append(xf * v)
		if faces.is_empty():
			continue
		var body := StaticBody3D.new()
		body.collision_layer = 1 << 19
		body.collision_mask = 0
		body.set_meta("part", pe[1])
		var cs := CollisionShape3D.new()
		var shp := ConcavePolygonShape3D.new()
		shp.backface_collision = true
		shp.set_faces(faces)
		cs.shape = shp
		body.add_child(cs)
		par.add_child(body)


## What of the arms and the sword is through the chest, the head or a pauldron (their real surfaces, _run_swordscan's bodies): each
## forearm (a capsule elbow to wrist, inside its armour), each fist and the blade (forte to tip, thin), by name.
func _clip_test(m: MechModel, sw: Node3D) -> Array:
	var space := get_viewport().world_3d.direct_space_state
	var out := []
	var segs := []
	for i in 2:
		var k := "l" if i == 0 else "r"
		var fx := m.forearms[i].global_transform
		segs.append(["fore" + k, fx * (m._grip * 0.18), fx * (m._grip * 0.85), 0.42])
		segs.append(["fist" + k, fx * m._grip, fx * (m._grip * 1.2), 0.38])
	if sw != null and sw.is_visible_in_tree():
		segs.append(["blade", sw.global_transform * MechV3.SWORD_FORTE, sw.global_transform * MechV3.SWORD_TIP, 0.12])
	for sg: Array in segs:
		var a: Vector3 = sg[1]
		var b: Vector3 = sg[2]
		var cap := CapsuleShape3D.new()
		cap.radius = sg[3]
		cap.height = a.distance_to(b) + 2.0 * float(sg[3])
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.collision_mask = 1 << 19
		var yv := (b - a).normalized()
		var xv := yv.cross(Vector3.UP if absf(yv.y) < 0.9 else Vector3.RIGHT).normalized()
		q.transform = Transform3D(Basis(xv, yv, xv.cross(yv)), (a + b) * 0.5)
		for h: Dictionary in space.intersect_shape(q, 8):
			var co: Object = h["collider"]
			var pn := String(co.get_meta("part", "?"))
			if pn == "pad" and sg[0].begins_with("fore") and false:
				continue
			var tag := "%s>%s" % [sg[0], pn]
			if not tag in out:
				out.append(tag)
	return out


func _xf_arr(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]


## Loads the newest save and shoots its hand round the weapon from all round, no edits (with and without the bones).
func _run_closeups() -> void:
	for k in 20:
		await get_tree().process_frame
	if "--pl-game" in OS.get_cmdline_user_args():  # (the game's own pose for --pl-hands / --pl-pose, not a save)
		for k in 40:
			await get_tree().process_frame
		_freeze()
	else:
		await _load_last()
	var k := "l" if _close_hand == 0 else "r"
	for j in _joints:
		if j["key"] == "gun" + k:
			_target = _ball(j)
	_ui.visible = false
	_dist = 4.0
	_pitch = -10.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pl-gripdump="):  # (tools/f15_grips.py --fit: each finger joint of both hands in its gun mesh's frame, then quit)
			for f in 10:
				await get_tree().process_frame
			_grip_dump(a.substr(14))
			get_tree().quit()
			return
	DirAccess.make_dir_recursive_absolute(_close_dir)
	for bones in [false, true]:
		_skel_on = bones
		_fingers_on = bones
		for y in [-120.0, -60.0, 0.0, 60.0, 120.0, 180.0]:
			for pt in [-10.0, 50.0, -50.0]:
				_yaw = y
				_pitch = pt
				for f in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_close_dir.path_join("%s%d_%d.png" % ["b" if bones else "", int(y), int(pt)]))
	get_tree().quit()


## (tools) Each finger joint (its head and end) of each hand on a gun, in that gun mesh's frame, as JSON: {"l"|"r": {bone: [head, end]}},
## and each hand's skeleton frame in the gun's ("sk_in_gun", 12 floats as tsf_hand_grips' gun_xf).
func _grip_dump(out: String) -> void:
	var res := {}
	for j in _joints:
		if not j.get("finger", false):
			continue
		var k := String(j["key"]).get_slice("_", 1)
		var gun := MechV3._rifle_mesh(model.rifles[0 if k == "l" else 1])
		if gun == null or not gun.is_visible_in_tree():
			continue
		var gi := gun.global_transform.affine_inverse()
		var side: Dictionary = res.get(k, {})
		var ph := gi * _gpos(j)
		var pe := gi * _end(j)
		side[String(j["key"]).get_slice("_", 2)] = [[ph.x, ph.y, ph.z], [pe.x, pe.y, pe.z]]
		var sk: Skeleton3D = j["sk"]
		var t := gi * sk.global_transform
		side["sk_in_gun"] = [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]
		res[k] = side
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
	print("PL GRIPDUMP %s %s" % [out, res.keys()])


## Loads the newest save, closes hand _fit_hand's fingers (all but the trigger finger) on its gun, saves it as a new pose.
func _run_fit() -> void:
	for k in 20:
		await get_tree().process_frame
	await _load_last()
	for k in 5:
		await get_tree().process_frame
	_fit_grip(_fit_hand)
	_after_edit()
	_note.text = "Auto-fit: middle, ring, little finger and thumb closed on the gun (your trigger finger and gun kept)"
	var k := "l" if _fit_hand == 0 else "r"
	for j in _joints:
		if j["key"] == "gun" + k:
			_target = _gpos(j)
	_fingers_on = true
	_dist = 7.0
	_pitch = -10.0
	_yaw = -60.0 if _fit_hand == 0 else 60.0
	await _save()
	var dir := ProjectSettings.globalize_path("res://docs/poses")
	var ds := Array(DirAccess.get_directories_at(dir))
	ds.sort()
	_ui.visible = false
	_dist = 4.5
	for bones in [false, true]:
		_skel_on = bones
		_fingers_on = bones
		for y in [-90.0, -30.0, 30.0, 90.0, 150.0, 210.0]:  # (close-ups of the hand round the grip, the gun's middle)
			_yaw = y
			for f in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join(String(ds[-1])).path_join("hand_%s%d.png" % ["b" if bones else "", int(y)]))
	get_tree().quit()


## Closes the fingers of hand i (the middle, ring, little finger and thumb: fingers 1, 3, 4 and 2; finger 0, the trigger finger,
## left as posed) round its gun: each straightened, then each joint from the knuckle out curled toward the grip's axis until it or
## the rest of that finger would touch the gun's mesh (a finger's thickness kept clear).
func _fit_grip(i: int) -> void:
	var gun: MeshInstance3D = MechV3._rifle_mesh(model.rifles[i]) if i < model.rifles.size() else null
	if gun == null or gun.mesh == null:
		_say("No gun in that hand.")
		return
	var gx := gun.global_transform
	var fv := gun.mesh.get_faces()
	var tris := PackedVector3Array()
	tris.resize(fv.size())
	for n in fv.size():
		tris[n] = gx * fv[n]
	var rtype := String(model.livery.get("rifle", ""))
	var g0: Vector3 = WeaponMeshes.info(rtype, "grip", Vector3(0, 0.82, -0.2))
	var gb := Basis(Vector3.RIGHT, -float(WeaponMeshes.info(rtype, "rake", 0.0)))
	var gp := gx * (g0 * MechModel.RIFLE_MESH_SCALE / maxf(gun.scale.x, 0.001))  # (GRIP is the unscaled build's: a gun built to scale has it times RIFLE_MESH_SCALE)
	var gd := (gx.basis * (gb * Vector3.DOWN)).normalized()
	var k := "l" if i == 0 else "r"
	for f in [1, 3, 4, 2]:
		var chain: Array = []
		for s in 3:
			for j in _joints:
				if j["key"] == "finger_%s_fing%s%d%d" % [k, k, f, s]:
					chain.append(j)
		if chain.size() != 3:
			continue
		for j in chain:  # (straight, as modelled)
			var t := _lxf(j)
			_set_lxf(j, Transform3D(Basis.IDENTITY, t.origin))
		for s in 3:
			var j: Dictionary = chain[s]
			var b0 := _gxf(j).basis
			var p := _gpos(j)
			var dir := (_end(j) - p).normalized()
			var c := gp + gd * gd.dot(p - gp)  # (the nearest point on the grip's axis)
			var ax := dir.cross(c - p)
			if ax.length_squared() < 0.0001:
				continue
			ax = ax.normalized()
			var hit_at := func() -> bool:
				for q in range(s, 3):
					if _seg_hits(_gpos(chain[q]), _end(chain[q]), tris, 0.09):
						return true
				return false
			var a := 0.0
			if hit_at.call():  # (already in the gun: opened out until clear)
				while a > -40.0 and hit_at.call():
					a -= 2.0
					_set_gbasis(j, Basis(ax, deg_to_rad(a)) * b0)
				continue
			while a < 100.0:
				_set_gbasis(j, Basis(ax, deg_to_rad(a + 2.0)) * b0)
				if hit_at.call():
					break
				a += 2.0
			_set_gbasis(j, Basis(ax, deg_to_rad(a)) * b0)


## Whether a finger segment of radius r (its centre line, and that line moved r each way across it) meets any of the triangles.
func _seg_hits(a: Vector3, b: Vector3, tris: PackedVector3Array, r: float) -> bool:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	var offs := [Vector3.ZERO, u * r, -u * r, w * r, -w * r]
	var bb := AABB(a, Vector3.ZERO).expand(b).grow(r)
	for n in range(0, tris.size(), 3):
		var ta := tris[n]
		var tb := tris[n + 1]
		var tc := tris[n + 2]
		if not bb.intersects(AABB(ta, Vector3.ZERO).expand(tb).expand(tc)):
			continue
		for o: Vector3 in offs:
			if Geometry3D.segment_intersects_triangle(a + o, b + d * r + o, ta, tb, tc) != null:
				return true
	return false


func _run_test() -> void:
	for k in 40:
		await get_tree().process_frame
	while _recollect > 0:  # (the pose and the pylon guns all the way there first: a PINTLE AUTO layout's swing takes seconds)
		await get_tree().process_frame
	if "--pl-clean" in OS.get_cmdline_user_args():  # (tests: the game's pose as it stands, no edits)
		for k in 30:
			await get_tree().process_frame
		if "--pl-debug" in OS.get_cmdline_user_args():
			print("PLDBG bare ", model._bare_hands, " holst ", [model.holster_shown(0), model.holster_shown(1)], " rifles vis ", [model.rifles[0].visible, model.rifles[1].visible], " hands vis ", [model.hands[0].visible, model.hands[1].visible], " arm pos ", model.arms[1].position, " sword ", model.hand_sword, " shield ", model.shield_fitted, " gun ", MechV3._rifle_mesh(model.rifles[1]), " gvis ", MechV3._rifle_mesh(model.rifles[1]).visible if MechV3._rifle_mesh(model.rifles[1]) else null, " gpos ", MechV3._rifle_mesh(model.rifles[1]).global_position if MechV3._rifle_mesh(model.rifles[1]) else null, " rn ", model.rifles[1].get_children().map(func(c): return c.name))
		if "--pl-shieldtest" in OS.get_cmdline_user_args():  # (tests: the shield goes with its wrist, WEAPON STAYS PUT off)
			_keep_weapons = false
			for i in _joints.size():
				if _joints[i]["key"] in ["palml", "handl"] if model.shield_side == 0 else _joints[i]["key"] in ["palmr", "handr"]:
					_sel = i
			var sh0: Vector3 = (model.style_state["v3_shield"] as Node3D).global_position
			_axis = 0
			_turn(30.0)
			print("SHIELDTEST moved %.2f m" % (model.style_state["v3_shield"] as Node3D).global_position.distance_to(sh0))
		if "--pl-padtest" in OS.get_cmdline_user_args():  # (tests: a pauldron turned by hand stays as turned when the arm moves after)
			for i in _joints.size():
				if _joints[i]["key"] == "padr":
					_sel = i
					_axis = 2
					_turn(-40.0)
			var pr: Node3D = model.style_state["v3_pads"][1]
			var b0 := pr.basis
			for i in _joints.size():
				if _joints[i]["key"] == "armr":
					_sel = i
					_axis = 0
					_turn(-30.0)
			print("PADTEST kept %s" % pr.basis.is_equal_approx(b0))
		if "--pl-bones-only" in OS.get_cmdline_user_args():  # (the skeleton alone: every mesh of the machine hidden)
			_freeze()
			for mi in model.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).visible = false
			_ghost_on = false
		await _save(_test_dir)
		get_tree().quit()
		return
	for i in _joints.size():
		if _joints[i]["key"] in ["arml", "shinr"]:
			_sel = i
			_axis = 0
			_turn(-90.0 if _joints[i]["key"] == "arml" else 30.0)
	for i in _joints.size():
		if _joints[i].get("finger", false):
			_sel = i
			_axis = 0
			_turn(-60.0)
			break
	for i in _joints.size():
		if _joints[i].get("weapon", false):
			_sel = i
			_axis = 1
			_wheel_move = true
			_slide(1.5)
			_wheel_move = false
			break
	_axis = -1
	_sel = 3
	_note.text = "test"
	_axis = 0
	_refresh_ui()
	for k in 3:
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_test_dir)
	get_viewport().get_texture().get_image().save_png(_test_dir.path_join("screen.png"))  # (the lab as you see it)
	_axis = -1
	await _save(_test_dir)
	get_tree().quit()
