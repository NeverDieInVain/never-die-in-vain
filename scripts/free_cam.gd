class_name FreeCam
extends Node
## THE FREE CAMERA (the Developer 2026-11-09: "allow me a free camera mode where I can just move and zoom the camera around, so I
## can spectate the entire fight play out ... or just make the player pilot another autopilot"): any debug scene, F6 on and off.
## WASD move, E / Space up, Q / C down, the mouse looks, the wheel zooms (middle button: back to normal), Shift goes faster (and
## zooms faster). While it's on the story's autopilot flies your machine (a made-up scene with no story: it stands still), so
## nothing waits on you. A debug scene with "spectate": true in its "story" block starts this way, invulnerable, to the mission's end.
## The terrain and the swarm's detail follow the camera while it's on, so the far side of the fight is drawn properly.
##
## A LOST PILOT'S (2026-12-24, the Developer: "free camera, especially for mission builder so players can just watch a battle unfold"):
## while SPECTATING (scripts/spectate.gd) the FREE CAMERA key (KeyBinds "free_camera", F6) goes from the watched cockpit to this
## camera and back (`lost`). It opens behind the TSF you were riding with; click follows it or the next one (right click the one
## before), WASD lets go. The camera only: your lost machine, its input, the autopilot and the HUD's countdown and TAKE OVER prompt
## (TAB, T) are never touched, and it's over when spectating is (Spectate.stop: a new machine, a takeover, the after-action, the
## debrief). Not in PvP (a lost pilot would scout for the living), nor when the host has it off: HOST SETTINGS, carried in the base's
## record like VIEW IN MULTIPLAYER (MpView), as it stood when the session was made; on unless they turned it off.
##
## TEST: --lostcam-test (a lost pilot's: the key, the move, a click, the key again: LOSTCAM lines and a PASS / FAIL);
## --lostcam-stay (the key once, then left alone: a respawn or a takeover has to end it); --lostcam-shot=<png> (windowed, then quits);
## --lostcam-off (the host's setting off, for the session it makes). --freecam-test presses W + Shift for a second and zooms in, FREECAM lines say where it went.

const SPEED := 70.0  # m/s
const FAST := 6.0  # Shift
const SENS := 0.0022  # rad a pixel at the normal zoom
const FOV0 := 70.0
const FOV_MIN := 5.0
const FOV_MAX := 100.0
const CLEAR := 1.5  # m kept over the ground
const MOVE_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_C, KEY_SPACE, KEY_SHIFT]

const RULE := "free_cam"  # (Pilots.server's key: the host's setting)

var m: Node  # main.gd
var on := false
var lost := false  # (a lost pilot's, while spectating: the camera only)
const WatchAlong := preload("res://scripts/watch_along.gd")
var along := false  # (WATCHING WITH A WING, online: scripts/watch_along.gd. My own TSF flies itself and can be hurt; F6 takes it and hands it back)
var want := true  # (along) the camera, not the controls
var _pilot: RefCounted = null  # (along) test_pilot.gd over the story's autopilot
var _reopen := false  # (along) lost while watching: the free camera again once spectating starts
var _quit0 := 0.0
var _auto0 := ""
var _along_f6 := -1.0  # (--watch-f6=S)
var _along_t := 0.0
var _along_log := 0.0
var _ribbon0 := [true, true]  # (what of the route was drawn before a lost pilot's camera hid it)
var _lost_test := ""  # (--lostcam-test / --lostcam-stay)
var _lost_shot := ""
var _lost_t := 0.0
var _lost_step := 0
var _lost_eye := Vector3.ZERO
var _lost_ok := true
var spectating := false  # (the whole mission watched: its end goes to the debrief like a pilot's, not a test run's quit)
var watch := false  # (WATCH OPERATION, the mission builder's: F6 hands you the controls and takes them back; unhurt while watching)
## TAKING OVER (the Developer 2026-12-20: "slotting in to take control of one of the TSFs"): while watching, TAB follows the next TSF
## of the flight (yours first), and F6 on one of your wingmates puts you in its place: you and its pilot trade places, heading,
## speed and propellant (each keeps its own machine, guns and damage), and the controls are yours. WASD lets go of it.
var focus: Object = null  # the TSF the camera follows (the player, or a Wingman), null: free
## A CUSTOM MISSION's test run (scripts/custom_missions/test_run.gd): its map can also send the camera somewhere (go_to) or have it
## follow anything else on the map (track_it: a herd, a tank platoon, a Fort-class), and stop the mission with the camera live.
var run: Node = null
var frozen := false
var _track := Callable()  # () -> where it is now, Vector3.INF once it's gone
var _track_name := ""
const TRACK_BACK := 240.0
const TRACK_UP := 60.0
const FOLLOW_BACK := 75.0
const FOLLOW_UP := 28.0
var eye := Vector3.ZERO  # absolute world
var _yaw := 0.0
var _pitch := 0.0
var _fov := FOV0
var _fov_goal := FOV0
var _pending := false
var _took_auto := false
var _froze := false
var _had_chase := false
var _layer: CanvasLayer
var _hint: Label
var _hint_t := 0.0
var _test := "--freecam-test" in OS.get_cmdline_user_args()
var _test_t := 0.0
var _test_step := 0


func setup(main: Node) -> void:
	m = main
	name = "FreeCam"
	if not Net.late and not JoinRun.joining():
		told = null
	WatchAlong.begins(m)
	along = WatchAlong.live
	if Net.role != "solo":
		LogBatch.out("FREE CAMERA here: %s" % ("on" if refused() == "" else refused()))
	if along:
		watch = true
		_pilot = WatchAlong.pilot_for(m)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--watch-f6="):
			_along_f6 = float(a.substr(11))
		if a == "--lostcam-test" or a == "--lostcam-stay":
			_lost_test = a.substr(10)
		elif a.begins_with("--lostcam-shot="):
			_lost_test = "stay"
			_lost_shot = a.substr(15)
	if Game.debug_flight and m.mission_data.has("sortie_roll"):
		var Ops := load("res://scripts/custom_missions/variant.gd")
		if Ops.flying(m.mission_data) and not (Ops.flying_doc as Dictionary).is_empty():
			process_mode = Node.PROCESS_MODE_ALWAYS  # (the camera moves while the mission's stopped)
			run = load("res://scripts/custom_missions/test_run.gd").new()
			run.setup(self, Ops.flying_doc)
			add_child(run)


## Net.host: the session is made with the host's setting as it stands (saved with the record, as MpView.host_begins).
static func host_begins() -> void:
	Pilots.server[RULE] = bool(Game.get_setting("host", RULE, true)) and not "--lostcam-off" in OS.get_cmdline_user_args()
	LogBatch.out("FREE CAMERA FOR LOST PILOTS: %s for this session (the host's setting)" % ("ON" if Pilots.server[RULE] else "OFF"))


static var told = null  # (a pilot let into a mission already being flown, JoinRun.word: the host's, with no base record to read it in)


## The host's setting for this session (alone: always on).
static func rule_on() -> bool:
	var r = Pilots.server.get(RULE, true) if told == null or Net.role != "client" else told
	return Net.role == "solo" or not (r is bool) or r


## Why a lost pilot can't have it here ("" they can).
func refused() -> String:
	if PvpMatch.wanted(m.mission_data):
		return "NO FREE CAMERA IN PVP"
	return "" if rule_on() else "THE HOST HAS THE FREE CAMERA OFF"


## The autopilot's keys for this tick, on to the test pilot if there's one (main_debug.gd): a test run's, or a watcher's.
func steer(a: Dictionary) -> Dictionary:
	if run != null:
		return run.steer(a)
	if along and on and _pilot != null:
		_pilot.log_.tick(m)
		return _pilot.fly(a)
	return a


## WATCHING WITH A WING, each frame: the camera and the autopilot on whenever my TSF is up and I haven't taken the controls; lost, the
## camera goes with it and comes back as a lost pilot's.
func _along_tick(dt: float) -> void:
	if on and not lost and not m.player.alive:
		stop()
		_reopen = true
		LogBatch.out("WATCHER %s %.1f my TSF is lost" % [Net.role, m.mission_t])
	if _reopen and m.spectate.active and not on:
		_reopen = false
		start_lost()
	if m.player.alive:
		_reopen = false
	if want and not on and not _pending and WatchAlong.ready(m):
		spectate_start()
		LogBatch.out("WATCHER %s %.1f the autopilot has my TSF" % [Net.role, m.mission_t])
	if _along_f6 >= 0.0 and (on or not want) and m.player.alive:
		_along_t += dt
		if _along_t >= _along_f6:
			_along_f6 = 6.0 if want else -1.0
			_along_t = 0.0
			_key_tap("free_camera")
	_along_log -= dt
	if _along_log <= 0.0 and m.shots_dir != "":
		_along_log = 4.0
		var p = m.player
		LogBatch.out("WATCHER %s %.1f camera %s%s controls %s auto '%s' alive %s invuln %s at (%.0f, %.0f) %.0f km/h, damage %.0f, kills %d, following '%s'" % [Net.role, m.mission_t, on, " (lost)" if lost else "",
			p.input_enabled, m.auto_name, p.alive, p.invuln, p.pos.x, p.pos.z, p.speed_kmh(), _hurt(p), int((Game.stats.get(Net.my_slot, {}) as Dictionary).get("kills", 0)), following()])


func _hurt(p) -> float:
	var d := 0.0
	var full: Dictionary = p.full_parts()
	for k in full:
		d += float(full[k]) - float(p.parts.get(k, full[k]))
	return d


## The key while spectating: the watched cockpit to the free camera, and back.
func toggle_lost() -> void:
	if on:
		stop()
	elif refused() != "":
		m.hud.toast(refused(), 2.0)
		LogBatch.out("LOSTCAM refused: %s" % refused())
	else:
		start_lost()


func start_lost() -> void:
	if on or not m.spectate.active:
		return
	on = true
	lost = true
	var cam: Camera3D = m.world_vp.get_camera_3d()
	eye = cam.global_position + Game.origin
	_fov = FOV0
	_fov_goal = FOV0
	_had_chase = m.chase
	m._force_chase = true
	if not m.chase:
		m._toggle_chase()
	_ribbon0 = [m.hud.flight_plan != null and m.hud.flight_plan.visible, m.hud.marker != null and m.hud.marker.visible]
	_ribbons(false)
	follow_watched()
	LogBatch.out("LOSTCAM on, following %s" % m.spectate._cs(m.spectate.target))


## Behind the TSF Spectate has picked (a click; OpTakeover's TAB).
func follow_watched() -> void:
	if not (on and lost) or not Spectate.watchable(m.spectate.target):
		return
	focus = m.spectate.target
	_pitch = -0.25
	_yaw = float(focus.yaw)
	m.spectate._hud_state()


## The scene's own start: the autopilot now (before the story's first beat), the camera once there's a picture.
func spectate_start() -> void:
	spectating = true
	_pending = true
	if m.auto_name == "" or (along and not _took_auto):
		_quit0 = m.quit_at
		_auto0 = m.auto_name  # (a test's own, along)
		m.auto_name = "story"
		_took_auto = true


func _process(dt: float) -> void:
	if along and m.player != null and m.spectate != null:
		_along_tick(dt)
	if _pending and m.mission_t > 0.2 and m.world_vp.get_camera_3d() != null:
		_pending = false
		start()
	if frozen and on and not m.pause_menu.is_open and not BugNote.is_open:
		get_tree().paused = true  # (the pause menu lets the mission go on its way out)
		apply(dt)
		m.terrain_view.follow(eye)


## The mission stopped, the camera free (a test run's STOP).
func freeze(yes: bool) -> void:
	if not on or yes == frozen:
		return
	frozen = yes
	get_tree().paused = yes
	_hint_t = 0.0


func _input(event: InputEvent) -> void:
	if m == null or (m.pause_menu and m.pause_menu.is_open) or (m.comms and m.comms.typing):
		return
	if BugNote.is_open or TypingGuard.active():
		return
	if m.spectate != null and m.spectate.active and (lost or not on):
		if event.is_action_pressed("free_camera"):
			toggle_lost()
			get_viewport().set_input_as_handled()
			return
		if lost and _lost_key(event):
			get_viewport().set_input_as_handled()
			return
		if event.is_action("tactical_map") or event.is_action("weapon_toggle"):
			return  # (the TAKE OVER prompt's, whatever they're bound to)
	if run != null and on and watch and not lost and event is InputEventKey and event.pressed and not event.echo and run.key(event):
		_hint_t = 0.0
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and on and watch and not lost:
		_next_focus()
		get_viewport().set_input_as_handled()
		return
	if along:
		if event.is_action_pressed("free_camera") and m.player.alive and (on or WatchAlong.ready(m)):
			toggle()
			get_viewport().set_input_as_handled()
			return
		if on and not lost and _not_mine(event):
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and (Game.debug_flight or watch):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not on:
		return
	if run != null and run.map_open and not event is InputEventKey:
		return  # (the mouse is the map's)
	if event is InputEventMouseMotion:
		var k := SENS * _fov / FOV0 * (1.0 if event.device == PadInput.DEVICE else Game.mouse_sens)
		_yaw = wrapf(_yaw - event.screen_relative.x * k, -PI, PI)
		_pitch = clampf(_pitch - event.screen_relative.y * k, -1.5, 1.5)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed:
			var step := 0.75 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.9
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_fov_goal = maxf(_fov_goal * step, FOV_MIN)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_fov_goal = minf(_fov_goal / step, FOV_MAX)
			elif event.button_index == MOUSE_BUTTON_MIDDLE:
				_fov_goal = FOV0
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.physical_keycode in MOVE_KEYS:
		if event.pressed and event.physical_keycode != KEY_SHIFT:
			var had := focus != null
			focus = null  # (moving the camera lets go of the TSF it followed)
			_track = Callable()
			if lost and had:
				m.spectate._hud_state()
		get_viewport().set_input_as_handled()


## Watching with a wing: a key of the TSF's, which the autopilot has (getting out, ejecting, the views). The chat, the radio's own sound,
## the menus and the camera's keys go on.
const PASS_KEYS := ["chat", "net_panel", "sys_voice", "music_channel", "music_next", "counters", "controls", "skip_debrief", "restart", "replay", "low_res", "free_camera"]


func _not_mine(event: InputEvent) -> bool:
	if not (event is InputEventKey or event is InputEventMouseButton) or event is InputEventKey and event.physical_keycode in MOVE_KEYS \
			or event is InputEventMouseButton and not event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		return false
	var mine := false
	for a in KeyBinds.defaults():
		if InputMap.has_action(a) and event.is_action(a):
			if a in PASS_KEYS:
				return false
			mine = true
	return mine


## A lost pilot's clicks (the fire keys, as in the cockpit view): the TSF you were with, then the next / the one before. F3 / F4: nothing.
func _lost_key(event: InputEvent) -> bool:
	if event.is_action_pressed("chase_view") or event.is_action_pressed("high_view"):
		return true
	if event is InputEventKey and event.physical_keycode in MOVE_KEYS:
		return false
	var back := event.is_action_pressed("fire_r")
	if not back and not event.is_action_pressed("fire_l"):
		return false
	if focus != null:
		m.spectate.cycle(-1 if back else 1)
	follow_watched()
	return true


## F6: the camera on, or off with the controls yours (watching with a wingmate followed: in its place).
func toggle() -> void:
	if on:
		var who := "YOU"
		if watch and not along and focus is Wingman and not focus.hostile and Spectate.watchable(focus) and m.player.alive:
			who = String(focus.callsign)
			_take_place(focus)
		stop()
		if run != null and watch:
			run.taken(who)
		if along:
			want = false
			m.hud.toast("YOU HAVE THE CONTROLS   [%s] WATCH" % KeyBinds.short("free_camera"), 4.0)
			LogBatch.out("WATCHER %s %.1f I have the controls: input %s auto '%s'" % [Net.role, m.mission_t, m.player.input_enabled, m.auto_name])
	else:
		if along:
			want = true  # (_along_tick starts it, the autopilot with it)
			return
		spectating = spectating or watch
		start()


## The camera to a place on the map, looking at it from the way it looks now.
func go_to(at: Vector2) -> void:
	focus = null
	_track = Callable()
	_pitch = -0.42
	eye = Vector3(at.x, Terrain.ground_top(at.x, at.y), at.y) + Vector3(sin(_yaw), 0.0, cos(_yaw)) * 230.0 + Vector3.UP * 105.0
	eye.y = maxf(eye.y, Terrain.ground_top(eye.x, eye.z) + CLEAR)


## Follow anything on the map. where() -> its place, Vector3.INF once it's gone. A TSF of the flight: as TAB follows it (F6 takes it).
func track_it(what: String, where: Callable) -> void:
	var of: Array = where.get_bound_arguments()
	focus = null
	_track = Callable()
	_pitch = -0.3
	if not of.is_empty() and of[0] is Object and (of[0] == m.player or of[0] is Wingman):
		focus = of[0]
	else:
		_track = where
		_track_name = what
	_hint_t = 0.0


## Who or what the camera follows ("" = nothing).
func following() -> String:
	if focus != null:
		return "your TSF" if focus == m.player else (String(focus.callsign) if focus is Wingman and not along else m.spectate._cs(focus))
	return _track_name if _track.is_valid() else ""


func start() -> void:
	if on:
		return
	on = true
	var cam: Camera3D = m.world_vp.get_camera_3d()
	eye = cam.global_position + Game.origin
	var f := -cam.global_basis.z
	_yaw = atan2(-f.x, -f.z)
	_pitch = asin(clampf(f.y, -1.0, 1.0))
	_fov = FOV0
	_fov_goal = FOV0
	if m.auto_name == "":
		if m.story != null:
			m.auto_name = "story"
			_took_auto = true
		else:
			m.player.input_enabled = false
			_froze = true
	_had_chase = m.chase
	m._force_chase = true
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--freecam-at="):  # (tests: x,y,z,yaw,pitch in degrees, a shot of a place)
			var q := x.substr(13).split(",")
			eye = Vector3(float(q[0]), float(q[1]), float(q[2]))
			_yaw = deg_to_rad(float(q[3]))
			_pitch = deg_to_rad(float(q[4]))
	if along:
		m.player.input_enabled = false  # (the clicks and keys are the camera's; the autopilot's don't go through it)
		_froze = true
	elif watch:
		m.player.invuln = true
	if watch:
		if (run != null or along) and focus == null:
			_next_focus()  # (a test run opens on your TSF, not on whatever the cockpit was facing)
	_ribbons(false)
	_make_hint()
	LogBatch.out("FREECAM on at (%.0f, %.0f, %.0f)" % [eye.x, eye.y, eye.z])


func stop() -> void:
	if not on:
		return
	freeze(false)
	on = false
	focus = null
	_track = Callable()
	spectating = false
	m._force_chase = false
	if m.chase and not _had_chase:
		m._toggle_chase()
	if lost:  # (the camera was all there was)
		lost = false
		if m.hud.flight_plan != null:
			m.hud.flight_plan.visible = _ribbon0[0]
		if m.hud.marker != null:
			m.hud.marker.visible = _ribbon0[1]
		if m.spectate.active:
			m.spectate._seat_model()
			m.spectate._hud_state()
		LogBatch.out("LOSTCAM off")
		return
	if _took_auto:
		_took_auto = false
		m.auto_name = _auto0
		m.quit_at = _quit0  # (the autopilot quits a test run's game after its debrief: never a watcher's)
		m.player.auto = {}
	if _froze:
		_froze = false
		m.player.input_enabled = true
	m.hud.visible = true
	if watch and not along:
		m.player.invuln = "--invuln" in OS.get_cmdline_user_args()  # (your controls, your risk)
	_ribbons(true)
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_hint = null
	LogBatch.out("FREECAM off")


## What the terrain is drawn round while it's on.
func render_pos() -> Vector3:
	return Game.to_render(eye)


## main.gd, after every other camera: the move, the look, the zoom.
func apply(dt: float) -> void:
	dt /= maxf(Engine.time_scale, 0.01)  # (a test run at x4: the camera keeps its own pace)
	if m.hud.results.size() > 0:  # (the mission's over: the debrief, in the normal view)
		stop()
		return
	var cam: Camera3D = m.chase_cam
	if not cam.current:
		return  # (the chase view takes a frame to come up)
	if focus != null and not (is_instance_valid(focus) and ((focus == m.player and not lost) or Spectate.watchable(focus))):
		focus = null
		if lost:
			m.spectate._hud_state()  # (lost too: the camera stays where it was)
	if focus != null:
		# (following: behind it as the mouse turns the view, the camera's height kept over the ground)
		var fp: Vector3 = focus.pos
		var back := Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3(0.0, 0.0, FOLLOW_BACK)
		eye = fp + back + Vector3.UP * FOLLOW_UP
		if Terrain.interior != null:
			eye = Terrain.cam_fix(fp + Vector3(0, 8, 0), eye)
		else:
			eye.y = maxf(eye.y, Terrain.ground_top(eye.x, eye.z) + CLEAR)
	elif _track.is_valid():
		var tp: Vector3 = _track.call()
		if tp == Vector3.INF:
			_track = Callable()  # (gone: the camera stays where it was)
		else:
			eye = tp + Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Vector3(0.0, 0.0, TRACK_BACK) + Vector3.UP * TRACK_UP
			if Terrain.interior != null:
				eye = Terrain.cam_fix(tp + Vector3(0, 6, 0), eye)
			else:
				eye.y = maxf(eye.y, Terrain.ground_top(eye.x, eye.z) + CLEAR)
	var basis_now := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	if focus == null and not _track.is_valid() and not (m.comms and m.comms.typing):
		var wish := Vector3.ZERO
		wish.x = _key(KEY_D) - _key(KEY_A)
		wish.z = _key(KEY_S) - _key(KEY_W)
		var up := maxf(_key(KEY_E), _key(KEY_SPACE)) - maxf(_key(KEY_Q), _key(KEY_C))
		var v := basis_now * wish + Vector3.UP * up
		if v.length() > 1.0:
			v = v.normalized()
		eye += v * SPEED * (FAST if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0) * dt
		var cf := DriftCavern.floor_at(eye.x, eye.z, eye.y) if DriftCavern.on else -INF  # (down in BEACHHEAD's drift cavern: its floor)
		var top := cf if cf > -INF else Terrain.ground_top(eye.x, eye.z)
		if Terrain.interior != null and eye.y < top - 6.0:
			top = Terrain.interior.floor_at(eye)  # (down a Hive already: the tunnel's floor, not back up to the surface)
		eye.y = maxf(eye.y, top + CLEAR)
	_fov = lerpf(_fov, _fov_goal, minf(dt * 10.0, 1.0))
	cam.global_position = render_pos()
	cam.global_basis = basis_now
	cam.fov = _fov
	cam.near = 0.5
	if lost:
		return  # (the HUD stays: the header, the countdown, TAKE OVER)
	m.hud.visible = false
	if m.story != null and m.story.carrier != null and m.story.carrier._hint != null:
		m.story.carrier._hint.visible = false  # (its SPACE / I: SKIP: those are the camera's keys now)
	_hint_tick(dt)
	if _test:
		_test_tick(dt)


## TAB while watching: the next TSF of the flight to follow, yours first.
func _next_focus() -> void:
	var list: Array = [m.player] if m.player.alive else []
	if along:  # (the other players, and the AI: a guest has those as remotes)
		var rem: Array = m.remotes.values().filter(func(r): return Spectate.watchable(r) and int(r.slot) <= Net.MAX_PILOTS)
		rem.sort_custom(func(a, b): return int(a.slot) < int(b.slot))
		list.append_array(rem)
	for w in Game.wing:
		if w is Wingman and not w.hostile and Spectate.watchable(w):
			list.append(w)
	if list.is_empty():
		focus = null
		return
	_track = Callable()
	focus = list[(list.find(focus) + 1) % list.size()]
	_pitch = -0.25
	_yaw = float(focus.yaw)
	_hint_t = 0.0


## F6 on a wingmate while watching: you and its pilot trade places (position, motion, heading, propellant). Each machine
## keeps its own guns and damage; its AI picks up from your old place on its next think.
func _take_place(w) -> void:
	var p = m.player
	var at: Vector3 = p.pos
	var v: Vector3 = p.vel
	var y: float = p.yaw
	var prop: float = p.propellant
	p.pos = w.pos
	p.prev_pos = w.pos
	p.vel = w.vel
	p.yaw = float(w.yaw)
	p.yaw_target = p.yaw
	p.set_noe(bool(w.noe))
	p.propellant = float(w.propellant)
	w.pos = at
	w.vel = v
	w.yaw = y
	w.propellant = prop
	LogBatch.out("FREECAM took %s's place at (%.0f, %.0f, %.0f); it's at yours (%.0f, %.0f, %.0f)" % [String(w.callsign), p.pos.x, p.pos.y, p.pos.z, at.x, at.y, at.z])


func _ribbons(show_them: bool) -> void:  # (the green route ribbon and the waypoint holograms are the pilot's, not a spectator's)
	if m.hud.flight_plan != null:
		m.hud.flight_plan.visible = show_them
	if m.hud.marker != null:
		m.hud.marker.visible = show_them


func _key(k: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


func _make_hint() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_hint = Label.new()
	_hint.position = Vector2(16, 12)
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.85))
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_hint)
	_hint_t = 0.0


func _hint_tick(dt: float) -> void:
	_hint_t -= dt
	if _hint == null or _hint_t > 0.0:
		return
	_hint_t = 0.5
	var t := int(m.mission_t)
	var what := ""
	if m.story != null:
		what = String(m.story.beat.get("objective", "")) if m.hud.op_objs.is_empty() else String(m.hud.objective_text())
	var who := ""
	if following() != "":
		who = "  FOLLOWING %s" % ("YOU" if focus == m.player else following())
	if run != null and watch:
		_hint.visible = not run.map_open
		_hint.text = "TEST RUN  %s%s%s%s\nM map and events   P %s   - + speed   TAB follow a TSF   F6 %s\nWASD move   E/Q up/down   mouse look   wheel zoom   Shift fast" % [
			run.log_.clock(float(m.mission_t)), "  STOPPED" if frozen else ("  x%d" % run.speed if run.speed > 1 else ""), ("  " + what) if what != "" else "", who,
			"go" if frozen else "stop", "take its place" if focus is Wingman and not focus.hostile else "take the controls"]
		return
	if along:
		_hint.text = "T+%d:%02d  %s%s\nWATCHING  WASD move  E/Q up/down  mouse look  wheel zoom  Shift fast  TAB follow a TSF  %s take the controls" % [t / 60, t % 60, what, who, KeyBinds.short("free_camera")]
		return
	_hint.text = "T+%d:%02d  %s%s\n%s  WASD move  E/Q up/down  mouse look  wheel zoom  Shift fast  %s" % [t / 60, t % 60, what, who,
		"WATCHING" if watch else "FREE CAMERA",
		("TAB follow a TSF  F6 take its place" if focus is Wingman and not focus.hostile else "TAB follow a TSF  F6 take the controls") if watch else "F6 off"]


## --lostcam-test / -stay / -shot: from 2 s into spectating (Spectate._fill, every frame of it).
func lost_test(dt: float) -> void:
	if _lost_test == "":
		return
	_lost_t += dt
	var hud_s: Dictionary = m.hud.spectating
	match _lost_step:
		0:
			if _lost_t > 2.0:
				_lost_step = 1
				_lost_t = 0.0
				_key_tap("free_camera")
		1:
			if _lost_t > 1.5:
				if not on:
					_lost_step = 9
					LogBatch.out("LOSTCAM TEST %s: %s" % [Net.role, "REFUSED (%s)" % refused() if refused() != "" else "FAIL, the key did nothing"])
					return
				_lost_check("on, following %s, HUD up %s, header %s, chase cam %s" % [m.spectate._cs(focus) if focus != null else "-", m.hud.visible, str(hud_s.get("free", "?")), m.chase_cam.current],
					focus != null and m.hud.visible and bool(hud_s.get("free", false)) and m.chase_cam.current)
				if _lost_test == "stay":
					_lost_step = 20
					_lost_t = 0.0
					return
				_lost_eye = eye
				_lost_step = 2
				_lost_t = 0.0
				_press(KEY_D, true)
				_press(KEY_SHIFT, true)
		2:
			if _lost_t > 0.8:
				_press(KEY_D, false)
				_press(KEY_SHIFT, false)
				_lost_check("moved %.0f m, let go %s; my machine: alive %s auto '%s' input %s invuln %s" % [eye.distance_to(_lost_eye), focus == null, m.player.alive, m.auto_name, m.player.input_enabled, m.player.invuln],
					eye.distance_to(_lost_eye) > 50.0 and focus == null and not m.player.alive)
				_lost_step = 3
				_lost_t = 0.0
				_key_tap("fire_l")
		3:
			if _lost_t > 0.8:
				_lost_check("a click follows %s" % (m.spectate._cs(focus) if focus != null else "-"), focus != null)
				_lost_step = 4
				_lost_t = 0.0
				_key_tap("free_camera")
		4:
			if _lost_t > 1.5:
				var d: float = m.sensor_cam.global_position.distance_to(Game.to_render(m.spectate.ghost.render_origin()))
				_lost_check("back in %s's cockpit, %.1f m from its eye, chase %s, header %s" % [m.spectate._cs(m.spectate.target), d, m.chase, str(hud_s.get("free", "?"))],
					not on and d < 20.0 and not m.chase and not bool(hud_s.get("free", true)))
				LogBatch.out("LOSTCAM TEST %s: %s" % [Net.role, "PASS" if _lost_ok else "FAIL"])
				_lost_step = 5
				_lost_t = 0.0
		5:
			if _lost_t > 1.0:  # (on again, and left on: the respawn, the takeover or the debrief has to end it)
				_lost_step = 9
				_key_tap("free_camera")
		20:
			if _lost_shot != "" and _lost_t > 2.5:
				_lost_step = 9
				var path := _lost_shot
				await RenderingServer.frame_post_draw
				get_tree().root.get_texture().get_image().save_png(path)
				LogBatch.out("LOSTCAM shot %s" % path)
				get_tree().quit()


func _lost_check(what: String, ok: bool) -> void:
	_lost_ok = _lost_ok and ok
	LogBatch.out("LOSTCAM %s  %s" % ["ok" if ok else "WRONG", what])


func _key_tap(action: String) -> void:
	for down in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)


func _test_tick(dt: float) -> void:
	_test_t += dt
	if _test_step == 0 and _test_t > 1.0:
		_test_step = 1
		LogBatch.out("FREECAM test start: eye (%.1f, %.1f, %.1f) fov %.1f" % [eye.x, eye.y, eye.z, _fov])
		_press(KEY_W, true)
		_press(KEY_SHIFT, true)
		for i in 5:
			var w := InputEventMouseButton.new()
			w.button_index = MOUSE_BUTTON_WHEEL_UP
			w.pressed = true
			Input.parse_input_event(w)
	elif _test_step == 1 and _test_t > 2.0:
		_test_step = 2
		_press(KEY_W, false)
		_press(KEY_SHIFT, false)
		LogBatch.out("FREECAM test moved: eye (%.1f, %.1f, %.1f) fov %.1f (goal %.1f) player at (%.0f, %.0f) auto %s" % [eye.x, eye.y, eye.z, _fov, _fov_goal, m.player.pos.x, m.player.pos.z, str(not m.player.auto.is_empty())])


func _press(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	e.keycode = k as Key
	e.pressed = down
	Input.parse_input_event(e)
