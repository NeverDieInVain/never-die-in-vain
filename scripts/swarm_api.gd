extends "res://scripts/swarm_core.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 7: queries other systems call (near, nearest, destroyer_*, lasers_alive) and the story API (story_bring, move_formation, revive, prey)
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.



## The formation's dust bands follow it over the ground (only when it has moved).
const DUST_RELAY := 2.0


func _dust_follow(b: Dictionary) -> void:
	var mi = b.get("dust_mi")
	if mi == null or not is_instance_valid(mi) or (mi as Node).is_queued_for_deletion():
		return
	var mm: MultiMesh = (mi as MultiMeshInstance3D).multimesh
	var d: PackedFloat32Array = b["dust"]
	var bp: Vector3 = b["pos"]
	for i in mm.instance_count:
		var o := i * DUST_STRIDE
		var lx: float = d[o]
		var lz: float = d[o + 1]
		if Terrain.sea_level > Terrain.NO_SEA and Terrain.water_depth(bp.x + lx, bp.z + lz) > 0.5:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))  # (no dust out of the sea)
			continue
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(d[o + 3], d[o + 4], 1.0)),
			Vector3(lx, Terrain.height(bp.x + lx, bp.z + lz) + d[o + 2], lz)))


func _laser_reset(c: Dictionary) -> void:
	c.erase("lfs")
	c.erase("lfu")
	c.erase("lre")
	c.erase("lrt")
	c.erase("lcd")


## Living BETA within radius of a point (not the Laser-class): broken off or still in their formation's
## mass alike: [count, of them Destroyers]. (Rare: the after-action's snapshot. Formations well clear
## are skipped by their extent.)
func near_all(point: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0])
	var r2 := radius * radius
	for c in _active:
		var p: Vector3 = _pos[c["id"]]
		if (_alive[c["id"]] != 0) and KIND_OF[_ki[c["id"]]] != "laser" and (p.x - point.x) * (p.x - point.x) + (p.z - point.z) * (p.z - point.z) < r2:
			out[0] += 1
			out[1] += 1 if KIND_OF[_ki[c["id"]]] == "destroyer" else 0
	for b in blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(bp.x - point.x) > radius + (b["ext"] as Vector2).x or absf(bp.z - point.z) > radius + (b["ext"] as Vector2).y:
			continue
		for c in b["creatures"]:
			if (_det[c["id"]] != 0) or not (_alive[c["id"]] != 0) or KIND_OF[_ki[c["id"]]] == "laser":
				continue
			var off: Vector3 = _off[c["id"]]
			var x := bp.x + off.x - point.x
			var z := bp.z + off.z - point.z
			if x * x + z * z < r2:
				out[0] += 1
				out[1] += 1 if KIND_OF[_ki[c["id"]]] == "destroyer" else 0
	return out


## How many living BETA (not the Laser-class) stand in each `cell` m square within radius of a point: {Vector2i(floor(x / cell),
## floor(z / cell)): n}, one pass over them all. (Rare: where the orbital divers' pods come down, OrbitalDivers._pick_lz.)
func density_grid(point: Vector3, radius: float, cell: float) -> Dictionary:
	var out := {}
	for c in _active:
		var id: int = c["id"]
		if _alive[id] == 0 or KIND_OF[_ki[id]] == "laser":
			continue
		var p: Vector3 = _pos[id]
		if absf(p.x - point.x) < radius and absf(p.z - point.z) < radius:
			var g := Vector2i(floori(p.x / cell), floori(p.z / cell))
			out[g] = int(out.get(g, 0)) + 1
	for b in blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(bp.x - point.x) > radius + (b["ext"] as Vector2).x or absf(bp.z - point.z) > radius + (b["ext"] as Vector2).y:
			continue
		for c in b["creatures"]:
			var id: int = c["id"]
			if _det[id] != 0 or _alive[id] == 0 or KIND_OF[_ki[id]] == "laser":
				continue
			var off: Vector3 = _off[id]
			var x := bp.x + off.x
			var z := bp.z + off.z
			if absf(x - point.x) < radius and absf(z - point.z) < radius:
				var g := Vector2i(floori(x / cell), floori(z / cell))
				out[g] = int(out.get(g, 0)) + 1
	return out


func nearest_active(point: Vector3, radius: float) -> Dictionary:
	var best := {}
	var bd := radius
	for c in _active:
		if not (_alive[c["id"]] != 0):
			continue
		var d := _pos[c["id"]].distance_to(point)
		if d < bd:
			bd = d
			best = c
	return best


## The nearest living one of a formation's mass within `radius` of a point on the ground, or {} (the mass's own cells:
## _mass_index). Rare: a missile whose target died on its way (ProjectilePass).
func nearest_held(point: Vector3, radius: float) -> Dictionary:
	var best := {}
	var bd := radius * radius
	for b in blobs:
		if b.get("asleep", false) or b.get("hidden", false):
			continue
		var bp: Vector3 = b["pos"]
		var lx := point.x - bp.x
		var lz := point.z - bp.z
		if lx * lx + lz * lz > (float(b["er"]) + radius) * (float(b["er"]) + radius):
			continue
		var ix := _mass_index(b)
		for gx in range(floori((lx - radius) / MASS_CELL), floori((lx + radius) / MASS_CELL) + 1):
			for gz in range(floori((lz - radius) / MASS_CELL), floori((lz + radius) / MASS_CELL) + 1):
				var a = ix.get(Vector2i(gx, gz))
				if a == null:
					continue
				for c: Dictionary in a:
					var id: int = c["id"]
					if _alive[id] == 0 or _det[id] != 0:
						continue
					var d := (_off[id].x - lx) * (_off[id].x - lx) + (_off[id].z - lz) * (_off[id].z - lz)
					if d < bd:
						bd = d
						best = c
	return best


## Host: a missile's burst on the ones lying dormant (splash_hit and mass_strike have the broken-off and the mass: a dormant one,
## 1 km and more from everyone, is in neither, and a missile can lock on it: MissileSeek).
func dormant_burst(at: Vector3, radius: float, dmg: float, by := 0) -> void:
	if not authority or _dormant.is_empty():
		return
	var was := hit_cause
	hit_cause = CAUSE_BLAST
	var r2 := radius * radius
	for i in range(_dormant.size() - 1, -1, -1):
		var c: Dictionary = _dormant[i]
		var id: int = c["id"]
		if _alive[id] != 0 and _pos[id].distance_squared_to(at) < r2:
			hit(c, dmg, _blast_dir(c, at), by, at)
	hit_cause = was


## Host: a formation's dormant ones back into its mass where they stand (THE PUT-BACK): they roll on with it (WaveDirector._regather).
func dormant_home(b: Dictionary) -> int:
	var n := 0
	for i in range(_dormant.size() - 1, -1, -1):
		var c: Dictionary = _dormant[i]
		var id: int = c["id"]
		if _alive[id] == 0 or not is_same(blobs[_bl[id]], b):
			continue
		_dormant.remove_at(i)
		_put_back(c)
		n += 1
	return n


func lasers_alive() -> int:
	var n := 0
	for c in lasers:
		if (_alive[c["id"]] != 0):
			n += 1
	return n


## Distance from a world point to the nearest formation's edge (negative = inside one).
func nearest(p: Vector3) -> Array:
	var best := INF
	var who := -1
	for i in blobs.size():
		var b: Dictionary = blobs[i]
		if b.get("asleep", false):
			continue
		var d := Vector2(p.x - b["pos"].x, p.z - b["pos"].z)
		var e := Vector2(d.x / float(b["rx"]), d.y / float(b["rz"])).length()
		var dist := (e - 1.0) * minf(float(b["rx"]), float(b["rz"]))
		if dist < best:
			best = dist
			who = i
	return [best, who]


## Nearest living Destroyer ahead along a direction within `ahead` metres (warnings, AI hops).
func destroyer_ahead(p: Vector3, dir: Vector3, ahead: float, any_hit := false) -> float:
	var best := INF
	for b: Dictionary in blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if Vector2(p.x - bp.x, p.z - bp.z).length() > ahead + float(b["er"]):
			continue
		for c: Dictionary in b.get("dest", b["creatures"]):  # (the formation's Destroyer-class: 'dest', made with it; perf audit 2026-10-19)
			var id: int = c["id"]
			if _ki[id] != K_DESTROYER or _alive[id] == 0:
				continue
			var w: Vector3 = _pos[id] if _det[id] != 0 else bp + _off[id]
			var d := Vector3(w.x - p.x, 0.0, w.z - p.z)
			var along := d.dot(dir)
			if along > 0.0 and along < ahead and (d - dir * along).length() < 40.0:
				if any_hit:  # the wing only needs to know whether to hop
					return along
				best = minf(best, along)
	return best


## Is a Destroyer charging down on p (from any side, whichever way p is moving): p in its
## path, under `horizon` seconds out at its speed? (Host: the AI pilots hop it.)
func destroyer_charging(p: Vector3, horizon := 3.5) -> bool:
	for c: Dictionary in _dact:
		var id: int = c["id"]
		var v := _v[id]
		if _alive[id] == 0 or v < D_TRAMPLE_V:
			continue
		var cp := _pos[id]
		var heading := _yaw[id]
		var cf := Vector3(-sin(heading), 0, -cos(heading))
		var d := Vector3(p.x - cp.x, 0.0, p.z - cp.z)
		var at := d.dot(cf)
		if at > -6.0 and at < v * horizon + 30.0 and (d - cf * at).length() < float(KINDS["destroyer"]["r"]) + 14.0:
			if not DSlope.blocked(cp, p):  # (a slope it can't charge up between them)
				return true
	return false


## THE CHARGE WARNING's read (the Developer 2026-11-27: "fix the destroyer warning": there was none, only its 0.7 s
## wind-up and its footfalls): the Destroyer-class that will be on p soonest, by destroyer_charging's own lane (its
## body's radius + 14 m either side of its line, p not yet 6 m behind its nose) and `horizon` seconds:
##   - one charging (D_TRAMPLE_V and up), as destroyer_charging: p under v x horizon + 30 m ahead of it;
##   - one winding up at p ("dwu": head down, digging in, p in the lane it is about to launch down), or just launched
##     and still under D_TRAMPLE_V but gathering speed ("dwl", "dac"): the same reach, its speed counted at 15 m/s
##     (destroyer_lanes' rule: about 82 m at 3.5 s).
## tti: the wind-up's rest and its run at its own acceleration (_d_reach_t), not just distance over speed.
## One walking by, standing, or charging down a lane p isn't in: not it. {} none; else {id, pos, tti (s to contact),
## dist (m, flat), wind (bool: still winding up), v, n (how many are on p in all)}. The HUD's DESTROYER CHARGE warning
## (Hud._d_warn_tick) and the bug note's readout (BugNote._t_lasers) read this; the AI pilots keep destroyer_charging.
## A co-op guest: the same read of its puppets (_dpup), their speed from how the host's snapshots move them ("pvs", which trails a
## charge by about 1/3 s: its gain over that added).
func destroyer_charge_on(p: Vector3, horizon := 3.5) -> Dictionary:
	var best := {}
	var bt := INF
	var bv := 0.0
	var n := 0
	var lane := float(KINDS["destroyer"]["r"]) + 14.0
	for c in (_dact if authority else _dpup):
		if not (_alive[c["id"]] != 0):
			continue
		var v: float = _v[c["id"]] if authority else maxf(float(c.get("pvs", 0.0)) + float(c.get("dac", 0.0)) / 3.0, 0.0)
		var wind: bool = ((_fx[c["id"]] & X_DWU) != 0)
		if v < D_TRAMPLE_V and not wind and not (((_fx[c["id"]] & X_DWL) != 0) and v >= D_WIND_V and float(c.get("dac", 0.0)) > 2.0):
			continue  # (under the trample's speed: only one winding up, or one gathering speed ("dac", _d_gait's: not one keeping a herd's pace)
		var cp: Vector3 = _pos[c["id"]]
		var cf := Vector3(-sin(float(_yaw[c["id"]])), 0, -cos(float(_yaw[c["id"]])))
		var d := Vector3(p.x - cp.x, 0.0, p.z - cp.z)
		var at := d.dot(cf)
		if at <= -6.0 or (d - cf * at).length() >= lane:
			continue
		if at >= (v if v >= D_TRAMPLE_V else maxf(v, 15.0)) * horizon + 30.0:
			continue  # (destroyer_charging's reach; one not yet at the trample's speed counted at 15 m/s, as destroyer_lanes)
		if DSlope.blocked(cp, p):
			continue  # (a slope it can't charge up between them)
		var tti := (float(_dwu[c["id"]]) if wind else 0.0) + _d_reach_t(v, _d_top(int(c["id"])), maxf(at, 0.0))  # (its wind-up's rest and its run, still gathering speed)
		n += 1
		if tti < bt:
			bt = tti
			best = c
			bv = v
	if best.is_empty():
		return {}
	var bp: Vector3 = _pos[best["id"]]
	return {"id": int(best["id"]), "pos": bp, "tti": bt, "dist": Vector2(p.x - bp.x, p.z - bp.z).length(), "wind": ((_fx[best["id"]] & X_DWU) != 0),
		"v": bv, "n": n}


## The Destroyer-class charges p stands in the lane of (the AI pilots' read of a stream: Wingman._dz_read):
## each one moving (over 3 m/s: one wheeling round at a crawl still knocks a TSF down) whose line passes within `lane` m of p, p ahead of it (or
## not yet clear of its body) and under `see` s out at its speed (counted at 15 m/s at least: one
## still getting going is soon up to that). Each: {id, pos, fwd (flat unit), v, along (m ahead
## of it), off (flat: from its line out to p), tti (s to contact)}.
func destroyer_lanes(p: Vector3, see: float, lane: float) -> Array:
	var out := []
	for c in _dact:
		var v := _v[c["id"]]
		if not (_alive[c["id"]] != 0) or v < 3.0:
			continue
		var cp: Vector3 = _pos[c["id"]]
		var cf := Vector3(-sin(float(_yaw[c["id"]])), 0, -cos(float(_yaw[c["id"]])))
		var d := Vector3(p.x - cp.x, 0.0, p.z - cp.z)
		var at := d.dot(cf)
		var ve := maxf(v, 15.0)
		if at < -12.0 or at > ve * see + 30.0:
			continue
		var off := d - cf * at
		if off.length() > lane:
			# (close in and swinging round onto p, the slower it goes the faster it turns: its line
			# isn't on p yet, but it soon will be)
			var dl := d.length()
			if dl > 70.0 or at < dl * 0.7:
				continue
			off = off.normalized() * minf(off.length(), lane * 0.5)
		if at > 0.0 and DSlope.blocked(cp, p):
			continue  # (a slope it can't charge up between them)
		var tti := maxf(at, 0.0) / ve
		var top := _d_top(int(c["id"]))
		if v < top - 0.5 and not _d_old:
			tti = minf(tti, _d_reach_t(v, top, maxf(at, 0.0)))  # (still getting going: it'll be on p sooner than its speed says)
		out.append({"id": int(c["id"]), "pos": cp, "fwd": cf, "v": v, "along": at, "off": off, "tti": tti})
	return out


## Any Destroyer-class on the move (over 3 m/s) within r m of p (flat)? (A tough story pilot lying
## under a herd that's wheeling round on it stays down: Wingman._update_downed.)
func destroyer_moving_near(p: Vector3, r: float) -> bool:
	return not destroyer_moving_nearest(p, r).is_empty()


## The nearest Destroyer-class on the move (over 3 m/s) within r m of p (flat); {} if none.
func destroyer_moving_nearest(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for c in _dact:
		if not (_alive[c["id"]] != 0) or _v[c["id"]] <= 3.0:
			continue
		var d := Vector2(p.x - _pos[c["id"]].x, p.z - _pos[c["id"]].z).length()
		if d < bd:
			bd = d
			best = c
	return best


## The charging Destroyer's way out for p (destroyer_charging's test): the flat unit direction off its
## path, to the side p already stands (ZERO: none charging at p).
func destroyer_escape(p: Vector3, horizon := 3.5) -> Vector3:
	for c in _dact:
		var v := _v[c["id"]]
		if not (_alive[c["id"]] != 0) or v < D_TRAMPLE_V:
			continue
		var cp: Vector3 = _pos[c["id"]]
		var cf := Vector3(-sin(float(_yaw[c["id"]])), 0, -cos(float(_yaw[c["id"]])))
		var d := Vector3(p.x - cp.x, 0.0, p.z - cp.z)
		var at := d.dot(cf)
		var off := d - cf * at
		if at > -6.0 and at < v * horizon + 30.0 and off.length() < float(KINDS["destroyer"]["r"]) + 14.0 and not DSlope.blocked(cp, p):
			var side := Vector3(-cf.z, 0, cf.x)
			return side if off.dot(side) >= 0.0 else -side
	return Vector3.ZERO


## Story missions (host): a living creature of `kind` from an awake formation, the one nearest
## `at`, put there as an active individual facing `face` (a scripted kill needs its killer on
## the spot). {} if there's none.
func story_bring(kind: String, at: Vector3, face: Vector3, skip: Array = []) -> Dictionary:
	var best := {}
	var bd := INF
	# (by the packed kind and formation of each id first: a scripted kill brings up to eight at
	# once, and walking every creature's dictionary for each cost ~1.4 ms a call)
	var ki: int = KIND_I.get(kind, -1)
	var awake := PackedByteArray()
	awake.resize(blobs.size())
	for i in blobs.size():
		awake[i] = 0 if blobs[i].get("asleep", false) else 1
	for id in mini(creatures.size(), _ki.size()):
		if _ki[id] != ki or awake[_bl[id]] == 0 or (_fl[id] & (F_LATCHED | F_SWING)) != 0:
			continue
		var c: Dictionary = creatures[id]
		if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or (not skip.is_empty() and skip.has(id)):  # (skip: ids already brought for this)
			continue
		var d := bpos(c).distance_to(at)
		if int(_cl[c["id"]]) != 0:
			d += 1.0e5  # (a Grappler-class with its claws: one with a claw shot off only if there's no other)
		if d < bd:
			bd = d
			best = c
	if best.is_empty():
		return best
	var c := best
	if not bdet(c):
		set_bdet(c, true)
		_active.append(c)
		blobs[bblob(c)]["pinned"].append(c)
	elif _dormant.has(c):
		_dormant.erase(c)
		_active.append(c)
	elif not _active.has(c):
		_active.append(c)
	set_bpos(c, Vector3(at.x, Terrain.height(at.x, at.z), at.z))
	if face.length() > 0.01:
		set_byaw(c, atan2(-face.x, -face.z))
	_nd[int(c["id"])] = 0.0
	_place(c)
	return c


## --dgoal-check, once a second: of the Destroyer-class broken off within D_VANGUARD_R of a human pilot, how many are
## after a human (a claim on one, or the vanguard's goal on one: within D_PILOT_SPREAD's reach of it). The old rule
## (the nearest of the pilots and the line) sent nearly every one at the player; the general attack, a few.
func _dg_sample() -> void:
	_dg_t = _herd_t + 1.0
	if humans.is_empty():
		return
	var hs := {}  # the humans' target slots
	for j in _tn:
		if _tpil[j] == 0:
			continue
		var tp: Vector3 = _tobj[j].sim_pos
		for q in humans:
			if absf(q.x - tp.x) < 3.0 and absf(q.z - tp.z) < 3.0:
				hs[_tslot[j]] = true
	var lim := (D_PILOT_SPREAD.y + 20.0) * (D_PILOT_SPREAD.y + 20.0)
	for c in _dact:
		if not balive(c):
			continue
		var cp: Vector3 = bpos(c)
		var near := false
		var after := hs.has(_atk[int(c["id"])] - 1)
		var lp = (_lpv[c["id"]] if (_fx[c["id"]] & X_LP) != 0 else null)
		for q in humans:
			if (q.x - cp.x) * (q.x - cp.x) + (q.z - cp.z) * (q.z - cp.z) < D_VANGUARD_R * D_VANGUARD_R:
				near = true
			if lp != null and ((lp as Vector2).x - q.x) * ((lp as Vector2).x - q.x) + ((lp as Vector2).y - q.z) * ((lp as Vector2).y - q.z) < lim:
				after = true
		if near:
			_dg_s[0] += 1
			if after:
				_dg_s[1] += 1


func clear_spot(b: Dictionary, at: Vector3, away: Vector3) -> Vector3:
	if not authority or humans.is_empty() or _pop_off:
		return at
	var need := POP_CLEAR + minf(float(b["rx"]), float(b["rz"]))
	if _human_d(at) >= need:
		return at
	var dir := Vector3(away.x, 0.0, away.z)
	if dir.length() < 0.01:
		# (no way given: straight away from the nearest human)
		var nd := INF
		for q in humans:
			var dd := Vector2(at.x - q.x, at.z - q.z).length()
			if dd < nd:
				nd = dd
				dir = Vector3(at.x - q.x, 0.0, at.z - q.z)
		if dir.length() < 0.01:
			dir = Vector3(0, 0, -1)
	dir = dir.normalized()
	var p := at
	for k in POP_STEPS:
		p = at + dir * POP_STEP * (k + 1)
		if not Terrain.in_bounds(p.x, p.z):
			p = at + dir * POP_STEP * k
			break
		if _human_d(p) >= need:
			break
	pop_moved += 1
	LogBatch.out("SWARM POP-IN formation %d: put %.0f m further out (%.0f m from the nearest human, wanted %.0f)" % [blobs.find(b), at.distance_to(p), _human_d(p), need])
	return Vector3(p.x, Terrain.height(p.x, p.z), p.z)


## Story missions: roll a formation's mass to `to` (x, z) now. Only the living mass moves with
## it: the ones that broke off (hunting, or dead where they fell) are put back where they are.
func move_formation(b: Dictionary, to: Vector3) -> void:
	var mq := Hitch.ts()  # (--cpuprof: swarm.mf.* its parts)
	if SeawallSite.current != null:
		to = SeawallSite.current.formation_stop(b, to)  # (THE SEAWALL: a formation's mass stops at a standing segment)
	elif _spire != null:
		to = _spire.round(b, to)  # (a Hive's spire: its mass goes round it)
	mq = Hitch.lap2("swarm.mf.stop", mq)
	var bp := Vector3(to.x, Terrain.height(to.x, to.z), to.z)
	var was: Vector3 = b["pos"]
	var mv2 := (bp.x - was.x) * (bp.x - was.x) + (bp.z - was.z) * (bp.z - was.z)
	if mv2 < 0.0025 and absf(bp.y - was.y) < 0.05:
		return  # (not moved: THE SEAWALL's masses held at the wall's face were re-pinned, dusted and turned every tick for nothing, ~0.12 ms a formation; perf audit 2026-11-04)
	if mv2 > LURCH_M * LURCH_M and mv2 < FACE_JUMP * FACE_JUMP and near_human(bp, ROLL_NEAR):
		lurch_near += 1  # (a mass in a human's sight moved in one big step: a throttled roll)
		if lurch_log:
			LogBatch.out("LURCH formation %d moved %.1f m in one step %.0f m from a human" % [blobs.find(b), sqrt(mv2), _human_d(bp)])
	if mv2 >= FACE_JUMP * FACE_JUMP and not b.get("asleep", false):
		_pop_note(b, bp)  # (a drawn mass put down somewhere else in one step: it appears there)
	b["pos"] = bp
	b["at"] = bp
	(b["node"] as Node3D).position = Vector3(bp.x, 0.0, bp.z)
	# (the dust rides the node; only its height on the ground is laid again, once the mass has gone DUST_RELAY m: every roll
	# step laid every puff, 0.13 ms a frame in THE SEAWALL's hold, perf 2026-11-22)
	var da = b.get("dust_at")
	if da == null or Vector2((da as Vector3).x - bp.x, (da as Vector3).z - bp.z).length_squared() > DUST_RELAY * DUST_RELAY:
		b["dust_at"] = bp
		_dust_follow(b)
	mq = Hitch.lap2("swarm.mf.dust", mq)
	_face_travel(b)
	mq = Hitch.lap2("swarm.mf.face", mq)
	_repin(b)
	Hitch.lap_s("swarm.mf.repin", mq)
func _face_travel(b: Dictionary) -> void:
	var bp: Vector3 = b["pos"]
	var a = b.get("hd_at")
	if a == null:
		b["hd_at"] = bp
		return
	var dx := bp.x - (a as Vector3).x
	var dz := bp.z - (a as Vector3).z
	var d2 := dx * dx + dz * dz
	if d2 < FACE_STEP * FACE_STEP:
		return
	b["hd_at"] = bp
	if d2 > FACE_JUMP * FACE_JUMP:
		return
	var hd := atan2(-dx, -dz)
	if absf(angle_difference(float(b.get("hd", PI)), hd)) >= FACE_TURN:
		_face_mass(b, hd)
	elif b.has("odd"):
		var odd: Dictionary = b["odd"]  # (put back facing another way while the herd stood: THE PUT-BACK)
		b.erase("odd")
		for c: Dictionary in odd.values():
			_face_one(c, float(b.get("hd", PI)))


## Turn the formation's mass to face `hd` (yaw): everyone still in it, as drawn (near, far and
## whole-formation meshes) and as hit (its yaw: claws, abdomen, crest).
func _face_mass(b: Dictionary, hd: float) -> void:
	b["hd"] = hd
	b.erase("odd")
	for c: Dictionary in b["creatures"]:
		_face_one(c, hd)


func _face_one(c: Dictionary, hd: float) -> void:
	if bdet(c) or not balive(c) or bkind(c) == "laser" or (_fl[int(c["id"])] & F_SWING):
		return
	var y := hd + float(c.get("yj", 0.0))
	set_byaw(c, y)
	var t := Transform3D(Basis(Vector3.UP, y), boff(c))
	var i: int = _idx[c["id"]]
	(_mmv[c["id"]] as MultiMesh).set_instance_transform(i, t)
	_xfm[int(c["id"])] = t
	(_ffv[c["id"]] as MultiMesh).set_instance_transform(_fi[c["id"]], t)


## Story missions: an endless tide. A spent formation's dead (and stragglers) are taken back into
## its mass, whole again, for the story to roll it in once more (recycled, never grown: the
## count stays what the mission made). Returns how many came back. With keep_r: the dead and the
## hunters within keep_r of keep_at (in sight of the player) are left where they are.
## (the Developer's playtest 2026-11-28 #11/#12, "another cleanup suddenly", "again tanks just vanished": a recycled wave's
## relaunch took back every one of its dead, the whole field of them at the wall round the player gone in one frame. With
## keep_human_r its corpses in sight (corpse_seen) stay where they lie too; buried ones always come back. Since the playtest's
## "seem to have run out of beta" (nearly every corpse at THE SEAWALL is in sight, so the waves came back emptier each time), a
## corpse in sight leaves a copy of itself lying there (_leave_corpse) and its creature comes back all the same)
func story_revive(b: Dictionary, keep_at := Vector3.ZERO, keep_r := 0.0, keep_human_r := 0.0, max_n := -1) -> int:
	var n := 0
	var view := seen_view() if keep_human_r > 0.0 else []
	for c in b["creatures"]:
		if ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or bkind(c) == "laser":
			continue
		if balive(c) and not bdet(c):
			continue
		if keep_r > 0.0 and Vector2(bpos(c).x - keep_at.x, bpos(c).z - keep_at.z).length() < keep_r:
			continue
		if keep_human_r > 0.0 and balive(c) and near_human(bpos(c), keep_human_r):
			continue  # (a living hunter in someone's sight stays at its fight: it never vanishes back to its mass)
		if keep_human_r > 0.0 and not balive(c) and not c.get("buried", false) and corpse_seen(bpos(c), view):
			_leave_corpse(c)  # (in sight: its body stays lying there, a left corpse, while the creature goes back: swarm_state's THE LEFT CORPSES)
		_revive_one(c, b)
		n += 1
		if max_n > 0 and n >= max_n:
			break  # (max_n: a few a tick, WaveDirector._revive_sent: a whole 286 at once was a 6 ms tick, perf pass 2026-12-05)
	b["pinned"] = (b["pinned"] as Array).filter(func(c): return bdet(c) or not balive(c))
	_revive_send()
	return n


## A GAME OPERATION's Laser-class group that comes again (scripts/op_strains.gd, the players' Discord 2026-12-21): its dead
## Laser-class whole again at their places in the formation. story_revive leaves the Laser-class out (a story's are killed
## for good); this is the one way back for them. A body in someone's sight stays lying there (a left corpse) as story_revive's
## do. Host; a guest on its word ("brv", remote_revive). Returns how many.
func revive_lasers(b: Dictionary, keep_human_r := 0.0) -> int:
	var n := 0
	var view := seen_view() if keep_human_r > 0.0 else []
	for c in b["creatures"]:
		if bkind(c) != "laser" or balive(c):
			continue
		if keep_human_r > 0.0 and not c.get("buried", false) and corpse_seen(bpos(c), view):
			_leave_corpse(c)
		_revive_one(c, b)
		n += 1
	b["pinned"] = (b["pinned"] as Array).filter(func(c): return bdet(c) or not balive(c))
	_revive_send()
	return n


## Debug scenes' "waves": up to max_n of the formation's dead taken back into its mass, whole: only the buried (out of
## sight already) and those lying past min_d from far_from (a stowed reserve, far out), the buried first, then the
## farthest. Returns how many came back.
## leave: a body in sight stays lying there (a left corpse), as story_revive's do (the MISSION BUILDER's endless waves, the Developer 2026-12-26: "a dead beta wave got tided up very suddenly").
func story_revive_n(b: Dictionary, max_n: int, far_from: Vector3, min_d := 0.0, leave := false) -> int:
	var cand := []
	var view := seen_view() if leave else []
	for c in b["creatures"]:
		if balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or bkind(c) == "laser":
			continue
		var d := Vector2(bpos(c).x - far_from.x, bpos(c).z - far_from.z).length()
		if d < min_d and not c.get("buried", false):
			continue
		cand.append([d + (1.0e6 if c.get("buried", false) else 0.0), c])
	cand.sort_custom(func(x, y): return x[0] > y[0])
	var n := 0
	for e in cand:
		if n >= max_n:
			break
		if leave:
			leave_seen(e[1], view)
		_revive_one(e[1], b)
		n += 1
	if n > 0:
		b["pinned"] = (b["pinned"] as Array).filter(func(c): return bdet(c) or not balive(c))
	_revive_send()
	return n


## A dead one about to come back: its body stays lying there if anyone can see it (view: seen_view()). One still dying on its
## live mesh (a Destroyer-class takes 40 s) lies down as its corpse now, as _settle_list has it.
func leave_seen(c: Dictionary, view: Array) -> void:
	if c.get("buried", false) or not corpse_seen(bpos(c), view):
		return
	if c.has("mvd"):
		if bpos(c).y > Terrain.height(bpos(c).x, bpos(c).z) + 5.0:
			return  # (shot out of the air, not down yet)
		var data := _cdm[int(c["id"])]
		c["mv"] = int(c["mvd"])
		c.erase("mvd")
		_dead_bucket(c)
		_place(c)
		(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
		_cdm[int(c["id"])] = data
	_leave_corpse(c)


## Debug scenes' "charge": the living still in the formation's mass within r of at (r <= 0: all of them) broken off
## where they stand, active individuals, to find their own prey (the nearest: the scene's A-10s when the player isn't
## prey). Past the swarm's broken-off cap, as story_bring is. Returns how many.
func story_charge(b: Dictionary, at := Vector3.ZERO, r := 0.0) -> int:
	var n := 0
	var bp: Vector3 = b["pos"]
	for c in b["creatures"]:
		if not balive(c) or bdet(c) or ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or bkind(c) == "laser":
			continue
		if r > 0.0:
			var off: Vector3 = boff(c)
			if Vector2(bp.x + off.x - at.x, bp.z + off.z - at.z).length() > r:
				continue
		set_bdet(c, true)
		_active.append(c)
		b["pinned"].append(c)
		_nd[int(c["id"])] = 0.0
		_place(c)
		n += 1
	return n


## One creature of a formation's mass (or the zoom's promoted, or a straggler let go) out on its own legs where it
## stands, for the story to send (Story._creep_send). False when it can't be (dead, on a hull, mid-swing, a Laser-class).
func story_loose(c: Dictionary) -> bool:
	if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0) or c.has("swing") or ((_fx[c["id"]] & X_INERT) != 0) or bkind(c) == "laser":
		return false
	var fb: Dictionary = blobs[bblob(c)]
	if fb.get("asleep", false) or fb.get("lurk", false) or not (fb["node"] as Node3D).visible:
		return false  # (asleep formations are hidden from the start, so one let out fought undrawn: the Developer 2026-11-28, "invisible grappler", "we are all being haunted by grapplers")
	if not bdet(c):
		var b: Dictionary = blobs[bblob(c)]
		var bp: Vector3 = b["pos"]
		var off: Vector3 = boff(c)
		set_bdet(c, true)
		set_bpos(c, Vector3(bp.x + off.x, Terrain.height(bp.x + off.x, bp.z + off.z), bp.z + off.z))  # (as _activate: on the ground where it stands)
		_glide_reset(int(c["id"]))
		_active.append(c)
		b["pinned"].append(c)
		_nd[int(c["id"])] = 0.0
		_place(c)
	elif _dormant.has(c):
		_dormant.erase(c)
		_active.append(c)
	elif not _active.has(c):
		_active.append(c)
	return true


## Debug scenes' "waves": a reserve formation stowed: every one of it dead where it stands, quietly (no kill signal, so
## no kill counts or death sounds; no gore), for story_revive_n to bring back as a wave. Returns how many.
func story_stow(b: Dictionary) -> int:
	var conns := killed.get_connections()
	for k in conns:
		killed.disconnect(k["callable"])
	var g = Game.gore
	Game.gore = null
	var n := 0
	for c in b["creatures"]:
		if balive(c):
			_die(c, true)
			n += 1
	Game.gore = g
	for k in conns:
		killed.connect(k["callable"], k["flags"])
	return n


## A BETA GENERATOR's (scripts/op_generators.gd): n of formation b gone from the start, evenly through it, so its mix stays
## (nobody killed them: no count, no blood, no body), for gen_out to bring up.
func gen_stow(b: Dictionary, n: int) -> void:
	var cs: Array = b["creatures"]
	for k in mini(n, cs.size()):
		var c: Dictionary = cs[k * cs.size() / n]
		set_bpos(c, (b["pos"] as Vector3) + boff(c))
		set_balive(c, false)
		set_bdet(c, true)
		_hide(c)


## Host: up to n of formation b's dead whole again, looked for from its from-th on. walk: out of the hole at `at`, on their own
## legs (each to its place in the herd, or at whoever's near); not (nobody to see it): back in the mass. One still falling dead
## isn't taken. [how many, where to look from next time]
func gen_out(b: Dictionary, n: int, at: Vector3, walk: bool, from: int) -> Array:
	var cs: Array = b["creatures"]
	var view := seen_view()
	var got := 0
	var i := from
	for k in cs.size():
		if got >= n:
			break
		i = (from + k) % cs.size()
		var c: Dictionary = cs[i]
		if balive(c) or (_fl[c["id"]] & F_LATCHED) != 0 or c.has("swing") or c.has("sinking") or bkind(c) == "laser":
			continue
		if not c.get("buried", false):
			if (c.has("mvd") and int(c.get("mv", 0)) <= 0) or (c.has("dt") and _bt - float(c["dt"]) < 4.0):
				continue
			if corpse_seen(bpos(c), view):
				_leave_corpse(c)
		_revive_one(c, b)
		if walk:
			_gen_walk(c, b, at)
		got += 1
	b["pinned"] = (b["pinned"] as Array).filter(func(c): return bdet(c) or not balive(c))
	_revive_send(walk)
	return [got, (i + 1) % maxi(cs.size(), 1)]


## One brought back: out of the hole at `at`, facing its place.
func _gen_walk(c: Dictionary, b: Dictionary, at: Vector3) -> void:
	var id: int = c["id"]
	var a := randf() * TAU
	var x := at.x + cos(a) * 3.0
	var z := at.z + sin(a) * 3.0
	var to: Vector3 = (b["pos"] as Vector3) + boff(c)
	set_bdet(c, true)
	set_bpos(c, Vector3(x, Terrain.height(x, z), z))
	set_byaw(c, atan2(x - to.x, z - to.z))
	_glide_reset(id)
	_active.append(c)
	var pn: Array = b["pinned"]
	if not pn.any(func(q): return is_same(q, c)):
		pn.append(c)
	_nd[id] = 0.0
	gen_walk[id] = Engine.get_physics_frames() + GEN_WALK_T
	_place(c)
	if Game.gore != null:
		Game.gore.dust(bpos(c), 3.0)


# --- THE REVIVED, FOR EVERYONE (docs/MP_AUDIT.md 1, the Developer 2026-12-02: "fix all 17 in order"). The host's WaveDirector
# takes a spent formation's dead back into its mass (story_revive); a guest held them dead from EV_KILLED and nothing said
# otherwise: on the wave missions the recycled BETA were missing from its masses and never became puppets, yet still came for it
# through the host. Now the host sends who came back (sortie event "brv": their ids, its clock) and a guest brings the same ones
# back the same way (remote_revive).
var _rv_ids := PackedInt32Array()
var remote_revived := 0  # (tests) brought back on the host's word
const RV_BATCH := 4000  # ids a message


func _revive_send(out := false) -> void:
	if _rv_ids.is_empty():
		return
	if authority and Net.online():
		var i := 0
		while i < _rv_ids.size():
			var d := {"ids": _rv_ids.slice(i, i + RV_BATCH), "t": Net.clock_ms()}  # (the snapshots' clock: a guest drops those from before this)
			if out:
				d["o"] = true  # (out of a generator's hole: remote_revive)
			Net.send_sortie_ev("brv", d)
			i += RV_BATCH
		if not out:
			LogBatch.out("SWARM revive: %d back in their masses, sent to the guests" % _rv_ids.size())
	_rv_ids = PackedInt32Array()


## One dead (or straggling) creature back into its formation b's mass, whole (story_revive, story_revive_n).
func _revive_one(c: Dictionary, b: Dictionary) -> void:
	if authority and Net.online():
		_rv_ids.append(int(c["id"]))
	var bp: Vector3 = b["pos"]
	_active.erase(c)
	_dormant.erase(c)
	_gdel(int(c["id"]))
	c.erase("pk")
	c.erase("buried")  # (THE BODY CLEAN-UP: a buried one comes back out of its grave like any corpse: _place migrates it)
	set_balive(c, true)
	set_bhp(c, _hp0(c["id"]))
	set_bdet(c, false)
	_fl[c["id"]] &= ~F_AIR
	_lift[c["id"]] = 0.0
	_set_flag(c, F_AIR | F_SWING | F_WIND, false)
	_fx[c["id"]] &= ~X_WU
	c.erase("flung")
	_own_place(c, b)
	set_bpos(c, bp + boff(c))
	set_byaw(c, float(b.get("hd", PI)) + float(c.get("yj", 0.0)))  # (back in the mass: its way)
	c.erase("gq")
	_gz[c["id"]] = 0.0
	c.erase("dmx")
	c.erase("ax")  # (_anim_step's state: from nothing)
	c.erase("alv")
	c.erase("avl")
	c.erase("gpin")
	_cl[c["id"]] = 0  # (whole again: its claws too)
	c.erase("chl")
	c.erase("chr")
	c.erase("clg")
	c.erase("mv")  # (_place below: back into the live mesh's chunk)
	c.erase("mvd")
	_laser_reset(c)
	var data := Color(0.0, 0.0, 0.0, float(_ph[c["id"]]))
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	_place(c)


## Story missions: a scripted killer's claws (the Developer, 2026-10-11: Ogata's Grappler-class had
## had its claws shot off on the way in, so there was no blow to see). guard: its claws whole again
## (brought from out of sight) and nothing can shoot them off (the rounds still stop on them) till
## the story lets go (guard false: shootable again, as they are).
func story_claws(c: Dictionary, guard: bool) -> void:
	if c.is_empty() or bkind(c) != "grappler":
		return
	if not guard:
		c.erase("clg")
		return
	c["clg"] = true
	c["chl"] = CLAW_HP
	c["chr"] = CLAW_HP
	if int(_cl[c["id"]]) != 0:
		_cl[c["id"]] = 0
		_claw_show(c)
		if authority and Net.online():
			Net.send_beta_claw(int(c["id"]), 0)


## Debug scenes (the BETA lineup): no AI at all for this one: it never moves, turns, attacks or
## looks for prey, and its animation states (_anim_step) stay as they were. It still dies to a hit.
func debug_inert(c: Dictionary) -> void:
	if not c.is_empty():
		_fx[c["id"]] |= X_INERT


## Story missions: no attack of its own for s seconds (the story brings the blow: Story._blind_tick).
func story_hold_attack(c: Dictionary, s: float) -> void:
	if not c.is_empty():
		_cd[int(c["id"])] = s


## Story missions: a Grappler-class rears up and brings its claw down on `who`.
func story_swing(c: Dictionary, who) -> void:
	if c.is_empty() or not balive(c) or c.has("swing"):
		return
	_start_swing(c, who)


## A formation's mass moved: the ones that left it (hunting, or dead where they fell) are put back
## where they really are. _place's work without its lookups: only the rare one that crosses into
## another chunk goes through _place. (A rolling stream re-pinned every corpse it had left behind
## each tick: 1.5-1.8 ms a tick by the end of the last stand.)
func _repin(b: Dictionary) -> void:
	var bp: Vector3 = b["pos"]
	var pins: Array = b["pinned"]
	var k := pins.size()
	var i := 0
	while i < k:
		var c: Dictionary = pins[i]
		i += 1
		var id: int = c["id"]
		if (_chv[c["id"]] as Dictionary).has("mv") and not balive(c):
			# (a corpse mesh: in the world-space corpse chunks, never moved with the mass again: off the list (story_revive
			# brings it back from b["creatures"]). Kept, a rolling tide walked every body it ever left each tick: THE SEAWALL's
			# surge ~290 a formation, ~0.2 ms each, 13 rolling (perf 2026-11-08))
			i -= 1
			k -= 1
			pins[i] = pins[k]
			continue
		if ((_fl[c["id"]] & F_LATCHED) != 0) or (_chv[c["id"]] as Dictionary).has("mv"):
			continue  # (latched: on a hull; a corpse mesh: in the world-space corpse chunks)
		if _fl[id] & F_SWING:
			continue  # (a Grappler mid-attack: hidden, drawn by its own mesh - put back here every tick, it
			# was drawn twice: the Developer, "when they attack there is like 2 of them")
		var p: Vector3 = _pos[id]  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
		var lx := p.x - bp.x
		var lz := p.z - bp.z
		var o := id * 4
		if lx < _rc[o] or lz < _rc[o + 1] or lx >= _rc[o + 2] or lz >= _rc[o + 3]:
			_place(c)  # (leaving its chunk; its world position, so its grid cell, is unchanged)
			continue
		var t := Transform3D(Basis(Vector3.UP, _yaw[id]), Vector3(lx, 0.0, lz))
		(_mmv[id] as MultiMesh).set_instance_transform(_idx[id], t)
		_xfm[id] = t
		if (_tick + id) % 10 == 0:  # (the whole-formation box, drawn only from far off: every tenth tick, as the step writes it; every tick it was half this pass's cost, THE SEAWALL's surge, perf audit 2026-11-12)
			(_ffv[c["id"]] as MultiMesh).set_instance_transform(_fi[c["id"]], t)
	if k < pins.size():
		pins.resize(k)
