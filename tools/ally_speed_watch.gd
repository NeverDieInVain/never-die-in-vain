extends Node
## (tools/ally_speed_test.gd starts it: it names the game's autoloads.)
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func _say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("ALLYSPEED %s %s" % ["ok  " if ok else "BAD ", what])


func _run() -> void:
	var V = load("res://scripts/custom_missions/variant.gd")
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://tools/ally_speed_op.json"))
	var why: String = V.check(doc)
	_say(why == "", "the mission passes the builder's check %s" % why)
	for t in [["slow", "speed", 90], ["slow", "type", "howitzer"], ["patrol", "speed", 20], ["patrol", "orders", "escort"]]:
		var d2: Dictionary = doc.duplicate(true)
		d2["changes"]["place"]["add"][t[0]][t[1]] = t[2]
		_say(V.check(d2) != "", "%s %s %s is refused: %s" % [t[0], t[1], t[2], V.check(d2)])
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.mission_t < 2.0:
		await get_tree().physics_frame
	var p: PilotMech = m.player
	p.input_enabled = false
	if _only() != "":
		await _roads(m)
		print("ALLYSPEED %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
		get_tree().quit(1 if bad else 0)
		return
	p.pos = Vector3(3000, Terrain.height(3000, 3500) + 60.0, 3500)
	p.yaw = 0.0
	p.yaw_target = 0.0
	p.set_noe(true)
	p.auto = {"w": 1.0, "noe": true}
	var wing: Array = Game.wing.filter(func(w): return w is Wingman and w.flight == "wing")
	var top := {}
	var wtop := 0.0
	var ltop := 0.0
	var t0: float = m.mission_t
	while m.mission_t < t0 + 35.0:
		await get_tree().physics_frame
		p.propellant = 100.0
		for g in m.allies.groups:
			for u in g["units"]:
				top[g["name"]] = maxf(top.get(g["name"], 0.0), u.speed)
		if m.mission_t > t0 + 15.0:
			ltop = maxf(ltop, Vector2(p.vel.x, p.vel.z).length())
			for w in wing:
				if w.wing_top(999.0) < 999.0:
					wtop = maxf(wtop, Vector2(w.vel.x, w.vel.z).length())
	print("ALLYSPEED      tops m/s: ", top, "; wing of %d, limit %.0f, their top %.1f, player's %.1f" % [wing.size(), Wingman.wing_speed, wtop, ltop])
	_say(absf(top.get("op_slow", 0.0) - 5.0) < 0.6, "trucks set to 5 m/s drive at %.1f" % top.get("op_slow", 0.0))
	_say(top.get("op_plain", 0.0) > 13.0, "trucks left alone drive at %.1f" % top.get("op_plain", 0.0))
	_say(top.get("op_hundred", 0.0) > 27.0 and top.get("op_hundred", 0.0) < 28.5, "trucks set to 100 km/h reach %.0f km/h anywhere" % (top.get("op_hundred", 0.0) * 3.6))
	_say(top.get("op_fast", 99.0) < 13.6 and top.get("op_fast", 0.0) > 11.0, "tanks set to 25 keep to their own top: %.1f" % top.get("op_fast", 0.0))
	_say(wing.size() > 0 and wtop > 50.0 and wtop < 73.0, "the wingmen cruise at %.1f at most (limit 70), the player at %.1f" % [wtop, ltop])
	var f = OpFlights.live.flights[0] if OpFlights.live != null else null
	_say(f != null and float(f["speed"]) == 70.0 and Vector2(f["lead"].vel.x, f["lead"].vel.z).length() < 75.0, "the TSF flight's lead at %.1f (70)" % (Vector2(f["lead"].vel.x, f["lead"].vel.z).length() if f else -1.0))
	if wing.size() > 0:
		var w: Wingman = wing[0]
		var nm := w._near_me
		w._near_me = 300.0
		_say(w.wing_top(235.0) == 235.0, "no limit with BETA near")
		w._near_me = nm
	await _roads(m)
	# the leak: one leg at its floor from a full tank, both, and a low tank
	for t in [[10.0, 100.0, 100.0, 65.0], [10.0, 10.0, 100.0, 30.0], [10.0, 100.0, 50.0, 50.0]]:
		p.parts["l_leg"] = p.part_hp["l_leg"] * t[0] / 100.0
		p.parts["r_leg"] = p.part_hp["r_leg"] * t[1] / 100.0
		p.propellant = t[2]
		var s := 0
		while p.propellant > t[3] + 0.01 and s < 3000:
			p._leg_tanks(1.0)
			s += 1
		_say((s > 150 and s < 900) or t[2] == t[3], "legs %.0f%% / %.0f%%: %.0f%% down to %.0f%% in %d s" % [t[0], t[1], t[2], p.propellant, s])
	print("ALLYSPEED %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)


## --roads=truck|jeep|mlrs: only that convoy, on a shorter road (they run side by side).
func _only() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--roads="):
			return a.substr(8)
	return ""


## A real convoy down the longest lane or paved road of the map, a square turn at the end of it: how fast, how far off its way, do they bunch
## up, and do they all stop at the end.
func _roads(m) -> void:
	var way: Array = []
	var best := 0.0
	for f in Terrain.zone_data.get("features", []):
		if String(f.get("type", "")) == "road" and bool(f.get("paved", false)):
			var pts := Terrain.road_curve(f)
			var l := 0.0
			for i in pts.size() - 1:
				l += pts[i].distance_to(pts[i + 1])
			if l > best:
				best = l
				way = Array(pts)
	if way.is_empty():
		for z in range(3000, 0, -100):
			way.append(Vector2(Terrain.road_x(z), z))
	var cut: Array = [way[0]]
	var len_ := 0.0
	for i in range(1, way.size()):
		len_ += way[i].distance_to(way[i - 1])
		cut.append(way[i])
		if len_ > (1200.0 if _only() != "" else 2600.0):
			break
	var d: Vector2 = (cut[-1] - cut[-2]).normalized()
	cut.append(cut[-1] + Vector2(-d.y, d.x) * 300.0)
	print("ALLYSPEED      a road of %.0f m, %d points, then a square turn off it" % [len_, cut.size()])
	m.player.invuln = true
	var stand: Vector3 = m.player.pos
	stand.y = Terrain.height(stand.x, stand.z)
	for t in (["truck", "jeep", "mlrs"] if _only() == "" else [_only()]):
		var gi: int = m.allies.spawn_group({"name": "op_road_" + t, "type": t, "count": 4, "at": [cut[-1].x, cut[-1].y], "own": not "--as-before" in OS.get_cmdline_user_args(), "orders": "hold", "formation": "column", "face": rad_to_deg(atan2(-(cut[-1].x - cut[-2].x), -(cut[-1].y - cut[-2].y))),
			"route": cut.slice(0, -1).map(func(q): return [q.x, q.y])})
		var us: Array = m.allies.groups[gi]["units"]
		var top := 0.0
		var off := 0.0
		var near := INF
		var near_at := ""
		var t0: float = m.mission_t
		while m.mission_t < t0 + 240.0 and not us.all(func(u): return u.parked or not u.alive):
			await get_tree().physics_frame
			m.player.propellant = 100.0
			m.player.pos = stand  # (it flew into a tree at 102 s, and the mission ended under the convoys)
			m.player.vel = Vector3.ZERO
			for i in us.size():
				var u = us[i]
				top = maxf(top, u.speed)
				if i > 0 and u.speed > 3.0:
					var gap: float = u.pos.distance_to(us[i - 1].pos)
					if gap < near:
						near = gap
						near_at = "at %.0f s, no. %d at %.0f m/s on step %d of %d behind one at %.0f m/s on step %d" % [m.mission_t - t0, i, u.speed, u.wi, u.route.size(), us[i - 1].speed, us[i - 1].wi]
				if u.wi > 0:
					var q := Vector2(u.pos.x, u.pos.z)
					var o := INF
					for k in cut.size() - 1:
						o = minf(o, q.distance_to(Geometry2D.get_closest_point_to_segment(q, cut[k], cut[k + 1])))
					off = maxf(off, o)
		var there: int = m.allies.arrived("op_road_" + t)
		print("ALLYSPEED      %s: top %.0f km/h, %.0f s, at most %.1f m off its way, nearest two %.1f m, there %d of 4" % [t, top * 3.6, m.mission_t - t0, off, near, there])
		_say(top * 3.6 > (100.0 if t != "mlrs" else 80.0), "%s on a road: %.0f km/h" % [t, top * 3.6])
		_say(there == 4, "%s: all four there" % t)
		print("ALLYSPEED      nearest ", near_at)
		_say(off < 25.0 and near > 6.0, "%s: kept to its way and its gaps" % t)
