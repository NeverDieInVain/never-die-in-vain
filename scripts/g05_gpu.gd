extends RefCounted
## One visual surface per gantry, one pose atlas shared by the fleet. The vehicle chassis stays in Allies.
## Build once from the shipped field_fleet data. Release the cache when the owning scene exits.
const VERT = """
uniform sampler2D rig_atlas : filter_nearest, repeat_disable;
instance uniform float rig_frame = 1.0;
vec3 rig_turn(vec4 q, vec3 p) {
	return p + 2.0 * cross(q.xyz, cross(q.xyz, p) + q.w * p);
}
void vertex() {
	vec3 local_pos = VERTEX;
	vec3 local_nrm = NORMAL;
	int id = int(floor((UV2.x + 0.25) * 0.5));
	UV2.x = mod(round(UV2.x), 2.0);
	float step_f = clamp(rig_frame - 1.0, 0.0, 144.0);
	int first = int(floor(step_f));
	int second = min(first + 1, 144);
	float t = fract(step_f);
	vec4 qa = texelFetch(rig_atlas, ivec2(id * 2, first), 0);
	vec4 qb = texelFetch(rig_atlas, ivec2(id * 2, second), 0);
	vec4 q = normalize(mix(qa, qb, t));
	vec3 pa = texelFetch(rig_atlas, ivec2(id * 2 + 1, first), 0).xyz;
	vec3 pb = texelFetch(rig_atlas, ivec2(id * 2 + 1, second), 0).xyz;
	VERTEX = rig_turn(q, VERTEX) + mix(pa, pb, t);
	NORMAL = rig_turn(q, NORMAL);
"""
var material: ShaderMaterial
var close: ArrayMesh
var distant: ArrayMesh
var anchors := {}
var bounds := AABB()
var frames := {}
var ids := []
var geometry := {}
var atlas: ImageTexture
func build(keys: Dictionary, part: Callable, base: ShaderMaterial) -> bool:
	if base == null or base.shader == null or not base.shader.code.contains("void vertex() {"):
		return false
	if not keys.has("g05_chassis") or not keys.has("g05_basket_l") or not keys.has("g05_basket_r"):
		return false
	var pending := keys.keys()
	var first := true
	while not pending.is_empty():
		var left := []
		for k in pending:
			var entry: Array = keys[k]
			var parent: String = entry[0]
			if parent != "" and not frames.has(parent):
				left.append(k)
				continue
			if entry[1].size() != 145 or entry[2].size() != 145:
				return false
			var poses: Array[Transform3D] = []
			var mesh: Mesh = part.call(k)
			if mesh == null or mesh.get_surface_count() != 1:
				return false
			var aabb := mesh.get_aabb()
			for i in 145:
				var local := Transform3D(Basis(entry[2][i]),entry[1][i])
				var tf: Transform3D = local if parent == "" else frames[parent][i] * local
				poses.append(tf)
				if k != "g05_chassis":
					var box := tf * aabb
					bounds = box if first else bounds.merge(box)
					first = false
			frames[k] = poses
			if k != "g05_chassis":
				ids.append(k)
				geometry[k] = mesh
		if left.size() == pending.size():
			return false
		pending = left
	bounds = bounds.grow(.24)
	var image := Image.create(ids.size()*2,145,false,Image.FORMAT_RGBAF)
	for j in ids.size():
		var prev := Quaternion.IDENTITY
		for i in 145:
			var tf: Transform3D = frames[ids[j]][i]
			var q := tf.basis.get_rotation_quaternion().normalized()
			if prev.dot(q) < 0:
				q = -q
			prev = q
			image.set_pixel(2*j,i,Color(q.x,q.y,q.z,q.w))
			image.set_pixel(2*j+1,i,Color(tf.origin.x,tf.origin.y,tf.origin.z,1))
	atlas = ImageTexture.create_from_image(image)
	_bind(base)
	close = _merge(false)
	distant = _merge(true)
	for k in ["g05_basket_l","g05_basket_r"]:
		anchors[k] = frames[k]
	frames.clear()
	geometry.clear()
	return true
func _bind(base: ShaderMaterial) -> void:
	var shader := Shader.new()
	shader.code = base.shader.code.replace("opos = VERTEX;", "opos = local_pos;").replace("onrm = NORMAL;", "onrm = local_nrm;").replace("void vertex() {",VERT)
	material = ShaderMaterial.new()
	material.shader = shader
	for u in base.shader.get_shader_uniform_list():
		var name: StringName = u.name
		var value = base.get_shader_parameter(name)
		if value != null:
			material.set_shader_parameter(name,value)
	material.set_shader_parameter("rig_atlas",atlas)
func bake(path: String) -> Error:
	var pack := Resource.new()
	pack.set_meta("near_mesh",close)
	pack.set_meta("far_mesh",distant)
	pack.set_meta("anchors",anchors)
	pack.set_meta("bounds",bounds)
	pack.set_meta("motion",atlas.get_image())
	return ResourceSaver.save(pack,path,ResourceSaver.FLAG_COMPRESS)
func open_bake(pack: Resource,base: ShaderMaterial) -> bool:
	if not pack or not base or not base.shader or not base.shader.code.contains("void vertex() {"):return false
	if not pack.has_meta("motion") or not pack.has_meta("anchors"):return false
	close = pack.get_meta("near_mesh")
	distant = pack.get_meta("far_mesh")
	bounds = pack.get_meta("bounds")
	anchors = pack.get_meta("anchors")
	var image: Image = pack.get_meta("motion")
	if not image or image.get_height()!=145 or image.get_width()!=80 or not close or not distant:return false
	atlas = ImageTexture.create_from_image(image)
	_bind(base)
	return true
func _merge(far: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	var v := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	for id in ids.size():
		var k: String = ids[id]
		var mesh: Mesh = geometry[k]
		var box := mesh.get_aabb()
		var shift := Vector3.ZERO
		if far:
			var proxy := BoxMesh.new()
			proxy.size = box.size
			shift = box.get_center()
			if k.begins_with("g05_basket_") and not k.contains("hinge"):
				proxy.size = Vector3(box.size.x,1.09,box.size.z)
				shift.y = box.position.y+.565
			mesh = proxy
		var arrays := mesh.surface_get_arrays(0)
		var start := v.size()
		for i in arrays[Mesh.ARRAY_VERTEX].size():
			v.append(arrays[Mesh.ARRAY_VERTEX][i]+shift)
			normals.append(arrays[Mesh.ARRAY_NORMAL][i])
			var tint := Color(.057,.069,.034,1)
			if k.contains("basket") and not k.contains("hinge"):
				tint = Color(.305,.158,.02,1)
			elif k.contains("lift") or k.contains("reach"):
				tint = Color(.095,.104,.079,1)
			cols.append(tint if far else arrays[Mesh.ARRAY_COLOR][i])
			uv.append(Vector2(.0625,.0625) if far else arrays[Mesh.ARRAY_TEX_UV][i])
			var tags := Vector2.ZERO if far else Vector2(arrays[Mesh.ARRAY_TEX_UV2][i])
			uv2.append(Vector2(id*2+roundf(tags.x),roundf(tags.y)))
		if arrays[Mesh.ARRAY_INDEX] == null:
			for j in range(start,v.size()):indices.append(j)
		else:
			for j in arrays[Mesh.ARRAY_INDEX]:indices.append(start+j)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_COLOR]=cols
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_TEX_UV2]=uv2
	arr[Mesh.ARRAY_INDEX]=indices
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	out.custom_aabb=bounds
	return out
func attach(root: Node3D) -> Dictionary:
	var state := {"nodes":{},"visuals":[],"f":-1.0}
	for k in anchors:
		var a := Node3D.new()
		a.name = k
		root.add_child(a)
		state.nodes[k] = a
	for i in 2:
		var piece := MeshInstance3D.new()
		piece.mesh = close if i==0 else distant
		piece.material_override = material
		piece.custom_aabb = bounds
		piece.visibility_range_begin = 0.0 if i==0 else 280.0
		piece.visibility_range_end = 280.0 if i==0 else 1800.0
		root.add_child(piece)
		state.visuals.append(piece)
	pose(state,1.0)
	return state
func pose(state: Dictionary,frame: float) -> void:
	var f := clampf(frame,1.,145.)
	if absf(state.f-f)<.004:return
	state.f=f
	for mi in state.visuals:mi.set_instance_shader_parameter("rig_frame",f)
	var a := floori(f)-1
	var b := mini(144,a+1)
	for k in anchors:
		var tf: Transform3D = anchors[k][a]
		state.nodes[k].transform=tf.interpolate_with(anchors[k][b],f-floorf(f))

