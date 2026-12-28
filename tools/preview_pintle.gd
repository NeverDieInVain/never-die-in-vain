extends SceneTree
## The shoulder pintle autocannon up close (MechModel.build_pintle, shaders/gun_metal.gdshader):
## one machine with its cannons out, then the right gun firing a long burst (heat) and cooling
## (soot at the brake), and the run-out length now beside the previous one.
## Usage: godot --path . --resolution 1280x720 -s tools/preview_pintle.gd -- <prefix> [--gun-detail=off]
## Writes <prefix>_side.png (close, outboard side), <prefix>_q34.png (close 3/4 front),
## <prefix>_breech.png (receiver and drum from behind-above), <prefix>_fire.png (mid-burst, hot),
## <prefix>_cool.png (a few seconds after: soot, fading heat), <prefix>_length.png (the two lengths).

var out := "shots/pintle"
var cam: Camera3D
var m: MechModel
var t := 0.0
var shots := []  # [time, name, callable -> [from, to, fov]]
var _aimed := -1
var _wait := 0
var _next_fire := 3.0
var cmp: Node3D


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	var root := Node3D.new()
	get_root().add_child(root)
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 1, "v1")
	m.rotation.y = PI  # face +Z
	m.pintles_out = true
	root.add_child(m)
	# The run-out lengths side by side, away from the machine: now (top) and the previous (below).
	cmp = Node3D.new()
	cmp.position = Vector3(60, 6, 0)
	root.add_child(cmp)
	var pm := {"base": Color(0.17, 0.2, 0.28).darkened(0.35), "armour": Color(0.84, 0.83, 0.78), "dark": Color(0.17, 0.2, 0.28),
		"barrel": Color(0.12, 0.13, 0.15), "accent": Color(0.72, 0.12, 0.1)}
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(0.08, 0.08, 0.1)
	for j in 2:
		var gy := 3.0 - j * 5.0  # the trunnions' height in cmp
		var holder := Node3D.new()
		holder.position = Vector3(0, gy - 2.0, 0)  # (the mast lifts the trunnions 2 m: pose_pintle's lift at d = 1... roughly)
		holder.rotation.y = -PI * 0.5  # barrel toward +X
		cmp.add_child(holder)
		var pp := MechModel.build_pintle(holder, -1.0, pm, 1.0)  # (drum on the far side)
		MechModel.pose_pintle(pp, 1.0, 0.0, 0.0, 1.0, Vector2(1.0, 1.0))
		if j == 1:  # the previous run-out (before the shorter barrel)
			(pp["tele"] as Node3D).position.z = -3.9
			(pp["bar"] as Node3D).position.z = -3.0
		var reach := -((pp["tele"] as Node3D).position.z + (pp["bar"] as Node3D).position.z + MechModel.PINTLE_MUZZLE.z)
		var ty := gy - 2.0 + (pp["mast"] as Node3D).position.y  # the trunnion line
		var lab := Label3D.new()
		lab.text = ("NOW: trunnions to muzzle %.2f m" if j == 0 else "PREVIOUS: %.2f m") % reach
		lab.font_size = 96
		lab.pixel_size = 0.005
		lab.modulate = Color(0.05, 0.05, 0.06)
		lab.outline_size = 0
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.position = Vector3(-1.0, ty + 1.9, 0.0)
		cmp.add_child(lab)
		for x in int(reach) + 1:  # a metre ruler under the barrel from the trunnions
			var tick := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.05, 0.5 if x % 5 == 0 else 0.25, 0.05)
			tick.mesh = bm
			tick.material_override = ink
			tick.position = Vector3(x, ty - 1.3, 0.0)
			cmp.add_child(tick)
		var rule := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(reach, 0.05, 0.05)
		rule.mesh = rm
		rule.material_override = ink
		rule.position = Vector3(reach * 0.5, ty - 1.4, 0.0)
		cmp.add_child(rule)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.42)
	ground.material_override = gm
	root.add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 200, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 14, 30), Vector3(0, 8, 0))
	shots = [[2.6, "side", _side], [2.8, "q34", _q34], [2.9, "breech", _breech],
		[6.08, "fire", _fire], [10.0, "cool", _fire], [10.3, "length", _length]]


## The right gun's frame: [trunnions, muzzle, outboard, up, forward along the barrel].
func _gun() -> Array:
	var pp: Dictionary = m.pintle_parts[1]
	var tr := (pp["yoke"] as Node3D).global_position
	var mz := m.pintle_muzzle(1)
	var b := (pp["gun"] as Node3D).global_basis.orthonormalized()
	return [tr, mz, b.x, b.y, -b.z]


func _side() -> Array:
	var g := _gun()
	var mid: Vector3 = (g[0] as Vector3).lerp(g[1], 0.45)
	return [mid + (g[2] as Vector3) * 8.0 + (g[3] as Vector3) * 3.6, mid, 50.0]


func _q34() -> Array:
	var g := _gun()
	var mid: Vector3 = (g[0] as Vector3).lerp(g[1], 0.5)
	return [mid + (g[4] as Vector3) * 6.5 + (g[2] as Vector3) * 5.5 + (g[3] as Vector3) * 2.6, mid - (g[4] as Vector3) * 0.5, 50.0]


func _breech() -> Array:
	var g := _gun()
	var c: Vector3 = (g[0] as Vector3) + (g[4] as Vector3) * 1.5
	return [c - (g[4] as Vector3) * 5.0 + (g[2] as Vector3) * 2.6 + (g[3] as Vector3) * 3.2, c, 50.0]


func _fire() -> Array:
	var g := _gun()
	var mz: Vector3 = g[1]
	return [mz - (g[4] as Vector3) * 1.5 + (g[2] as Vector3) * 4.2 + (g[3] as Vector3) * 1.6, mz - (g[4] as Vector3) * 2.6, 45.0]


func _length() -> Array:
	var c := cmp.global_position + Vector3(5.2, 0.9, 0)
	return [c + Vector3(0, 0, 13.0), c, 50.0]


func _process(d: float) -> bool:
	t += minf(d, 1.0 / 30.0)
	if t >= _next_fire and t < 6.0:  # a long burst from the right gun: heat builds
		m.fire_pintle(1)
		_next_fire += 0.25
	var i := _aimed + 1 if _wait == 0 else _aimed
	if i >= shots.size():
		quit()
		return false
	if _wait == 0 and t >= float(shots[i][0]):
		var v: Array = (shots[i][2] as Callable).call()
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1])
		_aimed = i
		_wait = 3
	elif _wait > 0:
		_wait -= 1
		if _wait == 0:
			get_root().get_texture().get_image().save_png("%s_%s.png" % [out, shots[i][1]])
	return false
