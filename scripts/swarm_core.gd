extends "res://scripts/swarm_damage.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 7: the BETA themselves: activation, the attention budget, behaviour (herd, Destroyer charge, Tank leap/cling, Grappler claws and swing), separation and slots, animation, trace, shields, mass fire, hand grabs
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.



func _trace_think(c: Dictionary, id: int, ti: int, herd: bool, d: float, move: Vector3, dt: float) -> void:
	var left := int(trace_ids[id]) - 1
	if left <= 0:
		trace_ids.erase(id)
	else:
		trace_ids[id] = left
	var b: Dictionary = blobs[bblob(c)]
	var pl: Vector3 = (b["pos"] as Vector3) + boff(c)
	LogBatch.out("STALLTRACE #%d %s t %.2f pos (%.1f, %.1f) goal %d target %d (%s) herd %s d %.0f move (%.2f, %.2f) dt %.3f fl %d place %.0f m off, herd av %.1f still %s engaged %s" % [id, bkind(c), _herd_t,
		bpos(c).x, bpos(c).z, _goal[id], ti, ("pilot" if ti >= 0 and _tpil[ti] != 0 else "unit") if ti >= 0 else "-", herd, d, move.x, move.z, dt, _fl[id],
		Vector2(pl.x - bpos(c).x, pl.z - bpos(c).z).length(), (b.get("av", Vector3.ZERO) as Vector3).length(), b.get("still", false), b.get("engaged", false)]
		+ " | v %.1f dwl %s dwu %s alv %d atk %d nd %.0f lod %.0f yaw %.2f gg %s pst %s gst %s" % [_v[c["id"]], ((_fx[c["id"]] & X_DWL) != 0), ((_fx[c["id"]] & X_DWU) != 0), int(c.get("alv", 0)), _atk[id], _nd[id], _lod[id], float(byaw(c)),
			((_fx[c["id"]] & X_GG) != 0), ((_fx[c["id"]] & X_PST) != 0), ((_fx[c["id"]] & X_GST) != 0)])


func _human_d(p: Vector3) -> float:
	var d2 := INF
	for q in humans:
		d2 = minf(d2, (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z))
	return sqrt(d2)


func set_speed_k(k: float) -> void:
	speed_k = k
	for kind in ["tank", "warrior", "grappler"]:
		_kspeed[KIND_I[kind]] = float(KINDS[kind]["speed"]) * k
	if _mats.get("warrior") is ShaderMaterial:
		(_mats["warrior"] as ShaderMaterial).set_shader_parameter("soldier_speed", float(KINDS["warrior"]["speed"]) * k)  # (its run keeps pace)
	if not _cls.is_empty():
		for d: Dictionary in BetaClasses.list:
			if d["base"] == "warrior" and _mats.has(d["dk"]):
				(_mats[d["dk"]] as ShaderMaterial).set_shader_parameter("soldier_speed", (float(d["speed"]) if float(d["speed"]) > 0.0 else float(KINDS["warrior"]["speed"])) * k)


func _soa_add(c: Dictionary, cd0: float, p: Vector3, yaw: float, hp: float, k: String, bi: int, off: Vector3, ph: float) -> void:
	soa_gen += 1  # (the arrays grow: the native step fetches their buffers again)
	_pos.append(p)  # (THE BETA STORE, swarm_state.gd: its row; id == creatures.size() == the arrays' size before this)
	_alive.append(1)
	_yaw.append(yaw)
	_hp.append(hp)
	_det.append(0)
	_off.append(off)
	_ph.append(ph)  # (stage 2: the draw slot's rows: _mmv / _idx (its chunk's MultiMesh and slot), _ffv / _fi (the far one), _ph)
	_ffv.append(null)
	_fi.append(0)
	_v.append(0.0)  # (stage 2 (3): its speed, "it has charged", its gait / pose code, its lift)
	_vhas.append(0)
	_gz.append(0.0)
	_lift.append(0.0)
	_fx.append(0)  # STAGE 2b: the presence bits and their values
	_lpv.append(Vector2.ZERO)
	_spv.append(Vector2.ZERO)
	_dwu.append(0.0)
	_wu.append(0.0)
	_dn.append(0.0)
	_cl.append(0)
	_blv.append(0.0)
	_dcd.append(0.0)
	_pst.append(0.0)
	_gtv.append(0.0)
	var ki: int = KIND_I[k]
	_vspd.append(1.0)
	_vrole.append(0)
	_vnf.append(0)
	_ki.append(ki)
	_bl.append(bi)
	_cd.append(cd0)
	_nd.append(0.0)
	_lod.append(0.0)
	var ang := float(c["id"]) * 2.399
	var ring := Vector3(cos(ang), 0, sin(ang)) * (5.0 * BetaMeshes.TANK_SCALE if ki == K_TANK else float(KINDS[k]["r"]) + 2.0)
	_rgx.append(ring.x)
	_rgz.append(ring.z)
	_atk.append(0)
	_atk_t.append(0.0)
	_goal.append(G_NONE)
	_thk.append(-1.0)
	_mmv.append(null)
	_chv.append(null)  # STAGE 4: its chunk (was c["ch"])
	_xfm.append(Transform3D(Basis(Vector3.UP, float(byaw(c))), off))
	_cdm.append(Color(0.0, 0.0, 0.0, ph))
	_idx.append(0)
	_rc.append_array([0.0, 0.0, 0.0, 0.0])
	_gv.append_array([0.0, 0.0])
	_ga.append_array([0.0, 0.0])
	_fl.append(0)
	_gk.append(0)
	_gg.append(-1)
	_gc.append(null)
	_gin.append(0)
	_gi.append(0)


## The formations for a mission: its own "formations" list if its JSON has one, else the demo's.
static func formations_for(id: String) -> Array:
	if id.begins_with("debug/"):
		return DebugScenes.formations()  # a menu debug scene (scripts/debug_scenes.gd)
	var m := SortieGen.load_mission(id)  # (a modular sortie's template: its compiled formations)
	if m.has("formations"):
		return m["formations"]
	return FORMATIONS


## An operation's nest comes to life: drawn, simulated, and it turns on the wing as they close.
func wake_nest(nest: int) -> void:
	for b in blobs:
		if int(b.get("nest", -1)) == nest and b.get("asleep", false):
			b["asleep"] = false
			if not (b["node"] as Node3D).visible:
				_pop_note(b, b["pos"])
			(b["node"] as Node3D).visible = true


## SEARCH AND DESTROY (scripts/sortie_hunt.gd): a group's formations on everyone's sensors (radar, the
## tactical map) or off them. A hidden formation the host moves isn't woken on a client by the move
## (apply_blobs): the hunt's own state says when it's awake and when it's been found (every machine).
func set_hidden(nest: int, hidden: bool) -> void:
	for b in blobs:
		if int(b.get("nest", -1)) == nest:
			b["hidden"] = hidden


## A lurking group's formations awake and its Laser-class real (every machine: StorySortie's "unlurk",
## a client cue): in `lasers` from now on, the ceiling and the sight lines theirs. Returns how many.
func unlurk(nest: int) -> int:
	var n := 0
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if int(b.get("nest", -1)) != nest or not b.get("lurk", false):
			continue
		b["lurk"] = false
		b["asleep"] = false
		(b["node"] as Node3D).visible = true
		for c in _lurking.duplicate():
			if int(bblob(c)) == bi:
				_lurking.erase(c)
				lasers.append(c)
				n += 1
	if authority and Net.online() and n > 0:  # (docs/MP_AUDIT.md 2: the WaveDirector's own calls never reached a guest; the story cue's does, twice then, harmlessly)
		Net.send_sortie_ev("bul", {"n": nest})
	return n


## One lurking formation awake and its Laser-class real (WaveDirector._late_tick: THE LATE LASER-CLASS, one at a time,
## where unlurk takes the whole group). Returns how many.
func unlurk_blob(bi: int) -> int:
	var b: Dictionary = blobs[bi]
	if not b.get("lurk", false):
		return 0
	b["lurk"] = false
	b["asleep"] = false
	(b["node"] as Node3D).visible = true
	var n := 0
	for c in _lurking.duplicate():
		if int(bblob(c)) == bi:
			_lurking.erase(c)
			lasers.append(c)
			n += 1
	if authority and Net.online():  # (docs/MP_AUDIT.md 2: THE LATE LASER-CLASS real on a guest too)
		Net.send_sortie_ev("bul", {"b": bi})
	return n


## THE LATE LASER-CLASS still to come in a group (lurking, "late"): the kill isn't over while there are (LaserNet.nest_state).
func late_pending(nest: int) -> int:
	var n := 0
	for c in _lurking:
		var b: Dictionary = blobs[bblob(c)]
		if int(b.get("nest", -1)) == nest and float(b.get("late", -1.0)) >= 0.0 and balive(c):
			n += 1
	return n


## Put a formation the wing has left far behind back to sleep: not drawn, not simulated (the
## bombers wake it again). Keeps what's alive-and-awake at once down to one herd's worth.
func sleep_blob(b: Dictionary) -> void:
	if b.get("asleep", false):
		return
	b["asleep"] = true
	(b["node"] as Node3D).visible = false
	var bi := blobs.find(b)
	for i in range(_active.size() - 1, -1, -1):
		var c: Dictionary = _active[i]
		if int(bblob(c)) == bi and not ((_fl[c["id"]] & F_LATCHED) != 0) and not c.has("swing"):
			if ((_fl[c["id"]] & F_AIR) != 0):
				_fl[c["id"]] &= ~F_AIR
				_set_flag(c, F_AIR, false)
				_lift[c["id"]] = 0.0
				_gz[c["id"]] = 0.0
				_set_lift(c, 0.0)
			elif SeawallSite.current != null:
				SeawallSite.current.let_go(c)
			_place(c)
			_active.remove_at(i)
			_gdel(int(c["id"]))
			_dormant.append(c)
			_rest_pose(c)  # (not simulated from now: standing, its wind-up and stride dropped; a Destroyer-class put to sleep mid wind-up lay in it for good, the stall watch's "state", ljv2_A_kitayama_4302)


## Living BETA in the formations that are awake (for --prof).
func awake_count() -> int:
	var n := 0
	for b in blobs:
		if not b.get("asleep", false):
			for c in b["creatures"]:
				if _alive[c["id"]] != 0:  # (the array, not the accessor: a static call per BETA is ~5x a read, perf 2026-12-08)
					n += 1
	return n


## A nest's formations (blob dictionaries).
func nest_blobs(nest: int) -> Array:
	return blobs.filter(func(b): return int(b.get("nest", -1)) == nest)


## Living Laser-class of one nest.
func nest_lasers(nest: int) -> Array:
	var out := []
	for c in lasers:
		if balive(c) and int(blobs[bblob(c)].get("nest", -1)) == nest:
			out.append(c)
	return out


static func swarm_mode() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--swarm="):
			return a.substr(8)
	return swarm_pref if swarm_pref in ["gd", "cpp"] else SWARM_DEFAULT


func _blap(acc: Array, k: int, t0: int) -> int:
	var now := Time.get_ticks_usec()
	acc[k] += now - t0
	return now


## Host, the first tick: the native step if it's wanted (or the parity test) and the dll is there.
func _nx_start() -> void:
	_nx_tried = true
	_spire = HiveSpireShape.foot()
	_rail_f = _rail_fields()
	_rail_near = RoadRails.NEAR if _spire == null else clampf(_spire.r_max * 0.9, 50.0, RoadRails.NEAR)  # (a small one: round it till closer in)
	if not (swarm_mode() == "cpp" or _nx_par):
		return
	var why := ""
	if not ClassDB.class_exists("SwarmCore"):
		why = "the native swarm (native/swarm/bin) isn't loaded: build it with tools/build_native.sh"
	elif not _sep_on:
		why = "--nosep (the native step has no all-pairs shouldering)"
	elif T_N != Terrain.N:
		why = "the terrain's grid isn't the one the step inlines"
	if why != "":
		LogBatch.out("SWARM NATIVE: off, the GDScript step runs (%s)" % why)
		if _nx_par:
			LogBatch.out("SWARM PARITY FAIL: no native step (%s)" % why)
			_nx_par = false
		return
	var core = ClassDB.instantiate("SwarmCore")
	if not core.bind(self, Terrain, _native_params()):
		LogBatch.out("SWARM NATIVE: off (bind failed), the GDScript step runs")
		return
	_nx = core
	if _nx.has_method("set_rails"):  # (THE ROAD RAILS: the BETA's way down a city's big roads, in the C++ step too)
		_nx.set_rails(_rail_f, RoadRails.CELL, _rail_near, CityNav.CLEAR)
	native_on = not _nx_par
	# (the rounds' trace in C++ too: Swarm.trace / _trace_mass, docs/native_swarm.md "The trace"; --trace=gd: the GDScript's)
	if native_on and not "--trace=gd" in OS.get_cmdline_user_args() and core.has_method("trace_bind") and core.trace_bind(_native_trace_params()):
		_nx_tr = core
	if _prof_on and core.has_method("set_prof"):
		core.set_prof(true)  # (--prof: the native step's own breakdown, SWARM NATIVE PROF with SWARM per tick)
	# (THE GAME ACROSS CORES: the step and the building push split over the worker threads; --threads=off the old passes)
	_mt_on = native_on and mt and core.has_method("step_mt")
	_mt_step = _mt_on and mt_step
	if _mt_on:
		core.set_mt(true, _tverify, mt_chunks, _mt_step)
	if native_on:
		LogBatch.out("SWARM THREADS: %s" % (("on, %s over up to %d threads%s" % ["the building push and the step" if _mt_step else "the building push", mt_chunks, ", each pass verified on one thread" if _tverify else ""]) if _mt_on else "off, the passes on the main thread"))
	LogBatch.out("SWARM NATIVE: %s" % ("the parity test: the GDScript step runs, the native one shadows it" if _nx_par else "on, the C++ step runs"))


## The rails the BETA go by (both steps): round a Hive's spire first, then the cities' big roads.
func _rail_fields() -> Array:
	var out: Array = [_spire.field] if _spire != null else []
	if not CityNav._no_rails:
		out.append_array(RoadRails.fields())
	return out


## The constants the native step uses (read once at bind: tuned here, never in the C++).
func _native_params() -> Dictionary:
	var di: Dictionary = KINDS["destroyer"]
	return {"LOD_CLOSE": LOD_CLOSE, "LOD_NEAR": LOD_NEAR, "LOD_FAR": LOD_FAR, "LOD_BUSY": LOD_BUSY, "D_ACTIVE_R": D_ACTIVE_R,
		"GLIDE_R": GLIDE_R, "GLIDE_NO": GLIDE_NO, "D_CHARGE_R": D_CHARGE_R, "D_VG_ARRIVE": D_VG_ARRIVE, "SHIELD_BREAK": SHIELD_BREAK, "SHIELD_D_BREAK": SHIELD_D_BREAK, "D_BLOCK_T": D_BLOCK_T, "D_BLOCK_DECAY": D_BLOCK_DECAY,
		"ATTN_LOSE_R": ATTN_LOSE_R, "ATTN_RUSH": ATTN_RUSH, "ATTN_PICK_R": ATTN_PICK_R, "ATTN_CREEP_V": ATTN_CREEP_V,
		"HERD_SETTLE": HERD_SETTLE, "ATTN_FLANK_R": ATTN_FLANK_R, "T_RING_MIN": T_RING_MIN, "T_RING_MAX": T_RING_MAX, "HANG_D": HANG_D, "LEAP_EAGER_X": LEAP_EAGER.x,
		"LEAP_EAGER_Y": LEAP_EAGER.y, "LEAP_NERVE_D": LEAP_NERVE_D, "ATTN_LEAP_D": ATTN_LEAP_D, "LEAP_MIN_D": LEAP_MIN_D,
		"LEAP_HIGH_AGL": LEAP_HIGH_AGL, "ATTN_LEAP_RATE": ATTN_LEAP_RATE, "LEAP_RISE_MAX": LEAP_RISE_MAX, "LATCH_R": LATCH_R,
		"BODY_Y": BODY_Y, "G_CONTACT_R": G_CONTACT_R, "SWING_START_AGL": SWING_START_AGL, "SWING_START_R": SWING_START_R,
		"G_DASH_MIN": minf(G_DASH_MIN, G_POUNCE_MIN), "G_DASH_MAX": maxf(G_DASH_MAX, G_POUNCE_MAX), "BT_WRAP": BT_WRAP, "G_GUARD_ADV": G_GUARD_ADV,
		"G_GUARD_HOLD": G_GUARD_HOLD, "G_SLOT_SETTLE": G_SLOT_SETTLE, "ATTN_CREEP_STOP": ATTN_CREEP_STOP,
		"ATTN_CREEP_MAX": ATTN_CREEP_MAX, "ATTN_LEAD": ATTN_LEAD, "ATTN_GAIN": ATTN_GAIN, "ATTN_D_HOME": ATTN_D_HOME,
		"D_WIND_V": D_WIND_V, "D_WEAVE_NEAR": D_WEAVE_NEAR, "D_WEAVE_DEG": D_WEAVE_DEG, "D_SWING_T": D_SWING_T,
		"D_BLOCK_SWING": D_BLOCK_SWING, "D_CRAWL": D_CRAWL, "D_CHARGE_ARC": D_CHARGE_ARC, "ATTN_D_TURN_K": ATTN_D_TURN_K,
		"ATTN_D_BRAKE_K": ATTN_D_BRAKE_K, "D_CRUSH_V": D_CRUSH_V, "LASER_FOLLOW_V": LASER_FOLLOW_V, "LASER_TURN": LASER_TURN,
		"G_BRACE_Z": G_BRACE_Z, "G_PIN_Z": G_PIN_Z, "G_RUN_Z": G_RUN_Z, "RAM_AGL": RAM_AGL,
		"DI_BRAKE": float(di["brake"]), "DI_TURN": float(di["turn"]), "DI_TURN_SLOW": float(di["turn_slow"]), "DI_H": float(di["h"]),
		"DI_LEN": float(di["len"]), "DI_R": float(di["r"]), "DI_SPEED": float(di["speed"]), "DI_ACCEL": float(di["accel"]),
		"DI_ACCEL_TOP": float(di["accel_top"]), "DI_INFO": di, "D_OLD_ACCEL": _d_old,
		"D_MX_A": D_MX_A, "D_MX_HOLD": D_MX_HOLD, "D_STAGGER_T": D_STAGGER_T, "D_FLINCH_T": D_FLINCH_T, "D_MX_A0": D_MX_A0,
		"D_MX_T0": D_MX_T0, "G_VAT": _G_VAT, "new_look": new_look, "T_N": T_N, "T_HALF": T_HALF, "T_CELL": T_CELL,
		"SLOT_BASE": Allies.SLOT_BASE, "VANGUARD": _VANGUARD,
		"SEP_NEAR": SEP_NEAR, "SEP_TANK_NEAR": SEP_TANK_NEAR, "G_SEP": G_SEP, "GD_SEP": GD_SEP, "GT_SEP": GT_SEP, "T_SEP": T_SEP,
		"SEP_CELL_B": SEP_CELL_B, "SEP_CELL_T": SEP_CELL_T, "SEP_RATE": SEP_RATE, "SEP_T_RATE": SEP_T_RATE, "SEP_D_RATE": SEP_D_RATE,
		"SEP_MAX_V": SEP_MAX_V, "SEP_MIN_MOVE": SEP_MIN_MOVE, "M_TANK": M_TANK, "M_GRAPPLER": M_GRAPPLER, "M_DESTROYER": M_DESTROYER,
		"M_ANCHOR": M_ANCHOR, "SLOT_SIDESTEP": SLOT_SIDESTEP, "D_SPACING": D_SPACING, "D_BODY": D_BODY, "D_HARD_V": D_HARD_V,
		"SEP_HASH": SEP_HASH, "SEP_NEIGH_CAP": SEP_NEIGH_CAP, "SEP_TANK_EVERY": SEP_TANK_EVERY, "SEP_TANK_MAX": SEP_TANK_MAX}


## The constants the native trace uses (read once at trace_bind), by kind index (KIND_I).
func _native_trace_params() -> Dictionary:
	var hh := []
	var rr := []
	hh.resize(KIND_I.size())
	rr.resize(KIND_I.size())
	for k in KIND_I:
		hh[KIND_I[k]] = float(_HALF_H[k])
		rr[KIND_I[k]] = float(_RADIUS[k])
	return {"TRACE_REACH": TRACE_REACH, "TRACE_REACH_D": TRACE_REACH_D, "HALF_H": hh, "RADIUS": rr, "G_ABD_C": G_ABD_C,
		"G_ABD_R": G_ABD_R, "G_ABD_Y": 7.5 if BetaMeshes.grappler_v2_on() else 5.5, "D_BOXES": D_BOXES, "MASS_CELL": MASS_CELL}


## The slots' timer (was _separate's head; both steps run it first).
func _sep_slots(dt: float) -> void:
	_slot_t -= dt
	if _slot_t <= 0.0:
		_slot_t = SLOT_EVERY
		_assign_slots()


## With _activate: the active Grapplers and Tank-class (the separation's candidates).
## Only the ones near their prey (with SEP_LIST_MARGIN to close in before the next): the tick's
## gather then looks at a handful, not every individual.
func _sep_lists() -> void:
	_sep_g.clear()
	_sep_t.clear()
	for c in _active:
		var id: int = c["id"]
		var ki := _ki[id]
		if ki == K_GRAPPLER:
			if (_nd[id] < SEP_NEAR + SEP_LIST_MARGIN or ((_fx[c["id"]] & X_SP) != 0)) and (_alive[c["id"]] != 0):  # (THE SHIELDS: always, wherever their pilot is)
				_sep_g.append(c)
		elif ki == K_TANK:
			if _nd[id] < SEP_TANK_NEAR + SEP_LIST_MARGIN and (_alive[c["id"]] != 0):
				_sep_t.append(c)


func _d_anchor_list() -> void:
	_danc.clear()
	if _dact.is_empty() or not _sep_on:
		return
	if _dall_n != creatures.size():
		_dall_n = creatures.size()
		_dall = creatures.filter(func(c): return KIND_OF[_ki[c["id"]]] == "destroyer")
	_dcell.clear()
	for c in _dact:
		var p: Vector3 = _pos[c["id"]]
		_dcell[Vector2i(floori(p.x / D_ANCHOR_R), floori(p.z / D_ANCHOR_R))] = true
	for c in _dall:
		if not (_alive[c["id"]] != 0) or ((_fl[c["id"]] & F_LATCHED) != 0) or ((_fx[c["id"]] & X_INERT) != 0):
			continue
		var p: Vector3
		if (_det[c["id"]] != 0):
			if _dact.has(c):
				continue
			p = _pos[c["id"]]
		else:
			var b: Dictionary = blobs[_bl[c["id"]]]
			if b.get("asleep", false):
				continue
			p = (b["pos"] as Vector3) + _off[c["id"]]
		var cx := floori(p.x / D_ANCHOR_R)
		var cz := floori(p.z / D_ANCHOR_R)
		var near := false
		for gx in range(cx - 1, cx + 2):
			for gz in range(cz - 1, cz + 2):
				if _dcell.has(Vector2i(gx, gz)):
					near = true
					break
			if near:
				break
		if near:
			_danc.append(c)


func fell_trees(props) -> void:
	if not authority or props == null:
		return
	if _dall_n != creatures.size():
		_dall_n = creatures.size()
		_dall = creatures.filter(func(c): return bkind(c) == "destroyer")
	var tick := _tick
	# the active ones on the move (a few dozen at most), each every D_FELL_EVERY ticks
	for c: Dictionary in _dact:
		var id: int = c["id"]
		if (tick + id) % D_FELL_EVERY != 0 or _alive[id] == 0 or ((_fl[id] & F_LATCHED) != 0):  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
			continue
		var v := _v[id]
		if v < D_FELL_V:
			continue
		var yaw: float = _yaw[id]
		_fell_at(props, _pos[id], Vector3(-sin(yaw), 0.0, -cos(yaw)), v, D_FELL_EVERY / 60.0)
	# the ones in their formations' mass: a fifteenth of them a tick
	for i in range(tick % D_FELL_MASS_EVERY, _dall.size(), D_FELL_MASS_EVERY):
		var c: Dictionary = _dall[i]
		var id: int = c["id"]
		if _det[id] != 0 or _alive[id] == 0:
			continue
		var b: Dictionary = blobs[_bl[id]]
		if b.get("asleep", false):
			continue
		var mv: Vector3 = b.get("av", Vector3.ZERO)
		if not b.get("engaged", false) and (b["vel"] as Vector3).length() > mv.length():
			mv = b["vel"]
		mv.y = 0.0
		var v := mv.length()
		if v < D_FELL_V:
			continue
		var bp: Vector3 = b["pos"]
		var off: Vector3 = _off[id]
		var p := Vector3(bp.x + off.x, 0.0, bp.z + off.z)
		p.y = Terrain.height(p.x, p.z)
		_fell_at(props, p, mv / v, v, D_FELL_MASS_EVERY / 60.0)


func _fell_at(props, p: Vector3, dir: Vector3, v: float, dt: float) -> void:
	for tid in props.trees_at(p, D_FELL_R, D_FELL_TOP):
		if props.break_prop(tid, dir, v):
			Net.send_prop_break(Props.net_code(tid, dir))
			d_felled += 1
	# THE CHARGE THROUGH A TOWN (the Developer 2026-11-19: "run through smaller houses, but bigger buildings they leave
	# alone in the initial rampage because they would take a while to smash"): a house, a shop, a shed, a works shed in
	# its way comes down under it the same way (the sturdy ones it goes round: _sturdy_push)
	for hid in props.houses_at(p, D_HOUSE_R, D_FELL_TOP):
		if props.break_prop(hid, dir, v):
			Net.send_prop_break(Props.net_code(hid, dir))
			d_houses += 1
	# THE CITY GOES DOWN (props_state.gd): a sturdy block, not a BIG one, at its face takes its shoving (v x dt m) and comes
	# down at shove_need; the push still slides it along the face meanwhile
	if Props.dd_blocks and not props.sturdy.is_empty():
		for bid in props.blocks_at(p, D_BLOCK_R, D_FELL_TOP):
			var sh: float = float(_d_shove.get(bid, 0.0)) + v * dt
			if sh < props.shove_need(bid):
				_d_shove[bid] = sh
				continue
			_d_shove.erase(bid)
			if props.break_prop(bid, dir, v):
				Net.send_prop_break(Props.net_code(bid, dir))
				d_blocks += 1


## THE STURDY BUILDINGS IN THE WAY (the Developer 2026-11-19: "bigger buildigns they leave alone in the initial rampage"):
## every BETA on the ground (not a Laser-class, nor one latched on or in the air) inside a standing sturdy building's turned
## footprint, grown by its body (_RADIUS x 0.7, as _solid_push), is put back out of the nearer side, so a charge slides
## along the block's face and on down the street; a Destroyer-class square on loses the speed it had into the wall.
## _st_cells: this swarm's own 32 m grid cells -> the sturdy buildings whose footprints, grown by the biggest body's push
## radius, reach into each (built once a map: _st_build), so a BETA is tried against the few blocks round its own cell,
## and only the cells with BETA in them are looked at (it went through every building cell's 5 x 5 swarm cells,
## a body tried by up to four of them: 13 ms a tick for 800 BETA in the CITY LAB).
var _st_cells := {}
var _st_props = null
var _st_n := -1
var _st_box := Rect2i()  # the grid cells the sturdy blocks' cells span (_sturdy_push looks at BETA cells inside it only)
var _st_keys: Array = []  # the BETA cells inside _st_box, gathered every ST_SCAN ticks
const ST_SCAN := 8
var _st_c := PackedFloat32Array()  # per sturdy id slot: centre x, z, cos, sin, hx, hz


func _st_build(props) -> void:
	_st_props = props
	_st_n = props.sturdy.size()
	_st_cells = {}
	var rmax := 0.0
	for k in _RADIUS:
		rmax = maxf(rmax, float(_RADIUS[k]) * 0.7)
	_st_c.resize(props.tree_solids.size() * 6)
	for bid: int in props.sturdy:
		var box: AABB = props.tree_solids[bid]
		var bc := box.get_center()
		var a: float = props.prop_yaw[bid]
		var o := bid * 6
		_st_c[o] = bc.x
		_st_c[o + 1] = bc.z
		_st_c[o + 2] = cos(a)
		_st_c[o + 3] = sin(a)
		_st_c[o + 4] = float(props.prop_hx[bid])
		_st_c[o + 5] = float(props.prop_hz[bid])
		for gz in range(floori((box.position.z - rmax) / 32.0), floori((box.end.z + rmax) / 32.0) + 1):
			for gx in range(floori((box.position.x - rmax) / 32.0), floori((box.end.x + rmax) / 32.0) + 1):
				var kk := Vector2i(gx, gz)
				if not _st_cells.has(kk):
					_st_cells[kk] = []
				(_st_cells[kk] as Array).append(bid)
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := Vector2i(-(1 << 30), -(1 << 30))
	for kk: Vector2i in _st_cells:
		lo = lo.min(kk)
		hi = hi.max(kk)
	_st_box = Rect2i(lo, hi - lo + Vector2i.ONE) if not _st_cells.is_empty() else Rect2i()
	_st_rk.resize(KIND_I.size())
	for kn in KIND_I:
		_st_rk[int(KIND_I[kn])] = float(_RADIUS.get(kn, 0.0))


func _sturdy_push() -> void:
	var props = Game.props
	if props == null or props.sturdy.is_empty():
		return
	if props != _st_props or props.sturdy.size() != _st_n:
		_st_build(props)
	# (the cells with BETA in them inside the blocks' span, gathered every ST_SCAN ticks (a BETA cell newly in it waits that long:
	# ~3 m at a run, inside the blocks' cells' margin); the whole map's ~1000-1400 BETA cells were walked every tick for the
	# town's few dozen BETA, 0.3-1.2 ms, THE SEAWALL late on (perf pass 2026-12-05). Or the blocks' own cells, if fewer.)
	var keys: Array
	if _grid.size() < _st_cells.size():
		if Engine.get_physics_frames() % ST_SCAN == 0 or _st_keys.is_empty():
			_st_keys.clear()
			for k: Vector2i in _grid:
				if _st_box.has_point(k):
					_st_keys.append(k)
		keys = _st_keys
	else:
		keys = _st_cells.keys()
	# The tests find the contacts first (SwarmCore.sturdy_hits in C++: THE SEAWALL's breach and exit, hundreds of BETA in the
	# town, were 2.8 ms a tick of them in GDScript, perf pass 2026-12-05; --sturdy-gd the GDScript's own, --sturdy-parity both,
	# compared), then each push is applied here in order, the Destroyer-class's swing with it.
	var hq := Hitch.ts()  # (--cpuprof: sep.st_hits / sep.st_apply, the tests and the pushes)
	if _mt_on and _st_native and _st_apply_native and not _st_parity:
		# (THE GAME ACROSS CORES: the tests and the pushes in one, the cells split over the worker threads)
		d_walled += _nx.sturdy_push_mt(keys, _grid, _st_cells, _st_c, props.broken, _st_rk, D_WALL_BRAKE, ST_QUIET_PUSH * ST_QUIET_PUSH, _st_every)
		Hitch.lap2("sep.st_mt", hq)
		if Hitch.sub and Hitch.on:
			Hitch.add_s("sep.st_fork", int(_nx.get_mt_fork_us()))
			Hitch.add_s("sep.st_replay", int(_nx.get_mt_replay_us()))
		return
	var hits: Array
	if _st_native and _nx != null and native_on:
		hits = _nx.sturdy_hits(keys, _grid, _st_cells, _st_c, props.broken, _st_rk)
		if _st_parity:
			_st_compare(hits, _st_hits_gd(keys, props.broken))
	else:
		hits = _st_hits_gd(keys, props.broken)
	hq = Hitch.lap2("sep.st_hits", hq)
	# (stage 2: the pushes applied in C++ too, SwarmCore.sturdy_apply: _st_apply was 1.5 ms a tick through THE SEAWALL's breach;
	# _st_apply, below, is the GDScript step's own: --swarm=gd)
	if _st_apply_native and _nx != null and native_on and not hits.is_empty():
		d_walled += _nx.sturdy_apply(hits, _st_c, D_WALL_BRAKE, ST_QUIET_PUSH * ST_QUIET_PUSH, _st_every)
	else:
		for i in range(0, hits.size(), 3):
			_st_apply(hits[i], int(hits[i + 1]), hits[i + 2])
	Hitch.lap2("sep.st_apply", hq)


static var _st_native := not ("--sturdy-gd" in OS.get_cmdline_user_args()) and ClassDB.class_has_method("SwarmCore", "sturdy_hits")
static var _st_parity := "--sturdy-parity" in OS.get_cmdline_user_args()
static var _st_apply_native := ClassDB.class_has_method("SwarmCore", "sturdy_apply")
static var _st_every := "--sturdy-every" in OS.get_cmdline_user_args()  # (tests: the push every tick, as before 2026-12-05)
const ST_QUIET_PUSH := 0.6  # m: a smaller push on a fighter isn't drawn till its own next step
var _st_rk := PackedFloat64Array()  # KIND_I -> _RADIUS (the C++ tests' radii: 64-bit, as the GDScript's own float(_RADIUS[k]))
var _st_par := [0, 0]  # (--sturdy-parity) ticks compared, ticks different


## Every BETA in the cells overlapping a sturdy block, as [c, block, push] triples in the order they'd be pushed (a BETA's
## later blocks tested where its earlier pushes put it). SwarmCore.sturdy_hits is the same in C++.
func _st_hits_gd(keys: Array, broken: PackedByteArray, cells := _st_cells, sc := _st_c, rk := _st_rk) -> Array:
	var out := []
	for k: Vector2i in keys:
		var ids = cells.get(k)
		if ids == null:
			continue
		var cell = _grid.get(k)
		if cell == null or (cell as Array).is_empty():
			continue
		for c: Dictionary in cell:
			if not (_alive[c["id"]] != 0):
				continue
			var id: int = c["id"]
			if _ki[id] == K_LASER or (_fl[id] & (F_LATCHED | F_AIR)) != 0:
				continue
			var p: Vector3 = _pos[c["id"]]
			var r := float(rk[_ki[c["id"]]]) * 0.7
			for bid: int in ids:
				if broken[bid] != 0:
					continue
				var o := bid * 6
				var ca := sc[o + 2]
				var sa := sc[o + 3]
				var rx := p.x - sc[o]
				var rz := p.z - sc[o + 1]
				var lx := rx * ca - rz * sa
				var lz := rx * sa + rz * ca
				var px := r - (absf(lx) - sc[o + 4])
				var pz := r - (absf(lz) - sc[o + 5])
				if px <= 0.0 or pz <= 0.0:
					continue
				var ox := signf(lx) * px if px < pz else 0.0
				var oz := signf(lz) * pz if px >= pz else 0.0
				var push := Vector3(ox * ca + oz * sa, 0.0, -ox * sa + oz * ca)
				p += push
				out.append(c)
				out.append(bid)
				out.append(push)
	return out


## One contact's push: out of the block, on the ground; a Destroyer-class square on it loses its speed into the face
## (D_WALL_BRAKE a second), glancing it runs on along it; either way it swings off along the face for the nearer corner
## (_charge's swing, as round another Destroyer-class: dsw, dsd), and on round the block into the street.
func _st_apply(c: Dictionary, bid: int, push: Vector3, sc := _st_c) -> void:
	if not (_alive[c["id"]] != 0):
		return
	var id: int = c["id"]
	var p: Vector3 = _pos[c["id"]] + push
	p.y = Terrain.height(p.x, p.z)
	_pos[c["id"]] = p
	if _ki[id] == K_DESTROYER:
		var bc := Vector3(sc[bid * 6], 0.0, sc[bid * 6 + 1])
		var y := float(_yaw[c["id"]])
		var fw := Vector3(-sin(y), 0.0, -cos(y))
		var nrm := push.normalized()
		var into := -fw.dot(nrm)
		var v := _v[c["id"]]
		if into > 0.0 and v > 0.0:
			_vset(c, maxf(v * (1.0 - into * D_WALL_BRAKE * Engine.time_scale / Engine.physics_ticks_per_second), 0.0))
		var tang := fw - nrm * fw.dot(nrm)
		if tang.length() < 0.35:
			tang = Vector3(p.x - bc.x, 0.0, p.z - bc.z)  # (square on: for the end of the face it's nearer)
			tang -= nrm * tang.dot(nrm)
		c["dsd"] = 1.0 if Vector3(-cos(y), 0.0, sin(y)).dot(tang) > 0.0 else -1.0
		c["dsw"] = _herd_t + D_SWING_T
		d_walled += 1
	if _ki[id] != K_DESTROYER and (_det[c["id"]] != 0) and push.length_squared() < ST_QUIET_PUSH * ST_QUIET_PUSH and not _st_every:
		# (a fighter nudged out a little: its grid cell now, its drawing at its own next step's _place, not a second
		# set_instance_transform this tick; perf pass 2026-12-05, sep.st_apply 0.5 ms a go through THE SEAWALL's breach)
		if _gin[id] != 0:
			_gput(c, id, p)
	elif _ki[id] != K_DESTROYER or _v[c["id"]] < 1.0:
		_place(c, false)
	elif _gin[id] != 0:
		_gput(c, id, p)


## A HIVE's SPIRE IN THE WAY (spire_foot.gd): the rails take them round it; the ones up against the rock all the same (a prey close by, the
## crowd's press, a charge) are put back out of its outline's boxes by the sturdy buildings' own tests and pushes. Only the spire's
## cells with BETA in them, looked for every ST_SCAN ticks: nobody at the rock, nothing asked.
var _sp_keys: Array = []
var _sp_deep := 0
var _sp_rk := PackedFloat64Array()  # _st_rk's, for the rock
var spire_out := 0  # (tests: BETA found deep in the rock and put out at its face)


func _spire_push() -> void:
	var tick := Engine.get_physics_frames()
	if tick % ST_SCAN == 0:
		_sp_keys.clear()
		for k: Vector2i in _spire.cells:
			var cell = _grid.get(k)
			if cell != null and not (cell as Array).is_empty():
				_sp_keys.append(k)
	# (deep in it, where the boxes don't push: a leap's landing, a mass's member let go inside. A sixteenth of its cells every other tick)
	_sp_deep = (_sp_deep + 1) % 16
	for i in range(_sp_deep, _spire.deep.size(), 16):
		var cell = _grid.get(_spire.deep[i])
		if cell == null or (cell as Array).is_empty():
			continue
		for c: Dictionary in (cell as Array).duplicate():
			var id: int = c["id"]
			var p := _pos[id]
			if _alive[id] == 0 or (_fl[id] & (F_LATCHED | F_AIR)) != 0 or _spire.depth(p.x, p.z) < _spire.DEEP:
				continue
			var q := _spire.out_of(Vector2(p.x, p.z), float(_RADIUS[KIND_OF[_ki[id]]]))
			_pos[id] = Vector3(q.x, Terrain.height(q.x, q.y), q.y)
			_glide_reset(id)
			_place(c)
			spire_out += 1
	if _sp_keys.is_empty():
		return
	if _sp_rk.is_empty():
		_sp_rk.resize(KIND_I.size())
		for kn in KIND_I:
			_sp_rk[int(KIND_I[kn])] = float(_RADIUS.get(kn, 0.0))
		_sp_rk[K_DESTROYER] = HiveSpireShape.Foot.D_REACH / 0.7  # (its 36 m body's head off the rock, not its middle's circle)
	if _mt_on and _st_native and _st_apply_native:
		d_walled += _nx.sturdy_push_mt(_sp_keys, _grid, _spire.cells, _spire.boxes, _spire.whole, _sp_rk, D_WALL_BRAKE, ST_QUIET_PUSH * ST_QUIET_PUSH, _st_every)
		return
	var hits: Array
	if _st_native and _nx != null and native_on:
		hits = _nx.sturdy_hits(_sp_keys, _grid, _spire.cells, _spire.boxes, _spire.whole, _sp_rk)
	else:
		hits = _st_hits_gd(_sp_keys, _spire.whole, _spire.cells, _spire.boxes, _sp_rk)
	if _st_apply_native and _nx != null and native_on and not hits.is_empty():
		d_walled += _nx.sturdy_apply(hits, _spire.boxes, D_WALL_BRAKE, ST_QUIET_PUSH * ST_QUIET_PUSH, _st_every)
	else:
		for i in range(0, hits.size(), 3):
			_st_apply(hits[i], int(hits[i + 1]), hits[i + 2], _spire.boxes)


## (--sturdy-parity) the C++ contacts against the GDScript's, the same tick, before either is applied.
func _st_compare(a: Array, b: Array) -> void:
	_st_par[0] += 1
	var same := a.size() == b.size()
	if same:
		for i in range(0, a.size(), 3):
			if int((a[i] as Dictionary)["id"]) != int((b[i] as Dictionary)["id"]) or int(a[i + 1]) != int(b[i + 1]) or (a[i + 2] as Vector3).distance_to(b[i + 2]) > 0.001:
				same = false
				break
	if not same:
		_st_par[1] += 1
		if _st_par[1] <= 3:
			LogBatch.out("STURDY PARITY DIFF tick %d: C++ %d contacts, GDScript %d" % [Engine.get_physics_frames(), a.size() / 3, b.size() / 3])
	if _st_par[0] % 600 == 0:
		LogBatch.out("STURDY PARITY %s: %d ticks compared, %d different" % ["PASS" if _st_par[1] == 0 else "FAIL", _st_par[0], _st_par[1]])


## Two Destroyer-class bodies overlapping (i's offset from j: dx, dz, inside D_BODY): the overlap out by their
## masses (an anchor doesn't move), and the closing speed given up.
func _d_contact(i: int, j: int, dx: float, dz: float) -> void:
	var l := sqrt(dx * dx + dz * dz)
	var nx := 1.0
	var nz := 0.0
	if l > 0.01:
		nx = dx / l
		nz = dz / l
	else:
		var a := float(i * 7 + j * 13)
		nx = cos(a)
		nz = sin(a)
	var pen := D_BODY - l
	var mi := _sm[i]
	var mj := _sm[j]
	if not trace_ids.is_empty() and (trace_ids.has(int(_sc[i]["id"])) or trace_ids.has(int(_sc[j]["id"]))):
		LogBatch.out("STALLTRACE body contact #%d (sev %.0f%s) with #%d (sev %.0f%s), %.1f m" % [int(_sc[i]["id"]), _sev[i], " anchor" if i >= _sn_anc else "",
			int(_sc[j]["id"]), _sev[j], " anchor" if j >= _sn_anc else "", l])
	var si := mj / (mi + mj)
	var sj := mi / (mi + mj)
	if _sev[j] == 0.0:
		si = 1.0  # (the other isn't stepped this tick, far off on the think-rate LOD: this one takes the whole overlap)
	if _sev[i] == 0.0:
		sj = 1.0
	if _sev[i] > 0.0:
		_sdx[i] += nx * pen * si
		_sdz[i] += nz * pen * si
	if _sev[j] > 0.0:
		_sdx[j] -= nx * pen * sj
		_sdz[j] -= nz * pen * sj
	# closing speed along the line between them (n points from j to i)
	var ci: Dictionary = _sc[i]
	var cj: Dictionary = _sc[j]
	var vi := _v[ci["id"]] if i < _sn_anc else 0.0
	var vj := _v[cj["id"]] if j < _sn_anc else 0.0
	var yi := float(byaw(ci))
	var yj := float(byaw(cj))
	var ti := vi * (sin(yi) * nx + cos(yi) * nz)  # (i's forward is (-sin, -cos): toward j is -n)
	var tj := -vj * (sin(yj) * nx + cos(yj) * nz)
	var closing := ti + tj
	if closing > 0.0:
		if ti > 0.0:
			_sbrk[i] = maxf(_sbrk[i], minf(ti, closing * si * 2.0))
		if tj > 0.0:
			_sbrk[j] = maxf(_sbrk[j], minf(tj, closing * sj * 2.0))


## One pair (participants i, j) closer than sep: each pushed off the other by the other's share
## of their masses.
## (dx, dz: i's offset from j, already found to be inside sep)
func _sep_pair(i: int, j: int, sep: float, rate: float, dx: float, dz: float) -> void:
	var ei := _sev[i]
	var ej := _sev[j]
	if (ei == 0.0 and ej == 0.0) or _scnt[i] >= SEP_NEIGH_CAP or _scnt[j] >= SEP_NEIGH_CAP:
		return
	var l := sqrt(dx * dx + dz * dz)
	if l < 0.01:
		# (on the very same spot: apart along a direction of their own)
		var a := float(i * 7 + j * 13)
		dx = cos(a)
		dz = sin(a)
		l = 0.0
	else:
		dx /= l
		dz /= l
	var mi := _sm[i]
	var mj := _sm[j]
	if (_sk[i] == K_DESTROYER) != (_sk[j] == K_DESTROYER):
		# A Destroyer-class against a Grappler: the Grappler gives way, even mid-swing or knocked down (as an anchor
		# it held a charging Destroyer-class nose-on for good, its stride running on the spot: bugs 2026-10-25, the
		# stall watch's "spot", coast seed 3150510982 t 97)
		mi = M_DESTROYER if _sk[i] == K_DESTROYER else minf(mi, M_GRAPPLER)
		mj = M_DESTROYER if _sk[j] == K_DESTROYER else minf(mj, M_GRAPPLER)
	var push := (sep - l) / (mi + mj)
	if not trace_ids.is_empty():
		for q in [i, j]:
			var tc: Dictionary = _sc[q]
			if trace_ids.has(int(tc["id"])):
				var oc: Dictionary = _sc[j if q == i else i]
				LogBatch.out("STALLTRACE #%d pair with #%d %s (mass %.0f, fl %d, %s) at %.1f m (sep %.1f)" % [int(tc["id"]), int(oc["id"]), bkind(oc), _sm[j if q == i else i],
					_fl[int(oc["id"])], "anchor" if (j if q == i else i) >= _sn_anc and (j if q == i else i) < _sn_b else "mover", l, sep])
	var pi := push * mj * minf(1.0, rate * ei)  # (each side: its share, by the other's mass, x its ticks' worth)
	var pj := push * mi * minf(1.0, rate * ej)
	_sdx[i] += dx * pi
	_sdz[i] += dz * pi
	_sdx[j] -= dx * pj
	_sdz[j] -= dz * pj
	_scnt[i] += 1
	_scnt[j] += 1
	_sep_pairs += 1


## The prey a Grappler hunts (as _behave picks it: the strongest draw, or its story prey).
func _sep_prey(c: Dictionary, id: int) -> int:
	var pos: Vector3 = bpos(c)
	if _fl[id] & F_PREY:
		return _tobj.find(c.get("prey"))
	var ti := -1
	var bk := INF
	var cl := _atk[id] - 1 if _attn_on else -2
	for j in _tn:
		if cl != -2 and _tpil[j] != 0 and _tslot[j] != cl:
			continue  # (a pilot it has no claim on: it isn't closing on it, _attend)
		var kk := Vector2(_tpx[j] - pos.x, _tpz[j] - pos.z).length() * _tw[j]
		if kk < bk:
			bk = kk
			ti = j
	return ti


## Every SLOT_EVERY: the Grapplers closing on each prey take their slots on the rings round it.
func _assign_slots() -> void:
	var prev := _slots
	_slots = {}
	_slot_p = {}
	if not _sep_on or _tn == 0:
		for id in prev:
			_slot_default(int(id))
		return
	var keys: Array = []  # per prey: PackedFloat64Array of (distance cm x 2^17 + id)
	keys.resize(_tn)
	for c: Dictionary in _sep_g:
		var id: int = c["id"]
		if not (_alive[c["id"]] != 0) or (_fl[id] & F_LATCHED) != 0:
			continue
		var ti := _sep_prey(c, id)
		if ti < 0:
			continue
		var pos: Vector3 = _pos[c["id"]]
		var d := Vector2(_tpx[ti] - pos.x, _tpz[ti] - pos.z).length()
		if d > SLOT_ENGAGE:
			continue
		if int(prev.get(id, -1)) == 0:
			d = maxf(d - SLOT_KEEP, 0.0)  # (in the first ring already: it keeps its place)
		if keys[ti] == null:
			keys[ti] = PackedFloat64Array()
		var arr: PackedFloat64Array = keys[ti]
		arr.append(floorf(d * 100.0) * 131072.0 + id)
		keys[ti] = arr
	var ring_ids := PackedInt32Array()
	var ring_a := PackedFloat64Array()
	var ak := PackedFloat64Array()
	for ti in _tn:
		if keys[ti] == null:
			continue
		var arr: PackedFloat64Array = keys[ti]
		arr.sort()
		var tx := _tpx[ti]
		var tz := _tpz[ti]
		var k := 0
		var ring := 0
		while k < arr.size():
			var r := SLOT_R + SLOT_GAP * ring
			var th := 2.0 * asin(minf(G_SEP * 0.5 / r, 1.0))  # the angle G_SEP apart on it
			var cap := mini(int(TAU / th), 63)
			ring_ids.clear()
			ak.clear()
			var m := 0
			while k < arr.size() and m < cap:
				var id := int(arr[k]) & 131071
				k += 1
				var p: Vector3 = bpos(creatures[id] as Dictionary)
				var a := atan2(p.x - tx, p.z - tz)
				ring_ids.append(id)
				ak.append(floorf((a + PI) * 1000.0) * 64.0 + m)
				m += 1
			ak.sort()  # round the ring by bearing
			ring_a.resize(m)
			var sid := PackedInt32Array()
			sid.resize(m)
			for q in m:
				var mi := int(ak[q]) & 63
				sid[q] = ring_ids[mi]
				ring_a[q] = (ak[q] - mi) / 64.0 / 1000.0 - PI
			# Spread them round it, each keeping near the bearing it came in on.
			if m > 1:
				for it in 8:
					var moved := false
					for q in m:
						var q2 := (q + 1) % m
						var gap := ring_a[q2] - ring_a[q] + (TAU if q2 == 0 else 0.0)
						if gap < th:
							var s := (th - gap) * 0.5 + 0.0001
							ring_a[q] -= s
							ring_a[q2] += s
							moved = true
					if not moved:
						break
			for q in m:
				var id := sid[q]
				_rgx[id] = r * sin(ring_a[q])
				_rgz[id] = r * cos(ring_a[q])
				_slots[id] = ring
				_slot_p[id] = _tobj[ti]
			ring += 1
	for id in prev:
		if not _slots.has(id):
			_slot_default(int(id))


## Back to its own spot round the prey (as _soa_add set it).
func _slot_default(id: int) -> void:
	var ang := float(id) * 2.399
	var r := float(KINDS["grappler"]["r"]) + 2.0
	_rgx[id] = cos(ang) * r
	_rgz[id] = sin(ang) * r


func _activate_lasers() -> void:
	var lbi := -1
	var near := false  # (its formation is awake and a target is in reach of some place in it: "er", worked out once a run)
	var b: Dictionary
	var bp := Vector3.ZERO
	for c in lasers:
		var id: int = c["id"]
		if _det[id] != 0 or _alive[id] == 0:
			continue
		var bi := _bl[id]
		if bi != lbi:
			lbi = bi
			b = blobs[bi]
			bp = b["pos"]
			near = false
			if not b.get("asleep", false):
				var reach := LASER_ACTIVE_R + float(b["er"]) + 1.0
				for t in targets:
					var tp: Vector3 = t.sim_pos
					if (tp.x - bp.x) * (tp.x - bp.x) + (tp.z - bp.z) * (tp.z - bp.z) < reach * reach:
						near = true
						break
		if not near:
			continue
		var off: Vector3 = _off[id]
		var wx := bp.x + off.x
		var wz := bp.z + off.z
		for t in targets:
			var sp: Vector3 = t.sim_pos
			if (sp.x - wx) * (sp.x - wx) + (sp.z - wz) * (sp.z - wz) < LASER_ACTIVE_R * LASER_ACTIVE_R:
				_det[c["id"]] = 1
				_pos[c["id"]] = Vector3(wx, Terrain.height(wx, wz), wz)  # (on the ground where it stands, not at its formation's middle: bugs 2026-10-25)
				_active.append(c)
				b["pinned"].append(c)
				break


static func _pilot_t(t) -> bool:
	return not (t is Dictionary) and "slot" in t and int(t.slot) > 0 and int(t.slot) < Allies.SLOT_BASE


## The line's points, from the defences' trench sections (one per LINE_PT_GAP m at most).
func set_line(pts: PackedVector3Array) -> void:
	line_pts.clear()
	for q in pts:
		var v := Vector2(q.x, q.z)
		var far := true
		for o in line_pts:
			if o.distance_squared_to(v) < LINE_PT_GAP * LINE_PT_GAP:
				far = false
				break
		if far:
			line_pts.append(v)


## A Destroyer-class (id) at (x, z)'s vanguard goal: [x, z, distance, the line or a unit?] (THE GENERAL ATTACK above).
## Reads only _dg_pil / _dg_unit (the pilots up and the allied units alive, packed by _dg_prepare) and line_pts
## through its grid: safe on a worker thread. (_d_goal_ref: the same answer the plain way, for --tverify.)
func _d_goal(x: float, z: float, id: int) -> Array:
	var r2 := D_VANGUARD_R * D_VANGUARD_R
	# The objective: the nearest line point or allied unit in reach.
	var obj := [0.0, 0.0, INF, true]
	var bd := r2
	if not line_pts.is_empty():
		var cx := floori(x / D_VANGUARD_R)
		var cz := floori(z / D_VANGUARD_R)
		var cand := PackedInt32Array()
		for gx in range(cx - 1, cx + 2):
			for gz in range(cz - 1, cz + 2):
				var cell = _lp_grid.get(Vector2i(gx, gz))
				if cell != null:
					cand.append_array(cell)
		if cand.size() > 1:
			cand.sort()
		for i in cand:
			var q := line_pts[i]
			var dd := (q.x - x) * (q.x - x) + (q.y - z) * (q.y - z)
			if dd < bd:
				bd = dd
				obj = [q.x, q.y, 0.0, true]
	var ul := _dg_unit
	for o in range(0, ul.size(), 2):
		var dd := (ul[o] - x) * (ul[o] - x) + (ul[o + 1] - z) * (ul[o + 1] - z)
		if dd < bd:
			bd = dd
			obj = [ul[o], ul[o + 1], 0.0, true]
	obj[2] = sqrt(bd) if bd < r2 else INF
	if _dgoal_old:
		# (--dgoal-old, the A/B for DGOAL CHECK: the old rule, the nearest of the pilots and the line)
		for o in range(0, _dg_pil.size(), 2):
			var dp := sqrt((_dg_pil[o] - x) * (_dg_pil[o] - x) + (_dg_pil[o + 1] - z) * (_dg_pil[o + 1] - z))
			if dp < float(obj[2]) and dp < D_VANGUARD_R:
				obj = [_dg_pil[o], _dg_pil[o + 1], dp, false]
		return obj
	var lot := _d_lot(id)
	if lot % int(D_PILOT_LOT[0 if obj[2] < INF else 1]) != 0:
		return obj
	# Its lot is the flight: one pilot in reach by the lot, a spot of its own round it.
	var pl := _dg_pil
	var inr := PackedInt32Array()
	for o in range(0, pl.size(), 2):
		if (pl[o] - x) * (pl[o] - x) + (pl[o + 1] - z) * (pl[o + 1] - z) < r2:
			inr.append(o)
	if inr.is_empty():
		return obj
	return _d_spot(pl[inr[(lot >> 4) % inr.size()]], pl[inr[(lot >> 4) % inr.size()] + 1], lot, x, z)


## Its lot (a hash of its id: the same on every pass, every thread).
static func _d_lot(id: int) -> int:
	return ((id * 2654435761) >> 8) & 0xFFFFFF


## Its own spot round its pilot at (px, pz) (by its lot): [x, z, distance from (x, z), false].
static func _d_spot(px: float, pz: float, lot: int, x: float, z: float) -> Array:
	var a := float((lot >> 10) % 64) * TAU / 64.0
	var rr := lerpf(D_PILOT_SPREAD.x, D_PILOT_SPREAD.y, float((lot >> 16) % 32) / 31.0)
	var gx := px + cos(a) * rr
	var gz := pz + sin(a) * rr
	return [gx, gz, sqrt((gx - x) * (gx - x) + (gz - z) * (gz - z)), false]


## _d_goal's inputs, on the main thread: the pilots up (in their machines, alive) and the line's grid.
func _dg_prepare() -> void:
	_dg_pil.clear()
	_dg_all.clear()
	_dg_unit.clear()
	for t in targets:
		if not _pilot_t(t):
			if t.alive:
				var up: Vector3 = t.sim_pos
				_dg_unit.append(up.x)
				_dg_unit.append(up.z)
			continue
		var sp: Vector3 = t.sim_pos
		_dg_all.append(sp.x)
		_dg_all.append(sp.z)
		if not t.alive or _on_foot(t):
			continue
		_dg_pil.append(sp.x)
		_dg_pil.append(sp.z)
	if _lp_n != line_pts.size():
		_lp_n = line_pts.size()
		_lp_grid.clear()
		for i in line_pts.size():
			var k := Vector2i(floori(line_pts[i].x / D_VANGUARD_R), floori(line_pts[i].y / D_VANGUARD_R))
			if not _lp_grid.has(k):
				_lp_grid[k] = PackedInt32Array()
			var cell: PackedInt32Array = _lp_grid[k]
			cell.append(i)
			_lp_grid[k] = cell


## _activate_destroyers' scan of formation _act_todo[i] (a worker thread, or this one): which of its Destroyer-class
## still in the mass break off (a pilot up within D_ACTIVE_R: go; else its vanguard goal within D_VANGUARD_R).
## Writes only b["_dact"]: [creature, go, goal] per one breaking off, in the formation's order.
func _dact_scan(i: int) -> void:
	var b: Dictionary = blobs[_act_todo[i]]
	var out := []
	var bp: Vector3 = b["pos"]
	var reach := D_VANGUARD_R + float(b["er"])
	var pl := _dg_all  # (any pilot: as the serial pass's _pilot_t test)
	var near := false
	for o in range(0, pl.size(), 2):
		if Vector2(pl[o] - bp.x, pl[o + 1] - bp.z).length() < reach:
			near = true
			break
	if not near:
		for q in line_pts:
			if absf(q.x - bp.x) < reach and absf(q.y - bp.z) < reach:
				near = true
				break
	if near:
		var r2 := D_ACTIVE_R * D_ACTIVE_R
		for c in b["dest"]:
			var id: int = c["id"]
			if _det[id] != 0 or _alive[id] == 0:  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
				continue
			var off: Vector3 = _off[id]
			var wx := bp.x + off.x
			var wz := bp.z + off.z
			var go := false
			for o in range(0, pl.size(), 2):
				# (a pilot's machine: the army's trench draws them at ACTIVE_R, as ever)
				if (pl[o] - wx) * (pl[o] - wx) + (pl[o + 1] - wz) * (pl[o + 1] - wz) < r2:
					go = true
					break
			var g := [] if go else _d_goal(wx, wz, int(c["id"]))
			if not go and float(g[2]) > D_VANGUARD_R:
				continue
			out.append(c)
			out.append(go)
			out.append(g)
	b["_dact"] = out


func _dcharge_watch(dt: float) -> void:
	var near := 0
	var mass := 0
	var charging := 0
	var creep := 0
	for b in blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		for c in b["dest"]:
			if not (_alive[c["id"]] != 0):
				continue
			var cp: Vector3 = _pos[c["id"]] if (_det[c["id"]] != 0) else bp + _off[c["id"]]
			var dmin := INF
			for t in targets:
				if not _pilot_t(t):
					continue
				dmin = minf(dmin, Vector2(t.sim_pos.x - cp.x, t.sim_pos.z - cp.z).length())
			if dmin > D_ACTIVE_R:
				_dch_in.erase(int(c["id"]))
				continue
			near += 1
			var id := int(c["id"])
			if not (_det[c["id"]] != 0):
				mass += 1
				if dmin < D_ACTIVE_R - 50.0:
					_dch_in[id] = float(_dch_in.get(id, 0.0)) + dt
					if float(_dch_in[id]) > 1.0 and float(_dch_in[id]) - dt <= 1.0:
						_dch["miss"] = int(_dch["miss"]) + 1
						LogBatch.out("DCHARGE MISS #%d %.0f m from a pilot, still in its formation's mass" % [id, dmin])
				continue
			_dch_in.erase(id)
			if (((_fx[c["id"]] & X_DWL) != 0) or ((_fx[c["id"]] & X_DWU) != 0)) and (_atk[id] != 0 or ((_fx[c["id"]] & X_LP) != 0)):
				charging += 1
				if (_dch["charges"] as Dictionary).is_empty():
					LogBatch.out("DCHARGE FIRST CHARGE #%d %.0f m from a pilot (broken off at its charge's reach)" % [id, dmin])
				(_dch["charges"] as Dictionary)[id] = true
			else:
				creep += 1
	_dch["near"] = maxi(int(_dch["near"]), near)
	_dch["seen"] = int(_dch["seen"]) + (1 if near > 0 else 0)
	_dch["t"] = float(_dch["t"]) + dt
	if float(_dch["t"]) >= 5.0:
		_dch["t"] = 0.0
		var nch := (_dch["charges"] as Dictionary).size()
		var ok: bool = int(_dch["miss"]) == 0 and (int(_dch["seen"]) == 0 or nch > 0)
		LogBatch.out("DCHARGE %d within %.0f m now (%d in the mass, %d charging, %d creeping in); most at once %d; %d charged so far, %d breakoffs, %d misses: VERDICT %s" % [
			near, D_ACTIVE_R, mass, charging, creep, int(_dch["near"]), nch, d_breakoffs, int(_dch["miss"]), "PASS" if ok else "FAIL"])


func _laser_pending(bi: int) -> bool:
	for c in lasers:
		if int(bblob(c)) == bi and balive(c) and not bdet(c):
			return true
	return false


## _activate's scan of formation _act_todo[i] (a worker thread, or this one): reads its chunks and creatures and the
## targets' packed circles (_act_tg), writes only b["_act"]: [near (bool), then per reached chunk: the chunk, the
## creatures a circle reaches (in the chunk's order), whether any other one is left in its mass]; [] if no target
## is near the formation.
func _act_scan(i: int) -> void:
	var b: Dictionary = blobs[_act_todo[i]]
	var bp: Vector3 = b["pos"]
	var reach := ACTIVE_R + float(b["er"])
	var near := PackedFloat64Array()  # x, z, r2 per target in reach
	var tg := _act_tg
	for o in range(0, tg.size(), 3):
		var rr := tg[o + 2]
		if Vector2(tg[o] - bp.x, tg[o + 1] - bp.z).length() < reach - ACTIVE_R + rr:
			near.append(tg[o])
			near.append(tg[o + 1])
			near.append(rr * rr)
	if near.is_empty():
		b["_act"] = []
		return
	if _act_near:
		b["_act"] = _act_scan_near(b, near)
		return
	var out := [true]
	var nn := near.size()
	# Only the chunks a target's circle reaches are looked at (a herd is ~150 of them), and
	# not ones already found to have nobody left in the mass ("np": all broken off or dead,
	# e.g. after the bombing; cleared by _place if one is put back, see training).
	var chunks: Dictionary = b["chunks"]
	for key in chunks:
		var ch: Dictionary = chunks[key]
		var list: Array = ch["list"]
		if list.is_empty() or ch.get("np", false):
			continue
		var r: Rect2 = ch["rect"]
		var x0 := bp.x + r.position.x
		var z0 := bp.z + r.position.y
		var x1 := x0 + r.size.x
		var z1 := z0 + r.size.y
		var reached := false
		for o in range(0, nn, 3):
			var qx := clampf(near[o], x0, x1) - near[o]
			var qz := clampf(near[o + 1], z0, z1) - near[o + 1]
			if qx * qx + qz * qz < near[o + 2]:
				reached = true
				break
		if not reached:
			continue
		var hits := []
		var pending := false
		for c in list:
			var id: int = c["id"]
			if _det[id] != 0 or _alive[id] == 0:  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
				continue
			var off: Vector3 = _off[id]
			var wx := bp.x + off.x
			var wz := bp.z + off.z
			var hit := false
			for o in range(0, nn, 3):
				if (near[o] - wx) * (near[o] - wx) + (near[o + 1] - wz) * (near[o + 1] - wz) < near[o + 2]:
					hit = true
					break
			if hit:
				hits.append(c)
			else:
				pending = true
		out.append(ch)
		out.append(hits)
		out.append(pending)
	b["_act"] = out


## _act_scan, the nearest first (THE REFRESH): the nearest _act_gn of those a circle reaches, by their distance to the target (a
## Laser-class first), and the nearest _act_hn of them within HUMAN_CLOSE_R of a human, by their distance to that human. Each a
## sorted list of keys: the distance squared x _AK + the id. Then the chunks with nobody left in their mass.
func _act_scan_near(b: Dictionary, near: PackedFloat64Array) -> Array:
	var bp: Vector3 = b["pos"]
	var gk := PackedFloat64Array()
	var hk := PackedFloat64Array()
	var out := [true, gk, hk]
	var gn := _act_gn
	var hn := _act_hn
	var gfull := maxi(gn * 2, 128)  # (cut back to the nearest gn when it's this long: past that one nothing further is kept)
	var hfull := maxi(hn * 2, 128)
	var gcut := INF
	var hcut := HUMAN_CLOSE_R * HUMAN_CLOSE_R
	var nn := near.size()
	var hu := _act_hu
	var nh := hu.size()
	var chunks: Dictionary = b["chunks"]
	for key in chunks:
		var ch: Dictionary = chunks[key]
		var list: Array = ch["list"]
		if list.is_empty() or ch.get("np", false):
			continue
		var r: Rect2 = ch["rect"]
		var x0 := bp.x + r.position.x
		var z0 := bp.z + r.position.y
		var x1 := x0 + r.size.x
		var z1 := z0 + r.size.y
		var reached := false
		for o in range(0, nn, 3):
			var qx := clampf(near[o], x0, x1) - near[o]
			var qz := clampf(near[o + 1], z0, z1) - near[o + 1]
			if qx * qx + qz * qz < near[o + 2]:
				reached = true
				break
		if not reached:
			continue
		var left := false
		for c in list:
			var id: int = c["id"]
			if _det[id] != 0 or _alive[id] == 0:
				continue
			left = true
			var off: Vector3 = _off[id]
			var wx := bp.x + off.x
			var wz := bp.z + off.z
			var d2 := INF
			for o in range(0, nn, 3):
				var e2 := (near[o] - wx) * (near[o] - wx) + (near[o + 1] - wz) * (near[o + 1] - wz)
				if e2 < d2 and e2 < near[o + 2]:
					d2 = e2
			if d2 == INF:
				continue
			if _ki[id] == K_LASER:
				d2 = 0.0  # (the objective always breaks off)
			if d2 < gcut:
				gk.append(floorf(d2) * _AK + id)
				if gk.size() >= gfull:
					gk.sort()
					gk.resize(gn)
					gcut = floorf(gk[gn - 1] / _AK)
			for o in range(0, nh, 2):
				var h2 := (hu[o] - wx) * (hu[o] - wx) + (hu[o + 1] - wz) * (hu[o + 1] - wz)
				if h2 < hcut:
					hk.append(floorf(h2) * _AK + id)
					if hk.size() >= hfull:
						hk.sort()
						hk.resize(hn)
						hcut = floorf(hk[hn - 1] / _AK)
					break
		if not left:
			out.append(ch)
	gk.sort()
	hk.sort()
	out[1] = gk
	out[2] = hk
	return out


## Out of its formation's mass: an individual, on the ground where it stands (bugs 2026-10-25).
func _break_off(c: Dictionary, b: Dictionary) -> void:
	var id: int = c["id"]
	var bp: Vector3 = b["pos"]
	var off: Vector3 = _off[id]
	_det[id] = 1
	_pos[id] = Vector3(bp.x + off.x, Terrain.height(bp.x + off.x, bp.z + off.z), bp.z + off.z)
	_glide_reset(id)
	_nd[id] = 0.0  # (in a pilot's reach: not forgotten again before it has thought once; with _rejoin it'd go round and round, filling MAX_ACTIVE)
	_active.append(c)
	(b["pinned"] as Array).append(c)
	_own_place(c, b)


## Its place in its formation, another one (THE PUT-BACK): the formation's real extent and the rounds' index of the mass
## (_mass_index) follow. (One not in the index yet goes in by its place then.)
func _set_place(c: Dictionary, b: Dictionary, off: Vector3) -> void:
	var id: int = c["id"]
	var was := _off[id]
	if was == off:
		return
	_off[id] = off
	var e := Vector2(absf(off.x), absf(off.z))
	b["er"] = maxf(float(b["er"]), e.length())
	b["ext"] = (b["ext"] as Vector2).max(e)
	var ix = b.get("mx")
	if ix == null:
		return
	if b.has("mxe"):
		b["mxe"] = (b["mxe"] as Vector2).max(e + Vector2(20.0, 20.0))
	else:
		b["mxx"] = (b.get("mxx", Vector2.ZERO) as Vector2).max(e)
	var k0 := Vector2i(floori(was.x / MASS_CELL), floori(was.z / MASS_CELL))
	var k1 := Vector2i(floori(off.x / MASS_CELL), floori(off.z / MASS_CELL))
	if k0 == k1:
		return
	var a = (ix as Dictionary).get(k0)
	if a == null:
		return
	for i in (a as Array).size():
		if int(a[i]["id"]) == id:
			(a as Array).remove_at(i)
			((ix as Dictionary).get_or_add(k1, []) as Array).append(c)
			return


## Its own place again (out of the mass, or revived).
func _own_place(c: Dictionary, b: Dictionary) -> void:
	var id: int = c["id"]
	if _home.has(id):
		_set_place(c, b, _home[id])
		_home.erase(id)


## Host: back into its mass where it stands (THE PUT-BACK, swarm_state.gd), and the clients told.
func _put_back(c: Dictionary) -> void:
	var id: int = c["id"]
	gen_walk.erase(id)
	if _ki[id] == K_DESTROYER or _ki[id] == K_LASER or not put_back_on:
		_to_mass(c)
	else:
		var b: Dictionary = blobs[_bl[id]]
		var bp: Vector3 = b["pos"]
		var p := _pos[id]
		var still := (b.get("av", Vector3.ZERO) as Vector3).length() < 1.0
		_to_mass(c, Vector3(p.x - bp.x, _off[id].y, p.z - bp.z), float(_yaw[id]) if still else NAN)
	if Net.online():
		Net.send_beta_rejoin(id, _off[id], float(_yaw[id]))


## _activate's apply, the nearest first (THE REFRESH): the formations' nearest put together, the nearest break off first; anyone's
## places, then the HUMAN_RESERVE ones for those near a human; then, full, the far ones swapped for those still waiting near one.
func _act_apply_near() -> void:
	var gk := PackedFloat64Array()
	var hk := PackedFloat64Array()
	for bi in _act_todo:
		var b: Dictionary = blobs[bi]
		var res: Array = b["_act"]
		b["_act"] = _EMPTY
		if res.is_empty():
			continue
		gk.append_array(res[1])
		hk.append_array(res[2])
		for k in range(3, res.size()):
			(res[k] as Dictionary)["np"] = true
	gk.sort()
	hk.sort()
	for e in gk:
		var c: Dictionary = creatures[int(fmod(e, _AK))]
		if _active.size() >= max_active - HUMAN_RESERVE and _ki[int(c["id"])] != K_LASER:
			mass_held = true
			break
		_break_off(c, blobs[_bl[int(c["id"])]])
	var w := 0
	while w < hk.size() and _active.size() < max_active:
		var c: Dictionary = creatures[int(fmod(hk[w], _AK))]
		if _det[int(c["id"])] == 0:
			_break_off(c, blobs[_bl[int(c["id"])]])
		w += 1
	if _active.size() < max_active:
		return
	# Full. Who waits near a human: the rest of those, and the ones lying dormant there (_activate_dormant has no place for them).
	var wait := PackedFloat64Array()
	for q in range(w, hk.size()):
		if _det[int(fmod(hk[q], _AK))] == 0:
			wait.append(hk[q])
	for c: Dictionary in _dormant:
		var id: int = c["id"]
		if _alive[id] == 0 or (_fl[id] & F_LATCHED) != 0 or blobs[_bl[id]].get("asleep", false):
			continue
		var d2 := _act_hu_d2(_pos[id])
		if d2 < HUMAN_CLOSE_R * HUMAN_CLOSE_R:
			wait.append(floorf(d2) * _AK + id)
	if not wait.is_empty():
		mass_held = true
		wait.sort()
		_refresh_active(wait)


func _act_hu_d2(p: Vector3) -> float:
	var d2 := INF
	for o in range(0, _act_hu.size(), 2):
		d2 = minf(d2, (_act_hu[o] - p.x) * (_act_hu[o] - p.x) + (_act_hu[o + 1] - p.z) * (_act_hu[o + 1] - p.z))
	return d2


## THE REFRESH (swarm_state.gd): wait, the keys of those near a human with no place, the nearest first. How far off an active one
## is: from its nearest target (_nd, its last think's), so the ones round the AI wing and the army stay at it; from the humans
## while they haven't HUMAN_RESERVE near them, their share taken by ones they have left behind.
func _refresh_active(wait: PackedFloat64Array) -> void:
	var near_n := 0
	var by_t := PackedFloat64Array()
	var by_h := PackedFloat64Array()
	for c: Dictionary in _active:
		var id: int = c["id"]
		var h2 := _act_hu_d2(_pos[id])
		if h2 < HUMAN_CLOSE_R * HUMAN_CLOSE_R:
			near_n += 1
		if not _refresh_ok(c, id, h2):
			continue
		by_t.append(floorf(minf(_nd[id], 9999.0)) * _AK + id)
		by_h.append(floorf(minf(sqrt(h2), 9999.0)) * _AK + id)
	var far := by_h if near_n < HUMAN_RESERVE else by_t
	far.sort()
	var gone := {}
	var come: Array[Dictionary] = []
	for q in mini(mini(far.size(), wait.size()), REFRESH_MAX):
		var e := far[far.size() - 1 - q]
		var wd := sqrt(floorf(wait[q] / _AK))
		if floorf(e / _AK) - wd < clampf(wd * 1.2, REFRESH_NEAR, REFRESH_GAIN):
			break
		gone[int(fmod(e, _AK))] = true
		come.append(creatures[int(fmod(wait[q], _AK))])
	if gone.is_empty():
		return
	for i in range(_active.size() - 1, -1, -1):
		var c: Dictionary = _active[i]
		var id: int = c["id"]
		if not gone.has(id):
			continue
		_active.remove_at(i)
		_gdel(id)
		_put_back(c)
	refreshed += gone.size()
	var woke := {}
	for c in come:
		if _det[int(c["id"])] == 0:
			_break_off(c, blobs[_bl[int(c["id"])]])
		else:
			woke[int(c["id"])] = true
	if not woke.is_empty():
		for i in range(_dormant.size() - 1, -1, -1):
			if woke.has(int(_dormant[i]["id"])):
				_wake_one(i)


## May it give its place up (h2: its distance squared from the nearest human)? Standing at its own place in an awake formation
## with no claim, nothing begun and no job.
func _refresh_ok(c: Dictionary, id: int, h2: float) -> bool:
	if _atk[id] != 0 or _ki[id] == K_LASER or _ki[id] == K_DESTROYER or _alive[id] == 0 or _lift[id] > 0.05:
		return false
	if (_fl[id] & (F_LATCHED | F_PREY | ATTN_BUSY)) != 0 or (_fx[id] & (X_INERT | X_SP)) != 0 or _nd[id] < REFRESH_GAIN:
		return false
	if _herd_t - float(_woke.get(id, -100.0)) <= WAKE_GRACE or c.has("zp") or c.has("swing") or c.has("wdraw") or c.has("wclimb") or c.has("rxt"):
		return false
	var b: Dictionary = blobs[_bl[id]]
	if b.get("asleep", false):
		return false
	var bp: Vector3 = b["pos"]
	var off: Vector3 = _off[id]
	var p: Vector3 = _pos[id]
	var hr := REFRESH_HOME.x if h2 < 200.0 * 200.0 else (REFRESH_HOME.y if h2 < ACTIVE_R * ACTIVE_R else REFRESH_HOME.z)
	return (bp.x + off.x - p.x) * (bp.x + off.x - p.x) + (bp.z + off.z - p.z) * (bp.z + off.z - p.z) < hr * hr


## _activate's second part, ACT_PHASE ticks after it (the same 0.2 s period, a few ticks later: the three parts
## used to land on one tick, 3-6 ms on the laptop): dormant individuals a pilot has come back to wake.
func _activate_dormant() -> void:
	var h0 := Hitch.ts()
	# Wake dormant individuals a pilot has come back to. (Hundreds can lie dormant: the pilots'
	# positions and wake radii are read once, and a quick box test skips the ones well clear.)
	var wk := _act_wake
	wk.clear()
	for t in targets:
		var sp: Vector3 = t.sim_pos
		wk.append(sp.x)
		wk.append(sp.z)
		wk.append(ACTIVE_R * (1.6 if _on_foot(t) else 1.0) * (1.0 if _pilot_t(t) else -1.0))  # (negative: an allied unit, not a pilot)
	var nwk := targets.size()
	if not near_old and _active.size() < max_active * WAKE_CROWD:
		for q in humans:  # (a human's sight wakes them from KEEP_R: none left lying as statues in view)
			wk.append(q.x)
			wk.append(q.z)
			wk.append(KEEP_R)
			nwk += 1
	# (the targets by WAKE_CELL square, so each dormant one looks only at those in the 3 x 3 cells round it: every
	# wake radius is under a cell, and which target wakes it never mattered, only whether one does. The army's
	# units in contact along the line made it ~30 targets x every dormant one: 2-3 ms passes. 2026-10-21)
	_wake_grid.clear()
	if not _dormant.is_empty():
		for j in nwk:
			var k := Vector2i(floori(wk[j * 3] / WAKE_CELL), floori(wk[j * 3 + 1] / WAKE_CELL))
			if not _wake_grid.has(k):
				_wake_grid[k] = PackedInt32Array()
			var cell: PackedInt32Array = _wake_grid[k]
			cell.append(j)
			_wake_grid[k] = cell
	var cand := PackedInt32Array()
	for i in range(_dormant.size() - 1, -1, -1):
		if _active.size() >= max_active:
			break
		var c: Dictionary = _dormant[i]
		if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0):
			_dormant.remove_at(i)
			continue
		if blobs[bblob(c)].get("asleep", false):
			continue  # its formation is asleep: so is it
		var cp: Vector3 = bpos(c)
		var dst: bool = _ki[int(c["id"])] == K_DESTROYER
		var cx := floori(cp.x / WAKE_CELL)
		var cz := floori(cp.z / WAKE_CELL)
		cand.clear()
		for gx in range(cx - 1, cx + 2):
			for gz in range(cz - 1, cz + 2):
				var cell = _wake_grid.get(Vector2i(gx, gz))
				if cell != null:
					cand.append_array(cell)
		for j in cand:
			var o := j * 3
			var dx := wk[o] - cp.x
			var dz := wk[o + 1] - cp.z
			var rr := absf(wk[o + 2])
			if dst and wk[o + 2] > 0.0:
				rr = maxf(rr, D_ACTIVE_R)  # (a Destroyer-class: at its charge's reach of a pilot)
			if absf(dx) > rr + 1.0 or absf(dz) > rr + 1.0:
				continue
			if Vector2(dx, dz).length() < rr:
				_wake_one(i)
				break
	Hitch.lap_s("swarm.act.dormant", h0)


## _dormant[i] simulated again.
func _wake_one(i: int) -> void:
	var c: Dictionary = _dormant[i]
	var id: int = c["id"]
	_nd[id] = 0.0
	_woke[id] = _herd_t
	_glide_reset(id)
	if _ki[id] == K_GRAPPLER and (_fx[id] & X_GB) == 0:
		_g_turn(c, 0.0, true)  # (out of the standing pose _rest_pose left it in: its own gait again)
	_active.append(c)
	_dormant.remove_at(i)


func _d_unjam() -> void:
	if not authority or _unjam_off:
		return
	if _dall_n != creatures.size():
		_dall_n = creatures.size()
		_dall = creatures.filter(func(q): return bkind(q) == "destroyer")
	# (who is active, by id, once: not _active.has(c), a search of the whole list for each Destroyer-class)
	var act := {}
	for c in _active:
		act[c["id"]] = true
	for c in _dall:
		var id: int = c["id"]
		if _alive[id] == 0:  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
			continue
		if not act.has(id):
			if ((_fx[c["id"]] & X_DWU) != 0):
				# (not stepped, dormant or let go: no wind-up held in it, the stall watch's "state"; and it counts as
				# launched: one let go and woken again pass after pass at the edge of everyone's reach crouched afresh
				# at every waking and never got up, ljv2_S_coast_4401 / 4402, 2026-10-27)
				_fx[c["id"]] &= ~X_DWU
				_fx[c["id"]] |= X_DWL
			continue
		# (every active Destroyer-class, the vanguard and the newly woken too, not only those in this pass's _dact: a wind-up seen pass after pass, even one that starts over between two passes, launches after D_WIND_MAX s: off
		# at a walk, so it doesn't crouch again at once)
		if ((_fx[c["id"]] & X_DWU) != 0):
			var t0 := float((_dwu_t.get(id, [_herd_t, 0]) as Array)[0])
			_dwu_t[id] = [t0, 0]
			if _herd_t - t0 > D_WIND_MAX:
				_fx[c["id"]] &= ~X_DWU
				_fx[c["id"]] |= X_DWL
				_vset(c, maxf(_v[c["id"]], D_WIND_V + 1.0))
				_dwu_t.erase(id)
		elif _dwu_t.has(id):
			var e: Array = _dwu_t[id]
			e[1] = int(e[1]) + 1
			if int(e[1]) > 2:
				_dwu_t.erase(id)
	# (the anchors by square, once a pass, only when one is pressed: each pressed one looked at every anchor, 150 ms a pass
	# with 30,000 BETA in one mass, the Developer 2026-12-26. Nothing moves during the pass)
	var reach := D_BODY + 4.0
	var grid := {}
	var at := PackedVector2Array()
	for c in _dact:
		if not balive(c):
			continue
		var id: int = c["id"]
		# (pressed: at a crawl, its block timer or its swing off on: _charge clears dbk at D_BLOCK_T as it swings, so the
		# time pressed is counted here, a pass at a time; or launched (dwl) and held at a crawl against an anchor, the
		# stall watch's "goal" in ljv2_S_coast_4401, 2026-10-27)
		if _v[c["id"]] > 2.0 or not (c.has("dbk") or c.has("dsw") or ((_fx[c["id"]] & X_DWL) != 0)):
			_jam_t.erase(id)
			continue
		var p: Vector3 = bpos(c)
		if at.is_empty():
			at.resize(_danc.size())
			for k in _danc.size():
				var w := _where_c(_danc[k])
				at[k] = Vector2(w.x, w.z)
				var sq := Vector2i(floori(w.x / reach), floori(w.z / reach))
				if not grid.has(sq):
					grid[sq] = []
				(grid[sq] as Array).append(k)
		var by := PackedInt32Array()  # (the anchors within reach, in _danc's order)
		var gx := floori(p.x / reach)
		var gz := floori(p.z / reach)
		for ix in range(gx - 1, gx + 2):
			for iz in range(gz - 1, gz + 2):
				for k: int in grid.get(Vector2i(ix, iz), []):
					if int(_danc[k]["id"]) != id and balive(_danc[k]) and Vector2(at[k].x - p.x, at[k].y - p.z).length() <= reach:
						by.append(k)
		by.sort()
		if by.is_empty():
			_jam_t.erase(id)
			continue
		_jam_t[id] = float(_jam_t.get(id, 0.0)) + ACTIVATE_EVERY
		if float(_jam_t[id]) <= D_UNJAM_T:
			continue
		_jam_t.erase(id)
		for k in by:
			var o: Dictionary = _danc[k]
			if ((_fl[o["id"]] & F_LATCHED) != 0) or ((_fx[o["id"]] & X_INERT) != 0):
				continue
			var op := _where_c(o)
			if not bdet(o):
				set_bdet(o, true)
				set_bpos(o, Vector3(op.x, Terrain.height(op.x, op.z), op.z))
				blobs[bblob(o)]["pinned"].append(o)
				_place(o)
			_dormant.erase(o)
			if not _active.has(o):
				_nd[int(o["id"])] = 0.0
				_glide_reset(int(o["id"]))
				_active.append(o)
				unjams += 1
				if _dlog:
					LogBatch.out("DUNJAM #%d pressed %.1f s: #%d woken" % [id, D_UNJAM_T, int(o["id"])])


func _eye_lod_k(p: Vector3) -> float:
	var d2 := INF
	for q in eyes:
		d2 = minf(d2, (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z))
	return 1.0 if d2 < EYE_LOD_MID * EYE_LOD_MID else (1.5 if d2 < EYE_LOD_FAR * EYE_LOD_FAR else 2.0)


func _cache_targets() -> void:
	soa_gen += 1
	_tobj.clear()
	_tpx.clear()
	_tpz.clear()
	_tw.clear()
	_twd.clear()
	_tm.clear()
	_tpil.clear()
	_tslot.clear()
	_tlk.clear()
	_tagl.clear()
	_tpy.clear()
	_tst.clear()
	_soft_n = 0
	for t in targets:
		if t.alive:
			var sp: Vector3 = t.sim_pos
			_tobj.append(t)
			var sl := int(t.slot)
			_tslot.append(sl)
			var lk = t.get("lod_k") if t is Object else null
			if lk == null and sl >= Allies.SLOT_BASE and not eyes.is_empty():
				lk = _eye_lod_k(sp)  # (an allied unit kilometres from every human: its fight as far off as OtherWing's)
			_tlk.append(float(lk) if lk != null else 1.0)
			_tpil.append(1 if sl < Allies.SLOT_BASE else 0)  # (a pilot: the attention budget's; an allied unit: anyone's)
			_tpx.append(sp.x)
			_tpz.append(sp.z)
			var down: bool = t.get("downed") == true
			var foot := _on_foot(t)
			if _mt_step:  # (THE GAME ACROSS CORES, --mt-step: the step's workers read these, never the target's object)
				var ag = t.get("agl")
				var lt = t.get("latched")
				_tagl.append(float(ag) if ag != null else 0.0)
				_tpy.append(sp.y)
				_tst.append((1 if down else 0) | (2 if lt is int and lt > 0 else 0))
			_tw.append(0.3 if foot else (0.6 if down else 1.0))
			_twd.append(INF if foot else (D_DOWN_W if down else 1.0))  # (a Destroyer: the objectives and the TSFs on their feet first; a pod or a pilot on foot is the small ones')
			_tm.append(TM_SOFT if foot or int(t.slot) >= Allies.SLOT_BASE else (TM_DOWN if down else TM_UP))
			if foot:
				_soft_n += 1
	_tn = _tobj.size()


static func _on_foot(t) -> bool:
	var ph = t.get("phase")
	return ph != null and ph != "mech"


## =============================================================================================
## _behave's rare branches as their own functions: the GDScript step and the native one (native/swarm,
## docs/native_swarm.md) both call these, so the two run the very same code for them (_nx_*: called from C++ too).
## =============================================================================================

## A Tank-class coiled for a pounce: it holds still, turning to keep the prey in front, then springs.
func _tank_coiled(c: Dictionary, id: int, ki: int, p, ti: int, to: Vector3, d: float, pos: Vector3, dt: float) -> void:
	if c.has("wclimb"):
		_wall_grab(c)
		return
	var y0 := float(byaw(c))
	if absf(angle_difference(y0, _turn_to(c, ki, atan2(-to.x, -to.z), dt))) > 0.01:
		_place(c, false)
	var wu := float(_wu[c["id"]]) - dt
	_wu[c["id"]] = wu
	_fx[c["id"]] |= X_WU
	if wu <= 0.0:
		var amb = c.get("amb")  # (an ambush: it springs at the machine it lay in wait for, from further: _ambush_scan)
		_end_wind(c)
		var ap = _amb_target(amb) if amb != null else null
		if ap != null:
			_leap(c, ap, Vector2(ap.sim_pos.x - pos.x, ap.sim_pos.z - pos.z).length())
		elif p.alive and d < 85.0 and _leap_meets(c, p):
			_leap(c, p, d)
		else:
			_cd[id] = randf_range(1.0, 2.0)  # the prey got away (or is going too fast for its leap to meet: no hopeless jump at where it was): gather again
	elif d < _kr[ki] + 3.5 and p.alive and p.agl < _kh[ki] + RAM_AGL:
		_contact(c, id, ki, p, ti, to, d)  # (run down mid-crouch)
	if balive(c) and _gin[id] == 0 and (_fl[id] & (F_AIR | F_LATCHED)) == 0:
		_gput(c, id, pos)


## A TSF on its feet it can pounce on (not an allied vehicle, a pilot on foot or a machine down).
static func _pounceable(p) -> bool:
	return p.slot < Allies.SLOT_BASE and not _on_foot(p) and p.get("downed") != true


## Is a Grappler-class already on (or bounding at) this pilot? One at a time.
func _pounced_on(slot: int) -> bool:
	for c in _pouncing:
		var s = c.get("swing")
		if s is Dictionary and int(s["a"]) == ATK_POUNCE and s["p"] != null and s["p"].slot == slot:
			return true
	return false


## A Tank-class coils for a leap at p.
func _nx_wind(c: Dictionary, id: int, p) -> void:
	if c.has("wtp") or c.has("wclimb") or c.has("wdraw"):
		return  # (up THE SEAWALL or on its walkway: SeawallSite walks it; a crouch or a leap there slid along the top in that pose, the Developer's playtest 2026-11-11, "they just slide")
	_wind_up(c, id, _leap_rise(c, p))


## LastResort handles collisions on the W.E.E.V. and until the pilot regains footing.
static func _weev_contact(p) -> bool:
	return p.get("scooter") != null or (p is PilotMech and p.weev_recovery > 0.0)


## A Soldier-class bites (in reach of a machine that isn't on its feet: _behave checked).
func _nx_bite(c: Dictionary, id: int, p, ti: int) -> void:
	if _weev_contact(p):
		return
	_cd[id] = 1.2
	player_hit.emit(p.slot, "legs", (WARRIOR_PEEL if _tm[ti] == TM_DOWN else WARRIOR_BITE) * _dmg_k(id), "warrior")
	if new_look:
		_gz[c["id"]] = 1.0 + _bt  # (the swarm shader's strike, timed from this bite: _anim_step)
		_set_lift(c, 0.0)


var _g_force_dash := "--gdash" in OS.get_cmdline_user_args()  # (tests: the dash whenever it can)


## A Grappler-class ready to attack (its cooldown out, its prey alive): a swing or a dash, or nothing yet.
## True: it started one (done for this tick).
func _nx_g_attack(c: Dictionary, id: int, p, ti: int, d: float, keen: bool, dt: float) -> bool:
	var lt = p.get("latched")  # (allied units have none)
	if lt != null and int(lt) >= G_LEAVE_COVERED:
		return false  # (covered in them already: it leaves the machine to the Tank-class, G_LEAVE_COVERED)
	if _cl[id] == 3:
		# Both claws shot off: nothing left to strike with (the report 2026-12-21, "invisible claws can kill you": it slammed
		# with the stumps at the claws' reach). It still comes on and stands in the way; asked again in a second, not every tick.
		_cd[id] = 1.0
		return false
	if d < SWING_START_R and p.agl < SWING_START_AGL and (d < G_CONTACT_R + 2.0 or _slowish(p) or (keen and _hspeed(p) < ATTN_SWING_V)):
		# (a machine running past: it waits until it's close enough to catch it)
		# The quick lateral swipe, or the slow, telegraphed overhead slam (_pick_attack).
		_atk_from = bpos(c)
		var atk := _pick_attack(p, ti)  # (one claw shot off: either, with the one it has, _start_swing)
		if p.agl > SWIPE_REACH_AGL * 0.85:
			atk = ATK_HSWIPE  # (hanging over the hook: it rears up after it)
		_cd[id] = SLAM_CD if atk == ATK_SLAM else (HSWIPE_CD if atk == ATK_HSWIPE else SWIPE_CD)  # (counted once it's done)
		_fx[c["id"]] &= ~X_GG
		_start_swing(c, p, atk, 0.0, atk == ATK_SWIPE and d > G_CONTACT_R + 2.0)
		# (done for this tick: the walk below wrote it back into the swarm over _start_swing's
		# _hide, and an attack begun on the move drew it twice the whole swing - the Developer:
		# "when they attack there is like 2 of them")
		_gput(c, id, bpos(c))
		return true
	elif float((_dcd[c["id"]] if (_fx[c["id"]] & X_DCD) != 0 else 0.0)) <= 0.0 and _pounceable(p) and d > G_POUNCE_MIN and d < G_POUNCE_MAX and p.agl < G_POUNCE_AGL \
			and int(_cl[c["id"]]) != 3 and not _pounced_on(p.slot) and (_g_force_dash or randf() < dt * G_DASH_RATE):
		# The pounce: a long crouch, a bound onto its prey, and it wrestles it down unless thrown off.
		_atk_from = bpos(c)
		_dcd[c["id"]] = G_DASH_CD
		_fx[c["id"]] |= X_DCD
		_cd[id] = SWIPE_CD
		_fx[c["id"]] &= ~X_GG
		_start_swing(c, p, ATK_POUNCE, 1.0)
		_gput(c, id, bpos(c))
		return true
	elif float((_dcd[c["id"]] if (_fx[c["id"]] & X_DCD) != 0 else 0.0)) <= 0.0 and not _pounceable(p) and d > G_DASH_MIN and d < G_DASH_MAX and p.agl < G_LOW_AGL 			and int(_cl[c["id"]]) != 3 and (_g_force_dash or randf() < dt * G_DASH_RATE):
		# The dash: a bound at its prey and a swipe as it lands (now and then, unpredictable).
		_atk_from = bpos(c)
		_dcd[c["id"]] = G_DASH_CD
		_fx[c["id"]] |= X_DCD
		_cd[id] = SWIPE_CD
		_fx[c["id"]] &= ~X_GG
		_start_swing(c, p, ATK_DASH)
		_gput(c, id, bpos(c))
		return true
	return false


func _yields(prey) -> bool:
	return prey is Object and is_instance_valid(prey) and prey.get("yields") == true


## Is this one off what it was sent at, after a pilot beside it (YIELD_R)?
func yielded(id: int) -> bool:
	return _yielded.has(id)


## Those that turned on a pilot beside them (YIELD_R): he's gone off, or the claim on him is lost: back after what they
## were sent at (gone by now: the nearest again). sj: slot -> target index (_attend's).
func _yield_back(sj: Dictionary) -> void:
	for id: int in _yielded.keys():
		var c: Dictionary = creatures[id]
		var y: Array = _yielded[id]
		if not balive(c) or not is_same(c.get("prey"), y[1]):
			_yielded.erase(id)  # (dead, its pilot dead, or sent at something else since)
			continue
		if (_fl[id] & (F_LATCHED | ATTN_BUSY)) != 0:
			continue  # (on him, or mid-attack)
		var j: int = sj.get(_atk[id] - 1, -1)
		if j >= 0 and Vector2(_tpx[j] - _pos[id].x, _tpz[j] - _pos[id].z).length() < YIELD_LEAVE_R:
			continue
		_yielded.erase(id)
		_atk[id] = 0
		story_prey(c, y[0] if is_instance_valid(y[0]) and y[0].get("alive") == true else null)


func _attend() -> void:
	var t0 := Time.get_ticks_usec()
	var now := _herd_t
	# The formations: on the way somewhere, or at rest (their travel, read off the ground covered).
	var nb := blobs.size()
	if _ag.size() != nb:
		soa_gen += 1
	_ag.resize(nb)
	for bi in nb:
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var ap = b.get("ap")
		if ap != null:
			var el := now - float(b["apt"])
			if el > 0.0:
				var dv := Vector3(bp.x - (ap as Vector3).x, 0.0, bp.z - (ap as Vector3).z)
				var v := Vector3.ZERO if dv.length() > 250.0 else dv / el  # (a jump isn't travel)
				b["av"] = (b.get("av", Vector3.ZERO) as Vector3).lerp(v, 0.5)
		b["ap"] = bp
		b["apt"] = now
		# (engaged counts as at rest: it kept the guard's x ATTN_GUARD when it halted, and keeps it now it walks on at
		# ENGAGED_ADVANCE; the Developer 2026-12-06: "keep the bonus")
		_ag[bi] = 1 if b.get("engaged", false) or (b.get("av", Vector3.ZERO) as Vector3).length() < ATTN_MOVING_V else 0
		if b.has("holds"):
			_ag[bi] = 2  # (a BETA GENERATOR's: guards as one at rest, but never edges in at a pilot out of reach: _herd_move)
	if not _attn_on:
		if _attn_log:
			_attn_log_t -= ATTN_EVERY
			if _attn_log_t <= 0.0:
				_attn_log_t = 2.0
				print.call_deferred("ATTN t %.0f  OFF (--noattn)  actives %d |%s" % [now, _active.size(), _attn_mob()])
		return
	# The pilots: their caps. THE DEAD'S SHARE (the Developer 2026-11-18, LASERJAGD - HORDE, the last man alive: "maybe the
	# entire budget can be given to me in that instance"): each cap x the most pilots seen alive / those alive now (8 at the
	# start, 1 left: x8); MAX_ACTIVE still holds the whole map's.
	var npil := 0
	for j in _tn:
		npil += int(_tpil[j])
	_attn_pil_max = maxi(_attn_pil_max, npil)
	var share := float(_attn_pil_max) / float(maxi(npil, 1))
	_acap.resize(_tn * 8)
	_acap.fill(0)
	_aheld.resize(_tn * 8)
	_aheld.fill(0)
	var sj := {}
	var tiers := PackedInt32Array()
	tiers.resize(_tn)
	var tfoot := PackedByteArray()
	tfoot.resize(_tn)
	for j in _tn:
		if _tpil[j] == 0:
			continue
		var t = _tobj[j]
		sj[_tslot[j]] = j
		var foot := _on_foot(t)
		var pod: bool = foot and t.get("phase") == "pod"
		tfoot[j] = 1 if foot else 0
		var tier := _attn_tier(t)
		tiers[j] = tier
		var agl := float(t.agl)
		for ki in 4:
			var cap: int = (POD_CAP[ki] if pod else FOOT_CAP[ki]) if foot else ATTN_CAP[ki][tier]  # (on foot: each kind's sense for a human)
			if (ki == K_DESTROYER and foot) or (tier != AT_EXPOSED and agl > ATTN_REACH[ki]):
				cap = 0
			elif ki == K_TANK and cap > 0 and _cling_full(t):
				cap = 0  # (a downed machine already wearing DOWN_CLING_MAX: no more claim it)
			if not foot:
				cap = ceili(cap * share)  # (not on foot: FOOT_CAP's numbers are each kind's senses for a human, never raised; a Grappler-class's 1 went 2 on the Developer's 2026-11-18 pod)
			_acap[j * 8 + ki * 2] = cap
			_acap[j * 8 + ki * 2 + 1] = cap if pod else ceili(cap * float(ATTN_GUARD[ki]))
	if not _yielded.is_empty():
		_yield_back(sj)
	var hold := {}  # bucket -> claimants that may be let go (held long enough, not mid-attack)
	var behind := {}  # bucket -> claimants that may be swapped for a fresh one in reach (not mid-attack): THE SWAP
	var cand := {}  # bucket -> unclaimed ones in reach
	var herd_n := 0
	var hunt_n := 0
	for c: Dictionary in _active:
		var id: int = c["id"]
		var ki := _ki[id]
		if ki == K_LASER or not (_alive[c["id"]] != 0) or ((_fx[c["id"]] & X_INERT) != 0):
			continue
		var fl := _fl[id]
		var pos: Vector3 = _pos[c["id"]]
		var g := mini(int(_ag[_bl[id]]), 1)
		var cl := _atk[id] - 1
		if cl >= 0:
			var j: int = sj.get(cl, -1)
			var keep := j >= 0 and (fl & F_LATCHED) == 0
			var dd := 0.0
			var bk := 0
			if keep:
				dd = Vector2(_tpx[j] - pos.x, _tpz[j] - pos.z).length()
				bk = j * 8 + ki * 2 + g
				if dd > (FOOT_LOSE_R[ki] if tfoot[j] else ATTN_LOSE_R[ki]):
					keep = false  # it got away
				elif _acap[bk] == 0 and (fl & ATTN_BUSY) == 0:
					keep = false  # out of its reach now
			if not keep:
				_atk[id] = 0
				herd_n += 1
				continue
			hunt_n += 1
			_aheld[bk] += 1
			if (fl & ATTN_BUSY) == 0 and (dd > maxf(ATTN_SWAP_R, ATTN_PICK_R[ki]) or (refresh_on and ki != K_DESTROYER)):  # (past the pick's reach: never picked again at once)
				if not behind.has(bk):
					behind[bk] = PackedFloat64Array()
				var bh: PackedFloat64Array = behind[bk]
				bh.append(floorf(dd * 10.0) * _AK + id)
				behind[bk] = bh
			if (fl & ATTN_BUSY) == 0 and now - _atk_t[id] >= ATTN_HOLD:
				if not hold.has(bk):
					hold[bk] = PackedFloat64Array()
				var ha: PackedFloat64Array = hold[bk]
				ha.append(floorf(dd * 10.0) * _AK + id)
				hold[bk] = ha
			continue
		var sent := false  # (sent at something that gives way to a pilot right beside it: YIELD_R)
		if fl & (F_PREY | F_LATCHED):
			if (fl & F_LATCHED) != 0 or not _yield_on or not _yields(c.get("prey")):
				continue  # (the story's: it has its prey)
			sent = true
		herd_n += 1
		# Unclaimed: its nearest pilot it may hunt (a cap for its kind), by the target weights _behave
		# chooses with (_tw / _twd: a pod or a pilot on foot looks nearer to the small ones, a downed machine
		# too; a Destroyer never goes for one out of the machine), if it's in reach of one. (Before
		# 2026-10-19 the plain nearest pilot: an ejected pod nearer a Destroyer than the TSF behind it
		# (its cap 0) left it no prey at all, and it turned back to its herd off the pod's line instead of
		# charging the TSF over it; the small ones went for a wingman nearer than the pod: dimpact_pod_*.)
		var bj := -1
		var bd := INF
		var bw := INF
		for j in _tn:
			if _tpil[j] == 0 or _acap[j * 8 + ki * 2 + g] == 0:
				continue
			var wj: float = _twd[j] if ki == K_DESTROYER else _tw[j]
			if wj == INF:
				continue
			var dd := Vector2(_tpx[j] - pos.x, _tpz[j] - pos.z).length()
			if dd * wj < bw:
				bw = dd * wj
				bd = dd
				bj = j
		if bj < 0 or bd > (FOOT_PICK_R[ki] if tfoot[bj] else ATTN_PICK_R[ki]) or (sent and bd > YIELD_R):
			continue
		var bk := bj * 8 + ki * 2 + g
		if _acap[bk] == 0:
			continue
		var score := bd
		if ki == K_DESTROYER and _v[c["id"]] > D_CRAWL:
			# On the move: only for a pilot ahead of it, near its path (it can barely turn).
			var yaw := float(_yaw[c["id"]])
			var fx := -sin(yaw)
			var fz := -cos(yaw)
			var rx := _tpx[bj] - pos.x
			var rz := _tpz[bj] - pos.z
			var along := rx * fx + rz * fz
			var across := absf(rx * fz - rz * fx)
			if along < 0.0 or across > ATTN_D_PATH:
				continue
			score = along + across * 3.0
		if not cand.has(bk):
			cand[bk] = PackedFloat64Array()
		var ca: PackedFloat64Array = cand[bk]
		ca.append(floorf(score * 10.0) * _AK + id)
		cand[bk] = ca
	# Over a cap (the pilot climbed or sped up; the herd set off): the farthest let go.
	for bk in hold:
		var over := _aheld[bk] - _acap[bk]
		if over <= 0:
			continue
		var ha: PackedFloat64Array = hold[bk]
		ha.sort()
		for q in range(ha.size() - 1, -1, -1):
			if over <= 0:
				break
			_atk[int(fmod(ha[q], _AK))] = 0
			_aheld[bk] -= 1
			over -= 1
			hunt_n -= 1
			herd_n += 1
	# THE SWAP (the Developer 2026-11-18: "i fly by so fast some engage on me, but then im down the road, flying by new beta
	# who then ignore me because the limit is filled"): a cap full with fresh ones in reach: those left farthest behind
	# (ATTN_SWAP_R or more: out of the pick's reach) give their places up, however short their claim, and go back to their herd.
	# THE REFRESH (2026-12-13, swarm_state.gd): so does one still in reach, to a fresh one ATTN_SWAP_GAIN nearer than it is (not
	# a Destroyer-class: its score isn't a distance, and it can barely turn).
	for bk in cand:
		var ca: PackedFloat64Array = cand[bk]
		var i := _acap[bk] - _aheld[bk]  # (the first candidate with no place; under 0: over the cap, that many more let go)
		if i >= ca.size() or not behind.has(bk):
			continue
		var out_r := maxf(ATTN_SWAP_R, ATTN_PICK_R[(int(bk) % 8) / 2])
		ca.sort()
		cand[bk] = ca
		var bh: PackedFloat64Array = behind[bk]
		bh.sort()
		for q in range(bh.size() - 1, -1, -1):
			if i >= ca.size():
				break
			var id := int(fmod(bh[q], _AK))
			if _atk[id] == 0:
				continue  # (let go above already)
			var fd := floorf(bh[q] / _AK) * 0.1
			if fd <= out_r and fd - floorf(ca[maxi(i, 0)] / _AK) * 0.1 < ATTN_SWAP_GAIN:
				break
			_atk[id] = 0
			_aheld[bk] -= 1
			hunt_n -= 1
			herd_n += 1
			i += 1
	# Room under a cap: the nearest (best placed) take it.
	for bk in cand:
		var room := _acap[bk] - _aheld[bk]
		if room <= 0:
			continue
		var ca: PackedFloat64Array = cand[bk]
		ca.sort()
		var sl := _tslot[int(bk) / 8]
		for q in mini(room, ca.size()):
			var id := int(fmod(ca[q], _AK))
			_atk[id] = sl + 1
			_atk_t[id] = now
			if _fl[id] & F_PREY:  # (YIELD_R: off what it was sent at, at him)
				var yc: Dictionary = creatures[id]
				_yielded[id] = [yc.get("prey"), _tobj[int(bk) / 8]]
				story_prey(yc, _tobj[int(bk) / 8])
			_aheld[bk] += 1
			hunt_n += 1
			herd_n -= 1
	_attn_us += Time.get_ticks_usec() - t0
	_attn_n += 1
	if _attn_log or _prof_on:
		_attn_log_t -= ATTN_EVERY
		if _attn_log_t <= 0.0:
			_attn_log_t = 2.0
			attn_stats = {"herd": herd_n, "hunt": hunt_n}
			var line := "ATTN t %.0f  pass %.3f ms  actives %d/%d%s, dormant %d, loose %d: hunting a pilot %d, with their herd %d  formations at rest %d/%d |" % [now,
				_attn_us / 1000.0 / maxi(_attn_n, 1), _active.size(), max_active, " FULL (none may break off)" if mass_held else "", _dormant.size(), creatures.reduce(func(a, c): return a + (1 if (_alive[c["id"]] != 0) and (_det[c["id"]] != 0) else 0), 0), hunt_n, herd_n, Array(_ag).count(1), nb]
			_attn_us = 0
			_attn_n = 0
			for sl in sj:
				var j: int = sj[sl]
				var hk := PackedInt32Array([tiers[j], 0, 0, 0, 0])
				var caps := ""
				for ki in 4:
					hk[ki + 1] = _aheld[j * 8 + ki * 2] + _aheld[j * 8 + ki * 2 + 1]
					caps += "%s%d/%d(%d)" % [" " if ki > 0 else "", hk[ki + 1], _acap[j * 8 + ki * 2], _acap[j * 8 + ki * 2 + 1]]
				attn_stats[sl] = hk
				line += "  slot %d %s agl %.0f v %.0f: T W G D %s" % [sl, AT_NAME[tiers[j]], float(_tobj[j].agl),
					Vector2(_tobj[j].vel.x, _tobj[j].vel.z).length(), caps]
			print.call_deferred(line + " |" + _attn_mob())  # (deferred: console output costs milliseconds on Windows, not the tick's)


## (--attnlog) Per pilot: how many living BETA (not the Laser-class) are within 50 m and 150 m of it,
## and how many of those within 150 m are closing on it (moving its way): the mob, either way.
func _attn_mob() -> String:
	var n := PackedInt32Array()
	n.resize(_tn * 3)
	for c: Dictionary in _active:
		if not balive(c) or _ki[int(c["id"])] == K_LASER:
			continue
		var p: Vector3 = bpos(c)
		var lp = c.get("_mob")
		c["_mob"] = p
		var mv := p - (lp as Vector3) if lp is Vector3 else Vector3.ZERO
		var ml := Vector2(mv.x, mv.z).length()
		for j in _tn:
			if _tpil[j] == 0:
				continue
			var dx := _tpx[j] - p.x
			var dz := _tpz[j] - p.z
			var d2 := dx * dx + dz * dz
			if d2 < 150.0 * 150.0:
				n[j * 3 + 1] += 1
				if d2 < 50.0 * 50.0:
					n[j * 3] += 1
				if ml > 0.5 and (mv.x * dx + mv.z * dz) / (ml * sqrt(d2) + 0.001) > 0.7:
					n[j * 3 + 2] += 1
	var out := ""
	for j in _tn:
		if _tpil[j] != 0:
			out += "  slot %d near50 %d near150 %d closing %d dmg %.0f" % [_tslot[j], n[j * 3], n[j * 3 + 1], n[j * 3 + 2],
				float((Game.stats.get(_tslot[j], {}) as Dictionary).get("dmg", 0.0))]
	return out


## A hanger (Tank-class ROLE_HANG) holds off till its prey is down, swamped (clingers on it), close, or it's hit.
func _hanging(c: Dictionary, id: int, p, d: float) -> bool:
	if _vrole[id] != ROLE_HANG or c.has("rxt") or d < 35.0:
		return false
	if int(p.slot) >= Allies.SLOT_BASE:
		return false  # (an allied unit is never downed or swamped: a hanger waited 70 m off one for good, bugs 2026-10-25, the soak)
	if p.get("downed") == true:
		return false
	var lt = p.get("latched")
	return not (lt is int and int(lt) > 0)


## A claimant's own spot round its pilot (its bearing fixed by its id): far off it swings wide to come
## in from there, closing to the pilot itself (they surround it and close from every side at once).
func _attn_flank(id: int, d: float) -> Vector3:
	var a := _hash01(float(id) * 0.7548777 + 5.3) * TAU
	var r := clampf((d - 12.0) * 0.45, 0.0, ATTN_FLANK_R)
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


static func _hspeed(p) -> float:
	var v = p.get("vel")
	return Vector2(v.x, v.z).length() if v is Vector3 else 0.0


## How exposed a pilot is to the BETA on the ground (the attention budget's tier).
static func _attn_tier(t) -> int:
	if _on_foot(t) or t.get("downed") == true:
		return AT_EXPOSED
	var v = t.get("vel")
	var hs := Vector2(v.x, v.z).length() if v is Vector3 else 0.0
	var agl := float(t.agl)
	if agl < 4.0:
		return AT_GROUND if hs < 15.0 else AT_LOW
	if agl < 30.0:
		return AT_LOW if hs < 25.0 else AT_FAST
	return AT_HIGH


## Host, _behave: one with no claim on a pilot keeps with its herd. Returns its move (velocity). p,
## to, d: the nearest pilot (a Destroyer still tramples it if it's in the way: _charge).
func _herd_move(c: Dictionary, id: int, ki: int, p, to: Vector3, d: float, dt: float, pilot := true) -> Vector3:
	var bi := _bl[id]
	var b: Dictionary = blobs[bi]
	var bp := _bpos[bi]
	var off: Vector3 = boff(c)
	var av: Vector3 = b.get("av", Vector3.ZERO)
	var pos: Vector3 = bpos(c)
	var hx := bp.x + off.x + av.x * ATTN_LEAD - pos.x
	var hz := bp.z + off.z + av.z * ATTN_LEAD - pos.z
	# A herd at rest with a pilot in sight but out of reach of a claim: its broken-off ones don't
	# stand at their places (the Developer 2026-10-19: "destroyers have stopped here and aren't
	# approaching"); they edge in toward the nearest pilot, slowly, till they're in reach and the
	# budget decides who goes in (_attend). (Its mass, the formation, stays where its driver left it.)
	var creep_at := minf(float(ATTN_PICK_R[ki]) * ATTN_CREEP_STOP, ATTN_CREEP_MAX)
	if pilot and _ag[bi] == 1 and d > creep_at and d > 0.1:
		_goal[id] = G_CREEP
		var k := (d - creep_at) / d
		hx = to.x * k
		hz = to.z * k
		if ki == K_DESTROYER:
			return _charge(c, id, KINDS["destroyer"], p, to, d, dt, Vector3(hx, 0.0, hz), float(ATTN_CREEP_V[ki]))
		var cw := Vector3(hx, 0.0, hz).normalized() * minf(float(ATTN_CREEP_V[ki]), Vector2(hx, hz).length() * ATTN_GAIN)
		var cy: float = byaw(c)
		var ctr := _kturn[ki] * dt
		var cturn := clampf(angle_difference(cy, atan2(-cw.x, -cw.z)), -ctr, ctr)
		set_byaw(c, cy + cturn)
		if ki == K_GRAPPLER:
			if ((_fx[c["id"]] & X_GB) != 0):
				_fx[c["id"]] &= ~X_GB
			_g_turn(c, cturn / maxf(dt, 0.001), ((_fx[c["id"]] & X_GST) != 0))
			_fx[c["id"]] &= ~X_GST
		return cw
	if ki == K_DESTROYER:
		return _charge(c, id, KINDS["destroyer"], p, to, d, dt, Vector3(hx, 0.0, hz), Vector2(av.x, av.z).length() + Vector2(hx, hz).length() * 0.5)
	if ki == K_GRAPPLER and ((_fx[c["id"]] & X_GB) != 0):
		_fx[c["id"]] &= ~X_GB  # (no longer braced against a prey)
		_g_turn(c, 0.0, true)
	var want := Vector3(av.x + hx * ATTN_GAIN, 0.0, av.z + hz * ATTN_GAIN)
	var sp := want.length()
	if sp < 0.4 or (av.x * av.x + av.z * av.z < 0.25 and hx * hx + hz * hz < HERD_SETTLE[ki] * HERD_SETTLE[ki]):
		# (at its place, or near enough with its herd standing: it stands. Within a few metres of it, the ones round it
		# at theirs shouldering it off, it pressed on at its place for good with its legs running: bugs 2026-10-25, the
		# stall watch's "spot")
		if ki == K_GRAPPLER and not ((_fx[c["id"]] & X_GST) != 0):
			_fx[c["id"]] |= X_GST  # (at its place, its herd standing: it stands on guard, not its charge cycle in place: bugs 2026-10-25)
			_g_turn(c, 0.0, true)
		elif ki == K_GRAPPLER and ((_fx[c["id"]] & X_TV) != 0):
			_g_turn(c, 0.0)
		return Vector3.ZERO
	if ki == K_GRAPPLER and ((_fx[c["id"]] & X_GST) != 0):
		_fx[c["id"]] &= ~X_GST
		_g_turn(c, 0.0, true)
	var top := _kspeed[ki]
	if sp > top:
		want *= top / sp
	var y0: float = byaw(c)
	var tr := _kturn[ki] * dt
	var turn := clampf(angle_difference(y0, atan2(-want.x, -want.z)), -tr, tr)
	set_byaw(c, y0 + turn)
	if ki == K_GRAPPLER:
		_g_turn(c, turn / maxf(dt, 0.001))
	return want


func _laser_follow(c: Dictionary, id: int, dt: float) -> Vector3:
	_goal[id] = G_GROUP
	if c.has("lfs") or c.has("lam"):
		c["lv"] = 0.0  # (irradiating: braced where it stands; or turning its eye on a pilot: LaserNet THE EYE CONE)
		return Vector3.ZERO
	var bi := _bl[id]
	var b: Dictionary = blobs[bi]
	var bp := _bpos[bi]
	var off: Vector3 = boff(c)
	var av: Vector3 = b.get("av", Vector3.ZERO)
	var pos: Vector3 = bpos(c)
	var hx := bp.x + off.x + av.x * ATTN_LEAD - pos.x
	var hz := bp.z + off.z + av.z * ATTN_LEAD - pos.z
	var want := Vector3(av.x + hx * ATTN_GAIN, 0.0, av.z + hz * ATTN_GAIN)
	var sp := want.length()
	if sp < 0.4:
		c["lv"] = 0.0
		return Vector3.ZERO
	if sp > LASER_FOLLOW_V:
		want *= LASER_FOLLOW_V / sp
		sp = LASER_FOLLOW_V
	var y0: float = byaw(c)
	set_byaw(c, y0 + clampf(angle_difference(y0, atan2(-want.x, -want.z)), -LASER_TURN * dt, LASER_TURN * dt))
	c["lv"] = sp
	return want


## Host, _activate's forgetting: one with no claim, far from every pilot and near its place in an
## awake formation goes back into the mass (moving on with it, drawn in it) instead of lying
## dormant where it stood. Returns whether it did. The clients are told (Net EV_BETA_REJOIN:
## remote_rejoin), so their puppet of it goes back into the mass too, as the host draws it.
func _rejoin(c: Dictionary) -> bool:
	if not _rejoin_ok(c):
		return false
	var id: int = c["id"]
	_put_back(c)
	if _attn_log:
		print.call_deferred("ATTN host rejoin #%d (%s): back in its mass" % [id, bkind(c)])
	return true


## Beside the spectator's machine (THE ONLOOKER, swarm_state.gd): kept broken off.
func _by_onlooker(x: float, z: float) -> bool:
	return _onlooker != Vector2.INF and _onlooker.distance_squared_to(Vector2(x, z)) < (ONLOOKER_R + ONLOOKER_KEEP) * (ONLOOKER_R + ONLOOKER_KEEP)


## Within ATTN_REJOIN_R of its place in an awake formation's mass.
func _at_place(c: Dictionary) -> bool:
	var b: Dictionary = blobs[bblob(c)]
	if b.get("asleep", false):
		return false
	var bp: Vector3 = b["pos"]
	var off: Vector3 = boff(c)
	var pos: Vector3 = bpos(c)
	return Vector2(bp.x + off.x - pos.x, bp.z + off.z - pos.z).length() <= ATTN_REJOIN_R


## Could it go back into its mass now (_rejoin's test, no side effects)?
func _rejoin_ok(c: Dictionary) -> bool:
	var id: int = c["id"]
	if not balive(c) or ((_fx[c["id"]] & X_INERT) != 0) or c.has("swing") or ((_fl[c["id"]] & F_LATCHED) != 0) or (_fl[id] & (F_PREY | F_DOWN)) != 0:
		return false
	if c.has("wdraw") or c.has("wclimb"):
		return false  # (THE SEAWALL's Tank-class going at the wall / up it: SeawallSite.swarm_pass)
	var b: Dictionary = blobs[bblob(c)]
	if b.get("asleep", false):
		return false
	var bp: Vector3 = b["pos"]
	var off: Vector3 = boff(c)
	var pos: Vector3 = bpos(c)
	var hd := Vector2(bp.x + off.x - pos.x, bp.z + off.z - pos.z).length()
	if hd > ATTN_REJOIN_R:
		return false
	if not gen_walk.is_empty() and gen_walk.has(id) and hd > float(HERD_SETTLE[_ki[id]]) + 2.0 and Engine.get_physics_frames() < int(gen_walk[id]):
		return false  # (just out of a generator's hole: all the way to its place, not a heap of them at the hole)
	# Not where _activate would break it off again at once: no target at all (a dead pilot, a wreck
	# or unit the swarm is still handed) in reach of its place, or it'd go round and round.
	var hx := bp.x + off.x
	var hz := bp.z + off.z
	if _by_onlooker(hx, hz):
		return false
	var reach := LASER_ACTIVE_R if bkind(c) == "laser" else ACTIVE_R  # (the Laser-class break off from further: _activate_lasers)
	for t in targets:
		var sp: Vector3 = t.sim_pos
		var rr := reach * (1.7 if _on_foot(t) and bkind(c) != "laser" else 1.0) + ATTN_REJOIN_R
		if (sp.x - hx) * (sp.x - hx) + (sp.z - hz) * (sp.z - hz) < rr * rr:
			return false
	return true


## Back into its formation's mass (host and clients alike): at its own place, or at `place`, facing `yaw` (THE PUT-BACK).
func _to_mass(c: Dictionary, place := Vector3.INF, yaw := NAN) -> void:
	var b: Dictionary = blobs[_bl[c["id"]]]
	_glide_reset(int(c["id"]))
	if place == Vector3.INF:
		_own_place(c, b)
	else:
		if not _home.has(int(c["id"])):
			_home[int(c["id"])] = _off[c["id"]]
		_set_place(c, b, place)
	var bp: Vector3 = b["pos"]
	var off: Vector3 = _off[c["id"]]
	_det[c["id"]] = 0
	_pos[c["id"]] = Vector3(bp.x + off.x, bp.y, bp.z + off.z)
	_yaw[c["id"]] = float(b.get("hd", PI)) + float(c.get("yj", 0.0))  # (back in the mass: its way)
	if not is_nan(yaw) and absf(angle_difference(float(_yaw[c["id"]]), yaw)) > 0.02:
		_yaw[c["id"]] = yaw
		(b.get_or_add("odd", {}) as Dictionary)[int(c["id"])] = c  # (its herd's way again once it sets off: _face_travel)
	_v[c["id"]] = 0.0  # (stage 2: its speed, "has charged" and gait code are rows: the old c.erase("v") / c.erase("gz"))
	_vhas[c["id"]] = 0
	_gz[c["id"]] = 0.0
	for k in ["dwl", "dwu", "gb", "tv", "gq", "dmx", "ax", "alv", "avl", "gpin", "wu", "uf", "lp", "lps", "zp", "lv", "lcd", "gst", "lpp", "dbk", "dsw", "dsd"]:
		c.erase(k)
	_fx[c["id"]] &= ~(X_LP | X_DWL | X_DWU | X_GB | X_GST | X_WU | X_TV)  # (STAGE 2b: the keys of that list that are bits now)
	(b["pinned"] as Array).erase(c)
	_lift[c["id"]] = 0.0
	var data := Color(_claw_x(c) if KIND_OF[_ki[c["id"]]] == "grappler" else 0.0, 0.0, 0.0, float(_ph[c["id"]]))
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	_place(c)


func _charge(c: Dictionary, id: int, info: Dictionary, p, to: Vector3, d: float, dt: float, steer := Vector3.INF, vcap := INF, keen := false) -> Vector3:
	var yaw := float(byaw(c))
	var v := _v[c["id"]]
	# (steer: keeping with its herd (_herd_move): it runs for its place in the mass, at most vcap,
	# and p / to are only the nearest pilot, for the trample: it doesn't go for them)
	var herd := steer.x != INF
	var sv := steer if herd else to
	var sd := sv.length() if herd else d
	# A herd, not a drill: each runs at its own top speed (D_SPEED_VAR either way, fixed by its
	# id) and weaves a little off the straight line while it's still well out (D_WEAVE_DEG, a
	# slow sway of its own; gone inside D_WEAVE_NEAR: the last stretch is dead straight at its
	# prey, as before). The fast ones run up on the slow and shoulder past (_separate).
	var h1 := _hash01(float(id) * 0.618034 + 3.7)
	var top := _d_top(id)
	if c.has("dfv"):
		v = float(c["dfv"])  # (tests, --dimpact-test: held at this speed and heading)
		yaw = float(c["dfy"])
	elif herd and sd < ATTN_D_HOME:
		# At its place in a herd that's standing (or keeping pace with one on the move: vcap below).
		v = maxf(v - float(info["brake"]) * dt, 0.0)
		_fx[c["id"]] &= ~X_DWU
		if v < D_WIND_V:
			_fx[c["id"]] &= ~X_DWL
	elif herd or (d < D_CHARGE_R and p.alive):
		var want := atan2(-sv.x, -sv.z)
		if sd > D_WEAVE_NEAR:
			var h2 := _hash01(float(id) * 1.3247 + 11.1)
			want += deg_to_rad(D_WEAVE_DEG) * clampf((sd - D_WEAVE_NEAR) / 200.0, 0.0, 1.0) 				* sin(_herd_t * (0.4 + 0.35 * h2) + h1 * 40.0)
		if float(c.get("dbk", 0.0)) > D_BLOCK_T:
			c["dsw"] = _herd_t + D_SWING_T  # (pressed against another Destroyer-class this long: it swings off to one side, round it,
			c.erase("dbk")  # and keeps to that line a while: swung back the moment it came free it went round and round on the spot)
		if c.has("dsw"):
			if _herd_t < float(c["dsw"]):
				want += D_BLOCK_SWING * float(c.get("dsd", 1.0 if id % 2 == 0 else -1.0))  # (away from what it was pressed against: dsd, _separate)
			else:
				c.erase("dsw")
		var err := angle_difference(yaw, want)
		var k := clampf((v - D_CRAWL) / (top - D_CRAWL), 0.0, 1.0)
		var rate := deg_to_rad(lerpf(float(info["turn_slow"]), float(info["turn"]), k)) * (ATTN_D_TURN_K if keen else 1.0)
		yaw += clampf(err, -rate * dt, rate * dt)
		if absf(err) < deg_to_rad(D_CHARGE_ARC):
			if herd:
				_fx[c["id"]] &= ~X_DWU
				_fx[c["id"]] |= X_DWL  # (no wind-up: it's only keeping up with its herd)
				v = minf(v + _d_accel(v, top) * dt, top)
			elif ((_fx[c["id"]] & X_DWU) != 0):
				# Winding up to charge: head down, digging in (the shader's), turning to keep its
				# prey in front; then it launches.
				_dwu[c["id"]] = float(_dwu[c["id"]]) - dt
				_fx[c["id"]] |= X_DWU
				if float(_dwu[c["id"]]) <= 0.0:
					_fx[c["id"]] &= ~X_DWU
					_fx[c["id"]] |= X_DWL
					v = minf(v + _d_accel(v, top) * dt, top)
			elif v < D_WIND_V and not ((_fx[c["id"]] & X_DWL) != 0) and _d_standing(c):
				_d_wind(c)
			else:
				_fx[c["id"]] |= X_DWL  # (charging: no wind-up again till it's stood still)
				v = minf(v + _d_accel(v, top) * dt, top)
		else:
			v = maxf(v - float(info["brake"]) * dt, minf(v, D_CRAWL))  # overshot: slow, and swing round
			_fx[c["id"]] &= ~X_DWU
	else:
		v = maxf(v - float(info["brake"]) * dt, 0.0)
		_fx[c["id"]] &= ~X_DWU
		if v < D_WIND_V:
			_fx[c["id"]] &= ~X_DWL
	if v > vcap:
		v = maxf(vcap, v - float(info["brake"]) * ATTN_D_BRAKE_K * dt)  # (up with its place in the herd: it eases off to keep pace)
	if c.has("dst"):  # (stunned by a Type-92's last plate, ShieldBlock.plate_brace: held where it stands, then winds up again)
		if _herd_t < float(c["dst"]):
			v = 0.0
			_fx[c["id"]] &= ~X_DWL
			_fx[c["id"]] &= ~X_DWU
		else:
			c.erase("dst")
	if _dlog and not herd:
		_dlog_charge(c, p, to, d, yaw, v, dt)
	if _herd_log and d < 40.0 and not c.has("hl"):
		c["hl"] = true
		LogBatch.out("HERDARRIVE #%d t %.2f v %.1f" % [c["id"], _herd_t, v])
	set_byaw(c, yaw)
	_vset(c, v)
	_d_gait(c, v, yaw, dt)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	# Shoulder apart from the other Destroyers (a line doesn't merge into one heap). Done by the
	# separation pass (_separate, a spatial hash: not every Destroyer against every other);
	# this all-pairs loop is only the --nosep A/B.
	var pos: Vector3 = bpos(c)
	if not _sep_on:
		for o in _dact:
			if is_same(o, c) or not balive(o):
				continue
			var op: Vector3 = bpos(o)
			var dx := pos.x - op.x
			var dz := pos.z - op.z
			var dd := dx * dx + dz * dz
			if dd < D_SPACING * D_SPACING and dd > 0.0001:
				var l := sqrt(dd)
				var push := (D_SPACING - l) * minf(1.0, dt * 3.0) / l
				pos.x += dx * push
				pos.z += dz * push
		set_bpos(c, pos)
	# Contact, in its own frame: along its heading and across it.
	if p.alive and p.agl < float(info["h"]) + 1.0 and _cd[id] <= 0.0 and v > 4.0 and not _on_foot(p):
		var along := to.dot(fwd)
		var across := absf(to.x * fwd.z - to.z * fwd.x)
		if along > -float(info["len"]) * 0.3 and along < float(info["len"]) * 0.5 + 2.0 and across < float(info["r"]) + 1.5:
			_nx_d_hit(id, p, pos, yaw, v, top, along, across)
	if _soft_n > 0 and v > D_CRUSH_V:
		_under_foot(c, pos, fwd, v, info)
	return fwd * v


## THE DESTROYER-CLASS ON SLOPES (scripts/d_slope.gd: the limits, the ways round), after the step: the ground ahead of each looked
## at every DSlope.EVERY ticks; only one on or before a steep slope is held to its speed there (_v) and swung off its line
## (dsw, dsd, as round a building), found a way round by where it's going (_d_going).
var _dsl := {}  # id -> DSlope.On
var d_slope_n := [0, 0, 0]  # (tests: looks round, pushes up, the most at once)


func _d_slope_pass(dt: float) -> void:
	if DSlope.off or Terrain.interior != null:
		return
	var ev := DSlope.EVERY / 2 if half_on else DSlope.EVERY
	for i in range(_tick % ev, _dact.size(), ev):
		_d_slope_look(_dact[i])
	if _dsl.is_empty():
		return
	d_slope_n[2] = maxi(d_slope_n[2], _dsl.size())
	for id: int in _dsl.keys():
		var o: DSlope.On = _dsl[id]
		if _herd_t - o.seen > 1.0:
			_dsl.erase(id)  # (dead, or gone dormant or back into its herd's mass: it starts afresh)
			continue
		_d_slope_wall(id, o)
		if _v[id] > o.cap:
			_vset(creatures[id], maxf(o.cap, _v[id] - (28.0 + DSlope.BRAKE) * dt))  # (28: what it gains itself at the most, KINDS accel)


## A face too steep for it is a wall to it, whatever moves it (its own run, the crowd's shove): it slides along it, never up.
func _d_slope_wall(id: int, o: DSlope.On) -> void:
	var p := _pos[id]
	var was := o.at
	o.at = p
	if was == Vector3.INF or (is_equal_approx(p.x, was.x) and is_equal_approx(p.z, was.z)):
		return
	var m := Vector2(p.x - was.x, p.z - was.z)
	var g := DSlope.up(_th, p.x, p.z)
	var up := m.dot(g)
	var f := g.length()
	if up <= 0.0 or f <= maxf(DSlope.T_PUSH, o.lim) or m.length_squared() > 400.0:  # (over 20 m in a tick: put somewhere)
		return
	m -= g * (up / (f * f))
	p = Vector3(was.x + m.x, 0.0, was.z + m.y)
	p.y = Terrain.height(p.x, p.z)
	_pos[id] = p
	o.at = p
	if _v[id] < 1.0:
		_place(creatures[id], false)
	elif _gin[id] != 0:
		_gput(creatures[id], id, p)


func _d_slope_look(c: Dictionary) -> void:
	var id: int = c["id"]
	if _alive[id] == 0:
		return
	var o: DSlope.On = _dsl.get(id) if not _dsl.is_empty() else null
	var p := _pos[id]
	var cap := DSlope.ahead(_th, p.x, p.z, _yaw[id], _v[id], o != null, o.lim if o != null else 0.0)
	if o == null and cap == INF:
		return
	if (_fx[id] & X_INERT) != 0 or c.has("dfv"):  # (dfv: a story's charge, or a test's, held to its own speed and line)
		_dsl.erase(id)
		return
	if o == null:
		o = DSlope.On.new()
		o.best_t = _herd_t
		_dsl[id] = o
	o.seen = _herd_t
	if cap < DSlope.WALK_V and o.open and absf(angle_difference(_yaw[id], o.head)) < 0.35:
		cap = DSlope.WALK_V  # (off the steep bit it stands on, by the way it found: never held there)
	o.cap = cap
	if _herd_t >= o.seek_t:
		o.seek_t = _herd_t + DSlope.SEEK
		_d_slope_way(c, id, o, p, _v[id])
		if o.cap == INF and o.turn == 0.0 and not o.shut:
			_dsl.erase(id)


func _d_slope_way(c: Dictionary, id: int, o: DSlope.On, p: Vector3, v: float) -> void:
	d_slope_n[0] += 1
	var to := _d_going(c, id, p)
	var dist := to.length()
	var was := o.push_t
	if dist < ATTN_D_HOME:  # (there, or nowhere to go: it stands)
		o.turn = 0.0
		o.shut = false
		o.open = false
		return
	DSlope.seek(_th, o, p.x, p.z, to, dist, _herd_t, 1.0 if id % 2 == 0 else -1.0, _atk[id] == 0 or (_fl[id] & F_PREY) != 0, _d_unseen(p))
	if o.push_t > was:
		d_slope_n[1] += 1
	if o.turn != 0.0:
		c["dsd"] = o.turn / D_BLOCK_SWING
		c["dsw"] = _herd_t + DSlope.HOLD
	if o.shut:
		# (no charge up there: no wind-up for one either; the way clear again and stood still, it winds up as ever)
		_fx[id] = (_fx[id] & ~X_DWU) | X_DWL
	elif v < D_WIND_V:
		_fx[id] &= ~X_DWL


func _d_unseen(p: Vector3) -> bool:
	for q in humans:
		if Vector2(q.x - p.x, q.z - p.z).length_squared() < 360000.0:  # (600 m)
			return false
	return true


## Where a Destroyer-class is going (_behave's own choice): from p to it, flat; ZERO nowhere.
func _d_going(c: Dictionary, id: int, p: Vector3) -> Vector2:
	var fl := _fl[id]
	var at := -1
	if (fl & F_PREY) != 0:
		at = _tobj.find(c.get("prey"))
	else:
		if (_fx[id] & X_SP) != 0:
			return Vector2(_spv[id].x - p.x, _spv[id].y - p.z)
		var cl := _atk[id] - 1 if _attn_on else -2
		var bk := INF
		for j in _tn:
			if _tpil[j] != 0 and cl != -2 and _tslot[j] != cl:
				continue
			var kk := Vector2(_tpx[j] - p.x, _tpz[j] - p.z).length() * _twd[j]
			if kk < bk and (_tpil[j] != 0 or kk < D_CHARGE_R):
				bk = kk
				at = j
	var to := Vector2.ZERO
	if at >= 0:
		to = Vector2(_tpx[at] - p.x, _tpz[at] - p.z)
	elif (_fx[id] & X_LP) != 0:
		to = Vector2(_lpv[id].x - p.x, _lpv[id].y - p.z)
	else:
		var b: Dictionary = blobs[_bl[id]]
		var bp: Vector3 = b["pos"]
		var av: Vector3 = b.get("av", Vector3.ZERO)
		return Vector2(bp.x + _off[id].x + av.x * ATTN_LEAD - p.x, bp.z + _off[id].z + av.z * ATTN_LEAD - p.z)
	var d := to.length()
	if not _rail_f.is_empty() and d > _rail_near:
		var rw := RoadRails.way(p.x, p.z, p.y, to.x / d, to.y / d, _hash01(float(id) * 0.618034 + 0.17), _rail_f)
		if rw != Vector2.ZERO:
			to = rw * d
	return to


## SOLID ALLIES (the Developer 2026-11-04: "it needs collision with beta"): an allied walker (Allies.solids: x, z, its
## body's radius; the A-6 Intruder) is a body the BETA can't walk through: an active one overlapping it (by its own
## radius, most of it) is pushed out the shortest way, after the separation (native or not), the grid's cells round it
## only. The Laser-class, the clinging and the airborne are left alone. Its attackers stand at its edge; a Destroyer's
## charge into it is _nx_d_hit's.
func _solid_push() -> void:
	var al = Game.allies
	if al == null or (al.solids as PackedVector3Array).is_empty():
		return
	for s: Vector3 in al.solids:
		var gx := floori(s.x / 32.0)
		var gz := floori(s.y / 32.0)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell = _grid.get(Vector2i(gx + dx, gz + dz))
				if cell == null:
					continue
				for c: Dictionary in (cell as Array).duplicate():
					if not (_alive[c["id"]] != 0):
						continue
					var id: int = c["id"]
					if _ki[id] == K_LASER or (_fl[id] & (F_LATCHED | F_AIR)) != 0:
						continue
					var p: Vector3 = _pos[c["id"]]
					var r: float = s.z + float(_RADIUS[KIND_OF[_ki[c["id"]]]]) * 0.7
					var ox := p.x - s.x
					var oz := p.z - s.y
					var d2 := ox * ox + oz * oz
					if d2 >= r * r or d2 < 1e-6:
						continue
					var l := sqrt(d2)
					p.x = s.x + ox / l * r
					p.z = s.y + oz / l * r
					p.y = Terrain.height(p.x, p.z)
					_pos[c["id"]] = p
					if _ki[id] != K_DESTROYER or _v[c["id"]] < 1.0:
						_place(c, false)
					elif _gin[id] != 0:
						_gput(c, id, p)


## Is a Hive's spire between a BETA at a and a machine at b (its blow or its body would go through the rock)? Asked only as one lands.
func _spire_hides(a: Vector3, b: Vector3) -> bool:
	return _spire != null and HiveSpireShape.hides(a + Vector3(0, 6.0, 0), b + Vector3(0, 7.0, 0))


## A Destroyer-class's body meets its prey (in its contact box, closing: _charge checked): the hit by what the prey is.
func _nx_d_hit(id: int, p, pos: Vector3, yaw: float, v: float, top: float, along: float, across: float) -> void:
	var info: Dictionary = KINDS["destroyer"]
	# (the contact box is flat, x and z only, and the prey's agl is over the ground under IT: a machine up on THE SEAWALL's
	# walkway, 64 m over the beach, read as in reach of a Destroyer-class ramming the wall's face below it, and was thrown
	# down on the walkway. The Developer 2026-12-05: "a10 got toppled by a destroyer charge, a10 is on top of the wall",
	# "same happened to me". Its feet more than its height above (or below) the Destroyer's: out of its reach)
	if _spire_hides(pos, p.sim_pos):
		_cd[id] = 0.5
		return
	var lift := PilotMech.HOVER_HEIGHT * 1.5 * float(p.mech_hover) + float(p.mech_lift) if p.get("mech_lift") != null else 0.0  # (an A-10 up on its units: its height's only drawn, its sim_pos on the ground; a player 2026-12-27, NDIV-8Q)
	if absf((p.sim_pos as Vector3).y + lift - pos.y) > float(info["h"]) + 1.0:
		if _dlog:
			LogBatch.out("DESTROYER contact slot %d: %.0f m over it, out of reach" % [p.slot, (p.sim_pos as Vector3).y - pos.y])
		_cd[id] = 0.5  # (not asked again every frame while it butts the wall under it)
		return
	_cd[id] = 2.0
	if int(p.slot) >= Allies.SLOT_BASE:
		# An allied unit (a convoy's truck, an emplacement): the old rule, run down or clipped.
		var square := v >= D_TRAMPLE_V and across < float(info["w"]) * 0.36 and along > -2.0
		if p.get("solid_r") != null and float(p.solid_r) > 0.0:
			# (a walker, the A-6: head on, it's flattened but it stops the charge dead; a glancing blow knocks it over
			# and the Destroyer runs on: Allies._walker_hit. Its next step starts from a stand: its v taken here)
			square = across < float(info["w"]) * 0.36 and along > -2.0
			if p.get("def") is Dictionary and bool(p.def.get("tank_proof", false)):
				square = square and v >= top * 0.75  # (the A-10, heavier: only one at full tilt bowls it over; Allies._walker_hit)
			if square:
				_v[id] = 0.0
				_vhas[id] = 1
		player_hit.emit(p.slot, "torso", 999.0, "destroyer" if square else "destroyer_clip")
	elif p.get("downed") == true:
		if _dlog:
			LogBatch.out("DESTROYER contact slot %d v %.1f: over the downed machine -> CRUSHED" % [p.slot, v])
		player_hit.emit(p.slot, "torso", 999.0, "destroyer")  # lying in its path: crushed flat
	else:
		var sp: Vector3 = p.sim_pos
		var hit := DestroyerImpact.describe(pos, yaw, v, top, sp, p.vel)
		if _dlog:
			LogBatch.out("DESTROYER contact slot %d agl %.1f (%.0f m over its feet) v %.1f (%.0f%% of its top) along %.1f across %.1f -> %s" % [p.slot, p.agl,
				sp.y - pos.y, v, v / top * 100.0, along, across, DestroyerImpact.band_name(hit[0], hit[2])])
		# A ram names its actual attacker. The first four fields still
		# describe the shove and leg. A top impact owns its fifth field.
		var part: String = hit[1] + (",%d" % id if hit[0] == "destroyer_ram" else "")
		player_hit.emit(p.slot, part, hit[2], hit[0])


func _under_foot(c: Dictionary, pos: Vector3, fwd: Vector3, v: float, info: Dictionary) -> void:
	if c.has("uf") and fposmod(_bt - float(c["uf"]), BT_WRAP) < 1.5:
		return
	for j in _tn:
		if _tm[j] != TM_SOFT:
			continue
		var o = _tobj[j]
		if int(o.slot) >= Allies.SLOT_BASE or not o.alive or not _on_foot(o) or float(o.agl) > 6.0:
			continue
		var rx := _tpx[j] - pos.x
		var rz := _tpz[j] - pos.z
		var along := rx * fwd.x + rz * fwd.z
		var across := absf(rx * fwd.z - rz * fwd.x)
		if along > -float(info["len"]) * 0.45 and along < float(info["len"]) * 0.5 and across < float(info["r"]):  # (r: its planted feet)
			if absf((o.sim_pos as Vector3).y - pos.y) > float(info["h"]) + 1.0:
				continue  # (up on the wall's walkway over it, or below: out of its feet's reach, as _nx_d_hit)
			c["uf"] = _bt
			if _dlog or _pod_log:
				LogBatch.out("UNDERFOOT destroyer #%d over slot %d (%s) at %.1f m/s, along %.1f across %.1f" % [c["id"], o.slot, o.phase, v, along, across])
			player_hit.emit(o.slot, "torso", 999.0 if v >= D_TRAMPLE_V else 60.0, "destroyer")


## --dlog: a Destroyer's charge, twice a second while it's within 250 m of its prey: speed,
## heading error, measured turn rate; and each overshoot (prey passes behind it) until it has
## swung round to charge again: how far past it ran and how long the swing took.
func _dlog_charge(c: Dictionary, p, to: Vector3, d: float, yaw: float, v: float, dt: float) -> void:
	var err := rad_to_deg(angle_difference(yaw, atan2(-to.x, -to.z)))
	var rate := rad_to_deg(absf(angle_difference(float(byaw(c)), yaw))) / maxf(dt, 0.001)
	c["dl_t"] = float(c.get("dl_t", 0.0)) + dt
	if d < 250.0 and float(c["dl_t"]) >= 0.5:
		c["dl_t"] = 0.0
		LogBatch.out("DCHARGE #%d  d %.0f m  v %.1f m/s  err %+.0f deg  turn %.1f deg/s" % [c["id"], d, v, err, rate])
	if not c.has("dl_pass") and absf(err) > 90.0 and v > 20.0 and d < 120.0:
		c["dl_pass"] = [bpos(c), Time.get_ticks_msec(), 0.0]
		LogBatch.out("DOVERSHOOT #%d passed its prey at %.1f m/s" % [c["id"], v])
	elif c.has("dl_pass"):
		var pp: Array = c["dl_pass"]
		pp[2] = maxf(float(pp[2]), (bpos(c) - (pp[0] as Vector3)).length())
		if absf(err) < D_CHARGE_ARC:
			LogBatch.out("DOVERSHOOT #%d swung round after running %.0f m past, %.1f s; charging again at %.1f m/s" % [c["id"], pp[2],
				(Time.get_ticks_msec() - int(pp[1])) / 1000.0, v])
			c.erase("dl_pass")


## Swing its heading toward `want` at its kind's turn rate (TURN_DEG). Returns the new yaw.
func _turn_to(c: Dictionary, ki: int, want: float, dt: float) -> float:
	var yaw := float(byaw(c))
	var r := _kturn[ki] * dt
	yaw += clampf(angle_difference(yaw, want), -r, r)
	set_byaw(c, yaw)
	return yaw


## A Grappler-class pivoting (rate: its heading's turn, rad/s): the swarm shader's turn signal
## in INSTANCE_CUSTOM.z (claws locked on, the body leaning, the legs stamping round), rewritten
## only when it changes by a step (near mesh only: the far boxes don't animate it).
## Braced (c["gb"]: planted against its prey, not walking) adds G_BRACE_Z: the shader stops
## its walk cycle and sets it in a crouched guard.
func _g_turn(c: Dictionary, rate: float, force := false) -> void:
	var tv := lerpf(float((_gtv[c["id"]] if (_fx[c["id"]] & X_TV) != 0 else 0.0)), clampf(rate / 3.5, -1.0, 1.0), 0.5)
	_gtv[c["id"]] = tv
	_fx[c["id"]] |= X_TV
	var z := snappedf(tv, 0.1)
	if z == 0.0 and rate == 0.0:
		_fx[c["id"]] &= ~X_TV
	if ((_fx[c["id"]] & X_GB) != 0) or ((_fx[c["id"]] & X_GST) != 0):
		z += G_BRACE_Z  # (braced against its prey; or standing at its place with its herd: gst, no charge cycle in place)
		if c.has("gpin") and ((_fx[c["id"]] & X_GB) != 0):
			z += G_PIN_Z
	elif _G_VAT and bdet(c):
		z += G_RUN_Z  # (the v2: hunting its prey, its charge cycle)
	if (force or z != _gz[c["id"]]) and balive(c):
		_gz[c["id"]] = z
		var ccd := Color(_claw_x(c), _cy(c, _lift[c["id"]]), z, float(_ph[c["id"]]))
		(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], ccd)
		_cdm[int(c["id"])] = ccd


## A Tank-class crouches for a pounce: it stops, the swarm shader drops it low, splays its legs
## and sets it trembling (INSTANCE_CUSTOM.z = 1 + the shader clock at the start), and a hiss
## gives it away to a pilot close by. The leap comes when _wu[c["id"]] runs out (_behave).
func _wind_up(c: Dictionary, id: int, rise := 0.0) -> void:
	_fl[id] |= F_WIND
	_wu[c["id"]] = randf_range(WIND_MIN, WIND_MAX + WIND_SPREAD) + WIND_HIGH * clampf((rise - 12.0) / (LEAP_RISE_MAX - 12.0), 0.0, 1.0)
	_fx[c["id"]] |= X_WU
	_gz[c["id"]] = 1.0 + _bt
	_set_lift(c, 0.0)
	_hiss(bpos(c))
	if _tlog_on:
		tl["wind"] = int(tl["wind"]) + 1
		tl["wind_s"] = float(tl["wind_s"]) + float(_wu[c["id"]])
	if _wlog:
		LogBatch.out("WINDUP #%d %.2f s at %.1f m (t %.2f)" % [c["id"], _wu[c["id"]], _nd[id], Time.get_ticks_msec() * 0.001])


func _end_wind(c: Dictionary) -> void:
	_fl[int(c["id"])] &= ~F_WIND
	_fx[c["id"]] &= ~X_WU
	c.erase("amb")
	_gz[c["id"]] = 0.0
	_set_lift(c, _lift[c["id"]])


## The wind-up's hiss, if it's close to this machine's pilot (WAV takes: frequent).
func _hiss(at: Vector3) -> void:
	var me = Game.player
	if me == null or Game.sfx == null:
		return
	var d: float = at.distance_to(me.pos)
	var now := Time.get_ticks_msec()
	if d < 70.0 and now - _hiss_t > 350:
		_hiss_t = now
		Game.sfx.play("tank_hiss", -6.0, 0.12, d, 1.0, 25.0)


## Waded into by a mech on foot: shoved aside, flung off its legs in a short tumble (no latching
## on from it: c["flung"]). out: the way it's knocked (flat, unit); v: the mech's speed.
func _fling(c: Dictionary, out: Vector3, v: float) -> void:
	if _fl[int(c["id"])] & F_WIND:
		_end_wind(c)
	if _wlog:
		LogBatch.out("FLUNG #%d by a mech at %.1f m/s" % [c["id"], v])
	var side := Vector3(-out.z, 0, out.x) * randf_range(-0.5, 0.5)
	c["lv"] = (out + side).normalized() * (6.0 + v * 0.8) + Vector3(0, 5.0 + v * 0.3, 0)
	_fl[c["id"]] |= F_AIR
	c["flung"] = true
	c["at"] = 0.0
	_set_flag(c, F_AIR, true)
	_lift[c["id"]] = 0.0


## A pilot's machine in reach of a small one (host; ti: the target's index). Soldier-class only die
## where a foot comes down on them (Stomp: swarm.stomp_under), not for being near the legs; a Tank-class rammed
## may burst or grab on (RAM_*). Allied units and pilots on foot keep the old rule: a small one
## pops under anything fast, a Tank-class in the way of a walker is flung aside.
func _contact(c: Dictionary, id: int, ki: int, p, ti: int, to: Vector3, d: float) -> void:
	var pv := Vector2(p.vel.x, p.vel.z).length()
	var tm := _tm[ti]
	if tm == TM_SOFT:
		# A W.E.E.V. has no mech-sized ram. A near miss mustn't kill either side.
		if _weev_contact(p) or p.agl >= _kh[ki] + 1.0:
			return
		if pv > 18.0:
			player_hit.emit(p.slot, "legs", 0.5 if ki == K_TANK else 2.5, "ram")
			hit(c, 99.0, Vector3.ZERO)
		elif ki == K_TANK and pv > 4.0 and d < _kr[ki] + 1.5 and d > 0.1 and -(p.vel.x * to.x + p.vel.z * to.z) > 0.3 * pv * d:
			_fling(c, -to / d, pv)  # (close, and in the way it's walking)
		return
	if tm == TM_DOWN:
		return  # lying there: they swarm over it and go for the hatch (the breach)
	if ki == K_WARRIOR:
		# (the Developer 2026-10-15: not every one near the legs dies: only those a foot comes down on,
		# Stomp / stomp_under. Here they just mill round the feet.)
		return
	if c.has("rm") and fposmod(_bt - float(c["rm"]), BT_WRAP) < RAM_CD:
		return
	c["rm"] = _bt
	var v := maxf(-(p.vel.x * to.x + p.vel.z * to.z) / maxf(d, 0.1), pv * 0.6)
	var pk := clampf((v - RAM_V0) / RAM_V1, RAM_K_MIN, RAM_K_MAX)
	if randf() < pk:
		var dmg := (RAM_DMG + RAM_DMG_V * v) * _dmg_k(id)
		_crush(c, p, 1)
		player_hit.emit(p.slot, "legs", dmg, "ram_tank")
		if ram_log:
			LogBatch.out("RAM tank #%d CRUSHED by slot %d at %.1f m/s (chance %.0f%%): %.1f damage to it" % [c["id"], p.slot, v, pk * 100.0, dmg])
		return
	var pl := clampf(RAM_LATCH - v * RAM_LATCH / RAM_LATCH_V, RAM_LATCH_MIN, RAM_LATCH)
	var grab: bool = not c.has("flung") and (_fl[id] & F_AIR) == 0 and randf() < pl and not _cling_full(p) and (_cling_people or p.get("people") != true)
	if ram_log:
		LogBatch.out("RAM tank #%d survived slot %d at %.1f m/s (crush %.0f%%, grab %.0f%%) -> %s" % [c["id"], p.slot, v, pk * 100.0, pl * 100.0,
			"LATCHED" if grab else ("flung" if pv > 4.0 else "held")])
	if grab and SwordCqb.held_catches(p, bpos(c) + Vector3(0, 7.0, 0)):
		_on_blade(c, p, bpos(c) + Vector3(0, 7.0, 0))
	elif grab and ShieldBlock.deflects(p, bpos(c) + Vector3(0, 7.0, 0)):
		_fling(c, -to / maxf(d, 0.1), maxf(pv, 8.0))  # (the Type-92 on that side knocks it away: ShieldBlock.deflects)
		if ram_log:
			LogBatch.out("RAM tank #%d knocked off slot %d's shield" % [c["id"], p.slot])
	elif grab:
		_latch_on(c, p)
	elif pv > 4.0 and d > 0.1:
		_fling(c, -to / d, pv)


## Burst under a TSF: a kill credited to its pilot, gore and a splat (_die), and a wet crunch
## (thump: a Tank-class) heard by this machine's pilot, not more than one every 90 ms however
## many go at once. (The kill sound in main.gd is muted: this one is it.)
func _crush(c: Dictionary, p, thump: int) -> void:
	var was := mute_kills
	mute_kills = true
	hit(c, 99.0, Vector3.ZERO, p.slot)
	mute_kills = was
	if not thump and Game.gore != null:
		Game.gore.splat(bpos(c), 1.0)  # (stomped flat: a wet splat underfoot)
	_crunch(bpos(c), "gore", -4.0 if thump else -9.0, 0.75 if thump else 1.0, "ground_hit" if thump else "")


func _crunch(at: Vector3, s0: String, db: float, pitch: float, s1 := "") -> void:
	var me = Game.player
	if me == null or Game.sfx == null:
		return
	var now := Time.get_ticks_msec()
	if now - _crunch_ms < 90:
		return
	_crunch_ms = now
	var dd: float = at.distance_to(me.pos)
	Game.sfx.play(s0, db, 0.12, dd, pitch)
	if s1 != "":
		Game.sfx.play(s1, db - 2.0, 0.1, dd, pitch * 0.85)


## Knocked over by a TSF slamming into its flank or back (main.gd _beta_bodies). push: the way it
## was shoved (flat, world); dur: seconds down, getting up included. One code for the shader and
## the wire: tenths of a second x 4 + which way it went over (0 onto its back, 1 onto its face,
## 2 / 3 rolled over to its left / right). A client asks the host, which knocks it for everyone.
func knock_g(c: Dictionary, push: Vector3, dur: float) -> void:
	var yaw := float(byaw(c))
	var lx := push.x * cos(yaw) - push.z * sin(yaw)  # (its right)
	var lz := push.x * sin(yaw) + push.z * cos(yaw)  # (its back)
	var way := (0 if lz > 0.0 else 1) if absf(lz) > absf(lx) else (3 if lx > 0.0 else 2)
	knock_code(int(c["id"]), clampi(roundi(dur * 10.0), 10, 63) * 4 + way)


func knock_code(id: int, code: int) -> void:
	if id < 0 or id >= creatures.size():
		return
	var c: Dictionary = creatures[id]
	if not balive(c) or bkind(c) != "grappler" or ((_fx[c["id"]] & X_DN) != 0):
		return
	if not authority:
		Net.send_beta_down(id, code)  # (the host decides; it comes back to everyone)
		return
	_lay_down(c, code)
	if Net.online():
		Net.send_beta_down(id, code)


## Client: the host knocked one over.
func remote_down(id: int, code: int) -> void:
	if id >= 0 and id < creatures.size() and balive(creatures[id]) and not ((_fx[creatures[id]["id"]] & X_DN) != 0):
		_lay_down(creatures[id], code)


func _lay_down(c: Dictionary, code: int) -> void:
	var interrupted := c.has("swing")
	if interrupted:
		_release_swing(c, c["swing"])
	_dn[c["id"]] = float(code >> 2) * 0.1
	_fx[c["id"]] |= X_DN
	_fx[c["id"]] &= ~X_TV
	_fx[c["id"]] &= ~X_GB
	c.erase("gpin")
	_gz[c["id"]] = 0.0
	_set_flag(c, F_DOWN, true)
	_place(c)
	# INSTANCE_CUSTOM.x < 0: down (the swarm shader's g_knocked); z = 1 + beta_t when it went over.
	var data := Color(-1.0 - code - _claw_x(c), 0.0, 1.0 + _bt, float(_ph[c["id"]]))  # (claws shot off: the fraction)
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	if interrupted:
		_snap_after_swing(c)
	if ram_log:
		LogBatch.out("GDOWN #%d way %d for %.1f s at %d ms" % [c["id"], code & 3, _dn[c["id"]], Time.get_ticks_msec()])


func _down_step(c: Dictionary, dt: float) -> void:
	var dn := float(_dn[c["id"]]) - dt
	_dn[c["id"]] = dn
	_fx[c["id"]] |= X_DN
	if dn <= 0.0:
		_g_up(c)


## Back on its feet (or gone back into the mass, or dead): the walking rig again.
func _g_up(c: Dictionary) -> void:
	_fx[c["id"]] &= ~X_DN
	_set_flag(c, F_DOWN, false)
	if authority:
		_cd[int(c["id"])] = maxf(_cd[int(c["id"])], 0.8)  # (finding its feet before it swings)
	if balive(c):
		_set_lift(c, 0.0)
		if ram_log:
			LogBatch.out("GUP #%d at %d ms" % [c["id"], Time.get_ticks_msec()])


## How high (its centre over the ground it stands on) a leap at p has to go: the mech's body
## centre, as far as LEAP_RISE_MAX (31.25 m: ~61 m/s up, under LEAP_V_MAX).
func _leap_rise(c: Dictionary, p) -> float:
	var hh := _HALF_H_TANK
	return clampf(p.sim_pos.y + BODY_Y - bpos(c).y - hh, 4.0, LEAP_RISE_MAX - hh)


## The earliest time a leap from c can meet fast-moving p, within what the spring gives (LEAP_ICPT_T); -1: none.
func _icpt_t(c: Dictionary, p, rise: float) -> float:
	var pos: Vector3 = bpos(c)
	var vh := Vector3(p.vel.x, 0, p.vel.z)
	var t := maxf(LEAP_T_MIN, sqrt(2.0 * rise / LEAP_G))
	while t <= LEAP_ICPT_T:
		var tg: Vector3 = p.sim_pos + vh * t
		var lf := Vector2(tg.x - pos.x, tg.z - pos.z).length() / t
		var vy0 := rise / t + 0.5 * LEAP_G * t
		if lf * lf + vy0 * vy0 <= LEAP_V_MAX * LEAP_V_MAX:
			return t
		t += 0.04
	return -1.0


## Can a leap from c meet p at all? A slow machine, always (aimed where it'll be); one going by too fast to catch (NOE,
## from the side or behind), no: it holds rather than leaping at where p was (the Developer 2026-11-11: at NOE speed
## "he seems to fall off ... never lands hits": 20 of 26 leaps landed behind the pass).
func _leap_meets(c: Dictionary, p) -> bool:
	var vh := Vector3(p.vel.x, 0, p.vel.z)
	if vh.length_squared() <= LEAP_ICPT_V * LEAP_ICPT_V:
		return true
	return _icpt_t(c, p, _leap_rise(c, p)) > 0.0


## Tank-class leap: aim at where the mech will be when we arrive, high enough to reach its body.
## A high target is met at the top of the arc (no faster up than the spring allows).
func _leap(c: Dictionary, p, d: float) -> void:
	var rise := _leap_rise(c, p)
	var t_flight := maxf(clampf(d / LEAP_FLAT_V, LEAP_T_MIN, LEAP_T_MAX), sqrt(2.0 * rise / LEAP_G))
	var pos: Vector3 = bpos(c)
	var vh := Vector3(p.vel.x, 0, p.vel.z)
	if vh.length_squared() > LEAP_ICPT_V * LEAP_ICPT_V:
		# (a machine moving fast: the earliest time its leap can actually meet it, within what the spring gives;
		# none - it's going away too fast - the old aim)
		var ti := _icpt_t(c, p, rise)
		if ti > 0.0:
			t_flight = ti
	var target: Vector3 = p.sim_pos + vh * t_flight
	var flat := Vector3(target.x - pos.x, 0, target.z - pos.z) / t_flight
	var vy := rise / t_flight + 0.5 * LEAP_G * t_flight
	flat = flat.limit_length(sqrt(maxf(LEAP_V_MAX * LEAP_V_MAX - vy * vy, 100.0)))  # (the height comes first)
	c["lv"] = Vector3(flat.x, vy, flat.z)
	if pounce_log:
		LogBatch.out("LEAP tank #%d at slot %d: %.0f m off, mech agl %.1f, rise %.1f m, %.2f s, %.1f m/s" % [
			c["id"], p.slot, d, p.agl, rise, t_flight, (c["lv"] as Vector3).length()])
	_fl[c["id"]] |= F_AIR
	_set_flag(c, F_AIR, true)
	_lift[c["id"]] = 0.0
	c["at"] = 0.0
	_gz[c["id"]] = -1.0  # (the air pose: legs tucked at the launch: _air_pose)
	set_byaw(c, atan2(-flat.x, -flat.z))
	if _tlog_on:
		var v0 := (c["lv"] as Vector3).length()
		tl["leaps"] = int(tl["leaps"]) + 1
		tl["v"] = float(tl["v"]) + v0
		tl["vmax"] = maxf(float(tl["vmax"]), v0)
		tl["apex"] = float(tl["apex"]) + vy * vy / (2.0 * LEAP_G)
		c["lt0"] = _tl_t


func _ambush_scan() -> void:
	if _amb_rolled.size() > 512:
		for k in _amb_rolled.keys():
			if _herd_t - float(_amb_rolled[k]) > AMB_ROLL_HOLD:
				_amb_rolled.erase(k)
	for j in _tn:
		if _tpil[j] == 0:
			continue
		var p = _tobj[j]
		if not p.alive or p.agl > AMB_AGL:
			continue
		var vh := Vector3(p.vel.x, 0, p.vel.z)
		var v := vh.length()
		if v < AMB_V or _cling_full(p) or _herd_t - float(_amb_last.get(int(p.slot), -INF)) < AMB_GAP:
			continue
		var fw := vh / v
		var sp: Vector3 = p.sim_pos
		var seen := {}
		var s_max := minf(v * (AMB_WU.y + LEAP_ICPT_T) + 20.0, ACTIVE_R)
		var s := 16.0
		var got := false
		while s <= s_max and not got:
			var gx := floori((sp.x + fw.x * s) / 32.0)
			var gz := floori((sp.z + fw.z * s) / 32.0)
			for o in 9:
				var key := Vector2i(gx + o % 3 - 1, gz + o / 3 - 1)
				if seen.has(key):
					continue
				seen[key] = true
				var cell = _grid.get(key)
				if cell == null:
					continue
				for c in cell:
					if _ambush_try(c, p, sp, fw, v):
						got = true
						break
				if got:
					_amb_last[int(p.slot)] = _herd_t
					break
			s += 32.0


## True: it coiled for this machine.
func _ambush_try(c: Dictionary, p, sp: Vector3, fw: Vector3, v: float) -> bool:
	var id: int = c["id"]
	if _ki[id] != K_TANK or not balive(c) or ((_fx[c["id"]] & X_INERT) != 0) or _cd[id] > 0.0 or c.has("wtp") or c.has("wclimb") or c.has("wdraw") \
			or (_fl[id] & (F_LATCHED | F_SWING | F_AIR | F_WIND | F_DOWN)) != 0:
		return false
	var pos: Vector3 = bpos(c)
	var rel := Vector3(pos.x - sp.x, 0, pos.z - sp.z)
	var s := rel.dot(fw)
	if s <= 0.0 or (rel - fw * s).length() > AMB_LAT or sp.y + BODY_Y - pos.y > LEAP_RISE_MAX + LATCH_R:
		return false
	var rise := _leap_rise(c, p)
	var wu := s / v - maxf(sqrt(2.0 * rise / LEAP_G), LEAP_T_MIN + 0.1)  # (it springs as the machine arrives over it)
	if wu < AMB_WU.x or wu > AMB_WU.y:
		return false
	var last = _amb_rolled.get(id)
	if last != null and _herd_t - float(last) < AMB_ROLL_HOLD:
		return false
	_amb_rolled[id] = _herd_t
	if randf() >= AMB_CHANCE:
		return false
	_wind_up(c, id, rise)
	_wu[c["id"]] = wu
	_fx[c["id"]] |= X_WU
	c["amb"] = int(p.slot)
	if pounce_log:
		LogBatch.out("AMBUSH tank #%d at slot %d: %.0f m ahead, %.0f m/s, agl %.1f, crouch %.2f s" % [id, p.slot, s, v, p.agl, wu])
	return true


## The pilot an ambusher lay in wait for (by slot), if it's still here and alive.
func _amb_target(slot):
	for j in _tn:
		if _tpil[j] != 0 and _tslot[j] == int(slot):
			var p = _tobj[j]
			return p if p.alive else null
	return null


## The swarm shader's air pose (INSTANCE_CUSTOM.z = -1 - reach, rig 1): the v2's baked leap, a jumping
## spider's (tools/blender/tank_v2_anim.py pose_air; the Developer 2026-11-15: it looked like it "started
## hovering at you"): pushing off, legs straight down and back, then streamlined - arms out ahead, legs together
## trailing - then thrown wide to grab (reach 1, held to the hit), over AIR_POSE_T s; a short leap meets its
## prey still reaching out ahead. From its time in the air only, so a client works it out the same from the lift it's sent.
const AIR_POSE_T := 0.6
static func _air_pose(t: float) -> float:
	return -1.0 - clampf(t / AIR_POSE_T, 0.0, 1.0)


## A creature standing on the ground that still carries a lift (a height over the ground it was drawn at) with nothing
## holding it up: a Tank-class that was on THE SEAWALL's walkway when its segment broke hung at the wall's height for good
## (the Developer 2026-11-09, "flying tank class": several at rooftop height over Shiomi). Every ATTN_EVERY s (host) one
## in the air by nothing (not a leap, a wind-up, a swing, a knockdown, a latch, or held on a wall by a site's "wtp" /
## "wclimb" / "wfall" / "wdraw") falls at LEAP_G and lands. Cheap: one pass over the active list, the test mostly on a flag.
func _settle_lifts(dt: float) -> void:
	for c: Dictionary in _active:
		var lf = _lift[c["id"]]
		if lf == null or float(lf) <= 0.05:
			continue
		var id: int = c["id"]
		if (_fl[id] & (F_AIR | F_LATCHED | F_WIND | F_SWING | F_DOWN)) != 0 or not balive(c):
			continue
		if c.has("wtp") or c.has("wclimb") or c.has("wfall") or c.has("wdraw") or ((_fx[c["id"]] & X_INERT) != 0) or c.has("hide_at"):
			continue
		var v := float(c.get("sfv", 0.0)) + LEAP_G * dt
		var l := float(lf) - v * dt
		if l <= 0.05:
			_land_lift(c)
		else:
			c["sfv"] = v
			_lift[c["id"]] = l
			c.erase("wface")
			_set_lift(c, l)


## On the ground now: no lift, no climb pose.
func _land_lift(c: Dictionary) -> void:
	_lift[c["id"]] = 0.0
	c.erase("sfv")
	c.erase("wface")
	_set_lift(c, 0.0)


## A site's call (THE SEAWALL's, when the wall under a climber breaks or it leaves the wall): let go of everything that
## held it on the wall, so _settle_lifts brings it down.
func release_climber(c: Dictionary) -> void:
	for k in ["wtp", "wclimb", "wcx", "wclk", "wfall", "wdraw", "wgc", "wga", "wgk", "wface", "feed", "feed_hold", "wr", "wsp", "wln", "wph", "wtg", "wpk", "wgun", "wlv", "wfp", "wfs"]:
		c.erase(k)


## A leap or a crouch that met THE SEAWALL's face (the wall's pass has it climbing: "wclimb"): it's over, it has hold of the wall. (Its
## height only rose from there, so the leap never landed: it went up the face with its legs held in the leap's pose; a player on
## Discord 2026-12-22, "their animation died and they phased through it".)
func _wall_grab(c: Dictionary) -> void:
	var id := int(c["id"])
	_fl[id] &= ~(F_AIR | F_WIND)
	_set_flag(c, F_AIR, false)
	_fx[id] &= ~X_WU
	_gz[id] = 0.0
	for k in ["amb", "flung", "lt0", "at"]:
		c.erase(k)


func _fly(c: Dictionary, p, dt: float) -> void:
	if c.has("wclimb"):
		_wall_grab(c)
		return
	var lv: Vector3 = c["lv"]
	var pos: Vector3 = bpos(c)
	if _spire != null and authority and _spire.depth(pos.x + lv.x * dt, pos.z + lv.z * dt) > 0.0 and _spire.depth(pos.x, pos.z) <= 0.0:
		lv = Vector3(0.0, minf(lv.y, 0.0), 0.0)  # (its leap met a Hive's spire: down at the rock's foot)
	pos += Vector3(lv.x, 0, lv.z) * dt
	lv.y -= (FLUNG_G if c.has("flung") else LEAP_G) * dt
	var at := float(c.get("at", 0.0)) + dt
	c["at"] = at
	_gz[c["id"]] = _air_pose(at)
	var lift: float = _lift[c["id"]] + lv.y * dt
	c["lv"] = lv
	pos.y = Terrain.height(pos.x, pos.z)
	set_bpos(c, pos)
	# Latch on if the arc meets the mech's body (not one knocked flying by its legs).
	var body: Vector3 = p.sim_pos + Vector3(0, 7.0, 0)
	var people: bool = p.get("people") == true and not _cling_people
	if people and p.alive and not c.has("flung") and not c.has("pbite") and (pos + Vector3(0, lift + _HALF_H_TANK, 0)).distance_to(body) < LATCH_R:
		# (a crowd: nothing to hold on to. It comes down among them and bites as it lands, in sight; Evac.Crowd)
		c["pbite"] = p
		c["lv"] = Vector3(lv.x * 0.2, minf(lv.y, 0.0), lv.z * 0.2)
	# A direct strike on a W.E.E.V. throws its rider clear without a mech latch.
	if p.alive and not people and not c.has("flung") and (pos + Vector3(0, lift + _HALF_H_TANK, 0)).distance_to(body) < LATCH_R and not _weev_contact(p) and not _cling_full(p):
		if _tlog_on and c.has("lt0"):
			tl["latch"] = int(tl["latch"]) + 1
			if Game.player == null or p.slot != Game.player.slot:
				tl["latch_w"] = int(tl["latch_w"]) + 1
			tl["latch_s"] = float(tl["latch_s"]) + _tl_t - float(c["lt0"])
			c.erase("lt0")
		var lat := pos + Vector3(0, lift + _HALF_H_TANK, 0)
		if SwordCqb.held_catches(p, lat):
			_lift[c["id"]] = lift
			_on_blade(c, p, lat)
			return
		if ShieldBlock.deflects(p, lat):
			# (it meets the Type-92 instead of the hull: knocked away, flung back the way it came)
			var back := Vector3(-lv.x, 0.0, -lv.z)
			_fling(c, back.normalized() if back.length_squared() > 0.01 else Vector3.FORWARD, 10.0)
			_lift[c["id"]] = lift
			_cd[int(c["id"])] = maxf(_cd[int(c["id"])], ShieldBlock.DEFLECT_STUN)
			if Game.sfx != null and Game.player != null and p == Game.player:
				Game.sfx.play_hull("sword_clang", 2.0, 0.06)
			if _wlog or ShieldBlock._log:
				LogBatch.out("SHIELD DEFLECT: Tank-class #%d knocked off slot %d's shield" % [c["id"], p.slot])
			return
		_latch_on(c, p, lv, lat)
		return
	if lift <= 0.0:
		lift = 0.0
		_fl[c["id"]] &= ~F_AIR
		_gz[c["id"]] = 0.0
		_set_flag(c, F_AIR, false)
		if c.has("flung"):
			c.erase("flung")
		else:
			_cd[int(c["id"])] = randf_range(LEAP_CD_MIN, LEAP_CD_MAX)  # missed: a while before it can wind up again
			if _tlog_on and c.has("lt0"):
				tl["miss"] = int(tl["miss"]) + 1
				tl["miss_s"] = float(tl["miss_s"]) + _tl_t - float(c["lt0"])
				c.erase("lt0")
	_lift[c["id"]] = lift
	_place(c, false)
	_set_lift(c, lift)
	if balive(c):
		_gput(c, int(c["id"]), pos)
	if lift <= 0.0 and c.has("pbite"):
		var q = c["pbite"]
		c.erase("pbite")
		if balive(c) and q.alive:
			player_hit.emit(q.slot, "", 0.0, "tank")  # (last: the people's side may set it feeding where it stands)


## Tank-class let onto a crowd as onto a hull, hidden, out of anyone's fire and biting for as long as the crowd lasted
## (a player 2026-12-26, THE SEAWALL: "Civilians keep dying ... even when there are no BETA around"). (tests: as it was, the A/B)
var _cling_people := "--crowd-cling-old" in OS.get_cmdline_user_args()


## A Tank-class came down on a sword held its way (SwordCqb.held_catches): dead on the blade, its bearer's kill.
func _on_blade(c: Dictionary, p, at: Vector3) -> void:
	hit_sword = true
	hit(c, 99.0, (at - p.sim_pos) * Vector3(1, 0, 1), p.slot, at)
	hit_sword = false
	if Game.sfx != null and Game.player != null and p == Game.player:
		Game.sfx.play_hull("sword_cut", 2.0, 0.06)
	if _wlog or ShieldBlock._log:
		LogBatch.out("HELD BLADE: Tank-class #%d dead on slot %d's sword" % [c["id"], p.slot])


## A leap landed on p (lv: the Tank-class's velocity at contact, at: where it struck, absolute).
func _pounce(c: Dictionary, p, lv: Vector3, at: Vector3) -> void:
	var pv: Vector3 = p.vel if "vel" in p else Vector3.ZERO
	var rel := lv - pv
	var sp := rel.length()
	var k := clampf((sp - POUNCE_V0) / (POUNCE_V1 - POUNCE_V0), 0.0, 1.0)
	var flat := Vector3(rel.x, 0.0, rel.z)
	var shove := Vector3.ZERO
	if sp > POUNCE_SHOVE_V and flat.length() > 0.5:
		shove = flat.normalized() * POUNCE_SHOVE_MAX * clampf((sp - POUNCE_SHOVE_V) / (POUNCE_V1 - POUNCE_SHOVE_V), 0.0, 1.0)
	var now := Time.get_ticks_msec()
	var st: Array = _pounce_stack.get(p.slot, [-100000, 0, 0.0, false])
	if now - int(st[0]) > int(POUNCE_STACK_T * 1000.0):
		st = [now, 0, 0.0, false]
	st[1] = int(st[1]) + 1
	st[2] = float(st[2]) + shove.length()
	var stagger := not bool(st[3]) and (float(st[2]) >= POUNCE_STAGGER or int(st[1]) >= POUNCE_STAGGER_N)
	if stagger:
		st[3] = true
	_pounce_stack[p.slot] = st
	if p.has_method("pounce_impact"):
		p.pounce_impact(shove, k, int(st[1]), stagger, at)
	# The slam: a heavy clang through the frame and the wet smack of it, from where it struck.
	# (A pilot on foot: no hull to clang, just the flesh hit; the Developer 2026-11-17.)
	var me = Game.player
	var bare: bool = p.get("phase") == "foot"
	if me != null:
		if p == me and Game.gun_audio != null:
			if not bare:
				Game.gun_audio.play(5, "crest_clang", lerpf(-12.0, -1.0, k), at, 40.0)
			Game.gun_audio.play(5, "hit_flesh", lerpf(-10.0, -2.0, k), at, 40.0)
		elif Game.sfx != null and not bare:
			var dd: float = at.distance_to(me.pos)
			if dd < 400.0:
				Game.sfx.play("crest_clang", lerpf(-16.0, -6.0, k), 0.1, dd, 0.8)
	if pounce_log:
		LogBatch.out("POUNCE tank #%d on slot %d: closing %.1f m/s (impact %.2f), shove %.2f m/s, stack %d (%.2f m/s)%s at %d ms" % [
			c["id"], p.slot, sp, k, shove.length(), st[1], st[2], " STAGGER" if stagger else "", now])


## A machine with no room left for another: the A-10 TSA ("tank_proof": the Developer 2026-11-07 "let tank class jump on it to max slots"), every
## place on its parts taken. (A TSF has no such limit: the pile pins it long before.) A target with no_cling (THE SEAWALL's
## invisible wall points and lures) takes none: up to 99 a point had latched on, hidden for good, bugs 2026-11-08.
func _cling_full(p) -> bool:
	if p.get("no_cling") == true:
		return true
	if p.get("phase") == "pod" and (p.get("grounded") == false or float(p.agl) > POD_AIR_AGL or latched.get(p.slot, []).size() >= POD_CLING_MAX):
		return true  # (a pod still in the air: none, POD_AIR_AGL; a landed one: POD_CLING_MAX)
	if p.get("downed") == true and latched.get(p.slot, []).size() >= DOWN_CLING_MAX:
		return true  # (a downed machine: the pile stops at DOWN_CLING_MAX, the rest go elsewhere, _attend)
	return p.get("def") is Dictionary and bool(p.def.get("tank_proof", false)) and latched.get(p.slot, []).size() >= CLING_ROOM


## The part a Tank-class landing at `at` (absolute) on p grabs: what's there, weighted (a leap
## from below takes the legs, from level the arms and the chest, from above the head and the
## chest, from behind the jump units; its own side's limbs first), among the parts with room.
func _cling_part(p, at: Vector3, taken: Array) -> int:
	var rel: Vector3 = at - p.sim_pos
	var yaw = p.get("yaw")
	var loc := Basis(Vector3.UP, float(yaw) if yaw != null else 0.0).inverse() * rel  # (the mech faces -z)
	var h := loc.y
	var behind := loc.z > 1.5
	var right := loc.x > 0.0
	var w := PackedFloat32Array()
	w.resize(CLING_PARTS.size())
	w[0] = (3.0 if h > 7.0 else 1.0) + (1.0 if behind else 0.0)
	w[1] = 2.0 if h > 14.0 else 0.15
	var arm := 3.0 if h > 6.0 and h < 16.0 else 0.6
	var leg := 5.0 if h < 6.0 else (1.5 if h < 11.0 else 0.3)
	var jump := (4.0 if h > 6.0 else 2.0) if behind else 0.4
	for k in 3:
		var same := 1.6
		var other := 0.6
		w[2 + k * 2] = [arm, leg, jump][k] * (other if right else same)  # (l_)
		w[3 + k * 2] = [arm, leg, jump][k] * (same if right else other)  # (r_)
	var sum := 0.0
	for i in w.size():
		if taken.count(i) >= int(CLING_CAP[i]):
			w[i] = 0.0
		sum += w[i]
	if sum <= 0.0:
		return 0  # (everywhere's full: the hull)
	var r := randf() * sum
	for i in w.size():
		r -= w[i]
		if r <= 0.0 and w[i] > 0.0:
			return i
	return 0


## The parts the creatures on slot's machine hold (CLING_PARTS indices, in the order they
## latched on: shake_off takes the last first). Sent with the count (Net.send_latched).
## Their seeds (c["ph"]), the same order: the clingers' own looks on the hull (MechModel / FpArms solo_w).
func latched_seeds(slot: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c in latched.get(slot, []):
		out.append(float(_ph[c["id"]]))
	return out


func latched_parts(slot: int) -> PackedByteArray:
	var out := PackedByteArray()
	for c in latched.get(slot, []):
		out.append(int(c.get("part", 0)))
	return out


## It's on the mech: clinging, drawn by the mech's model from now on (hidden here). A leap
## (lv: its velocity as it hit, at: where) lands with its weight: _pounce.
func _latch_on(c: Dictionary, p, lv := Vector3.ZERO, at := Vector3.INF) -> void:
	var lq := Hitch.ts()
	if lv != Vector3.ZERO and Game.sword != null and p == Game.player and Game.sword.meet_leap(c, at if at.is_finite() else bpos(c)):
		return  # (the Type-79's parry or cut met it in the air: SwordCqb)
	if lv != Vector3.ZERO and p is Wingman and p.melee != null and p.melee.meet_leap(c, at if at.is_finite() else bpos(c)):
		return  # (an AI pilot's blade met it: MeleeAI)
	if lv != Vector3.ZERO and authority and p is RemotePilot and SwordCqb.remote_meets(p):
		# (another human mid-cut or mid-parry, by the sword state it sends: cut down in the air as a solo player's would be.
		# docs/MP_AUDIT.md 11: only the host's own pilot and the AI were asked, so a guest's blade never met a leap)
		var rm: Vector3 = bpos(c) - (p.pos as Vector3)
		rm.y = 0.0
		hit_cause = CAUSE_AP
		hit_sword = true
		hit(c, 10.0, -rm.normalized() if rm.length_squared() > 0.01 else Vector3.FORWARD, int(p.slot), at if at.is_finite() else bpos(c))
		hit_sword = false
		LogBatch.out("SWORD MEETS LEAP (slot %d, a guest's) %s #%d" % [int(p.slot), bkind(c), int(c["id"])])
		return
	lq = Hitch.lap2("latch.meet", lq)
	if lv != Vector3.ZERO:
		_pounce(c, p, lv, at if at.is_finite() else bpos(c))
	lq = Hitch.lap2("latch.pounce", lq)
	if _fl[int(c["id"])] & F_WIND:
		_end_wind(c)
	_fl[c["id"]] &= ~F_AIR
	_lift[c["id"]] = 0.0
	_gz[c["id"]] = 0.0
	_cd[int(c["id"])] = 999.0
	_fl[c["id"]] |= F_LATCHED
	if c.has("wtp") or c.has("wclimb") or c.has("wfall"):
		release_climber(c)  # (it leapt on from THE SEAWALL: shaken off, it isn't snapped back to where it was on the wall)
	_set_flag(c, F_AIR, false)
	_set_flag(c, F_LATCHED, true)
	if not latched.has(p.slot):
		latched[p.slot] = []
	var taken: Array = []
	for o in latched[p.slot]:
		taken.append(int(o.get("part", 0)))
	c["part"] = _cling_part(p, at if at.is_finite() else bpos(c), taken)
	latched[p.slot].append(c)
	_gdel(int(c["id"]))
	_hide(c)
	lq = Hitch.lap2("latch.hide", lq)
	if Net.online():
		Net.send_hidden(c["id"])
	latched_changed.emit(p.slot, latched[p.slot].size())


func _feeding(c: Dictionary, p: Vector3) -> bool:
	if c.has("feed") or (_feed_anim_test and ((_fx[c["id"]] & X_INERT) != 0)):
		return true
	if feed_spots.is_empty():
		return false
	var lp: Vector3 = c.get("anp", p)
	if absf(p.x - lp.x) + absf(p.z - lp.z) >= 0.15:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	for sp in feed_spots:
		if now - float(sp[1]) < 9.0 and Vector2(p.x - sp[0].x, p.z - sp[0].z).length() < FEED_SPOT_R:
			return true
	return false


func _anim_step(dt: float) -> void:
	_anim_t -= dt
	if _anim_t > 0.0 or not new_look:
		return
	_anim_t = anim_every
	var me := _me()
	if not is_finite(me.x):
		return
	var t_us := Time.get_ticks_usec() if _anim_log else 0
	var list: Array = _active if authority else _plist
	_anim_tp.clear()
	for tg in targets:
		if tg.alive and float(tg.agl) < W_REACH_AGL:
			var sp: Vector3 = tg.sim_pos
			_anim_tp.append(Vector3(sp.x, 1.0 if tg.get("downed") == true else 0.0, sp.z))
	for c: Dictionary in list:
		if not (_alive[c["id"]] != 0) or ((_fl[c["id"]] & F_LATCHED) != 0) or (((_fx[c["id"]] & X_INERT) != 0) and not c.has("feed") and not _feed_anim_test):
			continue
		var p: Vector3 = _pos[c["id"]]
		var far := absf(p.x - me.x) > anim_r or absf(p.z - me.z) > anim_r
		var k: String = KIND_OF[_ki[c["id"]]]
		if (k == "warrior" or k == "tank") and not far and _feeding(c, p):
			# (THE FEEDING: one holding a person (BetaFeed's "feed_hold") plays its feed cycle, level 5: the grab, the lift, three
			# chomps; one only standing by a fresh spot (a client's view of another's), the Soldier-class's strike at
			# the ground, the Tank-class standing)
			_anim_set(c, 5 if c.has("feed_hold") else (1 if k == "warrior" else 4))
			c["anp"] = p
			continue
		if k == "warrior":
			# 1 reaching for a machine on its feet and biting; 2 (the v2) climbing a downed one; 3 (the
			# v2's VAT) standing about: crouched, searching (it hasn't moved since the last step)
			var reach := 0
			if not far:
				for tp: Vector3 in _anim_tp:
					if absf(tp.x - p.x) < W_REACH_R and absf(tp.z - p.z) < W_REACH_R and Vector2(tp.x - p.x, tp.z - p.z).length() < W_REACH_R:
						reach = 2 if tp.y > 0.5 and _soldier_vat else 1
						break
			# (stood still it stands searching at any range, as the Tank-class idle: past anim_r it kept its walk
			# cycle going nowhere, the stall watch's "spot", bugs 2026-10-25)
			if reach == 0 and _soldier_vat:
				var lp: Vector3 = c.get("anp", p)
				c["anp"] = p
				if absf(p.x - lp.x) + absf(p.z - lp.z) < 0.15:
					reach = 3
			_anim_set(c, reach)
		elif k == "tank":
			# (stood still - blocked, holding, waiting its turn - it idles; never its run cycle in place: the
			# Developer 2026-10-20 report #12, "some beta walking in place here". In the air or winding up a
			# pounce the shader's own states win: z.)
			var lp: Vector3 = c.get("anp", p)
			c["anp"] = p
			var tlv := 4
			if c.has("wface") and not c.has("wtp"):
				tlv = TL_WALK  # (going straight up THE SEAWALL's face: it moves in height alone, and stood still as it rose)
			elif absf(p.x - lp.x) + absf(p.z - lp.z) >= 0.15:
				# (moving: its walk or its run by its real ground speed since the last step, not its run whatever the pace)
				var tv := Vector2(p.x - lp.x, p.z - lp.z).length() / maxf(anim_every, 0.01)
				tlv = 0 if tv >= TANK_GAIT_RUN_V * (TANK_GAIT_BACK if int(c.get("alv", 0)) == 0 else 1.0) else TL_WALK
			_anim_set(c, tlv)
		elif k == "grappler":
			var pin := false
			if not far and ((_fx[c["id"]] & X_GB) != 0) and not c.has("swing") and not ((_fx[c["id"]] & X_DN) != 0):
				for tp: Vector3 in _anim_tp:
					if tp.y > 0.5 and Vector2(tp.x - p.x, tp.z - p.z).length() < G_PIN_R:
						pin = true
						break
			if pin != c.has("gpin"):
				if pin:
					c["gpin"] = true
				else:
					c.erase("gpin")
				_g_turn(c, float((_gtv[c["id"]] if (_fx[c["id"]] & X_TV) != 0 else 0.0)) * 3.5, true)  # (its turn signal as it is, rewritten with the pin)
	if _anim_log:
		_anim_us += Time.get_ticks_usec() - t_us
		_anim_n += 1
		_anim_log_t -= anim_every
		if _anim_log_t <= 0.0:
			_anim_log_t = 2.0
			var n := [0, 0]  # Soldier-class reaching, Grapplers pinning
			for c: Dictionary in list:
				if (_alive[c["id"]] != 0):
					n[0] += 1 if KIND_OF[_ki[c["id"]]] == "warrior" and int(c.get("alv", 0)) > 0 else 0
					n[1] += 1 if c.has("gpin") else 0
			LogBatch.out("ANIM %.3f ms a step | soldiers reaching %d | grapplers pinning %d" % [_anim_us / 1000.0 / maxf(_anim_n, 1), n[0], n[1]])
			_anim_us = 0
			_anim_n = 0


## Its _anim_step level (c["alv"]) changed: the shader's anim_x code in x (eased from the old).
func _anim_set(c: Dictionary, lv: int) -> void:
	var cur := int(c.get("alv", 0))
	if lv == cur:
		return
	c["alv"] = lv
	c["ax"] = BetaMeshes.anim_x(cur, lv, _bt)
	_set_lift(c, _lift[c["id"]])


func _herd_still_tick(dt: float) -> void:
	_still_t -= dt
	if _still_t > 0.0:
		_still_drain()
		return
	var step := still_every - _still_t
	_still_t = still_every
	_still_rf -= step
	var refresh := _still_rf <= 0.0
	if refresh:
		_still_rf = STILL_REFRESH
		if _still_log:
			_still_check()
	still_n = 0
	for b in blobs:
		if b.get("asleep", false) or b.get("gone", false):
			continue
		var bp: Vector3 = b["pos"]
		var last = b.get("sp_at")
		b["sp_at"] = bp
		if last == null:
			continue
		var v := Vector2(bp.x - (last as Vector3).x, bp.z - (last as Vector3).z).length() / maxf(step, 0.01)
		var still := v < STILL_V
		if still:
			still_n += 1
		# (moving slowly: its Tank-class walk, not the run: TANK_GAIT_RUN_V)
		var was_walk := bool(b.get("mwalk", false))
		var walk := not still and v < TANK_GAIT_RUN_V * (1.0 if was_walk else TANK_GAIT_BACK)
		if still != bool(b.get("still", false)) or walk != was_walk or ((still or walk) and refresh):
			var changed := still != bool(b.get("still", false)) or walk != was_walk
			b["still"] = still
			b["mwalk"] = walk
			if changed and _still_log:
				LogBatch.out("STILL formation %d %s (%.1f m/s)" % [blobs.find(b), "at a stand: its mass stands" if still else "moving: its mass walks", v])
			# (posed a share a tick: _still_drain. Changed while it waits, or half done: from its first again)
			if changed:
				b["sp_i"] = 0
				b["sp_f"] = true
			if not b.has("sp_q"):
				b["sp_q"] = true
				b["sp_i"] = 0
				_still_q.append(b)
	_still_drain()


## (--stilllog) The Tank-class in a mass whose pose isn't their formation's, before the refresh puts them right.
func _still_check() -> void:
	var n := 0
	var bad := 0
	var nf := 0
	var walked := 0.0
	for b in blobs:
		if b.get("asleep", false) or b.get("gone", false) or not b.has("still"):
			continue
		nf += 1
		if not b.has("sc0"):
			b["sc0"] = b["pos"]
		walked += Vector2(b["pos"].x - b["sc0"].x, b["pos"].z - b["sc0"].z).length()
		var want := 4 if bool(b["still"]) else (TL_WALK if bool(b.get("mwalk", false)) else 0)
		for c in b["creatures"]:
			var id: int = c["id"]
			if _det[id] == 0 and _alive[id] != 0 and KIND_OF[_ki[id]] == "tank":
				n += 1
				bad += int(int(c.get("alv", 0)) != want)
	LogBatch.out("STILLCHECK %d Tank-class in their masses, %d in another pose, %d formations waiting | %d formations, %d standing, gone %.0f m each since the first check | broken off %d" % [
		n, bad, _still_q.size() - _still_qi, nf, still_n, walked / maxf(nf, 1), _active.size()])


## The masses waiting for their pose (_herd_still_tick), STILL_MIN BETA a tick (more on a map so full that wouldn't get round
## in STILL_REFRESH): all in one tick was a spike every 2 s, 26 ms with 30,000 BETA, ~100 ms at the start (2026-12-23).
func _still_drain() -> void:
	if _still_q.is_empty():
		return
	var left := maxi(STILL_MIN, creatures.size() / STILL_TICKS)
	while left > 0 and _still_qi < _still_q.size():
		var b: Dictionary = _still_q[_still_qi]
		var cs: Array = b["creatures"]
		var i := int(b["sp_i"])
		var end := mini(i + left, cs.size())
		if b.get("asleep", false) or b.get("gone", false):
			end = i
			b["sp_i"] = cs.size()
		else:
			left -= end - i
			b["sp_i"] = end
		var still := bool(b.get("still", false))
		var walk := bool(b.get("mwalk", false))
		var force := bool(b.get("sp_f", false))
		while i < end:
			var c: Dictionary = cs[i]
			i += 1
			var id: int = c["id"]
			if _det[id] != 0 or _alive[id] == 0 or ((_fx[id] & X_INERT) != 0):  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
				continue
			_mass_pose(c, still, force, walk)
		if int(b["sp_i"]) >= cs.size():
			b.erase("sp_q")
			b.erase("sp_f")
			_still_qi += 1
	if _still_qi >= _still_q.size():
		_still_q.clear()
		_still_qi = 0


## Bugs 2026-10-25 (the Developer: "BETA just hanging out running on the spot, not updating"): a creature the
## host stops simulating (let go dormant: _activate_forget) is drawn standing. Its gait is the shader's, run off
## the clock from what its last step wrote (the Tank-class's run level, a Destroyer-class's stride, a Grappler's
## charge cycle), so one let go mid-stride ran on the spot where it stood for as long as it lay dormant, in full
## view (KEEP_R only holds them while the swarm isn't crowded). Its standing pose, as its formation's mass
## stands (_mass_pose), and a Destroyer-class's speed and stride cleared (woken, it starts from a stand).
func _rest_pose(c: Dictionary) -> void:
	if bkind(c) == "destroyer":
		_vset(c, 0.0)
		c["pv"] = 0.0
		c.erase("dbk")
		c.erase("dsw")
		c.erase("dsd")
		_fx[c["id"]] &= ~X_DWL
		_fx[c["id"]] &= ~X_DWU
		_d_gait(c, 0.0)
	elif bkind(c) == "laser":
		c["lv"] = 0.0
		return
	elif bkind(c) == "grappler":
		_fx[c["id"]] &= ~X_TV
		_fx[c["id"]] &= ~X_GST
	_mass_pose(c, true, true)


## A creature in its formation's mass, standing (its formation at a stand) or moving with it.
func _mass_pose(c: Dictionary, still: bool, force: bool, walk := false) -> void:
	match KIND_OF[_ki[c["id"]]]:  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
		"tank":
			if new_look:
				_anim_set(c, 4 if still else (TL_WALK if walk else 0))
		"warrior":
			if new_look:
				_anim_set(c, 3 if still and _soldier_vat else 0)
		"grappler":
			var gz := float(G_BRACE_Z) if still else 0.0
			if force or _gz[c["id"]] != gz:
				_gz[c["id"]] = gz
				_set_lift(c, _lift[c["id"]])
		"destroyer":
			var dz := -1.0 if still else 0.0
			if force or _gz[c["id"]] != dz:
				_gz[c["id"]] = dz
				_set_lift(c, _lift[c["id"]])


static func _slowish(p) -> bool:
	var v = p.get("vel")
	return not (v is Vector3) or Vector2(v.x, v.z).length() < 15.0


## Client: the host says these claws are gone (0: whole again, a story killer: story_claws).
func remote_claw(id: int, bits: int) -> void:
	if id < 0 or id >= creatures.size():
		return
	var c: Dictionary = creatures[id]
	if bits == 0:
		_cl[c["id"]] = 0
		c["chl"] = CLAW_HP
		c["chr"] = CLAW_HP
		_claw_show(c)
		return
	if not balive(c):
		_cl[c["id"]] = bits  # (its corpse variant, if it hasn't been picked yet)
		return
	for bit in [CLAW_BIT_L, CLAW_BIT_R]:
		if bits & bit:
			_claw_off(c, bit)


## Its slam's damage share by the claws it has left (none left: no slam lands, _do_swing).
static func _claw_slam_k(c: Dictionary) -> float:
	return CLAW_SLAM_K if bcl(c) != 0 else 1.0


func _pick_attack(p, ti: int) -> int:
	return g_pick(p, _tm[ti] == TM_DOWN, _atk_from)


## The quick swipe or the slow slam on p, from `at` (a Hive's tunnels' too: TunnelSwings).
static func g_pick(p, is_down: bool, at: Vector3) -> int:
	var share := SLAM_SHARE
	var v = p.get("vel")
	var spd := Vector2(v.x, v.z).length() if v is Vector3 else 0.0
	if spd < 6.0:
		share += 0.17  # stood there
	elif spd > 14.0:
		# A moving, hard-to-hit target: it doesn't wind up the slow slam, it whips the fast swipe.
		share *= clampf(1.0 - (spd - 14.0) / 16.0, 0.0, 1.0)
	if is_down:
		share += 0.2  # lying in the dirt: finish it
	# Snuck up on it (from behind or the flank, out of its pilot's view): time to wind up the slam.
	if p.has_method("flat_forward"):
		var to_me: Vector3 = at - (p.pos as Vector3)
		to_me.y = 0.0
		if to_me.length_squared() > 1.0 and (p.flat_forward() as Vector3).dot(to_me.normalized()) < -0.2:
			share += 0.3
	var parts = p.get("parts")
	if parts is Dictionary and parts.has("torso"):
		if float(parts["torso"]) < 100.0 or float(parts["l_leg"]) + float(parts["r_leg"]) < 120.0:
			share += 0.15  # hurt: it goes for the kill
	return ATK_SLAM if randf() < minf(share, 0.75) else ATK_SWIPE


## A shader material's own copy. (Not duplicate(): that asks the renderer for the shader's parameters, and waits for the render
## thread to answer, up to a whole frame: 16 ms every time a Grappler-class swung, docs/perf_audit.md 2026-12-11. The names
## are asked for once, at the load: warm_items.)
static var _param_names := {}  # Shader -> its parameters' names


static func mat_copy(src: ShaderMaterial) -> ShaderMaterial:
	if not _param_names.has(src.shader):
		_param_names[src.shader] = src.shader.get_shader_uniform_list().map(func(u): return StringName(u["name"]))
	var out := ShaderMaterial.new()
	out.shader = src.shader
	out.render_priority = src.render_priority
	out.next_pass = src.next_pass
	for n: StringName in _param_names[src.shader]:
		var v = src.get_shader_parameter(n)
		if v != null:
			out.set_shader_parameter(n, v)
	return out


## Host: p the prey (null on a client: the host decided and told us, remote_swing).
func _start_swing(c: Dictionary, p, atk := ATK_SLAM, side := 0.0, mv := false) -> void:
	if c.has("swing"):
		return
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0  # (which club: its right +1, its left -1)
		var cl := int(_cl[c["id"]])
		if cl == CLAW_BIT_L or cl == CLAW_BIT_R:
			side = 1.0 if cl == CLAW_BIT_L else -1.0  # (one claw shot off: the one it has left)
	# Drawn with the swarm shader's Grappler rig (the same guard it walked in with), its own
	# copy of the material so the clubs can be posed for this one attack (arm_raise, arm_sweep).
	var mat := mat_copy(_mats[_dk(c["id"])])
	mat.set_shader_parameter("gait_on", 0.0)
	mat.set_shader_parameter("sweep_side", side)
	mat.set_shader_parameter("claw_lost", float(_cl[c["id"]]))
	var mi := MeshInstance3D.new()
	mi.mesh = _swing_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("solo_w", float(_ph[c["id"]]))  # (its own looks while it swings: swarm.gdshader solo_w)
	add_child(mi)
	c["swing"] = {"t": 0.0, "mi": mi, "p": p, "hit": false, "a": atk, "side": side, "miss": false, "snd": 0, "mv": mv or atk == ATK_DASH}
	if atk == ATK_POUNCE:
		c["swing"]["ph"] = "j"
		c["swing"]["pt"] = 0.0  # (s into the phase)
		c["swing"]["jv"] = Vector3.ZERO
		_pouncing.append(c)
	if atk != ATK_SLAM and atk != ATK_POUNCE:
		# (the swipe's smear: a pale arc of the claw's path across its front as the blow comes through, on the
		# side it swings from; a child of the swing mesh, gone with it. Visual only: the blow's timing and reach
		# are the swipe's, as ever. The Developer 2026-10-23 #9: "their L R claw swipes are generally very hard to see")
		var sm := MeshInstance3D.new()
		sm.mesh = _smear_mesh()
		sm.material_override = _smear_mat()
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.scale = Vector3(side, 1.0, 1.0)
		if atk == ATK_HSWIPE:
			sm.position.y = HSWIPE_SMEAR_UP
		sm.set_instance_shader_parameter("smear_a", 0.0)
		sm.visible = false
		mi.add_child(sm)
		c["swing"]["smr"] = sm
	if atk == ATK_DASH and p != null:
		# (the bound's speed: the gap to its prey, less claw reach, closed in G_DASH_T)
		var gap := Vector2(p.sim_pos.x - bpos(c).x, p.sim_pos.z - bpos(c).z).length() - (G_STAND + 2.0)
		c["swing"]["dv"] = clampf(gap / G_DASH_T, 0.0, 120.0)
	_set_flag(c, F_SWING, true)
	_hide(c)
	if authority and Net.online():
		Net.send_beta_swing(int(c["id"]), atk * 2 + (1 if side > 0.0 else 0) + (32 if mv else 0))
	if grapp_log and authority and p != null:
		if float(c.get("ct", 0.0)) > 0.0:
			LogBatch.out("GWAIT #%d %.2f s in contact before this attack" % [c["id"], float(c["ct"])])
		c["ct"] = 0.0
		var v = p.get("vel")
		LogBatch.out("GATK #%d %s side %+d on slot %d at %.1f m, its speed %.1f, claws lost %d, %d ms" % [c["id"], ["SWIPE", "SLAM", "DASH", "HSWIPE", "POUNCE"][atk] + (" MOVING" if mv else ""), int(side),
			p.slot, Vector2(p.sim_pos.x - bpos(c).x, p.sim_pos.z - bpos(c).z).length(),
			Vector2(v.x, v.z).length() if v is Vector3 else 0.0, int(_cl[c["id"]]), Time.get_ticks_msec()])
	_do_swing(c, 0.0)
	mi.reset_physics_interpolation()  # (it starts where it stands, not interpolated in from the origin)


## For Warmup: what the swarm draws later in the mission, as [mesh, material, multimesh, custom
## data]: every kind's live chunks (one mesh with every LOD and the far stand-in: MeshLod.with_far),
## the whole-formation boxes and corpse chunks (each corpse variant), a swinging Grappler (not instanced) and the clingers' mesh
## on the TSFs. (Chunks are made as creatures spread or die: their first draw was mid-fight.)
func warm_items() -> Array:
	var out := []
	for k in _near_mesh:
		out.append([_near_mesh[k], _mats[k], true, true])
		out.append([_far_mesh[k], _mats[k], true, true])
	for k in _dead_mesh:
		for pair in _dead_mesh[k]:
			out.append([pair[0], _mats[k + "_dead"], true, true])  # (its far stand-in in it: MeshLod.with_far)
	out.append([_swing_mesh, mat_copy(_mats["grappler"]), false])
	out.append([_smear_mesh(), _smear_mat(), false])  # (the swipe's smear: its shader compiled at the first swipe, a 12 ms frame mid-fight)
	if MechModel._cling_mesh != null:
		out.append([MechModel._cling_mesh, BetaMeshes.chew_mat(0), false])
	return out


## Client: the host started one (code = attack * 2 + 1 for its right club).
func remote_swing(id: int, code: int) -> void:
	if id < 0 or id >= creatures.size():
		return
	var c: Dictionary = creatures[id]
	if balive(c) and bkind(c) == "destroyer" and code == D_WIND_CODE:
		_d_wind(c)  # (its charge's wind-up)
	elif balive(c) and bkind(c) == "grappler" and c.has("swing") and int(c["swing"]["a"]) == ATK_POUNCE and ((code & 31) >> 1) > ATK_POUNCE:
		_pounce_phase(c, c["swing"], ["w", "b", "m", "p"][clampi(((code & 31) >> 1) - ATK_P_WRESTLE, 0, 3)])
	elif balive(c) and bkind(c) == "grappler" and not ((_fx[c["id"]] & X_DN) != 0) and not c.has("swing") and ((code & 31) >> 1) <= ATK_POUNCE:
		_start_swing(c, null, (code & 31) >> 1, 1.0 if code & 1 else -1.0, (code & 32) != 0)


func _do_swing(c: Dictionary, dt: float) -> void:
	var s: Dictionary = c["swing"]
	s["t"] = float(s["t"]) + dt
	if int(s["a"]) == ATK_POUNCE:
		_do_pounce(c, s, dt)
		return
	if int(s["a"]) == ATK_DASH:
		if float(s["t"]) < G_DASH_T:
			_do_dash(c, s, dt)
			return
		# (landed: straight on into a swipe, still coming)
		s["a"] = ATK_SWIPE
		s["t"] = float(s["t"]) - G_DASH_T
		s["mv"] = true
		s["snd"] = 0
	var t: float = s["t"]
	var p = s["p"]
	var pos: Vector3 = bpos(c)
	var slam: bool = int(s["a"]) == ATK_SLAM
	var high: bool = int(s["a"]) == ATK_HSWIPE  # (reared: stood, its own reach up)
	var side: float = s["side"]
	var st := swing_t(int(s["a"]), bool(s["miss"]))
	var wind := st.x
	var strike := st.y
	var end := st.z
	if authority and p != null and t < (SLAM_TRACK_END if slam else wind) and dt > 0.0:
		# It turns to keep you in front while it winds up (at its own pace: you can outrun it).
		var to: Vector3 = p.sim_pos - pos
		var y0 := float(byaw(c))
		var tr := (SLAM_TRACK if slam else SWIPE_TRACK) * dt
		set_byaw(c, y0 + clampf(angle_difference(y0, atan2(-to.x, -to.z)), -tr, tr))
	if authority and p != null and not slam and not high and dt > 0.0 and (s.get("mv", false) or t < wind + strike):
		# The swipe steps in after you as it swings (a running machine isn't simply out of it); begun
		# on the move, it keeps coming on through all of it at G_SWIPE_V.
		var to := Vector3(p.sim_pos.x - pos.x, 0.0, p.sim_pos.z - pos.z)
		var dl := to.length()
		if dl > G_STAND:
			pos += to / dl * minf((G_SWIPE_V if s.get("mv", false) else SWIPE_STEP) * dt, dl - G_STAND)
			pos.y = Terrain.height(pos.x, pos.z)
			set_bpos(c, pos)
	# (the new look: come down on a machine lying there, it leaves its clubs hooked into it and
	# drags it back as it hauls them out through the recovery, instead of lifting them clear;
	# every machine decides for itself from the machines it knows are down: visual only)
	var pinv := 0.0
	if slam and new_look and t >= wind + strike and not s["miss"]:
		if not s.has("pin"):
			s["pin"] = _downed_ahead(pos, float(byaw(c)), SLAM_REACH + 4.0)
		if s["pin"]:
			var kp := clampf((t - wind - strike) / (end - wind - strike), 0.0, 1.0)
			pinv = smoothstep(0.0, 0.15, kp) * (1.0 - smoothstep(0.7, 1.0, kp))
	var pose := swing_pose(int(s["a"]), side, t, bool(s["miss"]), bool(s.get("mv", false)), pinv)
	var mat := (s["mi"] as MeshInstance3D).material_override as ShaderMaterial
	apply_swing_pose(mat, side, pose)
	var pitch := pose[4]
	var lift := pose[5]
	var lunge := pose[6]
	var smr = s.get("smr")
	if smr != null and not slam:
		# (the smear: in as the claw comes through, its head running along the arc with the blow, then fading)
		var k := (t - wind + SMEAR_LEAD) / (strike + SMEAR_LEAD)  # (from just before the blow: the claw starting through)
		var on := k >= 0.0 and t <= wind + strike + SMEAR_FADE
		(smr as MeshInstance3D).visible = on
		if on:
			(smr as MeshInstance3D).set_instance_shader_parameter("smear_p", clampf(k * 1.1, 0.0, 1.0))
			(smr as MeshInstance3D).set_instance_shader_parameter("smear_a", clampf(1.0 - (t - wind - strike) / SMEAR_FADE, 0.0, 1.0) * smoothstep(0.0, 0.25, k))
	# Sounds (everyone: a client runs the same clock): the slam's groan as it rears, the whoosh
	# of the club, the slam's ground-shaking impact.
	var snd: int = s["snd"]
	var me = Game.player
	var hd: float = pos.distance_to(me.pos) if me != null else 0.0
	if snd == 0:
		s["snd"] = 1
		if slam or high:
			Game.sfx.play("g_groan", 2.0 if slam else 0.0, 0.08, hd, 0.9 if slam else 1.1, 90.0)  # (rearing: the deep groan)
		else:
			Game.sfx.play("g_groan", -3.0, 0.1, hd, 1.5, 70.0)  # (the swipe's tell: a short, higher snarl as it winds up: #9)
	elif snd == 1 and t >= wind:
		s["snd"] = 2
		Game.sfx.play("whoosh", 0.0 if slam else -2.0, 0.1, hd, 0.6 if slam else 0.8)
	elif snd == 2 and t >= wind + strike * 0.75:
		s["snd"] = 3
		if slam:
			Game.sfx.play("g_slam", 4.0, 0.06, hd, 1.0, 120.0)
			if me != null and hd < 90.0:
				me.jolt.emit(clampf(1.4 - hd / 70.0, 0.2, 1.2))  # the ground jumps under you
	# The blow lands mid-sweep / at the bottom of the slam, if you're still there.
	if authority and not s["hit"] and t >= wind + strike * (0.7 if slam else 0.5):
		s["hit"] = true
		var landed := false
		var why := "gone"
		var cl := int(_cl[c["id"]])
		if cl == 3 or (not slam and (cl & (CLAW_BIT_R if side > 0.0 else CLAW_BIT_L)) != 0):
			why = "its claw shot off"  # (the club it swung with shot off in the wind-up: no blow; a slam needs one of the two)
		elif p != null and p.alive:
			var to := Vector3(p.sim_pos.x - pos.x, 0.0, p.sim_pos.z - pos.z)
			var dist := to.length()
			var yaw := float(byaw(c))
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var bearing := acos(clampf(fwd.dot(to / maxf(dist, 0.01)), -1.0, 1.0)) if dist > 0.5 else 0.0
			var v = p.get("vel")
			var lat := 0.0
			if v is Vector3 and dist > 0.5:
				var nn := to / dist
				var fv := Vector3(v.x, 0.0, v.z)
				lat = (fv - nn * nn.dot(fv)).length()
			# (its height over THIS creature, not over the ground under it: THE SEAWALL, the Developer 2026-11-08 "i was being hit by grapplers
			# ontop of the wall somehow": one up on the walkway is 0 m AGL there and a Grappler at the foot 66 m below reached it)
			var ragl := maxf(float(p.agl), p.sim_pos.y - pos.y)
			if _spire_hides(pos, p.sim_pos):
				why = "the spire between them"
			elif slam:
				landed = dist < SLAM_REACH and bearing < SLAM_ARC and ragl < SLAM_AGL
				why = "%.1f m, %.0f deg off, agl %.1f" % [dist, rad_to_deg(bearing), p.agl]
				if landed:
					_grapple_hit(c, p, true, side, 1.0)
			else:
				var reach := SWIPE_REACH - SWIPE_DODGE * lat
				landed = dist < reach and bearing < SWIPE_ARC and ragl < (HSWIPE_REACH_AGL + HSWIPE_JUMP * sin(PI * _g_air(t, HSWIPE_AIR)) if high else SWIPE_REACH_AGL)
				why = "%.1f m (reach %.1f, across %.1f m/s), %.0f deg off" % [dist, reach, lat, rad_to_deg(bearing)]
				if landed:
					_grapple_hit(c, p, false, side, 1.0 if dist < reach * SWIPE_GLANCE else SWIPE_CLIP)
		if slam and not landed:
			s["miss"] = true  # (the clubs in the dirt: the long recovery)
		if grapp_log:
			LogBatch.out("G%s #%d %s %s" % ["HIT" if landed else "MISS", c["id"], "SLAM" if slam else ("HSWIPE" if high else "SWIPE"), why])
	var yaw := float(byaw(c))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	if high:
		var jy := HSWIPE_JUMP * sin(PI * _g_air(t, HSWIPE_AIR))
		mat.set_shader_parameter("g_lift", 0.0 if _G_VAT else jy)  # (the v5 bake has the leap in it, grappler_v5.py pose_hswipe_leap; else the shader stands it on the terrain: the height goes in after)
		if smr != null:
			(smr as MeshInstance3D).position.y = HSWIPE_SMEAR_UP + jy  # (the smear up with the claw)
		_g_land(s, t, HSWIPE_AIR.y, pos)
	(s["mi"] as MeshInstance3D).transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), pos + fwd * lunge + Vector3(0, lift, 0))
	if t >= end:
		_end_swing(c, s)


## The attack over: its swing mesh gone, back in the swarm.
func _end_swing(c: Dictionary, s: Dictionary) -> void:
	_release_swing(c, s)
	_place(c)
	_snap_after_swing(c)


## A swinging Grappler-class's pose at t s into its attack (atk ATK_SWIPE / ATK_SLAM; its club side; missed;
## begun on the move; pinv the slam's drag on a downed machine): [arm_raise, arm_sweep, sweep_drop, body_twist,
## pitch, lift, lunge, slam_tell, the VAT cycle (-1: not the VAT), its u, pinv]. Shared by the live swing
## (_do_swing) and the flight recorder's replay (scripts/flight_replay.gd), so both draw the same blow.
## An attack's (wind-up, strike, whole length) in s; missed matters only to the slam.
static func swing_t(atk: int, miss := false) -> Vector3:
	if atk == ATK_SLAM:
		return Vector3(SLAM_WINDUP, SLAM_STRIKE, SLAM_MISS_END if miss else SLAM_END)
	if atk == ATK_HSWIPE:
		return Vector3(HSWIPE_WINDUP, HSWIPE_STRIKE, HSWIPE_END)
	return Vector3(SWIPE_WINDUP, SWIPE_STRIKE, SWIPE_END)


static func swing_pose(atk: int, side: float, t: float, miss: bool, mv: bool, pinv: float) -> PackedFloat32Array:
	var slam := atk == ATK_SLAM
	var st := swing_t(atk, miss)
	var wind := st.x
	var strike := st.y
	var end := st.z
	var pitch := 0.0
	var lunge := 0.0
	var lift := 0.0
	var raise := 0.0  # both clubs, from their guard: up high over its head (+), down through (-)
	var sweep := 0.0  # the striking club's swing across its front (- cocked back out, + across)
	var drop := 0.0  # the striking club lowered from the guard to sweep level
	var twist := 0.0  # the upper body wound round with it
	if slam:
		if t < wind:
			var k := t / wind
			var e := k * (2.0 - k)
			pitch = 0.75 * e + 0.035 * sin(t * 38.0) * k  # rearing up, straining
			raise = 1.0 * e
			lift = 3.5 * e
		elif t < wind + strike:
			var k := (t - wind) / strike
			pitch = lerpf(0.75, -0.55, k * k)
			raise = lerpf(1.0, -1.15, k * k)
			lift = lerpf(3.5, -0.6, k)
			lunge = SWING_LUNGE * k
		else:
			var k := clampf((t - wind - strike) / (end - wind - strike), 0.0, 1.0)
			var r := smoothstep(0.6, 1.0, k) if miss else k  # missed: stuck there, then heaved out
			pitch = lerpf(-0.55, 0.0, r) + (0.04 * sin(t * 23.0) * (1.0 - r) if miss else 0.0)
			raise = lerpf(-1.15, 0.0, r)
			lift = lerpf(-0.6, 0.0, r)
			lunge = lerpf(SWING_LUNGE, 0.0, r)
	else:
		if t < wind:
			var k := t / wind
			var e := k * (2.0 - k)
			sweep = -1.15 * e
			twist = -0.32 * e
			drop = 0.32 * e
			pitch = 0.08 * e
		elif t < wind + strike:
			var k := (t - wind) / strike
			sweep = lerpf(-1.15, 1.35, k)
			twist = lerpf(-0.32, 0.45, k)
			drop = 0.32
			lunge = 4.0 * k
			pitch = lerpf(0.08, -0.12, k)
		else:
			var k := clampf((t - wind - strike) / (end - wind - strike), 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			sweep = lerpf(1.35, 0.0, e)
			twist = lerpf(0.45, 0.0, e)
			drop = lerpf(0.32, 0.0, e)
			lunge = lerpf(4.0, 0.0, e)
			pitch = lerpf(-0.12, 0.0, e)
	# (the new look's tell, swarm.gdshader slam_tell: the claws spread and cocked back high over
	# it, the body arched back and rocking, from early in the wind-up until the blow comes down;
	# the blow's timing is the wind-up's, as ever)
	var tell := 0.0
	if slam:
		tell = smoothstep(0.0, wind * 0.4, t) if t < wind else maxf(1.0 - (t - wind) / strike, 0.0)
	if pinv > 0.0:
		raise = lerpf(raise, -0.6, pinv)
		pitch += 0.12 * pinv
	var cyc := -1.0
	var u := 0.0
	if _G_VAT:
		# (the v2: its baked swipe / slam, on the same clock as the blow (the slam's impact baked at
		# SLAM_WINDUP + 0.7 SLAM_STRIKE); missed, it holds the clubs in the dirt, then heaves out)
		u = t / end
		var ci: int = _G_SWING[(3 if mv and _G_SWING[3] >= 0 else 0) + (0 if side > 0.0 else 1)]
		if atk == ATK_HSWIPE:
			ci = _G_SWING[6 if side > 0.0 else 7]
		if slam:
			ci = _G_SWING[2]
			var hit_t := SLAM_WINDUP + SLAM_STRIKE
			if t <= hit_t:
				u = t / G_SLAM_BAKED
			else:
				var k := clampf((t - hit_t) / (end - hit_t), 0.0, 1.0)
				u = (hit_t + (G_SLAM_BAKED - hit_t) * (smoothstep(0.6, 1.0, k) if miss else k)) / G_SLAM_BAKED
		cyc = float(ci)
		u = clampf(u, 0.0, 1.0)
		pitch = 0.0  # (the body's rear and plunge are in the cycle)
		lift = 0.0
	return PackedFloat32Array([raise, sweep, drop, twist, pitch, lift, lunge, tell, cyc, u, pinv])


## The swipe's smear: a fan along the claw's path, tipped down toward its outer edge (seen from a cockpit and
## from behind alike), from its right (+x, uv.x 0) round its front (-z) to its left (uv.x 1) over SWIPE_ARC
## either side; mirrored (x -1) for the left club. uv.y: 0 the inner edge, 1 the claw tip's.
func _smear_mesh() -> ArrayMesh:
	if _smear_m != null:
		return _smear_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	var rows := 3
	for i in n:
		for j in rows:
			var q := []
			for di in 2:
				for dj in 2:
					var u := float(i + di) / n
					var v := float(j + dj) / rows
					var ang := lerpf(SWIPE_ARC, -SWIPE_ARC, u)
					var r := lerpf(SMEAR_R.x, SMEAR_R.y, v)
					q.append([Vector3(sin(ang) * r, lerpf(SMEAR_Y.x, SMEAR_Y.y, v), -cos(ang) * r), Vector2(u, v)])
			for k in [0, 1, 3, 0, 3, 2]:
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	_smear_m = st.commit()
	return _smear_m


func _smear_mat() -> ShaderMaterial:
	if _smear_s != null:
		return _smear_s
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform float smear_p = 0.0;
instance uniform float smear_a = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.94, 0.88);
void fragment() {
	float x = UV.x;
	float trail = smoothstep(smear_p - 0.65, smear_p, x) * (1.0 - smoothstep(smear_p, smear_p + 0.03, x));
	float tip = smoothstep(0.05, 0.85, UV.y) * (1.0 - smoothstep(0.95, 1.0, UV.y) * 0.5);
	ALBEDO = mix(vec3(0.85, 0.35, 0.32), tint, tip);
	ALPHA = clamp(trail * tip * smear_a * 0.9, 0.0, 1.0);
}
"""
	_smear_s = ShaderMaterial.new()
	_smear_s.shader = sh
	return _smear_s
static func swing_code(c: Dictionary) -> int:
	var sw = c.get("swing")
	if not (sw is Dictionary):
		return 0
	var s: Dictionary = sw
	var tq := clampi(roundi(float(s["t"]) / SWING_Q), 0, 127)
	return ((ATK_DASH if int(s["a"]) == ATK_POUNCE else int(s["a"])) & 3) | (4 if float(s["side"]) > 0.0 else 0) | (8 if bool(s["miss"]) else 0) | (16 if bool(s.get("mv", false)) else 0) | (tq << 5) | 4096


## [attack, side, missed, on the move, t] from swing_code's 12 bits (bit 12: it is one).
static func swing_decode(code: int) -> Array:
	return [code & 3, 1.0 if code & 4 else -1.0, (code & 8) != 0, (code & 16) != 0, float((code >> 5) & 127) * SWING_Q]


## swing_pose's pose onto a swinging Grappler's own material (its club side for the twist).
static func apply_swing_pose(mat: ShaderMaterial, side: float, q: PackedFloat32Array) -> void:
	mat.set_shader_parameter("slam_tell", q[7])
	mat.set_shader_parameter("swing_pin", q[10])
	if q[8] >= 0.0:
		mat.set_shader_parameter("g_swing", Vector4(q[8], q[9], q[10], 0.0))
	mat.set_shader_parameter("arm_raise", q[0])
	mat.set_shader_parameter("arm_sweep", q[1])
	mat.set_shader_parameter("sweep_drop", q[2])
	mat.set_shader_parameter("body_twist", q[3] * side)
	mat.set_shader_parameter("abd_pitch", -q[4] * 0.85)  # (its long abdomen stays near the ground)


## 0..1 through a leap's time in the air (air: off, down), 0 on the ground.
static func _g_air(t: float, air: Vector2) -> float:
	return clampf((t - air.x) / (air.y - air.x), 0.0, 1.0) if t > air.x and t < air.y else 0.0


## The thud as a leap comes down (once).
func _g_land(s: Dictionary, t: float, down: float, pos: Vector3) -> void:
	if t >= down and not s.has("landed"):
		s["landed"] = true
		var me = Game.player
		if me != null and Game.sfx != null:
			Game.sfx.play("ground_hit", 0.0, 0.1, pos.distance_to(me.pos), 0.7, 90.0)


## The dash's bound (ATK_DASH, G_DASH_T): turning onto its prey and springing at it at the speed
## that closes the gap (s["dv"]), its baked dash playing; then _do_swing goes on into a moving swipe.
func _do_dash(c: Dictionary, s: Dictionary, dt: float) -> void:
	var t: float = s["t"]
	var p = s["p"]
	var pos: Vector3 = bpos(c)
	if authority and p != null and dt > 0.0:
		var to := Vector3(p.sim_pos.x - pos.x, 0.0, p.sim_pos.z - pos.z)
		var y0 := float(byaw(c))
		var tr := G_DASH_TRACK * dt
		set_byaw(c, y0 + clampf(angle_difference(y0, atan2(-to.x, -to.z)), -tr, tr))
		var dl := to.length()
		var k := smoothstep(0.1, 0.22, t) * (1.0 - smoothstep(0.42, G_DASH_T, t))  # (off the ground after the crouch, down at the end)
		if dl > G_STAND + 2.0:
			var yaw := float(byaw(c))
			pos += Vector3(-sin(yaw), 0.0, -cos(yaw)) * minf(float(s.get("dv", 0.0)) * 1.6 * k * dt, dl - G_STAND - 2.0)
			pos.y = Terrain.height(pos.x, pos.z)
			set_bpos(c, pos)
	var mat := (s["mi"] as MeshInstance3D).material_override as ShaderMaterial
	mat.set_shader_parameter("g_swing", Vector4(float(_G_SWING[5]), clampf(t / G_DASH_T, 0.0, 1.0), 0.0, 0.0))
	var ja := _g_air(t, G_DASH_AIR)
	mat.set_shader_parameter("slam_tell", 0.0)
	if int(s["snd"]) == 0:
		s["snd"] = 1
		var me = Game.player
		Game.sfx.play("g_groan", 0.0, 0.12, pos.distance_to(me.pos) if me != null else 0.0, 1.25, 90.0)
	var yaw := float(byaw(c))
	mat.set_shader_parameter("g_lift", 0.0 if _G_VAT else G_DASH_JUMP * sin(PI * ja))  # (the v5 bake has the leap and its tip in it, grappler_v5.py pose_dash)
	(s["mi"] as MeshInstance3D).transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.0 if _G_VAT else G_DASH_PITCH * sin(PI * ja)), pos)
	_g_land(s, t, G_DASH_AIR.y, pos)


## Into a pounce's next phase (host: told to the clients; a client: told by the host).
func _pounce_phase(c: Dictionary, s: Dictionary, ph: String) -> void:
	if s["ph"] == ph:
		return
	s["ph"] = ph
	s["pt"] = 0.0
	s.erase("landed")
	if authority and Net.online():
		var code: int = {"w": ATK_P_WRESTLE, "b": ATK_P_THROWN, "m": ATK_P_MISS, "p": ATK_P_PINNED}[ph]
		Net.send_beta_swing(int(c["id"]), code * 2 + 1)
	var me = Game.player
	var hd: float = bpos(c).distance_to(me.pos) if me != null else 0.0
	if ph == "w":
		Game.sfx.play("g_swipe_hit", 2.0, 0.06, hd, 0.8, 90.0)  # (it hits the hull)
	elif ph == "b":
		Game.sfx.play("g_groan", 0.0, 0.1, hd, 1.4, 90.0)
	elif ph == "p":
		Game.sfx.play("g_slam", 2.0, 0.06, hd, 1.0, 120.0)
	if grapp_log and authority:
		var p = s["p"]
		LogBatch.out("GPOUNCE #%d %s%s" % [c["id"], {"w": "ON", "b": "THROWN OFF", "m": "MISSED", "p": "PINNED"}[ph],
			(" (%.1f m from slot %d)" % [Vector2(p.sim_pos.x - bpos(c).x, p.sim_pos.z - bpos(c).z).length(), p.slot]) if p != null else ""])


## The way a pounce's Grappler-class drives the machine at `at` over (flat, unit, world): from the nearest one on
## (or just off) a machine, away from it; zero if none (main_combat, wingman_damage: the knock down's push).
func pounce_push(at: Vector3) -> Vector3:
	var best := 40.0
	var out := Vector3.ZERO
	for c in _pouncing:
		var d := Vector3(at.x - bpos(c).x, 0.0, at.z - bpos(c).z)
		if d.length() < best and d.length() > 0.1:
			best = d.length()
			out = d.normalized()
	if TunnelSwarm.live != null:
		var tp: Array = TunnelSwarm.live.swings.push(at, best)
		if not tp.is_empty():
			out = tp[0]
	return out


## THE POUNCE (ATK_POUNCE): the crouch, the bound, then on its prey (wrestling), thrown off, pinned it, or missed.
func _do_pounce(c: Dictionary, s: Dictionary, dt: float) -> void:
	var t: float = s["t"]
	s["pt"] = float(s["pt"]) + dt
	var pt: float = s["pt"]
	var ph: String = s["ph"]
	var p = s["p"]
	var pos: Vector3 = bpos(c)
	var yaw := float(byaw(c))
	var host := authority and p != null and dt > 0.0
	var to := Vector3.ZERO
	if p != null:
		to = Vector3(p.sim_pos.x - pos.x, 0.0, p.sim_pos.z - pos.z)
	var ci := -1
	var u := 0.0
	var lift := 0.0
	var pitch := 0.0
	var me = Game.player
	var hd: float = pos.distance_to(me.pos) if me != null else 0.0
	match ph:
		"j":
			if host:
				set_byaw(c, yaw + clampf(angle_difference(yaw, atan2(-to.x, -to.z)), -G_DASH_TRACK * dt, G_DASH_TRACK * dt))
				if t >= G_POUNCE_TELL:
					# (in the air: bending its bound after its prey, to come down G_WRESTLE_D short of it at G_POUNCE_T)
					var v = p.get("vel")
					var fv := Vector3(v.x, 0.0, v.z) if v is Vector3 else Vector3.ZERO
					var rt := maxf(G_POUNCE_T - t, 0.05)
					var dl := to.length()
					var aim := to + fv * rt * G_POUNCE_LEAD
					var want := (aim - aim.normalized() * G_WRESTLE_D) / rt if dl > G_WRESTLE_D else Vector3.ZERO
					if want.length() > G_POUNCE_VMAX:
						want = want.normalized() * G_POUNCE_VMAX
					var jv: Vector3 = s["jv"]
					if not s.has("sprung"):
						s["sprung"] = true
						jv = want  # (the spring: straight at where it'll be)
						Game.sfx.play("whoosh", 0.0, 0.1, hd, 0.6)
					else:
						jv = jv.move_toward(want, G_POUNCE_STEER * dt)
					s["jv"] = jv
					if dl > G_WRESTLE_D:
						pos += jv * minf(dt, 1.0)
						pos.y = Terrain.height(pos.x, pos.z)
						set_bpos(c, pos)
				if t >= G_POUNCE_T:
					var ragl := maxf(float(p.agl), p.sim_pos.y - pos.y)
					var on: bool = p.alive and _pounceable(p) and to.length() < G_POUNCE_CATCH and ragl < G_POUNCE_AGL and not _spire_hides(pos, p.sim_pos) and _cl[int(c["id"])] != 3  # (both claws shot off in the bound: nothing to take hold with)
					_pounce_phase(c, s, "w" if on else "m")
					if on:
						s["wd"] = to.normalized() if to.length() > 0.5 else Vector3(-sin(yaw), 0.0, -cos(yaw))
						player_hit.emit(p.slot, "pounce", 0.0, "grappler_pounce_on")
			elif not authority and t > G_POUNCE_T + 0.6:
				_pounce_phase(c, s, "m")  # (no word from the host: down on its own)
			if int(s["snd"]) == 0:
				s["snd"] = 1
				Game.sfx.play("g_groan", 1.0, 0.1, hd, 1.1, 90.0)  # (the tell: a low snarl through the crouch)
			if _G_POUNCE >= 0:
				ci = _G_POUNCE
				u = clampf(t / G_POUNCE_T, 0.0, 1.0)
			else:
				ci = _G_SWING[5]
				var ja := _g_air(t, G_POUNCE_AIR)
				u = 0.24 if t < G_POUNCE_TELL else lerpf(0.3, 0.75, ja)
				lift = G_POUNCE_JUMP * sin(PI * 0.82 * ja) if t > G_POUNCE_AIR.x else 0.0
				pitch = G_DASH_PITCH * sin(PI * ja) if t > G_POUNCE_AIR.x else 0.0
		"w":
			if host:
				if to.length() > 0.5:
					s["wd"] = to.normalized()
				var wd: Vector3 = s["wd"]
				pos = Vector3(p.sim_pos.x, 0.0, p.sim_pos.z) - wd * G_WRESTLE_D
				pos.y = Terrain.height(pos.x, pos.z)
				set_bpos(c, pos)
				set_byaw(c, atan2(-wd.x, -wd.z))
				if not p.alive or p.get("downed") == true or _on_foot(p):
					_pounce_phase(c, s, "p")  # (gone or down already: it lets go)
				elif s.get("brk", false) or (s.has("wb") and pt >= float(s["wb"])) or _cl[int(c["id"])] == 3:
					_pounce_phase(c, s, "b")  # (thrown off; or both claws shot off on it: it loses its hold)
				elif pt >= G_WRESTLE_T:
					_pounce_phase(c, s, "p")
					player_hit.emit(p.slot, "pounce", 1.0, "grappler_pounce")
			if _G_WRESTLE >= 0:
				ci = _G_WRESTLE
				u = fposmod(pt, 1.0)
			else:
				ci = _G_SWING[6]
				u = 0.3 + 0.04 * sin(pt * TAU * 2.0)
		"b", "m":
			var dur := G_THROWN_T if ph == "b" else G_POUNCE_MISS_T
			if host:
				var dv: Vector3
				if ph == "b":
					var wd: Vector3 = s.get("wd", Vector3.FORWARD)
					dv = -wd * (2.0 * G_THROWN_DIST / dur) * maxf(1.0 - pt / dur, 0.0)  # (sent back, slowing)
				else:
					dv = (s["jv"] as Vector3) * maxf(1.0 - pt / (dur * 0.6), 0.0) * 0.5  # (the skid)
				pos += dv * dt
				pos.y = Terrain.height(pos.x, pos.z)
				set_bpos(c, pos)
			ci = _G_SWING[5]
			u = lerpf(0.62, 1.0, clampf(pt / dur, 0.0, 1.0))  # (the dash's way down and its landing: from ~5 m up, where the pounce / the wrestle left it)
			_g_land(s, pt, 0.05, pos)
			if pt >= dur:
				if host:
					_cd[int(c["id"])] = 0.4 if ph == "m" else 0.8
				_end_swing(c, s)
				return
		"p":
			ci = _G_WRESTLE if _G_WRESTLE >= 0 else _G_SWING[6]
			u = fposmod(pt, 1.0) if _G_WRESTLE >= 0 else 0.3
			if pt >= 0.45:
				if host:
					_cd[int(c["id"])] = 0.3  # (on the machine it dragged down: the slam next)
				_end_swing(c, s)
				return
	var mat := (s["mi"] as MeshInstance3D).material_override as ShaderMaterial
	mat.set_shader_parameter("g_swing", Vector4(float(ci), u, 0.0, 0.0))
	mat.set_shader_parameter("slam_tell", 0.0)
	mat.set_shader_parameter("g_lift", lift)
	yaw = float(byaw(c))
	(s["mi"] as MeshInstance3D).transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), bpos(c))


## A machine down (a target's downed) within r of pos and ahead of yaw (the new look's drag after
## a slam: _do_swing).
func _downed_ahead(pos: Vector3, yaw: float, r: float) -> bool:
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	for tg in targets:
		if tg.alive and tg.get("downed") == true:
			var sp: Vector3 = tg.sim_pos
			var to := Vector2(sp.x - pos.x, sp.z - pos.z)
			if to.length() < r and to.dot(fwd) > 0.0:
				return true
	return false


## A swipe or slam landed on p (host). Pilots and wingmen get one hit whose part says what it
## was ("swipe_l" / "swipe_r": the side of the machine the club came into, amount the blow's
## share, 1 full or SWIPE_CLIP; "slam") and spread it over the parts themselves (grapple_parts);
## allied vehicles and defences take one "grappler" blow.
func _grapple_hit(c: Dictionary, p, slam: bool, side: float, k: float) -> void:
	var slot: int = p.slot
	var me = Game.player
	if me != null and p != me:
		# Someone else's machine (a wingman, a vehicle) taking the club: heard where it lands (the
		# player's own is main.gd's, in the cockpit).
		Game.sfx.play("g_slam_hit" if slam else "g_swipe_hit", 2.0 if slam else 0.0, 0.06, (p.sim_pos as Vector3).distance_to(me.pos), 1.0, 90.0)
	if slot >= Allies.SLOT_BASE:
		player_hit.emit(slot, "torso", (ALLY_SLAM * _claw_slam_k(c) if slam else ALLY_SWIPE * k) * _dmg_k(c["id"]), "grappler")
		return
	if slam:
		player_hit.emit(slot, "slam", _claw_slam_k(c) * _dmg_k(c["id"]), "grappler_slam")  # (weaker with a claw or both shot off)
		return
	# The club comes across its front from its `side`: into the machine's side facing that way.
	var yaw := float(byaw(c))
	var from: Vector3 = bpos(c) + Vector3(cos(yaw), 0.0, -sin(yaw)) * side * 12.0 - p.sim_pos
	var py = p.get("yaw")
	var lx: float = from.x * cos(float(py)) - from.z * sin(float(py)) if py != null else side
	player_hit.emit(slot, "swipe_r" if lx > 0.0 else "swipe_l", k * _dmg_k(c["id"]), "grappler")


## What a Grappler-class blow does to a TSF (main.gd and wingman.gd, wherever the pilot is):
## [[part, damage], ...]. part: "swipe_l" / "swipe_r" with k its share, or "slam".
static func grapple_parts(part: String, k: float, downed := false) -> Array:
	if part == "slam":  # (k: 1, or less from a Grappler with claws shot off, _claw_slam_k)
		return [["torso", (SLAM_DOWN_TORSO if downed else SLAM_TORSO) * k], ["l_leg", SLAM_LEG * k], ["r_leg", SLAM_LEG * k],
			["l_pintle", SLAM_PINTLE * k], ["r_pintle", SLAM_PINTLE * k]]
	var r := part.ends_with("_r")
	var out := [["r_arm" if r else "l_arm", SWIPE_ARM * k], ["torso", SWIPE_TORSO * k], ["r_pintle" if r else "l_pintle", SWIPE_PINTLE * k]]
	if k > SWIPE_CLIP + 0.01 and randf() < SWIPE_HEAD_P:
		out.append(["head", SWIPE_HEAD])
	return out


## A swipe / slam hit as one blow's damage (for a pod, a downed hull's breach); anything else as it is.
static func grapple_blow(part: String, amount: float) -> float:
	if part == "slam":
		return ALLY_SLAM * amount
	if part.begins_with("swipe"):
		return ALLY_SWIPE * amount
	return amount


## The swipe's knock: m/s along the machine's right (hit on its left: thrown to its right).
static func swipe_shove(part: String, k: float) -> float:
	return (-SWIPE_SHOVE if part.ends_with("_r") else SWIPE_SHOVE) * k


const FALL_REACH := 120.0  # m: the ground's rise and fall under a formation, and a body's height (_trace_fall's quick test)


## First creature a bullet from a to b passes through, or {}.
## Walks the 32 m grid cells the segment crosses (a DDA), testing each crossed cell's 3x3
## block: the first cell's nine, then only the three new ones per step (neighbouring blocks
## share the rest), so no cell or creature is looked at twice and nothing is allocated.
## hit_point: where along the segment the round met it (for a Destroyer, where it entered
## its hit volume, D_BOXES; for the rest, its closest approach to the body's centre).
## `skip0` / `skip1` (Weapons' AP slug, which goes on through what it hits): creature ids passed
## over, and with either given (>= 0, or -1 for none but still wanting it) the dead are passed
## over too (a corpse stays in the grid until the next tick and would eat the slug's energy).
func trace(a: Vector3, b: Vector3, round_r := 0.0, skip0 := -2, skip1 := -2) -> Dictionary:
	_tr_s0 = skip0
	_tr_s1 = skip1
	var seg := b - a
	var len := seg.length()
	if len < 0.001:
		return {}
	var dir := seg / len
	if _nx_tr != null:
		_tr_best = _nx_tr.trace(a, b, dir, len, round_r, skip0, skip1)
		_tr_t = _nx_tr.get_tr_t()
		_tr_a = a
		_tr_dir = dir
		if _tr_par:
			_tr_check(_tr_best, _tr_t, _trace_gd(a, b, dir, len, round_r), "trace", a, b)
	else:
		_trace_gd(a, b, dir, len, round_r)
	if not fall_b.is_empty():
		if _tr_best.is_empty():
			_tr_t = INF
		_trace_fall(a, b, dir, len, round_r, skip0, skip1)
	return _tr_best


## trace()'s test of the formations in the air (fall_b), each of them where it's drawn: nearer along the line than _tr_best, it's
## the best. Only the mass's own cells under the line are looked at, so a round's step is a few BETA, a sight line a few dozen.
func _trace_fall(a: Vector3, b: Vector3, dir: Vector3, len: float, round_r: float, skip0: int, skip1: int) -> void:
	var pad := 14.0 + round_r  # (as _trace_mass)
	for bi: int in fall_b:
		var bl: Dictionary = blobs[bi]
		var bp: Vector3 = bl["pos"]
		var e: Vector2 = bl["ext"]
		# The stretch of the line over the formation.
		var t0 := 0.0
		var t1 := minf(len, _tr_t)
		var lo := Vector2(bp.x - e.x - pad, bp.z - e.y - pad)
		var hi := Vector2(bp.x + e.x + pad, bp.z + e.y + pad)
		if absf(dir.x) > 1e-6:
			var u := (lo.x - a.x) / dir.x
			var v := (hi.x - a.x) / dir.x
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
		elif a.x < lo.x or a.x > hi.x:
			continue
		if absf(dir.z) > 1e-6:
			var u := (lo.y - a.z) / dir.z
			var v := (hi.y - a.z) / dir.z
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
		elif a.z < lo.y or a.z > hi.y:
			continue
		if t0 > t1:
			continue
		var y0 := a.y + dir.y * t0
		var y1 := a.y + dir.y * t1
		var up: Array = fall_b[bi]
		if maxf(y0, y1) < bp.y + maxf(float(up[0]), 0.0) - FALL_REACH or minf(y0, y1) > bp.y + maxf(float(up[0]) + float(up[1]), 0.0) + FALL_REACH:
			continue
		var ix := _fall_ix(bi)
		var low := float(up[0])
		var x0 := a.x + dir.x * t0 - bp.x
		var x1 := a.x + dir.x * t1 - bp.x
		var z0 := a.z + dir.z * t0 - bp.z
		var z1 := a.z + dir.z * t1 - bp.z
		for gx in range(floori((minf(x0, x1) - pad) / MASS_CELL), floori((maxf(x0, x1) + pad) / MASS_CELL) + 1):
			# (this column's own stretch of the line)
			var k0 := 0.0
			var k1 := 1.0
			if absf(x1 - x0) > 0.01:
				var u := (gx * MASS_CELL - pad - x0) / (x1 - x0)
				var v := ((gx + 1) * MASS_CELL + pad - x0) / (x1 - x0)
				k0 = clampf(minf(u, v), 0.0, 1.0)
				k1 = clampf(maxf(u, v), 0.0, 1.0)
			var za := lerpf(z0, z1, k0)
			var zb := lerpf(z0, z1, k1)
			for gz in range(floori((minf(za, zb) - pad) / MASS_CELL), floori((maxf(za, zb) + pad) / MASS_CELL) + 1):
				var cell = ix.get(Vector2i(gx, gz))
				if cell == null:
					continue
				var ids: PackedInt32Array = cell[0]
				var at: PackedVector3Array = cell[1]
				var hi_k: PackedVector2Array = cell[2]
				for j in ids.size():
					var q := at[j]
					var hk := hi_k[j]
					q.y += maxf(low + hk.x, 0.0)
					var to := q - a
					if (to - dir * clampf(to.dot(dir), 0.0, len)).length_squared() > hk.y:
						continue
					var id := ids[j]
					if _alive[id] == 0 or _det[id] != 0 or id == skip0 or id == skip1 or (_fl[id] & F_LATCHED) != 0:
						continue
					_pos[id] = q  # (where it's drawn: hit() and the effects read it)
					_trace_one(creatures[id], a, dir, len, round_r)


## A falling formation's index for _trace_fall, made once a fall (its places don't change on the way down): cell -> [ids, each one's
## place on the ground, (how far up the spread, the square of the reach no part of it is past)].
const FALL_R := [10.0, 10.0, 26.0, 40.0, 14.0]  # m, by kind (Tank, Soldier, Grappler, Destroyer, Laser), a round's size in it
func _fall_ix(bi: int) -> Dictionary:
	var up: Array = fall_b[bi]
	var bp: Vector3 = blobs[bi]["pos"]
	if up[3] == bp:
		return up[2]
	var out := {}
	var mx := _mass_index(blobs[bi])
	for key in mx:
		var ids := PackedInt32Array()
		var at := PackedVector3Array()
		var hk := PackedVector2Array()
		for c: Dictionary in mx[key]:
			var id: int = c["id"]
			var x := bp.x + _off[id].x
			var z := bp.z + _off[id].z
			ids.append(id)
			at.append(Vector3(x, Terrain.height(x, z), z))
			hk.append(Vector2(float(up[1]) * fposmod(floorf(_ph[id]) * 0.618034, 1.0), float(FALL_R[_ki[id]]) * float(FALL_R[_ki[id]])))
		out[key] = [ids, at, hk]
	up[2] = out
	up[3] = bp
	return out


## Each one in the air as a sphere, for the native pass over the rounds (Weapons._trn_ctx).
func fall_spheres(at: PackedVector3Array, r: PackedFloat32Array) -> void:
	for bi: int in fall_b:
		var ix := _fall_ix(bi)
		var low := float(fall_b[bi][0])
		for cell: Array in ix.values():
			var q: PackedVector3Array = cell[1]
			var hk: PackedVector2Array = cell[2]
			var ids: PackedInt32Array = cell[0]
			for j in q.size():
				if _alive[ids[j]] != 0:
					at.append(q[j] + Vector3(0.0, maxf(low + hk[j].x, 0.0), 0.0))
					r.append(sqrt(hk[j].y))


## A burst on the ones in the air (host; splash_hit): the damage flat, as on any broken off.
func _fall_burst(at: Vector3, radius: float, dmg: float, by: int) -> void:
	for bi: int in fall_b.keys():
		var bl: Dictionary = blobs[bi]
		var bp: Vector3 = bl["pos"]
		var e: Vector2 = bl["ext"]
		if absf(at.x - bp.x) > e.x + radius or absf(at.z - bp.z) > e.y + radius:
			continue
		var ix := _mass_index(bl)
		for gx in range(floori((at.x - bp.x - radius) / MASS_CELL), floori((at.x - bp.x + radius) / MASS_CELL) + 1):
			for gz in range(floori((at.z - bp.z - radius) / MASS_CELL), floori((at.z - bp.z + radius) / MASS_CELL) + 1):
				var cell = ix.get(Vector2i(gx, gz))
				if cell == null:
					continue
				for c: Dictionary in cell:
					var id: int = c["id"]
					if _alive[id] == 0 or _det[id] != 0 or (_fl[id] & F_LATCHED) != 0:
						continue
					var p := Vector3(bp.x + _off[id].x, 0.0, bp.z + _off[id].z)
					p.y = Terrain.height(p.x, p.z) + fall_y(c)
					if p.distance_squared_to(at) < radius * radius:
						_pos[id] = p
						hit(c, dmg, _blast_dir(c, at), by, at)


## --trace-parity: the C++ trace's answer (got, t) against the GDScript's (want; _tr_t now its own).
func _tr_check(got: Dictionary, t: float, want: Dictionary, what: String, a: Vector3, b: Vector3) -> void:
	_tr_pn[0 if what == "trace" else 3] += 1
	var same := (got.is_empty() and want.is_empty()) or is_same(got, want)
	if not want.is_empty():
		_tr_pn[1] += 1
	if not same or (not want.is_empty() and t != _tr_t):
		_tr_pn[2] += 1
		if _tr_pfirst == "":
			_tr_pfirst = "%s %s -> %s: C++ #%s at %s, GDScript #%s at %s" % [what, a, b, got.get("id", "-"), t, want.get("id", "-"), _tr_t]


## Swarm.trace's walk in GDScript (the native one: SwarmCore.trace, the same tests).
func _trace_gd(a: Vector3, b: Vector3, dir: Vector3, len: float, round_r: float) -> Dictionary:
	_tr_best = {}
	_tr_t = INF
	_tr_a = a
	_tr_dir = dir
	var gx := floori(a.x / 32.0)
	var gz := floori(a.z / 32.0)
	var ex := floori(b.x / 32.0)
	var ez := floori(b.z / 32.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			_trace_cell(gx + dx, gz + dz, a, dir, len, round_r)
	if gx == ex and gz == ez:
		return _tr_best
	# Amanatides & Woo over the xz plane.
	var sx := 1 if dir.x > 0.0 else -1
	var sz := 1 if dir.z > 0.0 else -1
	var hx := absf(dir.x)
	var hz := absf(dir.z)
	var tdx := 32.0 / hx if hx > 1e-9 else INF
	var tdz := 32.0 / hz if hz > 1e-9 else INF
	var tmx := ((gx + (1 if sx > 0 else 0)) * 32.0 - a.x) / dir.x if hx > 1e-9 else INF
	var tmz := ((gz + (1 if sz > 0 else 0)) * 32.0 - a.z) / dir.z if hz > 1e-9 else INF
	var guard := absi(ex - gx) + absi(ez - gz) + 2
	while guard > 0 and (gx != ex or gz != ez):
		guard -= 1
		if tmx < tmz:
			gx += sx
			tmx += tdx
			for dz in range(-1, 2):
				_trace_cell(gx + sx, gz + dz, a, dir, len, round_r)
		else:
			gz += sz
			tmz += tdz
			for dx in range(-1, 2):
				_trace_cell(gx + dx, gz + sz, a, dir, len, round_r)
	return _tr_best


func _shield_pass() -> void:
	if shield_spec.is_empty() or not authority:
		return
	_sh_t += ATTN_EVERY
	var groups := {}
	for c in lasers:
		if balive(c):
			var bi := int(bblob(c))
			if not groups.has(bi):
				groups[bi] = []
			groups[bi].append(c)
	for bi in _shields.keys():
		if not groups.has(bi):
			_shield_release(bi)  # (its Laser-class dead: back to the herd)
	shield_n = 0
	for bi in groups:
		var lz: Array = groups[bi]
		var cen := Vector3.ZERO
		for c in lz:
			cen += _where_c(c)  # (one still in its formation's mass: at its place in it, not its last broken-off spot)
		cen /= float(lz.size())
		var spread := 0.0
		for c in lz:
			var lp := _where_c(c)
			spread = maxf(spread, Vector2(lp.x - cen.x, lp.z - cen.z).length())
		# the nearest pilot
		var th := Vector3.INF
		var td := INF
		for j in _tn:
			if _tpil[j] == 0:
				continue
			var dd := Vector2(_tpx[j] - cen.x, _tpz[j] - cen.z).length()
			if dd < td:
				td = dd
				th = Vector3(_tpx[j], 0.0, _tpz[j])
		if td > SHIELD_WAKE:
			if _shields.has(bi):
				_shield_release(bi)
			continue
		var e: Dictionary = _shields.get(bi, {"g": [], "d": [], "dir": Vector3.INF})
		_shields[bi] = e
		var want := Vector3(th.x - cen.x, 0.0, th.z - cen.z).normalized()
		var dir: Vector3 = e["dir"]
		if dir == Vector3.INF:
			dir = want
		else:
			var a := angle_difference(atan2(dir.x, dir.z), atan2(want.x, want.z))
			var turn := clampf(a, -SHIELD_TURN * ATTN_EVERY, SHIELD_TURN * ATTN_EVERY)
			dir = dir.rotated(Vector3.UP, turn)
		e["dir"] = dir
		e["c"] = cen
		_shield_fill(bi, e, "g", "grappler", int(shield_spec.get("g", 3)), cen)
		_shield_fill(bi, e, "d", "destroyer", mini(int(shield_spec.get("d", 1)), SHIELD_D_MAX), cen)
		var rg := float(_RADIUS["grappler"])
		var rd := float(_RADIUS["destroyer"])
		# (SHIELD_G_OUT further out: up against the group a Grappler-class blocked its own Laser-class's line of sight,
		# the Developer 2026-10-28; a mission's shield spec "g_out" overrides it)
		var r_g := spread + float(_RADIUS["laser"]) + rg + SHIELD_GAP + float(shield_spec.get("g_out", SHIELD_G_OUT))
		var r_d := r_g + rg + rd + SHIELD_GAP
		var sgs := PackedInt32Array()
		for q in (e["g"] as Array) + (e["d"] as Array):
			sgs.append(int(q["id"]))
		var sgl := PackedInt32Array()
		for q in lz:
			sgl.append(int(q["id"]))
		for q in (e["g"] as Array) + (e["d"] as Array):
			q["sgl"] = sgl  # (its Laser-class and its fellow shields, by id: walked round, never through: _nx_shield)
			q["sgs"] = sgs
		_shield_posts(e["g"], cen, dir, r_g, maxf(2.0 * rg, G_SEP) + SHIELD_GAP)
		_shield_posts(e["d"], cen, dir, r_d, maxf(D_BODY, GD_SEP) + SHIELD_GAP)
		shield_n += (e["g"] as Array).size() + (e["d"] as Array).size()
		_shield_audit(e, lz)
		if _sh_log and fmod(_sh_t, 2.0) < ATTN_EVERY * 0.5:
			for q in (e["g"] as Array) + (e["d"] as Array):
				var qp: Vector3 = bpos(q)
				var qs: Vector2 = _spv[q["id"]]
				var was: Vector3 = q.get("shlp", qp)
				q["shlp"] = qp
				LogBatch.out("SHIELDLOG %.1f group %d #%d %s at (%.0f, %.0f) post (%.0f, %.0f) %.0f m off, moved %.1f m in 2 s, the lasers' centre (%.0f, %.0f), pilot %.0f m, lod %.0f" % [_sh_t, bi, int(q["id"]), bkind(q),
					qp.x, qp.z, qs.x, qs.y, Vector2(qs.x - qp.x, qs.y - qp.z).length(), Vector2(qp.x - was.x, qp.z - was.z).length(), cen.x, cen.z, td, _lod[int(q["id"])]])


## Keep n of the formation's kind on the list (the dead, the downed, the latched-on and the story's own out; new ones
## the nearest to the Laser-class, out of the mass where they stand).
func _shield_fill(bi: int, e: Dictionary, key: String, kind: String, n: int, cen: Vector3) -> void:
	var list: Array = (e[key] as Array).filter(func(c): return balive(c) and (_fl[int(c["id"])] & (F_DOWN | F_PREY | F_LATCHED)) == 0 and ((_fx[c["id"]] & X_SP) != 0))
	if list.size() < n:
		var cand: Array = []
		for c in blobs[bi]["creatures"]:
			if bkind(c) == kind and balive(c) and not ((_fx[c["id"]] & X_SP) != 0) and not c.has("shx") and not ((_fl[c["id"]] & F_LATCHED) != 0) and not c.has("swing") \
					and (_fl[int(c["id"])] & (F_DOWN | F_PREY | F_AIR)) == 0:
				cand.append(c)
		cand.sort_custom(func(a, b): return Vector2(_where_c(a).x - cen.x, _where_c(a).z - cen.z).length() < Vector2(_where_c(b).x - cen.x, _where_c(b).z - cen.z).length())
		for c in cand:
			if list.size() >= n:
				break
			_shield_take(c)
			list.append(c)
	e[key] = list


func _where_c(c: Dictionary) -> Vector3:
	return _pos[c["id"]] if (_det[c["id"]] != 0) else (blobs[_bl[c["id"]]]["pos"] as Vector3) + _off[c["id"]]


func _shield_take(c: Dictionary) -> void:
	if not bdet(c):
		var p := _where_c(c)
		set_bdet(c, true)
		set_bpos(c, Vector3(p.x, Terrain.height(p.x, p.z), p.z))
		_active.append(c)
		blobs[bblob(c)]["pinned"].append(c)
		_nd[int(c["id"])] = 0.0
		_place(c)
	elif _dormant.has(c):
		_dormant.erase(c)
		_active.append(c)
	elif not _active.has(c):
		_active.append(c)
	if bkind(c) == "destroyer":
		_fx[c["id"]] &= ~X_LP
		c.erase("lps")
	_spv[c["id"]] = Vector2(float(bpos(c).x), float(bpos(c).z))
	_fx[c["id"]] |= X_SP
	shield_taken += 1


## Posts on an arc of radius r round cen, centred on dir, `chord` m apart (the arc's step by the chord).
func _shield_posts(list: Array, cen: Vector3, dir: Vector3, r: float, chord: float) -> void:
	var n := list.size()
	if n == 0:
		return
	var step := 2.0 * asin(clampf(chord * 0.5 / maxf(r, 1.0), 0.0, 1.0))
	var a0 := atan2(dir.x, dir.z)
	for i in n:
		var a := a0 + (float(i) - float(n - 1) * 0.5) * step
		var q := cen + Vector3(sin(a), 0.0, cos(a)) * r
		_spv[list[i]["id"]] = Vector2(q.x, q.z)
		_fx[list[i]["id"]] |= X_SP


func _shield_release(bi: int) -> void:
	var e: Dictionary = _shields.get(bi, {})
	for k in ["g", "d"]:
		for c in e.get(k, []):
			_shield_let_go(c)
	_shields.erase(bi)


## One shield off post duty for good (its Laser-class dead, every pilot gone, or stuck off its post): no post, and out of
## every human's sight back into its place in its awake formation's mass at once (a rejoin), or, its formation asleep,
## left dormant where it stood; in a human's sight it stays as it is, a herd member again. Left active far from its
## place for minutes it was the stall watch's "goal" / "spot" (bugs 2026-10-26 / 27).
func _shield_let_go(c: Dictionary) -> void:
	_fx[c["id"]] &= ~X_SP
	c.erase("sgl")
	c.erase("sgs")
	_sh_stuck.erase(int(c["id"]))
	if bkind(c) == "grappler":
		_fx[c["id"]] &= ~X_GST
	if not balive(c) or not bdet(c) or near_human(bpos(c), SHIELD_REJOIN_R) or c.has("swing") or (_fl[int(c["id"])] & (F_DOWN | F_LATCHED)) != 0:
		return
	if _fl[int(c["id"])] & F_PREY:
		story_prey(c, null)
	_active.erase(c)
	_dormant.erase(c)
	_gdel(int(c["id"]))
	if not blobs[bblob(c)].get("asleep", false):
		_to_mass(c)
		if Net.online():
			Net.send_beta_rejoin(int(c["id"]), _off[c["id"]], float(_yaw[c["id"]]))
	else:
		_glide_reset(int(c["id"]))
		_atk[int(c["id"])] = 0
		_dormant.append(c)
		_rest_pose(c)
		_place(c)


func _shield_audit(e: Dictionary, lz: Array) -> void:
	var all: Array = ((e["g"] as Array) + (e["d"] as Array)).filter(func(q): return _herd_t - float(q.get("shk", -100.0)) < 1.0)
	# (on post duty only: one broken off at a pilot inside SHIELD_BREAK is a Grappler-class hunting as any other)
	for i in all.size():
		var a: Dictionary = all[i]
		var ra := float(_RADIUS[bkind(a)])
		var ap: Vector3 = bpos(a)
		var others: Array = all.slice(i + 1) + lz
		for b in others:
			var bp: Vector3 = _where_c(b)
			var lim := (ra + float(_RADIUS[bkind(b)])) * SHIELD_OVER_K
			var key := "%d:%d" % [int(a["id"]), int(b["id"])]
			if Vector2(ap.x - bp.x, ap.z - bp.z).length() < lim:
				var t := float(shield_over.get(key, 0.0)) + ATTN_EVERY
				shield_over[key] = t
				shield_over_worst = maxf(shield_over_worst, t)
				if t > SHIELD_OVER_T and t - ATTN_EVERY <= SHIELD_OVER_T:
					shield_fail.append("#%d (%s) and #%d (%s) overlapping %.1f s" % [int(a["id"]), bkind(a), int(b["id"]), bkind(b), t])
					LogBatch.out("SHIELD OVERLAP #%d (%s) and #%d (%s), %.1f m apart (bodies %.1f m) | a: duty %.2f s ago, fl %d, post %s m off, sgl has b %s | b: detached %s, fl %d, active %s" % [
						int(a["id"]), bkind(a), int(b["id"]), bkind(b), Vector2(ap.x - bp.x, ap.z - bp.z).length(), lim,
						_herd_t - float(a.get("shk", -100.0)), _fl[int(a["id"])], ("%.0f" % Vector2((_spv[a["id"]] as Vector2).x - ap.x, (_spv[a["id"]] as Vector2).y - ap.z).length()) if ((_fx[a["id"]] & X_SP) != 0) else "-",
						(a.get("sgl", PackedInt32Array()) as PackedInt32Array).has(int(b["id"])), bdet(b), _fl[int(b["id"])], _active.has(b)])
			else:
				shield_over.erase(key)
		if not ((_fx[a["id"]] & X_SP) != 0):
			continue
		var sp: Vector2 = _spv[a["id"]]
		var dp := Vector2(sp.x - ap.x, sp.y - ap.z).length()
		var st = _sh_stuck.get(int(a["id"]))
		var duty: bool = _herd_t - float(a.get("shk", -100.0)) < 1.0  # (broken off at a pilot, or not stepped: not on post duty)
		# (stuck: off its post, no nearer and hardly moved; one chasing a post that swings round with a strike's orbit is
		# walking, not stuck)
		if dp < 12.0 or st == null or dp < float(st[0]) - 2.0 or not duty or Vector2(ap.x - float(st[2]), ap.z - float(st[3])).length() > SHIELD_STUCK_M:
			_sh_stuck[int(a["id"])] = [dp, _sh_t, ap.x, ap.z]
			if dp < 12.0:
				e["sw"] = 0  # (a shield on its post: the group's posts are reachable)
		elif _sh_t - float(st[1]) > SHIELD_STUCK_T:
			# (hemmed in off its post: it's let go to the herd and the next nearest takes its place, _shield_fill; the
			# audit counts the swaps, and FAILs a post nobody can reach: SHIELD_SWAP_MAX swaps off one group in a row)
			var aid := int(a["id"])
			LogBatch.out("SHIELD STUCK #%d (%s) %.0f m off its post for %.0f s (active %s, goal %d, nd %.0f): another takes its place" % [aid, bkind(a), dp, _sh_t - float(st[1]),
				_active.has(a), _goal[aid], _nd[aid]])
			shield_swaps += 1
			e["sw"] = int(e.get("sw", 0)) + 1
			if int(e["sw"]) == SHIELD_SWAP_MAX:
				shield_fail.append("a group's posts unreachable: %d shields stuck off them in a row" % SHIELD_SWAP_MAX)
			a["shx"] = true  # (not taken again)
			_shield_let_go(a)



func shield_report() -> String:
	if shield_spec.is_empty():
		return ""
	return "SHIELD AUDIT %s: %d Grappler- / Destroyer-class given a post (%s a Laser-class group), %d swapped out stuck off their posts, the longest overlap %.1f s (limit %.1f s)%s" % [
		"PASS" if shield_fail.is_empty() else "FAIL", shield_taken, str(shield_spec), shield_swaps, shield_over_worst, SHIELD_OVER_T,
		("; " + "; ".join(PackedStringArray(shield_fail.slice(0, 6)))) if not shield_fail.is_empty() else ""]


## A shield on post, one think (from _behave: the GDScript step and the C++ one): it walks to its post at its own pace,
## turned to the nearest pilot once there (the Grappler-class behind its raised claws, on guard; the Destroyer-class
## its crest), and keeps to its cell in the grid.
func _nx_shield(c: Dictionary, id: int, pj: int, dt: float) -> void:
	var ki: int = _ki[id]
	var pos: Vector3 = bpos(c)
	var sp: Vector2 = _spv[c["id"]]
	var to := Vector3(sp.x - pos.x, 0.0, sp.y - pos.z)
	var dl := to.length()
	_goal[id] = G_HERD
	c["shk"] = _herd_t  # (on post duty this tick: the SHIELD AUDIT's reach check, the stall watch's goal)
	var move := Vector3.ZERO
	var top := _kspeed[ki] * _vspd[id] * (SHIELD_G_WALK if ki == K_GRAPPLER else SHIELD_D_WALK)
	# (clear of its Laser-class and of the other shields, by their bodies and SHIELD_GAP: round them on the way, and a
	# step aside on post when one comes into it; their posts are spaced, so this only acts while they cross)
	var push := Vector3.ZERO
	var lpush := Vector3.ZERO  # (a Laser-class all but touching it)
	var ra := float(_RADIUS[bkind(c)])
	for oi in c.get("sgl", PackedInt32Array()):
		var o: Dictionary = creatures[oi]
		if balive(o):
			var op := _where_c(o)
			var aw := Vector3(pos.x - op.x, 0.0, pos.z - op.z)
			var al := aw.length()
			var rs := ra + float(_RADIUS["laser"]) + SHIELD_GAP
			if al > 0.1 and al < rs:
				push += aw / al * (rs - al)
				if al < (ra + float(_RADIUS["laser"])) * SHIELD_OVER_K + 2.0:
					lpush += aw / al * (rs - al)
	for oi in c.get("sgs", PackedInt32Array()):
		var o: Dictionary = creatures[oi]
		if oi != id and balive(o):
			var op: Vector3 = bpos(o)
			var aw := Vector3(pos.x - op.x, 0.0, pos.z - op.z)
			var al := aw.length()
			var rs := (ra + float(_RADIUS[bkind(o)])) * SHIELD_OVER_K + SHIELD_GAP
			if al > 0.1 and al < rs:
				push += aw / al * (rs - al)
	if dl > 12.0:
		top = _kspeed[ki] * _vspd[id] * (1.0 if ki == K_GRAPPLER else 0.6)  # (off its post: at its own pace, to keep up with a marching group; the walk only for the last metres)
	var want := Vector3.ZERO
	# (hysteresis: stood on post it waits till the post's SHIELD_RESTART m off before it walks again; walking, it keeps on
	# till it's right on it. The posts follow the threat four times a second: a 3 m settle flicked it walk / stand / walk,
	# the Developer 2026-10-29, "grapplers moving very jerkily")
	var settle := SHIELD_RESTART if ((_fx[c["id"]] & X_GST) != 0) or ki != K_GRAPPLER and _v[c["id"]] < 0.5 else SHIELD_SETTLE * 0.4
	if dl > settle:
		want = to / dl * minf(top, dl / maxf(dt, 0.001))
	if lpush.length() > 0.1:
		# (a Laser-class in its body's way: straight out of it first, at its own pace, the post can wait. Not round it:
		# going round at 0.3 out, with the fellow shields' pushes mixed in, held it inside the Laser-class for seconds)
		top = maxf(top, _kspeed[ki] * _vspd[id])
		want = lpush.normalized() * top
	elif push.length() > 0.1:
		top = maxf(top, _kspeed[ki] * _vspd[id])  # (out of the way of a Laser-class or a fellow shield: at its own pace, not a walk)
		var pn := push.normalized()
		if dl > SHIELD_SETTLE and pn.dot(to / dl) < -0.2:
			# (its post the other side of what's pushing it off: round it, not stood against it)
			var tn := to / dl
			var tang := tn - pn * tn.dot(pn)
			tang = tang.normalized() if tang.length() > 0.05 else Vector3(-pn.z, 0.0, pn.x)
			want = tang * top + pn * top * 0.3
		else:
			want += pn * top * clampf(push.length() / 4.0, 0.4, 1.5)
	move = want.limit_length(top * 1.3)
	var face := to
	if pj >= 0 and (dl < 30.0 or ki == K_DESTROYER):
		face = Vector3(_tpx[pj] - pos.x, 0.0, _tpz[pj] - pos.z)
	var y0: float = byaw(c)
	var yaw := y0
	if face.length() > 0.5:
		var tr := _kturn[ki] * dt
		yaw = y0 + clampf(angle_difference(y0, atan2(-face.x, -face.z)), -tr, tr)
		set_byaw(c, yaw)
	if ki == K_GRAPPLER:
		_fx[c["id"]] |= X_GG  # (claws up the whole time on station)
		c["gsl"] = _bt
		var stand := move == Vector3.ZERO
		if stand != ((_fx[c["id"]] & X_GST) != 0):
			if stand:
				_fx[c["id"]] |= X_GST
			else:
				_fx[c["id"]] &= ~X_GST
			_g_turn(c, 0.0, true)
		elif stand:
			_g_turn(c, angle_difference(y0, yaw) / maxf(dt, 0.001))
	elif ki == K_DESTROYER:
		_vset(c, move.length())
		_fx[c["id"]] &= ~X_DWU  # (no charge on post: a wind-up from a pilot that came close and went is over)
		_fx[c["id"]] &= ~X_DWL
		_d_gait(c, move.length(), yaw, dt)
	if move != Vector3.ZERO:
		pos += move * dt
		pos.y = Terrain.height(pos.x, pos.z)
		set_bpos(c, pos)
	_place(c, false)
	_gput(c, id, pos)
func screen_body(c: Dictionary, from: Vector3) -> Dictionary:
	var cp: Vector3 = bpos(c)
	var dir := Vector3(from.x - cp.x, 0.0, from.z - cp.z)
	if dir.length() < 1.0:
		return {}
	dir = dir.normalized()
	var best := {}
	var bd := INF
	for o in near(cp, SCREEN_BODY_R):
		if not balive(o) or int(o["id"]) == int(c["id"]) or ((_fl[o["id"]] & F_LATCHED) != 0):
			continue
		var op: Vector3 = bpos(o)
		var rel := Vector3(op.x - cp.x, 0.0, op.z - cp.z)
		var along := rel.dot(dir)
		var other_laser: bool = _ki[o["id"]] == K_LASER  # (another Laser-class of the screen takes the round as any of it does, NDIV-2T: it vanished)
		if along < (0.0 if other_laser else -5.0):
			continue  # (behind it from the shooter; a Laser-class only in front of it, as LaserNet.screened counts it)
		var off := (rel - dir * along).length()
		var sc := off * 2.0 + along * 0.3
		if sc < bd:
			bd = sc
			best = o
	if not best.is_empty():
		_tr_a = bpos(best) + Vector3(0, float(KINDS[bkind(best)]["h"]) * 0.5, 0)
		_tr_dir = Vector3.UP
		_tr_t = 0.0
	return best


func _trace_cell(gx: int, gz: int, a: Vector3, dir: Vector3, len: float, round_r: float) -> void:
	var cell = _grid.get(Vector2i(gx, gz))
	if cell == null:
		return
	var live := _tr_s0 > -2
	# (a flat pre-test before _trace_one: a creature whose spot is further off the segment, seen from above,
	# than anything of it reaches can't be hit. TRACE_REACH / TRACE_REACH_D bound every hit volume's flat
	# reach from c["pos"] (a Grappler's abdomen, a Destroyer's boxes), so nothing that could be hit is
	# skipped: the 3x3 cells round a round hold mostly creatures well off its line. bench_lj_hold
	# 2026-10-22: the rounds' swarm trace was ~40% of the tracers' tick.)
	var fl2 := dir.x * dir.x + dir.z * dir.z
	var flat := fl2 > 1e-6
	var r1 := TRACE_REACH + round_r
	var r2 := TRACE_REACH_D + round_r
	var r1s := r1 * r1
	var r2s := r2 * r2
	var ifl2 := 1.0 / fl2 if flat else 0.0
	for c in cell:
		var id: int = c["id"]
		if live and (not balive(c) or id == _tr_s0 or id == _tr_s1):
			continue
		if flat:
			var p: Vector3 = bpos(c)
			var qx := p.x - a.x
			var qz := p.z - a.z
			var s := clampf((qx * dir.x + qz * dir.z) * ifl2, 0.0, len)  # (the segment's own parameter at the flat closest point)
			var ex := qx - dir.x * s
			var ez := qz - dir.z * s
			if ex * ex + ez * ez > (r2s if _ki[id] == K_DESTROYER else r1s):
				continue
		_trace_one(c, a, dir, len, round_r)


## trace()'s test of one creature at c["pos"], facing c["yaw"]: nearer along the line than the
## best so far, it's the best.
func _trace_one(c: Dictionary, a: Vector3, dir: Vector3, len: float, round_r: float) -> void:
	var k: String = bkind(c)
	if k == "destroyer":
		var td := _d_enter(c, a, dir, len, round_r)
		if td < _tr_t:
			_tr_t = td
			_tr_best = c
		return
	var centre: Vector3 = bpos(c)
	centre.y += float(_HALF_H[k])
	if k == "tank":
		centre.y += _lift[c["id"]]  # (in the air: hit where it's drawn, not on the ground under it)
	var t := clampf((centre - a).dot(dir), 0.0, len)
	if t < _tr_t and (a + dir * t).distance_to(centre) < float(_RADIUS[k]) + round_r:
		_tr_t = t
		_tr_best = c
	if k == "grappler":
		# (and its abdomen, trailing behind)
		var yaw := float(byaw(c))
		var ac: Vector3 = bpos(c) + Vector3(sin(yaw) * G_ABD_C, 7.5 if BetaMeshes.grappler_v2_on() else 5.5, cos(yaw) * G_ABD_C)
		var ta := clampf((ac - a).dot(dir), 0.0, len)
		if ta < _tr_t and (a + dir * ta).distance_to(ac) < G_ABD_R + round_r:
			_tr_t = ta
			_tr_best = c
func trace_mass(a: Vector3, b: Vector3, round_r := 0.0, skip0 := -2, skip1 := -2) -> Dictionary:
	if not _prof_on:
		return _trace_mass(a, b, round_r, skip0, skip1)
	var t0 := Time.get_ticks_usec()
	var r := _trace_mass(a, b, round_r, skip0, skip1)
	var us := Time.get_ticks_usec() - t0
	_tmpf[0] += us
	_tmpf[1] += 1
	_tmpf[2] += 0 if r.is_empty() else 1
	_tmpf[3] = maxi(_tmpf[3], us)
	return r


func _trace_mass(a: Vector3, b: Vector3, round_r: float, skip0: int, skip1: int) -> Dictionary:
	if _nx_tr == null or _tr_par:
		var r := _trace_mass_gd(a, b, round_r, skip0, skip1)
		if _tr_par and _nx_tr != null:
			# (the C++ walk after the GDScript's: the same "pos" writes, then compared)
			var gt := _tr_t
			var cands = _mass_cands(a, b)
			var got: Dictionary = {} if cands == null else _nx_tr.trace_mass(a, b, (b - a) / (b - a).length(), (b - a).length(), round_r, skip0, skip1, cands)
			var nt: float = _nx_tr.get_tr_t() if cands != null else INF
			_tr_t = gt
			if (b - a).length() >= 0.001:
				_tr_check(got, nt, r, "mass", a, b)
			_tr_best = r
		return r
	var seg := b - a
	var len := seg.length()
	_tr_best = {}
	_tr_t = INF
	if len < 0.001:
		return _tr_best
	var dir := seg / len
	_tr_a = a
	_tr_dir = dir
	var cands = _mass_cands(a, b)
	if cands == null:
		return _tr_best
	_tr_best = _nx_tr.trace_mass(a, b, dir, len, round_r, skip0, skip1, cands)
	_tr_t = _nx_tr.get_tr_t()
	return _tr_best


## _trace_mass's candidate formations: the coarse grid's (remade every 30 frames) at both ends of the segment, or null.
func _mass_cands(a: Vector3, b: Vector3):
	var f := Engine.get_process_frames()
	if f - _mgrid_f >= 30 or f < _mgrid_f:
		_mass_grid()
		_mgrid_f = f
	var k0 := Vector2i(floori(a.x / MASS_GRID), floori(a.z / MASS_GRID))
	var k1 := Vector2i(floori(b.x / MASS_GRID), floori(b.z / MASS_GRID))
	var cands = _mgrid.get(k0)
	if k1 != k0:
		var c1 = _mgrid.get(k1)
		if c1 != null:
			if cands == null:
				cands = c1
			else:
				cands = (cands as Array).duplicate()
				for x in c1:
					if not (cands as Array).has(x):
						(cands as Array).append(x)
	return cands


func _trace_mass_gd(a: Vector3, b: Vector3, round_r: float, skip0: int, skip1: int) -> Dictionary:
	var seg := b - a
	var len := seg.length()
	_tr_best = {}
	_tr_t = INF
	if len < 0.001:
		return _tr_best
	var dir := seg / len
	_tr_a = a
	_tr_dir = dir
	var f := Engine.get_process_frames()
	if f - _mgrid_f >= 30 or f < _mgrid_f:
		_mass_grid()
		_mgrid_f = f
	var k0 := Vector2i(floori(a.x / MASS_GRID), floori(a.z / MASS_GRID))
	var k1 := Vector2i(floori(b.x / MASS_GRID), floori(b.z / MASS_GRID))
	var cands = _mgrid.get(k0)
	if k1 != k0:
		var c1 = _mgrid.get(k1)
		if c1 != null:
			if cands == null:
				cands = c1
			else:
				cands = (cands as Array).duplicate()
				for x in c1:
					if not (cands as Array).has(x):
						(cands as Array).append(x)
	if cands == null:
		return _tr_best
	var pad := 14.0 + round_r  # (a Destroyer's half-length; a Grappler's abdomen reaches 14.6)
	var sx0 := minf(a.x, b.x) - pad
	var sx1 := maxf(a.x, b.x) + pad
	var sz0 := minf(a.z, b.z) - pad
	var sz1 := maxf(a.z, b.z) + pad
	var fl2 := maxf(dir.x * dir.x + dir.z * dir.z, 1e-9)
	for bi: int in cands:
		var bl: Dictionary = blobs[bi]
		if not bl.get("tall", false):
			continue
		var o: int = bi * 4
		if sx1 < _mrect[o] or sx0 > _mrect[o + 1] or sz1 < _mrect[o + 2] or sz0 > _mrect[o + 3]:
			continue
		var bp: Vector3 = bl["pos"]
		var ix := _mass_index(bl)
		for gx in range(floori((sx0 - bp.x) / MASS_CELL), floori((sx1 - bp.x) / MASS_CELL) + 1):
			for gz in range(floori((sz0 - bp.z) / MASS_CELL), floori((sz1 - bp.z) / MASS_CELL) + 1):
				var cell = ix.get(Vector2i(gx, gz))
				if cell == null:
					continue
				for c: Dictionary in cell:
					var id: int = c["id"]
					var ki := _ki[id]
					if (ki != K_GRAPPLER and ki != K_DESTROYER) or bdet(c) or not balive(c) or id == skip0 or id == skip1:
						continue
					var off: Vector3 = boff(c)
					var wx := bp.x + off.x
					var wz := bp.z + off.z
					# (in the flat first: the line within reach of its middle at all)
					var qx := wx - a.x
					var qz := wz - a.z
					var tt := clampf((qx * dir.x + qz * dir.z) / fl2, 0.0, len)
					var ex := a.x + dir.x * tt - wx
					var ez := a.z + dir.z * tt - wz
					if ex * ex + ez * ez > pad * pad:
						continue
					set_bpos(c, Vector3(wx, Terrain.height(wx, wz), wz))  # (where it's drawn: hit() and the effects read it)
					_trace_one(c, a, dir, len, round_r)
	return _tr_best


## How far along a segment (a, dir, len) it enters a Destroyer's hit volume, or INF.
static func _d_enter(c: Dictionary, a: Vector3, dir: Vector3, len: float, rr: float) -> float:
	var yaw := float(byaw(c))
	var cy := cos(yaw)
	var sy := sin(yaw)
	var rel: Vector3 = a - bpos(c)
	# Into its frame: x right (cos, 0, -sin), z back (sin, 0, cos).
	var o := Vector3(rel.x * cy - rel.z * sy, rel.y, rel.x * sy + rel.z * cy)
	var d := Vector3(dir.x * cy - dir.z * sy, dir.y, dir.x * sy + dir.z * cy)
	var best := INF
	for bx in D_BOXES:
		var lo: Vector3 = bx[0] - Vector3.ONE * rr
		var hi: Vector3 = bx[1] + Vector3.ONE * rr
		var t0 := 0.0
		var t1 := len
		for i in 3:
			if absf(d[i]) < 1e-6:
				if o[i] < lo[i] or o[i] > hi[i]:
					t0 = INF
					break
				continue
			var ta := (lo[i] - o[i]) / d[i]
			var tb := (hi[i] - o[i]) / d[i]
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if t0 <= t1 and t0 < best:
			best = t0
	return best


## `no_g`: the Grapplers passed through (THE 360 SLASH, SwordCqb.spin_turning).
func body_push(p: Vector3, r: float, top: float, no_g := false) -> bool:
	push_out = Vector3.ZERO
	push_c = {}
	var gx := floori(p.x / 32.0)
	var gz := floori(p.z / 32.0)
	var best := 0.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell = _grid.get(Vector2i(gx + dx, gz + dz))
			if cell == null:
				continue
			for c: Dictionary in cell:
				var ki := _ki[int(c["id"])]
				if ki != K_DESTROYER and (ki != K_GRAPPLER or no_g):
					continue
				if not balive(c):
					continue
				if ki == K_GRAPPLER and c.has("swing") and int(c["swing"]["a"]) == ATK_POUNCE and (c["swing"]["ph"] == "w" or c["swing"]["ph"] == "p"):
					continue  # (wrestling a machine: held to it at G_WRESTLE_D, not shoving it off)
				var cp: Vector3 = bpos(c)
				var ry := p.y - cp.y
				if ry > (G_TOP if ki == K_GRAPPLER else _kh[ki] - 0.3) or ry + top < 0.0:
					continue
				var push: Vector3
				if ki == K_GRAPPLER:
					push = _g_push(c, p, r, ry)
					if push == Vector3.ZERO:
						continue
				else:
					push = _d_push(c, p, r, ry, top)
				var l2 := push.length_squared()
				if l2 > best:
					best = l2
					push_out = push
					push_c = c
	return best > 0.0


static func g_solid_r(ry: float) -> float:
	var r := float(_RADIUS["grappler"])
	if G_OLD:
		return r if ry <= G_TOP else 0.0
	if ry <= G_BODY_Y:
		return r
	if ry <= G_NECK_Y:
		return lerpf(r, G_NECK_R, (ry - G_BODY_Y) / (G_NECK_Y - G_BODY_Y))
	return G_CROWN_R if ry <= G_CROWN_Y else 0.0


## Host (the AI pilots' NOE height, Wingman._vertical): the ground under the first living Grappler-class within `lane`
## m of the line from p along dir (flat, unit), under `ahead` m out, or NAN: none. Only the solid ones (the grid's,
## body_push's): a few 32 m cells along the line, twice a second or so per pilot.
func grappler_ahead(p: Vector3, dir: Vector3, ahead: float, lane: float) -> float:
	var seen := {}
	var side := Vector3(-dir.z, 0.0, dir.x) * lane
	var t := 0.0
	while t <= ahead + 16.0:
		for k in 3:
			var q := p + dir * t + side * float(k - 1)
			var key := Vector2i(floori(q.x / 32.0), floori(q.z / 32.0))
			if not seen.has(key):
				seen[key] = true
				var cell = _grid.get(key)
				if cell != null:
					var y := _g_in_lane(cell, p, dir, ahead, lane)
					if not is_nan(y):
						return y
		t += 16.0
	return NAN


static func _g_in_lane(cell: Array, p: Vector3, dir: Vector3, ahead: float, lane: float) -> float:
	for c: Dictionary in cell:
		if String(bkind(c)) != "grappler" or not balive(c):
			continue
		var cp: Vector3 = bpos(c)
		var dx := cp.x - p.x
		var dz := cp.z - p.z
		var along := dx * dir.x + dz * dir.z
		if along > -4.0 and along < ahead and absf(dx * dir.z - dz * dir.x) < lane:
			return cp.y
	return NAN


## Out of a Grappler-class (mech radius r, its feet ry over the Grappler's): its body's circle at that height
## (g_solid_r; the crown's a little behind its middle), or the abdomen's behind it (G_ABD_C, G_ABD_R, low only),
## whichever it's deeper in. ZERO: clear of both.
func _g_push(c: Dictionary, p: Vector3, r: float, ry: float) -> Vector3:
	var cp: Vector3 = bpos(c)
	var out := Vector3.ZERO
	var yaw := float(byaw(c))
	var reach := g_solid_r(ry) + r
	var bx := cp.x
	var bz := cp.z
	if ry > G_NECK_Y and not G_OLD:
		bx += sin(yaw) * G_CROWN_Z
		bz += cos(yaw) * G_CROWN_Z
	var ox := p.x - bx
	var oz := p.z - bz
	var dd := sqrt(ox * ox + oz * oz)
	if dd < reach:
		out = Vector3(ox / dd, 0.0, oz / dd) * (reach - dd) if dd > 0.01 else Vector3(reach, 0.0, 0.0)
	if ry > G_BODY_Y and not G_OLD:
		return out
	var ax := cp.x + sin(yaw) * G_ABD_C
	var az := cp.z + cos(yaw) * G_ABD_C
	ox = p.x - ax
	oz = p.z - az
	dd = sqrt(ox * ox + oz * oz)
	var ar := r + G_ABD_R
	if dd < ar and ar - dd > out.length():
		out = Vector3(ox / dd, 0.0, oz / dd) * (ar - dd) if dd > 0.01 else Vector3(ar, 0.0, 0.0)
	return out


## Out of a Destroyer's boxes, in its frame (x right, z back): the push (world, flat) for a mech
## of radius r at p, its body from ry to ry + top above the Destroyer's feet.
static func _d_push(c: Dictionary, p: Vector3, r: float, ry: float, top: float) -> Vector3:
	var yaw := float(byaw(c))
	var cy := cos(yaw)
	var sy := sin(yaw)
	var rx := p.x - bpos(c).x
	var rz := p.z - bpos(c).z
	var ox := rx * cy - rz * sy
	var oz := rx * sy + rz * cy
	var best := Vector2.ZERO
	var bl := 0.0
	for bx in D_BOXES:
		var lo: Vector3 = bx[0]
		var hi: Vector3 = bx[1]
		if ry > hi.y or ry + top < lo.y:
			continue
		var qx := clampf(ox, lo.x, hi.x)
		var qz := clampf(oz, lo.z, hi.z)
		var push := Vector2.ZERO
		if qx == ox and qz == oz:
			# Inside: out through the nearest side.
			var e := [ox - lo.x, hi.x - ox, oz - lo.z, hi.z - oz]
			var m := 0
			for i in 4:
				if e[i] < e[m]:
					m = i
			push = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][m] * (float(e[m]) + r)
		else:
			var dx := ox - qx
			var dz := oz - qz
			var dd := sqrt(dx * dx + dz * dz)
			if dd >= r:
				continue
			push = Vector2(dx, dz) / dd * (r - dd)
		if push.length_squared() > bl:
			bl = push.length_squared()
			best = push
	# Back to the world: its x axis is (cos, 0, -sin), its z axis (sin, 0, cos).
	return Vector3(best.x * cy + best.y * sy, 0.0, -best.x * sy + best.y * cy)


## A mech shoved into a Grappler-class shoves it a little (host).
func shove(c: Dictionary, by: Vector3) -> void:
	if not authority or not balive(c) or c.has("swing"):
		return
	var p: Vector3 = bpos(c) + Vector3(by.x, 0.0, by.z)
	p.y = Terrain.height(p.x, p.z)
	set_bpos(c, p)
	_place(c, false)


## Host: a formation coming into sight at p (woken, or put down there): too close to a human counts (POPIN CHECK).
func _pop_note(b: Dictionary, p: Vector3) -> void:
	if not authority or humans.is_empty():
		return
	var d := _human_d(p) - minf(float(b["rx"]), float(b["rz"]))
	if d < POP_CLEAR * POP_FAIL_K:
		pop_close += 1
		LogBatch.out("SWARM POP-IN CLOSE formation %d came into sight %.0f m from a human (its edge)" % [blobs.find(b), d])


## Story missions: it goes for `who` (a pilot among the targets) and nobody else; null: the nearest again.
func story_prey(c: Dictionary, who) -> void:
	if c.is_empty():
		return
	if who == null:
		c.erase("prey")
		_set_flag(c, F_PREY, false)
	else:
		c["prey"] = who
		_set_flag(c, F_PREY, true)


## Which formations could a round be over, by coarse cell and padded box: remade every 30
## frames (four dozen formations in a story mission: never looped over per round).
func _mass_grid() -> void:
	_mgrid.clear()
	_mrect.resize(blobs.size() * 4)
	var budget := 300  # creatures indexed per remake
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var e: Vector2 = b["mxe"] if b.has("mxe") else Vector2(float(b["rx"]) + 200.0, float(b["rz"]) + 200.0)
		var m := 60.0  # (the biggest burst, and half a second's travel)
		if not b.has("mxe") and budget > 0:
			var n0: int = b.get("mxn", 0)
			_mass_index(b, budget)
			budget -= int(b["mxn"]) - n0
		_mrect[bi * 4] = bp.x - e.x - m
		_mrect[bi * 4 + 1] = bp.x + e.x + m
		_mrect[bi * 4 + 2] = bp.z - e.y - m
		_mrect[bi * 4 + 3] = bp.z + e.y + m
		for gx in range(floori((bp.x - e.x - m) / MASS_GRID), floori((bp.x + e.x + m) / MASS_GRID) + 1):
			for gz in range(floori((bp.z - e.y - m) / MASS_GRID), floori((bp.z + e.y + m) / MASS_GRID) + 1):
				var key := Vector2i(gx, gz)
				var a = _mgrid.get(key)
				if a == null:
					_mgrid[key] = [bi]
				else:
					(a as Array).append(bi)


## The formation's cell index (and its real extent, for the box reject). Built a slice at a
## time as the coarse grid is remade (a 2300-strong herd at once is a 2 ms hitch); a round
## landing in a formation whose index isn't done yet finishes it there and then.
func _mass_index(b: Dictionary, budget := 1 << 30) -> Dictionary:
	if b.has("mxe"):
		return b["mx"]
	var t0 := Time.get_ticks_usec()
	var ix: Dictionary = b.get("mx", {})
	b["mx"] = ix
	var list: Array = b["creatures"]
	var i: int = b.get("mxn", 0)
	var end := mini(list.size(), i + budget)
	var ext: Vector2 = b.get("mxx", Vector2.ZERO)
	while i < end:
		var c: Dictionary = list[i]
		i += 1
		var off: Vector3 = boff(c)
		ext.x = maxf(ext.x, absf(off.x))
		ext.y = maxf(ext.y, absf(off.z))
		var key := Vector2i(floori(off.x / MASS_CELL), floori(off.z / MASS_CELL))
		var a = ix.get(key)
		if a == null:
			ix[key] = [c]
		else:
			(a as Array).append(c)
	b["mxn"] = i
	b["mxx"] = ext
	if i >= list.size():
		b["mxe"] = ext + Vector2(20.0, 20.0)
	if _prof_on:
		_mbuilt += "  index %d/%d %.2f ms" % [i, list.size(), (Time.get_ticks_usec() - t0) / 1000.0]  # (printed with the window: console output is slow)
	return ix


func _mass_round(b: Dictionary, ix: Dictionary, lx: float, lz: float, at: Vector3, gh: float, dir: Vector3, dmg: float, by: int) -> int:
	var best = null
	var bd := INF
	var x0 := floori((lx - MASS_R - 6.0) / MASS_CELL)
	var x1 := floori((lx + MASS_R + 6.0) / MASS_CELL)
	var z0 := floori((lz - MASS_R - 6.0) / MASS_CELL)
	var z1 := floori((lz + MASS_R + 6.0) / MASS_CELL)
	var up := at.y - gh
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var a = ix.get(Vector2i(gx, gz))
			if a == null:
				continue
			_mscan += (a as Array).size()
			for c in a:
				if not (_alive[c["id"]] != 0) or (_det[c["id"]] != 0):
					continue
				var info: Dictionary = KINDS[KIND_OF[_ki[c["id"]]]]
				if up > float(info["h"]) + 0.5:
					continue  # passing over it
				var off: Vector3 = _off[c["id"]]
				var rr := MASS_R + float(info["r"]) * 0.5
				var d2 := (off.x - lx) * (off.x - lx) + (off.z - lz) * (off.z - lz)
				if d2 < rr * rr and d2 < bd:
					bd = d2
					best = c
	if best == null:
		return 0
	var c: Dictionary = best
	var bp: Vector3 = b["pos"]
	var off: Vector3 = _off[c["id"]]
	_pos[c["id"]] = Vector3(bp.x + off.x, gh, bp.z + off.z)  # (the weak / back points read it)
	if not authority or float(_hp[c["id"]]) - dmg > 0.0 or KIND_OF[_ki[c["id"]]] == "destroyer" or ARMOURED[_ax(c["id"])] != 0 or _mass_gory():
		hit(c, dmg, dir, by, at)  # (ARMOURED: a mod's soak or parts on its kind, hit() settles them)
	else:
		_hit_stat(by)
		c["by"] = by
		_hp[c["id"]] = 0.0
		c["dk"] = hit_cause
		c["dd"] = dir
		c["kd"] = dmg
		_die(c, true)
	if authority and not (_alive[c["id"]] != 0):
		mass_kills += 1
	return 1


func _mass_burst(b: Dictionary, ix: Dictionary, lx: float, lz: float, at: Vector3, gh: float, dmg: float, r: float, by: int) -> int:
	var n := 0
	var was_cause := hit_cause
	var r2 := r * r
	var bp: Vector3 = b["pos"]
	var x0 := floori((lx - r) / MASS_CELL)
	var x1 := floori((lx + r) / MASS_CELL)
	var z0 := floori((lz - r) / MASS_CELL)
	var z1 := floori((lz + r) / MASS_CELL)
	if authority:
		mute_kills = true
	for gx in range(x0, x1 + 1):
		for gz in range(z0, z1 + 1):
			var a = ix.get(Vector2i(gx, gz))
			if a == null:
				continue
			for c in a:
				if not (_alive[c["id"]] != 0) or (_det[c["id"]] != 0):
					continue
				var off: Vector3 = _off[c["id"]]
				var d2 := (off.x - lx) * (off.x - lx) + (off.z - lz) * (off.z - lz)
				if d2 >= r2:
					continue
				n += 1
				if not authority:
					continue  # (the host has the burst as a splash request)
				var k := dmg * (1.0 - 0.5 * sqrt(d2) / r)
				_pos[c["id"]] = Vector3(bp.x + off.x, gh, bp.z + off.z)
				hit_cause = CAUSE_BLAST
				if float(_hp[c["id"]]) - k > 0.0 or ARMOURED[_ax(c["id"])] != 0 or _mass_gory():
					# (BETA ARMOUR: a mod's parts go by the burst's line, as splash_hit has them for one off its formation; the game's kinds: no line)
					hit(c, k, Vector3.ZERO if (PARTS_K[_ax(c["id"])] as Array).is_empty() else _blast_dir(c, at), by, at)
				else:
					_hit_stat(by)
					c["by"] = by
					_hp[c["id"]] = 0.0
					c["dk"] = CAUSE_BLAST
					c["kd"] = k
					_die(c, true)
				if not (_alive[c["id"]] != 0):
					mass_kills += 1
	mute_kills = false
	hit_cause = was_cause
	return n


## May this death from fire into the mass have its full burst? (a few a second)
func _mass_gory() -> bool:
	var now := Time.get_ticks_msec()
	_mass_gore = maxf(0.0, _mass_gore - (now - _mass_gore_t) * 0.001 * MASS_GORE_PER_S)
	_mass_gore_t = now
	if _mass_gore >= MASS_GORE_PER_S:
		return false
	_mass_gore += 1.0
	return true


# --- A TSF's hand taking one (HandGrab, the Developer 2026-10-15: the left hand grabs and crushes) ---

## Host: c taken up in a hand: out of the herd (hidden, out of the grid, left alone by the sim as a
## clinger is) until crush_taken.
func take(c: Dictionary) -> void:
	var id := int(c["id"])
	if _fl[id] & F_WIND:
		_end_wind(c)
	_fl[c["id"]] &= ~F_AIR
	_lift[c["id"]] = 0.0
	_gz[c["id"]] = 0.0
	_cd[id] = 999.0
	_fl[c["id"]] |= F_LATCHED
	if c.has("wtp") or c.has("wclimb") or c.has("wfall"):
		release_climber(c)  # (it leapt on from THE SEAWALL: shaken off, it isn't snapped back to where it was on the wall)
	_set_flag(c, F_AIR, false)
	_set_flag(c, F_LATCHED, true)
	_gdel(id)
	_hide(c)
	if Net.online():
		Net.send_hidden(c["id"])


## Host: the last one to latch onto slot's machine, torn off the hull into its hand (off the pilot's
## list, the count sent again; still hidden and held: crush_taken). {} if none.
func take_latched(slot: int) -> Dictionary:
	var list: Array = latched.get(slot, [])
	if list.is_empty():
		return {}
	var c: Dictionary = list.pop_back()
	latched_changed.emit(slot, list.size())
	return c


## The last clinger a hand or blade can get at (parts: Swarm.latched_parts' order, main.cling_parts): not one
## on the jump units round the back (the Developer 2026-10-18: the grab and the knife as the sword's scrape).
## -1: none in reach.
static func reachable_k(parts: PackedByteArray, n: int) -> int:
	for k in range(n - 1, -1, -1):
		var part := int(parts[k]) if k < parts.size() else 0
		if part >= 0 and part < CLING_PARTS.size() and String(CLING_PARTS[part]).ends_with("_jump"):
			continue
		return k
	return -1


## Host: slot's clinger k (its list's order: the model's clinger k) taken off the hull ({} if none).
func take_latched_at(slot: int, k: int) -> Dictionary:
	var list: Array = latched.get(slot, [])
	if k < 0 or k >= list.size():
		return {}
	var c: Dictionary = list[k]
	list.remove_at(k)
	latched_changed.emit(slot, list.size())
	return c


## A sword brace keeps the Destroyer's own movement and collision solver.
## Cap its speed after each step, including the native simulation, until it
## has to start its next charge from rest. Releasing the guard lifts the cap.
var _sword_brakes := {}  # id -> the pilot and remaining charge


func sword_brake(id: int, slot: int, dual: bool, release := false, air := false, incoming := 0.0) -> bool:
	if not authority:
		cq_send("ram_hold", {"id": id, "release": release})
		return true
	if release:
		if _sword_brakes.has(id) and _sword_brakes[id].slot == slot:
			_sword_brakes.erase(id)
		return true
	if id < 0 or id >= creatures.size() or _alive[id] == 0 or _ki[id] != K_DESTROYER or _sword_brakes.has(id):
		return false
	var speed := _v[id]
	if speed < DestroyerImpact.STILL_V:
		return false
	var plan := SwordCqb.brake_plan(speed, dual, air, incoming)
	_sword_brakes[id] = {"slot": slot, "last": _herd_t, "plan": plan, "air": air, "power": 0.0, "work": 0.0}
	_vset(creatures[id], plan.x)
	_cd[id] = maxf(_cd[id], plan.y + 0.6)
	return true


func sword_push(id: int, slot: int, power: float) -> void:
	if not authority:
		cq_send("ram_push", {"id": id, "power": power})
		return
	var brake: Dictionary = _sword_brakes.get(id, {})
	if not brake.is_empty() and brake.slot == slot and brake.air and is_finite(power):
		brake.power = clampf(power, 0.0, 1.3)


func _sword_brake_tick() -> void:
	for id: int in _sword_brakes.keys():
		if id >= creatures.size() or _alive[id] == 0:
			_sword_brakes.erase(id)
			continue
		var brake: Dictionary = _sword_brakes[id]
		var plan: Vector2 = brake.plan
		brake.work += (_herd_t - float(brake.last)) * (1.0 + SwordCqb.RAM_THRUST * float(brake.power))
		brake.last = _herd_t
		var left := maxf(0.0, 1.0 - float(brake.work) / plan.y)
		_vset(creatures[id], minf(_v[id], plan.x * left))
		if left <= 0.0:
			_fx[id] &= ~(X_DWL | X_DWU)
			_sword_brakes.erase(id)


## A parried attacker (SwordCqb, the Developer 2026-10-16: a parry stuns it and gives a counter window,
## not a long knock-down): its next attack held off t s, and the heavy reaction played from the blade's side
## (the Grappler-class rears back: swarm.gdshader), shoved back a little. Host only (the client's sword
## parries on its own screen; the host's AI carries on).
func parry_stun(c: Dictionary, from: Vector3, t: float) -> void:
	if c.has("tun"):  # (one of a Hive's tunnels: TunnelSwarm)
		if not authority:
			cq_send("ps", {"tun": int(c["tun"]), "from": from, "t": t})
		elif TunnelSwarm.live != null:
			TunnelSwarm.live.reel(int(c["tun"]), from, t)
		return
	if not authority:
		if bool(balive_or(c, false)) and c.has("id"):
			cq_send("ps", {"id": int(c["id"]), "from": from, "t": t})  # (a guest's parry: the host's BETA reels: cq_apply)
		return
	if not bool(balive_or(c, false)):
		return
	var id := int(c["id"])
	_cd[id] = maxf(_cd[id], t)
	_pst[c["id"]] = _bt + t  # (held where it is, reeling, till then: _behave)
	_fx[c["id"]] |= X_PST
	_fx[c["id"]] &= ~X_GG
	var interrupted := c.has("swing")
	if interrupted:
		_release_swing(c, c["swing"])
		_place(c)
	_react(c, from, 2)
	if interrupted:
		_snap_after_swing(c)
	var away := Vector3(float(bpos(c).x - from.x), 0.0, float(bpos(c).z - from.z))
	if away.length_squared() > 0.01:
		set_bpos(c, bpos(c) + away.normalized() * 1.5)


## Host: one torn off a hull and THROWN (SwordCqb's free hand, the Developer 2026-10-17): alive where it
## lands (`at`, absolute, on the ground), stunned (no move or attack for `stun` s: its heavy reaction
## played), then it hunts on.
func toss_land(c: Dictionary, at: Vector3, stun: float) -> void:
	if c.is_empty() or not bool(balive_or(c, false)):
		return
	var id := int(c["id"])
	_fl[c["id"]] &= ~F_LATCHED
	_set_flag(c, F_LATCHED, false)
	set_bdet(c, true)
	set_bpos(c, Vector3(at.x, Terrain.height(at.x, at.z), at.z))
	_cd[id] = maxf(_cd[id], stun)
	if not _active.has(c):
		_active.append(c)
	_set_lift(c, 0.0)
	_place(c)
	_react(c, Vector3(0, 0, 1), 2)


## Host: the one in the hand crushed and dropped dead at `at` (absolute, on the ground).
func crush_taken(c: Dictionary, at: Vector3) -> void:
	if c.is_empty() or not bool(balive_or(c, false)):
		return
	set_bhp(c, 0.0)
	set_bdet(c, true)
	_fl[c["id"]] &= ~F_LATCHED
	_set_flag(c, F_LATCHED, false)
	set_bpos(c, at)
	_die(c)


# --- A GUEST'S CLOSE COMBAT ON THE HOST'S BETA (docs/MP_AUDIT.md 5-8, the Developer 2026-12-02: "fix all 17 in order"). A guest's
# rounds and cuts reach the host as damage (Swarm.hit -> Net.request_hit); everything else it did to a BETA up close was behind
# `authority` and went nowhere: a clinger scraped / ripped / torn off its own hull, a BETA taken in the hand, crushed or thrown, a
# parry's stun. Now each is asked of the host (the sortie event "cq", a guest's own kind: Net._sortie_ev) and done there for that
# guest's slot (cq_apply); what the guest sees meanwhile is its own (the clinger gone from its count at the host's next word).
##   kl {k, at}       the k-th clinger on my hull dead, dropped at `at` (the blade's scrape, the knife's rip)
##   tk {k}           the k-th clinger on my hull into my hand
##   tg {id}          that BETA off the ground into my hand
##   cr {at}          the one in my hand crushed, dropped dead at `at`
##   ts {at, stun}    the one in my hand thrown: lands at `at`, stunned
##   ps {id, from, t} my parry: it reels t s, from my side
var _cq_held := {}  # host: slot -> the BETA in that guest's hand
var cq_sent := 0  # (tests) asked of the host
var cq_done := 0  # (tests) done for a guest


func cq_send(op: String, d: Dictionary) -> void:
	if authority or not Net.online():
		return
	d["op"] = op
	cq_sent += 1
	Net.send_sortie_ev("cq", d)


## One off slot's hull, killed, dropped at land. The host: done. A guest (its own hull only): asked of the host.
func kill_latched(slot: int, k: int, land: Vector3) -> bool:
	if not authority:
		if k < 0:
			return false
		cq_send("kl", {"k": k, "at": land})
		return true
	var list: Array = latched.get(slot, [])
	if list.is_empty():
		return false
	var c: Dictionary = take_latched_at(slot, clampi(k, 0, list.size() - 1))
	if c.is_empty():
		return false
	crush_taken(c, land)
	return true


static func _cq_v3(v, fallback: Vector3) -> Vector3:
	return v if v is Vector3 and (v as Vector3).is_finite() else fallback


## The host: a guest's close combat, done for its slot.
func cq_apply(slot: int, d: Dictionary) -> void:
	if not authority or slot <= 0:
		return
	var op := String(d.get("op", ""))
	var held: Dictionary = _cq_held.get(slot, {})
	var done := true
	match op:
		"kl":
			done = kill_latched(slot, int(d.get("k", 0)), _cq_v3(d.get("at"), Vector3.ZERO))
		"tk", "tg":
			if not held.is_empty() and bool(balive_or(held, false)):
				toss_land(held, bpos(held), 0.0)  # (still had one: it never said what became of it)
			held = {}
			if op == "tk":
				var list: Array = latched.get(slot, [])
				if not list.is_empty():
					held = take_latched_at(slot, clampi(int(d.get("k", 0)), 0, list.size() - 1))
			else:
				var id := int(d.get("id", -1))
				if id >= 0 and id < creatures.size() and bool(balive(creatures[id])) and not ((_fl[creatures[id]["id"]] & F_LATCHED) != 0) and String(bkind(creatures[id])) in ["tank", "warrior"]:
					held = creatures[id]
					take(held)
			done = not held.is_empty()
			if done:
				_cq_held[slot] = held
			else:
				_cq_held.erase(slot)
		"cr":
			done = not held.is_empty()
			crush_taken(held, _cq_v3(d.get("at"), bpos_or(held, Vector3.ZERO)))
			_cq_held.erase(slot)
		"ts":
			done = not held.is_empty()
			toss_land(held, _cq_v3(d.get("at"), bpos_or(held, Vector3.ZERO)), clampf(float(d.get("stun", 0.0)), 0.0, 10.0))
			_cq_held.erase(slot)
		"ram_push":
			sword_push(int(d.get("id", -1)), slot, float(d.get("power", 0.0)))
		"ram_hold":
			var bid := int(d.get("id", -1))
			var release := bool(d.get("release", false))
			done = false
			if release:
				done = sword_brake(bid, slot, false, true)
			elif bid >= 0 and bid < creatures.size() and _ki[bid] == K_DESTROYER:
				for p in targets:
					if int(p.slot) != slot or not p.alive or (p.sim_pos as Vector3).distance_to(_pos[bid]) > 45.0:
						continue
					var mo = p.get("model")
					if mo is MechModel and not p.noe and not p.haf:
						var plate: bool = mo.shield_fitted and mo.shield_block and not mo.shield_broken
						if not plate and not (mo.sword_held and (mo.sword2_held or not mo.sword_one_hand)):
							break
						var path := Vector3(-sin(_yaw[bid]), 0.0, -cos(_yaw[bid]))
						var face := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
						if face.dot(-path) >= (ShieldBlock.FRONT_COS if plate else 0.4) and (p.sim_pos as Vector3).y - _pos[bid].y < DestroyerImpact.TOP_Y:
							done = sword_brake(bid, slot, not plate and mo.sword2_held, false, not p.grounded, -(p.vel as Vector3).dot(path))
					break
		"ps":
			var pid := int(d.get("id", -1))
			if d.has("tun") and TunnelSwarm.live != null:
				TunnelSwarm.live.reel(int(d["tun"]), _cq_v3(d.get("from"), Vector3.ZERO), clampf(float(d.get("t", 0.0)), 0.0, 3.0))
				return
			done = pid >= 0 and pid < creatures.size()
			if done:
				parry_stun(creatures[pid], _cq_v3(d.get("from"), bpos(creatures[pid])), clampf(float(d.get("t", 0.0)), 0.0, 3.0))
		"ah":  # (a round into THE ALPHA TANK-CLASS, the host's: AlphaTank.guest_hit)
			done = AlphaTank.guest_hit(d)
		"rh", "rp", "rf":  # (THE REAVER, the host's: a guest's hit on it, its parry, its grab refused)
			done = Reaver.guest_op(slot, op, d)
		_:
			done = ShieldBlock.cq(slot, op, d)  # (its shield: the bash, the plates, the Destroyer-class brace)
	cq_done += 1 if done else 0
	if op != "ah" and op != "rh":
		LogBatch.out("SWARM cq: slot %d %s %s" % [slot, op, "done" if done else "nothing to do it to"])


func stomp_under(at: Vector3, p, kinds := ["warrior"], reach := STOMP_R) -> int:
	var n := 0
	for c in near(at, 8.0):
		var k := String(bkind(c))
		if not (k in kinds):
			continue
		if ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or ((_fl[c["id"]] & F_AIR) != 0):
			continue
		var cp: Vector3 = bpos(c)
		var kd: Dictionary = KINDS[k]
		if Vector2(cp.x - at.x, cp.z - at.z).length() > float(kd["r"]) * 0.6 + reach:
			continue
		_crush(c, p, 1 if k == "tank" else 0)
		if ram_log or (Game.sword != null and Game.sword.log_on):
			LogBatch.out("STOMP %s #%d under slot %d's foot" % [k, int(c["id"]), p.slot])
		n += 1
	return n


func clingers_move(slot: int, downed: bool, parts: Dictionary) -> bool:
	var list: Array = latched.get(slot, [])
	if list.is_empty():
		return false
	var counts := []
	counts.resize(CLING_PARTS.size())
	counts.fill(0)
	for c in list:
		counts[int(c.get("part", 0))] += 1
	var moved := false
	for c in list:
		var pi := int(c.get("part", 0))
		if not c.has("chew_lim"):
			c["chew_lim"] = randf_range(CHEW_STAY.x, CHEW_STAY.y)
		c["chew"] = float(c.get("chew", 0.0)) + 1.0
		if pi == 0:
			continue  # (at the chest: it stays)
		var nm: String = CLING_PARTS[pi]
		var gone := parts.has(nm) and float(parts[nm]) <= 0.0
		var to := -1
		if downed and counts[0] < LastResort.TANK_SLOTS and (gone or float(c["chew"]) >= float(c["chew_lim"])):
			to = 0
		elif gone:
			var opts := []
			for k in range(1, CLING_PARTS.size()):
				var kn: String = CLING_PARTS[k]
				if k != pi and counts[k] < int(CLING_CAP[k]) and (not parts.has(kn) or float(parts[kn]) > 0.0):
					opts.append(k)
			to = opts[randi() % opts.size()] if not opts.is_empty() else 0
		if to >= 0 and to != pi:
			counts[pi] -= 1
			counts[to] += 1
			c["part"] = to
			c["chew"] = 0.0
			c["chew_lim"] = randf_range(CHEW_STAY.x, CHEW_STAY.y)
			moved = true
			if ram_log or _move_log:
				LogBatch.out("CLINGER #%d on slot %d: %s -> %s%s" % [int(c["id"]), slot, nm, CLING_PARTS[to], " (its part gone)" if gone else ""])
	if moved:
		latched_changed.emit(slot, list.size())
	return moved
