extends "res://scripts/allies_mech.gd"
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 6: the registry the BETA hunt, spawning, orders, brains, driving, guns, damage and wrecks
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.



func _new_ring(shader: String, n: int, dot: Texture2D) -> Ring:
	var r := Ring.new()
	r.mat = ShaderMaterial.new()
	r.mat.shader = load(shader)
	r.mat.set_shader_parameter("dot_tex", dot)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = n
	for i in n:
		mm.set_instance_custom_data(i, Color(-1000.0, 0.001, 0.0, 0.0))  # long dead
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = r.mat
	node.custom_aabb = AABB(Vector3(-40000, -12000, -40000), Vector3(80000, 24000, 80000))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # written once, aged in the shader
	add_child(node)
	r.mm = mm
	return r


# ------------------------------------------------------------------------------------------
# The registry
# ------------------------------------------------------------------------------------------

## Add something the BETA should attack (see the header). Returns its slot.
func register(u) -> int:
	u.slot = SLOT_BASE + units.size()
	units.append(u)
	_tg_gen += 1
	return u.slot


func unregister(u) -> void:
	var i := units.find(u)
	if i >= 0:
		units[i] = null  # (slots stay stable)
		_tg_gen += 1


func is_ally_slot(slot: int) -> bool:
	return slot >= SLOT_BASE


func unit_of(slot: int):
	var i := slot - SLOT_BASE
	return units[i] if i >= 0 and i < units.size() else null


## The registered units the swarm should hunt this tick (appended to `out`): the ones in
## contact. Cheap: the contact flag is refreshed at the units' think rate.
func swarm_targets(out: Array) -> void:
	if not _tg_new:
		_swarm_targets_old(out)
		return
	if _par:
		var a: Array = []
		_swarm_targets_old(a)
		var b: Array = []
		_swarm_targets_new(b)
		_par_note(0, a == b, "old %d targets, new %d" % [a.size(), b.size()])
		out.append_array(b)
		return
	_swarm_targets_new(out)


## swarm_targets over the registry's living entries (stage 4 of docs/multicore_plan.md; allies_state.gd _tg_new): the
## same units in the same order as _swarm_targets_old. The list is made again when the registry changes; what an
## entry is (a vehicle, one with `exposed`, another) is settled then, once.
func _swarm_targets_new(out: Array) -> void:
	if _tg_seen != _tg_gen:
		_tg_seen = _tg_gen
		_tg_list.clear()
		_tg_kind.clear()
		for u in units:
			if u == null:
				continue
			_tg_list.append(u)
			# (the defences' and the wall's units by their class: a typed read of `exposed` each tick, the most of them)
			_tg_kind.append(0 if u is Unit else (3 if u is Defences.DefUnit else (4 if u is SeawallSite.WallUnit else (1 if "exposed" in u else 2))))
	var since := _t - 4.0
	var list := _tg_list
	var kinds := _tg_kind
	for i in list.size():
		var k := kinds[i]
		if k == 3:
			var d: Defences.DefUnit = list[i]
			if d.exposed and d.alive:
				out.append(d)
		elif k == 4:
			var w: SeawallSite.WallUnit = list[i]
			if w.exposed and w.alive:
				out.append(w)
		elif k == 1:
			var e = list[i]
			if e.alive and e.exposed:
				out.append(e)
		elif k == 0:
			var v: Unit = list[i]
			if v.contact_t > since or v.latched > 0:
				if not v.alive or v.held_back:
					continue
				if v.prey_at != Vector3.INF and Vector2(v.pos.x - v.prey_at.x, v.pos.z - v.prey_at.z).length() > v.prey_r and v.latched <= 0:
					continue  # (prey only near its own spot)
				out.append(v)
		else:
			var g = list[i]
			if g.alive and _in_contact(g.pos):
				out.append(g)


## swarm_targets as it was: every slot of the registry (--ally-targets=old; --ally-parity's reference).
func _swarm_targets_old(out: Array) -> void:
	for u in units:
		if u == null or not u.alive:
			continue
		if u is Unit:
			if (u as Unit).held_back:
				continue
			if (u as Unit).prey_at != Vector3.INF and Vector2(u.pos.x - u.prey_at.x, u.pos.z - u.prey_at.z).length() > (u as Unit).prey_r and (u as Unit).latched <= 0:
				continue  # (prey only near its own spot)
			if (u as Unit).contact_t > _t - 4.0 or (u as Unit).latched > 0:
				out.append(u)
		elif "exposed" in u:
			if u.exposed:  # (a system that picks its own few: scripts/defences.gd, defence_picture.gd)
				out.append(u)
		elif _in_contact(u.pos):
			out.append(u)


func _in_contact(p: Vector3) -> bool:
	if _swarm == null:
		return false
	var e: Array = _gen_contact.get(p, [])
	if e.is_empty() or _t - float(e[0]) > 0.5:
		var on := (_swarm.nearest(p)[0] as float) < CONTACT_R
		if e.is_empty():
			_gen_contact[p] = [_t, on]
		else:
			e[0] = _t
			e[1] = on
		return on
	return bool(e[1])


## main.gd: a BETA attack on an allied slot (Swarm.player_hit). Returns true if it was ours.
func on_swarm_hit(slot: int, part: String, amount: float, kind: String) -> bool:
	if slot < SLOT_BASE:
		return false
	var u = unit_of(slot)
	if u != null and u.alive:
		u.ally_hit(part, amount, kind)
	return true


## main.gd: Tank-class clinging to an allied slot (Swarm.latched_changed).
func on_swarm_latched(slot: int, count: int) -> bool:
	if slot < SLOT_BASE:
		return false
	var u = unit_of(slot)
	if u != null and u.has_method("ally_latched"):
		u.ally_latched(count)
	return true


func _far_t(d: float) -> float:
	if aim.is_empty():
		return 0.0
	return clampf((d - float(aim.get("near", 500.0))) / maxf(float(aim.get("far", 2500.0)) - float(aim.get("near", 500.0)), 1.0), 0.0, 1.0)


func spawn_mission(mission: Dictionary) -> void:
	spectator = bool(mission.get("allies_spectator", false))
	aim = mission.get("ally_aim", {}) if mission.get("ally_aim") is Dictionary else {}
	for spec in mission.get("allies", []):
		if spec is Dictionary:
			spawn_group(spec)


## A named place (Terrain.point), [x, z] or {x, z}. INF if unknown.
static func point(p) -> Vector3:
	if p is Array and (p as Array).size() >= 2:
		return Vector3(float(p[0]), 0.0, float(p[1]))
	if p is Dictionary and p.has("x"):
		return Vector3(float(p["x"]), 0.0, float(p["z"]))
	if p is String:
		var d := Terrain.point(p)
		if not d.is_empty():
			return Vector3(float(d["x"]), 0.0, float(d["z"]))
		push_warning("Allies: no place called '%s' in zone %s" % [p, Terrain.zone])
	return Vector3.INF


## Spawn one group (see the header). Returns its index (order() takes its name or index).
func spawn_group(spec: Dictionary) -> int:
	var type := String(spec.get("type", "mbt"))
	if not defs.has(type):
		push_warning("Allies: unknown vehicle type '%s'" % type)
		return -1
	var def: Dictionary = defs[type]
	var at := point(spec.get("at", [0.0, 0.0]))
	if at == Vector3.INF:
		return -1
	var face := deg_to_rad(float(spec.get("face", 0.0)))
	var fb := Basis(Vector3.UP, face)
	var off: Array = spec.get("offset", [0.0, 0.0])
	at += fb * Vector3(float(off[0]), 0.0, float(off[1]))
	var count := int(spec.get("count", 1))
	var spacing := float(spec.get("spacing", float(def.get("radius", 4.0)) * 2.0 + 18.0))
	var form := String(spec.get("formation", "line"))
	var route := PackedVector3Array()
	for p in spec.get("route", []):
		var w := point(p)
		if w != Vector3.INF:
			route.append(w)
	var gi := groups.size()
	if JoinRun.host_live != null:
		JoinRun.host_live.allied(gi, spec)  # (for a pilot who joins later)
	var g := {"name": String(spec.get("name", "%s_%d" % [type, gi])), "units": [], "orders": String(spec.get("orders", "hold")),
		"rally": point(spec.get("rally")) if spec.has("rally") else Vector3.INF,
		"distance": float(spec.get("distance", 500.0))}
	groups.append(g)
	var prev: Unit = null
	for i in count:
		var slot_off := Vector3.ZERO
		var k := float(i) - (count - 1) * 0.5
		match form:
			"column":
				slot_off = Vector3(0, 0, i * spacing)
			"wedge":
				slot_off = Vector3(k * spacing, 0, absf(k) * spacing * 0.6)
			_:
				slot_off = Vector3(k * spacing, 0, 0)
		var dest := at + fb * slot_off
		var u := Unit.new()
		u.type = type
		u.def = def
		u.group = gi
		u.face = face
		u.mech_leash = float(spec.get("leash", MECH_LEASH))
		u.dest = dest
		u.spacing = spacing
		var towed := bool(def.get("towed", false)) or float(def.get("speed", 0.0)) <= 0.0
		if not route.is_empty() and not towed:
			# Start at the head of the route, strung out behind it in column, and drive it.
			var d0 := (route[1] - route[0]) if route.size() > 1 else (dest - route[0])
			d0.y = 0.0
			d0 = d0.normalized() if d0.length() > 0.1 else Vector3.FORWARD
			u.pos = route[0] - d0 * spacing * i
			u.yaw = atan2(-d0.x, -d0.z)
			u.route = route.duplicate()
			if String(g["orders"]) != "patrol":
				if not def.has("mech") and Terrain.deck != null and Terrain.deck.has_method("ramp_route") \
						and Terrain.deck.top_at(dest.x, dest.z) > -INF and Terrain.deck.top_at(u.route[u.route.size() - 1].x, u.route[u.route.size() - 1].z) == -INF:
					# (THE RAMPS: posted up on THE SEAWALL's walkway, it drives up the nearest ramp to it, not into the wall's face)
					var up: PackedVector3Array = Terrain.deck.ramp_route(u.route[u.route.size() - 1], dest)
					u.route.append_array(up)
					LogBatch.out("ALLIES %s for (%.0f, %.0f) on the walkway: up a ramp, %d points (its foot at (%.0f, %.0f))" % [type, dest.x, dest.z, up.size(),
						up[1].x if up.size() > 1 else 0.0, up[1].z if up.size() > 1 else 0.0])
				u.route.append(dest)
				u.ends = dest
				u.paused = bool(spec.get("waits", false))
			u.lead = prev
		else:
			u.pos = dest
			u.yaw = face
		u.loop = String(g["orders"]) == "patrol"
		u.livery = spec.get("livery", def.get("livery", ""))
		_add_vehicle(u)
		u.rk = float(spec.get("range_k", 1.0))
		if bool(spec.get("own", false)) and u.top > 0.0 and def.has("road_speed"):
			# (a mission maker's trucks, the Developer 2026-12-31: "realistic speeds on roads for custom missions": "road_speed" on a road, as ever
			# across country; a SPEED of their own holds everywhere, up to "road_speed")
			u.road_top = float(def["road_speed"])
			if spec.has("speed"):
				u.road_top = minf(u.road_top, float(spec["speed"]))
				u.top = u.road_top
				u.def = u.def.duplicate()
				u.def["speed"] = u.top
		elif spec.has("speed"):
			u.top = minf(u.top, float(spec["speed"]))  # (a group's own pace: a rear base's traffic; a mission maker's SPEED)
			if u.top > 0.0:
				u.def = u.def.duplicate()
				u.def["speed"] = u.top  # (what halt() and drive() bring it back to)
		u.held_back = spec.has("held_back")
		if spec.has("ammo_k"):
			for w in u.ammo.size():
				if u.ammo[w] > 0:
					u.ammo[w] = int(u.ammo[w] * float(spec["ammo_k"]))  # (a group's deeper magazines: BEACHHEAD's A-10s, nowhere to rearm)
		if spec.has("pace"):
			u.def = u.def.duplicate()
			u.def["speed"] = float(spec["pace"])  # (a group's own faster pace: BEACHHEAD's a6_gate; u.def's speed is what its walk comes back to)
			u.top = float(spec["pace"])
		g["ammo_k"] = float(spec.get("ammo_k", 1.0))  # (rearm: back to this many magazines)
		if spec.has("go_spacing"):
			g["go_spacing"] = float(spec["go_spacing"])  # ("go" orders: the line this wide where it's sent, _set_orders)
		g["units"].append(u)
		if spec.get("a10_rack", false) and def.has("mech"):  # (a reloading stand in front of it: A10Rack, the same everywhere)
			var rpos := u.pos + Basis(Vector3.UP, u.yaw) * Vector3(0.0, 0.0, -A10Rack.STAND_Z)
			rpos.y = Terrain.height(rpos.x, rpos.z)
			add_child(A10Rack.make(rpos, u.yaw))
		prev = u
	if spec.has("target"):
		var tp := point(spec["target"])
		for u in g["units"]:
			(u as Unit).fire_at = tp
	if spec.has("delay"):  # hold fire this long at first (scripted scenes)
		for u in g["units"]:
			for w in (u as Unit).cool.size():
				(u as Unit).cool[w] = float(spec["delay"]) + randf() * 2.0
	_set_orders(gi, String(g["orders"]), null, true)
	# "wrecked": N: the first N are already burning wrecks when the mission starts (a unit
	# that's been fighting a while: every machine does it the same way at spawn).
	for i in mini(int(spec.get("wrecked", 0)), (g["units"] as Array).size()):
		_destroy(g["units"][i], "wrecked at start")
	return gi


func _add_vehicle(u: Unit) -> void:
	var def := u.def
	u.mgr = self
	u.id = vehicles.size()
	u.hp_max = float(def.get("hp", 50.0))
	u.hp = u.hp_max
	u.armour = maxf(float(def.get("armour", 1.0)), 0.1)
	u.radius = float(def.get("radius", 4.0))
	u.top = float(def.get("speed", 0.0))
	u.pos.y = _ground(u.pos.x, u.pos.z)  # (on a pad's deck if it's put on one)
	u.sim_pos = u.pos
	u.up = Terrain.normal(u.pos.x, u.pos.z)
	u.think_i = u.id
	u.tr_rate = deg_to_rad(float(def.get("turret_rate", 40.0)))
	u.gun_rate = deg_to_rad(float(def.get("gun_rate", 15.0)))
	u.gmin = deg_to_rad(float(def.get("gun_min", -8.0)))
	u.gmax = deg_to_rad(float(def.get("gun_max", 20.0)))
	u.trav = deg_to_rad(float(def.get("traverse", 360.0)))
	u.deploy = float(def.get("deploy", 0.0))
	u.tracked = bool(def.get("tracked", false))
	u.turn_rate = deg_to_rad(float(def.get("turn", 30.0)))
	u.accel = float(def.get("accel", 2.0))
	var nw: int = (def.get("weapons", []) as Array).size()
	u.cool.resize(nw)
	u.burst.resize(nw)
	u.btime.resize(nw)
	u.salvos.resize(nw)
	u.akind.resize(nw)
	u.ammo.resize(nw)
	u.tk.resize(nw)
	for w in nw:
		u.cool[w] = randf_range(0.5, 3.0)
		u.baim.append(Vector3.INF)
		u.wcur.append(-1)
		u.ammo[w] = int((def["weapons"][w] as Dictionary).get("ammo", -1))
	vehicles.append(u)
	_act_dirty = true
	register(u)
	var kit: Kit = _walker_kit(def) if def.has("scene") or def.has("mech") else _kit(String(def.get("mesh", u.type)))
	u.kit = kit
	if kit.n >= kit.cap:
		_grow(kit, maxi(8, kit.cap * 2))
	u.ki = kit.n
	kit.n += 1
	kit.ids.append(u.id)
	for mm in kit.all():
		(mm as MultiMesh).visible_instance_count = -1  # (_trim_kits: till the next look at the distances)
	_wreck_tint(u)  # (its custom data: its number)
	# Crew.
	u.crew0 = _fu.size()
	for c in def.get("crew", []):
		var part := 1 if String(c[3]) == "turret" else 0
		var pose := {"stand": 0, "hatch": 2, "sit": 3}.get(String(c[4]), 0) as int
		_add_figure(u.id, Vector3(float(c[0]), float(c[1]), float(c[2])), part, pose, deg_to_rad(float(c[5])))
	u.crew_n = _fu.size() - u.crew0
	var nt := int(def.get("troops", 0))
	if nt > 0:
		u.troops0 = _fu.size()
		u.troops_n = nt
		u.troops_fig = nt
		for i in nt:
			_add_figure(u.id, u.pos, 2, 0, 0.0)
			_falive[_fu.size() - 1] = 1
			_fshow[_fu.size() - 1] = 255  # inside until they dismount
	if def.has("mech"):
		_mech_add(u)
	elif def.has("scene"):
		_walker_add(u)
	u.plain = kit.gun == null and nw == 0 and u.walker == null and def.has("weapons")
	_place(u)
	_reset_interp(u)


## A walker's kit: empty MultiMeshes (the per-vehicle code keeps working, drawing nothing) and its gun geometry from
## the data: "turret_at" the torso's pivot in the hull frame (forward -z), the gun frame there too.
func _walker_kit(def: Dictionary) -> Kit:
	var key := "scene:" + String(def.get("scene", def.get("mech", "")))
	if _kits.has(key):
		return _kits[key]
	if _empty_mesh == null:
		_empty_mesh = ArrayMesh.new()
	var k := Kit.new()
	k.parts = {}
	k.hull = _new_mm(_empty_mesh, 0)
	k.tur = _new_mm(_empty_mesh, 0)
	k.gun = _new_mm(_empty_mesh, 0)
	var ta: Array = def.get("turret_at", [0.0, 2.0, 0.0])
	k.turret_at = Vector3(float(ta[0]), float(ta[1]), float(ta[2]))
	k.gun_at = Vector3.ZERO
	k.muzzle = Vector3(0, 0, -2)
	k.mg_at = Vector3.ZERO
	_kits[key] = k
	return k


func _walker_add(u: Unit) -> void:
	u.leg_hp = Vector2.ONE * float(u.def.get("leg_hp", 0.0))
	u.solid_r = float(u.def.get("solid_r", 0.0))
	if u.solid_r > 0.0:
		_solid_ids.append(u.id)  # (stage 4: Allies.update's solids)
	u.walker = _walker_model(u, String(u.def["scene"]), false)
	if u.def.has("scene_far"):
		u.walker_far = _walker_model(u, String(u.def["scene_far"]), true)
		u.walker_far.visible = false


func _walker_model(u: Unit, path: String, far: bool) -> Node3D:
	var m := (load(path) as PackedScene).instantiate() as Node3D
	add_child(m)
	A6Livery.apply(m, u.livery if String(u.livery) != "" else A6Livery.DEFAULT, far)
	if far:
		for gi: GeometryInstance3D in m.find_children("*", "GeometryInstance3D", true, false):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sks := m.find_children("*", "Skeleton3D", true, false)
	var aim := A6Aim.new()
	aim.space = self  # (world positions, not the render origin's)
	if not sks.is_empty():
		var sk := sks[0] as Skeleton3D
		sk.add_child(aim)
		# The wrist guns' muzzles at rest, in the skeleton's frame (their "at" is in the gun frame, which at rest is the
		# hull's lifted to turret_at; the model is the hull turned about), so A6Aim carries them on the swung forearms.
		# (and the pods' 57 mm on their pylons: "pod")
		var wi := _arm_weapon(u)
		var pi := _mount_weapon(u, "pod")
		if not far:
			var to_sk := sk.global_transform.affine_inverse() * m.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO).affine_inverse()
			if wi >= 0:
				for q: Vector3 in u.def["weapons"][wi]["_at"]:
					aim.muzzles.append(to_sk * (u.kit.turret_at + q))
			if pi >= 0:
				for q: Vector3 in u.def["weapons"][pi]["_at"]:
					aim.pod_muzzles.append(to_sk * (u.kit.turret_at + q))
	u.walk_aim.append(aim)
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for a in ["walk", "idle", "lie_back"]:
			if ap.has_animation(a):
				ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		u.anim_down = ap.has_animation("knock_back")
		ap.play("idle")
		ap.seek(randf() * ap.current_animation_length, true)  # (out of step with each other)
		ap.active = not far
	u.walk_ap.append(ap)
	return m


# ------------------------------------------------------------------------------------------
# Orders
# ------------------------------------------------------------------------------------------

## Give a group (its name or index) new orders: hold / advance / retreat / fire_at / patrol.
## `target`: a place for fire_at (named, [x, z]), or where to advance on / fall back to.
## Every weapon of a group's units back to full (the story cue "ally_rearm": BEACHHEAD's A-10s, rearmed off the FOB's trucks on
## the strand before they go up to the gate). Host: the clients see the guns firing again.
func rearm(group: String) -> int:
	var n := 0
	for g in groups:
		if String(g["name"]) != group:
			continue
		for u: Unit in g["units"]:
			if not u.alive:
				continue
			var ws: Array = u.def.get("weapons", [])
			for w in mini(ws.size(), u.ammo.size()):
				var full := int((ws[w] as Dictionary).get("ammo", -1))
				if full > 0:
					u.ammo[w] = int(full * float(g.get("ammo_k", 1.0)))
			n += 1
	return n


func order(group, what: String, target = null) -> void:
	var gi := -1
	if group is int:
		gi = group
	else:
		for i in groups.size():
			if String(groups[i]["name"]) == String(group):
				gi = i
	if gi < 0 or gi >= groups.size():
		if not _no_group.has(str(group)):
			_no_group[str(group)] = true
			# (a log line, once a name: push_warning's backtrace was ~6 ms each, and HIVE BEACH: HORDE's push ordered eight
			# groups not there in one tick: a 50 ms hitch)
			LogBatch.out("ALLIES no group '%s' to order (%s)" % [group, what])
		return
	if what == "expose":
		for u: Unit in groups[gi]["units"]:
			u.held_back = false
		return
	if what in ["stop", "drive"]:
		# (a convoy halted where it is, and sent on: its route and its orders stay)
		for u: Unit in groups[gi]["units"]:
			u.paused = what == "stop"
			u.parked = false
		return
	_set_orders(gi, what, target)


var _no_group := {}  # (order(): the names already told of, not there)


func _set_orders(gi: int, what: String, target, initial := false) -> void:
	var g: Dictionary = groups[gi]
	g["orders"] = what
	var list: Array = g["units"]
	if list.is_empty():
		return
	var tp := point(target) if target != null else Vector3.INF
	if what == "retreat" and tp != Vector3.INF:
		g["rally"] = tp  # (fall back to there)
		tp = Vector3.INF
	var c := Vector3.ZERO
	for u in list:
		c += (u as Unit).pos
	c /= list.size()
	var threat := tp if tp != Vector3.INF else _threat_point(c)
	var away := Vector3(c.x - threat.x, 0, c.z - threat.z).normalized() if threat != Vector3.INF else Vector3.BACK
	var go_i := 0
	for u: Unit in list:
		u.order = what
		u.parked = false
		if initial:
			continue  # (a fresh group drives its route to its place first)
		u.paused = false
		match what:
			"go":
				# All the way to the place, in line across the way there; holds when it arrives (_drive). "advance" is a bound
				# of up to "distance" that stops 900 m short (the Developer 2026-11-06, BEACHHEAD: the army and the TSAs never
				# reached the gate on it, and the engineers need to).
				if tp != Vector3.INF and u.alive:
					var way := Vector3(tp.x - c.x, 0.0, tp.z - c.z)
					way = way.normalized() if way.length() > 1.0 else Vector3.FORWARD
					u.dest = tp + Vector3(-way.z, 0.0, way.x) * (float(go_i) - (list.size() - 1) * 0.5) * float(g.get("go_spacing", u.spacing))  # (go_spacing: a group spread wider where it's sent than in its spawn, BEACHHEAD's A-10s)
					u.face = atan2(-way.x, -way.z)
					u.route.clear()
					u.wi = 0
					u.loop = false
					u.lead = null
					go_i += 1
			"fire_at":
				if tp != Vector3.INF:
					u.fire_at = tp
			"advance":
				# Toward the threat (or the given point) by up to "distance", stopping ~900 m short
				# of it; already that close, they carry on to where they were going.
				if threat != Vector3.INF:
					var gap := Vector2(threat.x - c.x, threat.z - c.z).length()
					var go := clampf(gap - 900.0, 0.0, float(g["distance"]))
					if go > 30.0:
						var base := u.dest if is_finite(u.dest.x) and u.route.is_empty() else u.pos
						u.dest = base - away * go
						u.face = atan2(away.x, away.z)
						u.route.clear()
						u.loop = false
			"retreat":
				var r: Vector3 = g["rally"]
				u.dest = (r + (u.pos - c)) if r != Vector3.INF else u.pos + away * 800.0
				u.face = atan2(away.x, away.z)
				u.route.clear()
				u.loop = false
			"hold":
				if not u.route.is_empty() and u.wi < u.route.size():
					pass  # (still driving to its place: it holds there)
				elif not is_finite(u.dest.x):
					u.dest = u.pos
		_ramp_way(u)


var _route_log := "--ally-route-log" in OS.get_cmdline_user_args()  # (tests: each moving vehicle's place and route step every 5 s)


## THE RAMPS (THE SEAWALL, 2026-11-21): a ground vehicle sent from the walkway to the ground, or from the ground up onto it,
## by a straight line (its new orders' route cleared) goes by a ramp instead (SeawallSite.ramp_route; down: the same way back).
func _ramp_way(u: Unit) -> void:
	if u.def.has("mech") or not u.alive or not u.route.is_empty() or not is_finite(u.dest.x):
		return
	var dk = Terrain.deck
	if dk == null or not dk.has_method("ramp_route"):
		return
	var on: bool = dk.top_at(u.pos.x, u.pos.z) > -INF
	var to_on: bool = dk.top_at(u.dest.x, u.dest.z) > -INF
	if on == to_on:
		return
	var way: PackedVector3Array = dk.ramp_route(u.pos, u.dest) if to_on else dk.ramp_route(u.dest, u.pos)
	if way.is_empty():
		return
	if not to_on:
		way.reverse()
	u.route = way
	u.route.append(u.dest)
	u.wi = 0
	u.lead = null


## Drive one vehicle along world points to the last of them (REFUGEE EXTRACTION's convoys:
## scripts/evac.gd), keeping its gap behind `lead` in column, at most `top` m/s (0: its own top
## speed). The host's call (clients see it through the state stream). Parks at the end.
func drive(u: Unit, pts: PackedVector3Array, lead: Unit = null, spacing := 24.0, top := 0.0) -> void:
	if pts.is_empty() or not u.alive:
		return
	u.route = pts.duplicate()
	u.wi = 0
	u.loop = false
	u.dest = pts[pts.size() - 1]
	u.lead = lead
	u.spacing = spacing
	u.parked = false
	u.order = "move"
	u.top = float(u.def.get("speed", 10.0)) if top <= 0.0 else minf(float(u.def.get("speed", top)), top)


## Tests (--kill-allies): the group destroyed.
func kill_group(gname: String) -> void:
	for g in groups:
		if String(g["name"]) == gname:
			for u: Unit in g["units"]:
				if u.alive:
					_destroy(u, "test")


## A group by name: [ever spawned, how many alive, how many of those within r of `at`, the nearest alive's distance].
func group_state(gname: String, at: Vector3, r: float) -> Array:
	for g in groups:
		if String(g["name"]) != gname:
			continue
		var alive := 0
		var near := 0
		var best := INF
		for u: Unit in g["units"]:
			if not u.alive:
				continue
			alive += 1
			var d := Vector2(u.pos.x - at.x, u.pos.z - at.z).length()
			best = minf(best, d)
			if d < r:
				near += 1
		return [true, alive, near, best]
	return [false, 0, 0, INF]


const ARRIVE_R := 45.0  # m of its own place at the end of its route


## How many of a group with a route have got to the end of it, alive (a mission maker's convoy: StoryEvents' "arrive").
func arrived(gname: String) -> int:
	var n := 0
	for g in groups:
		if String(g["name"]) == gname:
			for u: Unit in g["units"]:
				if u.alive and u.ends != Vector3.INF and Vector2(u.pos.x - u.ends.x, u.pos.z - u.ends.z).length() < ARRIVE_R:
					n += 1
	return n


## The middle of what's left of a group; INF: none of it is (or it isn't here yet).
func middle(gname: String) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for g in groups:
		if String(g["name"]) == gname:
			for u: Unit in g["units"]:
				if u.alive:
					c += u.pos
					n += 1
	return c / n if n > 0 else Vector3.INF


## Stop a vehicle dead where it is (a breakdown) or let it go again.
func halt(u: Unit, on: bool) -> void:
	if on:
		u.top = 0.0
		u.speed = 0.0
		u.vel = Vector3.ZERO
	else:
		u.top = float(u.def.get("speed", 10.0))
		u.parked = false


## Out of the fight for good (a convoy that got out): the BETA stop hunting it; it stays parked.
func retire(u: Unit) -> void:
	unregister(u)
	u.contact_t = -100.0


func _lod_tick(dt: float) -> void:
	_lod_t -= dt
	if _lod_t > 0.0:
		return
	_lod_t = 0.5
	var eyes: PackedVector3Array = _swarm.eyes if _swarm != null else PackedVector3Array()
	var zcam: Camera3D = null
	var mag := 1.0
	var z = Game.zoom
	if z != null and z.shown:
		zcam = z.cam
		mag = maxf(float(z.magnification()), 1.0)
	for u in vehicles:
		var n := 1
		if not eyes.is_empty() and u.alive and u.latched == 0:
			var d2 := INF
			for q in eyes:
				d2 = minf(d2, (q.x - u.pos.x) * (q.x - u.pos.x) + (q.z - u.pos.z) * (q.z - u.pos.z))
			if d2 >= Swarm.EYE_LOD_MID * Swarm.EYE_LOD_MID:
				n = 3 if d2 >= Swarm.EYE_LOD_FAR * Swarm.EYE_LOD_FAR and u.near_d > 300.0 else 2
			elif d2 >= LOD_NEAR * LOD_NEAR:
				n = 2
				if zcam != null and zcam.is_position_in_frustum(Game.to_render(u.pos)) \
						and (zcam.global_position + Game.origin).distance_to(u.pos) / mag < LOD_NEAR:
					n = 1
		if u.def.has("_dz"):
			n = maxi(n, 2)  # (THE SEAWALL's walkway posts: parked, 45 of them; their guns laid and fired every 2nd tick, SeawallSite._posts_tick)
		u.lod_n = n if not Swarm.half_on else (n + 1) / 2  # (--half-ai: its ticks are two already)
	_sleep_tick(eyes)


## OUT OF THE FIGHT (allies_state.gd SLEEP_R): which vehicles sleep. On the host, with _lod_tick (every 0.5 s).
func _sleep_tick(eyes: PackedVector3Array) -> void:
	var off := "--ally-sleep=off" in OS.get_cmdline_user_args()  # (tests: a before / after)
	var bl: Array = []  # [x, z, reach] of every formation that's awake and has anyone left
	if _swarm != null and not off:
		for b in _swarm.blobs:
			if bool(b.get("asleep", false)) or (b.get("creatures", []) as Array).is_empty():
				continue
			var bp: Vector3 = b["pos"]
			bl.append(Vector3(bp.x, bp.z, SLEEP_BETA + maxf(float(b.get("rx", 0.0)), float(b.get("rz", 0.0)))))
	var n := 0
	for u in vehicles:
		var s := false
		if not off and u.alive and u.parked and u.latched == 0 and u.walker == null and u.order == "hold" and not eyes.is_empty():
			var r := WAKE_R if u.asleep else SLEEP_R
			s = true
			for q in eyes:
				if (q.x - u.pos.x) * (q.x - u.pos.x) + (q.z - u.pos.z) * (q.z - u.pos.z) < r * r:
					s = false
					break
			if s:
				for b3 in bl:
					if (b3.x - u.pos.x) * (b3.x - u.pos.x) + (b3.y - u.pos.z) * (b3.y - u.pos.z) < b3.z * b3.z:
						s = false
						break
		if s != u.asleep:
			u.asleep = s
			u.lod_acc = 0.0
			_act_dirty = true
		if s:
			n += 1
	asleep_n = n


func _contact_count() -> int:
	var n := 0
	for u in vehicles:
		if u.alive and (u.contact_t > _t - 4.0 or u.latched > 0):
			n += 1
	return n


## The swarm's living individuals, 10 Hz: where they are, what kind, how fast they move.
func _cache_beta() -> void:
	var cr: Array = _swarm.creatures
	if _cprev.size() != cr.size():
		_cprev.resize(cr.size())
		_cvel.resize(cr.size())
		_cprev.fill(Vector3.INF)
	if not _apk_tried:
		_apk_start()
	if _apk != null:
		# (WINGPICK: the walk in one C++ pass over the store, AllyPick.cache; --swarm=gd: _cache_walk_gd)
		var r: Array = _apk.cache(_swarm._active, _swarm, _cprev, _cvel)
		_ac = r[0]
		_ap = r[1]
		_ak = r[2]
		_ai = r[3]
		_cprev = r[4]
		_cvel = r[5]
	else:
		_cache_walk_gd()
	_refresh_mass()


## _cache_beta's walk in GDScript (WINGPICK's fallback).
func _cache_walk_gd() -> void:
	_ac.clear()
	_ap.clear()
	_ak.clear()
	_ai.clear()
	for c in _swarm._active:
		if not Swarm.balive(c) or Swarm.blatched(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		var id: int = c["id"]
		var pv := _cprev[id]
		_cvel[id] = (p - pv) * 10.0 if pv.x != INF and pv.distance_squared_to(p) < 64.0 else Vector3.ZERO
		_cprev[id] = p
		_ac.append(c)
		_ap.append(p)
		_ak.append(KIND_I.get(Swarm.bkind(c), 0))
		_ai.append(id)


# --- brains (host) ---

func _think(u: Unit, _dt: float) -> void:
	if u.def.has("_dz") and (_tick / maxi(roundi(Engine.physics_ticks_per_second / Engine.time_scale / THINK_HZ / (2.0 if Swarm.half_on else 1.0)), 1) + u.id) % 2 == 1 and u.latched == 0:
		return  # (THE SEAWALL's walkway posts: parked, they look about at half the rate, SeawallSite._posts_tick)
	# Contact: how close the BETA are (a formation's edge; the individuals seen while scanning).
	var hq := Hitch.ts()
	u.near_d = _edge(u.pos)
	hq = Hitch.lap2("ally.th.edge", hq)
	# Where to go.
	if not u.route.is_empty() and u.wi < u.route.size():
		var w := u.route[u.wi]
		if Vector2(w.x - u.pos.x, w.z - u.pos.z).length() < 9.0 + u.speed * 0.6:
			u.wi += 1
			if u.wi >= u.route.size() and u.loop:
				u.wi = 0
	# Weapons: lay each one. The turret follows the first weapon on it that has something; pintle
	# guns ("mount": "mg") swing on their own. One scan of the individuals serves them all.
	var weapons: Array = u.def["weapons"]
	if weapons.is_empty():
		_contact(u)
		return
	var best_aim := Vector3.INF
	var best_w := -1
	var scanned := false
	if u.def.has("focus") and authority:
		_walker_focus(u)
		hq = Hitch.lap2("ally.th.focus", hq)
	for w in weapons.size():
		var wd: Dictionary = weapons[w]
		var k: int = wd["_k"]
		if k >= K_INDIRECT:
			if u.speed > 0.3 or u.stopped_t < u.deploy or u.order == "retreat":
				u.baim[w] = Vector3.INF
				continue
			if u.burst[w] > 0:
				continue  # mid-salvo
			if u.baim[w] == Vector3.INF:
				hq = Hitch.ts()
				u.baim[w] = _indirect_aim(u, wd)  # (kept until it's fired: the gun takes a while to lay)
				Hitch.lap_s("ally.th.indirect", hq)
		else:
			if not scanned:
				scanned = true
				hq = Hitch.ts()
				_scan(u, float(u.def["_reach"]) * u.rk)
				Hitch.lap_s("ally.th.scan", hq)
			# (a weapon with "prefer": "swarm": a formation's mass in reach before any one creature)
			# (a weapon with "prefer": "swarm": the thick of the creatures it can see; a formation's far mass when there's none: _mass_aim's point is only
			# somewhere on its edge, most rounds into empty ground: the Developer 2026-11-07 "it didnt seem to be attacking", 2000 rounds for 25 kills)
			var swarmer := String(wd.get("prefer", "")) == "swarm"
			if swarmer and w == 1 and u.def.has("mech"):
				hq = Hitch.ts()
				_mech_second(u, wd)
				Hitch.lap_s("ally.th.second", hq)
				if best_w < 0 and u.baim[w] != Vector3.INF:
					best_aim = u.baim[w]
					best_w = w
				continue
			if swarmer and u.sw_t[w] > 0.0:
				u.baim[w] = _sweep_at(u, w)  # (mid-sweep: _mech_tick walks it)
				u.akind[w] = u.sw_mass[w]
				if not wd["_ind"] and best_w < 0:
					best_aim = u.baim[w]
					best_w = w
				continue
			hq = Hitch.ts()
			var c := _target_for(u, wd, w)
			Hitch.lap_s("ally.th.target", hq)
			if c.is_empty():
				if w == 0:
					u.target = -1
				var keep: bool = not swarmer and u.baim[w] != Vector3.INF and u.akind[w] == 1  # (the A-10: a fresh look after each sweep, not its last point held) and u.baim[w].distance_to(u.pos) < float(wd["range"]) * u.rk
				if not keep:
					var mass := Vector3.INF
					if swarmer:
						mass = _mass_aim(u, wd, MECH_MASS_MIN)
						if mass != Vector3.INF and mass.distance_to(u.pos) > MECH_OPEN_R:
							mass = Vector3.INF
						var stray := false
						if mass == Vector3.INF and authority:
							mass = _stray_aim(u)
							stray = mass != Vector3.INF
						if stray:
							_mech_sweep(u, w, mass, -6.0, 6.0, 0.0, true)  # (a short pass over them, MECH_SWEEP_MIN wide)
						elif mass != Vector3.INF and authority:
							_mech_sweep(u, w, mass, -MECH_SWEEP_MASS * 0.5, MECH_SWEEP_MASS * 0.5, 15.0, true)
							if u.sw_t[w] > 0.0:
								mass = _sweep_at(u, w)
					elif bool(wd.get("mass", false)):
						mass = _mass_aim(u, wd)
					elif u.fire_at != Vector3.INF and k == K_SHELL and u.fire_at.distance_to(u.pos) < float(wd["range"]) * u.rk:
						mass = u.fire_at
					u.baim[w] = mass
				u.akind[w] = 1
			else:
				u.baim[w] = _lead(u, wd, c)
				u.akind[w] = 0
				if w == 0:
					u.target = int(c["id"])
		if not wd["_ind"] and best_w < 0 and u.baim[w] != Vector3.INF:
			best_aim = u.baim[w]
			best_w = w
	if best_w < 0 and u.focus_on and not u.downed:
		best_aim = u.focus_p  # (nothing to shoot yet: faced on the fight it's chosen, ready)
	u.aim = best_aim
	u.aim_w = best_w
	hq = Hitch.ts()
	_lay(u)
	_contact(u)
	Hitch.lap_s("ally.th.lay_contact", hq)


func _contact(u: Unit) -> void:
	if u.near_d < CONTACT_R:
		u.contact_t = _t
	# Dismounts: out when the BETA are coming and the vehicle is holding; back in to move.
	if u.troops_n > 0:
		var want_out := u.order == "hold" and u.speed < 0.5 and (u.near_d < 1100.0 or (u.def.has("always_out") and not u.held_back)) and u.stopped_t > 2.0  # ("always_out": an engineer squad has work to do outside)
		if want_out != u.troops_out:
			_troops(u, want_out)
		elif u.troops_out:
			_troops_fight(u)


## One pass over a rotating window of the cached individuals (SCAN_N of them) within `reach`.
func _scan(u: Unit, reach: float) -> void:
	var n := _ap.size()
	if _apk == null or n == 0:
		_scan_gd(u, reach)
		return
	# (WINGPICK: the window's walk in one C++ pass, AllyPick.scan; --swarm=gd: _scan_gd)
	var r: PackedFloat64Array = _apk.scan(_ap, _ak, _ai, (u.id * 37 + _tick) % n, mini(n, SCAN_N), u.pos, PackedFloat64Array([reach, float(u.def.get("_dz", 0.0)),
		1.0 if u.focus_on else 0.0, u.focus_dir.x, u.focus_dir.y, u.focus_cos, 1.0 if bool(u.def.get("one_each", false)) else 0.0, u.id, _t]), _claims)
	_sc_big = int(r[0])
	_sc_big_d = r[1]
	_sc_small = int(r[2])
	_sc_small_d = r[3]
	_sc_heavy = int(r[4])
	_sc_heavy_d = r[5]
	u.near_d = minf(u.near_d, sqrt(r[6]))


## _scan's walk in GDScript (WINGPICK's fallback).
func _scan_gd(u: Unit, reach: float) -> void:
	_sc_big = -1
	_sc_small = -1
	_sc_heavy = -1
	_sc_big_d = INF
	_sc_small_d = INF
	_sc_heavy_d = INF
	var n := _ap.size()
	if n == 0:
		return
	var bs := INF
	var ss := INF
	var hs := INF
	var near2 := INF
	var r2 := reach * reach
	var look := mini(n, SCAN_N)
	var start := (u.id * 37 + _tick) % n
	var one := bool(u.def.get("one_each", false))
	var dzk := float(u.def.get("_dz", 0.0))  # (posted up on THE SEAWALL's walkway: what's under its gun's floor isn't for it, SeawallSite._posts_tick)
	var ux := u.pos.x
	var uz := u.pos.z
	for k in look:
		var i := start + k
		if i >= n:
			i -= n
		var p := _ap[i]
		var dx := p.x - ux
		var dz := p.z - uz
		var d2 := dx * dx + dz * dz
		if d2 < near2:
			near2 = d2
		if d2 > r2:
			continue
		var d := sqrt(d2)
		if dzk > 0.0 and u.pos.y - p.y > d * dzk:
			continue
		if u.focus_on and d > 1.0 and dx * u.focus_dir.x + dz * u.focus_dir.y < u.focus_cos * d:
			continue  # (outside its focus: _walker_focus)
		var ki: int = _ak[i]
		var sb: float = d / W_BIG[ki]
		var sm: float = d / W_SMALL[ki]
		if sb < bs:
			bs = sb
			_sc_big = i
			_sc_big_d = d
		if ki >= 2 and sb < hs:
			hs = sb
			_sc_heavy = i
			_sc_heavy_d = d
		if sm < ss and not (one and ki < 2 and _claim_other(int(_ac[i]["id"]), u.id)):
			ss = sm
			_sc_small = i
			_sc_small_d = d
	u.near_d = minf(u.near_d, sqrt(near2))


func _walker_focus(u: Unit) -> void:
	if _t < u.focus_t:
		return
	u.focus_t = _t + 1.0
	var reach := float(u.def["_reach"]) * u.rk
	var r2 := reach * reach
	var bw := deg_to_rad(FOCUS_BIN)
	var lim := minf(u.trav, PI) + bw
	var nb := maxi(int(ceil(2.0 * lim / bw)), 1)
	var sc := PackedFloat32Array()
	var sb := PackedFloat32Array()
	var sd := PackedFloat32Array()
	sc.resize(nb)
	sb.resize(nb)
	sd.resize(nb)
	for i in _ap.size():
		var p := _ap[i]
		var dx := p.x - u.pos.x
		var dz := p.z - u.pos.z
		var d2 := dx * dx + dz * dz
		if d2 > r2:
			continue
		var b := angle_difference(u.yaw, atan2(-dx, -dz))  # (off its hull's front)
		if absf(b) >= lim:
			continue
		var d := sqrt(d2)
		var k := clampi(int((b + lim) / bw), 0, nb - 1)
		var wgt: float = FOCUS_W[mini(_ak[i], FOCUS_W.size() - 1)] * (1.0 + 3.0 * clampf(1.0 - d / 400.0, 0.0, 1.0)) * (4.0 if d < FOCUS_CLOSE else 1.0)
		sc[k] += wgt
		sb[k] += wgt * b
		sd[k] += wgt * d
	var best := -1
	var bs := 0.0
	var s := PackedFloat32Array()
	s.resize(nb)
	for k in nb:
		s[k] = sc[k] + 0.5 * ((sc[k - 1] if k > 0 else 0.0) + (sc[k + 1] if k < nb - 1 else 0.0))
		if s[k] > bs:
			bs = s[k]
			best = k
	if best < 0:
		u.focus_on = false
		return
	if u.focus_on:  # (held, unless somewhere else is clearly the bigger fight)
		var kc := clampi(int((angle_difference(u.yaw, u.focus_b) + lim) / bw), 0, nb - 1)
		if s[kc] > 0.0 and bs < s[kc] * FOCUS_SWITCH:
			best = kc
	var ws := 0.0
	var wb := 0.0
	var wd := 0.0
	for k in range(maxi(best - 1, 0), mini(best + 2, nb)):
		ws += sc[k]
		wb += sb[k]
		wd += sd[k]
	if ws <= 0.0:
		u.focus_on = false
		return
	u.focus_b = u.yaw + wb / ws
	u.focus_dir = Vector2(-sin(u.focus_b), -cos(u.focus_b))
	u.focus_cos = cos(deg_to_rad(float(u.def["focus"])))
	var fd := wd / ws
	u.focus_p = u.pos + Vector3(u.focus_dir.x, 0.0, u.focus_dir.y) * fd
	u.focus_p.y = Terrain.height(u.focus_p.x, u.focus_p.z) + 3.0
	u.focus_on = true


## How far a point is from the nearest awake formation's edge (negative: inside). Swarm.nearest
## without its Array.
func _edge(p: Vector3) -> float:
	if _apk == null:
		return _edge_gd(p)
	# (WINGPICK: the awake formations' rows once a tick, then each unit's walk of them in C++: AllyPick.edge)
	if _edge_tick != _tick:
		_edge_tick = _tick
		_edge_rows = _apk.edge_rows(_swarm.blobs)
	return _apk.edge(_edge_rows, p)


## _edge's walk in GDScript (WINGPICK's fallback).
func _edge_gd(p: Vector3) -> float:
	var best := INF
	for b in _swarm.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var rx: float = b["rx"]
		var rz: float = b["rz"]
		var e := Vector2((p.x - bp.x) / rx, (p.z - bp.z) / rz).length()
		best = minf(best, (e - 1.0) * minf(rx, rz))
	return best


## The A-10's leftovers (the Developer 2026-11-07 "finish it all"): a formation too small to be a swarm (under MECH_MASS_MIN) still in its mass,
## within MECH_STRAY_R and in sight: its nearest one's place. They used to be left alone till they broke off, sometimes never (rolling up to it
## dormant). The nearest such, or INF.
func _stray_aim(u: Unit) -> Vector3:
	var best := Vector3.INF
	var bd := MECH_STRAY_R
	for bi in _swarm.blobs.size():
		if bi >= _bmass.size() or _bmass[bi] == 0:
			continue
		var b: Dictionary = _swarm.blobs[bi]
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if Vector2(bp.x - u.pos.x, bp.z - u.pos.z).length() - maxf(float(b["rx"]), float(b["rz"])) > bd:
			continue
		var live := 0
		var near := Vector3.INF
		var nd := INF
		var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
		var dt := Swarm._cur._det
		var of := Swarm._cur._off
		for cr in b["creatures"]:
			var id: int = cr["id"]
			if al[id] != 0 and dt[id] == 0:
				live += 1
				var off: Vector3 = of[id]
				var p := Vector3(bp.x + off.x, 0.0, bp.z + off.z)
				var d := Vector2(p.x - u.pos.x, p.z - u.pos.z).length()
				if d < nd:
					nd = d
					near = p
		if live == 0 or live >= MECH_MASS_MIN or nd >= bd or nd < 30.0:
			continue
		near.y = Terrain.height(near.x, near.z) + 1.5
		if _sight(_muzzle(u, 0), near + Vector3(0, 3, 0)):
			best = near
			bd = nd
	return best


## Artillery: the fire mission's point, or the nearest formation in range, with spread; never
## where it would land among our own.
func _indirect_aim(u: Unit, wd: Dictionary) -> Vector3:
	var rng: float = wd["range"]
	var mn := float(wd.get("min", 0.0))
	var sp := float(wd.get("spread", 50.0))
	var a := Vector3.INF
	if u.fire_at != Vector3.INF:
		a = u.fire_at + Vector3(randf_range(-sp, sp), 0, randf_range(-sp, sp))
	else:
		var best := INF
		for bi in _swarm.blobs.size():
			if bi >= _bmass.size() or _bmass[bi] == 0:
				continue
			var b: Dictionary = _swarm.blobs[bi]
			var bp: Vector3 = b["pos"]
			var rx: float = b["rx"]
			var rz: float = b["rz"]
			var d := Vector2(bp.x - u.pos.x, bp.z - u.pos.z).length()
			if d < mn or d > rng + rx or d > best:
				continue
			best = d
			# Somewhere in its near half.
			var to := Vector3(u.pos.x - bp.x, 0, u.pos.z - bp.z).normalized()
			a = bp + Vector3(to.x * rx * randf_range(0.0, 0.7), 0, to.z * rz * randf_range(0.0, 0.7)) \
				+ Vector3(randf_range(-0.5, 0.5) * rx, 0, randf_range(-0.5, 0.5) * rz)
	if a == Vector3.INF:
		return a
	var d := Vector2(a.x - u.pos.x, a.z - u.pos.z).length()
	if d < mn or d > rng:
		return Vector3.INF
	# Danger close: not on top of our own (or the pilots).
	var safe := float(wd.get("splash", 20.0)) * 4.0
	for o in vehicles:
		if o.alive and Vector2(o.pos.x - a.x, o.pos.z - a.z).length() < safe:
			return Vector3.INF
	if Game.player and Vector2(Game.player.pos.x - a.x, Game.player.pos.z - a.z).length() < 150.0:
		return Vector3.INF
	a.y = Terrain.height(a.x, a.z)
	return a


## Which formations still have a mass to shell: one formation's creatures looked over per
## cache refresh (10 Hz), round-robin, so each is known within a second or so.
func _refresh_mass() -> void:
	var blobs: Array = _swarm.blobs
	if _bmass.size() != blobs.size():
		_bmass.resize(blobs.size())
		_bmass.fill(1)
	if blobs.is_empty():
		return
	_bm_i = (_bm_i + 1) % blobs.size()
	var b: Dictionary = blobs[_bm_i]
	var has := 0
	if not b.get("asleep", false):
		for c in b["creatures"]:
			if Swarm.balive(c) and not Swarm.bdet(c):
				has = 1
				break
	_bmass[_bm_i] = has


# --- driving (host) ---

## --ally-parity: a parked vehicle's tick through _drive itself, against the line update() runs in its place.
func _par_parked(u: Unit, dt: float) -> void:
	var want := u.stopped_t + dt if u.top > 0.0 else u.stopped_t
	var was := [u.pos, u.yaw, u.speed, u.vel, u.parked, u.dirty, u.hull_dirty, u.order, u.wi]
	_drive(u, dt)
	_par_note(5, u.stopped_t == want and was == [u.pos, u.yaw, u.speed, u.vel, u.parked, u.dirty, u.hull_dirty, u.order, u.wi],
		"vehicle %d (%s): _drive did more than count its stop" % [u.id, u.type])


## --ally-parity: a plain vehicle's tick through the guns' calls, which update() leaves out: they must change nothing.
func _par_plain(u: Unit, dt: float) -> void:
	var was := [u.turret, u.gun, u.recoil, u.dirty, u.hull_dirty, u.cool.duplicate(), u.burst.duplicate(), u.btime.duplicate(), _pn, u.alive]
	_aim_guns(u, dt)
	_weapons(u, dt)
	_par_note(6, not u.walker and was == [u.turret, u.gun, u.recoil, u.dirty, u.hull_dirty, u.cool, u.burst, u.btime, _pn, u.alive],
		"vehicle %d (%s): the guns' calls did something" % [u.id, u.type])


func _drive(u: Unit, dt: float) -> void:
	if u.top <= 0.0:
		return
	if _route_log and not u.parked and floori(_t / 5.0) != floori((_t - dt) / 5.0):
		LogBatch.out("ALLYROUTE %.0f %s #%d at (%.0f, %.0f, %.0f) step %d/%d speed %.1f" % [_t, u.type, u.id, u.pos.x, u.pos.y, u.pos.z, u.wi, u.route.size(), u.speed])
	if u.parked:
		u.stopped_t += dt  # (woken by new orders: _set_orders)
		return
	var goal := u.dest
	if not u.route.is_empty() and u.wi < u.route.size():
		goal = u.route[u.wi]
	if HiveSpireShape.current != null and is_finite(goal.x):
		goal = HiveSpireShape.current.way_round(u.pos, goal)  # (a vehicle or an A-10: round the Hive's spire, not into it, 2026-12-24)
	var want := 0.0
	var turn_to := u.yaw
	var tracked := u.tracked
	var top := u.top
	if u.road_top > 0.0:
		if (_tick + u.id) % 16 == 0:
			u.on_road = _on_road(u.pos)
		if u.on_road:
			top = maxf(top, u.road_top)
	var arrived := not is_finite(goal.x)
	if is_finite(goal.x):
		var to := Vector3(goal.x - u.pos.x, 0, goal.z - u.pos.z)
		var d := to.length()
		var last := u.route.is_empty() or u.wi >= u.route.size() - 1
		if d > 3.0:
			turn_to = atan2(-to.x, -to.z)
			var err := absf(angle_difference(u.yaw, turn_to))
			want = top * clampf((d - 2.0) / (25.0 if last else 6.0), 0.0, 1.0) * clampf(1.0 - err / deg_to_rad(80.0), 0.0 if tracked else 0.25, 1.0)
			if u.road_top > 0.0:
				want = minf(want, _bend_top(u, d, turn_to))
			if u.order == "retreat":
				want = top
		else:
			arrived = last
			if tracked:
				turn_to = u.face  # parked: swing round to face the front
	if u.paused:
		want = 0.0
		turn_to = u.yaw
		arrived = false
	# Dismounts still running back aboard: wait for them.
	if u.troops_n > 0 and not u.troops_out:
		for k in u.troops_n:
			if _fshow[u.troops0 + k] != 255:
				want = 0.0
				break
	# Keep the gap to the one ahead in the column.
	if u.lead != null and u.lead.alive and (u.wi < u.route.size()):
		var gap := u.pos.distance_to(u.lead.pos)
		if gap < u.spacing * 0.75:
			want = minf(want, u.lead.speed * clampf((gap - u.spacing * 0.4) / (u.spacing * 0.35), 0.0, 1.0))
		elif u.road_top > 0.0:  # (at road speeds: slowing in time for the one ahead, further back the faster it goes)
			want = minf(want, sqrt(u.lead.speed * u.lead.speed + 2.0 * u.accel * maxf(gap - u.spacing * 0.75 - u.speed * 0.5, 0.0)))
	var rate := u.turn_rate
	if not tracked:
		rate *= clampf(u.speed / 4.0, 0.0, 1.0)  # wheels only turn while rolling
	var dy := clampf(angle_difference(u.yaw, turn_to), -rate * dt, rate * dt)
	u.speed = move_toward(u.speed, want, u.accel * dt * (1.5 if want < u.speed else 1.0))
	if absf(dy) < 1e-5 and u.speed < 0.01:
		u.stopped_t += dt
		u.vel = Vector3.ZERO
		u.parked = arrived and not u.loop  # at its place and facing the front: asleep till new orders
		if u.parked and u.order == "go":
			u.order = "hold"  # (there: an IFV's squad gets out, _contact)
			if u.walker is MechModel:
				u.mech_home = u.pos  # (an A-10 holds here now: its leash from here, not from where it was put)
			LogBatch.out("ALLIES %.1f %s #%d reached its place at (%.0f, %.0f)" % [_t, u.type, u.id, u.pos.x, u.pos.z])
		return
	u.stopped_t = 0.0 if u.speed > 0.3 else u.stopped_t + dt
	u.yaw += dy
	var fwd := Vector3(-sin(u.yaw), 0, -cos(u.yaw))
	var p := u.pos + fwd * u.speed * dt
	var sq := Hitch.ts()  # (--cpuprof: ally.dr.shoulder / ally.dr.ground / ally.dr.up, of ally.dr.move)
	# Shoulder clear of other vehicles (cheap: every 8th tick, those within reach).
	if (_tick + u.id) % 8 == 0:
		for o in vehicles:
			if o == u or not o.alive:
				continue
			var dx := p.x - o.pos.x
			var dz := p.z - o.pos.z
			var r := u.radius + o.radius
			var d2 := dx * dx + dz * dz
			if d2 < r * r and d2 > 0.0001:
				var l := sqrt(d2)
				p.x += dx / l * (r - l) * 0.5
				p.z += dz / l * (r - l) * 0.5
	if u.def.has("mech") and Terrain.deck != null and u.mech_hover < 0.3:
		# (the Developer's playtest 2026-11-11, "an a10 just walked himself off the wall": its post is 3.5 m from the sea edge and it came in
		# past it; on its legs it never steps off THE SEAWALL's walkway, MECH_EDGE m short of the edge. Off the wall it goes on its units)
		if Terrain.deck.top_at(u.pos.x, u.pos.z, u.pos.y) > -INF:
			var step := Vector3(p.x - u.pos.x, 0.0, p.z - u.pos.z)
			var q := p + (step.normalized() * MECH_EDGE if step.length_squared() > 1e-8 else Vector3.ZERO)
			if Terrain.deck.top_at(q.x, q.z, u.pos.y) == -INF:
				p.x = u.pos.x
				p.z = u.pos.z
				u.speed = 0.0
	sq = Hitch.lap2("ally.dr.shoulder", sq)
	p.y = _ground(p.x, p.z)
	if u.def.has("mech") and Terrain.deck != null:
		# (THE SEAWALL's A-10s jet up onto the wall, 2026-11-08: on their units they rise to a walkway ahead of them before they
		# reach it, MECH_CLIMB_V, and come down off it as slowly; never under the ground where they are)
		var hv := Vector3(u.vel.x, 0.0, u.vel.z)
		var ahead := p.y
		if hv.length() > 2.0:
			var q := p + hv * MECH_CLIMB_LOOK
			ahead = _ground(q.x, q.z)
		p.y = maxf(p.y, move_toward(u.pos.y, maxf(p.y, ahead), MECH_CLIMB_V * dt))
	if u.mech_sea and p.y < Terrain.sea_level:
		p.y = Terrain.sea_level  # (an A-10 over the sea: on its units over the water, not walking the seabed; _mech_tick keeps it up)
	u.vel = (p - u.pos) / dt
	u.pos = p
	u.sim_pos = p
	sq = Hitch.lap2("ally.dr.ground", sq)
	if (_tick + u.id) % 4 == 0:
		u.up = u.up.lerp(Vector3.UP if u.level else _ground_up(u), 0.6).normalized()  # (lerp, not slerp: two near-equal ups gave slerp a tiny cross axis that failed "must be normalized", every tick on level ground)
	u.dirty = true
	u.hull_dirty = true
	Hitch.lap_s("ally.dr.up", sq)


## On asphalt, a lane or a street, or the map's main road (within a lane's width of it)?
static func _on_road(p: Vector3) -> bool:
	if absf(p.x - Terrain.road_x(p.z)) < 14.0:
		return true
	if Game.props == null:  # (the MISSION BUILDER: the paved roads alone)
		return Terrain.paved_img != null and Terrain.paved_dist(p.x, p.z) < Terrain.paved_hw(p.x, p.z) + 6.0
	return Game.props.on_road(p.x, p.z, 6.0)


## The fastest a vehicle at road speed may go here and still take the bends ahead and stop at the end of its route: at each point
## within its braking distance, BEND_MS for a square corner, no limit for a straight one. d, dir: to the point it's making for.
const BEND_MS := 7.0
const BEND_DEG := 60.0  # a turn this sharp or more is taken at BEND_MS
func _bend_top(u: Unit, d: float, dir: float) -> float:
	var out := INF
	var i := u.wi
	var reach := u.speed * u.speed / (2.0 * u.accel) + 40.0
	while true:
		var end := u.route.is_empty() or i >= u.route.size() - 1
		var there := 1.0
		if not end or u.loop:
			var a := u.route[i]
			var b := u.route[(i + 1) % u.route.size()]
			var next := atan2(-(b.x - a.x), -(b.z - a.z))
			var k := clampf(absf(angle_difference(dir, next)) / deg_to_rad(BEND_DEG), 0.0, 1.0)
			there = lerpf(u.road_top, BEND_MS, sqrt(k))
			dir = next
			out = minf(out, sqrt(there * there + 2.0 * u.accel * maxf(d - 9.0 - there * 0.6, 0.0)))  # (_think moves it on that far short of the point)
			d += a.distance_to(b)
		else:
			return minf(out, sqrt(there * there + 2.0 * u.accel * maxf(d - 4.0, 0.0)))
		i = (i + 1) % u.route.size()
		if d > reach or i == u.wi:
			return out
	return out


## The ground's tilt under a vehicle's footprint (front/back and side to side).
func _ground_up(u: Unit) -> Vector3:
	var f := Vector3(-sin(u.yaw), 0, -cos(u.yaw)) * u.radius * 0.8
	var r := Vector3(-f.z, 0, f.x) * 0.5
	var p := u.pos
	var hf := _ground(p.x + f.x, p.z + f.z)
	var hb := _ground(p.x - f.x, p.z - f.z)
	var hr := _ground(p.x + r.x, p.z + r.z)
	var hl := _ground(p.x - r.x, p.z - r.z)
	var along := Vector3(f.x * 2.0, hf - hb, f.z * 2.0)
	var across := Vector3(r.x * 2.0, hr - hl, r.z * 2.0)
	var n := across.cross(along).normalized()
	return n if n.y > 0.3 else Vector3.UP


# --- client puppet ---

func _puppet(u: Unit, dt: float) -> void:
	if u.snap_pos == Vector3.INF:
		return
	var age := minf(_t - u.snap_t, 1.0)
	var fwd := Vector3(-sin(u.snap_yaw), 0, -cos(u.snap_yaw))
	var want := u.snap_pos + fwd * u.snap_speed * age
	var k := 1.0 - exp(-dt * 5.0)
	var p := u.pos.lerp(Vector3(want.x, u.pos.y, want.z), k)
	if p.distance_squared_to(u.pos) < 1e-6 and absf(angle_difference(u.yaw, u.snap_yaw)) < 0.001:
		return
	p.y = _ground(p.x, p.z)
	if u.mech_vy < 0.0:
		p.y = maxf(p.y, u.pos.y)  # (still falling: _mech_drop brings it down)
	u.vel = (p - u.pos) / dt
	u.speed = u.snap_speed
	u.pos = p
	u.sim_pos = p
	u.yaw = lerp_angle(u.yaw, u.snap_yaw, k)
	if (_tick + u.id) % 4 == 0:
		u.up = u.up.lerp(Vector3.UP if u.level else _ground_up(u), 0.6).normalized()  # (lerp, not slerp: two near-equal ups gave slerp a tiny cross axis that failed "must be normalized", every tick on level ground)
	u.dirty = true
	u.hull_dirty = true


## Slew the turret and gun toward where they're wanted; the recoil runs back out.
func _aim_guns(u: Unit, dt: float) -> void:
	if u.kit.gun == null or u.downed:
		return
	var tr := u.tr_rate * dt
	var gr := u.gun_rate * dt
	var wt := u.want_turret
	var wg := u.want_gun
	if u.def.has("mech"):  # (the A-10: swung down past the swivel's floor, it squares up first and swivels again only once it's back up)
		var lim := -deg_to_rad(MECH_SWIVEL_DOWN)
		if wg < lim or u.gun < lim - 0.001:
			wt = 0.0
		if wg < lim and absf(u.turret) > 0.01:
			wg = maxf(wg, lim)
	var nt := u.turret + clampf(angle_difference(u.turret, wt), -tr, tr)
	var ng := u.gun + clampf(wg - u.gun, -gr, gr)
	if absf(nt - u.turret) > 1e-5 or absf(ng - u.gun) > 1e-5 or u.recoil > 0.0:
		u.turret = nt
		u.gun = ng
		u.recoil = maxf(u.recoil - dt * 1.6, 0.0)
		u.dirty = true


## Fire what's ready and laid (bursts keep going once started).
func _weapons(u: Unit, dt: float) -> void:
	if u.downed:
		return  # (a walker on its side: done for)
	var ws: Array = u.def["weapons"]
	for w in ws.size():
		var wd: Dictionary = ws[w]
		u.cool[w] = maxf(u.cool[w] - dt, -dt)
		if u.burst[w] > 0:
			u.btime[w] -= dt
			for _r in (2 if Swarm.half_on else 1):  # (--half-ai: a tick of two ticks' time is two rounds of a gun that fast)
				if u.btime[w] > 0.0 or u.burst[w] <= 0:
					break
				u.btime[w] += float(wd["_gap"])
				u.burst[w] -= 1
				_round(u, w, wd, int(wd["_n"]) - u.burst[w] - 1)
				if u.burst[w] == 0 and int(wd["_k"]) == K_ROCKET:
					u.baim[w] = Vector3.INF  # (the next salvo picks a new spot)
			continue
		if u.def.has("mech") and u.mech_spin_g[mini(w, 1)] < 1.0:
			continue  # (this rotary still winding up: _mech_tick)
		if not authority or u.cool[w] > 0.0 or u.baim[w] == Vector3.INF or _hold_fire or u.order == "silent" or u.mech_redeploy or u.mech_lift > MECH_FIRE_LIFT or u.ammo[w] == 0 or u.under or u.mech_sea:
			continue  # ("silent": guns cold, a battery waiting for its fire mission: StorySortie's barrage)
		if not wd["_ind"] and SeawallSite.current != null and SeawallSite.current.blocks(_muzzle(u, w), u.baim[w]):
			u.cool[w] = 0.5  # (the Developer's playtest 2026-11-06, #9: "arm guys behind the wall firing through the wall")
			continue
		if u.def.has("_dz") and u.pos.y - u.baim[w].y > Vector2(u.baim[w].x - u.pos.x, u.baim[w].z - u.pos.z).length() * float(u.def["_dz"]):
			u.cool[w] = 0.5  # (on THE SEAWALL's walkway: under its gun's floor, down past the edge's concrete: held, SeawallSite._posts_tick)
			continue
		if u.def.has("mech") and w < 2:
			var mt: float = wd["_tol"]
			if w == 0 and (w != u.aim_w or absf(angle_difference(u.turret, u.want_turret)) > mt + 0.01 or absf(u.gun - u.want_gun) > mt + 0.02):
				continue
			if w == 1 and (not u.m1_ok or absf(angle_difference(u.mt1, u.mwt1)) > mt + 0.01 or absf(u.mg1 - u.mwg1) > mt + 0.02):
				continue
			if not _bld_clear(_muzzle(u, w), u.baim[w]):
				u.cool[w] = 0.5  # (a building in the way of the burst's mark (a sweep's walking point, a mass's edge): held, as the wall's are)
				continue
			_fire(u, w, wd, u.baim[w])
			continue
		# Laid? Pintle guns ("mount": "mg") swing on their own; on the turret, only the weapon the
		# turret is following fires, once the gun is on.
		if not wd["_ind"]:
			if w != u.aim_w:
				if not wd.has("_arc") or not _in_arc(u, w, wd):
					continue
				_fire(u, w, wd, u.baim[w])
				continue
			var tol: float = wd["_tol"]
			if absf(angle_difference(u.turret, u.want_turret)) > tol + 0.01 or absf(u.gun - u.want_gun) > tol + 0.02:
				continue
		_fire(u, w, wd, u.baim[w])


## A weapon with an "arc": its aim within that cone of where the gun points now (a walker's wrist guns, firing
## off the torso the pods are laying).
func _in_arc(u: Unit, w: int, wd: Dictionary) -> bool:
	var to := (u.baim[w] - _muzzle(u, w)).normalized()
	return to.dot(-u.gxf.basis.z.normalized()) > float(wd["_arc"])


## Start a shot / burst / salvo (host), and tell the clients.
func _fire(u: Unit, w: int, wd: Dictionary, at: Vector3) -> void:
	var rate := maxf(float(wd.get("sustain_rate", 0.5) if _sustained(u, w, wd) else wd.get("rate", 0.5)), 0.001)
	u.cool[w] = 1.0 / rate * randf_range(0.9, 1.1)
	_start(u, w, wd, at)
	if Net.online():
		_ev_fire(u, w, at)


func _start(u: Unit, w: int, wd: Dictionary, at: Vector3) -> void:
	u.baim[w] = at
	if not authority and w < 2:
		u.ev_t[w] = _t
	var kind := String(wd["kind"])
	var n := int(wd.get("salvo", wd.get("burst", 1)))
	if wd.has("burst_light") and u.akind[w] == 0 and u.tk[w] <= 1 and authority and not _sustained(u, w, wd):
		n = int(wd["burst_light"])  # (one Tank-class or Warrior: a short burst does it, the rest kept)
	if kind == "rocket" or kind == "indirect":
		u.salvos[w] += 1
	u.burst[w] = n - 1
	u.btime[w] = float(wd.get("ripple", 0.3)) if kind == "rocket" else 1.0 / float(wd.get("burst_rate", 8.0))
	_round(u, w, wd, 0)


## One round of a burst / salvo (index i in it).
func _round(u: Unit, w: int, wd: Dictionary, i: int) -> void:
	var kind := String(wd["kind"])
	var at: Vector3 = u.baim[w]
	if at == Vector3.INF:
		return
	if authority and w < 2 and kind == "direct" and u.def.has("mech") and _mech_off(u, w, at) > deg_to_rad(MECH_HOLD_OFF):
		u.mech_held += 1
		return  # (its rotary isn't on it yet: held)
	if u.ammo[w] >= 0 and authority:
		if u.ammo[w] == 0:
			u.burst[w] = 0
			return
		u.ammo[w] -= 1
	if w < 2 and u.def.has("mech"):
		u.mech_shot_t[w] = _t  # (a round out: _mech_tick's heat, smoke and roar for this rotary)
	if wd.has("_at") and int(wd["_k"]) < K_INDIRECT:
		u.salvos[w] += 1  # (the next barrel)
	if u.walker and wd.has("heat"):  # (every machine: the replayed rounds heat the barrels too)
		var hv: Array = wd["heat"]  # [which guns: 0 the pods / 1 the wrists, per round]
		u.walk_heat[int(hv[0])] = minf(u.walk_heat[int(hv[0])] + float(hv[1]), 1.3)
		u.fired_t[int(hv[0])] = _t
	_pf_shots += 1
	var r0 := Time.get_ticks_usec() if _prof_on else 0
	_round_kind(u, w, wd, i, kind, at)
	if _prof_on:
		_pf_round_us += Time.get_ticks_usec() - r0


func _round_kind(u: Unit, w: int, wd: Dictionary, i: int, kind: String, at: Vector3) -> void:
	var from := _muzzle(u, w)
	var dmg := float(wd.get("dmg", 1.0)) if authority else 0.0
	var splash := float(wd.get("splash", 0.0))
	match kind:
		"direct":
			if u.def.has("mech") and w < 2 and u.sw_t[w] > 0.0:
				# (sweeping: the stream beats a band through the group, not a thin line: the Developer 2026-11-07 "add a bit more spread maybe, they
				# dont seem to be taking out swarms as well as youd think")
				var fw := Vector3(at.x - from.x, 0.0, at.z - from.z).normalized()
				at += fw * randf_range(-MECH_BAND_D, MECH_BAND_D) + Vector3(-fw.z, 0.0, fw.x) * randf_range(-MECH_BAND_W, MECH_BAND_W)
				at.y = Terrain.height(at.x, at.z) + 1.2
			var dir := (at - from).normalized()
			var flat := Vector2(at.x - from.x, at.z - from.z).length()
			var tof := flat / BULLET
			dir = (dir + Vector3(0, 0.5 * GRAVITY * tof * tof / maxf(flat, 1.0), 0)).normalized()
			if u.def.has("mech") and w < 2:  # (out along its barrel, within MECH_CONE of it: never off to a mark the gun isn't on)
				var bd := _mech_dir(u, w)
				var off := bd.angle_to(dir)
				if off > deg_to_rad(MECH_CONE):
					dir = bd.slerp(dir, deg_to_rad(MECH_CONE) / off).normalized()
					at = from + dir * from.distance_to(at)
					at.y = minf(at.y, Terrain.height(at.x, at.z) + 1.2) if u.akind[w] == 1 else at.y
			var spread := float(wd.get("spread", 0.006)) * (1.6 if u.speed > 1.0 else 1.0) * lerpf(1.0, float(aim.get("spread_x", 1.0)), _far_t(flat))
			dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
			# (the A-10 far off: one round in MECH_THIN flies and is drawn; the rest land where they would have, at once, no round in the air.
			# Near it too, one in MECH_NEAR_THIN[tier] (the Developer's playtest 2026-11-12: "guessing fps drop is coming from these a10s":
			# four on the line cost ~2.7 ms a frame, every round its own projectile, tracer and flash): the same hits, fewer rounds in the air)
			var thin := u.def.has("mech") and u.mech_tier >= 2
			var every: int = (MECH_THIN if thin else int(MECH_NEAR_THIN[clampi(u.mech_tier, 0, 1)])) if u.def.has("mech") else 1
			var real := i % every == 0
			if Game.weapons and real:
				Game.weapons._spawn(from, dir * BULLET, dmg, splash, float(wd.get("cal", 1.0)), false, 0, Color(0, 0, 0, 0), 2.2, float(wd.get("pen", 0.0)))
				# A round that misses dies just past its mark instead of tracing 2 km of countryside.
				var tr: Array = Game.weapons._tracers
				tr[tr.size() - 1]["life"] = minf(float(tr[tr.size() - 1]["life"]), tof * 1.25 + 0.15)  # (never past where _spawn cut it short: THE SEAWALL's wall, the Developer's playtest 2026-11-28 21:54 #2 "units shooting through the walls")
				if u.def.has("mech"):  # (the A-10: the Developer 2026-11-07: "it didnt seem to be attacking": a flash and tracers you can see from a way off)
					tr[tr.size() - 1]["sc"] = float(tr[tr.size() - 1]["sc"]) * (4.0 if thin else 3.0)
					tr[tr.size() - 1]["tl"] = MECH_TRACER_L * (1.5 if thin else (1.0 + 0.25 * float(every - 1)))  # (drawn long: a stream, more rounds than there are)
					if u.mech_tier == 0 or i % 2 == 0:
						Game.weapons._rifle_flash(from, dir, 1.8)
				elif u.walker:
					_walker_flash(u, w, wd, from, i)
				else:
					Game.weapons._flash(from + dir * 0.6, float(wd.get("cal", 1.0)) * 0.6)
			var hit_d := -1.0  # (a struck-at-once round: how far on it struck, -1 nothing / not here)
			if not real and authority and _swarm != null and dmg > 0.0:
				hit_d = _mech_strike(from, from + dir * from.distance_to(at), dir, dmg, splash)
			if not real and not thin and Game.weapons and u.def.has("mech") and i % every <= Game.weapons.ghost_level():
				# (one near the A-10, drawn when the frame has room: a show-only tracer ending where it struck, else at its mark (Weapons.add_ghost_to))
				Game.weapons.add_ghost_to(from, dir * BULLET, hit_d if hit_d >= 0.0 else from.distance_to(at), (0.6 + float(wd.get("cal", 1.0)) * 0.4) * 3.0, MECH_TRACER_L * (1.0 + 0.25 * float(every - 1)))
			if Game.weapons and u.def.has("mech"):
				if u.akind[w] == 1 and authority and _swarm != null:  # (a formation's far mass: the burst walks through it, each round into whoever's there)
					var jr := 7.0 if w < 2 and u.sw_t[w] > 0.0 else 28.0  # (sweeping: the stream walks along its line, a little scatter)
					var sp := at + Vector3(randf_range(-jr, jr), 0.0, randf_range(-jr * 1.6, jr * 1.6))
					u.mech_mass_hits += _swarm.mass_strike(sp, Terrain.height(sp.x, sp.z), dir, dmg, float(wd.get("splash", 0.0)) + 2.0, 0)
			if i % int(wd.get("sound_every", 3)) == 0:
				_shot_sound(u, wd, from)
			if (splash > 0.0 or i == 0) and (u.mech_tier == 0 or i % 3 == 0):
				_smoke.emit(from + dir * 1.5, _t, 1.2, 1.0, 3.5, Color(0.55, 0.53, 0.5, 0.35))
		"shell":
			var spd := float(wd.get("speed", 1650.0))
			var d := from.distance_to(at)
			var sc := float(aim.get("shell_scatter", 0.0)) * _far_t(d) * d  # (THE ARMY'S AIM: further off, wider of the mark)
			if sc > 0.0:
				at += Vector3(randf_range(-sc, sc), 0.0, randf_range(-sc, sc))
				at.y = Terrain.height(at.x, at.z)
			var T := maxf(d / spd, 0.05)
			_launch(u.id, 0, from, (at - from) / T + Vector3(0, 0.5 * GRAVITY * T, 0), T, dmg, splash, 0)
			if u.akind[w] == 1:
				u.baim[w] = Vector3.INF  # (an area shot: lay on a new spot for the next)
			_muzzle_blast(u, from, 1.0)
			u.recoil = float(wd.get("recoil", 0.8))
			_shot_sound(u, wd, from)
		"indirect":
			var flat := Vector2(at.x - from.x, at.z - from.z).length()
			var T := _flight_time(wd, flat)
			var v0 := (at - from - Vector3(0, -0.5 * GRAVITY * T * T, 0)) / T
			_launch(u.id, 1, from, v0, T, dmg, splash, u.salvos[w] * 64)
			u.baim[w] = Vector3.INF
			_muzzle_blast(u, from, 1.6)
			u.recoil = float(wd.get("recoil", 1.0))
			_shot_sound(u, wd, from)
		"rocket":
			# Each rocket of the ripple to its own spot in the target area (the salvo's seed).
			var rs := RandomNumberGenerator.new()
			rs.seed = hash(u.id * 1000 + u.salvos[w] * 64 + i)
			var sp := float(wd.get("spread", 100.0))
			var a := at + Vector3(rs.randf_range(-sp, sp), 0, rs.randf_range(-sp, sp))
			a.y = Terrain.height(a.x, a.z)
			var flat := Vector2(a.x - from.x, a.z - from.z).length()
			var T := _flight_time(wd, flat) * rs.randf_range(0.95, 1.05)
			var v0 := (a - from - Vector3(0, -0.5 * GRAVITY * T * T, 0)) / T
			_launch(u.id, 2, from, v0, T, dmg, splash, u.salvos[w] * 64 + i)
			_glow.emit(from, _t, 0.25, 2.0, 6.0, Color(1.0, 0.7, 0.35, 1.0))
			for k in 3:
				_smoke.emit(from - v0.normalized() * (2.0 + k * 2.5) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), _t, 3.5, 3.0, 9.0, Color(0.72, 0.7, 0.66, 0.5))
			_shot_sound(u, wd, from, i)  # (every rocket: its own launch up close, the ripple's far roar every sixth)


## The A-6's muzzle flash (the Developer 2026-11-07: "make muzzles flash for each barrel not globally"): the main gun's jagged
## flash (Weapons._rifle_flash) out of the barrel that fired, along that barrel (on the arms as drawn: A6Aim.bore), riding with
## the machine; not the round glow that swallowed a whole forearm. 36 mm at the wrists, bigger at the 57 mm pods. Past
## WALK_FLASH_FAR from the pilot: one small plain flash a round in three (nothing to see there, and 40 rounds a second).
func _walker_flash(u: Unit, w: int, wd: Dictionary, from: Vector3, i: int) -> void:
	var cal := float(wd.get("cal", 1.0))
	var bore := u.gxf.basis * Vector3(0, 0, -1)
	if (wd.get("arm", false) or wd.get("pod", false)) and not u.far and not u.walk_aim.is_empty():
		var at: PackedVector3Array = wd["_at"]
		var b: Vector3 = u.walk_aim[0].bore(u.salvos[w] % at.size()) if wd.get("arm", false) else u.walk_aim[0].pod_bore(u.salvos[w] % at.size())
		if b != Vector3.ZERO:
			bore = b
	if Game.player == null or from.distance_squared_to(Game.player.pos) > WALK_FLASH_FAR * WALK_FLASH_FAR:
		if i % 3 == 0:
			Game.weapons._flash(from + bore * 0.6, cal * 0.4, u.vel)
		return
	Game.weapons._rifle_flash(from, bore, 0.35 if cal < 1.5 else 0.8, u.vel)

## A round of the A-10's that isn't flown (far off: MECH_THIN): what it would have done, at once (as Weapons' round: the first creature on
## its line, else into a formation's mass where it lands, and its burst's half damage round about: Weapons._impact).
## Returns how far from `from` it struck (a BETA, the mass, the ground at its mark).
func _mech_strike(from: Vector3, lp: Vector3, dir: Vector3, dmg: float, splash: float) -> float:
	var c: Dictionary = _swarm.trace(from, from + (lp - from) * 1.25, 0.6)  # (a round that misses flies a quarter on past its mark)
	var at := lp
	if not c.is_empty():
		at = _swarm.hit_point
		_swarm.hit(c, dmg, dir, 0, at)
	else:
		# down in among a formation's mass anywhere over the end of its flight (Weapons: each step low over the ground)
		var dk := 18.0 / maxf(from.distance_to(lp), 1.0)  # (a round's step a tick: 1100 m/s at 60 Hz)
		var k := 0.5
		while k <= 1.25:
			var q: Vector3 = from + (lp - from) * k
			k += dk
			var gh := Terrain.height(q.x, q.z)
			if q.y < gh + Swarm.MASS_H and _swarm.mass_strike(Vector3(q.x, maxf(q.y, gh + 0.5), q.z), gh, dir, dmg * (0.5 if splash > 0.0 else 1.0), splash, 0) > 0:
				return from.distance_to(q)
		at.y = Terrain.height(lp.x, lp.z)
	if splash > 0.0:
		_swarm.splash_hit(at, splash, dmg * 0.5, 0)
	return from.distance_to(at)


# --- damage, death, wrecks ---

func _hurt(u: Unit, amount: float, kind: String) -> void:
	if not u.alive or not authority or u.held_back:
		return
	if _prof_on:
		_pf_hits[kind] = int(_pf_hits.get(kind, 0)) + 1
	u.hit_t = _t
	u.contact_t = _t
	if kind.begins_with("destroyer"):
		u.dhit_t = _t
	var dmg := amount if kind.begins_with("destroyer") or kind == "acid" else amount / u.armour  # (the Fort-class's acid eats armour)
	if kind == "fort" and amount >= FortClass.UNIT_KILL:
		dmg = u.hp + 1.0  # (run through on the stinger, whatever its armour: the Developer 2026-11-07 "fort class can still stinger 1 shot")
	if kind == "destroyer_clip":
		dmg = 40.0 / sqrt(u.armour) if not u.def.has("trample") else float(u.def["trample"]) * 0.4
	elif kind == "destroyer" and u.def.has("trample"):
		dmg = float(u.def["trample"])  # (a walker the size of the A-6 takes a Destroyer's charge as a heavy blow, not the end)
		if u.downed and u.down_t >= FALL_T:
			dmg *= 2.0  # (lying there: run over, badly; a couple more and it's wrecked)
	if u.downed and u.def.get("tank_proof", false) and kind.begins_with("destroyer"):
		# (the A-10 down, a Destroyer stood over it: trampled to death in ~10 s was too quick; the Developer 2026-11-07 "finish it all".
		# Its heavy frame lasts about half a minute under one)
		dmg = float(u.def["trample"]) * A10_DOWN_TRAMPLE
	if u.walker and u.def.has("leg_hp"):
		_walker_hit(u, amount, kind)
	u.hp -= dmg
	if u.hp <= 0.0:
		_destroy(u, kind)


## Tank-class clinging gnaw at it (host, once a second per vehicle; from _clingers).
func _gnaw(u: Unit) -> void:
	_hurt(u, 3.0 * u.latched * sqrt(u.armour) * (0.6 if u.def.get("tank_proof", false) else 1.0), "gnaw")  # (a walker: part of it into its joints, _walker_hit)


func _wreck_tick(u: Unit, dt: float) -> void:
	if u.walker != null and u.def.has("mech") and is_instance_valid(u.walker):
		# (a dead A-10 lies still (the Developer's playtest 2026-11-28 #14: "this a10 is on the floor but still twitching"): MechModel's
		# lying pose tries to push itself up now and then (its struggle: a machine down and alive). A wreck's next one is put off for
		# good, every tick (the fall's start, MechModel._start_down, sets that clock afresh a frame after the death); one already under
		# way finishes)
		(u.walker as MechModel)._tw_cd = INF
		if u.mech_hover > 0.0 or u.mech_lift > 0.0 or u.mech_sea or u.mech_vy < 0.0:
			_mech_drop(u, dt)
	if u.dead_t < 0.0:
		return
	u.dead_t += dt
	u.burn_t -= dt
	if u.dead_t >= BURN_TIME + 120.0:
		_act_dirty = true  # (cold: nothing more to do for it, _act_has)
	if u.dead_t < BURN_TIME:
		if u.burn_t <= 0.0:
			u.burn_t = randf_range(0.7, 1.1)
			var top := u.pos + u.xf.basis * Vector3(randf_range(-1, 1), 2.0, randf_range(-1.5, 1.5))
			if Game.bombing and u.dead_t < BURN_TIME * 0.6:
				Game.bombing.burn_puff(top, 0.22 if u.radius > 4.0 else 0.15)
			_smoke.emit(top + Vector3(0, 2, 0), _t, 9.0, 3.0, 14.0, Color(0.1, 0.1, 0.1, 0.6))
		if (_tick + u.id) % 30 == 0:
			_wreck_tint(u)
	elif u.dead_t < BURN_TIME + 120.0 and (_tick + u.id) % 90 == 0:
		_smoke.emit(u.pos + Vector3(0, 3, 0), _t, 10.0, 2.0, 9.0, Color(0.15, 0.15, 0.15, 0.35))  # smouldering


func _draw_lod(dt: float) -> void:
	_dlod_t -= dt
	if _dlod_t > 0.0:
		return
	_dlod_t = 0.25
	var cam := _camera_pos()
	var zcam: Camera3D = null
	var mag := 1.0
	var z = Game.zoom
	if z != null and z.shown:
		zcam = z.cam
		mag = maxf(float(z.magnification()), 1.0)
	var nfar := 0
	for u in vehicles:
		if u.walker:
			_walker_lod(u, cam)
			continue
		var k: Kit = u.kit
		if k == null or k.fhull == null:
			continue
		nfar += 1 if u.far else 0
		var d := cam.distance_to(u.pos)
		if zcam != null and zcam.is_position_in_frustum(Game.to_render(u.pos)):
			d = minf(d, (zcam.global_position + Game.origin).distance_to(u.pos) / mag)
		var want := d > FAR_D + (-FAR_HYST if u.far else 0.0)
		if want == u.far:
			continue
		k.h(u.far).set_instance_transform(u.ki, HIDDEN)
		if k.tur:
			k.t(u.far).set_instance_transform(u.ki, HIDDEN)
		if k.gun:
			k.g(u.far).set_instance_transform(u.ki, HIDDEN)
		u.far = want
		k.h(want).set_instance_transform(u.ki, u.xf)
		k.h(want).reset_instance_physics_interpolation(u.ki)
		if k.tur:
			k.t(want).set_instance_transform(u.ki, u.txf)
			k.t(want).reset_instance_physics_interpolation(u.ki)
		if k.gun:
			k.g(want).set_instance_transform(u.ki, u.gxf)
			k.g(want).reset_instance_physics_interpolation(u.ki)
	if _trim_mounted:
		_trim_kits()
	if _prof_on and int(_t * 4.0) % 20 == 0:
		LogBatch.out("ALLY DRAW LOD %d of %d vehicles far (past %.0f m)" % [nfar, vehicles.size(), FAR_D])


## A vehicle stands in its near set of meshes or its far one, HIDDEN (a zero size) in the other, and a zero-size copy costs its
## triangles all the same: a set with nobody in it isn't drawn at all (perf 2027-01-01).
func _trim_kits() -> void:
	for k: Kit in _kits.values():
		if k.fhull == null:
			continue
		var near := false
		var far := false
		for id in k.ids:
			var u: Unit = vehicles[id]
			if u.far:
				far = true
			else:
				near = true
			if near and far:
				break
		for p in [[k.hull, near], [k.tur, near or k.ftur == null], [k.gun, near or k.fgun == null],
				[k.fhull, far], [k.ftur, far], [k.fgun, far]]:
			var mm: MultiMesh = p[0]
			if mm != null and mm.visible_instance_count != (-1 if p[1] else 0):
				mm.visible_instance_count = -1 if p[1] else 0


func _show_figure(f: int, mesh: int, xf: Transform3D) -> void:
	_figure_xf[f] = xf
	if _fshow[f] != mesh:
		if mesh >= 2 or _fshow[f] == 2 or _fshow[f] == 3:
			_mounted_dirty = true
		if _fshow[f] != 255:
			_crew_mm[_fshow[f]].set_instance_transform(f, HIDDEN)
		elif _fpart[f] == 2:
			vehicles[_fu[f]].troops_vis += 1  # (a dismount out of the vehicle: _crew's walk; back in: _hide_figure)
		_fshow[f] = mesh
		_crew_mm[mesh].set_instance_transform(f, xf)
		_crew_mm[mesh].reset_instance_physics_interpolation(f)
	else:
		_crew_mm[mesh].set_instance_transform(f, xf)


# Keep all slot numbers, both transform arrays and their previous interpolation data.
# Unused slots before the last active index are still submitted. No moving of crew.
var _crew_previous_end := [0, 0, 0, 0]


func _trim_crew_draws() -> void:
	_mounted_dirty = false
	for level in range(2, _crew_mm.size()):
		var mm := _crew_mm[level]
		# Godot interpolates the outgoing transform for one physics tick.
		var current := _fshow.rfind(level) + 1
		var limit := maxi(current, _crew_previous_end[level])
		_crew_previous_end[level] = current
		if limit > current:
			_mounted_dirty = true
		if mm.visible_instance_count != limit:
			mm.visible_instance_count = limit


func _crew(dt: float) -> void:
	if not _crew_new:
		_crew_old(dt)
		if _trim_mounted and _mounted_dirty:
			_trim_crew_draws()
		return
	var cam := _camera_pos()
	var want := PackedInt32Array()
	var got := PackedInt32Array()
	if _par:
		want = _crew_due_old(cam)
	# (stage 4 of docs/multicore_plan.md; allies_state.gd _crew_new) By vehicle, and of each one's figures only those due
	# this tick: the same figures in the same order as _crew_old's walk of every figure (a vehicle's are one run of
	# the arrays, its crew then its squad, and the vehicles' runs are in id order).
	for u in vehicles:
		if not u.alive:
			continue
		var n := u.crew_n
		if n > 0:
			var f := u.crew0
			var end := f + n
			var every := 1
			if u.placed_tick != _tick:
				every = crew_every * 2 if cam.distance_squared_to(u.pos) > 700.0 * 700.0 else crew_every
				f += posmod(-(_tick + f), every)  # (the first of them with (_tick + f) % every == 0)
			while f < end:
				if _falive[f] != 0:
					if _par:
						got.append(f)
					var part := _fpart[f]
					var loc := _floc[f]
					var pose := _fpose[f]
					if not (pose == 0 and part == 0 and loc.y < 0.6 and authority and (_tick + f) % 6 == 0 and u.near_d < 150.0 and _overrun(f, u.xf * loc)):
						var ph := _fph[f] + _t
						var yaw := _fyaw[f]
						var lean := 0.0
						match pose:
							2:
								loc.y -= 1.05
								yaw += sin(ph * 0.31) * 0.7 * (1.0 if u.aim == Vector3.INF else 0.2)
								lean = -u.recoil * 0.5 + clampf(u.speed * 0.004, 0.0, 0.035) * sin(ph * 1.7)
							3:
								loc.y -= 0.55
								loc.y += clampf(u.speed * 0.012, 0.0, 0.08) * sin(ph * 11.0)
							_:
								if u.type == "howitzer" or u.type == "spg":
									var cycle := clampf(1.0 - u.cool[0] * float((u.def["weapons"][0] as Dictionary)["rate"]), 0.0, 1.0) if u.cool.size() > 0 else 0.0
									lean = sin(cycle * TAU * 2.0 + float(f)) * 0.35 * (1.0 if cycle < 0.8 else 0.0) - u.recoil * 0.4
								else:
									lean = sin(ph * 0.8) * 0.05
						var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
						var xf := (u.txf if part == 1 else u.xf) * Transform3D(b, loc)
						_show_figure(f, _crew_far if u.far else 2, xf)  # (the far figure with the vehicle's far LOD)
				f += every
		if u.troops_fig > 0 and (u.troops_out or u.troops_vis > 0):
			for f in range(u.troops0, u.troops0 + u.troops_fig):
				if _falive[f] != 0 and (u.troops_out or _fshow[f] != 255):
					if _par:
						got.append(f)
					_troop_tick(f, u, dt)
	if _trim_mounted and _mounted_dirty:
		_trim_crew_draws()
	if _par:
		_par_note(1, want == got, "old %d figures due, new %d" % [want.size(), got.size()])


## --ally-parity: the figures _crew_old would work on this tick, in its order (its tests only: nothing is moved).
func _crew_due_old(cam: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	for f in _fu.size():
		if _falive[f] == 0:
			continue
		var u: Unit = vehicles[_fu[f]]
		if not u.alive:
			continue
		if _fpart[f] == 2:
			if u.troops_out or _fshow[f] != 255:
				out.append(f)
			continue
		if u.placed_tick != _tick:
			var every := crew_every * 2 if cam.distance_squared_to(u.pos) > 700.0 * 700.0 else crew_every
			if (_tick + f) % every != 0:
				continue
		out.append(f)
	return out


## _crew as it was: every figure (--ally-crew=old).
func _crew_old(dt: float) -> void:
	var cam := _camera_pos()
	for f in _fu.size():
		if _falive[f] == 0:
			continue
		var u: Unit = vehicles[_fu[f]]
		if not u.alive:
			continue
		var part := _fpart[f]
		if part == 2:
			if u.troops_out or _fshow[f] != 255:
				_troop_tick(f, u, dt)
			continue
		# Riding a vehicle that moved: every tick. Otherwise it's only their own small motions:
		# every third tick close up, every sixth far off (nobody can see them at 700 m).
		if u.placed_tick != _tick:
			var every := crew_every * 2 if cam.distance_squared_to(u.pos) > 700.0 * 700.0 else crew_every
			if (_tick + f) % every != 0:
				continue
		var loc := _floc[f]
		var pose := _fpose[f]
		if pose == 0 and part == 0 and loc.y < 0.6 and authority and (_tick + f) % 6 == 0 and u.near_d < 150.0 and _overrun(f, u.xf * loc):
			continue  # (a gun crew on the ground, overrun)
		var ph := _fph[f] + _t
		var yaw := _fyaw[f]
		var lean := 0.0
		match pose:
			2:  # in a hatch: waist at the hatch ring, seated rigidly in it (the Developer: the commander
				# bobbing up and down looked weird; he used to heave +-0.2 m with speed). He rides the
				# vehicle's own motion, sways a touch with its speed (a slow pitch, no lift) and looks about.
				loc.y -= 1.05
				yaw += sin(ph * 0.31) * 0.7 * (1.0 if u.aim == Vector3.INF else 0.2)
				lean = -u.recoil * 0.5 + clampf(u.speed * 0.004, 0.0, 0.035) * sin(ph * 1.7)
			3:  # sitting: the seat at the hips
				loc.y -= 0.55
				loc.y += clampf(u.speed * 0.012, 0.0, 0.08) * sin(ph * 11.0)
			_:
				if u.type == "howitzer" or u.type == "spg":
					# The gun crew: heave and load while it reloads, flinch from the blast.
					var cycle := clampf(1.0 - u.cool[0] * float((u.def["weapons"][0] as Dictionary)["rate"]), 0.0, 1.0) if u.cool.size() > 0 else 0.0
					lean = sin(cycle * TAU * 2.0 + float(f)) * 0.35 * (1.0 if cycle < 0.8 else 0.0) - u.recoil * 0.4
				else:
					lean = sin(ph * 0.8) * 0.05
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
		var xf := (u.txf if part == 1 else u.xf) * Transform3D(b, loc)
		_show_figure(f, _crew_far if u.far else 2, xf)  # (the far figure with the vehicle's far LOD)


## A man on foot (a dismount, or a gun crew standing on the ground) under a BETA (host): dead, gone from the figures, and,
## under a Destroyer or a Tank-class, pressed flat (Gore.crush) along the way it was going (the Developer 2026-11-07: "solders being
## run over but not flattened still": only a creature's centre within 3.5 m counted, so a Destroyer, 12 m to its side, walked
## over men and left them standing; the gun crews weren't checked at all). Each kind by its own body (Swarm.KINDS "r").
func _overrun(f: int, p: Vector3) -> bool:
	if _ov_r2.is_empty():
		_ov_r2.resize(KIND_I.size())
		for kn: String in KIND_I:
			var r := float((Swarm.KINDS.get(kn, {}) as Dictionary).get("r", 2.0)) * 0.8
			_ov_r2[int(KIND_I[kn])] = maxf(r, 1.9) * maxf(r, 1.9)
	for i in _ap.size():
		var q := _ap[i]
		var dx := q.x - p.x
		var dz := q.z - p.z
		if dx * dx + dz * dz >= _ov_r2[mini(_ak[i], _ov_r2.size() - 1)] or absf(q.y - p.y) > 12.0:
			continue
		_falive[f] = 0
		_hide_figure(f)
		if _prof_on:
			LogBatch.out("ALLY MAN OVERRUN figure %d by a %s at %s, t %.1f" % [f, String(_ac[i]["kind"]), p.round(), _t])
		if Game.gore:
			if _ak[i] == 3 or _ak[i] == 0:
				var cv := _cvel[int(_ac[i]["id"])]
				Game.gore.crush(Vector3(p.x, Terrain.height(p.x, p.z), p.z), cv if cv.length_squared() > 1.0 else p - q)
			else:
				Game.gore.blood(p, 1.4, false)
		return true
	return false


## The dismounts: out the back, a skirmish line ahead of the vehicle.
func _troops(u: Unit, out: bool) -> void:
	u.troops_out = out
	var fwd := Vector3(-sin(u.yaw), 0, -cos(u.yaw))
	var side := Vector3(-fwd.z, 0, fwd.x)
	var back := u.pos - fwd * (u.radius + 1.0)
	for k in u.troops_n:
		var f := u.troops0 + k
		if _falive[f] == 0:
			continue
		if out:
			_floc[f] = back + side * (k - u.troops_n * 0.5) * 0.8
			var g := u.pos + fwd * (u.radius + 6.0 + (k % 2) * 3.0) + side * (k - (u.troops_n - 1) * 0.5) * 5.0
			if u.def.has("_dz"):
				g = u.pos - fwd * (u.radius + 4.0 + (k % 2) * 3.0) + side * (k - (u.troops_n - 1) * 0.5) * 3.0  # (THE SEAWALL's walkway: behind it, not off the edge)
			g.y = _ground(g.x, g.z) if u.def.has("_dz") else Terrain.height(g.x, g.z)
			_fgo[f] = g
			_fyaw[f] = u.yaw
		else:
			_fgo[f] = back
	if not out:
		pass  # (they run back and vanish inside: _troop_tick)


## Troops in the open (host): pick off what comes close.
func _troops_fight(u: Unit) -> void:
	if _ap.is_empty():
		return
	for k in u.troops_n:
		var f := u.troops0 + k
		if _falive[f] == 0 or _floc[f].distance_squared_to(_fgo[f]) > 4.0:
			continue
		if randf() > 0.45:
			continue
		var i := randi() % _ap.size()
		var p := _ap[i]
		if p.distance_squared_to(_floc[f]) > 450.0 * 450.0:
			continue
		var from := _floc[f] + Vector3(0, 1.3, 0)
		var dir := (p + Vector3(0, 1.2, 0) - from).normalized()
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.02).normalized()
		_fyaw[f] = atan2(-dir.x, -dir.z)
		_fturn[f] = 1
		if Game.weapons:
			Game.weapons._spawn(from, dir * 900.0, 0.35, 0.0, 0.0, false, 0)
			var tr: Array = Game.weapons._tracers
			tr[tr.size() - 1]["life"] = minf(float(tr[tr.size() - 1]["life"]), from.distance_to(p) / 900.0 * 1.25 + 0.1)  # (nor these: the wall's cut kept)


func _troop_tick(f: int, u: Unit, dt: float) -> void:
	var p := _floc[f]
	var g := _fgo[f]
	var to := Vector3(g.x - p.x, 0, g.z - p.z)
	var d := to.length()
	var running := d > 0.6
	if running:
		var step := minf(d, 4.8 * dt)
		p += to / d * step
		p.y = _ground(p.x, p.z) if u.def.has("_dz") else Terrain.height(p.x, p.z)
		_floc[f] = p
		_fyaw[f] = atan2(-to.x, -to.z)
	# Overrun: anything on top of them.
	if authority and (_tick + f) % 6 == 0 and u.near_d < 120.0 and _overrun(f, p):
		return
	# Back aboard.
	if not u.troops_out and not running:
		_hide_figure(f)
		return
	if not running and _fshow[f] == 0 and _fturn[f] == 0:
		return  # standing still, facing the same way: nothing to move
	_fturn[f] = 0
	if _squad_draw != null:
		var xf := Transform3D(Basis(Vector3.UP, _fyaw[f]), p)
		if running and _fshow[f] == 1:
			var entry := _squad_draw.slots[f]
			entry.xf = xf
			if entry.level >= 0:
				_squad_draw.batches[entry.level].set_instance_transform(entry.slot, xf)
			return
		if _fshow[f] == 255:
			u.troops_vis += 1
		_fshow[f] = 1 if running else 0
		_squad_draw.place(f, xf, running, _fph[f])
		return
	var bob := sin((_t + _fph[f]) * 9.0) * 0.06 if running else 0.0
	var mesh := 1 if running and int((_t + _fph[f]) * 5.5) % 2 == 0 else 0
	_show_figure(f, mesh, Transform3D(Basis(Vector3.UP, _fyaw[f]), p + Vector3(0, bob, 0)))


## A vehicle's Tank-class came or went (Unit.latched's setter): _cl_ids, by id, ascending.
func _cl_mark(id: int, on: bool) -> void:
	var i := _cl_ids.bsearch(id)
	var there := i < _cl_ids.size() and _cl_ids[i] == id
	if on and not there:
		_cl_ids.insert(i, id)
	elif there and not on:
		_cl_ids.remove_at(i)


## The vehicles _clingers has anything to do for: the A-10s and those with Tank-class on them, by id, ascending
## (a copy: a gnawed vehicle's death takes it out of _cl_ids mid-walk).
func _cl_merge() -> PackedInt32Array:
	if _mech_ids.is_empty():
		return _cl_ids.duplicate()
	var out := PackedInt32Array()
	var i := 0
	var j := 0
	var na := _mech_ids.size()
	var nb := _cl_ids.size()
	while i < na or j < nb:
		if j >= nb or (i < na and _mech_ids[i] < _cl_ids[j]):
			out.append(_mech_ids[i])
			i += 1
		else:
			if i < na and _mech_ids[i] == _cl_ids[j]:
				i += 1
			out.append(_cl_ids[j])
			j += 1
	return out


func _clingers() -> void:
	if not _cl_new:
		_clingers_old()
		return
	var n := 0
	var gnaw := false
	if authority:
		_gnaw_t -= get_physics_process_delta_time()
		if _gnaw_t <= 0.0:
			_gnaw_t = 1.0
			gnaw = true
	# (stage 4 of docs/multicore_plan.md; allies_state.gd _cl_new) Only the A-10s and the vehicles with Tank-class on
	# them, in id order: the others had nothing to do in _clingers_old's walk of every vehicle.
	var ids := _cl_merge()
	if _par:
		var want := PackedInt32Array()
		for u in vehicles:
			if (u.def.has("mech") and u.alive) or (u.alive and u.latched > 0):
				want.append(u.id)
		var got := PackedInt32Array()
		for id in ids:
			var u: Unit = vehicles[id]
			if u.alive and (u.def.has("mech") or u.latched > 0):
				got.append(id)
		_par_note(2, want == got, "old %s, new %s" % [str(want), str(got)])
	for id in ids:
		var u: Unit = vehicles[id]
		if u.def.has("mech") and u.alive and u.mech_cling != u.latched and is_instance_valid(u.walker):
			u.mech_cling = u.latched  # (the A-10: on its own parts, as on a TSF: MechModel.set_clingers; they can be shot off it)
			(u.walker as MechModel).set_clingers(u.latched, _swarm.latched_parts(u.slot) if _swarm != null else PackedByteArray(), _swarm.latched_seeds(u.slot) if _swarm != null else PackedFloat32Array())
		if u.def.has("mech") and u.alive and is_instance_valid(u.walker) and MechModel.is_a10((u.walker as MechModel).style):
			A10Javelin.tick(u.walker as MechModel, u.slot, u.latched, get_physics_process_delta_time(), authority)  # (its Javelin tubes: Tank-class on it don't stay)
		if not u.alive or u.latched <= 0:
			continue
		if gnaw:
			_gnaw(u)
			if not u.alive:
				continue
		if u.def.has("mech"):
			continue
		var show := mini(u.latched, CLING_SPOTS.size())
		for k in show:
			if n >= CLING_N:
				break
			var s: Vector3 = CLING_SPOTS[k]
			var loc := Vector3(s.x * u.radius * 0.45, s.y * (1.4 if u.radius > 4.0 else 1.0), s.z * u.radius * 0.6)
			var wob := sin(_t * 9.0 + k * 2.1 + u.id) * 0.12
			var b := Basis(Vector3.UP, k * 1.9 + wob) * Basis(Vector3.RIGHT, -0.35 + wob)
			_cling_mm.set_instance_transform(n, u.xf * Transform3D(b.scaled(Vector3.ONE * 0.7), loc))
			n += 1
	for i in range(n, _cling_used):
		_cling_mm.set_instance_transform(i, HIDDEN)
	_cling_used = n
	_cling_drawn(n)


## Only as many drawn as cling to something: the pool's 96 Tank-class went through the vertex shader every frame of every mission, hidden
## ones too (271k triangles; perf 2026-12-24). All of them for the first seconds, so the shader's ready.
func _cling_drawn(n: int) -> void:
	var want := n if _t > 3.0 else CLING_N
	if _cling_mm.visible_instance_count != want:
		_cling_mm.visible_instance_count = want


## _clingers as it was: every vehicle (--ally-cling=old).
func _clingers_old() -> void:
	var n := 0
	var gnaw := false
	if authority:
		_gnaw_t -= get_physics_process_delta_time()
		if _gnaw_t <= 0.0:
			_gnaw_t = 1.0
			gnaw = true
	for u in vehicles:
		if u.def.has("mech") and u.alive and u.mech_cling != u.latched and is_instance_valid(u.walker):
			u.mech_cling = u.latched  # (the A-10: on its own parts, as on a TSF: MechModel.set_clingers; they can be shot off it)
			(u.walker as MechModel).set_clingers(u.latched, _swarm.latched_parts(u.slot) if _swarm != null else PackedByteArray(), _swarm.latched_seeds(u.slot) if _swarm != null else PackedFloat32Array())
		if u.def.has("mech") and u.alive and is_instance_valid(u.walker) and MechModel.is_a10((u.walker as MechModel).style):
			A10Javelin.tick(u.walker as MechModel, u.slot, u.latched, get_physics_process_delta_time(), authority)  # (its Javelin tubes: Tank-class on it don't stay)
		if not u.alive or u.latched <= 0:
			continue
		if gnaw:
			_gnaw(u)
			if not u.alive:
				continue
		if u.def.has("mech"):
			continue
		var show := mini(u.latched, CLING_SPOTS.size())
		for k in show:
			if n >= CLING_N:
				break
			var s: Vector3 = CLING_SPOTS[k]
			var loc := Vector3(s.x * u.radius * 0.45, s.y * (1.4 if u.radius > 4.0 else 1.0), s.z * u.radius * 0.6)
			var wob := sin(_t * 9.0 + k * 2.1 + u.id) * 0.12
			var b := Basis(Vector3.UP, k * 1.9 + wob) * Basis(Vector3.RIGHT, -0.35 + wob)
			_cling_mm.set_instance_transform(n, u.xf * Transform3D(b.scaled(Vector3.ONE * 0.7), loc))
			n += 1
	for i in range(n, _cling_used):
		_cling_mm.set_instance_transform(i, HIDDEN)
	_cling_used = n
	_cling_drawn(n)


## The Tank-class clinging to the vehicles as the pilots' rounds can meet them ([slot, world point],
## appended to out: Game.clingers, main.gd, each frame): where _clingers draws them. A round that
## meets one knocks it off dead (Weapons._shoot_clinger -> Swarm.shake_off on the vehicle's slot); one
## that misses goes on into the bus (Misconduct.trace_round: friendly fire). The Developer's 0.6.7
## report #8: "can't shoot tanks off the buses": the swarm takes a clinger out of its grid (trace
## never sees it) and only the pilots' clingers were on this list. Only vehicles with any on them.
func clinger_points(out: Array) -> void:
	if not _cl_new:
		_clinger_points_old(out)
		return
	if _par:
		var a: Array = []
		_clinger_points_old(a)
		var b: Array = []
		_clinger_points_new(b)
		_par_note(2, a == b, "clinger_points: old %d, new %d" % [a.size(), b.size()])
		out.append_array(b)
		return
	_clinger_points_new(out)


## clinger_points over the vehicles with Tank-class on them (_cl_ids), not every vehicle (stage 4; _cl_new).
func _clinger_points_new(out: Array) -> void:
	for id in _cl_ids:
		var u: Unit = vehicles[id]
		if not u.alive or u.latched <= 0:
			continue
		if u.def.has("mech") and is_instance_valid(u.walker):
			for q in (u.walker as MechModel).clinger_points():
				out.append([u.slot, q])
			continue
		var show := mini(u.latched, CLING_SPOTS.size())
		for k in show:
			var s: Vector3 = CLING_SPOTS[k]
			out.append([u.slot, u.xf * Vector3(s.x * u.radius * 0.45, s.y * (1.4 if u.radius > 4.0 else 1.0) + 0.6, s.z * u.radius * 0.6)])


## clinger_points as it was: every vehicle (--ally-cling=old).
func _clinger_points_old(out: Array) -> void:
	for u in vehicles:
		if u == null or not u.alive or u.latched <= 0:
			continue
		if u.def.has("mech") and is_instance_valid(u.walker):
			for q in (u.walker as MechModel).clinger_points():
				out.append([u.slot, q])
			continue
		var show := mini(u.latched, CLING_SPOTS.size())
		for k in show:
			var s: Vector3 = CLING_SPOTS[k]
			out.append([u.slot, u.xf * Vector3(s.x * u.radius * 0.45, s.y * (1.4 if u.radius > 4.0 else 1.0) + 0.6, s.z * u.radius * 0.6)])


func _ev_fire(u: Unit, w: int, at: Vector3) -> void:
	_evq_begin()
	_evq.put_u8(EV_FIRE)
	_evq.put_u16(u.id)
	_evq.put_u8(w)
	_evq.put_u16(_qxz(at.x))
	_evq.put_u16(_qxz(at.z))
	_evq.put_16(clampi(roundi(at.y * 4.0), -32768, 32767))
