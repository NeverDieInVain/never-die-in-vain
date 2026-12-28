extends SceneTree
## The t89n's skinned body (docs/tsf_t89_meshy.md, round 3) in motion: walk / run cycle strips, the joints
## bent close up, and how far a planted foot slides.
## Usage (windowed, muted, a few seconds):
##   godot --path . --resolution 1280x720 --fixed-fps 60 -s tools/preview_t89n_skin.gd -- OUT.png MODE [SPEED] [STYLE]
## MODE: cycle_side / cycle_front (8 frames over one gait cycle at SPEED m/s, default 13: the walk; 33 the
##       run), bend (a deep crouch then the arms up: knees, hips and elbows close up, 4 shots), joints (the left
##       knee set at 0, 30, 60, 90 degrees and the ankle at +-30, close up, side on), stand (front,
##       3/4, side and back, standing)
## STYLE: a MechModel style (default t89n), for comparing.
## Prints the planted feet's slide: per footfall, how far the sole moved along the ground while it was down.

var out := "shots/t89n_skin.png"
var mode := "cycle_side"
var close := false  # (cycles: the legs close up)
var _gait := {}  # gait bin (8 per cycle, the left leg's phase) -> [knee min, knee max, thigh min, thigh max, splay min, splay max, hips x min, max, roll min, max]
var speed := 13.0
var style := "t89n"
var m: MechModel
var cam: Camera3D
var frame := 0
var shots: Array[Image] = []
var _next_k := 0
var _ph0 := -1.0
var _pending := -1
var _foot_down: Array = [null, null]  # per foot: where the sole first touched (or null in the air)
var _slides: Array[float] = []
var _fwd_slide := 0.0  # the last flat sole's slide along z (- forward: the cycle runs too slow)
var _fwd_sum := 0.0
var _video := false
var _lift: Array = [[], []]  # per foot: its distances from where it touched, while down
var _trk := {"hy": [], "ch": [], "down": []}  # per frame: the hips' height, the chest's pitch (deg), each foot down

const LAG := 2  # frames from a camera move to the image showing it


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		mode = a[1]
	if a.size() > 2 and a[2] != "-":
		speed = float(a[2])
	if a.size() > 3:
		style = a[3]
	close = a.size() > 4 and a[4] == "close"
	var root := Node3D.new()
	get_root().add_child(root)
	var liv := Livery.normalize(Livery.DEFAULT)
	if not liv.has("rifle") or String(liv["rifle"]) == "":
		liv["rifle"] = WeaponMeshes.DEFAULT_RIFLE
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	root.add_child(m)
	# A checker ground: a sliding foot shows against it.
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, Color(0.42, 0.44, 0.4))
	img.set_pixel(1, 1, Color(0.42, 0.44, 0.4))
	img.set_pixel(1, 0, Color(0.5, 0.52, 0.47))
	img.set_pixel(0, 1, Color(0.5, 0.52, 0.47))
	gm.albedo_texture = ImageTexture.create_from_image(img)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	gm.uv1_scale = Vector3(1000, 1000, 1)  # 2 m squares
	g.material_override = gm
	root.add_child(g)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 210, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.66, 0.72)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	cam = Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	cam.current = true
	if mode == "bend":
		m.crouch = 1.0


func _sole(i: int) -> Vector3:
	return m.feet[i].global_transform * Vector3(0, -m._ankle, 0)


## The lowest point of a sole (its heel or its toe), m above the ground.
func _low(i: int) -> float:
	var xf := m.feet[i].global_transform
	var heel := xf * Vector3(0, -m._ankle, float(m.rig["heel"]) * 0.8)
	var toe := xf * Vector3(0, -m._ankle, -float(m.rig["toe"]) * 0.8)
	return minf(heel.y, toe.y)


## The sole flat on the ground: heel and toe both down (the roll at the strike and toe-off isn't a slide).
func _flat(i: int) -> bool:
	var xf := m.feet[i].global_transform
	var heel := xf * Vector3(0, -m._ankle, float(m.rig["heel"]) * 0.8)
	var toe := xf * Vector3(0, -m._ankle, -float(m.rig["toe"]) * 0.8)
	return heel.y < 0.3 and toe.y < 0.3


func _process(_d: float) -> bool:
	frame += 1
	if mode.begins_with("cycle"):
		return _cycle()
	if mode == "video":  # (Movie Maker: a clean side-on clip for video reviews, --quit-after ends it)
		mode = "cycle_side"
		_video = true
		return _cycle()
	if mode == "bend":
		return _bend()
	if mode == "joints":
		return _joints()
	return _stand()


func _cycle() -> bool:
	# Walking straight ahead (-Z) at the speed, the stride advanced as the game's pilots do (speed / 7 m).
	var dt := 1.0 / 60.0
	m.position.z -= speed * dt
	m.stride += speed * dt / 7.0
	var p := m.position
	var dist := 30.0 if close else (52.0 if _video else 62.0)
	var aim_y := 5.0 if close else (10.0 if _video else 8.5)
	if mode == "cycle_side":
		var sd := Vector3(-dist, aim_y + 1.0, 0) if not _video else Vector3(-dist * 0.94, aim_y + 2.0, -dist * 0.34)  # (the clip: 20 degrees round to the front, the chest in view past the shoulder block)
		cam.look_at_from_position(p + sd, p + Vector3(0, aim_y, 0))
	else:
		cam.look_at_from_position(p + Vector3(0, aim_y + 1.0, -dist), p + Vector3(0, aim_y, 0))
	if frame > 180:  # the left leg's joints over its cycle
		var ph0: float = m._ph if m.planted_gait else m.stride
		var b := int(fposmod(ph0 / TAU, 1.0) * 8.0)
		var vals := [rad_to_deg(m.shins[0].rotation.x), rad_to_deg(m.legs[0].rotation.x), rad_to_deg(m.legs[0].rotation.z),
			m.hips.position.x, rad_to_deg(m.hips.rotation.z), m.hips.position.y, -rad_to_deg(m.hips.rotation.x),
			-rad_to_deg((m.hips.basis * m.torso.basis).get_euler().x),  # (the chest's own forward lean in the world)
			m.hips.global_position.z - m.head.global_position.z]  # (the head ahead of the hips, m)
		if not _gait.has(b):
			_gait[b] = [999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0, 999.0, -999.0]
		for k in vals.size():
			_gait[b][k * 2] = minf(_gait[b][k * 2], vals[k])
			_gait[b][k * 2 + 1] = maxf(_gait[b][k * 2 + 1], vals[k])
	# The smoothness and the feet's timing (SMOOTH / FEET in _finish).
	if frame > 180 and mode.begins_with("cycle"):
		(_trk["hy"] as Array).append(m.hips.global_position.y)
		(_trk["ch"] as Array).append(rad_to_deg((m.hips.basis * m.torso.basis).get_euler().x))
		(_trk["down"] as Array).append([_low(0) < 0.25, _low(1) < 0.25])
		if OS.get_environment("T89N_TRK") != "":
			print("TRK f%d ph %.3f hy %.3f hpy %.3f ch %.2f low %.2f %.2f" % [frame, fposmod(m._ph / TAU, 1.0), m.hips.global_position.y, m.hips.position.y, (_trk["ch"] as Array).back(), _low(0), _low(1)])
	# The planted feet: how far a sole moves while it is on the ground.
	if frame > 90:
		for i in 2:
			var s := _sole(i)
			if _flat(i):
				if _foot_down[i] == null:
					_foot_down[i] = s
				else:
					var d := Vector2(s.x - (_foot_down[i] as Vector3).x, s.z - (_foot_down[i] as Vector3).z).length()
					(_lift[i] as Array).append(d)
					_fwd_slide = s.z - (_foot_down[i] as Vector3).z
					if OS.get_environment("T89N_SLIDELOG") != "" and i == 0:
						var ank := m.feet[0].global_position
						print("SL f%d u %.2f dz %.2f ankle_dz %.2f hips_y %.2f" % [frame, fposmod(m._ph / TAU, 1.0), _fwd_slide, ank.z - m.position.z, m.hips.position.y])
			elif _foot_down[i] != null:
				var l: Array = _lift[i]
				_slides.append(l.max() if not l.is_empty() else 0.0)
				_fwd_sum += _fwd_slide
				l.clear()
				_foot_down[i] = null
	if _pending >= 0 and frame >= _pending:
		shots.append(get_root().get_texture().get_image())
		_pending = -1
	var ph: float = m._ph if m.planted_gait else m.stride
	if frame > 180 and _ph0 < 0.0:
		_ph0 = ceil(ph / TAU) * TAU  # the next cycle's start (left heel strike)
	if _ph0 >= 0.0 and _next_k < 8 and ph >= _ph0 + _next_k * TAU / 8.0:
		_pending = frame + LAG
		_next_k += 1
	if not _video and (shots.size() >= 8 or frame > 2400):
		_finish()
	return false


func _bend() -> bool:
	var p := m.position
	if frame == 120:
		_shot_at(p + Vector3(-30, 7, -6), p + Vector3(-2.5, 6.0, 0))  # the knees, side on
	elif frame == 125:
		_shot_at(p + Vector3(-18, 13, -26), p + Vector3(-1.0, 8.5, 0))  # the hips, front quarter
	elif frame == 130:
		m.crouch = 0.0
		m.arms_up = 1.0
		m.aim = Vector2(0.2, 0.0)
	elif frame == 230:
		_shot_at(p + Vector3(-27, 16, -16), p + Vector3(-3.0, 12.5, -2.0))  # the elbows, arms up
	elif frame == 235:
		_shot_at(p + Vector3(24, 19, 16), p + Vector3(3.0, 13.5, 0))  # the right shoulder and elbow from behind
	if _pending >= 0 and frame >= _pending:
		shots.append(get_root().get_texture().get_image())
		_pending = -1
	if shots.size() >= 4:
		_finish()
	return false


## The left leg's joints set by hand (the model's own posing stopped): the knee at 0, 30, 60 and 90 degrees,
## then the ankle at +30 and -30 (toe up / down), side on, close up.
const JOINT_SHOTS := [[0.0, 0.0], [30.0, 0.0], [60.0, 0.0], [90.0, 0.0], [0.0, 30.0], [0.0, -30.0], [0.0, 0.0, 0.0], [0.0, 0.0, 60.0]]  # (a third value: the hip, the left thigh swung forward that far, seen from behind)


func _joints() -> bool:
	if frame == 60:
		m.process_mode = Node.PROCESS_MODE_DISABLED
	var k := (frame - 70) / 6
	if frame >= 70 and (frame - 70) % 6 == 0 and k < JOINT_SHOTS.size():
		var js: Array = JOINT_SHOTS[k]
		for i in 2:
			m.legs[i].rotation = Vector3(deg_to_rad(js[0] * 0.5), 0, 0)
			m.shins[i].rotation = Vector3(deg_to_rad(-js[0]), 0, 0)
			m.feet[i].rotation = Vector3(deg_to_rad(js[0] * 0.5 + js[1]), 0, 0)
		if js.size() > 2:
			m.legs[0].rotation = Vector3(deg_to_rad(js[2]), 0, 0)
		MechT89N.pose_extra(m)
		var at := m.shins[0].global_position if k < 4 else m.feet[0].global_position
		if js.size() > 2:
			at = m.legs[0].global_position
			_shot_at(at + Vector3(-11, 1.5, 9), at)
		else:
			_shot_at(at + Vector3(-14, 0.5, 0), at)
	elif _pending >= 0 and frame >= _pending:
		shots.append(get_root().get_texture().get_image())
		_pending = -1
	if shots.size() >= JOINT_SHOTS.size():
		_finish()
	return false


func _stand() -> bool:
	var dirs := [Vector3(0, 0, -1), Vector3(-0.7, 0, -0.7), Vector3(-1, 0, 0), Vector3(0, 0, 1)]
	if frame >= 120 and frame % 5 == 0 and _pending < 0 and shots.size() < 4:
		var k := (frame - 120) / 5
		_shot_at(Vector3(dirs[k]) * 62 + Vector3(0, 9.5, 0), Vector3(0, 9.2, 0))
	elif _pending >= 0 and frame >= _pending:
		shots.append(get_root().get_texture().get_image())
		_pending = -1
	if shots.size() >= 4:
		_finish()
	return false


## SMOOTH: the largest frame-to-frame change and change of change (a jump shows as a spike well above the rest) of
## the hips' height and the chest's pitch. FEET: frames with both feet off the ground, and how long (a fraction of
## the cycle) each strike comes before the other foot lifts.
func _report_smooth() -> void:
	var hy: Array = _trk["hy"]
	var ch: Array = _trk["ch"]
	var dn: Array = _trk["down"]
	if hy.size() < 10:
		return
	for pair in [["hips y (m)", hy], ["chest pitch (deg)", ch]]:
		var a: Array = pair[1]
		var d1 := 0.0
		var d2 := 0.0
		var d2s := 0.0
		for k in range(2, a.size()):
			d1 = maxf(d1, absf(a[k] - a[k - 1]))
			var dd: float = absf(a[k] - 2.0 * a[k - 1] + a[k - 2])
			d2 = maxf(d2, dd)
			d2s += dd
		print("SMOOTH %s %.0f m/s %s: per frame at most %.3f, its change at most %.4f (mean %.4f)" % [style, speed, pair[0], d1, d2, d2s / (a.size() - 2)])
	var both_off := 0
	var strikes := []  # [frame, foot]
	var lifts := []
	for k in dn.size():
		var f: Array = dn[k]
		if not f[0] and not f[1]:
			both_off += 1
		if k > 0:
			for i in 2:
				if f[i] and not dn[k - 1][i]:
					strikes.append([k, i])
				if not f[i] and dn[k - 1][i]:
					lifts.append([k, i])
	var cyc_frames: float = TAU / maxf((m._gait_ph / maxf(frame / 60.0, 0.01)) / 60.0, 0.0001)
	var margins := []
	for st: Array in strikes:
		for lf: Array in lifts:
			if lf[1] != st[1] and lf[0] >= st[0]:
				margins.append(snappedf((lf[0] - st[0]) / cyc_frames, 0.01))
				break
	print("FEET %s %.0f m/s: %d of %d frames with both feet off the ground; each strike before the other foot lifts by %s of the cycle" % [style, speed, both_off, dn.size(), str(margins)])


func _shot_at(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
	_pending = frame + LAG


func _finish() -> void:
	if mode.begins_with("cycle") and frame > 1:
		var dist := speed * frame / 60.0
		var cycles: float = (m._gait_ph if m.planted_gait else m.stride) / TAU
		print("CADENCE %s %.0f m/s: %.2f steps a second, %.1f m a step" % [style, speed, 2.0 * cycles / (frame / 60.0), dist / maxf(2.0 * cycles, 0.01)])
	if not _slides.is_empty():
		var mx := 0.0
		var sum := 0.0
		for s in _slides:
			mx = maxf(mx, s)
			sum += s
		print("SLIDE %s %.1f m/s: %d footfalls, the flat sole slid %.2f m on average, %.2f m at most (along the walk: %.2f m, - ahead)" % [style, speed, _slides.size(), sum / _slides.size(), mx, _fwd_sum / _slides.size()])
	_report_smooth()
	if not _gait.is_empty():
		print("GAIT %s %.0f m/s, the left leg by eighths of its cycle (0 = heel strike; on the ground to ~0.6 walking, ~0.36 running): knee (- bent), thigh (+ fwd), splay, hips x (m), hips roll, hips height (m), forward lean (hips), the chest's forward lean, the head ahead of the hips (m)" % [style, speed])
		for b in 8:
			if _gait.has(b):
				var g: Array = _gait[b]
				print("GAIT  %d/8  knee %6.1f..%6.1f  thigh %6.1f..%6.1f  splay %5.1f..%5.1f  hips x %5.2f..%5.2f  roll %5.1f..%5.1f  hips y %5.2f..%5.2f  lean %4.1f..%4.1f  chest %4.1f..%4.1f  head ahead %4.2f..%4.2f" % [b, g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7], g[8], g[9], g[10], g[11], g[12], g[13], g[14], g[15], g[16], g[17]])
	if shots.is_empty():
		quit()
		return
	var sw := shots[0].get_width()
	var sh := shots[0].get_height()
	# Each shot cropped to its middle (the machine), side by side.
	var cw := mini(sw, int(sh * 0.62)) if mode.begins_with("cycle") else mini(sw, int(sh * 0.9))
	var sheet := Image.create(cw * shots.size(), sh, false, Image.FORMAT_RGBA8)
	for k in shots.size():
		var im := shots[k]
		im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i((sw - cw) / 2, 0, cw, sh), Vector2i(k * cw, 0))
	sheet.save_png(out)
	print("SAVED ", out)
	quit()
