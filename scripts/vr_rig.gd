class_name VrRig
extends Node3D
## VR (docs/VR_CONTROL_SCHEME.md, the Developer 2026-12-06): the cockpit worn as a headset. The cockpit is already
## its own 3D room with the outside world on its screens, so VR is this rig inside it and nothing else changes:
##
##   the headset is the pilot's head (Cockpit.pilot_cam is set to it every frame, so the screens' reprojection, the
##   HUD's markers and everything else that reads the head follow it; the flat view's head motion is not applied);
##   the HUD's whole layer (main.gd) is drawn into hud_vp and shown on a sheet fixed in front of the eyes, laid on
##   pilot_cam's own image plane so its markers still line up;
##   the two controllers are fed into the game's ordinary input actions (no VR branches in the mech or the guns).
##
## Started with the engine switch `--xr-mode on` (PlayVR.bat: no user arguments, so the window stays a normal player
## window), SteamVR running as the OpenXR runtime. Without it OpenXR never starts, live() is false, Cockpit builds no
## rig and the game is exactly as before. Outside a sortie's cockpit the headset is scripts/vr_front.gd's (VrFront: the menus, the
## base, loading), which hands it over (wear / unwear).
## The frame rate is the headset's from launch (scripts/vr_pace.gd): VSYNC and the FPS CAP off, physics ticks matched.
##
## CONTROLS (docs/VR_CONTROL_SCHEME.md; the tables: scripts/vr_controls.gd):
##   left stick            thrust / strafe, as far as it's pushed
##   right stick           sideways: turn the hull (smoothly, or in steps: SETTINGS > HUD & CAMERA > VR TURNING); up / down: climb /
##                         descend. Nothing else moves the hull.
##   grip, held            that hand is on its cockpit stick and POINTS ITS OWN ARM (the Developer 2026-12-06: "point to
##                         aim with independent arms", "aim needs to be independent of cockpit movement, with arms
##                         visibly tracking"): where the controller points, in the hull's frame, is where that arm's gun
##                         points and fires (Weapons.arm_dir), up to ARM_YAW either side and the aim's pitch limits; the
##                         arm on the sensor feed swings there (aim_arms) and a dot marks it (cyan left, amber right).
##                         Let go and the arm stays where it was left.
##   grip, over a shoulder that side's sword, drawn and put back; held, the blade goes where the hand goes (scripts/vr_swords.gd)
##   triggers              fire_l / fire_r (each hand its own gun, as LMB / RMB)
##   A hard dash (held, with a direction), B boost, X reload (held: the pauldron racks), Y flight mode (NOE)
##   a stick clicked and held: its THUMB PAD, four choices in front of the eyes (scripts/vr_pad.gd)
##   both sticks clicked   recentre the seat on where the head is now
##   a free hand (grip let go) presses the consoles' keys with its fingertip, each one's name over the finger as it gets near
##                         (LORE: VrControls.DECK; CLASSIC: the pods' switches)
##   SELF DESTRUCT         its key held SD_HOLD s: the cover; again inside the confirm time: armed; again while it counts:
##                         stood down (LastResort.press_sd / abort_sd)
##   EJECT                 both hands on the two eject handles low beside the seat (grip held at each), then a yank up inside
##                         YANK_S (LastResort.press_eject)
## The quick list (scripts/quick_menu.gd) and the radio wheel take the right stick, A and B while they're up. Out of the seat (a
## pod, on foot, dead, the debrief): _out_inputs. The game menu, in the headset: scripts/vr_menu.gd.
##
## THE COCKPIT IS LORE BY DEFAULT IN VR (the Developer 2026-12-23), real size, its world seen past everything: Game.vr_sel.
##
## THE PILOT'S ARMS: a tracked hand that is free, or on an eject handle, is where the pilot's own hand goes, its index fingertip
## on the poke point (TIP); a gripped hand stays on its stick. CLASSIC: CockpitDress._update_hands asks hand_target; LORE: _rig_hands
## hands them to the Type-92 (assets/cockpit/type92.gd vr_mode). The cyan blocks go once the arms follow; the fingertip nub
## stays as the true poke point.
##
## TEST: --vr-dry builds the rig with no headset (a plain camera at the seat, dead controllers): script errors only.
## --vr-poke=<switch>[,...] pokes those 3 s in, a second apart ("eject": the yank); VR POKE lines say what each did.
## --vr-hands (with --vr-dry) holds two pretend tracked hands out over the pods, so the arms' following runs.
## --vr-do=<script> (with --vr-dry): pretend controllers, moved and pressed on a timetable (scripts/vr_fake.gd).

const SCALE := 1.5  # virtual metres per real metre: the CLASSIC cockpit was laid out for a flat view (the sticks 1 m under the eyes); --vr-scale=
const SCALE_LORE := 1.0  # .. LORE's was modelled at its real size round a real pilot
const FOV := 85.0  # degrees, top to bottom: the head camera's (the HUD sheet and the main sensor's fit cover this)
const FOV_LORE := 62.0  # .. LORE: the HUD's corners 47 degrees out, inside what each of a Quest 3's eyes sees (85 put them at 58, past it)
## The main sensor's picture is fitted to what the headset sees, not to the head camera (Cockpit._fit_main): the half
## angles' tangents, sideways and up / down (60 and 55 degrees: a Quest 3's eyes with a margin), the widest fit allowed
## before the screens fall back to CLASSIC, and how far the head may be from the seat's eye point first (virtual m).
const SEE_TAN := Vector2(1.73, 1.43)
const SEE_TAN_MAX := 2.6
const HEAD_MAX := 0.9
const HUD_DIST := 2.0  # m (virtual): the HUD sheet's distance from the eyes
const HUD_DIST_LORE := 12.0  # .. LORE: out where the world is, so the eyes needn't cross to read a mark on something a kilometre off (the camera's far plane is 20)
const DOT_LORE := 14.0  # m: .. and the aim dots
const STICK_ON := 0.2  # the left stick past this: moving that way, by how far it's pushed
const TURN_DEAD := 0.15
const TURN_RATE := 1.6  # rad/s asked of the hull with the right stick hard over
const CLIMB_ON := 0.5  # the right stick up / down past this: climb / descend held
const ARM_YAW := deg_to_rad(60.0)  # an arm's reach either side of the hull's nose
const ARM_EASE := 25.0  # 1/s: an arm onto its hand's line (takes the tremor out)
const DOT_DIST := 2.0  # m (virtual): an aim dot's distance where its line meets no screen
const DOT_K := 0.004  # an aim dot's radius per metre from the seat (the ball is 1 m across at scale 1)
const PULL := 0.5  # a trigger or a grip past this is held
const TIP := Vector3(0.0, 0.0, -0.03)  # real m: the fingertip, just ahead of the controller's aim pose (its nose)
const POKE_R := 0.03  # m (virtual): a fingertip this near a switch's middle, across its panel
const POKE_UP := 0.035  # m above the panel: a poke begins
const POKE_DOWN := 0.06  # m under it: still that poke
const POKE_GAP_MS := 450  # the same switch again no sooner
const HANDLE_R := 0.25  # m (virtual): a grip this near an eject handle takes it
const HANDLE_R_LORE := 0.16
const HANDLES_LORE := Vector3(0.50, -0.70, -0.15)  # (right; the left mirrored) m from the eyes: low outside the console arms, where no hand rests
const YANK := 0.12  # real m: both handles lifted this far ejects
const YANK_S := 1.5  # s: .. this soon after the second hand took hold (hands that only happen to be there never do)
const SD_HOLD := 0.6  # s: the self-destruct's key wants the finger kept on it
const KEY_DOWN := 0.006  # m over a LORE key's top: pressed ..
const KEY_UP := 0.022  # .. and let go
const KEY_NEAR := 0.09  # m over the deck: its keys' names come up over the fingertip
const KEY_R := 0.027  # m from a key's middle
const TAP_S := 0.1  # s: a tapped action is down this long
const RACK_HOLD := 0.3  # s: X held: the pauldron racks (their seeker locks while it's held)
const REPEAT_S := 0.22  # s: the quick list's steps with the stick held over
const STEP_BACK := 0.35  # a turn in steps: the stick back under this before the next
## The beams' and tracers' width floor (a far one still a few pixels wide) scaled down in VR: the main sensor's view is about
## twice as wide on the same pixels and fills the eye, so the flat floor drew them several times thicker (the Developer
## 2026-12-06: 'laser beams being 5x wider, tracers being wide'). Their true width up close is unchanged.
const PX_FLOOR_K := 0.3
const PERF_S := 5.0  # s: a VR PERF line in the log this often (the headset's frame rate and what it spends)

var cockpit: Cockpit
var inside := true  # (Main._sync_views) the view is from the seat, not a camera outside
var world_size := Vector2i.ZERO  # (Main's graphics) the world view's pixels as set
var lore := false
var pad: VrPad
var menu: VrMenu
var swords: VrSwords
var fake: VrFake  # --vr-do
var _perf_t := 0.0
var origin: XROrigin3D
var cam: XRCamera3D
var hands: Array[XRController3D] = []
var hud_vp: SubViewport  # main.gd puts its HUD layer in here
var _sheet: MeshInstance3D
var _marks: Array[MeshInstance3D] = []
var _names: Array[Label3D] = []  # each fingertip's: the key it's near
var _held := {}  # action -> bool: what this rig is holding down
var _moves := {}  # the left stick's actions that are down
var _gripped: Array[bool] = [false, false]
var _dir: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]  # each arm's aim, the hull's frame
var _dots: Array[MeshInstance3D] = []
var _btn := {}  # button -> down last frame
static var me: VrRig  # the cockpit's rig there is (VrFront asks)
var worn := false  # it has the headset (VrFront gives and takes it)
var _centred := false
var _clicked := false
var _live := false
var _boost_ev: InputEventJoypadButton
var _poke_in: Array[String] = ["", ""]  # the switch each fingertip is on
var _poke_at := {}  # switch -> ticks (ms) of its last poke
var _near: Array[int] = [-1, -1]  # the LORE key each fingertip is over (its side * 10 + its number)
var _name_t: Array[float] = [0.0, 0.0]
var _sd_t := -1.0  # s the self-destruct's key has been held (under 0: it isn't)
var _tap_a: Array[StringName] = []  # actions tapped, to let go ..
var _tap_t: Array[float] = []  # .. in this long
var _on_handle: Array[int] = [-1, -1]  # the eject handle each hand holds
var _yank_y: Array[float] = [0.0, 0.0]  # each hand's height as it took its handle
var _yank_t := 0.0
var _yanked := false
var _bars: Array[MeshInstance3D] = []  # LORE: the eject handles
var _test_pokes: Array = []  # --vr-poke: [at, switch] still to do
var _t := 0.0
var _fake_hands := false  # --vr-hands
var _arms := false  # the pilot's arms are following (the blocks hidden)
var _x_t := -1.0  # s X has been down (under 0: it isn't, or it's done its job)
var _step_ready := true
var _rep := 0.0
var _map_on := false
var _was_ui := false
var _was_seated := true
var _seat_ok := true
var _trauma := 0.0
var _t92: Node3D  # (LORE: the pilot and consoles, assets/cockpit/type92.gd)
var _fake_on := false
var _tall := 0.0  # the sheet's height, 0: fitted to the head camera
var _gone: Array[Node3D] = []  # the cockpit's pieces taken away with the pilot (_room)


static func live() -> bool:
	var x := XRServer.find_interface("OpenXR")
	return x != null and x.is_initialized()


## This launch's VR switches, to start the game again with (the engine takes them out of what a script sees): MODS' restart.
static func launch_args() -> PackedStringArray:
	return PackedStringArray(["--xr-mode", "on", "--fullscreen"]) if live() else PackedStringArray()


static func wanted() -> bool:
	return live() or OS.get_cmdline_user_args().has("--vr-dry")


static func scale_now() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vr-scale="):
			return maxf(float(a.substr(11)), 0.2)
	return SCALE_LORE if CockpitLore.on() else SCALE


## Before it goes into the tree (Cockpit.setup): the rig's own nodes.
func setup(ck: Cockpit) -> void:
	cockpit = ck
	Game.vr_on = true
	lore = CockpitLore.on()
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the head and the hands go on while the game's paused)
	var k := scale_now()
	origin = XROrigin3D.new()
	origin.world_scale = k
	add_child(origin)
	cam = XRCamera3D.new()
	cam.near = 0.03
	cam.far = 20.0
	origin.add_child(cam)
	var mark_mat := StandardMaterial3D.new()
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark_mat.albedo_color = Color(0.45, 0.85, 1.0)
	for i in 2:
		var h := XRController3D.new()
		h.tracker = &"left_hand" if i == 0 else &"right_hand"
		# (the "default" pose, as the first headset runs used: an "aim" pose never tracked on SteamVR 2026-12-06, the log said)
		origin.add_child(h)
		hands.append(h)
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.03, 0.11) * k
		var mark := MeshInstance3D.new()
		mark.mesh = box
		mark.material_override = mark_mat
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.add_child(mark)
		_marks.append(mark)
		var nub_box := BoxMesh.new()
		nub_box.size = Vector3(0.008, 0.008, 0.03) * k
		var nub := MeshInstance3D.new()  # (the fingertip: its far end is TIP)
		nub.mesh = nub_box
		nub.material_override = mark_mat
		nub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nub.position = (TIP + Vector3(0, 0, 0.015)) * k
		mark.add_child(nub)
	for i in 2:
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.albedo_color = Color(0.45, 0.85, 1.0) if i == 0 else Color(1.0, 0.68, 0.2)
		dm.no_depth_test = true
		dm.render_priority = 101
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 8
		ball.rings = 4
		var dot := MeshInstance3D.new()
		dot.mesh = ball
		dot.material_override = dm
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dot)
		_dots.append(dot)
	hud_vp = SubViewport.new()
	hud_vp.transparent_bg = true
	hud_vp.disable_3d = true
	hud_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	hud_vp.size = Vector2i(1920, 1080)  # (_fit_sheet: the window's, each frame)
	add_child(hud_vp)
	var sheet_mat := StandardMaterial3D.new()
	sheet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sheet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheet_mat.albedo_texture = hud_vp.get_texture()
	sheet_mat.no_depth_test = true
	sheet_mat.render_priority = 100
	sheet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sheet = MeshInstance3D.new()
	_sheet.mesh = QuadMesh.new()
	_sheet.material_override = sheet_mat
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.position = Vector3(0, 0, -_hud_dist())
	cam.add_child(_sheet)
	for i in 2:
		var l := Label3D.new()
		l.no_depth_test = true
		l.render_priority = 110
		l.outline_render_priority = 109
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 40
		l.outline_size = 12
		l.pixel_size = 0.0005 * k
		l.modulate = VrPad.CYAN
		l.outline_modulate = Color(0.0, 0.06, 0.08, 0.85)
		l.visible = false
		add_child(l)
		_names.append(l)
	if lore:
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.85, 0.62, 0.08)
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bar := BoxMesh.new()
		bar.size = Vector3(0.035, 0.035, 0.15)
		for i in 2:
			var b := MeshInstance3D.new()
			b.mesh = bar
			b.material_override = bm
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b.position = _handle_at(i)
			add_child(b)
			_bars.append(b)
	pad = VrPad.new()
	pad.setup(k)
	cam.add_child(pad)
	menu = VrMenu.new()
	menu.setup(self)
	add_child(menu)
	swords = VrSwords.new()
	swords.setup(self)
	ck.pilot_cam.current = false
	cam.current = true


func _ready() -> void:
	me = self
	VrFront.start(Game)  # (there since launch, unless OpenXR came up late)
	_live = live()
	fake = VrFake.parse()
	if fake != null:
		fake.rig = self
	if OS.get_cmdline_user_args().has("--vr-hands"):
		_fake_hands = true
		for i in 2:
			hands[i].position = Vector3(-0.4 if i == 0 else 0.4, -0.75, -0.75)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vr-poke="):
			var at := 3.0
			for n in a.substr(10).split(",", false):
				_test_pokes.append([at, n])
				at += 1.0
	if InputMap.has_action(&"boost"):
		# (PilotMech._held believes "boost" only while something bound to it is down: a pad button counts)
		_boost_ev = InputEventJoypadButton.new()
		_boost_ev.device = 7
		_boost_ev.button_index = JOY_BUTTON_MISC1
		InputMap.action_add_event(&"boost", _boost_ev)
	if not _live:
		return
	var w := get_window()
	if w.mode != Window.MODE_FULLSCREEN and w.mode != Window.MODE_EXCLUSIVE_FULLSCREEN:
		w.mode = Window.MODE_FULLSCREEN  # (the Developer 2026-12-06: "make sure the VR version is launched fullscreen"; PlayVR.bat asks the engine for it too)
	VrPace.start(Game)  # (VSYNC and the FPS CAP off, the ticks matched: done at launch already, unless OpenXR came up late)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var x := XRServer.find_interface("OpenXR")
	if x.has_signal(&"pose_recentered"):
		x.connect(&"pose_recentered", func(): if worn: recentre())
	print("VR: on, scale %.2f" % scale_now())


## The headset's here now (VrFront._give). seat: the front end's own origin, recentred there: forward stays forward (null: not
## recentred yet, the first head pose does it).
func wear(seat: Variant) -> void:
	worn = true
	if seat != null:
		var s: Transform3D = seat
		origin.transform = Transform3D(s.basis, s.origin * origin.world_scale)
		_centred = true
	origin.current = true
	cam.make_current()
	for k: StringName in [&"a", &"b", &"x", &"y", &"m", &"lc", &"rc"]:
		_btn[k] = true  # (a button still down from the menus isn't a press)
	_was_ui = true
	if _live:
		get_viewport().use_xr = true
		UiScale.refresh(get_tree())  # (1:1 on the sheet)
		RenderingServer.global_shader_parameter_set(&"px_floor_k", PX_FLOOR_K)


## .. and gone again (VrFront._take).
func unwear(leaving := false) -> void:
	worn = false
	if not leaving:
		_let_go()
	origin.current = false
	if _live and is_inside_tree():
		get_viewport().use_xr = false
		UiScale.refresh(get_tree())
		RenderingServer.global_shader_parameter_set(&"px_floor_k", 1.0)


func centred() -> bool:
	return _centred


## The orbital drop plays over the whole window: a picture to watch, not a cockpit to sit in (VrFront shows it).
func flat_show() -> bool:
	var m := cockpit.get_parent()
	var st = m.get("story") if m != null else null
	return st != null and st.orbital != null and is_instance_valid(st.orbital) and st.orbital.dive != null and is_instance_valid(st.orbital.dive)


## What the sheet's pointer is measured in.
func px() -> Vector2:
	return Vector2(hud_vp.size)


func _exit_tree() -> void:
	for a: StringName in _held:
		if _held[a] and InputMap.has_action(a):
			Input.action_release(a)
	_held.clear()
	for a: StringName in _moves:
		Input.action_release(a)
	_moves.clear()
	swords.off()
	VrControls.seated = true
	if Game.weapons != null:
		Game.weapons.arm_dir[0] = Vector3.ZERO
		Game.weapons.arm_dir[1] = Vector3.ZERO
	if _boost_ev != null and InputMap.has_action(&"boost"):
		InputMap.action_erase_event(&"boost", _boost_ev)
	if VrFront.me != null and is_instance_valid(VrFront.me) and VrFront.me.is_inside_tree():
		VrFront.me.rig_gone()  # (takes the headset over, use_xr and all: unwear)
	if me == self:
		me = null


## Every PERF_S s: the frame rate against the headset's, the CPU's process and physics time, the GPU's time for the
## headset's two eyes (the cockpit room) and for the world view, and their sizes. For finding what holds VR down.
func _perf(dt: float) -> void:
	_perf_t += dt
	if _perf_t < PERF_S:
		return
	_perf_t = 0.0
	var x := XRServer.primary_interface
	var hz := 0.0
	var eye := Vector2.ZERO
	if x != null:
		eye = x.get_render_target_size()
		if x is OpenXRInterface:
			hz = (x as OpenXRInterface).display_refresh_rate
	var wvp: Viewport = (cockpit.feeds[0]["cam"] as Camera3D).get_viewport() if not cockpit.feeds.is_empty() else null
	var wgpu := -1.0
	var wsz := Vector2i.ZERO
	if wvp != null:
		RenderingServer.viewport_set_measure_render_time(wvp.get_viewport_rid(), true)
		wgpu = RenderingServer.viewport_get_measured_render_time_gpu(wvp.get_viewport_rid())
		wsz = Vector2i(wvp.get_visible_rect().size)
	if hz <= 0.0:
		hz = VrPace.headset_hz  # (SteamVR: no refresh-rate extension, the rate VrPace measured)
	print("VR PERF fps %d (headset %.0f Hz, ticks %d)  cpu process %.1f ms physics %.1f ms  gpu eyes %.1f ms (%dx%d each)  gpu world %.1f ms (%dx%d)  frame cpu %.1f ms" % [
		Engine.get_frames_per_second(), hz, Engine.physics_ticks_per_second, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), eye.x, eye.y, wgpu, wsz.x, wsz.y,
		RenderingServer.get_frame_setup_time_cpu()])


## The seat put under the head as it is now, facing the front screen.
func recentre() -> void:
	var e := cam.transform
	var b := Basis(Vector3.UP, -e.basis.get_euler().y)
	origin.transform = Transform3D(b, -(b * e.origin))
	_centred = true


## Cockpit.update, after the flat view's head is worked out: the headset's instead.
func head(c: Camera3D) -> void:
	if not _centred and cam.position != Vector3.ZERO:
		recentre()
	c.transform = origin.transform * cam.transform
	c.fov = FOV_LORE if lore else FOV
	if c.current:
		cam.make_current()


## Whether hand i (0 left, 1 right) is really being tracked.
func tracked(i: int) -> bool:
	return _fake_hands or fake != null or hands[i].get_has_tracking_data()


## Where the pilot's own hand i belongs (cockpit space, CockpitDress's hand frame: fingers along -z, thumb up y, the
## palm inboard), or null for "on its stick". `s`: -1 left, 1 right.
func hand_target(i: int, s: float) -> Variant:
	if _gripped[i] and _on_handle[i] < 0:
		return null
	var hx := origin.transform * hands[i].transform
	var b := hx.basis.orthonormalized()
	if _on_handle[i] >= 0:
		return Transform3D(b, hx.origin - b * Vector3(s * 0.03, 0.02, -0.02))  # (the palm round the handle)
	return Transform3D(b, hx * (TIP * origin.world_scale) - b * Vector3(s * 0.05, CockpitDress.FINGER_Y[0], -0.13))  # (the index fingertip on the poke point)


## A fist (on an eject handle) rather than a pointing finger.
func hand_fist(i: int) -> bool:
	return _on_handle[i] >= 0


func _process(dt: float) -> void:
	if dt <= 0.0 or not worn:
		return
	_t += dt
	var m0 := cockpit.get_parent()
	if fake != null:
		if _t > 0.5 and not _fake_on:
			_fake_on = true
			m0.player.input_enabled = true  # (a run by flags starts with the player's controls off)
		fake.tick(_t)
		for i in 2:
			hands[i].transform = Transform3D(fake.xf(i).basis, fake.xf(i).origin * origin.world_scale)
	_fit_sheet()
	if _live:
		_perf(dt)
	var m := cockpit.get_parent()
	if m == null or m.get("player") == null:
		return
	_seat_ok = m.player.alive and m.player.phase == "mech" and m.hud != null and m.hud.results.is_empty()
	var flying := seated()  # (from a camera outside too: the same sticks and buttons, only the hands have nothing to reach for)
	if VrControls.seated != flying:
		VrControls.seated = flying
		KeyBinds.bump()  # (the hints on screen: this side's words)
	_fit_world(m)
	if get_tree().paused:
		cockpit.vr_still()  # (the outside picture turned with the head all the same)
	if not _arms and cockpit.dress != null and (tracked(0) or tracked(1)):
		_arms = true
		for mk in _marks:
			mk.mesh = null  # (the nub, its child, stays)
	menu.tick(dt, m)
	if not is_inside_tree():
		return
	_room(m)
	_taps_up(dt)
	_test_poke()
	_recentring()
	if menu.up:
		_let_go()
		_hand_look(dt, m, true)
		_rig_hands()
		return
	_felt(m)
	if flying:
		_seat_inputs(dt, m)
	else:
		_out_inputs(m)
	_hand_look(dt, m, not flying)
	swords.process(dt, m)
	_rig_hands()
	_yank(dt)


## Dead, and the black down (or watching someone else): the cockpit goes, wreck and all, leaving the sheet in the dark. The black is on the
## sheet, which stands 3 m off by then and is drawn over everything: the crushed plates and the strut stayed round it, a few cm from the eyes,
## nearer than the picture drawn over them, which no pair of eyes can put together.
func _room(m: Node) -> void:
	var hc := HatchCam.inst
	if CockpitDeath.covered() or hc != null and is_instance_valid(hc) and hc._black_t >= 0.0 or not inside and not m.player.alive:
		for c in cockpit.get_children():
			if c is Node3D and c != self and (c as Node3D).visible:
				(c as Node3D).visible = false
				_gone.append(c)
	elif not _gone.is_empty():
		for c in _gone:
			if is_instance_valid(c):
				c.visible = true
		_gone.clear()


## The player's in the machine's seat with the sortie on (not out of it, dead, or at the debrief).
func seated() -> bool:
	return _seat_ok


## TEST (VrFake's note=): how things stand.
func say() -> String:
	var m := cockpit.get_parent()
	var o := "%s cockpit, %s HUD (monitor's: %s, %s), %s%s" % [Game.gfx_pick("cklayout"), Game.gfx_pick("hudstyle"), Game.gfx_sel.get("cklayout"), Game.gfx_sel.get("hudstyle"),
		"seated" if seated() else "out", "" if inside else ", outside view"]
	var on: Array = _held.keys().filter(func(a): return _held[a]) + _moves.keys()
	o += "; held %s" % [on]
	if PadInput.me != null and PadInput.me.quick.visible:
		o += "; list %s" % PadInput.me.quick.picked()
	if RadioWheel.live != null and RadioWheel.live.step != 0:
		o += "; wheel %d" % RadioWheel.live.step
	o += "; pad %d map %s menu %s" % [pad.side, _map_on, menu.up]
	if menu.up:
		var hv := get_tree().root.gui_get_hovered_control()
		o += " at %s on %s" % [menu.at, (hv.text if hv is Button else hv.get_class()) if hv != null else "nothing"]
	o += "; fires %.0f" % m.last_resort.sd_t if m.get("last_resort") != null else ""
	o += "; hull %.0f deg %.0f km/h" % [rad_to_deg(m.player.basis().get_euler().y), m.player.vel.length() * 3.6]
	var w = m.weapons
	if w != null:
		o += "; arms %.0f %.0f deg" % [rad_to_deg(atan2(w.arm_dir[0].x, -w.arm_dir[0].z)), rad_to_deg(atan2(w.arm_dir[1].x, -w.arm_dir[1].z))]
	if m.sword != null:
		var s: SwordCqb = m.sword
		o += "; swords L %s R %s (%s, %s) hits %d kills %d, guns on hips %s" % [swords.has(0), swords.has(1), s.act, s.act2, s.hits, s.kills, s.model.holster_arm]
	return o


# --- the controllers, read (or the pretend ones) ---

func axis(i: int, n: StringName) -> float:
	return float(fake.val[i].get(n, 0.0)) if fake != null else hands[i].get_float(n)


func down(i: int, n: StringName) -> bool:
	return float(fake.val[i].get(n, 0.0)) > 0.5 if fake != null else hands[i].is_button_pressed(n)


func stick(i: int) -> Vector2:
	return fake.stick[i] if fake != null else hands[i].get_vector2(&"primary")


## A controller, cockpit space.
func hand_xf(i: int) -> Transform3D:
	return origin.transform * hands[i].transform


func buzz(i: int, amp: float, secs: float) -> void:
	hands[i].trigger_haptic_pulse(&"haptic", 0.0, amp, secs, 0.0)


## True as a button goes down.
func _edge(key: StringName, now: bool) -> bool:
	var was := bool(_btn.get(key, false))
	_btn[key] = now
	return now and not was


# --- in the seat ---

func _seat_inputs(dt: float, m: Node) -> void:
	var quick: QuickMenu = PadInput.me.quick if PadInput.me != null else null
	var wheel: RadioWheel = RadioWheel.live
	var listing := quick != null and quick.visible
	var wheeling := wheel != null and wheel.step != 0
	var ls := stick(0)
	var rs := stick(1)
	_pads(ls, rs, m)
	_move(ls if pad.side != 0 else Vector2.ZERO)
	_ev(&"fire_l", axis(0, &"trigger") > PULL and _dot_wanted(0, m))  # (a hand with a blade in it has no trigger, but its side's pintle)
	_ev(&"fire_r", axis(1, &"trigger") > PULL and _dot_wanted(1, m))
	var a := down(1, &"ax_button")
	var b := down(1, &"by_button")
	var a_hit := _edge(&"a", a)
	var b_hit := _edge(&"b", b)
	var ui := listing or wheeling
	if ui:
		_was_ui = true  # (A, B and the stick stay the list's till they're let go: the A that picked isn't a dash too)
		if wheeling:
			if rs.length() > 0.5:
				wheel.point(Vector2(rs.x, -rs.y))
			if a_hit:
				wheel.pad(0)
			elif b_hit:
				wheel.pad_back()
		else:
			_list_step(dt, quick, rs)
			if a_hit:
				if quick.picked() == "vr_menu":
					quick.close()
					_press("menu")
				else:
					quick.press(JOY_BUTTON_A)
			elif b_hit:
				quick.close()
	elif _was_ui and (a or b or rs.length() > STEP_BACK):
		pass
	else:
		_was_ui = false
	var fly := not ui and not _was_ui and pad.side != 1
	_ev(&"jump", fly and rs.y > CLIMB_ON)
	_act(&"descend", fly and rs.y < -CLIMB_ON)
	_act(&"dodge", fly and a)
	_act(&"boost", fly and b)
	_turn(dt, rs.x if fly else 0.0)
	# X: reload on a press; held, the pauldron racks (where there are any), and then a tap is the reload
	var x := down(0, &"ax_button")
	var racks: bool = m.weapons != null and m.weapons.pauldron != null
	if _edge(&"x", x):
		if racks:
			_x_t = 0.0
		else:
			_tap(&"reload")
	elif x and _x_t >= 0.0:
		_x_t += dt
	if _x_t >= 0.0 and not x:
		if _x_t < RACK_HOLD:
			_tap(&"reload")
		_x_t = -1.0
	_ev(&"rack_fire", _x_t >= RACK_HOLD)
	if _edge(&"y", down(0, &"by_button")):
		_tap(&"stance")
	if _edge(&"m", down(0, &"menu_button") or down(1, &"menu_button")):
		_press("menu")  # (where the runtime lets the game have it; the right console's key and the quick list have it always)
	if _map_on and not (m.hud.tac != null and m.hud.tac._allowed()):
		_map(false)


## The thumb pads: a stick clicked.
func _pads(ls: Vector2, rs: Vector2, m: Node) -> void:
	var lc := down(0, &"primary_click")
	var rc := down(1, &"primary_click")
	var le := _edge(&"lc", lc)
	var re := _edge(&"rc", rc)
	if lc and rc:
		pad.close(true)
		return
	if le and pad.open(0, ls, m) or re and pad.open(1, rs, m):
		buzz(pad.side, 0.3, 0.02)
	elif pad.side >= 0:
		if (lc if pad.side == 0 else rc):
			if pad.point(ls if pad.side == 0 else rs) and pad.pick >= 0:
				buzz(pad.side, 0.4, 0.02)
		else:
			var i := pad.side
			var n := pad.close()
			_was_ui = _was_ui or i == 1  # (the right stick's still over: no turn or climb out of it)
			if n != "":
				buzz(i, 0.6, 0.04)
				_press(n)


func _list_step(dt: float, quick: QuickMenu, rs: Vector2) -> void:
	_rep -= dt
	if rs.length() < STEP_BACK:
		_rep = 0.0
	elif rs.length() > 0.6 and _rep <= 0.0:
		_rep = REPEAT_S
		if absf(rs.y) >= absf(rs.x):
			quick.press(JOY_BUTTON_DPAD_UP if rs.y > 0.0 else JOY_BUTTON_DPAD_DOWN)
		else:
			quick.press(JOY_BUTTON_DPAD_RIGHT if rs.x > 0.0 else JOY_BUTTON_DPAD_LEFT)
		buzz(1, 0.2, 0.015)


## The left stick: the four ways, by how far it's over.
func _move(v: Vector2) -> void:
	_way(&"right", v.x)
	_way(&"left", -v.x)
	_way(&"fwd", v.y)
	_way(&"back", -v.y)


func _way(a: StringName, v: float) -> void:
	if v > STICK_ON:
		Input.action_press(a, clampf((v - STICK_ON) / (0.9 - STICK_ON), 0.05, 1.0))
		_moves[a] = true
	elif _moves.has(a):
		_moves.erase(a)
		Input.action_release(a)


## The hull asked round by the right stick: smoothly, or VR TURNING's step a flick (Game.vr_step degrees).
func _turn(dt: float, x: float) -> void:
	var turn := 0.0  # rad, right
	if Game.vr_step > 0:
		if absf(x) < STEP_BACK:
			_step_ready = true
		elif absf(x) > 0.6 and _step_ready:
			_step_ready = false
			turn = signf(x) * deg_to_rad(Game.vr_step)
	elif absf(x) > TURN_DEAD:
		turn = signf(x) * (absf(x) - TURN_DEAD) / (1.0 - TURN_DEAD) * TURN_RATE * dt
	if turn == 0.0:
		return
	var ev := InputEventMouseMotion.new()  # (as the mouse moved sideways: it follows at its own rate)
	ev.device = PadInput.DEVICE
	ev.relative = Vector2(turn / PilotMech.MOUSE_SENS, 0.0)
	ev.screen_relative = ev.relative
	ev.position = get_tree().root.get_visible_rect().size * 0.5  # (as PadInput's: clear of the panels in the corners)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


# --- out of it: the pod, on foot, a camera outside, dead, the debrief ---

func _out_inputs(m: Node) -> void:
	pad.close(true)
	if PadInput.me != null and PadInput.me.quick.visible:
		PadInput.me.quick.close()
	_map(false)
	_x_t = -1.0
	_was_ui = true  # (back in the seat: nothing still held does anything)
	_act(&"dodge", false)
	_ev(&"rack_fire", false)
	var over: bool = not m.player.alive or not m.hud.results.is_empty()
	var ls := stick(0)
	var rs := stick(1)
	_move(Vector2.ZERO if over else ls)
	_ev(&"fire_l", axis(0, &"trigger") > PULL)
	_ev(&"fire_r", axis(1, &"trigger") > PULL)
	_act(&"stance", not over and axis(0, &"grip") > PULL)
	_act(&"boost", not over and axis(1, &"grip") > PULL)
	_act(&"descend", not over and rs.y < -CLIMB_ON)
	var a := down(1, &"ax_button")
	_ev(&"jump", a or (not over and rs.y > CLIMB_ON))
	if _edge(&"a", a) and over:
		_tap(&"restart")
	if _edge(&"b", down(1, &"by_button")):
		_press("menu")
	var x := down(0, &"ax_button")
	_ev(&"embark", x and not over)
	if _edge(&"x", x) and over:
		_tap(&"skip_debrief")
	if _edge(&"y", down(0, &"by_button")):
		_tap(&"replay" if over else &"eject")
	_edge(&"m", false)
	if not over:
		_turn(get_process_delta_time(), rs.x)


## A menu has the controllers: everything held is let go.
func _let_go() -> void:
	_move(Vector2.ZERO)
	for a: StringName in [&"fire_l", &"fire_r", &"jump", &"rack_fire", &"embark"]:
		_ev(a, false)
	for a: StringName in [&"descend", &"dodge", &"boost", &"stance"]:
		_act(a, false)
	_map(false)
	pad.close(true)
	_x_t = -1.0
	_was_ui = true
	for k: StringName in [&"a", &"b", &"x", &"y", &"m", &"lc", &"rc"]:
		_btn[k] = true  # (a button still down as it closes isn't a press)


# --- the hands ---

func _hand_look(dt: float, m: Node, idle: bool) -> void:
	for i in 2:
		var g := axis(i, &"grip") > PULL or (_fake_hands and i == 1 and _t > 6.0)
		var hx := hand_xf(i)
		if g and not _gripped[i] and not idle:
			if not swords.grip(i, m):
				_on_handle[i] = _handle_near(hx.origin) if inside else -1
				_yank_y[i] = hx.origin.y
				_yank_t = 0.0
				buzz(i, 0.4, 0.05)
		elif not g and _gripped[i] and not idle:
			swords.let_go(i, m)
		if not g or idle:
			_on_handle[i] = -1
		_gripped[i] = g
		_marks[i].visible = (not g or _on_handle[i] >= 0) and not swords.driven(i)
		if idle:
			_names[i].visible = false
			_sd_off(i)
			_poke_in[i] = ""
			continue
		if not g and not inside:
			_names[i].visible = false
			_sd_off(i)
			_poke_in[i] = ""
		elif not g:
			if lore:
				_deck(i, hx * (TIP * origin.world_scale), dt, m)
			else:
				_poke(i, hx * (TIP * origin.world_scale))
		else:
			_names[i].visible = false
			_near[i] = -1
			_sd_off(i)
			_poke_in[i] = ""
			if _on_handle[i] < 0 and not swords.has(i):
				# On its stick: the arm onto the line the controller points along (the hull's frame), inside the arm's reach.
				var d := (hx.basis * Vector3.FORWARD).normalized()
				var yw := clampf(atan2(-d.x, -d.z), -ARM_YAW, ARM_YAW)
				var pt := clampf(asin(clampf(d.y, -1.0, 1.0)), PilotMech.AIM_PITCH_LO, PilotMech.AIM_PITCH_HI)
				var want := Basis.from_euler(Vector3(pt, yw, 0.0)) * Vector3.FORWARD
				_dir[i] = _dir[i].slerp(want, 1.0 - exp(-ARM_EASE * dt)).normalized()
	var seat := cockpit.pilot_cam.position
	for i in 2:
		_dots[i].visible = not idle and inside and _dot_wanted(i, m)
		if not _dots[i].visible:
			continue
		var at: Vector3
		if lore:
			at = _dir[i] * DOT_LORE  # (the world's picture is all at infinity, by sight line: the dot far out along the same one, from the eyes)
			_dots[i].position = seat + at
		else:
			# The dot ON the screen, where that line of the outside world is drawn (the panels show the world as seen from the
			# seat's eye point, the cockpit's origin): right for both eyes and wherever the head is. Floating nearer than the
			# screen it sat over a different spot for each eye.
			at = _on_screen(_dir[i])
			_dots[i].position = at * 0.99
		_dots[i].scale = Vector3.ONE * (2.0 * DOT_K * at.length())
	if Game.weapons != null:
		Game.weapons.arm_dir[0] = _dir[0]
		Game.weapons.arm_dir[1] = _dir[1]


## An arm's dot: not for a hand with a blade in it, unless that side's pintle is out and going by it.
func _dot_wanted(i: int, m: Node) -> bool:
	return not swords.has(i) or (m.weapons != null and m.weapons.use_pintles)


## A knock through the machine is felt in the hands (the view itself never shakes in VR).
func _felt(_m: Node) -> void:
	var tr := cockpit.trauma
	if tr > _trauma + 0.08:
		for i in 2:
			buzz(i, clampf(tr, 0.15, 1.0), 0.08)
	_trauma = tr


func _recentring() -> void:
	var both := down(0, &"primary_click") and down(1, &"primary_click")
	if both and not _clicked:
		recentre()
	_clicked = both


## EJECT: a hand on each handle, both lifted YANK within YANK_S of the second one taking hold.
func _yank(dt: float) -> void:
	var both_on := _on_handle[0] >= 0 and _on_handle[1] >= 0 and _on_handle[0] != _on_handle[1]
	if not both_on:
		_yanked = false
		_yank_t = 0.0
		return
	_yank_t += dt
	if _yanked or _yank_t > YANK_S:
		return
	if minf(hand_xf(0).origin.y - _yank_y[0], hand_xf(1).origin.y - _yank_y[1]) >= YANK * origin.world_scale:
		_yanked = true
		for i in 2:
			buzz(i, 1.0, 0.25)
		_eject()


func _handle_at(i: int) -> Vector3:
	return HANDLES_LORE * Vector3(2.0 * i - 1.0, 1, 1) if lore else cockpit.dress._handles[i].position


## A free hand over LORE's consoles: the key under the fingertip named, and pressed.
func _deck(i: int, tip: Vector3, dt: float, m: Node) -> void:
	var near := -1
	var h := 1.0
	for side in 2:
		var q := VrControls.deck_xf(side).affine_inverse() * tip
		if q.y > KEY_NEAR or q.y < -POKE_DOWN:
			continue
		var j := VrControls.key_near(q)
		var c := VrControls.key_at(j)
		if Vector2(q.x - c.x, q.z - c.z).length() < KEY_R:
			near = side * 10 + j
			h = q.y
			break
	var l := _names[i]
	if near != _near[i]:
		_sd_off(i)
		if _poke_in[i] == "" or near < 0:
			buzz(i, 0.12, 0.01)  # (a tick from key to key)
		_near[i] = near
		_name_t[i] = 0.0
		_poke_in[i] = "" if h > KEY_UP or near < 0 else "slid"  # (slid onto it, already down: not a press)
	l.visible = near >= 0
	if near < 0:
		_sd_off(i)
		return
	var k: Array = VrControls.DECK[near / 10][near % 10]
	l.position = tip + Vector3(0, 0.055, 0)
	_name_t[i] -= dt
	if _name_t[i] <= 0.0:
		_name_t[i] = 0.25
		var st := QuickMenu.state(String(VrControls.TAPS[k[0]]), m) if k[0] in VrControls.STATES else ""
		l.text = Lang.t(String(k[1])) + (("\n" + Lang.t(st)) if st != "" else "")
	if h > KEY_UP:
		_sd_off(i)
		_poke_in[i] = ""
	elif h < KEY_DOWN and _poke_in[i] == "":
		_poke_in[i] = String(k[0])
		buzz(i, 0.6, 0.04)
		if k[0] == "sd":
			_sd_t = 0.0
		elif k[0] == "embark":
			_ev(&"embark", true)  # (down as long as the finger is: a pod's picked up and set down by holding it)
		else:
			_press(String(k[0]))
	elif _poke_in[i] == "sd" and _sd_t >= 0.0:
		_sd_t += dt
		if _sd_t >= SD_HOLD:
			_sd_t = -1.0
			buzz(i, 1.0, 0.15)
			_press("sd")
	l.modulate = VrPad.AMBER if _poke_in[i] == String(k[0]) else VrPad.CYAN


func _sd_off(i: int) -> void:
	if _poke_in[i] == "embark":
		_poke_in[i] = ""
		_ev(&"embark", false)
	if _poke_in[i] != "sd":
		return
	_poke_in[i] = ""
	_sd_t = -1.0


## LORE: the pilot's own arms (the Type-92's) after the controllers; the CLASSIC pilot's ask hand_target themselves.
func _rig_hands() -> void:
	if not lore or not _arms or cockpit.lore_root == null:
		return
	if _t92 == null:
		_t92 = cockpit.lore_root.get_node_or_null(^"Type92")
		if _t92 == null:
			return
	var r := _t92
	for i in 2:
		var mode := 0
		if tracked(i) and not menu.standing:
			mode = 2 if _on_handle[i] >= 0 or swords.driven(i) else (0 if _gripped[i] else 1)
		r.vr_mode[i] = mode
		if mode > 0:
			var hx := hand_xf(i)
			r.vr_xf[i] = Transform3D(hx.basis.orthonormalized(), (hx * (TIP * origin.world_scale) if mode == 1 else hx.origin) - cockpit.lore_root.position)
		r.vr_on = true


# --- what a press does ---

func _press(n: String) -> void:
	if not VrControls.TAPS.has(n):
		print("VR POKE %s: no such switch" % n)
		return
	var m := cockpit.get_parent()
	match n:
		"sd":
			var lr: Object = _last_resort()
			if lr == null:
				return
			if float(lr.get("sd_t")) > 0.0:
				print("VR POKE sd: abort %s" % lr.call("abort_sd"))
			else:
				lr.call("press_sd")
				print("VR POKE sd: pressed, confirm %.1f s, counting %.1f s" % [float(lr.get("confirm_t")), float(lr.get("sd_t"))])
			return
		"map":
			_map(not _map_on)
		"wheel":
			if RadioWheel.live != null:
				if RadioWheel.live.step != 0:
					RadioWheel.live.close()
				else:
					RadioWheel.live.open()
		"list":
			if PadInput.me != null:
				PadInput.me.quick.toggle()
		"menu":
			if m.pause_menu != null and m.pause_menu.can_open():
				m.pause_menu.open()
		"sword_l", "sword_r":
			swords.key(0 if n == "sword_l" else 1, m)
		_:
			var a: StringName = VrControls.TAPS[n]
			if not InputMap.has_action(a):
				print("VR POKE %s: no action %s" % [n, a])
				return
			_tap(a)
	if fake != null or not _test_pokes.is_empty() or not _live:
		print("VR POKE %s: %s" % [n, VrControls.TAPS[n]])


## The tactical map: held up by its key's action till the key's pressed again.
func _map(on: bool) -> void:
	if on != _map_on:
		_map_on = on
		_send(&"tactical_map", on)


func _tap(a: StringName) -> void:
	if not InputMap.has_action(a) or a in _tap_a:
		return
	_send(a, true)
	_tap_a.append(a)
	_tap_t.append(TAP_S)


func _taps_up(dt: float) -> void:
	for i in range(_tap_a.size() - 1, -1, -1):
		_tap_t[i] -= dt
		if _tap_t[i] <= 0.0:
			_send(_tap_a[i], false)
			_tap_a.remove_at(i)
			_tap_t.remove_at(i)


func _test_poke() -> void:
	while not _test_pokes.is_empty() and _t >= float(_test_pokes[0][0]):
		var tp: Array = _test_pokes.pop_front()
		if tp[1] == "eject":
			_eject()
		else:
			_press(String(tp[1]))


## The eject handle within reach of a grip at `at` (cockpit space): 0 left, 1 right, -1 none.
func _handle_near(at: Vector3) -> int:
	if not lore and (cockpit.dress == null or cockpit.dress._handles.size() < 2):
		return -1
	var best := -1
	var bd := HANDLE_R_LORE if lore else HANDLE_R
	for j in 2:
		var dist := (_handle_at(j) - at).length()
		if dist < bd:
			bd = dist
			best = j
	return best


## A free hand's fingertip at `tip` (cockpit space): onto a switch from outside is a poke.
func _poke(i: int, tip: Vector3) -> void:
	var d := cockpit.dress
	if d == null:
		return
	var best := ""
	var bd := POKE_R
	for n: String in VrControls.TAPS:
		if not d._sw_pos.has(n):
			continue
		var q: Vector3 = (d._sw_pos[n] as Transform3D).affine_inverse() * tip
		if q.y > POKE_UP or q.y < -POKE_DOWN:
			continue
		var across := Vector2(q.x, q.z).length()
		if across < bd:
			bd = across
			best = n
	if best == _poke_in[i]:
		return
	_poke_in[i] = best
	if best == "":
		return
	var now := Time.get_ticks_msec()
	if now - int(_poke_at.get(best, -100000)) < POKE_GAP_MS:
		return
	_poke_at[best] = now
	hands[i].trigger_haptic_pulse(&"haptic", 0.0, 0.6, 0.04, 0.0)
	_press(best)


func _eject() -> void:
	var lr: Object = _last_resort()
	if lr != null:
		lr.call("press_eject")
		print("VR EJECT: handles yanked")


func _last_resort() -> Object:
	var m := cockpit.get_parent()
	return m.get("last_resort") as Object if m != null else null


func _send(action: StringName, down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	Input.parse_input_event(ev)


## Where the line `d` from the seat's eye point (the cockpit's origin) meets the nearest screen panel.
func _on_screen(d: Vector3) -> Vector3:
	var best := DOT_DIST
	for mi in cockpit.panels:
		var q := mi.mesh as QuadMesh
		if q == null:
			continue
		var n := mi.transform.basis.z
		var den := d.dot(n)
		if absf(den) < 0.001:
			continue
		var t := mi.transform.origin.dot(n) / den
		if t <= 0.2 or t >= best:
			continue
		var loc := mi.transform.affine_inverse() * (d * t)
		if absf(loc.x) <= q.size.x * 0.5 and absf(loc.y) <= q.size.y * 0.5:
			best = t
	return d * best


## Cockpit.update, after FpArms.follow has put both arms on the sensor: each swung onto its own aim (`body`: the hull's
## frame in the sensor feed's world). The arm's parts are all under its root, laid out looking down the sensor's nose, so
## turning the root about the sensor's eye lays the gun's bore along the aim.
func aim_arms(fp: FpArms, body: Basis) -> void:
	var inv := fp.global_basis.orthonormalized().inverse() * body
	for i in mini(2, fp.arms.size()):
		if swords.has(i) or bool(fp.holstered[i]):
			fp.arms[i].transform = Transform3D.IDENTITY  # (a fist, or a hand on a sword: placed in the sensor's own space already)
			continue
		fp.arms[i].transform = Transform3D(inv * Basis.looking_at(_dir[i], Vector3.UP), Vector3.ZERO)


## An action held down by this rig, told to the game's state only (what's polled) ..
func _act(action: StringName, on: bool) -> void:
	if on == bool(_held.get(action, false)):
		return
	_held[action] = on
	if not InputMap.has_action(action):
		return
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


## .. or as an event too (what listens for a press: the wreck camera's next pilot, a skip).
func _ev(action: StringName, on: bool) -> void:
	if on == bool(_held.get(action, false)):
		return
	_held[action] = on
	if InputMap.has_action(action):
		_send(action, on)


func _hud_dist() -> float:
	return HUD_DIST_LORE if lore else HUD_DIST


## The main sensor's field of view, top to bottom, that covers what both eyes see (Cockpit._feeds_retinal), and its picture.
func see_fov(tex: Texture2D) -> float:
	var z := tex.get_size()
	return rad_to_deg(2.0 * atan(maxf(SEE_TAN.y, SEE_TAN.x * z.y / maxf(z.x, 1.0))))


## LORE, in the seat: the world view's pixels in the shape the eyes see (nearly square), as many of them as the graphics settings
## ask for: at the monitor's 16:9 a third fell outside both eyes. A camera outside is shown on the flat sheet: the settings' own.
func _fit_world(m: Node) -> void:
	if not lore or world_size.x < 16:
		return
	var want := world_size
	if inside:
		var n := float(world_size.x * world_size.y)
		var h := sqrt(n * SEE_TAN.y / SEE_TAN.x)
		want = Vector2i(roundi(n / h / 2.0) * 2, roundi(h / 2.0) * 2)
	if m.world_vp.size != want:
		m.world_vp.size = want


## The sheet standing still in front of the seat (VrMenu), or back in front of the eyes.
func stand(on: bool) -> void:
	_sheet.get_parent().remove_child(_sheet)
	if on:
		_tall = VrMenu.TALL * origin.world_scale
		add_child(_sheet)
		var b := Basis(Vector3.UP, (origin.transform.basis * cam.basis).get_euler().y)
		var at := origin.transform * cam.position
		_sheet.transform = Transform3D(b, at + b * Vector3(0, 0, -VrMenu.DIST * origin.world_scale))
	else:
		_tall = 0.0
		cam.add_child(_sheet)
		_sheet.transform = Transform3D(Basis(), Vector3(0, 0, -_hud_dist()))
	for mi in cockpit.panels:
		mi.visible = inside  # (the CLASSIC screens would show the outside camera's picture as if it were theirs)


## Where hand i points on the sheet, in the HUD's pixels ((-1, -1): off it).
func on_sheet(i: int) -> Vector2:
	var hx := hand_xf(i)
	var inv := (global_transform.affine_inverse() * _sheet.global_transform).affine_inverse()
	var o := inv * hx.origin
	var d := inv.basis * (hx.basis * Vector3.FORWARD)
	if d.z > -0.01:
		return Vector2(-1, -1)
	var q := o - d * (o.z / d.z)
	var z := (_sheet.mesh as QuadMesh).size
	var uv := Vector2(q.x / z.x + 0.5, 0.5 - q.y / z.y)
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return Vector2(-1, -1)
	return uv * Vector2(hud_vp.size)


## The HUD sheet on the head camera's image plane, the size the HUD is laid out to (the window's).
func _fit_sheet() -> void:
	var vs := get_tree().root.get_visible_rect().size
	if vs.x < 16.0 or vs.y < 16.0:
		return
	if hud_vp.size != Vector2i(vs):
		hud_vp.size = Vector2i(vs)
	var h := _tall if _tall > 0.0 else 2.0 * _hud_dist() * tan(deg_to_rad(FOV_LORE if lore else FOV) * 0.5)
	(_sheet.mesh as QuadMesh).size = Vector2(h * vs.x / vs.y, h)
