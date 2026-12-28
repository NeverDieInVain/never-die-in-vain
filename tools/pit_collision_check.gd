extends SceneTree
## PIT COLLISION CHECK (a player's report on 0.7.8: "the pit/hole collision model is faulty - it blocks TSFs and causes them
## to crash for no apparent reason"): every hole a TSF can fly or walk over on THE HIVE (COAST) (HIVE BEACH, BEACHHEAD) built
## as the game builds it (Terrain.set_zone, HiveSite.attach: the gates' funnels, the drift mouth and its cavern, the burrows,
## the rocks round them), then a TSF-sized body (r 4, 16 m tall: main._props_collision's) swept across each one: walking,
## NOE at 5 and 20 m, level just over the rim and 25 m over it, and dropped straight down into the opening. Every hard push
## (HiveRocks' boxes, the spire's outline, DriftCavern's walls: what Props.collide asks on this map) is checked against what's
## DRAWN there: the site's meshes (lod0, the rocks' near chunks) as trimeshes and the heightmap's ground. A push with nothing
## drawn within MARGIN m of the body is an INVISIBLE hit: printed with where (al along the mouth's out, lat across, y over
## its floor) and what (the box's owner, its size). Also a floor the flight meets (Terrain.ground) with nothing drawn there.
##
## Then THE HILL OVER THE DRIFT'S TUNNEL AND CAVERN: walking on it and flying 5 and 20 m over it, every 8 m.
##
##   godot --headless --audio-driver Dummy --path . -s tools/pit_collision_check.gd [-- --drift-collide=old]
##
## (--drift-collide=old: DriftCavern as it was in 0.7.8, the before. The drift's old crown boxes were data/hive_drift_boxes.json's.)
## Prints PIT CHECK lines per site, then PIT CHECK: PASS (no invisible hit) or FAIL (n).

const R := 4.0
const H := 16.0
const MARGIN := 2.5
const STEP := 1.5

var T: Node
var site: Node3D  # (HiveSite, loaded at run time: its scripts name the autoloads, not known yet when this one compiles)
var rocks: Node3D  # (HiveRocks)
var DC: GDScript  # (DriftCavern)
var _n_frames := 0
var _sites: Array = []  # {name, kind, c: Vector2, out: Vector2, y, r, reach}
var _hard_from := 0  # rocks' box ids from here on are HiveSite's own (_hard, in order)
var _hard_tag: Array[String] = []
var _bodies: Array = []
var _fails := 0
var _fail_lines: Array[String] = []


func _setup() -> void:
	T = root.get_node("Terrain")
	T.set_zone("hive_naval")
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar hive_rocks\nvar hive_spire\n"
	gs.reload()
	var holder := Node3D.new()
	holder.set_script(gs)
	holder.name = "Props"
	root.add_child(holder)
	DC = load("res://scripts/drift_cavern.gd")
	load("res://scripts/hive_site.gd").attach(holder)
	site = holder.get_node("HiveSite")
	rocks = site.rocks
	_hard_from = rocks._ob_c.size() - site._hard.size()
	var hv: Dictionary = T.zone_data["hive"]
	var mc := Vector2(float(hv["c"][0]), float(hv["c"][1]))
	for g in hv["gates"]:
		var pt: Dictionary = T.point("gate_" + String(g["id"]))
		var c := Vector2(float(pt["x"]), float(pt["z"]))
		var drift := String(g.get("style", "")) == "drift"
		var out := Vector2(float(pt["out"][0]), float(pt["out"][1])) if pt.has("out") else (c - mc).normalized()
		_sites.append({"name": "gate " + String(g["id"]) + (" (drift mouth)" if drift else ""), "kind": "drift" if drift else "gate", "c": c, "out": out,
			"y": float(pt["mouth_y"]), "r": float(g["r"]), "reach": 320.0 if drift else float(g["r"]) * 2.2, "draw_reach": 1500.0 if drift else float(g["r"]) * 2.2 + 60.0})
	for b in hv.get("burrows", []):
		var pt: Dictionary = T.point("tunnel_" + String(b["id"]))
		_sites.append({"name": "burrow " + String(b["id"]), "kind": "burrow", "c": Vector2(float(pt["x"]), float(pt["z"])),
			"out": Vector2(float(pt["out"][0]), float(pt["out"][1])).normalized(), "y": float(pt["mouth_y"]), "r": 6.0, "reach": 70.0})
	# whose is each of HiveSite's own boxes (the drift's choke / crown / pieces, the cavern's pillars, the burrows' mouths / pieces)
	for i in site._hard.size():
		var h: Array = site._hard[i]
		var at: Vector3 = h[0]
		var best := ""
		var bd := INF
		for s in _sites:
			var d := Vector2(at.x, at.z).distance_to(s["c"])
			if d < bd:
				bd = d
				best = String(s["name"])
		_hard_tag.append("%s's box #%d (half %.0f x %.0f x %.0f)" % [best, i, (h[1] as Vector3).x, (h[1] as Vector3).y, (h[1] as Vector3).z])
	if "--drift-collide=old" in OS.get_cmdline_user_args():
		_old_crown()
	print("PIT CHECK: %d sites, %d hard boxes (%d HiveSite's own), DriftCavern %s, spire %s" % [_sites.size(), rocks._ob_c.size(), site._hard.size(),
		"on" if DC.on else "off", "yes" if site.spire != null else "no"])


## The before: the drift's crown as 0.7.8 had it (data/hive_drift_boxes.json's "drift": two boxes, 60 x 10 x 7 half, 9 m over the
## arch's top), in place of the strips that follow the drawn crown now (theirs moved out of the way).
func _old_crown() -> void:
	var g02: Dictionary = _sites.filter(func(s): return s["kind"] == "drift")[0]
	var pt: Dictionary = T.point("gate_g02")
	var at := Vector3(float(pt["x"]), float(pt["mouth_y"]), float(pt["z"]))
	var yaw := atan2(float(pt["out"][0]), float(pt["out"][1]))
	var n := 0
	for i in site._hard.size():
		var h: Array = site._hard[i]
		if String(_hard_tag[i]).begins_with(String(g02["name"])) and (h[1] as Vector3).x == 1.0 and (h[1] as Vector3).z == 13.0:
			rocks._ob_c[_hard_from + i] = Vector3(0.0, -1.0e6, 0.0)
			n += 1
	for zc in [-38.0, -50.0]:
		rocks.add_box(at + Basis(Vector3.UP, yaw) * Vector3(0.0, 71.9, zc), Vector3(60.0, 10.0, 7.0), yaw)
		_hard_tag.append("%s's OLD crown box (half 60 x 10 x 7)" % g02["name"])
	print("PIT CHECK: the before: DriftCavern as 0.7.8, the drift's old crown (%d strips out)" % n)


func _physics_process(_d: float) -> bool:
	_n_frames += 1
	if _n_frames == 1:
		_setup()
		return false
	if _n_frames == 2:
		for s in _sites:
			_bodies.append(_drawn_body(s))
		return false
	if _n_frames < 5:
		return false  # (the bodies into the space)
	for i in _sites.size():
		_sweep(_sites[i])
		if _sites[i]["kind"] == "drift":
			_over_cavern(_sites[i])
	if _fails == 0:
		print("PIT CHECK: PASS (no invisible hit)")
	else:
		print("PIT CHECK: FAIL (%d invisible hits)" % _fails)
	return true


## What's drawn round a site, as one static trimesh: its own meshes (lod0) and the rocks' near chunks, within its reach.
func _drawn_body(s: Dictionary) -> StaticBody3D:
	var c: Vector2 = s["c"]
	var reach := float(s.get("draw_reach", float(s["reach"]) + 60.0))
	var faces := PackedVector3Array()
	for n in site.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.visibility_range_begin > 0.0:
			continue
		var xf := mi.global_transform
		var o := xf.origin
		if Vector2(o.x, o.z).distance_to(c) > reach + 400.0 and not String(mi.get_path()).contains("Cavern_"):
			continue
		if String(mi.name).begins_with("Monument") or String(mi.name).begins_with("Wrecks") or String(mi.name).begins_with("Army"):
			continue
		var f := mi.mesh.get_faces()
		for v in f:
			faces.append(xf * v)
	# the rocks as their chunks draw them near (from the placement: the headless renderer keeps no MultiMesh buffers)
	for xk in rocks._xf:
		var kind := String(xk).get_slice("|", 0)
		var me: Mesh = rocks._kit.get("rock_%s_lod0" % kind)
		if me == null:
			continue
		var f := me.get_faces()
		var xs: PackedFloat32Array = rocks._xf[xk]
		for i in xs.size() / 12:
			var o := i * 12
			if Vector2(xs[o + 3], xs[o + 11]).distance_to(c) > reach:
				continue
			var xf := Transform3D(Basis(Vector3(xs[o], xs[o + 4], xs[o + 8]), Vector3(xs[o + 1], xs[o + 5], xs[o + 9]), Vector3(xs[o + 2], xs[o + 6], xs[o + 10])),
				Vector3(xs[o + 3], xs[o + 7], xs[o + 11]))
			for v in f:
				faces.append(xf * v)
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = sh
	b.add_child(cs)
	root.add_child(b)
	return b


## The hard push Props.collide would give here on this map (its hive part), and who gave it.
func _push(p: Vector3) -> Array:
	var rp: Vector3 = rocks.collide(p, R, H)
	if rp != Vector3.ZERO:
		return [rp, _rock_tag(p)]
	if DC.on:
		var dp: Vector3 = DC.collide(p, R, H)
		if dp != Vector3.ZERO:
			return [dp, "DriftCavern (the drift's tunnel / cavern rock)"]
	if site.spire != null:
		var sp: Vector3 = site.spire.collide(p, R, H)
		if sp != Vector3.ZERO:
			return [sp, "the spire's outline"]
	return [Vector3.ZERO, ""]


## Which of the rocks' boxes holds a body at p (HiveRocks.collide's own test).
func _rock_tag(p: Vector3) -> String:
	var g0 := Vector2i(floori((p.x - R) / 64.0), floori((p.z - R) / 64.0))
	var g1 := Vector2i(floori((p.x + R) / 64.0), floori((p.z + R) / 64.0))
	for gz in range(g0.y, g1.y + 1):
		for gx in range(g0.x, g1.x + 1):
			var ids = rocks._grid.get(Vector2i(gx, gz))
			if ids == null:
				continue
			for id: int in ids:
				var c: Vector3 = rocks._ob_c[id]
				var h: Vector3 = rocks._ob_h[id]
				if p.y > c.y + h.y or p.y + H < c.y - h.y:
					continue
				var dx := p.x - c.x
				var dz := p.z - c.z
				var lx: float = dx * rocks._ob_cs[id] - dz * rocks._ob_sn[id]
				var lz: float = dx * rocks._ob_sn[id] + dz * rocks._ob_cs[id]
				if h.x + R - absf(lx) > 0.0 and h.z + R - absf(lz) > 0.0:
					return _hard_tag[id - _hard_from] if id >= _hard_from else "a rock's box #%d (half %.0f x %.0f x %.0f)" % [id, h.x, h.y, h.z]
	return "a rock's box"


## Anything drawn within MARGIN of the body (feet at p): the site's meshes, or the ground rising over its knees.
## (a push up, a step: something drawn about where it lifts the feet to explains it; the floor under them doesn't)
func _drawn_near(p: Vector3, body: StaticBody3D, push := Vector3.ZERO) -> String:
	var up := push.y > 0.5 and absf(push.x) + absf(push.z) < 0.01
	var lo := push.y - MARGIN if up else -MARGIN  # (the box's bottom over the feet)
	var hi := H + MARGIN
	var q := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3((R + MARGIN) * 2.0, hi - lo, (R + MARGIN) * 2.0)
	q.shape = bx
	q.transform = Transform3D(Basis(), p + Vector3(0.0, (lo + hi) * 0.5, 0.0))
	var hits := root.get_world_3d().direct_space_state.intersect_shape(q, 4)
	for h in hits:
		if h["collider"] == body:
			return "mesh"
	var top := -INF
	for ix in range(-3, 4):
		for iz in range(-3, 4):
			top = maxf(top, T.height(p.x + ix * (R + MARGIN) / 3.0, p.z + iz * (R + MARGIN) / 3.0))
	if top > p.y + 3.0 and top < p.y + H + MARGIN + 40.0:
		return "ground"
	return ""


func _sweep(s: Dictionary) -> void:
	var c: Vector2 = s["c"]
	var out: Vector2 = s["out"]
	var side := Vector2(out.y, -out.x)
	var y0 := float(s["y"])
	var reach := float(s["reach"])
	var body: StaticBody3D = _bodies[_sites.find(s)]
	var hits := 0
	var bad := 0
	var lines := 0
	var seen := {}
	var modes := ["walk", "noe5", "noe20", "level_rim", "level_rim25"]
	for hd in 8:
		var dir := out.rotated(TAU * hd / 8.0)
		var lat_dir := Vector2(dir.y, -dir.x)
		for lane: float in [-0.45, 0.0, 0.45]:
			var start := c - dir * reach + lat_dir * lane * reach
			for mode: String in modes:
				lines += 1
				var touching := false
				var feet: float = T.ground(Vector3(start.x, 1.0e5, start.y))
				var n := int(reach * 2.0 / STEP)
				for i in n + 1:
					var q := start + dir * (i * STEP)
					var g: float = T.ground(Vector3(q.x, feet + 2.0, q.y))
					match mode:
						"walk": feet = g
						"noe5": feet = maxf(T.ground_look(Vector3(q.x, feet + 2.0, q.y)), g) + 5.0
						"noe20": feet = maxf(T.ground_look(Vector3(q.x, feet + 2.0, q.y)), g) + 20.0
						"level_rim": feet = y0 + 3.0
						"level_rim25": feet = y0 + 25.0
					if feet < g - 0.5:
						# (a level flight into the ground: what it meets should be drawn there; then it's down, the line ends)
						var ry := _ray_down(Vector3(q.x, g + 40.0, q.y))
						if ry < g - 2.0:
							bad += 1
							var key2 := "floor|%s" % mode
							if not seen.has(key2):
								seen[key2] = true
								_report(s, mode, Vector3(q.x, feet, q.y), [Vector3.UP, "Terrain.ground's floor %.1f m over anything drawn" % (g - ry)])
						break
					var p := Vector3(q.x, feet, q.y)
					var r := _push(p)
					if r[0] == Vector3.ZERO:
						touching = false
					elif not touching:
						touching = true
						hits += 1
						var dn := _drawn_near(p, body, r[0])
						if dn == "":
							bad += 1
							var key := "%s|%s|%s" % [r[1], mode, _dir_class(r[0])]
							if not seen.has(key):
								seen[key] = true
								_report(s, mode, p, r)
	# down into the opening: dropped straight from 60 m over the mouth to the ground, every 6 m across it
	var rr := float(s["r"]) * (0.4 if s["kind"] == "drift" else 0.9)
	var drops := 0
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var q := c + side * (ix / 6.0 * rr) + out * (iz / 6.0 * rr + (-60.0 if s["kind"] == "drift" else 0.0))
			if (q - c).length() > rr + 70.0:
				continue
			drops += 1
			var y := y0 + 60.0
			var g: float = T.ground(Vector3(q.x, y, q.y))
			var touching := false
			while y > g:
				var p := Vector3(q.x, y, q.y)
				var r := _push(p)
				if r[0] != Vector3.ZERO and not touching:
					touching = true
					hits += 1
					if _drawn_near(p, body, r[0]) == "":
						bad += 1
						var key := "%s|drop|%s" % [r[1], _dir_class(r[0])]
						if not seen.has(key):
							seen[key] = true
							_report(s, "drop", p, r)
				elif r[0] == Vector3.ZERO:
					touching = false
				y -= 1.0
				g = T.ground(Vector3(q.x, y + 2.0, q.y))
	print("PIT CHECK %-26s %4d sweeps + %3d drops: %4d hard contacts, %4d with nothing drawn there" % [s["name"], lines, drops, hits, bad])
	_fails += bad


## THE HILL OVER THE DRIFT'S TUNNEL AND CAVERN: every 8 m over its footprint (and 120 m either side), a TSF walking on the land
## and flying 5 and 20 m over it: any hard push with nothing drawn there, and any ground under it below the land it's on
## (Terrain.ground giving the tunnel's floor up on the hill: it would drop through the land).
func _over_cavern(s: Dictionary) -> void:
	var body: StaticBody3D = _bodies[_sites.find(s)]
	var n := 0
	var bad := 0
	var fall := 0
	var seen := {}
	var bk := -40.0
	while bk < DC.back() + 40.0:
		var lat: float = -DC.half_at(clampf(bk, 0.0, DC.back())) - 120.0
		while lat <= DC.half_at(clampf(bk, 0.0, DC.back())) + 120.0:
			var w: Vector2 = DC._world(bk, lat)
			var land: float = T.height(w.x, w.y)
			var roof: float = DC.ceil_at(w.x, w.y)
			for agl: float in [0.0, 5.0, 20.0]:
				n += 1
				var p := Vector3(w.x, land + agl, w.y)
				var r := _push(p)
				if r[0] != Vector3.ZERO and String(r[1]).begins_with("DriftCavern") and _drawn_near(p, body, r[0]) == "":
					bad += 1
					var key := "%s|%.0f|%s" % [r[1], agl, _dir_class(r[0])]
					if not seen.has(key):
						seen[key] = true
						_report(s, "hill +%.0f" % agl, p, r)
				var g: float = T.ground(Vector3(w.x, p.y + 2.0, w.y))
				if agl == 0.0 and g < land - 2.0 and land > roof:
					fall += 1
					if not seen.has("fall"):
						seen["fall"] = true
						_report(s, "hill walk", p, [Vector3.DOWN, "Terrain.ground %.1f m under the land it's on (the tunnel's floor: it drops through the hill)" % (land - g)])
			lat += 8.0
		bk += 8.0
	print("PIT CHECK %-26s %5d samples over the tunnel and cavern: %4d pushes with nothing drawn there, %4d drops through the land" % [s["name"] + " hill", n, bad, fall])
	_fails += bad + fall


func _dir_class(v: Vector3) -> String:
	return "down" if v.y < -0.5 * v.length() else ("up" if v.y > 0.5 * v.length() else "side")


func _ray_down(from: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -400.0, 0.0))
	q.hit_back_faces = true
	var h := root.get_world_3d().direct_space_state.intersect_ray(q)
	var y: float = T.height(from.x, from.z)
	if not h.is_empty():
		y = maxf(y, (h["position"] as Vector3).y)
	return y


func _report(s: Dictionary, mode: String, p: Vector3, r: Array) -> void:
	var c: Vector2 = s["c"]
	var out: Vector2 = s["out"]
	var d := Vector2(p.x, p.z) - c
	print("  INVISIBLE  %-24s %-11s al %6.1f lat %6.1f  feet %5.1f over the mouth (%.1f over the land)  push (%.1f, %.1f, %.1f)  %s" % [s["name"], mode,
		d.dot(out), d.dot(Vector2(out.y, -out.x)), p.y - float(s["y"]), p.y - T.height(p.x, p.z), r[0].x, r[0].y, r[0].z, r[1]])
