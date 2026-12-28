extends "res://scripts/props_buildings.gd"
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 7 of 7: tree style switching (CLASSIC/PAINTERLY), the downwash, painterly ranges
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.



func set_tree_style(level: int) -> void:
	tree_style = level
	if _stumps != null and _stump_mmi != null:
		if _stump_classic == null:
			_stump_classic = _stumps.mesh
		_stumps.mesh = GroundDetail.burnt_tree_meshes()[GroundDetail.BT_STUMP] if level > 0 else _stump_classic
		_stump_mmi.material_override = GroundDetail.material() if level > 0 else _tree_mat
	if level > 0 and _pl_mat == null:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--trees-extra="):
				_pl_extra = float(a.get_slice("=", 1))
		_pl_mat = ShaderMaterial.new()
		_pl_mat.shader = load("res://shaders/tree_pl.gdshader")
		_pl_mat.set_shader_parameter("cards", load("res://assets/props/painterly_trees.png"))
		FrontBand.apply(_pl_mat)  # (THE FRONT: the trees in its band stand dead, stripped and burnt)
		_pl_mat_live = _pl_mat
		tree_look(_look[0], _look[1], _look[2])
		_pl_ranges()
	for e in _tree_mmis:
		if not is_instance_valid(e[0]):
			continue  # (cosmetic_trees' batches live under their layer's node)
		var mmi := e[0] as MultiMeshInstance3D
		mmi.multimesh.mesh = _pl_mesh(int(e[1])) if level > 0 else _species_mesh(int(e[1]))
		mmi.material_override = _pl_mat if level > 0 else _tree_mat
		mmi.visibility_range_end = _tree_end() + (float(e[2]) if e.size() > 2 else 0.0)
	_pl_ranges()


func _update_wash() -> void:
	var n := 0
	if not _wash_off and not (_wash_ab and int(float(get_tree().current_scene.get("mission_t"))) % 2 == 1):  # (A/B: off in odd seconds)
		n = _wash_add(Game.player, 0)
		for w in Game.wing:
			if n >= WASH_N:
				break
			n = _wash_add(w, n)
	if n == 0 and not _wash_on:
		return
	_wash_on = n > 0
	_pl_mat.set_shader_parameter("wash_n", n)
	if _wash_log and Engine.get_process_frames() % 30 == 0:
		LogBatch.out("TREEWASH %d source(s): %s" % [n, ", ".join(range(n).map(func(i): return "(%.0f, %.0f, %.0f) reach %.0f m, %.0f m/s, push %.2f" % [
			_wash_p[i].x, _wash_p[i].y, _wash_p[i].z, _wash_p[i].w, _wash_v[i].z, _wash_v[i].w]))])
	if n > 0:
		_pl_mat.set_shader_parameter("wash_p", _wash_p)
		_pl_mat.set_shader_parameter("wash_v", _wash_v)


## One machine as a wash source in slot n, if it's flying low enough to stir the trees (returns the next slot).
func _wash_add(m, n: int) -> int:
	if m == null or not is_instance_valid(m) or not ("agl" in m):
		return n
	if m.get("alive") == false or (m.get("phase") is String and m.get("phase") != "mech"):
		return n
	var agl := float(m.agl)
	if agl < 3.0 or agl > WASH_AGL:
		return n  # (on its legs: no downwash; up high: nothing reaches the trees)
	var v: Vector3 = m.vel
	var hv := Vector2(v.x, v.z)
	var sp := hv.length()
	var dir := hv / sp if sp > 1.0 else Vector2.ZERO
	var k := (0.45 + 0.55 * smoothstep(15.0, 90.0, sp)) * (1.0 - smoothstep(35.0, WASH_AGL, agl))
	var p: Vector3 = m.pos
	_wash_p[n] = Vector4(p.x, p.y + WASH_JETS, p.z, clampf(28.0 + sp * 0.35, 28.0, 70.0))
	_wash_v[n] = Vector4(dir.x, dir.y, sp, k)
	return n + 1


func _pl_ranges() -> void:
	var fb := _pl_far()
	# (the painted ground's forest canopy deepens where the far cards thin out: GROUND PAINTERLY)
	if is_inside_tree():
		get_tree().call_group(&"terrain_view", &"set_canopy", Vector3(fb - FAR_BAND - 250.0, fb, 1.0) if tree_style > 0 else Vector3.ZERO)
	if _pl_mat == null:
		return
	_pl_mat.set_shader_parameter("near_a", NEAR_A)
	_pl_mat.set_shader_parameter("near_b", NEAR_B)
	_pl_mat.set_shader_parameter("far_a", fb - FAR_BAND)
	_pl_mat.set_shader_parameter("far_b", fb)


## The sun, its light's tint and the wet, from TerrainView.set_look (the weather): the painted trees lit
## as the painted ground is.
static func tree_look(sun_dir: Vector3, tint: Color, wet: float) -> void:
	_look = [sun_dir, tint, wet]
	if _pl_mat_live:
		_pl_mat_live.set_shader_parameter("sun_dir", sun_dir)
		_pl_mat_live.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		_pl_mat_live.set_shader_parameter("wet", wet)
