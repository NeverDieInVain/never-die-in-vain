class_name DeathCam
extends Node
## A story's "mini death cams" (FIREFLIES: the story block's "death_cams"): every one of the flight
## who dies on screen is seen dying in a DATALINK inset, the same feed as BreachScene's (bottom
## right, grainy, scanlined, the wing's callsign, REC, ending on SIGNAL LOST): the Laser-class beam
## burning Iwasaki out of the sky, Asakura under the Grappler-class claw, Ogata's charge, Fujimura
## going in, Kurosawa and the Destroyer-class, the self-destruct's surge... A breach (Morishita) is
## BreachScene's own inset; anyone in "death_cam_skip" (Tachibana: her death's a surprise) isn't shown.
##
## Started by the death itself (Story.update -> tick): a wingman whose scripted end has begun
## (Wingman._end_t: a scream, then gone; _crash_t: going in; the story's gallop charge on them).
## Kept cheap: one inset at a time (one more waits; a breach inset takes the corner over it),
## 320x240, rendered at 30 Hz, its viewport alive only while it's up; a child of the HUD so it
## hides with it. The camera is a wingmate's gun camera: off the victim's side toward the player,
## a little above, following the machine as it falls; it stays on the wreck as the feed dies.
##
## Tests: with --shots, "DEATH CAM on/off" lines; --deathcam-all shows Tachibana's too. --deathcam-test: the first
## inset must open on screen (visible, in the corner, its picture drawn), close after the death, and never share the
## corner with the slaved optics feed (the test slaves them to the victim as it opens): "DEATHCAM TEST PASS/FAIL".
## With --shots=<dir> (windowed): deathcam_<cs>.png 1.6 s into each inset.

const RES := Vector2i(320, 240)
const HZ := 30.0
const TAIL := 1.6  # s on SIGNAL LOST after the death (as BreachScene's)
const MIN_LIVE := 2.6  # s of picture at least before the feed dies (a laser kill is over in half a second)
const MAX_T := 12.0  # never up longer than this

var story  # Story
var m  # main.gd
var skip := {}
var seen := {}  # cs -> true: shown, queued or not to be shown
var _act := {}  # {wm, cs, label, kind, t, dead_t, side, dist, up}
var _waiting: Array = []  # [wm, kind, started at (mission t)]
var vp: SubViewport
var cam: Camera3D
var inset: Control
var _tex: TextureRect
var _over: Control
var _mat: ShaderMaterial
var _clock := 0.0
var _frame_t := 0.0
var _log := false
# --deathcam-test
var _test := false
var _t_open := 0  # insets opened
var _t_shown := 0  # frames an inset was on screen (visible, in the corner, its picture drawn)
var _t_drawn := 0  # its viewport's renders asked for
var _t_closed := 0
var _t_overlap := 0  # frames the slaved optics feed was up with it
var _t_done := false
var _shot_taken := false
var _t_poked := false


func setup(st) -> void:
	story = st
	m = st.m
	name = "DeathCam"
	process_priority = 60  # (after main.gd has placed the models this frame)
	for cs in st.data.get("death_cam_skip", []):
		skip[String(cs)] = true
	if "--deathcam-all" in OS.get_cmdline_user_args():
		skip.clear()
	_test = "--deathcam-test" in OS.get_cmdline_user_args()
	_log = m.shots_dir != "" or _test or "--deathcamlog" in OS.get_cmdline_user_args()


## Story.update, every physics tick: anyone of the flight whose death has just begun.
func tick() -> void:
	# --deathcam-test: the first tick sees every living pilot of the flight with a knock-down's hatch timer running
	# (as after a fight's knock-downs they got up from), which must not count them out of their insets.
	var poked: Array = []
	if _test and not _t_poked:
		_t_poked = true
		for cs in story.flight:
			var pw: Wingman = story.flight[cs]
			if pw.alive and pw._breach <= 0.0:
				pw._breach = 1.0
				poked.append(pw)
	_tick()
	for pw: Wingman in poked:
		pw._breach = -1.0


func _tick() -> void:
	for cs in story.flight:
		if seen.has(cs):
			continue
		var wm: Wingman = story.flight[cs]
		if not wm.alive or (wm._end_t >= 0.0 and String(wm._end_cause) in ["BREACHED", "POD BREACHED"]):
			seen[cs] = true  # (dead without a scripted end: skipped to, gone; a breach: BreachScene's inset)
			continue
		# (Not `_breach > 0`: that's every knock-down's hatch timer, a pilot who gets back up included. Read as a breach,
		# anyone knocked down once in the fight was never shown dying again: the Developer 2026-10-21, note 15, a full
		# FIREFLIES run with only the recorder's "KIA - [L] REPLAY" notices and no insets. The debug scenes, jumping in
		# just before each death, never had the knock-down first.)
		var kind := _dying(wm)
		if kind == "":
			continue
		seen[cs] = true
		# The flight recorder at full rate from here, the story's own BETA named as the killer (its replay: what happened).
		FlightRecorder.note_dying(wm.slot, _killer_id(wm))
		if skip.has(cs):
			continue
		if _act.is_empty():
			_open(wm, kind)
		elif _waiting.size() < 1:
			_waiting.append([wm, kind, m.mission_t])
		elif _log:
			LogBatch.out("DEATH CAM %s skipped (two already)" % cs)


## How a wingman's death is coming, or "" (not dying).
func _dying(wm: Wingman) -> String:
	if wm._crash_t >= 0.0:
		return "crash"
	var g: Dictionary = story._gallop
	if not g.is_empty() and g.get("wm") == wm:
		return "destroyer"
	var rush: Dictionary = story._rush
	if not rush.is_empty() and rush.get("wm") == wm:
		# (Ogata's charge: from when he's on them, so the claw coming down is in the picture)
		for c in rush.get("c", []):
			if Swarm.balive(c) and Vector2(wm.pos.x - Swarm.bpos(c).x, wm.pos.z - Swarm.bpos(c).z).length() < 35.0:
				return "grappler"
	if story.blow_on(wm):
		return "grappler"  # (caught, held under its clubs: Story._blow_start)
	var bl: Dictionary = story._blind
	if not bl.is_empty() and bl.get("wm") == wm:
		# (the blindside kill: from when it's closing on her, so it's in the picture coming in)
		var bc: Dictionary = bl["c"]
		if Swarm.balive(bc) and Vector2(wm.pos.x - Swarm.bpos(bc).x, wm.pos.z - Swarm.bpos(bc).z).length() < 45.0:
			return "grappler"
	if wm._end_t >= 0.0:
		match String(wm._end_cause):
			"LASER STRIKE":
				return "laser"
			"GRAPPLER-CLASS":
				return "grappler"
			"DESTROYER-CLASS":
				return "destroyer"
			_:
				return "hit"
	return ""


## The BETA the story sent to kill them (a swarm id; -1: none of its own, e.g. a laser or a crash).
func _killer_id(wm: Wingman) -> int:
	var c = null
	if not (story._gallop as Dictionary).is_empty() and story._gallop.get("wm") == wm:
		c = story._gallop.get("c")
	elif not (story._blind as Dictionary).is_empty() and story._blind.get("wm") == wm:
		c = story._blind.get("c")
	else:
		for b in story._blows:
			if b["wm"] == wm:
				c = b.get("c")
		if c == null and not (story._rush as Dictionary).is_empty() and story._rush.get("wm") == wm:
			var bd := INF
			for rc in story._rush.get("c", []):
				var d := Vector2(wm.pos.x - Swarm.bpos(rc).x, wm.pos.z - Swarm.bpos(rc).z).length()
				if Swarm.balive(rc) and d < bd:
					bd = d
					c = rc
	return int(c["id"]) if c is Dictionary and c.has("id") else -1


func _label(wm: Wingman) -> String:
	var wing := String(story.data.get("flight_name", m.radio.flight_label() if m.radio != null else "HOTARU"))  # (a sortie has none: its FLIGHT CALLSIGN)
	return "%s-%02d" % [wing, int(String(wm.callsign).substr(1)) if String(wm.callsign).substr(1).is_valid_int() else wm.slot]


func _open(wm: Wingman, kind: String) -> void:
	# The gun camera: off the victim's side toward the player (the one sending the feed is near
	# us), a little above. Further out for a beam or a machine going in at speed.
	var to_me := Vector3(m.player.pos.x - wm.pos.x, 0, m.player.pos.z - wm.pos.z)
	to_me = to_me.normalized() if to_me.length() > 1.0 else Basis(Vector3.UP, wm.yaw) * Vector3(0, 0, 1)
	var side := to_me.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
	var dist: float = {"laser": 70.0, "crash": 55.0, "destroyer": 60.0}.get(kind, 38.0)
	_act = {"wm": wm, "cs": String(wm.callsign), "label": _label(wm), "kind": kind, "t": 0.0, "dead_t": -1.0,
		"dir": (to_me * 0.8 + side * 0.6).normalized(), "dist": dist, "up": dist * 0.35, "last": wm.pos}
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
		cam.far = 1500.0  # (a beam from kilometres off is drawn in from its near end: it reads)
		cam.fov = 45.0
		cam.cull_mask = m.sensor_cam.cull_mask & ~2  # (no first-person arms)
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
		m.hud.add_child(inset)  # (hides with the HUD)
	_frame_t = 0.0
	_shot_taken = false
	if _test:
		_t_open += 1
		if Game.zoom != null and _t_open == 1:
			Game.zoom.force(wm, 5.0, 6.0, "DEATHCAM TEST")  # (the story's slaved optics on the same death: must wait)
	if _log:
		LogBatch.out("DEATH CAM on: %s (%s) at %.1f s, %.0f m from me" % [_act["label"], kind, m.mission_t, Vector3(wm.pos - m.player.pos).length()])


func _close() -> void:
	if _log and not _act.is_empty():
		LogBatch.out("DEATH CAM off: %s at %.1f s" % [_act["label"], m.mission_t])
	if _test and not _act.is_empty():
		_t_closed += 1
		if _t_closed == 1:
			test_verdict.call_deferred()
	_act = {}
	if vp != null:
		inset.queue_free()
		vp.queue_free()  # (only alive while one is up)
		vp = null
		cam = null
		inset = null
	while not _waiting.is_empty():
		var nxt: Array = _waiting.pop_front()
		var wm: Wingman = nxt[0]
		if is_instance_valid(wm) and (wm.alive or m.mission_t - float(nxt[2]) < 3.0):
			_open(wm, String(nxt[1]))  # (still dying, or only just gone: its last moment)
			break


func _process(dt: float) -> void:
	if _act.is_empty():
		return
	_clock += dt
	var a := _act
	a["t"] = float(a["t"]) + dt
	var wm: Wingman = a["wm"]
	if is_instance_valid(wm):
		a["last"] = wm.pos
		if not wm.alive and float(a["dead_t"]) < 0.0:
			a["dead_t"] = float(a["t"])
	var lost_at: float = maxf(float(a["dead_t"]), MIN_LIVE) if float(a["dead_t"]) >= 0.0 else INF
	if float(a["t"]) > lost_at + TAIL or float(a["t"]) > MAX_T or not m.player.alive:
		_close()
		return
	# A breach inset (BreachScene) has the corner: this one waits under it, not drawn.
	var bs = BreachScene.inst
	var covered: bool = (bs != null and is_instance_valid(bs) and bs._shown != null) or (SoldierInCam.inst != null and SoldierInCam.inst.vp != null)
	var on: bool = m.hud.is_visible_in_tree() and not covered
	inset.visible = on
	if not on:
		return
	# The gun camera: the victim (or where it went down) in frame, following it.
	var at: Vector3 = Game.to_render(a["last"]) + Vector3(0, 9.0, 0)
	var eye: Vector3 = at + (a["dir"] as Vector3) * float(a["dist"]) + Vector3(0, float(a["up"]), 0)
	var g := Terrain.height(eye.x + Game.origin.x, eye.z + Game.origin.z) - Game.origin.y + 3.0
	eye.y = maxf(eye.y, g)
	eye = Terrain.cam_fix(at + Game.origin, eye + Game.origin) - Game.origin
	var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.15
	cam.global_transform = Transform3D(Basis.looking_at((at + j - eye).normalized(), Vector3.UP), eye)
	# 30 Hz, like the cockpit's sensor feeds.
	_frame_t -= dt
	if _frame_t <= 0.0:
		_frame_t += 1.0 / HZ
		if _frame_t < 0.0:
			_frame_t = 1.0 / HZ
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		_t_drawn += 1
	var r := inset_rect()
	_tex.position = r.position
	_tex.size = r.size
	UiScale.fit(vp, r.size, RES)
	if _test:
		_t_shown += 1 if inset.is_visible_in_tree() and r.size.x >= 100.0 and r.end.x <= m.hud.size.x and r.end.y <= m.hud.size.y else 0
		if Game.zoom != null and bool(Game.zoom.shown) and Game.zoom.forced():
			_t_overlap += 1
	if m.shots_dir != "" and not _shot_taken and float(a["t"]) >= 1.6 and DisplayServer.get_name() != "headless":
		_shot_taken = true
		DirAccess.make_dir_recursive_absolute(m.shots_dir)
		var path := "%s/deathcam_%s.png" % [m.shots_dir, String(a["cs"]).to_lower()]
		get_viewport().get_texture().get_image().save_png(path)
		print("DEATH CAM shot ", path)
	var lost := clampf((float(a["t"]) - lost_at) / 0.35, 0.0, 1.0) if lost_at < INF else 0.0
	_mat.set_shader_parameter("t", _clock)
	_mat.set_shader_parameter("lost", lost)
	_mat.set_shader_parameter("noise", 0.16 + 0.2 * clampf(float(a["t"]) - lost_at + 1.0, 0.0, 1.0) if lost_at < INF else 0.16)
	_over.queue_redraw()


## Where BreachScene's inset goes: bottom right, clear of the reticle, the paperdoll and the rifles.
func inset_rect() -> Rect2:
	var sz: Vector2 = m.hud.size
	var w := clampf(sz.x * 0.175, 200.0, 420.0)
	var h := w * 0.75
	return m.hud.inset_place(Rect2(Vector2(sz.x * 0.852 - w, sz.y * 0.885 - h), Vector2(w, h)))


const STATUS := {"laser": "LASER IRRADIATION", "crash": "LOSING ALTITUDE", "grappler": "GRAPPLER-CLASS CONTACT",
	"destroyer": "DESTROYER-CLASS CONTACT", "hit": "MACHINE CRITICAL"}


func _draw_over() -> void:
	if _act.is_empty():
		return
	var a := _act
	var f: Font = Game.font
	var r := inset_rect()
	var dead: bool = float(a["dead_t"]) >= 0.0 and float(a["t"]) >= maxf(float(a["dead_t"]), MIN_LIVE)
	var col := Color(1.0, 0.25, 0.2) if dead else Color(0.55, 0.95, 0.65)
	var dim := Color(col.r, col.g, col.b, 0.55)
	_over.draw_rect(r.grow(2.0), Color(0, 0, 0, 0.6), false, 3.0)
	_over.draw_rect(r, col, false, 1.5)
	var fs := clampi(int(r.size.x / 20.0), 11, 17)
	_over.draw_rect(Rect2(r.position + Vector2(0, -fs - 8), Vector2(r.size.x, fs + 8)), Color(0, 0, 0, 0.65))
	_over.draw_string(f, r.position + Vector2(6, -6), Lang.t("DATALINK - %s" % a["label"]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, fs, col)
	if fmod(_clock, 1.0) < 0.6 and not dead:
		_over.draw_circle(r.position + Vector2(r.size.x - 44, -fs * 0.5 - 4), 4.0, Color(1, 0.15, 0.1))
		_over.draw_string(f, r.position + Vector2(r.size.x - 36, -6), Lang.t("REC"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, Color(1, 0.3, 0.25))
	var tc := float(a["t"])
	_over.draw_string(f, r.position + Vector2(6, fs + 4), "%02d:%05.2f" % [int(tc / 60.0), fmod(tc, 60.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 3, dim)
	var status: String = "SIGNAL LOST" if dead else String(STATUS.get(String(a["kind"]), "MACHINE CRITICAL"))
	if dead or fmod(_clock, 0.8) < 0.55:
		_over.draw_string(f, Vector2(r.position.x, r.end.y - 8), Lang.t(status), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col)


func _exit_tree() -> void:
	if _test:
		test_verdict()
	if inset != null and is_instance_valid(inset):
		inset.queue_free()


## --deathcam-test's verdict (when the first inset has closed, or at the quit): it opened, was on screen in the corner
## with its picture drawn, closed again, and the slaved optics never shared the corner with it.
func test_verdict() -> void:
	if _t_done:
		return
	_t_done = true
	var why: Array = []
	if _t_open == 0:
		why.append("no inset opened")
	if _t_open > 0 and _t_shown < 10:
		why.append("on screen only %d frames" % _t_shown)
	if _t_open > 0 and _t_drawn < 5:
		why.append("its picture drawn only %d times" % _t_drawn)
	if _t_open > 0 and _t_closed == 0:
		why.append("never closed")
	if _t_overlap > 0:
		why.append("the slaved optics feed up with it for %d frames" % _t_overlap)
	LogBatch.out("DEATHCAM TEST %s: %d opened, %d frames on screen, %d renders, %d closed, %d frames shared with the optics feed%s" % [
		"PASS" if why.is_empty() else "FAIL", _t_open, _t_shown, _t_drawn, _t_closed, _t_overlap, "" if why.is_empty() else " (" + "; ".join(why) + ")"])
