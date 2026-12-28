extends "res://scripts/mech_model_arms.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 8: knock-down, struggle and get-up keyframes, fall kinds and codes
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## What a knock-down's cause (PilotMech.knock_down's `why`) looks like.
static func fall_kind_for(why: String) -> String:
	match why:
		"SWAMPED":
			return "pounce"
		"LEGS":
			return "legs"
		"CRASH", "COLLISION", "GROUND COLLISION":
			return "crash"
	return "blow"


## A fall for the network (the pilot state's 24th value, NET_PROTOCOL 43): FALL_KINDS index * 32, + 16
## with a direction, + where the hit came from (model frame) in 16ths of a turn.
static func fall_code(kind: String, from: Vector3) -> int:
	var c := maxi(FALL_KINDS.find(kind), 0) * 32
	var f := Vector2(from.x, from.z)
	if f.length() > 0.1:
		c += 16 + posmod(roundi(atan2(f.x, f.y) / TAU * 16.0), 16)
	return c


## The fall a fall_code names: [kind, from].
static func fall_of(code: int) -> Array:
	var k: String = FALL_KINDS[clampi(code / 32, 0, FALL_KINDS.size() - 1)]
	if (code & 16) == 0:
		return [k, Vector3.ZERO]
	var a := float(code & 15) / 16.0 * TAU
	return [k, Vector3(sin(a), 0.0, cos(a))]


## Knock it down: kind (see fall_kind), from (model-frame direction of the hit, or zero), lethal.
func knock_down(kind := "blow", from := Vector3.ZERO, lethal := true) -> void:
	fall_kind = kind
	fall_from = from
	down_lethal = lethal
	fallen = true


## Falling, lying or getting up: whoever drives the model keeps its basis yaw only, tipped
## onto the slope it lies on by lie_weight() (ground_basis).
func down_active() -> bool:
	return _dn_t >= 0.0 or _rs_t >= 0.0


## How far the lying hull follows the ground's slope: 1 down, easing back to 0 over the get-up
## (it stands up plumb, not square to the hillside).
func lie_weight() -> float:
	if _dn_t >= 0.0:
		return 1.0
	if _rs_t >= 0.0:
		return 1.0 - smoothstep(0.0, RISE_TIME, _rs_t)
	return 0.0


## A heading (yaw) tipped by `w` (0..1) onto ground of normal `n`: a machine lying on a hillside
## lies along it, not level with half of it in the dirt and the other half in the air.
static func ground_basis(yaw: float, n: Vector3, w: float) -> Basis:
	var level := Basis(Vector3.UP, yaw)
	if w <= 0.0 or n.y > 0.9999:
		return level
	return Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(n, clampf(w, 0.0, 1.0)).normalized())) * level


## A DOWN_SEQ fall at t s: _kf from the stance through its keys.
func _seq_pose(t: float) -> void:
	var t0 := 0.0
	var prev: Array = []
	for key: Array in _dn_keys:
		var tk := float(key[0])
		if t < tk:
			if prev.is_empty():
				_set_stand(_kf_a)
			else:
				_set_kf(_kf_a, prev)
				_kf_a[1] = _seq_y(float(prev[1]))
			_set_kf(_kf_b, key[2])
			_kf_b[1] = _seq_y(float((key[2] as Array)[1]))
			var u := clampf((t - t0) / maxf(tk - t0, 0.001), 0.0, 1.0)
			match int(key[1]):
				1:
					u = u * u
				2:
					u = 1.0 - (1.0 - u) * (1.0 - u)
				3:
					pass
				_:
					u = smoothstep(0.0, 1.0, u)
			_mix_kf(u)
			return
		t0 = tk
		prev = key[2]
	_set_kf(_kf, prev)
	_kf[1] = _seq_y(float(prev[1]))


func _set_kf(k: PackedFloat32Array, v: Array) -> void:
	for i in KF_N:
		k[i] = v[i]


## _kf = a .. b by u.
func _mix_kf(u: float) -> void:
	for i in KF_N:
		_kf[i] = _kf_a[i] + (_kf_b[i] - _kf_a[i]) * u


## The standing stance as a down keyframe (the get-up ends in it; a fall starts from it).
func _set_stand(k: PackedFloat32Array) -> void:
	for i in 2:
		k[2 + i] = 12.0 + _st_thigh[i]
		k[4 + i] = -20.0 + _st_knee[i]
		k[6 + i] = _st_lat[i]
		k[8 + 2 * i] = 15.0
		k[9 + 2 * i] = 12.0 + _sp_arm[i]
		k[12 + i] = 70.0
	if _dn_side < 0.0:  # (authored side: the legs and arms swap back when mirrored)
		_swap_lr(k)
	k[0] = 0.0
	k[1] = _hip_y
	k[14] = _sp_torso
	k[15] = 0.0
	k[16] = _sp_head - _sp_torso


## A down keyframe's left and right limbs swapped (in place).
static func _swap_lr(k: PackedFloat32Array) -> void:
	var j := 2
	while j <= 12:  # thighs, knees, splays, (arm x and z: below), forearms
		if j != 8 and j != 10:
			var t := k[j]
			k[j] = k[j + 1]
			k[j + 1] = t
		j += 2
	for m in 2:
		var t := k[8 + m]
		k[8 + m] = k[10 + m]
		k[10 + m] = t


## A blend toward a pose that never trips Basis.slerp's "must be normalized" (2026-11-12 BEACHHEAD log: 19 from _down_anim): the
## bone's own basis orthonormalised first (repeated blends drift; the F-4's rig carries scale), its scale kept.
static func _bslerp(from_b: Basis, to: Basis, w: float) -> Basis:
	var sc := from_b.get_scale()
	return from_b.orthonormalized().slerp(to.orthonormalized(), w).scaled_local(sc)


## Unit i's flame out of its nozzle as a custom machine's nozzle adjust has it (nozzle_fx): sc the cone's scale as it would be (its
## length along y), its place and its way the adjust's (TsfNozzle.fx), its size a multiple of both,
## its width (the cone's x) and thickness (its z) each a multiple more.
func flame_put(i: int, sc: Vector3) -> void:
	var e: Array = nozzle_fx[i]
	sc *= Vector3(float(e[5]), 1.0, float(e[6])) * float(e[2])
	flames[i].transform = Transform3D((e[3] as Basis).scaled_local(sc), unit_nozzle + (e[0] as Vector3) + (e[1] as Basis) * Vector3(0, 0, 0.1 + sc.y * 0.5))


func _down_anim(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	var H := _hip_h
	var L := _dn_y
	var w := 1.0
	var tilt := Basis()
	_burst = 0.0
	if _rs_t >= 0.0:
		# Getting up: roll over onto the front with the weight on one arm, push up on it with a
		# knee under, then rise into the stance on a short burst from the jump units.
		_rs_t += dt
		var t := _rs_t
		var roll := deg_to_rad(-18.0 * _dn_side)
		var gather := Basis(Vector3.RIGHT, deg_to_rad(-78.0)) * Basis(Vector3.BACK, roll)
		var push := Basis(Vector3.RIGHT, deg_to_rad(-40.0)) * Basis(Vector3.BACK, roll * 0.45)
		if t < 0.45:
			var u := smoothstep(0.0, 0.45, t)
			tilt = _bslerp(_dn_basis, gather, u)
			for i in KF_N:
				_kf_a[i] = _kf_lie[i]
			_kf_a[1] = _dn_hy
			_set_kf(_kf_b, KF_GATHER)
			_mix_kf(u)
		elif t < 0.9:
			var u := smoothstep(0.45, 0.9, t)
			tilt = _bslerp(gather, push, u)
			_set_kf(_kf_a, KF_GATHER)
			_set_kf(_kf_b, KF_PUSH)
			_mix_kf(u)
		else:
			var u := smoothstep(0.9, 1.5, t)
			tilt = _bslerp(push, Basis(), u)
			_set_kf(_kf_a, KF_PUSH)
			_set_stand(_kf_b)
			_mix_kf(u)
			_burst = sin(PI * clampf((t - 0.88) / 0.5, 0.0, 1.0))
		w = 1.0 - smoothstep(1.3, RISE_TIME, t)
		if t >= RISE_TIME:
			_rs_t = -1.0
			return
	else:
		_dn_t += dt
		var t := _dn_t
		if _dn_auto and t >= 0.08:
			# Which way the hit shoved it (its own motion since, less how it was already moving):
			# a hit from the front puts it on its back, from the side onto that side.
			_dn_auto = false
			var gp := global_position if is_inside_tree() else position
			var b := global_basis if is_inside_tree() else basis
			var fw := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
			var rt := Vector3(-fw.z, 0.0, fw.x)
			var mv := (gp - _dn_p0) / t
			var sh := Vector2(mv.dot(rt) - _dn_v0.x, mv.dot(fw) - _dn_v0.z)
			if sh.length() > 2.0:
				_set_fall_dir(Vector3(sh.x, 0.0, -sh.y))
		w = clampf(t / 0.1, 0.0, 1.0)
		var ti: float = DOWN_IMPACT[_dn_k]
		var v := t - ti
		var bounce := 0.0
		if v > 0.0:
			bounce = 0.8 * sin(PI * clampf(v / 0.3, 0.0, 1.0)) + 0.22 * sin(PI * clampf((v - 0.3) / 0.18, 0.0, 1.0))
		var ks: Array = KF_SIDE if _dn_pose == DN_SIDE else (KF_BACK if _dn_pose == DN_BACK else KF_FRONT)
		var spin := 0.0
		if not _dn_seq.is_empty():
			_seq_pose(t)  # by cause: its keys, the body turning as it goes over
			spin = _dn_spin * smoothstep(0.0, ti, t)
			bounce *= float(_dn_seq["bounce"])
		else:
			_down_classic(t, ti, v, H, L, ks)
			if _dn_k == "legs":
				bounce *= 0.5
		var rolling := false
		var roll_k := 0.0
		if bool(rig.get("roll_to_back", false)) and not _rolled and _dn_pose != DN_BACK and t > ti + ROLL_WAIT:
			roll_k = smoothstep(0.0, ROLL_T, t - ti - ROLL_WAIT)
			rolling = true
			for i in KF_N:
				_kf_a[i] = _kf[i]
			_set_kf(_kf_b, KF_BACK[2])
			_kf_b[1] = L * (3.3 / (4.4 if _dn_pose == DN_SIDE else 2.7))
			_mix_kf(roll_k)
			_tw = -1.0
		elif _rolled:
			_set_kf(_kf, KF_BACK[2])
			_kf[1] = _dn_y
		if t >= ti:
			# Lying there: the head's turn and one knee differ a little fall to fall.
			var lk := smoothstep(0.0, 0.5, v)
			_kf[15] *= lerpf(0.4, 1.2, _dn_var) * (1.0 if _dn_var > 0.25 else -1.0) * lk + (1.0 - lk)
			_kf[2] += (_dn_var - 0.5) * 16.0 * lk
			if not _thumped:
				_thumped = true
				_thump()
		# Lying there: now and then it tries to push itself up (often while pinned, harder with
		# Tank-class latched on; now and then when it's over, the breach coming).
		if t > ti + 0.6 and not rolling:
			_tw_cd -= dt
			if _tw < 0.0 and _tw_cd <= 0.0:
				_tw = 0.0
				var cl := not _clingers.is_empty()
				_tw_cd = (randf_range(1.5, 3.5) if cl else randf_range(3.0, 7.0)) if down_lethal else randf_range(0.9, 2.0)
			if _tw >= 0.0:
				_tw += dt
				var p := sin(PI * clampf(_tw / 0.9, 0.0, 1.0))
				p *= minf(1.0 + 0.12 * _clingers.size(), 1.5)
				_struggle(p)
				if _tw > 0.9:
					_tw = -1.0
		_kf[1] += bounce
		_kf[0] -= 5.0 * bounce
		if _rolled:
			spin = _roll_s
		tilt = Basis(_dn_axis, deg_to_rad(_kf[0])) * Basis(Vector3.UP, spin)
		if rolling:
			# Over about its own length (the body's up, lying along the ground): the chest round to the sky.
			var u := (tilt * Vector3.UP).normalized()
			var c := tilt * Vector3.FORWARD
			var full := PI * 0.5 if _dn_pose == DN_SIDE else PI
			if _roll_dir == 0.0:
				_roll_dir = (1.0 if u.cross(c).y > 0.0 else -1.0) if _dn_pose == DN_SIDE else _dn_side
			tilt = Basis(u, _roll_dir * full * roll_k) * tilt
			if roll_k >= 1.0:
				# Done: lying on its back, the back pose's own tilt (toward where its head now lies) and turn.
				var d := Vector3(u.x, 0.0, u.z).normalized()
				_dn_axis = Vector3.UP.cross(d).normalized()
				_roll_s = atan2(d.x, d.z)
				_dn_y = _kf[1] - bounce
				_dn_pose = DN_BACK
				_rolled = true
				_thump()
	# Draw it: mirrored for a fall to its left.
	var k := _kf_o
	for i in KF_N:
		k[i] = _kf[i]
	if _dn_side < 0.0:
		_swap_lr(k)
		k[15] = -k[15]
	hips.basis = _bslerp(hips.basis, tilt, w) if w < 1.0 else tilt
	hips.position.y = lerpf(hips.position.y, k[1], w)
	hips.position.x = lerpf(hips.position.x, 0.0, w)
	torso.basis = _bslerp(torso.basis, Basis(Vector3.RIGHT, deg_to_rad(k[14])), w)
	head.basis = _bslerp(head.basis, Basis.from_euler(Vector3(deg_to_rad(k[16]), deg_to_rad(k[15]), 0.0)), w)
	var dg: Vector3 = rig.get("down_grip", DOWN_GRIP)  # (a rig's own: its rifles clear of its legs)
	var grip := Basis.from_euler(Vector3(deg_to_rad(dg.x), 0.0, 0.0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		legs[i].basis = _bslerp(legs[i].basis, Basis.from_euler(Vector3(deg_to_rad(k[2 + i]), 0.0, deg_to_rad(side * k[6 + i]))), w)
		shins[i].basis = _bslerp(shins[i].basis, Basis(Vector3.RIGHT, deg_to_rad(k[4 + i])), w)
		feet[i].basis = _bslerp(feet[i].basis, Basis(Vector3.RIGHT, deg_to_rad(10.0)), w)
		arms[i].basis = _bslerp(arms[i].basis, Basis.from_euler(Vector3(deg_to_rad(k[8 + 2 * i]), 0.0, deg_to_rad(side * k[9 + 2 * i]))), w)
		forearms[i].basis = _bslerp(forearms[i].basis, Basis(Vector3.RIGHT, deg_to_rad(k[12 + i])), w)
		rifles[i].basis = _bslerp(rifles[i].basis, Basis(Vector3.UP, deg_to_rad(side * dg.y)) * grip, w)
		if _burst > 0.0 and units[i].visible:  # the get-up's assist from the jump units
			flames[i].visible = true
			var fl := 1.0 + 5.0 * _burst
			if nozzle_fx.is_empty():
				flames[i].scale = Vector3(1.0, fl, 1.0)
				flames[i].position = unit_nozzle + Vector3(0, 0, 0.1 + fl * 0.5)
			else:
				flame_put(i, Vector3(1.0, fl, 1.0))
	if _burst > 0.0:
		flame_mat.set_shader_parameter(FP_ALPHA, 0.9 * _burst)
		flame_mat.set_shader_parameter(FP_POWER, _burst)
		flame_mat.set_shader_parameter(FP_SPUTTER, 0.0)


func _a10_fold_guns(delta: float) -> void:
	var guns: Array = style_state.get("a10_guns", [])
	if guns.is_empty():
		return
	if _dn_t >= 0.0:  # (every fall now: on its side the under gun dug in, on its back they stood up; the Developer 2026-11-07 "finish it all")
		_fold_front = true
	var want := 1.0 if _fold_front and _rs_t < 0.0 else 0.0
	_a10_fold = move_toward(_a10_fold, want, clampf(delta, 0.0, 0.05) * A10_FOLD_RATE)
	var f := smoothstep(0.0, 1.0, _a10_fold)
	for g: Node3D in guns:
		g.rotation = Vector3(deg_to_rad(A10_FOLD_DEG) * f, 0.0, 0.0)


## The first falls (blow, legs, crash) at t s: _kf (ti the impact, v since it, H standing, L lying
## hips heights, ks the blow's keys for how it lands).
func _down_classic(t: float, ti: float, v: float, H: float, L: float, ks: Array) -> void:
	match _dn_k:
		"pin", "legs":
			if t < 0.5:
				_set_stand(_kf_a)
				_set_kf(_kf_b, KF_KNEEL)
				_mix_kf(smoothstep(0.0, 0.5, t))
			elif t < ti:
				_set_kf(_kf_a, KF_KNEEL)
				_set_kf(_kf_b, KF_SIDE[1])
				_kf_b[1] = L
				var u := (t - 0.5) / (ti - 0.5)
				_mix_kf(u * u)
			else:
				_set_kf(_kf_a, KF_SIDE[1])
				_set_kf(_kf_b, KF_SIDE[2])
				_mix_kf(smoothstep(0.0, 0.4, v))
				_kf[1] = L
		"crash":  # a tumble over the shoulder, then the skid on its side
			if t < ti:
				var u := t / ti
				_set_stand(_kf_a)
				_set_kf(_kf_b, KF_FLAIL)
				_mix_kf(smoothstep(0.0, 0.25, t))
				_kf[0] = (360.0 + 86.0) * (1.0 - (1.0 - u) * (1.0 - u))
				_kf[1] = lerpf(H, L, u) + 2.2 * sin(PI * u)
				_kf[8] += 25.0 * sin(t * 11.0)
				_kf[10] -= 25.0 * sin(t * 11.0 + 1.3)
			else:
				_set_kf(_kf_a, KF_FLAIL)
				_set_kf(_kf_b, KF_SIDE[2])
				_kf_a[0] = 86.0
				_mix_kf(smoothstep(0.0, 0.3, v))
				_kf[1] = L
		_:  # a blow: staggers, buckles, slams down on its back, side or front
			var y1 := H - 0.9
			if t < 0.3:
				_set_stand(_kf_a)
				_set_kf(_kf_b, ks[0])
				_kf_b[1] = y1
				_mix_kf(smoothstep(0.0, 0.3, t))
			elif t < ti:
				_set_kf(_kf_a, ks[0])
				_set_kf(_kf_b, ks[1])
				_kf_a[1] = y1
				_kf_b[1] = L
				var u := (t - 0.3) / (ti - 0.3)
				_mix_kf(u * u)  # falling: gathering speed
			else:
				_set_kf(_kf_a, ks[1])
				_set_kf(_kf_b, ks[2])
				_mix_kf(smoothstep(0.0, 0.45, v))
				_kf[1] = L


## A struggle on the ground, p 0..1 (and back): pushing against the dirt to get up (authored side).
func _struggle(p: float) -> void:
	match _dn_pose:
		DN_BACK:  # up on the elbows, one leg kicking
			_kf[0] -= 14.0 * p
			_kf[8] = lerpf(_kf[8], -35.0, p)
			_kf[10] = lerpf(_kf[10], -35.0, p)
			_kf[12] = lerpf(_kf[12], 95.0, p)
			_kf[13] = lerpf(_kf[13], 95.0, p)
			_kf[16] = lerpf(_kf[16], -25.0, p)
			_kf[5] -= 30.0 * p
		DN_SIDE:  # rolling up off the under arm, the top hand on the ground, the top leg pushing
			_kf[0] -= 16.0 * p
			_kf[10] = lerpf(_kf[10], 55.0, p)
			_kf[11] = lerpf(_kf[11], 30.0, p)
			_kf[13] = lerpf(_kf[13], 15.0, p)
			_kf[8] = lerpf(_kf[8], 40.0, p)
			_kf[9] = lerpf(_kf[9], -40.0, p)
			_kf[12] = lerpf(_kf[12], 20.0, p)
			_kf[4] -= 25.0 * p
			_kf[16] = lerpf(_kf[16], 10.0, p)
		_:  # face down: a push-up
			_kf[0] -= 14.0 * p
			_kf[8] = lerpf(_kf[8], 85.0, p)
			_kf[9] = lerpf(_kf[9], 25.0, p)
			_kf[10] = lerpf(_kf[10], 85.0, p)
			_kf[11] = lerpf(_kf[11], 25.0, p)
			_kf[12] = lerpf(_kf[12], 15.0, p)
			_kf[13] = lerpf(_kf[13], 15.0, p)
			_kf[16] = lerpf(_kf[16], 30.0, p)


## The hull hits the dirt: a dust thump (the cockpit's jolt is the pilot's own).
func _thump() -> void:
	if not is_inside_tree() or not has_node(^"/root/Game"):
		return
	var g := get_node(^"/root/Game")
	if g.get("gore") == null:
		return
	var o: Vector3 = g.origin
	var at := hips.global_position
	for k in 3:
		g.gore.dust(Vector3(at.x, global_position.y + 0.5, at.z) + o + global_basis * Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), 6.0)


## A livery decal on a part's face: a unit quad (shared mesh, cached alpha-scissor material),
## facing local +Z turned by `yaw`. Nothing is added for an empty slot.
func _decal(parent: Node3D, slot: String, pos: Vector3, yaw: float, size: float) -> void:
	var m := Livery.decal_material(String(livery["decals"].get(slot, "none")), Livery.col(livery, "accent"), number)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = Livery.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3(size, size, 1.0)
	parent.add_child(mi)


func _mat(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.roughness = 0.8
	return PropDetail.std(mat, "metal", 1.0)  # (the stub, the bay: painted steel, scripts/prop_detail.gd)


func _unshaded(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat
