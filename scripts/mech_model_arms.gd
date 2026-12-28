extends "res://scripts/mech_model_fx.gd"
## Part of mech_model.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 8: rifle reloads and mags, holsters and the free hand
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is mech_model.gd, which extends the top layer.



## The second sword's node (on the left hand), or null.
func sword2_node() -> Node3D:
	return rifles[0].get_node_or_null("sword2") as Node3D if not rifles.is_empty() else null


## The second sword in the hand now (past its draw's take / before its sheathe's let-go).
func sword2_in_hand() -> bool:
	if not sword2_held:
		return false
	if sword2_act == "draw":
		return sword2_u >= SwordMoves.DRAW_TAKE
	if sword2_act == "sheathe":
		return sword2_u < SwordMoves.SHEATHE_LET
	return true


## The sword's node (on the hand it's in), or null.
func sword_node() -> Node3D:
	if rifles.size() <= sword_hand:
		return null
	return rifles[sword_hand].get_node_or_null("sword") as Node3D


## The servo's eased travel (slow start, slow finish) for posing.
static func servo_ease(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## A spring toward target: w its stiffness, z its damping ratio (below 1 = a little overshoot).
static func _spring(x: Vector2, target: float, w: float, z: float, dt: float) -> Vector2:
	var v := x.y + (w * w * (target - x.x) - 2.0 * z * w * x.y) * dt
	return Vector2(x.x + v * dt, v)


## The telescoping barrel's stage (value, rate) toward 0 / 1: a quick mechanical throw that runs a
## little past the stop (~7%) and settles back; sliding in, it bottoms out hard (no bounce under 0).
## Substepped so a slow frame can't make the stiff spring blow up.
static func tele_step(x: Vector2, target: float, dt: float) -> Vector2:
	var n := ceili(dt / 0.008)
	var h := dt / n
	for j in n:
		x = _spring(x, target, 30.0, 0.65, h)
		if x.x < 0.0:
			x = Vector2(0.0, 0.0)
	return x


## The barrel's recoil damper: a round slams the barrel group back to the full stroke (x = 1: see
## fire_pintle, which sets it, so a fast cadence re-kicks it each round and never drifts); a stiff,
## well-damped recuperator spring runs it back into battery in ~0.2 s, a hair past and back.
static func recoil_step(x: Vector2, dt: float) -> Vector2:
	if x.x == 0.0 and x.y == 0.0:
		return x
	var n := ceili(dt / 0.008)
	var h := dt / n
	for j in n:
		x = _spring(x, 0.0, 24.0, 0.8, h)
	x.x = maxf(x.x, -0.04)
	if absf(x.x) < 0.002 and absf(x.y) < 0.02:
		return Vector2.ZERO
	return x


## A rig position on the given side (x mirrored).
static func _sx(v: Vector3, side: float) -> Vector3:
	return Vector3(side * v.x, v.y, v.z)


## A basis whose -Y runs along `dir` with `x` as its hinge axis (x must be square to dir).
static func _limb(dir: Vector3, x: Vector3) -> Basis:
	var y := -dir
	var z := x.cross(y).normalized()
	return Basis(y.cross(z), y, z)


## Arm i at the hip rack: [upper arm basis, forearm basis (in the arm's frame), rifle basis
## (model frame)]. Two-bone IK from the shoulder to just in front of the skirt hardpoint, the
## elbow out and back; the rifle hangs muzzle-down and forward, its magazine turned out to the rack.
func _reload_pose(i: int, tb: Basis) -> Array:
	var side := -1.0 if i == 0 else 1.0
	var sh := _sx(rig["arm"], side)  # the shoulder, torso frame
	var rtype := Livery.gun_of(livery, i)  # (this hand's own gun: list item 40)
	var roll := float(WeaponMeshes.info(rtype, "reload_roll", 0.0))
	var pitch := float(WeaponMeshes.info(rtype, "reload_pitch", -62.0))  # muzzle down; a top drum: up
	var rb := tb * Basis(Vector3.UP, -side * 0.25) * Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, side * (0.7 + roll))
	# The hip rack in the torso's frame (the torso leans on the hips; follow it). The candidates
	# (magazines further from the hand, a drum on top) bring the magazine itself to the rack's
	# front instead of the fist, as far as the arm reaches.
	var at := Vector3(side * 3.25 * _rack_k.x, -0.05 + _rack_k.y, -1.1 + _rack_k.z)
	if WeaponMeshes.has_hand(rtype):
		var off := hips.basis.inverse() * (rb * _rifle_mag[i])
		at = Vector3(side * 3.3 * _rack_k.x, -0.45 + _rack_k.y, -1.45 + _rack_k.z) - off.limit_length(2.2)
	var hand := torso.basis.inverse() * (at - torso.position)
	var a := (rig["elbow"] as Vector3).length()
	var b := _grip.length()
	var to := hand - sh
	var d := clampf(to.length(), 0.5, a + b - 0.01)
	var tn := to.normalized()
	var hint := Vector3(side * 0.55, 0.0, 1.0).normalized()  # the elbow goes out and back
	var perp := (hint - tn * hint.dot(tn)).normalized()
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var u := (tn * ca + perp * sqrt(1.0 - ca * ca)).normalized()
	var elbow := sh + u * a
	var g := (sh + tn * d - elbow).normalized()
	var x := u.cross(g)
	x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
	var ab := _limb(u, x)
	var fb := ab.transposed() * _limb(g, x)
	return [ab, fb, rb]


## Hanging on the units the arms ride a little wider (balance).
func up_hang() -> float:
	return 0.15 * (1.0 - _stance_eased) * _air * _jet


## Start the reload animation on arm i (0 left, 1 right) lasting dur seconds.
func start_reload(i: int, dur := 2.8) -> void:
	if i < 0 or i > 1:
		return
	_reload[i] = 0.0
	_reload_dur[i] = maxf(dur, 0.5)
	_show_mag(i, true)  # (a restarted reload: it drops again)


func reloading(i: int) -> bool:
	return _reload[clampi(i, 0, 1)] >= 0.0


## Spare magazines to show on side i's hip hardpoint.
func set_spares(i: int, n: int) -> void:
	_spares[i] = clampi(n, 0, RACK_SLOTS)
	var rack: Array = _rack[i]
	var bare := unarmed or is_v3(style)  # (unarmed: no spare magazines either; V3: no hip magazine rack, the Developer 2026-10-14)
	if not _rack_v2.is_empty():
		var rmi := rack[0] as MeshInstance3D
		rmi.mesh = _rack_v2[_spares[0] * (RACK_SLOTS + 1) + _spares[1]]
		rmi.visible = _spares[0] + _spares[1] > 0 and not bare
		return
	for k in rack.size():
		# The rearmost go first (the hand takes the one nearest the front).
		(rack[k] as Node3D).visible = k >= RACK_SLOTS - _spares[i] and not bare


## How far the reloading arm is swung down to the hip (0 aiming .. 1 at the rack) at reload
## progress t: down by 0.2, the swap at the hip, back up by 0.8, then the bolt is worked.
static func reload_weight(t: float) -> float:
	if t < 0.0:
		return 0.0
	return smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.62, 0.8, t))


func _tick_reload(delta: float) -> void:
	for i in 2:
		if _reload[i] < 0.0:
			continue
		var was := _reload[i]
		var t := was + delta / _reload_dur[i]
		if was < RELOAD_DROP and t >= RELOAD_DROP:
			_drop_mag(i)
			_show_mag(i, false)
		if was < RELOAD_SEAT and t >= RELOAD_SEAT:
			set_spares(i, _spares[i] - 1)  # taken off the rack and slammed in
			_show_mag(i, true)
			_rkick[i] = 0.6
		if was < RELOAD_COCK and t >= RELOAD_COCK:
			_rkick[i] = 0.8
		_reload[i] = t if t < 1.0 else -1.0
	# Empty magazines tumbling to the ground, lying there a while.
	# (Looked up rather than named, so -s preview tools without the autoloads still compile.)
	var o: Vector3 = get_node(^"/root/Game").origin if not _drops.is_empty() else Vector3.ZERO
	var terrain: Node = get_node(^"/root/Terrain") if not _drops.is_empty() else null
	for k in range(_drops.size() - 1, -1, -1):
		var d: Dictionary = _drops[k]
		var mi: MeshInstance3D = d["mi"]
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			mi.queue_free()
			_drops.remove_at(k)
			continue
		var v: Vector3 = d["vel"]
		if v == Vector3.ZERO:
			continue  # landed
		v.y -= 9.8 * 1.6 * delta  # a touch heavier than real: reads at mech scale
		var p := mi.position + v * delta
		var gy: float = terrain.height(p.x + o.x, p.z + o.z) - o.y + 0.25
		if p.y <= gy:
			p.y = gy
			v = Vector3.ZERO
			mi.basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5)  # on its side
		else:
			mi.basis = mi.basis * Basis((d["spin"] as Vector3).normalized(), (d["spin"] as Vector3).length() * delta)
		mi.position = p
		d["vel"] = v


## A baked-hand rifle's own magazine in (true) or out (false): a mesh swap, no extra draw.
func _show_mag(i: int, on: bool) -> void:
	if i < _rifle_mi.size():
		_rifle_mi[i].mesh = _held_mag[i][0 if on else 1]


## The empty magazine falls out from under rifle i.
func _drop_mag(i: int) -> void:
	if not is_inside_tree() or _mag_mats.is_empty() or not rifles[i].is_visible_in_tree():
		return
	var mi := _mag_mesh(_mag_mats[0], _mag_mats[1], i)
	mi.top_level = true  # left behind in the world, not carried with the mech
	add_child(mi)
	var at := rifles[i].global_transform * _rifle_mag[i]
	mi.global_transform = Transform3D(rifles[i].global_basis.orthonormalized(), at)
	var side := -1.0 if i == 0 else 1.0
	var vel := _vel + global_basis * Vector3(side * 2.5, -2.0, 0.5)
	_drops.append({"mi": mi, "vel": vel, "spin": Vector3(randf_range(2, 5), 0, side * randf_range(1, 3)), "life": 8.0})


## A magazine's paint with the props' surface detail (scripts/prop_detail.gd), cached per
## livery material (a copy: the livery's own are read for the merged parts' paint).
static func _mag_detail(m: Material) -> Material:
	if not (m is StandardMaterial3D) or (m as StandardMaterial3D).albedo_texture != null:
		return m
	if not _mag_mat_cache.has(m):
		_mag_mat_cache[m] = PropDetail.std((m as StandardMaterial3D).duplicate() as StandardMaterial3D, "metal", 0.6)
	return _mag_mat_cache[m]


## A spare rifle magazine: a box in the livery's trim colour with an accent band near the top,
## sized to the rifle type's (POINTS "mag_size": a drum or belt can is bigger).
func _mag_mesh(body: Material, band: Material, hand := 1) -> MeshInstance3D:
	var sz: Vector3 = WeaponMeshes.info(Livery.gun_of(livery, hand), "mag_size", Vector3(0.42, 0.95, 0.52))  # (hand's own gun's: list item 40)
	if not _mag_boxes.has(sz):
		var bx := BoxMesh.new()
		bx.size = sz
		var bd := BoxMesh.new()
		bd.size = Vector3(sz.x + 0.02, 0.13, sz.z + 0.02)
		_mag_boxes[sz] = [bx, bd]
	var mi := MeshInstance3D.new()
	mi.mesh = _mag_boxes[sz][0]
	mi.material_override = _mag_detail(body)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var b := MeshInstance3D.new()
	b.mesh = _mag_boxes[sz][1]
	b.material_override = _mag_detail(band)
	b.position = Vector3(0, sz.y * 0.5 - 0.17, 0)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(b)
	return mi


## Is the detailed model being posed (not the far silhouette, whose arms and guns stand still)?
func posed() -> bool:
	return not _far


func _pose_pintles(delta: float, body_deg: float) -> void:
	if bool(rig.get("no_pintles", false)):
		return
	var dt := clampf(delta, 0.0005, 0.05)
	var out := pintles_out and not fallen
	pintle_deploy = _servo(pintle_deploy, 1.0 if out else 0.0, PINTLE_TRAVEL, dt) if pintle_hold < 0.0 else Vector2(pintle_hold, 0.0)
	if pintle_deploy.y > 0.0:
		for i in _pkick.size():
			_pkick[i] = maxf(_pkick[i], 0.15)  # the lock: a short hard jolt, not a wobble
	var d := servo_ease(pintle_deploy.x)
	# The barrel runs out as the swing finishes (outer tube, then the inner one) and is in again
	# before the gun swings back (inner first). Past lod_mid it just sits at its end stop.
	var near := _cam_d2 < lod_mid * lod_mid
	var t1 := 1.0 if (out and d > 0.78) or (not out and _tel2.x > 0.35) else 0.0  # (stowing: the inner tube comes in first)
	var t2 := 1.0 if out and _tel1.x > 0.55 else 0.0
	if t1 != _t1_last:
		tele_cue = 1 if t1 > 0.0 else -1
		_t1_last = t1
	if near:
		_tel1 = tele_step(_tel1, t1, dt)
		_tel2 = tele_step(_tel2, t2, dt)
	else:
		_tel1 = Vector2(t1, 0.0)
		_tel2 = Vector2(t2, 0.0)
	var level := clampf(-body_deg, -10.0, 70.0)
	pyl_level = level * PYL_LEVEL_K  # (V3 / k89 gun pylons: the hinge tilts the deployed rail back level, MechV3.pose_pintle)
	var lost := ((broken >> 1) & 1) == 1
	if is_v3(style) and not style_state.get("pylon_manual", false):
		# (V3's own weapon pylons: up and over on the same servo, the Developer 2026-10-14: they stayed
		# stowed in the game while the deploy's sounds played; the grey room poses them itself)
		var spy := SwordMoves.pylon(self)  # (the sword's pylon (right) drawing / taking back the Type-79)
		var spy0 := SwordMoves.pylon_of(self, 0)  # (dual swords: the left's)
		var guns: Array = style_state.get("v3_t87", [])
		for i in (style_state.get("v3_pint", []) as Array).size():
			var ru := rack_up(i)  # (THE PYLON HOLSTER: the arm swinging the gun up over the shoulder to a hand, or down from it)
			var di := d if ru < 0.0 else MechV3.rack_deploy(self, i, d, ru)
			var key := Vector4(spy.x, spy.y, 0.12, d) if i == 1 and spy.x >= 0.0 else (Vector4(spy0.x, spy0.y, 0.12, d) if i == 0 and spy0.x >= 0.0 else Vector4(di, 0.0 if ru < 0.0 else 1.0 + ru, 0.3, d))
			var gun: bool = (i < guns.size() and guns[i] != null) or ru >= 0.0
			# (perf audit 2026-10-16: a pylon at rest, stowed with its gun cold, or the sword's, is left
			# as it was posed: the same values would only be written again, ~4 us a machine a frame)
			if key == _v3_pkey[i] and (not gun or (d <= 0.0 and _pkick[i] <= 0.0 and _pflash[i] <= 0.0)):
				if _v3_mkey[i] != key:  # (still: at its rest, drawn as one mesh)
					_v3_mkey[i] = key
					MechV3.pylon_merged(self, i, key)
				continue
			if _v3_mkey[i] != Vector4.INF:  # (moving: its pieces)
				_v3_mkey[i] = Vector4.INF
				MechV3.pylon_merged(self, i, Vector4.INF)
			_v3_pkey[i] = key
			if i == 1 and spy.x >= 0.0:
				# (the Type-79's pylon: only the sword's draw / sheathe move it, 5; T's deploy is the gun
				# pintles', the Developer 2026-10-15)
				MechV3.pose_pintle(self, i, spy.x, spy.y, 0.12)
			elif i == 0 and spy0.x >= 0.0:
				MechV3.pose_pintle(self, i, spy0.x, spy0.y, 0.12)
			else:
				# (a gun pylon folds first, then its plate runs forward: MechV3.gun_fold, the Developer 2026-10-18)
				MechV3.pose_pintle(self, i, MechV3.gun_fold(di) if gun else di)
			if style_state.has("v3_t87"):
				MechV3.pose_t87(self, i, di, dt, ru < 0.0, ru)  # (the Type-87 on it: tucked down the rail, laid on the aim)
				MechV3.pylon_deployed(self, i, d >= 1.0 and pyl_clamp[i] >= 1.0 and key.x == d and ru < 0.0 and pyl_slot_k[i] <= 0.0)  # (swung to a PINTLE AUTO layout: its pieces)  # (perf: fully out, one mesh to the carriage)
		if MechV3.PINTLE_CHECK:
			MechV3.pintle_check(self)  # (--pintlecheck: the joints against their ranges)
	elif is_v3(style):
		_v3_pkey = [Vector4.INF, Vector4.INF]  # (posed by hand (the grey room): posed afresh once it lets go)
		_v3_mkey = [Vector4.INF, Vector4.INF]
		MechV3.pylon_merged(self, 0, Vector4.INF)  # (and drawn as its pieces, which it poses)
		MechV3.pylon_merged(self, 1, Vector4.INF)
	for i in pintle_parts.size():
		var pp: Dictionary = pintle_parts[i]
		(pp["root"] as Node3D).visible = not lost and not no_pintles
		if no_pintles:
			# (the V3 / F-4's pylon guns are its own, not the old mast's: one torn off still goes from the model. The Developer's
			# playtest 2026-11-22, "pintle lost but its still there": this skip had kept MechV3.pylon_torn from ever running)
			var st := (pintle_state >> (2 * i)) & 3
			if style_state.has("v3_t87") and (st == 2) != (_pst[i] == 2):
				MechV3.pylon_torn(self, i, st == 2)
			_pst[i] = st
			continue  # (none drawn: the deploy servo above still runs, for whoever waits on it)
		if pp.get("empty", false) and style_state.has("v3_t87"):  # (the old mast's empty cradle: the pylon gun's kick and flash are MechV3.pose_t87's)
			pose_pintle(pp, d, level, 0.0, 1.0, Vector2(_tel1.x, _tel2.x))
			_pintle_aim(pp)
			_pintle_damage(i, pp, dt)
			continue
		if near:
			var r := recoil_step(Vector2(_pkick[i], _pkick_v[i]), dt)
			_pkick[i] = r.x
			_pkick_v[i] = r.y
		else:
			_pkick[i] = 0.0
			_pkick_v[i] = 0.0
		pose_pintle(pp, d, level, _pkick[i], 1.0, Vector2(_tel1.x, _tel2.x))
		_pintle_aim(pp)
		_pflash[i] = maxf(_pflash[i] - delta, 0.0)
		_pheat[i] = maxf(_pheat[i] - dt * PINTLE_HEAT_COOL, 0.0)
		_psoot[i] = maxf(_psoot[i] - dt * PINTLE_SOOT_FADE, 0.0)
		# Past lod_mid the barrel shows neither (the detail is gone there anyway): one zero sent.
		var fs := Vector2(snappedf(minf(_pheat[i], 1.0), 0.05), snappedf(_psoot[i], 0.05)) if near else Vector2.ZERO
		if fs != _pfire_sent[i]:
			_pfire_sent[i] = fs
			(pp["bar_mi"] as GeometryInstance3D).set_instance_shader_parameter(&"fire_state", fs)
			(pp["tele_mi"] as GeometryInstance3D).set_instance_shader_parameter(&"fire_state", fs)
		var fl: MeshInstance3D = pp["flash"]
		fl.visible = _pflash[i] > 0.0
		if fl.visible:
			fl.scale = Vector3.ONE * randf_range(2.4, 3.8)
		_pintle_damage(i, pp, dt)
	_alive_t += dt
	if not _pdebris.is_empty():
		_tick_pdebris(dt)


## One pintle's damage on the model: jammed off its line, or torn off with the stalk sparking.
func _pintle_damage(i: int, pp: Dictionary, dt: float) -> void:
	var st := (pintle_state >> (2 * i)) & 3
	if st != _pst[i]:
		if st == 2 and _alive_t > 1.0 and is_visible_in_tree() and not pp.get("empty", false):
			_drop_pintle(i, pp)
		(pp["gun"] as Node3D).visible = st != 2 and not pp.get("empty", false)
		if pp.has("cradle"):
			(pp["cradle"] as Node3D).visible = st != 2
		if style_state.has("v3_t87") and (st == 2) != (_pst[i] == 2):
			MechV3.pylon_torn(self, i, st == 2)  # (the V3 / F-4's gun is the pylon's, not the old mast's)
		if st == 2:
			_make_stump(i, pp)
		if _stump[i] != null:
			(_stump[i]["node"] as Node3D).visible = st == 2
			var au = _stump[i]["audio"]
			if au != null:
				if st == 2:
					au.play(randf() * 3.5)
				else:
					au.stop()
		_pst[i] = st
	if st == 1:
		# Seized off its line: where the pilot's fire control has it, else (other machines) a
		# droop and an outboard skew, shivering as the drive fights it.
		var off: Vector2 = pintle_off[i]
		if off == Vector2.ZERO:
			off = Vector2(-7.0, (-5.0 if i == 0 else 5.0) * 0.6) + Vector2(sin(_alive_t * 23.0 + i), sin(_alive_t * 17.0)) * 0.6
		var d := clampf(servo_ease(pintle_deploy.x), 0.0, 1.0)
		var yoke: Node3D = pp["yoke"]
		yoke.rotation.x += deg_to_rad(off.x) * d
		yoke.rotation.y = deg_to_rad(off.y) * d
	elif _stump[i] != null:
		# The stalk arcing: a blue-white flash every so often, sometimes a double.
		var s: Dictionary = _stump[i]
		_spk_t[i] -= dt
		_spk_on[i] -= dt
		if _spk_t[i] <= 0.0:
			_spk_on[i] = randf_range(0.04, 0.13)
			_spk_t[i] = _spk_on[i] + (randf_range(0.05, 0.25) if randf() < 0.35 else randf_range(0.3, 1.1))
			(s["spark"] as Node3D).scale = Vector3.ONE * randf_range(1.0, 2.4)
			(s["spark"] as Node3D).position = Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.35), -0.95)
			(s["spark2"] as Node3D).position = Vector3(randf_range(-0.5, 0.5), randf_range(-0.6, 0.2), -1.3)
			(s["spark2"] as Node3D).scale = Vector3.ONE * randf_range(0.6, 1.4)
		(s["spark"] as Node3D).visible = _spk_on[i] > 0.0
		(s["spark2"] as Node3D).visible = _spk_on[i] > 0.0 and fmod(_spk_t[i] * 31.0, 1.0) < 0.5


## What's left on the mount when the gun is torn off: the yoke's cheeks holding a charred stub
## of receiver, a torn plate edge and severed cables hanging out. Built the first time it's needed.
func _make_stump(i: int, pp: Dictionary) -> void:
	if _stump[i] != null:
		return
	if _stump_mesh == null:
		var ch := Color(0.07, 0.06, 0.055)
		var ed := Color(0.62, 0.58, 0.52)  # bright torn metal
		var cb := Color(0.04, 0.04, 0.045)
		var cu := Color(0.72, 0.42, 0.16)
		var X := Vector3.ZERO
		_stump_mesh = _pmesh([["b", Vector3(1.2, 1.1, 0.9), Vector3(0, 0, -0.25), Vector3(6, -4, 3), ch],  # the receiver's stub
			["b", Vector3(1.4, 0.18, 0.6), Vector3(0.1, 0.62, -0.45), Vector3(-25, 10, 8), ed],  # torn cover plate, bent up
			["b", Vector3(0.18, 0.9, 0.5), Vector3(-0.55, -0.1, -0.7), Vector3(0, 0, 22), ed],  # a ripped flange
			["b", Vector3(0.09, 0.09, 1.3), Vector3(0.25, -0.35, -1.05), Vector3(38, 8, 0), cb],  # severed cables, drooping
			["b", Vector3(0.08, 0.08, 1.0), Vector3(-0.2, -0.25, -0.95), Vector3(28, -12, 0), cb],
			["b", Vector3(0.07, 0.07, 0.8), Vector3(0.05, 0.1, -0.85), Vector3(12, 4, 0), cb],
			["b", Vector3(0.1, 0.1, 0.12), Vector3(0.25, -0.75, -1.55), X, cu],  # bare copper at the ends
			["b", Vector3(0.1, 0.1, 0.12), Vector3(-0.2, -0.5, -1.4), X, cu]], 1.0)
		_arc_mat = StandardMaterial3D.new()
		_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_arc_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_arc_mat.billboard_keep_scale = true
		_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_arc_mat.albedo_texture = BetaMeshes.soft_dot()
		_arc_mat.albedo_color = Color(1.6, 1.8, 2.2, 1.0)  # (over 1: a hot white-blue core even on a bright sky)
	var n := Node3D.new()
	(pp["yoke"] as Node3D).add_child(n)
	var mi := MeshInstance3D.new()
	mi.mesh = _stump_mesh
	mi.material_override = pintle_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var q := QuadMesh.new()
	var sp := MeshInstance3D.new()
	sp.mesh = q
	sp.material_override = _arc_mat
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.visible = false
	n.add_child(sp)
	var sp2 := MeshInstance3D.new()
	sp2.mesh = q
	sp2.material_override = _spark_mat if _spark_mat else _arc_mat
	sp2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp2.visible = false
	n.add_child(sp2)
	var au: AudioStreamPlayer3D = null
	if not quiet_stumps and ResourceLoader.exists("res://audio/sfx/spark_buzz_loop.wav"):
		au = AudioStreamPlayer3D.new()
		au.stream = load("res://audio/sfx/spark_buzz_loop.wav")
		au.unit_size = 6.0
		au.max_distance = 140.0
		au.volume_db = -6.0
		au.bus = "World"
		au.position = Vector3(0, 0, -1.0)
		n.add_child(au)
	_stump[i] = {"node": n, "spark": sp, "spark2": sp2, "audio": au}
	_spk_t[i] = 0.0


## The torn-off gun falls away and lies where it lands (a while, then it's cleared).
func _drop_pintle(i: int, pp: Dictionary) -> void:
	_throw_debris(pp["gun"], i, 45.0)


func _throw_debris(gun: Node3D, i: int, life: float) -> void:
	var copy := gun.duplicate() as Node3D
	for c in copy.get_children():  # (no muzzle flash on the wreck)
		for cc in c.get_children():
			if cc is MeshInstance3D and (cc as MeshInstance3D).material_override == _spark_mat:
				cc.queue_free()
	copy.top_level = true
	add_child(copy)
	copy.global_transform = gun.global_transform
	copy.visible = true
	var side := -1.0 if i == 0 else 1.0
	var o: Vector3 = get_node(^"/root/Game").origin
	var vel := _vel + global_basis * Vector3(side * randf_range(4.0, 8.0), randf_range(4.0, 7.0), randf_range(1.0, 4.0))
	_pdebris.append({"node": copy, "abs": copy.global_position + o, "vel": vel, "scale": copy.global_basis.get_scale(),
		"spin": Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-5, 5)), "life": life})
	while _pdebris.size() > 4:
		(_pdebris[0]["node"] as Node).queue_free()
		_pdebris.remove_at(0)


func _tick_pdebris(dt: float) -> void:
	var o: Vector3 = get_node(^"/root/Game").origin
	var terrain: Node = get_node(^"/root/Terrain")
	for k in range(_pdebris.size() - 1, -1, -1):
		var d: Dictionary = _pdebris[k]
		var nd: Node3D = d["node"]
		d["life"] = float(d["life"]) - dt
		if float(d["life"]) <= 0.0:
			nd.queue_free()
			_pdebris.remove_at(k)
			continue
		var v: Vector3 = d["vel"]
		var p: Vector3 = d["abs"]
		if v != Vector3.ZERO:
			v.y -= 9.8 * 1.6 * dt
			p += v * dt
			var gy: float = terrain.height(p.x, p.z) + 0.6
			if p.y <= gy:
				p.y = gy
				v = Vector3.ZERO
				nd.basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5 * (1.0 if randf() < 0.5 else -1.0)) * Basis.from_scale(d["scale"])  # on its side
			else:
				var sp: Vector3 = d["spin"]
				nd.basis = (nd.basis.orthonormalized() * Basis(sp.normalized(), sp.length() * dt)).orthonormalized() * Basis.from_scale(d["scale"])  # (its own size: a hand's rifle is drawn at 0.62, a sword at 1.4)
			d["vel"] = v
			d["abs"] = p
		nd.position = p - o


## A round's heat into gun k's barrel (gun_heat: 0 / 1 the hands, 2 / 3 the pylons).
func add_gun_heat(k: int, amt: float) -> void:
	gun_heat[k] = minf(gun_heat[k] + amt, 1.0)
	_gun_hot = true


## Deployed, the pintle lays on the aim (aim: pitch and yaw off the hull, as the rifles): the yoke
## turns on the mast and elevates on its trunnions so the barrel runs along it, whatever the body's
## lean (the NOE glide). Folding, it eases back to the plain level-forward pose.
func _pintle_aim(pp: Dictionary) -> void:
	var dk := clampf(servo_ease(pintle_deploy.x), 0.0, 1.0)
	var yoke: Node3D = pp["yoke"]
	if dk <= 0.0:
		yoke.rotation.y = 0.0
		return
	var want := global_basis.orthonormalized() * lean_comp.inverse() * (Basis(Vector3.UP, _aim_y.x) * Basis(Vector3.RIGHT, _aim_p.x) * Vector3.FORWARD)
	var l := ((pp["mast"] as Node3D).global_basis.orthonormalized().inverse() * want).normalized()
	yoke.rotation.x = lerpf(yoke.rotation.x, asin(clampf(l.y, -1.0, 1.0)), dk)
	yoke.rotation.y = atan2(-l.x, -l.z) * dk


static func _bare_hand_tilt() -> float:
	if is_nan(_bht):
		_bht = BARE_HAND_TILT
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--barehandtilt="):
				_bht = float(a.substr(15))
	return _bht


## The bare hand's own turn on its wrist at rest (arm 0 left, 1 right): BARE_HAND_TILT. Whatever turns the wrist turns it from this.
static func hand_rest(i: int) -> Basis:
	return Basis(Vector3.BACK, (-1.0 if i == 0 else 1.0) * deg_to_rad(_bare_hand_tilt()))


func _build_bare_hand(fore: Node3D, side: float, fr: Material, lo: Material) -> void:
	var hn := _node(fore, _grip)
	hn.basis = hand_rest(0 if side < 0.0 else 1)  # (in line with the forearm: BARE_HAND_TILT)
	var inw := -side  # toward the body: the palm's side
	_box(hn, Vector3(0.46, 0.95, 1.0), Vector3(0, 0.05, 0), fr)  # palm
	_box(hn, Vector3(0.2, 0.72, 0.92), Vector3(-inw * 0.3, 0.08, 0), lo)  # the back of the hand's plate
	for j in 4:
		var z := -0.36 + j * 0.24
		_box(hn, Vector3(0.38, 0.5, 0.2), Vector3(inw * 0.02, -0.62, z), fr)  # finger
		_box(hn, Vector3(0.32, 0.42, 0.18), Vector3(inw * 0.16, -0.98, z), fr, Vector3(0, 0, inw * deg_to_rad(28.0)))  # its tip, curled in
	_box(hn, Vector3(0.3, 0.62, 0.3), Vector3(inw * 0.18, -0.3, -0.62), fr, Vector3(deg_to_rad(-22.0), 0, inw * deg_to_rad(18.0)))  # thumb
	hn.visible = false
	hands.append(hn)
	_no_sil.append(hn)


## Carry nothing (the Grey Room; later anything unarmed): the arm guns hidden, the bare hands shown,
## the spare magazines off the hip racks, the arms hanging and swinging with the walk instead of
## laying on the aim (_pose_arms).
func set_unarmed(on: bool) -> void:
	_bare_hands = on
	_hands_state()


## What each hand shows: its rifle, the bare hand, the sword (in hand, or on its pylon), and the rifles
## on the hips, from holstered (as of this moment of a holster move), set_unarmed and the sword's move.
func _hands_state() -> void:
	var sword_vis := sword_held and SwordMoves.in_hand(self)
	for i in rifles.size():
		var away := _bare_hands or holster_shown(i) or (i == shield_side and (shield_fitted or shield_gone)) or (hand_sword & (1 << i)) != 0  # (the shield's hand: on its grip, no rifle; a hand-carried sword's: no rifle at all)
		var rn := rifles[i]
		var sword_side := (sword_held and (i == sword_hand or (sword_two_hand and not sword_one_hand))) or (i == 0 and sword2_held)
		# (a hand on the sword: its fist on the grip (MechV3.sword_fist) once the sword's in the hand and,
		# the left, once it's come to the grip; else the bare hand. Never the rifle's hand on the sword.)
		var fist_on := sword_side and ((sword_vis and (i == sword_hand or _sword_left)) or (i == 0 and sword2_in_hand()))
		var knife_on := i == knife_hand  # (the Type-65 in that fist: CqbKnife)
		var bare := ((away and not sword_side) or (sword_side and not fist_on)) and not knife_on
		rn.visible = not bare or (i == sword_hand and sword_vis) or (i == 0 and sword2_in_hand())
		var gun := MechV3._rifle_mesh(rn)
		if gun:
			gun.visible = not away and not sword_side and not knife_on
		for c in rn.get_children():  # (the rifle's hand: the fingers merged on the node)
			if c is MeshInstance3D and c != gun and not (c.name in ["sword", "sword2", "knife", "knife_fist"]):
				(c as MeshInstance3D).visible = not sword_side and not knife_on
		if i < hands.size():
			hands[i].visible = bare and not (i == shield_side and shield_fitted and not TsfHands.has(self))  # (the shield's hand: its fist round the handle, MechV3; a finger hand stays on its wrist)
		if i < _holster_mi.size():
			(_holster_mi[i] as Node3D).visible = holster_shown(i) and not gun_dropped[i] and holster_to[i] < 0 and not _bare_hands and (hand_sword & (1 << i)) == 0 				and not (i == shield_side and (shield_fitted or shield_gone))  # (a hand-carried sword's hand, or the shield's, has no rifle to hang there)
		if i == 0 and gun_two_hand and i < _holster_mi.size():
			(_holster_mi[0] as Node3D).visible = false  # (no left gun on the hip either)
		if i < 2:
			_arm_free[i] = away and not (sword_two_hand and not (sword_one_hand and i == 0))
	var sw := sword_node()
	if sw:
		sw.visible = sword_vis
		# (the holding hand's fist always; the other's when it's on the grip too)
		var held_f := sw.get_node_or_null("fist_r" if sword_hand == 1 else "fist_l") as Node3D
		var other_f := sw.get_node_or_null("fist_l" if sword_hand == 1 else "fist_r") as Node3D
		if held_f:
			held_f.visible = true
		if other_f:
			other_f.visible = sword_two_hand and _sword_left and not sword_one_hand
	var s2 := sword2_node()
	if s2:
		s2.visible = sword2_in_hand()
		var s2_pommel := s2.get_node_or_null("fist_r") as Node3D  # (the left's sword is one-handed: no second fist by its pommel - the Developer 2026-11-07 "another fist visible on it at the bottom")
		if s2_pommel:
			s2_pommel.visible = false
	# (each pylon's sword shown while it's not in a hand: the right's the first sword's unless that came off
	# the left (LMB+5); the left's the second sword's, or the first's when it came off the left)
	var ps = style_state.get("pylon_sword")
	if ps != null:
		(ps as Node3D).visible = hand_sword != 0 or not (sword_vis and (sword_from == 1 or style_state.get("pylon_sword2") == null))  # (one sword, drawn into the left (a shield on the right): it came off this pylon; hand-carried ones never did)
	var ps2 = style_state.get("pylon_sword2")
	if ps2 != null:
		(ps2 as Node3D).visible = hand_sword != 0 or not ((sword_vis and sword_from == 0) or sword2_in_hand())
	unarmed = _arm_free[0] and _arm_free[1]
	for i in _rack.size():
		set_spares(i, _spares[i])  # (the spare magazines on the hip racks go too)


## The rifles drawn as on the hips now: holstered, but mid-move as the swap has (or hasn't) happened.
func holster_shown(i: int) -> bool:
	var t: float = _holster[i]
	if t < 0.0:
		return holster_arm[i]
	return holster_arm[i] == (t >= _swap_at(i))


## Where arm i's holster move changes the gun over: the hip's HOLSTER_SWAP, or a pylon's the sword's (SwordMoves.pylon_swap_u).
func _swap_at(i: int) -> float:
	return SwordMoves.pylon_swap_u(not _rack_on[i]) if holster_to[i] >= 0 else HOLSTER_SWAP


## Put both rifles on the hips (on) or take them back in hand; animate: the arms carry them there.
func holster(on: bool, animate := true) -> void:
	for i in 2:
		holster_hand(i, on, animate)


## Arm i's rifle to its hip holster (on) or back in hand.
func holster_hand(i: int, on: bool, animate := true) -> void:
	_build_holsters()
	if holster_to[i] >= 0:
		return  # (a rack to / from a pylon running: rack_hand's, it ends as it began)
	if i == 0 and gun_two_hand or gun_dropped[i]:
		on = true  # (no left gun to draw; or it's lying on the ground)
		animate = false
	if on == holster_arm[i] and _holster[i] < 0.0:
		_hands_state()
		return
	holster_arm[i] = on
	_holster[i] = 0.0 if animate else -1.0
	_hands_state()


## THE PYLON HOLSTER (the Developer 2026-11-16): arm i's rifle up onto pylon j (to_pylon), or pylon j's gun down into the empty hand i.
## Over the shoulder, as the pylon sword's draw / sheathe (the Developer 2026-11-16): the pylon arm swings the gun up over the shoulder
## (rack_up, MechV3.rack_deploy), the hand takes it there and brings it forward into the aim, or lifts it up there for the clamps
## (_holster_pose: SwordMoves.pylon_leg's keys round the gun); the gun changes over at SwordMoves.pylon_swap_u (MechV3.pylon_swap: shown on
## the pylon / in the hand); racked, the hand's empty for good (gun_dropped) till it takes a gun again. animate false: at once (a
## remote machine catching up). Weapons.rack / take do the rounds; this is the picture.
func rack_hand(i: int, j: int, to_pylon: bool, animate := true) -> void:
	_build_holsters()
	if holster_to[i] >= 0:
		_rack_done(i)  # (one still running: finished first)
	holster_to[i] = j
	_rack_on[i] = to_pylon
	gun_dropped[i] = to_pylon
	if not to_pylon and i == shield_side and shield_gone and not shield_fitted:
		# (a lost shield's empty hand taking a pylon's Type 87: it's a rifle hand now. shield_gone kept it "away" in _hands_state,
		# so the gun fired but was never drawn, seat or outside: the Developer's playtest 2026-11-28 #4/#5, "STILL doesnt work, no gun visible")
		shield_gone = false
	holster_arm[i] = to_pylon
	_holster[i] = 0.0 if animate else -1.0
	if not animate:
		_rack_done(i)
	_hands_state()


func _rack_swap(i: int) -> void:
	if holster_to[i] >= 0:
		MechV3.pylon_swap(self, holster_to[i], _rack_on[i])


func _rack_done(i: int) -> void:
	if holster_to[i] < 0:
		return
	if (_rack_on[i] and MechV3.pylon_can_take(self, holster_to[i])) or (not _rack_on[i] and MechV3.pylon_can_give(self, holster_to[i])):
		_rack_swap(i)  # (the swap not yet made: made now)
	holster_to[i] = -1


## Is a holster move running.
func holstering() -> bool:
	return _holster[0] >= 0.0 or _holster[1] >= 0.0


func _build_holsters() -> void:
	if not _holster_mi.is_empty() or rifles.size() < 2:
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var n := _node(hips, Vector3(side * HOLSTER_AT.x, HOLSTER_AT.y, HOLSTER_AT.z))
		n.basis = _holster_basis(side)
		var gun := MechV3._rifle_mesh(rifles[i])
		if gun:
			var copy := gun.duplicate() as MeshInstance3D
			copy.visible = true
			n.add_child(copy)
		n.visible = false
		_holster_mi.append(n)


func _holster_basis(side: float) -> Basis:
	return Basis(Vector3.UP, -side * 0.12) * Basis(Vector3.RIGHT, deg_to_rad(HOLSTER_PITCH))


## 0..1..0 over a holster move: the arm down at the holster around the swap (a pylon's: RACK_W, by the sword's legs).
func _holster_weight(i: int) -> float:
	var t: float = _holster[i]
	if t < 0.0:
		return 0.0
	if holster_to[i] >= 0:
		var lg := SwordMoves.pylon_leg(not _rack_on[i], t)
		return lerpf(RACK_W[lg[0]], RACK_W[lg[1]], lg[2])
	return smoothstep(0.0, HOLSTER_SWAP, t) * (1.0 - smoothstep(HOLSTER_SWAP + 0.06, 1.0, t))


## THE PYLON HOLSTER's arm on the sword's keys (SwordMoves.pylon_leg: from, REACH, TAKE, PULL, OVER, rest, FREE): how far it's
## off the aim onto them (from, the guard and FREE are the aim itself; OVER part way, the gun coming down out of the pull).
const RACK_W := [0.0, 1.0, 1.0, 1.0, 0.45, 0.0, 0.0]


## Pylon i swung up over the shoulder by a holster move to / from it (0..1, the sword's beats: SwordMoves.pylon_up), -1 none.
func rack_up(i: int) -> float:
	for k in 2:
		if holster_to[k] == i and _holster[k] >= 0.0:
			return SwordMoves.pylon_up(not _rack_on[k], _holster[k])
	return -1.0


## Arm i at its hip holster: [upper arm, forearm (arm frame), rifle node basis (model frame)]. Racking (holster_to): up at the pylon.
func _holster_pose(i: int, tb: Basis) -> Array:
	var side := -1.0 if i == 0 else 1.0
	var pms: Array = style_state.get("v3_pint", [])
	# (the gun up on its pylon arm: the hand's place on it (torso frame) and its lie (the model's); none: the hip's, as ever)
	var g: Dictionary = MechV3.rack_grip(self, holster_to[i], i) if holster_to[i] >= 0 and holster_to[i] < pms.size() else {}
	if not g.is_empty():
		# (the sword's own keys round the hilt, moved onto the gun's grip: up round the head (REACH), onto it (TAKE), pulled forward
		# off the clamps (PULL); mirrored for the left hand, the sword's being the right's)
		var mx := Vector3(side, 1.0, 1.0)
		var tk: Vector3 = SwordMoves.TAKE["f"]
		var ga: Vector3 = g["at"]
		var ks := [ga, ga + (SwordMoves.REACH["f"] - tk) * mx, ga, ga + (SwordMoves.PULL["f"] - tk) * mx]
		ks.append(ks[3])  # (OVER: from the pull, back down toward the aim (RACK_W))
		ks.append(ks[3])
		ks.append(ks[1])  # (FREE: off round the head and down)
		var lg := SwordMoves.pylon_leg(not _rack_on[i], _holster[i])
		var rh: Vector3 = (ks[lg[0]] as Vector3).lerp(ks[lg[1]], lg[2])
		var rik := arm_ik(i, rh, Vector3(side * 0.9, 0.5, 0.3))
		# (the gun turned onto its lie on the pylon as the pylon comes up with it: the hand's one and the pylon's the same gun at the
		# hand-over; carried as aimed till then, not swung about with the pylon arm's own turns)
		var lie := Basis(tb.orthonormalized().get_rotation_quaternion().slerp((g["b"] as Basis).get_rotation_quaternion(), smoothstep(0.75, 1.0, rack_up(holster_to[i]))))
		return [rik[0], rik[1], lie]
	var at := Vector3(side * HOLSTER_AT.x, HOLSTER_AT.y, HOLSTER_AT.z)
	var hand := torso.transform.affine_inverse() * at  # (hips frame -> torso frame)
	var ik := arm_ik(i, hand, Vector3(side * 0.6, 0.0, 1.0))
	return [ik[0], ik[1], hips.basis * _holster_basis(side)]


static func _sblock_hand() -> Vector3:
	if _sbh_test == Vector3.INF:
		_sbh_test = SHIELD_BLOCK_HAND
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--sblockhand="):  # (x,y,z[,hint x,y,z])
				var v := a.substr(13).split(",")
				_sbh_test = Vector3(float(v[0]), float(v[1]), float(v[2]))
				if v.size() >= 6:
					_sbh_hint = Vector3(float(v[3]), float(v[4]), float(v[5]))
	return _sbh_test




## The fitted shield's block lift (Equipment "shields" "block_lift").
func _shield_lift() -> float:
	return float(Equipment.shield(MechV3.shield_kind(livery)).get("block_lift", 0.0))  # (the registry's: the Jian's 1.4)


## The torso's basis in the machine's own frame (up its parents).
func _torso_b() -> Basis:
	var tob := Basis.IDENTITY
	var tn: Node3D = torso
	while tn != null and tn != self:
		tob = tn.basis.orthonormalized() * tob
		tn = tn.get_parent() as Node3D
	return tob


## The shield turned on its grip, k of the way from as mounted: upright, the right way up (the Developer 2026-11-12: "the shield
## is upside down"), carried as SHIELD_CARRY_BASIS, blocking its face SHIELD_BLOCK_YAW out (sw between). fb: the
## forearm's basis in the torso's frame; tob: the torso's in the machine's.
func _shield_set(fb: Basis, tob: Basis, sw: float, k: float) -> void:
	var sh: Node3D = style_state.get("v3_shield")
	if sh == null:
		return
	var m0 := MechV3.shield_mount(shield_side)
	var b0 := m0.basis
	var g0: Vector3 = m0.origin + b0 * SHIELD_GRIP
	_shield_k = k
	if k <= 0.001:
		sh.transform = m0
		return
	var sd := 1.0 if shield_side == 0 else -1.0
	var cb := SHIELD_CARRY_BASIS.orthonormalized()
	if shield_side == 1:  # (the right arm: mirrored)
		var mx := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
		cb = mx * cb * mx
	var tq := cb.get_rotation_quaternion().slerp(_shield_aim(tob, SHIELD_BLOCK_YAW * sd), sw)
	var q1 := (fb.orthonormalized().inverse() * Basis(tq)).get_rotation_quaternion()
	var bl := Basis(b0.get_rotation_quaternion().slerp(q1, k)).scaled_local(b0.get_scale())
	sh.transform = Transform3D(bl, g0 - bl * SHIELD_GRIP)


## The shield's basis in the torso's frame: its length plumb (+y down), its face (-z) yaw degrees off the machine's front.
static func _shield_aim(tob: Basis, yaw: float) -> Quaternion:
	var zt := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(yaw))
	return (tob.inverse() * Basis(Vector3.DOWN.cross(zt), Vector3.DOWN, zt)).get_rotation_quaternion()


func arm_ik(i: int, hand: Vector3, hint: Vector3) -> Array:
	var side := -1.0 if i == 0 else 1.0
	var sh := _sx(rig["arm"], side)
	var a := (rig["elbow"] as Vector3).length()
	var b := _grip.length()
	var to := hand - sh
	var d := clampf(to.length(), 0.5, a + b - 0.01)
	var tn := to.normalized()
	var hn := hint.normalized()
	var perp := hn - tn * hn.dot(tn)
	perp = perp.normalized() if perp.length_squared() > 0.0001 else Vector3(side, 0, 0)
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var u := (tn * ca + perp * sqrt(1.0 - ca * ca)).normalized()
	var g := (sh + tn * d - (sh + u * a)).normalized()
	var x := u.cross(g)
	x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
	var ab := _limb(u, x)
	return [ab, ab.transposed() * _limb(g, x)]


func _tick_holster(delta: float) -> void:
	var was := [holster_shown(0), holster_shown(1)]
	for i in 2:
		if _holster[i] >= 0.0:
			var t0: float = _holster[i]
			_holster[i] += delta / (RACK_LEN if holster_to[i] >= 0 else HOLSTER_LEN)
			if holster_to[i] >= 0 and t0 < _swap_at(i) and _holster[i] >= _swap_at(i):
				_rack_swap(i)  # (the gun changes over: on the pylon, or in the hand)
			if _holster[i] >= 1.0:
				_holster[i] = -1.0
				_rack_done(i)
	if holster_shown(0) != was[0] or holster_shown(1) != was[1] or not holstering():
		_hands_state()


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	_items[n] = []
	return n
