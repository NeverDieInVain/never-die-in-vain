extends "res://scripts/swarm_state.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 7: MultiMesh chunks, the 32 m grid, placing/hiding, chunk LOD, crowd LOD and zoom; pure Destroyer gait/hash statics
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.



static func _vh(id: int, s: float) -> float:
	return _hash01(float(id) * 0.7071067 + s)


## Its trait code (0..511) from its id.
static func _traits(id: int, k: String) -> int:
	var tv := _vtest_args()
	var mat := mini(int(_vh(id, 1.37) * 8.0), 7) if not tv.has("mat") else int(tv["mat"])
	var dmg := _vh(id, 2.93) < float(tv.get("dmg", VQ_DAMAGED))
	var limb := dmg and (k == "tank" or k == "grappler") and _vh(id, 4.11) < VQ_LIMB
	var side := _vh(id, 5.71) < 0.5
	var r := _vh(id, 7.31)
	var env := 0
	var acc := 0.0
	var tot := 0.0
	for w in env_weights:
		tot += float(w)
	for i in env_weights.size():
		acc += float(env_weights[i]) / maxf(tot, 1e-5)
		if r < acc:
			env = i
			break
	if tv.has("env") and int(tv["env"]) >= 0:
		env = int(tv["env"])
	return mat | (int(dmg) << 3) | (int(limb) << 4) | (int(side) << 5) | (env << 6)


static func _vtest_args() -> Dictionary:
	if not _vtest_read:
		_vtest_read = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--beta-env="):
				_vtest["env"] = ENV_NAMES.find(a.substr(11))
			elif a.begins_with("--beta-damaged="):
				_vtest["dmg"] = float(a.substr(15))
			elif a.begins_with("--beta-mat="):
				_vtest["mat"] = int(a.substr(11))
	return _vtest


## (THE GLIDE: a creature put somewhere - broken off, woken, let go, back in its mass - starts from there.)
func _glide_reset(id: int) -> void:
	if id * 2 + 1 < _gv.size():
		_gv[id * 2] = 0.0
		_gv[id * 2 + 1] = 0.0
		_ga[id * 2] = 0.0
		_ga[id * 2 + 1] = 0.0


## A BETA's speed written (stage 2: _v; _vhas, "it has charged", is the old c.has("v")).
func _vset(c: Dictionary, v: float) -> void:
	var id: int = c["id"]
	_v[id] = v
	_vhas[id] = 1


## A creature's chunk rectangle into the arrays (after _new_chunk / _migrate set its slot: _mmv / _idx are the slot itself now).
func _soa_slot(c: Dictionary) -> void:
	var id: int = c["id"]
	if id >= _idx.size():
		return
	var r: Rect2 = (_chv[c["id"]] as Dictionary)["rect"]
	var o := id * 4
	_rc[o] = r.position.x
	_rc[o + 1] = r.position.y
	_rc[o + 2] = r.position.x + r.size.x
	_rc[o + 3] = r.position.y + r.size.y


func _d_gait(c: Dictionary, v: float, yaw := NAN, dt := 0.0) -> void:
	var q := int(roundf(v)) if v >= 1.0 else 0  # (under 1 m/s it stands: pressed against another, its stride isn't left ticking over in place)
	var mx := float(c.get("dmx", 0.0))
	var nmx := mx
	if dt > 0.0 and not is_nan(yaw):
		if c.has("pyw"):
			var ra := clampf((v - float(c["pv"])) / dt, -24.0, 30.0)
			var rt := clampf(angle_difference(float(c["pyw"]), yaw) / dt, -0.55, 0.55)
			c["dac"] = lerpf(float(c.get("dac", 0.0)), ra, minf(1.0, dt * 6.0))
			c["dtr"] = lerpf(float(c.get("dtr", 0.0)), rt, minf(1.0, dt * 5.0))
		c["pv"] = v
		c["pyw"] = yaw
		var ai := clampi(roundi(float(c.get("dac", 0.0)) / D_MX_A) + D_MX_A0, 0, 127)
		var ti := clampi(roundi(rad_to_deg(float(c.get("dtr", 0.0)))) + D_MX_T0, 0, 63)
		var hi := int(c.get("dfh", 0))
		if hi > 0 and fposmod(_bt - float(c["dft"]), BT_WRAP) > (D_STAGGER_T if hi > 255 else D_FLINCH_T):
			hi = 0
			c.erase("dfh")
		var old := int(-mx - 1.0 + 0.5) if mx < -0.5 else D_MX_A0 + 128 * D_MX_T0
		var oa := old % 128
		var ot := (old / 128) % 64
		var oh := old / 8192  # (> 255: a stagger)
		var held := fposmod(_bt - float(c.get("dmt", -9.0)), BT_WRAP) > D_MX_HOLD
		if hi != oh or absi(ai - oa) >= 2 or absi(ti - ot) >= 2 or ((ai != oa or ti != ot) and (held or q != int(c.get("gq", -2)))):
			nmx = -1.0 - float(ai + 128 * ti + 8192 * hi)
	if q == int(c.get("gq", -2)) and nmx == mx:
		return
	if nmx != mx:
		c["dmx"] = nmx
		c["dmt"] = _bt
	if q != int(c.get("gq", -2)):
		var t := fmod(Time.get_ticks_usec() / 1000000.0, 3600.0)  # (the shader's TIME rolls over hourly)
		var old := int(c.get("gq", -2))
		var off: float = c.get("goff", _hash01(float(_ph[c["id"]])) * TAU)
		if old > 0:
			off += t * _stride_rate(float(old))
		if q > 0:
			off -= t * _stride_rate(float(q))
		off = fposmod(off, TAU)
		c["gq"] = q
		c["goff"] = off
		_gz[c["id"]] = float(q) * 8.0 + off if q > 0 else -1.0
	_set_lift(c, _lift[c["id"]])


func _d_standing(c: Dictionary) -> bool:
	if (_vhas[c["id"]] != 0):
		return true  # (it's been charging, and has come to a stop)
	var b: Dictionary = blobs[bblob(c)]
	return b.get("engaged", false) or (b["vel"] as Vector3).length() < 1.0


func _d_wind(c: Dictionary) -> void:
	_dwu[c["id"]] = D_WIND_T
	_fx[c["id"]] |= X_DWU
	c["gq"] = 0  # (_d_gait leaves z alone while it stands)
	_gz[c["id"]] = -2.0 - _bt
	_set_lift(c, 0.0)
	if _dlog:
		LogBatch.out("DWINDUP #%d %.2f s" % [c["id"], D_WIND_T])
	if authority and Net.online():
		Net.send_beta_swing(int(c["id"]), D_WIND_CODE)


## A Destroyer hit where it hurts (flank, rear, legs): the shader's flinch (_d_gait writes it); the
## 120 mm anywhere (big): a stagger, its legs buckling under it (h + 255). A stagger isn't cut short
## by a lesser hit.
func _d_flinch(c: Dictionary, big := false) -> void:
	var was := int(c.get("dfh", 0))
	if not big and was > 255 and fposmod(_bt - float(c["dft"]), BT_WRAP) < D_STAGGER_T * 0.6:
		return
	# (a light one plays out before the next: restarted by every round of a machine gun's stream it
	# snapped back to its start ~14 times a second - the Developer, 2026-10-16: "they flinch nonstop
	# and flicker out when shot with machine guns")
	if not big and c.has("dft") and fposmod(_bt - float(c["dft"]), BT_WRAP) < D_FLINCH_AGAIN:
		return
	c["dfh"] = 1 + int(floorf(_bt * 20.0)) % 255 + (255 if big else 0)
	c["dft"] = _bt
	if _rx_log:
		LogBatch.out("REACT destroyer #%d %s" % [int(c["id"]), "stagger" if big else "flinch"])
	_d_gait(c, _v[c["id"]], float(byaw(c)), 0.001)  # (written now, at its speed and heading: one that isn't being stepped flinches too. Its speed, not its last step's "pv": a dormant one shot took up its old stride again and ran on the spot, bugs 2026-10-25)


## A Destroyer's own top speed (KINDS speed x 1 +- D_SPEED_VAR, fixed by its id).
static func _d_top(id: int) -> float:
	return float(KINDS["destroyer"]["speed"]) * (1.0 + D_SPEED_VAR * (2.0 * _hash01(float(id) * 0.618034 + 3.7) - 1.0)) \
		* lerpf(1.06, 0.94, float(_traits(id, "destroyer") & 7) / 7.0)  # (its maturity: fresh quicker, old slower)


static func _d_accel(v: float, top: float) -> float:
	if _d_old:
		return 5.0
	var info: Dictionary = KINDS["destroyer"]
	return lerpf(float(info["accel"]), float(info["accel_top"]), clampf(v / top, 0.0, 1.0))


## Seconds for a Destroyer at v (top: its own) charging flat out to cover dist m (the AI pilots'
## time to contact: one still getting going comes on faster than its speed now says).
static func _d_reach_t(v: float, top: float, dist: float) -> float:
	var t := 0.0
	var x := 0.0
	var s := maxf(v, 0.0)
	while x < dist and t < 12.0:
		if s >= top:
			return t + (dist - x) / top
		var s2 := minf(s + _d_accel(s, top) * 0.1, top)
		var dx := (s + s2) * 0.05
		if x + dx >= dist:
			return t + 0.1 * (dist - x) / dx
		x += dx
		s = s2
		t += 0.1
	return t


static func _stride_rate(spd: float) -> float:  # = the swarm shader's stride_rate
	var k := clampf(spd / float(KINDS["destroyer"]["speed"]), 0.0, 1.0)
	return TAU * spd / lerpf(9.0, 46.0, k)


static func _hash01(n: float) -> float:
	var v := sin(n * 12.9898) * 43758.5453
	return v - floorf(v)


## Diagnostics / QA (--nearlog, main.gd): how the BETA within r m of the given eyes are simulated right now.
## mass: still in an awake formation's mass (moved as one); act1/act3/act6: broken off, stepped every 1st / 3rd /
## 6th tick; dorm: broken off and left lying (not simulated); blobs: awake formations reaching within r, and of
## those how many moved this tick less than every tick (their driver's throttle is the story's: see Story).
func near_sim_stats(eye_pts: PackedVector3Array, r: float) -> Dictionary:
	var out := {"glide": 0, "mass": 0, "act1": 0, "act3": 0, "act6": 0, "dorm": 0, "near_mass": INF, "near_act3": INF, "near_dorm": INF, "eyelod": 0}
	if eye_pts.is_empty():
		return out
	var r2 := r * r
	var st := PackedByteArray()
	st.resize(creatures.size())
	for c in _active:
		st[int(c["id"])] = 1
	for c in _dormant:
		st[int(c["id"])] = 2
	for b in blobs:
		if b.get("asleep", false) or b.get("gone", false):
			continue
		var bp: Vector3 = b["pos"]
		for c: Dictionary in b["creatures"]:
			if not balive(c) or bkind(c) == "laser" or ((_fx[c["id"]] & X_INERT) != 0) or ((_fl[c["id"]] & F_LATCHED) != 0):
				continue
			var w: Vector3 = bpos(c) if bdet(c) else bp + boff(c)
			var d2 := INF
			for q in eye_pts:
				d2 = minf(d2, (q.x - w.x) * (q.x - w.x) + (q.z - w.z) * (q.z - w.z))
			if d2 > r2:
				continue
			var d := sqrt(d2)
			if not bdet(c):
				out["mass"] += 1
				out["near_mass"] = minf(out["near_mass"], d)
			elif st[int(c["id"])] == 1:
				var id: int = c["id"]
				var nd: float = _lod[id] if _nd[id] > 0.0 else 0.0
				var every := 1 if nd <= LOD_NEAR else (3 if nd <= LOD_FAR else 6)
				if every > 1 and _ki[id] == K_DESTROYER and ((_fx[c["id"]] & X_DWL) != 0):
					every = 1 if nd <= D_ACTIVE_R else 3
				out["act%d" % every] += 1
				if every > 1:
					out["near_act3"] = minf(out["near_act3"], d)
					if _gv[id * 2] != 0.0 or _gv[id * 2 + 1] != 0.0:
						out["glide"] += 1
				if nd > d + 15.0:
					out["eyelod"] += 1  # (its LOD distance is further than it is from an eye: a far-LOD k applied up close)
			elif st[int(c["id"])] == 2:
				out["dorm"] += 1
				out["near_dorm"] = minf(out["near_dorm"], d)
	return out


func _set_lift(c: Dictionary, lift: float) -> void:
	if not balive(c):
		return  # x = 0 would bring a corpse back to life (walk cycle, glowing eyes)
	if lift > 0.05 and lift < 999.0 and c.has("wface"):
		lift += SeawallSite.CLIMB_CODE  # (on THE SEAWALL's face: still flat to it, whatever rewrote its pose: a change of gait, a hit's flinch)
	var data := Color(_claw_x(c), _cy(c, lift), _gz[c["id"]], float(_ph[c["id"]]))  # (x: a Grappler's claws shot off; y: on the ground, a hit's reaction: _react)
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)


## INSTANCE_CUSTOM.x for a living Grappler: 0.1 x its lost claws' bits (the swarm shader's stump).
## (A Destroyer's: its motion, _d_gait; a Tank-class's or Warrior-class's: its _anim_step code.)
static func _claw_x(c: Dictionary) -> float:
	return 0.1 * float(bcl(c)) + float(c.get("dmx", 0.0)) + float(c.get("ax", 0.0))


## y for an instance: its lift off the ground, or on it a hit reaction's code (_react).
static func _cy(c: Dictionary, lift: float) -> float:
	if lift > 0.05 or not c.has("rxy"):
		return lift
	return float(c["rxy"])


## The chunk variant a creature is drawn with: 0 alive, MV_FAR a far corpse, else its own.
static func _draw_mv(c: Dictionary) -> int:
	var mv := int(c.get("mv", 0))
	return MV_FAR if mv > 0 and c.get("mf", false) else mv


func _me() -> Vector3:
	if Game.player != null:
		return Game.player.pos
	return targets[0].sim_pos if not targets.is_empty() else Vector3(INF, 0, INF)


## A new corpse into its bucket, near or far as the bucket is (a new bucket: by distance now).
func _dead_bucket(c: Dictionary) -> void:
	var p: Vector3 = bpos(c)
	var key := Vector2i(floori(p.x / DEAD_CELL), floori(p.z / DEAD_CELL))
	var bk = _dead_cells.get(key)
	if bk == null:
		var me := _me()
		var ctr := (Vector2(key) + Vector2(0.5, 0.5)) * DEAD_CELL
		bk = {"list": [], "near": ctr.distance_to(Vector2(me.x, me.z)) < CORPSE_NEAR_R}
		_dead_cells[key] = bk
		_dc_keys.append(key)
	if c.get("db") != key:
		(bk["list"] as Array).append(c)
		c["db"] = key
	c["mf"] = not bk["near"]


## A formation's chunk for a cell, kind (or a mod class's draw key) and mesh variant (mv 0: the live mesh).
static func _chunk_key(cell: Vector2i, k: String, mv: int) -> Vector3i:
	return Vector3i(cell.x, cell.y, _draw_i[k] + 8 * mv)


## NEW BETA CLASSES (0.7.12, scripts/beta_classes.gd): by BETA id, 0 one of the game's own, else its class's place in
## BetaClasses.list + 1. Empty: none of a mod's in this mission, and nothing below costs more than that look.
var _cls := PackedByteArray()
static var _draw_i: Dictionary = KIND_I.duplicate()  # KIND_I, and each mod class's draw key once one's been in a mission
static var _cls_rows := false  # (the mod classes' rows are in SOAK / PARTS_K / ARMOURED: once a run)


## What it's drawn as: its kind, or its mod class's own draw key ("tank:runner": _near_mesh, _mats ...).
func _dk(id: int) -> String:
	return KIND_OF[_ki[id]] if _cls.is_empty() or _cls[id] == 0 else String(BetaClasses.list[_cls[id] - 1]["dk"])


## Its row in SOAK / PARTS_K / ARMOURED: its kind's, or its mod class's own.
func _ax(id: int) -> int:
	return _ki[id] if _cls.is_empty() or _cls[id] == 0 else KIND_OF.size() + _cls[id] - 1


static func _axs(c: Dictionary) -> int:
	return _cur._ax(c["id"]) if c.has("_b") else int(KIND_I[bkind(c)])


## Its blows' share of its kind's damage (a mod class's "damage").
func _dmg_k(id: int) -> float:
	if _cls.is_empty() or _cls[id] == 0:
		return 1.0
	var k := float(BetaClasses.list[_cls[id] - 1]["damage"])
	return k if k >= 0.0 else 1.0


## The clinging ones' bites on this slot's machine, x the Tank-class's own: the mean of theirs.
func cling_k(slot: int) -> float:
	if _cls.is_empty():
		return 1.0
	var l: Array = latched.get(slot, [])
	var k := 0.0
	for c: Dictionary in l:
		k += _dmg_k(c["id"])
	return k / l.size() if not l.is_empty() else 1.0


## A whole one's hit points: its kind's, or its mod class's own.
func _hp0(id: int) -> float:
	var h := float(KINDS[KIND_OF[_ki[id]]]["hp"])
	if _cls.is_empty() or _cls[id] == 0:
		return h
	var k := float(BetaClasses.list[_cls[id] - 1]["hp"])
	return k if k >= 0.0 else h


## Before the formations are built (_ready): the mod classes these name get their armour rows, their materials and their
## share of the meshes. False: none, and _cls stays empty.
func _cls_setup(forms: Array) -> bool:
	_draw_i = KIND_I.duplicate()
	var used := {}
	for f in forms:
		if f is Dictionary and f.get("classes") is Dictionary:
			for id in f["classes"]:
				var i := BetaClasses.find(str(id))
				if i < 0:
					if not used.has(str(id)):
						LogBatch.out("BETA CLASSES: the mission names %s, a class no loaded mod has: the game's own BETA in its place" % str(id).left(40))
				used[str(id)] = i
	if not used.values().any(func(i): return i >= 0):
		return false
	if not _cls_rows:
		_cls_rows = true
		for d: Dictionary in BetaClasses.list:
			SOAK.append(d["soak"])
			PARTS_K.append(d["parts"])
			ARMOURED.append(1 if (d["soak"] as Vector2).x > 0.0 or not (d["parts"] as Array).is_empty() else 0)
	for id in used:
		if used[id] < 0:
			continue
		var d: Dictionary = BetaClasses.list[used[id]]
		var k: String = d["base"]
		var dk: String = d["dk"]
		_draw_i[dk] = int(KIND_I[k]) + 1024 * (int(used[id]) + 1)  # (past every 8 x mv)
		_near_mesh[dk] = _near_mesh[k]
		_far_mesh[dk] = _far_mesh[k]
		_mats[dk] = _cls_mat(_mats[k], d)
		if _dead_mesh.has(k):
			_dead_mesh[dk] = _dead_mesh[k]
			_far_dead[dk] = _far_dead[k]
			_mats[dk + "_dead"] = _cls_mat(_mats[k + "_dead"], d)
	return true


## A mod class's own copy of its base's material: its size, its run's pace, its tint.
static func _cls_mat(src: ShaderMaterial, d: Dictionary) -> ShaderMaterial:
	var m := src.duplicate() as ShaderMaterial
	if float(d["size"]) > 0.0:
		m.set_shader_parameter("kind_k", float(SIZE_K[d["base"]]) * float(d["size"]))
	if float(d["speed"]) > 0.0 and d["base"] == "tank":
		m.set_shader_parameter("tank_speed", float(d["speed"]))
	if float(d["speed"]) > 0.0 and d["base"] == "warrior":
		m.set_shader_parameter("soldier_speed", float(d["speed"]))
	if d["tint"] != null:
		m.shader = _cls_shader()
		m.set_shader_parameter("class_tint", d["tint"])
	return m


## The swarm's shader with CLASS_TINT in it: compiled only for a tinted class, so the game's own BETA draw as ever.
static var _cls_sh: Shader
static func _cls_shader() -> Shader:
	if _cls_sh == null:
		var code := (load("res://shaders/swarm.gdshader") as Shader).code
		_cls_sh = Shader.new()
		_cls_sh.code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CLASS_TINT")
	return _cls_sh


## Which of a formation's n BETA of kind k are a mod's class (f "classes": id -> the share of its base's): each one's
## place in BetaClasses.list + 1, 0 the game's own; [] none. At least one of each class with a share, spread evenly through
## the list, no random draw: the same on every machine, and the herd stands as it would without them.
static func _cls_plan(f: Dictionary, k: String, n: int) -> PackedByteArray:
	var out := PackedByteArray()
	if n <= 0 or not f.get("classes") is Dictionary:
		return out
	var cs: Dictionary = f["classes"]
	var ids: Array = cs.keys()
	ids.sort()
	var free: Array = range(n)
	for id in ids:
		var i := BetaClasses.find(str(id))
		if i < 0 or String(BetaClasses.list[i]["base"]) != k or not (cs[id] is float or cs[id] is int) or not float(cs[id]) > 0.0:
			continue
		var m := clampi(roundi(float(n) * float(cs[id])), 1, n)
		m = mini(m, free.size())
		if m <= 0:
			continue
		if out.is_empty():
			out.resize(n)
		var left := []
		var got := 0
		for j in free.size():
			if (j + 1) * m / free.size() > got:
				got += 1
				out[free[j]] = i + 1
			else:
				left.append(free[j])
		free = left
	return out


## How many of each there are in the mission, once they're made: for a modder, and to compare a host's with a guest's.
func _cls_log() -> void:
	var out := []
	for i in BetaClasses.list.size():
		var n := _cls.count(i + 1)
		if n > 0:
			out.append("%d %s" % [n, BetaClasses.list[i]["id"]])
	LogBatch.out("BETA CLASSES: in this mission: %s (of %d BETA, layout %d)" % [", ".join(out), _cls.size(), hash(_cls)])


## A new BETA of a mod's class: its own numbers over its base's (its own variation, _apply_traits, kept).
func _cls_apply(id: int) -> void:
	var d: Dictionary = BetaClasses.list[_cls[id] - 1]
	var kd: Dictionary = KINDS[d["base"]]
	if float(d["hp"]) >= 0.0:
		_hp[id] = _hp[id] * float(d["hp"]) / float(kd["hp"])
	if float(d["speed"]) >= 0.0:
		_vspd[id] = _vspd[id] * float(d["speed"]) / float(kd["speed"])
	if int(d["role"]) >= 0:
		if _vrole[id] == ROLE_SPEAR:
			_vspd[id] = _vspd[id] / 1.12  # (_apply_traits' for a spearhead)
		_vrole[id] = int(d["role"])
		if _vrole[id] == ROLE_SPEAR:
			_vspd[id] = _vspd[id] * 1.12
	if d["flinch"] != null:
		_vnf[id] = 0 if d["flinch"] else 1


## A corpse: which death pose and how it's jittered come from its id (the same on every machine);
## the shader bends the mesh into it, toppling over from the moment it fell (beta_t in z).
func _corpse(c: Dictionary) -> void:
	_dead_fifo.append(c)  # (THE BODY CLEAN-UP: oldest first)
	var id := float(c["id"])
	var pose := int(_hash01(id * 0.618 + 0.37) * float(CORPSE_POSES[bkind(c)]))
	var tmv := int(c.get("mvd", c.get("mv", 0)))
	if bkind(c) == "tank" and tmv > 0 and BetaMeshes.tank_v2_on():
		pose = tmv - 1  # (swarm.gdshader: the v2's death cycle for that corpse, TANK_DEATH_CYC)
	elif bkind(c) == "grappler" and tmv > 0 and _G_VAT:
		pose = tmv - 1  # (swarm.gdshader g_death_cyc: the death its corpse variant was built from, BetaMeshes.G_DEATHS)
	c["dt"] = _bt
	var sd := _hash01(id * 1.37 + 0.11)
	if c.has("cnm"):
		sd = -maxf(sd, 0.01)  # (y < 0: a prebuilt corpse the shader doesn't mirror: its missing arm stays on its side)
	var data := Color(1.0 + pose, sd, 1.0 + _bt, float(_ph[c["id"]]))
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	if not fall_b.is_empty() and fall_b.has(_bl[c["id"]]) and c.has("mvd"):
		(blobs[_bl[c["id"]]].get_or_add("air_dead", []) as Array).append(c)  # (it lies down as a corpse once it's landed: air_dead_down)
		return
	_corpse_due(c)


## Its body into the corpse chunks once its death has played out.
func _corpse_due(c: Dictionary) -> void:
	if _settle_d > 1.0 and bkind(c) == "destroyer" and not BetaMeshes.destroyer_vat().is_empty():
		_falling_dd.append([c, _bt])
	elif _settle_d > 1.0 and bkind(c) == "grappler" and _G_VAT:
		_falling_d.append([c, _bt])
	else:
		_falling.append([c, _bt])


## Those shot out of the air, on the ground now (BetaDrop): bodies like any other.
func air_dead_down(b: Dictionary) -> void:
	for c: Dictionary in b.get("air_dead", []):
		if not balive(c) and c.has("mvd"):
			c["dt"] = _bt
			_corpse_due(c)
	b.erase("air_dead")


## Living individuals near a point (for splash damage and wingman targeting).
func near(point: Vector3, radius: float) -> Array:
	var out := []
	for c in _active:
		if (_alive[c["id"]] != 0) and _pos[c["id"]].distance_to(point) < radius:
			out.append(c)
	return out


## Move a creature's instance. Active ones moving every tick only refresh their chunk (`far`
## false) most of the time: the whole-formation boxes are only drawn from far off.
func _place(c: Dictionary, far := true) -> void:
	var b: Dictionary = blobs[_bl[c["id"]]]
	var bp: Vector3 = b["pos"]
	var p: Vector3 = _pos[c["id"]]
	var id: int = c["id"]
	var mass := false
	if _gin[id] != 0:
		_gput(c, id, p)  # (host: moved by someone else, e.g. training's targets)
	elif not (_det[c["id"]] != 0):
		mass = true
	# (a corpse mesh lies in the shared corpse chunks, in world space: see CORPSE_MESHES)
	var dmv := _draw_mv(c)
	var dead := dmv > 0
	var local := Vector3(p.x, 0.0, p.z) if dead else Vector3(p.x - bp.x, 0.0, p.z - bp.z)
	var ch: Dictionary = _chv[c["id"]]
	if not (ch["rect"] as Rect2).has_point(Vector2(local.x, local.z)) or int(ch.get("mv", 0)) != dmv:
		_migrate(c, b, Vector2i(floori(local.x / CHUNK), floori(local.z / CHUNK)))
		far = true
	if mass:
		# Back in the mass: _activate looks at its chunk again - the chunk it's in NOW, after the migration. (It cleared the
		# one it left: a recycled wave (story_revive: its corpses' chunks) or a rejoin from another chunk went into chunks
		# flagged "np", every one there broken off long ago, that _activate's scan passes over: in the mass for good, never
		# broken off however close, so in reach of no round (weapons.gd's MASS_NEAR2 leaves the mass near you to trace(),
		# mass_held never set) - the Developer 2026-11-13: "STILL cant target beta moving here", BEACHHEAD's recycled waves.)
		(_chv[c["id"]] as Dictionary)["np"] = false
	if _fl[id] & F_SWING:
		_hide(c)  # (mid-attack its own mesh draws it: kept hidden whoever places it - the pack's crowding, a
		# migration; shown here too it was drawn twice: the Developer, "when they attack there is like 2 of them")
		return
	var t := Transform3D(Basis(Vector3.UP, float(_yaw[c["id"]])), local)
	(_mmv[c["id"]] as MultiMesh).set_instance_transform(_idx[c["id"]], t)
	_xfm[id] = t
	if far:
		# (its formation's whole-formation boxes don't draw a corpse the corpse chunks have)
		(_ffv[c["id"]] as MultiMesh).set_instance_transform(_fi[c["id"]], _GONE if dead else t)


func _hide(c: Dictionary) -> void:
	var t := Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	(_mmv[c["id"]] as MultiMesh).set_instance_transform(_idx[c["id"]], t)
	_xfm[int(c["id"])] = t
	(_ffv[c["id"]] as MultiMesh).set_instance_transform(_fi[c["id"]], t)
	# (at once, not physics-interpolated away over a tick: a Grappler's attack has its own mesh from
	# this moment, and both were drawn for that tick - the Developer: "when they attack there is like
	# 2 of them")
	(_mmv[c["id"]] as MultiMesh).reset_instance_physics_interpolation(_idx[c["id"]])
	(_ffv[c["id"]] as MultiMesh).reset_instance_physics_interpolation(_fi[c["id"]])


## Host: put a creature in the grid at the cell of p (or move it there).
func _gput(c: Dictionary, id: int, p: Vector3) -> void:
	var gx := floori(p.x / 32.0)
	var gz := floori(p.z / 32.0)
	var kk := gx * 65536 + (gz & 0xFFFF)
	if _gin[id] != 0:
		if _gk[id] == kk:
			return
		_gdel(id)
	var key := Vector2i(gx, gz)
	var cell = _grid.get(key)
	if cell == null:
		if _grid.size() > 4096:
			_grid_prune()
		cell = []
		_grid[key] = cell
	_gi[id] = (cell as Array).size()
	(cell as Array).append(c)
	_gc[id] = cell
	_gk[id] = kk
	_gin[id] = 1


## Host: take a creature out of the grid (its cell's last member fills its slot).
func _gdel(id: int) -> void:
	if _gin[id] == 0:
		return
	var cell: Array = _gc[id]
	var i := _gi[id]
	var last := cell.size() - 1
	if i != last:
		var lc: Dictionary = cell[last]
		cell[i] = lc
		_gi[int(lc["id"])] = i
	cell.resize(last)
	_gin[id] = 0
	_gc[id] = null


## Host: drop the empty cells (so the map can't grow without bound).
func _grid_prune() -> void:
	for key in _grid.keys():
		if (_grid[key] as Array).is_empty():
			_grid.erase(key)


## Host: empty the grid.
func _grid_drop() -> void:
	if _grid.is_empty():
		return
	_grid.clear()
	_gin.fill(0)
	_gc.fill(null)


func _grid_reset() -> void:
	if _grid.size() > 4096:
		_grid.clear()
		_ggen += 1  # (every creature's cached cell is stale now)
	else:
		for cell in _grid_used:
			(cell as Array).clear()
	_grid_used.clear()


## Into this tick's grid at its current position. Most are in the same cell as last tick: that
## cell's Array is remembered per creature, so only a creature that changed cell (or the first
## time) hashes into the dictionary.
func _grid_add(c: Dictionary) -> void:
	var p: Vector3 = _pos[c["id"]]
	var id: int = c["id"]
	var gx := floori(p.x / 32.0)
	var gz := floori(p.z / 32.0)
	var kk := gx * 65536 + (gz & 0xFFFF)
	var cell: Array
	if _gk[id] == kk and _gg[id] == _ggen:
		cell = _gc[id]
	else:
		var key := Vector2i(gx, gz)
		var got = _grid.get(key)
		if got == null:
			got = []
			_grid[key] = got
		cell = got
		_gk[id] = kk
		_gg[id] = _ggen
		_gc[id] = cell
	if cell.is_empty():
		_grid_used.append(cell)
	cell.append(c)


func _tumble_start(c: Dictionary, lift: float, v: Vector3) -> bool:
	if _tumbles.size() >= TUMBLE_MAX or _dead_root == null:
		return false
	var mi: MeshInstance3D
	if _tumble_pool.is_empty():
		if _tumble_mat == null:
			_tumble_mat = BetaMeshes.cling_material()
			_tumble_mat.set_shader_parameter("limp", 1.0)
			_tumble_mat.set_shader_parameter("munch", 0.0)
			_tumble_mesh = BetaMeshes.tank()
		mi = MeshInstance3D.new()
		mi.mesh = _tumble_mesh
		mi.material_override = _tumble_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dead_root.add_child(mi)
	else:
		mi = _tumble_pool.pop_back()
	mi.visible = true
	mi.set_instance_shader_parameter("solo_w", float(_ph[c["id"]]))  # (its own looks, thrown)
	var p: Vector3 = bpos(c)
	var flat := Vector3(v.x, 0.0, v.z)
	# End over end along the way it was going (a jolt more from the hit), rolled a little.
	var axis := Vector3(-flat.z, 0.0, flat.x).normalized() if flat.length() > 1.0 else Vector3.RIGHT
	axis = (axis + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))).normalized()
	var spin := randf_range(6.0, 11.0) * (1.0 if randf() < 0.75 else -1.0)
	_tb_n += 1
	if _tlog_on:
		tl["tumbles"] = int(tl["tumbles"]) + 1
	var e := [c, mi, Vector3(p.x, p.y + lift + _HALF_H_TANK, p.z), v * 0.8 + Vector3(0, 2.0, 0), axis, spin, 0.0, 0.0, float(byaw(c)), _tb_n]
	c["tb"] = _tb_n
	_tumbles.append(e)
	_tumble_draw(e)
	return true


func _tumble_draw(e: Array) -> void:
	var b := Basis(e[4] as Vector3, float(e[6])) * Basis(Vector3.UP, float(e[8]))
	var hh := _HALF_H_TANK
	(e[1] as MeshInstance3D).transform = Transform3D(b, (e[2] as Vector3) - b * Vector3(0, hh, 0))


func _tumble(dt: float) -> void:
	for i in range(_tumbles.size() - 1, -1, -1):
		var e: Array = _tumbles[i]
		var c: Dictionary = e[0]
		var at: Vector3 = e[2]
		var v: Vector3 = e[3]
		v.y -= TUMBLE_G * dt
		var keep := pow(TUMBLE_DRAG, dt)
		v.x *= keep
		v.z *= keep
		at += v * dt
		e[2] = at
		e[3] = v
		e[6] = float(e[6]) + float(e[5]) * dt
		e[7] = float(e[7]) + dt
		var gy := Terrain.height(at.x, at.z)
		var gone: bool = balive(c) or int(c.get("tb", -1)) != int(e[9])
		if not gone and at.y > gy + _HALF_H_TANK * 0.7 and float(e[7]) < 4.0:
			_tumble_draw(e)
			continue
		var mi: MeshInstance3D = e[1]
		mi.visible = false
		_tumble_pool.append(mi)
		_tumbles.remove_at(i)
		if int(c.get("tb", -1)) == int(e[9]):
			c.erase("tb")
		if gone:
			if balive(c):
				_place(c)  # (a client's kill taken back mid-fall: it's drawn where it is again)
			continue
		# Down: it lies where it hit, as any other corpse does (the fall into its pose).
		set_bpos(c, Vector3(at.x, gy, at.z))
		if c.has("mv"):
			_dead_bucket(c)
		_place(c)
		_corpse(c)
		if Game.gore:
			Game.gore.dust(bpos(c), 4.0)
		var me = Game.player
		if me != null and Game.sfx != null:
			var dd: float = bpos(c).distance_to(me.pos)
			if dd < 250.0:
				Game.sfx.play("crest_clang", -18.0, 0.15, dd, 0.55)


## Is one of the corpses of this DEAD_CELL bucket still falling (_tumble)?
func _tumbling_in(key: Vector2i) -> bool:
	for e in _tumbles:
		if (e[0] as Dictionary).get("db") == key:
			return true
	return false


## The red mist itself comes with Gore.burst; a dry kill now and then kicks up tan dust too.
## (GPU billboards in Gore's pool: no node or material per kill.)
func _splat(at: Vector3, size: float) -> void:
	if Game.gore and randf() < 0.25:
		Game.gore.dust(at, maxf(size, 3.0))


## mv: the mesh variant its creatures are drawn with (0 the live mesh, else a corpse mesh,
## CORPSE_MESHES).
func _new_chunk(b: Dictionary, k: String, cell: Vector2i, members: Array, mv := 0, size := CHUNK) -> Dictionary:
	var n := members.size()
	var cap := n + 8 + n / 4
	var rect := Rect2(cell.x * size - CHUNK_SLACK, cell.y * size - CHUNK_SLACK, size + 2.0 * CHUNK_SLACK, size + 2.0 * CHUNK_SLACK)
	var ch := {"list": members, "rect": rect, "kind": k}
	if mv == 0 and _chunk_out(b, k, rect):
		ch["out"] = true
	var mesh: Mesh = _near_mesh[k]  # (MeshLod.with_far: every level of detail, the far stand-in its last LOD)
	var mat: Material = _mats[k]
	if mv > 0:
		ch["mv"] = mv
		var pair: Array = _far_dead[k] if mv == MV_FAR else _dead_mesh[k][mv - 1]
		mesh = pair[0]
		mat = _mats[k + "_dead"]
	var aabb := AABB(Vector3(rect.position.x - CHUNK_PAD, -400, rect.position.y - CHUNK_PAD), Vector3(rect.size.x + 2.0 * CHUNK_PAD, 1200, rect.size.y + 2.0 * CHUNK_PAD))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true  # x = dead, y = lift (leap or corpse), z = corpse roll, w = walk phase
	mm.mesh = mesh
	mm.instance_count = cap
	for i in n:
		var c: Dictionary = members[i]
		var nt := Transform3D(Basis(Vector3.UP, float(byaw(c))), boff(c))
		var ncd := Color(0.0, 0.0, 0.0, float(_ph[c["id"]]))
		mm.set_instance_transform(i, nt)
		mm.set_instance_custom_data(i, ncd)
		_xfm[int(c["id"])] = nt
		_cdm[int(c["id"])] = ncd
	if n == 0:
		_prime(mm)
	mm.visible_instance_count = n
	ch["mm"] = mm
	# Three nodes draw the one MultiMesh (no copy to keep up to date), exactly one of them at a
	# time, by the chunk centre's distance (_chunk_lod):
	# - the near node: the renderer picks the full mesh or its LODs by distance as for any mesh;
	# - the low node (lod_bias MeshLod.LOW_BIAS), round the far stand-in's edge: the lowest LOD and
	#   the far stand-in together, and the shader keeps each creature's own: the lowest LOD nearer
	#   than _lod_mid, the far stand-in past it, cross-faded (dithered) over _lod_fade (lod_band);
	# - the box node (MeshLod.BOX_BIAS), where every creature is past the fade: the boxes alone.
	# The near node ends before any of its creatures can be in the fade, the box node begins after
	# (CHUNK_RH), so a chunk draws as many times as before and nothing switches for a whole cell at
	# once.
	var mis := []
	for li in 3:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.custom_aabb = aabb
		if li > 0:
			mmi.lod_bias = MeshLod.LOW_BIAS if li == 1 else MeshLod.BOX_BIAS
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visible = n > 0
		if mv > 0:
			# Corpses never move. Interpolated, a corpse chunk made mid-tick drew (and read back)
			# a new corpse's slot stale for ticks: corpses slid across the field (--deadcheck).
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var home: Node3D = _dead_root if mv > 0 else b["node"]
		home.add_child(mmi)
		var parent = null if mv > 0 or ch.has("out") else b.get("ffar_" + k)
		if parent != null:
			mmi.visibility_parent = mmi.get_path_to(parent)  # drawn only while the whole-formation boxes aren't
		mis.append(mmi)
	ch["mi"] = mis
	_chunk_lod(mis, _lod_mid)
	for i in n:
		var c: Dictionary = members[i]
		_chv[c["id"]] = ch
		_mmv[c["id"]] = mm
		_idx[c["id"]] = i
		_soa_slot(c)
		if mv == 0 and ch.has("out") != c.has("ffar0"):
			_ffar_redirect(c, b, ch.has("out"))  # (a member placed outside its formation's extent: _chunk_out)
	return ch


## Move a creature to the chunk of `cell` (its transform is written by the caller).
func _migrate(c: Dictionary, b: Dictionary, cell: Vector2i) -> void:
	var k := _dk(c["id"])
	var mv := _draw_mv(c)
	var key := _chunk_key(cell, k, mv)
	var chunks: Dictionary = _dead_chunks if mv > 0 else b["chunks"]
	var nc = chunks.get(key)
	if nc == null:
		nc = _new_chunk(b, k, cell, [], mv)
		chunks[key] = nc
	var old: Dictionary = _chv[c["id"]]
	if is_same(old, nc):
		return
	var i: int = _idx[c["id"]]
	var ol: Array = old["list"]
	if i >= ol.size() or not is_same(ol[i], c):
		stale_slots += 1
		i = ol.find(c)
		if i < 0:
			return
	var omm: MultiMesh = old["mm"]
	var cd := _cdm[int(c["id"])]
	var last := ol.size() - 1
	if i != last:
		var lc: Dictionary = ol[last]
		omm.set_instance_transform(i, _xfm[int(lc["id"])])
		omm.set_instance_custom_data(i, _cdm[int(lc["id"])])
		ol[i] = lc
		_idx[lc["id"]] = i
		_soa_slot(lc)
	ol.resize(last)
	omm.visible_instance_count = last
	if last == 0:
		for mi in old["mi"]:
			(mi as Node3D).visible = false
	var nl: Array = nc["list"]
	var j := nl.size()
	var nmm: MultiMesh = nc["mm"]
	if j >= nmm.instance_count:
		_grow(nc, j)
		nmm = nc["mm"]
	nl.append(c)
	nmm.set_instance_custom_data(j, cd)
	nmm.visible_instance_count = j + 1
	if j == 0:
		for mi in nc["mi"]:
			(mi as Node3D).visible = true
	_chv[c["id"]] = nc
	_mmv[c["id"]] = nmm
	_idx[c["id"]] = j
	_soa_slot(c)
	if nc.has("out") != c.has("ffar0"):
		_ffar_redirect(c, b, nc.has("out"))


## OUT-OF-FORMATION CHUNKS. The whole-formation boxes (ffar_<kind>, one MultiMesh) stand in for
## every member once the camera is past _lod_mid + the formation's reach from its centre, and every
## chunk of the formation hides while they draw (visibility_parent). A creature taken far from its
## formation (story_bring, a long chase) was then drawn as a box right next to the camera, its chunk
## hidden with the rest. So a chunk wholly outside the formation's own extent (ext: rx x rz round
## its centre, + CHUNK_SLACK) is "out": no visibility parent (its own near / low / box nodes and the
## per-creature fade, lod_band, draw its creatures at every distance), and a creature in one writes
## its whole-formation slot into a sink MultiMesh nobody draws (c["ffar"] swapped, the real one kept
## in c["ffar0"] with its slot hidden), so it is never drawn twice. Back in an inner chunk the real
## slot is restored (its custom data from the sink; the caller, _place, writes its transform).
static func _chunk_out(b: Dictionary, k: String, rect: Rect2) -> bool:
	var fmi = b.get("ffar_" + k)
	if fmi == null or not (fmi as Node).has_meta("ext"):
		return false
	var e: Vector2 = (fmi as Node).get_meta("ext") + Vector2.ONE * CHUNK_SLACK
	return not rect.intersects(Rect2(-e, e * 2.0))


func _ffar_redirect(c: Dictionary, b: Dictionary, out: bool) -> void:
	var fi: int = _fi[c["id"]]
	if out:
		var real: MultiMesh = _ffv[c["id"]]
		var key := "fsink_" + _dk(c["id"])
		var sink = b.get(key)
		if sink == null or (sink as MultiMesh).instance_count <= fi:
			var nm := MultiMesh.new()
			nm.transform_format = MultiMesh.TRANSFORM_3D
			nm.use_custom_data = true
			# (no mesh: nothing draws it. A custom AABB, or every write re-measured its bounds against
			# the missing mesh: "multimesh->mesh.is_null()" from _multimesh_re_create_aabb each tick
			# while a creature was out, the Developer's 2026-10-18 climb-out)
			nm.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
			nm.instance_count = maxi(real.instance_count, fi + 1)
			b[key] = nm
			sink = nm
		(sink as MultiMesh).set_instance_custom_data(fi, _cdm[int(c["id"])])
		real.set_instance_transform(fi, _GONE)
		c["ffar0"] = real
		_ffv[c["id"]] = sink
	else:
		var real: MultiMesh = c["ffar0"]
		real.set_instance_custom_data(fi, _cdm[int(c["id"])])
		_ffv[c["id"]] = real
		c.erase("ffar0")


## Double a chunk's MultiMeshes. Resizing one in place stalls on the GPU (its CPU copy is dropped
## and the drawn instance reads it back: up to ~30 ms, measured mid-fight), so each is replaced by
## a bigger one, filled before its node is pointed at it; the chunk's n members follow.
func _grow(ch: Dictionary, n: int) -> void:
	var old: MultiMesh = ch["mm"]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = old.mesh
	mm.instance_count = maxi(old.instance_count * 2, 16)
	var gl: Array = ch["list"]
	for i in n:
		var gid: int = (gl[i] as Dictionary)["id"]
		mm.set_instance_transform(i, _xfm[gid])
		mm.set_instance_custom_data(i, _cdm[gid])
	if n == 0:
		_prime(mm)
	mm.visible_instance_count = n
	for mi in ch["mi"]:
		(mi as MultiMeshInstance3D).multimesh = mm  # (both nodes draw the one MultiMesh)
	ch["mm"] = mm
	for c in ch["list"]:
		_mmv[c["id"]] = mm
		_soa_slot(c)


## How wide the far stand-in's cross-fade is round the edge at `mid` (m).
static func _lod_fade(mid: float) -> float:
	return maxf(60.0, mid * 0.06)


## The low node's lod_band (swarm.gdshader): the edge and the fade's width.
func _lod_band(mid: float) -> Vector2:
	return Vector2(mid, _lod_fade(mid) if _lod_fade_on else 0.01)


## A chunk's three nodes' ranges (from its centre) and the low and box nodes' bands, for the far
## stand-in's edge at `mid`. The near node ends at _lod_near, or nearer if a creature of a chunk
## that near could already be in the far stand-in's fade; the box node begins where none of its
## creatures can still be in it.
func _chunk_lod(mis: Array, mid: float, near := -1.0, rh := CHUNK_RH) -> void:
	var f := _lod_fade(mid)
	var sw := maxf(minf(_lod_near if near < 0.0 else near, mid - 0.5 * f - rh), 1.0)
	var sb := mid + 0.5 * f + rh
	var band := _lod_band(mid)
	(mis[0] as GeometryInstance3D).visibility_range_end = sw
	(mis[0] as GeometryInstance3D).lod_bias = _crowd_k  # (the renderer's own LODs, crowd-scaled too)
	(mis[1] as GeometryInstance3D).visibility_range_begin = sw
	(mis[1] as GeometryInstance3D).visibility_range_end = sb
	(mis[2] as GeometryInstance3D).visibility_range_begin = sb
	(mis[1] as GeometryInstance3D).set_instance_shader_parameter("lod_band", band)
	(mis[2] as GeometryInstance3D).set_instance_shader_parameter("lod_band", band)


## A left-corpse chunk's (THE LEFT CORPSES, swarm_state.gd): smaller cells, the far stand-in sooner.
func _left_lod(mis: Array) -> void:
	_chunk_lod(mis, _lod_mid * _dead_lod_k(), -1.0, (LEFT_CELL + 2.0 * CHUNK_SLACK) * 0.7071 + 10.0)


## (tests: --beta-lod=<near>:<mid> overrides the graphics page's, e.g. 150:300 to watch the bands up close)
func set_lod_ranges(near_r: float, mid_r: float) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--beta-lod="):
			near_r = float(a.substr(11).get_slice(":", 0))
			mid_r = float(a.substr(11).get_slice(":", 1))
	_lod_mid_base = mid_r
	_lod_near_base = near_r if Game.mid_lod else mid_r
	_crowd_apply(_crowd_k)


## THE CROWD'S STEPS, SPREAD (perf 2027-01-01): each CROWD_STEP of the easing set seven values on every chunk of the field in one
## tick, near a thousand of them on HIVE BEACH: 4-6 ms, every sixth tick for seconds on end as a herd came up. Now a step goes round
## them over LOD_SPREAD calls, the next one only once it's round; while the ranges stand still (a factor under 1 moves only the
## renderer's own LODs) a chunk gets the one value. A zoomed formation is left to zoom_view. --crowd-old: all at once (A/B).
const LOD_SPREAD := 12
static var _lod_all_now := "--crowd-old" in OS.get_cmdline_user_args()
var _lod_q: Array = []  # what's left of this round: [blob index (-1 the dead, -2 the left corpses), its chunks]
var _lod_qn := 0  # chunks a call
var _lod_done := Vector2(-1.0, -1.0)  # the near / mid ranges every chunk has


func _lod_spread() -> void:
	var n := _dead_chunks.size() + _left.size()
	_lod_q = [[-1, _dead_chunks.values()], [-2, _left.values()]]
	var moved := _lod_done != Vector2(_lod_near, _lod_mid)
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if moved and not _zoomed.has(bi):
			for k in _draw_i:
				var fmi = b.get("ffar_" + k)
				if fmi != null:
					(fmi as GeometryInstance3D).visibility_range_begin = _lod_mid + float(fmi.get_meta("reach", CHUNK))
		var cs: Array = b["chunks"].values()
		if not cs.is_empty():
			n += cs.size()
			_lod_q.append([bi, cs])
	_lod_qn = ceili(float(n) / LOD_SPREAD)


func _lod_spread_step() -> void:
	var left := _lod_qn
	var moved := _lod_done != Vector2(_lod_near, _lod_mid)
	while left > 0 and not _lod_q.is_empty():
		var bi: int = _lod_q[-1][0]
		var cs: Array = _lod_q[-1][1]
		if cs.is_empty() or _zoomed.has(bi):
			_lod_q.pop_back()
			continue
		var mis: Array = (cs.pop_back() as Dictionary)["mi"]
		left -= 1
		if not is_instance_valid(mis[0]):
			continue  # (gone since the round began)
		if not moved:
			(mis[0] as GeometryInstance3D).lod_bias = _crowd_k
		elif bi == -2:
			_left_lod(mis)
		else:
			_chunk_lod(mis, _lod_mid)
	if _lod_q.is_empty():
		_lod_done = Vector2(_lod_near, _lod_mid)


## Every chunk's and formation's LOD ranges from _lod_near / _lod_mid (and the zoom's on top), at once.
func _lod_apply() -> void:
	_lod_q.clear()
	_lod_done = Vector2(_lod_near, _lod_mid)
	var all: Array = _dead_chunks.values()
	for b in blobs:
		for k in _draw_i:
			var fmi = b.get("ffar_" + k)
			if fmi != null:
				(fmi as GeometryInstance3D).visibility_range_begin = _lod_mid + float(fmi.get_meta("reach", CHUNK))
		all.append_array(b["chunks"].values())
	for ch in all:
		_chunk_lod(ch["mi"], _lod_mid)
	for ch in _left.values():
		_left_lod(ch["mi"])
	for bi in _zoomed:
		if bi < blobs.size():
			_zoom_lod(blobs[bi], float(_zoomed[bi]))


func crowd_lod(cam: Vector3, dt: float) -> void:
	if _crowd_mode == "":
		_crowd_mode = "auto"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--crowd-lod="):
				_crowd_mode = a.substr(12)
		if _crowd_mode.is_valid_float():
			_crowd_target = clampf(float(_crowd_mode), 0.1, 4.0)
			_crowd_ease = _crowd_target
	if _crowd_mode == "off":
		return
	_crowd_t -= dt
	if _crowd_t <= 0.0 and _crowd_mode == "auto":
		_crowd_t = 0.5
		var r := _lod_mid_base * CROWD_K.y + CHUNK_RH  # (out to the furthest the boxes' edge goes: a big herd further off must not draw its lowest LOD there)
		var n := 0
		for b in blobs:
			if b.get("asleep", false):
				continue
			var bp: Vector3 = b["pos"]
			for ch in (b["chunks"] as Dictionary).values():
				var l: Array = ch["list"]
				if l.is_empty():
					continue
				var cc: Vector2 = (ch["rect"] as Rect2).get_center()
				if Vector2(bp.x + cc.x - cam.x, bp.z + cc.y - cam.z).length() < r:
					n += l.size()
		crowd_n = n
		var want := clampf(sqrt(CROWD_REF / maxf(float(n), 1.0)), CROWD_K.x, CROWD_K.y)
		if absf(log(want / _crowd_target)) > CROWD_HYST or (want != _crowd_target and (want == CROWD_K.x or want == CROWD_K.y)):
			_crowd_target = want
	if not _lod_q.is_empty():
		_lod_spread_step()
	var snap := _crowd_snap
	var d := log(_crowd_target / _crowd_ease)
	if absf(d) <= CROWD_RATE * dt or _crowd_snap:
		_crowd_snap = false
		_crowd_ease = _crowd_target
	else:
		_crowd_ease *= exp(signf(d) * CROWD_RATE * dt)
	if not _lod_q.is_empty() and not snap:
		return
	if absf(_crowd_ease - _crowd_k) >= CROWD_STEP or (_crowd_ease == _crowd_target and _crowd_ease != _crowd_k):
		if _crowd_log:
			LogBatch.out("CROWD LOD x%.2f (target x%.2f, %d BETA near): boxes %.0f m" % [_crowd_ease, _crowd_target, crowd_n, _lod_mid_base * maxf(_crowd_ease, 1.0)])
		_crowd_apply(_crowd_ease, snap or _lod_all_now)


func _crowd_apply(k: float, now := true) -> void:
	_crowd_k = k
	_lod_mid = _lod_mid_base * maxf(_crowd_k, 1.0)
	_lod_near = _lod_near_base * maxf(_crowd_k, 1.0)
	if now:
		_lod_apply()
	else:
		_lod_spread()


## Benches (MissionStyle --mstyle-bench crowd_off / crowd_on / crowd_<k>): the mode live, at once.
func crowd_set(mode: String) -> void:
	_crowd_mode = mode
	if mode == "off":
		_crowd_apply(1.0)
	elif mode.is_valid_float():
		_crowd_target = clampf(float(mode), 0.1, 4.0)
		_crowd_ease = _crowd_target
		_crowd_apply(_crowd_target)
	else:
		_crowd_t = 0.0
		_crowd_snap = true


func zoom_view(mag: float, at: Vector3, fwd: Vector3, half_angle: float, dt: float) -> void:
	zoom_mag = mag
	_zoom_at = at
	_zoom_fwd = fwd.normalized()
	_zoom_cos = cos(minf(half_angle * 1.25 + 0.02, PI * 0.5))
	_zoom_t -= dt
	if mag > 1.0 and _zoom_t > 0.0:
		return
	_zoom_t = 0.25
	if mag <= 1.0 and not _zprom.is_empty():
		_zoom_promote()  # (closed: the promoted go back to the usual rules)
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		var k := 1.0
		if mag > 1.0:
			var to: Vector3 = (b["pos"] as Vector3) - at
			var d := to.length()
			var reach := maxf(float(b.get("rx", 100.0)), float(b.get("rz", 100.0))) + CHUNK
			# (in the cone: its centre, or its edge, within the half-angle)
			if d + reach > _lod_near and (to / d).dot(_zoom_fwd) >= cos(minf(acos(clampf(_zoom_cos, -1.0, 1.0)) + atan(reach / d), PI * 0.5)):
				k = maxf(minf(mag, zoom_detail / _lod_mid), 1.0)  # (zoom_detail: the graphics page's SWARM ZOOM DETAIL; 0: none)
		if float(_zoomed.get(bi, 1.0)) != k or (k > 1.0):
			if _zoom_log and float(_zoomed.get(bi, 1.0)) != k:
				LogBatch.out("ZOOM LOD formation %d (%s, %.0f m off): x%.1f" % [bi, "asleep" if b.get("asleep", false) else "awake", ((b["pos"] as Vector3) - at).length(), k])
			_zoom_lod(b, k)
			if k > 1.0:
				_zoomed[bi] = k
			else:
				_zoomed.erase(bi)
	if mag > 1.0:
		_zoom_promote()


func _zoom_promote() -> void:
	if not authority:
		return
	for i in range(_zprom.size() - 1, -1, -1):
		var c: Dictionary = _zprom[i]
		if not (_alive[c["id"]] != 0) or not (_det[c["id"]] != 0) or zoom_mag <= 1.0 or not in_zoom(_pos[c["id"]]):
			c.erase("zp")
			_zprom.remove_at(i)
	if zoom_mag <= 1.0:
		return
	var room := mini(ZOOM_PROMOTE_MAX / (2 if Net.online() else 1) - _zprom.size(), max_active - 16 - _active.size())
	if room <= 0:
		return
	var cand := []
	for bi in _zoomed.keys():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false) or b.get("gone", false) or b.get("hidden", false) or b.get("lurk", false):
			continue
		var bp: Vector3 = b["pos"]
		if Vector2(bp.x - _zoom_at.x, bp.z - _zoom_at.z).length() > ZOOM_PROMOTE_R + maxf(float(b["rx"]), float(b["rz"])):
			continue
		var cs: Array = b["creatures"]
		var stride := maxi(1, cs.size() / ZOOM_LOOK)
		for i in range(0, cs.size(), stride):
			var c: Dictionary = cs[i]
			if (_det[c["id"]] != 0) or not (_alive[c["id"]] != 0) or KIND_OF[_ki[c["id"]]] == "laser" or ((_fx[c["id"]] & X_INERT) != 0):
				continue
			var off: Vector3 = _off[c["id"]]
			var w := Vector3(bp.x + off.x, bp.y, bp.z + off.z)
			var to := w - _zoom_at
			var d := to.length()
			if d < 1.0 or d > ZOOM_PROMOTE_R:
				continue
			var al := (to / d).dot(_zoom_fwd)
			if al >= _zoom_cos:
				cand.append([al, c, w, b])
	if cand.is_empty():
		return
	cand.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
	for k in mini(room, cand.size()):
		var c: Dictionary = cand[k][1]
		var w: Vector3 = cand[k][2]
		_det[c["id"]] = 1
		_pos[c["id"]] = Vector3(w.x, Terrain.height(w.x, w.z), w.z)
		_nd[int(c["id"])] = 0.0
		_active.append(c)
		(cand[k][3]["pinned"] as Array).append(c)
		c["zp"] = true
		_glide_reset(int(c["id"]))
		_zprom.append(c)
		zoom_promoted += 1
	if _zoom_log:
		LogBatch.out("ZOOM PROMOTE %d individuals in the cone (x%.0f), %d active" % [_zprom.size(), zoom_mag, _active.size()])


## One formation's LOD ranges at scale k (1: as set_lod_ranges left them).
func _zoom_lod(b: Dictionary, k: float) -> void:
	var mid := _lod_mid * k
	for kk in _draw_i:
		var fmi = b.get("ffar_" + kk)
		if fmi != null:
			(fmi as GeometryInstance3D).visibility_range_begin = mid + float(fmi.get_meta("reach", CHUNK))
	for ch in b["chunks"].values():
		_chunk_lod(ch["mi"], mid, _lod_near * k)  # (the full meshes' reach too: the Developer 2026-11-07, x20 on a
		# formation 1.8 km off, "im zoomed in, they should update to better models" - only the boxes' reach was scaled,
		# so past MODEL DETAIL's near range it stayed on its lowest LOD however far you zoomed)


## Is this point in the zoom's cone (the inset up)? (think-rate: individuals seen magnified)
func in_zoom(p: Vector3) -> bool:
	if zoom_mag <= 1.0:
		return false
	var to := p - _zoom_at
	var d := to.length()
	return d > 1.0 and (to / d).dot(_zoom_fwd) >= _zoom_cos


## Write one instance of a MultiMesh nobody has written yet, before a node draws it: one never
## written from script has no CPU copy, and putting it in the tree then waits on the GPU
## (~15-30 ms, measured) - empty chunks are made mid-fight whenever one crosses into a new cell.
static func _prime(mm: MultiMesh) -> void:
	mm.set_instance_transform(0, Transform3D())
	mm.set_instance_custom_data(0, Color())
