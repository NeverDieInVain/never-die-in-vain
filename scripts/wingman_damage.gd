extends "res://scripts/wingman_helpers.gd"
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 6: taking damage, stuns, grapples, parts lost, knock-downs; dying, the pod, ejecting, out of the machine
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.



## CORNERED: the only state the self-destruct or the pod is ever for (the Developer 2026-10-16): knocked
## down, pinned under them, or stuck on the ground with no way off it (both jump units gone, or no legs
## and no lift). A machine in the air, or one on its feet that can still fly or run, is never cornered.
func cornered() -> bool:
	if downed or pinned:
		return true
	if agl > 3.0:
		return false
	if jump_lost:
		return true
	return _legless() and _thrust() <= 0.0


## Crack: "escape", "retreat", "sd", "sdeject" or "bail" (the pod alone, downed at the breach: _last_resort_roll).
## The self-destruct and the pod are only for a CORNERED machine (cornered()): asked of one that can still
## fly or run, it retreats instead. forced (tests: --panic, the wing-death test, a debug scene's "sd"
## trigger): the choice as given, wherever the machine is.
func start_panic(choice: String, forced := false) -> void:
	if not alive or phase != "mech" or panic != "":
		return
	if undying and not forced:
		return  # (a MERC ACE never cracks, bails out or blows itself up: it fights on)
	if choice in ["escape", "retreat"] and _thrust() <= 0.0:
		choice = "sd" if randf() >= SD_EJECT_SHARE else "sdeject"  # (nowhere to go)
	if not forced and choice in ["sd", "sdeject", "bail"] and not cornered():
		if _panic_log:
			LogBatch.out("PANICLOG %s %s refused: not cornered (agl %.1f, thrust %.2f): retreat" % [callsign, choice, agl, _thrust()])
		choice = "retreat"
	panic = choice
	_panic_forced = forced
	_sd_free_t = 0.0
	_retreat_clear = 0.0
	_panic_t = 0.0
	if choice == "retreat":
		LogBatch.out("RETREAT %s (stress %d, %d BETA within %d m, latched %d, torso %d, arms %d/%d)" % [callsign, stress, _near_n, CROWD_R, latched,
			parts["torso"], parts["l_arm"], parts["r_arm"]])
		return  # (not a crack that counts against the wing: Game.panics)
	Game.panics += 1
	_panic_t = 0.0
	_sd_rescuable = choice != "escape" and not scripted and (latched > 0 or pinned)
	_sd_clear_t = 0.0
	_sd_unfit_said = false
	LogBatch.out("PANIC %s: %s (stress %d, %d BETA within %d m, latched %d, torso %d)" % [callsign, choice, stress, _near_n, CROWD_R, latched, parts["torso"]])
	match choice:
		"escape":
			_say("panic_%s" % callsign, 0.0)
			_say("react_panic_%s" % callsign, 0.0)
		"sd":
			# Long enough for the farewell and the wing's answer before it goes up.
			var lines: float = (Game.radio.line_length("sd_%s" % callsign) + Game.radio.line_length("react_sd_%s" % callsign)) if Game.radio else 0.0
			_sd_t = maxf(6.0, lines + 1.0)
			_say("sd_%s" % callsign, 0.0)
			_say("react_sd_%s" % callsign, 0.0)
		"sdeject":
			_sd_t = 5.0
			_eject_at = 3.6
			_say("eject_%s" % callsign, 0.0)
			_say("react_eject_%s" % callsign, 0.0)
		"bail":
			# Bailing out: the pod and nothing else, the machine left to them (no self-destruct): bail_<cs> ("I'm getting
			# out!"), never eject_<cs>'s "Self-destruct set!" (a generated voice with no bail take: the pool map's alt,
			# its panic line; a callsign with no bail line at all: its panic line too)
			var bl := "bail_%s" % callsign
			if Game.radio:  # (a mate's "hold on, get up!" still waiting behind the jam call: not once they're out)
				Game.radio.queue = Game.radio.queue.filter(func(q): return String(q[0]) != "react_down_%s" % callsign)
			_say(bl if Game.radio == null or Game.radio.EVENTS.has(bl) else "panic_%s" % callsign, 0.0)
			_say("react_eject_%s" % callsign, 0.0)
			_eject()


## Anything left to fight with: a rifle arm, or a shoulder cannon with rounds.
func _armed() -> bool:
	if float(parts["l_arm"]) > 0.0 or float(parts["r_arm"]) > 0.0:
		return true
	return ammo["cannon"][0] + ammo["cannon"][1] > 0 and (float(parts["l_pintle"]) > 0.0 or float(parts["r_pintle"]) > 0.0)


func _armless() -> bool:
	return float(parts["l_arm"]) <= 0.0 and float(parts["r_arm"]) <= 0.0


func _dza_count(what: String) -> void:
	var pc := pilot_class if pilot_class != "" else "VETERAN"
	if not dza_stats.has(pc):
		dza_stats[pc] = {"hop": 0, "jink": 0, "over": 0, "ram": 0}
	dza_stats[pc][what] += 1


func _dza_ram(kind: String, amount: float) -> void:
	var now := Time.get_ticks_msec()
	var dup := now - _dza_hit_ms < 600
	_dza_hit_ms = now
	if dup:
		return
	_dza_count("ram")
	if _dza_log:
		LogBatch.out("DZA %.1f %s (%s) RAM: %s %.0f (agl %.1f, %s) at (%.0f, %.0f)" % [_t, callsign, pilot_class, kind, amount, agl,
			_dza_mode if _dza_mode != "" else "unread", pos.x, pos.z])


## A dash (the player's Alt-dodge: DASH_V for DASH_T) along dir. Within a QUICK-DASH chain (one started
## within DASH_T + 0.5 s of the last, up to sk qd_chain long) the cooldown is only QD_GAP; the chain's
## last dash gets the full DASH_CD.
func _start_dash(dir: Vector3) -> void:
	if _t - _last_dash_t < PilotMech.DASH_T + 0.5:
		_chain_n += 1
		if _chain_n == 2:
			chain_count += 1
	else:
		_chain_n = 1
	_last_dash_t = _t
	_dz_dir = dir
	_dz_dash = PilotMech.DASH_T
	_dz_dash_cd = PilotMech.DASH_T + (QD_GAP if _chain_n < int(sk["qd_chain"]) else PilotMech.DASH_CD)
	propellant = maxf(propellant - PilotMech.DASH_PROP, 0.0)


## Up on its feet with Destroyer-class still milling about it (it watched them the whole time it lay
## there): straight out, the dash off the nearest one's line and the hop over (no reaction delay:
## the plan was made lying down). Story Mission 2: tough pilots got up under the herd's stragglers
## and went straight back under them, again and again.
func _dz_rise_out() -> void:
	if not dz_on or Game.swarm == null or _thrust() <= 0.0 or propellant <= 1.0 or story_alt >= 0.0:
		return
	var c: Dictionary = Game.swarm.destroyer_moving_nearest(pos, 45.0)
	if c.is_empty():
		return
	var f := Vector3(-sin(float(Swarm.byaw(c))), 0, -cos(float(Swarm.byaw(c))))
	var side := Vector3(-f.z, 0, f.x)
	var away := Vector3(pos.x - Swarm.bpos(c).x, 0, pos.z - Swarm.bpos(c).z)
	_start_dash((side * signf(away.dot(side) + 0.001) + away.normalized() * 0.5).normalized())
	_destroyer_near = true  # (up over them while it goes: _vertical)
	_dz_rising = PilotMech.DASH_T + 0.4
	dz_dodges += 1
	if _dz_log:
		LogBatch.out("WINGDODGE t=%.1f %s dash from #%d getting up (%.0f m off, v %.0f)" % [_t, callsign, int(c["id"]), away.length(), float(Swarm.bv_or(c, 0.0))])


func _hd_stop() -> void:
	if _hd_k >= 0:
		_hd_cd = HardDash.AI_GAP  # (its own pacing: situational, not nonstop)
		model.crouch = 0.0
	_hd_k = -1
	_hd_ph = HardDash.PHASE_NONE


## How often it throws a Grappler-class off that has leapt on it: as the player does, a stroke of the sword it has in hand or the
## shield (a good hand with a blade nearly always, a green one half the time), else a burst of the units (by its hand for a dash).
## It was Swarm.G_POUNCE_WM_P for everybody, sword or none.
func _pounce_free() -> float:
	if melee == null and shield == null and _down_off or melee != null and melee.g != null and melee.g._wary_off:
		return Swarm.G_POUNCE_WM_P
	if melee != null and melee.drawn and melee.act != "draw":
		return maxf(lerpf(0.33, 0.97, float(melee._s("tactics"))), Swarm.G_POUNCE_WM_P)
	if shield != null and shield.plates > 0:
		return 0.45 + 0.4 * float(sk["hd"])
	return maxf(0.42 + 0.22 * float(sk["hd"]), Swarm.G_POUNCE_WM_P)  # (never worse than it was: the ROOKIEs', 2026-12-27)


func take_damage(part: String, amount: float, kind: String) -> void:
	if alive and phase == "mech" and (kind.begins_with("destroyer") or (kind == "ram" and amount >= 5.0)):
		_dza_ram(kind, amount)  # (a body contact with a Destroyer- or Grappler-class: THE TALL BODY IN THE PATH's ram count)
		WingWatch.ram(self, kind, amount)  # (THE WATCHDOG: one it flew into)
	if not alive or _immortal:
		return
	if kind == "grappler_pounce_on":
		# (a Grappler-class on it: it gets free by chance, some time in its second - Swarm.pounce_break_after)
		if phase == "mech" and randf() < _pounce_free() and Game.swarm != null:
			Game.swarm.pounce_break_after(slot, randf_range(0.3, 0.85))
		return
	if kind == "grappler_pounce":
		if phase == "mech" and not downed:
			take_damage("torso", Swarm.G_POUNCE_PIN_DMG, "grappler")
			if alive:
				knock_down("GRAPPLER-CLASS", "ram", Game.swarm.pounce_push(pos) * 8.0 if Game.swarm != null else Vector3.ZERO)  # (over backwards, away from it)
		return
	BarkContext.note_hit(self)  # (THE BARK CONTEXT: "I'm hit!" only after a hit)
	DeathLog.hit(self, part, amount, kind)  # (the BUG NOTE's DEATHS ring)
	if phase != "mech":
		# Out of the machine: anything that reaches you kills you (but not the pod in flight: set_latched's ONE FATE).
		if _pod_flying() and kind != "bomb" and kind != "blast":
			return
		if kind == "bomb":
			_pilot_die("CARPET BOMBING")
		elif kind == "blast":
			_pilot_die("CAUGHT IN BLAST")
		else:
			eaten(kind)
		return
	if melee != null and not downed and kind in SwordCqb.MELEE:
		amount = melee.defend(kind, amount)  # (the Type-79: a parry turns a melee blow aside whole, the guard halves it)
		if amount <= 0.0:
			return
	if shield != null and not downed and not kind.begins_with("destroyer") and kind != "bomb" and kind != "blast":
		amount = shield.defend(kind, amount)  # (the Type-92: raised, the blow from the front taken on it)
		if amount <= 0.0:
			return
	if _dz_log and kind.begins_with("destroyer") and not downed:
		_dz_blow(kind, part)
	if kind == "destroyer_ram" and bool(call("_brace_ram", part)):
		return
	if shield != null and kind.begins_with("destroyer") and shield.destroyer_shove(kind):
		return  # (THE SHOVE: taken on the Type-92, thrown aside, not down)
	if downed:
		if kind.begins_with("destroyer") and _dimp_t > 0.0:
			return  # (the blow that put it down: the same collision)
		if kind.begins_with("destroyer") and not scripted and not story_tough:
			_die("DESTROYER-CLASS")  # lying in its path: crushed flat
			return
		if kind == "grappler_slam" and not scripted and not story_tough:
			# A Grappler-class's clubs brought down on it lying there: the hull caves in.
			parts["torso"] = maxf(float(parts["torso"]) - Swarm.SLAM_DOWN_TORSO * hurt_k, _sd_floor("torso", float(parts["torso"])))
			_grapple_log("SLAM (down)")
			if float(parts["torso"]) <= 0.0:
				_die("GRAPPLER-CLASS")
			else:
				_breach *= 0.4
			return
		if kind == "warrior":
			return  # (Soldier-class at the hatch: the breach crew's slow work, _update_downed)
		if test_rate <= 0.0:  # (an exact breach timer, a story's scripted death: the blows don't hurry it)
			_breach = LastResort.downed_blow(parts, _breach, Swarm.grapple_blow(part, amount))
		return
	if kind == "destroyer_ram" or kind == "destroyer_top":
		_destroyer_impact(part, amount, kind)
		return
	if (pinned and stun_t > 0.0) or (_stun_rise and _rise_t > 0.0):
		if kind != "bomb" and kind != "blast":
			_stun_hit()  # (knocked flat by a Destroyer-class: anything at it keeps it down)
	if kind.begins_with("grappler") and (part == "slam" or part.begins_with("swipe")):
		_grapple_hit(part, amount, kind == "grappler_slam")
		return
	if scripted:
		# The story decides when this pilot dies: hits still scar the machine, never past the floor.
		amount *= story_dmg_k
		if part == "legs":
			part = "l_leg" if randf() < 0.5 else "r_leg"
		elif part == "jump":
			part = "l_jump" if randf() < 0.5 else "r_jump"
		if story_hurt and story_tough:
			if kind == "grappler" and agl < 2.5 and _t - _hurt_at > HURT_GAP and randf() < HURT_KNOCK_P:
				_hurt_at = _t
				knock_down("GRAPPLER-CLASS", "swipe")
			if part in ["l_arm", "r_arm", "head"] and parts.has(part):
				var other := String({"l_arm": "r_arm", "r_arm": "l_arm"}.get(part, ""))
				var keep := other != "" and float(parts[other]) <= 0.0  # (one arm always left: it can still shoot)
				var was := float(parts[part])
				parts[part] = maxf(was - amount, PART_MAX[part] * STORY_FLOOR if keep else 0.0)
				if was > 0.0 and float(parts[part]) <= 0.0:
					_part_lost(part)
				else:
					_hit_call(kind, part, was - float(parts[part]))
				return
		if parts.has(part):
			var was_s := float(parts[part])
			parts[part] = maxf(was_s - amount, PART_MAX[part] * STORY_FLOOR)
			_hit_call(kind, part, was_s - float(parts[part]))  # (at the story's floor: no armour lost, no call)
		return
	if kind == "ram_tank":
		vel -= Vector3(vel.x, 0.0, vel.z) * Swarm.RAM_STAGGER  # (ploughing through Tank-class: staggered)
	if kind == "destroyer":
		if undying:  # (a MERC ACE run over flat: hurt to its floor at worst, flattened, up again)
			take_damage("torso", UNDYING_CRUSH, "ram")
			knock_down("DESTROYER-CLASS", "trample")
			return
		_die("DESTROYER-CLASS")
		return
	if kind == "destroyer_clip":
		take_damage("legs", 35.0, "ram")
		knock_down("DESTROYER-CLASS", "ram")
		return
	if kind == "grappler" and agl < 2.0 and (float(parts["l_leg"]) + float(parts["r_leg"])) / 200.0 < 0.35:
		knock_down("GRAPPLER-CLASS", "swipe")
	amount *= hurt_k
	if part == "legs":
		part = "l_leg" if randf() < 0.5 else "r_leg"
	elif part == "jump":
		part = "l_jump" if randf() < 0.5 else "r_jump"
	if part.ends_with("_pintle"):
		if float(parts[part]) <= 0.0:
			return  # (torn off already: just the stalk)
	elif float(parts[part]) <= 0.0 and part != "torso":
		part = "torso"
	var was := float(parts[part])
	parts[part] = maxf(was - amount, _sd_floor(part, was))
	var spill := _leg_hold(part, was, amount)  # (THE LEG TANKS: a lesser blow never takes a leg off)
	if spill > 0.5 and float(parts["torso"]) > 0.0:
		parts["torso"] = maxf(float(parts["torso"]) - spill, _sd_floor("torso", float(parts["torso"])))
	stress += amount * (0.2 if part.ends_with("_pintle") else 0.45)
	if kind != "grappler_part" and not part.ends_with("_pintle"):
		# A share of an upper-body hit reaches the shoulder cannon beside it (PilotMech.pintle_hit).
		var ph := PilotMech.pintle_hit(part, amount, kind)
		if not ph.is_empty() and float(parts[ph[0]]) > 0.0:
			var pw := float(parts[ph[0]])
			parts[ph[0]] = maxf(pw - float(ph[1]), _sd_floor(ph[0], pw))
			if pw > 0.0 and float(parts[ph[0]]) <= 0.0 and float(parts["torso"]) > 0.0:
				_part_lost(ph[0])
	_hit_call(kind, part, was - float(parts[part]))
	if float(parts["torso"]) <= 0.0:
		_die("CARPET BOMBING" if kind == "bomb" else ("CAUGHT IN BLAST" if kind == "blast" else DeathCause.for_kind(kind, kind if kind == "TREE STRIKE" or kind == "POLE STRIKE" else DeathCause.OVERRUN)))  # (Grappler / Destroyer: crushed; Tank / Soldier: devoured; ram: the herd; a TREE / POLE STRIKE as the player's (main_combat._wing_tree); else OVERRUN)
		return
	if was > 0.0 and float(parts[part]) <= 0.0:
		_part_lost(part)
		if _legless() and agl < 2.0 and not _lifts_off():
			knock_down("LEGS")


func _hit_call(kind: String, part: String, lost: float, gap := 15.0) -> void:
	if lost < HIT_CALL_MIN:
		return
	if _t - float(_said.get("hit_%s" % callsign, -100.0)) >= gap:
		LogBatch.out("HITCALL %.1f %s: %s on its %s, -%.0f armour (%s)" % [BarkContext.clock, callsign, kind, part, lost, _hp_line()])
	_say("hit_%s" % callsign, gap)


func _hp_line() -> String:
	var out := PackedStringArray()
	for pn in parts:
		if float(parts[pn]) < float(PART_MAX.get(pn, 100.0)) - 0.5:
			out.append("%s %.0f%%" % [pn, 100.0 * float(parts[pn]) / float(PART_MAX.get(pn, 100.0))])
	return ", ".join(out) if not out.is_empty() else "no damage"


## A Destroyer-class blow (DestroyerImpact; PilotMech.destroyer_impact's rules): the parts it
## smashes (no limb spilling into the hull; from above, never the core), shoved, and flat (stun:
## back up when it's clear) or down for good (knock_down: its own eject / self-destruct choice).
## A story's scripted pilot takes it through its floors (take_damage), and is only ever knocked
## flat (a tough one, down for good on a catastrophic blow: up again by the story's rules).
func _destroyer_impact(part: String, amount: float, kind: String) -> void:
	if phase != "mech" or _dimp_t > 0.0:
		return
	_dimp_t = DestroyerImpact.DEDUPE_MS / 1000.0
	var shove := DestroyerImpact.shove_of(part)
	var b := DestroyerImpact.band(kind, amount)
	var fate := -1
	if kind == "destroyer_top" and agl > 2.0:
		fate = DestroyerImpact.top_fate(amount, DestroyerImpact.steep_of(part))  # (on its jets: THE THROW, DestroyerImpact)
		b = 2 if fate == 2 else (1 if fate == 1 else 0)
	var was := parts.duplicate()
	var plan := DestroyerImpact.plan(kind, amount, DestroyerImpact.near_leg(part, shove, yaw))
	for pn in plan:
		if not alive or phase != "mech" or not parts.has(pn):
			break
		var left := float(parts[pn])
		var dmg := float(plan[pn]) * (1.0 if scripted else hurt_k)
		if pn == "torso":
			if kind == "destroyer_top":
				dmg = minf(dmg, left - 1.0)
		elif left <= 0.0:
			continue
		elif not pn.ends_with("_leg"):
			dmg = minf(dmg, left)  # (a leg takes the blow whole: its size decides whether it comes off)
		if dmg <= 0.0:
			continue
		if scripted:
			take_damage(pn, dmg, "destroyer_part")  # (through the story's floors)
			continue
		# (straight onto the part: take_damage's own knock-downs and its downed branch would cut
		# the blow short halfway through its parts)
		parts[pn] = maxf(left - dmg, _sd_floor(pn, left))
		_leg_hold(pn, left, dmg)
		stress += dmg * 0.45
		if float(parts["torso"]) <= 0.0:
			_die("DESTROYER-CLASS")
			break
		if left > 0.0 and float(parts[pn]) <= 0.0:
			_part_lost(pn)
	if kind == "destroyer_top" and alive and phase == "mech" and not scripted and not undying:  # (THE LEG RIP: DestroyerImpact.rip_chance)
		var nl := DestroyerImpact.near_leg(part, shove, yaw)
		var rc := DestroyerImpact.rip_chance(amount)
		for lg in [[nl, rc], ["r_leg" if nl == "l_leg" else "l_leg", rc * DestroyerImpact.RIP_FAR]]:
			if float(parts.get(lg[0], 0.0)) > 0.0 and randf() < float(lg[1]):
				parts[lg[0]] = 0.0
				_part_lost(lg[0])
	if not alive or phase != "mech":
		_dimpact_log(kind, amount, b, was)
		return
	var lost := 0.0
	for pn in was:
		lost += maxf(float(was[pn]) - float(parts.get(pn, was[pn])), 0.0)
	_hit_call(kind, "hull", lost)
	var fk := "trample" if kind == "destroyer_top" else "ram"  # (run down, or rammed: MechModel's falls)
	if b == 2 and (not scripted or story_tough):
		knock_down("DESTROYER-CLASS", fk, shove)
	elif _legless() and (b >= 1 or (agl < 2.0 and not _lifts_off())) and not scripted:
		knock_down("LEGS")  # (no legs left under it: it can't get up; only a real blow puts it down while it still has lift)
	if not downed:
		if b >= 1:
			stun(DestroyerImpact.stun_time(kind, amount), fk, shove)
		elif pinned and stun_t > 0.0:
			_stun_hit()
	vel = Vector3(vel.x, maxf(vel.y, 0.0), vel.z) * (0.5 if kind == "destroyer_top" else 0.2) + shove
	if fate == 1 and alive and not downed:
		vel.y = minf(vel.y, -12.0)  # (THE THROW, square on: off its jets and into the ground)
		parts["torso"] = maxf(float(parts["torso"]) - (6.0 + 10.0 * amount), _sd_floor("torso", float(parts["torso"])))
	if b >= 1 and alive and not scripted:
		_throw_clear()
	Game.sfx.play("trample", [-6.0, -2.0, 1.0][b], 0.05, pos.distance_to(Game.player.pos))
	_dimpact_log(kind, amount, b, was)


## THROWN CLEAR (the Developer 2026-11-17: "balance it so they die by other deaths ... tank class landing their leap and
## bogging them down"): a TSF the Destroyer-class puts on the ground is flung out to the side of its line, not left
## lying in the charge for the next one to run over. It lands among the small BETA instead: the Tank-class leap on it
## while it tries to get up (Swarm._pounce, pin), and that's what kills a pilot who can't shake them off.
const THROW_CLEAR_V := 30.0  # m/s out of the line (~25-35 m: the ground's drag 45 m/s2, the air's 8)
const THROW_CLEAR_R := 45.0  # m: the Destroyer-class it's thrown off (Swarm.destroyer_moving_nearest)


func _throw_clear() -> void:
	if Game.swarm == null:
		return
	var c: Dictionary = Game.swarm.destroyer_moving_nearest(pos, THROW_CLEAR_R)
	if c.is_empty():
		return
	var f := Vector3(-sin(float(Swarm.byaw(c))), 0, -cos(float(Swarm.byaw(c))))
	var side := Vector3(-f.z, 0, f.x)
	var away := Vector3(pos.x - Swarm.bpos(c).x, 0, pos.z - Swarm.bpos(c).z)
	var out := side * signf(away.dot(side) + 0.001)
	var flat := Vector3(vel.x, 0, vel.z)
	flat -= out * minf(flat.dot(out), 0.0)  # (nothing carried back into its line)
	flat += out * THROW_CLEAR_V
	vel.x = flat.x
	vel.z = flat.z
	if _dz_log or "--dimpactlog" in OS.get_cmdline_user_args():
		LogBatch.out("DIMPACT %s thrown clear of its line (%.0f m/s out)" % [callsign, THROW_CLEAR_V])


func _dimpact_log(kind: String, amount: float, b: int, was: Dictionary) -> void:
	if not ("--dimpact-test" in OS.get_cmdline_user_args() or "--dimpactlog" in OS.get_cmdline_user_args() or (Game.swarm != null and Game.swarm._dlog)):
		return
	var dl := ""
	for pn in ["torso", "head", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump", "l_pintle", "r_pintle"]:
		if parts.has(pn) and float(was[pn]) != float(parts[pn]):
			dl += " %s -%.0f (%.0f)" % [pn, float(was[pn]) - float(parts[pn]), float(parts[pn])]
	LogBatch.out("DIMPACT %s %s at %.1f s:%s -> %s" % [callsign, DestroyerImpact.band_name(kind, amount), _t, dl,
		"KIA (%s)" % cause if not alive else ("DOWN FOR GOOD" if downed else ("FLAT %.1f s" % stun_t if pinned else "ON ITS FEET"))])


## Knocked flat (stun_t): dur s before it can get up; already flat: kept down at least that.
func stun(dur: float, kind := "ram", push := Vector3.ZERO) -> void:
	if downed or not alive or phase != "mech":
		return
	if pinned:
		stun_t = maxf(stun_t, dur)
		return
	stun_t = dur
	_pin_grace = 0.0
	pin(kind, push)
	if not pinned:
		stun_t = 0.0
		return
	_say("hit_%s" % callsign, 0.0)


func _stun_hit() -> void:
	if not alive or phase != "mech" or downed:
		return
	if pinned and stun_t > 0.0:
		stun_t = maxf(stun_t, DestroyerImpact.STUN_HELD)
	elif _stun_rise and _rise_t > 0.0:
		stun(DestroyerImpact.STUN_HELD)


## A Grappler-class swipe or slam (Swarm._grapple_hit): spread over the parts it went through
## (Swarm.grapple_parts); a swipe throws it sideways and staggers it, a slam puts it down.
func _grapple_hit(part: String, k: float, slam: bool) -> void:
	for h in Swarm.grapple_parts(part, k):
		if alive:
			take_damage(String(h[0]), float(h[1]), "grappler_part")
	_grapple_log("SLAM" if slam else "SWIPE %s" % part)
	if not alive or phase != "mech" or scripted:
		return
	if slam:
		knock_down("GRAPPLER-CLASS", "slam")
		return
	var club := Basis(Vector3.UP, yaw) * Vector3(Swarm.swipe_shove(part, k), 0.0, 0.0)
	vel -= Vector3(vel.x, 0.0, vel.z) * Swarm.SWIPE_STAGGER
	vel += club
	if agl < 2.0 and (float(parts["l_leg"]) + float(parts["r_leg"])) / 200.0 < 0.35:
		knock_down("GRAPPLER-CLASS", "swipe", club)


func _grapple_log(what: String) -> void:
	if Game.swarm != null and Game.swarm.grapp_log:
		LogBatch.out("GDMG %s %s -> torso %.0f l_arm %.0f r_arm %.0f head %.0f legs %.0f/%.0f downed %s alive %s" % [callsign, what,
			parts["torso"], parts["l_arm"], parts["r_arm"], parts["head"], parts["l_leg"], parts["r_leg"], downed, alive])


## THE LEG TANKS (PilotMech's rules, the Developer 2026-10-30 / 2026-11-03): a sound leg is left at LEG_FLOOR by any
## blow (crippled, leaking); only one already at its floor comes off. Returns the share of the blow that goes on into the hull.
func _leg_hold(part: String, was: float, amount: float) -> float:
	if not part.ends_with("_leg") or float(parts[part]) >= PilotMech.LEG_FLOOR or was <= PilotMech.LEG_FLOOR:
		return 0.0
	var held := PilotMech.LEG_FLOOR
	var spill := (held - float(parts[part])) * PilotMech.LEG_SPILL
	parts[part] = held
	return spill


## A leg's tank gone with it: its share of what's in the tanks, and the capacity (PilotMech._leg_tank_lost).
func _leg_tank_lost() -> void:
	var c1 := PilotMech.cap_of(parts)
	var c0 := minf(c1 + PilotMech.LEG_TANK, 100.0)
	var before := propellant
	propellant = minf(propellant * c1 / maxf(c0, 1.0), c1)
	LogBatch.out("LEGTANK %s: a leg off, propellant %.0f%% -> %.0f%% (tanks %.0f%%)" % [callsign, before, propellant, c1])


func _part_lost(part: String) -> void:
	if undying and parts.has(part):
		# (a MERC ACE: a part zeroed straight off, a Laser-class's limb shot (KillPressure, LaserNet's chaff), is left at its floor)
		parts[part] = maxf(float(parts[part]), float(PART_MAX.get(part, 100.0)) * UNDYING_FLOOR)
		model.impact(0.6, Vector3.UP)
		_say("hit_%s" % callsign, PART_CALL_GAP)
		return
	if part.ends_with("_leg"):
		_leg_tank_lost()
	stress += 22.0
	var off := {"head": Vector3(0, 16, 0), "l_arm": Vector3(-4, 12, 0), "r_arm": Vector3(4, 12, 0), "l_leg": Vector3(-1.4, 4, 0),
		"r_leg": Vector3(1.4, 4, 0), "l_jump": Vector3(-2.2, 10, 2), "r_jump": Vector3(2.2, 10, 2), "l_pintle": Vector3(-2.4, 15, 2.5), "r_pintle": Vector3(2.4, 15, 2.5)}
	var at := pos + Basis(Vector3.UP, yaw) * (off.get(part, Vector3(0, 10, 0)) as Vector3)
	var real := model.part_world(part)
	if real.is_finite():
		at = real + Game.origin  # where the part really is on the drawn machine
	Game.bombing.explosion(at, 0.12, false)
	Net.send_fx("part", at, Vector3.ZERO)
	_say("hit_%s" % callsign, PART_CALL_GAP)  # (one call for a run of parts: both legs going 6 s apart was two "I'm hit!"s, the Developer 2026-11-03 #2)
	LogBatch.out("PART DESTROYED %s %s" % [callsign, part])
	if float(parts["l_jump"]) <= 0.0 and float(parts["r_jump"]) <= 0.0 and not jump_lost:
		jump_lost = true
		_doom_t = 5.0
		stress += 60.0
		_check_t = 0.2
	elif part in ["l_arm", "r_arm", "l_pintle", "r_pintle"] and _armless() and panic == "" and not scripted and not cornered():
		# Both arms gone (the Developer 2026-10-16): not a reason to blow it up. With a shoulder cannon
		# left it fights on with that (_shoot: the cannons on everything); with nothing, it pulls out.
		if _panic_log:
			LogBatch.out("PANICLOG %s lost its arms (%s): %s" % [callsign, part, "fights on with the shoulder cannons" if _armed() else "nothing to shoot with: retreat"])
		if not _armed():
			start_panic("retreat")


## Force a part to nothing (tests).
func break_part(part: String) -> void:
	if part == "legs":
		break_part("l_leg")
		break_part("r_leg")
	elif part == "jump":
		break_part("l_jump")
		break_part("r_jump")
	elif parts.has(part) and float(parts[part]) > 0.0:
		take_damage(part, float(parts[part]), "test")
		if part.ends_with("_leg") and float(parts[part]) > 0.0 and alive:
			take_damage(part, float(parts[part]), "test")  # (a sound leg holds at LEG_FLOOR: the second blow takes it)


## A Tank-class's leap landed on it (Swarm._pounce; see PilotMech.pounce_impact): the model
## lurches from the side it hit, a long fast leap shoves it a little, a pile at once staggers it.
func pounce_impact(shove: Vector3, k: float, _n: int, stagger: bool, at: Vector3) -> void:
	if not alive or phase != "mech":
		return
	var local := Basis(Vector3.UP, yaw).inverse() * (at - pos - Vector3(0, 8.0, 0)).normalized()
	model.impact(0.4 + 0.6 * k, local)
	stress += 2.0 + 4.0 * k
	if downed or pinned:
		return
	vel += shove
	if stagger:
		vel -= Vector3(vel.x, 0.0, vel.z) * 0.3
		model.impact(0.8, local)


func set_latched(n: int, parts := PackedByteArray()) -> void:
	if _immortal or undying:
		n = 0  # (tests: --wing-immortal, nothing holds on; a MERC ACE shakes them all off)
	cling_spots = []
	for i in n:
		cling_spots.append(Swarm.CLING_PARTS[clampi(int(parts[i]), 0, Swarm.CLING_PARTS.size() - 1)] if i < parts.size() else "torso")
	if _pod_flying():
		# (ONE FATE, the Developer's LASERJAGD report 2026-10-25 #5, "she ejected but also got eaten": the swarm latched
		# onto her slot the tick after the eject, the pod still on its rails over the hulk, and she was "caught" in the
		# air, the eject call and the scream together. Nothing reaches a pod in flight: what grabbed at it falls off.)
		if n > 0 and Game.swarm != null:
			Game.swarm.call_deferred("shake_off", slot, 99)
		return
	if phase != "mech" and n > latched:
		latched = n  # (on the pod: what's at it, as THE BARK CONTEXT counts them, BarkContext.eaters)
		eaten("tank")
		return
	_max_latched = maxi(_max_latched, n)
	if n == 0 and latched > 0:
		if _max_latched >= 2:
			_say("thanks_%s" % callsign, 30.0)
		_max_latched = 0
		_onme_n = 0
		if Game.radio != null:
			# (clear: a "get them off me!" still waiting its turn would come with nothing on her)
			var oid := "onme_%s" % callsign
			Game.radio.queue = Game.radio.queue.filter(func(q): return String(q[0]) != oid)
	var prev := latched
	latched = n
	model.set_clingers(n, parts, Game.swarm.latched_seeds(slot) if Game.swarm != null else PackedFloat32Array())
	if n > prev and not downed and alive and phase == "mech" and (not scripted or (story_hurt and story_tough)):
		if n >= PilotMech.SWAMP_N and story_hurt and (_t - _swamp_at < SWAMP_GAP or Time.get_ticks_msec() * 0.001 - _flight_swamp_t < SWAMP_FLIGHT_GAP):
			# A story rookie knocked about (flight_hurt): swamped and dragged over now and then, not wholesale (the
			# Developer 2026-10-18, the depot: "everyone is downed by tank class"): between, they fight their way
			# out from under them, thrashing half of them off.
			Game.swarm.shake_off.call_deferred(slot, n - PilotMech.SWAMP_N / 2)
			_swamp_thrash += 1
		elif n >= PilotMech.SWAMP_N:
			if story_hurt:
				_swamp_at = _t
				_flight_swamp_t = Time.get_ticks_msec() * 0.001
			knock_down("SWAMPED")  # too many at once: dragged over for good
		elif not pinned and agl < PilotMech.PIN_AGL and randf() < PilotMech.pin_chance(prev):
			pin()
	if pinned and n <= PilotMech.PIN_FREE and stun_t <= 0.0:
		_unpin()


## Dragged down under the clingers (not the lethal knock-down: see pinned).
func pin(kind := "pounce", push := Vector3.ZERO) -> void:
	if pinned or downed or not alive or phase != "mech" or _pin_grace > 0.0:
		return
	pinned = true
	DeathLog.note(self, "PINNED (%s)" % kind)
	_flat_stun = stun_t > 0.0
	_rise_t = 0.0
	_struggle_t = randf_range(1.0, 1.8)
	noe = false
	vel = Vector3(vel.x * 0.3, minf(vel.y, 0.0), vel.z * 0.3)
	model.knock_down(kind, _from_model(push), false)  # (by cause: MechModel.DOWN_SEQ)
	model.throttle = 0.0
	model.thrust_dir = Vector3.ZERO
	stress += 30.0
	if stun_t > 0.0:
		LogBatch.out("FLAT %s (%.1f s)" % [callsign, stun_t])  # (a Destroyer-class's blow: stun)
		return
	Game.sfx.play("trample", -8.0, 0.05, pos.distance_to(Game.player.pos))
	_said.erase("onme_%s" % callsign)
	_say("onme_%s" % callsign, 0.0)  # "They're on me! Somebody shoot them off!"
	LogBatch.out("PINNED %s (%d on the hull)" % [callsign, latched])


func _unpin() -> void:
	if not pinned or stun_t > 0.0:
		return
	_stun_rise = _flat_stun
	pinned = false
	_rise_t = PilotMech.PIN_RISE
	_pin_grace = PilotMech.PIN_GRACE + PilotMech.PIN_RISE
	model.fallen = false  # (the model eases itself back upright)
	LogBatch.out("UNPINNED %s (%d left on)" % [callsign, latched])


## Pinned: lying under them, heaving now and then to throw one off; or getting back up.
func _update_pinned(dt: float) -> void:
	var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
	var fr := 45.0 if pos.y - ground < 0.5 else 8.0  # (thrown: through the air until it lands)
	vel.x = move_toward(vel.x, 0.0, fr * dt)
	vel.z = move_toward(vel.z, 0.0, fr * dt)
	vel.y -= 11.0 * dt
	pos += vel * dt
	if pos.y <= ground:
		pos.y = ground
		vel.y = 0.0
	agl = pos.y - ground
	if pinned and stun_t > 0.0:
		stun_t = maxf(stun_t - dt, 0.0)
		if stun_t <= 0.0:
			if _legless() and not scripted and _thrust() <= 0.0:
				knock_down("LEGS")  # (nothing to stand up on, and nothing to lift it)
				return
			if latched <= PilotMech.PIN_FREE:
				_unpin()  # (clear: up it gets)
			else:
				_flat_stun = false  # (under them now: pinned, by their rules)
	if pinned:
		_struggle_t -= dt
		if _struggle_t <= 0.0:
			_struggle_t = randf_range(1.0, 1.6)
			if randf() < PilotMech.STRUGGLE_P:
				Game.swarm.shake_off(slot, 1)
		if stun_t <= 0.0 and latched > 0 and _t - float(_said.get("onme_%s" % callsign, -1000.0)) > 12.0:
			_say("onme_%s" % callsign, 0.0)  # (still under them: again)
	else:
		_rise_t -= dt
		if _rise_t <= 0.0:
			_stun_rise = false
			_dz_rise_out()
	model.broken = PilotMech.mask_of(parts)
	position = pos
	basis = MechModel.ground_basis(yaw, Terrain.normal(pos.x, pos.z), model.lie_weight())


## Where a shove (world, flat) came from in the model's frame (MechModel.fall_from).
func _from_model(push: Vector3) -> Vector3:
	return Basis(Vector3.UP, yaw).inverse() * -Vector3(push.x, 0.0, push.z)


## Knocked over: it lies on its side, the BETA swarm it, and the pilot decides what to do.
func knock_down(why: String, kind := "", push := Vector3.ZERO) -> void:
	if downed or not alive or phase != "mech":
		return
	if undying:
		stun(UNDYING_DOWN_T, kind if kind != "" else MechModel.fall_kind_for(why), push)  # (a MERC ACE: flat a moment, then up)
		return
	if melee != null:
		melee._stat("knocked")  # (the melee tests: knock-downs by pilot)
	downed = true
	CharMemory.went_down(slot)
	DeathLog.note(self, "KNOCKED DOWN (%s %s)" % [why, kind])
	pinned = false
	stun_t = 0.0
	_stun_rise = false
	_rise_t = 0.0
	_dz_dash = 0.0  # (a dash cut short by the fall doesn't resume when it's up)
	_hd_stop()
	_dz_rising = 0.0
	_breach = LastResort.BREACH_TIME * randf_range(0.8, 1.0)
	noe = false
	model.fall_kind = kind if kind != "" else MechModel.fall_kind_for(why)
	model.fall_from = _from_model(push)
	model.down_lethal = true
	if model.fallen:
		model.fallen = false  # (pinned, then swamped: it goes over again, for good)
		model.fallen = true
	else:
		model.knock_down(model.fall_kind, model.fall_from, true)
	vel = Vector3.ZERO
	model.throttle = 0.0
	model.thrust_dir = Vector3.ZERO
	stress += 50.0
	if not scripted:  # over onto a shoulder: the pintle there takes the fall
		var pn := "l_pintle" if randf() < 0.5 else "r_pintle"
		var pw := float(parts[pn])
		parts[pn] = maxf(pw - PilotMech.PINTLE_ROLL - randf() * PilotMech.PINTLE_ROLL_RND, 0.0)
		if pw > 0.0 and float(parts[pn]) <= 0.0:
			_part_lost(pn)
	Game.sfx.play("trample", -2.0, 0.05, pos.distance_to(Game.player.pos))
	# Once per DOWN_CALL_GAP: a tough story pilot run down again and again (Story Mission 2's
	# intercept: 117 downs in 160 s) shouted it every time, each call cutting the last one off.
	var said0 := float(_said.get("downed_%s" % callsign, -100.0))
	_say("downed_%s" % callsign, DOWN_CALL_GAP)
	_down_gap = randf_range(DOWN_REPEAT_MIN, DOWN_REPEAT_MAX)
	_down_next = _t + _down_gap
	if _dc_log:
		_dc["downings"] = int(_dc["downings"]) + 1
		_dc["n"] = 0
		_dc["at"] = _t
		if float(_said.get("downed_%s" % callsign, -100.0)) != said0:
			_dc_count(true)
	if not down_fatal:  # (a pilot the story is killing: Story._deaths_react does the flight's reaction when they're gone)
		_say("react_down_%s" % callsign, DOWN_CALL_GAP)
	LogBatch.out("DOWNED %s (%s)" % [callsign, why])
	if _dz_log and why == "DESTROYER-CLASS":
		LogBatch.out("WINGDODGE t=%.1f %s RUN DOWN agl %.1f near %s dash %.2f cd %.2f shift %.0f seen %d fight %s latched %d expose %.2f" % [_t, callsign,
			agl, _destroyer_near, _dz_dash, _dz_dash_cd, _dz_shift.length(), _dz_seen.size(), _fight, latched, _expose_t])
	_decide_t = 1.0  # (down: waiting on the breach to decide, _update_downed; calling for help meanwhile)
	_clear_t = 0.0
	_down_at = _t
	_bail_rolled = false
	_jam_t = -1.0
	_jam_n = 0


func _clear_up(dt: float) -> bool:
	if down_fatal or breach_line != "" or stay_down or test_rate > 0.0 or panic != "" or story_tough or _clear_off:
		return false
	_clear_chk -= dt
	if _clear_chk > 0.0:
		if _clear_t > 0.0:
			_clear_t += dt
		return false
	_clear_chk = 0.4
	var clear: bool = latched == 0 and _crew == Vector2i.ZERO and (Game.swarm == null or Game.swarm.nearest_active(pos, HURT_CLEAR_R).is_empty())
	if not clear:
		_clear_t = 0.0
		return false
	_clear_t += 0.4
	if _clear_t < CLEAR_UP_T * float(sk["react"]):
		return false
	_clear_t = 0.0
	if _legless():
		LogBatch.out("CLEAR %s: nothing on it, no legs to stand on: bails out" % callsign)
		start_panic("bail", true)
		return true
	LogBatch.out("CLEAR %s: nothing on it, up again (%.1f s down)" % [callsign, _t - _down_at])
	_tough_up()
	return true
func _last_resort_roll() -> void:
	var pers := String(PilotGen.member_for_slot(slot).get("pers", "steady"))
	var will := float(SD_WILL.get(pers, 0.5))
	var mate_close: bool = Game.player != null and Game.player.alive and (Game.player.pos as Vector3).distance_to(pos) < LastResort.SD_RADIUS
	for w in Game.wing:
		if is_instance_valid(w) and w != self and w.alive and (w.pos as Vector3).distance_to(pos) < LastResort.SD_RADIUS:
			mate_close = true
	if mate_close and pers != "hothead":
		will *= 0.5
	var r := randf()
	LogBatch.out("LAST RESORT %s (%s): will %.2f%s, roll %.2f" % [callsign, pers, will, " (a mate in the blast)" if mate_close else "", r])
	if r < will:
		start_panic("sdeject" if pers != "hothead" and randf() < SD_EJECT_SHARE else "sd")  # (the pod rarely: SD_EJECT_SHARE)
	# (else they hold on and hope: the breach takes them)


## The hatch still opens: bail out in the pod (the machine left to them), or sit tight for the wing.
func _bail_roll() -> void:
	var pers := String(PilotGen.member_for_slot(slot).get("pers", "steady"))
	var bail := 1.0 if force_jams > 0 else float(SD_BAIL.get(pers, 0.4))  # (tests: a forced jam is a pull that jams)
	var b := randf()
	var h := LastResort.hatch_integrity(float(parts["torso"]), _breach)
	var works := force_jams <= 0 and LastResort.eject_works(h)
	force_jams = maxi(force_jams - 1, 0)
	LogBatch.out("BAIL %s (%s): chance %.2f, roll %.2f -> %s" % [callsign, pers, bail, b, ("out" if works else "tries: the hatch jams (%d%%), stuck" % roundi(h * 100.0)) if b < bail else "waits to be saved"])
	if b < bail and works:
		start_panic("bail")
	elif b < bail:
		_jammed()


func _jammed() -> void:
	_jam_n += 1
	if _jam_n == 1:
		_say("jam_%s" % callsign, 0.0)
		_say("react_down_%s" % callsign, 8.0)  # (not again if the downing's own answer only just went out)
	_jam_t = JAM_RETRY + randf() * 2.0 if _jam_n < JAM_TRIES else -1.0
	if _jam_n == 1 and _jam_t > 0.0 and Game.radio:
		_jam_t = maxf(_jam_t, Game.radio.line_length("jam_%s" % callsign) + 0.5)  # (the next pull after the cry, not over it)


func _jam_tick(dt: float) -> void:
	if _jam_t <= 0.0:
		return
	_jam_t -= dt
	if _jam_t > 0.0:
		return
	_jam_t = -1.0
	if panic != "" or not downed or _breach <= LastResort.BREACH_TIME * SD_RESORT_HATCH:
		return  # (up, gone, or the hatch too far gone: the last resort's call now)
	var h := LastResort.hatch_integrity(float(parts["torso"]), _breach)
	var works := force_jams <= 0 and LastResort.eject_works(h)
	force_jams = maxi(force_jams - 1, 0)
	LogBatch.out("BAIL %s: pulls again (#%d), hatch %d%% -> %s" % [callsign, _jam_n + 1, roundi(h * 100.0), "out" if works else "jams again"])
	if works:
		start_panic("bail")
	else:
		_jammed()


## Still down: "I'm down!" again, DOWN_REPEAT_MIN..MAX s after the last one went out on the air, if
## nobody's with them and theirs isn't still on the air or waiting in the queue.
func _down_repeat() -> void:
	if _t < _down_next:
		return
	var id := "downed_%s" % callsign
	var aired := INF
	if Game.radio != null:
		if Game.radio.playing(id):
			return  # (the last one's still on the air or queued: no second behind it)
		aired = Game.radio.t - float(Game.radio.started.get(id, -1000.0))
		if aired < _down_gap:
			_down_next = _t + (_down_gap - aired)  # (it aired late, behind the queue: the gap from then)
			return
	if _down_attended():
		_down_next = _t + 3.0  # (seen to: quiet; looked at again in a moment)
		return
	var said0 := float(_said.get(id, -100.0))
	_say(id, 0.0)
	_down_gap = randf_range(DOWN_REPEAT_MIN, DOWN_REPEAT_MAX)
	_down_next = _t + _down_gap
	if _dc_log and float(_said.get(id, -100.0)) != said0:
		_dc["aired_gap"] = minf(float(_dc["aired_gap"]), aired)
		_dc_count(false)


## A mate up and in their machine within DOWN_ATTEND_R: the player, or a wingmate.
func _down_attended() -> bool:
	var mates: Array = [Game.player] + Game.wing
	for w in mates:
		if w == null or not is_instance_valid(w) or w == self or not w.alive or String(w.get("phase")) != "mech" or w.get("downed") == true:
			continue
		if (w.pos as Vector3).distance_to(pos) < DOWN_ATTEND_R:
			return true
	return false


## (--downcall-log) one "I'm down!" said: counted against its downing.
func _dc_count(first: bool) -> void:
	_dc["calls"] = int(_dc["calls"]) + 1
	_dc["n"] = int(_dc["n"]) + 1
	_dc["most"] = maxi(int(_dc["most"]), int(_dc["n"]))
	var since: float = _t - float(_dc.get("last", -1000.0))
	if not first:
		_dc["gap"] = minf(float(_dc["gap"]), since)
	_dc["last"] = _t
	LogBatch.out("DOWNCALL %s %s at %.1f s (downing %d, call %d, %.1f s down)" % [callsign, "down" if first else "repeat", _t, int(_dc["downings"]), int(_dc["n"]), _t - float(_dc["at"])])


func _hurt_call_ok(id: String) -> bool:
	if _ep_n >= 2:
		return false
	if _ep_n == 1 and (_t - _ep_t < HURT_REPEAT or (Game.radio and (not Game.radio.current.is_empty() or not Game.radio.queue.is_empty()))):
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - _flight_call_t < FLIGHT_CALL_GAP or id == _flight_call_last:
		return false
	_ep_n += 1
	_ep_t = _t
	_flight_call_t = now
	_flight_call_last = id
	return true


## A tough story pilot gets back up: what's on it thrown off, upright again.
func _tough_up() -> void:
	_tough_down = 0.0
	if latched > 0:
		Game.swarm.shake_off(slot, latched)
	downed = false
	_breach = -1.0
	_rise_t = PilotMech.PIN_RISE
	_pin_grace = PilotMech.PIN_GRACE + PilotMech.PIN_RISE
	model.down_lethal = false
	model.fallen = false  # (the model eases itself back upright)
	LogBatch.out("UP AGAIN %s" % callsign)


func _update_downed(dt: float) -> void:
	var hq := Hitch.ts()  # (--cpuprof / --hitchsub: wing.dn.* sub-sections of wing.downed)
	var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
	vel.y -= 11.0 * dt
	pos.y = maxf(pos.y + vel.y * dt, ground)
	if pos.y <= ground:
		vel.y = 0.0
	agl = pos.y - ground
	if _decide_t > 0.0:
		# (the Developer 2026-10-15: the self-destruct is the "about to be breached" resort, not the first
		# thing a downed pilot does): down, they call for help, again and again; only once the hatch is
		# nearly through (SD_RESORT_HATCH of its seconds left) do they decide, by who they are.
		if panic == "" and _end_t < 0.0 and not scripted:
			_down_repeat()  # (still down, alone: calling for help again, now and then)
			var armour_gone := float(parts["torso"]) <= LastResort.torso_floor() + 0.5 or test_rate > 0.0
			# Bail out, or sit tight and wait to be saved: their call once the chest armour's gone and the
			# hatch is next (the Developer 2026-10-15); past BAIL_HATCH of it the hatch is too far gone to
			# open (no bail any more); at SD_RESORT_HATCH the self-destruct is the last thing left.
			if armour_gone and not _bail_rolled and _breach > LastResort.BREACH_TIME * BAIL_HATCH:
				_bail_rolled = true
				_bail_roll()
			_jam_tick(dt)
			if armour_gone and _breach <= LastResort.BREACH_TIME * SD_RESORT_HATCH:
				_decide_t = -1.0
				_last_resort_roll()
	hq = Hitch.lap2("wing.dn.decide", hq)
	if story_tough and _end_t < 0.0 and breach_line == "":
		_tough_down += dt
		# Up after 4 s, but not into a Destroyer charge: stay flat while one is coming over (up to 10 s).
		# (Story Mission 2's intercept: up at 4 s in the stream, run down again at once, 117 times.)
		# (and not up into one wheeling round over it at a crawl, either: Swarm.destroyer_lanes, and
		# up to DZ_DOWN_MAX s while any is milling about on top of it; Story Mission 2: up at 10 s
		# under the herd's stragglers, run down again as the rise ended, every 11.7 s)
		# (the Destroyer-class checks walk the swarm: only once it could get up (4 s), and 4 times a second, not every
		# tick from the moment it's down: perf 2026-10-27, a tough wing knocked down in a 1,700 herd, 8-17 ms ticks)
		var up_now := false
		if _tough_down >= 4.0:
			_tough_chk -= dt
			if _tough_chk <= 0.0:
				_tough_chk = 0.25
				var dz_wait: bool = dz_on and (not Game.swarm.destroyer_lanes(pos, 2.5, 26.0).is_empty() or Game.swarm.destroyer_moving_near(pos, 40.0))
				up_now = _tough_down >= (DZ_DOWN_MAX if dz_wait else 10.0) or not (Game.swarm.destroyer_charging(pos) or dz_wait)
		if story_hurt:
			up_now = _tough_down >= HURT_UP_MAX
			_hurt_chk -= dt
			if _hurt_chk <= 0.0 and _tough_down >= HURT_UP_MIN:
				_hurt_chk = 0.4
				if latched == 0 and Game.swarm.nearest_active(pos, HURT_CLEAR_R).is_empty():
					up_now = true
					_thanks_due = _tough_down > 5.0  # (said once it's up: the routine-chatter gate is shut while down)
			if not up_now:
				_down_repeat()  # (still down: again, now and then)
		hq = Hitch.lap2("wing.dn.tough", hq)
		if up_now:
			var hu := Hitch.ts()
			_tough_up()
			Hitch.lap_s("wing.tough_up", hu)
			hq = Hitch.ts()
	elif _end_t < 0.0 and _sd_t <= 0.0:
		if _clear_up(dt):
			return
		# (the chest armour, then the hatch, by the crew at the cockpit: LastResort.breach_work)
		_crew_t -= dt
		if _crew_t <= 0.0:
			_crew_t = 0.5
			_crew = LastResort.breach_crew(cling_spots, pos)
		_breach = _breach - dt * test_rate if test_rate > 0.0 else LastResort.breach_work(parts, _breach, _crew, dt)
		var sol: bool = _breach <= 0.0 and breach_line == "" and not scripted and SoldierInCam.inst != null \
			and BreachScene.pick_kind(self) == "soldier"
		if sol:
			# A Soldier-class at the hatch: it squeezes in after them (SoldierInCam: their cockpit
			# camera's inset). On the open mic their own plea, cut by their scream as it pulls them
			# into its mouth (BreachScene.soldier_lines: the scene runs to the scream's cut), else
			# the generic pool's screams.
			var own := BreachScene.soldier_lines(callsign)
			_end_t = float(own["dur"]) if not own.is_empty() else CockpitDeath.SOLDIER_T
			_end_cause = "BREACHED"
			if not own.is_empty():
				BreachScene.say_scream(callsign, own["drag"])
			BreachScene.begin(self, _end_t, "soldier", true, false)
			LogBatch.out("BREACHED %s (a Soldier-class squeezes in)" % callsign)
		elif _breach <= 0.0:
			# The hatch torn open and the pilot dragged out (BreachScene), their open mic
			# screaming until the bite cuts it off.
			var scream := breach_line if breach_line != "" else BreachScene.scream_for(callsign)
			_end_t = _cut(scream, 2.0, 9.0)
			if scream.ends_with("_drag") and breach_line == "" and Game.radio:
				_end_t = BreachScene.length_for(BreachScene.scream_length(callsign, scream))
			if breach_cut > 0.0 and Game.radio:
				_end_t = maxf(Game.radio.line_length(scream) * breach_cut, 1.0)
			_end_cause = "BREACHED"
			if scream.ends_with("_drag"):
				BreachScene.say_scream(callsign, scream)  # (a generated pilot: their own voice, never the slot's Zero wing take)
			else:
				_say(scream, 0.0)
			BreachScene.begin(self, _end_t, "", true, breach_line == "")
			LogBatch.out("BREACHED %s" % callsign)
	hq = Hitch.lap2("wing.dn.breach", hq)
	model.broken = PilotMech.mask_of(parts)
	position = pos
	basis = MechModel.ground_basis(yaw, Terrain.normal(pos.x, pos.z), model.lie_weight())  # (lying along the slope)
	Hitch.lap_s("wing.dn.pose", hq)


func clinger_points() -> Array:
	return model.clinger_points() if alive and phase == "mech" else []


## The self-destruct is set (_sd_t counting down, still in the machine): nothing but the blast
## ends it (the player's rule, PilotMech.sd_hold). Every hit lands, no part goes under 1%.
func _sd_holding() -> bool:
	return _sd_t > 0.0 and phase == "mech"


## The least a hit can leave `part` at (was: what it had): 0, or 1% of it while the countdown runs.
func _sd_floor(part: String, was: float) -> float:
	if undying and was > 0.0:
		return minf(was, float(PART_MAX.get(part, 100.0)) * UNDYING_FLOOR)  # (a MERC ACE: scarred, never through)
	if not _sd_holding() or was <= 0.0:
		return 0.0
	return minf(was, float(PART_MAX.get(part, 100.0)) * PilotMech.SD_FLOOR)


## The machine is lost with the pilot inside.
func _die(why := "OVERRUN") -> void:
	if not alive:
		return
	if _sd_holding() and why != "SELF-DESTRUCT":
		return  # (armed: the countdown finishes it, nothing else)
	if (_immortal or undying) and why != "TEST":
		return  # (tests: --wing-immortal, a run nobody in the AI wing is lost on but to a --kia; a MERC ACE is never lost)
	why = DeathCause.normalize(why)
	DeathLog.died(self, why)
	alive = false
	cause = why
	latched = 0
	_sd_t = -1.0
	_doom_t = -1.0
	_mech_dead = true
	var airborne := phase == "mech" and agl > 3.0 and why == "LASER STRIKE"
	var h0 := Hitch.t()
	if phase == "mech":
		model.wreck(not airborne)
	Hitch.lap("wing.die.wreck", h0)
	if airborne:
		vel *= 0.7  # shot out of the sky: the burning hulk carries on, falling (update())
	else:
		vel = Vector3.ZERO
		if phase == "mech":
			pos.y = maxf(pos.y, Terrain.height(pos.x, pos.z))
			position = pos
			basis = MechModel.ground_basis(yaw, Terrain.normal(pos.x, pos.z), 1.0)  # the wreck lies along the slope
	h0 = Hitch.t()
	radio_call.emit("down_%s" % callsign)
	Hitch.lap("wing.die.radio", h0)
	if _dz_log:
		LogBatch.out("WINGDODGE t=%.1f %s KIA (%s)%s" % [_t, callsign, why, " (was down)" if downed else ""])
	h0 = Hitch.t()
	died.emit(slot, why)
	Hitch.lap("wing.die.died", h0)


## The pilot dies out of the machine (eaten, bombed).
func _pilot_die(why: String) -> void:
	if not alive or _immortal or undying:
		return
	why = DeathCause.normalize(why)
	DeathLog.died(self, why)
	alive = false
	cause = why
	if _figure:
		_figure.rotation = Vector3(0, 0, PI * 0.5)  # what's left lies in the dirt
		_figure.position.y = 0.2
		_figure.set("anim", "dead")
	radio_call.emit("down_%s" % callsign)
	died.emit(slot, why)


## The machine goes up: self-destruct (big) or a jump-unit-less wreck hitting home.
func _detonate(big: bool) -> void:
	_sd_t = -1.0
	_doom_t = -1.0
	if _mech_dead:
		return
	_mech_dead = true
	var at := pos if phase == "mech" else _mech_pos
	var h0 := Hitch.t()
	Game.last_resort.blast(at, LastResort.SD_RADIUS if big else 30.0, slot, 1.0 if big else 0.55)
	Hitch.lap("wing.sd.blast", h0)
	if phase == "mech":
		_die("SELF-DESTRUCT" if big else "JUMP UNIT LOST")
	else:
		model.wreck()


## Blow the cockpit block out of the back: the machine stays where it is (the model is left
## behind in the world), the pod flies.
func _eject() -> void:
	_mech_pos = pos
	_eject_from = pos
	_hulk_v = vel if EjectPod.hulk_airborne(pos) else Vector3.INF  # (ejected in the air: the machine falls, _hulk_fall)
	phase = "pod"
	panic = "sdeject"
	Game.swarm.shake_off(slot, 99)
	latched = 0
	model.set_clingers(0)
	downed = false
	pinned = false
	_rise_t = 0.0
	var keep := model.global_transform
	remove_child(model)
	get_parent().add_child(model)
	model.global_transform = keep
	_hulk_off = model.position - _mech_pos
	model.throttle = 0.0
	# EJECTION v2 (the Developer 2026-10-22): out of the back on the machine's own rails, the low flat arc RANGE m
	# back (EjectPod.plan, as the player's); the door blown off at its beat.
	var inv := (get_parent() as Node3D).global_transform.affine_inverse()
	var bx: Transform3D = inv * model.block_xform()
	var back := Vector3(bx.basis.z.x, 0.0, bx.basis.z.z)
	if back.length() < 0.3:
		back = Basis(Vector3.UP, yaw).z  # behind the machine
	var burn := 1.0 if float(parts.get("back", 1.0)) > 0.0 else 0.6
	_eject_plan = EjectPod.plan(bx.origin, bx.basis, _mech_pos, back, burn)
	_eject_t = 0.0
	pos = bx.origin
	vel = Vector3.ZERO
	model.show_block(false)
	var ep := EjectPod.make(bx.basis)
	_pod = ep
	add_child(ep)
	var mdl := model
	var wr := get_parent() as Node3D
	ep.beat.connect(func(nm: String) -> void:
		if nm == "door" and is_instance_valid(mdl):
			mdl.blow_back_panel(wr))
	_figure = LastResort.figure_node(PilotFigure.look_of(self))
	_figure.set("footsteps", true)
	_figure.visible = false
	add_child(_figure)
	LogBatch.out("EJECT %s from %s (rear exit, burn %.1f, block %.1f m up, rails e %s, back %s)" % [callsign, _mech_pos.round(), burn, bx.origin.y - Terrain.height(bx.origin.x, bx.origin.z),
		(_eject_plan["e"] as Vector3).snapped(Vector3.ONE * 0.01), (_eject_plan["back"] as Vector3).snapped(Vector3.ONE * 0.01)])


## In the pod (ballistic, then sat in the dirt), then on foot: walk away from the BETA, slowly.
## The machine left in the air falls (EjectPod.hulk_step): on its feet, or over on a hard landing.
func _hulk_fall(dt: float) -> void:
	var r := EjectPod.hulk_step(_mech_pos, _hulk_v, dt)
	var v0 := _hulk_v
	_mech_pos = r[0]
	_hulk_v = r[1]
	if is_instance_valid(model):
		model.position = _mech_pos + _hulk_off
	if not r[2]:
		return
	_hulk_v = Vector3.INF
	if is_instance_valid(model):
		model.basis = EjectPod.yaw_basis(model.basis)
		model.grounded = true
		if EjectPod.hulk_hard(v0) and not _mech_dead:
			model.knock_down("crash", Vector3.ZERO, false)


func _update_out(dt: float) -> void:
	if _hulk_v != Vector3.INF:
		_hulk_fall(dt)
	var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
	if phase == "foot" and (pod_saved or carried_by != null):
		if pod_saved:
			vel = Vector3.ZERO
		agl = pos.y - EjectPod._floor(pos)
		position = pos
		return  # (in a hand, or set down safe: they stay put)
	if phase == "pod" and (pod_saved or carried_by != null):
		if _pod != null and is_instance_valid(_pod):
			(_pod as EjectPod).landed = pod_saved  # (in a hand: off its airbags; set down: on them)
		agl = pos.y - EjectPod._floor(pos)
		position = pos
		return  # (THE POD CARRY: in a hand, PodCarry moves it; delivered, it sits there, its pilot saved)
	if phase == "pod" and _land_t < 0.0 and _eject_plan.has("drop"):
		vel.y -= EjectPod.G * dt  # (dropped from a hand: it falls, the airbags take it)
		pos += vel * dt
		if pos.y <= ground + EjectPod.REST_H:
			pos.y = ground + EjectPod.REST_H
			vel = Vector3.ZERO
			_land_t = 0.0
			_eject_plan.erase("drop")
			if _pod != null and is_instance_valid(_pod):
				(_pod as EjectPod).landed = true
		agl = pos.y - EjectPod._floor(pos)
		position = pos
		return
	if phase == "pod":
		if _land_t < 0.0:
			_eject_t += dt
			var st := EjectPod.state(_eject_plan, _eject_t)
			pos = st[0]
			vel = st[1]
			(_pod as EjectPod).t = _eject_t
			if EjectPod.down(pos, _eject_t):
				pos.y = EjectPod._floor(pos) + EjectPod.REST_H
				vel = Vector3.ZERO
				_land_t = 0.0
				(_pod as EjectPod).landed = true
				LogBatch.out("POD LANDED %s, %d m from the mech" % [callsign, Vector2(pos.x - _mech_pos.x, pos.z - _mech_pos.z).length()])
				var rng := Vector2(pos.x - _eject_from.x, pos.z - _eject_from.z).length()  # (from the J, as planned: an air eject's hulk falls on and drifts, regress 2026-11-23 "113 / 135 m back")
				LogBatch.out("EJECTV2 WING %s %s: landed %.1f m back (SD radius %.0f)" % [callsign, "PASS" if rng >= 85.0 and rng <= 95.0 else "FAIL", rng, LastResort.SD_RADIUS])
		else:
			_land_t += dt
			if _land_t > LastResort.POD_WAIT + 0.6 and _end_t < 0.0 and not _pod_wait():  # (not while they're being dragged out of it)
				phase = "foot"
				_pod.reparent(get_parent())  # the empty pod stays where it landed
				_figure.visible = true
				pos.y = ground
	else:
		# On foot: away from whatever's nearest, very slowly.
		var c: Dictionary = Game.swarm.nearest_active(pos, 300.0)
		var dir := Vector3(-sin(yaw), 0, -cos(yaw))
		if not c.is_empty():
			dir = Vector3(pos.x - Swarm.bpos(c).x, 0, pos.z - Swarm.bpos(c).z).normalized()
		vel = dir * PilotMech.FOOT_WALK
		if Terrain.interior == null or not Terrain.interior.ray(pos + Vector3.UP * 1.5, pos + Vector3.UP * 1.5 + dir * 3.0).is_finite():
			pos += vel * dt  # (inside a Hive: not into its rock)
		pos.y = EjectPod._floor(pos)
		yaw = atan2(-dir.x, -dir.z)
	agl = pos.y - EjectPod._floor(pos)
	position = pos
	rotation = Vector3(0, yaw, 0)


## sure: a story's own scripted laser death: no shield takes it (LaserNet.fire_at_wingman).
func lasered(from := Vector3.INF, heavy := false, sure := false) -> void:
	if not alive or _end_t >= 0.0 or _immortal:
		return
	if not sure and shield != null and shield.laser_block(from, heavy):
		return  # (THE LASER BLOCK: its raised Type-92 took it and melted)
	if not sure and ShieldBlock.cover_laser(self, pos, from, heavy):
		return  # (COVERED: another machine's raised Type-92 in the way took it)
	if _sd_holding():
		stress += 20.0  # (armed: the beam scorches it, the countdown still finishes it)
		model.impact(1.0, Vector3.UP)
		return
	if undying:
		# (a MERC ACE: the beam burns the hull down to its floor at worst, the machine flies on)
		var was := float(parts["torso"])
		parts["torso"] = maxf(was - UNDYING_LASER, _sd_floor("torso", was))
		stress += 20.0
		model.impact(1.0, Vector3.UP)
		_hit_call("laser", "torso", was - float(parts["torso"]))
		return
	_end_t = 0.35  # BWAAAA*kaboom*: it goes up as the beam's burn ends, the scream cut off
	_end_cause = "LASER STRIKE"
	_lk = phase == "mech" and LaserKill.struck(slot, model, from, heavy, _end_t) >= 0
	_say("lasered_%s" % callsign, 0.0)
	LogBatch.out("LASERED %s" % callsign)


## A story death: `line` goes out (a scream), and inside its last breath the machine is gone
## (cause GRAPPLER-CLASS / DESTROYER-CLASS: caved in and up in flames).
func story_end(cause: String, line: String, lo := 0.8, hi := 3.0) -> void:
	if not alive or _end_t >= 0.0 or undying:
		return
	_end_t = _cut(line, lo, hi) if line != "" else lo
	_end_cause = cause
	if line != "":
		_say(line, 0.0)
	LogBatch.out("STORY END %s (%s)" % [callsign, cause])


## Standing on the apron: feet on the ground, upright, idle.
func _park(dt: float) -> void:
	if not park_drive.is_empty():
		# (moved by the hangar's catapult: its walk onto the plates on its own legs, then the run down the rails, units lit)
		pos = park_drive["at"]
		vel = park_drive.get("vel", Vector3.ZERO)
		yaw = float(park_drive.get("yaw", yaw))
		agl = 0.0
		noe = false
		var ride := bool(park_drive.get("ride", false))
		model.stance = move_toward(model.stance, 0.0, dt * 2.5)
		model.throttle = float(park_drive.get("thr", 0.0))
		model.crouch = move_toward(model.crouch, float(park_drive.get("crouch", 0.0)), dt * 3.0)
		model.grounded = true
		model.sliding = ride
		if not ride:
			model.stride += Vector2(vel.x, vel.z).length() * dt / 7.0
		model.thrust_dir = Vector3(0.0, 0.3, -1.0) if ride else Vector3.ZERO  # (the nozzles swung back: it's being thrown forward)
		position = pos
		rotation = Vector3(0, yaw, 0)
		return
	var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
	pos.y = ground
	vel = Vector3.ZERO
	agl = 0.0
	noe = false
	model.stance = move_toward(model.stance, 0.0, dt * 2.5)
	model.throttle = 0.0
	model.grounded = true
	model.thrust_dir = Vector3.ZERO
	position = pos
	rotation = Vector3(0, yaw, 0)


## Flat out at NOE height, a moment's misjudgement: it digs in and cartwheels into the ground.
## `line` is the last thing the pilot says.
func story_crash(line: String) -> void:
	if not alive or _crash_t >= 0.0 or undying:
		return
	_crash_t = 0.0
	if line != "":
		_say(line, 0.0)
	LogBatch.out("STORY CRASH %s" % callsign)


func _crash_step(dt: float) -> void:
	_crash_t += dt
	var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
	vel.y = minf(vel.y, 0.0) - 26.0 * dt  # nose down, still doing 400 km/h
	var hv := Vector3(vel.x, 0, vel.z)
	if hv.length() < 90.0:
		hv = (hv.normalized() if hv.length() > 1.0 else Vector3(-sin(yaw), 0, -cos(yaw))) * 90.0
		vel.x = hv.x
		vel.z = hv.z
	pos += vel * dt
	model.stance = 1.0
	model.throttle = 1.0
	rotation = Vector3(-0.35 - _crash_t * 0.6, yaw, sin(_crash_t * 9.0) * 0.4)
	position = pos
	if pos.y <= ground + 1.0 or _crash_t > 4.0:
		pos.y = ground
		_crash_t = -99.0
		Game.bombing.explosion(pos + Vector3(0, 4, 0), 0.75)
		Net.send_fx("boom", pos + Vector3(0, 4, 0), Vector3(0.75, 0, 0))
		if Game.gore:
			Game.gore.dirt(pos, 4.0, 14)
		position = pos
		rotation = Vector3(0, yaw, 0.6)
		_die("CRASHED")


## The pod on its way out (ejected, not down yet): out of every BETA's reach.
func _pod_flying() -> bool:
	return phase == "pod" and _land_t < 0.0


## THE POD CARRY: sat in the pod, waiting to be picked up, while the flight can still come for them (else out and on
## foot, as before): someone of its flight up in a machine that flies, and not past PodCarry.POD_WAIT_RESCUE.
func _pod_wait() -> bool:
	if not PodCarry.enabled() or _land_t > PodCarry.POD_WAIT_RESCUE:
		return false
	var mine := OtherWing.owns(slot)
	for o in [Game.player] + Game.wing:
		if o != null and is_instance_valid(o) and o != self and o.alive and o.phase == "mech" and OtherWing.owns(int(o.slot)) == mine \
				and not o.downed and not o.pinned:
			return true
	return false


## Caught out of the machine.
func eaten(kind := "") -> void:
	if not alive or _end_t >= 0.0 or _pod_flying() or pod_saved or carried_by != null:
		return
	if phase == "pod" and kind != "destroyer" and BreachScene.inst != null and _pod != null and is_instance_valid(_pod):
		_pod_eaten()
		return
	_end_t = 0.05 if kind == "destroyer" else _cut("eaten_%s" % callsign, 0.9, 2.2)
	_end_cause = "TRAMPLED" if kind == "destroyer" else "EATEN ALIVE"
	_say("eaten_%s" % callsign, 0.0)
	EatenVox.play(self, "eaten", -8.0, "Radio")  # (the generic pool under their line)
	if Game.gore:
		Game.gore.burst(pos + Vector3(0, 1.0, 0), 1.0, Color(0.12, 0.13, 0.2), 10, false)
	LogBatch.out("CAUGHT %s (%s)" % [callsign, _end_cause])


## Sat in the landed pod and they've got to it: the machine breach's drag-out, on the pod (BreachScene, pod: the
## DATALINK inset for those near, the wing's reactions round the bite, Net "breach" with its POD_BIT); the open mic,
## their plea cut by the bite scream; the death at the scene's end, one fate: POD BREACHED (the player's own:
## LastResort._pod_eaten).
func _pod_eaten() -> void:
	var scream := BreachScene.scream_for(callsign)
	_end_t = _cut(scream, 2.0, 9.0)
	if scream.ends_with("_drag") and Game.radio:
		_end_t = BreachScene.length_for(BreachScene.scream_length(callsign, scream))
	_end_cause = "POD BREACHED"
	if scream.ends_with("_drag"):
		BreachScene.say_scream(callsign, scream)  # (a generated pilot: their own voice, never the slot's Zero wing take)
	else:
		_say(scream, 0.0)
	BreachScene.begin(self, _end_t, BreachScene.pod_kind(self), true, true, true)
	LogBatch.out("POD BREACHED %s: dragged out of the pod, dead in %.1f s" % [callsign, _end_t])


## When to cut this pilot's last line off: inside its final scream.
func _cut(id: String, lo: float, hi: float) -> float:
	var n: float = Game.radio.line_length(id) if Game.radio else 0.0
	return clampf(n - 0.45, lo, hi) if n > 0.0 else lo


## The units out for want of propellant (fuel_real only): flamed out, or a sputter's cut.
func fuel_cut() -> bool:
	return fuel_real and (flamed_out or not _sput_on)


func _thrust() -> float:
	return _thrust_base() * PilotMech.load_sap(latched)  # (clingers sap it: PilotMech.LOAD_SAP)


func _thrust_base() -> float:
	if jump_lost or fuel_cut():
		return 0.0
	var f := 0.35 + 0.65 * (float(parts["l_jump"]) + float(parts["r_jump"])) / 200.0
	if float(parts["l_jump"]) <= 0.0 or float(parts["r_jump"]) <= 0.0:
		f *= 0.6
	return f


func _legless() -> bool:
	return float(parts["l_leg"]) <= 0.0 and float(parts["r_leg"]) <= 0.0
func _lifts_off() -> bool:
	return not scripted and not downed and not pinned and _thrust() > 0.0


const KP_LASER_GAP := 45.0  # s (wall) between any two laser warnings ("st_sj_0N_kp_laser") from the whole flight
static var _kp_laser_said := -1000.0


## `shot`: the warning right before a laser that's coming at her (LaserNet.fire_at_wingman, a Heavy Laser-class's charge): it goes
## out whatever the flight's KP_LASER_GAP says. Gated, the shot followed with no warning at all: two CHEESE laser deaths in three
## overnight HIVE BEACH: HORDE runs, 2026-11-22 (FAIR DEATH AUDIT: "killed with no call before").
func _say(id: String, gap := 20.0, shot := false) -> void:
	if hostile:
		return  # (not ours: off our net)
	if _t - float(_said.get(id, -100.0)) < gap:
		return
	if id.ends_with("_kp_laser") and not shot:
		# (the Developer 2026-11-20: "the SECOND i do it I get bombarded with spam about it ... its unavoidable in many cases you
		# have to briefly dip into the ceiling so they should SHUT UP": every "Get down!" from the whole flight, whichever way it
		# came (her exposure, the strike pass's sight line, a shot's fair warning, a Heavy Laser's charge), one per KP_LASER_GAP s)
		var now := Time.get_ticks_msec() * 0.001
		if now - _kp_laser_said < KP_LASER_GAP:
			return
		_kp_laser_said = now
	if story_hurt and (id.begins_with("onme_") or id.begins_with("downed_")) and not _hurt_call_ok(id):
		return
	if (downed or panic != "" or phase != "mech") and (id.begins_with("hit_") or id.begins_with("ammo_") or id.begins_with("thanks_") or id.begins_with("onme_")):
		return  # in real trouble: no routine chatter
	if id.begins_with("hit_") or id.begins_with("ammo_"):
		# (the Developer 2026-11-08, "buzzard spamming": "I'm hit", "I'm dry", "taking hits" 18 s running. One routine status call a pilot per ROUTINE_GAP s)
		if _t - _routine_t < ROUTINE_GAP:
			return
		_routine_t = _t
	_said[id] = _t
	if id.ends_with("_kp_laser") and Game.radio != null and not Game.radio.ceil_call_free():
		# (THE CEILING CALL BUDGET holds it off the air, Radio.CEIL_CALLS: still her warning for THE FAIR DEATH AUDIT, marked held)
		call_log.append([_t, id, true])
	else:
		call_log.append([_t, id])  # (THE FAIR DEATH AUDIT: what she said before)
	if call_log.size() > 16:
		call_log.pop_front()
	radio_call.emit(id)


## --wingdodgelog: a charge that got it: had it seen that one, how long, and what was it at?
func _dz_blow(kind: String, part: String) -> void:
	var by := int(part.get_slice(",", 4)) if part.count(",") >= 4 and part.get_slice(",", 4).is_valid_int() else -1
	var s: Array = _dz_seen.get(by, [])
	var m = melee
	LogBatch.out("WINGBLOW %.1f %s %s by #%d v %s: seen %s, agl %.0f v %.0f, %s/%s u %.2f, dash %.1f cd %.1f, hard dash %d ph %d, brace #%d, since dash %.1f s, on %d, fuel %.0f" % [_t, callsign, kind, by,
		part.get_slice(",", 3) if part.count(",") >= 4 else "?", "never" if s.is_empty() else "%.1f s (acts at %.1f, nerve %s)" % [_t - float(s[0]), float(s[1]), str(s.slice(2))],
		agl, Vector2(vel.x, vel.z).length(), m.mode if m != null else "-", m.act if m != null else "-", m.t / maxf(m._len, 0.01) if m != null else 0.0,
		_dz_dash, _dz_dash_cd, _hd_k, _hd_ph, brace_id, _t - _last_dash_t, latched, propellant])
