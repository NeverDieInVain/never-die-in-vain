extends Node3D
## godot --headless res://tools/evac_ride_test.tscn
const Rides = preload("res://scripts/evac_rides.gd")
const Ride = preload("res://scripts/evac_scooter.gd")
const DT := 1.0 / 60.0
var failed := false
var training = null
var shots_dir := ""
var world_root := self
var cockpit := self
var comms := self
var swarm := self

# Only the external calls made while opening the pod are stubbed.
func set_emergency(_on: bool) -> void:
	pass

func set_outside(_on: bool) -> void:
	pass

func add_radio(_speaker: String, _line: String) -> void:
	pass

func shake_off(_slot: int, _count: int) -> void:
	pass

func floor_at(_point: Vector3) -> float:
	return 0.0


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error("RIDES FAIL " + label)
		failed = true


func tap(action: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	return e


func _ready() -> void:
	if "--ride-preview" in OS.get_cmdline_user_args():
		_preview()
		return
	Terrain.interior = self
	var pilot := PilotMech.new()
	var lr := LastResort.new()
	Game.last_resort = lr
	lr.p = pilot
	lr.m = self
	pilot.alive = true
	pilot.phase = "pod"
	pilot.grounded = true
	pilot.input_enabled = true
	lr._land_t = 0.0
	check(not lr.can_deploy_scooter(), "locked without equipment")
	lr._weev_owned = true
	check(lr.can_deploy_scooter(), "equipment unlocked")
	pilot._unhandled_input(tap("left"))
	check(pilot.pod_ride == Rides.ELECTRIC, "wrap left")
	pilot._unhandled_input(tap("right"))
	check(pilot.pod_ride == Rides.SCOOTER, "wrap right")
	lr.story_lock = true
	check(not lr.scooter_key(), "scripted rescue")
	lr.story_lock = false
	for kind in Rides.IDS.size():
		pilot.phase = "pod"
		pilot.pod_ride = kind
		check(lr.scooter_key() and pilot.phase == "foot" and pilot.scooter.kind == kind, "deploy from pod")
		check(lr.scooter_key() and pilot.scooter == null, "dismount")
		_run(pilot, kind)
	pilot.free()
	lr.free()
	Game.last_resort = null
	Terrain.interior = null
	print("RIDES ", "FAIL" if failed else "PASS")
	get_tree().quit(1 if failed else 0)


func _run(p: PilotMech, kind: int) -> void:
	var s := Ride.new()
	p.scooter = s
	p.pos = Vector3.ZERO
	p.yaw = 0.0
	p.grounded = true
	p.auto = {"w": 1.0, "d": 0.0, "boost": false, "jump": false, "drift": false, "freelook": false}
	s.mount(p, self, {}, kind)
	var peaks: Array[float] = []
	var lengths: Array[float] = []
	var peak := 0.0
	var start := 0.0
	var cycle := Vector3.ZERO
	for tick in (610 if kind == Rides.HOPPER else 210):
		if tick == 85:
			print(Rides.IDS[kind], " cruise ", s.speed)
			if kind == Rides.MANUAL:
				check(s.speed == 4.0, "manual cruise")
				p.auto.w = 0.0
			p.auto.boost = true
		if tick == 110:
			if kind == Rides.MANUAL:
				check(s.speed == 43.0 and s._effect.playing, "standing jet")
				check((int(-1 - s.net_pose().x) & Rides.JET_BIT) != 0, "remote spray")
				p.auto.d = 1.0
			if kind == Rides.ELECTRIC:
				check(s.speed == 16.0 and s._effect.playing, "electric drive and voice")
		if tick == 122:
			if kind == Rides.MANUAL:
				check(absf(p.yaw) > 0.9, "boost turn")
				p.auto.d = 0.0
			if kind != Rides.HOPPER:
				s.press(tap("jump"))
				s.press(tap("descend"))
		var ground := p.grounded
		s.step(p, DT)
		s.model.pose(DT, s.speed, s._steer, 0, not p.grounded, p.boosting, s.trick, s.progress, s.slide)
		if kind == Rides.BMX and tick in [36, 49]:
			var sk := s.model._sk
			var ankle := sk.get_bone_global_pose(sk.find_bone("foot_l")).origin
			if tick == 36:
				cycle = ankle
			else:
				check(cycle.distance_to(ankle) > 0.05, "cycling animation")
		var code := -1 - roundi(s.net_pose().x)
		check(Rides.kind(code) == kind and Rides.stunt(code) == s.trick, "network pose")
		peak = maxf(peak, p.agl)
		if p.grounded and not ground:
			peaks.append(peak)
			lengths.append(-p.pos.z - start)
			start = -p.pos.z
			peak = 0.0
	if kind == Rides.HOPPER:
		print("HOPPER heights ", peaks, " lengths ", lengths)
		check(peaks.size() >= 7 and peaks[0] < 1.2 and peaks[6] > 19.5 and lengths[6] > 50.0, "rebound growth")
		for i in range(1, mini(7, peaks.size())):
			check(peaks[i] > peaks[i-1] and lengths[i] > lengths[i-1], "momentum builds")
		for i in 12:
			s.step(p, DT)
		p.auto.d = 1.0
		s.press(tap("descend"))
		for i in 30:
			s.step(p, DT)
		check(absf(p.yaw) < 0.11, "limited air steering")
		check("STAR JUMP" in s.combo, "star jump")
	elif kind == Rides.ELECTRIC:
		check(peaks.is_empty() and not p.boosting and s.score == 0, "no abilities")
	else:
		check(s.score > 0 and peaks.size() == 1, "landed " + Rides.TRICKS[kind][5])
	if kind == Rides.MANUAL:
		check(not p.boosting and s.charge < 0.25 and not s._effect.playing, "pressure cutout")
		p.auto.boost = false
		for i in 120:
			s.step(p, DT)
		check(s.charge > 0.4, "pressure recharge")
		check(s.speed == 0.0, "coast to rest")
		p.auto.w = 1.0
		for i in 30:
			s.step(p, DT)
	p.auto.w = -1.0
	p.auto.boost = false
	for i in 200:
		s.step(p, DT)
		if p.grounded and absf(s.speed) < 0.1:
			break
	check(p.grounded and absf(s.speed) < 0.1 and s.bounce == 0, "brake " + Rides.IDS[kind])
	s.release(p)
	if s._effect:
		check(not s._effect.playing, "audio stopped")
	p.scooter = null

# Optional pose inspection with -- --ride-preview, written to the test user directory.
func _preview() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.12
	var light := DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-55, 35, 0)
	light.shadow_enabled = true
	light.light_energy = 1.7
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8295a0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f0f4ff")
	env.ambient_light_energy = 0.75
	camera.environment = env
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.material_override = preload("res://scripts/evac_scooter_model.gd")._paint("586573")
	floor_mesh.scale = Vector3.ONE * 25
	add_child(floor_mesh)
	var models := []
	for i in 4:
		var model := preload("res://scripts/evac_ride_model.gd").new(i + 1)
		add_child(model)
		model.build({})
		model.position.x = (i - 1.5) * 1.88
		models.append(model)
	for view in 4:
		camera.position = Vector3(0, 1.8, 8)
		camera.look_at(Vector3(0, 0.83, 0))
		for model in models:
			model.rotation.y = [-1.22, 1.94, 0.5, 3.14][view]
		for frame in 24:
			for model in models:
				model.pose(DT, 9.0, 0.0, 0.0, false, view == 2, 0, 0.0)
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		print("CAPTURE ", view, " ", image.save_png("user://rides%d.png" % view))
	get_tree().quit()
