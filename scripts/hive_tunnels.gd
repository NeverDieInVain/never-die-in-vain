class_name HiveTunnels
extends Node3D
## THE HIVE'S TUNNELS (docs/maps/hive_tunnels.md): the stab under the Hive, its own map behind a loading screen (the
## Developer's option A, docs/maps/hive_plan.md 5.1). Built under the zone's Props (zone_props.gd build_a calls attach)
## on a zone with a "tunnels" block (data/zones/hive_tunnels.json). Structure and environment only: no mission.
##   the pieces   assets/hive/hive_tunnel_kit.glb (tools/blender/hive_tunnel_kit.py: every surface modelled in
##                Blender), placed by data/zones/hive_tunnels_layout.json (tools/gen_hive_tunnels.py: a seeded,
##                chaotic network from gate g05 in and down to the main shaft's rim). Two LODs a piece by distance;
##                each its `refine` (0 bare rock at the gate .. 1 most alien at the shaft: shaders/hive_tunnel.gdshader).
##   the space    the layout's volumes (bores, chambers, halls, shafts): the walls and ceilings (collide(), through
##                Props.collide: the one collision path every machine already takes) and the FLOORS (floor_at(),
##                through Terrain.ground: tunnels cross over and under each other, so the floor depends on the height
##                you are at, which a heightmap can't hold). The zone's heightmap is a flat bed far below, unused.
##   the dark     no sky, no sun, no terrain, no weather: a black, dusty fog, a little cold ambient, the seams' glow,
##                the chambers' and shafts' own faint lights, the daylight falling through the gate's mouth, and the
##                player TSF's lamps (a spot along the view, a short fill round the machine).
## Cosmetic and deterministic: every machine builds the same from the layout. Nothing here is networked.

const MAT := preload("res://shaders/hive_tunnel.gdshader")
const TRUNK_MAT := preload("res://shaders/hive_trunk.gdshader")
const DETAIL := preload("res://assets/hive/tex/tunnel_detail.png")  # (a Texture2DArray: tools/gen_hive_tunnel_textures.py)
const CHUNK := 320.0  # m: the cells the pieces are drawn in
const LOD0_END := 420.0  # m: a piece's near LOD within, its far one out to LOD1_END
const LOD1_END := 1400.0
const BIG_LOD0_END := 900.0  # (chambers, halls, shafts)
const STEP := 7.0  # m: a floor this far above the feet still counts as underfoot (slopes, the bores' curve)
const CELL := 120.0  # m: the volume grid's cell
const FOG_COL := Color(0.032, 0.031, 0.029)
const FOG_DENSITY := 0.0034

var layout := {}
var _fog := FOG_DENSITY  # (a layout's "look": THE TRUNK, tools/gen_hive_trunk.py: thinner fog, longer lamps for its size)
var _ambient := 0.42
var built := {}  # (tests / logs)
var _vols: Array = []  # [{t, ...}] world space, Vector3s resolved
var _solids: Array = []
var _solid_grid := {}  # Vector2i cell -> the solids within reach of it: a hazard's many circles, and only the near ones are tested
const SOLID_CELL := 32.0
const SOLID_REACH := 40.0  # (the widest body or margin anyone asks about)
const NO_SOLIDS: Array = []
var _caps: Array = []
var _pulsing: Array = []  # [OmniLight3D, base energy, phase, refinement]: the deep chambers' lights (round 5)
var _clock := 0.0  # [{p, n, r}]: walls across bores' ends (skins, the main shaft's lip)
var _grid := {}  # Vector2i -> PackedInt32Array of volume indices
var _env: Environment
var _sun: DirectionalLight3D
var _hidden := false
var _lamp: SpotLight3D
var _fill: OmniLight3D


static func attach(props: Node3D) -> void:
	var tv: Dictionary = Terrain.zone_data.get("tunnels", {})
	if tv.is_empty():
		return
	# (a voxel map: scripts/voxel_tunnels.gd, a HiveTunnels itself: loaded by path, a class can't name its own subclass)
	var voxel_path := "res://scripts/hive_spire.gd" if bool(tv.get("spire", false)) else "res://scripts/voxel_tunnels.gd"
	var s: HiveTunnels = load(voxel_path).new() if bool(tv.get("voxel", false)) else HiveTunnels.new()
	s.name = "HiveTunnels"
	props.add_child(s)
	s._build(tv)
	Terrain.interior = s
	props.set("tunnels", s)


func _exit_tree() -> void:
	if navmesh != null:
		navmesh.release()
		navmesh = null
	if Terrain.interior == self:
		Terrain.interior = null


func _build(tv: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var path := String(tv.get("layout", "res://data/zones/hive_tunnels_layout.json"))
	var parsed = Mods.read_json(path)
	if not parsed is Dictionary:
		push_error("HiveTunnels: no layout at %s (run tools/gen_hive_tunnels.py)" % path)
		return
	layout = parsed
	_make_sections()
	var meshes := _meshes(String(layout.get("kit", "res://assets/hive/hive_tunnel_kit.glb")))
	var mat := ShaderMaterial.new()
	mat.shader = MAT
	var look: Dictionary = layout.get("look", {})
	_fog = float(look.get("fog", FOG_DENSITY))
	_ambient = float(look.get("ambient", 0.42))
	var lod0_big := float(look.get("lod0_end", BIG_LOD0_END))
	var lod1_end := float(look.get("lod1_end", LOD1_END))
	if String(look.get("material", "")) == "trunk":
		mat.shader = TRUNK_MAT
		_trunk_textures(mat, meshes)
	mat.set_shader_parameter(&"detail", DETAIL)
	var n := 0
	var tris := 0
	# FEW DRAWS (performance first): the pieces gathered into CHUNK-square cells, one MultiMesh per mesh per cell
	# (its own frustum culling and distance range), the piece's refinement in its instance's custom data. The small
	# pieces (drift modules, bends, tapers, skins) have no far LOD: past LOD0_END the fog has them.
	var groups := {}  # "mesh|lod|cx|cz" -> [mesh, lod, big, [Transform3D], PackedFloat32Array refine]
	var tris_cache := {}
	for p in layout["pieces"]:
		var m := String(p["m"])
		var xf := Transform3D(Basis(_v(p["x"]), _v(p["y"]), _v(p["z"])), _v(p["o"]))
		var big := not (m.begins_with("drift") or m.begins_with("wedge") or m.begins_with("skin") or m.begins_with("taper"))
		var cell := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
		# (a MultiMesh can't turn its culling round for a mirrored instance: a mirrored piece is drawn with the mesh
		# mirrored instead, its own transform unmirrored)
		var mirrored := xf.basis.determinant() < 0.0
		if mirrored:
			xf.basis.x = -xf.basis.x
		for k in (2 if big else 1):
			var key := "%s|%d|%d|%d|%s|%d" % [m, k, cell.x, cell.y, "m" if mirrored else "", int(p.get("sec", -1))]
			if not groups.has(key):
				var mk := "%s_lod%d" % [m, k]
				var me: Mesh = meshes.get(mk)
				if me == null:
					push_warning("HiveTunnels: %s missing in the kit" % mk)
					continue
				if mirrored:
					if not _mirrors.has(mk):
						_mirrors[mk] = _mirror_mesh(me)
					me = _mirrors[mk]
				groups[key] = [me, k, big, [], PackedFloat32Array(), cell, p]
			groups[key][3].append(xf)
			groups[key][4].append(float(p.get("k", 0.5)))
			if k == 0:
				var mn := "%s_lod0" % m
				if not tris_cache.has(mn):
					tris_cache[mn] = _tris(meshes[mn])
				tris += tris_cache[mn]
		n += 1
	var draws := 0
	for key in groups:
		var gr: Array = groups[key]
		var xfs: Array = gr[3]
		var refs: PackedFloat32Array = gr[4]
		var centre := Vector3.ZERO
		for xf in xfs:
			centre += (xf as Transform3D).origin
		centre /= xfs.size()
		# (round 5: the WEIRDNESS, the shader's seams of colour and pulsing light over and above the depth's: more in
		# the hall, the chimney and the shafts, the most on the main shaft's rim)
		var weird := 1.0
		if String(key).begins_with("main_shaft"):
			weird = 1.9
		elif String(key).begins_with("hall") or String(key).begins_with("chimney") or String(key).begins_with("well") or String(key).begins_with("hub_pit"):
			weird = 1.35
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = gr[0]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			var xf: Transform3D = xfs[i]
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - centre))
			mm.set_instance_custom_data(i, Color(refs[i], weird, 0.0, 0.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.position = centre
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var end0 := lod0_big if gr[2] else LOD0_END
		var reach := CHUNK * 0.75  # (the range is measured to the group's middle: a piece may lie this far from it)
		mmi.visibility_range_begin = 0.0 if gr[1] == 0 else end0
		mmi.visibility_range_end = (end0 + reach) if gr[1] == 0 else lod1_end
		section_node(gr[6]).add_child(mmi)
		draws += 1
	_build_props()
	# the lights: the chambers' faint glow, the shafts', the daylight down the gate's throat
	for li in layout.get("lights", []):
		var kind := String(li.get("kind", "glow"))
		var at := _v(li["p"])
		if kind == "daylight":
			var sp := SpotLight3D.new()
			sp.position = at
			sp.light_color = Color(0.86, 0.83, 0.76)
			sp.light_energy = 9.0
			sp.spot_range = float(li["range"]) * 1.4
			sp.spot_angle = 38.0
			sp.spot_attenuation = 0.7
			sp.rotation_degrees = Vector3(-90, 0, 0)
			sp.shadow_enabled = false
			add_child(sp)
			continue
		var ol := OmniLight3D.new()
		ol.position = at
		var k := float(li.get("k", 0.5))
		if kind == "green" or kind == "blue" or kind == "teal":  # (THE TRUNK: the deep's faint glow, steady; blue in the factory, teal at the core)
			ol.light_color = Color(0.52, 0.68, 0.56) if kind == "green" else (Color(0.54, 0.62, 0.8) if kind == "blue" else Color(0.45, 0.9, 0.85))  # (green and blue near grey 2026-11-11: "more subtle tones")
			ol.light_energy = 0.25 + 0.45 * k if kind == "green" else (0.85 if kind == "blue" else 2.4)
			ol.omni_range = float(li["range"])
			ol.omni_attenuation = 1.3
			ol.shadow_enabled = false
			ol.distance_fade_enabled = true
			ol.distance_fade_begin = 1400.0 if kind != "teal" else 3400.0
			ol.distance_fade_length = 300.0
			section_node(li, true).add_child(ol)
			continue
		ol.light_color = Color(0.8, 0.82, 0.86)  # (neutral, a little cool: the chambers' faint mineral sheen, not a glow)
		ol.light_energy = (0.9 if kind == "shaft" else 0.3 + 0.35 * k)
		if kind == "shaft" or k > 0.56:  # (round 5: the deep chambers' few lights take the seams' colours and breathe)
			_pulsing.append([ol, ol.light_energy, float(_pulsing.size()) * 1.7, k])
		ol.omni_range = float(li["range"])
		ol.omni_attenuation = 1.6
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 600.0
		ol.distance_fade_length = 200.0
		add_child(ol)
	# the space
	for v in layout["vols"]:
		var d := (v as Dictionary).duplicate()
		for key in ["a", "b", "c"]:
			if d.has(key):
				d[key] = _v(d[key])
		d["floor"] = bool(d.get("floor", true))
		_vols.append(d)
	for cp in layout.get("caps", []):
		_caps.append({"p": _v(cp["p"]), "n": _v(cp["n"]).normalized(), "r": float(cp["r"]), "machines": bool(cp.get("machines", false))})
		if cp.has("gate"):
			_caps[-1]["gate"] = int(cp["gate"])
	for s in layout.get("solids", []):
		_solids.append({"c": Vector2(float(s["c"][0]), float(s["c"][1])), "r": float(s["r"]), "y0": float(s["y0"]), "y1": float(s["y1"])})
		var sc: Vector2 = _solids[-1]["c"]
		var reach := float(s["r"]) + SOLID_REACH
		for gz in range(floori((sc.y - reach) / SOLID_CELL), floori((sc.y + reach) / SOLID_CELL) + 1):
			for gx in range(floori((sc.x - reach) / SOLID_CELL), floori((sc.x + reach) / SOLID_CELL) + 1):
				var skey := Vector2i(gx, gz)
				if not _solid_grid.has(skey):
					_solid_grid[skey] = []
				_solid_grid[skey].append(_solids[-1])
	for i in _vols.size():
		var bb := _aabb(_vols[i])
		for gz in range(floori(bb.position.z / CELL), floori(bb.end.z / CELL) + 1):
			for gx in range(floori(bb.position.x / CELL), floori(bb.end.x / CELL) + 1):
				var key := Vector2i(gx, gz)
				var cell: PackedInt32Array = _grid.get(key, PackedInt32Array())
				cell.append(i)
				_grid[key] = cell  # (a packed array is a value: put it back)
	# the TSF's lamps (the player's: placed each frame in _process)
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
	# the named points (tools/gen_hive_tunnels.py) must stand on a floor: the check (QA: dbg_hive_tunnels)
	var bad := 0
	for nm in Terrain.zone_data.get("waypoints", {}):
		var wp: Dictionary = Terrain.zone_data["waypoints"][nm]
		if not wp.has("y"):
			continue
		var fy := floor_at(Vector3(float(wp["x"]), float(wp["y"]) + 2.0, float(wp["z"])))
		if absf(fy - float(wp["y"])) > 2.5:
			bad += 1
			push_warning("HiveTunnels: point %s is %.1f m off its floor (%.1f, the layout says %.1f)" % [nm, fy - float(wp["y"]), fy, float(wp["y"])])
	if "--tunnel-check" in OS.get_cmdline_user_args():
		check()
	built = {"pieces": n, "draw_groups": draws, "points_off_floor": bad, "tris_lod0": tris, "vols": _vols.size(), "lights": layout.get("lights", []).size()}
	LogBatch.out("HIVE TUNNELS: %d pieces in %d MultiMesh groups (%d tris at LOD0 in all), %d volumes, %d lights, points off their floors %d, in %.1f ms" % [
		n, draws, tris, _vols.size(), built["lights"], bad, (Time.get_ticks_usec() - t0) / 1000.0])


## Tests (--tunnel-check; QA hive_tunnels_check): along every bore's axis, every 8 m, a TSF standing on its floor
## must be in free space (no push from the walls) and the floor under it the bore's own. Prints TUNNEL CHECK PASS or
## FAIL with the worst places.
func check() -> void:
	var n := 0
	var bad_push := 0
	var bad_floor := 0
	var worst := []
	for v in _vols:
		if v["t"] != "seg" or not v["floor"]:
			continue
		var a: Vector3 = v["a"]
		var b: Vector3 = v["b"]
		var r := float(v["r"])
		var steps := maxi(1, int((b - a).length() / 8.0))
		for k in steps + 1:
			var c := a.lerp(b, float(k) / steps)
			var feet := Vector3(c.x, c.y - 0.6 * lerpf(r, float(v.get("r2", r)), float(k) / steps), c.z)
			if v.has("fy"):  # (THE TRUNK: its flat floor; what's in the way is meant to be there)
				feet.y = lerpf(float(v["fy"]), float(v["fy2"]), float(k) / steps)
				var by_solid := false
				for sl in _solids_near(feet.x, feet.z):  # (at any height: a drop's floor runs past a hazard's foot)
					if Vector2(feet.x, feet.z).distance_to(sl["c"]) < float(sl["r"]) + 12.0:
						by_solid = true
				if by_solid:
					continue
			var at_cap := false
			for cp in _caps:
				if (c - (cp["p"] as Vector3)).length() < (150.0 if v.has("fy") else 6.0):
					at_cap = true  # (a skin across the bore here: the wall is meant)
			if at_cap:
				continue
			var push := collide(feet, 4.0, 16.0)
			var fl := floor_at(feet + Vector3(0, 1.0, 0))
			n += 1
			if push.length() > 0.6:
				bad_push += 1
				if worst.size() < 6:
					worst.append("push %.1f m at %s" % [push.length(), feet.round()])
			if absf(fl - feet.y) > 1.5:
				bad_floor += 1
				if worst.size() < 6:
					worst.append("floor %+.1f m at %s" % [fl - feet.y, feet.round()])
	# THE PITS' LIPS (2026-10-25): round every chamber's hole, from the hole's edge in to its shaft's wall, there is a floor
	# (the shaft's, below: a machine stepping off the lip falls down the shaft, never through the map)
	var lips := 0
	var lip_gaps := 0
	for v in _vols:
		if v["t"] != "room" or float(v.get("hole", -1.0)) <= 0.0:
			continue
		var c: Vector3 = v["c"]
		var hr := float(v["hole"])
		for k in 24:
			var a := TAU * k / 24.0
			for f in [0.8, 0.9, 0.97, 0.995]:
				var q := c + Vector3(cos(a) * hr * f, 0.5, sin(a) * hr * f)
				lips += 1
				var fl := floor_at(q)
				if fl < c.y - 400.0 or fl > c.y + 0.5:
					lip_gaps += 1
					if worst.size() < 8:
						worst.append("no floor in a pit's hole at %s (%.0f)" % [q.round(), fl])
	# THE MAIN SHAFT: a round fired from the gallery's mouth out over the rim flies on past it (into the shaft)
	var rim_ok := true
	for cp in _caps:
		if cp["machines"]:
			var from: Vector3 = (cp["p"] as Vector3) + (cp["n"] as Vector3) * 10.0
			var hit := ray(from, from - (cp["n"] as Vector3) * 60.0)
			rim_ok = rim_ok and not hit.is_finite()
			var far := ray(from - (cp["n"] as Vector3) * 60.0, from - (cp["n"] as Vector3) * 600.0)
			if not rim_ok or not far.is_finite():
				worst.append("the rim: a round out over it %s, then %s" % ["flew on" if rim_ok else "burst at the lip", "hit the far wall" if far.is_finite() else "never hit anything"])
			rim_ok = rim_ok and far.is_finite()
	# THE TRUNK: straight up from the floor and out to the side, a machine is stopped short of where the wall is drawn
	if not _prof.is_empty():
		var s0: Dictionary = _vols[int(_vols.size() * 0.1)]
		var c0: Vector3 = s0["a"]
		var out := []
		for dir in [Vector3.UP, Vector3(0.71, 0.71, 0.0), Vector3(1, 0, 0)]:
			var reach := 0.0
			for dist in range(10, 400, 2):
				var at: Vector3 = c0 + (dir as Vector3) * float(dist) - Vector3(0, 8.0, 0)
				if collide(at, 4.0, 16.0).length() > 0.5:
					reach = float(dist)
					break
			out.append(reach)
		LogBatch.out("TUNNEL CHECK walls: a machine stopped at %s m from the axis (up, up-and-out, out); the drawn wall by angle runs %.0f to %.0f m" % [out, _prof[0], _prof[18]])
	var ok := bad_push <= n / 200 and bad_floor == 0 and lip_gaps == 0 and rim_ok
	LogBatch.out("TUNNEL CHECK %s: %d places on the bores' axes, %d pushed by a wall, %d off their floor; %d places in the pits' holes, %d with no floor; a round over the main shaft's rim %s %s" % [
		"PASS" if ok else "FAIL", n, bad_push, bad_floor, lips, lip_gaps, "flies on to its far wall" if rim_ok else "stops", worst])


var _mirrors := {}  # mesh name -> its mirror image (x negated, the triangles' winding reversed)


func _mirror_mesh(me: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in me.get_surface_count():
		var arr := me.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i].x = -v[i].x
		arr[Mesh.ARRAY_VERTEX] = v
		if arr[Mesh.ARRAY_NORMAL] != null:
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in nn.size():
				nn[i].x = -nn[i].x
			arr[Mesh.ARRAY_NORMAL] = nn
		if arr[Mesh.ARRAY_TANGENT] != null:  # (a normal-mapped kit, THE TRUNK: the tangents mirror too)
			var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
			for i in range(0, tg.size(), 4):
				tg[i] = -tg[i]
				tg[i + 3] = -tg[i + 3]
			arr[Mesh.ARRAY_TANGENT] = tg
		if arr[Mesh.ARRAY_INDEX] != null:
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for t in range(0, ix.size(), 3):
				var tmp := ix[t + 1]
				ix[t + 1] = ix[t + 2]
				ix[t + 2] = tmp
			arr[Mesh.ARRAY_INDEX] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


var navmesh: TunnelNavMesh  # THE TRUNK's floors (scripts/tunnel_navmesh.gd), for what picks its way: null without a layout "nav"


func _solids_near(x: float, z: float) -> Array:
	return _solid_grid.get(Vector2i(floori(x / SOLID_CELL), floori(z / SOLID_CELL)), NO_SOLIDS)


func has_solids() -> bool:
	return not _solids.is_empty()


## p pushed out of whatever hard column it's in (a body this wide).
func out_of_column(p: Vector3, radius: float) -> Vector3:
	# (a hazard is many circles: out of one can be into the next, so round again until nothing's pushing)
	for _pass in 8:
		var moved := false
		for s in _solids_near(p.x, p.z):
			if p.y < float(s["y0"]) - 2.0 or p.y > float(s["y1"]):
				continue
			var c: Vector2 = s["c"]
			var d := Vector2(p.x, p.z) - c
			var rr := float(s["r"]) + radius
			if d.length_squared() < rr * rr:
				var n := d.normalized() if d.length_squared() > 0.01 else Vector2.RIGHT
				p = Vector3(c.x + n.x * (rr + 0.05), p.y, c.y + n.y * (rr + 0.05))
				moved = true
		if not moved:
			return p
	# (still in after every round: wedged between two that overlap, each pushing it into the other. Straight out from the middle of
	# those it's in, a metre at a time, until it's clear of all of them)
	var mid := Vector2.ZERO
	var k := 0
	for s in _solids_near(p.x, p.z):
		if p.y >= float(s["y0"]) - 2.0 and p.y <= float(s["y1"]):
			var c: Vector2 = s["c"]
			var rr := float(s["r"]) + radius
			if (Vector2(p.x, p.z) - c).length_squared() < rr * rr:
				mid += c
				k += 1
	if k == 0:
		return p
	mid /= k
	var dir := Vector2(p.x, p.z) - mid
	dir = dir.normalized() if dir.length_squared() > 0.01 else Vector2.RIGHT
	for _step in 80:
		if not in_column(p, radius):
			break
		p += Vector3(dir.x, 0.0, dir.y)
	return p


## Tests (--tunnel-path-test): a path over the navmesh from the first section's way in to the last's way out: found, clear of what's hard, and
## cut if a section in the middle is switched off (so it really runs through every join). NAV TEST PASS / FAIL.
var _navtest_t := -1.0


func _nav_test(dt: float) -> void:
	_navtest_t += dt
	if _navtest_t < 2.0 or navmesh == null or _navtest_t == -INF:
		return
	_navtest_t = -INF
	var ports: Dictionary = layout["ports"]
	var secs: Array = layout["sections"]
	var a := _v(ports["outer.in"]["p"])
	var b := _v(ports["core.out"]["p"] if ports.has("core.out") else ports["deep.out"]["p"])
	if layout.has("core_room"):
		b += (_v(layout["core_room"]["c"]) - b).normalized() * 60.0  # (the room's floor stops short of its wall)
	var along := Vector3(0, 0, -40.0)
	var pth := navmesh.path(a + along, b)
	var total := 0.0
	var worst := INF
	for i in pth.size():
		if i > 0:
			total += pth[i].distance_to(pth[i - 1])
			for k in 12:
				var q := pth[i - 1].lerp(pth[i], float(k) / 12.0)
				for s in _solids:
					if q.y + 17.0 >= float(s["y0"]) and q.y <= float(s["y1"]):
						worst = minf(worst, Vector2(q.x, q.z).distance_to(s["c"]) - float(s["r"]))
	var reached := pth.size() > 1 and pth[-1].distance_to(b) < 15.0
	LogBatch.out("NAV TEST path ends at %s, wanted %s" % [str(pth[-1].round()) if pth.size() > 0 else "-", str(b.round())])
	# (the navmesh against the collision: a machine stood on every cell of the floor, the junction's mouth included, stays where it's put)
	var cells := 0
	var pushed := 0
	var at_gates := 0
	var worst_push := 0.0
	var pushed_by := {}
	var off_floor := 0
	for sec in layout["nav"]["sections"]:
		for pl in sec["polys"]:
			var cen := Vector3.ZERO
			for vi in pl:
				cen += _v(sec["verts"][int(vi)])
			cen /= float(pl.size())
			cells += 1
			var capped := false
			for cp in _caps:  # (behind or at a shut gate: the gate pushes you back, that's not the wall's doing)
				var rel: Vector3 = cen - (cp["p"] as Vector3)
				var along2 := rel.dot(cp["n"] as Vector3)
				if along2 < 12.0 and along2 >= -float(cp["r"]) and (rel - (cp["n"] as Vector3) * along2).length() <= float(cp["r"]) * 1.15:
					capped = true
			if capped:
				at_gates += 1
				continue
			var pv := collide(cen, 6.0, 17.0)
			var push := Vector2(pv.x, pv.z).length()  # (only what'd shove it sideways; a floor's up-push isn't a wall)
			if push > 1.0:
				pushed += 1
				worst_push = maxf(worst_push, push)
				pushed_by[String(sec["name"])] = int(pushed_by.get(String(sec["name"]), 0)) + 1
				if pushed <= 4:
					LogBatch.out("NAV TEST pushed at %s by %s (%s)" % [str(cen.round()), str(collide(cen, 6.0, 17.0).round()), String(sec["name"])])
			if absf(floor_at(cen + Vector3(0, 1, 0)) - cen.y) > 1.5:
				off_floor += 1
	LogBatch.out("NAV TEST floor %s: %d cells (%d at a shut gate, left out), %d pushed by a wall (%.1f m at worst; %s), %d not on the floor" % ["PASS" if pushed == 0 and off_floor == 0 else "FAIL", cells, at_gates, pushed, worst_push, str(pushed_by), off_floor])
	# (the junction: the side branch's far end from the start; shutting the branch mustn't touch the main run)
	var side_b := _v(ports["side.out"]["p"])
	var side_pth := navmesh.path(a + along, side_b)
	var side_ok := side_pth.size() > 1 and side_pth[-1].distance_to(side_b) < 15.0
	var side_m := 0.0
	for i in range(1, side_pth.size()):
		side_m += side_pth[i].distance_to(side_pth[i - 1])
	navmesh.section_enabled("side", false)
	for _w in 120:
		await get_tree().physics_frame
	var shut := navmesh.path(a + along, side_b)
	var shut_m := 0.0
	for i in range(1, shut.size()):
		shut_m += shut[i].distance_to(shut[i - 1])
	# (stops short, or now that the side branch goes on to the core, gets there only the long way round, by the core and back up the east way)
	var shut_ok := shut.is_empty() or shut[-1].distance_to(side_b) > 300.0 or shut_m > side_m + 2000.0
	var main_after := navmesh.path(a + along, b)
	var main_ok := main_after.size() > 1 and main_after[-1].distance_to(b) < 15.0
	navmesh.section_enabled("side", true)
	LogBatch.out("NAV TEST branch %s: to the side's end %.0f m (%.0f m off); side shut: the path %s, the main run %s" % [
		"PASS" if side_ok and shut_ok and main_ok else "FAIL", side_m, side_pth[-1].distance_to(side_b) if side_pth.size() > 0 else -1.0, ("stops short" if shut.is_empty() or shut[-1].distance_to(side_b) > 300.0 else "goes the long way round (%.0f m)" % shut_m) if shut_ok else "still gets there", "still clear" if main_ok else "BROKEN"])
	reached = reached and side_ok and shut_ok and main_ok
	for _w in 120:
		await get_tree().physics_frame
	# (2026-11-11: the other ways into the core: with the main descent shut, the core's still reached down each of them)
	var other_ok := true
	for way in [["descent1", "east"], ["descent1", "fork2"]]:
		if not ports.has(String(way[1]) + ".in"):
			continue
		navmesh.section_enabled(String(way[0]), false)
		if way[1] == "east":
			navmesh.section_enabled("west", false)  # (only the east way left)
		for _w in 120:
			await get_tree().physics_frame
		var op := navmesh.path(a + along, b)
		var got := op.size() > 1 and op[-1].distance_to(b) < 15.0
		var m_ := 0.0
		for i in range(1, op.size()):
			m_ += op[i].distance_to(op[i - 1])
		LogBatch.out("NAV TEST other way (%s shut%s): %s, %.0f m, ends at %s" % [way[0], ", west shut" if way[1] == "east" else "", "reaches the core" if got else "FAILS", m_, str(op[-1].round()) if op.size() > 0 else "-"])
		other_ok = other_ok and got
		navmesh.section_enabled(String(way[0]), true)
		navmesh.section_enabled("west", true)
		for _w in 120:
			await get_tree().physics_frame
	reached = reached and other_ok
	navmesh.section_enabled(String(secs[1]["name"]), false)
	for _w in 120:  # (the server applies a change at its own sync)
		await get_tree().physics_frame
	var cut := navmesh.path(a + along, b)
	var cut_ok := cut.is_empty() or cut[-1].distance_to(b) > 300.0
	if not cut_ok:
		var cm := 0.0
		for i in range(1, cut.size()):
			cm += cut[i].distance_to(cut[i - 1])
		LogBatch.out("NAV TEST %s off, the path still: %d points, %.0f m, from %s" % [String(secs[1]["name"]), cut.size(), cm, str(cut[0].round()) if cut.size() > 0 else "-"])
	navmesh.section_enabled(String(secs[1]["name"]), true)
	var ok := reached and worst > 0.0 and cut_ok
	LogBatch.out("NAV TEST %s: %d points, %.0f m, ends %.0f m from the far port; %.1f m clear of anything hard at the closest; a section off: the path %s" % [
		"PASS" if ok else "FAIL", pth.size(), total, pth[-1].distance_to(b) if pth.size() > 0 else -1.0, worst, "stops short" if cut_ok else "still goes through"])


## Tests (--tunnel-lead=<m/s>): One carried along the navmesh to the far port at that speed; every 5 s how far the wing is, and at the end
## WING TEST PASS if all of them are still within 400 m. (Debug scene hive_trunk_wing_test.)
var _lead_speed := -1.0
var _lead_path := PackedVector3Array()
var _lead_i := 1
var _lead_log := 0.0
var _lead_worst := 0.0
var _lead_done := false


func _lead_test(dt: float) -> void:
	var pl = Game.player
	if pl == null or _lead_done or navmesh == null:
		return
	if _lead_path.is_empty():
		_lead_path = navmesh.path(pl.pos, _v(layout["lead_to"] if layout.has("lead_to") else layout["ports"]["core.out"]["p"]), true, true)  # (a voxel map names its own far point; the sealers opened as One gets to them)
		if _lead_path.size() < 2:
			_lead_path = PackedVector3Array()
			return
	if has_method("shut_gate_near"):
		var sg: int = call("shut_gate_near", pl.pos, 125.0)
		if sg >= 0:
			if Net.online() and not Net.is_host():
				_gate_hit({"gate": sg})  # (co-op: a guest's rounds, down the real path)
			else:
				_gates[sg]["hp"] = 1.0
				_gate_round(sg)  # (and the others told)
			if TunnelSwarm.live != null and layout["gates"][sg].has("edge"):
				LogBatch.out("WING TEST gate %d: its way %s to the BETA" % [sg, "SHUT" if TunnelSwarm.live.nav.shut.has(int(layout["gates"][sg]["edge"])) else "open"])
	var left := _lead_speed * dt
	var p: Vector3 = pl.pos
	while left > 0.0 and _lead_i < _lead_path.size():
		var to := _lead_path[_lead_i] - p
		if to.length() <= left:
			p = _lead_path[_lead_i]
			left -= to.length()
			_lead_i += 1
		else:
			p += to.normalized() * left
			pl.vel = to.normalized() * _lead_speed
			left = 0.0
	pl.pos = p
	_lead_log -= dt
	var far := 0.0
	var line := ""
	for w in Game.wing:
		if w is Wingman:
			var d: float = (w.pos as Vector3).distance_to(p)
			far = maxf(far, d)
			line += " s%d %s %.0f m (y%+.0f, %s, %s)" % [w.slot, w.callsign, d, (w.pos as Vector3).y - floor_at((w.pos as Vector3) + Vector3(0, 2, 0)), "up" if w.alive else "DEAD", ("tgt" if not (w._target as Dictionary).is_empty() else "-") + (" back %d" % w.tn_backs if w.tn_backs > 0 else "")]
	_lead_worst = maxf(_lead_worst, far)
	if _lead_log <= 0.0:
		_lead_log = 5.0
		var sw = TunnelSwarm.live
		LogBatch.out("WING TEST at %s:%s; killed %d" % [str(p.round()), line, sw.kills if sw != null else 0])
	if _lead_i >= _lead_path.size():
		_lead_done = true
		LogBatch.out("WING TEST %s: the far port reached, the wing at %.0f m at the end, %.0f m at worst" % ["PASS" if far < 400.0 else "FAIL", far, _lead_worst])


## Tests (--tunnel-swarm-check): the BETA on the graph every 5 s: how many are in and how near the prey; how many stand in something hard or under a floor; a shot.
var _sc_t := 0.0
var _sc_n := 0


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
	var near := INF
	var mean := 0.0
	for i in nav.n_agents:
		if nav.a_mode[i] == TunnelNav.M_OFF or nav.a_mode[i] == TunnelNav.M_DEAD:
			continue
		active += 1
		var p := nav.a_pos[i]
		var d := p.distance_to(Game.player.pos)
		near = minf(near, d)
		mean += d
		if in_column(p, 0.0):
			inside += 1
		if nav.a_up[i].y > 0.9 and p.y < floor_at(p + Vector3(0, 3, 0)) - 2.0:
			under += 1
	LogBatch.out("SWARM CHECK %d s: %d active, nearest %.0f m, mean %.0f m; %d in something hard, %d under a floor" % [_sc_n * 5, active, near, mean / maxf(active, 1), inside, under])
	if _sc_n == 4:
		var vp := get_viewport()
		vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("user://trunk_swarm.png"))


var _gates: Array = []  # [{closed: MeshInstance3D, open: MeshInstance3D or null, hp}]
var _prof := PackedFloat32Array()  # (THE TRUNK: the wall's reach by the angle from straight up to straight down, at radius _prof_r)
var _prof_r := 1.0


## How far the wall is from the axis in direction d, for a section scaled to radius rw (a hall or a squeeze too).
## How far the wall stands from a bore's axis along d (a bore of radius rw): THE TRUNK's drawn profile, else round (TunnelNav's crawlers).
func wall_reach(d: Vector3, rw: float) -> float:
	return rw if _prof.is_empty() else _prof_at(d, rw)


func _prof_at(d: Vector3, rw: float) -> float:
	var a := atan2(Vector2(d.x, d.z).length(), d.y) / PI * (_prof.size() - 1)
	var i := clampi(int(a), 0, _prof.size() - 2)
	return lerpf(_prof[i], _prof[i + 1], a - i) * rw / _prof_r
var _solid_rounds := false


## THE TRUNK's hazards and gates: a layout's "props" (a MultiMesh per mesh, with the mesh's own material; hard columns are
## its "solids"), from "props_kits"; "gates" stand alone, swapped when shot open (_gate_hit).
func _build_props() -> void:
	_solid_rounds = bool(layout.get("solid_rounds", false))
	navmesh = TunnelNavMesh.make(layout)
	_prof = PackedFloat32Array(layout.get("prof", []))
	_prof_r = float(layout.get("prof_r", 1.0))
	if not layout.has("props") and not layout.has("gates"):
		return
	var meshes := {}
	for path in layout.get("props_kits", []):
		meshes.merge(_meshes(String(path)))
	for mk in meshes:
		if _is_machine(String(mk)):
			_machine_surfaces(meshes[mk])
		elif not String(mk).begins_with("wreck_"):
			_trunk_surfaces(meshes[mk])
	# (each its own near and far instance: a visibility range is measured to the node, so a prop gets its own)
	var pi := -1
	for p in layout.get("props", []):
		pi += 1
		var m := String(p["m"])
		var xf := Transform3D(Basis(_v(p["x"]), _v(p["y"]), _v(p["z"])), _v(p["o"]))
		if bool(p.get("big", false)):  # (the core's cavern: one mesh, seen from anywhere in it; a range measured to its middle would be wrong)
			var big := MeshInstance3D.new()
			big.mesh = meshes.get(m)
			big.transform = xf
			big.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			big.set_instance_shader_parameter(&"big_k", float(p.get("k", 0.0)))
			if m == "core_throat":
				var blk := StandardMaterial3D.new()
				blk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				blk.albedo_color = Color.BLACK
				blk.cull_mode = BaseMaterial3D.CULL_DISABLED
				big.material_override = blk
			section_node(p).add_child(big)
			continue
		for lod in 2:
			var me: Mesh = meshes.get(m if String(m).begins_with("wreck_") and lod == 0 else "%s_lod%d" % [m, lod])
			if me == null:
				if String(m).begins_with("wreck_"):
					continue  # (a wreck is near-only: too small to matter far off)
				push_warning("HiveTunnels: prop %s missing" % m)
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = me
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			mm.set_instance_custom_data(0, Color(float(p.get("k", 0.0)), 1.0, 0.0, 0.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.transform = xf
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var l0 := float(layout.get("look", {}).get("prop_lod0", PROP_LOD0_END))  # (a voxel map's: nearer)
			mmi.visibility_range_begin = 0.0 if lod == 0 else l0
			mmi.visibility_range_end = l0 if lod == 0 else PROP_LOD1_END
			_prop_nodes.append([pi, mmi])
			if String(m).begins_with("wreck_"):  # (their colours are per vertex)
				var wm := StandardMaterial3D.new()
				wm.vertex_color_use_as_albedo = true
				wm.roughness = 0.85
				mmi.material_override = wm
			section_node(p).add_child(mmi)
	if layout.has("defences") or layout.has("superior"):
		defences = _make_defences()
		defences.space = self
		add_child(defences)
		defences.setup(layout)
	for g in layout.get("gates", []):
		var e := {"hp": float(g.get("hp", -1)), "closed": _gate_mesh(meshes, g["closed"], g), "open": null}
		if g.get("open") != null:
			e["open"] = _gate_mesh(meshes, g["open"], g)
			(e["open"] as Node3D).visible = false
		(e["closed"] as MeshInstance3D).set_instance_shader_parameter("gape", 0.001)  # (shut, breathing: shaders/hive_machine.gdshader)
		_gates.append(e)


var _prop_nodes: Array = []  # [prop's index, its node], near and far: a defence that's gone hides them
var defences: HiveDefences = null


func _make_defences() -> HiveDefences:
	return HiveDefences.new()


## A prop off (a burst pustule, a dead turret); its node swells before that (scale).
func prop_nodes(i: int) -> Array:
	var out := []
	for e in _prop_nodes:
		if int(e[0]) == i:
			out.append(e[1])
	return out


# --- THE SECTIONS (the Developer 2026-11-07: far sections switched off rather than loading screens) ------------------
# What the camera's section can see is drawn (layout "pvs": tools/gen_hive_trunk.py works it out through the bores
# themselves); a light also burns one section further on, or the wall it falls on would change as you cross. Whatever
# has a machine within a section of it is simulated. No layout "pvs" (the first tunnels): nothing here does anything.
const SEC_CELL := 32.0
const SEC_MARGIN := 40.0  # m outside a volume that still counts as it (a camera behind you, in the wall)
const SEC_EVERY := 0.1  # s
var _pvs: Array = []
var _sec_next: Array = []
var _sec_draw: Array = []  # a Node3D per section: its walls and props
var _sec_lamp: Array = []  # ... its lights
var sec_vis := PackedByteArray()  # 1: drawn
var sec_sim := PackedByteArray()  # 1: a machine's in it or next door
var _sec_memo := {}  # Vector3i -> section, -1 in the rock
var _sec_cam := -1
var _sec_t := 0.0
var _sec_wait := 5  # frames: all of it drawn at first, so nothing's first upload lands in the middle of a fight
var _sec_log := "--tunnel-sec-log" in OS.get_cmdline_user_args()


func _make_sections() -> void:
	_pvs = layout.get("pvs", [])
	_sec_next = layout.get("sec_next", [])
	sec_vis.resize(_pvs.size())
	sec_vis.fill(1)
	sec_sim.resize(_pvs.size())
	sec_sim.fill(1)
	for i in _pvs.size():
		for list in [_sec_draw, _sec_lamp]:
			var nd := Node3D.new()
			nd.name = "Sec%d%s" % [i, "" if list == _sec_draw else "Lights"]
			add_child(nd)
			list.append(nd)


## The node a thing of this section goes under (d's "sec"); this node itself without sections.
func section_node(d: Dictionary, lamp := false) -> Node3D:
	var i := int(d.get("sec", -1))
	if _pvs.is_empty() or i < 0:
		return self
	return (_sec_lamp if lamp else _sec_draw)[i]


## The section a world point is in; -1 in the rock, or without sections. Each cell asked once.
func section_at(p: Vector3) -> int:
	if _pvs.is_empty():
		return -1
	var key := Vector3i(floori(p.x / SEC_CELL), floori(p.y / SEC_CELL), floori(p.z / SEC_CELL))
	var got: int = _sec_memo.get(key, -2)
	if got != -2:
		return got
	var best := -1
	var deepest := -SEC_MARGIN
	for vi in _near(p):
		var v: Dictionary = _vols[vi]
		if not v.has("sec"):
			continue
		var d := float(_inside(v, p)[0])
		if d > deepest:
			deepest = d
			best = int(v["sec"])
	_sec_memo[key] = best
	return best


## Should what's in this section be kept up? Drawn, or a machine near it (-1: can't say, so yes).
func sec_awake(s: int) -> bool:
	return s < 0 or s >= sec_vis.size() or sec_vis[s] == 1 or sec_sim[s] == 1


func _sections_tick(dt: float) -> void:
	if _pvs.is_empty() or "--tunnel-no-sections" in OS.get_cmdline_user_args():  # (the flag: to compare with them off)
		return
	if _sec_wait > 0:
		_sec_wait -= 1
		return
	_sec_t -= dt
	if _sec_t > 0.0:
		return
	_sec_t = SEC_EVERY
	var changed := false
	# who's where: the simulated
	var sim := PackedByteArray()
	sim.resize(_pvs.size())
	sim.fill(0)
	var mechs: Array = Game.wing.duplicate()
	mechs.append(Game.player)
	for m in mechs:
		if m == null or not ("pos" in m) or not m.alive:
			continue
		var ms := section_at(m.pos)
		if ms >= 0:
			sim[ms] = 1
			for nb in _sec_next[ms]:
				sim[int(nb)] = 1
	if sim != sec_sim:
		sec_sim = sim
		changed = true
	# the camera's: the drawn
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var at := section_at(cam.global_position + Game.origin) if cam != null else -1
	if at < 0 and Game.player != null:
		at = section_at(Game.player.pos)
	if at >= 0 and at != _sec_cam:
		_sec_cam = at
		var t0 := Time.get_ticks_usec()
		sec_vis.fill(0)
		for i in _pvs[at]:
			sec_vis[int(i)] = 1
		for i in _pvs.size():
			(_sec_draw[i] as Node3D).visible = sec_vis[i] == 1
			var lit: bool = sec_vis[i] == 1
			if not lit:
				for nb in _sec_next[i]:
					lit = lit or sec_vis[int(nb)] == 1
			(_sec_lamp[i] as Node3D).visible = lit
		changed = true
		if _sec_log:
			LogBatch.out("TUNNEL SECTION camera in %s: %d of %d drawn, switched in %d us" % [String(layout["sections"][at]["name"]), (_pvs[at] as Array).size(), _pvs.size(), Time.get_ticks_usec() - t0])
	if changed and defences != null:
		defences.sections_changed()
	if changed and _sec_log:
		var asleep := 0
		if TunnelSwarm.live != null:
			for v in TunnelSwarm.live.nav.a_sleep:
				asleep += v
		var tails := 0
		if defences != null:
			for t in defences._tails:
				tails += 1 if sec_awake(int(t["sec"])) else 0
		LogBatch.out("TUNNEL SECTION simulated %d of %d sections, %d BETA asleep, %d tails awake" % [sec_sim.count(1), sec_sim.size(), asleep, tails])


const PROP_LOD0_END := 700.0
const PROP_LOD1_END := 3200.0


const MACHINE_MAT := preload("res://shaders/hive_machine.gdshader")


static func _is_machine(mk: String) -> bool:
	for n in ["crusher", "conveyor", "lattice", "tower", "vats", "conduits", "pustules", "turret", "sealer", "rib"]:  # (rib_core: the core's ribs and roots)
		if mk.begins_with(n + "_"):
			return true
	return false


## The factory's machines: their own texture, what's painted blue or acid lighting itself (shaders/hive_machine.gdshader).
func _machine_surfaces(me: Mesh) -> void:
	for si in me.get_surface_count():
		var sm := me.surface_get_material(si) as BaseMaterial3D
		if sm == null or sm.albedo_texture == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = MACHINE_MAT
		mat.set_shader_parameter(&"albedo_tex", sm.albedo_texture)
		if sm.normal_texture != null:
			mat.set_shader_parameter(&"normal_tex", sm.normal_texture)
			mat.set_shader_parameter(&"has_normal", true)
		me.surface_set_material(si, mat)


## A prop's textured surface drawn like the walls: both sides of every plate, the grain, the sheen by depth.
func _trunk_surfaces(me: Mesh) -> void:
	var tex: Texture2D = null
	for si in me.get_surface_count():
		var t0 := me.surface_get_material(si) as BaseMaterial3D
		if t0 != null and t0.albedo_texture != null:
			tex = t0.albedo_texture
	for si in me.get_surface_count():
		var sm := me.surface_get_material(si) as BaseMaterial3D
		if sm == null:
			continue
		if sm.resource_name == "burrow_throat":  # (a burrow's throat: black, whatever's lighting it)
			var dark := StandardMaterial3D.new()
			dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dark.albedo_color = Color.BLACK
			dark.cull_mode = BaseMaterial3D.CULL_DISABLED
			me.surface_set_material(si, dark)
			continue
		var mat := ShaderMaterial.new()
		mat.shader = TRUNK_MAT
		if sm.albedo_texture != null:
			mat.set_shader_parameter(&"albedo_tex", sm.albedo_texture)
			if sm.normal_texture != null:
				mat.set_shader_parameter(&"normal_tex", sm.normal_texture)
		else:
			mat.set_shader_parameter(&"core", true)  # (the solid core: the prop's own rock, not a flat fill)
			mat.set_shader_parameter(&"albedo_tex", tex)
		mat.set_shader_parameter(&"detail", DETAIL)
		me.surface_set_material(si, mat)


func _gate_mesh(meshes: Dictionary, p: Dictionary, g: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = meshes.get("%s_lod0" % String(p["m"]))
	mi.transform = Transform3D(Basis(_v(p["x"]), _v(p["y"]), _v(p["z"])), _v(p["o"]))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	section_node(g).add_child(mi)
	return mi


## A defence's gone (a burst pustule, a dead turret): what was hard about it with it. (The trunk's stay: its stumps.)
func prop_gone(_i: int) -> void:
	pass


## A round has hit a gate's cap (ray). hp < 0: it doesn't open. Open: the broken mesh, the cap gone. Co-op: the host counts the rounds
## (a client's come as the fx "hv" HV_RD_GATE) and tells everyone it's open (HV_GATE_OPEN).
func _gate_hit(cp: Dictionary) -> void:
	if Net.online() and not Net.is_host():
		Net.send_fx("hv", Vector3(HiveDefences.HV_RD_GATE, int(cp["gate"]), Net.my_slot), Vector3.ZERO)
		return
	_gate_round(int(cp["gate"]))


func _gate_round(gi: int) -> void:
	if gi < 0 or gi >= _gates.size():
		return
	var e: Dictionary = _gates[gi]
	if float(e["hp"]) <= 0.0:
		return  # (never opens, or open already)
	e["hp"] = float(e["hp"]) - 1.0
	if float(e["hp"]) > 0.0 and Time.get_ticks_msec() - int(e.get("flinch", -1000)) > 320:  # (it clenches when it's hit)
		e["flinch"] = Time.get_ticks_msec()
		var fl := create_tween()
		fl.tween_method(_gape.bind(e["closed"]), 0.09, 0.001, 0.3)
	if float(e["hp"]) <= 0.0:
		_gate_open(gi)
		if Net.online():
			Net.send_fx("hv", Vector3(HiveDefences.HV_GATE_OPEN, gi, 0), Vector3.ZERO)


func _gate_open(gi: int) -> void:
	var e: Dictionary = _gates[gi]
	e["hp"] = 0.0
	# (it draws back into its rim, a ring of muscle letting go: the Developer 2026-12-24, the VN's "sphincter like" doors; then the open one's there)
	e["flinch"] = Time.get_ticks_msec() + 5000
	var tw := create_tween()
	tw.tween_method(_gape.bind(e["closed"]), 0.001, 1.0, GAPE_S).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		(e["closed"] as Node3D).visible = false
		if e["open"] != null:
			(e["open"] as Node3D).visible = true)
	if Game.sfx != null and Game.player != null and Game.player.alive:
		var gd: float = ((e["closed"] as Node3D).global_position + Game.origin).distance_to(Game.player.pos)
		if gd < 900.0:
			Game.sfx.play("fort_groan", 0.0, 0.05, gd, 0.7, 250.0)
			Game.sfx.play("flesh_squelch", 2.0, 0.05, gd, 0.45, 250.0)
	for cp in _caps.duplicate():
		if int(cp.get("gate", -1)) == gi:
			_caps.erase(cp)
	LogBatch.out("TRUNK GATE %d shot open" % gi)
	if navmesh != null:
		navmesh.open_gate(gi)  # (... and to the wing)
	if TunnelSwarm.live != null and layout["gates"][gi].has("edge"):
		TunnelSwarm.live.nav.open_edge(int(layout["gates"][gi]["edge"]))  # (the way's open to the BETA too)


const GAPE_S := 1.1  # s


static func _gape(v: float, mi: MeshInstance3D) -> void:
	if is_instance_valid(mi):
		mi.set_instance_shader_parameter("gape", v)


## The fx "hv" (main.gd _on_fx): a: code, index, slot (HiveDefences.HV_*).
static func on_fx(a: Vector3, b: Vector3) -> void:
	var ht = Terrain.interior
	if ht == null or not (ht is HiveTunnels):
		return
	var code := int(a.x)
	var idx := int(a.y)
	if code == HiveDefences.HV_GATE_OPEN:
		if not Net.is_host() and idx >= 0 and idx < ht._gates.size() and float(ht._gates[idx]["hp"]) > 0.0:
			ht._gate_open(idx)
	elif code == HiveDefences.HV_RD_GATE:
		if Net.is_host():
			ht._gate_round(idx)
	elif code == TunnelSwings.HV_GSWING:
		if TunnelSwarm.live != null:
			TunnelSwarm.live.swings.told(idx, int(a.z))
	elif code == TunnelClaws.HV_CLAW:
		if TunnelSwarm.live != null and not Net.is_host():
			TunnelSwarm.live.claws.set_lost(idx, int(a.z))
	elif code == TunnelClaws.HV_CLAW_HIT:
		if TunnelSwarm.live != null and Net.is_host():
			TunnelSwarm.live.claws.took(idx, int(a.z) & 3, clampf(b.x, 0.0, 200.0))
	elif ht.defences != null:
		ht.defences.net_fx(code, idx, int(a.z), b)


func _dt_pulse() -> float:
	return get_process_delta_time()


## The seams' iridescent palette (shaders/hive_tunnel.gdshader opal()): violet, cyan, amber, magenta, cycling.
static func _opal(h: float) -> Color:
	var cs := [Color(0.32, 0.08, 0.85), Color(0.05, 0.75, 0.9), Color(0.85, 0.55, 0.06), Color(0.8, 0.06, 0.55)]
	var x := fposmod(h, 1.0) * 4.0
	var i := int(floor(x)) % 4
	var t := smoothstep(0.0, 1.0, x - floor(x))
	return (cs[i] as Color).lerp(cs[(i + 1) % 4], t)


func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _tris(me: Mesh) -> int:
	var t := 0
	for s in me.get_surface_count():
		var arr := me.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


## A cutscene filming in here (CutsceneStage): the machines' own lamps light it, not the camera's.
func cine_mode() -> void:
	_lamp.visible = false
	_fill.visible = false


## THE TRUNK's kit carries Meshy's texture: its shader takes it from the first mesh's own material.
func _trunk_textures(mat: ShaderMaterial, meshes: Dictionary) -> void:
	for mk in meshes:
		var me: Mesh = meshes[mk]
		var sm := me.surface_get_material(0) as BaseMaterial3D
		if sm != null and sm.albedo_texture != null:
			mat.set_shader_parameter(&"albedo_tex", sm.albedo_texture)
			if sm.normal_texture != null:
				mat.set_shader_parameter(&"normal_tex", sm.normal_texture)
			return


func _meshes(path: String) -> Dictionary:
	var out := {}
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("HiveTunnels: can't load %s" % path)
		return out
	var root := ps.instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null:
			out[String(nd.name)] = (nd as MeshInstance3D).mesh
		stack.append_array(nd.get_children())
	root.free()
	return out


func _aabb(v: Dictionary) -> AABB:
	match String(v["t"]):
		"seg":
			var a: Vector3 = v["a"]
			var b: Vector3 = v["b"]
			var r := float(v["r"])
			return AABB(a, Vector3.ZERO).expand(b).grow(r + 2.0)
		"room":
			var c: Vector3 = v["c"]
			var r := float(v["r"])
			return AABB(c - Vector3(r, 0, r), Vector3(2 * r, float(v["h"]) * 1.5, 2 * r)).grow(2.0)
		"vault":
			var c: Vector3 = v["c"]
			var e := float(v["w"]) + float(v["l"])
			return AABB(c - Vector3(e, 0, e), Vector3(2 * e, float(v["h"]), 2 * e)).grow(2.0)
		"well":
			var c: Vector3 = v["c"]
			var r := float(v["r"])
			return AABB(Vector3(c.x - r, float(v["y0"]), c.z - r), Vector3(2 * r, float(v["y1"]) - float(v["y0"]), 2 * r)).grow(2.0)
	return AABB()


func _near(p: Vector3) -> PackedInt32Array:
	return _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), PackedInt32Array())


## How far p is inside volume v (m; negative outside), and the way back in: [depth, dir]. The floor is not a wall here
## (floor_at holds the feet up); a bore's walls and crown, a chamber's wall and dome, a hall's vault and ends are.
func _inside(v: Dictionary, p: Vector3) -> Array:
	match String(v["t"]):
		"seg":
			var a: Vector3 = v["a"]
			var b: Vector3 = v["b"]
			var r := float(v["r"])
			var ab := b - a
			var hl2 := ab.x * ab.x + ab.z * ab.z
			var t := 0.0
			var c := a
			if hl2 > ab.y * ab.y:  # (a drift: its vertical slices are its sections)
				t = ((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / hl2
			else:  # (the gate's steep elbow)
				t = (p - a).dot(ab) / maxf(ab.length_squared(), 1e-6)
			# (rounded ends: the bores run on into one another; where one is closed, a cap says so)
			var tc := clampf(t, 0.0, 1.0)
			c = a + ab * tc
			var d := p - c
			# the walls' radius: rw (drawn in from the bore's, inside its lopsided bulges and wander), a taper's growing
			# or shrinking along it (r2)
			var rw := float(v.get("rw", r)) * lerpf(1.0, float(v.get("r2", r)) / r, tc)
			if v.has("fy") and not _prof.is_empty():  # (THE TRUNK: the wall's own reach at this angle, not a circle)
				rw = _prof_at(d, rw)
			return [rw - d.length(), (-d).normalized() if d.length() > 0.01 else Vector3.UP]
		"room":
			var c: Vector3 = v["c"]
			var r := float(v["r"])
			var dh := Vector2(p.x - c.x, p.z - c.z)
			var dl := dh.length()
			var top := c.y + float(v["h"]) + 0.32 * r * sqrt(maxf(0.0, 1.0 - (dl / r) * (dl / r)))
			var side := r - dl
			var up := top - p.y
			if side < up:
				return [side, Vector3(-dh.x, 0, -dh.y).normalized() if dl > 0.01 else Vector3.FORWARD]
			return [up, Vector3.DOWN]
		"vault":
			var c: Vector3 = v["c"]
			var yw := deg_to_rad(float(v["yaw"]))
			var rel := p - c
			var lx := rel.x * cos(yw) - rel.z * sin(yw)
			var lz := rel.x * sin(yw) + rel.z * cos(yw)
			var w := float(v["w"])
			var h := float(v["h"])
			var ly := maxf(p.y - c.y, 0.0)
			var rho := sqrt((lx / w) * (lx / w) + (ly / h) * (ly / h))
			var rad := (1.0 - rho) * minf(w, h)
			var along := float(v["l"]) - absf(lz)
			if along < rad:
				var axz := Vector3(sin(yw), 0, cos(yw)) * (-signf(lz))  # (back toward the middle along the hall)
				return [along, axz]
			var lin := Vector3(-lx / (w * w), -ly / (h * h), 0.0)  # (the ellipse's inward normal, hall frame)
			var dw := Vector3(lin.x * cos(yw), lin.y, -lin.x * sin(yw)).normalized()
			return [rad, dw]
		"well":
			var c: Vector3 = v["c"]
			var dh := Vector2(p.x - c.x, p.z - c.z)
			var side := float(v["r"]) - dh.length()
			var up := float(v["y1"]) - p.y
			var down := p.y - float(v["y0"]) + 40.0
			if up < side and up < down:
				return [up, Vector3.DOWN]
			if down < side:
				return [down, Vector3.UP]
			return [side, Vector3(-dh.x, 0, -dh.y).normalized() if dh.length() > 0.01 else Vector3.FORWARD]
	return [-1e9, Vector3.ZERO]


## The floor under p (the feet): the highest floor of the volumes over (x, z) that is no more than STEP above p. Off
## every floor (out of the stab: shouldn't happen, the walls hold you in), the heightmap's bed.
func floor_at(p: Vector3) -> float:
	var best := -1e9
	var lowest := 1e9
	for i in _near(p):
		var v: Dictionary = _vols[i]
		if not v["floor"]:
			continue
		var f := _floor_of(v, p)
		if f < -1e8:
			continue
		lowest = minf(lowest, f)
		if f <= p.y + STEP and f > best:
			best = f
	if best > -1e8:
		return best
	if lowest < 1e8:
		return lowest
	return Terrain.height(p.x, p.z)


## Is any floor over p (of any volume: where a chamber and a bore's mouth overlap, each has its own) within tol of p's
## height? (tests: a BETA never a level off its floor, docs/maps/hive_tunnel_swarm.md)
func floor_near(p: Vector3, tol: float) -> bool:
	for i in _near(p):
		var v: Dictionary = _vols[i]
		if not v["floor"]:
			continue
		var f := _floor_of(v, p)
		if f > -1e8 and absf(f - p.y) < tol:
			return true
	return false


func _floor_of(v: Dictionary, p: Vector3) -> float:
	match String(v["t"]):
		"seg":
			var a: Vector3 = v["a"]
			var b: Vector3 = v["b"]
			var r := float(v["r"])
			var ab := b - a
			var hl2 := ab.x * ab.x + ab.z * ab.z
			if hl2 < 1e-4:
				return -1e9
			var t := ((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / hl2
			# (each piece's floor ends square to its own axis: at a 7.5-degree bend the next one's starts turned, and a
			# wedge of no floor opened on the bend's outside, ~0.13 m for every metre out from the axis. The floor runs on
			# that far past its end: no crack)
			var over := maxf(-t, t - 1.0) * sqrt(hl2)
			if over > 0.0 and over > 0.05 + 0.14 * absf((p.x - a.x) * ab.z - (p.z - a.z) * ab.x) / sqrt(hl2):
				return -1e9
			t = clampf(t, 0.0, 1.0)
			var c := a + ab * t
			var rr := lerpf(r, float(v.get("r2", r)), t)  # (a taper: the bore's size along it)
			var lat := Vector2(p.x - c.x, p.z - c.z).length()
			if lat >= rr:
				return -1e9
			if v.has("flat"):  # (THE TRUNK's junction: across the mouth there's no wall for the floor to rise into)
				return lerpf(float(v["fy"]), float(v["fy2"]), t)
			if v.has("fy"):  # (THE TRUNK: a flat floor from fy to fy2, rising with the wall's curve at its edges)
				return maxf(lerpf(float(v["fy"]), float(v["fy2"]), t), c.y - sqrt(rr * rr - lat * lat))
			return c.y - minf(0.6 * rr, sqrt(rr * rr - lat * lat))
		"room":
			var c: Vector3 = v["c"]
			var dl := Vector2(p.x - c.x, p.z - c.z).length()
			# (a PIT chamber's floor has a hole: the shaft under it has the floor there)
			return c.y if dl < float(v["r"]) and dl >= float(v.get("hole", -1.0)) else -1e9
		"vault":
			var c: Vector3 = v["c"]
			var yw := deg_to_rad(float(v["yaw"]))
			var rel := p - c
			var lx := rel.x * cos(yw) - rel.z * sin(yw)
			var lz := rel.x * sin(yw) + rel.z * cos(yw)
			return c.y if absf(lx) < float(v["w"]) and absf(lz) < float(v["l"]) else -1e9
		"well":
			var c: Vector3 = v["c"]
			# (rf: its floor's radius where the walls are drawn in further: a pit's hole is its shaft's full width)
			return float(v["y0"]) if Vector2(p.x - c.x, p.z - c.z).length() < float(v.get("rf", v["r"])) else -1e9
	return -1e9


## THE OPEN SPACE AS DRAWN (docs/maps/hive_tunnel_swarm.md): is p in the open, not in rock? Inside a volume to the bore's
## own radius (not the walls' drawn-in rw that keeps a TSF clear of the bulges) and over its floor, short of its dome or
## crown. What rounds, shells and their bursts stop at (ray), and the BETA's own check that they never leave a bore.
func is_free(p: Vector3) -> bool:
	if _solid_rounds and in_column(p, 0.0):  # (THE TRUNK: rounds stop at what's in the way)
		return false
	for i in _near(p):
		if _free_in(_vols[i], p):
			return true
	return false


## Is p (a body this wide) in one of the halls' columns? (the BETA's way round them: TunnelNav._open_floor)
func in_column(p: Vector3, radius: float) -> bool:
	for s in _solids_near(p.x, p.z):
		if p.y < float(s["y0"]) - 2.0 or p.y > float(s["y1"]):
			continue
		var d := Vector2(p.x, p.z) - (s["c"] as Vector2)
		var rr := float(s["r"]) + radius
		if d.x * d.x + d.y * d.y < rr * rr:
			return true
	return false


func _free_in(v: Dictionary, p: Vector3) -> bool:
	match String(v["t"]):
		"seg":
			var a: Vector3 = v["a"]
			var b: Vector3 = v["b"]
			var r := float(v["r"])
			var ab := b - a
			var hl2 := ab.x * ab.x + ab.z * ab.z
			var t := 0.0
			if hl2 > ab.y * ab.y:
				t = ((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / hl2
			else:
				t = (p - a).dot(ab) / maxf(ab.length_squared(), 1e-6)
			var tc := clampf(t, 0.0, 1.0)
			var c := a + ab * tc
			var rr := r * lerpf(1.0, float(v.get("r2", r)) / r, tc)
			if v.has("fy") and not _prof.is_empty():
				rr = _prof_at(p - c, rr)
			if (p - c).length_squared() > rr * rr:
				return false
			if v.has("fy"):
				return p.y > lerpf(float(v["fy"]), float(v["fy2"]), tc) - 0.3
			return not v["floor"] or p.y > c.y - 0.6 * rr - 0.3
		"room":
			var c: Vector3 = v["c"]
			var r := float(v["r"])
			var dl := Vector2(p.x - c.x, p.z - c.z).length()
			if dl > r:
				return false
			if p.y < c.y - 0.3 and dl >= float(v.get("hole", -1.0)):
				return false
			return p.y < c.y + float(v["h"]) + 0.32 * r * sqrt(maxf(0.0, 1.0 - (dl / r) * (dl / r)))
		"vault":
			var c: Vector3 = v["c"]
			if p.y < c.y - 0.3:
				return false
			var yw := deg_to_rad(float(v["yaw"]))
			var rel := p - c
			var lx := rel.x * cos(yw) - rel.z * sin(yw)
			var lz := rel.x * sin(yw) + rel.z * cos(yw)
			var w := float(v["w"])
			var h := float(v["h"])
			var ly := maxf(p.y - c.y, 0.0)
			return absf(lz) < float(v["l"]) and (lx / w) * (lx / w) + (ly / h) * (ly / h) < 1.0
		"well":
			var c: Vector3 = v["c"]
			return Vector2(p.x - c.x, p.z - c.z).length() < maxf(float(v["r"]), float(v.get("rf", 0.0))) and p.y > float(v["y0"]) - 0.3 and p.y < float(v["y1"])
	return false


## The first rock (a wall, a floor, a ceiling, a sleeper skin) on a round's step from a to b (both world space), or INF:
## weapons.gd's rounds and shells in the stab (the heightmap is a bed far below). The step's middle and end are looked at
## (a round's step is ~18-28 m, the rock between two bores at least 10 m) and the edge found by halving.
func ray(a: Vector3, b: Vector3, real_round := false) -> Vector3:
	var hit := INF
	var hit_t := 2.0
	var hit_cp = null
	for cp in _caps:  # (the skins: a wall square across a bore's end)
		if cp["machines"]:
			continue  # (the main shaft's lip: rounds fly on out over the rim)
		var cc: Vector3 = cp["p"]
		var cn: Vector3 = cp["n"]
		var da := (a - cc).dot(cn)
		var db := (b - cc).dot(cn)
		if da >= 0.0 and db < 0.0:
			var t := da / (da - db)
			var q := a.lerp(b, t)
			if (q - cc).length() < float(cp["r"]) * 1.15 and t < hit_t:
				hit_t = t
				hit_cp = cp
	var t_free := 0.0
	var t_rock := -1.0
	for t in [0.5, 1.0]:
		if t >= hit_t:
			break
		if not is_free(a.lerp(b, t)):
			t_rock = t
			break
		t_free = t
	if t_rock < 0.0:
		if real_round and hit_t <= 1.0 and hit_cp != null and hit_cp.has("gate"):
			_gate_hit(hit_cp)
		var rq := a.lerp(b, hit_t) if hit_t <= 1.0 else Vector3.INF
		if real_round and defences != null:
			defences.round_along(a, rq if rq.is_finite() else b)
		return rq
	for _k in 7:
		var tm := 0.5 * (t_free + t_rock)
		if is_free(a.lerp(b, tm)):
			t_free = tm
		else:
			t_rock = tm
	var rr := a.lerp(b, minf(t_rock, hit_t))
	if real_round and defences != null:
		defences.round_along(a, rr)
	return rr


## The bore p is in: the largest radius among the bores (seg volumes) whose space holds p, or INF in a chamber, hall or
## shaft (anything not a bore). The BETA's size check (a Destroyer-class never in a cramped bore).
func bore_r_at(p: Vector3) -> float:
	var best := -1.0
	for i in _near(p):
		var v: Dictionary = _vols[i]
		if not _free_in(v, p):
			continue
		if String(v["t"]) != "seg":
			return INF
		var a: Vector3 = v["a"]
		var ab: Vector3 = (v["b"] as Vector3) - a
		var tc := clampf(((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / maxf(ab.x * ab.x + ab.z * ab.z, 1e-6), 0.0, 1.0)
		var r := float(v["r"])
		best = maxf(best, lerpf(r, float(v.get("r2", r)), tc))  # (a taper: its size where p is)
	return best if best > 0.0 else INF


## Props.collide's share in the stab: a machine with its feet at p, this radius and this tall, kept inside the free
## space (the union of the volumes) and off the hall's columns; the push to apply, or zero.
func collide(p: Vector3, radius: float, height: float) -> Vector3:
	var worst := Vector3.ZERO
	var worst_n := 0.0
	for h in [radius + 2.0, height * 0.55, height - radius * 0.5]:
		var q := p + Vector3(0, h, 0)
		var best := -1e9
		var dir := Vector3.ZERO
		for i in _near(q):
			var r: Array = _inside(_vols[i], q)
			if r[0] > best:
				best = r[0]
				dir = r[1]
		if best < -1e8:
			continue  # (nowhere near the stab: leave it be)
		var need := radius - best
		if need > worst_n:
			worst_n = need
			worst = dir * need
	for s in _solids_near(p.x, p.z):
		var c: Vector2 = s["c"]
		if p.y + height < float(s["y0"]) or p.y > float(s["y1"]):
			continue
		var d := Vector2(p.x, p.z) - c
		var need := float(s["r"]) + radius - d.length()
		if need > worst_n and d.length() > 0.01:
			worst_n = need
			var n2 := d.normalized()
			worst = Vector3(n2.x, 0, n2.y) * need
	# the caps: a sleeper skin across a bore, the main shaft's lip (a wall square across the bore's end)
	for cp in _caps:
		var cc: Vector3 = cp["p"]
		var cn: Vector3 = cp["n"]
		for h in [radius + 2.0, height - radius * 0.5]:
			var rel := p + Vector3(0, h, 0) - cc
			var along := rel.dot(cn)
			if along >= radius or along < -float(cp["r"]):
				continue
			if (rel - cn * along).length() > float(cp["r"]) * 1.15:
				continue
			var need := radius - along
			if need > worst_n:
				worst_n = need
				worst = cn * need
	return worst


## Tests (--tunnel-watch; QA hive_tunnels_run): the player's machine watched while it runs the stab: it must stay in
## the free space (no deeper than 2 m into a wall) and on or over a floor, and get somewhere. TUNNEL WATCH PASS / FAIL
## after 20 s.
var _watch := "--tunnel-watch" in OS.get_cmdline_user_args()
var _watch_t := 0.0
var _watch_from := Vector3.INF
var _watch_far := 0.0
var _watch_out := 0.0
var _watch_under := 0.0


func _watch_tick(dt: float) -> void:
	var pl = Game.player
	if pl == null:
		return
	_watch_t += dt
	if _watch_t < 0.5:
		return
	var p: Vector3 = pl.pos
	if _watch_from == Vector3.INF:
		_watch_from = p
	_watch_far = maxf(_watch_far, (p - _watch_from).length())
	var q := p + Vector3(0, 8.0, 0)
	var best := -1e9
	for i in _near(q):
		best = maxf(best, float(_inside(_vols[i], q)[0]))
	_watch_out = maxf(_watch_out, -best)
	_watch_under = maxf(_watch_under, floor_at(p) - p.y)
	if _watch_t >= 20.0:
		_watch = false
		var ok := _watch_out < 2.0 and _watch_under < 1.0 and _watch_far > 100.0
		LogBatch.out("TUNNEL WATCH %s: %.0f m from the start, at worst %.1f m into a wall, %.1f m under a floor" % ["PASS" if ok else "FAIL",
			_watch_far, maxf(_watch_out, 0.0), maxf(_watch_under, 0.0)])


## Tests (--tunnel-tour=DIR): a camera of its own to each named point in turn (cockpit height, then hover height), a
## screenshot and the frame rate at each, then quit. The look of a map without flying it.
var _tour_dir := ""
var _tour: Array = []
var _tour_t := -4.0
var _tour_cam: Camera3D


func _tour_tick(dt: float) -> void:
	_tour_t += dt
	if _tour_t < 1.6:
		return
	_tour_t = 0.0
	if _tour_cam == null:
		_tour_cam = Camera3D.new()
		_tour_cam.fov = 74.0
		_tour_cam.far = 8000.0
		add_child(_tour_cam)
		if not "--tunnel-tour-burrows" in OS.get_cmdline_user_args():
			var only := PackedStringArray()  # (--tunnel-tour-only=a,b: just those points)
			for u in OS.get_cmdline_user_args():
				if u.begins_with("--tunnel-tour-only="):
					only = u.substr(19).split(",")
			for nm in Terrain.zone_data.get("waypoints", {}):
				if not only.is_empty() and not String(nm) in only:
					continue
				_tour.append([String(nm), 14.0])
				_tour.append([String(nm), 70.0])
		var holes: Array = layout.get("holes", [])
		for hi in [0, 1, 2, 9]:  # (a few of the burrows, lit by a lamp at the camera)
			if hi < holes.size() and holes[hi].has("n"):
				_tour.append(["burrow%d" % hi, 0.0, _v(holes[hi]["p"]), _v(holes[hi]["n"])])
			elif hi < holes.size():  # (the voxel hive's: p the mouth, q its inside)
				_tour.append(["burrow%d" % hi, 0.0, _v(holes[hi]["p"]) + Vector3(0, float(holes[hi]["r"]) * 0.5, 0), (_v(holes[hi]["p"]) - _v(holes[hi]["q"])).normalized()])
		if bool(layout.get("solid_rounds", false)):  # (... and its defences, and a sealer shut, half drawn back and open)
			for di in [0, layout["defences"].size() - 1]:
				var df: Dictionary = layout["defences"][di]
				var dp := _v(df["p"]) + Vector3(0, float(df["h"]) * 0.6, 0)
				var off := Vector3.ZERO
				for a in 12:  # (from the most open side)
					var o2 := Vector3(cos(a * TAU / 12.0), 0.15, sin(a * TAU / 12.0))
					var hit := ray(dp + o2 * 20.0, dp + o2 * 110.0)
					var far := hit.distance_to(dp) if hit.is_finite() else 110.0
					if far > off.length():
						off = o2 * far
				_tour.append(["def%d" % di, 0.0, dp, off.normalized()])
			for st in [0.001, 0.5, 2.0]:  # (2: gone, the open one in its place)
				var gp := _v(layout["gates"][0]["closed"]["o"])
				_tour.append(["sealer%d" % int(st * 100.0), st, gp + Vector3(0, 70, 0), _v(layout["gates"][0]["closed"]["z"]).normalized(), 150.0])
	else:
		var nm0: String = _tour[0][0]
		var img := get_viewport().get_texture().get_image()
		img.save_png(_tour_dir.path_join("%s_%d.png" % [nm0, int(_tour[0][1])]))
		LogBatch.out("TUNNEL TOUR %s at %d m: %d fps" % [nm0, int(_tour[0][1]), Engine.get_frames_per_second()])
		_tour.pop_front()
	if _tour.is_empty():
		get_tree().quit()
		return
	if (_tour[0] as Array).size() > 2:
		var hp: Vector3 = _tour[0][2]
		var lens := 260.0
		var cp := hp + (_tour[0][3] as Vector3) * (float(_tour[0][4]) if (_tour[0] as Array).size() > 4 else 62.0) + Vector3(9, 4, 16)
		if String(_tour[0][0]).begins_with("sealer"):
			_gape(minf(float(_tour[0][1]), 1.0), _gates[0]["closed"])
			(_gates[0]["closed"] as Node3D).visible = float(_tour[0][1]) < 1.5
			if _gates[0]["open"] != null:
				(_gates[0]["open"] as Node3D).visible = float(_tour[0][1]) > 1.5
			lens = 420.0
		_tour_cam.current = true
		_tour_cam.global_position = Game.to_render(cp)
		_tour_cam.look_at(Game.to_render(hp))
		if _tour_cam.get_child_count() == 0:
			var lamp := OmniLight3D.new()
			lamp.omni_range = 260.0
			lamp.light_energy = 6.0
			_tour_cam.add_child(lamp)
		(_tour_cam.get_child(0) as OmniLight3D).omni_range = lens
		return
	var wp: Dictionary = Terrain.zone_data["waypoints"][_tour[0][0]]
	_tour_cam.current = true
	_tour_cam.global_position = Game.to_render(Vector3(float(wp["x"]), float(wp["y"]) + float(_tour[0][1]), float(wp["z"])))
	_tour_cam.rotation_degrees = Vector3(-4.0, float(wp["yaw"]), 0.0)


## Tests (--cockpit-plate=PNG): the real cockpit on a magenta nothing, no tunnel, no HUD, for keying over a film's cockpit shot.
var _plate := ""
var _plate_t := 0.0


func _plate_tick(dt: float) -> void:
	_plate_t += dt
	if _plate_t < 14.0:
		return
	for c in get_children():
		if c is Node3D:
			(c as Node3D).visible = false
	var main := get_tree().current_scene
	if main != null and main.get("hud") != null:
		main.hud.visible = false
	if _env != null:
		_env.background_mode = Environment.BG_COLOR
		_env.background_color = Color(1, 0, 1)
		_env.fog_enabled = false
		_env.glow_enabled = false
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(1, 1, 1)
		_env.ambient_light_energy = 0.55
		_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if _plate_t > 14.6:
		get_viewport().get_texture().get_image().save_png(_plate)
		get_tree().quit()


func _process(dt: float) -> void:
	var t0_ := Hitch.t()  # (--cpuprof / --hitchlog / the benchmark: its own section)
	if _tour_dir == "" and not get_tree().root.has_meta("tour_off"):
		get_tree().root.set_meta("tour_off", true)
		for u in OS.get_cmdline_user_args():
			if u.begins_with("--tunnel-tour="):
				_tour_dir = u.substr(14)
				DirAccess.make_dir_recursive_absolute(_tour_dir)
			elif u.begins_with("--cockpit-plate="):
				_plate = u.substr(16)
			elif u == "--tunnel-path-test":
				_navtest_t = 0.0
	if _plate != "":
		if not _hidden:
			_hide_outside()
		_plate_tick(dt)
		return
	if _navtest_t >= 0.0:
		_nav_test(dt)
	if "--tunnel-swarm-check" in OS.get_cmdline_user_args():
		_swarm_check(dt)
	if _lead_speed < 0.0:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--tunnel-lead="):
				_lead_speed = float(a.substr(14))
		if _lead_speed < 0.0:
			_lead_speed = 0.0
	if _lead_speed > 0.0:
		_lead_test(dt)
	if _tour_dir != "":
		_tour_tick(dt)
	if _watch:
		_watch_tick(dt)
	if not _hidden:
		_hide_outside()
	_sections_tick(dt)
	# (the core's cavern: the air's thin in there, you can see across it)
	if layout.has("core_room") and Game.player != null:
		var cr: Dictionary = layout["core_room"]
		var cc := _v(cr["c"])
		var inside := Vector2(Game.player.pos.x - cc.x, Game.player.pos.z - cc.z).length() < float(cr["r"]) and absf(Game.player.pos.y - cc.y) < 2000.0
		_fog = 0.00012 if inside else float(layout["look"].get("fog", FOG_DENSITY))
	# (re-applied only when something else has changed them: setting an Environment's fields every frame pushes its
	# whole state to the renderer every frame)
	if _env != null and (not is_equal_approx(_env.fog_density, _fog) or _env.fog_light_color != FOG_COL or _env.background_mode != Environment.BG_COLOR
			or not is_equal_approx(_env.ambient_light_energy, _ambient) or not _env.fog_enabled):
		_env.background_mode = Environment.BG_COLOR
		_env.background_color = Color(0.006, 0.006, 0.007)
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(0.5, 0.52, 0.56)
		_env.ambient_light_energy = _ambient
		_env.fog_enabled = true
		_env.fog_light_color = FOG_COL
		_env.fog_light_energy = 1.0
		_env.fog_sun_scatter = 0.0
		_env.fog_density = _fog
		_env.fog_sky_affect = 1.0
		_env.fog_height_density = 0.0
		_env.fog_aerial_perspective = 0.0
	if _sun != null and _sun.visible:
		_sun.visible = false
	# the TSF's lamps: along the view (the sensor head's), lighting what you look at; a fill round the machine
	# the deep chambers' few lights: tinted with the seams' drifting colours, breathing slowly (cheap: a handful)
	_clock += _dt_pulse()
	for pl_ in _pulsing:
		var ph: float = pl_[2]
		var br := 0.5 + 0.5 * sin(_clock * 0.55 + ph + 0.7 * sin(_clock * 0.23 + ph))
		(pl_[0] as OmniLight3D).light_energy = float(pl_[1]) * (0.6 + 0.9 * br * br)
		(pl_[0] as OmniLight3D).light_color = Color(0.8, 0.82, 0.86).lerp(_opal(ph * 0.13 + _clock * 0.018), 0.55)
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null and _lamp != null:
		var cb := cam.global_transform.basis.orthonormalized()
		_lamp.global_transform = Transform3D(cb, cam.global_position + cb.y * 2.5 + cb.z * 1.0)
		Weapons.TsfOs.dim([_lamp, _fill])  # (LIGHTS OFF at the TSF OS)
	var pl = Game.player
	if pl != null and _fill != null:
		_fill.global_position = Game.to_render(pl.pos + Vector3(0, 10.0, 0))
	Hitch.lap("hive_tunnels", t0_)


## No sky, no sun, no terrain, no weather in the stab (looked up once the mission's world exists).
func _hide_outside() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	for c in vp.get_children():
		if c is WorldEnvironment:
			_env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D:
			_sun = c
		elif c is Weather or (c.get_script() != null and String(c.get_script().resource_path).ends_with("terrain_view.gd")):
			(c as Node3D).visible = false
			_hidden = true
		elif c is SkyStyle:
			(c as Node3D).visible = false  # (its clouds and far backdrops)
	if _env != null:
		_env.glow_enabled = true
		_env.glow_intensity = 0.4  # (the gate's daylight only: nothing else in here is bright enough to bloom)
		_env.glow_bloom = 0.02
		_env.glow_hdr_threshold = 1.1
