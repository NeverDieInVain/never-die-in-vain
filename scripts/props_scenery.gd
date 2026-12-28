extends "res://scripts/props_streets.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 7: corridor scenery: tree solids, trees, bridge, poles and wires, industry sites
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.



## Register a breakable; returns its prop id. The MultiMesh instance is attached later (_attach).
func _add_tree_solid(box: AABB, kind: int, size: float) -> int:
	var id := tree_solids.size()
	tree_solids.append(box)
	prop_kind.append(kind)
	prop_size.append(size)
	broken.append(0)
	_prop_mm.append(-1)
	_prop_inst.append(-1)
	prop_hx.append(0.0)
	prop_hz.append(0.0)
	prop_yaw.append(0.0)
	prop_hp.append(3.0 if kind == KIND_POLE else 1.5 + 3.0 * size)  # (trees: 3-6 rounds of 36 mm; buildings set their own)
	_prop_far_mm.append(-1)
	_prop_far_inst.append(-1)
	var c0 := _cell(box.position)
	var c1 := _cell(box.end)
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var k := Vector2i(cx, cz)
			if not _tree_grid.has(k):
				_tree_grid[k] = []
			_tree_grid[k].append(id)
	return id


## A batch of breakables: one MultiMesh, instance i drawing prop ids[i]. xfs, cus: what its instances were laid from (kept:
## _mm_xf; left out, they're read back from the MultiMesh when a prop breaks, a wait for the renderer).
func _attach(mm: MultiMesh, ids: Array, xfs: Array = [], cus: Array = []) -> void:
	var mi := _mms.size()
	_mms.append(mm)
	if not xfs.is_empty():
		_mm_xf[mi] = xfs
	if not cus.is_empty():
		_mm_cu[mi] = cus
	for i in ids.size():
		_prop_mm[ids[i]] = mi
		_prop_inst[ids[i]] = i


func _trees() -> void:
	var kinds := [_species_mesh(SP_SUGI), _species_mesh(SP_KEYAKI)]
	var heights: Array = [SPECIES_H[SP_SUGI], SPECIES_H[SP_KEYAKI]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var clump := FastNoiseLite.new()
	clump.seed = 8
	clump.frequency = 1.0 / 1400.0
	var mix := FastNoiseLite.new()  # conifer vs. broadleaf stands
	mix.seed = 41
	mix.frequency = 1.0 / 2600.0
	# Keep trees out of the industrial district's buildings.
	var keep_out: Array[AABB] = []
	for s in solids:
		keep_out.append(s.grow(6.0))
	var n := int(32000.0 / TREE_CHUNK)
	for cj in n:
		for ci in n:
			var x0 := -16000.0 + ci * TREE_CHUNK
			var z0 := -16000.0 + cj * TREE_CHUNK
			var xforms := [[], []]
			var tints := [[], []]
			var ids := [[], []]
			for k in 220:
				var x := x0 + rng.randf() * TREE_CHUNK
				var z := z0 + rng.randf() * TREE_CHUNK
				if clump.get_noise_2d(x, z) < 0.15 or Terrain.road_mask(x, z) > 0.0 or absf(x - Terrain.road_x(z)) < 60.0:
					continue
				var h := Terrain.height(x, z)
				if h > 260.0 or Terrain.normal(x, z).y < 0.85:
					continue
				if z > 4000.0 and z < 7800.0 and _inside_any(keep_out, Vector3(x, h + 1.0, z)):
					continue
				# Broadleaf in the lowlands, conifers higher up, mixed by a slow noise.
				var leafy := mix.get_noise_2d(x, z) + (120.0 - h) / 300.0 + rng.randf_range(-0.25, 0.25) > 0.0
				var kind := 1 if leafy else 0
				var s := rng.randf_range(0.7, 1.4)
				var sy := s * rng.randf_range(0.8, 1.3)
				xforms[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, sy, s)), Vector3(x, h - 0.5, z)))
				var t := rng.randf_range(0.85, 1.12)
				tints[kind].append(Color(t * rng.randf_range(0.95, 1.05), t, t * rng.randf_range(0.9, 1.0)))
				var hw := 2.5 * s
				ids[kind].append(_add_tree_solid(AABB(Vector3(x - hw, h - 0.5, z - hw), Vector3(hw * 2.0, heights[kind] * sy, hw * 2.0)), kind, s))
			for kind in 2:
				var list: Array = xforms[kind]
				if list.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = kinds[kind]
				mm.instance_count = list.size()
				for i in list.size():
					mm.set_instance_transform(i, list[i])
					mm.set_instance_color(i, tints[kind][i])
				_attach(mm, ids[kind], list)
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.material_override = _tree_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.visibility_range_end = tree_far
				mmi.custom_aabb = _bounds(kinds[kind], list)
				add_child(mmi)
				_tree_mmis.append([mmi, [SP_SUGI, SP_KEYAKI][kind]])


func _inside_any(boxes: Array[AABB], p: Vector3) -> bool:
	for b in boxes:
		if b.has_point(p):
			return true
	return false


func _bridge() -> void:
	# Find where the highway crosses the river.
	var best_z := 0.0
	var best := INF
	for i in 4000:
		var z := -2000.0 + i * 2.0
		var rx := Terrain.road_x(z)
		var d := absf(z - (2500.0 + 1500.0 * sin(rx / 4300.0)))
		if d < best:
			best = d
			best_z = z
	var z_a := best_z + 330.0
	var z_b := best_z - 330.0
	var h_a := Terrain.height(Terrain.road_x(z_a), z_a)
	var h_b := Terrain.height(Terrain.road_x(z_b), z_b)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck := Color(0.42, 0.42, 0.42)
	var steps := 33
	for i in steps:
		var za := lerpf(z_a, z_b, float(i) / steps)
		var zb := lerpf(z_a, z_b, float(i + 1) / steps)
		var zm := (za + zb) * 0.5
		var x := Terrain.road_x(zm)
		var h := lerpf(h_a, h_b, (float(i) + 0.5) / steps)
		var seg := AABB(Vector3(x - 13.0, h - 2.5, minf(za, zb)), Vector3(26.0, 2.5, absf(za - zb) + 0.5))
		_box(st, seg, deck)
		_box(st, AABB(Vector3(x - 13.0, h, minf(za, zb)), Vector3(0.8, 1.2, absf(za - zb))), deck * 0.8)
		_box(st, AABB(Vector3(x + 12.2, h, minf(za, zb)), Vector3(0.8, 1.2, absf(za - zb))), deck * 0.8)
		solids.append(seg)
		if i % 4 == 2:
			var ground := Terrain.height(x, zm)
			var tall := h - 2.5 - ground + 2.0
			if tall > 1.0:
				var pier := AABB(Vector3(x - 5.0, ground - 2.0, zm - 2.5), Vector3(10.0, tall, 5.0))
				_box(st, pier, Color(0.36, 0.36, 0.35))
				# Pier cap: a slightly wider dark beam under the deck.
				_box(st, AABB(Vector3(x - 7.0, h - 4.0, zm - 3.0), Vector3(14.0, 1.5, 6.0)), Color(0.3, 0.3, 0.29))
				solids.append(pier)
	_add(st)
	Game.bridge_z = best_z


## The telegraph line along the highway: creosoted wooden poles with two crossarms and their
## insulators, every POLE_GAP metres, with the wires sagging between them. Breakables, like the
## trees: a TSF snaps a pole and the wires on either side drop. Batched per 2 km of road.
## THE FRONT (scripts/front_band.gd, the band the ground and GROUND DETAIL use): through it the line is
## wrecked (pole_fate): in its heart the poles are gone (a charred base left here and there); toward its
## edges some snapped (the lower part standing, the top lying by it), some fallen flat, some leaning
## hard, fewer standing the deeper in. World data from the mission and the zone, the same on every
## machine (whatever the graphics): only the standing and leaning ones are breakables with collision;
## the snapped, fallen and gone are cosmetic, no collision, nothing networked. No wires but between two
## standing poles.
func _poles(z_top := 14500.0, z_end := -9000.0) -> void:
	var pole_mesh := _pole_mesh()
	var wire_mesh := _wire_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	FrontBand.ensure()
	var wreck_stumps: Array = []  # (THE FRONT: cosmetic, one batch each for the whole line)
	var wreck_lying: Array = []
	var chunk := 2000.0
	var prev := []  # [id, top-of-pole transform] of the previous pole, if the line runs on
	var z0 := z_top
	while z0 > z_end:
		var xfs: Array = []
		var ids: Array = []
		var tints: Array = []
		var wires: Array = []  # [transform, pole a, pole b]
		var z := z0
		while z > maxf(z0 - chunk, z_end):
			var gap_here := absf(z - Game.bridge_z) < 380.0  # the river: no poles out in the water
			if gap_here:
				prev = []
				z -= POLE_GAP
				continue
			var x := Terrain.road_x(z) + POLE_SIDE
			var g := Terrain.height(x, z)
			var along := Vector3(Terrain.road_x(z - 1.0) - Terrain.road_x(z + 1.0), 0.0, -2.0).normalized()
			var b := Basis(Vector3.UP, atan2(along.x, along.z))
			var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), deg_to_rad(rng.randf_range(0.0, 1.8)))
			var xf := Transform3D(lean * b, Vector3(x, g - 0.5, z))
			var t := rng.randf_range(0.8, 1.15)
			var tint := Color(t, t * rng.randf_range(0.94, 1.0), t * rng.randf_range(0.88, 1.0))
			var fate := pole_fate(x, z)
			if fate != FATE_UP:
				# THE FRONT: wrecked (the same rng draws as a standing pole: the rest of the line unchanged)
				prev = []
				var h := FrontBand._hash(x * 0.53 + 7.0, z * 0.47 - 3.0)
				var fall := Basis(Vector3.UP, h * TAU)  # (the way it went down)
				if fate == FATE_LEAN:
					xf = Transform3D(Basis(fall.x, deg_to_rad(14.0 + 16.0 * h)) * b, Vector3(x, g - 0.5, z))
				elif fate == FATE_SNAPPED or fate == FATE_BASE:
					var sh := 1.2 + 3.8 * h if fate == FATE_SNAPPED else 0.5 + 0.9 * h
					wreck_stumps.append(Transform3D(b * Basis.from_scale(Vector3(1.0, sh, 1.0)), Vector3(x, g - 0.3, z)))
					if fate == FATE_SNAPPED:
						# (the top lying where it fell, its foot by the stump)
						var dir := fall * Vector3(0, 0, 1)
						var lie := Basis(dir.cross(Vector3.UP).normalized(), -(PI * 0.5 - 0.04)) * fall  # (its top out along dir)
						wreck_lying.append(Transform3D(lie, Vector3(x, Terrain.height(x + dir.x * 6.0, z + dir.z * 6.0) + 0.25, z) + dir * (sh + 0.4)))
					z -= POLE_GAP
					continue
				elif fate == FATE_FALLEN:
					var dir := fall * Vector3(0, 0, 1)
					var lie := Basis(dir.cross(Vector3.UP).normalized(), -(PI * 0.5 - 0.03)) * fall
					wreck_lying.append(Transform3D(lie, Vector3(x, Terrain.height(x + dir.x * 6.0, z + dir.z * 6.0) + 0.3, z)))
					z -= POLE_GAP
					continue
				else:  # FATE_GONE
					z -= POLE_GAP
					continue
			var id := _add_tree_solid(AABB(Vector3(x - 1.8, g - 0.5, z - 1.8), Vector3(3.6, POLE_H, 3.6)), KIND_POLE, 1.0)
			xfs.append(xf)
			ids.append(id)
			tints.append(tint)
			if fate == FATE_LEAN:
				z -= POLE_GAP  # (leaning hard: its wires are down)
				continue
			if not prev.is_empty():
				var a: Transform3D = prev[1]
				var span := xf.origin - a.origin
				var side := a.basis.x.slide(Vector3.UP).normalized()
				wires.append([Transform3D(Basis(side, Vector3.UP, span), a.origin), prev[0], id])
			prev = [id, xf]
			z -= POLE_GAP
		z0 -= chunk
		if xfs.is_empty():
			continue
		var mm := _batch(pole_mesh, xfs, tints, 3500.0)
		_attach(mm, ids, xfs)
		if not wires.is_empty():
			var wx: Array = []
			for w in wires:
				wx.append(w[0])
			var wm := _batch(wire_mesh, wx, [], 1600.0)
			for i in wires.size():
				for pid in [wires[i][1], wires[i][2]]:
					if not _pole_wires.has(pid):
						_pole_wires[pid] = []
					_pole_wires[pid].append([wm, i])
	if not wreck_stumps.is_empty():
		var sm := _pole_stump_mesh()
		_batch(sm, wreck_stumps, [], 3500.0)
	if not wreck_lying.is_empty():
		_batch(pole_mesh, wreck_lying, [], 3500.0)


static func pole_fate(x: float, z: float) -> int:
	if not _poles_wrecked or not FrontBand.has or not FrontBand.near(Vector2(x, z)):
		return FATE_UP
	var w := FrontBand.war(Vector2(x, z))
	if w <= 0.12:
		return FATE_UP
	var h := FrontBand._hash(x * 0.31 + 11.0, z * 0.37 + 5.0)
	if w >= 0.75:
		return FATE_BASE if h < 0.3 else FATE_GONE
	if h < 1.0 - smoothstep(0.12, 0.7, w):
		return FATE_UP
	var h2 := FrontBand._hash(x * 0.71 - 2.0, z * 0.19 + 9.0)
	return FATE_LEAN if h2 < 0.3 else (FATE_SNAPPED if h2 < 0.65 else FATE_FALLEN)


## A snapped telegraph pole's charred lower part (unit height: scaled up the y to where it broke), the
## break splintered.
func _pole_stump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var char_c := Color(0.07, 0.055, 0.045)
	var wood := Color(0.42, 0.33, 0.22)
	_prism(st, Vector3.ZERO, 0.34, 0.31, 0.88, 6, char_c, wood, true, 0.3)
	for i in 3:  # (splinters)
		var a := TAU * i / 3.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		_tri(st, Vector3(0, 0.86, 0) + d * 0.3, Vector3(0, 0.86, 0) + d.rotated(Vector3.UP, 0.7) * 0.3, Vector3(0, 1.0 + 0.08 * i, 0) + d * 0.2, wood * 0.8, Vector3(0, 0.5, 0))
	st.generate_normals()
	return st.commit()


## One MultiMesh of `mesh` at these transforms (optionally tinted), drawn out to `range_end`.
func _batch(mesh: Mesh, xfs: Array, tints: Array, range_end: float, mat: Material = null) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not tints.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if not tints.is_empty():
			mm.set_instance_color(i, tints[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat if mat else _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = range_end
	mmi.custom_aabb = _bounds(mesh, xfs)
	add_child(mmi)
	return mm


## A fixed AABB for a MultiMesh of breakables (trees, poles, wires): their bounds as placed. The
## renderer would otherwise re-fit it to the instances, and one snapped or shattered (parked at
## _hidden, 9999 m under the map) would drag its centre kilometres off: the visibility range is
## measured from there, and the whole batch would drop out (or stay drawn) at the wrong range.
func _bounds(mesh: Mesh, xfs: Array) -> AABB:
	if xfs.is_empty():
		return AABB()
	var lo: Vector3 = (xfs[0] as Transform3D).origin
	var hi := lo
	for xf in xfs:
		var o: Vector3 = (xf as Transform3D).origin
		lo = lo.min(o)
		hi = hi.max(o)
	var ma := mesh.get_aabb()
	var ext := ma.position.abs().max(ma.end.abs())
	return AABB(lo, hi - lo).grow(maxf(ext.x, maxf(ext.y, ext.z)) * 2.5 + 2.0)  # (instance scales stay under 2.5)


## Telegraph pole (local: base at the origin, line along z, crossarms along x; ~110 triangles).
## Weathered dark creosote, two grey-brown crossarms, white ceramic insulators, a bolt-on brace.
func _pole_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var creosote := Color(0.15, 0.10, 0.065)
	var arm := Color(0.27, 0.20, 0.13)
	var ceramic := Color(0.74, 0.73, 0.68)
	var iron := Color(0.16, 0.15, 0.15)
	# The pole: a tapered hexagonal post, blackened at the foot where the creosote soaked in.
	_prism(st, Vector3.ZERO, 0.34, 0.30, 2.5, 6, creosote * 0.7, Color(), false, 0.3)
	_prism(st, Vector3(0, 2.5, 0), 0.30, 0.21, POLE_H - 2.5, 6, creosote, creosote * 0.8, true, 0.3)
	# Crossarms on the line-side face, the top one longer.
	var arms := [[POLE_H - 1.0, 1.75, [-1.45, -0.6, 0.6, 1.45]], [POLE_H - 2.3, 1.3, [-1.0, 1.0]]]
	for a in arms:
		var y: float = a[0]
		var hw: float = a[1]
		_box(st, AABB(Vector3(-hw, y, 0.2), Vector3(hw * 2.0, 0.26, 0.24)), arm)
		for ix in a[2]:
			var x: float = ix
			_box(st, AABB(Vector3(x - 0.03, y + 0.26, 0.29), Vector3(0.06, 0.12, 0.06)), iron)  # pin
			_prism(st, Vector3(x, y + 0.36, 0.32), 0.13, 0.08, 0.26, 4, ceramic, ceramic * 0.9, true, PI * 0.25)
		# Diagonal iron braces from the arm down to the pole.
		for s in [-1.0, 1.0]:
			_strut(st, Vector3(s * hw * 0.55, y, 0.32), Vector3(0, y - 0.9, 0.24), 0.05, iron)
	# A small weather cap on top.
	_prism(st, Vector3(0, POLE_H, 0), 0.24, 0.0, 0.18, 4, creosote * 0.6, creosote * 0.6, true, PI * 0.25)
	st.generate_normals()
	return st.commit()


## The wires of one span (local: from the near pole's base at the origin; the instance basis's
## z column is the whole span to the next pole's base). Four sagging lines off the top
## crossarm, each a cross of two thin ribbons so they read from any side.
func _wire_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.07, 0.07, 0.07)
	var y := POLE_H - 1.0 + 0.62
	var segs := 6
	var w := 0.05
	for x in [-1.45, -0.6, 0.6, 1.45]:
		for i in segs:
			var u0 := float(i) / segs
			var u1 := float(i + 1) / segs
			var p0 := Vector3(x, y - 1.3 * 4.0 * u0 * (1.0 - u0), u0)
			var p1 := Vector3(x, y - 1.3 * 4.0 * u1 * (1.0 - u1), u1)
			_quad(st, p0 + Vector3(0, w, 0), p1 + Vector3(0, w, 0), p1 - Vector3(0, w, 0), p0 - Vector3(0, w, 0), col)
			_quad(st, p0 + Vector3(w, 0, 0), p1 + Vector3(w, 0, 0), p1 - Vector3(w, 0, 0), p0 - Vector3(w, 0, 0), col)
	st.generate_normals()
	return st.commit()


# --- Industrial district -------------------------------------------------------------

func _industry() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	# 0 pitched warehouse, 1 sawtooth hall, 2 flat block, 3 tank farm, 4 boiler + stacks,
	# 5 water tower, 6 gantry crane yard.
	var types := [0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2,
		3, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 6, 6]
	for i in range(types.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = types[i]
		types[i] = types[j]
		types[j] = t
	var sites: Array = []  # [Vector3 centre (x, ground, z), radius, side, type]
	for type in types:
		var r := _site_radius(type)
		var placed := false
		var x := 0.0
		var z := 0.0
		var side := 1.0
		for attempt in 40:
			z = rng.randf_range(4400.0, 7400.0)
			side = -1.0 if rng.randf() < 0.5 else 1.0
			x = Terrain.road_x(z) + side * rng.randf_range(90.0 + r, 520.0)
			var ok := true
			for s in sites:
				if Vector2(x - s[0].x, z - s[0].z).length() < r + float(s[1]) + 12.0:
					ok = false
					break
			if ok:
				placed = true
				break
		if not placed:
			continue
		var g := _ground(x, z, r * 0.7)
		var p := Vector3(x, g, z)
		match type:
			0:
				_warehouse(st, rng, p, side, false)
			1:
				_warehouse(st, rng, p, side, true)
			2:
				_block(st, rng, p, side)
			3:
				_tank_farm(st, rng, p)
			4:
				_boiler(st, rng, p, side)
			5:
				_water_tower(st, rng, p)
			6:
				_crane_yard(st, rng, p)
		sites.append([p, r, side, type])
	_pipe_runs(st, rng, sites)
	# (its own material, the same look under CLASSIC: PROPS STYLE PAINTERLY paints the works' walls as
	# corrugated sheet, the rest of the props' concrete as concrete)
	var m := PropDetail.vc("rough", 2.0, false, 450.0, 0.0, 1.0, "rough")
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("pl_layer_side", 3)
	_add(st).material_override = m


func _site_radius(type: int) -> float:
	match type:
		0, 1:
			return 42.0
		2:
			return 30.0
		3:
			return 34.0
		4:
			return 26.0
		5:
			return 12.0
	return 36.0


## Lowest terrain point over a footprint, so nothing floats.
func _ground(x: float, z: float, r: float) -> float:
	var g := Terrain.height(x, z)
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(r, r), Vector2(-r, r)]:
		g = minf(g, Terrain.height(x + o.x, z + o.y))
	return g


func _jit(rng: RandomNumberGenerator, c: Color) -> Color:
	var k := rng.randf_range(0.9, 1.08)
	return Color(c.r * k, c.g * k, c.b * k)


## Factory hall / warehouse: walls, pitched or sawtooth roof, loading doors, vents.
func _warehouse(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, side: float, sawtooth: bool) -> void:
	var long_z := rng.randf() < 0.6  # most halls run along the road
	var a := rng.randf_range(45.0, 75.0)  # long side
	var b := rng.randf_range(24.0, 42.0)
	var w := b if long_z else a
	var d := a if long_z else b
	var h := rng.randf_range(9.0, 16.0)
	var wall := _jit(rng, WALLS[rng.randi() % WALLS.size()])
	var roof := _jit(rng, ROOFS[rng.randi() % ROOFS.size()])
	var base := AABB(Vector3(p.x - w * 0.5, p.y - 3.0, p.z - d * 0.5), Vector3(w, h + 3.0, d))
	_box(st, base, wall)
	# Darker concrete skirt.
	_box(st, AABB(base.position - Vector3(0.3, 0, 0.3), Vector3(w + 0.6, 4.5, d + 0.6)), wall * 0.72)
	var top := p.y + h
	var rise := 0.0
	if sawtooth:
		rise = rng.randf_range(4.0, 6.0)
		_sawtooth(st, AABB(Vector3(base.position.x, top, base.position.z), Vector3(w, rise, d)), long_z, roof, GLASS)
	else:
		rise = minf(w, d) * rng.randf_range(0.14, 0.22)
		_pitched(st, AABB(Vector3(base.position.x - 0.8, top, base.position.z - 0.8), Vector3(w + 1.6, rise, d + 1.6)), long_z, roof, wall)
		# Ridge vents.
		for k in rng.randi_range(1, 3):
			var t := (float(k) + 0.5) / 3.0 - 0.5
			var vx := p.x + (0.0 if long_z else t * w * 0.7)
			var vz := p.z + (t * d * 0.7 if long_z else 0.0)
			_box(st, AABB(Vector3(vx - 1.5, top + rise - 1.0, vz - 1.5), Vector3(3.0, 3.0, 3.0)), STEEL)
			_box(st, AABB(Vector3(vx - 2.0, top + rise + 2.0, vz - 2.0), Vector3(4.0, 0.6, 4.0)), STEEL * 0.8)
	_doors(st, rng, p, w, d, h, side, long_z)
	solids.append(AABB(base.position, Vector3(w, h + 3.0 + rise, d)))
	# Some halls get a lean-to annex on the far side.
	if rng.randf() < 0.4:
		var aw := rng.randf_range(8.0, 12.0)
		var ah := h * 0.55
		var ax := p.x + side * (w * 0.5 + aw * 0.5) if long_z else p.x
		var az := p.z if long_z else p.z + (d * 0.5 + aw * 0.5)
		var asz := Vector3(aw, ah + 3.0, d * 0.6) if long_z else Vector3(w * 0.6, ah + 3.0, aw)
		var annex := AABB(Vector3(ax - asz.x * 0.5, p.y - 3.0, az - asz.z * 0.5), asz)
		_box(st, annex, wall * 0.9)
		_box(st, AABB(annex.position + Vector3(-0.5, asz.y, -0.5), Vector3(asz.x + 1.0, 0.6, asz.z + 1.0)), roof * 0.85)
		solids.append(annex.grow(0.5))


## Dark loading-door panels on the wall facing the road.
func _doors(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, w: float, d: float, h: float, side: float, long_z: bool) -> void:
	var span := d if long_z else w
	var count := rng.randi_range(1, 3)
	var dh := minf(7.5, h * 0.65)
	for k in count:
		var t := (float(k) + 0.5) / count - 0.5
		var along := t * span * 0.75
		if long_z:
			var fx := p.x - side * (w * 0.5)  # face toward the road
			_box(st, AABB(Vector3(fx - 0.4, p.y, p.z + along - 3.5), Vector3(0.8, dh, 7.0)), DOOR)
			_box(st, AABB(Vector3(fx - 0.7, p.y + dh, p.z + along - 4.5), Vector3(1.4, 0.8, 9.0)), STEEL)
		else:
			var fz := p.z - d * 0.5
			_box(st, AABB(Vector3(p.x + along - 3.5, p.y, fz - 0.4), Vector3(7.0, dh, 0.8)), DOOR)
			_box(st, AABB(Vector3(p.x + along - 4.5, p.y + dh, fz - 0.7), Vector3(9.0, 0.8, 1.4)), STEEL)


## Flat-roofed office / process block with parapet, vents and a stair tower.
func _block(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, side: float) -> void:
	var w := rng.randf_range(22.0, 40.0)
	var d := rng.randf_range(20.0, 36.0)
	var h := rng.randf_range(16.0, 34.0)
	var wall := _jit(rng, WALLS[rng.randi() % WALLS.size()])
	var base := AABB(Vector3(p.x - w * 0.5, p.y - 3.0, p.z - d * 0.5), Vector3(w, h + 3.0, d))
	_box(st, base, wall)
	# Window bands: darker strips proud of the wall on every floor-ish level.
	var y := p.y + 5.0
	while y < p.y + h - 3.0:
		_box(st, AABB(Vector3(base.position.x - 0.3, y, base.position.z - 0.3), Vector3(w + 0.6, 1.6, d + 0.6)), GLASS * 0.62)
		y += 6.0
	var top := p.y + h
	_box(st, AABB(Vector3(base.position.x - 0.4, top, base.position.z - 0.4), Vector3(w + 0.8, 1.2, d + 0.8)), wall * 0.8)
	for k in rng.randi_range(2, 4):
		var vx := p.x + rng.randf_range(-0.35, 0.35) * w
		var vz := p.z + rng.randf_range(-0.35, 0.35) * d
		var vs := rng.randf_range(2.5, 5.0)
		_box(st, AABB(Vector3(vx - vs * 0.5, top, vz - vs * 0.5), Vector3(vs, rng.randf_range(1.5, 3.5), vs)), STEEL * rng.randf_range(0.9, 1.2))
	var sx := p.x + side * (w * 0.5 - 3.0)
	var stair := AABB(Vector3(sx - 3.0, top, p.z + d * 0.5 - 7.0), Vector3(6.0, 4.0, 6.0))
	_box(st, stair, wall * 0.9)
	_doors(st, rng, p, w, d, minf(h, 9.0), side, true)
	solids.append(AABB(base.position, Vector3(w, h + 3.0 + 4.0, d)))


## A cluster of cylindrical storage tanks on concrete plinths.
func _tank_farm(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3) -> void:
	var count := rng.randi_range(2, 4)
	var col := _jit(rng, [WHITE * 0.8, Color(0.45, 0.33, 0.25), Color(0.32, 0.44, 0.42), Color(0.5, 0.49, 0.45)][rng.randi() % 4])
	var spacing := 22.0
	for k in count:
		var cx := p.x + (float(k % 2) - 0.5) * spacing * (1.0 if count > 1 else 0.0)
		var cz := p.z + (float(k >> 1) - 0.5) * spacing * (1.0 if count > 2 else 0.0)
		var r := rng.randf_range(7.5, 10.0)
		var th := rng.randf_range(9.0, 17.0)
		var g := _ground(cx, cz, r)
		var plinth := AABB(Vector3(cx - r - 1.5, g - 2.0, cz - r - 1.5), Vector3(2.0 * r + 3.0, 3.5, 2.0 * r + 3.0))
		_box(st, plinth, Color(0.44, 0.43, 0.40))
		var y0 := g + 1.5
		_prism(st, Vector3(cx, y0, cz), r, r, th, 10, col, Color(), false)
		# A darker girth band and a shallow conical roof.
		_prism(st, Vector3(cx, y0 + th * 0.62, cz), r + 0.25, r + 0.25, 1.2, 10, col * 0.7, Color(), false)
		_prism(st, Vector3(cx, y0 + th, cz), r, r * 0.18, r * 0.22, 10, col * 0.85, col * 0.75, true)
		# Ladder.
		_box(st, AABB(Vector3(cx + r - 0.2, y0, cz - 0.6), Vector3(0.6, th, 1.2)), STEEL)
		solids.append(AABB(plinth.position, Vector3(plinth.size.x, 2.0 + 1.5 + th + r * 0.22, plinth.size.z)))


## Boiler house with one or two banded smokestacks.
func _boiler(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3, side: float) -> void:
	var w := rng.randf_range(18.0, 26.0)
	var d := rng.randf_range(16.0, 24.0)
	var h := rng.randf_range(12.0, 20.0)
	var wall := _jit(rng, [Color(0.45, 0.30, 0.22), Color(0.42, 0.40, 0.37), Color(0.38, 0.39, 0.40)][rng.randi() % 3])
	var base := AABB(Vector3(p.x - w * 0.5, p.y - 3.0, p.z - d * 0.5), Vector3(w, h + 3.0, d))
	_box(st, base, wall)
	_pitched(st, AABB(Vector3(base.position.x - 0.6, p.y + h, base.position.z - 0.6), Vector3(w + 1.2, 4.0, d + 1.2)), true, ROOFS[0], wall)
	_doors(st, rng, p, w, d, h, side, true)
	solids.append(AABB(base.position, Vector3(w, h + 7.0, d)))
	var stacks := 2 if rng.randf() < 0.45 else 1
	for k in stacks:
		var sx := p.x + side * (w * 0.5 + 6.0)
		var sz := p.z + (float(k) - 0.5 * (stacks - 1)) * 12.0
		_chimney(st, Vector3(sx, _ground(sx, sz, 4.0), sz), rng.randf_range(60.0, 95.0), rng.randf_range(3.6, 4.6))


## Tapered octagonal smokestack with red/white bands at the top.
func _chimney(st: SurfaceTool, base: Vector3, tall: float, r0: float) -> void:
	var r1 := r0 * 0.62
	var body := Color(0.47, 0.45, 0.42)
	# [start fraction, end fraction, colour]
	var segs := [[0.0, 0.74, body], [0.74, 0.81, RED], [0.81, 0.88, WHITE], [0.88, 0.95, RED], [0.95, 1.0, Color(0.2, 0.19, 0.18)]]
	for s in segs:
		var f0: float = s[0]
		var f1: float = s[1]
		_prism(st, Vector3(base.x, base.y - 2.0 + tall * f0, base.z), lerpf(r0, r1, f0), lerpf(r0, r1, f1),
			tall * (f1 - f0) + 0.01, 8, s[2], Color(0.08, 0.08, 0.08), f1 == 1.0)
	_box(st, AABB(Vector3(base.x - r0 - 1.0, base.y - 2.0, base.z - r0 - 1.0), Vector3(2.0 * r0 + 2.0, 4.0, 2.0 * r0 + 2.0)), body * 0.85)
	solids.append(AABB(Vector3(base.x - r0, base.y - 2.0, base.z - r0), Vector3(2.0 * r0, tall, 2.0 * r0)))


func _water_tower(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3) -> void:
	var tall := rng.randf_range(24.0, 32.0)
	var leg := 5.0
	var col := _jit(rng, [Color(0.32, 0.44, 0.42), Color(0.5, 0.49, 0.45), Color(0.45, 0.33, 0.25)][rng.randi() % 3])
	for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var lx: float = p.x + o.x * leg
		var lz: float = p.z + o.y * leg
		var lg := Terrain.height(lx, lz) - 1.0
		_box(st, AABB(Vector3(lx - 0.6, lg, lz - 0.6), Vector3(1.2, p.y + tall - lg, 1.2)), STEEL)
	for yy in [tall * 0.35, tall * 0.7]:
		_box(st, AABB(Vector3(p.x - leg, p.y + yy, p.z - leg - 0.3), Vector3(leg * 2.0, 0.6, 0.6)), STEEL)
		_box(st, AABB(Vector3(p.x - leg, p.y + yy, p.z + leg - 0.3), Vector3(leg * 2.0, 0.6, 0.6)), STEEL)
		_box(st, AABB(Vector3(p.x - leg - 0.3, p.y + yy, p.z - leg), Vector3(0.6, 0.6, leg * 2.0)), STEEL)
		_box(st, AABB(Vector3(p.x + leg - 0.3, p.y + yy, p.z - leg), Vector3(0.6, 0.6, leg * 2.0)), STEEL)
	var r := 8.0
	_prism(st, Vector3(p.x, p.y + tall - 2.0, p.z), r * 0.55, r, 2.5, 10, col * 0.8, Color(), false)
	_prism(st, Vector3(p.x, p.y + tall + 0.5, p.z), r, r, 8.0, 10, col, Color(), false)
	_prism(st, Vector3(p.x, p.y + tall + 8.5, p.z), r, 0.6, 3.5, 10, col * 0.8, col * 0.7, true)
	solids.append(AABB(Vector3(p.x - r, p.y - 1.0, p.z - r), Vector3(2.0 * r, tall + 13.0, 2.0 * r)))


## Container yard under a portal gantry crane.
func _crane_yard(st: SurfaceTool, rng: RandomNumberGenerator, p: Vector3) -> void:
	var span := rng.randf_range(32.0, 40.0)  # along x
	var depth := 14.0  # leg spacing along z
	var tall := rng.randf_range(24.0, 30.0)
	var yellow := Color(0.62, 0.5, 0.2)
	# Concrete apron.
	_box(st, AABB(Vector3(p.x - span * 0.5 - 6.0, p.y - 8.0, p.z - 30.0), Vector3(span + 12.0, 8.3, 60.0)), Color(0.42, 0.42, 0.40))
	for sx in [-1.0, 1.0]:
		var lx: float = p.x + sx * span * 0.5
		var leg_a := AABB(Vector3(lx - 1.0, p.y, p.z - depth * 0.5 - 1.0), Vector3(2.0, tall, 2.0))
		var leg_b := AABB(Vector3(lx - 1.0, p.y, p.z + depth * 0.5 - 1.0), Vector3(2.0, tall, 2.0))
		_box(st, leg_a, yellow)
		_box(st, leg_b, yellow)
		_box(st, AABB(Vector3(lx - 1.2, p.y + tall * 0.5, p.z - depth * 0.5), Vector3(2.4, 1.2, depth)), yellow * 0.85)
		_box(st, AABB(Vector3(lx - 1.5, p.y, p.z - depth * 0.5 - 2.0), Vector3(3.0, 1.5, depth + 4.0)), STEEL)  # bogie
		solids.append(leg_a)
		solids.append(leg_b)
	var beam := AABB(Vector3(p.x - span * 0.5 - 8.0, p.y + tall, p.z - depth * 0.5 - 1.0), Vector3(span + 16.0, 3.0, depth + 2.0))
	_box(st, beam, yellow)
	solids.append(beam)
	var tx := p.x + rng.randf_range(-0.3, 0.3) * span
	_box(st, AABB(Vector3(tx - 3.0, p.y + tall + 3.0, p.z - 4.0), Vector3(6.0, 4.0, 8.0)), STEEL * 1.3)  # trolley cab
	_box(st, AABB(Vector3(tx - 0.2, p.y + tall * 0.45, p.z - 0.2), Vector3(0.4, tall * 0.55, 0.4)), STEEL)  # hoist line
	# Container stacks (12 x 2.6 x 2.6 m) in rows along z.
	var cols := [Color(0.55, 0.22, 0.16), Color(0.24, 0.36, 0.45), Color(0.32, 0.42, 0.3), Color(0.55, 0.5, 0.42), Color(0.5, 0.36, 0.2)]
	for row in 2:
		var rz := p.z - 6.0 + row * 19.0  # first row sits under the gantry
		var x0 := p.x - span * 0.5 + 2.0
		var cx := x0
		var top := 0
		while cx < p.x + span * 0.5 - 4.0:
			var levels := rng.randi_range(1, 3)
			top = maxi(top, levels)
			for lv in levels:
				var c := AABB(Vector3(cx, p.y + 0.3 + lv * 2.6, rz), Vector3(2.5, 2.6, 12.0))
				_box(st, c, _jit(rng, cols[rng.randi() % cols.size()]))
			cx += 2.8
		solids.append(AABB(Vector3(x0, p.y, rz), Vector3(cx - x0, 0.3 + top * 2.6, 12.0)))


## Elevated pipe runs between neighbouring sites on the same side of the road.
func _pipe_runs(st: SurfaceTool, rng: RandomNumberGenerator, sites: Array) -> void:
	var runs := 0
	for i in sites.size():
		if runs >= 7:
			break
		for j in range(i + 1, sites.size()):
			var a: Vector3 = sites[i][0]
			var b: Vector3 = sites[j][0]
			if float(sites[i][2]) != float(sites[j][2]) or int(sites[i][3]) >= 5 or int(sites[j][3]) >= 5:
				continue
			var dist := Vector2(a.x - b.x, a.z - b.z).length()
			if dist > 150.0 or dist < 60.0:
				continue
			_pipe(st, a, b, maxf(a.y, b.y) + rng.randf_range(5.0, 8.0))
			runs += 1
			break


func _pipe(st: SurfaceTool, a: Vector3, b: Vector3, y: float) -> void:
	var col := Color(0.45, 0.36, 0.28)
	# Leg 1 along z at x = a.x, leg 2 along x at z = b.z.
	var z0 := minf(a.z, b.z)
	var z1 := maxf(a.z, b.z)
	var x0 := minf(a.x, b.x)
	var x1 := maxf(a.x, b.x)
	var p1 := AABB(Vector3(a.x - 1.6, y, z0), Vector3(3.2, 1.0, z1 - z0 + 1.0))
	var p2 := AABB(Vector3(x0, y, b.z - 1.6), Vector3(x1 - x0 + 1.0, 1.0, 3.2))
	for run in [p1, p2]:
		var r: AABB = run
		# Two parallel pipes on a run.
		if r.size.z > r.size.x:
			_box(st, AABB(r.position, Vector3(1.2, 1.2, r.size.z)), col)
			_box(st, AABB(r.position + Vector3(2.0, 0, 0), Vector3(1.2, 1.2, r.size.z)), col * 0.8)
		else:
			_box(st, AABB(r.position, Vector3(r.size.x, 1.2, 1.2)), col)
			_box(st, AABB(r.position + Vector3(0, 0, 2.0), Vector3(r.size.x, 1.2, 1.2)), col * 0.8)
		solids.append(AABB(r.position, Vector3(r.size.x, 1.4, r.size.z)))
		# Supports every ~16 m.
		var length := maxf(r.size.x, r.size.z)
		var steps := int(length / 16.0)
		for k in range(1, steps):
			var t := float(k) / steps
			var sx := r.position.x + (r.size.x * t if r.size.x > r.size.z else 1.6)
			var sz := r.position.z + (r.size.z * t if r.size.z > r.size.x else 1.6)
			var g := Terrain.height(sx, sz) - 1.0
			if y - g > 0.5:
				_box(st, AABB(Vector3(sx - 0.4, g, sz - 0.4), Vector3(0.8, y - g, 0.8)), STEEL)
				_box(st, AABB(Vector3(sx - 2.2 if r.size.z > r.size.x else sx - 0.4, y - 0.4, sz - 0.4 if r.size.z > r.size.x else sz - 2.2),
					Vector3(4.4, 0.4, 0.8) if r.size.z > r.size.x else Vector3(0.8, 0.4, 4.4)), STEEL)
