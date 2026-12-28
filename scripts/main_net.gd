extends "res://scripts/main_core.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 8 of 9: multiplayer plumbing: connecting Net's signals, echo, sending states and snapshots
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.



var _net_humans := {}  # (_connect_net's: JoinRun adds a pilot who joins while it's flown)


func _connect_net() -> void:
	Net.return_to_base.connect(_return_to_base)
	Net.left_flight = {}
	if not Net.online():
		return
	Net.prop_broken.connect(_on_prop_broken)
	Net.guest_code_mod.connect(func(_s: int, nm: String):  # (a guest joined the lobby from a code-modded game: Net._apply_hello, host only)
		if hud:
			hud.toast("%s JOINED WITH A CODE MOD" % nm, 3.0))
	Net.scar.connect(func(o, id, k, rel, v, dmg):  # (THE SCARS FOR EVERYONE: another machine's hits on the big buildings)
		if props != null and props.scars != null:
			props.scars.remote(o, id, k, rel, v, dmg))
	# A pilot who left the sortie (back to the lounge from the Esc menu, or disconnected): their
	# machine leaves the field instead of standing there frozen.
	_net_humans = {}
	var humans := _net_humans  # slot -> who they are now: in the lobby they may enlist a new pilot before our debrief (Net.left_flight)
	for s in remotes:
		if Net.is_human(s):
			humans[s] = {"name": String(Net.roster[s]["name"]), "cs": String(Net.roster[s].get("cs", "")),
				"look": (Net.looks.get(s, {}) as Dictionary).duplicate(true), "class": String(Net.classes.get(s, ""))}
	Net.roster_changed.connect(func():
		for s in humans:
			if remotes.has(s) and remotes[s].process_mode != Node.PROCESS_MODE_DISABLED and not Net.is_human(s):
				LogBatch.out("NET slot %d left the sortie (%s)" % [s, "alive" if remotes[s].alive else "dead: " + String(remotes[s].cause)])
				_left_pilots[s] = remotes[s]  # (the debrief still has them: KIA if they died first)
				Net.left_flight[s] = humans[s]
				remotes[s].visible = not remotes[s].alive and remotes[s].cause != Misconduct.CAUSE  # (a dead pilot's wreck stays where it fell)
				remotes[s].process_mode = Node.PROCESS_MODE_DISABLED
				Game.wing.erase(remotes[s])
				if hud:
					hud.toast(("0%d LEFT THE SORTIE" if remotes[s].alive else "0%d (KIA) WENT BACK TO THE LOBBY") % s, 2.5)
				_aa_check())
	Net.sortie_ev.connect(func(kind, d, _from):
		if kind == "after_action" and not Net.is_host() and d is Dictionary:
			AfterAction.from_host(self, d)
		elif kind == "cq" and Net.is_host() and d is Dictionary and Game.swarm != null:  # (a guest's scrape / rip / grab / parry: Swarm.cq_apply)
			Game.swarm.cq_apply(_from, d)
		elif kind == "alf" and not Net.is_host() and d is Dictionary:  # (THE ALPHA TANK-CLASS, the host's: a guest's puppet, AlphaTank.on_net)
			AlphaTank.on_net(self, d)
		elif kind == "rvr" and not Net.is_host() and d is Dictionary:  # (THE REAVER, the host's: Reaver.on_net)
			Reaver.on_net(self, d)
		elif kind == "rad" and not Net.is_host() and d is Dictionary and radio != null:  # (the host's AI wing on the air: its calls here too)
			radio.event(String(d.get("id", "")), true, bool(d.get("u", false)))
		elif kind == "st" and not Net.is_host() and d is Dictionary:  # (this pilot's own tally as the host keeps it: _stats_tick)
			var own_shots := float((Game.stats.get(Net.my_slot, {}) as Dictionary).get("shots", 0.0))
			var mine := {}
			for sk in d:
				mine[String(sk)] = float(d[sk])
			mine["shots"] = maxf(own_shots, float(mine.get("shots", 0.0)))  # (my rounds are counted here: the host's is what I last told it, _shots_out)
			Game.stats[Net.my_slot] = mine
			if "--netstats" in OS.get_cmdline_user_args():
				LogBatch.out("MY TALLY from the host: kills %d, blade %d, Laser-class %d, hits %d, shots %d (the host has %d)" % [int(mine.get("kills", 0)), int(mine.get("blade", 0)), int(mine.get("lasers", 0)), int(mine.get("hits", 0)),
					int(mine["shots"]), int(float(d.get("shots", 0.0)))])
		elif kind == "sh" and Net.is_host() and d is Dictionary:  # (a guest's own rounds fired: _shots_in)
			_shots_in(_from, d)
		elif kind == "deck" and Net.is_host() and story != null and story.recovery != null:  # (a guest's machine down in the hangar)
			story.recovery.guest_down(_from)
		elif kind == "flt" and not Net.is_host() and d is Dictionary:  # (the fleet's salvos, the host's: Bombardment.on_net)
			Bombardment.on_net(d)
		elif kind == "brv" and not Net.is_host() and d is Dictionary and Game.swarm != null:  # (a recycled wave's dead back: Swarm.remote_revive)
			Game.swarm.remote_revive(d.get("ids", PackedInt32Array()), int(d.get("t", 0)), d.get("o") == true)
		elif kind == "bul" and not Net.is_host() and d is Dictionary and Game.swarm != null:  # (the WaveDirector's Laser-class real here too: Swarm.unlurk / unlurk_blob)
			var uln: int = Game.swarm.unlurk(int(d["n"])) if d.has("n") else (Game.swarm.unlurk_blob(int(d["b"])) if int(d.get("b", -1)) >= 0 and int(d["b"]) < Game.swarm.blobs.size() else 0)
			LogBatch.out("SWARM unlurk on the host's word: %s, %d Laser-class real" % [d, uln])
		elif kind == "lreveal" and not Net.is_host() and d is Dictionary and lasers != null:
			lasers.reveal_blob(int(d.get("b", -1)), String(d.get("h", "fired")), true))  # (reveal on fire: the host's word)
	Net.pilot_state.connect(func(slot, data):
		if remotes.has(slot):
			remotes[slot].receive(data))
	Net.shot.connect(func(slot, from, vel, cal, splash):
		if slot != Net.my_slot and cal >= ProjectilePass.CAL_MARK:  # (a mod's projectile, beam or missile, list item 32: a harmless copy)
			weapons.projectiles().remote(slot, from, vel, cal, splash, remotes.get(slot))
		elif slot != Net.my_slot:
			# Rifle rounds leave the drawn machine's rifle muzzle (it shows them firing).
			var port: Array = []
			# (THE EXTRA PYLON ARMS: a round off one of them is that arm's, never the nearest hand gun's or a shoulder pylon's)
			var seen: bool = remotes.has(slot) and not remotes[slot]._out and (remotes[slot].model.visible or spectate != null and spectate.watching(slot))
			var aux := AuxPylons.hear(slot, from, vel, cal, remotes[slot]._newest_p - remotes[slot].pos) if seen else -1
			# Pintle rounds (the cannons' calibres: above the arm guns' 1.0, or the 20 mm's 0.8):
			# that machine's barrel kicks back too.
			var pintle: bool = aux < 0 and remotes.has(slot) and (cal >= 1.5 or cal < 0.9) and remotes[slot].model.visible \
				and not remotes[slot]._out and (remotes[slot].model as MechModel).fire_pintle_near(from - Game.origin)
			var own := Weapons.NO_STATS
			if aux >= 0:
				var xa: Dictionary = remotes[slot].model.style_state["aux"][aux]
				from = AuxPylons.muzzle(xa) + Game.origin
				if cal < 1.5 and splash <= 0.0:
					own = Equipment.gun_stats(String(xa["mod"]))  # (a mod's gun on it: its own pellets and sound; the 87-P: none)
			elif remotes.has(slot) and cal < 1.5 and splash <= 0.0 and not pintle:
				var rm: MechModel = remotes[slot].model
				var at: Vector3 = from - Game.origin
				var hand := 1
				if rm.livery.has("rifle_l"):  # (a gun each hand, list item 40: the one it left by)
					hand = 0 if rm.rifle_muzzle(0).distance_squared_to(at) < rm.rifle_muzzle(1).distance_squared_to(at) else 1
				own = Equipment.gun_stats(Livery.gun_of(rm.livery, hand))
				if (not own.is_empty() or rm.livery.has("pylon_guns")) and rm.pintles_deployed() > 0.5:  # (a mod's hand gun, the pylon 87-Ps out: theirs is the plain 36 mm)
					var arm := minf(rm.rifle_muzzle(0).distance_squared_to(at), rm.rifle_muzzle(1).distance_squared_to(at))
					var pd := Vector2(rm.pintle_muzzle(0).distance_squared_to(at), rm.pintle_muzzle(1).distance_squared_to(at))
					if minf(pd.x, pd.y) < arm:
						own = Equipment.gun_stats(Livery.pylon_gun(rm.livery, 0 if pd.x <= pd.y else 1))  # (a mod's gun on that pylon: its own pellets and sound, list item 6; the 87-P: none)
				var watched: bool = spectate != null and spectate.watching(slot)  # (its model hidden: we sit inside it, Spectate)
				var ri := rm.nearest_rifle(from - Game.origin) if (rm.visible or watched) and not remotes[slot]._out else -1
				if ri >= 0:
					from = rm.rifle_muzzle(ri) + Game.origin
					rm.fire_rifle(ri)
					port = rm.rifle_port(ri)
					port[0] = port[0] + Game.origin
					if watched:
						spectate.on_shot(ri)  # (their gun kicks in the seat's view)
			weapons.remote_shot(from, vel, cal, splash, slot, port, own))
	Net.chaff.connect(func(slot, pos, vel, yaw):
		if slot != Net.my_slot:
			Game.chaff.launch(pos, vel, yaw))
	Net.pilot_died.connect(func(slot, cause):
		if remotes.has(slot):
			remotes[slot].alive = false
			remotes[slot].cause = cause
			if String(cause) == Misconduct.CAUSE:
				pass  # (relieved of command and arrested: nobody grieves an arrest)
			elif TsfFight.is_hostile(remotes[slot]):
				pass  # (a rival in a PvP match)
			else:
				if (story == null or story.sortie) and Net.is_host():
					_wing_grief(remotes[slot], String(cause))
				_me("me_wingdown", 120.0)
			if Net.is_human(slot):
				_aa_check())
	Net.fx.connect(_on_fx)
	Net.start_mission.connect(func(): get_tree().reload_current_scene())
	# THE HOST LOST IN A SORTIE (docs/MP_AUDIT.md 13: a guest went straight to the menu with nothing on its record: no sortie,
	# kills or payout, and one killed and watching was never marked dead; the host's QUIT TO DESKTOP does this to everyone).
	# The guest's own record first (_return_to_base, still a client: only its own pilot's files), then out and to the menu (_home).
	Net.connection_failed.connect(func():
		_host_lost = true
		LogBatch.out("NET the host is lost in the sortie: %s" % ("already going home" if _returned else "this pilot's record, then the menu"))
		if JoinRun.joining():
			get_tree().change_scene_to_file(_home())  # (I never got into the fight: nothing to record)
			return
		if _returned:
			if not _home_wait:  # (under the way home's loading screen it goes on to _home() itself, now the menu)
				get_tree().change_scene_to_file(_home())
		else:
			_return_to_base("the host lost, then the main menu"))
	if Net.is_host():
		Net.hit_request.connect(func(slot, id, dmg, dir, claw):
			if id >= 0 and id < swarm.creatures.size():
				var bits: int = claw & Swarm.BLADE_MASK
				swarm.hit_remote = true  # (BETA ARMOUR: its parts were settled on the guest's machine)
				if bits in [Swarm.HIT_KNIFE_BIT, Swarm.HIT_SWORD_BIT, Swarm.HIT_SWORD_BIT | Swarm.HIT_HEAVY_BIT]:
					swarm.blade_hit(swarm.creatures[id], dmg, dir, slot, Vector3.INF, bits, claw & ~Swarm.BLADE_MASK)
				else:
					swarm.hit(swarm.creatures[id], dmg, dir, slot, Vector3.INF, claw & ~Swarm.BLADE_MASK)
				swarm.hit_remote = false)
		Net.splash_request.connect(func(slot, at, radius, dmg):
			swarm.splash_hit(at, radius, dmg, slot)
			swarm.mass_strike(at, Terrain.height(at.x, at.z), Vector3.ZERO, dmg, radius, slot)  # (a client's shell into the formation's mass)
			swarm.dormant_burst(at, radius, dmg, slot))  # (its missile on one lying dormant, MissileSeek)
		Net.shake_request.connect(func(slot, n): swarm.shake_off(slot, n))
		Net.beta_down.connect(swarm.knock_code)  # (a client's machine knocked one over)
		# (a guest's SHOTS FIRED: its own count, sent reliably (_shots_in). Till 0.7.10 the host counted the shot packets it got:
		# they go unreliable, so lost ones never counted, and a shotgun's pellets came in as one: NDIV-3E)
	else:
		Net.beta_snapshot.connect(swarm.apply_snapshot)
		Net.beta_killed.connect(swarm.remote_killed)
		Net.beta_hidden.connect(swarm.remote_hidden)
		Net.beta_down.connect(swarm.remote_down)
		Net.beta_swing.connect(swarm.remote_swing)
		Net.beta_claw.connect(swarm.remote_claw)
		Net.beta_rejoin.connect(swarm.remote_rejoin)
		Net.local_splash.connect(swarm.predict_splash)
		Net.blob_positions.connect(swarm.apply_blobs)
		Net.you_hit.connect(_on_player_hit)
		Net.bombing_start.connect(_call_bombers)
		Net.results.connect(_show_results)
		Net.latched_display.connect(func(slot, count, parts):
			if remotes.has(slot):
				remotes[slot].set_latched(count, parts))
		Net.latched.connect(_on_latched)
func _net_echo_tick(dt: float) -> void:
	if _echo == null:
		_echo = RemotePilot.new()
		_echo.setup(2, SLOT_COLOUR[2], player_model.livery)
		_echo.pos = player.pos + player.basis() * NET_ECHO_OFF
		_echo.position = Game.to_render(_echo.pos)
		world_root.add_child(_echo)
	_echo_t -= dt
	if _echo_t <= 0.0:
		_echo_t = STATE_RATE
		var d := player.pack_state(Time.get_ticks_msec() / 1000.0)
		var at := player.pos + player.basis() * NET_ECHO_OFF
		d[1] = at.x
		d[2] = at.y
		d[3] = at.z
		_echo.receive(d)


## Send my mech's state (and, as host, the AI wingmen and the BETA near each client).
func _net_send(dt: float) -> void:
	if _net_echo and not Net.online():
		_net_echo_tick(dt)
	if not Net.online():
		return
	var now := Net.clock_ms() / 1000.0  # simulation time, so packets are evenly spaced
	_state_t -= dt
	if _state_t <= 0.0:
		_state_t = STATE_RATE
		Net.send_state(Net.my_slot, player.pack_state(now))
		if Net.is_host():
			for wm in Game.wing:
				if wm is Wingman:
					Net.send_state(wm.slot, wm.pack_state(now, player))
	if not Net.is_host():
		return
	# BETA snapshots at 20 Hz per client, each client on its own physics tick (3 ticks per
	# snapshot at 60 Hz: up to three clients never share a tick), so the cost is spread out.
	# (WING SIZE 8, list item 26: seven guests share the three ticks by slot % 3, never more than three on one: 3, 6 / 1, 4, 7 /
	# 2, 5, 8 less the host's own slot)
	var every := maxi(roundi(Engine.physics_ticks_per_second * SNAPSHOT_RATE), 1)
	var tick := Engine.get_physics_frames()
	var ts := Time.get_ticks_usec()
	for slot in remotes:
		if Net.is_human(slot) and tick % every == slot % every:
			var peer := Net.peer_of_slot(slot)
			for pkt in swarm.snapshot_packets(slot, _snap_at(slot)):
				Net.send_beta_snapshot(peer, pkt)
	_prof("snap", ts)
	_blob_t -= dt
	if _blob_t <= 0.0:
		_blob_t += Swarm.PACK_EVERY
		for pkt in swarm.blob_packets():
			Net.send_blobs(pkt)


## The host: where a guest's BETA snapshots are centred: on its machine; lost and SPECTATING, on whoever it's watching (its fx "spw").
## They stayed on its wreck (a player 2026-12-26, "some pretty bad beta rubberbanding", while watching another pilot): past 250 m of
## it the BETA round the watched pilot had only what was left of the budget, and past SNAP_RADIUS none at all.
var _watching := {}  # guest slot -> the slot it's watching
func _guest_watching(slot: int, who: int) -> void:
	if int(_watching.get(slot, -1)) == who:
		return
	_watching[slot] = who
	if remotes.has(slot):
		LogBatch.out("NET slot %d is lost and watching slot %d: its BETA from round there, %.0f m from its wreck" % [slot, who, _snap_at(slot).distance_to(remotes[slot].sim_pos)])


func _snap_at(slot: int) -> Vector3:
	var r = remotes[slot]
	if r.alive or not _watching.has(slot):
		return r.sim_pos
	var w := int(_watching[slot])
	if w == Net.my_slot:
		return player.pos
	if remotes.has(w):
		return remotes[w].sim_pos
	for wm in Game.wing:
		if wm is Wingman and int(wm.slot) == w:
			return wm.pos
	return r.sim_pos


## The host: each guest its own tally (kills, Laser-class, blade kills, shots, hits) once a second while it changes. It was the
## host's alone until the debrief rows (docs/MP_AUDIT.md 2): a guest leaving early recorded 0, its Laser-class kills never
## reached its pilot's record, its own kill barks never fired.
var _stats_t := 0.0
var _stats_sent := {}
func _stats_tick(dt: float) -> void:
	_stats_t -= dt
	if _stats_t > 0.0 or not Net.online():
		return
	_stats_t = 1.0
	if not Net.is_host():
		_shots_out()
		return
	for sl in Game.stats:
		if int(sl) == Net.my_slot or not Net.is_human(int(sl)):
			continue
		var h: int = (Game.stats[sl] as Dictionary).hash()
		if int(_stats_sent.get(sl, 0)) != h:
			_stats_sent[sl] = h
			Net.send_sortie_ev("st", (Game.stats[sl] as Dictionary).duplicate(), int(sl))


## SHOTS FIRED (NDIV-3E): every pilot counts its own rounds, as Weapons counts the host's (a shotgun's pellets each). A guest tells
## the host its total once a second while it changes (sortie event "sh", reliable); the host takes the rise on the last total it
## heard, at most SHOTS_RATE_MAX a second since then (four guns at Equipment.SHOTS_MAX, with room), never a fall.
const SHOTS_RATE_MAX := 200.0
var _shots_sent := -1
var _shots_heard := {}  # (host) slot -> [the total taken so far, mission_t then]


func _shots_out() -> void:
	var n := int((Game.stats.get(Net.my_slot, {}) as Dictionary).get("shots", 0.0))
	if n != _shots_sent:
		_shots_sent = n
		Net.send_sortie_ev("sh", {"n": n})


func _shots_in(slot: int, d: Dictionary) -> void:
	var nv = d.get("n", 0)
	if slot == Net.my_slot or not Net.is_human(slot) or not (nv is int or nv is float) or not is_finite(float(nv)):
		return
	var n := int(clampf(float(nv), 0.0, 1.0e8))
	var last: Array = _shots_heard.get(slot, [0, 0.0])
	var rise := mini(n - int(last[0]), ceili((maxf(mission_t - float(last[1]), 0.0) + 2.0) * SHOTS_RATE_MAX))
	if rise <= 0:
		return
	_shots_heard[slot] = [int(last[0]) + rise, mission_t]
	Game.add_stat(slot, "shots", float(rise))
	if "--netstats" in OS.get_cmdline_user_args():
		LogBatch.out("SHOTS slot %d: %d fired, +%d (its tally %d)" % [slot, n, rise, int((Game.stats.get(slot, {}) as Dictionary).get("shots", 0.0))])


## DAMAGE WEAR ON THE OTHERS' MACHINES (docs/MP_AUDIT.md 2: the scorch, the stripped paint and the smoking jump units were
## drawn on a machine's own screen alone; another human's, and the host's AI wing as a guest sees it, stayed factory fresh).
## Each game sends the health of the machines that are its own (its pilot's; the host: its AI wing's too) when it changes,
## at most every 2 s: fx "wear", a = (slot, parts 0-2, parts 3-5), b = (parts 6-7, 0, 0), each part 0..15 of its full health
## in MechModel.DAMAGE_PARTS' order, three to a float.
var _wear_t := 0.0
var _wear_sent := {}
func _wear_tick(dt: float) -> void:
	_wear_t -= dt
	if _wear_t > 0.0 or not Net.online() or player == null:
		return
	_wear_t = 2.0
	var mine: Array = []
	for pn in MechModel.DAMAGE_PARTS:
		mine.append(player.part_ratio(pn))
	_wear_send(int(player.slot), mine)
	if Net.is_host():
		for w in Game.wing:
			if w is Wingman:
				var rs: Array = []
				for pn in MechModel.DAMAGE_PARTS:
					rs.append(float(w.parts[pn]) / float(PilotMech.PART_MAX[pn]))
				_wear_send(int(w.slot), rs)


func _wear_send(slot: int, ratios: Array) -> void:
	var q: Array = ratios.map(func(r): return clampi(roundi(float(r) * 15.0), 0, 15))
	var f := [q[0] + 16 * q[1] + 256 * q[2], q[3] + 16 * q[4] + 256 * q[5], q[6] + 16 * q[7]]
	if _wear_sent.get(slot, [4095, 4095, 255]) == f:
		return  # (untouched, or as last sent)
	_wear_sent[slot] = f
	Net.send_fx("wear", Vector3(slot, f[0], f[1]), Vector3(f[2], 0, 0))


func _wear_in(a: Vector3, b: Vector3) -> void:
	var rp = remotes.get(int(a.x + 0.5))
	if not is_instance_valid(rp) or not rp.get("model") is MechModel:
		return
	var f := [int(a.y + 0.5), int(a.z + 0.5), int(b.x + 0.5)]
	var mo: MechModel = rp.model
	var uh := [1.0, 1.0]
	for i in MechModel.DAMAGE_PARTS.size():
		var r := float((f[i / 3] >> (4 * (i % 3))) & 15) / 15.0
		mo.set_damage(MechModel.DAMAGE_PARTS[i], r)
		if i >= 6:
			uh[i - 6] = r
	mo.unit_health = uh
