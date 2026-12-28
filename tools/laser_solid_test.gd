extends Node
## BUILDINGS AND THE SEAWALL BETWEEN A LASER-CLASS AND ITS TARGET (0.7.12, scripts/laser_solid.gd): the lines against a plain march (every
## standing building's own box, the wall's own footprint), then one Laser-class and the pilot round a building: behind it, over its roof
## line, back behind it mid-charge, the building down mid-charge, up on roofs; the wing; ordnance; how much more ground is safe; the cost.
##   godot --headless --audio-driver Dummy --path . res://tools/laser_solid_test.tscn --
##     --debug-scenes-file=res://tools/debug/laser_fire_scenes.json --debug-scene=laser_solid_city   (_wall, _hills, _sado)
## LASER SOLID PASS / FAIL.

var l: LaserNet
var sw: Swarm
var pr
var sol
var wait := 0
var bad := 0
var rng := RandomNumberGenerator.new()
var boxes: Array = []  # [id, centre, cos, sin, half x, half z, y0, y1]


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserSolidWatch"
	tree.root.add_child(n)
	tree.change_scene_to_file("res://main.tscn")


func ok(what: String, yes: bool, more := "") -> void:
	if not yes:
		bad += 1
	print("LASERSOLID %s  %s  %s" % ["ok  " if yes else "FAIL", what, more])


func _physics_process(_dt: float) -> void:
	if Swarm._cur == null or not is_instance_valid(Swarm._cur) or Game.lasers == null or Game.player == null or Swarm._cur.lasers.is_empty():
		return
	wait += 1
	if wait < 60:
		return
	set_physics_process(false)
	l = Game.lasers
	sw = Swarm._cur
	pr = Game.props
	sol = l._solid
	rng.seed = 5
	l.now = 100.0
	l._place()
	l._solid_on = sol.any()
	for i in l._site_conf.size():
		l._site_conf[i] = 1
	_boxes()
	print("LASERSOLID %d Laser-class, %d sites, %d buildings standing, %d boxes, wall %s" % [sw.lasers.size(), l.sites.size(), boxes.size(), pr.solids.size(), SeawallSite.current != null])
	if SeawallSite.current != null:
		_wall()
	else:
		_lines()
		if String(Terrain.zone_name if "zone_name" in Terrain else "") == "city_lab" or boxes.size() > 100 and "laser_solid_city" in " ".join(OS.get_cmdline_user_args()):
			_town()
	_diff()
	_steady()
	_share()
	_cost()
	print("LASER SOLID %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(0 if bad == 0 else 1)


func _boxes() -> void:
	boxes.clear()
	var seen := {}
	for k in pr._bld_grid:
		for id: int in pr._bld_grid[k]:
			if seen.has(id) or pr.broken[id] != 0:
				continue
			seen[id] = true
			var b: AABB = pr.tree_solids[id]
			var c := b.get_center()
			boxes.append([id, c, cos(pr.prop_yaw[id]), sin(pr.prop_yaw[id]), pr.prop_hx[id], pr.prop_hz[id], b.position.y, b.end.y])


## The plain march through the buildings (`grow`: every box that much bigger): the first one's id, -2 a works' box, -1 none.
func march(a: Vector3, b: Vector3, grow := 0.0, but := -1) -> int:
	var d := a.distance_to(b)
	var n := ceili(d)
	var near: Array = []
	var bb := AABB(a, Vector3.ZERO).expand(b).grow(60.0)
	for q in boxes:
		if q[0] != but and bb.has_point(q[1] * Vector3(1, 0, 1) + Vector3(0, clampf(q[1].y, bb.position.y, bb.end.y), 0)):
			near.append(q)
	for j in range(5, n):
		var p := a.lerp(b, float(j) / n)
		if p.distance_to(b) < 0.5:
			break
		for q in near:
			if p.y < q[6] - grow or p.y > q[7] + grow:
				continue
			var x: float = p.x - q[1].x
			var z: float = p.z - q[1].z
			if absf(x * q[2] - z * q[3]) < q[4] + grow and absf(x * q[3] + z * q[2]) < q[5] + grow:
				return q[0]
		for s: AABB in pr.solids:
			if s.grow(grow).has_point(p):
				return -2
	return -1


func over(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height(x, z), z)


func _lines() -> void:
	var n := 0
	var stop := 0
	var wrong := 0
	var graze := 0
	var other := 0
	var same := 0
	var us := 0
	for k in 1000:
		var e: Vector3 = l.sites[rng.randi() % l.sites.size()]
		var to := over(rng.randf_range(-900, 900), rng.randf_range(-900, 900)) if k % 2 == 0 else over(e.x + rng.randf_range(-700, 700), e.z + rng.randf_range(-700, 700))
		to.y += rng.randf_range(2.0, 60.0)
		if e.distance_to(to) < 30.0:
			continue
		n += 1
		var t0 := Time.get_ticks_usec()
		var got: bool = sol.blocked(e, to)
		us += Time.get_ticks_usec() - t0
		stop += 1 if got else 0
		var hard := HeavyLaser.hard_block(e, to + (to - e).normalized() * HeavyLaser.LET_END)  # (the Heavy Laser-class's own answer)
		same += 1 if hard == got else 0
		var m := march(e, to)
		if got == (m != -1):
			continue
		if got and march(e, to, 0.8) != -1 or not got and march(e, to, -0.3) == -1:
			graze += 1  # (a corner between two steps of the march)
		elif got and pr.landmarks != null:
			other += 1  # (a landmark's: a bridge, a pylon; the march knows buildings and works)
		else:
			wrong += 1
	ok("the lines agree with the march", wrong == 0 and (stop > 50 or l.sites.size() < 100), "%d lines, %d stopped, %d grazing a corner, %d a landmark's, %d wrong; %d the same as the Heavy Laser-class's look; %.1f us a line" % [n, stop, graze, other, wrong, same, float(us) / n])


func still(p: PilotMech, at: Vector3) -> void:
	p.pos = at
	p.vel = Vector3.ZERO
	p.ground_h = Terrain.height(at.x, at.z)
	p.agl = at.y - p.ground_h


func reset() -> void:
	l._firing = false
	l._charge_t = 0.0
	l._charging = false
	l.charge = 0.0
	l.seen_by = -1
	l.level = 0
	l._was_over = false
	l._mask_cache.clear()
	l._solid_cache.clear()
	l._shoot_cache.clear()
	l._track = LaserNet.Track.new()
	l._track_ahead = LaserNet.Track.new()


func step(p: PilotMech, secs: float, stop := Callable()) -> float:
	var t := 0.0
	while t < secs:
		l.update_player(p, 1.0 / 60.0)
		t += 1.0 / 60.0
		if stop.is_valid() and stop.call():
			return t
	return -1.0


func only(id: int) -> void:
	for c in sw.lasers:
		l._ready_at[c["id"]] = -1.0 if c["id"] == id else 1.0e9
	l._place()


func _town() -> void:
	var p: PilotMech = Game.player
	p.phase = "mech"
	p.alive = true
	p.stance = 0.0
	var top := LaserNet.body_top(0.0)
	# one Laser-class, one building: a place behind it over their line, all of the body hidden by it alone
	var id := -1
	var at := Vector3.INF
	var by := -1
	var side := Vector3.ZERO
	for _k in 30000:
		var i := rng.randi() % l.sites.size()
		var q: Array = boxes[rng.randi() % boxes.size()]
		var e := l.sites[i]
		if q[7] - q[6] < 30.0 or Vector2(e.x - q[1].x, e.z - q[1].z).length() > 1500.0:
			continue
		var dir := Vector3(q[1].x - e.x, 0, q[1].z - e.z).normalized()
		var f := over(q[1].x + dir.x * (q[4] + q[5] + 12.0), q[1].z + dir.z * (q[4] + q[5] + 12.0))
		f.y += 14.0
		if not sol.hidden(e, f, top, true) or march(e, f + Vector3(0, 10, 0)) != q[0] or march(e, f + Vector3(0, 10, 0), 0.0, q[0]) != -1:
			continue
		if march(f, f + Vector3(0, 12, 0), 6.0) != -1 or l.site_burn(i, f.x, f.z) - LaserNet.sight_top(top) > f.y or l._masked_line(e, f + Vector3(0, 5, 0), l._who_id[i], false, true):
			continue
		var perp := Vector3(-dir.z, 0, dir.x)
		for s in [35.0, -35.0, 50.0, -50.0, 70.0, -70.0]:
			var g: Vector3 = over(f.x, f.z) + perp * s + Vector3(0, 14.0, 0)
			if not sol.hidden(e, g, top, false) and march(e, g + Vector3(0, 10, 0)) == -1 and l.site_burn(i, g.x, g.z) - LaserNet.sight_top(top) < g.y:
				id = l._who_id[i]
				at = f
				by = q[0]
				side = g
				break
		if id >= 0:
			break
	if id < 0:
		ok("a place behind a building found", false)
		return
	only(id)
	var e0 := l.sites[l._who_id.find(id)]
	reset()
	still(p, at)
	var shots := l.shots_fired
	step(p, 12.0)
	ok("behind a building: LOS BLOCKED, no charge, no shot", l.shots_fired == shots and l.charge == 0.0 and l.level == 2 and l.alarm() == 3 and l.by_solid, "%.0f m off, building %d %.0f m tall, level %d alarm %d" % [e0.distance_to(at), by, pr.tree_solids[by].size.y, l.level, l.alarm()])
	var w: Wingman = null
	for q in Game.wing:
		if q is Wingman:
			w = q
	if w != null:
		var r := l.feet_at(at, 16.0, w.slot)
		var s0 := l.shooter_at(at, 16.0, int(r[4]), w.slot)
		var solid0 := l.by_solid
		var r1 := l.feet_at(side, 16.0, w.slot)
		var s1 := l.shooter_at(side, 16.0, int(r1[4]), w.slot)
		ok("the wing: held behind it, shot at beside it", s0 < 0 and solid0 and s1 >= 0, "%d %s, %d" % [s0, solid0, s1])
	# over the roof line
	reset()
	var hi := at
	while hi.y < at.y + 400.0 and sol.hidden(e0, hi, top, false):
		hi.y += 2.0
	hi.y += 6.0
	still(p, hi)
	var got := step(p, 14.0, func(): return l.shots_fired > shots)
	ok("over its roof line: fired at", got > 0.0, "feet %.0f m up, after %.2f s" % [hi.y - Terrain.height(hi.x, hi.z), got])
	# out beside it, back mid-charge
	l._ready_at[id] = -1.0
	reset()
	still(p, side)
	step(p, 12.0, func(): return l.charge > 0.5)
	var c1 := l.charge
	shots = l.shots_fired
	still(p, at)
	var off := step(p, 8.0, func(): return l.charge <= 0.0)
	ok("back behind it mid-charge: it runs off as behind a hill", c1 > 0.5 and off > 0.0 and l.shots_fired == shots and l.alarm() == 3, "%.2f, gone in %.2f s (a hill: %.2f)" % [c1, off, LaserNet.GRACE + c1 * l.charge_need(-1) / LaserNet.LOST_RATE])
	# at its corner, swaying 0.5 m: no flicker
	var changes := 0
	var was := -1
	var lo := 0.0
	var hi2 := 1.0
	for _k in 14:
		var m := (lo + hi2) * 0.5
		if sol.hidden(e0, at.lerp(side, m), top, false):
			lo = m
		else:
			hi2 = m
	reset()
	for k in 360:
		still(p, at.lerp(side, hi2) + (side - at).normalized() * 0.25 * sin(k * 0.2))
		l.update_player(p, 1.0 / 60.0)
		if was >= 0 and l.alarm() != was:
			changes += 1
		was = l.alarm()
	ok("swaying at its corner for 6 s: the alarm holds", changes <= 2, "%d changes" % changes)
	# the building down mid-charge
	l._ready_at[id] = -1.0
	reset()
	still(p, at)
	step(p, 2.0)
	var before := l.charge
	pr.break_prop(by, Vector3(1, 0, 0), 20.0)
	if not pr.is_broken(by):
		pr.broken[by] = 1  # (a big one comes apart in stages: all of it down)
	_boxes()
	shots = l.shots_fired
	got = step(p, 14.0, func(): return l.shots_fired > shots)
	ok("the building down: no cover any more", before == 0.0 and got > 0.0, "fired after %.2f s" % got)
	l._ready_at[id] = -1.0
	# up on roofs: its own building doesn't hide a TSF in the middle of it from a Laser-class far off
	var roofs := 0
	var hid := 0
	for q in boxes:
		if q[7] - q[6] < 15.0 or minf(q[4], q[5]) < 8.0 or roofs >= 300:
			continue
		var f := Vector3(q[1].x, pr._roof_y(q[0]), q[1].z)
		for e in [l.sites[0], l.sites[40], l.sites[80]]:
			var flat := Vector2(e.x - f.x, e.z - f.z).length()
			var clear := true
			for pt in sol.LaserTunnels.body(e, f, top):
				clear = clear and march(e, pt, 0.0, q[0]) == -1
			if clear and flat > 600.0 and (f.y - e.y) / flat < 0.12:
				roofs += 1
				hid += 1 if sol.hidden(e, f, top, false) else 0
	ok("on a roof: its own building hides nobody", roofs > 10 and hid == 0, "%d looks, %d hidden" % [roofs, hid])
	for c in sw.lasers:
		l._ready_at[c["id"]] = -1.0
	l._place()
	# ordnance: native and script agree, and none through a building
	l._ic_n = -1
	l._ic_par = true
	var hits := 0
	var thru := 0
	var spared := 0
	for k in 300:
		var pt := over(rng.randf_range(-900, 900), rng.randf_range(-900, 900)) + Vector3(0, rng.randf_range(15, 140), 0)
		var g := l._pick(pt, LaserNet.SHELL_REACH, LaserNet.IC_OPEN)
		LaserNet.BUILDINGS = false
		l._ic_par = false
		var g0 := l._pick(pt, LaserNet.SHELL_REACH, LaserNet.IC_OPEN)
		l._ic_par = true
		LaserNet.BUILDINGS = true
		spared += 1 if g0 >= 0 and g < 0 else 0
		if g >= 0:
			hits += 1
			var wp := LaserNet._where(sw, g)
			var e := Vector3(wp.x, Terrain.base_height(wp.x, wp.z) + LaserNet.EYE, wp.z)
			var m := march(e, pt - (pt - e).normalized() * 12.0)
			thru += 1 if m != -1 and march(e, pt - (pt - e).normalized() * 12.0, -0.3) != -1 else 0
	ok("ordnance: native and script the same, none through a building", l.ic_cmp[2] == 0 and thru == 0 and hits > 20, "%d compared, %d different; %d shot down, %d through a building, %d more let by than before" % [l.ic_cmp[0], l.ic_cmp[2], hits, thru, spared])
	l._ic_par = false


## THE SEAWALL: every line from the beach to a TSF behind the concrete.
func _wall() -> void:
	var s: SeawallSite = SeawallSite.current
	for broke in [false, true]:
		if broke:
			var mid := 0
			var bd := INF
			for i in s.seg_mid.size():
				if absf(s.seg_mid[i].x) < bd:
					bd = absf(s.seg_mid[i].x)
					mid = i
			s.seg_broken[mid] = 1
			s.breached.emit(mid, s.seg_mid[mid])
			print("LASERSOLID segment %d down" % mid)
		var tot := 0
		var hard := 0
		var leak0 := 0
		var leak1 := 0
		var shut := 0
		var through := 0
		var by_d := {}
		var worst := ""
		var cut_bad := 0
		var us := 0
		var tubes := 0
		for k in 3600:
			var e: Vector3 = l.sites[rng.randi() % l.sites.size()]
			var si := rng.randi() % s.seg_a.size()
			var u: float = [0.0, 1.0, rng.randf(), rng.randf()][k % 4]
			if broke and k % 2 == 0:
				si = clampi(s.seg_broken.find(1) + rng.randi_range(-1, 1), 0, s.seg_a.size() - 1)
			var m2: Vector2 = (s.seg_a[si] as Vector2).lerp(s.seg_b[si], u)
			if Vector2(e.x, e.z).distance_to(m2) > 3500.0:
				continue
			var back: float = [s._hw + 4.0, s._hw + 12.0, s._hw + 30.0, 80.0, 160.0, 320.0][rng.randi() % 6]
			var f2 := m2 - (s.seg_n[si] as Vector2) * back
			var f := over(f2.x, f2.y) + Vector3(0, [10.0, 20.0, 35.0, 50.0, 60.0, 75.0, 110.0][rng.randi() % 7], 0)
			if s.collide(f + Vector3(0, 5, 0), 0.5) != Vector3.ZERO:
				continue
			tot += 1
			var pts: PackedVector3Array = sol.LaserTunnels.body(e, f, 16.0)
			var stopped := 0
			for pt in pts:
				var o := _wall_march(s, e, pt)
				var t0 := Time.get_ticks_usec()
				var c := s.cut(e, pt) >= 0.0
				us += Time.get_ticks_usec() - t0
				stopped += 1 if o else 0
				if c != o and _wall_march(s, e, pt, 0.7 if c else -0.5) != c:
					cut_bad += 1
					if worst == "":
						worst = "%s -> %s cut %s" % [e, pt, c]
				if not o and not c and _tube_line(s, e, pt):
					tubes += 1
			var seen0 := l.ceiling_from(e, f.x, f.z, 1.0, false) - 16.0 < f.y  # (the terrain's rule alone, as it was)
			var hid: bool = sol.hidden(e, f, 16.0, false)
			if stopped == 5:
				hard += 1
				if seen0:
					leak0 += 1
					by_d[int(back)] = int(by_d.get(int(back), 0)) + 1
				if seen0 and not hid:
					leak1 += 1
			elif stopped == 0:
				through += 1
				if hid and not sol._props():
					shut += 1
		ok("the wall%s: none seen through concrete" % (", one segment down" if broke else ""), leak1 == 0 and cut_bad == 0,
			"%d TSFs, %d all behind concrete: %d of them seen before (metres behind the wall's line: %s), %d now; %d in the open; the cut against the wall's footprint: %d wrong %s, %.1f us; %d lines through a launch tube's or ramp's body" % [tot, hard, leak0, by_d, leak1, through, cut_bad, worst, us / maxf(tot * 5, 1), tubes])
		if broke:
			var i := s.seg_broken.find(1)
			var open := 0
			var seen := 0
			var shut2 := 0
			var hill := 0
			var keep: PackedFloat32Array = l._cover
			var bare: PackedFloat32Array = Terrain.heights.duplicate()
			for k in 300:
				var e: Vector3 = l.sites[rng.randi() % 12]
				var mid2: Vector2 = (s.seg_a[i] as Vector2).lerp(s.seg_b[i], 0.5)
				var f2 := mid2 + (mid2 - Vector2(e.x, e.z)).normalized() * rng.randf_range(60, 250)
				var f := over(f2.x, f2.y) + Vector3(0, rng.randf_range(12, 40), 0)
				var c := 0
				for pt in sol.LaserTunnels.body(e, f, 16.0):
					c += 0 if _wall_march(s, e, pt) else 1
				if c == 5:
					open += 1
					var over_it := l.ceiling_from(e, f.x, f.z, 1.0, false) - 16.0 < f.y
					l._cover = bare
					var bare_over := l.ceiling_from(e, f.x, f.z, 1.0, false) - 16.0 < f.y
					l._cover = keep
					seen += 1 if over_it else 0
					hill += 1 if not over_it and not bare_over else 0
					shut2 += 1 if not over_it and bare_over else 0
			ok("through the breach it sees", shut2 <= open * 0.1 and open > 20, "%d of %d clear lines; %d under the bare ground's own line or firing floor, %d shut by the wall's smear or woods" % [seen, open, hill, shut2])


func _wall_march(s: SeawallSite, a: Vector3, b: Vector3, grow := 0.0) -> bool:
	var n := ceili(a.distance_to(b))
	for j in n + 1:
		var p := a.lerp(b, float(j) / n)
		if p.y >= s._top + grow:
			continue
		var p2 := Vector2(p.x, p.z)
		var r: float = p2.distance_to(SeawallSite.ARC_C)
		if r < s._arc_lo - 60.0 or r > s._arc_hi + 60.0:
			continue
		for seg in s._grid.get(Vector2i(floori(p.x / SeawallSite.CELL), floori(p.z / SeawallSite.CELL)), []):
			if s.seg_broken[int(seg[2])] != 0:
				continue
			var ab: Vector2 = seg[1] - seg[0]
			var tu := (p2 - (seg[0] as Vector2)).dot(ab) / ab.length_squared()
			var gt := grow / ab.length()
			if tu >= -gt and tu <= 1.0 + gt and p2.distance_to(seg[0] + ab * tu) < s._hw + grow:
				return true
	return false


func _tube_line(s: SeawallSite, a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 2.0)
	for j in n:
		var p := a.lerp(b, float(j) / n)
		if s._tube_push(p, 0.1) != Vector3.ZERO or (not s.ramps.is_empty() and s._ramp_push(p, 0.1) != Vector3.ZERO):
			return true
	return false


## Who fires, with the buildings and without: every difference has to be a line the march finds stopped too.
func _diff() -> void:
	if SeawallSite.current != null:
		return  # (its concrete: _wall)
	var mid := Vector3.ZERO
	for e in l.sites:
		mid += e / l.sites.size()
	var n := 0
	var diff := 0
	var wrong := 0
	for k in 1500:
		var f := over(mid.x + rng.randf_range(-2500, 2500), mid.z + rng.randf_range(-2500, 2500)) + Vector3(0, rng.randf_range(11, 60), 0)
		var r := l.feet_burn(f.x, f.z, 16.0)
		if int(r[1]) < 0 or f.y <= float(r[0]):
			continue
		var got := []
		for on in [false, true]:
			LaserNet.BUILDINGS = on
			l._shoot_cache.clear()
			l._mask_cache.clear()
			l._solid_cache.clear()
			l._scan_from.clear()
			l._mask_budget = 999
			l._solid_left = 9999
			got.append(l.shooter_at(f, 16.0, int(r[1]), 5))
		n += 1
		if got[0] == got[1]:
			continue
		diff += 1
		for side in 2:
			if got[side] < 0:
				continue
			var stopped := 0
			var pts: PackedVector3Array = sol.LaserTunnels.body(l.sites[got[side]], f, 16.0)
			for pt in pts:
				stopped += 1 if march(l.sites[got[side]], pt) != -1 or HeavyLaser.hard_block(l.sites[got[side]], pt + (pt - l.sites[got[side]]).normalized() * HeavyLaser.LET_END) else 0
			# (the one it was: hidden, 3 of 5 or the chest; the one it is now: seen)
			var chest := march(l.sites[got[side]], pts[0]) != -1 or HeavyLaser.hard_block(l.sites[got[side]], pts[0] + (pts[0] - l.sites[got[side]]).normalized() * HeavyLaser.LET_END)
			if (side == 0) != (stopped >= 3 or chest):
				wrong += 1
	ok("who fires, buildings on and off: every difference a line a building stops", wrong == 0 and n > 100, "%d TSFs over the ceiling, %d fired at by another or by nobody, %d not explained" % [n, diff, wrong])


## Many Laser-class, most of them behind buildings from where the pilot stands: how soon the one that isn't is found, and is it kept?
func _steady() -> void:
	if SeawallSite.current != null:
		return
	for c in sw.lasers:
		l._ready_at[c["id"]] = -1.0
	l._place()
	var p: PilotMech = Game.player
	var places := 0
	var late := 0.0
	var drops := 0
	var drops0 := 0
	var never := 0
	var most := 0
	for k in 4000:
		if places >= 25:
			break
		var e: Vector3 = l.sites[rng.randi() % l.sites.size()]
		var f := over(rng.randf_range(-800, 800), rng.randf_range(-800, 800)) + Vector3(0, rng.randf_range(12, 30), 0)
		if march(f, f + Vector3(0, 14, 0), 6.0) != -1:
			continue
		var hid := 0
		var clear := 0
		for i in l.sites.size():
			if l.site_burn(i, f.x, f.z) - 16.0 < f.y:
				if sol.hidden(l.sites[i], f, 16.0, false):
					hid += 1
				elif not l._masked_line(l.sites[i], f + Vector3(0, 5, 0), l._who_id[i], false, true):
					clear += 1
		if clear == 0 or clear > 12 or hid < 6:
			continue
		places += 1
		most = maxi(most, hid)
		for on in [true, false]:
			LaserNet.BUILDINGS = on
			reset()
			l._scan_from.clear()
			still(p, f)
			var found := -1.0
			var was := false
			for t in 240:
				l._firing = false
				l._charge_t = 0.0
				l.update_player(p, 1.0 / 60.0)
				var has := l.level == 3
				if has and found < 0.0:
					found = t / 60.0
				if was and not has:
					if on:
						drops += 1
					else:
						drops0 += 1
				was = has
			if on:
				late = maxf(late, found)
				never += 1 if found < 0.0 else 0
		LaserNet.BUILDINGS = true
	ok("many behind buildings, a few not: found and kept", never == 0 and drops <= drops0 and late < 0.6, "%d places, up to %d hidden; found within %.2f s; lost again %d times (buildings off: %d)" % [places, most, late, drops, drops0])


## How much more is safe: fixed places round the pilot's start and the Laser-class, at a TSF's usual heights.
func _share() -> void:
	for c in sw.lasers:
		l._ready_at[c["id"]] = -1.0
	l._place()
	var mid := Vector3.ZERO
	for e in l.sites:
		mid += e / l.sites.size()
	var line := ""
	for up in [11.0, 20.0, 35.0, 60.0]:
		var r2 := RandomNumberGenerator.new()
		r2.seed = 77
		var n := 0
		var shot0 := 0
		var shot1 := 0
		for k in 400:
			var a := r2.randf() * TAU
			var d := 3000.0 * sqrt(r2.randf())
			var f := over(mid.x + cos(a) * d, mid.z + sin(a) * d) + Vector3(0, up, 0)
			if march(f, f + Vector3(0, 14, 0), 4.0) != -1 or (SeawallSite.current != null and SeawallSite.current.collide(f + Vector3(0, 5, 0), 3.0) != Vector3.ZERO):
				continue
			n += 1
			var was := false
			var now_ := false
			for i in l.sites.size():
				if l.site_burn(i, f.x, f.z) - 16.0 < f.y and f.y > Terrain.height(f.x, f.z) + LaserNet.floor_feet(16.0):
					was = true
					if not sol.hidden(l.sites[i], f, 16.0, false):
						now_ = true
						break
			shot0 += 1 if was else 0
			shot1 += 1 if now_ else 0
		line += "  %d m up: %.1f %% -> %.1f %% (of %d)" % [int(up), 100.0 * shot0 / n, 100.0 * shot1 / n, n]
	print("LASERSOLID share of places in some Laser-class's sight, before -> now:%s" % line)


func _cost() -> void:
	var p: PilotMech = Game.player
	p.phase = "mech"
	p.alive = true
	var full := [sw.lasers.size()] if sw.lasers.size() <= 40 else [8, sw.lasers.size()]
	var c0 := boxes[boxes.size() / 2][1] as Vector3 if not boxes.is_empty() else p.pos
	for many: int in full:
		for c in sw.lasers.size():
			l._ready_at[sw.lasers[c]["id"]] = -1.0 if c % maxi(sw.lasers.size() / many, 1) == 0 else 1.0e9
		for on in [false, true]:
			LaserNet.BUILDINGS = on
			reset()
			l._firing = false
			var sum := 0
			var worst := 0
			var looks: int = l.solid_looks
			var sus: int = l.solid_us
			var lns: int = sol.lines
			var worst_s := 0
			for k in 1200:
				var a := k * 0.004
				var f := over(c0.x + cos(a) * 260.0, c0.z + sin(a) * 260.0) + Vector3(0, 30.0 + 20.0 * sin(k * 0.01), 0)
				still(p, f)
				p.vel = Vector3(-sin(a), 0, cos(a)) * 62.0
				l._firing = false
				l._charge_t = minf(l._charge_t, 0.5)
				var s0: int = l.solid_us
				var t0 := Time.get_ticks_usec()
				l.update_player(p, 1.0 / 60.0)
				for s in 3:
					if (k + s * 5) % 15 == 0:
						var g := f + Vector3(40.0 * (s + 1), 0, 25.0)
						var r := l.feet_at(g, 16.0, 1 + s)
						if int(r[4]) >= 0 and g.y > float(r[3]):
							l.shooter_at(g, 16.0, int(r[4]), 1 + s)
				var us := Time.get_ticks_usec() - t0
				sum += us
				worst = maxi(worst, us)
				worst_s = maxi(worst_s, l.solid_us - s0)
			print("LASERSOLID cost, %d Laser-class, a pilot and three wingmen, buildings %s: %.3f ms a tick, worst %.2f ms; the buildings' part %.3f ms, worst %.2f ms, %.1f lines a tick (%.1f us each)" % [many, "on " if on else "off",
				sum / 1200000.0, worst / 1000.0, (l.solid_us - sus) / 1200000.0, worst_s / 1000.0, (sol.lines - lns) / 1200.0, float(l.solid_us - sus) / maxf(sol.lines - lns, 1)])
	for c in sw.lasers:
		l._ready_at[c["id"]] = -1.0
	l._ic_n = -1
	for on in [false, true]:
		LaserNet.BUILDINGS = on
		var r3 := RandomNumberGenerator.new()
		r3.seed = 3
		var t0 := Time.get_ticks_usec()
		for k in 40 * 25:
			l._pick(over(c0.x + r3.randf_range(-300, 300), c0.z + r3.randf_range(-300, 300)) + Vector3(0, r3.randf_range(20, 500), 0), LaserNet.SHELL_REACH, LaserNet.IC_OPEN)
		print("LASERSOLID cost, a 40-shell barrage's look, buildings %s: %.3f ms" % ["on " if on else "off", (Time.get_ticks_usec() - t0) / 25000.0])
