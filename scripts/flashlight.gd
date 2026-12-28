extends Node3D
## THE TSF'S FLASHLIGHT (the Developer 2026-12-24: "TSFS need a flashlight on /off key", "and TSF operating system choice for turning on
## automatically in low light conditions"). 8, or LIGHTS at the TSF OS; there and on the hangar's OS tab, LOW LIGHT turns it on by
## itself (TsfOs.lamps, .lamps_tick). Underground the site's own lamps are it (HiveTunnels, DriftCavern: TsfOs.dim), so this one's dark there.
## One spotlight, no shadow, for all that's lit by lights (machines, BETA, buildings); the ground, the trees and the grass paint their
## own light, so they get the same cone from two shader globals (torch_a, torch_b: weather.gdshaderinc wx_torch), nothing while it's off.
## The player's own only: other pilots' aren't drawn.
## Tests: --flashlight=on|off|auto|key|bench[@seconds] (from then; key: its key pressed; bench: on and off in turn, each second's GPU and CPU ms), --flashlight-log (the light there is and what it does, once a second).

const TsfOs := preload("res://scripts/tsf_os.gd")
const REACH := 420.0  # m (wx_torch's TORCH_REACH)
const ANGLE := 24.0  # deg off its middle
const ENERGY := 13.0
const FALL := 0.5  # (its fall with distance: slow, or a wall by it burns out before the street 200 m on shows)
const DOWN := 5.0  # deg under the aim: more of it on the ground ahead
const GROUND := 1.7  # the ground's share, in its own light's terms (a fair day's is about 1)
const COL := Color(0.92, 0.94, 1.0)
const FADE := 9.0  # 1/s
const LOOK_EVERY := 0.5  # s between looks at how dark it is
## The light there is (dark_now): clear day 0.7-1.1, overcast 0.9, a storm 0.6, dusk 0.35. On below the one, off above the other.
const DARK_AT := 0.62
const LIGHT_AT := 0.68

var m  # Main
var dark := false
var _lamp: SpotLight3D
var _k := 0.0
var _told := false  # (the globals hold something)
var _look_t := 0.0
var _log := "--flashlight-log" in OS.get_cmdline_user_args()
var _log_t := 0.0


func setup(main) -> void:
	m = main
	name = "Flashlight"
	_lamp = SpotLight3D.new()
	_lamp.light_color = COL
	_lamp.spot_range = REACH
	_lamp.spot_angle = ANGLE
	_lamp.spot_attenuation = FALL
	_lamp.shadow_enabled = false
	_lamp.light_volumetric_fog_energy = 0.0
	_lamp.light_indirect_energy = 0.0
	_lamp.visible = false
	add_child(_lamp)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--flashlight="):
			var how := a.get_slice("=", 1)
			if how.contains("@"):
				get_tree().create_timer(float(how.get_slice("@", 1))).timeout.connect(_start.bind(how.get_slice("@", 0)))
			else:
				_start.call_deferred(how)


func _start(how: String) -> void:
	if how == "key":
		PadInput.key(KEY_8, true)
		PadInput.key(KEY_8, false)
	elif how == "bench":
		_bench()
	elif how == "auto":
		var s := TsfOs.sys.duplicate(true)
		s["light"] = true
		TsfOs.apply_sys(s)
	else:
		TsfOs.lamps = how == "on"


func _bench() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 16:
		TsfOs.lamps = i % 2 == 1
		await get_tree().create_timer(0.3).timeout
		var g := []
		var c := []
		for k in 60:
			await get_tree().process_frame
			g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			c.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		g.sort()
		c.sort()
		print("FLASHLIGHT BENCH %s gpu %.3f ms cpu %.3f ms" % ["on " if TsfOs.lamps else "off", g[30], c[30]])
	print("FLASHLIGHT BENCH done")


## The key: on / off, whatever put it there.
func press() -> void:
	TsfOs.lamps = not TsfOs.lamps
	m.hud.toast("%s   [%s]" % [Lang.t("FLASHLIGHT ON" if TsfOs.lamps else "FLASHLIGHT OFF"), KeyBinds.short("flashlight")])


## The light on level ground now: the sun's, as much as gets here, and the sky's.
func light_now() -> float:
	var out := 0.0
	var env: Environment = m.env
	if env != null:
		out += env.ambient_light_energy * env.ambient_light_color.get_luminance()
	var sun: DirectionalLight3D = m.sun
	if sun != null and sun.is_visible_in_tree():
		out += sun.light_energy * sun.light_color.get_luminance() * maxf(sun.global_basis.z.y, 0.0)
	return out


func _process(dt: float) -> void:
	if m == null or m.player == null:
		return
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = LOOK_EVERY
		dark = light_now() < (LIGHT_AT if dark else DARK_AT)
	var under := TsfOs.underground()
	TsfOs.lamps_tick(under, dark)
	var p = m.player
	var on: bool = TsfOs.lamps and not under and p.alive and p.phase == "mech" and not p.downed and not m.spectate.active and not m.cinema
	_k = move_toward(_k, 1.0 if on else 0.0, dt * FADE)
	if _log:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 1.0
			LogBatch.out("FLASHLIGHT %.1f light %.2f dark %s under %s lamps %s lit %.2f" % [m.mission_t, light_now(), dark, under, TsfOs.lamps, _k])
	_lamp.visible = _k > 0.0
	if _k <= 0.0:
		if _told:
			_dark()
		return
	# (from the seat along the view, the head's; from outside, from the machine along its guns)
	var at: Vector3
	var b: Basis
	var cam := get_viewport().get_camera_3d()
	if not m.chase and cam != null:
		b = cam.global_basis.orthonormalized()
		at = cam.global_position + b.y * 2.5 + b.z
	else:
		b = p.render_basis() * Basis(Vector3.RIGHT, p.aim_pitch)
		at = Game.to_render(p.render_origin()) + p.render_basis() * Vector3(0.0, lerpf(15.0, 6.5, p.stance), 0.0) - b.z * 3.0
	b = b * Basis(Vector3.RIGHT, deg_to_rad(-DOWN))
	_lamp.global_transform = Transform3D(b, at)
	_lamp.light_energy = ENERGY * _k
	var w: Vector3 = at + Game.origin
	RenderingServer.global_shader_parameter_set(&"torch_a", Vector4(w.x, w.y, w.z, GROUND * _k * float(Weather.TORCH.get(m.weather.sky_name, 1.0) if m.weather != null else 1.0)))
	RenderingServer.global_shader_parameter_set(&"torch_b", Vector4(-b.z.x, -b.z.y, -b.z.z, cos(deg_to_rad(ANGLE))))
	_told = true


func _dark() -> void:
	_told = false
	RenderingServer.global_shader_parameter_set(&"torch_a", Vector4.ZERO)


func _exit_tree() -> void:
	_dark()  # (the globals outlive the mission)
