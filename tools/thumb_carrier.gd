extends Node3D
## Thumbnail render (2026-12-10, the Developer: "me on carrier deck with other TSFs as thumbnail"): the player's own machine (the
## pilot save's livery and kit, as an F-15) in front on the TSF carrier's deck, the rest of the flight on the lifts behind, the
## island and the sea. The sky is left transparent (tools/youtube/hive_beach_f15.py puts the clip's own behind).
## Windowed, self-quitting; run as a scene:
##   godot --path . --audio-driver Dummy res://tools/thumb_carrier.tscn -- <out_dir> [--size=w,h] [--cam=px,py,pz,ax,ay,az]
##     [--fov=f] [--hero=x,z,yaw] [--name=s]   (metres on the deck: the bow -z, the deck's top y 0)
## -> <out_dir>/<name>.png

var out := "."
var nm := "deck"
var size := Vector2i(1920, 1080)
var cam_pos := Vector3(-3, 5, -132)
var cam_at := Vector3(-5, 11, -90)
var fov := 42.0
var hero_at := Vector3(-7, -101, 10)
var frames := 0
var vp: SubViewport
var hero: MechModel


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1).split_floats(",")
		if not a.begins_with("--"):
			out = a
		elif a.begins_with("--size="):
			size = Vector2i(int(v[0]), int(v[1]))
		elif a.begins_with("--cam="):
			cam_pos = Vector3(v[0], v[1], v[2])
			cam_at = Vector3(v[3], v[4], v[5])
		elif a.begins_with("--fov="):
			fov = v[0]
		elif a.begins_with("--hero="):
			hero_at = Vector3(v[0], v[1], v[2])
		elif a.begins_with("--name="):
			nm = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = size
	vp.msaa_3d = Viewport.MSAA_4X
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.68, 0.72, 0.78)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = Color(0.42, 0.45, 0.48)
	e.fog_density = 0.0011
	we.environment = e
	add_child(we)
	var key := DirectionalLight3D.new()  # overcast: soft, from ahead of the bow and above
	key.rotation_degrees = Vector3(-42, 205, 0)
	key.light_energy = 1.0
	key.light_color = Color(0.95, 0.97, 1.0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 320.0
	add_child(key)
	var sea := Node3D.new()  # (the ship's waterline 32 m under the deck; the models' ground is y 0 with no map)
	sea.position.y = -CarrierShip.DECK_Y
	add_child(sea)
	var ocean := CarrierOcean.new()
	sea.add_child(ocean)
	ocean.set_param("deep_col", Color(0.06, 0.08, 0.1))
	var ship := CarrierShip.new("tsf_carrier10")
	sea.add_child(ship)
	for i in ship.elevators.size():
		ship.set_elevator(i, 1.0)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://pilot.json"))
	var mine := Livery.normalize(d["tsf"]).duplicate(true)
	hero = _mech(mine, "f15", Vector3(hero_at.x, 0, hero_at.y), hero_at.z, 4)
	var white := Livery.as_ai(Livery.normalize(Livery.preset("IMPERIAL WHITE")).duplicate(true))
	var slate := Livery.as_ai(Livery.normalize(Livery.preset("KAGEROU SLATE")).duplicate(true))
	_mech(white, "f4", Vector3(16.5, 0, -90), -6, 1)
	_mech(slate, "f4", Vector3(-30.0, 0, -78), 12, 2)
	_mech(slate, "f4", Vector3(16.5, 0, -46), -4, 3)
	_mech(white, "f4", Vector3(-16.5, 0, -46), 4, 5)
	_mech(white, "f4", Vector3(-16.5, 0, 0), 0, 6)
	_mech(slate, "f4", Vector3(16.5, 0, 0), 0, 7)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.far = 14000.0
	vp.add_child(cam)
	cam.current = true
	cam.look_at_from_position(cam_pos, cam_at)


func _mech(liv: Dictionary, style: String, at: Vector3, yaw: float, num: int) -> MechModel:
	var m := MechModel.new(Color.WHITE, Color.WHITE, true, liv, num, style)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.anim_lod = false
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	m.position = at
	m.rotation.y = deg_to_rad(yaw)
	add_child(m)
	m._hands_state()
	return m


func _process(_dt: float) -> void:
	frames += 1
	if frames == 150:
		vp.get_texture().get_image().save_png(out.path_join(nm + ".png"))
		print("saved ", nm)
		get_tree().quit()
