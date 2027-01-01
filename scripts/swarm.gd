class_name Swarm
extends "res://scripts/swarm_debug.gd"
## The BETA. Each formation moves as one blob, and its creatures are MultiMeshes grounded and
## animated in the shader: thousands for the price of a few draw calls. Creatures that come
## within ACTIVE_R of the player break off and become individuals: they hunt, leap, bite,
## charge, and can be shot. They die easily (apart from the Destroyer); the danger is numbers.
##
## The demo: three advance waves straddling the highway, then the main herd with four
## Laser-class buried at its centre. A mission can bring its own formations instead (the
## "formations" list in data/missions/<id>.json): a formation with a "nest" index belongs to one
## of an operation's Laser-class nests, and "asleep" ones are hidden and not simulated at all
## until the operation wakes them (wake_nest) as the wing approaches.
##
## The dead: every kind in CORPSE_MESHES leaves a prebuilt damaged corpse mesh (flat, parts blown
## off and left out: BetaMeshes.tank_dead, BetaMeshes.corpse_variant), drawn in its formation's
## corpse chunk for that cell and variant (see CORPSE_MESHES). Which variant: _corpse_variant, by
## how it died (the weapon: hit_cause -> c["dk"]; the hit's direction: c["dd"]; the killing
## blow's damage: c["kd"]) where this machine knows it, else the id's hash.
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/swarm.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   swarm_debug.gd  parity checks, herd/vat test tools, logs, profiling, latch/leap/claw tests, thread verify
##   swarm_net.gd  snapshots, client prediction and puppets, blob sync, remote hits
##   swarm_api.gd  queries other systems call (near, nearest, destroyer_*, lasers_alive) and the story API (story_bring, move_formation, revive, prey)
##   swarm_core.gd  the BETA themselves: activation, the attention budget, behaviour (herd, Destroyer charge, Tank leap/cling, Grappler claws and swing), separation and slots, animation, trace, shields, mass fire, hand grabs
##   swarm_damage.gd  hits, weak points, Destroyer armour zones, death, corpses, tumble/bury/sink, shake-off and release
##   swarm_chunks.gd  MultiMesh chunks, the 32 m grid, placing/hiding, chunk LOD, crowd LOD and zoom; pure Destroyer gait/hash statics
##   swarm_state.gd  every member variable, constant, enum, signal and inner class
##   (engine base: Node3D)



func _process(delta: float) -> void:
	hit_cause = CAUSE_NONE  # (a caller that set it and didn't put it back: not past this frame)
	hit_sword = false
	_bt = fmod(_bt + delta, BT_WRAP)
	RenderingServer.global_shader_parameter_set("beta_t", _bt)
	if _fall_i < _falling.size() or _fall_di < _falling_d.size() or _fall_ddi < _falling_dd.size() or _fade_i < _fading.size():
		_settle_falls()
	if _herd_cam > 0.0:
		_herd_camera()
	if _bdump_at >= 0.0:
		_bdump_t += delta
		if _bdump_t >= _bdump_at:
			_beta_dump()


## (--beta-dump=<file>[,<seconds>]: every live BETA's x, z, kind, formation and whether that formation is asleep written to <file> as CSV that many
## seconds in (default 3), then the run quits. For the density maps, tools/beta_density_map.py.)
var _bdump_at := -1.0
var _bdump_t := 0.0
var _bdump_path := ""
func _ready_bdump() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--beta-dump="):
			var p := a.substr(12).split(",")
			_bdump_path = p[0]
			_bdump_at = float(p[1]) if p.size() > 1 else 3.0
func _beta_dump() -> void:
	_bdump_at = -1.0
	var f := FileAccess.open(_bdump_path, FileAccess.WRITE)
	f.store_line("x,z,kind,blob,asleep")
	var n := 0
	for c in creatures:
		if not balive(c):
			continue
		var p: Vector3 = bpos(c)
		if not bdet_or(c, false):
			var bp: Vector3 = blobs[bblob(c)]["pos"]
			var off: Vector3 = boff(c)
			p = Vector3(bp.x + off.x, 0, bp.z + off.z)
		f.store_line("%.1f,%.1f,%s,%d,%d" % [p.x, p.z, bkind(c), int(bblob(c)), 1 if blobs[bblob(c)].get("asleep", false) else 0])
		n += 1
	f.close()
	print("BETA DUMP %d -> %s" % [n, _bdump_path])
	get_tree().quit()


## A new creature's traits into its numbers (hp, speed, flinch, role, a lost claw) and its seed.
func _apply_traits(c: Dictionary) -> void:
	var id := int(c["id"])
	var k: String = bkind(c)
	var code := _traits(id, k)
	var mat := float(code & 7) / 7.0
	var dmg := (code >> 3) & 1 == 1
	var limb := (code >> 4) & 1 == 1
	var env := (code >> 6) & 7
	var fresh := mat < 0.2
	var old := mat > 0.8
	_ph[c["id"]] = float(id) + (float(code) + 0.5) / 512.0
	c["vq"] = code
	var hp := 1.0
	var spd := 1.0 + 0.16 * (_vh(id, 11.3) - 0.5)
	if fresh:
		hp *= 0.85
		spd *= 1.08
	elif old:
		hp *= 1.25
		spd *= 0.93
	if dmg:
		hp *= 0.65
		spd *= 0.82 if limb else 0.9
	if env == 1 or env == 6:
		hp *= 1.1  # (the char's crust)
	elif env == 3:
		spd *= 0.94  # (the mud's weight)
	set_bhp(c, float(bhp(c)) * hp)
	var role := ROLE_NONE
	var rr := _vh(id, 15.1)
	if k == "tank":
		role = ROLE_SPEAR if rr < 0.15 else (ROLE_FLANK if rr < 0.4 else (ROLE_HANG if rr < 0.55 else ROLE_NONE))
	elif k == "warrior":
		role = ROLE_SPEAR if rr < 0.15 else (ROLE_FLANK if rr < 0.4 else ROLE_NONE)
	elif k == "grappler":
		role = ROLE_SPEAR if rr < 0.2 else (ROLE_FLANK if rr < 0.45 else ROLE_NONE)
	if role == ROLE_SPEAR:
		spd *= 1.12
	_vspd[id] = spd
	_vrole[id] = role
	_vnf[id] = 1 if _vh(id, 13.7) < (0.15 + (0.3 if old else 0.0)) else 0
	if limb and k == "grappler":
		var side := (code >> 5) & 1 == 1
		_cl[c["id"]] = CLAW_BIT_R if side else CLAW_BIT_L  # (a claw lost before it came: its stump, its weaker attacks)
		c["chl"] = 0.0 if not side else CLAW_HP
		c["chr"] = 0.0 if side else CLAW_HP


func _ready() -> void:
	if _cur != null and is_instance_valid(_cur) and _cur != self and _cur.is_inside_tree():
		LogBatch.out("STORE: a second Swarm made while another lives: the record accessors (Swarm.bpos ...) follow the new one")
	_cur = self  # (THE BETA STORE, swarm_state.gd: the static accessors' swarm)
	_ready_bdump()
	if stall_watch != null:
		stall_watch.markers(self)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--swarm-hash="):
			_hash_at = int(a.substr(13))
	for a in OS.get_cmdline_user_args():
		if a == "--herdcam" or a.begins_with("--herdcam="):
			var hv := a.substr(10) if a.length() > 10 else ""
			_herd_cam = float(hv.get_slice(":", 0)) if hv != "" else 650.0
			_herd_back = float(hv.get_slice(":", 1)) if ":" in hv else 0.0
		if a.begins_with("--corpse-cap="):
			_corpse_cap = maxi(int(a.get_slice("=", 1)), 0)
		if a.begins_with("--draw-split="):  # (tests: who draws what: scripts/draw_split.gd)
			var ds: Node = (load("res://scripts/draw_split.gd") as GDScript).new()
			ds.set("at", float(a.get_slice("=", 1)))
			add_child(ds)
		if a.begins_with("--left-corpses="):
			_lctest = int(a.get_slice("=", 1))
		if a.begins_with("--corpses="):
			var cv := a.substr(10)
			_ctest = int(cv.get_slice("@", 0))
			if "@" in cv:
				_ctest_t = float(cv.get_slice("@", 1))
	for k in KIND_I:
		_kspeed.append(0.0)
		_kr.append(0.0)
		_kh.append(0.0)
		_kturn.append(0.0)
	for k in KIND_I:
		_kturn[KIND_I[k]] = deg_to_rad(float(TURN_DEG[k]))
		_kspeed[KIND_I[k]] = float(KINDS[k]["speed"])
		_kr[KIND_I[k]] = float(KINDS[k]["r"])
		_kh[KIND_I[k]] = float(KINDS[k]["h"])
	_spire = HiveSpireShape.foot()  # (null: no Hive's spire on this map)
	_th = Terrain.heights  # the zone is set before the swarm is built (main.gd)
	_tflat = Terrain.flat
	_tfarm = Terrain.farm
	_trelief = Terrain.relief_on
	_road = PackedFloat32Array([Terrain.road_a1, Terrain.road_p1, Terrain.road_a2, Terrain.road_p2, Terrain.road_ph, Terrain.road_x0])
	assert(T_N == Terrain.N and T_HALF == Terrain.HALF and T_CELL == Terrain.CELL)
	var near := {"tank": BetaMeshes.tank(), "warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(),
		"destroyer": BetaMeshes.destroyer(), "laser": BetaMeshes.laser()}
	_swing_mesh = near["grappler"]  # (a swinging Grappler's own instance: the full mesh, made here, not at the first swing mid-fight)
	if Game.mid_lod:
		for k in near:
			if (near[k] as ArrayMesh).has_meta("vat_lod_idx"):
				continue  # (the Blender Destroyer and Grappler bring their own LODs: tools/vat_import.gd --lods)
			near[k] = MeshLod.with_mid(near[k], float(MID_LOD_SHARE.get(k, 0.35)), float(KINDS_MODEL[k]["leg"]))
	# Corpse meshes (CORPSE_MESHES): [near (with its mid LOD), far] per variant.
	# (Their mid LOD switches where the live mesh's does: a flat corpse's own key would keep its
	# full mesh out much further.)
	_dead_root = Node3D.new()
	_dead_root.name = "Corpses"
	add_child(_dead_root)
	for k in CORPSE_MESHES:
		var vs := []
		var key := float((near[k] as ArrayMesh).get_meta("lod_stats", [0, 0, -1.0])[2]) if Game.mid_lod else -1.0
		for v in range(1, int(CORPSE_MESHES[k]) + 1):
			# (built once a session: the same meshes every mission; ~1.4 s of each mission's load. A copy of the
			# pair: the far stand-in is joined to its own copy of it below.)
			var ck := "%s|%d|%s|%s|%s" % [k, v, Game.mid_lod, Swarm.new_look, key]
			if not _corpse_cache.has(ck):
				var built := _corpse_meshes(k, v)
				if Game.mid_lod:
					built[0] = MeshLod.with_mid(built[0], float(MID_LOD_SHARE.get(k, 0.35)), -INF, 1.0, key)
				_corpse_cache[ck] = built
			vs.append((_corpse_cache[ck] as Array).duplicate())
		_dead_mesh[k] = vs
		# Far off, all of a kind's dead are drawn as one: its cheapest variant (MV_FAR).
		var best := 0
		for i in vs.size():
			if _tri_count(vs[i][0]) < _tri_count(vs[best][0]):
				best = i
		_far_dead[k] = vs[best]
	var far := {
		"tank": BetaMeshes.tank_far(),
		"warrior": BetaMeshes.soldier_far(),
		"grappler": BetaMeshes.grappler_far(),
		"destroyer": BetaMeshes.destroyer_far(),
		"laser": BetaMeshes.laser_far(),
	}
	# One mesh per chunk draws every level of detail (MeshLod.with_far): the far stand-in rides in
	# the near mesh's vertex buffer as its last LOD, so a chunk keeps one MultiMesh, not a near and
	# a far copy written twice (see _new_chunk). The whole-formation boxes keep the plain far mesh.
	# (the far stand-ins indexed first: SurfaceTool's flat boxes repeat every corner per triangle)
	for k in far:
		far[k] = MeshLod.welded(far[k])
	for k in near:
		near[k] = MeshLod.with_far(near[k], far[k])
	for k in _dead_mesh:
		for pair in _dead_mesh[k]:
			pair[0] = MeshLod.with_far(pair[0], MeshLod.welded(pair[1]))
	_near_mesh = near
	_far_mesh = far
	var mats := _mats
	for k in KINDS:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/swarm.gdshader")
		m.set_shader_parameter("scuttle_speed", KINDS[k]["scuttle"])
		m.set_shader_parameter("leg_height", KINDS_MODEL[k]["leg"])
		m.set_shader_parameter("kind_k", float(SIZE_K.get(k, 1.0)))
		if k == "warrior":
			var rig := BetaMeshes.soldier_rig()  # (its pivots: the new look's reach, strike and death)
			for rp in rig:
				m.set_shader_parameter(rp, rig[rp])
		m.set_shader_parameter("stride_len", KINDS_MODEL[k]["stride"])
		m.set_shader_parameter("body_h", KINDS_MODEL[k]["h"])
		for sp in SHADER_EXTRA.get(k, {}):
			m.set_shader_parameter(sp, SHADER_EXTRA[k][sp])
		if "--beta-plain" in OS.get_cmdline_user_args():
			m.set_shader_parameter("beta_plain", 1.0)  # (every individual as its texture: swarm.gdshader beta_plain)
		if k == "tank":
			BetaMeshes.tank_setup(m)  # (the v2 Tank-class: its texture, VAT and pivots; nothing for the old look)
			m.set_shader_parameter("tank_speed", KINDS[k]["speed"])
		if k == "destroyer":
			BetaMeshes.d_vat_material(m)
		if k == "laser":
			BetaMeshes.laser_setup(m)  # (the v2 Laser-class: its texture, VAT, legs; nothing for the old look)
		if k == "grappler":
			BetaMeshes.grappler_setup(m)  # (the v2: its VAT, refitted pivots, mouth; nothing for the old look)
		if k == "warrior":
			BetaMeshes.soldier_setup(m)  # (the v2 Soldier-class: its texture, VAT, pivots, mouth; nothing for the old look)
			m.set_shader_parameter("soldier_speed", float(KINDS[k]["speed"]) * speed_k)
		mats[k] = m
		if CORPSE_MESHES.has(k):
			var dm := m.duplicate() as ShaderMaterial
			dm.set_shader_parameter("corpse_kind", 4)
			mats[k + "_dead"] = dm
	# A herd's dust (the Developer 2026-11-15: "much lighter": it was a big opaque brown blob over every herd): a thin,
	# pale, ground-hugging haze and kicked-up trails, see-through, shaders/herd_dust.gdshader (turned about the vertical,
	# densest at the ground and soft on it, gone in among it, thinner with distance and from above). One material.
	var dust_mat := ShaderMaterial.new()
	dust_mat.shader = load("res://shaders/herd_dust.gdshader")
	dust_mat.set_shader_parameter("noise_tex", load("res://assets/fx/smoke_atlas.png"))
	var dust_quad := _dust_band_mesh()  # (each band's width and height its instance scale)

	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var forms := formations_for(Game.mission_id)
	var cls_on := _cls_setup(forms)  # (NEW BETA CLASSES: a mod's, scripts/beta_classes.gd)
	for f in forms:
		var z := float(f["z"])
		# "x" is an offset from the highway; "wx" an absolute world x (off-road formations).
		var c := Vector3(float(f["wx"]) if f.has("wx") else Terrain.road_x(z) + float(f["x"]), 0.0, z)
		var rx := float(f["rx"])
		var rz := float(f["rz"])
		# "pack": m, body to body (the Developer 2026-12-13: "very closely packed, almost shoulder to shoulder"): its small
		# kinds stand in a block, staggered rows that far apart with a little jitter, not scattered over rx x rz (pack_layout).
		var pack := PackedVector2Array()
		if f.has("pack"):
			pack = pack_layout(int(f["count"]), float(f["pack"]), 4231 + blobs.size())
			rx = 0.0
			for q in pack:
				rx = maxf(rx, maxf(absf(q.x), absf(q.y)))
			rz = rx
		elif not f.has("lasers") and not bool(f.get("line", false)):
			# (THE LOOSER HERD, the Developer 2026-11-05: "herds can be more spread out in general when attacking not super
			# clustered together": every herd's mass laid out over FORM_SPREAD x the ground it asked for; a Laser-class
			# group and a line's wave keep theirs)
			rx *= FORM_SPREAD
			rz *= FORM_SPREAD
		# "column": [x, z, length]: not a blob but a stream, a wave rolling up on (x, z): rx wide,
		# `length` deep, its front at the formation's centre and the rest trailing back from it
		# (thickest at the front). The formation's own bounds become the column's.
		var col_back := Vector3.ZERO
		var col_len := 0.0
		var col_w := 0.0
		if f.has("column"):
			var cf: Array = f["column"]
			col_back = Vector3(c.x - float(cf[0]), 0, c.z - float(cf[1])).normalized()
			col_len = float(cf[2])
			col_w = rx
			var sd := Vector3(-col_back.z, 0, col_back.x)
			rx = absf(sd.x) * col_w + absf(col_back.x) * col_len
			rz = absf(sd.z) * col_w + absf(col_back.z) * col_len
		var node := Node3D.new()
		add_child(node)
		var blob := {"node": node, "pos": c, "vel": Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(8, 12) if not f.has("lasers") else 4.0),
			"rx": rx, "rz": rz, "ext": Vector2(rx, rz), "er": maxf(rx, rz),  # ("ext", "er": THE REAL EXTENT, swarm_state.gd)
			"creatures": [], "dest": [], "pending": [], "engaged": false, "pinned": [],
			"nest": int(f.get("nest", -1)), "asleep": bool(f.get("asleep", false)), "line": bool(f.get("line", false)),
			"unreported": bool(f.get("unreported", false)),  # (a Laser-class group nobody has reported: LaserNet.blob_confirmed)
			"lurk": bool(f.get("lurk", false)) and bool(f.get("asleep", false)),  # (see unlurk)
			"late": float(f.get("late", -1.0)),  # (THE LATE LASER-CLASS: WaveDirector._late_tick brings it in that long into the kill)
			"hidden": bool(f.get("hidden", false))}  # (SEARCH AND DESTROY: on nobody's sensors (radar, tactical map) until found: set_hidden)
		if col_len > 0.0:
			blob["column"] = col_back  # (the story keeps it rolling till its head reaches the wing)
		# The way its mass faces (yaw): down +z, a column up its own way. Turned to the way it
		# really travels once it rolls (_face_travel).
		# "face": [dx, dz], the way it will travel when that isn't south (THE SAKAIGAWA LINE's BETA come from the west:
		# SortieGen sets it from the zone's front_dir): its Destroyer-class out on that edge, the mass facing that way.
		var face_v := Vector2(0, 1)
		if f.get("face") is Array and (f["face"] as Array).size() >= 2 and Vector2(float(f["face"][0]), float(f["face"][1])).length() > 0.1:
			face_v = Vector2(float(f["face"][0]), float(f["face"][1])).normalized()
		var face_yaw := atan2(-face_v.x, -face_v.y)  # (south: PI)
		blob["hd"] = atan2(col_back.x, col_back.z) if col_len > 0.0 else face_yaw
		blob["rz_m"] = float(f.get("rz", 0.0)) * (FORM_SPREAD if not f.has("lasers") else 1.0)  # (its depth on the ground: SeawallSite.formation_stop)
		if f.has("wake_r") and bool(f.get("asleep", false)):
			blob["wake_r"] = float(f["wake_r"])  # (asleep till a pilot's this near: _wake_if_near)
		if f.has("drift"):
			blob["vel"] = Vector3(0, 0, float(f["drift"]))  # a nest holds its ground
		if f.has("heading"):
			# Advancing some other way than south (deg, a Godot yaw: 0 north, 90 WEST, -90 east).
			var hd := deg_to_rad(float(f["heading"]))
			blob["vel"] = Vector3(-sin(hd), 0, -cos(hd)) * Vector2(blob["vel"].x, blob["vel"].z).length()
		if bool(f.get("keep_pace", false)):
			blob["keep_pace"] = true  # (a march across the map: never slowed by a pilot near, only its broken-off ones leave it)
		if bool(f.get("ashore", false)):
			blob["ashore"] = true  # out of the sea: it walks on, engaged or not, till it's on dry land
		if blob["asleep"]:
			# Never simulated until woken: place it now, out of sight.
			blob["pos"] = Vector3(c.x, Terrain.height(c.x, c.z), c.z)
			node.position = Vector3(c.x, 0.0, c.z)
			# ("shown": drawn where it stands all the same: a crossing wave of the broad front, in the
			# line before it wakes; SortieGen._wave_line)
			node.visible = bool(f.get("shown", false))
		var bi := blobs.size()
		blobs.append(blob)
		blob["chunks"] = {}
		var count := int(f["count"])
		var plan := []
		for k in f["mix"]:
			for i in int(count * float(f["mix"][k])):
				plan.append(k)
		for i in int(f.get("lasers", 0)):
			plan.append("laser")
		var d_offs := PackedVector2Array()  # (the Destroyers' offsets: the herd's dust, below)
		var by_kind := {}
		for k in plan:
			by_kind[k] = by_kind.get(k, 0) + 1
		blob["tall"] = by_kind.has("grappler") or by_kind.has("destroyer")  # (trace_mass: bodies standing over MASS_H)
		for k in by_kind:
			var list: Array = []
			# Destroyers lead the formation as a stampede across its front (herd_layout: a ragged
			# head, knots, stragglers; never rows). The ground it covers is what the old drilled
			# lines took: in a blob, as many rows' depth as kept them well over D_SPACING apart
			# across the width; in a stream, 24 m of depth each.
			var n_d: int = by_kind[k]
			var rows := maxi(1, ceili(D_SPACING * 1.9 * n_d / (2.0 * rx * 0.85)))
			var herd := PackedVector2Array()
			if k == "destroyer":
				var hw := (col_w if col_len > 0.0 else rx) * 0.85
				herd = herd_layout(n_d, hw, 24.0 * n_d + 8.0 if col_len > 0.0 else rows * 34.0 - 26.0, 7919 * (bi + 1) + n_d)
			var cp := _cls_plan(f, k, n_d) if cls_on else PackedByteArray()
			for i in by_kind[k]:
				var off: Vector3
				if col_len > 0.0:
					var side := Vector3(-col_back.z, 0, col_back.x)
					var u: float
					var v: float
					if k == "destroyer":
						rng.randf()  # (the draws the old lines took: the rest of the herd lies as it did)
						rng.randf()
						u = herd[i].x  # (at the head of the wave)
						v = 10.0 + herd[i].y
					elif k == "laser":
						u = rng.randf_range(-1.0, 1.0) * float(f.get("laser_spread", 70.0))
						v = col_len * 0.7 + rng.randf_range(0.0, 60.0)
					else:
						u = rng.randf_range(-1.0, 1.0) * col_w * (0.75 + 0.25 * rng.randf())
						v = col_len * pow(rng.randf(), 1.35)
					off = side * u + col_back * v
				elif k == "destroyer":
					rng.randf()  # (as above)
					rng.randf()
					# Ahead of the blob's curved front edge (+z), its head where the old last row was.
					var fx := clampf(herd[i].x / (rx * 0.85), -1.0, 1.0)
					off = Vector3(herd[i].x, 0.0, rz * sqrt(1.0 - fx * fx * 0.72) + 26.0 + (rows - 1) * 34.0 - herd[i].y)
					if f.has("face"):  # (the front edge turned to the way it travels)
						off = Vector3(face_v.y * off.x + face_v.x * off.z, 0.0, -face_v.x * off.x + face_v.y * off.z)
				elif k == "laser":
					var spread := float(f.get("laser_spread", 70.0))
					off = Vector3(rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
				elif not pack.is_empty():
					off = Vector3(pack[i].x, 0.0, pack[i].y)
				else:
					var a := rng.randf() * TAU
					var r := sqrt(rng.randf()) * (0.7 + 0.3 * rng.randf())
					off = Vector3(cos(a) * rx * r, 0.0, sin(a) * rz * r)
				if _spire != null:
					off = _spire.clear(c, off)  # (its place in a Hive's spire: out at the rock's face)
				var yaw := face_yaw + rng.randf_range(-0.4, 0.4)
				var yj := yaw - face_yaw  # (its own turn off the way the mass goes: kept when the mass turns, _face_mass)
				if col_len > 0.0:
					yj *= 0.5
					yaw = atan2(col_back.x, col_back.z) + yj  # facing up the column's way
				elif k == "destroyer":
					# Lines face the way the formation advances (a nest at rest: down +z).
					var bv: Vector3 = blob["vel"]
					yj *= 0.08
					yaw = (atan2(-bv.x, -bv.z) if Vector2(bv.x, bv.z).length() > 0.5 else face_yaw) + yj
				if k == "destroyer":
					d_offs.append(Vector2(off.x, off.z))
				var cd0 := rng.randf_range(0.0, 1.0)
				var cr := {"yj": yj, "id": creatures.size(), "_b": true}  # ("_b": THE MARKER of a real record, swarm_state.gd)
				_soa_add(cr, cd0, c + off, yaw, float(KINDS[k]["hp"]), k, bi, off, float(i))
				_apply_traits(cr)
				if cls_on:
					_cls.append(0 if cp.is_empty() else cp[i])
					if _cls[cr["id"]] != 0:
						_cls_apply(cr["id"])
				list.append(cr)
				creatures.append(cr)
				blob["creatures"].append(cr)
				if k == "destroyer":
					blob["dest"].append(cr)  # (its Destroyer-class: destroyer_ahead reads these, not the whole formation)
				blob["pending"].append(cr)
				if k == "laser":
					if blob["lurk"]:
						_lurking.append(cr)  # (not a Laser-class anyone can know of until unlurk)
					else:
						lasers.append(cr)
			if _herd_log and k == "destroyer":
				_herd_stat(list, col_back if col_len > 0.0 else Vector3(0, 0, -1), bi, 0.0 if col_len > 0.0 else rx, rz)
			if cp.is_empty():
				_form_draw(blob, k, list, rx, rz)
			else:
				# (a mod's classes among them: each drawn apart, with its own material)
				var by_dk := {}
				for cr in list:
					var dk := _dk(cr["id"])
					if not by_dk.has(dk):
						by_dk[dk] = []
					(by_dk[dk] as Array).append(cr)
				for dk in by_dk:
					_form_draw(blob, dk, by_dk[dk], rx, rz)
		# The formation's dust: one MultiMesh of low bands (x, z, lift, width, height per band; DUST_STRIDE).
		var dust := PackedFloat32Array()
		# (a formation's "dust": a scale, 1 the default, 0 none; THE SEA's small bands 0.3: fewer, smaller bands, or 36
		# of them raise one wall down the valley that hides the sea itself)
		var dk := float(f.get("dust", 1.0))
		var dsz := 0.45 + 0.55 * clampf(dk, 0.0, 1.0)
		# The haze across the herd: wide, low bands (every other draw: the draws themselves kept, so every formation
		# after this one is laid out as it always was)
		for k in (7 if not f.has("lasers") else 14) if dk >= 1.0 else maxi(int(round(7.0 * dk)), 1 if dk > 0.0 else 0):
			var s := rng.randf_range(280, 520) * dsz
			var dx := rng.randf_range(-rx, rx) * 0.7
			var dz := rng.randf_range(-rz, rz) * 0.7
			if col_len > 0.0:  # (along the stream)
				var dv := col_back * rng.randf_range(0.0, col_len) + Vector3(-col_back.z, 0, col_back.x) * rng.randf_range(-col_w, col_w) * 0.6
				dx = dv.x
				dz = dv.z
			if k % 2 == 1:
				continue
			var hh := s * DUST_HAZE_H
			dust.append_array([dx, dz, hh * 0.22, s, hh])
		# The trails kicked up behind and round it: shorter, a little taller (a stream's behind its tail; a mass's round
		# its edges)
		var drng := RandomNumberGenerator.new()  # (its own: the formations' own draws stay as they were)
		drng.seed = hash(Vector2(c.x, c.z))
		for k in int(ceil(0.6 * float((6 if not f.has("lasers") else 12) if dk >= 1.0 else maxi(int(round(6.0 * dk)), 1 if dk > 0.0 else 0)))):
			var s := drng.randf_range(140, 260) * dsz
			var a := drng.randf_range(0.0, TAU)
			var r := drng.randf_range(0.65, 1.05)
			var dx := sin(a) * rx * r
			var dz := cos(a) * rz * r
			if col_len > 0.0:
				var dv := col_back * col_len * drng.randf_range(0.55, 1.1) + Vector3(-col_back.z, 0, col_back.x) * drng.randf_range(-col_w, col_w) * 0.7
				dx = dv.x
				dz = dv.z
			var hh := s * DUST_TRAIL_H
			dust.append_array([dx, dz, hh * 0.28, s * 1.2, hh])
		dust.append_array(_herd_dust(d_offs))
		var dmm := MultiMesh.new()
		dmm.transform_format = MultiMesh.TRANSFORM_3D
		dmm.mesh = dust_quad
		dmm.instance_count = dust.size() / DUST_STRIDE
		var dmi := MultiMeshInstance3D.new()
		dmi.multimesh = dmm
		dmi.material_override = dust_mat
		dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dmi.custom_aabb = AABB(Vector3(-rx - 500, -300, -rz - 500), Vector3(rx * 2 + 1000, 900, rz * 2 + 1000))
		dmi.set_meta("lift", true)  # (training clears the dust: it looks for this)
		node.add_child(dmi)
		blob["dust"] = dust
		blob["dust_mi"] = dmi
		_dust_follow(blob)
	if cls_on:
		_cls_log()
	update(0.0, [])


## A formation's `list` of one kind (or one mod class: k its draw key), drawn: its far boxes and its chunks.
func _form_draw(blob: Dictionary, k: String, list: Array, rx: float, rz: float) -> void:
	# Seen from far off, the formation is one box MultiMesh per kind (all of them, slot
	# c["fi"]); closer in, CHUNK-sized cells each with a near/far pair (see _new_chunk).
	var ffar := MultiMesh.new()
	ffar.transform_format = MultiMesh.TRANSFORM_3D
	ffar.use_custom_data = true
	ffar.mesh = _far_mesh[k]
	ffar.instance_count = list.size()
	for i in list.size():
		var cr: Dictionary = list[i]
		ffar.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(byaw(cr))), boff(cr)))
		ffar.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, float(_ph[cr["id"]])))
		_ffv[cr["id"]] = ffar
		_fi[cr["id"]] = i
	var fmi := MultiMeshInstance3D.new()
	fmi.multimesh = ffar
	fmi.material_override = _mats[k]
	fmi.custom_aabb = AABB(Vector3(-rx - 300, -400, -rz - 300), Vector3(rx * 2 + 600, 1200, rz * 2 + 600))
	fmi.visibility_range_begin = _lod_mid + maxf(rx, rz) + CHUNK
	fmi.set_meta("reach", maxf(rx, rz) + CHUNK)
	var ext := Vector2(rx, rz)  # (the formation's own extent, every member's place in it: chunks outside it are "out", _chunk_out)
	for cr in list:
		var o: Vector3 = boff(cr)
		ext = ext.max(Vector2(absf(o.x), absf(o.z)))
		blob["er"] = maxf(blob["er"], Vector2(o.x, o.z).length())
	blob["ext"] = (blob["ext"] as Vector2).max(ext)
	fmi.set_meta("ext", ext)
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(blob["node"] as Node3D).add_child(fmi)
	blob["ffar_" + k] = fmi
	var cells := {}
	for cr in list:
		var off: Vector3 = boff(cr)
		var cell := Vector2i(floori(off.x / CHUNK), floori(off.z / CHUNK))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(cr)
	for cell in cells:
		blob["chunks"][_chunk_key(cell, k, 0)] = _new_chunk(blob, k, cell, cells[cell])


func _exit_tree() -> void:
	_par_report()
	if _store_check:
		_store_scan()
		LogBatch.out("STORE CHECK %s: %d scans of %d records, %d with a stored key (%s)%s" % ["PASS" if _store_bad == 0 and _store_n > 0 else "FAIL", _store_n, creatures.size(), _store_bad, ", ".join(_STORE_KEYS),
			("; first: " + _store_first) if _store_first != "" else ""])
	if _cur == self:
		_cur = null
	if _tr_par:
		LogBatch.out("TRACE PARITY %s: %d traces and %d mass traces compared (%d hits), %d different%s" % [
			"PASS" if _tr_pn[2] == 0 and _tr_pn[0] > 0 else "FAIL", _tr_pn[0], _tr_pn[3], _tr_pn[1], _tr_pn[2], ("; first: " + _tr_pfirst) if _tr_pfirst != "" else ""])
	if stall_watch != null:
		stall_watch.finish()
	if _dgoal_check:
		# (THE GENERAL ATTACK: of the vanguard goals given, how many were a pilot's; THE NO POP-IN: formations drawn close)
		var share := float(_dg_s[1]) / maxf(_dg_s[0], 1.0)
		LogBatch.out("DGOAL CHECK %s: Destroyer-class within %.0f m of a human, sampled once a second: %d, after a human %d (%.0f %%, at most %.0f %%); vanguard goals given: %d the objective (the line, an allied unit), %d a pilot" % [
			"PASS" if share <= DG_PILOT_MAX and _dg_s[0] > 0 else "FAIL", D_VANGUARD_R, _dg_s[0], _dg_s[1], share * 100.0, DG_PILOT_MAX * 100.0, _dg_n[0], _dg_n[1]])
		LogBatch.out("POPIN CHECK %s: %d formations came into sight inside %.0f m of a human (%d put further out)" % [
			"PASS" if pop_close == 0 else "FAIL", pop_close, POP_CLEAR * POP_FAIL_K, pop_moved])
	if _tverify:
		LogBatch.out("SWARM THREAD VERIFY %s: %d threaded passes, %d formation scans compared with the main thread's, %d different" % [
			"PASS" if _tv[2] == 0 and _tv[0] > 0 else "FAIL", _tv[0], _tv[1], _tv[2]])
	if _mt_on and _nx != null and (_tverify or Hitch.on):
		var ms: Dictionary = _nx.mt_stats()
		if _tverify:
			LogBatch.out("SWARM MT VERIFY %s: %d C++ passes, %d split over threads, %d run again on one thread and compared, %d different%s (%d BETA, %d left to the main thread, %d queued calls)" % [
				"PASS" if int(ms["different"]) == 0 and int(ms["verified"]) > 0 else "FAIL", ms["passes"], ms["split"], ms["verified"], ms["different"],
				("; first: " + String(ms["first"])) if String(ms["first"]) != "" else "", ms["betas"], ms["deferred"], ms["ops"]])
		var np := maxf(float(ms["passes"]), 1.0)
		LogBatch.out("SWARM MT: %d passes, a pass: %.1f ranges (%.0f %% worked by the main thread), the ranges' own time %.0f us over the threads, the main thread %.0f us working ranges + %.0f us waiting for the rest; %d BETA, %d left to the main thread, %d queued calls" % [
			ms["passes"], float(ms["ranges"]) / np, 100.0 * float(ms["ranges_main"]) / maxf(float(ms["ranges"]), 1.0), float(ms["work_us"]) / np, float(ms["take_us"]) / np, float(ms["wait_us"]) / np,
			ms["betas"], ms["deferred"], ms["ops"]])
	_chv.fill(null)  # (STAGE 4: each creature's chunk, was c["ch"])
	for b in blobs:
		b.erase("chunks")
	_dead_chunks.clear()
	_dead_cells.clear()


## --swarm-parity, the separation: the native pass in a shadow on the same state, put back, then the GDScript's.
func _par_separate(dt: float) -> void:
	_nx.begin_tick()
	var who: Array = []
	var seen := {}
	for l in [_sep_g, _dact, _danc, _sep_t]:
		for c: Dictionary in l:
			if not seen.has(c["id"]):
				seen[c["id"]] = true
				who.append(c)
	var snaps: Array = []
	var psnaps := PackedVector3Array()  # (their rows of the store: the shadow moves them too)
	var ysnaps := PackedFloat32Array()
	var vsnaps := PackedFloat64Array()
	var vhsnaps := PackedByteArray()
	for c: Dictionary in who:
		snaps.append(c.duplicate())
		psnaps.append(_pos[c["id"]])
		ysnaps.append(_yaw[c["id"]])
		vsnaps.append(_v[c["id"]])
		vhsnaps.append(_vhas[c["id"]])
	var cnt := [d_contacts, d_inside]
	_nx.separate_shadow(dt)
	var got: Array = []
	for c: Dictionary in who:
		got.append([bpos(c), _v[c["id"]], c.get("dbk"), c.get("dsd")])
	var got_cnt := [d_contacts, d_inside, _sep_pairs]
	for i in who.size():
		(who[i] as Dictionary).clear()
		(who[i] as Dictionary).merge(snaps[i])
		_pos[(who[i] as Dictionary)["id"]] = psnaps[i]
		_yaw[(who[i] as Dictionary)["id"]] = ysnaps[i]
		_v[(who[i] as Dictionary)["id"]] = vsnaps[i]
		_vhas[(who[i] as Dictionary)["id"]] = vhsnaps[i]
	d_contacts = cnt[0]
	d_inside = cnt[1]
	_separate(dt)
	_par["sep"] += 1
	for i in who.size():
		var c: Dictionary = who[i]
		var g: Array = got[i]
		if g[0] != bpos(c) or g[1] != _v[c["id"]] or g[2] != c.get("dbk") or g[3] != c.get("dsd"):
			_par_fail("separation #%d %s: native pos %s v %s dbk %s, GDScript pos %s v %s dbk %s" % [c["id"], bkind(c), g[0], g[1], g[2], bpos(c), _v[c["id"]], c.get("dbk")])
			return
	if got_cnt != [d_contacts, d_inside, _sep_pairs]:
		_par_fail("separation counts: native %s, GDScript %s" % [got_cnt, [d_contacts, d_inside, _sep_pairs]])


## --half-ai: the tick the swarm sits out (main.gd): the ones near a human carried on along their last step.
func glide_tick(dt: float) -> void:
	_cur = self
	if native_on and _nx != null and not targets.is_empty():
		var h0 := Hitch.ts()
		_nx.glide(dt)
		Hitch.lap_s("swarm.glide", h0)


## ASLEEP TILL DISTURBED (the lead 2026-12-21, list item 47's follow-up: a GAME OPERATION's placed herd, "WHEN DISTURBED", never woke:
## an asleep formation isn't drawn, simulated or hittable, and only a story cue or an event woke it). A formation with "wake_r"
## (m, from its edge) wakes, its whole nest, when any target (a pilot the BETA hunt) is that near: checked every SLEEP_CHECK s,
## only the asleep ones with the key, against the targets' positions read once a tick. Every machine sees the same pilots, so
## each wakes it as the host does (the host's moving it wakes it on a client anyway: _client_wake).
const SLEEP_CHECK := 0.5
var _sleep_t := 0.0


func _wake_if_near(b: Dictionary) -> void:
	var bp: Vector3 = b["pos"]
	var r := float(b["wake_r"]) + maxf(float(b["rx"]), float(b["rz"]))
	for q in _eng_at:
		if absf(q.x - bp.x) < r and absf(q.z - bp.z) < r and Vector2(q.x - bp.x, q.z - bp.z).length() < r:
			if int(b.get("nest", -1)) >= 0:
				wake_nest(int(b["nest"]))
			else:
				b["asleep"] = false
				(b["node"] as Node3D).visible = true
			return


func update(dt: float, p_targets: Array) -> void:
	_cur = self
	if _store_check and _tick % 300 == 0:
		_store_scan()
	targets = p_targets
	_rails = not _rail_f.is_empty()  # (_nx_start fills it: a Hive's spire to go round, a city's big roads)
	if _rails and "--rails-log" in OS.get_cmdline_user_args() and Engine.get_physics_frames() % 600 == 0:
		LogBatch.out("RAILS: BETA ways %d, the wing's ways %d by rail, %d routes searched, %d sturdy pushes" % [railed + (int(_nx.get_railed()) if _nx != null and _nx.has_method("get_railed") else 0), CityNav.railed, CityNav.routed, d_walled])
	local_hunted = Game.player == null or p_targets.has(Game.player)
	_onlooker = Vector2.INF
	if not local_hunted and Game.player.alive:
		var op: Vector3 = Game.player.sim_pos
		if op.y - Terrain.height(op.x, op.z) < ONLOOKER_UP:
			_onlooker = Vector2(op.x, op.z)
	var h0 := Hitch.ts()  # (--cpuprof / --hitchlog: the tick's parts as swarm.* sections)
	if not _die_q.is_empty():
		_die_q_tick()
	if not _tumbles.is_empty():
		_tumble(dt)
	if _ctest > 0 and authority:
		_corpse_test(dt)
	_rebucket()
	_bury_tick(dt)
	_sink_tick(dt)
	Hitch.lap_s("swarm.rebucket", h0)
	h0 = Hitch.ts()
	var bs := Hitch.on and Hitch.sub
	var bq := 0
	var bus := [0, 0, 0, 0, 0]  # (--cpuprof: swarm.bl.engage, .move, .dust, .face, .repin)
	# (the targets' positions read once a tick, not once per formation; an engaged formation stays engaged: not tested)
	_eng_at.resize(targets.size())
	for i in targets.size():
		_eng_at[i] = targets[i].sim_pos
	_sleep_t -= dt
	var sleep_due := _sleep_t <= 0.0
	if sleep_due:
		_sleep_t = SLEEP_CHECK
	var pk0 := Time.get_ticks_usec() if _sm_on else 0
	if not authority:
		_play_packs(dt)
	for b in blobs:
		if b.get("asleep", false):
			if sleep_due and b.has("wake_r"):
				_wake_if_near(b)  # (a formation asleep till disturbed: wakes when a pilot comes near)
			continue  # a nest the wing hasn't reached yet: not drawn, not simulated
		if bs:
			bq = Time.get_ticks_usec()
		var bp: Vector3 = b["pos"]
		if not b["engaged"]:
			for q in _eng_at:
				if Vector2(q.x - bp.x, q.z - bp.z).length() < ENGAGE_R + float(b["rx"]):
					b["engaged"] = true  # the formation turns on the wing (and slows: ENGAGED_ADVANCE)
		if bs:
			bq = _blap(bus, 0, bq)
		if authority and (b["vel"] as Vector3) != Vector3.ZERO:
			# Engaged, the rest of the herd keeps on slowly where it was going, usually the front line (the Developer 2026-12-06:
			# "stopping doesnt make sense. Have the rest of the herd slowly advance to where they are going"); it used to halt
			# for good, whole walls of the cull's wave stood about while their attackers peeled off. Wading ashore: full pace.
			var k := 1.0 if not b["engaged"] or b.has("keep_pace") or (b.get("ashore", false) and Terrain.water_depth(bp.x, bp.z) > 0.0) else ENGAGED_ADVANCE
			bp += b["vel"] * (dt * k)
			if SeawallSite.current != null:
				bp = SeawallSite.current.formation_stop(b, bp)  # (THE SEAWALL: a formation's mass stops at a standing segment)
			elif _spire != null:
				bp = _spire.round(b, bp)  # (a Hive's spire: its mass goes round it)
		# Only a formation that moved (or was moved: snapshots, training) needs re-grounding.
		var last = b.get("at")
		if last == null or (last as Vector3).x != bp.x or (last as Vector3).z != bp.z:
			bp.y = Terrain.height(bp.x, bp.z)
			b["pos"] = bp
			b["at"] = bp
			var node: Node3D = b["node"]
			node.position = Vector3(bp.x, 0.0, bp.z)
			if not authority:
				b["mvf"] = Engine.get_physics_frames()  # (its puppets standing still are put back in their places: _puppet)
			if bs:
				bq = _blap(bus, 1, bq)
			var da = b.get("dust_at")  # (laid again every DUST_RELAY m, as move_formation: a guest's glide moves it every tick)
			if da == null or Vector2((da as Vector3).x - bp.x, (da as Vector3).z - bp.z).length_squared() > DUST_RELAY * DUST_RELAY:
				b["dust_at"] = bp
				_dust_follow(b)
			if bs:
				bq = _blap(bus, 2, bq)
			_face_travel(b)
			if bs:
				bq = _blap(bus, 3, bq)
			# Instances are drawn in the formation's space: the ones that left the mass (broken
			# off, or dead: corpses stay where they fell) are put back where they really are.
			_repin(b)
			if bs:
				bq = _blap(bus, 4, bq)
		elif bs:
			bq = _blap(bus, 1, bq)
	if bs:
		for k in 5:
			Hitch.add_s(["swarm.bl.engage", "swarm.bl.move", "swarm.bl.dust", "swarm.bl.face", "swarm.bl.repin"][k], bus[k])
	Hitch.lap_s("swarm.blobs", h0)
	if _sm_on and not authority:
		_ps_us += Time.get_ticks_usec() - pk0
		_pack_stat(dt)
	h0 = Hitch.ts()
	_herd_still_tick(dt)
	Hitch.lap_s("swarm.still", h0)
	h0 = Hitch.ts()
	_laser_anim(dt)
	if not _rx.is_empty():
		_react_tick()
	Hitch.lap_s("swarm.react", h0)
	if authority:
		if targets.is_empty():
			_grid_drop()  # (as the per-tick rebuild did: nothing to hunt, nothing in the grid)
			return
		_line_t -= dt
		if _line_t <= 0.0:
			_line_t = LINE_EVERY
			_line_watch()
		var t0 := Time.get_ticks_usec() if _prof_on else 0
		_act_t -= dt
		if _act_t <= 0.0:
			_act_t = ACTIVATE_EVERY
			h0 = Hitch.ts()
			_activate()
			_sep_lists()
			if _dch_log:
				_dcharge_watch(ACTIVATE_EVERY)
			Hitch.lap_s("swarm.activate", h0)
			_act_k = 0
		# (its other two parts a few ticks on, each once a pass: no one tick carries the whole pass)
		_act_k += 1
		var ph := ACT_PHASE / 2 if half_on else ACT_PHASE  # (--half-ai: 6 of its ticks a pass, not 12: at 8 the third part never came)
		if _act_k == ph:
			h0 = Hitch.ts()
			_activate_dormant()
			Hitch.lap_s("swarm.activate", h0)
		elif _act_k == ph * 2:
			h0 = Hitch.ts()
			_activate_forget()
			_d_unjam()
			Hitch.lap_s("swarm.activate", h0)
		var t1 := Time.get_ticks_usec() if _prof_on else 0
		_tick += 1
		if _tick == _hash_at:
			LogBatch.out("SWARM HASH tick %d: %s" % [_tick, state_hash()])
		_herd_t += dt
		if _mt_step:
			_nx.mt_wake()  # (THE GAME ACROSS CORES, --mt-step: the passes' threads woken now: awake by the step, a few lines on)
		_cache_targets()
		_amb_t -= dt
		if _amb_t <= 0.0 and _amb_on:
			_amb_t = AMB_EVERY
			_ambush_scan()
		_bpos.resize(blobs.size())
		for i in blobs.size():
			_bpos[i] = blobs[i]["pos"]
		_attn_t -= dt
		if _attn_t <= 0.0:
			_attn_t = ATTN_EVERY
			h0 = Hitch.ts()
			_attend()
			_shield_pass()  # (THE SHIELDS: their posts)
			_settle_lifts(ATTN_EVERY)
			Hitch.lap_s("swarm.attend", h0)
		h0 = Hitch.ts()
		if not _nx_tried:
			_nx_start()
			if _spike_on and native_on and _nx.has_method("set_prof"):
				_nx.set_prof(true)
		if not _blade_stuns.is_empty():
			_blade_pause()
		var tick := _tick
		var stepped := 0
		if native_on:
			# (the native step: update()'s loop below and _behave, in C++; docs/native_swarm.md)
			_nx.begin_tick()
			_nx.set_half(half_on)  # (half-rate AI: --half-ai, or a PC that fell behind, FrameGuard.half_auto: it can come on in mid-mission)
			# (THE GAME ACROSS CORES, --mt-step: split over the passes' threads; they stay awake after it on a tick the building
			# push follows. Off by default: measured a loss, docs/multicore_plan.md "As built")
			stepped = _nx.step_mt(dt, _st_n > 0 and (Engine.get_physics_frames() % 2 == 0 or _st_every)) if _mt_step else _nx.step(dt)
			if _mt_step and Hitch.sub and Hitch.on:
				Hitch.add_s("swarm.step.fork", int(_nx.get_mt_fork_us()))  # (the split to the join; then the queues replayed here)
				Hitch.add_s("swarm.step.replay", int(_nx.get_mt_replay_us()))
			_nx_chk += 1
			if _nx_chk % 120 == 1:
				var moved: String = _nx.check_arrays()
				if moved != '':
					push_error('SWARM NATIVE: the array _%s was copied under the native step (someone holds a copy of it): its writes may be lost' % moved)
		else:
			glided = 0
		for c: Dictionary in (_EMPTY if native_on else _active):
			if not (_alive[c["id"]] != 0):
				_gdel(c["id"])  # (a corpse stays in the grid until the next tick, as it did)
				continue  # killed this tick: never step a corpse (a dead leaper would re-arm its walk cycle)
			if ((_fx[c["id"]] & X_INERT) != 0):
				continue  # (the BETA lineup debug scene: it stands where it was put, no AI at all)
			# Far individuals think every third tick (with three ticks' worth of time); the ones
			# trailing well behind, every sixth.
			var id: int = c["id"]
			# (by the nearer of its target and the nearest pilot: a Destroyer charging a wingman a
			# kilometre off right past the player is stepped every tick, not every sixth: the Developer
			# 2026-10-19, "destroyers using their far distance ... for movement" close up)
			# (_lod <= _nd whenever _behave set them; _nd 0: just thrown off a wreck, every tick. A far AI
			# pilot's own fight counts further off: its lod_k, _cache_targets)
			var nd: float = _lod[id] if _nd[id] > 0.0 else 0.0
			var every := (1 if nd <= LOD_CLOSE or (_fl[id] & LOD_BUSY) != 0 else 2) if nd <= LOD_NEAR else (3 if nd <= LOD_FAR else 6)
			if every > 1 and _ki[id] == K_DESTROYER and ((_fx[c["id"]] & X_DWL) != 0):
				# (a Destroyer-class charging, at 50+ m/s: stepped every tick within its charge's reach, every
				# third past it; a sixth was 6 m hops, "not moving normally": report #24. A handful at most.)
				every = 1 if nd <= D_ACTIVE_R else 3
			if every > 1 and zoom_mag > 1.0 and in_zoom(_pos[c["id"]]):
				every = 1  # (magnified in the zoom inset: stepped every tick, or it judders x10)
			var g2 := id * 2
			if _nx != null:
				_par_every(c, id, every)  # (--swarm-parity)
			if every > 1 and (tick + id) % every != 0:
				# Not thinking this tick: it glides on (near a human), or stays in its grid cell (just joined: put it in).
				if _glide_on and (_gv[g2] != 0.0 or _gv[g2 + 1] != 0.0) and (_fl[id] & GLIDE_NO) == 0:
					var gp: Vector3 = _pos[c["id"]]
					var gnear := false
					for q in humans:
						if (q.x - gp.x) * (q.x - gp.x) + (q.z - gp.z) * (q.z - gp.z) < GLIDE_R * GLIDE_R:
							gnear = true
							break
					if gnear:
						var gx := _gv[g2] * dt
						var gz := _gv[g2 + 1] * dt
						var gbp := _bpos[_bl[id]]
						var glx := gp.x + gx - gbp.x
						var glz := gp.z + gz - gbp.z
						var go := id * 4
						if glx >= _rc[go] and glz >= _rc[go + 1] and glx < _rc[go + 2] and glz < _rc[go + 3]:
							_pos[c["id"]] = Vector3(gp.x + gx, gp.y, gp.z + gz)
							_ga[g2] += gx
							_ga[g2 + 1] += gz
							var gt := Transform3D(Basis(Vector3.UP, float(_yaw[c["id"]])), Vector3(glx, 0.0, glz))
							(_mmv[id] as MultiMesh).set_instance_transform(_idx[id], gt)
							_xfm[id] = gt
							glided += 1
							continue
				if _gin[id] == 0 and (_fl[id] & F_LATCHED) == 0:
					_gput(c, id, _pos[c["id"]])
				continue
			if _ga[g2] != 0.0 or _ga[g2 + 1] != 0.0:
				# (back where its last step left it, less only the glide: it steps from there as ever)
				var rp: Vector3 = _pos[c["id"]]
				_pos[c["id"]] = Vector3(rp.x - _ga[g2], rp.y, rp.z - _ga[g2 + 1])
				_ga[g2] = 0.0
				_ga[g2 + 1] = 0.0
			var pre: Vector3 = _pos[c["id"]]
			var pgot: Array = _par_before(c, id, dt * every, every) if _nx != null else _EMPTY  # (--swarm-parity)
			_behave(c, id, dt * every)
			if _nx != null:
				_par_after(c, id, pgot)
			stepped += 1
			if not trace_ids.is_empty() and trace_ids.has(id):
				LogBatch.out("STALLTRACE #%d after its step (%.1f, %.1f)" % [id, _pos[c["id"]].x, _pos[c["id"]].z])
			if every > 1 and _glide_on and (_alive[c["id"]] != 0) and (_fl[id] & GLIDE_NO) == 0:
				var np: Vector3 = _pos[c["id"]]
				var vx := (np.x - pre.x) / (dt * every)
				var vz := (np.z - pre.z) / (dt * every)
				var vmax := _kspeed[_ki[id]] * 2.0 + 5.0
				if vx * vx + vz * vz < vmax * vmax:
					_gv[g2] = vx
					_gv[g2 + 1] = vz
				else:
					_gv[g2] = 0.0  # (put somewhere, not walked there)
					_gv[g2 + 1] = 0.0
			else:
				_gv[g2] = 0.0
				_gv[g2 + 1] = 0.0
		if not _paused_blades.is_empty():
			_blade_resume()
		if not _sword_brakes.is_empty():
			_sword_brake_tick()
		_d_slope_pass(dt)  # (the Destroyer-class: no charge up a steep slope)
		Hitch.lap_s("swarm.step", h0)
		if _spike_on and native_on:
			_spike_report(h0)
		h0 = Hitch.ts()
		# BETA-BETA separation and attack slots (their own section, below _prof_swarm).
		var hs := Hitch.ts()  # (--cpuprof: swarm.sep's parts, sep.*: late in THE SEAWALL it tripled, perf pass 2026-12-05)
		if _sep_on:
			_sep_slots(dt)
			hs = Hitch.lap2("sep.slots", hs)
			if native_on:
				_nx.separate(dt)
			elif _nx != null:
				_par_separate(dt)
			else:
				_separate(dt)
			hs = Hitch.lap2("sep.pairs", hs)
		elif _sep_log:
			_sep_report(dt)
		_solid_push()
		hs = Hitch.lap2("sep.solid", hs)
		if Engine.get_physics_frames() % 2 == 0 or _st_every or half_on:  # (every 2nd tick: a BETA at a run goes ~0.4 m
			_sturdy_push()  # into a wall the tick between; STURDY BUILDINGS: round them, down the streets. Perf pass 2026-12-05, THE SEAWALL's breach)
			if _spire != null:
				_spire_push()  # (a Hive's spire: the same, its outline's boxes)
		Hitch.lap2("sep.sturdy", hs)
		Hitch.lap_s("swarm.sep", h0)
		if SeawallSite.current != null:
			h0 = Hitch.ts()
			SeawallSite.current.wall_pass(self, dt)  # (THE SEAWALL: the barrier, the rams, the climbers; after the step; C++ with the native step)
			Hitch.lap_s("swarm.wall", h0)
		h0 = Hitch.ts()
		_anim_step(dt)
		Hitch.lap_s("swarm.anim", h0)
		if _ct_on:
			_claw_test(dt)  # (--clawtest)
		if _glog_on:
			_glog_step(dt)
		if _tlog_on:
			_tlog_step(dt)
		_pf[2] += stepped
		if stall_watch != null:
			h0 = Hitch.ts()
			stall_watch.tick(dt)
			Hitch.lap_s("swarm.stallwatch", h0)
		if _prof_on:
			_prof_swarm(t0, t1)
		if _sm_on:  # the same stat on the host's own simulation: the reference
			for c in _active:
				if (_alive[c["id"]] != 0):
					_smooth_stat(c, _pos[c["id"]], dt)
			_smooth_report(dt)
	else:
		_grid_reset()
		_puppet(dt)
		if _slip_log:
			_slip_check(dt)
		_anim_step(dt)
		_smooth_report(dt)
		if _tlog_on:
			_tlog_step(dt)


## Host, once a tick after the step: slots, then the push apart.
func _separate(dt: float) -> void:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	var t_sl := Time.get_ticks_usec() if _prof_on else 0
	var cap := _sep_g.size() + _dact.size() + _danc.size() + mini(_sep_t.size(), SEP_TANK_MAX)
	if _sx.size() < cap:
		var nc := cap + 32
		_sbrk.resize(nc)
		_sx.resize(nc)
		_sz.resize(nc)
		_sm.resize(nc)
		_sev.resize(nc)
		_sdx.resize(nc)
		_sdz.resize(nc)
		_sk.resize(nc)
		_scnt.resize(nc)
		_skey.resize(nc)
		_snext.resize(nc)
		_skey2.resize(nc)
		_snext2.resize(nc)
	if _shb.size() != SEP_HASH:
		_shb.resize(SEP_HASH)
		_sht.resize(SEP_HASH)
	_shb.fill(-1)
	_sc.clear()
	var n := 0
	var sdt := SLOT_SIDESTEP * dt
	# The big ones: Grapplers near their prey, every active Destroyer.
	for c: Dictionary in _sep_g:
		var id: int = c["id"]
		if not balive(c) or (_nd[id] > SEP_NEAR and not ((_fx[c["id"]] & X_SP) != 0)) or (_fl[id] & (F_LATCHED | F_AIR)) != 0:
			continue
		var p: Vector3 = bpos(c)
		_sc.append(c)
		_sx[n] = p.x
		_sz[n] = p.z
		_sk[n] = K_GRAPPLER
		var anchored := (_fl[id] & (F_SWING | F_DOWN)) != 0
		_sm[n] = M_ANCHOR if anchored else M_GRAPPLER
		_sev[n] = 1.0
		_sdx[n] = 0.0
		_sdz[n] = 0.0
		# Braced against its prey but not at its slot: it shuffles round to it (or backs out to
		# wait its turn).
		if not anchored and ((_fx[c["id"]] & X_GB) != 0) and _slots.has(id):
			var ti := _tobj.find(_slot_p[id])
			if ti >= 0:
				var vx := _tpx[ti] + _rgx[id] - p.x
				var vz := _tpz[ti] + _rgz[id] - p.z
				var vl := sqrt(vx * vx + vz * vz)
				if vl > 1.5:
					var s := minf(vl - 1.0, sdt) / vl
					_sdx[n] = vx * s
					_sdz[n] = vz * s
		n += 1
	# (A Destroyer far from its prey is pushed when the step thinks for it, LOD_NEAR / LOD_FAR,
	# with that many ticks' worth: a charging column far off costs a third or a sixth.)
	var tick := _tick
	for c: Dictionary in _dact:
		if not balive(c):
			continue
		var id: int = c["id"]
		# (the step's own think rate, as update() picks it: pushed on the ticks it steps. By _nd alone a charging one
		# far off was pushed every sixth tick while it stepped every third: half its steps undone by none, half by
		# two, pressed against another it ran on the spot: bugs 2026-10-25)
		var nd: float = _lod[id] if _nd[id] > 0.0 else 0.0
		var every := (1 if nd <= LOD_CLOSE or (_fl[id] & LOD_BUSY) != 0 else 2) if nd <= LOD_NEAR else (3 if nd <= LOD_FAR else 6)
		if every > 1 and ((_fx[c["id"]] & X_DWL) != 0):
			every = 1 if nd <= D_ACTIVE_R else 3
		if every > 1 and zoom_mag > 1.0 and in_zoom(bpos(c)):
			every = 1
		var p: Vector3 = bpos(c)
		_sc.append(c)
		_sx[n] = p.x
		_sz[n] = p.z
		_sk[n] = K_DESTROYER
		_sm[n] = M_DESTROYER
		_sev[n] = float(every) if (tick + id) % every == 0 else 0.0
		_sdx[n] = 0.0
		_sdz[n] = 0.0
		_sbrk[n] = 0.0
		n += 1
	# The standing Destroyer-class near them (the mass's, the dormant): anchors, never moved here.
	_sn_anc = n
	for c: Dictionary in _danc:
		if not balive(c) or (bdet(c) and _dact.has(c)):
			continue  # (broken off since the list was made: it's in as itself)
		var p: Vector3 = bpos(c) if bdet(c) else (blobs[bblob(c)]["pos"] as Vector3) + boff(c)
		_sc.append(c)
		_sx[n] = p.x
		_sz[n] = p.z
		_sk[n] = K_DESTROYER
		_sm[n] = M_ANCHOR
		_sev[n] = 1.0
		_sdx[n] = 0.0
		_sdz[n] = 0.0
		_sbrk[n] = 0.0
		n += 1
	_sn_b = n
	for i in n:
		var cx := floori(_sx[i] / SEP_CELL_B)
		var cz := floori(_sz[i] / SEP_CELL_B)
		_skey[i] = cx * 65536 + (cz & 0xFFFF)
		var h := ((cx * 92837111) ^ (cz * 689287499)) & (SEP_HASH - 1)  # (the cell's bucket)
		_snext[i] = _shb[h]
		_shb[h] = i
		_scnt[i] = 0
	# The Tank-class spread: they and the Grapplers go in the small hash (Grapplers shoulder
	# them aside).
	var nt := 0
	_sht.fill(-1)
	for c: Dictionary in (_sep_t if _tick % SEP_TANK_EVERY == 0 else _EMPTY):
		if nt >= SEP_TANK_MAX:
			break
		var id: int = c["id"]
		if not balive(c) or _nd[id] > SEP_TANK_NEAR or (_fl[id] & (F_LATCHED | F_AIR)) != 0:
			continue
		var p: Vector3 = bpos(c)
		_sc.append(c)
		_sx[n] = p.x
		_sz[n] = p.z
		_sk[n] = K_TANK
		_sm[n] = M_TANK
		_sev[n] = 1.0
		_sdx[n] = 0.0
		_sdz[n] = 0.0
		_scnt[n] = 0
		n += 1
		nt += 1
	_sk_rate = minf(1.0, SEP_RATE * dt)
	_sk_drate = SEP_D_RATE * dt
	_sk_trate = minf(1.0, SEP_T_RATE * dt * SEP_TANK_EVERY)
	_sk_gtrate = minf(1.0, SEP_RATE * dt * SEP_TANK_EVERY)
	_sep_pairs = 0
	var t_ga := Time.get_ticks_usec() if _prof_on else 0
	if nt > 0:
		for i in n:
			if i < _sn_b and _sk[i] != K_GRAPPLER:
				_skey2[i] = -1
				continue
			var cx := floori(_sx[i] / SEP_CELL_T)
			var cz := floori(_sz[i] / SEP_CELL_T)
			_skey2[i] = cx * 65536 + (cz & 0xFFFF)
			var h := ((cx * 92837111) ^ (cz * 689287499)) & (SEP_HASH - 1)
			_snext2[i] = _sht[h]
			_sht[h] = i
	# Big against big: own cell (later ones only) + the four cells ahead (each pair once).
	for i in _sn_b:
		var cx := floori(_sx[i] / SEP_CELL_B)
		var cz := floori(_sz[i] / SEP_CELL_B)
		var ki := _sk[i]
		for q in 5:
			if _scnt[i] >= SEP_NEIGH_CAP and ki != K_DESTROYER:
				break  # (a Destroyer-class looks on: its body contacts are never capped, a packed column's soft pushes would starve them)
			var gx: int = cx + _HN_X[q]
			var gz: int = cz + _HN_Z[q]
			var kk := gx * 65536 + (gz & 0xFFFF)
			var j := _shb[((gx * 92837111) ^ (gz * 689287499)) & (SEP_HASH - 1)]
			while j >= 0:
				if (q != 0 or j > i) and _skey[j] == kk:
					var kj := _sk[j]
					var sep := G_SEP if ki == kj else GD_SEP
					var rate := _sk_rate
					var dd := ki == K_DESTROYER and kj == K_DESTROYER
					if dd:
						sep = D_SPACING
						rate = _sk_drate
					var dx := _sx[i] - _sx[j]
					var dz := _sz[i] - _sz[j]
					var d2 := dx * dx + dz * dz
					var anc := (i >= _sn_anc and i < _sn_b) or (j >= _sn_anc and j < _sn_b)
					if d2 < sep * sep and (i < _sn_anc or j < _sn_anc):  # (two anchors: neither moves)
						if not (dd and anc):
							_sep_pair(i, j, sep, rate, dx, dz)  # (capped: SEP_NEIGH_CAP)
						# (a standing Destroyer-class, an anchor, is an obstacle, its body only: as a spacing push from a fixed
						# point two of them held a charge between them nose-on at full stride, bugs 2026-10-25, the soak's
						# STALLTRACE "pair with #990 destroyer (mass 1000, anchor) at 25.8 m")
						if dd and d2 < D_BODY * D_BODY:
							_d_contact(i, j, dx, dz)  # (never capped)
							d_contacts += 1
							if d2 < D_BODY * D_BODY * 0.5625:
								d_inside += 1  # (tests: deeper than 3/4 of a body: one inside the other)
				j = _snext[j]
	# Tank against tank, and Grappler against tank, the same way in the small hash.
	if nt > 0:
		for i in n:
			var ki := _sk[i]
			if i < _sn_b and ki != K_GRAPPLER:
				continue
			var cx := floori(_sx[i] / SEP_CELL_T)
			var cz := floori(_sz[i] / SEP_CELL_T)
			for q in 5:
				if _scnt[i] >= SEP_NEIGH_CAP:
					break
				var gx: int = cx + _HN_X[q]
				var gz: int = cz + _HN_Z[q]
				var kk := gx * 65536 + (gz & 0xFFFF)
				var j := _sht[((gx * 92837111) ^ (gz * 689287499)) & (SEP_HASH - 1)]
				while j >= 0:
					if (q != 0 or j > i) and _skey2[j] == kk and (ki == K_TANK or _sk[j] == K_TANK):
						var sep := T_SEP if ki == _sk[j] else GT_SEP
						var dx := _sx[i] - _sx[j]
						var dz := _sz[i] - _sz[j]
						if dx * dx + dz * dz < sep * sep:
							_sep_pair(i, j, sep, _sk_trate if sep == T_SEP else _sk_gtrate, dx, dz)
					j = _snext2[j]
	var t_pa := Time.get_ticks_usec() if _prof_on else 0
	# Move the ones that were pushed (capped; a nudge under SEP_MIN_MOVE isn't worth redrawing),
	# on the ground, drawn there and in the grid.
	var vmax := SEP_MAX_V * dt
	for i in n:
		if i >= _sn_anc and i < _sn_b:
			continue  # (an anchor: a standing Destroyer-class, not simulated)
		if i < _sn_anc and _sk[i] == K_DESTROYER:
			var dc: Dictionary = _sc[i]
			# (pressed: a body contact closing, or the crowd's spacing pushes taking back half its step or more, head on)
			var dv := _v[dc["id"]]
			if _sbrk[i] <= 0.0 and dv > 0.5 and _sev[i] > 0.0:
				var dyw: float = byaw(dc)
				var back := _sdx[i] * sin(dyw) + _sdz[i] * cos(dyw)  # (its forward is (-sin, -cos): this is the push against it)
				if back > 0.5 * dv * dt * maxf(_sev[i], 1.0):
					_sbrk[i] = 0.001
			if _sbrk[i] > 0.0:
				_vset(dc, maxf(_v[dc["id"]] - _sbrk[i], 0.0))  # (pressed against another: its closing speed given up)
				dc["dbk"] = float(dc.get("dbk", 0.0)) + dt * maxf(_sev[i], 1.0)  # (how long it's been pressed: _charge swings it off, D_BLOCK_T)
				# (its stride drawn at the speed it's left with: its step set it from the speed before the push, so one
				# pressed against another, accelerating again every step, ran on the spot: ljv2_S_coast_4401's vanguard)
				_d_gait(dc, _v[dc["id"]])
				# (the side it's pushed from: _charge swings it off the other way, round what it's pressed against, not
				# by its id's side into it: ljv2_S_coast_4401's vanguard held 12 s on a standing one)
				var dyw2: float = byaw(dc)
				dc["dsd"] = -1.0 if _sdx[i] * cos(dyw2) - _sdz[i] * sin(dyw2) > 0.0 else 1.0
			elif _sev[i] > 0.0 and dc.has("dbk"):
				# (free this step: the time pressed runs down, not out at once. A column jammed on a standing one came free
				# every other step, its count started over each time and it never swung off round it: ljv2_S_coast_4401,
				# five vanguard Destroyer-class at a stand 99 s on a dormant one, their strides running)
				var dleft := float(dc["dbk"]) - dt * maxf(_sev[i], 1.0) * D_BLOCK_DECAY
				if dleft <= 0.0:
					dc.erase("dbk")
				else:
					dc["dbk"] = dleft
		var mx := _sdx[i]
		var mz := _sdz[i]
		var ml := mx * mx + mz * mz
		if ml < SEP_MIN_MOVE * SEP_MIN_MOVE:
			continue
		var vm := (D_HARD_V * dt if _sk[i] == K_DESTROYER and i < _sn_anc else vmax) * maxf(_sev[i], 1.0)
		if ml > vm * vm:
			var s := vm / sqrt(ml)
			mx *= s
			mz *= s
		var c: Dictionary = _sc[i]
		var p: Vector3 = bpos(c)
		if not trace_ids.is_empty() and trace_ids.has(int(c["id"])):
			LogBatch.out("STALLTRACE #%d separation moves it (%.2f, %.2f), brake %.1f" % [int(c["id"]), mx, mz, _sbrk[i] if i < _sbrk.size() else 0.0])
		p.x += mx
		p.z += mz
		p.y = Terrain.height(p.x, p.z)
		set_bpos(c, p)
		if _sk[i] != K_DESTROYER or _v[c["id"]] < 1.0:
			_place(c, false)  # (a Destroyer on the move: its own step draws it there, as it always did)
		elif _gin[int(c["id"])] != 0:
			_gput(c, int(c["id"]), p)
	if _prof_on:
		var t_mv := Time.get_ticks_usec()
		_sep_pf[0] += t_mv - t0
		_sep_pf[1] += 1
		_sep_pf[5] += t_sl - t0
		_sep_pf[6] += t_ga - t_sl
		_sep_pf[7] += t_pa - t_ga
		_sep_pf[8] += t_mv - t_pa
		_sep_pf[2] += _sn_b
		_sep_pf[3] += nt
		_sep_pf[4] += _sep_pairs
		if _sep_pf[1] >= 120:
			var k: int = _sep_pf[1]
			_sep_line = ("SEP per tick: %.3f ms  (%d big, %d tanks, %.1f pairs pushed; slots %.3f gather %.3f pairs %.3f move %.3f)" % [_sep_pf[0] / 1000.0 / k,
				_sep_pf[2] / k, _sep_pf[3] / k, float(_sep_pf[4]) / k, _sep_pf[5] / 1000.0 / k, _sep_pf[6] / 1000.0 / k, _sep_pf[7] / 1000.0 / k, _sep_pf[8] / 1000.0 / k])
			_sep_pf = [0, 0, 0, 0, 0, 0, 0, 0, 0]
	if _sep_log:
		_sep_report(dt)


func _activate_destroyers() -> void:
	_dg_prepare()
	# (the vanguard already out: its goal follows its pilot; out of reach of everything, it's let go)
	# (one broken off with no claim on a pilot - the budget's cap full - doesn't creep in at a walk: a
	# Destroyer-class charges; the vanguard's goal re-armed after each pass, so it swings round and comes again)
	for c in _dact:
		if not (_alive[c["id"]] != 0) or (_fl[int(c["id"])] & F_PREY) != 0 or (_atk[int(c["id"])] != 0 and not ((_fx[c["id"]] & X_LP) != 0)):
			continue
		var cp: Vector3 = _pos[c["id"]]
		var g := _d_goal(cp.x, cp.z, int(c["id"]))
		if float(g[2]) > D_VANGUARD_R + (D_VANGUARD_HYST if ((_fx[c["id"]] & X_LP) != 0) else 0.0):
			# (D_VANGUARD_HYST: given its goal inside D_VANGUARD_R, it keeps it a little past it. Its goal taken away and given
			# back pass after pass right at the edge, it braked to a stand each time and crouched to wind up afresh, and never
			# launched: the stall watch's "state", parity_ljv2_S_coast_4401, 2026-10-27)
			if c.has("lps"):
				_fx[c["id"]] &= ~X_LP  # (out of reach of everything, or its lot is its herd: a goal someone else gave it, the town's streets, stays)
				c.erase("lps")
		elif ((_fx[c["id"]] & X_LP) != 0) or float(g[2]) > 60.0:
			if not ((_fx[c["id"]] & X_LP) != 0):
				_dg_n[0 if g[3] else 1] += 1
			_lpv[c["id"]] = Vector2(float(g[0]), float(g[1]))
			_fx[c["id"]] |= X_LP
			c["lps"] = true
	if _dgoal_check and _herd_t >= _dg_t:
		_dg_sample()
	if _active.size() >= max_active + D_ACTIVE_EXTRA:
		return
	# The formations' Destroyer-class in their mass: the same two phases as _activate's scan (_dact_scan per
	# formation on the worker threads, read-only; the break-offs applied here in the formations' order with the
	# same cap as the serial loop).
	_act_todo.clear()
	for bi in blobs.size():
		var b: Dictionary = blobs[bi]
		if b.get("asleep", false) or (b["dest"] as Array).is_empty() or b.get("hidden", false) or b.get("lurk", false) or b.get("gone", false):
			continue
		_act_todo.append(bi)
	if threads and _act_todo.size() >= 2:
		var gid := WorkerThreadPool.add_group_task(_dact_scan, _act_todo.size(), -1, true, "swarm destroyers")
		WorkerThreadPool.wait_for_group_task_completion(gid)
	else:
		for i in _act_todo.size():
			_dact_scan(i)
	if _tverify:
		_verify_dact()
	var stop := false
	for bi in _act_todo:
		var b: Dictionary = blobs[bi]
		var res: Array = b["_dact"]
		b["_dact"] = _EMPTY
		if stop:
			continue
		var bp: Vector3 = b["pos"]
		for k in range(0, res.size(), 3):
			var c: Dictionary = res[k]
			var go: bool = res[k + 1]
			var g: Array = res[k + 2]
			var off: Vector3 = _off[c["id"]]
			_det[c["id"]] = 1
			_pos[c["id"]] = Vector3(bp.x + off.x, Terrain.height(bp.x + off.x, bp.z + off.z), bp.z + off.z)  # (on the ground where it stands: bugs 2026-10-25)
			_nd[int(c["id"])] = 0.0
			_active.append(c)
			b["pinned"].append(c)
			d_breakoffs += 1
			if not go:
				_lpv[c["id"]] = Vector2(float(g[0]), float(g[1]))
				_fx[c["id"]] |= X_LP
				c["lps"] = true
				_dg_n[0 if g[3] else 1] += 1
				d_vanguard += 1
				if _dch_log:
					LogBatch.out("DCHARGE VANGUARD #%d off formation at %.0f m from %s" % [c["id"], float(g[2]), "the line" if g[3] else "a pilot"])
			if _active.size() >= max_active + D_ACTIVE_EXTRA:
				stop = true
				break


# A solo Mission Builder seat isn't a network roster member. When observing,
# let the close-range reserve defend allied units. When flying, favour that seat.
# Other game modes retain their normal player identification.
var custom_pilot_slot := -1


func _activate() -> void:
	var h0 := Hitch.ts()
	_activate_lasers()
	h0 = Hitch.lap2("swarm.act.lasers", h0)
	_activate_destroyers()
	h0 = Hitch.lap2("swarm.act.destroyers", h0)
	mass_held = false
	# Two phases (2026-10-21, the laptop benchmark: this pass was the swarm's 5-11 ms spike every 0.2 s).
	# 1. The scan, per formation (WorkerThreadPool group tasks: one formation each, on the other cores): which
	#    chunks a pilot's circle reaches and which of their creatures it reaches. Read-only on the world;
	#    each task writes only its own formation's result (b["_act"]).
	# 2. The apply, on this thread, formation by formation in order: the same break-offs, in the same order,
	#    with the same MAX_ACTIVE cut as the serial pass made (it never depended on anything but this
	#    order). No random draws in either: nothing depends on the threads' timing.
	_act_tg.clear()
	for t in targets:
		# A human on foot draws them from further off: they smell prey.
		var rr := ACTIVE_R * (1.7 if _on_foot(t) else 1.0)
		var sp: Vector3 = t.sim_pos
		_act_tg.append(sp.x)
		_act_tg.append(sp.z)
		_act_tg.append(rr)
	if _onlooker != Vector2.INF:
		_act_tg.append(_onlooker.x)
		_act_tg.append(_onlooker.y)
		_act_tg.append(ONLOOKER_R)
	_act_near = refresh_on  # (else: all in reach, in their formations' order, till it's full)
	if _act_near:
		_act_hu.clear()
		for t in targets:
			if custom_pilot_slot == 0 or (_pilot_t(t) and (Net.is_human(int(t.slot)) if custom_pilot_slot < 0 else int(t.slot) == custom_pilot_slot)):
				_act_hu.append(t.sim_pos.x)
				_act_hu.append(t.sim_pos.z)
		var free := maxi(max_active - _active.size(), 0)
		_act_gn = maxi(free - HUMAN_RESERVE, 0) + 8  # (+ 8: a Laser-class, and to know whether any are left waiting)
		_act_hn = free + REFRESH_MAX
	_act_todo.clear()
	for bi in blobs.size():
		if not blobs[bi].get("asleep", false):
			_act_todo.append(bi)
	if threads and _act_todo.size() >= 2:
		var gid := WorkerThreadPool.add_group_task(_act_scan, _act_todo.size(), -1, true, "swarm activate")
		WorkerThreadPool.wait_for_group_task_completion(gid)
		if _tverify:
			_verify_scan()
	else:
		for i in _act_todo.size():
			_act_scan(i)
	h0 = Hitch.lap2("swarm.act.scan", h0)
	if _act_near:
		_act_apply_near()
		Hitch.lap_s("swarm.act.herds", h0)
		return
	for bi in _act_todo:
		var b: Dictionary = blobs[bi]
		var res: Array = b["_act"]
		b["_act"] = _EMPTY
		if res.is_empty():
			continue  # (nobody near it)
		if _active.size() >= max_active and not _laser_pending(bi):
			mass_held = true
			continue  # full: nothing could break off (only the Laser-class may jump the queue)
		var bp: Vector3 = b["pos"]
		for k in range(1, res.size(), 3):
			var ch: Dictionary = res[k]
			var hits: Array = res[k + 1]
			var pending: bool = res[k + 2]
			for c: Dictionary in hits:
				var off: Vector3 = _off[c["id"]]
				if _active.size() < max_active - HUMAN_RESERVE or KIND_OF[_ki[c["id"]]] == "laser" or (_active.size() < max_active and near_human(Vector3(bp.x + off.x, 0.0, bp.z + off.z), HUMAN_CLOSE_R)):  # the objective always breaks off
					_break_off(c, b)
				else:
					pending = true
					mass_held = true
			if not pending:
				ch["np"] = true
	Hitch.lap_s("swarm.act.herds", h0)


## _activate's third part, 2 x ACT_PHASE ticks after it: individuals left far behind everyone are let go.
func _activate_forget() -> void:
	var h0 := Hitch.ts()
	# Forget individuals left far behind everyone (they stay where they are, dormant).
	var rj_left := ATTN_REJOIN_MAX
	var fg_left := FORGET_MAX
	for i in range(_active.size() - 1, -1, -1):
		var c: Dictionary = _active[i]
		if not (_alive[c["id"]] != 0) or ((_fl[c["id"]] & F_LATCHED) != 0):
			_active.remove_at(i)
			_gdel(int(c["id"]))
		elif fg_left > 0 and not c.has("zp") and not ((_fx[c["id"]] & X_SP) != 0) and (_fl[int(c["id"])] & F_PREY) == 0 and _herd_t - float(_woke.get(int(c["id"]), -100.0)) > WAKE_GRACE and _nd[int(c["id"])] > (ATTN_LOSE_R[_ki[int(c["id"])]] if _atk[int(c["id"])] != 0 else ((D_VANGUARD_R if ((_fx[c["id"]] & X_LP) != 0) else D_ACTIVE_R) + 150.0 if _ki[int(c["id"])] == K_DESTROYER else ACTIVE_R * (2.0 if _active.size() < max_active * 0.8 else 1.3))):  # crowded: drop stragglers sooner (a claimant hounds its pilot to ATTN_LOSE_R; a Destroyer-class broke off at D_ACTIVE_R: kept a little past it)
			if _by_onlooker(_pos[c["id"]].x, _pos[c["id"]].z):
				continue  # (a body beside the spectator's machine: THE ONLOOKER)
			if _attn_on and rj_left <= 0 and KIND_OF[_ki[c["id"]]] != "laser":
				continue  # (this pass's rejoins are spent: a whole herd let go at once is a hitch; the next pass)
			if KIND_OF[_ki[c["id"]]] == "laser" and _attn_on and not _rejoin_ok(c) and not blobs[_bl[c["id"]]].get("asleep", false):
				continue  # (a Laser-class walking after its group stays simulated till it's back at its place: a dozen at most; never left behind a statue, bugs 2026-10-25 #5)
			if not near_old and _active.size() < max_active * KEEP_CROWD and KIND_OF[_ki[c["id"]]] != "laser" and near_human(_pos[c["id"]], KEEP_R):
				# (in a human's sight: kept simulated, not left lying - unless it's back at its place in its mass, where
				# _rejoin takes it in. Report #1, 2026-10-22: statues 800 m off.)
				if not _attn_on or not _rejoin_ok(c):
					continue
			if _attn_on and _active.size() < max_active * KEEP_CROWD and KIND_OF[_ki[c["id"]]] != "laser" and _at_place(c) and not _rejoin_ok(c):
				# (at its place in its awake formation, kept out of the mass only because a target is just outside the
				# break-off reach (_rejoin_ok's margin): kept simulated, keeping with its herd. Let go dormant there it lay
				# where it stood while its formation marched on through it: bugs 2026-10-25, the stall watch's "overlap",
				# a formation's Destroyer-class walking through the dormant ones it had left at the line)
				continue
			if ((_fl[c["id"]] & F_AIR) != 0):  # mid-leap: land it first so it doesn't freeze in the sky
				_fl[c["id"]] &= ~F_AIR
				_set_flag(c, F_AIR, false)
				_lift[c["id"]] = 0.0
				_gz[c["id"]] = 0.0
				_set_lift(c, 0.0)
			elif SeawallSite.current != null and SeawallSite.current.let_go(c):
				pass  # (off THE SEAWALL, at its foot: never left standing in the concrete under the walkway)
			elif _lift[c["id"]] > 0.05:
				_land_lift(c)  # (a lift left over from a climb or a leap that never came down: it doesn't sleep hanging in the air)
			if _fl[int(c["id"])] & F_WIND:
				_end_wind(c)
			if _fl[int(c["id"])] & F_DOWN:
				_g_up(c)
			if ((_fx[c["id"]] & X_DWU) != 0):
				_fx[c["id"]] &= ~X_DWU  # (a Destroyer-class let go mid wind-up: it isn't left crouched for good, the stall watch's "state")
				_fx[c["id"]] |= X_DWL  # (nor crouches afresh the moment it's woken again: _d_unjam)
			_active.remove_at(i)
			_gdel(int(c["id"]))
			fg_left -= 1
			_glide_reset(int(c["id"]))
			_atk[int(c["id"])] = 0  # (out of everyone's reach: whatever it hunted, it's lost)
			if _attn_on and _rejoin(c):
				rj_left -= 1
				continue  # (kept with its herd, at its place: back into the mass, moving on with it)
			_dormant.append(c)
			_rest_pose(c)  # (not simulated from now: never left in its gait, running on the spot)
			_place(c)  # the far (box) mesh catches up: it's only refreshed now and then while active
	_dact.clear()
	for c in _active:
		if KIND_OF[_ki[c["id"]]] == "destroyer" and (_alive[c["id"]] != 0):
			_dact.append(c)
	_d_anchor_list()
	Hitch.lap_s("swarm.act.forget", h0)


static var _rails := false  # (THE ROAD RAILS: a city's on this map, and not --no-rails; set each tick in update)
var railed := 0  # (tests: BETA ways given by the rails)


## One individual's think-and-move for this tick (host). The hot path: the nearest-target
## search, ground height, MultiMesh write and grid insert are inlined here (they were five
## calls), constants come from the per-kind arrays and per-creature state from the
## struct-of-arrays (by id). Same sums, same order of random draws.
func _behave(c: Dictionary, id: int, dt: float) -> void:
	var fl := _fl[id]
	_thk[id] = _herd_t
	if ((_fx[c["id"]] & X_BL) != 0):
		_g_bleed(c, dt)
	if fl & (F_LATCHED | F_SWING | F_DOWN):
		_goal[id] = G_BUSY
	if fl & F_LATCHED:
		return
	if fl & F_SWING:
		_do_swing(c, dt)
		if balive(c):
			_gput(c, id, bpos(c))
		return
	if fl & F_DOWN:
		_down_step(c, dt)  # (knocked over: no moving, no swinging until it's up)
		return
	var pos: Vector3 = bpos(c)
	# The target that draws it most strongly (distance x the target's pull). A pilot only if it
	# holds the attention budget's claim on that pilot (_attend); allied units draw anyone. (Mid-leap
	# or coiled for one: it sees it through. The Laser-class: their own rules.)
	var ti := -1
	var d := INF
	var bk := INF
	var pj := -1  # the nearest pilot, whoever hunts it (the think-rate LOD, run-ins)
	var pd := INF
	var cl := _atk[id] - 1 if _attn_on and (fl & (F_AIR | F_WIND)) == 0 and _ki[id] != K_LASER else -2
	var tw := _twd if _ki[id] == K_DESTROYER else _tw
	for j in _tn:
		var dd := Vector2(_tpx[j] - pos.x, _tpz[j] - pos.z).length()
		if _tpil[j] != 0:
			if dd < pd:
				pd = dd
				pj = j
			if cl != -2 and _tslot[j] != cl:
				continue
		var kk := dd * tw[j]
		if kk < bk:
			bk = kk
			d = dd
			ti = j
	if fl & F_PREY:
		ti = _tobj.find(c.get("prey"))  # (the story's: that one, whoever's nearer)
		if ti >= 0:
			d = Vector2(_tpx[ti] - pos.x, _tpz[ti] - pos.z).length()
		else:
			_set_flag(c, F_PREY, false)  # (gone: back to the nearest)
			c.erase("prey")
	# An allied unit (anyone's target) out past where one of them goes after anything (a Destroyer-class's charge,
	# the hounding's ATTN_LOSE_R) is its herd's business, not its own: it keeps with its herd. (Bugs 2026-10-25: the
	# nearest unit on the line kilometres off was "its target", so it never kept with its herd, and a Destroyer-class
	# stood braked for good (_charge: out of its charge's reach), the small ones forgotten and woken by turns.)
	var far_unit := -1
	if ti >= 0 and _tpil[ti] == 0 and (fl & F_PREY) == 0 and _ki[id] != K_LASER \
			and d > (D_CHARGE_R if _ki[id] == K_DESTROYER else float(ATTN_LOSE_R[_ki[id]])):
		far_unit = ti
		ti = -1
	# Nobody it may hunt: it keeps with its herd (_herd_move), the nearest pilot only what it might
	# run into on the way (no pilot at all: the far unit).
	var herd := ti < 0 and (pj >= 0 or far_unit >= 0)
	if herd and pj < 0:
		pj = far_unit
		pd = d
	# Holding the budget's claim on this pilot: the few that come go in with intent (they rush, spread
	# round it and close from every side, leap more and from further, swing at a machine on the move;
	# a Destroyer swings round harder). Only with the budget on (cl -2: off).
	var keen := cl >= 0 and ti >= 0 and _tpil[ti] != 0
	if herd:
		ti = pj
		d = pd
	# A Destroyer-class of the vanguard (_activate_destroyers): at its goal (the nearest pilot, or the line)
	# unless it has a target it may hunt (its claim on a pilot, the line's exposed units).
	var vg := Vector2.INF
	if ((_fx[c["id"]] & X_LP) != 0) and _ki[id] == K_DESTROYER:
		var lp: Vector2 = _lpv[c["id"]]
		var dl := Vector2(lp.x - pos.x, lp.y - pos.z).length()
		if dl < 40.0 or (dl < D_VG_ARRIVE and (float(c.get("dbk", 0.0)) > D_BLOCK_T or c.has("dsw"))):
			c.erase("lps")
			_fx[c["id"]] &= ~X_LP  # (there: the line's exposed units draw it on from here; or as near as the ones already there let it come, pressed against them: bugs 2026-10-25, the soak's vanguard jams)
		elif herd or ti < 0:  # (a target it may hunt - its claim, the line's exposed units - comes first)
			vg = lp
			herd = false
			d = dl
	_nd[id] = d
	_lod[id] = minf(d * (_tlk[ti] if ti >= 0 and vg == Vector2.INF else 1.0), pd * (_tlk[pj] if pj >= 0 else 1.0))  # (_tlk: 1, or a far AI pilot's lod_k)
	if ((_fx[c["id"]] & X_SP) != 0) and (fl & F_PREY) == 0 and pd > (SHIELD_BREAK if _ki[id] == K_GRAPPLER else SHIELD_D_BREAK):
		_nx_shield(c, id, pj, dt)  # (THE SHIELDS: on post, round its Laser-class; a pilot close in: the hunt below)
		return
	if ti < 0 and vg == Vector2.INF:
		_goal[id] = G_NONE
		_gput(c, id, pos)
		return
	_goal[id] = G_VANGUARD if vg != Vector2.INF else (G_HERD if herd else G_HUNT)  # (_herd_move: G_CREEP)
	var p = _VANGUARD if vg != Vector2.INF else _tobj[ti]
	var to := Vector3(vg.x - pos.x, 0.0, vg.y - pos.z) if vg != Vector2.INF else Vector3(_tpx[ti] - pos.x, 0.0, _tpz[ti] - pos.z)
	d = to.length()
	var ki: int = _ki[id]
	# THE ROAD RAILS (the Developer 2026-12-10: "beta know to basically travel down the major roads (which are open)"): in a
	# city, far from what it's after, its way down the big roads (RoadRails: one look-up, no search; the distance kept)
	if _rails and d > _rail_near and ki != K_LASER:
		var rw := RoadRails.way(pos.x, pos.z, pos.y, to.x / d, to.z / d, _hash01(float(id) * 0.618034 + 0.17), _rail_f)
		if rw != Vector2.ZERO:
			to = Vector3(rw.x * d, 0.0, rw.y * d)
			railed += 1
	var cd := maxf(_cd[id] - dt, 0.0)
	_cd[id] = cd
	var move := Vector3.ZERO
	var yaw := NAN  # (set when it turns to face the prey this tick)
	if herd:
		move = _herd_move(c, id, ki, p, to, d, dt, _tpil[ti] != 0)
		pos = bpos(c)
	elif ki == K_DESTROYER:
		# (the vanguard's goal is no prey: it runs at it flat out, the charge's reach no limit)
		move = _charge(c, id, KINDS["destroyer"], p, to, minf(d, D_CHARGE_R - 1.0) if vg != Vector2.INF else d, dt, Vector3.INF, INF, keen)
		pos = bpos(c)
	elif ki == K_TANK:
		# Slow on the ground, but they leap: an arc at where the mech is going to be, after a
		# crouch that gives it away (the wind-up).
		if fl & F_AIR:
			_fly(c, p, dt)
			return
		if fl & F_WIND:
			_tank_coiled(c, id, ki, p, ti, to, d, pos, dt)
			return
		var hang := false
		if d > 0.1:
			var aim := to + Vector3(_rgx[id], 0, _rgz[id])
			var top := _kspeed[ki] * _vspd[id]
			if keen:
				aim = to + _attn_flank(id, d)
				top *= float(ATTN_RUSH[ki])
			aim = _role_aim(c, id, to, d, aim)
			if p.agl > LEAP_HIGH_AGL:
				# (its prey up off the ground: it keeps its own distance from the point under it, on its own bearing (a
				# spearhead too), a ring it leaps from, not a heap right under him: the Developer 2026-11-18, "tanks
				# massing all on one spot below me")
				var off := aim - to
				var rmin := lerpf(T_RING_MIN, T_RING_MAX, _hash01(float(id) * 1.3247 + 7.7))
				var ol := off.length()
				if ol < rmin:
					if ol > 0.5:
						off *= rmin / ol
					else:
						var a := _hash01(float(id) * 0.7548777 + 5.3) * TAU
						off = Vector3(cos(a) * rmin, 0.0, sin(a) * rmin)
					aim = to + off
			hang = _hanging(c, id, p, d)
			if hang:
				# (a hanger: off at HANG_D round its prey, waiting its moment)
				aim = to - to.normalized() * HANG_D
				top *= 0.7
			move = aim.normalized() * minf(top, aim.length() / maxf(dt, 0.001))
			# (_turn_to, inlined: the hot path)
			var y0: float = byaw(c)
			var tr := _kturn[ki] * dt
			yaw = y0 + clampf(angle_difference(y0, atan2(-to.x, -to.z)), -tr, tr)
			set_byaw(c, yaw)
		# (a mech far over its reach it doesn't try for: it can see that's hopeless)
		# (each Tank-class has its own nerve: the range it coils from and how readily, the Developer 2026-10-16:
		# a pack no longer leaps as one swarm the moment you come in reach: a staggered, ragged volley)
		var nerve := fmod(float(id) * 0.6180339887, 1.0)
		var eager := lerpf(LEAP_EAGER.x, LEAP_EAGER.y, fmod(float(id) * 0.7548776662 + 0.31, 1.0))
		if not hang and cd <= 0.0 and d < lerpf(LEAP_NERVE_D, ATTN_LEAP_D if keen else 70.0, nerve) and (d > LEAP_MIN_D or p.agl > LEAP_HIGH_AGL) and p.alive \
				and randf() < dt * (ATTN_LEAP_RATE if keen else 1.2) * eager \
				and p.sim_pos.y + BODY_Y - pos.y < LEAP_RISE_MAX + LATCH_R:
			_nx_wind(c, id, p)
	elif ki == K_LASER:
		move = _laser_follow(c, id, dt)  # (it keeps with its group: bugs 2026-10-25 #5)
	else:
		if d > 0.1:
			# Each creature aims for its own spot around the mech, so they surround it.
			var aim := to + Vector3(_rgx[id], 0, _rgz[id])
			# A Grappler-class up against its prey stops shoving: it plants itself, braced, turning
			# to keep it in front, and attacks as soon as it's ready (the walk cycle stops: _g_turn).
			var hold: bool = ki == K_GRAPPLER and d < G_CONTACT_R and p.alive and p.agl < SWING_START_AGL
			var top := _kspeed[ki] * _vspd[id]
			aim = _role_aim(c, id, to, d, aim)
			# (its claw shield up under fire: planted it holds its ground, or it comes on behind it slower)
			var gstop := false
			if ki == K_GRAPPLER and ((_fx[c["id"]] & X_PST) != 0):
				if fposmod(float(_pst[c["id"]]) - _bt, BT_WRAP) < BT_WRAP * 0.5:
					gstop = true  # (parried: reeling, held where it is)
				else:
					_fx[c["id"]] &= ~X_PST
			if ki == K_GRAPPLER and ((_fx[c["id"]] & X_GG) != 0) and not gstop:
				if _g_advances(id):
					top *= G_GUARD_ADV
				else:
					gstop = true
			if keen:
				top *= float(ATTN_RUSH[ki])
				if ki == K_WARRIOR:
					aim = to + _attn_flank(id, d)
			# (a Grappler waiting its turn at its slot in an outer ring round its prey (_assign_slots: 38 m out) stands
			# there on guard; it walked the last centimetres to its slot every tick with its charge cycle running on the
			# spot: the stall watch's "spot", stall_lj_coast_report #1618, a claimant 38 m from its pilot)
			if ki == K_GRAPPLER and not hold and not gstop and aim.length() < G_SLOT_SETTLE:
				gstop = true
			if not hold and not gstop:
				move = aim.normalized() * minf(top, aim.length() / maxf(dt, 0.001))
			if ki == K_GRAPPLER and (gstop and not hold) != ((_fx[c["id"]] & X_GST) != 0):
				# (planted behind its claws under fire, or reeling from a parry: it stands on guard, not its charge cycle
				# on the spot; moving again, its own gait: bugs 2026-10-25, the stall watch's "spot")
				if gstop and not hold:
					_fx[c["id"]] |= X_GST
				else:
					_fx[c["id"]] &= ~X_GST
				_g_turn(c, 0.0, true)
			var y0: float = byaw(c)
			var tr := _kturn[ki] * dt
			var turn := clampf(angle_difference(y0, atan2(-to.x, -to.z)), -tr, tr)
			yaw = y0 + turn
			set_byaw(c, yaw)
			if ki == K_GRAPPLER:
				if hold != ((_fx[c["id"]] & X_GB) != 0):
					if hold:
						_fx[c["id"]] |= X_GB
					else:
						_fx[c["id"]] &= ~X_GB
					_g_turn(c, turn / maxf(dt, 0.001), true)
				elif turn != 0.0 or ((_fx[c["id"]] & X_TV) != 0):
					_g_turn(c, turn / maxf(dt, 0.001))
				if hold and turn != 0.0:
					_place(c, false)  # (turning on the spot: no move below to write it)
		if ki == K_GRAPPLER:
			var dcd_r := randf_range(0.5, 3.0)  # (drawn every think, as the old get()'s default was)
			_dcd[id] = (_dcd[id] if (_fx[id] & X_DCD) != 0 else dcd_r) - dt  # (not all at once on first sight)
			_fx[id] |= X_DCD
			if ((_fx[c["id"]] & X_GG) != 0) and fposmod(_bt - float(c.get("gsl", _bt)), BT_WRAP) > G_GUARD_HOLD:
				_fx[c["id"]] &= ~X_GG  # (the fire on it stopped: the shield comes down)
		if ki == K_GRAPPLER and grapp_log:
			# (--grapplog: how long it's been up against its prey without attacking: GWAIT)
			c["ct"] = float(c.get("ct", 0.0)) + dt if d < G_CONTACT_R and p.alive else 0.0
		# Warrior bites, Grappler swipes and slams (cooldown permitting).
		if cd <= 0.0 and p.alive:
			if ki == K_WARRIOR:
				# (A TSF on its feet is armour they can't hurt; a downed one they peel at the hatch.)
				if d < 7.0 and p.agl < 6.0 and _tm[ti] != TM_UP:
					_nx_bite(c, id, p, ti)
			elif _nx_g_attack(c, id, p, ti, d, keen, dt):
				return
	if not trace_ids.is_empty() and trace_ids.has(id):
		_trace_think(c, id, ti, herd, d, move, dt)
	if move != Vector3.ZERO:
		pos += move * dt
		# Terrain.height(pos.x, pos.z), inlined (the same sums).
		var x := pos.x
		var z := pos.z
		var fx := clampf((x + T_HALF) / T_CELL, 0.0, T_N - 1.001)
		var fz := clampf((z + T_HALF) / T_CELL, 0.0, T_N - 1.001)
		var gi := int(fx)
		var gj := int(fz)
		var tx := fx - gi
		var hk := gj * T_N + gi
		var hb := lerpf(lerpf(_th[hk], _th[hk + 1], tx), lerpf(_th[hk + T_N], _th[hk + T_N + 1], tx), fz - gj)
		var adx := absf(x - (_road[0] * sin(z / _road[1]) + _road[2] * sin(z / _road[3] + _road[4]) + _road[5]))
		var mask := 1.0 - smoothstep(14.0, 40.0, adx)
		if _trelief:
			# (terrain v2: the same sum, then Terrain.micro: the terraces, tracks and ditches)
			var t_z := fz - gj
			var t_fl := lerpf(lerpf(_tflat[hk], _tflat[hk + 1], tx), lerpf(_tflat[hk + T_N], _tflat[hk + T_N + 1], tx), t_z)
			var t_g := lerpf(lerpf(_tfarm[hk], _tfarm[hk + 1], tx), lerpf(_tfarm[hk + T_N], _tfarm[hk + T_N + 1], tx), t_z)
			var t_m := maxf(mask, t_fl)
			var t_h := hb
			if t_m < 1.0:
				t_h += (1.4 * sin(x * 0.045 + 1.7 * sin(z * 0.013)) * sin(z * 0.038 + 1.3 * sin(x * 0.011)) \
					+ 0.5 * sin(x * 0.13 + z * 0.07)) * (1.0 - t_m)
			hb = Terrain.micro(x, z, hb, t_h, t_fl, t_g, mask, adx)
		else:
			if mask < 1.0 and not _tflat.is_empty():
				mask = maxf(mask, lerpf(lerpf(_tflat[hk], _tflat[hk + 1], tx), lerpf(_tflat[hk + T_N], _tflat[hk + T_N + 1], tx), fz - gj))
			if mask < 1.0:
				hb += (1.4 * sin(x * 0.045 + 1.7 * sin(z * 0.013)) * sin(z * 0.038 + 1.3 * sin(x * 0.011)) \
					+ 0.5 * sin(x * 0.13 + z * 0.07)) * (1.0 - mask)
		pos.y = hb
		set_bpos(c, pos)
		# _place(c, far every tenth tick), inlined while it stays inside its chunk.
		var bp: Vector3 = _bpos[_bl[id]]
		var local := Vector3(pos.x - bp.x, 0.0, pos.z - bp.z)
		var o := id * 4
		if local.x >= _rc[o] and local.z >= _rc[o + 1] and local.x < _rc[o + 2] and local.z < _rc[o + 3]:
			if is_nan(yaw):
				yaw = byaw(c)
			var t := Transform3D(Basis(Vector3.UP, yaw), local)
			(_mmv[id] as MultiMesh).set_instance_transform(_idx[id], t)
			_xfm[id] = t
			if (_tick + id) % 10 == 0:
				(_ffv[c["id"]] as MultiMesh).set_instance_transform(_fi[c["id"]], t)
		else:
			_place(c)  # into the chunk it has wandered to
	# Ramming small BETA at speed: they burst, you take a knock. Wading through Tank-class at a
	# walk shoves them aside, flung off the legs. (The Grappler-class and the Destroyer are solid:
	# each pilot's machine pushes itself off them, body_push.)
	if ki <= K_WARRIOR and d < _kr[ki] + 3.5 and p.alive and balive(c) and p.agl < _kh[ki] + RAM_AGL:
		_contact(c, id, ki, p, ti, to, d)
	if balive(c):
		# _gput(c, id, pos): most stay in the same 32 m cell from one tick to the next.
		if _gin[id] == 0 or _gk[id] != floori(pos.x / 32.0) * 65536 + (floori(pos.z / 32.0) & 0xFFFF):
			_gput(c, id, pos)
	else:
		_gdel(id)


## Its role's way in (ROLE_*): a spearhead straight at its prey; a flanker swung wide round to its own side,
## in from there; the rest as they were (aim).
func _role_aim(_c: Dictionary, id: int, to: Vector3, d: float, aim: Vector3) -> Vector3:
	match _vrole[id]:
		ROLE_SPEAR:
			return to
		ROLE_FLANK:
			if d > 30.0:
				# (90-130 degrees off its line to the prey, either side by its id, closing in as it gets near)
				var dir := to / d
				var side := dir.cross(Vector3.UP) * (1.0 if _vh(id, 17.9) < 0.5 else -1.0)
				var r := clampf((d - 25.0) * 0.7, 0.0, 60.0)
				return to + side * r - dir * r * 0.35 * _vh(id, 19.3)
	return aim


## A damaging round at `at` (`gh`: the ground height there) over the formation's mass: returns
## how many creatures it struck there (0: nothing, the round flies on). `dmg` and `splash` as
## the round's (a shell's burst does dmg with the falloff); `dir` its travel (a Destroyer's crest
## still turns 36 mm). Any machine: a client's 36 mm hit goes to the host as a hit request (and
## is predicted, Swarm.hit); a client's shell only reports it struck (its burst goes to the host
## as a splash request, and the host's handler calls this).
func mass_strike(at: Vector3, gh: float, dir: Vector3, dmg: float, splash: float, by := 0) -> int:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	var n := 0
	var reach := maxf(splash, MASS_R + 6.0)
	var f := Engine.get_process_frames()
	if f - _mgrid_f >= 30 or f < _mgrid_f:
		_mass_grid()
		_mgrid_f = f
	var cands = _mgrid.get(Vector2i(floori(at.x / MASS_GRID), floori(at.z / MASS_GRID)))
	if cands == null:
		if _prof_on:
			_mass_prof(t0, 0)
		return 0
	for bi in cands:
		var o: int = bi * 4
		if at.x < _mrect[o] or at.x > _mrect[o + 1] or at.z < _mrect[o + 2] or at.z > _mrect[o + 3]:
			continue
		_mtest += 1
		var b: Dictionary = blobs[bi]
		var bp: Vector3 = b["pos"]
		var lx := at.x - bp.x
		var lz := at.z - bp.z
		var ix := _mass_index(b)
		var e: Vector2 = b["mxe"]
		if absf(lx) > e.x + reach or absf(lz) > e.y + reach:
			continue
		if splash > 0.0:
			n += _mass_burst(b, ix, lx, lz, at, gh, dmg, splash, by)
		else:
			n += _mass_round(b, ix, lx, lz, at, gh, dir, dmg, by)
			if n > 0:
				break
	if n > 0:
		mass_struck += 1
	if n > 0 and Game.gore and splash <= 0.0:
		Game.gore.spurt(at + Vector3(0, 1.0, 0), -dir)
	if _prof_on:
		_mass_prof(t0, n)
	return n



## --swarmspike: a native step over 4 ms names its calls back (the native prof, drained every tick).
var _spike_on := OS.get_cmdline_user_args().has("--swarmspike")
func _spike_report(h0: int) -> void:
	var ms := (Time.get_ticks_usec() - h0) / 1000.0
	var np: Dictionary = _nx.take_prof()
	if h0 == 0 or ms < 4.0:
		return  # (h0 0: no --hitchsub, the step untimed)
	var keys := np.keys()
	keys.sort_custom(func(x, y): return np[x][0] > np[y][0])
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s %.2f ms x%d" % [k, np[k][0] / 1000.0, int(np[k][1])])
	LogBatch.out("SWARMSPIKE t%d %.1f ms: %s" % [_tick, ms, "  ".join(parts)])
