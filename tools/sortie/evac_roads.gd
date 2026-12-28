extends SceneTree
## REFUGEE EXTRACTION's roads out (scripts/evac_paths.gd route): for every town in the zone role
## tables' "evac" blocks, how much of each convoy route (main, alt) is on a road: the zone's roads
## (the main road, the builder roads) or the town's streets and lanes. Sampled every 5 m; a sample
## counts when it's within the road's half width + ROAD_SLACK m of one. Prints
##   EVAC ROADS <town> (<zone> <key>) route <rn>: <len> m, <pct>% on roads[, off-road stretches at ...]
## and EVAC ROADS PASS / FAIL: a main route MIN_PCT % on roads (the rest: the town's edge to the road),
## an alt route (the field road round the downed bridge) MIN_ALT %; neither more than MAX_FOREST %
## off-road through the forest (the zone map's forest over 0.5); and every point the main route turns at
## (its waypoints, but the lot it starts from) on a road. A zone whose evacuations go by sea (its role
## table's "evac_by": "sea", the coast: no buses) is skipped.
##   godot --headless --audio-driver Dummy --path . -s tools/sortie/evac_roads.gd -- --x [--zone=coast] [--town=port]

const ROAD_SLACK := 6.0
const MIN_PCT := 95.0  # (the Developer's 0.6.7 report #6, "the road out should actually be a road for the buses": was 80)
const MIN_ALT := 60.0
const MAX_FOREST := 2.0

var only_zone := ""
var only_town := ""
var fails := 0
var dump_path := ""
var dump := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			only_zone = a.substr(7)
		elif a.begins_with("--town="):
			only_town = a.substr(7)
		elif a.begins_with("--dump="):
			dump_path = a.substr(7)
	for zone in ["kitayama", "coast"]:
		if only_zone != "" and zone != only_zone:
			continue
		_zone(zone)
	if dump_path != "":
		var f := FileAccess.open(dump_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(dump))
		f.close()
	print("EVAC ROADS %s (%d routes failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit()


func _zone(zone: String) -> void:
	var T = root.get_node("Terrain")
	T.set_zone(zone)
	var props = load("res://scripts/props.gd").new()
	props._ready()
	var rt = JSON.parse_string(FileAccess.get_file_as_string("res://data/sorties/zones/%s.json" % zone))
	var ev: Dictionary = rt.get("evac", {}) if rt is Dictionary else {}
	if rt is Dictionary and String(rt.get("evac_by", "")) == "sea":
		print("EVAC ROADS %s: skipped (its evacuations go by sea: no buses)" % zone)
		return
	for key in ev:
		if only_town != "" and key != only_town:
			continue
		var town: Dictionary = ev[key]
		var ep = load("res://scripts/evac_paths.gd").new()
		var c := Vector2(float(town["c"][0]), float(town["c"][1]))
		var t0 := Time.get_ticks_msec()
		ep.build(props, c, load("res://scripts/evac.gd").plan_half(town))
		var lay: Dictionary = ep.plan(town, 11, 3)
		var ms := Time.get_ticks_msec() - t0
		for rn in lay["routes"]:
			var pl: PackedVector2Array = lay["routes"][rn]
			var r := _on_road(ep, props, pl)
			dump["%s_%s_%s" % [zone, key, rn]] = Array(pl).map(func(q): return [q.x, q.y])
			var pct: float = 100.0 * float(r[1]) / maxf(float(r[0]), 1.0)
			var fpct: float = 100.0 * float(r[3]) / maxf(float(r[0]), 1.0)
			var ok := pct >= (MIN_PCT if rn == "main" else MIN_ALT) and fpct <= MAX_FOREST
			var off_pts := []
			if rn == "main":
				for i in range(1, pl.size()):
					if not _road_near(ep, props, pl[i]):
						off_pts.append("(%.0f, %.0f)" % [pl[i].x, pl[i].y])
				if not off_pts.is_empty():
					ok = false
					print("EVAC ROADS %s route main: %d of %d waypoints off the roads: %s" % [String(town.get("name", key)), off_pts.size(), pl.size() - 1, ", ".join(off_pts.slice(0, 8))])
			if not ok:
				fails += 1
			print("EVAC ROADS %s (%s %s) route %s: %.0f m, %.1f%% on roads, %.1f%% off-road in forest, ends (%.0f, %.0f) -> (%.0f, %.0f), plan %d ms%s%s" % [String(town.get("name", key)), zone, key, rn,
				float(r[0]), pct, fpct, pl[0].x, pl[0].y, pl[pl.size() - 1].x, pl[pl.size() - 1].y, ms, "" if ok else "  FAIL",
				("; off-road at " + ", ".join((r[2] as Array).slice(0, 8))) if not (r[2] as Array).is_empty() else ""])
	props.free()


## [length, metres on a road, ["(x, z) n m", ...] the off-road stretches, metres off-road in forest]
func _on_road(ep, props, pl: PackedVector2Array) -> Array:
	var total := 0.0
	var on := 0.0
	var forest := 0.0
	var off_runs := []
	var run_at := Vector2.INF
	var run_len := 0.0
	for i in pl.size() - 1:
		var a := pl[i]
		var b := pl[i + 1]
		var l := a.distance_to(b)
		var steps := maxi(1, ceili(l / 5.0))
		for s in steps:
			var q := a.lerp(b, (float(s) + 0.5) / steps)
			var seg := l / steps
			total += seg
			if _road_near(ep, props, q):
				on += seg
				if run_at != Vector2.INF and run_len > 20.0:
					off_runs.append("(%.0f, %.0f) %.0f m" % [run_at.x, run_at.y, run_len])
				run_at = Vector2.INF
				run_len = 0.0
			else:
				if root.get_node("Terrain").zone_at(q.x, q.y).a > 0.5:
					forest += seg
				if run_at == Vector2.INF:
					run_at = q
				run_len += seg
	if run_at != Vector2.INF and run_len > 20.0:
		off_runs.append("(%.0f, %.0f) %.0f m" % [run_at.x, run_at.y, run_len])
	return [total, on, off_runs, forest]


func _road_near(ep, props, q: Vector2) -> bool:
	if ep.on_road(q):
		return true
	for rd in ep._roads:
		var pl: PackedVector2Array = rd[0]
		var hw := float(rd[1]) + ROAD_SLACK
		for i in pl.size() - 1:
			var a := pl[i]
			var ab := pl[i + 1] - a
			if q.x < minf(a.x, a.x + ab.x) - hw or q.x > maxf(a.x, a.x + ab.x) + hw or q.y < minf(a.y, a.y + ab.y) - hw or q.y > maxf(a.y, a.y + ab.y) + hw:
				continue
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			if q.distance_to(a + ab * t) <= hw:
				return true
	for ln in props.lanes:
		var a: Vector2 = ln[0]
		var b: Vector2 = ln[1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		if q.distance_to(a + ab * t) <= float(ln[2]) * 0.5 + ROAD_SLACK:
			return true
	return false
