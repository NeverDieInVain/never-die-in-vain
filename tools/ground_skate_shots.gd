extends Node3D
## THE GROUND SKATE (scripts/ground_skate.gd) on a bare stage: each machine driven along flat ground as the game drives it, seen
## from the side, the front quarter and the chase camera's place, with a check that the soles are on the ground.
## Usage: godot --path . --resolution 900x600 --fixed-fps 60 res://tools/ground_skate_shots.tscn -- <out dir> [--styles=f4,f15,t94] [--cases=cruise,...] [--ground-skate=off]
## Headless it takes no pictures: the checks alone. Out: <dir>/<style>_<case>_<view>.png and a GSKATE line each.

## [height over the ground, on the legs (Shift's sprint), the way it goes (right, ahead), m/s, throttle, aim pitch]
const CASES := {
	"cruise": [4.0, false, Vector2(0, 1), 70.0, 0.8, 0.0],
	"sprint": [0.0, true, Vector2(0, 1), 70.0, 1.0, 0.0],
	"right": [4.0, false, Vector2(1, 0.15), 60.0, 0.8, 0.0],
	"left": [4.0, false, Vector2(-1, 0.15), 60.0, 0.8, 0.0],
	"diag": [4.0, false, Vector2(0.7, 0.7), 60.0, 0.8, 0.0],
	"back": [0.0, true, Vector2(0, -1), 40.0, 1.0, 0.0],
	"aimlow": [4.0, false, Vector2(0, 1), 70.0, 0.8, -40.0],
	"mid": [8.0, false, Vector2(0, 1), 70.0, 0.8, 0.0],
	"high": [14.0, false, Vector2(0, 1), 70.0, 0.8, 0.0],
	"still": [4.0, false, Vector2(0, 1), 0.0, 0.5, 0.0],
}
## "motion": one run through every way in and out of it, [until s, height, on the legs, way, m/s, throttle]; the biggest step any
## joint makes between two frames in each stretch is printed (degrees; the hips' height in m): a snap shows as a big one.
const MOTION := [[1.0, 4.0, false, Vector2(0, 1), 0.0, 0.5], [2.5, 4.0, false, Vector2(0, 1), 80.0, 0.9], [4.0, 14.0, false, Vector2(0, 1), 80.0, 0.9],
	[5.5, 3.0, false, Vector2(0, 1), 80.0, 0.9], [7.0, 3.0, false, Vector2(1, 0.2), 70.0, 0.9], [8.5, 3.0, false, Vector2(-1, 0.2), 70.0, 0.9],
	[10.0, 3.0, false, Vector2(0, -1), 50.0, 0.9], [11.5, 0.0, true, Vector2(0, 1), 60.0, 1.0], [13.0, 0.0, true, Vector2(0, 1), 18.0, 0.0],
	[14.5, 0.0, true, Vector2(0, 1), 80.0, 1.0], [15.5, 2.5, false, Vector2(1, 0), 120.0, 1.3], [17.0, 0.0, true, Vector2(0, 1), 0.0, 0.0]]
const VIEWS := {"side": Vector3(-34, 8, -3), "front": Vector3(-20, 7, -27), "chase": Vector3(0, 13, 34)}
const HOLD := 130  # frames a case runs before its pictures

var out := "."
var styles: Array = ["f4", "f15", "t94"]
var cases: Array = CASES.keys()
var jobs: Array = []
var m: MechModel
var cam: Camera3D
var stage: Node3D
var floor_mi: MeshInstance3D
var n := 0
var motion := false
var mt := 0.0
var mk := 0
var mv := Vector2.ZERO
var prev: Array = []
var worst: Array = [0.0, "", 0.0]
var vi := -1
var lo := [INF, INF]
var hi := [-INF, -INF]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--styles="):
			styles = Array(a.substr(9).split(","))
		elif a.begins_with("--cases="):
			cases = Array(a.substr(8).split(","))
		elif a.begins_with("--row="):  # (tried over every machine's row: --row=reach:0.7/0.5,pitch:-30)
			for kv in a.substr(6).split(","):
				var v := kv.get_slice(":", 1)
				GroundSkate._try[kv.get_slice(":", 0)] = Vector2(float(v.get_slice("/", 0)), float(v.get_slice("/", 1))) if "/" in v else float(v)
		elif a == "--motion":
			motion = true
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	MechModel.ground_fn = func(_x: float, _z: float) -> float: return 0.0
	stage = Node3D.new()
	add_child(stage)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -150, 0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.78)
	env.environment.ambient_light_color = Color(0.62, 0.62, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.add_child(env)
	floor_mi = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	floor_mi.mesh = pm
	var mat := StandardMaterial3D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	for k in 4:
		img.set_pixel(k % 2, k / 2, Color(0.5, 0.52, 0.5) if (k % 2 + k / 2) % 2 == 0 else Color(0.43, 0.45, 0.43))
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(40, 40, 1)
	floor_mi.material_override = mat
	stage.add_child(floor_mi)
	cam = Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	cam.current = true
	for s in styles:
		for c in cases:
			jobs.append([s, c])


func _start() -> void:
	GroundSkate.enabled = not ("--ground-skate=off" in OS.get_cmdline_user_args())  # (off in the settings to start with)
	if m != null:
		m.queue_free()
	var liv: Dictionary = Livery.normalize(Livery.DEFAULT)
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, jobs[0][0])
	stage.add_child(m)
	m.anim_lod = false  # (posed every frame)
	m.position = Vector3(0, CASES[jobs[0][1]][0], 0)
	n = 0
	vi = -1
	lo = [INF, INF]
	hi = [-INF, -INF]


func _process(dt: float) -> void:
	if jobs.is_empty():
		MechModel.ground_fn = Callable()
		get_tree().quit()
		return
	if m == null or n == 0:
		_start()
	n += 1
	if motion:
		_motion_step(dt)
		return
	var c: Array = CASES[jobs[0][1]]
	var d: Vector2 = (c[2] as Vector2).normalized()
	m.position += Vector3(d.x, 0, -d.y) * float(c[3]) * dt
	m.grounded = c[1]
	m.throttle = c[4]
	m.brake_sure = true
	m.thrust_dir = Vector3(d.x, 0.25, -d.y) if float(c[3]) > 0.0 else Vector3(0, 0.6, 0)
	m.skim_k = 1.0 if c[1] else 0.0
	m.aim = Vector2(deg_to_rad(float(c[5])), 0.0)
	floor_mi.position = Vector3(snappedf(m.position.x, 10.0), 0, snappedf(m.position.z, 10.0))
	if n > 60 and m._gsk_now > 0.99:
		for i in 2:
			var h := m.feet[i].global_position.y - m._ankle
			lo[i] = minf(lo[i], h)
			hi[i] = maxf(hi[i], h)
	var head := DisplayServer.get_name() == "headless"
	if n >= HOLD:
		var k := (n - HOLD) / 4
		var names := VIEWS.keys()
		if (n - HOLD) % 4 == 3 and not head:
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, jobs[0][0], jobs[0][1], names[k]])
		if head or k >= names.size() or (k == names.size() - 1 and (n - HOLD) % 4 == 3):
			var j: Array = []
			for i in 2:
				j.append("thigh %.0f knee %.0f" % [rad_to_deg(asin(clampf(-(m.legs[i].global_basis.y.z), -1.0, 1.0))), rad_to_deg(m.shins[i].rotation.x)])
			print("GSKATE %s %s: on %.2f | ankle over its flat height L %.2f..%.2f R %.2f..%.2f m | hull %.0f deg, hips %.1f m over the ground | L %s, R %s" % [jobs[0][0], jobs[0][1],
				m._gsk_now, lo[0], hi[0], lo[1], hi[1], rad_to_deg(m.hips.rotation.x), m.hips.global_position.y, j[0], j[1]])
			jobs.pop_front()
			n = 0
			return
		vi = k
	var v: Vector3 = VIEWS.values()[maxi(vi, 0)]
	cam.look_at_from_position(m.position + v, Vector3(m.position.x, 6.5, m.position.z))


func _motion_step(dt: float) -> void:
	mt += dt
	if mk < MOTION.size() and mt >= float(MOTION[mk][0]):
		print("GSMOTION %s %2d (%.1f s: %.0f m, %s, way %s, %.0f m/s): most a joint turned in a frame %.1f deg (%s), hips %.2f m | on %.2f" % [jobs[0][0], mk, mt, MOTION[mk][1],
			"legs" if MOTION[mk][2] else "units", MOTION[mk][3], MOTION[mk][4], worst[0], worst[1], worst[2], m._gsk_now])
		worst = [0.0, "", 0.0]
		mk += 1
	if mk >= MOTION.size():
		mt = 0.0
		mk = 0
		mv = Vector2.ZERO
		prev = []
		n = 0
		var st: String = jobs[0][0]
		while not jobs.is_empty() and jobs[0][0] == st:
			jobs.pop_front()
		return
	var c: Array = MOTION[mk]
	var d: Vector2 = (c[3] as Vector2).normalized()
	mv = mv.move_toward(d * float(c[4]), dt * 70.0)
	m.position += Vector3(mv.x * dt, 0.0, -mv.y * dt)
	m.position.y = move_toward(m.position.y, float(c[1]), dt * 12.0)
	m.grounded = c[2] and m.position.y <= 0.01
	m.throttle = c[5]
	m.brake_sure = true
	m.thrust_dir = Vector3(d.x, 0.25, -d.y) if float(c[4]) > 0.0 else Vector3(0, 0.6, 0)
	var js := {"hips": m.hips, "chest": m.torso, "thigh L": m.legs[0], "thigh R": m.legs[1], "shin L": m.shins[0], "shin R": m.shins[1], "foot L": m.feet[0], "foot R": m.feet[1]}
	var now: Array = []
	for k in js:
		now.append((js[k] as Node3D).basis.get_rotation_quaternion())
	if mt > 0.3 and not prev.is_empty():
		for k in now.size():
			var a := rad_to_deg((prev[k] as Quaternion).angle_to(now[k]))
			if a > worst[0]:
				worst[0] = a
				worst[1] = "%s at %.2f s" % [js.keys()[k], mt]
		worst[2] = maxf(worst[2], absf(float(prev[now.size()]) - m.hips.position.y))
	now.append(m.hips.position.y)
	prev = now
	cam.look_at_from_position(m.position + Vector3(-34, 8, -3), m.position + Vector3(0, 6, 0))
