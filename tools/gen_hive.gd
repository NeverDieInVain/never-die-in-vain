extends SceneTree
## THE HIVE ZONE (docs/maps/hive_plan.md): bakes data/zones/hive_h.bin / hive_map.bin / hive_paint.bin /
## hive_points.json from the "hive" block of data/zones/hive.json. Terrain version 1 only (no relief overlay: there
## is nothing to erode; the BETA have planed it). Deterministic from the JSON and its seed.
##
##   godot --headless --path . -s tools/gen_hive.gd -- [--zone=hive] [--preview=C:/path/top.png]
##
## --zone= picks the zone (data/zones/<zone>.json, its bins and points <zone>_*): "hive" (the inland Hive, the default)
## or "hive_naval" (THE NAVAL HIVE, the Developer 2026-11-03: the same ground with a sea frontage to the south, room for
## the fleet: the zone's "sea" level and the hive block's "coast", the last pass below).
##
## The ground, in order:
##   the plain     the zone's "plain" height, a broad +-4 m undulation, and the scour: long parallel grooves
##                 (+-1.1 m, ~150 m apart, the direction wandering) where the rock was planed
##   the benches   a vast open pit: the plain steps UP away from the Hive in ragged benches ("terraces": a steep
##                 riser of "rise" m every "every" m from "from_r" out), the only long cover on the plain
##   buttes        the last stumps of the original hills at the corners, cut into 4 terraced benches
##   rivers        two silted, dry old river beds: flat gravel floors, steep banks (generic: the map can be moved)
##   quarries      stepped pits (benches "bench" m wide, "step_h" m down each)
##   haul lanes    2.5 m deep, 50 m wide, from each quarry to its nearest gate
##   the crater    the apron rising to the rim with radial ribs, the rim's height and the ribs varying by sector;
##                 the bowl stepped down inside it; extraction trenches cut through the rim and the apron (and one
##                 from each gate inside the apron down into the bowl)
##   the assault   ("ops") the staging pads levelled, the firebases' ring berms, the artillery pads, the army's
##                 lines (a berm with a ditch in front)
##   gates         a funnel per gate (the mesh's lining, assets/hive/hive_gate.glb, sits just above it), a ring of
##                 thrown-up spoil round the mouth, a tongue of churned rock running OUT from it (away from the
##                 monument: where the columns pour out; the mesh's ramp faces the same way) and the BETA's trails
##                 fanning out from it
##   the monument  a cone INSIDE the monument's mesh (its envelope R(h) = r (1 - h/H)^p, scaled by core_k and
##                 pulled in core_in m, capped at core_top H): the flight's ground, the laser sight lines and
##                 the BETA's walking all meet it, and the mesh hides it
## The zone map: R flat (detail bumps off) on the crater, the gates, pits, lanes, beds and pads; G, B, A zero (no
## fields, no water, no forest).
## The paint (hive_paint.bin, RGBA8 N x N, the global sampler hive_paint: shaders/hive_ground.gdshaderinc):
##   R  worn ground: haul lanes (1), the BETA's trails (0.7)    G  scorch: the old battlefields, the gates' mouths
##   B  churned rock: the gates' tongues and collars, trenches  A  the army's ground: pads, firebases, lines, tracks

const N := 1025
const SIZE := 32000.0
const HALF := 16000.0
const CELL := SIZE / (N - 1)

var hv: Dictionary
var cx := 0.0
var cz := 0.0
var plain := 285.0
var zone := "hive"


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var preview := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preview="):
			preview = a.substr(10)
		elif a.begins_with("--zone="):
			zone = a.substr(7)
	var zd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zones/%s.json" % zone))
	hv = zd["hive"]
	cx = float(hv["c"][0])
	cz = float(hv["c"][1])
	plain = float(hv["plain"])
	var seed0 := int(zd.get("seed", 1))
	var n_und := FastNoiseLite.new()
	n_und.seed = seed0
	n_und.noise_type = FastNoiseLite.TYPE_PERLIN
	n_und.frequency = 1.0 / 3200.0
	n_und.fractal_octaves = 3
	var n_dir := FastNoiseLite.new()
	n_dir.seed = seed0 + 1
	n_dir.frequency = 1.0 / 6000.0
	var n_wob := FastNoiseLite.new()
	n_wob.seed = seed0 + 2
	n_wob.frequency = 1.0 / 420.0
	n_wob.fractal_octaves = 2
	var n_churn := FastNoiseLite.new()
	n_churn.seed = seed0 + 3
	n_churn.frequency = 1.0 / 60.0
	var n_scar := FastNoiseLite.new()
	n_scar.seed = seed0 + 4
	n_scar.frequency = 1.0 / 900.0
	n_scar.fractal_octaves = 3

	var mon: Dictionary = hv["monument"]
	if mon.has("shape"):
		_shape_load(String(mon["shape"]), float(mon.get("yaw", 0.0)))
		_shape_sink = float(mon.get("sink", 0.0))
	var cr: Dictionary = hv["crater"]
	var gates: Array = hv["gates"]
	var quarries: Array = hv["quarries"]
	var buttes: Array = hv["buttes"]
	var beds: Array = []
	for bk in ["riverbed", "riverbed2"]:
		if hv.has(bk):
			beds.append(hv[bk])
	var ops: Dictionary = hv.get("ops", {})
	var embanks: Array = hv.get("embankments", [])
	var scour := float(hv.get("scour_h", 1.1))
	var gd := float(hv.get("gate_depth", 0.42))
	var centre := Vector2(cx, cz)
	# Haul lanes: each quarry to its nearest gate.
	var lanes: Array = []
	for q in quarries:
		var qc := Vector2(float(q["c"][0]), float(q["c"][1]))
		var best := Vector2.ZERO
		var bd := 1.0e9
		for g in gates:
			var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
			if qc.distance_to(gc) < bd:
				bd = qc.distance_to(gc)
				best = gc
		lanes.append([qc, best])
	# Trenches through the crater: [inner end, outer end, inner height, outer height]. From each gate inside the
	# apron down into the bowl (the gate's haul channel), and the extraction trenches at the listed bearings.
	var tr: Dictionary = cr.get("trenches", {})
	var trenches: Array = []
	var floor_y := plain + float(cr["floor_h"])
	for g in gates:
		var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
		# (a drift mouth has no open haul channel: its drift runs under the apron to the bowl)
		if gc.distance_to(centre) < float(cr["apron_r"]) * 0.75 and String(g.get("style", "")) != "drift":
			var u := (centre - gc).normalized()
			trenches.append([centre - u * float(cr["floor_r"]) * 1.02, gc, floor_y + 6.0, plain - 2.0])
	for b in tr.get("th", []):
		var u := Vector2(sin(deg_to_rad(float(b))), -cos(deg_to_rad(float(b))))
		trenches.append([centre + u * float(cr["floor_r"]) * 1.02, centre + u * float(cr["apron_r"]) * 0.92, floor_y + 6.0, plain - 3.0])
	var t_hw := float(tr.get("hw", 60.0))
	var t_depth := float(tr.get("depth", 14.0))

	var hts := PackedFloat32Array()
	hts.resize(N * N)
	var map := PackedByteArray()
	map.resize(N * N * 4)
	var paint := PackedByteArray()
	paint.resize(N * N * 4)
	var ter: Dictionary = hv["terraces"]
	var riser := float(ter.get("riser", 0.82))
	for j in N:
		var z := -HALF + j * CELL
		for i in N:
			var x := -HALF + i * CELL
			var flat := 0.45
			var p := Vector2(x, z)
			var churn := 0.0
			var worn := 0.0
			# The plain: undulation and the planing scour.
			var h := plain + 4.0 * n_und.get_noise_2d(x, z)
			var ang := n_dir.get_noise_2d(x, z) * 2.2 + 0.6
			var along := x * cos(ang) + z * sin(ang)
			h += scour * sin(along / 150.0 * TAU + 2.0 * n_wob.get_noise_2d(x, z))
			# The benches: the plain steps up away from the Hive, a steep ragged riser every "every" m.
			var dct := Vector2(x - cx, z - cz).length() + float(ter["wobble"]) * n_wob.get_noise_2d(x * 0.35, z * 0.35 + 500.0)
			var tq := clampf((dct - float(ter["from_r"])) / float(ter["every"]), 0.0, float(ter["steps"]))
			h += float(ter["rise"]) * (floor(tq) + smoothstep(riser, 1.0, tq - floor(tq)))
			# Buttes: terraced stumps of the old hills.
			var hb0 := h
			for b in buttes:
				var bc := Vector2(float(b["c"][0]), float(b["c"][1]))
				var br := float(b["r"])
				var dd := p.distance_to(bc) + 260.0 * n_wob.get_noise_2d(x * 0.5 + 900.0, z * 0.5)
				var skirt := float(b.get("skirt", 900.0))  # (THE NAVAL HIVE's planed stumps: a short, steep cut face)
				if dd < br + skirt:
					var k := 1.0 - smoothstep(br, br + skirt, dd)
					var nst := float(b.get("steps", 4))  # (1: a planed stump, one cut face round a flat top: THE NAVAL HIVE)
					var q4 := k * nst
					var stepk: float = (floor(q4) + smoothstep(0.75, 1.0, q4 - floor(q4))) / nst
					h = maxf(h, hb0 + float(b["h"]) * stepk + 3.0 * n_churn.get_noise_2d(x, z))
			# The dry river beds: flat gravel floor, steep banks.
			for bed in beds:
				var dr := _dist_poly(p, bed["pts"])
				var hw := float(bed["hw"])
				if dr < hw:
					var k := 1.0 - smoothstep(hw * 0.72, hw, dr)
					h = minf(h, h - float(bed["depth"]) * k)
					flat = maxf(flat, k)
			# Quarries: stepped pits.
			for q in quarries:
				var qc := Vector2(float(q["c"][0]), float(q["c"][1]))
				var yaw := deg_to_rad(float(q["yaw"]))
				var d := p - qc
				var u := d.x * cos(yaw) + d.y * sin(yaw)
				var v := -d.x * sin(yaw) + d.y * cos(yaw)
				var e := minf(float(q["half"][0]) - absf(u), float(q["half"][1]) - absf(v))
				if e > -10.0:
					var bw := float(q["bench"])
					var cut := 0.0
					for s in int(q["steps"]):
						cut += float(q["step_h"]) * smoothstep(s * bw - 6.0, s * bw + 14.0, e)
					h -= cut
					flat = maxf(flat, 1.0 if e > 0.0 else 0.6)
			# THE ROADS' EMBANKMENTS (THE NAVAL HIVE: what's left of the human land): low banks the scraping broke into
			# lengths, their tops worn.
			for em in embanks:
				var de := _dist_poly(p, em["pts"])
				var ew := float(em.get("w", 26.0))
				if de < ew:
					var gap := smoothstep(-0.3, -0.1, n_wob.get_noise_2d(x * 0.45 + 40.0, z * 0.45))  # (lengths of a few hundred m, gaps between)
					var ek := (1.0 - smoothstep(ew * 0.35, ew, de)) * gap
					h += float(em.get("h", 2.5)) * ek
					worn = maxf(worn, ek * 0.5)
					flat = maxf(flat, ek)
			# Haul lanes.
			for l in lanes:
				var dl := _dist_seg(p, l[0], l[1])
				if dl < 40.0:
					h -= 2.5 * (1.0 - smoothstep(18.0, 40.0, dl))
					flat = maxf(flat, 0.9)
					worn = maxf(worn, 1.0 - smoothstep(20.0, 40.0, dl))
			# The crater: the ribbed apron up to the rim, the stepped bowl inside. The rim's height and the ribs vary
			# by sector (not a lathe): a few broad high and low sectors, ribbed flanks and smooth ones.
			var dc := p.distance_to(centre)
			var th := atan2(x - cx, -(z - cz))
			var rim_r := float(cr["rim_r"]) + 60.0 * n_wob.get_noise_2d(th * 900.0, 77.0)
			var sect := 0.6 * sin(3.0 * th + 1.1) + 0.4 * sin(5.0 * th + 2.3)
			var rim_h := float(cr["rim_h"]) * (1.0 + float(cr.get("rim_var", 0.0)) * sect)
			if dc < float(cr["apron_r"]):
				# (phase 3, the Developer's reference) a shallow bowl with a raised lip, the swept radial grooves
				# streaming out from the monument's foot, over the lip and fading down the apron
				var gr := _grooves(x, z, dc, th, cr, n_wob)
				var lip := float(cr.get("lip_h", 0.0)) * exp(-pow((dc - rim_r) / float(cr.get("lip_w", 150.0)), 2.0)) * (1.0 + 0.3 * sect)
				if dc >= rim_r:
					var k := 1.0 - smoothstep(rim_r, float(cr["apron_r"]), dc)
					var rise := rim_h * pow(k, 1.6) + lip + gr * 1.3 * pow(k, 0.7)
					h = maxf(h, plain + rise) if k > 0.0 else h
					if k > 0.1:
						flat = maxf(flat, 0.8)
				else:
					var fr := float(cr["floor_r"])
					var k := clampf((dc - fr) / (rim_r - fr), 0.0, 1.0)
					var foot := smoothstep(float(mon["r"]) * 1.02, float(mon["r"]) * 1.45, dc)  # (no grooves under the monument)
					h = floor_y + (plain + rim_h - floor_y) * pow(k, float(cr.get("bowl_p", 1.45))) + lip + gr * foot * (0.6 + 0.7 * k) + 1.2 * n_churn.get_noise_2d(x, z) * foot
					flat = 1.0
			# The trenches: a flat-floored cut from the bowl out through the rim, its floor ramping from the bowl up
			# to the plain; their floors churned.
			for t in trenches:
				var a2: Vector2 = t[0]
				var b2: Vector2 = t[1]
				var ab := b2 - a2
				var tt := clampf((p - a2).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var dl := p.distance_to(a2 + ab * tt)
				var hw := t_hw * (1.0 + 0.25 * n_wob.get_noise_2d(tt * 40.0, 3.0))
				if dl < hw * 1.6:
					var floor_h := lerpf(float(t[2]), float(t[3]), smoothstep(0.0, 1.0, tt)) - t_depth * sin(PI * tt) * 0.3
					var k := 1.0 - smoothstep(hw * 0.7, hw * 1.6, dl)
					h = lerpf(h, minf(h, floor_h + 2.0 * n_churn.get_noise_2d(x, z)), k)
					churn = maxf(churn, k * 0.8)
					flat = 1.0
			# The monument's core.
			var core := _core_shape(x, z) if not _shape.is_empty() else _core(dc, mon)
			if core > 0.0:
				h = maxf(h, floor_y + core)
				flat = 1.0
			var k4 := (j * N + i) * 4
			hts[j * N + i] = h
			map[k4] = int(clampf(flat, 0.0, 1.0) * 255.0)
			# Paint: scars (old burns, broad patches), lanes, churn.
			var scar := smoothstep(0.42, 0.7, n_scar.get_noise_2d(x, z) * 0.5 + 0.5) * 0.45
			paint[k4] = int(clampf(worn, 0.0, 1.0) * 255.0)
			paint[k4 + 1] = int(clampf(scar, 0.0, 1.0) * 255.0)
			paint[k4 + 2] = int(clampf(churn, 0.0, 1.0) * 255.0)
	# The assault: pads, berms, lines (over the finished ground, before the gates).
	_ops(hts, map, paint, ops, n_churn)
	# The pocks (phase 3, the Developer: "surrounded by a cratered wasteland"): impact craters round the bowl.
	_pocks(hts, map, paint, cr, centre, gates, trenches, t_hw, seed0)
	# Gates (a second pass, over the finished ground): the mouth's ground is the ring's mean 1.3 r out; a ring of
	# thrown-up spoil round it, a tongue of churned rock running out (away from the monument), the funnel cut
	# inside (the lining mesh sits on the same profile, a little above).
	var gate_y := {}
	for g in gates:
		var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
		var r := float(g["r"])
		var out := (gc - centre).normalized()
		var side := Vector2(-out.y, out.x)
		var reach := r * 4.5
		if String(g.get("style", "")) == "drift":
			gate_y[String(g["id"])] = _drift_gate(hts, map, paint, g, gc, out, n_churn)
			_drift_trails(hts, paint, g, gc, out, n_wob)
			continue
		var gy := 0.0
		for a in 16:
			gy += _bilin(hts, gc.x + 1.3 * r * cos(a * TAU / 16.0), gc.y + 1.3 * r * sin(a * TAU / 16.0)) / 16.0
		gate_y[String(g["id"])] = gy
		var i0 := clampi(int((gc.x - reach + HALF) / CELL), 0, N - 1)
		var i1 := clampi(int((gc.x + reach + HALF) / CELL) + 1, 0, N - 1)
		var j0 := clampi(int((gc.y - reach + HALF) / CELL), 0, N - 1)
		var j1 := clampi(int((gc.y + reach + HALF) / CELL) + 1, 0, N - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var x := -HALF + i * CELL
				var z := -HALF + j * CELL
				var p := Vector2(x, z)
				var dg := p.distance_to(gc)
				var k := j * N + i
				var h := hts[k]
				var al := (p - gc).dot(out)
				var lat := absf((p - gc).dot(side))
				# the tongue: churned rock heaped along the way out, widest at the lip, thinning to nothing
				var tongue := 0.0
				if al > r * 0.6 and al < reach:
					var f := (al - r * 0.6) / (reach - r * 0.6)
					var w := r * (1.1 - 0.7 * f)
					tongue = (1.0 - smoothstep(w * 0.5, w, lat)) * sin(PI * minf(1.0, f * 1.6 + 0.2))
				if dg < r * 1.9:
					var ring := exp(-pow((dg - r * 1.12) / (r * 0.28), 2.0))
					h = lerpf(h, gy, 1.0 - smoothstep(r * 1.0, r * 1.7, dg))
					h += (0.055 * r) * ring * (0.7 + 0.6 * (n_churn.get_noise_2d(x, z) * 0.5 + 0.5))
				if tongue > 0.0 and dg >= r * 0.95:
					h += 0.06 * r * tongue * (0.55 + 0.9 * (n_churn.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5))
				if dg < r:
					# a steep cone, full depth (25 m under the lining's floor) 0.3 r in from the rim: the 31 m grid's
					# bilinear surface stays under the mesh's lining everywhere (checked: <0 m over r 60-120)
					h = minf(h, gy - (gd * r + 25.0) * clampf((r - dg) / (0.3 * r), 0.0, 1.0))
				hts[k] = h
				if dg < r * 1.9:
					map[k * 4] = maxi(map[k * 4], int(255.0 * (1.0 - smoothstep(r * 1.4, r * 1.9, dg))))
				var ch := maxf(tongue, exp(-pow((dg - r * 1.15) / (r * 0.35), 2.0)))
				paint[k * 4 + 2] = maxi(paint[k * 4 + 2], int(255.0 * clampf(ch, 0.0, 1.0)))
				var sc := (1.0 - smoothstep(r * 1.2, r * 3.2, dg)) * (0.55 + 0.45 * (n_churn.get_noise_2d(x * 0.3, z * 0.3) * 0.5 + 0.5))
				paint[k * 4 + 1] = maxi(paint[k * 4 + 1], int(255.0 * clampf(sc, 0.0, 1.0)))
		# the BETA's trails: three worn grooves fanning out from the tongue's end, 1.5-3 km
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(g["id"]))
		for f in 3:
			var a := (f - 1) * 0.42 + rng.randf_range(-0.12, 0.12)
			var dirv := out.rotated(a)
			var p0 := gc + out * reach
			var p1 := p0 + dirv * rng.randf_range(1500.0, 3000.0)
			_groove(hts, paint, p0, p1, 22.0, 1.0, 0.7, n_wob)
	# The wrecks' battlefields: scorched ground under each field.
	for f in (hv.get("wrecks", {}) as Dictionary).get("fields", []):
		_scorch_field(paint, f, n_churn)
	# THE BURROWS (the Developer 2026-11-04: "you can have tunnels where beta emerge (TSFs can't go in, too small)"):
	# small mouths where the waves come up, each a low hump behind it and a levelled apron in front.
	var burrows: Array = hv.get("burrows", [])
	var burrow_y := {}
	for b in burrows:
		burrow_y[String(b["id"])] = _burrow(hts, map, paint, b, n_churn)
	# THE COAST (hive_naval): the last pass, over everything.
	if hv.has("coast"):
		_coast(hts, map, paint, hv["coast"], n_und, n_churn)
	_save("res://data/zones/%s_h.bin" % zone, hts.to_byte_array())
	_save("res://data/zones/%s_map.bin" % zone, map)
	_save("res://data/zones/%s_paint.bin" % zone, paint)
	# The points: every gate (role "gate"), with its ground height round the mouth, and the assault's.
	var wps := {}
	for g in gates:
		var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
		wps["gate_" + String(g["id"])] = {"x": gc.x, "z": gc.y, "role": "gate", "r": float(g["r"]), "mouth_y": snappedf(float(gate_y[String(g["id"])]), 0.01),
			"dist": snappedf(gc.distance_to(centre), 10.0)}
		if String(g.get("style", "")) == "drift":
			# a drift mouth: "out" the way it faces (unit x, z); its arch is SEALED for play (rubble-choked: the
			# columns come out of the burrows instead)
			var out := (gc - centre).normalized()
			var gp: Dictionary = wps["gate_" + String(g["id"])]
			gp["style"] = "drift"
			gp["out"] = [snappedf(out.x, 0.0001), snappedf(out.y, 0.0001)]
	for b in burrows:
		var bc := Vector2(float(b["c"][0]), float(b["c"][1]))
		var bo := Vector2(float(b["out"][0]), float(b["out"][1])).normalized()
		var sp := bc + bo * 22.0
		wps["tunnel_" + String(b["id"])] = {"x": bc.x, "z": bc.y, "role": "burrow", "mouth_y": snappedf(float(burrow_y[String(b["id"])]), 0.01),
			"out": [snappedf(bo.x, 0.0001), snappedf(bo.y, 0.0001)], "spawn": [snappedf(sp.x, 0.1), snappedf(sp.y, 0.1)]}
	for s in ops.get("staging", []):
		wps[String(s["id"])] = {"x": float(s["c"][0]), "z": float(s["c"][1]), "role": "staging", "edge": String(s.get("edge", ""))}
	for s in ops.get("artillery", []):
		wps[String(s["id"])] = {"x": float(s["c"][0]), "z": float(s["c"][1]), "role": "artillery", "guns": int(s.get("guns", 6))}
	for s in ops.get("firebases", []):
		wps[String(s["id"])] = {"x": float(s["c"][0]), "z": float(s["c"][1]), "role": "firebase", "r": float(s["r"])}
	var rg: Dictionary = ops.get("ring", {})
	var ri := 0
	for q in rg.get("pts", []):
		ri += 1
		wps["ring_%d" % ri] = {"x": float(q[0]), "z": float(q[1]), "role": "ring", "r": float(rg.get("r", 0.0))}
	for gid in ops.get("seal", []):
		wps["seal_" + String(gid)] = {"x": wps["gate_" + String(gid)]["x"], "z": wps["gate_" + String(gid)]["z"], "role": "seal"}
	if ops.has("entry"):
		var e: Dictionary = wps["gate_" + String(ops["entry"])]
		wps["entry"] = {"x": e["x"], "z": e["z"], "role": "entry", "gate": String(ops["entry"])}
	if ops.has("entry_alt"):
		var e2: Dictionary = wps["gate_" + String(ops["entry_alt"])]
		wps["entry_alt"] = {"x": e2["x"], "z": e2["z"], "role": "entry", "gate": String(ops["entry_alt"])}
	var pf := FileAccess.open("res://data/zones/%s_points.json" % zone, FileAccess.WRITE)
	pf.store_string(JSON.stringify({"_doc": "Baked by tools/gen_hive.gd from data/zones/" + zone + ".json: the gates (role gate, mouth_y the ground round the mouth (the gate mesh's origin), r the mouth's radius, dist from the monument) and the assault's points (roles staging, artillery, firebase, ring, seal, entry: docs/maps/hive_plan.md section 4).", "waypoints": wps}, " ", true))
	pf.close()
	var lo := 1.0e9
	var hi := -1.0e9
	for v in hts:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	print("HIVE baked in %d ms: ground %.0f..%.0f m, %d gates, %d quarries, %d buttes, %d trenches" % [Time.get_ticks_msec() - t0, lo, hi, gates.size(), quarries.size(), buttes.size(), trenches.size()])
	for g in gates:
		var gc := Vector2(float(g["c"][0]), float(g["c"][1]))
		print("  gate %s at %5.0f,%6.0f  %4.1f km out, mouth r %3.0f, ground %.1f, bottom %.0f" % [g["id"], gc.x, gc.y, gc.distance_to(centre) / 1000.0,
			float(g["r"]), float(gate_y[String(g["id"])]), _sample(hts, gc.x, gc.y)])
	var row := "  profile south from the centre:"
	for d in [0, 300, 600, 900, 1100, 1400, 1700, 2000, 3000, 4000, 5000, 6000, 8000, 10000, 12000, 15000]:
		row += " %d:%.0f" % [d, _sample(hts, cx, cz + d)]
	print(row)
	if preview != "":
		_preview(hts, gates, preview)
	quit()


## The assault's ground (hive.json "ops"): staging pads and artillery pads levelled to their own mean with a low
## berm round them, the firebases' ring berms (interior levelled), the army's lines (a 3.5 m berm with a 2.5 m
## ditch on the Hive's side). Painted as the army's ground (A), with tracks.
func _ops(hts: PackedFloat32Array, map: PackedByteArray, paint: PackedByteArray, ops: Dictionary, n_churn: FastNoiseLite) -> void:
	var rects: Array = []
	for s in ops.get("staging", []):
		rects.append([s, 3.0])
	for s in ops.get("artillery", []):
		rects.append([s, 2.5])
	for rr in rects:
		var s: Dictionary = rr[0]
		var c := Vector2(float(s["c"][0]), float(s["c"][1]))
		var hx := float(s["half"][0])
		var hz := float(s["half"][1])
		var mean := 0.0
		var nm := 0
		for a in range(-4, 5):
			for b in range(-2, 3):
				mean += _bilin(hts, c.x + hx * a / 4.0, c.y + hz * b / 2.0)
				nm += 1
		mean /= nm
		_each(c, maxf(hx, hz) + 160.0, func(k: int, p: Vector2) -> void:
			var e := minf(hx - absf(p.x - c.x), hz - absf(p.y - c.y))  # (in from the edge, m)
			if e < -150.0:
				return
			var lev := 1.0 - smoothstep(-150.0, 0.0, -e) if e < 0.0 else 1.0
			var h := lerpf(hts[k], mean, lev)
			h += float(rr[1]) * exp(-pow((e + 20.0) / 14.0, 2.0))  # (the berm round it)
			hts[k] = h
			map[k * 4] = maxi(map[k * 4], int(255.0 * lev))
			paint[k * 4 + 3] = maxi(paint[k * 4 + 3], int(255.0 * clampf(lev * 0.9 + 0.3 * exp(-pow((e + 20.0) / 30.0, 2.0)), 0.0, 1.0))))
	for f in ops.get("firebases", []):
		var c := Vector2(float(f["c"][0]), float(f["c"][1]))
		var r := float(f["r"])
		var mean := 0.0
		for a in 8:
			mean += _bilin(hts, c.x + r * 0.6 * cos(a * TAU / 8.0), c.y + r * 0.6 * sin(a * TAU / 8.0)) / 8.0
		_each(c, r + 120.0, func(k: int, p: Vector2) -> void:
			var d := p.distance_to(c)
			var lev := 1.0 - smoothstep(r * 0.9, r + 100.0, d)
			hts[k] = lerpf(hts[k], mean, lev) + 5.0 * exp(-pow((d - r) / 16.0, 2.0)) * (0.85 + 0.3 * n_churn.get_noise_2d(p.x, p.y))
			map[k * 4] = maxi(map[k * 4], int(255.0 * lev))
			paint[k * 4 + 3] = maxi(paint[k * 4 + 3], int(255.0 * clampf(lev, 0.0, 1.0))))
	var centre := Vector2(cx, cz)
	for ln in ops.get("lines", []):
		var pts: Array = ln["pts"]
		for q in pts.size() - 1:
			var a := Vector2(float(pts[q][0]), float(pts[q][1]))
			var b := Vector2(float(pts[q + 1][0]), float(pts[q + 1][1]))
			var mid := (a + b) * 0.5
			_each(mid, a.distance_to(b) * 0.5 + 120.0, func(k: int, p: Vector2) -> void:
				var ab := b - a
				var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var foot := a + ab * t
				var d := p.distance_to(foot)
				if d > 110.0:
					return
				var hive_side := (p - foot).dot((centre - foot).normalized()) > 0.0
				var sd := d if hive_side else -d  # (+: toward the Hive)
				var h := hts[k]
				h += 3.5 * exp(-pow(sd / 12.0, 2.0))  # the berm
				h -= 2.5 * exp(-pow((sd - 34.0) / 10.0, 2.0))  # the ditch in front
				hts[k] = h
				paint[k * 4 + 3] = maxi(paint[k * 4 + 3], int(255.0 * clampf(1.0 - smoothstep(30.0, 100.0, -sd if sd < 0.0 else sd * 2.0), 0.0, 1.0))))
	# The tracks: from each firebase and battery back to the nearest staging pad (A, faint).
	var pads: Array = []
	for s in ops.get("staging", []):
		pads.append(Vector2(float(s["c"][0]), float(s["c"][1])))
	for s in ops.get("artillery", []) + ops.get("firebases", []):
		var c := Vector2(float(s["c"][0]), float(s["c"][1]))
		var best := c
		var bd := 1.0e9
		for pc in pads:
			if c.distance_to(pc) < bd:
				bd = c.distance_to(pc)
				best = pc
		_groove_paint(paint, c, best, 26.0, 3, 0.55)


## THE COAST (hive_naval, the Developer 2026-11-03: "a South side sea frontage with enough space for ships"): south of a
## wandering shoreline (z = "shore_z" + "wobble" noise) the ground falls to the zone's sea: the land drops to a bluff
## and a strand over "ramp" m ("bluff" m above the water at its top, never higher than the ground there), the beach
## "beach" m wide either side of the waterline, the shallows shelving to "shelf_d" m over "shelf" m, then down to "deep"
## m over "deep_w" m with a slow roll on the seabed: deep water for the fleet. Map B = water, the paint cleared at sea.
func _coast(hts: PackedFloat32Array, map: PackedByteArray, paint: PackedByteArray, co: Dictionary, n_und: FastNoiseLite, n_churn: FastNoiseLite) -> void:
	var shore := float(co["shore_z"])
	var wob := float(co.get("wobble", 400.0))
	var ramp := float(co.get("ramp", 1400.0))
	var bluff := float(co.get("bluff", 24.0))
	var beach := float(co.get("beach", 120.0))
	var shelf := float(co.get("shelf", 900.0))
	var shelf_d := float(co.get("shelf_d", 14.0))
	var deep := float(co.get("deep", 70.0))
	var deep_w := float(co.get("deep_w", 2600.0))
	var n_sh := FastNoiseLite.new()
	n_sh.seed = 4242
	n_sh.frequency = 1.0 / 3800.0
	n_sh.fractal_octaves = 3
	for j in N:
		var z := -HALF + j * CELL
		for i in N:
			var x := -HALF + i * CELL
			var s := z - (shore + wob * n_sh.get_noise_1d(x))  # (+: seaward)
			if s < -ramp - beach:
				continue
			var k := j * N + i
			var h := hts[k]
			var t: float
			if s < -beach:
				# the land: a bluff falling to the strand
				var f := clampf((s + beach + ramp) / ramp, 0.0, 1.0)
				t = lerpf(bluff + 2.0, 2.0, smoothstep(0.55, 1.0, f)) + 0.6 * n_churn.get_noise_2d(x, z)
				h = minf(h, lerpf(h, t, smoothstep(0.0, 0.35, f)))
			elif s < beach:
				# the beach: a gentle strand across the waterline
				h = lerpf(2.0, -1.5, (s + beach) / (2.0 * beach)) + 0.25 * n_churn.get_noise_2d(x * 2.0, z * 2.0)
				map[k * 4] = 255
			else:
				var d := shelf_d * smoothstep(0.0, 1.0, (s - beach) / shelf)
				d += (deep - shelf_d) * smoothstep(shelf, shelf + deep_w, s - beach)
				h = -1.5 - d + 5.0 * n_und.get_noise_2d(x * 0.5, z * 0.5)
				map[k * 4] = 255
				map[k * 4 + 2] = 255  # (water)
				paint[k * 4] = 0
				paint[k * 4 + 1] = 0
				paint[k * 4 + 2] = 0
				paint[k * 4 + 3] = 0
			hts[k] = h


## Every grid cell within rad of c: fn(k, p).
func _each(c: Vector2, rad: float, fn: Callable) -> void:
	var i0 := clampi(int((c.x - rad + HALF) / CELL), 0, N - 1)
	var i1 := clampi(int((c.x + rad + HALF) / CELL) + 1, 0, N - 1)
	var j0 := clampi(int((c.y - rad + HALF) / CELL), 0, N - 1)
	var j1 := clampi(int((c.y + rad + HALF) / CELL) + 1, 0, N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			fn.call(j * N + i, Vector2(-HALF + i * CELL, -HALF + j * CELL))


## A worn groove from a to b (depth m, half-width hw), painted in channel R at strength s; wandering a little.
func _groove(hts: PackedFloat32Array, paint: PackedByteArray, a: Vector2, b: Vector2, hw: float, depth: float, s: float, n_wob: FastNoiseLite) -> void:
	var side := (b - a).normalized().orthogonal()
	var segs := 8
	var prev := a
	for q in range(1, segs + 1):
		var t := float(q) / segs
		var nxt := a.lerp(b, t) + side * 120.0 * n_wob.get_noise_2d(t * 300.0, a.x * 0.01) * (0.0 if q == segs else 1.0)
		var p0 := prev
		var mid := (p0 + nxt) * 0.5
		_each(mid, p0.distance_to(nxt) * 0.5 + hw * 2.0, func(k: int, p: Vector2) -> void:
			var d := _dist_seg(p, p0, nxt)
			if d < hw * 2.0:
				var w := 1.0 - smoothstep(hw * 0.6, hw * 2.0, d)
				hts[k] -= depth * w * (1.0 - t * 0.6)
				paint[k * 4] = maxi(paint[k * 4], int(255.0 * s * w * (1.0 - t * 0.5))))
		prev = nxt


## Paint only (channel ch), a straight band a to b.
func _groove_paint(paint: PackedByteArray, a: Vector2, b: Vector2, hw: float, ch: int, s: float) -> void:
	_each((a + b) * 0.5, a.distance_to(b) * 0.5 + hw * 2.0, func(k: int, p: Vector2) -> void:
		var d := _dist_seg(p, a, b)
		if d < hw * 2.0:
			paint[k * 4 + ch] = maxi(paint[k * 4 + ch], int(255.0 * s * (1.0 - smoothstep(hw * 0.5, hw * 2.0, d)))))


## A wreck field's battlefield: scorch (G) under the line or circle, ragged.
func _scorch_field(paint: PackedByteArray, f: Dictionary, n: FastNoiseLite) -> void:
	if f.has("a"):
		var a := Vector2(float(f["a"][0]), float(f["a"][1]))
		var b := Vector2(float(f["b"][0]), float(f["b"][1]))
		var w := float(f["w"])
		_each((a + b) * 0.5, a.distance_to(b) * 0.5 + w * 1.6, func(k: int, p: Vector2) -> void:
			var d := _dist_seg(p, a, b)
			var s := exp(-pow(d / (w * 0.75), 2.0)) * (0.5 + 0.8 * (n.get_noise_2d(p.x * 0.15, p.y * 0.15) * 0.5 + 0.5))
			paint[k * 4 + 1] = maxi(paint[k * 4 + 1], int(255.0 * clampf(s, 0.0, 1.0))))
	else:
		var c := Vector2(float(f["c"][0]), float(f["c"][1]))
		var r := float(f["r"])
		_each(c, r * 1.6, func(k: int, p: Vector2) -> void:
			var s := exp(-pow(p.distance_to(c) / r, 2.0)) * (0.5 + 0.8 * (n.get_noise_2d(p.x * 0.15, p.y * 0.15) * 0.5 + 0.5))
			paint[k * 4 + 1] = maxi(paint[k * 4 + 1], int(255.0 * clampf(s, 0.0, 1.0))))


## The swept radial grooves round the monument (the crater's "grooves": n per turn, h m crest to trough, swirl
## radians per e-fold of distance): wind-swept dune ridges streaming OUT from the foot, each a long slope and a
## short steep lee, wandering a little; a second set of twice as many joins where the ring is wide enough to hold it
## on the 31 m grid. Signed relief in metres (about -0.4 h to 0.6 h).
func _grooves(x: float, z: float, dc: float, th: float, cr: Dictionary, n: FastNoiseLite) -> float:
	var g: Dictionary = cr["grooves"]
	var fr := float(cr["floor_r"])
	var phi := th + float(g["swirl"]) * log(maxf(dc, 100.0) / fr)
	var w := 0.3 * n.get_noise_2d(x * 0.45 + 300.0, z * 0.45)
	var a := float(g["n"]) * phi / TAU + w
	var f: float = a - floor(a)
	var s := smoothstep(0.0, 0.78, f) * (1.0 - smoothstep(0.78, 1.0, f))
	var out := float(g["h"]) * (s - 0.4)
	var a2 := 2.0 * float(g["n"]) * phi / TAU + 0.6 * w + 0.37
	var f2: float = a2 - floor(a2)
	var s2 := smoothstep(0.0, 0.72, f2) * (1.0 - smoothstep(0.72, 1.0, f2))
	out += 0.5 * float(g["h"]) * (s2 - 0.4) * smoothstep(fr * 1.5, fr * 2.1, dc)
	return out * (0.75 + 0.25 * sin(3.0 * th + 0.4))


## The pocks: impact craters scattered round the bowl ("pocks": n, r [min, max] m, from / to m from the monument),
## a power law (many small, a few big), each a bowl 0.22 r deep with a raised, churned rim, its pit scorched dark,
## a paler ring of thrown-out rock round it (paint R); kept off the gates
## and the trenches. Deterministic from the zone's seed.
func _pocks(hts: PackedFloat32Array, map: PackedByteArray, paint: PackedByteArray, cr: Dictionary, centre: Vector2, gates: Array,
		trenches: Array, t_hw: float, seed0: int) -> void:
	var pk: Dictionary = cr.get("pocks", {})
	if pk.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed0 + 31
	var placed: Array = []
	var tries := 0
	while placed.size() < int(pk["n"]) and tries < 4000:
		tries += 1
		var r := lerpf(float(pk["r"][0]), float(pk["r"][1]), pow(rng.randf(), 2.5))
		var d := lerpf(float(pk["from"]), float(pk["to"]), sqrt(rng.randf()))
		var a := rng.randf() * TAU
		var c := centre + Vector2(sin(a), -cos(a)) * d
		var ok := true
		for g in gates:
			if c.distance_to(Vector2(float(g["c"][0]), float(g["c"][1]))) < float(g["r"]) * 2.0 + r * 1.8 + 150.0:
				ok = false
		for t in trenches:
			if _dist_seg(c, t[0], t[1]) < t_hw * 1.7 + r * 1.6:
				ok = false
		for q in placed:
			if c.distance_to(q[0]) < (r + float(q[1])) * 0.9:
				ok = false
		if ok:
			placed.append([c, r])
	print("  pocks: %d impact craters round the bowl" % placed.size())
	var big: Array = placed.duplicate()
	big.sort_custom(func(u, w): return float(u[1]) > float(w[1]))
	for q in big.slice(0, 3):
		print("    a big one at %.0f, %.0f, radius %.0f m" % [q[0].x, q[0].y, q[1]])
	for q in placed:
		var c: Vector2 = q[0]
		var r: float = q[1]
		var reach := r * 2.2
		var i0 := clampi(int((c.x - reach + HALF) / CELL), 0, N - 1)
		var i1 := clampi(int((c.x + reach + HALF) / CELL) + 1, 0, N - 1)
		var j0 := clampi(int((c.y - reach + HALF) / CELL), 0, N - 1)
		var j1 := clampi(int((c.y + reach + HALF) / CELL) + 1, 0, N - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := Vector2(-HALF + i * CELL, -HALF + j * CELL)
				var xr := p.distance_to(c) / r
				if xr > 2.2:
					continue
				var k := j * N + i
				var dh := 0.0
				if xr < 1.0:
					dh = -0.22 * r + (0.22 * r + 0.08 * r) * pow(xr, 2.2)
				else:
					dh = 0.08 * r * exp(-(xr - 1.0) * 3.2)
				hts[k] += dh
				map[k * 4] = maxi(map[k * 4], int(255.0 * (1.0 - smoothstep(1.4, 2.2, xr))))
				var ch := (1.0 - smoothstep(0.8, 1.6, xr)) * 0.7
				paint[k * 4 + 2] = maxi(paint[k * 4 + 2], int(255.0 * ch))
				var sc := (1.0 - smoothstep(0.2, 1.05, xr)) * 0.62  # (the pit scorched dark)
				paint[k * 4 + 1] = maxi(paint[k * 4 + 1], int(255.0 * sc))
				var ang := atan2(p.y - c.y, p.x - c.x)
				var rays := 0.55 + 0.45 * pow(absf(sin(ang * 5.0 + r * 0.37)), 3.0)  # (phase 3e: in rays)
				var ej := (exp(-pow((xr - 1.35) / 0.4, 2.0)) * 0.6 + 0.35 * rays * (1.0 - smoothstep(1.2, 2.2, xr)) * (1.0 if xr >= 1.0 else 0.0)) * rays
				paint[k * 4] = maxi(paint[k * 4], int(255.0 * ej))


## A monument with a baked "shape" (THE NAVAL HIVE's Meshy spire, tools/blender/hive_spire_naval.py; the Developer
## 2026-11-17: the whole spire the model, not ground mounded up to match it): the core is the model's OWN solid-from-
## the-ground height, read in its frame (turned by yaw as HiveSite turns the mesh), the least over SHAPE_MIN_R round
## the point (the ground's 31 m triangles stay under the faceted surface between their corners) less SHAPE_INSET:
## always inside the mesh, never seen; the flight's ground, the laser sight lines and the BETA meet it.
const SHAPE_MIN_R := 24.0
const SHAPE_INSET := 6.0
const SHAPE_BAND_IN := 30.0  # m: the core also stays this far inside every band's drawn outline below it (the mesh isn't
## watertight everywhere: a ray up through a gap read the hollow under an overhanging plate as solid, and it showed)
var _shape := {}
var _shape_bands: Array = []
var _shape_dy := 10.0
var _shape_sink := 0.0  # m: the mesh sunk this far into the floor (the zone's monument "sink"; HiveSite the same)
var _shape_yaw := 0.0


func _shape_load(path: String, yaw_deg: float) -> void:
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (j is Dictionary) or not j.has("core"):
		push_error("gen_hive: monument shape %s unreadable" % path)
		return
	_shape = j["core"]
	_shape["hh"] = PackedFloat32Array(_shape["h"])
	_shape_bands = j["bands"]
	_shape_dy = float(j["dy"])
	_shape_yaw = deg_to_rad(yaw_deg)
	print("gen_hive: monument core from %s (%d x %d every %.0f m)" % [path, int(_shape["n"]), int(_shape["n"]), float(_shape["step"])])


func _core_shape(x: float, z: float) -> float:
	var qx := x - cx
	var qz := z - cz
	var lx := qx * cos(_shape_yaw) + qz * sin(_shape_yaw)
	var lz := -qx * sin(_shape_yaw) + qz * cos(_shape_yaw)
	var st := float(_shape["step"])
	var n := int(_shape["n"])
	var o := float(_shape["o"])
	var hh: PackedFloat32Array = _shape["hh"]
	var ci := roundi((lx - o) / st)
	var cj := roundi((lz - o) / st)
	var k := ceili(SHAPE_MIN_R / st)
	var lo := INF
	for j in range(cj - k, cj + k + 1):
		for i in range(ci - k, ci + k + 1):
			if i < 0 or j < 0 or i >= n or j >= n:
				return 0.0
			lo = minf(lo, hh[j * n + i])
	# up the bands from the ground while (lx, lz) is well inside each band's outline
	var walk := 0.0
	for b in _shape_bands.size():
		var pa: Array = _shape_bands[b]
		var vx := lx - float(pa[0])
		var vz := lz - float(pa[1])
		var nn := pa.size() - 2
		var u := fposmod(atan2(vz, vx) / TAU, 1.0) * nn
		var k0 := int(u) % nn
		var r := lerpf(float(pa[2 + k0]), float(pa[2 + (k0 + 1) % nn]), u - floorf(u))
		if Vector2(vx, vz).length() > r - SHAPE_BAND_IN:
			break
		walk = float(b + 1) * _shape_dy
	return maxf(minf(lo, walk) - SHAPE_INSET - _shape_sink, 0.0)


## The monument's inscribed core over the crater floor at distance d from its centre (0 outside it).
func _core(d: float, mon: Dictionary) -> float:
	var H := float(mon["h"])
	var r0 := float(mon["r"])
	var rk := (d + float(mon["core_in"])) / (float(mon["core_k"]) * r0)
	if rk >= 1.0:
		return 0.0
	var hh := minf(H * (1.0 - pow(rk, 1.0 / float(mon["p"]))), H * float(mon["core_top"]))
	if d < float(mon["shaft_r"]):
		hh = minf(hh, float(mon["shaft_floor"]))  # (the main shaft's throat: the mesh's black floor is above this)
	return hh


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _dist_poly(p: Vector2, pts: Array) -> float:
	var best := 1.0e9
	for k in pts.size() - 1:
		best = minf(best, _dist_seg(p, Vector2(float(pts[k][0]), float(pts[k][1])), Vector2(float(pts[k + 1][0]), float(pts[k + 1][1]))))
	return best


## A DRIFT MOUTH (a gate's "style": "drift"; the Developer 2026-11-04, BEACHHEAD's g02: "it needs to be a horizontal
## access structure rather than vertical ... it messes AI pilots up"): no funnel. The drift comes out SIDEWAYS through a
## cut face in the apron's slope, at ground level, facing out (away from the monument), onto a flat bench where the
## flight fights and holds; assets/hive/hive_drift.glb (tools/blender/hive_drift.py) is the portal and the bore's roof
## (a heightmap can't overhang: the terrain is only the floor, the notch under the roof and the hill round it).
## Local frame: al along out (the gate point gc is the mouth, the face "face" m behind it), lat across.
##   the bench    flat at the mouth's floor (the ground just out front), "apron" m out, "apron_w" m each side, faded
##   the hill     the ground behind the face kept at least "hill_h" m over the floor ("hill_w" each side), so the face
##                stands over the portal whatever the slope does
##   the notch    the arch's floor: flat, "w" m each side, "bore" m into the hill, up to the rubble that SEALS it (the
##                Developer 2026-11-04: "the gate should be closed for gameplay point of view (so pilots can't get in and
##                get stuck)"; HiveSite puts a hard box on the choke)
## Returns the floor's height (the mouth_y of the point, the mesh's origin).
func _drift_gate(hts: PackedFloat32Array, map: PackedByteArray, paint: PackedByteArray, g: Dictionary, gc: Vector2,
		out: Vector2, n_churn: FastNoiseLite) -> float:
	var side := Vector2(-out.y, out.x)
	var face := float(g.get("face", 40.0))
	var w := float(g.get("w", 56.0))
	var bore := float(g.get("bore", 30.0))
	var hill_h := float(g.get("hill_h", 95.0))
	var hill_w := float(g.get("hill_w", 220.0))
	var apron := float(g.get("apron", 260.0))
	var apron_w := float(g.get("apron_w", 250.0))
	var gy := 0.0
	for a in [0.0, 60.0, 120.0]:
		for l in [-80.0, 0.0, 80.0]:
			var q: Vector2 = gc + out * a + side * l
			gy += _bilin(hts, q.x, q.y) / 9.0
	var reach := apron + 420.0
	var i0 := clampi(int((gc.x - reach + HALF) / CELL), 0, N - 1)
	var i1 := clampi(int((gc.x + reach + HALF) / CELL) + 1, 0, N - 1)
	var j0 := clampi(int((gc.y - reach + HALF) / CELL), 0, N - 1)
	var j1 := clampi(int((gc.y + reach + HALF) / CELL) + 1, 0, N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var p := Vector2(x, z)
			var k := j * N + i
			var h := hts[k]
			var al := (p - gc).dot(out)
			var lat := absf((p - gc).dot(side))
			var bk := -face - al  # (how far behind the face)
			# the hill: at least hill_h over the floor behind the face, rising over 40 m, faded at the sides and
			# back down to the natural ground 380 m behind
			var hl := (1.0 - smoothstep(hill_w, hill_w + 160.0, lat)) * (1.0 - smoothstep(260.0, 380.0, bk))
			if bk > 0.0 and hl > 0.0:
				var top := gy + hill_h * smoothstep(0.0, 40.0, bk) * (0.92 + 0.16 * (n_churn.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5))
				h = maxf(h, lerpf(h, top, hl))
			# the bench: the floor's height in front of the face, faded at its sides and far end
			var wb := (1.0 - smoothstep(apron_w, apron_w + 140.0, lat)) * (1.0 - smoothstep(apron, apron + 160.0, al))
			if bk <= 0.0 and wb > 0.0:
				h = lerpf(h, gy, wb)
				h += 0.8 * wb * (n_churn.get_noise_2d(x * 1.7, z * 1.7))  # (churned, never a step)
			# the notch: the bore's flat floor into the hill, its walls rising under the mesh's lining
			if bk > -20.0 and bk < bore + 40.0:
				var nf := 1.0 - smoothstep(bore, bore + 40.0, bk)
				h = minf(h, lerpf(h, gy, nf * (1.0 - smoothstep(w, w + 40.0, lat))))
			hts[k] = h
			var flat := maxf(wb if bk <= 0.0 else 0.0, 1.0 - smoothstep(w + 20.0, w + 90.0, lat) if bk > -20.0 and bk < bore + 60.0 else 0.0)
			map[k * 4] = maxi(map[k * 4], int(255.0 * clampf(flat, 0.0, 1.0)))
			# churned rock spilled out of the mouth onto the bench, scorch round it from the fighting
			var ch := (1.0 - smoothstep(w * 0.8, w * 2.6, lat + maxf(0.0, al) * 0.35)) * (1.0 - smoothstep(apron * 0.7, apron * 1.3, al))
			if bk > 0.0:
				ch = 1.0 - smoothstep(w, w + 30.0, lat)
			paint[k * 4 + 2] = maxi(paint[k * 4 + 2], int(255.0 * clampf(ch, 0.0, 1.0)))
			var sc := (1.0 - smoothstep(60.0, 380.0, p.distance_to(gc + out * 80.0))) * (0.55 + 0.45 * (n_churn.get_noise_2d(x * 0.3, z * 0.3) * 0.5 + 0.5))
			paint[k * 4 + 1] = maxi(paint[k * 4 + 1], int(255.0 * clampf(sc, 0.0, 1.0)))
	return gy


## A BURROW (hive "burrows": {"id", "c", "out"}): a small BETA mouth (~10 m: too small for a TSF; HiveSite's
## hive_drift.glb burrow mesh, hard): a low hump of 7 m behind it (40 m back), the ground in front levelled to the mouth's floor and
## churned. Returns the ground's height at the mouth (the mesh's floor).
func _burrow(hts: PackedFloat32Array, map: PackedByteArray, paint: PackedByteArray, b: Dictionary, n_churn: FastNoiseLite) -> float:
	var bc := Vector2(float(b["c"][0]), float(b["c"][1]))
	var out := Vector2(float(b["out"][0]), float(b["out"][1])).normalized()
	var by := _bilin(hts, bc.x + out.x * 15.0, bc.y + out.y * 15.0)
	var reach := 110.0
	var i0 := clampi(int((bc.x - reach + HALF) / CELL), 0, N - 1)
	var i1 := clampi(int((bc.x + reach + HALF) / CELL) + 1, 0, N - 1)
	var j0 := clampi(int((bc.y - reach + HALF) / CELL), 0, N - 1)
	var j1 := clampi(int((bc.y + reach + HALF) / CELL) + 1, 0, N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var p := Vector2(x, z)
			var k := j * N + i
			var al := (p - bc).dot(out)
			var hump := 1.0 - smoothstep(10.0, 50.0, p.distance_to(bc - out * 40.0))
			var pad := 1.0 - smoothstep(30.0, 75.0, p.distance_to(bc + out * 20.0))
			var h := hts[k]
			h = maxf(h, lerpf(h, by + 7.0, hump))
			if al > -8.0:  # (the floor in front last: the 31 m grid would carry the hump onto the mouth)
				h = lerpf(h, by, pad)
			hts[k] = h
			paint[k * 4 + 2] = maxi(paint[k * 4 + 2], int(255.0 * pad * (0.6 + 0.4 * (n_churn.get_noise_2d(x, z) * 0.5 + 0.5))))
			map[k * 4] = maxi(map[k * 4], int(255.0 * pad))
	return _bilin(hts, bc.x + out.x * 1.5, bc.y + out.y * 1.5)  # (the carved ground at the mouth: the mesh's floor)


## A drift mouth's BETA trails: three worn grooves fanning out from the bench's far edge, 1.5-3 km.
func _drift_trails(hts: PackedFloat32Array, paint: PackedByteArray, g: Dictionary, gc: Vector2, out: Vector2, n_wob: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(g["id"]))
	for f in 3:
		var a := (f - 1) * 0.42 + rng.randf_range(-0.12, 0.12)
		var p0 := gc + out * float(g.get("apron", 260.0))
		_groove(hts, paint, p0, p0 + out.rotated(a) * rng.randf_range(1500.0, 3000.0), 22.0, 1.0, 0.7, n_wob)


func _bilin(hts: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 1.001)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * N + i
	return lerpf(lerpf(hts[k], hts[k + 1], fx - i), lerpf(hts[k + N], hts[k + N + 1], fx - i), fz - j)


func _sample(hts: PackedFloat32Array, x: float, z: float) -> float:
	var i := clampi(int(round((x + HALF) / CELL)), 0, N - 1)
	var j := clampi(int(round((z + HALF) / CELL)), 0, N - 1)
	return hts[j * N + i]


func _save(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(bytes)
	f.close()
	print("wrote %s (%d bytes raw)" % [path, bytes.size()])


## A top-down hillshade (2x exaggerated) in the barren palette, the gates black, the monument pale, a 2 km grid.
func _preview(hts: PackedFloat32Array, gates: Array, path: String) -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var sun := Vector3(-0.5, 0.8, -0.35).normalized()
	for j in N:
		for i in N:
			var k := j * N + i
			var hx := hts[mini(k + 1, N * N - 1)] - hts[maxi(k - 1, 0)]
			var hz := hts[mini(k + N, N * N - 1)] - hts[maxi(k - N, 0)]
			var nrm := Vector3(-hx * 2.0, 2.0 * CELL, -hz * 2.0).normalized()
			var l := clampf(nrm.dot(sun), 0.0, 1.0) * 0.9 + 0.25
			var e := clampf((hts[k] - plain + 20.0) / 220.0, 0.0, 1.0)
			var c := Color(0.44, 0.40, 0.35).lerp(Color(0.62, 0.56, 0.46), e) * l
			img.set_pixel(i, j, c)
	for gx in range(-16000, 16001, 2000):
		var ii := int((gx + HALF) / CELL)
		for t in N:
			if ii >= 0 and ii < N:
				img.set_pixel(ii, t, img.get_pixel(ii, t).lerp(Color(0.1, 0.2, 0.3), 0.25))
				img.set_pixel(t, ii, img.get_pixel(t, ii).lerp(Color(0.1, 0.2, 0.3), 0.25))
	for g in gates:
		var gi := int((float(g["c"][0]) + HALF) / CELL)
		var gj := int((float(g["c"][1]) + HALF) / CELL)
		var rr := int(float(g["r"]) / CELL) + 1
		for dj in range(-rr - 3, rr + 4):
			for di in range(-rr - 3, rr + 4):
				var dd := sqrt(float(di * di + dj * dj))
				if gi + di < 0 or gi + di >= N or gj + dj < 0 or gj + dj >= N:
					continue
				if dd <= rr:
					img.set_pixel(gi + di, gj + dj, Color(0.05, 0.05, 0.06))
				elif dd <= rr + 3 and dd > rr + 1.5:
					img.set_pixel(gi + di, gj + dj, Color(0.95, 0.35, 0.15))
	img.save_png(path)
	print("preview %s" % path)
