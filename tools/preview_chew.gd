extends SceneTree
## A clinging Tank-class eating a TSF's armour (the swarm shader's munch, BetaMeshes.chew_s):
## one on a slab of plating, stepped through its cycle (beta_t set by hand), from the side and
## from the front three-quarter. Writes chew_<view>_<k>.png.
## Usage: godot --path . --resolution 640x480 -s tools/preview_chew.gd -- <out dir>

var out := "shots/chew"
var cam: Camera3D
var top: Node3D
var frame := 0
var views := [["side", Vector3(-7.0, 1.0, -1.0), Vector3(0, 0.2, -0.6)], ["front", Vector3(3.5, 3.6, -6.5), Vector3(0, 0.5, -0.8)]]
const STEPS := 10
var ph := BetaMeshes.chew_ph(0)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	top = Node3D.new()
	get_root().add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	top.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	top.add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	top.add_child(cam)
	cam.current = true
	# The plating: its face at y = -0.8 (the clinger's frame, as MechModel's chest spot sits).
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7, 0.5, 7)
	slab.mesh = bm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.78, 0.78, 0.74)
	slab.material_override = sm
	slab.position = Vector3(0, -1.05, 0.3)
	top.add_child(slab)
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.tank()
	mi.material_override = BetaMeshes.chew_mat(0)
	mi.scale = Vector3.ONE * MechModel.CLING_SCALE
	top.add_child(mi)
	var sc := MeshInstance3D.new()
	sc.mesh = BetaMeshes.bite_scar()
	var scm := StandardMaterial3D.new()
	scm.vertex_color_use_as_albedo = true
	scm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sc.material_override = scm
	sc.position = (BetaMeshes.CHEW_MOUTH + Vector3(0, -0.1, 0)) * MechModel.CLING_SCALE
	top.add_child(sc)


## The swarm time at which clinger 0 is at s in its cycle (the inverse of chew_s).
func _bt_for(s: float) -> float:
	var rate := (75.0 + floorf(ph * 25.0)) / 128.0
	return fposmod(s - ph, 1.0) / rate + 0.001


func _process(_d: float) -> bool:
	var k := frame / 3  # (three frames a pose: the global uniform lands, then it's drawn)
	var vi := k / STEPS
	if vi >= views.size():
		return true
	var st := k % STEPS
	var v: Array = views[vi]
	cam.position = v[1]
	cam.look_at(v[2])
	RenderingServer.global_shader_parameter_set("beta_t", _bt_for(float(st) / STEPS))
	if frame % 3 == 2:
		var img := get_root().get_texture().get_image()
		img.save_png("%s/chew_%s_%02d.png" % [out, v[0], st])
	frame += 1
	return false
