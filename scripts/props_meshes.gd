extends "res://scripts/props_state.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 7: pure mesh builders: primitives, building/far/wreck meshes, classic and painterly tree meshes
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.



static func building_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/building.gdshader")
	m.set_shader_parameter("detail_far", building_far)
	m.set_shader_parameter("plaster_tex", load("res://assets/props/detail_plaster.png"))
	m.set_shader_parameter("facade", load("res://assets/buildings/facade.png"))
	m.set_shader_parameter("signs", load("res://assets/buildings/signs.png"))
	m.set_shader_parameter("ads", load("res://assets/buildings/ads.png"))  # (THE CITY'S DECOR: tools/bake_city_ads.py)
	m.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	if bool(Terrain.zone_data.get("crisp", false)):
		m.set_shader_parameter("crisp", 1.0)  # (every building's faces lit flat, not as one rounded lump: a wide city's)
	if PropsStyle.on:
		PropsStyle.style_building(m, true)
	_building_mats.append(weakref(m))
	return m


## A thin square beam from a to b.
func _strut(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized() * r
	var v := d.cross(u).normalized() * r
	var ring := [u + v, u - v, -u - v, -u + v]
	var mid := (a + b) * 0.5
	for i in 4:
		var j := (i + 1) % 4
		_quad(st, a + ring[i], b + ring[i], b + ring[j], a + ring[j], col, mid)


## A building kind's mesh. `near`: the close-up one (drawn out to NEAR_DETAIL), with the cheap extra
## geometry that only reads up close (eaves gutters, TV aerials, balconies, awnings, canopies); the
## other is the same silhouette without them. Both carry the per-face data the building shader lays
## its windows, doors, materials and grime out from (_fbox / _fpitched: CUSTOM0 / CUSTOM1).
func _building_mesh(kind: int, near := false) -> ArrayMesh:
	var key := kind * 2 + (1 if near else 0)
	if _kind_mesh.has(key):
		return _kind_mesh[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_uv(Vector2.ZERO)  # (UV in the format from the first vertex: the storey parts set UV.y)
	_nofc(st)
	var aw := BS.AUTO_WALL
	var ar := BS.AUTO_ROOF
	match kind:
		KIND_HOUSE1:
			_fbox(st, AABB(Vector3(-5.1, -1.5, -4.1), Vector3(10.2, 1.9, 8.2)), _STONE, _all4(BS.STONE, 0))
			_fbox(st, AABB(Vector3(-5.0, 0.4, -4.0), Vector3(10.0, 2.8, 8.0)), _W, {"f": [aw, BP.HOUSE_FRONT], "b": [aw, BP.HOUSE_BACK], "r": [aw, BP.HOUSE_SIDE], "l": [aw, BP.HOUSE_SIDE]})
			_fbox(st, AABB(Vector3(-4.2, 2.55, -5.0), Vector3(3.6, 0.15, 1.0)), _R, {"t": [ar, 0]})  # porch roof
			_fpitched(st, AABB(Vector3(-5.6, 3.2, -4.6), Vector3(11.2, 2.4, 9.2)), false, _R, _W, ar, aw)
			_nofc(st)
			_box(st, AABB(Vector3(-5.6, 5.45, -0.25), Vector3(11.2, 0.3, 0.5)), _R * 0.8)  # ridge
			if near:
				_house_extras(st, 5.0, 4.0, 3.2, 5.45, 2.4)
		KIND_HOUSE2:
			_fbox(st, AABB(Vector3(-5.1, -1.5, -4.1), Vector3(10.2, 1.9, 8.2)), _STONE, _all4(BS.STONE, 0))
			_fbox(st, AABB(Vector3(-5.0, 0.4, -4.0), Vector3(10.0, 5.6, 8.0)), _W, {"f": [aw, BP.HOUSE_FRONT], "b": [aw, BP.HOUSE_BACK], "r": [aw, BP.HOUSE_SIDE], "l": [aw, BP.HOUSE_SIDE]})
			_fbox(st, AABB(Vector3(-5.5, 3.0, -4.5), Vector3(11.0, 0.22, 9.0)), _R, {"t": [ar, 0]})  # the pent roof between storeys
			_fpitched(st, AABB(Vector3(-5.6, 6.0, -4.6), Vector3(11.2, 2.5, 9.2)), false, _R, _W, ar, aw)
			_nofc(st)
			_box(st, AABB(Vector3(-5.6, 8.3, -0.25), Vector3(11.2, 0.3, 0.5)), _R * 0.8)
			if near:
				_house_extras(st, 5.0, 4.0, 6.0, 8.3, 2.5)
				# A little steel balcony off the upper floor, a futon over its rail now and then.
				_fbox(st, AABB(Vector3(-1.6, 3.35, -4.95), Vector3(3.6, 0.1, 0.95)), Color(0.5, 0.5, 0.5, 0.0), {})
				_fbox(st, AABB(Vector3(-1.6, 3.45, -4.98), Vector3(3.6, 0.95, 0.04)), Color(0.6, 0.6, 0.58, 0.0), {"f": [BS.RAIL, 0], "b": [BS.RAIL, 0]})
		KIND_BARN:
			_fbox(st, AABB(Vector3(-6.1, -1.5, -10.1), Vector3(12.2, 1.7, 20.2)), _STONE, _all4(BS.STONE, 0))
			var front := Color(-6.0, 6.0, 0.2, 11.0)  # the front's door and hayloft span the wall and the gable
			_fbox(st, AABB(Vector3(-6.0, 0.2, -10.0), Vector3(12.0, 5.8, 20.0)), _W, {"f": [BS.WOOD_V, BP.BARN_FRONT, front], "b": [BS.WOOD_V, 0], "r": [BS.WOOD_V, BP.BARN_SIDE], "l": [BS.WOOD_V, BP.BARN_SIDE]})
			# Gambrel roof, ridge along z.
			var prof := [Vector2(-6.4, 6.0), Vector2(-4.3, 9.3), Vector2(0.0, 11.0), Vector2(4.3, 9.3), Vector2(6.4, 6.0)]
			for i in 4:
				var a: Vector2 = prof[i]
				var b: Vector2 = prof[i + 1]
				var hi := a if a.y > b.y else b
				var lo := b if a.y > b.y else a
				_fc(st, Color(-10.4, 10.4, hi.x, lo.x), Color(BS.CORR_ROOF, 0, 4, hi.y - lo.y))
				_quad(st, Vector3(a.x, a.y, -10.4), Vector3(b.x, b.y, -10.4), Vector3(b.x, b.y, 10.4), Vector3(a.x, a.y, 10.4), _R * (0.9 + 0.1 * float(i % 2)), Vector3(0, 7, 0))
			for zf in [-10.0, 10.0]:
				var ins := Vector3(0, 8, 0)
				if zf < 0.0:
					_fc(st, front, Color(BS.WOOD_V, BP.BARN_FRONT, -1, 0.3))
				else:
					_fc(st, Color(-6.0, 6.0, 0.2, 11.0), Color(BS.WOOD_V, 0, 1, 0.6))
				for i in 4:
					var a: Vector2 = prof[i]
					var b: Vector2 = prof[i + 1]
					_tri(st, Vector3(0, 6.0, zf), Vector3(clampf(a.x, -6.0, 6.0), a.y, zf), Vector3(clampf(b.x, -6.0, 6.0), b.y, zf), _W, ins)
			_nofc(st)
			if near:
				_box(st, AABB(Vector3(-0.25, 10.9, -10.5), Vector3(0.5, 0.25, 21.0)), _R * 0.7)  # ridge cap
				_box(st, AABB(Vector3(-2.9, 4.75, -10.3), Vector3(5.8, 0.2, 0.3)), Color(0.22, 0.2, 0.18, 0.0))  # the door track
		KIND_SHED:
			var sf := Color(-2.25, 2.25, 0.0, 3.1)
			_fbox(st, AABB(Vector3(-2.25, -1.0, -1.75), Vector3(4.5, 3.4, 3.5)), _W, {"f": [BS.WOOD_V, BP.SHED_FRONT, sf], "b": [BS.WOOD_V, 0], "r": [BS.WOOD_V, 0], "l": [BS.WOOD_V, 0]})
			var y0 := 2.4
			var y1 := 3.2
			_fc(st, Color(-2.6, 2.6, -2.1, 2.1), Color(BS.CORR_ROOF, 0, 3, y1 - y0))
			_quad(st, Vector3(-2.6, y1, -2.1), Vector3(2.6, y1, -2.1), Vector3(2.6, y0, 2.1), Vector3(-2.6, y0, 2.1), _R, Vector3(0, 0, 0))
			_fc(st, Color(-1.75, 1.75, 0.0, 3.1), Color(BS.WOOD_V, 0, 2, 0.4))
			_tri(st, Vector3(-2.25, y0, -1.75), Vector3(-2.25, y1 - 0.1, -1.75), Vector3(-2.25, y0, 1.75), _W, Vector3(0, 1, 0))
			_fc(st, Color(-1.75, 1.75, 0.0, 3.1), Color(BS.WOOD_V, 0, -2, 0.5))
			_tri(st, Vector3(2.25, y0, -1.75), Vector3(2.25, y1 - 0.1, -1.75), Vector3(2.25, y0, 1.75), _W, Vector3(0, 1, 0))
			_fc(st, sf, Color(BS.WOOD_V, BP.SHED_FRONT, -1, 0.1))
			_quad(st, Vector3(-2.25, y0, -1.75), Vector3(2.25, y0, -1.75), Vector3(2.25, y1 - 0.1, -1.75), Vector3(-2.25, y1 - 0.1, -1.75), _W, Vector3(0, 1, 0))
			_nofc(st)
		KIND_KURA:
			_fbox(st, AABB(Vector3(-2.85, -1.5, -3.85), Vector3(5.7, 2.1, 7.7)), _STONE, _all4(BS.STONE, 0))
			var wf := Color(-2.75, 2.75, 0.6, 5.5)
			var wsd := Color(-3.75, 3.75, 0.6, 5.5)
			_fbox(st, AABB(Vector3(-2.75, 0.6, -3.75), Vector3(5.5, 4.9, 7.5)), _W, {"f": [BS.PLASTER, BP.KURA_FRONT], "b": [BS.PLASTER, BP.KURA_SIDE], "r": [BS.PLASTER, BP.KURA_SIDE], "l": [BS.PLASTER, BP.KURA_SIDE]})
			# The namako band (diagonal tiles): the openings run on over it, laid as on the wall.
			_fbox(st, AABB(Vector3(-2.82, 0.6, -3.82), Vector3(5.64, 1.4, 7.64)), Color(0.2, 0.2, 0.22, 0.0), {"f": [BS.NAMAKO, BP.KURA_FRONT, wf], "b": [BS.NAMAKO, BP.KURA_SIDE, wf],
				"r": [BS.NAMAKO, BP.KURA_SIDE, wsd], "l": [BS.NAMAKO, BP.KURA_SIDE, wsd]})
			_fpitched(st, AABB(Vector3(-3.4, 5.5, -4.3), Vector3(6.8, 1.9, 8.6)), true, _R, _W, ar, BS.PLASTER)
			_nofc(st)
			_box(st, AABB(Vector3(-0.35, 7.25, -4.4), Vector3(0.7, 0.4, 8.8)), _R * 0.8)
			if near:
				_box(st, AABB(Vector3(-2.95, 5.15, -3.95), Vector3(5.9, 0.38, 7.9)), _W * 0.97)  # the thick plaster eave band
				for zf in [-4.5, 4.2]:
					_box(st, AABB(Vector3(-0.45, 7.1, zf), Vector3(0.9, 0.7, 0.3)), _R * 0.7)  # onigawara
				_box(st, AABB(Vector3(-1.05, 2.85, -4.2), Vector3(2.1, 0.12, 0.45)), _R)  # a little hood over the door
		KIND_SILO:
			_prism(st, Vector3(0, -1.0, 0), 3.2, 3.2, 1.6, 10, _STONE, Color(), false)
			_fc(st, Color(-3.0, 3.0, 0.0, 12.0), Color(BS.STEEL, 0, 1, 0.5))
			_prism(st, Vector3(0, 0.0, 0), 3.0, 3.0, 12.0, 10, _W, Color(), false)
			_nofc(st)
			for y in [3.0, 7.0, 11.0]:
				_prism(st, Vector3(0, y, 0), 3.08, 3.08, 0.3, 10, _W * 0.75, Color(), false)
			_prism(st, Vector3(0, 12.0, 0), 3.0, 0.5, 2.0, 10, _R, _R, true)
			_box(st, AABB(Vector3(2.95, 0.0, -0.35), Vector3(0.25, 12.4, 0.7)), Color(0.25, 0.25, 0.27, 0.0))  # ladder
		KIND_GREENHOUSE:
			var plastic := Color(0.80, 0.84, 0.82, 0.0)
			var segs := 7
			var hw := 2.8
			for i in segs:
				var a0 := PI * i / segs
				var a1 := PI * (i + 1) / segs
				var p0 := Vector2(-cos(a0) * hw, sin(a0) * 3.0)
				var p1 := Vector2(-cos(a1) * hw, sin(a1) * 3.0)
				var sh := 0.8 + 0.2 * sin((a0 + a1) * 0.5)
				_quad(st, Vector3(p0.x, p0.y, -11.0), Vector3(p1.x, p1.y, -11.0), Vector3(p1.x, p1.y, 11.0), Vector3(p0.x, p0.y, 11.0), plastic * sh, Vector3(0, 0.5, 0))
				for zf in [-11.0, 11.0]:
					_tri(st, Vector3(0, 0, zf), Vector3(p0.x, p0.y, zf), Vector3(p1.x, p1.y, zf), plastic * 0.92, Vector3(0, 1, 0))
			for k in 6:
				var z := -11.0 + k * 4.4
				_box(st, AABB(Vector3(-0.1, 2.9, z - 0.05), Vector3(0.2, 0.15, 0.1)), Color(0.4, 0.4, 0.4, 0.0))
			_box(st, AABB(Vector3(-0.15, 2.95, -11.0), Vector3(0.3, 0.12, 22.0)), Color(0.42, 0.42, 0.42, 0.0))
		KIND_FENCE:
			for x in [-5.0, -2.5, 0.0, 2.5, 5.0]:
				_box(st, AABB(Vector3(x - 0.08, -0.4, -0.08), Vector3(0.16, 1.8, 0.16)), _W * 0.8)
			for y in [0.5, 1.1]:
				_box(st, AABB(Vector3(-5.0, y, -0.04), Vector3(10.0, 0.12, 0.08)), _W)
		KIND_HUT:
			for x in [-8.0, -3.0, 3.0, 8.0]:
				_box(st, AABB(Vector3(x - 0.4, -1.2, -3.5), Vector3(0.8, 1.6, 7.0)), _STONE)
			_fbox(st, AABB(Vector3(-9.0, 0.3, -3.5), Vector3(18.0, 3.0, 7.0)), _W, {"f": [BS.PREFAB, BP.HUT_FRONT], "b": [BS.PREFAB, BP.HUT_SIDE], "r": [BS.PREFAB, BP.HUT_SIDE], "l": [BS.PREFAB, BP.HUT_SIDE]})
			_fbox(st, AABB(Vector3(-9.3, 3.3, -3.8), Vector3(18.6, 0.3, 7.6)), _R, {"t": [BS.CORR_ROOF, 0]})
			_nofc(st)
			if near:
				_box(st, AABB(Vector3(-1.0, 0.0, -4.4), Vector3(2.0, 0.3, 0.9)), _STONE)  # the step
				for x in [-6.0, 5.0]:
					_prism(st, Vector3(x, 3.6, 1.5), 0.18, 0.18, 0.9, 6, Color(0.3, 0.3, 0.32, 0.0), Color(0.2, 0.2, 0.2, 0.0), true)  # stove pipes
				_box(st, AABB(Vector3(-9.35, 3.18, -3.95), Vector3(18.7, 0.14, 0.18)), Color(0.35, 0.35, 0.36, 0.0))  # gutter
		KIND_HALL:
			_fbox(st, AABB(Vector3(-17.1, -1.5, -6.1), Vector3(34.2, 1.8, 12.2)), _STONE, _all4(BS.STONE, 0))
			_fbox(st, AABB(Vector3(-17.0, 0.3, -6.0), Vector3(34.0, 7.5, 12.0)), _W, {"f": [aw, BP.HALL_FRONT], "b": [aw, BP.HALL_BACK], "r": [aw, BP.HALL_END], "l": [aw, BP.HALL_END]})
			_fbox(st, AABB(Vector3(-3.5, 3.1, -7.6), Vector3(7.0, 0.3, 1.8)), _R, {"t": [BS.FLAT_ROOF, 0]})
			_fpitched(st, AABB(Vector3(-17.6, 7.8, -6.6), Vector3(35.2, 2.2, 13.2)), false, _R, _W, ar, aw)
			_nofc(st)
			if near:
				for zf in [-6.75, 6.6]:
					_box(st, AABB(Vector3(-17.6, 7.65, zf), Vector3(35.2, 0.16, 0.18)), Color(0.35, 0.35, 0.36, 0.0))  # gutters
				for x in [-9.0, 0.0, 9.0]:
					_box(st, AABB(Vector3(x - 0.5, 9.4, -0.5), Vector3(1.0, 1.0, 1.0)), Color(0.4, 0.4, 0.4, 0.0))  # roof vents
				for x in [-3.4, 3.3]:
					_box(st, AABB(Vector3(x, 0.3, -7.5), Vector3(0.12, 2.8, 0.12)), Color(0.55, 0.55, 0.53, 0.0))  # porch posts
		KIND_FLATS:
			# A block of flats (danchi): concrete, balconies all along the front, a parapet, the
			# stair and lift housing and a water tank on the roof. Storeys are laid in metres by the
			# shader whatever the instance's height; the balconies ride those storeys (UV.y).
			_fbox(st, AABB(Vector3(-17.1, -1.5, -7.1), Vector3(34.2, 1.8, 14.2)), _STONE, _all4(BS.CONCRETE, 0))
			var wall := AABB(Vector3(-17.0, 0.3, -7.0), Vector3(34.0, 14.1, 14.0))
			_fbox(st, wall, _W, {"f": [BS.CONCRETE, BP.FLATS_FRONT], "b": [BS.CONCRETE, BP.FLATS_BACK], "r": [BS.CONCRETE, BP.FLATS_END], "l": [BS.CONCRETE, BP.FLATS_END], "t": [BS.FLAT_ROOF, 0]})
			# THE ROOFS, VARIED (the Developer 2026-11-12: "building variations, keep the size the same but make them a bit more distinct so
			# its not the same tower block everywhere"; "hunt down any crude or non textured areas, e.g. tops of some buildings"): four
			# sets of roof furniture in the one mesh, each block showing one (by where it stands: the shader folds the rest away), all
			# kept at their size in metres however tall the block (no 10 m stair housing on a tower). _rf marks which; each housing
			# with a door and a roofed top.
			for b in [AABB(Vector3(-17.0, 14.4, -7.0), Vector3(34.0, 0.6, 0.25)), AABB(Vector3(-17.0, 14.4, 6.75), Vector3(34.0, 0.6, 0.25)),
					AABB(Vector3(-17.0, 14.4, -7.0), Vector3(0.25, 0.6, 14.0)), AABB(Vector3(16.75, 14.4, -7.0), Vector3(0.25, 0.6, 14.0))]:
				_rf(st, -1)
				_fbox(st, b, Color(0.86, 0.86, 0.84, 1.0), _all4(BS.CONCRETE, 0))  # the parapet (every set)
			var hs := {"f": [BS.CONCRETE, BP.TOWER], "b": [BS.CONCRETE, 0], "r": [BS.CONCRETE, 0], "l": [BS.CONCRETE, 0], "t": [BS.FLAT_ROOF, 0]}
			# 0: the one stair and lift housing in the middle, the water tank east
			_rf(st, 0)
			_fbox(st, AABB(Vector3(-2.5, 14.4, -1.0), Vector3(5.0, 2.6, 5.0)), _W, hs)
			# 1: a stairwell at each end (a long slab block's two), the tank on the west one
			_rf(st, 1)
			_fbox(st, AABB(Vector3(-13.5, 14.4, -2.0), Vector3(4.5, 2.8, 5.0)), _W, hs)
			_rf(st, 1)
			_fbox(st, AABB(Vector3(8.5, 14.4, -2.0), Vector3(4.5, 2.8, 5.0)), _W, hs)
			# 2: the housing west, a sign along the roof's front edge on its frame (the signs' board)
			_rf(st, 2)
			_fbox(st, AABB(Vector3(-11.0, 14.4, -1.5), Vector3(5.0, 2.6, 5.0)), _W, hs)
			_rf(st, 2)
			_fbox(st, AABB(Vector3(-1.0, 16.2, -6.6), Vector3(14.0, 3.0, 0.3)), _W * 0.9, {"f": [BS.STEEL, BP.ROOF_SIGN], "b": [BS.STEEL, 0], "t": [BS.STEEL, 0]})
			# 3: a set-back top floor over the west half (a penthouse flat), its own parapet line, a small housing on the east
			_rf(st, 3)
			_fbox(st, AABB(Vector3(-16.0, 14.4, -5.0), Vector3(15.0, 2.9, 11.0)), _W, {"f": [BS.CONCRETE, BP.FLATS_BACK], "b": [BS.CONCRETE, BP.FLATS_BACK],
				"r": [BS.CONCRETE, BP.FLATS_END], "l": [BS.CONCRETE, BP.FLATS_END], "t": [BS.FLAT_ROOF, 0]})
			_rf(st, 3)
			_fbox(st, AABB(Vector3(6.0, 14.4, -1.0), Vector3(4.0, 2.4, 4.0)), _W, hs)
			# (decor 2) a billboard along the roof's back, facing the street, on its frame
			_decor(st, 2)
			_fbox(st, AABB(Vector3(1.0, 17.2, 5.2), Vector3(12.0, 6.0, 0.3)), Color(0.2, 0.2, 0.22, 0.0), {"f": [BS.STEEL, BP.BILLBOARD]})  # (its back plain dark: the frame's in front of it)
			_nofc(st)
			for x in [2.0, 7.0, 12.0]:
				_box(st, AABB(Vector3(x - 0.12, 14.4, 5.5), Vector3(0.24, 8.8, 0.24)), Color(0.34, 0.34, 0.36, 0.0))  # the frame's posts, up its back (every tier: no board in the air)
			for y in [16.9, 19.0, 21.1, 23.0]:
				_box(st, AABB(Vector3(1.0, y, 5.5), Vector3(12.0, 0.22, 0.26)), Color(0.34, 0.34, 0.36, 0.0))  # and its rails
			_rf_end(st)
			if near:
				# (decor 0) a hanging sign off the front's west corner, out past the balconies
				_decor(st, 0)
				_fbox(st, AABB(Vector3(-16.4, 3.2, -10.2), Vector3(0.4, 7.6, 1.9)), Color(0.22, 0.22, 0.24, 0.0), {"r": [BS.STEEL, BP.VSIGN], "l": [BS.STEEL, BP.VSIGN]})
				_nofc(st)
				_box(st, AABB(Vector3(-16.3, 4.0, -8.4), Vector3(0.2, 0.2, 1.4)), Color(0.26, 0.26, 0.28, 0.0))
				_box(st, AABB(Vector3(-16.3, 10.0, -8.4), Vector3(0.2, 0.2, 1.4)), Color(0.26, 0.26, 0.28, 0.0))
				_rf_end(st)
				var tank := [[0, Vector2(9.0, 0.6)], [1, Vector2(-12.6, -1.6)], [2, Vector2(4.0, -3.0)], [3, Vector2(11.0, 2.0)]]
				for tk in tank:
					_rf(st, int(tk[0]))
					var o: Vector2 = tk[1]
					var ty := 14.4 + (2.8 if int(tk[0]) == 1 else 0.0)  # (set 1: up on its stairwell)
					for c in [Vector2(0.4, 0.4), Vector2(2.4, 0.4), Vector2(0.4, 2.4), Vector2(2.4, 2.4)]:
						_box(st, AABB(Vector3(o.x + c.x - 0.08, ty, o.y + c.y - 0.08), Vector3(0.16, 1.6, 0.16)), Color(0.3, 0.3, 0.32, 0.0))
					_box(st, AABB(Vector3(o.x, ty + 1.6, o.y), Vector3(2.8, 1.6, 2.8)), Color(0.74, 0.74, 0.7, 0.0))
				_rf(st, 2)  # set 2's sign posts
				for x in [0.0, 6.0, 12.0]:
					_box(st, AABB(Vector3(x - 0.1, 14.4, -6.5), Vector3(0.2, 1.8, 0.2)), Color(0.28, 0.28, 0.3, 0.0))
				_rf_end(st)
				# Balconies, storey 1 up: a slab and a rail panel, the rail's tile laid in metres (up to 21 storeys: the shader folds
				# away the ones over a block's own; 2026-11-12, the towers had them only to the 7th floor, bare above).
				for k in range(1, 22):
					_storey_box(st, k, -16.8, 16.8, -8.15, -7.0, -0.18, 0.0, _W * 0.95, wall, BS.CONCRETE, BP.FLATS_FRONT)
					_storey_box(st, k, -16.8, 16.8, -8.2, -8.12, 0.0, 1.05, Color(0.62, 0.62, 0.6, 0.0), wall, BS.RAIL, BP.FLATS_FRONT)
					for x in [-10.0, -3.2, 3.6, 10.4]:
						_storey_box(st, k, x, x + 0.12, -8.15, -7.0, 0.0, 2.3, _W * 0.9, wall, BS.CONCRETE, BP.FLATS_FRONT)  # the fire partitions
				_nofc(st)
		KIND_GLASS:
			_glass_tower(st, near)
		KIND_WAREHOUSE:
			# A warehouse / works shed: corrugated sheet or concrete block on a loading dock,
			# shutters and high windows along every wall, a shallow corrugated roof.
			_fbox(st, AABB(Vector3(-15.2, -1.5, -10.2), Vector3(30.4, 2.0, 20.4)), _STONE, _all4(BS.CONCRETE, 0))
			_fbox(st, AABB(Vector3(-15.0, 0.5, -10.0), Vector3(30.0, 7.5, 20.0)), _W, {"f": [BS.AUTO_WARE, BP.WARE_FRONT], "b": [BS.AUTO_WARE, BP.WARE], "r": [BS.AUTO_WARE, BP.WARE], "l": [BS.AUTO_WARE, BP.WARE]})
			_fpitched(st, AABB(Vector3(-15.5, 8.0, -10.5), Vector3(31.0, 1.2, 21.0)), false, _R, _W, BS.CORR_ROOF, BS.AUTO_WARE)
			_nofc(st)
			if near:
				_box(st, AABB(Vector3(-15.5, 9.1, -0.6), Vector3(31.0, 0.35, 1.2)), _R * 0.85)  # ridge vent
				for zf in [-12.0, 10.0]:
					_fbox(st, AABB(Vector3(-13.0, 5.0, zf), Vector3(26.0, 0.18, 2.0)), _R, {"t": [BS.CORR_ROOF, 0]})  # canopies over the doors
					_nofc(st)
				for x in [-14.8, 14.6]:
					for zf in [-10.15, 9.95]:
						_box(st, AABB(Vector3(x, 0.5, zf), Vector3(0.2, 7.5, 0.2)), Color(0.32, 0.32, 0.33, 0.0))  # downpipes
		KIND_SHOP:
			# A town shop with the family upstairs: the shop front, its awning and sign, a false
			# front hiding the roof (kanban style), a pitched roof behind.
			_fbox(st, AABB(Vector3(-5.1, -1.5, -4.1), Vector3(10.2, 1.65, 8.2)), _STONE, _all4(BS.CONCRETE, 0))
			var sw := AABB(Vector3(-5.0, 0.15, -4.0), Vector3(10.0, 6.45, 8.0))
			_fbox(st, sw, _W, {"f": [BS.AUTO_SHOP, BP.SHOP_FRONT], "b": [aw, BP.HOUSE_BACK], "r": [aw, BP.HOUSE_SIDE], "l": [aw, BP.HOUSE_SIDE]})
			_fbox(st, AABB(Vector3(-5.05, 6.6, -4.1), Vector3(10.1, 1.3, 0.3)), _W, {"f": [BS.AUTO_SHOP, 0], "b": [BS.CONCRETE, 0], "r": [BS.CONCRETE, 0], "l": [BS.CONCRETE, 0], "t": [BS.CONCRETE, 0]})
			_fpitched(st, AABB(Vector3(-5.4, 6.6, -3.8), Vector3(10.8, 1.8, 8.3)), false, _R, _W, ar, aw)
			_nofc(st)
			if near:
				_storey_box(st, 1, -4.9, 4.9, -5.2, -4.0, -0.9, -0.6, _W, sw, BS.AWNING, BP.SHOP_FRONT, true)  # the awning, sloping out
				_nofc(st)
				_aerial(st, Vector3(2.5, 7.9, 1.5), 2.2)
				# SadoTown supplies the projecting boards. A second one can
				# overlap a board and advertise a different trade from the fascia.
				if Terrain.zone != "sado":
					# (decor 1) a hanging sign off the front's east corner, over the awning
					_decor(st, 1)
					_fbox(st, AABB(Vector3(4.3, 2.8, -5.6), Vector3(0.35, 3.8, 1.25)), Color(0.22, 0.22, 0.24, 0.0), {"r": [BS.STEEL, BP.VSIGN], "l": [BS.STEEL, BP.VSIGN]})
					_nofc(st)
					_box(st, AABB(Vector3(4.38, 6.2, -4.4), Vector3(0.18, 0.18, 0.4)), Color(0.26, 0.26, 0.28, 0.0))
					_rf_end(st)
	st.generate_normals()
	var m := st.commit()
	_kind_mesh[key] = m
	return m


## Face data for what follows: CUSTOM0 (the face's extent), CUSTOM1 (surface, pattern, axis, w).
func _fc(st: SurfaceTool, c0: Color, c1: Color) -> void:
	st.set_custom(0, c0)
	st.set_custom(1, c1)


## A glass office tower (THE LOOKS; the Developer 2026-12-14: "maybe some sleeker glass buildings?"): the block of flats' footprint and
## height (34 x 15 x 14, the roof's floor at 14.4: the same collisions, the same landable roof and housings, ROOF_SETS), its corners
## cut back, all curtain wall (building.gdshaderinc P_GLASS: panes, bands or fins, the sky in them, a lobby), a glass screen round
## the roof and its plant in metres over it. No balconies: hardly more triangles up close than far off.
func _glass_tower(st: SurfaceTool, near: bool) -> void:
	var cx := 1.3  # (the corners' cut: about 3 m either way on a tower's usual 2.1 x 3.6 scale)
	var cz := 0.8
	var ring := [Vector2(-17.0 + cx, -7.0), Vector2(17.0 - cx, -7.0), Vector2(17.0, -7.0 + cz), Vector2(17.0, 7.0 - cz),
		Vector2(17.0 - cx, 7.0), Vector2(-17.0 + cx, 7.0), Vector2(-17.0, 7.0 - cz), Vector2(-17.0, -7.0 + cz)]
	var axis := [-1.0, -2.0, -2.0, 1.0, 1.0, 2.0, 2.0, -1.0]  # (which way u runs on each side: _fbox's f, r, b, l)
	_fbox(st, AABB(Vector3(-17.0, -1.5, -7.0), Vector3(34.0, 1.8, 14.0)), _STONE, _all4(BS.CONCRETE, 0))
	var mid := Vector3(0, 7.0, 0)
	for k in 8:
		var a: Vector2 = ring[k]
		var b: Vector2 = ring[(k + 1) % 8]
		var ax: float = axis[k]
		var ext := Color(minf(a.x, b.x), maxf(a.x, b.x), 0.3, 14.4) if absf(ax) < 1.5 else Color(minf(a.y, b.y), maxf(a.y, b.y), 0.3, 14.4)
		_fc(st, ext, Color(BS.GLASS, BP.GLASS, ax, k * 0.11))
		_quad(st, Vector3(a.x, 0.3, a.y), Vector3(b.x, 0.3, b.y), Vector3(b.x, 14.4, b.y), Vector3(a.x, 14.4, a.y), _W, mid)
	# the roof's floor, and the glass screen round it
	_fc(st, Color(-17.0, 17.0, -7.0, 7.0), Color(BS.FLAT_ROOF, 0, 5, 0.3))
	var up := Vector3(0, 10.0, 0)
	for k in range(1, 7):
		_tri(st, Vector3(ring[0].x, 14.4, ring[0].y), Vector3(ring[k].x, 14.4, ring[k].y), Vector3(ring[k + 1].x, 14.4, ring[k + 1].y), _W, up)
	_nofc(st)
	_rf(st, -1)
	for k in 8:
		var a: Vector2 = ring[k]
		var b: Vector2 = ring[(k + 1) % 8]
		_quad(st, Vector3(a.x, 14.4, a.y), Vector3(b.x, 14.4, b.y), Vector3(b.x, 15.9, b.y), Vector3(a.x, 15.9, a.y), _W * 0.8, mid)
		_quad(st, Vector3(a.x, 15.9, a.y), Vector3(b.x, 15.9, b.y), Vector3(b.x, 16.1, b.y), Vector3(a.x, 16.1, a.y), Color(0.62, 0.64, 0.65, 0.0), mid)
	var plant := {"f": [BS.STEEL, 0], "b": [BS.STEEL, 0], "r": [BS.STEEL, 0], "l": [BS.STEEL, 0], "t": [BS.FLAT_ROOF, 0]}
	var grey := Color(0.40, 0.42, 0.43, 0.0)
	var sets := [[AABB(Vector3(-2.5, 14.4, -1.0), Vector3(5.0, 2.6, 5.0))], [AABB(Vector3(-13.5, 14.4, -2.0), Vector3(4.5, 2.8, 5.0)), AABB(Vector3(8.5, 14.4, -2.0), Vector3(4.5, 2.8, 5.0))],
		[AABB(Vector3(-11.0, 14.4, -1.5), Vector3(5.0, 2.6, 5.0))], [AABB(Vector3(6.0, 14.4, -1.0), Vector3(4.0, 2.4, 4.0))]]
	for v in 4:
		for b in sets[v]:
			_rf(st, v)
			_fbox(st, b, grey, plant)
	_rf(st, 3)  # (set 3: a glass top floor over the west half)
	_fbox(st, AABB(Vector3(-16.0, 14.4, -5.0), Vector3(15.0, 2.9, 11.0)), _W, {"f": [BS.GLASS, 0], "b": [BS.GLASS, 0], "r": [BS.GLASS, 0], "l": [BS.GLASS, 0], "t": [BS.FLAT_ROOF, 0]})
	_nofc(st)
	for m in [[0, 0.0, 1.5, 15.0], [1, -11.2, 0.5, 11.0], [1, 10.8, 0.5, 8.0]]:  # masts on the plant rooms
		_rf(st, int(m[0]))
		_box(st, AABB(Vector3(float(m[1]) - 0.1, 17.0, float(m[2]) - 0.06), Vector3(0.2, float(m[3]), 0.12)), Color(0.52, 0.53, 0.54, 0.0))
	if near:
		_rf(st, 2)  # (set 2: the cleaning cradle's jib)
		_box(st, AABB(Vector3(4.0, 14.4, 1.0), Vector3(1.2, 2.2, 0.8)), Color(0.55, 0.42, 0.16, 0.0))
		_box(st, AABB(Vector3(4.4, 16.4, -5.6), Vector3(0.3, 0.3, 7.0)), Color(0.55, 0.42, 0.16, 0.0))
	_rf_end(st)


## THE ROOFS, VARIED (KIND_FLATS): the roof-furniture set the next parts belong to (v 0-3; -1 every set), as UV.x = -(v + 2) for
## the shader (building.gdshaderinc: a set not this block's folded away, every one kept in metres over the roof, y 14.4, whatever
## the block's height). _rf_end() after: the plain parts' UV.
func _rf(st: SurfaceTool, v: int) -> void:
	st.set_uv(Vector2(-float(v + 2), 0.0))


func _rf_end(st: SurfaceTool) -> void:
	st.set_uv(Vector2.ZERO)


## THE CITY'S DECOR (the Developer 2026-11-12: "add some other cheap decor that doesnt cost performance, like billboards"): the
## next parts are decor slot k, as UV.x = -(20 + k), shown on some buildings of the kind by their own variety (building.gdshaderinc
## DECOR_P): 0 a block of flats' hanging sign, 1 a shop's, kept in metres from the ground; 2 a block's rooftop billboard, in
## metres over the roof. _rf_end() after. In the kind's own mesh: no draw call of its own.
func _decor(st: SurfaceTool, k: int) -> void:
	st.set_uv(Vector2(-float(20 + k), 0.0))


## No detail on what follows (surface 0).
func _nofc(st: SurfaceTool) -> void:
	_fc(st, Color(0, 0, 0, 0), Color(0, 0, 0, 0))


## The same [surface, pattern] on all four walls.
func _all4(surf: float, pat: int) -> Dictionary:
	return {"f": [surf, pat], "b": [surf, pat], "r": [surf, pat], "l": [surf, pat]}


## A box with per-face detail: faces {"f" (-z), "b" (+z), "r" (+x), "l" (-x), "t" (top)} ->
## [surface, pattern, (CUSTOM0 override: a face laid out as part of a bigger wall)]. Faces left out
## get none. Same faces and winding as _box.
func _fbox(st: SurfaceTool, b: AABB, col: Color, faces: Dictionary) -> void:
	var p := b.position
	var s := b.size
	var e := b.end
	var v := [p, p + Vector3(s.x, 0, 0), p + Vector3(s.x, 0, s.z), p + Vector3(0, 0, s.z),
		p + Vector3(0, s.y, 0), p + Vector3(s.x, s.y, 0), p + s, p + Vector3(0, s.y, s.z)]
	var seed := fposmod(p.x * 0.731 + p.y * 1.37 + p.z * 0.513, 1.0)
	var spec := [["t", [4, 5, 6, 7], Color(p.x, e.x, p.z, e.z), 5], ["", [0, 3, 2, 1], Color(), 0],
		["f", [0, 1, 5, 4], Color(p.x, e.x, p.y, e.y), -1], ["b", [2, 3, 7, 6], Color(p.x, e.x, p.y, e.y), 1],
		["r", [1, 2, 6, 5], Color(p.z, e.z, p.y, e.y), -2], ["l", [3, 0, 4, 7], Color(p.z, e.z, p.y, e.y), 2]]
	st.set_color(col)
	for f in spec:
		var d: Array = faces.get(f[0], []) if f[0] != "" else []
		if d.is_empty():
			_nofc(st)
		else:
			_fc(st, d[2] if d.size() > 2 else f[2], Color(d[0], d[1], f[3], seed))
		var q: Array = f[1]
		for idx in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			st.add_vertex(v[idx])


## _pitched with per-face detail: the slopes `roof` (a roof surface), the gable ends `gable_s` (a wall surface).
func _fpitched(st: SurfaceTool, b: AABB, along_z: bool, col: Color, gable: Color, roof: float, gable_s: float) -> void:
	var p := b.position
	var s := b.size
	var y1 := p.y + s.y
	var ins := b.get_center() - Vector3(0, s.y, 0)
	if along_z:
		var xm := p.x + s.x * 0.5
		var r0 := Vector3(xm, y1, p.z)
		var r1 := Vector3(xm, y1, p.z + s.z)
		_fc(st, Color(p.z, p.z + s.z, xm, p.x), Color(roof, 0, 4, s.y))
		_quad(st, Vector3(p.x, p.y, p.z), r0, r1, Vector3(p.x, p.y, p.z + s.z), col, ins)
		_fc(st, Color(p.z, p.z + s.z, xm, p.x + s.x), Color(roof, 0, 4, s.y))
		_quad(st, Vector3(p.x + s.x, p.y, p.z), r0, r1, Vector3(p.x + s.x, p.y, p.z + s.z), col * 0.85, ins)
		_fc(st, Color(p.x, p.x + s.x, p.y, y1), Color(gable_s, 0, -1, 0.2))
		_tri(st, Vector3(p.x, p.y, p.z), r0, Vector3(p.x + s.x, p.y, p.z), gable, ins)
		_fc(st, Color(p.x, p.x + s.x, p.y, y1), Color(gable_s, 0, 1, 0.7))
		_tri(st, Vector3(p.x, p.y, p.z + s.z), r1, Vector3(p.x + s.x, p.y, p.z + s.z), gable, ins)
	else:
		var zm := p.z + s.z * 0.5
		var r0 := Vector3(p.x, y1, zm)
		var r1 := Vector3(p.x + s.x, y1, zm)
		_fc(st, Color(p.x, p.x + s.x, zm, p.z), Color(roof, 0, 3, s.y))
		_quad(st, Vector3(p.x, p.y, p.z), r0, r1, Vector3(p.x + s.x, p.y, p.z), col, ins)
		_fc(st, Color(p.x, p.x + s.x, zm, p.z + s.z), Color(roof, 0, 3, s.y))
		_quad(st, Vector3(p.x, p.y, p.z + s.z), r0, r1, Vector3(p.x + s.x, p.y, p.z + s.z), col * 0.85, ins)
		_fc(st, Color(p.z, p.z + s.z, p.y, y1), Color(gable_s, 0, 2, 0.4))
		_tri(st, Vector3(p.x, p.y, p.z), r0, Vector3(p.x, p.y, p.z + s.z), gable, ins)
		_fc(st, Color(p.z, p.z + s.z, p.y, y1), Color(gable_s, 0, -2, 0.9))
		_tri(st, Vector3(p.x + s.x, p.y, p.z), r1, Vector3(p.x + s.x, p.y, p.z + s.z), gable, ins)
	_nofc(st)


## A part laid per storey by the shader (balcony slabs, rails, partitions, awnings): storey k's
## floor of the wall `wall` (its pattern decides the storeys), from x0 to x1 and z0 to z1, from
## h0 to h1 m over that floor (`slope`: the top falls from h1 at z1 to h0 at z0, an awning).
## Only the front (-z) and top faces carry `surf`; the rest plain.
func _storey_box(st: SurfaceTool, k: int, x0: float, x1: float, z0: float, z1: float, h0: float, h1: float, col: Color, wall: AABB, surf: float, pat: int, slope := false) -> void:
	var c0 := Color(x0, x1, wall.position.y, wall.end.y)
	var y := wall.position.y + k * 2.9  # (where it sits in the mesh: only for the normals, the shader moves it)
	var corners := []
	for c in [[x0, z0, h0], [x1, z0, h0], [x1, z1, h0], [x0, z1, h0], [x0, z0, h1], [x1, z0, h1], [x1, z1, h1], [x0, z1, h1]]:
		corners.append([Vector3(c[0], y + c[2], c[1]), float(c[2])])
	if slope:  # the outer edge (z0) drops to just over h0
		for idx in [4, 5]:
			var pv: Vector3 = corners[idx][0]
			corners[idx] = [Vector3(pv.x, y + h0 + 0.05, pv.z), h0 + 0.05]
	var side := BS.AWNING if surf == BS.AWNING else BS.CONCRETE
	var main := 0 if slope else 2  # (which face carries `surf`: the top of an awning, else the front)
	var faces := [[4, 5, 6, 7], [0, 3, 2, 1], [0, 1, 5, 4], [2, 3, 7, 6], [1, 2, 6, 5], [3, 0, 4, 7]]
	st.set_color(col)
	st.set_uv(Vector2(0, k))
	for fi in faces.size():
		var q: Array = faces[fi]
		for idx in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			var cc: Array = corners[idx]
			_fc(st, c0, Color(surf if fi == main else side, pat, -1, cc[1]))
			st.add_vertex(cc[0])
	st.set_uv(Vector2(0, 0))


## Close-up dressing on a house: gutters along both eaves, a TV aerial on the roof, onigawara at
## the ridge's ends. hw, hd: the walls' half size; ey the eave, ry the ridge.
func _house_extras(st: SurfaceTool, hw: float, hd: float, ey: float, ry: float, rise: float) -> void:
	var gut := Color(0.33, 0.33, 0.34, 0.0)
	for zf in [-hd - 0.75, hd + 0.57]:
		_box(st, AABB(Vector3(-hw - 0.6, ey - 0.12, zf), Vector3(hw * 2.0 + 1.2, 0.14, 0.18)), gut)
	_box(st, AABB(Vector3(hw - 0.12, 0.4, -hd - 0.12), Vector3(0.1, ey - 0.45, 0.1)), gut)  # downpipe, down the corner
	for xf in [-hw - 0.75, hw + 0.45]:
		_box(st, AABB(Vector3(xf, ry - 0.05, -0.32), Vector3(0.3, 0.55, 0.64)), _R * 0.6)
	_aerial(st, Vector3(hw * 0.5, ry, 0.6), 2.4)


## A late-90s TV aerial: a mast, a boom and its elements.
func _aerial(st: SurfaceTool, at: Vector3, h: float) -> void:
	# Spend the low preset's close-up triangles on Sado's gates and
	# shop fronts instead of seven tiny boxes on every pitched roof.
	if Terrain.zone == "sado" and Game.gfx_sel.get("models","") in ["potato","low"]:
		return
	var c := Color(0.36, 0.36, 0.38, 0.0)
	_box(st, AABB(at + Vector3(-0.04, -0.3, -0.04), Vector3(0.08, h + 0.3, 0.08)), c)
	_box(st, AABB(at + Vector3(-0.03, h - 0.1, -1.0), Vector3(0.06, 0.06, 1.6)), c)
	for k in 5:
		_box(st, AABB(at + Vector3(-0.45 + k * 0.03, h - 0.12, -0.9 + k * 0.33), Vector3(0.9 - k * 0.06, 0.03, 0.03)), c)


## The far LOD: a unit box with a gable roof (instance scale = the building's size).
func _far_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1.0, 0.75, 1.0)), _W * 0.95)
	_pitched(st, AABB(Vector3(-0.52, 0.65, -0.52), Vector3(1.04, 0.35, 1.04)), false, _R, _W)
	st.generate_normals()
	return st.commit()


## The wrecks of a building kind, in the kind's nominal frame (front = -z; the debris spills to
## +z), WRECK_VARIANTS of them in one mesh: each vertex's UV.x says which (1..n), and the shader
## collapses the ones an instance doesn't use (INSTANCE_CUSTOM.a's whole part picks). Same
## vertex colour scheme as the standing buildings (alpha 1 wall, 0.5 roof, 0 fixed).
func _wreck_mesh(kind: int, only_variant := -1) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in WRECK_VARIANTS:
		if only_variant >= 0 and only_variant != v:
			continue
		st.set_uv(Vector2(v + 1, 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = kind * 101 + v * 7 + 3
		match kind:
			KIND_HOUSE1:
				_shell(st, rng, v, 5.0, 4.0, 0.4, 2.8, 0.3, true, 2.4, true)
			KIND_HOUSE2:
				_shell(st, rng, v, 5.0, 4.0, 0.4, 5.6, 0.3, true, 2.5, true)
				# The upper floor, come down at a slant.
				_panel(st, Vector3(-2.5 + v, 2.4 + 0.4 * v, -3.6), Vector3(-1.0 + v, 0.5, 2.5), 5.5, 0.25, _WOOD)
				_panel(st, Vector3(2.0, 3.2, -4.4), Vector3(2.6, 0.3, -6.2), 4.0, 0.15, _shade(_R, 0.9))  # the pent roof
			KIND_BARN:
				_shell(st, rng, v, 6.0, 10.0, 0.2, 5.8, 0.3, true, 0.0, false)
				_barn_ribs(st, rng, v)
			KIND_SHED:
				_shell(st, rng, v, 2.25, 1.75, 0.0, 2.4, 0.12, true, 0.0, false)
			KIND_KURA:
				_shell(st, rng, v, 2.75, 3.75, 0.6, 4.9, 0.5, false, 1.9, false)
			KIND_HUT:
				_shell(st, rng, v, 9.0, 3.5, 0.3, 3.0, 0.15, false, 0.0, false)
				for k in 3:  # prefab wall panels, fallen flat outward
					var x := -6.0 + k * 5.0 + rng.randf_range(-1.0, 1.0)
					var zs := -1.0 if (k + v) % 2 == 0 else 1.0
					_panel(st, Vector3(x, rng.randf_range(0.3, 0.9), zs * 3.6), Vector3(x + rng.randf_range(-0.6, 0.6), 0.1, zs * 6.4), 2.9, 0.12, _shade(_W, rng.randf_range(0.8, 0.95)))
				for x in [-8.0, -3.0, 3.0, 8.0]:
					_box(st, AABB(Vector3(x - 0.4, -1.2, -3.5), Vector3(0.8, 1.5, 7.0)), _STONE)
			KIND_FLATS, KIND_GLASS:
				_shell(st, rng, v, 17.0, 7.0, 0.3, 9.0, 0.35, false, 0.0, true)
				for k in 5:  # floor slabs come down across it
					var x := -14.0 + k * 7.0 + rng.randf_range(-1.5, 1.5)
					_panel(st, Vector3(x, 0.3 + 6.0 * rng.randf_range(0.3, 0.9), -7.0), Vector3(x + rng.randf_range(-2.0, 2.0), 0.3, 7.5 + rng.randf_range(0.0, 3.0)), 6.0, 0.3, _shade(_STONE, 1.2))
			KIND_WAREHOUSE:
				_shell(st, rng, v, 15.0, 10.0, 0.5, 6.0, 0.25, false, 1.2, true)
				for k in 4:  # roof sheets and trusses down across it
					var x := -11.0 + k * 7.0 + rng.randf_range(-1.5, 1.5)
					_strut(st, Vector3(x, 0.5 + 6.0 * rng.randf_range(0.3, 0.8), -10.0), Vector3(x + rng.randf_range(-3.0, 3.0), 0.5, 10.0 + rng.randf_range(0.0, 3.0)), 0.25, _shade(_STONE, 0.7))
			KIND_SHOP:
				_shell(st, rng, v, 5.0, 4.0, 0.15, 6.4, 0.3, false, 1.8, true)
				_panel(st, Vector3(-2.5 + v, 2.4 + 0.4 * v, -3.6), Vector3(-1.0 + v, 0.5, 2.5), 5.5, 0.25, _WOOD)
			KIND_HALL:
				_shell(st, rng, v, 17.0, 6.0, 0.3, 7.5, 0.35, false, 2.2, true)
				for k in 4:  # roof trusses down across it
					var x := -13.0 + k * 8.5 + rng.randf_range(-1.5, 1.5)
					_strut(st, Vector3(x, 0.3 + 7.5 * rng.randf_range(0.3, 0.8), -6.0), Vector3(x + rng.randf_range(-3.0, 3.0), 0.3, 6.0 + rng.randf_range(0.0, 3.0)), 0.2, _WOOD)
			KIND_SILO:
				_silo_wreck(st, rng, v)
			KIND_GREENHOUSE:
				_greenhouse_wreck(st, rng, v)
			KIND_FENCE:
				_fence_wreck(st, rng, v)
	st.generate_normals()
	return st.commit()


## A colour scaled, keeping its alpha (the part tag).
static func _shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)


## A house-like wreck on a hw x hd footprint (walls from y0, wh tall, th thick): the foundation
## and a charred floor, jagged wall stumps (one or two walls still standing high, the side walls
## dropping away toward the spill side, the back wall down), corner posts (timber), a rubble
## heap, the roof come down in panels (one propped on the standing wall), a fallen ridge beam
## and rafters, planks strewn about.
## `gable`: the roof's rise, kept as a broken gable on a standing end wall (the x ends if gable_x,
## else the front).
func _shell(st: SurfaceTool, rng: RandomNumberGenerator, v: int, hw: float, hd: float, y0: float, wh: float, th: float, timber: bool, gable: float, gable_x: bool) -> void:
	_box(st, AABB(Vector3(-hw - 0.1, -1.5, -hd - 0.1), Vector3(hw * 2.0 + 0.2, 1.45 + y0, hd * 2.0 + 0.2)), _STONE)
	_box(st, AABB(Vector3(-hw + 0.1, y0 - 0.06, -hd + 0.1), Vector3(hw * 2.0 - 0.2, 0.1, hd * 2.0 - 0.2)), Color(0.13, 0.12, 0.11, 0.0))
	var pat: Array = [[0.92, 0.55, 0.15, 0.08], [0.3, 0.9, 0.6, 0.1], [0.62, 0.12, 0.92, 0.06]][v]
	var keep: Array = []
	for k in 4:
		keep.append(clampf(float(pat[k]) * rng.randf_range(0.85, 1.08), 0.05, 0.96))
	var ix := hw - th * 0.5 - 0.12
	var iz := hd - th * 0.5 - 0.12
	var runs := [[Vector2(-ix, -iz), Vector2(ix, -iz)], [Vector2(-ix, -iz), Vector2(-ix, iz)],
		[Vector2(ix, -iz), Vector2(ix, iz)], [Vector2(-ix, iz), Vector2(ix, iz)]]
	for k in 4:
		var g := gable if (gable_x and (k == 1 or k == 2)) or (not gable_x and k == 0) else 0.0
		_wall_run(st, rng, runs[k][0], runs[k][1], y0, wh, float(keep[k]), th, k == 1 or k == 2, g)
	if timber:
		for c in [Vector2(-ix, -iz), Vector2(ix, -iz)]:
			var kk := maxf(float(keep[0]), float(keep[1 if c.x < 0.0 else 2]))
			if kk > 0.4:
				_post(st, Vector3(c.x, y0, c.y), wh * kk + rng.randf_range(0.0, 0.6), 0.2)
	var hh := 0.6 + wh * 0.3
	_heap(st, rng, Vector3(rng.randf_range(-0.2, 0.2) * hw, y0, hd * 0.25), hw * 0.85, hd * 0.85, hh, 10 + int(hw * hd / 6.0))
	# The roof, come down: one half propped on the front wall, the other slid off over the back.
	var side := -1.0 if float(keep[1]) > float(keep[2]) else 1.0
	var fy := y0 + wh * float(keep[0]) * 0.95
	_panel2(st, rng, Vector3(side * hw * 0.42, fy, -hd + 0.1), Vector3(side * hw * 0.32 + rng.randf_range(-0.4, 0.4), y0 + hh * 0.8, hd * 0.5), hw * 1.0, 0.2, _shade(_R, rng.randf_range(0.85, 1.0)))
	_panel2(st, rng, Vector3(-side * hw * 0.4, y0 + hh + 0.3, -hd * 0.05), Vector3(-side * hw * 0.55, 0.1, hd + rng.randf_range(1.0, 3.0)), hw * 0.95, 0.2, _shade(_R, 0.8))
	if v != 1:  # a third piece, on end against the high side wall
		var sx := side * (hw - 0.6)
		_panel(st, Vector3(sx, y0 + wh * 0.75, rng.randf_range(-0.3, 0.3) * hd), Vector3(sx * 0.55, 0.15, rng.randf_range(-0.2, 0.4) * hd), minf(hd * 0.9, 5.0), 0.18, _shade(_R, 0.7))
	# The ridge beam and some rafters.
	_strut(st, Vector3(-side * (hw + 0.3), y0 + wh * float(keep[0]) * 0.8 + 0.4, -hd * 0.4), Vector3(side * hw * 0.8, 0.3, hd * 0.75), 0.17, _WOOD)
	for k in 3 + v:
		var x := rng.randf_range(-hw, hw) * 0.8
		var top := Vector3(x, y0 + wh * float(keep[0]) * rng.randf_range(0.5, 0.95), -iz + 0.2)
		_strut(st, top, Vector3(x + rng.randf_range(-1.5, 1.5), 0.2, rng.randf_range(0.0, hd * 1.2)), 0.09, _shade(_WOOD, rng.randf_range(0.8, 1.2)))
	_planks(st, rng, 10 + int(hw), hw + 2.5, -hd - 1.0, hd + 4.5)


## One wall's stumps from a to b: short slabs with jagged, broken tops around keep x the wall's
## height (falling away toward b if `taper`), the odd notch, gaps in a wall that's mostly down.
func _wall_run(st: SurfaceTool, rng: RandomNumberGenerator, a: Vector2, b: Vector2, y0: float, wh: float, keep: float, th: float, taper: bool, gable := 0.0) -> void:
	var length := a.distance_to(b)
	var n := maxi(2, int(length / rng.randf_range(0.9, 1.6)))
	var prev := wh * keep * rng.randf_range(0.75, 1.1)
	for s in n:
		var u0 := float(s) / n
		var u1 := float(s + 1) / n
		var tp := lerpf(1.0, 0.35, u1) if taper and gable <= 0.0 else 1.0
		var h1 := wh * keep * tp * rng.randf_range(0.7, 1.12)
		if rng.randf() < 0.12:
			h1 *= 0.3
		h1 = clampf(h1, 0.15, wh)
		if gable > 0.0 and keep > 0.7 and u1 < 0.85:
			h1 = maxf(h1, wh * 0.95 + gable * (1.0 - absf(2.0 * u1 - 1.0)) * rng.randf_range(0.75, 1.0))  # the gable, broken off short of the far corner
		if keep < 0.2 and rng.randf() < 0.3:
			prev = h1
			continue
		_slab(st, a.lerp(b, u0), a.lerp(b, u1), y0, prev * rng.randf_range(0.8, 1.0), h1, th, _shade(_W, rng.randf_range(0.8, 1.0)))
		prev = h1


## A piece of wall from a to b (plan), th thick, from y0 up to ha at a and hb at b (a broken top).
func _slab(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, ha: float, hb: float, th: float, col: Color) -> void:
	var u := (b - a).normalized()
	var n := Vector2(-u.y, u.x) * th * 0.5
	var lo := y0 - 0.1
	var p := [Vector3(a.x + n.x, lo, a.y + n.y), Vector3(b.x + n.x, lo, b.y + n.y), Vector3(b.x - n.x, lo, b.y - n.y), Vector3(a.x - n.x, lo, a.y - n.y)]
	var q := [p[0] + Vector3(0, ha + 0.1, 0), p[1] + Vector3(0, hb + 0.1, 0), p[2] + Vector3(0, hb + 0.1, 0), p[3] + Vector3(0, ha + 0.1, 0)]
	var ins := Vector3((a.x + b.x) * 0.5, y0 + minf(ha, hb) * 0.5, (a.y + b.y) * 0.5)
	_quad(st, p[0], p[1], q[1], q[0], col, ins)
	_quad(st, p[2], p[3], q[3], q[2], col, ins)
	_quad(st, q[0], q[1], q[2], q[3], _shade(col, 0.6), ins)
	_quad(st, p[3], p[0], q[0], q[3], col, ins)
	_quad(st, p[1], p[2], q[2], q[1], col, ins)


## A roof panel broken across the middle: two sheets meeting at a crease, sagging or tented.
func _panel2(st: SurfaceTool, rng: RandomNumberGenerator, hi: Vector3, lo: Vector3, w: float, th: float, col: Color) -> void:
	var m := hi.lerp(lo, rng.randf_range(0.4, 0.6)) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.6, 0.9), 0.0)
	_panel(st, hi, m, w, th, col)
	_panel(st, m, lo, w * rng.randf_range(0.8, 1.0), th, _shade(col, 0.88))


## A broken corner post: a square timber with a splintered tip.
func _post(st: SurfaceTool, base: Vector3, h: float, r: float) -> void:
	_prism(st, base, r, r * 0.9, h, 4, _WOOD, _WOOD, false, PI * 0.25)
	var top := base + Vector3(0, h, 0)
	var fresh := Color(0.62, 0.5, 0.33, 0.0)
	_tri(st, top + Vector3(-r, 0, -r), top + Vector3(r * 0.3, 0.7, 0), top + Vector3(r, 0, r), fresh, top - Vector3(0, 1, 0))
	_tri(st, top + Vector3(r, 0, -r), top + Vector3(r * 0.3, 0.7, 0), top + Vector3(-r, 0, r), fresh * 0.85, top - Vector3(0, 1, 0))


## A flat sheet (a roof panel, a floor, a fallen wall) from its low edge `lo` to its high edge
## `hi`, w wide, th thick.
func _panel(st: SurfaceTool, hi: Vector3, lo: Vector3, w: float, th: float, col: Color) -> void:
	var along := hi - lo
	var u := along.normalized()
	var across := u.cross(Vector3.UP)
	if across.length_squared() < 0.01:
		across = u.cross(Vector3.RIGHT)
	across = across.normalized()
	var nrm := across.cross(u).normalized()
	_obox(st, (hi + lo) * 0.5, Vector3(w, th, along.length()), Basis(across, nrm, u), col)


## A rubble heap: a lumpy two-tier mound (rx x rz, h high) with chunks of wall, stone, roof and
## timber on it.
func _heap(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, rx: float, rz: float, h: float, n: int) -> void:
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	for k in 7:
		var a := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
		outer.append(c + Vector3(cos(a) * rx * rng.randf_range(0.8, 1.1), -0.1, sin(a) * rz * rng.randf_range(0.8, 1.1)))
		inner.append(c + Vector3(cos(a + 0.4) * rx * rng.randf_range(0.4, 0.6), h * rng.randf_range(0.55, 0.8), sin(a + 0.4) * rz * rng.randf_range(0.4, 0.6)))
	var apex := c + Vector3(rng.randf_range(-0.2, 0.2) * rx, h, rng.randf_range(-0.2, 0.2) * rz)
	var ins := c - Vector3(0, 2.0, 0)
	var cols := [_shade(_W, 0.55), Color(0.36, 0.35, 0.33, 0.0), _shade(_R, 0.7), _shade(_W, 0.45)]
	for k in 7:
		var j := (k + 1) % 7
		_quad(st, outer[k], outer[j], inner[j], inner[k], cols[k % 4], ins)
		_tri(st, inner[k], inner[j], apex, cols[(k + 1) % 4], ins)
	var lumps := [_shade(_W, 0.8), _STONE, _shade(_R, 0.85), _WOOD, _shade(_W, 0.6)]
	for k in n:
		var x := rng.randf_range(-1.0, 1.0)
		var z := rng.randf_range(-1.0, 1.0)
		var e := sqrt(x * x + z * z)
		var p := c + Vector3(x * rx * 0.95, h * maxf(0.0, 1.0 - e) * 0.85 + 0.05, z * rz * 0.95)
		var b := Basis(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized(), rng.randf_range(-0.7, 0.7)) * Basis(Vector3.UP, rng.randf() * TAU)
		var sz := Vector3(rng.randf_range(0.5, 1.6), rng.randf_range(0.2, 0.6), rng.randf_range(0.4, 1.2)) * clampf(rx / 4.0, 0.5, 1.5)
		_obox(st, p, sz, b, lumps[k % lumps.size()])


## Planks and boards strewn on the ground around the wreck (more toward the spill side).
func _planks(st: SurfaceTool, rng: RandomNumberGenerator, n: int, xr: float, z0: float, z1: float) -> void:
	for k in n:
		var p := Vector3(rng.randf_range(-xr, xr), 0.12, lerpf(z0, z1, sqrt(rng.randf())))
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		var col := _shade(_W, rng.randf_range(0.6, 0.9)) if k % 3 != 0 else _shade(_WOOD, rng.randf_range(0.8, 1.2))
		_obox(st, p, Vector3(0.3, 0.09, rng.randf_range(1.4, 3.6)), b, col)


## Silo wrecks (nominal r 3, 12 m body): toppled (a jagged stump, the body lying crumpled and
## kinked along +z, the cap crushed at its end), buckled (bent over halfway up, the top
## half hanging to the ground), or collapsed in on itself (a short torn stump, curved shards).
func _silo_wreck(st: SurfaceTool, rng: RandomNumberGenerator, v: int) -> void:
	_prism(st, Vector3(0, -1.0, 0), 3.2, 3.2, 1.6, 10, _STONE, _STONE, true)
	var body := _W
	match v:
		0:
			_tube(st, rng, Vector3(0, 0.0, 0), Vector3(0, 3.2, 0), 3.0, 0.05, 1.8, body)
			_tube(st, rng, Vector3(0, 2.7, 3.6), Vector3(0.7, 2.3, 8.6), 2.75, 0.18, 0.0, body)
			_tube(st, rng, Vector3(0.7, 2.3, 8.6), Vector3(-0.6, 2.6, 14.5), 2.8, 0.14, 0.0, body)
			_panel(st, Vector3(-0.6, 4.6, 15.3), Vector3(-1.2, 0.3, 17.0), 4.5, 0.15, _R)
			_panel(st, Vector3(1.5, 2.0, 16.0), Vector3(2.8, 0.2, 17.8), 2.6, 0.15, _shade(_R, 0.8))
		1:
			_tube(st, rng, Vector3(0, 0.0, 0), Vector3(0, 5.0, 0), 3.0, 0.04, 0.0, body)
			_tube(st, rng, Vector3(0, 5.0, 0), Vector3(0, 6.4, 0.9), 3.0, 0.35, 0.0, body)  # the buckle
			_tube(st, rng, Vector3(0, 6.4, 0.9), Vector3(0.4, 2.6, 8.5), 2.8, 0.12, 0.0, body)
			_panel(st, Vector3(0.6, 2.4, 9.4), Vector3(1.0, 0.2, 11.0), 4.2, 0.15, _R)
		_:
			_tube(st, rng, Vector3(0, 0.0, 0), Vector3(0, 4.5, 0), 3.0, 0.1, 3.2, body)
			for k in 9:
				var a := TAU * k / 9.0 + rng.randf_range(-0.2, 0.2)
				var out := Vector3(cos(a), 0, sin(a))
				var r := rng.randf_range(3.3, 5.5)
				_panel(st, out * r * 0.8 + Vector3(0, rng.randf_range(1.0, 3.5), 0), out * (r + 2.0) + Vector3(0, 0.1, 0), rng.randf_range(1.8, 3.0), 0.12, _shade(body, rng.randf_range(0.7, 1.0)))
			_panel(st, Vector3(0.5, 3.4, 0.3), Vector3(-0.8, 1.2, 2.0), 4.0, 0.15, _R)
	_heap(st, rng, Vector3(0, 0, 1.5), 3.8, 4.5, 1.4, 8)
	_box(st, AABB(Vector3(2.95, 0.0, -0.35), Vector3(0.25, 2.5 + v, 0.7)), Color(0.25, 0.25, 0.27, 0.0))  # the ladder's foot


## A ten-sided tube from a to b, radius r, its rings dented by `crumple`; `jag` tears the far
## end ragged (rings shortened at random).
func _tube(st: SurfaceTool, rng: RandomNumberGenerator, a: Vector3, b: Vector3, r: float, crumple: float, jag: float, col: Color) -> void:
	var axis := (b - a)
	var u := axis.normalized()
	var side := u.cross(Vector3.UP if absf(u.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(u).normalized()
	var rings := 3
	var pts: Array = []
	for i in rings + 1:
		var ring: Array[Vector3] = []
		var t := float(i) / rings
		for k in 10:
			var ang := TAU * k / 10.0
			var rr := r * (1.0 - crumple * rng.randf() * (0.3 if i == 0 else 1.0))
			var along := t
			if i == rings and jag > 0.0:
				along -= rng.randf() * jag / maxf(axis.length(), 0.1)
			ring.append(a + axis * along + (side * cos(ang) + up * sin(ang)) * rr)
		pts.append(ring)
	for i in rings:
		var r0: Array = pts[i]
		var r1: Array = pts[i + 1]
		var mid := a + axis * ((float(i) + 0.5) / rings)
		for k in 10:
			var j := (k + 1) % 10
			_quad(st, r0[k], r0[j], r1[j], r1[k], _shade(col, 0.8 + 0.2 * float((k + i) % 2)), mid)


## Greenhouse wrecks: the hoops bent and crushed (some flattened, some leaning, a few gone), the
## plastic torn, flapping in shreds between them and lying in sheets on the ground.
func _greenhouse_wreck(st: SurfaceTool, rng: RandomNumberGenerator, v: int) -> void:
	var metal := Color(0.42, 0.42, 0.42, 0.0)
	var plastic := Color(0.80, 0.84, 0.82, 0.0)
	var hoops: Array = []
	for h in 11:
		var z := -11.0 + h * 2.2
		var u := float(h) / 10.0
		var crush := 1.0
		match v:
			0:
				crush = 0.25 + 0.75 * absf(u - 0.5) * 2.0  # caved in the middle
			1:
				crush = lerpf(1.0, 0.15, u)  # flattened from the back
			_:
				crush = rng.randf_range(0.12, 0.8)
		crush = clampf(crush * rng.randf_range(0.8, 1.15), 0.1, 1.0)
		var shear := (1.0 - crush) * rng.randf_range(-1.6, 1.6)
		var pts: Array[Vector3] = []
		for i in 8:
			var a := PI * i / 7.0
			var y := sin(a) * 3.0 * crush
			var x := -cos(a) * 2.8 * (1.0 + 0.35 * (1.0 - crush)) + shear * y / 3.0
			pts.append(Vector3(x, y + 0.05, z + (1.0 - crush) * rng.randf_range(-0.6, 0.6)))
		if rng.randf() < 0.12 and h % 10 != 0:
			hoops.append([])
			continue
		hoops.append(pts)
		for i in 7:
			_strut(st, pts[i], pts[i + 1], 0.07, metal)
	for h in 10:
		var a: Array = hoops[h]
		var b: Array = hoops[h + 1]
		if a.is_empty() or b.is_empty():
			continue
		for i in 7:
			if rng.randf() < 0.32:
				var tear := rng.randf_range(0.3, 1.0)
				_quad(st, a[i], a[i + 1], (a[i + 1] as Vector3).lerp(b[i + 1], tear), b[i], _shade(plastic, rng.randf_range(0.8, 1.0)), (a[i] + b[i]) * 0.5 - Vector3(0, 1.0, 0))
	for k in 8:  # sheets torn off, lying about
		var p := Vector3(rng.randf_range(-4.5, 4.5), 0.08, rng.randf_range(-12.0, 13.0))
		_obox(st, p, Vector3(rng.randf_range(1.2, 2.8), 0.04, rng.randf_range(1.5, 3.5)), Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)), _shade(plastic, rng.randf_range(0.75, 0.95)))
	_strut(st, Vector3(-0.1, 3.0 * 0.8, -11.0), Vector3(rng.randf_range(-1.0, 1.0), 0.2, -2.0), 0.08, metal)  # the ridge bar, snapped


## Fence wrecks: posts snapped off at odd heights, some leaning, rails down on the ground or
## hanging off a post.
func _fence_wreck(st: SurfaceTool, rng: RandomNumberGenerator, v: int) -> void:
	var col := _shade(_W, 0.8)
	var xs := [-5.0, -2.5, 0.0, 2.5, 5.0]
	var standing := (v * 2 + 1) % 5
	var tops: Array[Vector3] = []
	for i in 5:
		var h := 1.4 if i == standing else rng.randf_range(0.25, 1.0)
		var lean := Basis(Vector3.RIGHT, rng.randf_range(0.0, 0.6)) * Basis(Vector3.FORWARD, rng.randf_range(-0.25, 0.25))
		var base := Vector3(xs[i], -0.3, 0.0)
		_obox(st, base + lean * Vector3(0, (h + 0.3) * 0.5, 0), Vector3(0.16, h + 0.3, 0.16), lean, col)
		var top := base + lean * Vector3(0, h + 0.3, 0)
		_tri(st, top + lean * Vector3(-0.08, 0, 0), top + lean * Vector3(0.02, 0.35, 0), top + lean * Vector3(0.08, 0, 0), Color(0.62, 0.5, 0.33, 0.0), top - Vector3(0, 0.5, 0.2))
		tops.append(top)
	for k in 3 + v % 2:  # rails on the ground
		var p := Vector3(rng.randf_range(-4.5, 4.5), 0.08, rng.randf_range(0.3, 2.2))
		_obox(st, p, Vector3(rng.randf_range(1.8, 4.5), 0.12, 0.08), Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)), _shade(col, rng.randf_range(0.9, 1.1)))
	var s := tops[standing]  # one hanging from the post still up
	_strut(st, s - Vector3(0, 0.35, 0), Vector3(s.x + (2.6 if s.x < 0.0 else -2.6), 0.05, 0.9), 0.06, col)


## Barn wrecks: the front gable frame's gambrel ribs still partly up, leaning, broken off.
func _barn_ribs(st: SurfaceTool, rng: RandomNumberGenerator, v: int) -> void:
	var prof := [Vector2(-6.0, 6.0), Vector2(-4.3, 9.3), Vector2(0.0, 11.0), Vector2(4.3, 9.3), Vector2(6.0, 6.0)]
	for z0 in [-9.6, -9.6 + 4.0 + v]:
		var tilt := rng.randf_range(0.15, 0.6)
		var stop := rng.randi_range(2, 4)
		var start := 0 if rng.randf() < 0.5 else 1
		for i in range(start, stop):
			var a: Vector2 = prof[i]
			var b: Vector2 = prof[i + 1]
			var pa := Vector3(a.x, a.y * cos(tilt), z0 + a.y * sin(tilt))
			var pb := Vector3(b.x, b.y * cos(tilt), z0 + b.y * sin(tilt))
			if i == stop - 1:
				pb = pa.lerp(pb, rng.randf_range(0.4, 0.8))
			_strut(st, pa, pb, 0.16, _WOOD)
		for x in [-6.0, 6.0]:
			_strut(st, Vector3(x, 0.2, z0), Vector3(x, 6.0 * cos(tilt), z0 + 6.0 * sin(tilt)), 0.18, _WOOD)


## An oriented box (centre, size, basis).
func _obox(st: SurfaceTool, c: Vector3, size: Vector3, b: Basis, col: Color) -> void:
	var h := size * 0.5
	var v: Array[Vector3] = []
	for k in 8:
		v.append(c + b * Vector3(h.x * (1.0 if k & 1 else -1.0), h.y * (1.0 if k & 2 else -1.0), h.z * (1.0 if k & 4 else -1.0)))
	var faces := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
	for f in faces:
		_quad(st, v[f[0]], v[f[1]], v[f[2]], v[f[3]], col, c)


# --- Geometry helpers ----------------------------------------------------------------

## A SurfaceTool for hard buildings baked into one static mesh but drawn with the building shader
## (the airfield's hangars and tower, the tanks): colours are final (alpha 0: never tinted), faces
## carry detail data (_fbox, _fpitched, _fc; _nofc for plain parts). Draw it with add_bst.
func begin_bst() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	_nofc(st)
	return st


func add_bst(st: SurfaceTool) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if _bmat == null:
		_bmat = building_material()
	mi.material_override = _bmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add(st: SurfaceTool) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## The trees' material: the atlas, nearest-filtered with a few mips, hard alpha (scissor: no
## sorting, no blending), per-vertex light like everything else; shaders/tree_classic.gdshader, the
## same look with THE GUSTS (wind_gust.gdshaderinc: the crowns lean as gusts roll by, GPU only).
## --opaque-trees for comparison (the old StandardMaterial3D, opaque and still).
func _make_tree_mat() -> void:
	var atlas := load("res://assets/trees/tree_atlas.png")
	if not "--opaque-trees" in OS.get_cmdline_user_args():
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/tree_classic.gdshader")
		sm.set_shader_parameter(&"albedo_tex", atlas)
		_tree_mat = sm
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST  # (no mips: they'd thin the hard alpha away at range)
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tree_mat = m


## UV of (u, v) in 0..1 inside atlas tile (col, row) of the 4 x 4, kept half a texel in.
static func _tile(col: int, row: int, u: float, v: float) -> Vector2:
	return Vector2((col + 0.008 + clampf(u, 0.0, 1.0) * 0.984) * 0.25, (row + 0.008 + clampf(v, 0.0, 1.0) * 0.984) * 0.25)


## One textured triangle (flipped to face away from `inside`, like _tri).
func _ttri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ca: Color, cb: Color, cc: Color, inside := Vector3.INF) -> void:
	if inside.is_finite() and (c - a).cross(b - a).dot(a - inside) < 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
		var tc := cb
		cb = cc
		cc = tc
	st.set_color(ca)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_color(cb)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_color(cc)
	st.set_uv(uc)
	st.add_vertex(c)


## A textured trunk: an n-sided frustum from a to b (radii r0, r1), the bark tile once round
## and once up it, darker at the foot.
func _trunk(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: int, row: int, lo: Color, hi: Color) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := axis.cross(side)
	var mid := (a + b) * 0.5
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := side * cos(a0) + fwd * sin(a0)
		var d1 := side * cos(a1) + fwd * sin(a1)
		var u0 := float(i) / sides
		var u1 := float(i + 1) / sides
		var p00 := a + d0 * r0
		var p10 := a + d1 * r0
		var p01 := b + d0 * r1
		var p11 := b + d1 * r1
		_ttri(st, p00, p10, p11, _tile(col, row, u0, 1.0), _tile(col, row, u1, 1.0), _tile(col, row, u1, 0.0), lo, lo, hi, mid)
		_ttri(st, p00, p11, p01, _tile(col, row, u0, 1.0), _tile(col, row, u1, 0.0), _tile(col, row, u0, 0.0), lo, hi, hi, mid)


## A tier of foliage: an n-sided cone (base ring radius r at y, apex h above), each face the
## whole foliage tile (its ragged lower edge hangs off the rim); a dark underside.
func _tier(st: SurfaceTool, c: Vector3, r: float, h: float, sides: int, col: int, row: int, top: Color, rim: Color, under: Color, phase: float) -> void:
	var apex := c + Vector3(0, h, 0)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := phase + TAU * i / sides
		ring.append(c + Vector3(cos(a) * r, 0.0, sin(a) * r))
	var ins := c + Vector3(0, h * 0.3, 0)
	for i in sides:
		var j := (i + 1) % sides
		_ttri(st, ring[i], ring[j], apex, _tile(col, row, 0.0, 1.0), _tile(col, row, 1.0, 1.0), _tile(col, row, 0.5, 0.0), rim, rim, top, ins)
	var cu := _tile(col, row, 0.5, 0.35)
	for i in range(1, sides - 1):
		_ttri(st, ring[0], ring[i], ring[i + 1], cu, _tile(col, row, 0.3, 0.3), _tile(col, row, 0.7, 0.3), under, under, under, ins + Vector3(0, 2.0 * h, 0))


## A clump of foliage: a squat n-sided double cone (ring radius r, up / down from c), the tile
## mapped radially (centre on the tips, its ragged round edge on the ring).
func _clump(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, r: float, up: float, down: float, sides: int, col: int, row: int, top: Color, bot: Color) -> void:
	var ring: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var ph := rng.randf() * TAU
	for i in sides:
		var a := ph + TAU * i / sides
		var k := rng.randf_range(0.85, 1.12)
		ring.append(c + Vector3(cos(a) * r * k, rng.randf_range(-0.25, 0.25) * up, sin(a) * r * k))
		uvs.append(_tile(col, row, 0.5 + 0.49 * cos(a), 0.5 + 0.49 * sin(a)))
	var t := c + Vector3(rng.randf_range(-0.2, 0.2) * r, up, rng.randf_range(-0.2, 0.2) * r)
	var b := c - Vector3(0, down, 0)
	var mid := _tile(col, row, 0.5, 0.5)
	var side := Color((top.r + bot.r) * 0.5, (top.g + bot.g) * 0.5, (top.b + bot.b) * 0.5)
	for i in sides:
		var j := (i + 1) % sides
		_ttri(st, ring[i], ring[j], t, uvs[i], uvs[j], mid, side, side, top, c)
		_ttri(st, ring[i], ring[j], b, uvs[i], uvs[j], mid, side, side, bot, c)


## A leaf card pair: two crossed upright quads (w wide, from y0 to y1 at p), the whole tile.
func _cards(st: SurfaceTool, p: Vector3, w: float, y0: float, y1: float, yaw: float, col: int, row: int, top: Color, bot: Color) -> void:
	for k in 2:
		var d := Vector3(cos(yaw + k * PI * 0.5), 0, sin(yaw + k * PI * 0.5)) * w * 0.5
		var a := Vector3(p.x, y0, p.z) - d
		var b := Vector3(p.x, y0, p.z) + d
		var a2 := Vector3(p.x, y1, p.z) - d
		var b2 := Vector3(p.x, y1, p.z) + d
		_ttri(st, a, b, b2, _tile(col, row, 0.0, 1.0), _tile(col, row, 1.0, 1.0), _tile(col, row, 1.0, 0.0), bot, bot, top)
		_ttri(st, a, b2, a2, _tile(col, row, 0.0, 1.0), _tile(col, row, 1.0, 0.0), _tile(col, row, 0.0, 0.0), bot, top, top)


## The mesh of a species (local: base at the origin; SPECIES_H tall). 50-80 triangles each.
func _species_mesh(sp: int) -> ArrayMesh:
	if _species.has(sp):
		return _species[sp]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + sp
	var w := Color(1, 1, 1)
	var foot := Color(0.62, 0.6, 0.58)
	match sp:
		SP_SUGI:
			_trunk(st, Vector3.ZERO, Vector3(0, 6.0, 0), 0.6, 0.4, 5, 0, 0, foot, w)
			var tiers := [[2.4, 3.8, 6.4], [5.4, 3.3, 6.0], [8.4, 2.7, 5.6], [11.2, 2.0, 5.0], [14.0, 1.3, 4.0]]
			for i in tiers.size():
				var tr: Array = tiers[i]
				var k := 0.82 + 0.06 * i
				_tier(st, Vector3(0, tr[0], 0), tr[1], tr[2], 7, 0, 1, Color(k, k, k), Color(k * 0.8, k * 0.8, k * 0.8), Color(0.5, 0.52, 0.5), i * 0.45)
		SP_PINE:
			_trunk(st, Vector3.ZERO, Vector3(0.3, 5.5, 0.1), 0.55, 0.42, 5, 1, 0, foot, w)
			_trunk(st, Vector3(0.3, 5.5, 0.1), Vector3(1.3, 11.5, -0.4), 0.42, 0.26, 5, 1, 0, w * 0.9, w)
			var pads := [[Vector3(1.3, 12.6, -0.4), 3.4], [Vector3(-1.6, 10.4, 1.0), 2.8], [Vector3(3.0, 9.6, -1.4), 2.5], [Vector3(0.2, 14.2, 0.4), 2.0]]
			for pd in pads:
				var c: Vector3 = pd[0]
				_trunk(st, Vector3(0.3 + c.x * 0.3, c.y - 2.4, 0.1 + c.z * 0.3), c - Vector3(0, 0.3, 0), 0.16, 0.1, 3, 1, 0, w, w)
				_clump(st, rng, c, float(pd[1]), 1.6, 1.0, 7, 1, 1, Color(1, 1, 0.97), Color(0.55, 0.58, 0.55))
		SP_KEYAKI:
			_trunk(st, Vector3.ZERO, Vector3(0, 3.6, 0), 0.7, 0.5, 5, 2, 0, foot, w)
			var forks := [Vector3(2.4, 7.4, 0.6), Vector3(-1.8, 7.8, 1.6), Vector3(-0.4, 8.2, -2.4)]
			for f in forks:
				_trunk(st, Vector3(0, 3.4, 0), f, 0.36, 0.18, 4, 2, 0, w * 0.9, w)
			var cl := [[Vector3(2.4, 7.6, 0.6), 3.4], [Vector3(-2.1, 7.9, 1.7), 3.3], [Vector3(-0.4, 8.0, -2.4), 3.2], [Vector3(0.3, 9.9, 0.1), 3.9], [Vector3(-0.2, 6.6, 0.2), 3.0]]
			for c in cl:
				_clump(st, rng, c[0], float(c[1]), 2.5, 1.9, 7, 2, 1, Color(1, 1, 0.96), Color(0.55, 0.6, 0.55))
		SP_GINKGO, SP_SAKURA, SP_KUSU, SP_PLANE:
			# STREET TREES, CLASSIC: the keyaki's bark and leaf tiles, tinted, in each one's own shape
			var lc: Color = {SP_GINKGO: Color(0.98, 1.0, 0.72), SP_SAKURA: Color(0.8, 0.86, 0.78), SP_KUSU: Color(0.7, 0.78, 0.66), SP_PLANE: Color(0.95, 1.0, 0.8)}[sp]
			var lb := Color(lc.r * 0.58, lc.g * 0.58, lc.b * 0.58)
			match sp:
				SP_GINKGO:
					_trunk(st, Vector3.ZERO, Vector3(0, 12.0, 0), 0.35, 0.12, 5, 2, 0, foot, w)
					for k in 5:
						var y := 4.0 + k * 1.9
						var r := 1.9 - 0.25 * absf(k - 1.5)
						_clump(st, rng, Vector3(rng.randf_range(-0.3, 0.3), y, rng.randf_range(-0.3, 0.3)), r, 1.6, 1.2, 6, 2, 1, lc, lb)
				SP_SAKURA:
					_trunk(st, Vector3.ZERO, Vector3(0, 2.2, 0), 0.5, 0.42, 5, 2, 0, foot, Color(0.75, 0.75, 0.75))
					for k in 4:
						var a := TAU * k / 4.0 + 0.4
						var f := Vector3(cos(a) * 3.0, 4.6, sin(a) * 3.0)
						_trunk(st, Vector3(0, 2.0, 0), f, 0.26, 0.12, 4, 2, 0, Color(0.7, 0.7, 0.7), Color(0.8, 0.8, 0.8))
						_clump(st, rng, f + Vector3(0, 0.6, 0), 2.6, 1.2, 0.9, 7, 2, 1, lc, lb)
					_clump(st, rng, Vector3(0, 6.0, 0), 3.0, 1.2, 1.0, 7, 2, 1, lc, lb)
				SP_KUSU:
					_trunk(st, Vector3.ZERO, Vector3(0, 3.4, 0), 0.9, 0.7, 6, 2, 0, foot, w)
					var cl := [[Vector3(2.6, 5.0, 0.8), 3.4], [Vector3(-2.4, 5.2, 1.4), 3.3], [Vector3(-0.3, 5.0, -2.6), 3.3], [Vector3(0.2, 8.4, 0.0), 4.0], [Vector3(0.0, 3.8, 0.0), 3.6]]
					for c in cl:
						_clump(st, rng, c[0], float(c[1]), 2.4, 2.0, 7, 2, 1, lc, lb)
				SP_PLANE:
					_trunk(st, Vector3.ZERO, Vector3(0, 9.0, 0), 0.5, 0.3, 5, 2, 0, foot, Color(1.1, 1.08, 0.98))
					var cl := [[Vector3(1.6, 9.0, 0.4), 2.6], [Vector3(-1.5, 9.4, 1.0), 2.5], [Vector3(-0.2, 9.2, -1.7), 2.5], [Vector3(0.2, 12.2, 0.1), 2.9]]
					for c in cl:
						_clump(st, rng, c[0], float(c[1]), 2.2, 1.6, 7, 2, 1, lc, lb)
		SP_BAMBOO:
			for i in 7:
				var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
				var out := Vector3(cos(a), 0, sin(a))
				var base := out * rng.randf_range(0.3, 1.1)
				var tall := rng.randf_range(8.5, 11.0)
				var top := base + out * rng.randf_range(1.0, 2.6) + Vector3(0, tall, 0)
				_trunk(st, base, top, 0.16, 0.1, 4, 3, 0, Color(0.8, 0.8, 0.78), w)
				_cards(st, top.lerp(base, 0.12) + out * 0.6, 3.6, top.y - 4.8, top.y + 0.6, a, 3, 1, Color(1, 1, 0.97), Color(0.7, 0.72, 0.68))
			_cards(st, Vector3(0, 0, 0), 4.0, 0.0, 3.2, 0.4, 3, 1, Color(0.95, 0.95, 0.92), Color(0.6, 0.62, 0.6))  # low leafy undergrowth
	st.generate_normals()
	var m := st.commit()
	_species[sp] = m
	return m


## UV in the trees' atlas (8 x 2 cells: the street trees in columns 4-7) of (u, v) in cell (col, row), kept a texel in.
static func _pl_uv(col: int, row: int, u: float, v: float) -> Vector2:
	return Vector2((col + clampf(u, 0.002, 0.998)) * 0.125, (row + clampf(v, 0.002, 0.998)) * 0.5)


## One painted card: the quad centre c +- r (half across) +- u (half up), atlas cell (col, row) over
## uv [u0, u1, v0, v1]; normals out from `heart` (bent up by `lift`), the species' shade; lod 0 near, 1 far.
## With a crown set (_pl_cc, _pl_cr: the near tree's crown as an ellipsoid, centre and radii) the normals
## are mostly the crown's (the whole crown lit as one rounded volume, the clump's own heart a lumpy third)
## and the shade darkens into the crown and under it (_pl_ao): the card's flat plane never shows in the light.
func _pl_quad(st: SurfaceTool, c: Vector3, r: Vector3, u: Vector3, col: int, row: int, uv: Array, heart: Vector3, lift: float, h: float, lod: float) -> void:
	var p := [c - r - u, c + r - u, c + r + u, c - r + u]
	var t := [Vector2(uv[0], uv[3]), Vector2(uv[1], uv[3]), Vector2(uv[1], uv[2]), Vector2(uv[0], uv[2])]
	var crown := _pl_cr != Vector3.ZERO
	var cn := r.cross(u).normalized() if lod < 0.5 else Vector3.ZERO  # (CUSTOM0: the card's own facing, tree_pl's edge-on thinning)
	for i in [0, 1, 2, 0, 2, 3]:
		var q: Vector3 = p[i]
		var n := ((q - heart).normalized() + Vector3(0, lift, 0)).normalized()
		var shade := _pl_shade
		if crown:
			var g := (q - _pl_cc) / _pl_cr
			var ng := (g / _pl_cr).normalized() if g.length() > 0.05 else Vector3.UP
			n = (ng * 0.68 + n * 0.32 + Vector3(0, 0.08, 0)).normalized()
			shade = _pl_shade * _pl_ao(g)
		st.set_normal(n)
		st.set_uv(_pl_uv(col, row, t[i].x, t[i].y))
		st.set_uv2(Vector2(lod, clampf(q.y / h, 0.0, 1.0)))
		st.set_color(shade)
		st.set_custom(0, Color(cn.x, cn.y, cn.z, 0.0))
		st.add_vertex(q)


## The crown's self-shadow at g (the point in crown units: 0 the centre, 1 its skin): the deep inside and
## the underside darker, the skin a touch over 1 (so the crown as seen keeps the far card's brightness).
static func _pl_ao(g: Vector3) -> float:
	var e := g.length()
	var ny := g.y / maxf(e, 0.001)
	return lerpf(0.7, 1.12, smoothstep(0.2, 1.0, e)) * lerpf(0.82, 1.0, smoothstep(-0.85, 0.25, ny))


## One leaf card in the crown: centred at c, s across, facing `out` give or take `jit` (radians of random
## tilt), turned a random way about it (`roll`), kept upright (its painted top up) when roll is small.
func _pl_leaf(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, s: float, out: Vector3, jit: float, roll: float, card: Array, aspect: float, heart: Vector3, h: float) -> void:
	var n := (out.normalized() + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * jit).normalized()
	var up := Vector3.UP - n * n.dot(Vector3.UP)
	if up.length() < 0.2:
		var v := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) + Vector3(0.01, 0, 0)
		up = v - n * n.dot(v)
	up = up.normalized().rotated(n, rng.randf_range(-roll, roll))
	var side := up.cross(n).normalized()
	_pl_quad(st, c, side * s * 0.5, up * s * 0.5 / aspect, card[0], 1, card.slice(1), heart, 0.1, h, 0.0)


## p, pulled in to `k` of the crown's skin if it's further out (no leaves floating off the crown).
static func _pl_inside(p: Vector3, cc: Vector3, cr: Vector3, k: float) -> Vector3:
	var g := (p - cc) / cr
	return cc + g * minf(1.0, k / maxf(g.length(), 0.001)) * cr


## A random point inside the unit ball, pushed out toward its skin by `skin` (0 even, 1 all on the skin).
static func _pl_ball(rng: RandomNumberGenerator, skin: float) -> Vector3:
	var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	while d.length_squared() > 1.0 or d.length_squared() < 0.01:
		d = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	return d.normalized() * lerpf(pow(rng.randf(), 0.33), 1.0, skin)


## The whole-tree card of a species: [x0, x1, y0, y1, uv rect] in the mesh's frame (the trunk's foot at
## the origin, the painted tree SPECIES_H tall).
func _pl_frame(sp: int) -> Array:
	var tt: Array = PL_TREE[sp]
	var h := float(SPECIES_H[sp])
	var hq := h / (PL_FOOT - float(tt[3]))  # (the cell's height in metres)
	var wq := hq * 0.75  # (cells are 384 x 512)
	return [(float(tt[1]) - 0.5) * wq, (float(tt[2]) - 0.5) * wq, -(1.0 - PL_FOOT) * hq, h + float(tt[3]) * hq, [float(tt[1]), float(tt[2]), 0.0, 1.0]]


func _pl_mesh(sp: int) -> ArrayMesh:
	if _pl_species.has(sp):
		return _pl_species[sp]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_SNORM)
	_pl_shade = PL_TINT[sp]
	var h := float(SPECIES_H[sp])
	var fr := _pl_frame(sp)
	var col: int = PL_TREE[sp][0]
	var x0: float = fr[0]
	var x1: float = fr[1]
	var y0: float = fr[2]
	var y1: float = fr[3]
	var uvr: Array = fr[4]
	var mid := Vector3(0, h * 0.55, 0)
	var foot := Color(0.6, 0.58, 0.56)
	# the far card (the shader turns it to the camera: x across, y up the tree): as it was, no crown
	_pl_cr = Vector3.ZERO
	var fc := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0)
	_pl_quad(st, fc, Vector3((x1 - x0) * 0.5, 0, 0), Vector3(0, (y1 - y0) * 0.5, 0), col, 0, uvr, fc - Vector3(0, 0, 1), 0.0, h, 1.0)
	var cw: Array = PL_CROWN[sp]
	var cc: Vector3 = cw[0]
	var cr: Vector3 = cw[1]
	_pl_cc = cc
	_pl_cr = cr
	# near: the whole tree crossed, cut off inside the crown (the leaf cards round it hide the cut)
	var yc := minf(h * float(cw[2]), y1)
	var cut := [uvr[0], uvr[1], (y1 - yc) / (y1 - y0), 1.0]
	var cross := 3
	if sp == SP_PINE:
		cross = 2  # (its painted trunk bends off: fewer crossed trunks)
	elif sp == SP_BAMBOO:
		cross = 4
	for i in cross:
		var a := PI * i / cross + 0.3
		var rd := Vector3(cos(a), 0, sin(a))
		var ck := rd * (x0 + x1) * 0.5 + Vector3(0, (y0 + yc) * 0.5, 0)
		_pl_quad(st, ck, rd * (x1 - x0) * 0.5, Vector3(0, (yc - y0) * 0.5, 0), col, 0, cut, mid - Vector3(0, h * 0.25, 0), 0.25, h, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + sp
	match sp:
		SP_SUGI:
			_pl_trunk(st, Vector3.ZERO, Vector3(0, h * 0.78, 0), 0.5, 0.12, 5, col, h, foot)
			# drooping tiers of cedar sprays up the cone (the painted tree crossed up to its tip), each ring of
			# cards facing out at its own tilt and depth (so they read from above and from the side), one deep
			# in by the trunk, narrowing to the top
			var nt := 8
			for ti in nt:
				var f := lerpf(0.28, 0.9, ti / float(nt - 1))
				var r := 4.0 * clampf((1.0 - f) / 0.72, 0.0, 1.0) + 0.5
				var n := 2 + int(round(r * 0.5))
				_pl_shade = PL_TINT[sp] * 1.1  # (the sprays darker than the painted tree: the near tree kept to the far card's tone)
				for i in n + (1 if r > 2.0 else 0):
					var deep := i == n
					var a := TAU * (i + rng.randf()) / n + ti * 0.7
					var out := Vector3(cos(a), 0, sin(a))
					var tip := deg_to_rad(rng.randf_range(38.0, 55.0))
					var c := out * r * (0.15 if deep else rng.randf_range(0.4, 0.68)) + Vector3(0, f * h + rng.randf_range(-0.4, 0.4), 0)
					_pl_leaf(st, rng, c, r * rng.randf_range(0.9, 1.1), out * cos(tip) + Vector3.UP * sin(tip), 0.15, 0.2, PL_SPRAY, 1.52, Vector3(0, f * h - r * 0.7, 0), h)
			_pl_shade = PL_TINT[sp]
		SP_KEYAKI:
			_pl_trunk(st, Vector3.ZERO, Vector3(0, h * 0.5, 0), 0.6, 0.3, 5, col, h, foot)
			var crown := Vector3(0, h * 0.64, 0)
			var cl := [[Vector3(2.4, 7.4, 0.6), 3.0], [Vector3(-2.1, 7.7, 1.7), 2.9], [Vector3(-0.4, 7.8, -2.4), 2.8], [Vector3(1.0, 9.4, -0.9), 2.8], [Vector3(-0.8, 9.6, 0.9), 2.7], [Vector3(0.0, 10.9, 0.0), 3.2]]
			for e in cl:
				var c: Vector3 = e[0]
				var r: float = e[1]
				var out := Vector3(c.x, 0, c.z).normalized() if Vector2(c.x, c.z).length() > 0.3 else Vector3(1, 0, 0)
				var side := Vector3(-out.z, 0, out.x)
				var heart := c.lerp(crown, 0.5)
				# each clump: leaf cards through its volume facing out of the crown, and a crown seen
				# from above tipped over it
				for k in 4:
					var p := _pl_inside(c + _pl_ball(rng, 0.45) * r * 0.62, cc, cr, 0.9)
					_pl_leaf(st, rng, p, r * rng.randf_range(0.8, 1.05), ((p - cc) / cr) * Vector3(1, 0.2, 1), 0.3, PI, PL_CLUMP, 1.04, heart, h)
				var tl := deg_to_rad(78.0 if c.y < 10.5 else 85.0)
				_pl_shade = PL_TINT[sp] * 0.84  # (the sunny crown-from-above card: calmer; down in the crown, never floating over it)
				_pl_quad(st, _pl_inside(c + Vector3(0, r * 0.1, 0), cc, cr, 0.78), side * r * 1.0, (Vector3.UP * cos(tl) - out * sin(tl)) * r * 1.0, PL_LEAF_TOP[0], 1, PL_LEAF_TOP.slice(1), heart, 0.2, h, 0.0)
				_pl_shade = PL_TINT[sp]
			for k in 5:  # the crown's dark inside (no sky through its middle)
				var p := cc + _pl_ball(rng, 0.0) * cr * 0.45
				_pl_leaf(st, rng, p, 2.6, p - cc + Vector3(0.01, 0, 0), 1.0, PI, PL_CLUMP, 1.04, cc, h)
		SP_PINE:
			_pl_trunk(st, Vector3.ZERO, Vector3(0.2, h * 0.32, 0.05), 0.5, 0.36, 5, col, h, foot)
			var pads := [[Vector3(1.6, 12.4, -0.5), 2.8], [Vector3(-1.9, 10.2, 1.1), 2.4], [Vector3(2.8, 9.4, -1.6), 2.2], [Vector3(0.3, 14.0, 0.4), 1.9], [Vector3(-2.6, 7.8, -1.0), 1.9]]
			for pd in pads:
				var c: Vector3 = pd[0]
				var r: float = pd[1]
				# each pad its own flat rounded cushion (lit and shaded as one), cards round its rim
				_pl_cc = c
				_pl_cr = Vector3(r * 1.1, r * 0.55, r * 1.1)
				var out := Vector3(c.x, 0, c.z).normalized()
				var side := Vector3(-out.z, 0, out.x)
				var tl := deg_to_rad(80.0)
				_pl_quad(st, c, side * r, (Vector3.UP * cos(tl) - out * sin(tl)) * r, PL_SUGI_TOP[0], 1, PL_SUGI_TOP.slice(1), c - Vector3(0, r * 0.8, 0), 0.3, h, 0.0)
				_pl_quad(st, c - out * r * 0.1, side * r * 1.1, Vector3(0, r * 0.36, 0), PL_SPRAY[0], 1, PL_SPRAY.slice(1), c - Vector3(0, r * 0.8, 0), 0.2, h, 0.0)
				for k in 4:
					var a := TAU * (k + rng.randf_range(0.0, 0.6)) / 4.0
					var o := Vector3(cos(a), 0, sin(a))
					var tip := deg_to_rad(rng.randf_range(8.0, 30.0))
					_pl_leaf(st, rng, c + o * r * 0.55 + Vector3(0, rng.randf_range(-0.2, 0.3) * r, 0), r * 1.05, o * cos(tip) + Vector3.UP * sin(tip), 0.2, 0.3, PL_SPRAY, 1.52, c - Vector3(0, r * 0.8, 0), h)
				var tw := deg_to_rad(rng.randf_range(70.0, 85.0))
				var a2 := rng.randf() * TAU
				_pl_leaf(st, rng, c + Vector3(0, r * 0.18, 0), r * 1.3, Vector3(cos(a2) * cos(tw), sin(tw), sin(a2) * cos(tw)), 0.1, PI, PL_SUGI_TOP, 0.9, c - Vector3(0, r * 0.8, 0), h)
		SP_GINKGO, SP_SAKURA, SP_KUSU, SP_PLANE:
			# STREET TREES: the painted tree crossed up into its crown (above), its own leaf clumps through the crown's
			# volume facing out, more on the skin than inside, a few deep in (no sky through its middle)
			var card: Array = PL_STREET_CLUMP[sp]
			var asp := (float(card[2]) - float(card[1])) / (float(card[4]) - float(card[3])) * 0.75
			if sp == SP_PLANE:
				_pl_trunk(st, Vector3.ZERO, Vector3(0, h * 0.62, 0), 0.42, 0.3, 5, col, h, foot)
			elif sp == SP_KUSU:
				_pl_trunk(st, Vector3.ZERO, Vector3(0, h * 0.4, 0), 0.8, 0.55, 6, col, h, foot)
			# as the keyaki's: clumps round the crown's skin (more up top), each a few of its leaf cards through the clump
			# facing out of the crown, and one tipped up over it (so it reads from above too: no plates edge on)
			var ncl: int = {SP_GINKGO: 9, SP_SAKURA: 9, SP_KUSU: 10, SP_PLANE: 8}[sp]
			var rcl: float = {SP_GINKGO: 2.1, SP_SAKURA: 2.6, SP_KUSU: 3.2, SP_PLANE: 2.6}[sp]
			for i in ncl:
				var g := _pl_ball(rng, 0.5)
				if sp == SP_GINKGO:
					g = Vector3(g.x * 0.75, lerpf(-0.85, 0.8, (i + 0.5) / ncl), g.z * 0.75)  # (up the column)
				elif sp == SP_SAKURA:
					g.y = absf(g.y) * 0.35  # (the umbrella: the clumps over its top and out at its rim)
				else:
					g.y = g.y * 0.8 + 0.15
				var c := cc + g * cr * 0.62
				var r := rcl * rng.randf_range(0.9, 1.1)
				var heart := c.lerp(cc, 0.5)
				for k in 3:
					var p := _pl_inside(c + _pl_ball(rng, 0.45) * r * 0.55, cc, cr, 0.92)
					_pl_leaf(st, rng, p, r * rng.randf_range(0.85, 1.05), ((p - cc) / cr) * Vector3(1, 0.3, 1) + Vector3(0, 0.1, 0), 0.3, PI, card, asp, heart, h)
				var out := Vector3(c.x - cc.x, 0, c.z - cc.z)
				out = out.normalized() if out.length() > 0.2 else Vector3(1, 0, 0)
				var side := Vector3(-out.z, 0, out.x)
				var tl := deg_to_rad(80.0)
				_pl_shade = PL_TINT[sp] * 0.9
				_pl_quad(st, _pl_inside(c, cc, cr, 0.68), side * r * 0.75 * asp, (Vector3.UP * cos(tl) - out * sin(tl)) * r * 0.75, card[0], 1, card.slice(1), heart, 0.25, h, 0.0)
				_pl_shade = PL_TINT[sp]
			for k in 4:  # the crown's dark inside
				var p := cc + _pl_ball(rng, 0.0) * cr * 0.45
				_pl_leaf(st, rng, p, rcl * 0.9, p - cc + Vector3(0.01, 0, 0), 1.0, PI, card, asp, cc, h)
		SP_BAMBOO:
			# the painted culms (four crossed cards) and their leaves: sprays round the culms' heads
			for k in 16:
				var p := cc + _pl_ball(rng, 0.55) * cr
				_pl_leaf(st, rng, p, rng.randf_range(1.8, 2.6), (p - cc) / cr + Vector3(0, 0.2, 0), 0.45, 0.4, PL_SPRAY, 1.52, cc, h)
	_pl_cr = Vector3.ZERO
	st.index()
	var m := st.commit()
	_pl_species[sp] = m
	return m


## A painted trunk: an n-sided frustum from a to b (radii r0, r1), the bark from the species' painted
## trunk (a narrow strip of the whole-tree card just above its foot), darker at the foot.
func _pl_trunk(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: int, h: float, foot: Color) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	var fwd := axis.cross(side)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := side * cos(a0) + fwd * sin(a0)
		var d1 := side * cos(a1) + fwd * sin(a1)
		var p := [a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1]
		var n := [d0, d1, d1, d0]
		var uv := [Vector2(0.485, 0.965), Vector2(0.515, 0.965), Vector2(0.515, 0.9), Vector2(0.485, 0.9)]
		var c := [foot, foot, Color(0.86, 0.84, 0.84), Color(0.86, 0.84, 0.84)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n[k])
			st.set_uv(_pl_uv(col, 0, uv[k].x, uv[k].y))
			st.set_uv2(Vector2(0.0, clampf((p[k] as Vector3).y / h, 0.0, 1.0)))
			st.set_color(c[k])
			st.set_custom(0, Color(0, 0, 0, 0))
			st.add_vertex(p[k])


## Stump (shared by every species): a short bark-textured post with a broken, jagged top in
## pale wood and a ring-cut face.
func _stump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	_trunk(st, Vector3.ZERO, Vector3(0, 1.3, 0), 0.78, 0.66, 5, 0, 0, Color(0.6, 0.58, 0.56), w)
	var tips: Array[Vector3] = []
	var tuv: Array[Vector2] = []
	for i in 5:
		var a := TAU * i / 5.0
		tips.append(Vector3(cos(a) * 0.66, 1.3, sin(a) * 0.66))
		tuv.append(_tile(0, 2, 0.5 + 0.48 * cos(a), 0.5 + 0.48 * sin(a)))
	var c := Vector3(0, 1.3, 0)
	var cuv := _tile(0, 2, 0.5, 0.5)
	for i in 5:
		var j := (i + 1) % 5
		_ttri(st, tips[i], tips[j], c, tuv[i], tuv[j], cuv, w, w, w, Vector3(0, 0, 0))
		var spike := (tips[i] + tips[j]) * 0.5 + Vector3(0, 0.35 + 0.45 * float(i % 2), 0)
		_ttri(st, tips[i], spike, tips[j], _tile(1, 2, 0.0, 1.0), _tile(1, 2, 0.5, 0.0), _tile(1, 2, 1.0, 1.0), w, w, w, Vector3(0, 0.5, 0))
	st.generate_normals()
	return st.commit()


## One triangle. With `inside` (a point inside the solid) the winding is flipped as
## needed so the face normal points away from it (per-vertex lighting needs that).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, inside := Vector3.INF) -> void:
	st.set_color(col)
	if inside.is_finite() and (c - a).cross(b - a).dot(a - inside) < 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, inside := Vector3.INF) -> void:
	_tri(st, a, b, c, col, inside)
	_tri(st, a, c, d, col, inside)


## Vertical n-sided prism / frustum / cone standing on `base`. r1 == 0 makes a cone.
func _prism(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color,
		cap_col: Color, cap: bool, phase: float = 0.0) -> void:
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for i in sides:
		var a := phase + TAU * i / sides
		var dir := Vector3(cos(a), 0, sin(a))
		lo.append(base + dir * r0)
		hi.append(base + dir * r1 + Vector3(0, h, 0))
	var mid := base + Vector3(0, h * 0.3, 0)
	for i in sides:
		var j := (i + 1) % sides
		if r1 <= 0.0:
			_tri(st, lo[i], hi[i], lo[j], col, mid)
		else:
			_quad(st, lo[i], hi[i], hi[j], lo[j], col, mid)
	if cap:
		if r1 <= 0.0:
			# Cone: close the underside instead.
			for i in range(1, sides - 1):
				_tri(st, lo[0], lo[i], lo[i + 1], cap_col, mid)
		else:
			for i in range(1, sides - 1):
				_tri(st, hi[0], hi[i + 1], hi[i], cap_col, mid)


## Gable roof over the AABB footprint; the ridge runs along z if along_z, else along x.
func _pitched(st: SurfaceTool, b: AABB, along_z: bool, col: Color, gable: Color) -> void:
	var p := b.position
	var s := b.size
	var y1 := p.y + s.y
	var ins := b.get_center() - Vector3(0, s.y, 0)
	if along_z:
		var xm := p.x + s.x * 0.5
		var r0 := Vector3(xm, y1, p.z)
		var r1 := Vector3(xm, y1, p.z + s.z)
		_quad(st, Vector3(p.x, p.y, p.z), r0, r1, Vector3(p.x, p.y, p.z + s.z), col, ins)
		_quad(st, Vector3(p.x + s.x, p.y, p.z), r0, r1, Vector3(p.x + s.x, p.y, p.z + s.z), col * 0.85, ins)
		_tri(st, Vector3(p.x, p.y, p.z), r0, Vector3(p.x + s.x, p.y, p.z), gable, ins)
		_tri(st, Vector3(p.x, p.y, p.z + s.z), r1, Vector3(p.x + s.x, p.y, p.z + s.z), gable, ins)
	else:
		var zm := p.z + s.z * 0.5
		var r0 := Vector3(p.x, y1, zm)
		var r1 := Vector3(p.x + s.x, y1, zm)
		_quad(st, Vector3(p.x, p.y, p.z), r0, r1, Vector3(p.x + s.x, p.y, p.z), col, ins)
		_quad(st, Vector3(p.x, p.y, p.z + s.z), r0, r1, Vector3(p.x + s.x, p.y, p.z + s.z), col * 0.85, ins)
		_tri(st, Vector3(p.x, p.y, p.z), r0, Vector3(p.x, p.y, p.z + s.z), gable, ins)
		_tri(st, Vector3(p.x + s.x, p.y, p.z), r1, Vector3(p.x + s.x, p.y, p.z + s.z), gable, ins)


## Sawtooth (north-light) roof: teeth repeat along the hall's long axis.
func _sawtooth(st: SurfaceTool, b: AABB, along_z: bool, col: Color, glass: Color) -> void:
	var p := b.position
	var s := b.size
	var length := s.z if along_z else s.x
	var teeth := maxi(3, int(round(length / 11.0)))
	var tw := length / teeth
	var y0 := p.y
	var y1 := p.y + s.y
	for k in teeth:
		var a0 := k * tw
		var a1 := a0 + tw
		var ins := Vector3(p.x + s.x * 0.5, y0 + s.y * 0.3, p.z + a0 + tw * 0.7) if along_z 			else Vector3(p.x + a0 + tw * 0.7, y0 + s.y * 0.3, p.z + s.z * 0.5)
		if along_z:
			var x0 := p.x
			var x1 := p.x + s.x
			# Slope rising toward +z, glazed vertical face at the high end.
			_quad(st, Vector3(x0, y0, p.z + a0), Vector3(x0, y1, p.z + a1), Vector3(x1, y1, p.z + a1), Vector3(x1, y0, p.z + a0), col, ins)
			_quad(st, Vector3(x0, y0, p.z + a1), Vector3(x0, y1, p.z + a1), Vector3(x1, y1, p.z + a1), Vector3(x1, y0, p.z + a1), glass, ins)
			_tri(st, Vector3(x0, y0, p.z + a0), Vector3(x0, y1, p.z + a1), Vector3(x0, y0, p.z + a1), col * 0.8, ins)
			_tri(st, Vector3(x1, y0, p.z + a0), Vector3(x1, y1, p.z + a1), Vector3(x1, y0, p.z + a1), col * 0.8, ins)
		else:
			var z0 := p.z
			var z1 := p.z + s.z
			_quad(st, Vector3(p.x + a0, y0, z0), Vector3(p.x + a1, y1, z0), Vector3(p.x + a1, y1, z1), Vector3(p.x + a0, y0, z1), col, ins)
			_quad(st, Vector3(p.x + a1, y0, z0), Vector3(p.x + a1, y1, z0), Vector3(p.x + a1, y1, z1), Vector3(p.x + a1, y0, z1), glass, ins)
			_tri(st, Vector3(p.x + a0, y0, z0), Vector3(p.x + a1, y1, z0), Vector3(p.x + a1, y0, z0), col * 0.8, ins)
			_tri(st, Vector3(p.x + a0, y0, z1), Vector3(p.x + a1, y1, z1), Vector3(p.x + a1, y0, z1), col * 0.8, ins)


func _box(st: SurfaceTool, b: AABB, col: Color) -> void:
	var p := b.position
	var s := b.size
	var v := [p, p + Vector3(s.x, 0, 0), p + Vector3(s.x, 0, s.z), p + Vector3(0, 0, s.z),
		p + Vector3(0, s.y, 0), p + Vector3(s.x, s.y, 0), p + s, p + Vector3(0, s.y, s.z)]
	var faces := [[4, 5, 6, 7], [0, 3, 2, 1], [0, 1, 5, 4], [2, 3, 7, 6], [1, 2, 6, 5], [3, 0, 4, 7]]
	st.set_color(col)
	for f in faces:
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.add_vertex(v[idx])
