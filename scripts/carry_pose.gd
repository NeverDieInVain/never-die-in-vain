class_name CarryPose
extends RefCounted
## THE SUPPORT CARRY's poses (the Developer 2026-12-22: "can you pose the support carry a bit better"): two soldiers running a
## wounded comrade out between them. The clips are Blender's (tools/blender/carry_poses.py -> assets/anim/carry/carry.json: turns of
## the shared skeleton's joints over a slow loop, and where the hands hold); this lays them on MechModel's own pose, eased in and out.
## Only the hands are solved here, onto the other machine's chest as it's posed now (MechModel.arm_ovr). Drawn only.
## One per machine in a carry (MechModel.carry_pose, SupportCarry sets it); nobody else pays more than a null check.
## --carry-pose=old: the poses before this.

const PATH := "res://assets/anim/carry/carry.json"
const IN_S := 1.1
const OUT_S := 0.8
const FULL_V := 55.0  # m/s: leant all the way over from here
const LAG := Vector3(0.45, 0.07, 0.4)  # what a change of speed does to the carried machine: degrees (or m, up) per m/s^2
const GUN_UP_S := 2.5  # s after a shot the carried pilot's free gun stays up on the aim

static var old := "--carry-pose=old" in OS.get_cmdline_user_args()
static var _clips := {}  # name -> part -> PackedVector3Array (radians, closed: the last row is the first)
static var _loop := 4.0
static var hands := {}
static var place := {}

var carrier := false
var side := 1  # the carrier's side of the carried machine: 1 right, -1 left (carried by one: that one's)
var one := false
var on := true
var w := 0.0
var fast := 0.0  # 0 hovering .. 1 at speed
var down := 0.0  # 1: near the ground, the feet under it
var acc := Vector3.ZERO  # the group's smoothed acceleration in its own frame
var links := {}  # arm -> [the other machine's model, its place from this one (Transform3D)]
var arm_w := [0.0, 0.0]
var _dip := 0.0
var _hot := 0.0


static func ready() -> bool:
	if _clips.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if not d is Dictionary:
			old = true
			return false
		_loop = float(d["loop"])
		for h in d["hands"]:
			var e: Dictionary = d["hands"][h]
			hands[h] = [_v3(e["at"]), _v3(e["hint"]), e.get("styles", {})]
		for p in d["place"]:
			place[p] = _v3(d["place"][p])
		for c in d["clips"]:
			var parts := {}
			for part in d["clips"][c]:
				var rows := PackedVector3Array()
				for r in d["clips"][c][part]:
					rows.append(_v3(r) * (PI / 180.0))
				rows.append(rows[0])
				parts[part] = rows
			_clips[c] = parts
	return true


static func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## The clip's turns of `part` at u (0..1 round the loop); INF: it has none.
static func _at(clip: Dictionary, part: String, u: float) -> Vector3:
	var rows: PackedVector3Array = clip.get(part, PackedVector3Array())
	if rows.is_empty():
		return Vector3.INF
	var f := u * (rows.size() - 1)
	var i := mini(int(f), rows.size() - 2)
	return rows[i].lerp(rows[i + 1], f - i)


var _a: Dictionary
var _b: Dictionary
var _k := 0.0
var _u := 0.0


func _turn(part: String) -> Vector3:
	var v := _at(_a, part, _u)
	if _k <= 0.001:
		return v
	var v2 := _at(_b, part, _u)
	return v if v2 == Vector3.INF else (v2 if v == Vector3.INF else v.lerp(v2, _k))


static func _lay(n: Node3D, turn: Vector3, k: float) -> void:
	if turn != Vector3.INF:
		var b := Basis.from_euler(turn)
		n.basis = b if k >= 0.999 else n.basis.orthonormalized().slerp(b, k)


## Hands' place `which` for a carrier on `s`, on a machine of `style`.
static func hand_at(which: String, style: String, s: int) -> Vector3:
	var e: Array = hands[which]
	var at: Vector3 = _v3(e[2][style]) if (e[2] as Dictionary).has(style) else e[0]
	return Vector3(at.x * s, at.y, at.z)


## MechModel._pose_tail, before the arms: the body, the legs and where the holding hands go.
func body(m: MechModel, dt: float) -> void:
	w = move_toward(w, 1.0 if on else 0.0, dt / (IN_S if on else OUT_S))
	if w <= 0.0 and not on:
		for i in 2:
			if arm_w[i] > 0.0:
				m.arm_ovr_w[i] = 0.0
		m.carry_pose = null
		return
	_u = fposmod(Time.get_ticks_msec() * 0.001 / _loop, 1.0)
	if carrier:
		var s := "r" if side > 0 else "l"
		_a = _clips["carrier_slow_" + s]
		_b = _clips["carrier_" + s]
		_k = smoothstep(0.0, 1.0, fast)
	else:
		_a = _clips["carried_one" if one else "carried_two"]
		_b = _clips["carried_down"]
		_k = smoothstep(0.0, 1.0, down)
	var k := smoothstep(0.0, 1.0, w)
	var mir := 1.0
	if not carrier and one and side < 0:
		mir = -1.0  # (carried on its left: the clip's mirror)
	if not m.fp_body:  # (THE TSF BODY view looks out of its own head: only the arms there)
		var lag := 1.0 if not carrier else 0.25
		var add := Vector3(-clampf(-acc.z * LAG.x, -9.0, 9.0), 0.0, -clampf(acc.x * LAG.z, -7.0, 7.0)) * (lag * (1.0 - 0.7 * down) * PI / 180.0)
		_lay(m.hips, _mir(_turn("hips"), mir) + add, k)
		_lay(m.torso, _mir(_turn("torso"), mir), k)
		var hd := _mir(_turn("head"), mir)
		if not carrier:  # (its pilot looking about: the head goes with them)
			var look: float = smoothstep(0.1, 0.35, Vector2(m._aim_y.x, m._aim_p.x).length())
			_lay(m.head, hd, k * (1.0 - look))
		else:
			_lay(m.head, hd, k)
		for i in 2:
			var j := i if mir > 0.0 else 1 - i
			var e := "l" if j == 0 else "r"
			_lay(m.legs[i], _mir(_turn("thigh" + e), mir), k)
			_lay(m.shins[i], _mir(_turn("shin" + e), mir), k)
			_lay(m.feet[i], _mir(_turn("foot" + e), mir), k)
		_dip = clampf(-acc.y * LAG.y, -0.35, 0.35) * lag * k
	else:
		_dip = 0.0
	var tb := m.hips.transform * m.torso.transform
	for i in 2:
		var l: Array = links.get(i, [])
		arm_w[i] = move_toward(float(arm_w[i]), 1.0 if on and not l.is_empty() else 0.0, dt / IN_S)
		if m._carry[i]:
			continue
		if not l.is_empty() and is_instance_valid(l[0]):
			var o: MechModel = l[0]
			var which := "back" if carrier else "neck"
			var s := side if carrier else (1 if i == 1 else -1)
			var at := (l[1] as Transform3D) * (o.hips.transform * o.torso.transform * hand_at(which, o.style, s))
			m.arm_ovr[i] = tb.affine_inverse() * at
			var hint: Vector3 = hands[which][1]
			m.arm_ovr_hint[i] = Vector3(hint.x * s, hint.y, hint.z)
		m.arm_ovr_w[i] = smoothstep(0.0, 1.0, float(arm_w[i]))


static func _mir(v: Vector3, s: float) -> Vector3:
	return v if s > 0.0 or v == Vector3.INF else Vector3(v.x, -v.y, -v.z)


## After the arms: the free arm (a carrier's rifle held in low; the carried machine's hanging, unless its pilot's shooting).
func arms(m: MechModel, dt: float) -> void:
	for i in 2:
		if links.has(i) or arm_w[i] > 0.0 or m._carry[i]:
			continue
		var e := "l" if i == 0 else "r"
		var mir := 1.0
		if not carrier and one and side < 0:
			mir = -1.0
			e = "r" if i == 0 else "l"
		var a := _mir(_turn("arm" + e), mir)
		if a == Vector3.INF:
			continue
		var k := smoothstep(0.0, 1.0, w)
		if not carrier:
			_hot = GUN_UP_S if m._rkick[i] > 0.02 else maxf(_hot - dt, 0.0)
			_up = move_toward(_up, 1.0 if _hot > 0.0 or m.fp_body else 0.0, dt / 0.25)
			k *= 1.0 - smoothstep(0.0, 1.0, _up)
		if k <= 0.001:
			continue
		_lay(m.arms[i], a, k)
		_lay(m.forearms[i], _mir(_turn("fore" + e), mir), k)
		var gun := _mir(_turn("gun" if carrier else "gun" + e), mir)
		if gun != Vector3.INF and i < m.rifles.size():
			var chain := m.hips.basis * m.torso.basis * m.arms[i].basis * m.forearms[i].basis
			var r: Node3D = m.rifles[i]
			_lay(r, (chain.inverse() * Basis.from_euler(gun)).get_euler(), k)
			r.position = m._grip - r.basis * TsfHands.gun_wrist(m, i).origin


var _up := 0.0


## The pose's very end: the shoulder blocks, the jump units, the dip.
func last(m: MechModel) -> void:
	var k := smoothstep(0.0, 1.0, w)
	var mir := -1.0 if not carrier and one and side < 0 else 1.0
	var pads: Array = m.style_state.get("v3_pads", [])
	for i in 2:
		var e := "l" if (i == 0) == (mir > 0.0) else "r"
		if i < pads.size():
			_lay(pads[i], _mir(_turn("pad" + e), mir), k)
		var ut := _mir(_turn("unit" + e), mir)
		if ut != Vector3.INF and i < m.units.size():  # (laid over where the thrust has it)
			m.units[i].basis = Basis.from_euler(ut * k) * m.units[i].basis
	if _dip != 0.0:
		m.hips.position.y += _dip
