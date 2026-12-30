class_name ZoomView
extends Control
## Optical zoom (Z): a bordered inset over the middle of the view showing what's straight ahead
## through a narrow-FOV camera in its own SubViewport (true optical zoom: sharp, not upscaled
## pixels). Z turns it on at x5 and off again; the mouse wheel zooms it in and out while it's up (the Developer 2026-12-16:
## "change Z to toggle on and off to 5x zoom, mwheel up and down to change zoom level (mwheel goes back to throttle control
## when not zoomed in)"). A controller has no wheel: its button steps x5 -> x10 -> x20 -> off (press()). The viewport only renders while the inset is up.
## A stabilised optic: it follows the main head sensor's aim, smoothed, so the hull's shake
## isn't magnified twenty times.
##
## Story cues: Game.zoom.force(target, magnification, seconds, by) slaves the optics to a world
## point (Vector3) or a node (anything with `pos` in world coordinates, else its render-space
## global_position) for `seconds`, then hands the pilot's own setting back. HUD tag
## "OPTICS SLAVED — <by>". A slaved feed is a small picture-in-picture in the bottom-right corner
## (the datalink insets' place: DeathCam / EventCam, left of the damage paperdoll), never the middle
## of the view, and Z closes it at once (the Developer 2026-10-20: "camera override here is
## intrusive, have it cancellable ... in a corner, smaller"). Under a death / breach / event inset
## in that corner it waits (its time runs on).

const LEVELS := [2.0, 3.0, 4.0, 5.0, 7.0, 10.0, 14.0, 20.0]  # (the wheel's steps)
const STEPS := [3, 5, 7]  # (the controller's x5, x10, x20)
const RES := Vector2i(640, 400)  # the inset's render size (16:10); 2x MSAA
const WIDTH := 0.46  # of the screen's width
const CYAN := Color(0.45, 0.85, 1.0)
const CYAN_DIM := Color(0.45, 0.85, 1.0, 0.45)
const AMBER := Color(1.0, 0.68, 0.2)

var m  # main.gd
var vp: SubViewport
var cam: Camera3D
var tex: TextureRect
var _over: Control  # the frame, reticle and readouts, drawn over the picture
var _font := Game.own_font()  # (its own shaped-text cache: Game.own_font)
var level := -1  # index into LEVELS; -1 off
## The Type 87 Support's scope (the Developer 2026-11-06): RMB held raises the same optics at x5, Z steps x5 -> x10 ->
## x20 and round; let go and it's down, the pilot's own Z setting back. Its own optic, not Z's inset (the Developer
## 2026-11-06: "a proper gun sight with round scope picture"): a round sight picture as tall as the screen in a dark
## surround, the HUD faded out but for the sight's own readouts (_draw_sight); it drifts when the machine isn't steady.
var scope_on := false
var scope_level := 0
const SCOPE_LEVELS := [5.0, 10.0, 20.0, 30.0]  # (the Developer 2026-11-06: higher than Z's, it's a special scope; x30 the top)
## The zoom levels of the long gun in hand: a mod's own ("scope"), else SCOPE_LEVELS.
func scope_levels() -> Array:
	return m.weapons._own.get("scope", SCOPE_LEVELS) if m != null and m.weapons != null else SCOPE_LEVELS


## Z's zoom levels: a mod gun's own "scope" while it's in hand, up at its first (a player 2026-12-17: "mouse wheel zoom overrides the zoom
## levels of modded weapons"), else LEVELS.
func z_levels() -> Array:
	return m.weapons._own["scope"] if _mod_levels() else LEVELS


func _mod_levels() -> bool:
	return m != null and m.weapons != null and m.weapons._own.has("scope") and not m.weapons.melee_hand(1)


## The gun in hand changed, or went away, with Z's zoom up: the nearest of the new levels to what it was at.
var _lv_was: Array = LEVELS


func _fit_level() -> void:
	var lv := z_levels()
	if is_same(lv, _lv_was):
		return
	if level >= 0:
		var mag := float(_lv_was[mini(level, _lv_was.size() - 1)])
		level = 0
		for i in lv.size():
			if absf(float(lv[i]) - mag) < absf(float(lv[level]) - mag):
				level = i
	_lv_was = lv


const SCOPE_DIAM := 0.94  # of the screen's height
const SCOPE_RAISE := 0.14  # s
var _scope_k := 0.0  # 0 Z's inset / nothing .. 1 the sight fully up
var _scope_sized := false  # the viewport's the sight's square one
var _steady_k := 1.0
var _sway := Vector2.ZERO
var _base_size := RES
var _stest := -1  # (tests, --scopetest=<level>: the scope held, single shot then auto fired from 4 s and 6 s)
var _forced := {}  # {"target", "mag", "until", "by"} while a story cue has the optics
var _basis := Basis()
var _clock := 0.0
var _level_at := 0.0  # (_clock) when the pilot's own level last changed: press()'s dwell
var _was_on := false
var _snow: ColorRect  # (the damaged head sensor's static over the inset: update)
var shown := false  # the inset is up this frame (tests, prof)
var _prof := "--prof" in OS.get_cmdline_user_args()
var _zlog := "--zoomlog" in OS.get_cmdline_user_args()  # (tests: the slaved feed's force / Z lines)
var _prof_t := 0.0
var _prof_n := 0
var _prof_gpu := Vector2.ZERO  # summed GPU ms: (the inset, the main world view)


func setup(main, world: World3D, layer: CanvasLayer) -> void:
	m = main
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scopetest="):
			_stest = int(a.substr(12))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.world_3d = world
	vp.size = RES
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.near = 2.0  # (a narrow view: depth precision matters more than the last metres)
	cam.far = 24000.0
	vp.add_child(cam)
	cam.current = true
	tex = TextureRect.new()
	tex.texture = vp.get_texture()
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_SCALE
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.visible = false
	add_child(tex)
	_snow = ColorRect.new()
	_snow.material = ShaderMaterial.new()
	(_snow.material as ShaderMaterial).shader = load("res://shaders/zoom_static.gdshader")
	_snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_snow.visible = false
	tex.add_child(_snow)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	layer.add_child(self)
	if _prof:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		RenderingServer.viewport_set_measure_render_time(m.world_vp.get_viewport_rid(), true)


## Graphics quality (main.gd): the inset renders at RES x k, no bigger than it shows on screen
## (never under RES), with this MSAA.
func set_quality(k: float, msaa: Viewport.MSAA) -> void:
	var on_screen: float = UiScale.win_px(m).x * WIDTH
	if bool(Game.gfx("res").get("smooth", false)):
		k *= UiScale.k  # (as sharp on a big screen)
	var w := clampf(RES.x * k, RES.x, maxf(on_screen, RES.x))
	_base_size = Vector2i(roundi(w), roundi(w * RES.y / RES.x))
	vp.size = Vector2i(_base_size.x, _base_size.x) if _scope_sized else _base_size
	vp.msaa_3d = msaa


## The cockpit's SCREEN LOOK on the inset too (screen_look_2d.gdshader): CURRENT and CLEAR draw
## it plain; the screen-effect looks put the same effect over it.
func set_look(i: int) -> void:
	if i < 2:
		tex.material = null
		return
	var mat := tex.material as ShaderMaterial
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load("res://shaders/screen_look_2d.gdshader")
		tex.material = mat
	mat.set_shader_parameter(&"look", i)


## Z: on at x5 (or as set at the TSF OS: ZOOM 10), or off. The long gun's scope (RMB held): its next level, as ever.
func toggle() -> void:
	if scope_on:
		press()
		return
	level = (0 if _mod_levels() else Weapons.TsfOs.zoom_at) if level < 0 else -1
	_level_at = _clock
	_say()


## The wheel: +1 in, -1 out while the pilot's own zoom or scope is up; 0: not the zoom's, the throttle or the chase view has it.
static func wheel(event: InputEvent) -> int:
	var b := event as InputEventMouseButton
	if b == null or not b.pressed or not b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return 0
	var z = Game.zoom
	if z == null or not z.shown or not z.pilot_zoomed() or z.forced():
		return 0
	return 1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1


func step(d: int) -> void:
	if scope_on:
		scope_level = clampi(scope_level + d, 0, scope_levels().size() - 1)
	else:
		level = clampi(level + d, 0, z_levels().size() - 1)
		_level_at = _clock
	_say()


func _say() -> void:
	if m.shots_dir != "" or _zlog:
		LogBatch.out("ZOOM %.1f %s" % [m.mission_t, ("x%d" % int(magnification())) if pilot_zoomed() else "off"])


## The controller's button: quick presses step x5 -> x10 -> x20 -> off as cycle() does, but once a level has been
## up DWELL_OFF s or more the next Z puts the optics away (the Developer's playtest 2026-10-25 #2: "if Z is left
## on zoom for a few seconds, the next Z should cancel zoom").
const DWELL_OFF := 4.0


func press() -> void:
	if scope_on:
		scope_level = (scope_level + 1) % scope_levels().size()
		return
	if level >= 0 and _clock - _level_at >= DWELL_OFF:
		level = z_levels().size() - 1  # (cycle() steps it on to off)
	cycle()


## The controller's plain step: x5 -> x10 -> x20 -> off (tests, the drills' autopilot).
func cycle() -> void:
	var next := (range(z_levels().size()) if _mod_levels() else STEPS).filter(func(i): return i > level)
	if level < 0 and not _mod_levels():
		next = [Weapons.TsfOs.zoom_at]  # (first as Z's)
	level = int(next[0]) if not next.is_empty() else -1
	_level_at = _clock
	_say()


## THROUGH THE ZOOM, NEAR MODELS (the Developer's playtest 2026-11-11: "battleships use distant mode even when zoomed in, should be close
## up model when zoomed", "the a10s, i zoomed in but it was not the close up model"): the far-model swaps measure from the main
## camera, or by the engine's view range from the zoom's own camera, its true distance. One test for all of them: p (render space)
## in the zoom's frame and nearer than far_d as it looks through it (its distance over the magnification).
static func near_in_zoom(p: Vector3, far_d: float) -> bool:
	var z = Game.zoom
	if z == null or not z.shown or z.cam == null:
		return false
	var mag := float(z.magnification())
	if mag <= 1.0:
		return false
	var zc: Camera3D = z.cam
	return zc.is_position_in_frustum(p) and zc.global_position.distance_to(p) < far_d * mag


## The zoom's magnification at p (render space) when p is in its frame, else 1: an on-screen-size LOD measured from the main
## camera (MechModel's animation LOD) multiplies its size by it, so what's seen through the zoom is posed as near.
static func mag_at(p: Vector3) -> float:
	var z = Game.zoom
	if z == null or not z.shown or z.cam == null:
		return 1.0
	var mag := float(z.magnification())
	return mag if mag > 1.0 and (z.cam as Camera3D).is_position_in_frustum(p) else 1.0


## A ship's far model by the engine's view range (Battleship, Destroyer, CarrierShip): while near_in_zoom, the near meshes' range
## lifted and the silhouette hidden; back as it was after. Each frame from its _process; returns the new state (cheap when unchanged).
static func ship_lod(ship: Node3D, near: Array, far: Array, far_d: float, was: bool) -> bool:
	var want := near_in_zoom(ship.global_position, far_d)
	if want == was:
		return was
	for mi: GeometryInstance3D in near:
		mi.visibility_range_end = 0.0 if want else far_d
	for mi: GeometryInstance3D in far:
		mi.visible = not want
	return want


func magnification() -> float:
	if not _forced.is_empty():
		return float(_forced["mag"])
	if scope_on:
		var lv := scope_levels()
		return float(lv[mini(scope_level, lv.size() - 1)])
	return float(z_levels()[mini(level, z_levels().size() - 1)]) if level >= 0 else 0.0


## The pilot's own optics are up (Z's or the scope), not a story's slaved feed.
func pilot_zoomed() -> bool:
	return level >= 0 or scope_on


## Z's own inset is on screen: its crosshair is the aim. The HUD's reticle goes (Hud._reticle) and the guns are laid on the crosshair
## at its range (Weapons._lay), a player 2026-12-17: "mouse wheel zoom causes offset on bullet trajectory"; the Developer: "main reticle
## also shouldnt appear whilst the zoom is zoomed in". Not the scope: its drop marks are for laying it yourself.
func aiming() -> bool:
	return shown and level >= 0 and not scope_on and _forced.is_empty()


## A story cue takes the optics: frame `target` (world Vector3, or a node) at `magnification`
## for `seconds`, then give the pilot's own setting back. `by`: who slaved them (HUD tag).
## `locked`: Z can't close this one (the Developer 2026-10-21, FIREFLIES report #5: "don't allow cancelling
## her zoom here, normally it's allowed but not here": Tachibana's look at the first Grappler-class).
func force(target, magnification := 10.0, seconds := 4.0, by := "", locked := false) -> void:
	_forced = {"target": target, "mag": maxf(magnification, 1.5), "until": _clock + seconds, "by": by, "locked": locked}
	if m.shots_dir != "" or _zlog:
		LogBatch.out("ZOOM %.1f forced x%d for %.1f s%s%s" % [m.mission_t, int(magnification), seconds, (" by " + by) if by != "" else "", " (locked)" if locked else ""])


## Z while a story cue has the optics: the slaved feed closes now, the pilot's own setting back.
## True when there was one to close (or a locked one is up: then Z does nothing at all, not even the
## pilot's own zoom).
func cancel_forced() -> bool:
	if _forced.is_empty():
		return false
	if bool(_forced.get("locked", false)):
		if m.shots_dir != "" or _zlog:
			LogBatch.out("ZOOM %.1f slaved feed is locked: Z ignored" % m.mission_t)
		return true
	_forced = {}
	if m.shots_dir != "":
		LogBatch.out("ZOOM %.1f slaved feed closed by the pilot" % m.mission_t)
	return true


func forced() -> bool:
	return not _forced.is_empty()


func forced_locked() -> bool:
	return not _forced.is_empty() and bool(_forced.get("locked", false))


## --zoom-lock-test: the first slaved feed, 0.6 s up: Z pressed for real (an InputEventAction through main's
## input); 0.3 s on, a locked feed must still be up and an open one closed. ZOOM LOCK TEST PASS / FAIL.
var _ztest := "--zoom-lock-test" in OS.get_cmdline_user_args()
var _zt_state := 0
var _zt_at := 0.0
var _zt_locked := false


## The scope's sight is what's up (a story's slaved feed keeps its corner).
func _sight() -> bool:
	return scope_on and _forced.is_empty()


## The sight's raise, the HUD's fade, the viewport's square picture and the drift off a machine that isn't steady.
func _sight_update(up: bool, dt: float) -> void:
	var k0 := _scope_k
	_scope_k = move_toward(_scope_k, 1.0 if up else 0.0, dt / SCOPE_RAISE)
	if _scope_k != k0 and m.hud != null and m.player.alive:  # (dead: the death sequence has the HUD's fade, CockpitDeath)
		m.hud.modulate.a = 1.0 - _scope_k
	if up != _scope_sized:  # (the picture's square: the inset's width both ways, never more than it shows on screen)
		_scope_sized = up
		vp.size = Vector2i(_base_size.x, _base_size.x) if up else _base_size
	if not up:
		return
	_steady_k = move_toward(_steady_k, 1.0 if m.weapons.steady() else 0.0, dt * 3.0)
	var drift: float = lerpf(size.y * 0.016, size.y * 0.0015, _steady_k)  # (the picture and its reticle together: the aim's still true)
	_sway = Vector2(sin(_clock * 1.7) + 0.4 * sin(_clock * 4.1), sin(_clock * 2.3 + 1.0)) * drift


func _lock_test() -> void:
	match _zt_state:
		0:
			if not _forced.is_empty():
				_zt_state = 1
				_zt_at = _clock
				_zt_locked = bool(_forced.get("locked", false))
		1:
			if _clock - _zt_at >= 0.6:
				_zt_state = 2
				_zt_at = _clock
				var ev := InputEventAction.new()
				ev.action = &"zoom"
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := InputEventAction.new()
				up.action = &"zoom"
				up.pressed = false
				Input.parse_input_event(up)
				LogBatch.out("ZOOM LOCK TEST %.1f: Z pressed on a %s slaved feed" % [m.mission_t, "locked" if _zt_locked else "open"])
		2:
			if _clock - _zt_at >= 0.3:
				_zt_state = 3
				var still := not _forced.is_empty()
				var ok := still == _zt_locked
				LogBatch.out("ZOOM LOCK TEST %s: the %s feed is %s after Z (pilot zoom level %d)" % ["PASS" if ok else "FAIL",
					"locked" if _zt_locked else "open", "still up" if still else "closed", level])


## Another inset has the bottom-right corner (a death cam, a breach, a soldier in a cockpit, an event cam).
func _corner_taken() -> bool:
	var st = m.get("story")
	var dc = st.get("death_cam") if st != null else null
	if dc != null and is_instance_valid(dc) and not (dc._act as Dictionary).is_empty():
		return true
	var bs = BreachScene.inst
	if bs != null and is_instance_valid(bs) and bs._shown != null:
		return true
	if SoldierInCam.inst != null and SoldierInCam.inst.vp != null:
		return true
	return false


func _target_render(t) -> Variant:
	if t is Vector3:
		return Game.to_render(t)
	if t is Object and is_instance_valid(t):
		if "pos" in t:
			return Game.to_render(t.pos)
		if t is Node3D:
			return (t as Node3D).global_position
	return null


## Per frame (main.gd _process, after the cockpit has placed the sensor camera).
func update(dt: float) -> void:
	_clock += dt
	if _prof:
		_prof_report(dt)
	if _ztest:
		_lock_test()
	if not _forced.is_empty() and (_clock >= float(_forced["until"]) or _target_render(_forced["target"]) == null):
		_forced = {}
	var p: PilotMech = m.player
	var was_scope := scope_on
	scope_on = m.weapons != null and (m.weapons.scope_held() or (_stest >= 0 and m.weapons.scope_ready()))
	if scope_on and not was_scope:
		scope_level = _stest if _stest >= 0 else 0
		if m.cockpit != null and _stest < 0:
			m.cockpit.gesture("zoom")
	if _stest >= 0 and m.weapons != null and m.mission_t > 4.0:
		Weapons.fire_mode = "SEMI" if m.mission_t < 6.0 else "AUTO"
		p.auto["fire"] = true
	_fit_level()
	var mag := magnification()
	# THIRD PERSON (the Developer's playtest 2026-11-27 #2: "Z should zoom in for f4 mode"): Z's own inset in the chase views too,
	# through the chase camera (its place and aim: the middle of the picture is the reticle's line there). The scope's sight and
	# a story's slaved feed stay the cockpit's.
	var chase_z: bool = m.chase and level >= 0 and not scope_on and _forced.is_empty()
	var on: bool = mag > 0.0 and p.alive and p.phase == "mech" and not m._outside and not m.cinema and (chase_z if m.chase else m.cockpit.screens == "video")
	if on and not _forced.is_empty() and _corner_taken():
		on = false  # (a death / breach / event inset has the corner: the slaved feed waits under it)
	shown = on
	_own_out(on and chase_z, dt)
	if on:
		# The renderer picks a mesh's LOD by its size in this viewport's pixels, and the inset is drawn small (RES) then
		# stretched up: at 1 px it held the BETA on their coarse LODs however far you zoomed (the Developer 2026-11-07,
		# x20 on Grapplers 2-3 km off: "im zoomed in, they should update to better models"). SWARM ZOOM DETAIL sets a
		# finer threshold here, in the inset only (HIGH: +0.3 ms GPU for ~300 BETA at x20 on a 4090).
		var zd: float = Game.swarm.zoom_detail if Game.swarm != null else 0.0
		var px := 1.0 if zd <= 0.0 else (0.5 if zd <= 8000.0 else 0.25)
		if vp.mesh_lod_threshold != px:
			vp.mesh_lod_threshold = px
	_sight_update(on and _sight(), dt)
	tex.visible = on
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		PropsStyle.zoom_tick(false, 1.0, null)  # (the buildings' ranges back as they were)
		if _was_on and Game.swarm != null:
			Game.swarm.zoom_view(1.0, Vector3.ZERO, Vector3.FORWARD, 0.0, dt)  # (the BETA's LODs back to normal)
		_was_on = false
		_over.queue_redraw()
		return
	var sensor: Camera3D = m.chase_cam if chase_z else m.sensor_cam
	cam.cull_mask = sensor.cull_mask & ~(2 | MoveCam.OWN_LAYER)  # (no first-person arms: layer 2; nor your own machine, _own_out. Not HatchCam's layer: AnimeLook's quads share it)
	cam.fov = maxf(rad_to_deg(2.0 * atan(tan(deg_to_rad(sensor.fov) * 0.5) / mag)), 1.05)  # (Camera3D: 1 degree at the least; below it the picture falls back wide)
	var want := sensor.global_basis.orthonormalized()
	var c := m.cockpit as Cockpit
	if c != null and not chase_z:
		# The head sensor's aim without the cockpit's shake: hull attitude x sensor slew.
		var sw: Vector2 = m.weapons.sway if m.weapons != null else Vector2.ZERO  # (a mod gun's: the picture goes with the aim)
		want = (p.render_basis() * Basis.from_euler(Vector3(c.s_pitch + sw.x, c.s_yaw + sw.y, 0.0))).orthonormalized()
	elif chase_z and m.weapons != null:
		# (the chase views' reticle isn't the picture's middle: the guns' ray from the camera, Weapons.aim_from / aim_dir. The
		# Developer's playtest 2026-11-27 19:08 #3: "zoom doesnt follow players aim reticle": the inset looked down the camera)
		# (#6 2026-11-28, "third person zoom doesnt match with reticle": it looked at the aim POINT from the camera, which sits off
		# the reticle's ray (the point is traced from the guns, and flicks between a BETA, the ground and the fallback). The HUD draws
		# the chase reticle on aim_dir's ray from this same camera (Hud._reticle), so the inset looks down exactly that ray.)
		var ad: Vector3 = m.weapons.aim_dir()
		if absf(ad.y) < 0.999:
			want = Basis.looking_at(ad, Vector3.UP)
			if preload("res://scripts/chase_roll.gd").live() != 0.0:
				want = want * Basis(Vector3.BACK, preload("res://scripts/chase_roll.gd").live())  # (CHASE CAMERA ROLL: FOLLOW TSF: the inset turned over with the picture)
	if not _forced.is_empty():
		var tp = _target_render(_forced["target"])
		var d: Vector3 = tp - sensor.global_position
		if d.length() > 1.0:
			want = Basis.looking_at(d.normalized(), Vector3.UP)
	_basis = want if not _was_on or chase_z else _basis.slerp(want, 1.0 - exp(-14.0 * dt)).orthonormalized()  # (third person: no lag, the reticle has none)
	_was_on = true
	cam.global_transform = Transform3D(_basis, sensor.global_position)
	PropsStyle.zoom_tick(true, mag, cam)  # (the buildings in its frame drawn at the tier they'd be at that near)
	if Game.swarm != null:
		# What's magnified walks and moves as if it were that near (Swarm.zoom_view): the half-angle
		# across the inset's diagonal.
		var half := atan(tan(deg_to_rad(cam.fov) * 0.5) * Vector2(RES).length() / float(RES.y))
		Game.swarm.zoom_view(mag, cam.global_position + Game.origin,
			-_basis.z, half, dt)
	var r := inset_rect()
	tex.position = r.position
	tex.size = r.size
	var st: float = c.static_amount if c != null and not chase_z else 0.0  # (the same head sensor as the main view: its static too; a chase view has none. A player on 0.7.12, NDIV-7Y)
	_snow.visible = st > 0.001
	if _snow.visible:
		(_snow.material as ShaderMaterial).set_shader_parameter(&"amount", st)
	if _atest:
		_aim_test()
	_over.queue_redraw()


## THIRD PERSON: your own machine kept out of the inset (player report NDIV-M, "third-person zoom scope has a problem": from the
## chase camera, aiming down past the machine, its shoulder filled a corner of the x5 picture). While the inset's up in a chase
## view, its meshes go on MoveCam.OWN_LAYER, which the chase camera sees and this camera doesn't (its shadow stays); back on
## layer 1 once it's down. Laid again every 0.25 s (a gun or sword taken into a hand is a new mesh on layer 1). Runs before
## MoveCam each frame (main.gd's _process), so a switch to the cockpit mid-move hands the machine straight to its feed.
var _own_hid := false
var _own_t := 0.0


func _own_out(want: bool, dt: float) -> void:
	var mdl = m.player_model
	if mdl == null or not is_instance_valid(mdl):
		_own_hid = false
		return
	if want:
		_own_t -= dt
		if not _own_hid or _own_t <= 0.0:
			_own_t = 0.25
			_own_hid = true
			MoveCam._set_layers(mdl, MoveCam.OWN_LAYER)
	elif _own_hid:
		_own_hid = false
		MoveCam._set_layers(mdl, 1)


## --zoom-aim-test (with --tracers=gd; --aim-range=<m> puts something under the crosshair at that range): how far your rounds pass from
## what was under the zoom's crosshair as each left, the mean of every AIM_TEST_N: pixels of the inset at 1080p (+ right, + down) and metres
## there. Aim them with a debug scene's "pitch" or "aim". ZOOM AIM lines.
var _atest := "--zoom-aim-test" in OS.get_cmdline_user_args()
const AIM_TEST_N := 20
var _at_seen := {}  # round -> the aim point it left for; ZERO once measured
var _at_sum := Vector2.ZERO  # metres
var _at_n := 0
var _at_key := ""


func _aim_test() -> void:
	var w = m.weapons
	var key := "%s x%.0f" % ["chase" if m.chase else ("scope" if scope_on else "cockpit"), magnification()]
	if key != _at_key:
		_at_key = key
		_at_sum = Vector2.ZERO
		_at_n = 0
		_at_seen.clear()
	for t: Dictionary in w._tracers:
		if not t["mine"] or int(t["by"]) != m.player.slot:
			continue
		var vel: Vector3 = t["vel"]
		var id := str(t["start"]) + str(vel.x)
		if not _at_seen.has(id):
			_at_seen[id] = w._aim_point if float(t["age"]) < 0.05 else Vector3.ZERO
		var ap: Vector3 = _at_seen[id]
		if ap == Vector3.ZERO:
			continue
		var b := Basis.looking_at((ap - (t["start"] as Vector3)).normalized(), Vector3.UP)
		var left := (ap - (t["pos"] as Vector3)).dot(-b.z) / maxf(vel.dot(-b.z), 1.0)
		if left > 0.15:
			continue
		_at_seen[id] = Vector3.ZERO
		var off := b.inverse() * ((t["pos"] as Vector3) + vel * left + Vector3(0, -4.9 * left * left, 0) - ap)  # (flown on to the range: one that hits stops short)
		_at_sum += Vector2(off.x, -off.y)
		_at_n += 1
		if _at_n == AIM_TEST_N:
			var rng := ap.distance_to(cam.global_position + Game.origin)
			var mean := _at_sum / _at_n
			var px := mean / rng / tan(deg_to_rad(cam.fov) * 0.5) * 276.0  # (the inset's half height at 1080p)
			LogBatch.out("ZOOM AIM %s range %.0f m speed %.0f: rounds %+.1f px right %+.1f px down (%+.2f m, %+.2f m)  aim point off the crosshair %.2f mrad  ground %s" % [key, rng, vel.length(),
				px.x, px.y, mean.x, mean.y, ((w._aim_point as Vector3) - cam.global_position - Game.origin).angle_to(-_basis.z) * 1000.0, w._aim_ground])
			_at_sum = Vector2.ZERO
			_at_n = 0


## The gun sight: the dark surround round the picture, a duplex reticle, the round's drop at 1 / 2 / 3 km below the centre
## (put the target on the mark for its range), and in the surround the zoom, range, fire mode, steadiness and ammunition.
func _draw_sight(f: Font, r: Rect2) -> void:
	var c := r.get_center()
	var rad := r.size.y * 0.5
	var a := _scope_k
	var w := size.length() * 1.2
	_over.draw_arc(c, rad + w * 0.5, 0.0, TAU, 128, Color(0.012, 0.014, 0.018, a), w)
	for i in 16:  # (the tube's shadow inside the rim, soft)
		var fall := 1.0 - i / 16.0
		_over.draw_arc(c, rad - 1.0 - i * 2.5, 0.0, TAU, 96, Color(0.012, 0.014, 0.018, a * 0.6 * fall * fall), 2.5)
	_over.draw_arc(c, rad, 0.0, TAU, 128, Color(0.32, 0.36, 0.4, a), 2.0, true)
	var ink := Color(0.03, 0.035, 0.04, 0.95 * a)
	var halo := Color(1.0, 1.0, 1.0, 0.16 * a)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var from: Vector2 = c + d * rad * 0.36
		var to: Vector2 = c + d * rad * 0.985
		_over.draw_line(from, to, ink, 5.0)  # (the heavy posts, to lead the eye in)
		var inner: Vector2 = c + d * 7.0
		_over.draw_line(inner, from, halo, 3.0)
		_over.draw_line(inner, from, ink, 1.0)
	for i in range(1, 4):  # (the wind's ticks, on the bar)
		for sd in [-1.0, 1.0]:
			var q: Vector2 = c + Vector2(sd * rad * 0.09 * i, 0.0)
			_over.draw_line(q + Vector2(0.0, -5.0), q + Vector2(0.0, 5.0), ink, 1.0)
	_over.draw_circle(c, 1.6, Color(1.0, 0.45, 0.1, a))
	var half := tan(deg_to_rad(cam.fov) * 0.5)
	for km in [1, 2, 3]:
		var t: float = km * 1000.0 / m.weapons.hand_speed()
		var y: float = 0.5 * 9.8 * t * t / (km * 1000.0) / half * rad
		var at := c + Vector2(0.0, y)
		_over.draw_line(at - Vector2(9.0, 0.0), at + Vector2(9.0, 0.0), Color(1.0, 0.68, 0.2, a), 1.5)
		if y / km >= 11.0 or km == 3:  # (x5: too close to number them all)
			_over.draw_string(f, at + Vector2(12.0, 4.0), Lang.t(str(km)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.68, 0.2, a))
	# The readouts in the surround, still against the picture's drift.
	var mid := size * 0.5
	var side := size.y * SCOPE_DIAM * 0.5 + 24.0
	var lc := Color(CYAN, a)
	var ld := Color(CYAN_DIM, CYAN_DIM.a * a)
	var lx := mid.x - side - 220.0
	_over.draw_string(f, Vector2(lx, mid.y - 12.0), "x%d" % roundi(magnification()), HORIZONTAL_ALIGNMENT_RIGHT, 220, 30, lc)
	_over.draw_string(f, Vector2(lx, mid.y + 12.0), Lang.t("SCOPE  照準"), HORIZONTAL_ALIGNMENT_RIGHT, 220, 13, ld)
	var lv := scope_levels()
	_over.draw_string(f, Vector2(lx, mid.y + 32.0), ("Z: x%d" % int(lv[(scope_level + 1) % lv.size()])) if PadInput.using else Lang.t("WHEEL: ZOOM"), HORIZONTAL_ALIGNMENT_RIGHT, 220, 13, ld)
	var wp = m.weapons
	var rx := mid.x + side
	var rng: float = wp.aim_range()
	_over.draw_string(f, Vector2(rx, mid.y - 12.0), Lang.t(("%d m" % roundi(rng)) if rng >= 0.0 else "--- m"), HORIZONTAL_ALIGNMENT_LEFT, 220, 26, lc)
	var st: bool = wp.steady()
	_over.draw_string(f, Vector2(rx, mid.y + 12.0), Lang.t(Weapons.fire_mode + ("  STEADY" if st else "  UNSTEADY")), HORIZONTAL_ALIGNMENT_LEFT, 220, 14, lc if st else Color(AMBER, a))
	var g: Dictionary = wp.guns["arms"][1]
	var ammo := "RELOADING" if float(g.get("reload", 0.0)) > 0.0 else "%d / %d MAG" % [int(g.get("left", 0)), int(g.get("spare", 0))]
	_over.draw_string(f, Vector2(rx, mid.y + 32.0), Lang.t(ammo), HORIZONTAL_ALIGNMENT_LEFT, 220, 13, ld)


## --prof: the GPU time of the inset against the main world view, every 2 s.
func _prof_report(dt: float) -> void:
	_prof_n += 1
	_prof_t += dt
	_prof_gpu += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()) if shown else 0.0,
		RenderingServer.viewport_get_measured_render_time_gpu(m.world_vp.get_viewport_rid()))
	if _prof_t < 2.0:
		return
	LogBatch.out("PROF zoom %s  gpu inset %.2fms  main view %.2fms  draws %d" % [("x%d" % int(magnification())) if shown else "off", _prof_gpu.x / _prof_n, _prof_gpu.y / _prof_n,
		RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) if shown else 0])
	_prof_t = 0.0
	_prof_n = 0
	_prof_gpu = Vector2.ZERO


## HUD MARKS OVER THE PICTURE (player report NDIV-2J, 0.7.8, LASERJAGD at x7: "the Laser-class's target shifts"): the HUD places its
## marks through the pilot's own view, and where the inset lies over that view it shows another picture, magnified: at x7 a Laser-class's
## box sat at about a third of its distance from the middle, off the Laser-class in the picture. `s` is where the HUD put world point `at`
## (absolute). Not under the inset: `s` as it is. Under it: where `at` is in the inset's picture; out of the picture's frame, on its edge
## toward it (`edge`), else Vector2.INF (hidden under the picture).
func mark_at(at: Vector3, s: Vector2, edge := true) -> Vector2:
	if not shown or cam == null:
		return s
	var r := inset_rect()
	if not r.has_point(s):
		return s
	var pt := Game.to_render(at)
	if cam.is_position_behind(pt):
		return s if edge else Vector2.INF
	var q := r.position + cam.unproject_position(pt) * r.size / Vector2(vp.size)
	if r.has_point(q):
		return q
	if not edge:
		return Vector2.INF
	var c := r.get_center()
	var d := q - c
	return c + d * minf(minf(r.size.x * 0.5 / maxf(absf(d.x), 0.001), r.size.y * 0.5 / maxf(absf(d.y), 0.001)), 1.0)


func inset_rect() -> Rect2:
	if _sight():
		var d := size.y * SCOPE_DIAM * lerpf(0.86, 1.0, smoothstep(0.0, 1.0, _scope_k))
		return Rect2(size * 0.5 + _sway - Vector2(d, d) * 0.5, Vector2(d, d))
	if not _forced.is_empty():
		# A story's slaved feed: the datalink insets' corner (DeathCam.inset_rect: left of the paperdoll,
		# under the altitude tape), the same width, this feed's own 16:10.
		var fw := clampf(size.x * 0.175, 200.0, 420.0)
		var fh := fw * float(RES.y) / float(RES.x)
		var r := Rect2(Vector2(size.x * 0.852 - fw, size.y * 0.885 - fh), Vector2(fw, fh))
		return m.hud.inset_place(r) if m.hud != null else r
	var w := size.x * WIDTH
	var h := w * float(RES.y) / float(RES.x)
	return Rect2(size * 0.5 - Vector2(w, h) * 0.5, Vector2(w, h))


func _draw_over() -> void:
	if not shown:
		return
	var f: Font = _font
	var r := inset_rect()
	if _sight():
		_draw_sight(f, r)
		return
	var col := AMBER if not _forced.is_empty() else CYAN
	_over.draw_rect(r, col, false, 2.0)
	# Corner brackets just outside the frame.
	for k in 4:
		var cx := r.position.x if k % 2 == 0 else r.end.x
		var cy := r.position.y if k < 2 else r.end.y
		var sx := -1.0 if k % 2 == 0 else 1.0
		var sy := -1.0 if k < 2 else 1.0
		_over.draw_line(Vector2(cx + sx * 6, cy + sy * 6), Vector2(cx + sx * 6 - sx * 28, cy + sy * 6), col, 2.0)
		_over.draw_line(Vector2(cx + sx * 6, cy + sy * 6), Vector2(cx + sx * 6, cy + sy * 6 - sy * 28), col, 2.0)
	# Reticle: a gapped cross with mil-style ticks, and a centre dot.
	var c := r.get_center()
	var arm := r.size.y * 0.22
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_over.draw_line(c + d * 10.0, c + d * arm, col, 1.5)
		for i in range(1, 4):
			var q: Vector2 = c + d * (arm * i / 4.0 + 10.0 * (1.0 - i / 4.0))
			var o: Vector2 = d.orthogonal() * (5.0 if i % 2 == 1 else 8.0)
			_over.draw_line(q - o, q + o, col, 1.0)
	_over.draw_circle(c, 1.6, col)
	var mag := magnification()
	if not _forced.is_empty():
		# The corner feed: a dark backing strip under it for its tag and the key to close it.
		_over.draw_string(f, r.position + Vector2(8, 20), "x%d" % roundi(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
		var by := String(_forced["by"])
		var tag := "OPTICS SLAVED" + ((" — " + by) if by != "" else "")
		_over.draw_rect(Rect2(Vector2(r.position.x, r.end.y + 4), Vector2(r.size.x, 22)), Color(0, 0, 0, 0.55))
		_over.draw_string(f, Vector2(r.position.x + 6, r.end.y + 20), Lang.t(tag), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 13, AMBER if fmod(_clock, 0.6) < 0.4 else CYAN)
		# (the key on the feed itself, top right: the tag under it gets the whole width)
		if not bool(_forced.get("locked", false)):  # (a locked feed: no key to close it)
			_over.draw_rect(Rect2(Vector2(r.end.x - 84, r.position.y + 4), Vector2(80, 20)), Color(0, 0, 0, 0.55))
			_over.draw_string(f, Vector2(r.end.x - 82, r.position.y + 19), Lang.t("[%s] CLOSE" % KeyBinds.short("zoom")), HORIZONTAL_ALIGNMENT_RIGHT, 74, 13, CYAN)
		return
	_over.draw_string(f, r.position + Vector2(12, 26), "x%d" % roundi(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
	_over.draw_string(f, r.position + Vector2(12, 46), Lang.t("OPTICS  光学"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, CYAN_DIM)
	_over.draw_string(f, r.end + Vector2(-312, -12), Lang.t("[%s] NEXT" % KeyBinds.short("zoom") if PadInput.using else "WHEEL: ZOOM   [%s] OFF" % KeyBinds.short("zoom")), HORIZONTAL_ALIGNMENT_RIGHT, 300, 13, CYAN_DIM)
