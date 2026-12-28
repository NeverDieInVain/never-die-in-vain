class_name Story
extends "res://scripts/story_debug.gd"
## A scripted story mission: its mission JSON has a "story" block (data/missions/story_01.json).
## The story's own flight (AI wingmen with scripted fates), a flight lead point they hold
## formation on (it flies the route at its own pace: nobody waits; a lagging player gets the follow calls,
## then the slave override), and a sequence of BEATS, each with
## its objective, waypoint, the leader's behaviour, timed CUES (radio lines, BETA groups waking and
## advancing, scripted deaths, the reinforcements) and the condition that moves on to the next.
## The story's beats happen whatever the player does; the player's own survival is real.
##
## Driven from main.gd: update() every physics tick, leader_for() for each wingman, autopilot()
## for --auto=story, result_slots() for the debrief. Places are the map zone's names (Terrain.point:
## pad, alpha, villages...), "farm:x,z" (the zone's farmstead nearest x, z), [x, z], or the story's
## own names for them ("points"), so moving the mission to another zone is a data change.
##
## Tests: --auto=story plays it through; --beat=<id> starts at a beat (the flight moved to the
## beat's "start" point); --story-down=<s> knocks the player down s seconds into the last stand
## (ending B); --tough keeps the test pilot's machine from dying (beat coverage, not difficulty).
##
## Weapons orders: a beat's cue [t, "weapons", "hold" | "free"(, "quiet")] sets the flight's standing
## WEAPONS HOLD / FREE (scripts/weapons_order.gd: under HOLD the AI flight fires only in self-defence;
## the lead barks "<FLIGHT>, weapons hold" / "weapons free!" unless "quiet"; the player is never
## held). The mission JSON's "weapons": "hold" starts the flight held; "weapons_auto": false keeps the
## AI lead from calling it free on its own (contact / near the objective) so the cues decide.
## Default: FREE. The older "hold_fire" cue (the story's own "hold your fire for my order") is separate
## and unchanged; a wingman fires only when both allow it.
##
## Lulls: a beat's "lulls" (scripts/story_lulls.gd) are its quiet-stretch chatter: exchanges said in order, only
## into quiet air with no story line due before they'd be out and no contact; tier 0, any real call cuts one.
##
## Flight plan (scripts/flight_plan.gd: the green route ribbon in the world and the line on the
## minimap; the settings' FLIGHT PLAN: WORLD + MAP / MAP ONLY / OFF): fed from the lead's orders
## (_plan_update), on every machine from the beat it's in. A "route" lead is a briefed plan and shows:
## from where the lead was ordered, through its "via" turn points to its "to", and on through the
## beats after it while each moves on when the lead arrives ("until": {"arrive"}) and the next is
## another "route" lead (up to 3 beats ahead: the legs the flight has been briefed; a beat whose
## waypoint is a BETA "group:" is a reaction to them, and the look-ahead stops short of it). Anything else
## (hold, fight, ring) clears it; so do "climb" and "flee" (scripted chaos: FIREFLIES' climb and run)
## unless the beat says otherwise. A new lead order (a divert, the compromised extraction, RTB /
## abort / bingo, help the line) replaces the plan. Per beat: "flightplan": false hides it for that
## beat (and stops the look-ahead there), true shows a climb / flee lead's route too; the cue
## [t, "flightplan", "off" | "on" | "auto"] does the same mid-beat ("auto": back to the default; it
## runs on co-op clients too). The story block's "flightplan": false: never shown in this story.
## Waypoint names: the story block's "plan_labels" {place: "NAME"}, else a "markers" place's
## label, else the place's own name (an "rtb..." place or "home": RTB); a modular sortie's places
## (coordinates by then) are named by their stage (THE LINE, PUSH, SEARCH, NEST, LZ, ALT LZ, RTB).
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/story.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   story_debug.gd  debug presets and skips, audits and logs, test hooks and the --auto=story autopilot
##   story_endings.gd  protection, last stand, disabled, after death, epilogue and the end
##   story_doctrine.gd  the kill doctrine (kd_*)
##   story_deaths.gd  scripted deaths and kills: gallop, blind, blow, mop, shred, laser kills, jump wrecks, depot blast
##   story_rescue.gd  reinforcements and rescues
##   story_follow.gd  follow/slave, easy follow and drills
##   story_lead.gd  moving the lead point and its pace
##   story_groups.gd  BETA group advance, creep, surge and the march
##   story_route.gd  flight plan, route chain, lead path, overshoot and the PLAN lead mode
##   story_music.gd  story music: preload, start, per-beat
##   story_core.gd  shared story helpers: places, radio queue, HUD, small lookups, and whatever the sections share
##   story_state.gd  every member variable, constant, enum, signal and inner class (Lead)
##   (engine base: Node)



func setup(main_node, mission: Dictionary) -> void:
	m = main_node
	p = m.player
	FlightNav.Rearm.reset()  # (a new mission: nobody's off to a supply)
	FlightNav.audit_reset()  # (THE PATH / SLOW AUDIT: this mission's flown points)
	LinePosts.audit_reset()  # (THE LINE POSTS: THE LINE AUDIT)
	FlightNav.all.append(nav)
	radio = m.radio
	hud = m.hud
	swarm = m.swarm
	swarm.mission_cap = Swarm.own_cap(mission)  # (ACTIVE BETA, a custom mission's "active_cap")
	if swarm.mission_cap > 0:
		swarm.max_active = swarm.mission_cap
	lasers = m.lasers
	data = mission["story"]
	sortie = bool(data.get("sortie", false))
	_laser_known = not bool(data.get("lasers_secret", false))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--story-sd="):
			_test_sd = a.substr(11)
		elif a.begins_with("--watch="):
			_watch_cs = a.substr(8).get_slice(":", 0)
			_watch_r = float(a.substr(8).get_slice(":", 1)) if a.contains(":") else 0.0
	if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--follow-cam=")):
		# (captures only: a camera on one of the flight, tools/style/follow_cam.gd)
		var fc_s = load("res://tools/style/follow_cam.gd")
		var fc: Camera3D = fc_s.new()
		fc.name = "FollowCam"
		fc.cull_mask = 1
		main_node.world_vp.add_child(fc)  # (the world draws in its own viewport, under the HUD)
		fc.setup(self, fc_s.wanted())
	if "--farmlist" in OS.get_cmdline_user_args() and Game.props != null:
		# (tools: the zone's farmsteads, for picking a story's "farm:x,z", with the ground height)
		for f in Game.props.farmsteads:
			LogBatch.out("FARMSTEAD %.0f %.0f h %.0f" % [f.x, f.y, Terrain.height(f.x, f.y)])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hgrid="):
			# (tools: --hgrid=x0:z0:x1:z1:step: the ground heights on a grid, row by row, for laying out routes)
			var q := a.substr(8).split(":")
			var z := float(q[1])
			while z <= float(q[3]):
				var row := "HGRID z %6.0f:" % z
				var x := float(q[0])
				while x <= float(q[2]):
					row += " %4.0f" % Terrain.height(x, z)
					x += float(q[4])
				print(row)
				z += float(q[4])
	for k in data.get("points", {}):
		points[k] = _pt_static(data, data["points"][k])
	groups = data.get("groups", {})
	if m.mission_data.get("game_operation") is Dictionary:
		preload("res://scripts/custom_missions/own_radio.gd").begin(radio, m.mission_data["game_operation"])  # (a mission maker's speakers, sounds and CP)
	if data.get("events") is Array and (not (data["events"] as Array).is_empty() or data.get("objectives") is Dictionary):
		events = preload("res://scripts/story_events.gd").new()  # (a story's "events": conditions firing its own cues, scripts/story_events.gd)
		events.setup(self, data["events"])
	_march_setup()
	lasers.ignore_asleep = true  # the Laser-class aren't there until the story says so
	lasers.cluster = true  # far off: one sight line per formation
	# The displayed ceiling (LaserNet, the top): this story's ops ceiling (m over the ground, the
	# machine's top), and whether its Laser-class count as reported from the start (a "lasers_secret"
	# story's are confirmed by its "lasers_known" cue, or one by one as they're spotted or fire).
	_ops_ceiling = float(data.get("ops_ceiling", LaserNet.OPS_CEIL))
	lasers.ops_ceiling = _ops_ceiling
	lasers.confirm_all = _laser_known
	# REVEAL ON FIRE (LaserNet.reveal_on_fire; a story's "lasers_reveal": "fire", LASERJAGD's): the satellites track
	# the wave's area; a group is on the HUD and the waypoints once it has fired.
	lasers.reveal_on_fire = String(data.get("lasers_reveal", "")) == "fire"
	var lzk: Dictionary = data.get("laser", {})  # (a sortie's DIFFICULTY grade: the Laser-class' own window)
	lasers.recharge = float(lzk["recharge"]) * LaserNet.COOLDOWN_K if lzk.has("recharge") else LaserNet.RECHARGE  # (COOLDOWN_K, CHARGE_K: what a mod did to the game's)
	lasers.charge_time = float(lzk["charge"]) * LaserNet.CHARGE_K if lzk.has("charge") else LaserNet.CHARGE_TIME
	var lzn: Dictionary = data.get("laser_near", {})  # (THE NEAR FIELD: LaserNet, docs/laserjagd_anime.md; off without it)
	lasers.near_skim_r = float(lzn.get("skim_r", 0.0))
	lasers.near_kill_r = float(lzn.get("kill_r", 0.0))
	lasers.near_skim_feet = float(lzn.get("skim_feet", 3.0))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--laser-near="):  # (tests: THE NEAR FIELD on any story, skim_r,kill_r[,skim_feet]; 0 turns it off)
			var nv := a.substr(13).split(",")
			lasers.near_skim_r = float(nv[0])
			lasers.near_kill_r = float(nv[1]) if nv.size() > 1 else 0.0
			lasers.near_skim_feet = float(nv[2]) if nv.size() > 2 else 3.0
	hud.objective_title = "%s  -  OBJECTIVE" % String(data.get("title", "STORY"))
	hud.debrief_title = String(data.get("debrief_title", "MISSION OVER"))
	hud.debrief_sub = String(data.get("debrief_sub", ""))
	hud.debrief_note = String(data.get("debrief_note", ""))
	if not sortie:
		hud.names[p.slot] = [String(data.get("player_label", "0%d" % p.slot)), hud._pilot_name(p.slot)]
		# Radio: only the cast talks, the game's generic calls become the cast's own.
		radio.allowed = {"CP": true, "ME": true}
		for f in data["flight"]:
			radio.allowed[String(f["cs"])] = true
		for s in data.get("radio_extra", []):  # voices off the flight (HQ)
			radio.allowed[String(s)] = true
		radio.alias = data.get("alias", {}).duplicate()
		for k in radio.alias:  # ("{flight}": the flight's own takes of CP's name-baked lines, as a sortie's radio_alias)
			if radio.alias[k] is Array:
				radio.alias[k] = (radio.alias[k] as Array).map(func(c): return String(c).replace("{flight}", radio.flight_label().to_lower()))
	else:
		# (a sortie: everyone on the air, the mission's own aliases (radio_alias) kept, the story's on top)
		for k in data.get("alias", {}):
			radio.alias[k] = data["alias"][k]
	for k in data.get("radio_critical", []):
		radio.critical[String(k)] = true  # (tier 3: a death's own scream and the reactions to it)
	for k in data.get("radio_command", []):
		radio.commands[String(k)] = true  # (the story's own orders: never cut by a bark, never stale: Radio.commands)
	for k in data.get("radio_low", []):
		radio.low[String(k)] = true  # (tier 1: under the plot)
	radio.react_dead = data.get("react_dead", {})
	radio.react_burst = data.get("react_burst", {})  # (the flight's reactions to a mate going down: Radio._plan_burst)
	lulls.setup(self)  # (the beats' quiet-stretch chatter: scripts/story_lulls.gd)
	if not bool(data.get("cp_casualty_reports", true)):
		# The rookies take in their own losses: CP never calls a casualty, no generic
		# "signal lost" for any of the flight (their scripted reactions are all there is).
		for f in data["flight"]:
			radio.alias["down_%s" % f["cs"]] = []
	radio.tail_scale = float(data.get("radio_tail", 0.35))
	radio.SCRIPT.clear()  # (the demo sortie's timed launch chatter: the story has its own)
	# The flight, parked on the apron in a line abreast.
	# (a sortie: the cast's parks are from the centre of the wing's line, the same on every machine,
	# not from this machine's own slot spot)
	var base: Vector3 = start_of(mission, 0)[0] if sortie else start_of(mission)[0]
	var yaw: float = start_of(mission)[1]
	var b := Basis(Vector3.UP, yaw)
	lead.pos = pt(data.get("start", "base"))
	lead.yaw = yaw
	lead.noe = false
	if sortie:
		# The base's own AI wingmen (main.gd made them; a client has none: the host's are puppets
		# there) become the flight, parked beside the player, formed up on the lead point.
		var fs: Dictionary = data.get("flight_slots", {})
		var ff: Dictionary = data.get("flight_flanks", {})
		for wm in Game.wing:
			if not (wm is Wingman):
				continue
			var cs := String(wm.callsign)
			var st: Array = start_of(mission, wm.slot)
			wm.pos = st[0]
			wm.position = wm.pos
			wm.yaw = yaw
			wm.vel = Vector3.ZERO
			wm.reset_physics_interpolation()
			var so: Array = fs.get(cs, SORTIE_SLOTS.get(wm.slot, [0.0, 0.0, 110.0]))
			wm.slot_offset = Vector3(float(so[0]), float(so[1]), float(so[2]))
			var fl2: Array = ff.get(cs, [])
			if fl2.size() == 3:
				wm.flank = Vector3(float(fl2[0]), float(fl2[1]), float(fl2[2]))
			wm.story_park = true
			flight[cs] = wm
			slots[cs] = wm.slot
		ss = StorySortie.new()
		add_child(ss)
		ss.setup(self, mission)
	for f in data["flight"]:
		var slot := int(f["slot"])
		var cs := String(f["cs"])
		var spot: Array = f.get("park", [0.0, 0.0])
		var at := base + b * Vector3(float(spot[0]), 0, float(spot[1]))
		at.y = Terrain.height(at.x, at.z)
		if sortie and Net.online() and not Net.is_host():
			# A modular sortie's cast pilot (THE CAPTAIN'S WING: Kurenai) on a co-op client: the host
			# flies her; here she's a puppet on the host's state (main.gd sends every AI Wingman's).
			var rp := RemotePilot.new()
			rp.setup(slot, Color(0.6, 0.64, 0.6), _livery(f, slot))
			rp.callsign = cs
			rp.pos = at
			rp.position = at
			m.world_root.add_child(rp)
			Game.wing.append(rp)
			m.remotes[slot] = rp
			hud.names[slot] = [String(f.get("label", cs)), String(f.get("name", cs))]
			continue
		var off: Array = f.get("offset", [0.0, 0.0, 0.0])
		var wm: Wingman = m.add_wingman(slot, cs, Vector3(float(off[0]), float(off[1]), float(off[2])), at, Color(0.6, 0.64, 0.6), _livery(f, slot))
		wm.scripted = true
		wm.tac_scripted = sortie  # (a sortie's cast pilot fights HOLD / ENGAGE as the wing does: Wingman.ENGAGE_IN)
		wm.story_tough = bool(f.get("tough", data.get("flight_tough", false)))  # (a pilot the story never kills: back up after a knock-down; flight_tough: none dies before the story kills them)
		wm.story_hurt = wm.story_tough and bool(f.get("hurt", data.get("flight_hurt", false)))  # (knocked about for real, short of dying: Wingman.story_hurt; a pilot's own "hurt": false, the veteran, isn't)
		wm.set_skill(_skill(f))
		wm.blade_last_resort = String(f.get("blade", data.get("flight_blade", ""))) == "last_resort"  # (the Type-79 only out of rounds: Wingman.blade_last_resort)
		wm.pilot_class = String(f.get("class", ""))
		if wm.pilot_class != "":
			LogBatch.out("PILOTRANKS story flight %s flies as %s" % [cs, wm.pilot_class])
		wm.story_park = true
		wm.yaw = yaw
		wm.label = String(f.get("label", "0%d" % slot))
		var fl: Array = f.get("flank", [])
		if fl.size() == 3:
			wm.flank = Vector3(float(fl[0]), float(fl[1]), float(fl[2]))
		flight[cs] = wm
		slots[cs] = slot
		hud.names[slot] = [wm.label, String(f.get("name", cs))]
	if "--lineup" in OS.get_cmdline_user_args():
		# Test shot (liveries): One and Two parked side by side just in front of the player, facing them.
		var fwd := b * Vector3(0, 0, -1)
		var right := b * Vector3(1, 0, 0)
		for pair in [["S1", -13.0], ["S2", 13.0]]:
			var wm: Wingman = flight[pair[0]]
			wm.pos = p.pos + fwd * 34.0 + right * float(pair[1]) * 0.75
			wm.pos.y = Terrain.height(wm.pos.x, wm.pos.z)
			wm.yaw = yaw + PI
	if data.has("hangar"):
		hangar = HangarBase.new()
		m.world_root.add_child(hangar)
		hangar.setup(self)
	radio.preload_leader(int(data.get("second_leader", 1)))
	radio.preload_story(mission, sortie)  # (its own lines' takes in the background: a story sortie's cast aren't in Radio's preload)
	_preload_music()
	_prebuild_reinforcements()
	StoryFront.setup(self)  # (Story Mission 2's front-line extras: the far Laser-class horizon)
	if bool(data.get("death_cams", false)):
		death_cam = DeathCam.new()  # (the flight's deaths in a DATALINK inset: scripts/death_cam.gd)
		add_child(death_cam)
		death_cam.setup(self)
	Prologue.prebuild(self)  # (Prologue II's paint range, built now, and its guns locked: scripts/prologue.gd)
	if data.has("depot"):
		depot = Depot.new()  # (FIREFLIES' Kamiyama depot: scripts/depot.gd)
		m.world_root.add_child(depot)
		depot.setup(self)
	if "--farms" in OS.get_cmdline_user_args() and Game.props != null:
		for f in Game.props.farmsteads:
			LogBatch.out("FARM %d %d" % [f.x, f.y])
	for i in data["beats"].size():
		var bt: Dictionary = data["beats"][i]
		beats[String(bt["id"])] = bt
		order.append(String(bt["id"]))
	tough = "--tough" in OS.get_cmdline_user_args() or bool(DebugScenes.story_cfg().get("tough", false))
	p.invuln = p.invuln or bool(DebugScenes.story_cfg().get("invuln", false))  # (a story benchmark: bench_lj_hold)
	_invuln_arg = p.invuln
	if data.has("protect_until"):
		_protect_i = order.find(String(data["protect_until"]))
	if (Resupply.wanted(mission) or " --rs-test=" in " " + " ".join(OS.get_cmdline_user_args())) and not "--rs-off" in OS.get_cmdline_user_args():  # (--rs-off: A/B its cost)
		# (the supply convoy / the supply drop: scripts/resupply.gd; made on every machine, so its trucks
		# get the same Allies ids everywhere)
		rs = XinbaMake.resupply()
		m.world_root.add_child(rs)
		rs.setup(self, mission)
		# (its own lines' takes in the background too: the module says them by code, not the story's data, so preload_story
		# above never named them and each was read from disk the moment it went on the air; perf 2026-11-29, THE SEAWALL:
		# "radio 10.9 ms" in a 57 ms frame as the FARP's st_rs_fp_hit went out)
		radio.preload_story(Resupply.LINES)
	var drop := preload("res://scripts/op_orbital.gd")
	if drop.wanted(mission) and not JoinRun.joining():
		# (THE ORBITAL DROP, a game operation's "insertion": "orbital": the drop scene over the flight, before the first beat)
		orbital = drop.new()
		add_child(orbital)
		orbital.setup(self)
	if OpRespawn.wanted(mission):
		# (ARCADE RESPAWNS in a game operation, list item 37: every machine has one; the host decides each respawn)
		var orp := OpRespawn.new()
		m.world_root.add_child(orp)
		orp.setup(m, mission)
	if OpHerds.wanted(mission):
		# (a game operation's herds with orders, list item 8: hold, or walk a route; every machine has one, the host moves them)
		var oh := OpHerds.new()
		m.world_root.add_child(oh)
		oh.setup(self, mission)
	var opg := preload("res://scripts/op_generators.gd")
	if opg.wanted(mission):
		# (a game operation's BETA GENERATORS: every machine has one, the host brings them up)
		var gn := opg.new()
		m.world_root.add_child(gn)
		gn.setup(self, mission)
	var opt := preload("res://scripts/op_tunnels.gd")
	if opt.wanted(mission):
		# (a sortie on a tunnel map, BLACK MARROW: the tunnels' own BETA, the flight stood on the rock's floor)
		var otn := opt.new()
		m.world_root.add_child(otn)
		otn.setup(self, mission)
	if BetaDrop.wanted(mission):
		# (a game operation's BETA that fall from a height, and an event's "teleport": every machine has one, the host decides)
		var bdp := BetaDrop.new()
		m.world_root.add_child(bdp)
		bdp.setup(self, mission)
	if OpStrains.wanted(mission):
		# (a game operation's Laser-class / Heavy Laser-class / Fort-class that come again or arrive on an event: the host decides)
		var ost := OpStrains.new()
		m.world_root.add_child(ost)
		ost.setup(self, mission)
	if OpFlights.wanted(mission):
		# (a game operation's TSF flights, list item 8: the game's own AI on their own lead points; the host flies them)
		var opf := OpFlights.new()
		m.world_root.add_child(opf)
		opf.setup(self, mission)
	if OpTakeover.wanted(mission):
		# (TAKEOVER, list item 8: a lost pilot takes over a TSF FLIGHT's machine; every machine has one, the host decides)
		var otk := OpTakeover.new()
		m.world_root.add_child(otk)
		otk.setup(m, mission)
	if PvpMatch.wanted(mission):
		# (PvP in a game operation, list item 38: every machine has one; the host decides every hit and keeps the score)
		var pvp := PvpMatch.new()
		m.world_root.add_child(pvp)
		pvp.setup(m, mission)
	var first := String(order[0])
	var dbg := DebugScenes.story_cfg()  # (a DEBUG SCENES midpoint: debug_start)
	if not dbg.is_empty():
		first = String(dbg.get("beat", first))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--beat="):
			first = a.substr(7)
		elif a == "--bomb-run" and sortie:
			# (tests / screenshots: straight to the exit's bombing run, the Laser-class down: the first exit beat
			# that calls the bombers; with --sortie-roll=exit:<variant> any of them)
			for bid in order:
				if String(beats[bid].get("stage", "")) == "exit" and (beats[bid].get("cues", []) as Array).any(func(q): return String(q[1]) == "bombers"):
					first = String(bid)
					break
		elif a.begins_with("--story-down="):
			_down_at = float(a.substr(13))
			_story_down = true
		elif a.begins_with("--story-eject="):
			_pod_eject_at = float(a.substr(14))  # (with --story-down: J this long after going down)
		elif a.begins_with("--story-podout="):
			_pod_out_at = float(a.substr(15))
	var ep_id := String(data.get("epilogue", ""))
	if first == ep_id and ep_id != "" and beats.has(ep_id):
		# (--beat=<the epilogue>: it's run with the pilot dead (_after_death), so start at the
		# scripted end that leads into it: the death, then the epilogue, the funeral, the debrief)
		var fr: Array = beats[ep_id].get("from", [])
		first = "overrun" if fr.has("overrun") else (String(fr[-1]) if not fr.is_empty() else first)
		LogBatch.out("STORY --beat=%s: the epilogue runs after the pilot's death: from beat %s" % [ep_id, first])
	fleet = ZoneFleet.ensure(m.world_root, mission, m.weather != null and m.weather.lamps())
	if fleet != null and fleet.damage != null:
		fleet.damage.story = self  # (the fleet under fire: CP's words, the HUD's toasts)
	if first == String(order[0]) and fleet != null and fleet.carrier != null and CarrierStart.wanted(data) and not JoinRun.joining():
		carrier = CarrierStart.new()  # (THE DECK START: up the elevators, off the pads; the beats wait till you have the stick)
		add_child(carrier)
		carrier.setup(self, fleet)
	if first != String(order[0]):
		_skip_to(first, String(dbg.get("start", "")), String(dbg.get("start_heading", "")))
	elif carrier == null and bool(data.get("air_start", false)):
		_skip_to(first)  # (AN AIR START, the story's "air_start": the flight already flying at its start, NOE: off the carrier, THE NAVAL HIVE)
	_enter(first)
	if first != String(order[0]) and beats[first].has("skip_lead"):
		_set_lead(beats[first]["skip_lead"])  # (a beat whose lead flies on from the one before: its orders when skipped to)
	if first != String(order[0]) and lead.noe:
		nav.alt = lead.agl  # (a skipped-to climb: the flight's already up there)
		if lead.agl > 100.0:
			p.pos.y = Terrain.height(p.pos.x, p.pos.z) + lead.agl
			p.prev_pos = p.pos
			p.noe_agl = lead.agl
			for wm in flight.values():
				wm.pos.y = Terrain.height(wm.pos.x, wm.pos.z) + lead.agl
	if not dbg.is_empty():
		debug_start(dbg)


func _enter(id: String) -> void:
	if not beats.has(id):
		push_error("story: no beat %s" % id)
		return
	if not beat.is_empty():
		var left: Array = beat.get("cues", [])
		for i in range(_cue_i, left.size()):
			if String(left[i][1]) in CARRY_CUES:
				if _log:
					LogBatch.out("STORY %.1f beat %s left early: carrying %s" % [m.mission_t, beat.get("id", ""), str(left[i].slice(1))])
				_cue(left[i])
		_cue_i = left.size()
	# "queue_expire": s (the story's): lines the last beat queued that haven't gone out within s
	# of this one starting are dropped (old chatter mustn't pile up and hold up what's next:
	# a beat that waits for the radio to go quiet, the landing).
	var qe := float(data.get("queue_expire", 0.0))
	if qe > 0.0 and not beat.is_empty():
		for q in _queue:
			if q.size() <= 3:
				q.append(m.mission_t + qe)
	beat = beats[id]
	beat_t = 0.0
	if not beats_seen.has(id):
		beats_seen[id] = m.mission_t
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gone-group=") and a.substr(13).get_slice("@", 1) == id and groups.has(a.substr(13).get_slice("@", 0)):
			# (tests: --gone-group=<group>@<beat>: that group wiped out as the beat starts, the bombs before it; the "gone" exit)
			var gone_n: int = swarm.vaporise_groups([int(groups[a.substr(13).get_slice("@", 0)])], [], 0.0)
			LogBatch.out("STORY %.1f test: %s gone at %s (%d BETA)" % [m.mission_t, a.substr(13).get_slice("@", 0), id, gone_n])
	lulls.enter(beat)
	if not detour.is_empty():
		detour = {}  # (a detour (scripts/evac.gd's convoy defence) belonged to the beat before: this one's orders win)
		_mk_beat = null
	_plan_cue = beat.get("flightplan", null)
	_interrupts.clear()  # (a reply whose prompt never went out goes with it)
	_dead_seen.clear()
	_after_reg.clear()
	_when_reg.clear()
	_landed_t = -1.0
	_landed_at.clear()
	_land_wait_t = 0.0
	_land_n = 0
	_land_next = 0.0
	if _pn_on:
		hud.objective_key = _pn_key
		if _pn_test and _pn_test_ok:
			LogBatch.out("POST NUDGE TEST PASS: posted after the nudge, the beat on")
	# (the pilot's own lines boosted in a loud stretch, the rest ducked under them: Radio.me_boost_db;
	# the Developer 2026-10-21, FIREFLIES report #13)
	radio.me_boost_db = float(beats.get(id, {}).get("me_db", 0.0))
	radio.me_duck_db = float(beats.get(id, {}).get("me_duck", 0.0))
	_pn_t = 0.0
	_pn_n = 0
	_pn_next = 0.0
	_pn_on = false
	_beat_radio_t = radio.t
	# The radio for this beat: the story's own aliases on top of the mission's (a beat's "alias"
	# is a dictionary, or the name of one in the story's "beat_alias"), and "story_radio": only
	# the story's own lines go out (plus the story's "radio_keep" stock ones).
	if _base_alias.is_empty():
		_base_alias = radio.alias.duplicate()
	radio.alias = _base_alias.duplicate()
	var ba = beat.get("alias", {})
	if ba is String:
		ba = data.get("beat_alias", {}).get(ba, {})
	for k in ba:
		radio.alias[k] = ba[k]
	radio.story_only = bool(beat.get("story_radio", false))
	radio.story_keep = {}
	for k in data.get("radio_keep", []):
		radio.story_keep[String(k)] = true
	_fire_watch = {}
	_spots.clear()
	if bool(beat.get("rescue_hold", false)):
		_rescue_hold = true
	if _funeral == null and _funeral_pre == null and not "--no-funeral" in OS.get_cmdline_user_args() 			and (beat.get("cues", []) as Array).any(func(q): return String(q[1]) == "funeral"):
		# (built ahead, hidden, a person a frame while this beat plays: the cue only shows it)
		_funeral_pre = Funeral.make()
		m.add_child(_funeral_pre)
		_funeral_pre.prepare(self)
	_cue_i = 0
	cue_done.clear()
	_wait_t = -1.0
	_quiet_t = 0.0
	_mop_end = -1.0
	_mop_groups = []
	_beat_kills0 = _kills_now()
	_pilot = ""
	_nag_t = float(beat.get("nag", {}).get("every", 20.0))
	_drift_t = 0.0
	_drill_n = 0
	# The BETA's pace: the beat's own "beta_speed", else the mission's (individuals' ground speed
	# and the formations' roll-in speed alike).
	swarm.set_speed_k(float(beat.get("beta_speed", data.get("beta_speed", 1.0))))
	if _log:
		var k := []
		for s in Game.stats:
			k.append("%d:%d" % [s, int(Game.stats[s]["kills"])])
		LogBatch.out("STORY %.1f beat %s  (kills by slot %s; lead %.0f m from %s; player %.0f m from lead)" % [m.mission_t, id, " ".join(k), _flat(lead.pos, _lead_to), _lead_mode, _flat(p.pos, lead.pos)])
	if not op_mark.is_empty() and (String(beat.get("stage", "")) == "rtb" or id in [String(data.get("win_beat", "")), String(data.get("lose_beat", ""))]):
		op_mark = {}  # (over, or going home: the mission's own orders from here)
	detour = op_mark.duplicate()  # (a detour is the beat's: the next one starts clean; a mission maker's mark stays, set_op_mark)
	_mk_det = 0
	if beat.has("objective"):
		hud.objective = String(beat["objective"])
		hud.objective_key = String(beat.get("key", ""))
		hud.objective_note = String(beat.get("note", ""))
	if op_mark.has("objective"):
		_op_words()
	if beat.has("lead"):
		_set_lead(beat["lead"])
	else:
		_plan_update("beat")  # (the lead flies on: the look-ahead from this beat, its own "flightplan")
	_kd_enter(id)
	# "hover": {cs: m}: those pilots fight this beat up on their jump units, m over the ground (under
	# the laser ceiling: Wingman.fight_hover); everyone else (and every beat without it) on their feet.
	var hov: Dictionary = beat.get("hover", {})
	for cs in flight:
		if flight[cs] is Wingman:
			flight[cs].fight_hover = float(hov.get(cs, 0.0))
	if _log and not hov.is_empty():
		LogBatch.out("STORY %.1f hover: %s fight on their jump units this beat" % [m.mission_t, str(hov)])
	if not beat.has("timer") and timer > 0.0:
		timer = -1.0e9  # (the countdown belonged to the beat before)
	if beat.has("timer"):
		timer = float(beat["timer"])
		_timer_calls = beat.get("timer_calls", {})
	if _log and String(id) == String(data.get("last_stand", "")):
		_log_ceiling()
	if ss != null:
		ss.on_enter(id)
	if _auditlog:
		_audit_log()
	if beat.has("decoys"):
		# A slow player still up in the envelope: the first shot meant for them goes to one of
		# these (whose story ends in that beam anyway), if it's still up there too.
		var who: Array = beat["decoys"]
		lasers.reprieves = int(beat.get("reprieves", 1))
		lasers.decoy = func():
			for cs in who:
				if flight.has(cs) and flight[cs].alive and flight[cs].agl > 60.0 and flight[cs]._end_t < 0.0:
					if _log:
						LogBatch.out("STORY %.1f laser reprieve: the shot goes to %s" % [m.mission_t, cs])
					return flight[cs]
			return null


func update(dt: float) -> void:
	if orbital != null:
		return  # (THE ORBITAL DROP: the first beat's clock starts at touchdown)
	if JoinRun.joining():
		return  # (JOIN IN PROGRESS: the beat, its clock and what's happened come from the host first)
	var _hq := Hitch.t()  # (--hitchlog / --cpuprof: the story tick's parts, mission.*)
	FlightNav.clock = m.mission_t  # (the movement layer's clock: every flown point's guard and log)
	FlightNav.audit_all(dt)  # (THE PATH / SLOW AUDIT: every flown point's turns and pace with BETA in reach)
	_hq = Hitch.lap2("mission.audit_all", _hq)
	if carrier != null and carrier.busy() and p.alive:
		# (the music still ticks: the deck's own "music" cue, BEACHHEAD's radio static at 1.5 s, waits on the crossfade out
		# of what's playing, and without this it never started: the old track ran on until the launch's; the Developer
		# 2026-11-15 "different music for mission start, radio static song maybe")
		_music(dt)
		return  # (THE DECK START: still on the ship; the first beat runs once you have the stick)
	if not p.alive:
		if OpRespawn.holds() or OpRespawn.mine_coming():
			# (ARCADE RESPAWNS, list item 37: a pilot's new machine is on its way, so the operation goes on as with a human still up)
			if slave:
				slave = false
				hud.slave_on = false
		elif sortie and Net.is_host() and m.after_action == null and m.other_humans_alive():
			# A sortie in co-op: another human still flies it, so it goes on for real (the host
			# runs the beats); the after-action only when the last of them is gone.
			if slave:
				slave = false
				hud.slave_on = false
		else:
			_after_death(dt)
			return  # it ended with you: no story left to tell (main.gd runs the death), bar its epilogue
	_protect(dt)
	_deaths_react()
	_disabled(dt)
	if depot != null:
		depot.tick(dt)
	_end_tick(dt)
	if events != null:
		events.tick(dt)
	_advisory_tick()
	if _wingmode != null:
		_wingmode.tick(dt, self)  # (tests, --wingmode-log: the AI flight's movement modes in transit / RTB)
	if _holdpos != null:
		_holdpos.tick(dt, self)  # (tests, --holdpos-log: the AI flight on the hold beats' line)
	if _log and _lead_mode in ["flee", "climb"] and fmod(m.mission_t, 4.0) < dt:
		# (the run's pace: the lead (where, its heading, how far from where it's going), the wing,
		# the pilot, ground speed and height)
		var sp := "RUN %.0f %s lead %.0f m/s at (%.0f, %.0f) hdg %.0f, %.0f m to go" % [m.mission_t, beat.get("id", ""), Vector2(lead.vel.x, lead.vel.z).length(),
			lead.pos.x, lead.pos.z, fposmod(rad_to_deg(atan2(lead.vel.x, -lead.vel.z)), 360.0), _flat(lead.pos, _lead_to)]
		for cs in flight:
			if flight[cs].alive:
				sp += "  %s %.0f m/s agl %.0f" % [cs, Vector2(flight[cs].vel.x, flight[cs].vel.z).length(), flight[cs].agl]
		print(sp + "  you %.0f m/s agl %.0f, %.0f m behind the lead" % [Vector2(p.vel.x, p.vel.z).length(), p.agl, _flat(p.pos, lead.pos)])
	if _class_log and swarm != null and (String(beat.get("id", "")) != _class_beat or fmod(m.mission_t, 10.0) < dt):
		_class_beat = String(beat.get("id", ""))
		var all := {}
		var near := {}
		for c in swarm.creatures:
			if not Swarm.balive(c) or bool(swarm.blobs[int(Swarm.bblob(c))].get("asleep", false)):
				continue
			var k := String(Swarm.bkind(c))
			all[k] = int(all.get(k, 0)) + 1
			var cpos: Vector3 = Swarm.bpos(c) if bool(Swarm.bdet_or(c, false)) else swarm.blobs[int(Swarm.bblob(c))]["pos"]
			if _flat(cpos, p.pos) < CLASS_NEAR:
				near[k] = int(near.get(k, 0)) + 1
		LogBatch.out("CLASSLOG %.1f %s beat_t %.1f awake %s near %s" % [m.mission_t, _class_beat, beat_t, JSON.stringify(all), JSON.stringify(near)])
	if _wp_log and fmod(m.mission_t, 10.0) < dt:
		# (--wplog: the marker, the lead and where it's going, every 10 s: a client's should match the host's)
		var wp := _waypoint()
		var low := 9999.0  # (the wing's lowest height over the ground, the ones moving fast: flying)
		for cs in flight:
			if flight[cs].alive and Vector2(flight[cs].vel.x, flight[cs].vel.z).length() > 30.0:
				low = minf(low, flight[cs].agl)
		LogBatch.out("WPLOG %.0f %s wp (%.0f, %.0f) lead (%.0f, %.0f) agl %.0f %.0f m/s -> (%.0f, %.0f) %s; you (%.0f, %.0f) %.0f m from the wp; wing low agl %.0f" % [m.mission_t, beat.get("id", ""), wp.x, wp.z,
			lead.pos.x, lead.pos.z, lead.pos.y - Terrain.height(lead.pos.x, lead.pos.z), Vector2(lead.vel.x, lead.vel.z).length(), _lead_to.x, _lead_to.z, _lead_mode, p.pos.x, p.pos.z, _flat(p.pos, wp), low])
	if not _leak_sched.is_empty():
		_leak_tick()
	if _jump_wrecked and p.propellant > 2.0:
		p.propellant = 2.0  # (the tank's holed: nothing stays in it)
	if hangar != null:
		hangar.update(dt)
	beat_t += dt
	var cues: Array = beat.get("cues", [])
	while _cue_i < cues.size() and not (SimBout.live != null and SimBout.live.asking) and _cue_due(cues[_cue_i][0], dt):
		var _hz := Hitch.t()
		var _hl := "cue." + String(cues[_cue_i][1]) if Hitch.on else ""
		if not cue_done.has(_cue_i):
			_cue(cues[_cue_i])
		Hitch.lap(_hl, _hz)
		_cue_i += 1
	_nag(dt)
	_post_nudge(dt)
	_stray_tick(dt)
	_shot_lines_tick()
	_check_interrupts()
	_check_pairs()
	_music(dt)
	_tide(dt)
	_flush_queue()
	lulls.tick(dt)
	# (ambient chatter on the air is quiet for the story: SortieChatter, Radio.chatter)
	var quiet: bool = _cue_i >= cues.size() and _queue.is_empty() and (radio.current.is_empty() or radio.chatter.has(String(radio.current[0]))) and radio.queue.is_empty()
	_quiet_t = _quiet_t + dt if quiet else 0.0
	StoryFront.tick(self, dt)
	_hq = Hitch.lap2("mission.front", _hq)
	if ss != null:
		ss.tick(dt)
		_hq = Hitch.lap2("mission.sortie", _hq)
	if rs != null:
		var rs_t0 := Time.get_ticks_usec()
		rs.tick(dt)
		m._prof("resupply", rs_t0)  # (--prof: PROF ... resupply n ms)
	_march_tick(dt)
	_hq = Hitch.lap2("mission.march", _hq)
	_wp_to_tick(dt)
	_hq = Hitch.lap2("mission.wp_to", _hq)
	_line_posts_tick(dt)
	_hq = Hitch.lap2("mission.line_posts", _hq)
	_move_lead(dt)
	_hq = Hitch.lap2("mission.move_lead", _hq)
	_herd_audit(dt)
	_hq = Hitch.lap2("mission.herd_audit", _hq)
	_route_audits(dt)
	_hq = Hitch.lap2("mission.route_audits", _hq)
	if hud != null and hud.flight_plan != null:
		hud.flight_plan.hold_ring = _lead_mode == "plan" and route != null and route.orbiting  # (the plan's one ring: a hold's orbit)
	if _path_log:
		_lpos_t -= dt
		if _lpos_t <= 0.0:
			_lpos_t = 0.5
			LogBatch.out("LEADPOS %.1f %.0f %.0f %.0f %s" % [m.mission_t, lead.pos.x, lead.pos.z, Vector2(lead.vel.x, lead.vel.z).length(), beat.get("id", "")])
	_move_rescue(dt)
	_hq = Hitch.lap2("mission.rescue", _hq)
	var t0 := Time.get_ticks_usec()
	_advance_groups(dt)
	_last_tick(dt)
	_hq = Hitch.lap2("mission.advance", _hq)
	var t1 := Time.get_ticks_usec()
	_watch(dt)
	_hq = Hitch.lap2("mission.watch", _hq)
	var t2 := Time.get_ticks_usec()
	_gallop_check(dt)
	_blind_tick(dt)
	_blow_tick(dt)
	_mop_tick(dt)
	_keep_clear_tick()
	if death_cam != null:
		death_cam.tick()
	_laser_kill_tick()
	_shred_tick(dt)
	_rescue(dt)
	if _prof_on:
		_pf[0] += t1 - t0
		_pf[1] += t2 - t1
		_pf[2] += 1
		if _pf[2] >= 300:
			LogBatch.out("PROF story: advance %.3f ms  watch %.3f ms  (per tick; %d formations rolling)" % [_pf[0] / 1000.0 / _pf[2], _pf[1] / 1000.0 / _pf[2], _advancing.size()])
			_pf = [0, 0, 0]
	_drift_bark(dt)
	_follow(dt)
	_hq = Hitch.lap2("mission.follow", _hq)
	Tutorial.banner(self)  # (hud.key_banner from the beat's "keys"; "keys_hide": it fades)
	_rush_tick(dt)
	_count_barks(dt)
	_guard_pod(dt)
	_laser_hold_check()
	_zoom_check()
	if _fieldlog:
		_field_log(dt)
	if _auditlog and fmod(m.mission_t, 3.0) < dt:
		_audit_log()
	if _pressurelog and fmod(m.mission_t, 5.0) < dt:
		_pressure_log()
	if _headlog and fmod(m.mission_t, 1.0) < dt:
		# (tests, --headlog: each of the flight's heading against where it's going: nobody slides
		# sideways a kilometre facing one way)
		var hs := "HEADLOG %.0f %s" % [m.mission_t, beat.get("id", "")]
		for cs in flight:
			var w: Wingman = flight[cs]
			if w.alive:
				var hv := Vector2(w.vel.x, w.vel.z)
				hs += "  %s %.0f m/s yaw %.0f travel %s post %s" % [cs, hv.length(), rad_to_deg(w.yaw), ("%.0f" % rad_to_deg(atan2(-hv.x, -hv.y))) if hv.length() > 3.0 else "-",
					("%.0f m" % _flat(w.pos, w.story_post)) if w.story_post != Vector3.INF else "-"]
		print(hs)
	if _log and fmod(m.mission_t, 5.0) < dt and _advancing.size() + swarm._active.size() > 0:
		# Tuning the pace: are the BETA reaching the wing, or dying out in the open?
		var near_n := 0
		for wm in flight.values():
			if wm.alive:
				near_n += Scan.near(swarm, wm.pos, 40.0).size()
		LogBatch.out("STORY %.1f closing: %d BETA within 40 m of you, %d of the flight; %d hunting (pace x%.2f)" % [m.mission_t, Scan.near(swarm, p.pos, 40.0).size(), near_n, swarm._active.size(), swarm.speed_k])
	if timer > 0.0:
		timer -= dt
		var left := ceili(timer)
		for k in _timer_calls:
			if left <= int(k) and not _timer_said.has(k):
				_timer_said[k] = true
				_say(String(_timer_calls[k]), true)
		hud.objective_note = "TIME  %d:%02d" % [maxi(left, 0) / 60, maxi(left, 0) % 60] + (ss.relief.note() if ss != null and ss.relief != null else "")  # (a timed hold's relief ETA beside it)
	if op_mark.has("objective"):
		pass  # (a mission maker's own words are up, with their mark: the count waits)
	elif beat.get("tally") is Array and beat.has("objective"):
		# THE COUNT ON SCREEN (the Developer 2026-11-28: "it needs a kill coutn so we know how close we are"): a beat's "tally":
		# [made before it, of]: its objective with the count so far (_kills_now).
		var tl: Array = beat["tally"]
		var step: int = int((beat.get("until", {}) as Dictionary).get("kills", int(tl[1]) - int(tl[0])))
		hud.objective = "%s: %s / %s" % [String(beat["objective"]), Hud._thou(int(tl[0]) + clampi(_kills_now() - _beat_kills0, 0, step)), Hud._thou(int(tl[1]))]
	elif bool(beat.get("tally_cleared", false)) and beat.has("objective") and (beat.get("until", {}) as Dictionary).has("cleared"):
		# THE SAME for a beat that ends on its groups thinned ("until": {"cleared": [groups, fraction left]}): how many of them
		# are down, of how many it takes (the Developer 2026-12-14, the drift mouth: "clearer objectives")
		var cl: Array = beat["until"]["cleared"]
		var all := _group_size(cl[0])
		var need := ceili(all * (1.0 - float(cl[1])))
		hud.objective = "%s: %s / %s" % [String(beat["objective"]), Hud._thou(clampi(roundi(all * (1.0 - _alive_fraction(cl[0]))), 0, need)), Hud._thou(need)]
	var hd0 := Hitch.ts()  # (--cpuprof: mission.hud's own _hud() apart from the checks before it)
	_hud()
	Hitch.lap_s("mission.hud.draw", hd0)
	_hq = Hitch.lap2("mission.hud", _hq)
	if _senselog and fmod(m.mission_t, 5.0) < dt:
		_sense_log()
	_test_hooks()
	if _end_t > 0.0:
		_end_t -= dt
		if _end_t <= 0.0 and m._results_t < 0.0 and hud.results.is_empty():
			_debrief_now()
			if _log:
				LogBatch.out("STORY %.1f debrief (ending %s)" % [m.mission_t, ending])
	if hud.results.size() > 0 and m.quit_at <= 0.0 and m.auto_name != "" and not m.free_cam.spectating:
		m.quit_at = m.mission_t + 6.0  # (a test pilot who's down never reaches the autopilot's own check)
	var nxt := _next() if ss == null or ss.authority() else ""
	if nxt != "":
		var _hz := Hitch.t()
		_enter(nxt)
		Hitch.lap("story.enter", _hz)


## A cue's time: seconds into the beat, or "+s": s seconds after the story's queued lines have
## all been said (the radio quiet), so a cue can follow the conversation before it; also
## "dead:<cs>+s", "landed+s", "after:<line>+s", "when:<cond>+s" (below).
func _cue_due(at, dt: float) -> bool:
	if not (at is String):
		return beat_t >= float(at)
	var s := String(at)
	if s.begins_with("dead:"):
		# "dead:<cs>+s": s seconds after that pilot is gone.
		var q := s.substr(5).split("+")
		var wm = flight.get(q[0])
		if wm == null or wm.alive:
			return false
		if not _dead_seen.has(q[0]):
			_dead_seen[q[0]] = beat_t
		return beat_t - float(_dead_seen[q[0]]) >= (float(q[1]) if q.size() > 1 else 0.0)
	if s.begins_with("landed"):
		# "landed+s": s seconds after the whole flight is down: every living member on the ground
		# at their post, the pilot too (FIREFLIES' farm: nobody talks it over till they've all
		# landed). A pilot who dawdles up there gets the beat's "land_wait" calls; after its "max"
		# s (from when the rest are down) it goes on without them.
		if _landed_t < 0.0:
			# (land_wait "cap": s into the beat, on regardless: a wingman who can't get to its post)
			if not _all_landed(dt):
				if beat_t < float(beat.get("land_wait", {}).get("cap", INF)):
					return false
				LogBatch.out("STORY %.1f not everyone's down on their post, %.0f s into %s: on at the cap" % [m.mission_t, beat_t, beat.get("id", "")])
			_landed_t = beat_t
		var head := s.get_slice("+", 0)
		var after := float(s.get_slice("+", 1)) if s.contains("+") else 0.0
		if head.contains("&"):
			# "landed&<cond>+s": down, and then a "when:" condition too (Prologue.when: "beta:inc1:650", the
			# BETA really that close: FIREFLIES' weapons free, the Developer 2026-10-21 report #2); given up
			# LANDED_COND_MAX s after the landing.
			var cond := head.substr(head.find("&") + 1)
			if not _when_reg.has(_cue_i):
				_when_reg[_cue_i] = [beat_t, -1.0]
			var reg: Array = _when_reg[_cue_i]
			if float(reg[1]) < 0.0:
				if Prologue.when(self, cond):
					reg[1] = beat_t
					var bn := beta_nearest(pt(cond.get_slice(":", 1))) if cond.begins_with("beta:") or cond.begins_with("seen:") else [INF]
					LogBatch.out("STORY %.1f landed and %s: %.1f s after the landing (nearest BETA %.0f m)" % [m.mission_t, cond, beat_t - _landed_t, float(bn[0])])
				elif beat_t - _landed_t > LANDED_COND_MAX:
					reg[1] = beat_t
					LogBatch.out("STORY %.1f landed, waited %.0f s for %s: on without it" % [m.mission_t, LANDED_COND_MAX, cond])
				else:
					return false
			if beat_t - float(reg[1]) >= after:
				_when_reg.erase(_cue_i)
				return true
			return false
		return beat_t - _landed_t >= after
	if s.begins_with("mopped"):
		# "mopped+s": s seconds after this beat's mop-up ("mop_up") has the last of them (none under
		# way and none finished: at once).
		if not _mop.is_empty():
			return false
		var ok := _mop_end < 0.0 or beat_t - _mop_end >= (float(s.get_slice("+", 1)) if s.contains("+") else 0.0)
		if ok and _log and not _mop_groups.is_empty():
			LogBatch.out("STORY %.1f mopped: on with %s; BETA of %s alive now: %d" % [m.mission_t, str(beat.get("cues", [])[_cue_i].slice(1)), str(_mop_groups), _mop_left(_mop_groups).size()])
		return ok
	if s.begins_with("after:"):
		# "after:<line>+s": s seconds after that line actually went out (on the pane or over the
		# top) in this beat (a line that never goes out: on 30 s after this cue came up).
		var q := s.substr(6).split("+")
		if not _after_reg.has(_cue_i):
			_after_reg[_cue_i] = [radio.t, beat_t]
		var reg: Array = _after_reg[_cue_i]
		var t0: float = radio.started.get(q[0], -INF)  # (never said: -INF, whatever the beat began at)
		if t0 >= _beat_radio_t and radio.t - t0 >= (float(q[1]) if q.size() > 1 else 0.0):
			_after_reg.erase(_cue_i)
			return true
		# (never said and its speaker's dead: it never will be; on now, not 30 s of dead air: FIREFLIES' Iwasaki
		# taken by the laser reprieve before her "I'm going up!", 2026-10-20 audit)
		var spk := radio._speaker_of(q[0])
		if t0 < _beat_radio_t and flight.has(spk) and not flight[spk].alive:
			LogBatch.out("STORY %.1f cue on: %s never went out (%s is dead)" % [m.mission_t, q[0], spk])
			_after_reg.erase(_cue_i)
			return true
		if beat_t - float(reg[1]) > 30.0:
			LogBatch.out("STORY %.1f cue waited 30 s for %s to go out: on without it" % [m.mission_t, q[0]])
			_after_reg.erase(_cue_i)
			return true
		return false
	if s.begins_with("when:"):
		# "when:<cond>+s": s seconds after the condition first held (Prologue.when: the player's state,
		# "noe", "jump", "near:<place>:<m>", or a drill of the flight's, "S7.thud"): a line about
		# something waits for it to be happening. A player condition waits as long as it takes (a
		# drill moved on without it drops the rest of the beat's cues); one on the flight alone goes
		# on 25 s after the cue came up whatever.
		var q := s.substr(5).split("+")
		if not _when_reg.has(_cue_i):
			_when_reg[_cue_i] = [beat_t, -1.0]
		var reg: Array = _when_reg[_cue_i]
		if float(reg[1]) < 0.0:
			if Prologue.when(self, q[0]):
				reg[1] = beat_t
			elif Prologue.when_flight_only(q[0]) and beat_t - float(reg[0]) > 25.0:
				LogBatch.out("STORY %.1f cue waited 25 s for %s: on without it" % [m.mission_t, q[0]])
				reg[1] = beat_t - 99.0
			else:
				return false
		if beat_t - float(reg[1]) >= (float(q[1]) if q.size() > 1 else 0.0):
			_when_reg.erase(_cue_i)
			return true
		return false
	if not _queue.is_empty() or radio._top_tier() >= 2:
		_wait_t = -1.0  # (the story's lines, and anything that outranks them; combat barks don't hold it up)
		return false
	if _wait_t < 0.0:
		_wait_t = float(String(at).substr(1))
	_wait_t -= dt
	if _wait_t <= 0.0:
		_wait_t = -1.0
		return true
	return false


## The beat's exit: the first of its conditions that holds names the next beat.
func _next() -> String:
	var u: Dictionary = beat.get("until", {})
	var to := String(beat.get("next", ""))
	if u.is_empty() or to == "":
		return ""
	if ss != null:
		var og: String = ss.objective_gone()  # (the objective's Laser-class dead before the kill: straight on past it)
		if og != "":
			return og
	if p.alive and p.downed and u.has("downed"):
		return String(u["downed"])
	if u.has("gone"):
		# ["group", fraction left, beat]: the threat a beat is about has gone already (bombed, the line's own
		# guns): that beat instead (LASERJAGD's HELP THE LINE: CP doesn't send you to a wave that isn't there,
		# and belays it when it's gone on the way; the Developer 2026-10-23 #3)
		var gq: Array = u["gone"]
		if _alive_fraction(gq[0]) <= float(gq[1]):
			if _log:
				LogBatch.out("STORY %.1f %s: %s down to %.0f%%, gone: -> %s" % [m.mission_t, beat.get("id", "?"), str(gq[0]), _alive_fraction(gq[0]) * 100.0, gq[2]])
			return String(gq[2])
	if u.has("t") and beat_t >= float(u["t"]) and not (ss != null and ss.breach_waits()):
		_exit_why = "t"
		return to
	if u.has("min_t") and beat_t < float(u["min_t"]):
		return ""  # (nothing moves it on before this: DEEP STRIKE's lull, 10 s long when the wing that talks through it was dead)
	for cs in u.get("requires_dead", []):
		# (nothing else moves the beat on while that pilot's scripted end hasn't come: the run doesn't
		# land at the farmhouse with Fujimura still flying; "t" above stays the safety net)
		if flight.has(String(cs)) and flight[String(cs)].alive:
			return ""
	# "all_cues": true, or how many of the beat's cues must have fired before it can move on
	# (a death's reactions aren't left behind)
	var ac = u.get("all_cues", false)
	if (ac is bool and ac and _cue_i < (beat.get("cues", []) as Array).size()) or ((ac is float or ac is int) and _cue_i < int(ac)):
		return ""
	if u.has("cues") and _quiet_t >= float(u["cues"]):
		return to  # every cue fired, every line said, and then this long
	if u.has("airborne") and p.phase == "mech" and (p.noe or p.agl > 8.0):
		return to
	if u.has("on_deck") and recovery != null and recovery.on_deck():
		return to  # (THE DECK LANDING: down in the hangar, or skipped)
	if u.has("arrive") and _op_led() and _op_there(float(u["arrive"])):
		return to  # (at a maker's mark isn't at the mission's own place)
	if u.has("arrive") and not _op_led() and not _cover and _via.is_empty() and Vector2(lead.pos.x - _lead_to.x, lead.pos.z - _lead_to.z).length() < float(u["arrive"]):
		return to
	if u.has("arrive") and not _cover and _via.is_empty() and _lead_mode == "route" and _overshoot():
		return to
	if u.has("near") and _flat(p.pos, _waypoint()) < float(u["near"]):
		return to
	if u.has("posted") and beat_t >= float(u.get("posted_after", 0.0)) and _posted(float(u["posted"])):
		return to
	if u.has("after_dead"):
		# ["cs", s]: s seconds after that pilot is gone.
		var ad: Array = u["after_dead"]
		var who = flight.get(String(ad[0]))
		if who != null and not who.alive:
			if not _dead_seen.has(String(ad[0])):
				_dead_seen[String(ad[0])] = beat_t
			if beat_t - float(_dead_seen[String(ad[0])]) >= float(ad[1]):
				return to
	if u.has("kills") and _kills_now() - _beat_kills0 >= int(u["kills"]):
		_exit_why = "kills"
		return to  # (n BETA killed by anyone since the beat began: the fight moves on, never held up by one hidden Tank-class)
	if u.has("cleared"):
		var c: Array = u["cleared"]  # [group or [groups], fraction left]
		if _alive_fraction(c[0]) <= float(c[1]):
			return to
	if u.has("timer") and timer <= 0.0 and timer > -1.0e8:
		timer = -1.0e9
		return to
	if u.has("lasers_dead") and lasers.nest_state(int(groups.get(String(u["lasers_dead"]), -1)))[0] == 0:
		return to  # (every Laser-class of the group dead: a story's own hunt, THE ALARM)
	if rs != null:
		var ru := rs.until(u, to)  # (resupply: convoy_open, convoy_done, convoy_lost, drop_landed, drop_secured)
		if ru != "":
			return ru
	if ss != null:
		var su := ss.until(u, to)  # (a modular sortie's: found, window, lasers_dead, bombs_done, supply, recalled)
		if su != "":
			return su
	var fu := StoryFront.until(self, u, to)  # (near_line)
	return fu if fu != "" else Tutorial.until(self, u, to)  # (hover, haf, low, landed)


func _cue(c: Array) -> void:
	var what := String(c[1])
	if what == "flightplan":
		# [t, "flightplan", "off" | "on" | "auto"]: the flight plan for the rest of this beat (every machine).
		var v := String(c[2]) if c.size() > 2 else "auto"
		_plan_cue = null if v == "auto" else v == "on"
		_plan_update("cue " + v)
		return
	if ss != null and not ss.cue_here(what):
		return  # (a co-op client: the host's world does that; only the radio and the HUD here)
	if JoinRun.host_live != null:
		JoinRun.host_live.cued(c)  # (for a pilot who joins later)
	if ss != null and what in ["say", "urgent"] and ss.cp_doubled(String(c[2])):
		return  # (an abort beat's CP line seconds after CP granted the withdrawal herself: StorySortie.cp_doubled)
	if _log and what != "say":
		LogBatch.out("STORY %.1f cue %s" % [m.mission_t, str(c.slice(1))])
	match what:
		"say":
			_queue_line(String(c[2]), float(c[3]) if c.size() > 3 else 0.0, false, float(c[4]) if c.size() > 4 else -1.0)
		"urgent":
			_say(String(c[2]), true)
		"say_exit":
			# [t, "say_exit", {"kills": line, "t": line, "": line}]: the line that fits how the beat before ended (the
			# Developer 2026-11-05: "make sure lines are appropriate e.g. 'beach has been thinned out' at 1000 kills or
			# 'sending units in to secure beach' at 4 minutes"); "" when it ended some other way (a --beat jump)
			var ex: Dictionary = c[2]
			var ln := String(ex.get(_exit_why, ex.get("", "")))
			if ln != "":
				_queue_line(ln, 0.0, false)
		"urgent_heard":
			# [t, "urgent_heard", line, after]: a reply that only goes out if the line it answers did (the Developer's playtest
			# 2026-11-28 #16, THE SEAWALL: the general's "I am aware of that." with 02's protest never on the air - a generated
			# wingmate with no take of it, dead, or the player in that slot - "aware of what, not sure who hes talking to").
			if radio.started.has(String(c[3])):
				_say(String(c[2]), true)
			elif _log:
				LogBatch.out("STORY %.1f %s held: %s never went out" % [m.mission_t, String(c[2]), String(c[3])])
		"urgent_once", "say_once":
			# A line only if it hasn't gone out already this mission (a beat that can come after the moment it tells:
			# FIREFLIES' down_b, Four down after Morishita or Kurosawa is already gone).
			if not radio.started.has(String(c[2])):
				if what == "urgent_once":
					_say(String(c[2]), true)
				else:
					_queue_line(String(c[2]), 0.0, false)
		"over":
			# Panic: on the air NOW, stepping on whoever's talking (they're still heard).
			radio.step_on(String(c[2]))
		"cut":
			# A transmission dies mid-word: the carrier drops, a burst of static, nothing else.
			radio.cut(String(c[2]))
			m.audio.static_burst()
			if c.size() > 3 and String(c[3]) == "gone":
				radio.gone[String(c[2])] = true  # ([t, "cut", speaker, "gone"]: dead: nothing more from them, queued or not)
		"music":
			# [t, "music", path, from s, loop from s, loop to s, dB]: the story's own track (preloaded
			# at setup), started at `from` so its hit lands on the moment; the main section loops.
			# (no hard cuts, the Developer 2026-11-04: "music keeps sharply being cut off at mission stage updates": the same
			# track already playing carries on; another one playing fades out over MUSIC_XFADE s first: _music_start then)
			_music_after = []  # (a track waiting its turn gives way to one the story asks for now)
			if m.music.playing and m.music.stream == _tracks.get(String(c[2])):
				_music_loop = [float(c[4]), float(c[5])] if float(c[5]) > float(c[4]) else []
			elif m.music.playing and m.music_trim > -30.0:
				_music_next = c
				_music_xfade = MUSIC_XFADE
				_music_fade = 0.0
				_trim_rate = 0.0
			else:
				_music_start(c)
		"alarm":
			# [t, "alarm", path, dB, full s, dB after(, length s)]: a warning sounding in the cockpit (_alarm_start)
			_alarm_start(c)
		"music_after":
			# [t, "music_after", path, from s, loop from s, loop to s, dB(, fade in s)]: this track once the story's track now
			# playing has played right to its end (its loop is dropped), no fade between them. Nothing of the story's playing
			# (a debug start, say): a plain "music" cue. (The Developer 2026-11-08: "let burn the horizon play in full".)
			if m.music.playing and _tracks.values().has(m.music.stream):
				_music_after = c
				_music_loop = []
			else:
				var mc: Array = c.duplicate()
				mc[1] = "music"
				_cue(mc)
		"music_out":
			_music_after = []
			# [t, "music_out", s(, false)]: fade the story's track out over s seconds; the mission's
			# own music comes back up under what follows (false: silence, the story's next is coming).
			_music_fade = float(c[2])
			_music_restore = not (c.size() > 3 and not bool(c[3]))
		"music_cut":
			# [t, "music_cut"]: the story's track stops dead (a beat of near-silence).
			_music_after = []
			m.music.stop()
			_music_loop = []
			_music_fade = 0.0
			_trim_rate = 0.0
		"music_swell":
			# [t, "music_swell", dB, s]: the story's track rises (or settles back) dB over its level, over s.
			_trim_to = _music_base + float(c[2])
			if sortie:
				_trim_to = minf(_trim_to, SORTIE_MUSIC_MAX)
			_trim_rate = absf(_trim_to - m.music_trim) / maxf(float(c[3]), 0.1)
		"perimeter":
			# [t, "perimeter", place, {cs | "ME": [bearing deg (0 N, 90 E), r m]}]: posts in a
			# ring round the place, each facing out (the player's is the waypoint "post").
			var at := pt(c[2])
			for k in c[3]:
				var q: Array = c[3][k]
				var bq := deg_to_rad(float(q[0]))
				var post := at + Vector3(sin(bq), 0, -cos(bq)) * float(q[1])
				post.y = Terrain.height(post.x, post.z)
				if String(k) == "ME":
					points["post"] = post
				elif flight.has(String(k)):
					flight[String(k)].story_post = post
					flight[String(k)].story_face = -bq
		"posts_off":
			for wm in flight.values():
				wm.story_post = Vector3.INF
		"hold_fire":
			# [t, "hold_fire", on]: the flight holds its fire for the order (it tracks, it doesn't
			# shoot); the player's objective key says HOLD FIRE / OPEN FIRE.
			# (, "quiet": the wing's own order, nothing on the player's HUD: the pull-out, guns cold)
			_hold_fire = bool(c[2])
			# (ORDER PACE: each of the flight takes it up once it's been said, the lead first: Wingman.order)
			_fire_tk = OrderPace.merge(_fire_tk, "HOLD FIRE" if _hold_fire else "OPEN FIRE")
			var hf := _hold_fire
			var cf: bool = _hold_fire and c.size() > 3 and String(c[3]) == "quiet"
			for wm in flight.values():
				var w2: Wingman = wm
				w2.order(_fire_tk, func() -> void:
					w2.hold_fire = hf
					w2.cease_fire = cf)
			if not (c.size() > 3 and String(c[3]) == "quiet"):
				hud.objective_key = "HOLD FIRE" if _hold_fire else "OPEN FIRE"
		"weapons":
			# [t, "weapons", "hold" | "free"(, "quiet")]: the flight's standing order (WeaponsOrder):
			# HOLD, the AI flight tracks but fires only in self-defence; the lead calls it on the radio
			# ("Hotaru, weapons free!") unless "quiet" (a line of the beat's own says it). The player
			# is never held. Separate from hold_fire (this story's own "hold your fire for my order",
			# with its HUD objective key and the pull-out's guns-cold "quiet"): a wingman fires only
			# when both allow it, so the two never fight; hold_fire stays as it was.
			WeaponsOrder.apply(String(c[2]), not (c.size() > 3 and String(c[3]) == "quiet"))
		"safeties":
			# [t, "safeties", "safe" | "armed"(, "quiet")]: the player's own weapon groups (1 / 2).
			# SAFE: both on safe (no lock: the pilot can still arm them by hand). ARMED: released on
			# the lead's order (FIREFLIES' first fight, as she calls weapons free): the switches go
			# over in the cockpit, the latches, a jolt, the toast and the system voice (sys_armed)
			# unless "quiet" (or nothing changed).
			var on_safe := String(c[2]) == "safe"
			var wp: Weapons = m.weapons
			var flip: bool = wp.safe["arms"] != on_safe or wp.safe["pintles"] != on_safe
			wp.safe["arms"] = on_safe
			wp.safe["pintles"] = on_safe
			if flip and not (c.size() > 3 and String(c[3]) == "quiet"):
				if wp.sfx:
					wp.sfx.play("latch", -10.0, 0.05, 0.0, 1.6)
				if wp.cockpit:
					wp.cockpit.jolt(0.08)
				hud.toast("SAFETIES ON  安全装置" if on_safe else "SAFETIES OFF - ARMED  安全装置解除", 2.5)
				if m.sys_voice and not on_safe:
					m.sys_voice.say("sys_armed")
			if _log:
				LogBatch.out("STORY %.1f safeties %s (the player's arms + pintles)" % [m.mission_t, "SAFE" if on_safe else "ARMED"])
		"form_lock":
			# [t, "form_lock", [x, y, z], s]: the player's TSF locked in formation on the commander (Formation.force:
			# her heading frame, x right, z behind, y up) for s seconds, whatever the keys: a scene they must see
			# from there (the Developer 2026-10-18: behind the LT as she's lasered). Lets go as she goes.
			if m.formation != null:
				if slave:
					_slave_off(data.get("follow", {}).get("slave", {}), "formation lock")
				var o: Array = c[2]
				m.formation.force(Vector3(float(o[0]), float(o[1]), float(o[2])), float(c[3]))
				if _log:
					LogBatch.out("STORY %.1f form_lock: the player locked on the commander at %s for %.0f s" % [m.mission_t, str(o), float(c[3])])
		"fire_order":
			# [t, "fire_order", place, r1, line1, r2, line2]: the first BETA within r1 of the place:
			# line1 ("wait..."); within r2 (and line1 out): line2, and the fire is open as it goes out.
			_fire_watch = {"at": pt(c[2]), "r1": float(c[3]), "l1": String(c[4]), "r2": float(c[5]), "l2": String(c[6]), "stage": 0, "reg": radio.t}
		"callouts":
			# [t, "callouts", place, r, {"N"|"E"|"S"|"W": [line, ...]}] or [t, "callouts", "off"]:
			# every formation rolling in on the place is called (once a roll) as its nearest comes
			# within r, by the side it's actually coming from; the first of the side's lines whose
			# speaker is alive (taking turns), at most one call every 4 s, a side not twice in 14 s.
			if c[2] is String and String(c[2]) == "off":
				_callouts = {}
			else:
				_callouts = {"at": pt(c[2]), "r": float(c[3]), "lines": c[4]}
		"spot":
			# [t, "spot", place, kind, r, line]: said once, when the first of that kind is within r.
			_spots.append([pt(c[2]), String(c[3]), float(c[4]), String(c[5])])
		"berserk":
			# [t, "berserk", cs, m(, {skill})]: the pilot snaps: out of the perimeter at a run, m
			# metres out ahead of the player (where they'll see it), everything it has firing.
			if flight.has(String(c[2])) and flight[String(c[2])].alive:
				var wm: Wingman = flight[String(c[2])]
				var fwd := Basis(Vector3.UP, p.yaw) * Vector3(0, 0, -1)
				var to := p.pos + fwd * float(c[3])
				wm.berserk = true
				wm.hold_fire = false
				wm.story_post = Vector3(to.x, Terrain.height(to.x, to.z), to.z)
				wm.story_face = p.yaw
				if c.size() > 4:
					for f in data["flight"]:
						if String(f["cs"]) == String(c[2]):
							var s := _skill(f).duplicate()
							s.merge(c[4], true)
							wm.set_skill(s)
		"lasers_down":
			# [t, "lasers_down", s]: every Laser-class there is dies (the rescue's laser hunt, off in
			# the distance): one after another over s seconds, nearest first, each going up.
			var ls: Array = []
			for cr in swarm.lasers:
				if Swarm.balive(cr) and not swarm.blobs[Swarm.bblob(cr)].get("asleep", false):
					ls.append(cr)
			ls.sort_custom(func(x, y): return _flat(_cpos(x), p.pos) < _flat(_cpos(y), p.pos))
			var lag := float(c[3]) if c.size() > 3 else 0.0  # (, delay s: the first one goes up this long after the cue)
			for i in ls.size():
				_laser_kills.append([beat_t + lag + float(c[2]) * i / maxf(ls.size() - 1, 1.0), ls[i]])
		"shred":
			# [t, "shred", r, s]: the rescuers tear into the tide round the player for s seconds
			# (once they're over them): everything within r, the nearest stream's mass too.
			_shred = {"r": float(c[2]), "t": float(c[3]), "cd": 0.0}
		"rescue_hold":
			_rescue_hold = true
		"skill":
			# [t, "skill", {overrides}]: on top of each pilot's own skill (running for their lives:
			# flat out and decided); [t, "skill", {}] = their own again. A 4th [cs, ...]: only those.
			var only: Array = c[3] if c.size() > 3 and c[3] is Array else []
			for f in data["flight"]:
				if flight.has(String(f["cs"])) and (only.is_empty() or only.has(String(f["cs"]))):
					var s := _skill(f).duplicate()
					s.merge(c[2], true)
					flight[String(f["cs"])].set_skill(s)
		"slots":
			# [t, "slots", {cs: [x, y, z]}]: formation spots on the lead (x right, z behind).
			for cs in c[2]:
				if flight.has(String(cs)):
					var o: Array = c[2][cs]
					flight[String(cs)].slot_offset = Vector3(float(o[0]), float(o[1]), float(o[2]))
		"jam":
			# [t, "jam", cs]: both rifles run dry at once: it stops firing until the mags are changed.
			if flight.has(String(c[2])):
				flight[String(c[2])].ammo["rifle"] = [0, 0]
		"hit":
			# [t, "hit", cs, part, amount]: a round where it shouldn't be (a scripted wingman never
			# goes below its floor): the machine jolts.
			if flight.has(String(c[2])):
				var wm: Wingman = flight[String(c[2])]
				wm.take_damage(String(c[3]), float(c[4]), "rifle")
				wm.vel += Basis(Vector3.UP, wm.yaw) * Vector3(randf_range(-6.0, 6.0), 0, 5.0)
				Game.sfx.play("crest_clang", -4.0, 0.05, wm.pos.distance_to(p.pos))  # (rounds off armour)
		"struggle":
			# [t, "struggle", cs, s(, k)]: fighting the controls at NOE: rolling, bobbing, sliding
			# wide (k: how badly, 1 = a struggle, 2 = barely holding it in the air).
			if flight.has(String(c[2])):
				flight[String(c[2])].struggle = float(c[3])
				flight[String(c[2])].struggle_k = float(c[4]) if c.size() > 4 else 1.0
		"ring":
			# [t, "ring", radius]: all-round defence. The rookies take spots on a circle round the
			# lead (who, in "ring" mode, keeps to the player), facing out; One roves inside.
			# 0: back to their usual flanks.
			var r := float(c[2])
			var rooks: Array = []
			for f in data["flight"]:
				if flight.has(String(f["cs"])) and String(f["cs"]) != String(data["flight"][0]["cs"]):
					rooks.append(flight[String(f["cs"])])
			for i in rooks.size():
				var wm: Wingman = rooks[i]
				if not _flanks.has(wm):
					_flanks[wm] = wm.flank
				if r <= 0.0:
					wm.flank = _flanks[wm]
				else:
					var a := TAU * i / rooks.size() + 0.4
					wm.flank = Vector3(sin(a), 0, cos(a)) * r
		"stream":
			# [t, "stream", group or [groups], to, every s, speed, from m(, [bearings])]: an endless
			# tide. Every few seconds the next formation of the groups rolls in on `to` from its own
			# side: a reserve woken, or a spent one (the wing long gone from it, every corpse out of
			# sight) recycled whole: the count never grows. A formation lying far off (another
			# fight's) comes from the next of the bearings (deg, 0 N, 90 E) instead. ["stream", "off"] stops it.
			# An optional last {"low": n, "r": m, "gap": s}: no lulls either: whenever fewer than n
			# BETA (hunting, or in a formation's mass, rolling in included) are within m of `to`,
			# the next one goes at once (at most one per gap s), whatever the clock says.
			if c[2] is String and String(c[2]) == "off":
				_stream = {}
				for bi in _advancing.keys():  # (and nothing goes on chasing the flight)
					if _advancing[bi].size() > 2 and _advancing[bi][2]:
						_advancing.erase(bi)
			else:
				var opt: Dictionary = c[c.size() - 1] if c.size() > 7 and c[c.size() - 1] is Dictionary else {}
				var sdyn := c[3] is String and String(c[3]) == "flight"  # (rolling on the flight, wherever it is)
				_stream = {"groups": c[2] if c[2] is Array else [c[2]], "to": _flight_pos() if sdyn else pt(c[3]), "dyn": sdyn, "every": float(c[4]), "speed": float(c[5]), "dist": float(c[6]), "t": 0.0, "i": 0,
					"bearings": c[7] if c.size() > 7 and c[7] is Array else [], "bi": 0,
					"low": int(opt.get("low", 0)), "r": float(opt.get("r", 600.0)), "gap": float(opt.get("gap", 3.0)), "since": 0.0, "look": 0.0}
				_stream_dir.clear()  # (sides are this tide's: from its own `to`)
		"interrupt":
			# [t, "interrupt", on-air id, s, id]: once that line has been on the air s seconds,
			# `id` cuts it off mid-sentence (if it's already been and gone, `id` just follows).
			_interrupts.append([String(c[2]), float(c[3]), String(c[4]), c.size() > 5 and String(c[5]) == "over", 0, radio.t])
		"story_radio":
			# [t, "story_radio", on]: from here only the story's own lines (the climax isn't
			# held up behind the stock barks; the beat after sets its own again).
			radio.story_only = bool(c[2])
		"chaos":
			radio.chaos_until = radio.t + float(c[2])  # barks pile onto each other till then
		"wake":
			# (a sleeping wave woken in a human's sight close up is put further out first: Swarm.clear_spot, no pop-in)
			for wb in swarm.nest_blobs(int(groups[String(c[2])])):
				if wb.get("asleep", false) and not (wb["node"] as Node3D).visible:
					var wp: Vector3 = swarm.clear_spot(wb, wb["pos"], Vector3.ZERO)
					if wp != wb["pos"]:
						swarm.move_formation(wb, wp)
			swarm.wake_nest(int(groups[String(c[2])]))
		"advance":
			# Formations of a group roll toward a point at a speed (their mass carries them in; the
			# individuals break off and hunt once a pilot is within reach).
			# [t, "advance", group, to, speed(, from m(, stop m))]: to "flight" = wherever the flight
			# is now (followed as it moves: the threat comes to them, not to a waypoint); from m > 0
			# puts the formation that far out first; stop m: it halts that far short.
			# A last {"abreast": true, "weave": [deg, s(, phase step)]}: a line charge (Story Mission 2's Destroyer
			# wave): each formation rolls straight on, keeping its place across the front (its own
			# point beside `to`, not all of them converging on it), and its heading swings up to deg
			# either side over s (each its own phase): a line that meanders a little as it comes.
			var opt: Dictionary = c[c.size() - 1] if c.size() > 5 and c[c.size() - 1] is Dictionary else {}
			var nums: Array = c.slice(0, c.size() - 1) if not opt.is_empty() else c
			var dyn := c[3] is String and String(c[3]) == "flight"
			var blobs_g: Array = swarm.nest_blobs(int(groups[String(c[2])]))
			var mid := Vector3.ZERO
			for b in blobs_g:
				mid += b["pos"]
			mid /= maxf(blobs_g.size(), 1)
			for b in blobs_g:
				_rolls[swarm.blobs.find(b)] = int(_rolls.get(swarm.blobs.find(b), 0)) + 1
				var tgt := _flight_pos() if dyn else pt(c[3])
				if bool(opt.get("abreast", false)) and not dyn:
					if not b.has("abreast_u"):
						var fwd := Vector3(tgt.x - mid.x, 0, tgt.z - mid.z).normalized()
						b["abreast_side"] = Vector3(-fwd.z, 0, fwd.x)
						b["abreast_u"] = ((b["pos"] as Vector3) - mid).dot(b["abreast_side"])
					tgt += (b["abreast_side"] as Vector3) * float(b["abreast_u"])
				if nums.size() > 5 and float(nums[5]) > 0.0:
					# Rolling in from this far out, from where the formation lies.
					var bp: Vector3 = b["pos"]
					var away := Vector3(bp.x - tgt.x, 0, bp.z - tgt.z).normalized()
					swarm.move_formation(b, swarm.clear_spot(b, tgt + away * float(nums[5]), away))  # (never into a human's sight close up: no pop-in)
				var adv := [tgt, (float(nums[4]) if nums.size() > 4 else 18.0) * swarm.speed_k, dyn, float(nums[6]) if nums.size() > 6 else 0.0]
				if opt.has("weave"):
					var wv: Array = opt["weave"]
					# (a third value: the phase step from one formation to the next across the front, rad;
					# default 2.39: each its own. Small: the whole line sways together, a ripple along it)
					var ab := float(b.get("abreast_u", 0.0)) / 400.0 if b.has("abreast_u") else float(swarm.blobs.find(b))
					adv.append([deg_to_rad(float(wv[0])), maxf(float(wv[1]), 1.0), (ab * float(wv[2])) if wv.size() > 2 else float(swarm.blobs.find(b)) * 2.39])
				_advancing[swarm.blobs.find(b)] = adv
		"park":
			for cs in flight:
				flight[cs].story_park = bool(c[2])
		"alt":
			for cs in (flight.keys() if String(c[2]) == "all" else [String(c[2])]):
				if flight.has(cs):
					flight[cs].story_alt = float(c[3])
		"leader":
			_set_leader(String(c[2]))
		"cover":
			# [t, "cover", cs, other, m]: that pilot drops to the ground beside the other (m out, on
			# its own side), facing them, guns free: shooting what's on them.
			var wc = flight.get(String(c[2]))
			var wt = flight.get(String(c[3]))
			if wc != null and wt != null and wc.alive and wt.alive:
				var off: Vector3 = wc.pos - wt.pos
				off.y = 0.0
				off = off.normalized() if off.length() > 1.0 else Vector3(1, 0, 0)
				var at: Vector3 = wt.pos + off * (float(c[4]) if c.size() > 4 else 16.0)
				wc.story_post = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
				wc.story_face = atan2(off.x, off.z)  # (facing back at them)
				wc.story_alt = -1.0
				wc.hold_fire = false
		"lead_speed":
			# [t, "lead_speed", m/s(, accel)]: the lead eases off (or opens up) on the route it's on.
			_lead_speed = float(c[2])
			_lead_accel = float(c[3]) if c.size() > 3 else _lead_accel
			_lead_ramp = Vector2(lead.vel.x, lead.vel.z).length()
		"drop_queue":
			# [t, "drop_queue"]: the old chatter still waiting is dropped (the scene has moved on): the
			# story's queued lines, and the radio's below the critical tier.
			_queue.clear()
			radio.queue = radio.queue.filter(func(q): return radio.tier(String(q[0])) >= 3)
		"all_up":
			# [t, "all_up"(, cs...)]: the flight's tough pilots that are down or pinned are up now.
			for cs in (c.slice(2) if c.size() > 2 else flight.keys()):
				if flight.has(String(cs)) and flight[String(cs)].alive:
					flight[String(cs)].story_raise()
		"shake":
			# [t, "shake", cs(, "hold")]: the Tank-class on that pilot are knocked off (Swarm.shake_off:
			# flung off, dead); "hold": and any that climb on after, as they do, till the pilot's dead.
			var ws = flight.get(String(c[2]))
			if ws != null and ws.alive:
				var n: int = swarm.shake_off(ws.slot, 99)
				if c.size() > 3 and String(c[3]) == "hold":
					_keep_clear[String(c[2])] = true
				if _log:
					LogBatch.out("STORY %.1f shake: %d Tank-class knocked off %s%s" % [m.mission_t, n, c[2], " (kept clear)" if _keep_clear.has(String(c[2])) else ""])
		"catch":
			# [t, "catch", cs, n]: n Tank-class on that pilot at once (brought from the swarm round it):
			# caught on the ground, pinned under them, until shot off.
			var wc = flight.get(String(c[2]))
			if wc != null and wc.alive and wc.phase == "mech":
				var behind: Vector3 = wc.pos + Basis(Vector3.UP, wc.yaw) * Vector3(0, 0, 10.0)
				swarm.story_bring("tank", behind, wc.pos - behind)
				var got: int = swarm.test_latch(wc, int(c[3]) if c.size() > 3 else 3)
				if _log:
					LogBatch.out("STORY %.1f catch: %d Tank-class on %s" % [m.mission_t, got, c[2]])
		"flank":
			# [t, "flank"(, false)]: the story's "flank_arrows" ({"pts": [[x, z], ...], "col": "red" | "amber" |
			# "#rrggbb", "w": px}) drawn on the minimap and the tactical map (Hud.radar_lines, an arrowhead at the
			# end): FIREFLIES (the Developer 2026-10-20), the BETA's way round the forward line over the mountains,
			# once the army net has said so. false: taken off again.
			var keep: Array = (hud.radar_lines as Array).filter(func(k): return not bool(k.get("flank", false)))
			if not (c.size() > 2 and not bool(c[2])):
				for fa in data.get("flank_arrows", []):
					if not fa is Dictionary:
						continue
					var fp := PackedVector2Array()
					for q in fa.get("pts", []):
						fp.append(Vector2(float(q[0]), float(q[1])))
					if fp.size() < 2:
						continue
					var cs := String(fa.get("col", "red"))
					var col := Color(1.0, 0.25, 0.2, 0.9) if cs == "red" else (Color(1.0, 0.68, 0.2, 0.9) if cs == "amber" else Color.html(cs))
					keep.append({"pts": fp, "col": col, "w": float(fa.get("w", 2.5)), "arrow": true, "flank": true})
			hud.radar_lines = keep
		"lasers_known":
			# [t, "lasers_known"]: CP has said Laser-class on the radio: from now on the ceiling shows
			# (the HUD's CEIL, the ladder, the red sheet, the lock boxes). Before it (a story's
			# "lasers_secret"), the ambush is a surprise: nothing on the HUD says Laser-class.
			# [t, "lasers_known", group]: only that story group's Laser-class are confirmed.
			_laser_known = true
			if c.size() > 2:
				for bi in _group_blobs(String(c[2])):
					lasers.confirm_blob(bi, "reported")
			else:
				lasers.confirm_all = true
		"advisory":
			# [t, "advisory", m(, note)]: a reported (advisory) laser ceiling, m above the ground (0: off).
			_advisory = float(c[2])
			_advisory_note = String(c[3]) if c.size() > 3 else ""
			# (the reported ceiling is this sortie's ops ceiling while it stands: m over the ground
			# for a machine on the deck, NOE posture)
			lasers.ops_ceiling = _advisory + LaserNet.body_top(1.0) if _advisory > 0.0 else _ops_ceiling
			if ceil_holo_ref() != null:
				ceil_holo_ref().advisory = _advisory
		"charge_scale":
			lasers.charge_scale = float(c[2])
		"laser_hold":
			# [t, "laser_hold", line id, fraction, charge scale after]: the player's laser warning
			# holds off until that line has been on the air for `fraction` of its length (the
			# Laser-class pick them out mid-sentence), then the charge runs at the new scale.
			lasers.blind = true
			_laser_hold = [String(c[2]), float(c[3]), float(c[4]) if c.size() > 4 else lasers.charge_scale, radio.t]
		"laser_tell":
			# [t, "laser_tell", s]: the player's laser lock-on warning for s seconds (LaserNet.lock_tell): THE ALARM's moment before the chaff.
			lasers.lock_tell(float(c[2]))
		"chaff":
			# [t, "chaff", cs]: that pilot puts up chaff now, toward the nearest Laser-class (Wingman._fire_chaff: her own bark with it).
			if flight.has(String(c[2])) and Game.chaff != null:
				var fw = flight[String(c[2])]
				fw._fire_chaff(lasers, lasers.nearest_site(fw.pos))
		"laser_salvo":
			# [t, "laser_salvo", n, gap s, cs]: n beams at cs's part of the sky, spread out, each stopped by the chaff in a bloom (LaserNet.refract_fx).
			_laser_salvo(int(c[2]), float(c[3]), String(c[4]))
		"laser_wing":
			# [t, "laser_wing", cs, part]: a beam clips that pilot: the part's gone, the machine flies on.
			_laser_wing(String(c[2]), String(c[3]))
		"zoom_show":
			_zoom_show(c)
		"kill":
			_kill(String(c[2]), String(c[3]), c[4] if c.size() > 4 else "", c.slice(5))
		"gallop_bring":
			# [t, "gallop_bring", cs, group, m, eta s]: the gallop kill's Destroyer-class woken and brought m out
			# beyond cs's post now, charging in across the open so it's seen coming, paced to be ~GALLOP_HOLD m
			# off her in eta s, when her "kill" "gallop" cue is due (_gallop_pre_tick). Only if there's time:
			# not once the beat's gone (Four down: down_b) or she's already going.
			_gallop_bring(String(c[2]), String(c[3]), float(c[4]) if c.size() > 4 else 750.0, float(c[5]) if c.size() > 5 else 18.0)
		"mop_up":
			# [t, "mop_up", [groups], max s]: the flight finishes off what's left of those groups (the
			# Developer, 2026-10-11: "the captain says 'that's the last of them' but there's always a
			# few Tank-class left"): each one in reach goes down to the nearest pilot's burst, quickly;
			# any nobody can reach (wandered off, stuck out in the hills) goes out of sight. Gate the
			# line after it on "mopped+s".
			_mop_groups = c[2] if c[2] is Array else [c[2]]
			_mop = {"groups": c[2] if c[2] is Array else [c[2]], "t": 0.0, "max": float(c[3]) if c.size() > 3 else 6.0, "cd": 0.0, "shot": 0, "gone": 0}
			if _log:
				LogBatch.out("STORY %.1f mop-up: %d BETA of %s left" % [m.mission_t, _mop_left(_mop_groups).size(), str(_mop["groups"])])
		"rush":
			_rush_start(String(c[2]), int(c[3]) if c.size() > 3 else 3, float(c[4]) if c.size() > 4 else 160.0,
				String(c[5]) if c.size() > 5 else "", float(c[6]) if c.size() > 6 else 10.0)
		"leak":
			# [t, "leak", cs(, {from, dry_at, dry_r, min_rate})]: the plume off a holed tank; with the spec it's
			# real (Wingman.fuel_real): its propellant down to "from" %, venting so it runs dry with the lead's
			# route dry_r m short of dry_at, min_t s at the soonest (_leak_tick): coughing under Wingman.SPUTTER_AT, then out for good.
			if flight.has(String(c[2])):
				var lw = flight[String(c[2])]
				lw.leaking = 1.0
				if c.size() > 3 and c[3] is Dictionary:
					lw.fuel_real = true
					lw.propellant = minf(lw.propellant, float(c[3].get("from", 35.0)))
					_leak_sched[String(c[2])] = (c[3] as Dictionary).duplicate()
					hud.roster_prop[int(lw.slot)] = true
					if _log:
						LogBatch.out("STORY %.1f %s's tank holed for real: %.0f%% left, dry %.0f m short of %s" % [m.mission_t, c[2], lw.propellant, float(c[3].get("dry_r", 700.0)), str(c[3].get("dry_at", ""))])
		"reinforce":
			# [t, "reinforce", eta s(, from m)]: launched from the base, or (from) flat out NOE from
			# that far out on the base's side, over the player in eta s.
			_reinforce(float(c[2]) if c.size() > 2 else 45.0, float(c[3]) if c.size() > 3 else 0.0)
		"allow":
			for s in c.slice(2):
				radio.allowed[String(s)] = true
		"objective":
			if op_mark.has("objective"):
				return  # (a mission maker's own words, up with their mark)
			hud.objective = String(c[2])
			hud.objective_key = String(c[3]) if c.size() > 3 else ""
			hud.objective_note = String(c[4]) if c.size() > 4 else ""
		"end":
			if _log:
				# (tests: which of this beat's lines actually went out)
				var said: Array = []
				var missed: Array = []
				for q in beat.get("cues", []):
					if String(q[1]) in ["say", "urgent", "over", "urgent_once", "say_once"]:
						var id: String = radio.alias.get(String(q[2]), [String(q[2])])[0] if radio.alias.has(String(q[2])) and not (radio.alias[String(q[2])] as Array).is_empty() else String(q[2])
						(said if float(radio.started.get(id, -INF)) >= _beat_radio_t else missed).append(id)
				LogBatch.out("STORY %.1f ending %s: lines out %s; never out %s" % [m.mission_t, String(c[2]), str(said), str(missed)])
			if String(c[2]) != "" or ending == "":
				ending = String(c[2])  # ("": the ending it already has: the epilogue's)
			_end_t = float(c[3]) if c.size() > 3 else 12.0
		"depot":
			if depot != null:
				depot.cue(c)
		"the_end", "final_surge":
			# [t, "the_end"]: Four's scripted end (Story._start_end).
			_start_end()
		"jump_wreck":
			# [t, "jump_wreck", Four's line, the lead's line]: a Tank-class gets onto Four's back and tears the jump units out.
			_jump_wreck(String(c[2]) if c.size() > 2 else "", String(c[3]) if c.size() > 3 else "")
		"sd_allow":
			# [t, "sd_allow"]: from here the self-destruct (K) is his, whatever the story's lock
			# (up, down, pinned, the hatch going), to the end (Story._protect / _guard / _end_tick).
			_sd_ok = true
			if Game.last_resort != null:
				Game.last_resort.sd_allowed = true
		"settle":
			# [t, "settle", on]: the flight stands easy where it is (One stopped), whatever is still about.
			for wm in flight.values():
				wm.story_settle = bool(c[2])
		"funeral":
			# [t, "funeral"]: FIREFLIES' ending (scripts/funeral.gd), then the debrief (funeral_done).
			if "--no-funeral" in OS.get_cmdline_user_args() or _funeral != null:
				funeral_done()
			else:
				_funeral = _funeral_pre if _funeral_pre != null else Funeral.make()
				_funeral_pre = null
				if _funeral.get_parent() == null:
					m.add_child(_funeral)
				_funeral.setup(self)
		"goto":
			_enter(String(c[2]))
		"lead":
			_set_lead(c[2])
		"pilot":
			_pilot = String(c[2])
		"deck_recover":
			# [t, "deck_recover"]: THE DECK LANDING (scripts/deck_recovery.gd): home onto the carrier's elevators, down into
			# the hangar; the until "on_deck" moves on. Every machine its own. No carrier: nothing (the until's "t" moves on).
			if recovery == null and fleet != null and is_instance_valid(fleet) and fleet.carrier != null:
				recovery = DeckRecovery.new()
				add_child(recovery)
				recovery.setup(self, fleet)
		_:
			if rs != null and what in Resupply.CUES:
				rs.cue(c)  # (the supply convoy, the supply drop: scripts/resupply.gd)
				return
			if ss != null and ss.cue(c):  # (a modular sortie's: the artillery, the bombers, supply, reveals)
				return
			if not StoryFront.cue(self, c):  # (Story Mission 2's: army_loss, mop_up, beta_speed)
				Tutorial.cue(self, c)  # (Tutorial 2's extras: HAF orders, flanks, a hard landing)


## Four is dead: the wing's grief plays out, then the debrief (a story never just stops). A story
## with an "epilogue" beat (FIREFLIES): dying in one of the beats it's "from" runs it instead,
## the pilot gone (the dead feed: the depot going up if it hasn't, the radio calling for them,
## Kurenai's wing arriving to nothing, the funeral), and its own "end" cue brings the debrief.
func _after_death(dt := 0.0) -> void:
	var ep := String(data.get("epilogue", ""))
	if _death_at >= 0.0 and ep != "" and String(beat.get("id", "")) == ep:
		_epilogue_tick(dt)
		return
	if _death_at < 0.0:
		_death_at = m.mission_t
		if slave:
			slave = false
			hud.slave_on = false
		if _log:
			LogBatch.out("STORY %.1f Four is dead (%s) in beat %s: the debrief in %.0f s" % [m.mission_t, p.cause, beat.get("id", ""), float(data.get("death_debrief", 9.0))])
		if _sd_armed and p.cause == "SELF-DESTRUCT":
			_sd_after()
		if ep != "" and beats.has(ep) and String(beat.get("id", "")) in beats[ep].get("from", []):
			if ending == "":
				ending = String(beats[ep].get("ending", "S"))  # (fell at the depot, before it went up)
			if _log:
				LogBatch.out("STORY %.1f epilogue (ending %s)" % [m.mission_t, ending])
			_queue.clear()
			_enter(ep)
			# (the epilogue's own lines get through the mourning, as an after-action's do: CP's 'Hotaru-4... signal
			# lost' (signal_lost_04 aliased to st_signal_lost), her calls, Kurenai at the farmhouse, 'eight went out'
			# were all 'dropped (mourning)' in every run, 2026-10-20 audit; the wing's dead and story_radio keeps
			# the barks out)
			radio.aa_pass = true
			# (R on the SIGNAL LOST screen went straight back to base, skipping the epilogue and
			# the funeral: the Developer got SIGNAL LOST instead of the funeral. Held till the debrief.)
			hud.hold_return = true
		return
	if m.after_action != null and not m.after_action.finished:
		return  # (a sortie's after-action has the floor: it brings the debrief itself)
	# (the host's debrief: a client's comes with the host's results; re-armed here every tick it never came)
	if Net.is_host() and m.mission_t - _death_at >= float(data.get("death_debrief", 9.0)) and m._results_t < 0.0 and hud.results.is_empty():
		_debrief_now()
		if _log:
			LogBatch.out("STORY %.1f debrief (Four KIA: %s)" % [m.mission_t, p.cause])
	if hud.results.size() > 0 and m.quit_at <= 0.0 and m.auto_name != "" and not m.free_cam.spectating:
		m.quit_at = m.mission_t + 6.0


## The epilogue beat, the pilot dead: its cues, the radio, the music, the depot's fires; its "end"
## cue counts down to the debrief (or the funeral first: Story cue "funeral").
func _epilogue_tick(dt: float) -> void:
	beat_t += dt
	var cues: Array = beat.get("cues", [])
	var i0 := _cue_i
	while _cue_i < cues.size() and _cue_due(cues[_cue_i][0], dt):
		_cue(cues[_cue_i])
		_cue_i += 1
	# Never stuck on the way to the funeral: a cue waiting on the radio (a "+s" cue behind a line
	# that never clears) goes anyway after EP_STALL s.
	_ep_stall = 0.0 if _cue_i != i0 else _ep_stall + dt
	if _ep_stall > EP_STALL and _cue_i < cues.size() and _funeral == null:
		LogBatch.out("STORY %.1f epilogue: cue %s waited %.0f s for the radio: on without it" % [m.mission_t, str(cues[_cue_i].slice(1)), _ep_stall])
		_cue(cues[_cue_i])
		_cue_i += 1
		_ep_stall = 0.0
	if hud.results.size() > 0:
		hud.hold_return = false
	_check_interrupts()
	_flush_queue()
	_music(dt)
	if depot != null:
		depot.tick(dt)
	if _end_t > 0.0:
		_end_t -= dt
		if _end_t <= 0.0 and m._results_t < 0.0 and hud.results.is_empty():
			_debrief_now()
			if _log:
				LogBatch.out("STORY %.1f debrief (ending %s)" % [m.mission_t, ending])
	if beat_t > float(beat.get("max", 120.0)) and _end_t < 0.0 and m._results_t < 0.0 and hud.results.is_empty() and _funeral == null 			and cues.any(func(q): return String(q[1]) == "funeral"):
		LogBatch.out("STORY %.1f epilogue ran %.0f s: the funeral now" % [m.mission_t, beat_t])
		_cue([0.0, "funeral"])  # (never the debrief without it)
	elif beat_t > float(beat.get("max", 120.0)) and _end_t < 0.0 and m._results_t < 0.0 and hud.results.is_empty() and _funeral == null:
		_debrief_now()  # (never a soft-lock: an epilogue that never ends still gets its debrief)
		LogBatch.out("STORY %.1f epilogue ran %.0f s: the debrief anyway" % [m.mission_t, beat_t])
	if hud.results.size() > 0 and m.quit_at <= 0.0 and m.auto_name != "" and not m.free_cam.spectating:
		m.quit_at = m.mission_t + 6.0


func _follow(dt: float) -> void:
	var fo: Dictionary = _fo()
	if fo.is_empty():
		return
	if slave:
		_slave_tick(fo, dt)
		return
	if not _slave_pend.is_empty():
		# The take-over waits for the radio (her own line above all): then her words and the
		# controls going over happen together.
		if _radio_busy_for(fo, dt):
			return
		var sp: Array = _slave_pend
		_slave_pend = []
		if not (p.downed or p.pinned or not p.alive):
			_slave_on(sp[0], sp[1], _lag_gap(), sp[2], sp[3])
		return
	if beat.has("drill"):
		_drill(fo)
		return
	if not _follow_active(fo) or _fall_in_off() or (ss != null and ss.solo_gone()):  # (home alone: no follow calls, no override)
		_fol_t = 0.0
		return
	var gap := _lag_gap()
	# ("haf": the flight's in HAF: not in it yourself is lagging, wherever you are)
	var no_haf := bool(fo.get("haf", false)) and not p.haf
	if fo.has("far"):
		_follow_easy(fo, gap, no_haf, dt)
		return
	if _fol_gap >= 0.0 and dt > 0.0:
		_fol_close = lerpf(_fol_close, (_fol_gap - gap) / dt, minf(dt * 2.0, 1.0))
	_fol_gap = gap
	if gap < float(fo.get("ring_r" if _lead_mode == "ring" else "r", 450.0)) and not no_haf:
		_fol_t = 0.0
		if gap < float(fo.get("back_r", 260.0)):
			_fol_ok += dt
			if fo.has("reset_after") and _fol_ok >= float(fo["reset_after"]) and _fol_n > 0:
				_fol_n = 0  # (back in formation a while: the next lag gets the mild call again)
				if _log:
					LogBatch.out("STORY %.1f follow: back in formation %.0f s, the calls start over" % [m.mission_t, _fol_ok])
			elif _fol_ok >= float(fo.get("forgive", 45.0)) and _fol_n > 0:
				_fol_ok = 0.0
				_fol_n -= 1
		return
	_fol_ok = 0.0
	_fol_t += dt
	if _fol_t < float(fo.get("after", 3.0)) or m.mission_t < _fol_next:
		return
	if fo.has("closing") and _fol_close > float(fo["closing"]) and not no_haf:
		if _log and _fol_held % 120 == 0:
			LogBatch.out("STORY %.1f follow: %.0f m from the flight but closing at %.0f m/s: no call" % [m.mission_t, gap, _fol_close])
		_fol_held += 1
		return  # (already on the way back: no nagging)
	var says: Array = fo.get("say", [])
	if _fol_n < says.size() and _radio_busy_for(fo, dt, true):
		return  # (her call waits for her last line to end: never over her own voice)
	var story_on: bool = (not radio.current.is_empty() and radio.tier(String(radio.current[0])) >= 2) or not _queue.is_empty()
	_fol_story_wait = _fol_story_wait + dt if story_on else 0.0
	if _fol_n < says.size() and story_on and _fol_story_wait < 12.0:
		return  # (nor over a story line or a death on the air, or ahead of the story's own queued lines, up to 12 s: FIREFLIES' 'close up!' cut Fujimura's crash and Morishita's leak)
	if _fol_n < says.size():
		var id := _pick(says[_fol_n])
		_fol_n += 1
		_fol_next = m.mission_t + float(fo.get("every", 9.0))
		if id != "":
			_say(id, _fol_n > 1)
		if _log:
			LogBatch.out("STORY %.1f follow: %.0f m from the flight, call %d (%s)" % [m.mission_t, gap, _fol_n, id])
		return
	var sl: Dictionary = fo.get("slave", {}) if _link() else {}
	if sl.is_empty() or p.downed or p.pinned or (p.haf and not _haf_story()):
		_fol_next = m.mission_t + float(fo.get("every", 9.0))
		return
	var bp := String(beat.get("pilot", ""))
	_slave_req(fo, sl, gap, bp if bp in Tutorial.PILOT_MODES else "")


const DRILL_STUCK := 25.0

## A drill (a beat's "drill"): the player has `after` s to do what the beat asks, then the
## calls (`every` s apart), then the override does it for them.
func _drill(fo: Dictionary) -> void:
	var dr: Dictionary = beat["drill"]
	# (a cue still waiting on something, "when:he": the player's own 120 mm shot, kept _quiet_t at 0 and so the drill waiting for
	# good on a player who had none left (Discord 2026-12-21): DRILL_STUCK s past its time, a silent radio is enough)
	var stuck: bool = beat_t >= float(dr.get("move_on", INF)) + DRILL_STUCK and _queue.is_empty() and radio.current.is_empty() and radio.queue.is_empty()
	if dr.has("move_on") and beat_t >= float(dr["move_on"]) and String(beat.get("next", "")) != "" \
			and (_quiet_t >= 0.5 or stuck) and not _drill_done(dr) and _drill_ok(fo) \
			and not (beat.get("until", {}).has("flight_down") and hangar != null and not hangar.flight_down()):
		# (the easy drill: the flight doesn't wait on it, and nobody's punished for skipping it)
		var mid := _pick(dr.get("move_say", ""))
		if _log:
			LogBatch.out("STORY %.1f drill %s: not done after %.0f s, the flight moves on without it (to %s; %s)" % [m.mission_t, beat.get("id", ""), beat_t, beat["next"], mid])
		var _hz := Hitch.t()
		_enter(String(beat["next"]))
		Hitch.lap("story.enter", _hz)
		if mid != "":
			_queue.push_front([m.mission_t, mid, false])
		return
	if not _drill_ok(fo) or beat_t < float(dr.get("after", 20.0)) or m.mission_t < _fol_next or _drill_done(dr):
		return
	var says: Array = dr.get("say", [])
	if _drill_n < says.size():
		var id := _pick(says[_drill_n])
		_drill_n += 1
		_fol_next = m.mission_t + float(dr.get("every", 7.0))
		if id != "":
			_say(id, _drill_n > 1)
		if _log:
			LogBatch.out("STORY %.1f drill %s: %.0f s in, call %d (%s)" % [m.mission_t, beat.get("id", ""), beat_t, _drill_n, id])
		return
	var sl: Dictionary = fo.get("slave", {}) if _link() else {}
	if sl.is_empty() or p.downed or p.pinned or not bool(dr.get("slave", true)):
		_fol_next = m.mission_t + float(dr.get("every", 7.0))
		return
	_slave_req(fo, sl, _flat(p.pos, lead.pos), String(beat.get("pilot", "")), true)


func _slave_tick(fo: Dictionary, dt: float) -> void:
	var sl: Dictionary = fo.get("slave", {})
	_slave_t += dt
	var gap := _lag_gap()
	_slave_in = _slave_in + dt if gap < float(fo.get("back_r", 260.0)) and not (bool(fo.get("haf", false)) and not p.haf) else 0.0
	var why := ""
	if _slave_drill:
		# A drill's override: it flies the beat's own mode till the beat moves on.
		if String(beat.get("id", "")) != _slave_beat or _drill_done(beat.get("drill", {})):
			why = "drill done"  # (or it's done its part: down on the hardstand, waiting on the others)
		elif not _drill_ok(fo):
			why = "link lost"
		elif p.downed or p.pinned:
			why = "down"
		elif _slave_t >= (_drill_max_arg if _drill_max_arg > 0.0 else float(sl.get("drill_max", 90.0))):
			why = "timed out"
			if _log:
				# (what the beat's still waiting on)
				var wd := []
				for wm in flight.values():
					if wm.alive and wm.story_post != Vector3.INF:
						wd.append("%s %.0fm agl %.1f" % [wm.callsign, _flat(wm.pos, wm.story_post), wm.agl])
				LogBatch.out("STORY %.1f drill %s timed out: flight_down %s, quiet %.1f s (queue %d, on air %s, radio queue %d), player grounded %s noe %s hover %s %.0f km/h, %.0f m from %s; wing %s" % [m.mission_t,
					_slave_beat, hangar.flight_down() if hangar != null else "-", _quiet_t, _queue.size(), str(radio.current),
					radio.queue.size(), p.grounded, p.noe, p.hover, p.speed_kmh(), _flat(p.pos, _waypoint()), str(beat.get("waypoint", "")), ", ".join(wd)])
	elif not _follow_active(fo):
		if beat.has("drill") and _drill_ok(fo) and bool(beat["drill"].get("slave", true)):
			# The flight's stopped flying for a drill (the landing): she flies it through that too.
			_slave_drill = true
			_slave_beat = String(beat.get("id", ""))
			_slave_mode = String(beat.get("pilot", ""))
			_slave_t = 0.0
			if _log:
				LogBatch.out("STORY %.1f slave override carries on into drill %s (%s)" % [m.mission_t, _slave_beat, _slave_mode])
		else:
			why = "link lost"  # (the lead's gone, or the flight stopped flying: it lets go)
	elif p.downed or p.pinned:
		why = "down"
	elif _slave_danger() != "":
		why = "%s ahead" % _slave_danger()
		hud.toast("SLAVE CONTROL RELEASED - %s AHEAD" % why.trim_suffix(" ahead").to_upper(), 2.5)
	elif _slave_t >= float(sl.get("min", 5.0)) and _slave_in >= float(sl.get("hold", 1.5)):
		why = "in formation"
	elif _slave_t >= float(sl.get("max", 45.0)):
		why = "timed out"
	if why != "":
		var was_drill := _slave_drill and why == "timed out"
		_slave_off(sl, why)
		if was_drill and String(beat.get("id", "")) == _slave_beat and String(beat.get("next", "")) != "":
			# The override flew the drill for its whole drill_max and the beat still hasn't let
			# go (the log above says what it waited on): the lead's done waiting. Never a
			# soft-lock: the story moves on, as it would have once the drill was done.
			if _log:
				LogBatch.out("STORY %.1f drill %s: the lead moves on without it (to %s)" % [m.mission_t, _slave_beat, beat["next"]])
			var _hz := Hitch.t()
			_enter(String(beat["next"]))
			Hitch.lap("story.enter", _hz)
		return
	if m.auto_name == "":
		p.auto = m._gate_boost(autopilot({}))  # (a test pilot gets it from autopilot() itself)


func _move_lead(dt: float) -> void:
	if kp == null and sortie and ss != null and ss.authority():
		kp = KillPressure.new()  # (THE KILL PRESSURE and THE FAIR DEATH AUDIT: scripts/kill_pressure.gd)
		kp.setup(self)
	if kp != null:
		var kp0 := Hitch.t()
		kp.tick(dt)
		Hitch.lap("mission.kill_pressure", kp0)
	_kd_tick(dt)
	if _log and not _arrived and _lead_mode in ["route", "climb", "flee"] and _flat(lead.pos, _lead_to) < 60.0:
		_arrived = true
		LogBatch.out("STORY %.1f lead arrived (%s, %.1f s into beat %s)%s" % [m.mission_t, _lead_mode, beat_t, beat.get("id", ""), ": the flight sets down" if _lead_land and _via.is_empty() else ""])
	if _lead_land and _lead_mode == "route" and _via.is_empty() and _flat(lead.pos, _lead_to) < 60.0:
		_lead_mode = "hold"  # (home: down on the pad, standing easy; the wing lands with it)
		lead.noe = false
	if sortie and _lead_land and _lead_mode == "hold" and _via.is_empty() and _flat(lead.pos, _lead_to) < 60.0:
		# Home and down: each of the wing that's landed beside the lead parks there, engines idle (it
		# used to stand about following the lead on foot round the pad through the wind-down's talk).
		for wm in flight.values():
			if wm.alive and not wm.story_park and wm.phase == "mech" and not wm.downed and not wm.pinned and wm.latched == 0 \
					and _flat(wm.pos, lead.pos) < 160.0 and wm.agl < 1.5 and Vector2(wm.vel.x, wm.vel.z).length() < 6.0:
				wm.story_park = true
				if _log:
					LogBatch.out("STORY %.1f %s home: parked beside the lead" % [m.mission_t, wm.callsign])
	var curved: bool = _lead_mode in ["route", "climb", "flee"] and not _cover and _lp.size() >= 2
	if not _via.is_empty() and not curved and _flat(lead.pos, _via[0]) < 120.0:
		_via_pop()  # (that turn point's passed: on to the next; on a curved route, at its curve's apex)
	var hg0 := Hitch.ts()  # (--cpuprof sub-sections: the herd guard's scan, the nav's climb)
	var to: Vector3 = (_via[0] if not _via.is_empty() else _lead_to) - lead.pos
	var why := ""  # (the reason she's slower than the leg's pace, if she is: the HUD under the formation lock, the log)
	if curved:
		var aim := _lead_path_aim(_lead_speed)  # (the curved route: _lead_path_aim)
		if aim != Vector3.INF:
			to = aim - lead.pos
	to.y = 0.0
	var speed := 0.0
	hg0 = Hitch.lap2("mission.ml.path", hg0)
	_hg_tick()
	hg0 = Hitch.lap2("mission.ml.guard", hg0)
	nav.keep_under = not (_lead_mode in ["climb", "flee"])  # (under the laser ceiling; FIREFLIES' scripted climb and run are flown on purpose)
	nav.climb(dt, lead.agl)
	_mlq = Hitch.lap2("mission.ml.climb", hg0)
	if _cover:
		# Four is down (or out of the machine): the flight comes back for them and holds over
		# them (_disabled), whatever the beat's orders were. In fast at NOE, then on the legs.
		var at := _rescue_spot()
		var gap := _flat(lead.pos, at)
		lead.noe = gap > 180.0
		_cover_to = Vector3(at.x, 0, at.z)
		to = _cover_to - lead.pos
		to.y = 0.0
		speed = maxf(_lead_speed, 110.0) if lead.noe else minf(30.0, to.length() * 0.8)
		nav.alt = lead.agl if lead.noe else 0.0  # (straight down onto them / up off them)
		nav.steer(to.normalized() if to.length() > 0.5 else Vector3.ZERO, speed, to.length(), dt, false, INF, "dir_noe")
		_lead_why(dt, "")
		return
	if _order_hold(dt):
		_lead_why(dt, "ORDERS COMING IN" if _order_brake and not nav.floored() else "")
		return  # (ORDER PACE: the order's still being said, or the beat after it: carrying on as it was)
	if detour.has("pt"):
		# A detour (set_detour: scripts/evac.gd's convoy under attack): in at NOE to the moving point,
		# then on the legs, fighting over it, whatever the beat's post was.
		var dat := pt(detour["pt"])
		var dto := Vector3(dat.x - lead.pos.x, 0, dat.z - lead.pos.z)
		lead.noe = dto.length() > 260.0
		lead.agl = 12.0
		nav.climb(dt, lead.agl)
		var dspeed := 105.0 if lead.noe else minf(28.0, maxf(dto.length() - 30.0, 0.0) * 0.6)
		nav.steer(dto.normalized() if dto.length() > 0.5 else Vector3.ZERO, dspeed, dto.length(), dt, false, INF, "dir")
		_lead_why(dt, "")
		return
	if _lead_mode == "plan":
		_plan_move(dt)  # (THE ROUTE AUTHORITY: scripts/flight_route.gd)
		Hitch.lap_s("mission.ml.plan", _mlq)
		return
	match _lead_mode:
		"route", "climb", "flee":
			# The lead sets the pace and nobody waits: a player who lags has to catch up (the
			# follow calls, then the slave override: _follow). "accel": it spools up like a TSF
			# would (HAF: PilotMech.HAF_ACCEL), not in a blink.
			speed = _lead_speed
			if _pace_log and _lead_mode == "route" and data.has("pace"):
				_pace_watch(dt)
			if _pace_full:
				# (who's behind is reckoned along the way to the leg's turn point, not the curve's next few metres: the
				# leg's opening turn off her old heading pointed back past a player already on his way)
				var leg_to: Vector3 = (_via[0] if not _via.is_empty() else _lead_to) - lead.pos
				speed = _pace_speed(dt, leg_to)  # (THE CAPTAIN'S WING: the player's pace: _pace_order)
			var braking_in := false  # (easing into the leg's end: the herd guard's floor gives way to it; a herd at the end itself moves the end: nav.hg_to)
			var u_end: Dictionary = beat.get("until", {})
			var d_end := _flat(lead.pos, _lead_to)
			var v_now := Vector2(lead.vel.x, lead.vel.z).length()
			var arrive_r := float(u_end.get("arrive", 0.0))
			# (a beat that moves on as she arrives, with room in its radius to have stopped: nothing to ease into
			# unless she's inside it waiting; one with a small radius, or none: she eases in as she would to a stop)
			var goes_on := arrive_r > 0.0 and _leg_goes_on()
			if _via.is_empty() and ((not goes_on and arrive_r < v_now * v_now / (2.0 * FlightNav.STOP_A) + 15.0) or d_end < arrive_r) and not _lead_land:
				# (where the leg really ends (the beat doesn't move on as she gets there, or it's waiting on its
				# talk): she comes off the power in time and eases in, never over the top of it and back round:
				# a 25 g swing round the point at 80 m/s, the Developer 2026-10-23 #2)
				var cap_end := sqrt(2.0 * FlightNav.STOP_A * maxf(d_end - 15.0, 0.0)) + 3.0
				if cap_end < speed:
					speed = cap_end
					braking_in = true
					why = "EASING IN: THE LEG ENDS HERE"
			if route != null and route.cap_v > 0.0 and _via.is_empty() and route.cap_v < speed:
				speed = route.cap_v  # (the leg's end close beside her: slower, so the turn in is a tight one: FlightRoute.build)
				why = "TURNING IN"
			speed = nav.floor_speed(speed, braking_in)  # (over a herd: never crawling across it, whatever the leg's pace)
			if nav.hg_to != Vector3.INF and _via.is_empty() and _flat(lead.pos, _lead_to) < nav.hg_ext + FlightNav.HG_STANDOFF + 300.0:
				# (the leg ends in a herd: she stops short of it, out at the standoff, not on top of it)
				to = nav.hg_to - lead.pos
				to.y = 0.0
				speed = minf(speed, maxf(to.length() - 20.0, 0.0) * 0.5 + (FlightNav.HG_MIN_V * 0.5 if nav.hg else 0.0))
				why = "HOLDING OFF THE HERD"
			if _lead_accel > 0.0:
				_lead_ramp = move_toward(_lead_ramp, speed, _lead_accel * dt)
				speed = _lead_ramp
			if _lead_stop > 0.0 and _via.is_empty():
				speed = minf(speed, maxf(_flat(lead.pos, _lead_to) - _lead_stop, 0.0) * 0.5)  # ("stop": a creep in that halts short)
				why = "HOLDING SHORT OF THE TARGET"
			if not _lead_approach.is_empty() and _via.is_empty():
				# "approach": {r, k, min, hold}: on the last leg the lead eases off into where it's
				# going (min m/s at r m out, k m/s more per m further out: a straight-in landing, no
				# overshoot), and while the beat still has cues to fire (its talk not done) it eases to a
				# creep by hold m out and stops short of r: it slows and waits rather than fly past (FIREFLIES' farm).
				var ap: Dictionary = _lead_approach
				var dl := _flat(lead.pos, _lead_to)
				speed = minf(speed, float(ap.get("min", 40.0)) + maxf(dl - float(ap.get("r", 300.0)), 0.0) * float(ap.get("k", 0.15)))
				if ap.has("hold") and _cue_i < (beat.get("cues", []) as Array).size():
					# (eased down to a creep (min m/s) by hold m out, then to a stop just short of r)
					var cap := minf(float(ap.get("min", 40.0)) + maxf(dl - float(ap["hold"]), 0.0) * 0.4,
						maxf(dl - float(ap.get("r", 300.0)) - 60.0, 0.0) * 0.7)
					# (and in time for what she can actually shed: FIREFLIES' farm, from 178 m/s she went 1.2 km past it and looped back, the Developer 2026-11-06 #20)
					cap = minf(cap, sqrt(2.0 * FlightNav.STOP_A * maxf(dl - float(ap.get("r", 300.0)) - 60.0, 0.0)) + float(ap.get("min", 40.0)))
					if cap < speed and not _held:
						_held = true
						if _log:
							LogBatch.out("STORY %.1f lead holding short: %.0f m out, the beat's talk not done (cue %d/%d)" % [m.mission_t, dl, _cue_i, (beat.get("cues", []) as Array).size()])
					speed = minf(speed, cap)
					why = "HOLDING SHORT: ORDERS STILL COMING"
				if bool(ap.get("stay", false)) and _held and dl < float(ap.get("hold", 300.0)) + 60.0:
					# (there: she stops and stays until the beat moves on. Her route runs past the farm 280 m off; talk over, with
					# the cap's own feedback she sped up again and flew a whole loop back round it, the Developer 2026-11-06 #20)
					speed = 0.0
					why = "HOLDING SHORT: ORDERS STILL COMING"
			if not _lead_short_of.is_empty():
				var sw = flight.get(String(_lead_short_of.get("while", "")))
				if sw != null and sw.alive:
					var keep := float(_lead_short_of.get("left", 3000.0))
					var left := _route_left(_lead_to)
					var scap := float(_lead_short_of.get("min", 30.0)) + maxf(left - keep, 0.0) * 0.1  # (easing off to "min" m/s at the mark, as she tries to talk him through it)
					if scap < speed:
						speed = scap
						why = "WAITING ON " + String(_lead_short_of["while"]).to_upper()
						if not _lead_short_held:
							_lead_short_held = true
							LogBatch.out("STORY %.1f lead easing off: %.0f m to go and %s still flying (short_of %.0f m)" % [m.mission_t, left, _lead_short_of["while"], keep])
		"fight", "hold":
			if _give_sd > 0.0 and swarm != null:
				var edge: float = float(swarm.nearest(lead.pos)[0])
				var pressed: bool = edge < _give_sd or not Scan.nearest(swarm, lead.pos, _give_sd * 0.55).is_empty()
				var was := _give_t
				_give_t = clampf(_give_t + dt * (0.05 if pressed else -0.015), 0.0, 1.0)
				_lead_to = _give_from.lerp(_give_to, _give_t)
				to = _lead_to - lead.pos
				to.y = 0.0
				if _log and absf(_give_t - was) > 0.0 and m.mission_t - _give_log > 15.0:
					_give_log = m.mission_t
					LogBatch.out("STORY %.1f the post gives ground: %.0f%% back (the herd's edge %.0f m)" % [m.mission_t, _give_t * 100.0, edge])
			if bool(data.get("open_map", false)) and p != null and p.alive and p.phase == "mech" and _flat(p.pos, _lead_to) > 150.0:
				_lead_to = Vector3(p.pos.x, 0.0, p.pos.z)  # (no route on an open map: the point stays with the host, flight_lead)
				to = _lead_to - lead.pos
				to.y = 0.0
			if _lead_mode == "hold" and _icpt_on():
				_icpt_tick(dt)
				if _icpt_off != Vector3.ZERO:
					to = _lead_to + _icpt_off - lead.pos  # (out to meet them: the post itself stays where it is)
					to.y = 0.0
			elif _icpt_off != Vector3.ZERO:
				_icpt_off = Vector3.ZERO
			if nav.hg_to != Vector3.INF and _icpt_off == Vector3.ZERO:
				to = nav.hg_to - lead.pos  # (a post on top of a herd: held out at the standoff instead)
				to.y = 0.0
			speed = minf(_lead_speed, to.length() * 0.8)
			why = "HOLDING POSITION"
		"ring":
			# All-round defence where the fight is: the circle closes on the beat's waypoint (the
			# BETA) and holds a standoff from it. It doesn't come to the player: they come to it.
			var wp := _waypoint()
			var away := Vector3(lead.pos.x - wp.x, 0, lead.pos.z - wp.z)
			if _ring_dir != Vector3.ZERO:
				away = _ring_dir
			elif _ring_back:
				var gb := _group_back()
				if gb != Vector3.ZERO:
					away = gb * 100.0  # (a direction: the length test below wants more than a metre)
			_lead_to = FlightNav.ring_post(wp, wp + away, ring_standoff_now(dt))
			to = _lead_to - lead.pos
			to.y = 0.0
			# (far from her place on the ring she goes in at NOE at the flight's transit pace, onto the legs
			# only as she gets there: the beat's speed is the ring's shuffle, and from 1 km out it had the
			# whole flight crawling in at 32 m/s: the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN")
			var dr := to.length()
			if dr > FlightNav.RING_NOE_R + 120.0:
				lead.noe = true
			elif dr < FlightNav.RING_NOE_R:
				lead.noe = false
			speed = FlightNav.ring_speed(_lead_speed, dr)
			if dr < FlightNav.RING_NOE_R:
				why = "ON THE LEGS: INTO THE FIGHT"
	var dir := to.normalized() if to.length() > 0.5 else Vector3.ZERO
	if not _pace.is_empty() and _lead_mode == "route":
		if curved and not OrderPace.pending(_order_tk) and dir != Vector3.ZERO:
			# (on the curved route the route is the turn (flyable at her speed): she flies it, the line shown, not a
			# heading filter of its own that lags off it; the pace's heading only holds her course while an order's said)
			_pace_head = atan2(-lead.vel.x, -lead.vel.z) if Vector2(lead.vel.x, lead.vel.z).length() > 2.0 else atan2(-dir.x, -dir.z)
		else:
			dir = _pace_dir(dt, dir, to.length())  # (no snap round onto the new heading: she turns onto it, after the beat)
	# (FlightNav.steer: on a route a banked turn at speed, never a snap (free near the leg's end: no circling the
	# point), the slots swinging round with the way she's really going; the ring doesn't turn as it shuffles along)
	var route := _lead_mode == "route" and not _cover
	var ring_in := _lead_mode == "ring" and lead.noe  # (a ring's run in at NOE flies as a route: banked turns, the slots with her)
	_mlq = Hitch.lap2("mission.ml.mode", _mlq)
	nav.steer(dir, speed, to.length(), dt, route or ring_in, INF if not _via.is_empty() else _flat(lead.pos, _lead_to),
		"vel" if _lead_mode == "route" or ring_in else ("" if _lead_mode == "ring" else "dir"))
	_mlq = Hitch.lap2("mission.ml.steer", _mlq)
	if _pace_full and _lead_mode == "route" and _pace_lagging:
		why = "WAITING FOR YOU TO CATCH UP"
	if nav.floored():
		why = ""  # (BETA in reach at NOE: she isn't slowing for any of it, FlightNav.steer's floor)
	_lead_why(dt, why if speed < maxf(_lead_speed * 0.75, 20.0) or _lead_mode in ["hold", "fight"] else "")
	audit.pace(dt, lead, to.length() if _lead_mode == "ring" else _flat(lead.pos, _lead_to), why, _lead_mode in ["route", "ring"] and not _lead_land,
		String(beat.get("id", "")), _lead_speed if _lead_mode == "route" else INF)  # (a route leg's own pace: a slow one on purpose is her reason)
	Hitch.lap_s("mission.ml.why", _mlq)


## Ending B: down, the hull failing, and the reinforcements come in over the top just in time.
## While they're on their way the hull holds at the last few seconds; once they're there, they
## shoot everything off the machine.
func _rescue(dt: float) -> void:
	if not p.alive:
		return
	var lr = Game.last_resort
	if p.downed and not _downed_seen and String(beat.get("rescue", "")) != "" and not (tough and not _story_down):
		_downed_seen = true
		if _log:
			LogBatch.out("STORY %.1f player down: ending B" % m.mission_t)
		var _hz := Hitch.t()
		_enter(String(beat["rescue"]))
		Hitch.lap("story.enter", _hz)
	if p.downed and lr != null and lr.breach > 0.0 and (not rescuers.is_empty() or _rescue_hold):
		if lr.breach < 7.0 or _rescued:
			lr.breach_hold = true  # they're seconds out (or here): the hull holds
		if lr.breach_hold:
			lr.breach = maxf(lr.breach, 2.5)  # (claws on the hull still take it down, never through)
	if not rescuers.is_empty() and not _rescued and m.mission_t >= _rescue_due and _flat(rescue_lead.pos, p.pos) < 500.0:
		_rescued = true
		_rescue_clear_t = 9.0
		if _log:
			LogBatch.out("STORY %.1f reinforcements over the player" % m.mission_t)
	if _rescue_clear_t > 0.0:
		_rescue_clear_t -= dt
		# Everything on and around the player is shot away, a few at a time.
		if fmod(_rescue_clear_t, 0.2) < dt:
			var shooter: Wingman = rescuers[randi() % rescuers.size()]
			for c in Scan.near(swarm, p.pos, 70.0).slice(0, 3):
				m.weapons.wingman_fire(shooter.pos + Vector3(0, 9, 0), Swarm.bpos(c) + Vector3(0, 1.5, 0), 0.0, shooter.slot)
				swarm.hit(c, 999.0, Vector3.ZERO, shooter.slot)
			if p.latched > 0:
				m._on_shook(1)
		if _rescue_clear_t <= 0.0 and lr != null:
			lr.breach = maxf(lr.breach, 5.0)


func _watch(dt: float) -> void:
	# (a beat's lull chatter is quiet air: a contact call never waits on it, it cuts it: StoryLulls)
	_air_q = _air_q + dt if (radio.current.is_empty() or lulls.on_air()) and radio.queue.is_empty() else 0.0
	_watch_t -= dt
	if _watch_t > 0.0 or (_fire_watch.is_empty() and _callouts.is_empty() and _spots.is_empty()):
		return
	_watch_t = 0.25
	if not _fire_watch.is_empty():
		var at: Vector3 = _fire_watch["at"]
		var near := INF
		for bi in _advancing:
			near = minf(near, float(_nearest_of(swarm.blobs[bi], at)[0]))
		var c := Scan.nearest(swarm, at, 600.0)
		if not c.is_empty():
			near = minf(near, _flat(Swarm.bpos(c), at))
		var danger := false  # one right on someone: no more waiting
		for wm in flight.values():
			if wm.alive and not Scan.nearest(swarm, wm.pos, 80.0).is_empty():
				danger = true
		if not Scan.nearest(swarm, p.pos, 80.0).is_empty():
			danger = true
		var st := int(_fire_watch["stage"])
		if st == 0 and ((near <= float(_fire_watch["r1"]) and _air_q >= AIR_BREATH) or danger):
			_fire_watch["stage"] = 1
			_say(String(_fire_watch["l1"]))
			if _log:
				LogBatch.out("STORY %.1f fire order: nearest BETA %.0f m out: %s" % [m.mission_t, near, _fire_watch["l1"]])
		elif st == 1:
			var t0: float = radio.started.get(String(_fire_watch["l1"]), -1.0)
			var said: bool = t0 >= float(_fire_watch["reg"])
			if (near <= float(_fire_watch["r2"]) and said) or danger or (said and radio.t - t0 > 14.0):
				_fire_watch["stage"] = 2
				_say(String(_fire_watch["l2"]), true)
				if said:
					_pairs.append([String(_fire_watch["l1"]), t0, String(_fire_watch["l2"])])
				if _log:
					LogBatch.out("STORY %.1f fire order: nearest BETA %.0f m out%s: %s" % [m.mission_t, near, " (one on us)" if danger else "", _fire_watch["l2"]])
		elif st == 2:
			var t1: float = radio.started.get(String(_fire_watch["l2"]), -1.0)
			if t1 >= float(_fire_watch["reg"]) or danger or not radio.speaker_ok(String(radio.EVENTS.get(String(_fire_watch["l2"]), ["S5"])[0])):
				_cue([beat_t, "hold_fire", false])
				if _log:
					LogBatch.out("STORY %.1f OPEN FIRE (nearest BETA %.0f m out)" % [m.mission_t, near])
				_fire_watch = {}
	if not _callouts.is_empty() and _air_q >= AIR_BREATH:
		_call_contacts()
	for i in range(_spots.size() - 1, -1, -1):
		var sp: Array = _spots[i]
		for c in Scan.near(swarm, sp[0], float(sp[2])):
			if Swarm.bkind(c) == sp[1]:
				_spots.remove_at(i)
				_queue.insert(0, [m.mission_t, String(sp[3]), false, m.mission_t + 6.0])
				if _log:
					LogBatch.out("STORY %.1f spotted: %s %.0f m out: %s" % [m.mission_t, sp[1], _flat(Swarm.bpos(c), sp[0]), sp[3]])
				break


# --- tests ---

## --beat=<id>: everything before it is taken as done: the flight unparked and moved (with the
## player) to the beat's "start" point; who's dead by then is in the beat's "dead" list.
func _skip_to(id: String, start_over := "", head_over := "") -> void:
	var bt: Dictionary = beats.get(id, {})
	if bt.is_empty():
		return
	var at := pt(start_over if start_over != "" else bt.get("start", "base"))
	at.y = Terrain.surface(at.x, at.z)  # (over the sea: its surface, not the seabed)
	var head := pt(head_over if head_over != "" else bt.get("start_heading", bt.get("start", "base")))
	var yaw := atan2(-(head - at).x, -(head - at).z) if head.distance_to(at) > 1.0 else 0.0
	var b := Basis(Vector3.UP, yaw)
	lead.pos = at
	lead.yaw = yaw
	if hangar != null:
		hangar.skip()
	p.pos = at + b * Vector3(-90, 12, 140)
	p.pos.y = Terrain.surface(p.pos.x, p.pos.z) + 12.0
	p.prev_pos = p.pos
	p.yaw = yaw
	p.yaw_target = yaw
	p.set_noe(true)
	p.vel = b * Vector3(0, 0, -60)
	for cs in flight:
		var wm: Wingman = flight[cs]
		wm.story_park = false
		wm.pos = at + b * wm.slot_offset + Vector3(0, 12, 0)
		if cs in bt.get("dead", []):
			wm.alive = false
			wm.cause = "SKIPPED"
			wm.visible = false
	for g in bt.get("awake", []):
		swarm.wake_nest(int(groups[String(g)]))
	if str(bt.get("waypoint", "")) == "post" and not points.has("post"):
		# (a beat on the perimeter whose own cues don't set the posts: the last one that does)
		var at_i := order.find(id)
		for i in range(at_i, -1, -1):
			var done := false
			for c in beats[order[i]].get("cues", []):
				if String(c[1]) == "perimeter":
					_cue(c)
					done = true
					break
			if done:
				break
	if bt.has("leader"):
		_set_leader(String(bt["leader"]))
	for c in bt.get("leak", []):
		# (a beat after the leak: the tank's run dry already, the units out: Wingman.flamed_out)
		var lw = flight[String(c)]
		lw.leaking = 1.0
		lw.fuel_real = true
		lw.propellant = 0.0
		lw.flamed_out = true
		lw.model.units_dead = true
		hud.roster_prop[int(lw.slot)] = true
	if bt.has("skill"):
		_cue([0.0, "skill", bt["skill"]])
	StoryFront.skip_to(self, id)  # (the front as the beats before left it: its life, the objective holo)
	LogBatch.out("STORY skipped to beat %s" % id)


## A DEBUG SCENES midpoint (data/debug_scenes.json "story", documented in scripts/debug_scenes.gd):
## after the --beat skip (_skip_to) and the beat's entry, its cues before "from" are fast-forwarded
## (_ff_cue) as a real playthrough would have left things at beat time "t": how things stand applied,
## lines taken as said (so "after:" cues count from when they'd have gone out), scripted deaths done
## off screen (dead, gone from the radio), formations rolled in as far as they'd have come; then the
## player put where they'd be (in NOE, jump mode, or landed on the perimeter post).
func debug_start(d: Dictionary) -> void:
	var cues: Array = beat.get("cues", [])
	var t := float(d.get("t", 0.0))
	var n := 0
	if d.has("from"):
		n = cues.size()
		for i in cues.size():
			var c: Array = cues[i]
			if String(c[1]) == String(d["from"]) or (c.size() > 2 and c[2] is String and String(c[2]) == String(d["from"])):
				n = i
				break
		if n == cues.size():
			push_error("story debug: beat %s has no cue %s" % [beat.get("id", ""), d["from"]])
			n = 0
	_beat_radio_t = radio.t - t - 1.0  # (the beat began t s ago: lines "said" since then count for its "after:" cues)
	for c in d.get("pre", []):
		_ff_cue(c, float(c[0]), d)
	var last := 0.0  # (a "dead:" / "after:" cue: about this long after the last timed one)
	for i in n:
		var c: Array = cues[i]
		var ct := last
		if c[0] is String:
			var q := String(c[0])
			if q.contains("+") and (q.begins_with("dead:") or q.begins_with("after:") or q.begins_with("+")):
				ct = last + float(q.get_slice("+", q.get_slice_count("+") - 1))
		else:
			ct = float(c[0])
		ct = minf(ct, t)
		last = ct
		_ff_cue(c, t - ct, d)
	_cue_i = n
	beat_t = t
	for g in beat.get("awake", []):  # (the beat's own first wave, round the flight from its start)
		if String(g) != "lasers" and t > 0.0:
			for bl in swarm.nest_blobs(int(groups[String(g)])):
				if not bl.get("asleep", false):
					_ff_thin(bl, t)
	if bool(d.get("jump_wreck", false)):
		_jump_wreck("", "")
	if bool(d.get("open_fire", false)):
		_fire_watch = {}
		_cue([0.0, "hold_fire", false])
	_debug_place(d)
	LogBatch.out("STORY debug scene: beat %s from cue %d/%d (%s) at %.1f s; dead: %s" % [beat.get("id", ""), n, cues.size(),
		str(cues[n].slice(1)) if n < cues.size() else "-", t, ", ".join(flight.keys().filter(func(cs): return not flight[cs].alive))])


## One fast-forwarded cue, `ago` seconds before the scene starts.
func _ff_cue(c: Array, ago: float, d: Dictionary) -> void:
	var what := String(c[1])
	match what:
		"say", "urgent", "over", "urgent_once", "say_once":
			radio.started[String(c[2])] = radio.t - ago  # (said: "after:" cues count from it)
		"interrupt":
			radio.started[String(c[4])] = radio.t - ago  # (the line that cut in went out too)
		"hit", "catch", "zoom_show", "laser_hold", "alarm", "chaos", "cover", "spot", "drop_queue", "the_end", "funeral", "goto", "end":
			pass  # (moments: long gone)
		"cut":
			if c.size() > 3 and String(c[3]) == "gone":
				radio.gone[String(c[2])] = true
		"fire_order":
			if not bool(d.get("open_fire", false)):
				_cue(c)
		"kill":
			_ff_dead(String(c[2]), ago)
		"rush":
			_ff_dead(String(c[2]), ago)  # (Ogata's charge: it ends in his death)
		"jump_wreck":
			_jump_wreck("", "")
		"gallop_bring":
			# (as far in as it would have come by now, due as it would have been)
			var gd := float(c[4]) if c.size() > 4 else 750.0
			var ge := float(c[5]) if c.size() > 5 else 18.0
			var k := clampf(ago / ge, 0.0, 1.0)
			# (next frame: once the scene's put everyone on their posts)
			_gallop_ff = [String(c[2]), String(c[3]), maxf(lerpf(gd, GALLOP_HOLD, k), GALLOP_HOLD + 60.0), maxf(ge - ago, 3.0)]
		"convoy_call", "supply_drop":
			if rs != null:
				rs.cue(c, ago)  # (the convoy as far down the road as it'd be by now; the drop's warning used up)
		"music_after":
			_cue(c)
		"music":
			_cue(c)
			var at := float(c[3]) + ago
			if float(c[5]) > float(c[4]) and at > float(c[5]):
				at = float(c[4]) + fmod(at - float(c[4]), float(c[5]) - float(c[4]))
			m.music.play(at)
			m.music_trim = _music_base
			_trim_to = _music_base
			_trim_rate = 0.0
		"advance":
			_cue(c)
			# Rolled in as far as it would have come by now.
			for b in swarm.nest_blobs(int(groups[String(c[2])])):
				var bi := swarm.blobs.find(b)
				if not _advancing.has(bi):
					continue
				var adv: Array = _advancing[bi]
				var bp: Vector3 = b["pos"]
				var to := Vector3(adv[0].x - bp.x, 0, adv[0].z - bp.z)
				var room := to.length() - maxf(150.0 if b.has("column") else 60.0, float(adv[3]) if adv.size() > 3 else 0.0)
				var go := clampf(float(adv[1]) * ago, 0.0, maxf(room, 0.0))
				if go > 0.0:
					swarm.move_formation(b, bp + to.normalized() * go)
				# ...and fought as long as it would have been by now: thinned (the Developer 2026-10-18, the depot
				# from the debug scenes: "too many grapplers and everyone is downed by tank class": every wave
				# of the beat so far arrived whole, all at once).
				_ff_thin(b, ago - maxf(room, 0.0) / maxf(float(adv[1]), 1.0))
		_:
			_cue(c)


## The player where a real playthrough has them at this point.
func _debug_place(d: Dictionary) -> void:
	var how := String(d.get("player", "noe"))
	p.vel = Vector3.ZERO
	if is_instance_valid(carrier) and not d.has("player"):
		p.prev_pos = p.pos
		return  # (THE DECK START: standing in the hangar; the default NOE 60 m/s ran it into the wall, 2026-11-05)
	if DebugScenes.from_start() and p.grounded and not p.noe:
		p.prev_pos = p.pos
		return  # (a PLAYTESTING sortie from its start, on the pad: standing for the boarding and the crew, not NOE at 60 m/s sliding off it)
	if not d.has("player") and SeawallSite.tunnel_at(p.pos.x, p.pos.z, p.pos.y) > -INF:
		p.prev_pos = p.pos
		return  # (THE SEAWALL's launch tubes: standing at the back of its bore; NOE at 60 m/s crashed it into the floor at once)
	match how:
		"post":
			# Landed on the perimeter post, facing out (its bearing), the others on theirs.
			if not points.has("post"):
				for c in beat.get("cues", []):
					if String(c[1]) == "perimeter":
						_cue(c)  # (the beat's posts, before its clock gets there)
						break
			var post: Vector3 = points.get("post", lead.pos)
			var out := Vector3(post.x - _lead_to.x, 0, post.z - _lead_to.z)
			if p.noe:
				p.set_noe(false)
			p.set_hover(false)
			p.pos = Vector3(post.x, Terrain.height(post.x, post.z), post.z)
			p.grounded = true
			p.yaw = atan2(-out.x, -out.z) if out.length() > 1.0 else p.yaw
			p.yaw_target = p.yaw
			lead.pos = Vector3(_lead_to.x, Terrain.height(_lead_to.x, _lead_to.z), _lead_to.z)  # (the flight's at the farm)
			for wm in flight.values():
				if wm.alive and wm.story_post != Vector3.INF:
					wm.pos = wm.story_post
					wm.yaw = wm.story_face
					wm.vel = Vector3.ZERO
					wm.story_alt = -1.0
					wm.position = wm.pos
					wm.reset_physics_interpolation()
		"hover":
			if p.noe:
				p.set_noe(false)
			var alt := float(d.get("alt", 15.0))
			p.set_hover(true)
			p.pos.y = Terrain.height(p.pos.x, p.pos.z) + alt
			p.hover_alt = alt
			p.grounded = false
		_:
			p.vel = Basis(Vector3.UP, p.yaw) * Vector3(0, 0, -float(d.get("speed", 60.0)))
	p.prev_pos = p.pos
	lead.vel = Basis(Vector3.UP, lead.yaw) * Vector3(0, 0, -float(d.get("speed", 0.0))) if how == "noe" else Vector3.ZERO
	_lead_ramp = Vector2(lead.vel.x, lead.vel.z).length()


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wander="):
			_wander_beat = arg.substr(9)
			_wander = true
		elif arg.begins_with("--storycam="):
			_cam_cs = arg.substr(11)
		elif arg.begins_with("--lag="):
			_wander_beat = arg.substr(6)
			_wander = true
			_lag = true
		elif arg.begins_with("--rush="):
			for rs in arg.substr(7).split(","):
				_rush_test.append([rs.get_slice(":", 0), rs.get_slice(":", 1).get_slice("@", 0), float(rs.get_slice("@", 1)) if rs.contains("@") else 0.0])
		elif arg.begins_with("--lag-for="):
			_lag_for = float(arg.substr(10))
		elif arg == "--no-haf":
			_no_haf = true
		elif arg.begins_with("--drill-max="):
			_drill_max_arg = float(arg.substr(12))
