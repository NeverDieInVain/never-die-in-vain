extends RefCounted
## Opt-in, destructive check on check_sado's disposable copy of Props.
## Exercise the actual contact handler without ticking a wave or starting a mission.
var errors := 0

func _check(ok: bool, why: String) -> void:
	if not ok:
		push_error("SADO RAM " + why)
		errors += 1


func _face(p: Props, id: int) -> Vector3:
	var box: AABB = p.tree_solids[id]
	var at := box.get_center()
	at.y = box.position.y + 1.0
	return at - Vector3.BACK.rotated(Vector3.UP,p.prop_yaw[id]) * (p.prop_hz[id]+2.0)


func _test_hit(p: Props, swarm: Swarm, id: int) -> void:
	var at := _face(p,id)
	var travel := Vector3.BACK.rotated(Vector3.UP,p.prop_yaw[id])
	var mm: MultiMesh = p.town_wrecks[id]
	var shade: Array = p.town_shade[id]
	var before := mm.visible_instance_count
	var hard := p.sturdy.has(id)
	var centre: Vector3 = p.tree_solids[id].get_center()
	var roof := CityNav.top(centre.x,centre.z)
	var shoves := ceili(p.shove_need(id)/2.5) if hard else 1
	_check(not p.is_broken(id),"already down %d" % id)
	for k in shoves:
		swarm._fell_at(p,at,travel,50.0,0.05)
		if k+1 < shoves:
			_check(not p.is_broken(id),"fell below shove threshold %d" % id)
	_check(p.is_broken(id) and not p.town_shade.has(id),"standing or shadow left %d" % id)
	_check(id not in p.houses_at(at,8,18) and id not in p.blocks_at(at,10,18),"collision %d" % id)
	_check(mm.visible_instance_count > before,"missing wreck %d" % id)
	if RenderingServer.get_rendering_device() != null:
		var stain := (shade[0] as MultiMesh).get_instance_color(shade[1])
		var fall := Vector2(stain.r*2.0-1.0,stain.g*2.0-1.0)
		_check(stain.a < 0.01 and fall.dot(Vector2(travel.x,travel.z))>0.98,"impact footprint %d" % id)
		var data := mm.get_instance_custom_data(before)
		var want: int = mm.get_meta("fixed_variant",Props._variant(id))
		_check(floori(data.a) == want and fposmod(data.a,1.0) >= 0.5, "wrong wreck %d, want %d, got %s" % [id,want,data])
		_check(mm.get_instance_transform(before).origin.distance_to(p.prop_xf(id).origin)<0.1,"wreck location %d" % id)
	if p._prop_far_mm[id] >= 0:
		_check(p.prop_far_xf(id).origin.y < -9000.0,"far silhouette %d" % id)
	if hard:
		_check(p.roof_at(centre.x,centre.z,centre.y+100.0) == -INF,"roof support %d" % id)
		_check(roof > CityNav.top(centre.x,centre.z),"route blocked %d" % id)
	var after := mm.visible_instance_count
	swarm._fell_at(p,at,travel,50.0,0.05)
	_check(after == mm.visible_instance_count,"duplicate wreck %d" % id)


func _check_cost(p: Props) -> void:
	var pools := {}
	var slots := 0
	var triangles := 0
	var light: bool = Game.gfx_sel.get("models","") in ["potato","low"]
	for mm: MultiMesh in p.town_wrecks.values():
		if pools.has(mm):
			continue
		pools[mm] = true
		slots += mm.instance_count
		triangles += mm.mesh.surface_get_array_len(0) * mm.instance_count / 3
		_check(mm.visible_instance_count == 0, "starts damaged")
		_check(mm.has_meta("fixed_variant") == light,"wrong rubble detail")
		if light:
			var uv: PackedVector2Array = mm.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			for corner in uv:
				if roundi(corner.x) != int(mm.get_meta("fixed_variant")) + 1:
					_check(false, "rubble variant mismatch")
					break
	_check(slots == p.town_wrecks.size(),"missing or wasted wreck slots")
	var total := slots
	for mm: MultiMesh in p._wreck_mm.values():
		total += mm.instance_count
	_check(total == p.building_count,"wreck capacity does not match building count")
	var parts := 0
	var paint := 0
	var paint_groups := 0
	var street := 0
	var street_tris := 0
	var parked := 0
	var car_tris := 0
	var street_batches := 0
	var fronts := 0
	var signals := 0
	var signal_tris := 0
	var front_groups := 0
	var groups := []
	for n in p.get_children():
		if n is MultiMeshInstance3D and n.has_method("_range") and "detail_scale" in n:
			groups.append(n)
			_check(n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "town detail casts shadows")
			if String(n.name).begins_with("SadoFront_"):
				front_groups += 1
				fronts += n.multimesh.instance_count * n.multimesh.mesh.surface_get_array_len(0) / 3
			elif String(n.name).begins_with("SadoSignal_"):
				signals += n.multimesh.instance_count
				signal_tris += n.multimesh.instance_count * n.multimesh.mesh.surface_get_array_len(0) / 3
			elif String(n.name).begins_with("SadoStreet_"):
				street += n.multimesh.instance_count
				street_batches += 1
				street_tris += n.multimesh.instance_count * n.multimesh.mesh.surface_get_array_len(0) / 3
			elif String(n.name).begins_with("SadoParking_"):
				parked += n.multimesh.instance_count
				car_tris += n.multimesh.instance_count * n.multimesh.mesh.surface_get_array_len(0) / 3
				_check(n.multimesh.use_colors, "vehicle paint lost")
			elif String(n.name).begins_with("SadoPaint_"):
				paint_groups += 1
				paint += n.multimesh.mesh.surface_get_array_len(0) / 3
			elif n.detail_scale <= 1.5:
				var mesh: ArrayMesh = n.multimesh.mesh
				var size := mesh.surface_get_array_index_len(0)
				parts += n.multimesh.instance_count * (size if size > 0 else mesh.surface_get_array_len(0)) / 3
	_check(not groups.is_empty(),"no local batches")
	_check(not p.town_fronts.is_empty() and front_groups > 0 and front_groups <= 10, "front batches")
	_check(paint_groups > 0 and paint_groups <= 14 and paint <= 6000, "paint budget")
	print("SADO PAINT: %d batches, %d triangles" % [paint_groups,paint])
	_check(signals > 60 and signals < 950, "junction signal coverage")
	_check(not light or signal_tris <= signals * 90, "signal detail budget")
	print("SADO SIGNALS: %d masts, %d triangles" % [signals,signal_tris])
	if not "--no-city-cars" in OS.get_cmdline_user_args():
		_check(parked > 0 and parked <= 700, "parking coverage")
		_check(car_tris <= (40 if light else 84)*parked, "bay car detail budget")
		print("SADO PARKING: %d vehicles, %d triangles" % [parked,car_tris])
	_check(street > 1500 and (not light or street_tris <= 84*street), "shop and house detail budget")
	print("SADO STREET: %d homes and shops, %d batches, %d triangles" % [street,street_batches,street_tris])
	print("SADO FRONTS: %d wings, %d batches, %d triangles" % [p.town_fronts.size()-street,front_groups,fronts])
	for setting in ["potato", "low", "standard", "high"]:
		Game.gfx_trial({"buildings": setting})
		for n in groups:
			var expected: float = n.radius + minf(3200.0, float(Game.gfx("buildings"))*n.detail_scale)
			_check(is_equal_approx(n.visibility_range_end,expected),"range on " + setting)
	Game.gfx_trial_end()
	print("SADO BATCHES: %d groups, %d utility triangles, %d local wreck slots, %d unculled wreck triangles at capacity" % [
		groups.size(),parts,slots,triangles])


func _check_front(p: Props, id: int) -> void:
	if RenderingServer.get_rendering_device() != null:
		var front: Array = p.town_fronts[id]
		var xf := (front[0] as MultiMesh).get_instance_transform(front[1])
		_check(xf.is_equal_approx(p.prop_xf(id)), "detached facade %d" % id)


func inspect(p: Props) -> bool:
	_check_cost(p)
	var swarm := Swarm.new()
	var first := {}
	var tower := -1
	var soft := 0
	var tough := 0
	var tall := 0
	var labels := {}
	for label in ["SadoShrine","SadoTorii","SadoFireWatch"]:
		labels[p.get_node(label).multimesh] = label
	_check(p.town_shade.size() == p.town_wrecks.size(),"contact coverage")
	for id: int in p.town_wrecks:
		var mesh: MultiMesh = p._mms[p._prop_mm[id]]
		if labels.has(mesh):
			first[labels[mesh]] = id
		if p.big.has(id):
			tall += 1
			tower = id
		elif p.sturdy.has(id):
			tough += 1
		else:
			soft += 1
			var kind := int(p.prop_kind[id])
			if not first.has(kind):
				first[kind] = id
	var hits := []
	for key in ["SadoFireWatch","SadoShrine","SadoTorii",Props.KIND_HOUSE2,Props.KIND_SHOP,Props.KIND_WAREHOUSE]:
		_check(first.has(key),"missing example " + str(key))
		if first.has(key):
			hits.append(first[key])
			_test_hit(p,swarm,first[key])
	var shop := -1
	for id: int in p.town_fronts:
		if p.prop_kind[id] == Props.KIND_SHOP and not p.is_broken(id):
			shop = id
			break
	_check(shop >= 0,"missing dressed shop")
	if shop >= 0:
		hits.append(shop)
		_check_front(p,shop)
		_test_hit(p,swarm,shop)
		p._step_collapses(0.12)
		_check_front(p,shop)
	var wing := -1
	for id: int in p.town_fronts:
		if p.sturdy.has(id) and not p.big.has(id) and not p.is_broken(id):
			wing = id
			break
	_check(wing >= 0,"missing destructible court wing")
	if wing >= 0:
		hits.append(wing)
		_check_front(p,wing)
		_test_hit(p,swarm,wing)
		p._step_collapses(0.16)
		_check_front(p,wing)
	_check(tower >= 0,"no high-rise")
	if tower >= 0:
		for i in 15:
			swarm._fell_at(p,_face(p,tower),Vector3.BACK,50.0,0.05)
		_check(not p.is_broken(tower),"high-rise fell to a charge")
	var mast := p.find_child("SadoSignal_*",false,false) as MultiMeshInstance3D
	var tested := false
	for id in p.prop_kind.size():
		if p.prop_kind[id] != Props.KIND_POLE or p.is_broken(id) or mast == null or p._mms[p._prop_mm[id]] != mast.multimesh:
			continue
		var base: Vector3 = p.tree_solids[id].position + Vector3(0.5,0.6,0.5)
		swarm._fell_at(p,base,Vector3.RIGHT,45.0,0.05)
		_check(p.is_broken(id),"traffic mast still standing")
		tested = true
		break
	_check(tested,"no traffic mast to test")
	var poles := 0
	var lines: MultiMesh = p.find_child("SadoLines_sado_mano_*",false,false).multimesh
	for id: int in p._pole_wires:
		if p._mms[p._prop_mm[id]] != lines or p._pole_wires[id].size() != 2 or p.is_broken(id):
			continue
		var post: Vector3 = p.tree_solids[id].get_center()
		post.y = p.tree_solids[id].position.y + 0.5
		swarm._fell_at(p,post,Vector3.RIGHT,45.0,0.05)
		_check(p.is_broken(id),"pole standing")
		for w in p._pole_wires[id]:
			var wm: MultiMesh = w[0]
			if RenderingServer.get_rendering_device() != null:
				_check(wm.get_instance_transform(w[1]).origin.y < -9000.0,"wire hanging")
			poles += 1
		break
	_check(poles == 2,"no two-span post")
	if float(Game.gfx("particles")) < 0.4:
		_check(p._smoke.is_empty(),"low particles left lingering smoke")
	p._step_collapses(12.0)
	for id in hits:
		_check(p.prop_xf(id).origin.y < -9000.0,"standing model %d" % id)
		if p.town_fronts.has(id) and RenderingServer.get_rendering_device() != null:
			var front: Array = p.town_fronts[id]
			_check((front[0] as MultiMesh).get_instance_transform(front[1]).origin.y < -9000.0,"floating facade %d" % id)
	# Check all overlapping margins independently against a complete rebuild.
	var local: Dictionary = CityNav._top.duplicate()
	CityNav.build_grid(p)
	_check(local == CityNav._top,"incremental routes disagree with a fresh grid")
	print("SADO RAM: %d light, %d shove, %d big. %d cases, %d wire links, particles %.2f, %d errors" % [
		soft,tough,tall,hits.size(),poles,Game.gfx("particles"),errors])
	swarm.free()
	return errors == 0
