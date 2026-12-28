extends SceneTree
## The BETA overhaul's new animations (E, 2026-10-12) staged one at a time through the swarm's own
## shader on flat ground, driven the way Swarm drives them (the same INSTANCE_CUSTOM codes and
## uniforms, BetaMeshes.anim_x etc.), for clips: run it under Movie Maker.
## Usage: godot --path . --resolution 1280x720 --audio-driver Dummy --write-movie out.avi --fixed-fps 30
##   -s tools/preview_beta_anims.gd -- <scene>    (quits itself when the scene is done)
## Scenes: warrior_reach, grappler_slam, grappler_pin, deaths, destroyer_windup. PREVIEW_AB=1: the first half in the old look (beta_look 0), the rest new.
## (Swarm can't be loaded by a -s tool (autoloads): its numbers are copied here. Keep in step:
## Swarm.KINDS / SHADER_EXTRA, _air_pose, _d_gait's packing, SLAM_WINDUP etc.)

const KINDS := {
	"tank": {"h": 3.5, "leg": 0.75, "scuttle": 12.0, "stride": 0.9, "extra": {"rig": 1, "skin_kind": 1}},
	"warrior": {"h": 2.5, "leg": 0.35, "scuttle": 13.0, "stride": 0.3, "extra": {"skin_kind": 2, "mouth_at": Vector4(0, 1.98, -0.35, 0.3)}},
	"grappler": {"h": 15.6, "leg": 3.9, "scuttle": 6.5, "stride": 2.2, "extra": {"rig": 2, "corpse_kind": 1, "detail_m": 5.0, "skin_kind": 3, "mouth_at": Vector4(0, 13.2, -2.6, 2.6)}},
	"destroyer": {"h": 17.0, "leg": 2.2, "scuttle": 9.0, "stride": 1.3, "extra": {"leg_wave": 0.55, "bound": 1.0, "top_speed": 56.0, "corpse_kind": 2, "detail_m": 6.0, "skin_kind": 4, "mouth_at": Vector4(0, 3.7, -16.4, 3.2)}},
	"laser": {"h": 3.0, "leg": 0.6, "scuttle": 2.0, "stride": 0.2, "extra": {"corpse_kind": 3, "skin_kind": 5, "mouth_at": Vector4(0, 0, 0, 0)}},
}
const SLAM_WINDUP := 1.2
const SLAM_STRIKE := 0.2
const SLAM_END := 1.65
const SWIPE_WINDUP := 0.42
const SWIPE_STRIKE := 0.16
const SWIPE_END := 0.95

var scene := "deaths"
var cam: Camera3D
var top: Node3D
var shader: Shader
var t := 0.0
var bt := 0.0
var dur := 8.0
var ab := false
var tick: Callable
var st := {}  # the scene's own state


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		scene = args[0]
	ab = OS.get_environment("PREVIEW_AB") != ""
	top = Node3D.new()
	get_root().add_child(top)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	top.add_child(sun)
	var sd := Basis.from_euler(sun.rotation).z
	RenderingServer.global_shader_parameter_set("beta_sun", Vector4(sd.x, sd.y, sd.z, 1.0))
	RenderingServer.global_shader_parameter_set("beta_look", 0.0 if ab else 1.0)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.58, 0.63, 0.68)
	env.environment.ambient_light_color = Color(0.58, 0.58, 0.62)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	top.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.42, 0.34)
	ground.material_override = gm
	top.add_child(ground)
	cam = Camera3D.new()
	top.add_child(cam)
	cam.current = true
	cam.fov = 50.0
	var src: String = (load("res://shaders/swarm.gdshader") as Shader).code
	src = src.replace("#include \"res://shaders/height.gdshaderinc\"", "uniform vec2 origin_xz;\nfloat terrain_height(vec2 p) { return 0.0; }")
	shader = Shader.new()
	shader.code = src
	if not has_method("_s_" + scene):
		push_error("no scene " + scene)
		quit(1)
		return
	call("_s_" + scene)


func _process(d: float) -> bool:
	t += d
	bt = fmod(bt + d, 1024.0)
	RenderingServer.global_shader_parameter_set("beta_t", bt)
	if ab:
		RenderingServer.global_shader_parameter_set("beta_look", 0.0 if t < dur * 0.5 else 1.0)
	if tick.is_valid():
		tick.call(d)
	if t >= dur:
		quit()
	return false


# --- helpers ---
func _mat(kind: String, dead := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	var k: Dictionary = KINDS[kind]
	m.set_shader_parameter("body_h", k["h"])
	m.set_shader_parameter("leg_height", k["leg"])
	m.set_shader_parameter("scuttle_speed", k["scuttle"])
	m.set_shader_parameter("stride_len", k["stride"])
	for p in k["extra"]:
		m.set_shader_parameter(p, k["extra"][p])
	if kind == "warrior":
		var rig := BetaMeshes.soldier_rig()
		for p in rig:
			m.set_shader_parameter(p, rig[p])
	if dead:
		m.set_shader_parameter("corpse_kind", 4)
	return m


func _mm(mesh: Mesh, mat: Material, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	top.add_child(mmi)
	return mm


func _box(size: Vector3, at: Vector3, col := Color(0.42, 0.45, 0.4), rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	top.add_child(mi)
	return mi


## A stand-in TSF on its feet facing +z (its front toward the BETA at -z... at +z): legs, hull, head.
func _tsf(at: Vector3) -> void:
	_box(Vector3(1.6, 7.0, 1.8), at + Vector3(-1.8, 3.5, 0))
	_box(Vector3(1.6, 7.0, 1.8), at + Vector3(1.8, 3.5, 0))
	_box(Vector3(5.2, 5.0, 3.6), at + Vector3(0, 9.5, 0))
	_box(Vector3(1.6, 1.4, 1.6), at + Vector3(0, 12.7, 0))


func _look(from: Vector3, at: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, at)


static func _air_pose(ta: float) -> float:  # = Swarm._air_pose
	return -1.0 - clampf((ta - 0.08) / 0.24, 0.0, 1.0)


static func _hash01(n: float) -> float:
	var v := sin(n * 12.9898) * 43758.5453
	return v - floorf(v)


# --- 2: the Warrior-class reaching, rearing back and striking (a downed machine: it bites) ---
func _s_warrior_reach() -> void:
	dur = 10.0
	# A downed TSF lying across the ground (its hull, a leg), the prey at the hatch end.
	_box(Vector3(5.0, 3.4, 9.0), Vector3(0, 1.7, 0), Color(0.42, 0.45, 0.4))
	_box(Vector3(1.6, 1.6, 7.0), Vector3(-1.8, 0.8, 8.0), Color(0.4, 0.43, 0.38))
	var n := 7
	st["mm"] = _mm(BetaMeshes.warrior(), _mat("warrior"), n)
	var ps := []
	var goal := []
	for i in n:
		var gx := -3.0 + 6.0 * float(i) / float(n - 1)
		ps.append(Vector3(gx * 3.0, 0, -26.0 - 2.0 * float(i % 3)))
		goal.append(Vector3(gx, 0, -6.0 - 0.9 * float(i % 2)))
	st["p"] = ps
	st["g"] = goal
	st["x"] = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
	st["z"] = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
	st["bite"] = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
	_look(Vector3(4.2, 2.0, -11.0), Vector3(-0.8, 1.5, -6.3), 50.0)
	tick = _t_warrior_reach


func _t_warrior_reach(d: float) -> void:
	var mm: MultiMesh = st["mm"]
	var ps: Array = st["p"]
	var goal: Array = st["g"]
	var xs: PackedFloat32Array = st["x"]
	var zs: PackedFloat32Array = st["z"]
	var bites: PackedFloat32Array = st["bite"]
	for i in ps.size():
		var p: Vector3 = ps[i]
		var g: Vector3 = goal[i]
		var to := g - p
		var dl := to.length()
		if dl > 0.05:
			p += to / dl * minf(9.0 * d, dl)
		ps[i] = p
		var dt := maxf(-4.5 - p.z, 0.0)  # (to the hull's side)
		var reach := 1 if dt < 10.0 else 0
		if (xs[i] < -0.5) != (reach == 1):
			xs[i] = BetaMeshes.anim_x(1 - reach, reach, bt)
		bites[i] -= d
		if dt < 7.0 and bites[i] <= 0.0:
			bites[i] = 1.2
			zs[i] = 1.0 + bt
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI), p))
		mm.set_instance_custom_data(i, Color(xs[i], 0, zs[i], float(i) * 2.3 + 0.7))
	st["x"] = xs
	st["z"] = zs
	st["bite"] = bites


# --- 3a: the Grappler-class slam and its tell (Swarm._do_swing's standalone mesh and timeline) ---
func _s_grappler_slam() -> void:
	dur = 9.0
	_tsf(Vector3(0, 0, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.grappler()
	var m := _mat("grappler")
	m.set_shader_parameter("gait_on", 0.0)
	m.set_shader_parameter("sweep_side", 1.0)
	mi.material_override = m
	top.add_child(mi)
	st["mi"] = mi
	st["base"] = Vector3(0, 0, -14.0)
	_look(Vector3(-30.0, 11.0, -12.0), Vector3(0, 8.0, -9.0), 50.0)
	tick = _t_grappler_slam


func _t_grappler_slam(_d: float) -> void:
	var mi: MeshInstance3D = st["mi"]
	var m := mi.material_override as ShaderMaterial
	if t >= 4.5 and not st.has("cam2"):
		st["cam2"] = true
		_look(Vector3(8.0, 6.0, 16.0), Vector3(0, 10.0, -14.0), 55.0)  # (the second: from the prey's shoulder)
	# Swarm._do_swing's slam, from t 0.8 s and again from 4.8 s (it holds its guard between).
	var ts := t - 0.8 if t < 4.8 else t - 4.8
	var wind := SLAM_WINDUP
	var strike := SLAM_STRIKE
	var end := SLAM_END
	var pitch := 0.0
	var lunge := 0.0
	var lift := 0.0
	var raise := 0.0
	var tell := 0.0
	if ts >= 0.0 and ts < end + 0.5:
		if ts < wind:
			var k := ts / wind
			var e := k * (2.0 - k)
			pitch = 0.75 * e + 0.035 * sin(ts * 38.0) * k
			raise = 1.0 * e
			lift = 3.5 * e
			tell = smoothstep(0.0, wind * 0.4, ts)
		elif ts < wind + strike:
			var k := (ts - wind) / strike
			pitch = lerpf(0.75, -0.55, k * k)
			raise = lerpf(1.0, -1.15, k * k)
			lift = lerpf(3.5, -0.6, k)
			lunge = 7.5 * k
			tell = 1.0 - k
		else:
			var k := clampf((ts - wind - strike) / (end - wind - strike), 0.0, 1.0)
			pitch = lerpf(-0.55, 0.0, k)
			raise = lerpf(-1.15, 0.0, k)
			lift = lerpf(-0.6, 0.0, k)
			lunge = lerpf(7.5, 0.0, k)
	m.set_shader_parameter("arm_raise", raise)
	m.set_shader_parameter("abd_pitch", -pitch * 0.85)
	m.set_shader_parameter("slam_tell", tell)
	var base: Vector3 = st["base"]
	var fwd := Vector3(0, 0, 1)
	mi.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, pitch), base + fwd * lunge + Vector3(0, lift, 0))


# --- 3b: Grappler-class pinning a downed machine, hauling at it ---
func _s_grappler_pin() -> void:
	dur = 9.0
	_box(Vector3(5.0, 3.4, 10.0), Vector3(0, 1.7, 0), Color(0.42, 0.45, 0.4), Vector3(0, deg_to_rad(90), 0))
	# Braced against it between blows, pinning it (z 4 + 8: Swarm._anim_step), off to the side...
	var mm := _mm(BetaMeshes.grappler(), _mat("grappler"), 1)
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-15.5, 0, 2.0)))
	mm.set_instance_custom_data(0, Color(0, 0, 12.0, 1.3))
	# ...and one slamming it, its clubs left hooked in, dragging it (Swarm._do_swing's swing_pin).
	var mi := MeshInstance3D.new()
	mi.mesh = BetaMeshes.grappler()
	var m := _mat("grappler")
	m.set_shader_parameter("gait_on", 0.0)
	mi.material_override = m
	top.add_child(mi)
	st["mi"] = mi
	_look(Vector3(-36.0, 13.0, -40.0), Vector3(-5.0, 4.0, -6.0), 55.0)
	tick = _t_grappler_pin


func _t_grappler_pin(_d: float) -> void:
	var mi: MeshInstance3D = st["mi"]
	var m := mi.material_override as ShaderMaterial
	var ts := fmod(t, 3.2) - 0.3
	var wind := SLAM_WINDUP
	var strike := SLAM_STRIKE
	var end := SLAM_END
	var pitch := 0.0
	var lunge := 0.0
	var lift := 0.0
	var raise := 0.0
	var tell := 0.0
	var pinv := 0.0
	if ts >= 0.0 and ts < wind:
		var k := ts / wind
		var e := k * (2.0 - k)
		pitch = 0.75 * e + 0.035 * sin(ts * 38.0) * k
		raise = 1.0 * e
		lift = 3.5 * e
		tell = smoothstep(0.0, wind * 0.4, ts)
	elif ts >= wind and ts < wind + strike:
		var k := (ts - wind) / strike
		pitch = lerpf(0.75, -0.55, k * k)
		raise = lerpf(1.0, -1.15, k * k)
		lift = lerpf(3.5, -0.6, k)
		lunge = 7.5 * k
		tell = 1.0 - k
	elif ts >= wind + strike and ts < end:
		var k := clampf((ts - wind - strike) / (end - wind - strike), 0.0, 1.0)
		pitch = lerpf(-0.55, 0.0, k)
		raise = lerpf(-1.15, 0.0, k)
		lift = lerpf(-0.6, 0.0, k)
		lunge = lerpf(7.5, 0.0, k)
		pinv = smoothstep(0.0, 0.15, k) * (1.0 - smoothstep(0.7, 1.0, k))
		raise = lerpf(raise, -0.6, pinv)
		pitch += 0.12 * pinv
	m.set_shader_parameter("arm_raise", raise)
	m.set_shader_parameter("abd_pitch", -pitch * 0.85)
	m.set_shader_parameter("slam_tell", tell)
	m.set_shader_parameter("swing_pin", pinv)
	mi.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, pitch), Vector3(0, 0, -21.0) + Vector3(0, 0, 1) * lunge + Vector3(0, lift, 0))


# --- 4: deaths: thrash, collapse, curl on the live mesh, then the prebuilt corpse (Swarm._die /
# _settle_falls), one kind a shot (each dies twice, two poses), then a crush of Tank-class at once ---
const DEATH_T := 1.0
## [kind, camera from, look at] a shot, SHOT_T s each; the last: the crowd.
const DEATH_SHOTS := [["tank", Vector3(-6.5, 3.5, -7.5), Vector3(0, 1.0, 0)], ["warrior", Vector3(-3.6, 2.2, -5.0), Vector3(0, 0.9, 0)],
	["grappler", Vector3(-26.0, 12.0, -30.0), Vector3(0, 4.0, 2.0)], ["destroyer", Vector3(-34.0, 16.0, -40.0), Vector3(0, 5.0, 2.0)],
	["crowd", Vector3(-14.0, 12.0, -30.0), Vector3(0, 0.0, 0.0)]]
const SHOT_T := 3.2


func _s_deaths() -> void:
	dur = SHOT_T * DEATH_SHOTS.size()
	st["live"] = {}
	st["dead"] = {}
	for sh in DEATH_SHOTS:
		var k: String = sh[0]
		if k == "crowd":
			continue
		var mesh: Mesh = {"tank": BetaMeshes.tank(), "warrior": BetaMeshes.warrior(), "grappler": BetaMeshes.grappler(),
			"destroyer": BetaMeshes.destroyer()}[k]
		st["live"][k] = _mm(mesh, _mat(k), 1)
		var dm: Mesh = BetaMeshes.tank_dead(2) if k == "tank" else BetaMeshes.corpse_variant(k, 0)
		st["dead"][k] = _mm(dm, _mat(k, true), 1)
	var n := 30
	st["crowd"] = _mm(BetaMeshes.tank(), _mat("tank"), n)
	st["crowd_d"] = _mm(BetaMeshes.tank_dead(1), _mat("tank", true), n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var cp := []
	for j in n:
		cp.append(Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-10, 14)))
	st["cp"] = cp
	st["shot"] = -1
	tick = _t_deaths


func _t_deaths(_d: float) -> void:
	var gone := Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	var si := mini(int(t / SHOT_T), DEATH_SHOTS.size() - 1)
	var lt := t - float(si) * SHOT_T
	if si != int(st["shot"]):
		st["shot"] = si
		_look(DEATH_SHOTS[si][1], DEATH_SHOTS[si][2], 50.0)
	for j in DEATH_SHOTS.size() - 1:
		var k: String = DEATH_SHOTS[j][0]
		var lm: MultiMesh = st["live"][k]
		var dm: MultiMesh = st["dead"][k]
		if j != si:
			lm.set_instance_transform(0, gone)
			dm.set_instance_transform(0, gone)
			continue
		var second := lt >= SHOT_T * 0.5
		var since := lt - (SHOT_T * 0.5 + 0.3 if second else 0.3)
		var xf := Transform3D(Basis(Vector3.UP, PI * 0.75), Vector3.ZERO)
		var seed := 0.21 + (0.53 if second else 0.0)
		var pose := 1.0 if second else 0.0
		var ph := 1.9
		if since < 0.0:
			lm.set_instance_transform(0, xf)
			lm.set_instance_custom_data(0, Color(0, 0, -1.0 if k == "destroyer" else 0.0, ph))
			dm.set_instance_transform(0, gone)
		elif since < DEATH_T:
			lm.set_instance_transform(0, xf)
			lm.set_instance_custom_data(0, Color(1.0 + pose, seed, 1.0 + fposmod(bt - since, 1024.0), ph))
			dm.set_instance_transform(0, gone)
		else:
			lm.set_instance_transform(0, gone)
			dm.set_instance_transform(0, xf)
			dm.set_instance_custom_data(0, Color(1.0 + pose, seed, 0.0, ph))
	var cm: MultiMesh = st["crowd"]
	var cd: MultiMesh = st["crowd_d"]
	var cp: Array = st["cp"]
	var crowd := si == DEATH_SHOTS.size() - 1
	for j in cp.size():
		var p: Vector3 = cp[j]
		var xf := Transform3D(Basis(Vector3.UP, PI + float(j) * 0.7), p)
		var since := lt - 0.8 - 0.03 * float(j % 5)
		if not crowd:
			cm.set_instance_transform(j, gone)
			cd.set_instance_transform(j, gone)
		elif since < 0.0:
			cm.set_instance_transform(j, xf)
			cm.set_instance_custom_data(j, Color(0, 0, 0, float(j) + 0.5))
			cd.set_instance_transform(j, gone)
		elif since < DEATH_T:
			cm.set_instance_transform(j, xf)
			cm.set_instance_custom_data(j, Color(1.0 + float(j % 5), float(j) * 0.137 + 0.05, 1.0 + fposmod(bt - since, 1024.0), float(j) + 0.5))
			cd.set_instance_transform(j, gone)
		else:
			cm.set_instance_transform(j, gone)
			cd.set_instance_transform(j, xf)
			cd.set_instance_custom_data(j, Color(1.0 + float(j % 5), float(j) * 0.137 + 0.05, 0.0, float(j) + 0.5))


# --- 5: the Destroyer's charge wind-up, then the launch into the gallop (Swarm._d_wind, _d_gait) ---
const D_WIND_T := 0.7


static func _stride_rate(spd: float) -> float:  # = Swarm._stride_rate
	var k := clampf(spd / 56.0, 0.0, 1.0)
	return TAU * spd / lerpf(9.0, 46.0, k)


func _s_destroyer_windup() -> void:
	dur = 9.0
	_tsf(Vector3(0, 0, 0))
	st["mm"] = _mm(BetaMeshes.destroyer(), _mat("destroyer"), 1)
	st["z"] = -150.0
	st["v"] = 0.0
	st["q"] = 0
	st["off"] = 1.3
	_look(Vector3(-46.0, 12.0, -150.0), Vector3(0, 6.0, -128.0), 50.0)
	tick = _t_destroyer_windup


func _t_destroyer_windup(d: float) -> void:
	var mm: MultiMesh = st["mm"]
	var t_wind := 1.5
	var custom := Color(0, 0, -1.0, 2.2)  # standing
	var v: float = st["v"]
	var acc := 0.0
	if t >= t_wind and t < t_wind + D_WIND_T:
		custom.b = -2.0 - fposmod(bt - (t - t_wind), 1024.0)
	elif t >= t_wind + D_WIND_T:
		acc = lerpf(28.0, 10.0, clampf(v / 56.0, 0.0, 1.0))
		v = minf(v + acc * d, 56.0)
		var q := roundi(v)
		var old: int = st["q"]
		var off: float = st["off"]
		if q != old:
			if old > 0:
				off += t * _stride_rate(float(old))
			off -= t * _stride_rate(float(q))
			off = fposmod(off, TAU)
			st["q"] = q
			st["off"] = off
		var ai := clampi(roundi(acc / 0.5) + 48, 0, 127)
		custom = Color(-1.0 - float(ai + 128 * 32), 0, float(q) * 8.0 + off, 2.2)
	st["v"] = v
	st["z"] = float(st["z"]) + v * d
	var p := Vector3(0, 0, float(st["z"]))
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, PI), p))
	mm.set_instance_custom_data(0, custom)
	cam.look_at_from_position(Vector3(-46.0, 12.0, p.z - 22.0 + minf(t, 3.0) * 4.0), p + Vector3(0, 6.0, 8.0))
