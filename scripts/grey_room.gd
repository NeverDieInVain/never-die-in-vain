extends Node3D
## THE GREY ROOM: a plain grey open floor (no walls) with your TSF in it, for judging the model (the Developer
## 2026-10-14: V3's graphical changes start here). The main menu's DEVELOPER PLAYGROUND, or SETTINGS >
## DEBUG SCENES > TSF > THE GREY ROOM (data/debug_scenes.json, a preset with "scene"), or
## `-- --debug-scene=grey_room`. Off the record: nothing here touches a save. The model is the TSF
## MODEL setting's (--tsf= overrides), in your pilot's paint (--livery=<preset> overrides).
##
## The panel (right): PYLONS (what the shoulder pylons carry, left / right: cannon, empty, sword, mixes,
## off), stowed / deployed, HANDS (rifles, bare hands, the Type-79 (right) + a rifle, the Type-79
## two-handed), the jump units on / off (the bare frame), stand / walk / run (round a 160 m circle, the camera following), the
## skeleton overlay (every joint and bone drawn over the model, the main joints named), the views.
## Keys: 1 front, 2 side, 3 rear, 4 three-quarter; drag the mouse to orbit, the wheel to zoom;
## O orthographic / perspective; T turntable; F9 from the top; Esc back to the menu.
## Shots: --shots=<dir> saves front / side / rear, orthographic, for each cannon state (none, stowed,
## deployed) as <dir>/<style>_<view>_<cannons>.png, then quits. Run it windowed (it renders).
## (--gr=<toggles> sets the panel first, e.g. --gr=unarmed,nounits,skeleton,walk: shots of that; sword: V3's Type-79
## in the right hand, sword2: held two-handed.)

const VIEWS := {"front": 0.0, "side": 90.0, "rear": 180.0, "quarter": 35.0, "other": 270.0, "other_q": 305.0}  # (other: the far side, --grviews=)  # the camera's yaw round the model (0: in front of it)
const LOOK_Y := 9.5  # m: the camera looks at the model's middle
var _look_y := LOOK_Y
var _fly := false  # --grfly: a short clip (with --write-movie): the machine in the air, its jump units vectoring through their range (_fly_step)
var _demo := false  # --grdemo: a short clip (with --write-movie): stand, walk, run, stop, the camera on its side and round
var _shot_views: Array = ["front", "side", "rear"]  # (--grviews=front,side,rear,other: the shots' views)
var _spin_rate := 0.0
var _fall := ""  # (--grfall=legs|side|front|back: the machine knocked down that way at 1 s, to watch the fall)
var _shot_dist := 46.0  # (--grdist= / --grlook=: closer shots, e.g. 16 and 4 for the lower legs)
const CIRCLE := 160.0  # m: the walk's circle (wide: the run turns gently)

var model: MechModel
var cam: Camera3D
var _yaw := 35.0
var _pitch := 6.0
var _shot_pitch := NAN
var _dist := 46.0
var _ortho := false
var _turn := false
var _guns_on := true  # the pintle guns (off: the bare pintles) (non-V3; V3 uses _pint_load)
## PYLONS (the Developer 2026-10-14: a panel button): what the two shoulder pylons carry, left / right. On V3
## its own weapon pylons (MechV3.pose_pintle) carry the game's pintle cannon or the Type-79 sword; other
## styles show the old pintles (a sword: the bare cradle).
const PINT_LOADS := [["cannon", "cannon"], ["empty", "empty"], ["sword", "sword"], ["sword", "cannon"], ["cannon", "sword"], ["off", "off"],
	["t87", "t87"], ["t87", "sword"], ["sword", "t87"], ["t87", "cannon"]]  # (t87: the Type-87's pintle variant, MechV3.pylon_t87)
var _pint_load := 6  # (the game's own pylon load, Livery.PINTLE_DEFAULT: a Type 87-P each side. Was 0, the old 57 mm autocannons:
# every shot of a machine with pylons came out with them, the Developer 2026-11-11: "that bloody grey room ... autocannons back on again")
var _pint_t := 0.0  # V3: the pylons' deploy, 0 stowed .. 1 deployed .. 2 a sword presented (the slide forward)
var _pint_w: Array = [null, null]  # V3: the weapon riding each pylon's slide
var _pintles_out := false
var _units_on := true
var _arm_guns := true
var _sword := 0  # V3: 0 the rifles, 1 the Type-79 in the right hand, 2 in both (no rifles) (MechV3.hold_sword)
## HANDS (the Developer 2026-10-14: one panel button): 0 rifles, 1 bare hands, 2 the Type-79 (right) + a rifle,
## 3 the Type-79 two-handed, 4 the right rifle two-handed (the left on its holster): sets _arm_guns and _sword.
var _hands := 0
var _move := "stand"  # stand | walk | run
var _skel := false
var _armour_on := true  # off: the livery's armour colours hidden (the frame, joints and dark parts left)
var _xray_mat: ShaderMaterial  # the armour shader's Grey Room copy (_xray_material): the game's own never changes
var _label: Label
var _buttons := {}  # id -> Button
var _shots := ""
## --grshot=<png> (art: the title and loading screens' machine, the Developer 2026-11-13): one perspective shot from
## --gryaw / --grpitch / --grdist / --grlook / --grfov, lit by --grsun=<pitch>,<yaw>, and with --grkey on a flat magenta
## backdrop (no floor, no fog) so it can be cut out; then quit.
var _one_shot := ""
var _key := "--grkey" in OS.get_cmdline_user_args()
var _shot_yaw := 30.0
var _shot_fov := 40.0
var _quit := -1.0
var _t := 0.0
var _leaving := false
var _drag := false
var _th := 0.0  # the walk's angle round the circle
var _skel_mi: MeshInstance3D
var _skel_im: ImmediateMesh
var _skel_named := {}  # joint -> name
var _skel_joints: Array[Node3D] = []
var _skel_labels := {}  # joint -> Label3D


func _ready() -> void:
	var pre := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
		elif a.begins_with("--grshot="):
			_one_shot = a.substr(9)
			_shots = _one_shot.get_base_dir()
		elif a.begins_with("--gryaw="):
			_shot_yaw = float(a.substr(8))
		elif a.begins_with("--grfov="):
			_shot_fov = float(a.substr(8))
		elif a.begins_with("--quit="):
			_quit = float(a.substr(7))
		elif a.begins_with("--grspin="):
			_spin_rate = float(a.substr(9))
		elif a.begins_with("--grfall="):
			_fall = a.substr(9)
		elif a.begins_with("--grdist="):
			_shot_dist = float(a.substr(9))
		elif a.begins_with("--grlook="):
			_look_y = float(a.substr(9))
		elif a.begins_with("--grpitch="):
			_shot_pitch = float(a.substr(10))  # (shots: the camera this far above (+) or below (-) level, degrees)
		elif a.begins_with("--swordcuts="):
			_sword_dir = a.substr(12)  # tests: the cut's shape by where the cursor sits (_sword_cuts)
			_sword_cuts_on = true
		elif a.begins_with("--swordaim="):
			_sword_dir = a.substr(11)  # tests: the guard at a low, a level and a high aim (_sword_aims)
			_sword_aims_on = true
		elif a.begins_with("--swordsizes="):
			_sword_dir = a.substr(13)  # tests: the Type-79 at each candidate size (_sword_sizes)
			_sword_sizes_on = true
		elif a.begins_with("--swordstow="):
			_sword_dir = a.substr(12)  # tests: the Type-79 stowed on its pylon, side / rear / rear quarter (_sword_stow)
			_sword_stow_on = true
		elif a.begins_with("--swordanim="):
			_sword_dir = a.substr(12)  # tests: the Type-79's moves played as a clip, frame by frame (_sword_anim)
			_sword_clip = true
		elif a.begins_with("--swordmoves="):
			_sword_dir = a.substr(13)  # tests: the Type-79's moves posed and shot (_sword_moves)
		elif a.begins_with("--knifedraw="):
			_kdraw_dir = a.substr(12)  # tests: the Kagerou's forearm knife drawn into the right hand (_kdraw_anim)
		elif a.begins_with("--shieldanim="):
			_shield_dir = a.substr(13)  # tests: the Type-92's block, held, knocked aside, recovered (_shield_anim)
		elif a == "--grknife":
			_kready = true  # tests: the Type-65 in the left hand, the rifle in the right, in the knife ready pose (_kready_pose)
		elif a.begins_with("--grviews="):
			_shot_views = Array(a.substr(10).split(",", false))
		elif a.begins_with("--grdyn="):
			_dyn_kind = a.substr(8)  # tests: the boost moves played as a clip (_dyn_clip; with --grclip=<dir>, --fixed-fps 30)
		elif a.begins_with("--grclip="):
			_dyn_dir = a.substr(9)
		elif a == "--grdemo":
			_demo = true
		elif a == "--grfly":
			_fly = true
		elif a.begins_with("--gr="):
			pre = a.substr(5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	MaterialDetail.apply(Game.gfx("models"))  # (MATERIAL DETAIL as the game's MODEL DETAIL; --mat-detail=off|on for A/B shots)
	_build_room()
	_build_model()
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (placed every frame; the shots need it where it's put)
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	_build_skeleton()
	_build_ui()
	for k in pre.split(",", false):
		match k:
			"noguns":
				_guns_on = false
				_pint_load = 1
			"out": _pintles_out = true
			"pempty": _pint_load = 1
			"pswords": _pint_load = 2
			"pmix": _pint_load = 3
			"poff": _pint_load = 5
			"pt87": _pint_load = 6
			"pt87sword": _pint_load = 7
			"pswordt87": _pint_load = 8
			"nounits": _units_on = false
			"burn":  # (tests: the jump units lit at full throttle, the machine standing: the flames against the nozzles)
				model.throttle = 1.0
				model.thrust_dir = Vector3.UP
			"retro":  # (tests: the retro jets lit, the machine standing: pushing down at full throttle)
				model.throttle = 1.0
				model.thrust_dir = Vector3.DOWN
			"unarmed": _hands = 1
			"sword": _hands = 2
			"sword2": _hands = 3
			"sword1":  # (the game's one-handed hold: on the grip in the right, a rifle in the left)
				_hands = 3
				model.sword_one_hand = true
			"twohand": _hands = 4
			"walk", "run": _move = k
			"skeleton": _skel = true
			"shield": MechV3.set_shield(model, true)  # (the Kagerou's Type-92 on the left forearm)
			"spunch":  # (the Jian's punch held out: with shield and --shieldkind=jian)
				model.shield_punch = true
			"sblock":  # (and up in its block)
				MechV3.set_shield(model, true)
				model.shield_block = true
			"noarmour": _armour_on = false
	_apply()
	_place_cam()
	LogBatch.out("GREY ROOM: %s" % model.style)
	if _shots != "":
		(_label.get_parent() as CanvasLayer).visible = false
		if _one_shot != "":
			_single_shot.call_deferred()
		elif _dyn_kind != "":
			_dyn_clip.call_deferred()
		elif _kdraw_dir != "":
			_kdraw_anim.call_deferred()
		elif _shield_dir != "":
			_shield_anim.call_deferred()
		elif _sword_dir != "" and _sword_cuts_on:
			_sword_cuts.call_deferred()
		elif _sword_dir != "" and _sword_aims_on:
			_sword_aims.call_deferred()
		elif _sword_dir != "" and _sword_sizes_on:
			_sword_sizes.call_deferred()
		elif _sword_dir != "" and _sword_stow_on:
			_sword_stow.call_deferred()
		elif _sword_dir != "" and _sword_clip:
			_sword_anim.call_deferred()
		elif _sword_dir != "":
			_sword_moves.call_deferred()
		else:
			_take_shots.call_deferred()


func _build_room() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.8, 0.8)  # (matches the fog far off: no horizon line)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.64)
	env.environment.ambient_light_energy = 0.9
	env.environment.fog_enabled = true  # (the floor fades into the grey at the horizon)
	env.environment.fog_light_color = Color(0.62, 0.62, 0.62)
	env.environment.fog_density = 0.0012
	env.environment.fog_sky_affect = 0.0
	add_child(env)
	var sun := DirectionalLight3D.new()  # high, from the front left: every profile lit, soft shadows
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()  # a weaker one from behind, so the rear isn't black
	fill.rotation_degrees = Vector3(-35, 160, 0)
	fill.light_energy = 0.45
	add_child(fill)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.5, 0.5, 0.5)
	grey.roughness = 1.0
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	floor_mi.mesh = plane
	floor_mi.material_override = grey
	add_child(floor_mi)
	# (No walls: a wide open floor to the horizon, the Developer 2026-10-14.)
	if _key:  # (--grkey: a flat backdrop to cut the machine out of; no floor, no fog)
		env.environment.background_color = Color(1.0, 0.0, 1.0)
		env.environment.fog_enabled = false
		floor_mi.visible = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grsun="):
			var sv := a.substr(8).split(",")
			sun.rotation_degrees = Vector3(float(sv[0]), float(sv[1]), 0)
			sun.shadow_enabled = false
	if "--grlight=overcast" in OS.get_cmdline_user_args():
		# (tests: the overcast sortie light, Weather.SKIES "overcast" with BETA CLARITY's low side sun (Weather._clarity), a
		# sky to reflect, no fill: the shots' second light, the Developer 2026-11-11 material detail round)
		var s: Array = Weather.SKIES["overcast"]
		var sky := ProceduralSkyMaterial.new()
		sky.sky_top_color = s[0]
		sky.sky_horizon_color = s[1]
		sky.ground_horizon_color = s[2]
		sky.ground_bottom_color = s[2]
		env.environment.background_mode = Environment.BG_SKY
		env.environment.sky = Sky.new()
		env.environment.sky.sky_material = sky
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = s[3]
		env.environment.ambient_light_energy = s[4]
		env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.environment.fog_light_color = s[8]
		sun.rotation_degrees = Vector3(-Weather.CLARITY_SUN.x, Weather.CLARITY_SUN.y, 0)
		sun.light_color = s[6]
		sun.light_energy = s[7]
		fill.visible = false


func _build_model() -> void:
	var liv := Pilots.livery() if Pilots.has_pilot() else Livery.normalize(Livery.DEFAULT)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--livery="):  # (a preset's name, or a livery code: Livery.pack's "rrggbb.rrggbb.rrggbb.P.DDDDDDD...")
			liv = Livery.unpack(a.substr(9)) if "." in a.substr(9) else Livery.preset(a.substr(9))
		if a.begins_with("--sweep="):  # (the gun pylons' layout, Livery "sweep": forward / overhead)
			liv = liv.duplicate(true)
			liv["sweep"] = a.substr(8)
			liv["sweep_free"] = true
		if a.begins_with("--shieldkind="):  # (which shield, Equipment "shields": with --gr=shield)
			liv = liv.duplicate(true)
			liv["shield_kind"] = a.substr(13)
		if a == "--jumpplain":  # (the Kagerou's plain jump units)
			liv = liv.duplicate(true)
			liv["jump"] = "plain"
		if a == "--grdecals=all":  # (every decal slot filled: checking a model's slots)
			liv = liv.duplicate(true)
			liv["decals"] = {"l_shoulder": "insignia", "r_shoulder": "number", "chest": "star", "back": "frog", "l_leg": "tally", "r_leg": "sakura", "jump": "hazard"}
	liv["rifle"] = WeaponMeshes.player_type()
	liv["pintle"] = Livery.PINTLE_DEFAULT  # (the generic loadout: the 87-P x2)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grpintle="):  # (--grshot art: the pylons' load by name, Livery.PINTLE_LOADS, e.g. empty = the sword only)
			liv = liv.duplicate(true)
			liv["pintle"] = a.substr(11)
		if a == "--grbare":  # (the bare machine: empty pylons, no decals)
			_pint_load = 1  # (the panel's pylons empty too: no gun on them)
			liv = liv.duplicate(true)
			liv["pintle"] = "empty"
			liv["decals"] = {}
	model = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--a10-guns="):  # (the A-10's rotaries' pitch, degrees: 0 forward, 180 behind)
			MechV3.set_a10_guns(model, float(a.substr(11)))
		if a.begins_with("--a10-yaw="):  # (their lateral swivel, degrees)
			for g: Node3D in model.style_state.get("a10_guns", []):
				g.rotation.y = deg_to_rad(float(a.substr(10)))
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.throttle = 0.0  # on its legs, the units idle
	model.thrust_dir = Vector3.ZERO
	model.grounded = true
	add_child(model)


## Everything the panel says, onto the model.
func _apply() -> void:
	_arm_guns = _hands != 1
	_sword = [0, 0, 1, 2, 0][_hands]
	var load: Array = PINT_LOADS[_pint_load]
	if bool(model.rig.get("no_pintles", false)):  # (a machine with no pylons, the F-4 for now: nothing on its back, whatever the panel says)
		load = ["off", "off"]
	if MechModel.is_v3(model.style):
		_pylon_weapons(load)
	else:
		model.pintles_out = _pintles_out
		model.no_pintles = load[0] == "off"
		for i in model.pintle_parts.size():
			var side_load: String = load[i]
			((model.pintle_parts[i] as Dictionary)["gun"] as Node3D).visible = side_load == "cannon"  # (the mast and yoke stay: the bare pintle)
	model.arms_up = 0.0
	model.hide_units = not _units_on
	model.set_unarmed(not _arm_guns)
	if MechModel.is_v3(model.style):
		MechV3.hold_sword(model, _sword > 0 and _arm_guns, _sword == 2)
	# (4: the right gun two-handed: the left one on its hip holster, the left hand under the barrel)
	model.holster_hand(0, _hands == 4, false)
	model.rifle_two_hand = _hands == 4 or model.gun_two_hand
	_skel_mi.visible = _skel
	_set_armour(_armour_on)
	for lb: Label3D in _skel_labels.values():
		lb.visible = _skel
	_refresh_ui()


# --- The panel ----------------------------------------------------------------------------------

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
	panel.offset_left = -250.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	ui.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	for b: Array in [
			["pylons", func(): _pint_load = (_pint_load + 1) % PINT_LOADS.size()],
			["out", func(): _pintles_out = not _pintles_out],
			["hands", func(): _hands = (_hands + 1) % 5],
			["units", func(): _units_on = not _units_on],
			["move", func(): _move = {"stand": "walk", "walk": "run", "run": "stand"}[_move]],
			["skel", func(): _skel = not _skel],
			["armour", func(): _armour_on = not _armour_on],
			["-", null],
			["front", func(): _view("front")],
			["side", func(): _view("side")],
			["rear", func(): _view("rear")],
			["quarter", func(): _view("quarter")],
			["ortho", func(): _ortho = not _ortho],
			["turn", func(): _turn = not _turn],
			["-", null],
			["menu", func(): _back()]]:
		if b[0] == "-":
			col.add_child(HSeparator.new())
			continue
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE  # (the keys stay the room's)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var f: Callable = b[1]
		btn.pressed.connect(func():
			f.call()
			if not _leaving:
				_apply()
				_place_cam())
		col.add_child(btn)
		_buttons[b[0]] = btn


func _refresh_ui() -> void:
	if _buttons.is_empty():
		return
	var ld: Array = PINT_LOADS[_pint_load]
	var t := {"pylons": "PYLONS: " + ("OFF" if ld[0] == "off" else ("%s / %s" % [String(ld[0]).to_upper(), String(ld[1]).to_upper()])),
		"out": "PYLONS: " + ("DEPLOYED" if _pintles_out else "STOWED"),
		"hands": "HANDS: " + ["RIFLES", "BARE HANDS", "TYPE-79 (RIGHT) + RIFLE", "TYPE-79 TWO-HANDED", "RIFLE TWO-HANDED"][_hands] + ("" if MechModel.is_v3(model.style) or _hands < 2 else " (V3 ONLY)"),
		"units": "JUMP UNITS: " + ("ON" if _units_on else "OFF"),
		"move": "MOVE: " + _move.to_upper(),
		"skel": "SKELETON: " + ("ON" if _skel else "OFF"),
		"armour": "ARMOUR: " + ("ON" if _armour_on else "OFF (FRAME ONLY)"),
		"front": "VIEW: FRONT  (1)", "side": "VIEW: SIDE  (2)", "rear": "VIEW: REAR  (3)", "quarter": "VIEW: 3/4  (4)",
		"ortho": "CAMERA: " + ("ORTHO" if _ortho else "PERSPECTIVE") + "  (O)",
		"turn": "TURNTABLE: " + ("ON" if _turn else "OFF") + "  (T)",
		"menu": "BACK TO MENU  (Esc)"}
	for k in t:
		(_buttons[k] as Button).text = t[k]


# --- Armour off: the frame underneath --------------------------------------------------------------

## A copy of the armour shader that throws away every pixel painted in the livery's armour colours
## (the upper and lower shades, their panel lines and any camo), so the dark frame, joints and
## fittings stay. Only the Grey Room's model uses it; the game's shader keeps no discard (its speed).
func _xray_material() -> ShaderMaterial:
	if _xray_mat:
		return _xray_mat
	var base: Shader = load("res://shaders/mech.gdshader")
	var code := base.code
	code = code.replace("instance uniform float low = 0.0;", "instance uniform float low = 0.0;\nuniform vec3 arm_a;\nuniform vec3 arm_b;")  # (not on the render_mode: PER-PIXEL LIGHTING, LitMode, has none there)
	code = code.replace("void fragment() {", """void fragment() {
	{
		if (kind > 0.25 && kind < 0.75) { discard; }  // camo: always armour
		for (int ai = 0; ai < 2; ai++) {
			vec3 a = ai == 0 ? arm_a : arm_b;
			float k = dot(paint, a) / max(dot(a, a), 1e-5);
			if (k > 0.4 && k < 1.12 && length(paint - a * k) < 0.07 * length(a * k) + 0.004) { discard; }
		}
	}""")
	var sh := Shader.new()
	sh.code = code
	_xray_mat = (MechModel.armour_material(null) as ShaderMaterial).duplicate() as ShaderMaterial
	_xray_mat.shader = sh
	var mats := Livery.materials(model.livery)
	var pa := MechModel._paint(mats["lt"])
	var pb := MechModel._paint(mats["lo"])
	_xray_mat.set_shader_parameter("arm_a", Vector3(pa.srgb_to_linear().r, pa.srgb_to_linear().g, pa.srgb_to_linear().b))
	_xray_mat.set_shader_parameter("arm_b", Vector3(pb.srgb_to_linear().r, pb.srgb_to_linear().g, pb.srgb_to_linear().b))
	return _xray_mat


var _armour_mis := {}  # MeshInstance3D -> its own armour material


func _set_armour(on: bool) -> void:
	if _armour_mis.is_empty():
		for c in model.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var m := mi.material_override as ShaderMaterial
			if m and MechModel.is_armour_shader(m.shader):
				_armour_mis[mi] = m
	if not on:
		var x := _xray_material()
		for mi: MeshInstance3D in _armour_mis:
			var own: ShaderMaterial = _armour_mis[mi]
			x.set_shader_parameter("pattern", own.get_shader_parameter("pattern"))
			x.set_shader_parameter("clean", own.get_shader_parameter("clean"))
			mi.material_override = x
	else:
		for mi: MeshInstance3D in _armour_mis:
			mi.material_override = _armour_mis[mi]


# --- The skeleton overlay -----------------------------------------------------------------------

func _build_skeleton() -> void:
	var m := model
	_skel_named[m.hips] = "HIPS"
	_skel_named[m.torso] = "WAIST"
	_skel_named[m.head] = "HEAD"
	for i in m.arms.size():
		var s := "L" if i == 0 else "R"
		_skel_named[m.arms[i]] = "SHOULDER " + s
		_skel_named[m.forearms[i]] = "ELBOW " + s
		_skel_named[m.rifles[i]] = "HAND " + s
	for i in m.legs.size():
		var s := "L" if i == 0 else "R"
		_skel_named[m.legs[i]] = "HIP " + s
		_skel_named[m.shins[i]] = "KNEE " + s
		_skel_named[m.feet[i]] = "ANKLE " + s
	for i in m.units.size():
		_skel_named[m.units[i]] = "JUMP UNIT " + ("L" if i == 0 else "R")
	_collect(m, _skel_joints)
	_skel_im = ImmediateMesh.new()
	_skel_mi = MeshInstance3D.new()
	_skel_mi.mesh = _skel_im
	_skel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.no_depth_test = true  # (drawn over the armour)
	lm.vertex_color_use_as_albedo = true
	lm.render_priority = 10
	_skel_mi.material_override = lm
	add_child(_skel_mi)
	for j: Node3D in _skel_named:
		var lb := Label3D.new()
		lb.text = String(_skel_named[j])
		lb.font_size = 40
		lb.pixel_size = 0.012
		lb.no_depth_test = true
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.modulate = Color(1.0, 0.92, 0.75)
		lb.outline_size = 10
		lb.render_priority = 11
		add_child(lb)
		_skel_labels[j] = lb


## Every Node3D in the rig that's a joint (not the meshes, particles, lights).
func _collect(n: Node, out: Array[Node3D]) -> void:
	for c in n.get_children():
		if c is Node3D and not (c is MeshInstance3D or c is GPUParticles3D or c is Light3D or c is Label3D or c is MultiMeshInstance3D):
			out.append(c)
			_collect(c, out)


func _draw_skeleton() -> void:
	_skel_im.clear_surfaces()
	_skel_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for j in _skel_joints:
		if not j.is_visible_in_tree() and not _skel_named.has(j):
			continue
		var named := _skel_named.has(j)
		var p := j.get_parent() as Node3D
		var a := j.global_position
		var c := Color(1.0, 0.6, 0.12) if named else Color(0.45, 0.85, 1.0, 0.8)
		if p != null and p != model:
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(p.global_position)
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a)
		var r := 0.45 if named else 0.18  # a cross at the joint
		for ax: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a - ax * r)
			_skel_im.surface_set_color(c)
			_skel_im.surface_add_vertex(a + ax * r)
	_skel_im.surface_end()
	for j: Node3D in _skel_labels:
		(_skel_labels[j] as Label3D).global_position = j.global_position + Vector3(0, 0.6, 0)


# --- V3's weapon pylons ----------------------------------------------------------------------------

## The weapons riding V3's pylons for the PYLONS load: on each slide, the game's pintle cannon (a copy of the
## model's own, its muzzle forward when deployed) or the Type-79 (its hilt forward, the blade back over the
## shoulder, edge up); "empty" the bare pylon, "off" no pylons.
func _pylon_weapons(load: Array) -> void:
	model.style_state["pylon_manual"] = true  # (the panel poses them: _pose_pylons)
	var pms: Array = model.style_state.get("v3_pint", [])
	if MechV3.jian(model):  # (the F-4's Jian pylons carry their own weapons, fitted by the model: the panel adding its own on
		# top put two guns on each side, the Developer 2026-11-11: "its showing 4 guns stowed on the back pintles". Only off / on here.)
		for pm: Dictionary in pms:
			(pm["base"] as Node3D).visible = load[0] != "off"
		return
	# The model's own stowed Type-79 (the right pylon's: SwordCqb draws it from there) is the right sword
	# load itself; for any other right load it's parked under a hidden holder (its visibility is the
	# model's every frame, MechModel._hands_state).
	var own = model.style_state.get("pylon_sword")
	if own != null and pms.size() > 1:
		var rslide: Node3D = pms[1]["slide"]
		var stash := rslide.get_node_or_null("sword_stash") as Node3D
		if stash == null:
			stash = Node3D.new()
			stash.name = "sword_stash"
			stash.visible = false
			rslide.add_child(stash)
		(own as Node3D).reparent(rslide if load[1] == "sword" else stash, false)
	var t87s := [null, null]  # (the Type-87s: MechV3.pose_t87 tucks and lays them, _pose_pylons)
	for i in pms.size():
		var pm: Dictionary = pms[i]
		var kind: String = load[i]
		(pm["base"] as Node3D).visible = kind != "off"
		if _pint_w[i] != null:
			(_pint_w[i] as Node).queue_free()
			_pint_w[i] = null
		var slide: Node3D = pm["slide"]
		if kind == "cannon":
			# (the 57 mm autocannon the game fits (Livery "ac57", MechV3.pylon_gun): the old pintle gun's model is
			# gone from here, the Developer 2026-10-20)
			var g57 := MechV3.pylon_gun("ac57", i == 0)
			slide.add_child(g57)
			_pint_w[i] = g57
			t87s[i] = g57
		elif kind == "t87":
			var g87 := MechV3.pylon_t87()
			slide.add_child(g87)
			_pint_w[i] = g87
			t87s[i] = g87
		elif kind == "sword" and i == 1 and own != null:
			pass  # (the model's own, above)
		elif kind == "sword":
			var sw := MeshInstance3D.new()
			sw.mesh = MechV3.sword()[0]
			sw.material_override = MechV3.sword()[1]  # (the baked texture)
			sw.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), MechV3.PINT_SEAT + Vector3(0, 0.3, -0.6))
			slide.add_child(sw)
			_pint_w[i] = sw

	if t87s[0] != null or t87s[1] != null:
		model.style_state["v3_t87"] = t87s
	else:
		model.style_state.erase("v3_t87")


## Animate the pylons toward the panel's state: up and over (0 .. 1), then a sword presented (1 .. 2).
func _pose_pylons(dt: float) -> void:
	var load: Array = PINT_LOADS[_pint_load]
	var want := 0.0
	if _pintles_out:
		want = 2.0 if "sword" in load else 1.0
	_pint_t = move_toward(_pint_t, want, dt * 0.8)
	for i in (model.style_state.get("v3_pint", []) as Array).size():
		var kind: String = load[i]
		var jaw: float = {"sword": 0.14, "t87": 0.22}.get(kind, 0.3)  # (t87: on its clamp block's sides; the 57 mm ("cannon") as the game: the default)
		var pres := clampf(_pint_t - 1.0, 0.0, 1.0) if kind == "sword" else 0.0
		MechV3.pose_pintle(model, i, clampf(_pint_t, 0.0, 1.0), pres, jaw)
		if kind == "t87" or kind == "cannon":
			MechV3.pose_t87(model, i, clampf(_pint_t, 0.0, 1.0), dt)


# --- Camera, movement, input --------------------------------------------------------------------

func _place_cam() -> void:
	var heading := _dyn_head if _dyn_kind != "" else model.rotation.y
	var dir := Basis(Vector3.UP, deg_to_rad(_yaw) + heading) * Basis(Vector3.RIGHT, -deg_to_rad(_pitch)) * Vector3(0, 0, -1)
	# (yaw 0: in front of the model, which faces -Z; the views stay the model's own as it walks)
	var at := model.position + Vector3(0, _look_y, 0)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if _ortho else Camera3D.PROJECTION_PERSPECTIVE
	cam.size = _dist * 0.62
	cam.look_at_from_position(at + dir * _dist, at)
	if _label:
		_label.text = "THE GREY ROOM   %s\ndrag: orbit   wheel: zoom   F9: reset" % model.style.to_upper()


func _process(dt: float) -> void:
	_t += dt
	if _kready:
		_kready_pose()
	if _quit > 0.0 and _t >= _quit:
		get_tree().quit()
	if _demo:
		_demo_step()
	if _fly:
		_fly_step()
	if _move != "stand":
		var v := PilotMech.run_speed if _move == "run" else PilotMech.walk_speed
		if MechModel.is_a10(model.style):
			v = PilotMech.TSA_RUN if _move == "run" else PilotMech.TSA_WALK
		_th += v * dt / CIRCLE
		model.position = Vector3(sin(_th), 0.0, cos(_th) - 1.0) * CIRCLE  # (starts at the centre, heading +X, then round)
		model.rotation.y = _th - PI * 0.5  # (facing along the circle: it faces -Z at 0)
		model.stride += v * dt / 7.0
	if _turn:
		_yaw = fmod(_yaw + 20.0 * dt, 360.0)
	if _fall != "" and _t > 1.0 and not model.fallen:
		model.fall_kind = "legs" if _fall == "legs" else "blow"
		model.fall_from = {"legs": Vector3(-6, 8, 0), "side": Vector3(-8, 0, 0), "front": Vector3(0, 0, 8), "back": Vector3(0, 0, -8)}.get(_fall, Vector3.ZERO)
		model.down_lethal = true
		model.fallen = true
	if _spin_rate != 0.0:  # (--grspin=<deg/s>: the machine turning on the spot, swinging back every 3 s, its feet stepping round: a turn's footwork)
		var sd := deg_to_rad(_spin_rate) * dt * (1.0 if fmod(_t, 6.0) < 3.0 else -1.0)
		model.rotation.y += sd
		model.stride += absf(sd) * (Allies.MECH_TURN_STEP if MechModel.is_a10(model.style) else PilotMech.TURN_STEP_M) / 7.0
	if MechModel.is_v3(model.style):
		if not _sword_driving:
			_pose_pylons(dt)
	_place_cam()
	if _skel:
		_draw_skeleton()


## --grdemo's script (seconds): 0-1.5 standing (3/4), 1.5-6 walking (side on), 6-10 running (side on),
## 10-13 stopping and settling into the tall stance, the camera swinging round to the front quarter.
func _demo_step() -> void:
	(_label.get_parent() as CanvasLayer).visible = false
	_dist = 40.0
	if MechModel.is_a10(model.style):
		_dist = 62.0
		_look_y = 12.0
	if _t < 1.5:
		_move = "stand"
		_yaw = 35.0
		_pitch = 6.0
	elif _t < 6.0:
		_move = "walk"
		_yaw = lerpf(35.0, 90.0, clampf((_t - 1.5) / 1.0, 0.0, 1.0))
		_pitch = 4.0
	elif _t < 10.0:
		_move = "run"
		_yaw = 90.0
	else:
		_move = "stand"
		_yaw = lerpf(90.0, 25.0, clampf((_t - 10.0) / 2.5, 0.0, 1.0))
		_pitch = 6.0


## --grfly's script (2 s a beat): hovering, pushing forward, back, left, right, a slow sweep right round, then down (the retro jets),
## then hovering again. The machine hangs in the air; only its commanded thrust changes (its units' gimbals, flames and retro jets).
const FLY_YAW := 215.0  # (the camera behind it, off its right quarter, swinging a little)
const FLY_BEATS := [Vector3(0, 1, 0), Vector3(0, 0.35, -1), Vector3(0, 0.35, 1), Vector3(-1, 0.35, 0), Vector3(1, 0.35, 0), Vector3.ZERO, Vector3(0, -1, 0), Vector3(0, 1, 0)]
func _fly_step() -> void:
	(_label.get_parent() as CanvasLayer).visible = false
	_dist = 44.0
	_look_y = 9.0
	_pitch = 4.0
	_yaw = FLY_YAW + 30.0 * sin(_t * 0.35)
	model.position.y = 12.0
	model.grounded = false
	model.throttle = 1.0
	var k := mini(int(_t / 2.0), FLY_BEATS.size() - 1)
	var want: Vector3 = FLY_BEATS[k]
	if want == Vector3.ZERO:  # (the sweep: the push going right round, level)
		var a := (_t - k * 2.0) * PI
		want = Vector3(sin(a), 0.35, -cos(a))
	model.thrust_dir = model.thrust_dir.lerp(want.normalized(), 0.12)


func _unhandled_input(e: InputEvent) -> void:
	if _leaving or _shots != "":
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(_dist * 0.9, 8.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(_dist * 1.1, 110.0)
	elif e is InputEventMouseMotion and _drag:
		var mm := e as InputEventMouseMotion
		_yaw = fmod(_yaw - mm.relative.x * 0.3, 360.0)
		_pitch = clampf(_pitch + mm.relative.y * 0.2, -10.0, 80.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1: _view("front")
			KEY_2: _view("side")
			KEY_3: _view("rear")
			KEY_4: _view("quarter")
			KEY_O: _ortho = not _ortho
			KEY_T: _turn = not _turn
			KEY_F9:
				_leaving = true
				get_tree().reload_current_scene.call_deferred()
				return
			KEY_ESCAPE:
				_back()
				return
		_refresh_ui()


func _view(v: String) -> void:
	_yaw = float(v.substr(1)) if v.begins_with("y") and v.substr(1).is_valid_float() else VIEWS[v]  # (y<deg>: any yaw, --grviews=)
	_pitch = 0.0 if v != "quarter" else 6.0
	if not is_nan(_shot_pitch):
		_pitch = _shot_pitch
	_turn = false


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	LogBatch.out("GREY ROOM: back to the menu")
	DebugScenes.clear()
	DebugScenes.menu_page = false  # (the main menu's DEVELOPER PLAYGROUND: straight back to the main menu)
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


## --grshot: one perspective shot as the arguments set the camera, then quit.
func _single_shot() -> void:
	_ortho = false
	_dist = _shot_dist
	_yaw = _shot_yaw
	_pitch = _shot_pitch
	cam.fov = _shot_fov
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--grhands="):  # (0 rifles, 1 bare, 2 Type-79 + rifle, 3 Type-79 two-handed, 4 one rifle two-handed)
			_hands = int(a.substr(10))
	_apply()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--graim="):  # (where the arms point: pitch, yaw in degrees; down low for a carry)
			var av := a.substr(8).split(",")
			model.aim = Vector2(deg_to_rad(float(av[0])), deg_to_rad(float(av[1]) if av.size() > 1 else 0.0))
	for i in 150:
		await get_tree().process_frame
	_place_cam()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_one_shot)
	LogBatch.out("GREY ROOM SHOT: %s" % _one_shot)
	get_tree().quit()


## --shots: front / side / rear, orthographic, each cannon state (or as --gr= set the panel), then quit.
func _take_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	_ortho = true
	_dist = _shot_dist
	var states: Array = [["none", true, false], ["stowed", true, false], ["deployed", true, true]]
	var load0 := _pint_load
	for st: Array in states:
		var c: String = st[0]
		_pintles_out = st[2]
		_pint_load = 5 if c == "none" else load0  # ("none": nothing on the pylons, V3's included: they ignored it and showed the panel's load)
		_apply()
		if "--gronly=shield" in OS.get_cmdline_user_args():  # (just the Type-92 and its fist: both faces in the game's shader)
			var sh_n: Node3D = model.style_state.get("v3_shield")
			var sf_n: Node3D = model.style_state.get("v3_shield_fist")
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mi.visible = sh_n.is_ancestor_of(mi) or sf_n.is_ancestor_of(mi)
		if not MechModel.is_v3(model.style):
			model.no_pintles = c == "none"  # (no pintles at all; MechModel sets their visibility every frame)
		else:
			_pint_t = (2.0 if "sword" in PINT_LOADS[_pint_load] else 1.0) if _pintles_out else 0.0  # (no tween in the shots)
		for i in 150:  # (the cannons' deploy servo takes a couple of seconds)
			await get_tree().process_frame
		for v: String in _shot_views:
			_view(v)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%s_%s.png" % [_shots, model.style, v, c]
			get_viewport().get_texture().get_image().save_png(path)
			LogBatch.out("GREY ROOM SHOT: %s" % path)
	if not MechModel.is_v3(model.style):
		model.no_pintles = false
	get_tree().quit()


## --swordmoves=<dir> (with --shots=<anything> so the panel hides): the Type-79's moves (SwordMoves),
## held two-handed, each posed at its key moments and shot from the front quarter and the side:
## <dir>/<move>_<u>_<view>.png, then quits.
var _sword_dir := ""
const SWORD_SHOTS := [["rest", "", 0, 1.0], ["draw", "draw", 0, 0.45], ["slash0_windup", "slash", 0, 0.27], ["slash0_cut", "slash", 0, 0.42],
	["slash0_follow", "slash", 0, 0.56], ["slash1_windup", "slash", 1, 0.27], ["slash1_follow", "slash", 1, 0.56],
	["slash2_windup", "slash", 2, 0.27], ["slash2_follow", "slash", 2, 0.56], ["parry", "parry", 0, 0.38], ["guard", "guard", 0, 1.0],
	["arc_left", "arc", 1, 1.0], ["aim_low_cut", "slash", 0, 0.56], ["noe_brace", "", 0, 1.0]]


func _sword_moves() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	_hands = 3  # (the Type-79 two-handed)
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "off":
			_pint_load = k
	_units_on = false
	_apply()
	_ortho = false
	_dist = 46.0
	_look_y = 9.0
	for i in 30:
		await get_tree().process_frame
	for sh: Array in SWORD_SHOTS:
		var nm: String = sh[0]
		model.aim = Vector2(deg_to_rad(-30.0), 0.0) if nm == "aim_low_cut" else Vector2.ZERO
		model.stance = 1.0 if nm == "noe_brace" else 0.0
		model.sword_act = sh[1]
		model.sword_var = sh[2]
		model.sword_seq = (model.sword_seq + 1) % 8
		model.sword_u = sh[3]
		for i in 20:
			await get_tree().process_frame
		for v: Array in [["quarter", 35.0, 8.0], ["side", 90.0, 4.0], ["front", 0.0, 4.0]]:
			_yaw = v[1]
			_pitch = v[2]
			_place_cam()
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%s.png" % [_sword_dir, nm, v[0]]
			get_viewport().get_texture().get_image().save_png(path)
	LogBatch.out("GREY ROOM SWORD MOVES: %s" % _sword_dir)
	get_tree().quit()


## --grknife: the Type-65 drawn into the left hand, the left rifle holstered, the right kept, the arm, blade and chest as
## CqbKnife's guard holds them (the ready pose, the legs MechModel "v3_knife"), every frame before the model poses.
var _kready := false


func _kready_pose() -> void:
	if model == null or not MechModel.is_v3(model.style):
		return
	var fl := Vector3(-1, 1, 1)  # (the left hand's: CqbKnife's guard mirrored)
	if model.knife_hand != 0:
		model.holster_hand(0, true, false)
		MechV3.hold_knife(model, 0)
	model.punch_w[0] = 1.0
	model.punch_palm[0] = MechModel._sx(model.rig["arm"], -1.0) + CqbKnife.GUARD_OFF * fl
	model.knife_dir = CqbKnife.GUARD_AIM * fl
	model.punch_twist = -deg_to_rad(CqbKnife.GUARD_TWIST)


## --knifedraw=<dir> (with --shots=x; --fixed-fps 30): the Kagerou's forearm knife drawn into the right hand
## (MechV3.pose_sheathes: the wrist turns, the knife ejects into the palm, the wrist turns back), held, then
## put back; bare hands; a frame each <dir>/f_<n>.png.
var _kdraw_dir := ""


func _kdraw_anim() -> void:
	DirAccess.make_dir_recursive_absolute(_kdraw_dir)
	_hands = 1
	_apply()
	_ortho = false
	_dist = 13.0
	_look_y = 10.0
	_yaw = 285.0  # (the right arm's side)
	_pitch = 4.0
	for i in 20:
		await get_tree().process_frame
	var keys := [[0.0, 0.0], [0.4, 0.0], [1.6, 1.0], [2.6, 1.0], [3.8, 0.0], [4.2, 0.0]]
	var n := 0
	var tt := 0.0
	while tt <= 4.2:
		var k := 0
		while k < keys.size() - 2 and tt > float(keys[k + 1][0]):
			k += 1
		var a: Array = keys[k]
		var b: Array = keys[k + 1]
		var u := clampf((tt - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
		model.style_state["knife_draw"] = [1, lerpf(float(a[1]), float(b[1]), u)]
		_place_cam()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [_kdraw_dir, n])
		n += 1
		tt += 1.0 / 30.0
	LogBatch.out("GREY ROOM KNIFE DRAW: %d frames in %s" % [n, _kdraw_dir])
	get_tree().quit()


## --shieldanim=<dir> (with --shots=x; --fixed-fps 30): the Kagerou with the Type-92 (the right rifle): the
## block raised, held, the shield knocked aside (the poise broken), recovering, the block again, lowered; a
## frame each <dir>/f_<n>.png, the camera at the front quarter.
var _shield_dir := ""


func _shield_anim() -> void:
	DirAccess.make_dir_recursive_absolute(_shield_dir)
	MechV3.set_shield(model, true)
	_ortho = false
	_dist = 40.0
	_look_y = 9.0
	_yaw = 25.0
	_pitch = 6.0
	for i in 20:
		await get_tree().process_frame
	var ev := [[0.5, "block"], [2.0, "break"], [2.4, "recover"], [4.6, "block"], [5.8, "lower"], [6.8, "end"]]
	var k := 0
	var t := 0.0
	var n := 0
	while true:
		while k < ev.size() and t >= float(ev[k][0]):
			match String(ev[k][1]):
				"block":
					model.shield_block = true
				"break":
					model.shield_broken = true
				"recover":
					model.shield_broken = false
					model.shield_block = false
				"lower":
					model.shield_block = false
			k += 1
		if k >= ev.size():
			break
		_place_cam()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [_shield_dir, n])
		n += 1
		t += 1.0 / 30.0
	LogBatch.out("GREY ROOM SHIELD CLIP: %d frames in %s" % [n, _shield_dir])
	get_tree().quit()


## --swordanim=<dir> (with --shots=x; run with --fixed-fps 30 so every frame is 1/30 s): the Type-79's
## whole set played through as the game would, a frame each <dir>/f_<n>.png (ffmpeg makes the clip): the
## rifles to the hip holsters, the sword drawn from its pylon, the three-cut chain, a parry into the guard
## held and let go, the pivot's arc and the spin's whirlwind (the machine turned, the camera held), the
## chain again walking and running, the sword back onto its pylon and the rifles back in hand.
var _sword_clip := false
const SWORD_EVENTS := [[0.6, "holster"], [1.5, "draw"], [3.4, "slash"], [3.75, "slash"], [4.1, "slash"], [5.2, "parry"],
	[5.65, "guard"], [6.5, "rest"], [7.0, "arc"], [8.0, "whirl"], [9.2, "walk"], [9.7, "slash"], [10.05, "slash"],
	[10.4, "slash"], [11.4, "run"], [11.8, "slash"], [12.15, "slash"], [13.2, "stand"], [13.8, "sheathe"], [15.5, "rifles"], [16.6, "end"]]


func _sword_anim() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	_hands = 0
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "empty":
			_pint_load = k
	_units_on = true
	_apply()
	model.style_state["pylon_manual"] = false  # (the model poses its own pylons: the sword's draws it)
	_sword_driving = true
	_ortho = false
	_dist = 50.0
	_look_y = 8.5
	_yaw = 40.0
	_pitch = 8.0
	for i in 20:
		await get_tree().process_frame
	var dt := 1.0 / 30.0
	var t := 0.0
	var n := 0
	var ev := 0
	var len := 0.3
	var nxt := 0
	var turn := 0.0  # the arc / whirl's turn (rad) still to make, and its length
	var turn_len := 0.0
	var turn_t := -1.0
	var yaw_base := 0.0
	while true:
		while ev < SWORD_EVENTS.size() and t >= float(SWORD_EVENTS[ev][0]):
			var e: String = SWORD_EVENTS[ev][1]
			ev += 1
			match e:
				"holster":
					model.holster(true)
				"rifles":
					model.holster(false)
				"draw":
					MechV3.hold_sword(model, true, true)
					len = _sw_go("draw", 0, SwordMoves.DRAW_LEN)
				"sheathe":
					len = _sw_go("sheathe", 0, SwordMoves.SHEATHE_LEN)
				"slash":
					len = _sw_go("slash", nxt, SwordMoves.SLASH_LEN)
					nxt = (nxt + 1) % 3
				"parry":
					len = _sw_go("parry", 0, SwordMoves.PARRY_LEN)
				"guard":
					len = _sw_go("guard", 0, 0.2)
				"rest":
					len = _sw_go("", 0, SwordMoves.RETURN_LEN)
					nxt = 0
				"arc", "whirl":
					turn_len = 0.55 if e == "arc" else 0.85
					turn = PI if e == "arc" else TAU
					turn_t = 0.0
					len = _sw_go("arc", 1 if e == "arc" else 2, turn_len)
				"walk", "run":
					_move = e
					nxt = 0
				"stand":
					_move = "stand"
					model.position = Vector3.ZERO
					model.rotation.y = 0.0
		if ev >= SWORD_EVENTS.size():
			break
		# the move's progress (a chained cut hands on at its follow-through, as SwordCqb does)
		if model.sword_act == "guard":
			model.sword_u = minf(model.sword_u + dt / len, 1.0)
		elif model.sword_act != "":
			model.sword_u = minf(model.sword_u + dt / len, 1.0)
			if model.sword_u >= 1.0:
				if model.sword_act == "sheathe":
					MechV3.hold_sword(model, false)
				_sw_go("", 0, SwordMoves.RETURN_LEN)
				len = SwordMoves.RETURN_LEN
		else:
			model.sword_u = minf(model.sword_u + dt / len, 1.0)
		if turn_t >= 0.0:
			turn_t += dt
			var k := smoothstep(0.0, 1.0, clampf(turn_t / turn_len, 0.0, 1.0))
			model.rotation.y = yaw_base + turn * k
			if turn_t >= turn_len:
				turn_t = -1.0
				yaw_base = fmod(yaw_base + turn, TAU)
		var behind := (t > 1.4 and t < 3.0) or (t > 13.7 and t < 15.3)  # (the draw and the sheathe: from behind the right shoulder, the pylon in view)
		_yaw = (150.0 if behind else 40.0) - rad_to_deg(model.rotation.y) if _move == "stand" else 75.0  # (the camera held still in the world; walking: alongside)
		_place_cam()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [_sword_dir, n])
		n += 1
		t += dt
	LogBatch.out("GREY ROOM SWORD CLIP: %d frames in %s" % [n, _sword_dir])
	get_tree().quit()


var _sword_driving := false


func _sw_go(act: String, v: int, length: float) -> float:
	model.sword_act = act
	model.sword_var = v
	model.sword_seq = (model.sword_seq + 1) % 8
	model.sword_u = 0.0
	return length


## --swordstow=<dir> (with --shots=x): the Type-79 on its pylon as it's carried (raised off the back:
## SwordMoves.STOW_RAISE), the rifles in hand, from the side, the rear and the rear quarter.
var _sword_stow_on := false


func _sword_stow() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	_hands = 0
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "empty":
			_pint_load = k
	_apply()
	model.style_state["pylon_manual"] = false
	_sword_driving = true
	_ortho = true
	_dist = 40.0
	_look_y = 9.0
	for i in 40:
		await get_tree().process_frame
	for v: Array in [["side", 90.0], ["side_l", -90.0], ["rear", 180.0], ["rear_q", 135.0]]:
		_yaw = v[1]
		_pitch = 4.0
		_place_cam()
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/stow_%s.png" % [_sword_dir, v[0]])
	LogBatch.out("GREY ROOM SWORD STOW: %s" % _sword_dir)
	get_tree().quit()


## --swordsizes=<dir> (with --shots=x): the Type-79 at each SWORD_SIZES scale (MechV3.set_sword_scale):
## in the middle guard (side and front quarter) and stowed on its pylon (side, rear quarter).
var _sword_sizes_on := false
const SWORD_SIZES := [1.0, 1.25, 1.5, 1.7]


func _sword_sizes() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "empty":
			_pint_load = k
	_hands = 0
	_apply()
	model.style_state["pylon_manual"] = false
	_sword_driving = true
	_ortho = true
	_dist = 66.0
	_look_y = 10.5
	for sc: float in SWORD_SIZES:
		MechV3.set_sword_scale(model, sc)
		for held in [true, false]:
			MechV3.hold_sword(model, held, true)
			model.holster(held, false)
			model.sword_act = ""
			model.sword_u = 1.0
			for i in 30:
				await get_tree().process_frame
			for v: Array in ([["guard_side", 90.0], ["guard_q", 35.0]] if held else [["stowed_side", 90.0], ["stowed_rq", 140.0]]):
				_yaw = v[1]
				_pitch = 2.0
				_place_cam()
				for i in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/size_%03d_%s.png" % [_sword_dir, roundi(sc * 100.0), v[0]])
	LogBatch.out("GREY ROOM SWORD SIZES: %s" % _sword_dir)
	get_tree().quit()


## --swordaim=<dir> (with --shots=x): the two-handed guard with the blade cursor aimed low (-50), level and
## high (+40) (SwordMoves.height / follow), from the front quarter (where the Developer saw it clip), the
## side and close in on the hands.
var _sword_aims_on := false


func _sword_aims() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "empty":
			_pint_load = k
	_hands = 0
	_apply()
	model.style_state["pylon_manual"] = false
	_sword_driving = true
	MechV3.hold_sword(model, true, true)
	model.holster(true, false)
	model.sword_act = ""
	model.sword_u = 1.0
	_ortho = false
	for a: float in [-50.0, 0.0, 40.0]:
		model.aim = Vector2(deg_to_rad(a), 0.0)
		for i in 45:
			await get_tree().process_frame
		for v: Array in [["q", -35.0, 6.0, 46.0, 9.0], ["side", 90.0, 4.0, 46.0, 9.0], ["hands", -30.0, 4.0, 20.0, 10.5]]:
			_yaw = v[1]
			_pitch = v[2]
			_dist = v[3]
			_look_y = v[4]
			_place_cam()
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/aim_%+03d_%s.png" % [_sword_dir, roundi(a), v[0]])
	LogBatch.out("GREY ROOM SWORD AIMS: %s" % _sword_dir)
	get_tree().quit()


## --swordcuts=<dir> (with --shots=x, --fixed-fps 30): the cut by the cursor's place (SwordMoves.slash_keys:
## centred a chop, off to a side tipping toward a level sweep): for each cursor yaw, LMB held (ready) then
## let go, frames from the front: <dir>/cut_<yaw>_<n>.png.
var _sword_cuts_on := false


func _sword_cuts() -> void:
	DirAccess.make_dir_recursive_absolute(_sword_dir)
	for k in PINT_LOADS.size():
		if (PINT_LOADS[k] as Array)[0] == "empty":
			_pint_load = k
	_hands = 0
	_apply()
	model.style_state["pylon_manual"] = false
	_sword_driving = true
	MechV3.hold_sword(model, true, true)
	model.holster(true, false)
	_ortho = false
	_dist = 52.0
	_look_y = 9.0
	_yaw = 0.0
	_pitch = 4.0
	for y: float in [0.0, -30.0, -60.0, 30.0]:
		model.aim = Vector2(deg_to_rad(-15.0), deg_to_rad(y))
		_sw_go("", 0, 0.3)
		model.sword_u = 1.0
		for i in 20:
			await get_tree().process_frame
		var n := 0
		for ph in [["ready", 0.22, 8], ["slash", SwordMoves.SLASH_LEN, 14]]:
			_sw_go(ph[0], 0, ph[1])
			if ph[0] == "slash":
				model.sword_u = SwordMoves.SLASH_HOLD
			for f in int(ph[2]):
				model.sword_u = minf(model.sword_u + (1.0 / 30.0) / float(ph[1]), 1.0)
				_place_cam()
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/cut_%+03d_%02d.png" % [_sword_dir, roundi(y), n])
				n += 1
	LogBatch.out("GREY ROOM SWORD CUTS: %s" % _sword_dir)
	get_tree().quit()



## --grdyn=<skim|dash|chain> --grclip=<dir> (with --shots=x; --fixed-fps 30): the boost moves as the game drives the model, played
## as a clip, a frame each <dir>/f_<n>.png (DynPose's before / after: run with --dynpose=off and without). The pilot's side
## is stood in for here: the Forefront hard burn's speed (PilotMech FF_HB_*), its drawn lean (PilotMech._ff_lean_step) and burn,
## the thrust as PilotMech._hd_tl, the lean about main.gd's pivot. skim: on the ground, Shift up to SKIM_SPEED, a turn, a brake.
## dash: forward, right, back, apart. chain: forward, left, right, back, each cut off by the next.
var _dyn_kind := ""
var _dyn_dir := ""
var _dyn_head := 0.0


func _dyn_clip() -> void:
	DirAccess.make_dir_recursive_absolute(_dyn_dir)
	for c in Game.get_children():
		if c is CanvasLayer and c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("fps_counter.gd"):
			(c as CanvasLayer).visible = false  # (the FPS readout off the frames)
	_ortho = false
	_dist = 36.0
	_look_y = 10.5
	_pitch = 4.0
	cam.fov = 40.0
	var dt := 1.0 / 30.0
	var pos := Vector3.ZERO
	var hv := Vector3.ZERO  # the flat velocity
	var lean := Vector2.ZERO  # PilotMech.ff_lean
	var burn := 0.0
	var air := _dyn_kind != "skim"
	var alt := 7.0
	# the script: [start s, kind, way (local: x right, y forward), view yaw]
	var beats: Array = []
	var dur := 0.0
	match _dyn_kind:
		"dash":
			beats = [[0.6, "d", Vector2(0, 1), 90.0], [3.4, "d", Vector2(1, 0), 0.0], [6.2, "d", Vector2(0, -1), 90.0]]
			dur = 9.0
		"chain":
			beats = [[0.6, "d", Vector2(0, 1), 35.0], [0.95, "d", Vector2(-1, 0), 35.0], [1.3, "d", Vector2(1, 0), 35.0], [1.65, "d", Vector2(0, -1), 35.0]]
			dur = 4.0
		_:
			dur = 7.5
	if air:
		pos.y = alt
	var n := 0
	var t := 0.0
	var bi := -1
	var dash_dir := Vector3.ZERO
	var top_t := -1.0
	var dash_t := 0.0
	_yaw = 120.0 if not air else (beats[0][3] as float)
	for i in 30:  # settle the pose first, hovering / skimming at rest
		_dyn_drive(pos, 0.0, lean, Vector3(0, 1, 0), 0.55 if air else 1.0, 0.0, air)
		await get_tree().process_frame
	while t < dur:
		var acc := Vector3.ZERO
		var thr := Vector3(0, 1, 0)
		var throttle := 0.55 if air else 1.0
		if air:
			if bi + 1 < beats.size() and t >= float(beats[bi + 1][0]):
				bi += 1
				var w: Vector2 = beats[bi][2]
				dash_dir = Basis(Vector3.UP, _dyn_head) * Vector3(w.x, 0.0, -w.y)
				top_t = -1.0
				dash_t = 0.0
				_yaw = beats[bi][3]
			var burning := dash_dir != Vector3.ZERO
			if burning:
				dash_t += dt
				var want := dash_dir * PilotMech.FF_HB_V
				var nv := hv + (want - hv).limit_length(PilotMech.FF_HB_A * dt)
				acc = (nv - hv) / dt
				hv = nv
				if top_t < 0.0 and (want - hv).length() < 1.0:
					top_t = 0.0
				if top_t >= 0.0:
					top_t += dt
				burn = 1.0
				throttle = 1.3
				var lb := Basis(Vector3.UP, _dyn_head).inverse() * dash_dir
				thr = Vector3(lb.x * 1.6, 0.35, lb.z * 1.6)
				if top_t >= PilotMech.FF_HB_HOLD or dash_t >= PilotMech.FF_HB_MAX:
					dash_dir = Vector3.ZERO
			else:
				burn = move_toward(burn, 0.0, dt * 2.5)
				var s := hv.length()
				if s > 0.01:
					var dv := minf((PilotMech.FF_COAST_A + PilotMech.FF_COAST_K * s) * dt, s)
					acc = -hv / s * dv / dt
					hv -= hv / s * dv
			# the drawn lean (PilotMech._ff_lean_step, up on the units)
			var la := Basis(Vector3.UP, _dyn_head).inverse() * acc
			var lv := Basis(Vector3.UP, _dyn_head).inverse() * hv
			var fa := clampf(-la.z / PilotMech.HOVER_BOOST_ACCEL, -1.0, 1.0)
			var sa := clampf(la.x / PilotMech.HOVER_BOOST_ACCEL, -1.0, 1.0)
			var b := clampf(burn, 0.0, 1.0)
			var gk := lerpf(PilotMech.FF_LOW_K, 1.0, smoothstep(PilotMech.FF_LOW_AGL.x, PilotMech.FF_LOW_AGL.y, alt))
			var pf := lerpf(PilotMech.FF_PITCH_FWD * gk, PilotMech.FF_BURN_PITCH_FWD, b)
			var pb := lerpf(PilotMech.FF_PITCH_BACK * gk, PilotMech.FF_BURN_PITCH_BACK, b)
			var rl := lerpf(PilotMech.FF_ROLL * gk, PilotMech.FF_BURN_ROLL, b)
			var p_deg := (pf * fa if fa > 0.0 else pb * fa) + PilotMech.FF_SPEED_PITCH * gk * clampf(-lv.z / PilotMech.HOVER_TOP, -1.0, 1.0)
			var r_deg := rl * sa + PilotMech.FF_SPEED_ROLL * gk * clampf(lv.x / PilotMech.HOVER_TOP, -1.0, 1.0)
			var lw := Vector2(-deg_to_rad(clampf(p_deg, -pb, pf)), -deg_to_rad(clampf(r_deg, -rl, rl)))
			lean = lean.lerp(lw, 1.0 - exp(-PilotMech.FF_LEAN_RATE * dt))
		else:
			# the skim: 0.4 s at rest, Shift up to SKIM_SPEED, held, a left turn, straight, let go to a brake
			var fwd := Basis(Vector3.UP, _dyn_head) * Vector3.FORWARD
			var top := PilotMech.SKIM_SPEED
			if t < 0.4:
				pass
			elif t < 6.2:
				var s := hv.length()
				var ns := move_toward(s, top, PilotMech.SKIM_ACCEL * dt)
				if t >= 2.0 and t < 4.4:
					_dyn_head += 0.9 * dt  # (a left turn, 0.9 rad/s)
					fwd = Basis(Vector3.UP, _dyn_head) * Vector3.FORWARD
				acc = (fwd * ns - hv) / dt
				hv = fwd * ns
				thr = Vector3(0, 0.35, -1.6)
			else:
				var s := hv.length()
				var ns := move_toward(s, 0.0, PilotMech.HOVER_BRAKE * dt)
				acc = (fwd * ns - hv) / dt
				hv = fwd * ns
				thr = Vector3(0, 0.35, 1.0)
				throttle = 1.0 if ns > 2.0 else 0.0
		pos += hv * dt
		_dyn_drive(pos, 0.0, lean, thr, throttle, burn, air)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [_dyn_dir, n])
		n += 1
		t += dt
	LogBatch.out("GREY ROOM DYN CLIP %s: %d frames in %s (dynpose %s)" % [_dyn_kind, n, _dyn_dir, DynPose.on()])
	get_tree().quit()


func _dyn_drive(pos: Vector3, _unused: float, lean: Vector2, thr: Vector3, throttle: float, burn: float, air: bool) -> void:
	var rb := Basis(Vector3.UP, _dyn_head)
	model.grounded = not air
	model.throttle = throttle
	model.thrust_dir = thr
	model.burn_k = burn
	model.lean_comp = Basis.IDENTITY
	model.position = pos
	model.basis = rb
	if lean.length_squared() > 0.00001:  # (main.gd's: about the chest)
		model.lean_comp = Basis.from_euler(Vector3(lean.x, 0.0, lean.y))
		var lb := rb * model.lean_comp
		model.position += rb * MainState_FF_PIVOT - lb * MainState_FF_PIVOT
		model.basis = lb
	_place_cam()


const MainState_FF_PIVOT := Vector3(0, 8, 0)  # (main_state.gd FF_LEAN_PIVOT)
