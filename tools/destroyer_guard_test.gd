extends Node
## A Destroyer-class's charge met with the shield up, the sword's guard and a timed parry: on the surface (Swarm) and in the Hive's
## tunnels (TunnelSwarm: BLACK MARROW), where neither was asked till 2026-12-26. GUARDTEST lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/destroyer_guard_test.tscn -- --debug-scene=<scene> [--shield]
##   scenes: destroyer_impact (the surface), hive_spire_solo (underground), hive_spire (the rim, with a wing: its shields too)
##   --shield: the shield's cases; without it the sword's. --guardlog: the parry tick by tick.

const V := 30.0  # m/s it comes at
const FROM := 70.0  # m off
const TORSO := 6000.0  # (so an unblocked 999 is measured, not the end of the run)

var m
var p: PilotMech
var cases: Array = []
var ci := -1
var t := 0.0
var st := ""
var c := {}  # the surface's Destroyer-class
var ti := -1  # the tunnels'
var at := Vector3.ZERO
var yaw := 0.0
var off := 0.0  # m: the tunnels' charge, driven by hand
var from_dir := Vector3.ZERO
var who = null
var was := {}
var fails := 0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or Game.swarm == null or st == "done":
		return
	t += dt
	var tun = TunnelSwarm.live
	if st == "":
		if t < 3.0 or not Game.player.grounded:
			return
		m = get_tree().current_scene
		p = m.player
		at = p.pos
		yaw = p.yaw
		if "--shield" in OS.get_cmdline_user_args():
			cases = ["none", "shield_plate", "shield_noplate"]
			for w in Game.wing:
				if w is Wingman and w.alive and w.shield != null and w.model.shield_fitted:
					cases += ["wing_plate", "wing_noplate", "wing_none"]
					break
			if tun != null:
				cases.append("shield_guest_plate")
				if "wing_plate" in cases:
					cases += ["wing_brace_shield", "wing_brace_sword"]  # (the wing's own brace, Wingman._brace_try, on a tunnel's charge)
			cases.append("shield_behind")
		else:
			cases = ["none", "guard", "parry", "guard_behind"]
			if tun != null:
				cases.insert(3, "guard_guest")
			m.sword.draw()
		print("GUARDTEST %s, tunnels %s, cases %s" % [OS.get_cmdline_user_args(), tun != null, cases])
		_next()
		return
	if tun != null:
		for i in tun.n:  # (nobody else in it)
			if i != ti and tun.alive[i] != 0 and tun.nav.a_mode[i] != TunnelNav.M_OFF:
				tun.nav.a_mode[i] = TunnelNav.M_OFF
				tun.released[i] = 0
	var cs: String = cases[ci]
	p.auto = {"shield": cs.begins_with("shield"), "guard": cs.begins_with("guard")}
	if cs.begins_with("wing"):
		who.shield.show_t = 0.5 if cs != "wing_none" else 0.0
		if cs == "wing_none":
			who.shield._hold_t = 0.0
			who.shield.up = false
	if st == "settle":
		_hold()
		if t > 2.5:
			_charge()
	elif st == "run":
		var d := _drive(dt)
		_hold()
		if cs == "parry" and d < 24.0 + V * 0.30 and not has_meta("parried"):
			set_meta("parried", true)
			p.auto["parry"] = true
			p.auto["guard"] = true
		elif has_meta("parried"):
			p.auto["guard"] = true
		if cs.begins_with("wing_brace"):
			if cs.ends_with("sword"):
				_sword_up()
			if d < 45.0 and not has_meta("braced"):
				var l := TunnelSwarm.lanes(who.pos, 3.0, 24.0)
				if not l.is_empty():
					set_meta("braced", who._brace_try(l[0], 1, [0.0, 0.0, true, true]))
					print("GUARDTEST   braced on the %s: %s, brace_id %d" % [who.brace_kit, get_meta("braced"), who.brace_id])
			elif who._ram_plan != Vector2.ZERO:
				who._brace_tick(dt)  # (caught: the slide)
			elif has_meta("braced") and who.brace_id >= 0:
				set_meta("held", d)
				who._brace_tick(dt)
		var lost := _lost()
		if cs == "parry" and d < 40.0 and OS.get_cmdline_user_args().has("--guardlog"):
			print("GUARDTEST   %.1f m off, the sword: %s %.2f, stance %.2f, braced %s" % [d, m.sword.act, m.sword.u, m.sword.model.stance, m.sword._braced(false)])
		if lost > 0.5 or not who.alive or who._dimp_t > 0.0 or d < 8.0 or (who != p and who._ram_plan != Vector2.ZERO):
			st = "watch"
			t = 0.0
		elif t > 8.0:
			_row("no contact")
	elif st == "watch":
		if cs.begins_with("wing_brace"):
			who._brace_tick(dt)  # (parked, its own update doesn't run it: the slide)
		if has_meta("parried"):
			p.auto["guard"] = true
		if t > 0.8:
			_row("")


func _hold() -> void:
	who.pos = at
	who.vel = Vector3.ZERO
	who.yaw = yaw
	if who == p:
		p.yaw_target = yaw
	else:  # (yours held out of its reach)
		p.pos = at + Vector3(250, 200, 0)
		p.vel = Vector3.ZERO
		who.story_park = true
		who.agl = 0.0  # (on its feet: in the air with no plates a shield is only shoved, on the surface too)
	for w in Game.wing:
		if w is Wingman and w != who:  # (nor the rest of the wing in it)
			w.story_park = true
			w.pos = at + Vector3(700 + 60 * w.slot, 200, 0)
			w.vel = Vector3.ZERO


func _lost() -> float:
	var l := 0.0
	for k in was:
		l += maxf(float(was[k]) - float(who.parts[k]), 0.0)
	return l


func _next() -> void:
	ci += 1
	if ci >= cases.size():
		st = "done"
		print("GUARDTEST %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	var cs: String = cases[ci]
	for k in ["parried", "braced", "held"]:
		remove_meta(k)
	who = p
	if cs.begins_with("wing"):
		for w in Game.wing:
			if w is Wingman and w.alive and w.shield != null and w.model.shield_fitted:
				who = w
				break
		at = who.pos
		yaw = who.yaw
		who.shield.plates = 0 if cs == "wing_noplate" or cs.begins_with("wing_brace") else 4
		who.shield.broken_t = 0.0
	who.parts = PilotMech.PART_MAX.duplicate()
	who.parts["torso"] = TORSO
	who.downed = false
	who.pinned = false
	who.stun_t = 0.0
	who._dimp_t = 0.0
	if who == p:
		p.jump_lost = false
		m.last_resort.reset()
	if m.shield.fitted():
		m.shield.plates = 0 if cs == "shield_noplate" else 4
		m.shield.broken_t = 0.0
	st = "settle"
	t = 0.0


func _charge() -> void:
	var away := Vector3(-sin(yaw), 0, -cos(yaw)) * (-1.0 if String(cases[ci]).ends_with("behind") else 1.0)
	var tun = TunnelSwarm.live
	if tun != null:
		ti = tun.kind.find("destroyer")
		tun._whole(ti)
		tun.released[ti] = 1
		tun._come_in(ti)
		tun.nav.a_mode[ti] = TunnelNav.M_FREE
		tun.nav.a_em[ti] = 0.0
		tun.nav.a_up[ti] = Vector3.UP
		tun.nav.a_fwd[ti] = -away
		tun.nav.a_pos[ti] = who.pos + away * FROM
		tun._look[ti] = 0
		tun.cd[ti] = 0.0
	else:
		c = Game.swarm.story_bring("destroyer", who.pos + away * (FROM + 40.0), -away)
		c["dfv"] = V
		c["dfy"] = atan2(away.x, away.z)
		Swarm.set_bv(c, V)
		Game.swarm._cd[int(c["id"])] = 0.0
		Game.swarm.story_prey(c, who)
	off = FROM
	from_dir = away
	was = who.parts.duplicate()
	st = "run"
	t = 0.0


## The charge a tick on (the surface's runs by itself); how far off it is.
func _drive(dt: float) -> float:
	var tun = TunnelSwarm.live
	if tun == null:
		return Vector2(Swarm.bpos(c).x - who.pos.x, Swarm.bpos(c).z - who.pos.z).length() if Swarm.balive(c) else INF
	off = maxf(off - V * dt, 0.0)  # (by hand: the rock, and what the paths make of it, are not this test's)
	tun.nav.a_pos[ti] = who.pos + from_dir * off
	tun.nav.a_fwd[ti] = -from_dir
	tun.nav.a_mode[ti] = TunnelNav.M_FREE
	tun.nav.a_spd[ti] = V
	tun.hp[ti] = 5000.0  # (the wing's guns don't stop it on the way; a plate's 9999 does)
	if String(cases[ci]).contains("guest") and off < 26.0:
		# (another player's: the host's word that it struck comes in with it already stopped, on a machine that decides nothing)
		tun.nav.a_spd[ti] = 0.0
		tun.authority = false
		m._on_player_hit("torso", 999.0, "destroyer")
		tun.authority = true
	tun._look[ti] = 0
	return off


## A two-handed Type-79 on guard in the wingman's hands, its shield off.
func _sword_up() -> void:
	who.model.shield_fitted = false
	who.model.sword_one_hand = false
	who.melee.engaged = true
	who.melee.drawn = true
	who.melee.act = "guard"


func _row(note: String) -> void:
	var cs: String = cases[ci]
	var tun = TunnelSwarm.live
	var lost := _lost()
	var alive: bool = tun.alive[ti] != 0 if tun != null else Swarm.balive(c)
	var open: bool = cs.ends_with("none") or cs.ends_with("behind")
	var hurt: bool = lost > 40.0 or who.pinned or who.downed or not who.alive
	var ok: bool = hurt == open and note == ""
	if cs.ends_with("_plate"):
		ok = ok and not alive  # (a reactive plate kills it)
	if cs.begins_with("wing_brace"):
		ok = ok and bool(get_meta("braced", false)) and float(get_meta("held", 99.0)) < 26.0  # (it took it on, and held till it struck)
		if cs.ends_with("sword"):
			ok = ok and who.braces[1] > 0
			note += " caught on the blade %d" % who.braces[1]
		note += " held to %.0f m" % float(get_meta("held", 99.0))
	fails += 0 if ok else 1
	print("GUARDTEST %s %-15s lost %.0f, knocked down or dead %s, the Destroyer-class %s, plates %s %s" % ["ok " if ok else "BAD", cs, lost, who.pinned or who.downed or not who.alive, "alive" if alive else "dead",
		(who.shield.plates if who != p else m.shield.plates), note])
	if tun != null:
		tun.nav.a_mode[ti] = TunnelNav.M_OFF
		tun.released[ti] = 0
		ti = -1
	elif alive:
		Game.swarm.hit(c, 99999.0, Vector3.ZERO)
	_next()
