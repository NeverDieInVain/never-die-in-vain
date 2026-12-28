class_name VoxelTunnels
extends HiveTunnels
## THE HIVE'S TUNNELS FROM VOXELS (the Developer 2026-12-10: "generate some voxel terrain type tunnel sections ... include proper
## collision, pathfinding for beta and TSFs"; docs/maps/hive_voxel.md). A tunnel map whose rock is one signed distance field
## (tools/gen_hive_voxel.py), not the trunk's kit pieces and analytic volumes. The same object to everything else as HiveTunnels
## (Terrain.interior, Props.tunnels, TunnelSwarm.space, the wing's navmesh): only the questions are answered from the voxels.
##   DRAWN: the field's surface (marching cubes), a chunk a 192 m tile, three LODs, only the tiles in sight of the camera's (the layout's
##     "pvs"), its own shader (shaders/hive_voxel.gdshader);
##   THE ROCK: the field in 8^3 bricks (a byte a voxel, 0.5 m steps): is_free, ray (sphere tracing), collide (pushed out along
##     the field's gradient), bore_r_at (a coarse grid of the bores' widths);
##   THE FLOORS: every floor of every 4 m column (levels over one another), floor_at blending the four round a point;
##   THE WAY: the layout's navmesh (the machines, TunnelNavMesh) and graph (the BETA, TunnelNav, with each point's wall
##     profile so crawlers stand on the rock as it is).
## A zone's "tunnels" block with "voxel": true builds one of these (HiveTunnels.attach).

const VOX_MAT := preload("res://shaders/hive_voxel.gdshader")
const ROCK_N := preload("res://assets/hive/tex/hive_rock_n.png")
const VOX_ALBEDO := preload("res://assets/hive/trunk/hive_trunk_kit_Image_0.jpg")
const Q := 0.5  # m a step of the stored distance
const FAR := 63.5  # m: a constant brick's distance

# the distance field
var _vo := Vector3.ZERO  # the grid's corner
var _vs := 4.0
var _inv := 0.25
var _n := Vector3i.ZERO  # voxels
var _nb := Vector3i.ZERO  # bricks
var _bidx := PackedInt32Array()  # brick -> its data (x 512), -1 all rock, -2 all open
var _bdat := PackedByteArray()  # 128 + the distance in Q steps
# the bores' widths (bore_r_at)
var _scell := 16.0
var _sn := Vector3i.ZERO
var _size := PackedByteArray()  # m / 2
# the floors
var _fo := Vector2.ZERO
var _fcs := 4.0
var _fnx := 0
var _fnz := 0
var _fidx := PackedInt32Array()
var _fy := PackedFloat32Array()
var stats := {}
## The same questions answered in C++ (native/swarm/src/vox_field.h: a tenth of the time and less), or null: no dll, or --voxel-gd.
## The GDScript below stays what it mirrors; --voxel-parity asks both.
var nat = null
# the sections (what's drawn): the tiles
var _tile := 192.0
var _tlo := Vector3.ZERO
var _tile_sec := {}  # Vector3i -> section


func _build(tv: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var path := String(tv.get("layout", "res://data/zones/hive_voxel_layout.json"))
	var parsed = Mods.read_json(path)
	if not parsed is Dictionary:
		push_error("VoxelTunnels: no layout at %s (run tools/gen_hive_voxel.py)" % path)
		return
	layout = parsed
	_make_sections()
	var vx: Dictionary = layout["voxel"]
	var look: Dictionary = layout.get("look", {})
	_fog = float(look.get("fog", FOG_DENSITY))
	_ambient = float(look.get("ambient", 0.42))
	_load_sdf(String(vx["sdf"]))
	_load_floors(String(vx["floors"]))
	_bind_native()
	var t1 := Time.get_ticks_usec()
	_tile = float(vx["tile"])
	_tlo = _v(vx["lo"])
	var tiles: Array = vx["tiles"]
	for i in tiles.size():
		_tile_sec[Vector3i(int(tiles[i][0]), int(tiles[i][1]), int(tiles[i][2]))] = i
	var tris := _load_mesh(String(vx["mesh"]), look["lod_end"])
	var t2 := Time.get_ticks_usec()
	_load_hard()
	_build_props()  # (the navmesh; the sealers, the turrets, the pustules, the Superior: HiveTunnels')
	if "--tunnel-gates-open" in OS.get_cmdline_user_args():  # (tests and benchmarks: every sealer open from the start)
		(func():
			for gi in _gates.size():
				_gate_open(gi)).call_deferred()
	for li in layout.get("lights", []):
		var ol := OmniLight3D.new()
		ol.position = _v(li["p"])
		var k := float(li.get("k", 0.5))
		ol.light_color = Color(0.52, 0.68, 0.56)
		ol.light_energy = 0.25 + 0.45 * k
		ol.omni_range = float(li["range"])
		ol.omni_attenuation = 1.3
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 1400.0
		ol.distance_fade_length = 300.0
		section_node(li, true).add_child(ol)
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(0.92, 0.94, 1.0)
	_lamp.light_energy = float(look.get("lamp_energy", 21.0))
	_lamp.spot_range = float(look.get("lamp_range", 380.0))
	_lamp.spot_angle = float(look.get("lamp_angle", 36.0))
	_lamp.spot_attenuation = 0.75
	_lamp.shadow_enabled = false
	add_child(_lamp)
	_fill = OmniLight3D.new()
	_fill.light_color = Color(0.85, 0.88, 0.95)
	_fill.light_energy = float(look.get("fill_energy", 2.0))
	_fill.omni_range = float(look.get("fill_range", 90.0))
	_fill.omni_attenuation = 1.4
	add_child(_fill)
	var bad := 0
	for nm in Terrain.zone_data.get("waypoints", {}):
		var wp: Dictionary = Terrain.zone_data["waypoints"][nm]
		if not wp.has("y"):
			continue
		var fy := floor_at(Vector3(float(wp["x"]), float(wp["y"]) + 2.0, float(wp["z"])))
		if absf(fy - float(wp["y"])) > 2.5:
			bad += 1
			push_warning("VoxelTunnels: point %s is %.1f m off its floor (%.1f, the layout says %.1f)" % [nm, fy - float(wp["y"]), fy, float(wp["y"])])
	stats = {"tris_lod0": tris, "bricks": _bdat.size() / 512, "floors": _fy.size(), "points_off_floor": bad,
		"load_ms": (t1 - t0) / 1000.0, "mesh_ms": (t2 - t1) / 1000.0}
	built = stats
	LogBatch.out("VOXEL TUNNELS: %d tris near, %d bricks of rock (%.1f MB), %d floors, points off their floors %d; field %.0f ms, mesh %.0f ms, all %.0f ms" % [
		tris, stats["bricks"], _bdat.size() / 1.0e6, _fy.size(), bad, stats["load_ms"], stats["mesh_ms"], (Time.get_ticks_usec() - t0) / 1000.0])
	if "--voxel-test" in OS.get_cmdline_user_args():
		_vt_on = true


## What's hard that isn't in the field: the sealers (a wall across a way till it's shot open, "caps"), by the tiles they're in; the
## turrets' and the pustules' bodies ("solids", each its prop's, gone with it).
var _tile_caps := {}  # Vector3i (a tile) -> its caps

func _load_hard() -> void:
	for cp in layout.get("caps", []):
		var c := {"p": _v(cp["p"]), "n": _v(cp["n"]).normalized(), "r": float(cp["r"]), "machines": false, "gate": int(cp.get("gate", -1))}
		_caps.append(c)
		var r: float = c["r"] * 1.1 + 40.0
		var lo := Vector3i((((c["p"] as Vector3) - Vector3.ONE * r - _tlo) / _tile).floor())
		var hi := Vector3i((((c["p"] as Vector3) + Vector3.ONE * r - _tlo) / _tile).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var k := Vector3i(x, y, z)
					if not _tile_caps.has(k):
						_tile_caps[k] = []
					_tile_caps[k].append(c)
	for s in layout.get("solids", []):
		var so := {"c": Vector2(float(s["c"][0]), float(s["c"][1])), "r": float(s["r"]), "y0": float(s["y0"]), "y1": float(s["y1"]), "prop": int(s.get("prop", -1))}
		_solids.append(so)
		var sc: Vector2 = so["c"]
		var reach := float(so["r"]) + SOLID_REACH
		for gz in range(floori((sc.y - reach) / SOLID_CELL), floori((sc.y + reach) / SOLID_CELL) + 1):
			for gx in range(floori((sc.x - reach) / SOLID_CELL), floori((sc.x + reach) / SOLID_CELL) + 1):
				var skey := Vector2i(gx, gz)
				if not _solid_grid.has(skey):
					_solid_grid[skey] = []
				_solid_grid[skey].append(so)


func _caps_at(p: Vector3) -> Array:
	return _tile_caps.get(Vector3i(((p - _tlo) / _tile).floor()), NO_SOLIDS)


func _gate_open(gi: int) -> void:
	super(gi)
	for k in _tile_caps.keys():
		_tile_caps[k] = (_tile_caps[k] as Array).filter(func(c): return int(c["gate"]) != gi)


## A sealer still shut within r of p: its index, or -1.
func shut_gate_near(p: Vector3, r: float) -> int:
	for c in _caps:
		if (c["p"] as Vector3).distance_squared_to(p) < r * r:
			return int(c["gate"])
	return -1


func prop_gone(i: int) -> void:
	for s in _solids:
		if int(s["prop"]) != i:
			continue
		# (its own cells only: the whole level's grid gone through was 20 ms in one tick)
		var sc: Vector2 = s["c"]
		var reach := float(s["r"]) + SOLID_REACH
		for gz in range(floori((sc.y - reach) / SOLID_CELL), floori((sc.y + reach) / SOLID_CELL) + 1):
			for gx in range(floori((sc.x - reach) / SOLID_CELL), floori((sc.x + reach) / SOLID_CELL) + 1):
				var k := Vector2i(gx, gz)
				if _solid_grid.has(k):
					_solid_grid[k] = (_solid_grid[k] as Array).filter(func(q): return int(q["prop"]) != i)
	_solids = _solids.filter(func(s): return int(s["prop"]) != i)


# --- loading -----------------------------------------------------------------------------------------------------------

## A packed file (tools/hive_slim.py pack): its magic, its length unpacked, then zstd ("h...") or zlib ("H...": the older ones). A
## reader over it unpacked.
func _unpack(path: String, magic: String) -> StreamPeerBuffer:
	var f := FileAccess.open(path, FileAccess.READ)
	var got := f.get_buffer(4).get_string_from_ascii() if f != null else ""
	if got.to_upper() != magic:
		push_error("VoxelTunnels: no %s at %s (run tools/gen_hive_voxel.py)" % [magic, path])
		return null
	var n := f.get_32()
	var sp := StreamPeerBuffer.new()
	sp.data_array = f.get_buffer(f.get_length() - 8).decompress(n, FileAccess.COMPRESSION_ZSTD if got.begins_with("h") else FileAccess.COMPRESSION_DEFLATE)
	return sp


func _take(sp: StreamPeerBuffer, n: int) -> PackedByteArray:
	return sp.get_data(n)[1]


func _load_sdf(path: String) -> void:
	var f := _unpack(path, "HVS2")
	if f == null:
		return
	_vo = Vector3(f.get_float(), f.get_float(), f.get_float())
	_vs = f.get_float()
	_inv = 1.0 / _vs
	var b := f.get_u32()
	assert(b == 8)
	_nb = Vector3i(f.get_u32(), f.get_u32(), f.get_u32())
	_n = _nb * 8
	_scell = f.get_float()
	_sn = Vector3i(f.get_u32(), f.get_u32(), f.get_u32())
	var nd := f.get_u32()
	_bidx = _take(f, _nb.x * _nb.y * _nb.z * 4).to_int32_array()
	_size = _take(f, _sn.x * _sn.y * _sn.z)
	_bdat = _take(f, nd * 512)


func _load_floors(path: String) -> void:
	var f := _unpack(path, "HVF2")
	if f == null:
		return
	_fo = Vector2(f.get_float(), f.get_float())
	_fcs = f.get_float()
	_fnx = f.get_u32()
	_fnz = f.get_u32()
	var n := f.get_u32()
	_fidx = _take(f, (_fnx * _fnz + 1) * 4).to_int32_array()
	_fy = _take(f, n * 4).to_float32_array()


## The rock's shader: the whole of it, or on POTATO's and LOW's MODEL DETAIL the plain one (LITE: the same colours and lines, no second
## tiling, no layers in the bone, no cut grain: under half the texture reads).
var _rock_mat: ShaderMaterial = null
static var _lite: Shader = null

func _rock_shader() -> void:
	if _rock_mat == null:
		return
	if not String(Game.gfx_sel.get("models", "")) in ["potato", "low"]:
		_rock_mat.shader = VOX_MAT
		return
	if _lite == null:
		_lite = Shader.new()
		_lite.code = VOX_MAT.code.replace("shader_type spatial;", "shader_type spatial;\n#define LITE")
	_rock_mat.shader = _lite


## The chunks (tools/gen_hive_voxel.py write_mesh), one a section a LOD: each its own node at its middle under its section's (so it's
## drawn only when it's in sight: HiveTunnels._sections_tick), its visibility range measured from there, a LOD taking over where the
## one before ends (lod_end). The tris drawn near, all told.
func _load_mesh(path: String, lod_end: Array) -> int:
	var f := _unpack(path, "HVM2")
	if f == null:
		return 0
	var mat := ShaderMaterial.new()
	_rock_mat = mat
	_rock_shader()
	if not Game.quality_changed.is_connected(_rock_shader):
		Game.quality_changed.connect(_rock_shader)
	mat.set_shader_parameter(&"albedo_tex", VOX_ALBEDO)
	mat.set_shader_parameter(&"rock_n", ROCK_N)
	var n := f.get_u32()
	var tris := 0
	var fmt := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	for i in n:
		var c := Vector3(f.get_float(), f.get_float(), f.get_float())
		f.get_float()  # (its radius)
		var lod := f.get_u32()
		var sec := f.get_u32()
		var nv := f.get_u32()
		var ni := f.get_u32()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _take(f, nv * 12).to_vector3_array()
		arr[Mesh.ARRAY_NORMAL] = _take(f, nv * 12).to_vector3_array()
		arr[Mesh.ARRAY_CUSTOM0] = _take(f, nv * 4)
		arr[Mesh.ARRAY_INDEX] = _take(f, ni * 4).to_int32_array()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat
		mi.position = c
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = 0.0 if lod == 0 else float(lod_end[lod - 1])
		mi.visibility_range_end = float(lod_end[lod])
		if "--voxel-nodraw" in OS.get_cmdline_user_args():  # (a benchmark's: all but the rock)
			mi.free()
			continue
		section_node({"sec": sec}).add_child(mi)
		if lod == 0:
			tris += ni / 3
	return tris


## The defences and the sealers: rock where they meet the rock (shaders/hive_machine.gdshader rock_at).
func _machine_surfaces(me: Mesh) -> void:
	super(me)
	var nm := me.resource_name
	var at := 1 if nm.contains("turret") or nm.contains("pustules") else (2 if nm.contains("sealer") else 0)
	for si in me.get_surface_count():
		var m := me.surface_get_material(si) as ShaderMaterial
		if m != null and at > 0:
			m.set_shader_parameter(&"rock_at", at)
			m.set_shader_parameter(&"rock_tex", VOX_ALBEDO)
			m.set_shader_parameter(&"rock_n", ROCK_N)


## The section (one a tile with any open in it) a world point's in; -1 in the rock. (HiveTunnels' works it out from the kit's volumes.)
func section_at(p: Vector3) -> int:
	return _tile_sec.get(Vector3i(((p - _tlo) / _tile).floor()), -1)


# --- the field ---------------------------------------------------------------------------------------------------------

func _bind_native() -> void:
	nat = null
	if "--voxel-gd" in OS.get_cmdline_user_args() or not ClassDB.class_exists("VoxField"):
		return
	var v = ClassDB.instantiate("VoxField")
	if v != null and v.bind_field(_vo, _vs, _nb, _bidx, _bdat) and v.bind_floors(_fo, _fcs, _fnx, _fnz, _fidx, _fy, STEP):
		nat = v


## One voxel's stored distance (m): out of the grid, rock.
func _raw(ix: int, iy: int, iz: int) -> float:
	if ix < 0 or iy < 0 or iz < 0 or ix >= _n.x or iy >= _n.y or iz >= _n.z:
		return -FAR
	var b := _bidx[((ix >> 3) * _nb.y + (iy >> 3)) * _nb.z + (iz >> 3)]
	if b < 0:
		return -FAR if b == -1 else FAR
	return (_bdat[(b << 9) | ((ix & 7) << 6) | ((iy & 7) << 3) | (iz & 7)] - 128) * Q


## The distance from p (world) to the rock: + in the open, - in the rock (trilinear between voxels).
func sdf(p: Vector3) -> float:
	if nat != null:
		return nat.sdf(p)
	var fx := (p.x - _vo.x) * _inv - 0.5
	var fy := (p.y - _vo.y) * _inv - 0.5
	var fz := (p.z - _vo.z) * _inv - 0.5
	var ix := floori(fx)
	var iy := floori(fy)
	var iz := floori(fz)
	var tx := fx - ix
	var ty := fy - iy
	var tz := fz - iz
	# (the fast way, most asks: all eight corners in one brick)
	if (ix & 7) < 7 and (iy & 7) < 7 and (iz & 7) < 7 and ix >= 0 and iy >= 0 and iz >= 0 and ix < _n.x - 1 and iy < _n.y - 1 and iz < _n.z - 1:
		var b := _bidx[((ix >> 3) * _nb.y + (iy >> 3)) * _nb.z + (iz >> 3)]
		if b < 0:
			return -FAR if b == -1 else FAR
		var o := (b << 9) | ((ix & 7) << 6) | ((iy & 7) << 3) | (iz & 7)
		var c00 := lerpf(_bdat[o], _bdat[o + 1], tz)
		var c01 := lerpf(_bdat[o + 8], _bdat[o + 9], tz)
		var c10 := lerpf(_bdat[o + 64], _bdat[o + 65], tz)
		var c11 := lerpf(_bdat[o + 72], _bdat[o + 73], tz)
		return (lerpf(lerpf(c00, c01, ty), lerpf(c10, c11, ty), tx) - 128.0) * Q
	var a00 := lerpf(_raw(ix, iy, iz), _raw(ix, iy, iz + 1), tz)
	var a01 := lerpf(_raw(ix, iy + 1, iz), _raw(ix, iy + 1, iz + 1), tz)
	var a10 := lerpf(_raw(ix + 1, iy, iz), _raw(ix + 1, iy, iz + 1), tz)
	var a11 := lerpf(_raw(ix + 1, iy + 1, iz), _raw(ix + 1, iy + 1, iz + 1), tz)
	return lerpf(lerpf(a00, a01, ty), lerpf(a10, a11, ty), tx)


## The way out of the rock at p (the field's gradient, unit).
func sdf_normal(p: Vector3, h := 2.0) -> Vector3:
	if nat != null:
		return nat.normal(p, h)
	var g := Vector3(sdf(p + Vector3(h, 0, 0)) - sdf(p - Vector3(h, 0, 0)), sdf(p + Vector3(0, h, 0)) - sdf(p - Vector3(0, h, 0)),
		sdf(p + Vector3(0, 0, h)) - sdf(p - Vector3(0, 0, h)))
	return g.normalized() if g.length_squared() > 1e-8 else Vector3.UP


# --- what HiveTunnels answers, from the voxels -------------------------------------------------------------------------

## The floor under p (the feet): each of the four columns round it gives its highest floor no more than STEP over p (else its
## lowest); those within 6 m of the nearest column's are blended. Off every floor: the heightmap's bed.
func floor_at(p: Vector3) -> float:
	if nat != null:
		var nf: float = nat.floor_at(p)
		return nf if nf < INF else Terrain.height(p.x, p.z)
	var fx := (p.x - _fo.x) / _fcs - 0.5
	var fz := (p.z - _fo.y) / _fcs - 0.5
	var ix := floori(fx)
	var iz := floori(fz)
	var tx := fx - ix
	var tz := fz - iz
	var lim := p.y + STEP
	var ys := [INF, INF, INF, INF]
	var ws := [(1.0 - tx) * (1.0 - tz), (1.0 - tx) * tz, tx * (1.0 - tz), tx * tz]
	var ref := -1
	var refw := -1.0
	for k in 4:
		var cx := ix + (k >> 1)
		var cz := iz + (k & 1)
		if cx < 0 or cz < 0 or cx >= _fnx or cz >= _fnz:
			continue
		var c := cx * _fnz + cz
		var best := -INF
		var lowest := INF
		for j in range(_fidx[c], _fidx[c + 1]):
			var y := _fy[j]
			lowest = minf(lowest, y)
			if y <= lim and y > best:
				best = y
		var got := best if best > -INF else lowest
		if got < INF:
			ys[k] = got
			if float(ws[k]) > refw:
				refw = ws[k]
				ref = k
	if ref < 0:
		return Terrain.height(p.x, p.z)
	var ry: float = ys[ref]
	var sw := 0.0
	var sy := 0.0
	for k in 4:
		var y: float = ys[k]
		if y < INF and absf(y - ry) < 6.0:
			sw += float(ws[k])
			sy += float(ws[k]) * y
	return sy / sw if sw > 0.0 else ry


func floor_near(p: Vector3, tol: float) -> bool:
	var cx := floori((p.x - _fo.x) / _fcs)
	var cz := floori((p.z - _fo.y) / _fcs)
	if cx < 0 or cz < 0 or cx >= _fnx or cz >= _fnz:
		return false
	var c := cx * _fnz + cz
	for j in range(_fidx[c], _fidx[c + 1]):
		if absf(_fy[j] - p.y) < tol:
			return true
	return false


func is_free(p: Vector3) -> bool:
	if sdf(p) <= 0.0:
		return false
	for cp in _caps_at(p):
		var rel: Vector3 = p - (cp["p"] as Vector3)
		if absf(rel.dot(cp["n"])) < CAP_T and rel.length() < float(cp["r"]):
			return false
	return true


const CAP_T := 9.0  # m: half a sealer's thickness (from its face)


func has_solids() -> bool:
	return false  # (the pillars and the walls' bulges are in the field and the graph's wall profiles: nothing separate)


## A body this wide at p with the rock within its reach (its middle a little over p): the BETA's check for open floor.
func in_column(p: Vector3, radius: float) -> bool:
	if nat != null:
		return nat.in_column(p, radius)
	return sdf(p + Vector3(0, radius + 2.0, 0)) < radius


func out_of_column(p: Vector3, radius: float) -> Vector3:
	if nat != null:
		return nat.out_of_column(p, radius)
	for _k in 6:
		var q := p + Vector3(0, radius + 2.0, 0)
		var d := sdf(q)
		if d >= radius:
			return p
		var n := sdf_normal(q)
		var h := Vector2(n.x, n.z)
		h = h.normalized() if h.length_squared() > 1e-4 else Vector2.RIGHT
		p += Vector3(h.x, 0, h.y) * (radius - d + 0.1)
	return p


## The first rock (or shut sealer) on a round's step from a to b, or INF; a real round's hit goes to the sealer, or the turret or pustule on its way.
func ray(a: Vector3, b: Vector3, real_round := false) -> Vector3:
	var hit := _ray_rock(a, b)
	var hit_cp = null
	if not _caps.is_empty():
		var caps := _caps_at(a)
		if a.distance_squared_to(b) > 1600.0:
			caps = _caps  # (a long look: all of them)
		elif caps.is_empty():
			caps = _caps_at(b)
		for cp in caps:
			var cc: Vector3 = cp["p"]
			var cn: Vector3 = cp["n"]
			var da := (a - cc).dot(cn)
			var db := (b - cc).dot(cn)
			if da * db > 0.0:
				continue
			var q := a.lerp(b, da / (da - db)) if absf(da - db) > 1e-6 else a
			if (q - cc).length() < float(cp["r"]) and (not hit.is_finite() or a.distance_squared_to(q) < a.distance_squared_to(hit)):
				hit = q
				hit_cp = cp
	if real_round:
		if hit_cp != null:
			_gate_hit(hit_cp)
		if defences != null:
			defences.round_along(a, hit if hit.is_finite() else b)
	return hit


## ... the rock alone: sphere tracing through the field (a step as long as the distance to
## the nearest rock), then halving to the surface.
func _ray_rock(a: Vector3, b: Vector3) -> Vector3:
	if nat != null:
		return nat.ray(a, b)
	var dv := b - a
	var L := dv.length()
	if L < 1e-4:
		return Vector3.INF
	dv /= L
	var t := 0.0
	var prev := 0.0
	for _i in 64:
		var d := sdf(a + dv * t)
		if d < 0.0:
			if t == 0.0:
				return a
			var lo_t := prev
			var hi_t := t
			for _k in 6:
				var m := 0.5 * (lo_t + hi_t)
				if sdf(a + dv * m) < 0.0:
					hi_t = m
				else:
					lo_t = m
			return a + dv * hi_t
		if t >= L:
			return Vector3.INF
		prev = t
		t = minf(t + maxf(d, 0.75), L)
	return Vector3.INF


## How wide the bore round p is (m): the widest of the tunnels, caverns and shafts carved there; INF out of them.
func bore_r_at(p: Vector3) -> float:
	var cx := floori((p.x - _vo.x) / _scell)
	var cy := floori((p.y - _vo.y) / _scell)
	var cz := floori((p.z - _vo.z) / _scell)
	if cx < 0 or cy < 0 or cz < 0 or cx >= _sn.x or cy >= _sn.y or cz >= _sn.z:
		return INF
	var v := _size[(cx * _sn.y + cy) * _sn.z + cz]
	return INF if v == 0 else v * 2.0


## Props.collide's share: a machine with its feet at p, this wide and tall, kept off the rock (not the floor: floor_at holds
## the feet up). The push to apply, or zero.
func collide(p: Vector3, radius: float, height: float) -> Vector3:
	var worst := Vector3.ZERO
	var worst_n := 0.0
	if nat != null:
		worst = nat.push(p, radius, height)
		worst_n = worst.length()
	for h in ([radius + 2.0, height * 0.55, height - radius * 0.5] if nat == null else []):
		var q := p + Vector3(0, h, 0)
		var d := sdf(q)
		if d >= radius or d < -40.0:
			continue  # (clear; or deep in the rock: nowhere near the tunnels, leave it be)
		var need := radius - d
		if need > worst_n:
			worst_n = need
			worst = sdf_normal(q) * need
	for cp in _caps_at(p):  # (a shut sealer: off whichever face it's at)
		var cn: Vector3 = cp["n"]
		var rel: Vector3 = p + Vector3(0, height * 0.5, 0) - (cp["p"] as Vector3)
		var along := rel.dot(cn)
		if absf(along) >= radius + CAP_T or (rel - cn * along).length() > float(cp["r"]):
			continue
		var need := radius + CAP_T - absf(along)
		if need > worst_n:
			worst_n = need
			worst = cn * (need if along >= 0.0 else -need)
	for s in _solids_near(p.x, p.z):
		if p.y + height < float(s["y0"]) or p.y > float(s["y1"]):
			continue
		var d2 := Vector2(p.x, p.z) - (s["c"] as Vector2)
		var need := float(s["r"]) + radius - d2.length()
		if need > worst_n and d2.length() > 0.01:
			worst_n = need
			worst = Vector3(d2.x, 0.0, d2.y).normalized() * need
	return worst


func check() -> void:
	pass  # (the trunk's walk along its volumes: here --voxel-test instead)


## (--tunnel-swarm-check) every 5 s: where the BETA are. Each one's body (its feet plus half its height along the surface's
## normal it stands on: a crawler on the crown hangs down) must be in the open; one on a floor must be on it, not under it;
## those on the walls and the crown counted.
func _swarm_check(dt: float) -> void:
	_sc_t += dt
	if _sc_t < 5.0:
		return
	_sc_t = 0.0
	_sc_n += 1
	var sw = TunnelSwarm.live
	if sw == null or Game.player == null:
		return
	var nav: TunnelNav = sw.nav
	var active := 0
	var inside := 0
	var under := 0
	var coming := 0  # (of those inside: on their way out of a burrow)
	var walls := 0
	var crown := 0
	var worst := 0.0
	var worst_s := ""
	var near := INF
	for i in nav.n_agents:
		if nav.a_mode[i] == TunnelNav.M_OFF or nav.a_mode[i] == TunnelNav.M_DEAD:
			continue
		active += 1
		var p := nav.a_pos[i]
		var up := nav.a_up[i]
		near = minf(near, p.distance_to(Game.player.pos))
		var d := sdf(p + up * 3.0)
		if d < 0.0:
			inside += 1
			if nav.a_em[i] > 0.0:
				coming += 1
			if d < worst:
				worst = d
				worst_s = " [%s %d mode %d edge %d at %s up %s th %.2f]" % [sw.kind[i], i, nav.a_mode[i], nav.a_e[i], str(p.round()), str(up.snapped(Vector3(0.01, 0.01, 0.01))), nav.a_th[i]]
		if up.y > 0.9:
			if p.y < floor_at(p + Vector3(0, 3, 0)) - 2.0:
				under += 1
		elif up.y < -0.5:
			crown += 1
		else:
			walls += 1
	LogBatch.out("SWARM CHECK %d s: %d active (%d on the walls, %d on the crown), nearest %.0f m; %d in the rock (worst %.1f m%s; %d of them coming out of a burrow), %d under a floor" % [
		_sc_n * 5, active, walls, crown, near, inside, -worst, worst_s, coming, under])


func _watch_tick(_dt: float) -> void:
	pass


# --- the test (--voxel-test; debug scene hive_voxel): VOXEL TEST PASS / FAIL ---------------------------------------------
var _vt_on := false
var _vt_t := 0.0


func _process(dt: float) -> void:
	super(dt)
	if _vt_on:
		if _vt_t == 0.0:
			for gi in _gates.size():  # (the sealers are meant to be in the way; now, so the navmesh has them open by the test)
				if float(_gates[gi]["hp"]) > 0.0:
					_gate_open(gi)
		_vt_t += dt
		if _vt_t > 1.0:
			_vt_on = false
			voxel_test()


## Every named point on a floor; a path over the navmesh between every pair of them; a machine stood on every navmesh vertex
## not pushed by the rock; every BETA graph point's axis in the open, its floor point on a floor; rounds stopped by the rock
## and not by the open; and the costs of the questions.
func voxel_test() -> void:
	var fails: Array = []
	var wps: Dictionary = Terrain.zone_data.get("waypoints", {})
	var names := wps.keys()
	for nm in names:
		var wp: Dictionary = wps[nm]
		var p := Vector3(float(wp["x"]), float(wp["y"]), float(wp["z"]))
		var fy := floor_at(p + Vector3(0, 2, 0))
		if absf(fy - p.y) > 2.5:
			fails.append("point %s off its floor by %.1f" % [nm, fy - p.y])
		if collide(p, 6.0, 18.0).length() > 0.5:
			fails.append("point %s in the rock (push %.1f)" % [nm, collide(p, 6.0, 18.0).length()])
	var paths := 0
	var longest := 0.0
	for i in names.size():
		for j in range(i + 1, names.size()):
			var a: Dictionary = wps[names[i]]
			var b: Dictionary = wps[names[j]]
			var pa := Vector3(float(a["x"]), float(a["y"]), float(a["z"]))
			var pb := Vector3(float(b["x"]), float(b["y"]), float(b["z"]))
			var path := navmesh.path(pa, pb, false, true) if navmesh != null else PackedVector3Array()
			if path.size() < 2 or path[path.size() - 1].distance_to(pb) > 12.0:
				fails.append("no way %s -> %s" % [names[i], names[j]])
				continue
			paths += 1
			var plen := 0.0
			for k in range(1, path.size()):
				plen += path[k].distance_to(path[k - 1])
				# (the path's middle a machine's height over the floor: in the open)
				if not is_free(path[k].lerp(path[k - 1], 0.5) + Vector3(0, 10, 0)):
					fails.append("path %s -> %s through the rock at %s" % [names[i], names[j], str(path[k].round())])
					break
			longest = maxf(longest, plen)
	var pushed := 0
	var nv := 0
	var worst := 0.0
	for sec in layout.get("nav", {}).get("sections", []):
		for v in sec["verts"]:
			nv += 1
			var p := Vector3(float(v[0]), float(v[1]), float(v[2]))
			var push := collide(p, 6.0, 18.0).length()
			worst = maxf(worst, push)
			if push > 1.0:
				pushed += 1
	if pushed > nv / 200:
		fails.append("%d of %d navmesh vertices pushed by the rock (worst %.1f m)" % [pushed, nv, worst])
	var g: Dictionary = layout["graph"]
	var gp := 0
	var g_bad := 0
	var ck := float(g.get("axis_k", 0.75))
	for e in g["edges"]:
		if String(e["t"]) != "bore":
			continue
		for k in (e["pts"] as Array).size():
			gp += 1
			var fp := _v(e["pts"][k])
			var ax := fp + Vector3(0, ck * float(e["rad"][k]), 0)
			if not is_free(ax) or absf(floor_at(fp + Vector3(0, 3, 0)) - fp.y) > 4.0:
				g_bad += 1
	if g_bad > gp / 50:
		fails.append("%d of %d graph points off the floor or with the axis in the rock" % [g_bad, gp])
	# rounds: along every bore edge's axis (open), and straight down through the floor (rock)
	var rays_bad := 0
	for e in g["edges"]:
		if String(e["t"]) != "bore":
			continue
		var pts: Array = e["pts"]
		for k in range(0, pts.size() - 1, 3):
			var a := _v(pts[k]) + Vector3(0, 8, 0)
			if ray(a, a + Vector3(0, -30, 0)) == Vector3.INF:
				rays_bad += 1
	if rays_bad > 0:
		fails.append("%d rounds went down through the floor" % rays_bad)
	if "--voxel-parity" in OS.get_cmdline_user_args():
		_parity(fails)
	# a machine's way to its leader's, 150 m or so along: over the blocks round them, against the whole of it
	var near_n := 0
	var near_us := 0
	var whole_us := 0
	var near_bad := 0
	if navmesh != null:
		var vs: Array = layout["nav"]["sections"][0]["verts"]
		for k in range(0, vs.size(), maxi(vs.size() / 150, 1)):
			var a := _v(vs[k])
			var b := Vector3.INF
			for j in range(k % 7, vs.size(), 7):
				var bj := _v(vs[j])
				var d := a.distance_to(bj)
				if d > 90.0 and d < 300.0:
					b = bj
					break
			if b == Vector3.INF:
				continue
			var tq := Time.get_ticks_usec()
			var got := navmesh.path(a, b)
			var tr := Time.get_ticks_usec()
			var all := navmesh.path(a, b, true)
			whole_us += Time.get_ticks_usec() - tr
			near_us += tr - tq
			near_n += 1
			if absf(_len(got) - _len(all)) > 25.0:
				near_bad += 1
		LogBatch.out("VOXEL NEAR PATHS: %d, %.2f ms each (the whole level looked through: %.2f ms), %d over 25 m apart" % [near_n, near_us / 1000.0 / maxi(near_n, 1), whole_us / 1000.0 / maxi(near_n, 1), near_bad])
		if near_bad > near_n / 20:
			fails.append("%d of %d short paths aren't the short way" % [near_bad, near_n])
	# the costs
	var t0 := Time.get_ticks_usec()
	var acc := 0.0
	var p0 := _v(g["verts"][0]["p"]) + Vector3(0, 20, 0)
	for k in 2000:
		acc += sdf(p0 + Vector3(k * 0.37, 0, -k * 0.21))
	var t1 := Time.get_ticks_usec()
	for k in 2000:
		acc += floor_at(p0 + Vector3(k * 0.37, 0, -k * 0.21))
	var t2 := Time.get_ticks_usec()
	for k in 500:
		acc += collide(p0 + Vector3(k * 0.37, -12, -k * 0.21), 6.0, 18.0).x
	var t3 := Time.get_ticks_usec()
	for k in 500:
		var a := p0 + Vector3(k * 0.37, 0, -k * 0.21)
		acc += 1.0 if ray(a, a + Vector3(20, -3, -18)).is_finite() else 0.0
	var t4 := Time.get_ticks_usec()
	LogBatch.out("VOXEL TEST %s: %d points, %d paths (longest %.0f m), %d navmesh vertices (pushed %d, worst %.1f m), %d graph points (bad %d); us a call: sdf %.2f, floor_at %.2f, collide %.2f, ray %.2f (%.0f)" % [
		"PASS" if fails.is_empty() else "FAIL", names.size(), paths, longest, nv, pushed, worst, gp, g_bad,
		(t1 - t0) / 2000.0, (t2 - t1) / 2000.0, (t3 - t2) / 500.0, (t4 - t3) / 500.0, acc])
	for s in fails.slice(0, 20):
		LogBatch.out("VOXEL TEST   %s" % s)


static func _len(pts: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i].distance_to(pts[i - 1])
	return l


## --voxel-parity (with --voxel-test): the C++ answers against the GDScript's, at points all along the graph, on it, in the walls and
## out past them.
func _parity(fails: Array) -> void:
	var v = nat
	if v == null:
		fails.append("no native field to compare")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := {}
	var worst := {}
	var asked := 0
	var pts := PackedVector3Array()
	for e in layout["graph"]["edges"]:
		for q in e["pts"]:
			pts.append(_v(q))
	var tn := TunnelNav.new()  # (its floor_q, unassisted, against floor_cell)
	tn.space = self
	for k in 12000:
		var p := pts[rng.randi() % pts.size()] + Vector3(rng.randf_range(-90, 90), rng.randf_range(-40, 90), rng.randf_range(-90, 90))
		var b := p + Vector3(rng.randf_range(-60, 60), rng.randf_range(-30, 30), rng.randf_range(-60, 60))
		var r := rng.randf_range(2.0, 9.0)
		var got: Array = []
		for w in [v, null]:
			nat = w
			var ry := _ray_rock(p, b)
			got.append({"sdf": sdf(p), "normal": sdf_normal(p), "floor_at": floor_at(p), "ray": ry if ry.is_finite() else Vector3.ZERO,
				"floor_q": maxf(float(v.floor_cell(p)) if w != null else tn.floor_q(p), -1190.0), "collide": collide(p, r, 18.0), "in_column": 1.0 if in_column(p, r) else 0.0, "out_of_column": out_of_column(p, r)})
		asked += 1
		for key in got[0]:
			var d: float = (got[0][key] - got[1][key]).length() if got[0][key] is Vector3 else absf(got[0][key] - got[1][key])
			if not d <= 0.02:
				bad[key] = int(bad.get(key, 0)) + 1
				worst[key] = maxf(worst.get(key, 0.0), d)
	nat = v
	LogBatch.out("VOXEL PARITY %s: %d places asked; apart by over 2 cm: %s (worst %s)" % ["PASS" if bad.is_empty() else "FAIL", asked, str(bad), str(worst)])
	if not bad.is_empty():
		fails.append("the native field disagrees: %s" % str(bad))
