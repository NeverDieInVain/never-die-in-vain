class_name FlightReplay
extends Control
## The FLIGHT RECORDER's playback (scripts/flight_recorder.gd): one pilot's last moments, rebuilt
## from their Clip in a world of its own (a SubViewport with own_world_3d, alive only while shown):
## their own machine (MechModel, their livery, number and style; their pilot figure, meme head and
## all, if they died out of it, and the pod), the BETA as the swarm draws them (its own meshes and
## shader, one MultiMesh per kind: grounded, walking, leaping by the shader as in the mission), the
## wingmates who were near, the Fort-class that stood near (FortClass.Puppet: its own mesh, shader and pose, its severed
## legs, its slump, its death, the stinger's cord when it's out), the ground (the world's own terrain rings and material), its sky and
## sun, the beams and explosions. A self-destruct (theirs or a wingmate's: the recorder's EV_SD
## event) goes up as it did in the mission: the fireball, the shockwave, the smoke, the machine
## torn apart (TsfDebris, the same pieces thrown the same way: seeded from the blast) and the
## Tank-class on its hull flung off dead; the BETA that died round them (the samples' F_DEAD)
## lie dead where they fell, the ones a blast took blown off their feet (bodies, gibs) first.
## The camera chases and orbits the pilot, framing the killer, and
## the last second runs slow. Over it: FLIGHT RECORDER - <callsign>, the countdown to the death,
## the cause, the mission time, and their radio as subtitles (their voice too, at the debrief).
##
## In the mission it's a picture-in-picture inset (left of centre, the HUD's child: it hides with
## it); the fight goes on, nothing pauses. At the debrief it's full size over the table. It builds
## over a few frames (the models are the dear part), then plays; `finished` when it's done (or
## skipped: L, a click, Space or Esc at full size).

signal finished

const PIP_RES := Vector2i(400, 300)
const FULL_RES := Vector2i(854, 480)
const PIP_WINDOW := 8.0  # in the mission: the last seconds before the death
const SLOW := 0.3  # the last moment's speed
const SLOW_LEAD := 1.0  # s before the death the slow-down starts
const SLOW_AFTER := 0.35  # ...and after it
const HOLD := 1.6  # s on the end
const SUB_T := 3.6  # s a radio line stays up

var m  # main.gd
var c: FlightRecorder.Clip
var full := false
var voice := false
var shots_dir := ""
var shots_saved := 0
var frames_drawn := 0
var beta_drawn := 0
var build_ms_max := 0.0  # (tests, --prof) the dearest build step
var apply_us := 0  # (tests) the clip's frames' CPU, summed
var framed := ""  # (tests) what the camera framed ("pilot and killer" once it has)

var vp: SubViewport
var cam: Camera3D
var world: Node3D
var model: MechModel
var fig: Node3D
var pod: Node3D
var others := {}  # slot -> MechModel
var _other_slots: Array = []
var _ocur := {}  # slot -> its frame cursor
var _mm: Array = []  # a MultiMesh per Swarm kind index
var _swings: Array = []  # [MeshInstance3D, its ShaderMaterial]: the Grappler-class mid-attack (Swarm.swing_pose)
var swings_shown := 0  # (tests) frames a swinging Grappler was drawn in
var _forts: Array = []  # FortClass.Puppet: as many as the clip has at once
var forts_shown := 0  # (tests) the most drawn at once
var fort_cord_frames := 0
var fort_sev_frames := 0
var fort_dead_frames := 0
var _beam: MeshInstance3D
var _beam_left := 0.0
var _booms: Array = []  # [MeshInstance3D, age, size, kind (0 fire, 1 smoke, 2 shockwave)]
var _boom_mat: StandardMaterial3D
var debris: TsfDebris  # the machines torn apart, the clingers and the blasted BETA flung
var _sds: Array = []  # the self-destructs gone off so far: [at (world), radius, mission t, slot]
var _dead_done := {}  # BETA id -> true: dead and dealt with (flung: never drawn again)
## THE POD'S RING (the Developer 2026-11-20: "tank class clustering on each other again during breaching pod"): a Tank-class
## latched onto a landed pod was recorded where it grabbed, the pod's middle, so every one of them was drawn on the same spot,
## a blob. Each takes a place on rings round the pod instead (first come first placed, kept), facing it: POD_RING_N to the first
## ring Swarm.T_SEP out, twice as many on each next one.
var _ring := {}  # BETA id -> its place on the pod's rings
const POD_RING_N := 6
var _pull := 1.0  # the camera's distance, x (a self-destruct pulls it back)
var _pull_to := 1.0
var blasts_shown := 0  # (tests)
var blasted_shown := 0
var _tex: TextureRect
var _over: Control
var _mat: ShaderMaterial
var _terrain: Array = []  # [MeshInstance3D, spacing]
var _solids: Array = []  # [MeshInstance3D, world centre]: the buildings and trees round an impact death (Clip.solids)
var _impact_dir := Vector3.ZERO  # flown into something: the way it was going at the death (the camera frames the wall)
var _stage := 0
var clock := 0.0
var t_start := 0.0
var t_end := 0.0
var _prev := 0.0
var _hold := -1.0
var _cam := Vector3.INF
var _side := 1.0
var _orbit := 0.0
var _hp := -1.0
var _latched := -1
var _wrecked := false
var _fire_t := 0.0
var _sub := ""
var _sub_until := -1.0
var _audio: AudioStreamPlayer
var _fi := 0
var _slow := false
var _slow_from := 0.0  # (open: the slow last moment's start)
var _wall := 0.0
var _shot_t := 0.0
var _boom_at_death := false
var _done := false
var _figure_dead := false
## A pod breach (the Developer 2026-11-19: "line the pilot, monsters hands etc to mouth the pilot floats too high and the hands
## dont hold them"): the killer drawn as the live drag-out's puppet (BreachScene.make_beta: the Tank-class in the swarm rig's
## cling mode, its own gripping hands and jaw), posed by the drag-out's own pose (BreachScene.drag_pose) on the pod from the
## eating death's lead to the death, the pilot in its hands and fed into its mouth; its swarm instance not drawn meanwhile.
var _pup: Dictionary = {}
var _pup_mat: ShaderMaterial
var _pup_yaw := INF  # the pod's heading for the drag-out (its front to the killer), fixed at the start
var _drag_look := Vector3.INF  # (render) the pilot in its hands: the eating close-up looks here, from the side
var _drag_side := Vector3.ZERO
## An eating death (EATEN ALIVE, DEVOURED, BREACHED, POD BREACHED: the Developer 2026-11-05, BEACHHEAD note
## 20261105_161359, "kill cam can it zoom in during eating deaths"): from EAT_LEAD s before the death (or the fatal
## moment, when that's known and near) the camera closes in on the pilot (EAT_CLOSE_FOOT m on foot / in the pod,
## EAT_CLOSE_MECH m on the machine's hatch) and the lens narrows by EAT_FOV; on foot the figure struggles in its grip
## (PilotFigure's "squirm") until it goes limp at the death.
const EAT_LEAD := 2.5
const EAT_IN := 1.2  # s the move in takes
const EAT_CLOSE_FOOT := 5.0
const EAT_CLOSE_MECH := 17.0
const EAT_FOV := 0.22
const EAT_DRAG_SIDE := 7.0  # m: the pod drag-out's close-up, out to its side
const AT_PILOT_R := 8.0  # m: BETA this close to the pilot out of the machine face them
var _eat := false
var _eat_from := INF
var eat_close_frames := 0  # (tests) frames drawn fully in on an eating death
var _fov0 := 48.0
var _dim: ColorRect
var _killer_last := Vector3.INF
var _killer_t := -100.0


## A death by being eaten (the clip's cause): the camera closes in on it (_eat).
static func is_eating(cause: String) -> bool:
	return cause.contains("EATEN") or cause.contains("DEVOURED") or cause.contains("BREACHED")


## The replay's own picture (its SubViewport settings: no MSAA, no FXAA, no shadow atlas), set up
## the same way for open() and for warm().
static func _setup_vp(v: SubViewport, size: Vector2i) -> void:
	v.own_world_3d = true
	v.size = size
	v.msaa_3d = Viewport.MSAA_DISABLED
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	v.positional_shadow_atlas_size = 0
	v.use_occlusion_culling = false
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Shader warm-up for the replay's picture (main.gd, the mission's first frames): its viewport
## has its own framebuffer format (no MSAA, whatever the world view uses), so every material it
## shows (the machines, the BETA, the terrain, the beams) needs pipelines of its own, built on
## the first clip mid-fight (a 50-80 ms stall). A small hidden copy of that viewport draws
## everything the world view does (Warmup) for a few frames, then goes. (128 px, not smaller: it
## draws with the mission's Environment, and at 16 px its glow mip chain and half/quarter-res
## effect buffers couldn't be made: ~375 renderer errors per mission load, 2026-11-22.)
static func warm(parent: Node, roots: Array, extra: Array, env: Environment) -> void:
	var v := SubViewport.new()
	_setup_vp(v, Vector2i(128, 128))
	parent.add_child(v)
	if env != null:
		var we := WorldEnvironment.new()
		we.environment = env
		v.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = false
	v.add_child(sun)
	var c := Camera3D.new()
	c.near = 0.5
	v.add_child(c)
	c.current = true
	var w := Warmup.start(c, roots, extra + FortClass.warm_items())  # (the Fort-class: swept off `roots` if one's up; one raised later: its own)
	w.tree_exited.connect(v.queue_free)


func open(main, clip: FlightRecorder.Clip, p_full: bool, p_voice: bool) -> void:
	m = main
	c = clip
	full = p_full
	voice = p_voice
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP if full else Control.MOUSE_FILTER_IGNORE
	t_end = c.t_of(c.n - 1)
	t_start = maxf(c.t_of(0), c.death_t - (FlightRecorder.KEEP_S if full else PIP_WINDOW))
	if c.fatal_t >= 0.0:  # (the death began before the KIA: the laser's burn, the claw, the dive in; the window holds its lead-up)
		t_start = maxf(c.t_of(0), minf(t_start, c.fatal_t - 5.0))
	# The slow last moment: from the fatal moment when that's close to the death (a beam, a blow), else SLOW_LEAD before it.
	_slow_from = c.death_t - SLOW_LEAD
	if c.fatal_t >= 0.0 and c.death_t - c.fatal_t <= 1.8:
		_slow_from = minf(_slow_from, c.fatal_t - 0.3)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--recorder-lead="):  # (a capture: only the last seconds before the death)
			t_start = maxf(c.t_of(0), c.death_t - float(a.substr(16)))
	clock = t_start
	_prev = t_start
	_orbit = randf_range(-0.4, 0.4)
	# The viewport and its world: sky, sun, ground, camera (the models come in the next frames).
	vp = SubViewport.new()
	_setup_vp(vp, FULL_RES if full else PIP_RES)
	add_child(vp)
	world = Node3D.new()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.add_child(world)
	if m.get("env") != null:
		var we := WorldEnvironment.new()
		we.environment = m.env
		world.add_child(we)
	var sun := DirectionalLight3D.new()
	if m.get("sun") != null and is_instance_valid(m.sun):
		sun.light_color = m.sun.light_color
		sun.light_energy = m.sun.light_energy
		sun.global_transform = m.sun.global_transform
	else:
		sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.shadow_enabled = false
	world.add_child(sun)
	var tv = m.get("terrain_view")
	if tv != null:
		for k in tv.rings.size():
			var r: MeshInstance3D = tv.rings[k]
			var mi := MeshInstance3D.new()
			mi.mesh = r.mesh
			mi.material_override = r.material_override
			mi.custom_aabb = r.custom_aabb
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(mi)
			_terrain.append([mi, float(tv.spacing[k])])
	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 4000.0
	cam.fov = 48.0 if full else 44.0
	_fov0 = cam.fov
	_eat = is_eating(c.cause)
	if _eat:
		_eat_from = c.fatal_t if c.fatal_t >= 0.0 and c.death_t - c.fatal_t <= 8.0 else c.death_t - EAT_LEAD
	world.add_child(cam)
	cam.current = true
	# On screen: the picture (a recorder's look: grain, lines) and the words over it; full size,
	# over a dimmed screen.
	if full:
		_dim = ColorRect.new()
		_dim.color = Color(0, 0, 0, 0.72)
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_dim)
	_tex = TextureRect.new()
	_tex.texture = vp.get_texture()
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader()
	_tex.material = _mat
	add_child(_tex)
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	if voice:
		_audio = AudioStreamPlayer.new()
		_audio.bus = "Radio" if AudioServer.get_bus_index("Radio") >= 0 else Game.voice_bus()  # (VOICE ACTING: Radio is under it)
		add_child(_audio)
	_place()
	if Game.automated():
		LogBatch.out("FLIGHT REPLAY %s: %s, %.1f s from %.1f, %s" % [c.label, c.cause, t_end - t_start, t_start, "full size" if full else "inset"])


## Built over a few frames: the pilot's machine, then the BETA and the effects, then each wingmate.
func _build_step() -> void:
	match _stage:
		0:
			model = MechModel.new(Color.WHITE, Color.WHITE, false, c.livery, c.number, c.style)
			model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			world.add_child(model)
		1:
			var sw = Game.swarm
			for kn in Swarm.KIND_I:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				if sw != null and sw._near_mesh.has(kn):
					mm.mesh = sw._near_mesh[kn]
				else:
					mm.mesh = BoxMesh.new()
				mm.instance_count = FlightRecorder.NB
				mm.visible_instance_count = 0
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				if sw != null and sw._mats.has(kn):
					mi.material_override = sw._mats[kn]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.custom_aabb = AABB(Vector3(-20000, -2000, -20000), Vector3(40000, 6000, 40000))  # (the shader grounds them)
				world.add_child(mi)
				_mm.append(mm)
			if sw != null and sw._swing_mesh != null and sw._mats.has("grappler"):
				# (the Grappler-class mid-swipe / slam: the swarm's own swing mesh, posed as the game poses it)
				for gi in FlightRecorder.NB_BIG:
					var gm := (sw._mats["grappler"] as ShaderMaterial).duplicate() as ShaderMaterial
					gm.set_shader_parameter("gait_on", 0.0)
					gm.set_shader_parameter("claw_lost", 0.0)
					var gmi := MeshInstance3D.new()
					gmi.mesh = sw._swing_mesh
					gmi.material_override = gm
					gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					gmi.visible = false
					gmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
					world.add_child(gmi)
					_swings.append([gmi, gm])
			_beam = MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.9
			cyl.bottom_radius = 0.9
			cyl.height = 1.0
			cyl.radial_segments = 8
			_beam.mesh = cyl
			var bm := StandardMaterial3D.new()
			bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bm.albedo_color = Color(1.0, 0.85, 0.95)
			bm.disable_fog = true
			_beam.material_override = bm
			_beam.visible = false
			world.add_child(_beam)
			_boom_mat = StandardMaterial3D.new()
			_boom_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_boom_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_boom_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
			_boom_mat.disable_fog = true
			var ring := TorusMesh.new()  # (the shockwave: a ring of dust and fire racing out over the ground)
			ring.inner_radius = 0.86
			ring.outer_radius = 1.0
			ring.rings = 32
			ring.ring_segments = 4
			for i in 7:
				var b := MeshInstance3D.new()
				var kind := 0 if i < 4 else (1 if i < 6 else 2)
				if kind == 2:
					b.mesh = ring
				else:
					var sm := SphereMesh.new()
					sm.radial_segments = 12
					sm.rings = 6
					b.mesh = sm
				b.material_override = _boom_mat.duplicate()
				b.visible = false
				b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				world.add_child(b)
				_booms.append([b, 99.0, 1.0, kind])
			debris = TsfDebris.new()
			debris.follow_origin = true
			debris.manual = true  # (the replay's clock: slow at the end, held at the end)
			debris.trails = false
			debris.pool_scale = 0.5
			world.add_child(debris)
			var out := false
			for i in c.n:
				if int(c.f[i * FlightRecorder.FS + FlightRecorder.P_PHASE]) > 0:
					out = true
			if out:
				pod = LastResort.pod_node()
				pod.visible = false
				world.add_child(pod)
				fig = Set4Figure.make(c.look)  # (the newer model where the look has one (the Developer 2026-11-19: "use the newer model"), else PilotFigure)
				fig.scale = Vector3.ONE * 1.3  # (a little bigger than life: it has to read from the chase)
				fig.visible = false
				world.add_child(fig)
				var kk := String(Swarm.KIND_I.find_key(c.killer_kind)) if c.killer_kind >= 0 else ""
				if c.cause.contains("POD") and is_eating(c.cause) and kk in ["tank", "warrior"]:
					_pup = BreachScene.make_beta("tank" if kk == "tank" else "soldier", true)
					(_pup["node"] as Node3D).visible = false
					world.add_child(_pup["node"])
					if kk == "tank":
						_pup_mat = ((_pup["node"] as Node3D).get_child(0) as MeshInstance3D).material_override
			for sl in c.others:
				_other_slots.append(sl)
			_build_solids()
		_:
			var k: int = _stage - 2
			if k < _other_slots.size():
				var sl: int = _other_slots[k]
				var o: Dictionary = c.others[sl]
				var om := MechModel.new(Color.WHITE, Color.WHITE, false, o["livery"], int(o["number"]), String(o["style"]))
				om.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				om.visible = false
				world.add_child(om)
				others[sl] = om
				_ocur[sl] = 0
			else:
				_build_forts()
	_stage += 1


## The Fort-class the clip has (the most in a frame): copies of a live one's mesh and material (all of them are the
## one VAT pack, FortClass.all on every machine). None in the clip: nothing made.
func _build_forts() -> void:
	var most := 0
	for i in c.n:
		most = maxi(most, int(c.f[i * FlightRecorder.FS + FlightRecorder.FT_N]))
	if most == 0:
		return
	for fc: FortClass in FortClass.all:
		if not fc.vat.is_empty() and fc.body != null:
			for i in most:
				_forts.append(FortClass.Puppet.new(world, fc))
			return


## An impact death (FlightRecorder.is_impact: the Developer 2026-10-19, report #1, "I flew into a house"):
## what stood round it, as plain blocks (a building's walls and roof, a tree's trunk and crown), so the
## replay shows the machine hitting it instead of dying in mid-air; and the way it was flying, for the camera.
func _build_solids() -> void:
	if not c.impact:
		return
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color(0.58, 0.55, 0.5)
	wall.roughness = 1.0
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color(0.28, 0.3, 0.34)
	roof.roughness = 1.0
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.2, 0.32, 0.18)
	leaf.roughness = 1.0
	for e in c.solids:
		var box: AABB = e[0]
		var bld: bool = e[1]
		if bld:
			var body := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(box.size.x, box.size.y * 0.78, box.size.z)
			body.mesh = bm
			body.material_override = wall
			world.add_child(body)
			_solids.append([body, box.position + Vector3(box.size.x * 0.5, box.size.y * 0.39, box.size.z * 0.5)])
			var top := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(box.size.x * 1.05, box.size.y * 0.22, box.size.z * 1.05)
			top.mesh = pm
			top.material_override = roof
			world.add_child(top)
			_solids.append([top, box.position + Vector3(box.size.x * 0.5, box.size.y * 0.89, box.size.z * 0.5)])
		else:
			var tr := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = maxf(box.size.x, box.size.z) * 0.5
			cm.height = box.size.y
			cm.radial_segments = 6
			cm.rings = 1
			tr.mesh = cm
			tr.material_override = leaf
			world.add_child(tr)
			_solids.append([tr, box.get_center()])
	for nd in _solids:
		(nd[0] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the way it was going, from the frames just before the death
	var FS := FlightRecorder.FS
	var di := FlightRecorder._frame_at(c, c.death_t)
	var i0 := maxi(di - 1, 0)
	var v := Vector3(c.f[i0 * FS + FlightRecorder.P_VEL], 0.0, c.f[i0 * FS + FlightRecorder.P_VEL + 2])
	_impact_dir = v.normalized() if v.length() > 2.0 else Vector3.ZERO


func _built() -> bool:
	return _stage >= 3 + _other_slots.size()  # (the machine, the BETA and effects, each wingmate, the Fort-class)


func _process(dt: float) -> void:
	if c == null or _done:
		return
	_place()
	_wall += dt
	if not _built():
		var b0 := Time.get_ticks_usec()
		_build_step()
		build_ms_max = maxf(build_ms_max, (Time.get_ticks_usec() - b0) / 1000.0)
		_over.queue_redraw()
		return
	var on: bool = is_visible_in_tree()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_slow = clock >= _slow_from and clock <= c.death_t + SLOW_AFTER
	if _hold >= 0.0:
		_hold += dt
		if _hold >= HOLD:
			_done = true
			finished.emit()
			return
	else:
		clock += dt * (SLOW if _slow else 1.0)
		if clock >= t_end:
			clock = t_end
			_hold = 0.0
	var a0 := Time.get_ticks_usec()
	_apply(dt)
	apply_us += Time.get_ticks_usec() - a0
	_prev = clock
	_mat.set_shader_parameter("t", _wall)
	_mat.set_shader_parameter("lost", clampf((_hold - 0.4) / 0.8, 0.0, 0.85) if _hold >= 0.0 else 0.0)
	_over.queue_redraw()
	frames_drawn += 1
	if shots_dir != "":
		_shot(dt)


func _input(e: InputEvent) -> void:
	if not full or _done:
		return
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ESCAPE or e.keycode == KEY_SPACE):
		get_viewport().set_input_as_handled()
		_done = true
		finished.emit()


func _gui_input(e: InputEvent) -> void:
	if full and not _done and e is InputEventMouseButton and e.pressed:
		accept_event()
		_done = true
		finished.emit()


# --- one frame of the clip ---

func _frame_index() -> int:
	while _fi + 1 < c.n and c.t_of(_fi + 1) <= clock:
		_fi += 1
	return _fi


func _v(o: int) -> Vector3:
	return Vector3(c.f[o], c.f[o + 1], c.f[o + 2])


## An event's point (the clip's events, not its frames: reading the frames there put every beam
## and explosion of a replay somewhere near the world's origin, never where it went off).
func _e3(o: int) -> Vector3:
	return Vector3(c.events[o], c.events[o + 1], c.events[o + 2])


func _apply(dt: float) -> void:
	var i := _frame_index()
	var j := mini(i + 1, c.n - 1)
	var a := i * FlightRecorder.FS
	var b := j * FlightRecorder.FS
	var span := c.t_of(j) - c.t_of(i)
	var k := clampf((clock - c.t_of(i)) / span, 0.0, 1.0) if span > 0.0001 else 0.0
	var org: Vector3 = Game.origin
	# The machine.
	var mp := _v(a + FlightRecorder.P_POS).lerp(_v(b + FlightRecorder.P_POS), k)
	var qa := Quaternion(c.f[a + FlightRecorder.P_ROT], c.f[a + FlightRecorder.P_ROT + 1], c.f[a + FlightRecorder.P_ROT + 2], c.f[a + FlightRecorder.P_ROT + 3])
	var qb := Quaternion(c.f[b + FlightRecorder.P_ROT], c.f[b + FlightRecorder.P_ROT + 1], c.f[b + FlightRecorder.P_ROT + 2], c.f[b + FlightRecorder.P_ROT + 3])
	var q := qa.slerp(qb, k) if qa.is_normalized() and qb.is_normalized() else qa
	model.global_transform = Transform3D(Basis(q), mp - org)
	var fl := int(c.f[a + FlightRecorder.P_FLAGS])
	model.stance = lerpf(c.f[a + FlightRecorder.P_STANCE], c.f[b + FlightRecorder.P_STANCE], k)
	model.throttle = lerpf(c.f[a + FlightRecorder.P_THROTTLE], c.f[b + FlightRecorder.P_THROTTLE], k)
	model.haf = c.f[a + FlightRecorder.P_HAF]
	model.grounded = (fl & FlightRecorder.F_GROUND) != 0
	model.sliding = (fl & FlightRecorder.F_SLIDE) != 0  # (else a landing's slide was drawn as a very fast walk: the Developer 2026-12-22)
	model.down_lethal = (fl & FlightRecorder.F_LETHAL) != 0
	var fk := int(c.f[a + FlightRecorder.P_FALL])
	model.fall_kind = String(FlightRecorder.FALLS[fk]) if fk >= 0 and fk < FlightRecorder.FALLS.size() else "blow"
	model.fallen = (fl & FlightRecorder.F_FALLEN) != 0
	model.pintles_out = (fl & FlightRecorder.F_PINTLE) != 0
	model.broken = int(c.f[a + FlightRecorder.P_BROKEN])
	model.aim = Vector2(c.f[a + FlightRecorder.P_AIM], c.f[a + FlightRecorder.P_AIM + 1])
	model.thrust_dir = _v(a + FlightRecorder.P_THRUST)
	var phase := int(c.f[a + FlightRecorder.P_PHASE])
	if (fl & FlightRecorder.F_FIRE) != 0 or (int(c.f[b + FlightRecorder.P_FLAGS]) & FlightRecorder.F_FIRE) != 0 and k > 0.5:
		_fire_t -= dt * (SLOW if _slow else 1.0)
		if _fire_t <= 0.0 and phase == 0 and not _wrecked:
			_fire_t = 0.09
			model.fire_rifle(-1)
	var lat := int(c.f[a + FlightRecorder.P_LATCHED])
	if lat != _latched and not _wrecked:
		_latched = lat
		model.set_clingers(lat)
	var hp := c.f[a + FlightRecorder.P_HP]
	if _hp >= 0.0 and hp < _hp - 0.004 and not _wrecked:
		model.impact(clampf((_hp - hp) * 6.0, 0.35, 1.0), Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
	_hp = hp
	# The pilot out of it: the pod in the air, then on foot.
	var pp := _v(a + FlightRecorder.P_PILOT).lerp(_v(b + FlightRecorder.P_PILOT), k)
	if pod != null:
		pod.visible = phase >= 1
		if phase == 1:
			pod.global_position = pp - org
		fig.visible = phase == 2
		if phase == 1 and _eat and c.cause.contains("POD") and clock >= _eat_from:
			# (POD BREACHED: the pilot hauled out of the open pod into what has them: the replay drew only the pod, the
			# Developer 2026-11-19: "pod breach didnt have a being eaten person animation in recording")
			_drag(pp - org, org)
		if phase == 2:
			var pv := _v(b + FlightRecorder.P_PILOT) - _v(a + FlightRecorder.P_PILOT)
			fig.global_position = pp - org
			if Vector2(pv.x, pv.z).length() > 0.05:
				fig.rotation.y = atan2(-pv.x, -pv.z)
			if clock >= c.death_t and not _figure_dead:
				_figure_dead = true
				fig.set("anim", "dead")
			elif _eat and not _figure_dead and clock >= _eat_from and String(fig.get("anim")) != "squirm":
				fig.set("anim", "squirm")  # (in its grip: struggling till it goes limp)
	# Beams, explosions and self-destructs as they happened (before the death's own beat: a
	# self-destruct's blast is the death, and it takes the machine and its clingers with it).
	for e in c.events.size() / FlightRecorder.EV:
		var eo := e * FlightRecorder.EV
		var et := c.events[eo]
		if et > _prev and et <= clock or (frames_drawn == 0 and absf(et - clock) < 0.01):
			match int(c.events[eo + 1]):
				FlightRecorder.EV_BEAM:
					_show_beam(_e3(eo + 2) - org, _e3(eo + 5) - org)
				FlightRecorder.EV_SD:
					_self_destruct(eo)
				_:
					_boom(_e3(eo + 2), c.events[eo + 5])
	# The death: the machine goes dark (the transform has its fall), and a flash if nothing went up
	# (a self-destruct with no event of its own, an older clip's: torn apart here all the same).
	if _prev < c.death_t and clock >= c.death_t:
		if not _boom_at_death:
			_boom_at_death = true
			var near_boom := false
			for e in c.events.size() / FlightRecorder.EV:
				var eo := e * FlightRecorder.EV
				if int(c.events[eo + 1]) in [FlightRecorder.EV_BOOM, FlightRecorder.EV_SD] and absf(c.events[eo] - c.death_t) < 0.8:
					near_boom = true
			if not near_boom and c.cause.contains("SELF") and c.fell_in_mech:
				_sd_fx(mp, 1.0)
				blasts_shown += 1
				debris.breakup(model, mp, 1.0, TsfDebris.seed_of(mp, c.slot), int(c.f[a + FlightRecorder.P_LATCHED]))
				_wrecked = true
			elif not near_boom and (c.cause.contains("LASER") or c.cause.contains("SELF") or c.impact):
				_boom((mp if c.fell_in_mech else pp) + Vector3(0, 6, 0), 0.5)
		if c.fell_in_mech and not _wrecked:
			_wrecked = true
			model.wreck(false)
	# The wingmates who were near, from their own frames.
	for sl in others:
		_other(sl, org)
	# The BETA.
	var killer := Vector3.INF
	var counts := [0, 0, 0, 0, 0]
	# (scanned every other frame: the scanned ones either side of the clock)
	var bi := i
	while bi > 0 and int(c.f[bi * FlightRecorder.FS + FlightRecorder.B_N]) < 0:
		bi -= 1
	var bj := mini(i + 1, c.n - 1)
	while bj < c.n - 1 and int(c.f[bj * FlightRecorder.FS + FlightRecorder.B_N]) < 0:
		bj += 1
	if bj <= bi or int(c.f[bj * FlightRecorder.FS + FlightRecorder.B_N]) < 0:
		bj = bi
	var ba := bi * FlightRecorder.FS
	var bb := bj * FlightRecorder.FS
	var bspan := c.t_of(bj) - c.t_of(bi)
	var bk := clampf((clock - c.t_of(bi)) / bspan, 0.0, 1.0) if bspan > 0.0001 else 0.0
	var na := maxi(int(c.f[ba + FlightRecorder.B_N]), 0)
	var nb := maxi(int(c.f[bb + FlightRecorder.B_N]), 0)
	var n_swing := 0
	for n in na:
		var e := ba + FlightRecorder.B0 + n * FlightRecorder.BF
		var kind := int(c.f[e])
		if kind < 0 or kind >= _mm.size():
			continue
		var id := int(c.f[e + 6])
		var p := _v(e + 1)
		var yaw := c.f[e + 4]
		var spd := 0.0
		# (the same one in the next frame: at the same place in the list, mostly)
		var eb := -1
		if n < nb and int(c.f[bb + FlightRecorder.B0 + n * FlightRecorder.BF + 6]) == id:
			eb = bb + FlightRecorder.B0 + n * FlightRecorder.BF
		else:
			for n2 in nb:
				if int(c.f[bb + FlightRecorder.B0 + n2 * FlightRecorder.BF + 6]) == id:
					eb = bb + FlightRecorder.B0 + n2 * FlightRecorder.BF
					break
		if eb >= 0 and bj != bi:
			var p2 := _v(eb + 1)
			spd = Vector2(p2.x - p.x, p2.z - p.z).length() / bspan
			p = p.lerp(p2, bk)
			yaw = lerp_angle(yaw, c.f[eb + 4], bk)
		var lift := maxf(p.y - Terrain.height(p.x, p.z), 0.0)
		if lift < 0.5:
			lift = 0.0
		var z := 0.0
		match kind:
			Swarm.K_DESTROYER:
				z = floorf(minf(spd, 60.0)) * 8.0 + 0.5 if spd > 0.8 else -1.0
			Swarm.K_TANK:
				z = -2.0 if lift > 1.5 else 0.0
			Swarm.K_GRAPPLER:
				z = 0.0
			_:
				z = 0.0 if spd > 0.5 else -1.0
		var dfl := int(c.f[e + 5])
		var dead := (dfl & FlightRecorder.F_DEAD) != 0
		if dead:
			if _dead_done.has(id):
				continue  # (flung: its body is the debris's)
			if _dead(id, kind, p, yaw, (dfl & FlightRecorder.F_BLASTED) != 0):
				continue
		var scode := dfl >> FlightRecorder.F_SWING_SHIFT
		if kind == Swarm.K_GRAPPLER and not dead and scode != 0 and n_swing < _swings.size():
			if _swing_draw(n_swing, scode, p, yaw, id, org, clock - c.t_of(bi)):
				n_swing += 1
				if id == c.killer_id:
					killer = p + Vector3(0, float(Swarm.KINDS["grappler"]["h"]) * 0.5, 0)
				continue
		if id == c.killer_id and not _pup.is_empty() and (_pup["node"] as Node3D).visible:
			killer = p + Vector3(0, 3.0, 0)
			continue  # (drawn as the drag-out's puppet: _drag)
		if phase == 1 and not dead and kind == Swarm.K_TANK and Vector2(pp.x - p.x, pp.z - p.z).length() < AT_PILOT_R:
			p = _ring_at(id, pp, p)
		if phase >= 1 and not dead:
			# (the pilot out of the machine: whatever's right on them (at the pod, on the pilot on foot) faces them; a Tank-class
			# clinging to a pod keeps the heading it came in on and was drawn eating the pod with its back, the Developer
			# 2026-11-19: "tank calss is wrong way round eating the pod guy")
			var tpp := Vector2(pp.x - p.x, pp.z - p.z)
			if tpp.length() < AT_PILOT_R and tpp.length() > 0.3:
				yaw = atan2(-tpp.x, -tpp.y)
		var mm: MultiMesh = _mm[kind]
		var idx: int = counts[kind]
		counts[kind] = idx + 1
		var rp := p - org
		mm.set_instance_transform(idx, Transform3D(Basis(Vector3.UP, yaw), Vector3(rp.x, 0.0, rp.z)))
		if dead:  # (lying where it fell: the swarm shader's corpse, settled)
			var kn: String = Swarm.KIND_I.find_key(kind)
			var pose := int(Swarm._hash01(id * 0.618 + 0.37) * float(Swarm.CORPSE_POSES.get(kn, 1)))
			mm.set_instance_custom_data(idx, Color(1.0 + pose, Swarm._hash01(id * 1.37 + 0.11), 0.0, 0.0))
			continue
		mm.set_instance_custom_data(idx, Color(0.0, lift, z, float(id)))
		if id == c.killer_id:
			killer = p + Vector3(0, float(Swarm.KINDS[Swarm.KIND_I.find_key(kind)]["h"]) * 0.5, 0)
	for si in range(n_swing, _swings.size()):
		(_swings[si][0] as MeshInstance3D).visible = false
	if n_swing > 0:
		swings_shown += 1
	var total := n_swing
	for kk in _mm.size():
		(_mm[kk] as MultiMesh).visible_instance_count = counts[kk]
		total += counts[kk]
	beta_drawn = maxi(beta_drawn, total)
	# Their radio as it went out.
	for r in c.radio:
		var rt := float(r[0])
		if rt > _prev and rt <= clock or (frames_drawn == 0 and rt <= clock and rt > clock - 1.5):
			_sub = String(r[1])
			_sub_until = clock + SUB_T
			if voice and _audio != null and r[2] is AudioStream:
				_audio.stream = r[2]
				_audio.play()
	_tick_fx(dt)
	var fort_at := _draw_forts(a, b, k, org)
	if fort_at != Vector3.INF:
		killer = fort_at
	# The ground round it, and the camera.
	var focus := (mp if phase == 0 else pp)
	for t in _terrain:
		var snap: float = float(t[1]) * 2.0
		(t[0] as MeshInstance3D).position = Game.to_render(Vector3(snappedf(focus.x, snap), 0.0, snappedf(focus.z, snap)))
	if killer != Vector3.INF:
		_killer_last = killer
		_killer_t = clock
	elif _killer_last != Vector3.INF and clock - _killer_t < 2.5:
		killer = _killer_last  # (out of the list a moment, or gone from it after the death: held where it was)
	for sd in _solids:
		(sd[0] as MeshInstance3D).position = Game.to_render(sd[1])
	if c.laser_from != Vector3.INF:
		var dir := (c.laser_from - focus)
		dir.y = 0.0
		killer = focus + dir.normalized() * 70.0 + Vector3(0, 25, 0)
	elif _impact_dir != Vector3.ZERO and clock > c.death_t - 3.0:
		# (flown into something: the camera frames the machine and what's ahead of it, from the side)
		killer = focus + _impact_dir * 30.0 + Vector3(0, 4, 0)
	_camera(dt, (mp + Vector3(0, 8.0, 0)) if phase == 0 else pp + Vector3(0, 1.5, 0), killer, phase != 0)


## The Fort-class in this frame, each as it stood (the same one in the next frame: lerped; another cycle: its pose
## snaps, as the live one's does). Returns where to frame the one that killed them (world; INF: not in the frame).
func _draw_forts(a: int, b: int, k: float, org: Vector3) -> Vector3:
	var killer := Vector3.INF
	if _forts.is_empty():
		return killer
	var FT0 := FlightRecorder.FT0
	var FFT := FlightRecorder.FFT
	var na := int(c.f[a + FlightRecorder.FT_N])
	var nb := int(c.f[b + FlightRecorder.FT_N])
	var cords := false
	var sev := false
	var dead := false
	for n in _forts.size():
		var pup: FortClass.Puppet = _forts[n]
		if n >= na:
			pup.hide()
			continue
		var e := a + FT0 + n * FFT
		var id := int(c.f[e])
		var eb := -1
		for n2 in nb:
			if int(c.f[b + FT0 + n2 * FFT]) == id:
				eb = b + FT0 + n2 * FFT
				break
		var p := _v(e + FlightRecorder.FT_POS)
		var r := _v(e + FlightRecorder.FT_ROT)
		var cyc := int(c.f[e + FlightRecorder.FT_CYC])
		var ua := c.f[e + FlightRecorder.FT_UA]
		var ub := c.f[e + FlightRecorder.FT_UB]
		var kb := c.f[e + FlightRecorder.FT_KB]
		var bits := int(c.f[e + FlightRecorder.FT_BITS])
		var tip := _v(e + FlightRecorder.FT_TIP)
		var tdir := _v(e + FlightRecorder.FT_DIR)
		var cord := (bits & FlightRecorder.FTB_CORD) != 0
		if eb >= 0:
			var r2 := _v(eb + FlightRecorder.FT_ROT)
			p = p.lerp(_v(eb + FlightRecorder.FT_POS), k)
			r = Vector3(lerpf(r.x, r2.x, k), lerp_angle(r.y, r2.y, k), lerpf(r.z, r2.z, k))
			if int(c.f[eb + FlightRecorder.FT_CYC]) == cyc:
				ua = lerpf(ua, c.f[eb + FlightRecorder.FT_UA], k)
				ub = lerpf(ub, c.f[eb + FlightRecorder.FT_UB], k)
				kb = lerpf(kb, c.f[eb + FlightRecorder.FT_KB], k)
			if cord and (int(c.f[eb + FlightRecorder.FT_BITS]) & FlightRecorder.FTB_CORD) != 0:
				tip = tip.lerp(_v(eb + FlightRecorder.FT_TIP), k)
				tdir = tdir.lerp(_v(eb + FlightRecorder.FT_DIR), k).normalized()
		pup.pose(Transform3D(Basis.from_euler(r), p - org), cyc & 31, ua, cyc >> 5, ub, kb, bits & 255, cord, tip - org, tdir)
		cords = cords or cord
		sev = sev or (bits & 255) != 0
		dead = dead or (bits & (FlightRecorder.FTB_DOWN | FlightRecorder.FTB_DEAD)) != 0
		if id == c.killer_fort:
			killer = p + Vector3(0, 30.0, 0)  # (its belly: the camera holds the whole of it and the pilot)
	forts_shown = maxi(forts_shown, mini(na, _forts.size()))
	fort_cord_frames += 1 if cords else 0
	fort_sev_frames += 1 if sev else 0
	fort_dead_frames += 1 if dead else 0
	return killer


## A Grappler-class mid-attack (the recorder's swing code: Swarm.swing_code), drawn with the swarm's swing
## mesh in pose `slot` of the pool: the blow's own pose at its time (recorded, plus `since` s of the replay's
## clock since that frame), as the game drew it (Swarm.swing_pose). False once the attack's over.
func _swing_draw(slot: int, code: int, p: Vector3, yaw: float, id: int, org: Vector3, since: float) -> bool:
	var d := Swarm.swing_decode(code)
	var atk: int = d[0]
	var side: float = d[1]
	var t: float = float(d[4]) + clampf(since, 0.0, 0.25)
	var mi: MeshInstance3D = _swings[slot][0]
	var mat: ShaderMaterial = _swings[slot][1]
	var pitch := 0.0
	var lift := 0.0
	var lunge := 0.0
	mat.set_shader_parameter("sweep_side", side)
	if atk == Swarm.ATK_DASH:
		if t >= Swarm.G_DASH_T + Swarm.SWIPE_END:
			return false
		if t < Swarm.G_DASH_T:
			mat.set_shader_parameter("g_swing", Vector4(float(Swarm._G_SWING[5]), clampf(t / Swarm.G_DASH_T, 0.0, 1.0), 0.0, 0.0))
			mat.set_shader_parameter("slam_tell", 0.0)
		else:
			var q := Swarm.swing_pose(Swarm.ATK_SWIPE, side, t - Swarm.G_DASH_T, false, true, 0.0)
			Swarm.apply_swing_pose(mat, side, q)
			pitch = q[4]
			lift = q[5]
			lunge = q[6]
	else:
		var q := Swarm.swing_pose(atk, side, t, bool(d[2]), bool(d[3]), 0.0)
		Swarm.apply_swing_pose(mat, side, q)
		pitch = q[4]
		lift = q[5]
		lunge = q[6]
	mi.set_instance_shader_parameter("solo_w", float(id))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var rp := p - org
	mi.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), Vector3(rp.x, rp.y, rp.z) + fwd * lunge + Vector3(0, lift, 0))
	mi.visible = true
	return true


## A wingmate who was near: their machine where it was (their frames interpolated), while the
## clock is inside their recording.
func _other(sl: int, org: Vector3) -> void:
	var o: Dictionary = c.others[sl]
	var f: PackedFloat32Array = o["f"]
	var n: int = o["n"]
	var om: MechModel = others[sl]
	var FS := FlightRecorder.FS
	var i: int = _ocur[sl]
	while i + 1 < n and f[(i + 1) * FS] <= clock:
		i += 1
	_ocur[sl] = i
	var t0 := f[i * FS]
	if clock < t0 - 0.2 or clock > f[(n - 1) * FS] + 0.2:
		om.visible = false
		return
	var j := mini(i + 1, n - 1)
	var a := i * FS
	var b := j * FS
	var span := f[b] - t0
	var k := clampf((clock - t0) / span, 0.0, 1.0) if span > 0.0001 else 0.0
	var pa := Vector3(f[a + 1], f[a + 2], f[a + 3])
	var pb := Vector3(f[b + 1], f[b + 2], f[b + 3])
	var qa := Quaternion(f[a + 4], f[a + 5], f[a + 6], f[a + 7])
	var qb := Quaternion(f[b + 4], f[b + 5], f[b + 6], f[b + 7])
	om.visible = true
	om.global_transform = Transform3D(Basis(qa.slerp(qb, k) if qa.is_normalized() and qb.is_normalized() else qa), pa.lerp(pb, k) - org)
	var fl := int(f[a + FlightRecorder.P_FLAGS])
	om.stance = f[a + FlightRecorder.P_STANCE]
	om.throttle = f[a + FlightRecorder.P_THROTTLE]
	om.grounded = (fl & FlightRecorder.F_GROUND) != 0
	om.sliding = (fl & FlightRecorder.F_SLIDE) != 0
	om.fallen = (fl & FlightRecorder.F_FALLEN) != 0
	om.thrust_dir = Vector3(f[a + FlightRecorder.P_THRUST], f[a + FlightRecorder.P_THRUST + 1], f[a + FlightRecorder.P_THRUST + 2])
	if (fl & FlightRecorder.F_FIRE) != 0 and randf() < 0.3:
		om.fire_rifle(-1)


func _show_beam(a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	if len < 1.0:
		return
	var y := (b - a) / len
	var x := y.cross(Vector3.UP)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	_beam.global_transform = Transform3D(Basis(x, y * len, x.cross(y)), (a + b) * 0.5)  # (the unit cylinder stretched along the beam)
	_beam.visible = true
	_beam_left = 0.35


## A self-destruct event (the clip's EV_SD at eo): the blast, and whose machine it was torn apart.
func _self_destruct(eo: int) -> void:
	var at := _e3(eo + 2)
	var radius := c.events[eo + 5]
	var sl := int(c.events[eo + 6])
	var size := c.events[eo + 7]
	var clingers := int(c.events[eo + 8])
	_sd_fx(at, size)
	_sds.append([at, radius, c.events[eo], sl])
	blasts_shown += 1
	var seed := TsfDebris.seed_of(at, sl)
	if sl == c.slot:
		debris.breakup(model, at, size, seed, clingers)
		_wrecked = true
		_latched = 0
	elif others.has(sl):
		debris.breakup(others[sl], at, size, seed, clingers)


## The fireball, the shockwave racing out over the ground, the smoke column (a self-destruct's).
func _sd_fx(at_world: Vector3, size: float) -> void:
	_boom(at_world, size * 0.5)  # (the core: the camera pulls back from it, the pieces fly out of it)
	_boom(at_world + Vector3(0, 8.0 * size, 0), size * 0.32)
	_boom(Vector3(at_world.x, Terrain.height(at_world.x, at_world.z), at_world.z), size, 2)
	_pull_to = 2.3
	_boom(at_world + Vector3(0, 6.0, 0), size, 1)
	_boom(at_world + Vector3(4.0, 16.0, -3.0), size * 0.8, 1)


## A BETA dead in this sample (first seen so): flung by a blast (a Tank-class's limp body, a
## Soldier-class's gibs; a clinger is the breakup's already) and done with, true (not drawn);
## or false: it lies there, drawn as a corpse. `blasted`: the sample says a blast killed it (on
## a client, which isn't told how they died: inside a self-destruct's radius as it went off).
func _dead(id: int, kind: int, p: Vector3, yaw: float, blasted: bool) -> bool:
	var from := Vector3.INF
	for sd in _sds:
		if (p - (sd[0] as Vector3)).length() < float(sd[1]) + 5.0:
			from = sd[0]
			blasted = true
	if not blasted:
		return false
	blasted_shown += 1
	if from == Vector3.INF:
		from = p + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))  # (a shell or a bomb: thrown any way)
	elif kind == Swarm.K_TANK and Vector2(p.x - from.x, p.z - from.z).length() < 9.0:
		_dead_done[id] = true  # (one off the hull, killed where the machine stood: the breakup flung it)
		return true
	var away := p - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	var near := clampf(1.0 - (p - from).length() / 90.0, 0.2, 1.0)
	match kind:
		Swarm.K_TANK:
			var g := Terrain.height(p.x, p.z)
			debris.body(Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, g + 1.0, p.z)), away * 32.0 * near + Vector3(0, 20.0 * near + 6.0, 0), id)
			_dead_done[id] = true
			return true
		Swarm.K_WARRIOR:
			debris.gibs(Vector3(p.x, Terrain.height(p.x, p.z), p.z), from, 3, id)
			_dead_done[id] = true
			return true
	debris.gibs(Vector3(p.x, Terrain.height(p.x, p.z) + 3.0, p.z), from, 5, id)  # (a big one: it falls where it stood, torn)
	return false


func _boom(at_world: Vector3, size: float, kind := 0) -> void:
	var best: Array = []
	for bo in _booms:
		if int(bo[3]) == kind and (best.is_empty() or float(bo[1]) > float(best[1])):
			best = bo
	if best.is_empty():
		return
	best[1] = 0.0
	best[2] = clampf(size, 0.15, 2.0)
	var mi: MeshInstance3D = best[0]
	mi.global_position = at_world - Game.origin + (Vector3(0, 4.0 * size, 0) if kind == 0 else Vector3(0, 1.0, 0) if kind == 2 else Vector3.ZERO)
	mi.visible = true


const _BOOM_LIFE := [1.4, 4.0, 1.0]  # fire, smoke, shockwave


func _tick_fx(dt: float) -> void:
	var s := dt * (SLOW if _slow else 1.0)
	if _beam_left > 0.0:
		_beam_left -= s
		_beam.visible = _beam_left > 0.0
	if debris != null:
		debris.step(s)
	for bo in _booms:
		var kind: int = bo[3]
		var life: float = _BOOM_LIFE[kind]
		if float(bo[1]) > life:
			continue
		bo[1] = float(bo[1]) + s
		var age: float = bo[1]
		var mi: MeshInstance3D = bo[0]
		var size: float = bo[2]
		var mat := mi.material_override as StandardMaterial3D
		match kind:
			0:
				var r := (6.0 + 50.0 * size) * (1.0 - exp(-age * 5.0))
				mi.scale = Vector3.ONE * r
				mat.albedo_color = Color(1.0, lerpf(0.75, 0.25, clampf(age, 0.0, 1.0)), 0.15, clampf(1.0 - age / 1.4, 0.0, 0.8))
			1:
				var r := (8.0 + 34.0 * size) * (1.0 - exp(-age * 1.6))
				mi.scale = Vector3.ONE * r
				mi.position.y += s * 7.0
				mat.albedo_color = Color(0.16, 0.14, 0.13, clampf(minf(age * 3.0, 1.0) * (1.0 - age / life), 0.0, 0.75))
			2:
				var r := 160.0 * size * (1.0 - exp(-age * 3.5))
				mi.scale = Vector3(r, 0.12 * r, r)
				mat.albedo_color = Color(1.0, 0.8, 0.5, clampf(0.7 * (1.0 - age / life), 0.0, 0.7))
		mi.visible = age < life



## Chase and orbit: off to the side of the line from the pilot to the killer, far enough to hold
## both (a slow drift round), close on the pilot when there's no killer or they're on foot; in a
## little on the slow last second.
func _camera(dt: float, p: Vector3, killer: Vector3, on_foot: bool) -> void:
	var org: Vector3 = Game.origin
	var rp := p - org
	var eye: Vector3
	var look: Vector3
	_orbit += dt * 0.07 * (SLOW if _slow else 1.0)
	_pull = lerpf(_pull, _pull_to, 1.0 - exp(-dt * 2.5))
	var push := (0.85 if _slow else 1.0) * _pull  # (a self-destruct: back from the blast, the pieces in the frame)
	if killer != Vector3.INF and killer.distance_to(p) < 400.0:
		var rk := killer - org
		var mid := rp.lerp(rk, 0.42)
		var line := Vector3(rk.x - rp.x, 0.0, rk.z - rp.z)
		var d := line.length()
		line = line / d if d > 0.1 else Vector3.FORWARD
		var side := Vector3(-line.z, 0.0, line.x)
		if _cam != Vector3.INF and (_cam - mid).dot(side) * _side < -2.0:
			_side = -_side if absf((_cam - mid).dot(side)) > 30.0 else _side
		var dist := clampf(d * 1.15 + 26.0, 30.0 if on_foot else 38.0, 150.0) * push
		var dir := (side * _side * cos(_orbit) - line * sin(_orbit) * 0.8).normalized()
		eye = mid + dir * dist + Vector3(0, dist * 0.36 + 3.0, 0)
		look = mid
		framed = "pilot and killer"
	else:
		var dist := (14.0 if on_foot else 42.0) * push
		var ang := _orbit * 2.0 + 0.6
		eye = rp + Vector3(sin(ang), 0.0, cos(ang)) * dist + Vector3(0, dist * 0.33 + 2.0, 0)
		look = rp
		if framed == "":
			framed = "pilot"
	if _eat:
		# (an eating death: in close on the pilot, from the side the camera's already on, the lens narrowing)
		var k := smoothstep(_eat_from - 0.2, _eat_from + EAT_IN, clock)
		if k > 0.0:
			var hd := Vector3(eye.x - rp.x, 0.0, eye.z - rp.z)
			hd = hd.normalized() if hd.length() > 0.1 else Vector3.BACK
			var cd := EAT_CLOSE_FOOT if on_foot else EAT_CLOSE_MECH
			var near_eye := rp + hd * cd + Vector3(0, cd * 0.45 + (0.6 if on_foot else 5.0), 0)
			var near_look := rp + Vector3(0, 0.0 if on_foot else 5.0, 0)  # (a machine: its hatch, up in the chest)
			if _drag_look != Vector3.INF:
				# (the pod's drag-out: from its side, as the live gun cameras watch it, the pod, the hands and the mouth in frame)
				var sd := _drag_side  # (the side the pilot's held out to: drag_pose's `side`)
				near_eye = _drag_look + sd * EAT_DRAG_SIDE + Vector3(0, 2.2, 0)
				near_look = _drag_look
			eye = eye.lerp(near_eye, k)
			look = look.lerp(near_look, k)
			if k >= 0.99:
				eat_close_frames += 1
				if eat_close_frames == 1 and Game.automated():
					LogBatch.out("FLIGHT REPLAY %s: in close on the eating death (%s), %.1f s before it, fov %.0f" % [c.label, c.cause, c.death_t - clock, _fov0 * (1.0 - EAT_FOV)])
		cam.fov = _fov0 * (1.0 - EAT_FOV * k)
	var g := Terrain.height(eye.x + org.x, eye.z + org.z) - org.y + 3.0
	eye.y = maxf(eye.y, g)
	if _cam == Vector3.INF:
		_cam = eye
	else:
		_cam = _cam.lerp(eye, 1.0 - exp(-dt * 3.0))
	if _cam.distance_to(look) > 0.5:
		cam.global_transform = Transform3D(Basis.looking_at((look - _cam).normalized(), Vector3.UP), _cam)


# --- on screen ---

func rect() -> Rect2:
	var sz: Vector2 = get_parent_area_size() if get_parent() is Control else get_viewport_rect().size
	if full:
		var w := minf(sz.x * 0.8, sz.y * 0.78 * 16.0 / 9.0)
		var h := w * 9.0 / 16.0
		return Rect2(Vector2((sz.x - w) * 0.5, (sz.y - h) * 0.5 - 10.0), Vector2(w, h))
	var w := clampf(sz.x * 0.25, 260.0, 560.0)
	var h := w * 0.75
	return Rect2(Vector2(sz.x * 0.02, sz.y * 0.34), Vector2(w, h))


func _place() -> void:
	var r := rect()
	_tex.position = r.position
	_tex.size = r.size


func _draw_over() -> void:
	var f: Font = Game.font
	var r := rect()
	var red := Color(1.0, 0.27, 0.22)
	var amber := Color(1.0, 0.78, 0.32)
	var dim := Color(0.75, 0.9, 0.8, 0.75)
	var fs := clampi(int(r.size.x / (34.0 if full else 22.0)), 11, 24)
	if not _built():
		_over.draw_rect(r, Color(0, 0, 0, 0.85))
		_over.draw_string(f, r.position + Vector2(0, r.size.y * 0.5), Lang.t("FLIGHT RECORDER - LOADING"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, dim)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, amber, false, 1.5)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.7))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("FLIGHT RECORDER - %s" % c.label), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 90, fs, amber)
	var tag := "x%.1f" % SLOW if _slow else ("END" if _hold >= 0.0 else "PLAY")
	if fmod(_wall, 1.0) < 0.65 or _slow:
		_over.draw_string(f, r.position + Vector2(r.size.x - 78, -6), Lang.t(tag), HORIZONTAL_ALIGNMENT_RIGHT, 72, fs - 2, red if _slow else dim)
	# The countdown to the death, then the cause.
	var left := c.death_t - clock
	var mt := c.death_t
	if left > 0.0:
		_over.draw_string(f, r.position + Vector2(8, fs + 4), "T-%.1f" % left, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 1, dim)
	else:
		var kia := Lang.t("KIA  -  %s" % c.cause)
		_over.draw_rect(Rect2(Vector2(r.position.x, r.position.y + r.size.y * 0.42), Vector2(r.size.x, fs * 2.0)), Color(0, 0, 0, 0.55))
		_over.draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.42 + fs * 1.4), kia, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(fs * 1.25), red)
	_over.draw_string(f, r.position + Vector2(r.size.x - 8 - 160, fs + 4), Lang.t("MISSION T+%d:%02d" % [int(mt) / 60, int(mt) % 60]), HORIZONTAL_ALIGNMENT_RIGHT, 160, fs - 3, dim)
	# Their radio.
	if _sub != "" and clock <= _sub_until:
		var who := c.label.get_slice("  ", 1) if c.label.contains("  ") else c.label
		var st := "%s: \"%s\"" % [Lang.who(who), Lang.t(_sub)]
		var sfs := fs - 1
		var lines := 1 + int(f.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x / maxf(r.size.x - 20.0, 1.0))
		var sy := r.end.y - 10.0 - (lines - 1) * (sfs + 2)
		_over.draw_rect(Rect2(Vector2(r.position.x, sy - sfs - 4), Vector2(r.size.x, lines * (sfs + 2) + 10)), Color(0, 0, 0, 0.55))
		_over.draw_multiline_string(f, Vector2(r.position.x + 10, sy), st, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 20, sfs, lines, amber)
	var hint := "[L] CLOSE" if not full else "[L] / CLICK / ESC  CLOSE"
	_over.draw_string(f, Vector2(r.position.x, r.end.y + fs + 2), Lang.t(hint), HORIZONTAL_ALIGNMENT_RIGHT if not full else HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs - 3, dim)


## The pod breach's drag-out (BreachScene.drag_pose, as live): the pod turned to face the killer, the puppet on the ground in
## front of it, the pilot in its hands, fed into its mouth over the eating death's lead; limp at the death. pod_at: render.
## Where a Tank-class at the pod (at `pp`) is drawn: its place on the rings round it (_ring), at its own height.
func _ring_at(id: int, pp: Vector3, p: Vector3) -> Vector3:
	if not _ring.has(id):
		_ring[id] = _ring.size()
	var k := int(_ring[id])
	var ring := 0
	var n := POD_RING_N
	while k >= n:
		k -= n
		ring += 1
		n *= 2
	var a := TAU * (float(k) + 0.5 * float(ring)) / float(n) + float(id % 7) * 0.05
	var r := Swarm.T_SEP * float(ring + 1)
	return Vector3(pp.x + sin(a) * r, p.y, pp.z + cos(a) * r)


func _drag(pod_at: Vector3, org: Vector3) -> void:
	if _pup_yaw == INF:
		var to := Vector3(_killer_last.x - org.x - pod_at.x, 0.0, _killer_last.z - org.z - pod_at.z) if _killer_last != Vector3.INF else Vector3.ZERO
		_pup_yaw = atan2(-to.x, -to.z) if to.length() > 0.5 else 0.0
	var px := Transform3D(Basis(Vector3.UP, _pup_yaw), pod_at)
	pod.global_transform = px
	var up := -px.basis.z
	var out := Vector3.UP
	var right := out.cross(up).normalized()
	var d := maxf(c.death_t - _eat_from, 2.0)
	var t := minf(clock - _eat_from, d)
	var pull_end := BreachScene.pull_end_of(d)
	var bites := 0
	var bite_nod := 0.0
	if t >= pull_end:
		var since := t - pull_end
		bites = int(since / 0.42) + 1
		bite_nod = 1.0 - fmod(since, 0.42) / 0.42
	var jl: Vector3 = (_pup["jaw"] as Node3D).position if not _pup.is_empty() else Vector3(0, 2.0, -1.5)
	var po := BreachScene.drag_pose("tank" if _pup_mat != null or _pup.is_empty() else "soldier", true, px * BreachScene.POD_HATCH, up, out, right,
		px * BreachScene.POD_SEAT, t, d, bite_nod, bites, jl, float(fig.get("squirm_seed")), org)
	if not _pup.is_empty():
		var pn: Node3D = _pup["node"]
		pn.visible = true
		pn.global_transform = po["beta"]
		(_pup["jaw"] as Node3D).rotation.x = float(po["jaw"]) * 0.6
		if _pup_mat != null:
			_pup_mat.set_shader_parameter("jaw_set", float(po["jaw"]) * 1.35)
		for arm in _pup["arms"]:
			(arm as Node3D).rotation.x = float(po["arm"])
		BreachScene.pose_hands(_pup, po, px * BreachScene.POD_HATCH, BreachScene.PILOT_H)
	_drag_side = right
	_drag_look = (po["mouth"] as Vector3).lerp(px * BreachScene.POD_HATCH, 0.4)
	if not po["held"]:
		fig.visible = false
		return
	fig.visible = true
	if String(fig.get("anim")) != "squirm":
		fig.set("anim", "squirm")
	fig.set("squirm_k", 0.0 if clock >= c.death_t else float(po["squirm_k"]))
	fig.global_transform = po["fig"]
	fig.scale = Vector3.ONE * (BreachScene.PILOT_H / float(fig.get("height"))) * float(po["shrink"])


## A recorder's look on the picture: a little grain and line, the edges dimmed; `lost`: static.
static var _sh: Shader


static func _shader() -> Shader:
	if _sh != null:
		return _sh
	_sh = Shader.new()
	_sh.code = """
shader_type canvas_item;
uniform float t = 0.0;
uniform float lost = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float line = floor(uv.y * 300.0);
	uv.x += (h(vec2(line, floor(t * 20.0))) - 0.5) * (0.0015 + 0.04 * lost);
	vec3 c = texture(TEXTURE, uv).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(g), c, 0.75) * vec3(1.02, 1.0, 0.94);
	float n = h(floor(UV * vec2(400.0, 300.0)) + vec2(floor(t * 30.0) * 7.31, 0.0));
	c += (n - 0.5) * 0.07;
	c *= 0.9 + 0.1 * step(0.5, fract(UV.y * 150.0));
	c = mix(c, vec3(n * 0.8), lost);
	c *= 1.0 - 0.4 * pow(length(UV - 0.5) * 1.3, 2.0);
	COLOR = vec4(c, 1.0);
}
"""
	return _sh


## --recorder-shots: the whole window every 0.2 s of the replay (the inset or the full size).
func _shot(dt: float) -> void:
	_shot_t -= dt
	if _shot_t > 0.0:
		return
	_shot_t = 0.2
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/replay_%03d.png" % [shots_dir, shots_saved])
	shots_saved += 1
