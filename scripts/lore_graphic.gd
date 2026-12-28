class_name LoreGraphic
extends Control
## The ARCHIVE terminal's infographics, drawn in code in the HUD's cyan / amber: simple
## schematic diagrams that make one point each (sizes, the laser ceiling, the stances, the
## terrain assist's drop and catch ...). Static: redrawn only when the page changes.

const CYAN := Color(0.45, 0.85, 1.0)
const DIM := Color(0.2, 0.42, 0.6)
const AMBER := Color(1.0, 0.7, 0.25)
const RED := Color(1.0, 0.32, 0.27)
const GREEN := Color(0.45, 1.0, 0.6)
const BG := Color(0.02, 0.06, 0.11)

var kind := ""


func show_kind(k: String) -> void:
	kind = k
	visible = k != ""
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	for y in range(0, int(h), 4):
		draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.18))
	draw_rect(Rect2(Vector2.ZERO, size), DIM, false, 1.0)
	if has_method("_g_" + kind):
		call("_g_" + kind, w, h)


func _t(at: Vector2, s: String, col := CYAN, fs := 12) -> void:
	draw_string(Game.font, at, Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _tc(at: Vector2, s: String, col := CYAN, fs := 12) -> void:
	var tw := Game.font.get_string_size(Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(Game.font, at - Vector2(tw * 0.5, 0), Lang.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## A caste's name under a chart bar: its own "-CLASS" text in the language that's on (the short words DESTROYER, TANK and LASER
## are the ship's, the vehicles' and the beams' there, with their own translations); in English the short word, which fits.
func _tc_class(at: Vector2, key: String, col: Color, fs: int) -> void:
	var s := Lang.t(key)
	if s == key:
		s = key.trim_suffix("-CLASS")
	var tw := Game.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(Game.font, at - Vector2(tw * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _arrow(a: Vector2, b: Vector2, col: Color, wd := 2.0) -> void:
	draw_line(a, b, col, wd)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([b, b - d * 9 + n * 5, b - d * 9 - n * 5]), col)


## A little TSF silhouette (feet at `at`, height h). lean: radians forward (NOE).
func _tsf(at: Vector2, h: float, col: Color, lean := 0.0) -> void:
	var up := Vector2(sin(lean), -cos(lean))
	var side := Vector2(-up.y, up.x)
	var hip := at + up * h * 0.45
	var neck := at + up * h * 0.85
	draw_line(at + side * h * 0.12, hip, col, 3.0)
	draw_line(at - side * h * 0.12, hip, col, 3.0)
	draw_line(hip, neck, col, 5.0)
	draw_circle(neck + up * h * 0.08, h * 0.07, col)
	draw_line(neck - up * h * 0.05, neck - up * h * 0.05 + side * h * 0.22 - up * h * 0.25, col, 2.5)
	draw_line(neck - up * h * 0.05, neck - up * h * 0.05 - side * h * 0.22 - up * h * 0.25, col, 2.5)
	draw_rect(Rect2(hip - side * h * 0.02 - up * h * 0.02 + Vector2(-h * 0.1, -h * 0.06), Vector2(h * 0.2, h * 0.1)), col.darkened(0.3))  # jump units


# --- general lore ---

func _g_beta_sizes(w: float, h: float) -> void:
	var base := h - 34.0
	draw_line(Vector2(14, base), Vector2(w - 14, base), DIM, 1.0)
	var items := [["SOLDIER-CLASS", 2.8, CYAN], ["TANK-CLASS", 4.3, RED], ["LASER-CLASS", 5.5, AMBER], ["GRAPPLER", 15.9, CYAN], ["TSF", 18.4, GREEN], ["DESTROYER-CLASS", 20.2, CYAN], ["HVY LASER", 20.7, AMBER]]
	var k := (base - 30.0) / 21.0
	var x := 36.0
	var step := (w - 60.0) / items.size()
	for it in items:
		var hh: float = it[1] * k
		var col: Color = it[2]
		if it[0] == "TSF":
			_tsf(Vector2(x, base), hh, col)
		else:
			draw_rect(Rect2(x - 14, base - hh, 28, hh), Color(col, 0.35))
			draw_rect(Rect2(x - 14, base - hh, 28, hh), col, false, 1.0)
		_tc(Vector2(x, base - hh - 5), "%sm" % str(it[1]), col, 11)
		if String(it[0]).ends_with("-CLASS"):
			_tc_class(Vector2(x, base + 16), it[0], col, 10)
		else:
			_tc(Vector2(x, base + 16), it[0], col, 10)
		x += step
	_t(Vector2(14, 18), "BETA SIZE CHART  (heights, m)", AMBER, 13)
	_t(Vector2(14, h - 6), "Red/amber: kill first. Laser-class own the sky.", DIM, 11)


func _g_timeline(w: float, h: float) -> void:
	var y := h * 0.5
	draw_line(Vector2(20, y), Vector2(w - 20, y), CYAN, 2.0)
	var ev := [[0.06, "1958", "FIRST SIGN\nON MARS", CYAN], [0.24, "1967", "WAR ON\nTHE MOON", CYAN], [0.44, "1973", "KASHGAR\nLANDING", RED], [0.62, "1974+", "LASERS GROUND\nTHE AIR FORCES", AMBER], [0.82, "NOW", "EURASIA LOST,\nTHE FRONT HOLDS", GREEN]]
	var i := 0
	for e in ev:
		var x: float = 20.0 + (w - 40.0) * e[0]
		draw_circle(Vector2(x, y), 6.0, e[3])
		_tc(Vector2(x, y - 14 if i % 2 == 0 else y + 26), e[1], e[3], 13)
		var lines: PackedStringArray = String(e[2]).split("\n")
		for j in lines.size():
			_tc(Vector2(x, (y - 50 + j * 14) if i % 2 == 0 else (y + 44 + j * 14)), lines[j], DIM.lightened(0.3), 10)
		i += 1


func _g_hive(w: float, h: float) -> void:
	var g := 60.0
	draw_line(Vector2(10, g), Vector2(w - 10, g), AMBER, 2.0)
	var c := Vector2(w * 0.5, g)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 0), c + Vector2(-5, -46), c + Vector2(5, -46), c + Vector2(16, 0)]), Color(RED, 0.6))
	_t(c + Vector2(22, -30), "MONUMENT", RED, 11)
	for k in 5:
		var r := 30.0 + k * 26.0
		var yy := g + 20 + k * 30
		draw_arc(Vector2(c.x, yy), r, 0.0, PI, 24, Color(CYAN, 0.7 - k * 0.1), 1.5)
	draw_line(c, c + Vector2(0, h - g - 30), CYAN, 2.0)
	draw_circle(c + Vector2(0, h - g - 30), 14.0, Color(RED, 0.5))
	_t(c + Vector2(20, h - g - 26), "MAIN HALL", RED, 11)
	_t(Vector2(14, h - 10), "Shafts and drifts spiral down. Deeper = older, bigger, more BETA.", DIM.lightened(0.3), 11)


func _g_generations(w: float, h: float) -> void:
	var cols := [["1st GEN", "ARMOUR", "slow, heavy,\nbuilt to soak"], ["2nd GEN", "MOBILITY", "lighter,\ndodge, don't soak"], ["3rd GEN", "AGILITY", "avionics, data link,\nclose combat"]]
	var cw := (w - 40.0) / 3.0
	for i in 3:
		var x := 20.0 + cw * i + cw * 0.5
		var col: Color = [DIM.lightened(0.4), CYAN, GREEN][i]
		_tsf(Vector2(x, h - 70), 90.0 - i * 4.0, col)
		if i == 0:
			draw_rect(Rect2(x - 22, h - 150, 44, 50), Color(col, 0.25))
		_tc(Vector2(x, 22), cols[i][0], AMBER, 14)
		_tc(Vector2(x, h - 46), cols[i][1], col, 12)
		var lines: PackedStringArray = Lang.t(cols[i][2]).split("\n")
		for j in lines.size():
			_tc(Vector2(x, h - 30 + j * 13), lines[j], DIM.lightened(0.3), 10)
		if i < 2:
			_arrow(Vector2(x + cw * 0.3, h * 0.45), Vector2(x + cw * 0.7, h * 0.45), DIM)


func _g_laser_ceiling(w: float, h: float) -> void:
	var gy := h - 30.0
	var lx := w - 40.0
	draw_line(Vector2(10, gy), Vector2(w - 10, gy), AMBER, 2.0)
	draw_circle(Vector2(lx, gy - 4), 6.0, RED)
	_tc_class(Vector2(lx, gy + 18), "LASER-CLASS", RED, 11)
	# The envelope: height they reach at distance D (150 * (1 - e^(-D/1100))), shown out to 2.5 km.
	var pts := PackedVector2Array()
	var poly := PackedVector2Array([Vector2(lx, gy)])
	var km := (lx - 20.0) / 2.5
	for i in 41:
		var d := 2500.0 * i / 40.0
		var hh := 150.0 * (1.0 - exp(-d / 1100.0))
		var p := Vector2(lx - d / 1000.0 * km, gy - hh * (gy - 30.0) / 150.0)
		pts.append(p)
		poly.append(p)
	poly.append(Vector2(20, 22))
	poly.append(Vector2(lx, 22))
	draw_colored_polygon(poly, Color(RED, 0.18))
	draw_polyline(pts, RED, 2.0)
	_t(Vector2(24, 40), "SEEN: BEAM IN ~2.5 s", RED, 12)
	_t(Vector2(24, gy - 16), "SAFE BELOW THE CEILING", GREEN, 12)
	for d: float in [500.0, 1000.0, 2000.0]:
		var x := lx - d / 1000.0 * km
		var hh := 150.0 * (1.0 - exp(-d / 1100.0))
		draw_line(Vector2(x, gy), Vector2(x, gy + 5), DIM, 1.0)
		_tc(Vector2(x, gy + 18), "%.1f km" % (d / 1000.0), DIM.lightened(0.3), 10)
		_tc(Vector2(x, gy - hh * (gy - 30.0) / 150.0 - 6), "%d m" % roundi(hh), AMBER, 11)
	_tsf(Vector2(lx - 1.6 * km, gy - 14), 22.0, GREEN, 1.1)


## The Laserjagd attack profile, to scale: 0-20 km out from the nest on a square-root distance
## axis (so the near kilometres, where it's decided, get room), 0-200 m of height. The ceiling is
## the game's own (LaserNet): the firing envelope (LaserNet.curve) plus the
## curve of the Earth (D^2 / 2R) that hides you further out. The run starts 18.7 km out (the
## operation's start), in at NOE through the herd that screens the Laser-class; one that climbs
## is burned.
func _g_laserjagd(w: float, h: float) -> void:
	var gy := h - 40.0
	var lx := w - 46.0  # the nest
	var x0 := 46.0  # 20 km out
	var top := 34.0
	var dmax := 20000.0
	var hmax := 200.0
	var px := func(d: float) -> float: return lx - sqrt(d / dmax) * (lx - x0)
	var py := func(m: float) -> float: return gy - m / hmax * (gy - top)
	var ceil_at := func(d: float) -> float: return LaserNet.curve(d) + d * d / (2.0 * 6371000.0)
	# Height grid and labels.
	for m in [50, 100, 150, 200]:
		var y: float = py.call(float(m))
		draw_line(Vector2(x0, y), Vector2(lx, y), Color(DIM, 0.5), 1.0)
		_t(Vector2(6, y + 4), "%d m" % m, DIM.lightened(0.3), 10)
	# Distance ticks.
	for d in [0.5, 1.0, 2.0, 5.0, 10.0, 20.0]:
		var x: float = px.call(d * 1000.0)
		draw_line(Vector2(x, gy), Vector2(x, gy + 5), AMBER, 1.0)
		_tc(Vector2(x, gy + 16), ("%.1f km" % d) if d < 1.0 else ("%d km" % int(d)), AMBER, 10)
	draw_line(Vector2(x0 - 8, gy), Vector2(w - 10, gy), AMBER, 2.0)
	# The ceiling: everything above it is seen.
	var pts := PackedVector2Array()
	var poly := PackedVector2Array([Vector2(lx, gy)])
	for i in 81:
		var d := dmax * pow(i / 80.0, 2.0)
		var p := Vector2(px.call(d), py.call(minf(ceil_at.call(d), hmax)))
		pts.append(p)
		poly.append(p)
	poly.append(Vector2(x0, top))
	poly.append(Vector2(lx, top))
	draw_colored_polygon(poly, Color(RED, 0.16))
	draw_polyline(pts, RED, 2.0)
	_t(Vector2(px.call(1000.0) + 6, py.call(ceil_at.call(1000.0)) - 6), "~90 m AT 1 km", RED, 10)
	_t(Vector2(px.call(150.0) - 92, py.call(ceil_at.call(150.0)) - 10), "~20 m AT 150 m", RED, 10)
	_t(Vector2(px.call(15000.0) - 20, py.call(ceil_at.call(15000.0)) - 8), "150 m + THE CURVE OF THE EARTH", RED, 10)
	# The herd: from the nest out to where it engages (Swarm.ENGAGE_R), their cover and yours.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		var d := pow(rng.randf(), 1.6) * Swarm.ENGAGE_R
		draw_rect(Rect2(px.call(d), gy - rng.randf_range(3, 8), 4, 3), Color(CYAN, 0.45))
	_tc(Vector2(px.call(1200.0), gy + 30), "THE HERD: 0-2.6 km (THEIR COVER, AND YOURS)", CYAN, 10)
	for k in 3:
		draw_circle(Vector2(lx - 8 + k * 7, gy - 3), 3.5, RED)
	_tc(Vector2(lx - 4, gy - 22), "LASER-CLASS", RED, 10)
	# NOE band and the run in from 18.7 km.
	draw_rect(Rect2(Vector2(x0, py.call(20.0)), Vector2(lx - x0, py.call(5.0) - py.call(20.0))), Color(GREEN, 0.14))
	var run := PackedVector2Array()
	for i in 21:
		var d := 18700.0 * pow(1.0 - i / 20.0, 2.0) + 60.0
		run.append(Vector2(px.call(d), py.call(10.0 + 4.0 * sin(i * 1.3))))
	draw_polyline(run.slice(0, run.size() - 1), GREEN, 2.0)
	_arrow(run[run.size() - 2], run[run.size() - 1], GREEN, 2.0)
	_tsf(Vector2(px.call(18700.0), py.call(8.0)), 16.0, GREEN, 1.1)
	_t(Vector2(px.call(18700.0) - 10, py.call(20.0) - 6), "RUN IN: 18.7 km AT NOE, 5-20 m", GREEN, 10)
	# The one that climbed: 3 km out, up past the ceiling.
	var c := Vector2(px.call(3000.0), py.call(ceil_at.call(3000.0) + 25.0))
	_arrow(Vector2(px.call(3400.0), py.call(12.0)), c, AMBER, 1.5)
	draw_line(Vector2(lx, gy - 4), c, Color(RED, 0.9), 2.0)
	draw_circle(c, 6.0, Color(RED, 0.7))
	_t(c + Vector2(10, -6), "CLIMBED: BURNED", RED, 11)
	_t(Vector2(14, 18), "LASERJAGD: THE ATTACK PROFILE", AMBER, 13)
	_t(Vector2(w - 250, 18), "HEIGHT EXAGGERATED; DISTANCE ON A ROOT SCALE", DIM.lightened(0.3), 9)


## The Laserjagd from a desperate expedient to doctrine.
func _g_laserjagd_doctrine(w: float, h: float) -> void:
	var y := h * 0.5
	draw_line(Vector2(20, y), Vector2(w - 20, y), CYAN, 2.0)
	var ev := [[0.08, "1974+", "NO AIR COVER\nOVER EUROPE", AMBER], [0.32, "EARLY 80s", "EASTERN FRONT\nUNITS GO IN LOW", RED], [0.56, "MID 80s", "WRITTEN INTO\nTHE MANUALS", CYAN], [0.8, "LATER", "IMPERIAL JAPANESE\nFORCES ADOPT IT", GREEN]]
	var i := 0
	for e in ev:
		var x: float = 20.0 + (w - 40.0) * e[0]
		draw_circle(Vector2(x, y), 6.0, e[3])
		_tc(Vector2(x, y - 14 if i % 2 == 0 else y + 26), e[1], e[3], 13)
		var lines: PackedStringArray = String(e[2]).split("\n")
		for j in lines.size():
			_tc(Vector2(x, (y - 50 + j * 14) if i % 2 == 0 else (y + 44 + j * 14)), lines[j], DIM.lightened(0.3), 10)
		i += 1
	_t(Vector2(14, 18), "THE LASERJAGD BECOMES DOCTRINE", AMBER, 13)
	_t(Vector2(14, h - 8), "A flight in at full strength was lucky to come home at half.", RED, 11)


func _g_suit(w: float, h: float) -> void:
	var c := Vector2(w * 0.32, h * 0.5)
	draw_circle(c + Vector2(0, -78), 16.0, Color(CYAN, 0.4))
	draw_rect(Rect2(c + Vector2(-26, -60), Vector2(52, 70)), Color(CYAN, 0.3))
	draw_rect(Rect2(c + Vector2(-22, 10), Vector2(18, 70)), Color(CYAN, 0.3))
	draw_rect(Rect2(c + Vector2(4, 10), Vector2(18, 70)), Color(CYAN, 0.3))
	draw_rect(Rect2(c + Vector2(-26, -60), Vector2(52, 26)), Color(AMBER, 0.6))
	var notes := [["HEAD UNIT: retinal projector", Vector2(0, -78)], ["ARMOUR PLATES", Vector2(20, -50)], ["PRESSURE LAYER: g-load", Vector2(24, -10)], ["LIFE SUPPORT", Vector2(18, 40)]]
	var y := 36.0
	for n in notes:
		var to: Vector2 = c + n[1]
		draw_line(to, Vector2(w * 0.55, y - 4), DIM, 1.0)
		_t(Vector2(w * 0.55 + 6, y), n[0], CYAN, 12)
		y += 46.0


func _g_factions(w: float, h: float) -> void:
	var fs := [["UN", "joint war effort", CYAN], ["IMPERIAL JAPAN", "eastern front line", RED], ["UNITED STATES", "most TSFs, most money", AMBER], ["EAST / EUROPE", "fighting in exile", GREEN]]
	var bw := (w - 50.0) / 2.0
	for i in 4:
		var r := Rect2(Vector2(20 + (i % 2) * (bw + 10), 20 + (i / 2) * ((h - 50) / 2.0 + 10)), Vector2(bw, (h - 50) / 2.0))
		draw_rect(r, Color(fs[i][2], 0.12))
		draw_rect(r, fs[i][2], false, 1.5)
		_tc(r.get_center() + Vector2(0, -4), fs[i][0], fs[i][2], 14)
		_tc(r.get_center() + Vector2(0, 16), fs[i][1], DIM.lightened(0.3), 11)


# --- game lore ---

func _g_stance(w: float, h: float) -> void:
	var gy := h - 40.0
	draw_line(Vector2(10, gy), Vector2(w - 10, gy), AMBER, 2.0)
	draw_line(Vector2(w * 0.5, 20), Vector2(w * 0.5, h - 10), DIM, 1.0)
	_tsf(Vector2(w * 0.25 - 20, gy - 30), 70.0, CYAN, 1.2)
	_arrow(Vector2(w * 0.25 - 60, gy - 60), Vector2(w * 0.25 + 70, gy - 60), CYAN)
	_tc(Vector2(w * 0.25, 26), "NOE FLIGHT", AMBER, 15)
	_tc(Vector2(w * 0.25, gy + 18), "fast, low, getting there", DIM.lightened(0.3), 11)
	_tsf(Vector2(w * 0.75, gy), 110.0, GREEN)
	_arrow(Vector2(w * 0.75 + 40, gy - 20), Vector2(w * 0.75 + 40, gy - 80), GREEN)
	_tc(Vector2(w * 0.75, 26), "JUMP MODE", AMBER, 15)
	_tc(Vector2(w * 0.75, gy + 18), "legs, units, hops: fighting", DIM.lightened(0.3), 11)
	_tc(Vector2(w * 0.5, h * 0.5), "CTRL", AMBER, 16)


func _g_hover(w: float, h: float) -> void:
	var gy := h - 30.0
	draw_line(Vector2(10, gy), Vector2(w - 10, gy), AMBER, 2.0)
	var band := gy - 26.0
	draw_rect(Rect2(10, band, w - 20, gy - band), Color(GREEN, 0.12))
	_t(Vector2(w - 160, band - 4), "4 m: lasers ignore", GREEN, 11)
	var pts := PackedVector2Array()
	for i in 61:
		var t := i / 60.0
		var x := 30.0 + (w - 60.0) * t
		var hgt := 0.0  # px above the ground: a jump, the fall, the catch at 4 m
		if t < 0.45:
			hgt = 120.0 * sin(PI * t / 0.56)
		elif t < 0.62:
			hgt = lerpf(120.0 * sin(PI * 0.45 / 0.56), 13.0, smoothstep(0.0, 1.0, (t - 0.45) / 0.17))
		else:
			hgt = 13.0 + sin(t * 30.0) * 1.2
		var y := gy - hgt
		pts.append(Vector2(x, y))
	draw_polyline(pts, CYAN, 2.0)
	_t(Vector2(40, 30), "JUMP", CYAN, 12)
	_t(Vector2(w * 0.43, gy - 80), "FALL (1 g)", AMBER, 12)
	_t(Vector2(w * 0.56, band - 24), "UNITS CATCH YOU", CYAN, 12)
	_tsf(Vector2(w * 0.8, band + 10.0), 40.0, GREEN)
	_t(Vector2(14, 16), "X: TERRAIN ASSIST", AMBER, 13)


func _g_dashes(w: float, h: float) -> void:
	var c := Vector2(w * 0.5, h * 0.55)
	_tsf(c + Vector2(0, 30), 60.0, GREEN)
	_arrow(c, c + Vector2(-150, 0), CYAN, 3.0)
	_arrow(c, c + Vector2(150, 0), CYAN, 3.0)
	_arrow(c + Vector2(0, 10), c + Vector2(0, 80), CYAN, 3.0)
	_arrow(c + Vector2(0, -40), c + Vector2(0, -95), AMBER, 3.0)
	_tc(c + Vector2(-150, -10), "A + SPACE", CYAN, 12)
	_tc(c + Vector2(150, -10), "D + SPACE", CYAN, 12)
	_tc(c + Vector2(60, 70), "S + SPACE", CYAN, 12)
	_tc(c + Vector2(0, -100), "W + SPACE: CLIMB", AMBER, 12)
	_t(Vector2(14, 18), "DASH ~85 m    Q / E: HOP / JINK", DIM.lightened(0.3), 12)


func _g_heat(w: float, h: float) -> void:
	_t(Vector2(20, 26), "HEAT", AMBER, 14)
	var r := Rect2(20, 36, w - 40, 26)
	draw_rect(r, Color(0, 0, 0, 0.4))
	draw_rect(Rect2(r.position, Vector2(r.size.x * 0.82, r.size.y)), Color(1.0, 0.45, 0.2, 0.75))
	draw_line(Vector2(r.position.x + r.size.x * 0.35, r.position.y - 4), Vector2(r.position.x + r.size.x * 0.35, r.end.y + 4), CYAN, 2.0)
	_t(Vector2(r.position.x + r.size.x * 0.35 + 4, r.end.y + 16), "boost back on below a third", CYAN, 11)
	_t(Vector2(r.end.x - 110, r.position.y - 4), "100: OVERHEAT", RED, 11)
	_t(Vector2(20, 120), "PROPELLANT", AMBER, 14)
	var p := Rect2(20, 130, w - 40, 26)
	draw_rect(p, Color(0, 0, 0, 0.4))
	draw_rect(Rect2(p.position, Vector2(p.size.x * 0.46, p.size.y)), Color(CYAN, 0.7))
	_t(Vector2(20, 180), "burned by: hover, pushing, dashes, climbs", DIM.lightened(0.3), 11)
	_t(Vector2(20, 198), "no resupply: walk when you can", DIM.lightened(0.3), 11)
	_t(Vector2(20, h - 12), "~6 s of SHIFT boost = overheat", AMBER, 11)


func _g_weapons(w: float, h: float) -> void:
	var c := Vector2(w * 0.3, h * 0.62)
	_tsf(c + Vector2(0, 60), 130.0, CYAN)
	draw_rect(Rect2(c + Vector2(-58, -16), Vector2(16, 34)), AMBER)
	draw_rect(Rect2(c + Vector2(42, -16), Vector2(16, 34)), AMBER)
	draw_rect(Rect2(c + Vector2(-34, -90), Vector2(10, 30)), RED)
	draw_rect(Rect2(c + Vector2(24, -90), Vector2(10, 30)), RED)
	_t(Vector2(w * 0.55, 40), "LMB / RMB: 36 mm RIFLES", AMBER, 13)
	_t(Vector2(w * 0.55, 66), "T: PINTLES out / in", RED, 13)
	_t(Vector2(w * 0.55, 88), "R: RELOAD  (2000 rds, 1 spare mag a hip)", AMBER, 12)
	_t(Vector2(w * 0.55, 108), "1: ARMS  SAFE / ARMED", CYAN, 13)
	_t(Vector2(w * 0.55, 134), "2: PINTLES  SAFE / ARMED", CYAN, 13)
	_t(Vector2(w * 0.55, 176), "arms safe + pintles out", DIM.lightened(0.3), 11)
	_t(Vector2(w * 0.55, 192), "= pintles only", DIM.lightened(0.3), 11)


func _g_chaff(w: float, h: float) -> void:
	var gy := h - 30.0
	draw_line(Vector2(10, gy), Vector2(w - 10, gy), AMBER, 2.0)
	var lp := Vector2(w - 40, gy - 4)
	draw_circle(lp, 6.0, RED)
	var cc := Vector2(w * 0.55, gy - 80)
	for i in 14:
		var a := i * 2.4
		draw_circle(cc + Vector2(cos(a) * (10 + i * 3.5), sin(a) * (6 + i * 2.0)), 14.0 - i * 0.5, Color(0.8, 0.85, 0.9, 0.18))
	draw_line(lp, cc + Vector2(30, 4), RED, 2.0)
	for i in 5:
		draw_line(cc + Vector2(-10, 0), cc + Vector2(-40, -20 + i * 10), Color(RED, 0.25), 1.0)
	_tsf(Vector2(w * 0.18, gy - 60), 26.0, GREEN, 1.1)
	_tc(cc + Vector2(0, -50), "CHAFF CLOUD", CYAN, 12)
	_t(Vector2(14, 18), "Y: one load   grows ~18 s, lasts ~1 min", AMBER, 12)
	_t(Vector2(14, h - 8), "beams diffuse in it: the sky behind is yours", DIM.lightened(0.3), 11)


func _g_last_resort(w: float, h: float) -> void:
	var steps := [["K", "arm"], ["K", "confirm"], ["5 s", "countdown"], ["BOOM", "75 m"]]
	var x := 30.0
	for i in steps.size():
		var r := Rect2(x, 40, 76, 50)
		draw_rect(r, Color(RED, 0.15))
		draw_rect(r, RED, false, 1.5)
		_tc(r.get_center() + Vector2(0, 2), steps[i][0], AMBER, 16)
		_tc(r.get_center() + Vector2(0, 40), steps[i][1], DIM.lightened(0.3), 11)
		if i < steps.size() - 1:
			_arrow(Vector2(x + 80, 65), Vector2(x + 100, 65), DIM)
		x += 104.0
	_t(Vector2(30, 160), "J: EJECT  (self-destruct running, or crippled)", CYAN, 13)
	_arrow(Vector2(60, 200), Vector2(200, 180), CYAN)
	_t(Vector2(210, 200), "the pod lands... in the swarm", RED, 12)


func _g_wing(w: float, h: float) -> void:
	var c := Vector2(w * 0.5, h * 0.55)
	var pos := [Vector2(0, -40), Vector2(-90, 20), Vector2(90, 20), Vector2(0, 70)]
	var names := ["01  YOU / HUMAN", "02  KAGARI", "03  TSUKIKAGE", "04  HAYABUSA"]
	for i in 4:
		var p: Vector2 = c + pos[i]
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(9, 8), p + Vector2(-9, 8)]), GREEN if i == 0 else CYAN)
		_tc(p + Vector2(0, 24), names[i], AMBER if i == 0 else CYAN, 11)
	_t(Vector2(14, 18), "A WING = 4 TSFs. Humans first; AI fills the rest.", AMBER, 12)


func _g_flow(w: float, h: float) -> void:
	var st := ["BOARD", "PRIME", "BRIEFING", "READY", "SORTIE", "BACK"]
	var bw := (w - 30.0) / st.size()
	for i in st.size():
		var r := Rect2(15 + i * bw + 4, 40, bw - 14, 36)
		draw_rect(r, Color(CYAN, 0.12))
		draw_rect(r, CYAN, false, 1.0)
		_tc(r.get_center() + Vector2(0, 5), st[i], CYAN, 11)
		if i < st.size() - 1:
			_arrow(Vector2(r.end.x, 58), Vector2(r.end.x + 10, 58), DIM)
	var kia := Rect2(w * 0.55, 120, w * 0.4, 50)
	draw_rect(kia, Color(RED, 0.12))
	draw_rect(kia, RED, false, 1.0)
	_tc(kia.get_center() + Vector2(0, -4), "KIA: PERMADEATH", RED, 13)
	_tc(kia.get_center() + Vector2(0, 14), "room sealed, name on the wall", DIM.lightened(0.3), 10)
	_arrow(Vector2(15 + 4.5 * bw, 80), Vector2(kia.position.x + 30, kia.position.y), RED)
	_t(Vector2(20, h - 12), "SIM missions can't kill you.", GREEN, 12)


func _g_keyboard(w: float, h: float) -> void:
	var u := minf((w - 30.0) / 13.0, 30.0)
	var o := Vector2(15, 18)
	var rows := [
		[[0.0, "1", AMBER], [1.0, "2", AMBER]],
		[[0.5, "Q", CYAN], [1.5, "W", GREEN], [2.5, "E", CYAN], [3.5, "R", AMBER], [4.5, "T", RED], [5.5, "Y", CYAN], [7.5, "J", RED], [8.5, "K", RED]],
		[[0.75, "A", GREEN], [1.75, "S", GREEN], [2.75, "D", GREEN]],
		[[0.0, "SHFT", AMBER], [1.25, "", DIM], [2.25, "X", CYAN], [3.25, "C", CYAN], [4.25, "V", CYAN]],
		[[0.0, "CTRL", AMBER], [2.0, "SPACE", CYAN]],
	]
	for ri in rows.size():
		for k in rows[ri]:
			var kw := u * (1.6 if String(k[1]).length() > 2 and k[1] != "SPACE" else (4.0 if k[1] == "SPACE" else 0.9))
			var r := Rect2(o + Vector2(k[0] * u, ri * u * 1.05), Vector2(kw, u * 0.9))
			if k[1] == "":
				continue
			draw_rect(r, Color(k[2], 0.15))
			draw_rect(r, k[2], false, 1.0)
			_tc(r.get_center() + Vector2(0, 4), k[1], k[2], 11)
	var lx := o.x + u * 9.6
	var notes := ["WASD move", "SPACE / C up, down", "CTRL stance", "SHIFT boost", "X terrain assist", "Q E roll, hop", "V look  F3 chase", "T pintles  1 2 safe", "R reload  Y chaff", "K K destruct  J eject"]
	for i in notes.size():
		_t(Vector2(lx, 22 + i * 18), notes[i], CYAN if i % 2 == 0 else AMBER, 11)
