class_name LaserCam
extends Control
## The LASER-CLASS camera (the Developer 2026-10-22: "when getting close, do a little camera zoom in box ...
## corner of screen, zoomed in on a laser class, showing them to the player"). A small cockpit sensor feed in
## the datalink insets' corner (bottom right, left of the damage paperdoll: where a slaved optics feed, the
## death cam and the event cam come up; ZoomView.inset_rect), a telephoto locked on one Laser-class, tagged
## LASER-CLASS and its range. It shows the tell (scripts/laser_tell.gd): the eyes, the ring, the glint.
##
## When: the first time you come within TRIGGER_R of a Laser-class group with a clear line to it (once per
## group, AUTO_GAP s at least between two), for SHOW_T s. M recalls it on the nearest Laser-class within
## RECALL_R (or closes it); a hand presses its button on the right pod (CockpitDress "lcam"). While up it
## follows the one charging on you, if any (the most threatening), else the nearest. It goes when its time is
## up, its Laser-class dies with none of the group left near, or it's out of range. It gives way to the
## corner's other feeds (a story's slaved optics, a death / breach / event cam) and never shows outside the
## cockpit, with the sensor feed off, or before a story has the Laser-class reported (Hud.lasers_unknown).
##
## Cost: nothing while hidden (its viewport made on the first show and kept, never updated while hidden:
## no viewport made and freed each showing; its no-MSAA framebuffer's pipelines are the flight replay's,
## warmed at the load: FlightReplay.warm, the 0.6.7 windowed check). Shown: its own
## SubViewport at the COCKPIT SCREENS setting's size and rate (STANDARD 256x160 at 15 Hz, HIGH 320x200 at
## 20 Hz, MAX 400x250 at 30 Hz; LOW: off, M says so), no MSAA, rendered once per tick of its rate. The camera
## stands off at a fixed distance along your line to it (the near meshes, a sharp picture, the same view
## direction as a long lens from your seat) with the field of view framing the creature, so it is sized from
## Swarm.KINDS["laser"] (SIZE_K) whatever the range. Local only: nothing on the wire.

const TRIGGER_R := 3000.0  # m: first this close to a group (clear line): the feed comes up by itself
const HIDE_R := 6000.0  # m: an automatic one goes past this
static var RECALL_R: float = LaserNet.EFFECTIVE_RANGE  # m: M finds one this far
const SHOW_T := 6.0  # s an automatic one stays up
const RECALL_T := 10.0  # s a recalled one stays up
const AUTO_GAP := 40.0  # s at least between two automatic ones
const CHECK_EVERY := 0.25  # s between looks for a trigger (a scan of the Laser-class)
const STANDOFF_H := 24.0  # the camera stands off this many of its heights (or nearer, if you are)
const FRAME_H := 2.2  # the picture's height, in its heights (it fills nearly half)
const RATES := {"standard": [Vector2i(256, 160), 15.0], "high": [Vector2i(320, 200), 20.0], "max": [Vector2i(400, 250), 30.0]}
const RED := Color(1.0, 0.22, 0.16)
const GREEN := Color(0.42, 1.0, 0.62)
const GREEN_DIM := Color(0.42, 1.0, 0.62, 0.5)

var m  # main.gd
var _world: World3D
var _vp: SubViewport  # (null while hidden)
var _cam: Camera3D
var _tex: TextureRect
var _over: Control
var _font := Game.own_font()
var _res := Vector2i(256, 160)
var _hz := 15.0
var _off := false  # COCKPIT SCREENS LOW
var _clock := 0.0
var _render_acc := 0.0
var _check_t := 0.0
var _target: Dictionary = {}  # the Laser-class it's on
var _until := 0.0
var _auto := false
var _next_auto := 0.0
var _seen := {}  # swarm blob -> true: its group has had its automatic showing
var _basis := Basis()
var _was := false
var shown := false  # (tests) up this frame
var range_m := 0.0  # (tests, the tag) m to it
var shows := 0  # (tests) times it came up
var _prof := "--prof" in OS.get_cmdline_user_args()
var _log := "--lasercamlog" in OS.get_cmdline_user_args() or _prof
var _prof_t := 0.0
var _prof_gpu := 0.0
var _prof_n := 0


func setup(main, world: World3D, layer: CanvasLayer) -> void:
	m = main
	_world = world
	name = "LaserCam"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex = TextureRect.new()
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/laser_cam_feed.gdshader")
	_tex.material = mat
	add_child(_tex)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	layer.add_child(self)


## Graphics (main.gd _apply_quality): the COCKPIT SCREENS choice sets its size and rate; LOW: off.
func set_quality(screens: String) -> void:
	_off = screens == "low" or screens == "potato"
	var r: Array = RATES.get(screens, RATES["standard"])
	_res = r[0]
	_hz = float(r[1])
	if _vp != null:
		UiScale.fit(_vp, inset_rect().size, _res)
	elif not _off and _tex != null:
		_make_vp()  # (with the load, not when first shown: SubViewport.new() waits for the renderer, docs/perf_audit.md 2026-12-16)


## M: recall it on the nearest Laser-class in range, or close it.
func press() -> void:
	if shown or not _target.is_empty():
		_hide("closed by the pilot")
		_next_auto = maxf(_next_auto, _clock + AUTO_GAP)  # (closed: not straight back by itself)
		return
	if _off:
		_toast("LASER-CLASS CAMERA OFF  (COCKPIT SCREENS: LOW)")
		return
	if not _allowed():
		return
	var c := _nearest(RECALL_R, false)
	if c.is_empty():
		_toast("LASER-CLASS CAMERA: NONE IN RANGE")
		return
	_show(c, RECALL_T, false)


func _toast(s: String) -> void:
	if m.hud != null:
		m.hud.toast(s, 2.0)


## Can it come up at all now: in the machine, the cockpit's own view and screens, the Laser-class reported.
func _allowed() -> bool:
	var p: PilotMech = m.player
	if p == null or not p.alive or p.phase != "mech" or m.chase or m._outside or m.cinema:
		return false
	if m.cockpit == null or m.cockpit.screens != "video":
		return false
	if m.hud != null and m.hud.lasers_unknown:
		return false
	if m.lasers == null or m.lasers.mute or Game.swarm == null:
		return false
	return true


## The corner is someone else's: a story's slaved optics, a death / breach / event inset.
func _corner_busy() -> bool:
	var z: ZoomView = m.zoom
	if z != null and (z.forced() or z._corner_taken()):
		return true
	return false


static func _ground(c: Dictionary) -> Vector3:
	return LaserTell.ground_at(c)


## The nearest living Laser-class within r (flat) of the player, awake; `fresh`: only groups not yet shown,
## and only with a clear line from the cockpit to it.
func _nearest(r: float, fresh: bool) -> Dictionary:
	var p: PilotMech = m.player
	var best: Dictionary = {}
	var bd := r
	var sw: Swarm = Game.swarm
	for c in sw.lasers:
		if not Swarm.balive(c):
			continue
		var bi := int(Swarm.bblob(c))
		if fresh and _seen.has(bi):
			continue
		if bool(sw.blobs[bi].get("asleep", false)) or bool(sw.blobs[bi].get("lurk", false)):
			continue
		var g := _ground(c)
		var d := Vector2(g.x - p.pos.x, g.z - p.pos.z).length()
		if d >= bd:
			continue
		if fresh and not _clear_line(p.pos + Vector3(0, 14.0, 0), g + Vector3(0, LaserTell.eye_height(), 0)):
			continue
		bd = d
		best = c
	return best


## The ground doesn't stand in the way from a to b (16 looks along it; the last 40 m round b are its own).
static func _clear_line(a: Vector3, b: Vector3) -> bool:
	var flat := Vector2(b.x - a.x, b.z - a.z).length()
	if flat < 1.0:
		return true
	var end := clampf(1.0 - 40.0 / flat, 0.0, 1.0)
	for i in range(1, 17):
		var f := end * i / 16.0
		var q := a.lerp(b, f)
		if Terrain.height(q.x, q.z) > q.y + 1.0:
			return false
	return true


func _show(c: Dictionary, secs: float, auto: bool) -> void:
	_target = c
	_until = _clock + secs
	_auto = auto
	_seen[int(Swarm.bblob(c))] = true
	if auto:
		_next_auto = _clock + AUTO_GAP
	shows += 1
	if _log or m.shots_dir != "":
		var g := _ground(c)
		LogBatch.out("LASERCAM %.1f up (%s) on Laser-class %d, group %d, %.0f m" % [m.mission_t, "auto" if auto else "M", int(c["id"]), int(Swarm.bblob(c)),
			Vector2(g.x - m.player.pos.x, g.z - m.player.pos.z).length()])


func _hide(why: String) -> void:
	if not _target.is_empty() and (_log or m.shots_dir != ""):
		LogBatch.out("LASERCAM %.1f down: %s" % [m.mission_t, why])
	_target = {}
	_free_vp()


func _make_vp() -> void:
	_vp = SubViewport.new()
	_vp.world_3d = _world
	_vp.size = UiScale.px(inset_rect().size, _res)
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.cull_mask = 1  # (the world: no first-person arms, layer 2)
	_vp.add_child(_cam)
	_cam.current = true
	if _prof:
		RenderingServer.viewport_set_measure_render_time(_vp.get_viewport_rid(), true)
	_tex.texture = _vp.get_texture()
	_render_acc = 0.0
	_was = false


func _free_vp() -> void:
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (kept: a new viewport's first frame compiles pipelines)
	_tex.visible = false
	shown = false
	_over.queue_redraw()


## Per frame (main.gd _process, after the zoom).
func update(dt: float) -> void:
	_clock += dt
	if _log and fmod(_clock, 10.0) < dt and Game.swarm != null and m.player != null:
		var nc := _nearest(1e9, false)
		LogBatch.out("LASERCAM %.0f s: allowed %s, off %s, screens %s, unknown %s, nearest %s m, seen %d" % [_clock, _allowed(), _off,
			m.cockpit.screens if m.cockpit != null else "-", m.hud.lasers_unknown if m.hud != null else false,
			str(roundi(Vector2(_ground(nc).x - m.player.pos.x, _ground(nc).z - m.player.pos.z).length())) if not nc.is_empty() else "-", _seen.size()])
	if _off or not _allowed():
		if not _target.is_empty():
			_hide("not now (view / screens / reported)")
		return
	var p: PilotMech = m.player
	_check_t -= dt
	if _target.is_empty():
		if _check_t <= 0.0 and _clock >= _next_auto and not _corner_busy():
			_check_t = CHECK_EVERY
			var c := _nearest(TRIGGER_R, true)
			if not c.is_empty():
				_show(c, SHOW_T, true)
		if _target.is_empty():
			return
	# The one charging on you takes it (the most threatening); its own dead: the group's nearest.
	var ln: LaserNet = m.lasers
	if ln.charge > 0.0 and ln.seen_by >= 0 and ln.seen_by < ln._who.size() and not is_same(ln._who[ln.seen_by], _target):
		_target = ln._who[ln.seen_by]
	elif not Swarm.balive(_target) and _check_t <= 0.0:
		_check_t = CHECK_EVERY
		var nc := _nearest(HIDE_R if _auto else RECALL_R, false)
		if nc.is_empty() or int(Swarm.bblob(nc)) != int(Swarm.bblob(_target)):
			_hide("its Laser-class down")
			return
		_target = nc
	var g := _ground(_target)
	range_m = Vector2(g.x - p.pos.x, g.z - p.pos.z).length()
	if _clock >= _until or range_m > (HIDE_R if _auto else RECALL_R) + 200.0:
		_hide("time" if _clock >= _until else "out of range")
		return
	if _corner_busy():
		_free_vp()  # (gives way; its time runs on)
		return
	if _vp == null:
		_make_vp()
	if not shown:
		_was = false
		_render_acc = 1.0  # (the first picture at once)
	shown = true
	_tex.visible = true
	# The camera: on your line to it, stood off, framing it.
	var h := float(Swarm.KINDS["laser"]["h"])
	var aim := g + Vector3(0, h * 0.55, 0)
	var eye := p.pos + Vector3(0, 14.0, 0)
	var to := aim - eye
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var stand := minf(dist, h * STANDOFF_H)
	var at := aim - dir * stand
	at.y = maxf(at.y, Terrain.height(at.x, at.z) + 2.5)
	var want := Basis.looking_at((aim - at).normalized(), Vector3.UP)
	_basis = want if not _was else _basis.slerp(want, 1.0 - exp(-10.0 * dt)).orthonormalized()
	_was = true
	_cam.global_transform = Transform3D(_basis, Game.to_render(at))
	var sd := aim.distance_to(at)
	_cam.fov = clampf(rad_to_deg(2.0 * atan(h * FRAME_H * 0.5 / maxf(sd, 1.0))), 1.0, 60.0)
	_cam.near = clampf(sd * 0.25, 0.5, 200.0)
	_cam.far = sd + 4000.0
	_render_acc += dt
	if _render_acc >= 1.0 / _hz:
		_render_acc = fmod(_render_acc, 1.0 / _hz)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _prof:
		# --prof: its own GPU time a render (the last measured: it renders _hz times a second, not every frame)
		_prof_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp.get_viewport_rid())
		_prof_n += 1
		_prof_t += dt
		if _prof_t >= 2.0:
			LogBatch.out("PROF lasercam %dx%d %.0f Hz  gpu %.3f ms a render" % [_res.x, _res.y, _hz, _prof_gpu / _prof_n])
			_prof_t = 0.0
			_prof_gpu = 0.0
			_prof_n = 0
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(_vp, r.size, _res)
	(_tex.material as ShaderMaterial).set_shader_parameter(&"lines", float(_res.y))
	(_tex.material as ShaderMaterial).set_shader_parameter(&"t", _clock)
	_over.queue_redraw()


## The datalink insets' corner (as ZoomView's slaved feed: left of the paperdoll, under the altitude tape), 16:10.
func inset_rect() -> Rect2:
	var fw := clampf(size.x * 0.175, 200.0, 420.0)
	var fh := fw * 0.625
	var r := Rect2(Vector2(size.x * 0.852 - fw, size.y * 0.885 - fh), Vector2(fw, fh))
	return m.hud.inset_place(r) if m.hud != null else r


func _draw_over() -> void:
	if not shown:
		return
	var f: Font = _font
	var r := inset_rect()
	var ln: LaserNet = m.lasers
	var on_me: bool = ln.charge > 0.0 and ln.seen_by >= 0 and ln.seen_by < ln._who.size() and is_same(ln._who[ln.seen_by], _target)
	var blink := fmod(_clock, 0.5) < 0.3
	var col := RED if on_me and blink else GREEN
	_over.draw_rect(r.grow(1.0), col, false, 2.0)
	for k in 4:
		var cx := r.position.x if k % 2 == 0 else r.end.x
		var cy := r.position.y if k < 2 else r.end.y
		var sx := -1.0 if k % 2 == 0 else 1.0
		var sy := -1.0 if k < 2 else 1.0
		_over.draw_line(Vector2(cx + sx * 5, cy + sy * 5), Vector2(cx + sx * 5 - sx * 22, cy + sy * 5), col, 2.0)
		_over.draw_line(Vector2(cx + sx * 5, cy + sy * 5), Vector2(cx + sx * 5, cy + sy * 5 - sy * 22), col, 2.0)
	# A tracking box round the creature (it sits a little below the middle: the frame's centre is its middle).
	var c := r.get_center()
	var bh := r.size.y / FRAME_H * 1.15
	var bw := bh * 0.9
	var box := Rect2(c - Vector2(bw, bh) * 0.5, Vector2(bw, bh))
	for k in 4:
		var px := box.position.x if k % 2 == 0 else box.end.x
		var py := box.position.y if k < 2 else box.end.y
		var dx := 8.0 if k % 2 == 0 else -8.0
		var dy := 8.0 if k < 2 else -8.0
		_over.draw_line(Vector2(px, py), Vector2(px + dx, py), col, 1.5)
		_over.draw_line(Vector2(px, py), Vector2(px, py + dy), col, 1.5)
	# The tag strip under it: what, how far; IRRADIATING when it's the one charging on you.
	_over.draw_rect(Rect2(Vector2(r.position.x, r.end.y + 4), Vector2(r.size.x, 22)), Color(0, 0, 0, 0.6))
	var tag := "LASER-CLASS  光線級   %.1f km" % (range_m / 1000.0)
	_over.draw_string(f, Vector2(r.position.x + 6, r.end.y + 20), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 13, GREEN)
	if on_me:
		_over.draw_string(f, Vector2(r.position.x + 6, r.position.y + 18), Lang.t("IRRADIATING" if blink else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RED)
	else:
		_over.draw_string(f, Vector2(r.position.x + 6, r.position.y + 18), Lang.t("L-CAM"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GREEN_DIM)
	_over.draw_rect(Rect2(Vector2(r.end.x - 70, r.position.y + 4), Vector2(66, 18)), Color(0, 0, 0, 0.5))
	_over.draw_string(f, Vector2(r.end.x - 68, r.position.y + 18), Lang.t("[M] CLOSE"), HORIZONTAL_ALIGNMENT_RIGHT, 62, 12, GREEN_DIM)
