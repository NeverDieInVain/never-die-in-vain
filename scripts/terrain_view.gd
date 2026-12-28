extends Node3D
## Draws the ground as nested rings of grid (a geometry clipmap) that follow the camera.
## Heights come from the shader, so the meshes are flat grids built once.

const LEVELS := 7
const CELLS := 96  # cells per side of each ring
const BASE_SPACING := 4.0
const HOLE := 44  # inner hole in cells (4 less than the finer ring, so rings overlap rather than crack: each ring snaps to
## its own 2-cell grid, so a finer ring sits up to one coarse cell off centre in its hole; with 46 its edge could meet
## the hole's edge exactly and the sky showed through in pale straight lines from high up: the Hive's "LOD seam")

var rings: Array[MeshInstance3D] = []
var spacing: Array[float] = []
var _gpu_prof := "--prof" in OS.get_cmdline_user_args()
var sea: Sea  # the zone's sea (null: it has none)
var _gpu_acc := 0.0
var _gpu_n := 0


func _ready() -> void:
	add_to_group(&"terrain_view")  # (Props: TREES PAINTERLY's canopy handoff, set_canopy)
	var shader := load("res://shaders/terrain.gdshader") as Shader
	var ground_tex := _ground_texture()
	var detail_tex := _detail_texture()
	_ground_tex = ground_tex
	for k in LEVELS:
		var s := BASE_SPACING * pow(2.0, k)
		var mi := MeshInstance3D.new()
		mi.mesh = _grid(s, 0 if k == 0 else HOLE)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("ground_lin", ground_tex)
		mat.set_shader_parameter("detail_tex", detail_tex)
		mat.set_shader_parameter("level_drop", 0.0 if k == 0 else s * 0.006)
		mat.set_shader_parameter("normal_step", maxf(s, 6.0))
		mat.set_shader_parameter("ring_s", s)
		mat.set_shader_parameter("ring_half", CELLS * s * 0.5)
		mat.set_shader_parameter("morph_on", 1.0 if k < LEVELS - 1 and not "--terrain-morph=off" in OS.get_cmdline_user_args() else 0.0)
		_zone_params(mat)
		mi.material_override = mat
		mi.custom_aabb = AABB(Vector3(-CELLS * s, -100.0, -CELLS * s), Vector3(CELLS * s * 2.0, 1400.0, CELLS * s * 2.0))  # (zones reach ~1,050 m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		rings.append(mi)
		spacing.append(s)
	if Terrain.has_sea():
		sea = Sea.new()  # (scripts/sea.gd: the water surface and its splashes)
		sea.name = "Sea"
		add_child(sea)
		sea.setup(detail_tex)
	if _gpu_prof:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(_dt: float) -> void:
	if not _gpu_prof:
		return
	var vp := get_viewport().get_viewport_rid()
	_gpu_acc += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_gpu_n += 1
	if _gpu_n >= 120:
		LogBatch.out("PROF world viewport GPU %.2fms" % (_gpu_acc / _gpu_n))
		_gpu_acc = 0.0
		_gpu_n = 0


## The zone's own look: its map (fields, water, forest) and the airfield's runway and apron.
func _zone_params(mat: ShaderMaterial) -> void:
	_hive_tiles(mat)
	_dust_tiles(mat)
	var zd: Dictionary = Terrain.zone_data
	mat.set_shader_parameter("zone_lin", Terrain.map_texture)
	if Terrain.has_sea():
		mat.set_shader_parameter("sea_level", Terrain.sea_level)
	if zd.has("road_z"):
		mat.set_shader_parameter("road_z", Vector2(float(zd["road_z"][0]), float(zd["road_z"][1])))
	mat.set_shader_parameter("road_city", 1.0 if String(zd.get("road_style", "")) == "city" else 0.0)  # (terrain_pl.gdshader)
	mat.set_shader_parameter("city_green", 1.0 if String(zd.get("city_ground", "")) == "grass" else 0.0)  # (and terrain.gdshader; Terrain._town_city)
	for f in zd.get("features", []):
		if f is Dictionary and String(f.get("type", "")) == "gallery" and f.has("level"):
			# (THE SEAWALL's launch tubes: the hill hidden behind their portal's face, where the bores' mouths run through it)
			var out := deg_to_rad(float(f.get("yaw", 90.0)))
			var tin := -Vector2(sin(out), -cos(out))
			var lv := float(f["level"])
			mat.set_shader_parameter("cut_a", Vector4(float(f["c"][0]), float(f["c"][1]), tin.x, tin.y))
			mat.set_shader_parameter("cut_b", Vector4(66.0, 72.0, lv - 15.0, lv + 70.0))  # (just round the eight bores: the rock patch over it, seawall_tubes.py CORE)
			if SeawallSite.hangar:
				# (THE BOX HANGAR: only what its frame, lip and roof cap cover: the hill shown again over the lintel and under the lip)
				mat.set_shader_parameter("cut_b", Vector4(66.0, 72.0, lv + SeawallHangar.LIP_Y - 3.5, lv + SeawallHangar.FRAME_T - 0.3))
	if zd.has("base"):
		var rw: Dictionary = zd["base"]["runway"]
		mat.set_shader_parameter("runway", Vector4(float(rw["x"]), float(rw["z0"]), float(rw["z1"]), float(rw["half_width"])))
		var ap: Array = zd["base"]["apron"]
		mat.set_shader_parameter("apron", Vector4(float(ap[0]), float(ap[1]), float(ap[2]), float(ap[3])))


## GROUND (graphics layer 1; Game.GFX "ground", main.gd _apply_quality): 0 CLASSIC, 1 PAINTERLY:
## CLASSIC's layout (the same zone-map areas in the same places) repainted with the hand-painted,
## colour-calibrated swatches, soft organic blends between them (shaders/terrain_pl.gdshader).
## FARM FIELDS (part of PAINTERLY; --fields=off for A/B tests): the field patchwork on only part of the
## zone's farmland, farmsteads' dressing and farm items round it (scripts/farm_land.gd: the layout and
## its one tunable, FarmLand.FARM_SHARE; scripts/farm_items.gd; shaders/farm_land.gdshaderinc).
static var fields_on := not "--fields=off" in OS.get_cmdline_user_args()
var ground := 0
var _ground_tex: Texture2D
var _mats_classic: Array[ShaderMaterial] = []
var _patch_rings: Array[MeshInstance3D] = []
var _mats_pl: Array[ShaderMaterial] = []  # (built the first time PAINTERLY shows)


## The rings' materials: CLASSIC's (shaders/terrain.gdshader, untouched) or PAINTERLY's
## (shaders/terrain_pl.gdshader: its own shader, so CLASSIC is byte-identical and costs nothing extra;
## the painted textures, the land use and the shader are loaded / baked only once it's picked).
func set_ground(level: int) -> void:
	if _mats_classic.is_empty():
		for mi in rings:
			_mats_classic.append(mi.material_override as ShaderMaterial)
	if SimDeck.on:
		_sim_deck()  # (Kurenai's simulator: the holodeck grid, whatever GROUND is set to)
		return
	# The test patch: only while GROUND is CLASSIC (then PAINTERLY inside the square, an overlay). With
	# GROUND PAINTERLY picked, the whole map is painted already: one terrain, no overlay (the overlay
	# draws the ground twice, and from height the coarse rings could show through it).
	var pt := ground_patch() if level == 0 else Vector4(0.0, 0.0, 0.0, -1.0)
	if pt.w > 0.0:
		level = 1
	ground = level
	if ground > 0 and _mats_pl.is_empty():
		_build_pl()
		if lit:
			set_lit(true)
	for k in rings.size():
		rings[k].material_override = _mats_pl[k] if ground > 0 and pt.w <= 0.0 else _mats_classic[k]
	_set_foliage(ground > 0 and grass_on, pt)
	FarmItems.set_on(ground > 0 and fields_on)  # (FARM FIELDS' farm items: built the first time)
	preload("res://scripts/defence_meshes.gd").trench_sync(self)  # (THE TRENCHES: CLASSIC or PAINTERLY as the ground)
	# The test patch: PAINTERLY only inside a square, CLASSIC round it (an overlay copy of each ring).
	for o in _patch_rings:
		o.queue_free()
	_patch_rings.clear()
	if ground > 0 and pt.w > 0.0:
		for k in rings.size():
			var mat := _mats_pl[k].duplicate() as ShaderMaterial
			mat.set_shader_parameter("patch", pt)
			var o := MeshInstance3D.new()
			o.mesh = rings[k].mesh
			o.material_override = mat
			o.extra_cull_margin = rings[k].extra_cull_margin
			o.cast_shadow = rings[k].cast_shadow
			rings[k].add_child(o)
			_patch_rings.append(o)


## GROUND PAINTERLY's grass tufts and bushes (shaders/ground_foliage.gdshader): [kind, cell m, grid,
## reach m, solid (a mesh: the bushes, _bush_mesh)]. Two draws; placed on the GPU in a cone ahead of the camera (ground_foliage.gdshader): the
## grid's span (cell x grid) covers ~1.1 x the reach.
const FOLIAGE := [[0, 1.2, 112, 95.0, false], [1, 4.0, 64, 190.0, true], [2, 0.45, 112, 22.0, false], [3, 4.0, 140, 500.0, false]]
const FOLIAGE_LAYER := 1 << 4  # (MissionStyle.CLUTTER_LAYER: the main sensor and the chase view)
var _foliage: Array[MultiMeshInstance3D] = []


## VEGETATION (Game.GFX "trees": 2 / 2.6 / 3.5 km of trees) scales how far the grass and bushes reach:
## 60 / 80 / 100% (main.gd _apply_quality).
var foliage_k := 1.0


## THE SIMULATOR DECK (scripts/sim_deck.gd): each ring painted with shaders/sim_deck_ground.gdshader (the
## same heights, the same rings), no grass or bushes, no farm items, no PAINTERLY test patch.
var _mats_sim: Array[ShaderMaterial] = []

func _sim_deck() -> void:
	if _mats_sim.is_empty():
		var sh := load("res://shaders/sim_deck_ground.gdshader") as Shader
		for k in rings.size():
			var src := _mats_classic[k]
			var m := ShaderMaterial.new()
			m.shader = sh
			for pn in ["ring_s", "ring_half", "morph_on", "level_drop", "normal_step", "sun_dir"]:
				m.set_shader_parameter(pn, src.get_shader_parameter(pn))
			_mats_sim.append(m)
	for k in rings.size():
		rings[k].material_override = _mats_sim[k]
	for o in _patch_rings:
		o.queue_free()
	_patch_rings.clear()
	for mmi in _foliage:
		mmi.visible = false
	FarmItems.set_on(false)


func set_foliage_reach(trees_far: float) -> void:
	foliage_k = clampf(remap(trees_far, 2000.0, 3500.0, 0.6, 1.0), 0.5, 1.0)
	for i in _foliage.size():
		(_foliage[i].material_override as ShaderMaterial).set_shader_parameter("reach", float(FOLIAGE[i][3]) * foliage_k)
		(_foliage[i].material_override as ShaderMaterial).set_shader_parameter("near_reach", float(FOLIAGE[1][3]) * foliage_k)


## GRASS (Game.GFX "grass"; the Developer 2026-10-13: too much pop-in for this game, OFF by default):
## the 3D tufts, bushes, blades and far bush cards over GROUND PAINTERLY.
var grass_on := false


func set_grass(on: bool) -> void:
	grass_on = on
	_set_foliage(ground > 0 and grass_on, ground_patch() if ground == 0 else Vector4(0.0, 0.0, 0.0, -1.0))


func _set_foliage(on: bool, pt: Vector4) -> void:
	on = on and not "--ground-foliage=off" in OS.get_cmdline_user_args()  # (benches)
	if on and _foliage.is_empty():
		_make_foliage()
	var only := ""  # (benches: --ground-foliage=tufts | bushes)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ground-foliage="):
			only = a.get_slice("=", 1)
	for i in _foliage.size():
		var mmi := _foliage[i]
		mmi.visible = on and (only == "" or (only == "tufts") == (i == 0 or i == 2)) and not (i == 3 and "--ground-farbush=off" in OS.get_cmdline_user_args())
		(mmi.material_override as ShaderMaterial).set_shader_parameter("patch", pt)


func _make_foliage() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in [0.0, PI * 0.5]:
		var d := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var q := [-d, d, d + Vector3.UP, -d + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	var card_mesh := st.commit()
	var st1 := SurfaceTool.new()  # (the far bushes: one quad, turned to the camera in the shader)
	st1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q1 := [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)]
	var uv1 := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	for i in [0, 1, 2, 0, 2, 3]:
		st1.set_uv(uv1[i])
		st1.add_vertex(q1[i])
	var far_mesh := st1.commit()
	var bush := _bush_mesh()
	var shader := load("res://shaders/ground_foliage.gdshader") as Shader
	var cards := load("res://assets/props/painterly_cards.png") as Texture2D
	var pm := _mats_pl[0]
	for spec in FOLIAGE:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("kind", int(spec[0]))
		m.set_shader_parameter("cell", float(spec[1]))
		m.set_shader_parameter("grid", int(spec[2]))
		m.set_shader_parameter("reach", float(spec[3]) * foliage_k)
		m.set_shader_parameter("cards", cards)
		m.set_shader_parameter("cards2", load("res://assets/props/painterly_tufts2.png") as Texture2D)
		m.set_shader_parameter("solid", bool(spec[4]))
		m.set_shader_parameter("blades", int(spec[0]) == 2)
		m.set_shader_parameter("near_reach", float(FOLIAGE[1][3]) * foliage_k)
		for u in ["paint_tex", "road_z", "runway", "apron", "sea_level", "sun_dir", "light_tint", "wet"]:
			var v = pm.get_shader_parameter(u)
			if v != null:
				m.set_shader_parameter(u, v)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bush if bool(spec[4]) else (_blade_mesh() if int(spec[0]) == 2 else (far_mesh if int(spec[0]) == 3 else card_mesh))
		mm.instance_count = int(spec[2]) * int(spec[2])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-1.0e6, -1.0e5, -1.0e6), Vector3(2.0e6, 2.0e5, 2.0e6))
		mmi.layers = FOLIAGE_LAYER
		add_child(mmi)
		_foliage.append(mmi)


## A painted bush (ground_foliage.gdshader's solid path): a cluster of five painted bush cards, three
## upright at 60 degrees and two tipped 50 degrees across them (so it reads from above), unit-sized (x,
## z -0.5..0.5, y 0..1). The normals point out from the clump's heart (one soft ball of leaves, as an
## anime bush is lit); UV.y is 1 at the foot (the wind's sway, the root's shade).
func _bush_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heart := Vector3(0.0, 0.4, 0.0)
	var quads := [[0.0, 0.0], [PI / 3.0, 0.0], [2.0 * PI / 3.0, 0.0], [PI / 6.0, 0.87], [PI / 6.0 + PI / 2.0, 0.87]]
	for q in quads:
		var yaw: float = q[0]
		var tilt: float = q[1]
		var side := Vector3(cos(yaw), 0.0, sin(yaw)) * 0.5
		var up := Vector3(0.0, 1.0, 0.0).rotated(side.normalized(), tilt)
		var foot := Vector3(0.0, 0.0, 0.0) if tilt == 0.0 else Vector3(0.0, 0.18, 0.0) - up * 0.35
		var hgt := 1.0 if tilt == 0.0 else 0.9
		var c := [foot - side, foot + side, foot + side + up * hgt, foot - side + up * hgt]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = c[i]
			st.set_normal((p - heart).normalized())
			st.set_uv(uv[i])
			st.add_vertex(p)
	return st.commit()


## The blade carpet (kind 2): nine painted blades in a tuft half a metre across, each tapering in two
## segments and leaning out a little (3 triangles a blade). UV.y is 1 at the root.
func _blade_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2929
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 9:
		var at := Vector3(rng.randf_range(-0.45, 0.45), 0.0, rng.randf_range(-0.45, 0.45))
		var yaw := rng.randf() * TAU
		var side := Vector3(cos(yaw), 0.0, sin(yaw)) * rng.randf_range(0.025, 0.04)
		var lean := Vector3(-sin(yaw), 0.0, cos(yaw)) * rng.randf_range(0.05, 0.25)
		var h := rng.randf_range(0.6, 1.0)
		var m := at + Vector3(0.0, h * 0.55, 0.0) + lean * 0.35
		var tipp := at + Vector3(0.0, h, 0.0) + lean
		var v := [at - side, at + side, m + side * 0.6, m - side * 0.6, tipp]
		var uvy := [1.0, 1.0, 0.45, 0.45, 0.0]
		for i in [0, 1, 2, 0, 2, 3, 3, 2, 4]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, uvy[i]))
			st.add_vertex(v[i])
	return st.commit()


## TREES PAINTERLY (Props._pl_ranges): where its far tree cards dissolve (x .. y m) the painted forest
## canopy deepens to the tone of the tree masses (z: how much; 0 off, TREES CLASSIC), so the forest reads
## the same as the trees thin out into it.
var _canopy := Vector3.ZERO


func set_canopy(v: Vector3) -> void:
	_canopy = v
	for m in _mats_pl:
		m.set_shader_parameter("canopy_far", v)
	for o in _patch_rings:
		(o.material_override as ShaderMaterial).set_shader_parameter("canopy_far", v)


## The blade carpet only near the ground (on foot, landed, hovering low): flying, it isn't drawn.
const BLADES_BELOW := 9.0
var _no_blades := "--ground-blades=off" in OS.get_cmdline_user_args()  # (benches)


## The GROUND test patch (the Developer: see the new ground on a small square first): x, z, half size
## in metres, w 1 when on. From --ground-patch=x,z,half or a debug scene's "ground_patch"
## (Engine meta "ground_patch"). Off: w -1.
static func ground_patch() -> Vector4:
	for a in OS.get_cmdline_user_args():
		if a == "--ground-patch=off":  # (benches: the whole map, even in the patch's scene)
			return Vector4(0.0, 0.0, 0.0, -1.0)
		if a.begins_with("--ground-patch="):
			var v := a.substr(15).split(",")
			if v.size() >= 3:
				return Vector4(float(v[0]), float(v[1]), float(v[2]), 1.0)
	if Engine.has_meta("ground_patch"):
		return Engine.get_meta("ground_patch")
	return Vector4(0.0, 0.0, 0.0, -1.0)


## FARM FIELDS' land use for things placed on the ground (GroundDetail: rocks, fences, clutter): true on
## a farmed plot, its boundary (dikes, hedgerows, ditches) or a farm track; false on the open land, the
## fallow and the meadow round the districts (FarmLand.landuse_at has the detail: OPEN, FALLOW, FIELD,
## PADDY, EDGE, TRACK). With the fields off, the zone map's farmland, as the ground then paints it.
func landuse_at(x: float, z: float) -> bool:
	if not fields_on or not FarmLand.active():
		return Terrain.zone_at(x, z).g > 0.45
	var k := FarmLand.landuse_at(x, z)
	return k == FarmLand.FIELD or k == FarmLand.PADDY or k == FarmLand.EDGE or k == FarmLand.TRACK


## THE FRONT (part of GROUND PAINTERLY; scripts/front_band.gd, shaders/front_band.gdshaderinc): the
## war-torn band along the line. --front-band=off (no line at all) and set_front (the A/B grabs' live
## switch: MissionStyle's front_on / front_off).
var front_on := true


func set_front(on: bool) -> void:
	front_on = on
	for m in _mats_pl:
		m.set_shader_parameter("fb_on", 1.0 if on else 0.0)
	for o in _patch_rings:
		(o.material_override as ShaderMaterial).set_shader_parameter("fb_on", 1.0 if on else 0.0)
	if Props._pl_mat_live:
		Props._pl_mat_live.set_shader_parameter("fb_on", 1.0 if on else 0.0)
	preload("res://scripts/defence_meshes.gd").trench_sync(self)


func _front_params(mats: Array) -> void:
	var fp := FrontBand.params()
	for mat in mats:
		mat.set_shader_parameter("fb_pts", fp[0])
		mat.set_shader_parameter("fb_cum", fp[1])
		mat.set_shader_parameter("fb_k", fp[2])
		mat.set_shader_parameter("fb_deep", FrontBand.deep)
		mat.set_shader_parameter("fb_on", 1.0 if front_on else 0.0)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--front-dbg="):  # (timing: parts of the band off, front_band.gdshaderinc fb_dbg)
				mat.set_shader_parameter("fb_dbg", int(a.substr(12)))


## FARM FIELDS on / off live (benches and A/B grabs: MissionStyle's fields_on / fields_off).
func set_fields(on: bool) -> void:
	fields_on = on
	_farm_params(_mats_pl)
	for o in _patch_rings:
		_farm_params([o.material_override as ShaderMaterial])
	FarmItems.set_on(ground > 0 and fields_on)


func _farm_params(mats: Array) -> void:
	var fields := fields_on and FarmLand.ensure()
	for mat in mats:
		mat.set_shader_parameter("farm_on", 1.0 if fields else 0.0)
		if fields:
			var fp := FarmLand.params()
			mat.set_shader_parameter("farm_lu", FarmLand.texture)
			mat.set_shader_parameter("farm_lu_lin", FarmLand.texture)
			mat.set_shader_parameter("farm_k", fp[0])
			mat.set_shader_parameter("farm_use", fp[1])


func _build_pl() -> void:
	var shader := load("res://shaders/terrain_pl.gdshader") as Shader
	if "--cliff-strata" in OS.get_cmdline_user_args():  # (CLIFF STRATA, a trial for the Developer 2026-12-09: OFF by default)
		var cs := Shader.new()
		cs.code = "#define CLIFF_STRATA
" + shader.code
		shader = cs
		LogBatch.out("TERRAIN CLIFF STRATA on (a trial: --cliff-strata)")
	_pl_shader = shader
	var paint_tex := load("res://assets/terrain/painterly_ground.png") as Texture2D  # (tools/make_painterly_atlas.py)
	var swatch := load("res://assets/terrain/painterly_swatches.png")  # (a Texture2DArray: tools/style/make_ground_textures.py)
	var smooth_tex := _ground_texture(true)
	var tarmac := load("res://assets/terrain/painterly_tarmac.png") as Texture2D
	var concrete := load("res://assets/terrain/painterly_concrete.png") as Texture2D
	var road_crk := load("res://assets/terrain/painterly_road_cracks.png") as Texture2D
	for k in rings.size():
		var c := _mats_classic[k]
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("ground_lin", smooth_tex)
		mat.set_shader_parameter("blade_tex", load("res://assets/props/detail_blades.png"))
		mat.set_shader_parameter("level_drop", c.get_shader_parameter("level_drop"))
		mat.set_shader_parameter("normal_step", c.get_shader_parameter("normal_step"))
		for u in ["ring_s", "ring_half", "morph_on"]:
			mat.set_shader_parameter(u, c.get_shader_parameter(u))
		_zone_params(mat)
		mat.set_shader_parameter("paint_tex", paint_tex)
		mat.set_shader_parameter("swatch", swatch)
		if Terrain.zone_data.has("mountain"):  # (THE MOUNTAIN PAINT's textures: only where a zone asks for it)
			mat.set_shader_parameter("mtn_rock", load("res://assets/terrain/mountain_rock.png"))
			mat.set_shader_parameter("mtn_scree", load("res://assets/terrain/mountain_scree.png"))
		mat.set_shader_parameter("canopy_far", _canopy)
		mat.set_shader_parameter("relief", load("res://assets/terrain/painterly_relief.png"))  # (RELIEF)
		mat.set_shader_parameter("relief_on", 1.0 if relief_on else 0.0)
		mat.set_shader_parameter("cliff_k", 1.0)  # (CLIFF STRATA: only compiled in with --cliff-strata, above)
		mat.set_shader_parameter("tarmac_tex", tarmac)  # (ROAD v2: tools/style/make_road_textures.py)
		mat.set_shader_parameter("concrete_tex", concrete)  # (the airfield apron: make_road_textures.py concrete())
		mat.set_shader_parameter("road_crk", road_crk)
		mat.set_shader_parameter("water_tex", load(Sea.WATER_TEX))  # (WATER v2: the rivers, shaders/water.gdshaderinc)
		mat.set_shader_parameter("water_q", Sea.water_q)
		_mats_pl.append(mat)
	_farm_params(_mats_pl)
	_front_params(_mats_pl)
	if not _look.is_empty():
		_look_mats(_mats_pl, _look[0], _look[1], _look[2], _look[3])


## LIT GROUND (Game.GFX "litground"; the Developer 2026-11-12: "the ground takes part in lighting"): GROUND
## PAINTERLY's rings drawn by shaders/terrain_pl.gdshader compiled with LIT_GROUND (made here from its code, so the
## one file stays the one source): the same colour, carried through the engine's lighting so SSAO / SSIL, the
## world's lights and the sun's shadows reach the ground. GPU only: the same meshes, draws and materials (only
## their shader swapped); follow() keeps the scene's ambient in its uniform (a compare a frame).
var lit := false
var _pl_shader: Shader
var _lit_shader: Shader
var _lit_amb := Color(-1, -1, -1)


func set_lit(on: bool) -> void:
	lit = on
	if _mats_pl.is_empty():
		return
	if on and _lit_shader == null:
		_lit_shader = Shader.new()
		_lit_shader.code = "#define LIT_GROUND
" + _pl_shader.code
	var sh := _lit_shader if on else _pl_shader
	for m in _mats_pl:
		if m.shader != sh:
			m.shader = sh
		m.set_shader_parameter("lit_share", EnvFx.lit_share())
	for o in _patch_rings:
		var pm := o.material_override as ShaderMaterial
		if pm.shader != sh:
			pm.shader = sh
	_lit_amb = Color(-1, -1, -1)
	_sync_amb()
	preload("res://scripts/defence_meshes.gd").trench_sync(self)


func _sync_amb() -> void:
	var w := get_world_3d()
	var env := w.environment if w else null
	if env == null:
		return
	var c := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	if c == _lit_amb:
		return
	_lit_amb = c
	for m in _mats_pl:
		m.set_shader_parameter("lit_amb", Vector3(c.r, c.g, c.b))
	for o in _patch_rings:
		(o.material_override as ShaderMaterial).set_shader_parameter("lit_amb", Vector3(c.r, c.g, c.b))
	preload("res://scripts/defence_meshes.gd").trench_sync(self)


## WATER QUALITY (WATER v2, shaders/water.gdshaderinc; main.gd _apply_quality: Sea.quality_for_gfx, MODEL DETAIL
## POTATO / LOW 0): the sea (no displacement, one ripple read at 0) and GROUND PAINTERLY's rivers alike.
func set_water_quality(q: float) -> void:
	Sea.water_q = q
	if sea != null:
		sea.set_quality(q)
	for m in _mats_pl:
		m.set_shader_parameter("water_q", q)


## RELIEF (part of GROUND PAINTERLY): the painted ground's fake 3D, its swatches' relief lit by the
## sun (shaders/terrain_pl.gdshader, assets/terrain/painterly_relief.png from
## tools/style/make_ground_relief.py). On with GROUND PAINTERLY; --ground-relief=off for A/B tests
## (and set_relief, the benches' live switch).
var relief_on := not "--ground-relief=off" in OS.get_cmdline_user_args()


func set_relief(on: bool) -> void:
	relief_on = on
	for m in _mats_pl:
		m.set_shader_parameter("relief_on", 1.0 if on else 0.0)
	for o in _patch_rings:
		(o.material_override as ShaderMaterial).set_shader_parameter("relief_on", 1.0 if on else 0.0)


var _style = null  # MissionStyle (PAINTED): its clutter is lit as the ground is
var _look := []  # the last set_look (a style built later catches up)


func add_style_look(style) -> void:
	_style = style
	if not _look.is_empty():
		style.set_look(_look[0], _look[1], _look[2])


## Weather (Weather.apply): sun direction, light colour, rain-darkening, the sky water reflects.
func set_look(sun_dir: Vector3, tint: Color, wet: float, sky: Color) -> void:
	_look = [sun_dir, tint, wet, sky]
	if _style:
		_style.set_look(sun_dir, tint, wet)
	var mats: Array[ShaderMaterial] = []
	for mi in rings:
		mats.append(mi.material_override as ShaderMaterial)
	for m in _mats_classic + _mats_pl:
		if not m in mats:
			mats.append(m)
	_look_mats(mats, sun_dir, tint, wet, sky)
	for mmi in _foliage:
		var fm := mmi.material_override as ShaderMaterial
		fm.set_shader_parameter("sun_dir", sun_dir)
		fm.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		fm.set_shader_parameter("wet", wet)
	if sea != null:
		sea.set_look(sun_dir, tint, sky)
	Props.tree_look(sun_dir, tint, wet)  # (TREES PAINTERLY: lit the same way)
	GroundDetail.look(sun_dir, tint, wet)  # (GROUND DETAIL: lit as the ground)
	preload("res://scripts/defence_meshes.gd").trench_sync(self)  # (THE TRENCHES: drawn as the ground)


func _look_mats(mats: Array[ShaderMaterial], sun_dir: Vector3, tint: Color, wet: float, sky: Color) -> void:
	for mat in mats:
		mat.set_shader_parameter("sun_dir", sun_dir)
		mat.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		mat.set_shader_parameter("wet", wet)
		mat.set_shader_parameter("sky_col", Vector3(sky.r, sky.g, sky.b))


func follow(world_focus: Vector3) -> void:
	if lit and ground > 0:
		_sync_amb()  # (the weather and the sky style change the ambient: LIT GROUND's uniform follows)
	if sea != null:
		sea.follow(world_focus)
	if _foliage.size() > 2 and _foliage[0].visible:
		_foliage[2].visible = world_focus.y - Terrain.height(world_focus.x, world_focus.z) < BLADES_BELOW and not _no_blades
	for k in LEVELS:
		var snap := spacing[k] * 2.0
		var c := Vector3(snappedf(world_focus.x, snap), 0.0, snappedf(world_focus.z, snap))
		rings[k].position = Game.to_render(c)


func _grid(s: float, hole: int) -> ArrayMesh:
	var n := CELLS
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var half := n * s * 0.5
	for j in n + 1:
		for i in n + 1:
			verts.append(Vector3(i * s - half, 0.0, j * s - half))
	var h0 := (n - hole) / 2
	var h1 := h0 + hole
	for j in n:
		for i in n:
			if hole > 0 and i >= h0 and i < h1 and j >= h0 and j < h1:
				continue
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + n + 1
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## A small, low-resolution greyscale noise tile: the "texture" of 1998 ground.
## smooth (GROUND PAINTERLY's): the same field (the same noise, the same jitter: the same areas in
## the same places) without the palette steps and box-blurred a texel, so the areas' edges come out
## as smooth curves instead of the 4 m / 17 m staircase the stepped tile gives under bilinear.
func _ground_texture(smooth := false) -> ImageTexture:
	var size := 64
	if smooth:
		var vals := PackedFloat32Array()
		vals.resize(size * size)
		var n0 := FastNoiseLite.new()
		n0.seed = 5
		n0.frequency = 0.09
		n0.fractal_octaves = 3
		var r0 := RandomNumberGenerator.new()
		r0.seed = 9
		for y in size:
			for x in size:
				vals[y * size + x] = clampf(0.5 + 0.5 * n0.get_noise_2d(x, y) + r0.randf_range(-0.12, 0.12), 0.0, 1.0)
		var simg := Image.create(size, size, false, Image.FORMAT_RF)
		for y in size:
			for x in size:
				var acc := 0.0
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						acc += vals[posmod(y + dy, size) * size + posmod(x + dx, size)] * (2.0 if dx == 0 and dy == 0 else 1.0)
				simg.set_pixel(x, y, Color(acc / 10.0, 0, 0))
		simg.generate_mipmaps()
		return ImageTexture.create_from_image(simg)
	var img := Image.create(size, size, true, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.09
	noise.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for y in size:
		for x in size:
			var v := 0.5 + 0.5 * noise.get_noise_2d(x, y) + rng.randf_range(-0.12, 0.12)
			v = clampf(v, 0.0, 1.0)
			v = roundf(v * 6.0) / 6.0  # a few flat shades, like an old palette
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The 64 px pixel-art detail tile (tiles seamlessly; every channel is its own pattern):
## R grass blades, G dirt speckle, B rock slabs and cracks, A dither threshold for material edges.
func _detail_texture() -> ImageTexture:
	var size := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var clumps := _seamless(size, 11, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.08)
	var cells_noise := FastNoiseLite.new()
	cells_noise.seed = 4
	cells_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells_noise.frequency = 0.07
	cells_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var cells := cells_noise.get_seamless_image(size, size, false, false, 0.2)
	var grain := _seamless(size, 37, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.25)
	# Grass blades: short vertical strokes of light/dark, drawn with wrap-around.
	var blades := PackedFloat32Array()
	blades.resize(size * size)
	for y in size:
		for x in size:
			blades[y * size + x] = 0.45 + 0.25 * (clumps.get_pixel(x, y).r - 0.5)
	for i in 420:
		var x := rng.randi() % size
		var y := rng.randi() % size
		var v := rng.randf_range(0.65, 1.0) if rng.randf() < 0.6 else rng.randf_range(0.0, 0.25)
		for k in rng.randi_range(1, 3):
			blades[((y - k + size) % size) * size + x] = v
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var c := clumps.get_pixel(x, y).r
			var g := grain.get_pixel(x, y).r
			var dirt := 0.35 + 0.4 * g + rng.randf_range(-0.1, 0.1)
			var roll := rng.randf()
			if roll < 0.05:
				dirt = 0.95  # pale pebble
			elif roll < 0.1:
				dirt = 0.1  # dark pit
			var rock := clampf(cells.get_pixel(x, y).r * 1.6, 0.0, 1.0)  # dark at cracks
			rock = 0.2 + 0.8 * rock * (0.8 + 0.4 * g)
			var dith := clampf(0.55 * rng.randf() + 0.45 * c, 0.0, 1.0)
			img.set_pixel(x, y, Color(_q(blades[y * size + x], 5.0), _q(dirt, 5.0), _q(rock, 5.0), dith))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _seamless(size: int, seed: int, type: int, freq: float) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = type
	n.frequency = freq
	n.fractal_octaves = 2
	return n.get_seamless_image(size, size, false, false, 0.2)


func _q(v: float, steps: float) -> float:  # a few flat shades, like an old palette
	return roundf(clampf(v, 0.0, 1.0) * steps) / steps


## BEACHHEAD's slate ground (shaders/hive_ground.gdshaderinc hive_slate): GPT's top-down slate and dust tiles
## (tools/make_hive_ground_tiles.py), bound only on a zone whose hive block asks for "ground_slate".
func _hive_tiles(mat: ShaderMaterial) -> void:
	var hv: Dictionary = Terrain.zone_data.get("hive", {})
	var on := float(hv.get("ground_slate", 0.0)) > 0.0
	if on:
		mat.set_shader_parameter("hive_slate_tex", load("res://assets/terrain/hive_slate.png"))
		mat.set_shader_parameter("hive_dust_tex", load("res://assets/terrain/hive_dust.png"))
	mat.set_shader_parameter("hive_tex_on", 1.0 if on else 0.0)
	mat.set_shader_parameter("hive_face_on", 0.0 if "--no-hive-stone" in OS.get_cmdline_user_args() else 1.0)


## THE DUSTBOWL's ground tiles (shaders/dust_ground.gdshaderinc): GPT's dust floor, dried mud, sandstone face and
## mountain rock (tools/make_dustbowl_tiles.py), bound only on a zone with a "dustbowl" block.
func _dust_tiles(mat: ShaderMaterial) -> void:
	var on := Terrain.zone_data.has("dustbowl")
	if on:
		for k in ["floor", "mud", "cliff", "rock"]:
			mat.set_shader_parameter("db_%s_tex" % k, load("res://assets/terrain/dustbowl_%s.png" % k))
	mat.set_shader_parameter("db_tex_on", 1.0 if on else 0.0)
