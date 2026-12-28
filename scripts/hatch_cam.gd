class_name HatchCam
extends Node
## The player's own machine down and swarmed, from the knock-down to the breach (or getting up):
##   1. an EXT CAM inset (bottom left: the wingmate DATALINK inset is bottom right, both can be up)
##      on the player's own hatch: a hull camera's grainy view of the chest, the BETA on it
##      clawing, biting and prying at the hatch (a puppet perched over the bay, the kind that's
##      latched or nearest; the other clingers drawn on the hull), the hatch dented, sparking and
##      gapping wider as LastResort's breach timer runs down. "EXT CAM - HATCH / BREACH 64%".
##   2. under FAIL_AT hull the main sensor feeds glitch and die: the cockpit goes dark (the panels
##      unpowered, the world view not rendered at all), red emergency light, the breach alarm,
##      the HUD barely there. The inset is the only window left.
##   3. the breach (LastResort._breached): the front of the cockpit is torn open, daylight floods
##      in and the BETA reaches in at the pilot (Tank-class hands and mouth, a Soldier's arms and
##      jaw), lunging into the camera for the bite; the inset shows the hatch go and drops to
##      static. The death is LastResort's (the open mic, the bite scream, the static).
## Getting up again (story rescue, --tough) puts the screens and the cockpit back.
##
## THE POD (LastResort._pod_eaten with the scene on: lr.pod_scene): ejected, still in the seat of the landed block, the
## same 3 from there: no EXT CAM (the pod has only its corner POD CAM, which drops to snow), the screens die to the red
## light, the block's front torn away, a Tank-class's (or a Soldier-class's) arm in through the hole, the grab, the
## drag into its mouth, black. Opened at the tear (_open_pod), not at a knock-down.
## Everything is created when it starts and freed when it ends; the inset is 320x240.
##
## The player's own machine isn't drawn in the cockpit view (the head sensor is inside it): while
## the inset is up its meshes go on OWN_LAYER, which the inset camera and the chase camera see
## and the sensors don't.

const FAIL_AT := 0.45  # hull left (of BREACH_TIME) when the main feeds give out
const FAIL_T := 1.6  # seconds of the feeds glitching before they die
const OWN_LAYER := 1 << 19  # render layer 20: the player's own machine, seen by this camera only
const LOST_T := 1.4  # after the breach: the inset sees the hatch go, then static
const YANK_T := 0.35  # the end: wrenched out of the seat into its mouth over this long...
const BLACK_UNDER := 0  # the held black's canvas layer: over the 3D, under the HUD (1) and the rest
const BLACK_T := 2.2  # ...then black and silence, this long, before whatever comes next

static var inst: HatchCam

var m  # main.gd
var kind := ""  # "tank" | "soldier": the BETA at the hatch (BreachScene's drag-out uses the same)
var active := false
var _t := 0.0
var _clock := 0.0
var _fail := -1.0  # >= 0: seconds since the feeds started failing
var _dead_screens := false
var _breach_t := -1.0  # >= 0: seconds since the breach
var _shake := 0.0
var _spark_t := 0.0
var _clingers := -1
var _dents: Array[Node3D] = []
# the inset
var vp: SubViewport
var cam: Camera3D
var inset: Control
var _tex: TextureRect
var _over: Control
var _feed_mat: ShaderMaterial
# the puppet on the hatch (outside)
var _pup: Dictionary = {}
# the cockpit torn open (inside)
var _torn: Node3D
var _in_pup: Dictionary = {}
var _flood: OmniLight3D
var _red: OmniLight3D
var _env: Environment
var _env_ambient := -1.0
var _hud_a := 1.0
var _black: CanvasLayer
var _black_t := -1.0
var _yank_from := Transform3D()
var _maw0 := Vector3.INF  # (the mouth, where the drag started: the camera's target)
var _grabbed := false
var _bite_t := 0.0
var _bite_seen := false  # BreachScene's first bite on your machine: the bite scream goes out this frame
var _reach: Node3D  # the arm reaching in through the hole (shoulder, stretched to the hand; the v2 Tank-class's: elbow to wrist)
var _upper: Node3D  # (the v2 Tank-class's upper arm, shoulder to elbow)
var _fore_end := 1.0  # (where its forearm mesh ends, of its unit length)
var _hand: Node3D
var _yanking := false
var _final := false  # (the last YANK_T s: the jolt once)
var _swallowed := false  # (the cut to black has happened: once)
var pod := false  # (the ejected pod's breach: _open_pod; no inset, no model of our own to draw)
var pod_tears := 0  # (tests: pod breaches torn open from the seat)
var _prof := "--prof" in OS.get_cmdline_user_args()
var _prof_t := 0.0
var _prof_n := 0
var _prof_gpu := 0.0


func setup(main) -> void:
	m = main
	inst = self
	name = "HatchCam"
	process_priority = 60  # after main.gd and Embark have placed the model and set its hatch
	m.chase_cam.cull_mask |= OWN_LAYER


func _process(dt: float) -> void:
	_clock += dt
	var p: PilotMech = m.player
	var lr = m.last_resort
	if p == null or lr == null:
		return
	var breached: bool = lr._death_t >= 0.0 and String(lr._death_cause) == "BREACHED" and not lr.soldier_in and Game.death_scenes  # (a Soldier-class in the cockpit: CockpitDeath's)
	var pod_in: bool = lr._death_t >= 0.0 and String(lr._death_cause) == "POD BREACHED" and bool(lr.pod_scene) and p.phase == "pod"
	var want: bool = p.alive and p.phase == "mech" and p.downed and lr._breaching
	if not active:
		if want:
			_open()
		elif pod_in:
			_open_pod()
		else:
			return
	breached = breached or (pod and pod_in)
	_t += dt
	if breached and _breach_t < 0.0:
		_on_breach()
	if _black_t >= 0.0:
		_black_t += dt
		if _black_t >= BLACK_T and _black.layer != BLACK_UNDER:
			# The beat of black and silence is over: the sound comes back, and the black stays,
			# under everything drawn on top of the game (the HUD's SIGNAL LOST, the radio, the
			# debrief, the memorial, the funeral): the cockpit is never seen again.
			_black.layer = BLACK_UNDER
			AudioServer.set_bus_mute(0, false)
			BreachScene.blog("black held under the HUD; sound back")
		if _black_t >= BLACK_T:
			m.hud.modulate.a = move_toward(m.hud.modulate.a, 1.0, dt / 0.8)  # (the death screen fades up out of it)
		if m.chase_view.visible:
			m.chase_view.visible = false  # (no world view on top of the black either)
		return
	if _breach_t >= 0.0:
		_breach_t += dt
		if not p.alive and _yanking:
			if not _swallowed:
				_swallowed = true
				_cut_to_black()
			return
		_inside(dt)
		if _breach_t > LOST_T + 0.6:
			_close_inset()
		elif vp != null:
			_update_inset(dt, p, lr)
		if not p.alive and _breach_t > LOST_T + 0.6:
			pass  # (the torn cockpit stays as it is: that's the end)
		return
	if not want:
		if not Game.death_scenes and (lr._death_t >= 0.0 or CockpitDeath.going()):
			if not p.alive:
				_close_inset()
			return  # (DEATH SEQUENCES OFF: the cockpit stays as it is till the static has covered it)
		_close(true)  # back on its feet (or out of it some other way)
		return
	_update_inset(dt, p, lr)
	var hull: float = clampf(float(lr.breach) / LastResort.BREACH_TIME, 0.0, 1.0)
	if hull < FAIL_AT and _fail < 0.0:
		_fail = 0.0
		if m.shots_dir != "":
			LogBatch.out("HATCH CAM: main feeds failing at %.1f s (hull %d%%)" % [m.mission_t, roundi(hull * 100.0)])
	if _fail >= 0.0:
		_fail += dt
		_failing(dt)


# --- starting, ending ---

func _open() -> void:
	active = true
	_t = 0.0
	_fail = -1.0
	_dead_screens = false
	_breach_t = -1.0
	_clingers = -1
	kind = BreachScene.pick_kind(m.player)
	if BreachScene.inst and BreachScene.inst._force_kind != "":
		kind = BreachScene.inst._force_kind  # (tests: --breachkind)
	var mdl: MechModel = m.player_model
	mdl.visible = true
	_own_layers(true)
	_pup = BreachScene.make_beta(kind)
	m.world_root.add_child(_pup["node"])
	(_pup["node"] as Node3D).top_level = true
	_set_layers(_pup["node"], OWN_LAYER)  # (perched where the head sensor can see it otherwise)
	_open_inset()
	if m.shots_dir != "":
		LogBatch.out("HATCH CAM on at %.1f s: %s at the hatch" % [m.mission_t, kind])


## The landed pod torn open with the pilot in it (LastResort._pod_eaten): straight to the tear, from the seat.
func _open_pod() -> void:
	active = true
	pod = true
	_t = 0.0
	_fail = -1.0
	_dead_screens = false
	_breach_t = -1.0
	kind = BreachScene.pod_kind(m.player)
	var lr = m.last_resort
	if lr.feed != null:
		lr.feed.cut(99.0)  # (the corner POD CAM: knocked out, snow)
	if m.chase or m._outside or m.cinema:
		# (the tear is from the seat: a chase view (F3) stayed on the pod outside and the scene played unseen, the view coming into
		# the seat only at the death: the Developer's playtest 2026-11-20, "f4 third person didnt allow the eating scene for player
		# in first person")
		m._outside = false
		m.cinema = false
		m._chase_off()
		m._apply_view()
		# (and the head square to the hole: out there the mouse had gone on turning a head nobody saw (PilotMech's pod look: the
		# pitch up to 75 deg, a free look left from lying downed up to 120), and the seat's view came in on the roof, the floor or
		# a side wall for the whole scene: the Developer's playtest 2026-11-27 #6, "camear is facing wrong way when i was in f4
		# mode for eat sequence". Only from an outside view: a pilot already in the seat keeps their own look)
		var p: PilotMech = m.player
		LogBatch.out("HATCH CAM: into the seat from an outside view, the head squared (it was pitched %.0f deg, turned %.0f deg)" % [rad_to_deg(p.aim_pitch), rad_to_deg(p.look_yaw())])
		p.aim_pitch = 0.0
		p.free_yaw = 0.0
		p.yaw_target = p.yaw
		var c: Cockpit = m.cockpit
		c.look_off = Vector2.ZERO
		c.look = Vector2.ZERO
		c._aim_yaw = 0.0
		c._aim_pitch = 0.0
	LogBatch.out("HATCH CAM on at %.1f s: the pod, from the seat (%s)" % [m.mission_t, kind])


## Up again (or the simulator's reset): the cockpit and the model as they were.
func _close(recovered: bool) -> void:
	if not active:
		return
	active = false
	if pod:
		pod = false
		_restore_cockpit()
		return
	_close_inset()
	if not _pup.is_empty():
		(_pup["node"] as Node3D).queue_free()
		_pup = {}
	for d in _dents:
		if is_instance_valid(d):
			d.queue_free()
	_dents.clear()
	var mdl: MechModel = m.player_model
	if is_instance_valid(mdl):
		mdl.set_clingers(int(m.player.latched) if recovered else 0, m.cling_parts)  # (back up with them still on: still drawn)
		_own_layers(false)
		mdl.visible = m.chase or m._outside or m.cinema or m.cockpit.body
	_restore_cockpit()
	if m.shots_dir != "":
		LogBatch.out("HATCH CAM off at %.1f s%s" % [m.mission_t, " (back up)" if recovered else ""])


func reset() -> void:
	_yanking = false
	_final = false
	_swallowed = false
	if _black_t >= 0.0:
		_unblack()
	var was_breached := _breach_t >= 0.0
	_close(false)
	_breach_t = -1.0
	if was_breached:
		m.cockpit.set_screens("off" if m.feed_off else "video")
		m._sync_views()
	if is_instance_valid(_torn):
		_torn.queue_free()
		CockpitLoreWreck.restore(m.cockpit)  # (LORE: the room whole again)
	_torn = null
	_in_pup = {}
	_upper = null
	if m.cockpit.panels.size() > 0:
		for pn in m.cockpit.panels:
			pn.visible = true


func _own_layers(on: bool) -> void:
	var mdl: MechModel = m.player_model
	if is_instance_valid(mdl):
		_set_layers(mdl, OWN_LAYER if on else 1)


static func _set_layers(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		var vi := n as VisualInstance3D
		if vi.layers == 1 or vi.layers == OWN_LAYER:
			vi.layers = layer
	for c in n.get_children():
		_set_layers(c, layer)


# --- outside: the hatch and what's on it ---

## Tests that run the breach with nobody at it (--breachkind, a test breach rate): the puppet shown anyway.
func _force_pup() -> bool:
	return (BreachScene.inst != null and BreachScene.inst._force_kind != "") or float(m.last_resort.test_rate) > 0.0


func _update_inset(dt: float, p: PilotMech, lr) -> void:
	var mdl: MechModel = m.player_model
	var tx: Transform3D = mdl.torso.global_transform.orthonormalized()
	var out := -tx.basis.z
	var up := tx.basis.y
	var right := tx.basis.x
	var hatch := tx * Vector3(0, 3.1, -2.05)
	var hull: float = clampf(float(lr.breach) / LastResort.BREACH_TIME, 0.0, 1.0) if _breach_t < 0.0 else 0.0
	var k := 1.0 - hull  # how far through they are
	mdl.visible = true  # (main.gd's view switches set it from the view: keep it for this camera)
	# The other clingers on the hull (the chest's own spot is the puppet's).
	var n: int = mini(int(p.latched), 8)
	if n != _clingers and _breach_t < 0.0:
		_clingers = n
		mdl.set_clingers(n, m.cling_parts)
		_set_layers(mdl, OWN_LAYER)
	var chest := mdl.hatch_clinger()
	if chest != null:
		chest.visible = false
	if _breach_t < 0.0:
		# The hatch giving: a gap that widens and jerks as they wrench at it; dents; sparks.
		var wrench := (0.5 + 0.5 * sin(_clock * 9.0)) * (0.5 + 0.5 * sin(_clock * 23.0))
		mdl.set_hatch(clampf(0.012 + 0.11 * k * k + 0.03 * k * wrench, 0.0, 0.2))
		while _dents.size() < int(k * 5.0) and mdl.hatch_pivot != null:
			_dent(mdl)
		_spark_t -= dt * (0.6 + 4.0 * k)
		if _spark_t <= 0.0:
			_spark_t = randf_range(0.6, 1.4)
			_shake = 0.6
			if Game.gore:
				for i in 3:
					Game.gore.spark(hatch + Game.origin, (out + up * 0.4 + right * randf_range(-1, 1)).normalized() * randf_range(6.0, 11.0))
		# The BETA at it: perched on the chest over the bay, facing down it, clawing and biting.
		if not _pup.is_empty():
			var pup: Node3D = _pup["node"]
			# (only while something is really at the hatch, LastResort.crew: the Developer's playtest 2026-11-22, "tank
			# magically on me when i tried to walk with one leg": downed by a fall, the nearest Tank-class 1.3 km off, the
			# puppet sat on the chest anyway)
			var crew: Vector2i = lr.crew
			pup.visible = crew.x + crew.y > 0 or _force_pup()
			var pry := 0.5 + 0.5 * sin(_clock * (5.0 + 3.0 * k))
			var bite := maxf(0.0, sin(_clock * 3.1)) ** 4
			var pitch := 0.25 + 0.3 * pry + 0.2 * bite
			var bb := Basis(right, -pitch) * Basis(right, out, up)
			var back := 2.3 if kind == "tank" else 1.25
			var at := hatch + up * (back - 0.5 * pry) + out * (0.15 + 0.1 * sin(_clock * 13.0)) + right * 0.15 * sin(_clock * 2.3)
			pup.global_transform = Transform3D(bb.orthonormalized(), at)
			(_pup["jaw"] as Node3D).rotation.x = 0.6 * bite
			for i in (_pup["arms"] as Array).size():
				var arm: Node3D = _pup["arms"][i]
				arm.rotation.x = -0.6 - 0.5 * sin(_clock * 11.0 + i * 1.7)
	elif not _pup.is_empty():
		(_pup["node"] as Node3D).visible = false  # (the drag-out's own BETA has it now)
	if vp == null:
		return
	var on: bool = m.hud.visible
	inset.visible = on
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	# A hull camera: low on the shoulder, looking across the chest at the hatch.
	_shake = maxf(_shake - dt * 3.0, 0.0)
	var eye := hatch + out * 7.5 + right * 5.0 + up * 4.0 + Vector3(0, 1.5, 0)
	var g := Terrain.height(eye.x + Game.origin.x, eye.z + Game.origin.z) - Game.origin.y + 1.2
	eye.y = maxf(eye.y, g)
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.04 + 0.2 * _shake)
	var look := hatch + up * 0.9 + out * 0.3
	cam.global_transform = Transform3D(Basis.looking_at((look + j - eye).normalized(), Vector3.UP), eye)
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, BreachScene.INSET_RES)
	var lost := clampf((_breach_t - LOST_T) / 0.3, 0.0, 1.0) if _breach_t >= 0.0 else 0.0
	_feed_mat.set_shader_parameter("t", _clock)
	_feed_mat.set_shader_parameter("lost", lost)
	_feed_mat.set_shader_parameter("noise", 0.14 + 0.18 * k + 0.15 * _shake)
	_over.queue_redraw()
	if _prof:
		_prof_n += 1
		_prof_t += dt
		_prof_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
		if _prof_t >= 1.0:
			LogBatch.out("PROF hatch cam  gpu %.2fms  draws %d  (%dx%d)%s" % [_prof_gpu / _prof_n,
				RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				vp.size.x, vp.size.y, "  main view off" if _dead_screens else ""])
			_prof_t = 0.0
			_prof_n = 0
			_prof_gpu = 0.0


## A dent punched into the hatch: a dark buckled plate, a bright scrape across it.
func _dent(mdl: MechModel) -> void:
	var d := Node3D.new()
	var i := _dents.size()
	d.position = Vector3(randf_range(-0.8, 0.8), randf_range(-1.7, -0.4), -0.42)
	d.rotation = Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf() * TAU)
	mdl.hatch_pivot.add_child(d)
	BreachScene._box(d, Vector3(0.55, 0.4, 0.08), Vector3.ZERO, BreachScene._mat(Color(0.08, 0.08, 0.09)))
	BreachScene._box(d, Vector3(0.7, 0.05, 0.1), Vector3(0, 0.05 * (i % 3 - 1), -0.02), BreachScene._mat(Color(0.75, 0.74, 0.7)))
	_set_layers(d, OWN_LAYER)
	_dents.append(d)
	m.last_resort.hull_sound("metal_twist", 2.0)


func _open_inset() -> void:
	vp = SubViewport.new()
	vp.world_3d = m.world_vp.find_world_3d()
	vp.size = BreachScene.INSET_RES
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.near = 0.3
	cam.far = 400.0
	cam.fov = 52.0
	cam.cull_mask = (m.sensor_cam.cull_mask & ~2) | OWN_LAYER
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
	_feed_mat = ShaderMaterial.new()
	_feed_mat.shader = BreachScene._feed_shader()
	_tex.material = _feed_mat
	inset.add_child(_tex)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	inset.add_child(_over)
	# On the HUD's canvas layer but not under the HUD: it stays lit when the HUD dims with the
	# dead screens (and hides when the HUD is switched off: see _update_inset).
	m.hud.get_parent().add_child(inset)
	if _prof:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)


func _close_inset() -> void:
	if vp == null:
		return
	inset.queue_free()
	vp.queue_free()
	vp = null
	cam = null
	inset = null


## Bottom left, the same size as the wingmate inset (bottom right): above the radio log, clear
## of the speed readout.
func inset_rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.175, 200.0, 420.0)
	var h := w * 0.75
	return m.hud.inset_place(Rect2(Vector2(sz.x * 0.2, sz.y * 0.69 - h), Vector2(w, h)), true)


func _draw_over() -> void:
	if vp == null:
		return
	var f: Font = Game.font
	var r := inset_rect()
	var lr = m.last_resort
	var hull: float = clampf(float(lr.breach) / LastResort.BREACH_TIME, 0.0, 1.0) if _breach_t < 0.0 else 0.0
	var pct := roundi((1.0 - hull) * 100.0)
	var lost := _breach_t >= LOST_T
	var col := Color(0.55, 0.95, 0.65).lerp(Color(1.0, 0.68, 0.2), clampf((0.75 - hull) / 0.4, 0.0, 1.0))
	if hull < 0.25 or _breach_t >= 0.0:
		col = Color(1.0, 0.25, 0.2)
	var dim := Color(col.r, col.g, col.b, 0.6)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 20.0), 11, 17)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.65))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("EXT CAM - HATCH / BREACH %d%%" % pct if _breach_t < 0.0 else "EXT CAM - HATCH / BREACHED"), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8, fs, col)
	_over.draw_string(f, r.position + Vector2(6, fs + 4), "%02d:%05.2f" % [int(_t / 60.0), fmod(_t, 60.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, dim)
	# Hull integrity, worse and worse.
	var status := ""
	if _breach_t >= 0.0:
		status = "SIGNAL LOST" if lost else "HATCH SEAL BREACHED"
	elif hull > 0.75:
		status = "HULL %d%%  ARMOUR HOLDING" % roundi(hull * 100.0)
	elif hull > FAIL_AT:
		status = "HULL %d%%  PLATING DEFORMED" % roundi(hull * 100.0)
	elif hull > 0.2:
		status = "HULL %d%%  HATCH SEAL FAILING" % roundi(hull * 100.0)
	else:
		status = "HULL %d%%  SEAL GONE - THEY'RE IN" % roundi(hull * 100.0)
	if lost or hull > 0.4 or fmod(_clock, 0.7) < 0.45:
		_over.draw_rect(Rect2(Vector2(r.position.x, r.end.y - fs - 10), Vector2(r.size.x, fs + 10)), Color(0, 0, 0, 0.45))
		_over.draw_string(f, Vector2(r.position.x, r.end.y - 8), Lang.t(status), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)
	# A hull bar down the right edge.
	var bar := Rect2(Vector2(r.end.x - 9, r.position.y + 8), Vector2(5, r.size.y - fs - 26))
	_over.draw_rect(bar, Color(0, 0, 0, 0.6))
	_over.draw_rect(Rect2(Vector2(bar.position.x, bar.end.y - bar.size.y * hull), Vector2(bar.size.x, bar.size.y * hull)), col)


# --- inside: the screens die, then the front of the cockpit is torn away ---

func _failing(dt: float) -> void:
	var c: Cockpit = m.cockpit
	if _env == null:
		for ch in c.get_children():
			if ch is WorldEnvironment:
				_env = (ch as WorldEnvironment).environment
				_env_ambient = _env.ambient_light_energy
		_red = OmniLight3D.new()
		_red.light_color = Color(1.0, 0.08, 0.04)
		_red.omni_range = 5.0
		_red.position = Vector3(0, 1.9, 0.4)
		c.add_child(_red)
		_hud_a = m.hud.modulate.a
	m.audio.breach_alarm = true
	# The emergency light: a red beacon sweeping round (a pulse, two a second).
	_red.light_energy = 1.4 * pow(0.5 + 0.5 * sin(_clock * TAU * 1.6), 3.0) + 0.15
	if _env:
		_env.ambient_light_energy = lerpf(_env_ambient, 0.08, clampf(_fail / FAIL_T, 0.0, 1.0))
	if _fail < FAIL_T:
		# Glitching out: the picture rolls, tears to static and flickers before it's gone.
		c.static_amount = maxf(c.static_amount, 0.3 + 0.7 * _fail / FAIL_T * randf())
		if c.screens == "video":
			c.video_fade = 0.15 + 0.85 * randf() * (1.0 - _fail / FAIL_T) if randf() < 0.6 else 0.0
			c._apply_video_fade()
		m.hud.modulate.a = _hud_a * (0.3 + 0.7 * randf())
		if randf() < dt * 6.0:
			c.jolt(0.2)
	elif not _dead_screens:
		_dead_screens = true
		c.set_screens("dark")
		m._sync_views()  # (no world view rendered at all now: the inset is the only window)
		m.audio.static_burst()
		m.hud.modulate.a = _hud_a * 0.3
		if m.shots_dir != "":
			LogBatch.out("HATCH CAM: main feeds dead at %.1f s" % m.mission_t)
	elif c.screens != "dark":
		c.set_screens("dark")  # (N or anything else can't bring them back)
		m._sync_views()
	else:
		m.hud.modulate.a = _hud_a * (0.22 + 0.1 * float(fmod(_clock, 0.9) < 0.1))


func _restore_cockpit() -> void:
	var c: Cockpit = m.cockpit
	if is_instance_valid(_red):
		_red.queue_free()
	_red = null
	if _env:
		_env.ambient_light_energy = _env_ambient
	_env = null
	m.audio.breach_alarm = false
	if _fail >= 0.0:
		m.hud.modulate.a = _hud_a
		if m.player.alive and _breach_t < 0.0:
			# (ejected with the hatch about to go: the pod's fault pages stay. The picture came back in the seat, NDIV-6W)
			c.set_screens("fault" if m.player.phase == "pod" else ("off" if m.feed_off else "video"))
			m._sync_views()
	_fail = -1.0
	_dead_screens = false


func _on_breach() -> void:
	_breach_t = 0.0
	var act_kind := kind
	for a in (BreachScene.inst.acts if BreachScene.inst else []):
		if a.mine:
			act_kind = a.kind
	kind = act_kind
	if _fail < 0.0:
		_fail = FAIL_T  # (straight to dark if it never got that far)
		_failing(0.0)
	_tear()
	if pod:
		pod_tears += 1
	if m.shots_dir != "" or pod:
		LogBatch.out("HATCH CAM: %s torn open at %.1f s (%s)" % ["the pod's front" if pod else "cockpit", m.mission_t, kind])


## The front of the cockpit torn away: the main screen gone, bent plates round a ragged hole,
## daylight behind it and the BETA in it.
func _tear() -> void:
	var c: Cockpit = m.cockpit
	if not c.panels.is_empty():
		c.panels[0].visible = false  # the front screen (and the overhead one over it)
		if c.panels.size() > 3:
			c.panels[3].visible = false
	_torn = Node3D.new()
	_torn.name = "TornHull"
	c.add_child(_torn)
	# Daylight through the hole (and the dust in it).
	var sky := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 6.0)
	sky.mesh = q
	# (sky, haze and the ground outside, not a blank card. LORE: blown out, near white, from the dark of the real-size room)
	sky.material_override = PropDetail.daylight(Color(1.0, 0.98, 0.93) if CockpitLoreWreck.on(c) else Color(0.86, 0.88, 0.9))
	sky.position = Vector3(0, 0.3, -6.0)
	_torn.add_child(sky)
	_flood = OmniLight3D.new()
	_flood.light_color = Color(1.0, 0.95, 0.85)
	_flood.omni_range = 7.0
	_flood.light_energy = 4.0
	_flood.position = Vector3(0, 0.4, -2.4)
	_torn.add_child(_flood)
	# The ragged edge: plates bent in, a black void round the hole.
	var dark := BreachScene._mat(Color(0.06, 0.065, 0.075))
	var steel := BreachScene._mat(Color(0.3, 0.32, 0.35))
	var edge := BreachScene._mat(Color(0.75, 0.72, 0.66))
	# (COCKPIT LAYOUT LORE: a real hole cut in the room's front wall, its own metal bent in round it: no loose plates)
	for i in (0 if CockpitLoreWreck.cut_hole(c).is_finite() else 9):
		var a := TAU * float(i) / 9.0 + randf_range(-0.2, 0.2)
		var shard := Node3D.new()
		shard.position = Vector3(cos(a) * 1.75, 0.15 + sin(a) * 1.25, -1.65)
		shard.rotation = Vector3(sin(a) * -0.9, cos(a) * 0.9, a + randf_range(-0.4, 0.4))
		_torn.add_child(shard)
		BreachScene._box(shard, Vector3(randf_range(0.6, 1.2), randf_range(0.35, 0.7), 0.06), Vector3.ZERO, steel if i % 2 == 0 else dark)
		BreachScene._box(shard, Vector3(randf_range(0.5, 1.0), 0.04, 0.07), Vector3(0, 0.2, 0.01), edge)
	# The BETA, right there.
	_in_pup = BreachScene.make_beta(kind)
	_torn.add_child(_in_pup["node"])
	if not (_in_pup["arms"] as Array).is_empty():
		(_in_pup["arms"][0] as Node3D).visible = false  # (that one's the reaching arm below)
	if kind != "tank":
		_soldier_maw()
	else:
		# The human teeth have to read from inches away: lit ivory against the dark gums.
		var mi: MeshInstance3D = (_in_pup["node"] as Node3D).get_child(0)
		var mat := (mi.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		mat.set_shader_parameter("tooth_glow", 0.75)
		mi.material_override = mat
	_build_reach()
	_grabbed = false
	_bite_seen = false
	_maw0 = Vector3.INF
	c.jolt(1.6)
	c.flash = 1.0
	m.audio.thump(1.0)
	m.last_resort.hull_sound("hull_tear", 8.0)
	m.last_resort.hull_sound("metal_twist", 6.0)


## BreachScene: the first bite on your own machine (the bite scream is sent this frame).
func bite() -> void:
	if _breach_t >= 0.0 and not _bite_seen:
		_bite_seen = true
		_bite_t = _breach_t


## In its mouth: the last frame (LastResort skips the static tail for this death).
func swallowing() -> bool:
	return _yanking


## ...and the beat of black after it isn't over (Spectate waits for it).
func blacked() -> bool:
	return _yanking and _black_t < BLACK_T


## Dead: black and silence at once, everything. Held a beat, then whatever comes next.
func _cut_to_black() -> void:
	_black_t = 0.0
	m.hud.modulate.a = 0.0  # (comes back over the black after the beat)
	_black = CanvasLayer.new()
	_black.layer = 128
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.add_child(r)
	add_child(_black)
	AudioServer.set_bus_mute(0, true)
	m.radio.cut()
	BreachScene.blog("VISUAL cut to black")
	_close_inset()
	if m.shots_dir != "":
		LogBatch.out("HATCH CAM: swallowed, cut to black at %.2f s" % m.mission_t)


func _unblack() -> void:
	_black_t = -1.0
	if is_instance_valid(_black):
		_black.queue_free()
	_black = null
	AudioServer.set_bus_mute(0, false)


func _exit_tree() -> void:
	if _black_t >= 0.0 and _black_t < BLACK_T:
		AudioServer.set_bus_mute(0, false)  # (never leave the game silent)


## The Soldier-class's small toothy mouth, made to read from inches away: a black gullet behind
## a row of square teeth top and bottom (the lower row on the jaw, which drops).
func _soldier_maw() -> void:
	if BetaMeshes.soldier_v2_on():
		return  # (the v2's own mouth: long orange teeth, opened by its jaw: BreachScene._soldier_v2_puppet)
	var node: Node3D = _in_pup["node"]
	var jaw: Node3D = _in_pup["jaw"]
	var black := BreachScene._mat(Color(0.05, 0.0, 0.01))
	var tooth := BreachScene._mat(Color(0.95, 0.92, 0.82))
	var gum := BreachScene._mat(Color(0.55, 0.12, 0.16))
	BreachScene._box(node, Vector3(0.3, 0.2, 0.1), jaw.position + Vector3(0, 0.0, -0.2), black)
	BreachScene._box(node, Vector3(0.32, 0.05, 0.05), jaw.position + Vector3(0, 0.1, -0.27), gum)
	for i in 6:
		var x := -0.125 + i * 0.05
		BreachScene._box(node, Vector3(0.04, 0.06, 0.03), jaw.position + Vector3(x, 0.06, -0.28), tooth)
		BreachScene._box(jaw, Vector3(0.04, 0.05, 0.03), Vector3(x, 0.05, -0.28), tooth)


## The cockpit seen from the pilot's seat is bigger than the real cockpit block (its screens
## are a 3.6 m wide dome; the block's opening is ~1.6 m), so the BETA in the hole is drawn
## this much bigger to stand at its true size against it: too big to get in.
const COCKPIT_K := 2.2
## The Tank-class in the hole: its mouth this far out (cockpit space, the front screen's plane at
## z -1.6), right of centre and turned a little, its right shoulder brought round to the hole's
## left so that arm can reach in. Back far enough that its lips, at COCKPIT_K, stay behind the
## frame and the sill as it looms, breathes and bites.
const T_MOUTH := Vector3(0.42, 0.0, -2.5)
const T_YAW := 0.2
const T_ARM_SIDE := 1.0  # its right arm (the rest pose's +x): the one that reaches in
const T_UPPER_L := 2.5  # m, shoulder to elbow (its own, at COCKPIT_K: ~2.2 x its 1.1)
const T_FORE_L := 2.6  # m, elbow to wrist
const T_UPPER_K := 1.5  # the flayed arm's thickness, upper and fore (BetaMeshes.tank_reach's forearm)
const T_FORE_K := 0.85
const T_HAND_K := 1.0  # the hand (~1.1 m wrist to claw tips: twice a man's, against the pilot's own)


## The arm that comes in through the hole: Tank-class, a thick red arm and a red human hand;
## Soldier-class, a long pale arm and a pale three-fingered hand. Shoulder-to-hand along -Z.
func _build_reach() -> void:
	var tank := kind == "tank"
	if tank and BetaMeshes.tank_v2_on() and ResourceLoader.exists(BetaMeshes.TANK2_HAND + "palm_mesh.res"):
		_build_reach_v2()
		return
	var skin := BreachScene._mat(Color(0.72, 0.17, 0.13) if tank else Color(0.86, 0.82, 0.88))
	var dark := BreachScene._mat(Color(0.45, 0.08, 0.07) if tank else Color(0.62, 0.56, 0.68))
	var th := 0.28 if tank else 0.16
	_reach = Node3D.new()
	_torn.add_child(_reach)
	BreachScene._box(_reach, Vector3(th, th * 0.85, 1.0), Vector3(0, 0, -0.5), skin)
	BreachScene._box(_reach, Vector3(th * 0.7, th * 0.5, 0.8), Vector3(0, th * 0.3, -0.55), dark)  # (muscle / tendon)
	_hand = Node3D.new()
	_torn.add_child(_hand)
	BreachScene._box(_hand, Vector3(0.42 if tank else 0.3, 0.13, 0.4), Vector3(0, 0, -0.15), skin)  # palm
	var n := 4 if tank else 3
	for f in n:
		var x := (float(f) - (n - 1) * 0.5) * (0.1 if tank else 0.11)
		var fing := Node3D.new()
		fing.position = Vector3(x, 0, -0.33)
		_hand.add_child(fing)
		BreachScene._box(fing, Vector3(0.075, 0.075, 0.34 if tank else 0.42), Vector3(0, 0, -0.17), skin)
		BreachScene._box(fing, Vector3(0.08, 0.08, 0.06), Vector3(0, 0, -0.34 if tank else -0.42), dark)  # (knuckle / claw)
	if tank:
		var thumb := Node3D.new()
		thumb.position = Vector3(-0.22, 0, -0.1)
		thumb.rotation.y = 0.9
		_hand.add_child(thumb)
		BreachScene._box(thumb, Vector3(0.085, 0.085, 0.26), Vector3(0, 0, -0.13), skin)
	_reach.visible = false
	_hand.visible = false


## The v2 Tank-class's own right arm (BetaMeshes.tank_reach), reaching in from its shoulder: the
## flayed upper arm (the forearm's mesh again, thicker) to an elbow out past the hole's left edge,
## the forearm in through the hole from the left, the hand, each long clawed finger on its own knuckle (they
## curl in toward the palm and splay open). The puppet's own right arm is folded away (the swarm
## shader's arm_hide) so there's only the one.
func _build_reach_v2() -> void:
	var parts := BetaMeshes.tank_reach(T_HAND_K)
	_reach = parts[0]
	_hand = parts[1]
	_upper = BetaMeshes.reach_copy(parts[0])
	for n in [_upper, _reach]:
		var fa: Node3D = (n as Node3D).get_child(0)
		var k: float = T_UPPER_K if n == _upper else T_FORE_K
		fa.scale = Vector3(k, k, 1.0)
	_torn.add_child(_upper)
	_torn.add_child(_reach)
	_torn.add_child(_hand)
	_upper.visible = false
	_reach.visible = false
	_hand.visible = false
	var fm: Mesh = ((_reach as Node3D).get_child(0) as MeshInstance3D).mesh
	_fore_end = clampf(-fm.get_aabb().position.z, 0.5, 1.0)  # (the cut-out stops short of z -1: its wrist is the palm's)
	var mi: MeshInstance3D = (_in_pup["node"] as Node3D).get_child(0)
	(mi.material_override as ShaderMaterial).set_shader_parameter("arm_hide", T_ARM_SIDE)


## The arm from `sh` to the hand at `at` (cockpit space), fingers curled by `curl` (0 open .. 1 a fist).
func _place_reach(sh: Vector3, at: Vector3, curl: float) -> void:
	var d := at - sh
	if d.length() < 0.1:
		return
	var b := Basis.looking_at(d.normalized(), Vector3.UP)
	_reach.transform = Transform3D(b, sh)
	_reach.scale = Vector3(1, 1, d.length())
	_hand.transform = Transform3D(b * Basis(Vector3.RIGHT, 0.75) * Basis(Vector3.BACK, 0.4), at)  # (palm toward you, fingers up and out)
	for f in _hand.get_children():
		if f is Node3D and not (f is MeshInstance3D):
			(f as Node3D).rotation.x = -1.3 * curl
	_reach.visible = true
	_hand.visible = true


## In through the hole, from the breach to the end:
##   it looms up into the opening, too big to get in, the mouth filling it (0 - 0.9 s);
##   one arm reaches in, groping for the pilot, and grabs (by bite_at - 0.4);
##   the bite: the pilot's scream (BreachScene), dragged forward out of the seat toward the mouth,
##   then the last YANK_T s torn up into it, rolling, the teeth at the lens; then black.
func _inside(dt: float) -> void:
	if _in_pup.is_empty() or not is_instance_valid(_torn):
		return
	var lr = m.last_resort
	var t := _breach_t
	var left: float = lr._death_t
	var dur: float = t + left if left >= 0.0 else t + 0.1
	var bite_at := maxf(dur - BreachScene.BITE_T, dur * 0.5)
	var grab_at := maxf(bite_at - 0.4, 1.4)
	var cam: Camera3D = m.cockpit.pilot_cam
	var eye := cam.position
	if _flood and not _yanking:
		_flood.light_energy = 4.0 + 2.0 * maxf(0.0, 1.0 - t * 3.0)
		_flood.position = Vector3(0.3, 0.9, -0.9)  # (on the teeth, from our side of the hole)
	# The head (mouth) in the hole: true size against the cockpit, looming in, breathing, working.
	var node: Node3D = _in_pup["node"]
	var jaw: Node3D = _in_pup["jaw"]
	var tank := kind == "tank"
	var loom := clampf(t / 0.9, 0.0, 1.0)
	loom = loom * loom * (3.0 - 2.0 * loom)
	var mouth := T_MOUTH if tank else Vector3(0.0, 0.3, -1.95)
	# (breathing, working at the hole: never forward of where it's put, the lips stay outside)
	mouth += Vector3(0.0, 0.7, -1.6) * (1.0 - loom) + Vector3(sin(t * 1.7) * 0.08, sin(t * 2.3) * 0.06, 0.06 * sin(t * 3.1) - 0.06 if tank else 0.12 * sin(t * 3.1))
	var lean := 0.12 if tank else -0.45  # (the Soldier bows its head into the hole)
	var r := Basis(Vector3.UP, PI + (T_YAW if tank else 0.0)) * Basis(Vector3.RIGHT, lean + 0.05 * sin(t * 4.0))
	r = r.scaled(Vector3.ONE * COCKPIT_K)
	node.transform = Transform3D(r, mouth - r * jaw.position)
	jaw.rotation.x = 0.35 + 0.35 * (0.5 + 0.5 * sin(t * 7.0))
	if _upper != null:  # (the v2 Tank-class: its own arm, from its shoulder)
		if _bite_seen or t >= bite_at + 0.1:
			if not _bite_seen:
				_bite_seen = true
				_bite_t = t
			_drag(t, _bite_t, left)
		elif randf() < dt * 3.0:
			m.cockpit.jolt(0.25)
		_tank_arm(t, dt, grab_at, cam, node)
		return
	# The arm.
	# (it comes in over the hole's lower edge, under the mouth: the shoulder's out there with the
	# rest of it, too big to follow)
	var sh := Vector3(-1.1 if tank else 1.05, -0.75, -2.0) + Vector3(0.1 * sin(t * 2.0), 0.08 * sin(t * 3.0), 0.0)
	var hand := sh + Vector3(0.0, -0.4, 0.8)  # (gathered up at the hole's edge)
	var curl := 0.2
	if t >= 0.9 and t < grab_at:
		var k := clampf((t - 0.9) / maxf(grab_at - 0.9, 0.1), 0.0, 1.0)
		var grope := Vector3(0.55 * sin(t * 3.3), 0.25 * sin(t * 4.7), 0.15 * sin(t * 2.1))
		hand = Vector3(-0.3, -0.35, -1.75).lerp(eye + Vector3(0.12, -0.3, -1.0), k) + grope * (1.0 - k * 0.6)
		curl = 0.15 + 0.35 * (0.5 + 0.5 * sin(t * 6.0))
		if randf() < dt * 2.0:
			m.cockpit.jolt(0.3)
	elif t >= grab_at:
		if not _grabbed:
			_grabbed = true
			m.cockpit.jolt(1.4)
			m.audio.thump(0.8)
			m.last_resort.hull_sound("metal_chomp", 2.0)
			BreachScene.blog("VISUAL grab (the hand has you)")
			if m.shots_dir != "":
				LogBatch.out("HATCH CAM: it has you at %.2f s" % m.mission_t)
		hand = cam.transform * Vector3(0.15, -0.32, -0.95)  # (fist in the harness, right under your chin)
		curl = 1.0
	if _bite_seen or t >= bite_at + 0.1:  # (keyed to the bite scream going out, not a clock of its own)
		if not _bite_seen:
			_bite_seen = true
			_bite_t = t
		_drag(t, _bite_t, left)
		hand = cam.transform * Vector3(0.15, -0.32, -0.95)
	elif randf() < dt * 3.0:
		m.cockpit.jolt(0.25)
	_place_reach(sh, hand, curl)


## The v2 Tank-class's right arm, from its own shoulder (where the puppet's is folded away):
##   looming up (0 - 0.9 s): the hand hooked over the hole's torn left edge, gripping;
##   then it lets go and comes in through the hole, palm toward you, the long fingers splayed and
##   clawing, groping closer; a lunge (the last GRAB_LUNGE s) and the grab: the fist closed in your
##   harness, under your chin (clear of your own arms on the sticks), and it stays there as you're
##   dragged to the mouth (cam space). The elbow bows out past the hole's left edge, behind the frame.
const GRAB_LUNGE := 0.3


func _tank_arm(t: float, dt: float, grab_at: float, cam: Camera3D, node: Node3D) -> void:
	var eye := cam.position
	var loom := clampf(t / 0.9, 0.0, 1.0)
	var sh: Vector3 = node.transform * Vector3(T_ARM_SIDE * BetaMeshes.TANK2_SHOULDER.x, BetaMeshes.TANK2_SHOULDER.y, BetaMeshes.TANK2_SHOULDER.z)
	# On the rim: the wrist out past the hole's left edge, the fingers hooked over it toward you.
	var rim := Vector3(-1.5, 0.25, -2.05) + Vector3(0.0, 0.5, -1.0) * (1.0 - loom) + Vector3(0.03 * sin(t * 2.0), 0.03 * sin(t * 2.7), 0.0)
	var w := rim
	var f := Vector3(0.45, -0.25, 1.0)  # fingers (wrist to knuckles)
	var palm := Vector3(0.0, -1.0, 0.1)  # the way the palm faces
	var curl := 0.85
	var splay := 0.0
	var high := 0.0  # 0 the elbow out to the left (reaching in), 1 up (bearing down on you)
	# (the grab: the wrist out in front, the hand over and down onto you, its long fingers hooked
	# into your harness between your own hands on the sticks: you see its back, the knuckles)
	var grab_pt := cam.transform * Vector3(-0.2, -0.05, -1.2)
	var grab_f := cam.transform.basis * Vector3(0.2, -0.7, 0.65)
	var grab_p := cam.transform.basis * Vector3(0.0, -1.0, -0.3)
	if _grabbed or _yanking or t >= grab_at:
		if not _grabbed:
			_grabbed = true
			m.cockpit.jolt(1.4)
			m.audio.thump(0.8)
			m.last_resort.hull_sound("metal_chomp", 2.0)
			BreachScene.blog("VISUAL grab (the hand has you)")
			if m.shots_dir != "":
				LogBatch.out("HATCH CAM: it has you at %.2f s" % m.mission_t)
		w = grab_pt
		f = grab_f
		palm = grab_p
		curl = 1.0 if not _yanking else 1.0 - 0.08 * (0.5 + 0.5 * sin(t * 13.0))  # (squeezing)
		high = 1.0
	elif t >= 0.9:
		var lunge_at := grab_at - GRAB_LUNGE
		var k := clampf((t - 0.9) / maxf(lunge_at - 0.9, 0.1), 0.0, 1.0)
		var ks := k * k * (3.0 - 2.0 * k)
		var near := eye + Vector3(-0.35, -0.05, -1.4)
		var grope := Vector3(0.3 * sin(t * 3.3), 0.16 * sin(t * 4.7), 0.12 * sin(t * 2.1)) * (0.35 + 0.65 * ks)
		w = rim.lerp(near, ks) + grope
		f = Vector3(0.45, -0.25, 1.0).lerp(Vector3(0.35, 0.75, 0.4), minf(ks * 2.0, 1.0))  # (up and at you: the claws come first)
		palm = Vector3(0.0, -1.0, 0.1).lerp(Vector3(0.2, -0.4, 1.0), minf(ks * 2.0, 1.0))
		curl = lerpf(0.85, 0.5 + 0.35 * (0.5 + 0.5 * sin(t * 5.5)), minf(ks * 2.5, 1.0))  # (letting go of the rim; then clawing at the air)
		splay = minf(ks * 2.0, 1.0) * (1.4 - curl)
		if t >= lunge_at:  # the lunge: at you, the fingers closing
			var kl := clampf((t - lunge_at) / GRAB_LUNGE, 0.0, 1.0)
			kl = kl * kl
			w = w.lerp(grab_pt, kl)
			f = f.lerp(grab_f, kl)
			palm = palm.lerp(grab_p, kl)
			curl = lerpf(0.1, 1.0, kl)
			splay *= 1.0 - kl
			high = kl
		if randf() < dt * 2.0:
			m.cockpit.jolt(0.3)
	_place_arm(sh, w, f, palm, curl, splay, high)


## Shoulder `sh` to the wrist at `w` (cockpit space), two bones, the elbow bowed out to the left
## (`high` 1: up and over the top); the hand's fingers along `f`, its palm facing `palm`, curled `curl` (0 straight .. 1 a
## claw closed on its palm), splayed `splay` (0..1).
func _place_arm(sh: Vector3, w: Vector3, f: Vector3, palm: Vector3, curl: float, splay: float, high: float) -> void:
	var d := w - sh
	var reach := d.length()
	if reach < 0.1:
		return
	var dn := d / reach
	var L := clampf(reach, 0.2, T_UPPER_L + T_FORE_L - 0.01)
	if reach > L:  # (out of reach: the shoulder pushes in after it)
		sh += dn * (reach - L)
	var x := (T_UPPER_L * T_UPPER_L - T_FORE_L * T_FORE_L + L * L) / (2.0 * L)
	var h := sqrt(maxf(T_UPPER_L * T_UPPER_L - x * x, 0.0))
	var pole := Vector3(-1.0, 0.1, -0.4).lerp(Vector3(-0.9, 0.8, -0.4), high)
	pole = (pole - dn * pole.dot(dn)).normalized()
	var e := sh + dn * x + pole * h
	e.z = minf(e.z, -1.8)  # (outside, behind the frame: never in the cockpit over the side screens)
	var fn := f.normalized()
	var pn := (palm - fn * palm.dot(fn)).normalized()
	for seg in [[_upper, sh, e], [_reach, e, w + (w - e).normalized() * 0.12]]:  # (the forearm on into the palm: no open end at the wrist)
		var a: Vector3 = seg[1]
		var b: Vector3 = seg[2]
		var nd: Node3D = seg[0]
		var sd := b - a
		var up := pn if absf(sd.normalized().dot(pn)) < 0.95 else Vector3.UP
		nd.transform = Transform3D(Basis.looking_at(sd.normalized(), up), a)
		nd.scale = Vector3(1, 1, sd.length() / _fore_end)
		nd.visible = true
	# The hand: -Z its fingers, +Y its palm (the cut-out's fingers close that way).
	var zb := -fn
	var yb := pn
	_hand.transform = Transform3D(Basis(yb.cross(zb), yb, zb), w)
	var i := 0
	for c in _hand.get_children():
		if c is Node3D and not (c is MeshInstance3D):
			(c as Node3D).rotation = Vector3(lerpf(-0.8, 0.55, curl), (float(i) - 1.5) * 0.16 * splay, 0.0)
			i += 1
	_hand.visible = true


## Dragged out of the seat toward the mouth (the bite scream on the open mic), slowly at first,
## then the last YANK_T s torn up into it: rolling, shaking, the teeth rushing at the lens.
func _drag(t: float, bite_at: float, left: float) -> void:
	var cam: Camera3D = m.cockpit.pilot_cam  # (cockpit space: the torn hull and the BETA are in it too)
	var jaw: Node3D = _in_pup["jaw"]
	if not _yanking:
		_yanking = true
		_yank_from = cam.transform
		_maw0 = (_in_pup["node"] as Node3D).transform * jaw.position
		m.cockpit.jolt(1.6)
		BreachScene.blog("VISUAL drag starts (torn out of the seat toward the mouth)")
		if m.shots_dir != "":
			LogBatch.out("HATCH CAM: dragged toward its mouth at %.2f s" % m.mission_t)
	var e := 0.0
	if left > YANK_T:
		var span := maxf(left + (t - bite_at) - YANK_T, 0.01)  # the slow part's length
		var k0 := clampf((t - bite_at) / span, 0.0, 1.0)
		e = 0.22 * k0 * k0
	else:
		var k := clampf(1.0 - maxf(left, 0.0) / YANK_T, 0.0, 1.0)
		if not _final:
			_final = true
			m.cockpit.jolt(2.0)
			m.audio.thump(1.0)
			BreachScene.blog("VISUAL yank (into the mouth, %.2f s)" % YANK_T)
			if m.shots_dir != "":
				LogBatch.out("HATCH CAM: wrenched into its mouth at %.2f s" % m.mission_t)
		e = 0.22 + 0.78 * k * k
	jaw.rotation.x = 0.8  # gaping
	if _flood:  # (daylight on the teeth as they come at the lens)
		_flood.position = _maw0 + Vector3(0.2, 0.7, 1.2)
		_flood.light_energy = 5.0
	var from := _yank_from.origin
	var to := _maw0 + (from - _maw0).normalized() * 0.25  # (inside the teeth)
	# (the pilot squirming in its grip: slow irregular bursts, PilotFigure's squirm, not a buzz)
	var sq := PilotFigure.squirm_effort(t, 41.0, 1.0 - 0.4 * e)
	var shake := Vector3(PilotFigure.noise1(t * 2.4 + 3.0), PilotFigure.noise1(t * 2.1 + 7.0), 0) * (0.015 + 0.035 * e) * (0.4 + 0.6 * sq)
	var at := from.lerp(to, e) + shake
	var b := Basis.looking_at((_maw0 - from).normalized(), Vector3.UP) * Basis(Vector3.BACK, 0.65 * e * e + 0.06 * sq * PilotFigure.noise1(t * 1.7 + 11.0) * e)
	cam.transform = Transform3D(_yank_from.basis.slerp(b.orthonormalized(), clampf(e * 3.0, 0.0, 1.0)), at)
