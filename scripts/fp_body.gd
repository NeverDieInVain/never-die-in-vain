class_name FpBody
## THE GUNS FROM THE TSF'S OWN HEAD (the Developer 2026-12-13: "add a new subset of gun offsets ... for this alternate first person
## mode ... overhead pintles sit in the middle of the players screen, the hand guns sit quite close together in the middle. The game
## would still use the TSF's real arm / hand, theyd just have slightly different offsets visible to the first person camera than the
## third person camera"): COCKPIT LAYOUT's trial (Cockpit.body) only. The machine is posed as ever, then its hands and gun pylons are
## moved by these offsets and its real arms solved to reach them (MechModel._pose's end). Only while the seat's view is the one shown
## (Cockpit.body_show sets MechModel.fp_body): the chase views, the other players' machines and the old cockpits' FpArms
## (data/fp_pose_tune.json) never read them.
##
## data/fp_body_tune.json, written by the COCKPIT POSER while this layout's on:
##   { "<style>" | "all": { "<state>": { "l" | "r": { "hand": [x,y,z], "rot": [deg x,y,z], "elbow": [x,y,z] } } } }
##   metres in the machine's hull frame (x right, y up, z back). state: gun, gun_2h, gun_support (the hand under a two-handed gun, on
##   top of gun_2h's), pylons_fwd, pylons_over (the gun arms' two layouts). "<state>_noe": the same low and fast, blended by the
##   stance; without one, the standing one's. A machine's own entry over "all"'s, value by value.

const PATH := "res://data/fp_body_tune.json"
const EASE := 4.0  # 1/s: an offset in and out as a hand changes what it holds

static var TUNE := {}
static var tune_on := not ("--fp-tune-off" in OS.get_cmdline_user_args())
static var _read := false


static func tune_load() -> void:
	_read = true
	TUNE = {}
	if FileAccess.file_exists(PATH):
		var d: Variant = Mods.read_json(PATH)
		if d is Dictionary:
			TUNE = d


static func tune_save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(TUNE, "  ", true))
		f.close()


static func vec(style: String, state: String, side: String, key: String) -> Vector3:
	if not _read:
		tune_load()
	for st: String in ([state, state.trim_suffix("_noe")] if state.ends_with("_noe") else [state]):
		for sty: String in [style, "all"]:
			var a: Variant = ((TUNE.get(sty, {}) as Dictionary).get(st, {}) as Dictionary).get(side, {}).get(key, null)
			if a is Array and (a as Array).size() == 3:
				return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func set_vec(style: String, state: String, side: String, key: String, v: Vector3) -> void:
	var e: Dictionary = TUNE.get_or_add(style, {}).get_or_add(state, {}).get_or_add(side, {})
	e[key] = [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


## A machine's own entry gone (key "": the state's side whole; side "": the state whole): back to "all"'s.
static func clear(style: String, state: String, side := "", key := "") -> void:
	var s: Dictionary = (TUNE.get(style, {}) as Dictionary)
	if side == "":
		s.erase(state)
	elif key == "":
		(s.get(state, {}) as Dictionary).erase(side)
	else:
		((s.get(state, {}) as Dictionary).get(side, {}) as Dictionary).erase(key)


## Standing's and NOE's, blended by the stance.
static func _blend(m: MechModel, state: String, side: String, key: String) -> Vector3:
	var k := smoothstep(0.0, 1.0, m._stance_eased)
	var a := vec(m.style, state, side, key) if k < 1.0 else Vector3.ZERO
	return a.lerp(vec(m.style, state + "_noe", side, key), k) if k > 0.0 else a


## What hand i has, as these offsets key it; "": none of theirs (a sword, a shield, an empty fist).
static func hand_state(m: MechModel, i: int) -> String:
	if (m.sword_two_hand and not (m.sword_one_hand and i != m.sword_hand)) or (i == 0 and m.sword2_held) or (m.shield_fitted and i == m.shield_side):
		return ""
	if m._two_k > 0.0:
		return "gun_support" if i == 0 else "gun_2h"
	return "" if m._bare_hands or m.holster_shown(i) else "gun"


## The gun arms' layout now: "pylons_fwd" / "pylons_over".
static func pylon_state(m: MechModel, i: int) -> String:
	return "pylons_fwd" if _over_k(m, i) < 0.5 else "pylons_over"


## 0 in the forward layout .. 1 in the overhead's (PINTLE AUTO takes a forward machine's there: MechV3._jian_slot).
static func _over_k(m: MechModel, i: int) -> float:
	var pms: Array = m.style_state.get("v3_pint", [])
	if i >= pms.size() or String((pms[i] as Dictionary).get("mode", "over")) != "fwd" or bool((pms[i] as Dictionary).get("auto_direct", false)):
		return 1.0
	return smoothstep(0.0, 1.0, m.pyl_slot_k[i])


## The state with its stance, for the poser.
static func stance_key(m: MechModel, state: String) -> String:
	return state + "_noe" if state != "" and m._stance_eased > 0.5 else state


## The machine's hull frame (the offsets'): its own, the drawn lean taken out.
static func hull_basis(m: MechModel) -> Basis:
	return m.global_basis.orthonormalized() * m.lean_comp.inverse()


## MechModel._pose, its arms and gun pylons posed, before the pauldrons follow them. Undone at the next pose's start (PoseOffsets.restore).
static func apply(m: MechModel, dt: float) -> void:
	if not tune_on:
		return
	var up := (1.0 - clampf(m.kneel, 0.0, 1.0)) * (1.0 - clampf(m._brace_w, 0.0, 1.0)) if m._dn_t < 0.0 and m._rs_t < 0.0 else 0.0
	var to_t := (m.lean_comp * m.hips.basis * m.torso.basis).orthonormalized().inverse()  # hull -> torso
	var w := [0.0, 0.0]
	for i in 2:
		var st := hand_state(m, i)
		if st != "":
			m.fp_state[i] = st
		var want := 1.0 if st != "" else 0.0
		m.fp_body_w[i] = want if m.fp_body_w[i] < 0.0 else move_toward(m.fp_body_w[i], want, dt * EASE)
		var k := smoothstep(0.0, 1.0, m.fp_body_w[i]) * up
		k *= 1.0 - m._holster_weight(i)
		k *= 1.0 - MechModel.reload_weight(m._reload[i])  # (the arm down at the hip rack)
		k *= 1.0 - clampf(float(m.punch_w[i]), 0.0, 1.0)
		k *= 1.0 - clampf(m.arm_ovr_w[i], 0.0, 1.0)
		if i == m.grab_side:
			k *= 1.0 - clampf(m.grab_w, 0.0, 1.0)
		if i == 0:
			k *= 1.0 - clampf(m._hard_env * 1.3, 0.0, 1.0)
		w[i] = k
	if m._two_k > 0.0 and m.arms[0].visible and m.arms[1].visible and hand_state(m, 1) == "gun_2h":
		_two_hands(m, to_t, minf(w[0], w[1]))
	else:
		for i in 2:
			if w[i] > 0.0 and m.arms[i].visible:
				_hand(m, i, to_t, w[i])
	for i in mini((m.style_state.get("v3_pint", []) as Array).size(), 2):
		_pylon(m, i, to_t, up)


static func _turn(deg: Vector3, k: float, to_t: Basis) -> Basis:
	if deg == Vector3.ZERO:
		return Basis.IDENTITY
	var q := Quaternion.IDENTITY.slerp(Basis.from_euler(deg * (PI / 180.0)).get_rotation_quaternion(), k)
	return to_t * Basis(q) * to_t.inverse()


static func _keep(m: MechModel, n: Node3D) -> void:
	m._poff_undo.append([n, n.transform])


## Arm i's hand (the forearm's `at`) to `to` (torso frame), the elbow staying to the side it's on, moved by `el`.
static func _reach(m: MechModel, i: int, at: Vector3, to: Vector3, el: Vector3) -> void:
	var arm: Node3D = m.arms[i]
	var fore: Node3D = m.forearms[i]
	var f: Transform3D = arm.transform * fore.transform
	var hint: Vector3 = f.origin - (arm.position + f * m._grip) * 0.5 + el
	var aim := to
	for n in (2 if at != m._grip else 1):  # (arm_ik lays the forearm's grip on its target: `at` is a little off it)
		var q: Array = m.arm_ik(i, aim, hint)
		arm.basis = q[0]
		fore.basis = q[1]
		aim = to + (arm.basis * fore.basis) * (m._grip - at)


static func _hand(m: MechModel, i: int, to_t: Basis, k: float) -> void:
	var st: String = m.fp_state[i]
	var sd := "l" if i == 0 else "r"
	var d := to_t * _blend(m, st, sd, "hand") * k
	var el := to_t * _blend(m, st, sd, "elbow") * k
	var r := _turn(_blend(m, st, sd, "rot"), k, to_t)
	if d == Vector3.ZERO and el == Vector3.ZERO and r == Basis.IDENTITY:
		return
	var gun: Node3D = m.rifles[i]
	for n: Node3D in [m.arms[i], m.forearms[i], gun]:
		_keep(m, n)
	var f: Transform3D = m.arms[i].transform * m.forearms[i].transform
	var gb := r * f.basis * gun.basis  # (the gun laid as it was, whatever the arm does: still on the aim)
	var go := r * f.basis * (gun.position - m._grip)
	_reach(m, i, m._grip, f * m._grip + d, el)
	var b := (m.arms[i].basis * m.forearms[i].basis).inverse()
	gun.basis = b * gb
	gun.position = m._grip + b * go


## A gun in both hands: the right's offset takes the gun, the left goes with it (gun_support's own on top).
static func _two_hands(m: MechModel, to_t: Basis, k: float) -> void:
	if k <= 0.0:
		return
	var fr: Transform3D = m.arms[1].transform * m.forearms[1].transform
	var fl: Transform3D = m.arms[0].transform * m.forearms[0].transform
	var h0: Vector3 = fr * m._grip
	var palm: Node3D = m.hands[0] if not m.hands.is_empty() and m.hands[0] != null and m.hands[0].get_parent() == m.forearms[0] else null
	var lat: Vector3 = palm.position if palm != null else m._grip
	var l0 := fl * lat
	_hand(m, 1, to_t, k)
	var r := _turn(_blend(m, "gun_2h", "r", "rot"), k, to_t)
	var h1: Vector3 = (m.arms[1].transform * m.forearms[1].transform) * m._grip
	var to := h1 + r * (l0 - h0) + to_t * _blend(m, "gun_support", "l", "hand") * k
	var el := to_t * _blend(m, "gun_support", "l", "elbow") * k
	if to.is_equal_approx(l0) and el == Vector3.ZERO and r == Basis.IDENTITY:
		return
	_keep(m, m.arms[0])
	_keep(m, m.forearms[0])
	_reach(m, 0, lat, to, el)
	if palm != null:
		_keep(m, palm)
		palm.basis = (m.arms[0].basis * m.forearms[0].basis).inverse() * r * fl.basis * palm.basis


## Pylon i's gun as it comes out: the F-4's gun arm (two links) solved to where the gun goes, the gun laid as it was; the Kagerou's
## folding pylon moved whole.
static func _pylon(m: MechModel, i: int, to_t: Basis, k: float) -> void:
	var guns: Array = m.style_state.get("v3_t87", [])
	if i >= guns.size() or guns[i] == null or m.pintle_deploy.x <= 0.0:
		return
	var pm: Dictionary = (m.style_state["v3_pint"] as Array)[i]
	k *= smoothstep(0.4, 1.0, clampf(MechModel.servo_ease(m.pintle_deploy.x), 0.0, 1.0)) * (1.0 - clampf(m.rack_up(i), 0.0, 1.0))
	var ok := _over_k(m, i)
	var aw := smoothstep(0.0, 1.0, m.pyl_slot_k[i]) * smoothstep(0.0, 0.5, maxf(m.pyl_slot_u[i], 0.0))  # (PINTLE AUTO: round to the side or behind, out of the view)
	k *= 1.0 - aw
	if k <= 0.0:
		return
	var sd := "l" if i == 0 else "r"
	var d := Vector3.ZERO
	var rot := Vector3.ZERO
	if ok < 1.0:
		d += _blend(m, "pylons_fwd", sd, "hand") * (1.0 - ok)
		rot += _blend(m, "pylons_fwd", sd, "rot") * (1.0 - ok)
	if ok > 0.0:
		d += _blend(m, "pylons_over", sd, "hand") * ok
		rot += _blend(m, "pylons_over", sd, "rot") * ok
	if d == Vector3.ZERO and rot == Vector3.ZERO:
		return
	d = to_t * d * k
	var r := _turn(rot, k, to_t)
	var base: Node3D = pm["base"]
	if not pm.has("l1"):
		_keep(m, base)
		base.transform = Transform3D(r * base.basis, base.position + d)
		return
	var l1: Node3D = pm["l1"]
	var l1i: Node3D = pm["l1i"]
	var l2: Node3D = pm["l2"]
	var l2i: Node3D = pm["l2i"]
	var plate: Node3D = pm["slide"]
	var t1 := base.transform * l1.transform
	var t1i := t1 * l1i.transform
	var t2 := t1i * l2.transform
	var tp := t2 * l2i.transform * plate.transform
	var a := t1.origin
	var ab := t2.origin - a
	var bc := tp.origin - t2.origin
	var la := ab.length()
	var lb := bc.length()
	if la < 0.01 or lb < 0.01:
		return
	var to := tp.origin + d - a
	var dist := clampf(to.length(), absf(la - lb) + 0.02, la + lb - 0.02)
	var n := to.normalized()
	var pole := ab - n * ab.dot(n)  # (the elbow bowed the way it is)
	pole = pole.normalized() if pole.length_squared() > 0.0001 else Vector3.UP
	var ca := clampf((la * la + dist * dist - lb * lb) / (2.0 * la * dist), -1.0, 1.0)
	var ab1 := n * (la * ca) + pole * (la * sqrt(1.0 - ca * ca))
	var bc1 := n * dist - ab1
	for nd: Node3D in [l1, l2, plate]:
		_keep(m, nd)
	var r1 := Basis(Quaternion(ab.normalized(), ab1.normalized()))
	var r2 := Basis(Quaternion((r1 * bc).normalized(), bc1.normalized())) * r1
	l1.basis = base.basis.inverse() * r1 * t1.basis
	l2.basis = (r1 * t1i.basis).inverse() * r2 * t2.basis
	plate.basis = (r2 * t2.basis * l2i.basis).inverse() * r * tp.basis


## A part's place in the world for the poser's dots (hand_l, elbow_r, pylon_l ...), INF for none.
static func point(m: MechModel, part: String) -> Vector3:
	var i := 0 if part.ends_with("_l") else 1
	match part.get_slice("_", 0):
		"hand":
			return (m.forearms[i] as Node3D).to_global(m._grip)
		"elbow":
			return (m.forearms[i] as Node3D).global_position
		"pylon":
			var guns: Array = m.style_state.get("v3_t87", [])
			if i < guns.size() and guns[i] != null and m.pintle_deploy.x > 0.5:
				return (guns[i] as Node3D).global_position
	return Vector3.INF
