extends SceneTree
## Probe the ground under LASERJAGD's places on every zone the template flies (data/missions/hunt_laser.json
## "zones"): where the flight parks, sets down, holds or fights (the starts / homes, the line's hold
## points, the extraction points, the resupply frame and its parking, the drop's aim), each place's
## height, sea depth, the worst slope within 60 m, the zone map's forest density and the towns / villages
## / sites it falls in. WET (in the sea), STEEP (> 35 degrees), FOREST (dense forest: trees) and TOWN
## (inside a town's or village's radius: buildings) are flagged; a start inside its own site is expected.
## Also the labels the HUD shows ({front_name}, {alt_name} ...). Prints LJ PROBE PASS / FAIL. The
## type's own "clearings" for the zone (data/sorties/laserjagd/sortie.json) are made first, as the game
## does (the coast's hold behind the trench: bare ground); "trees r60" counts the forest cells left within
## 60 m of the place (0: in the open).
##   godot --headless --audio-driver Dummy --path . -s tools/sortie/lj_probe.gd

const PLACES := ["start.pad", "start.post", "start.farp", "front.c", "front.hold", "front.hold_watch", "front.cross", "front.approach",
	"exit.safe_line", "exit.extract", "exit.extract_alt", "battery.guns", "battery.rockets"]  # (the resupply places need the game: Resupply.plan, logged by the RESUPPLY lines)


func _initialize() -> void:
	var T = root.get_node("Terrain")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scan="):
			# --scan=zone,x,z,r: open ground near a place (forest under 0.15, slope under 10 degrees,
			# dry), nearest first: where a hold could stand instead.
			var q := a.substr(7).split(",")
			T.set_zone(q[0])
			_clear(T, q[0])
			var c := Vector2(float(q[1]), float(q[2]))
			var found := []
			for dz in range(-int(q[3]), int(q[3]) + 1, 50):
				for dx in range(-int(q[3]), int(q[3]) + 1, 50):
					var x := c.x + dx
					var z := c.y + dz
					var h: float = T.height(x, z)
					var slope := 0.0
					for k in 8:
						var an := TAU * k / 8.0
						slope = maxf(slope, rad_to_deg(atan(absf(T.height(x + cos(an) * 40.0, z + sin(an) * 40.0) - h) / 40.0)))
					var fo := 0.0
					for k in 9:
						fo = maxf(fo, T.zone_at(x + (k % 3 - 1) * 40.0, z + (k / 3 - 1) * 40.0).a)
					if fo < 0.15 and slope < 10.0 and T.water_depth(x, z) <= 0.0:
						found.append([Vector2(x, z).distance_to(c), x, z, h, slope, fo])
			found.sort_custom(func(a1, b1): return a1[0] < b1[0])
			for f in found.slice(0, 12):
				print("SCAN (%6.0f, %6.0f)  %4.0f m off  h %6.1f  slope %4.1f  forest %.2f" % [f[1], f[2], f[0], f[3], f[4], f[5]])
			quit()
			return
	var tpl = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/hunt_laser.json"))
	var bad := 0
	for zone in (tpl.get("zones", {"kitayama": 1}) as Dictionary).keys():
		T.set_zone(String(zone))
		var zd: Dictionary = T.zone_data
		var towns: Array = []  # [name, centre, r, kind]
		for v in zd.get("villages", []):
			towns.append([String(v.get("id", "village")), Vector2(float(v["x"]), float(v["z"])), float(v.get("r", 150.0)), "village"])
		for f in zd.get("features", []):
			if String(f.get("type", "")) in ["town", "farp", "post", "pad"] and f.has("c"):
				towns.append([String(f.get("id", f["type"])), Vector2(float(f["c"][0]), float(f["c"][1])), float(f.get("r", 100.0)), String(f["type"])])
		var roles: Dictionary = SortieGen.roles(String(zone))
		var ctx := {"roles": roles, "r": {"subs": {"side": 1, "nest_site": 0}, "picks": {}}, "zone_roles": {}, "zone": zone, "rel": {}, "aim": "exact", "moving": {}}
		print("ZONE %s  names %s" % [zone, JSON.stringify(roles.get("names", {}))])
		var cls := _clearings(ctx, String(zone))
		T.apply_clearings(cls)
		for cl in cls:
			print("  clearing at (%.0f, %.0f) r %.0f m (seed %d)" % [float(cl["c"][0]), float(cl["c"][1]), float(cl["r"]), int(cl.get("seed", 0))])
		for name in PLACES:
			var v = SortieGen._role(ctx, String(name))
			if v is Dictionary and v.has("x"):
				v = [v["x"], v["z"]]
			if not (v is Array) or (v as Array).size() < 2 or v[0] is Array:
				print("  %-18s -" % name)
				continue
			var x := float(v[0])
			var z := float(v[1])
			var h: float = T.height(x, z)
			var wet: float = T.water_depth(x, z)
			var slope := 0.0
			for k in 8:
				var a := TAU * k / 8.0
				slope = maxf(slope, rad_to_deg(atan(absf(T.height(x + cos(a) * 60.0, z + sin(a) * 60.0) - h) / 60.0)))
			var fo: float = T.zone_at(x, z).a
			var trees := 0
			for dz in range(-60, 61, 20):
				for dx in range(-60, 61, 20):
					if dx * dx + dz * dz <= 3600 and T.zone_at(x + dx, z + dz).a > 0.5:
						trees += 1
			var inside := ""
			for t in towns:
				if Vector2(x, z).distance_to(t[1]) < float(t[2]):
					inside += "%s %s (%.0f m in) " % [t[3], t[0], float(t[2]) - Vector2(x, z).distance_to(t[1])]
			var own := String(name).begins_with("start.") and inside.contains(String(name).substr(6))
			var flag := ("WET " if wet > 0.5 else "") + ("STEEP " if slope > 35.0 else "") + ("FOREST " if fo > 0.5 else "") + ("TOWN " if inside != "" and not own and not String(name).begins_with("start.") else "")
			if flag != "" and not String(name).begins_with("battery."):
				bad += 1
			print("  %-18s (%6.0f, %6.0f)  h %6.1f  sea %4.1f  slope %4.1f  forest %.2f  trees r60 %2d  %s %s" % [name, x, z, h, wet, slope, fo, trees, inside, flag])
	print("LJ PROBE %s: %d places flagged" % ["PASS" if bad == 0 else "FAIL", bad])
	quit()


## The type's clearings on this zone, resolved as SortieGen.compile does.
func _clearings(ctx: Dictionary, zone: String) -> Array:
	var out := []
	for cl in SortieGen.definition("laserjagd").get("clearings", {}).get(zone, []):
		if str(cl.get("c", "")).begins_with("role:resupply"):
			print("  (clearing on %s: the game's, Resupply.plan isn't loaded under -s)" % cl["c"])
			continue
		var cd: Dictionary = SortieGen._res(cl, ctx)
		var c = cd.get("c", null)
		if not (c is Array):
			continue
		var off: Array = cd.get("off", [0.0, 0.0])
		cd["c"] = [float(c[0]) + float(off[0]), float(c[1]) + float(off[1])]
		out.append(cd)
	return out


func _clear(T, zone: String) -> void:
	var ctx := {"roles": SortieGen.roles(zone), "r": {"subs": {"side": 1, "nest_site": 0}, "picks": {}}, "zone_roles": {}, "zone": zone, "rel": {}, "aim": "exact", "moving": {}}
	T.apply_clearings(_clearings(ctx, zone))
