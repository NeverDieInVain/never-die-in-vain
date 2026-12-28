class_name LandmarkRocks
extends RefCounted
## BIG ROCKS (Landmarks' "rocks" step; docs/graphics_overhaul.md 1a): the rocks big enough to hurt an
## 18 m TSF, as world data. The Developer (2026-10-13): the small cosmetic stuff (GROUND DETAIL) a
## machine just crushes, client side, no damage; "anything large enough to damage a mech can be
## permanently placed and have collision server side". So GROUND DETAIL's rocks stay under 3 m and
## these are the big ones: OUTCROPS of two to four rocks (5-10 m tall, 6-10 m across) on the slopes and
## the hilltops, and the odd lone FIELD BOULDER (4.5-6 m across) on open flat ground; every rock at least
## ~0.7 of its width and 3.8 m tall (median 5.3 m, the tallest crags 11 m). Sparse: a feature
## every kilometre or two, not a rock garden.
##
## RULES, not coordinates, as every landmark: a 560 m grid over the zone, each cell seeded from the
## zone's seed and its indices; a cell's best spot (the steepest slope or the most of a knoll among a
## few tries) takes an outcrop if it's steep or high enough and its roll says so, a flat open one now
## and then a field boulder. Clear of everything Landmarks keeps clear (the airfield and approaches,
## the starts, pads, posts and the missions' way up from them, every named place and the 600 m round
## it, the routes between them, the towns, REFUGEE EXTRACTION's ground, the roads, the rail, the water,
## the other landmarks and the zone's hard props), of the forests (a rock under the canopy is a rock
## nobody sees till they hit it), the farmland, the buildings and the trees. Built on every machine
## alike (Landmarks is: its setting is checked at Net's join), whatever the graphics settings.
##
## COLLISION: an oriented box per rock (Landmarks._solid, a little inside the rock's lumps), so
## Props.collide stops a TSF (a crash into it hurts as any hard landmark: main._props_collision), it
## can stand on top, and Props.obstacle_top shows them to the autopilots and the formation (hopped
## like a roof). DRAWING: GROUND DETAIL's boulder meshes once more subdivided (GroundDetail.rock_mesh)
## and its material (painted, lit as the ground; the same in CLASSIC: they must be seen in every
## setting), a MultiMesh per 2 km chunk, each rock dissolving by its own distance by GONE: no pop.
## GROUND DETAIL scatters scree round them (lm.built["rocks"]).

const CELL := 560.0
const GONE := 6000.0
const P_OUTCROP := 0.34  # a steep or high cell's chance of an outcrop
const P_FIELD := 0.035  # a flat open cell's chance of a field boulder
const BAN := Landmarks.B_KEEP | Landmarks.B_AIR | Landmarks.B_TOWN | Landmarks.B_WALK | Landmarks.B_SITE | Landmarks.B_BUILT \
	| Landmarks.B_ROUTE | Landmarks.B_ROAD | Landmarks.B_MAIN | Landmarks.B_RAIL | Landmarks.B_FLY | Landmarks.B_TALL \
	| Landmarks.B_WATER | Landmarks.B_HARD  # (not B_NEAR, the pylons' 600 m: these are low; B_KEEP's 170 m holds)


static func build(lm: Landmarks) -> void:
	var boxes: Array = GroundDetail.rock_boxes()
	var r := RandomNumberGenerator.new()
	var xfs := []
	var cus := []
	var n := int((Terrain.SIZE - 1000.0) / CELL)
	var x0 := -Terrain.HALF + 500.0
	var n_out := 0
	var n_field := 0
	var n_rocks := 0
	for j in n:
		for i in n:
			r.seed = ((i * 73856093) ^ (j * 19349663) ^ (lm.seed0 * 83492791) ^ 0x5eed) & 0x7fffffffffff
			# the cell's best spot among a few tries: the steepest, or the most of a knoll
			var best := Vector2.INF
			var best_s := -1.0
			var best_flat := Vector2.INF
			for k in 5:
				var q := Vector2(x0 + (i + 0.1 + 0.8 * r.randf()) * CELL, x0 + (j + 0.1 + 0.8 * r.randf()) * CELL)
				if lm._bits(q) & BAN:
					continue  # (the raster first: most of a valley's tries end here, cheaply)
				var zm := Terrain.zone_at(q.x, q.y)
				if zm.a > 0.3 or zm.g > 0.45 or zm.b > 0.35:
					continue  # (and the zone map: the forests, the farmland, the water)
				var slope := 1.0 - Terrain.normal(q.x, q.y).y
				var h := Terrain.height(q.x, q.y)
				var ring := 0.0
				for a in 4:
					var an := TAU * a / 4.0 + 0.4
					ring += Terrain.height(q.x + cos(an) * 140.0, q.y + sin(an) * 140.0)
				var knoll := h - ring / 4.0
				var s := maxf(smoothstep(0.07, 0.3, slope), smoothstep(5.0, 30.0, knoll))
				if s > best_s:
					best_s = s
					best = q
				if slope < 0.04 and not best_flat.is_finite():
					best_flat = q
			var roll := r.randf()
			if best_s > 0.3 and roll < P_OUTCROP and _ok(lm, best, 34.0):
				n_rocks += _outcrop(lm, r, best, best_s, boxes, xfs, cus)
				n_out += 1
			elif best_flat.is_finite() and roll > 1.0 - P_FIELD and _ok(lm, best_flat, 18.0):
				n_rocks += _boulder(lm, r, best_flat, boxes, xfs, cus)
				n_field += 1
	if not xfs.is_empty():
		# one set of chunks per boulder kind, each its own mesh (GroundDetail.split_kinds: the three-kind
		# mesh made every rock run all three's vertices)
		var kms: Array = GroundDetail.rock_kind_meshes()
		for k in kms.size():
			var kx := []
			var kc := []
			for i in xfs.size():
				if int((cus[i] as Color).r) == k:
					kx.append(xfs[i])
					kc.append(cus[i])
			if not kx.is_empty() and kms[k] != null:
				lm._mm_chunks(kms[k], kx, GroundDetail.material(), 0.0, GONE + 1500.0, kc)
	lm.built["rocks_n"] = [n_out, n_field, n_rocks]


## Free for a rock group of radius rad at q.
static func _ok(lm: Landmarks, q: Vector2, rad: float) -> bool:
	if absf(q.x) > Terrain.HALF - 500.0 or absf(q.y) > Terrain.HALF - 500.0:
		return false
	if lm._bits_r(q, rad + 25.0) & BAN or lm._bits_r(q, rad * 0.5) & BAN:
		return false
	if lm._wet(q.x, q.y) or (Terrain.has_sea() and Terrain.height(q.x, q.y) < Terrain.sea_level + 4.0):
		return false
	for k in 5:
		var e := q if k == 0 else q + Vector2.from_angle(TAU * k / 4.0) * rad
		var zm := Terrain.zone_at(e.x, e.y)
		if zm.a > 0.3 or zm.g > 0.45 or zm.b > 0.35:
			return false  # (the forest, the farmland, the water)
	if lm._route_near(q, rad + 120.0):
		return false
	return not lm._props_near(q, rad + 12.0, true)


## An outcrop at q: a main rock and one to three round it, bigger and taller the steeper or higher
## the spot (s 0..1).
static func _outcrop(lm: Landmarks, r: RandomNumberGenerator, q: Vector2, s: float, boxes: Array, xfs: Array, cus: Array) -> int:
	var main := r.randf_range(6.0, 8.0) + 2.0 * s
	var nm := Terrain.normal(q.x, q.y)
	var down := Vector2(nm.x, nm.z)
	var count := 1 + 1 + r.randi() % 3
	var rad := 0.0
	for k in count:
		var w := main if k == 0 else main * r.randf_range(0.55, 0.8)
		var o := Vector2.ZERO
		if k > 0:
			o = Vector2.from_angle(r.randf() * TAU) * (main + w) * r.randf_range(0.32, 0.5)
			o += down.normalized() * w * 0.4 if down.length() > 0.05 else Vector2.ZERO  # (the ones that came down the slope)
		var kind: int = 2 if r.randf() < 0.45 else (0 if r.randf() < 0.6 else 1)
		var tall := r.randf_range(0.85, 1.15) * (1.0 + 0.3 * s if kind == 2 else 1.0)
		_rock(lm, r, q + o, kind, w, tall, boxes, xfs, cus)
		rad = maxf(rad, o.length() + w * 0.6)
	lm._ban_disc(q, rad + 6.0, Landmarks.B_BUILT)
	lm.built["rocks"].append([q, rad, count])
	return count


static func _boulder(lm: Landmarks, r: RandomNumberGenerator, q: Vector2, boxes: Array, xfs: Array, cus: Array) -> int:
	var w := r.randf_range(4.5, 6.0)
	_rock(lm, r, q, r.randi() % 3, w, r.randf_range(0.85, 1.05), boxes, xfs, cus)
	lm._ban_disc(q, w * 0.6 + 6.0, Landmarks.B_BUILT)
	lm.built["rocks"].append([q, w * 0.6, 1])
	return 1


## One rock of `kind` w m across (its wider way), tall its height factor, at q: sunk to the lowest
## ground under it, turned, a little tilted; drawn, and its box solid.
static func _rock(lm: Landmarks, r: RandomNumberGenerator, q: Vector2, kind: int, w: float, tall: float, boxes: Array, xfs: Array, cus: Array) -> void:
	var b: AABB = boxes[kind]
	var k := w / maxf(maxf(b.size.x, b.size.z), 0.01)
	# (a big rock stands up: at least ~0.7 of its width and ~3.8 m tall, whatever its kind; the slab
	# kind would otherwise lie 2 m high and 9 m wide)
	var sc := Vector3(k * r.randf_range(0.9, 1.1), maxf(k, maxf(0.7 * w, 3.8) / maxf(b.size.y, 0.01)) * tall, k * r.randf_range(0.9, 1.1))
	var yaw := r.randf() * TAU
	var lo := Terrain.height(q.x, q.y)
	for a in 4:
		var e := q + Vector2.from_angle(TAU * a / 4.0 + yaw) * w * 0.45
		lo = minf(lo, Terrain.height(e.x, e.y))
	var hgt := b.size.y * sc.y
	var at := Vector3(q.x, lo - 0.1 * hgt, q.y)
	var tilt := Vector2(r.randf_range(-0.08, 0.08), r.randf_range(-0.08, 0.08))
	var xf := Transform3D(Basis.from_euler(Vector3(tilt.x, yaw, tilt.y)) * Basis.from_scale(sc), at)
	xfs.append(xf)
	if Landmarks._log:
		LogBatch.out("LANDMARKS rock kind %d at %s scale %s: %.1f m across, %.1f m tall" % [kind, str(at.round()), str(sc), maxf(b.size.x * sc.x, b.size.z * sc.z), hgt])
	cus.append(Color(kind, GONE, r.randf_range(0.86, 1.04), 0.0))
	# the solid: a little inside the lumps sideways, from below the ground to just under the top
	var c := xf * b.get_center()
	var h := Vector3(b.size.x * sc.x * 0.41, b.size.y * sc.y * 0.47, b.size.z * sc.z * 0.41)
	lm._solid(c, h, yaw)
