class_name Props
extends "res://scripts/props_treestyle.gd"
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/props.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   props_treestyle.gd  tree style switching (CLASSIC/PAINTERLY), the downwash, painterly ranges
##   props_buildings.gd  adding and committing buildings, building LOD, zone trees, front ruins, roofs, removal
##   props_scenery.gd  corridor scenery: tree solids, trees, bridge, poles and wires, industry sites
##   props_streets.gd  lanes, paved streets, street paths and road clearing
##   props_damage.gd  collision queries, breaking props, traces, damage/splash, tree shots, collapse, wrecks and smoke
##   props_meshes.gd  pure mesh builders: primitives, building/far/wreck meshes, classic and painterly tree meshes
##   props_state.gd  every member variable, constant, enum, signal and inner class
##   (engine base: Node3D)



func set_detail(bld_far: float, trees_far: float) -> void:
	building_far = bld_far
	tree_far = trees_far
	if _bmat:
		_bmat.set_shader_parameter("detail_far", bld_far)
	for g in _lod_groups:  # (the close-up meshes' range with it)
		for t in g:
			var mmi: MultiMeshInstance3D = t[0]
			if not is_instance_valid(mmi):
				continue
			if int(t[1]) == 0:
				mmi.visibility_range_end = near_detail()
			elif int(t[1]) == 1 and mmi.visibility_range_begin > 0.0:
				mmi.visibility_range_begin = near_detail()
	for e in _tree_mmis:
		if is_instance_valid(e[0]):  # (cosmetic_trees' batches live under their layer's node)
			(e[0] as MultiMeshInstance3D).visibility_range_end = _tree_end() + (float(e[2]) if e.size() > 2 else 0.0)
	_pl_ranges()


func _ready() -> void:
	if not staged:
		for f in build_parts():
			f.call()


## The build in order, in parts (each a few hundred ms at most on a zone). Same steps, same order as ever.
func build_parts() -> Array[Callable]:
	return [_build_begin, _build_zone_b, _build_breakage, _build_landmarks, _build_end]


func _build_begin() -> void:
	CityNav.reset()  # (THE CITY'S ROUTES: this map's, from its cities and sturdy buildings)
	tallest = TALLEST  # (this map's own, from its buildings: add_building)
	_mat = PropDetail.vc("rough", 2.0, false)
	_build_t0 = Time.get_ticks_msec()
	_make_tree_mat()
	if bare:
		Game.bridge_z = 1.0e9  # (the simulator deck: bare ground)
	elif Terrain.zone_data.is_empty():
		_industry()  # first, so trees can avoid the buildings
		_trees()
		_bridge()
		_poles()  # after the bridge: the line stops either side of the river
	else:
		Game.bridge_z = 1.0e9  # (no highway bridge here)
		_bmat = building_material()
		_lane_st = SurfaceTool.new()
		_lane_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_road_st = SurfaceTool.new()
		_road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_zp = preload("res://scripts/zone_props.gd").new(self)
		_zp.build_a()


func _build_zone_b() -> void:
	if _zp == null:
		return
	_zp.build_b()
	_zp = null
	_add(_lane_st).material_override = PropDetail.lane()
	_lane_st = null
	if _road_n > 0:
		var rm := ShaderMaterial.new()
		rm.shader = load("res://shaders/city_street.gdshader")
		rm.set_shader_parameter("tarmac", load("res://assets/terrain/painterly_tarmac.png"))
		rm.set_shader_parameter("paint_tex", load("res://assets/terrain/painterly_ground.png"))  # (the main road's look: 2026-11-08)
		rm.set_shader_parameter("road_crk", load("res://assets/terrain/painterly_road_cracks.png"))
		rm.set_shader_parameter("concrete_tex", load("res://assets/terrain/painterly_concrete.png"))
		rm.set_shader_parameter("walk", STREET_WALK)
		if bool(Terrain.zone_data.get("far_roads", false)):  # (a map whose country roads are seen from far off: city_street.gdshader)
			rm.set_shader_parameter("far_lift", 1.0)
			rm.set_shader_parameter("far_lines", 1.0)
		_add(_road_st).material_override = rm
	_road_st = null
	_traffic_lights()


func _build_breakage() -> void:
	_breakage()
	if Terrain.zone == "kunihara" and "--kunihara-skyline" in OS.get_cmdline_user_args() and Net.role == "solo":
		var study := load("res://scripts/skyline/skyline.gd") as GDScript
		if study != null and study.can_instantiate():
			study.attach(self)
	if tree_style > 0:
		set_tree_style(tree_style)


func _build_landmarks() -> void:
	if bare:
		return
	Landmarks.attach(self)  # (data/landmarks.json / --landmarks: off, nothing at all)


func _build_end() -> void:
	if not bare:
		_front_ruins()
	roofs_live = true  # (THE ROOFS: every building in now: worked out over them all, here at the load, not at a first ask mid-flight)
	_roofs.clear()
	_roof_ids.clear()
	_roofs_build()
	CityNav.build_grid(self)  # (THE CITY'S ROUTES: the sturdy buildings, vaguely)
	roof_src = self
	bare = false  # (one build only: nothing else that builds Props inherits it)  # (after the landmarks: their raster keeps the airfield, the sites and the crowds' ground whole)
	LogBatch.out("PROPS built in %d ms: %d breakables, %d solids" % [Time.get_ticks_msec() - _build_t0, tree_solids.size(), solids.size()])
	_clear_roads()


func _physics_process(dt: float) -> void:
	if _falling.is_empty() and _debris.is_empty() and _collapsing.is_empty() and _smoke.is_empty():
		return
	var t0 := Time.get_ticks_usec() if _prof_on else 0
	_step(dt)
	if _prof_on:
		prof_usec += Time.get_ticks_usec() - t0


func _process(_dt: float) -> void:
	if tree_style > 0 and _pl_mat != null:
		_update_wash()


func _exit_tree() -> void:
	if roof_src == self:
		roof_src = null
	if _pl_mat_live == _pl_mat:
		_pl_mat_live = null  # (static: never keep a mission's material alive past it)
