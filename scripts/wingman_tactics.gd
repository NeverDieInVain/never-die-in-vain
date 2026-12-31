extends "res://scripts/wingman_damage.gd"
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 6: hard dash, the tall-body (DZA) reads, panic and breaking point, rescue/dry/carry, the Fort-class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.



## Hand i has no gun for the sortie (Weapons.hand_gun_out's rule): the Type-92's hand, the long gun's left, a hand-carried
## sword's hand, a gun let go for the pod carry, its arm shot off.
func rifle_out(i: int) -> bool:
	return i == shield_arm or gun_lost[i] or (i == 0 and _long_gun) or (model != null and ((int(model.hand_sword) & (1 << i)) != 0 or bool(model.gun_dropped[i]))) 		or float(parts["l_arm" if i == 0 else "r_arm"]) <= 0.0


## The spare magazines hand i's gun can have: rspares (Weapons.HIP_MAGS, or a mod gun's own) each with two guns carried, both hips' with one, none without.
func spare_cap(i: int) -> int:
	if rifle_out(i):
		return 0
	return rspares * (1 if not rifle_out(1 - i) else 2)


## THE HIP MAGAZINES (Weapons._pool_hip_mags): a gone gun's spares pass to the gun still
## carried (past the hips' room thrown away), its loaded magazine gone with it.
func _pool_hip_mags() -> void:
	# Both hands draw on the same two hips. Check the loadout just once per
	# hand per tick, including a dropped gun or a change of shield arm.
	var left_out := rifle_out(0)
	var right_out := rifle_out(1)
	if left_out:
		ammo["rifle"][0] = 0
	if right_out:
		ammo["rifle"][1] = 0
	if left_out or right_out:
		var total := mini(int(spare_mags[0]) + int(spare_mags[1]), 2 * rspares)
		spare_mags[0] = 0 if left_out else total
		spare_mags[1] = 0 if right_out else total
		return
	# Two guns normally fit already. A refit can leave a surplus on one hip.
	if int(spare_mags[0]) > rspares:
		spare_mags[1] = mini(rspares, int(spare_mags[1]) + int(spare_mags[0]) - rspares)
		spare_mags[0] = rspares
	elif int(spare_mags[1]) > rspares:
		spare_mags[0] = mini(rspares, int(spare_mags[0]) + int(spare_mags[1]) - rspares)
		spare_mags[1] = rspares


# --- the breaking point ---

func _stress_tick(dt: float, swarm: Swarm) -> void:
	# (only the BETA that can reach her count: a herd 30 m under a machine flying over it isn't "on her",
	# and the boxed-in call needs them round her on three sides, not under her: the Developer 2026-10-23 #1,
	# "they complain and panic when flying over, e.g. I'm boxed in, not really true")
	# (WINGPICK: the walk in one C++ pass, WingGrid.crowd; --swarm=gd / --wing-pick=gd: _crowd_gd)
	var r: PackedFloat64Array
	if _pk != null:
		_pg_fresh(swarm)
		r = _pk.crowd(pos, CROWD_R, CROWD_DY)
	else:
		r = _crowd_gd(swarm)
	var n := int(r[0])
	var quad := int(r[1])
	var mid := Vector3(r[2], r[3], r[4])
	_near_n = n
	_crowd_mid = mid / n if n > 0 else Vector3.INF
	_box_sides = (quad & 1) + ((quad >> 1) & 1) + ((quad >> 2) & 1) + ((quad >> 3) & 1)
	stress += (maxf(_near_n - 6, 0) * 0.6 + latched * 4.0) * dt
	if _near_n < 4 and latched == 0:
		stress = maxf(stress - 3.0 * dt, 0.0)


## _stress_tick's walk in GDScript (WINGPICK's fallback): [n, quad, their sum x, y, z].
func _crowd_gd(swarm: Swarm) -> PackedFloat64Array:
	var n := 0
	var quad := 0
	var mid := Vector3.ZERO
	for c in _pg_near(swarm, pos, CROWD_R):
		var cp: Vector3 = Swarm.bpos(c)
		if pos.y - cp.y > CROWD_DY:
			continue
		n += 1
		mid += cp
		quad |= 1 << (int(cp.x >= pos.x) + 2 * int(cp.z >= pos.z))
	return PackedFloat64Array([n, quad, mid.x, mid.y, mid.z])


func _crippled() -> bool:
	return jump_lost or _legless() or float(parts["l_jump"]) <= 0.0 or float(parts["r_jump"]) <= 0.0


func nerve() -> Array:
	return NERVE_ELSE if _skill_off else NERVE.get(pilot_class, NERVE_ELSE)


## Once a second: is this the moment the pilot cracks? Rare: a high threshold, badly hurt, a
## coin toss, and much harder once someone in the wing already has this sortie.
func _maybe_break() -> void:
	# THE DECISION STEP's supply choice (WingDecide.supply): home (the legless rule), or nothing left to fight with
	var legless_lift: bool = _legless() and alive and phase == "mech" and not downed and not scripted and _end_t < 0.0 and _thrust() > 0.0 \
			and panic in ["", "retreat"] and (not going_home or panic == "")
	var unarmed: bool = panic == "" and _end_t < 0.0 and not scripted and not _armed() and not cornered() and _thrust() > 0.0
	var sup: String = WingDecide.supply(pic, legless_lift, unarmed, false, false)[0]
	if sup == "home":
		_go_home()
		return
	if panic != "" or _end_t >= 0.0 or scripted:
		return
	if sup == "withdraw":
		if _panic_log:
			LogBatch.out("PANICLOG %s has nothing left to shoot with (arms %d/%d, cannon rounds %d): retreat" % [callsign, roundi(float(parts["l_arm"])),
				roundi(float(parts["r_arm"])), ammo["cannon"][0] + ammo["cannon"][1]])
		start_panic("retreat")
		return
	var nv: Array = nerve()
	var threshold := BREAK_POINT * float(nv[0]) * (1.0 + 0.7 * Game.panics)
	if jump_lost:
		threshold *= 0.4  # going down anyway: decide now
	if stress < threshold:
		return
	if float(parts["torso"]) / PART_MAX["torso"] > float(nv[1]) and not _crippled():
		return
	if randf() > (0.8 if jump_lost else 0.35):
		return
	# Still flying, on its feet and fit, with only a few on the hull: it keeps shaking them off (the spin,
	# _handle_latched), it doesn't blow itself up mid-air (playtest 2026-10-15: one with a few Tank-class
	# on it flew about, then self-destructed).
	if latched > 0 and not downed and not pinned and not _crippled() and _thrust() > 0.0 and _near_n < 14:
		return
	var crowd := _near_n + latched * 3 + (10 if _legless() else 0) + randi_range(-3, 3)
	if not cornered():
		# Still flying or on its feet (whatever it's lost): it gets out of there. Never the self-destruct,
		# never the pod (the Developer 2026-10-16). Mostly back out on the deck, under the laser line; now
		# and then (a big crowd, a nervous one) the blind climb out of it, into the sky the Laser-class own.
		var pers := String(PilotGen.member_for_slot(slot).get("pers", "steady"))
		var blind := clampf(float(ESCAPE_BLIND.get(pers, 0.25)) + (0.15 if crowd >= 24 else 0.0), 0.0, 0.9)
		var choice := "escape" if randf() < blind else "retreat"
		if _panic_log:
			LogBatch.out("PANICLOG %s cracks, mobile (agl %.1f, thrust %.2f, crowd %d, torso %d%%, arms %d/%d): %s, not a self-destruct" % [callsign, agl,
				_thrust(), crowd, roundi(100.0 * float(parts["torso"]) / PART_MAX["torso"]), roundi(float(parts["l_arm"])), roundi(float(parts["r_arm"])), choice])
		start_panic(choice)
		return
	# Cornered (grounded with the jump units gone, or legless with no lift): the countdown, and only now
	# and then the pod (the machine's finished, but a pilot rarely gets out).
	var c2 := "sdeject" if randf() < SD_EJECT_SHARE else "sd"
	if _panic_log:
		LogBatch.out("PANICLOG %s cracks, cornered (%s, crowd %d): %s" % [callsign, _cornered_why(), crowd, c2])
	start_panic(c2)


## Her last act: the self-destruct set (or the pod out): her routine calls are off the air (Radio._last_act_drop).
func last_act() -> bool:
	return alive and (_sd_t > 0.0 or panic in ["sd", "sdeject", "bail"] or phase == "pod")


func _cornered_why() -> String:
	if downed:
		return "downed"
	if pinned:
		return "pinned"
	if jump_lost and agl <= 3.0:
		return "jump units gone, grounded"
	return "legless, no lift" if cornered() else "mobile"


## The countdown runs (a self-destruct set with the BETA on the machine): once nothing has been on
## the hull for SD_ABORT_CLEAR s (shot off, shaken off, thrown off), a machine that can still get up
## and fight (_sd_fit) is stood down: "They're off! Aborting, aborting! Thanks, <you>!" A crippled one
## counts on (and an sdeject still ejects on time). Not in the countdown's last LastResort.SD_ABORT_MIN s.
func _sd_abort_tick(dt: float) -> void:
	if not alive or phase != "mech" or _end_t >= 0.0 or _mech_dead or _sd_t <= LastResort.SD_ABORT_MIN:
		return
	if latched > 0:
		_sd_clear_t = 0.0
		return
	_sd_clear_t += dt
	if _sd_clear_t < SD_ABORT_CLEAR:
		return
	if not _sd_fit():
		if not _sd_unfit_said:
			_sd_unfit_said = true
			LogBatch.out("SD ABORT %s: no (clear, but the machine's finished: torso %d%%, legs %d%%/%d%%, jump units %s)" % [callsign,
				roundi(100.0 * float(parts["torso"]) / PART_MAX["torso"]), roundi(100.0 * float(parts["l_leg"]) / PART_MAX["l_leg"]),
				roundi(100.0 * float(parts["r_leg"]) / PART_MAX["r_leg"]), "lost" if _crippled() else "ok"])
		return
	_abort_sd()


## Can this machine get up and fight on? Not crippled (jump units, legs), the torso and both legs above
## their floors (the countdown's own SD floor holds a part at 1%: that's a dead machine, not a saved one).
func _sd_fit() -> bool:
	if _crippled() or stun_t > 0.0:
		return false
	if float(parts["torso"]) / PART_MAX["torso"] <= SD_ABORT_TORSO:
		return false
	return float(parts["l_leg"]) / PART_MAX["l_leg"] > SD_ABORT_LEG and float(parts["r_leg"]) / PART_MAX["r_leg"] > SD_ABORT_LEG


func _sd_free_tick(dt: float) -> void:
	if cornered() or _rise_t > 0.0 or _thrust() <= 0.0 or _mech_dead:
		_sd_free_t = 0.0
		return
	_sd_free_t += dt
	if _sd_free_t < SD_FREE_T:
		return
	_sd_free_t = 0.0
	if _panic_log:
		LogBatch.out("PANICLOG %s free with the countdown running (%.1f s left, agl %.1f, thrust %.2f, fit %s): stood down" % [callsign, _sd_t, agl,
			_thrust(), _sd_fit()])
	_abort_sd()
	if not _sd_fit():
		start_panic("retreat")


## Stand the self-destruct down: back on its feet (downed or pinned) and back in the fight.
func _abort_sd() -> void:
	var left := _sd_t
	_sd_t = -1.0
	_eject_at = -1.0
	_sd_rescuable = false
	panic = ""
	stress = 40.0  # (shaken, but it's passed)
	_decide_t = 0.0
	if downed:
		_tough_up()  # (up off the ground: nothing on it now)
	if pinned:
		_unpin()
	if Game.radio:
		# (the farewell's answer, the eject call, the wing's "she's down", still waiting: not now)
		var stale := ["sd_%s" % callsign, "react_sd_%s" % callsign, "eject_%s" % callsign, "react_eject_%s" % callsign, "react_down_%s" % callsign]
		Game.radio.queue = Game.radio.queue.filter(func(q): return not stale.has(String(q[0])))
	_said.erase("sd_abort_%s" % callsign)
	_say("sd_abort_%s" % callsign, 0.0)  # "...They're off! Aborting, aborting! Thanks, <you>!"
	Net.send_fx("sdab", pos, Vector3(slot, 1, 0))  # (the clients: the toast, the call; they see it get up in its state)
	LogBatch.out("SD ABORT %s: clingers cleared, self-destruct stood down with %.1f s left (torso %d%%)" % [callsign, left,
		roundi(100.0 * float(parts["torso"]) / PART_MAX["torso"])])


## Panic: straight up and away from the swarm, into the sky the Laser-class own.
func _move_escape(dt: float, swarm: Swarm) -> void:
	_panic_t += dt
	# (off the nearest BETA, not off her target: with the guns quiet she had none, and hung where she was; NDIV-4J)
	var away := Vector3.ZERO
	var near := swarm.nearest_active(pos, RETREAT_CLEAR_R)
	if not near.is_empty():
		away = Vector3(pos.x - Swarm.bpos(near).x, 0, pos.z - Swarm.bpos(near).z).normalized()
	_retreat_clear = _retreat_clear + dt if near.is_empty() or Swarm.bpos(near).distance_to(pos) > ESCAPE_CLEAR_R else 0.0
	var want := away * 30.0
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(40.0 * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	if latched > 0 and fmod(_panic_t, 1.0) < dt:
		swarm.shake_off(slot, 1)  # climbing hard tears them off
	# Clear of them for a few seconds, or long enough whatever's about, and they come back to their senses (Laser-class
	# up or not: it waited for the last of them till 2026-12-22, ESCAPE_MAX above).
	if (_retreat_clear >= ESCAPE_CLEAR_T and _panic_t > 8.0) or _panic_t > ESCAPE_MAX:
		LogBatch.out("ESCAPE OVER %s after %.0f s (clear of the BETA %.0f s)" % [callsign, _panic_t, _retreat_clear])
		panic = ""
		stress = 40.0
		_decide_t = 0.0
		_say("thanks_%s" % callsign, 0.0)


## Retreat (a pilot that can still fly, cracked or with nothing left to shoot): out of it on the deck,
## under the laser line (_vertical's NOE rules, the ceiling the same law), away from the nearest BETA and
## back toward our side of the front (FrontBand.fwd). Clear of them for RETREAT_CLEAR_T s it stops there;
## one that still has a gun comes back to the fight then, one that hasn't holds where it is.
func _move_retreat(dt: float, swarm: Swarm, ldr = null) -> void:
	_panic_t += dt
	if going_home:
		_move_home(dt, swarm)
		return
	if not _dry_out and ldr != null and is_instance_valid(ldr) and ldr.alive and _panic_t > 3.0 			and Vector2(ldr.pos.x - pos.x, ldr.pos.z - pos.z).length() > RETREAT_REJOIN:
		panic = ""
		stress = 40.0
		_decide_t = 0.0
		LogBatch.out("RETREAT OVER %s: the flight's %.0f m off, back to her lead" % [callsign, Vector2(ldr.pos.x - pos.x, ldr.pos.z - pos.z).length()])
		return
	if _panic_t > float(nerve()[2]) and latched == 0 and _near_n < 4 and _armed() and not _dry_out and not _crippled():
		panic = ""
		stress = 40.0
		_decide_t = 0.0
		LogBatch.out("RETREAT OVER %s: a breath, and back to it (%s)" % [callsign, pilot_class])
		return
	var near := swarm.nearest_active(pos, RETREAT_CLEAR_R)
	var want := Vector3.ZERO
	if not near.is_empty():
		_retreat_clear = 0.0
		var away := Vector3(pos.x - Swarm.bpos(near).x, 0, pos.z - Swarm.bpos(near).z).normalized()
		if FrontBand.has:
			away = (away + Vector3(-FrontBand.fwd.x, 0, -FrontBand.fwd.y) * 0.8).normalized()
		# (the leash, 2026-10-27: deep in their country "our side" is kilometres off; she pulled out 1.4 km from the flight
		# in a Laser-class kill and was lased flying back alone: the FAIR DEATH AUDIT's route bug, S kitayama 6405. Past
		# RETREAT_LEASH m from her lead she pulls back toward the flight, not away from it)
		if ldr != null and is_instance_valid(ldr) and ldr.alive:
			var tl := Vector3(ldr.pos.x - pos.x, 0, ldr.pos.z - pos.z)
			var dl := tl.length()
			if dl > RETREAT_LEASH * 0.5 and dl > 1.0:
				away = (away + tl / dl * clampf((dl - RETREAT_LEASH * 0.5) / (RETREAT_LEASH * 0.5), 0.0, 2.0)).normalized()
		want = away * RETREAT_V
	else:
		_retreat_clear += dt
		if _retreat_clear >= RETREAT_CLEAR_T and _armed() and not _dry_out:  # (dry: she holds there, _dry_think ends it)
			panic = ""
			stress = 40.0
			_decide_t = 0.0
			LogBatch.out("RETREAT OVER %s: clear, back to the fight" % callsign)
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(35.0 * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	if latched > 0 and fmod(_panic_t, 1.5) < dt:
		swarm.shake_off(slot, 1)


## GOING HOME: out of the mission for good (a retreat with no way back to the fight). why: "legs" (both gone), "bingo" (her own
## tank: StorySortie._solo_rules, home alone while the flight fights on).
func _go_home(why := "legs") -> void:
	if not going_home:
		LogBatch.out("HOME %s: %s, pulling out for home (%.0f m off, propellant %.0f%%)" % [callsign, "bingo fuel" if why == "bingo" else "both legs gone",
			Vector2(_home_pt.x - pos.x, _home_pt.z - pos.z).length(), propellant])
		# pullout_<cs>: "They took both my legs ... I'm pulling out" (a generated pilot: her voice's pool take, if it has one)
		var pl := "pullout_%s" % callsign
		var gv := String(PilotGen.member_for_slot(slot).get("voice", ""))
		if (Game.radio == null or Game.radio.EVENTS.has(pl)) and (gv == "" or PilotVoice.has(gv, "line_pullout.a")):
			_say(pl, 0.0)
	going_home = true
	panic = "retreat"
	_dry_out = false
	_retreat_clear = 0.0
	_panic_t = 0.0
	# THE LEGLESS FLIGHT (the Developer 2026-11-17: "losing legs should make flight harder and for rookies they might simply
	# not have the skills to get very far before crashing"): no legs under it, the machine flies badly; by her class she
	# may lose it on the way out (HOME_CRASH), a few seconds to a quarter-minute in, with a scream on the net first.
	if why == "legs" and not scripted and not story_tough and randf() < float(HOME_CRASH.get(pilot_class, 0.35)):
		_home_crash_t = _t + randf_range(HOME_CRASH_T.x, HOME_CRASH_T.y)
		LogBatch.out("HOME %s: legless and %s: she'll lose it %.0f s out" % [callsign, pilot_class.to_lower(), _home_crash_t - _t])


const HOME_CRASH := {"ROOKIE": 0.5, "PILOT": 0.35, "VETERAN": 0.2, "ACE": 0.1, "KENSEI": 0.05}
const HOME_CRASH_T := Vector2(5.0, 25.0)
const HOME_WOBBLE := 0.35  # (legless: its speed home wanders this much, the machine fighting its trim)
var _home_crash_t := -1.0
var _home_crash_said := false


## The way to `h` from here, flat (its length how far): by the streets where there's a city in between, as every other move of
## the wing's (CityNav.route), not into a block and stuck against it. Asked for a point STREET_LOOK m on, not the whole way:
## inside RoadRails.NEAR, so the streets' own route and never the rails (far from its goal they run it down the nearest big road
## whichever way that goes: one out for home went to and fro along the wall road, 14 m up, for good).
const STREET_LOOK := RoadRails.NEAR * 0.95


func _street_way(h: Vector3) -> Vector3:
	var to := Vector3(h.x - pos.x, 0.0, h.z - pos.z)
	if not CityNav.on() or to.length() <= 1.0:
		return to
	var on := to.limit_length(STREET_LOOK)
	var way := CityNav.route(slot, pos, pos + on) - pos
	way.y = 0.0
	return way.normalized() * to.length() if way.length() > 0.5 else to


## The legless crash on the way (HOME_CRASH). True: it's lost.
func _home_lost_it() -> bool:
	if _home_crash_t > 0.0 and alive:
		if not _home_crash_said and _t >= _home_crash_t - 1.5:
			_home_crash_said = true
			var ln := "lasered_%s" % callsign  # (her scream: no line of its own yet)
			if Game.radio == null or Game.radio.EVENTS.has(ln):
				_say(ln, 0.0)
		if _t >= _home_crash_t:
			_home_crash_t = -1.0
			LogBatch.out("HOME %s: lost it flying home legless, into the ground" % callsign)
			_die("CRASHED (LEGLESS)")
			return true
	return false


func _move_home(dt: float, swarm: Swarm) -> void:
	if _home_lost_it():
		return
	var to := _street_way(_home_pt)
	var dist := to.length()
	var want := Vector3.ZERO
	if dist > HOME_R:
		want = to / dist
		var near := swarm.nearest_active(pos, RETREAT_CLEAR_R)
		if not near.is_empty():
			want = (want + Vector3(pos.x - Swarm.bpos(near).x, 0, pos.z - Swarm.bpos(near).z).normalized()).normalized()  # (round them)
		want *= RETREAT_V * (1.0 - HOME_WOBBLE * (0.5 + 0.5 * sin(_t * 1.7 + float(slot))))
	elif not home_safe:
		home_safe = true
		LogBatch.out("HOME %s: home, out of it (propellant %.0f%%)" % [callsign, propellant])
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(35.0 * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	if latched > 0 and fmod(_panic_t, 1.5) < dt:
		swarm.shake_off(slot, 1)


## No rounds left to fire: the rifles' magazines and the spares on the hip racks, the pylon guns' (the same sum as
## the "out of ammo" call in _shoot).
## Nothing left it can fire: only the rounds on a gun it can still use count (a rifle on a living arm, not the shield's;
## a pintle still on), and a rifle's spare mags only with that rifle (the Developer 2026-10-30, Shiden-1 with his gun
## arm torn off and his pintle running down: "once he runs out of ammo hed be stuck and he ought to withdraw" - the
## lost arm's 390 rounds and two mags kept him "armed" for good, so he never pulled out).
func dry() -> bool:
	for i in 2:
		if i != shield_arm and float(parts["l_arm" if i == 0 else "r_arm"]) > 0.0 and int(ammo["rifle"][i]) + int(spare_mags[i]) > 0:
			return false
		if int(ammo["cannon"][i]) > 0 and float(parts["l_pintle" if i == 0 else "r_pintle"]) > 0.0:
			return false
	return true


func _dry_think(leader) -> void:
	var is_dry := pic.dry  # (THE WING'S PICTURE, built this think: the same dry(), ceiling and tank as before)
	if _dry_out and (panic != "retreat" or rearming or not is_dry or leader.noe or not alive):
		if panic == "retreat":
			panic = ""
			_decide_t = 0.0
		_dry_out = false
		LogBatch.out("DRY %s: the withdrawal's over (%s)" % [callsign, "off to rearm" if rearming else ("rounds again" if not is_dry else ("the flight's moving" if leader.noe else "-"))])
	var blade: bool = melee != null and (melee.blade == "sword" or melee.blade == "dual") and _free_hand()
	var up := false
	# THE DECISION STEP's supply choice (WingDecide.supply: the same rule as before, scored from the picture)
	var able: bool = alive and phase == "mech" and not scripted and not story_tough and not hostile and not downed and not pinned and not jump_lost and not leader.noe
	var choice: String = WingDecide.supply(pic, false, false, blade, able)[0]
	if is_dry and able:
		var room := pic.room
		if choice == "hold":
			up = true
		elif choice == "withdraw":
			_say("ammo_%s" % callsign, 60.0)
			start_panic("retreat")
			_dry_out = panic == "retreat"
			if _dry_out:
				LogBatch.out("DRY %s: out of rounds, no sky to hold in (ceiling %.0f m over the ground, tank %.0f%%): withdrawing on the deck" % [callsign, minf(room, 9999.0), propellant])
	if up and not dry_up:
		_say("ammo_%s" % callsign, 60.0)
		LogBatch.out("DRY %s: out of rounds: up over their reach, %.0f m (sky %s, tank %.0f%%)" % [callsign, DRY_H,
			"open" if _ceiling >= 1.0e6 else "%.0f m" % (_ceiling - Terrain.surface(pos.x, pos.z)), propellant])
	elif dry_up and not up:
		LogBatch.out("DRY %s: down from the dry hold (%s)" % [callsign, "rounds again" if not is_dry else ("off to rearm" if rearming else "the sky / the tank / the flight")])
	dry_up = up


## THE RESCUE (docs/wing_ai.md; WingDecide.rescue_score / claim). Once a think: the nearest mate in trouble in the
## picture (pic.mate_help_obj: down, pinned, swamped, or sat in a landed pod), scored against its own state and how
## hopeless it is; the best of the flight goes in (rescue), the rest cover (their guns on what's at the mate). Going in
## waits for the radio: the downed pilot's own call and the wing's "X's down!" (RESCUE_BEAT, then its place in the
## order, ORDER PACE), and a green pilot's hesitation; the covering fire is a reaction, at once. Called off under
## WingDecide.ABORT. Logs: RESCUE lines.
func _rescue_think() -> void:
	if PodCarry.carrying(self):
		rescue_role = "carry"
		return
	if rescue_role == "carry":
		rescue_role = ""
	var m: Object = pic.mate_help_obj
	var able: bool = WingDecide.rescue_on() and not scripted and not hostile and puppet == null and panic == "" and not going_home \
			and not rearming and phase == "mech" and _thrust() > 0.0
	if m == null or not is_instance_valid(m) or not able or pic.mate_help_d > 1500.0:
		if rescue_role == "rescue" and _resc_for != null and is_instance_valid(_resc_for) and pic.mate_help_obj != _resc_for:
			var ok: bool = _resc_for.alive and String(_resc_for.get("phase")) in ["mech", "pod", "foot"]
			WingDecide.stat(pilot_class, "cleared" if ok else "lost")  # (the one it went in for: out of trouble, or gone)
			LogBatch.out("RESCUE %.1f %s (%s): %s %s" % [_t, callsign, pilot_class, String(_resc_for.get("callsign")) if _resc_for.get("callsign") != null else "the player",
				"is out of trouble" if ok else "is gone"])
		_rescue_end()
		return
	var pod := pic.mate_help_kind == "pod"
	if m != _resc_for:
		if rescue_role == "rescue":
			_rescue_end()
		_resc_for = m
		_resc_since = _t
		_resc_read = WingDecide.misread(_dza_skill())
		_resc_hes = WingDecide.hesitate(_dza_skill())
		_resc_hes_noted = false
	if pod and _carry_hand() < 0:
		_rescue_end()
		return
	var partner := 0
	if m == Game.player:
		partner = Romance.level_of(String(PilotGen.member_for_slot(slot).get("id", "")))
	var sc := WingDecide.rescue_score(pic, WingDecide.risk_at(m.pos, RESCUE_RISK_R), pic.mate_help_d, _resc_read, partner, pod)
	resc_score = float(sc[0])
	var since := _t - _resc_since
	var cs: String = String(m.get("callsign")) if m.get("callsign") != null else "player"
	if rescue_role == "rescue":
		if resc_score < WingDecide.ABORT:
			WingDecide.stat(pilot_class, "abort")
			LogBatch.out("RESCUE %.1f %s (%s) calls it off for %s: %.0f (%s)" % [_t, callsign, pilot_class, cs, resc_score, sc[1]])
			_say_if("rescue_abort_%s" % callsign)
			WingDecide.release(m, self)
			rescue_role = "cover"
		elif not WingDecide.claim(m, self, resc_score):
			rescue_role = "cover"  # (another of the flight has it, with a better read: this one covers)
			LogBatch.out("RESCUE %.1f %s (%s) leaves %s to %s and covers" % [_t, callsign, pilot_class, cs, String(WingDecide.rescuer_of(m).callsign) if WingDecide.rescuer_of(m) is Wingman else "?"])
		return
	var ready := since >= RESCUE_BEAT + order_stagger()
	if resc_score >= WingDecide.COMMIT and ready and since < RESCUE_BEAT + order_stagger() + _resc_hes:
		if not _resc_hes_noted:
			_resc_hes_noted = true
			WingDecide.stat(pilot_class, "hesitate")
	elif resc_score >= WingDecide.COMMIT and ready and WingDecide.claim(m, self, resc_score):
		rescue_role = "rescue"
		rescue_t = m
		WingDecide.stat(pilot_class, "commit")
		LogBatch.out("RESCUE %.1f %s (%s) goes in for %s (%s): %.0f (%s)" % [_t, callsign, pilot_class, cs, pic.mate_help_kind, resc_score, sc[1]])
		_say_if("rescue_%s" % callsign)
		return
	rescue_t = m
	if rescue_role != "cover" and resc_score > WingDecide.ABORT and pic.mate_help_d < 900.0:
		rescue_role = "cover"
		if WingDecide.rescuer_of(m) != null:
			_say_if("cover_%s" % callsign)
	elif rescue_role == "cover" and (resc_score <= WingDecide.ABORT - 10.0 or pic.mate_help_d >= 900.0):
		rescue_role = ""


func _rescue_end() -> void:
	if rescue_role == "rescue" and _resc_for != null:
		WingDecide.release(_resc_for, self)
	rescue_role = ""
	rescue_t = null
	_resc_for = null


## The hand it'd carry a pod in: an empty one if it has one; else the left unless that's the shield's or gone; -1 none.
func _carry_hand() -> int:
	var first := -1
	for i in [0, 1]:
		if i != shield_arm and float(parts["l_arm" if i == 0 else "r_arm"]) > 0.0:
			if model.holster_arm[i] and (model.hand_sword & (1 << i)) == 0:
				return i
			if first < 0:
				first = i
	return first


## Both hands holding guns: the carrying hand has to let its gun go (PodCarry.grab). One gun: it goes on the hip, and comes back.
func two_guns() -> bool:
	for i in [0, 1]:
		if i == shield_arm or float(parts["l_arm" if i == 0 else "r_arm"]) <= 0.0 or model.holster_arm[i] or (model.hand_sword & (1 << i)) != 0:
			return false
	return true


func lose_hand_gun(i: int) -> void:
	gun_lost[i] = true
	LogBatch.out("PODCARRY %s drops its %s gun to free the hand: %d rounds gone with it, its %d spare mags to the other hand" % [callsign, "left" if i == 0 else "right", int(ammo["rifle"][i]), int(spare_mags[i])])
	ammo["rifle"][i] = 0
	_pool_hip_mags()  # (its hip's spares to the gun still carried)
	spare_mags[i] = 0
	he[i] = 0
	_reload[i] = 0.0


## Going in (jump mode): to a downed mate's side, fighting from over it, peeling the clingers off it; to a pod, a low
## swoop to it and the grab (PodCarry.grab), then home with it.
func _move_rescue(dt: float) -> void:
	var m: Object = rescue_t
	var mp: Vector3 = m.pos
	var pod: bool = String(m.get("phase")) != "mech"  # (an AI pilot's, or the player's own: PodCarry.grabbable)
	var to := Vector3(mp.x - pos.x, 0.0, mp.z - pos.z)
	var d := to.length()
	var spot := mp
	if not pod:
		var away := Vector3(pos.x - mp.x, 0.0, pos.z - mp.z)
		spot = mp + (away.normalized() if away.length() > 1.0 else Vector3(-sin(yaw), 0.0, -cos(yaw))) * RESCUE_STAND
	var ts := Vector3(spot.x - pos.x, 0.0, spot.z - pos.z)
	var top := 110.0 * _legs()
	if pod and d < 120.0:
		top = minf(top, maxf(d * 0.4, PodCarry.GRAB_V * 0.6))  # (the swoop: slow enough to close a hand on it)
	var want := ts.limit_length(1.0) * minf(ts.length() * 1.3, top)
	if _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)  # (a charge's line still comes first)
	var dv := (want - Vector3(vel.x, 0.0, vel.z)).limit_length(80.0 * dt * float(sk["fight_accel"]))
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	_face = to.normalized() if d > 1.0 else _face
	_resc_low = pod and d < 150.0
	if pod:
		var h := _carry_hand()
		if h >= 0 and PodCarry.can_grab(self, m, h) and PodCarry.grab(self, m, h):
			rescue_role = "carry"
			WingDecide.release(m, self)
			if String(m.get("phase")) == "pod":
				_say_if("podgrab_%s" % callsign)
		return
	# (the clingers on it: shot off one at a time, as the guard's peel, at its own pace)
	_resc_peel_t -= dt
	if d < 90.0 and int(m.get("latched")) > 0 and _resc_peel_t <= 0.0 and Game.swarm != null:
		_resc_peel_t = lerpf(RESCUE_PEEL.x, RESCUE_PEEL.y, _dza_skill())
		var aim: Vector3 = mp + Vector3(0, 6, 0)
		peel_shot(aim)
		if peel_bears(aim) and Game.swarm.shake_off(int(m.get("slot")), 1) > 0:
			Game.weapons.wingman_fire(pos + Vector3(0, 8, 0), aim, 0.0, slot)
			guard_peels += 1


## Carrying a pod: home in NOE at speed, the other hand and the pintles still firing (PodCarry sets it down there).
func _move_carry(dt: float) -> void:
	var h: Vector3 = PodCarry.home.get(get_instance_id(), _home_pt)
	var to := _street_way(h)
	var want := to.limit_length(1.0) * minf(to.length() * 0.8, FORMATION_TOP * 0.6)
	var dv := (want - Vector3(vel.x, 0.0, vel.z)).limit_length(45.0 * _thrust() * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## A radio call that may not be recorded (THE RESCUE's lines, docs/wing_ai.md 6): only if it exists, in Radio.EVENTS
## (Zero wing's takes; the generated pilots' through the pool's map), or for the other flight (slots 21+:
## OtherWing._on_call turns it into its pilot's pool category).
func _say_if(id: String) -> void:
	if Game.radio != null and (Game.radio.EVENTS.has(id) or slot >= OtherWing.SLOT0):
		_say(id, 8.0)


## A living arm that isn't the shield's: a hand that can still take the sword (Shiden-1, 2026-10-30: his gun arm torn
## off, the shield on the other, a blade on the pylon he had no hand for, he stayed in the fight dry for good).
func _free_hand() -> bool:
	for i in 2:
		if i != shield_arm and float(parts["l_arm" if i == 0 else "r_arm"]) > 0.0:
			return true
	return false


## The height its feet may fly to here: the laser ceiling less its margin, and under THE KILL DOCTRINE no lower than
## the laser floor (LaserNet.floor_feet: feet that low are never a target), not the floor less the margin: the strike
## over the herd above the Grappler-class's body, the grind off the ground. (dza_test_cap: the test's ceiling.)
func _laser_cap(ground: float) -> float:
	if not is_nan(dza_test_cap):
		return ground + dza_test_cap
	var cap := _ceiling - 4.0
	if doctrine != "" and _thrust() > 0.0:
		cap = maxf(cap, ground + Game.lasers.floor_at(pos.x, pos.z, LaserNet.body_top(model.stance)) - 0.5)
	return minf(cap, DriftCavern.roof_cap(pos, vel, LaserNet.body_top(model.stance)))  # (in the drift's cavern: under its roof)


# --- THE TALL BODY IN THE PATH (see DZA_SEE) ---

func _dza_skill() -> float:
	return clampf(float(sk.get("hd", 0.7)), 0.0, 1.0)


static func _dza_pos(c: Dictionary, b: Dictionary) -> Vector3:
	if Swarm.bdet(c) or b.is_empty():
		return Swarm.bpos(c)
	return (b["pos"] as Vector3) + Swarm.boff(c)


## Its flat velocity: a Destroyer-class out of the mass (or a Grappler-class) by its heading and speed, one in the mass its formation's.
static func _dza_vel(c: Dictionary, b: Dictionary) -> Vector3:
	if b.is_empty() or Swarm.bdet_or(c, true):
		var cy := float(Swarm.byaw_or(c, 0.0))
		return Vector3(-sin(cy), 0.0, -cos(cy)) * float(Swarm.bv_or(c, 0.0))
	var bv: Vector3 = b.get("vel", Vector3.ZERO)
	return Vector3(bv.x, 0.0, bv.z)


## WHERE IT WILL BE (2026-11-14, LASERJAGD's kill_in): the RAMs were Destroyer-class charging across its line (up to 56 m/s),
## read where they stood. Its place `w` moved on by its sideways speed till this machine (at `o`, `sp` m/s along `dir`) is
## level with it (2 s at most): the line it's on when we pass is what's read and steered round.
static func _dza_lead(c: Dictionary, b: Dictionary, w: Vector3, o: Vector3, dir: Vector3, sp: float) -> Vector3:
	var along := Vector3(w.x - o.x, 0.0, w.z - o.z).dot(dir)
	if along <= 0.0:
		return w
	var vb := _dza_vel(c, b)
	var vd := vb.dot(dir)
	return w + (vb - dir * vd) * minf(along / maxf(sp - vd, 20.0), 2.0)


## m/s it's coming at us along our line (a Destroyer-class charging down it; 0 for one going away or standing).
static func _dza_closing(c: Dictionary, dir: Vector3) -> float:
	var cy := float(Swarm.byaw_or(c, 0.0))
	return maxf(float(Swarm.bv_or(c, 0.0)) * -Vector3(-sin(cy), 0.0, -cos(cy)).dot(dir), 0.0)


func _dza_end() -> void:
	if _dza_mode == "over" and _dza_panic > 0.0 and alive:
		# (THE PANIC HOP: past it, a green pilot doesn't drop straight back under the line; she hangs up there a breath)
		_dza_hang_t = randf_range(DZA_HANG.x, DZA_HANG.y) * _dza_panic
		_dza_hang_y = _dza_top + DZA_HOP_CLEAR + DZA_OVERSHOOT * _dza_panic
	_dza_panic = 0.0
	_dza_c = {}
	_dza_b = {}
	_dza_mode = ""


## The nearest Destroyer- or Grappler-class in its line (flat `dir`) within `ahead` m whose back is over `feet` - 4:
## [creature, its formation ({} once out of the mass), m ahead, flat offset from its line to the body, its back's
## world height, the m off its line it takes to pass clear, the m its tail reaches back]; [] none.
func _dza_scan(swarm: Swarm, dir: Vector3, ahead: float, feet: float, skip := {}, from := Vector3.INF, wide := 0.0) -> Array:
	_dza_o = from if from.is_finite() else pos  # (from: a line other than its own, THE OPEN LANE's look down the jinked line)
	_dza_wide = wide
	var best := []
	var bd := ahead
	if _dza_dbox == Vector3.ZERO:
		for bx in Swarm.D_BOXES:  # (its solid boxes, Swarm._d_push's: half-width, half-length, the top of its leaves)
			var lo: Vector3 = bx[0]
			var hi: Vector3 = bx[1]
			_dza_dbox = Vector3(maxf(_dza_dbox.x, maxf(absf(lo.x), absf(hi.x))), maxf(_dza_dbox.y, hi.y), maxf(_dza_dbox.z, maxf(absf(lo.z), absf(hi.z))))
	var dh := _dza_dbox.y
	var dr := _dza_dbox.x
	var dl := _dza_dbox.z
	for c: Dictionary in swarm._dact:  # (the ones out of the mass, wherever they've gone from their formation)
		if is_same(c, skip):
			continue
		var cand := _dza_cand(c, {}, Swarm.bpos(c), dir, bd, feet, dh, dr, dl)
		if not cand.is_empty():
			best = cand
			bd = float(cand[2])
	for b: Dictionary in swarm.blobs:  # (the ones still in a formation's mass: its place + its offset)
		if b.get("asleep", false) or not b.has("dest"):
			continue
		var bp: Vector3 = b["pos"]
		if Vector2(_dza_o.x - bp.x, _dza_o.z - bp.z).length() > ahead + float(b["er"]) + 30.0:
			continue
		for c: Dictionary in b["dest"]:
			if Swarm.bdet(c) or not Swarm.balive(c) or Swarm.bkind(c) != "destroyer" or is_same(c, skip):
				continue
			var cand := _dza_cand(c, b, bp + Swarm.boff(c), dir, bd, feet, dh, dr, dl)
			if not cand.is_empty():
				best = cand
				bd = float(cand[2])
	var gr := float(Swarm.KINDS["grappler"]["r"])
	var side := Vector3(-dir.z, 0.0, dir.x) * G_LANE
	var seen := {}
	var t := 0.0
	while t <= bd + 16.0:
		var centre := _dza_o + dir * t
		for k: int in 3:
			var q := centre + side * float(k - 1)
			var key := Vector2i(floori(q.x / 32.0), floori(q.z / 32.0))
			var cell = swarm._grid.get(key)
			if cell == null or seen.has(key):
				continue
			seen[key] = true
			for c: Dictionary in cell:
				if String(Swarm.bkind(c)) != "grappler" or not Swarm.balive(c) or Swarm.blatched(c) or is_same(c, skip):
					continue
				var cand := _dza_cand(c, {}, Swarm.bpos(c), dir, bd, feet, Swarm.G_CROWN_Y, gr)
				if not cand.is_empty():
					best = cand
					bd = float(cand[2])
		t += 16.0
	return best


## A dash along `dir` (flat, unit) for `reach` m with no Destroyer- or Grappler-class's body in it? A pilot of NERVE's classes
## looks before they go (an ACE dashing about at 240 km/h flew into the Destroyer-class's backs: knocked flat, swarmed, trampled);
## the others don't, as ever. `skip`: the one it's dodging.
func _dash_clear(dir: Vector3, reach: float, skip := {}, sp := PilotMech.DASH_V) -> bool:
	if _skill_off or not NERVE.has(pilot_class) or Game.swarm == null:
		return true
	if TunnelSwarm.live != null:  # (the Hive's own tall ones)
		for c in TunnelSwarm.bodies(pos, reach + 15.0):
			if (c["kind"] != "destroyer" and c["kind"] != "grappler") or c["tun"] == skip.get("tun", -1):
				continue
			var to := Vector3((c["pos"] as Vector3).x - pos.x, 0.0, (c["pos"] as Vector3).z - pos.z)
			var k: Dictionary = Swarm.KINDS[c["kind"]]
			var al := to.dot(dir)
			if al > 0.0 and al < reach + float(k["r"]) and (to - dir * al).length() < float(k["r"]) + DZA_MARGIN and absf((c["pos"] as Vector3).y - pos.y) < float(k["h"]) + 4.0:
				return false
	var sp0 := _dza_sp
	_dza_sp = sp
	var hit := _dza_scan(Game.swarm, dir, reach, pos.y, skip)
	_dza_sp = sp0
	return hit.is_empty()


const _DZA_MISS := []


## (r: its radius; a Destroyer-class (hl: its half-length, r its half-width) by its heading: its long body across the line
## takes more to go round, and its tail is behind it)
func _dza_cand(c: Dictionary, b: Dictionary, w0: Vector3, dir: Vector3, bd: float, feet: float, h: float, r: float, hl := 0.0) -> Array:
	var w := _dza_lead(c, b, w0, _dza_o, dir, _dza_sp)
	var d := Vector3(w.x - _dza_o.x, 0.0, w.z - _dza_o.z)
	var along := d.dot(dir)
	if along <= 0.0 or along >= bd:
		return _DZA_MISS
	var across := r
	var behind := r
	if hl > 0.0:
		var cy := float(Swarm.byaw_or(c, 0.0))
		var f := Vector3(-sin(cy), 0.0, -cos(cy))
		var perp := Vector3(-dir.z, 0.0, dir.x)
		var side := absf(f.dot(perp))
		var front := absf(f.dot(dir))
		across = side * hl + front * r
		behind = front * hl + side * r
	var lat := d - dir * along
	var clear := across + DZA_MARGIN
	if lat.length() >= clear + _dza_wide:
		return _DZA_MISS
	var top := maxf(w.y, Terrain.height(w.x, w.z)) + h
	if feet > top + 4.0:  # (a little over its back too: the NOE height rides the ground ahead, it may come down onto it)
		return _DZA_MISS
	return [c, b, along, lat, top, clear, behind]


## Each think, in NOE formation flight: read the tall body in its line (late or early by skill), pick the answer.
func _dza_think(swarm: Swarm, hv: Vector3) -> void:
	var sp := hv.length()
	if _dza_old or (not noe and (_lim_off or _hd_k >= 0)) or scripted or panic != "" or haf or jump_lost or flamed_out or sp < 30.0 or _thrust() <= 0.0 \
			or (melee != null and melee.engaged) or story_alt >= 0.0:
		_dza_end()
		return
	var dir := hv / sp
	_dza_sp = sp
	var hd := _dza_skill()
	var nxt := []
	var prev_on := false  # (reading the next body while still beside the last one)
	var prev_w := Vector3.ZERO
	if not _dza_c.is_empty():
		var w0 := _dza_lead(_dza_c, _dza_b, _dza_pos(_dza_c, _dza_b), pos, dir, sp)
		var d0 := Vector3(w0.x - pos.x, 0.0, w0.z - pos.z)
		var along0 := d0.dot(dir)
		if not Swarm.balive(_dza_c) or along0 < -(_dza_behind + DZA_MARGIN) or (d0 - dir * along0).length() > _dza_clear * 2.5:
			if _dza_log:
				LogBatch.out("DZA %.1f %s done: %s (%.0f m ahead, %.0f m off its line)" % [_t, callsign, "dead" if not Swarm.balive(_dza_c) else "past it",
					along0, (d0 - dir * along0).length()])
			_dza_end()  # (past it, its tail too, or it's gone: back into the slot)
		else:
			var out0 := Vector3(pos.x - w0.x, 0.0, pos.z - w0.z).dot(_dza_side)
			if _dza_mode == "jink" and hd >= 0.3:
				# (a skilled pilot's second look: still short of clear with the ram otherwise certain: the last resort)
				var need0 := maxf(_dza_clear - out0, 0.0)
				var tti0 := along0 / (sp + _dza_closing(_dza_c, dir))
				if need0 > 0.5 and tti0 < DZA_LAST_TTI and _dza_t_need(need0, Vector3(vel.x, 0.0, vel.z).dot(_dza_side)) > tti0:
					_dza_set("over", "the jink won't make it", tti0)
			elif _dza_mode == "hop" and _laser_cap(Terrain.decked(pos, Terrain.surface(pos.x, pos.z))) < _dza_top + DZA_HOP_CLEAR:
				_dza_set("jink", "the room over it closed", along0 / (sp + _dza_closing(_dza_c, dir)))  # (a ceiling came down over its back: round it instead)
			# THE NEXT ONE BEHIND IT (2026-11-14, the RAMs on LASERJAGD's kill_in): in a Destroyer-class group the next body
			# was read only once this one's tail was past, too close by then to go round. Once out of this one's line, or
			# past its middle, the eyes go on to the next (the same read: its look-ahead, a green pilot's late notice).
			# Going over a small one, a bigger one behind it is read too (a Destroyer-class past a Grappler-class).
			var over_only := _dza_mode == "over" and out0 < _dza_clear - 1.0 and along0 > 0.0
			if _dza_mode == "hop" or (out0 < _dza_clear - 1.0 and along0 > 0.0 and not over_only):
				return
			nxt = _dza_scan(swarm, dir, (sp + DZA_COME) * lerpf(DZA_SEE.x, DZA_SEE.y, hd) + 20.0, pos.y, _dza_c, Vector3.INF, sp * DZA_WIDE)
			if nxt.is_empty() or (over_only and float(nxt[4]) <= _dza_top + 1.0):
				return
			if along0 > 0.0 and (nxt[3] as Vector3).length() >= float(nxt[5]):
				return  # (the next one only beside its line: this one, still alongside, keeps its hold)
			prev_w = w0
			prev_on = true
	var s := nxt if prev_on else _dza_scan(swarm, dir, (sp + DZA_COME) * lerpf(DZA_SEE.x, DZA_SEE.y, hd) + 20.0, pos.y, {}, Vector3.INF, sp * DZA_WIDE)
	if s.is_empty():
		return
	var c: Dictionary = s[0]
	var id := int(c["id"])
	if not _dza_seen.has(id):
		if randf() >= lerpf(DZA_NOTICE.x, DZA_NOTICE.y, hd):
			return  # (not read yet: a green pilot's eyes are elsewhere)
		if _dza_seen.size() > 48:
			_dza_seen.clear()
		_dza_seen[id] = true
	_dza_c = c
	_dza_b = s[1]
	_dza_top = float(s[4])
	_dza_clear = float(s[5])
	_dza_behind = float(s[6])
	_dza_k = lerpf(DZA_CLEAN.x, DZA_CLEAN.y, hd)
	var lat: Vector3 = s[3]
	var tti := float(s[2]) / (sp + _dza_closing(c, dir))
	var off := -lat  # (from its line out to this machine)
	var perp := Vector3(-dir.z, 0.0, dir.x)
	if off.length() > 1.0:
		_dza_side = (perp * signf(off.dot(perp))).normalized()
	else:
		_dza_side = perp * (1.0 if slot_offset.x >= 0.0 else -1.0)  # (dead on its line: out to its own side of the formation)
	# (the other way round only when it has to move at all, and the longer way still makes it in time)
	# Only a noticed obstacle needs a ceiling and terrain query.
	var cap := _laser_cap(Terrain.decked(pos, Terrain.surface(pos.x, pos.z)))
	var flip_ok := off.dot(_dza_side) < _dza_clear and _dza_t_need(_dza_clear + off.dot(_dza_side), -Vector3(vel.x, 0.0, vel.z).dot(_dza_side)) < tti * 0.9
	if flip_ok and prev_on and Vector3(prev_w.x - pos.x, 0.0, prev_w.z - pos.z).dot(_dza_side) > 0.0 and Vector3(prev_w.x - pos.x, 0.0, prev_w.z - pos.z).dot(dir) > 0.0:
		_dza_side = -_dza_side  # (never back across the one still beside it: out the other way, the longer way round)
	elif flip_ok and cap < _dza_top + DZA_HOP_CLEAR and randf() < lerpf(DZA_LOOK.x, DZA_LOOK.y, hd):
		# THE OPEN LANE (2026-11-14, LASERJAGD's kill_in): in a pack, a jink out into the next body is no way round. Look down
		# the line it would fly past this one; blocked, and the other side's open, go that way (a green pilot may not look).
		var see := float(s[2]) + 80.0
		var here := _dza_scan(swarm, dir, see, pos.y, c, pos + _dza_side * (maxf(_dza_clear - off.dot(_dza_side), 0.0) + 1.0))
		if not here.is_empty() and _dza_scan(swarm, dir, see, pos.y, c, pos - _dza_side * (maxf(_dza_clear + off.dot(_dza_side), 0.0) + 1.0)).is_empty():
			_dza_side = -_dza_side
	var need := maxf(_dza_clear - off.dot(_dza_side), 0.0)
	var t_need := _dza_t_need(need, Vector3(vel.x, 0.0, vel.z).dot(_dza_side))
	var misjudge := randf() < DZA_MISJUDGE * (1.0 - hd) * (1.0 - hd)
	if cap >= _dza_top + DZA_HOP_CLEAR:
		_dza_set("hop", "room over its back", tti)
	elif need <= 0.0:
		_dza_set("jink", "beside its line: held off it", tti)  # (BESIDE THE LINE: no panic over one it's already clear of)
	elif misjudge and randf() < lerpf(DZA_PANIC_SHARE.x, DZA_PANIC_SHARE.y, hd):
		_dza_panic = 1.0 - hd
		_dza_set("over", "a panic hop", tti)
	elif t_need < tti * 0.9:
		if misjudge:
			_dza_clear *= randf_range(0.5, 0.8)  # (too small a jink: it may clip it yet)
		_dza_set("jink", "round it under the cap", tti)
	elif hd < 0.3:
		if randf() < DZA_LATE_HOP:
			_dza_panic = 1.0 - hd
			_dza_set("over", "read late: a panic hop", tti)
		else:
			_dza_set("jink", "read late", tti)  # (a rookie's late read: a panic hop or a jink that may not make it)
	elif tti < DZA_LAST_TTI:
		_dza_set("over", "no time to go round", tti)
	else:
		_dza_set("jink", "round it, the last resort if it won't make it", tti)


## ROUND THEM IN THE AIR: which way to bend, if it's about to meet a Destroyer-class's body (ROUND_HD's notes).
func _round_read(swarm: Swarm) -> void:
	_round_side = Vector3.ZERO
	var hd := _dza_skill()
	if _round_off or noe or scripted or downed or phase != "mech" or hd < ROUND_HD or _thrust() <= 0.0 or brace_id >= 0 \
			or (agl < 1.0 and _hd_k < 0 and _dz_dash <= 0.0 and vel.y < 4.0):
		return
	var v := Vector3(vel.x, 0.0, vel.z)
	if _hd_k >= 0 and _hd_ph <= HardDash.PHASE_BURN:
		v = _hd_dir * HardDash.V[0]
	elif _dz_dash > 0.0:
		v = _dz_dir * PilotMech.DASH_V
	var near := _round_near(swarm)
	if near.is_empty():
		return
	var s := _round_gap(near, v)
	if s[0] >= ROUND_GAP or randf() >= lerpf(DZA_NOTICE.x, DZA_NOTICE.y, hd):
		return
	var rv: Vector3 = s[1]
	var p := Vector3(-rv.z, 0.0, rv.x).normalized() if rv.length() > 1.0 else Vector3(1, 0, 0)
	var turn := 30.0 * lerpf(DZA_CLEAN.x, DZA_CLEAN.y, hd)
	var a := float(_round_gap(near, v + p * turn)[0])
	var b := float(_round_gap(near, v - p * turn)[0])
	if maxf(a, b) <= float(s[0]) + 0.5:
		return  # (no better either way)
	_round_side = p if a > b else -p
	if _dza_log or _dz_log:
		LogBatch.out("WINGROUND %.1f %s (%s) %.0f m clear -> %.0f, %.0f m/s agl %.0f vy %.0f" % [_t, callsign, pilot_class, float(s[0]), maxf(a, b), v.length(), agl, vel.y])


func _round_near(swarm: Swarm) -> Array:
	var near: Array = []
	for c: Dictionary in swarm._dact:
		var bp: Vector3 = Swarm.bpos(c)
		if Swarm.balive(c) and Vector2(bp.x - pos.x, bp.z - pos.z).length_squared() < 230.0 * 230.0:
			near.append(c)
	return near


## Up over a Destroyer-class: the top of the highest back that is, or in BACK_T s will be, under it (_back_y; -INF none).
func _back_read(swarm: Swarm) -> void:
	_back_y = -INF
	if _back_off_f or noe or scripted or downed or phase != "mech" or agl < 8.0 or _dza_skill() < ROUND_HD or (melee != null and melee.engaged):
		return
	if _dza_dbox == Vector3.ZERO:
		_dza_scan(swarm, Vector3(1, 0, 0), 1.0, pos.y)
	for c: Dictionary in swarm._dact:
		var bp: Vector3 = Swarm.bpos(c)
		var r := Vector3(bp.x - pos.x, 0.0, bp.z - pos.z)
		if not Swarm.balive(c) or r.length_squared() > 160.0 * 160.0 or pos.y < bp.y + _dza_dbox.y - 2.0:
			continue
		var cy := float(Swarm.byaw_or(c, 0.0))
		var f := Vector3(-sin(cy), 0.0, -cos(cy))
		var rv := f * float(Swarm.bv_or(c, 0.0)) - Vector3(vel.x, 0.0, vel.z)
		var vv := rv.length_squared()
		var m := r + rv * (clampf(-r.dot(rv) / vv, 0.0, BACK_T) if vv > 1.0 else 0.0)
		if absf(m.x * f.z - m.z * f.x) < _dza_dbox.x + 5.0 and absf(m.dot(f)) < _dza_dbox.z + 5.0:
			_back_y = maxf(_back_y, bp.y + _dza_dbox.y)


## A hard dash off a Laser-class's line, to `side` or the other way: the one that meets no Destroyer-class.
func _round_open(swarm: Swarm, side: Vector3, plus: Vector3) -> Vector3:
	if _round_off or _dza_skill() < ROUND_HD:
		return side
	var near := _round_near(swarm)
	if near.is_empty():
		return side
	var a := float(_round_gap(near, (side + plus).normalized() * HardDash.V[0])[0])
	return side if a >= ROUND_GAP or a >= float(_round_gap(near, (plus - side).normalized() * HardDash.V[0])[0]) else -side


## Going at `v` (flat), how close it comes to the nearest of them within ROUND_T at its height by then: [m clear of the body, that
## one's velocity against its own].
func _round_gap(near: Array, v: Vector3) -> Array:
	if _dza_dbox == Vector3.ZERO:
		_dza_scan(Game.swarm, Vector3(1, 0, 0), 1.0, pos.y)  # (its box, measured there)
	var gap := 99.0
	var way := Vector3.ZERO
	for c: Dictionary in near:
		var cy := float(Swarm.byaw_or(c, 0.0))
		var f := Vector3(-sin(cy), 0.0, -cos(cy))
		var rv := f * float(Swarm.bv_or(c, 0.0)) - v
		var bp: Vector3 = Swarm.bpos(c)
		var r := Vector3(bp.x - pos.x, 0.0, bp.z - pos.z)
		var vv := rv.length_squared()
		if vv < 1.0 or r.dot(rv) >= 0.0:
			continue  # (going apart)
		var tc := minf(-r.dot(rv) / vv, ROUND_T)
		if maxf(pos.y + vel.y * tc, pos.y - agl) > bp.y + _dza_dbox.y + 3.0:
			continue  # (over it by then)
		var m := r + rv * tc
		var g := Vector2(maxf(absf(m.x * f.z - m.z * f.x) - _dza_dbox.x, 0.0), maxf(absf(m.dot(f)) - _dza_dbox.z, 0.0)).length()
		if g < gap:
			gap = g
			way = rv
	return [gap, way]


## Each tick: the bend, on the units (a dash's own way turned, else its speed).
func _round_tick(dt: float) -> void:
	if _round_side == Vector3.ZERO:
		return
	if downed or phase != "mech" or brace_id >= 0:
		_round_side = Vector3.ZERO
		return
	var push := _round_side * ROUND_ACC * lerpf(DZA_CLEAN.x, DZA_CLEAN.y, _dza_skill()) * _thrust() * dt
	if _hd_k >= 0:
		_hd_dir = (_hd_dir * HardDash.V[0] + push).normalized()
	elif _dz_dash > 0.0:
		_dz_dir = (_dz_dir * PilotMech.DASH_V + push).normalized()
	elif agl > 0.5:
		vel.x += push.x
		vel.z += push.z


## Seconds to get `need` m out along the jink's way, already moving out at `v0` m/s, at this pilot's push.
func _dza_t_need(need: float, v0: float) -> float:
	var a := DZA_ACC * _dza_k
	return (-v0 + sqrt(maxf(v0 * v0 + 2.0 * a * need, 0.0))) / a


func _dza_set(mode: String, why: String, tti: float) -> void:
	_dza_mode = mode
	_dza_count(mode)
	if _dza_log:
		LogBatch.out("DZA %.1f %s (%s, hd %.2f) %s %s: %s, %.2f s out, %.0f m off its line to clear %.0f, back at %.1f m" % [_t, callsign,
			pilot_class, _dza_skill(), mode.to_upper(), String(Swarm.bkind_or(_dza_c, "?")), why, tti, Vector3(pos.x - _dza_pos(_dza_c, _dza_b).x, 0.0,
			pos.z - _dza_pos(_dza_c, _dza_b).z).dot(_dza_side), _dza_clear, _dza_top - Terrain.height(pos.x, pos.z)])


## The jink's push (in _move_formation, after the slot's own pull): out along its way at DZA_ACC x skill until clear of
## its line, the slot's pull back toward the line held off till it's past; a turn at speed, never a brake.
func _dza_steer(acc: Vector3) -> Vector3:
	if (_dza_mode != "jink" and _dza_mode != "over") or _dza_c.is_empty():  # (the last resort pulls up AND out: 2026-11-14)
		return acc
	var hv := Vector3(vel.x, 0.0, vel.z)
	var w := _dza_pos(_dza_c, _dza_b)
	if hv.length() > 1.0:
		w = _dza_lead(_dza_c, _dza_b, w, pos, hv.normalized(), hv.length())  # (WHERE IT WILL BE)
	acc -= _dza_side * acc.dot(_dza_side)  # (the slot's own pull across its line held off till it's past)
	var a := DZA_ACC * _dza_k * _thrust()
	var out := Vector3(pos.x - w.x, 0.0, pos.z - w.z).dot(_dza_side)
	var v_want := clampf((_dza_clear + 1.0 - out) * 3.0, 0.0, a * 0.6)  # (out to its clear line and held there, no overshoot)
	var v_lat := Vector3(vel.x, 0.0, vel.z).dot(_dza_side)
	return acc + _dza_side * clampf((v_want - v_lat) * 6.0, -a, a)


## Every think: is it quiet round here? No awake BETA within CALM_R of this pilot or One, no
## formation's edge that close, and none rolling in to be that close within CALM_ETA seconds.
## Also notes which way the nearest formation lies (to face it while standing).
func _check_calm(_leader, swarm: Swarm) -> void:
	var calm: bool = latched == 0 and _near_me >= CALM_R and _near_lead >= CALM_R  # (_scan: the same walk of the live BETA)
	var best := 4000.0
	_threat_yaw = INF
	for b in swarm.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var d := Vector2(pos.x - bp.x, pos.z - bp.z)
		var e := Vector2(d.x / float(b["rx"]), d.y / float(b["rz"])).length()
		var edge := (e - 1.0) * minf(float(b["rx"]), float(b["rz"]))
		if edge < best:
			best = edge
			_threat_yaw = atan2(d.x, d.y)  # (yaw that faces from us toward it, along -d)
		if not calm:
			continue
		if edge < CALM_R:
			calm = false
			continue
		var bv: Vector3 = b.get("vel", Vector3.ZERO)
		var closing := Vector2(bv.x, bv.z).dot(d.normalized()) if d.length() > 1.0 else 0.0
		if closing > 0.5 and (edge - CALM_R) / closing < CALM_ETA:
			calm = false
	if calm and TunnelSwarm.live != null and TunnelSwarm.live.contact(pos, 320.0):
		calm = false
	_calm = calm


## Standing easy in a slot: stay put while it's within the deadband, walk back (at most `top`
## m/s) when it's more than SLOT_OUT off, stop again inside SLOT_IN.
func _hold_slot(dt: float, spot: Vector3, top: float, accel: float) -> void:
	var to := spot - pos
	to.y = 0.0
	var d := to.length()  # (how far off its slot: the slot itself, whichever way the streets take it there)
	if CityNav.on() and d > SLOT_IN:
		var way := CityNav.route(slot, pos, spot) - pos  # (THE CITY'S ROUTES: the way there, by the streets)
		way.y = 0.0
		if way.length() > 0.5:
			to = way.normalized() * d
	var drift := float(sk["drift"])
	if not _settle and d > SLOT_OUT + 2.0 * maxf(drift - 1.0, 0.0):
		_settle = true
	elif _settle and d < SLOT_IN:
		_settle = false
	var want := Vector3.ZERO
	if _settle:
		want = to / maxf(d, 0.001) * clampf(d * 0.6, 3.0, maxf(top, minf(d * 0.3, 5.0 * top)))  # (a long way off: it hurries)
	elif _shuffle_t > 0.0:
		_shuffle_t -= dt
		want = _shuffle_v
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(accel * dt)
	vel.x += dv.x
	vel.z += dv.z
	if want == Vector3.ZERO and Vector2(vel.x, vel.z).length() < 0.05:
		vel.x = 0.0
		vel.z = 0.0
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## Can it get out of the way at all? On its feet in the machine, in jump mode (NOE flight hops it:
## _vertical), and not in a story's own scripted moment, nor already in a hard dash (committed, as the player's).
func _dz_able() -> bool:
	return dz_on and phase == "mech" and not downed and not pinned and _rise_t <= 0.0 and not noe and not berserk \
		and story_alt < 0.0 and not story_park and _end_t < 0.0 and panic == "" and not jump_lost and not haf and _hd_k < 0


## The dash under way: flat out along _dz_dir (the steering's braking takes over after it).
## Returns true while it's dashing (the move is this).
func _dz_step(dt: float) -> bool:
	if _hd_k >= 0:
		return _hd_step(dt)
	if _dz_dash <= 0.0:
		return false
	_dz_dash -= dt
	vel.x = _dz_dir.x * PilotMech.DASH_V * _thrust()
	vel.z = _dz_dir.z * PilotMech.DASH_V * _thrust()
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


# --- THE HARD DASH (see _hd_k) ---

## Can it hard-dash now? emergency: a charge, a swarm, a laser (instant, whatever's being said); else it waits on
## an order being said and a scripted story pilot never does it of its own accord. sharp: a moment that can't wait
## (a charge on it, a laser charging on it) goes inside the AI's own pacing gap (HardDash.AI_GAP) too.
func _hd_ready(emergency: bool, sharp := false) -> bool:
	return _hd_k < 0 and (_hd_cd <= 0.0 or sharp) and _dz_dash <= 0.0 and _dz_able() and _thrust() > 0.05 and propellant > 0.5 \
		and (emergency or (go_delay <= 0.0 and not scripted and puppet == null))


## Every think (0.3 s): is this a moment for the hard dash? (_hd_k's notes: who goes when, and how badly.)
func _hd_think(swarm: Swarm, lasers: LaserNet) -> void:
	if not _fight or idle or brace_id >= 0 or not _hd_ready(true, true):
		return
	var hd := float(sk["hd"])
	var fuel_ok := propellant > HardDash.ai_reserve(hd)
	# Boxed in by a Tank-class swarm, or them on the hull: out the open side (and the whip of it throws them off). A
	# green pilot waits till it's worse (three on, not two). Inside the pacing gap it gives the last dash its chance.
	var boxed := _box_sides >= 3 and _near_n >= 8
	if (boxed or latched >= 2) and _hd_cd <= 0.0:
		_hd_tally("seen_breakout")
	var clung := latched >= (2 if hd >= 0.5 else 3)
	var footwork: bool = melee != null and melee.engaged and melee.g.on()  # (the ground sword style: its own feet, not a 400 km/h dash through them)
	if (boxed or clung) and not footwork and _hd_cd <= 0.0 and fuel_ok and randf() < HardDash.ai_chance(hd, 0.8):
		_start_hd(_hd_way_out(swarm), "breakout")
		return
	# A Laser-class charging on it (seen over the ceiling): off the line and down onto the deck, now.
	if _expose_t > 0.25 and not lasers.sites.is_empty():
		_hd_tally("seen_laser")
	if _expose_t > 0.25 and fuel_ok and not lasers.sites.is_empty() and randf() < HardDash.ai_chance(hd, 0.9):
		var best := Vector3.INF
		for sp: Vector3 in lasers.sites:
			if best == Vector3.INF or Vector2(sp.x - pos.x, sp.z - pos.z).length_squared() < Vector2(best.x - pos.x, best.z - pos.z).length_squared():
				best = sp
		var away := Vector3(pos.x - best.x, 0, pos.z - best.z).normalized()
		var side := Vector3(-away.z, 0, away.x) * (1.0 if randf() < 0.5 else -1.0)
		side = _round_open(swarm, side, away * 0.5)
		_start_hd((side + away * 0.5).normalized(), "laser")  # (across the line, a little away: out of its sight and under it)
		return
	if not _hd_ready(false):
		return
	# The blade's foe some way off on its feet: in on it, braking in reach (MeleeAI cuts as it arrives).
	if melee != null and melee.engaged and not footwork and melee.mode != "noe" and fuel_ok and not melee.foe.is_empty():
		var to := melee._foe_pos() - pos
		to.y = 0.0
		var d := to.length()
		if d > 70.0 and d < 230.0:
			_hd_tally("seen_lunge")
			if randf() < HardDash.ai_chance(hd, 0.5):
				_start_hd(to / d, "lunge", d - melee._range * 0.6)
				return
	# A green pilot, rattled (BETA close, stress up): now and then a dash anywhere, into them or not, fuel or not.
	var rattled := clampf(float(_near_n) / 10.0 + stress / BREAK_POINT, 0.0, 1.5)
	if _near_n >= 3 and propellant > HardDash.PROP and randf() < HardDash.ai_blunder(hd, rattled):
		var a := randf() * TAU
		_start_hd(Vector3(cos(a), 0, sin(a)), "blunder")


## (tests) hd_stats: this pilot's class, one more `what` (a reason it dashed, or "seen_<reason>": a think the moment was there).
func _hd_tally(what: String) -> void:
	var cls := pilot_class if pilot_class != "" else "VETERAN"
	if not hd_stats.has(cls):
		hd_stats[cls] = {}
	hd_stats[cls][what] = int(hd_stats[cls].get(what, 0)) + 1


## The open side out of a crowd: the quarter round it with the fewest BETA in reach (their middle's opposite if
## they're all round).
func _hd_way_out(swarm: Swarm) -> Vector3:
	var n := [0, 0, 0, 0]
	var mid := Vector3.ZERO
	var cnt := 0
	for c in _pg_near(swarm, pos, CROWD_R):
		var cp: Vector3 = Swarm.bpos(c)
		n[int(cp.x >= pos.x) + 2 * int(cp.z >= pos.z)] += 1
		mid += cp
		cnt += 1
	var best := 0
	for i in 4:
		if n[i] < n[best]:
			best = i
	var out := Vector3(1.0 if best & 1 else -1.0, 0, 1.0 if best & 2 else -1.0).normalized()
	if cnt > 0 and n[best] > 0:
		var away := pos - mid / cnt
		away.y = 0.0
		if away.length() > 1.0:
			out = (out + away.normalized()).normalized()
	for a in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var o: Vector3 = out.rotated(Vector3.UP, a)
		if _dash_clear(o, DASH_LOOK * 1.5):
			return o  # (the open side, and nothing tall standing in it)
	return out


## A hard dash along dir (world, flat): its way relative to the hull picks the profile (HardDash.V / BURN); `want`
## (m, > 0): brake in time to stop about there (the lunge's approach).
func _start_hd(dir: Vector3, why: String, want := -1.0) -> void:
	dir.y = 0.0
	if dir.length() < 0.1:
		return
	_hd_dir = dir.normalized()
	_hd_k = HardDash.kind_of_dir(_hd_dir, yaw)
	if _hd_k < 0:
		_hd_k = HardDash.K_FWD
	_hd_ph = HardDash.PHASE_WIND
	_hd_t = 0.0
	_hd_why = why
	_hd_skim = agl < 12.0  # (up on the units higher than that: an air dash, its height held)
	_hd_burn = float(HardDash.BURN[_hd_k]) if want <= 0.0 else HardDash.burn_for(_hd_k, want)
	_dz_dash = 0.0
	hd_n += 1
	_hd_tally(why)
	var cls := pilot_class if pilot_class != "" else "VETERAN"
	if _dz_log:
		LogBatch.out("WINGHD t=%.1f %s %s %s %s (hd %.2f) fuel %.1f latched %d near %d box %d expose %.2f" % [_t, callsign, cls, why, HardDash.NAMES[_hd_k],
			float(sk["hd"]), propellant, latched, _near_n, _box_sides, _expose_t])


## The dash under way (from _dz_step: the move is this while it runs). The player's profile exactly.
func _hd_step(dt: float) -> bool:
	if downed or pinned or not alive or phase != "mech":
		_hd_stop()
		return false
	_hd_t += dt
	match _hd_ph:
		HardDash.PHASE_WIND:
			vel.x *= exp(-6.0 * dt)
			vel.z *= exp(-6.0 * dt)
			if _hd_t >= (HardDash.WIND_LEGS if agl < 1.0 else HardDash.WIND_AIR):
				_hd_ph = HardDash.PHASE_BURN
				_hd_t = 0.0
				_hd_v0 = maxf(Vector3(vel.x, 0, vel.z).dot(_hd_dir), 0.0)
				_hd_thr = maxf(_thrust() * PilotMech.load_sap(latched), 0.2)
				propellant = maxf(propellant - HardDash.PROP * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
				if latched > 0 and randf() < HardDash.SHED_1 and Game.swarm != null:
					Game.swarm.shake_off(slot, 2 if latched > 1 and randf() < HardDash.SHED_2 else 1)
				if Game.sfx != null and Game.player != null:
					Game.sfx.play("jet_burst", 2.0, 0.05, Game.player.pos.distance_to(pos), 0.72)
					Game.sfx.jet.other(self, "jet_thrust", 6.0)  # (JetAudio: its roar followed as it goes, the Doppler as it passes)
		HardDash.PHASE_RECOVER:
			var hs := Vector2(vel.x, vel.z).length()
			if hs > 0.01:
				var keep := maxf(hs - PilotMech.GROUND_FRICTION * 1.5 * dt, 0.0) / hs
				vel.x *= keep
				vel.z *= keep
			if _hd_t >= (HardDash.RECOVER if _hd_skim else HardDash.RECOVER_AIR):
				_hd_stop()
		_:
			var sp := HardDash.speed_at(_hd_k, _hd_t, _hd_v0, _hd_burn, _hd_thr)
			if sp < 0.0:
				_hd_ph = HardDash.PHASE_RECOVER
				_hd_t = 0.0
			else:
				if _hd_ph == HardDash.PHASE_BURN and HardDash.phase_at(_hd_k, _hd_t, _hd_v0, _hd_burn, _hd_thr) == HardDash.PHASE_BRAKE:
					_hd_ph = HardDash.PHASE_BRAKE
					if Game.sfx != null and Game.player != null:
						Game.sfx.jet.other_release(self, 0.18)
						Game.sfx.jet.other(self, "jet_retro_blast", 3.0)
					if latched > 0 and agl < 1.5 and randf() < HardDash.SHED_PLANT and Game.swarm != null:
						Game.swarm.shake_off(slot, 1)
				vel.x = _hd_dir.x * sp
				vel.z = _hd_dir.z * sp
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


## The hard dash's height: SKIM m over the ground just ahead through the burn (under the laser ceiling), down onto
## its feet for the brake and the recovery (from up on the units: held where it was).
func _hd_vertical(dt: float, ground: float, hv: Vector3) -> void:
	var want_y := ground
	if _hd_ph == HardDash.PHASE_BURN:
		var ah := ground
		for t: float in HardDash.SKIM_LOOK:
			var q: Vector3 = pos + hv * t
			ah = maxf(ah, Terrain.surface(q.x, q.z))
		want_y = minf(ah + HardDash.SKIM, maxf(_ceiling - 4.0, ah + 1.0)) if _hd_skim else pos.y
	elif not _hd_skim:
		want_y = pos.y
	if not _hd_skim and (bool(call("_keeps_low")) or _pilot_down()):
		want_y = minf(want_y, maxf(_laser_cap(ground), ground + 1.0))  # (UNDER THE BEAMS: never held up in their sight)
	vel.y = clampf((want_y - pos.y) * 7.0, -11.0 if _hd_ph != HardDash.PHASE_BURN and (_hd_skim or want_y >= pos.y - 0.5) else -25.0, 45.0)
	pos.y = maxf(pos.y + vel.y * dt, ground)
	if pos.y <= ground and vel.y < 0.0:
		vel.y = 0.0
	agl = pos.y - ground


## A PILOT's air dash comes down out of the beams too, but only once a Laser-class has begun to charge on it and with no
## Destroyer-class about (the whole of UNDER THE BEAMS put PILOTs into those: 7 of 36 lost with it, 2 without). Measured
## 2026-12-27: 10 of 28 PILOTs lost went to a Laser-class, most in or just after an air dash held at 22 to 26 m. --wing-pdown=off.
static var _pdown_off := "--wing-pdown=off" in OS.get_cmdline_user_args()

func _pilot_down() -> bool:
	return not _pdown_off and pilot_class == "PILOT" and _expose_t > 0.0 and not _destroyer_near and _back_y == -INF and not scripted and not story_tough \
			and latched == 0 and _thrust() > 0.5 and not _legless()


func _hold_post(dt: float) -> void:
	var to := story_post - pos
	to.y = 0.0
	var d := to.length()
	var want := Vector3.ZERO
	var accel := 60.0
	if berserk:
		_orbit += dt
		want = to.normalized() * minf(d * 1.5, 48.0) if d > 8.0 else Vector3(sin(_orbit * 2.1), 0, cos(_orbit * 1.7)) * 16.0
		if _hop < -1.5 and randf() < dt * 0.9:
			_hop = 0.7  # a jet-hop over the ones in the way
		accel = 90.0
	elif _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)  # (off the post and off the Destroyer's line; back after)
		accel = 110.0
	elif d > 40.0:
		# (off to a supply: by the streets. Straight at THE SEAWALL's bays from the town it stood against a house for 150 s, the
		# flight's one place there with it, and its mate ran down to bingo: a test run 2026-12-16)
		want = (_street_way(story_post) if rearming else to).normalized() * minf(d * 0.8, 70.0 * _legs())
	elif _back_off != Vector3.ZERO and not idle and d < POST_BACK_R:
		# (the Developer 2026-10-17, the last stand: "05 is just standing around doing nothing watching"): a
		# BETA at its feet, too steep under the guns, it steps back off it (a few metres, still on its post)
		# to get them on it, instead of standing over it with the guns pointing at nothing.
		want = _back_off * 14.0 * maxf(_legs(), 0.4)
		accel = 70.0
	else:
		var spot := story_post
		if not idle:
			_orbit += dt * 0.5
			spot += Basis(Vector3.UP, story_face) * Vector3(sin(_orbit * 1.3 + slot) * 3.5, 0, 0)
		_hold_slot(dt, spot, 14.0 * maxf(_legs(), 0.3), 30.0 * float(sk["fight_accel"]))
		return
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(accel * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## Its guns bear on `at` from where the hull points now (main.gd's peel: the shot it can make).
func peel_bears(at: Vector3) -> bool:
	var eye := pos + Vector3(0, 8, 0)
	return Weapons.arc_ok(hull_basis().inverse() * (at - eye).normalized(), false, noe, yaw_limit())


func peel_shot(at: Vector3) -> void:
	_peel_aim = at
	_peel_t = PEEL_HOLD
	_post_peel += 1


## The hull's frame as drawn (heading, a spin's whip, a struggle's wallow).
func hull_basis() -> Basis:
	return basis if is_inside_tree() else Basis(Vector3.UP, yaw)  # (the node's basis: as Basis.from_euler(rotation), without the euler round trip)


## How far either side of the nose its guns can swing: in formation flight (NOE, HAF: the wing
## flies a formation lock) the head and guns swing PilotMech.FORM_FREE_YAW; otherwise the hull
## turns to the target and the guns lead it by PilotMech.AIM_LEAD, the player's own limits.
func yaw_limit() -> float:
	return PilotMech.FORM_FREE_YAW if noe else PilotMech.AIM_LEAD


## Every think (0.3 s): an awake Fort-class near, and is this machine's place in its reach?
func _fort_think(leader) -> void:
	_fort = null
	_fort_spot = Vector3.INF
	if phase != "mech" or downed or _fort_old:
		_fort_near_t = 0.0
		return
	var f := FortClass.nearest(pos)
	if f == null or not f.awake or Vector2(f.pos.x - pos.x, f.pos.z - pos.z).length() > FORT_AWARE_R:
		_fort_near_t = 0.0
		return
	_fort_near_t += 0.3
	if _fort_near_t < FORT_NOTICE * float(sk["react"]):
		return  # (not taken in yet: on as it was)
	var on_me: bool = f.state in ["aim", "strike"] and is_same(f.target, self)
	if noe and Vector2(vel.x, vel.z).length() > 120.0 and not on_me:
		return  # (flying past at NOE speed: it can't keep up with that anyway)
	_fort = f
	var home: Vector3 = story_post if story_post != Vector3.INF else (leader.pos as Vector3)
	var pad := FORT_PAD / maxf(float(sk["react"]), 1.0)
	if not _fort_stay and (f.covers(pos + FortClass.TORSO, 15.0) or f.covers(home + FortClass.TORSO, pad)):
		_fort_spot = FortClass.safe_spot(pos, pad)


## Off its reach / across its line: the move while it minds a Fort-class (false: the usual move).
func _fort_move(dt: float) -> bool:
	if _fort == null or (melee != null and melee.engaged) or (_fort_spot == Vector3.INF and _fort_run == Vector3.ZERO):
		return false
	if _dz_step(dt):
		return true  # (the hard dash)
	var want := Vector3.ZERO
	if _fort_run != Vector3.ZERO:
		want = _fort_run * FORT_RUN_V * _thrust()
	else:
		var to := _fort_spot - pos
		to.y = 0.0
		if to.length() > 6.0:
			want = to.normalized() * minf(to.length() * 1.2, FORT_MOVE_V * float(sk["fight_accel"])) * _thrust()
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length(FORT_ACCEL * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


static func _fort_aiming(who: Object) -> FortClass:
	var fr := Engine.get_physics_frames()
	if fr != _fort_on_frame:
		_fort_on_frame = fr
		_fort_on.clear()
		for fc in FortClass.all:
			if is_instance_valid(fc) and not fc.dead and (fc.state == "aim" or fc.state == "strike") and is_instance_valid(fc.target):
				var id: int = fc.target.get_instance_id()
				if not _fort_on.has(id):
					_fort_on[id] = fc
	var v = _fort_on.get(who.get_instance_id())
	if not is_instance_valid(v):
		return null
	var f: FortClass = v
	if f.dead or not (f.state == "aim" or f.state == "strike") or not is_same(f.target, who):
		return null  # (changed since the gathering, this tick)
	return f


func _fort_dodge() -> void:
	var f: FortClass = _fort_aiming(self) if not FortClass.all.is_empty() else null
	if f == null:
		_fort_run = Vector3.ZERO
		return
	var k := int(f.strikes)
	if _fort_read == k:
		# (the read strike: keep running across the line, the side out of its front arc; the dash at the warning)
		var line := Vector3(pos.x - f.poise.x, 0, pos.z - f.poise.z)
		line = line.normalized() if line.length() > 0.5 else Vector3(sin(yaw), 0, cos(yaw))
		var side := Vector3(-line.z, 0, line.x)
		if _fort_run.dot(side) < 0.0:
			side = -side
		_fort_run = side
		if f._log and _fort_dbg:
			LogBatch.out("FORTDBG %s st=%s %.2f off=%.1f v=%.0f" % [callsign, f.state, f.st, (pos + FortClass.TORSO).distance_to(f.aim_pt), Vector2(vel.x, vel.z).length()])
		if f.state == "aim" and f.st >= FORT_DASH_AT and (pos + FortClass.TORSO).distance_to(f.aim_pt) < FortClass.IMPALE_R + FORT_DASH_GAP 				and _hd_ready(true, true):
			_start_hd(side * cos(FORT_DASH_IN) - line * sin(FORT_DASH_IN), "fort")
			if f._log:
				LogBatch.out("FORT %s hard-dashes across the stinger's line (%.2f s into its aim)" % [callsign, f.st])
		return
	if _fort_seen == k or f.state != "aim" or f.st < FORT_SEE * float(sk["react"]):
		return
	_fort_seen = k
	if randf() >= clampf(FORT_READ + FORT_HD * float(sk["hd"]), 0.0, 0.95):
		return
	var line := Vector3(pos.x - f.poise.x, 0, pos.z - f.poise.z)
	line = line.normalized() if line.length() > 0.5 else Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(-line.z, 0, line.x)
	if _fort_old:
		if _hd_ready(true, true):
			_start_hd((side * (1.0 if randf() < 0.5 else -1.0) + line * 0.3).normalized(), "fort")
			fort_reads += 1
			if f._log:
				LogBatch.out("FORT %s reads the stinger (%.2f s into its aim): hard dash" % [callsign, f.st])
		return
	_fort_read = k
	var fwd := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
	if side.dot(Vector3(pos.x - f.pos.x, 0, pos.z - f.pos.z) - fwd * fwd.dot(Vector3(pos.x - f.pos.x, 0, pos.z - f.pos.z))) < 0.0:
		side = -side  # (the way out of its front arc, off its heading)
	_fort_run = side
	noe = false
	fort_reads += 1
	if f._log:
		LogBatch.out("FORT %s reads the stinger (%.2f s into its aim): across its line" % [callsign, f.st])


## Its knees, when it minds a Fort-class (no BETA within FORT_SWARM_FIRST): the one it can see, on the side with the
## most gone already (three on a side bring it down), nearest; a target like a swarm one ({"fort", "knee"}: its "pos"
## kept on the knee every frame, _fort_target_tick).
func _fort_pick(t: Dictionary, eye: Vector3) -> Dictionary:
	var f := _fort
	if f == null or f.dead or (not t.is_empty() and Swarm.bpos(t).distance_to(pos) < FORT_SWARM_FIRST):
		return t
	var best := -1
	var bs := INF
	if f.down:
		# (slumped, never to walk again: its body takes every round now, BODY_HP; the knees left are no use)
		if f.body_at().distance_to(eye) > FORT_KNEE_R + 30.0:
			return t
		if _target.has("fort") and _target["fort"] == f and int(_target["knee"]) < 0:
			return _target
		return {"kind": "fort", "pos": f.body_at(), "alive": true, "fort": f, "knee": -1, "jit": Vector3.ZERO, "jit_t": 0.0}
	for li in 8:
		if f.severed & (1 << li):
			continue
		var kp := f.knee_at(li)
		var d := kp.distance_to(eye)
		if d > FORT_KNEE_R:
			continue
		var hit := FortClass.trace_all(eye, kp + (kp - eye).normalized() * 3.0)
		if hit.is_empty() or hit[2] != f or int((hit[0] as Dictionary).get("knee", -1)) != li:
			continue
		var sc := d - 60.0 * f._n_severed(-1 if li < 4 else 1)
		if sc < bs:
			bs = sc
			best = li
	if best < 0:
		return t
	if _target.has("fort") and _target["fort"] == f and int(_target["knee"]) == best:
		return _target
	if f._log:
		LogBatch.out("FORT %s guns on knee %s (%.0f m) at %.1f s" % [callsign, FortClass.LEG_NAMES[best], f.knee_at(best).distance_to(eye), f.t])
	return {"kind": "fort", "pos": f.knee_at(best), "alive": true, "fort": f, "knee": best, "jit": Vector3.ZERO, "jit_t": 0.0}


func _hl_pick(t: Dictionary, eye: Vector3) -> Dictionary:
	if HeavyLaser.all.is_empty():
		return t  # (the priority target: the eye over any BETA round it, the Developer 2026-11-05: "they ought to fight priority targets rather than clearing every last little tank THEN attacking")
	var best: HeavyLaser = null
	var bd := HL_EYE_R
	for hl in HeavyLaser.all:
		if not is_instance_valid(hl) or hl.state == "dead":
			continue
		var ep := hl.eye_world()
		var d := ep.distance_to(eye)
		if d < bd and _sight(eye, ep):
			bd = d
			best = hl
	if best == null:
		return t
	if _target.has("hl") and _target["hl"] == best:
		return _target
	return {"kind": "heavy_laser", "pos": best.eye_world(), "alive": true, "hl": best, "jit": Vector3.ZERO, "jit_t": 0.0}


## THE REAVER (Reaver) in reach and in sight: the guns go on it, over any BETA round it, led for its speed.
func _rv_pick(t: Dictionary, eye: Vector3) -> Dictionary:
	if Reaver.all.is_empty() or hostile:
		return t
	var best: Reaver = null
	var bd := HL_EYE_R
	for r in Reaver.all:
		if is_instance_valid(r) and not r.dead and not r.show_off:
			var d: float = r.centre().distance_to(eye)
			if d < bd and _sight(eye, r.centre()):
				bd = d
				best = r
	if best == null:
		return t
	if _target.has("rv") and is_same(_target["rv"], best):
		return _target
	return {"kind": "reaver", "pos": best.centre(), "alive": true, "rv": best, "jit": Vector3.ZERO, "jit_t": 0.0}


## A mod's BIG BETA (BigCreature.marks) in reach and in sight, with nothing more urgent (a Fort-, Heavy Laser- or Laser-class,
## the Reaver, or any BETA within FORT_SWARM_FIRST): the guns go on its softest part.
func _bb_pick(t: Dictionary, eye: Vector3) -> Dictionary:
	if hostile or (BigCreature.all.is_empty() and AlphaTank.all.is_empty()):
		return t
	if not t.is_empty() and not t.has("bb") and (t.has("fort") or t.has("hl") or t.has("rv") or t.has("tun") or t.has("def") \
			or Swarm.bkind(t) == "laser" or Swarm.bpos(t).distance_to(pos) < FORT_SWARM_FIRST):
		return t
	var best: Node3D = null
	var bat := Vector3.ZERO
	var bd := HL_EYE_R
	for c in BigCreature.marks():
		var at := BigCreature.soft_at(c, eye)
		var d := at.distance_to(eye)
		if d < bd and _sight(eye, at):
			bd = d
			best = c
			bat = at
	if best == null:
		return t
	if _target.has("bb") and is_same(_target["bb"], best):
		return _target
	return {"kind": "big", "pos": bat, "alive": true, "bb": best, "jit": Vector3.ZERO, "jit_t": 0.0}


static var _rv_old := "--rvai=old" in OS.get_cmdline_user_args()  # (tests: the guns on it and nothing else)


## How likely it reads the Reaver's blow in time to dash off its line.
func rv_reads() -> float:
	return clampf(0.2 + 0.4 * float(sk["hd"]), 0.0, 0.75) if _rv_old else clampf(0.3 + 0.6 * float(sk["hd"]), 0.0, 0.9)


## Which way it dashes across that line: on the way it's already going.
func rv_side(r: Reaver) -> float:
	if _rv_old or _rv == null:
		return 1.0 if randf() < 0.5 else -1.0
	var line := Vector3(pos.x - r.pos.x, 0, pos.z - r.pos.z).normalized()
	var v := Vector3(-line.z, 0, line.x).dot(vel)
	return signf(v) if absf(v) > 6.0 else _rv_sd


## FIGHTING THE REAVER (the Developer 2026-12-23: "improve the AI for general TSF vs this thing combat for allies"), every think (0.3 s).
## The one it's after stays outside its dash and keeps going round it, drawing it across the others' guns; the others stand off on
## both flanks of that one, none behind another. A swordsman's own fight with it is MeleeAI's.
func _rv_think(leader) -> void:
	_rv = null
	_rv_spot = Vector3.INF
	_rv_prey = false
	if _rv_old or Reaver.all.is_empty() or hostile or scripted or phase != "mech" or downed or pinned or puppet != null or rescue_role != "":
		return
	var bd := RV_AWARE_R
	var r: Reaver = null
	for q in Reaver.all:
		if is_instance_valid(q) and not q.dead and not q.show_off:
			var d := Vector2(q.pos.x - pos.x, q.pos.z - pos.z).length() - (300.0 if q.prey == self else 0.0)
			if d < bd:
				bd = d
				r = q
	if r == null:
		return
	var mine: bool = r.prey == self
	if not mine:
		if story_post != Vector3.INF or order_push >= 0.0 or order_mode != "":
			return  # (told where to be: its guns only)
		if leader != null and is_instance_valid(leader) and bool(leader.alive) \
				and ((leader.pos as Vector3).distance_to(r.pos) > 700.0 or bool(leader.noe) and Vector2(leader.vel.x, leader.vel.z).length() > 120.0):
			return  # (the lead's off and away: after the lead)
	_rv = r
	_rv_prey = mine
	_rv_sd_t -= 0.3
	if mine:
		if _rv_sd_t <= 0.0:
			_rv_sd_t = randf_range(2.5, 5.0)
			_rv_sd = -_rv_sd if randf() < 0.5 else _rv_sd
		return
	var hunted = r.prey
	var line := Vector3(hunted.pos.x - r.pos.x, 0, hunted.pos.z - r.pos.z) if Reaver._mech_ok(hunted) else Vector3(pos.x - r.pos.x, 0, pos.z - r.pos.z)
	if line.length() < 1.0:
		line = Vector3(0, 0, 1)
	var base := atan2(line.x, line.z)
	# Its place among those standing off: in the order they're round it now, so none crosses another.
	var me := angle_difference(base, atan2(pos.x - r.pos.x, pos.z - r.pos.z))
	var left := 0
	var right := 0
	var ahead := 0
	for w in Game.wing:
		if not (w is Wingman) or w == self or w == hunted or not w.alive or w.phase != "mech" or w.downed or w.hostile or (w as Wingman)._rv != r or (w as Wingman)._rv_prey:
			continue
		var a := angle_difference(base, atan2(w.pos.x - r.pos.x, w.pos.z - r.pos.z))
		if a >= 0.0:
			right += 1
		else:
			left += 1
		if (a >= 0.0) == (me >= 0.0) and (absf(a) < absf(me) or absf(a) == absf(me) and int(w.slot) < slot):
			ahead += 1
	var sd := 1.0 if me >= 0.0 else -1.0
	if ahead > 0 and (right if sd > 0.0 else left) - (left if sd > 0.0 else right) >= 1:
		sd = -sd  # (two more there than on the other side: over to it)
		ahead = (right if sd > 0.0 else left)
	var ang := base + sd * (deg_to_rad(62.0) + deg_to_rad(38.0) * minf(ahead, 2.0))
	_rv_spot = r.pos + Vector3(sin(ang), 0, cos(ang)) * RV_RING
	if CityNav.on():
		_rv_spot = CityNav.route(slot, pos, _rv_spot)


## Its move this tick, fighting the Reaver (false: the usual move).
func _rv_move(dt: float) -> bool:
	if _rv == null or not is_instance_valid(_rv) or _rv.dead or puppet != null or (melee != null and melee.engaged):
		return false
	if _dz_step(dt):
		return true
	var want := Vector3.ZERO
	var top := (RV_V if propellant > 8.0 else PilotMech.RUN_SPEED) * maxf(_thrust(), 0.35) * float(sk["fight_accel"])
	var from := Vector3(pos.x - _rv.pos.x, 0, pos.z - _rv.pos.z)
	var d := from.length()
	from = from / d if d > 0.5 else Vector3(sin(yaw), 0, cos(yaw))
	if _rv_prey:
		var across := Vector3(-from.z, 0, from.x) * _rv_sd
		if shield != null and shield.up:
			want = Vector3.ZERO  # (it takes it on the shield, its feet set)
		elif not Reaver.incoming(self).is_empty() or _rv.action == "lash":
			want = across + from * 0.25  # (straight across its line: _warn's dash the same way)
		else:
			want = across * 0.75 + from * clampf((RV_OFF - d) / 20.0, -0.8, 1.0)
		want = want.limit_length(1.0) * top
	elif _rv_spot != Vector3.INF:
		var goal := _rv_spot
		var gd := Vector3(_rv_spot.x - _rv.pos.x, 0, _rv_spot.z - _rv.pos.z)
		var turn := angle_difference(atan2(from.x, from.z), atan2(gd.x, gd.z))
		if absf(turn) > 0.7 and not CityNav.city():  # (round it, never across in front of it)
			goal = _rv.pos + from.rotated(Vector3.UP, signf(turn) * 0.7) * RV_RING
		var to := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
		if to.length() > 14.0:
			want = to.normalized() * minf(to.length() * 1.1, top)
		if d < Reaver.LUNGE_R:
			want = (want + from * top).limit_length(top)  # (too near, whoever it's after)
	else:
		return false
	if _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)
	if _legless():
		want *= 0.15
	elif PilotMech.crippled_legs(parts) > 0 and agl < 2.5:
		want = want.limit_length(PilotMech.RUN_SPEED * PilotMech.CRIPPLE_ONE)
	var dv := (want - Vector3(vel.x, 0, vel.z)).limit_length(RV_ACC * float(sk["fight_accel"]) * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


func _rv_target_tick() -> void:
	var r = _target["rv"]
	Swarm.set_balive(_target, is_instance_valid(r) and not r.dead and (r.centre() as Vector3).distance_to(pos) < HL_EYE_R + 60.0)
	if not Swarm.balive(_target):
		return
	if _t >= float(_target["jit_t"]):
		_target["jit_t"] = _t + randf_range(0.3, 0.6)
		_target["jit"] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0) * 5.0 * (0.6 + 0.4 * float(sk["wobble"])) \
			* (0.45 if not _rv_old and (r.action in ["hold", "coil", "gather"] or r.opening() > 0.0) else 1.0)  # (stood still, or open: they settle on it)
	var at: Vector3 = r.centre()
	if not _rv_old and r.action == "hold" and r._segs.has("whip"):
		at = (r._segs["whip"][0] as Vector3).lerp(r._segs["whip"][1], 0.5)  # (it has a mate: its whip arm)
	Swarm.set_bpos(_target, at + (r.vel as Vector3) * (at.distance_to(pos) / Weapons.BULLET_SPEED) + (_target["jit"] as Vector3))


const BB_ON_R := 25.0
## The big BETA it's shooting at stands over that friendly, who's down: fired on all the same, as at the small ones swarming a machine
## (Weapons.iff_scan), or it pounds them for good with the wing holding fire.
func _bb_on(who) -> bool:
	if who == null or not (who.downed or who.pinned):
		return false
	var c = _target["bb"]
	return is_instance_valid(c) and Vector2(c.pos.x - who.pos.x, c.pos.z - who.pos.z).length() < BB_ON_R


func _bb_target_tick() -> void:
	var c = _target["bb"]
	var eye := pos + Vector3(0, 6.0 if noe else 13.0, 0)
	var at := BigCreature.soft_at(c, eye) if BigCreature.markable(c) else Vector3.INF
	Swarm.set_balive(_target, at.is_finite() and at.distance_to(pos) < HL_EYE_R + 60.0)
	if not Swarm.balive(_target):
		return
	if _t >= float(_target["jit_t"]):
		_target["jit_t"] = _t + randf_range(0.3, 0.6)
		_target["jit"] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0) * HL_EYE_JIT * (0.6 + 0.4 * float(sk["wobble"]))
	Swarm.set_bpos(_target, at + (_target["jit"] as Vector3))


func _hl_target_tick() -> void:
	var hl = _target["hl"]
	Swarm.set_balive(_target, is_instance_valid(hl) and hl.state != "dead" and (hl as HeavyLaser).eye_world().distance_to(pos) < HL_EYE_R + 60.0)
	if not Swarm.balive(_target):
		return
	if _t >= float(_target["jit_t"]):
		_target["jit_t"] = _t + randf_range(0.3, 0.6)
		_target["jit"] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0) * HL_EYE_JIT * (0.6 + 0.4 * float(sk["wobble"]))
	Swarm.set_bpos(_target, (hl as HeavyLaser).eye_world() + (_target["jit"] as Vector3))


func _fort_target_tick() -> void:
	var fo = _target["fort"]
	var li := int(_target["knee"])
	var at: Vector3 = (fo as FortClass).body_at() if is_instance_valid(fo) and li < 0 else ((fo as FortClass).knee_at(li) if is_instance_valid(fo) else pos)
	Swarm.set_balive(_target, is_instance_valid(fo) and not fo.dead and (li < 0 or not (int(fo.severed) & (1 << li))) and at.distance_to(pos) < FORT_KNEE_R + 40.0)
	if not Swarm.balive(_target):
		return
	if _t >= float(_target["jit_t"]):
		_target["jit_t"] = _t + randf_range(0.3, 0.6)
		_target["jit"] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0) * FORT_KNEE_JIT * (0.6 + 0.4 * float(sk["wobble"]))
	Swarm.set_bpos(_target, at + (_target["jit"] as Vector3) * (2.0 if li < 0 else 1.0))


func _slam_dodge(dt: float) -> void:
	_slam_t -= dt
	if _slam_t > 0.0 or downed or agl > 6.0 or Game.swarm == null or _thrust() <= 0.0:
		return
	_slam_t = 0.1
	for c in Game.swarm.near(pos, 32.0) + TunnelSwarm.grapplers(pos, 32.0):
		if Swarm.bkind(c) != "grappler" or not c.has("swing") or is_same(c["swing"], _slam_seen):
			continue
		var s: Dictionary = c["swing"]
		if int(s["a"]) != Swarm.ATK_SLAM or s["p"] != self or float(s["t"]) < 0.3 * float(sk["react"]):
			continue
		_slam_seen = s
		if randf() < clampf((1.1 - 0.5 * float(sk["react"])) * float(sk["jink"]), 0.1, 0.95):
			slam_jinks += 1
			vel += Basis(Vector3.UP, yaw) * Vector3(1.0 if randf() < 0.5 else -1.0, 0, 0) * 55.0 * _thrust()
			_hop = 0.6
			if Game.swarm.grapp_log:
				LogBatch.out("GDODGE %s jinks from #%d's slam (%.2f s into it)" % [callsign, c["id"], float(s["t"])])
		return


## Clinging Tank-class: try to shake them with dodges and hops; shout for help (only when it's
## a real swarming: two or more on the hull, not too often, and not on top of a wingmate's call).
func _handle_latched(dt: float) -> void:
	_dodge_cd -= dt
	if latched <= 0:
		return
	if latched >= 2:
		var since := _t - float(_said.get("onme_%s" % callsign, -1000.0))
		var wing_since := Time.get_ticks_msec() / 1000.0 - _wing_onme_t
		var worse := latched >= _onme_n + 2 and since > 8.0
		if (since > 50.0 and wing_since > 20.0) or worse:
			_onme_n = latched
			_wing_onme_t = Time.get_ticks_msec() / 1000.0
			_say("onme_%s" % callsign, 0.0)
	_spin_cd -= dt
	if _dodge_cd <= 0.0:
		_dodge_cd = randf_range(1.4, 2.4) / maxf(_thrust(), 0.3) * (0.7 if latched >= 3 else 1.0) * float(sk["shake"])  # (weighed down: fighting them harder)
		if _thrust() <= 0.0:
			return
		if latched >= 2 and _spin_cd <= 0.0 and _spin_t < 0.0 and not downed and not pinned and randf() < 0.5:
			# The spin (as the player's Q+E): the best shake, on its cooldown.
			_spin_t = 0.0
			_spin_dir = 1.0 if randf() < 0.5 else -1.0
			_spin_cd = PilotMech.SPIN_CD + PilotMech.SPIN_T
			spins += 1
			if randf() < PilotMech.SHED_SPIN:
				Game.swarm.shake_off(slot, 2 if randf() < PilotMech.SHED_SPIN2 else 1)
			return
		var side := Basis(Vector3.UP, yaw) * Vector3(1.0 if randf() < 0.5 else -1.0, 0, 0)
		vel += side * 55.0 * _thrust()
		_hop = 0.6
		if randf() < 0.45:
			Game.swarm.shake_off(slot, 1)


## This pilot's turn after an order's release: the flight lead's slot (Radio.leader_slot) none, the rest
## of the AI flight one by one in slot order (OrderPace.STAGGER), a fixed jitter each.
func order_stagger() -> float:
	var ls: int = int(Game.radio.leader_slot) if Game.radio else 1
	if slot == ls:
		return 0.0
	var k := 0
	var n := 0
	for w in Game.wing:
		if is_instance_valid(w) and w is Wingman and w.alive and int(w.slot) != ls:
			n += 1
			if int(w.slot) < slot:
				k += 1
	var f := float(k) / maxf(n - 1, 1)
	return lerpf(float(OrderPace.STAGGER[0]), float(OrderPace.STAGGER[1]), f) + 0.15 * fposmod(slot * 0.618, 1.0)


func _legs() -> float:
	return 0.4 + 0.6 * (float(parts["l_leg"]) + float(parts["r_leg"])) / 200.0
