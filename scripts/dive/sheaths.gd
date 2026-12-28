extends MultiMeshInstance3D
## Only the seven companion pods enter with the player. One draw for their wakes.
const COUNT := 7
var heat := ShaderMaterial.new()
var active_mask := 0
var peak_mask := 0

func build(vehicle, field: Texture2D) -> void:
	heat.shader = preload("res://scripts/dive/stream.gdshader")
	heat.set_shader_parameter("field",field)
	heat.set_shader_parameter("fleet",true)
	material_override = heat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = vehicle.fire.get_child(0).mesh
	multimesh.instance_count = COUNT
	custom_aabb = AABB(Vector3(-1400,-800,-1700),Vector3(2800,2000,3200))
	visible = false

func transfer(world: Node3D, bounds: AABB) -> void:
	reparent(world,false)
	custom_aabb = bounds

func begin(t: float) -> void:
	heat.set_shader_parameter("clock",t)
	active_mask = 0

func trail(i: int, xf: Transform3D, power: float) -> void:
	if power>.005:
		active_mask |= 1<<i
		peak_mask |= active_mask
		multimesh.set_instance_transform(i,xf)
		multimesh.set_instance_custom_data(i,Color(power,float(i)*.157,.83+.26*sin(i*2.7),0.))
	else:
		multimesh.set_instance_custom_data(i,Color(0,0,0,0))
