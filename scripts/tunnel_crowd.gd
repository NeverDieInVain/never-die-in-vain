extends Node3D
## THE CROWD ASLEEP IN A TUNNEL MAP (the Developer 2026-12-24, on BLACK MARROW: "add in obscene amounts of beta, try 20k spread across
## the map"): thousands of BETA standing on the floors, walls and crowns of its ways, along the whole graph. TunnelSwarm steps each of
## its creatures in script, so they can't all be its own: here each is a place and an instance in a cube's MultiMesh, drawn when the
## map's sections show it and costing the CPU nothing. One within "wake" m of a machine becomes a creature of TunnelSwarm's pool on the
## spot (it needs one free: "pool" is how many can be up at once) and is gone from here.
## Most stand in packs ("cluster them", the same day), at the forks and chambers and along the ways, quiet stretches between; some alone.
## A tunnel_swarm block's "crowd": {"kinds": {"tank": n, ..}, "pack": how many a pack (280; 0: all spread evenly), "alone": the share in
## none (0.12), "top": {"kinds": {..}, "pack": n, "ring": [m, m] from the map's middle} hordes on the ground over the tunnels (a map with
## its surface in the rock's own field), "wake": m (0: never), "seed": n, "clear": m round the start left empty}.
## Asleep they can't be shot (nothing to hit till they're up), and it's this machine's own: not for co-op yet.

const CUBE := 64.0  # m
const EVERY := 6  # ticks between looks round for who wakes
const WAKES := 24  # a look, at most
const CRAWL := {"tank": 0.5, "warrior": 0.2, "grappler": 0.0, "destroyer": 0.0}  # the share on the walls and the crown

var ts: TunnelSwarm
var cfg := {}
var left := 0  # asleep now
var woken := 0
var short := 0  # looks that found the pool empty
var _cubes := {}  # Vector3i -> {"c": centre, "secs": PackedInt32Array, "m": [members], "mm": {kind: MultiMesh}, "nodes": [..]}
var _cam_sec := -2
var _tick := 0
var _log_t := 0.0


func _init(swarm: TunnelSwarm, block: Dictionary) -> void:
	ts = swarm
	cfg = block
	name = "TunnelCrowd"


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var nav := ts.nav
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get("seed", 2024))
	var from: Vector3 = Game.player.pos if Game.player != null else Vector3.INF
	var clear := float(cfg.get("clear", 160.0))
	_below(rng, from, clear)
	var under := left
	if cfg.get("top") is Dictionary:
		_above(cfg["top"], rng, from, clear)
	for q: Dictionary in _cubes.values():
		_build(q)
	_full.clear()
	LogBatch.out("TUNNEL CROWD: %d asleep (%d on the surface) in %d cubes, made in %d ms" % [left, left - under, _cubes.size(), Time.get_ticks_msec() - t0])


## Down the ways: packs, each round a place on one, on its floor or up its wall and crown; and the ones alone.
func _below(rng: RandomNumberGenerator, from: Vector3, clear: float) -> void:
	var nav := ts.nav
	var kinds: Dictionary = cfg.get("kinds", {})
	var total := 0
	for k: String in kinds:
		total += int(kinds[k])
	var size := int(cfg.get("pack", 280))
	var packs: Array = []  # [way, s, angle round it]
	if size > 0:
		var ways := _ways(0)
		for q in ceili(total * (1.0 - float(cfg.get("alone", 0.12))) / size):
			var e := _way(ways, rng)
			var s := rng.randf() * nav.elen[e]
			if q % 2 == 0:  # (every other one by a way's end: a fork, a chamber)
				s = rng.randf_range(20.0, 110.0)
				s = minf(s, nav.elen[e] * 0.5) if rng.randf() < 0.5 else maxf(nav.elen[e] - s, nav.elen[e] * 0.5)
			packs.append([e, s, atan(rng.randf_range(-0.7, 0.7)), rng.randf_range(1.2, 3.0) * (1.0 if rng.randf() < 0.5 else -1.0)])
	for k: String in kinds:
		var a := _spare(k)
		if a < 0:
			continue
		var grp := int(TunnelNav.KIND_GROUP[k])
		var ways := _ways(grp)
		for _j in int(kinds[k]):
			var climbs := rng.randf() < float(CRAWL[k])
			for _try in 6:  # (its own ground: a place nobody has)
				var e := -1
				var s := 0.0
				var th := 0.0
				if not packs.is_empty() and rng.randf() >= float(cfg.get("alone", 0.12)):
					var pk: Array = packs[rng.randi() % packs.size()]
					e = pk[0]
					if not nav.allowed(e, grp):
						continue
					var wide := maxf(nav.pr[(nav.ep0[e] + nav.ep0[e + 1]) / 2], 25.0)
					s = float(pk[1]) + rng.randfn(0.0, 34.0)
					if s < 0.0 or s > nav.elen[e]:
						continue
					th = (float(pk[3]) if climbs else float(pk[2])) + rng.randfn(0.0, 30.0) / wide
					th = clampf(absf(th), 1.05, 3.1) * signf(th) if climbs else clampf(th, -0.9, 0.9)
				else:
					e = _way(ways, rng)
					s = rng.randf() * nav.elen[e]
					th = rng.randf_range(1.05, 3.1) * (1.0 if rng.randf() < 0.5 else -1.0) if climbs else atan(rng.randf_range(-1.0, 1.0) * 1.2)
				_stand(a, e, s, 1.0, th)
				var p := nav.a_pos[a]
				if p.distance_squared_to(from) < clear * clear or not _room(k, p):
					continue
				_add(k, p, nav.a_up[a], nav.a_fwd[a], e, s, nav.a_th[a], rng)
				break
		nav.a_mode[a] = TunnelNav.M_OFF


## On the ground over the tunnels: packs of them in a ring round the spire.
func _above(top: Dictionary, rng: RandomNumberGenerator, from: Vector3, clear: float) -> void:
	var kinds: Dictionary = top.get("kinds", {})
	var total := 0
	for k: String in kinds:
		total += int(kinds[k])
	var ring: Array = top.get("ring", [700.0, 2300.0])
	var packs: Array = []
	for _q in ceili(total / float(top.get("pack", 320))):
		for _try in 20:
			var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(lerpf(pow(ring[0], 2.0), pow(ring[1], 2.0), rng.randf()))
			if _ground(at.x, at.y).is_finite():
				packs.append(at)
				break
	if packs.is_empty():
		return
	packs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(Vector2(from.x, from.z)) < b.distance_squared_to(Vector2(from.x, from.z)))
	LogBatch.out("TUNNEL CROWD: %d packs on the surface, the nearest at %s, %s" % [packs.size(), packs[0], packs[mini(1, packs.size() - 1)]])
	for k: String in kinds:
		if _spare(k) < 0:
			continue
		for _j in int(kinds[k]):
			for _try in 6:
				var c: Vector2 = packs[rng.randi() % packs.size()]
				var p := _ground(c.x + rng.randfn(0.0, 55.0), c.y + rng.randfn(0.0, 55.0))
				if not p.is_finite() or p.distance_squared_to(from) < clear * clear or not _room(k, p):
					continue
				_add(k, p, Vector3.UP if k == "destroyer" else ts.nav._sdfn(p + Vector3(0, 2.5, 0), 3.0), Vector3.FORWARD, -1, 0.0, 0.0, rng)
				break


## The open ground at x, z: INF where it's a cut down into the tunnels, a cliff or the spire.
func _ground(x: float, z: float) -> Vector3:
	var y: float = ts.space.floor_at(Vector3(x, 160.0, z))
	if y < -1.0 or y > 160.0 or ts.nav._sdfn(Vector3(x, y + 2.5, z), 3.0).y < 0.85:
		return Vector3.INF
	return Vector3(x, y, z)


func _spare(k: String) -> int:
	var pool: PackedInt32Array = ts._pool_of.get(k, PackedInt32Array())
	if pool.is_empty():
		push_warning("TunnelCrowd: no %s in the pool to wake them as" % k)
		return -1
	return pool[pool.size() - 1]  # (the nav's own placing is tried on this one)


## The ways a group may go down, summed by their floor: [sum, way].
func _ways(grp: int) -> Array:
	var nav := ts.nav
	var out: Array = []
	var sum := 0.0
	for e in nav.ea.size():
		if nav.et[e] != TunnelNav.E_CLIMB and nav.allowed(e, grp):
			sum += nav.elen[e] * clampf(nav.pr[(nav.ep0[e] + nav.ep0[e + 1]) / 2], 30.0, 140.0)
			out.append([sum, e])
	return out


static func _way(ways: Array, rng: RandomNumberGenerator) -> int:
	var pick := rng.randf() * float(ways[-1][0])
	for w: Array in ways:
		if pick <= float(w[0]):
			return int(w[1])
	return int(ways[-1][1])


const ROOM := {"tank": 5.5, "warrior": 4.0, "grappler": 13.0, "destroyer": 22.0}  # m each keeps clear
var _full := {}  # Vector3i (4 m) -> true: taken


func _room(k: String, p: Vector3) -> bool:
	var n := int(float(ROOM[k]) * 0.5 / 4.0)
	var c := Vector3i((p / 4.0).floor())
	for pass_ in 2:
		for x in range(-n, n + 1):
			for y in range(-n, n + 1):
				for z in range(-n, n + 1):
					if pass_ == 1:
						_full[c + Vector3i(x, y, z)] = true
					elif _full.has(c + Vector3i(x, y, z)):
						return false
	return true


func _add(k: String, p: Vector3, up: Vector3, fwd: Vector3, e: int, s: float, th: float, rng: RandomNumberGenerator) -> void:
	var key := Vector3i((p / CUBE).floor())
	if not _cubes.has(key):
		_cubes[key] = {"c": (Vector3(key) + Vector3.ONE * 0.5) * CUBE, "secs": {}, "m": [], "nodes": []}
	var q: Dictionary = _cubes[key]
	(q["secs"] as Dictionary)[ts.space.section_at(p + up * 3.0)] = true
	var f := (fwd - up * fwd.dot(up)).normalized().rotated(up, rng.randf() * TAU)
	(q["m"] as Array).append({"k": k, "e": e, "s": s, "th": th, "p": p, "u": up, "f": f, "w": rng.randf_range(1.0, 997.0)})
	left += 1


## Creature i stood on way e at s, th round it.
func _stand(i: int, e: int, s: float, dir: float, th: float) -> void:
	var nav := ts.nav
	nav.put_on_edge(i, e, s, dir, th, 0.0)
	if nav.et[e] == TunnelNav.E_BORE and absf(th) > 0.5:  # (put_on_edge starts them on the floor's middle and lets them ease round)
		nav.a_th[i] = th
		nav._place(i, 0.0)


func _build(q: Dictionary) -> void:
	var by := {}
	for c: Dictionary in q["m"]:
		if not by.has(c["k"]):
			by[c["k"]] = []
		c["j"] = (by[c["k"]] as Array).size()
		by[c["k"]].append(c)
	q["mm"] = {}
	for k: String in by:
		var l: Array = by[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = (ts._mm[k][0] as MultiMesh).mesh
		mm.instance_count = l.size()
		for c: Dictionary in l:
			var up: Vector3 = c["u"]
			var bz: Vector3 = -(c["f"] as Vector3)
			mm.set_instance_transform(c["j"], Transform3D(Basis(up.cross(bz).normalized(), up, bz), c["p"]))
			mm.set_instance_custom_data(c["j"], _still(k, c["w"]))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = ts._mat_of[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB((q["c"] as Vector3) - Vector3.ONE * (CUBE * 0.5 + 12.0), Vector3.ONE * (CUBE + 24.0))
		mi.visible = false
		add_child(mi)
		q["mm"][k] = mm
		q["nodes"].append(mi)


## Standing, as swarm.gdshader's idles are asked for (its INSTANCE DATA).
static func _still(k: String, seed_w: float) -> Color:
	match k:
		"tank":
			return Color(BetaMeshes.anim_x(4, 4, 0.0), 0.0, 0.0, seed_w)
		"warrior":
			return Color(BetaMeshes.anim_x(3, 3, 0.0), 0.0, 0.0, seed_w)
		"destroyer":
			return Color(0.0, 0.0, -1.0, seed_w)
	return Color(0.0, 0.0, 0.0, seed_w)


## TunnelSwarm's tick (the prey: its _mechs).
func tick(dt: float) -> void:
	_tick += 1
	if ts.space._sec_cam != _cam_sec:  # (the camera's in another section: what shows from it)
		_cam_sec = ts.space._sec_cam
		var vis: PackedByteArray = ts.space.sec_vis
		for q: Dictionary in _cubes.values():
			var on := false
			for s: int in q["secs"]:
				if s < 0 or vis[s] == 1:
					on = true
					break
			for nd: Node3D in q["nodes"]:
				nd.visible = on
	var r := float(cfg.get("wake", 260.0))
	if r > 0.0 and _tick % EVERY == 0:
		_look(r)
	_log_t -= dt
	if ts._log and _log_t <= 0.0:
		_log_t = 2.0
		var shown := 0
		for q: Dictionary in _cubes.values():
			if not (q["nodes"] as Array).is_empty() and (q["nodes"][0] as Node3D).visible:
				shown += (q["m"] as Array).size()
		LogBatch.out("TUNNEL CROWD t %.0f: %d asleep (%d in the sections drawn), %d woken, %d up now, pool short %d times" % [ts._t, left, shown, woken, ts.alive_in(), short])


## The nearest asleep within r of a machine: up.
func _look(r: float) -> void:
	var n := int(ceil((r + CUBE) / CUBE))
	var near: Array = []
	var seen := {}
	for mech in ts._mechs:
		var p: Vector3 = mech.pos
		var c0 := Vector3i((p / CUBE).floor())
		for x in range(-n, n + 1):
			for y in range(-n, n + 1):
				for z in range(-n, n + 1):
					var key := c0 + Vector3i(x, y, z)
					if seen.has(key) or not _cubes.has(key):
						continue
					seen[key] = true
					var d := (_cubes[key]["c"] as Vector3).distance_to(p)
					if d < r + CUBE * 0.5 and not (_cubes[key]["m"] as Array).is_empty():
						near.append([d, key])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var up := 0
	for it: Array in near:
		var q: Dictionary = _cubes[it[1]]
		var keep: Array = []
		for c: Dictionary in q["m"]:
			if up >= WAKES or (int(c["e"]) < 0 and c["k"] != "tank" and not _by(c["p"], TOP_R)) or not _wake(c, q):
				keep.append(c)
			else:
				up += 1
		q["m"] = keep
		if up >= WAKES:
			return


const TOP_R := 130.0  # m: up on the ground there are no ways to come along: one that walks goes straight at you, from this near (TunnelNav.FREE_R)


func _by(p: Vector3, r: float) -> bool:
	for mech in ts._mechs:
		if (mech.pos as Vector3).distance_squared_to(p) < r * r:
			return true
	return false


func _wake(c: Dictionary, q: Dictionary) -> bool:
	var k: String = c["k"]
	var i := ts._take(k)
	if i < 0:
		short += 1
		return false
	var nav := ts.nav
	var e: int = c["e"]
	var s: float = c["s"]
	var grp := int(TunnelNav.KIND_GROUP[k])
	var on := 1.0 if e < 0 else -1.0 if nav.dist_at(e, minf(s + 1.0, nav.elen[e]), grp) > nav.dist_at(e, s, grp) else 1.0
	if e >= 0:
		_stand(i, e, s, on, c["th"])
	else:
		nav.a_pos[i] = c["p"]
		nav.a_up[i] = c["u"]
		nav.a_fwd[i] = c["f"]
		nav._go_free(i)
	nav.a_spd[i] = 0.0
	ts.ph[i] = c["w"]
	ts.released[i] = 1
	ts._come_in(i)
	ts._rel_t[i] = ts._t
	(q["mm"][k] as MultiMesh).set_instance_transform(c["j"], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), c["p"]))
	left -= 1
	woken += 1
	return true
