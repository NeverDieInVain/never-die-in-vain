class_name EventCam
extends Node
## REFUGEE EXTRACTION's datalink insets (scripts/evac.gd): a key moment somewhere else on the map,
## seen through a gun camera / an army or town camera in the same grainy inset as the death cams
## (scripts/death_cam.gd: bottom right, scanlined, REC, ending on CONTACT LOST when what it's on
## dies): the town square as the flight arrives, a bus going up, the army position overrun, the
## BETA in the square, the trapped street, the ships casting off, the last convoy rolling.
## One at a time (one more waits; a newer, more important one replaces a waiting one); never over a
## death cam or a breach inset (it waits under them). Its viewport lives only while it's up.

const RES := Vector2i(320, 240)
const HZ := 24.0
const TAIL := 1.4

var m  # main.gd
var story  # Story
var _act := {}  # {at: Vector3, label, status, lost_status, t, secs, unit, lost_t, ang, dist, up}
var _wait := {}
var vp: SubViewport
var cam: Camera3D
var inset: Control
var _tex: TextureRect
var _over: Control
var _mat: ShaderMaterial
var _clock := 0.0
var _frame_t := 0.0
var _log := false


func setup(st) -> void:
	story = st
	m = st.m
	name = "EventCam"
	process_priority = 61
	_log = m.shots_dir != "" or "--deathcamlog" in OS.get_cmdline_user_args() or "--evaclog" in OS.get_cmdline_user_args()


## Show a moment: at a world point (following `unit`, an Allies.Unit, while it lives), for secs.
## lost_status: what the feed says when the unit dies ("" : the feed just ends).
func show(at: Vector3, label: String, status: String, secs := 7.0, unit = null, lost_status := "CONTACT LOST", dist := 55.0) -> void:
	var e := {"at": at, "label": label, "status": status, "lost_status": lost_status, "t": 0.0, "secs": secs, "unit": unit,
		"lost_t": -1.0, "ang": randf() * TAU, "dist": dist, "up": dist * 0.42}
	if _act.is_empty():
		_open(e)
	else:
		_wait = e  # (the newest waiting one wins: it's the latest news)


func busy() -> bool:
	return not _act.is_empty()


func _open(e: Dictionary) -> void:
	_act = e
	if vp == null:
		vp = SubViewport.new()
		vp.world_3d = m.world_vp.find_world_3d()
		vp.size = RES
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.positional_shadow_atlas_size = 0
		vp.use_occlusion_culling = false
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		cam = Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.near = 0.5
		cam.far = 2200.0
		cam.fov = 50.0
		cam.cull_mask = m.sensor_cam.cull_mask & ~2
		vp.add_child(cam)
		cam.current = true
		inset = Control.new()
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.set_anchors_preset(Control.PRESET_FULL_RECT)
		_tex = TextureRect.new()
		_tex.texture = vp.get_texture()
		_tex.texture_filter = UiScale.filter()  # (hard pixels on the pixel presets)
		_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mat = ShaderMaterial.new()
		_mat.shader = BreachScene._feed_shader()
		_tex.material = _mat
		inset.add_child(_tex)
		_over = Control.new()
		_over.set_anchors_preset(Control.PRESET_FULL_RECT)
		_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_over.draw.connect(_draw_over)
		inset.add_child(_over)
		m.hud.add_child(inset)
	_frame_t = 0.0
	if _log:
		LogBatch.out("EVENT CAM on: %s / %s at %.1f s" % [e["label"], e["status"], m.mission_t])


func _close() -> void:
	if _log and not _act.is_empty():
		LogBatch.out("EVENT CAM off: %s at %.1f s" % [_act["label"], m.mission_t])
	_act = {}
	if not _wait.is_empty():
		var w := _wait
		_wait = {}
		_open(w)
		return
	if vp != null:
		inset.queue_free()
		vp.queue_free()
		vp = null
		cam = null
		inset = null


func _process(dt: float) -> void:
	if _act.is_empty():
		return
	_clock += dt
	var a := _act
	a["t"] = float(a["t"]) + dt
	var u = a["unit"]
	if u != null:
		if u.alive:
			a["at"] = u.pos
		elif float(a["lost_t"]) < 0.0:
			a["lost_t"] = float(a["t"])
	var end_t: float = float(a["secs"]) if float(a["lost_t"]) < 0.0 else maxf(float(a["lost_t"]) + TAIL, 2.5)
	if float(a["t"]) > end_t or not m.player.alive:
		_close()
		return
	# A death cam or a breach inset has the corner: this one waits under it.
	var dc = story.death_cam if story != null else null
	var bs = BreachScene.inst
	var covered: bool = (dc != null and not dc._act.is_empty()) or (bs != null and is_instance_valid(bs) and bs._shown != null) or (SoldierInCam.inst != null and SoldierInCam.inst.vp != null)
	var on: bool = m.hud.is_visible_in_tree() and not covered
	inset.visible = on
	if not on:
		return
	# A slow orbit round the moment, a little above (a camera on a building, a gun camera going past).
	a["ang"] = float(a["ang"]) + dt * 0.12
	var at: Vector3 = Game.to_render(a["at"]) + Vector3(0, 4.0, 0)
	var eye: Vector3 = at + Vector3(cos(float(a["ang"])), 0, sin(float(a["ang"]))) * float(a["dist"]) + Vector3(0, float(a["up"]), 0)
	var g := Terrain.height(eye.x + Game.origin.x, eye.z + Game.origin.z) - Game.origin.y + 4.0
	eye.y = maxf(eye.y, g)
	eye = Terrain.cam_fix(at + Game.origin, eye + Game.origin) - Game.origin
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.12
	cam.global_transform = Transform3D(Basis.looking_at((at + j - eye).normalized(), Vector3.UP), eye)
	_frame_t -= dt
	if _frame_t <= 0.0:
		_frame_t += 1.0 / HZ
		if _frame_t < 0.0:
			_frame_t = 1.0 / HZ
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := _rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, RES)
	var lost := clampf((float(a["t"]) - float(a["lost_t"])) / 0.35, 0.0, 1.0) if float(a["lost_t"]) >= 0.0 else 0.0
	_mat.set_shader_parameter("t", _clock)
	_mat.set_shader_parameter("lost", lost)
	_mat.set_shader_parameter("noise", 0.18 if lost <= 0.0 else 0.4)
	_over.queue_redraw()


func _rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.175, 200.0, 420.0)
	var h := w * 0.75
	return Rect2(Vector2(sz.x * 0.852 - w, sz.y * 0.885 - h), Vector2(w, h))


func _draw_over() -> void:
	if _act.is_empty():
		return
	var a := _act
	var f: Font = Game.font
	var r := _rect()
	var lost: bool = float(a["lost_t"]) >= 0.0
	var col := Color(1.0, 0.3, 0.22) if lost else Color(1.0, 0.78, 0.35)
	var dim := Color(col.r, col.g, col.b, 0.55)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 20.0), 11, 17)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.65))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("DATALINK - %s" % a["label"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, fs, col)
	if fmod(_clock, 1.0) < 0.6 and not lost:
		_over.draw_circle(r.position + Vector2(r.size.x - 44, -fs * 0.5 - 4), 4.0, Color(1, 0.15, 0.1))
		_over.draw_string(f, r.position + Vector2(r.size.x - 36, -6), Lang.t("REC"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(1, 0.3, 0.25))
	var tc := float(a["t"])
	_over.draw_string(f, r.position + Vector2(6, fs + 4), "%02d:%05.2f" % [int(tc / 60.0), fmod(tc, 60.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, dim)
	var status: String = String(a["lost_status"]) if lost and String(a["lost_status"]) != "" else String(a["status"])
	if lost or fmod(_clock, 0.8) < 0.55:
		_over.draw_string(f, Vector2(r.position.x, r.end.y - 8), Lang.t(status), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _exit_tree() -> void:
	if inset != null and is_instance_valid(inset):
		inset.queue_free()
