extends RefCounted
## Align head emitters with NDIV's LIGHTS swatch. The livery and palette are
## already networked by NDIV. Never write to its shared geometry or part map.
const BOUND := &"_xb_head_lights"

static func fit(m, k:String) -> void:
	# Factory previews have their own saved scheme. The P3 textured solid
	# shader implements the same swatch itself and keeps its original atlas.
	if m.has_meta(&"_xinba_original_paint"):return
	var palette:Dictionary=m.style_state.get("v3_P",{})
	if not palette.has("glow"):return
	var light:Color=palette.glow
	var head:Node3D=m.head
	var state:Array=head.get_meta(BOUND,[])
	if not state.is_empty():
		var last=state[0].get_ref()
		if is_instance_valid(last) and last.mesh!=null and last.mesh.get_instance_id()==state[1] and light==state[2]:
			return
	var root=m.style_state.get("v3_dest",{}).get("head")
	var source=m.style_state.get("v3_parts",{}).get("head")
	if source is MeshInstance3D:source=source.mesh
	if not source is Mesh or not root is Array or root.is_empty() or not is_instance_valid(root[0]):return
	var box:AABB=source.get_aabb()
	for mi in root[0].get_children():
		if not mi is MeshInstance3D or not mi.mesh is ArrayMesh:continue
		var mesh:ArrayMesh=mi.mesh
		var bounds:=mesh.get_aabb()
		if box.position.distance_squared_to(bounds.position)>.000016 or box.size.distance_squared_to(bounds.size)>.000016:continue
		if mesh.get_surface_count()!=1 or mesh.resource_name.begins_with("Phase3_"):continue
		var arrays:=mesh.surface_get_arrays(0)
		var colors=arrays[Mesh.ARRAY_COLOR]
		if not colors is PackedColorArray:continue
		var changed:=false
		for i in colors.size():
			var c:Color=colors[i]
			# Only the head has been selected. Alpha zero encodes visor,
			# lamp and glow. MiG-23 uses amber for its only optical inserts.
			if c.a>=.1 and not (k=="mig23" and c.r8==255 and c.g8==158 and c.b8==30):continue
			if c.to_rgba32()==light.to_rgba32():continue
			colors[i]=light
			changed=true
		if changed:
			arrays[Mesh.ARRAY_COLOR]=colors
			var copy:=ArrayMesh.new()
			copy.add_surface_from_arrays(mesh.surface_get_primitive_type(0),arrays,[],{},mesh.surface_get_format(0))
			if copy.get_surface_count()!=1:return
			copy.surface_set_material(0,mesh.surface_get_material(0))
			for tag in mesh.get_meta_list():copy.set_meta(tag,mesh.get_meta(tag))
			copy.resource_name=mesh.resource_name
			mi.mesh=copy
		head.set_meta(BOUND,[weakref(mi),mi.mesh.get_instance_id(),light])
		return
