class_name Wingman
extends "res://scripts/wingman_wits.gd"
## An AI wingman (host only). On the approach it holds a formation slot in NOE; when the fight
## starts it drops to jump mode and fights like an average human pilot: keeps moving around
## One, shoots what threatens the wing with the same guns and ammo as the player (aim that
## swings, wobbles and takes a moment to settle, not an aimbot), hops Destroyer lines, stays
## under the laser ceiling, and gets in trouble: BETA bite it, Tank-class latch on (shake them
## off, or have them shot off), parts break, and it can die.
##
## The hidden breaking point: stress builds from damage, lost parts, BETA crowding in, clingers
## and wingmates dying. Past it (rarely), the pilot cracks, and what they do depends on how many
## BETA are on them: moderately surrounded, they PANIC and climb straight up out of the swarm into
## the lasers; overwhelmed, they SELF-DESTRUCT; in between, they set the self-destruct and try to
## EJECT, and their pod comes down in the swarm (the BETA usually get them).
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/wingman.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   wingman_wits.gd  the ground to stay off, no line of sight, steep ground, whose target is whose (0.8.0)
##   wingman_core.gd  the rest of the wingman: scan, think rules, formation and fight movement helpers, solids, houses, logging
##   wingman_guns.gd  shooting support: selector, MG pylon, reloads, shot logs
##   wingman_tactics.gd  hard dash, the tall-body (DZA) reads, panic and breaking point, rescue/dry/carry, the Fort-class
##   wingman_damage.gd  taking damage, stuns, grapples, parts lost, knock-downs; dying, the pod, ejecting, out of the machine
##   wingman_helpers.gd  the static BETA grid (_pg_*, native WingGrid mirror) and pure aim/sight geometry
##   wingman_state.gd  every member variable, constant, enum, signal and inner class
##   (engine base: Node3D)

const WingMissiles := preload("res://scripts/wing_missiles.gd")

var _think := 0.0


func setup(cs: String, p_offset: Vector3, start: Vector3, col: Color, livery := {}) -> void:
	callsign = cs
	slot_offset = p_offset
	pos = start
	_orbit = randf() * TAU
	# The 0.3 s think (scan, the Destroyer reads, the stress) staggered by slot: the whole wing thought on the
	# same tick, ~2-2.5 ms of a FIREFLIES depot tick every 0.3 s (perf audit 2026-10-18). Same cadence each.
	# (by the order the machines were made, not the slot: THE OTHER FLIGHT's 21-24 fell on 1-3's ticks, 1 and 22 6 ms
	# apart; eight in a row on the golden ratio are 2 ticks apart at least)
	_think = 0.3 * fposmod(float(_think_seq) * 0.618034, 1.0)
	_think_seq += 1
	_col = col
	model = MechModel.new(col, Color(0.17, 0.2, 0.28), false, Livery.as_ai(livery), slot, MechModel.style_for({"pilot": callsign, "slot": slot, "flight": flight, "role": "wingman"}))  # (an AI's machine: Livery.AI_MARKINGS)
	model.catch_up_every = CATCH_UP_EVERY
	add_child(model)
	_fit_guns(String(livery.get("pintle", Livery.PINTLE_DEFAULT)), bool(livery.get("shield", false)), String(livery.get("shield_side", "right")), String(livery.get("rifle", "")))
	(func() -> void: PilotFigure.prewarm(PilotFigure.look_of(self))).call_deferred()  # (their pilot figure, ready for an eject)


## The phases for machines on the AI LOD (lod_every 2 or 3: _ai_lod, OtherWing._lod_tick): each one's ticks put where
## the fewest others already step, over the 6 ticks that hold both rates; a machine keeps its phase when it's as good.
static func lod_spread(ws: Array) -> void:
	if _lod_phase_old:
		return
	var load := PackedInt32Array([0, 0, 0, 0, 0, 0])
	for w in ws:
		if w is Wingman and w.alive and w.lod_every <= 1:
			for f in 6:
				load[f] += 1
	for n in [3, 2]:
		for w in ws:
			if not (w is Wingman) or not w.alive or w.lod_every != n:
				continue
			var best := -1
			var best_c := 1 << 30
			for p in n:
				var c := 0
				for f in 6:
					if (f + p) % n == 0:
						c = maxi(c, load[f])
				if c < best_c or (c == best_c and p == w.lod_phase % n):
					best_c = c
					best = p
			w.lod_phase = best
			for f in 6:
				if (f + best) % n == 0:
					load[f] += 1


func update(dt: float, leader, lasers: LaserNet) -> void:
	# A zero timestamp means detailed profiling is off. Bypass the per-section
	# calls in the normal tick, including the string arguments for each timer.
	var hu := Hitch.ts()  # (--cpuprof: wing.hd.* the update's opening, wing.coast a skipped tick's, wing.dead / wing.out: the 0.7.5 TSF profile, 2026-12-14)
	PilotMech.mate_steps(self, dt)  # (every frame, before the LOD skip)
	if hu: hu = Hitch.lap2("wing.hd.mate", hu)
	if lod_every > 1 and alive:
		_lod_acc += dt
		_lod_n += 1
		if ((_lod_n + slot) if _lod_phase_old else (Engine.get_physics_frames() + lod_phase)) % lod_every != 0:
			_lod_coast(dt)
			if hu: Hitch.lap_s("wing.coast", hu)
			return
		dt = _lod_acc
	_lod_uncoast()
	_lod_acc = 0.0
	_t += dt
	_lead = leader
	if _home_pt == Vector3.INF:
		_home_pt = pos  # (where the flight started: the pad, the FARP; GOING HOME)
	if _fire_log and Time.get_ticks_msec() - _sum_ms > 5000:
		_sum_ms = Time.get_ticks_msec()
		log_sum()
	if _arc_log and Time.get_ticks_msec() - _arc_sum_ms > 5000:
		_arc_sum_ms = Time.get_ticks_msec()
		arc_sum()
	if _ww_log and alive and SeawallSite.current != null:
		_ww_log_t -= dt
		if _ww_log_t <= 0.0:
			_ww_log_t = 2.0
			var wtop: float = Terrain.deck.top_at(pos.x, pos.z) if Terrain.deck != null else -INF
			var lp: Vector3 = leader.pos if leader != null else Vector3.INF
			LogBatch.out("WALLWING %.1f %s at (%.0f, %.1f, %.0f) agl %.1f walkway %s | %s%s%s | lead %s (%.0f, %.1f, %.0f) %.0f m | slot %s post %s | you (%.0f, %.1f, %.0f) %.0f m" % [_t, callsign, pos.x, pos.y, pos.z, agl,
				"%.1f" % wtop if wtop > -INF else "off", "fight" if _fight else "formation", " NOE" if noe else "", " slowjump" if slow_jump else "",
				"player" if leader == Game.player else str(leader.get_class() if leader is Object else "lead"), lp.x, lp.y, lp.z, Vector2(lp.x - pos.x, lp.z - pos.z).length(),
				str(_slot_now) if _slot_now != Vector3.INF else "-", "(%.0f, %.0f, %.0f)" % [story_post.x, story_post.y, story_post.z] if story_post != Vector3.INF else "-",
				Game.player.pos.x if Game.player != null else 0.0, Game.player.pos.y if Game.player != null else 0.0, Game.player.pos.z if Game.player != null else 0.0, Game.player.pos.distance_to(pos) if Game.player != null else 0.0])
	if _post_log and story_post != Vector3.INF and alive:
		_post_log_t -= dt
		if _post_log_t <= 0.0:
			_post_log_t = 2.0
			var mates := []
			for w in Game.wing:
				if w is Wingman and w != self and w.alive and (w.downed or w.latched > 0):
					mates.append("%s%s x%d %.0fm" % [w.callsign, " DOWN" if w.downed else "", w.latched, (w.pos as Vector3).distance_to(pos)])
			var tgt := "-"
			if not _target.is_empty():
				var tl := hull_basis().inverse() * (_aim_point(_target) - (pos + Vector3(0, 13, 0))).normalized()
				tgt = "%s %.0fm%s" % [Swarm.bkind(_target), Swarm.bpos(_target).distance_to(pos), " STEEP" if asin(clampf(tl.y, -1, 1)) < PilotMech.AIM_PITCH_LO else ""]
			LogBatch.out("POSTLOG t=%.1f %s%s x%d at (%.0f, %.0f, %.0f) %s off_post=%.1fm spd=%.1f idle=%s hold_fire=%s target=%s shots/2s=%d peel_calls/2s=%d eaten=[%s]" % [_t, callsign, " PINNED" if pinned else (" DOWN" if downed else ""), latched, pos.x, pos.y, pos.z, "NOE" if noe else ("fight" if _fight else "jump"),
				Vector2(story_post.x - pos.x, story_post.z - pos.z).length(), Vector2(vel.x, vel.z).length(), idle, hold_fire, tgt + " why=" + _why, _post_shots, _post_peel, ", ".join(mates)])
			_why = ""
			_post_shots = 0
			_post_peel = 0
	if _wing_log:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 1.0
			LogBatch.out("WINGLOG t=%.1f %s spd=%.2f mode=%s park=%s agl=%.1f lead_spd=%.1f pos=%.0f,%.0f" % [_t, callsign,
				Vector2(vel.x, vel.z).length(), _log_mode(), story_park, agl, Vector2(leader.vel.x, leader.vel.z).length(), pos.x, pos.z])
	if _iw_log and alive:
		_iw_t -= dt
		if _iw_t <= 0.0:
			_iw_t = 1.0
			var tg := "-"
			if not _target.is_empty():
				tg = "%s %.0fm%s" % [Swarm.bkind_or(_target, "?"), _aim_point(_target).distance_to(pos), "" if Swarm.balive_or(_target, false) else " DEAD"]
			var pl = Game.player
			LogBatch.out("IDLEWING %.1f %s %s%s%s agl %.0f v %.0f | %s tac %s%s%s%s | post %s | tgt %s why %s shots %d | lead %s %.0f m | you %s %.0f m" % [_t, callsign, phase,
				" DOWN" if downed else "", " PINNED" if pinned else "", agl, Vector2(vel.x, vel.z).length(), "fight" if _fight else ("noe" if noe else "form"),
				tac if tac != "" else "-", " IDLE" if idle else "", (" " + rescue_role) if rescue_role != "" else "", (" " + panic) if panic != "" else "",
				("%.0f m off%s" % [Vector2(story_post.x - pos.x, story_post.z - pos.z).length(), " hover %.0f" % story_hover if story_hover > 0.0 else ""]) if story_post != Vector3.INF else "-",
				tg, _why if _why != "" else "-", shots - _iw_shots,
				"player" if leader == pl else (String(leader.callsign) if leader is Wingman else "point"), Vector2(leader.pos.x - pos.x, leader.pos.z - pos.z).length() if leader != null else -1.0,
				(String(pl.phase) + (" dismounted" if pl.dismounted else "")) if pl != null else "-", Vector2(pl.pos.x - pos.x, pl.pos.z - pos.z).length() if pl != null else -1.0])
			_iw_shots = shots
	if not alive:
		if held_by != null:
			if hu: Hitch.lap_s("wing.dead", hu)
			return
		if _mech_dead and phase == "mech" and agl > 0.5:
			# A wreck killed in the air (a laser) falls out of the sky: no death pose, just a
			# burning hulk tipping nose-down, trailing fire, until it hits the ground and goes up.
			var ground := Terrain.decked(pos, Terrain.height(pos.x, pos.z))
			vel.y -= 11.0 * dt
			vel.x *= 1.0 - 0.3 * dt
			vel.z *= 1.0 - 0.3 * dt
			pos += vel * dt
			model.rotation.x = move_toward(model.rotation.x, -1.1, dt * 0.5)  # nose drops as it falls
			_burn_t -= dt
			if _burn_t <= 0.0 and Game.bombing:
				_burn_t = 0.12
				Game.bombing.burn_puff(pos + Vector3(randf_range(-2, 2), randf_range(3, 9), randf_range(-2, 2)), randf_range(0.5, 0.9))
			if pos.y <= ground:
				pos.y = ground
				vel = Vector3.ZERO  # (down: it stays where it hit, on the slope)
				basis = MechModel.ground_basis(yaw, Terrain.normal(pos.x, pos.z), 1.0)
				Game.bombing.explosion(pos + Vector3(0, 3, 0), 0.7)
				Net.send_fx("boom", pos + Vector3(0, 3, 0), Vector3(0.7, 0, 0))
				if Game.gore:
					Game.gore.dirt(pos, 3.0, 24)
			agl = pos.y - ground
			position = pos
		if hu: Hitch.lap_s("wing.dead", hu)
		return
	if hu: hu = Hitch.lap2("wing.hd.logs", hu)
	_timers(dt)
	if hu: hu = Hitch.lap2("wing.hd.timers", hu)
	if not alive:
		return
	if phase != "mech":
		_update_out(dt)
		if hu: Hitch.lap_s("wing.out", hu)
		return
	_burn_estimate(dt)
	_fuel_tick(dt)
	if hu: hu = Hitch.lap2("wing.hd.fuel", hu)
	if downed:
		var hd := Hitch.ts()
		_update_downed(dt)
		if hd: Hitch.lap_s("wing.downed", hd)
		return
	bump_t -= dt
	_pin_grace -= dt
	_dimp_t -= dt
	if pinned or _rise_t > 0.0:
		var hp := Hitch.ts()
		_update_pinned(dt)
		if hp: Hitch.lap_s("wing.pinned", hp)
		return
	if latched == 0:
		_ep_n = 0  # (up and clear: the next time is a new episode)
	if _thanks_due:
		_thanks_due = false
		_say("thanks_%s" % callsign, 0.0)
	if story_hurt and (float(parts["l_arm"]) <= 0.0 or float(parts["r_arm"]) <= 0.0 or float(parts["head"]) <= 0.0):
		_smoke_t -= dt
		if _smoke_t <= 0.0 and Game.bombing:
			_smoke_t = 0.12  # a torn shoulder or neck, smoking
			Game.bombing._add_fx(Game.bombing._smoke_mat, pos + Basis(Vector3.UP, yaw) * Vector3(0, 13.0, 0.5), 1.0, 1.1, 3.5, 0.55)
	if melee == null and not _melee_off and model != null and MechModel.is_v3(model.style):
		melee = MeleeAI.of(self)
		add_child(melee)
	if hu: Hitch.lap_s("wing.hd.rest", hu)
	var h0 := Hitch.ts()  # (--cpuprof / --hitchlog: the tick's parts as wing.* sections, all the wing summed)
	if melee != null and not melee.hostile:
		if _melee_cls != pilot_class:
			_melee_cls = pilot_class
			var mem: Dictionary = PilotGen.member_for_slot(slot)
			melee.setup(pilot_class, String(mem.get("id", "")), (label if label != "" else String(callsign)).to_lower())
			if h0: h0 = Hitch.lap2("wing.ml.setup", h0)
		melee.tick(dt)
		if h0: h0 = Hitch.lap2("wing.ml.tick", h0)
	if shield != null:
		shield.tick(dt)  # (the Type-92: raised at what comes at the front, STORM VANGUARD)
		if h0: h0 = Hitch.lap2("wing.ml.shield", h0)
	if puppet != null and puppet.drives(self):
		puppet.drive(self, dt)
		return
	if story_park:
		_park(dt)
		return
	if _crash_t >= 0.0:
		_crash_step(dt)
		return
	if leaking > 0.0:
		_leak_t -= dt
		if _leak_t <= 0.0:
			_leak_t = 0.07
			var bmb = Game.bombing  # a pale plume off the holed hip tank (smoke puffs, no fire)
			if bmb:
				bmb._add_fx(bmb._smoke_mat, pos + Basis(Vector3.UP, yaw) * Vector3(0, 9.0, 3.0), 1.4, 1.3, 5.0, 0.7)
	var swarm: Swarm = Game.swarm
	if h0: h0 = Hitch.lap2("wing.melee", h0)
	_think -= dt
	if _stall > 0.0:
		_stall -= dt
	if _think <= 0.0 and _think_ok():
		_think = 0.3
		_fort_think(leader)
		_rv_think(leader)
		# The wing copies One's mode: NOE means formation flight; jump mode (walking or
		# hovering) means dropping to jump mode on One's flanks and fighting.
		# THE DECISION STEP's fight-or-formation (WingDecide.fight_or_formation: the same rules as before, one place)
		var why_f := ""
		if rescue_role == "rescue":
			why_f = "rescue"
		elif rescue_role == "carry":
			why_f = "carry"
		var want_fight: bool = WingDecide.fight_or_formation(not leader.noe, not leader.alive and swarm.nearest_active(pos, 250.0).size() > 0,
			not scripted and _near_n >= HERD_FIGHT_N and Vector2(leader.vel.x, leader.vel.z).length() < HERD_FIGHT_V,
			doctrine == "strike" and not dry(), _fort != null or _rv != null, why_f, rearming and story_post != Vector3.INF,
			TunnelSwarm.live != null and TunnelSwarm.live.contact(pos, 320.0))
		# A rookie takes a moment to register the order (or ignores it, for a bit).
		_order_t = _order_t + 0.3 if want_fight != _fight else 0.0
		if _order_t >= float(sk["order_lag"]) and go_delay <= 0.0:  # (ORDER PACE: not before its turn after the lead)
			_fight = want_fight
			_order_t = 0.0
		var hk := Hitch.ts()  # (--cpuprof: wing.th.*, the think's parts)
		_scan(leader, swarm)
		if hk: hk = Hitch.lap2("wing.th.scan", hk)
		_check_calm(leader, swarm)
		pic.refresh(self, leader)  # (THE WING'S PICTURE: what the rules below read)
		_tac_think(leader)
		if hk: hk = Hitch.lap2("wing.th.tac", hk)
		_cf_think(leader, swarm)  # (THE CREST: ROUND TO ITS FLANK)
		var hw := Hitch.ts()
		_wits_think(leader)  # (THE GROUND: hazards, a sight line, a cliff: wingman_wits.gd)
		if hw: Hitch.lap_s("wing.th.wits", hw)
		_dry_think(leader)
		_rescue_think()
		_flip_think(swarm)
		_brk_think(swarm)
		if hk: hk = Hitch.lap2("wing.th.cf_brk", hk)
		if idle and _shuffle_t <= 0.0 and randf() < 0.003 * maxf(float(sk["drift"]) - 1.0, 0.0):
			# A rookie waiting about: now and then it shifts its feet, a step or two.
			var sa := randf() * TAU
			_shuffle_t = randf_range(0.7, 1.3)
			_shuffle_v = Vector3(cos(sa), 0, sin(sa)) * randf_range(2.0, 3.0)
		if _fight and not idle and _stall <= 0.0 and float(sk["hesitate"]) + float(sk["freeze"]) > 0.0:
			# Befuddled: a muddled stall, maybe the wrong way; or frozen by a Grappler-class up close.
			var grappler_close: bool = not _target.is_empty() and Swarm.bkind(_target) == "grappler" and pos.distance_to(Swarm.bpos(_target)) < 90.0
			if randf() < float(sk["hesitate"]) * 0.3 or (grappler_close and randf() < float(sk["freeze"]) * 0.3):
				_stall = randf_range(0.6, 1.6)
				var a := randf() * TAU
				_stall_dir = Vector3(cos(a), 0, sin(a)) * (30.0 if randf() < 0.5 else 0.0)
		hk = Hitch.ts()
		var hv0 := Vector3(vel.x, 0, vel.z)
		var speed := hv0.length()
		var heading := hv0.normalized()
		_destroyer_near = (speed > 1.0 and swarm.destroyer_ahead(pos, heading, speed * 2.5 + 60.0, true) < INF) or swarm.destroyer_charging(pos)
		var tlanes: Array = TunnelSwarm.lanes(pos, 3.5, float(Swarm.KINDS["destroyer"]["r"]) + 14.0) if TunnelSwarm.live != null else []
		_destroyer_near = _destroyer_near or not tlanes.is_empty()
		_tn_roof_look()
		if brace_id >= 0:
			_destroyer_near = false  # (THE BRACE: it stands and takes it)
		_g_ahead_y = swarm.grappler_ahead(pos, heading, speed * G_AHEAD_S + 30.0, G_LANE) if noe and speed > 30.0 and not Swarm.G_OLD else NAN
		pic.destroyer_near = _destroyer_near
		_hop_late = _destroyer_near and not _back_off_f and agl < 4.0 and latched == 0 and _dza_skill() >= ROUND_HD and (_dz_dash > 0.0 or _dz_dash_cd <= 0.0 and _dz_able()) \
				and swarm.destroyer_charging(pos, HOP_LATE)
		_d_last = _destroyer_near and _keeps_low() and swarm.destroyer_charging(pos, LOW_LAST)
		if hk: hk = Hitch.lap2("wing.th.dnear", hk)
		_tree_think(hv0)  # (THE TREES IN THE WAY: over them under the cap, round them, or slow through them)
		if hk: hk = Hitch.lap2("wing.th.tree", hk)
		_dza_think(swarm, hv0)
		pic.body_ahead = _dza_mode
		if hk: hk = Hitch.lap2("wing.th.dza", hk)
		_dz_read(swarm)
		_hd_think(swarm, lasers)
		if hk: hk = Hitch.lap2("wing.th.dz_hd", hk)
		if not (melee != null and melee.engaged):
			_qd_combat(swarm)  # (the gun fight's quick dashes: the blade has its own footwork, MeleeAI; a charge's dash stays)
		_round_read(swarm)
		_back_read(swarm)
		# (where the sky's open enough to hop over its back, it hops (_vertical): a jink along a line of
		# charging Destroyer-class only puts it in front of the next; under the ceiling it jinks)
		var hop_room: float = _ceiling - 4.0 - Terrain.height(pos.x, pos.z)
		var esc: Vector3 = swarm.destroyer_escape(pos) if brace_id < 0 and not scripted and not story_tough and (hop_room < 22.0 or jump_lost or latched > 0) else Vector3.ZERO
		if not tlanes.is_empty() and brace_id < 0 and not scripted and not story_tough and (_tn_roof - pos.y + agl < 30.0 or jump_lost or latched > 0):
			esc = TunnelSwarm.escape(pos, tlanes)  # (under a roof: aside, there's no hopping it)
		if esc == Vector3.ZERO:
			_d_seen = 0.0
			_d_esc = Vector3.ZERO
		else:
			_d_seen += 0.3
			if _d_seen >= D_REACT * float(sk["react"]):
				if _d_esc == Vector3.ZERO:
					dodges += 1
					if swarm.grapp_log or "--dlog" in OS.get_cmdline_user_args():
						LogBatch.out("WDODGE %s off a Destroyer's line (%s side)" % [callsign, "left" if esc.dot(Basis(Vector3.UP, yaw).x) < 0.0 else "right"])
				_d_esc = esc
		hk = Hitch.ts()
		_stress_tick(0.3, swarm)
		if hk: Hitch.lap_s("wing.th.stress", hk)
		if h0: h0 = Hitch.lap2("wing.think", h0)
	# Bombs about to fall on or near us: break off and climb over them (Bombing.threat_near). A
	# flight withdrawing clear of the target stays on the deck, flying normally.
	_bomb_hold = Game.bombing != null and Game.bombing.threat_near(pos)
	if _bomb_hold and leader != null and is_instance_valid(leader) and leader.alive and not Game.bombing.threat_near(leader.pos):
		# (the Developer 2026-10-29, "why is Taka 2 randomly hovering so high?": strayed into the carpet's box she climbed to
		# 260 m and hung there alone for the whole run. Her lead clear of it: she breaks off and rejoins on the deck, out of it)
		_bomb_hold = false
		_fight = false
	if _bomb_hold:
		_fight = false  # bombers inbound: break off and climb
	noe = not _fight
	if _bomb_hold:
		noe = false  # holding high above the bombing: upright on the jump units, not NOE
	if panic == "retreat":
		_fight = false  # (out of it: on the deck, back under the laser line, away from them)
		noe = true
	if jump_lost or flamed_out:
		noe = false
	_noe_slow(dt, leader)
	if slow_jump:
		noe = false  # (NOE with nowhere to go: jump mode, as the player's auto-cancel)
	if _fort_run != Vector3.ZERO or (_fort != null and _fort_spot != Vector3.INF):
		noe = false  # (off a Fort-class's reach / across its stinger's line: jump mode, Shift)
	if _rv != null and _fight:
		noe = false  # (THE REAVER: fought in jump mode)
	if melee != null and melee.engaged:
		noe = melee.mode == "noe"  # (the blade's drive-by is flown in NOE; on foot and jumping, jump mode)
	if brace_id >= 0 or _ram_plan != Vector2.ZERO:
		noe = false
	_update_idle(leader)
	if h0: h0 = Hitch.lap2("wing.misc", h0)
	var hv_pre := Vector3(vel.x, 0.0, vel.z)  # (its course before this tick's move: _move_limits)
	_wall_goal = Vector3.INF  # (THE WALL'S SLOTS: set again by the move below if it's making for the walkway)
	if panic == "escape":
		_move_escape(dt, swarm)
	elif panic == "retreat" and not jump_lost and _tn_on():
		_tn_retreat(dt, swarm, leader)  # (the Hive: by its passages, not straight at the rock)
	elif panic == "retreat" and not jump_lost:
		_move_retreat(dt, swarm, leader)
	elif jump_lost or flamed_out and not (_fight and agl < 1.0 and Vector2(vel.x, vel.z).length() < 40.0):
		vel.x = move_toward(vel.x, 0.0, 30.0 * dt)  # no power: it drops and slews to a stop (flamed out: then on its legs)
		vel.z = move_toward(vel.z, 0.0, 30.0 * dt)
		pos.x += vel.x * dt
		pos.z += vel.z * dt
	elif _brace_tick(dt):
		pass  # (THE BRACE: set for a charge, or sliding back with it on the blade)
	elif _fort_move(dt):
		if h0: Hitch.lap_s("wing.mv.fort", h0)
	elif _fight and _rv_move(dt):
		pass  # (THE REAVER: round it, or off its line)
	elif _haz_move(dt):
		pass  # (THE GROUND TO STAY OFF: out of it)
	elif _tunnel_move(dt, leader):
		pass  # (the Hive's tunnels: along the navmesh after One)
	elif rescue_role == "carry" and PodCarry.carrying(self):
		_move_carry(dt)  # (THE POD CARRY: home with it)
	elif _fight:
		if melee != null and melee.engaged:
			melee.move(dt)  # (the blade's way: on foot, the drive-by, the jumps)
			if h0: Hitch.lap_s("wing.mv.melee", h0)
		elif melee != null and melee.g != null and melee.g.guarding() and _hd_k < 0 and _dz_dash <= 0.0:
			melee.g.guard_move(dt)  # (THE GUNNER'S CUT: planted for it, then the gun fight again)
		else:
			_move_fight(dt, leader)
			if h0: Hitch.lap_s("wing.mv.fight", h0)
	else:
		_move_formation(dt, leader)
		if h0: Hitch.lap_s("wing.mv.formation", h0)
	var hm := Hitch.lap2("wing.mv.choose", h0) if h0 else 0  # (wing.move is the whole; wing.mv.* its parts)
	_round_tick(dt)
	_move_limits(dt, leader, hv_pre)  # (THE MOVEMENT LIMITS: whatever was chosen above)
	if hm: hm = Hitch.lap2("wing.mv.limits", hm)
	_cavern_steer(dt, leader)  # (BEACHHEAD's drift cavern: in and out by the mouth, round the flare and the pillars)
	if hm: Hitch.lap_s("wing.mv.cavern", hm)
	if h0: h0 = Hitch.lap2("wing.move", h0)
	_vertical(dt, leader, lasers, swarm)
	if h0: h0 = Hitch.lap2("wing.vertical", h0)
	_exposure(dt, lasers)
	var hso := Hitch.lap2("wing.so.exposure", h0) if h0 else 0
	_solids()
	if hso: hso = Hitch.lap2("wing.so.solids", hso)
	_houses(dt)
	if hso: Hitch.lap_s("wing.so.houses", hso)
	if h0: h0 = Hitch.lap2("wing.solids", h0)
	if melee == null or melee.guns_free():
		_shoot(dt, leader, swarm)  # (cracked and climbing out too, since NDIV-4J; the hands on the sword: no guns; a hand-carried sword and a gun: the gun, out of the blade's fight)
	if not is_same(_ms_model, model) and model != null and model.is_inside_tree() and Game.weapons != null:
		_ms_model = model
		missiles = WingMissiles.make(self)
	if missiles != null:
		missiles.tick(dt)
	if h0: h0 = Hitch.lap2("wing.shoot", h0)
	var hl := h0  # (wing.latched is the whole; wing.lt.* its pieces, for the clinger / Fort-class spike hunt)
	_speed_tear(dt)
	_handle_latched(dt)
	if hl: hl = Hitch.lap2("wing.lt.handle", hl)
	_slam_dodge(dt)
	if hl: hl = Hitch.lap2("wing.lt.slam", hl)
	_fort_dodge()
	if hl: hl = Hitch.lap2("wing.lt.fort", hl)
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 1.0
		_maybe_break()
	if hl: Hitch.lap_s("wing.lt.break", hl)
	if _tac_log:
		_tac_log_tick(dt, leader)
	if h0: h0 = Hitch.lap2("wing.latched", h0)

	var hv := Vector3(vel.x, 0, vel.z)
	if _target.has("tun") and TunnelSwarm.live != null and TunnelSwarm.live._vox and (not noe or hv.length() <= 8.0) and not (melee != null and melee.engaged and _fight):
		_turn_hull(dt)  # (the Hive's tunnels: standing easy too. The threat's bearing below is the surface's BETA's, never a tunnel's: they stood with their backs to them)
	elif brace_id >= 0 or _ram_plan != Vector2.ZERO:
		pass  # (turned onto the charge: _brace_tick)
	elif idle and not (melee != null and melee.engaged and _fight):
		# Standing easy: turn (slowly) to the slot's heading or the BETA; walking a long way
		# back into the slot, it faces where it's going.
		var face := atan2(-hv.x, -hv.z) if _settle and hv.length() > 8.0 else _idle_face
		yaw = lerp_angle(yaw, face, minf(dt * 1.2, 1.0))
	elif noe and hv.length() > 8.0:
		if tr_flip > 0.0 or _tr_flipped:
			# (trailer v8: the burn-and-turn: round at the rotation burn's rate, flying on backwards while tr_flip lasts)
			tr_flip = maxf(tr_flip - dt, 0.0)
			var head := atan2(-hv.x, -hv.z) + (PI if tr_flip > 0.0 else 0.0)
			yaw = rotate_toward(yaw, head, PI / PilotMech.PIVOT_T * dt)
			_tr_flipped = tr_flip > 0.0 or absf(angle_difference(yaw, head)) > 0.05
		else:
			yaw = lerp_angle(yaw, atan2(-hv.x, -hv.z), minf(dt * 3.0, 1.0))
	elif not noe and not (melee != null and _fight and (melee.engaged or melee.g != null and melee.g.guarding())):
		_turn_hull(dt)  # faces what it shoots, at the player's turn rate (or a rotation burn)
	var hmd := Hitch.lap2("wing.md.turn", h0) if h0 else 0
	model.stance = move_toward(model.stance, 1.0 if noe else 0.0, dt * 2.5)
	model.haf = move_toward(model.haf, 1.0 if haf and noe else 0.0, dt * 1.5)
	model.throttle = 0.0 if jump_lost or fuel_cut() else clampf(0.3 + hv.length() / 200.0 + (0.5 if panic == "escape" else 0.0), 0.0, 1.0)
	if _tr_flipped:
		model.throttle = 1.0  # (trailer v8: the units lit hard through the burn-and-turn)
	# (the hard dash: the crouch before it, the units flat out through it, the retro, the plant's skid on braced legs)
	if _hd_k >= 0:
		model.crouch = 1.0 if _hd_ph == HardDash.PHASE_WIND else (0.5 if _hd_ph == HardDash.PHASE_RECOVER and agl < 1.0 else 0.0)
	var was_slide: bool = model.sliding
	model.sliding = _hd_k >= 0 and _hd_ph == HardDash.PHASE_BRAKE and agl < 1.0
	if was_slide and not noe and agl < 1.0 and _hd_k < 0 and hv.length() > 2.0 and hv.length() < Vector2(_prev_vel.x, _prev_vel.z).length() - 4.0 * dt:
		model.sliding = true  # (a slide held to the end of its braking, as the player's: PilotMech.skidding)
	if not noe and agl < 1.0 and hv.length() > PilotMech.RUN_SPEED + 2.0:
		model.sliding = true  # (down on the legs faster than a run, off a landing: braced and skidding, as the player's (PilotMech.skidding), not the feet
		# pedalling at 300 km/h: the Developer's playtest 2026-11-21, "make sure allied TSF's skid when landing instead of rapid walking/foot cycling")
	SlideMarks.feed(self, model, model.sliding, vel)
	if _hd_k >= 0 and (_hd_ph == HardDash.PHASE_BURN or _hd_ph == HardDash.PHASE_BRAKE) and not jump_lost:
		model.throttle = 1.3 if _hd_ph == HardDash.PHASE_BURN else 1.15
	model.brake_excluded = _hd_k >= 0 and _hd_k != HardDash.K_BACK  # (a dash's own counter-burn, as the player's: main.gd)
	# Nozzles swivel against how the machine is accelerating.
	var acc := (vel - _prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
	if _acc_log == slot:
		_acc_log_t -= dt
		if _acc_log_t <= 0.0:
			_acc_log_t = 0.1
			var la := Basis(Vector3.UP, yaw).inverse() * (acc - Vector3(0, 11.0, 0))
			LogBatch.out("WINGACC %.1f %s v %.1f acc fwd %+.1f side %+.1f up %+.1f agl %.1f mode %s" % [_t, callsign, Vector2(vel.x, vel.z).length(), -la.z, la.x, la.y, agl, "noe" if noe else "jump"])
	_prev_vel = vel
	var local := Basis(Vector3.UP, yaw).inverse() * acc
	model.thrust_dir = model.thrust_dir.lerp(local / 30.0 if agl > 1.0 or noe else Vector3.ZERO, minf(dt * 4.0, 1.0))
	if hmd: hmd = Hitch.lap2("wing.md.set", hmd)
	var ph := parts.hash()
	if ph != _parts_hash or not is_same(model, _parts_model):
		# (the parts' damage onto the model only when a part changed, or the model's new: the perf pass 2026-11-04,
		# wm.dmg ~10 us a machine a tick for a hull that hadn't been touched)
		_parts_hash = ph
		_parts_model = model
		model.unit_health = [float(parts["l_jump"]) / 100.0, float(parts["r_jump"]) / 100.0]
		for pn in MechModel.DAMAGE_PARTS:  # scorched, stripped paint where it's been hit (shaders/mech.gdshader)
			model.set_damage(pn, float(parts[pn]) / float(PART_MAX[pn]))
		model.broken = PilotMech.mask_of(parts)
		model.pintle_state = PilotMech.pintle_bits_of(parts)
	if hmd: hmd = Hitch.lap2("wing.md.parts", hmd)
	if _wearcheck:
		_wc_t -= dt
		if _wc_t <= 0.0:
			_wc_t = 0.5
			var bad := model.wear_audit()
			if not bad.is_empty():
				LogBatch.out("WEARCHECK %s %d: %s" % [callsign, bad.size(), ", ".join(bad.slice(0, 6))])
	if not noe and agl < 1.0:
		model.stride += hv.length() * dt / 7.0 * (0.0 if _legless() else 1.0)
	model.grounded = not noe and agl < 1.0
	model.aim = _aim_hull()
	if hmd: hmd = Hitch.lap2("wing.md.aim", hmd)
	model.arms_up = 0.0 if _target.is_empty() and not (tac != "" and _tac_able() and not idle) else 1.0  # (NOE: up out of the glide onto the target; HOLD / ENGAGE: guns up, ready)
	if h0: h0 = Hitch.lap2("wing.model", h0)
	var rot := Vector3(0, yaw, 0)
	if _spin_t >= 0.0:
		_spin_t += dt  # (the hull whips round; the aim and the flight carry on underneath)
		var f := clampf(_spin_t / PilotMech.SPIN_T, 0.0, 1.0)
		rot.y += _spin_dir * TAU * (1.0 - cos(PI * f)) * 0.5
		model.throttle = maxf(model.throttle, 0.6 + 0.6 * sin(PI * f))
		if f >= 1.0 or downed or pinned or not alive:
			_spin_t = -1.0
	if struggle > 0.0:
		struggle -= dt
		rot.z = (sin(_t * 6.3) * 0.32 + sin(_t * 2.1) * 0.18) * struggle_k  # wallowing, over-correcting
		rot.x = sin(_t * 4.7) * 0.12 * struggle_k
		rot.y += sin(_t * 1.7) * 0.1 * (struggle_k - 1.0)  # (badly: yawing about too, the nose all over the place)
	_place(rot)
	if h0: Hitch.lap_s("wing.xf.place", h0)
	if Swarm.half_on or lod_every >= 3:
		_lod_yr = clampf(angle_difference(_lod_y0, yaw) / maxf(dt, 0.001), -4.0, 4.0) if _spin_t < 0.0 and struggle <= 0.0 else 0.0
		_lod_y0 = yaw
	if h0: h0 = Hitch.lap2("wing.xform", h0)
	if melee != null and not melee.hostile:
		melee.pose(dt)  # (the sword's pose over the aim and the arms, its sweep through what it meets)
	if h0: Hitch.lap2("wing.pose", h0)


## AI LOD (main_combat.gd _ai_lod): a skipped tick coasts the hull on its velocity, so it moves every tick
## (no 30 Hz stepping on screen); its real tick starts back from where the coast began, with all the ticks' time.
func _lod_coast(dt: float) -> void:
	if phase != "mech" or downed or pinned or held_by != null or latched > 0 or _crash_t >= 0.0 or story_park:
		return
	if _lod_base == Vector3.INF:
		_lod_base = pos
	pos += vel * dt
	pos.y = maxf(pos.y, Terrain.decked(pos, Terrain.height(pos.x, pos.z)))
	_lod_xp = pos
	if Swarm.half_on or lod_every >= 3:
		# (--half-ai, THE THIRD TICK: one on your screen is coasted too: the turn carried on and the feet, not only the hull)
		if not noe and agl < 1.0 and model != null and not _legless():
			var st := Vector2(vel.x, vel.z).length() * dt / 7.0
			model.stride += st
			_lod_st += st
		if absf(_lod_yr) > 0.02:
			transform = Transform3D(Basis(Vector3.UP, _lod_yr * dt) * transform.basis, pos)
			return
	position = pos


func _lod_uncoast() -> void:
	if _lod_base == Vector3.INF:
		return
	if pos.is_equal_approx(_lod_xp):
		pos = _lod_base  # (nothing else moved it meanwhile: the real tick steps from there)
	_lod_base = Vector3.INF
	if _lod_st > 0.0:
		model.stride -= _lod_st
		_lod_st = 0.0


func _place(rot: Vector3) -> void:
	var b := Basis.from_euler(rot)
	var cur := transform
	var still := cur.origin.distance_squared_to(pos) < PLACE_EPS * PLACE_EPS
	if still and cur.basis.z.distance_squared_to(b.z) < 1e-6 and cur.basis.y.distance_squared_to(b.y) < 1e-6:
		return
	transform = Transform3D(b, pos)


## OVER THE WALL (THE SEAWALL): off the beach to a bay on the wall road, or for home, the wall in the way. Nothing took either up
## it: one walked at the foot of the sea face till its claim timed out, claimed again, and held its flight's one place at the bays
## for eight minutes, till the breach, its mates running down to bingo (a test run 2026-12-16). Up over it on the units, as to a
## post on the walkway; past a low laser ceiling too, as the Destroyer line's hop, while the charge on it allows.
## And UP TO ITS POST ON THE WALKWAY (the Developer 2026-12-17: "on seawall TSFs are prone to hovering in front of the wall beach
## side and eat destroyer charges"): back from the rear job on the beach (StoryGroups' LinePosts, SeawallSite.rear_post) or from
## the bays in the town, its climb up the face to a post on the walkway was held under the laser ceiling's cap, 30 m or so with the
## walkway at 66: at the foot of the sea face, where the Destroyer-class ram it, or hovering at the land face, for good. Within
## WALL_OVER_R of a face, as over the wall.
const WALL_OVER_R := 30.0  # m off its face it starts up (further along the beach too: not 20 m/s along the foot of it to the bays)
const WALL_OVER_EXPOSE := 0.8  # of a full laser charge: past it, back down under the ceiling, and again once it's bled off


func _wall_over() -> bool:
	if not (Terrain.deck is SeawallSite) or _thrust() <= 0.0:
		return false
	var at := Vector3(pos.x, 0.0, pos.z)  # (in plan: the standing wall between here and there, however high it is)
	if story_post != Vector3.INF and not going_home and pos.y < (Terrain.deck as SeawallSite)._top - 3.0 \
			and Terrain.deck.top_at(story_post.x, story_post.z) > -INF:
		return Terrain.deck.collide(at, WALL_OVER_R) != Vector3.ZERO  # (its post up on the walkway, the face beside it)
	if not (rearming and story_post != Vector3.INF or going_home and not home_safe):
		return false
	var to: Vector3 = _home_pt if going_home else story_post
	return Terrain.deck.collide(at, WALL_OVER_R) != Vector3.ZERO \
			and Terrain.deck.blocks(at, at + Vector3(to.x - pos.x, 0.0, to.z - pos.z).limit_length(2500.0))


const SUPPLY_R := 13.0  # m from its supply (a bay's BAY_OUT)


## Off to a supply and there: on its feet, being loaded.
## (UNDER THE BEAMS) A pilot who goes round a charge under the ceiling, with the units and the legs for it.
func _keeps_low() -> bool:
	return not _low_off and NERVE.has(pilot_class) and not scripted and not story_tough and latched == 0 and _thrust() > 0.5 and not _legless()


func _at_supply() -> bool:
	return rearming and story_post != Vector3.INF and not noe and latched == 0 and not _destroyer_near and not _legless() \
			and Vector2(story_post.x - pos.x, story_post.z - pos.z).length() < SUPPLY_R


## Some on the hull, and the units still carry them: a pilot with the nerve (NERVE) stays up off the herd and shakes them there,
## not down among the rest of them (one clinging had it land in the mass: eight more in a second, pinned, trampled).
func _holds_up() -> bool:
	return latched > 0 and not _skill_off and NERVE.has(pilot_class) and PilotMech.load_sink(latched, true, _thrust_base()) <= 0.0


func _vertical(dt: float, leader, lasers: LaserNet, swarm: Swarm) -> void:
	var hvt := Hitch.ts()  # (--cpuprof: wing.v.want, the height it wants: the ground under and ahead of it)
	var ground := Terrain.decked(pos, Terrain.surface(pos.x, pos.z))  # (THE SEAWALL's walkway, up at its level) (over the sea: its surface, never the seabed)
	var hv := Vector3(vel.x, 0, vel.z)
	var want_y := ground
	if story_post != Vector3.INF and Terrain.deck != null and not noe and _thrust() > 0.0:
		var ptop: float = Terrain.deck.top_at(story_post.x, story_post.z)
		if ptop > -INF and pos.y < ptop - 3.0:
			want_y = ptop + 6.0  # (a post up on the walkway: up the wall on the units, _hold_post brings it over; the deck takes its feet)
	if _wall_goal != Vector3.INF and story_post == Vector3.INF and not noe and _thrust() > 0.0 and pos.y < _wall_goal.y - 3.0 \
			and Vector2(_wall_goal.x - pos.x, _wall_goal.z - pos.z).length() < 120.0:
		want_y = _wall_goal.y + 6.0  # (THE WALL'S SLOTS: up the land face on the units onto the walkway beside its lead; the deck takes its feet)
	var wall_y: float = (Terrain.deck as SeawallSite)._top + 6.0 if _wall_over() else -INF
	want_y = maxf(want_y, wall_y)
	if story_post == Vector3.INF:
		story_hover = 0.0
	elif story_hover > 0.0 and not noe and _thrust() > 0.0:
		want_y = maxf(want_y, ground + story_hover)
	if want_y > ground:
		pass
	elif noe:
		var ahead := maxf(ground, Terrain.ground_look(pos + hv * 0.4))
		ahead = maxf(ahead, Terrain.ground_look(pos + hv * 0.9))
		ahead = maxf(ahead, _deck_look(hv, dt))  # (THE SEAWALL's wall: seen 3 s out)
		want_y = ahead + clampf(CARRY_H if rescue_role == "carry" and not leader.noe else leader.agl, 4.0, 40.0)  # (THE POD CARRY: a lead out of NOE is no height to fly at; it may be the pod in its own hand, climbing with it)
		if struggle > 0.0:
			want_y += (sin(_t * 3.4) * 6.0 + sin(_t * 1.3) * 4.0 * (struggle_k - 1.0)) * struggle_k - 4.0  # bobbing, scraping the treetops
	elif slow_jump:
		# (NOE auto-cancelled: hovering upright where it flew, or down on its legs if that was low;
		# PilotMech._noe_still's rule)
		# (low and still creeping along: hovering at its NOE height on the units, paying for it; low and stopped:
		# the units idle and it settles on its legs, the player's still rule)
		if hv.length() > PilotMech.NOE_STILL_V * 2.0 or Vector2(leader.vel.x, leader.vel.z).length() > PilotMech.NOE_STILL_V * 2.0:
			_sj_down = false  # (moving off, or One is: up on the units, not a walk; hysteresis: no hopping at a walking pace)
		elif hv.length() < PilotMech.NOE_STILL_V:
			_sj_down = true
		var low_still: bool = _slow_h < PilotMech.NOE_STILL_AGL and _sj_down
		want_y = ground + (0.0 if low_still else maxf(_slow_h, 6.0))
	elif dry_up and _thrust() > 0.0:
		want_y = ground + DRY_H  # (THE DRY RULE: out of rounds under an open sky, up over their reach; the ceiling caps it below)
	elif fight_hover > 0.0 and _thrust() > 0.0:
		want_y = ground + fight_hover  # (a story's "hover": fighting from up on the units; the ceiling caps it below)
	elif doctrine == "grind" and Game.lasers != null and Game.lasers.in_near(pos.x, pos.z):
		want_y = ground  # (THE NEAR FIELD: the grind goes in on its legs; the lift out of the mass below skims, under the ceiling's cap)
	elif doctrine == "grind" and _thrust() > 0.0 and propellant > GRIND_FUEL:
		want_y = ground + (KP_SAG_H if kp_sag > 0.0 else GRIND_H)  # (THE KILL DOCTRINE's grind: low on the units, never sat on the ground in the mass; THE KILL PRESSURE: a green pilot sagging too low, called)
	elif _fly and _thrust() > 0.0:
		want_y = ground + FLY_H  # (ENGAGE / HOLD: repositioning up on the units, the sky open; the ceiling caps it below)
	if _resc_low and rescue_role == "rescue":
		want_y = ground + 5.0  # (THE POD CARRY: the swoop down to the pod, low enough for the hand)
	_hop_t -= dt
	if _hop_t <= 0.0:
		_hop_t = 0.5
		_hop_n = 0
		_down_n = 0
		var ld: bool = not _down_off and LOOK_DOWN.has(pilot_class)
		if not noe and (ld or agl < HERD_HOP_H) and swarm != null:
			var hh := Hitch.ts()
			if agl < HERD_HOP_H:
				for c in _pg_near(swarm, pos, KillDoctrine.HERD_R):
					if Swarm.balive(c) and Swarm.bkind(c) != "laser":
						_hop_n += 1  # (the FAIR DEATH AUDIT's own measure: HERD_N+ within HERD_R)
			if ld:
				var hat := pos + hv * LOOK_DOWN_T
				hat.y = ground
				for c in _pg_near(swarm, hat, KillDoctrine.HERD_R):
					if Swarm.balive(c) and Swarm.bkind(c) != "laser":
						_down_n += 1
			Hitch.lap_s("wing.v.hop", hh)
	if not _hop_off and not noe and not scripted and propellant > HERD_HOP_FUEL and (latched == 0 or _holds_up()) and not downed \
			and (_near_n >= HERD_HOP_N or _hop_n >= KillDoctrine.HERD_N) \
			and want_y < ground + HERD_HOP_H and not (melee != null and melee.engaged) and kp_sag <= 0.0 and _thrust() > 0.0:
		# (never stood on her legs in the mass while fuelled and whole: up on the units over their reach, as the grind's
		# hover; THE FAIR DEATH AUDIT, 2026-10-26: a hold's wing on its feet among the BETA, crushed)
		want_y = ground + HERD_HOP_H
	if not _down_off and not noe and not scripted and _down_n > 0 and _thrust() > 0.0 and propellant > HERD_HOP_FUEL and (latched == 0 or _holds_up()) and not downed \
			and LOOK_DOWN.has(pilot_class) and (_keeps_low() or not low_sky()) and _down_n >= int(LOOK_DOWN[pilot_class][0]) and doctrine != "grind" and kp_sag <= 0.0 and not (melee != null and melee.engaged):
		want_y = maxf(want_y, ground + float(LOOK_DOWN[pilot_class][1]))  # (THE GROUND UNDER IT: not down into them. No room for it under the beams: a PILOT held there is held at a Destroyer-class's back)
	if not noe and not scripted and latched > 0 and not downed and _holds_up() and not (melee != null and melee.engaged) and propellant > HERD_HOP_FUEL:
		want_y = maxf(want_y, ground + SHAKE_H)  # (over the leaps of the rest while it shakes them off; the ceiling below still caps it)
	if not noe and _thrust() > 0.0:
		if _look_t > 0.0:
			want_y = maxf(want_y, ground + FLY_H)  # (NO LINE OF SIGHT: over what's in the way)
		if _rise_left > 0.0:
			want_y = maxf(want_y, _rise_y)  # (A STEEP FACE: up it on the units)
	if _bomb_hold:
		want_y = ground + 260.0
	if noe and not is_nan(_g_ahead_y):
		want_y = maxf(want_y, maxf(_g_ahead_y, ground) + G_CLEAR)  # (over the Grappler-class's crown on its line, where the sky allows)
	# Hop the Destroyer line: nothing low survives it.
	if _destroyer_near and not _hop_late:
		want_y = maxf(want_y, ground + 26.0)
	_hop -= dt
	if not noe and _hop > 0.0 and not dry_up:
		# (a jink or a shake-off hop: never down under a Destroyer's charge it's hopping)
		want_y = maxf(want_y, ground + 12.0) if _destroyer_near and dz_on else ground + 12.0
	if _legless() and _lifts_off():
		want_y = maxf(want_y, ground + LEGLESS_H)  # (no stumps landing: up on the units; the ceiling caps it below)
	if hvt: Hitch.lap_s("wing.v.want", hvt)
	_ceiling_t -= dt
	if _ceiling_t <= 0.0 and _ceil_ok():
		_ceiling_t = 0.25
		var cus := Time.get_ticks_usec()
		_ceil_res = lasers.feet_at(pos, LaserNet.body_top(model.stance), slot)
		_ceiling = _ceil_res[0]
		if (noe or _fly) and not scripted and hv.length() > 40.0 and int(_ceil_res[1]) >= 0:
			# At NOE speed the sky ahead matters: where we'll be in CEIL_AHEAD s (the ridge we're
			# about to crest), so it's under the line before it gets there, not after (the rule's
			# the player's: _exposure).
			var q: Vector3 = pos + hv * CEIL_AHEAD
			_ceiling = minf(_ceiling, float(lasers.feet_ceiling(q.x, q.z, LaserNet.body_top(model.stance))[0]))
		ceil_us += Time.get_ticks_usec() - cus
		ceil_n += 1
		Hitch.add_s("wing.v.ceil", Time.get_ticks_usec() - cus)
	if jump_lost or fuel_cut():
		# Dead weight: it falls. (Coughing out of propellant, fuel_cut: it sags and bleeds speed while the units are out.)
		if fuel_cut() and agl > 0.5:
			vel.x *= 1.0 - 0.35 * dt
			vel.z *= 1.0 - 0.35 * dt
		vel.y -= 11.0 * dt
		pos.y = maxf(pos.y + vel.y * dt, ground)
		if pos.y <= ground:
			vel.y = 0.0
		agl = pos.y - ground
		return
	if _hd_k >= 0 and _hd_ph != HardDash.PHASE_WIND:
		_hd_vertical(dt, ground, hv)  # (the hard dash: the skim, then down onto its feet)
		return
	if brace_id >= 0 or _ram_plan != Vector2.ZERO:
		if pos.y > ground + 0.05:
			vel.y = move_toward(vel.y, -28.0, 40.0 * dt)
			pos.y = maxf(pos.y + vel.y * dt, ground)
		else:
			pos.y = ground
			vel.y = 0.0
		agl = pos.y - ground
		return  # (THE BRACE: on its feet)
	if melee != null and _fight and panic == "" and (melee.engaged or melee.g != null and melee.g.guarding()):
		melee.vertical(dt, ground)  # (on the legs, low for the drive-by, a jump's arc: under the ceiling)
		return
	if haf and noe and panic == "" and Terrain.interior == null:
		var hh := Hitch.ts()
		Haf.wing_vertical(self, leader, lasers, dt)
		Hitch.lap_s("wing.v.haf", hh)
		return
	if panic == "escape":
		# Away from the swarm, as high as it dares: under the Laser-class line like any other flight (the
		# sortie audit 2026-10-16, THE CAPTAIN'S WING coast D seed 3018: a legless wingmate's escape went
		# up past the 84 m ceiling into a Laser-class group's beam). The HOLD / ENGAGE flight's clamp.
		want_y = maxf(minf(minf(minf(ground + 450.0, _ceiling - 4.0), _tn_roof), DriftCavern.roof_cap(pos, vel, LaserNet.body_top(model.stance))), ground)
		var vy0 := _load_vy(clampf((want_y - pos.y) * 2.0, -10.0, 38.0 * _thrust()))
		vel.y = lerpf(vel.y, vy0, minf(dt * 3.0, 1.0))
		pos.y = maxf(pos.y + vel.y * dt, ground)
		agl = pos.y - ground
		# Above the Laser-class line of sight: they see it, charge, and fire.
		# (only down a line clear of BETA: LaserNet.shooter_at; masked, the charge holds)
		var hs := Hitch.ts()
		var sh: int = lasers.shooter_at(pos, LaserNet.body_top(model.stance), int(_ceil_res[4]), slot) if not lasers.sites.is_empty() and int(_ceil_res[4]) >= 0 and pos.y > float(_ceil_res[3]) + 2.0 else -2
		Hitch.lap_s("wing.v.shooter", hs)
		if _xcall_tick(sh >= 0, dt):
			_say("st_sj_%s_kp_laser" % callsign, XCALL_T - 1.0)  # (the warning, as _exposure's: no laser death without one)
		if sh >= 0:
			_charge += dt
			if _charge >= lasers.charge_at(sh, 1.6 * LaserNet.CHARGE_K) and _end_t < 0.0:
				_charge = -99.0
				lasers.fire_at_wingman(self, sh, true)
		elif sh == -1:
			_charge = maxf(_charge - dt * LaserNet.MASK_BLEED, 0.0) if _charge > 0.0 else _charge
		else:
			_charge = maxf(_charge - dt, 0.0)
		return
	if story_alt >= 0.0:
		# The story's climb: up into the open sky, where nothing was supposed to be watching.
		var vys := clampf((minf(ground + story_alt, DriftCavern.roof_cap(pos, vel, LaserNet.body_top(model.stance))) - pos.y) * 1.2, -30.0, 30.0)
		vel.y = lerpf(vel.y, vys, minf(dt * 2.0, 1.0))
		pos.y = maxf(pos.y + vel.y * dt, ground)
		agl = pos.y - ground
		return
	var hf := Hitch.ts() if hvt else 0
	var cap := _laser_cap(ground)
	if hf: Hitch.lap_s("wing.v.floor", hf)
	if _dza_mode == "hop" and not _dza_c.is_empty():
		want_y = maxf(want_y, _dza_top + DZA_HOP_CLEAR)  # (THE TALL BODY IN THE PATH: over its back, the cap leaving room)
	if _tree_y > -INF and (want_y > ground + 0.5 or agl > 2.0) and _thrust() > 0.0:
		want_y = maxf(want_y, _tree_y + TREE_CLEAR)  # (THE TREES IN THE WAY: over the treetops on its line, where the cap allows)
	want_y = maxf(minf(want_y, cap), ground)
	if wall_y > want_y and latched == 0 and _expose_t < WALL_OVER_EXPOSE * lasers.charge_need(_hold_by):
		want_y = wall_y
	if _dza_mode == "over" and not _dza_c.is_empty() and _thrust() > 0.0:
		want_y = maxf(want_y, _dza_top + DZA_HOP_CLEAR + DZA_OVERSHOOT * _dza_panic)  # (...the last resort: up over the cap, in the Laser-class's sight: _exposure as ever; a panic hop overshoots)
	elif _dza_hang_t > 0.0:
		_dza_hang_t -= dt
		if _thrust() > 0.0 and latched == 0:
			want_y = maxf(want_y, _dza_hang_y)  # (THE PANIC HOP: still up there, past it)
	_pop_cd -= dt
	# (NDIV-4V: SHIDEN-4 in its bay at THE SEAWALL went up to shoot or over the BETA near it, 16 m over the arms: "left the bay", sent
	# back in, for ever. At its supply it stays on its feet; only a Destroyer-class on it or BETA climbing it get it up)
	var at_bay := _at_supply()
	var pop_ok := not at_bay and not noe and not slow_jump and latched == 0 and _expose_t < POP_EXPOSE * lasers.charge_need(_hold_by)
	if not pop_ok and (_popping or (_destroyer_near and _expose_t > 0.0)):
		if _popping:
			_pop_cd = POP_GAP  # (the charge is building: back down under the line, a breath, then again)
		_popping = false
	elif pop_ok:
		var was := _popping
		_popping = not _pop_for.is_empty() and Swarm.balive(_pop_for) and is_same(_target, _pop_for) and _pop_cd <= 0.0
		if _popping:
			want_y = ground + POP_H  # up over the fold for a burst at a Laser-class, before its charge completes
			if not was:
				pops += 1
		elif _destroyer_near and not _hop_late and (_d_last or cap >= ground + LOW_ROOM or not _keeps_low()):
			want_y = maxf(want_y, ground + 26.0)  # (the Destroyer line: up over it, the lasers or not, for as long as the charge allows)
	if _back_y > -INF and pos.y > _back_y - 1.0 and latched == 0 and _thrust() > 0.0 and _expose_t < BACK_EXPOSE * lasers.charge_need(_hold_by):
		want_y = maxf(want_y, _back_y + BACK_CLEAR)  # (ITS BACK STILL UNDER IT: not down onto it)
	if at_bay:
		want_y = ground
	if latched > 0 and PilotMech.load_sink(latched, true, _thrust_base()) > 0.0:
		want_y = ground  # too many on to hold height: a controlled descent, feet first, shaking them
	want_y = maxf(minf(want_y, _tn_roof), ground)
	var vy := _load_vy(clampf((want_y - pos.y) * 3.0, -40.0, 40.0))
	vel.y = lerpf(vel.y, vy, minf(dt * 6.0, 1.0))
	pos.y = maxf(pos.y + vel.y * dt, ground)
	if pos.y <= ground and vel.y < 0.0:
		vel.y = 0.0  # (down on its feet: no sink carried into the next climb)
	agl = pos.y - ground


## Approach: hold the slot on One, with a little human drift.
func _move_formation(dt: float, leader) -> void:
	if _dz_step(dt):
		return  # (up off the ground and out from under a Destroyer: _dz_rise_out)
	if go_delay > 0.0:
		# (the lead leads off first: carrying on as it was; go_delay counts down in _timers)
		pos.x += vel.x * dt
		pos.z += vel.z * dt
		return
	if idle:
		_jitter = _jitter.lerp(Vector3.ZERO, minf(dt, 1.0))
		_hold_slot(dt, _wall_slot(leader.pos + Basis(Vector3.UP, _idle_yaw) * slot_offset, leader), 30.0, 45.0 * _thrust())  # (THE WALL'S SLOTS)
		return
	var lb := Basis(Vector3.UP, leader.yaw)
	_jitter = _jitter.lerp(Vector3(sin(_t * 0.31 + slot_offset.x), 0, cos(_t * 0.23 + slot_offset.z)) * 12.0 * float(sk["drift"]), dt)
	if struggle > 0.0:
		_jitter.x += sin(_t * 1.9) * 60.0 * struggle_k * dt  # sliding out of position, hauled back too hard
	var goal: Vector3 = _wall_slot(leader.pos + lb * (slot_offset + _jitter), leader)  # (THE WALL'S SLOTS: on the walkway with its lead, not under its face)
	_slot_now = goal
	var lead_v := Vector3(leader.vel.x, 0, leader.vel.z)
	if CityNav.on():
		goal = CityNav.route(slot, pos, goal)  # (THE CITY'S ROUTES: by the streets, not into a block)
		lead_v = CityNav.pace(slot, pos, _slot_now, goal, lead_v)  # (...and its lead's speed along them)
	var to: Vector3 = goal - pos
	to.y = 0.0
	# (a rookie's skill: a weaker pull lags the slot, less damping overshoots it)
	var acc := to * (1.1 * float(sk["steer"])) + (lead_v - Vector3(vel.x, 0, vel.z)) * (1.6 * float(sk["damp"]))
	acc = acc.limit_length(45.0 * _thrust())
	acc += _haz_side * NOE_WIT_ACC * _thrust()  # (THE GROUND TO STAY OFF)
	acc = _brk_steer(acc, dt)  # (BREAK TO SHOOT: toward BETA its guns can't bear on; the dodges and the bodies below come first)
	if _d_esc != Vector3.ZERO:
		acc += _d_esc * 90.0 * _thrust()  # (a Destroyer charging the formation: off its line first)
	acc = _dza_steer(acc)  # (THE TALL BODY IN THE PATH: round it, never braking)
	vel.x += acc.x * dt
	vel.z += acc.z * dt
	var hs := Vector2(vel.x, vel.z).length()
	# (catching its slot after a hard turn at full boost: a TSF on the deck tops out about here;
	# in HAF the HAF boost top, or a lead at HAF cruise leaves her own wing behind)
	var top := PilotMech.HAF_BOOST_SPEED if haf and noe else FORMATION_TOP
	# (a paced route: no dash to the slot; but one far off it (back from a panic, the Developer's LASERJAGD note
	# 2026-10-22 #4: 4-6 km out through the whole withdrawal at the lead's pace + 40) flies flat out to catch up)
	if pace_catch > 0.0 and not haf and to.length() < 800.0:
		top = minf(top, maxf(Vector2(leader.vel.x, leader.vel.z).length() + pace_catch, 40.0))
	top = wing_top(top)
	if hs > top:
		# (WINGMEN'S SPEED: eased down to it out of a fight, not all at once)
		var ease_to := top if top >= FORMATION_TOP or pace_catch > 0.0 else maxf(top, hs - 30.0 * dt - acc.length() * dt)
		vel.x *= ease_to / hs
		vel.z *= ease_to / hs
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## The mission's WINGMEN'S SPEED over `top`: only the player's own flight, cruising with nothing near.
func wing_top(top: float) -> float:
	if wing_speed >= top or flight != "wing" or haf or panic != "" or going_home or _near_me < CALM_R or _d_esc != Vector3.ZERO:
		return top
	return wing_speed


func _move_limits(dt: float, leader, hv0: Vector3) -> void:
	_tb_cd -= dt
	# (the reversal wanted is read whatever happens below: the watchdog's WIDEARC, with the limits off too)
	var rev := _want_reversal(leader, hv0) if puppet == null and not story_park and not idle else Vector3.ZERO
	rev_t = rev_t + dt if rev != Vector3.ZERO and _tb_t < 0.0 else 0.0
	if _lim_off or puppet != null or story_park or _crash_t >= 0.0 or jump_lost or flamed_out or _hd_k >= 0 or idle \
			or (melee != null and melee.engaged) or dt <= 0.0:
		_tb_t = -1.0
		return
	var hv := Vector3(vel.x, 0.0, vel.z)
	var hv_in := hv
	# 1. Never into a body: the jink off its line in jump mode (formation flight's own steer already has it)
	if not noe and (_dza_mode == "jink" or _dza_mode == "over") and not _dza_c.is_empty() and _thrust() > 0.0:
		hv += _dza_steer(Vector3.ZERO) * dt
	# 2. The turn burn
	if _tb_t >= 0.0:
		_tb_t += dt
		if _tb_t >= PilotMech.PIVOT_T:
			hv += _tb_dir * TB_ACC * _thrust() * dt  # (round: the units brake it and boost it out the new way)
		tr_flip = 0.2  # (the hull held round: flying on backwards, the units on the new way)
		if (_tb_t >= PilotMech.PIVOT_T and hv.dot(_tb_dir) > 0.5 * hv.length()) or _tb_t > TB_MAX or not noe or _thrust() <= 0.0:
			_tb_t = -1.0
			tr_flip = 0.0
	elif rev != Vector3.ZERO and _tb_cd <= 0.0 and _thrust() > 0.5 and propellant > TB_FUEL and _spin_t < 0.0:
		_tb_roll -= dt
		if _tb_roll <= 0.0:
			_tb_roll = 0.3  # (a moment to see it: once a think)
			var hd := _dza_skill()
			if hd >= TB_MIN_HD and randf() < lerpf(TB_CHANCE.x, TB_CHANCE.y, hd):
				_tb_t = 0.0
				_tb_dir = rev
				_tb_cd = TB_GAP
				tb_n += 1
				pivots += 1
				hv *= PilotMech.PIVOT_KEEP_NOE  # (the player's rotation burn: the flight path kept, a little bled off)
				propellant = maxf(propellant - PilotMech.PIVOT_PROP * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
				tr_flip = 0.2
				if _tb_log:
					LogBatch.out("TURNBURN %.1f %s (%s, hd %.2f) at %.0f m/s: its slot %.0f deg round" % [_t, callsign, pilot_class, hd, hv0.length(), rad_to_deg(hv0.angle_to(rev))])
	# 3. Never slow near BETA
	if noe and _thrust() > 0.0 and _tb_t < 0.0 and pic.near_me < LIM_BETA_R and panic != "escape" and not haf and leader != null and is_instance_valid(leader):
		var floor_v := LIM_FLOOR
		if panic == "" and not going_home:
			floor_v = maxf(floor_v, minf(Vector2(leader.vel.x, leader.vel.z).length() * 0.85, FORMATION_TOP))
		var sh := hv.length()
		if sh < floor_v:
			var s0 := hv0.length()
			var d := hv / sh if sh > 3.0 else (hv0 / s0 if s0 > 3.0 else Vector3(-sin(yaw), 0.0, -cos(yaw)))
			hv = d * minf(sh + LIM_ACC * _thrust() * dt, floor_v)
			lim_floor_s += dt
	# 4. THE TREES IN THE WAY (_tree_think): ones it can't hop under the ceiling: round them by the clear lane, none clear:
	# down to the pace a tree can't hurt (over the floor above: the trees are certain, the herd only near)
	if _tree_dir != Vector3.ZERO or _tree_slow:
		var st := hv.length()
		if st > 1.0:
			if _tree_dir != Vector3.ZERO:
				var ta := (hv / st).signed_angle_to(_tree_dir, Vector3.UP)
				hv = hv.rotated(Vector3.UP, clampf(ta, -TREE_TURN * dt, TREE_TURN * dt))
			elif st > TREE_SAFE_V:
				hv *= maxf(st - TREE_BRAKE * maxf(_thrust(), 0.5) * dt, TREE_SAFE_V) / st
	if hv != hv_in:
		pos.x += (hv.x - hv_in.x) * dt  # (the move step already moved it this tick: the difference)
		pos.z += (hv.z - hv_in.z) * dt
		vel.x = hv.x
		vel.z = hv.z


func _move_fight(dt: float, leader) -> void:
	if _dz_step(dt):
		return  # (dashing out of a charge's line)
	if rescue_role == "rescue" and rescue_t != null and is_instance_valid(rescue_t):
		_move_rescue(dt)
		return
	if story_post != Vector3.INF:
		_hold_post(dt)
		return
	if idle:
		var fl0: Vector3 = _flank_spot()
		_hold_slot(dt, _wall_slot(leader.pos + Basis(Vector3.UP, _idle_yaw) * fl0, leader), 16.0 * maxf(_legs(), 0.3), 25.0 * float(sk["fight_accel"]))  # (THE WALL'S SLOTS)
		return
	if _tac_able():
		_move_tac(dt, leader)  # (HOLD / ENGAGE: see ENGAGE_IN)
		return
	var fid := float(sk["fidget"])
	_orbit += dt * 0.6 * (0.5 + 0.5 * fid)  # (a calm pilot's weave is slower as well as smaller)
	var weave := Vector3(sin(_orbit * 1.3 + slot) * 28.0, 0, cos(_orbit + slot * 2.0) * 22.0) * float(sk["drift"]) * fid
	var lb := Basis(Vector3.UP, _frame_yaw(leader))
	var fl: Vector3 = _flank_spot()
	var spot: Vector3 = leader.pos + lb * (fl + weave) + Vector3(leader.vel.x, 0, leader.vel.z) * 0.5
	var fk := float(sk["flank"])
	if fk > 0.0 and not _target.is_empty() and story_post == Vector3.INF:
		# Aggressive flanking: off the line from the lead to its target, out to that side and in a little,
		# so it rakes them from the flank (the side it already stands on).
		var tl: Vector3 = Swarm.bpos(_target) - leader.pos
		tl.y = 0.0
		if tl.length() > 40.0:
			var tn := tl.normalized()
			var sd := Vector3(-tn.z, 0, tn.x)
			var on := signf((spot - leader.pos).dot(sd) + 0.01)
			spot += (sd * on * 45.0 + tn * 25.0) * fk
	spot += _dz_shift  # (out of the lane of any charge coming down on it: fight it from the side)
	spot = _wall_slot(spot, leader)  # (THE WALL'S SLOTS)
	_slot_now = spot
	if CityNav.on():
		var hnv := Hitch.ts()
		spot = CityNav.route(slot, pos, spot)  # (THE CITY'S ROUTES)
		Hitch.lap_s("wing.mv.nav", hnv)
	var to := spot - pos
	to.y = 0.0
	var want: Vector3
	var distance := to.length()
	var travel := to.limit_length(1.0)
	var speed_limit := 110.0 * _legs()
	if fid < 1.0:
		# (calm: it rides along with the lead and closes on its spot; no restless floor that has it
		# overshooting the spot and swinging back every second, only a slow one round the weave)
		var lv := Vector3(leader.vel.x, 0, leader.vel.z)
		want = lv + travel * minf(distance * 0.9, speed_limit)
		var floor_v := 22.0 * fid
		if want.length() < floor_v and distance > 6.0:
			want = want.normalized() * floor_v if want.length() > 0.1 else Vector3.ZERO
	else:
		want = travel * minf(distance * 1.2, speed_limit)
		if want.length() < 22.0:
			want = want.normalized() * 22.0 if want.length() > 0.1 else Vector3(cos(_t), 0, sin(_t)) * 22.0  # keep moving
	if _back_off != Vector3.ZERO:
		want += _back_off * 30.0  # a target too steep under the guns: open the range
	if _stall > 0.0:
		want = _stall_dir  # a rookie's muddle: stopped dead, or off the wrong way
	if _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)  # off the Destroyer's line, flat out, before anything else
	want = _leg_speed_limit(want)
	var hv := Vector3(vel.x, 0, vel.z)
	var dv := (want - hv).limit_length((110.0 if _d_esc != Vector3.ZERO else 70.0) * dt * (0.5 if _crippled() else 1.0) * float(sk["fight_accel"]))
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## THE CREST'S NOT WORTH THE ROUNDS (the Developer's playtest 2026-11-27, report #12: "aces are shooting ad destroyers
## head on probably ab it too much, more flanking? or not wasting bullets"): a pilot of CREST_SAVE_CLS never picks a
## Destroyer-class she'd be shooting in its armoured front (Swarm.frontal: within CREST_ARC_DEG of its nose, where 36 mm
## does 2 %): she takes another target (one she has the side or the back of scores +80 as ever, and her fight spot is
## already out on the flank: sk "flank") or holds her fire. Still shot head on: one charging (D_TRAMPLE_V and up) with a
## pilot in its lane (Swarm.destroyer_charging's lane and horizon: the danger range), the order's focus, and berserk.
## The other classes: as before (its front -500: shot when there's nothing better). One rule, every mission.
## The flanking half: THE CREST: ROUND TO ITS FLANK (_cf_think, below).
## crest_hold_t: when a pick last passed one over (WingWatch: holding fire on a crest isn't IDLE).
const CREST_SAVE_CLS := ["ACE", "KENSEI"]
const CREST_DANGER_S := 3.5  # s of its charge ahead of it: Swarm.destroyer_charging's horizon


func _crest_waste(c: Dictionary, p: Vector3) -> bool:
	if not (pilot_class in CREST_SAVE_CLS) or berserk or is_same(c, focus_c) or not Swarm.frontal(c, p - pos):
		return false
	var v := float(Swarm.bv_or(c, 0.0))
	if v < Swarm.D_TRAMPLE_V:
		return true  # (not charging: no threat to anyone yet)
	var cf := Vector3(-sin(float(Swarm.byaw(c))), 0.0, -cos(float(Swarm.byaw(c))))
	var lane := float(Swarm.KINDS["destroyer"]["r"]) + 14.0
	var mates: Array = Game.wing.duplicate()
	mates.append(Game.player)
	for m in mates:
		if m == null or not is_instance_valid(m) or not bool(m.get("alive")):
			continue
		var mp = m.get("pos")
		if not (mp is Vector3):
			continue
		var d := Vector3(mp.x - p.x, 0.0, mp.z - p.z)
		var at := d.dot(cf)
		if at > -6.0 and at < v * CREST_DANGER_S + 30.0 and (d - cf * at).length() < lane:
			return false  # (charging down on a pilot: stopping it is worth the rounds)
	return true


## THE CREST: ROUND TO ITS FLANK (report #12's other half, "more flanking?"): a pilot of CREST_SAVE_CLS in the jump-mode
## fight (HOLD / ENGAGE's ENGAGE: never in formation flight, on a line post, a story post, a rescue, the panic) works
## round a Destroyer-class to its flank and stays on it: the nearer side, never across its nose, CF_R_MIN-CF_R_MAX m
## off it (the range she had), her ENGAGE spot stepped round it CF_STEP at a time (_move_tac's own moves: the
## boost-skim, the jump units where the sky's open) till she's CF_DONE round from its nose, where the pick's side /
## back score takes it (CF_PICK on top: it's hers from there). Then she keeps that flank (it turns: her spot follows it
## at CF_ANG) while it lives, CF_HOLD_S at most. Which one (_cf_blocks), with or without a target of her own:
##   - one she's already off the crest of (not Swarm.frontal) within CF_R_TAIL, at any speed (the one that has just
##     gone by her): she takes its flank and keeps it;
##   - else one whose front she passed over (_crest_waste) within CF_R that isn't charging (under D_TRAMPLE_V:
##     standing, marching with its herd, braked after a charge and swinging round).
## A charging one's front is never gone round (the dodge's and the head-on rule's; in a real fight that's nearly all
## of them, the tally of 2026-11-27: 97 % of the fronts her picks passed over). While the one she's on is charging:
## her way (inside CF_AT of its nose), given up; not her way, no chase on the units through the others' charges (her
## spot CF_CHASE from her at most: a step on the legs), her guns on its flank while it's in reach.
## Bounded: CF_TRY_S to get round (a Destroyer-class that keeps turning its front to her isn't orbited for ever), one
## side only, CF_GAP s between tries, CF_SAME_GAP s before the same one again. Given up, and left for another target
## as before: it turns its front back on her (inside CF_LOST) or its nose past her, it charges her way, her guns are
## on another for CF_OFF_S, she's CF_R + 150 m off it or CF_LEASH from the lead, or BETA stand where she'd stand
## (more than CF_CLEAR_N within CF_CLEAR_R of the spots, at the start and every think: never into a herd after it).
## The other classes: unchanged. --wingtac-log: WINGFLANK START / ROUND / END lines and the WINGFLANK TALLY (_cf_diag).
const CF_R := 400.0  # m: one she passed over inside this
const CF_R_MIN := 150.0
const CF_R_MAX := 300.0
const CF_ANG := deg_to_rad(125.0)  # round from its nose she stands (the pick's side / back score starts ~102)
const CF_DONE := deg_to_rad(112.0)  # round: she has its flank
const CF_LOST := deg_to_rad(75.0)  # on its flank and it's turned this far back on her: given up
const CF_CROSS := deg_to_rad(20.0)  # it's turned its nose this far past her: given up (never across it)
const CF_STEP := deg_to_rad(60.0)  # her spot this far round it ahead of her (far enough to skim / fly to)
const CF_AT := deg_to_rad(35.0)  # it's charging and she's this near its nose: given up (Swarm.D_CHARGE_ARC and a little)
const CF_TRY_S := 9.0
const CF_HOLD_S := 10.0
const CF_OFF_S := 3.0  # s on its flank with her guns on another: given up
const CF_GAP := 20.0
const CF_SAME_GAP := 30.0
const CF_FRESH := 1.7  # s: the pick saw it this lately (a pick every 0.8-1.6 s)
const CF_LEASH := 650.0  # m from the lead at most
const CF_CLEAR_R := 70.0
const CF_CLEAR_N := 4
const CF_R_TAIL := 400.0  # m: one she's off the crest of already, inside this
const CF_CHASE := 60.0  # m: her spot no further from her than this while it's charging (well under FLY_MIN_D: a step on the legs)
var _cf_seen_t := -100.0  # when the pick last passed over a slow one's front (_cf_seen)
const CF_PICK := 150.0  # the pick's score for the one she's worked round, from off its crest
var _cf_flank: Dictionary = {}  # the nearest one the last pick saw from off its crest (not Swarm.frontal)
var _cf_flank_d := INF
var _cf_flank_t := -100.0
var _cf_mine := false  # the one she's on was her target at the last think
var _cf_off_t := 0.0  # s on its flank with another target


## (WingWatch: on her way round one she isn't IDLE)
func cf_moving() -> bool:
	return not _cf_c.is_empty() and not _cf_shot


func _cf_spot(c: Dictionary, side: float, ang: float, rad: float) -> Vector3:
	var f := Vector3(-sin(float(Swarm.byaw(c))), 0.0, -cos(float(Swarm.byaw(c))))
	var cp: Vector3 = Swarm.bpos(c)
	return Vector3(cp.x, pos.y, cp.z) + (f * cos(ang) + Vector3(-f.z, 0.0, f.x) * side * sin(ang)) * rad


## "" the way round that side is clear; else why not ("leash", "herd").
func _cf_clear(swarm: Swarm, c: Dictionary, side: float, rad: float, leader, a0 := 0.0) -> String:
	for ang in [CF_ANG * 0.5, clampf(a0, CF_ANG, deg_to_rad(170.0))]:
		if ang < a0:
			continue  # (a0: how far round it she is already: only the spots still ahead of her)
		var sp := _cf_spot(c, side, ang, rad)
		if Vector2(sp.x - leader.pos.x, sp.z - leader.pos.z).length() > CF_LEASH:
			return "leash"
		if _cf_crowd(swarm, c, sp):
			return "herd"
	return ""


## BETA standing thick where she'd stand: more than CF_CLEAR_N live ones (not the one she's after) within CF_CLEAR_R.
func _cf_crowd(swarm: Swarm, c: Dictionary, sp: Vector3) -> bool:
	var n := 0
	for o in _pg_near(swarm, sp, CF_CLEAR_R):
		if not is_same(o, c) and _real(o, swarm):
			n += 1
			if n > CF_CLEAR_N:
				return true
	return false


## Why no flank starts this think ([]: it starts; _cf_try_* set). all: every reason that holds, not only the first
## (--wingtac-log's WINGFLANK TALLY). The one she'd take: one she already has off its crest (_cf_flank) before one
## whose front she passed over (_cf_seen); neither charging.
var _cf_try_c: Dictionary = {}
var _cf_try_side := 1.0
var _cf_try_r := 0.0
var _cf_try_d := 0.0
var _cf_try_kind := ""


func _cf_blocks(leader, swarm: Swarm, can: bool, all: bool) -> Array:
	var c0: Dictionary = {}
	var d0 := INF
	var tail := false
	if not _cf_flank.is_empty() and _t - _cf_flank_t <= CF_FRESH and _real(_cf_flank, swarm):
		var pf: Vector3 = Swarm.bpos(_cf_flank)
		var df := Vector2(pos.x - pf.x, pos.z - pf.z).length()
		if df <= CF_R_TAIL and df > 1.0:
			c0 = _cf_flank
			d0 = df
			tail = true
	if c0.is_empty():
		if _cf_seen.is_empty() or _t - _cf_seen_t > CF_FRESH or not _real(_cf_seen, swarm):
			return ["no slow one seen (charging ones: %s)" % ("some" if _t - crest_hold_t <= CF_FRESH else "none")]
		var ps: Vector3 = Swarm.bpos(_cf_seen)
		d0 = Vector2(pos.x - ps.x, pos.z - ps.z).length()
		if d0 > CF_R or d0 < 1.0:
			return ["seen, out of range"]
		c0 = _cf_seen
	if float(Swarm.bv_or(c0, 0.0)) >= Swarm.D_TRAMPLE_V and not tail:
		return ["it has started its charge"]  # (since the pick: the dodge's and the head-on rule's, never gone round)
	_cf_try_kind = "flank" if tail else "front"
	var out: Array = []
	if not can:
		out.append("she can't: " + _cf_cant())
		if not all:
			return out
	if _cf_cd > 0.0:
		out.append("cooldown")
		if not all:
			return out
	if is_same(c0, _cf_last) and _t - _cf_last_t < CF_SAME_GAP:
		out.append("the same one again")
		if not all:
			return out
	var p0: Vector3 = Swarm.bpos(c0)
	var rel0 := Vector3(pos.x - p0.x, 0.0, pos.z - p0.z)
	# (a target of her own doesn't keep her from it (till 2026-11-27 only when this one was the nearest threat to her or
	# the lead: in a herd she always has a target, and that was most of what stopped her): CF_GAP paces it)
	var f0 := Vector3(-sin(float(Swarm.byaw(c0))), 0.0, -cos(float(Swarm.byaw(c0))))
	var lat := rel0.dot(Vector3(-f0.z, 0.0, f0.x))
	var side := signf(lat) if absf(lat) > 3.0 else (1.0 if slot % 2 == 0 else -1.0)  # (the nearer side; dead ahead of it: by her slot)
	var rad := clampf(d0, CF_R_MIN, CF_R_MAX)
	var a0 := atan2(absf(lat), rel0.dot(f0))  # (0 dead ahead of it)
	var blk := _cf_clear(swarm, c0, side, rad, leader, a0)
	if blk != "":
		# (BETA on the way round; the other side only from near enough in front of it that it's no crossing)
		if tail or absf(lat) > d0 * 0.35:
			out.append("the way round: " + blk)
		else:
			var blk2 := _cf_clear(swarm, c0, -side, rad, leader, a0)
			if blk2 != "":
				out.append("the way round: " + blk + " / " + blk2)
			side = -side
	_cf_try_c = c0
	_cf_try_side = side
	_cf_try_r = rad
	_cf_try_d = d0
	return out


func _cf_cant() -> String:
	if not _fight:
		return "not in the fight (formation)"
	if not _tac_able():
		return "no HOLD / ENGAGE (post, panic, scripted ...)"
	if tac != "engage":
		return "on HOLD"
	if order_push >= 0.0:
		return "the lead's order"
	if idle:
		return "idle"
	if latched > 0:
		return "latched"
	if rescue_role != "":
		return "rescue"
	if melee != null and melee.engaged:
		return "blade"
	return "down / pinned / legs / thrust"


## --wingtac-log: every think with no flank on, why (every reason that holds; "only: x" when it's the one thing in the
## way), by which one she'd take (flank: one she has off its crest; front: a slow one she passed over); the running
## count printed every 30 s. "pick: D ..." counts the Destroyer-class her picks weighed, by aspect and speed;
## "D dead: ..." her Destroyer-class targets that died, by where she stood to them.
var _cf_tally: Dictionary = {}
var _cf_dead: Dictionary = {}


func _cf_count(k: String) -> void:
	_cf_tally[k] = int(_cf_tally.get(k, 0)) + 1


func _cf_diag(leader, swarm: Swarm, can: bool) -> void:
	var T := _cf_tally
	_cf_count("thinks")
	_cf_count("tac " + (tac if _fight else "formation"))
	if not _cf_c.is_empty():
		_cf_count("on a flank move")
	else:
		var why := _cf_blocks(leader, swarm, can, true)
		if why.is_empty():
			_cf_count(_cf_try_kind + ": would start")
		elif String(why[0]).begins_with("no slow one seen") or why[0] == "seen, out of range" or why[0] == "it has started its charge":
			_cf_count(String(why[0]))
		else:
			_cf_count(_cf_try_kind + " in range")
			if why.size() == 1:
				_cf_count(_cf_try_kind + " only: " + String(why[0]))
			for k in why:
				_cf_count(_cf_try_kind + ": " + String(k))
	if int(T["thinks"]) % 100 == 0:
		var ks: Array = T.keys()
		ks.sort()
		var s := ""
		for k in ks:
			s += " | %s %d" % [k, int(T[k])]
		LogBatch.out("WINGFLANK TALLY %.0f %s (%s) starts %d round %d%s" % [_t, callsign, pilot_class, cf_n, cf_ok, s])


func _cf_end(why: String) -> void:
	if _tac_log:
		LogBatch.out("WINGFLANK %.1f %s (%s) END: %s (%s side, %.1f s %s, it %.0f m/s, %.0f m off, her hull %.0f%%)" % [_t, callsign, pilot_class, why, "right" if _cf_side > 0.0 else "left", _cf_t,
			"on its flank" if _cf_shot else "on the way round", float(Swarm.bv_or(_cf_c, 0.0)), Swarm.bpos(_cf_c).distance_to(pos), hull_frac() * 100.0])
	_cf_last = _cf_c
	_cf_last_t = _t
	_cf_c = {}
	_cf_shot = false
	_cf_cd = CF_GAP
	_tac_off_v = Vector3.INF  # (her ENGAGE spot planned afresh, next think)
	_tac_plan_t = 0.0


## Every think (0.3 s), after _tac_think.
func _cf_think(leader, swarm: Swarm) -> void:
	_cf_cd -= 0.3
	if not (pilot_class in CREST_SAVE_CLS):
		return
	var can: bool = _tac_able() and tac == "engage" and order_push < 0.0 and not idle and latched == 0 and rescue_role == "" and not downed and not pinned \
		and not (melee != null and melee.engaged) and not _legless() and _thrust() > 0.4
	if _tac_log:
		_cf_diag(leader, swarm, can)
	if _cf_c.is_empty():
		if not _cf_blocks(leader, swarm, can, false).is_empty():
			return
		_cf_c = _cf_try_c
		_cf_side = _cf_try_side
		_cf_r = _cf_try_r
		_cf_t = 0.0
		_cf_shot = false
		_cf_mine = false
		_cf_off_t = 0.0
		cf_n += 1
		if _tac_log:
			LogBatch.out("WINGFLANK %.1f %s (%s) START: %s a Destroyer-class %.0f m off, %.0f m/s, %s (%s)" % [_t, callsign, pilot_class,
				("onto the %s flank of" if _cf_try_kind == "flank" else "round the %s of") % ("right" if _cf_side > 0.0 else "left"), _cf_try_d,
				float(Swarm.bv_or(_cf_c, 0.0)), "off its crest already" if _cf_try_kind == "flank" else "its front to her",
				"no other target" if _target.is_empty() else "a target of her own"])
	_cf_t += 0.3
	var c := _cf_c
	if not bool(Swarm.balive_or(c, false)) or not _real(c, swarm):
		_cf_end(("it's dead" + (", her target" if _cf_mine else ", not her target")) if not bool(Swarm.balive_or(c, false)) else "it's gone")
		return
	_cf_mine = is_same(_target, c)
	_cf_off_t = 0.0 if _cf_mine or not _cf_shot else _cf_off_t + 0.3
	if _cf_off_t > CF_OFF_S:
		_cf_end("her guns are on another")  # (on its flank and it isn't the one she's shooting: no standing there for it)
		return
	if not can:
		_cf_end("she broke off (%s)" % _cf_cant())
		return
	var cp: Vector3 = Swarm.bpos(c)
	var rel := Vector3(pos.x - cp.x, 0.0, pos.z - cp.z)
	var f := Vector3(-sin(float(Swarm.byaw(c))), 0.0, -cos(float(Swarm.byaw(c))))
	var a := atan2(rel.dot(Vector3(-f.z, 0.0, f.x)) * _cf_side, rel.dot(f))  # (0 dead ahead of it, + round her side)
	if a < 0.0 and -a >= CF_DONE:
		_cf_side = -_cf_side  # (behind it, the other side of its tail: that flank then)
		a = -a
	if rel.length() > CF_R + 150.0:
		_cf_end("out of reach")
		return
	if a < -CF_CROSS:
		_cf_end("it turned its nose past her")
		return
	if float(Swarm.bv_or(c, 0.0)) >= Swarm.D_TRAMPLE_V and a < CF_AT:
		_cf_end("it's charging her way")  # (the dodge's and the head-on rule's)
		return
	if not _cf_shot:
		if a >= CF_DONE:
			_cf_shot = true
			cf_ok += 1
			_retarget = 0.0  # (a look at once: it's worth the rounds from here)
			_pick_cd = 0.0
			if _tac_log:
				LogBatch.out("WINGFLANK %.1f %s (%s) ROUND: on its %s flank after %.1f s, %.0f m off, %.0f m/s" % [_t, callsign, pilot_class, "right" if _cf_side > 0.0 else "left", _cf_t, rel.length(), float(Swarm.bv_or(c, 0.0))])
			_cf_t = 0.0
		elif _cf_t > CF_TRY_S:
			_cf_end("it kept its front to her")
			return
	elif a < CF_LOST:
		_cf_end("it turned its front back on her")
		return
	elif _cf_t > CF_HOLD_S:
		_cf_end("long enough on it")
		return
	var sp := _cf_spot(c, _cf_side, clampf(a, CF_ANG, deg_to_rad(170.0)) if _cf_shot else minf(maxf(a, 0.0) + CF_STEP, deg_to_rad(170.0)), _cf_r)
	if float(Swarm.bv_or(c, 0.0)) >= Swarm.D_TRAMPLE_V:
		# (it has launched, not her way: no chasing a charge on the units through the others' charges (a pilot flew into a
		# Destroyer-class's back at it, LASERJAGD - HORDE headless 2026-11-27): a step on the legs at most, her guns on its
		# flank while it's in reach)
		var to_sp := Vector3(sp.x - pos.x, 0.0, sp.z - pos.z)
		if to_sp.length() > CF_CHASE:
			sp = pos + to_sp.normalized() * CF_CHASE
	if Vector2(sp.x - leader.pos.x, sp.z - leader.pos.z).length() > CF_LEASH:
		_cf_end("too far from the lead")
		return
	if _cf_crowd(swarm, c, sp):
		_cf_end("BETA where she'd stand")  # (it has run in among its herd: never in there after it)
		return
	_tac_off_v = Vector3(sp.x - leader.pos.x, 0.0, sp.z - leader.pos.z)


# A successful ordinary sight check can also serve the immediate tracking
# check in this same _shoot call. A jump peek or a retained lock cannot.
var _pick_clear_at := Vector3.INF


## Pick a target like a pilot would: whatever is near One first, then big threats nearby. Only
## what it could really hit: a creature out of the mass and awake, inside PICK_R, and in sight (the
## best few by score are checked for a sight line, best first: a hill or a building between them,
## the next one).
func _pick_target(leader, swarm: Swarm, eye: Vector3) -> Dictionary:
	if not focus_c.is_empty() and not bool(Swarm.balive_or(focus_c, true)):
		focus_c = {}  # (an order's focus that's died: dropped here for every flight, the Developer's playtest 2026-11-11 "dudes facing the wall lol, they not doing much": DEADTGT)
	if TunnelSwarm.live != null or HiveDefences.live != null:
		# (the Hive's tunnels: their BETA first, then the turrets and pustules in the way)
		var t_pick: Dictionary = TunnelSwarm.live.pick_for(eye, PICK_R, self) if TunnelSwarm.live != null else {}
		if t_pick.is_empty() and HiveDefences.live != null:
			t_pick = HiveDefences.live.pick_for(eye, 340.0)
		if HiveDefences.live != null and (t_pick.is_empty() or Swarm.bpos(t_pick).distance_to(eye) > BOSS_CLEAR_R):
			var boss := HiveDefences.live.boss_pick(eye, RIFLE_R - MUZZLE_OFF - 10.0)  # (nothing close: its guns on the Superior)
			if not boss.is_empty():
				t_pick = boss
		return t_pick
	if _HALF_H.is_empty():
		_HALF_H = _half_heights()  # (Swarm.KINDS is a static var now, scaled at its own load: read it once it's there)
	# WINGPICK (THE BETA STORE, stage 3): the pool, the sample and the scores in one C++ pass over the store's arrays
	# (WingGrid.pick_*, native/swarm/src/wing_pick.cpp); --swarm=gd / --wing-pick=gd: the GDScript's below.
	if _pk == null and not _pgn_tried:
		_pg_fresh(swarm)
	if _pk == null or (keep_on and not _target.is_empty() and _bid(_target) < 0 and _HALF_H.has(String(Swarm.bkind_or(_target, "")))):
		return _pick_gd(leader, swarm, eye)  # (or it's on a look-alike of a BETA that isn't in the store: the walk weighs it as it is)
	return _pick_native(leader, swarm, eye)


## A BETA of the store's id (-1: none, or a look-alike target with its own "pos": a Fort-class's knee, a Heavy
## Laser-class's eye, the Hive's): what WINGPICK can tell apart in its pool.
static func _bid(c: Dictionary) -> int:
	if c.is_empty() or c.has("pos") or not c.has("id"):
		return -1
	return c["id"]


func _own_look() -> float:
	return OWN_LOOK_FAR if Engine.get_physics_frames() < far_look else OWN_LOOK


## WINGPICK: _pick_gd's pool, sample and scores in C++ (the same candidates in the same order with the same scores),
## then its keep and its tries (the sight lines stay here: the city, THE SEAWALL, the ground, the buildings).
func _pick_native(leader, swarm: Swarm, eye: Vector3) -> Dictionary:
	var hp := Hitch.ts()
	_pg_fresh(swarm)
	var lp: Vector3 = leader.pos
	var pn: int = _pk.pick_pool(lp, pos, 420.0, _own_look(), PICK_CAP, PICK_CLOSE)
	var rnd := 0.0
	if pn < 0:
		rnd = randf()
	var tid := _bid(_target)
	var add := -1
	if keep_on and tid >= 0 and Swarm.balive_or(_target, false) and _HALF_H.has(String(Swarm.bkind_or(_target, ""))) \
			and not _target.has("tun") and not _target.has("def"):
		add = tid  # (the one it's on is always weighed)
	var v := PackedVector3Array([pos, lp, eye, Vector3(-sin(story_face), 0, -cos(story_face)) if story_post != Vector3.INF else Vector3.ZERO])
	if not WingHazards.off:
		_mates_look()
	for w in Game.wing if WingHazards.off else _mates_hurt:
		if not is_instance_valid(w) or not (w is Wingman) or w == self or not w.alive or w.phase != "mech":
			continue
		if (w.downed or int(w.latched) > 0) and not w.down_fatal and (w.pos as Vector3).distance_to(pos) < MATE_EATEN_R:
			v.append(w.pos)
	if rescue_role != "" and rescue_t != null and is_instance_valid(rescue_t) and not (rescue_t.pos as Vector3).is_equal_approx(pos):
		v.append(rescue_t.pos)
	if hp: hp = Hitch.lap2(_pk_lab[0], hp)
	var hunt := _PK_NONE
	if hunt_nest >= 0:
		hunt = PackedInt32Array()
		for c in swarm.lasers:
			if Swarm.balive(c) and Swarm.bdet(c) and int(swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == hunt_nest and Swarm.bpos(c).distance_to(pos) < (STRIKE_PICK_R if doctrine == "strike" else PICK_R):
				hunt.append(int(c["id"]))
	_cf_seen = {}
	_cf_seen_d = INF
	_cf_flank = {}
	_cf_flank_d = INF
	var ace := pilot_class in CREST_SAVE_CLS
	if _tac_log and ace:
		_cf_count("picks")
	# The native scorer can also add the current target, crews near mates
	# and hunted lasers. Skip it only when all four sources are empty.
	if pn == 0 and add < 0 and v.size() == 4 and hunt.is_empty():
		_pop_for = {}
		if hp: Hitch.lap_s(_pk_lab[1], hp)
		return {}
	var hbi := hull_basis().inverse()
	var yl := yaw_limit()
	var on_post := story_post != Vector3.INF
	var r: Array = _pk.pick_score(PackedFloat64Array([rnd, PICK_R, STRIKE_PICK_R, 1.0 if doctrine == "strike" else 0.0, 1.0 if noe else 0.0, yl,
		1.0 if keep_on else 0.0, 1.0 if on_post else 0.0, 1.0 if on_post and not berserk else 0.0, _bid(_iff_bad), _bid(focus_c),
		-1 if _tac_off else tid, add, 1.0 if ace else 0.0, 1.0 if SeawallSite.current != null else 0.0, MATE_CREW_R, MATE_EATEN_BONUS,
		FOCUS_SCORE, TARGET_STICK, PilotMech.AIM_PITCH_LO, PilotMech.AIM_PITCH_HI, _PK_CREST_COS, WingDecide.NOE_AHEAD, WingDecide.NOE_AHEAD_MAX,
		PICK_CAP]), hbi, v, hunt)
	var ids: PackedInt32Array = r[0]
	var scores: PackedFloat32Array = r[1]
	var special: PackedInt32Array = r[2]
	var cr: Array = swarm.creatures
	for si in special:
		scores[si] = _pick_score_one(cr[ids[si]], swarm, eye, lp, hbi, yl, v, ace)
	if hp: hp = Hitch.lap2(_pk_lab[1], hp)
	_spread_fire(ids, scores, tid)
	var keep: bool = keep_on and not _target.is_empty() and _sight_ok and is_same(_sight_for, _target)
	var top: PackedFloat64Array = _pk.pick_top(scores, tid if keep else -1, PICK_TRIES)
	if keep and top[0] >= 0.0 and WingDecide.keep_vs(top[1], scores[int(top[0])], _dza_skill()):
		if hp: Hitch.lap_s(_pk_lab[2], hp)
		return _target
	_pop_for = {}
	for ti in range(2, top.size()):
		var c: Dictionary = cr[ids[int(top[ti])]]
		var point := _aim_point(c)
		if _sight(eye, point):
			_pick_clear_at = point
			if hp: Hitch.lap_s(_pk_lab[2], hp)
			return c
		if Swarm.bkind(c) == "laser" and _pop_can() and _sight(eye + Vector3(0, POP_H, 0), point):
			_pop_for = c  # (hidden from the ground, in sight from a hop: the pop-up)
			if hp: Hitch.lap_s(_pk_lab[2], hp)
			return c
	if hp: Hitch.lap_s(_pk_lab[2], hp)
	return {}


## WINGPICK: one candidate's score as _pick_gd's walk gives it (-INF: passed over), for the few the C++ pass leaves
## to the GDScript: a Laser-class (THE SCREEN), an ace's Destroyer-class (THE CREST's pass and the flank's notes),
## a story's Grappler-class. v: [.., .., .., .., the mates being eaten ...] (_pick_native's).
func _pick_score_one(c: Dictionary, swarm: Swarm, eye: Vector3, lp: Vector3, hbi: Basis, yl: float, v: PackedVector3Array, ace: bool) -> float:
	var p: Vector3 = Swarm.bpos(c)
	var d_me := p.distance_to(pos)
	if (d_me > PICK_R and not (doctrine == "strike" and d_me < STRIKE_PICK_R and Swarm.bkind(c) == "laser")) or not _real(c, swarm):
		return -INF
	var kind := Swarm.bkind(c)
	if kind == "laser" and Game.lasers != null:
		if d_me > (STRIKE_PICK_R if doctrine == "strike" else LZ_PICK_R):
			return -INF
		if (Game.lasers as LaserNet).screened(c, eye):
			Game.lasers.screen_skips += 1
			return -INF
	var to_one := p.distance_to(lp)
	var score := -to_one * 1.2 - d_me * 0.6
	var lt := hbi * (p + Vector3(0, float(_HALF_H[kind]) + float(Swarm.blift_or(c, 0.0)), 0) - eye).normalized()
	var lpitch := asin(clampf(lt.y, -1.0, 1.0))
	var lyaw := atan2(-lt.x, -lt.z)
	if noe and (lpitch < PilotMech.AIM_PITCH_LO or lpitch > PilotMech.AIM_PITCH_HI or absf(lyaw) > yl):
		return -INF
	score -= absf(rad_to_deg(lyaw)) * 0.4
	if noe and keep_on:
		score += WingDecide.noe_ahead(d_me * cos(lyaw))
	if lpitch < PilotMech.AIM_PITCH_LO:
		score -= 40.0 if story_post == Vector3.INF else 160.0
	for ei in range(4, v.size()):
		if p.distance_to(v[ei]) < MATE_CREW_R:
			score += MATE_EATEN_BONUS
			break
	if story_post != Vector3.INF and not berserk and d_me > 1.0:
		score += 60.0 * Vector3(p.x - pos.x, 0, p.z - pos.z).normalized().dot(Vector3(-sin(story_face), 0, -cos(story_face)))
	if is_same(c, _iff_bad):
		return -INF
	if is_same(c, focus_c):
		score += FOCUS_SCORE
	if is_same(c, _target) and not _tac_off:
		score += TARGET_STICK
	match kind:
		"grappler":
			if c.get("sneak") == self:
				return -INF
			if c.get("rush_on") != null and c.get("rush_on") != self:
				return -INF
			score += 70.0 if to_one < 200.0 or d_me < 120.0 else 0.0
		"laser":
			score += 400.0
			if focus_blob >= 0 and int(Swarm.bblob(c)) == focus_blob:
				score += 900.0 + to_one * 1.2
			if hunt_nest >= 0 and int(swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == hunt_nest:
				score += 900.0 + to_one * 1.2
		"tank":
			score += 50.0 if Swarm.bair(c) else 15.0
		"destroyer":
			var d_front := Swarm.frontal(c, p - pos)
			if _tac_log and ace:
				_cf_count("pick: D " + ("front" if d_front else "side/back") + (" charging" if float(Swarm.bv_or(c, 0.0)) >= Swarm.D_TRAMPLE_V else " slow") + (" <=400" if d_me <= CF_R else " >400"))
			var d_slow := float(Swarm.bv_or(c, 0.0)) < Swarm.D_TRAMPLE_V
			if ace and not d_front:
				if d_me < _cf_flank_d:
					_cf_flank = c
					_cf_flank_d = d_me
					_cf_flank_t = _t
				if is_same(c, _cf_c):
					score += CF_PICK
			if _crest_waste(c, p):
				crest_hold_t = _t
				if d_me < _cf_seen_d and d_slow:
					_cf_seen = c
					_cf_seen_d = d_me
					_cf_seen_t = _t
				return -INF
			var fwd := Vector3(-sin(float(Swarm.byaw(c))), 0, -cos(float(Swarm.byaw(c))))
			if SeawallSite.current != null:
				score += -500.0 if Swarm.frontal(c, p - pos) else 80.0
			else:
				score += 80.0 if (pos - p).normalized().dot(fwd) < -0.2 else -500.0
	return score


## _pick_target's own walk in GDScript (WINGPICK's fallback: --swarm=gd / --wing-pick=gd, a look-alike target kept on).
func _pick_gd(leader, swarm: Swarm, eye: Vector3) -> Dictionary:
	var hp := Hitch.ts()
	var cands: Array = []
	var scores := PackedFloat32Array()
	# (Run every tick while nothing can be picked, so kept lean: the hull's inverse and the arc
	# limit read once, the two neighbourhoods gathered in one walk (the same list, the same order:
	# those near One, then those near itself), the distance test before the dictionary lookups.)
	var hbi := hull_basis().inverse()
	var yl := yaw_limit()
	var lp: Vector3 = leader.pos
	var pool: Array = _pg_near(swarm, lp, 420.0)  # (THE WING'S BETA GRID: those near One, then those near itself)
	pool.append_array(_pg_near(swarm, pos, _own_look()))
	if pool.size() > PICK_CAP:
		# (a sea of them in reach, a kill's herd on the flight: 1,000+ scored a pick was 7-9 ms. Every one within
		# PICK_CLOSE of her kept, an even share of the rest up to PICK_CAP; the hunted Laser-class come in below)
		var keep: Array = []
		var rest: Array = []
		for c: Dictionary in pool:
			if Swarm.bpos(c).distance_to(pos) < PICK_CLOSE:
				keep.append(c)
			else:
				rest.append(c)
		var room := maxi(PICK_CAP - keep.size(), 0)
		if room > 0 and not rest.is_empty():
			var step := float(rest.size()) / float(room)
			var off := randf() * step
			var i := 0
			while i < room:
				var j := int(off + step * i)
				if j >= rest.size():
					break
				keep.append(rest[j])
				i += 1
		pool = keep
	if keep_on and not _target.is_empty() and Swarm.balive_or(_target, false) and _HALF_H.has(String(Swarm.bkind_or(_target, ""))) \
			and not _target.has("tun") and not _target.has("def"):
		# (THE DECISION STEP's target choice: the one it's on is always weighed. The herd's sampled pool above dropped it at
		# random, and the two neighbourhoods miss one past 300 m of her and 420 m of One: each re-pick swung it to another,
		# its reaction time started again, and it never fired: the watchdog's IDLE on the Developer's seeds, "switch 10,
		# react 10" in 6 s. Scored twice if it's in the pool already: the same score, harmless)
		pool.append(_target)
	# An AI flight mate being eaten (down, or BETA on the hull) near by: the ones round them first (the
	# Developer 2026-10-17: "02 is being eaten, 05 is just standing around watching"). The clingers
	# themselves come off by main.gd's peel; these are the crew coming in to join them. (Not a mate in the
	# story's scripted end, down_fatal: the story decides who dies, and that crew is how.)
	var eaten: Array[Vector3] = []
	for w in Game.wing:
		var mate := w as Wingman
		if mate == null or (not mate.downed and mate.latched <= 0):
			continue
		if mate != self and mate.alive and mate.phase == "mech" and not mate.down_fatal and mate.pos.distance_to(pos) < MATE_EATEN_R:
			eaten.append(mate.pos)
	if rescue_role != "" and rescue_t != null and is_instance_valid(rescue_t) and not (rescue_t.pos as Vector3).is_equal_approx(pos):
		eaten.append(rescue_t.pos)  # (THE RESCUE: going in or covering, from wherever it is: what's at that mate first)
	for e in eaten:
		pool.append_array(_pg_near(swarm, e, MATE_CREW_R))
	if hp: hp = Hitch.lap2("wing.pick.pool", hp)
	if hunt_nest >= 0:
		for c in swarm.lasers:
			if Swarm.balive(c) and Swarm.bdet(c) and int(swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == hunt_nest and Swarm.bpos(c).distance_to(pos) < (STRIKE_PICK_R if doctrine == "strike" else PICK_R):
				pool.append(c)
	_cf_seen = {}
	_cf_seen_d = INF
	_cf_flank = {}
	_cf_flank_d = INF
	var ace := pilot_class in CREST_SAVE_CLS
	if _tac_log and ace:
		_cf_count("picks")
	for c: Dictionary in pool:
		var p: Vector3 = Swarm.bpos(c)
		var d_me := p.distance_to(pos)
		if (d_me > PICK_R and not (doctrine == "strike" and d_me < STRIKE_PICK_R and Swarm.bkind(c) == "laser")) or not _real(c, swarm):
			continue
		var kind := Swarm.bkind(c)
		if kind == "laser" and Game.lasers != null:
			# THE SCREEN (LaserNet.screened): no Laser-class past a sensible range, nor one its herd screens from her (from
			# the stand-off she shoots the screen; the grind thins it and closes, the strike passes over the top)
			if d_me > (STRIKE_PICK_R if doctrine == "strike" else LZ_PICK_R):
				continue
			if (Game.lasers as LaserNet).screened(c, eye):
				Game.lasers.screen_skips += 1
				continue
		var to_one := p.distance_to(lp)
		var score := -to_one * 1.2 - d_me * 0.6
		# What its guns can bear on: in formation (NOE) only what's inside the arc; in jump mode
		# the hull can turn, so the further round, the less it's worth. (_aim_point and
		# Weapons.arc_ok inlined: the same expressions, each angle worked out once.)
		var lt := hbi * (p + Vector3(0, float(_HALF_H[kind]) + float(Swarm.blift_or(c, 0.0)), 0) - eye).normalized()
		var lpitch := asin(clampf(lt.y, -1.0, 1.0))
		var lyaw := atan2(-lt.x, -lt.z)
		if noe and (lpitch < PilotMech.AIM_PITCH_LO or lpitch > PilotMech.AIM_PITCH_HI or absf(lyaw) > yl):
			continue
		score -= absf(rad_to_deg(lyaw)) * 0.4
		if noe and keep_on:
			score += WingDecide.noe_ahead(d_me * cos(lyaw))  # (THE DECISION STEP: at NOE speed, one ahead stays in the arc to be shot)
		if lpitch < PilotMech.AIM_PITCH_LO:
			score -= 40.0 if story_post == Vector3.INF else 160.0  # (on a post: one under its feet only if there's nothing it can shoot)
		for e in eaten:
			if p.distance_to(e) < MATE_CREW_R:
				score += MATE_EATEN_BONUS
				break
		if story_post != Vector3.INF and not berserk and d_me > 1.0:
			# Back to back: its own sector first.
			score += 60.0 * Vector3(p.x - pos.x, 0, p.z - pos.z).normalized().dot(Vector3(-sin(story_face), 0, -cos(story_face)))
		if is_same(c, _iff_bad):
			continue  # (a friendly in the line to it: see _shoot)
		if is_same(c, focus_c):
			score += FOCUS_SCORE
		if is_same(c, _target) and not _tac_off:
			score += TARGET_STICK  # (the one it's on: kept unless another is clearly worse to leave; no swinging between two)
		match kind:
			"grappler":
				if c.get("sneak") == self:
					continue  # (the story's Grappler-class on her blind side: she never sees it, Story._blind_start)
				if c.get("rush_on") != null and c.get("rush_on") != self:
					continue  # (the story's Grappler-class charging a mate, Story._rush_start: his fight, his death)
				score += 70.0 if to_one < 200.0 or d_me < 120.0 else 0.0
			"laser":
				score += 400.0
				if focus_blob >= 0 and int(Swarm.bblob(c)) == focus_blob:
					score += 900.0 + to_one * 1.2
				if hunt_nest >= 0 and int(swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == hunt_nest:
					score += 900.0 + to_one * 1.2  # (sent after them: these first, however far from One)
			"tank":
				score += 50.0 if Swarm.bair(c) else 15.0
			"destroyer":
				var d_front := Swarm.frontal(c, p - pos)
				if _tac_log and ace:
					_cf_count("pick: D " + ("front" if d_front else "side/back") + (" charging" if float(Swarm.bv_or(c, 0.0)) >= Swarm.D_TRAMPLE_V else " slow") + (" <=400" if d_me <= CF_R else " >400"))
				var d_slow := float(Swarm.bv_or(c, 0.0)) < Swarm.D_TRAMPLE_V
				if ace and not d_front:
					if d_me < _cf_flank_d:
						_cf_flank = c  # (the nearest one she's off the crest of: _cf_think may get onto its flank)
						_cf_flank_d = d_me
						_cf_flank_t = _t
					if is_same(c, _cf_c):
						score += CF_PICK  # (the one she's worked round: hers, from here)
				if _crest_waste(c, p):
					crest_hold_t = _t
					if d_me < _cf_seen_d and d_slow:
						_cf_seen = c  # (the nearest one passed over that isn't charging: _cf_think may work round it)
						_cf_seen_d = d_me
						_cf_seen_t = _t
					continue  # (THE CREST'S NOT WORTH THE ROUNDS: an ace leaves its armoured front alone)
				# Only worth shooting from behind.
				var fwd := Vector3(-sin(float(Swarm.byaw(c))), 0, -cos(float(Swarm.byaw(c))))
				if SeawallSite.current != null:
					score += -500.0 if Swarm.frontal(c, p - pos) else 80.0  # (off its armoured arc is enough: pressed to the wall, its flanks along it and its back from over it)
				else:
					score += 80.0 if (pos - p).normalized().dot(fwd) < -0.2 else -500.0
		cands.append(c)
		scores.append(score)
	if hp: hp = Hitch.lap2("wing.pick.score", hp)
	if keep_on and not _target.is_empty() and _sight_ok and is_same(_sight_for, _target):
		# THE DECISION STEP (WingDecide.keep_target): the one it's on and in sight, kept unless another is clearly worth
		# more (a Laser-class, a mate's attackers, a Grappler-class close): by how much is the pilot's eye (PILOT CLASS)
		for ci in cands.size():
			if is_same(cands[ci], _target):
				if WingDecide.keep_target(scores, ci, _dza_skill()):
					if hp: Hitch.lap_s("wing.pick.sight", hp)
					return _target
				break
	_pop_for = {}
	for _try in PICK_TRIES:
		var bi := -1
		var bs := -INF
		for i in scores.size():
			if scores[i] > bs:
				bs = scores[i]
				bi = i
		if bi < 0:
			break
		var point := _aim_point(cands[bi])
		if _sight(eye, point):
			_pick_clear_at = point
			if hp: Hitch.lap_s("wing.pick.sight", hp)
			return cands[bi]
		# (the pop-up only when it can go now, as _vertical would let it: not a slow jump, nothing on it, the Laser-class's charge
		# on it short of POP_EXPOSE, no Destroyer-class line holding it up. Otherwise it held a Laser-class it couldn't see,
		# re-picked every look with BETA in reach: THE WATCHDOG's IDLE on LASERJAGD's kill_in, 2026-11-14. The next one it can see.)
		if Swarm.bkind(cands[bi]) == "laser" and _pop_can() and _sight(eye + Vector3(0, POP_H, 0), point):
			_pop_for = cands[bi]  # (hidden from the ground, in sight from a hop: the pop-up)
			if hp: Hitch.lap_s("wing.pick.sight", hp)
			return cands[bi]
		scores[bi] = -INF  # (behind something: the next best)
	if hp: Hitch.lap_s("wing.pick.sight", hp)
	return {}


## THE WATCHDOG'S "notarget", explained (WingWatch's IDLE line, only when one is counted: never per tick): why nothing in its
## guns' reach (WingWatch.IDLE_R round it) could be picked, the BETA there sorted by the first of _pick_target's filters each
## one failed: "mass" (in its formation's mass, asleep or on a hull: not a body to shoot), "far" (past PICK_R), "arc" (NOE:
## off its guns' arc), "pitch" (NOE: too steep over or under it), "crest" (a Destroyer-class's armoured front, an ace's
## pass), "wall" (THE SEAWALL between them), "cover" (a building or the ground between them), "open" (none of those: it
## could have had it).
func pick_why(swarm: Swarm) -> String:
	if swarm == null:
		return "-"
	var n := {}
	var eye := pos + Vector3(0, 6.0 if noe else 13.0, 0)
	var hbi := hull_basis().inverse()
	var yl := yaw_limit()
	if _HALF_H.is_empty():
		_HALF_H = _half_heights()
	for c in _pg_near(swarm, pos, WingWatch.IDLE_R):
		var k := "open"
		var p: Vector3 = Swarm.bpos(c)
		if not _real(c, swarm):
			k = "mass"
		elif p.distance_to(pos) > PICK_R:
			k = "far"
		else:
			var ap := _aim_point(c)
			var lt := hbi * (p + Vector3(0, float(_HALF_H.get(Swarm.bkind(c), 3.0)) + float(Swarm.blift_or(c, 0.0)), 0) - eye).normalized()
			var lpitch := asin(clampf(lt.y, -1.0, 1.0))
			if noe and absf(atan2(-lt.x, -lt.z)) > yl:
				k = "arc"
			elif noe and (lpitch < PilotMech.AIM_PITCH_LO or lpitch > PilotMech.AIM_PITCH_HI):
				k = "pitch"
			elif Swarm.bkind(c) == "destroyer" and _crest_waste(c, p):
				k = "crest"
			elif not _wall_open(eye, ap):
				k = "wall"
			elif not _sight(eye, ap):
				k = "cover"
		n[k] = int(n.get(k, 0)) + 1
	var bits: Array = []
	for k in ["open", "wall", "cover", "arc", "pitch", "crest", "mass", "far"]:
		if n.has(k):
			bits.append("%s %d" % [k, int(n[k])])
	return ", ".join(bits) if not bits.is_empty() else "none"


func _shoot(dt: float, leader, swarm: Swarm) -> void:
	var hsq := Hitch.ts()  # (--cpuprof: wing.sh.pre / .reload / .target / .aim / .guns, the rest of the shot's parts)
	if _target.has("tun"):
		if TunnelSwarm.live != null:
			TunnelSwarm.live.refresh(_target)
		else:
			_target = {}
	elif _target.has("def"):
		HiveDefences.refresh(_target)
	if float(sk["guard"]) > 0.0 and not downed and not pinned:
		_guard_t -= dt
		if _guard_t <= 0.0:
			_guard_t = 1.0 / float(sk["guard"])
			_guard_peel()
	_retarget -= dt
	_pick_cd -= dt
	if _tac_log and not _target.is_empty() and not Swarm.balive(_target) and Swarm.bkind_or(_target, "") == "destroyer" and pilot_class in CREST_SAVE_CLS and not is_same(_target, _cf_dead):
		_cf_dead = _target  # (--wingtac-log's tally: a Destroyer-class target of hers died, by where she stood to it)
		_cf_count("D dead: " + ("from its front" if Swarm.frontal(_target, Swarm.bpos(_target) - pos) else "from off its crest") + (", on a flank move" if is_same(_target, _cf_c) or (is_same(_target, _cf_last) and _t - _cf_last_t < 1.0) else ""))
	if keep_on and not _lineup_off and _retarget <= 0.0 and _react > 0.0 and not _target.is_empty() and Swarm.balive(_target) and _sight_ok and is_same(_sight_for, _target) \
			and (not _target.has("tun") or (TunnelSwarm.live != null and TunnelSwarm.live._vox)) and not _target.has("def") and _real(_target, swarm):
		# LINING UP THE SHOT (the playtests 2026-11-28, THE SEAWALL: a ROOKIE's IDLE "switch 9, react 10" in 6 s): the one it's
		# on, in sight, its reaction under way: no second look round till that's done (or it's lost: dead, gone, behind
		# something, off the arc). A green eye lets go for a Tank-class a little nearer (WingDecide.keep_target), and with
		# the herd on the move the next re-pick (0.8-1.6 s) found one about every time: each new target started its
		# reaction again (a ROOKIE's 0.55-1.2 s), so it never fired. Its pick and its reaction time are unchanged.
		var ey0 := pos + Vector3(0, 6.0 if noe else 13.0, 0)
		if not noe or Weapons.arc_ok(hull_basis().inverse() * (_aim_point(_target) - ey0).normalized(), false, true, yaw_limit()):
			_retarget = minf(_react + 0.05, 0.6)
	if hsq: Hitch.lap_s("wing.sh.pre", hsq)
	var pick_eye := Vector3.INF
	if (_retarget <= 0.0 or _target.is_empty() or not Swarm.balive(_target)) and _pick_ok():
		var hpk := Hitch.ts()
		_pick_clear_at = Vector3.INF
		pick_eye = pos + Vector3(0, 6.0 if noe else 13.0, 0)
		var t := _bb_pick(_rv_pick(_hl_pick(_fort_pick(_pick_target(leader, swarm, pick_eye), pick_eye), pick_eye), pick_eye), pick_eye)
		if hpk: Hitch.lap_s("wing.sh.pick", hpk)
		if float(sk["poor_pick"]) > 0.0 and randf() < float(sk["poor_pick"]):
			# A rookie's eye: not the threat, just whatever's in front of it (that it can see).
			var near := _pg_near(swarm, pos, 260.0)
			if not near.is_empty():
				var c: Dictionary = near[randi() % near.size()]
				if _real(c, swarm):
					var point := _aim_point(c)
					if _sight(pick_eye, point) and (not noe or Weapons.arc_ok(hull_basis().inverse() * (point - pick_eye).normalized(), false, true, yaw_limit())):
						_pick_clear_at = point
						t = c
		_retarget_iff = false
		if _pick_log and t != _target:
			LogBatch.out("WINGPICK %.2f %s %s -> %s (retarget %.2f, was alive %s, sight %s, noe %s)" % [_t, callsign, str(_target.get("id", "-")), str(t.get("id", "-")),
				_retarget, Swarm.balive_or(_target, "-"), _sight_ok, noe])
		if t != _target:
			var had: bool = not _target.is_empty() and bool(Swarm.balive_or(_target, false))  # (it was on one: its guns on it)
			_target = t
			_react = randf_range(REACT.x, REACT.y) * (0.25 if berserk else float(sk["react"]))
			if had and keep_on and not t.is_empty():
				# (THE DECISION STEP: walking its fire onto the next one beside the last isn't a new sighting: WingDecide.react_k)
				_react *= WingDecide.react_k(_aim.angle_to((_aim_point(t) - pick_eye).normalized()), _dza_skill())
			if float(sk["lead_err"]) > 0.0:
				_aim_bias = Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)) * float(sk["lead_err"])
		_retarget = randf_range(0.8, 1.6)
		if t.is_empty():
			_pick_cd = PICK_EMPTY_WAIT * (2.0 if _blind_t > 0.6 else 1.0) * (1.0 + 0.5 * fposmod(float(slot) * 0.618034, 1.0))  # (nothing: look again in a moment)
	hsq = Hitch.ts()
	_cool[0] = maxf(_cool[0] - dt, -dt)  # (the remainder carries: rates not rounded to ticks)
	_cool[1] = maxf(_cool[1] - dt, -dt)
	_pcool[0] = maxf(float(_pcool[0]) - dt, -dt)
	_pcool[1] = maxf(float(_pcool[1]) - dt, -dt)
	_tick_reloads(dt)
	_pintle_hold -= dt
	model.pintles_out = _pintle_hold > 0.0 and not pylon_reloading()  # the cannons fold away again a while after the last heavy target (and to change a magazine)
	if hsq: hsq = Hitch.lap2("wing.sh.reload", hsq)
	var eye := pos + Vector3(0, 6.0 if noe else 13.0, 0)
	if _peel_t > 0.0:
		_peel_t -= dt
		# (its own target only if that bears too: no swinging back and forth between the two)
		var tgt_ok := not _target.is_empty() and Weapons.arc_ok(hull_basis().inverse() * (_aim_point(_target) - eye).normalized(), false, noe, yaw_limit())
		if not tgt_ok:
			_retarget = minf(_retarget, 0.3)
		if not noe and (not peel_bears(_peel_aim) or not tgt_ok):
			_why = "peel"
			var pw := (_peel_aim - eye).normalized()
			_face = pw
			var pr := _clamp_arc(pw)
			_aim = _aim.slerp(pr, minf(dt * 3.0, 1.0)).normalized() if _aim.angle_to(pr) > 0.01 else pr
			_back_off = Vector3.ZERO
			return
	if _target.is_empty():
		var look := story_face if story_post != Vector3.INF and not berserk else yaw
		if story_post != Vector3.INF and Vector2(vel.x, vel.z).length() > 8.0 and Vector2(story_post.x - pos.x, story_post.z - pos.z).length() > 40.0:
			look = atan2(-vel.x, -vel.z)  # (on the way to its post: facing where it's going, not stuck facing out the whole way)
		elif tac != "" and not idle and _tac_able():
			# HOLD / ENGAGE: guns on the threat axis (holding: turned only past a deadband), however it moves;
			# a long way out with nothing about, facing where it's going
			look = _tac_face if _tac_face != INF else yaw
			if tac == "engage" and _threat_p != Vector3.INF:
				look = atan2(-(_threat_p.x - pos.x), -(_threat_p.z - pos.z))
			elif _threat_p == Vector3.INF and _threat_yaw == INF and Vector2(vel.x, vel.z).length() > 15.0:
				look = atan2(-vel.x, -vel.z)
		elif story_post == Vector3.INF and not noe and not idle and Vector2(vel.x, vel.z).length() > 15.0:
			look = atan2(-vel.x, -vel.z)  # (jump mode with nothing to shoot, on the move: facing where it's going, never frozen on the last bearing)
		if idle:
			look += sin(_t * 0.19 + slot * 1.7) * 0.32 + sin(_t * 0.47 + slot) * 0.08  # looking about
		var ahead := -Basis(Vector3.UP, look).z
		# (slerp between near-parallel vectors trips Godot's "axis must be normalized" error)
		_aim = _aim.slerp(ahead, minf(dt * 2.0, 1.0)).normalized() if _aim.angle_to(ahead) > 0.01 else ahead
		_face = _aim
		_back_off = Vector3.ZERO
		return
	if _target.has("fort"):
		_fort_target_tick()
	elif _target.has("hl"):
		_hl_target_tick()
	elif _target.has("rv"):
		_rv_target_tick()
	elif _target.has("bb"):
		_bb_target_tick()
	var tp: Vector3 = _aim_point(_target)
	var dist := tp.distance_to(eye)
	if Swarm.bair(_target) and _target.has("lv") and not _target.has("flung"):
		# A Tank-class in mid-leap: led, as a pilot snap-shooting it would (where it'll be when the
		# rounds get there, on its fast, falling arc).
		var lt := dist / float(rgun.get("speed", Weapons.BULLET_SPEED))
		var lv: Vector3 = _target["lv"]
		tp += Vector3(lv.x * lt, lv.y * lt - 0.5 * Swarm.LEAP_G * lt * lt, lv.z * lt)
	# Gone out of reach, back into the mass, asleep or onto a hull: let it go and look again.
	if dist > CANNON_R or not _real(_target, swarm):
		_target = {}
		_retarget = 0.0
		return
	# In sight? (a few ground samples, re-checked every SIGHT_T s, or at once for a new target)
	if hsq: Hitch.lap_s("wing.sh.target", hsq)
	_sight_t -= dt
	if _sight_t <= 0.0 or not is_same(_sight_for, _target):
		_sight_t = SIGHT_T
		_sight_for = _target
		var hsg := Hitch.ts()  # (--cpuprof: wing.sh.sight / .iff / .pylon / .mb / .fire, the shot's parts, perf 2026-11-22)
		# A lead correction, different eye or special target point must be traced.
		_sight_ok = (eye == pick_eye and tp == _pick_clear_at) or _sight(eye, tp)
		if hsg: Hitch.lap_s("wing.sh.sight", hsg)
	hsq = Hitch.ts()
	var want := (tp - eye).normalized()
	_face = want
	# The guns' reach off the hull (the player's limits for this mode): the arms only swing that far.
	# Out of it: in jump mode the hull turns (or burns round) to bring it in, and backs off one
	# that's too steep under it; in formation (NOE) it can't, so it looks for another.
	# Share the hull transform and both angles between Weapons.arc_ok's
	# hand-gun limits, back-off and the clamped direction (_clamp_arc).
	var hb := hull_basis()
	var hbi := hb.inverse()
	var limit := yaw_limit()
	var lw := hbi * want
	var pitch := asin(clampf(lw.y, -1.0, 1.0))
	var bearing := atan2(-lw.x, -lw.z)
	var in_arc := pitch >= PilotMech.AIM_PITCH_LO and pitch <= PilotMech.AIM_PITCH_HI and absf(bearing) <= limit
	_back_off = Vector3.ZERO
	if not noe and pitch < PilotMech.AIM_PITCH_LO:
		_back_off = Vector3(-want.x, 0, -want.z).normalized()
	if not in_arc and noe:
		_retarget = minf(_retarget, 0.25)
	var py := clampf(bearing, -limit, limit)
	var pp := clampf(pitch, PilotMech.AIM_PITCH_LO, PilotMech.AIM_PITCH_HI)
	var reach := (hb * (Basis(Vector3.UP, py) * Basis(Vector3.RIGHT, pp) * Vector3.FORWARD)).normalized()
	# The aim swings at a human rate and never sits perfectly still.
	var ang := _aim.angle_to(reach)
	if ang > 0.001:
		_aim = _aim.slerp(reach, minf(AIM_TURN * float(sk["aim_turn"]) * dt / ang, 1.0)).normalized()
	_react -= dt
	if not _sight_ok:
		_why = "nosight"
		if not is_same(_target, _pop_for):
			_retarget = minf(_retarget, 0.3)  # (gone behind something: find another soon)
		return
	if _react > 0.0 or (_stall > 0.0 and not berserk) or _aim.angle_to(want) > _sk_cone or not in_arc:
		_why = "react" if _react > 0.0 else ("stall" if _stall > 0.0 else ("aim" if in_arc else "arc"))
		return
	if _spin_t >= 0.0 or _pivot_t >= 0.0:
		_why = "spin"
		return  # the hull whipping round: nothing bears
	if hold_fire and (cease_fire or tp.distance_to(eye) > 70.0):
		_why = "hold"
		return  # holding fire for the order: tracking it, finger off the trigger (cease_fire: the pull-out, not even close in)
	if not WeaponsOrder.allows_for(self, _target, dist):
		_why = "order"
		return  # the flight's WEAPONS HOLD: tracking, firing only in self-defence (WeaponsOrder.allows)
	# IFF: never through One or another friendly TSF (unless BETA are on it: then it's the
	# clingers it's shooting at). Checked a few times a second, out to the target.
	if hsq: Hitch.lap_s("wing.sh.aim", hsq)
	_iff_t -= dt
	if _iff_t <= 0.0:
		_iff_t = 0.2
		var was := iff_block
		var hif := Hitch.ts()
		var iff_r: Array = Weapons.iff_scan(eye, want, tp.distance_to(eye), self)
		iff_block = iff_r[0] == Weapons.IFF_HOLD and not (_target.has("bb") and _bb_on(iff_r[1]))
		if hif: Hitch.lap_s("wing.sh.iff", hif)
		if iff_block and not was and _wing_log:
			LogBatch.out("WINGLOG %s IFF: holding fire, friendly in the line" % callsign)
	if iff_block:
		_why = "iff"
		if story_post != Vector3.INF and not _retarget_iff:
			# On a post: a mate in the line (the last stand's ring, a mate down in front of it) and it stood there
			# with its finger off the trigger, on the same target, for as long as the mate lay there. Another one.
			_retarget_iff = true
			_iff_bad = _target
			_retarget = minf(_retarget, 0.4)
		return
	# (berserk: everything it has, the cannons on whatever's in front of it)
	# THE LOADOUT (_fit_guns): the 57 mm pylons on the big ones (HEAVY SWEEPER); the 87-P pylons fire with the
	# hands' guns at anything (GUN SWEEPER's four, STORM VANGUARD's two); no 57 mm on the pylons: the Type 87s'
	# 120 mm slug on the big ones instead (G), while its six rounds a hand last. The shield's hand: no gun.
	var hgn := Hitch.ts()  # (wing.sh.guns: the whole of the guns' part; .pylon / .mb / .fire inside it)
	var wob := Vector3(sin(_t * 2.3 + slot), sin(_t * 1.7 + slot * 2.0), cos(_t * 2.9)) * (AIM_WOBBLE * float(sk["wobble"]) + deg_to_rad(float(rgun.get("sway", 0.0))) * 0.5)
	var dir := (_aim + wob + _aim_bias).normalized()
	var big: bool = Swarm.bkind(_target) in ["grappler", "laser", "destroyer", "reaver", "big"]  # (a Fort-class's knee: the rifles; the 120 mm takes one a slug)
	var heavy_any := _heavy_pylon(0) or _heavy_pylon(1)
	var heavy: bool = (berserk or _armless() or big) and heavy_any  # (both torn off: rifles only)
	var mg_any := _mg_pylon(0) or _mg_pylon(1)
	var use_he: bool = big and not heavy_any and dist > HE_MIN and dist < RIFLE_R - MUZZLE_OFF
	if heavy or mg_any:
		_pintle_hold = 4.0
		model.pintles_out = not pylon_reloading()
	for i in 2:
		if mg_any and _pcool[i] <= 0.0 and _mg_pylon(i):
			var hpy := Hitch.ts()
			_fire_mg_pylon(i, tp, dist, dir, want, swarm, eye)
			if hpy: Hitch.lap_s("wing.sh.pylon", hpy)
		if _cool[i] > 0.0:
			continue
		var heavy_i: bool = heavy and _heavy_pylon(i) and not (berserk and i == 1)  # (berserk: the right arm's rifle as well)
		if not heavy_i and (i == shield_arm or float(parts["l_arm" if i == 0 else "r_arm"]) <= 0.0):
			continue  # that arm's gone, and its rifle with it (or it holds the Type-92)
		if not heavy_i and missiles != null and missiles.gun:
			continue  # (a mod's missile gun: WingMissiles locks and fires it)
		if not heavy_i and ((model.hand_sword & (1 << i)) != 0 or (model.shield_fitted and model.shield_side == i) or model.holster_arm[i]):
			continue  # no rifle in that hand: a hand-carried Type-79, the Type-92, or it's on the hip
		if heavy_i and model.pintles_deployed() < 0.9:
			_why = "deploy"
			continue  # still swinging the cannons up into place
		var pst := PilotMech.pintle_state_of(parts, i) if heavy_i else 0
		if pst == 2:
			continue  # that cannon's been torn off its mount
		if dist > (CANNON_R if heavy_i else RIFLE_R) - MUZZLE_OFF:
			_why = "range"
			continue  # beyond that gun's reach
		var he_i: bool = not heavy_i and use_he and int(he[i]) > 0 and _reload[i] <= 0.0
		var gun: Dictionary = pintle_gun(i) if heavy_i else (Weapons.ALT_120 if he_i else rgun)
		var port: Array = []
		var key := "cannon" if heavy_i else "rifle"
		if not heavy_i and not he_i and _reload[i] > 0.0:
			_why = "reload"
			continue  # that rifle's down at the hip, changing magazines
		if not he_i and ammo[key][i] <= 0:
			if dry():
				_say("ammo_%s" % callsign, 60.0)
			continue
		var spread := float(gun["spread"]) + float(sk["spread"]) + (Weapons.JAM_SPREAD if pst == 1 else 0.0)  # (a jammed mount: off the mark)
		var from := eye + Basis(Vector3.UP, yaw) * Vector3(-5.5 if i == 0 else 5.5, -2.0, -6.0)
		if not heavy_i and model.is_inside_tree():
			from = model.rifle_muzzle(i, he_i) + Game.origin  # out of that arm's rifle (its 120 mm's mouth for the HE)
			if not he_i:
				port = model.rifle_port(i)
				port[0] = port[0] + Game.origin
		if heavy_i:
			from = model.pintle_muzzle(i) + Game.origin  # out of the cannon's muzzle brake
		# Only along a bore that can lie that way (that gun's own arc from its own muzzle), and only
		# once the drawn barrel is on it: the round leaves along the barrel you see.
		var line := (tp - from).normalized()
		if not Weapons.arc_ok(hbi * line, heavy_i, noe, limit):
			_why = "gunarc"
			_cool[i] = maxf(float(_cool[i]), AIM_RETRY)
			continue
		# From the muzzle to the target, carrying the same aim error the eye has.
		var d := (line + (dir - want) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
		if model.is_inside_tree() and model.posed() and (model.pintle_bore(i) if heavy_i else model.rifle_bore(i)).angle_to(d) > BARREL_CONE:
			_why = "bore%s" % ("P" if heavy_i else "R")
			_cool[i] = maxf(float(_cool[i]), AIM_RETRY)
			continue
		var hmb := Hitch.ts()
		var mblk := _muzzle_blocked(i + (2 if heavy_i else 0), from, tp)
		if hmb: Hitch.lap_s("wing.sh.mb", hmb)
		if mblk:
			_why = "building"
			continue
		if heavy_i:
			model.fire_pintle(i)
		elif model.is_inside_tree():
			model.fire_rifle(i, true, MechModel.SLUG_KICK if he_i else clampf(float(rgun.get("kick", 1.0)), 0.0, MechModel.SLUG_KICK))  # (the 120 mm slug: the arm thrown back)
		if not heavy_i:
			hand_shots[i] += 1
		if he_i:
			he[i] -= 1
		else:
			ammo[key][i] -= 1
		_post_shots += 1
		shots += 1
		_cool[i] += 1.0 / float(gun["rate"]) * randf_range(0.95, 1.1)
		if not heavy_i and not he_i:
			_selector(i, dist)
		if _fire_log:
			_log_shot("he" if he_i else key, from, tp, swarm, eye)
		if _arc_log:
			_log_arc(key, i, from, tp, d)
		var hfi := Hitch.ts()
		Game.weapons.ai_fire(from, d, gun, slot, port, vel)
		if hfi: Hitch.lap_s("wing.sh.fire", hfi)
	if hgn: Hitch.lap_s("wing.sh.guns", hgn)


## (--downcall-log) at the end: this pilot's "I'm down!" calls per downing. FAIL: a repeat sooner than
## DOWN_REPEAT_MIN after the last one (said or aired).
func _exit_tree() -> void:
	if not _dc_log or int(_dc["downings"]) == 0:
		return
	var ok: bool = float(_dc["gap"]) >= DOWN_REPEAT_MIN - 0.5 and float(_dc["aired_gap"]) >= DOWN_REPEAT_MIN - 0.5
	LogBatch.out("DOWNCALL VERDICT %s %s: downings %d, calls %d, most in one downing %d, shortest repeat %s, from the last airing %s" % [callsign,
		"PASS" if ok else "FAIL", int(_dc["downings"]), int(_dc["calls"]), int(_dc["most"]),
		"-" if float(_dc["gap"]) == INF else "%.1f s" % float(_dc["gap"]), "-" if float(_dc["aired_gap"]) == INF else "%.1f s" % float(_dc["aired_gap"])])


## THE MUZZLE'S LINE (the Developer's playtest 2026-11-21, THE SEAWALL's city: "tsfs shooting through buildings"): the target
## is picked by the eye's sight (Wingman._sight, from the eye, refreshed now and then), but the round leaves the gun's muzzle, metres
## to the side, and the machine moves on: 14% of the wing's rounds in THE CITY OVERRUN went into a building in front of the muzzle
## (WINGFIRE los=N, every one a building). Before a gun fires: a building (Props.trace_building, as los_exact's) or THE SEAWALL
## between its muzzle and the target holds it, the answer kept MB_KEEP s per gun (0-1 the hands', 2-3 the pintles') while the
## target stays within 15 m of where it was.
const MB_KEEP := 0.25
var _mb := [false, false, false, false]
var _mb_t := [-1.0, -1.0, -1.0, -1.0]
var _mb_tp := [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]


func _muzzle_blocked(k: int, from: Vector3, tp: Vector3) -> bool:
	if _t < float(_mb_t[k]) and (_mb_tp[k] as Vector3).distance_to(tp) < 15.0:
		return bool(_mb[k])
	var d := from.distance_to(tp)
	var to := from.lerp(tp, maxf(0.0, 1.0 - 6.0 / maxf(d, 0.1)))  # (the last 6 m: the target's own footing)
	var hit := false
	if Game.props != null and not Game.props.trace_building(from, to).is_empty():
		hit = true
	elif not Weapons.wall_clear(from, tp):
		hit = true  # (the concrete exactly, as its rounds meet it: Weapons._spawn, 2026-12-24)
	_mb[k] = hit
	_mb_t[k] = _t + MB_KEEP
	_mb_tp[k] = tp
	return hit
