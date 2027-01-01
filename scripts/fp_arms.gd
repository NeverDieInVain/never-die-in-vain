class_name FpArms
extends Node3D
## The mech's own arms and guns as the head sensor sees them. Each arm comes in from the lower
## outside edge of the view, holding a rifle. The shoulder pintle autocannons (the same build as
## MechModel's) sit folded away out of view behind the shoulders; selecting them (T) swings them
## up, over and forward on their masts into the top corners of the view, barrels run out, while
## the rifles drop a little. Placed every frame on the sensor, with recoil, barrel heat, sway and
## lost limbs.

## The cockpit's own forearms (the Developer 2026-10-15: the arms looked insanely bulky from the seat):
## tools/blender/fp_forearm.py's streamlined forearm (tapered, chamfered, a navy plate on top; about half
## the old box's section at the wrist) in place of the boxes, the upper arms not drawn at all (behind and
## beside the sensor, they only ever showed as a slab in a corner). false: the old boxes.
const SLIM := true
## (2026-11-14 the generic box arms, tools/blender/fp_box_arms.py; the old: assets/tsf/fp/fp_forearm.glb) The white part's scale, the
## Developer's pick from fp_box_arms.py's KS: ARM_K percent; --fp-arm-k=<pct> for the comparison shots.
const ARM_K := 180  # (the Developer 2026-11-14: "180% try that")
static var SLIM_GLB := "res://assets/tsf/fp/box/fp_forearm_k%d.glb" % _arm_k()
static var UPPER_GLB := "res://assets/tsf/fp/box/fp_upperarm_k%d.glb" % _arm_k()


static func _arm_k() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fp-arm-k="):
			return int(a.get_slice("=", 1))
	return ARM_K
const SLIM_LEN := 5.8
## THE COCKPIT POSER'S TUNE (the Developer 2026-11-14: "a new poser called Cockpit poser"): first-person only offsets on top of the
## placement below, per state of each hand and per weapon, sensor space; data/fp_pose_tune.json, written by the COCKPIT POSER
## (scripts/cockpit_poser.gd). Never read from the machine or the Pose Lab (FP stays its own: memory fp-independent-of-tsf).
## {state: {"l": {"hand": [x,y,z], "rot": [deg x,y,z], "elbow": [..], "shoulder": [..]}, "r": {..}, "weapon": {"pos": [..], "rot": [..]}}}
## Hand states (state_key): gun, gun_2h, gun_support, fist, punch, knife, sword1h, sword2h, sword_noe, dual_sword, grab, pylon_reach,
## shield, shield_block; weapon states: sword1h, sword2h, sword_noe, dual_sword, shield, shield_block, pylons. --fp-tune-off: none.
const TUNE_PATH := "res://data/fp_pose_tune.json"
static var TUNE := {}
static var tune_on := not ("--fp-tune-off" in OS.get_cmdline_user_args())
static var _tune_loaded := false
var state_key: Array[String] = ["", ""]  # (this frame's hand states, for the poser)
var weapon_key := ""  # (the weapon state shown: the sword's, the shield's)
## Each hand's frame this frame (its gun's basis, the poser's turn on it): the poser's WRIST offset is kept in it.
var wrist_basis: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var dbg_pts: Array = [{}, {}]  # (sensor space per arm: "s", "e", "h", "w" as drawn; the poser's markers)
var _placed: Array = [[], []]  # (the hand's nodes placed this frame: the tune's turn goes on them)
## SPECTATING (scripts/spectate.gd, NDIV-37): a second set dressed in the watched pilot's kit, its hand guns' type (`rifle_type`, set
## before it's added; "": this game's own pilot's, WeaponMeshes.player_type), and run off that machine (`watch`: its model) in place
## of this game's Weapons: its pylons out or in, its reloads, its guns' heat; the hand guns held straight ahead (no aim point of ours).
## Placement stays this script's own (memory fp-independent-of-tsf): only what's held comes from the machine.
var watch: MechModel = null
var rifle_type := ""
var rifle_type_l := ""  # (the left's, when that machine's left hand carries a gun of its own kind: A GUN EACH HAND, list item 40)


## Hand i's gun (0 left, 1 right: each hand its own, Livery.gun_of).
func _rtype(i := 1) -> String:
	if rifle_type != "":
		return rifle_type_l if i == 0 and rifle_type_l != "" else rifle_type
	return WeaponMeshes.player_type(i)


static func tune_load() -> void:
	_tune_loaded = true
	TUNE = {}
	if FileAccess.file_exists(TUNE_PATH):
		var d = Mods.read_json(TUNE_PATH)
		if d is Dictionary:
			TUNE = d


static func tune_save() -> void:
	var f := FileAccess.open(TUNE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(TUNE, "  ", true))
		f.close()


static func tune_vec(state: String, part: String, key: String) -> Vector3:
	if not _tune_loaded:
		tune_load()
	if not tune_on:
		return Vector3.ZERO
	var a = (TUNE.get(state, {}) as Dictionary).get(part, {}).get(key, null)
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and (a as Array).size() == 3 else Vector3.ZERO


static func tune_set(state: String, part: String, key: String, v: Vector3) -> void:
	if not TUNE.has(state):
		TUNE[state] = {}
	if not (TUNE[state] as Dictionary).has(part):
		TUNE[state][part] = {}
	if v.length() < 0.0005:
		(TUNE[state][part] as Dictionary).erase(key)
	else:
		TUNE[state][part][key] = [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


## A weapon's offset (pos, rot about its own origin) as a transform to put on the left of its placement at `o`.
static func tune_xf(state: String, o: Vector3) -> Transform3D:
	var dp := tune_vec(state, "weapon", "pos")
	var dr := tune_vec(state, "weapon", "rot")
	if dp == Vector3.ZERO and dr == Vector3.ZERO:
		return Transform3D.IDENTITY
	var R := Basis.from_euler(dr * (PI / 180.0))
	return Transform3D(R, o + dp - R * o)
const SLIM_COLS := {"lt": Color(0.84, 0.83, 0.78), "dk": Color(0.17, 0.2, 0.28), "fr": Color(0.12, 0.13, 0.16), "gr": Color(0.07, 0.075, 0.09)}  # (gr: the hands' joints)
static var _slim: ArrayMesh
## THE ARMS REDONE (the Developer 2026-10-16: the cockpit arm holding the sword was "a noodle"; the arms and
## wrists audited): the forearm was stretched between a guessed elbow and the hand (_limb), so a hand far
## out on the sword's grip drew it two or three times its length and thin, and its roll (from world up)
## never matched the fist's at the wrist. Now both bones keep their length (UPPER_LEN, SLIM_LEN): two-bone
## IK from the shoulder to the WRIST (the fist placed first: _fist_place), the elbow bent toward the old
## guess (only its side matters now); out of reach, the shoulder slides in along the line (it's off the
## view anyway). The forearm is rolled to the fist's (or the rifle's) up, so the cuff meets the hand square.
## The upper arm is drawn (tools/blender/fp_upperarm.py). All of it in the machine's livery (set_palette).

const UPPER_LEN := 6.8
var _cols := SLIM_COLS  # (the livery's: set_palette)
var _arm_mat: Material  # (the machine's armour material, set_palette: the arms and hands as the model's)
## The machine's own finished material (its bake, metal and navy tiles, surface detail: what its third-person arms and fingers wear), for
## the cockpit's arms and hands (the Developer 2026-11-14: "make sure first person arm models and hands have proper textures"); _arm_mat
## when the machine has none.
var _mach_mat: Material
var _hand_mat: Material
## The cockpit's own tiles (the Developer 2026-11-14: "texture please"; GPT's art-inbox/fp-arm-white-tile / fp-arm-dark-tile): shaders/fp_arm.gdshader,
## the white on the armour, the dark on the hands and wrist mounts. --fp-tiles=off: the machine's own material as before.
const FP_ARM_TILE := 0.25  # tiles a unit on the arms (one per 4 m: a few panels a forearm)
const FP_HAND_TILE := 0.45  # on the hands (smaller parts: more of the tile's lines on them)
static var FP_TILES_OFF := "--fp-tiles=off" in OS.get_cmdline_user_args()
static var _tile_mats := {}


static func fp_tile_mat(tile: float) -> ShaderMaterial:
	if not _tile_mats.has(tile):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/fp_arm.gdshader")
		m.set_shader_parameter("white_tex", load("res://assets/tsf/fp/fp_arm_white.png"))
		m.set_shader_parameter("dark_tex", load("res://assets/tsf/fp/fp_arm_dark.png"))
		m.set_shader_parameter("tile", tile)
		_tile_mats[tile] = m
	return _tile_mats[tile]
var _prev_e: Array[Vector3] = [Vector3.INF, Vector3.INF]  # each elbow last frame (the empty fist's line)
## The Type-79 from the seat sits this much further out, lower and to the right than the machine really
## holds it (sensor space), as a shooter's first-person weapon does: the forearms come in from the bottom
## of the view instead of filling it. Only the picture moves; the cuts are the model's blade.
var SWORD_FP_OFFSET := Vector3(0.8, 0.5, -2.5)  # (2026-10-16: -5 pushed the blade into a dummy out of its reach; was -5.0, before that (0.8, -1.2, -3.0))
const SHOULDER := Vector3(8.5, -2.0, 2.5)  # off screen, behind and beside the sensor
const ELBOW := Vector3(9.0, -7.0, -3.0)
const HAND := Vector3(6.0, -4.8, -7.5)
var RIFLE_TIP2 := WeaponMeshes.MUZZLE  # a second barrel's mouth (the Type-87's 120 mm), same frame
var RIFLE_TIP := WeaponMeshes.MUZZLE  # muzzle, in the rifle's own frame (WeaponMeshes.POINTS)
var _port: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # each gun's ejection port, same frame (left mirrored)
var _hand := false  # the rifle type has the TSF's fingers round its grip (WeaponMeshes.hand_boxes)
var _hand_h: Array[bool] = [false, false]  # (per arm: each hand's own gun)
var _tip: Array[Vector3] = [WeaponMeshes.MUZZLE, WeaponMeshes.MUZZLE]  # (RIFLE_TIP per arm: each hand's own gun's muzzle)
var _tip2: Array[Vector3] = [WeaponMeshes.MUZZLE, WeaponMeshes.MUZZLE]  # (RIFLE_TIP2 per arm; a gun without a second barrel: its muzzle)
var _rmi: Array[MeshInstance3D] = []  # baked-hand guns (WeaponMeshes.baked): the mesh per arm ...
var _mags: Array = []  # ... and its [with the magazine, without] meshes
## Pintle mount (right side; mirrored): it rides forward from behind the shoulder as the gun
## swings over, so the folded gun stays out of view and the deployed one sits in the top corner.
const PINTLE_MOUNT_STOWED := Vector3(6.0, -0.5, 2.0)
const PINTLE_MOUNT_READY := Vector3(5.7, 0.8, -4.8)
## A pylon gun's mount pulled straight back from READY, beside / behind the eye and out of the forward view: the
## gun retracts here first and only then folds over (the Developer 2026-10-18: "from the cockpit view shouldn't they
## be retracting first, and the rotation down wouldn't really be visible"). Stowing only since 2026-10-22: coming
## out, the gun swings up from STOWED into READY as the machine's arm brings it (follow, _pyl_out_path). The beats
## are MechV3.gun_fold's, as the machine's own pylon (third person) plays them.
## (Other sessions work on CQB and the pintles: keep this in step with MechV3.pose_t87 / gun_fold.)
const PINTLE_MOUNT_RETRACTED := Vector3(5.7, 0.8, 2.0)
## THE PYLON HOLSTER from the seat (the Developer 2026-11-16: over the shoulder, as the pylon sword's draw): per hand, the move
## (main._sword_fp, the machine's holster move's timing only): x the pylon (-1 none), y its progress (-1 none), z 1 taking the gun
## down into the hand, 0 putting it up. The seat's own pylon swings its gun up from behind the shoulder to FP_RACK_PYLON on the
## sword's beats (SwordMoves.pylon_up) and the hand goes up round the outside to it on the sword's legs (SwordMoves.pylon_leg, its
## REACH / PULL round the hilt, FP_RACK_K of them): the cockpit's own places, never the machine's posed parts.
var rack: Array[Vector3] = [Vector3(-1, -1, 0), Vector3(-1, -1, 0)]
var _rack_up := [0.0, 0.0]  # (per pylon, this frame)
const FP_RACK_PYLON := Vector3(5.2, 0.6, -3.6)  # (right; mirrored) the pylon's mount up over the shoulder, the gun in the top corner
const FP_RACK_K := 1.0
## The F-4's FORWARD gun sweeper (MechV3.jian_mode "fwd", the Developer 2026-11-11: "a first person cockpit with a new sweeper-gun
## layout, left and right gun positions, with two inner and slightly closer guns"; the overhead layout keeps the corners above):
## the pylon guns inboard of the hand guns, a little higher and nearer, level; coming out they're lined up behind the eye and
## run straight forward into place, as the machine's arms thread them into the gaps by the hull (MechV3._pose_jian_arm).
## (the Developer 2026-11-11: "the same size / scale" as the hand guns, "center bottom of screen ... tucked back a little bit compared
## to the arm held gun": the gun at the hand gun's own scale here (SWEEP_FWD_K), its pins (WeaponMeshes.T87P_PINS, 1.98 behind its
## mesh origin) a metre back from where the hand gun's would be)
const SWEEP_FWD_READY := Vector3(3.7, -4.8, -3.4)  # (the Developer's paint-over 2026-11-11, art-inbox/kagerou/cockpitsweeperview.png: lower, out by the hand guns)  # (the yoke: the gun hangs ~2.6 below and its mesh origin ~3.2 ahead of it at this scale, MechV3.JIAN_GUN_AT)
const SWEEP_FWD_BEHIND := Vector3(3.7, -4.8, 7.5)
const SWEEP_FWD_K := 1.0 / MechV3.PYLON_T87_K
const FWD_MUZZLE_BEHIND := -1.8  # (stowed, a pylon gun's muzzle no further ahead of the eye than this: a mod's longer gun is parked further back)
## The F-4's OVERHEAD (the top pintle, MechV3._pose_jian_over): the guns in the top corners as the other machines' overhead guns,
## but upside down on their clamps, the clamp and the arm's end below them (rail_pylons). Turned over about the yoke the gun would
## stand ~1.6 m higher than an upright one hanging from it: dropped that far so it sits in the corner where the old ones did.
const SWEEP_OVER_DROP := Vector3(0, -1.7, 0)
## (the Developer 2026-11-11: variants "bring them in 5% .. 25%" and "slightly higher": the top pintle guns' mounts in toward the
## middle by that share of their x, and up m; tests: --fp-over-in=0.15 --fp-over-up=0.4)
var _sweep_over := false
var _over_in := 0.0  # (the Developer 2026-11-11: "bring in by 35%" then "a bit more over in the corners ... match the original position from the old Kagerou model")
var _over_up := 1.8
## (and the forward's: "lower them 5% 10% etc", "brought in closer to the mech body by 5% 10%": down by that share of its height
## under the eye, back toward the seat by that share of its distance ahead; tests: --fp-fwd-down=0.1 --fp-fwd-back=0.1)
var _fwd_down := 0.25  # (the Developer's pick 2026-11-11: "back 25%, lowered 25%")
var _fwd_back := 0.25
var _sweep_fwd := false
const PINTLE_K := 1.0  # FP build scale
const PINTLE_COLS := {"base": Color(0.2, 0.22, 0.27), "armour": Color(0.84, 0.83, 0.78), "dark": Color(0.17, 0.2, 0.28),
	"barrel": Color(0.12, 0.13, 0.16), "accent": Color(0.72, 0.12, 0.1)}

var deploy := Vector2.ZERO  # spring: 0 folded away, 1 pintles deployed in view
var _pyl_out_path := true  # (pylon guns: true coming out (the swing up, as in third person), false stowing (back out of view first))
var arms: Array[Node3D] = []
var _upper: Array[MeshInstance3D] = []
var _fore: Array[MeshInstance3D] = []
var _plate: Array[MeshInstance3D] = []
var _rifle: Array[Node3D] = []
var pintles: Array = []  # per side: MechModel.build_pintle parts
var _heat := [0.0, 0.0]  # pintle barrel heat (glow)
var _soot := [0.0, 0.0]  # pintle brake soot (builds per round, fades)
var _fire_sent: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]  # the fire_state each barrel shows
var _kick := [0.0, 0.0, 0.0, 0.0]  # arm L, arm R, pintle L, pintle R
var _jit: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # each rifle's shot-to-shot shake direction
var _placed_origin := Vector3.ZERO
## Tank-class clinging to the mech, drawn where they are: on a forearm, on the chest (seen
## in the chin screen) or on the head/shoulder at the top of the view.
var _clingers: Array = []  # {spot, mi, ph}
var _cling_mesh: Mesh
var _t := 0.0
var _el := Vector3.ZERO
var _hl := Vector3.ZERO
var _er := Vector3.ZERO
var _hr := Vector3.ZERO
## Each rifle's barrel direction (sensor space), swung onto the point under the reticle so the
## rounds leave along the barrel whether the rifles are up or lowered for the pintles.
var _aim_dir: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
const RIFLE_SLEW := 22.0  # 1/s: quick, but a jump in the aim point (a BETA crossing) isn't a snap
const RIFLE_CONE := 0.55  # rad: how far a rifle can swing off straight ahead
const RELOAD_DIP := Vector3(2.2, -8.5, 4.5)  # right side (mirrored): the hand at the hip rack, out of view


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():  # (tests: --fp-sword-off=x,y,z: the cockpit sword's offset)
		if arg.begins_with("--fp-sword-off="):
			var v := arg.substr(15).split(",")
			SWORD_FP_OFFSET = Vector3(float(v[0]), float(v[1]), float(v[2]))
		elif arg.begins_with("--pintletrace="):
			_ptrace = arg.substr(14)
	# The Raijin's palette: off-white armour, navy frame, dark gunmetal.
	var white := _mat(Color(0.84, 0.83, 0.78))
	var blue := _mat(Color(0.17, 0.2, 0.28))
	var gun := _mat(Color(0.11, 0.13, 0.18))
	var gun2 := _mat(Color(0.2, 0.22, 0.27))
	var rtype := _rtype()
	RIFLE_TIP = WeaponMeshes.point(rtype, "muzzle")
	var m2 = WeaponMeshes.info(rtype, "muzzle2")
	RIFLE_TIP2 = m2 if m2 != null else RIFLE_TIP
	_port = [WeaponMeshes.point(_rtype(0), "port", true), WeaponMeshes.point(rtype, "port")]
	_hand = WeaponMeshes.has_hand(rtype)
	for i in 2:  # (each hand its own gun: list item 40)
		var gt := _rtype(i)
		_tip[i] = WeaponMeshes.point(gt, "muzzle")
		var m2i = WeaponMeshes.info(gt, "muzzle2")
		_tip2[i] = m2i if m2i != null else _tip[i]
		_hand_h[i] = WeaponMeshes.has_hand(gt)
	_two_gun = WeaponMeshes.two_handed(rtype)
	_two_support = WeaponMeshes.info(rtype, "two_support", Vector3.ZERO)
	for i in 2:
		var arm := Node3D.new()
		add_child(arm)
		_upper.append(_armour_box(arm, Vector3(2.6, 2.6, 7.4), white.albedo_color))
		_fore.append(_armour_box(arm, Vector3(2.4, 2.2, 5.8), white.albedo_color))
		_plate.append(_armour_box(arm, Vector3(1.7, 0.7, 5.8), blue.albedo_color))
		if SLIM:  # (the cockpit's own streamlined forearm and upper arm in place of the boxes; no plate)
			var fm := _fore[i]
			fm.mesh = slim_forearm()
			fm.material_override = PropDetail.std(_vmat(), "metal", 1.0)
			fm.set_meta("len0", SLIM_LEN)
			_upper[i].mesh = WeaponMeshes.glb_mesh(UPPER_GLB, _cols)
			_upper[i].material_override = fm.material_override
			_upper[i].set_meta("len0", UPPER_LEN)
			_plate[i].visible = false
		# The assault rifle from the concept sheet, gripped in the fist.
		var rifle := Node3D.new()
		arm.add_child(rifle)
		var rm := MeshInstance3D.new()
		rm.layers = 2
		var gti := _rtype(i)
		WeaponMeshes.dress(rm, gti, true, i == 0)  # the hangar's rifle choice (each hand's own); the left one mirrored
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rifle.add_child(rm)
		if WeaponMeshes.baked(gti):  # the hand is in the gun's mesh (one draw); the magazine swaps out on a reload
			_rmi.append(rm)
			_mags.append([rm.mesh, WeaponMeshes.held_mesh(gti, 1.0, i == 0, WeaponMeshes.HELD_COLS, false)])
		elif _hand_h[i]:  # the fingers wrapping the grip, the trigger finger on the trigger
			var hm := MeshInstance3D.new()
			hm.name = "hand"  # (set_palette repaints it the machine's own)
			hm.layers = 2
			hm.mesh = WeaponMeshes.hand_mesh(gti, i == 0, Color(0.2, 0.22, 0.27), Color(0.84, 0.83, 0.78))
			hm.material_override = PropDetail.std(_vmat(), "metal", 1.0)
			hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rifle.add_child(hm)
		else:
			_box(rifle, Vector3(1.5, 1.3, 1.4), Vector3(0, -0.1, 0.3), PropDetail.std(gun2, "metal", 1.0))  # fist round the grip
		_rifle.append(rifle)
		arms.append(arm)
		# Shoulder pintle autocannon (the shared gun-metal material); its barrel tubes glow with
		# heat and the brake soots up, per instance (fire_state, sent from follow() when it changes).
		var pp := MechModel.build_pintle(self, -1.0 if i == 0 else 1.0, PINTLE_COLS, PINTLE_K, 2)
		pintles.append(pp)


## The pintle arms' load (Livery "pintle"): "empty" swaps each gun for the empty cradle (once); "t87" puts
## the Type-87's pintle variant on each yoke in the autocannon's place (V3's / the Kagerou's pylon guns:
## the same swing into the top corners, its 36 mm muzzle the rounds' start, muzzle()).
const T87_FP := Vector3(0, 0.35, -0.6)  # the gun's pins on the yoke (m): up off the trunnions, a little forward
func set_pintle_load(load: String) -> void:
	var sides := Livery.pylon_sides(load) if load != "cannon" else ["cannon", "cannon"]  # (each pylon on its own: Livery.pylon_sides)
	var gun_load: bool = sides[0] in ["t87", "ac57"] or sides[1] in ["t87", "ac57"]
	if gun_load and not pintles.is_empty() and not _old_hidden:
		for pi in pintles.size():
			var pp: Dictionary = pintles[pi]
			if pi >= sides.size() or not sides[pi] in ["t87", "ac57"]:
				MechModel.empty_pintle(pp, -1.0 if pi == 0 else 1.0, PINTLE_COLS, PINTLE_K, 2)  # (a sword's or an empty pylon: an empty cradle in view)
				continue
			pp["t87"] = _fp_gun(pi, MechV3.pylon_kind(pi, String(sides[pi])))
		# (the old pintle mast's own pieces, the big U yoke and its base, never drawn from the seat: the new
		# pylon's gun on its rail, slide and jaws instead (rail_pylons), the Developer 2026-10-16)
		for pp2: Dictionary in pintles:
			var keep: Node = pp2.get("t87")
			for mi: MeshInstance3D in (pp2["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
				if keep == null or not keep.is_ancestor_of(mi):
					mi.visible = false
		_old_hidden = true
		return
	if gun_load or "cannon" in sides or pintles.is_empty() or (pintles[0] as Dictionary).get("empty", false):
		return
	for i in pintles.size():
		MechModel.empty_pintle(pintles[i], -1.0 if i == 0 else 1.0, PINTLE_COLS, PINTLE_K, 2)


## A pylon gun from the seat on pintle pi's yoke (the machine's own, MechV3.pylon_gun: its barrel and flash).
func _fp_gun(pi: int, kind: String) -> Node3D:
	var g := MechV3.pylon_gun(kind, pi == 0)
	g.position = T87_FP
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(g.get_node("gun/barrel/flash") as Node3D).visible = false
	((pintles[pi] as Dictionary)["yoke"] as Node3D).add_child(g)
	return g


## Where the hand takes pylon pi's gun from the seat (THE PYLON HOLSTER): the seat's own gun there (shown or not), as posed last frame;
## the mount's place if it has none.
func _rack_grip(pi: int) -> Vector3:
	var pp: Dictionary = pintles[pi]
	var flip := Vector3(-1.0 if pi == 0 else 1.0, 1, 1)
	for gk in ["t87", "t87_off"]:
		if pp.has(gk):
			var gm := (pp[gk] as Node3D).get_node_or_null("gun/t87mi") as Node3D
			if gm != null and gm.is_inside_tree():  # (the hand's gun sits on the hand at its mesh's origin: laid over the pylon's)
				return global_transform.affine_inverse() * gm.global_position
	return FP_RACK_PYLON * flip


## THE PYLON HOLSTER from the seat (MechV3.pylon_swap): an empty pylon's gun built hidden ("t87_off"), the machine's own hidden one's
## twin; each frame (follow) the seat's pylon guns follow the machine's: shown as "t87" while its gun's out on that pylon, else put
## away as "t87_off", the rail copies rebuilt.
var _rack_model: MechModel
func _rack_fp_guns(m: MechModel) -> void:
	_rack_model = m
	var dm: Array = m.style_state.get("v3_t87_dormant", [])
	var built := false
	for pi in mini(dm.size(), pintles.size()):
		var pp: Dictionary = pintles[pi]
		if dm[pi] == null or pp.has("t87") or pp.has("t87_off"):
			continue
		var g := _fp_gun(pi, "t87")
		g.visible = false
		pp["t87_off"] = g
		built = true
	if built and not _old_hidden:  # (the old masts' own pieces hidden, as a gun load's: set_pintle_load)
		for pp2: Dictionary in pintles:
			for mi: MeshInstance3D in (pp2["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
				var keep := false
				for k in ["t87", "t87_off"]:
					if pp2.has(k) and (pp2[k] as Node).is_ancestor_of(mi):
						keep = true
				if not keep:
					mi.visible = false
		_old_hidden = true


func _sync_racks() -> void:
	if _rack_model == null or not is_instance_valid(_rack_model):
		return
	var ys: Array = _rack_model.style_state.get("v3_t87", [])
	var changed := false
	for pi in mini(ys.size(), pintles.size()):
		var pp: Dictionary = pintles[pi]
		var want: bool = ys[pi] != null
		if want and not pp.has("t87") and pp.has("t87_off"):
			pp["t87"] = pp["t87_off"]
			pp.erase("t87_off")
			(pp["t87"] as Node3D).visible = true
			changed = true
		elif not want and pp.has("t87") and String((pp["t87"] as Node3D).get_meta("kind", "t87")) == "t87":
			pp["t87_off"] = pp["t87"]
			pp.erase("t87")
			(pp["t87_off"] as Node3D).visible = false
			_kick[2 + pi] = 0.0
			changed = true
		for gk in ["t87", "t87_off"]:  # (a mod's gun swapped for a Type 87: the machine's yoke has the game's gun again, so the seat's too)
			if pp.has(gk) and (pp[gk] as Node3D).has_meta("mod") and (not want or not (ys[pi] as Node3D).has_meta("mod")):
				MechV3.dress_pylon_gun(pp[gk], "", MechV3.jian(_rack_model))
				changed = true
	if changed:
		for r in _rail:
			(r[0] as Node).queue_free()
		_rail.clear()
		rail_pylons(_rack_model)


## The spots BETA cling to, as parts of the mech (what their bites damage).
const CLING_SPOTS := ["l_arm", "r_arm", "torso", "head"]


## seeds: each one's own (Swarm.latched_seeds, the same order): its looks (swarm.gdshader solo_w).
## (perf 2026-11-18) The most clingers drawn from the seat: an --invuln test pilot gathered ~760 over a LASERJAGD sortie,
## each a node here placed every frame (fp_arms.follow 0.2 -> 2.4 ms); a pilot dies long before this many.
const FP_CLING_MAX := 40


func set_clingers(spots: Array, seeds := PackedFloat32Array()) -> void:
	if spots.size() > FP_CLING_MAX:
		spots = spots.slice(0, FP_CLING_MAX)
	if _cling_mesh == null:
		_cling_mesh = MechModel._cling_mesh if MechModel._cling_mesh != null else BetaMeshes.tank()  # (the models' own, made at load)
	while _clingers.size() > spots.size():
		(_clingers.pop_back()["mi"] as Node).queue_free()
	for i in spots.size():
		if i < _clingers.size():
			_clingers[i]["spot"] = spots[i]
			(_clingers[i]["mi"] as GeometryInstance3D).set_instance_shader_parameter("solo_w", seeds[i] if i < seeds.size() else 0.0)
			continue
		var mi := MeshInstance3D.new()
		mi.layers = 2
		mi.mesh = _cling_mesh
		mi.material_override = BetaMeshes.chew_mat(i + 11)  # (eating, each on its own cycle)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.set_instance_shader_parameter("solo_w", seeds[i] if i < seeds.size() else 0.0)
		_clingers.append({"spot": spots[i], "mi": mi, "ph": randf() * TAU, "j": randf_range(-1, 1), "k": i + 11, "s": -1.0})


func _place_clingers(h_l: Vector3, h_r: Vector3, e_l: Vector3, e_r: Vector3) -> void:
	for k in _clingers.size():
		var c: Dictionary = _clingers[k]
		var mi: MeshInstance3D = c["mi"]
		var j: float = c["j"]
		var at: Vector3
		var face: Vector3  # which way its belly faces (towards the mech)
		var fwd := Vector3(0, 0, -1)  # which way its face points
		var hold := BetaMeshes.CLING_FLAT  # (its hold by where it is: BetaMeshes.CLING_*, as MechModel's)
		var turn := float(c["ph"])  # (a flat one any way round; the others lined up with what they hold)
		match c["spot"]:
			"l_arm", "r_arm":
				# wrapped round the forearm, climbing it to the elbow
				var e := e_l if c["spot"] == "l_arm" else e_r
				var h := h_l if c["spot"] == "l_arm" else h_r
				at = e.lerp(h, 0.55 + j * 0.2) + Vector3(0, 1.25, 0)
				face = Vector3.DOWN
				fwd = (e - h).slide(Vector3.UP)
				hold = BetaMeshes.CLING_LIMB
				turn = 0.0
			"torso":
				at = Vector3(j * 2.0, -6.2, -3.4)
				face = Vector3(0, -0.3, 1.0)
			_:
				# astride the head over the screen, the claws raking down the visor in front of you
				at = Vector3(2.4 * signf(j + 0.01), 3.1, -4.6)
				face = Vector3.DOWN
				hold = BetaMeshes.CLING_HEAD
				turn = 0.0
		if int(c.get("hold", -1)) != hold:
			c["hold"] = hold
			mi.material_override = BetaMeshes.chew_mat(int(c["k"]), hold)
		# Clamped on and eating (the swarm shader's munch): it holds still where it is, the
		# scraps it tears off flicking past (timed to its bite, as MechModel's).
		var up := -face.normalized()
		fwd = fwd.slide(up).normalized()
		if fwd.length() < 0.1:
			fwd = Vector3.RIGHT
		var b := Basis(fwd.cross(up).normalized(), up, -fwd).rotated(up, turn)
		mi.transform = Transform3D(b.scaled(Vector3.ONE * 0.72), at + up * 0.2)
		if Game.swarm != null and Game.gore != null:
			var s := BetaMeshes.chew_s(Game.swarm._bt, BetaMeshes.chew_ph(int(c["k"])))
			var was: float = c["s"]
			c["s"] = s
			if was >= 0.0 and was < BetaMeshes.CHEW_TEAR and s >= BetaMeshes.CHEW_TEAR:
				var xf := mi.global_transform
				Game.gore.scrap(xf * BetaMeshes.chew_mouth(int(c.get("hold", 0))) + Game.origin, (xf.basis.y.normalized() + xf.basis.z.normalized() * 0.8).normalized())


## Place on the sensor and apply recoil, sway (the head lagging the hull), the swap between
## rifles and pintles, and lost arms.
## The Type-92 shield from the seat (the Developer 2026-10-18): on the left forearm as the machine's own
## (set_shield_mesh: its baked mesh and material), the arm low in the left corner with the shield's edge in
## view; blocking, the fist up and the forearm upright at the left, the shield turned to face forward across
## the left of the view; knocked aside, flung out of view to the left. main.gd sets shield_on / _block / _broken.
var shield_on := false
var shield_side := 1  # (0 left, 1 right: the poses below are the left's, mirrored for the right)
var shield_block := false
var shield_broken := false
var _fp_shield: MeshInstance3D
var _sh_w := 0.0
var _sh_b := 0.0
## A dedicated cockpit pose, not the world model's (the Developer 2026-10-18: "looks pants"; GPT's review): sensor
## space, each key [middle, yaw, pitch, roll] (degrees; yaw +: its face turned out to the left, the outer edge
## nearer). Blocking: in from the left like a raised riot shield, about 40% of the view, its inner edge just
## past the centre, its top and left edge off the frame, raked ~12 deg, its back (the rim, cradles, the fist on
## the grip) toward you, the centre-right left clear to fire through. Resting: a sliver at the lower left
## edge (10-18% of the view), turned 55 deg away, the fist cropped. Knocked aside: out of view to the left.
## (roll 180: its wide end up, above the fist; at rest its wide end down, below it.)
const FP_SHIELD_BLOCK := [Vector3(-6.6, -3.6, -6.4), 30.0, 5.0, 180.0]  # (round 4, the Developer: tucked right up in the left side / corner of the view)
const FP_SHIELD_REST := [Vector3(-7.4, -6.2, -6.5), 55.0, -8.0, 0.0]
const FP_SHIELD_AWAY := [Vector3(-13.0, -6.0, -3.5), 85.0, -15.0, 120.0]
const FP_SHIELD_SCALE := 1.3
const FP_SHIELD_GRIP := Vector3(0.0, -1.1, 1.55)  # (its grip bar, the shield's own frame: k89_shield.py GRIP_Y / GRIP_Z)
## (the forearm grip, the Developer 2026-10-18: the forearm lies along the shield's back in its cradles, the
## elbow toward the honeycomb tip, the fist round the bar, the palm toward the mech)
const FP_SHIELD_ELBOW := Vector3(0.0, 2.3, 1.05)


func _shield_xf() -> Transform3D:
	var a := _sxf(FP_SHIELD_REST)
	var b := _sxf(FP_SHIELD_BLOCK)
	var c := _sxf(FP_SHIELD_AWAY)
	var t := a.interpolate_with(b, smoothstep(0.0, 1.0, _sh_w)).interpolate_with(c, smoothstep(0.0, 1.0, _sh_b))
	if shield_on and not _sw_mi_shown():
		weapon_key = "shield_block" if _sh_w > 0.5 else "shield"
	var tr := tune_xf("shield", t.origin).interpolate_with(tune_xf("shield_block", t.origin), smoothstep(0.0, 1.0, _sh_w))  # (the poser's)
	return tr * t


func _sw_mi_shown() -> bool:
	return _sw_mi != null and _sw_mi.visible


func _sxf(k: Array) -> Transform3D:
	var mx := 1.0 if shield_side == 0 else -1.0
	var bs := Basis(Vector3.UP, deg_to_rad(float(k[1]) * mx)) * Basis(Vector3.RIGHT, deg_to_rad(float(k[2]))) * Basis(Vector3.BACK, deg_to_rad(float(k[3])))
	var p: Vector3 = k[0]
	return Transform3D(bs, Vector3(p.x * mx, p.y, p.z))


func has_shield_mesh() -> bool:
	return _fp_shield != null


func set_shield_mesh(src: MeshInstance3D) -> void:
	if src == null or src.mesh == null:
		return
	if _fp_shield == null:
		_fp_shield = MeshInstance3D.new()
		_fp_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fp_shield.layers = 2  # (only the main sensor draws the first-person arms)
		add_child(_fp_shield)
	_fp_shield.mesh = src.mesh
	_fp_shield.material_override = src.material_override
	_fp_shield.visible = false


func _place_shield() -> void:
	if _fp_shield == null:
		return
	_fp_shield.visible = shield_on and arms[shield_side].visible
	if _fp_shield.visible:
		var t := _shield_xf()
		# (the machine's mesh carries its size, MechV3.SHIELD_K, about the handle: undone here, the seat's view of it as
		# it was (the Developer 2026-10-27: bigger, but not in the way while blocking))
		var g := MechModel.SHIELD_GRIP
		var un := Transform3D(Basis().scaled(Vector3.ONE / MechV3.SHIELD_K), g - g / MechV3.SHIELD_K)
		_fp_shield.transform = Transform3D(t.basis.scaled(Vector3.ONE * FP_SHIELD_SCALE), t.origin) * un


func follow(xf: Transform3D, p: PilotMech, sway: Vector3, dt: float, pintles_selected: bool) -> void:
	global_transform = xf
	_sync_racks()  # (THE PYLON HOLSTER: the seat's pylon guns as the machine's)
	_rack_up = [0.0, 0.0]
	for ri in 2:  # (a holster move to / from a pylon: the hand holds the gun while the pylon hasn't it (_sync_racks: the change-over
		# as the machine makes it, never a frame with the gun in neither or both)
		var rr: Vector3 = rack[ri]
		if rr.x >= 0.0 and rr.y >= 0.0 and int(rr.x) < pintles.size():
			holstered[ri] = (pintles[int(rr.x)] as Dictionary).has("t87")
			_rack_up[int(rr.x)] = maxf(_rack_up[int(rr.x)], SwordMoves.pylon_up(rr.z > 0.5, rr.y))
	_pt_sway = sway
	_placed_origin = Game.origin  # the render origin these positions were placed against
	_t += dt
	var wm := watch if watch != null and is_instance_valid(watch) else null
	if wm != null:
		pintles_selected = wm.pintles_out  # (the watched machine's pylons, out or in: its pilot's, not this game's selector)
	deploy = MechModel._servo(deploy, 1.0 if pintles_selected else 0.0, MechModel.PINTLE_TRAVEL, clampf(dt, 0.0005, 0.05))
	if deploy.x <= 0.0 or deploy.x >= 1.0:
		_pyl_out_path = deploy.x <= 0.0  # (the pylon guns' path for the next travel, kept till it ends: a reversal runs back along it)
	if deploy.y > 0.0:
		_kick[2] = maxf(_kick[2], 0.3)  # the mounts lock: a hard jolt through both guns
		_kick[3] = maxf(_kick[3], 0.3)
	var d := smoothstep(0.0, 1.0, clampf(deploy.x, 0.0, 1.0))
	for i in 4:
		var pt87 := i >= 2 and i - 2 < pintles.size() and (pintles[i - 2] as Dictionary).has("t87") and String(((pintles[i - 2] as Dictionary)["t87"] as Node3D).get_meta("kind", "t87")) != "ac57"
		_kick[i] = move_toward(_kick[i], 0.0, dt * (MechV3.PYLON_T87_RECOVER if pt87 else 9.0))  # (a pylon 36 mm: home before the next round)
	_sh_w = move_toward(_sh_w, 1.0 if shield_on and (shield_block or shield_broken) else 0.0, dt * (7.0 if shield_block else 4.0))
	_sh_b = move_toward(_sh_b, 1.0 if shield_broken else 0.0, dt * (9.0 if shield_broken else 1.5))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var flip := Vector3(side, 1, 1)
		arms[i].visible = p.part_ratio("l_arm" if i == 0 else "r_arm") > 0.0
		# Recoil: straight back into the fist and a shot-to-shot shake (a 36 mm cannon at full rate).
		var kk: float = _kick[i]
		var kick := Vector3(0, -kk * 0.3, kk * 2.0) + _jit[i] * kk * 0.35
		var lowered := Vector3(side * 0.8, -1.8, 0.8) * d * (0.0 if _fp_fwd[i] else 1.0)  # rifles lower a little, out of the way, when the pintles are up (not for the F-4's forward guns: they're inboard, below the line of sight)
		# Reloading: the arm swings the rifle down out of view to the hip rack and back up.
		var rt := -1.0
		if wm != null:
			rt = float(wm._reload[i])  # (the watched machine's own reload)
		elif watch == null and Game.weapons != null:
			rt = Game.weapons.arm_reload(i)
		var rw := MechModel.reload_weight(rt)
		lowered += RELOAD_DIP * flip * rw
		if i < _rmi.size():  # the magazine is out between the drop and the seat
			var out := rt >= MechModel.RELOAD_DROP and rt < MechModel.RELOAD_SEAT
			if _rmi[i].mesh != _mags[i][1 if out else 0]:
				_rmi[i].mesh = _mags[i][1 if out else 0]
		var s := SHOULDER * flip
		var e := ELBOW * flip + sway * 0.6 + kick * 0.5 + lowered * 0.5
		var h := HAND * flip + sway + kick + lowered + FP_ONEHAND * Vector3(-side, 1, 1) * onehand[i]
		# (one-handed: only the hand it's in: the right, or in NOE's holds the side's hand, the Developer 2026-10-16)
		var hold_i := 0 if (_sw_brace > 0.5 and _sw_side < 0.0) else sw_hand
		var on_grip := not _sw_hands.is_empty() and (i == hold_i or (_sw_left_on and _sw_brace <= 0.5))
		var under_gun := false  # (the left hand under the one gun: its fist closes on the gun's underside, fm 4)
		if on_grip:  # the Type-79 out: the hands on its grip (sword_view), no rifles
			h = _sw_hands[i] + sway * 0.3
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
			if _top_drop > 0.0:  # (the high guard: the elbows bent up and out, the forearms in from the top corners, not across the view)
				e = e.lerp((s + h) * 0.5 + Vector3(side * 3.4, 2.2, 0.6), clampf(_top_drop / 1.2, 0.0, 1.0))
			if _sw_brace > 0.0:  # (NOE's brace, the Developer's sketch 2026-10-15: the guard hand's forearm straight
				# up from below, the pommel hand's in from the outside low, on the far side from the blade)
				var guard_hand := (i == 1) == (_sw_side > 0.0)
				var be := Vector3(0.25 * _sw_side, -4.8, 1.2) if guard_hand else Vector3(-4.0 * _sw_side, -3.2, 1.5)
				e = e.lerp(h + be, _sw_brace)
		elif i == 0 and _sw2_hand != Vector3.INF:  # (dual swords: the left hand on its own sword's grip)
			h = _sw2_hand + sway * 0.3
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
		elif i == grab_i and grab_hand != Vector3.INF:  # a hand grabbing (HandGrab: grab_i's)
			h = grab_hand
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
		elif i == py_i and _py_hand != Vector3.INF:  # the right hand going up for the hilt on the pylon
			h = _py_hand
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
		elif i == shield_side and shield_on:  # (the Type-92's hand: low at the left, up into the block, knocked away)
			var st := _shield_xf()
			h = st * (FP_SHIELD_GRIP * FP_SHIELD_SCALE) + sway * 0.6  # (the hand on its grip)
			e = st * (FP_SHIELD_ELBOW * FP_SHIELD_SCALE) + sway * 0.6  # (the forearm along its back, in the cradles)
		elif i == 0 and _two_gun and not holstered[1] and _rifle.size() > 1:  # (the left hand under the one gun's fore-end: last frame's gun)
			# (the Developer 2026-11-09: an underside grip, as in third person. The model's two_support is its bare hand's node, off
			# to the gun's left with the palm turned in; this fist's channel goes on the gun's centre line at that height and station)
			h = _rifle[1].transform * (Vector3(CRADLE_AT.x, _two_support.y + CRADLE_AT.y, _two_support.z + CRADLE_AT.z))
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
			under_gun = true
		elif holstered[i]:  # nothing in that hand: a fist up in the guard, low in the corner (the Developer
			# 2026-10-15); a punch throws it out (fist_hand, HandGrab)
			h = fist_hand[i] if fist_hand[i] != Vector3.INF else HandGrab.FP_GUARD * flip + sway * 0.6
			e = (s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2)
		var rr: Vector3 = rack[i]
		if rr.x >= 0.0 and rr.y >= 0.0 and int(rr.x) < pintles.size() and not on_grip:
			# (THE PYLON HOLSTER: up round the outside to the gun on its pylon over the shoulder, on the sword's legs)
			var take := rr.z > 0.5
			var g := _rack_grip(int(rr.x))
			var mxh := Vector3(side, 1, 1)  # (the sword's keys are the right hand's)
			var tk: Vector3 = SwordMoves.TAKE["f"]
			var ks := [h, g + (SwordMoves.REACH["f"] - tk) * FP_RACK_K * mxh, g, g + (SwordMoves.PULL["f"] - tk) * FP_RACK_K * mxh]
			ks.append(ks[3])
			ks.append(ks[3])
			ks.append(ks[1])
			var lg := SwordMoves.pylon_leg(take, rr.y)
			var wk := lerpf(MechModel.RACK_W[lg[0]], MechModel.RACK_W[lg[1]], lg[2])
			h = h.lerp((ks[lg[0]] as Vector3).lerp(ks[lg[1]], lg[2]), wk)
			e = e.lerp((s + h) * 0.5 + Vector3(side * 2.2, -2.4, 1.2), wk)
		_hold_k[i] = move_toward(_hold_k[i], 0.0, dt * 6.0)
		if _hold_k[i] > 0.0 and _sw_hands.is_empty():
			var dk := RELOAD_DIP * flip * smoothstep(0.0, 1.0, _hold_k[i])
			h += dk
			e += dk * 0.5
		var sk := "gun"
		if on_grip:
			sk = "sword_noe" if _sw_brace > 0.5 else ("sword2h" if _sw_left_on and _sw_hands.size() > 1 else "sword1h")
		elif i == 0 and _sw2_hand != Vector3.INF:
			sk = "dual_sword"
		elif i == grab_i and grab_hand != Vector3.INF:
			sk = "grab"
		elif i == py_i and _py_hand != Vector3.INF:
			sk = "pylon_reach"
		elif i == shield_side and shield_on:
			sk = "shield_block" if _sh_w > 0.5 else "shield"
		elif under_gun:
			sk = "gun_support"
		elif holstered[i]:
			sk = "knife" if i == knife_hand else ("punch" if fist_hand[i] != Vector3.INF else "fist")
		elif _two_gun and i == 1:
			sk = "gun_2h"
		if vr_held[i]:
			sk = "vr_sword"  # (the player's own hand: none of the poser's offsets)
		state_key[i] = sk
		var side_key := "l" if i == 0 else "r"
		s += tune_vec(sk, side_key, "shoulder")
		var t_h := tune_vec(sk, side_key, "hand")
		h += t_h
		e += t_h + tune_vec(sk, side_key, "elbow")
		var hint := e - (s + h) * 0.5  # (the old elbow guess: now only the way the elbow bends)
		var e_was: Vector3 = _prev_e[i] if _prev_e[i].is_finite() else e
		var w := h - (h - e_was).normalized() * 0.9 if _hand_h[i] else h  # the wrist: the hand shows ahead of it
		# The cockpit's own fists (fp_fist.py), their wrist on the forearm's end (the Developer 2026-10-15: the
		# hands didn't join the arms): an empty hand's fist (the guard, a punch: h its knuckles' mark), or
		# a hand on the sword's grip (h its place on the grip: the fist closes round the handle there).
		var fm := 0
		(_placed[i] as Array).clear()
		if on_grip or (i == 0 and _sw2_hand != Vector3.INF):
			fm = 2
		elif i == shield_side and shield_on and not on_grip:
			fm = 3  # (the Type-92's hand: closed round its handle bar, the Developer 2026-10-19: it had a punching fist half buried in the shield's back)
		elif under_gun:
			fm = 4  # (the one gun's support hand: the left arm counts as holstered, which gave it the punching fist, its back up, beside the gun)
		elif holstered[i] and not (i == py_i and _py_hand != Vector3.INF):
			fm = 1
		var rb := _rifle_basis(i, h, dt)
		if rw > 0.0:  # muzzle down and in, the magazine turned out toward the rack
			rb = rb.slerp(Basis(Vector3.UP, -side * 0.35) * Basis(Vector3.RIGHT, -1.05) * Basis(Vector3.BACK, side * 0.6), rw)
		var up := rb.y
		if fm > 0 and arms[i].visible:
			w = _fist_place(i, h, e_was, fm)
			up = _fists[i].transform.basis.y.normalized() if _fists[i].visible else _own_up[i]
		elif _fists[i] != null:
			_fists[i].visible = false
			_own_hide(i)
			if i == 0 and _cradle != null:
				_cradle.visible = false
		if not (_gun_hand[i] as Dictionary).is_empty():  # (the machine's own hand on the gun: the forearm into its wrist)
			var gp := ""
			if fm == 0 and not on_grip and not holstered[i] and not (i == py_i and _py_hand != Vector3.INF):
				gp = "gun2h" if (i == 1 and _two_gun and (_gun_hand[i] as Dictionary).has("gun2h")) else "gun"
			var gw := _gun_hand_show(i, gp, h, rb)
			if gw.is_finite():
				w = gw
		var t_r := tune_vec(sk, side_key, "rot")
		if t_r != Vector3.ZERO:  # (the poser's turn of the hand, about its grip h: the fist / the machine's hand, the gun, the wrist with them)
			var TR := Basis.from_euler(t_r * (PI / 180.0))
			var about := Transform3D(TR, h - TR * h)
			for nd in (_placed[i] as Array):
				(nd as Node3D).transform = about * (nd as Node3D).transform
			rb = TR * rb
			w = h + TR * (w - h)
			up = TR * up
		# The poser's WRIST (the Developer 2026-11-15: "I need to be able to move the wrist offsets not just rotate them, to get them
		# housed in wrist sockets properly"): the forearm's end moved on the hand (the hand stays), in the hand's own frame.
		var t_w := tune_vec(sk, side_key, "wrist")
		if t_w != Vector3.ZERO:
			w += rb.orthonormalized() * t_w
		wrist_basis[i] = rb.orthonormalized()
		if SLIM:
			var ik := _ik(s, w, hint, side)
			e = ik[1]
			_bone(_upper[i], ik[0], e, Vector3(side * 0.5, 1.0, 0.0))
			_bone(_fore[i], e, w, up)
			_prev_e[i] = e
			dbg_pts[i] = {"s": ik[0], "e": e, "h": h, "w": w}
		else:
			_limb(_upper[i], s, e)
			_limb(_fore[i], e, w)
			_limb(_plate[i], e + Vector3(0, 1.2, 0), w + Vector3(0, 1.05, 1.2))
		_rifle[i].position = h
		_rifle[i].visible = not on_grip and not holstered[i] and not (i == py_i and _py_hand != Vector3.INF)
		_rifle[i].basis = rb * Basis(Vector3.RIGHT, _kick[i] * 0.16) * Basis(Vector3.UP, _jit[i].x * kk * 0.05)  # (muzzle climb per round: 2026-10-16, more)
		var pp: Dictionary = pintles[i]
		var ride := smoothstep(0.0, 0.7, MechModel.servo_ease(deploy.x))
		var swing := MechModel.servo_ease(deploy.x)
		var fold_pitch := INF  # (a pylon gun: its pitch on the fold, as the machine's own (nose up stowed, level out); INF: the old mast's swing)
		if pp.has("t87") and _fp_fwd[i]:  # (the F-4's forward layout: lined up behind, run in forward, level)
			var sw_e := MechModel.servo_ease(deploy.x)
			var fr := Vector3(SWEEP_FWD_READY.x, SWEEP_FWD_READY.y * (1.0 + _fwd_down), SWEEP_FWD_READY.z * (1.0 - _fwd_back))
			var mz: Vector3 = (pp["t87"] as Node3D).get_meta("muzzle", Vector3.ZERO)
			var bh := SWEEP_FWD_BEHIND
			bh.z = maxf(bh.z, FWD_MUZZLE_BEHIND - T87_FP.z - mz.z * SWEEP_FWD_K)  # (a long gun's muzzle showed under the arm while stowed. A player on 0.7.13, NDIV-9J)
			(pp["root"] as Node3D).position = (bh * flip).lerp(fr * flip, smoothstep(0.55, 1.0, sw_e)) + sway * 0.3
			fold_pitch = 1.5
			swing = 1.0
		elif pp.has("t87"):  # (a pylon gun: out, the swing up into the corner as in third person; stowing, back out of view first)
			swing = MechV3.gun_fold(swing)
			var run := smoothstep(MechV3.PYLON_FOLD_END, 1.0, MechModel.servo_ease(deploy.x))
			if _pyl_out_path:
				# (the Developer 2026-10-22: "when you fixed their first person camera end rails being visible, they now dont
				# deploy as they did in third person": 1061eff9 folded the gun out of sight behind the eye (the old mast's
				# 275 deg flip) and then ran it 6.8 m forward from beside the head, the 57's too, whose plate never runs
				# forward on the machine. Now, coming out, it plays the machine's beats (MechV3.pose_t87): the arm swings
				# it up from behind the shoulder into the corner over the fold, nose up by the knuckle's PINT_FOLD and
				# levelling as it comes (no flip); then the 87-P's plate runs PYLON_RAIL_FWD forward (the 57's doesn't);
				# then the clamps carry it forward up the rail (_rail_tick). Stowing still retracts first (10-18, #4).)
				var k57o := String((pp["t87"] as Node3D).get_meta("kind", "t87")) == "ac57"
				var pre := PINTLE_MOUNT_READY + Vector3(0, 0, 0.0 if k57o else MechV3.PYLON_RAIL_FWD)
				(pp["root"] as Node3D).position = (PINTLE_MOUNT_STOWED * flip).lerp(pre * flip, smoothstep(0.0, 1.0, swing)).lerp(
					PINTLE_MOUNT_READY * flip, run) + sway * 0.3
			else:
				(pp["root"] as Node3D).position = (PINTLE_MOUNT_STOWED * flip).lerp(PINTLE_MOUNT_RETRACTED * flip, smoothstep(0.0, 1.0, swing)).lerp(
					PINTLE_MOUNT_READY * flip, run) + sway * 0.3
			# (both ways the same fold, so the two paths meet at rest)
			fold_pitch = lerpf(MechV3.PINT_FOLD, 1.5, smoothstep(0.0, 1.0, swing))
			swing = 1.0  # (the old mast's own swing (its yoke from PINTLE_STOW_DEG over the top) not played)
			if _fp_jian and not _fp_fwd[i]:  # (the F-4's top pintle: brought in and up from the corners, the Developer's pick)
				var rp := (pp["root"] as Node3D).position
				(pp["root"] as Node3D).position = Vector3(rp.x * (1.0 - _over_in), rp.y + _over_up, rp.z)
		else:
			(pp["root"] as Node3D).position = (PINTLE_MOUNT_STOWED * flip).lerp(PINTLE_MOUNT_READY * flip, ride) + sway * 0.3
		(pp["root"] as Node3D).position += tune_vec("pylons", side_key, "hand") * MechModel.servo_ease(deploy.x)  # (the poser's)
		if _rack_up[i] > 0.0:  # (THE PYLON HOLSTER: the pylon up over the shoulder for the hand, level, muzzle forward)
			var rku := SwordMoves.soft(_rack_up[i])
			(pp["root"] as Node3D).position = (pp["root"] as Node3D).position.lerp(FP_RACK_PYLON * flip + sway * 0.3, rku)
			fold_pitch = lerpf(fold_pitch if fold_pitch != INF else MechV3.PINT_FOLD, 1.5, rku)
			swing = lerpf(swing, 1.0, rku)  # (the yoke as a shown pylon gun's: an empty pylon's hidden one sits where it'll show)
		var pr := tune_vec("pylons", side_key, "rot")  # (and its turn, about the mount: the gun in its clamps; eased in with the deploy)
		var p_rt := pp["root"] as Node3D
		if not p_rt.has_meta("b0"):
			p_rt.set_meta("b0", p_rt.basis)
		p_rt.basis = Basis(Quaternion.from_euler(pr * (PI / 180.0)).slerp(Quaternion.IDENTITY, 1.0 - MechModel.servo_ease(deploy.x))) * (p_rt.get_meta("b0") as Basis)
		var away := 0.0
		if pp.has("t87") and _fp_jian and _pyl_model != null and is_instance_valid(_pyl_model):
			# (PINTLE AUTO works the forward layout's guns from the overhead (MechV3.auto_home): from the seat they run off out of view
			# and come back in the overhead's place, and back again after; round toward the side or behind, out of view)
			var sl: float = _pyl_model.pyl_slot[i]
			var want_fwd: bool = _sweep_fwd and sl < 0.0
			if want_fwd != _fp_fwd[i] and (deploy.x <= FP_LAYOUT_SWAP or _auto_off[i] >= 1.0):  # (just setting off, still behind the eye: PINTLE AUTO's word comes a tick or two after the deploy starts)
				_fp_layout(i, want_fwd)
			var aw_want := 1.0 if deploy.x >= 0.98 and (want_fwd != _fp_fwd[i] or sl > FP_AUTO_SIDE_U) else 0.0
			_auto_off[i] = move_toward(_auto_off[i], aw_want, dt / MechV3.JIAN_SLOT_T)
			away = smoothstep(0.0, 1.0, _auto_off[i] / FP_AUTO_GONE)
			if away > 0.0:  # (PINTLE AUTO: swinging off to the side or behind)
				(pp["root"] as Node3D).position += FP_AUTO_AWAY * flip * away
				fold_pitch = lerpf(fold_pitch if fold_pitch != INF else 1.5, -20.0, away)
		(pp["root"] as Node3D).visible = not (_v3_pylons and not pp.has("t87")) and away < 1.0  # (V3 / k89: a pylon with no gun (the sword's, an empty one) shows nothing from the seat: the old mast's empty cradle was drawn, 2026-10-18 audit)
		MechModel.pose_pintle(pp, swing, 1.5, minf(_kick[2 + i], 1.0), PINTLE_K)
		if fold_pitch != INF:
			(pp["yoke"] as Node3D).rotation.x = deg_to_rad(fold_pitch)
		# Damaged (Weapons.pintle_damage): a jammed gun sits off the line it should; torn off, gone.
		(pp["gun"] as Node3D).visible = _pdmg[i] != 2 and not pp.get("empty", false) and not pp.has("t87")
		if pp.has("t87"):  # (the pylon gun: torn off, gone; it rides back per round, the 57's barrel runs out and recoils)
			var g87 := pp["t87"] as Node3D
			g87.visible = _pdmg[i] != 2
			var k57 := String(g87.get_meta("kind", "t87")) == "ac57"
			var kp := minf(_kick[2 + i], 1.0)
			(g87.get_node("gun") as Node3D).position = Vector3(0, 0, kp * (0.08 if k57 else MechV3.PYLON_T87_STROKE))
			(g87.get_node("gun") as Node3D).rotation.x = 0.0 if k57 else deg_to_rad(MechV3.PYLON_T87_CLIMB) * kp
			if k57:
				(g87.get_node("gun/barrel") as Node3D).position = Vector3(0, 0, -MechV3.AC57_RUN * smoothstep(0.75, 1.0, MechModel.servo_ease(deploy.x)) + MechV3.AC57_RECOIL * kp)
		if pp.has("cradle"):
			(pp["cradle"] as Node3D).visible = _pdmg[i] != 2 and not _old_hidden
		# (the Developer 2026-10-22, "my machine gun pintles stutter a bit whilst turning": the jammed offset comes from
		# the physics tick (Weapons._pintles_update, 60 Hz); eased here per frame so it doesn't step between ticks)
		_pdmg_vis[i] = (_pdmg_off[i] as Vector2) if _pdmg[i] != 1 else (_pdmg_vis[i] as Vector2).lerp(_pdmg_off[i], 1.0 - exp(-25.0 * dt))
		if _pdmg[i] == 1:
			var off: Vector2 = _pdmg_vis[i]
			var dd := clampf(MechModel.servo_ease(deploy.x), 0.0, 1.0)
			(pp["yoke"] as Node3D).rotation.x += deg_to_rad(off.x) * dd
			(pp["yoke"] as Node3D).rotation.y = deg_to_rad(off.y) * dd
		else:
			(pp["yoke"] as Node3D).rotation.y = 0.0
		_fp_auto_lay(i, pp, away, dt)
		_heat[i] = maxf(_heat[i] - dt * MechModel.PINTLE_HEAT_COOL, 0.0)
		_soot[i] = maxf(_soot[i] - dt * MechModel.PINTLE_SOOT_FADE, 0.0)
		# (fine steps this close: the glow cools smoothly; only a change is sent)
		var fs := Vector2(snappedf(clampf(_heat[i], 0.0, 1.0), 0.02), snappedf(_soot[i], 0.05))
		if fs != _fire_sent[i]:
			_fire_sent[i] = fs
			(pp["bar_mi"] as GeometryInstance3D).set_instance_shader_parameter(&"fire_state", fs)
			(pp["tele_mi"] as GeometryInstance3D).set_instance_shader_parameter(&"fire_state", fs)
		if i == shield_side:
			_place_shield()
		if i == 0:
			_el = e
			_hl = h
		else:
			_er = e
			_hr = h
	_place_clingers(_hl, _hr, _el, _er)
	_gun_heat_tick()
	_pylons_tick()
	_rail_tick()
	if _ptrace != "":
		_pintle_trace.call_deferred(dt, p)  # (at the frame's end: the machine posed and placed for it)


## The Type-87s' barrel heat from the seat: the player's own machine's (MechModel.gun_heat), so the cockpit's
## hand guns and pylon 87-Ps glow as the external view's do. Sent on a change only.
var _heat_sent := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
func _gun_heat_tick() -> void:
	var src: MechModel = null
	if watch != null:
		src = watch if is_instance_valid(watch) else null  # (the watched machine's guns' heat)
	elif Game.weapons != null and Game.weapons.model != null:
		src = Game.weapons.model as MechModel
	if src == null:
		return
	var gh: PackedFloat32Array = src.gun_heat
	for k in 4:
		var hs := snappedf(gh[k], 0.02)
		if hs == _heat_sent[k]:
			continue
		var mi: MeshInstance3D = null
		if k < 2:
			mi = MechV3._rifle_mesh(_rifle[k]) if k < _rifle.size() else null
		elif k - 2 < pintles.size() and (pintles[k - 2] as Dictionary).has("t87"):
			mi = ((pintles[k - 2] as Dictionary)["t87"] as Node3D).get_node_or_null("gun/t87mi") as MeshInstance3D
		if mi != null and mi.material_override is ShaderMaterial:
			mi.set_instance_shader_parameter(&"barrel_heat", hs)
		_heat_sent[k] = hs


## The rifle turned so its bore (RIFLE_TIP's line, the rifle's -z) runs through the point under
## the reticle: the tracers then come out along the barrel, raised or lowered.
func _rifle_basis(i: int, h: Vector3, dt: float) -> Basis:
	var want := Vector3.FORWARD
	var w = Game.weapons
	if w != null and w.player != null and watch == null:
		var tgt: Vector3 = global_transform.affine_inverse() * (w.bore_point - _placed_origin)
		var bore := h + Vector3(0, _tip[i].y, 0)
		var v := tgt - bore
		if v.z < -12.0:  # ahead and not inside the gun: aim there (else straight ahead)
			want = v.normalized()
			var off := Vector2(want.x, want.y) / -want.z  # tangent of the swing off straight ahead
			if off.length() > tan(RIFLE_CONE):
				want = Vector3(0, 0, -1) + Vector3(off.x, off.y, 0).normalized() * tan(RIFLE_CONE)
	_aim_dir[i] = _aim_dir[i].lerp(want.normalized(), 1.0 - exp(-RIFLE_SLEW * dt)).normalized()
	return Basis.looking_at(_aim_dir[i], Vector3.UP)


var _pdmg := PackedInt32Array([0, 0])  # per pintle: 0 sound, 1 jammed, 2 torn off
var _pdmg_off: Array = [Vector2.ZERO, Vector2.ZERO]  # jammed: deg (pitch, yaw) off the line
var _pdmg_vis: Array = [Vector2.ZERO, Vector2.ZERO]  # (and as drawn: eased per frame)


## Weapons: the pintles' damage states and the jammed ones' offsets (deg).
func pintle_damage(states: PackedInt32Array, offs: Array) -> void:
	for i in 2:
		_pdmg[i] = states[i]
		_pdmg_off[i] = offs[i]


func kick(slot: String, i: int, strength: float) -> void:
	var k := (2 if slot == "pintles" else 0) + i
	_kick[k] = minf(_kick[k] + strength, 1.2)
	if slot == "arms":
		_jit[i] = Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), 0.0)
	if slot == "pintles" and (pintles[i] as Dictionary).has("t87") and strength < 0.5:
		_kick[k] = 1.0  # (a pylon 36 mm: the full stroke each round, home before the next: MechV3.PYLON_T87_STROKE; till 2026-11-11 it added up and never came home, no visible kick)
	elif slot == "pintles":
		_kick[k] = 1.0  # a full slam back on every 120 mm round
		_heat[i] = minf(_heat[i] + MechModel.PINTLE_HEAT_SHOT, 1.3)
		_soot[i] = minf(_soot[i] + MechModel.PINTLE_SOOT_SHOT, 1.0)


## World position of a gun's muzzle.
func muzzle(slot: String, i: int, alt := false) -> Vector3:
	# Use the origin we were placed with: if the world recentred since, Game.origin has moved.
	if slot == "pintles":
		if (pintles[i] as Dictionary).has("t87"):
			var g87 := (pintles[i] as Dictionary)["t87"] as Node3D
			var kind := String(g87.get_meta("kind", "t87"))
			return (g87.get_node("gun/barrel") as Node3D).to_global(MechV3._yoke_muzzle(g87, kind, alt and kind == "t87")) + _placed_origin  # (the F-4's gun arm: the hand Type 87's own muzzle)
		return (pintles[i]["bar"] as Node3D).to_global(MechModel.PINTLE_MUZZLE * PINTLE_K) + _placed_origin
	return _rifle[i].to_global(_tip2[i] if alt else _tip[i]) + _placed_origin  # (each hand's own gun's: list item 40)


## Arm rifle i's ejection port (world) and its outward side and bore directions ([port, side,
## fwd]): where its spent cases fly from.
func rifle_port(i: int) -> Array:
	var b := _rifle[i].global_transform.basis.orthonormalized()
	return [_rifle[i].to_global(_port[i]) + _placed_origin, -b.x if i == 0 else b.x, -b.z]  # out of the outer side


## Stretch a unit-length box between two points.
## Two-bone IK, shoulder s to wrist w at the bones' own lengths: [the shoulder (slid in along the line when
## w is out of reach), the elbow (bent toward hint)].
func _ik(s: Vector3, w: Vector3, hint: Vector3, side: float) -> Array:
	var a := UPPER_LEN
	var b := SLIM_LEN
	var d := w - s
	var reach := (a + b) * 0.995
	if d.length() > reach:
		s = w - d.normalized() * reach
		d = w - s
	var l := clampf(d.length(), absf(a - b) + 0.05, reach)
	var dn := d.normalized()
	var perp := hint - dn * hint.dot(dn)
	perp = perp.normalized() if perp.length_squared() > 0.0001 else Vector3(side * 0.6, -0.8, 0.0)
	var ca := clampf((a * a + l * l - b * b) / (2.0 * a * l), -1.0, 1.0)
	return [s, s + (dn * ca + perp * sqrt(1.0 - ca * ca)) * a]


## A bone's mesh from a to b at its own length (no stretch), rolled so its +y is as near `up` as it goes.
func _bone(mi: MeshInstance3D, a: Vector3, b: Vector3, up: Vector3) -> void:
	var z := (b - a).normalized()
	var y := up - z * up.dot(z)
	if y.length_squared() < 0.0001:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	var x := y.cross(z).normalized()
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)


## The machine's livery on the cockpit's arms and fists (MechV3's palette, style_state "v3_P": lt the
## armour, dk the plates, fr the frame): the Developer 2026-10-16, the arms must take the livery.
## THE MACHINE'S OWN ARMS from the seat (the Developer 2026-11-11: "use the newer mech model"): its upper arms and forearms
## (MechV3's parts, "arm<l|r>" / "fore<l|r>", each hanging down its bone's -y from the joint) turned into the cockpit's bone frame
## (_bone: centred, along +z to the next joint, +y up: the part's front, -z, which faces up with the arm raised ahead) and sized to
## the cockpit's lengths: the forearm at its own proportions, the upper arm (mostly off the view) stretched along to UPPER_LEN.
## Cached per part. OFF (the Developer 2026-11-12: "those dont match, youve got the wrist blocks sticking out a random angle, use the
## original arm model with that better hand"): the cockpit's own forearm and upper arm, with the machine's hand on a sword (_own_hand).
const OWN_ARMS := false
static var _own_cache := {}
static func own_bone(src: Mesh, length: float, cross_k: float) -> ArrayMesh:
	var key := [src.get_instance_id(), length, cross_k]
	if _own_cache.has(key):
		return _own_cache[key]
	var ab := src.get_aabb()
	var c := ab.get_center()
	var kz := length / maxf(ab.size.y, 0.01)
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nv := PackedVector3Array()
		nv.resize(v.size())
		for j in v.size():
			var q := v[j] - c
			nv[j] = Vector3(-q.x * cross_k, -q.z * cross_k, -q.y * kz)
		arr[Mesh.ARRAY_VERTEX] = nv
		if arr[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nn := PackedVector3Array()
			nn.resize(n.size())
			for j in n.size():
				nn[j] = Vector3(-n[j].x / cross_k, -n[j].z / cross_k, -n[j].y / kz).normalized()
			arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_own_cache[key] = out
	return out


func set_palette(P: Dictionary, held := {}, mat: Material = null, parts := {}, mdl: MechModel = null) -> void:
	if P.is_empty():
		return
	var fr: Color = P.get("fr", SLIM_COLS["fr"])
	_cols = {"lt": P.get("lt", SLIM_COLS["lt"]), "dk": P.get("dk", SLIM_COLS["dk"]), "fr": fr, "gr": MechV2.line(fr)}
	if mat != null:
		_arm_mat = mat
	_mach_mat = _arm_mat
	if mdl != null:
		for smi in mdl.style_state.get("finger_mis", []):
			if smi is MeshInstance3D and (smi as MeshInstance3D).material_override != null:
				_mach_mat = (smi as MeshInstance3D).material_override
				break
	if not FP_TILES_OFF:
		_mach_mat = fp_tile_mat(FP_ARM_TILE)
		_hand_mat = fp_tile_mat(FP_HAND_TILE)
	for i in _fore.size():
		if SLIM:
			_fore[i].mesh = _textured(WeaponMeshes.glb_mesh(SLIM_GLB, _cols))
			_upper[i].mesh = _textured(WeaponMeshes.glb_mesh(UPPER_GLB, _cols))
			var k := "l" if i == 0 else "r"
			if parts.has("fore" + k) and parts.has("arm" + k):
				var fk := SLIM_LEN / maxf((parts["fore" + k] as Mesh).get_aabb().size.y, 0.01)
				if OWN_ARMS:
					_fore[i].mesh = own_bone(parts["fore" + k], SLIM_LEN, fk)
					_upper[i].mesh = own_bone(parts["arm" + k], UPPER_LEN, fk)
				var hm: ArrayMesh = TsfHands.baked(mdl, parts, k) if mdl != null and OWN_HANDS else null
				if hm != null:
					_own_make(i, hm, TsfHands.posed_fist(mdl, k), fk, TsfHands.table(mdl)[k])
					for ps in ["knife", "support", "fist"]:
						var pm: ArrayMesh = TsfHands.baked(mdl, parts, k, ps)
						if pm != null:
							_own_make_pose(i, ps, pm, TsfHands.posed_fist(mdl, k, ps), fk, TsfHands.table(mdl)[k])
					_gun_hands_make(i, mdl, parts)
			if _mach_mat != null:
				_fore[i].material_override = _mach_mat
				_upper[i].material_override = _mach_mat
		if _fists[i] != null:
			_fists[i].mesh = WeaponMeshes.glb_mesh(FIST_GLB[1 if i == 0 else 0], _cols)
			if _cradle != null:
				_cradle.mesh = WeaponMeshes.glb_mesh(CRADLE_GLB, _cols)
				if _arm_mat != null:
					_cradle.material_override = _arm_mat
			if _arm_mat != null:
				_fists[i].material_override = _arm_mat
	# (the rifle's hand in the machine's own paint, as the model's: it was the default paint, so the gun
	# hand and the empty fist didn't match each other or the machine: the Developer 2026-10-16)
	# (the fingers round a non-baked rifle's grip: the frame's colour and the armour's, as the model's
	# hand_boxes, in the same material as the fists: they were a fixed lighter grey, 2026-10-16)
	if _hand_h[0] or _hand_h[1]:
		for i in _rifle.size():
			var hm := _rifle[i].get_node_or_null("hand") as MeshInstance3D
			if hm != null:
				hm.mesh = WeaponMeshes.hand_mesh(_rtype(i), i == 0, fr, P.get("lo", P.get("lt", SLIM_COLS["lt"])))  # (each hand's own gun's)
				if _arm_mat != null:
					hm.material_override = _arm_mat
	if not held.is_empty() and i_baked():
		for i in _rmi.size():
			var left := i == 0
			var rtype := _rtype(i)
			_rmi[i].mesh = WeaponMeshes.held_mesh(rtype, 1.0, left, held)
			_mags[i] = [_rmi[i].mesh, WeaponMeshes.held_mesh(rtype, 1.0, left, held, false)]


func i_baked() -> bool:
	return not _rmi.is_empty()


func _limb(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var z := b - a
	var len := z.length()
	var zn := z / maxf(len, 0.001)
	var x := Vector3.UP.cross(zn).normalized()
	var y := zn.cross(x)
	mi.transform = Transform3D(Basis(x, y, zn * (len / float(mi.get_meta("len0", 1.0)))), (a + b) * 0.5)


## An arm's armour box: the TSF's own surface detail (MechModel's merged-part mesh and
## shaders/mech.gdshader: panel seams, rivets, chipped edges, grime), `size.z` its rest length
## (_limb stretches it from there, so the panels keep near their real size).
func _armour_box(parent: Node3D, size: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.layers = 2  # only the main sensor draws the first-person arms
	mi.mesh = MechModel._merge([["b", size, Transform3D.IDENTITY, Color(c, 1.0)]])
	mi.material_override = MechModel.armour_material(null)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("len0", size.z)
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.layers = 2  # only the main sensor draws the first-person arms
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Vertex colours, lit like the rest of the arms.
func _vmat() -> StandardMaterial3D:
	var m := _mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.6
	m.metallic = 0.4
	return m


# --- The Type-79 (SwordCqb) ---------------------------------------------------------------------
var _sw_mi: MeshInstance3D
const FP_VFOV := 58.0  # degrees: the cockpit view's height (its 74 horizontal at 16:9: Cockpit.fov_base is horizontal)
const FP_TOP_IN := 1.0  # the overhead grip's lower fist this far up to the view's top edge (1: on it)
const FP_TOP_FWD := 0.35  # brought forward this much a metre it's brought down (the arms bent, out of the way)
var _top_drop := 0.0
var _sw_hands: Array = []  # sensor space: the palms on the grip (from the machine's own model)


## The sword from the seat: shown at `world` (render space: the hidden model's sword node), the hands
## going to `palms` (render space), or hidden (on false): the rifles back in the hands. off_k: how much of
## SWORD_FP_OFFSET (eased in as the draw brings it down, out as the sheathe takes it up to the pylon).
## brace (0..1, NOE's stance) blends it to the cockpit's own NOE brace (BRACE_GRIP / BRACE_DOWN: low in the
## corner on its side, side -1 left, the blade out to that side and back, 45 degrees down: the Developer
## 2026-10-15; the real brace is down at the hip, out of the sensor's sight), the fists on its grip.
const BRACE_GRIP := Vector3(4.4, -3.3, -6.6)  # sensor space, the right side (x mirrored): low in the corner (2026-10-15)
const BRACE_OUT := Vector3(1.0, 0.0, 0.15)  # the blade's way out across the ground (right; x mirrored) ...
const BRACE_DOWN := 82.0  # ... and this far below level: pointing down (NOE's default hold, 2026-10-16) ...
const BRACE_DOWN_UP := 10.0  # ... held out (that side's button held) nearly level
const BRACE_ARM_OUT := Vector3(3.2, 1.6, 0.5)  # (held out: the grip this much further out to the side, up, back)
const BRACE_SWAP := 0.35  # s: across to the other side (the blade swung up over the front and down)
const BRACE_SWAP_LIFT := 55.0  # degrees above the low hold at the middle of the swap
const BRACE_SWAP_RISE := 2.2  # m the grip comes up at the middle of the swap
const FP_SWEEP_DOWN := 32.0  # degrees below level the blade swings in NOE's sweep (low across the corner)
const FP_SWEEP_GRIP := Vector3(0.8, -0.4, -1.0)  # (and the grip out a touch, ahead: x mirrored)
var _side_k := 1.0  # (eased: -1 left .. 1 right)
var _up_k := 0.0  # (eased: 0 low .. 1 raised)


func sword_view(on: bool, world: Transform3D, palms: Array, off_k := 1.0, left_on := true, brace := 0.0, side := 1.0, raised := false, sweep := -1.0) -> void:
	if not on:
		if _sw_mi != null:
			_sw_mi.visible = false
		_sw_hands = []
		if weapon_key.begins_with("sword"):
			weapon_key = ""
		return
	_sw_make()
	_sw_mi.visible = true
	var inv := global_transform.affine_inverse()
	var off := SWORD_FP_OFFSET * clampf(off_k, 0.0, 1.0)
	if sw_hand == 0 and not left_on:
		off.x = -off.x  # (one-handed in the left: the offset on its own side)
	var xf := inv * world
	xf.origin += off
	# (the side and the hold eased: a swap swings it across, the raise lifts it: the Developer 2026-10-15)
	var fdt := get_process_delta_time()
	if brace <= 0.0:
		_side_k = side
		_up_k = 1.0 if raised else 0.0
	_side_k = move_toward(_side_k, side, fdt * 2.0 / BRACE_SWAP)
	_up_k = move_toward(_up_k, 1.0 if raised else 0.0, fdt / 0.25)
	var mid := 1.0 - absf(_side_k)  # (1 at the middle of a swap)
	var sk := _side_k if absf(_side_k) > 0.001 else 0.001
	if brace > 0.0:
		var h := (BRACE_OUT * Vector3(sk, 1, 1))
		h = h.normalized() if h.length_squared() > 0.0001 else Vector3.BACK
		var dn := deg_to_rad(lerpf(BRACE_DOWN, BRACE_DOWN_UP, SwordMoves.soft(_up_k)) - BRACE_SWAP_LIFT * sin(PI * 0.5 * mid))
		# (NOE's sweep, the Developer 2026-11-07: the blade wound back behind, swung round the side low across the corner to
		# out ahead, and back: SwordMoves.sweep's, in the cockpit's corner)
		var sw_k := 0.0
		if sweep >= 0.0:
			var sv := _sweep_view(sweep, signf(sk))
			sw_k = sv[2]
			h = h.lerp(sv[0], sw_k).normalized()
			dn = lerpf(dn, float(sv[1]), sw_k)
		var d := (h * cos(dn) + Vector3.DOWN * sin(dn)).normalized()
		var ref := Vector3.FORWARD.lerp(Vector3.UP, sw_k).normalized()
		var z := (ref - d * ref.dot(d)).normalized()  # (the blade's curve leaning ahead, into view; up, in the sweep)
		var ok := SwordMoves.soft(_up_k)
		var grip := Vector3((BRACE_GRIP.x + BRACE_ARM_OUT.x * ok) * sk, BRACE_GRIP.y + BRACE_SWAP_RISE * mid + BRACE_ARM_OUT.y * ok, BRACE_GRIP.z + BRACE_ARM_OUT.z * ok)
		grip += FP_SWEEP_GRIP * Vector3(signf(sk), 1, 1) * sw_k
		var bx := Transform3D(Basis(d.cross(z).normalized(), d, z).scaled(Vector3.ONE * MechV3.sword_scale), grip)
		xf = xf.interpolate_with(bx, clampf(brace, 0.0, 1.0))
	# (2026-10-18, the Developer: "the cockpit arms for first person overhead need redoing ... we should see the lower fist
	# and bottom of sword hilt ... arm can be assumed to be bent so not directly in the way taking up all the cockpit
	# screen": a grip above the view (the overhead's high guard) is brought down and forward so its lower fist sits just
	# inside the top of the view, the blade at the same angle up and back; the hands with it, the elbows bent out)
	var top_k := 0.0
	if brace <= 0.0:
		var low := Vector3.INF
		for nm in ["fist_l", "fist_r"]:
			var fp: Vector3 = xf * (_sw_mi.get_node(nm) as Node3D).position
			if not low.is_finite() or fp.y < low.y:
				low = fp
		var depth := maxf(-low.z, 1.0)
		var top_y := depth * tan(deg_to_rad(FP_VFOV * 0.5)) * FP_TOP_IN
		var over := low.y - top_y
		_top_drop = move_toward(_top_drop, maxf(over, 0.0), fdt * 30.0)
		if _top_drop > 0.0:
			top_k = _top_drop
			xf.origin += Vector3(0, -_top_drop, -_top_drop * FP_TOP_FWD)
	_sw_brace = clampf(brace, 0.0, 1.0)
	_sw_side = signf(sk)
	side = _sw_side
	weapon_key = "sword_noe" if _sw_brace > 0.5 else ("sword2h" if left_on and palms.size() > 1 else "sword1h")
	var t_x := tune_xf(weapon_key, xf.origin)  # (the poser's: the sword moved / turned about its grip, the hands with it)
	xf = t_x * xf
	_sw_mi.transform = xf
	MechV3._place_fists(_sw_mi)
	(_sw_mi.get_node("fist_l") as Node3D).visible = false  # (the cockpit's own fists hold it: _fist_place)
	(_sw_mi.get_node("fist_r") as Node3D).visible = false
	_sw_left_on = left_on
	_sw_hands = []
	for i in palms.size():
		var hp: Vector3 = inv * (palms[i] as Vector3) + off
		hp += Vector3(0, -top_k, -top_k * FP_TOP_FWD)
		if brace > 0.0:  # (the hands where its fists are on the grip: the brace side's hand by the guard, the other on the pommel)
			var guard_hand := (i == 1) == (side > 0.0)
			var fist := _sw_mi.get_node("fist_r" if guard_hand else "fist_l") as Node3D
			hp = hp.lerp(xf * fist.position, clampf(brace, 0.0, 1.0))
		else:
			hp = t_x * hp
		_sw_hands.append(hp)


## VR (scripts/vr_swords.gd): hand i's sword at xf and its palm at `palm` (both this node's own space), `second`: the left one of two.
var vr_held: Array[bool] = [false, false]


func vr_sword(i: int, second: bool, xf: Transform3D, palm: Vector3) -> void:
	if second:
		if _sw2_mi == null:
			sword2_view(true, Transform3D.IDENTITY, Vector3.ZERO)
		_sw2_mi.visible = true
		_sw2_mi.transform = xf
		_sw2_hand = palm
		return
	_sw_make()
	_sw_mi.visible = true
	_sw_mi.transform = xf
	sw_hand = i
	_sw_left_on = false
	_sw_brace = 0.0
	_top_drop = 0.0
	_sw_hands = [palm, palm]
	weapon_key = "vr_sword"


## The second sword from the seat (dual swords): shown at `world` (render space), the left palm to `palm`,
## SWORD_FP_OFFSET mirrored; or hidden (on false).
var _up2_k := 0.0


## NOE's sweep in the cockpit's corner at u (SwordMoves "sweep"), side +1 right / -1 left: [the blade's way out across
## the ground, how far below level (rad), its weight against the brace].
func _sweep_view(u: float, side: float) -> Array:
	var a: float  # (degrees round from behind)
	if u < SwordMoves.SWEEP_IN:
		a = lerpf(90.0, 30.0, SwordMoves.span(u, 0.0, SwordMoves.SWEEP_IN))
	elif u < SwordMoves.SWEEP_OUT:
		a = lerpf(30.0, 158.0, SwordMoves.span(u, SwordMoves.SWEEP_IN, SwordMoves.SWEEP_OUT))
	else:
		a = lerpf(158.0, 90.0, SwordMoves.span(u, SwordMoves.SWEEP_OUT, 1.0))
	var k := SwordMoves.soft(u / 0.12) * SwordMoves.soft((1.0 - u) / 0.3)
	return [Vector3(sin(deg_to_rad(a)) * side, 0.0, cos(deg_to_rad(a))), deg_to_rad(FP_SWEEP_DOWN), k]


func sword2_view(on: bool, world: Transform3D, palm: Vector3, off_k := 1.0, brace := 0.0, raised := false, sweep := -1.0) -> void:
	if not on:
		if _sw2_mi != null:
			_sw2_mi.visible = false
		_sw2_hand = Vector3.INF
		return
	if _sw2_mi == null:
		_sw2_mi = MeshInstance3D.new()
		_sw2_mi.layers = 2  # (as the arms: the cockpit's own, no other camera's)
		_sw2_mi.mesh = MechV3.sword()[0]
		_sw2_mi.material_override = MechV3.sword()[1]
		_sw2_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sw2_mi)
	_sw2_mi.visible = true
	var inv := global_transform.affine_inverse()
	var off := SWORD_FP_OFFSET * Vector3(-1, 1, 1) * clampf(off_k, 0.0, 1.0)
	var xf := inv * world
	xf.origin += off
	# (NOE: the cockpit's own brace for it, as the first's (sword_view) mirrored to the left: low in the corner,
	# out to the side or pointing down, the Developer 2026-10-17)
	_up2_k = move_toward(_up2_k, 1.0 if raised else 0.0, get_process_delta_time() / 0.25)
	var bx := Transform3D.IDENTITY
	if brace > 0.0:
		var hdir := (BRACE_OUT * Vector3(-1, 1, 1)).normalized()
		var dn := deg_to_rad(lerpf(BRACE_DOWN, BRACE_DOWN_UP, SwordMoves.soft(_up2_k)))
		var sw_k := 0.0
		if sweep >= 0.0:  # (NOE's sweep, as the first's in sword_view, on the left)
			var sv := _sweep_view(sweep, -1.0)
			sw_k = sv[2]
			hdir = hdir.lerp(sv[0], sw_k).normalized()
			dn = lerpf(dn, float(sv[1]), sw_k)
		var d := (hdir * cos(dn) + Vector3.DOWN * sin(dn)).normalized()
		var ref := Vector3.FORWARD.lerp(Vector3.UP, sw_k).normalized()
		var z := (ref - d * ref.dot(d)).normalized()
		var ok := SwordMoves.soft(_up2_k)
		var grip := Vector3(-(BRACE_GRIP.x + BRACE_ARM_OUT.x * ok), BRACE_GRIP.y + BRACE_ARM_OUT.y * ok, BRACE_GRIP.z + BRACE_ARM_OUT.z * ok)
		grip += FP_SWEEP_GRIP * Vector3(-1, 1, 1) * sw_k
		bx = Transform3D(Basis(d.cross(z).normalized(), d, z).scaled(Vector3.ONE * MechV3.sword_scale), grip)
		xf = xf.interpolate_with(bx, clampf(brace, 0.0, 1.0))
	var t2 := tune_xf("dual_sword", xf.origin)  # (the poser's)
	xf = t2 * xf
	_sw2_mi.transform = xf
	_sw2_hand = t2 * (inv * palm + off)
	if brace > 0.0:
		_sw2_hand = _sw2_hand.lerp(bx * Vector3(0, MechV3.SWORD_UP, 0), clampf(brace, 0.0, 1.0))


## The rifles on the hips (Weapons.holstered_arm), per arm: that hand empty, the arm down out of view.
var holstered := [false, false]
var _two_gun := false  # (one gun in both hands, the Type 87 Support: the left hand under its fore-end, _two_support)
var _two_support := Vector3.ZERO
var onehand := PackedFloat32Array([0.0, 0.0])  # (the machine's one-handed firing stance per gun, MechModel.onehand: a little held out, FP_ONEHAND)
const FP_ONEHAND := Vector3(0.12, 0.08, -0.45)  # m (x toward the middle) the cockpit's gun is held out, firing it alone: subtle
var _hold_k := [0.0, 0.0]
var _py_mi: MeshInstance3D
var fist_hand: Array[Vector3] = [Vector3.INF, Vector3.INF]  # sensor space: a punching fist (HandGrab; INF: the guard)
var _fists: Array[MeshInstance3D] = [null, null]
## The machine's own hands on the sword's grip (the Developer 2026-11-12: "improve first person cockpit wrists and hands for swords, its
## the old model and very ugly"): its palm and fingers closed in TsfHands' "sword" pose, baked rigid (TsfHands.baked), at the cockpit
## arms' size, in place of the cockpit's fp_fist on a grip. Each: [its MeshInstance3D, posed_fist's hole, the scale, the back of the
## hand (hand frame)]; empty with a model with no hands table (the fp_fist then).
var _own_hand: Array = [[], []]
## The machine's hand in its other poses (TsfHands "knife": the Type-65 held; "support": the open hand under a two-handed gun), as
## _own_hand: pose -> [MeshInstance3D, posed_fist, scale, back of the hand, fingers to wrist]. And the knife on the machine's hand.
var _own_pose: Array = [{}, {}]
var _knife_own: Array = [null, null]
## (2026-11-14, the Developer: first person back as it was: the cockpit's own fists on the grip, not the machine's hands)
const OWN_HANDS := true  # (2026-11-14, the Developer: "use the properly skeletonised hands with finger bones": TsfHands' hands on the grips, the cockpit's own positions)
var _own_up: Array[Vector3] = [Vector3.UP, Vector3.UP]
## The machine's own hands on the guns (the Developer 2026-11-15: "put in the true skeleton hands for gun poses too, like swords and
## shields", "make the default hand position as it is in its third person, but allow it as a first person only, so I edit and it doesnt
## muck third person up"): third person's grip on the gun (its fingers and the hand's place on the gun mesh) COPIED once into
## data/fp_gun_grip.json (--fp-snap-grip writes it), then read only from there: third person changing never moves these. The cockpit
## poser moves them as ever (the hand with its gun, state gun / gun_2h). Per side: pose ("gun" / "gun2h") -> [MeshInstance3D on the
## rifle node, the hand's frame in the gun mesh's]. --fp-gun-hands-off: the old fingers in the gun's mesh.
const GUN_GRIP_JSON := "res://data/fp_gun_grip.json"
static var _gun_grips := {}
var _gun_hand: Array = [{}, {}]
var grab_hand := Vector3.INF  # sensor space: the grabbing palm (HandGrab; INF: not)
var grab_i := 0  # (the hand grabbing: 0 left, 1 right)
var _sw2_mi: MeshInstance3D  # (dual swords: the second, in the left hand)
var _sw2_hand := Vector3.INF  # sensor space: the left palm on its grip (INF: no second sword)
var sw_hand := 1  # the hand the sword's in (MechModel.sword_hand: main._sword_fp)
var knife_hand := -1  # the Type-65 in that fist (CqbKnife): forward along the thumb
var knife_wrist := Vector2.ZERO  # Type-65 yaw and pitch in the sensor frame, in degrees before mirroring.
var knife_tilt := 0.0  # (0..1, CqbKnife: the stab going in) the blade tipped forward KNIFE_TILT so it's seen going in
## How far the blade tips forward at the bottom of a stab (degrees; 0: straight down, out of the view).
## --knife-tilt=<deg> for the comparison shots.
static var KNIFE_TILT := 0.0
var _sw_left_on := true  # (sword_view: the left hand on the grip)
var _sw_brace := 0.0  # (sword_view: NOE's brace blend, and its side: the forearms come up from below then)
var _sw_side := 1.0  # sensor space: the left palm on a grab (HandGrab; INF: not)
var _py_hand := Vector3.INF  # sensor space: the right palm reaching for the pylon's hilt (INF: not)
var py_i := 1  # the arm reaching for it: the right, or the left reaching across when the right holds its rifle (the Developer 2026-11-18, main._sword_fp)


## The Type-79 still on its pylon, coming up over the shoulder for the hand (render space), and the
## right palm on its way to it; or hidden (on false).
func pylon_view(on: bool, world: Transform3D, palm: Vector3) -> void:
	if not on:
		if _py_mi != null:
			_py_mi.visible = false
		_py_hand = Vector3.INF
		return
	if _py_mi == null:
		_py_mi = MeshInstance3D.new()
		_py_mi.layers = 2
		_py_mi.mesh = MechV3.sword()[0]
		_py_mi.material_override = MechV3.sword()[1]
		_py_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_py_mi)
	_py_mi.visible = true
	var inv := global_transform.affine_inverse()
	_py_mi.transform = inv * world
	_py_hand = inv * palm


## The streamlined forearm (SLIM_GLB) as one vertex-coloured mesh, loaded once.
static func slim_forearm() -> ArrayMesh:
	if _slim == null:
		_slim = WeaponMeshes.glb_mesh(SLIM_GLB, SLIM_COLS)
	return _slim


## The empty hand's fist (MechV3's sword fist, the cockpit arms' colours) at h, knuckles along the
## forearm's line (e -> h), the palm down.
## The cockpit fist on arm i (fm 1: an empty hand, h where the knuckles go, along the forearm's line;
## fm 2: on the sword's grip at h, the fingers' channel along the handle, the back of the hand away from it).
## Returns its wrist (the forearm ends there).
## The cockpit's sword (hidden until drawn): its mesh, and two marks on its grip where the hands go (MechV3's
## fist places: the cockpit's own fists hold it, so no fist meshes of its own).
func _sw_make() -> void:
	if _sw_mi != null:
		return
	_sw_mi = MeshInstance3D.new()
	_sw_mi.layers = 2  # (as the arms: on the world's layer the EXT CAM drew the cockpit's blade beside the machine's, a player 2026-12-24)
	_sw_mi.mesh = MechV3.sword()[0]
	_sw_mi.material_override = MechV3.sword()[1]
	_sw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sw_mi.visible = false
	add_child(_sw_mi)
	for i in 2:
		var f := Node3D.new()
		f.name = "fist_l" if i == 0 else "fist_r"
		_sw_mi.add_child(f)


## Fist i (hidden until a hand is empty / on a grip), with the Type-65 ready in it (hidden).
func _fist_make(i: int) -> void:
	if _fists[i] != null:
		return
	var f := MeshInstance3D.new()
	f.layers = 2
	f.mesh = fp_fist(i == 0) if _cols == SLIM_COLS else WeaponMeshes.glb_mesh(FIST_GLB[1 if i == 0 else 0], _cols)
	if _arm_mat != null:  # (the machine's own armour material, as its fists outside: the same colours)
		f.material_override = _arm_mat
	else:
		var fmat := _vmat()
		fmat.roughness = 0.85
		fmat.metallic = 0.0
		f.material_override = fmat
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.visible = false
	add_child(f)
	_fists[i] = f
	var kn := MeshInstance3D.new()
	kn.name = "knife"
	kn.layers = 2
	kn.mesh = MechV3.knife()[0]
	kn.material_override = MechV3.knife()[1]
	kn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kn.visible = false
	f.add_child(kn)


## Everything the CQB module shows from the seat made now, hidden (the Developer 2026-10-16: the FPS dipped
## in melee: the fists, the cockpit sword and the knife were built, and their pipelines compiled, the first
## time each was needed mid-fight); main.gd calls it before the warm-up draws the scene once.
func prewarm() -> void:
	for i in 2:
		_fist_make(i)
	_sw_make()


## The open left hand under a two-handed gun (the Developer 2026-11-09: "wrist facing up, fingers around the barrel or grip ... open handed,
## not a fist"; tools/blender/fp_fist.py --cradle): its palm up against the gun's underside at h, the fingers across the gun and up its far side.
var _cradle: MeshInstance3D
const CRADLE_GLB := "res://assets/tsf/fp/box/fp_cradle_l.glb"
const CRADLE_PALM := Vector3(0.0, -0.34, -0.55)  # (the middle of the palm's face, in the hand's own units from the wrist)


func _cradle_place(h: Vector3, e: Vector3) -> Vector3:
	if _cradle == null:
		_cradle = MeshInstance3D.new()
		_cradle.layers = 2
		_cradle.mesh = WeaponMeshes.glb_mesh(CRADLE_GLB, _cols)
		_cradle.material_override = _arm_mat if _arm_mat != null else _vmat()
		_cradle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_cradle)
	_cradle.visible = true
	var gun: Basis = _rifle[1].basis
	var up := gun.y.normalized()
	var along := gun.z.normalized()
	var reach := h - e
	reach -= up * reach.dot(up) * 0.7  # (nearly flat under the gun)
	reach -= along * reach.dot(along) * CRADLE_ACROSS  # (mostly across it: the forearm's own slant keeps the rest)
	var fingers := reach.normalized()
	var z := -fingers
	var right := gun.x.normalized()
	var y := -(up * cos(CRADLE_ROLL) + right * sin(CRADLE_ROLL))  # (the fist's +y is the back of the hand: down and out, the palm up against the gun's near corner)
	var b := Basis(y.cross(z).normalized(), y, z).orthonormalized()
	var wrist := h - b * (CRADLE_PALM * FIST_K)
	_cradle.transform = Transform3D(b.scaled(Vector3.ONE * FIST_K), wrist)
	(_placed[0] as Array).append(_cradle)
	return wrist


const CRADLE_ACROSS := 0.2  # (1: square across the gun; 0: along the forearm: mostly along, so the fingers are seen, up the gun's near side)
const CRADLE_ROLL := 0.6  # rad the palm's turned in toward the gun
const CRADLE_AT := Vector3(-0.62, 0.3, -0.3)  # gun x; on two_support's y and z: at its near lower corner, where the seat can see it


func _fist_place(i: int, h: Vector3, e: Vector3, fm: int) -> Vector3:
	_fist_make(i)
	var f := _fists[i]
	if i == 0 and _cradle != null:
		_cradle.visible = false
	if fm == 4:
		f.visible = false
		# (the machine's hand this arm showed last, the empty fist or a sword's grip, off too: it stayed where it was last put, a
		# second hand floating in the view beside the gun's support hand. A player on 0.7.8, the Type 87 Support and a sword on each
		# pylon, H + clicks and 5 + clicks back and forth)
		_own_hide(i)
		var cw := _cradle_place(h, e)
		if (_own_pose[i] as Dictionary).has("support"):  # (the machine's open hand where the cockpit's cradle was, on the same wrist)
			_cradle.visible = false
			var cb := _cradle.transform.basis.orthonormalized()
			_own_frame(i, "support", -cb.z, cb.y, cw)
		return cw
	f.visible = true
	_own_hide(i)
	var fwd := (h - e).normalized()
	var b: Basis
	var wrist: Vector3
	if fm >= 2:
		# (the channel (local x) along the handle; the wrist back toward the forearm, square to the handle)
		# (the thumb toward the blade: the right fist's thumb is on its -x, the left's (mirrored) on its +x.
		# NOE's brace (the Developer's sketch): the hand by the guard grips reversed, its thumb to the pommel)
		var a: Vector3
		if fm == 4:  # (the one gun's underside: the channel along the gun, the thumb toward the muzzle, the wrist below it toward the elbow)
			a = -_rifle[1].basis.z.normalized()
		elif fm == 3:  # (the shield's handle bar: the shield's own x; the thumb ahead, up the bar away from the seat)
			a = (_shield_xf().basis * Vector3.RIGHT).normalized()
			if a.dot(Vector3.BACK) * (1.0 if i == 1 else -1.0) < 0.0:
				a = -a
		else:
			var smi := _sw2_mi if (i == 0 and _sw2_hand != Vector3.INF and _sw2_mi != null) else _sw_mi
			a = smi.transform.basis.y.normalized()
			var thumb_up := 1.0 if i == 0 else -1.0
			if _sw_brace > 0.5 and (i == 1) == (_sw_side > 0.0) and _up_k < 0.5:
				thumb_up = -thumb_up  # (pointing down: the reverse grip, the blade out of the fist's bottom)
			a *= thumb_up
		var back := -(fwd - a * fwd.dot(a))
		back = back.normalized() if back.length_squared() > 0.0001 else Vector3.BACK
		if (fm == 2 or fm == 3) and not (_own_hand[i] as Array).is_empty():
			f.visible = false
			return _own_place(i, h, a * (1.0 if i == 0 else -1.0), back)
		var y := back.cross(a).normalized()
		b = Basis(a, y, back)
		wrist = h + back * (-FIST_GRIP_Z * FIST_K)
	else:
		b = Basis.looking_at(fwd, Vector3.UP)  # (the knuckles along the punch, the back of the hand up)
		if i == knife_hand:  # (the point leaves the thumb side of the fist)
			# Aim the thumb in sensor space. Using last frame's elbow as
			# the blade frame made the arc drift as the arm straightened.
			var mirror := 1.0 if i == 1 else -1.0
			var line := Basis(Vector3.UP, mirror * deg_to_rad(knife_wrist.x)) * Basis(Vector3.RIGHT, deg_to_rad(knife_wrist.y))
			# Roll the edge into the cross-cut and show the flat as
			# the point sweeps past the centre of the sensor.
			var low_cut := 1.0 - smoothstep(-8.0, 30.0, knife_wrist.y)
			var roll := deg_to_rad(lerpf(112.0, lerpf(39.0, 155.0, low_cut), smoothstep(-52.0, 0.0, knife_wrist.x)))
			var back := line.y * cos(roll) + line.x * mirror * sin(roll)
			var across := line.z * mirror
			b = Basis(across, back.cross(across), back)
		if not (_own_hand[i] as Array).is_empty():  # (the empty fist and the knife: the machine's own hand as in third person)
			var ew := h - fwd * FIST_REACH * FIST_K
			var kn0 := f.get_node_or_null("knife") as MeshInstance3D
			if i == knife_hand and fm == 1 and kn0 != null and (_own_pose[i] as Dictionary).has("knife"):
				f.visible = false
				# Place the grip first, then solve the arm to the hand's
				# real wrist. This keeps all three hand meshes on the hilt.
				var axis := -b.x if i == 1 else b.x
				var socket := _own_place(i, h, axis, b.z, true)
				_knife_on_own(i, kn0, b)
				return socket
			elif i != knife_hand:
				f.visible = false
				return _own_frame(i, "fist" if (_own_pose[i] as Dictionary).has("fist") else "sword", -b.z, -b.y, ew)  # (palm down, the Developer 2026-12-11: "hands in cockpit mode need rotating", "they currently sit palm facing up")
		wrist = h - fwd * FIST_REACH * FIST_K
	var kn := f.get_node_or_null("knife") as MeshInstance3D
	if i == knife_hand and fm == 1 and kn != null:
		# (the handle through the fingers' channel, the blade along the thumb)
		var kb := Basis(Vector3.BACK, PI * 0.5 if i == 1 else -PI * 0.5)
		var tilt := -deg_to_rad(_knife_tilt_deg()) * knife_tilt * (1.0 if i == 1 else -1.0)  # (the blade's end toward the front, -z)
		kn.transform = Transform3D((Basis(Vector3.UP, tilt) * kb).scaled(Vector3.ONE * _knife_k() / FIST_K), Vector3(0, 0.04, FIST_GRIP_Z))
		kn.visible = true
	elif kn != null:
		kn.visible = false
	f.transform = Transform3D(b.orthonormalized().scaled(Vector3.ONE * FIST_K), wrist)
	(_placed[i] as Array).append(f)
	return wrist


## A box-arm piece (fp_box_arms.py, flat vertex colours) made a textured part like the machine's own: the armour shader's surface-detail
## frame on it (MechV2.append_mesh, as the machine's Blender parts; no bake: UV.x < 0), the white as painted armour, the black and the
## frame colour as the frame's bare metal, the navy as clean paint.
func _textured(src: ArrayMesh) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	MechV2.append_mesh(["g", src, Transform3D.IDENTITY, Color.WHITE, true], verts, norms, cols, uvs, idx, uv2s, c0)
	for j in cols.size():
		var c := cols[j]
		if c.is_equal_approx(Color(_cols["lt"], 1.0)):
			continue
		cols[j] = Color(c.r, c.g, c.b, MechV3.MAT_PAINT_CLEAN if c.is_equal_approx(Color(_cols["dk"], 1.0)) else MechV3.MAT_RUBBER)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = c0
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, MechModel.CUSTOM0_FLAGS)
	return am


## A baked machine hand in the forearm's wrist-mount black (the Developer 2026-11-14: "make sure the fists are same color as the wrist
## black"): every vertex the mount's colour, the frame's metal; its bake, surface detail and shape kept.
func _wrist_black(src: ArrayMesh) -> ArrayMesh:
	var am := ArrayMesh.new()
	for si in src.get_surface_count():
		var a := src.surface_get_arrays(si)
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var g: Color = _cols["gr"]
		for j in cols.size():
			cols[j] = Color(g.r, g.g, g.b, MechV3.MAT_RUBBER)
		a[Mesh.ARRAY_COLOR] = cols
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, src.surface_get_format(si) & MechModel.CUSTOM0_FLAGS)
	return am


func _own_make(i: int, mesh: ArrayMesh, fist: Array, k: float, side: Dictionary) -> void:
	var mi: MeshInstance3D
	if (_own_hand[i] as Array).is_empty():
		mi = MeshInstance3D.new()
		mi.layers = 2  # (only the main sensor draws the first-person arms)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
	else:
		mi = _own_hand[i][0]
	mi.mesh = _wrist_black(mesh)
	mi.material_override = _hand_mat if _hand_mat != null else (_mach_mat if _mach_mat != null else _arm_mat)
	var ax: Vector3 = (fist[4] as Vector3).normalized()
	var mid: Vector3 = fist[0]
	var pd := Vector3(float(side["palm_dir"][0]), float(side["palm_dir"][1]), float(side["palm_dir"][2]))
	var bk := ax.cross(pd).normalized()  # (the back of the hand: square to the hole and the fingers, away from the hole)
	if bk.dot(mid) > 0.0:
		bk = -bk
	_own_hand[i] = [mi, fist, k, bk, -pd.normalized()]


func _own_make_pose(i: int, pose: String, mesh: ArrayMesh, fist: Array, k: float, side: Dictionary) -> void:
	var d: Dictionary = _own_pose[i]
	var mi: MeshInstance3D = (d[pose] as Array)[0] if d.has(pose) else null
	if mi == null:
		mi = MeshInstance3D.new()
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
	mi.mesh = _wrist_black(mesh)
	mi.material_override = _hand_mat if _hand_mat != null else (_mach_mat if _mach_mat != null else _arm_mat)
	var ax: Vector3 = (fist[4] as Vector3).normalized()
	var mid: Vector3 = fist[0]
	var pd := Vector3(float(side["palm_dir"][0]), float(side["palm_dir"][1]), float(side["palm_dir"][2]))
	var bk := ax.cross(pd).normalized()
	if bk.dot(mid) > 0.0:
		bk = -bk
	d[pose] = [mi, fist, k, bk, -pd.normalized()]


## Side i's own hands on its gun (GUN_GRIP_JSON, copied from third person once): baked in place on the rifle node.
func _gun_hands_make(i: int, mdl: MechModel, parts: Dictionary) -> void:
	if "--fp-gun-hands-off" in OS.get_cmdline_user_args() or i >= _rifle.size():
		return
	var rtype := _rtype(i)  # (this hand's own gun: list item 40)
	if not WeaponMeshes.has_hand(rtype) or WeaponMeshes.baked(rtype):
		return
	var k := "l" if i == 0 else "r"
	if _gun_grips.is_empty() and FileAccess.file_exists(GUN_GRIP_JSON):
		var d = Mods.read_json(GUN_GRIP_JSON)
		_gun_grips = d if d is Dictionary else {}
	var snap := "--fp-snap-grip" in OS.get_cmdline_user_args()
	var wrote := false
	for pose in (["gun", "gun2h"] if i == 1 and _two_gun else ["gun"]):
		var key := "%s|%s|%s|%s" % [mdl.style, rtype, k, pose]
		if snap or not _gun_grips.has(key):  # (copied from third person: once, or a model / gun not copied yet)
			var qs: Array = TsfHands.pose_quats(mdl, k, pose)
			var hx := TsfHands.gun_hand_in_mesh(mdl, k, rtype, pose)
			var b := hx.basis
			var qa := []
			for q: Quaternion in qs:
				qa.append([q.x, q.y, q.z, q.w])
			_gun_grips[key] = {"xf": [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, hx.origin.x, hx.origin.y, hx.origin.z], "q": qa}
			wrote = wrote or snap
		var g: Dictionary = _gun_grips[key]
		var a: Array = g["xf"]
		var xf := Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))
		var q2: Array = []
		for v: Array in g["q"]:
			q2.append(Quaternion(v[0], v[1], v[2], v[3]))
		var hm := TsfHands.baked_q(mdl, parts, k, q2)
		if hm == null:
			continue
		var d2: Dictionary = _gun_hand[i]
		var mi: MeshInstance3D = (d2[pose] as Array)[0] if d2.has(pose) else null
		if mi == null:
			mi = MeshInstance3D.new()
			mi.layers = 2
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(_rifle[i] as Node3D).add_child(mi)
		mi.mesh = _wrist_black(hm)
		mi.material_override = _hand_mat if _hand_mat != null else (_mach_mat if _mach_mat != null else _arm_mat)
		mi.transform = xf
		mi.visible = false
		d2[pose] = [mi, xf]
	if not (_gun_hand[i] as Dictionary).is_empty():
		var old := (_rifle[i] as Node3D).get_node_or_null("hand") as Node3D
		if old != null:
			old.visible = false  # (the gun's own fingers: the machine's hand in their place)
	if wrote:
		var f := FileAccess.open(GUN_GRIP_JSON, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_gun_grips, "\t"))
			f.close()
			print("FP GUN GRIP copied from third person: %s" % GUN_GRIP_JSON)


## The pose side i's gun hand shows this frame ("" none), and the forearm's end for it (the hand's wrist), given the rifle node's
## place h and basis rb.
func _gun_hand_show(i: int, pose: String, h: Vector3, rb: Basis) -> Vector3:
	var d: Dictionary = _gun_hand[i]
	var out := Vector3.INF
	for ps in d:
		var on: bool = ps == pose
		((d[ps] as Array)[0] as MeshInstance3D).visible = on
		if on:
			out = h + rb * ((d[ps] as Array)[1] as Transform3D).origin
	return out


## Every one of side i's machine hands hidden (the one wanted this frame is shown again by _own_place / _own_frame).
func _own_hide(i: int) -> void:
	if not (_own_hand[i] as Array).is_empty():
		(_own_hand[i][0] as MeshInstance3D).visible = false
	for ps in (_own_pose[i] as Dictionary):
		((_own_pose[i][ps] as Array)[0] as MeshInstance3D).visible = false
	if _knife_own[i] != null:
		(_knife_own[i] as MeshInstance3D).visible = false


## The machine's hand in `pose` on a wrist the cockpit placed: its fingers along F (the forearm's own line on), the back of the hand
## toward U, its wrist (the hand frame's origin) at `wrist`, so it sits straight in the forearm's mount (the Developer 2026-11-14: "those
## hands are crooked, not aligned in the black wrist box properly").
func _own_frame(i: int, pose: String, F: Vector3, U: Vector3, wrist: Vector3) -> Vector3:
	var oh: Array = _own_hand[i] if pose == "sword" else (_own_pose[i] as Dictionary).get(pose, [])
	if oh.is_empty():
		return wrist
	var mi: MeshInstance3D = oh[0]
	var k: float = oh[2]
	var fo := -(oh[4] as Vector3).normalized()  # (the hand's wrist to its fingers)
	var bk: Vector3 = oh[3]
	var u := (bk - fo * bk.dot(fo)).normalized()
	var fn := F.normalized()
	var un := (U - fn * U.dot(fn)).normalized()
	var r := Basis(fn, un, fn.cross(un)) * Basis(fo, u, fo.cross(u)).inverse()
	mi.transform = Transform3D(r.scaled(Vector3.ONE * k), wrist)
	mi.visible = true
	(_placed[i] as Array).append(mi)
	_own_up[i] = un
	return wrist


## The Type-65 in the machine's knife hand: centred on the actual grip, pointing past the thumb.
func _knife_on_own(i: int, kn: MeshInstance3D, b: Basis) -> void:
	if _knife_own[i] == null:
		var km := MeshInstance3D.new()
		km.layers = 2
		km.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(km)
		_knife_own[i] = km
	var km2: MeshInstance3D = _knife_own[i]
	km2.mesh = kn.mesh
	km2.material_override = kn.material_override
	# Use the posed fingers, including hands whose wrist-to-grip offset
	# differs from the generic cockpit fist.
	var pose: Array = _own_pose[i]["knife"]
	var glove: MeshInstance3D = pose[0]
	var palm: Array = pose[1]
	var mid: Vector3 = glove.transform * (palm[0] as Vector3)
	var axis := (glove.basis * (palm[4] as Vector3)).normalized()
	var back := (b.z - axis * axis.dot(b.z)).normalized()
	var grip := Basis(axis.cross(back), axis, back)
	km2.transform = Transform3D(grip.scaled(Vector3.ONE * _knife_k()), mid)
	km2.visible = true
	(_placed[i] as Array).append(km2)


## The machine's sword or knife hand closed on the grip at h: the hole along the handle with the index finger's side toward idx (the blade, or the
## pommel in the reverse grip), the hand's own line from its fingers to its wrist back toward the forearm (back, square to the handle:
## the forearm then runs on along it into the wrist, not met at an angle). Its wrist (the hand frame's origin).
func _own_place(i: int, h: Vector3, idx: Vector3, back: Vector3, knife := false) -> Vector3:
	var oh: Array = _own_pose[i]["knife"] if knife else _own_hand[i]
	var mi: MeshInstance3D = oh[0]
	var fist: Array = oh[1]
	var k: float = oh[2]
	var ax: Vector3 = (fist[4] as Vector3).normalized()
	var mid: Vector3 = fist[0]
	var wd: Vector3 = oh[4]  # (the hand's own line, fingers to wrist (-palm_dir), square to the hole: laid along the forearm)
	wd = (wd - ax * wd.dot(ax)).normalized()
	var idn := idx.normalized()
	var bk := (back - idn * back.dot(idn)).normalized()
	var r := Basis(idn, bk, idn.cross(bk)) * Basis(ax, wd, ax.cross(wd)).inverse()
	var o := h - r * (mid * k)
	mi.transform = Transform3D(r.scaled(Vector3.ONE * k), o)
	mi.visible = true
	(_placed[i] as Array).append(mi)
	_own_up[i] = (r * (oh[3] as Vector3)).normalized() if not knife else idn
	return o


## The Type-65 from the seat: at the machine's own size it looked tiny in the cockpit's fist; x3 too big
## (the Developer 2026-10-16: try 1.5 / 2 / 2.5). --fp-knife-k=<k> for the comparison shots.
static var KNIFE_FP_K := 2.0


static func _knife_tilt_deg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--knife-tilt="):
			return float(a.get_slice("=", 1))
	return KNIFE_TILT


static func _knife_k() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fp-knife-k="):
			return float(a.get_slice("=", 1))
	return KNIFE_FP_K
const FIST_K := 1.25  # (fp_fist.py's fist at the cockpit arms' scale: a touch wider than the forearm's cuff)
const FIST_REACH := 1.45  # (the knuckles' front this far ahead of the wrist, in the fist's own units)
const FIST_GRIP_Z := -0.95  # (fp_fist.py GRIP_Z: the fingers' channel ahead of the wrist)
const FIST_GLB := ["res://assets/tsf/fp/box/fp_fist_r.glb", "res://assets/tsf/fp/box/fp_fist_l.glb"]
static var _fist_meshes: Array = []


static func fp_fist(left: bool) -> ArrayMesh:
	if _fist_meshes.is_empty():
		for pth in FIST_GLB:
			_fist_meshes.append(WeaponMeshes.glb_mesh(pth, SLIM_COLS))
	return _fist_meshes[1 if left else 0]


# --- THE PYLON RAILS FROM THE SEAT (the Developer 2026-10-16: the cockpit still showed the old pintle mast;
# show the new rail system, restrained but visible). V3's / the Kagerou's own pylons (MechV3.build_pintles:
# base, knuckle, plate, slide, jaws, the gun or the sword on them; at rest the merged mesh) copied into the
# cockpit's view, each piece where the machine's own is relative to the sensor (so they deploy, run their
# slides and recoil as the machine's do), nudged in toward the view by PYL_FP_SHIFT; the old masts hidden.
static var PYL_FP_SHIFT := Vector3(-0.6, -0.4, -1.5)  # (sensor space, the right; x mirrored) in toward the view; --pyl-shift=x,y,z for tests
var _pyl_model: MechModel
var _pyl: Array = []  # [copy, the machine's own MeshInstance3D, side]


const PYL_MIRROR := false  # (the machine's own pylons copied into the view: rejected 2026-10-16, "awful"; the old masts kept)


## THE RAIL UNDER THE GUN (the Developer 2026-10-16: "technically we wouldn't see it from the cockpit but
## I want to try it"): on each old top-corner mast the deployed pylon's off-white rail (the plate), its
## slide and the two jaws clamping the gun, as the machine's own pylon has them under its gun (copied live:
## each piece placed where it is relative to the machine's gun, now relative to the cockpit's gun), shown
## while the mast's deployed. --fp-rail=off: the gun alone (A/B).
const FP_RAIL := true
var _rail: Array = []
var _v3_pylons := false  # (the machine has V3 / k89 pylons: mirror_pylons)
var _old_hidden := false  # (a pylon load: the old masts' own pieces hidden, set_pintle_load)  # [copy, the machine's piece, the machine's gun node, the cockpit's gun node]


func rail_pylons(m: MechModel) -> void:
	if not FP_RAIL or "--fp-rail=off" in OS.get_cmdline_user_args():
		return
	var pms: Array = m.style_state.get("v3_pint", [])
	var guns: Array = m.style_state.get("v3_t87", [])
	if pms.size() != 2:
		return
	if _pyl_model != m:
		# (a new machine under the same seat, an operation's respawn (OpRespawn): the last one's copies go, their pieces freed with it)
		for r in _rail:
			(r[0] as Node).queue_free()
		_rail.clear()
	_pyl_model = m
	for i in 2:
		if i >= guns.size() or guns[i] == null or i >= pintles.size() or not (pintles[i] as Dictionary).has("t87"):
			continue
		var mg: Node3D = guns[i]
		var fg: Node3D = (pintles[i] as Dictionary)["t87"]
		var pm: Dictionary = pms[i]
		if pm.has("jian"):  # (the F-4's gun arm (MechV3.build_jian): its jaws, the plate and the arm's last stage, as on the machine)
			# (the clamp, its plate and the arm's last stage holding it: "the arm that holds them (it would be visible)", the
			# Developer's paint-over 2026-11-11)
			var jparts := [["jjaw", mg], ["jplate", pm["slide"]], ["jarm", pm["l2i"]]]
			for jp in jparts:
				for src: MeshInstance3D in (jp[1] as Node3D).get_children().filter(func(c): return c is MeshInstance3D):
					var c := MeshInstance3D.new()
					c.mesh = src.mesh
					c.material_override = src.material_override
					for si in src.get_surface_override_material_count():
						c.set_surface_override_material(si, src.get_surface_override_material(si))
					c.layers = 2
					c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					c.visible = false
					add_child(c)
					_rail.append([c, src, mg, fg, jp[0], i])
			continue
		# (the Developer 2026-10-18: "pintle arms look weird when panning far left and right, you can see the entire arm
		# assembly instead of just the bit that comes forward"; then, on the red / green shot (docs/media/fp_pintle):
		# "red is where it shouldn't be showing, green looks fine": the forward part shows from the seat, the plate run
		# forward, its rail and the clamps' carriage with the gun (green); the hinge's CARRIER, the grey U of cheeks
		# and bridge at the arm's root nearest the cockpit (red), left out, as are the base and knuckle (never copied).
		# The player's cockpit only: the machine's own model (third person, the external views, other machines) keeps
		# them all. Other sessions work on CQB / the pintles: keep in step with MechV3.build_pintles' pieces.)
		for nm in ["plate", "prail", "slide", "turn", "stagef", "stager", "postf", "postr", "headf", "headr", "jawl", "jawr"]:
			if not pm.has(nm):
				continue  # (the TSF MODEL "V3"'s pylons have no clamp-post drum, only the Kagerou family's: MechV3.build_pintles. Its missing
				# "turn" was a script error here, and in the players' build (no null checks) a crash on every mission load at
				# "cockpit and weapons": player reports NDIV-1P/1T/1V/25, 0.7.7)
			for src: MeshInstance3D in (pm[nm] as Node3D).get_children().filter(func(c): return c is MeshInstance3D):
				var c := MeshInstance3D.new()
				c.mesh = src.mesh
				c.material_override = src.material_override
				for si in src.get_surface_override_material_count():
					c.set_surface_override_material(si, src.get_surface_override_material(si))
				c.layers = 2
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				c.visible = false
				add_child(c)
				_rail.append([c, src, mg, fg, nm, i])
	if "--raillog" in OS.get_cmdline_user_args():
		LogBatch.out("FP RAIL pieces %d" % _rail.size())


const RAIL_BODY := ["plate", "prail", "slide"]
var _fp_clamp := PackedFloat32Array([0.0, 0.0])  # (the seat's own clamp run per pylon, 0..1: _rail_tick)
## PINTLE AUTO from the seat (the Developer 2026-11-17: "have the first person cockpit view show if the guns are pointing forward, show
## them moving off and then not visible if they are tracking to the side or rear"): per pylon 0 in its own layout .. 1 swung away, on
## the machine's clock (MechV3._jian_slot, JIAN_SLOT_T); the seat's gun runs out and back past the edge of the view, gone by FP_AUTO_GONE.
var _auto_off := PackedFloat32Array([0.0, 0.0])
var _fp_fwd := [false, false]  # (the F-4's: each gun in the forward layout's place from the seat, else the overhead's: _fp_layout)
var _fp_jian := false
const FP_LAYOUT_SWAP := 0.25  # (deploy: up to here a gun still coming out can change layout unseen)
const FP_AUTO_SIDE_U := 0.5  # (u along MechV3.JIAN_CHAIN past which, round toward the side, a gun leaves the view)
const FP_AUTO_AWAY := Vector3(5.0, 2.5, 8.0)  # (out, up, back: x by side)
const FP_AUTO_GONE := 0.7
var _rail_k := PackedFloat32Array([1.0, 1.0])  # (the machine's plate run in its gun's units, per metre)
var _rail_off: Array = [Vector2.ZERO, Vector2.ZERO]  # (the gun's ride back up the rail: the seat's, the machine's)
const RAIL_DRUM := ["turn", "stagef", "stager", "postf", "postr"]


## PINTLE AUTO from the seat (the Developer 2026-11-17: "pintles dont track in first person, they can use the aim system as if
## player was aiming"): the seat's gun, otherwise fixed to the view, is laid on its own target as the hand rifle is on the reticle
## (_rifle_basis): the yoke turned on to the machine's lay (pyl_auto_dir), inside the machine's arc (MechV3.JIAN_AIM), eased at
## RIFLE_SLEW; no target, back square to the view.
var _fp_lay: Array = [Vector2.ZERO, Vector2.ZERO]  # deg (pitch, yaw) as drawn


func _fp_auto_lay(i: int, pp: Dictionary, away: float, dt: float) -> void:
	var want := Vector2.ZERO
	var yoke := pp["yoke"] as Node3D
	if pp.has("t87") and _pyl_model != null and is_instance_valid(_pyl_model) and away < 1.0 and _pdmg[i] == 0:
		var d: Vector3 = _pyl_model.pyl_auto_dir[i]
		if d != Vector3.ZERO and yoke.get_parent() is Node3D:
			var l := ((yoke.get_parent() as Node3D).global_basis.orthonormalized().inverse() * d).normalized()
			var lim: Vector3 = MechV3.JIAN_AIM["fwd" if _fp_fwd[i] else "over"]
			want = Vector2(clampf(rad_to_deg(asin(clampf(l.y, -1.0, 1.0))), lim.y, lim.z), clampf(rad_to_deg(atan2(-l.x, -l.z)), -lim.x, lim.x))
			want *= clampf(MechModel.servo_ease(deploy.x), 0.0, 1.0) * (1.0 - away)
	_fp_lay[i] = (_fp_lay[i] as Vector2).lerp(want, 1.0 - exp(-RIFLE_SLEW * 0.5 * dt))
	var lay: Vector2 = _fp_lay[i]
	if lay.length_squared() < 0.0001:
		return
	yoke.rotation.x += deg_to_rad(lay.x)
	yoke.rotation.y += deg_to_rad(lay.y)


## PINTLE AUTO from the seat: side i's pylon gun drawn in its place in the view (not run off to the side or behind, _auto_off).
## Its rounds then leave this gun's muzzle (Weapons._shoot), not the hidden machine's over the shoulder (player report NDIV-1X:
## "miss aligned bullet line on the pylon auto mode").
func pylon_in_view(i: int) -> bool:
	if i < 0 or i >= pintles.size() or i >= _auto_off.size() or _auto_off[i] > 0.0:
		return false
	var rt = (pintles[i] as Dictionary).get("root")
	return rt is Node3D and (rt as Node3D).visible


func _rail_tick() -> void:
	if _rail.is_empty() or _pyl_model == null or not is_instance_valid(_pyl_model):
		return
	_pyl_model._catch_up()
	var inv := global_transform.affine_inverse()
	# (coming out the plate and its rail ride with the gun from the start, as on the machine; stowing, hidden once
	# the gun's back beside the eye, as before)
	var on := deploy.x > 0.55 or (_pyl_out_path and deploy.x > 0.0)
	# (the clamps carry the gun forward up the rail once it's out, MechV3.pose_t87: the seat's gun rides back by
	# what's left of that run, so it and its clamps slide forward along the rail, the rail where it ends up)
	var pms: Array = _pyl_model.style_state.get("v3_pint", [])
	var guns: Array = _pyl_model.style_state.get("v3_t87", [])
	var rem: PackedFloat32Array = _pyl_model.pyl_rem
	var dt := get_process_delta_time()
	var out := MechModel.servo_ease(deploy.x) >= 0.98
	for i in 2:
		if i >= guns.size() or guns[i] == null or i >= pintles.size() or not (pintles[i] as Dictionary).has("t87") or pms.size() != 2:
			continue
		var g87 := (pintles[i] as Dictionary)["t87"] as Node3D
		# (the Developer 2026-10-22: the clamps' run read off the machine stepped (its hidden model is posed at HIDDEN_HZ,
		# not every frame): the seat runs its own, pose_t87's beat (PYLON_CLAMP_T out, 0.15 s back), every frame)
		_fp_clamp[i] = move_toward(_fp_clamp[i], 1.0 if out else 0.0, dt / (MechV3.PYLON_CLAMP_T if out else 0.15))
		var rem_fp := MechV3.PYLON_T87_FWD * (1.0 - smoothstep(0.0, 1.0, _fp_clamp[i]))
		if rem[i] > 0.01:
			# (the plate's run in the gun's units: the machine's plate and gun scales, fixed)
			var plate := (pms[i] as Dictionary)["plate"] as Node3D
			_rail_k[i] = ((guns[i] as Node3D).global_basis.inverse() * (plate.global_basis * Vector3(0, 0, 1.0))).length()
		# (2026-10-18: back along the gun's own axis, eased in as the swing ends (stowing); coming out it arrives on the
		# rail where the clamps hold it, back by the run still to go, taken up behind the eye as it starts (2026-10-22: no
		# back-and-forth as it lands; at rest both ways the same))
		var w := smoothstep(0.0, 0.3, deploy.x) if _pyl_out_path else smoothstep(0.75, 1.0, deploy.x)
		_rail_off[i] = Vector2(rem_fp, rem[i]) * _rail_k[i] * w  # (the seat's, and the machine's: the plate's copy corrects by the difference)
		g87.position = (g87.get_meta("rest_pos", T87_FP) as Vector3) + g87.basis * Vector3(0, 0, _rail_off[i].x)
	for e in _rail:
		var c: MeshInstance3D = e[0]
		var src: MeshInstance3D = e[1]
		var mg: Node3D = e[2]
		var fg: Node3D = e[3]
		var show := on and is_instance_valid(src) and fg.is_visible_in_tree()
		c.visible = show
		if show:
			# (the Developer 2026-10-19: the rail swung into view at the left "if you turn right then quickly swing left",
			# and "the pintles bob left and right first person because the third person animation does": the seat's gun
			# is fixed to the view, the machine's laid on the aim (up to PYLON_T87_YAW off its pylon, and the pylon
			# swaying with the gait), so each piece is placed as at rest, the gun square on its pylon: the plate, rail
			# and slide from the slide's own frame at the seat, the drum and posts turned with the yoke's yaw only, the
			# heads and jaws with the gun itself)
			var anc := mg.global_transform
			var nm: String = e[4]
			if nm == "jplate" or nm == "jarm":  # (the F-4's: placed off its gun at rest on the plate, not as laid on the aim)
				var jpm: Dictionary = pms[int(e[5])]
				anc = (mg.get_parent() as Node3D).global_transform * Transform3D(Basis(jpm["yoke_q"] as Quaternion), jpm["yoke_at"])
			elif nm in RAIL_BODY or nm in RAIL_DRUM:
				var yaw_b := Basis(Vector3.UP, mg.rotation.y) if nm in RAIL_DRUM else Basis.IDENTITY
				anc = (mg.get_parent() as Node3D).global_transform * Transform3D(yaw_b, mg.position)
			var rel := anc.affine_inverse() * src.global_transform
			if nm == "plate" or nm == "prail":  # (the plate where the machine's is, whatever the clamps' run: it doesn't move with it)
				var ro: Vector2 = _rail_off[e[5]]
				rel = Transform3D(Basis.IDENTITY, Vector3(0, 0, ro.y - ro.x)) * rel
			c.transform = inv * fg.global_transform * rel


## Tests (the Developer 2026-10-22, "pintles don't deploy as they did in third person" / "stutter whilst turning"):
## --pintletrace=<csv>: from 3 s the pylon guns are deployed (3 s), stowed (7 s) and deployed again (10 s); with
## --pintlesweep=14 the hull then turns side to side. Each frame, the right pylon: the cockpit's gun and the
## machine's own (third person) gun in the view camera's frame (m), each one's yaw in the view (deg), the cockpit's
## plate / turntable copies, the machine's yoke yaw. tools/pintle_trace_plot.py draws it.
var _ptrace := ""  # (set in _ready from --pintletrace=)
var _ptf: FileAccess
var _pt_t := 0.0
var _pt_cyc := 0
var _pt_sway := Vector3.ZERO


func _pintle_trace(dt: float, p: PilotMech) -> void:
	_pt_t += dt
	if _pt_t > 1.0 and _pt_t - dt <= 1.0 and "--pintletrace-chase" in OS.get_cmdline_user_args():
		get_tree().current_scene.call("_toggle_chase")  # (the third-person view: the machine's own pylons drawn)
	if _pt_t > 1.0 and "--pintletrace-vuln" in OS.get_cmdline_user_args():
		p.invuln = false  # (the scene's invulnerability off, so --pintledmg can jam a pylon)
	var w = Game.weapons
	if w != null and _pt_cyc < 3 and _pt_t >= [3.0, 7.0, 10.0][_pt_cyc]:
		if w.use_pintles == (_pt_cyc == 1):
			w.toggle()
		_pt_cyc += 1
	if _pyl_model == null or not is_instance_valid(_pyl_model) or pintles.size() < 2 or not (pintles[1] as Dictionary).has("t87"):
		return
	var guns: Array = _pyl_model.style_state.get("v3_t87", [])
	if guns.size() < 2 or guns[1] == null:
		return
	if _ptf == null:
		_ptf = FileAccess.open(_ptrace, FileAccess.WRITE)
		_ptf.store_line("t,dt,phys,dep_fp,dep_m,cg_x,cg_y,cg_z,cg_yaw,cg_vis,mg_x,mg_y,mg_z,mg_yaw,plate_x,plate_y,plate_z,plate_vis,turn_rel_yaw,yoke_yaw,body_yaw,fa_x,fa_y,fa_z,camrel_x,camrel_y,camrel_z,camrel_yaw,camrel_pitch,sway_x,mg_wyaw,model_wyaw,slide_wyaw,model_frame,aim_in,aim_sp,aim_p,anim_per,mvis,pdmg,poff_p,poff_y,fa_yaw,fa_pitch,mm_x,mm_y,mm_z,mm_pitch,rail_on,fa_fold")
	var cam := get_viewport().get_camera_3d()
	var ci := cam.global_transform.affine_inverse() if cam else global_transform.affine_inverse()
	var fg := (pintles[1] as Dictionary)["t87"] as Node3D
	var mg := guns[1] as Node3D
	var cg := ci * fg.global_position
	var cf := (ci.basis * fg.global_basis * Vector3.FORWARD).normalized()
	var mp := ci * mg.global_position
	var mf := (ci.basis * mg.global_basis * Vector3.FORWARD).normalized()
	var pl := Vector3.INF
	var plv := 0
	var tr := 0.0
	for e in _rail:
		if e[3] != fg:
			continue
		var c := e[0] as MeshInstance3D
		if e[4] == "plate" and pl == Vector3.INF:
			pl = ci * c.global_position
			plv = int(c.visible)
		elif e[4] == "turn" and c.visible:
			var rb := fg.global_basis.orthonormalized().inverse() * c.global_basis.orthonormalized()
			tr = rad_to_deg(atan2(-(rb * Vector3.FORWARD).x, -(rb * Vector3.FORWARD).z))
	if pl == Vector3.INF:
		pl = Vector3.ZERO
	var by := rad_to_deg(atan2(-(p.render_basis() * Vector3.FORWARD).x, -(p.render_basis() * Vector3.FORWARD).z))
	var fa := global_transform.affine_inverse() * fg.global_position
	var cr := global_transform.affine_inverse() * (cam.global_transform if cam else global_transform)
	var crf := cr.basis * Vector3.FORWARD
	var row := "%.4f,%.4f,%d,%.4f,%.4f,%.3f,%.3f,%.3f,%.3f,%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%.3f,%.3f,%.3f" % [_pt_t, dt,
		Engine.get_physics_frames(), deploy.x, _pyl_model.pintle_deploy.x, cg.x, cg.y, cg.z, rad_to_deg(atan2(-cf.x, -cf.z)),
		int(fg.is_visible_in_tree()), mp.x, mp.y, mp.z, rad_to_deg(atan2(-mf.x, -mf.z)), pl.x, pl.y, pl.z, plv, tr,
		rad_to_deg(mg.rotation.y), by]
	row += ",%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f" % [fa.x, fa.y, fa.z, cr.origin.x, cr.origin.y,
		cr.origin.z, rad_to_deg(atan2(-crf.x, -crf.z)), rad_to_deg(asin(clampf(crf.y, -1.0, 1.0))), _pt_sway.x]
	row += ",%.4f,%.4f,%.4f,%d" % [_wyaw(mg.global_basis), _wyaw(_pyl_model.global_basis), _wyaw((mg.get_parent() as Node3D).global_basis),
		Engine.get_process_frames()]
	row += ",%.4f,%.4f,%.4f" % [rad_to_deg(_pyl_model.aim.y), rad_to_deg(_pyl_model._aim_y.x), rad_to_deg(_pyl_model._aim_p.x)]
	row += ",%d,%d" % [_pyl_model._anim_period() if _pyl_model.anim_lod else -1, int(_pyl_model.visible)]
	var ff := (global_basis.inverse() * fg.global_basis * Vector3.FORWARD).normalized()
	row += ",%d,%.4f,%.4f,%.4f,%.4f" % [_pdmg[1], (_pdmg_off[1] as Vector2).x, (_pdmg_off[1] as Vector2).y, rad_to_deg(atan2(-ff.x, -ff.z)),
		rad_to_deg(asin(clampf(ff.y, -1.0, 1.0)))]
	var mi := _pyl_model.global_transform.affine_inverse()
	var mm := mi * mg.global_position
	var mf2 := (mi.basis * mg.global_basis * Vector3.FORWARD).normalized()
	row += ",%.4f,%.4f,%.4f,%.4f,%d" % [mm.x, mm.y, mm.z, rad_to_deg(atan2(mf2.y, -mf2.z)), plv]
	row += ",%.4f" % rad_to_deg(atan2(ff.y, -ff.z))
	_ptf.store_line(row)
	_ptf.flush()


static func _wyaw(b: Basis) -> float:
	var f := b.orthonormalized() * Vector3.FORWARD
	return rad_to_deg(atan2(-f.x, -f.z))


## The F-4's pylon gun pi from the seat in the forward layout's way (the hand guns' scale) or the overhead's (upside down, its clamp and
## the arm's end under it, as on the machine): set up by mirror_pylons, switched by PINTLE AUTO (follow).
func _fp_layout(pi: int, fwd: bool) -> void:
	_fp_fwd[pi] = fwd
	var pp: Dictionary = pintles[pi]
	for gk in ["t87", "t87_off"]:
		if not pp.has(gk):
			continue
		var g := pp[gk] as Node3D
		if fwd:
			g.basis = Basis.from_scale(Vector3.ONE * SWEEP_FWD_K)
			g.position = T87_FP
		else:
			g.basis = Basis(Vector3.BACK, PI)
			g.position = T87_FP + SWEEP_OVER_DROP
		g.set_meta("rest_pos", g.position)


func mirror_pylons(m: MechModel) -> void:
	_v3_pylons = true
	_rack_fp_guns(m)  # (THE PYLON HOLSTER: an empty pylon's hidden gun)
	if MechV3.jian(m):  # (the F-4's gun arms carry the hand Type 87 (MechV3.pylon_gun hand); its layout picks the cockpit's)
		_sweep_fwd = MechV3.jian_mode(m) == "fwd"
		_sweep_over = not _sweep_fwd
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fp-over-in="):
				_over_in = float(a.get_slice("=", 1))
			elif a.begins_with("--fp-over-up="):
				_over_up = float(a.get_slice("=", 1))
			elif a.begins_with("--fp-fwd-down="):
				_fwd_down = float(a.get_slice("=", 1))
			elif a.begins_with("--fp-fwd-back="):
				_fwd_back = float(a.get_slice("=", 1))
		for pp: Dictionary in pintles:
			for gk in ["t87", "t87_off"]:  # (an empty pylon's hidden gun too: THE PYLON HOLSTER, _rack_fp_guns)
				if not pp.has(gk):
					continue
				var gm := (pp[gk] as Node3D).get_node_or_null("gun/t87mi") as MeshInstance3D
				if gm != null:
					gm.mesh = WeaponMeshes.t87()[0]
					gm.material_override = WeaponMeshes.t87()[1]
					gm.transform = Transform3D(Basis.from_scale(Vector3.ONE * MechV3.PYLON_T87_K), MechV3.JIAN_GUN_AT)  # (in its yoke as on the machine: the clamp copies (rail_pylons) sit on it right)
				var g := pp[gk] as Node3D
				g.set_meta("muzzle", (WeaponMeshes.info("type87v3", "muzzle") as Vector3) * MechV3.PYLON_T87_K + MechV3.JIAN_GUN_AT)
				var fl := g.get_node_or_null("gun/barrel/flash") as Node3D
				if fl != null:
					fl.position = (g.get_meta("muzzle") as Vector3) + Vector3(0, 0, -0.9)
		_fp_jian = true
		for pi in pintles.size():
			_fp_layout(pi, _sweep_fwd)
	for pi in mini(pintles.size(), 2):  # (THE PYLON GUNS, list item 6: a mod's gun in a pylon's 87-P place, from the seat as on the machine)
		if (pintles[pi] as Dictionary).has("t87"):
			MechV3.dress_pylon_gun((pintles[pi] as Dictionary)["t87"], Livery.pylon_gun(m.livery, pi), MechV3.jian(m))
	rail_pylons(m)
	if not PYL_MIRROR:
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pyl-shift="):
			var v := arg.substr(12).split(",")
			PYL_FP_SHIFT = Vector3(float(v[0]), float(v[1]), float(v[2]))
	var pms: Array = m.style_state.get("v3_pint", [])
	if pms.size() != 2:
		return
	_pyl_model = m
	for i in 2:
		var base: Node3D = (pms[i] as Dictionary)["base"]
		for src: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
			var c := MeshInstance3D.new()
			c.mesh = src.mesh
			c.material_override = src.material_override
			for si in src.get_surface_override_material_count():
				c.set_surface_override_material(si, src.get_surface_override_material(si))
			c.layers = 2
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.visible = false
			add_child(c)
			_pyl.append([c, src, -1.0 if i == 0 else 1.0])
	for pp: Dictionary in pintles:  # (the old masts: gone from the view)
		(pp["root"] as Node3D).visible = false


func _pylons_tick() -> void:
	if _pyl_model == null or not is_instance_valid(_pyl_model):
		return
	_pyl_model._catch_up()
	var inv := global_transform.affine_inverse()
	for e in _pyl:
		var c: MeshInstance3D = e[0]
		var src: MeshInstance3D = e[1]
		var on := is_instance_valid(src) and _shown_on_model(src)
		c.visible = on
		if on:
			var xf := inv * src.global_transform
			xf.origin += PYL_FP_SHIFT * Vector3(float(e[2]), 1, 1)
			c.transform = xf


## Shown on the machine (itself and its parents up to the model, the model's own hiding in the cockpit
## left out).
func _shown_on_model(n: Node3D) -> bool:
	var q: Node = n
	while q != null and q != _pyl_model:
		if q is Node3D and not (q as Node3D).visible:
			return false
		q = q.get_parent()
	return true

