class_name FrontBand
## THE FRONT (part of GROUND PAINTERLY; docs/graphics_overhaul.md 1d): the war-torn band along the
## zone's front line. No man's land shell-cratered and churned, our side war-worn, fading back into the
## green lived-in country behind the line over a few hundred metres and, on the enemy's side, thinning
## out over a few kilometres. This is the band's layout, the same on the CPU (GroundDetail's war items,
## FarmLand's districts yielding to it) and in the ground shader (terrain_pl.gdshader fb_war: keep the
## two identical).
##
## THE LINE: the mission's own trench line if it builds one (its "defences": the longest line, e.g.
## THE MINAMIDA LINE), else the zone's front from the sorties' role table (SortieGen.roles().front: its
## "line" and "front_dir", THE NAKAMURA LINE on Kitayama). Up to MAX_PTS points; the end segments run
## on as straight lines (the front crosses the whole map), the band a little narrower past the ends.
## A painted trench (zig-zag fire trench, sandbag parapet, communication trenches) runs just behind the
## line only when the mission doesn't build its own (Defences raises real earthworks on the line);
## an old overrun trench out in no man's land is always there.
##
## Cosmetic and deterministic (the mission and zone data only): nothing networked, no collision, the
## ground's height (Terrain.height and its shader copies) untouched. Nothing per frame: the shader
## takes a few uniforms (params), the CPU side runs at load.

const MAX_PTS := 8
const TRENCH_S := -28.0  # the painted fire trench (m; < 0: behind the line, our side)
const OLD_TRENCH_S := 520.0  # the old overrun trench out in no man's land

static var has := false
static var pts := PackedVector2Array()
static var cum := PackedFloat32Array()  # along-line distance at each point
static var fwd := Vector2(0, -1)  # toward the enemy
static var trench := true  # the painted fire trench at the line (false: the mission's Defences build one)
## THE WRECKED COUNTRY (a zone's "front_band": {"deep": k}; the Developer 2026-11-27: "beyond the front line, its bombed out,
## forests bare, land pitted and cratered, towns and roads destroyed, landscape wrecked"): 0 the band thins out over a few
## kilometres on the enemy's side as ever; k > 0: it never drops under k there, all the way to the map's edge.
static var deep := 0.0
static var source := ""
static var _key := ""
static var _for := ""
static var _frame := -1  # (what ensure() was last run for: zone, version, mission)


## Work the line out for the loaded zone and the running mission (cheap; cached per zone + mission).
## mission: the mission's data (main.gd mission_data); null: looked up on the running scene.
static func ensure(mission = null) -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return  # (a loading worker, GroundDetail / FarmItems: reads what the main thread ensured before it started)
	if mission == null and Engine.get_process_frames() == _frame and _for != "":
		return  # (asked many times a frame while things are built: looked up once)
	_frame = Engine.get_process_frames()
	if mission == null:
		mission = {}
		var ml := Engine.get_main_loop()
		if ml is SceneTree and (ml as SceneTree).current_scene != null:
			var cs := (ml as SceneTree).current_scene
			if "mission_data" in cs and cs.get("mission_data") is Dictionary:
				mission = cs.get("mission_data")
	var md: Dictionary = mission if mission is Dictionary else {}
	var who := "%s|%d|%s|%d" % [Terrain.zone, Terrain.loaded_version, String(md.get("id", "")), md.get("defences", {}).hash() if md.get("defences") is Dictionary else 0]
	if who == _for:
		return
	_for = who
	has = false
	pts = PackedVector2Array()
	trench = true
	source = ""
	deep = 0.0
	var zfb = Terrain.zone_data.get("front_band")
	if zfb is Dictionary:
		deep = clampf(float(zfb.get("deep", 0.0)), 0.0, 1.0)
	if Terrain.zone == "" or Terrain.zone_map.is_empty() or "--front-band=off" in OS.get_cmdline_user_args() \
			or (zfb is bool and zfb == false):  # (a zone with no war-torn band: the Hive's bare rock)
		_finish()
		return
	# The mission's own band ("front_band": {"line": [[x, z], ...], "front": [dx, dz], "trench": bool}): FIREFLIES
	# (the Developer 2026-10-20): the war-torn ground at its FORWARD LINE north of the Kamiyama depot, where the
	# fighting was, not at the zone's front (the LAST LINE before the base). One band, the shader's cost as ever.
	var fb = md.get("front_band")
	if fb is Dictionary and fb.get("line") is Array:
		for q in fb["line"]:
			var v = _v2(q)
			if v != null:
				pts.append(v)
		var fdm = _v2(fb.get("front", [0, -1]))
		fwd = (fdm as Vector2).normalized() if fdm != null and (fdm as Vector2).length() > 0.1 else Vector2(0, -1)
		trench = bool(fb.get("trench", true))
		source = "mission %s front_band" % String(md.get("id", "?"))
		if pts.size() < 2:
			pts = PackedVector2Array()
	# The mission's own trench line (its longest)
	var defs = md.get("defences")
	if defs is Dictionary and pts.is_empty():
		var lines: Array = []
		if defs.get("lines") is Array:
			lines = (defs["lines"] as Array).duplicate()
		if defs.get("line") is Array:
			lines.append(defs)
		var best := PackedVector2Array()
		var best_len := 0.0
		var best_dir := Vector2(0, -1)
		for L in lines:
			if not L is Dictionary or not L.get("line") is Array:
				continue
			var lp := PackedVector2Array()
			for q in L["line"]:
				var v = _v2(q)
				if v != null:
					lp.append(v)
			var ln := 0.0
			for i in lp.size() - 1:
				ln += lp[i].distance_to(lp[i + 1])
			if lp.size() >= 2 and ln > best_len:
				best = lp
				best_len = ln
				var d = _v2(L.get("front", [0, -1]))
				best_dir = (d as Vector2).normalized() if d != null and (d as Vector2).length() > 0.1 else Vector2(0, -1)
				if L.get("enemy") != null and _v2(L["enemy"]) != null:
					var mid := lp[lp.size() / 2]
					best_dir = ((_v2(L["enemy"]) as Vector2) - mid).normalized()
		if best_len > 300.0:
			pts = best
			fwd = best_dir
			trench = false
			source = "mission %s defences" % String(md.get("id", "?"))
	if pts.is_empty():
		var fr: Dictionary = SortieGen.roles(Terrain.zone).get("front", {})
		for q in fr.get("line", []):
			var v = _v2(q)
			if v != null:
				pts.append(v)
		if pts.is_empty() and fr.get("c") is Array:
			var c: Vector2 = _v2(fr["c"])
			var fd0 = _v2(fr.get("front_dir", [0, -1]))
			var r: Vector2 = (fd0 as Vector2).normalized().orthogonal() if fd0 != null else Vector2(1, 0)
			c += (fd0 as Vector2).normalized() * 350.0 if fd0 != null else Vector2.ZERO  # (c is 350 m behind the line)
			pts = PackedVector2Array([c - r * 1500.0, c + r * 1500.0])
		var fd = _v2(fr.get("front_dir", [0, -1]))
		fwd = (fd as Vector2).normalized() if fd != null and (fd as Vector2).length() > 0.1 else Vector2(0, -1)
		source = "zone %s front" % Terrain.zone
	if pts.size() >= 2:
		# order the points along the line (left to right facing the enemy), at most MAX_PTS
		var right := Vector2(-fwd.y, fwd.x)
		var arr := Array(pts)
		arr.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(right) < b.dot(right))
		if arr.size() > MAX_PTS:
			var keep := []
			for i in MAX_PTS:
				keep.append(arr[roundi(i * (arr.size() - 1) / float(MAX_PTS - 1))])
			arr = keep
		pts = PackedVector2Array(arr)
		has = true
	_finish()


static func _finish() -> void:
	cum = PackedFloat32Array()
	cum.resize(pts.size())
	var a := 0.0
	for i in pts.size():
		if i > 0:
			a += pts[i - 1].distance_to(pts[i])
		cum[i] = a
	_pf = Vector2(1.0e9, -1.0e9)
	for q in pts:
		_pf = Vector2(minf(_pf.x, q.dot(fwd)), maxf(_pf.y, q.dot(fwd)))
	_key = "none" if not has else "%s|%s|%s|%s%s" % [str(pts), str(fwd), trench, Terrain.zone, "|deep%.2f" % deep if deep > 0.0 else ""]
	if "--front-log" in OS.get_cmdline_user_args():
		LogBatch.out("FRONT BAND %s: %s, %d points, toward the enemy %s, painted trench %s" % [Terrain.zone, source if has else "none", pts.size(), fwd, trench])


## What the land use and the items were built for (FarmLand's bake key).
static func key() -> String:
	ensure()
	return _key


static func _v2(q):
	if q is Array and (q as Array).size() >= 2:
		return Vector2(float(q[0]), float(q[1]))
	if q is Dictionary and q.has("x"):
		return Vector2(float(q["x"]), float(q.get("z", q.get("y", 0.0))))
	if q is Vector2:
		return q
	return null


## The shader's uniforms: [fb_pts (PackedVector2Array of MAX_PTS), fb_cum (PackedFloat32Array),
## fb_k (x points, yz toward the enemy, w the painted trench)].
static func params() -> Array:
	ensure()
	var p := PackedVector2Array()
	var c := PackedFloat32Array()
	for i in MAX_PTS:
		var k := mini(i, maxi(pts.size() - 1, 0))
		p.append(pts[k] if not pts.is_empty() else Vector2.ZERO)
		c.append(cum[k] if not cum.is_empty() else 0.0)
	return [p, c, Vector4(pts.size() if has else 0, fwd.x, fwd.y, 1.0 if trench else 0.0)]


## Set a material's band uniforms (shaders/front_line.gdshaderinc: the ground, TREES PAINTERLY's
## dead trees). on: the band shown (fb_on; the A/B grabs' switch).
static func apply(mat: ShaderMaterial, on := true) -> void:
	var fp := params()
	mat.set_shader_parameter("fb_pts", fp[0])
	mat.set_shader_parameter("fb_cum", fp[1])
	mat.set_shader_parameter("fb_k", fp[2])
	mat.set_shader_parameter("fb_deep", deep)
	mat.set_shader_parameter("fb_on", 1.0 if on else 0.0)


## The ground's style_vnoise / style_hash (shaders/style.gdshaderinc), on the CPU.
static func _hash(x: float, y: float) -> float:
	var qx := fposmod(x * 0.1031, 1.0)
	var qy := fposmod(y * 0.1030, 1.0)
	var qz := fposmod(x * 0.0973, 1.0)
	var d := qx * (qy + 33.33) + qy * (qz + 33.33) + qz * (qx + 33.33)
	qx += d
	qy += d
	qz += d
	return fposmod((qx + qy) * qz, 1.0)


static func vnoise(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(ix, iy)
	var b := _hash(ix + 1.0, iy)
	var c := _hash(ix, iy + 1.0)
	var d := _hash(ix + 1.0, iy + 1.0)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


## Signed distance to the line (m; > 0 toward the enemy), the along-line distance (m from the first
## point; < 0 / > its length past the ends) and how far past an end (m, 0 inside): Vector3(s, t, e).
static func line_at(q: Vector2) -> Vector3:
	if not has:
		return Vector3(-1.0e6, 0.0, 0.0)
	var n := pts.size()
	var best := 1.0e12
	var s := 0.0
	var t := 0.0
	var e := 0.0
	for i in n - 1:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var L := maxf(ab.length(), 1.0)
		var u := (q - a).dot(ab) / (L * L)
		var lo := -1.0e6 if i == 0 else 0.0
		var hi := 1.0e6 if i == n - 2 else 1.0
		u = clampf(u, lo, hi)
		var c := a + ab * u
		var d := q.distance_squared_to(c)
		if d < best:
			best = d
			var dd := sqrt(d)
			s = dd if (q - c).dot(fwd) >= 0.0 else -dd
			t = cum[i] + u * L
			e = maxf(maxf(-u * L, 0.0), (u - 1.0) * L if i == n - 2 else 0.0)
	return Vector3(s, t, e)


## Could the band reach q at all? (a cheap bound on the signed distance, before line_at's segments)
static func near(q: Vector2) -> bool:
	if not has:
		return false
	var pf := q.dot(fwd)
	return pf > _pf.x - 1300.0 and (deep > 0.0 or pf < _pf.y + 4500.0)


static var _pf := Vector2.ZERO  # (the line's extent toward the enemy: min, max)


## 0..1 how torn up the ground is at q (the shader's fb_war). ensure() first (once: not per call).
static func war(q: Vector2) -> float:
	if not near(q):
		return 0.0
	var l := line_at(q)
	return war_from(q, l.x, l.z)


static func war_from(q: Vector2, s: float, e: float) -> float:
	if s < -1100.0 or (s > 4300.0 and deep <= 0.0):
		return 0.0
	var se := s + 300.0 * (vnoise(q.x / 520.0, q.y / 520.0) - 0.5) + 110.0 * (vnoise(q.x / 140.0 + 17.0, q.y / 140.0 + 17.0) - 0.5)
	var w := smoothstep(-700.0, -80.0, se) * 0.45 + smoothstep(-220.0, 160.0, se) * 0.55
	w *= maxf((1.0 - 0.6 * smoothstep(1100.0, 2200.0, se)) * (1.0 - smoothstep(2400.0, 3800.0, se)), deep)
	w *= 1.0 - 0.35 * smoothstep(500.0, 4000.0, e)
	return clampf(w * (0.8 + 0.4 * vnoise(q.x / 420.0 + 3.1, q.y / 420.0 + 3.1)), 0.0, 1.0)


## The world point s m from the line (> 0 toward the enemy) at t m along it (past the ends: on along
## the end segments).
static func at(t: float, s: float) -> Vector2:
	var i := _seg(t)
	var a := pts[i]
	var d := (pts[i + 1] - a).normalized()
	var nrm := d.orthogonal()
	if nrm.dot(fwd) < 0.0:
		nrm = -nrm
	return a + d * (t - cum[i]) + nrm * s


## The line's direction at t (left to right, facing the enemy).
static func dir_at(t: float) -> Vector2:
	var i := _seg(t)
	return (pts[i + 1] - pts[i]).normalized()


static func length() -> float:
	return cum[cum.size() - 1] if not cum.is_empty() else 0.0


static func _seg(t: float) -> int:
	var i := 0
	while i < pts.size() - 2 and t > cum[i + 1]:
		i += 1
	return i
