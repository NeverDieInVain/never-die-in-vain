class_name Cockpit
extends Node3D
## The armoured cockpit (its own little 3D world): display panels showing the head-sensor
## feed, consoles, lamps, sticks, and the pilot's head being thrown about inside it.

## The side consoles (the sticks, the switch pods, their MFDs, CockpitDress's plating on them): shortened from the
## front, the back end kept (the Developer 2026-10-31: "shorten the housing ... bring it back towards the pilot a bit").
const CONSOLE_BACK := 0.3  # m: the consoles' back end (z)
const CONSOLE_K := 0.9  # their length kept (1.3 m -> 1.17): the front ~13 cm nearer, the sticks ~8 cm


static func console_z(z: float) -> float:
	return CONSOLE_BACK + (z - CONSOLE_BACK) * CONSOLE_K


## The side consoles' skin (the Developer 2026-10-31: "something a bit more sleek and futuristic than the riveted
## metal look"): 1-4 GPT's four surfaces (assets/cockpit/console_sleek_N.png, triplanar on the console box; the
## riveted plates on it dropped), 0 the riveted plates. --ck-console=N.
static var console_skin := 3  # (the Developer 2026-10-31 picked 3, the slate alloy with amber trim, in game lighting)
const CONSOLE_TILE := 0.6  # m: one repeat of the surface
const CONSOLE_FINISH := [[0.55, 0.35], [0.9, 0.0], [0.6, 0.3], [0.4, 0.15]]  # (roughness, metallic) per skin


static func console_skin_now() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ck-console="):
			return int(a.substr(13))
	return console_skin


func _console_mat() -> Material:
	var k := console_skin_now()
	var path := "res://assets/cockpit/console_sleek_%d.png" % k
	if k <= 0 or not ResourceLoader.exists(path):
		return metal
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / CONSOLE_TILE
	m.roughness = CONSOLE_FINISH[k - 1][0]
	m.metallic = CONSOLE_FINISH[k - 1][1]
	return m


const EYE_HEIGHT_UP := 15.0  # head sensor height above the feet, upright
const EYE_HEIGHT_NOE := 6.5

var pilot_cam: Camera3D
var eye_mount := Vector3.ZERO  # the sensor eye as drawn this frame, render space (tests: --auto=rollpath)
var sensor_cam: Camera3D  # main head sensor, lives in the world viewport
var feeds: Array = []  # {cam, tex, mat, yaw}: main feed plus two side sensors
var panels: Array[MeshInstance3D] = []
var lamps := {}
var mfds: Array = []
var sticks: Array[Node3D] = []
var dress: CockpitDress  # switchgear, lamps, conduits, seat, and the pilot's arms on the sticks
var fp_arms: FpArms
var vr: VrRig  # VR (--xr-mode on, scripts/vr_rig.gd): the headset is the head, the controllers the inputs; null on a monitor
var _look_pan := Vector4.ZERO  # tests: --cklookpan=yaw,pitch,t0,dur: the head eased from ahead to there as a V free-look (a capture of a look round)
var _look_test := Vector2.ZERO  # tests: --auto=lookleft / --cklook=yaw,pitch (degrees) hold the head there
var _aim_sweep := false  # tests: --aimsweep sweeps it about from 3 s
var _main_inv := Basis()
var _main_th := 1.0
var _main_tv := 0.6  # the mech's own arms on the sensor feed

var head_off := Vector3.ZERO
var head_yaw := 0.0  # where the pilot's eyes point, relative to the hull: the aim plus any free-look
var head_pitch := 0.0
var _aim_yaw := 0.0  # the head's aim-following part (the sensors slew after this, not the free-look)
var _aim_pitch := 0.0
## Free-look (hold V or the middle mouse; Alt is the dodge now): the mouse turns only the pilot's head, around the
## cockpit and out of the side and chin screens; heading, aim and flight carry on as they were
## (pilot_mech ignores the mouse meanwhile). Let go and the head eases back to the front.
const LOOK_YAW_MAX := deg_to_rad(90.0)  # (150 till 0.7.12: the head went round past the shoulders and into the pilot's own seat; at 90 the wall's photos are still in view)
const LOOK_PITCH_MAX := deg_to_rad(70.0)
var look_off := Vector2.ZERO  # (yaw, pitch) radians: what the mouse has asked for
var look := Vector2.ZERO  # the head's smoothed free-look offset
var looking := false  # free-look held this frame
var boot_look := Vector2.ZERO  # (yaw, pitch) radians: the head down at the switches during the start-up (Embark)
## THE CONSOLE (O, the Developer 2026-11-11: "have the camera pan down so the keyboard is visible as we type"): while it's open the head
## glances down and left to the arm rest's keyboard, below the console's screen (TYPE_LOOK, yaw left +, pitch); back on Esc.
const TYPE_LOOK := Vector2(deg_to_rad(40.0), deg_to_rad(-30.0))
var typing := false
var auto_look := Vector2.INF  # --auto=live (scripts/live_pilot.gd): a free-look glance held there (radians), INF: none
var _vlook: Array = []  # tests: --vlook=t:yaw:pitch,... (degrees): hold V and look there from t s on (0:0 lets go)
var _p: PilotMech
var head_vel := Vector3.ZERO
var g_load := Vector3.ZERO  # jump mode: the head pressed about by the G (back on a hard push, forward on a brake, sideways on strafes and dashes, down on climbs)
var trauma := 0.0
var ground_rumble := 0.0  # the ground trembling under a charging herd (BetaFootfalls): shakes the head and the panels
var speed_rumble := 0.0  # SPEED FX (SpeedFx._rumble): the hull shuddering low and fast
var wash_rumble := 0.0  # GroundWash.player_wash: the units' downwash bouncing off the ground (hovering low: buffeting)
## The hull sinking on its knees (m): a jump's crouch, and the legs compressing on a landing
## (a spring kicked by the touchdown speed). The head sensor and the pilot's seat go down with it.
var land_dip := 0.0
## HOVER SWAY (2026-10-23): hovering on the jump units isn't standing on the ground, so the head
## drifts very slightly: layered slow sines (0.21 to 0.37 Hz, never in step), ~1 cm of bob and
## ~0.2 degrees of roll / pitch. Camera-only (the reticle is projected through the head's camera, so
## the aim is untouched). Eased in over ~0.5 s on engage, out over ~0.7 s; a little more under thrust
## changes; scaled by the shake setting (0 = none) and COCKPIT MOTION (SUBTLE 1.0, FULL 1.4).
var _hov_k := 0.0
var _dip_v := 0.0
var _land_seen := 0
var fov_kick := 0.0  # degrees, eased in by SpeedFx on boost and at speed
## COCKPIT MOTION (Game.GFX "cmotion"; main.gd _apply_quality): 0 SUBTLE (default), 1 FULL.
## SUBTLE: the head's sideways response to the machine's acceleration (A / D strafes and dashes,
## NOE kicks) goes through a critically damped spring and is softened, so the view isn't jerked left
## and right; FULL: the original instant response. Only the pilot's head: the machine, its heading,
## the guns and the aim are untouched, and the reticle is projected through the head's camera (Hud
## _reticle), so it stays on the guns' real aim whatever the head does.
var motion := 0
const LAT_W := 11.0  # rad/s: the lateral spring (critically damped: ~0.15 s to most of a step)
const LAT_K := 0.55  # of the sideways response kept at SUBTLE
var _lat := Vector2.ZERO  # the smoothed sideways acceleration (value, rate)
## The mode cue (the Developer: "a slight tilt forward (to NOE)"): in NOE the pilot's view pitches
## forward a few degrees, the machine leaning into flight (the model's NOE pose leans the body 40-50
## degrees; the head sensor stays near level: this is a token of it), back upright in jump mode, on
## the legs and hovering. Eased by the machine's own stance (PilotMech.stance, animated over ~0.5 s).
## The head's pitch, so the reticle (projected through it) stays true: it sits that much higher.
const NOE_TILT := [3.0, 5.0]  # degrees, SUBTLE / FULL
var noe_tilt := 0.0  # radians, this frame
var _eyelog := "--eyelog" in OS.get_cmdline_user_args()  # (tests, THE TSF'S OWN BODY: the camera off the head's eye, every frame)
var _eye_abs_was := Vector3.INF
var _camlog := "--camlog" in OS.get_cmdline_user_args()  # (tests: the head's pose every frame)
var fov_base := 74.0  # the graphics page's COCKPIT FOV (main.gd _apply_quality)
var s_yaw := 0.0  # sensor aim relative to the body
var s_pitch := 0.0
var t := 0.0
var flash := 0.0
var _gun_light: OmniLight3D
var _gun_flash := 0.0


## A rifle round going out: the cockpit flickers with its muzzle flash.
func muzzle_flash(s: float) -> void:
	_gun_flash = maxf(_gun_flash, s)
var static_amount := 0.0
var _last_stride := 0.0
var model: MechModel  # the player's own machine (main.gd): its gait's bob, sway and footfalls
var _last_falls := 0
## The walk felt in the seat (the Developer 2026-10-17: "a slight motion bob ... sell walking vs just hovering
## and flying"): the eye rides WALK_BOB of the hips' rise and fall, rolls WALK_ROLL radians a metre of their sway,
## and nods WALK_NOD radians down at each heel strike, easing back. On the legs only.
## (2026-10-18, the Developer: "reduce cockpit bob for walking and running, it was too much. Walking almost imperceptible
## bob, running very minor bob": x (walking), y (running))
const WALK_BOB := Vector2(0.06, 0.16)
const WALK_ROLL := Vector2(0.002, 0.005)
const WALK_NOD := Vector2(0.002, 0.006)
var _nod := 0.0
var _walk_k := 0.0
var _noise := FastNoiseLite.new()

var metal: StandardMaterial3D
var metal_dark: StandardMaterial3D

## The side and chin sensors render at side_hz (the graphics page's COCKPIT SCREENS: 20-30), staggered (the left one on one frame, the right
## and the chin on the next), and their screens reproject each picture for the mech's turn since
## it was taken. main.gd sets side_feeds off while the cockpit isn't on screen (chase, outside).
var side_hz := 30.0
var side_feeds := true
var _side_on := false
var _side_t := 0.0
var _side_next := false
var _prof := "--prof" in OS.get_cmdline_user_args()

## COCKPIT VIEW (the graphics page, Game.GFX "cockpitview"; --cockpit-view=classic|new).
## 0 CLASSIC: the above: the main sensor a fixed 66 deg cone after the aim, the side and chin sensors
## at side_hz for the rest, and whatever none of them sees stretched from the nearest edge.
## 1 NEW: the main sensor is still on the TSF's head at the eye point, but every frame its frustum is
## fitted (off-centre, Camera3D PROJECTION_FRUSTUM) to the pilot's own view as seen from that eye
## point, head shake, head offset, free-look and the boost FOV kick included: every bit of panel the
## pilot can see is in the one fresh picture (portal-correct: the panels already look the feed up
## along the line from the eye), so nothing is stretched or reprojected, and the side and chin
## sensors don't render at all. The first-person arms still ride the aim (s_yaw / s_pitch), as in
## CLASSIC. If the head is thrown far from the seat (the breach drag) it falls back to CLASSIC.
var view_rig := 0
var lore := false  # COCKPIT LAYOUT LORE (scripts/cockpit_lore.gd), set at setup
var lore_root: Node3D  # LORE: the faded seat, pilot and room (CockpitLore.build)
var retinal_edge: MeshInstance3D  # LORE: the light on the projection's edges as it comes up / goes away (shaders/retinal_edge)
var retinal_bg: ShaderMaterial  # LORE: the world behind them (shaders/retinal_world.gdshader)
var lore_spares: Array = []  # LORE: each faded material twice more, solid and see-through, never drawn (CockpitLore._keep: both shaders kept alive)
var lore_mats: Array = []  # LORE: the faded materials (CockpitLore.fade)
var lore_liner: Array = []  # LORE: [the room's shell, its faded material, the same look drawn cheaply] (CockpitLore.LINER)
var body := false  # COCKPIT LAYOUT's trial, THE TSF'S OWN BODY (CockpitLore.body_on): the machine itself drawn, seen from its head
var pilot_ghost: Node3D  # ... the pilot's faint outline
var ghost_mats: Array = []  # ... its material (CockpitLore.fade)
var eye_off := Vector3.ZERO  # ... the eye off EYE_HEIGHT's place, hull frame (zero in every other layout)
const HEAD_LAYER := 1 << 17  # ... render layer 18: the machine's head, left out of the view from inside it
const BODY_NEAR := 0.25  # ... m: the sensor's near plane (the collar is close)
const BODY_EYE := Vector3(0.0, 0.1, -0.2)  # ... the eye in the head: off its middle, in its own sizes (up, forward)
const BODY_EASE := 14.0  # ... 1/s: the eye after the head (the gait's twitches eased out)
const BODY_TRAIL := 0.05  # ... m: the most the eased eye may trail the head
const BODY_LEAD_MAX := 40.0  # ... m/s: the head's speed across the hull carried on a frame, at most (a pose snapping is not a speed)
var _loc_was := Vector3.INF  # the head's eye in the hull last frame, unsmoothed
var _loc_dt := 0.0
var _eye_in_head := Vector3.INF
var _eye_mdl: MechModel  # (whose head that was measured on)
var _eye_s := Vector3.INF  # the eased eye, hull frame
var _hull_was := Transform3D.IDENTITY  # the hull as drawn last frame (absolute), the spin with it
var _hull_set := false
var retinal_quiet := false  # LORE: the projection coming and going with no sound and no light on its edges (CockpitDeath: a death under way)
var _retinal_fx := true  # LORE: this change of the projection has the switch's light and sound
var _retinal_want := -1.0  # LORE: which way the projection was last heading (its sound plays as that changes)
const RETINAL_SFX_DB := -7.0  # LORE: the projection's coming-up / going-away sound, quiet
var retinal_k := -1.0  # LORE: 1 the retinal view, 0 the cockpit solid (the feed off); -1 not set yet
var _vr_tan_set := false
var _lore_seat := true  # (Game.lore_seat when CockpitLore.fade last ran)
var rig_new := false  # NEW in effect this frame
const NEW_HEAD_MAX := 0.45  # m from the eye point: beyond it (the breach drag), CLASSIC
const NEW_TAN_MAX := 2.6  # widest half-height the fitted frustum may take (tan; ~138 deg)
var _ckdebug := "--ckdebug" in OS.get_cmdline_user_args()
var _fit := Vector3(0.0, 0.0, 0.6)  # NEW: the fitted frustum's centre (tan x, y) and half-height (tan)
## --ckview-bench=<slice s>[@warm s] (a windowed run, vsync off): COCKPIT VIEW CLASSIC and NEW
## swapped every slice in the same flight; per view: the frame time, the world and sensor views' GPU
## time and draw calls, printed as CKBENCH lines at each swap.
var _bench_slice := 0.0
var _bench_warm := 8.0
var _bench_t := 0.0
var _bench := {}  # rig -> {n, dt, gpu_main, gpu_side, gpu_cockpit, draws}
var _bench_side_gpu := 0.0
var _bench_side_draws := 0
var _bench_skip := 0.0


func _bench_tick(dt: float) -> void:
	_bench_t += dt
	if _bench_t < _bench_warm:
		return
	var want := int((_bench_t - _bench_warm) / _bench_slice) % 2
	if want != view_rig:
		_bench_report()
		view_rig = want
		_bench_skip = 0.75  # (the swap itself, and the side sensors' first pictures, not counted)
		return
	var side_gpu := _bench_side_gpu
	var side_draws := _bench_side_draws
	_bench_side_gpu = 0.0
	_bench_side_draws = 0
	_bench_skip -= dt
	if _bench_skip > 0.0 or get_tree().paused:
		return
	if not _bench.has(view_rig):
		_bench[view_rig] = {"n": 0, "dt": 0.0, "dts": [], "gpu_main": 0.0, "gpu_side": 0.0, "gpu_cockpit": 0.0, "draws": 0}
	var r: Dictionary = _bench[view_rig]
	var mrid := (feeds[0]["vp"] as Viewport).get_viewport_rid()
	r["n"] += 1
	r["dt"] += dt * 1000.0
	(r["dts"] as Array).append(dt * 1000.0)
	r["gpu_main"] += RenderingServer.viewport_get_measured_render_time_gpu(mrid)
	r["gpu_cockpit"] += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	r["gpu_side"] += side_gpu
	r["draws"] += RenderingServer.viewport_get_render_info(mrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) + side_draws


func _bench_report() -> void:
	for rig in _bench:
		var r: Dictionary = _bench[rig]
		var n := maxi(int(r["n"]), 1)
		var dts: Array = (r["dts"] as Array).duplicate()
		dts.sort()
		var p95: float = dts[int(dts.size() * 0.95)] if not dts.is_empty() else 0.0
		LogBatch.out("CKBENCH %s: %d frames, frame %.2f ms (p95 %.2f), GPU main view %.2f ms + side/chin %.2f ms + cockpit %.2f ms, draws %.0f / frame" % [
			"NEW" if rig == 1 else "CLASSIC", n, r["dt"] / n, p95, r["gpu_main"] / n, r["gpu_side"] / n, r["gpu_cockpit"] / n, float(r["draws"]) / n])
var _prof_t := 0.0

## What the display panels show: "video" (the sensor feeds), or the machine's own operating screen
## (FeedSplash): "off" (the feed switched off, N), "boot" (powering on after boarding), "down"
## (shutting down to get out), "dark" (no power at all). main.gd stops rendering the world and
## sensor viewports while the screens aren't showing video.
var screens := "video"
var screen_t := 0.0  # seconds in this screen mode
var screen_power := 1.0  # 0..1 the panels' brightness ("dark" eases it out, the rest back in)
var screen_roll := 0.0  # 0..1 a sync roll as the feed drops or comes back
var video_fade := 1.0  # 0..1 the camera picture powering up (eased) after the feed comes back on
const VIDEO_FADE_T := 1.1  # s from black to full picture
const SPLASH_HZ := 10.0
const PANEL_SPLASH := ["main", "side", "side", "strip", "strip"]  # per panel (front, L, R, overhead, chin)
var _splash: Dictionary = {}  # kind -> {vp, page, mat}
var _splash_t := 0.0
var unit_label := ""  # shown on the operating screen


## cams/texes: main sensor first, then left and right side sensors, then the chin (down) sensor.
func setup(cams: Array, texes: Array) -> void:
	sensor_cam = cams[0]
	var aims := [Vector2(0, 0), Vector2(0, 67), Vector2(0, -67), Vector2(-48, 0)]  # pitch, yaw (degrees)
	for i in cams.size():
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/screen_feed.gdshader")
		mat.set_shader_parameter(&"feed", texes[i])
		mat.set_shader_parameter(&"main_feed", texes[0])
		feeds.append({"cam": cams[i], "tex": texes[i], "mat": mat, "yaw": deg_to_rad(aims[i].y), "pitch": deg_to_rad(aims[i].x),
			"vp": (cams[i] as Camera3D).get_viewport(), "shot": Basis(), "set": {}})
	if feeds.size() > 3:
		# The front screens fall back on the hull-fixed chin sensor (not their own, which is the
		# main one): looking up, the bottom of the windscreen is still covered, not smeared.
		(feeds[0]["mat"] as ShaderMaterial).set_shader_parameter(&"feed", texes[3])
	_noise.frequency = 1.0
	metal = _mat(Color(0.2, 0.22, 0.26))
	metal_dark = _mat(Color(0.09, 0.1, 0.12))

	pilot_cam = Camera3D.new()
	pilot_cam.fov = 80.0
	pilot_cam.near = 0.03
	pilot_cam.far = 20.0
	add_child(pilot_cam)
	pilot_cam.current = true
	if VrRig.wanted():
		vr = VrRig.new()
		vr.setup(self)
		add_child(vr)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.0, 0.0, 0.0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.32, 0.36, 0.44)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.6, -0.4)
	light.omni_range = 4.0
	light.light_color = Color(0.7, 0.8, 1.0)
	light.light_energy = 0.6
	add_child(light)
	_cabin = light
	_env = env.environment
	# The rifles' muzzle flashes strobing in through the screens: a warm light low and ahead.
	_gun_light = OmniLight3D.new()
	_gun_light.position = Vector3(0, -0.2, -1.3)
	_gun_light.omni_range = 3.5
	_gun_light.light_color = Color(1.0, 0.7, 0.35)
	_gun_light.light_energy = 0.0
	_gun_light.shadow_enabled = false
	_gun_light.visible = false
	add_child(_gun_light)

	# Display panels in a faceted dome around the pilot: one big front screen, angled side
	# screens hinged on its edges, an overhead screen tilted toward the pilot, and a chin screen
	# below the front one looking down at the ground under the mech.
	var fz := -1.6
	var hw := 1.8  # half width of the front screen
	var top := 1.25
	var bot := -1.0
	var mid := (top + bot) * 0.5
	var tall := top - bot
	body = CockpitLore.body_on()
	lore = CockpitLore.on()  # (COCKPIT LAYOUT LORE: the Codex's control unit in place of the screens, frames, walls and consoles)
	if lore:
		CockpitLore.build(self)
	else:
		_panel(Vector3(0, mid, fz), Vector2(hw * 2.0, tall), Vector3.ZERO, 0)
	for side in [-1.0, 1.0]:
		var ang := deg_to_rad(60.0)
		var xa := Vector3(cos(ang), 0, side * sin(ang))  # side screen's own x axis
		if lore:
			if side < 0.0:  # (the keyboard's cover still slides on the left console arm's top, over its well)
				kbd_cover = Node3D.new()
				kbd_cover.position = Vector3(KBD_HOLE.position.x + KBD_HOLE.size.x * 0.5, -1.025, KBD_HOLE.position.y + KBD_HOLE.size.y * 0.5)
				add_child(kbd_cover)
		else:
			_panel(Vector3(side * hw, mid, fz) + xa * side * 1.0, Vector2(2.0, tall), Vector3(0, -side * 60.0, 0), 1 if side < 0.0 else 2)
			_box(Vector3(0.07, tall + 0.1, 0.1), Vector3(side * hw, mid, fz), Vector3(0, -side * 30.0, 0), metal_dark)
			var far_edge: Vector3 = Vector3(side * hw, mid, fz) + xa * side * 2.0
			_box(Vector3(0.12, tall + 0.2, 0.14), far_edge, Vector3(0, -side * 60.0, 0), metal_dark)
			_box(Vector3(0.12, 3.2, 3.0), Vector3(side * 2.85, 0.2, 0.9), Vector3.ZERO, metal_dark)  # wall
			if side < 0.0:
				_ace_photo()
			else:
				var kp := KeepsakePhoto.build_3d()  # (the right wall: your partner's keepsake photo, picked at the hangar: scripts/keepsake_photo.gd)
				if kp != null:
					add_child(kp)
			_side_console(side)
		var stick := Node3D.new()
		stick.position = Vector3(side * 0.72, -1.02, console_z(-0.5))  # low on the side consoles, hands in view; in line with the console top (the Developer 2026-10-19: out from its inner edge)
		add_child(stick)
		if not _stick_model(stick, side):
			var shaft := _box(Vector3(0.05, 0.32, 0.05), Vector3(0, 0.16, 0), Vector3.ZERO, metal_dark)
			shaft.reparent(stick, false)
			var grip := _box(Vector3(0.08, 0.14, 0.1), Vector3(0, 0.36, 0), Vector3.ZERO, metal)
			grip.reparent(stick, false)
		sticks.append(stick)
	if not lore:
		var tilt := deg_to_rad(50.0)
		var ya := Vector3(0, cos(tilt), sin(tilt))
		_panel(Vector3(0, top, fz) + ya * 0.6, Vector2(hw * 2.0, 1.2), Vector3(50, 0, 0), 0)
		for side in [-1.0, 1.0]:  # (its edges framed as the other screens' are: the Developer's playtest 2026-11-20, "add slight edge panels to the top bit of the screen to match the other screens"; CockpitDress._framing rivets them)
			_box(Vector3(0.07, 1.3, 0.1), Vector3(side * hw, top, fz) + ya * 0.6, Vector3(50, 0, 0), metal_dark)
		_box(Vector3(hw * 2.0 + 0.3, 0.12, 0.16), Vector3(0, top, fz), Vector3.ZERO, metal_dark)  # brow beam
		_box(Vector3(hw * 2.0 + 0.3, 0.08, 0.12), Vector3(0, bot, fz + 0.02), Vector3.ZERO, metal_dark)  # sill
		# Chin screen: hinged on the sill, sloping back under the pilot's feet.
		var chin := deg_to_rad(-58.0)
		var cy := Vector3(0, cos(chin), sin(chin)) * -1.0
		_panel(Vector3(0, bot, fz) + cy * 0.6, Vector2(hw * 1.6, 1.2), Vector3(-58, 0, 0), 3)
		_box(Vector3(6.0, 0.2, 3.5), Vector3(0, 2.2, 0.4), Vector3.ZERO, metal_dark)  # roof
		_box(Vector3(5.0, 0.2, 3.0), Vector3(0, -1.75, 0.0), Vector3.ZERO, metal_dark)  # floor

	# Three console displays.
	var kinds := ["weapons", "damage", "status"]
	for i in 3:
		var vp := SubViewport.new()
		vp.size = Vector2i(256, 168)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if lore else SubViewport.UPDATE_ALWAYS  # (LORE: no MFDs, the retinal projection's HUD)
		var mfd := preload("res://scripts/mfd.gd").new()
		mfd.kind = kinds[i]
		mfd.size = Vector2(256, 168)
		vp.add_child(mfd)
		add_child(vp)
		mfds.append(mfd)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.44, 0.29)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = vp.get_texture()
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		q.material_override = m
		var spots := [[Vector3(-1.02, -0.95, console_z(-0.8)), Vector3(-35, 45, 0)], [Vector3(1.02, -0.95, console_z(-0.8)), Vector3(-35, -45, 0)], [Vector3(1.3, -1.05, -0.2), Vector3(-45, -70, 0)]]
		q.position = spots[i][0]
		q.rotation_degrees = spots[i][1]
		if lore:
			q.free()
			continue
		add_child(q)
		_box(Vector3(0.5, 0.34, 0.04), q.position + q.transform.basis.z * -0.025, q.rotation_degrees, metal_dark)

	# Warning lamps along the brow beam.
	var names := ["LASER", "CAUTION", "PROP", "HEAT", "ASSIST", "NOE"]
	for i in names.size():
		var lamp := _box(Vector3(0.2, 0.06, 0.03), Vector3(-0.85 + i * 0.34, 1.32, -1.5), Vector3(20, 0, 0), null)
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = lm
		lamp.visible = not lore  # (LORE: no brow beam; the warnings are the HUD's)
		lamps[names[i]] = lm

	dress = CockpitDress.new()
	add_child(dress)
	dress.build(self)
	if lore:  # (THE RETINAL VIEW: only the faded seat, pilot and room; the classic dress, sticks and the rest not drawn; VR's rig stays: the HUD's sheet, the menus, the aim dots and the key names hang on it)
		for c in get_children():
			if c is Node3D and c != lore_root and c != pilot_ghost and c != vr and not (c is Camera3D or c is Light3D) and not (c is MeshInstance3D and (c as MeshInstance3D).material_override == retinal_bg):
				(c as Node3D).visible = false
	for a in OS.get_cmdline_user_args():
		if a == "--auto=lookleft":
			_look_test = Vector2(70.0, -12.0)
		elif a == "--aimsweep":  # tests: the aim swept left / right and up / down from 3 s (the pylon guns following it)
			_aim_sweep = true
		elif a.begins_with("--cklookpan="):
			var v := a.substr(12).split(",")
			_look_pan = Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
		elif a.begins_with("--cklook="):
			var v := a.substr(9).split(",")
			_look_test = Vector2(float(v[0]), float(v[1]) if v.size() > 1 else 0.0)
		elif a.begins_with("--ckview-bench="):
			var v := a.substr(15).split("@")
			_bench_slice = maxf(float(v[0]), 1.0)
			if v.size() > 1:
				_bench_warm = float(v[1])
			for fd in feeds:
				RenderingServer.viewport_set_measure_render_time((fd["vp"] as Viewport).get_viewport_rid(), true)
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		elif a.begins_with("--vlook="):
			for k in a.substr(8).split(","):
				var f := k.split(":")
				_vlook.append(Vector3(float(f[0]), float(f[1]) if f.size() > 1 else 0.0, float(f[2]) if f.size() > 2 else 0.0))


## A key press with a hand gesture of its own (CockpitDress.GESTURES): only in the machine.
func gesture(name: String, dur := -1.0) -> void:
	var p: PilotMech = Game.player
	if dress != null and p != null and p.alive and p.phase == "mech" and not p.downed:
		dress.gesture(name, dur)


## On the carrier, the machine not yours to move (CarrierStart: the hangar, the lift, the pads): the mouse looks round
## without the free-look key (the Developer 2026-11-04: "allow free look ... on the carrier").
var ship_look := false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and PadInput.looks(event) and _can_look() 			and (Input.is_action_pressed("freelook") or ship_look):
		var sens := PilotMech.mouse_sens(event) * 1.6  # a head turns quicker than a hull
		look_off.x = clampf(look_off.x - event.screen_relative.x * sens, -LOOK_YAW_MAX, LOOK_YAW_MAX)
		look_off.y = clampf(look_off.y - event.screen_relative.y * sens, -LOOK_PITCH_MAX, LOOK_PITCH_MAX)


func _can_look() -> bool:
	return _p != null and _p.alive and _p.phase == "mech" and not _p.downed


## Free-look this frame: held keys (or the test schedule), then the head eases to it or home.
func _free_look(dt: float, mission_t: float) -> void:
	looking = (Input.is_action_pressed("freelook") or ship_look) and _can_look()
	if not _vlook.is_empty():
		var key := Vector3(-1.0, 0.0, 0.0)
		for k in _vlook:
			if mission_t >= k.x:
				key = k
		looking = key.x >= 0.0 and (key.y != 0.0 or key.z != 0.0) and _can_look()
		if looking:
			look_off = Vector2(deg_to_rad(key.y), deg_to_rad(key.z))
	if auto_look != Vector2.INF and _can_look():
		looking = true
		look_off = auto_look
	if typing and _can_look():
		looking = true
		look_off = TYPE_LOOK
	if not looking:
		look_off = boot_look
	look = look.lerp(look_off, 1.0 - exp(-(9.0 if looking or boot_look != Vector2.ZERO else 5.0) * dt))


## The guns' kick through the view (Weapons._shoot, every round; the Developer 2026-10-16: "more 'oomph' and
## feel from firing"): the sensor head rides back and up a little and settles (a stiff, damped spring: a held
## burst holds it up and shuddering, a single round is a nod), a touch to the firing side. The aim isn't
## moved: feel, not a penalty.
var _rc := Vector3.ZERO  # pitch (rad), back (m), yaw (rad)
var _rc_v := Vector3.ZERO
const RECOIL_W := 26.0  # rad/s: the spring
const RECOIL_Z := 0.55  # its damping ratio (a little under: a shudder back past rest)


func recoil(pitch: float, back: float, side := 0.0) -> void:
	var k: float = Game.settings.shake if Game.settings != null else 1.0
	_rc_v += Vector3(pitch * randf_range(0.8, 1.2), back * randf_range(0.8, 1.2), pitch * 0.25 * randf_range(-0.5, 1.0) * side) * RECOIL_W * k


## EJECTION v2 (the Developer 2026-10-22): ejected, the cabin's only light is the red emergency lamp, pulsing
## (the same light, recoloured: nothing in the cockpit moves or is added). Off: the cabin light as it was.
var emergency := false
var _cabin: OmniLight3D
var _env: Environment


func set_emergency(on: bool) -> void:
	emergency = on
	if _cabin == null:
		return
	if not on:
		_cabin.light_color = Color(0.7, 0.8, 1.0)
		_cabin.light_energy = 0.6
		if _env:
			_env.ambient_light_color = Color(0.32, 0.36, 0.44)
			_env.ambient_light_energy = 0.7


func _emergency_light() -> void:
	if not emergency or _cabin == null:
		return
	var pulse := 0.5 + 0.5 * sin(t * 4.2)
	_cabin.light_color = Color(1.0, 0.12, 0.08)
	_cabin.light_energy = 0.55 + 0.75 * pulse + trauma * 0.4 * randf()
	if _env:
		_env.ambient_light_color = Color(0.4, 0.08, 0.07)
		_env.ambient_light_energy = 0.35 + 0.2 * pulse


func jolt(strength: float) -> void:
	trauma = minf(trauma + strength, 1.4)
	head_vel += Vector3(randf_range(-1, 1), randf_range(-0.4, 1.0), randf_range(-0.6, 0.6)) * strength * 0.9 * float(Game.settings.get("shake", 1.0))  # (CAMERA SHAKE's, as every other throw of the head)


## A HIT'S INTERFERENCE over the LORE cockpit's picture (the Developer 2026-12-17: "add a ripple visual effect to the lore-cockpit
## screen, happens when taking damage etc, nothing drastic"; "more like an electrical / static / signal loss type ripple rather
## than watery one"): the signal breaking up in a front that runs out from the side that was hit (shaders/retinal_world's ripple_*).
## Damage (an invulnerable machine's too: most debug scenes) and knock-downs only: not the guns, footfalls, landings or dashes,
## whose shake goes through jolt(). Small bites (under RIPPLE_MIN) give none, and a weaker hit doesn't restart a stronger one's.
## AESTHETICS > HIT INTERFERENCE (Game.hit_glitch): OFF, VIEW ONLY, or the HUD with it (scripts/hud_glitch.gd).
const RIPPLE_S := 0.6  # s: from the hit to gone
const RIPPLE_SPEED := 2.6  # radians/s the front runs out
const RIPPLE_MIN := 6.0  # damage: the least that shows
const RIPPLE_FULL := 40.0  # .. and a full one
const RIPPLE_VIEW := 0.6  # radians: the most its middle is off the view's (a hit behind you still shows, from that side)
const RIPPLE_FROM := {"head": Vector3(0.0, 0.35, -1.0), "torso": Vector3(0.0, -0.12, -1.0), "back": Vector3(0.0, -0.8, -0.6),
	"l_arm": Vector3(-0.7, -0.05, -1.0), "r_arm": Vector3(0.7, -0.05, -1.0), "l_leg": Vector3(-0.35, -0.6, -1.0), "r_leg": Vector3(0.35, -0.6, -1.0),
	"l_jump": Vector3(-0.8, -0.4, -1.0), "r_jump": Vector3(0.8, -0.4, -1.0), "l_pintle": Vector3(-0.5, 0.45, -1.0), "r_pintle": Vector3(0.5, 0.45, -1.0)}  # hull frame
var _rip_k := 0.0
var _rip_t := 0.0
var _rip_dir := Vector3.FORWARD
var _rip_frame := -1  # the last frame it moved on (a pause, or out of the machine: it stops)


func hit_ripple(part: String, amount: float) -> void:
	if retinal_bg == null or amount < RIPPLE_MIN or Game.hit_glitch == 0:
		return
	var k := lerpf(0.35, 1.0, clampf((amount - RIPPLE_MIN) / (RIPPLE_FULL - RIPPLE_MIN), 0.0, 1.0))
	if k <= _rip_k * _ripple_left():
		return
	_rip_k = k
	_rip_t = 0.0
	var d: Vector3 = (RIPPLE_FROM.get(part, RIPPLE_FROM["torso"]) as Vector3).normalized()
	var f := -pilot_cam.basis.z.normalized()
	var off := f.angle_to(d)
	if off > RIPPLE_VIEW and off < PI - 0.01:
		d = f.slerp(d, RIPPLE_VIEW / off)
	_rip_dir = d
	_rip_frame = Engine.get_process_frames()
	retinal_bg.set_shader_parameter(&"ripple_dir", d)


## HudGlitch's: how strong it is now (0: none), how far the front has run (radians), where from (cockpit space). One that has
## stopped moving on (a pause, or the pilot out) is taken off the picture until it does.
func ripple_live() -> float:
	if _rip_k <= 0.0:
		return 0.0
	if Engine.get_process_frames() - _rip_frame > 1:
		retinal_bg.set_shader_parameter(&"ripple_k", 0.0)
		return 0.0
	return _rip_k * _ripple_left()


func ripple_at() -> float:
	return _rip_t * RIPPLE_SPEED


func ripple_dir() -> Vector3:
	return _rip_dir


func _ripple_left() -> float:
	var u := 1.0 - clampf(_rip_t / RIPPLE_S, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _ripple_tick(dt: float) -> void:
	if _rip_k <= 0.0:
		return
	_rip_t += dt
	_rip_frame = Engine.get_process_frames()
	retinal_bg.set_shader_parameter(&"ripple_at", _rip_t * RIPPLE_SPEED)
	retinal_bg.set_shader_parameter(&"ripple_k", _rip_k * _ripple_left())
	if _rip_t >= RIPPLE_S:
		_rip_k = 0.0


func update(dt: float, p: PilotMech, lasers: LaserNet) -> void:
	t += dt
	if _bench_slice > 0.0:
		_bench_tick(dt)
	var k: float = Game.settings.shake
	# Head on a spring: thrown against the mech's acceleration.
	var a_b := p.accel.limit_length(120.0)
	if motion == 0:
		# COCKPIT MOTION SUBTLE: the sideways part eased and softened (A / D don't jerk the view).
		var h := minf(dt, 1.0 / 30.0)
		_lat.y += (LAT_W * LAT_W * (a_b.x - _lat.x) - 2.0 * LAT_W * _lat.y) * h
		_lat.x += _lat.y * h
		a_b.x = _lat.x * LAT_K
	else:
		_lat = Vector2(a_b.x, 0.0)
	var head_acc := -head_off * 140.0 - head_vel * 15.0 - a_b * 0.0028 * k
	# (in steps of 1/30 s at most: one step of a frame longer than ~90 ms made the spring run away, and the view with it,
	# on a PC under 11 fps or a test run at x4, 2026-12-22)
	var parts := clampi(ceili(dt * 30.0 - 0.01), 1, 8)
	for i in parts:
		if i > 0:
			head_acc = -head_off * 140.0 - head_vel * 15.0 - a_b * 0.0028 * k
		head_vel += head_acc * dt / parts
		head_off += head_vel * dt / parts
	head_off = head_off.limit_length(0.16)
	# The weight of it (upright only; NOE keeps its own feel): pressed back into the seat and
	# lagging on a hard push, thrown forward on a brake, sideways on strafes and dashes, sunk
	# on a hard climb and lifted on a retro-brake or a free fall.
	var up := (1.0 - p.stance) * k
	var gl_t := Vector3(clampf(-a_b.x * 0.0011, -0.06, 0.06), clampf(-a_b.y * 0.0022, -0.07, 0.05), clampf(-a_b.z * 0.0012, -0.05, 0.07)) * up
	# An NOE kick or blast: the head slammed over to the side (or into the straps on a retro).
	gl_t += Vector3(-p.g_move_side * (0.04 if motion == 0 else 0.07), -0.015, -0.06 if p.g_move_side == 0.0 else 0.0) * p.g_move * k
	g_load = g_load.lerp(gl_t, 1.0 - exp(-(12.0 if gl_t.length_squared() > g_load.length_squared() else 5.0) * dt))

	# Footfalls in the upright stance on the ground: the TSF's stomp in the machine; on foot (out
	# of it: G, or after an eject) the pilot's own boots on whatever's underfoot.
	var on_legs := p.phase == "mech" and p.grounded and not p.noe and not p.hover and model != null
	_walk_k = move_toward(_walk_k, 1.0 if on_legs else 0.0, dt * 3.0)
	_nod = move_toward(_nod, 0.0, dt * 0.04)
	var fell := false
	if model != null:
		fell = model.footfalls != _last_falls
		_last_falls = model.footfalls
	if on_legs and fell:
		# (the footfall timed to the legs' own heel strike, not the old stride count: the planted gait steps at
		# its own rate since 2026-10-17)
		jolt(0.02 + clampf(Vector2(p.vel.x, p.vel.z).length() / 120.0, 0.0, 0.25) * 0.25)  # (2026-10-18: the footfall's shake much lighter, the bob reduced)
		_nod = lerpf(WALK_NOD.x, WALK_NOD.y, model._run) * (0.7 + 0.3 * clampf(Vector2(p.vel.x, p.vel.z).length() / 33.0, 0.0, 1.0))
		if Game.sfx:  # a heavy stomp per footfall: you're on your legs, not hovering
			Game.sfx.play("mech_step", 0.0 + clampf(Vector2(p.vel.x, p.vel.z).length() / 40.0, 0.0, 1.0) * 3.0, 0.08)
	if p.grounded and not p.noe and floor(p.stride / PI) != floor(_last_stride / PI):
		if p.phase == "mech" and model == null:
			jolt(0.1 + clampf(Vector2(p.vel.x, p.vel.z).length() / 120.0, 0.0, 0.25))
			if Game.sfx:  # a heavy stomp per footfall: you're on your legs, not hovering
				Game.sfx.play("mech_step", 0.0 + clampf(Vector2(p.vel.x, p.vel.z).length() / 40.0, 0.0, 1.0) * 3.0, 0.08)
		elif p.phase == "foot" and p.alive:
			jolt(0.05 if p.boosting else 0.025)
			PilotFigure.step_sound(p.pos, p.boosting, 0.0)
	_last_stride = p.stride
	if p.land_n != _land_seen:
		_land_seen = p.land_n
		_dip_v += clampf(p.last_impact, 0.0, 40.0) * 1.1  # 15 m/s: the knees give ~0.9 m
	var dip_to := p.hop_crouch * 0.7 if p.phase == "mech" else 0.0
	for i in parts:
		_dip_v += (-(land_dip - dip_to) * 95.0 - _dip_v * 11.0) * dt / parts
		land_dip = clampf(land_dip + _dip_v * dt / parts, -0.4, 2.5)

	trauma = maxf(trauma - dt * 1.5, 0.0)
	var speed := Vector2(p.vel.x, p.vel.z).length()
	var rumble := 0.06 * p.throttle + clampf(speed / 220.0, 0.0, 1.0) * 0.08 + p.scraping * 0.5 + ground_rumble
	if p.skidding and p.grounded:  # (the landing slide: the feet ploughing, felt through the seat; note #13)
		rumble += clampf((speed - PilotMech.RUN_SPEED) / 30.0, 0.25, 1.0) * 0.16
	if p.noe and p.agl < 12.0:
		rumble += (12.0 - p.agl) / 12.0 * clampf(speed / 150.0, 0.0, 1.0) * 0.12  # ground effect buffeting
	elif not p.noe:
		rumble += wash_rumble * 0.07  # hovering low: the downwash bouncing back off the ground (not the legs' stomp)
	rumble += speed_rumble
	var shake := (trauma * trauma + rumble) * k
	var sh := Vector3(_n(1), _n(2), _n(3))
	if not p.alive:
		shake = 0.0

	if _aim_sweep and t > 3.0:
		var ts := t - 3.0
		_look_test = Vector2(45.0 * sin(ts * 0.7), 5.0 + 22.0 * sin(ts * 1.1))
	if _look_pan != Vector4.ZERO:  # (as V held: the head alone turns, the hull's aim and the guns stay put)
		var u := smoothstep(0.0, 1.0, clampf((t - _look_pan.z) / maxf(_look_pan.w, 0.01), 0.0, 1.0))
		auto_look = Vector2(deg_to_rad(_look_pan.x), deg_to_rad(_look_pan.y)) * u if u > 0.0 else Vector2.INF
	if _look_test != Vector2.ZERO and p.alive:
		p.free_yaw = deg_to_rad(_look_test.x)
		p.aim_pitch = deg_to_rad(_look_test.y)
	_p = p
	_free_look(dt, t)  # (t: seconds since the sortie began)
	# The pilot's head follows the mouse smoothly (sideways slower than up/down: turning
	# your head is easy, but the mech's turning is what you are looking into), and the
	# sensor slews after the aim. Free-look turns the head alone: the sensors keep to the aim
	# (the screens reproject them wherever the head looks), as do the guns.
	_aim_yaw = lerp_angle(_aim_yaw, p.look_yaw(), 1.0 - exp(-7.0 * dt))
	_aim_pitch = lerpf(_aim_pitch, p.aim_pitch, 1.0 - exp(-12.0 * dt))
	head_yaw = _aim_yaw + look.x
	head_pitch = clampf(_aim_pitch + look.y, deg_to_rad(-85.0), deg_to_rad(80.0))
	var want_yaw := _aim_yaw
	var follow := 1.0 - exp(-11.0 * dt)
	s_yaw += clampf((want_yaw - s_yaw) * follow, -4.5 * dt, 4.5 * dt)
	var follow_v := 1.0 - exp(-20.0 * dt)  # tilting the head is quicker than turning the mech
	s_pitch += clampf((_aim_pitch - s_pitch) * follow_v, -6.0 * dt, 6.0 * dt)

	var roll_max := 0.12 if motion == 1 else 0.055  # (SUBTLE: ~3 degrees of lean into a strafe, not 7)
	var roll := clampf(-a_b.x * 0.004, -roll_max, roll_max)
	if model != null and _walk_k > 0.0:
		roll -= model.walk_sway * lerpf(WALK_ROLL.x, WALK_ROLL.y, model._run) * _walk_k * k
	var dip := land_dip * k
	var hov_on: bool = p.hover and p.phase == "mech" and not p.noe and p.alive
	_hov_k = move_toward(_hov_k, 1.0 if hov_on else 0.0, dt * (2.0 if hov_on else 1.4))
	var hov_pos := Vector3.ZERO
	var hov_rot := Vector3.ZERO
	if _hov_k > 0.0:
		var hs := smoothstep(0.0, 1.0, _hov_k) * k * (1.0 if motion == 0 else 1.4) * (1.0 + clampf(p.accel.length() / 60.0, 0.0, 0.5))
		hov_pos = Vector3(sin(t * 1.31 + 0.7) * 0.6 + sin(t * 2.17) * 0.4, sin(t * 1.83) * 0.6 + sin(t * 0.97 + 2.1) * 0.4, 0.0) * 0.010 * hs
		hov_rot = Vector3(sin(t * 1.57 + 1.3) * 0.6 + sin(t * 2.33 + 0.4) * 0.4, 0.0, sin(t * 1.19) * 0.6 + sin(t * 2.01 + 3.0) * 0.4) * deg_to_rad(0.2) * hs
	_rc_v += (-_rc * RECOIL_W * RECOIL_W - _rc_v * 2.0 * RECOIL_Z * RECOIL_W) * minf(dt, 1.0 / 30.0)
	_rc += _rc_v * minf(dt, 1.0 / 30.0)
	pilot_cam.position = head_off + sh * shake * 0.02 + g_load + Vector3(0, -dip * 0.06, -dip * 0.02) + Vector3(0, _rc.x * 2.0, _rc.y) + hov_pos
	if lore and not body and vr == null:
		pilot_cam.position = lore_eye_offset(head_pitch, pilot_cam.position)
	noe_tilt = deg_to_rad(NOE_TILT[clampi(motion, 0, 1)]) * (p.stance if p.phase == "mech" else 0.0)
	pilot_cam.rotation = Vector3(head_pitch - noe_tilt - _nod * _walk_k * k + sh.x * shake * 0.05 + head_off.z * 0.6 + g_load.y * 0.35 + g_load.z * 0.25 - dip * 0.035 + _rc.x + hov_rot.x,
		head_yaw + sh.y * shake * 0.05 + _rc.z, roll + sh.z * shake * 0.04 + hov_rot.z)
	if _camlog:
		LogBatch.out("CAMLOG %.3f roll %.2f pitch %.2f yaw %.2f x %.3f  tilt %.2f  ax %.1f" % [t, rad_to_deg(pilot_cam.rotation.z), rad_to_deg(pilot_cam.rotation.x), rad_to_deg(pilot_cam.rotation.y), pilot_cam.position.x, rad_to_deg(noe_tilt), p.accel.x])
	pilot_cam.fov = fov_base + clampf(speed / 220.0, 0.0, 1.0) * 4.0 + fov_kick
	if vr != null:
		vr.head(pilot_cam)  # (VR: where the headset really is, none of the flat view's head motion)

	var sensor_basis := Basis.from_euler(Vector3(s_pitch, s_yaw, 0.0))
	var eye_h := lerpf(EYE_HEIGHT_UP, EYE_HEIGHT_NOE, p.stance) - land_dip + (model.walk_bob * lerpf(WALK_BOB.x, WALK_BOB.y, model._run) * _walk_k * k if model != null else 0.0)
	# (NOE's drill / buzzsaw: the view rolls and cartwheels with the machine, as the model does (SwordMoves.spin_xf, about
	# its own pivot), the Developer 2026-11-08: "yes, realism and immersion")
	var spin := SwordMoves.spin_xf(model) if model != null and p.phase == "mech" and vr == null else Transform3D.IDENTITY  # (never in VR: a view that cartwheels while the head is still makes the player ill)
	if model != null and p.phase == "mech" and vr == null and spin == Transform3D.IDENTITY:
		spin = preload("res://scripts/spin_view.gd").turn(model, dt)  # (SWORD SPIN VIEW: the 360 slash's turn, if the player wants it)
	var body_world := p.render_basis() * spin.basis
	var jitter := Basis.from_euler(Vector3(_n(4), _n(5), _n(6)) * (rumble * 0.012 + trauma * trauma * 0.02) * k) if vr == null else Basis()  # (VR: the world never shakes about a still head; the controllers buzz instead)
	flash = maxf(flash - dt * 2.5, 0.0)
	_emergency_light()
	_gun_flash = maxf(_gun_flash - dt * 30.0, 0.0)
	_gun_light.visible = _gun_flash > 0.01
	_gun_light.light_energy = _gun_flash
	if body:
		_body_eye(dt, p, spin, k)
		eye_h = lerpf(EYE_HEIGHT_UP, EYE_HEIGHT_NOE, p.stance)  # (the machine's own crouch, landing and gait are in the head's place)
	var mount := Game.to_render(p.render_origin()) + p.render_basis() * (spin * (Vector3(0, eye_h, 0) + eye_off))  # (rolls about the eye: PilotMech.pivot_offset)
	eye_mount = mount
	_eye_abs_was = mount + Game.origin
	if _eyelog and body and model != null and p.accel.length() > 100.0 and Engine.get_process_frames() % 8 == 0:
		var fb := body_world * pilot_cam.basis
		var hits := {}
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.is_visible_in_tree() or mi.layers == HEAD_LAYER:
				continue
			var inv := mi.global_transform.affine_inverse()
			var bx := mi.mesh.get_aabb()
			for d in [0.6, 1.0, 1.5, 2.0, 3.0]:
				for dn in [0.2, 0.4, 0.6]:
					if bx.has_point(inv * (mount + fb * Vector3(0.0, -dn * d, -d))):
						hits[String(model.get_path_to(mi))] = "%.1f" % d if not hits.has(String(model.get_path_to(mi))) else hits[String(model.get_path_to(mi))]
		LogBatch.out("EYEBLOCK %.2f %s" % [t, hits])
	# NEW (see view_rig): fit the main sensor to the pilot's view; the side and chin sensors rest.
	var jit_amp := (rumble * 0.012 + trauma * trauma * 0.02) * k
	rig_new = not lore and view_rig == 1 and side_feeds and _fit_main(jit_amp)
	var sides_live := side_feeds and not rig_new and not lore  # (LORE: the main sensor alone, turned with the head)
	# Which side/chin sensors take a picture this frame.
	var due := 0  # 1: left, 2: right and chin
	if sides_live:
		if not _side_on:
			_side_t = 1.0  # back on screen: fresh pictures straight away
			_side_next = false
		_side_t += dt
		if _side_next:
			due = 2
			_side_next = false
		elif _side_t >= 1.0 / side_hz:
			_side_t = fmod(_side_t, 1.0 / side_hz)
			due = 1
			_side_next = true
	_side_on = sides_live
	_vr_world = body_world
	if lore:
		_feeds_retinal(body_world, jitter, mount)
	elif rig_new:
		_feeds_new(body_world, jitter, mount)
	else:
		_feeds_classic(body_world, jitter, mount, sensor_basis, due)
	_sword_view(dt)
	if _prof:
		_prof_views(dt)

	_screens(dt, p)
	dress.update(dt, p, lasers)  # sticks (on springs, from the inputs), hands, switches, lamps
	if fp_arms:
		var sway := Vector3(-a_b.x, -a_b.y, a_b.z).limit_length(40.0) * 0.006 * k
		# (on the aim, as the main sensor rides in CLASSIC: the guns stay put in the view)
		fp_arms.follow(Transform3D(body_world * sensor_basis * jitter, mount), p, sway, dt, Game.weapons.use_pintles and not Game.weapons.pylon_reloading())
		if vr != null:
			vr.aim_arms(fp_arms, body_world)  # (VR: each arm on its own hand's aim, not the sensor's)

	var blink := fmod(t, 0.4) < 0.2
	_lamp("LASER", Color(1, 0.1, 0.08), lasers.level >= 2 and (blink or lasers.level == 3), lasers.level == 1)
	_lamp("CAUTION", Color(1, 0.6, 0.1), trauma > 0.5 or p.scraping > 0.3 or (p.servo.overload and blink), p.servo.strain > 75.0)  # (SERVO STRAIN: ServoStrain)
	_lamp("PROP", Color(1, 0.6, 0.1), p.propellant < 25.0 and blink, p.propellant < 50.0)
	_lamp("HEAT", Color(1, 0.6, 0.1), p.overheated or (p.heat > 75.0 and blink), p.heat > 50.0)
	_lamp("ASSIST", Color(0.3, 1.0, 0.5), p.assist, false)
	_lamp("NOE", Color(0.3, 0.8, 1.0), p.noe, false)
	for m in mfds:
		m.player = p


## Lean over the lap as the pilot looks down. Keep translation out of the sensor and VR poses.
static func lore_eye_offset(pitch: float, motion_offset: Vector3) -> Vector3:
	var lean := smoothstep(deg_to_rad(26.0), deg_to_rad(85.0), -pitch)
	var offset := motion_offset.lerp(motion_offset.limit_length(0.045), lean)
	return offset + Vector3(0.0, 0.035, -0.26) * lean


## NEW: the main sensor's off-centre frustum, fitted to what the pilot can see of the panels from
## the eye point (the panels look the feed up along the line from there). The pilot camera's eight
## edge rays (corners and mid-edges), from where the head really is, meet the panels somewhere
## between 1.55 m (the front screen's middle, the nearest) and 3.2 m (the side screens' far edges):
## both ends of each, seen from the eye point in the head's own frame, bound the picture needed;
## plus a margin for the sensor's shake. False (CLASSIC this frame) if the head is out of the seat.
func _fit_main(jit_amp: float) -> bool:
	var eye := pilot_cam.position
	if eye.length() > (VrRig.HEAD_MAX if vr != null else NEW_HEAD_MAX):
		return false
	var cb := pilot_cam.basis
	var inv := cb.transposed()
	var tv := tan(deg_to_rad(pilot_cam.fov) * 0.5)
	var vsz := get_viewport().get_visible_rect().size
	var th := tv * vsz.x / maxf(vsz.y, 1.0)
	if vr != null:  # (VR: what the headset's two eyes see, wider than the head camera the HUD is laid out to; the Developer 2026-12-06: the picture ran out, smeared, at the left of the view)
		th = VrRig.SEE_TAN.x
		tv = VrRig.SEE_TAN.y
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var e2 := eye.length_squared()
	for ix in 3:
		for iy in 3:
			if ix == 1 and iy == 1:
				continue
			var d := (cb * Vector3((ix - 1) * th, (iy - 1) * tv, -1.0)).normalized()
			var b := eye.dot(d)
			for r in [1.55, 3.2]:
				var s := -b + sqrt(maxf(b * b - (e2 - r * r), 0.0))
				var q := inv * (eye + d * s)
				if q.z > -0.05:
					return false
				var tp := Vector2(q.x / -q.z, q.y / -q.z)
				lo = lo.min(tp)
				hi = hi.max(tp)
	var fsz := Vector2(feeds[0]["tex"].get_size())
	var asp := fsz.x / maxf(fsz.y, 1.0)
	var m := 0.02 + jit_amp * 1.8  # (the edge rays bow a little between the samples; the shake)
	var half := maxf((hi.y - lo.y) * 0.5, (hi.x - lo.x) * 0.5 / asp) + m
	if half > (maxf(NEW_TAN_MAX, VrRig.SEE_TAN_MAX) if vr != null else NEW_TAN_MAX):
		return false
	_fit = Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, half)
	return true


## NEW: the main sensor along the pilot's head, on the fitted frustum; the side and chin sensors idle.
func _feeds_new(body_world: Basis, jitter: Basis, mount: Vector3) -> void:
	var cb := pilot_cam.basis
	var cam: Camera3D = feeds[0]["cam"]
	cam.global_transform = Transform3D(body_world * cb * jitter, mount)
	cam.projection = Camera3D.PROJECTION_FRUSTUM
	cam.size = 2.0 * cam.near * _fit.z
	cam.frustum_offset = Vector2(_fit.x, _fit.y) * cam.near
	var fsz := Vector2(feeds[0]["tex"].get_size())
	_main_inv = cb.transposed()
	_main_tv = _fit.z
	_main_th = _fit.z * fsz.x / maxf(fsz.y, 1.0)
	for fd in feeds:
		feed_param(fd, &"use_own", false)
		feed_param(fd, &"main_tan_c", Vector2(_fit.x, _fit.y))
		feed_param(fd, &"flash", flash)
		feed_param(fd, &"main_inv", _main_inv)
		feed_param(fd, &"main_tan_h", _main_th)
		feed_param(fd, &"main_tan_v", _main_tv)
		feed_param(fd, &"static_amount", static_amount)
		feed_param(fd, &"debug_src", 1 if _ckdebug else 0)


## THE TSF'S OWN BODY: where the eye is, in the machine's real head (eye_off). The model is posed after this runs, so it's
## last frame's head in last frame's hull, carried on to this one. The gait's rise and fall is cut to the walk's own share
## (WALK_BOB), the rest of the body moving under a steady head.
func _body_eye(dt: float, p: PilotMech, spin: Transform3D, k: float) -> void:
	var was := _hull_was
	var had := _hull_set
	_hull_was = Transform3D(p.render_basis(), p.render_origin()) * spin
	_hull_set = true
	if not had or p != Game.player or p.phase != "mech" or model == null or not is_instance_valid(model) or not model.is_inside_tree():
		_eye_s = Vector3.INF
		_loc_was = Vector3.INF
		eye_off = Vector3.ZERO
		return
	if _eye_mdl != model:
		_eye_mdl = model
		_eye_in_head = _head_eye(model)
	var at := model.head.global_transform * _eye_in_head + Game.origin
	if _eyelog and _eye_abs_was.is_finite():
		var gap := was.basis.inverse() * (_eye_abs_was - at)  # (the camera off the head's eye last frame, hull frame)
		LogBatch.out("EYELOG %.2f gap %.2f m (x %+.2f y %+.2f z %+.2f)  %d km/h  accel %.0f  lean %.1f deg  stance %.2f" % [t, gap.length(), gap.x, gap.y, gap.z, int(p.speed_kmh()), p.accel.length(), rad_to_deg(p.ff_lean.length()), p.stance])
	var loc := was.affine_inverse() * at
	if not model.down_active():
		loc.y -= model.walk_bob * (1.0 - lerpf(WALK_BOB.x, WALK_BOB.y, model._run) * k)
	# (the Developer 2026-12-14: "it doesnt keep up with the TSF when it boosts hard, camera clips into the shoulder or moves out of
	# the body slightly": a hard burn throws the head 15-20 m/s across the hull as the pose changes, and the eye, eased after a head
	# seen a frame late, trailed it by up to 1.3 m. Now the head is carried on a frame at its own speed, and the ease may trail
	# that by BODY_TRAIL at most: the gait's twitches still eased, a big move followed at once)
	var fresh := not _eye_s.is_finite() or not _loc_was.is_finite() or _eye_s.distance_to(loc) > 8.0
	var now := loc if fresh or _loc_dt <= 0.0 else loc + (loc - _loc_was).limit_length(BODY_LEAD_MAX * _loc_dt) * (dt / _loc_dt)
	_loc_was = loc
	_loc_dt = dt
	if fresh:
		_eye_s = now
	else:
		_eye_s = _eye_s.lerp(now, 1.0 - exp(-BODY_EASE * dt))
		_eye_s = now + (_eye_s - now).limit_length(BODY_TRAIL)
	eye_off = _eye_s - Vector3(0, lerpf(EYE_HEIGHT_UP, EYE_HEIGHT_NOE, p.stance), 0)


## The eye in a machine's head, in the head's own frame: BODY_EYE off the middle of its meshes.
static func _head_eye(m: MechModel) -> Vector3:
	var box := AABB()
	var any := false
	var inv := m.head.global_transform.affine_inverse()
	for mi: MeshInstance3D in m.head.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var b := (inv * mi.global_transform) * mi.mesh.get_aabb()
		box = box.merge(b) if any else b
		any = true
	return box.get_center() + box.size * BODY_EYE if any else Vector3(0.0, 0.7, -0.3)


## The machine's head out of the view from inside it (on), or back for the cameras outside.
const SwordLens = preload("res://scripts/sword_lens.gd")
var sword_lens: SwordLens

func _sword_view(dt:float):
	if not lore or not body or not is_instance_valid(model) or not model.gs_sensor or not is_instance_valid(sensor_cam):
		if sword_lens!=null:sword_lens.reset()
		return
	var swing := SwordGround.Chain.active(model) or (model.sword_act == "ground" and SwordGround.is_spin(model.sword_var))
	var cut := model.sword_held and not model.fallen and (swing or model.sword_act in ["slash", "arc", "levi", "drill", "saw", "plunge"] or (model.sword2_held and model.sword2_act == "slash"))
	if cut and sword_lens==null:
		sword_lens=SwordLens.new()
		tree_exiting.connect(sword_lens.dispose,CONNECT_ONE_SHOT)
	if sword_lens!=null:sword_lens.update(sensor_cam,model,cut,dt)

func body_show(m: MechModel, on: bool) -> void:
	if not on and sword_lens!=null:sword_lens.reset()
	sensor_cam.cull_mask = (sensor_cam.cull_mask & ~HEAD_LAYER) | MoveCam.OWN_LAYER  # (MoveCam has the machine on its own layer while a sword's out)
	sensor_cam.near = BODY_NEAR
	if m.gs_sensor != on:
		m.sword_sensor(on)
	if m.fp_body != on:
		m.fp_body = on  # (FpBody: the guns' first-person offsets, data/fp_body_tune.json; the cameras outside see it as posed)
		m.fp_body_w.fill(-1.0)
	for vi: VisualInstance3D in m.head.find_children("*", "VisualInstance3D", true, false):
		if on and vi.layers in [1, MoveCam.OWN_LAYER]:
			vi.layers = HEAD_LAYER
		elif not on and vi.layers == HEAD_LAYER:
			vi.layers = 1


## LORE, THE RETINAL VIEW: the main sensor on the pilot's own line of sight, a little wider than the pilot's view (the
## shake's margin), its picture behind the faded cockpit (CockpitLore.build's quad looks it up per pixel).
const RETINAL_MARGIN := 4.0  # degrees on the sensor's FOV over the pilot camera's


## VR, the game paused (update isn't called then): the head still turns, so the world's picture is taken where it looks now.
func vr_still() -> void:
	vr.head(pilot_cam)
	if lore and vr.inside:
		_feeds_retinal(_vr_world, Basis(), eye_mount)


var _vr_world := Basis()  # (the machine's turn when the picture was last taken)


func _feeds_retinal(body_world: Basis, jitter: Basis, mount: Vector3) -> void:
	var cb := pilot_cam.basis
	var cam: Camera3D = feeds[0]["cam"]
	if cam.projection != Camera3D.PROJECTION_PERSPECTIVE:
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = minf(pilot_cam.fov + RETINAL_MARGIN, 150.0) if vr == null else vr.see_fov(feeds[0]["tex"])  # (VR: what both of the headset's eyes see, not the HUD's camera)
	cam.global_transform = Transform3D(body_world * cb * jitter, mount)
	if retinal_bg == null:
		return
	var fsz := Vector2(feeds[0]["tex"].get_size())
	var tv := tan(deg_to_rad(cam.fov) * 0.5)
	retinal_bg.set_shader_parameter(&"main_inv", cb.transposed())
	retinal_bg.set_shader_parameter(&"tan_v", tv)
	retinal_bg.set_shader_parameter(&"tan_h", tv * fsz.x / maxf(fsz.y, 1.0))
	var want := 1.0 if screens == "video" else 0.0
	var dt := get_process_delta_time()
	if want != _retinal_want:
		# (the switch's light and sound only for the switch, N, and for the picture coming up. The feeds failing or killed
		# (the screens "dark" or the pod's "fault", never "off") take it away at once and in silence: CockpitDeath, HatchCam.)
		_retinal_fx = not retinal_quiet and (want > 0.5 or screens == "off")
		if retinal_k >= 0.0 and _retinal_want >= 0.0 and _retinal_fx and Game.sfx:
			Game.sfx.play("retinal_on" if want > 0.5 else "retinal_off", RETINAL_SFX_DB, 0.02)  # (tools/retinal_sfx.py)
		_retinal_want = want
	var rk := want if retinal_k < 0.0 else move_toward(retinal_k, want, dt / (CockpitLore.FADE_IN_S if want > retinal_k else (CockpitLore.FADE_OUT_S if _retinal_fx else CockpitLore.FAIL_S)))
	if rk != retinal_k or Game.lore_seat != _lore_seat:  # (and AESTHETICS > LORE COCKPIT SEAT switched: at once)
		retinal_k = rk
		_lore_seat = Game.lore_seat
		CockpitLore.fade(self, smoothstep(0.0, 1.0, rk))
		retinal_bg.set_shader_parameter(&"reveal", rk)  # (the picture opening from the eye-line: shaders/retinal_world)
		if retinal_edge != null:  # (.. and the light on its edges, over the cockpit: shaders/retinal_edge)
			retinal_edge.visible = rk > 0.0 and rk < 1.0 and _retinal_fx
			(retinal_edge.material_override as ShaderMaterial).set_shader_parameter(&"reveal", rk)
	# (the opening itself is the fade now: the picture only dims at the very start of it, and a little while it powers up)
	_ripple_tick(dt)
	retinal_bg.set_shader_parameter(&"static_amount", static_amount)  # (snow over it: a hit, the feeds failing)
	var vf := smoothstep(0.0, 0.4, retinal_k) * (lerpf(0.0 if static_amount > 0.25 else 0.45, 1.0, smoothstep(0.0, 1.0, video_fade)) if screens == "video" else 1.0)  # (failing: HatchCam's flicker in full)  # (going off, the last picture closes with it)
	if vr != null:
		if not vr.inside:
			vf = 0.0  # (a camera outside has the picture: it's on VR's sheet)
		if not _vr_tan_set:
			_vr_tan_set = true
			retinal_bg.set_shader_parameter(&"vr_tan", VrRig.SEE_TAN)
			if retinal_edge != null:
				(retinal_edge.material_override as ShaderMaterial).set_shader_parameter(&"vr_tan", VrRig.SEE_TAN)
	retinal_bg.set_shader_parameter(&"brightness", vf)
	retinal_bg.set_shader_parameter(&"flash", flash)


## CLASSIC (and NEW's fallback): the main sensor after the aim at its own fixed FOV, the side and chin
## sensors after it (the chin one hull-fixed), at side_hz and reprojected for the turn.
func _feeds_classic(body_world: Basis, jitter: Basis, mount: Vector3, sensor_basis: Basis, due: int) -> void:
	var c0: Camera3D = feeds[0]["cam"]
	if c0.projection != Camera3D.PROJECTION_PERSPECTIVE:
		c0.projection = Camera3D.PROJECTION_PERSPECTIVE
	for fi in feeds.size():
		var fd: Dictionary = feeds[fi]
		# The chin sensor is fixed to the hull, like its screen: whatever way the pilot looks, the
		# whole chin screen stays covered (no stretched edges). The others follow the head.
		var base: Basis = Basis() if float(fd["pitch"]) < -0.1 else sensor_basis
		var rel: Basis = base * Basis.from_euler(Vector3(fd["pitch"], fd["yaw"], 0.0))
		var cam: Camera3D = fd["cam"]
		cam.global_transform = Transform3D(body_world * rel * jitter, mount)
		var tv := tan(deg_to_rad(cam.fov) * 0.5)
		var vp_size := Vector2(fd["tex"].get_size())
		var inv := rel.transposed()
		if fi == 0:
			_main_inv = inv
			_main_th = tv * vp_size.x / maxf(vp_size.y, 1.0)
			_main_tv = tv
		else:
			if due == fi or (due == 2 and fi == 3):
				(fd["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
				if _bench_slice > 0.0:  # (its last picture's cost: one more picture of it this frame)
					var rid := (fd["vp"] as Viewport).get_viewport_rid()
					_bench_side_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
					_bench_side_draws += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				fd["shot"] = (body_world * rel).transposed()  # world -> this sensor, when the picture is taken
			inv = (fd["shot"] as Basis) * body_world  # the cockpit has turned with the mech since
		if fi != 0 or feeds.size() <= 3:
			feed_param(fd, &"sensor_inv", inv)
			feed_param(fd, &"tan_v", tv)
			feed_param(fd, &"tan_h", tv * vp_size.x / maxf(vp_size.y, 1.0))
		if fi == 3:  # the front screens' fallback is the chin sensor too
			feed_param(feeds[0], &"sensor_inv", inv)
			feed_param(feeds[0], &"tan_v", tv)
			feed_param(feeds[0], &"tan_h", tv * vp_size.x / maxf(vp_size.y, 1.0))
		feed_param(fd, &"flash", flash)
		feed_param(fd, &"main_inv", _main_inv)
		feed_param(fd, &"main_tan_h", _main_th)
		feed_param(fd, &"main_tan_v", _main_tv)
		feed_param(fd, &"static_amount", static_amount)
		feed_param(fd, &"use_own", true)
		feed_param(fd, &"main_tan_c", Vector2.ZERO)
		feed_param(fd, &"debug_src", 1 if _ckdebug else 0)


static var _smooth_shader: Shader


## The screens sample the sensor pictures smoothly (filter_linear: SHARP / NATIVE graphics) or as
## hard pixels (RETRO). The same shader with its samplers' filter swapped; parameters carried over.
func set_smooth(on: bool) -> void:
	var plain: Shader = load("res://shaders/screen_feed.gdshader")
	if on and _smooth_shader == null:
		_smooth_shader = Shader.new()
		_smooth_shader.code = plain.code.replace("filter_nearest", "filter_linear")
	var sh: Shader = _smooth_shader if on else plain
	for fd in feeds:
		var mat: ShaderMaterial = fd["mat"]
		if mat.shader == sh:
			continue
		var keep := {}
		for u in mat.shader.get_shader_uniform_list():
			keep[u["name"]] = mat.get_shader_parameter(u["name"])
		mat.shader = sh
		for k in keep:
			if keep[k] != null:
				mat.set_shader_parameter(k, keep[k])


## Rain on the sensors' lenses (Weather.screen_rain: 0 at SKY / WEATHER FX LOW), and how fast the
## machine is going (the drops run back): every feed screen, sent only when changed.
func set_rain(k: float, speed: float) -> void:
	for fd in feeds:
		feed_param(fd, &"rain", k)
		feed_param(fd, &"rain_speed", snappedf(clampf(speed / 120.0, 0.0, 1.0), 0.02) if k > 0.0 else 0.0)


## The panels' SCREEN LOOK (Game.GFX "screenlook": 0 CURRENT .. 5 GLASS; screen_feed.gdshader).
func set_look(i: int) -> void:
	for fd in feeds:
		feed_param(fd, &"look", i)


## Switch what the panels show (see `screens`). Video swaps the feed materials straight back.
func set_screens(mode: String) -> void:
	if mode == screens:
		return
	var was := screens
	screens = mode
	screen_t = 0.0
	_splash_t = 1.0  # draw the new page at once
	if mode == "video":
		for i in panels.size():
			panels[i].material_override = feeds[_panel_feed(i)]["mat"]
		video_fade = 0.0  # the picture powers up rather than cutting straight in
		_apply_video_fade()
		return
	if mode == "dark" or was == "dark":
		screen_power = 0.0 if was == "dark" else screen_power
	if was == "video":
		screen_roll = 1.0  # the picture tears away
	for i in panels.size():
		var kind: String = PANEL_SPLASH[i] if i < PANEL_SPLASH.size() else "strip"
		panels[i].material_override = _splash_kind(kind)["mat"]


## The video panels' brightness while the picture powers up: a quick flicker, then an eased rise.
func _apply_video_fade() -> void:
	var k := video_fade
	var b := k * k * (3.0 - 2.0 * k)  # smoothstep
	if k < 0.35:
		b *= 0.55 + 0.45 * float(int(k * 40.0) % 2)  # tube flicker as it strikes
	for f in feeds:
		(f["mat"] as ShaderMaterial).set_shader_parameter(&"brightness", b)


func _panel_feed(i: int) -> int:
	return [0, 1, 2, 0, 3][i] if i < 5 else 0


## A splash page (its little viewport and the panel material showing it), built on first use.
func _splash_kind(kind: String) -> Dictionary:
	if _splash.has(kind):
		return _splash[kind]
	var vp := SubViewport.new()
	vp.disable_3d = true
	vp.size = {"main": Vector2i(448, 280), "side": Vector2i(200, 224), "strip": Vector2i(384, 150)}[kind]
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var page := FeedSplash.new()
	page.kind = kind
	page.size = Vector2(vp.size)
	vp.add_child(page)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/screen_splash.gdshader")
	mat.set_shader_parameter(&"page", vp.get_texture())
	_splash[kind] = {"vp": vp, "page": page, "mat": mat}
	return _splash[kind]


## Per frame while the panels show the operating screen: its clock, power, and a redraw a few
## times a second (each page is a tiny 2D viewport rendered once per redraw).
func _screens(dt: float, p: PilotMech) -> void:
	if screens == "video":
		if video_fade < 1.0:
			video_fade = minf(video_fade + dt / VIDEO_FADE_T, 1.0)
			_apply_video_fade()
		return
	screen_t += dt
	screen_power = move_toward(screen_power, 0.0 if screens == "dark" else 1.0, dt * (3.0 if screens == "dark" else 2.5))
	screen_roll = move_toward(screen_roll, 0.0, dt * 2.5)
	_splash_t += dt
	var redraw := _splash_t >= 1.0 / SPLASH_HZ
	if redraw:
		_splash_t = 0.0
	for kind in _splash:
		var sp: Dictionary = _splash[kind]
		var mat: ShaderMaterial = sp["mat"]
		mat.set_shader_parameter(&"power", screen_power)
		mat.set_shader_parameter(&"roll", screen_roll)
		mat.set_shader_parameter(&"flash", flash)
		if redraw and screens != "dark":
			var page: FeedSplash = sp["page"]
			page.mode = screens
			page.t = screen_t
			page.p = p
			page.callsign = unit_label
			page.queue_redraw()
			(sp["vp"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


## Set a feed screen's shader parameter only when it changed.
func feed_param(fd: Dictionary, key: StringName, v: Variant) -> void:
	var last: Dictionary = fd["set"]
	if not last.has(key) or last[key] != v:
		last[key] = v
		(fd["mat"] as ShaderMaterial).set_shader_parameter(key, v)


## --prof: draw calls of each view's last picture (main, left, right, chin) and the cockpit's own.
func _prof_views(dt: float) -> void:
	_prof_t += dt
	if _prof_t < 2.0:
		return
	_prof_t = 0.0
	var out := "PROF view draws"
	for vp in [feeds[0]["vp"], feeds[1]["vp"], feeds[2]["vp"], feeds[3]["vp"], get_viewport()]:
		out += " %d" % RenderingServer.viewport_get_render_info((vp as Viewport).get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	print(out + "  (main left right chin cockpit)  view %s  fit c(%.2f, %.2f) half %.2f (classic 0.65)" % [
		"NEW" if rig_new else "CLASSIC", _fit.x, _fit.y, _fit.z])


func _lamp(name: String, c: Color, on: bool, dim: bool) -> void:
	var col := c if on else (c * 0.45 if dim else c * 0.12)
	col.a = 1.0
	if _lamp_col.get(name) == col:
		return  # (unchanged: a material write every frame each was ~25 us a lamp, six lamps: bench_lj_hold 2026-10-22)
	_lamp_col[name] = col
	(lamps[name] as StandardMaterial3D).albedo_color = col


var _lamp_col := {}  # lamp -> the colour last written


func _n(i: int) -> float:
	return _noise.get_noise_2d(t * 23.0, i * 37.0)


func _panel(pos: Vector3, size: Vector2, rot: Vector3, feed_i: int) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = feeds[feed_i]["mat"]
	mi.position = pos
	mi.rotation_degrees = rot
	add_child(mi)
	panels.append(mi)


## The flight sticks' model (2026-10-19, the Developer: sleeker sticks; tools/blender/cockpit_stick.py ->
## assets/cockpit/stick_grip.glb): the straight shaft and the contoured HOTAS grip ("stick", tilting with the
## stick node), the rubber boot's skirt at its foot ("boot", static) and its bellows ("boot_top", tilting with the
## stick, its foot inside the skirt), vertex-coloured, one shared material; the left stick mirrored. False if the
## model is missing (the box stick then). The grip keeps the
## old one's frame (the hands' grip at y 0.36) and its top at the buttons' height (CockpitDress._build_moving).
## --ck-sticks=classic keeps the boxes (captures).
var stick_model := false
var triggers: Array[Node3D] = []  # the sticks' trigger blades (v2 model), left then right
const STICK_TRIGGER_PIVOT := Vector3(0.0, 0.407, -0.05)  # (tools/blender/cockpit_stick.py TRIGGER_PIVOT)
static var _stick_meshes := {}


## THE KEYBOARD'S WELL (the Developer 2026-11-09: "just a simple keyboard shaped panel, recessed down into the column, with a sliding panel that covers it
## when its not in use"): the left console's box with a real hole in its top (a body and four top slabs, one mesh, the same local space so its triplanar
## panel lines don't move), and the cover, cut from the same surface so shut it matches, sliding outboard under the top. POTATO: the plain box.
const KBD_HOLE := Rect2(-0.878, -0.205, 0.188, 0.09)  # world x, z: clear of the panel lines on the console's surface (the Developer 2026-11-09: "dont overlay it on existing lines")
const KBD_DEPTH := 0.06  # (cockpit_switches.py WELL)
var kbd_cover: Node3D  # (the retracting shutter's node, at the hole's centre on the console's top: CockpitDress)


func _side_console(side: float) -> void:
	var sz := Vector3(0.6, 0.45, 1.3 * CONSOLE_K)
	var at := Vector3(side * 0.9, -1.25, console_z(-0.35))
	if side > 0.0 or low_detail():
		_box(sz, at, Vector3.ZERO, _console_mat())
		return
	var t := KBD_DEPTH
	var y1 := sz.y * 0.5
	var x0 := -sz.x * 0.5
	var x1 := sz.x * 0.5
	var z0 := -sz.z * 0.5
	var z1 := sz.z * 0.5
	var hx0 := KBD_HOLE.position.x - at.x
	var hx1 := KBD_HOLE.end.x - at.x
	var hz0 := KBD_HOLE.position.y - at.z
	var hz1 := KBD_HOLE.end.y - at.z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yt := y1 - t * 0.5
	for b: Array in [[Vector3(sz.x, sz.y - t, sz.z), Vector3(0, -t * 0.5, 0)],
			[Vector3(hx0 - x0, t, sz.z), Vector3((x0 + hx0) * 0.5, yt, 0)], [Vector3(x1 - hx1, t, sz.z), Vector3((x1 + hx1) * 0.5, yt, 0)],
			[Vector3(hx1 - hx0, t, hz0 - z0), Vector3((hx0 + hx1) * 0.5, yt, (z0 + hz0) * 0.5)], [Vector3(hx1 - hx0, t, z1 - hz1), Vector3((hx0 + hx1) * 0.5, yt, (z1 + hz1) * 0.5)]]:
		var bm := BoxMesh.new()
		bm.size = b[0]
		st.append_from(bm, 0, Transform3D(Basis(), b[1]))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _console_mat()
	mi.position = at
	add_child(mi)
	kbd_cover = Node3D.new()
	kbd_cover.position = Vector3(KBD_HOLE.position.x + KBD_HOLE.size.x * 0.5, at.y + y1, KBD_HOLE.position.y + KBD_HOLE.size.y * 0.5)
	add_child(kbd_cover)


## THE LOW-DETAIL COCKPIT (the Developer 2026-11-09: "save the old models etc as a low performance cockpit available for potato players"):
## on the POTATO preset (MODEL DETAIL: potato) the old box switches, box seat and box sticks. --ck-classic forces it.
static func low_detail() -> bool:
	return Game.gfx_sel.get("models", "") == "potato" or "--ck-classic" in OS.get_cmdline_user_args()


func _stick_model(stick: Node3D, side: float) -> bool:
	if "--ck-sticks=classic" in OS.get_cmdline_user_args() or low_detail():
		return false
	if _stick_meshes.is_empty():
		var path := "res://assets/cockpit/stick_grip.glb"
		if not ResourceLoader.exists(path):
			return false
		var sc := (load(path) as PackedScene).instantiate()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.55
		m.metallic = 0.15
		for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
			_stick_meshes[String(mi.name)] = mi.mesh
		_stick_meshes["mat"] = m
		sc.free()
	if not _stick_meshes.has("stick") or not _stick_meshes.has("boot"):
		return false
	if _stick_meshes.has("trigger"):  # (v2: the trigger blade on its pivot, CockpitDress pulls it when firing)
		var tg := Node3D.new()
		tg.position = STICK_TRIGGER_PIVOT * Vector3(-1.0 if side < 0.0 else 1.0, 1.0, 1.0)
		stick.add_child(tg)
		var tmi := MeshInstance3D.new()
		tmi.mesh = _stick_meshes["trigger"]
		tmi.material_override = _stick_meshes["mat"]
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tmi.scale = Vector3(-1.0 if side < 0.0 else 1.0, 1.0, 1.0)
		tg.add_child(tmi)
		triggers.append(tg)
	for k in ["stick", "boot", "boot_top"]:
		if not _stick_meshes.has(k):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _stick_meshes[k]
		mi.material_override = _stick_meshes["mat"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(-1.0 if side < 0.0 else 1.0, 1.0, 1.0)
		if k != "boot":  # (the bellows rides with the stick, from inside the static skirt: the opening stays covered)
			stick.add_child(mi)
		else:
			mi.position = stick.position
			add_child(mi)
	stick_model = true
	return true


## Ace's polaroid on the left wall (the Developer 2026-10-20, Frog Squad; a Simpsons nod): the photo (the Frog
## Squad cutscene's salute) taped up, a post-it stuck beneath it: "Do it for him". On the wall's inner face
## (x -2.79), a little tilted, lit by the cockpit's own light.
const ACE_AT := Vector3(-2.77, 0.45, 0.9)  # (2 cm off the wall: no depth fight)


func _ace_photo() -> void:
	var items := [["res://assets/cockpit/ace_polaroid.png", Vector2(0.46, 0.56), ACE_AT, -4.0],
			["res://assets/cockpit/postit_doitforhim.png", Vector2(0.3, 0.3), ACE_AT + Vector3(0.012, -0.305, 0.03), 6.0]]
	# (and a pinup beside it, the Developer 2026-10-20: a FRONTLINE glamour-magazine cover; which one, or none,
	# is the player's choice at the hangar's TSF terminal: scripts/cockpit_pinup.gd, the Captain's by default)
	var pin := CockpitPinup.chosen()
	if pin != "":
		items.append([CockpitPinup.texture_path(pin), Vector2(0.84, 1.26), Vector3(-2.775, 0.4, 1.6), 2.0])
	for it in items:
		var q := QuadMesh.new()
		q.size = it[1]
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(String(it[0]))
		m.roughness = 0.9
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (facing into the cockpit, +x: the quad's front is +z, turned to +x; rolled a few degrees)
		mi.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.BACK, deg_to_rad(float(it[3]))), it[2])
		add_child(mi)


func _box(size: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	add_child(mi)
	return mi


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.6
	m.metallic = 0.3
	return PropDetail.std(m, "metal", 1.0)  # (painted steel: seams, rivets, scuffs)
