class_name Spectate
extends Node
## SPECTATING: dead in a co-op sortie, you ride in a living pilot's cockpit until it ends.
##
## After your own death sequence (the black, SIGNAL LOST, the wing's grief call: START_AFTER s, and
## never while HatchCam / CockpitDeath hold their black, an after-action or the debrief is up) the
## view moves into a living human's machine: our own cockpit (dress, screens, sensors) seated on
## THEIR remote's pose, which RemotePilot already plays back smoothed (its jitter-buffered,
## interpolated position, heading, roll and stance; their aim and head look from the same state).
## No new network traffic: everything comes from the pilot states every machine already gets
## (PilotMech.pack_state). Propellant and heat aren't in those, so the HUD leaves them out.
## F6 (KeyBinds "free_camera"): the free camera instead of the cockpit, and back (FreeCam.lost, 2026-12-24).
## Space / left click: the next pilot; right click: the one before. No living human left but the
## sortie still running (a story mission without an after-action): the living AI wing instead.
## Nothing reaches the watched machine: this only reads it. Our radio comes out of mourning while
## we watch (the flight's radio, as they hear it); the world's sound follows the camera.
##
## The HUD (hud.spectating) shows SPECTATING: <callsign>, their speed, altitude, mode and damage.
## A dead CLIENT can RETURN TO LOBBY from here (Backspace, or the Esc menu) to enlist a new pilot;
## the HOST can't (its game runs the sortie): it's told so, and goes back with everyone at the end.
##
## Cost: nothing while alive. While watching, one PilotMech-shaped puppet (`ghost`, never in the
## tree, never simulated) is filled from the remote each frame and handed to Cockpit.update in
## place of the dead player.
##
## THEIR KIT FROM THE SEAT (NDIV-37): the arms and guns in view are a second FpArms dressed as the watched
## machine (its hand guns, its pylons and their load, its shield, its paint), made once per pilot watched
## and run off that machine's model (FpArms.watch): a gun in hand or not, a pylon holster, the pylons out,
## a reload, the guns' heat, a jammed pylon. Till 0.7.10 the seat showed this game's own dead pilot's kit,
## the same guns whoever was watched. A drawn sword shows as the empty fist (the blade from the seat is
## SwordCqb's own, never posed off a machine: memory fp-independent-of-tsf).
##
## FROM OUTSIDE (F3 / F4, 2026-12-24): the chase views on the watched machine, its model drawn again. Till 0.7.12 they stayed on
## your own wreck, with the watched machine hidden. main._process frames it where it was; _process here, after every machine has
## been moved, puts it where it's drawn this frame.
##
## OUT OF THE MACHINE (a player's report 2026-12-25): eaten on foot, your view stayed on your own body, the header naming the pilot you
## were "with": the outside view of your last minutes (Main._outside) went before this. It's let go while you watch (_place). And a
## living player who has ejected can be watched too, in the pod and on foot, from outside only (F3's views and F4's, close in): before,
## with the AI wing dead, there was nobody to watch and no free camera until they were back in a TSF.
##
## TEST: --spectate-test: "SPECTATE ..." lines (start, switches, and every 2 s: the target, the
## camera's distance from their cockpit, their speed and mode); --spectate-leave=S: a client
## returns to the lobby S seconds after spectating began (the Backspace confirm, answered YES);
## --spectate-views: F3 and F4 pressed in turn while watching, the camera's place against their machine logged for each view
## (--spectate-views=<folder>, a windowed run: a PNG of each too).

const START_AFTER := 9.0  # s after death: the SIGNAL LOST call (5 s) and the grief call first

var m: Node  # main.gd
var active := false
var target: Object = null  # RemotePilot (a human, or on a client the host's AI) or Wingman (host's AI)
var ghost: PilotMech
var _prev_vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _hidden: Node3D = null  # the watched machine's model, hidden while we sit inside it
var _off := false  # turned off for good (left, the debrief)
var _test := false
var _test_t := 0.0
var _leave_at := -1.0
var _t := 0.0
var _test_good := 0  # (--spectate-test) samples with the camera in the watched cockpit
var _shot_path := ""
var _watch_t := 0.0  # s spent watching (all targets)
var _kits := {}  # slot -> [FpArms, MechModel]: each watched pilot's kit from the seat, made once (_kit_for)
var _kit: FpArms = null  # the one in the cockpit now
var _kit_pint := -1  # (its pylons' damage as last passed on)
var _out_yaw := 0.0  # (from outside: the way their machine was last seen facing)
var _forced := false  # (the outside view is on because they're out of their machine, not by F3 / F4)
var _was_out := false  # (I died with the outside view on: on foot)
var _phase := ""  # (theirs, as the header last said it)
var _views_t := -1.0  # (--spectate-views)
var _views_i := 0
var _views_dir := ""


func setup(main: Node) -> void:
	m = main
	process_priority = 100  # (after the remotes and the wing have moved: _process)
	set_process(false)
	ghost = PilotMech.new()  # (never added to the tree: no _ready, no physics; a pose holder for the cockpit)
	for a in OS.get_cmdline_user_args():
		if a == "--spectate-test":
			_test = true
		elif a.begins_with("--spectate-views"):
			_views_t = 3.0
			_views_dir = a.get_slice("=", 1) if a.contains("=") else ""
		elif a.begins_with("--spectate-leave="):
			_leave_at = float(a.substr(17))
		elif a.begins_with("--spectate-shot="):
			_shot_path = a.substr(16)  # (a windowed run: a PNG 3 s into spectating, then quit)


func _exit_tree() -> void:
	_show_model()
	_kits_off()
	if ghost != null:
		ghost.free()  # (never in the tree: freed by hand)
		ghost = null


## A pilot worth watching: alive, in the machine, on the field.
static func watchable(w) -> bool:
	return w != null and is_instance_valid(w) and bool(w.alive) and String(w.phase) == "mech" \
		and (not (w is Node3D) or (w as Node3D).visible) and not bool(w.get("locked_out") if w.get("locked_out") != null else false)


## A player out of their machine: ejected (in the pod) or on foot, alive. Watched from outside.
static func bailed_out(w) -> bool:
	return w is RemotePilot and is_instance_valid(w) and w.alive and w.phase in ["pod", "foot"] and w.visible and not w.locked_out and Net.is_human(w.slot)


## Who can be watched, humans first, those in a machine before those out of one (then, if none, the living AI wing: after a player
## who's out of theirs, too).
func candidates() -> Array:
	var humans := []
	var out := []
	var ai := []
	for s in m.remotes:
		var r = m.remotes[s]
		if bailed_out(r):
			out.append(r)
			continue
		if not watchable(r):
			continue
		if Net.is_human(s):
			humans.append(r)
		else:
			ai.append(r)
	if not humans.is_empty():
		humans.sort_custom(func(a, b): return a.slot > b.slot)
		out.sort_custom(func(a, b): return a.slot > b.slot)
		return humans + out
	for w in Game.wing:
		if w is Wingman and not w.hostile and watchable(w):
			ai.append(w)
	ai.sort_custom(func(a, b): return a.slot > b.slot)
	# (your own flight's first: another flight's machines (OtherWing's IN FORMATION, slots 21+) only once none of yours is up.
	# They came first by slot, and the view went to "TAKA-24" in an operation's respawn wait, 2026-12-21)
	var own := ai.filter(func(w): return not _other_flight(w))
	return out + (own if not own.is_empty() else ai)


## A machine of another flight (OtherWing's, the relief's: not the player's own wing).
func _other_flight(w) -> bool:
	return String(w.get("flight") if w.get("flight") != null else "wing") != "wing" or int(w.slot) > Net.MAX_PILOTS


func _ready_to_watch() -> bool:
	var p = m.player
	var coming := OpRespawn.mine_coming()  # (an operation's ARCADE RESPAWNS: watch the wing till the new machine's out, solo too)
	if _off or p == null or p.alive or not (Net.online() or coming) or m.training != null:
		return false
	if m.dead_t < (OpRespawn.SPECTATE_AFTER if coming or m.free_cam.along else START_AFTER) or not m.hud.results.is_empty():
		return false
	if m.after_action != null:
		return false  # (the last human down: the after-action's datalink board has the screen)
	if (HatchCam.inst != null and HatchCam.inst.blacked()) or CockpitDeath.blacked():
		return false
	return true


## main._process, every frame (cheap while alive: one test). Returns the pilot the cockpit rides.
func view(dt: float) -> PilotMech:
	if m.player.alive:
		if _kit != null:
			_kits_off()  # (our own pilot's arms back in our own seat)
		return m.player
	_t += dt
	if not active:
		if _ready_to_watch():
			var c := candidates()
			if not c.is_empty():
				_start(c[0])
		return m.player if not active else _fill(dt)
	if not _ready_to_watch():
		stop()
		return m.player
	if not watchable(target) and not bailed_out(target):
		var c := candidates()
		if c.is_empty():
			stop()
			return m.player
		_switch(c[0])
	return _fill(dt)


func _start(w) -> void:
	active = true
	set_process(true)
	# (your own death's black, or its static, off the view and the cockpit whole again: it's theirs you're sitting in now. Till
	# 2026-12-17 the black never lifted, so after any death with a scene of its own nobody ever got to spectate)
	if HatchCam.inst != null:
		HatchCam.inst.reset()
	if CockpitDeath.inst != null:
		CockpitDeath.inst.reset()
	m.feed_off = false
	m.cockpit.set_screens("video")  # (a Soldier-class's breach, the pod's faults: the screens died with you, and theirs were dark, 2026-12-22)
	m._sync_views()
	if m._outside or m.cinema:
		LogBatch.out("SPECTATE: the view off my own body")
	_place(w)
	_switch(w)
	if m.radio:
		m.radio.mourning = false  # (the flight's radio again, as the pilot you're with hears it)
	if m.chase and not _forced:
		m._toggle_chase()
	LogBatch.out("SPECTATE start: watching %s (slot %d) %.1f s after my death; %d to choose from" % [_cs(target), target.slot, m.dead_t, candidates().size()])


func stop(for_good := false) -> void:
	if for_good:
		_off = true
	if not active:
		return
	active = false
	if m.free_cam.lost:
		m.free_cam.stop()  # (a lost pilot's free camera ends with this)
	set_process(false)
	_show_model()
	_kits_off()
	target = null
	if _forced:
		_forced = false
		if m.chase:
			m._toggle_chase()
	if _was_out and not m.player.alive and m.player.phase != "mech":
		m.set_outside(true)  # (back where I died, as it was: the debrief's view)
	_was_out = false
	m.hud.spectating = {}
	m.hud.spec_p = null
	if m.radio:
		m.radio.mourning = true
	LogBatch.out("SPECTATE stop")


func cycle(d: int) -> void:
	if not active:
		return
	var c := candidates()
	if c.is_empty():
		return
	var i := c.find(target)
	_switch(c[posmod(i + d, c.size())])
	LogBatch.out("SPECTATE switch: now %s (slot %d)" % [_cs(target), target.slot])


func _switch(w) -> void:
	_show_model()
	target = w
	_tell_t = 0.0
	_prev_vel = w.vel
	_acc = Vector3.ZERO
	_seat_model()
	m.hud.spec_p = ghost
	_hud_state()


## The view goes with the pilot watched: never left on my own body (dead on foot or in the pod, or an Embark's shot under way), and from
## outside while they're out of their machine: there's no cockpit to sit in.
func _place(w) -> void:
	if m._outside or m.cinema:
		_was_out = _was_out or m._outside
		m._outside = false
		m.cinema = false
		m._apply_view()
	if m.free_cam.on:
		return
	var out := bailed_out(w)
	if out and not m.chase:
		_forced = true
		m._toggle_chase()
	elif not out and _forced:
		_forced = false
		if m.chase:
			m._toggle_chase()


func _show_model() -> void:
	if _hidden != null and is_instance_valid(_hidden):
		_hidden.visible = true
	_hidden = null


## The watched machine's model: hidden while we sit inside it, drawn while it's watched from outside.
func _seat_model() -> void:
	if m.chase or m._outside or m.cinema:
		_show_model()
		return
	var mdl = target.get("model")
	if _hidden == null and mdl is Node3D and (mdl as Node3D).visible:
		_hidden = mdl
		_hidden.visible = false


func _process(dt: float) -> void:
	if m.chase and not (m.free_cam.on or m.cam_hold or m._outside or m.cinema) and target != null and is_instance_valid(target):
		outside(m.chase_cam, 0.0)
	if _views_t >= 0.0:
		_views_tick(dt)


## The chase camera on the watched machine as it's drawn: main.gd's four views, level (their roll left out).
func outside(cam: Camera3D, dt: float) -> void:
	if dt > 0.0:  # (main's call: V's look and the shoulder ease once a frame)
		var sh_want: float = 0.0 if m._chase_side or m._chase_front else m._chase_sh * m.CHASE_SHOULDER * (1.25 if m._chase_high else 1.0)
		m._chase_sh_s = lerpf(m._chase_sh_s, sh_want, 1.0 - exp(-5.0 * dt))
		m._chase_zoom_s = lerpf(m._chase_zoom_s, 1.0 if m._chase_side or m._chase_front else m._chase_zoom, 1.0 - exp(-8.0 * dt))
	var xf := (target as Node3D).get_global_transform_interpolated()
	var fw := -xf.basis.z
	if Vector2(fw.x, fw.z).length() > 0.1:
		_out_yaw = atan2(-fw.x, -fw.z)
	var man := bailed_out(target)  # (a pilot, or the pod: as close to it as the views are to a machine, for its size)
	if man:
		_out_yaw = float(target.yaw)
	var k := 0.2 if man else 1.0
	var at := xf * Vector3(0, 8, 0) if not man else xf.origin + Vector3(0, 1.2, 0)  # (its middle: rolled about the cockpit, the feet swing and this doesn't)
	var b := Basis(Vector3.UP, _out_yaw)
	var off: Vector3 = Vector3(-44, 9, 0) if m._chase_side else (Vector3(0, 5, -30) if m._chase_front else (m.CHASE_HIGH if m._chase_high else Vector3(0, 9, 34)))
	var ahead := Vector3.ZERO
	if not (m._chase_side or m._chase_front):
		var lk: Vector2 = m.cockpit.look
		off = Vector3(m._chase_sh_s, off.y, off.z) * m._chase_zoom_s
		if lk.length() > 0.001:  # (V: swung round the machine)
			off = Basis(Vector3.UP, lk.x) * (Basis(Vector3.RIGHT, clampf(lk.y * 0.6, -0.5, 0.6)) * off)
		ahead = Vector3(m._chase_sh_s, 0, 0) + ((m.CHASE_HIGH_AIM - Vector3(0, 8, 0)) if m._chase_high else Vector3.ZERO)
		ahead = ahead.lerp(Vector3.ZERO, smoothstep(0.0, 0.5, lk.length()))
	var eye: Vector3 = at + b * off * k - (Vector3.ZERO if man else Vector3(0, 8, 0))
	if Terrain.interior != null:
		eye = Terrain.cam_fix(at + Game.origin, eye + Game.origin) - Game.origin  # (down a Hive: this side of the rock, not up on the surface over it)
	else:
		eye.y = maxf(eye.y, Terrain.ground_top(eye.x + Game.origin.x, eye.z + Game.origin.z) - Game.origin.y + (0.6 if man else 2.0))
	cam.global_position = eye
	cam.look_at(at + b * ahead * k)


func _hud_state() -> void:
	var host_note := Net.role == "host"
	_phase = String(target.phase)
	m.hud.spectating = {"cs": _cs(target) + (("  -  EJECTED" if _phase == "pod" else "  -  ON FOOT") if bailed_out(target) else ""), "slot": int(target.slot), "n": candidates().find(target) + 1, "of": candidates().size(),
		"human": Net.is_human(int(target.slot)), "host": host_note, "other": _other_flight(target),
		"free": m.free_cam.lost, "follow": m.free_cam.lost and m.free_cam.focus != null, "free_ok": m.free_cam.refused() == ""}


func _cs(w) -> String:
	var s := int(w.slot)
	if m.hud.names.has(s) and String(m.hud.names[s][0]) != "" and not String(m.hud.names[s][0]).is_valid_int():
		return String(m.hud.names[s][0])  # (another flight's own label, OtherWing: "TAKA-5", "HAYATE-2")
	if Net.is_human(s):
		var cs := String(Net.roster[s].get("cs", ""))
		return cs if cs != "" else String(Net.roster[s].get("name", "0%d" % s))
	return "%s-%d" % [m.radio._wing_id if m.radio else "ZERO", s]


## A guest: who it's watching, to the host every second and at each switch: its BETA are sent from round there (main_net._snap_at).
var _tell_t := 0.0
func _tell_host(dt: float) -> void:
	_tell_t -= dt
	if _tell_t <= 0.0 and Net.role == "client" and Net.online():
		_tell_t = 1.0
		Net.send_fx("spw", Vector3(Net.my_slot, int(target.slot), 0), Vector3.ZERO)


## The puppet the cockpit rides: the watched machine's pose this frame.
func _fill(dt: float) -> PilotMech:
	var w = target
	_tell_host(dt)
	var g := ghost
	_place(w)
	if String(w.phase) != _phase:
		_hud_state()  # (ejected, on foot, in a TSF again: the header says so)
	g.alive = true
	g.phase = "mech"
	g.pos = w.pos
	g.prev_pos = w.pos  # (RemotePilot.pos is already the smoothed playback: no physics interpolation on top)
	g.vel = w.vel
	g.yaw = w.yaw
	g.yaw_target = w.yaw
	g.roll = float(w.get("roll")) if w.get("roll") != null else 0.0
	g.pitch = 0.0
	g.noe = bool(w.noe)
	g.agl = float(w.agl)
	g.haf = bool(w.get("haf"))
	g.downed = bool(w.get("downed"))
	var mdl = w.get("model")
	if w is RemotePilot:
		g.stance = w.stance
		g.grounded = w.grounded
		g.aim_pitch = (mdl as MechModel).aim.x
		g.free_yaw = (mdl as MechModel).aim.y  # (their head look, as their state carries it)
		g.throttle = (mdl as MechModel).throttle
		g.stride = (mdl as MechModel).stride
		g.parts = _parts_of((mdl as MechModel).broken)
	else:  # a Wingman (the host's AI)
		var am: Vector2 = w.aim_rel()
		g.stance = (mdl as MechModel).stance
		g.grounded = not w.noe and w.agl < 1.0
		g.aim_pitch = am.x
		g.free_yaw = am.y
		g.throttle = (mdl as MechModel).throttle
		g.stride = (mdl as MechModel).stride
		g.parts = w.parts.duplicate()
	_seat_model()
	_kit_tick(w)
	g.prev_basis = g.basis()
	# What the pilot feels (the head on its spring): the change in velocity, in the body frame, smoothed.
	var a := (g.vel - _prev_vel) / maxf(dt, 0.001)
	_prev_vel = g.vel
	_acc = _acc.lerp(g.basis().inverse() * a, minf(dt * 8.0, 1.0))
	g.accel = _acc
	_watch_t += dt
	if _shot_path != "" and _watch_t >= 3.0:
		var path := _shot_path
		_shot_path = ""
		_take_shot(path)
	if _rubber:
		_rubber_tick(w, dt)
	if _test and not m.free_cam.lost:
		_test_log(dt)
	m.free_cam.lost_test(dt)
	if _leave_at >= 0.0 and _watch_t >= _leave_at and Net.role == "client":
		_leave_at = -1.0
		LogBatch.out("SPECTATE test: returning to the lobby (Backspace, YES)")
		m.ask_return_to_lobby()
		m.pause_menu.return_to_lobby.call_deferred()
	return g


## Sitting in this slot's machine now (main_net's shot handler: its hidden model still fires, the seat's gun kicks).
func watching(slot: int) -> bool:
	return active and target != null and is_instance_valid(target) and int(target.slot) == slot


## One of the watched machine's hand guns fired (main_net: a shot from it).
func on_shot(i: int) -> void:
	if _kit != null and is_instance_valid(_kit) and i >= 0 and i < 2:
		_kit.kick("arms", i, 0.7)


## The watched machine's kit from the seat (see the header): made the first time that pilot's watched, kept while spectating.
func _kit_for(w) -> FpArms:
	var tm = w.get("model")
	if not (tm is MechModel) or not is_instance_valid(tm) or m.fp_arms == null or m.cockpit == null:
		return null
	var s := int(w.slot)
	var e: Array = _kits.get(s, [])
	if not e.is_empty():
		if is_instance_valid(e[0]) and e[1] == tm:
			return e[0]
		if is_instance_valid(e[0]):
			(e[0] as Node).queue_free()  # (a new machine in that slot)
	var mm := tm as MechModel
	var fa := FpArms.new()
	fa.rifle_type = WeaponMeshes.parse_type(String(mm.livery.get("rifle", "")))  # (before _ready: its guns are built there)
	fa.rifle_type_l = WeaponMeshes.parse_type(Livery.gun_of(mm.livery, 0)) if mm.livery.has("rifle_l") else ""  # (its left's own gun: list item 40)
	fa.watch = mm
	fa.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fa.visible = false
	m.fp_arms.get_parent().add_child(fa)
	fa.set_pintle_load(String(mm.livery.get("pintle", Livery.PINTLE_DEFAULT)))
	fa.set_palette(mm.style_state.get("v3_P", {}), mm.held_cols, mm.armour_material((Livery.materials(mm.livery)["lt"] as StandardMaterial3D).albedo_texture, true), mm.style_state.get("v3_parts", {}), mm)
	if MechModel.is_v3(mm.style):
		fa.prewarm()
		fa.mirror_pylons(mm)
	_kits[s] = [fa, mm]
	LogBatch.out("SPECTATE kit: slot %d, hand guns %s, pylons %s, shield %s" % [s, fa.rifle_type + ((" / L " + fa.rifle_type_l) if fa.rifle_type_l != "" else ""), String(mm.livery.get("pintle", Livery.PINTLE_DEFAULT)), mm.shield_fitted])
	return fa


## Each frame watching (from _fill, before Cockpit.update places the arms): the watched machine's kit in the seat, as it holds it now
## (main_combat._sword_fp's hands, shield and pylon holster, read off that machine).
func _kit_tick(w) -> void:
	var fa := _kit_for(w)
	if fa != _kit:
		if _kit != null and is_instance_valid(_kit):
			_kit.visible = false
		_kit = fa
		_kit_pint = -1
	if fa == null:
		m.weapons.seat_slot = -1
		if m.cockpit.fp_arms != m.fp_arms:
			m.cockpit.fp_arms = m.fp_arms
		return
	var tm := fa.watch
	m.cockpit.fp_arms = fa
	m.fp_arms.visible = false  # (our own dead pilot's kit isn't in their seat)
	fa.visible = not (m.chase or m._outside or m.cinema) and not m.cockpit.body  # (as main._apply_view has its own)
	m.weapons.seat_slot = int(w.slot)  # (its muzzle flashes as your own from the seat: Weapons._seat_gun)
	m.weapons.seat_kit = fa
	m.weapons.seat_vel = w.vel
	for i in 2:
		var rn: Node3D = tm.rifles[i] if i < tm.rifles.size() else null
		var gm: MeshInstance3D = MechV3._rifle_mesh(rn) if rn != null else null
		fa.holstered[i] = gm == null or not (rn.visible and gm.visible)  # (no gun in that hand: on the hip, the shield's, a blade's, a knife's)
		var rto: int = tm.holster_to[i]
		fa.rack[i] = Vector3(rto, tm._holster[i] if rto >= 0 else -1.0, 0.0 if tm._rack_on[i] else 1.0)
	fa.onehand = tm.onehand
	fa.shield_on = tm.shield_fitted
	fa.shield_side = tm.shield_side
	if tm.shield_fitted and not fa.has_shield_mesh():
		var shn: Node3D = tm.style_state.get("v3_shield")
		if shn != null:
			for c in shn.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
					fa.set_shield_mesh(c)
					break
	fa.shield_block = tm.shield_block
	fa.shield_broken = tm.shield_broken
	if tm.pintle_state != _kit_pint:
		_kit_pint = tm.pintle_state
		fa.pintle_damage(PackedInt32Array([_kit_pint & 3, (_kit_pint >> 2) & 3]), tm.pintle_off)


## Our own pilot's arms back in our seat (as main._apply_view has them) and the kits gone.
func _kits_off() -> void:
	if m != null and is_instance_valid(m) and m.weapons != null and is_instance_valid(m.weapons):
		m.weapons.seat_slot = -1
		m.weapons.seat_kit = null
	if m != null and is_instance_valid(m) and m.cockpit != null and is_instance_valid(m.cockpit) and m.fp_arms != null and is_instance_valid(m.fp_arms) \
			and m.cockpit.fp_arms != m.fp_arms:
		m.cockpit.fp_arms = m.fp_arms
		m.fp_arms.visible = not (m.chase or m._outside or m.cinema) and is_instance_valid(m.player) and m.player.phase == "mech" and not m.cockpit.body
	for s in _kits:
		var fa = _kits[s][0]
		if is_instance_valid(fa):
			(fa as Node).queue_free()
	_kits.clear()
	_kit = null
	_kit_pint = -1


func _take_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
	LogBatch.out("SPECTATE shot: %s" % path)
	get_tree().quit()


static func _parts_of(mask: int) -> Dictionary:
	var parts: Dictionary = PilotMech.PART_MAX.duplicate()
	for i in PilotMech.PART_BITS.size():
		if (mask >> i) & 1:
			parts[PilotMech.PART_BITS[i]] = 0.0
	return parts


## What the HUD shows of their damage: the parts that are gone.
func broken_text() -> String:
	var out := []
	for k in ghost.parts:
		if float(ghost.parts[k]) <= 0.0:
			out.append(String(k).replace("_", " ").to_upper())
	return "NO DAMAGE REPORTED" if out.is_empty() else "LOST: " + ", ".join(out)


## --spectate-views: the cockpit, F3 four times (rear, side, front, the cockpit), F4 twice (high, the cockpit): 2 s each.
func _views_tick(dt: float) -> void:
	_views_t -= dt
	if _views_t > 0.0:
		return
	_views_t = 2.0
	var mdl: Node3D = target.get("model")
	var view := "cockpit" if not m.chase else ("side" if m._chase_side else ("front" if m._chase_front else ("high" if m._chase_high else "rear")))
	var cam: Camera3D = m.chase_cam if m.chase else m.sensor_cam
	var mid := (target as Node3D).get_global_transform_interpolated() * Vector3(0, 8, 0)
	var ang := rad_to_deg((-cam.global_basis.z).angle_to(mid - cam.global_position))
	LogBatch.out("SPECTATE VIEW %s of slot %d: cam %.1f m from their machine, %.1f deg off it, %.0f m from my wreck; their model %s, they %.0f km/h" % [
		view, int(target.slot), cam.global_position.distance_to(mid), ang, cam.global_position.distance_to(Game.to_render(m.player.render_pos())),
		"drawn" if mdl.is_visible_in_tree() else "hidden", ghost.speed_kmh()])
	if _views_dir != "":
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(_views_dir.path_join("view_%d_%s.png" % [_views_i, view]))
	const KEYS: Array[StringName] = [&"chase_view", &"chase_view", &"chase_view", &"chase_view", &"high_view", &"high_view"]
	if _views_i >= KEYS.size():
		_views_t = -1.0
		return
	var ev := InputEventAction.new()
	ev.action = KEYS[_views_i]
	ev.pressed = true
	Input.parse_input_event(ev)
	_views_i += 1


func _test_log(dt: float) -> void:
	_test_t -= dt
	if _test_t > 0.0:
		return
	_test_t = 2.0
	var cam: Camera3D = m.sensor_cam
	var eye := Game.to_render(ghost.render_origin())
	LogBatch.out("SPECTATE %.1f watching %s slot %d (%d/%d): cam %.1f m from their cockpit, they %.0f km/h %s agl %.0f, my radio mourning %s, hud '%s'" % [
		m.mission_t, _cs(target), target.slot, int(m.hud.spectating.get("n", 0)), int(m.hud.spectating.get("of", 0)),
		cam.global_position.distance_to(eye), ghost.speed_kmh(), Hud.mode_text(ghost), ghost.agl, m.radio.mourning if m.radio else false,
		"SPECTATING: " + String(m.hud.spectating.get("cs", ""))])
	var d := cam.global_position.distance_to(eye)
	if d < 15.0 and String(m.hud.spectating.get("cs", "")) != "":
		_test_good += 1
		if _test_good == 3:
			LogBatch.out("SPECTATE TEST %s: PASS (the camera rides in %s's cockpit, %.1f m from its eye point; HUD 'SPECTATING: %s')" % [Net.role, _cs(target), d, String(m.hud.spectating.get("cs", ""))])


## Tests (--rubberlog): how far the watched pilot, as drawn, jumps off the path of its own velocity each frame (m), every 5 s.
var _rubber := "--rubberlog" in OS.get_cmdline_user_args()
var _rb_p := Vector3.INF
var _rb_w = null
var _rb_t := 0.0
var _rb: Array = []  # each frame's jump (m)
var _rb_back := 0  # frames drawn going backwards
var _rb_hitch := 0  # of the frames over 1 m, those over 34 ms long
var _rb_dt := 0.0  # the longest of them (s)


func _rubber_tick(w, dt: float) -> void:
	if w != _rb_w or not w is RemotePilot:
		_rb_w = w
		_rb_p = Vector3.INF
	var p: Vector3 = w.pos
	if _rb_p != Vector3.INF:
		var step := p - _rb_p
		var off := (step - (w.vel as Vector3) * dt).length()
		_rb.append(off)
		if off > 1.0:
			_rb_hitch += 1 if dt > 0.034 else 0
			_rb_dt = maxf(_rb_dt, dt)
		if (w.vel as Vector3).length() > 20.0 and step.dot(w.vel) < 0.0:
			_rb_back += 1
	_rb_p = p
	_rb_t += dt
	if _rb_t < 5.0 or _rb.is_empty():
		return
	_rb.sort()
	var big := 0
	for j in _rb:
		big += 1 if float(j) > 1.0 else 0
	LogBatch.out("RUBBER slot %d %.0f km/h: %d frames, jump p50 %.2f p99 %.2f max %.2f m, over 1 m %d (%d of them frames over 34 ms, the longest %.0f ms), backwards %d; delay %.0f ms, jitter %.0f, interval %.0f" % [
		int(w.slot), (w.vel as Vector3).length() * 3.6, _rb.size(), _rb[_rb.size() / 2], _rb[int(_rb.size() * 0.99)], _rb[-1], big, _rb_hitch, _rb_dt * 1000.0, _rb_back,
		float(w.get("delay")) * 1000.0 if w is RemotePilot else 0.0, float(w.get("_jit")) * 1000.0 if w is RemotePilot else 0.0, float(w.get("_interval")) * 1000.0 if w is RemotePilot else 0.0])
	_rb.clear()
	_rb_back = 0
	_rb_hitch = 0
	_rb_dt = 0.0
	_rb_t = 0.0
