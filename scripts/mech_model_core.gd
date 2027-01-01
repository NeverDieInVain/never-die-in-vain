extends "res://scripts/mech_model_boarding.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 8 of 8: building the TSF (_init and the builders it calls), gait helpers, ground IK, plumes, animation LOD and the rest
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## Tests: --upperarm=<k> (the Developer 2026-11-13: the arms "cannot cross the centre line of the mech due to being too short, meaning
## 2h sword poses are not really doable"; "I meant upperarm"): the F-4's upper arms k times as long, the elbow (the forearm node) out
## along it and the upper arm's own parts stretched to meet it (scaled along the arm about the shoulder; the shoulder blocks are on
## the torso, untouched). 1 off.
static func upper_scale() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--upperarm="):
			return clampf(float(a.substr(11)), 0.5, 2.0)
	return 1.0


func _upper_stretch() -> void:
	var k := upper_scale()
	if k == 1.0 or style != "f4":
		return
	var sc := Transform3D(Basis.from_scale(Vector3(1.0, k, 1.0)), Vector3.ZERO)
	for i in arms.size():
		for c in arms[i].get_children():
			if c is Node3D and not (i < forearms.size() and c == forearms[i]):
				(c as Node3D).transform = sc * (c as Node3D).transform


## How often to pose now: 1 every frame, 2 / 4 / 8 every so many, 0 not at all (off screen).
func _anim_period() -> int:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 1
	var fr := Engine.get_process_frames()
	if fr != _anim_frame or cam != _anim_cam:
		_anim_frame = fr
		_anim_cam = cam
		_anim_cam_inv = cam.global_transform.affine_inverse()
		var vs := get_viewport().get_visible_rect().size if _anim_view == Vector2.ZERO else _anim_view
		var tv := tan(deg_to_rad(cam.fov) * 0.5)
		_anim_tan = Vector2(tv * vs.x / maxf(vs.y, 1.0), tv)
		_anim_focal = vs.y * UiScale.k * 0.5 / maxf(tv, 0.01)
	var c := _anim_cam_inv * (global_position + global_basis.y * 9.0)
	var depth := -c.z
	_anim_depth = c.length()
	if depth < -ANIM_R or absf(c.x) - ANIM_R * 1.2 > depth * _anim_tan.x or absf(c.y) - ANIM_R * 1.2 > depth * _anim_tan.y:
		return 0  # behind the camera or off the sides
	var px := 18.0 * _anim_focal / maxf(depth, 1.0) * ZoomView.mag_at(global_position)  # (seen through the zoom: posed as near; the Developer 2026-11-15 "TSFS in distance havent fully loaded in here when im zooming")
	_anim_px = px
	if anim_tiers_old:
		if px >= ANIM_PX.x * anim_px_k:
			return 1
		if px >= ANIM_PX.y * anim_px_k:
			return 2
		if px >= ANIM_PX.z * anim_px_k:
			return 4
		return 8
	# (THE NEARER TIERS, 2026-12-14: ANIM_TIERS)
	if px >= ANIM_TIERS[0] * anim_px_k:
		return 1
	if px >= ANIM_TIERS[1] * anim_px_k:
		return 2
	if px >= ANIM_TIERS[2] * anim_px_k:
		return 3
	if px >= ANIM_TIERS[3] * anim_px_k:
		return 4
	return 8


func _flavour(delta: float, s: float) -> void:
	var dt := clampf(delta, 0.0005, 0.05)
	var gp := global_position if is_inside_tree() else position
	var b := global_basis if is_inside_tree() else basis
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var yaw := atan2(-fwd.x, -fwd.z)
	# Velocity over a short window of samples: whoever moves us may do it before or after this
	# runs in a frame, and a window keeps that (and frame-time hitches) from reading as jolts.
	var step := gp - _prev_pos
	if not _have_prev or step.length() > 450.0 * dt + 5.0:
		_hist.clear()  # first frame, a floating-origin shift or a teleport: start over
		_clock = 0.0
		_vel_fresh = true
	else:
		_yaw_rate = lerpf(_yaw_rate, wrapf(yaw - _prev_yaw, -PI, PI) / dt, 1.0 - exp(-6.0 * dt))
		_roll_rate = lerpf(_roll_rate, wrapf(asin(clampf(b.x.normalized().y, -1.0, 1.0)) - _prev_roll, -PI, PI) / dt, 1.0 - exp(-8.0 * dt))
	_prev_roll = asin(clampf(b.x.normalized().y, -1.0, 1.0))
	_have_prev = true
	_prev_pos = gp
	_prev_yaw = yaw
	_clock += dt
	_hist.append(Vector4(gp.x, gp.y, gp.z, _clock))
	while _hist.size() > 2 and _clock - (_hist[1] as Vector4).w >= 0.15:
		_hist.pop_front()
	var h0: Vector4 = _hist[0]
	var span := _clock - h0.w
	if span < 0.05:
		return  # not enough history yet: hold the pose springs as they are
	var nv := (gp - Vector3(h0.x, h0.y, h0.z)) / span
	if _vel_fresh:
		_vel = nv
		_vel_fresh = false
	var a := (nv - _vel) / dt
	_vel = nv
	_vloc = Vector3(_vel.dot(right), _vel.y, _vel.dot(fwd))
	_lacc = _lacc.lerp((_vloc - _prev_vloc) / dt, 1.0 - exp(-10.0 * dt))
	_prev_vloc = _vloc
	_acc = _acc.lerp(Vector3(a.dot(right), a.y, a.dot(fwd)), 1.0 - exp(-4.0 * dt))
	if not auto_pose:
		return
	var f := _vel.dot(fwd)
	var flying := throttle > 0.2 and not fallen
	var d_t := 0.0
	var f_t := 0.0
	var bank_t := 0.0
	if flying:
		if s > 0.5:
			d_t = clampf((f - 150.0) / 60.0, 0.0, 1.0) * 0.6 + clampf((_acc.z - 5.0) / 25.0, 0.0, 1.0) * 0.6
			f_t = clampf((-_acc.z - 18.0) / 35.0, 0.0, 1.0)
		else:
			d_t = clampf(_acc.z / 30.0, 0.0, 1.0)
			f_t = clampf((-_acc.z - 8.0) / 30.0, 0.0, 1.0)
		bank_t = clampf(_yaw_rate * clampf(f / 100.0, 0.0, 1.6) * 0.32, -0.42, 0.42) * lerpf(0.45, 1.0, s)
	dive = _spring(dive, clampf(d_t * (1.0 - f_t), 0.0, 1.0), 5.0, 0.7, dt)
	flare = _spring(flare, f_t, 5.5, 0.6, dt)
	bank = _spring(bank, bank_t, 4.0, 0.6, dt)
	swing = _spring(swing, rad_to_deg(bank.x) * 0.5, 3.5, 0.4, dt)  # legs lag the bank and overshoot
	sway = _spring(sway, clampf(-_acc.z / 35.0, -1.0, 1.0) if flying else 0.0, 4.5, 0.35, dt)
	var ay := signf(_acc.y) * maxf(absf(_acc.y) - 10.0, 0.0)  # terrain following's small bumps don't count
	bob = _spring(bob, 0.0 if fallen else clampf(ay / 40.0, -0.3, 1.0), 7.0, 0.4, dt)
	# Hard vertical thrust (jump mode only) flares the flames too.
	var vert := maxf(absf(_acc.y) - 12.0, 0.0) / 30.0 * (1.0 - s)
	surge = _spring(surge, clampf(absf(_acc.z) / 40.0 + dive.x * 0.3 + vert, 0.0, 1.0) if flying else 0.0, 10.0, 0.5, dt)
	dive.x = clampf(dive.x, -0.15, 1.1)
	flare.x = clampf(flare.x, -0.1, 1.1)
	bob.x = clampf(bob.x, -0.5, 1.2)


## A blow landing on the machine (a Tank-class's pounce: Swarm._pounce): the pose springs kicked,
## so it dips at the knees, rocks away from the side it was hit on and leans with it.
## k 0..1+ how hard; from: where it struck, in the model's frame (x right, z back), any length.
func impact(k: float, from: Vector3) -> void:
	if not auto_pose:
		return
	var f := from.normalized() if from.length() > 0.01 else Vector3.ZERO
	bob.y -= 4.5 * k  # (bob's rate: a dip, then it springs back)
	sway.y += f.z * 5.0 * k  # hit from behind: thrown forward
	bank.y += -f.x * 1.6 * k  # hit on the right: rolled to the left


static func _with(d: Dictionary, over: Dictionary) -> Dictionary:
	var o := d.duplicate()
	o.merge(over, true)
	return o


## The NOE pose in use: --noepose= if given, else noe_pose.
static func noe_pose_now() -> String:
	if _noe_arg == "":
		_noe_arg = "-"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--noepose="):
				_noe_arg = a.substr(10)
	return _noe_arg if _noe_arg in NOE_POSES else noe_pose


static func _pack(d: Dictionary) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(K_SIZE)
	a[K_HIP] = d["hip"]
	a[K_TORSO] = d["torso"]
	for i in 2:
		var sfx := "_l" if i == 0 else "_r"
		var av: Vector3 = d["arm" + sfx]
		a[K_ARM[i]] = av.x
		a[K_ARM[i] + 1] = av.y
		a[K_ARM[i] + 2] = av.z
		a[K_FORE[i]] = d["fore" + sfx]
		var lv: Vector2 = d["leg" + sfx]
		a[K_LEG[i]] = lv.x
		a[K_LEG[i] + 1] = lv.y
		a[K_SHIN[i]] = d["shin" + sfx]
		a[K_FOOT[i]] = d["foot" + sfx]
	a[K_UNIT] = d["unit"]
	var rv: Vector2 = d["rifle"]
	a[K_RIFLE] = rv.x
	a[K_RIFLE + 1] = rv.y
	return a


## Blend keyframe b into the working pose by t (in place).
func _mix_in(b: PackedFloat32Array, t: float) -> void:
	if t <= 0.0:
		return
	for k in K_SIZE:
		_pb[k] += (b[k] - _pb[k]) * t


## A unit direction eased toward another by its angle (2026-10-17: a lerp of the vectors, renormalised, never
## got past straight back: (0, 1) toward (0, -1) shrank but kept its sign, so the legs walked forward going
## backwards).
static func _turn_dir(from: Vector2, to: Vector2, k: float) -> Vector2:
	var a := lerp_angle(atan2(from.x, from.y), atan2(to.x, to.y), k)
	return Vector2(sin(a), cos(a))


static func _run_anim_load(path: String) -> Dictionary:
	if _ra_cache.has(path):
		return _ra_cache[path]
	var out := {}
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary and (d as Dictionary).has("rows"):
			var rows := []
			for r in d["rows"]:
				var a := PackedFloat32Array()
				for leg in r["legs"]:
					for v in leg:
						a.append(float(v))
				a.append(float(r["lean"]))
				rows.append(a)
			out = {"cycle_m": float(d["cycle_m"]), "rows": rows}
			if (d as Dictionary).has("cycle_deg"):
				out["cycle_deg"] = float(d["cycle_deg"])  # (a turn table: played by the degrees turned)
	_ra_cache[path] = out
	return out

## Travel in metres, or degrees for a turn. Use the same weights for phase and pose.
static func _cycle_rate(tab: Dictionary, speed: float, yaw_rate: float) -> float:
	return rad_to_deg(absf(yaw_rate)) / float(tab["cycle_deg"]) if tab.has("cycle_deg") else speed / float(tab["cycle_m"])


## Accumulate in the same order and precision as the authored samples.
func _blend_gait_row(tab: Dictionary, mirror: bool, weight: float, total: float) -> void:
	var sample := _run_anim_sample(_ra_ph, tab, mirror)
	if _ra_row.size() != sample.size():
		_ra_row.resize(sample.size())
	for k: int in sample.size():
		_ra_row[k] += sample[k] * weight / total


func _run_anim_sample(ph: float, tab: Dictionary = {}, mirror := false) -> PackedFloat32Array:
	var rows: Array = (_ra if tab.is_empty() else tab)["rows"]
	var n := rows.size()
	var x := ph * n
	var fi := floori(x)
	var a: PackedFloat32Array = rows[fi % n]
	var b: PackedFloat32Array = rows[(fi + 1) % n]
	var t := x - float(fi)
	var out := PackedFloat32Array()
	out.resize(a.size())
	for k: int in a.size():
		out[k] = lerpf(a[k], b[k], t)
	if mirror:
		for k in RA_LEG:
			var v := out[k]
			out[k] = out[RA_LEG + k]
			out[RA_LEG + k] = v
		out[5] = -out[5]
		out[RA_LEG + 5] = -out[RA_LEG + 5]
	return out


## The ground under each foot (one height sample per foot a frame) and its slope (four more, only
## when the model has moved 2 m since the last time). Fills _gc and _gnorm; false when the model
## isn't standing on ground_fn's ground.
func _ground_feet() -> bool:
	var gp := global_position
	if _gn_at.distance_squared_to(gp) > 4.0:
		_gn_at = gp
		var e := 2.0
		var hx: float = float(ground_fn.call(gp.x + e, gp.z)) - float(ground_fn.call(gp.x - e, gp.z))
		var hz: float = float(ground_fn.call(gp.x, gp.z + e)) - float(ground_fn.call(gp.x, gp.z - e))
		_gnorm = Vector3(-hx, 2.0 * e, -hz).normalized()
		if _gnorm.y < cos(deg_to_rad(FOOT_SLOPE_MAX)):
			_gnorm = Vector3.UP.slerp(_gnorm, deg_to_rad(FOOT_SLOPE_MAX) / acos(_gnorm.y))
		_gn_on = absf(float(ground_fn.call(gp.x, gp.z)) - gp.y) < 2.5
	if not _gn_on:
		return false
	for i in 2:
		var f := feet[i].global_position  # (last frame's: near enough)
		var g := float(ground_fn.call(f.x, f.z)) - gp.y
		# (a foot over ground that isn't the body's own level, over 6 m off, never a step: stood level instead. Off the
		# carrier's hangar floor onto a lift, the trailing foot still under the flight deck read the deck 26 m up and was
		# hoisted to it, the hips with it; the Developer 2026-11-15: "TSF in front of me steps over something and goes a
		# bit high for a moment")
		_gc[i] = clampf(g, -FOOT_SHORTEN_MAX, FOOT_SHORTEN_MAX) if absf(g) < 6.0 else 0.0
	return true


## The stance in use, worked out once: two-bone IK in each leg's plane puts the ankle the
## POSE_UP way (foot flat) but lower by the drop and, for the right leg, set back by the stagger;
## the splay keeps both feet where they'd be with the pelvis centred.
static func _stance_ik() -> void:
	stance_preset = STANCE_ACTIVE
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stance=") and STANCE_PRESETS.has(arg.substr(9)):
			stance_preset = arg.substr(9)


func stance_xf() -> void:
	_stc_old = {"toe": _sp_toe.duplicate(), "arm": _sp_arm.duplicate(), "thigh": _st_thigh.duplicate(), "knee": _st_knee.duplicate(),
		"lat": _st_lat.duplicate(), "weight": _sp_weight, "torso": _sp_torso, "head": _sp_head}
	_stc_xf = 0.0


func _blend_stance(b: float) -> void:
	_brace_set = b
	var a: Dictionary = _stc_idle
	var z: Dictionary = _stc_brace
	for i in 2:
		_sp_toe[i] = lerpf(a["toe"][i], z["toe"][i], b)
		_sp_arm[i] = lerpf(a["arm"][i], z["arm"][i], b)
		_st_thigh[i] = lerpf(a["thigh"][i], z["thigh"][i], b)
		_st_knee[i] = lerpf(a["knee"][i], z["knee"][i], b)
		_st_lat[i] = lerpf(a["lat"][i], z["lat"][i], b)
	_sp_weight = lerpf(a["weight"], z["weight"], b)
	_sp_torso = lerpf(a["torso"], z["torso"], b)
	_sp_head = lerpf(a["head"], z["head"], b)
	if _stc_xf < 1.0 and not _stc_old.is_empty():  # (a stance change easing in: stance_xf)
		var k := smoothstep(0.0, 1.0, _stc_xf)
		var o: Dictionary = _stc_old
		for i in 2:
			_sp_toe[i] = lerpf(o["toe"][i], _sp_toe[i], k)
			_sp_arm[i] = lerpf(o["arm"][i], _sp_arm[i], k)
			_st_thigh[i] = lerpf(o["thigh"][i], _st_thigh[i], k)
			_st_knee[i] = lerpf(o["knee"][i], _st_knee[i], k)
			_st_lat[i] = lerpf(o["lat"][i], _st_lat[i], k)
		_sp_weight = lerpf(o["weight"], _sp_weight, k)
		_sp_torso = lerpf(o["torso"], _sp_torso, k)
		_sp_head = lerpf(o["head"], _sp_head, k)


func _pendulums(delta: float, vf: float, vr: float, vv: float) -> void:
	var dt := clampf(delta, 0.0005, 0.05)
	var af := clampf(_acc.z / 25.0, -1.0, 1.0)  # + speeding up forward, - braking
	var ar := clampf(_acc.x / 25.0, -1.0, 1.0)
	# (terrain following's up-and-down at speed doesn't swing them: past PEND_AY_DEAD only, as bob's; the Developer
	# 2026-10-27, a wingmate in formation "kicking their legs rhythmically": ±30 m/s2 a second over the folds)
	var au := clampf(signf(_acc.y) * maxf(absf(_acc.y) - PEND_AY_DEAD, 0.0) / 25.0, -1.0, 1.0)
	var wp := (global_position if is_inside_tree() else Vector3.ZERO) + Game.origin
	var agl := wp.y - Terrain.height(wp.x, wp.z)
	_jump_low = move_toward(_jump_low, 1.0 - smoothstep(JUMP_LOW.x, JUMP_LOW.y, agl), delta * 1.2)
	_jump_ground = move_toward(_jump_ground, 1.0 - smoothstep(JUMP_GROUND.x, JUMP_GROUND.y, agl), delta * 3.0)
	var lk := smoothstep(0.0, 1.0, _jump_low)
	var gk := smoothstep(0.0, 1.0, _jump_ground)
	var trail := lerpf(1.0, JUMP_LOW_TRAIL, lk) * (1.0 - gk)  # (low: the push's and the speed's swing back cut; at the deck, none)
	for i: int in 2:
		var lead := 4.0 if i == 0 else -2.0  # the legs never hang quite alike
		var bobp := sin(_hover_t * 1.7 + i * 1.1) * (1.0 - 0.7 * lk)  # (braced low down: the bob mostly stilled)
		var stg := Vector2(BRACE_STAGGER.x, BRACE_STAGGER.y) if i == 0 else Vector2(BRACE_STAGGER.z, BRACE_STAGGER.w)  # (low: the left leg forward, the right back)
		var t_thigh := 6.0 + lead - maxf(af, 0.0) * 22.0 * trail + maxf(-af, 0.0) * 22.0 - maxf(vf, 0.0) * 10.0 * trail - minf(vf, 0.0) * 10.0 + (JUMP_BRACE.x + stg.x) * lk + GROUND_BRACE.x * gk + 2.5 * bobp
		var t_knee := -24.0 - (8.0 if i == 0 else 0.0) - maxf(af, 0.0) * 14.0 * trail + maxf(-af, 0.0) * 10.0 + (JUMP_BRACE.y + stg.y) * lk + GROUND_BRACE.y * gk + vv * 6.0 - au * 8.0 + 4.0 * bobp
		var t_lat := -ar * 4.0 - vr * 2.0  # (half the old sideways swing: a strafing hop hangs upright)
		if _climb_k > 0.0:  # (straight up: near straight under the hips, out of the plumes; a slight sway still)
			var ck := smoothstep(0.0, 1.0, _climb_k)
			t_thigh = lerpf(t_thigh, CLIMB_THIGH + 0.5 * lead + 1.5 * bobp, ck)
			t_knee = lerpf(t_knee, CLIMB_KNEE - (3.0 if i == 0 else 0.0) + 2.0 * bobp, ck)
			t_lat = lerpf(t_lat, 0.0, ck * 0.5)
		var pend_thigh := _spring(_pend_thigh[i], t_thigh, 3.6 + 0.4 * i, 0.35, dt)
		pend_thigh.x = clampf(pend_thigh.x, -40.0, 45.0)
		_pend_thigh[i] = pend_thigh
		var pend_knee := _spring(_pend_knee[i], t_knee, 5.5, 0.45, dt)
		pend_knee.x = clampf(pend_knee.x, -75.0, -4.0)
		_pend_knee[i] = pend_knee
		var pend_lat := _spring(_pend_lat[i], t_lat, 4.2, 0.3, dt)
		pend_lat.x = clampf(pend_lat.x, -6.0, 6.0)
		_pend_lat[i] = pend_lat
		if _skim > 0.0:  # (the boost sprint's braced legs, alive: SKIM_JIG)
			var drift := 1.6 * sin(_hover_t * (1.3 + 0.4 * i) + i * 2.1)
			var s_th := -maxf(af, 0.0) * 7.0 + maxf(-af, 0.0) * 9.0 + drift - au * 2.0
			var s_kn := -absf(af) * 4.0 - au * 10.0 + vv * 4.0 + 0.8 * drift
			var sk_th := _spring(_sk_th[i], s_th, 3.2 + 0.5 * i, 0.28, dt)
			sk_th.x = clampf(sk_th.x, -SKIM_JIG.x, SKIM_JIG.x)
			_sk_th[i] = sk_th
			var sk_kn := _spring(_sk_kn[i], s_kn, 4.5 + 0.4 * i, 0.3, dt)
			sk_kn.x = clampf(sk_kn.x, -SKIM_JIG.y, SKIM_JIG.y)
			_sk_kn[i] = sk_kn
		if lk > 0.0:  # (THE SURFACE SKATE's give: speeding up the legs swing back a little, braking forward, a turn sets them
			# aside, a bump or a drop taken in the knees; springy, a touch of overshoot, never a dangle)
			var a_th := -af * 9.0 * (1.0 if af > 0.0 else 1.2) + 0.8 * sin(_hover_t * (1.1 + 0.3 * i) + i * 1.7)
			var a_kn := -absf(af) * 4.0 - au * 7.0 - absf(ar) * 2.5
			var a_lat := -ar * 7.0
			var sa_th := _spring(_sa_th[i], a_th, 3.4 + 0.4 * i, 0.3, dt)
			sa_th.x = clampf(sa_th.x, -SKATE_GIVE.x, SKATE_GIVE.x)
			_sa_th[i] = sa_th
			var sa_kn := _spring(_sa_kn[i], a_kn, 4.6 + 0.3 * i, 0.32, dt)
			sa_kn.x = clampf(sa_kn.x, -SKATE_GIVE.y, 3.0)
			_sa_kn[i] = sa_kn
			var sa_lat := _spring(_sa_lat[i], a_lat, 3.8, 0.3, dt)
			sa_lat.x = clampf(sa_lat.x, -SKATE_GIVE.z, SKATE_GIVE.z)
			_sa_lat[i] = sa_lat
static func _k89_gait() -> String:
	if _k89g == "":
		_k89g = K89_GAIT
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--k89gait="):
				_k89g = a.substr(10)
	return _k89g
## The machine's walk and run speeds (PilotMech's 13 / 33; tests: --walkspeed= / --runspeed=), m/s.
static func _leg_speeds() -> Vector2:
	if _ls == Vector2.ZERO:
		_ls = Vector2(13.0, 25.0)  # (2026-10-18: the run 33 -> 25 m/s, PilotMech.RUN_SPEED)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--walkspeed="):
				_ls.x = float(a.substr(12))
			elif a.begins_with("--runspeed="):
				_ls.y = float(a.substr(11))
	return _ls


## The IK gait's ankle reach ahead of (x) and behind (y) the hip joint over a stance, m.
func _pg_reach() -> Vector2:
	var L := _thigh + _shin
	return Vector2(lerpf(PG_REACH.x, PG_RUN_REACH.x, _run), lerpf(PG_REACH.y, PG_RUN_REACH.y, _run)) * L * lerpf(1.0, LAT_REACH, absf(_gdir_leg.x))


## The IK gait's hip-joint height above the ankle line at step phase q (0 contact, ~0.15 down,
## 0.5 passing, ~0.65 up), m: the walk vaults over the planted leg (an inverted pendulum: lowest in the
## double support, highest passing over it) with a give as the weight comes on; the run compresses on
## landing and floats between strides.
func _pg_hip(q: float, rr: Vector2, rs: Vector2, gs: float) -> float:
	var L := _thigh + _shin
	# At the strike as high as the leading leg reaches (near straight, its ankle raised by the heel's roll), at
	# mid-stance over the planted leg (near straight walking, the knee ~25 degrees running); the load's give after
	# the strike. Periodic and C1 (sin^2, a wrapped pulse): no pop at a step's wrap (round 8: the run's own path, a
	# squat and a float, had kinks at the strike and the take-off: "a weird jumpiness").
	var xs := rr.x + rs.x
	var hc := sqrt(maxf(pow(lerpf(PG_STRIKE_SPAN, PG_RUN_SPAN.x, _run) * L, 2.0) - xs * xs, 1.0)) + rs.y
	# (a rig's "gait_stiff": heavy legs, little give or spring: less hip rise, knee give and foot roll)
	var ht := minf(lerpf(PG_VAULT, PG_RUN_VAULT, _run) * L, hc + lerpf(PG_BOB.x, PG_BOB.y, _run) * gs * L)  # (the rise over the planted leg capped: a heavy, level carriage, not a bounce)
	return lerpf(hc, maxf(ht, hc), pow(sin(PI * q), 2.0)) - lerpf(PG_LOAD, PG_RUN_LOAD, _run) * gs * L * pulse(q, 0.13, 0.06, 0.16)


## A pulse at phase c of a periodic phase q (0..1): 1 there, falling off over w_in before it and w_out after, and
## wrapped (no step at q's wrap).
static func pulse(q: float, c: float, w_in: float, w_out: float) -> float:
	var d := fposmod(q - c + 0.5, 1.0) - 0.5
	return exp(-pow(d / (w_in if d < 0.0 else w_out), 2.0))


## The run's float at step phase q: how far the whole machine, feet and all, is off the ground between the
## toe-off and the next strike (m).
func _pg_float(q: float, beta: float) -> float:
	var s0 := 2.0 * beta
	if _run <= 0.0 or q <= s0 or s0 >= 1.0:
		return 0.0
	return _run * PG_RUN_FLOAT * (_thigh + _shin) * sin(PI * (q - s0) / (1.0 - s0))


## One leg by IK at cycle phase p (0 strike .. beta toe-off .. 1): x thigh (on the hips, degrees),
## y knee (degrees, - bent), z foot pitch in the world, w the ankle's planned lift (m).
func _pg_ik(p: float, beta: float, hip_deg: float, rr: Vector2, stiff: float, strike: float, strike_roll: Vector2) -> Vector4:
	var L := _thigh + _shin
	var q := fposmod(p * 2.0, 1.0)  # (this step's phase: the hips plan over both legs' strikes)
	# (perf pass 2026-10-17: both legs' step phase is the same, so the hips' planned height is worked out once a pose)
	var hh: float
	if absf(q - _pg_hh_q) < 1e-5 and Engine.get_process_frames() == _pg_hh_f:
		hh = _pg_hh
	else:
		hh = _pg_hip(q, rr, strike_roll, stiff)
		_pg_hh = hh
		_pg_hh_q = q
		_pg_hh_f = Engine.get_process_frames()
	var x: float
	var lift := 0.0
	var up := 0.0  # the ankle raised by the sole's roll (heel strike, toe-off) or the swing's lift
	var foot: float
	var f_end := -lerpf(PG_TOE_OFF.x, PG_TOE_OFF.y, _run) * stiff
	var run_foot := INF
	var v_sw := -1.0
	if p < beta:
		var u := p / beta
		# contact: heel down, toe up; flat by the down pose; flat through passing; the heel lifts past
		# the up pose, rolling onto the toes for the push-off. The sole rolls about the heel / the toe
		# tip (_pg_roll), so the ankle rides up and along over the planted point.
		foot = strike * (exp(-u / 0.045) - exp(-0.15 / 0.045) * minf(u / 0.15, 1.0)) + f_end * smoothstep(0.88, 1.0, u)  # (the sole slapped flat fast, damped; walking it stays flat until the leg is ~20 degrees behind vertical)
		var rl := _pg_roll(foot)
		x = lerpf(rr.x, -rr.y, u) + rl.x - _pg_dx  # (planted: the hip passes over it at the body's speed)
		up = rl.y
	else:
		var v := (p - beta) / (1.0 - beta)
		var r0 := _pg_roll(f_end)
		var r1 := strike_roll
		# swing: the foot brought through under the hip early (knee driving forward), reaching late
		x = lerpf(-rr.y + r0.x, rr.x + r1.x, lerpf(1.0 - pow(1.0 - v, 1.8), smoothstep(0.08, 0.75, v), _run) if v < 1.0 else 1.0)  # (driven through under the hip right off the toe-off (running: a beat later, still forward and low: no back-kick), braking into the strike)
		lift = lerpf(PG_WALK_LIFT, PG_RUN_LIFT, _run) * float(rig.get("gait_lift", 1.0)) * L * sin(PI * pow(v, lerpf(0.9, 0.95, _run)))  # (2026-10-17 GPT: the walk's apex earlier, ~46% of the swing, then a steady descent into the strike: no hang above the road; the lift peaks as the foot passes under the hip: no back-kick)
		x += PG_OVERREACH * L * (1.0 - _run) * smoothstep(0.55, 0.85, v) * (1.0 - smoothstep(0.85, 1.0, v))  # (reaching past the strike, drawn back onto it)
		if RUN_KEYED and _run > 0.0:
			# THE RUN FROM THE DEVELOPER'S REFERENCE SHEET (2026-10-18, 16 frames: contact, compression, mid-stance, push-off,
			# flight, recovery, forward swing): the swing ankle keyed (RUN_SWING: v, x ahead of the hip, height, foot pitch;
			# x and height times the leg), its ends eased onto the planted stance's toe-off and strike.
			# All three channels share the same interval and easing. Keep the
			# interpolated values as floats until the final joint angles are packed.
			var j := 1
			while j < RUN_SWING.size() - 1 and v > float(RUN_SWING[j][0]):
				j += 1
			var a: Array = RUN_SWING[j - 1]
			var b: Array = RUN_SWING[j]
			var t := smoothstep(float(a[0]), float(b[0]), v)
			var kx := lerpf(float(a[1]), float(b[1]), t) * L
			var kh := lerpf(float(a[2]), float(b[2]), t) * float(rig.get("gait_lift", 1.0)) * L
			var kf := lerpf(float(a[3]), float(b[3]), t)
			if kf > 0.0:
				kf *= PG_RUN_STRIKE / 22.0  # (the toe-up into the strike scaled with it: a flat-footed landing reaches flat-footed)
			var x0 := -rr.y + r0.x
			var x1 := rr.x + r1.x
			kx += (x0 - RUN_SWING[0][1] * L) * (1.0 - smoothstep(0.0, 0.25, v)) + (x1 - RUN_SWING[RUN_SWING.size() - 1][1] * L) * smoothstep(0.75, 1.0, v)
			kf += (f_end - RUN_SWING[0][3]) * (1.0 - smoothstep(0.0, 0.2, v)) + (strike - RUN_SWING[RUN_SWING.size() - 1][3]) * smoothstep(0.8, 1.0, v)
			x = lerpf(x, kx, _run)
			lift = lerpf(lift, kh, _run)
			run_foot = kf
		up = lerpf(r0.y, r1.y, smoothstep(0.0, 1.0, v)) + lift
		foot = lerpf(lerpf(f_end, -PG_SWING_TOE, smoothstep(0.0, 0.12, v)), 4.0, smoothstep(0.3, 0.6, v)) + (strike - 4.0) * smoothstep(lerpf(0.7, 0.55, _run), lerpf(1.0, 0.95, _run), v)  # (the toe hangs down off the toe-off, comes up only as the leg brakes into the strike)
		if run_foot != INF:  # (the run's keyed foot: it was overwritten here, so the swing foot stayed near level, 2026-10-18)
			foot = lerpf(foot, run_foot, _run)
		v_sw = v
	# THE SIDE-STEP (the Developer 2026-10-18: "sideways walking animations, I think we don't have any"): the stride x
	# runs along the way of travel; its sideways share (_gdir.x) swings the leg out / in from the hip (the leg's lean in
	# its frontal plane, _pg_lat_out, read by _pose) instead of forward / back; the forward share stays in the IK.
	var fwd_k := absf(_gdir_leg.y)
	var x_l := x * _gdir_leg.x * (-1.0 if _gback else 1.0)
	x_l += _pg_side * (rr.x + rr.y) * 0.5 * absf(_gdir_leg.x) * LAT_OUT  # (each foot kept to its own side: a constant outward offset, so the plant holds and the legs don't cross)
	x *= fwd_k
	foot *= maxf(fwd_k, 0.25)  # (the heel strike / toe roll is a forward stride's: side-stepping, the sole stays near flat)
	var y := hh - up
	_pg_lat_out = rad_to_deg(atan2(x_l, maxf(y, 0.5)))
	y = sqrt(y * y + x_l * x_l)
	var d := clampf(sqrt(x * x + y * y), absf(_thigh - _shin) + 0.05, L * 0.999)
	var kc := clampf((_thigh * _thigh + _shin * _shin - d * d) / (2.0 * _thigh * _shin), -1.0, 1.0)
	var kmag := PI - acos(kc)
	var kcap := deg_to_rad(lerpf(PG_SWING_KNEE, PG_RUN_SWING_KNEE, _run)) * float(rig.get("gait_knee", 1.0))
	if p >= beta and kmag > kcap:  # (the swing knee capped: the leg a little longer, the foot a little lower)
		kmag = kcap
		d = sqrt(_thigh * _thigh + _shin * _shin + 2.0 * _thigh * _shin * cos(kmag))
	var ac := clampf((_thigh * _thigh + d * d - _shin * _shin) / (2.0 * _thigh * d), -1.0, 1.0)
	var tw := atan2(x, y) + acos(ac)  # (the thigh ahead of the hip-ankle line: the knee forward)
	if v_sw >= 0.0:
		# THE ANKLE IN THE SWING (the Developer 2026-10-18: "when the ankles draw back they should not stay parallel with the
		# floor the entire time"): the foot's angle is held on the SHIN, not the ground: as the leg draws back it points with
		# the shin (ANK_SWING_POINT, toe down against the shin), easing back to square by mid-swing, then onto the strike's
		# toe-up. And the ankle joint kept in its range (ANK_RANGE, degrees + toe up from square to the shin: a joint angle of
		# 90 - this, about 30..120 as the Developer put it).
		var shin_w := rad_to_deg(tw - kmag)
		# (2026-10-18, the Developer: "very snappy and sudden ... it also goes 90 degrees to the floor which is now too far":
		# eased in over the first ~40% of the swing and out over the last ~45%, and never past ANK_WORLD_MAX to the floor)
		var rel := lerpf(ANK_SWING_POINT, 0.0, smoothstep(0.3, 0.8, v_sw))
		var kin := smoothstep(0.0, 1.0, clampf(v_sw / 0.4, 0.0, 1.0)) * (1.0 - smoothstep(0.55, 1.0, v_sw))
		var aim := maxf(shin_w + rel, -ANK_WORLD_MAX)
		foot = lerpf(foot, aim, kin)
		foot = shin_w + clampf(foot - shin_w, ANK_RANGE.x, ANK_RANGE.y)
		foot = maxf(foot, -ANK_WORLD_MAX)
		if foot < 0.0:  # (and never so far the toe goes into the road: the walk's foot is low early in the swing)
			var ta: float = rig["heel"]
			var tb := _ankle
			for _k in 12:
				var t := deg_to_rad(-foot)
				if tb + up - tb * cos(t) - ta * sin(t) >= ANK_TOE_CLEAR:
					break
				foot = minf(foot + 5.0, 0.0)
	return Vector4(rad_to_deg(tw) - hip_deg, -rad_to_deg(kmag), foot, lift + _pg_float(q, beta))  # (w: the planned lift, the run's float too: the hips ride up with the feet)


## The ankle's offset (forward x, up y; m) when the sole, flat on the ground, rolls to pitch f (degrees, +
## toe up) about its heel (f > 0) or its toe tip (f < 0): the planted point stays put.
func _pg_roll(f: float) -> Vector2:
	var t := deg_to_rad(absf(f))
	var b := _ankle
	if f >= 0.0:
		var c: float = rig["toe"]  # (the sole behind the ankle: MechModel's "toe" key, see _leg_h)
		return Vector2(c * (cos(t) - 1.0) - b * sin(t), c * sin(t) + b * (cos(t) - 1.0))
	var a: float = rig["heel"]  # (the sole ahead of it)
	if rig.has("ball"):  # (a hinged toe, kept flat: the roll is about its hinge, ball.x ahead and ball.y up)
		var bl: Vector2 = rig["ball"]
		a = bl.x
		b -= bl.y
	return Vector2(a * (1.0 - cos(t)) + b * sin(t), a * sin(t) + b * (cos(t) - 1.0))


## The planted gait's stance knee flex (degrees bent) at stance fraction u: the heel strike's ~12, the load
## compressing it as the weight comes on, easing back mid-stance, bending into the toe-off (walk / run).
func _pg_flex(u: float) -> float:
	var mid := lerpf(12.0, 18.0, _run)
	var ld := lerpf(26.0, 44.0, _run)
	var toe := lerpf(32.0, 42.0, _run)
	return mid + (ld - mid) * exp(-pow((u - lerpf(0.15, 0.11, _run)) / lerpf(0.11, 0.09, _run), 2.0)) + (toe - mid) * smoothstep(0.6, 1.0, u)


## The thigh (degrees, on the hips) that puts the ankle x m ahead of the hip joint with the knee at knee
## degrees (the hips pitched hip_deg): thigh sin(t) + shin sin(t + k) = x, solved as R sin(t + phi) = x.
func _plant_thigh(x: float, knee: float, hip_deg: float) -> float:
	var k := deg_to_rad(knee)
	var a := _thigh + _shin * cos(k)
	var b := _shin * sin(k)
	var r := sqrt(a * a + b * b)
	return rad_to_deg(asin(clampf(x / r, -1.0, 1.0)) - atan2(b, a)) - hip_deg


func _plant_phase(delta: float, beta: float) -> void:
	var dt := clampf(delta, 0.0, 0.25)  # (a skipped frame or more, at range: the cycle keeps up)
	var h := Vector2(_vloc.x, _vloc.z).length()
	if dt <= 0.0 or h < 0.05 or sliding:  # (sliding: the feet are braced, the cycle waits where it is)
		return
	var cyc_len: float
	if PG_IK:  # (the IK gait: the planted ankle runs back from the reach to the push-off over the stance)
		var rr := _pg_reach()
		cyc_len = maxf((rr.x + rr.y) / beta, PLANT_MIN_CYCLE)
	else:  # (perf pass 2026-10-17: the old forward-kinematic stride worked out only when it's the one used)
		var g0 := _gait_leg(0.0, beta, 1.0)
		var g1 := _gait_leg(beta * 0.999, beta, 1.0)
		var t0 := deg_to_rad(12.0 + g0.x + _hip_last)  # (the upright key pose's thigh and knee, plus the gait's; in the world: the hips' lean)
		var t1 := deg_to_rad(12.0 + g1.x + _hip_last)
		var k0 := deg_to_rad(-20.0 + g0.y)
		var k1 := deg_to_rad(-20.0 + g1.y)
		var df := (_thigh * sin(t0) + _shin * sin(t0 + k0)) - (_thigh * sin(t1) + _shin * sin(t1 + k1))
		var dl := (_thigh + _shin) * (sin(deg_to_rad(g0.w)) - sin(deg_to_rad(g1.w)))
		cyc_len = maxf(Vector2(df, dl).length() / beta, PLANT_MIN_CYCLE)
	var rate := lerpf(TAU / cyc_len, 0.3 / 7.0, _skim)  # radians per metre
	if is_k89(style) and _k89_gait() == "slip":
		rate *= 1.0 - GAIT_SLIP
	step_len = PI / rate  # (half a cycle: one foot's strike to the other's; PilotMech.mate_steps off screen)
	_gait_ph += h * dt * rate


## One leg's walk / run pose at cycle phase p (0 heel strike .. beta toe-off .. 1), degrees:
## x thigh swing (+ forward), y knee (- bends), z foot pitch in the world (+ toe up),
## w sideways (+ foot to the right). side: -1 left leg, 1 right.
func _gait_leg(p: float, beta: float, side: float) -> Vector4:
	var a := lerpf(lerpf(20.0, 32.0, _run), 36.0, _bound) * (lerpf(PG_SWEEP.x, PG_SWEEP.y, _run) if planted_gait else 1.0)
	var kswing := lerpf(lerpf(42.0, 72.0, _run), 82.0, _bound) * (lerpf(0.8, 0.7, _run) if planted_gait else 1.0)  # (planted: mid-swing ~54 walk / ~70 run: the shin pulled through under the knee, not flicked up behind)
	var kst := lerpf(6.0, 18.0, _run)
	var sweep: float  # +1 reaching (strike) .. -1 pushed through (toe-off)
	var knee: float
	var foot: float
	var lift := 0.0
	if p < beta:
		# Stance: the foot is planted and the body passes over it; heel strike, flat, heel up.
		var u := p / beta
		sweep = 1.0 - 2.0 * u
		if planted_gait:  # (relative to the key pose's -20; GPT / Gemini review 2026-10-14: strike ~12, the load compressing to ~24 (run 38), ~12 (18) mid-stance, ~32 (50) at the toe-off)
			knee = 20.0 - _pg_flex(u)
		else:
			knee = -kst * sin(PI * u) - 4.0
		var fs := 14.0 if planted_gait else 12.0  # (planted: the armoured heel slams down first)
		var ft := -24.0 if planted_gait else -28.0  # (rolling onto the toes, not up on points)
		var hl := 0.55 if planted_gait else 0.7  # (planted: the heel comes up as the leg goes back past the hips, rolling onto the toes, not flat-footed to the end)
		var fl := 0.15 if planted_gait else 0.18  # (planted: foot-flat by 15% of the stance)
		if u < fl:
			foot = fs * smoothstep(fl, 0.0, u) if planted_gait else fs * (1.0 - u / fl)
		elif u > hl:
			foot = ft * smoothstep(hl, 1.0, u) if planted_gait else ft * (u - hl) / (1.0 - hl)
		else:
			foot = 0.0
	else:
		# Swing: the knee comes up, the foot swings through and reaches for the next strike.
		var v := (p - beta) / (1.0 - beta)
		sweep = -1.0 + 2.0 * (1.0 - (1.0 - v) * (1.0 - v) * (1.0 - 0.4 * v))  # brought through early, then reaching
		lift = sin(PI * pow(v, lerpf(1.0, 1.35, _run) if planted_gait else 0.6))  # (planted: the knee folds later, as the thigh comes forward: no heel kicked up behind)
		if planted_gait:  # (on from the toe-off's flex, no snap; the foot near level through the swing, toe up for the strike)
			knee = -kswing * lift
			if v < 0.22:
				knee = -maxf(kswing * lift, (_pg_flex(1.0) - 20.0) * (1.0 - smoothstep(0.0, 0.22, v)))
			foot = lerpf(-24.0, 8.0, smoothstep(0.0, 0.2, v)) + 6.0 * smoothstep(0.75, 1.0, v)  # (toe up as soon as it lifts: clears the deck; +14 for the strike)
		else:
			knee = -kswing * lift
			foot = lerpf(-28.0, 12.0, smoothstep(0.15, 1.0, v))
	var fwd := _gdir.y
	var lat := _gdir.x
	foot *= maxf(absf(fwd), 0.35)
	# Sideways: the feet sweep across under the hips, set wide so they meet but don't cross.
	if planted_gait:  # (the reach forward longer than the push back: the Developer, the legs didn't go forward enough)
		sweep *= 1.2 if sweep > 0.0 else 0.75
	return Vector4(a * sweep * fwd + lift * 12.0 * (1.0 - absf(fwd)) + (lerpf(PG_THIGH.x, PG_THIGH.y, _run) if planted_gait else 0.0), knee, foot,
		12.0 * sweep * lat + side * 10.0 * absf(lat))


## Hip joint to sole for a leg at gait phase p (the upright key pose plus the full gait).
func _gait_h(p: float, beta: float, hip_deg: float) -> float:
	var g := _gait_leg(p, beta, 1.0)
	return _leg_h(hip_deg + 12.0 + g.x, -20.0 + g.y, g.z, g.w)


## Hip joint to sole, straight down (metres), for a leg posed at world thigh angle t1 (degrees),
## knee k, foot world pitch fw and sideways angle z: heel or toe, whichever is lower.
func _leg_h(t1: float, k: float, fw: float, z: float) -> float:
	var h := _thigh * cos(deg_to_rad(t1)) + _shin * cos(deg_to_rad(t1 + k))
	var f := deg_to_rad(fw)
	if f < 0.0 and rig.has("ball"):  # (a toe hinged at the ball, kept flat: the foot stands on the hinge)
		var bl: Vector2 = rig["ball"]
		h += (_ankle - bl.y) * cos(f) - bl.x * sin(f) + bl.y
	else:
		h += _ankle * cos(f) + (float(rig["toe"]) * sin(f) if f > 0.0 else -float(rig["heel"]) * sin(f))
	return h * cos(deg_to_rad(z))
func _brace_pose(delta: float) -> void:
	var on := brace_n != Vector3.ZERO
	if on and _brace_w <= 0.0:
		_brace_c = 1.0
		_brace_age = 0.0
		var nf := Vector3(brace_n.x, 0.0, brace_n.z).normalized()
		_brace_lead = 1 if (-global_basis.z).dot((-nf).cross(Vector3.UP)) >= -0.01 else 0
		var hf := Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized()
		var hr := hf.cross(Vector3.UP)
		var into := hf.dot(-nf)
		var inr := hr.dot(-nf)
		if absf(inr) > absf(into):
			_brace_kind = 2
			_unit_home = [units[0].position, units[1].position]
			_brace_wside = 1.0 if inr >= 0.0 else -1.0
			_brace_lead = 1 if inr >= 0.0 else 0  # (the leg that rides high up the wall)
			var ns := hf - nf * hf.dot(nf)
			_brace_nose = ns.normalized() if ns.length_squared() > 0.001 else nf.cross(Vector3.UP)
		else:
			_brace_kind = 0 if into >= 0.0 else 1
			if _brace_kind == 1:
				_brace_lead = 1
	_brace_c = maxf(_brace_c - delta / 0.15, 0.0)  # (the first 0.15 s: the blow)
	_brace_age += delta
	_brace_w = move_toward(_brace_w, 1.0 if on else 0.0, delta / (BRACE_IN if on else BRACE_OUT))
	if not is_inside_tree():
		return
	var w := smoothstep(0.0, 1.0, _brace_w)
	var gp := global_position
	var c2 := _brace_c * _brace_c
	var lead_sd := -1.0 if _brace_lead == 0 else 1.0
	var long_boot := _long_wall_boot()
	if on:
		var n := brace_n
		var nh := Vector3(n.x, 0.0, n.z).normalized()
		var settle := 0.14 * sin(_brace_age * 24.0) * exp(-_brace_age * 5.0)  # (the frame ringing as it takes the weight)
		var hb := Basis()
		var stand_off := BRACE_HIP if _brace_kind == 0 else (BACK_HIP if _brace_kind == 1 else SIDE_HIP)
		if long_boot:
			stand_off = (rig["wall_hip"] as Vector3)[_brace_kind]
		if _brace_kind == 1:
			var a := deg_to_rad(BACK_PITCH + 6.0 * c2)
			var y := (Vector3.UP * cos(a) + nh * sin(a)).normalized()
			var z := (-nh * cos(a) + Vector3.UP * sin(a)).normalized()
			hb = Basis(y.cross(z), y, z)
			hb = Basis(y, deg_to_rad(-lead_sd * BACK_YAW)) * hb
			hb = Basis(hb.z.normalized(), deg_to_rad(lead_sd * BACK_ROLL)) * hb
			_brace_hip = Vector3.UP * _hip_y * 0.94 + nh * (stand_off - BRACE_HIT * 0.6 * c2 + settle)
		elif _brace_kind == 2:
			var ro := deg_to_rad(SIDE_ROLL + 5.0 * c2)
			var pi_ := deg_to_rad(SIDE_PITCH)
			var y0 := (Vector3.UP * cos(ro) + nh * sin(ro)).normalized()
			var y := (y0 * cos(pi_) + _brace_nose * sin(pi_)).normalized()
			var z := (-_brace_nose * cos(pi_) + y0 * sin(pi_)).normalized()
			hb = Basis(y.cross(z), y, z)
			hb = Basis(y, deg_to_rad(_brace_wside * -SIDE_YAW)) * hb  # (a touch into the wall)
			_brace_hip = Vector3.UP * SIDE_HIP_UP + nh * (stand_off - BRACE_HIT * 0.6 * c2 + settle)
		else:
			var a := deg_to_rad(BRACE_LEAN + 6.0 * c2)  # (the blow folds it back a little further, then it comes up over the knees)
			var y := (Vector3.UP * cos(a) + nh * sin(a)).normalized()
			var z := (nh * cos(a) - Vector3.UP * sin(a)).normalized()
			hb = Basis(y.cross(z), y, z)
			hb = Basis(y, deg_to_rad(-lead_sd * BRACE_YAW)) * hb  # (+ about y turns it left)
			hb = Basis(hb.z.normalized(), deg_to_rad(lead_sd * BRACE_ROLL)) * hb  # (the lower foot's hip dropped)
			_brace_hip = Vector3.UP * _hip_y * 0.94 + nh * (stand_off - BRACE_HIT * c2 + settle)
		_brace_hb = hb.orthonormalized()
		_brace_wu = (Vector3.UP - n * n.y).normalized()  # (up the surface)
		_brace_nn = n
		var rt := (-nh).cross(Vector3.UP).normalized()  # (to the right, facing it)
		var plane := gp - n * HardDash.LATCH_OFF
		var over := (gp + _brace_hip - plane).dot(n) - (HardDash.LATCH_OFF + stand_off)
		if over > 0.0:
			_brace_hip -= n * over  # (a slope, tilted up under it: the hips no further off it than off a wall, or the legs can't reach)
		var hp := gp + _brace_hip
		var c := hp - n * (hp - plane).dot(n)
		for i in 2:
			var sd := -1.0 if i == 0 else 1.0
			var ix := 0 if i == _brace_lead else 1
			var bp := c + rt * sd * BRACE_FOOT_W[ix] - _brace_wu * BRACE_FOOT_D[ix]
			var lx := (_brace_hb.x - n * _brace_hb.x.dot(n)).normalized()  # (across, on the surface)
			if _brace_kind == 1:
				var drop: Vector2 = rig["wall_back_drop"] if long_boot else BACK_FOOT_D
				bp = c + lx * sd * (WALL_BACK_WIDTH if long_boot else BACK_FOOT_W)[ix] - _brace_wu * drop[ix]
			elif _brace_kind == 2:
				bp = c + _brace_nose * (WALL_SIDE_REACH if long_boot else SIDE_FOOT_F)[ix] - _brace_wu * (WALL_SIDE_DROP if long_boot else SIDE_FOOT_D)[ix]
			elif long_boot:
				bp = c + rt * sd * WALL_FRONT_WIDTH[ix] - _brace_wu * WALL_FRONT_DROP[ix]
			if ground_fn.is_valid() and absf(n.y) < 0.2:  # (a wall low down: the foot never under the ground below it)
				bp.y = maxf(bp.y, float(ground_fn.call(bp.x, bp.z)) + 0.6)
			elif ground_fn.is_valid():  # (a slope: onto the real ground there, along the normal: the plane is only true at the point it hit)
				for it in 3:
					bp -= n * (bp.y - float(ground_fn.call(bp.x, bp.z))) * n.y
			_brace_b[i] = bp + Game.origin
	var hc := hips.global_transform
	hips.global_basis = hc.basis.orthonormalized().slerp(_brace_hb, w)
	hips.global_position = hc.origin.lerp(gp + _brace_hip, w)
	var ball := _brace_ball()
	var sole_h := _brace_sole_height()
	var ln := _thigh + _shin - 0.02
	var heels := BRACE_HEEL if _brace_kind == 0 else (BACK_HEEL if _brace_kind == 1 else SIDE_HEEL)
	if long_boot:
		heels = WALL_HEELS[_brace_kind]
	var heel_hit := WALL_HEEL_HIT if long_boot else BRACE_HEEL_HIT
	var rtb := _brace_hb.x
	for i in 2:
		# Let go, the pushing leg (the lower) stays on longest: it's the one that drives the machine off.
		var wl := smoothstep(0.0, 0.5 if i != _brace_lead else 0.75, _brace_w)
		var sd := -1.0 if i == 0 else 1.0
		var ix := 0 if i == _brace_lead else 1
		var hj := legs[i].global_position
		var bp: Vector3 = _brace_b[i] - Game.origin
		var phi := deg_to_rad(heels[ix] + heel_hit * _brace_c)
		var nh2 := Vector3(_brace_nn.x, 0.0, _brace_nn.z).normalized()
		var ft0 := _brace_wu if _brace_kind == 0 else (-_brace_wu if _brace_kind == 1 else _brace_nose)  # (the way the toes point, on the surface)
		if _brace_kind == 2 and ix == 1:
			ft0 = (_brace_nose * 0.6 - _brace_wu * 0.8).normalized()  # (the low foot turned down the wall, the way its leg reaches)
		elif _brace_kind == 2:
			ft0 = (_brace_nose * SIDE_UP_TOE.x + _brace_wu * SIDE_UP_TOE.y).normalized()
		var lat := rtb * sd
		var ft := (ft0 * cos(deg_to_rad(BRACE_TOE_OUT)) + (lat - _brace_nn * lat.dot(_brace_nn)).normalized() * sin(deg_to_rad(BRACE_TOE_OUT))).normalized()
		if _brace_kind == 2 and long_boot:
			# Turn the toes with the shins instead of rolling the ankles sideways.
			var toe := deg_to_rad(WALL_SIDE_TOE[ix])
			ft = (_brace_nose * cos(toe) + _brace_wu * sin(toe)).normalized()
		elif _brace_kind == 2 and ix == 0:
			ft = ft0  # (as drawn)
		var fb := Basis()
		var u := Vector3.DOWN
		var g := Vector3.DOWN
		var x := rtb
		for pass_i in 2:
			var fy := (_brace_nn * cos(phi) + ft * sin(phi)).normalized()
			var fz := (-ft * cos(phi) + _brace_nn * sin(phi)).normalized()
			fb = Basis(fy.cross(fz).normalized(), fy, fz)
			var an := bp + fb.y * sole_h + fb.z * ball
			var to := an - hj
			var d := clampf(to.length(), 0.5, ln)
			var tn := to.normalized()
			var hint := Vector3.UP * 0.9 + rtb * sd * 0.55  # (the knees apart)
			if _brace_kind == 1:
				hint = nh2 * 0.9 + rtb * sd * 0.35  # (out from the wall: the way knees go, facing away)
			elif _brace_kind == 2 and long_boot:
				hint = (_brace_nose - _brace_wu * 0.4 + _brace_nn * 0.2) if ix == 0 else (_brace_nose + _brace_nn * 2.8)
			elif _brace_kind == 2:
				hint = (_brace_nose * SIDE_UP_KNEE.x + _brace_wu * SIDE_UP_KNEE.y + _brace_nn * SIDE_UP_KNEE.z) if ix == 0 else (_brace_nose * 0.6 + _brace_nn * 0.75 + rtb * sd * 0.3)  # (the Developer: "a bit scrunched together": the leading knee driven along the wall, the trailing one out from it, both well apart)
			var perp := hint - tn * hint.dot(tn)
			perp = perp.normalized() if perp.length_squared() > 0.0001 else Vector3.UP
			var ca := clampf((_thigh * _thigh + d * d - _shin * _shin) / (2.0 * _thigh * d), -1.0, 1.0)
			u = (tn * ca + perp * sqrt(1.0 - ca * ca)).normalized()
			g = (hj + tn * d - (hj + u * _thigh)).normalized()
			var xx := g.cross(u)
			x = xx.normalized() if xx.length_squared() > 0.0001 else rtb
			var flex := rad_to_deg((-g).angle_to(fb.y))
			if flex <= BRACE_ANKLE_MAX or phi >= deg_to_rad(BRACE_HEEL_MAX) or (-g).dot(ft) <= 0.0 or (_brace_kind == 2 and ix == 0):  # (only a shin tipped over the toes: a raised heel makes the other way worse)
				break
			phi = minf(phi + deg_to_rad(flex - BRACE_ANKLE_MAX), deg_to_rad(BRACE_HEEL_MAX))
		legs[i].global_basis = legs[i].global_basis.orthonormalized().slerp(_limb(u, x), wl)
		shins[i].global_basis = shins[i].global_basis.orthonormalized().slerp(_limb(g, x), wl)
		feet[i].global_basis = feet[i].global_basis.orthonormalized().slerp(fb, wl)
	# The upper body: the chest curled over the thighs and turned back, the head down and past the leading shoulder.
	var tq := Basis.from_euler(Vector3(deg_to_rad(-(BRACE_CRUNCH + BRACE_CRUNCH_HIT * c2)), deg_to_rad(lead_sd * BRACE_COUNTER), 0.0))
	var hq := Basis.from_euler(Vector3(deg_to_rad(-12.0), deg_to_rad(-lead_sd * 30.0), 0.0))
	if _brace_kind == 1:
		tq = Basis.from_euler(Vector3(deg_to_rad(-(BACK_CRUNCH + BRACE_CRUNCH_HIT * c2)), deg_to_rad(lead_sd * BACK_COUNTER), 0.0))
		hq = Basis.from_euler(Vector3(deg_to_rad(20.0), deg_to_rad(-lead_sd * 8.0), 0.0))  # (up, sighting out)
	elif _brace_kind == 2:
		tq = Basis.from_euler(Vector3(deg_to_rad(-(BACK_CRUNCH + BRACE_CRUNCH_HIT * c2)), 0.0, deg_to_rad(-_brace_wside * SIDE_CHEST_ROLL)))
		hq = Basis.from_euler(Vector3(deg_to_rad(5.0), deg_to_rad(_brace_wside * 12.0), deg_to_rad(-_brace_wside * 14.0)))  # (levelled, looking down the wall)
	torso.basis = torso.basis.orthonormalized().slerp(tq, w)
	head.basis = head.basis.orthonormalized().slerp(hq, w)
	if _brace_kind != 0:
		var wn := Vector3(_brace_nn.x, 0.0, _brace_nn.z).normalized()
		for i in 2:  # (the units clear of the wall, canted outboard: their own way on each brace)
			if not units[i].visible:
				continue
			var sd := -1.0 if i == 0 else 1.0
			var out := (rtb * sd - _brace_nn * (rtb * sd).dot(_brace_nn)).normalized()
			var ang := deg_to_rad(UNIT_OUT_BACK if _brace_kind == 1 else UNIT_OUT_SIDE)
			var base := Vector3.DOWN if _brace_kind == 1 else -_brace_nose
			var os_ := sin(ang) if _brace_kind == 1 else (0.2 if i == _brace_lead else -0.5)  # (side-on, the low leg's unit kept up off that leg)
			var ex := (base * cos(ang) + out * os_ + wn * (0.1 if _brace_kind == 1 else 0.25) + Vector3.DOWN * (0.0 if _brace_kind == 1 else 0.8)).normalized()  # (the exhaust)
			var y0 := -wn if _brace_kind == 1 else wn
			var uy := (y0 - ex * y0.dot(ex)).normalized()
			units[i].global_basis = units[i].global_basis.orthonormalized().slerp(Basis(uy.cross(ex).normalized(), uy, ex), w)
			if _brace_kind == 2:  # (side-on the thighs come up beside the mounts: the units' hold eased out and aft, clear of them)
				units[i].position = _unit_home[i] + hips.global_basis.orthonormalized().inverse() * (_brace_nn * SIDE_UNIT_OFF.x - _brace_nose * SIDE_UNIT_OFF.y) * w
	if sword_two_hand:
		return
	# The arms and the guns: over whatever the aim had them doing, unless a hand's busy with something scripted.
	var tw := torso.global_basis.orthonormalized()
	for i in 2:
		if arm_ovr_w[i] > 0.0 or _carry_arm[i] or i >= rifles.size():
			continue
		var side := -1.0 if i == 0 else 1.0
		var mir := Vector3(side, 1.0, 1.0)
		var q := arm_ik(i, BRACE_HAND_HOLD.lerp(BRACE_HAND_HIT, c2) * mir, Vector3(side * 0.9, -0.7, 0.35))
		arms[i].basis = arms[i].basis.orthonormalized().slerp(q[0], w)
		forearms[i].basis = forearms[i].basis.orthonormalized().slerp(q[1], w)
		var muzzle := (tw.y * 0.82 + tw.x * side * 0.5 - tw.z * 0.25).normalized()  # (up and out, clear of the wall)
		var rz := -muzzle
		var ry := (tw.z - rz * tw.z.dot(rz)).normalized()
		rifles[i].global_basis = rifles[i].global_basis.orthonormalized().slerp(Basis(ry.cross(rz).normalized(), ry, rz), w)


## Keep the same contact through release, when brace_n has already been cleared.
## On slopes use the existing ground solve and gait measurements.
func _long_wall_boot() -> bool:
	return rig.has("wall_sole") and absf((_brace_nn if brace_n == Vector3.ZERO else brace_n).y) < 0.2


func _brace_sole_height() -> float:
	return (rig["wall_sole"] as Vector2).y if _long_wall_boot() else _ankle


## The ball of the foot, ahead of the ankle along the sole (m).
func _brace_ball() -> float:
	if _long_wall_boot():
		return (rig["wall_sole"] as Vector2).x
	if rig.has("ball"):
		return (rig["ball"] as Vector2).x
	return float(rig["heel"]) * 0.75
## (tests) a part's body round the line a..b (m): the 90th percentile of its vertices' distances, so its fins don't count. Stops at `stop`.
func _part_radius(root: Node3D, stop: Node3D, a: Vector3, b: Vector3) -> float:
	var ds: Array[float] = []
	for nd in root.find_children("*", "MeshInstance3D", true, false):
		var mi := nd as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or (stop != null and (mi == stop or stop.is_ancestor_of(mi))):
			continue
		for sf in mi.mesh.get_surface_count():
			var vs: PackedVector3Array = mi.mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX]
			for vi in range(0, vs.size(), 3):
				var w := mi.global_transform * vs[vi]
				ds.append(w.distance_to(Geometry3D.get_closest_point_to_segment(w, a - (b - a) * 3.0, b + (b - a) * 3.0)))  # (the whole line: its ends don't count)
	if ds.is_empty():
		return 1.2
	ds.sort()
	return ds[int(ds.size() * 0.9)]


## (tests: --hdlog) the least gap between a jump unit's surface (every third vertex, fins and all) and a limb's (its centre line less its
## radius, the 90th percentile of its own vertices), m; + clear.
func brace_unit_leg() -> float:
	var least := INF
	for u in 2:
		if not units[u].visible:
			continue
		var vs: Array[Vector3] = []
		for nd in units[u].find_children("*", "MeshInstance3D", true, false):
			var mi := nd as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			for sf in mi.mesh.get_surface_count():
				var av: PackedVector3Array = mi.mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX]
				for vi in range(0, av.size(), 3):
					vs.append(mi.global_transform * av[vi])
		for j in 2:
			var hip := legs[j].global_position
			var kn := shins[j].global_position
			var an := feet[j].global_position
			for seg in [[hip, kn], [kn, an]]:
				var rl := _part_radius(legs[j], shins[j], seg[0], seg[1]) if seg[0] == hip else _part_radius(shins[j], feet[j], seg[0], seg[1])
				for w in vs:
					var gap: float = w.distance_to(Geometry3D.get_closest_point_to_segment(w, seg[0], seg[1])) - rl
					if gap < least:
						least = gap
						brace_near = "unit %d to leg %d's %s (r %.2f)" % [u, j, "thigh" if seg[0] == hip else "shin", rl]
	return least


## (tests) how far each foot's ball is off the surface (m, + clear of it): the brace's own check.
func brace_gap(i: int) -> float:
	if brace_n == Vector3.ZERO:
		return INF
	var fb := feet[i].global_basis.orthonormalized()
	var sole := feet[i].global_position - fb.y * _brace_sole_height() - fb.z * _brace_ball()
	if ground_fn.is_valid() and brace_n.y > 0.2:  # (a slope: the real ground under it, not the plane through the point it hit)
		return (sole.y - float(ground_fn.call(sole.x, sole.z))) * brace_n.y
	return (sole - (global_position - brace_n * HardDash.LATCH_OFF)).dot(brace_n)


# Forward main exhaust. The angle tracks are in degrees, mirrored at the two sockets.
# Pitch (90 down), outward cone, mount swing, cant about the nozzle.
const BRAKE_UNITS := {
	"f4": Vector4(157, 29, -16, -25),
	"f15": Vector4(147, 30, 13, -24),
	"t94": Vector4(146, 30, 10, -25),
}
# Raised thigh and shin, then trailing thigh and shin.
const BRAKE_LEGS := {
	"f4": Vector4(63, -92, 18, -40),
	"f15": Vector4(68, -96, 21, -43),
	"t94": Vector4(61, -91, 17, -38),
}
## AESTHETICS > S RETRO POSE (the Developer 2026-12-16: "go back to original pose"): off, backward thrust looks as it did, the
## units' tops aimed ahead and the retro jets out of them. Every machine on this screen; looks only. Game loads it.
static var retro_pose := true
var brake_excluded := false
## The thrust is a pilot's own stick (the player's, main.gd). Otherwise it's read off how the velocity changes (the wing, other
## players, replays) and jitters: there the brake wants BRAKE_READ's firm push (x, for y s), stays until it's under z, w s at least.
var brake_sure := false
const BRAKE_READ := Vector4(0.5, 0.15, 0.15, 0.5)
var _brake_t := 0.0
var _brake_phase := 0.0
var _brake_w := 0.0
var _brake_side := 0.0
var _brake_latch := 0.0
var _brake_reset := false
var _brake_coast := 0.0
var _brake_air := 0.0  # 0 on the feet .. 1 off them, eased: the legs' share of the brake pose


func _step_brake(dt: float) -> void:
	_brake_reset = false
	if _brake_phase == 0.0 and _brake_coast == 0.0 and thrust_dir.z <= 0.1:
		_brake_air = 0.0 if grounded else 1.0
		_brake_t = 0.0
		return
	var dash := thrust_dir.z > 1.05 and throttle > 1.2
	var cancel := brake_excluded or absf(spin_k) >= 0.02 or thrust_dir.y < (-0.2 if brake_sure else -0.6) or (grounded and not dash)
	cancel = cancel or no_units or units_dead or legs_air or fallen or haf > 0.0 or brace_n != Vector3.ZERO
	var cut := no_units or fallen or brace_n != Vector3.ZERO  # (another pose has the whole machine: at once; any other cancel eases out, quicker than a release)
	_brake_air = move_toward(_brake_air, 0.0 if grounded else 1.0, dt / 0.15)
	var active := retro_pose and not cancel and throttle >= 0.1 and thrust_dir.z > 0.1 and BRAKE_UNITS.has(style)
	if not brake_sure:
		_brake_t = _brake_t + dt if active and thrust_dir.z > BRAKE_READ.x else 0.0
		active = active and (_brake_t >= BRAKE_READ.y if _brake_phase == 0.0 else thrust_dir.z > BRAKE_READ.z)
	# On return to a low glide, the hip and gimbal springs settle at different rates.
	# Keep the rear corner clear of the plate until the two are back in sync.
	if active and stance > 0.5 and style != "f4":
		_brake_coast = 1.32
	elif _brake_coast > 0.0:
		_brake_coast = 0.0 if cancel or stance < 0.5 else maxf(0.0, _brake_coast - dt)
	if _brake_phase == 0.0 and not active:
		return
	# Even a short pulse completes the swing. Longer holds start coming back immediately on release.
	if active:
		if _brake_latch <= 0.0:
			_brake_latch = 0.205 * (1.0 - _brake_phase) if brake_sure else BRAKE_READ.w
		retro_k = 0.0
	_brake_latch = 0.0 if cancel else maxf(_brake_latch - dt, 0.0)
	var opening := active or _brake_latch > 0.0
	_brake_side = move_toward(_brake_side, clampf(thrust_dir.x, -1.0, 1.0) if active else 0.0, dt * 8.0)
	_brake_phase = 0.0 if cut else move_toward(_brake_phase, 1.0 if opening else 0.0, dt / (0.18 if opening else (0.15 if cancel else 0.29)))
	_brake_w = smoothstep(0.0, 1.0, _brake_phase)
	_brake_reset = _brake_phase == 0.0


## (orthonormalized: a joint a hair off unit length, 1 part in 100 000 after a long hold of the pose, was an engine error with its whole
## backtrace on every blend, 1.5-2 ms each, 4 a frame: HIVE BEACH stood at 25-33 ms a frame for six frames at the gate. perf 2027-01-01)
func _brake_body() -> void:
	var fit: Vector4 = BRAKE_LEGS[style]
	var w := _brake_w * smoothstep(0.0, 1.0, _brake_air)
	hips.basis = hips.basis.orthonormalized().slerp(Basis(Vector3.RIGHT, deg_to_rad(5.0)), w)
	torso.rotation.x = lerpf(torso.rotation.x, deg_to_rad(-3.0), w)
	head.rotation.x = lerpf(head.rotation.x, _aim_p.x * 0.5, w)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var thigh := fit.x if i == 0 else fit.z
		var bend := fit.y if i == 0 else fit.w
		var spread := deg_to_rad(7.0 if i == 0 else 5.0) * side
		var target := Basis(Vector3.BACK, spread) * Basis(Vector3.RIGHT, deg_to_rad(thigh))
		legs[i].basis = legs[i].basis.orthonormalized().slerp(target, w)
		shins[i].basis = shins[i].basis.orthonormalized().slerp(Basis(Vector3.RIGHT, deg_to_rad(bend)), w)
		var toe := (5.0 if i == 0 else -13.0) - 5.0 - thigh - bend
		feet[i].basis = feet[i].basis.orthonormalized().slerp(Basis(Vector3.RIGHT, deg_to_rad(toe)) * Basis(Vector3.BACK, -spread), w)


## Unit i's retro plume (see retro_flames): lit by a downward commanded thrust, out of the unit's top.
func _pose_retro(i: int, dead: bool, delta: float) -> void:
	if i == 0:
		var want := 0.0 if throttle < 0.1 or legs_air or units_dead else clampf(-thrust_dir.y * 1.3 - 0.1, 0.0, 1.0)  # (off the legs alone / the units cut: no retro either)
		if bool(rig.get("retro_back", false)) and not (throttle < 0.1 or legs_air or units_dead):
			want = maxf(want, clampf(thrust_dir.z * 1.3 - 0.1, 0.0, 1.0))  # (and thrusting backwards: out of the tops, aimed ahead)
		if _brake_w > 0.0:
			want = 0.0
		if units_dead:
			retro_k = 0.0
		retro_k = move_toward(retro_k, want, delta * (8.0 if want > retro_k else 3.0))
	var rk := _retro_of(i)
	_retro_lit = rk if i == 0 else maxf(_retro_lit, rk)
	var rf := retro_flames[i]
	var lit := rk > 0.03 and not dead and units[i].visible and not _crude
	rf.visible = lit
	if not _retro_twins.is_empty():
		_retro_twins[i].visible = lit
	if not lit:
		return
	if _retro_top.is_empty():
		if rig.has("retro_top"):  # (a rig's own: the A-10's out of its Warthog pods' intakes, not the fin's tip)
			_retro_top = [rig["retro_top"] as Vector3, rig["retro_top"] as Vector3]
		else:
			_retro_top = [_unit_top(0), _unit_top(1)]
	var pulse := 1.0 + 0.1 * sin(Time.get_ticks_msec() * 0.043 + i * 1.7)
	# (a proper burn, the Developer 2026-12-11: "retroburns need proper plumes coming out the top of the engine": the main nozzles'
	# length and width, longer again in the hard burn; it was 4.4 m and a thin 0.7)
	var fl := (1.2 + 8.0 * rk) * pulse * (1.0 + 0.7 * maxf(burn_k, skim_k))
	var wd := 0.75 + 0.5 * rk
	if not unit_retro.is_empty():
		# Flat vents supply the complete transform, including the first plume.
		_pose_retro_vents(i, rf, fl, wd)
	else:
		# Out of the top, canted outboard (and a touch aft) so it clears the hips and the torso above.
		var side := -1.0 if i == 0 else 1.0
		var b := Basis(Vector3.BACK, -side * deg_to_rad(RETRO_CANT)) * Basis(Vector3.RIGHT, deg_to_rad(-90.0))
		if not nozzle_fx.is_empty():  # (a custom machine's model turn: a tilted unit's top tilts with it)
			b = (nozzle_fx[i][4] as Basis) * b
		var dir := b * Vector3.UP
		rf.transform = Transform3D(b.scaled_local(Vector3(wd, fl, wd)), _retro_top[i] + Vector3(0, 0, 0.45) + dir * (fl * 0.5 - 0.2))  # (seated in the top cap, below the bounds' tip)
	if i == 1 or _retro_of(1) <= 0.03:
		_retro_mat.set_shader_parameter(FP_ALPHA, 0.4 + 0.6 * _retro_lit)
		_retro_mat.set_shader_parameter(FP_POWER, _retro_lit)
		_retro_mat.set_shader_parameter(FP_BOOST, 0.0)
		_retro_mat.set_shader_parameter(FP_SPUTTER, 0.0)


## Unit i's retro: both units' (retro_k), or its own in a pivot / spin (spin_k).
func _retro_of(i: int) -> float:
	return maxf(retro_k, clampf(spin_k if i == 0 else -spin_k, 0.0, 1.0))


## Flat vents (unit_retro) instead of the plume out of the top: a flat jet from each, leaning a little off the unit's face.
func _pose_retro_vents(i: int, rf: MeshInstance3D, fl: float, wd: float) -> void:
	if _retro_twins.is_empty():
		for u in units:
			var t := MeshInstance3D.new()
			t.mesh = _flame_mesh
			t.material_override = _retro_mat
			t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			u.add_child(t)
			_retro_twins.append(t)
	var mx := Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)  # (the vents are the right unit's: the left's mirrored)
	_retro_twins[i].visible = unit_retro.size() > 1
	for v in mini(unit_retro.size(), 2):
		var f: MeshInstance3D = rf if v == 0 else _retro_twins[i]
		f.visible = true
		var b: Basis
		var w := 1.0
		var t := 1.0
		if v < unit_retro_n.size():  # (a vent with its own facing: straight out of it, the flat jet's width along the slot)
			t = unit_retro_n[v].length()
			var n := (unit_retro_n[v] * mx).normalized()
			var s := unit_retro_w[v] * mx if v < unit_retro_w.size() else Vector3.RIGHT
			w = s.length()
			var sx := (s - n * s.dot(n)).normalized()
			b = Basis(sx, n, sx.cross(n))
		else:
			var lean := RETRO_VENT_LEAN if v == 0 else -RETRO_VENT_LEAN
			b = Basis(Vector3.RIGHT, deg_to_rad(-90.0 + lean))
		f.transform = Transform3D(b.scaled_local(Vector3(wd * 1.1 * w, fl, (0.2 + wd * 0.3) * t)), unit_retro[v] * mx + b * Vector3.UP * (fl * 0.5 - 0.05))


## HEAT HAZE (Game.GFX "haze") switched: the plumes' shimmer on or off (HeatHaze).
func _haze_apply() -> void:
	var want := HeatHaze.on()
	for h in _hazes:
		if is_instance_valid(h):
			h.visible = want


## The centre of jump unit i's top face (unit frame; the end away from the nozzle, -z): its meshes'
## bounds, centred on the nozzle's axis (a style's units may sit off their pivot: V3's nozzle at y 0.77).
func _unit_top(i: int) -> Vector3:
	var top := 0.0
	for c in units[i].find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh == null or mi == flames[i] or mi == retro_flames[i] or mi.get_parent() == flames[i]:
			continue
		var xf := units[i].global_transform.affine_inverse() * mi.global_transform if mi.is_inside_tree() else mi.transform
		var bb := xf * mi.mesh.get_aabb()
		top = minf(top, bb.position.z)
	return Vector3(unit_nozzle.x, unit_nozzle.y, top if top < 0.0 else -1.3)


## A heavy servo (the jump units' gimbals, the Developer 2026-11-16: "a bit more weight and or power ... very loose and
## artificial"): a spring toward the target whose push is held to `amax` (the unit's mass: it takes a moment to get going and
## to stop) and whose rate to `vmax` (the actuator's top speed), damped `z` under 1 so it runs a touch past and settles back.
## Substepped: a slow frame can't blow it up. x = (value, rate).
static func _heavy_servo(x: Vector2, target: float, w: float, z: float, vmax: float, amax: float, dt: float) -> Vector2:
	if x.x == target and x.y == 0.0:
		return x
	var n := maxi(ceili(dt / 0.008), 1)
	var h := dt / n
	var spring := w * w
	var damping := 2.0 * z * w
	for j in n:
		var a := clampf(spring * (target - x.x) - damping * x.y, -amax, amax)
		x.y = clampf(x.y + a * h, -vmax, vmax)
		x.x += x.y * h
	return x


func _gimbal_step(i: int, want: Vector2, delta: float) -> Vector2:
	var dt := clampf(delta, 0.0, 0.05)
	var g: Vector2 = _gimbal[i]
	var v: Vector2 = _gimbal_v[i]
	var gx := _heavy_servo(Vector2(g.x, v.x), want.x, GIMBAL_HZ, GIMBAL_Z, GIMBAL_VMAX, GIMBAL_AMAX, dt)
	# On arm-mounted units yaw is normally at rest. Preserve any residual motion.
	var gy := Vector2(g.y, v.y)
	if g.y != want.y or v.y != 0.0:
		gy = _heavy_servo(gy, want.y, GIMBAL_HZ, GIMBAL_Z, GIMBAL_VMAX, GIMBAL_AMAX, dt)
	_gimbal_v[i] = Vector2(gx.y, gy.y)
	return Vector2(gx.x, gy.x)


func _plume_clear(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	var k := 1.0 - exp(-14.0 * dt)
	var v3 := is_v3(style)
	var has_arm := rig.has("unit_arm")
	var braced := _brace_w > 0.0 or brace_n != Vector3.ZERO
	for i: int in 2:
		if not units[i].visible:
			continue
		var side := -1.0 if i == 0 else 1.0
		var b0: Basis = _ubase[i]
		var d0 := b0.z
		var axis := d0.cross(Vector3(side, 0, 0))
		# Firing down (hover, climb) they splay wider: seen from behind the plumes make a V
		# beside the legs instead of running down over the calves.
		var need := deg_to_rad(PLUME_TOE + 12.0 * clampf(-d0.y, 0.0, 1.0))
		if v3:
			need = deg_to_rad(3.0 + 3.0 * clampf(-d0.y, 0.0, 1.0))  # (V3 / k89's units hang outside the legs: near vertical in a hover, the Developer 2026-10-15)
		if v3 and not flames[i].visible:
			need = 0.0  # (V3's units park straight, side by side, not splayed: the Developer 2026-10-14)
		if axis.length_squared() > 1e-4:
			axis = axis.normalized()
			# Only read the plume's scale if the clearance test can run.
			var len := 0.0
			if not braced and _brake_w <= 0.0 and (not v3 or d0.z <= -0.3) and flames[i].visible:
				len = clampf(flames[i].scale.y, 3.0, 7.0)
			# (swung forward, flying backwards, the plumes come round to the legs trailing under them: they
			# splay out clear of the shins then, V3's too: playtest 2026-10-15)
			while len > 0.0 and need < deg_to_rad(70.0) and _plume_hits(i, Basis(axis, need) * b0, len):
				need += deg_to_rad(6.0)
		else:
			axis = Vector3.UP
		# (swing out fast to clear a leg, back in slowly and only once clear by a step: the leg's dangle
		# no longer flicks the unit in and out every frame: the wobble)
		if need > _uout[i]:
			_uout[i] = lerpf(_uout[i], need, k)
		elif braced:
			_uout[i] = move_toward(_uout[i], need, deg_to_rad(500.0) * dt)  # (a dash's retro swings them forward onto the shins and splays them: arriving on a wall in the brake, that splay mustn't sit there as an X through the hold)
		elif need < _uout[i] - deg_to_rad(5.0):
			_uout[i] = move_toward(_uout[i], need, deg_to_rad(25.0) * dt)
		# Compose the arm, splay and brake before touching the unit's subtree.
		var facing := b0 if _uout[i] == 0.0 else Basis(axis, _uout[i]) * b0
		if has_arm:  # (the unit's arm swung out on its joint at the machine, the unit carried round with it)
			var ua := _heavy_servo(Vector2(_uarm[i], _uarm_v[i]), _uarm_want[i], UARM_HZ, GIMBAL_Z, deg_to_rad(UARM_VMAX), deg_to_rad(UARM_AMAX), dt)
			_uarm[i] = ua.x
			_uarm_v[i] = ua.y
			var ra := Basis(Vector3.BACK, side * _uarm[i])
			if _brake_w > 0.0:
				var fit: Vector4 = BRAKE_UNITS[style]
				var lead := 0.17 if style == "f4" else 0.0
				var swing := smoothstep(lead, 0.76, _brake_phase)
				ra = Basis(Vector3.BACK, side * lerpf(_uarm[i], deg_to_rad(fit.z), swing))
				if style == "f4":
					# Roll the F-4 socket past the back of the thigh and toe it out on lift-off.
					var roll := smoothstep(0.0, lead, _brake_phase)
					var yaw := side * deg_to_rad(25.0) * (1.0 - _air) * roll
					ra = Basis(Vector3.UP, yaw) * ra * Basis(Vector3.RIGHT, deg_to_rad(48.0 + 2.0 * swing) * roll)
				# First move the mount clear. Rotate under the socket, never over the shoulder.
				var pitch := lerpf(atan2(-d0.y, d0.z), deg_to_rad(fit.x) - hips.rotation.x, smoothstep(lead, 1.0, _brake_phase))
				var bp := Basis(Vector3.RIGHT, pitch)
				var outward := lerpf(_uout[i], deg_to_rad(fit.y - side * 6.0 * _brake_side), swing)
				var cant := Basis(Vector3.BACK, side * deg_to_rad(fit.w) * swing)
				var strafe := Basis(Vector3.BACK, side * _uarm[i] * (1.0 - swing))
				facing = strafe * Basis(bp.z.cross(Vector3.RIGHT * side).normalized(), outward) * bp * cant
			var piv: Vector3 = _sx(rig["unit_arm"], side)
			# (on the pelvis's own ball joints: they turn with the hips, the strafe's turn into the travel too; held square to the chest
			# they came off their joints and floated, the Developer 2026-11-11)
			var pos := piv + ra * (_sx(rig["unit"], side) - piv)
			if _brake_w == 0.0:
				facing = ra * facing
			units[i].transform = Transform3D(facing, pos)
			var arms_n: Array = style_state.get("unit_arms", [])
			if arms_n.size() == 2:
				(arms_n[i] as Node3D).basis = ra
		else:
			units[i].basis = facing


func _plume_hits(i: int, b: Basis, len: float) -> bool:
	var d := b * Vector3(0, 0, 1)
	var n := units[i].position + b * unit_nozzle
	if not nozzle_fx.is_empty():  # (a custom machine's nozzle adjust: the plume leaves from its place, the way it points)
		d = b * ((nozzle_fx[i][1] as Basis) * Vector3(0, 0, 1))
		n = units[i].position + b * (unit_nozzle + (nozzle_fx[i][0] as Vector3))
	var rk := 1.0  # (V3 / k89's legs are slimmer than v2's: the plumes may hang closer)
	for j in 2:
		if not shins[j].visible:
			continue
		var lx := legs[j].transform
		var sx := lx * shins[j].transform
		var fx := sx * feet[j].transform
		var hip := lx.origin
		var knee := sx.origin
		var ankle := fx.origin
		var toe := fx * Vector3(0, -0.8, -2.4)
		var sv := 1.0
		while sv <= len:
			var q := n + d * sv
			var pr := 0.3 + 0.09 * sv
			if q.distance_to(Geometry3D.get_closest_point_to_segment(q, hip, knee)) < PLUME_LEG_R[0] * rk + pr:
				return true
			if q.distance_to(Geometry3D.get_closest_point_to_segment(q, knee, ankle)) < PLUME_LEG_R[1] * rk + pr:
				return true
			if q.distance_to(Geometry3D.get_closest_point_to_segment(q, ankle, toe)) < PLUME_LEG_R[2] * rk + pr:
				return true
			sv += 1.5
	return false


func shoulder(side: float) -> Vector3:
	return _sx(rig["arm"], side) + _sx(rig.get("sh_roll", Vector3.ZERO), side) * sh_roll


func _shoulder_roll() -> void:
	if not rig.has("sh_roll") or arms.size() < 2 or _no_shroll:
		return
	var want := 0.0
	if sword_two_hand and not sword_one_hand and not sword2_held and SwordMoves.in_hand(self):
		want = clampf((float(_sword_pose.get("left", 1.0)) - 0.4) / 0.5, 0.0, 1.0) if not _sword_pose.is_empty() else 1.0
	var was := sh_roll
	sh_roll = move_toward(sh_roll, want, get_process_delta_time() * SH_ROLL_RATE) if not _sh_roll_snap else want
	if sh_roll == was and _sh_roll_on == (sh_roll > 0.0):
		return
	_sh_roll_on = sh_roll > 0.0
	var pads: Array = style_state.get("v3_pads", [])
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		arms[i].position = shoulder(sd)
		if i < pads.size():
			(pads[i] as Node3D).position = shoulder(sd)


static func _with_scale(t: Transform3D, sc: Vector3) -> Transform3D:
	return Transform3D(Basis(t.basis.get_rotation_quaternion()).scaled_local(sc), t.origin)


## Finger hands: the shield held in the hand as the Developer posed it (MechV3.SHIELD_GRIP_FH, the hand's frame), carried or
## blocking, whatever the arm does; as mounted on the forearm as _shield_set eases it there (NOE, knocked aside).
func _shield_in_hand(i: int) -> void:
	var sh: Node3D = style_state.get("v3_shield")
	if sh == null or not TsfHands.has(self):
		return
	var held: Transform3D = rifles[i].transform * (MechV3.SHIELD_GRIP_FH[i] as Transform3D)
	sh.transform = MechV3.shield_mount(i).interpolate_with(held, clampf(_shield_k, 0.0, 1.0))


## The bare left hand's palm middle on its surface, in the hand's frame: the +x face (the left palm), 45% of the way from the wrist
## to the fingertips, the hand's middle front to back. From its meshes, once.
func _palm_point() -> Vector3:
	if _palm_local != Vector3.INF:
		return _palm_local
	var bb := AABB()
	var first := true
	for c in hands[0].get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var ab: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			bb = ab if first else bb.merge(ab)
			first = false
	if first:
		return Vector3(0.45, -0.6, 0.0)
	_palm_local = Vector3(bb.end.x, bb.end.y - 0.45 * bb.size.y, bb.position.z + 0.5 * bb.size.z)
	return _palm_local


## How far into the two-handed hold it is (0..1): Weapons' tighter cone.
func two_hand_k() -> float:
	return _two_k


## An arm's destroyed (PilotMech.PART_BITS l_arm / r_arm): no two-handed hold.
func two_hand_armless() -> bool:
	return (broken & 12) != 0


func _stance_key(nm: String) -> String:
	return nm if rig == RIG else nm + "|" + shape_key()


## The left hand's on the one gun now (its button the trigger, not a punch).
func left_on_gun() -> bool:
	return gun_two_hand and not holster_shown(1) and not sword_held and not _bare_hands


## The support hand: the sword's closed fist (MechV3.sword_fist) at the left forearm's hand point, its channel along
## the barrel (the gun through it), its wrist up the forearm, the bare hand hidden while it shows.
func _support_fist(gun: Node3D, k: float) -> void:
	if not MechModel.is_v3(style):
		return
	if not hands.is_empty() and hands[0] != null:  # (every two-handed hold, the Developer 2026-11-12: palm up under the gun, not a fist round it)
		# (the Type 87 Support, the Developer's picture: the machine's own bare hand, palm up, cupping the fore-end. The wrist
		# bends as well as turns: the palm (+x on the left hand) square to the gun's underside, the fingers (-y) across it,
		# angled up the barrel, to curl up its far side; the thumb on the near side)
		var fb := forearms[0].global_basis.orthonormalized().inverse()
		var n := (fb * gun.global_basis.y).normalized()
		var f := (fb * gun.global_basis.x).normalized() + (fb * -gun.global_basis.z).normalized() * 0.5
		f = (f - n * f.dot(n)).normalized()
		# (the forearm's already turned and laid along it, _seated_arm: what's left is a little bend, held to WRIST_BEND_MAX so the
		# hand's mounting block stays in the wrist's, the Developer 2026-11-12)
		hands[0].basis = hand_rest(0).slerp(_wrist_bend(Basis(n, -f, n.cross(-f)).orthonormalized()), smoothstep(0.0, 1.0, k))
		return
	if _sfist == null:
		_sfist = MeshInstance3D.new()
		_sfist.mesh = MechV3.sword_fist(self, true)
		_sfist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		forearms[0].add_child(_sfist)
	var show := k > 0.5
	if show != _sfist.visible:
		_sfist.visible = show
		if not show:
			_hands_state()  # (the bare hand back as it was)
	if hands.size() > 0 and hands[0] != null and show:
		hands[0].visible = false
	if not show:
		return
	var fz := (Vector3.UP).normalized()  # (the wrist: up the forearm, toward the elbow)
	var g := (forearms[0].global_basis.orthonormalized().inverse() * (-gun.global_basis.z)).normalized()
	var fy := (g - fz * g.dot(fz)).normalized()  # (the channel: the barrel's way, square to the forearm)
	var fx := fy.cross(fz).normalized()
	_sfist.transform = Transform3D(Basis(fx, fy, fz).scaled(Vector3.ONE * sqrt(maxf(MechV3.sword_scale, 0.01))), _grip)


func _seated_arm(i: int, at: Vector3, want: Basis, hint: Vector3, off: Vector3) -> Array:
	if _wrist_old:
		var q0 := arm_ik(i, at, hint)
		for _it in 2:
			q0 = arm_ik(i, at - (q0[0] as Basis) * (q0[1] as Basis) * off, hint)
		return q0
	var w := want.orthonormalized()
	var t := at - w * off
	var sh := _sx(rig["arm"], -1.0 if i == 0 else 1.0)
	var e := t - w * _grip  # (where the elbow is with the forearm along the hand)
	var hn := (e - sh).normalized().lerp(hint.normalized(), 1.0 - WRIST_ELBOW_FOLLOW)
	var q := arm_ik(i, t, hn)
	for _it in 3:  # (the forearm turned about its own length to the hand's roll; then the wrist onto its target as it now lies)
		var fa := (q[0] as Basis) * (q[1] as Basis)
		var r := (fa.inverse() * w).get_rotation_quaternion()
		q[1] = (q[1] as Basis) * Basis(Vector3.UP, 2.0 * atan2(r.y, r.w))
		# With the grip at the wrist, the roll cannot move the IK target.
		if off == Vector3.ZERO:
			break
		if _it < 2:
			q = arm_ik(i, at - (q[0] as Basis) * (q[1] as Basis) * off, hn)
	return q


## A hand's turn off its forearm (rel: forearm frame) held to WRIST_BEND_MAX.
static func _wrist_bend(rel: Basis) -> Basis:
	if _wrist_old:
		return rel
	var r := rel.get_rotation_quaternion()
	var a := r.get_angle()
	return Basis(r) if a <= WRIST_BEND_MAX else Basis(Quaternion.IDENTITY.slerp(r, WRIST_BEND_MAX / a))


static var _log_grip := "--twolog" in OS.get_cmdline_user_args()


func _two_hand_arm() -> void:
	if _two_k <= 0.0 and _sfist != null and _sfist.visible:
		_sfist.visible = false
		_hands_state()
	if gun_two_hand and not holster_arm[0] and rifles.size() > 1:
		holster_hand(0, true, false)  # (no left gun: its arm's "holstered" from the first pose)
	# (an arm gone, the Developer 2026-12-14: "when arm is lost, the support weapon should go back to a typical 1 h stance": no
	# two-handed hold, the chest unturned, the gun in the one hand as any rifle; the long gun's own brace goes with it)
	var armless := two_hand_armless()
	if armless != _two_armless:
		_two_armless = armless
		if gun_two_hand and STYLE_BRACE.has(style) and _stc_brace in [_stance_cache.get(_stance_key("v3_support")), _stance_cache.get(_stance_key(STYLE_BRACE[style]))]:
			call(&"_apply_stance")  # (MechModel's, a layer up; only over its own brace: a sword's, a knife's or a shield's stance stays)
	var want := 1.0 if rifle_two_hand and not armless and holster_shown(0) and not holster_shown(1) and not sword_held and not _bare_hands and rifles.size() > 1 else 0.0
	_two_k = move_toward(_two_k, want, get_process_delta_time() * 2.5)
	if _two_k <= 0.0:
		if not hands.is_empty() and hands[0] != null and not _palm_posed:  # (not over the shield's posed hand: the Developer's left block)
			hands[0].basis = hand_rest(0)  # (the hand back as built)
		return
	var gun := MechV3._rifle_mesh(rifles[1])
	if gun == null:
		return
	var k := smoothstep(0.0, 1.0, _two_k)
	# Bladed (the Developer's reference, 2026-10-16): the chest turned left shoulder forward, the head back
	# onto the aim; the gun shouldered high on the right (TWO_HAND_GRIP, torso frame), its aim kept in
	# the world through the turn and the new arm.
	var keep := torso.global_basis.orthonormalized() * arms[1].basis * forearms[1].basis * rifles[1].basis
	# (a rig's own: the F-4's arms are short, 5.7 m to the hand, so its stock sits further in and its chest turns further, the
	# Developer 2026-11-12: the support hand palm up under the gun had been 7 m off at the full reach)
	var twist: float = rig.get("two_twist", TWO_HAND_TWIST)
	var stock: Vector3 = rig.get("two_stock", TWO_HAND_STOCK)
	torso.rotation.y += twist * k
	head.rotation.y -= twist * k * 0.85
	# An authored stance already fixes the grip. Only the fallback needs
	# the shoulder stock fit and finger offset.
	var chest := torso.global_basis.orthonormalized()
	var tbi := chest.inverse()
	var local_gun := tbi * keep
	var grip := TWO_HAND_GRIP
	var stn: Dictionary = TsfHands.support_stance(self)  # (the Developer's carry for this gun, torso frame: the gun high and out, clear of the chest)
	if stn.is_empty() and stock != Vector3.INF:
		grip = stock - (local_gun * gun.transform.basis) * _two_butt
		grip -= local_gun * TsfHands.grip_offset(self, String(livery.get("rifle", MechV3.RIFLE)), false, true)
	var hint_r := TWO_HAND_ELBOW_R
	var hint_l := TWO_HAND_ELBOW
	if not stn.is_empty():
		if stn.has("node"):
			grip = TsfHands._v(stn["node"])
		else:
			var mc := TsfHands._v(stn["mid"]) if stn.has("mid") else (gun.mesh.get_aabb().get_center() if gun.mesh != null else Vector3.ZERO)
			grip = TsfHands._v(stn["gun"]) - local_gun * (gun.transform * mc)
		if stn.has("low"):  # (a modded gun's "two_butt" holding it lower or nearer: TsfHands._fit_two_handed; not aiming up)
			var up := (local_gun * gun.transform.basis * Vector3.FORWARD).normalized().y
			grip += (stn["low"] as Vector3) * (1.0 - smoothstep(0.0, 0.4, up))
		hint_r = (TsfHands._v(stn["elbow_r"]) - TsfHands._v(stn["shoulder_r"])).normalized()
		hint_l = (TsfHands._v(stn["elbow_l"]) - TsfHands._v(stn["shoulder_l"])).normalized()
	var gw := TsfHands.gun_wrist(self, 1)  # (a posed finger grip: the wrist sits off the rifle node, round the gun)
	var grip_basis := tbi * keep.orthonormalized()
	grip += grip_basis * gw.origin
	if _log_grip:
		print("TWO grip %s W %s reach %.2f of %.2f" % [grip, gw.origin, (grip - _sx(rig["arm"], 1.0)).length(), (rig["elbow"] as Vector3).length() + _grip.length()])
	var fing := TsfHands.has(self)
	var rq: Array
	if fing and stn.is_empty():
		rq = _seated_arm(1, grip, grip_basis * TsfHands.grip_xf(self, "r", String(livery.get("rifle", MechV3.RIFLE))).basis, hint_r, Vector3.ZERO)  # (seated on the hand as built, not a posed grip's turn: that turn is the wrist's; laid into the forearm it twisted the upper arm and its pauldron right round, the Developer 2026-11-13)
	else:
		rq = arm_ik(1, grip, hint_r)
	arms[1].basis = arms[1].basis.slerp(rq[0], k)
	forearms[1].basis = forearms[1].basis.slerp(rq[1], k)
	var gun_b := (chest * arms[1].basis * forearms[1].basis).inverse() * keep
	rifles[1].transform = Transform3D(gun_b, _grip - gun_b * gw.origin)
	var sup = TsfHands.support_hand(self) if fing else null
	var chest_inv := torso.global_transform.affine_inverse()
	var gun_xf := gun.global_transform
	var at := chest_inv * (gun_xf * _two_palm)
	# (the support hand rides the recoil softened (the Developer 2026-11-07: the left arm shook a lot): it trails
	# the gun's kick a little, eased back on, so each round rocks it less; at rest it's on the gun exactly)
	var ka := 1.0 - exp(-get_process_delta_time() * TWO_SUPPORT_FOLLOW)
	_two_at = at if _two_at == Vector3.INF or k < 1.0 else _two_at.lerp(at, ka)
	at = at.lerp(_two_at, TWO_SUPPORT_DAMP)
	var sup_b := Basis.IDENTITY
	if sup != null:  # (the hand's wrist where the posed hand's is on the gun, turned as posed)
		var hw: Transform3D = gun_xf * (sup as Transform3D)
		at = chest_inv * hw.origin
		sup_b = hw.basis.orthonormalized()
	elif fing:
		at -= chest_inv.basis * TsfHands.support_shift(self, gun, Vector3.ZERO)  # (a finger hand: its cupped palm on the underside, not its wrist)
	elif not hands.is_empty() and hands[0] != null:  # (the bare hand palm up: its wrist set off so the palm's middle is on the underside)
		var gb := gun_xf.basis.orthonormalized()
		var n := gb.y
		var f := gb.x + (-gb.z) * 0.5
		f = (f - n * f.dot(n)).normalized()
		var sc := (hands[0] as Node3D).global_basis.x.length()
		at -= chest_inv.basis * (Basis(n, -f, n.cross(-f)) * _palm_point() * sc)
	var pq: Array
	if not hands.is_empty() and hands[0] != null and hands[0].get_parent() == forearms[0]:
		# (the hand palm up, seated in its wrist block: the forearm laid along it and turned with it, the elbow where that puts it;
		# arm_ik lays the forearm's grip point on its target and the hand's wrist sits off that point: the wrist onto it instead)
		if sup == null:
			var hg := gun_xf.basis.orthonormalized()
			var hf := hg.x + (-hg.z) * 0.5
			hf = (hf - hg.y * hf.dot(hg.y)).normalized()
			sup_b = Basis(hg.y, -hf, hg.y.cross(-hf))
		pq = _seated_arm(0, at, tbi * sup_b, hint_l, hands[0].position - _grip)
	else:
		pq = arm_ik(0, at, hint_l)
	arms[0].basis = arms[0].basis.slerp(pq[0], k)
	forearms[0].basis = forearms[0].basis.slerp(pq[1], k)
	if sup != null and not hands.is_empty() and hands[0] != null:
		var hr := hand_rest(0)
		var tq := (forearms[0].global_basis.orthonormalized().inverse() * sup_b).get_rotation_quaternion()
		hands[0].basis = Basis(hr.get_rotation_quaternion().slerp(tq, smoothstep(0.0, 1.0, k))).scaled_local(hr.get_scale())
	else:
		_support_fist(gun, k)
	if _two_log and Engine.get_process_frames() % 60 == 0:
		var tf := torso.global_transform.affine_inverse()
		LogBatch.out("TWOHAND k %.2f  R elbow %s hand %s | L elbow %s hand %s | support %s | gun fwd %s" % [k,
			tf * forearms[1].global_position, tf * hands[1].global_position, tf * forearms[0].global_position,
			tf * hands[0].global_position, at, tf.basis * (-gun.global_basis.z.normalized())])


## A Destroyer on the guard. Physics supplies pressure, contact time and
## counter-thrust. The model eases the limbs back onto their normal targets.
var half_guard := 0.0  # two-handed support hand travelling onto the blade
var ram_load := 0.0
var ram_time := 0.0
var ram_drive := 0.0
var ram_shield := false
var _ram_w := 0.0
var _ram_burn := 0.0
var _ram_recoil := 0.0


## The sword's pose this frame (SwordMoves.target; a new move starts from the last pose) and the chest's
## turn for it (the head turned back: it keeps looking where it was). Returns the torso's new basis.
func _sword_frame(tb: Basis) -> Basis:
	var was_half := _sword_pose.has("half")
	_one_k = move_toward(_one_k, 1.0 if sword_one_hand and not sword2_held else 0.0, get_process_delta_time() * 2.5)
	var key := "%s|%d|%d" % [sword_act, sword_var, sword_seq]
	if key != _sword_key:
		_sword_key = key
		_sword_from = _sword_pose.duplicate() if not _sword_pose.is_empty() else SwordMoves.rest(self, tb)
		# (a cut keeps the aim it was let go at, while the camera swings back: SwordMoves "slash")
		_sword_lock = SwordMoves.aim_offset(self, tb) if sword_act == "slash" else Vector2.INF
	_sword_pose = MechV3.sword_reach(self, SwordMoves.target(self, tb))  # (in the arms' reach: the F-4's are short)
	if sword2_held:
		var key2 := "%s|%d|%d" % [sword2_act, sword2_var, sword2_seq]
		if key2 != _sword2_key:
			_sword2_key = key2
			_sword2_from = SwordMoves.mirror(_sword2_pose) if not _sword2_pose.is_empty() else SwordMoves.rest(self, tb)
		_sword2_pose = MechV3.sword_reach(self, SwordMoves.mirror(SwordMoves.spread(SwordMoves.target2(self, tb))), 0)
		if not (sword_act == "ground" and SwordGround.is_spin(sword_var)):  # (THE 360 SLASH: both blades keyed where they go, SwordGround.pose)
			_sword_pose = MechV3.sword_reach(self, SwordMoves.spread(_sword_pose))  # (the two swords held apart: the overheads clipped together; still in reach)
	else:
		_sword2_pose = {}
	var vis := SwordMoves.in_hand(self)
	var lo := float(_sword_pose.get("left", 1.0)) >= 0.85 and not sword_one_hand  # (the other hand on the grip too)
	# (NOE: the sword to the hand of the side it's held out on, the Developer 2026-10-16; on the legs, the right)
	var want_hand := 0 if (stance > 0.6 and sword_brace & SwordMoves.BRACE_LEFT) else (sword_from if (sword_act == "draw" or sword_act == "sheathe") else 1)
	if want_hand != sword_hand and sword_held and not sword_one_hand:
		MechV3.set_sword_hand(self, want_hand)
		_sword_vis_last = not vis  # (the hands' state redone below)
	var vis2 := sword2_in_hand()  # (the second sword's own draw and sheathe: drawn after the first, only the first's was watched and it stayed unseen)
	if vis != _sword_vis_last or vis2 != _sword2_vis_last or lo != _sword_left or not _sword_hs:  # (and the first frame two-handed: the hands set for it, the
		# left on the grip; a sword held from the start never changed either and the left hand stayed as it was, off the grip:
		# the Developer 2026-11-13, "audit each frame ... if both hands are meant to be on the sword, that they actually are")
		_sword_hs = true
		_sword_vis_last = vis
		_sword2_vis_last = vis2
		_sword_left = lo
		_hands_state()
	# The two weapons have already been mirrored and spread. Solve the X
	# here so the fingers stay on the grips throughout the impact.
	var two := not sword_one_hand and not sword2_held and sword_hand == 1
	var bracing := (two and half_guard > 0.0) or ((two or sword2_held) and _ram_w > 0.0 and not ram_shield)
	if bracing and sword_act in ["guard", "parry"]:
		_sword_pose = SwordMoves.ram_guard(self, _sword_pose, false)
		if sword2_held and not _sword2_pose.is_empty():
			_sword2_pose = SwordMoves.ram_guard(self, _sword2_pose, true)
	# Yield to a low blow at the elbows. Keep the cross down and let the
	# off-hand blade break away as soon as the counter starts.
	elif sword_kick > 0.0 and sword_act in ["guard", "parry"]:
		var give := Vector3(0.0, -0.16, 0.72) * sword_kick
		_sword_pose["f"] += give
		_sword_pose["pitch"] += 3.0 * sword_kick
		if sword2_held and sword2_act in ["guard", "parry"] and not _sword2_pose.is_empty():
			_sword2_pose["f"] += give
			_sword2_pose["pitch"] += 3.0 * sword_kick
	elif sword_kick > 0.0:  # (knocked back: up and in toward the body)
		_sword_pose["f"] = (_sword_pose["f"] as Vector3) + Vector3(0.0, 0.5, 0.9) * sword_kick
		_sword_pose["pitch"] = float(_sword_pose["pitch"]) + 14.0 * sword_kick
	# Older rigs have a separate pair of fists parented to the sword.
	if not TsfHands.has(self) and (was_half or _sword_pose.has("half")):
		var blade := sword_node()
		if blade != null:
			MechV3._place_fists(blade, sword_hand, float(_sword_pose.get("half", 0.0)))
	# (the body follows the sword that's moving: the second one's when it cuts and the first is at rest)
	var bp := _sword_pose
	if sword2_held and sword2_act != "" and sword_act == "" and not _sword2_pose.is_empty():
		bp = _sword2_pose
	var bk := 1.0 - smoothstep(0.0, 1.0, _sblock_w) if shield_fitted and sword_one_hand else 1.0  # (blocking with the shield: its stance, not the sword's twist / lean / crouch)
	var tw := deg_to_rad(float(bp.get("twist", 0.0))) * bk
	var ln := deg_to_rad(float(bp.get("lean", 0.0))) * bk
	_sword_crouch = float(bp.get("crouch", 0.0)) * bk
	if tw != 0.0 or ln != 0.0:
		torso.rotation.y += tw
		torso.rotation.x -= ln  # (- x: the chest over forward)
		head.rotation.y -= tw
		head.rotation.x += ln * 0.8  # (the eyes stay on what it's cutting)
		tb = hips.basis * torso.basis
	return tb


## A cut going through now (SwordMoves): the blade's trail shows.
func sword_cutting() -> bool:
	if not sword_two_hand and not cutscene_trails:
		return false
	if cutscene_trails and not sword_two_hand:
		return _cut_live(sword_act, sword_u)
	match sword_act:
		"slash":
			return sword_u >= SwordMoves.SLASH_HOLD + 0.04 and sword_u <= SwordMoves.SLASH_SETTLE
		"arc":
			return sword_u >= SwordMoves.ARC_IN * 0.6 and sword_u < 0.95
		"sweep":
			return sword_u >= SwordCqb.SWEEP_LIVE.x and sword_u <= SwordCqb.SWEEP_LIVE.y + 0.05
		"levi":  # (NOE's twin-blade spin, SwordCqb)
			return sword_u >= 0.08 and sword_u <= 0.92
		"drill", "saw":
			return SwordMoves.drill_stroke(sword_var, sword_u, sword2_held) != 0
		"flourish":  # (the trail only: it cuts nothing, SwordCqb._edge)
			return sword_u >= SwordMoves.FLOURISH_SPIN.x and sword_u <= SwordMoves.FLOURISH_SPIN.y
		"ground":  # (THE GROUND SWORD STYLE: the clip's live span)
			return SwordGround.live_now(self, sword_var, sword_u)
		"", "guard":
			return stance > 0.7 and throttle > 0.3  # (braced in NOE, under way)
	return false



## A one-handed cut going through (a cutscene's: cutscene_trails): the slash's stroke, the arc's sweep.
func _cut_live(act: String, u: float) -> bool:
	match act:
		"slash":
			return u >= SwordMoves.SLASH_HOLD + 0.04 and u <= SwordMoves.SLASH_SETTLE
		"arc":
			return u >= SwordMoves.ARC_IN * 0.6 and u < 0.95
		"sweep":
			return u >= SwordCqb.SWEEP_LIVE.x and u <= SwordCqb.SWEEP_LIVE.y + 0.05
		"plunge":
			return u > SwordCqb.PLUNGE_HOLD + 0.005 and u <= SwordCqb.PLUNGE_IN + 0.02
		"ground":
			return SwordGround.live_now(self, sword_var, u)
	return false


## (--pintlelog) What each pintle shows: gun drawn, stump drawn, spark lit.
func pintle_debug() -> String:
	var out := ""
	for i in pintle_parts.size():
		var st = _stump[i]
		out += "%s[gun %s stump %s spark %s] " % ["L" if i == 0 else "R", (pintle_parts[i]["gun"] as Node3D).is_visible_in_tree(),
			st != null and (st["node"] as Node3D).is_visible_in_tree(), st != null and (st["spark"] as Node3D).visible]
	return out + "debris %d" % _pdebris.size()


## The carrying arm's pose on or off (PodCarry, on every machine).
func set_carry(i: int, on: bool, pod: Node3D = null) -> void:
	_carry[i] = on
	_carry_busy = true
	var was: Node3D = _carry_pod[i] if is_instance_valid(_carry_pod[i]) else null
	_carry_pod[i] = pod if on else null
	if was != null and not on:
		was.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		was.reset_physics_interpolation()
	if pod != null and on:
		pod.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (placed per frame, from the arm as it's drawn)
	process_priority = 50 if on or _carry[1 - i] else 0  # (after everything that moves the machine or the pod this frame)
	if on:
		_carry_arm[i] = true
		var mir := Vector3(-1, 1, 1) if i == 1 else Vector3.ONE
		arm_ovr[i] = CARRY_PALM * mir
		arm_ovr_hint[i] = CARRY_HINT * mir


func _tick_carry(delta: float) -> void:
	var busy := false
	for i in 2:
		var want := 1.0 if _carry[i] else 0.0
		arm_ovr_w[i] = move_toward(arm_ovr_w[i], want, delta / CARRY_IN)
		busy = busy or arm_ovr_w[i] != want or _carry[i]
		if not _carry[i] and arm_ovr_w[i] <= 0.0:
			_carry_arm[i] = false
	_carry_busy = busy


func _seat_pods() -> void:
	for i in 2:
		var pod: Node3D = _carry_pod[i] if is_instance_valid(_carry_pod[i]) else null
		if pod != null:
			pod.global_transform = rider_xform(i) if pod.has_meta("rider") else carry_xform(i)


## Where a block carried in that hand sits (world), from the forearm as it's drawn this frame: its length along the fingers (its
## foot out past them), its belly on the palm, whatever the machine's leaning or doing.
func carry_xform(i: int) -> Transform3D:
	var f := forearms[i].get_global_transform_interpolated().orthonormalized()
	var inw := 1.0 if i == 0 else -1.0
	var palm_n := f.basis.x * inw
	var fingers := -f.basis.y
	var c := cos(CARRY_PITCH)
	var s := sin(CARRY_PITCH)
	var y := palm_n * c + fingers * s
	var z := fingers * c - palm_n * s
	var b := Basis(y.cross(z).normalized(), y.normalized(), z.normalized())
	var palm := f.origin + f.basis * (_grip + Vector3(CARRY_HAND.x * inw, CARRY_HAND.y, CARRY_HAND.z))
	return Transform3D(b, palm - b * CARRY_SEAT)


## Where a pilot sits in that hand (world): on the palm, upright, looking the way the machine faces.
func rider_xform(i: int) -> Transform3D:
	var f := forearms[i].get_global_transform_interpolated().orthonormalized()
	var inw := 1.0 if i == 0 else -1.0
	var palm := f.origin + f.basis * (_grip + Vector3(CARRY_HAND.x * inw, CARRY_HAND.y, CARRY_HAND.z))
	var fw := -global_transform.basis.z
	return Transform3D(Basis(Vector3.UP, atan2(-fw.x, -fw.z)), palm)


func carry_at(i: int) -> Vector3:
	return carry_xform(i).origin


## THE POD CARRY: both hands full: this hand lets its gun go. It falls and lies there (as a torn-off gun does); the hand's empty for good.
func drop_gun(i: int) -> void:
	if gun_dropped[i] or i >= rifles.size():
		return
	gun_dropped[i] = true
	var gun := MechV3._rifle_mesh(rifles[i])
	if gun != null and is_inside_tree():
		_throw_debris(gun, i, 90.0)
	holster_hand(i, true, false)


## A pintle round going out: recoil and a muzzle flash.
func fire_pintle(i: int, heat := GUN_HEAT_SHOT) -> void:
	# (the pylon guns of today's machines, V3's / the Kagerou's 87-P, the F-4's gun arms: MechV3.pose_t87 recoils and flashes
	# them; till 2026-11-11 every round stopped here on the old mast's empty cradle: no kick, no flash, no barrel heat)
	var guns: Array = style_state.get("v3_t87", [])
	var v3gun := i >= 0 and i < guns.size() and guns[i] != null
	if not v3gun and (i < 0 or i >= pintle_parts.size() or (pintle_parts[i] as Dictionary).get("empty", false)):
		return
	_pkick[i] = 1.0  # the barrel slams back to the full stroke on every round (no drift at any cadence)
	shots += 1
	_pkick_v[i] = 0.0
	_pflash[i] = 0.05
	_fire_stance = FIRE_STANCE_HOLD  # (the pylon guns too: the firing stance)
	if not v3gun:  # (the old mast's barrel shader)
		_pheat[i] = minf(_pheat[i] + PINTLE_HEAT_SHOT, 1.3)
		_psoot[i] = minf(_psoot[i] + PINTLE_SOOT_SHOT, 1.0)
	add_gun_heat(2 + i, heat)


## The barrels cool; each Type-87's glow sent on a change (0.02 steps) only.
func _tick_gun_heat(delta: float) -> void:
	var hot := false
	for k in 4:
		gun_heat[k] = maxf(gun_heat[k] - delta * GUN_HEAT_COOL, 0.0)
		hot = hot or gun_heat[k] > 0.0
		var hs := snappedf(gun_heat[k], 0.02)
		if hs != _gun_heat_sent[k]:
			var mi := heat_mesh(k)
			if mi != null:
				mi.set_instance_shader_parameter(&"barrel_heat", hs)
			_gun_heat_sent[k] = hs
	_gun_hot = hot


## Gun k's Type-87 mesh (the heat shader's), or null: a hand's rifle (0 / 1), a pylon's 87-P (2 / 3).
func heat_mesh(k: int) -> MeshInstance3D:
	var mi: MeshInstance3D = null
	if k < 2:
		mi = MechV3._rifle_mesh(rifles[k]) if k < rifles.size() else null
	else:
		var guns: Array = style_state.get("v3_t87", [])
		if k - 2 < guns.size() and guns[k - 2] != null:
			mi = (guns[k - 2] as Node3D).get_node_or_null("gun/t87mi") as MeshInstance3D
	return mi if mi != null and mi.material_override is ShaderMaterial else null
