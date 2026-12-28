extends SceneTree
## FARM FIELDS: the land use of a zone as FarmLand (scripts/farm_land.gd) lays it out, as a map image
## (headless): one pixel per --px m (default 62.5) over the whole zone, or a window (--win=x0,z0,x1,z1).
##   godot --headless --path . -s tools/style/fields_map.gd -- --zone=kitayama --out=DIR [--px=20] [--win=...]
## Colours: forest dark green, water blue, settled grey, open farmland (meadow) pale green, fallow olive,
## dry fields by use (green / ploughed brown / gold / hay / pasture), paddies cyan, edges black, tracks
## white. Prints the bake's report and the share of each kind.

const COL := {
	"forest": Color(0.1, 0.25, 0.1), "water": Color(0.2, 0.4, 0.8), "settled": Color(0.55, 0.55, 0.55),
	"open": Color(0.62, 0.75, 0.45), "other": Color(0.45, 0.55, 0.35), "fallow": Color(0.55, 0.55, 0.25),
	"edge": Color(0.05, 0.05, 0.05), "track": Color(1, 1, 1),
}
const USE_COL := [Color(0.3, 0.85, 0.9), Color(0.2, 0.6, 0.15), Color(0.5, 0.3, 0.15), Color(0.95, 0.8, 0.2), Color(0.85, 0.75, 0.5), Color(0.6, 0.9, 0.3)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var FarmLand = load("res://scripts/farm_land.gd")
	var zone := "kitayama"
	var out := "."
	var px := 62.5
	var win := Rect2(-16000, -16000, 32000, 32000)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="): zone = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--px="): px = float(a.substr(5))
		elif a.begins_with("--win="):
			var v := a.substr(6).split(",")
			win = Rect2(float(v[0]), float(v[1]), float(v[2]) - float(v[0]), float(v[3]) - float(v[1]))
	DirAccess.make_dir_recursive_absolute(out)
	var T = root.get_node("Terrain")
	T.set_zone(zone)
	FarmLand.ensure()
	var w := int(win.size.x / px)
	var hh := int(win.size.y / px)
	var img := Image.create(w, hh, false, Image.FORMAT_RGB8)
	var count := {}
	var t0 := Time.get_ticks_msec()
	for j in hh:
		for i in w:
			var x := win.position.x + (i + 0.5) * px
			var z := win.position.y + (j + 0.5) * px
			var zc: Color = T.zone_at(x, z)
			var c: Color
			var k := ""
			if zc.b > 0.47:
				k = "water"
			elif zc.a > 0.5:
				k = "forest"
			elif zc.g < 0.3:
				k = "settled" if zc.r * (1.0 - zc.g) > 0.6 else "other"
			else:
				var lu: int = FarmLand.landuse_at(x, z)
				if lu == FarmLand.OPEN: k = "open"
				elif lu == FarmLand.FALLOW: k = "fallow"
				elif lu == FarmLand.EDGE: k = "edge"
				elif lu == FarmLand.TRACK: k = "track"
				else: k = "use%d" % int(FarmLand.plot(x, z)["use"])
			c = USE_COL[int(k.substr(3))] if k.begins_with("use") else COL[k]
			count[k] = int(count.get(k, 0)) + 1
			img.set_pixel(i, j, c)
	img.save_png(out.path_join("fields_%s.png" % zone))
	var tot := float(w * hh)
	var parts := PackedStringArray()
	var keys := count.keys()
	keys.sort()
	for k in keys:
		parts.append("%s %.1f%%" % [k, 100.0 * count[k] / tot])
	print("FIELDSMAP %s %dx%d in %d ms: %s" % [zone, w, hh, Time.get_ticks_msec() - t0, ", ".join(parts)])
	quit()
