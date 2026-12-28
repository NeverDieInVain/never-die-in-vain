extends Node3D
## One copy of the actual UN shell moves between the orbital stage and the loaded map.
const Divers := preload("res://scripts/orbital_divers.gd")
const Stream := preload("res://scripts/dive/stream.gdshader")
var pieces: Array[MeshInstance3D] = []
var paint := StandardMaterial3D.new()
var plasma := ShaderMaterial.new()
var exhaust := ShaderMaterial.new()
var fire := Node3D.new()
var motors := Node3D.new()
var heat_light := OmniLight3D.new()
var whole: ArrayMesh

func build(field: Texture2D) -> void:
	var model := (load("res://scripts/dive/capsule.res") as PackedScene).instantiate()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = .72
	paint.metallic = .22
	paint.emission_enabled = true
	paint.emission = Color(1,.29,.055)
	paint.emission_energy_multiplier = 0.
	# The escorts use the identical profile, baked down to one shared surface.
	whole = model.get_node("Merged").mesh
	for spec in Divers.PIECES:
		var mesh := model.get_node(spec.part) as MeshInstance3D
		mesh.material_override = paint
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.owner = null
		model.remove_child(mesh)
		add_child(mesh)
		pieces.append(mesh)
	model.free()
	for mat in [plasma,exhaust]:
		mat.shader = Stream
		mat.set_shader_parameter("field",field)
	exhaust.set_shader_parameter("motor",true)
	add_child(fire)
	add_child(motors)
	# Elliptical leading edge around the low-profile shield, opening into the wake.
	_tube(fire,[[.4,-.68,1.25,.28],[4.45,.09,1.25,1.05],[6.32,2.25,.8,2.69],
		[7.76,8.,0.,4.6],[8.63,23.,0.,5.4],[10.9,46.,0.,8.9],[15.,85.,0.,14.]],plasma)
	for x in [-4.05,-1.35,1.35,4.05]:
		var jet := _tube(motors,[[.99,0.,0.],[1.28,2.,0.],[1.17,10.,0.],[.82,22.,0.],[.38,35.,0.]],exhaust)
		jet.position = Vector3(x,35.31,0.)
	heat_light.position = Vector3(0,1,2)
	heat_light.light_color = Color("ff711b")
	heat_light.omni_range = 38.
	add_child(heat_light)

func _tube(parent: Node3D, rows: Array, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 24
	for i in rows.size():
		var row: Array = rows[i]
		var rx := float(row[0])
		var rz := float(row[3]) if row.size()>3 else rx
		for j in N+1:
			var u := float(j)/N
			var dir := Vector3(cos(u*TAU),0,sin(u*TAU))
			st.set_normal(Vector3(dir.x/rx,0.,dir.z/rz).normalized())
			st.set_uv(Vector2(u,(row[1]-rows[0][1])/(rows.back()[1]-rows[0][1])))
			st.add_vertex(Vector3(rx*dir.x,row[1],row[2]+rz*dir.z))
			if i>0 and j>0:
				var end := i*(N+1)+j
				for k in [end-N-2,end-N-1,end,end,end-1,end-N-2]:
					st.add_index(k)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func burn(t: float, hot: float, jet: float) -> void:
	fire.visible = hot>.001
	motors.visible = jet>.001
	heat_light.visible = hot>.001
	heat_light.light_energy = hot*10.
	paint.emission_energy_multiplier = hot*.27
	plasma.set_shader_parameter("power",hot)
	plasma.set_shader_parameter("clock",t)
	exhaust.set_shader_parameter("power",jet)
	exhaust.set_shader_parameter("clock",t)
