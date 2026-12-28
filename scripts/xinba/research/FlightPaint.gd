extends RefCounted
## This is a visual follower only. NDIV still owns the missile, trail and impact.
const Paint=preload("res://scripts/xinba/research/RackPaint.gd")
const Hatch=preload("res://scripts/xinba/research/Hatch.gd")
const IDENT:={"nose":"dfddd2","round":"aaaaa8","trim":"4b5668","frame":"303744","accent":"cdc8b4","light":"d4a865"}
var skin:ArrayMesh
var primary:Color
var kind:String

func _build(source,id:String,tint:Color)->ArrayMesh:
	# Reuse the bundled round geometry. Bake the six roles into a single
	# surface once per launcher so a salvo shares both geometry and material.
	var info:Dictionary=source.data[id]
	if not source.flying.has(id):source.flying[id]=source._flight_mesh(info)
	var mesh:ArrayMesh=source.flying[id]
	var v:=PackedVector3Array()
	var n:=PackedVector3Array()
	var c:=PackedColorArray()
	var length_scale:float=Hatch.LENGTH[id]
	var offset:=Vector3.BACK*(float(info.length)*.5)
	for i in mesh.get_surface_count():
		var role:=mesh.surface_get_name(i)
		var color:=tint if role=="round" else Color(IDENT.get(role,"aaaaa8"))
		var surface:=mesh.surface_get_arrays(i)
		var verts:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
		for point in verts:
			# Position the nose at the same simulated tip as the original PodFX.
			v.append((point+offset)*length_scale)
			c.append(color)
		n.append_array(surface[Mesh.ARRAY_NORMAL])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n
	arrays[Mesh.ARRAY_COLOR]=c
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.metallic=.25
	mat.roughness=.52
	result.surface_set_material(0,mat)
	return result

func launch(rack,a:Dictionary)->void:
	if not Hatch.LENGTH.has(a.id) or rack.integrated or a.p.mdl>=0 or not str(a.p.pk.model).is_empty():return
	if not is_instance_valid(rack.model):return
	var scene=rack.w.get_tree().current_scene
	if not is_instance_valid(scene) or not is_instance_valid(scene.get("world_root")):return
	var palette:Array=Paint.palette(rack.model)
	var tint:Color=Color(IDENT.round) if palette.is_empty() else palette[0]
	tint.a=1.
	if not skin or kind!=a.id or primary!=tint:
		var source=rack.w.get_node("/root/Xinba/XinbaResearch").rack_ui.pods.missiles.round_model
		if not source.data.has(a.id):return
		skin=_build(source,a.id,tint)
		primary=tint
		kind=a.id
	var body:=MeshInstance3D.new()
	body.name="XBFlightRound"
	body.mesh=skin
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.flight_body=body
	move(a)
	scene.world_root.add_child(body)

func move(a:Dictionary)->void:
	var body=a.get("flight_body")
	if not is_instance_valid(body):return
	var velocity:Vector3=a.p.vel
	if velocity.is_zero_approx():
		body.position=a.p.pos
		return
	var axis:=velocity.normalized()
	var up:=Vector3.UP if absf(axis.y)<.98 else Vector3.RIGHT
	body.transform=Transform3D(Basis.looking_at(axis,up),a.p.pos)

func retire(a:Dictionary)->void:
	var body=a.get("flight_body")
	if is_instance_valid(body):
		body.hide()
		body.queue_free()
	a.erase("flight_body")
