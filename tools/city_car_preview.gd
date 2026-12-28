extends Node3D
## THE CITY PLANNER's parked cars lined up (CityBuild.CARS with its repaint, shaders/city_car.gdshader): a picture to judge
## them by, docs/cities/cars/lineup.png. Windowed (it renders).
##
##   godot --path . res://tools/city_car_preview.tscn   (a scene, so the autoloads CityBuild leans on are there)

var frames := 0


func _ready() -> void:
	var root3 := self
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root3.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.shadow_enabled = true
	root3.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 60)
	ground.mesh = pm
	ground.material_override = CityBuild._concrete(Color(0.97, 0.98, 1.0), 1.0 / 5.0)
	root3.add_child(ground)
	if OS.get_environment("CARSET") == "bus":  # (CARSET=bus: every bus in the pack, as imported, in a row: docs/cities/cars/buses.png)
		for i in 10:
			var bi := (load("res://assets/vehicles/civil_buses/transport_bus_%03d.glb" % (i + 1)) as PackedScene).instantiate() as Node3D
			bi.position = Vector3(-36.0 + i * 8.0, 0, 0)
			bi.rotation.y = 0.5
			root3.add_child(bi)
	else:
		var cars: Array = []
		for i in CityBuild.CARS.size():
			cars.append([Vector2(-17.5 + i * 5.0, 0.0), 0.6 if i % 2 == 0 else PI + 0.6, i * 129])
		var cp := CityPlan.new()
		cp.cars = cars
		CityBuild._cars(root3, cp, func(_q: Vector2) -> float: return 0.0)
	var cam := Camera3D.new()
	cam.fov = 40
	root3.add_child(cam)
	cam.look_at_from_position(Vector3(OS.get_environment("CARCAM_X").to_float(), float(OS.get_environment("CARCAM_Y")) if OS.get_environment("CARCAM_Y") != "" else 13.0, float(OS.get_environment("CARCAM_Z")) if OS.get_environment("CARCAM_Z") != "" else 30.0), Vector3(OS.get_environment("CARCAM_X").to_float(), 0.6, 0))


func _process(_d: float) -> void:
	frames += 1
	if frames == 20:
		get_viewport().get_texture().get_image().save_png("res://docs/cities/cars/%s.png" % ("buses" if OS.get_environment("CARSET") == "bus" else "lineup"))
		print("CARS lineup saved")
		get_tree().quit()

