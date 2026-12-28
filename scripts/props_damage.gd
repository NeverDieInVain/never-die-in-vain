extends "res://scripts/props_meshes.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 7: collision queries, breaking props, traces, damage/splash, tree shots, collapse, wrecks and smoke
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.



## Collision against the hard props. Returns the push-out vector, or ZERO.
func collide(p: Vector3, radius: float, height: float) -> Vector3:
	var me := AABB(p - Vector3(radius, 0.0, radius), Vector3(radius * 2.0, height, radius * 2.0))
	for box in solids:
		if box.intersects(me):
			var c := box.get_center()
			var d := p + Vector3(0, height * 0.5, 0) - c
			var pen := (box.size + me.size) * 0.5 - d.abs()
			if pen.x < pen.y and pen.x < pen.z:
				return Vector3(signf(d.x) * pen.x, 0, 0)
			if pen.z < pen.y:
				return Vector3(0, 0, signf(d.z) * pen.z)
			return Vector3(0, signf(d.y) * pen.y, 0)
	if not _sturdy_grid.is_empty():
		var sp := _sturdy_collide(p, radius, height)  # (STURDY BUILDINGS: a wall, not a house to go through)
		if sp != Vector3.ZERO:
			return sp
	if not BigCreature.all.is_empty():
		var bp := BigCreature.collide_all(p, radius, height)  # (a mod's big BETA that's solid: the tunneler)
		if bp != Vector3.ZERO:
			return bp
	if not FortClass.all.is_empty():
		var fp := FortClass.collide_all(p, radius, height)  # (a Fort-class's legs, hide and abdomen: it walks, so asked every time)
		if fp != Vector3.ZERO:
			return fp
	if landmarks != null:
		var lp: Vector3 = landmarks.collide(p, radius, height)
		if lp != Vector3.ZERO:
			return lp
	if DriftCavern.on:
		var dcp := DriftCavern.collide(p, radius, height)  # (BEACHHEAD's drift cavern: its walls and vault, under the hill)
		if dcp != Vector3.ZERO:
			return dcp
	if hive_rocks != null:
		var hp: Vector3 = hive_rocks.collide(p, radius, height)
		if hp != Vector3.ZERO:
			return hp
	if hive_spire != null:
		var sp: Vector3 = hive_spire.collide(p, radius, height)  # (THE NAVAL HIVE's spire: its baked outline)
		if sp != Vector3.ZERO:
			return sp
	if SimCity.current != null:
		return SimCity.current.collide(p, radius)  # (the simulator's mock city: its blocks)
	if SeawallSite.current != null:
		var wp: Vector3 = SeawallSite.current.collide(p, radius)  # (THE SEAWALL's concrete: its faces, below the walkway)
		if wp != Vector3.ZERO:
			return wp
	if tunnels != null:
		return tunnels.collide(p, radius, height)  # (the Hive's tunnels: their walls and ceilings, HiveTunnels)
	return Vector3.ZERO


## Out of the standing buildings a machine on foot at p has walked into: the smallest push from their turned footprints,
## or zero (Wingman._houses). Not a roof it stands on.
func house_push(p: Vector3, radius: float) -> Vector3:
	var c0 := _cell(p - Vector3(radius, 0, radius))
	var c1 := _cell(p + Vector3(radius, 0, radius))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _bld_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0 or prop_hx[id] <= 0.0 or not skyline.has(id) and _roof_ids.has(id) and p.y >= _roof_y(id) - 4.5:
					continue
				var box: AABB = tree_solids[id]
				if box.end.y < p.y:
					continue
				if skyline.has(id):
					var delta: Vector3 = skyline[id].push(p,radius,0.0)
					if delta!=Vector3.ZERO:return delta
					continue
				var c := box.get_center()
				var a := prop_yaw[id]
				var ca := cos(a)
				var sa := sin(a)
				var rx := p.x - c.x
				var rz := p.z - c.z
				var lx := rx * ca - rz * sa
				var lz := rx * sa + rz * ca
				var px := radius - (absf(lx) - prop_hx[id])
				var pz := radius - (absf(lz) - prop_hz[id])
				if px <= 0.0 or pz <= 0.0:
					continue
				var ox := signf(lx) * px if px < pz else 0.0
				var oz := signf(lz) * pz if px >= pz else 0.0
				return Vector3(ox * ca + oz * sa, 0.0, -ox * sa + oz * ca)
	return Vector3.ZERO


## (CityNav.clear's fine pass, perf 2026-11-28, THE SEAWALL's hold: house_push at every 3 m sample looked at every building in its
## 100 m cell with the turned-box maths, dozens downtown, thousands a line) The buildings house_push could find anywhere along
## a -> b at height y: the same skips (broken, no footprint, stood on its roof, under y), their boxes within `radius` of the
## line's box. Then house_hit(id, p, radius) is house_push's own test for one of them.
func houses_on_segment(a: Vector3, b: Vector3, y: float, radius: float) -> PackedInt32Array:
	var lo := Vector2(minf(a.x, b.x) - radius, minf(a.z, b.z) - radius)
	var hi := Vector2(maxf(a.x, b.x) + radius, maxf(a.z, b.z) + radius)
	var c0 := _cell(Vector3(lo.x, 0.0, lo.y))
	var c1 := _cell(Vector3(hi.x, 0.0, hi.y))
	var out := PackedInt32Array()
	var seen := {}
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _bld_grid.get(Vector2i(cx, cz), []):
				if seen.has(id):
					continue
				seen[id] = true
				if broken[id] != 0 or prop_hx[id] <= 0.0 or not skyline.has(id) and _roof_ids.has(id) and y >= _roof_y(id) - 4.5:
					continue
				var box: AABB = tree_solids[id]
				if box.end.y < y or box.end.x < lo.x or box.position.x > hi.x or box.end.z < lo.y or box.position.z > hi.y:
					continue
				out.append(id)
	return out


func house_hit(id: int, p: Vector3, radius: float) -> bool:
	if skyline.has(id):
		return broken[id]==0 and skyline[id].push(p,radius,0.0)!=Vector3.ZERO
	var box: AABB = tree_solids[id]
	if p.x < box.position.x - radius or p.x > box.end.x + radius or p.z < box.position.z - radius or p.z > box.end.z + radius:
		return false  # (the turned footprint lies inside its box: not within radius of the box, not of the footprint)
	var c := box.get_center()
	var a := prop_yaw[id]
	var ca := cos(a)
	var sa := sin(a)
	var rx := p.x - c.x
	var rz := p.z - c.z
	var lx := rx * ca - rz * sa
	var lz := rx * sa + rz * ca
	return radius - (absf(lx) - prop_hx[id]) > 0.0 and radius - (absf(lz) - prop_hz[id]) > 0.0


## The standing breakables (trees, poles) a mech with its feet at p, this radius and this tall,
## is touching: their trunks (plus the stiff lower branches), not the whole canopy box.
func hits(p: Vector3, radius: float, height: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c0 := _cell(p - Vector3(radius + 2.0, 0.0, radius + 2.0))
	var c1 := _cell(p + Vector3(radius + 2.0, 0.0, radius + 2.0))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _tree_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0 or out.has(id):
					continue
				var box: AABB = tree_solids[id]
				if box.end.y < p.y or box.position.y > p.y + height:
					continue
				if _roof_ids.has(id) and p.y >= _roof_y(id) - 4.5:
					continue  # (stood on its roof, or stepping up onto it: THE ROOFS)
				var c := box.get_center()
				if prop_hx[id] > 0.0:
					# A building: the mech's circle against its turned footprint.
					var a := prop_yaw[id]
					var rx := p.x - c.x
					var rz := p.z - c.z
					var lx := absf(rx * cos(a) - rz * sin(a)) - prop_hx[id]
					var lz := absf(rx * sin(a) + rz * cos(a)) - prop_hz[id]
					lx = maxf(lx, 0.0)
					lz = maxf(lz, 0.0)
					if lx * lx + lz * lz < radius * radius:
						out.append(id)
					continue
				var r := radius + trunk_radius(id)
				if (c.x - p.x) * (c.x - p.x) + (c.z - p.z) * (c.z - p.z) < r * r:
					out.append(id)
	return out


## The standing trees and poles (never buildings) whose trunks are within radius of p, from the 12.5 m sub-cells
## (_sub_of): a few ids at most, cheap enough to ask for every Destroyer-class on the move (Swarm.fell_trees: the
## BETA flatten the forest they go through, bugs 2026-10-25 #2). height: from p.y up, what it reaches.
func trees_at(p: Vector3, radius: float, height: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c0 := _cell(p - Vector3(radius, 0.0, radius))
	var c1 := _cell(p + Vector3(radius, 0.0, radius))
	for ky in range(c0.y, c1.y + 1):
		for kx in range(c0.x, c1.x + 1):
			var k := Vector2i(kx, ky)
			if not _tree_grid.has(k):
				continue
			var s: Array = _sub_of(k)
			var tops: PackedFloat32Array = s[1]
			if tops.is_empty():
				continue
			var lists: Array = s[0]
			var ox := k.x * TREE_CELL
			var oz := k.y * TREE_CELL
			var sx0 := clampi(floori((p.x - radius - ox) / SUB), 0, SUB_N - 1)
			var sx1 := clampi(floori((p.x + radius - ox) / SUB), 0, SUB_N - 1)
			var sz0 := clampi(floori((p.z - radius - oz) / SUB), 0, SUB_N - 1)
			var sz1 := clampi(floori((p.z + radius - oz) / SUB), 0, SUB_N - 1)
			for sz in range(sz0, sz1 + 1):
				for sx in range(sx0, sx1 + 1):
					var i := sz * SUB_N + sx
					if tops[i] < p.y:
						continue
					for id in (lists[i] as Array):
						if broken[id] != 0 or out.has(id):
							continue
						var box: AABB = tree_solids[id]
						if box.position.y > p.y + height:
							continue
						var r := radius + trunk_radius(id)
						var cx := (box.position.x + box.end.x) * 0.5 - p.x
						var cz := (box.position.z + box.end.z) * 0.5 - p.z
						if cx * cx + cz * cz < r * r:
							out.append(id)
	return out


## What a mech hits of a breakable: a pole's crossarms, or a tree's trunk and its stiff lower limbs.
func trunk_radius(id: int) -> float:
	return 0.9 if prop_kind[id] == KIND_POLE else 1.1 * prop_size[id]


## How much of a hit the breakable can deliver (relative weight): poles are light, big trees heavy.
func prop_mass(id: int) -> float:
	if prop_kind[id] == KIND_POLE:
		return 0.35
	if prop_kind[id] >= KIND_FIRST_BUILDING:
		return float(BUILDING[int(prop_kind[id])][0])
	return clampf(0.6 + (prop_size[id] - 0.7) * 0.72, 0.5, 1.1)


## THE TREES IN THE WAY (an AI TSF's look ahead, Wingman._tree_think; the Developer 2026-12-21: "give the AI tree damage"):
## the top (world y) of the highest standing tree or pole whose trunk comes within `half` m (+ its own trunk) of the flat
## line from `from` along the flat unit `d`, out to `ahead` m; -INF if none. Buildings aren't asked (the wing goes through
## those as before). From the 12.5 m sub-cells (_sub_of, built once a cell as for rounds): a sample every SUB m along the
## line, a sub-cell no higher than what's found already skipped. Nothing allocated.
func lane_top(from: Vector3, d: Vector3, ahead: float, half: float) -> float:
	var top := -INF
	var r := half + 2.0 + SUB * 0.5  # (round each sample: the line between two samples covered, a big trunk too)
	var n := ceili(ahead / SUB)
	for s in n + 1:
		var t := minf(float(s) * SUB, ahead)
		var px := from.x + d.x * t
		var pz := from.z + d.z * t
		for kz in range(floori((pz - r) / TREE_CELL), floori((pz + r) / TREE_CELL) + 1):
			for kx in range(floori((px - r) / TREE_CELL), floori((px + r) / TREE_CELL) + 1):
				var k := Vector2i(kx, kz)
				if not _tree_grid.has(k):
					continue
				var sb: Array = _sub_of(k)
				var tops: PackedFloat32Array = sb[1]
				if tops.is_empty():
					continue
				var lists: Array = sb[0]
				var ox := kx * TREE_CELL
				var oz := kz * TREE_CELL
				var sx0 := clampi(floori((px - r - ox) / SUB), 0, SUB_N - 1)
				var sx1 := clampi(floori((px + r - ox) / SUB), 0, SUB_N - 1)
				var sz0 := clampi(floori((pz - r - oz) / SUB), 0, SUB_N - 1)
				var sz1 := clampi(floori((pz + r - oz) / SUB), 0, SUB_N - 1)
				for sz in range(sz0, sz1 + 1):
					for sx in range(sx0, sx1 + 1):
						var i := sz * SUB_N + sx
						if tops[i] <= top:
							continue
						for id in (lists[i] as Array):
							if broken[id] != 0:
								continue
							var box: AABB = tree_solids[id]
							if box.end.y <= top:
								continue
							var cx := (box.position.x + box.end.x) * 0.5 - from.x
							var cz := (box.position.z + box.end.z) * 0.5 - from.z
							var along := cx * d.x + cz * d.z
							if along < 0.0 or along > ahead:
								continue
							var ex := cx - d.x * along
							var ez := cz - d.z * along
							var w := half + trunk_radius(id)
							if ex * ex + ez * ez < w * w:
								top = box.end.y
	return top


## Highest standing obstacle (building, or tree or pole not yet snapped) within `lateral` metres of
## the line from `from` along the flat direction `d`, up to `ahead` metres out; -INF if clear.
## The breakables come from the grid, so it's cheap at any range.
func obstacle_top(from: Vector3, d: Vector3, ahead: float, lateral := 25.0) -> float:
	var top := -INF
	for box in solids:
		var c: Vector3 = box.get_center()
		var rel := Vector3(c.x - from.x, 0, c.z - from.z)
		var along := rel.dot(d)
		if along < 0.0 or along > ahead:
			continue
		if (rel - d * along).length() > lateral + maxf(box.size.x, box.size.z) * 0.5:
			continue
		top = maxf(top, box.end.y)
	if landmarks != null:
		top = maxf(top, landmarks.obstacle_top(from, d, ahead, lateral))
	if hive_rocks != null:
		top = maxf(top, hive_rocks.obstacle_top(from, d, ahead, lateral))
	if hive_spire != null:
		top = maxf(top, hive_spire.obstacle_top(from, d, ahead, lateral))
	var b := from + d * ahead
	var m := lateral + 8.0
	var c0 := _cell(Vector3(minf(from.x, b.x) - m, 0, minf(from.z, b.z) - m))
	var c1 := _cell(Vector3(maxf(from.x, b.x) + m, 0, maxf(from.z, b.z) + m))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _tree_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0:
					continue
				var box: AABB = tree_solids[id]
				if box.end.y <= top:
					continue
				var c := box.get_center()
				var rel := Vector3(c.x - from.x, 0, c.z - from.z)
				var along := rel.dot(d)
				if along < 0.0 or along > ahead:
					continue
				if (rel - d * along).length() > lateral + box.size.x * 0.5:
					continue
				top = box.end.y
	return top


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TREE_CELL), floori(p.z / TREE_CELL))


# --- Breakage ---------------------------------------------------------------------------

func _breakage() -> void:
	# Stumps: one MultiMesh for the whole map, filled in as things get snapped.
	_stumps = MultiMesh.new()
	_stumps.transform_format = MultiMesh.TRANSFORM_3D
	_stumps.use_colors = true
	_stumps.use_custom_data = true  # (TREES PAINTERLY: GroundDetail's splintered stump, its kind and reach: set_tree_style)
	_stumps.mesh = _stump_mesh()
	_stumps.instance_count = STUMP_CAP
	_stumps.set_instance_transform(0, _hidden)  # (written once before it's drawn: see commit_buildings)
	_stumps.visible_instance_count = 0
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _stumps
	smi.material_override = _tree_mat
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
	add_child(smi)
	_stump_mmi = smi
	# Splinters (lit chunks of wood) and puffs (dust, bark and leaves), pooled.
	var sp := SurfaceTool.new()
	sp.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(sp, AABB(Vector3(-0.25, -0.15, -0.8), Vector3(0.5, 0.3, 1.6)), Color.WHITE)
	sp.generate_normals()
	_splinter_pool = FxPool.new(self, sp.commit(), _mat, 220 if _bmat else 120, true)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.billboard_keep_scale = true
	pm.albedo_texture = BetaMeshes.soft_dot()
	Weather.dims(pm)
	var q := QuadMesh.new()
	_puff_pool = FxPool.new(self, q, pm, 90 if _bmat else 40, true)
	scars = BuildingScars.new(self)  # (THE SCARS ON THE BIG BUILDINGS)
	add_child(scars)
	if bool(Terrain.zone_data.get("fell", false)) and _bmat != null:
		wounds = load("res://scripts/building_wounds.gd").new(self)  # (THE BIG BLOCKS COME APART)
		add_child(wounds)
		wounds.setup(_bmat)


func is_broken(id: int) -> bool:
	return id < 0 or id >= broken.size() or broken[id] != 0


## Snap breakable `id`: it falls over the way `dir` pushes it (flat, unit), leaving a stump,
## splinters and a puff, with the crack of it heard from the player's seat. `speed` (m/s, the hit's
## closing speed) makes it go over faster and throws the debris further. Returns false if it was
## already down (a repeat from the network, or two mechs at once).
## `shatter` (a shell bursting right on it): a tree is blown apart where it stands instead.
func break_prop(id: int, dir: Vector3, speed := 0.0, shatter := false) -> bool:
	if is_broken(id):
		return false
	if shatter and wounds != null and wounds.whole.has(id):
		return wounds.cut(id, dir)  # (THE BIG BLOCKS COME APART, from the network: its top goes, it stands)
	broken[id] = 1
	if JoinRun.host_live != null:
		JoinRun.host_live.broke(id, dir, shatter)  # (for a pilot who joins later)
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	# The direction as the network carries it (64 steps), so every machine lays the wreck the same way.
	var qa := float(posmod(roundi(atan2(dir.x, dir.z) / TAU * 64.0), 64)) / 64.0 * TAU
	dir = Vector3(sin(qa), 0.0, cos(qa))
	if prop_kind[id] >= KIND_FIRST_BUILDING:
		var tc := Time.get_ticks_usec() if _prof_on else 0
		_collapse(id, dir, speed)
		if _prof_on:
			collapse_usec += Time.get_ticks_usec() - tc
			collapse_n += 1
			collapse_worst = maxi(collapse_worst, Time.get_ticks_usec() - tc)
		return true
	var mm: MultiMesh = _mms[_prop_mm[id]]
	var inst := _prop_inst[id]
	var xf := prop_xf(id)
	var kind := prop_kind[id]
	var pole := kind == KIND_POLE
	var s := prop_size[id]
	var box := tree_solids[id]
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	if shatter:
		_shatter(id, mm, inst, base, dir, s, pole, kind)
		return true
	# The stump.
	var si := _stump_n % STUMP_CAP
	_stump_n += 1
	_stumps.visible_instance_count = mini(_stump_n, STUMP_CAP)
	var sw := 0.45 if pole else s
	_stumps.set_instance_transform(si, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(sw, 0.8 if pole else 1.0, sw)), base))
	_stumps.set_instance_color(si, Color(0.55, 0.5, 0.45) if pole else Color(1, 1, 1))
	_stumps.set_instance_custom_data(si, Color(GroundDetail.BT_STUMP, STUMP_GONE, 0.95, 0.0))
	_stumps.reset_instance_physics_interpolation(si)
	# The fall: pivot just above the stump; tip down to rest on the ground ahead.
	var pivot := base + Vector3(0, 1.0, 0)
	var tall := box.size.y - 1.0
	var rest := 0.5 if pole else 1.6 * s
	var th := deg_to_rad(80.0)
	for k in 3:
		var tip := pivot + (dir * sin(th) + Vector3.UP * cos(th)) * tall
		th = acos(clampf((Terrain.height(tip.x, tip.z) + rest - pivot.y) / tall, -0.45, 0.97))
	var dur := (0.55 + 0.055 * tall) * (0.6 if speed > 28.0 else 1.0)
	_falling.append([id, 0.0, dur, pivot, xf, Vector3.UP.cross(dir).normalized(), th])
	if pole and _pole_wires.has(id):
		for w in _pole_wires[id]:
			(w[0] as MultiMesh).set_instance_transform(w[1], _hidden)
			(w[0] as MultiMesh).reset_instance_physics_interpolation(w[1])
	# Splinters and a puff of dust and bark (and leaves off a tree).
	var throw := dir * clampf(speed * 0.35, 3.0, 45.0)
	var wood := Color(0.62, 0.5, 0.33) if not pole else Color(0.5, 0.4, 0.28)
	for i in int((6 if pole else 9) * _fx_k):
		var at := base + Vector3(randf_range(-0.6, 0.6), randf_range(0.8, 3.0), randf_range(-0.6, 0.6))
		var v := throw * randf_range(0.5, 1.1) + Vector3(randf_range(-7, 7), randf_range(5, 14), randf_range(-7, 7))
		var c := wood * randf_range(0.7, 1.15) if i % 3 != 0 else Color(0.28, 0.21, 0.15)
		_spawn(_splinter_pool, at, v, randf_range(1.2, 2.0), randf_range(0.6, 1.4) * (0.7 if pole else 1.0), c)
	for i in maxi(1, int(3 * _fx_k)):
		_spawn(_puff_pool, base + Vector3(0, 1.0 + i * 1.6, 0) + dir * 1.5, throw * 0.15 + Vector3(0, 1.5, 0), 1.3, 3.0, Color(0.48, 0.42, 0.34, 0.75))
	if not pole:
		var crown := base + Vector3(0, box.size.y * 0.6, 0)
		var leaf := Color(0.22, 0.32, 0.15, 0.8) if kind == KIND_CONIFER else Color(0.30, 0.40, 0.17, 0.8)
		for i in 2:
			_spawn(_puff_pool, crown + Vector3(randf_range(-2, 2), randf_range(-1, 2), randf_range(-2, 2)), throw * 0.3 + Vector3(0, 2.0, 0), 1.6, 5.0 * s, leaf)
	if pole:
		_tree_sound(base, "wood_snap", -2.0, 1.15, 0.1)
	else:
		_snap_sound(base, tall, kind)
	return true


func _snap_sound(at: Vector3, tall: float, kind: int) -> void:
	var now := Time.get_ticks_msec()
	if now - _snap_ms < int(SNAP_GAP * 1000.0):
		return
	_snap_ms = now
	var big := tall >= BIG_TREE
	var pitch := lerpf(1.12, 0.82, clampf((tall - 6.0) / 22.0, 0.0, 1.0)) * (0.94 if kind == KIND_CONIFER else 1.0)
	if not _tree_sound(at, "tree_snap_big" if big else "tree_snap_small", -1.0 if big else -3.0, pitch, 0.1):
		_tree_sound(at, "wood_snap", 0.0, 0.95, 0.1)  # (no takes on disk: the old crack)


func _fall_sound(at: Vector3, tall: float, kind: int) -> void:
	var now := Time.get_ticks_msec()
	if now - _fall_ms < int(FALL_GAP * 1000.0):
		return
	_fall_ms = now
	var pitch := lerpf(1.1, 0.8, clampf((tall - 6.0) / 22.0, 0.0, 1.0)) * (0.95 if kind == KIND_CONIFER else 1.0)
	_tree_sound(at, "tree_fall", lerpf(-9.0, -2.0, clampf((tall - 6.0) / 22.0, 0.0, 1.0)), pitch, 0.08)


## One tree sound at `at` from the pilot's seat (Sfx: its takes, a random take, level and pitch). False: no takes.
func _tree_sound(at: Vector3, sound: String, db: float, pitch: float, spread: float) -> bool:
	if Game.sfx == null or Game.player == null or not Game.sfx.has(sound):
		return false
	var d := (Game.player.pos as Vector3).distance_to(at)
	if d < TREE_HEAR:
		Game.sfx.play(sound, db, spread, d, pitch)
	return true


## A tree (or pole) blown apart where it stands: gone in a burst of wood and leaves, a short
## shattered stump left.
## Down already, for a pilot who joins later (JoinRun): as break_prop leaves it, at once: no fall, no splinters, not a sound.
func break_silent(id: int, dir: Vector3, shatter := false) -> void:
	if is_broken(id):
		return
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	if prop_kind[id] >= KIND_FIRST_BUILDING:
		if wounds != null and wounds.whole.has(id):
			broken[id] = 1
			wounds.fell(id, dir)
		else:
			ruin_now(id, dir)
		return
	broken[id] = 1
	var mm: MultiMesh = _mms[_prop_mm[id]]
	var pole := prop_kind[id] == KIND_POLE
	var s := prop_size[id]
	var box := tree_solids[id]
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var si := _stump_n % STUMP_CAP
	_stump_n += 1
	_stumps.visible_instance_count = mini(_stump_n, STUMP_CAP)
	var sw := 0.45 if pole else s
	_stumps.set_instance_transform(si, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(sw, 0.55 if shatter else (0.8 if pole else 1.0), sw)), base))
	_stumps.set_instance_color(si, Color(0.55, 0.5, 0.45) if pole or shatter else Color(1, 1, 1))
	_stumps.set_instance_custom_data(si, Color(GroundDetail.BT_STUMP, STUMP_GONE, 0.8 if shatter else 0.95, 0.0))
	_stumps.reset_instance_physics_interpolation(si)
	if pole and _pole_wires.has(id):
		for w in _pole_wires[id]:
			(w[0] as MultiMesh).set_instance_transform(w[1], _hidden)
			(w[0] as MultiMesh).reset_instance_physics_interpolation(w[1])
	if shatter:
		mm.set_instance_transform(_prop_inst[id], _hidden)
	else:
		# (where break_prop's fall comes to rest)
		var pivot := base + Vector3(0, 1.0, 0)
		var tall := box.size.y - 1.0
		var rest := 0.5 if pole else 1.6 * s
		var th := deg_to_rad(80.0)
		for k in 3:
			var tip := pivot + (dir * sin(th) + Vector3.UP * cos(th)) * tall
			th = acos(clampf((Terrain.height(tip.x, tip.z) + rest - pivot.y) / tall, -0.45, 0.97))
		var r := Basis(Vector3.UP.cross(dir).normalized(), th)
		var xf := prop_xf(id)
		mm.set_instance_transform(_prop_inst[id], Transform3D(r * xf.basis, pivot + r * (xf.origin - pivot)))
	mm.reset_instance_physics_interpolation(_prop_inst[id])


func _shatter(id: int, mm: MultiMesh, inst: int, base: Vector3, dir: Vector3, s: float, pole: bool, kind: int) -> void:
	mm.set_instance_transform(inst, _hidden)
	mm.reset_instance_physics_interpolation(inst)
	var si := _stump_n % STUMP_CAP
	_stump_n += 1
	_stumps.visible_instance_count = mini(_stump_n, STUMP_CAP)
	var sw := 0.45 if pole else s
	_stumps.set_instance_transform(si, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(sw, 0.55, sw)), base))
	_stumps.set_instance_color(si, Color(0.45, 0.4, 0.36))
	_stumps.set_instance_custom_data(si, Color(GroundDetail.BT_STUMP, STUMP_GONE, 0.8, 0.0))
	_stumps.reset_instance_physics_interpolation(si)
	if pole and _pole_wires.has(id):
		for w in _pole_wires[id]:
			(w[0] as MultiMesh).set_instance_transform(w[1], _hidden)
			(w[0] as MultiMesh).reset_instance_physics_interpolation(w[1])
	var tall := tree_solids[id].size.y
	for i in int(10 * _fx_k):
		var at := base + Vector3(randf_range(-1, 1), randf_range(1.0, tall * 0.7), randf_range(-1, 1))
		var v := dir * randf_range(4.0, 16.0) + Vector3(randf_range(-11, 11), randf_range(6, 18), randf_range(-11, 11))
		var c := Color(0.62, 0.5, 0.33) * randf_range(0.7, 1.15) if i % 3 != 0 else Color(0.26, 0.2, 0.14)
		_spawn(_splinter_pool, at, v, randf_range(1.2, 2.2), randf_range(0.7, 1.8) * s, c)
	var leaf := Color(0.22, 0.32, 0.15, 0.85) if kind == KIND_CONIFER else Color(0.30, 0.40, 0.17, 0.85)
	for i in maxi(1, int(4 * _fx_k)):
		var at := base + Vector3(randf_range(-2, 2), tall * randf_range(0.3, 0.8), randf_range(-2, 2))
		_spawn(_puff_pool, at, dir * 2.0 + Vector3(0, 2.0, 0), 1.8, 5.5 * s, leaf if not pole and i % 2 == 0 else Color(0.45, 0.4, 0.33, 0.75))
	if pole:
		_tree_sound(base, "wood_snap", 0.0, 0.8, 0.1)
	else:
		_snap_sound(base, maxf(tall, BIG_TREE), kind)  # (blown apart: the big crack whatever its size)
		_tree_sound(base, "wood_snap", -6.0, 0.8, 0.15)  # (and the splinters)


func _spawn(pool, at: Vector3, v: Vector3, life: float, size: float, col: Color) -> void:
	var axis := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var slot: int = pool.take(Transform3D(Basis().scaled(Vector3.ONE * size), at))
	if slot < 0:
		return
	pool.mm.set_instance_color(slot, col)
	_debris.append([pool, slot, at, v, life, life, size, axis, col, pool == _puff_pool])


func _step(dt: float) -> void:
	if not _collapsing.is_empty():
		_step_collapses(dt)
	if not _smoke.is_empty():
		_step_smoke(dt)
	# Falling trees and poles: over they go, quicker and quicker, from the stump.
	var i := _falling.size() - 1
	while i >= 0:
		var f: Array = _falling[i]
		f[1] = float(f[1]) + dt
		var u := minf(float(f[1]) / float(f[2]), 1.0)
		var r := Basis(f[5], f[6] * u * u)
		var xf: Transform3D = f[4]
		var mm: MultiMesh = _mms[_prop_mm[f[0]]]
		mm.set_instance_transform(_prop_inst[f[0]], Transform3D(r * xf.basis, f[3] + r * (xf.origin - f[3])))
		if u >= 1.0:
			_falling.remove_at(i)
			# It lands: a puff of dust along where it came down.
			var box: AABB = tree_solids[f[0]]
			var tip: Vector3 = f[3] + r * Vector3(0, box.size.y * 0.7, 0)
			_spawn(_puff_pool, tip, Vector3(0, 1.0, 0), 1.4, 4.0, Color(0.5, 0.45, 0.37, 0.6))
			if prop_kind[f[0]] != KIND_POLE:
				_fall_sound(tip, box.size.y, prop_kind[f[0]])  # (the crash and thud of it coming down)
		i -= 1
	# Debris: splinters tumble and fall, puffs swell and fade.
	i = _debris.size() - 1
	while i >= 0:
		var d: Array = _debris[i]
		d[4] -= dt
		if d[4] <= 0.0:
			d[0].put(d[1])
			_debris[i] = _debris[_debris.size() - 1]
			_debris.pop_back()
			i -= 1
			continue
		var age: float = 1.0 - d[4] / d[5]
		var at: Vector3 = d[2]
		var v: Vector3 = d[3]
		var mm: MultiMesh = d[0].mm
		if d[9]:
			v *= 1.0 - 1.5 * dt
			at += v * dt
			var sz: float = d[6] * (1.0 + age * 1.6)
			mm.set_instance_transform(d[1], Transform3D(Basis().scaled(Vector3.ONE * sz), at))
			var c: Color = d[8]
			mm.set_instance_color(d[1], Color(c.r, c.g, c.b, c.a * (1.0 - age)))
		else:
			v.y -= 11.0 * dt
			at += v * dt
			var g := Terrain.height(at.x, at.z)
			if at.y < g:
				at.y = g
				v *= 0.3
			mm.set_instance_transform(d[1], Transform3D(Basis(d[7], age * 9.0).scaled(Vector3.ONE * float(d[6])), at))
		d[2] = at
		d[3] = v
		i -= 1


## The flat of a block's roof (the model's 14.4 of its 15 m).
## A sturdy building's roof at lz (m across it, its local z): a hall's pitched roof (eaves 7.8, ridge 10 of its 10 m model,
## the ridge along it), the flats' roof inside its parapet, anything else its top.
func top_at(id: int, lz: float) -> float:
	var box: AABB = tree_solids[id]
	match int(prop_kind[id]):
		KIND_FLATS, KIND_GLASS:
			return _roof_y(id)
		KIND_HALL:
			var s := (box.size.y - 0.5) / 10.0
			return box.position.y + 0.5 + s * (7.8 + 2.2 * clampf(1.0 - absf(lz) / maxf(prop_hz[id], 0.1), 0.0, 1.0))
	return box.end.y


## A body (feet at p, this radius and tall) inside a standing sturdy building's turned footprint, below its roof's level
## (up there THE ROOFS stand it on it: Terrain.ground): pushed straight out of the nearer side. ZERO if none.
var skyline: Dictionary = {}

func _sturdy_collide(p: Vector3, radius: float, height: float) -> Vector3:
	var c0 := _cell(p - Vector3(radius, 0, radius))
	var c1 := _cell(p + Vector3(radius, 0, radius))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _sturdy_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0:
					continue
				var box: AABB = tree_solids[id]
				if p.y + height < box.position.y or p.y > box.end.y:
					continue
				if skyline.has(id):
					var delta: Vector3 = skyline[id].push(p,radius,height)
					if delta!=Vector3.ZERO:return delta
					continue
				var c := box.get_center()
				var a := prop_yaw[id]
				var ca := cos(a)
				var sa := sin(a)
				var rx := p.x - c.x
				var rz := p.z - c.z
				var lx := rx * ca - rz * sa
				var lz := rx * sa + rz * ca
				var px := radius - (absf(lx) - prop_hx[id])
				var pz := radius - (absf(lz) - prop_hz[id])
				if px <= 0.0 or pz <= 0.0 or p.y >= top_at(id, lz) - 4.5:
					continue
				var ox := signf(lx) * px if px < pz else 0.0
				var oz := signf(lz) * pz if px >= pz else 0.0
				return Vector3(ox * ca + oz * sa, 0.0, -ox * sa + oz * ca)
	return Vector3.ZERO


## The standing buildings, not sturdy, whose turned footprints come within r of p (a Destroyer-class's body: Swarm._fell_at).
func houses_at(p: Vector3, r: float, height: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c0 := _cell(p - Vector3(r, 0, r))
	var c1 := _cell(p + Vector3(r, 0, r))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _bld_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0 or sturdy.has(id) or out.has(id):
					continue
				var box: AABB = tree_solids[id]
				if box.position.y > p.y + height or box.end.y < p.y:
					continue
				var c := box.get_center()
				var a := prop_yaw[id]
				var rx := p.x - c.x
				var rz := p.z - c.z
				var lx := maxf(absf(rx * cos(a) - rz * sin(a)) - prop_hx[id], 0.0)
				var lz := maxf(absf(rx * sin(a) + rz * cos(a)) - prop_hz[id], 0.0)
				if lx * lx + lz * lz < r * r:
					out.append(id)
	return out


## THE CITY GOES DOWN: the standing sturdy buildings, not the BIG ones, whose turned footprints come within r of p (a
## Destroyer-class shoving at one's face: Swarm._fell_at). The sturdy grid's few, not every building's.
func blocks_at(p: Vector3, r: float, height: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if _sturdy_grid.is_empty():
		return out
	var c0 := _cell(p - Vector3(r, 0, r))
	var c1 := _cell(p + Vector3(r, 0, r))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for id in _sturdy_grid.get(Vector2i(cx, cz), []):
				if broken[id] != 0 or big.has(id) or out.has(id):
					continue
				var box: AABB = tree_solids[id]
				if box.position.y > p.y + height or box.end.y < p.y:
					continue
				var c := box.get_center()
				var a := prop_yaw[id]
				var rx := p.x - c.x
				var rz := p.z - c.z
				var lx := maxf(absf(rx * cos(a) - rz * sin(a)) - prop_hx[id], 0.0)
				var lz := maxf(absf(rx * sin(a) + rz * cos(a)) - prop_hz[id], 0.0)
				if lx * lx + lz * lz < r * r:
					out.append(id)
	return out


## THE CITY GOES DOWN: the metres of a Destroyer-class's shoving a sturdy (not BIG) building takes before it comes down.
func shove_need(id: int) -> float:
	var vol: float = 4.0 * prop_hx[id] * prop_hz[id] * (tree_solids[id] as AABB).size.y
	return clampf(SHOVE_PER * vol / STURDY_BULK, 4.0, 30.0)


## The standing sturdy buildings with a footprint in TREE_CELL cell k (Swarm._sturdy_push).
func sturdy_in(k: Vector2i) -> Array:
	return _sturdy_grid.get(k, [])


func _roof_y(id: int) -> float:
	var box: AABB = tree_solids[id]
	return box.position.y + 0.5 + (box.size.y - 0.5) * 14.4 / 15.0


## The first standing building a round's path from a to b goes into: [id, point], or []. A Hive's spire stands in it as one (id -1:
## is_broken() has it so, nothing hurts it; the Developer 2026-12-24, "a large structure and should function as such"), but not with `spire` false: the
## tracers, whose life already ends on it (Weapons._spawn), so the native pass and this one agree.
func trace_building(a: Vector3, b: Vector3, spire := true) -> Array:
	var spt := -1.0
	if spire and hive_spire != null:
		spt = hive_spire.cut(a, b)
	if _bld_grid.is_empty():
		return [] if spt < 0.0 else [-1, a.lerp(b, spt)]
	var c0 := _cell(Vector3(minf(a.x, b.x), 0, minf(a.z, b.z)))
	var c1 := _cell(Vector3(maxf(a.x, b.x), 0, maxf(a.z, b.z)))
	var best_t := 2.0
	var best := -1
	# (the segment's own box: a building's box it doesn't touch is passed over before the turned-box test; THE CITY
	# PLANNER's downtown cells hold dozens, and every round under Props.tallest asks)
	var sx0 := minf(a.x, b.x)
	var sx1 := maxf(a.x, b.x)
	var sy0 := minf(a.y, b.y)
	var sy1 := maxf(a.y, b.y)
	var sz0 := minf(a.z, b.z)
	var sz1 := maxf(a.z, b.z)
	# (only the cells the segment crosses, each row's own stretch of it, not every cell of its box: a building is in every
	# cell its footprint covers (add_building), so one it enters is in a cell it crosses. Perf 2026-11-22, THE SEAWALL's
	# hold: a wingman's sight and muzzle lines run 300-900 m across Shiomi's downtown, and a diagonal one's box held
	# 4-9x the cells, every building in them looked at)
	var dz := b.z - a.z
	for cz in range(c0.y, c1.y + 1):
		var xa := sx0
		var xb := sx1
		if absf(dz) > 1e-6:
			var ta := (maxf(cz * TREE_CELL, sz0) - a.z) / dz
			var tb := (minf((cz + 1) * TREE_CELL, sz1) - a.z) / dz
			var xta := a.x + (b.x - a.x) * ta
			var xtb := a.x + (b.x - a.x) * tb
			xa = minf(xta, xtb) - 0.5
			xb = maxf(xta, xtb) + 0.5
		for cx in range(maxi(floori(xa / TREE_CELL), c0.x), mini(floori(xb / TREE_CELL), c1.x) + 1):
			var list = _bld_grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for id in list:
				if broken[id] != 0:
					continue
				var bb: AABB = tree_solids[id]
				if sx1 < bb.position.x or sx0 > bb.end.x or sz1 < bb.position.z or sz0 > bb.end.z or sy1 < bb.position.y or sy0 > bb.end.y:
					continue
				var t := _seg_obb(id, a, b)
				if t < best_t:
					best_t = t
					best = id
	if spt >= 0.0 and spt < best_t:
		return [-1, a.lerp(b, spt)]
	if best < 0:
		return []
	return [best, a.lerp(b, best_t)]


## Where (0..1) the segment a -> b enters building id's box, or 2.0 if it misses.
func _seg_obb(id: int, a: Vector3, b: Vector3) -> float:
	var box: AABB = tree_solids[id]
	var c := box.get_center()
	var yaw := prop_yaw[id]
	var co := cos(yaw)
	var si := sin(yaw)
	var ra := a - c
	var rb := b - c
	var la := Vector3(ra.x * co - ra.z * si, ra.y, ra.x * si + ra.z * co)
	var lb := Vector3(rb.x * co - rb.z * si, rb.y, rb.x * si + rb.z * co)
	var lo := Vector3(-prop_hx[id], -box.size.y * 0.5, -prop_hz[id])
	var hi := -lo
	var t0 := 0.0
	var t1 := 1.0
	var d := lb - la
	for k in 3:
		if absf(d[k]) < 1e-6:
			if la[k] < lo[k] or la[k] > hi[k]:
				return 2.0
			continue
		var u0 := (lo[k] - la[k]) / d[k]
		var u1 := (hi[k] - la[k]) / d[k]
		if u0 > u1:
			var tmp := u0
			u0 = u1
			u1 = tmp
		t0 = maxf(t0, u0)
		t1 = minf(t1, u1)
		if t0 > t1:
			return 2.0
	return t0


## A round (or a blast) does `dmg` to breakable id (a building, or a tree near the player), from
## the direction `dir`. When it's had enough it comes down and the network hears of it. Only the
## machine whose round it was calls this (its rounds carry damage). Returns true if this brought
## it down.
func damage(id: int, dmg: float, dir: Vector3, at := Vector3.INF, by := Vector3.INF) -> bool:
	if is_broken(id):
		return false
	if wounds != null and wounds.whole.has(id):  # (THE BIG BLOCKS COME APART; `by`: where a blast was)
		if at.is_finite() and scars != null and dmg > 0.0:
			scars.hit(id, at, dir, dmg)
			scars.send_hit(id, at, dir, dmg)
		return wounds.hurt(id, dmg, dir, at, by)
	prop_hp[id] -= dmg
	if at.is_finite() and scars != null and sturdy.has(id):
		scars.hit(id, at, dir, dmg)  # (THE SCARS ON THE BIG BUILDINGS)
		scars.send_hit(id, at, dir, dmg)  # (and everyone else's screen)
	if at.is_finite() and randf() < 0.5:
		var col: Color = prop_col[id] if id < prop_col.size() else Color(0.6, 0.5, 0.35)
		_spawn(_splinter_pool, at, -dir * randf_range(4.0, 9.0) + Vector3(randf_range(-4, 4), randf_range(3, 8), randf_range(-4, 4)), 1.2, randf_range(0.3, 0.7), col * randf_range(0.7, 1.1))
	if prop_hp[id] <= 0.0 and STURDY_STANDS and dmg < STURDY_FELL_DMG and sturdy.has(id):
		prop_hp[id] = 1.0  # (THE BIG ONES STAND: scarred, not felled)
	if prop_hp[id] > 0.0:
		return false
	var flat := Vector3(dir.x, 0, dir.z)
	if break_prop(id, flat, 20.0):
		Net.send_prop_break(net_code(id, flat))
		return true
	return false


## A blast at `at`: buildings within `r` take damage falling off with distance (the blast is
## worse for timber than a round). Same rule as damage(): the shooter's machine only. Trees
## within the player's bubble (TREE_BUBBLE) are blown apart close in and knocked flat further out.
func splash(at: Vector3, r: float, dmg: float) -> int:
	if _near_pilot(at):
		_splash_trees(at, r * 0.75, dmg)
	if _bld_grid.is_empty():
		return 0
	var c0 := _cell(at - Vector3(r, 0, r))
	var c1 := _cell(at + Vector3(r, 0, r))
	var hit: Array = []
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var list = _bld_grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for id in list:
				if broken[id] != 0 or hit.has(id):
					continue
				var box: AABB = tree_solids[id]
				if at.y > box.end.y + r or at.y < box.position.y - r:
					continue
				var c := box.get_center()
				var yaw := prop_yaw[id]
				var rx := at.x - c.x
				var rz := at.z - c.z
				var lx := maxf(absf(rx * cos(yaw) - rz * sin(yaw)) - prop_hx[id], 0.0)
				var lz := maxf(absf(rx * sin(yaw) + rz * cos(yaw)) - prop_hz[id], 0.0)
				var dist := sqrt(lx * lx + lz * lz)
				if dist < r:
					hit.append(id)
	var down := 0
	for id in hit:
		if scars != null and sturdy.has(id):
			scars.blast(id, at, r, dmg)  # (THE SCARS ON THE BIG BUILDINGS: the blast's scorch on its face)
			scars.send_blast(id, at, r, dmg)
		var c: Vector3 = (tree_solids[id] as AABB).get_center()
		if damage(id, dmg * 3.0 * (1.0 - 0.6 * clampf(Vector2(c.x - at.x, c.z - at.z).length() / maxf(r, 1.0), 0.0, 1.0)), (c - at).normalized(), Vector3.INF, at):
			down += 1
	return down  # (buildings it brought down: scripts/misconduct.gd counts the shooter's)


## The trees a blast at `at` reaches (r): close in they're blown apart, further out knocked flat
## away from it, if the blast is enough for them.
## Within TREE_BUBBLE of this machine's pilot, or (the host: the blasts that are its to call, the allies' artillery) of any
## other human's: the trees round a guest fell only when the host's pilot stood there (docs/MP_AUDIT.md 2).
func _near_pilot(at: Vector3) -> bool:
	if Game.player and Vector2(at.x - Game.player.pos.x, at.z - Game.player.pos.z).length_squared() < tree_bubble2:
		return true
	if Net.online() and Net.is_host():
		for w in Game.wing:
			if w is RemotePilot and Net.is_human(int(w.slot)) and Vector2(at.x - w.pos.x, at.z - w.pos.z).length_squared() < tree_bubble2:
				return true
	return false


func _splash_trees(at: Vector3, r: float, dmg: float) -> void:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	var hit: Array = []
	var c0 := _cell(at - Vector3(r, 0, r))
	var c1 := _cell(at + Vector3(r, 0, r))
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var k := Vector2i(cx, cz)
			if not _tree_grid.has(k):
				continue
			var s: Array = _sub_of(k)
			var lists: Array = s[0]
			var tops: PackedFloat32Array = s[1]
			if tops.is_empty():
				continue
			var ox := k.x * TREE_CELL
			var oz := k.y * TREE_CELL
			var sx0 := clampi(floori((at.x - r - ox) / SUB), 0, SUB_N - 1)
			var sx1 := clampi(floori((at.x + r - ox) / SUB), 0, SUB_N - 1)
			var sz0 := clampi(floori((at.z - r - oz) / SUB), 0, SUB_N - 1)
			var sz1 := clampi(floori((at.z + r - oz) / SUB), 0, SUB_N - 1)
			for sz in range(sz0, sz1 + 1):
				for sx in range(sx0, sx1 + 1):
					var i := sz * SUB_N + sx
					if at.y - r > tops[i]:
						continue
					for id in (lists[i] as Array):
						if broken[id] != 0 or hit.has(id):
							continue
						var box: AABB = tree_solids[id]
						if at.y < box.position.y - r:
							continue
						var dx := (box.position.x + box.end.x) * 0.5 - at.x
						var dz := (box.position.z + box.end.z) * 0.5 - at.z
						if dx * dx + dz * dz < r * r:
							hit.append(id)
	if not hit.is_empty():
		_fx_k = clampf(3.0 / hit.size(), 0.2, 1.0)
		for id in hit:
			var box: AABB = tree_solids[id]
			var c := box.get_center()
			var d := Vector2(c.x - at.x, c.z - at.z).length()
			var k := d / maxf(r, 1.0)
			prop_hp[id] -= dmg * 2.0 * (1.0 - 0.6 * k)
			if prop_hp[id] > 0.0:
				continue
			var dir := Vector3(c.x - at.x, 0, c.z - at.z)
			if dir.length_squared() < 0.01:
				dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
			var shatter := k < 0.4
			if break_prop(id, dir, lerpf(90.0, 40.0, k), shatter):
				Net.send_prop_break(net_code(id, dir, shatter))
		_fx_k = 1.0
	if _prof_on:
		tree_usec += Time.get_ticks_usec() - t0


## A broken prop on the wire: its id, whether it was blown apart, and which way it fell, in one int.
static func net_code(id: int, dir: Vector3, shatter := false) -> int:
	return id * 128 + (64 if shatter else 0) + posmod(roundi(atan2(dir.x, dir.z) / TAU * 64.0), 64)


## The other way: [id, fall direction (flat, unit), shatter].
static func net_decode(code: int) -> Array:
	var a := float(code & 63) / 64.0 * TAU
	return [code >> 7, Vector3(sin(a), 0, cos(a)), (code & 64) != 0]


# --- Shootable trees ------------------------------------------------------------------

## The 12.5 m sub-cells of one 100 m tree-grid cell (trees and poles only; buildings have their
## own trace), with the highest top in each. Built the first time a round comes through.
func _sub_of(k: Vector2i) -> Array:
	var s = _sub.get(k)
	if s != null:
		return s
	var any := false
	for id in _tree_grid.get(k, []):
		if prop_hx[id] <= 0.0:
			any = true
			break
	if not any:
		s = [[], PackedFloat32Array()]  # (no trees: tops empty)
		_sub[k] = s
		return s
	var lists: Array = []
	lists.resize(SUB_N * SUB_N)
	for i in lists.size():
		lists[i] = []
	var tops := PackedFloat32Array()
	tops.resize(SUB_N * SUB_N)
	tops.fill(-1.0e9)
	var ox := k.x * TREE_CELL
	var oz := k.y * TREE_CELL
	for id in _tree_grid.get(k, []):
		if prop_hx[id] > 0.0:
			continue
		var box: AABB = tree_solids[id]
		var x0 := clampi(floori((box.position.x - ox) / SUB), 0, SUB_N - 1)
		var x1 := clampi(floori((box.end.x - ox) / SUB), 0, SUB_N - 1)
		var z0 := clampi(floori((box.position.z - oz) / SUB), 0, SUB_N - 1)
		var z1 := clampi(floori((box.end.z - oz) / SUB), 0, SUB_N - 1)
		for sz in range(z0, z1 + 1):
			for sx in range(x0, x1 + 1):
				var i := sz * SUB_N + sx
				(lists[i] as Array).append(id)
				tops[i] = maxf(tops[i], box.end.y)
	s = [lists, tops]
	_sub[k] = s
	return s


## The first standing tree (or pole) a round's path from a to b goes into: [id, point, trunk],
## or []. trunk false: it went into the crown (rifle rounds go on through the leaves). Only call
## for rounds near the player (TREE_BUBBLE) and low (TREE_TOP).
func trace_tree(a: Vector3, b: Vector3) -> Array:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	tree_calls += 1
	var lo_x := minf(a.x, b.x)
	var hi_x := maxf(a.x, b.x)
	var lo_z := minf(a.z, b.z)
	var hi_z := maxf(a.z, b.z)
	var ymin := minf(a.y, b.y)
	var best_t := 2.0
	var best := -1
	var trunk := false
	var dx := b.x - a.x
	var dz := b.z - a.z
	var l2 := maxf(dx * dx + dz * dz, 1e-6)
	for cz in range(floori(lo_z / TREE_CELL), floori(hi_z / TREE_CELL) + 1):
		for cx in range(floori(lo_x / TREE_CELL), floori(hi_x / TREE_CELL) + 1):
			var k := Vector2i(cx, cz)
			var s = _sub.get(k)
			if s == null:
				s = _sub_of(k)
			var tops: PackedFloat32Array = s[1]
			if tops.is_empty():
				continue
			var lists: Array = s[0]
			var ox := cx * TREE_CELL
			var oz := cz * TREE_CELL
			var sx0 := clampi(floori((lo_x - ox) / SUB), 0, SUB_N - 1)
			var sx1 := clampi(floori((hi_x - ox) / SUB), 0, SUB_N - 1)
			var sz0 := clampi(floori((lo_z - oz) / SUB), 0, SUB_N - 1)
			var sz1 := clampi(floori((hi_z - oz) / SUB), 0, SUB_N - 1)
			for sz in range(sz0, sz1 + 1):
				for sx in range(sx0, sx1 + 1):
					var i := sz * SUB_N + sx
					if ymin > tops[i]:
						continue
					for id in (lists[i] as Array):
						if broken[id] != 0:
							continue
						# Quick reject: the segment's closest pass outside the tree's box (2D).
						var box: AABB = tree_solids[id]
						var hw := box.size.x * 0.5
						var fx := a.x - box.position.x - hw
						var fz := a.z - box.position.z - hw
						var tc := clampf(-(fx * dx + fz * dz) / l2, 0.0, 1.0)
						fx += dx * tc
						fz += dz * tc
						if fx * fx + fz * fz > hw * hw:
							continue
						var t := _seg_tree(id, a, b)
						var tt := t - 4.0 if t >= 4.0 else t
						if tt < best_t:
							best_t = tt
							best = id
							trunk = t >= 4.0
	if _prof_on:
		tree_usec += Time.get_ticks_usec() - t0
	if best < 0:
		return []
	return [best, a.lerp(b, best_t), trunk]


## Where (0..1) the segment a -> b goes into tree id: its crown (entered within this segment), or
## its trunk (+ 4.0); 2.0 if it misses. The crown a fat cylinder over the upper three quarters,
## the trunk a thin one up the lower third.
func _seg_tree(id: int, a: Vector3, b: Vector3) -> float:
	var box: AABB = tree_solids[id]
	var cx := box.position.x + box.size.x * 0.5
	var cz := box.position.z + box.size.z * 0.5
	var dx := b.x - a.x
	var dz := b.z - a.z
	var l2 := dx * dx + dz * dz
	if l2 < 1e-6:
		return 2.0
	var fx := a.x - cx
	var fz := a.z - cz
	var tc := -(fx * dx + fz * dz) / l2
	var px := fx + dx * tc
	var pz := fz + dz * tc
	var d2 := px * px + pz * pz
	var s := prop_size[id]
	var pole := prop_kind[id] == KIND_POLE
	var y0 := box.position.y
	var y1 := box.end.y
	if not pole:
		var rc := (2.2 if prop_kind[id] == KIND_CONIFER else 2.5) * s
		if d2 < rc * rc:
			var ti := tc - sqrt((rc * rc - d2) / l2)
			if ti >= 0.0 and ti <= 1.0:
				var y := a.y + (b.y - a.y) * ti
				if y > y0 + (y1 - y0) * 0.25 and y < y1:
					return ti
	var rt := 0.9 if pole else 0.75 * s
	if d2 < rt * rt:
		var h := sqrt((rt * rt - d2) / l2)
		if tc + h >= 0.0 and tc - h <= 1.0:
			var ti := maxf(tc - h, 0.0)
			var y := a.y + (b.y - a.y) * ti
			if y > y0 and y < y0 + (y1 - y0) * (1.0 if pole else 0.4):
				return ti + 4.0
	return 2.0


## A round strikes tree id at `at` (trunk or crown): chips of wood or a burst of leaves, and the
## damage if it's this machine's round. Returns true if the round stops there (the trunk, or a
## shell bursting in the branches: the burst itself then does the damage, see splash()).
func shoot_tree(id: int, dmg: float, dir: Vector3, at: Vector3, trunk: bool, heavy: bool) -> bool:
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	if trunk:
		_spawn(_splinter_pool, at, -dir * randf_range(3.0, 7.0) + Vector3(randf_range(-4, 4), randf_range(3, 8), randf_range(-4, 4)), 1.0, randf_range(0.35, 0.7), Color(0.68, 0.56, 0.37) * randf_range(0.8, 1.1))
		if randf() < 0.5:
			_spawn(_puff_pool, at, Vector3(0, 1.0, 0), 0.9, 1.6, Color(0.5, 0.42, 0.32, 0.7))
	else:
		var leaf := Color(0.22, 0.32, 0.15, 0.8) if prop_kind[id] == KIND_CONIFER else Color(0.30, 0.40, 0.17, 0.8)
		_spawn(_puff_pool, at, dir * 2.0 + Vector3(0, -0.5, 0), 1.2, 2.4, leaf)
		if randf() < 0.35:
			_spawn(_splinter_pool, at, dir * 4.0 + Vector3(randf_range(-3, 3), randf_range(1, 4), randf_range(-3, 3)), 1.4, 0.3, leaf * 0.9)
	if not heavy and dmg > 0.0:
		damage(id, dmg, dir)  # (the crown as the trunk from 0.7.8, half before: a player 2026-12-17, "Make trees destructible"; the Developer: "Build all four")
	if _prof_on:
		tree_usec += Time.get_ticks_usec() - t0
	return trunk or heavy


# --- Collapse -------------------------------------------------------------------------

## Which of the wreck variants building id leaves (the same on every machine).
static func _variant(id: int) -> int:
	return posmod(id * 7 + id / 5, WRECK_VARIANTS)


func _clear_footprint(id: int, dir: Vector3) -> void:
	CityNav.building_down(self, id)
	if town_shade.has(id):
		var entry: Array = town_shade[id]
		var wood := prop_kind[id] in [KIND_HOUSE1,KIND_HOUSE2,KIND_SHOP,KIND_SHED]
		(entry[0] as MultiMesh).set_instance_color(entry[1],Color(dir.x*0.5+0.5,dir.z*0.5+0.5,1.0 if wood else 0.0,0.0))
		town_shade.erase(id)


## A building comes down (HOW A BUILDING COMES DOWN, props_state: its style and timing from its id): it sags, tips or
## pancakes and sinks into its own wreck (a pre-built broken shell: wall stumps, fallen beams and roof panels, a rubble heap,
## planks), which is laid in place at once, mirrored so the debris spills the way it went. A dust cloud, planks and roof chunks
## thrown, and smoke hanging over it a while: as much as its distance from the player and this frame's other collapses allow.
func _collapse(id: int, dir: Vector3, speed: float) -> void:
	_clear_footprint(id,dir)
	var kind := int(prop_kind[id])
	if (tree_solids[id] as AABB).size.y >= 6.0:
		building_collapsed.emit((tree_solids[id] as AABB).get_center())
	if scars != null and sturdy.has(id):
		scars.clear_building(id)
	if wounds != null and wounds.whole.has(id):
		wounds.fell(id, dir)
		return
	var xf := prop_xf(id)
	var box := tree_solids[id]
	var hx := prop_hx[id]
	var hz := prop_hz[id]
	var tall := box.size.y
	var h := _col_hash(id)
	var style := _col_style(id, kind)
	var lean := deg_to_rad(lerpf(16.0, 28.0, h[0]))  # (GPT 2026-11-20: "intact houses sinking": further over)
	var axis := Vector3.UP.cross(dir).normalized()
	var pivot := xf.origin + dir * minf(hx, hz) * 0.6
	var slow := lerpf(0.82, 1.3, h[1])  # (each its own pace)
	var wait := 0.0
	match kind:
		KIND_SILO:
			lean = deg_to_rad(80.0)  # a silo topples like a tree, then lies crumpled
		KIND_FENCE:
			lean = deg_to_rad(70.0)
	match style:
		COL_PANCAKE:
			lean = deg_to_rad(lerpf(1.5, 5.0, h[0]))
			pivot = xf.origin
			slow *= 0.85
		COL_CORNER:
			var sgn := 1.0 if h[2] < 0.5 else -1.0
			var cd := dir.rotated(Vector3.UP, sgn * PI * 0.25)
			axis = Vector3.UP.cross(cd).normalized()
			pivot = xf.origin + dir * hz * 0.7 + Vector3.UP.cross(dir) * sgn * hx * 0.7
			lean = deg_to_rad(lerpf(28.0, 40.0, h[0]))
		COL_LEAN:
			lean = deg_to_rad(lerpf(40.0, 60.0, h[0]))
			slow *= 1.15
	if kind != KIND_FENCE and kind != KIND_SILO and h[3] < 0.33:
		wait = lerpf(0.12, 0.45, h[1])  # (it holds a moment, shuddering, then goes)
	if town_wrecks.has(id) and speed > 28.0:
		wait = 0.0
	var dur := (0.75 + 0.03 * tall) * (0.7 if speed > 28.0 else 1.0) * slow
	if kind == KIND_FENCE:
		dur = 0.35
	_collapsing.append([id, 0.0, dur, pivot, xf, axis, lean, 0.0, style, wait])
	var cu := prop_cu(id)
	_place_wreck(id, kind, xf, dir, cu)
	# The far box goes (the wreck is drawn at every range).
	if _prop_far_mm[id] >= 0:
		_far_xf(id, _hidden)
	# How much of the show: by its distance from the player and this frame's other collapses.
	var base := Vector3(box.get_center().x, xf.origin.y, box.get_center().z)
	var d := (Game.player.pos as Vector3).distance_to(base) if Game.player else 0.0
	var fx := 1.0 if d < COL_FX_NEAR else (0.45 if d < COL_FX_MID else 0.12)
	var fr := Engine.get_physics_frames()
	if fr != _col_frame:
		_col_frame = fr
		_col_in_frame = 0
	_col_in_frame += 1
	if _col_in_frame > COL_FULL_PER_FRAME:
		fx *= 0.4
	# Thin only cosmetic work. Damage and the final wreck stay identical.
	if Terrain.zone == "sado":
		fx *= float(Game.gfx("particles"))
	# Debris: planks in the wall's colour, dark roof chunks, a cloud of dust.
	var wall := Color(cu.r, cu.g, cu.b)
	var throw := dir * clampf(speed * 0.3, 4.0, 40.0)
	var size_k := clampf(sqrt(hx * hz) / 4.5, 0.25, 2.2)
	var pieces := 3 if kind == KIND_FENCE else int((8 + 8 * size_k) * lerpf(0.75, 1.25, h[2]))
	pieces = int(round(pieces * fx))
	for i in pieces:
		var at := base + Vector3(randf_range(-hx, hx) * 0.8, randf_range(0.5, tall * 0.8), randf_range(-hz, hz) * 0.8)
		var v := throw * randf_range(0.4, 1.0) + Vector3(randf_range(-8, 8), randf_range(4, 13), randf_range(-8, 8))
		if style == COL_PANCAKE:
			v = Vector3(v.x * 0.6, v.y * 0.5, v.z * 0.6) + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))  # (out sideways, not on)
		var col := wall * randf_range(0.7, 1.1) if i % 3 != 0 else Color(0.24, 0.24, 0.26)
		_spawn(_splinter_pool, at, v, randf_range(1.2, 2.2), randf_range(0.6, 1.6) * (0.5 if kind == KIND_FENCE else 1.0), col)
	if kind != KIND_FENCE:
		var puffs := maxi(1, int(round((3 + 3 * size_k) * fx * (1.5 if style == COL_PANCAKE else 1.0))))
		for i in puffs:
			var at := base + Vector3(randf_range(-hx, hx) * 0.7, randf_range(0.5, 3.0), randf_range(-hz, hz) * 0.7)
			_spawn(_puff_pool, at, throw * 0.12 + Vector3(randf_range(-1, 1), randf_range(1.0, 2.5), randf_range(-1, 1)), randf_range(2.0, 3.2), randf_range(4.0, 7.0) * size_k, Color(0.52, 0.48, 0.42, 0.8))
		# Dust and smoke hang over the fresh wreck for a few seconds (only where it's seen up close).
		if fx >= 0.4:
			_smoke.append([base + Vector3(0, 1.0, 0), randf_range(5.0, 8.0) * fx, dur + wait, clampf(2.5 + size_k * 2.5, 3.0, 8.0), maxf(hx, hz) * 0.6])
	var now := Time.get_ticks_msec()
	if Game.sfx and Game.player and d < 1200.0 and now - _col_snd_ms >= int(COL_SOUND_GAP * 1000.0):
		_col_snd_ms = now
		if kind == KIND_FENCE:
			Game.sfx.play("wood_snap", -8.0, 0.15, d, 1.3)
		else:
			Game.sfx.play("tree_crash", 2.0 * size_k - 2.0, 0.08, d, lerpf(0.95, 0.7, clampf(size_k - 0.5, 0.0, 1.0)) * lerpf(0.94, 1.06, h[1]))
			Game.sfx.play("wood_snap", -2.0, 0.12, d, 0.85)
			if size_k > 0.8 and d < COL_FX_MID and Game.sfx.has("expl_debris"):
				Game.sfx.play("expl_debris", -8.0, 0.1, d, 1.1)


## THE RUINED TOWNS (the Developer 2026-11-21: "a couple of small already demolished towns built using the new city builder"):
## a building that starts the mission as a ruin (CityBuild, a city feature's "ruin"; queued in ruin_after, laid at the end of
## commit_buildings once the wreck MultiMeshes exist): its wreck put down where it stood, the standing mesh gone, no fall, no
## dust, no sound, and no longer sturdy. From the plan and its seed: the same on every machine, nothing sent.
func ruin_now(id: int, dir: Vector3) -> void:
	if is_broken(id) or prop_kind[id] < KIND_FIRST_BUILDING:
		return
	broken[id] = 1
	var qa := float(posmod(roundi(atan2(dir.x, dir.z) / TAU * 64.0), 64)) / 64.0 * TAU
	dir = Vector3(sin(qa), 0.0, cos(qa))
	_clear_footprint(id,dir)
	sturdy.erase(id)
	if _ruin_static:  # (at load, commit_buildings: into the chunked batches; in play: the collapse's own MultiMesh)
		call("_ruin_wreck", id, int(prop_kind[id]), prop_xf(id), dir, prop_cu(id))  # (a higher layer's: props_buildings.gd)
	else:
		_place_wreck(id, int(prop_kind[id]), prop_xf(id), dir, prop_cu(id))
	if _prop_far_mm[id] >= 0:
		_far_xf(id, _hidden)
	_bld_xf(id, _hidden)


## Four numbers 0..1 from a building's id (the same on every machine): its collapse's lean, pace, side and hesitation.
static func _col_hash(id: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var x := (id * 2654435761 + 97) & 0x7fffffff
	for k in 4:
		x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
		x = x ^ (x >> 16)
		out.append(float(x % 10007) / 10006.0)
	return out


## How building id comes down (COL_*): a silo or a fence its own way (TOPPLE's curve with its own lean); a house, shop or
## shed any way; a big block of flats, a hall or a works shed mostly straight down or over a corner.
static func _col_style(id: int, kind: int) -> int:
	if kind == KIND_SILO or kind == KIND_FENCE:
		return COL_TOPPLE
	var r := float(posmod(id * 7919 + 13, 1000)) / 1000.0
	if kind == KIND_FLATS or kind == KIND_GLASS or kind == KIND_HALL or kind == KIND_WAREHOUSE:
		return COL_PANCAKE if r < 0.45 else (COL_CORNER if r < 0.8 else COL_TOPPLE)
	return COL_TOPPLE if r < 0.35 else (COL_PANCAKE if r < 0.55 else (COL_CORNER if r < 0.8 else COL_LEAN))


## Lay building id's wreck: its kind's wreck MultiMesh (made on first use, one slot per
## building of that kind), the building's own transform mirrored (or for a silo turned) so the
## wreck's spill side (local +z) faces the way it fell. The variant rides in the custom data.
func _place_wreck(id: int, kind: int, xf: Transform3D, dir: Vector3, cu: Color) -> void:
	var wm: MultiMesh = town_wrecks.get(id)
	var n: int
	if wm != null:
		n = wm.visible_instance_count
	else:
		wm = _wreck_mm.get(kind)
		if wm == null:
			wm = _make_wreck_mm(kind)
		n = _wreck_n[kind]
		_wreck_n[kind] = n + 1
	var wi := n % wm.instance_count
	wm.visible_instance_count = mini(n + 1, wm.instance_count)
	var b := xf.basis
	if skyline.has(id) and kind == KIND_GLASS:
		# The shared wreck uses the normal 34 x 15 x 14 model dimensions.
		var size := Vector3(prop_hx[id]*2.,tree_solids[id].size.y-.5,prop_hz[id]*2.)
		b = Basis(Vector3.UP,prop_yaw[id]) * Basis.from_scale(size / Vector3(34.,15.,14.))
	if kind == KIND_SILO:
		var sc := b.get_scale()
		b = Basis(Vector3.UP, atan2(dir.x, dir.z)) * Basis.from_scale(sc)
	else:
		var ax := b.x.normalized()
		var az := b.z.normalized()
		b = b * Basis.from_scale(Vector3(-1.0 if dir.dot(ax) < 0.0 else 1.0, 1.0, -1.0 if dir.dot(az) < 0.0 else 1.0))
	wm.set_instance_transform(wi, Transform3D(b, xf.origin))
	var roof := fposmod(cu.a, 1.0)
	if roof >= 0.5:
		roof -= 0.5
	var variant := int(wm.get_meta("fixed_variant", _variant(id)))
	wm.set_instance_custom_data(wi, Color(cu.r, cu.g, cu.b, float(variant) + roof + 0.5))
	if not town_wrecks.has(id):
		wm.reset_instance_physics_interpolation(wi)


func _make_wreck_mm(kind: int) -> MultiMesh:
	var wm := MultiMesh.new()
	wm.transform_format = MultiMesh.TRANSFORM_3D
	wm.use_custom_data = true
	wm.mesh = _wreck_meshes[kind] if _wreck_meshes.has(kind) else _wreck_mesh(kind)
	wm.instance_count = maxi(1, int(_kind_count.get(kind, 1)))
	wm.set_instance_transform(0, _hidden)  # (written once before it's drawn: see commit_buildings)
	wm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = wm
	mmi.material_override = _bmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
	add_child(mmi)
	_wreck_mm[kind] = wm
	_wreck_n[kind] = 0
	return wm


## The collapse (its style, COL_*): a hesitation first for some (a shudder), then TOPPLE / CORNER a sag (the frame giving),
## the tip the way it was pushed (over the diagonal for a corner), sinking into the wreck as it goes, a little bounce as it
## settles; PANCAKE straight down on itself, bulging; LEAN over a long way before it drops. Then the standing mesh is gone,
## the wreck stays.
func _step_collapses(dt: float) -> void:
	var i := _collapsing.size() - 1
	while i >= 0:
		var f: Array = _collapsing[i]
		f[1] = float(f[1]) + dt
		var id: int = f[0]
		var kind := int(prop_kind[id])
		var mm: MultiMesh = _mms[_prop_mm[id]]
		var xf: Transform3D = f[4]
		var pivot: Vector3 = f[3]
		var wait: float = f[9]
		var tt := float(f[1]) - wait
		if tt < 0.0:
			var sh := 0.008 * sin(float(f[1]) * 47.0) * minf(float(f[1]) / maxf(wait, 0.01), 1.0)  # (the shudder, growing)
			_bld_xf(id, Transform3D(Basis(f[5], sh) * xf.basis, xf.origin))
			i -= 1
			continue
		var u := minf(tt / float(f[2]), 1.0)
		if u >= 1.0:
			_collapsing.remove_at(i)
			_bld_xf(id, _hidden)
			mm.reset_instance_physics_interpolation(_prop_inst[id])
			if _mm_twin.has(_prop_mm[id]):
				(_mm_twin[_prop_mm[id]] as MultiMesh).reset_instance_physics_interpolation(_prop_inst[id])
			var box: AABB = tree_solids[id]
			if kind != KIND_FENCE and Game.player and (Game.player.pos as Vector3).distance_to(xf.origin) < COL_FX_MID:
				_spawn(_puff_pool, xf.origin + Vector3(0, 1.5, 0), Vector3(0, 0.8, 0), 2.6, 3.0 + box.size.y * 0.5, Color(0.5, 0.46, 0.4, 0.65))
			i -= 1
			continue
		var sq := 1.0
		var tip := 0.0
		var sink := 0.0
		var spread := 1.0
		var style: int = f[8]
		if kind == KIND_SILO or kind == KIND_FENCE:
			tip = u * u  # over it goes, whole
			sq = 1.0 - 0.25 * u
		elif style == COL_PANCAKE:
			var e := pow(u, 1.6)
			sq = 1.0 - 0.96 * e  # (down on itself)
			tip = e
			sink = 0.8 * e
			spread = 1.0 + 0.14 * e  # (bulging out as the floors go)
		elif style == COL_LEAN:
			if u < 0.55:
				var k := u / 0.55
				tip = k * k * 0.85  # (over it goes, whole)
				sq = 1.0 - 0.06 * k
			else:
				var k := (u - 0.55) / 0.45
				tip = 0.85 + 0.15 * k
				sq = 0.94 - 0.9 * k * k  # (then the frame goes)
				sink = 1.2 * k * k
		elif u < 0.3:
			var k := u / 0.3
			sq = 1.0 - 0.14 * k * k  # sag
		else:
			var k := (u - 0.3) / 0.7
			var e := k * k
			tip = e
			sq = 0.86 - 0.8 * e + 0.06 * sin(k * PI) * (1.0 - k)  # tips and goes down into the wreck
			sink = 1.2 * e
		var r := Basis(f[5], float(f[6]) * tip)
		if style != COL_PANCAKE:
			spread = 1.0 + 0.06 * tip
		_bld_xf(id, Transform3D(r * xf.basis * Basis.from_scale(Vector3(spread, maxf(sq, 0.04), spread)), pivot + r * (xf.origin - pivot) - Vector3(0, sink, 0)))
		i -= 1


## Where prop `id` is drawn, from our own copy (_mm_xf). A prop laid without one (_attach): read back from the renderer.
func prop_xf(id: int) -> Transform3D:
	return _kept_xf(_prop_mm[id], _prop_inst[id])


## Its far box.
func prop_far_xf(id: int) -> Transform3D:
	return _kept_xf(_prop_far_mm[id], _prop_far_inst[id])


func _kept_xf(mi: int, inst: int) -> Transform3D:
	var l = _mm_xf.get(mi)
	if l != null:
		if _xf_check:
			_check_kept(mi, inst, l[inst], null)
		return l[inst]
	var h0 := Hitch.ts()  # (--hitchsub: prop.read, a wait for the renderer)
	var xf := _mms[mi].get_instance_transform(inst)
	Hitch.lap_s("prop.read", h0)
	return xf


## Its custom data (a building's wall colour and roof).
func prop_cu(id: int) -> Color:
	# Ashfall packs a fire's world coordinates into RGB. Use the actual
	# wall colour for splinters and wrecks, without reading back the GPU.
	if skyline.has(id) and Terrain.zone == "ashfall":
		return prop_col[id]
	var l = _mm_cu.get(_prop_mm[id])
	if l != null:
		if _xf_check:
			_check_kept(_prop_mm[id], _prop_inst[id], null, l[_prop_inst[id]])
		return l[_prop_inst[id]]
	var h0 := Hitch.ts()
	var cu := _mms[_prop_mm[id]].get_instance_custom_data(_prop_inst[id])
	Hitch.lap_s("prop.read", h0)
	return cu


## --prop-check (a test flag, in a window: headless draws nothing to compare with): every use of our copy against the
## MultiMesh's own, a PROPCHECK line for each that differs and a count every 25.
static var _xf_check := "--prop-check" in OS.get_cmdline_user_args()
static var _chk_n := 0
static var _chk_bad := 0


func _check_kept(mi: int, inst: int, xf, cu) -> void:
	_chk_n += 1
	var ok: bool = _mms[mi].get_instance_transform(inst).is_equal_approx(xf) if xf != null else _mms[mi].get_instance_custom_data(inst).is_equal_approx(cu)
	if not ok:
		_chk_bad += 1
		LogBatch.out("PROPCHECK differs: mesh %d instance %d: ours %s, drawn %s" % [mi, inst, xf if xf != null else cu,
			_mms[mi].get_instance_transform(inst) if xf != null else _mms[mi].get_instance_custom_data(inst)])
	if _chk_n % 25 == 0:
		LogBatch.out("PROPCHECK %d compared, %d differ" % [_chk_n, _chk_bad])


## A building's far box moved.
func _far_xf(id: int, xf: Transform3D) -> void:
	(_mms[_prop_far_mm[id]] as MultiMesh).set_instance_transform(_prop_far_inst[id], xf)
	if _mm_xf.has(_prop_far_mm[id]):
		_mm_xf[_prop_far_mm[id]][_prop_far_inst[id]] = xf


## A standing building's transform, in its MultiMesh and its close-up twin.
func _bld_xf(id: int, xf: Transform3D) -> void:
	if town_fronts.has(id):
		var front: Array = town_fronts[id]
		(front[0] as MultiMesh).set_instance_transform(front[1], xf)
	(_mms[_prop_mm[id]] as MultiMesh).set_instance_transform(_prop_inst[id], xf)
	if _mm_xf.has(_prop_mm[id]):
		_mm_xf[_prop_mm[id]][_prop_inst[id]] = xf
	if _mm_twin.has(_prop_mm[id]):
		(_mm_twin[_prop_mm[id]] as MultiMesh).set_instance_transform(_prop_inst[id], xf)


## Smoke and dust drifting up off fresh wrecks: a puff now and then, for a few seconds, only
## where the player can see it.
func _step_smoke(dt: float) -> void:
	var i := _smoke.size() - 1
	var me: Vector3 = Game.player.pos if Game.player else Vector3.ZERO
	while i >= 0:
		var s: Array = _smoke[i]
		s[1] = float(s[1]) - dt
		s[2] = float(s[2]) - dt
		if float(s[1]) <= 0.0:
			_smoke[i] = _smoke[_smoke.size() - 1]
			_smoke.pop_back()
			i -= 1
			continue
		if float(s[2]) <= 0.0:
			s[2] = randf_range(0.35, 0.6)
			var at: Vector3 = s[0]
			if at.distance_squared_to(me) < 2500.0 * 2500.0:
				var w: float = s[4]
				var fade := clampf(float(s[1]) / 4.0, 0.25, 1.0)
				var g := randf_range(0.3, 0.42)
				_spawn(_puff_pool, at + Vector3(randf_range(-w, w), randf_range(0.0, 2.0), randf_range(-w, w)), Vector3(randf_range(-0.6, 0.6), randf_range(1.8, 3.2), randf_range(-0.6, 0.6)),
					randf_range(2.6, 3.6), float(s[3]) * randf_range(0.7, 1.1), Color(g, g * 0.95, g * 0.9, 0.55 * fade))
		i -= 1
