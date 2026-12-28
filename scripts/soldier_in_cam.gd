class_name SoldierInCam
extends Node
## A wingmate (or another player) breached by a Soldier-class: it doesn't drag them out, it
## squeezes its bulk in through the hatch after them, chews at their legs and pulls them into its
## mouth (the player's own is CockpitDeath.soldier_in). Seen on a DATALINK inset from the victim's
## own cockpit camera, up in the rear corner of their cockpit: grainy, low-res, interlaced, green-
## tinted security-camera footage (BreachScene's feed shader), 12 frames a second, "CKPT CAM", REC,
## the timestamp, then SIGNAL LOST. Their screams go out on the open mic either way: their own
## lines when they have them (BreachScene.soldier_lines: the plea from the start, wingman.gd's /
## on_fx's; the scream here as it pulls them into its mouth, cut dead into silence at the end, as
## the Tank-class drag-out's), else the generic being-eaten pool (EatenVox, by the pilot's body),
## choking to a gurgle at the end.
##
## Cheap: the cockpit is a little diorama in the inset's own World3D (a dozen boxes, their 3D
## figure, the Soldier-class puppet), so nothing of the battlefield is drawn for it; the viewport
## exists only while the inset is up. One inset at a time (another one: its screams only); it
## gives way to a drag-out inset (BreachScene) while one's up. Started by BreachScene._begin.
##
## Tests: with --shots, "SOLDIER IN CAM" lines.

const RES := Vector2i(256, 192)
const HZ := 12.0
const TAIL := 1.6  # s on SIGNAL LOST after the death
const PULL_K := 0.76  # the generic pool's: the pull into the mouth starts this far through (as CockpitDeath's PULL_T / SOLDIER_T)
const CHEW_K := 0.36  # ...at the legs from this far through (their own lines: CockpitDeath.CHEW_T, and the pull on the scream)

static var inst: SoldierInCam

var m  # main.gd
var _act := {}  # {victim, label, dur, t, dead_t, reacts, inset}
var vp: SubViewport
var cam: Camera3D
var inset: Control
var _tex: TextureRect
var _over: Control
var _mat: ShaderMaterial
var _set: Node3D  # the diorama
var _sol := {}
var _fig: Node3D
var _seat_at := Vector3(0.0, -0.55, 0.35)
var _clock := 0.0
var _frame_t := 0.0
var _scream_t := 0.0
var _gurgled := false
var _chew_at := 0.0  # s: at the legs from here...
var _pull_at := 0.0  # ...pulled into its mouth from here (their own scream: on the air)
var _log := false


func setup(main) -> void:
	m = main
	inst = self
	name = "SoldierInCam"
	_log = m.shots_dir != "" or "--breachlog" in OS.get_cmdline_user_args()


## `victim` (not yours) is being eaten in its cockpit for `dur` s. reacts: BreachScene's wing
## reactions [[t, id]]; show: close enough for the datalink inset.
func begin(victim, dur: float, label: String, reacts: Array, show: bool) -> void:
	if not _act.is_empty():
		# (one inset at a time: this one is heard, not seen)
		_voice_only(victim, dur)
		return
	_act = {"victim": victim, "label": label, "dur": dur, "t": 0.0, "dead_t": -1.0, "reacts": reacts.duplicate(), "show": show,
		"own": _own(victim), "bit": false}
	_scream_t = 0.3
	_gurgled = false
	_chew_at = dur * CHEW_K
	_pull_at = dur * PULL_K
	if not (_act["own"] as Dictionary).is_empty():
		_chew_at = CockpitDeath.CHEW_T
		_pull_at = maxf(dur - BreachScene.SOLDIER_BITE_T, _chew_at)
	if show:
		_open(victim)
	if _log:
		LogBatch.out("SOLDIER IN CAM %s: a Soldier-class squeezing in at %.1f s (%.1f s)%s" % [label, m.mission_t, dur, "" if show else " (too far for the inset)"])


func _voice_only(victim, dur: float) -> void:
	var own := _own(victim)
	var ref: WeakRef = weakref(victim) if is_instance_valid(victim) else null  # (not the node in the timers: the mission left before they ran, "Lambda capture at index 0 was freed", list item 76)
	if not own.is_empty():
		# (their plea's on the air already: the scream at the pull, the cut at the end)
		var cs := String(own["cs"])
		get_tree().create_timer(maxf(dur - BreachScene.SOLDIER_BITE_T, 0.1), false).timeout.connect(func():
			var v = ref.get_ref() if ref != null else null
			if v != null and v.alive:
				BreachScene.say_scream(cs, own["bite"]))
		get_tree().create_timer(dur, false).timeout.connect(func(): _cut_air(cs))
		return
	EatenVox.play(victim, "eaten", -2.0, "Radio")
	get_tree().create_timer(maxf(dur - 1.6, 0.5), false).timeout.connect(func():
		var v = ref.get_ref() if ref != null else null
		if v != null:
			EatenVox.play(v, "gurgle", -2.0, "Radio"))


## `victim`'s own Soldier-class lines ({}: the generic pool). A human's open mic is their own machine's.
func _own(victim) -> Dictionary:
	if victim == null or victim.get("callsign") == null or Net.is_human(int(victim.slot)):
		return {}
	return BreachScene.soldier_lines(String(victim.callsign))


## Their own scream cut dead mid-breath, the air gone silent (the Tank-class drag-out's cut).
func _cut_air(cs: String) -> void:
	m.radio.cut(cs)
	if m.audio != null:
		m.audio.static_burst()
	BreachScene.blog("SOLDIER IN: %s's scream cut dead" % cs)


func _process(dt: float) -> void:
	if _act.is_empty():
		return
	_clock += dt
	var a := _act
	a["t"] = float(a["t"]) + dt
	var t: float = a["t"]
	var dur: float = a["dur"]
	var v = a["victim"]
	var own: Dictionary = a["own"]
	if float(a["dead_t"]) < 0.0 and (not is_instance_valid(v) or not v.alive or t >= dur):
		a["dead_t"] = t
		EatenVox.stop()
		if not own.is_empty():
			_cut_air(String(own["cs"]))
		if _log:
			LogBatch.out("SOLDIER IN CAM %s: gone at %.1f s" % [a["label"], m.mission_t])
	# The wing reacting (BreachScene's schedule, relative to the start).
	var reacts: Array = a["reacts"]
	while not reacts.is_empty() and t >= float(reacts[0][0]):
		var r: Array = reacts.pop_front()
		if BreachScene.inst != null:
			BreachScene.inst._react(String(r[1]))
	# Their open mic: their own plea (on the air from the start), the scream taking over at the pull.
	if not own.is_empty():
		if float(a["dead_t"]) < 0.0 and t >= _pull_at and not bool(a["bit"]):
			a["bit"] = true
			BreachScene.blog("SOLDIER IN: %s pulled into its mouth, scream sent: %s" % [a["label"], own["bite"]])
			BreachScene.say_scream(String(own["cs"]), String(own["bite"]))
	# Else the generic pool: screaming, then choking.
	elif float(a["dead_t"]) < 0.0 and is_instance_valid(v):
		_scream_t -= dt
		if _scream_t <= 0.0 and t < _pull_at + 0.4:
			var n := EatenVox.play(v, "eaten", -2.0, "Radio")
			_scream_t = maxf(n - 0.25, 0.8) if n > 0.0 else 99.0
		if t >= _pull_at + 0.4 and not _gurgled:
			_gurgled = true
			EatenVox.stop()
			EatenVox.play(v, "gurgle", 0.0, "Radio")
	var lost_at: float = float(a["dead_t"]) if float(a["dead_t"]) >= 0.0 else INF
	if t > lost_at + TAIL + 3.0 and reacts.is_empty():
		_close()
		return
	if vp == null:
		return
	var bs = BreachScene.inst
	var covered: bool = bs != null and is_instance_valid(bs) and bs._shown != null
	var on: bool = m.hud.is_visible_in_tree() and not covered and t < lost_at + TAIL
	inset.visible = on
	if not on:
		return
	_animate(t, dur, dt)
	_frame_t -= dt
	if _frame_t <= 0.0:
		_frame_t = 1.0 / HZ
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, RES)
	var lost := clampf((t - lost_at) / 0.3, 0.0, 1.0) if lost_at < INF else 0.0
	_mat.set_shader_parameter("t", _clock)
	_mat.set_shader_parameter("lost", lost)
	_mat.set_shader_parameter("noise", 0.26 + 0.1 * sin(_clock * 3.0))
	_over.queue_redraw()


## The diorama: the Soldier-class forcing in through the hatch, at their legs, then pulling them in.
## The pilot squirms in the straps (PilotFigure's "squirm": bursts with pauses), weaker as it goes on.
func _animate(t: float, dur: float, _dt: float) -> void:
	var node: Node3D = _sol["node"]
	var jaw: Node3D = _sol["jaw"]
	var mouth: Vector3
	var lean := 0.3
	var squash := 1.0
	var fig_at := _seat_at
	var fig_rot := Vector3.ZERO
	var fig = _fig  # (Set4Figure or PilotFigure: squirm_k, squirm_seed)
	var e := 0.0
	var q := t
	if fig:
		fig.squirm_k = lerpf(1.0, 0.45, clampf(t / maxf(dur, 0.1), 0.0, 1.0))
		e = PilotFigure.squirm_effort(t, fig.squirm_seed, fig.squirm_k)
		q = t + fig.squirm_seed
	if t < _chew_at:
		var k := t / _chew_at
		var lurch: float = floor(t * 2.2) / (_chew_at * 2.2) + clampf(fmod(t * 2.2, 1.0) * 3.0, 0.0, 1.0) / (_chew_at * 2.2)
		k = clampf(lerpf(k, lurch, 0.7), 0.0, 1.0)
		mouth = Vector3(0.0, 0.35, -2.6).lerp(Vector3(0.0, -0.25, -0.75), k * k * (3.0 - 2.0 * k))
		squash = 0.7 + 0.08 * sin(t * 9.0)
		jaw.rotation.x = 0.3 + 0.3 * (0.5 + 0.5 * sin(t * 5.0))
		fig_rot = Vector3(0.0, 0.14 * e * PilotFigure.noise1(q * 1.3 + 3.0), 0.06 * e * PilotFigure.noise1(q * 1.1 + 7.0))  # (twisting in the straps)
	elif t < _pull_at:
		var b := 0.5 + 0.5 * sin(t * 11.0)
		mouth = Vector3(0.0, -0.75 + 0.06 * b, -0.15 + 0.1 * b)  # (down at the legs)
		lean = 1.0
		squash = 0.95
		jaw.rotation.x = 0.15 + 0.6 * b
		var w := (t - _chew_at) / maxf(_pull_at - _chew_at, 0.1)
		fig_at = _seat_at + Vector3(0.0, -0.1, -0.3) * minf(w * 2.0, 1.0)  # (dragged down out of the seat)
		fig_rot = Vector3(-0.4 * minf(w * 2.0, 1.0) + 0.06 * e * PilotFigure.noise1(q * 1.4 + 13.0), 0.16 * e * PilotFigure.noise1(q * 1.2 + 17.0), 0.0)
	else:
		var w := clampf((t - _pull_at) / maxf(dur - _pull_at, 0.1), 0.0, 1.0)
		mouth = Vector3(0.0, -0.75, -0.15).lerp(Vector3(0.0, 0.1, -0.4), clampf(w * 1.5, 0.0, 1.0))
		lean = lerpf(1.0, 0.3, w)
		jaw.rotation.x = 0.85
		fig_at = (_seat_at + Vector3(0.0, -0.1, -0.3)).lerp(mouth + Vector3(0.0, 0.0, 0.25), w)
		fig_rot = Vector3(-1.2 * w, 0.2 * e * PilotFigure.noise1(q * 1.6 + 23.0), 0.12 * e * PilotFigure.noise1(q * 1.4 + 29.0))
	var r := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, lean)
	r = r.scaled(Vector3(0.75 * squash, 0.75, 0.75))
	node.transform = Transform3D(r, mouth - r * jaw.position)
	if _fig:
		_fig.position = fig_at
		_fig.rotation = fig_rot  # (facing the hatch: the camera)
		_fig.visible = t < dur * 0.95
		if _fig is Set4Figure:
			# (the newer model: strapped in the seat (sit) till it pulls them out, then struggling in its grip; its squirm clip
			# is a lifted pose and stood them up over the seat, floating)
			_fig.anim = "sit" if t < _pull_at else "squirm"
	# The camera's own shake: the whole machine jolting with every lurch and bite.
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * (0.01 + 0.02 * float(t > _chew_at))
	# (mounted up in the front corner over the screens, looking back at the seat: it comes in under
	# the camera, from the hatch, and goes for the pilot)
	cam.look_at_from_position(Vector3(0.8, 0.9, -1.2) + j, Vector3(-0.05, -0.2, 0.4), Vector3.UP)


func _open(victim) -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = RES
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	_set = Node3D.new()
	vp.add_child(_set)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.08, 0.06)
	env.environment.ambient_light_energy = 1.1
	_set.add_child(env)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.05
	cam.far = 20.0
	_set.add_child(cam)
	cam.current = true
	# The cockpit block: floor, roof, walls, the dead screens round the hatch, the seat.
	var dark := BreachScene._mat(Color(0.12, 0.13, 0.15))
	var panel := BreachScene._mat(Color(0.22, 0.23, 0.26))
	var screen := BreachScene._mat(Color(0.03, 0.04, 0.05))
	BreachScene._box(_set, Vector3(2.6, 0.1, 3.4), Vector3(0, -1.15, 0), dark)
	BreachScene._box(_set, Vector3(2.6, 0.1, 3.4), Vector3(0, 1.15, 0), dark)
	BreachScene._box(_set, Vector3(0.1, 2.3, 3.4), Vector3(-1.3, 0, 0), panel)
	BreachScene._box(_set, Vector3(0.1, 2.3, 3.4), Vector3(1.3, 0, 0), panel)
	BreachScene._box(_set, Vector3(2.6, 2.3, 0.1), Vector3(0, 0, 1.7), dark)
	# the front: screens either side of and over the torn-open hatch
	BreachScene._box(_set, Vector3(0.75, 2.3, 0.08), Vector3(-0.95, 0, -1.4), screen)
	BreachScene._box(_set, Vector3(0.75, 2.3, 0.08), Vector3(0.95, 0, -1.4), screen)
	BreachScene._box(_set, Vector3(1.2, 0.55, 0.08), Vector3(0, 0.9, -1.4), screen)
	BreachScene._box(_set, Vector3(1.2, 0.45, 0.08), Vector3(0, -0.95, -1.4), screen)
	var edge := BreachScene._mat(Color(0.7, 0.68, 0.62))
	for i in 6:  # (the hatch's torn lip)
		var a := TAU * float(i) / 6.0
		BreachScene._box(_set, Vector3(0.4, 0.05, 0.06), Vector3(cos(a) * 0.55, sin(a) * 0.45 - 0.05, -1.36), edge)
	var sky := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 3.0)
	sky.mesh = q
	sky.material_override = PropDetail.daylight(Color(0.75, 0.78, 0.8))  # (sky, haze and the ground outside, not a blank card)
	sky.position = Vector3(0, 0, -3.4)
	_set.add_child(sky)
	BreachScene._box(_set, Vector3(0.8, 0.12, 0.7), Vector3(0, -0.85, 0.5), panel)  # seat
	BreachScene._box(_set, Vector3(0.8, 1.0, 0.12), Vector3(0, -0.35, 0.85), panel)  # seat back
	var light := OmniLight3D.new()
	light.position = Vector3(0, -0.1, -1.2)  # (daylight in through the torn hatch, on the pilot)
	light.omni_range = 4.5
	light.light_energy = 3.0
	light.light_color = Color(1.0, 0.95, 0.85)
	_set.add_child(light)
	var red := OmniLight3D.new()
	red.position = Vector3(0.6, 0.9, 1.0)
	red.omni_range = 4.0
	red.light_energy = 1.2
	red.light_color = Color(1.0, 0.12, 0.06)
	_set.add_child(red)
	# The pilot, strapped in, and it.
	_fig = Set4Figure.make(PilotFigure.look_of(victim))  # (the newer model: the Developer 2026-11-19)
	_fig.set("anim", "squirm")
	_fig.scale = Vector3.ONE * (1.45 / float(_fig.get("height")))  # (the diorama's framing: as the old 1.67-1.74 m figures at 0.85)
	_set.add_child(_fig)
	_sol = BreachScene.make_beta("soldier")
	_set.add_child(_sol["node"])
	if not BetaMeshes.soldier_v2_on():  # (the v2 opens its own toothed mouth)
		var maw := BreachScene._mat(Color(0.05, 0.0, 0.01))
		var jaw: Node3D = _sol["jaw"]
		BreachScene._box(_sol["node"], Vector3(0.3, 0.2, 0.1), jaw.position + Vector3(0, 0.0, -0.2), maw)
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
	m.hud.add_child(inset)  # (hides with the HUD)
	_frame_t = 0.0
	if _log:
		LogBatch.out("SOLDIER IN CAM inset on: %s" % _act["label"])


func _close() -> void:
	if _log and not _act.is_empty():
		LogBatch.out("SOLDIER IN CAM off: %s at %.1f s" % [_act["label"], m.mission_t])
	_act = {}
	_sol = {}
	_fig = null
	if vp != null:
		inset.queue_free()
		vp.queue_free()
		vp = null
		cam = null
		inset = null


## Where the datalink insets go (bottom right: BreachScene's / DeathCam's spot).
func inset_rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.175, 200.0, 420.0)
	var h := w * 0.75
	return Rect2(Vector2(sz.x * 0.852 - w, sz.y * 0.885 - h), Vector2(w, h))


func _draw_over() -> void:
	if _act.is_empty():
		return
	var a := _act
	var f: Font = Game.font
	var r := inset_rect()
	var dead: bool = float(a["dead_t"]) >= 0.0
	var col := Color(1.0, 0.25, 0.2) if dead else Color(0.55, 0.95, 0.65)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 20.0), 11, 17)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.65))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("DATALINK - %s  CKPT CAM" % a["label"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 50, fs, col)
	if fmod(_clock, 1.0) < 0.6 and not dead:
		_over.draw_circle(r.position + Vector2(r.size.x - 44, -fs * 0.5 - 4), 4.0, Color(1, 0.15, 0.1))
		_over.draw_string(f, r.position + Vector2(r.size.x - 36, -6), Lang.t("REC"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(1, 0.3, 0.25))
	var tc := float(a["t"])
	_over.draw_string(f, r.position + Vector2(6, fs + 4), Lang.t("CAM2 INT  %02d:%05.2f" % [int(tc / 60.0), fmod(tc, 60.0)]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, Color(col.r, col.g, col.b, 0.6))
	var status := "SIGNAL LOST" if dead else "HATCH OPEN - COCKPIT BREACH"
	if dead or fmod(_clock, 0.8) < 0.55:
		_over.draw_string(f, Vector2(r.position.x, r.end.y - 8), Lang.t(status), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _exit_tree() -> void:
	if inset != null and is_instance_valid(inset):
		inset.queue_free()
	if inst == self:
		inst = null
