extends RefCounted
## (tests) --ceilfield=DIR[:every_s]: the laser ceiling as a field round the player, dumped as PNGs
## and an ASCII heightmap (CEILFIELD lines), every `every_s` s of mission time (default 90, at most
## MAX_DUMPS), plus a running jump log (CEILJUMP lines: the HUD's ceiling over the ground moving
## more than JUMP_M in one tick) and a transect along the player's heading (CEILTRANSECT: the
## steepest step between samples 10 m apart, and where the ground there is flat). Each PNG is three
## panels: the displayed (and AI) ceiling, the burn ceiling (where a Laser-class actually fires), and
## the ground; m over the ground, NOE posture. Colours: red 0 .. yellow 60 .. green 120 .. blue 240+,
## dark grey: no ceiling; white dots: the Laser-class (ringed: confirmed), cyan: the player.

const MAX_DUMPS := 5
const JUMP_M := 12.0
const NEAR_N := 129  # samples a side
const NEAR_SP := 50.0  # m between them (6.4 km)
const WIDE_N := 97
const WIDE_SP := 250.0  # (24 km)

static var _dir := ""
static var _every := 90.0
static var _next := 20.0
static var _n := 0
static var _prev := NAN
static var _tag := ""


static func arg() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ceilfield="):
			var v := a.substr(12)
			# (a Windows path has its own colon: the interval is the part after the LAST colon, if numeric)
			var c := v.rfind(":")
			if c > 2 and v.substr(c + 1).is_valid_float():
				_every = float(v.substr(c + 1))
				v = v.substr(0, c)
			_dir = v
		elif a.begins_with("--ceilfield-tag="):
			_tag = a.substr(16)
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)


static func on() -> bool:
	return _dir != ""


## Every tick from LaserNet.update_player (after the player's ceiling is worked out).
static func tick(L: LaserNet, p: PilotMech, t: float) -> void:
	if _dir == "" or not p.alive or p.phase != "mech":
		return
	var c := L.ceiling - p.ground_h
	if not is_nan(_prev) and not is_inf(c) and not is_inf(_prev) and absf(c - _prev) > JUMP_M:
		LogBatch.out("CEILJUMP %.1f %+.1f m in a tick (%.1f -> %.1f m over the ground) at (%.0f, %.0f) agl %.0f sites %d" % [t, c - _prev, _prev, c, p.pos.x, p.pos.z, p.agl, L.sites.size()])
	_prev = c
	if t < _next or _n >= MAX_DUMPS:
		return
	_next = t + _every
	if L.sites.is_empty() and not ("ops_ceiling" in L):
		return
	_n += 1
	var name := "%s%s_%d" % [_tag + "_" if _tag != "" else "", Game.mission_id, _n]
	var t0 := Time.get_ticks_msec()
	_dump(L, p, name + "_near", NEAR_N, NEAR_SP, true)
	_dump(L, p, name + "_wide", WIDE_N, WIDE_SP, false)
	_transect(L, p, name)
	LogBatch.out("CEILFIELD %s dumped in %d ms (t %.0f, pos %.0f, %.0f, agl %.0f, %d sites)" % [name, Time.get_ticks_msec() - t0, t, p.pos.x, p.pos.z, p.agl, L.sites.size()])


static func _shown(L: LaserNet, x: float, z: float, g: float) -> float:
	return float(L.feet_ceiling(x, z, LaserNet.body_top(1.0), g)[0])


static func _burn(L: LaserNet, x: float, z: float, g: float) -> float:
	if L.has_method("feet_burn"):
		return float(L.call("feet_burn", x, z, LaserNet.body_top(1.0), g)[0])
	return _shown(L, x, z, g)


static func _col(agl: float) -> Color:
	if is_inf(agl) or agl > 5000.0:
		return Color(0.18, 0.18, 0.2)
	var k := clampf(agl, 0.0, 240.0)
	if k < 60.0:
		return Color(1.0, k / 60.0, 0.0)
	if k < 120.0:
		return Color(1.0 - (k - 60.0) / 60.0, 1.0, 0.0)
	return Color(0.0, 1.0 - (k - 120.0) / 120.0 * 0.6, (k - 120.0) / 120.0)


static func _dump(L: LaserNet, p: PilotMech, name: String, n: int, sp: float, ascii: bool) -> void:
	var img := Image.create(n * 3 + 8, n, false, Image.FORMAT_RGB8)
	img.fill(Color(0, 0, 0))
	var half := (n - 1) * 0.5
	var shown := PackedFloat32Array()
	shown.resize(n * n)
	var gmin := INF
	var gmax := -INF
	var grounds := PackedFloat32Array()
	grounds.resize(n * n)
	var steep := 0
	var flat_steep := 0
	var worst := 0.0
	for j in n:
		for i in n:
			var x := p.pos.x + (i - half) * sp
			var z := p.pos.z + (j - half) * sp
			var g := Terrain.height(x, z)
			grounds[j * n + i] = g
			gmin = minf(gmin, g)
			gmax = maxf(gmax, g)
			var s := _shown(L, x, z, g) - g
			var b := _burn(L, x, z, g) - g
			shown[j * n + i] = s
			img.set_pixel(i, j, _col(s))
			img.set_pixel(n + 4 + i, j, _col(b))
	for j in n:
		for i in n:
			var g := grounds[j * n + i]
			var v := (g - gmin) / maxf(gmax - gmin, 1.0)
			img.set_pixel(2 * n + 8 + i, j, Color(v, v, v))
			# (steepness of the displayed ceiling against its neighbours, in the near view)
			if i > 0 and j > 0:
				var a := shown[j * n + i]
				var l := shown[j * n + i - 1]
				var u := shown[(j - 1) * n + i]
				if not is_inf(a) and not is_inf(l) and not is_inf(u) and a < 5000.0:
					var d := maxf(absf((a + g) - (l + grounds[j * n + i - 1])), absf((a + g) - (u + grounds[(j - 1) * n + i])))
					worst = maxf(worst, d)
					if d > sp * 0.5:
						steep += 1
						var dg := maxf(absf(g - grounds[j * n + i - 1]), absf(g - grounds[(j - 1) * n + i]))
						if dg < sp * 0.05:
							flat_steep += 1
	# The Laser-class and the player.
	for k in L.sites.size():
		var s: Vector3 = L.sites[k]
		var i := roundi((s.x - p.pos.x) / sp + half)
		var j := roundi((s.z - p.pos.z) / sp + half)
		var conf: bool = L.has_method("site_confirmed") and bool(L.call("site_confirmed", k))
		for panel in 2:
			for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				var q := Vector2i(i, j) + d
				if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n:
					img.set_pixel(q.x + panel * (n + 4), q.y, Color.WHITE)
			if conf:
				for a in 16:
					var q := Vector2i(i + roundi(cos(a * TAU / 16) * 3), j + roundi(sin(a * TAU / 16) * 3))
					if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n:
						img.set_pixel(q.x + panel * (n + 4), q.y, Color.MAGENTA)
	for panel in 3:
		for d in range(-3, 4):
			for e: Vector2i in [Vector2i(d, 0), Vector2i(0, d)]:
				var q := Vector2i(roundi(half), roundi(half)) + e
				img.set_pixel(q.x + panel * (n + 4), q.y, Color.CYAN)
	var big := img.duplicate() as Image
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	var path := _dir.path_join(name + ".png")
	big.save_png(path)
	LogBatch.out("CEILFIELD %s: %d x %d at %.0f m: steep steps (> %.0f m between neighbours) %d, of them on flat ground %d, worst %.0f m  -> %s" % [name, n, n, sp, sp * 0.5, steep, flat_steep, worst, path])
	if ascii:
		# 33 x 33 of the displayed ceiling (m over the ground / 10: 0-9, A = 100+, - none)
		var step := (n - 1) / 32
		for j in range(0, n, step):
			var row := ""
			for i in range(0, n, step):
				var v := shown[j * n + i]
				row += "-" if is_inf(v) or v > 5000.0 else ("#" if v >= 200.0 else ("A" if v >= 100.0 else str(clampi(int(v / 10.0), 0, 9))))
			LogBatch.out("CEILASCII " + row)


## Along the player's heading, 8 km at 10 m: the biggest step of the displayed ceiling between
## neighbours, and where the ground is flat (< 1 m between them).
static func _transect(L: LaserNet, p: PilotMech, name: String) -> void:
	var dir := Vector2(sin(p.yaw), cos(p.yaw)) * -1.0 if p.vel.length() < 5.0 else Vector2(p.vel.x, p.vel.z).normalized()
	var prev := NAN
	var pg := NAN
	var worst := 0.0
	var worst_flat := 0.0
	var big := 0
	var at := 0.0
	for k in 801:
		var d := -4000.0 + k * 10.0
		var x := p.pos.x + dir.x * d
		var z := p.pos.z + dir.y * d
		var g := Terrain.height(x, z)
		var c := _shown(L, x, z, g)
		if not is_nan(prev) and not is_inf(c) and not is_inf(prev):
			var st := absf(c - prev)
			if st > worst:
				worst = st
				at = d
			if absf(g - pg) < 1.0:
				worst_flat = maxf(worst_flat, st)
			if st > 8.0:
				big += 1
		prev = c
		pg = g
	LogBatch.out("CEILTRANSECT %s: 8 km at 10 m along the heading: worst step %.1f m (at %+.0f m), worst on flat ground %.1f m, steps > 8 m: %d" % [name, worst, at, worst_flat, big])
