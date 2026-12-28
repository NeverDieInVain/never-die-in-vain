extends SceneTree
## FARP / post / pad slabs against the ground (the Developer's LASERJAGD notes 2026-10-21 #1: "this concrete pad still
## clipping into the ground"). For every site pad of a zone (zone_props.gd _site / _pad_mark: a FARP's two at c +- 35
## m, a post's or a pad's one at c), sampled every 2 m over its 44 m square: how far the ground pokes up through the
## slab's top (clipping) and how far the top stands over the ground (floating), as it was (one level slab at
## max(site centre, pad centre) + 0.25 m) and as built now (zone_props.gd pad_top, copied below: one draped surface, its grid's
## corners 0.25 m over the ground; 2026-10-25, was 11 x 11 stepped slabs).
## Headless:  godot --headless --audio-driver Dummy --path . -s tools/pad_ground_check.gd -- [--zone=coast] [--csv=<file>]
## Prints PADCHECK lines and PADCHECK VERDICT PASS / FAIL (now: the ground nowhere more than 0.3 m through a top).

## (zone_props.gd's PAD_TILES / PAD_HALF / PAD_LIFT and its pad_top, copied: that script can't compile under -s,
## the Terrain autoload's name isn't known here. Keep them in step.)
const PAD_TILES := 16
const PAD_HALF := 22.0
const PAD_LIFT := 0.25


static func pad_top(T, at: Vector2, x: float, z: float) -> float:
	var w := PAD_HALF * 2.0 / PAD_TILES
	var fx := clampf((x - (at.x - PAD_HALF)) / w, 0.0, PAD_TILES - 0.0001)
	var fz := clampf((z - (at.y - PAD_HALF)) / w, 0.0, PAD_TILES - 0.0001)
	var i := floorf(fx)
	var j := floorf(fz)
	var u := fx - i
	var t := fz - j
	var x0 := at.x - PAD_HALF + i * w
	var z0 := at.y - PAD_HALF + j * w
	var h00: float = T.height(x0, z0)
	var h10: float = T.height(x0 + w, z0)
	var h11: float = T.height(x0 + w, z0 + w)
	var h01: float = T.height(x0, z0 + w)
	var h := h00 + (h10 - h00) * u + (h11 - h10) * t if u >= t else h00 + (h11 - h01) * u + (h01 - h00) * t
	return h + PAD_LIFT


func _init() -> void:
	var zone := "coast"
	var csv := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zone="):
			zone = a.substr(7)
		elif a.begins_with("--csv="):
			csv = a.substr(6)
	await process_frame
	var T = root.get_node_or_null("Terrain")
	if T == null:
		print("PADCHECK no Terrain autoload")
		quit(1)
		return
	T.set_version(T.version_wanted())
	T.set_zone(zone)
	var zd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zone))
	var rows := ["zone,site,pad,mode,clip_max_m,float_max_m"]
	var ok := true
	for f in zd.get("features", []):
		if not (f is Dictionary) or not String(f.get("type", "")) in ["farp", "post", "pad"]:
			continue
		var c := Vector2(float(f["c"][0]), float(f["c"][1]))
		var pads: Array = [c + Vector2(-35, 0), c + Vector2(35, 0)] if String(f["type"]) == "farp" else [c]
		var g: float = T.height(c.x, c.y)
		for pi in pads.size():
			var at: Vector2 = pads[pi]
			var old_top: float = maxf(g, T.height(at.x, at.y)) + 0.25
			var res := {"before": [0.0, 0.0], "after": [0.0, 0.0]}
			var x := -21.9
			while x <= 21.9:
				var z := -21.9
				while z <= 21.9:
					var h: float = T.height(at.x + x, at.y + z)
					var new_top: float = pad_top(T, at, at.x + x, at.y + z)
					for m in [["before", old_top], ["after", new_top]]:
						var r: Array = res[m[0]]
						r[0] = maxf(r[0], h - float(m[1]))
						r[1] = maxf(r[1], float(m[1]) - h)
					z += 2.0
				x += 2.0
			for m in ["before", "after"]:
				var r: Array = res[m]
				var sid := String(f.get("id", f["type"]))
				print("PADCHECK %s %s pad %d %s: the ground up to %.2f m through the top, the top up to %.2f m over the ground" % [zone, sid, pi, m, r[0], r[1]])
				rows.append("%s,%s,%d,%s,%.3f,%.3f" % [zone, sid, pi, m, r[0], r[1]])
				if m == "after" and float(r[0]) > 0.3:
					ok = false
	if csv != "":
		var fl := FileAccess.open(csv, FileAccess.WRITE)
		if fl:
			fl.store_string("\n".join(rows) + "\n")
			fl.close()
	print("PADCHECK VERDICT %s" % ("PASS" if ok else "FAIL"))
	quit()
