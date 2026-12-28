extends "res://scripts/props_scenery.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 7: adding and committing buildings, building LOD, zone trees, front ruins, roofs, removal
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.


## Register a building (kind, ground point, yaw, size = width x height x depth, wall colour, roof
## colour index 0-7, draw group). Drawn by commit_buildings. Returns its prop id.
func add_building(kind: int, pos: Vector3, yaw: float, size: Vector3, wall: Color, roof: int, group: String, style := 0) -> int:
	var id := _register_building(kind, pos, yaw, size, wall)
	if not _bgroups.has(group):
		_bgroups[group] = {}
	var g: Dictionary = _bgroups[group]
	if not g.has(kind):
		g[kind] = [[], [], []]
	var nom: Vector3 = _nominal(kind)
	g[kind][0].append(id)
	g[kind][1].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size / nom), pos))
	g[kind][2].append(Color(wall.r, wall.g, wall.b, roof / 16.0 + style))  # (style: THE LOOKS, CityPlan.LOOKS, building.gdshaderinc)
	return id


## Shared collision and damage registration for standard buildings and landmarks
## with a unique mesh. The caller attaches the drawing instance to this same ID.
func _register_building(kind: int, pos: Vector3, yaw: float, size: Vector3, wall: Color) -> int:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var ex := c * hx + s * hz
	var ez := s * hx + c * hz
	var id := _add_tree_solid(AABB(Vector3(pos.x - ex, pos.y - 0.5, pos.z - ez), Vector3(ex * 2.0, size.y + 0.5, ez * 2.0)), kind, 1.0)
	prop_hx[id] = hx
	prop_hz[id] = hz
	prop_yaw[id] = yaw
	prop_hp[id] = float(BUILDING[kind][1])
	tallest = maxf(tallest, size.y + 1.0)
	if (kind == KIND_FLATS or kind == KIND_GLASS or kind == KIND_HALL) and size.y >= STURDY_H or size.y >= STURDY_ANY_H:
		sturdy[id] = true  # (STURDY BUILDINGS)
		if size.y >= BIG_H or not dd_blocks:
			big[id] = true  # (THE CITY GOES DOWN: only these stand to a Destroyer-class)
		prop_hp[id] *= clampf(size.x * size.y * size.z / STURDY_BULK, 1.0, 40.0)
	while prop_col.size() <= id:
		prop_col.append(Color())
	prop_col[id] = wall
	building_count += 1
	_kind_count[kind] = int(_kind_count.get(kind, 0)) + 1
	var c0 := _cell(Vector3(pos.x - ex, 0, pos.z - ez))
	var c1 := _cell(Vector3(pos.x + ex, 0, pos.z + ez))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var k := Vector2i(cx, cz)
			if not _bld_grid.has(k):
				_bld_grid[k] = []
			_bld_grid[k].append(id)
			if sturdy.has(id):
				if not _sturdy_grid.has(k):
					_sturdy_grid[k] = []
				_sturdy_grid[k].append(id)
	return id


## The size each building mesh is modelled at (width, height, depth).
func _nominal(kind: int) -> Vector3:
	match kind:
		KIND_HOUSE1:
			return Vector3(10.0, 5.6, 8.0)
		KIND_HOUSE2:
			return Vector3(10.0, 8.5, 8.0)
		KIND_BARN:
			return Vector3(12.0, 11.0, 20.0)
		KIND_SHED:
			return Vector3(4.5, 3.2, 3.5)
		KIND_KURA:
			return Vector3(5.5, 7.5, 7.5)
		KIND_SILO:
			return Vector3(6.0, 14.0, 6.0)
		KIND_GREENHOUSE:
			return Vector3(5.6, 3.0, 22.0)
		KIND_FENCE:
			return Vector3(10.0, 1.4, 0.3)
		KIND_HUT:
			return Vector3(18.0, 3.6, 7.0)
		KIND_HALL:
			return Vector3(34.0, 10.0, 12.0)
		KIND_FLATS, KIND_GLASS:
			return Vector3(34.0, 15.0, 14.0)
		KIND_WAREHOUSE:
			return Vector3(30.0, 9.2, 20.0)
		KIND_SHOP:
			return Vector3(10.0, 8.4, 8.0)
	return Vector3.ONE


## Build the MultiMeshes: per draw group (a village, or a 2 km chunk of farms) one per kind for
## the near view, and one box-per-building far LOD.
##
## The tiers hand over by distance (visibility ranges), and the renderer measures that distance
## from each MultiMesh's own AABB centre. So every tier of a group shares ONE fixed AABB (the
## group's, custom_aabb): the close-up / plain / far box swap at the same camera distance for the
## whole group, never two at once (their walls are coplanar: drawn together they z-fight, the
## flicker) and never none. Fixed, too, because a building that comes down is parked at _hidden
## (9999 m under the map): left to itself the renderer's AABB would stretch down to it, its centre
## kilometres off, and the group's far boxes would come on over the standing town at any range.
## The swaps have a little hysteresis (LOD_MARGIN_*) so a camera sitting on one doesn't flip it.
func commit_buildings() -> void:
	var far_mesh := _far_mesh()
	for key in _bgroups:
		var g: Dictionary = _bgroups[key]
		# A camera entering the hysteresis band with both tiers previously
		# culled can lose a whole block. Use exact shared cuts in Sado's towns.
		var sado := String(key).begins_with("city_sado_")
		var close_margin := 0.0 if sado else LOD_MARGIN_NEAR
		var box_margin := 0.0 if sado else LOD_MARGIN_FAR
		var far_xf: Array = []
		var far_cu: Array = []
		var far_ids: Array = []
		# Where the far box takes over: every kind with one is drawn in full out to here.
		var near_end := 0.0
		var group_box := AABB()
		var boxed := false
		var natural := {}  # kind -> the AABB of its instances (plain mesh)
		for kind in g:
			var bm := _building_mesh(kind, false)
			var nb := _natural_aabb(bm, g[kind][1])
			natural[kind] = nb
			if kind == KIND_FENCE:
				continue
			near_end = maxf(near_end, float(BUILDING[kind][3]))
			group_box = nb if not boxed else group_box.merge(nb)
			boxed = true
		group_box = group_box.grow(LOD_AABB_PAD)
		var lod_tiers: Array = []  # [MultiMeshInstance3D, tier 0 close-up / 1 plain / 2 far box, ids, natural AABB]
		for kind in g:
			var ids: Array = g[kind][0]
			var fence: bool = kind == KIND_FENCE
			# Two MultiMeshes of the same instances: the close-up mesh out to NEAR_DETAIL, the plain
			# one beyond (one of them drawn at a time: no extra draws). Kinds without a close-up
			# mesh (silo, greenhouse, fence) have the one.
			var twin: bool = not (int(kind) in [KIND_SILO, KIND_GREENHOUSE, KIND_FENCE])
			for near in ([false, true] if twin else [false]):
				var m := MultiMesh.new()
				m.transform_format = MultiMesh.TRANSFORM_3D
				m.use_custom_data = true
				m.mesh = _building_mesh(kind, near)
				m.instance_count = ids.size()
				for i in ids.size():
					m.set_instance_transform(i, g[kind][1][i])
					m.set_instance_custom_data(i, g[kind][2][i])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = m
				mmi.material_override = _bmat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# (fences have no other tier: their own bounds, fixed all the same)
				mmi.custom_aabb = (natural[kind] as AABB).grow(LOD_AABB_PAD) if fence else group_box
				if near:
					mmi.visibility_range_end = near_detail()
					mmi.visibility_range_end_margin = close_margin
					_mm_twin[_mms.size() - 1] = m
				else:
					if twin:
						mmi.visibility_range_begin = near_detail()
						mmi.visibility_range_begin_margin = close_margin
					mmi.visibility_range_end = float(BUILDING[kind][3]) if fence else near_end
					mmi.visibility_range_end_margin = 0.0 if fence else box_margin
					_attach(m, ids, g[kind][1], g[kind][2])
				add_child(mmi)
				lod_tiers.append([mmi, 0 if near else 1, ids, _natural_aabb(m.mesh, g[kind][1]) if near else natural[kind]])
			if fence:
				continue
			for i in ids.size():
				var id: int = ids[i]
				var xf: Transform3D = g[kind][1][i]
				var size: Vector3 = xf.basis.get_scale() * _nominal(kind)
				far_xf.append(Transform3D(Basis(Vector3.UP, prop_yaw[id]) * Basis.from_scale(size), xf.origin))
				far_cu.append(g[kind][2][i])
				far_ids.append(id)
		if far_ids.is_empty():
			continue
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		fm.use_custom_data = true
		fm.mesh = far_mesh
		fm.instance_count = far_ids.size()
		var fi := _mms.size()
		_mms.append(fm)
		_mm_xf[fi] = far_xf
		for i in far_ids.size():
			fm.set_instance_transform(i, far_xf[i])
			fm.set_instance_custom_data(i, far_cu[i])
			_prop_far_mm[far_ids[i]] = fi
			_prop_far_inst[far_ids[i]] = i
		var fmi := MultiMeshInstance3D.new()
		fmi.multimesh = fm
		fmi.material_override = _bmat
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.custom_aabb = group_box
		fmi.visibility_range_begin = near_end
		fmi.visibility_range_begin_margin = box_margin
		fmi.visibility_range_end = FAR_END
		add_child(fmi)
		lod_tiers.append([fmi, 2, far_ids, _natural_aabb(far_mesh, far_xf)])
		_lod_groups.append(lod_tiers)
	_bgroups.clear()
	if _lod_debug != "":
		_lod_debug_setup()
	# Each kind's wreck MultiMesh now, not at its first collapse mid-fight (mesh 1-9 ms, plus the
	# GPU stall of drawing a MultiMesh never written: 12-20 ms, measured with --auto=wrecks).
	for kind in _kind_count:
		if _kind_count[kind] > 0 and not _wreck_mm.has(kind):
			_make_wreck_mm(kind)
	# THE RUINED TOWNS: the buildings that start as ruins, laid as their wrecks now (Props.ruin_now)
	# (into RUIN_CHUNK batches with a draw range, as _front_ruins' are: the world-wide wreck MultiMesh has no bounds and no range, so
	# a ruined town's hundreds of wrecks were drawn from anywhere on the map, behind the camera too: ~1.5 M primitives on THE
	# SAKAIGAWA LINE, measured 2026-11-27)
	_ruin_batches = {}
	_ruin_static = true
	for r in ruin_after:
		ruin_now(int(r[0]), r[1])
	_ruin_static = false
	_ruin_batches_flush()
	if not ruin_after.is_empty():
		LogBatch.out("PROPS ruins laid: %d buildings start the mission wrecked" % ruin_after.size())
	ruin_after.clear()
	if scars != null and not ruin_scar.is_empty():
		var rr := RandomNumberGenerator.new()
		rr.seed = 9137
		for id in ruin_scar:
			if sturdy.has(id):
				scars.ruin_marks(int(id), rr)
	ruin_scar.clear()


## The world AABB of a mesh drawn at these transforms (what the renderer works out for a MultiMesh
## from its instances).
func _natural_aabb(mesh: Mesh, xfs: Array) -> AABB:
	var ma := mesh.get_aabb()
	var box := AABB()
	for i in xfs.size():
		var b: AABB = (xfs[i] as Transform3D) * ma
		box = b if i == 0 else box.merge(b)
	return box


func _lod_debug_setup() -> void:
	var opts := _lod_debug.split(",")
	if "audit" in opts:
		_lod_audit(false)
		_lod_audit(true)
	if "tint" in opts:
		var tints := [Color(0.3, 1.6, 0.3), Color(0.4, 0.6, 1.8), Color(1.9, 0.25, 0.2)]
		var mats := []
		for t in tints:
			var m: ShaderMaterial = _bmat.duplicate()
			m.set_shader_parameter("tier_tint", Vector3(t.r, t.g, t.b))
			mats.append(m)
		for g in _lod_groups:
			for e in g:
				(e[0] as GeometryInstance3D).material_override = mats[int(e[1])]
	if "break" in opts:
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			var n := 0
			for g in _lod_groups:
				var ids: Array = g[g.size() - 1][2]
				if not ids.is_empty() and break_prop(int(ids[0]), Vector3.FORWARD, 10.0):
					n += 1
			LogBatch.out("BLDLOD break: one building down in each of %d groups" % n))


## The engine's visibility range test for one instance (fade off, no margins): its distance is
## from the camera to the centre of its AABB (custom_aabb if set, else its instances' bounds).
func _lod_center(e: Array, holds_wreck: bool) -> Vector3:
	var gi: GeometryInstance3D = e[0]
	if gi.custom_aabb.size != Vector3.ZERO:
		return gi.global_transform * gi.custom_aabb.get_center()
	var box: AABB = e[3]
	if holds_wreck:  # (a building of these instances down: it sits at _hidden, and the bounds take it in)
		box = box.merge(_hidden * (gi as MultiMeshInstance3D).multimesh.mesh.get_aabb())
	return gi.global_transform * box.get_center()


func _lod_audit(broken_one: bool) -> void:
	var samples := 0
	var dbl_samples := 0
	var dbl_bld := 0
	var gap_samples := 0
	var gap_bld := 0
	var bands: Array = []  # overlap band width (m) per group and bearing
	var worst := [0.0, "", 0.0, 0.0]
	for g in _lod_groups:
		var far_e: Array = g[g.size() - 1]
		var c: Vector3 = (far_e[3] as AABB).get_center()
		var cover := {}  # prop id -> [tier entries covering it]
		for e in g:
			for id in e[2]:
				if int(prop_kind[id]) == KIND_FENCE:
					continue
				if not cover.has(id):
					cover[id] = []
				cover[id].append(e)
		var centers := {}
		var down: int = (far_e[2] as Array)[0]  # (the one --bldlod=break brings down)
		for e in g:
			centers[e[0]] = _lod_center(e, broken_one and down in e[2])
		for b in 8:
			var dir := Vector3(cos(b * TAU / 8.0), 0, sin(b * TAU / 8.0))
			var lo := INF
			var hi := -INF
			var d := 100.0
			while d <= 3400.0:
				var p := c + dir * d
				p.y = Terrain.height(p.x, p.z) + 40.0
				var nd := 0
				var ng := 0
				for id in cover:
					var shown := 0
					for e in cover[id]:
						var gi: GeometryInstance3D = e[0]
						var dist := p.distance_to(centers[gi])
						if (gi.visibility_range_end <= 0.0 or dist <= gi.visibility_range_end) and (gi.visibility_range_begin <= 0.0 or dist >= gi.visibility_range_begin):
							shown += 1
					if shown >= 2:
						nd += 1
					elif shown == 0:
						ng += 1
				samples += 1
				if nd > 0:
					dbl_samples += 1
					dbl_bld += nd
					lo = minf(lo, d)
					hi = maxf(hi, d)
				if ng > 0:
					gap_samples += 1
					gap_bld += ng
				d += 5.0
			if hi >= lo:
				bands.append(hi - lo + 5.0)
				if hi - lo + 5.0 > worst[0]:
					worst = [hi - lo + 5.0, str((far_e[2] as Array).size()) + " buildings at " + str(Vector2(c.x, c.z).round()), lo, hi]
	bands.sort()
	LogBatch.out("BLDLOD audit (%s): %d groups, %d camera samples (8 bearings, 100-3400 m every 5 m, 40 m up) | DOUBLE-DRAWN in %d samples (%.1f%%), %d building-samples, median band %.0f m, widest %.0f m (%s, %.0f-%.0f m out) | MISSING in %d samples, %d building-samples" % [
		"after one building down per group" if broken_one else "as built", _lod_groups.size(), samples, dbl_samples, 100.0 * dbl_samples / maxf(samples, 1),
		dbl_bld, bands[bands.size() / 2] if not bands.is_empty() else 0.0, worst[0], worst[1], worst[2], worst[3], gap_samples, gap_bld])


## Forest and hedgerow trees for a zone: [x, z, kind roll, scale, metres above the valley
## floor, open (1: a hedgerow / farm tree, not a forest)] each (zone_props.gd picks the spots).
## Sugi plantations and pines up the slopes, keyaki low down, bamboo clumps by the farms; the
## broadleaf share by height as before. Batched per 2 km chunk and species.
func zone_trees(list: Array) -> void:
	var meshes := [_species_mesh(SP_SUGI), _species_mesh(SP_PINE), _species_mesh(SP_KEYAKI), _species_mesh(SP_BAMBOO)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var chunks := {}  # Vector2i -> per species [xforms, tints, ids]
	var burnt := {}  # (THE FRONT) Vector2i -> per burnt kind [xforms, customs, ids or -1]
	FrontBand.ensure()
	if _way_near.is_empty():
		_ways()
	var ways := _way_near
	for e in list:
		var x: float = e[0]
		var z: float = e[1]
		if absf(x - Terrain.road_x(z)) < 26.0:
			continue
		if ways[way_cell(x, z)] != 0 and on_road(x, z, 1.1 * float(e[3])):  # (NO TREE IN THE ROAD: trunk_radius)
			for k in 4:
				rng.randf()  # (its draws all the same: every other tree as it was)
			continue
		var h := Terrain.height(x, z)
		var above: float = e[4]
		var roll: float = e[2]
		var open: bool = e.size() > 5 and int(e[5]) != 0
		var leafy: bool = roll < (0.8 if above < 40.0 else (0.45 if above < 160.0 else 0.15))
		var sp := SP_SUGI
		if leafy:
			sp = SP_BAMBOO if open and above < 80.0 and fposmod(roll * 13.7, 1.0) < 0.3 else SP_KEYAKI
		elif fposmod(roll * 7.31, 1.0) < 0.35 or (open and fposmod(roll * 7.31, 1.0) < 0.7):
			sp = SP_PINE
		var kind: int = SPECIES_KIND[sp]
		var s: float = e[3]
		var sy := s * rng.randf_range(0.85, 1.3)
		var ck := Vector2i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK))
		if not chunks.has(ck):
			chunks[ck] = [[[], [], []], [[], [], []], [[], [], []], [[], [], []]]
		var b: Array = chunks[ck][sp]
		b[0].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, sy, s)), Vector3(x, h - 0.5, z)))
		var t := rng.randf_range(0.82, 1.12)
		var hue := rng.randf_range(-1.0, 1.0)  # a touch yellower or bluer, tree to tree
		b[1].append(Color(t * (1.0 + 0.06 * hue), t, t * (1.0 - 0.08 * hue)))
		var hw := 2.5 * s
		# THE FRONT: in its band the trees are burnt out (tree_fate): stumps (no collision), stripped
		# trunks and bare burnt trees (a thin trunk's collider), scorched survivors at its edge
		var fate := tree_fate(x, z)
		if fate >= TREE_STUMP:
			b[0].pop_back()
			b[1].pop_back()
			if not burnt.has(ck):
				burnt[ck] = [[[], [], []], [[], [], []], [[], [], []]]
			var full := float(SPECIES_H[sp]) * sy  # (the tree's height)
			var hh := FrontBand._hash(x * 0.29 + 4.0, z * 0.61 - 8.0)
			var lean := Basis(Vector3(cos(hh * 40.0), 0, sin(hh * 40.0)), deg_to_rad(18.0 * hh * hh))
			var yaw := Basis(Vector3.UP, hh * TAU)
			var bk := 0
			var sc := Vector3.ONE
			var gone := 2000.0
			if fate == TREE_STUMP:
				bk = GroundDetail.BT_STUMP
				var sh := 1.0 + 3.0 * hh
				sc = Vector3(maxf(s, 0.7), sh, maxf(s, 0.7))
				gone = 750.0
			elif fate == TREE_TRUNK:
				bk = GroundDetail.BT_TRUNK
				sc = Vector3(maxf(s, 0.7), full * (0.45 + 0.3 * hh) / 10.0, maxf(s, 0.7))
			else:
				bk = GroundDetail.BT_BARE
				sc = Vector3(full / 12.0, full / 11.0, full / 12.0)
			var bb: Array = burnt[ck][bk]
			bb[0].append(Transform3D(lean * yaw * Basis.from_scale(sc), Vector3(x, h - 0.3, z)))
			bb[1].append(Color(bk, gone, 0.75 + 0.3 * fposmod(hh * 7.3, 1.0) + GroundDetail.BURNT, 0.0))  # (no rng draw: the rest of the trees as they were)
			if fate == TREE_STUMP:
				bb[2].append(-1)  # (cosmetic: a TSF walks over it)
			else:
				var th := (sc.y * 10.0) if fate == TREE_TRUNK else full * 0.9
				var tw := 0.9 if fate == TREE_TRUNK else 1.4  # (a thin trunk's collider; the bare limbs above it)
				bb[2].append(_add_tree_solid(AABB(Vector3(x - tw, h - 0.5, z - tw), Vector3(tw * 2.0, th, tw * 2.0)), KIND_CONIFER, s * 0.5))
			continue
		b[2].append(_add_tree_solid(AABB(Vector3(x - hw, h - 0.5, z - hw), Vector3(hw * 2.0, float(SPECIES_H[sp]) * sy, hw * 2.0)), kind, s))
	_burnt_trees(burnt)
	for ck in chunks:
		for sp in 4:
			var b: Array = chunks[ck][sp]
			if b[0].is_empty():
				continue
			var mm := _batch(meshes[sp], b[0], b[1], tree_far, _tree_mat)
			_attach(mm, b[2], b[0])
			_tree_mmis.append([get_child(get_child_count() - 1), sp])
func cosmetic_trees(parent: Node3D, list: Array) -> void:
	var chunks := {}
	var burnt := {}  # (THE FRONT: as zone_trees' burnt ones, cosmetic: no collider)
	FrontBand.ensure()
	for e in list:
		var x: float = e[0]
		var z: float = e[1]
		var sp: int = e[2]
		var s: float = e[3]
		var sy := s * (0.92 + 0.16 * fposmod(x * 0.137 + z * 0.311, 1.0))
		var fate := tree_fate(x, z)
		if fate >= TREE_STUMP:
			var ck := Vector2i(floori(x / TREE_CHUNK), floori(z / TREE_CHUNK))
			if not burnt.has(ck):
				burnt[ck] = [[[], [], []], [[], [], []], [[], [], []]]
			var hb := Terrain.height(x, z)
			var full := float(SPECIES_H[sp]) * sy
			var hh := FrontBand._hash(x * 0.29 + 4.0, z * 0.61 - 8.0)
			var lean := Basis(Vector3(cos(hh * 40.0), 0, sin(hh * 40.0)), deg_to_rad(18.0 * hh * hh))
			var bk := GroundDetail.BT_BARE
			var sc := Vector3(full / 12.0, full / 11.0, full / 12.0)
			var gone := 2000.0
			if fate == TREE_STUMP:
				bk = GroundDetail.BT_STUMP
				sc = Vector3(maxf(s, 0.7), 1.0 + 3.0 * hh, maxf(s, 0.7))
				gone = 750.0
			elif fate == TREE_TRUNK:
				bk = GroundDetail.BT_TRUNK
				sc = Vector3(maxf(s, 0.7), full * (0.45 + 0.3 * hh) / 10.0, maxf(s, 0.7))
			var bb: Array = burnt[ck][bk]
			bb[0].append(Transform3D(lean * Basis(Vector3.UP, hh * TAU) * Basis.from_scale(sc), Vector3(x, hb - 0.3, z)))
			bb[1].append(Color(bk, gone, 0.75 + 0.3 * fposmod(hh * 7.3, 1.0) + GroundDetail.BURNT, 0.0))
			bb[2].append(-1)
			continue
		var key := Vector3i(floori(x / COSMETIC_CHUNK), floori(z / COSMETIC_CHUNK), sp)
		if not chunks.has(key):
			chunks[key] = [[], []]
		chunks[key][0].append(Transform3D(Basis(Vector3.UP, float(e[5])).scaled(Vector3(s, sy, s)), Vector3(x, Terrain.height(x, z) - 0.5, z)))
		chunks[key][1].append(e[4])
	for key in chunks:
		var sp: int = key.z
		var mesh: Mesh = _pl_mesh(sp) if tree_style > 0 else _species_mesh(sp)
		var xfs: Array = chunks[key][0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, chunks[key][1][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _pl_mat if tree_style > 0 else _tree_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = _tree_end() + COSMETIC_MARGIN
		mmi.custom_aabb = _bounds(mesh, xfs)
		parent.add_child(mmi)
		_tree_mmis.append([mmi, sp, COSMETIC_MARGIN])
	_burnt_trees(burnt, parent)


static func tree_fate(x: float, z: float) -> int:
	if not _trees_burnt or not FrontBand.has or not FrontBand.near(Vector2(x, z)):
		return TREE_UP
	var w := FrontBand.war(Vector2(x, z))
	if w < 0.3:
		return TREE_UP
	var h := FrontBand._hash(x * 0.43 + 1.0, z * 0.57 + 13.0)
	if w >= 0.65:
		return TREE_STUMP if h < 0.75 else TREE_TRUNK
	if h < 0.25 * (1.0 - smoothstep(0.3, 0.45, w)):
		return TREE_UP
	return TREE_STUMP if h < 0.45 else (TREE_TRUNK if h < 0.62 else TREE_BARE)


## THE FRONT's burnt-out trees: one MultiMesh per chunk and kind (GroundDetail.burnt_tree_meshes, its
## material: lit and dissolved as GROUND DETAIL's items), the trunks and bare trees breakables like any
## tree (their ids), the stumps cosmetic.
func _burnt_trees(burnt: Dictionary, parent: Node3D = null) -> void:
	if burnt.is_empty():
		return
	var meshes := GroundDetail.burnt_tree_meshes()
	var mat := GroundDetail.material()
	for ck in burnt:
		for bk in 3:
			var bb: Array = burnt[ck][bk]
			if bb[0].is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[bk]
			mm.instance_count = bb[0].size()
			var ids: Array = []
			var all_ids := true
			for i in bb[0].size():
				mm.set_instance_transform(i, bb[0][i])
				mm.set_instance_custom_data(i, bb[1][i])
				if int(bb[2][i]) >= 0:
					ids.append(bb[2][i])
				else:
					all_ids = false
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.custom_aabb = _bounds(meshes[bk], bb[0])
			mmi.visibility_range_end = (750.0 if bk == GroundDetail.BT_STUMP else 2000.0) + TREE_CHUNK
			mmi.set_meta("pl_skip", true)
			(parent if parent != null else self).add_child(mmi)
			if all_ids:
				_attach(mm, ids, bb[0], bb[1])


## A wreck laid at load (_place_wreck's placing: mirrored to spill the way it went, its variant): into
## _front_ruins' batches.
func _ruin_wreck(id: int, kind: int, xf: Transform3D, dir: Vector3, cu: Color) -> void:
	var b := xf.basis
	if kind == KIND_SILO:
		b = Basis(Vector3.UP, atan2(dir.x, dir.z)) * Basis.from_scale(b.get_scale())
	else:
		var ax := b.x.normalized()
		var az := b.z.normalized()
		b = b * Basis.from_scale(Vector3(-1.0 if dir.dot(ax) < 0.0 else 1.0, 1.0, -1.0 if dir.dot(az) < 0.0 else 1.0))
	var roof := fposmod(cu.a, 1.0)
	if roof >= 0.5:
		roof -= 0.5
	var key := Vector3i(floori(xf.origin.x / RUIN_CHUNK), floori(xf.origin.z / RUIN_CHUNK), kind)
	if not _ruin_batches.has(key):
		_ruin_batches[key] = [[], []]
	_ruin_batches[key][0].append(Transform3D(b, xf.origin))
	_ruin_batches[key][1].append(Color(cu.r, cu.g, cu.b, float(_variant(id)) + roof + 0.5))


func _wreck_mesh_cached(kind: int, variant := -1) -> Mesh:
	if variant >= 0:
		var key := Vector2i(kind,variant)
		if not _wreck_meshes.has(key):
			_wreck_meshes[key] = _wreck_mesh(kind,variant)
		return _wreck_meshes[key]
	var wm: MultiMesh = _wreck_mm.get(kind)
	if wm != null:
		return wm.mesh
	if not _wreck_meshes.has(kind):
		_wreck_meshes[kind] = _wreck_mesh(kind)
	return _wreck_meshes[kind]


## 0..1 how hard the war has been on the buildings at q: THE FRONT's band (FrontBand.war_from), and past
## it rising on toward the BETA's side to all of it (the land they hold), a little less past the line's ends.
static func ruin_strength(q: Vector2) -> float:
	if not FrontBand.has:
		return 0.0
	var l := FrontBand.line_at(q)
	var w := FrontBand.war_from(q, l.x, l.z)
	var deep := smoothstep(-250.0, 2200.0, l.x) * (1.0 - 0.3 * smoothstep(800.0, 4000.0, l.z))
	return clampf(maxf(w, deep), 0.0, 1.0)


## What became of a building at (x, z) (ruin_strength there, a hash of the place and the zone's seed).
static func ruin_fate(x: float, z: float) -> int:
	if not _ruins_on or not FrontBand.has:
		return RUIN_UP
	var r := ruin_strength(Vector2(x, z))
	if r < 0.1:
		return RUIN_UP
	var sd := float(int(Terrain.zone_data.get("seed", 1)) % 997)
	var h := FrontBand._hash(x * 0.37 + sd, z * 0.29 + 21.0)
	var p := 0.32 * r * r
	if h < p:
		return RUIN_RUBBLE
	p += 0.42 * r
	if h < p:
		return RUIN_SHELL
	p += 0.12 * r
	if h < p:
		return RUIN_SAGGING
	p += 0.25 * (0.5 + 0.5 * r)  # (the BETA's side: none left whole; the band's middle: about one in seven)
	return RUIN_SCARRED if h < p else RUIN_UP


func _front_ruins() -> void:
	ruin_counts = [0, 0, 0, 0, 0]
	if not _ruins_on or Terrain.zone_data.is_empty():
		return
	FrontBand.ensure()
	if not FrontBand.has:
		return
	var t0 := Time.get_ticks_usec()
	var fates := {}  # id -> RUIN_*
	_ruin_batches = {}
	# (B_WALK, REFUGEE EXTRACTION's crowd grounds and convoy roads: kept standing only when this IS the
	# evacuation. The zone's evac towns are marked for every mission, so a LASERJAGD whose front lies past
	# one left a whole village untouched in BETA country: the Developer 2026-10-19, report #9.)
	var keep := Landmarks.B_AIR | Landmarks.B_SITE | (Landmarks.B_WALK if Game.mission_id == "refugee_evac" else 0)
	for id in tree_solids.size():
		if prop_kind[id] < KIND_FIRST_BUILDING or _prop_mm[id] < 0:
			continue
		var c := tree_solids[id].get_center()
		if landmarks != null and landmarks._bits_r(Vector2(c.x, c.z), 20.0) & keep:
			continue
		var f := ruin_fate(c.x, c.z)
		if f == RUIN_UP:
			continue
		fates[id] = f
	for id in fates:
		_ruin(int(id), int(fates[id]))
		ruin_counts[int(fates[id])] += 1
	# The wrecks laid at load: per RUIN_CHUNK and kind, each batch drawn out to RUIN_FAR (+ the chunk's
	# reach: the range is measured from its centre), not the world-wide wreck MultiMesh a collapse in the
	# fight uses (drawn at every range, every variant's vertices: ~0.5 M primitives for Kitayama's).
	_ruin_batches_flush()
	LogBatch.out("RUINS %d buildings of %d: scarred %d, sagging %d, shells %d, rubble %d in %.1f ms" % [fates.size(), building_count, ruin_counts[1],
		ruin_counts[2], ruin_counts[3], ruin_counts[4], (Time.get_ticks_usec() - t0) / 1000.0])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ruinlog="):  # (tests: every building within 150 m of x,z: its fate and why)
			var q := Vector2(float(a.substr(10).get_slice(",", 0)), float(a.substr(10).get_slice(",", 1)))
			for id in tree_solids.size():
				if prop_kind[id] < KIND_FIRST_BUILDING or _prop_mm[id] < 0:
					continue
				var c := tree_solids[id].get_center()
				if Vector2(c.x, c.z).distance_to(q) < 150.0:
					LogBatch.out("RUINLOG id %d kind %d at (%.0f, %.0f): %s, strength %.2f, kept bits %d" % [id, prop_kind[id], c.x, c.z,
						["up", "scarred", "sagging", "shell", "rubble"][int(fates.get(id, 0))], ruin_strength(Vector2(c.x, c.z)),
						landmarks._bits_r(Vector2(c.x, c.z), 20.0) & (Landmarks.B_AIR | Landmarks.B_SITE | Landmarks.B_WALK) if landmarks != null else -1])
	if "--ruinlog" in OS.get_cmdline_user_args():  # (tests: the line, and where the ruins are, for the cameras)
		LogBatch.out("RUINLOG front %s toward %s (%s)" % [str(FrontBand.pts), str(FrontBand.fwd), FrontBand.source])
		var n := 0
		for id in fates:
			if n < 40 and int(fates[id]) >= RUIN_SHELL:
				n += 1
				var c := tree_solids[int(id)].get_center()
				LogBatch.out("RUINLOG %s %d at (%.0f, %.0f) strength %.2f" % [["up", "scarred", "sagging", "shell", "rubble"][int(fates[id])], prop_kind[int(id)],
					c.x, c.z, ruin_strength(Vector2(c.x, c.z))])


func _ruin(id: int, fate: int) -> void:
	var kind := int(prop_kind[id])
	var mm: MultiMesh = _mms[_prop_mm[id]]
	var inst := _prop_inst[id]
	var xf := prop_xf(id)
	var cu := prop_cu(id)
	var c := tree_solids[id].get_center()
	var h1 := FrontBand._hash(c.x * 0.61 - 5.0, c.z * 0.43 + 8.0)
	var h2 := FrontBand._hash(c.x * 0.23 + 13.0, c.z * 0.71 - 1.0)
	var dir := Vector3(cos(h1 * TAU), 0.0, sin(h1 * TAU))
	var soot := 0.35 + 0.3 * h2  # (burnt dark, as the landmarks' ruined town)
	# (standing: the wall colour soot-dark, and the shader's wrecked bit (a + 0.5: walls and roof 30% darker;
	# a standing mesh has no wreck variants for it to pick))
	var scorch := cu.a + (0.5 if fposmod(cu.a, 1.0) < 0.5 else 0.0)
	if fate == RUIN_SCARRED:
		# Still up, but it's been through it: soot-dark, a little out of true (its frame racked).
		_ruin_lean(id, xf, dir, deg_to_rad(1.5 + 2.5 * h2), 0.96, 0.15)
		_ruin_tint(id, Color(cu.r * (0.55 + 0.2 * h2), cu.g * (0.53 + 0.2 * h2), cu.b * (0.5 + 0.2 * h2), scorch))
		return
	var burnt := Color(cu.r * soot, cu.g * soot, cu.b * soot, cu.a)
	if fate == RUIN_SAGGING:
		# Its frame gone: leaning the way it's going, squashed down, sunk a little; its rubble spilt
		# round it (the kind's wreck, laid under it). Still standing: a breakable, its collider cut down.
		var lean := deg_to_rad(5.0 + 7.0 * h2) if kind != KIND_SILO and kind != KIND_FENCE else deg_to_rad(4.0)
		var sq := 0.7 + 0.15 * h1
		_ruin_wreck(id, kind, xf, dir, burnt)
		_ruin_lean(id, xf, dir, lean, sq, 0.6)
		_ruin_tint(id, Color(cu.r * (0.45 + 0.2 * h2), cu.g * (0.43 + 0.2 * h2), cu.b * (0.4 + 0.2 * h2), scorch))
		var box := tree_solids[id]
		box.size.y = maxf(box.size.y * sq - 0.6, 1.0)
		tree_solids[id] = box
		return
	# A shell or a rubble footprint: down for good (no collision), only its wreck left.
	broken[id] = 1
	_bld_xf(id, _hidden)
	mm.reset_instance_physics_interpolation(inst)
	if _mm_twin.has(_prop_mm[id]):
		(_mm_twin[_prop_mm[id]] as MultiMesh).reset_instance_physics_interpolation(inst)
	if _prop_far_mm[id] >= 0:
		(_mms[_prop_far_mm[id]] as MultiMesh).set_instance_transform(_prop_far_inst[id], _hidden)
	if fate == RUIN_RUBBLE:
		xf = Transform3D(xf.basis * Basis.from_scale(Vector3(1.08, 0.3 + 0.15 * h2, 1.08)), xf.origin)  # (flattened: the footprint and its heap)
	elif h2 > 0.7:
		burnt = Color(cu.r * 0.8, cu.g * 0.78, cu.b * 0.75, cu.a)  # (a shell bombed out, not burnt)
	_ruin_wreck(id, kind, xf, dir, burnt)


## A standing building leaning `lean` the way of dir about its foot there, squashed to sq of its height and
## sunk `sink` m (the collapse's own sag: _step_collapses), in every tier.
func _ruin_lean(id: int, xf: Transform3D, dir: Vector3, lean: float, sq: float, sink: float) -> void:
	var pivot := xf.origin + dir * minf(prop_hx[id], prop_hz[id]) * 0.6
	var r := Basis(Vector3.UP.cross(dir).normalized(), lean)
	var down := Vector3(0, sink, 0)
	_bld_xf(id, Transform3D(r * xf.basis * Basis.from_scale(Vector3(1.0 + 0.1 * (1.0 - sq), sq, 1.0 + 0.1 * (1.0 - sq))), pivot + r * (xf.origin - pivot) - down))
	if _prop_far_mm[id] >= 0:
		var fx := prop_far_xf(id)
		_far_xf(id, Transform3D(r * fx.basis * Basis.from_scale(Vector3(1.0, sq, 1.0)), pivot + r * (fx.origin - pivot) - down))


## A standing building's custom data (its wall colour, the roof's code) in its MultiMesh, its close-up
## twin and its far box.
func _ruin_tint(id: int, cu: Color) -> void:
	(_mms[_prop_mm[id]] as MultiMesh).set_instance_custom_data(_prop_inst[id], cu)
	if _mm_cu.has(_prop_mm[id]):
		_mm_cu[_prop_mm[id]][_prop_inst[id]] = cu
	if _mm_twin.has(_prop_mm[id]):
		(_mm_twin[_prop_mm[id]] as MultiMesh).set_instance_custom_data(_prop_inst[id], cu)
	if _prop_far_mm[id] >= 0:
		(_mms[_prop_far_mm[id]] as MultiMesh).set_instance_custom_data(_prop_far_inst[id], cu)


## The telegraph line along a zone's road, end to end.
func zone_poles() -> void:
	var rz: Array = Terrain.zone_data.get("road_z", [-Terrain.HALF + 500.0, Terrain.HALF - 500.0])  # (a built zone's road has ends)
	_poles(float(rz[1]), float(rz[0]))


## Every building within r of p gone as if never built (Resupply's "clear": trucks parked in the town).
func clear_round(p: Vector3, r: float) -> int:
	var n := 0
	var c0 := _cell(p - Vector3(r + 40.0, 0, r + 40.0))
	var c1 := _cell(p + Vector3(r + 40.0, 0, r + 40.0))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _bld_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0:
					continue
				var c: Vector3 = (tree_solids[id] as AABB).get_center()
				if Vector2(c.x - p.x, c.z - p.z).length() < r + maxf(prop_hx[id], prop_hz[id]):
					remove_building(id)
					n += 1
	return n


## The nearest small building to p within r: its id, or -1. (A house, a shop, a shed: not flats, not works.)
func small_building_near(p: Vector3, r: float) -> int:
	var best := -1
	var bd := r * r
	var c0 := _cell(p - Vector3(r, 0, r))
	var c1 := _cell(p + Vector3(r, 0, r))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _bld_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0 or not (int(prop_kind[id]) in [KIND_HOUSE1, KIND_HOUSE2, KIND_SHOP, KIND_SHED, KIND_KURA]):
					continue
				var c: Vector3 = (tree_solids[id] as AABB).get_center()
				var d := Vector2(c.x - p.x, c.z - p.z).length_squared()
				if d < bd:
					bd = d
					best = id
	return best


func _roofs_build() -> void:
	_roofs_ready = true
	var tall: Array = []
	for k in _bld_grid:
		for id in _bld_grid[k]:
			if int(prop_kind[id]) == KIND_FLATS and not tall.has(id):
				tall.append(id)
	tall.sort_custom(func(a, b): return (tree_solids[a] as AABB).size.y > (tree_solids[b] as AABB).size.y)
	var carry: Array = tall.slice(0, ceili(tall.size() * ROOF_SHARE))
	for id in sturdy:
		if not carry.has(id):
			carry.append(id)  # (STURDY BUILDINGS: every one's roof a floor)
	for id in carry:
		_roof_ids[id] = true
		var box: AABB = tree_solids[id]
		for cz in range(_cell(box.position).y, _cell(box.end).y + 1):
			for cx in range(_cell(box.position).x, _cell(box.end).x + 1):
				var kk := Vector2i(cx, cz)
				if not _roofs.has(kk):
					_roofs[kk] = []
				_roofs[kk].append(id)
	LogBatch.out("PROPS the roofs a TSF can stand on: %d (%d sturdy buildings, the tallest quarter of %d blocks of flats)" % [_roof_ids.size(), sturdy.size(), tall.size()])


## The roof's height under a body at (x, y, z) up at its level; -INF none.
func roof_at(x: float, z: float, y: float) -> float:
	if not _roofs_ready:
		_roofs_build()
	var list = _roofs.get(_cell(Vector3(x, 0.0, z)))
	if list == null:
		return -INF
	for id in list:
		if broken[id] != 0:
			continue
		var box: AABB = tree_solids[id]
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z:
			continue  # (outside its turned footprint's box: not over it; Terrain.ground asks this of anything off the ground)
		if skyline.has(id):
			var support: float = skyline[id].support(Vector3(x,y,z),ROOF_MARGIN)
			if support!=-INF:return support
			continue
		var c := box.get_center()
		var a := prop_yaw[id]
		var rx := x - c.x
		var rz := z - c.z
		var lx := rx * cos(a) - rz * sin(a)
		var lz := rx * sin(a) + rz * cos(a)
		var roof := top_at(id, lz)
		if y < roof - 4.0:
			continue
		if absf(lx) < prop_hx[id] - ROOF_MARGIN and absf(lz) < prop_hz[id] - ROOF_MARGIN:
			if int(prop_kind[id]) != KIND_FLATS and int(prop_kind[id]) != KIND_GLASS:
				return roof  # (a hall's pitched roof, any other: no flats' roof furniture)
			# (the roof's furniture where it stands, this block's set (roof_set): its housings' tops, in metres over the roof; the
			# model's 34 x 15 x 14 across, either way round)
			var kx := prop_hx[id] / 17.0
			var kz := prop_hz[id] / 7.0
			for r in ROOF_SETS[roof_set(c.x, c.z)]:
				var top: float = roof + float(r[4])
				if y < top - 4.0:
					continue
				for sg in [1.0, -1.0]:
					var mx: float = sg * lx / kx
					var mz: float = sg * lz / kz
					if mx > float(r[0]) and mx < float(r[1]) and mz > float(r[2]) and mz < float(r[3]):
						return top
			return roof
	return -INF


## The roof furniture set (0-3) of the block of flats standing at world (x, z): the building shader's bvar, the same integer maths.
static func roof_set(x: float, z: float) -> int:
	var qx := floori(x / 4.0)
	var qz := floori(z / 4.0)
	var h := ((qx * 73856093) & 0xFFFFFFFF) ^ ((qz * 19349663) & 0xFFFFFFFF)
	h ^= h >> 13
	h = (h * 1540483477) & 0xFFFFFFFF
	h ^= h >> 15
	return int(float(h & 0xFFFF) / 65536.0 * 4.0)


func is_building(id: int) -> bool:
	return id >= 0 and id < prop_kind.size() and prop_kind[id] >= KIND_FIRST_BUILDING


func _pl_far() -> float:
	return maxf(tree_far - CHUNK_R, tree_far * 0.6) + _pl_extra


func _tree_end() -> float:
	return _pl_far() + CHUNK_R if tree_style > 0 else tree_far


## The wrecks laid at load, drawn: one MultiMesh per RUIN_CHUNK and kind (_ruin_wreck's batches).
func _ruin_batches_flush() -> void:
	var ks := _ruin_batches.keys()
	ks.sort()
	for key in ks:
		var b: Array = _ruin_batches[key]
		var mesh: Mesh = _wreck_mesh_cached(int(key.z))
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.mesh = mesh
		m.instance_count = b[0].size()
		for i in b[0].size():
			m.set_instance_transform(i, b[0][i])
			m.set_instance_custom_data(i, b[1][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = m
		mmi.material_override = _bmat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = _natural_aabb(mesh, b[0]).grow(LOD_AABB_PAD)
		mmi.visibility_range_end = RUIN_FAR + RUIN_CHUNK * 0.71
		mmi.visibility_range_end_margin = LOD_MARGIN_FAR
		add_child(mmi)
	_ruin_batches = {}
