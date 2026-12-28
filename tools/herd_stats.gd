extends Node
## Destroyer-class herd layouts, old (the drilled lines before 2026-10-10) against new
## (Swarm.herd_layout), for every mission formation with Destroyers in it and the
## destroyer_stampede debug scene: numbers (HERDSTAT lines) and a top-down sheet (PNG).
##   godot --headless --path . res://tools/herd_stats.tscn -- [--out=<png>]
## Each formation in the herd's own frame: u across its front, t back from its head (a blob's
## measured from its curved front edge). Old lines are re-made with their own RNG (the game's
## shared one also lays out every other kind): statistically the same, not the same draws.
## Stats: nearest-neighbour spacing (mean, coefficient of variation, min); Destroyers per 40 m
## strip across the front (CV, min-max); how deep each strip runs (first to last, CV); the mean
## and spread of t; the widest lane clear of frills (+-11 m) through the leading 50 m (a rank: a body and a bit); and the
## arrival times if all charged at once from rest 340 m + t out (t from the old lines' head) (accel 5 m/s^2 to their top
## speed: old all 56 m/s, new 56 x (1 +- D_SPEED_VAR) by id): first, median, last, the CV of
## the gaps between arrivals (the old file's metronome is low).

const MISSIONS := ["hunt_laser", "story_01", "story_02", "op_three_nests", "dev_frontline"]
var out_png := "res://shots/herd_stats.png"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_png = a.substr(6)
	var forms := []  # [name, n, hw, depth, is_column, seed]
	for mid in MISSIONS:
		var path := "res://data/missions/%s.json" % mid
		if not FileAccess.file_exists(path):
			continue
		var md = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (md is Dictionary) or not md.has("formations"):
			continue
		var fi := 0
		for f in md["formations"]:
			var nd := int(int(f["count"]) * float(f["mix"].get("destroyer", 0.0)))
			if nd >= 2:
				var col: bool = f.has("column")
				var rx := float(f["rx"])
				var rows := maxi(1, ceili(Swarm.D_SPACING * 1.9 * nd / (2.0 * rx * 0.85)))
				forms.append(["%s #%d" % [mid, fi], nd, rx * 0.85, 24.0 * nd + 8.0 if col else rows * 34.0 - 26.0, col, 7919 * (fi + 1) + nd, rows])
			fi += 1
	forms.append(["debug destroyer_stampede", 48, 85.0, 24.0 * 48 + 8.0, true, 7919 + 48, 1])
	var sheet_rows: Array = []
	var seen := {}
	for f in forms:
		var key := "%d %.0f %.0f %s" % [f[1], f[2], f[3], f[4]]
		var dup: bool = seen.has(key)
		seen[key] = true
		var old := _old_layout(f[1], f[2], f[4], f[6])
		var new := Swarm.herd_layout(f[1], f[2], f[3], f[5])
		var so := _stats(old, false)
		var sn := _stats(new, true)
		print("HERDSTAT %-28s n %3d  OLD %s" % [f[0], f[1], _fmt(so)])
		print("HERDSTAT %-28s        NEW %s" % ["", _fmt(sn)])
		if not dup:
			sheet_rows.append([f[0], old, new, f[2]])
	_sheet(sheet_rows)
	get_tree().quit()


## The old lines (swarm.gd before 2026-10-10), in the herd frame.
func _old_layout(n: int, hw: float, col: bool, rows: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + n
	var out := PackedVector2Array()
	var per_row := ceili(float(n) / rows)
	for i in n:
		if col:
			out.append(Vector2(rng.randf_range(-1.0, 1.0) * hw, float(i) * 24.0 + rng.randf_range(0.0, 8.0)))
		else:
			var row: int = i % rows
			var slot: int = i / rows
			var fx: float = ((slot + rng.randf_range(0.3, 0.7)) / per_row) * 2.0 - 1.0
			out.append(Vector2(fx * hw, (rows - 1 - row) * 34.0 + 8.0 - rng.randf_range(0.0, 8.0)))
	return out


func _stats(p: PackedVector2Array, varied: bool) -> Dictionary:
	var n := p.size()
	var nn := PackedFloat32Array()
	for i in n:
		var best := INF
		for j in n:
			if j != i:
				best = minf(best, (p[i] - p[j]).length())
		nn.append(best)
	var u0 := INF
	var u1 := -INF
	var t0 := INF
	for v in p:
		u0 = minf(u0, v.x)
		u1 = maxf(u1, v.x)
		t0 = minf(t0, v.y)
	var nb := maxi(1, ceili((u1 - u0 + 0.01) / 40.0))
	var cnt := PackedFloat32Array()
	var dmin := PackedFloat32Array()
	var dmax := PackedFloat32Array()
	cnt.resize(nb)
	dmin.resize(nb)
	dmax.resize(nb)
	dmin.fill(INF)
	dmax.fill(-INF)
	for v in p:
		var b := mini(nb - 1, int((v.x - u0) / 40.0))
		cnt[b] += 1.0
		dmin[b] = minf(dmin[b], v.y)
		dmax[b] = maxf(dmax[b], v.y)
	var deep := PackedFloat32Array()
	for b in nb:
		if cnt[b] > 0.0:
			deep.append(dmax[b] - dmin[b])
	var ts := PackedFloat32Array()
	for v in p:
		ts.append(v.y)
	var iv: Array = []
	for v in p:
		if v.y - t0 < 50.0:
			iv.append(Vector2(v.x - 11.0, v.x + 11.0))
	iv.sort_custom(func(a, b): return a.x < b.x)
	var lane := 0.0
	var reach := u0 - 11.0
	for v in iv:
		lane = maxf(lane, v.x - reach)
		reach = maxf(reach, v.y)
	# Arrivals: all from rest at 340 m + t (t from the head), accel 5 to top.
	var arr := PackedFloat32Array()
	for i in n:
		var top := 56.0
		if varied:
			top *= 1.0 + Swarm.D_SPEED_VAR * (2.0 * Swarm._hash01(float(i) * 0.618034 + 3.7) - 1.0)
		var dist := maxf(340.0 + p[i].y, 1.0)  # (from the old head line: t 0)
		var d_acc := top * top / 10.0
		arr.append(sqrt(2.0 * dist / 5.0) if dist <= d_acc else top / 5.0 + (dist - d_acc) / top)
	arr.sort()
	var gaps := PackedFloat32Array()
	for i in range(1, n):
		gaps.append(arr[i] - arr[i - 1])
	var g := _ms(gaps)
	return {"nn": _ms(nn), "nnmin": _min(nn), "cnt": _ms(cnt), "cmin": _min(cnt), "cmax": -_min(_neg(cnt)),
		"deep": _ms(deep), "t": _ms(ts), "lane": lane, "a0": arr[0], "am": arr[n / 2], "a1": arr[n - 1], "gcv": g.y / maxf(g.x, 0.0001)}


func _fmt(s: Dictionary) -> String:
	return "nn %4.1f m cv %.2f min %4.1f | per strip cv %.2f %d-%d | strip depth %4.0f m cv %.2f | t mean %4.0f sd %4.0f | head lane %3.0f m | arrive %.1f / %.1f / %.1f s (gap cv %.2f)" % [
		s["nn"].x, s["nn"].y / s["nn"].x, s["nnmin"], s["cnt"].y / maxf(s["cnt"].x, 0.001), s["cmin"], s["cmax"],
		s["deep"].x, s["deep"].y / maxf(s["deep"].x, 0.001), s["t"].x, s["t"].y, s["lane"], s["a0"], s["am"], s["a1"], s["gcv"]]


static func _ms(a: PackedFloat32Array) -> Vector2:
	var m := 0.0
	for x in a:
		m += x
	m /= maxf(a.size(), 1)
	var v := 0.0
	for x in a:
		v += (x - m) * (x - m)
	return Vector2(m, sqrt(v / maxf(a.size(), 1)))


static func _min(a: PackedFloat32Array) -> float:
	var r := INF
	for x in a:
		r = minf(r, x)
	return r


static func _neg(a: PackedFloat32Array) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	for x in a:
		b.append(-x)
	return b


## The sheet: a row per formation, old on the left, new on the right; the head of the charge
## at the top (it runs up the page), each Destroyer a 17 x 31 m body drawn to scale.
func _sheet(rows: Array) -> void:
	const PW := 620
	const PH := 300
	var img := Image.create(PW * 2 + 30, (PH + 30) * rows.size() + 10, false, Image.FORMAT_RGB8)
	img.fill(Color(0.16, 0.2, 0.14))
	for r in rows.size():
		var row: Array = rows[r]
		for side in 2:
			var p: PackedVector2Array = row[1 + side]
			var hw: float = row[3]
			var t0 := INF
			var t1 := -INF
			for v in p:
				t0 = minf(t0, v.y)
				t1 = maxf(t1, v.y)
			var ox := 10 + side * (PW + 10)
			var oy := 25 + r * (PH + 30)
			img.fill_rect(Rect2i(ox, oy, PW, PH), Color(0.27, 0.33, 0.22))
			# A fixed window: 600 m of front (the middle of a wide blob) x 290 m of depth from the
			# head, 1 px per m (a deep stream: its first 290 m).
			var sc := minf(1.0, (PW - 20) / (2.0 * hw + 40.0))
			sc = maxf(sc, (PW - 20) / 640.0)
			for v in p:
				var cx := ox + PW / 2.0 + v.x * sc
				var cy := oy + 12.0 + (v.y - t0) * sc
				if cx < ox + 3 or cx > ox + PW - 3 or cy > oy + PH - 3:
					continue
				var w := maxi(2, roundi(17.0 * sc))
				var h := maxi(3, roundi(31.0 * sc))
				img.fill_rect(Rect2i(roundi(cx - w / 2.0), roundi(cy - 0.35 * h), w, h).intersection(Rect2i(ox, oy, PW, PH)), Color(0.62, 0.36, 0.62))
				img.fill_rect(Rect2i(roundi(cx - w / 2.0), roundi(cy - 0.35 * h), w, maxi(1, h / 4)).intersection(Rect2i(ox, oy, PW, PH)), Color(0.85, 0.75, 0.9))
			# a 100 m scale bar
			img.fill_rect(Rect2i(ox + 8, oy + PH - 10, roundi(100.0 * sc), 3), Color(1, 1, 1))
	DirAccess.make_dir_recursive_absolute(out_png.get_base_dir())
	img.save_png(out_png)
	print("HERDSTAT sheet %s (%d rows: %s)" % [out_png, rows.size(), ", ".join(rows.map(func(x): return x[0]))])
