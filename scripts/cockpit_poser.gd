class_name CockpitPoser
extends Node
## THE COCKPIT POSER (the Developer 2026-11-14: "a pose studio cockpit variant, where im in the cockpit and can see the position of hands
## and arms from cockpit camera seated position, but then I can hotkey and go freelook camera to then move around in 3d, and adjust the
## positions of hands/wrists/arms weapons etc"; "a new poser called Cockpit poser"). Main menu: COCKPIT POSER (the debug scene
## "cockpit_poser": standing on an empty field, rifles in hand, a Type-79 and a Type-87-P on the pylons), or any mission with
## -- --cockpit-poser.
##
## PLAY: fly and fight as normal, from the seat: your usual keys put the hands in each state (5 the sword, MMB one hand / two, T the
##   pylon guns, H + click holsters a rifle (empty fists), the knife, the shield, ...). The poser edits the state each hand is in now.
## TAB: EDIT from the seat (the machine held still, the cursor free). F: FREELOOK (a free camera round the arms, outside the cockpit).
##   In both, the Pose Lab's keys (the Developer 2026-11-15: "make it like the regular pose studio in terms of controls"): pick a part
##   (the panel's buttons, [ / ] to step through, or click its dot); LMB drag moves it across the view (along the axis if one is
##   picked); X / Y / Z picks an axis (the cockpit's: X right, Y up, Z back; drawn through the part), the wheel turns it about that
##   axis, or with M (MOVE) slides it along; no axis: the wheel in / out of the view (or rolls it). Shift fine, Ctrl coarse. Esc
##   drops the axis. Ctrl+Z undoes. Backspace: the part back to the game's. B: before / after. Ctrl+S (or SAVE): kept, in the game
##   from now on. Freelook: hold RMB to look, WASD / Q E to fly. THE WRISTS: the forearm's end on the hand (the hand stays put), to
##   seat a hand in its socket.
## COCKPIT LAYOUT on the TSF's own body (the trial, the Developer 2026-12-13): the same keys edit THAT view's gun offsets instead (FpBody,
## data/fp_body_tune.json, kept per machine, standing and NOE each their own): the hands, the elbows and the pylon guns of the machine
## itself, as the seat alone sees them; COPY TO OTHER SIDE mirrors the picked part's.
## What it edits is the COCKPIT's own placement only (FpArms tune, data/fp_pose_tune.json): never the machine, its third-person
## poses or the Pose Lab (memory fp-independent-of-tsf). SAVE also writes docs/cockpit_poses/<time>/ (the tune, the view, a note) for
## Claude.

## The pylons (the Developer 2026-11-14: "a menu to select if pintles are empty, have a sword etc", "whether their deploy mode is forward
## or up/above (i.e. the old way)"): the load and the gun arms' layout (Livery "pintle" / "sweep", main.my_livery) reload the scene
## (unsaved edits are kept); DEPLOY is T's.
static var pylons := _arg("--cposer-pylons=")  # (tests: a load, and --cposer-sweep=overhead)
static var sweep := _arg("--cposer-sweep=")
## What the main hands hold (the Developer 2026-11-15: "let me change weapon loadout in my main hands"): the HANDS menu, the scene
## reloaded with it (main.my_livery -> hands_livery). "" the machine's own. --cposer-hands=<key> for tests.
static var hands := _arg("--cposer-hands=")
const HAND_LOADS := [["", "HANDS: YOUR MACHINE'S"], ["guns", "TYPE 87 IN BOTH HANDS"], ["support", "TYPE 87 SUPPORT (TWO-HANDED)"],
	["gun_sword", "GUN LEFT, SWORD RIGHT"], ["sword_gun", "SWORD LEFT, GUN RIGHT"], ["swords", "SWORD IN BOTH HANDS"],
	["t92_gun", "TYPE-92 SHIELD LEFT, GUN RIGHT"], ["t92_sword", "TYPE-92 SHIELD LEFT, SWORD RIGHT"],
	["jian_gun", "JIAN SHIELD LEFT, GUN RIGHT"], ["jian_sword", "JIAN SHIELD LEFT, SWORD RIGHT"]]


static func hands_livery(liv: Dictionary, key: String) -> Dictionary:
	var lh := "gun"
	var rh := "gun"
	match key:
		"gun_sword": rh = "sword"
		"sword_gun": lh = "sword"
		"swords": lh = "sword"; rh = "sword"
		"t92_gun", "jian_gun": lh = "shield"
		"t92_sword", "jian_sword": lh = "shield"; rh = "sword"
	var out := liv.duplicate(true)
	out["rifle"] = "t87s" if key == "support" else "type87v3"  # (as WeaponMeshes.player_type has it in this scene)
	if key.begins_with("t92") or key.begins_with("jian"):
		out["shield_kind"] = "jian" if key.begins_with("jian") else "t92"
	return Livery.apply_loadout(out, {"hands": {"left": lh, "right": rh, "grip": "one"}})


static func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k):
			return a.substr(k.length())
	return ""
const PYLON_LOADS := [["t87", "87-P GUN BOTH"], ["t87sword", "87-P GUN LEFT, SWORD RIGHT"], ["empty", "SWORD RIGHT, LEFT EMPTY"],
	["dualsword", "SWORD BOTH"], ["ac57", "57MM BOTH"], ["ac57sword", "57MM LEFT, SWORD RIGHT"], ["ac57one", "57MM LEFT, RIGHT EMPTY"], ["bare", "EMPTY (NOTHING)"]]
const SWEEPS := [["forward", "GUNS DEPLOY FORWARD"], ["overhead", "GUNS DEPLOY OVERHEAD (OLD WAY)"]]
var _pyl_row: Control
var _deploy_btn: Button
const PARTS := ["hand_l", "hand_r", "wrist_l", "wrist_r", "elbow_l", "elbow_r", "shoulder_l", "shoulder_r", "weapon", "pylon_l", "pylon_r"]
const PART_NAMES := {"hand_l": "LEFT HAND", "hand_r": "RIGHT HAND", "wrist_l": "LEFT WRIST (FOREARM END)", "wrist_r": "RIGHT WRIST (FOREARM END)", "elbow_l": "LEFT ELBOW", "elbow_r": "RIGHT ELBOW",
	"shoulder_l": "LEFT SHOULDER", "shoulder_r": "RIGHT SHOULDER", "weapon": "WEAPON (SWORD / SHIELD)", "pylon_l": "LEFT PYLON GUN",
	"pylon_r": "RIGHT PYLON GUN"}
const BODY_PARTS := ["hand_l", "hand_r", "elbow_l", "elbow_r", "pylon_l", "pylon_r"]  # (the TSF's own body: FpBody's)
const MOVE_PX := 0.012  # m a pixel of drag at 10 m (scaled by the distance)
const WHEEL_M := 0.15
const TURN_PX := 0.4  # degrees a pixel
const WHEEL_DEG := 4.0
const FLY := 9.0  # m/s, freelook
const LOOK := 0.0035

var m: Node  # main.gd
var mode := "play"  # play / edit / free
var part := "hand_r"
var turn := false
var _was_input := true
var _layer: CanvasLayer
var _panel: PanelContainer
var _info: Label
var _hint: Label
var _btns := {}
var _mode_btn: Button
var _detach_btn: Button
var _marks := {}  # part -> MeshInstance3D (on FpArms, layer 2)
var _drag := false
var _look := false
var _eye := Transform3D.IDENTITY  # freelook camera, render space
var _yaw := 0.0
var _pitch := 0.0
var _toast := ""
var _toast_t := 0.0
var _undo := {}  # (state at the start of a drag, for Ctrl+Z)
var _undos: Array = []  # (Ctrl+Z: the states before each edit, newest last)
var _wheel_undo := false  # (a run of wheel steps is one undo)
var axis := -1  # (X / Y / Z picked: 0 / 1 / 2, the cockpit's own axes; -1 none)
## HAND ONLY (the Developer 2026-11-21: "I need to be able to move a part either connected or independently of other bones, e.g. my
## hand is now offset but I try to move the hand, it still moves the arm"): C toggles. On, a hand's move or turn leaves the arm where
## it was: the forearm's end (the hand's WRIST offset) is pinned where it was before the edit, corrected each frame till it's back
## (_pin_tick), and the elbow's bend hint is kept. Off (CONNECTED), the arm follows the hand as before.
var detach := false
var _pin := {}  # {"i": side, "w": the forearm's end (FpArms space) to hold, "st": the state, "n": frames left}
var _axis_mi: MeshInstance3D
var _root: Node3D  # (the TSF's own body: the marks' frame, FpArms being hidden there)
var _copy_btn: Button
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const AXIS_COLS := [Color(1, 0.3, 0.3), Color(0.35, 1, 0.35), Color(0.4, 0.6, 1)]
## TEST: --cposer-test=<dir>: seat shot, an edit of the right hand, freelook shot, then quits (nothing saved).
var _test_dir := ""
var _test_t := 0.0
var _test_step := 0
## TEST: --cposer-wobble=<dir>: jump mode, both swords drawn, each sword's place from the seat logged per frame (CPWOB), two shots.
var _wob_dir := ""


func setup(main: Node) -> void:
	m = main
	name = "CockpitPoser"
	_build_ui()
	add_child(FocusGrab.new())  # (the keyboard back from a window that popped up)
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--cposer-test="):
			_test_dir = x.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(_test_dir)
		if x.begins_with("--cposer-modtest="):  # (tests: the shield's tune turned 180 degrees, SAVE TO <NAME> MOD into a new mod of that name, quit)
			_modtest.call_deferred(x.get_slice("=", 1))
		if x.begins_with("--cposer-wobble="):
			_wob_dir = x.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(_wob_dir)
	LogBatch.out("COCKPIT POSER on")


# ---------------------------------------------------------------- what's edited

func _arms() -> FpArms:
	return m.fp_arms


## The trial layout on: the machine's own hands and pylons are what's edited (FpBody).
func _body() -> bool:
	return m.cockpit != null and m.cockpit.body


func _mdl() -> MechModel:
	return m.player_model


func _parts() -> Array:
	return BODY_PARTS if _body() else PARTS


## The space the offsets are in, in the world: FpArms' (the sensor's), or the machine's hull frame.
func _frame() -> Transform3D:
	return Transform3D(FpBody.hull_basis(_mdl()), _mdl().global_position) if _body() else _arms().global_transform


func _state(i: int) -> String:
	return FpBody.stance_key(_mdl(), FpBody.hand_state(_mdl(), i)) if _body() else _arms().state_key[i]


func _vec(st: String, side: String, key: String) -> Vector3:
	return FpBody.vec(_mdl().style, st, side, key) if _body() else FpArms.tune_vec(st, side, key)


func _vset(st: String, side: String, key: String, v: Vector3) -> void:
	if _body():
		FpBody.set_vec(_mdl().style, st, side, key, v)
	else:
		FpArms.tune_set(st, side, key, v)


## The tune entry the selected part edits: [state, side/part key, field(s)].
func _target() -> Array:
	var a := _arms()
	match part:
		"hand_l", "hand_r", "wrist_l", "wrist_r", "elbow_l", "elbow_r", "shoulder_l", "shoulder_r":
			var i := 0 if part.ends_with("_l") else 1
			var st := _state(i)
			return [st, "l" if i == 0 else "r", part.get_slice("_", 0)]
		"weapon":
			return [a.weapon_key, "weapon", "weapon"]
		"pylon_l", "pylon_r":
			var ps := FpBody.stance_key(_mdl(), FpBody.pylon_state(_mdl(), 0 if part == "pylon_l" else 1)) if _body() else "pylons"
			return [ps, "l" if part == "pylon_l" else "r", "pylon"]
	return ["", "", ""]


## The part's place in FpArms' space (sensor space), or INF.
func _point(p: String) -> Vector3:
	var a := _arms()
	if a == null:
		return Vector3.INF
	if _body():
		var at := FpBody.point(_mdl(), p) if p in BODY_PARTS else Vector3.INF
		return _frame().affine_inverse() * at if at.is_finite() else at
	match p:
		"hand_l", "hand_r", "wrist_l", "wrist_r", "elbow_l", "elbow_r", "shoulder_l", "shoulder_r":
			var d: Dictionary = a.dbg_pts[0 if p.ends_with("_l") else 1]
			var k := {"hand": "h", "wrist": "w", "elbow": "e", "shoulder": "s"}[p.get_slice("_", 0)] as String
			return d.get(k, Vector3.INF)
		"weapon":
			if a.weapon_key.begins_with("sword") and a._sw_mi != null and a._sw_mi.visible:
				return a._sw_mi.transform.origin
			if a.weapon_key == "dual_sword" and a._sw2_mi != null:
				return a._sw2_mi.transform.origin
			if a.weapon_key.begins_with("shield") and a._fp_shield != null and a._fp_shield.visible:
				return a._fp_shield.transform.origin
		"pylon_l", "pylon_r":
			var i := 0 if p == "pylon_l" else 1
			if i < a.pintles.size() and a.deploy.x > 0.5:
				return ((a.pintles[i] as Dictionary)["root"] as Node3D).position
	return Vector3.INF


func _editable() -> String:  # ("": fine; else why not)
	var t := _target()
	if String(t[0]) == "" and _body():
		return "NO GUN IN THAT HAND (this view's offsets are the guns' only)"
	if String(t[0]) == "":
		return "NO WEAPON STATE TO EDIT (draw the sword or raise the shield; the guns turn with their hand)"
	if part.begins_with("pylon") and _arms().deploy.x < 0.5:
		return "THE PYLON GUNS ARE STOWED (T in PLAY brings them out)"
	if part == "weapon" and String(t[0]) == "dual_sword":
		return ""
	return ""


func _tget(field: String) -> Vector3:
	var t := _target()
	match String(t[2]):
		"wrist":  # (kept in the hand's frame; edited in the cockpit's)
			if field != "pos":
				return Vector3.ZERO
			return (_arms().wrist_basis[0 if t[1] == "l" else 1] as Basis) * FpArms.tune_vec(t[0], t[1], "wrist")
		"hand", "elbow", "shoulder", "pylon":
			return _vec(t[0], t[1], "hand" if t[2] == "pylon" else t[2]) if field == "pos" else _vec(t[0], t[1], "rot")
		"weapon":
			return FpArms.tune_vec(t[0], "weapon", field)
	return Vector3.ZERO


func _tset(field: String, v: Vector3) -> void:
	var t := _target()
	match String(t[2]):
		"wrist":
			if field == "pos":
				FpArms.tune_set(t[0], t[1], "wrist", (_arms().wrist_basis[0 if t[1] == "l" else 1] as Basis).inverse() * v)
		"hand", "elbow", "shoulder", "pylon":
			_vset(t[0], t[1], ("hand" if t[2] == "pylon" else t[2]) if field == "pos" else "rot", v)
		"weapon":
			FpArms.tune_set(t[0], "weapon", field, v)


func _can_turn() -> bool:
	return part.begins_with("hand") or part == "weapon" or part.begins_with("pylon")


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if m == null or (m.pause_menu and m.pause_menu.is_open):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k == KEY_TAB:
			_set_mode("play" if mode == "edit" else "edit")
			_handled()
			return
		if k == KEY_F:
			_set_mode("play" if mode == "free" else "free")
			_handled()
			return
	if mode == "play":
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			var pk: int = event.physical_keycode
			if pk == KEY_Z and event.ctrl_pressed:
				_undo_last()
				pk = KEY_NONE
			match pk:
				KEY_C:
					_toggle_detach()
				KEY_R, KEY_M:  # (M as the Pose Lab's; R as before)
					turn = not turn and _can_turn()
					_wheel_undo = false
				KEY_X, KEY_Y, KEY_Z:
					axis = [KEY_X, KEY_Y, KEY_Z].find(pk)
					_wheel_undo = false
				KEY_ESCAPE:
					axis = -1
				KEY_BRACKETLEFT, KEY_COMMA:
					_step(-1)
				KEY_BRACKETRIGHT, KEY_PERIOD:
					_step(1)
				KEY_BACKSPACE:
					_push_undo()
					_reset_part()
				KEY_B:
					_before_after()
				KEY_S:
					if event.ctrl_pressed:
						_save()
		_handled()
		return
	var over_ui := _panel.get_global_rect().has_point(_panel.get_global_mouse_position())
	if event is InputEventMouseButton:
		if over_ui:
			return  # (the panel's buttons)
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mode == "free":
				_pick(mb.position)
			_drag = mb.pressed
			if mb.pressed:
				_push_undo()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mode == "free":
			_look = mb.pressed
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_wheel(1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _look:
			_yaw -= mm.relative.x * LOOK
			_pitch = clampf(_pitch - mm.relative.y * LOOK, -1.5, 1.5)
		elif _drag:
			_drag_by(mm.relative)
		if not over_ui:
			_handled()


func _handled() -> void:
	get_viewport().set_input_as_handled()


func _before_after() -> void:
	var on := not (FpBody.tune_on if _body() else FpArms.tune_on)
	if _body():
		FpBody.tune_on = on
	else:
		FpArms.tune_on = on
	_say("AFTER (your edits)" if on else "BEFORE (the game's own)")


## The TSF's own body: the picked part's offset and turn on the other side too, mirrored.
func _copy_side() -> void:
	var t := _target()
	if not _body() or String(t[0]) == "":
		return
	if String(t[0]).begins_with("gun_2h") or String(t[0]).begins_with("gun_support"):
		_say("ONE GUN IN BOTH HANDS: nothing to copy")
		return
	_push_undo()
	var o := "r" if t[1] == "l" else "l"
	var key := "elbow" if t[2] == "elbow" else "hand"
	_vset(t[0], o, key, _vec(t[0], t[1], key) * Vector3(-1, 1, 1))
	if key == "hand":
		_vset(t[0], o, "rot", _vec(t[0], t[1], "rot") * Vector3(1, -1, -1))
	_say("%s copied to the other side" % PART_NAMES[part])


func _push_undo() -> void:
	_undos.append((FpBody.TUNE if _body() else FpArms.TUNE).duplicate(true))
	if _undos.size() > 60:
		_undos.pop_front()
	_undo = _undos[-1]
	_wheel_undo = false


func _undo_last() -> void:
	if _undos.is_empty():
		_say("NOTHING TO UNDO")
		return
	if _body():
		FpBody.TUNE = _undos.pop_back()
	else:
		FpArms.TUNE = _undos.pop_back()
	_pin = {}
	_wheel_undo = false
	_say("UNDONE")


func _fine() -> float:
	return 0.25 if Input.is_physical_key_pressed(KEY_SHIFT) else (3.0 if Input.is_physical_key_pressed(KEY_CTRL) else 1.0)


func _step(d: int) -> void:
	_wheel_undo = false
	var ps := _parts()
	part = ps[wrapi(ps.find(part) + d, 0, ps.size())]
	if turn and not _can_turn():
		turn = false


func _set_mode(md: String) -> void:
	if md == mode:
		return
	var was := mode
	mode = md
	var p = m.player
	if was == "play":
		_was_input = p.input_enabled
		p.input_enabled = false
	if md == "play":
		p.input_enabled = _was_input
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_drag = false
		_look = false
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if md == "free" and was != "free":
		var cam: Camera3D = m.sensor_cam
		_eye = cam.global_transform
		# (back a little and up, so the arms are in front of you)
		_eye.origin += cam.global_basis * Vector3(0, 2.0, 9.0)
		var f := -cam.global_basis.z
		_yaw = atan2(-f.x, -f.z)
		_pitch = asin(clampf(f.y, -1.0, 1.0)) - 0.15
		var ea := _arg("--cposer-eye=")  # (tests: the freelook camera at x,y,z (sensor space) looking at x,y,z)
		if ea != "":
			var n := ea.split(",")
			var at: Vector3 = _frame() * Vector3(float(n[0]), float(n[1]), float(n[2]))
			var to: Vector3 = _frame() * Vector3(float(n[3]), float(n[4]), float(n[5]))
			_eye.origin = at
			var d := (to - at).normalized()
			_yaw = atan2(-d.x, -d.z)
			_pitch = asin(clampf(d.y, -1.0, 1.0))
	if was == "free" and md != "free":
		m.chase_view.visible = false
		m.get_viewport().disable_3d = false
		m.hud.visible = true
		m._sync_views()
	LogBatch.out("COCKPIT POSER mode %s" % md)


# ---------------------------------------------------------------- editing

func _cam() -> Camera3D:
	return m.sensor_cam


## A world-space vector into FpArms' own space.
func _to_local(v: Vector3) -> Vector3:
	return _frame().basis.inverse() * v


func _toggle_detach() -> void:
	if _body():
		return  # (the machine's own arm: it always follows)
	detach = not detach
	_pin = {}
	_say("HAND ONLY: the arm stays put (the shield: its hand and arm stay)" if detach else "CONNECTED: the arm follows the hand")


## Before a hand's edit in HAND ONLY: the forearm's end as it is now, to hold there.
## The shield too (the Developer 2026-11-21: "need to move shield independently too"): its hand, forearm's end and elbow held.
func _pin_begin() -> void:
	if not detach:
		return
	var a := _arms()
	var sh := part == "weapon" and a.weapon_key.begins_with("shield")
	if not (part.begins_with("hand") or sh):
		return
	var i := (0 if part.ends_with("_l") else 1) if not sh else int(a.shield_side)
	if _pin.is_empty() or int(_pin["i"]) != i or bool(_pin.get("sh", false)) != sh:
		var d: Dictionary = a.dbg_pts[i]
		var w: Vector3 = d.get("w", Vector3.INF)
		if not w.is_finite():
			return
		_pin = {"i": i, "w": w, "st": String(a.state_key[i]), "sh": sh}
		if sh:
			_pin["h"] = d.get("h", w)
			_pin["e"] = d.get("e", w)
	_pin["n"] = 60 if sh else 30


## The selected part's offset moved by `d`; in HAND ONLY the elbow's bend hint kept (FpArms: hint = e + hand - (s + h) / 2).
func _move_by(d: Vector3) -> void:
	_pin_begin()
	_tset("pos", _tget("pos") + d)
	if detach and part.begins_with("hand"):
		var t := _target()
		FpArms.tune_set(t[0], t[1], "elbow", FpArms.tune_vec(t[0], t[1], "elbow") - d * 0.5)


## HAND ONLY: the forearm's end walked back to where it was pinned (its offset is linear in the hand's frame, so a step or two).
func _pin_tick() -> void:
	if _pin.is_empty():
		return
	var a := _arms()
	var i := int(_pin["i"])
	var st := String(_pin["st"])
	if mode == "play" or String(a.state_key[i]) != st or int(_pin["n"]) <= 0:
		_pin = {}
		return
	_pin["n"] = int(_pin["n"]) - 1
	var w: Vector3 = (a.dbg_pts[i] as Dictionary).get("w", Vector3.INF)
	if not w.is_finite():
		return
	var sk := "l" if i == 0 else "r"
	var d: Dictionary = a.dbg_pts[i]
	if _pin.has("h"):  # (the shield's hand first: its offset straight onto where it was)
		var eh: Vector3 = (_pin["h"] as Vector3) - (d.get("h", Vector3.ZERO) as Vector3)
		if eh.length() > 0.0005:
			FpArms.tune_set(st, sk, "hand", FpArms.tune_vec(st, sk, "hand") + eh)
			return
	var err: Vector3 = (_pin["w"] as Vector3) - w
	if err.length() > 0.0005:
		FpArms.tune_set(st, sk, "wrist", FpArms.tune_vec(st, sk, "wrist") + (a.wrist_basis[i] as Basis).inverse() * err)
		return
	if _pin.has("e"):  # (then the elbow's bend, its hint nudged toward where the elbow was)
		var ee: Vector3 = (_pin["e"] as Vector3) - (d.get("e", Vector3.ZERO) as Vector3)
		if ee.length() > 0.01:
			FpArms.tune_set(st, sk, "elbow", FpArms.tune_vec(st, sk, "elbow") + ee)


func _drag_by(rel: Vector2) -> void:
	if _editable() != "":
		return
	var fine := _fine()
	var cam := _cam()
	if turn and _can_turn():
		_pin_begin()
		var r := _tget("rot")
		var R := Basis.from_euler(r * (PI / 180.0))
		var ax_up := _to_local(cam.global_basis.y).normalized()
		var ax_rt := _to_local(cam.global_basis.x).normalized()
		R = Basis(ax_up, deg_to_rad(rel.x * TURN_PX * fine)) * Basis(ax_rt, deg_to_rad(rel.y * TURN_PX * fine)) * R
		_tset("rot", R.get_euler() * (180.0 / PI))
		return
	var pt := _point(part)
	var dist := 10.0
	if pt.is_finite():
		dist = maxf(cam.global_position.distance_to(_frame() * pt), 2.0)
	var k := MOVE_PX * dist / 10.0 * fine
	var dw: Vector3 = cam.global_basis.x * rel.x * k - cam.global_basis.y * rel.y * k
	var dl := _to_local(dw)
	if axis >= 0:  # (along the picked axis only)
		dl = AXES[axis] * dl.dot(AXES[axis])
	_move_by(dl)


func _wheel(d: float) -> void:
	if _editable() != "":
		return
	var fine := _fine()
	var cam := _cam()
	if not _wheel_undo:
		_push_undo()
		_wheel_undo = true
	if axis >= 0:  # (the Pose Lab's way: about the picked axis, or along it with M)
		if turn and _can_turn():
			_pin_begin()
			var Ra := Basis.from_euler(_tget("rot") * (PI / 180.0))
			_tset("rot", (Basis(AXES[axis], deg_to_rad(d * WHEEL_DEG * fine)) * Ra).get_euler() * (180.0 / PI))
		else:
			_move_by(AXES[axis] * d * 0.05 * fine)
		return
	if turn and _can_turn():
		_pin_begin()
		var R := Basis.from_euler(_tget("rot") * (PI / 180.0))
		R = Basis(_to_local(-cam.global_basis.z).normalized(), deg_to_rad(d * WHEEL_DEG * fine)) * R
		_tset("rot", R.get_euler() * (180.0 / PI))
	else:
		_move_by(_to_local(-cam.global_basis.z * d * WHEEL_M * fine))


func _reset_part() -> void:
	_pin = {}
	if _body():
		var t := _target()
		for k: String in (["elbow"] if t[2] == "elbow" else ["hand", "rot"]):
			FpBody.clear(_mdl().style, t[0], t[1], k)
	else:
		_tset("pos", Vector3.ZERO)
		_tset("rot", Vector3.ZERO)
	_say("%s back to the game's (%s)" % [PART_NAMES[part], _target()[0]])


func _reset_state() -> void:
	var st := String(_target()[0])
	if st != "":
		if _body():
			FpBody.clear(_mdl().style, st)
		else:
			FpArms.TUNE.erase(st)
		_say("ALL OF %s back to the game's" % st.to_upper())


## Freelook: click a part's dot to pick it.
func _pick(pos: Vector2) -> void:
	var cam := _cam()
	var vp_size := Vector2(m.world_vp.size)
	var win := get_viewport().get_visible_rect().size
	var best := ""
	var bd := 40.0
	for p in _parts():
		var pt := _point(p)
		if not pt.is_finite():
			continue
		var w: Vector3 = _frame() * pt
		if cam.is_position_behind(w):
			continue
		var sp := cam.unproject_position(w) / vp_size * win
		var d := sp.distance_to(pos)
		if d < bd:
			bd = d
			best = p
	if best != "":
		if best != part:
			_wheel_undo = false
		part = best
		if turn and not _can_turn():
			turn = false


func _modtest(mod_name: String) -> void:
	for k in 60:
		await get_tree().process_frame
	var st: Dictionary = FpArms.TUNE.get("shield", {})  # (the shield as the seat holds it, turned 180 degrees about its Z)
	var w: Dictionary = st.get("weapon", {})
	var rt: Array = w.get("rot", [0.0, 0.0, 0.0])
	w["rot"] = [rt[0], rt[1], wrapf(float(rt[2]) + 180.0, -180.0, 180.0)]
	st["weapon"] = w
	FpArms.TUNE["shield"] = st
	var r := Mods.create_mod(mod_name)
	print("CP MODTEST tune keys %d" % FpArms.TUNE.size())
	print("CP MODTEST " + _save_mod(String(r.get("id", ""))))
	get_tree().quit()


## SAVE TO <NAME> MOD (ModSavePanel): the whole first-person tune (FpArms.TUNE, data/fp_pose_tune.json) into that mod.
func _save_mod(id: String) -> String:
	var msg := ModSavePanel.write(id, FpBody.PATH, JSON.stringify(FpBody.TUNE, "  ", true), "guns from the TSF's own head") if _body() else \
		ModSavePanel.write(id, FpArms.TUNE_PATH, JSON.stringify(FpArms.TUNE, "  ", true), "cockpit arms tune")
	_say(msg)
	return msg


func _save() -> void:
	if _body():
		FpBody.tune_save()
	else:
		FpArms.tune_save()
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dir := "res://docs/cockpit_poses/%s" % stamp
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var f := FileAccess.open(dir + "/tune.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"view": "tsf body" if _body() else "cockpit arms", "tune": FpBody.TUNE if _body() else FpArms.TUNE, "states_now": {"left": _state(0), "right": _state(1),
			"weapon": "" if _body() else _arms().weapon_key}, "tsf": String(m.player_model.style) if "style" in m.player_model else ""}, "  ", true))
		f.close()
	var img: Image = m.world_vp.get_texture().get_image()
	if img != null:
		img.save_png(ProjectSettings.globalize_path(dir + "/sensor_view.png"))
	var shot := get_viewport().get_texture().get_image()
	if shot != null:
		shot.save_png(ProjectSettings.globalize_path(dir + "/screen.png"))
	_say("SAVED: in the game now (%s) + docs/cockpit_poses/%s" % [(FpBody.PATH if _body() else FpArms.TUNE_PATH).trim_prefix("res://"), stamp])
	LogBatch.out("COCKPIT POSER saved %s" % dir)


## The pylons refitted: the scene again with them (main.my_livery), the edits kept (FpArms.TUNE is static).
func _refit(load: String, sw: String) -> void:
	pylons = load
	sweep = sw
	LogBatch.out("COCKPIT POSER pylons %s, guns %s: reloading" % [load, sw])
	m.get_tree().reload_current_scene.call_deferred()


func _say(t: String) -> void:
	_toast = t
	_toast_t = 4.0


# ---------------------------------------------------------------- per frame (main.gd, after the cameras)

func apply(dt: float) -> void:
	var a := _arms()
	if a == null:
		return
	if mode == "free":
		var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
		if true:
			var wish := Vector3(_key(KEY_D) - _key(KEY_A), _key(KEY_E) - _key(KEY_Q), _key(KEY_S) - _key(KEY_W))
			_eye.origin += b * wish * FLY * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0) * dt
		_eye.basis = b
		var cam: Camera3D = m.sensor_cam
		cam.global_transform = _eye
		cam.near = 0.05
		m.chase_view.visible = true
		m.get_viewport().disable_3d = true
		m.hud.visible = false
	if mode != "play" and not Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pin_tick()
	_marks_tick()
	_ui_tick(dt)
	if _test_dir != "":
		_test_tick(dt)
	if _wob_dir != "":
		_wob_tick(dt)


func _test_tick(dt: float) -> void:
	_test_t += dt
	var steps := [
		[0.3, func() -> void:
			if pylons != "" and not m.weapons.use_pintles:
				m.weapons.toggle()],
		[2.5, func() -> void: _snap("1_play")],
		[3.0, func() -> void: _set_mode("edit")],
		[3.5, func() -> void: _snap("2_edit_seat")],
		[3.6, func() -> void:
			part = "hand_r"
			_tset("pos", Vector3(-1.5, 1.0, 0.0))
			turn = true
			_tset("rot", Vector3(0, 30, 0))
			if pylons != "":
				FpArms.tune_set("pylons", "r", "hand", Vector3(-1.0, -1.0, 0.0))
				FpArms.tune_set("pylons", "r", "rot", Vector3(0, 0, 35))
			LogBatch.out("CPOSER TEST wrist_l before %s hand %s" % [str(_point("wrist_l")), str(_point("hand_l"))])
			part = "wrist_l"  # (the left forearm's end 0.5 m up its hand, along Y as the X / Y / Z keys pick it)
			axis = 1
			_tset("pos", _tget("pos") + Vector3(0, 0.5, 0))
			axis = -1],
		[4.2, func() -> void:
			LogBatch.out("CPOSER TEST wrist_l after %s hand %s" % [str(_point("wrist_l")), str(_point("hand_l"))])
			_snap("3_edit_moved")
			detach = true  # (HAND ONLY: the left hand up 0.8 m, its forearm's end to stay)
			part = "hand_l"
			LogBatch.out("CPOSER TEST detach before w %s h %s" % [str(_point("wrist_l")), str(_point("hand_l"))])
			_move_by(Vector3(0, 0.8, 0))],
		[4.35, func() -> void:
			LogBatch.out("CPOSER TEST detach after w %s h %s" % [str(_point("wrist_l")), str(_point("hand_l"))])
			_snap("3b_hand_only")
			if _arms().weapon_key.begins_with("shield"):  # (--cposer-hands=t92_gun: the shield moved and turned, its hand and arm to stay)
				part = "weapon"
				_pin = {}
				LogBatch.out("CPOSER TEST shield before sh %s %s" % [str(_point("weapon")), str(_arms().dbg_pts[0])])
				_move_by(Vector3(0.6, 0.6, 0))
				turn = true
				_tset("rot", Vector3(0, 0, 20))
				turn = false
			else:
				detach = false],
		[4.9, func() -> void:
			if part == "weapon":
				LogBatch.out("CPOSER TEST shield after sh %s %s" % [str(_point("weapon")), str(_arms().dbg_pts[0])])
				_snap("3c_shield_only")
				detach = false],
		[4.4, func() -> void: _set_mode("free")],
		[5.2, func() -> void: _snap("4_free")],
		[5.4, func() -> void:
			_set_mode("play")
			if m.sword != null:
				m.sword.toggle_rifles(3)],
		[7.5, func() -> void:
			if m.sword != null:
				m.sword.toggle()],
		[11.0, func() -> void:
			_set_mode("edit")
			part = "weapon"
			turn = true
			_tset("rot", Vector3(0, 0, 25))
			LogBatch.out("CPOSER TEST sword states %s %s weapon %s at %s" % [_arms().state_key[0], _arms().state_key[1], _arms().weapon_key, str(_point("weapon"))])],
		[11.5, func() -> void: _snap("5_sword_edit")],
		[11.7, func() -> void: _set_mode("free")],
		[12.5, func() -> void: _snap("6_sword_free")],
		[12.7, func() -> void:
			FpArms.TUNE = {}
			LogBatch.out("CPOSER TEST states %s %s weapon %s marks %s" % [_arms().state_key[0], _arms().state_key[1], _arms().weapon_key, str(_point("hand_r"))])
			m.get_tree().quit()],
	]
	if _body():  # (the TSF's own body: its hand and pylon moved and turned, copied over, the freelook)
		steps = [
			[0.3, steps[0][1]],
			[2.5, func() -> void: _set_mode("edit")],
			[2.9, func() -> void: _snap("1_edit_seat")],
			[3.0, func() -> void:
				part = "hand_r"
				LogBatch.out("CPOSER BODY before %s %s" % [str(_point("hand_l")), str(_point("hand_r"))])
				_push_undo()
				_move_by(Vector3(0.6, 0.8, 0.0))
				_tset("rot", Vector3(0, 0, -25))
				_copy_side()
				LogBatch.out("CPOSER BODY states %s %s %s" % [_state(0), _state(1), str(_target())])],
			[3.4, func() -> void:
				LogBatch.out("CPOSER BODY after %s %s" % [str(_point("hand_l")), str(_point("hand_r"))])
				_snap("2_edit_moved")
				_set_mode("free")],
			[3.9, func() -> void: _snap("3_free")],
			[4.0, func() -> void:
				_undo_last()
				_undo_last()],
			[4.4, func() -> void:
				LogBatch.out("CPOSER BODY undone %s %s" % [str(_point("hand_l")), str(_point("hand_r"))])
				m.get_tree().quit()],
		]
	while _test_step < steps.size() and _test_t >= float(steps[_test_step][0]):
		(steps[_test_step][1] as Callable).call()
		_test_step += 1


func _wob_tick(dt: float) -> void:
	_test_t += dt
	var p = m.player
	if _test_step == 0 and _test_t > 0.5:
		p.set_hover(true)
		p.pos.y = Terrain.ground_top(p.pos.x, p.pos.z) + 20.0
		p.vel = Vector3.ZERO
		p.hover_alt = 20.0
		p.grounded = false
		p.prev_pos = p.pos
		_test_step = 1
	elif _test_step == 1 and _test_t > 1.5:
		m.sword.toggle_rifles(3)
		_test_step = 2
	elif _test_step == 2 and _test_t > 3.5:
		m.sword.toggle(true, true)
		if "--cposer-wob-fly" in OS.get_cmdline_user_args():
			p.auto = {"w": 1.0, "boost": true, "dodge": false}
		_test_step = 3
	elif _test_step == 3 and _test_t > 8.0:
		var a := _arms()
		var t1: Transform3D = a._sw_mi.transform if a._sw_mi != null and a._sw_mi.visible else Transform3D()
		var t2: Transform3D = a._sw2_mi.transform if a._sw2_mi != null and a._sw2_mi.visible else Transform3D()
		LogBatch.out("CPWOB t=%.3f mode=%s st=%s/%s s1=%s s1y=%s s2=%s s2y=%s h2=%s" % [_test_t, Hud.mode_text(p), a.state_key[0], a.state_key[1],
			str(t1.origin), str(t1.basis.y), str(t2.origin), str(t2.basis.y), str(a._sw2_hand)])
		if _test_t > 9.0 and not FileAccess.file_exists(_wob_dir.path_join("w1.png")):
			_snap_to(_wob_dir, "w1")
		if _test_t > 10.3 and not FileAccess.file_exists(_wob_dir.path_join("w2.png")):
			_snap_to(_wob_dir, "w2")
		if _test_t > 13.0:
			m.get_tree().quit()


func _snap_to(dir: String, nm: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(dir.path_join(nm + ".png"))


func _snap(nm: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(_test_dir.path_join(nm + ".png"))


func _key(k: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


func _marks_tick() -> void:
	var a: Node3D = _arms()
	if _body():
		if _root == null:
			_root = Node3D.new()
			a.get_parent().add_child(_root)
		_root.global_transform = _frame()
		a = _root
	if _axis_mi == null:
		_axis_mi = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.025
		cm.bottom_radius = 0.025
		cm.height = 3.0
		cm.radial_segments = 6
		_axis_mi.mesh = cm
		var am := StandardMaterial3D.new()
		am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		am.no_depth_test = true
		am.render_priority = 10
		_axis_mi.material_override = am
		_axis_mi.layers = 2
		_axis_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a.add_child(_axis_mi)
	var ap := _point(part)
	_axis_mi.visible = mode != "play" and axis >= 0 and ap.is_finite()
	if _axis_mi.visible:  # (the cylinder's length is its Y: turned onto the picked axis)
		var b := Basis.IDENTITY
		if axis == 0:
			b = Basis(Vector3.BACK, -PI / 2.0)
		elif axis == 2:
			b = Basis(Vector3.RIGHT, PI / 2.0)
		_axis_mi.transform = Transform3D(b, ap)
		(_axis_mi.material_override as StandardMaterial3D).albedo_color = AXIS_COLS[axis]
	for p in _parts():
		if not _marks.has(p):
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.11
			sm.height = 0.22
			sm.radial_segments = 10
			sm.rings = 5
			mi.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.no_depth_test = true
			mat.render_priority = 10
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mi.material_override = mat
			mi.layers = 2
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			a.add_child(mi)
			_marks[p] = mi
		var mk: MeshInstance3D = _marks[p]
		var pt := _point(p)
		mk.visible = mode != "play" and pt.is_finite()
		if mk.visible:
			mk.position = pt
			var sel: bool = p == part
			(mk.material_override as StandardMaterial3D).albedo_color = Color(1, 0.85, 0.1, 0.95) if sel else Color(0.3, 0.85, 1.0, 0.6)
			mk.scale = Vector3.ONE * (1.4 if sel else 1.0)


# ---------------------------------------------------------------- the panel

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 95
	add_child(_layer)
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.86)
	sb.set_content_margin_all(10)
	sb.border_color = Color(1, 0.75, 0.2, 0.7)
	sb.set_border_width_all(1)
	_panel.add_theme_stylebox_override("panel", sb)
	_layer.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_panel.add_child(v)
	var title := Label.new()
	title.text = "COCKPIT POSER"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1, 0.8, 0.3))
	v.add_child(title)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 13)
	v.add_child(_info)
	var grid := GridContainer.new()
	grid.columns = 2
	v.add_child(grid)
	for p in PARTS:
		var b := Button.new()
		b.text = PART_NAMES[p]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void:
			part = p
			if turn and not _can_turn():
				turn = false)
		grid.add_child(b)
		_btns[p] = b
	var row := HBoxContainer.new()
	v.add_child(row)
	_mode_btn = _btn(row, "MOVE", func() -> void: turn = not turn and _can_turn())
	_detach_btn = _btn(row, "CONNECTED (C)", _toggle_detach)
	_btn(row, "RESET PART", _reset_part)
	_btn(row, "RESET STATE", _reset_state)
	var row2 := HBoxContainer.new()
	v.add_child(row2)
	_btn(row2, "BEFORE / AFTER", _before_after)
	_btn(row2, "UNDO", _undo_last)
	_btn(row2, "SAVE", _save)
	_copy_btn = _btn(row2, "COPY TO OTHER SIDE", _copy_side)
	v.add_child(ModSavePanel.new().setup("the cockpit arms' tune", _save_mod, 12))
	var pv := VBoxContainer.new()
	v.add_child(pv)
	_pyl_row = pv
	var pl := Label.new()
	pl.text = "LOADOUT (HANDS, PYLONS)"
	pl.add_theme_font_size_override("font_size", 12)
	pv.add_child(pl)
	var cur_load := String(m.weapons.pintle_load)
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 12)
	for q in PYLON_LOADS:
		ob.add_item(String(q[1]))
	ob.select(maxi(PYLON_LOADS.map(func(q): return q[0]).find(cur_load), 0))
	ob.item_selected.connect(func(k: int) -> void: _refit(String(PYLON_LOADS[k][0]), sweep))
	pv.add_child(ob)
	var ob3 := OptionButton.new()
	ob3.focus_mode = Control.FOCUS_NONE
	ob3.add_theme_font_size_override("font_size", 12)
	for q in HAND_LOADS:
		ob3.add_item(String(q[1]))
	ob3.select(maxi(HAND_LOADS.map(func(q): return q[0]).find(hands), 0))
	ob3.item_selected.connect(func(k: int) -> void:
		hands = String(HAND_LOADS[k][0])
		_refit(pylons if pylons != "" else cur_load, sweep))
	pv.add_child(ob3)
	var ob2 := OptionButton.new()
	ob2.focus_mode = Control.FOCUS_NONE
	ob2.add_theme_font_size_override("font_size", 12)
	for q in SWEEPS:
		ob2.add_item(String(q[1]))
	var cur_sweep := String(m.player_model.livery.get("sweep", "forward"))
	ob2.select(1 if cur_sweep == "overhead" else 0)
	ob2.item_selected.connect(func(k: int) -> void: _refit(pylons if pylons != "" else cur_load, String(SWEEPS[k][0])))
	pv.add_child(ob2)
	_deploy_btn = _btn(pv, "DEPLOY PYLON GUNS  (T)", func() -> void: m.weapons.toggle())
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
	v.add_child(_hint)


func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _ui_tick(dt: float) -> void:
	var a := _arms()
	var edit := mode != "play"
	for p in PARTS:
		(_btns[p] as Button).button_pressed = p == part
		(_btns[p] as Button).visible = p in _parts()
		(_btns[p] as Button).get_parent().visible = edit
	_copy_btn.visible = _body()
	_detach_btn.visible = not _body()
	_mode_btn.get_parent().visible = edit
	(_mode_btn.get_parent().get_parent().get_child(4) as Control).visible = edit
	_mode_btn.text = ("TURN" if turn and _can_turn() else "MOVE") + ("  [%s]" % "XYZ"[axis] if axis >= 0 else "")
	_detach_btn.text = "HAND ONLY (C)" if detach else "CONNECTED (C)"
	_pyl_row.visible = edit
	_deploy_btn.text = "STOW PYLON GUNS  (T)" if m.weapons.use_pintles else "DEPLOY PYLON GUNS  (T)"
	var t := _target()
	var lines := []
	lines.append("MODE: %s" % {"play": "PLAY  (TAB edit from the seat, F freelook)", "edit": "EDIT FROM THE SEAT  (TAB back to play, F freelook)",
		"free": "FREELOOK  (F back to play, TAB to the seat)"}[mode])
	lines.append("LEFT HAND: %s    RIGHT HAND: %s    WEAPON: %s" % [_state(0).to_upper() if _state(0) != "" else "-", _state(1).to_upper() if _state(1) != "" else "-", a.weapon_key.to_upper() if a.weapon_key != "" else "-"])
	if _body():
		lines.append("THE TSF'S OWN BODY: this view's gun offsets, for the %s" % _mdl().style.to_upper())
	if edit:
		var why := _editable()
		lines.append("EDITING: %s  in state %s" % [PART_NAMES[part], String(t[0]).to_upper() if String(t[0]) != "" else "-"])
		if why != "":
			lines.append(why)
		else:
			var pv := _tget("pos")
			lines.append("  OFFSET  %+.2f  %+.2f  %+.2f  m" % [pv.x, pv.y, pv.z])
			if _can_turn():
				var rv := _tget("rot")
				lines.append("  TURN    %+.1f  %+.1f  %+.1f  deg" % [rv.x, rv.y, rv.z])
	if not (FpBody.tune_on if _body() else FpArms.tune_on):
		lines.append("SHOWING: BEFORE (the game's own placement)  B for yours")
	if _toast_t > 0.0:
		_toast_t -= dt
		lines.append(_toast)
	_info.text = "\n".join(lines)
	_hint.text = ("LMB drag: move across the view (along the axis if picked)   X / Y / Z: axis   wheel: turn about it, M: move along it\nno axis: wheel in / out   Esc: drop axis   Shift fine, Ctrl coarse   Ctrl+Z: undo   C: hand only / connected\n[ / ]: part   Backspace: reset part   B: before/after   Ctrl+S: save" +
		("\nRMB hold: look   WASD Q E: fly   click a dot to pick it" if mode == "free" else "")) if edit else \
		"Use your usual keys to change what the hands hold (5 sword, MMB 1H/2H, T pylons, H+click holster ...)"
