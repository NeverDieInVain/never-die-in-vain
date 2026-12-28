class_name BeachFeed
extends Control
## THE BEACH FEED (the Developer 2026-11-04: "a bit more time in the ships hangar as the assault begins, pilots talking
## amongst each other, a low rez cam of the beach head and fighting"): while the flight waits on the carrier (in the
## hangar, then on the pads: CarrierStart), a low-resolution datalink picture of the landing comes up on the cockpit's
## screen: the shots cut every SHOT_T s between the carrier_start's "feed" list, each
##   {"label": "...", "eye": [x, z, m over the surface], "look": [x, z, m], "fov": deg}   a fixed camera, or
##   {"label": "...", "follow": "a6", "fov": deg}   riding behind an A-6 Intruder that's up out of the water (none
##                                                   up: that shot is skipped)
## with a slow drift on the fixed ones. Grain, scanlines, a green cast (laser_cam_feed.gdshader), the label, LIVE
## and the clock. Its own SubViewport at the LASER-CLASS camera's size and rate (COCKPIT SCREENS; LOW: no feed),
## rendered once per tick of its rate; freed with the launch. Local only: nothing on the wire.

const SHOT_T := 7.0
const GREEN := Color(0.42, 1.0, 0.62)
const GREEN_DIM := Color(0.42, 1.0, 0.62, 0.55)
const RED := Color(1.0, 0.3, 0.22)

var m
var shots: Array = []
var title := "DATALINK  BEACH FEED"
var _vp: SubViewport
var _cam: Camera3D
var _tex: TextureRect
var _over: Control
var _font := Game.own_font()
var _res := Vector2i(256, 160)
var _hz := 15.0
var _clock := 0.0
var _acc := 0.0
var _i := -1
var _shot_t := 0.0
var _label := ""
var _unit = null  # the A-6 a "follow" shot rides
var on := false


func setup(main, p_shots: Array, p_title: String) -> void:
	m = main
	shots = p_shots
	if p_title != "":
		title = p_title
	name = "BeachFeed"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lc = m.laser_cam
	if lc != null:
		_res = lc._res
		_hz = lc._hz
	_vp = SubViewport.new()
	_vp.world_3d = m.world_vp.find_world_3d()
	_vp.size = _res
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.cull_mask = 1
	_cam.far = 16000.0
	_vp.add_child(_cam)
	_cam.current = true
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # (low-res: its pixels show)
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/laser_cam_feed.gdshader")
	_tex.material = mat
	_tex.visible = false
	add_child(_tex)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	if lc != null and lc.get_parent() != null:
		lc.get_parent().add_child(self)


## Per frame while the flight is on the ship (CarrierStart._process); show false hides it.
func update(dt: float, show: bool) -> void:
	_clock += dt
	var lc = m.laser_cam
	var allowed: bool = show and not shots.is_empty() and m.player != null and m.player.alive and not m.chase \
		and not m._outside and not m.cinema and (lc == null or not lc._off)
	if not allowed:
		if on:
			on = false
			_tex.visible = false
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_over.queue_redraw()
		return
	if not on:
		on = true
		_acc = 1.0
		_shot_t = 0.0
	_shot_t -= dt
	if _shot_t <= 0.0 or (_unit != null and not _up(_unit)):
		_next_shot()
	_place(dt)
	_tex.visible = true
	_acc += dt
	if _acc >= 1.0 / _hz:
		_acc = fmod(_acc, 1.0 / _hz)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := rect()
	_tex.position = r.position
	_tex.size = r.size
	(_tex.material as ShaderMaterial).set_shader_parameter(&"lines", float(_res.y))
	(_tex.material as ShaderMaterial).set_shader_parameter(&"t", _clock)
	_over.queue_redraw()


static func _up(u) -> bool:
	return u != null and u.alive and not u.under


func _next_shot() -> void:
	_shot_t = SHOT_T
	for k in shots.size():
		_i = (_i + 1) % shots.size()
		var s: Dictionary = shots[_i]
		_unit = null
		if s.has("follow"):
			_unit = _a6_up(String(s["follow"]))
			if _unit == null:
				continue  # (none up out of the water yet: the next shot)
		_label = String(s.get("label", ""))
		_cam.fov = float(s.get("fov", 30.0))
		return


func _a6_up(type: String):
	if Game.allies == null:
		return null
	var best = null
	for u in Game.allies.vehicles:
		if u.type == type and _up(u):
			if best == null or u.id == (_i * 7 + int(_clock / SHOT_T)) % 6:
				best = u
	return best


func _pt(a: Array, drift: float) -> Vector3:
	var x := float(a[0]) + drift
	var z := float(a[1])
	return Vector3(x, Terrain.surface(x, z) + float(a[2]), z)


func _place(_dt: float) -> void:
	var s: Dictionary = shots[_i] if _i >= 0 else {}
	var eye: Vector3
	var look: Vector3
	if _unit != null:
		var fwd: Vector3 = -_unit.xf.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		eye = _unit.pos - fwd * 34.0 + Vector3(0, 30.0, 0) + Vector3(-fwd.z, 0, fwd.x) * 8.0
		look = _unit.pos + fwd * 420.0 + Vector3(0, 6.0, 0)
	elif s.has("eye"):
		var drift := (SHOT_T - _shot_t) * float(s.get("drift", 6.0))
		eye = _pt(s["eye"], drift)
		look = _pt(s["look"], drift * 0.5)
	else:
		return
	_cam.global_transform = Transform3D(Basis.looking_at((look - eye).normalized(), Vector3.UP), Game.to_render(eye))


## The top right corner, 16:10, under the radar and above the altitude tape (the Developer 2026-11-04: "make the low rez
## feed in bottom or top right corner not central").
func rect() -> Rect2:
	var fw := clampf(size.x * 0.21, 240.0, 540.0)
	var fh := fw * 0.625
	var r := Rect2(Vector2(size.x * 0.985 - fw, size.y * 0.19), Vector2(fw, fh))
	return m.hud.inset_place(r, true) if m.hud != null else r


func _draw_over() -> void:
	if not on:
		return
	var f: Font = _font
	var r := rect()
	_over.draw_rect(r.grow(1.0), GREEN_DIM, false, 2.0)
	_over.draw_rect(Rect2(r.position - Vector2(0, 22), Vector2(r.size.x, 20)), Color(0, 0, 0, 0.6))
	_over.draw_string(f, r.position + Vector2(6, -7), Lang.t(title), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 90, 13, GREEN)
	if fmod(_clock, 1.0) < 0.6:
		_over.draw_circle(r.position + Vector2(r.size.x - 58, -12), 4.0, RED)
		_over.draw_string(f, r.position + Vector2(r.size.x - 50, -7), Lang.t("LIVE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RED)
	_over.draw_rect(Rect2(Vector2(r.position.x, r.end.y + 2), Vector2(r.size.x, 20)), Color(0, 0, 0, 0.6))
	var t := int(m.mission_t)
	_over.draw_string(f, Vector2(r.position.x + 6, r.end.y + 17), Lang.t(_label), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 80, 12, GREEN)
	_over.draw_string(f, Vector2(r.end.x - 70, r.end.y + 17), "T+%02d:%02d" % [t / 60, t % 60], HORIZONTAL_ALIGNMENT_RIGHT, 64, 12, GREEN_DIM)


func _exit_tree() -> void:
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
