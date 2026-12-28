class_name ChibiCoat
## THE OFFICER'S GREATCOAT (the Developer 2026-10-29, Kurenai: "try a hanging open officers great coat like pic attached",
## her portrait): a long navy coat worn open over the hardsuit, built like the refined chibi's other clothes (Chibi's
## mesh builder, on its own pivots): the body round the torso, open down the front; its skirts from the hips to just
## above the knee, open in front and parting wider at the hem; sleeves over the arms with gold cuffs; gold edging down
## the fronts and round the hem; turned-back lapels; gold-striped epaulettes on the shoulders (the hardsuit's
## pauldrons left off under it). look["coat"]: {"col", "gold", "lining"} (any left out: navy, gold, a darker navy).
## Chibi._build calls build() when the look has a "coat".

const N := 28  # segments round the coat
const P := 2.3  # the superellipse power (Chibi.ROUND_P: the body's own round)


static func build(c: Chibi) -> void:
	var cd: Dictionary = c.look.get("coat", {}) if c.look.get("coat") is Dictionary else {}
	var col := Chibi._col(cd.get("col"), Color("#1c2238"))
	var gold := Chibi._col(cd.get("gold"), Color("#c9a24a"))
	var lining := Chibi._col(cd.get("lining"), Color("#121626"))
	var B: Dictionary = c._B
	var tor: Array = B["torso"]
	var top_y := float((tor[tor.size() - 1] as Array)[0])
	# --- the body: round the torso from the waist to the shoulders, open in front (narrow at the collar, wider down)
	var m := Chibi.MB.new()
	var rings := []
	for q in tor:
		if float(q[0]) >= 0.03:
			rings.append(Chibi._grown(q, 0.011))
	rings.append(Chibi._grown(Chibi._sec_at(tor, top_y), 0.009))
	_shell(m, rings, func(y): return lerpf(0.62, 0.3, clampf((y - 0.03) / (top_y - 0.03), 0.0, 1.0)), col, lining, gold)
	# the lapels: a turned-back flap each side of the opening, on the chest
	for side: float in [-1.0, 1.0]:
		var s_top: Array = Chibi._sec_at(tor, top_y - 0.012)
		var s_low: Array = Chibi._sec_at(tor, top_y - 0.1)
		var a := _pt(s_top, 0.3 * side, 0.013)
		var b := _pt(s_low, 0.6 * side, 0.013)
		var d := _pt(s_top, 0.75 * side, 0.013)
		m.tri(a, b, d, col.lightened(0.06), Vector3(side * 0.3, 0.1, -1))
		m.tri(a, b, d, col.lightened(0.06), Vector3(-side * 0.3, -0.1, 1))
		_strip(m, a, b, 0.004, gold, Vector3(side * 0.3, 0, -1))
	# the epaulettes: a navy board on each shoulder, three gold stripes and a gold edge
	var sx: float = B["sh_x"]
	var sy: float = B["sh_y"]
	for side: float in [-1.0, 1.0]:
		var cx := side * sx * 0.78
		m.box(Vector3(cx - 0.03, sy + 0.012, -0.022), Vector3(cx + 0.03, sy + 0.02, 0.026), col.lightened(0.04))
		for k in 3:
			var x0 := cx + side * (0.006 + 0.008 * k)
			m.box(Vector3(minf(x0, x0 + side * 0.004), sy + 0.0205, -0.02), Vector3(maxf(x0, x0 + side * 0.004), sy + 0.022, 0.024), gold)
	m.commit(c.torso, c, "coat")
	# --- the skirts: from the waist down to just above the knee, flaring, open in front and parting wider at the hem
	m = Chibi.MB.new()
	var w0: Array = Chibi._grown(Chibi._sec_at(tor, 0.03), 0.011)
	var hem := -0.02 - float(B["thigh"]) * 0.85
	var sk := []
	for k in 5:
		var t := k / 4.0
		var y := lerpf(0.03, hem, t)
		var fl := 1.0 + 0.42 * t * t
		sk.append([y, float(w0[1]) * fl, float(w0[2]) * (1.0 + 0.3 * t * t), float(w0[3]) + 0.004 * t])
	sk.reverse()  # (bottom up, as the torso's)
	_shell(m, sk, func(y): return lerpf(0.62, 1.05, clampf((0.03 - y) / (0.03 - hem), 0.0, 1.0)), col, lining, gold, true)
	m.commit(c.hips, c, "coat_skirt")
	# --- the sleeves: over the upper arm and the forearm, a gold cuff at the wrist
	var aw: float = B["arm_w"]
	var up: float = B["upper"]
	var fo: float = B["fore"]
	for side: float in [-1.0, 1.0]:
		m = Chibi.MB.new()
		Chibi._loft(m, Chibi._scaled([[-up - 0.006, 0.07, 0.074], [-up * 0.4, 0.078, 0.082], [0.0, 0.086, 0.09], [0.028, 0.08, 0.084]], aw), col, false, 2)
		m.commit(c.arm_l if side < 0 else c.arm_r, c, "coat_sleeve")
		m = Chibi.MB.new()
		var fs := Chibi._scaled([[-fo + 0.018, 0.074, 0.078, -0.002], [-fo * 0.45, 0.07, 0.074, -0.002], [0.016, 0.072, 0.076]], aw)
		Chibi._loft(m, fs, col, false, 0)
		Chibi._loft(m, Chibi._scaled([[-fo + 0.016, 0.078, 0.082, -0.002], [-fo + 0.03, 0.078, 0.082, -0.002]], aw), gold, false, 0)
		m.commit(c.elbow_l if side < 0 else c.elbow_r, c, "coat_cuff")


## A point on section s (y, width, depth, z offset) at angle `a` from the front (0 = dead ahead, -Z), pushed out by g.
static func _pt(s: Array, a: float, g := 0.0) -> Vector3:
	var t := PI * 1.5 + a
	var cs := cos(t)
	var sn := sin(t)
	var cz: float = s[3] if s.size() > 3 else 0.0
	return Vector3((float(s[1]) * 0.5 + g) * signf(cs) * pow(absf(cs), 2.0 / P), float(s[0]),
		cz + (float(s[2]) * 0.5 + g) * signf(sn) * pow(absf(sn), 2.0 / P))


## A coat panel through the rings (bottom up), round from one side of the front opening to the other: the cloth outside,
## the lining inside, a gold edge down each front (and round the bottom, `hem`). gap(y): the opening's half-angle.
static func _shell(m: Chibi.MB, rings: Array, gap: Callable, col: Color, lining: Color, gold: Color, hem := false) -> void:
	for k in rings.size() - 1:
		var ra: Array = rings[k]
		var rb: Array = rings[k + 1]
		var ga: float = gap.call(float(ra[0]))
		var gb: float = gap.call(float(rb[0]))
		for i in N:
			var ta := lerpf(ga, TAU - ga, float(i) / N)
			var ta1 := lerpf(ga, TAU - ga, float(i + 1) / N)
			var tb := lerpf(gb, TAU - gb, float(i) / N)
			var tb1 := lerpf(gb, TAU - gb, float(i + 1) / N)
			var p0 := _pt(ra, ta)
			var p1 := _pt(ra, ta1)
			var p2 := _pt(rb, tb1)
			var p3 := _pt(rb, tb)
			var mid := (p0 + p1 + p2 + p3) * 0.25
			var cz: float = ra[3] if ra.size() > 3 else 0.0
			var out := Vector3(mid.x, 0, mid.z - cz)
			m.face(p0, p1, p2, p3, col, out)
			m.face(p0, p1, p2, p3, lining, -out)
		# the gold edges down the two fronts
		for e: float in [ga, TAU - ga]:
			var eb: float = gb if e == ga else TAU - gb
			var a0 := _pt(ra, e, 0.0012)
			var b0 := _pt(rb, eb, 0.0012)
			var ins := 0.07 if e == ga else -0.07
			var a1 := _pt(ra, e + ins, 0.0012)
			var b1 := _pt(rb, eb + ins, 0.0012)
			var o := Vector3(a0.x, 0, a0.z)
			m.face(a0, a1, b1, b0, gold, o)
			m.face(a0, a1, b1, b0, gold, -o)
	if hem:  # round the bottom edge, inside and out
		var r0: Array = rings[0]
		var g0: float = gap.call(float(r0[0]))
		var r1: Array = [float(r0[0]) + 0.012, r0[1], r0[2], r0[3] if r0.size() > 3 else 0.0]
		for i in N:
			var ta := lerpf(g0, TAU - g0, float(i) / N)
			var ta1 := lerpf(g0, TAU - g0, float(i + 1) / N)
			var p0 := _pt(r0, ta, 0.0012)
			var p1 := _pt(r0, ta1, 0.0012)
			var p2 := _pt(r1, ta1, 0.0012)
			var p3 := _pt(r1, ta, 0.0012)
			var o := Vector3(p0.x, 0, p0.z)
			m.face(p0, p1, p2, p3, gold, o)
			m.face(p0, p1, p2, p3, gold, -o)


## A thin flat strip from a to b, `w` wide (the lapel's gold edge).
static func _strip(m: Chibi.MB, a: Vector3, b: Vector3, w: float, col: Color, out: Vector3) -> void:
	var side := (b - a).cross(out).normalized() * w * 0.5
	m.face(a - side, a + side, b + side, b - side, col, out)
	m.face(a - side, a + side, b + side, b - side, col, -out)
