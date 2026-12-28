extends RefCounted

const Form = preload("res://scripts/skyline/shape.gd")
const Roof = preload("res://scripts/skyline/roof.gd")
const KEYS = ["Gate","Terraces","Trinity","Drift","Harbour","Beacon","Exchange","Archive"]
const CHANGE_M = 800.0

# Match eight lots in the main city. Keep the rest of the district in its original batches.
static func attach(p) -> void:
	if p.wounds == null or p.wounds._tex == null or not p.skyline.is_empty():
		return
	var start := Time.get_ticks_usec()
	var choices := []
	for i in p.sturdy:
		if p.prop_kind[i] != p.KIND_GLASS or p.broken[i] != 0 or not p.wounds.whole.has(i):
			continue
		var box: AABB = p.tree_solids[i]
		var c := box.get_center()
		if absf(c.x) > 2200. or absf(c.z) > 2600. or box.size.y < 45.:
			continue
		if p._prop_mm[i] < 0 or p._prop_far_mm[i] < 0:
			continue
		var score := Vector2(c.x,c.z).distance_to(Vector2(130.,900.)) + .7*absf(c.x) - box.size.y*4.
		choices.append([score,i])
	choices.sort_custom(func(a,b): return a[1]<b[1] if a[0]==b[0] else a[0]<b[0])
	var pending := []
	for j in mini(KEYS.size(),choices.size()):
		var key: String = KEYS[j]
		var path := "res://assets/skyline/"+key+".res"
		if not ResourceLoader.exists(path):continue
		var near := load(path) as ArrayMesh
		if near == null or not near.has_meta("distant") or not near.has_meta("roof_index"):continue
		var far := near.get_meta("distant") as ArrayMesh
		if far == null or near.get_surface_count()!=1 or far.get_surface_count()!=1:continue
		var mat := near.surface_get_material(0) as StandardMaterial3D
		if mat == null or mat.albedo_texture == null:continue
		var roof := Roof.new()
		if not roof.decode(near.get_meta("roof_index")):continue
		pending.append([choices[j][1],key,near,far,mat,roof])
	if pending.size() != KEYS.size():
		push_warning("Kunihara skyline unavailable. Keeping existing lots.")
		return
	for item in pending:
		var id: int = item[0]
		var box: AABB = p.tree_solids[id]
		var base := box.get_center()
		base.y = box.position.y + .5
		var dim := Vector3(p.prop_hx[id]*2.,box.size.y-.5,p.prop_hz[id]*2.)
		var yaw: float = p.prop_yaw[id]
		var obj := Form.new()
		obj.bind(item[1],base,yaw,dim,item[5])
		var tf := Transform3D(obj.turn.scaled_local(obj.scale),base)
		var stock := Transform3D(obj.turn.scaled_local(dim/p._nominal(p.KIND_GLASS)),base)
		var nodes := []
		var bounds: AABB = tf*item[2].get_aabb()
		for tier in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = item[2+tier]
			mm.instance_count = 1
			mm.set_instance_transform(0,tf)
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d" % [item[1],tier]
			node.multimesh = mm
			node.material_override = item[4]
			node.custom_aabb = bounds
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if tier==0:
				node.visibility_range_end = CHANGE_M
			else:
				node.visibility_range_begin = CHANGE_M
				node.visibility_range_end = p.FAR_END
			p.add_child(node)
			nodes.append(node)
		obj.register(nodes,stock,p.wounds._tex)
		p.skyline[id] = obj
		p._bld_xf(id,p._hidden)
		var index: int = p._prop_mm[id]
		var inst: int = p._prop_inst[id]
		p._mms[index].reset_instance_physics_interpolation(inst)
		if p._mm_twin.has(index):p._mm_twin[index].reset_instance_physics_interpolation(inst)
		var fm: MultiMesh = p._mms[p._prop_far_mm[id]]
		fm.set_instance_transform(p._prop_far_inst[id],p._hidden)
		fm.reset_instance_physics_interpolation(p._prop_far_inst[id])
		if p._prof_on:print("SKYLINE model ",item[1]," ",id," ",base," ",dim)
	if p._prof_on:print("SKYLINE attached ",p.skyline.size()," in ",Time.get_ticks_usec()-start," us")
