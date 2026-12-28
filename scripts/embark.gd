class_name Embark
extends Node
## Boarding and leaving the TSF, for immersion. Our own sequence: the chest hatch (the V prow)
## swings up into an awning, the cockpit block slides out of the chest bay, a telescoping lift
## lowers its platform from under the block to the ground, the pilot rides it up and climbs in;
## the block slides home, the hatch seals, and the screens boot (FeedSplash's boot log) before the
## sensor feed comes up and the pilot has control.
##
##   Mission start (the mission JSON's "embark": true, standing on the pad): ~10.5 s, skippable
##   after 1 s with Space or G. Off for autopilot tests unless --embark (--noembark forces it off).
##   "embark": "boot" (a start in the field: a FARP, a post, already deployed; a sortie's start pack
##   "intro"): no boarding, the hatch already sealed: only the start-up, ~4 s (start_boot): dark
##   screens, the head down at the pods and the hands throwing the start-up switches, the boot log
##   and the system voice, the feed.
##   Skippable the same way. Every human plays their own locally; nothing waits on it over the net.
##   G in the machine: get out. Only stopped on the legs, out of combat (nothing hit you, you
##   fired nothing and no Laser had you for COMBAT_QUIET s, nothing on the hull or within
##   MELEE_R), and not where a story beat forbids it. The reverse plays (~6.6 s) and you're on
##   foot beside the TSF with LastResort's on-foot controls. The BETA hunt a pilot on foot as they
##   always do: getting out near them is deadly, on purpose.
##   G on foot within REACH of your standing TSF: back in (the embark, from where you stand).
##
## MechModel's boarding hooks (set_hatch / set_lift / entry_point / lift_point) draw it; the
## network carries only PilotMech.board_bits (hatch open, lift down) and the phase.
##
## BOARDING B, the belly shaft hoist (the Developer 2026-10-23; docs/cockpit_access_eject_rescue.md), the default on a
## machine whose build has the belly (MechModel.has_belly: the Kagerou): BoardingB's timelines instead of the lift's.
## The machine waits on its knee (parked at a mission start; left so after you get out); boarding, the block backs on
## its rails, the hatch cracks, the belly doors swing out and the winch drops the cable between the knees; you clip
## into the stirrup and ride up inside the silhouette, climb over the sill into the seat, look down the lit shaft a
## moment, then the doors shut, the seal, the boot, and the machine stands up by itself before you have it (~12.3 s
## from a parked machine, +2.5 s from standing). G aboard plays it backwards (~8.4 s: the kneel, out, down the cable,
## clear). Other players see it from PilotMech.board_code (BoardingB.encode: the timeline and its time).
## --board=lift: the old platform lift (and the hatch awning) instead, kept for comparison.

const SKIP_AFTER := 1.0
const REST_AIM := -0.7  # rad: the arms' aim while boarding (rifles down, out of the way)
const REACH := 14.0  # m from the lift's foot to get back in
const COMBAT_QUIET := 8.0  # s since the last hit / shot / Laser lock before you may get out
const MELEE_R := 60.0  # BETA this close: you're in a fight

# The embark timeline (s).
const E_HATCH := Vector2(0.0, 1.4)
const E_LIFT_DOWN := Vector2(1.0, 2.8)
const E_WALK := Vector2(0.5, 3.0)
const E_RIDE := Vector2(3.1, 5.4)
const E_CLIMB := Vector2(5.4, 6.2)
const E_CUT := 6.3  # into the cockpit: dark screens, the hatch closing outside
const E_SEAL := 6.9
const E_BOOT := 7.3
const E_FEED := 10.2
const E_DONE := 10.5
# The disembark timeline (s).
const D_DARK := 1.2
const D_CUT := 1.6
const D_HATCH := Vector2(1.6, 3.0)
const D_CLIMB := Vector2(3.0, 3.7)
const D_LIFT := Vector2(3.7, 5.7)
const D_WALK := Vector2(5.7, 6.6)
const D_DONE := 6.6
const D_STOW := Vector2(7.0, 9.6)  # (after control: the lift goes up, the hatch closes)
## A machine whose hatch takes longer (its rig's "hatch_time", s; the F-4's chest nose: the Developer 2026-11-11, "do a longer
## suited hatch time"): the hatch's own window (E_HATCH, D_HATCH) is stretched to that long and everything after it waits
## for it (_warp); the hatch closing after the cut and the stow take as much longer. Every other machine: _hx 0, as ever.
const HATCH_TIME := 1.4  # (E_HATCH's and D_HATCH's length)
var _hx := 0.0  # s the hatch takes over HATCH_TIME, this sequence
# The boot-only timeline (s): a field start, already aboard and sealed in.
const B_BOOT := 0.8
const B_FEED := 3.6
const B_DONE := 4.0
## The start-up switches the hands throw (CockpitDress.GESTURES), [name, s into the boot]: the
## master (the right pod's lever), the left pod's buttons, the screen knob. The full embark plays
## them after the seal (offset by E_SEAL + 0.1).
const BOOT_HANDS := [["order", 0.2], ["form", 0.75], ["voice", 1.25], ["scrn", 1.75]]
## Where the pilot's head looks while doing it (Cockpit.boot_look, degrees yaw / pitch: left +),
## [from s, yaw, pitch]: down at the right pod, the left pod, then back up at the screen.
const BOOT_LOOK := [[0.0, -36.0, -34.0], [0.55, 38.0, -36.0], [2.3, 0.0, 0.0]]

var m  # main.gd
var p: PilotMech
var mode := ""  # "" | "embark" | "boot" (the start-up only) | "disembark" | "stow" (the lift and hatch closing behind you)
var t := 0.0
var cinema := false  # the exterior camera has the view
var from_foot := false  # this embark starts from the pilot on foot (not the mission start)
var figure: Node3D
var _fig_start := Vector3.ZERO  # world
var _fig_end := Vector3.ZERO  # world (disembark: where you step off to)
var _hatch := 0.0
var _lift := 0.0
var _said := {}
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_fresh := true
var _hint: Label
var _log := false
var _test_hatch := Vector2(-1, 0)
var _no_hud := "--nohud" in OS.get_cmdline_user_args()  # tests: clean pictures
var _side_test := Vector3.INF  # tests: --boardcam[=yaw,dist,dy]: the boarding watched close on the pilot from the machine's left (yaw deg round to its front, dist m, dy m up from the chest; camera)
var hold_dark := false  # the systems still off before any start-up (CarrierStart's free start, before its power-up): no HUD
var last_combat := -100.0  # mission time of the last hit, shot or Laser lock (main.gd keeps it)
var skipped := false  # the mission-start embark was skipped (HangarBase: the rookies are aboard too)
var _wide := false  # a hangar start (the mission's "embark_at"): the crane shot pulls back to show the bays
var _open_start := false  # this embark began with the hatch open and the lift down (ready_on_foot)
## Which boarding: "b" the belly shaft hoist (where the machine has it: use_b), "lift" the old platform lift (--board=lift).
static var variant := "b"
var _b := false  # the sequence running is boarding B's
var _bname := ""  # its BoardingB timeline ("embark", "embark_up" from standing, "disembark")
var bidle := ""  # boarding B with nothing running: "" standing, "parked" knelt and shut, "open" knelt, open, the cable down (waiting), "stow" closing up behind you
var _stow_t := 0.0
var _test_on := "--boarding-b-test" in OS.get_cmdline_user_args()  # (QA: BOARDING B TEST, _test_tick)
var _test_stage := 0
var _test_t := 0.0
var _test_ok := {}


func setup(main_node) -> void:
	m = main_node
	p = m.player
	_log = m.shots_dir != ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--board="):
			variant = "lift" if a.substr(8) == "lift" else "b"
		if a.begins_with("--hatch="):
			var v := a.substr(8).split(",")
			_test_hatch = Vector2(float(v[0]), float(v[1]) if v.size() > 1 else 0.0)
		if a == "--boardcam" or a.begins_with("--boardcam="):
			var c := (a.substr(11) if a.length() > 11 else "0,4.5,0").split(",")
			_side_test = Vector3(float(c[0]), float(c[1]) if c.size() > 1 else 4.5, float(c[2]) if c.size() > 2 else 0.0)
	figure = Set4Figure.make(Pilots.flying_look())  # (the set 4 pilot in the hardsuit; PilotFigure for the old looks)
	figure.visible = false
	m.world_root.add_child(figure)
	_hint = Label.new()
	_hint.add_theme_font_override("font", Game.font)
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0, 0.85))
	# (bottom centre, over the heading strip: the bottom right has the weapon rows, and the hint sat over the ammo row, list item 10)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -120.0
	_hint.offset_right = 120.0
	_hint.offset_top = -126.0
	_hint.offset_bottom = -102.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.text = "SPACE / G : SKIP"
	_hint.visible = false
	m.hud.get_parent().add_child(_hint)


func busy() -> bool:
	return mode == "embark" or mode == "boot" or mode == "disembark"


## Boarding B on this machine (the variant, and the model has the belly).
func use_b() -> bool:
	return variant == "b" and m.player_model != null and m.player_model.has_belly()


## Holding the controls (the autopilot and the pilot's inputs wait).
func holding() -> bool:
	return busy()


# --- the keys ---

## G: get out, or back in.
func press() -> void:
	if busy():
		skip()
		return
	if p.phase == "mech":
		var why := refuse_reason()
		if why != "":
			m.hud.toast(why)
			if _log:
				LogBatch.out("EMBARK disembark refused: %s" % why)
			return
		start_disembark()
	elif p.phase == "foot" and p.dismounted and p.alive:
		if _reach_dist() <= REACH:
			start_embark(true)
		else:
			m.hud.toast("TOO FAR FROM YOUR TSF")


## Why G can't get you out right now ("" = it can).
func refuse_reason() -> String:
	if not p.alive or p.phase != "mech" or p.downed or p.jump_lost or m.last_resort.sd_running():
		return "CANNOT DISEMBARK"
	if m.training != null:
		return "SIMULATOR - NO DISEMBARKING"
	if not p.grounded or p.noe or p.hover or p.haf or Vector2(p.vel.x, p.vel.z).length() > 1.0:
		return "STOP ON THE LEGS TO DISEMBARK"
	if p.latched > 0 or m.mission_t - last_combat < COMBAT_QUIET or m.lasers.level >= 2:
		return "IN COMBAT - CANNOT DISEMBARK"
	var c: Dictionary = m.swarm.nearest_active(p.pos, MELEE_R)
	if not c.is_empty():
		return "IN COMBAT - CANNOT DISEMBARK"
	if m.story != null and not m.story.disembark_ok():
		return "ORDERS: STAY IN YOUR TSF"
	if not m.hud.results.is_empty():
		return ""
	return ""


func skip() -> void:
	if t < SKIP_AFTER:
		return
	if _log:
		LogBatch.out("EMBARK skip %s at %.1f s" % [mode, t])
	if mode == "embark" and _b:
		skipped = not from_foot
		t = BoardingB.length(_bname)
		_embark_tick_b()
	elif mode == "disembark" and _b:
		t = BoardingB.D_DONE
		_disembark_tick_b()
	elif mode == "embark":
		skipped = not from_foot
		t = E_DONE + _hx
		_embark_tick(0.0)
	elif mode == "boot":
		skipped = true
		t = B_DONE
		_boot_tick()
	elif mode == "disembark":
		t = D_DONE + _hx
		_disembark_tick(0.0)


# --- starting ---

## The embark: from the mission start (the pilot walks in from in front of the machine), or
## from the pilot on foot (from where they stand).
func start_embark(foot: bool) -> void:
	if use_b():
		_start_embark_b(foot)
		return
	_b = false
	mode = "embark"
	t = 0.0
	_hx = _hatch_extra()
	from_foot = foot
	_open_start = foot and _hatch >= 0.99 and _lift >= 0.99
	# A hangar start (the mission's "embark_at": s into the timeline): the lift's already down
	# and the pilot is on it, riding up.
	_wide = false
	if not foot and m.mission_data.has("embark_at"):
		t = float(m.mission_data["embark_at"])
		t += _hx if t > E_HATCH.y else 0.0
		_wide = true
	_said.clear()
	_cam_fresh = true
	var mb := mech_yaw_basis()
	if foot:
		_fig_start = p.pos
	else:
		var s: Vector3 = _mech_pos() + mb * Vector3(-3.5, 0, -11.0)
		_fig_start = Vector3(s.x, Terrain.height(s.x, s.z), s.z)
	p.input_enabled = false
	m.cockpit.set_screens("dark")
	m.cockpit.screen_power = 0.0
	_set_cinema(true)
	figure.visible = true
	_place_figure(_fig_start, (_lift_foot() - _fig_start))
	if _log:
		LogBatch.out("EMBARK start (%s) at %.1f s" % ["from foot" if foot else "mission start", m.mission_t])


## The start-up only (a field start: "embark": "boot"): in the seat, the hatch sealed, the screens
## dark; the hands throw the start-up switches, the boot log scrolls, the system voice, the feed.
func start_boot() -> void:
	mode = "boot"
	t = 0.0
	from_foot = false
	_said.clear()
	_hatch = 0.0
	_lift = 0.0
	p.input_enabled = false
	m.cockpit.set_screens("dark")
	m.cockpit.screen_power = 0.0
	if _log:
		LogBatch.out("EMBARK boot start at %.1f s" % m.mission_t)


func start_disembark() -> void:
	_b = use_b()
	_bname = "disembark"
	bidle = ""
	mode = "disembark"
	t = 0.0
	_hx = 0.0 if _b else _hatch_extra()
	_said.clear()
	_cam_fresh = true
	p.input_enabled = false
	m.cockpit.set_screens("down")
	m.sfx.play("latch", -10.0, 0.05, 0.0, 0.8)
	if _log:
		LogBatch.out("EMBARK disembark start at %.1f s" % m.mission_t)


# --- every frame (main.gd _process, before the camera) ---

func update(dt: float) -> void:
	_hint.visible = busy() and (cinema or mode == "boot") and t >= SKIP_AFTER
	figure.set("footsteps", busy())  # (walking to and from the lift; on foot, Cockpit plays your steps)
	# The HUD is part of the systems: dark while they're down, up again with the sensor feed.
	var feed := (BoardingB.E_FEED + (BoardingB.KNEEL_LONG if _bname == "embark_up" else 0.0)) if _b else E_FEED + _hx
	m.hud.visible = (not busy() or (mode == "embark" and t >= feed) or (mode == "boot" and t >= B_FEED)) and not _no_hud and not hold_dark
	if _test_on:
		_test_tick()
	var cut := (BoardingB.E_CUT + (BoardingB.KNEEL_LONG if _bname == "embark_up" else 0.0)) if _b else E_CUT + _hx
	if busy() and p.phase == "mech" and mode != "boot" and not (mode == "embark" and t >= cut):
		p.aim_pitch = REST_AIM  # rifles lowered, clear of the hatch and the lift
	match mode:
		"embark":
			t += dt
			if _b:
				_embark_tick_b()
			else:
				_embark_tick(dt)
		"boot":
			t += dt
			_boot_tick()
		"disembark":
			t += dt
			if _b:
				_disembark_tick_b()
			else:
				_disembark_tick(dt)
		"stow":
			t += dt
			_lift = 1.0 - _k(D_STOW.x + _hx, D_STOW.x + 1.8 + _hx)
			_hatch = 1.0 - _k(D_STOW.y - 1.2 + _hx, D_STOW.y + 2.0 * _hx)
			if t >= D_STOW.y + 2.0 * _hx:
				mode = ""
	if bidle == "stow":  # (boarding B: the cable reels in and the belly shuts behind you; the machine stays down)
		_stow_t += dt
		if _stow_t >= BoardingB.S_DONE:
			bidle = "parked"
	_apply_model()
	if p.phase == "foot" and p.dismounted and p.alive and not busy():
		var d := _reach_dist()
		m.hud.board_hint = ("I  BOARD YOUR TSF" if d <= REACH else "YOUR TSF  %d m" % roundi(d))
	else:
		m.hud.board_hint = ""


func _embark_tick(dt: float) -> void:
	var rt := t
	t = _warp(rt, E_HATCH)  # (a slower hatch: its window stretched, the rest after it)
	_embark_tick_w(dt, rt)
	t = rt


func _embark_tick_w(_dt: float, rt: float) -> void:
	_hatch = _k(E_HATCH.x, E_HATCH.y) if t < E_CUT else 1.0 - _k(E_CUT, E_CUT + 1.0 + _hx)
	_lift = _k(E_LIFT_DOWN.x, E_LIFT_DOWN.y) if t < E_RIDE.x else 1.0 - _k(E_RIDE.x, E_RIDE.y)
	_once("servo", 0.05, func() -> void: m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.7))
	_once("servo2", E_RIDE.x, func() -> void: m.sfx.play("pintle_servo", -10.0, 0.05, 0.0, 0.55))
	if _open_start:  # (already open and down: they stay so until the ride up and the seal)
		if t < E_CUT:
			_hatch = 1.0
		if t < E_RIDE.x:
			_lift = 1.0
	var foot := _lift_foot()
	if t < E_WALK.y:
		var k := MechModel.servo_ease(clampf((rt - (0.0 if _open_start else _hx) - E_WALK.x) / (E_WALK.y - E_WALK.x), 0.0, 1.0))  # (at the usual pace, once the hatch is far enough along)
		var at := _fig_start.lerp(foot, k)
		at.y = Terrain.height(at.x, at.z) + absf(sin(k * 14.0)) * 0.08 * (1.0 if k < 1.0 else 0.0)
		_place_figure(at, foot - _fig_start)
	elif t < E_RIDE.y:
		_apply_model()  # (the pole run in to this frame's _lift first: placed on last frame's, the feet hung over the plates going up and down)
		_place_figure(_w(m.player_model.lift_point()), -_fwd(), "hold")  # (stood still on the lift / pole as it moves, a hand up on it: "auto" read the climb as walking, the Developer 2026-11-17)
	elif t < E_CLIMB.y:
		var k := _k(E_CLIMB.x, E_CLIMB.y)
		_place_figure(_climb_at(k), -_fwd(), "climb")
	else:
		figure.visible = false
	if t >= E_CUT and cinema:
		_set_cinema(false)
		figure.visible = false
		if from_foot and p.phase == "foot":
			p.remount()
			m.set_outside(false)
		m.cockpit.set_screens("dark")
		p.aim_pitch = 0.0  # the head sensor comes level as the systems wake
		m.cockpit.jolt(0.25)
		m.sfx.play("mech_step", -10.0, 0.05)
	_once("seal", E_SEAL, func() -> void:
		m.sfx.play("latch", -4.0, 0.05, 0.0, 0.75)
		m.cockpit.jolt(0.45))
	if t >= E_BOOT and t < E_FEED:
		if m.cockpit.screens != "boot":
			m.cockpit.set_screens("boot")
	_once("voice", E_BOOT + 0.3, func() -> void:
		if Game.sys_voice:
			Game.sys_voice.say("sys_boot"))
	_hands(E_SEAL + 0.1, E_FEED)
	if t >= E_FEED and m.cockpit.screens != "video" and not m.feed_off:
		m.cockpit.set_screens("video")
		m.cockpit.static_amount = 0.6  # the picture comes up through static (main eases it back)
		m._sync_views()
	if t >= E_DONE:
		_finish_embark()


func _boot_tick() -> void:
	_once("power", 0.05, func() -> void:
		m.sfx.play("latch", -12.0, 0.05, 0.0, 0.6)  # (the master relay)
		m.cockpit.jolt(0.15))
	_hands(0.0, B_FEED)
	if t >= B_BOOT and t < B_FEED and m.cockpit.screens != "boot":
		m.cockpit.set_screens("boot")
	_once("voice", B_BOOT + 0.2, func() -> void:
		if Game.sys_voice and t < B_FEED:
			Game.sys_voice.say("sys_boot"))
	if t >= B_FEED and m.cockpit.screens != "video" and not m.feed_off:
		m.cockpit.set_screens("video")
		m.cockpit.static_amount = 0.6
		m._sync_views()
	if t >= B_DONE:
		_finish_embark()


## The start-up switches (BOOT_HANDS), from `t0` s into the timeline; none once the feed's up (a
## skip jumps past them: no flurry of clicks).
func _hands(t0: float, until: float) -> void:
	var lk := Vector2.ZERO
	for k in BOOT_LOOK:
		if t >= t0 + float(k[0]) and t < until:
			lk = Vector2(deg_to_rad(float(k[1])), deg_to_rad(float(k[2])))
	m.cockpit.boot_look = lk
	for h in BOOT_HANDS:
		var at: float = t0 + float(h[1])
		if t >= at and not _said.has("hand_" + String(h[0])):
			_said["hand_" + String(h[0])] = true
			if t < until:
				m.cockpit.gesture(String(h[0]))


func _finish_embark() -> void:
	var was_boot := mode == "boot"
	mode = ""
	m.cockpit.boot_look = Vector2.ZERO
	_hatch = 0.0
	_lift = 0.0
	figure.visible = false
	if cinema:
		_set_cinema(false)
	if p.phase == "foot":
		p.remount()
		m.set_outside(false)
	m.cockpit.set_screens("off" if m.feed_off else "video")
	m._sync_views()
	p.input_enabled = m.shots_dir == ""
	# (Space that skipped it, still down: not a jump the moment you have control; it counts once let go and pressed again.
	# The machine hadn't seen it go down, so it read as a fresh press and jumped off the pad; the Developer 2026-11-02:
	# "my TSF here is burning when i boarded (engines on)")
	p._jump_held = Input.is_action_pressed("jump")
	if _b and not was_boot:
		bidle = ""  # (stood up: nothing of the boarding left out)
		BoardingB.apply(m.player_model, BoardingB.state("embark", BoardingB.E_DONE))
		p.board_code = Vector2.ZERO
	LogBatch.out("EMBARK %s done at %.1f s (phase %s)%s%s" % ["boot" if was_boot else "embark", m.mission_t, p.phase, " (skipped)" if skipped else "", " (boarding B)" if _b and not was_boot else ""])


func _disembark_tick(dt: float) -> void:
	var rt := t
	t = _warp(rt, D_HATCH)
	_disembark_tick_w(dt)
	t = rt


func _disembark_tick_w(_dt: float) -> void:
	if t >= D_DARK and t < D_CUT and m.cockpit.screens != "dark":
		m.cockpit.set_screens("dark")
		m.sfx.play("latch", -6.0, 0.05, 0.0, 0.9)
		m.cockpit.jolt(0.3)
	if t >= D_CUT and not cinema and t < D_DONE:
		_set_cinema(true)
		_fig_end = _exit_spot()
	_once("servo", D_CUT, func() -> void: m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.7))
	_once("servo2", D_LIFT.x, func() -> void: m.sfx.play("pintle_servo", -10.0, 0.05, 0.0, 0.55))
	_hatch = _k(D_HATCH.x, D_HATCH.y)
	_lift = _k(D_LIFT.x, D_LIFT.y)
	if t >= D_CLIMB.x and t < D_DONE:
		figure.visible = true
		if t < D_CLIMB.y:
			var k := _k(D_CLIMB.x, D_CLIMB.y)
			if m.player_model.rig.has("entry_sill"):  # (the F-4: backed out over the sill facing in, the climb run backwards, onto the pole facing it)
				_place_figure(_climb_at(1.0 - k), -_fwd(), "climb", 1.0 - k)
			else:
				_place_figure(_climb_at(1.0 - k), _fwd(), "climb")
		elif t < D_LIFT.y:
			_apply_model()  # (as the ride up: this frame's pole)
			_place_figure(_w(m.player_model.lift_point()), -_fwd(), "hold")  # (facing the pole on the way down, as on the way up, a hand on it: the Developer 2026-11-17 "facing the wrong way")
		else:
			var k := _k(D_WALK.x, D_WALK.y)
			var foot := _lift_foot()
			var at := foot.lerp(_fig_end, k)
			at.y = Terrain.height(at.x, at.z) + absf(sin(k * 10.0)) * 0.08
			_place_figure(at, _fig_end - foot)
	if t >= D_DONE:
		_finish_disembark()


func _finish_disembark() -> void:
	if _fig_end == Vector3.ZERO:  # (skipped before the cut)
		_fig_end = _exit_spot()
	figure.visible = false
	if cinema:
		_set_cinema(false)
	# Facing back at the machine, a little off to one side: you see what you've left.
	var to_mech: Vector3 = _mech_pos() - _fig_end
	var face := atan2(-to_mech.x, -to_mech.z) + 0.25
	p.dismount(_fig_end, face)
	p.aim_pitch = deg_to_rad(28.0)  # looking up at it
	m.set_outside(true)
	m.cockpit.set_screens("dark")
	p.input_enabled = m.shots_dir == ""
	mode = "stow"
	t = maxf(t, D_DONE + _hx)
	_hatch = 1.0
	_lift = 1.0
	if _b:  # (boarding B: the belly shuts behind you, the machine stays down on its knee)
		mode = ""
		bidle = "stow"
		_stow_t = 0.0
		_hatch = 0.0
		_lift = 0.0
	if _log:
		LogBatch.out("EMBARK on foot at %.1f s, %d m from the TSF" % [m.mission_t, roundi(Vector2(p.pos.x - p.mech_pos.x, p.pos.z - p.mech_pos.z).length())])


# --- boarding B (BoardingB's timelines) ---

func _start_embark_b(foot: bool) -> void:
	_b = true
	mode = "embark"
	t = 0.0
	from_foot = foot
	_open_start = foot and bidle == "open"
	if not foot:
		bidle = "parked"  # (a mission start: the machine waits on its knee)
	_bname = "embark" if bidle != "" else "embark_up"
	bidle = ""
	_wide = false
	if not foot and m.mission_data.has("embark_at"):
		# (a hangar start: the mission's "embark_at" is s into the old lift's timeline, riding up from 3.1 s: the
		# same moment of the hoist's ride)
		t = clampf(BoardingB.E_RIDE.x + (float(m.mission_data["embark_at"]) - E_RIDE.x), BoardingB.E_CLIP.y, BoardingB.E_CLIMB.x)
		_wide = true
	_said.clear()
	_cam_fresh = true
	var mb := mech_yaw_basis()
	if foot:
		_fig_start = p.pos
	else:
		var s: Vector3 = _mech_pos() + mb * Vector3(-3.5, 0, -11.0)
		_fig_start = Vector3(s.x, Terrain.height(s.x, s.z), s.z)
	p.input_enabled = false
	m.cockpit.set_screens("dark")
	m.cockpit.screen_power = 0.0
	_set_cinema(true)
	figure.visible = true
	_place_figure(_fig_start, _lift_foot() - _fig_start)
	_apply_model()
	if _log:
		LogBatch.out("EMBARK start (%s, boarding B %s) at %.1f s" % ["from foot" if foot else "mission start", _bname, m.mission_t])


## The embark's time in the parked timeline (an embark from standing kneels first: KNEEL_LONG later).
func _tb() -> float:
	return t - (BoardingB.KNEEL_LONG if _bname == "embark_up" else 0.0)


func _embark_tick_b() -> void:
	var tb := _tb()
	if _bname == "embark_up":
		_once("kneel", 0.05, func() -> void: m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.5))
		_once("knee", 1.9, func() -> void: m.sfx.play("mech_step", -6.0, 0.05))
	_once_b("servo", tb, BoardingB.E_HATCH.x, func() -> void: m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.7))
	_once_b("doors", tb, BoardingB.E_DOORS.x, func() -> void: m.sfx.play("pintle_servo", -9.0, 0.05, 0.0, 0.62))
	_once_b("winch", tb, BoardingB.E_CABLE.x, func() -> void: m.sfx.play("pintle_servo", -11.0, 0.05, 0.0, 1.25))
	_once_b("clip", tb, BoardingB.E_CLIP.y - 0.15, func() -> void: m.sfx.play("latch", -12.0, 0.05, 0.0, 1.3))
	_once_b("winch2", tb, BoardingB.E_RIDE.x, func() -> void: m.sfx.play("pintle_servo", -10.0, 0.05, 0.0, 1.1))
	_once_b("shut", tb, BoardingB.E_CLOSE.x, func() -> void: m.sfx.play("pintle_servo", -10.0, 0.05, 0.0, 0.6))
	# the pilot: walking in, the stirrup, the ride, over the sill (then they're us)
	var r: Variant = null
	if tb < BoardingB.E_CLIMB.y:
		r = BoardingB.rider(m.player_model, {}, "embark", maxf(tb, 0.0), _fig_start - Game.origin, Vector3.ZERO)
	if r != null:
		var d: Dictionary = r
		var at := _w(d["pos"])
		if String(d["anim"]) == "auto":
			at.y = Terrain.height(at.x, at.z)
		figure.visible = true
		_place_figure(at, d["face"], String(d["anim"]), float(d.get("k", -1.0)))
	elif tb >= BoardingB.E_CLIMB.y:
		figure.visible = false
	if tb >= BoardingB.E_CUT and cinema:
		_set_cinema(false)
		figure.visible = false
		if from_foot and p.phase == "foot":
			p.remount()
			m.set_outside(false)
		m.cockpit.set_screens("dark")
		p.aim_pitch = 0.0
		m.cockpit.jolt(0.25)
		m.sfx.play("mech_step", -10.0, 0.05)
	_once_b("seal", tb, BoardingB.E_SEAL, func() -> void:
		m.sfx.play("latch", -4.0, 0.05, 0.0, 0.75)
		m.cockpit.jolt(0.45))
	# standing up by itself: the cockpit rides it (a lurch as the weight comes off the knee, another as it straightens)
	_once_b("stand", tb, BoardingB.E_STAND.x + 0.05, func() -> void:
		m.sfx.play("pintle_servo", -7.0, 0.05, 0.0, 0.5)
		m.cockpit.jolt(0.35))
	_once_b("stood", tb, BoardingB.E_STAND.y - 0.25, func() -> void:
		m.sfx.play("mech_step", -8.0, 0.05)
		m.cockpit.jolt(0.3))
	if tb >= BoardingB.E_BOOT and tb < BoardingB.E_FEED and m.cockpit.screens != "boot":
		m.cockpit.set_screens("boot")
	_once_b("voice", tb, BoardingB.E_BOOT + 0.3, func() -> void:
		if Game.sys_voice:
			Game.sys_voice.say("sys_boot"))
	_hands_b(tb, BoardingB.E_SEAL + 0.1, BoardingB.E_FEED)
	if tb >= BoardingB.E_FEED and m.cockpit.screens != "video" and not m.feed_off:
		m.cockpit.set_screens("video")
		m.cockpit.static_amount = 0.6
		m._sync_views()
	if tb >= BoardingB.E_DONE:
		_apply_model()
		_finish_embark()


## _once on boarding B's own clock (tb); a skip past it: nothing (no flurry of sounds).
func _once_b(key: String, tb: float, at: float, f: Callable) -> void:
	if tb >= at and not _said.has(key):
		_said[key] = true
		if tb < at + 0.5:
			f.call()


## _hands on boarding B's clock (the time `tb`, not t).
func _hands_b(tb: float, t0: float, until: float) -> void:
	var keep := t
	t = tb
	_hands(t0, until)
	t = keep


func _disembark_tick_b() -> void:
	_once("kneel", 0.05, func() -> void:
		m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.5)
		m.cockpit.jolt(0.2))
	_once("knee", 1.95, func() -> void:
		m.sfx.play("mech_step", -6.0, 0.05)
		m.cockpit.jolt(0.45))
	if t >= BoardingB.D_DARK and t < BoardingB.D_CUT and m.cockpit.screens != "dark":
		m.cockpit.set_screens("dark")
		m.sfx.play("latch", -6.0, 0.05, 0.0, 0.9)
		m.cockpit.jolt(0.3)
	if t >= BoardingB.D_CUT and not cinema and t < BoardingB.D_DONE:
		_set_cinema(true)
		_fig_end = _exit_spot()
	_once_b("servo", t, BoardingB.D_HATCH.x, func() -> void: m.sfx.play("pintle_servo", -8.0, 0.05, 0.0, 0.7))
	_once_b("doors", t, BoardingB.D_DOORS.x, func() -> void: m.sfx.play("pintle_servo", -9.0, 0.05, 0.0, 0.62))
	_once_b("clip", t, BoardingB.D_CLIMB.y - 0.15, func() -> void: m.sfx.play("latch", -12.0, 0.05, 0.0, 1.3))
	_once_b("winch", t, BoardingB.D_RIDE.x, func() -> void: m.sfx.play("pintle_servo", -10.0, 0.05, 0.0, 1.1))
	if t >= BoardingB.D_CLIMB.x and t < BoardingB.D_DONE:
		if _fig_end == Vector3.ZERO:
			_fig_end = _exit_spot()
		var r: Variant = BoardingB.rider(m.player_model, {}, "disembark", t, Vector3.ZERO, _fig_end - Game.origin)
		if r != null:
			var d: Dictionary = r
			var at := _w(d["pos"])
			if String(d["anim"]) == "auto":
				at.y = Terrain.height(at.x, at.z)
			figure.visible = true
			_place_figure(at, d["face"], String(d["anim"]), float(d.get("k", -1.0)))
	if t >= BoardingB.D_DONE:
		_apply_model()
		_finish_disembark()


## Boarding B on the model: the running timeline's moment, or the machine waiting (parked, open, stowing).
func _apply_b(mdl: MechModel) -> void:
	var nm := _bname
	var tt := t
	if not busy():
		nm = bidle
		tt = _stow_t if bidle == "stow" else 0.0
	var st := BoardingB.state(nm, tt)
	if _open_start and mode == "embark":
		var tb := _tb()
		if tb < BoardingB.E_CLOSE.x:  # (it was waiting open: it stays so until the ride's done)
			st["doors"] = 1.0
			st["hatch"] = 1.0
			st["block"] = 1.0
			if tb < BoardingB.E_RIDE.x:
				st["cable"] = 1.0
	BoardingB.apply(mdl, st)
	p.board_bits = 0
	p.board_code = BoardingB.encode(nm, tt) if nm != "" else Vector2.ZERO


## The exterior shots for boarding B.
func _camera_b(dt: float, cam: Camera3D) -> void:
	var mb := mech_yaw_basis()
	var mp := Game.to_render(_mech_pos())
	var mdl: MechModel = m.player_model
	var fig: Vector3 = figure.position - Game.origin + Vector3(0, 1.0, 0) if figure.visible else mdl.tread_point() + Vector3(0, 1.0, 0)
	var want_pos: Vector3
	var want_look: Vector3
	var fov := 55.0
	var tb := _tb() if mode == "embark" else t
	var fp := mode == "embark" and tb >= BoardingB.E_FP.x and tb < BoardingB.E_CUT
	var hoist := (mode == "embark" and tb >= BoardingB.E_CLIP.x and tb < BoardingB.E_FP.x) or (mode == "disembark" and t >= BoardingB.D_CLIMB.x and t < BoardingB.D_OFF.y)
	var chest := mp + mb * Vector3(0, 6.5, 0.2)
	if fp:
		# From the seat, over the sill: down the lit shaft, the doors closing at its foot.
		cam.global_transform = BoardingB.fp_view(mdl)
		cam.fov = 80.0
		_cam_fresh = true
		return
	elif hoist:
		# Low off the left knee, close: up under the chest, the pilot on the stirrup, the cable to the open belly.
		var h := clampf(fig.y - mp.y, 0.0, 9.0)
		want_pos = mp + mb * Vector3(-4.2, 0, -9.0) + Vector3(0, 1.4 + h * 0.55, 0)
		want_look = fig.lerp(chest, 0.25)
		fov = 52.0
		if _wide:
			want_pos = mp + mb * Vector3(-10.0, 0, -19.0) + Vector3(0, 2.5 + h * 0.5, 0)
			want_look = fig.lerp(chest, 0.35)
	else:
		# Wide, low, off the machine's left: the kneel, the belly opening, the cable down, you walking in (or off).
		want_pos = mp + mb * Vector3(-13.0, 2.6, -19.0)
		want_look = fig.lerp(chest, 0.5) if figure.visible else chest
	var gy := Terrain.height(want_pos.x + Game.origin.x, want_pos.z + Game.origin.z) + 1.2
	want_pos.y = maxf(want_pos.y, gy)
	if _cam_fresh:
		_cam_pos = want_pos
		_cam_look = want_look
		_cam_fresh = false
	else:
		var k := 1.0 - exp(-3.0 * dt)
		_cam_pos = _cam_pos.lerp(want_pos, k)
		_cam_look = _cam_look.lerp(want_look, 1.0 - exp(-6.0 * dt))
	cam.global_position = _cam_pos
	cam.look_at(_cam_look)
	cam.fov = fov


## Out on foot `at` (world), facing the TSF, its hatch open and the lift down, waiting (G when
## close: the embark). DebugScenes' "player": {"state": "foot"}.
func ready_on_foot(at: Vector3) -> void:
	var to_mech: Vector3 = p.pos - at
	p.dismount(at, atan2(-to_mech.x, -to_mech.z))
	m.set_outside(true)
	m.cockpit.set_screens("dark")
	mode = ""
	_hatch = 1.0
	_lift = 1.0
	if use_b():
		bidle = "open"  # (knelt, the doors open, the cable down: walk over, G)
		_hatch = 0.0
		_lift = 0.0
	_apply_model()


## Where the lift's platform meets the ground (world): DebugScenes' boarding walk heads for it.
func lift_foot() -> Vector3:
	return _lift_foot()


# --- the machine's hatch and lift, and the state bits ---

func _apply_model() -> void:
	var mdl: MechModel = m.player_model
	if mdl == null:
		return
	if (_b and busy()) or bidle != "":
		_apply_b(mdl)
		return
	p.board_code = Vector2.ZERO
	if _test_hatch.x >= 0.0 and mode == "":
		_hatch = _test_hatch.x  # tests: --hatch=<open>[,<lift>] holds them there
		p.aim_pitch = REST_AIM
		_lift = _test_hatch.y
	if mdl.hatch_open != _hatch or _hatch > 0.0 or _lift > 0.0:
		mdl.set_hatch(_hatch)
		mdl.set_lift(_lift)
	p.board_bits = (4096 if _hatch > 0.3 else 0) | (8192 if _lift > 0.3 else 0)


# --- the exterior camera ---

func _set_cinema(on: bool) -> void:
	cinema = on
	_cam_fresh = true
	m.set_cinema(on)


## Place the chase camera for the shot this moment of the sequence calls for.
func camera(dt: float, cam: Camera3D) -> void:
	if _b:
		_camera_b(dt, cam)
		return
	var mb := mech_yaw_basis()
	var mp := Game.to_render(_mech_pos())
	var fig: Vector3 = figure.position - Game.origin + Vector3(0, 0.95, 0) if figure.visible else m.player_model.entry_point()  # (the figure's chest)
	var want_pos: Vector3
	var want_look: Vector3
	var climbing := (mode == "embark" and t >= E_RIDE.x + _hx) or (mode == "disembark" and t < D_LIFT.y + _hx)
	if mode == "embark" and t < E_RIDE.x + _hx:
		# Wide, low, off the machine's left shoulder: the hatch opening, the lift coming down, you.
		want_pos = mp + mb * Vector3(-15.0, 3.2, -24.0)
		want_look = fig.lerp(mp + mb * Vector3(0, 11.0, -2.0), 0.45)
	elif climbing:
		# A crane up the machine's front with the pilot on the lift.
		var h := clampf(fig.y - mp.y, 1.0, 16.0)
		want_pos = mp + mb * Vector3(-5.5, 0, -10.0) + Vector3(0, h + 1.2, 0)
		want_look = fig
		if _wide:
			# Further out across the hangar's aisle: the bays either side, the rookies boarding.
			want_pos = mp + mb * Vector3(-11.0, 0, -21.0) + Vector3(0, h * 0.75 + 3.0, 0)
			want_look = fig.lerp(mp + mb * Vector3(0, h, -4.0), 0.25)
	else:
		want_pos = mp + mb * Vector3(-12.0, 2.6, -18.0)
		want_look = fig.lerp(mp + mb * Vector3(0, 10.0, -2.0), 0.3)
	var gy := Terrain.height(want_pos.x + Game.origin.x, want_pos.z + Game.origin.z) + 1.5
	want_pos.y = maxf(want_pos.y, gy)
	if _side_test != Vector3.INF and figure.visible:  # (tests: --boardcam, square on to the pilot from the machine's left, close: the feet on the pole's plates)
		cam.global_position = fig + mb * (Basis(Vector3.UP, deg_to_rad(-_side_test.x)) * Vector3(-_side_test.y, 0, 0)) + Vector3(0, _side_test.z, 0)
		cam.look_at(fig + Vector3(0, _side_test.z, 0))
		cam.fov = 50.0
		return
	if _cam_fresh:
		_cam_pos = want_pos
		_cam_look = want_look
		_cam_fresh = false
	else:
		var k := 1.0 - exp(-3.0 * dt)
		_cam_pos = _cam_pos.lerp(want_pos, k)
		_cam_look = _cam_look.lerp(want_look, 1.0 - exp(-6.0 * dt))
	cam.global_position = _cam_pos
	cam.look_at(_cam_look)
	cam.fov = 55.0


# --- helpers ---

func _mech_pos() -> Vector3:
	return p.mech_pos if p.phase != "mech" else p.pos


func mech_yaw_basis() -> Basis:
	return Basis(Vector3.UP, p.mech_yaw if p.phase != "mech" else p.yaw)


func _fwd() -> Vector3:
	return mech_yaw_basis() * Vector3(0, 0, -1)


## The lift's foot on the ground (world): plumb under the platform, which doesn't move sideways.
func _lift_foot() -> Vector3:
	if use_b():  # (boarding B: the ground under the fairlead, where the cable comes down knelt; a step out in front of it)
		var f: Vector3 = _mech_pos() + mech_yaw_basis() * Vector3(0, 0, BoardingB.LINE_Z - BoardingB.FIG_FWD)
		return Vector3(f.x, Terrain.height(f.x, f.z), f.z)
	var pm = m.player_model if m else null
	if pm and pm.rig.has("ladder") and pm.lift:  # (a ladder beside the chest, the F-16's: plumb under its head)
		# (from the machine's place and its rig, not the node's render position: right even before the model's been placed in
		# the world, as a debug scene's start on foot asks for it; a little out in front of the rungs)
		var lp: Vector3 = pm.hips.position + pm.torso.position + (pm.rig["ladder"] as Vector3)
		if String(pm.rig.get("ladder_on", "")) == "hrail":  # (the F-15's pole hangs from the rails: out where they slide to)
			lp += pm.rig.get("hatch_slide", Vector3.ZERO)
		var lean := deg_to_rad(float((pm.rig.get("ladder_stow", {}) as Dictionary).get("lean", 0.0)))  # (a leant ladder: its foot out ahead)
		var lw: Vector3 = _mech_pos() + mech_yaw_basis() * Vector3(lp.x, 0, lp.z - 0.4 - lp.y * tan(lean))
		return Vector3(lw.x, Terrain.height(lw.x, lw.z), lw.z)
	# Under the deck: the block slid out, the lift hanging from its lip (MechModel constants).
	var local := Vector3(0, 0, MechModel.BLOCK_OUT.z + MechModel.LIFT_MOUNT.z - 0.55)
	var w: Vector3 = _mech_pos() + mech_yaw_basis() * local
	return Vector3(w.x, Terrain.height(w.x, w.z), w.z)


## The climb between the lift / pole (k 0) and the cockpit (k 1), world. A rig with "entry_sill" (the F-4: the pole's top a long
## step under the sill, the Developer 2026-11-17 "rises a bit too high above the chest"): up to the sill first, then in over it, never
## above it; the others' hop over the lip.
func _climb_at(k: float) -> Vector3:
	var a := _w(m.player_model.lift_point())
	var b := _w(m.player_model.entry_point())
	if not m.player_model.rig.has("entry_sill"):
		return a.lerp(b, k) + Vector3(0, sin(k * PI) * 0.6, 0)
	var f := smoothstep(0.35, 1.0, k)
	return Vector3(lerpf(a.x, b.x, f), lerpf(a.y, b.y, smoothstep(0.0, 0.6, k)), lerpf(a.z, b.z, f))


## Where you step off to (world): out from under the machine, off its left foot.
func _exit_spot() -> Vector3:
	var e := _lift_foot() + mech_yaw_basis() * Vector3(-5.0, 0, -4.0)
	return Vector3(e.x, Terrain.height(e.x, e.z), e.z)


func _reach_dist() -> float:
	var f := _lift_foot()
	return Vector2(p.pos.x - f.x, p.pos.z - f.z).length()


## Render space -> world (the figure lives under world_root, in world coordinates).
func _w(render: Vector3) -> Vector3:
	return render + Game.origin


func _place_figure(world: Vector3, facing: Vector3, anim := "auto", k := -1.0) -> void:
	figure.set("anim", anim)  # (PilotFigure: walks / stands from how it's moved; climbs into the hatch)
	figure.set("phase", k)  # (Set4Figure: how far through the climb)
	figure.position = world
	var f := Vector3(facing.x, 0, facing.z)
	if f.length() > 0.01:
		figure.basis = Basis.looking_at(f.normalized(), Vector3.UP)
	figure.reset_physics_interpolation()


## The machine's hatch's extra time over HATCH_TIME (its rig's "hatch_time"; 0 for every machine without one).
func _hatch_extra() -> float:
	var mdl: MechModel = m.player_model
	return maxf(float(mdl.rig.get("hatch_time", HATCH_TIME)) - HATCH_TIME, 0.0) if mdl != null else 0.0


## The timeline's time for the raw time rt: the hatch's window w (HATCH_TIME long) stretched by _hx, all after it _hx later.
func _warp(rt: float, w: Vector2) -> float:
	if _hx <= 0.0 or rt <= w.x:
		return rt
	if rt < w.y + _hx:
		return w.x + (rt - w.x) * (w.y - w.x) / (w.y - w.x + _hx)
	return rt - _hx


## 0..1 eased across [a, b] of the timeline.
func _k(a: float, b: float) -> float:
	return MechModel.servo_ease(clampf((t - a) / maxf(b - a, 0.001), 0.0, 1.0))


func _once(key: String, at: float, f: Callable) -> void:
	if t >= at and not _said.has(key):
		_said[key] = true
		f.call()


# --- QA: --boarding-b-test (tools/qa_sweep.py boarding_b; a debug scene standing on the ground, nothing near) ---
# G out: the kneel down, the belly open and the cable on the ground, the pilot riding it down, on foot; the belly shut
# behind them, the machine left on its knee; G back in from where they stand: the walk, the ride up, into the seat,
# the belly shut, the stand-up, standing and in control. Prints BOARDING B TEST: PASS / FAIL (and each check).

func _check(key: String, ok: bool, what: String) -> void:
	if _test_ok.has(key) and bool(_test_ok[key]):
		return
	_test_ok[key] = ok
	if ok:
		LogBatch.out("BOARDING B CHECK %s ok at %.1f s: %s" % [key, m.mission_t, what])


func _test_tick() -> void:
	var mdl: MechModel = m.player_model
	if mdl == null:
		return
	var gy: float = Terrain.height(figure.position.x, figure.position.z)
	match _test_stage:
		0:
			if m.mission_t > 1.5 and p.phase == "mech" and not busy():
				if not use_b():
					LogBatch.out("BOARDING B TEST: FAIL (no belly on this machine: %s)" % mdl.style)
					_test_stage = 9
					return
				LogBatch.out("BOARDING B TEST: G out at %.1f s" % m.mission_t)
				press()
				_test_stage = 1
		1:
			if mode == "disembark":
				if t >= BoardingB.D_KNEEL.y + 0.05:
					_check("d_kneel", mdl.kneel > 0.99, "knelt (kneel %.2f)" % mdl.kneel)
				if t >= BoardingB.D_DOORS.y + 0.05 and t < BoardingB.D_RIDE.x:
					_check("d_open", mdl.belly_open > 0.99 and mdl.hoist_cable_k > 0.99 and mdl.hoist_ride_k > 0.99, "the belly open, the stirrup at the sill (doors %.2f, cable %.2f, ride %.2f)" % [mdl.belly_open, mdl.hoist_cable_k, mdl.hoist_ride_k])
				var mid := (BoardingB.D_RIDE.x + BoardingB.D_RIDE.y) * 0.5
				if t >= mid and t < mid + 0.3:
					var h := figure.position.y - gy
					_check("d_ride", figure.visible and String(figure.get("anim")) == "ride" and h > 1.5 and h < 6.5, "riding down (%.1f m up, %s)" % [h, figure.get("anim")])
			elif p.phase == "foot":
				_check("d_foot", p.dismounted and p.alive, "on foot %.1f m from the hoist" % _reach_dist())
				_test_stage = 2
		2:
			if bidle == "parked":
				_check("parked", mdl.kneel > 0.99 and mdl.belly_open < 0.001 and mdl.hoist_cable_k < 0.001 and not mdl.hoist_cable.visible, "left on its knee, the belly shut, the cable in")
				_test_t = m.mission_t
				_test_stage = 3
		3:
			if m.mission_t > _test_t + 1.0:
				LogBatch.out("BOARDING B TEST: G in at %.1f s (%.1f m from the hoist)" % [m.mission_t, _reach_dist()])
				press()
				_test_stage = 4
		4:
			if mode == "embark":
				var tb := _tb()
				_check("e_parked", _bname == "embark", "from the parked machine (%s)" % _bname)
				if tb >= BoardingB.E_CABLE.y + 0.05 and tb < BoardingB.E_RIDE.x:
					_check("e_cable", mdl.hoist_cable_k > 0.99 and mdl.hoist_ride_k < 0.01 and absf(mdl.tread_point().y - mdl.hoist_foot().y) < 0.2, "the stirrup on the ground (tread %.2f m up)" % (mdl.tread_point().y - mdl.hoist_foot().y))
				var mid := (BoardingB.E_RIDE.x + BoardingB.E_RIDE.y) * 0.5
				if tb >= mid and tb < mid + 0.3:
					var h := figure.position.y - gy
					_check("e_ride", figure.visible and String(figure.get("anim")) == "ride" and h > 1.5 and h < 6.5, "riding up (%.1f m up)" % h)
				if tb >= BoardingB.E_RIDE.y - 0.05 and tb < BoardingB.E_CLIMB.x + 0.1:
					var h2 := figure.position.y - gy
					_check("e_top", h2 > 6.5, "at the sill (%.1f m up)" % h2)
				if tb >= BoardingB.E_CUT + 0.1 and tb < BoardingB.E_SEAL:
					_check("e_seat", p.phase == "mech" and not figure.visible and not cinema, "aboard, the cut to the seat")
				if tb >= BoardingB.E_SEAL + 0.05 and tb < BoardingB.E_STAND.x:
					_check("e_shut", mdl.belly_open < 0.001 and mdl.hoist_cable_k < 0.001, "the belly shut and sealed")
				var sm := (BoardingB.E_STAND.x + BoardingB.E_STAND.y) * 0.5
				if tb >= sm and tb < sm + 0.3:
					_check("e_stand", mdl.kneel > 0.05 and mdl.kneel < 0.95, "standing up (kneel %.2f)" % mdl.kneel)
			elif p.phase == "mech" and m.mission_t > _test_t + 2.0:
				_check("e_done", mdl.kneel < 0.001 and mdl.belly_open < 0.001 and p.board_code == Vector2.ZERO and bidle == "", "standing, nothing out, in control")
				var keys := ["d_kneel", "d_open", "d_ride", "d_foot", "parked", "e_parked", "e_cable", "e_ride", "e_top", "e_seat", "e_shut", "e_stand", "e_done"]
				var bad := []
				for k in keys:
					if not bool(_test_ok.get(k, false)):
						bad.append(k)
				LogBatch.out("BOARDING B TEST: %s%s" % ["PASS" if bad.is_empty() else "FAIL", "" if bad.is_empty() else " (%s)" % ", ".join(bad)])
				_test_stage = 9
