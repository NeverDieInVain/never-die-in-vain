class_name PintleCam
extends Control
## The PINTLE AUTO targeting-computer camera (the Developer 2026-11-17: "a little camera like we have for first
## person cockpit sword, spotting a laser class etc, its the targeting computer camera showing whats its firing
## at in the same style, bottom left"). A small cockpit sensor feed modelled on LaserCam (scripts/laser_cam.gd):
## a telephoto stand-off camera locked on the creature the shoulder pylon guns are working
## (Game.weapons.auto_cam_target()), a tag strip under it: PINTLE AUTO, the kind, range, FIRING / TRACKING.
##
## Placement: BOTTOM LEFT, the same rect as HatchCam's EXT CAM inset (x 20% of the width, bottom edge at 69% of
## the height, 17.5% of the width wide, 16:10 here): above the radio log and clear of the speed readout and the
## wing roster / objective box on the far left, and clear of the datalink corner (bottom right) where LaserCam,
## the zoom feed, the death cam and the event cam sit. (The EXT CAM is a hatch / outside view, never up
## together with the cockpit feed, so the two can share the spot.)
##
## Shows only while Game.weapons.pintle_auto is on AND it has a living target, in the machine, the cockpit's own
## view and screens (sensor feed on), COCKPIT SCREENS not LOW. Cost: nothing while hidden (viewport made on the
## first show and kept, never updated while hidden); shown: its own no-MSAA SubViewport at the COCKPIT SCREENS
## size and rate. Local only: nothing on the wire.

const STANDOFF_H := 18.0  # the camera stands off this many of its framing sizes (or nearer, if you are)
const FRAME_H := 2.2  # the picture's height, in framing sizes
const RATES := {"standard": [Vector2i(256, 160), 15.0], "high": [Vector2i(320, 200), 20.0], "max": [Vector2i(400, 250), 30.0]}
const NAMES := {"laser": "LASER-CLASS", "grappler": "GRAPPLER-CLASS", "tank": "TANK-CLASS", "destroyer": "DESTROYER-CLASS", "warrior": "SOLDIER-CLASS",
	"heavy_laser": "HEAVY LASER-CLASS", "fort": "FORT-CLASS", "reaver": "REAVER", "big": "BIG BETA"}
const BIG_M := {"heavy_laser": 12.0, "fort": 26.0, "reaver": 20.0, "big": 20.0}  # m: what the picture frames of one, round the point shot at (Weapons.big_at)
const LINGER := 0.6  # s the picture stays on a target just killed (or lost) before it moves on or goes
const PAN := 7.0  # 1/s: the picture pans on to a new target (and follows one), not cut
const RED := Color(1.0, 0.22, 0.16)
const GREEN := Color(0.42, 1.0, 0.62)
const GREEN_DIM := Color(0.42, 1.0, 0.62, 0.5)

var m  # main.gd
var _world: World3D
var _vp: SubViewport  # (null until first shown)
var _cam: Camera3D
var _tex: TextureRect
var _over: Control
var _font := Game.own_font()
var _res := Vector2i(256, 160)
var _hz := 15.0
var _off := false  # COCKPIT SCREENS LOW
var _clock := 0.0
var _render_acc := 0.0
var _target: Dictionary = {}
var _frame_size := 4.0  # m: what the picture frames (the target's size, by kind)
var _basis := Basis()
var _aim_s := Vector3.ZERO  # (the point it's on, eased: PAN)
var _frame_s := 4.0
var _linger := 0.0
var _was := false
var _firing := false
var shown := false  # (tests) up this frame
var range_m := 0.0  # (tests, the tag) m to it


func setup(main, world: World3D, layer: CanvasLayer) -> void:
	m = main
	_world = world
	name = "PintleCam"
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


## Graphics (main_gfx.gd): the COCKPIT SCREENS choice sets its size and rate; LOW: off.
func set_quality(screens: String) -> void:
	_off = screens == "low" or screens == "potato"
	var r: Array = RATES.get(screens, RATES["standard"])
	_res = r[0]
	_hz = float(r[1])
	if _vp != null:
		UiScale.fit(_vp, inset_rect().size, _res)
	elif not _off and _tex != null:
		_make_vp()  # (with the load, not when first shown: SubViewport.new() waits for the renderer, docs/perf_audit.md 2026-12-16)


## In the machine, the cockpit's own view and screens.
func _allowed() -> bool:
	var p: PilotMech = m.player
	if p == null or not p.alive or p.phase != "mech" or m.chase or m._outside or m.cinema:
		return false
	if m.cockpit == null or m.cockpit.screens != "video":
		return false
	return true


func _hide() -> void:
	_target = {}
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (kept: a new viewport's first frame compiles pipelines)
	if shown:
		_tex.visible = false
		shown = false
		_over.queue_redraw()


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
	_tex.texture = _vp.get_texture()
	_render_acc = 0.0
	_was = false


## Per frame (main.gd _process, beside the Laser-class camera).
func update(dt: float) -> void:
	var w = Game.weapons
	if _off or not Weapons.TsfOs.pylon_cam or w == null or not ("pintle_auto" in w) or not bool(w.pintle_auto) or not _allowed():
		if shown or not _target.is_empty():
			_hide()
		return
	var c: Dictionary = w.auto_cam_target()
	if c.is_empty() or not bool(Swarm.balive_or(c, false)):
		# (the Developer 2026-11-17, "making their camera feed also jump around": a kill stays on screen a moment, the
		# next one panned to, not cut to)
		_linger += dt
		if _target.is_empty() or not shown or _linger > LINGER:
			if shown or not _target.is_empty():
				_hide()
			return
		c = _target
	else:
		_linger = 0.0
	_clock += dt
	_target = c
	var p: PilotMech = m.player
	var kind := String(Swarm.bkind_or(c, ""))
	var kd: Dictionary = Swarm.KINDS.get(kind, {})
	var h := float(kd.get("h", 2.0))
	var g: Vector3 = Swarm.bpos(c)
	if kind == "laser":
		g = LaserTell.ground_at(c)
	# Ground kinds sit on their pos (aim at mid-height); the flying Destroyer's pos is its body.
	var aim_t := g + Vector3(0, h * 0.5 if kind != "destroyer" else 0.0, 0)
	if c.has("auto"):
		aim_t = g
	var k_pan := 1.0 - exp(-PAN * dt)
	var fs_t := maxf(h, float(kd.get("r", 1.0)) * 2.0) if not c.has("auto") else float(BIG_M.get(kind, 20.0))
	_aim_s = aim_t if not shown else _aim_s.lerp(aim_t, k_pan)
	_frame_s = fs_t if not shown else lerpf(_frame_s, fs_t, k_pan)
	_frame_size = _frame_s
	var aim := _aim_s
	range_m = Vector2(g.x - p.pos.x, g.z - p.pos.z).length()
	_firing = bool(w.auto_firing(0)) or bool(w.auto_firing(1))
	if _vp == null:
		_make_vp()
	if not shown:
		_was = false
		_render_acc = 1.0  # (the first picture at once)
	shown = true
	_tex.visible = true
	# The camera: on your line to it, stood off, framing it.
	var eye := p.pos + Vector3(0, 14.0, 0)
	var to := aim - eye
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var stand := minf(dist, _frame_size * STANDOFF_H)
	var at := aim - dir * stand
	at.y = maxf(at.y, Terrain.height(at.x, at.z) + 2.5)
	var want := Basis.looking_at((aim - at).normalized(), Vector3.UP)
	_basis = want if not _was else _basis.slerp(want, 1.0 - exp(-10.0 * dt)).orthonormalized()
	_was = true
	_cam.global_transform = Transform3D(_basis, Game.to_render(at))
	var sd := aim.distance_to(at)
	_cam.fov = clampf(rad_to_deg(2.0 * atan(_frame_size * FRAME_H * 0.5 / maxf(sd, 1.0))), 1.0, 60.0)
	_cam.near = clampf(sd * 0.25, 0.5, 200.0)
	_cam.far = sd + 4000.0
	_render_acc += dt
	if _render_acc >= 1.0 / _hz:
		_render_acc = fmod(_render_acc, 1.0 / _hz)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(_vp, r.size, _res)
	(_tex.material as ShaderMaterial).set_shader_parameter(&"lines", float(_res.y))
	(_tex.material as ShaderMaterial).set_shader_parameter(&"t", _clock)
	_over.queue_redraw()


## Bottom left (HatchCam's EXT CAM spot: above the radio log, clear of the speed readout), 16:10.
func inset_rect() -> Rect2:
	# (the bottom left corner, under the TERRAIN ASSIST / FORMATION LOCK boxes and left of the ammo counts: first at 0.2 / 0.69 it
	# sat over the speed readout and the propellant bars, 2026-11-17 shots)
	var fw := clampf(size.x * 0.14, 170.0, 340.0)
	var fh := fw * 0.625
	var hud = m.hud if m != null else null
	if hud != null and (hud.lore or hud.fan):
		# (THE LORE / RING SIGHT HUDs have their weapon rows in that corner: above the left block, its tag strip (26 px) clear of it;
		# list item 53)
		fw = minf(fw, 300.0)  # (a very wide HUD: no wider than the weapon rows, the PINTLES / SAFE tabs start past them)
		fh = fw * 0.625
		var top: float
		var x: float
		if hud.lore:
			var rk: Rect2 = HudLore.panel_rect(size.x, size.y, 0, 1)
			top = rk.position.y
			x = rk.position.x
			var ob: Rect2 = hud._objective_area() if not hud.op_board.is_empty() or not hud.op_objs.is_empty() else hud._objective_rect()  # (a long roster parks the objective box over the rows too: over it)
			if ob.position.x < x + fw and ob.end.x > x and ob.end.y > top - 40.0 - fh and ob.position.y < top:
				top = ob.position.y
		else:
			var rk: Rect2 = HudFan.panel_rect(size.x, size.y, 0, 1)
			top = rk.position.y
			x = rk.position.x
		return Rect2(Vector2(x, top - 10.0 - 26.0 - fh), Vector2(fw, fh))
	return Rect2(Vector2(size.x * 0.09, size.y * 0.78), Vector2(fw, fh))


func _draw_over() -> void:
	if not shown:
		return
	var f: Font = _font
	var r := inset_rect()
	var blink := fmod(_clock, 0.5) < 0.3
	var col := RED if _firing else GREEN
	_over.draw_rect(r.grow(1.0), col, false, 2.0)
	for k in 4:
		var cx := r.position.x if k % 2 == 0 else r.end.x
		var cy := r.position.y if k < 2 else r.end.y
		var sx := -1.0 if k % 2 == 0 else 1.0
		var sy := -1.0 if k < 2 else 1.0
		_over.draw_line(Vector2(cx + sx * 5, cy + sy * 5), Vector2(cx + sx * 5 - sx * 22, cy + sy * 5), col, 2.0)
		_over.draw_line(Vector2(cx + sx * 5, cy + sy * 5), Vector2(cx + sx * 5, cy + sy * 5 - sy * 22), col, 2.0)
	# A reticle box on the target (the frame's centre is its middle: the picture frames FRAME_H framing sizes).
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
	# The tag strip under it: PINTLE AUTO, what, how far, FIRING / TRACKING.
	_over.draw_rect(Rect2(Vector2(r.position.x, r.end.y + 4), Vector2(r.size.x, 22)), Color(0, 0, 0, 0.6))
	var kind := String(Swarm.bkind_or(_target, ""))
	var kname: String = NAMES.get(kind, kind.to_upper())
	var tag := "%s   %d m" % [kname, roundi(range_m)]
	_over.draw_string(f, Vector2(r.position.x + 6, r.end.y + 20), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 13, GREEN)
	_over.draw_string(f, Vector2(r.position.x + 6, r.position.y + 18), Lang.t("PINTLE AUTO"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GREEN_DIM)
	_over.draw_rect(Rect2(Vector2(r.end.x - 84, r.position.y + 4), Vector2(80, 18)), Color(0, 0, 0, 0.5))
	var st := "FIRING" if _firing and blink else ("" if _firing else "TRACKING")
	_over.draw_string(f, Vector2(r.end.x - 82, r.position.y + 18), Lang.t(st), HORIZONTAL_ALIGNMENT_RIGHT, 76, 12, RED if _firing else GREEN)
