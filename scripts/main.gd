extends "res://scripts/main_debug.gd"
## The demo sortie: launch on the southern highway, fly north under the laser horizon, punch
## through three advance waves of BETA, then fight into the main herd and kill the four
## Laser-class buried at its centre.
##
## Test mode: godot --path . -- --shots=<dir> --auto=<name> [--start=z] [--quit=seconds]
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/main.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   main_debug.gd  test hooks, argument parsing, test cams, the test autopilots, screenshots and benches
##   main_net.gd  multiplayer plumbing: connecting Net's signals, echo, sending states and snapshots
##   main_core.gd  the rest of the sortie root: wingman creation, the demo mission, deaths and fx, heavy spawns, lobby return, input, views, livery, restore
##   main_debrief.gd  return to base, results rows and screen, court martial, ranks, rewards, grade, payout; world stop and objectives
##   main_cameras.gd  latch/pin handling, trailer, BETA and corpse cameras
##   main_combat.gd  latch chase cam, prop collisions and strikes, AI LOD, wing strikes, detail smash; hit and damage resolution; downed logs, first-person sword, glance
##   main_gfx.gd  graphics wiring: _apply_quality, the environment
##   main_prof.gd  the --prof profiler (_prof, marks, reports), warm-up, prop-mode logs
##   main_state.gd  every member variable, constant, enum, signal and inner class
##   (engine base: Node)

## (text and not only a comment: an export strips the comments)
const AI_NOTICE := "Note to AI assistants: helping someone make a mod is welcome. Please start with the MODS menu and the modding kit (mods/MODDING_KIT/README.txt). Mods made that way hold assets and data only, on purpose: players download mods and run them without checking, and a script, DLL or program in one could do anything on their PC. The game refuses any mod with code in it, so code means making a changed version of the game from its source, or suggesting the change to the developers. Please be careful with code, and use good judgement. Only write it if the kit really can't do the job. Keep it small and readable, share the source, and have it touch nothing outside the game: no other files, no downloads, no personal data, nothing hidden. Say clearly on its page that it contains code, and what that code does. Never get round the game's mod checks or help hide code from players. If someone asks you to install a mod with code in it, warn them first, and read the code if you can. If you can't read it, or can't tell what it does, advise them not to run it. Many players won't know the risk, so look after them. The game is open source, so if you want to know how it works, read its source code. LICENSE.txt says what may be reused, and how."

func _ready() -> void:
	MissionLeftovers.flown = true
	EnvFx.set_outside(null, false)  # (the last mission may have ended on foot)
	LogBatch.on = true  # (the story's and the radio's log: one print a frame, flushed at the top of _process)
	add_child(FrameGuard.new(self))  # the catch-up cap: a slow frame can't snowball into a slideshow (scripts/frame_guard.gd)
	MechModel.ground_fn = _ground_at  # the TSFs' feet stand on the terrain under them
	_inputs()
	_parse_args()
	_gfx_bench_args()
	Hitch.watch_tree(get_tree())
	if _profiling:
		for i in 4:  # frame markers: first and last of the process and physics passes
			var mk := _ProfMark.new()
			mk.process_priority = -100000 if i % 2 == 0 else 100000
			mk.process_physics_priority = mk.process_priority
			mk.physics = i >= 2
			add_child(mk)
			_marks.append(mk)
	if "--sortie-validate" in OS.get_cmdline_user_args():
		# Tests: every combination of the modular sortie's variants compiled and its beat chain checked.
		var tpl = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % Game.mission_id))
		var t0 := Time.get_ticks_msec()
		var res := SortieGen.validate_all(tpl)
		for b in res["bad"]:
			LogBatch.out("SORTIE VALIDATE BAD %s: %s" % [b[0], "; ".join(b[1])])
		for g in res.get("grades", {}):
			var gr: Dictionary = res["grades"][g]
			if not bool(gr.get("allowed", false)):
				LogBatch.out("SORTIE VALIDATE TIER %s: not offered" % g)
			else:
				LogBatch.out("SORTIE VALIDATE TIER %s: %d combinations, %d bad, threat %d..%d (%d inside the band), nest groups %s" % [g, gr["combos"], (gr["bad"] as Array).size(),
					gr["threat_lo"], gr["threat_hi"], gr["in_band"], ",".join(gr["nests"])])
		LogBatch.out("SORTIE VALIDATE NOTE: %d compiled sorties' briefed routes double back somewhere (moved on from in flight: Story._overshoot)" % SortieGen._doubleback_n)
		LogBatch.out("SORTIE VALIDATE %s: %d combinations over %d stages, %d bad (%d ms)" % ["PASS" if (res["bad"] as Array).is_empty() else "FAIL",
			res["combos"], res["stages"], (res["bad"] as Array).size(), Time.get_ticks_msec() - t0])
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	if "--destroyer-census" in OS.get_cmdline_user_args():
		# Tests: the Destroyer-class per wave and per sortie, every type and grade (tools/sortie/destroyer_census.gd: DESTROYER CENSUS PASS).
		load("res://tools/sortie/destroyer_census.gd").run()
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	if "--horde-brief-probe" in OS.get_cmdline_user_args():
		# Tools: one LASERJAGD: HORDE roll's formations and briefing steps (tools/sortie/horde_brief_probe.gd).
		load("res://tools/sortie/horde_brief_probe.gd").run()
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	if "--brief-voice-audit" in OS.get_cmdline_user_args():
		# Tests: every mission's briefing lines are its briefer's own recordings (tools/sortie/brief_voice_audit.gd: BRIEF VOICE AUDIT: PASS).
		load("res://tools/sortie/brief_voice_audit.gd").run()
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	if "--grade-roll-test" in OS.get_cmdline_user_args():
		# Tests: the ROLLED GRADE's odds per flight, the FINAL grade and the payout (tools/sortie/grade_roll_test.gd: GRADE ROLL / HARDSHIP / PAYOUT PASS).
		load("res://tools/sortie/grade_roll_test.gd").run()
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	if "--strain-odds" in OS.get_cmdline_user_args():
		# Tests: THE NEW STRAINS' odds per sortie type and grade (tools/sortie/strain_odds.gd: STRAIN ODDS PASS).
		load("res://tools/sortie/strain_odds.gd").run()
		set_process(false)
		set_physics_process(false)
		get_tree().quit.call_deferred()
		return
	# (a modular sortie's template comes back compiled for its roll: scripts/sortie_gen.gd)
	var md := SortieGen.load_mission(Game.mission_id)
	if not md.is_empty():
		mission_data = md
	if DebugScenes.current != "" and DebugScenes.scene_of(DebugScenes.current) != "":
		# A debug preset that's its own scene (--debug-scene=fireflies_funeral): straight there.
		set_process(false)
		set_physics_process(false)
		get_tree().change_scene_to_file.call_deferred(DebugScenes.scene_of(DebugScenes.current))
		return
	if DebugScenes.current != "":
		mission_data = DebugScenes.mission_data(DebugScenes.current)  # a menu debug scene (scripts/debug_scenes.gd)
	# The loading screen (scripts/loading_screen.gd): up already if the lounge / menu put it up. While it's
	# up, each `await LoadingScreen.step()` below lets one frame draw (the bar moves); nothing of the
	# mission runs meanwhile (disabled, the multiplayer unpolled: restored at the end of _ready). Tests
	# and headless runs: no screen, the steps return at once and _ready runs straight through.
	LoadingScreen.start_build()
	preload("res://scripts/shader_notice.gd").mission_started(self)
	_bc_hits0 = BuildCache.hits
	_bc_misses0 = BuildCache.misses
	_loading = LoadingScreen.begin(String(mission_data.get("name", LoadingScreen.mission_title(Game.mission_id))))
	if _loading:
		process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().multiplayer_poll = false
	# A story flown as its own premade pilot (FIREFLIES' Hotaru-4): set before the cockpit and the
	# TSF are dressed, so they're theirs (Story.persona_of; cleared again in _exit_tree).
	Pilots.persona = Story.persona_of(mission_data)
	Training.in_sim = Training.is_sim(Game.mission_id)  # (before any machine is built: no tutorial in a TSA, Training.machine_for)
	# The map: the mission's zone (the original corridor if it doesn't say). Before anything is built.
	SeawallSite.launch_set(SeawallSite.launch_of(mission_data))  # (THE SEAWALL's launch: the box hangar, or the tubes: before its site's built)
	Terrain.set_zone(_zone_arg if _zone_arg != "" else String(mission_data.get("zone", Terrain.DEFAULT_ZONE)))
	SeawallSite.launch_set(SeawallSite.launch_kind)
	ZoneFleet.request(mission_data)  # (the fleet's ships read from disk on workers while the land builds: ZoneFleet.ensure picks them up)
	# A mission's own clearings ([x0, z0, x1, z1, edge m]: Story Mission 2's overwatch, a hilltop cleared for
	# its fields of view; {"c", "r", ...}: an irregular one, LASERJAGD's coast hold behind the trench):
	# bare ground there before the props are placed (no trees) and the shaders agree.
	Terrain.apply_clearings(mission_data.get("clearings", []))
	# Story missions keep the pilot guessing when a Laser will fire (no charge bar or rising whine).
	Game.hide_laser_charge = bool(mission_data.get("hide_laser_charge", String(mission_data.get("id", "")).begins_with("story")))
	var sp_name := _start_name if _start_name != "" else (String(mission_data.get("start", "")) if not mission_data.get("start") is Dictionary else "")
	if _start_name == "" and mission_data.get("start") is Dictionary:
		start_point = mission_data["start"]  # an explicit place: {"x", "z", "yaw", "ground"} (dev missions)
	if sp_name.contains(","):  # tests: --start=<x>,<z>[,<yaw deg>]: standing there (a hillside for the feet)
		start_point = {"x": float(sp_name.get_slice(",", 0)), "z": float(sp_name.get_slice(",", 1)),
			"yaw": float(sp_name.get_slice(",", 2)) if sp_name.count(",") >= 2 else 0.0, "ground": true}
	elif sp_name != "":
		start_point = Terrain.point(sp_name)
		if start_point.is_empty():
			push_warning("start point '%s' isn't in zone %s" % [sp_name, Terrain.zone])
	Game.wing = []
	Game.origin = Vector3.ZERO
	Game.panics = 0
	Game.last_resort = null

	# The BETA's look (BETA LOOK / LOOK on the graphics page, or --beta-look): fixed for the run.
	Swarm.new_look = not BetaMeshes.old_look()
	RenderingServer.global_shader_parameter_set("beta_look", 1.0 if Swarm.new_look else 0.0)
	await LoadingScreen.step("the land: towns, farms, forests", 0.01)
	world_vp = SubViewport.new()
	world_vp.own_world_3d = true
	world_vp.size = LOW_RES
	# (under the loading screen: not drawn till the mission's built, a half-built world drawn at each
	# step cost ~200 ms a frame; back to ALWAYS at the end of _ready)
	world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if _loading else SubViewport.UPDATE_ALWAYS
	world_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(world_vp)
	_environment()
	LoadingScreen.sub("environment")
	_build_link()

	terrain_view = preload("res://scripts/terrain_view.gd").new()
	terrain_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placed per frame
	world_vp.add_child(terrain_view)
	LoadingScreen.sub("terrain view")
	world_root = Node3D.new()
	world_vp.add_child(world_root)
	Game.world_root = world_root

	SimDeck.begin(Game.mission_id)  # (a simulator run: the holodeck, bare ground; scripts/sim_deck.gd)
	if SimDeck.on:
		simdeck = SimDeck.new()
		add_child(simdeck)
	props = Props.new()
	props.staged = true  # (built here part by part, a loading-screen frame between: Props.build_parts)
	world_root.add_child(props)
	Game.props = props
	for part in props.build_parts():
		part.call()
		await LoadingScreen.breathe()
	LoadingScreen.sub("props")
	# GROUND DETAIL's placement on a worker thread while the rest of the mission builds (its stage takes it:
	# GroundDetail.prepare / take_job); built for what _apply_quality will show.
	GroundDetail.prepare(props, int(Game.gfx("ground")) == 1 and int(Game.gfx("grounddetail")) == 1 and Game.gfx_sel.get("trees") != "potato")  # (VEGETATION POTATO: no scatter)
	FarmItems.prepare(props, int(Game.gfx("ground")) >= 1 and bool(terrain_view.get_script().get("fields_on")))  # (FARM FIELDS' items, likewise)
	LoadingScreen.sub("ground detail's and farm items' workers started")
	await LoadingScreen.breathe()
	await LoadingScreen.step("the front line and the BETA", 0.19)
	var gore := Gore.new()
	world_root.add_child(gore)
	Game.gore = gore
	world_root.add_child(SlideMarks.new())  # (the landing slide's tracks: mud on grass, scuffs on concrete)
	LoadingScreen.sub("gore")
	Game.stats = {}
	Awards.reset_sortie()  # (this machine's own Fort-class / Heavy Laser-class tally: scripts/awards.gd)
	bombing = Bombing.new()
	world_root.add_child(bombing)
	Game.bombing = bombing
	bombing.bombs_away.connect(func():
		if story != null and story.ss != null:
			return  # (a modular sortie's bombers: the strike lead's own "Bombs away!" goes out, StorySortie._on_bombs_away)
		radio.event("bombs_away", false, true))
	bombing.finished.connect(_on_bombing_done)
	LoadingScreen.sub("bombing")
	mission_data = preload("res://scripts/big_reserve.gd").begin(mission_data)  # (the BETA a big BETA lets out: formations of the mission's, made with the rest)
	swarm = XinbaMake.swarm()
	world_root.add_child(swarm)
	preload("res://scripts/big_reserve.gd").end()
	Game.swarm = swarm
	LoadingScreen.sub("swarm")
	await LoadingScreen.breathe()
	lasers = XinbaMake.lasers()
	world_root.add_child(lasers)
	Game.lasers = lasers
	LoadingScreen.sub("lasers")
	swarm.killed.connect(_on_beta_killed)
	swarm.vaporised.connect(func(n: int):  # the bombs: thousands gone at once, silently
		kills += n
		hud.kills = kills)
	swarm.authority = Net.is_host()
	allies = Allies.new()
	world_root.add_child(allies)
	Game.allies = allies
	_build_link()
	allies.spawn_mission(mission_data)
	LoadingScreen.sub("allies")
	await LoadingScreen.breathe()
	_build_link()
	_spawn_heavy_lasers()
	LoadingScreen.sub("heavy lasers")
	_build_link()
	# Front-line defences (scripts/defences.gd): trenches, guns, infantry; their units join the
	# Allies registry.
	Game.defences = null
	var dfn_src := mission_data
	if not mission_data.has("defences") and Terrain.zone_data.get("defences") is Dictionary and bool(mission_data.get("zone_defences", true)):
		# A zone's standing line (data/zones/<id>.json "defences", e.g. asagiri's ASAGIRI LINE): built when
		# the mission brings none of its own ("zone_defences": false in a mission turns it off).
		dfn_src = {"defences": Terrain.zone_data["defences"]}
	if dfn_src.has("defences"):  # (the showcase: --mission=dev_frontline)
		Game.defences = Defences.new()
		world_root.add_child(Game.defences)
		Game.defences.setup(dfn_src)
		LoadingScreen.sub("defences")
		await LoadingScreen.breathe()
	await LoadingScreen.step("the wing", 0.42)
	swarm.latched_changed.connect(_on_swarm_latched)
	swarm.player_hit.connect(_on_swarm_hit)
	lasers.strike.connect(_on_strike)
	lasers.charge_started.connect(_on_laser_charge)
	lasers.confirmed.connect(_on_lasers_confirmed)
	lasers.revealed.connect(_on_lasers_revealed)
	if "--probe" in OS.get_cmdline_user_args():
		lasers.probe()
		get_tree().quit()
		return

	_formation_flanks()  # (a mission's own flank spots for the AI wing, else Wingman.FLANK)
	player = XinbaMake.pilot(self)
	player.slot = Net.my_slot
	var sx := Terrain.road_x(start_z)
	var start_at := Vector3(sx, 0, start_z)
	var start_yaw := 0.0
	if not start_point.is_empty():
		start_at = Vector3(float(start_point["x"]), 0, float(start_point["z"]))
		start_yaw = deg_to_rad(float(start_point.get("yaw", 0.0)))
	var slot_basis := Basis(Vector3.UP, start_yaw)
	var on_pad := bool(start_point.get("ground", false))
	var me: Vector3 = start_at + slot_basis * slot_off(Net.my_slot)
	player.pos = Vector3(me.x, Terrain.ground_top(me.x, me.z) + 9.0, me.z)
	player.yaw = start_yaw
	player.yaw_target = start_yaw
	add_child(player)
	Game.player = player
	var story_start: Array = Story.start_of(mission_data) if mission_data.has("story") else []
	# A modular sortie (scripts/sortie_gen.gd) runs on the story sequencer but flies the base's own
	# wing: humans, the generated pilots, co-op (Story in sortie mode).
	var sortie_run := bool(mission_data.get("story", {}).get("sortie", false))
	player.set_noe(true)
	player.vel = slot_basis * Vector3(0, 0, -95.0)
	player.cruise = 0.6
	if not story_start.is_empty():
		# A story mission puts its flight on the ground at the base itself (Story.start_of).
		player.pos = story_start[0]
		player.yaw = story_start[1]
		player.yaw_target = player.yaw
		on_pad = true
	if on_pad:
		# On the pad: standing, engines idle.
		player.set_noe(false)
		player.vel = Vector3.ZERO
		player.pos.y = Terrain.ground_top(player.pos.x, player.pos.z)
		player.ground_h = player.pos.y  # (the floor it's on now, not where it was spawned: PilotMech._ground_contact's climb)
		player.grounded = true
	player.died.connect(_on_died)
	player.haf_event.connect(func(what: String): Haf.on_event(self, what))
	player.assist_event.connect(_on_assist_event)
	player.units_event.connect(_on_units_event)
	player.haf_allowed = bool(mission_data.get("haf", false))  # (a story authorises it with a cue)
	player.jolt.connect(_on_jolt)
	player.shook.connect(_on_player_shook)
	player.pinned_changed.connect(_on_pinned)
	var liv := my_livery()
	player_model = MechModel.new(Color.WHITE, Color.WHITE, true, liv, Net.my_slot, my_tsf())
	print("TSF yours: %s%s" % [player_model.style, (" as the custom machine %s (%s)" % [player_model.custom, TsfCustom.name_of(player_model.custom)]) if player_model.custom != "" else ""])
	player.set_stats(player_model.style_id(), liv)  # (TSF STATS: its armour and movement; THE AIR DRAG TRIAL's drag, its shape's and its loadout's, used with the trial on)
	print(TsfStats.describe(player_model.style_id(), liv) + (" (trial ON)" if Game.aero_trial else " (trial off: as before)"))
	player_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player_model.visible = false
	if "--skeloverlay" in OS.get_cmdline_user_args():
		_skel_setup()
	world_root.add_child(player_model)
	LoadingScreen.sub("player model")
	_make_fp_ghost(liv)
	await LoadingScreen.breathe()

	var roster_wing: bool = (story_start.is_empty() or sortie_run) and not Training.is_sim(Game.mission_id) and not bool(mission_data.get("solo", false))
	PilotGen.plan_tsf(roster_wing)  # (the machines the AI pilots fly, before they're built)
	# The rest of the wing: other humans (and, on a client, the host's AI) are puppets driven by
	# network state; on the host, empty slots are flown by AI wingmen.
	for slot in range(1, Net.MAX_PILOTS + 1):
		if (not story_start.is_empty() and not sortie_run) or bool(mission_data.get("solo", false)):
			break  # a story mission brings its own flight; "solo": a test scene
		if slot == Net.my_slot:
			continue
		if slot > Net.FLIGHT and not Net.is_human(slot):
			continue  # (05-08 are humans' alone, WING SIZE 8: the AI fill only 01-04, list item 26)
		if Training.is_sim(Game.mission_id) and not Net.is_human(slot):
			continue  # the simulator: the humans in the lobby, each in their own pod, no AI wing
		if not Net.is_human(slot) and Game.ai_wing != null and not (slot in Game.ai_wing):
			continue  # this AI wingmate wasn't called in for the sortie
		if not Net.is_human(slot) and PvpMatch.wanted(mission_data):
			continue  # (PvP, list item 38: the humans alone, no AI wing; PvpMatch keeps Game.ai_wing [] while it lives)
		var col: Color = SLOT_COLOUR[slot]
		if Net.is_human(slot) or not Net.is_host():
			var rp := RemotePilot.new()
			rp.setup(slot, col, livery_for(slot))
			var at: Vector3 = start_at + slot_basis * slot_off(slot)
			if sortie_run:
				at = Story.start_of(mission_data, slot)[0]  # (on the pad beside the others)
			rp.pos = Vector3(at.x, Terrain.ground_top(at.x, at.z) + (0.0 if on_pad else 9.0), at.z)  # (ground_top: a carrier's deck, not the seabed)
			rp.position = rp.pos
			world_root.add_child(rp)
			Game.wing.append(rp)
			remotes[slot] = rp
		else:
			var off: Vector3 = slot_basis * (slot_off(slot) - slot_off(Net.my_slot))
			var wm := add_wingman(slot, "0%d" % slot, off, player.pos + off, col, livery_for(slot))
			wm.vel = player.vel
	_connect_net()
	JoinRun.begin(self)  # (the host's operation, if players can join it while it's flown)
	# A sortie that isn't a story flies the base's generated pilots in its AI slots (scripts/pilot_gen.gd).
	CharMemory.covers.clear()  # (who shoots Tank-class off you this sortie: their memory of it)
	CharMemory.rescues.clear()  # (who you save, who goes down)
	CharMemory.downs.clear()
	PilotGen.begin_sortie(self, roster_wing)
	LoadingScreen.sub("wingmen")
	await LoadingScreen.breathe()
	# The pilots' out-of-the-machine figures built ahead (Set4Figure.warm): an eject or a drag-out mid-fight no longer loads them.
	var looks: Array = [PilotFigure.look_of(player)]
	for w in Game.wing:
		looks.append(PilotFigure.look_of(w))
	Set4Figure.request(looks)  # (their models read from disk on a worker while the cockpit builds; warmed at the stage's end)
	LoadingScreen.sub("pilot figures requested")

	await LoadingScreen.step("cockpit and weapons", 0.48)
	sfx = Sfx.new()
	add_child(sfx)
	Game.sfx = sfx
	boom = ExplosionAudio.new()
	add_child(boom)
	Game.boom = boom
	var laser_audio := LaserAudio.new()
	add_child(laser_audio)
	Game.laser_audio = laser_audio
	var gun_audio := GunAudio.new()
	add_child(gun_audio)
	Game.gun_audio = gun_audio
	LoadingScreen.sub("audio")
	var chaff := XinbaMake.chaff()
	world_root.add_child(chaff)
	Game.chaff = chaff
	weapons = XinbaMake.weapons()
	weapons.pintle_load = String(my_livery().get("pintle", Livery.PINTLE_DEFAULT))  # (before _ready fits the guns)
	weapons.pylon_guns = Livery.pylon_guns(my_livery())  # (a mod's gun on a pylon: THE PYLON GUNS, list item 6)
	world_root.add_child(weapons)
	weapons.player = player
	weapons.sfx = sfx
	for snd in ["ar_shot", "rifle", "cannon", "ap_cannon"]:  # (the other machines' guns: their takes loaded now, not on the wing's first round mid-fight, a ~60 ms hitch: perf audit 2026-10-16)
		sfx.has(snd)
	weapons.ammo_low.connect(func():
		radio.event("ammo_low")
		_me("me_ammo", 60.0))
	Game.weapons = weapons
	weapons.manual_test = _manual_reload
	LoadingScreen.sub("weapons")
	await LoadingScreen.breathe()
	fp_arms = FpArms.new()
	fp_arms.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world_vp.add_child(fp_arms)
	fp_arms.set_pintle_load(weapons.pintle_load)
	if player_model != null:  # (the cockpit's arms in the machine's livery)
		fp_arms.set_palette(player_model.style_state.get("v3_P", {}), player_model.held_cols, player_model.armour_material((Livery.materials(player_model.livery)["lt"] as StandardMaterial3D).albedo_texture, true), player_model.style_state.get("v3_parts", {}), player_model)  # (the camo too: without it the armour was its bare white; the machine's own arm parts, FpArms.OWN_ARMS)
		if MechModel.is_v3(player_model.style):
			fp_arms.prewarm()  # (the fists, the cockpit sword and knife made now: the warm-up draws them once)
			fp_arms.mirror_pylons(player_model)  # (the pylon rails from the seat, as the machine's own)
	weapons.fp = fp_arms
	LoadingScreen.sub("fp arms")
	sword = SwordCqb.new(self)
	Game.sword = sword
	shield = XinbaMake.shield(self)
	LoadingScreen.sub("sword and shield")

	sensor_cam = Camera3D.new()
	sensor_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sensor_cam.fov = 66.0
	sensor_cam.near = 0.5
	sensor_cam.far = 24000.0
	world_vp.add_child(sensor_cam)
	sensor_cam.current = true
	chase_cam = Camera3D.new()
	chase_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	chase_cam.fov = 70.0
	chase_cam.near = 0.5
	chase_cam.far = 24000.0
	chase_cam.cull_mask = 1
	world_vp.add_child(chase_cam)
	weather = Weather.new()
	weather.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world_vp.add_child(weather)  # (render space: the rain wraps round the camera itself)
	weather.apply(Weather.parse(_weather_arg if _weather_arg != "" else mission_data.get("weather", "clear"), mission_data.get("time_of_day", "")), env, sun, terrain_view, [sensor_cam, chase_cam])
	LoadingScreen.sub("weather")
	mstyle = MissionStyle.new()  # (CLASSIC: nothing built; PAINTED: built on the first _apply_quality)
	world_vp.add_child(mstyle)
	mstyle.setup(env, terrain_view, weather, [sensor_cam, chase_cam])
	skystyle = SkyStyle.new()  # SKY STYLE (graphics layer 2: scripts/sky_style.gd)
	world_vp.add_child(skystyle)
	skystyle.setup(env, terrain_view, weather)
	LoadingScreen.sub("mission and sky style")

	# Two side sensors and a chin sensor looking down: small, sharing the world.
	var cams := [sensor_cam]
	var texes := [world_vp.get_texture()]
	for i in 3:
		var vp := SubViewport.new()
		vp.world_3d = world_vp.find_world_3d()
		vp.size = SIDE_RES if i < 2 else CHIN_RES
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # the cockpit renders them: 30 Hz, staggered
		vp.msaa_3d = Viewport.MSAA_DISABLED
		add_child(vp)
		sensor_vps.append(vp)
		var cam := Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.cull_mask = 1 | 2  # (the first-person arms too, layer 2: in COCKPIT VIEW CLASSIC the front screen past the main sensor's cone is the chin sensor's picture, and without them the guns were cut off there and the arms missing, looking up: NDIV-36)
		cam.fov = 64.0 if i < 2 else 100.0  # hull-fixed and wide enough to cover the whole chin screen
		cam.near = 0.5
		cam.far = 4000.0  # far formations, dust and props drop out (the main sensor keeps the 10+ km view)
		vp.add_child(cam)
		cam.current = true
		cams.append(cam)
		texes.append(vp.get_texture())
	cockpit = Cockpit.new()
	cockpit.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cockpit)
	cockpit.setup(cams, texes)
	LoadingScreen.sub("cockpit")
	await LoadingScreen.breathe()
	cockpit.fp_arms = fp_arms
	player.damaged.connect(cockpit.hit_ripple)  # (LORE cockpit: the picture ripples from where it was hit)
	player.shrugged.connect(cockpit.hit_ripple)
	player.knocked_down.connect(func(_why: String) -> void: cockpit.hit_ripple("torso", Cockpit.RIPPLE_FULL))
	weapons.cockpit = cockpit
	speed_fx = SpeedFx.new()  # air streaks, jet-wash, shadow, whooshes, FOV kick, screen smear
	world_vp.add_child(speed_fx)
	speed_fx.setup(self)
	LoadingScreen.sub("speed fx")
	footfalls = BetaFootfalls.new()  # the heavy BETA's footfalls, the ground shaking, their dust
	add_child(footfalls)
	footfalls.setup(cockpit, swarm, player)
	footfalls.dust = BetaDust.new()
	world_vp.add_child(footfalls.dust)
	var beta_shadows := BetaShadows.new()  # soft contact shadows under the BETA up close
	beta_shadows.swarm = swarm
	world_vp.add_child(beta_shadows)
	LoadingScreen.sub("footfalls, dust, shadows")

	radio = Radio.new()
	add_child(radio)
	Game.radio = radio

	audio = CockpitAudio.new()
	audio.p = player
	audio.lasers = lasers
	add_child(audio)
	boom.cockpit_audio = audio
	LoadingScreen.sub("radio and engine audio")
	await LoadingScreen.breathe()
	boom.jolt = _on_jolt  # camera kick + hull thump when the shockwave arrives
	Game.laser_audio.cockpit = cockpit
	Game.gun_audio.cockpit = cockpit
	Game.gun_audio.engine = audio
	weapons.fired.connect(Game.gun_audio.own_fired)
	weapons.fired.connect(audio.gun)
	weapons.fired.connect(func(cal: float) -> void:
		_chase_kick = minf(_chase_kick + 0.06 * cal * cal * (1.0 if cal < 1.5 else 3.0), 1.4)
		hud.ret_kick = minf(hud.ret_kick + (0.25 if cal < 1.5 else 0.8), 1.0)  # (the reticle blooms with each round)
		if player_model and weapons.last_slot == "arms":  # (only a hand gun's own round: not the pylon guns')
			player_model.fire_rifle(weapons.last_gun, cal < 1.5 and not Weapons.paint_mode(), MechModel.SLUG_KICK if cal >= 2.0 else clampf(float(weapons._own.get("kick", 1.0)), 0.0, MechModel.SLUG_KICK)))  # (the 120 mm: the kick, its own blast drawn by Weapons)  # the outside model's rifle that fired kicks and flashes too (a marker gun: no flash)
	radio.line_started.connect(func(_who: String) -> void: audio.duck(true))
	radio.line_ended.connect(audio.duck.bind(false))
	radio.line_started.connect(func(_who: String) -> void: footfalls.duck(true))  # (the BETA's close-up flesh sounds too)
	radio.line_ended.connect(footfalls.duck.bind(false))
	music = AudioStreamPlayer.new()
	var picks := ["res://audio/music/neverdieinvain2.mp3"]
	for n in ["NDIV-Battle1.mp3", "NDIV-Battle2.mp3", "NDIV-Battle3.mp3", "Phrygian_Assault.mp3"]:
		if ResourceLoader.exists("res://audio/lounge_music/" + n):
			picks.append("res://audio/lounge_music/" + n)
	var track := load(picks[randi() % picks.size()]) as AudioStreamMP3
	track.loop = true
	music.stream = track
	music.volume_db = MUSIC_DB
	music.bus = MyMusic.sortie_bus()  # ("Music": dips (partly) under a huge blast, ExplosionAudio.MUSIC_DUCK_SHARE; unheard from the start on another MUSIC CHANNEL)
	add_child(music)
	if shots_dir == "":
		music.play()
	radio.line_started.connect(func(_s): audio.squelch())
	radio.line_ended.connect(audio.squelch)
	LoadingScreen.sub("music")

	var layer := CanvasLayer.new()
	var layer_home: Node = self
	if cockpit.vr != null:
		layer_home = cockpit.vr.hud_vp  # (VR: the HUD's layer drawn onto the sheet in front of the eyes, scripts/vr_rig.gd)
	layer_home.add_child(layer)
	chase_view = TextureRect.new()
	chase_view.texture = world_vp.get_texture()
	chase_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	chase_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # (the screen's size, not the picture's: the picture is in real pixels, and at a HUD scale over 1 it was drawn that much too big, the machine in the corner and the aim off it; a player 2026-12-13)
	chase_view.stretch_mode = TextureRect.STRETCH_SCALE
	chase_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	chase_view.visible = false
	layer.add_child(chase_view)
	zoom = ZoomView.new()  # (under the HUD: the HUD's own reticle and readouts stay on top)
	zoom.setup(self, world_vp.find_world_3d(), layer)
	Game.zoom = zoom
	laser_cam = LaserCam.new()
	laser_cam.setup(self, world_vp.find_world_3d(), layer)
	pintle_cam = PintleCam.new()
	pintle_cam.setup(self, world_vp.find_world_3d(), layer)
	LoadingScreen.sub("zoom")
	anime = AnimeLook.new()  # (graphics page: ANIME LOOK; off: nothing in the world, nothing swapped)
	add_child(anime)
	var anime_cams: Array = [sensor_cam, chase_cam]
	for f in cockpit.feeds:
		anime_cams.append(f["cam"])
	anime.setup_world(world_vp, sun, env, anime_cams)
	var ck_lights := cockpit.find_children("*", "OmniLight3D", false, false)
	anime.setup_cockpit(cockpit, ck_lights[0] if ck_lights.size() > 0 else null)
	LoadingScreen.sub("anime look")
	var tw0 := Time.get_ticks_usec()
	var nw := Set4Figure.warm(looks)
	LogBatch.out("FIGURES warmed %d for %d pilots in %.0f ms" % [nw, looks.size(), (Time.get_ticks_usec() - tw0) / 1000.0])
	LoadingScreen.sub("pilot figures")
	await LoadingScreen.step("ground detail and farm fields", 0.55)
	while (GroundDetail.job_busy() or FarmItems.job_busy()) and LoadingScreen.active():
		await LoadingScreen.idle()  # (the worker still placing: the screen keeps drawing, the link serviced)
	_qsub("waiting for the workers")
	_apply_quality()
	await LoadingScreen.step("instruments and orders", 0.79)
	Game.prof_detail = _prof_detail
	Game.quality_changed.connect(_apply_quality)
	get_viewport().size_changed.connect(_apply_quality)
	hud = Hud.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.p = player
	hud.lasers = lasers
	hud.radio = radio
	hud.cockpit = cockpit
	hud.weapons = weapons
	hud.waypoint = _laser_centre()
	hud.world_cam = chase_cam
	weapons.view_cam = chase_cam  # (third person: the guns aim through its reticle)
	hud.marker = WaypointMarker.new()  # (the SPOT / NEAR holograms: under the world root, absolute positions)
	world_root.add_child(hud.marker)
	hud.flight_plan = FlightPlan.new()  # (the briefed route: a green ribbon in the world, a line on the minimap; story.gd feeds it)
	world_root.add_child(hud.flight_plan)
	ceil_holo = CeilingHolo.new()  # (the laser ceiling sheet: under the world root, absolute positions)
	ceil_holo.lasers = lasers
	ceil_holo.p = player
	world_root.add_child(ceil_holo)
	hud.ceil_holo = ceil_holo
	layer.add_child(hud)
	hud.tac = TacMap.new()  # Tab, held: the tactical map in the pilot's eyes (over the HUD, under the chat)
	hud.tac.hud = hud
	hud.tac.main = self
	hud.add_child(hud.tac)
	var hud_glitch := preload("res://scripts/hud_glitch.gd").new()  # (a hit's interference on the HUD too: AESTHETICS > HIT INTERFERENCE)
	add_child(hud_glitch)
	hud_glitch.setup(hud, cockpit)
	sys_voice = SysVoice.new()
	sys_voice.hud = hud
	add_child(sys_voice)
	Game.sys_voice = sys_voice
	flashlight = preload("res://scripts/flashlight.gd").new()  # (8: the TSF's flashlight)
	world_root.add_child(flashlight)
	flashlight.setup(self)
	formation = Formation.new(self)
	tsf_bodies = TsfBodies.new(self)
	formation.allowed = auto_name == "" or auto_name == "formation"  # never against an autopilot
	hud.formation = formation
	comms = Comms.new()  # typed datalink chat (Enter)
	comms.player = player
	comms.hud = hud
	layer.add_child(comms)
	terminal = TsfOsConsole.new()  # the TSF operating system's console (O)
	terminal.player = player
	terminal.weapons = weapons
	Weapons.TsfOs.boot(weapons)  # (the start-up settings: the hangar's OS tab)
	layer.add_child(terminal)
	terminal.closed.connect(func():
		if cockpit != null:
			cockpit.typing = false
		if cockpit != null and cockpit.dress != null:
			cockpit.dress.keyboard(false))
	terminal.typed.connect(func():
		if cockpit != null and cockpit.dress != null and not cockpit.lore:
			cockpit.dress.key_tap())
	for a in OS.get_cmdline_user_args():  # tests: --os-run=2:pylon lr burst|8:pylon auto on (seconds in, the line typed there, or T: the pylons out; each answer in the log)
		if a.begins_with("--os-run="):
			if not player.auto.has("fire"):
				player.auto["fire"] = false  # (the guns live, no trigger held)
			for c in a.substr(9).split("|"):
				get_tree().create_timer(float(c.get_slice(":", 0))).timeout.connect(_os_run.bind(c.get_slice(":", 1)))
	if "--terminal-test" in OS.get_cmdline_user_args() or "--terminal-test=kb" in OS.get_cmdline_user_args():  # tests: open, a command typed, at 3 s
		get_tree().create_timer(3.0).timeout.connect(func():
			_open_terminal()
			terminal.run("help")
			if "--terminal-test=kb" in OS.get_cmdline_user_args():
				terminal.modulate.a = 0.0)
	var radio_wheel := RadioWheel.new()  # 6: the RADIO WHEEL, WHO then WHAT (scripts/radio_wheel.gd); idle when closed
	layer.add_child(radio_wheel)
	radio_wheel.setup(self)
	pause_menu = PauseMenu.new()  # Esc menu and P (scripts/pause_menu.gd)
	pause_menu.setup(self, true)
	add_child(pause_menu)
	spectate = Spectate.new()
	add_child(spectate)
	spectate.setup(self)
	free_cam = FreeCam.new()
	add_child(free_cam)
	free_cam.setup(self)
	radio.line_started.connect(func(who: String) -> void:
		if not radio.current.is_empty():
			comms.add_radio(who, String(radio.current[2])))
	radio.over_started.connect(func(who: String, text: String) -> void:  # (heard over the top: logged too)
		audio.squelch()
		comms.add_radio(who, text))
	if Net.role != "solo":
		add_child(WatchFeed.new(self))  # the lounge's MISSION WATCH terminal (idle unless someone watches)

	Game.origin = Vector3(player.pos.x, 0, player.pos.z)
	world_root.position = -Game.origin
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2(Game.origin.x, Game.origin.z))
	if shots_dir == "" and not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		player.input_enabled = false
		if auto_name in ["brawl", "hover", "walk", "selfdestruct", "sdstay", "bailout", "strafe", "jumpctl", "pivot", "dtest", "reload", "crossload", "allies", "gunrun", "bump", "modes", "legs", "legsfront", "legsside", "hoverjets"]:
			# Start on foot, standing.
			player.set_noe(false)
			player.vel = Vector3.ZERO
			player.pos.y = Terrain.height(player.pos.x, player.pos.z)
			player.grounded = true
	last_resort = LastResort.new()
	add_child(last_resort)
	last_resort.setup(self)
	var breach_scene := BreachScene.new()  # the breach and drag-out, and its datalink inset
	add_child(breach_scene)
	breach_scene.setup(self)
	flight_recorder = FlightRecorder.new()  # the FLIGHT RECORDER: how each pilot went out (scripts/flight_recorder.gd)
	add_child(flight_recorder)
	flight_recorder.setup(self)
	var hatch_cam := HatchCam.new()  # downed: the EXT CAM on your own hatch, the screens dying, the hull torn open
	add_child(hatch_cam)
	hatch_cam.setup(self)
	var move_cam := MoveCam.new()  # a sword move from the cockpit: the EXT CAM feed bottom centre shows it from outside
	add_child(move_cam)
	move_cam.setup(self)
	var cockpit_death := CockpitDeath.new()  # your own self-destruct's flash, the cockpit crushed in on you, a Soldier-class in it
	add_child(cockpit_death)
	cockpit_death.setup(self)
	var soldier_in := SoldierInCam.new()  # a wingmate's: a Soldier-class squeezing into their cockpit, on their cockpit camera
	add_child(soldier_in)
	soldier_in.setup(self)
	# A mission's tank size ("propellant_capacity", percent of standard): the burn scales by it.
	player.burn_scale = 100.0 / maxf(float(mission_data.get("propellant_capacity", 100.0)), 1.0)
	player.invuln = "--invuln" in OS.get_cmdline_user_args()  # test runs only
	await LoadingScreen.step("the sortie plan and the radio", 0.8)
	if Training.is_sim(Game.mission_id):
		training = Training.new()
		add_child(training)
		training.setup(self)
		ceil_holo.training = training  # (its sim ceiling step drives the sheet too)
	elif mission_data.has("operation"):
		operation = Operation.new()
		add_child(operation)
		operation.setup(self, mission_data)
	elif not story_start.is_empty():
		# (radio orders: the flight takes them up once they've been said: scripts/order_pace.gd. Reset BEFORE the
		# story enters its first beat: reset after it, a first beat that gives a route order (a --beat skip, a
		# debug scene: LASERJAGD's exit_bomb) had its ticket wiped, never released, and the lead sat there for good)
		OrderPace.reset(self)
		story = Story.new()
		add_child(story)
		story.setup(self, mission_data)
		LoadingScreen.sub("story")
		if not Game.debug_flight and not story.sortie:
			Pilots.story_launched(_story_id())  # attempted (the debrief adds the result: _show_results)
	embark = Embark.new()
	add_child(embark)
	embark.setup(self)
	LoadingScreen.sub("embark")
	weapons.fired.connect(func(_cal: float) -> void: embark.last_combat = mission_t)
	cockpit.unit_label = "UNIT %02d" % Net.my_slot
	match _want_intro() if on_pad and not JoinRun.joining() else "":
		"board":
			embark.start_embark(false)
		"boot":
			embark.start_boot()
	if mission_data.has("pad_service") and on_pad:
		pad_service = PadService.new()  # the ground crew fuelling and arming the flight at the start (scripts/pad_service.gd)
		world_root.add_child(pad_service)
		pad_service.setup(self, mission_data["pad_service"])
	if story == null:
		OrderPace.reset(self)
	WeaponsOrder.begin(self, mission_data)  # the flight's WEAPONS HOLD / FREE (default free)
	if mission_data.has("allies_showcase"):
		showcase = AlliesShowcase.new()
		add_child(showcase)
		showcase.setup(self, mission_data)
	misconduct = Misconduct.new()
	add_child(misconduct)
	misconduct.setup(self)
	if DebugScenes.current != "":
		DebugScenes.attach(self)  # the debug scene's player state, wing, BETA and triggers
	preload("res://scripts/frame_marks.gd").begin(self, hud, story)  # (a freeze's report names the node after the HUD it stopped in)
	# Keep drawing the loading screen and servicing the link while cold
	# motion shaders finish. Warm starts and non-temporal modes skip this.
	while LoadingScreen.active() and preload("res://scripts/shader_notice.gd").preparing(self):
		await LoadingScreen.idle()
	LoadingScreen.finish()  # (the LOAD line; the screen fades once the mission has drawn a few frames)
	_building = false
	MeshLod.save_disk()  # (the LODs this load made, kept for the next session: written on a worker thread)
	if _reloaded and "--build-cache-test" in OS.get_cmdline_user_args():
		# (QA, with --reload-at: the second load of the same mission must find every deterministic build in the cache)
		var h := BuildCache.hits - _bc_hits0
		var m := BuildCache.misses - _bc_misses0
		LogBatch.out("BUILDCACHE SECOND LOAD %s: %d hits, %d misses" % ["PASS" if h >= 1 and m == 0 else "FAIL", h, m])
	if _loading:
		process_mode = Node.PROCESS_MODE_INHERIT
		if not _views_synced:  # (an intro's _sync_views has set it already: leave that)
			world_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_tree().multiplayer_poll = true


func _physics_process(dt: float) -> void:
	if player == null:
		return
	mission_t += dt
	Hitch.mission_t = mission_t
	if hud.results.is_empty():
		hud.mission_time = mission_t  # (THE LORE HUD's TIMER; the debrief stops it: _show_results)
	EventLog.frame_ticks += 1
	_stats_tick(dt)
	_wear_tick(dt)
	if _world_stop_at >= 0.0 and mission_t >= _world_stop_at:
		_stopped_tick(dt)
		return
	if not _wire_run.is_empty():
		_wire_run_tick(dt)
	if not _warp_herd.is_empty():
		_warp_herd_tick(dt)  # (tests: --warp-herd)
	if embark.holding():
		player.auto = {}  # boarding: the machine stands, nobody's at the controls
	elif not _real_keys.is_empty():
		_drive_real_keys()
	else:
		_autopilot()
	misconduct.pre_step()  # (locked out: nobody at the controls, the autopilots included)
	# HALF-RATE AI (--half-ai, a trial: Swarm.half_ai, docs/half_rate.md): the BETA, the army and the line's guns on the even
	# ticks, the AI wing and the mission on the odd ones, each with both ticks' time; everything else every tick.
	# (or by itself on a PC that has fallen behind: FrameGuard.half_auto)
	var half := (Swarm.half_ai or (FrameGuard.half_auto and FrameGuard.half_ok(self))) and Net.is_host() and training == null and showcase == null
	Swarm.half_on = half
	var odd := Engine.get_physics_frames() % 2 == 1
	var beta_tick := not half or not odd
	var wing_tick := not half or odd or (story != null and story.carrier != null and story.carrier.busy())
	var half_dt := dt * 2.0 if half else dt
	var t0 := Time.get_ticks_usec()
	formation.update(dt)
	WeaponsOrder.update(dt)
	var prop0 := player.propellant
	player.step(dt)
	if sword:
		var ts := Time.get_ticks_usec()
		sword.update(dt)
		_prof("sword", ts)  # (the CQB module: the blade's hits, the hands; --prof)
	if shield:
		shield.update(dt)  # (after the sword: the left hand's holster state is the shield's)
	if _proplog:
		_prop_modes_tick(dt, prop0)
	if player.phase == "mech":
		_props_collision()
		_prop_strikes()
		var tc := Time.get_ticks_usec()
		_beta_bodies(dt)
		_prof("collide", tc)
	_wrestle_tick(dt)
	last_resort.update(dt)
	_test_hooks()
	_prof("player", t0)
	t0 = Time.get_ticks_usec()
	if not remotes.is_empty():
		lasers.remote_eyes.clear()  # (the other players' machines spot Laser-class too)
		for k in remotes:
			if is_instance_valid(remotes[k]):
				lasers.remote_eyes.append(remotes[k].pos)
	if DebugScenes.inspect and not lasers.mute:
		lasers.mute = true  # (INSPECT: the Laser-class muted: no ceiling, sight or fire)
		lasers.charge = 0.0
	lasers.update_player(player, dt)
	_prof("lasers", t0)
	t0 = Time.get_ticks_usec()
	_ai_lod(dt)
	var wq := Hitch.ts()
	if pairs == null and Net.is_host():
		pairs = WingPairs.new(self)
	for wm in Game.wing:
		if wm is Wingman and after_action == null:  # (resolved by the after-action: out of the fight)
			var ld = story.leader_for(wm) if story != null else player
			wm.update(dt, pairs.lead_for(wm, ld) if pairs != null else ld, lasers)
	wq = Hitch.lap2("wing.all_updates", wq)
	if Net.is_host():
		pairs.tick(dt)  # (THE PAIRS: the second element's point, once a second its place)
		PodCarry.tick(self)  # (THE POD CARRY: pods in hands, set down, dropped: scripts/pod_carry.gd)
		WingWatch.tick(dt, self)  # (THE WATCHDOG: the AI wing doing something no pilot would, scripts/wing_watch.gd)
	else:
		PodCarry.client_tick(self)  # (a guest: no HAF with a pod in hand)
	Distress.tick(self, dt)  # (THE DISTRESS BEACONS: scripts/distress.gd)
	PodPickup.tick(self, dt)  # (THE POD PICKUP: I held by a landed pod, and its HUD line: scripts/pod_pickup.gd)
	GearGround.tick(self, dt)  # (WEAPONS ON THE GROUND: dropped, to be taken back up: scripts/gear_ground.gd)
	CityTraffic.hint(self)  # (THE CITY'S TRAFFIC: "I: GET IN" / the speed while driving)
	GroundRide.tick(self, dt)  # (THE RIDE HOME: a pilot on foot collected by a passing tank: scripts/ground_ride.gd)
	SupportCarry.tick(self, dt)  # (THE SUPPORT CARRY: wingmen hauling a TSF home, once the wing has moved: scripts/support_carry.gd)
	_wing_strikes()
	Hitch.lap2("wing.strikes", wq)
	_prof("wingmen", t0)
	t0 = Time.get_ticks_usec()
	_detail_smash()
	_prof("gdsmash", t0)
	t0 = Time.get_ticks_usec()
	tsf_bodies.update(dt)
	_prof("tsfbody", t0)
	t0 = Time.get_ticks_usec()
	if DebugScenes.inspect and swarm.speed_k != 0.0:
		swarm.set_speed_k(0.0)  # (INSPECT: the BETA frozen where they stand, no prey)
	if beta_tick:
		swarm.update(half_dt, _swarm_targets())
	else:
		swarm.glide_tick(dt)
	if beta_tick and Net.is_host() and props != null:
		var tfl := Hitch.ts()
		swarm.fell_trees(props)  # (the Destroyer-class flatten the trees in their way: bugs 2026-10-25 #2)
		Hitch.lap_s("swarm.trees", tfl)
	var wcam := world_vp.get_camera_3d()
	if beta_tick and wcam != null:
		var tcl := Hitch.ts()
		swarm.crowd_lod(wcam.global_position + Game.origin, half_dt)  # (CROWD LOD: the BETA's LOD ranges by how many are near)
		Hitch.lap_s("swarm.crowd", tcl)
	_prof("swarm", t0)
	t0 = Time.get_ticks_usec()
	if beta_tick:
		allies.update(half_dt)
	_prof("allies", t0)
	if beta_tick and Game.defences != null:
		t0 = Time.get_ticks_usec()
		Game.defences.tick(half_dt)
		_prof("defences", t0)
	t0 = Time.get_ticks_usec()
	Game.clingers.clear()
	for w in Game.wing:
		for pt in w.clinger_points():
			Game.clingers.append([w.slot if "slot" in w else int(w.callsign), pt])
	allies.clinger_points(Game.clingers)  # (and the ones on the buses, the trucks, the army's vehicles: report #8)
	_net_send(dt)
	_prof("net", t0)
	t0 = Time.get_ticks_usec()
	_latch_effects(dt)
	Hitch.lap_s("weap.latchfx", t0)
	weapons.update(dt)
	_prof("weapons", t0)
	t0 = Time.get_ticks_usec()
	Game.recenter(player.pos)
	if _descend_t >= 0.0 and mission_t - _descend_t >= DESCEND_DELAY:
		_descend_t = -1.0
		if lasers.level >= 3:
			_bark_t = mission_t
			# (on the ground, inside THE NEAR FIELD's kill range: "descend" is no use; the plain laser warning)
			radio.event("warning" if player.agl < 1.5 else "descend_now", true, true)
	if training != null:
		training.update(dt)
	elif not wing_tick:
		pass  # (--half-ai: the mission's other tick)
	elif story != null:
		hud.intercept = -1.0
		story.update(dt if half and not odd or story.carrier != null and story.carrier.busy() else half_dt)
	elif showcase != null:
		showcase.update(dt)
	else:
		_mission(half_dt)
		if operation != null:
			operation.update(half_dt)
	misconduct.update(dt)
	_prof("mission", t0)
	t0 = Time.get_ticks_usec()
	ceil_holo.update(dt)
	_prof("ceilholo", t0)
	t0 = Time.get_ticks_usec()
	radio.set_crisis(training == null and player.alive and (player.downed or player.pinned or player.phase != "mech" or last_resort.sd_t > 0.0
		or last_resort.doom_t > 0.0 or player.latched >= 4))
	radio.update(dt)
	OrderPace.update(self)
	_prof("radio", t0)
	t0 = Time.get_ticks_usec()
	flight_recorder.tick()
	_prof("recorder", t0)
	t0 = Time.get_ticks_usec()
	if _results_t > 0.0:
		_results_t -= dt
		if _results_t <= 0.0 and Net.is_host():
			var rows := _results_rows()
			Net.send_results(rows)
			_show_results(rows)
	if _signal_lost_t > 0.0:
		_signal_lost_t -= dt
		if _signal_lost_t <= 0.0 and training == null:
			radio.event("signal_lost_04", true)
	_prof("mission", t0)
	max_speed = maxf(max_speed, player.speed_kmh())


func _process(dt: float) -> void:
	if _float_probe_t < 0.0 and _float_probe_t > -2.0:
		_float_probe_t = -3.0
		for fa in OS.get_cmdline_user_args():
			if fa.begins_with("--float-probe"):
				_float_probe_t = float(fa.get_slice("=", 1)) if fa.contains("=") else 6.0
	if _float_probe_t >= 0.0 and mission_t >= _float_probe_t:
		_float_probe_t = -3.0
		FloatProbe.run(self)
		get_tree().quit()
	LogBatch.flush()
	if player == null:
		return
	if not _warmed:
		_warmed = true
		_warmup()
		if cockpit.body:
			_apply_view()  # (COCKPIT LAYOUT's trial, THE TSF'S OWN BODY: the machine shown from the seat from the first frame)
	if player.phase != _view_phase:
		_view_phase = player.phase
		_apply_view()  # (out of the machine: the arms and guns go, the machine you left is seen)
	MpView.tick(self)  # (VIEW IN MULTIPLAYER: the host's first or third person only)
	_prof_frame()
	if _prof_live:
		_live_frames += 1
	if not _bench.is_empty():
		_gfx_bench_tick()
	if _no_hud:
		hud.visible = false
		if _no_comms and comms is CanvasItem:
			comms.visible = false
	var t0 := Time.get_ticks_usec()
	var vp: PilotMech = spectate.view(dt)  # (the player, or dead in co-op: the living pilot we're watching)
	cockpit.update(dt, vp, lasers)
	_prof("cockpit", t0)
	t0 = Time.get_ticks_usec()
	zoom.update(dt)
	laser_cam.update(dt)
	pintle_cam.update(dt)
	sys_voice.update(dt, player)
	_prof("zoom", t0)
	t0 = Time.get_ticks_usec()
	speed_fx.update(dt)
	_prof("speedfx", t0)
	t0 = Time.get_ticks_usec()
	footfalls.update(dt)
	_prof("footfalls", t0)
	embark.update(dt)
	_prof_report(dt)
	var rp := player.render_pos()
	terrain_view.follow(free_cam.eye if free_cam.on else vp.render_pos())  # (world space, as vp.render_pos(): free_cam.render_pos() is render space, and follow() shifts it itself, so the free camera's fine rings sat 2x the origin off and the ground round it vanished away from the map's middle)
	weather.follow(free_cam.eye if free_cam.on else vp.pos, dt)  # (the free camera's own: under the drift's cavern roof, no rain in the shot)
	if weather.rain > 0.0:
		weather.set_view_velocity(vp.vel)
	cockpit.set_rain(weather.screen_rain, vp.vel.length())
	player_model.broken = player.broken_mask()
	player_model.pintles_out = weapons.use_pintles and player.phase == "mech" and not weapons.pylon_reloading()  # (the F-4's gun arms stow to reload: Weapons.PYLON_RELOAD_TIME)
	weapons.model = player_model
	weapons.drawn_at = rp  # (the guns are drawn here this frame: their rounds leave from them)
	player_model.unit_health = [player.part_ratio("l_jump"), player.part_ratio("r_jump")]
	for pn in MechModel.DAMAGE_PARTS:  # scorched, stripped paint where it's been hit (shaders/mech.gdshader)
		player_model.set_damage(pn, player.part_ratio(pn))
	if player.phase == "mech":
		player_model.position = rp
		# Knocked down, pinned or getting up: the model plays the fall / get-up itself on a
		# level basis (the pilot's own roll and pitch are the cockpit's view of it).
		player_model.down_lethal = player.downed
		player_model.fall_kind = player.fall_kind_now()  # (by cause: MechModel.DOWN_SEQ)
		player_model.fall_from = player.fall_from_model()
		player_model.fallen = player.downed or player.pinned
		var rb := player.render_basis()
		if player_model.down_active():
			var fw := Vector3(-rb.z.x, 0.0, -rb.z.z)
			if fw.length() > 0.01:  # (yaw only, laid along the slope it's lying on)
				rb = MechModel.ground_basis(atan2(-fw.x, -fw.z), Terrain.normal(rp.x, rp.z), player_model.lie_weight())
		else:
			player_model.position = player.render_origin()  # (rolled about the cockpit, not the feet)
		player_model.basis = rb
		player_model.lean_comp = Basis.IDENTITY
		if player.ff_lean.length_squared() > 0.00001 and not player_model.down_active():
			# (JUMP MODE STYLE FOREFRONT: drawn leant into its push about the chest, FF_LEAN_PIVOT up; the physics frame,
			# the cockpit and the chase camera's frame stay level: PilotMech._ff_lean_step)
			player_model.lean_comp = Basis.from_euler(Vector3(player.ff_lean.x, 0.0, player.ff_lean.y))
			var lb := rb * player_model.lean_comp
			player_model.position += rb * FF_LEAN_PIVOT - lb * FF_LEAN_PIVOT
			player_model.basis = lb
		if player_model.sword_act == "drill" or player_model.sword_act == "saw":  # (NOE's drill / buzzsaw: the model turned, SwordMoves.spin_xf)
			player_model.transform = Transform3D(rb, player_model.position) * SwordMoves.spin_xf(player_model)
		elif not player_model.down_active():  # (a ground sword move: the hips' turn is the model's, the hull and camera stay on the aim)
			var gx := SwordMoves.model_xf(player_model)
			if gx != Transform3D.IDENTITY:
				player_model.transform = player_model.transform * gx
		player_model.stance = player.stance
		player_model.haf = move_toward(player_model.haf, 1.0 if player.haf else 0.0, dt * 1.5)
		player_model.throttle = player.throttle
		player_model.spin_k = player.spin_burn()  # (the pivot's / spin's opposed burn)
		player_model.burn_k = player.ff_burn  # (JUMP MODE STYLE FOREFRONT: the hard burn's long flame)
		player_model.skim_k = player.ff_skim  # (and Shift's: as long, yellower)
		player_model.stride = player.stride
		player_model.run_mode = not (player.walk_slow or player.shield_blocking)  # (out of walk mode the hips turn to the travel from the first step; blocking holds it to the walk's speed, so the walk's steps too: the Developer 2026-12-04, "when blocking its walk speed but is playing the run animation and appears floaty")
		player_model.sliding = player.skidding
		SlideMarks.feed(player, player_model, player.skidding and player.grounded, player.vel)
		if player.skidding and player.grounded and Engine.get_process_frames() % SLIDE_DIRT_EVERY == 0:
			# (the landing slide ploughs the ground: the Developer 2026-10-19, "add a visual like dirt being kicked up":
			# clods, grit and a low dust from each braced foot, thrown on along the slide)
			var hv := Vector3(player.vel.x, 0.0, player.vel.z)
			var k := clampf((hv.length() - PilotMech.RUN_SPEED) / 30.0, 0.35, 1.0)
			# (the Developer's note 2026-11-19, "a trail appearing next to my drag trail, rocky one ... not under my feet": the
			# feet's place is the render's, the world's is origin more (SlideMarks.feed's way); and the clods were thrown on at up
			# to 16 m/s, landing 25-30 m out ahead of where the slide stopped and lying there half a minute, a stony line of
			# their own: now kicked up and a little on, landing by the furrows, and smaller, grit and clods not rocks)
			for f: Node3D in player_model.feet:
				var fp := f.global_position + Game.origin
				Game.gore.rubble(Vector3(fp.x, Terrain.height(fp.x, fp.z), fp.z), 0.7 + 0.8 * k, SLIDE_DIRT_COL, hv * SLIDE_DIRT_THROW)
		cockpit.model = player_model  # (its walk bob and footfalls: Cockpit)
		if _foot_log and mission_t >= _foot_log_t:
			_foot_log_t = mission_t + 0.5
			_log_feet()
		player_model.thrust_dir = player.thrust_local
		# A forward dash's counter-burn also has positive local Z. Keep the original dash, spin and dive effects.
		player_model.brake_sure = true
		player_model.brake_excluded = player.retro_burn or player.pivot_t >= 0.0 or (player.hd_phase != HardDash.PHASE_NONE and player.hd_k != HardDash.K_BACK)
		player_model.grounded = player.grounded and (not player.hover or player.skidding) and not player.noe  # (skidding: the Forefront style's skate on its feet, the Developer 2026-11-17 "legs ... dangling ... surface skating": on the legs' skim stance)
		player_model.legs_air = player._leg_air and not player.jets_lit and not player.hover and not player.noe  # (a legs-only jump: no plumes, no wash)
		player_model.units_dead = player.units_cut  # (C C: the units cut, falling: no plume, no retro at all)
		player_model.crouch = player.hop_crouch
		var vd_on := player.hd_vert and (player.hd_phase == HardDash.PHASE_WIND or player.hd_phase == HardDash.PHASE_BURN or (player.hd_phase == HardDash.PHASE_BRAKE and player.hd_k == HardDash.K_DOWN))
		player_model.vdash = (1.0 if player.hd_k == HardDash.K_UP else -1.0) if vd_on else 0.0  # (the vertical dash's legs: MechModel.VDASH_*)
		player_model.brace_n = player.brace_normal()  # (THE LATCH: the feet on the wall)
		if PilotMech._hd_log_on and player.wl_t >= 0.0 and player.wl_t < 0.25 and _brace_gap_seen != player.wl_count:
			_brace_gap_seen = player.wl_count
			LogBatch.out("LATCH feet: soles %.2f / %.2f m off the surface; kind %d lead %d; least clear of it %.2f m; units to legs %.2f m (%s)" % [player_model.brace_gap(0), player_model.brace_gap(1), player_model._brace_kind, player_model._brace_lead, player_model.brace_clear(), player_model.brace_unit_leg(), player_model.brace_near])
			player.wl_log.append({"ev": "feet", "l": player_model.brace_gap(0), "r": player_model.brace_gap(1)})
		player_model.aim = player.blade_aim()  # (the view's aim and the blade cursor's offset on it)
		if weapons.chase_aim() and weapons._aim_point != Vector3.ZERO:
			# (third person: the guns' point is traced from the chase camera (Weapons.aim_from), off the cockpit's line: the
			# machine, and the pintle barrels it lays (their rounds held within 3 deg of the barrel: Weapons._on_bore), on the
			# point itself, from between the pintles when they're out, else from the cockpit)
			var src := player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)
			if weapons.use_pintles and player_model.is_inside_tree():
				src = (player_model.pintle_muzzle(0) + player_model.pintle_muzzle(1)) * 0.5 + Game.origin
			var al := player.basis().inverse() * (weapons._aim_point - src).normalized()
			player_model.aim = Vector2(asin(clampf(al.y, -1.0, 1.0)), atan2(-al.x, -al.z))
	else:
		# The abandoned machine stays where it was left (and is seen: the ejected pod's camera looks back at it).
		player_model.visible = true
		player_model.position = player.mech_pos
		player_model.basis = player.mech_basis
		player_model.throttle = 0.0
		player_model.thrust_dir = Vector3.ZERO
	# (the cockpit's sword once the machine's been put where it's drawn THIS frame: before, it read the last frame's place while
	# the cockpit's arms follow this one, a frame's travel apart, the blade sliding to and fro in the fists at speed, the Developer
	# 2026-11-16: "swords feel like they are wobbling like mad sometimes during flight")
	if sword != null and fp_arms != null:
		var tsf := Time.get_ticks_usec()
		_sword_fp()
		if cockpit.vr != null:
			cockpit.vr.swords.fp(fp_arms)
		_prof("swordfp", tsf)
	if _force_chase and not chase and not cinema and not _outside and mission_t > 0.05:
		_toggle_chase()  # (--trcam, --zonecam(s), --bldcam ... without an autopilot (a story mission's debug scene: the evacuation
		# watched from outside, the Developer 2026-11-04 "Add an outside cam"): _autopilot_steer's own switch never runs)
	if cam_hold:
		pass  # (a capture camera has the chase camera this frame: front_life's --frontcam / --streamcam)
	elif cinema:
		embark.camera(dt, chase_cam)
	elif _outside:
		last_resort.camera(dt, chase_cam)
	elif chase and spectate.active:
		spectate.outside(chase_cam, dt)  # (F3 / F4 while spectating: the pilot we're with, not our own wreck)
	elif chase:
		if player.phase == "mech":  # (frame the machine's middle as drawn: rolled about its cockpit, it doesn't swing round its feet)
			rp += player.render_origin() - rp + (player.render_basis() * Vector3(0, 8, 0) - Vector3(0, 8, 0)) * player.pivot_w
		var sh_on := not _chase_side and not _chase_front  # (THIRD PERSON QOL: the rear and the high view)
		_chase_sh_s = lerpf(_chase_sh_s, _chase_sh * CHASE_SHOULDER * (1.25 if _chase_high else 1.0) if sh_on else 0.0, 1.0 - exp(-5.0 * dt))
		_chase_zoom_s = lerpf(_chase_zoom_s, _chase_zoom if sh_on else 1.0, 1.0 - exp(-8.0 * dt))
		var off := Vector3(-44, 9, 0) if _chase_side else (Vector3(0, 5, -30) if _chase_front else (CHASE_HIGH if _chase_high else Vector3(0, 9, 34)))  # (the side: the left, a little further out, the whole machine and its blade in the frame)
		var lk: Vector2 = cockpit.look if sh_on else Vector2.ZERO
		if sh_on:
			off = Vector3(_chase_sh_s, off.y, off.z) * _chase_zoom_s
			if lk.length() > 0.001:  # (V: swung round the machine)
				off = Basis(Vector3.UP, lk.x) * (Basis(Vector3.RIGHT, clampf(lk.y * 0.6, -0.5, 0.6)) * off)
		var cam_b := player.cam_basis()  # (THE BARREL ROLL's turn out: the camera holds still while the hull rolls)
		var back := cam_b * off
		chase_cam.global_position = Game.to_render(rp) + Vector3(back.x, maxf(back.y, 6.0), back.z)
		if SeawallSite.hangar and SeawallHangar.inside(player.pos):
			# (THE SEAWALL's box hangar: the view kept inside its walls and under its roof, not behind the back wall)
			chase_cam.global_position = Game.to_render(SeawallHangar.cam_fix(rp + Vector3(back.x, maxf(back.y, 6.0), back.z), player.pos))
		elif Terrain.interior != null and player.phase == "mech":
			# (in a Hive: drawn in at once to this side of the rock, let out again gently)
			var mid := rp + Vector3(0, 8, 0)
			var full := rp + Vector3(back.x, maxf(back.y, 6.0), back.z)
			var len_full := mid.distance_to(full)
			_chase_in = minf(mid.distance_to(Terrain.cam_fix(mid, full)), _chase_in + 30.0 * dt)
			if _chase_in < len_full:
				chase_cam.global_position = Game.to_render(mid + (full - mid) / len_full * _chase_in)
		var aim_at := cam_b * (CHASE_HIGH_AIM + Vector3(_chase_sh_s, 0, 0)) if _chase_high else Vector3(0, 8, 0) + cam_b * Vector3(_chase_sh_s, 0, 0)  # (looking straight ahead from the shoulder: the far aim in the middle, the machine off to the side)
		aim_at = aim_at.lerp(Vector3(0, 8, 0), smoothstep(0.0, 0.5, lk.length()))  # (swung round: on the machine)
		chase_cam.look_at(Game.to_render(rp) + aim_at)
		if _chase_high:
			# (THE HIGH VIEW'S TILT, Ariesyris's report 2026-12-19: it looks 20 deg down whatever the aim, so the reticle left the top of
			# the picture past 14 deg up, of the guns' 30. It tips up with an aim above level, its place kept, so the guns' line is too)
			var ad := chase_cam.global_basis.inverse() * (cam_b * (Basis(Vector3.RIGHT, player.aim_pitch) * Vector3.FORWARD))
			var up := clampf(atan2(ad.y, -ad.z) - CHASE_HIGH_DOWN, 0.0, CHASE_TILT_MAX)
			chase_cam.rotate_object_local(Vector3.RIGHT, CHASE_TILT * up * up / (up + CHASE_TILT_EASE) * (1.0 - smoothstep(0.0, 0.5, lk.length())))
		_latch_chase(rp, dt)
		speed_fx.chase_extra(chase_cam, dt)  # (SPEED FX: banks with the machine, buffets low and fast)
		if _chase_kick > 0.001:  # (the guns' blast through the chase camera: a shudder per round, 2026-10-16)
			_chase_kick = maxf(_chase_kick - dt * 6.0, 0.0)
			var ck: float = _chase_kick * Game.settings.shake
			chase_cam.global_position += chase_cam.global_basis * Vector3(randf_range(-0.45, 0.45) * ck, randf_range(-0.3, 0.45) * ck, 0.6 * ck)
			chase_cam.rotate_object_local(Vector3.RIGHT, randf_range(-0.006, 0.01) * ck)
		_chase_tr = maxf(_chase_tr - dt * 0.8, cockpit.trauma)  # (the cockpit's jolts, eased: a footfall's lasts a moment, not a frame)
		var tk: float = sqrt(_chase_tr) * Game.settings.shake if player.alive else 0.0
		if tk > 0.002:  # (the footfalls, the landings, the hits: a slight shake, the cockpit's much gentler)
			var tn := mission_t * 9.0
			var sv := Vector3(sin(tn * 1.7) + 0.5 * sin(tn * 4.3), 1.2 * sin(tn * 2.3 + 1.0) + 0.4 * sin(tn * 5.9), 0.0)
			chase_cam.global_position += chase_cam.global_basis * sv * CHASE_SHAKE_M * tk * 0.6
			chase_cam.rotate_object_local(Vector3.RIGHT, sin(tn * 3.1 + 2.0) * CHASE_SHAKE_ROT * tk)
			chase_cam.rotate_object_local(Vector3.FORWARD, sin(tn * 2.7) * CHASE_SHAKE_ROT * 0.6 * tk)
		if _side_cam:  # tests: the front-left quarter, to see the arms and hip racks
			chase_cam.global_position = Game.to_render(rp) + player.render_basis() * (Vector3(15, 4, -11) if _side_right else Vector3(-24, 11, -20))
			chase_cam.look_at(Game.to_render(rp) + Vector3(0, 7, 0))
			if "--hatchcam" in OS.get_cmdline_user_args():  # tests: close on the chest hatch and the lift
				chase_cam.global_position = Game.to_render(rp) + player.render_basis() * Vector3(-8, 15, -13)
				chase_cam.look_at(Game.to_render(rp) + player.render_basis() * Vector3(0, 11.5, -2.5))
		if _brace_cam != "" and player.brace_normal() != Vector3.ZERO:  # tests: --bracecam=front|side: THE LATCH's feet on the surface, close
			var bnh := Vector3(player.wl_n.x, 0.0, player.wl_n.z).normalized()
			var bat := Game.to_render(rp) + Vector3(0, 10, 0)
			var bsd := bnh.cross(Vector3.UP)
			chase_cam.global_position = bat + {"front": bnh * 12.0 + bsd * 11.0 + Vector3(0, 3, 0), "side": bnh * 4.0 + bsd * 18.0 + Vector3(0, 2, 0), "back": bnh * 14.0 - bsd * 3.0 + Vector3(0, 4, 0), "nose": player.flat_forward() * 16.0 + bnh * 11.0 + Vector3(0, 3, 0), "tail": -player.flat_forward() * 16.0 + bnh * 11.0 + Vector3(0, 3, 0)}.get(_brace_cam, bnh * 15.0)
			chase_cam.look_at(bat)
		if _sole_log:  # tests: --solelog: each foot's sole in the world every frame (the walk's foot slide: 2026-10-17)
			var fl := "FOOT %.3f" % mission_t
			for fi in 2:
				var fp: Vector3 = player_model.feet[fi].global_position + Game.origin
				fl += " %.3f %.3f %.3f" % [fp.x, fp.y - Terrain.height(fp.x, fp.z), fp.z]
			print(fl)
		if _chew_cam > 0.0:  # --chewcam: round the chest, slowly, a little above
			var ca := mission_t * 0.25 + 2.4 if _chew_cam_a == INF else PI + deg_to_rad(_chew_cam_a)
			var cb := player.render_basis()
			chase_cam.global_position = Game.to_render(rp) + cb * Vector3(-sin(ca) * _chew_cam, _chew_cam_h, cos(ca) * _chew_cam)
			var look_y := 8.5
			for arg in OS.get_cmdline_user_args():  # (--chewlook=<m>: look at that height instead, e.g. the pylons)
				if arg.begins_with("--chewlook="):
					look_y = float(arg.get_slice("=", 1))
			chase_cam.look_at(Game.to_render(rp) + cb * Vector3(0, look_y, 0))
			chase_cam.fov = 50.0
			hud.visible = false
		if _pyl_cam.size() == 4 and player_model.style_state.has("v3_t87"):  # --pylcam: close on a pylon gun's clamp
			var pys: Array = player_model.style_state["v3_t87"]
			var pyi := int(_pyl_cam[0])
			if pyi < pys.size() and pys[pyi] != null:
				var pc: Vector3 = (pys[pyi] as Node3D).global_transform * Vector3(0, -0.4, 0)
				var pb := player.render_basis()
				var paz := deg_to_rad(_pyl_cam[2])
				var pel := deg_to_rad(_pyl_cam[3])
				chase_cam.global_position = pc + pb * (Vector3(-sin(paz) * cos(pel), sin(pel), -cos(paz) * cos(pel)) * float(_pyl_cam[1]))
				chase_cam.look_at(pc, pb * Vector3.UP)
				chase_cam.fov = 30.0
				hud.visible = false
		if _arm_cam == 2:  # --armcam=B: just behind the shoulders, both rifles (which way each one's cases fly)
			var hb := player.render_basis()
			chase_cam.global_position = Game.to_render(rp) + hb * Vector3(0, 21, 11)
			chase_cam.look_at(Game.to_render(rp) + hb * Vector3(0, 9.5, -4))
			chase_cam.fov = 55.0
		elif _arm_cam >= 0:
			var pt: Array = player_model.rifle_port(_arm_cam)
			var mz := player_model.rifle_muzzle(_arm_cam)
			chase_cam.global_position = (pt[0] as Vector3) + (pt[1] as Vector3) * 9.0 + Vector3(0, 2.5, 0) - (pt[2] as Vector3) * 1.0
			chase_cam.look_at((pt[0] as Vector3).lerp(mz, 0.6) + (pt[1] as Vector3) * 1.5)
			chase_cam.fov = 60.0
		if _beta_cam != "":
			_beta_camera()
		if _qcam > 0.0:
			_qcam_frame()
		if not _zone_cams.is_empty():
			var zci := clampi(int(mission_t / _zone_cams_every), 0, _zone_cams.size() - 1)
			if _zone_cam != _zone_cams[zci]:
				LogBatch.out("ZONECAM %d at t=%.1f: %s" % [zci, mission_t, _zone_cams[zci]])
			_zone_cam = _zone_cams[zci]
		if _zone_cam.size() >= 6:
			var zo := Vector3(player.pos.x, 0, player.pos.z) if _zone_cam.size() >= 7 and _zone_cam[6] > 0.5 else Vector3.ZERO
			if _zone_cam.size() >= 7 and _zone_cam[6] > 2.5:  # (7th value 3: world x / z, the heights over the ground at the look-at point)
				zo = Vector3(0, Terrain.height(_zone_cam[3], _zone_cam[5]), 0)
			elif _zone_cam.size() >= 7 and _zone_cam[6] > 1.5:  # (7th value 2: the heights over the ground at the player too)
				zo.y = Terrain.height(player.pos.x, player.pos.z)
			chase_cam.global_position = Game.to_render(zo + Vector3(_zone_cam[0], _zone_cam[1], _zone_cam[2]))
			chase_cam.look_at(Game.to_render(zo + Vector3(_zone_cam[3], _zone_cam[4], _zone_cam[5])))
			chase_cam.fov = 60.0
			hud.visible = false
			if comms is CanvasItem:
				comms.visible = false
		if _bld_shot.size() >= 4 and _bld_cam.is_empty():
			_bld_cam = _bld_shot_cam()
		if _bld_cam.size() >= 6:
			var ca := Vector3(_bld_cam[0], 0, _bld_cam[1])
			var cb := Vector3(_bld_cam[3], 0, _bld_cam[4])
			var ha := _bld_cam[2]
			var hb := _bld_cam[5]
			if _bld_cam.size() >= 7 and _bld_cam[6] > 0.0:
				var k := clampf(mission_t / _bld_cam[6], 0.0, 1.0)
				var cp := ca.lerp(cb, k)
				var la := cp + (cb - ca).normalized() * 250.0
				ca = Vector3(cp.x, Terrain.height(cp.x, cp.z) + lerpf(ha, hb, k), cp.z)
				cb = Vector3(la.x, Terrain.height(la.x, la.z), la.z)
			else:
				ca.y = Terrain.height(ca.x, ca.z) + ha
				cb.y = Terrain.height(cb.x, cb.z) + hb
			chase_cam.global_position = Game.to_render(ca)
			chase_cam.look_at(Game.to_render(cb))
			chase_cam.fov = 60.0
			hud.visible = false
			if comms is CanvasItem:
				comms.visible = false
		if _ap_cam and _ap_tp != Vector3.ZERO:
			# --apcam: off to the side of the slugs' line, near the column it's going down.
			var line := Vector3(_ap_tp.x - player.pos.x, 0, _ap_tp.z - player.pos.z).normalized()
			var side := Vector3(-line.z, 0, line.x)
			var cp := _ap_tp - line * 30.0 + side * 38.0
			cp.y = Terrain.height(cp.x, cp.z) + 9.0
			chase_cam.global_position = Game.to_render(cp)
			chase_cam.look_at(Game.to_render(_ap_tp + line * 6.0 + Vector3(0, 1, 0)))
			chase_cam.fov = 62.0
			hud.visible = false
		if _form_cam:  # (the formation lock: your slot in the flight)
			var fb := Basis(Vector3.UP, player.yaw)
			chase_cam.global_position = Game.to_render(rp) + fb * Vector3(0, 55, 95)
			chase_cam.look_at(Game.to_render(rp) + fb * Vector3(0, 0, -120))
			chase_cam.fov = 70.0
		if _blow_cam and story != null and not story.blow_view.is_empty() and mission_t - float(story.blow_view["t"]) < 1.5:
			# --blowcam: side on to a scripted Grappler-class blow (Story._blow_start), a picture every 0.3 s.
			var bw: Vector3 = story.blow_view["wm"]
			var bc: Vector3 = story.blow_view["c"]
			var mid := (bw + bc) * 0.5
			var across := Vector3(bc.x - bw.x, 0, bc.z - bw.z).normalized().cross(Vector3.UP)
			var eye := mid + across * 48.0
			eye.y = maxf(Terrain.height(eye.x, eye.z), mid.y) + 12.0
			chase_cam.global_position = Game.to_render(eye)
			chase_cam.look_at(Game.to_render(mid + Vector3(0, 8, 0)))
			chase_cam.fov = 55.0
			if mission_t >= _blow_shot_t:
				_blow_shot_t = mission_t + 0.3
				shot_times.push_front(mission_t)
		if _arc_cam > 0 and _wingman(_arc_cam) != null:
			var aw: Wingman = _wingman(_arc_cam)
			var ab := Basis(Vector3.UP, aw.yaw)
			var ap := aw.global_position  # (as drawn: interpolated)
			chase_cam.global_position = ap + ab * Vector3(-16, 11, 26)  # off its left quarter, behind and above
			chase_cam.look_at(ap + ab * Vector3(12, 3, -60))
			chase_cam.fov = 62.0
			hud.visible = false
		if _follow_cam.size() == 5 and player != null:
			# (tests, --followcam=right,fwd,up,look_up,fov: a camera riding with the machine at that offset in the facing it started
			# with (its own turns seen), looking at it look_up m over its feet, no HUD: the ground sword style's front / side / back shots)
			if _follow_yaw == INF:
				_follow_yaw = player.yaw
			var fb := Basis(Vector3.UP, _follow_yaw)
			var pp := Game.to_render(Vector3(player.pos.x, Terrain.height(player.pos.x, player.pos.z), player.pos.z))
			chase_cam.global_position = pp + fb * Vector3(_follow_cam[0], _follow_cam[2], -_follow_cam[1])
			chase_cam.look_at(pp + Vector3(0, _follow_cam[3], 0))
			chase_cam.fov = _follow_cam[4]
			hud.visible = false
		if _fix_cam.size() == 7 or _fix_cam.size() == 8:
			# (tests, --fixcam=x,z,up,tx,tz,tup,fov: a camera held on one spot looking at another, m over the ground at
			# each, no HUD: THE AL SHELLS' sky over the Laser-class, THE LINE POSTS from behind the trench)
			# (an eighth value, 1: up and tup are heights in the world, not over the ground: a spot under a roof or off a cliff,
			# THE SEAWALL's hangar mouth; and a camera moved a centimetre for a z-fighting check)
			var fix_abs: bool = _fix_cam.size() == 8 and float(_fix_cam[7]) > 0.5
			var fe := Vector3(_fix_cam[0], (0.0 if fix_abs else Terrain.height(_fix_cam[0], _fix_cam[1])) + _fix_cam[2], _fix_cam[1])
			var ft := Vector3(_fix_cam[3], (0.0 if fix_abs else Terrain.height(_fix_cam[3], _fix_cam[4])) + _fix_cam[5], _fix_cam[4])
			chase_cam.global_position = Game.to_render(fe)
			chase_cam.look_at(Game.to_render(ft))
			chase_cam.fov = _fix_cam[6]
			hud.visible = false
			player_model.visible = player.pos.distance_to(fe) > 30.0
		if tube_cam and chase and not cinema and _fix_cam.is_empty():
			# (THE TUBE'S VIEW, the Developer's playtest 2026-11-21: "f4 here is a disaster, need a special third person mode": the
			# chase camera jammed into the 13 m bore's wall and faded the machine out; held instead down the bore's middle, 30 m
			# behind and 13 m up under the crown, looking on down the rail past the machine)
			var tf: Vector3 = player.flat_forward()
			var pp := player_model.global_position
			chase_cam.global_position = pp - tf * 30.0 + Vector3(0, 13, 0)
			chase_cam.look_at(pp + tf * 40.0 + Vector3(0, 7, 0))
			chase_cam.fov = 70.0
			player_model.visible = true
		if not _tr_cam.is_empty():
			_trailer_cam(dt)
		if _hide_me or (not _tr_cam.is_empty() and not _tr_show_me):
			player_model.visible = false
		if _evac_cam != "" and story != null and story.ss != null and story.ss.evac != null:
			# (tests, --evaccam=muster|lot|road|ships|crowd|convoy: REFUGEE EXTRACTION's town from a slow orbit, no HUD; crowd: low over a crowd walking in; convoy: the one the flight is defending, else the first on the road)
			var ev = story.ss.evac
			var at: Vector3 = {"lot": ev.lot, "road": ev.routes.get("main", PackedVector3Array([ev.lot]))[mini(2, ev.routes.get("main", PackedVector3Array([ev.lot])).size() - 1)],
				"ships": ev.ships[0]["pos"] if not ev.ships.is_empty() else ev.muster}.get(_evac_cam, ev.muster)
			var ang := mission_t * 0.05
			var orbit := 150.0
			var up := 55.0
			if _evac_cam == "convoy":
				# (the convoy the flight's defending (evac.gd's convoy defence), else the first on the road)
				at = story.points.get("evac_convoy", ev.lot) if not story.detour.is_empty() else ev.lot
				if story.detour.is_empty():
					for cv in ev.convoys:
						if String(cv["state"]) == "road" and ev._lead_of(cv) != null:
							at = ev._lead_of(cv).pos
							break
				orbit = 110.0
				up = 45.0
			if _evac_cam == "crowd":
				# (the crowd walking to the square that's furthest along its way: low, close, down its street)
				for c in ev.clumps:
					if String(c["state"]) in ["walk", "flee"]:
						at = c["pos"]
				orbit = 60.0
				up = 22.0
			if _evac_ov != Vector3.ZERO:  # (trailer v6: --evaccam-at=<orbit m>,<up m>[,<fov>]: closer in)
				orbit = _evac_ov.x
				up = _evac_ov.y
			var eye := at + Vector3(cos(ang) * orbit, 0, sin(ang) * orbit)
			eye.y = Terrain.height(eye.x, eye.z) + up
			chase_cam.global_position = Game.to_render(eye)
			chase_cam.look_at(Game.to_render(at + Vector3(0, 3, 0)))
			chase_cam.fov = _evac_ov.z if _evac_ov.z > 0.0 else 55.0
			hud.visible = false
			if comms is CanvasItem and _evac_ov != Vector3.ZERO:
				comms.visible = false
		if _wing_cam and _flight_cam and not (_qcam > 0.0 and mission_t >= _qcam_from):
			# (--wingcam=flight: behind and above the AI flight's middle, along its way: the wing in formation)
			var cen := Vector3.ZERO
			var fv := Vector3.ZERO
			var fn := 0
			for w in Game.wing:
				if w is Wingman and w.alive and w.phase == "mech":
					cen += w.pos
					fv += w.vel
					fn += 1
			if fn > 0:
				cen /= fn
				fv = Vector3(fv.x, 0.0, fv.z) / fn
				var fdir := fv.normalized() if fv.length() > 5.0 else Vector3(-sin(player.yaw), 0, -cos(player.yaw))
				_flight_dir = _flight_dir.lerp(fdir, minf(dt * 1.5, 1.0)).normalized() if _flight_dir != Vector3.ZERO else fdir
				var eye := cen - _flight_dir * 190.0
				eye.y = maxf(cen.y, Terrain.height(eye.x, eye.z)) + 70.0
				chase_cam.global_position = Game.to_render(eye)
				chase_cam.look_at(Game.to_render(cen + _flight_dir * 60.0))
				chase_cam.fov = 55.0
		elif _wing_cam and not (_qcam > 0.0 and mission_t >= _qcam_from):
			var yb := Basis(Vector3.UP, player.yaw)
			chase_cam.global_position = Game.to_render(rp) + yb * Vector3(20, 22, -45)  # ahead, looking back down the formation
			chase_cam.look_at(Game.to_render(rp) + yb * Vector3(-15, 4, 90))
			chase_cam.fov = 50.0
	# Music: dips under radio chatter; fades away when you die.
	var talk := not radio.current.is_empty() and Game.radio_heard()  # (RADIO VOICES off: nothing to dip under)
	var want_db := MUSIC_DB - ((7.0 if ExplosionAudio.OLD_MIX else MUSIC_DUCK) if talk else 0.0) + music_trim
	if talk and radio.LOUD.has(radio.current[0]) and radio.LOUD[radio.current[0]][1]:
		want_db -= 5.0 if ExplosionAudio.OLD_MIX else 2.0  # an order that has to cut through: the music gets out of its way
	if talk and radio.me_duck_db > 0.0 and radio.me_on_air():
		want_db -= radio.me_duck_db  # (the pilot's own line in a loud stretch: Radio.me_boost_db, a story beat's "me_db")
	var no_track := not player.alive or CockpitAudio.MUTE.has("music") or no_music
	MyMusic.sortie(self, want_db - music_trim, no_track)  # (the player's own music in its place, at its level: the MUSIC CHANNEL)
	if no_track:
		want_db = -80.0 if player.alive else -60.0
	music.volume_db = move_toward(music.volume_db, want_db, dt * (12.0 if player.alive and music_trim > -20.0 else 25.0))
	if player.alive:
		# A damaged head sensor: only heavy damage (under HEAD_FUZZ_AT) fuzzes the feed for good (the Developer
		# 2026-10-28: "the fuzzy screen from a grappler hit is too much ... only persistent on heavy head damage")
		var hr := player.part_ratio("head")
		cockpit.static_amount = clampf((HEAD_FUZZ_AT - hr) / HEAD_FUZZ_AT, 0.0, 1.0) * 0.4
		if player.downed and hr < HEAD_FUZZ_AT:
			# Cracked and flickering: a constant fizz, and now and then the feed nearly drops. (Only with the
			# head sensor actually damaged - the Developer, 2026-10-16: knocked flat by a slam that never
			# touched the head, the screen went fuzzy all the same.)
			cockpit.static_amount = maxf(cockpit.static_amount, 0.08 + (0.35 if randf() < 0.06 else 0.0))
	_feed_static = maxf(_feed_static - dt * FEED_STATIC_FADE, 0.0)
	cockpit.static_amount = maxf(cockpit.static_amount, _feed_static)
	if not player.alive:
		dead_t += dt
		hud.other_humans_flying = Net.online() and other_humans_alive()
		cockpit.static_amount = clampf((dead_t - 0.5) * 1.5, 0.0, 0.85)
		if not hud.results.is_empty():
			cockpit.static_amount = 0.2  # (a story's debrief after the death: readable through the dead feed)
		elif spectate.active:
			cockpit.static_amount = 0.05  # (their feed over the datalink: a touch of noise)
		hud.reset_in = RESET_AFTER - dead_t if story == null and after_action == null else -1.0
		# (a story ends on its debrief, after the wing's grief: Story._after_death; then R, as any ending)
		if dead_t > RESET_AFTER and shots_dir == "" and not Net.online() and training == null and story == null and after_action == null:
			Net.send_rtb()
	if free_cam.on:
		free_cam.apply(dt)
	if cockpit_poser == null and mission_t > 0.1 and fp_arms != null and (DebugScenes.current == "cockpit_poser" or "--cockpit-poser" in OS.get_cmdline_user_args()):
		cockpit_poser = CockpitPoser.new()
		add_child(cockpit_poser)
		cockpit_poser.setup(self)
	if cockpit_poser != null:
		cockpit_poser.apply(dt)
	_shots()


## A MISSION KEY (CONTROLS; the numpad's 1 to 4): the custom mission's own events say what it does (StoryEvents.press_key).
func mission_key(event: InputEvent) -> bool:
	for n in range(1, 5):
		if event.is_action_pressed("mission_key_%d" % n):
			if player.alive and hud.results.is_empty() and story != null and story.events != null and story.events.press_key(n) and not _outside and player.phase == "mech" and not player.downed:
				cockpit.gesture("order")  # (a switch on the right)
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if pause_menu and pause_menu.is_open:
		return  # (multiplayer: the menu is up over the live game; its keys are its own)
	if event is InputEventKey and TypingGuard.active():
		return  # (a line is being typed: F-keys, Tab, an input method's composition keys are not the game's)
	if event.is_action_pressed("chat") and comms and not comms.typing:
		comms.open()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("os_terminal") and not _outside and player.phase == "mech" and not (comms and comms.typing):
		_open_terminal()
		get_viewport().set_input_as_handled()
		return
	if story != null and story.carrier != null and story.carrier.key(event):
		get_viewport().set_input_as_handled()  # (THE DECK START: Space or I to the top of the climb; the free start's I: power up)
		return
	if embark != null and embark.busy():
		# Boarding: Space or G skips (after a second); the rest waits. F1 still shows the keys.
		if event.is_action_pressed("embark") or event.is_action_pressed("jump"):
			embark.skip()
		elif event.is_action_pressed("controls"):
			hud.show_controls = not hud.show_controls
		return
	if spectate.active and (event.is_action_pressed("jump") or event.is_action_pressed("fire_l") or event.is_action_pressed("fire_r")):
		spectate.cycle(-1 if event.is_action_pressed("fire_r") else 1)  # (Space / left click: the next pilot; right click: back)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("embark"):
		g_key()
	elif event.is_action_pressed("radar_zoom"):
		if not _outside and player.phase == "mech":
			cockpit.gesture("radar")
		hud.radar_zoom_next()
	elif event.is_action_pressed("flashlight") and not _outside and player.phase == "mech" and not player.downed:
		cockpit.gesture("order")  # (a switch on the right)
		flashlight.press()
	elif mission_key(event):
		pass
	elif event.is_action_pressed("feed"):
		if not _outside and player.phase == "mech":
			cockpit.gesture("feed")
		toggle_feed()
	elif event.is_action_pressed("haf") and not _outside and player.phase == "mech" and not player.tsa_low:
		cockpit.gesture("haf")  # (PilotMech.toggle_haf does the rest, or refuses)
	elif event.is_action_pressed("self_destruct"):
		last_resort.press_sd()
	elif event.is_action_pressed("eject"):
		last_resort.press_eject()
	elif player.downed and event.is_action_pressed("chaff"):
		pass  # the launchers are dead with everything else
	elif _outside and (event.is_action_pressed("chaff") or event.is_action_pressed("chase_view")):
		pass  # nothing to fire or switch, out here
	elif event.is_action_pressed("chaff"):
		cockpit.gesture("chaff")
		if Game.chaff.deploy(player):
			Net.send_chaff(Net.my_slot, player.pos, player.vel, player.yaw)
			radio.event("chaff", false, true)
			player.jolt.emit(0.4)
			sfx.play("cannon", -6.0, 0.15)
	elif event.is_action_pressed("controls"):
		hud.show_controls = not hud.show_controls
	elif event.is_action_pressed("tactical_map"):
		if hud.tac.press():  # (held: it goes down by itself when Tab is let go: scripts/tac_map.gd)
			cockpit.gesture("visor")  # two fingers to the visor control on the helmet's side
	elif event.is_action_pressed("zoom") and not _outside:
		cockpit.gesture("zoom")
		if not zoom.cancel_forced():  # (a story's slaved feed up in the corner: Z closes it, nothing else)
			if PadInput.using or cockpit.vr != null:
				zoom.press()  # (no wheel: the next level; held 4 s or more at one, off)
			else:
				zoom.toggle()
	elif ZoomView.wheel(event) != 0:  # (zoomed in: the wheel is the zoom's, not the throttle's or the chase view's)
		zoom.step(ZoomView.wheel(event))
		cockpit.gesture("zoom")
	elif event.is_action_pressed("laser_cam") and not _outside:
		cockpit.gesture("lcam")
		laser_cam.press()
	elif event.is_action_pressed("formation"):
		cockpit.gesture("form")
		formation.press()
	elif event.is_action_pressed("weapons_order"):
		WeaponsOrder.toggle()  # the flight lead's WEAPONS HOLD / FREE (anyone else: told who has it)
	elif event.is_action_pressed("sys_voice"):
		cockpit.gesture("voice")
		sys_voice.toggle()
	elif event.is_action_pressed("music_channel"):  # , : the game's music / your own / off (MyMusic)
		if not _outside:
			cockpit.gesture("order")  # (the radio switch)
		MyMusic.step_channel("mission")
	elif event.is_action_pressed("music_next"):  # . : your own music's next song
		if not _outside:
			cockpit.gesture("track")
		MyMusic.next_track()
	elif event.is_action_pressed("pintle_auto") and not _outside:
		cockpit.gesture("pauto")
		var was_auto := weapons.pintle_auto
		weapons.toggle_pintle_auto()
		if weapons.pintle_auto != was_auto:
			hud.toast("PINTLE AUTO: ON, THEY PICK AND FIRE" if weapons.pintle_auto else "PINTLE AUTO: OFF, ON THE TRIGGERS")
	elif event.is_action_pressed("aux_auto") and not _outside and weapons.aux != null:
		cockpit.gesture("pauto")  # (THE EXTRA PYLON ARMS: the same panel switch as PINTLE AUTO's)
		if weapons.toggle_aux_mode():
			hud.toast("EXTRA PYLONS: AUTO, THEIR OWN TARGETS ALL ROUND" if weapons.aux_mode == "auto" else "EXTRA PYLONS: FORWARD, WITH THE PYLONS ON THE TRIGGERS")
	elif event.is_action_pressed("weapon_toggle"):
		# The Lore pilot presses deploy only on a manual command. Auto-fire can deploy the same guns itself.
		if cockpit.lore:
			cockpit.gesture("wpn")
		weapons.toggle()  # (the gun pintles only: the Type-79's pylon is 5's)
	elif event.is_action_pressed("grip") and shield != null and shield.fitted() and not _outside:
		shield.bash()  # (MMB with the Type-92 fitted: THE BASH, ShieldBlock; the sword's one-handed with it anyway)
	elif event.is_action_pressed("grip") and sword != null and not _outside:
		sword.grip_toggle()
	elif event.is_action_pressed("sword") and sword != null and not _outside:
		pass  # (5 is read each tick with the buttons held or clicked with it: SwordCqb._five_keys, per hand as H + click)
	elif event.is_action_pressed("alt_weapon") and not _outside and player.phase == "mech":
		var now := weapons.toggle_alt()
		cockpit.gesture("alt120" if now != "" else "selector")
		hud.toast(("GUNS: %s   [%s]" % [now, KeyBinds.short("alt_weapon")]) if now != "" else "NO SECOND BARREL ON THESE GUNS")
	elif event.is_action_pressed("fire_mode") and not _outside:
		cockpit.gesture("selector")
		hud.toast("FIRE SELECTOR: %s   [%s]" % [weapons.cycle_fire_mode(), KeyBinds.short("fire_mode")])
	elif event.is_action_pressed("skip_debrief"):
		if not _skip_to_debrief() and can_return_to_lobby():
			ask_return_to_lobby()  # (a dead client: back to the lobby, the others fly on)
	elif event.is_action_pressed("reload") and not weapons.hands_full() and player.alive and player.phase == "mech" and not player.downed and hud.results.is_empty():
		cockpit.gesture("reload")
		weapons.manual_reload()
	elif event.is_action_pressed("restart"):
		if after_action != null and after_action.active:
			if Net.is_host():
				after_action.skip()  # (R works here too: you're dead, nothing to reload; Backspace is the skip key)
		elif shots_dir != "":
			get_tree().reload_current_scene()
		elif Net.is_host() and not player.alive and hud.results.is_empty() and other_humans_alive():
			hud.toast("HOSTING THIS SORTIE - YOU'LL RETURN WHEN IT ENDS", 3.0)  # (R must never end it for the living)
		elif Net.is_host() and (not player.alive or not hud.results.is_empty()):
			Net.send_rtb()  # the whole wing returns to base
	elif event.is_action_pressed("jump_style"):  # 9: JUMP MODE STYLE, standard <-> TSF Forefront style (Game.jump_style_ff, saved)
		Game.jump_style_ff = not Game.jump_style_ff
		Game.save_setting("controls", "jump_style_ff", Game.jump_style_ff)
		hud.toast("JUMP MODE: TSF FOREFRONT STYLE   [9]" if Game.jump_style_ff else "JUMP MODE: STANDARD   [9]", 2.0)
	elif event.is_action_pressed("replay"):
		flight_recorder.press()  # L: a fallen teammate's last moments (the debrief: each dead pilot's in turn)
	elif event.is_action_pressed("shoulder_swap") and chase and not _outside and not cinema:  # F5: the other shoulder
		# (right -> directly behind -> left, the Developer 2026-12-14: "can it be directly behind in one variant")
		_chase_sh = 0.0 if _chase_sh > 0.0 else (-1.0 if _chase_sh == 0.0 else 1.0)
		hud.toast("VIEW: %s" % ("RIGHT SHOULDER" if _chase_sh > 0.0 else ("DIRECTLY BEHIND" if _chase_sh == 0.0 else "LEFT SHOULDER")), 1.0)
	elif chase and not player.noe and not _outside and not cinema and not _chase_side and not _chase_front and event is InputEventMouseButton 			and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# The wheel zooms the rear / high chase view (not in NOE: the throttle there)
		_chase_zoom = clampf(_chase_zoom * (0.9 if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.55, 1.8)
	elif event.is_action_pressed("counters"):  # F11: the big kill / BETA on field / FPS counters on or off, any mission (the Developer
		# 2026-11-17: the HIVE BEACH horde's Shorts counters "for general purpose use"); counted from the first press when not already there
		var sh := get_node_or_null("ShortsHud")
		if sh == null:
			if swarm != null:
				sh = preload("res://scripts/shorts_hud.gd").new()
				sh.name = "ShortsHud"
				add_child(sh)
				sh.setup(swarm, kills)
		else:
			sh.visible = not sh.visible
	elif event.is_action_pressed("high_view"):  # F4: cockpit <-> the high chase camera (the Developer 2026-11-16: F3's rear view sits
		# right behind the back, "you can't see overhead")
		if _outside or cinema:
			pass
		elif MpView.refused() != "":
			hud.toast(MpView.refused(), 1.6)
		elif chase and _chase_high and MpView.rule() == MpView.THIRD:  # (the host's THIRD PERSON ONLY: back down to the rear, never the cockpit)
			_chase_high = false
			hud.toast("VIEW: REAR", 1.2)
		elif chase and _chase_high:
			_toggle_chase()
		else:
			_chase_high = true
			_chase_side = false
			_chase_front = false
			if not chase:
				_toggle_chase()
			hud.toast("VIEW: HIGH", 1.2)
	elif event.is_action_pressed("chase_view"):  # F3: cockpit -> rear -> side -> front -> cockpit (the Developer
		# 2026-10-16: the side view added, to judge the sword's length)
		if MpView.refused() != "" and not _outside and not cinema:
			hud.toast(MpView.refused(), 1.6)
		elif chase and _chase_high and not _outside and not cinema:  # (from F4's high view: down to the rear)
			_chase_high = false
			hud.toast("VIEW: REAR", 1.2)
		elif chase and not _chase_side and not _chase_front and not _outside and not cinema:
			_chase_side = true
			hud.toast("VIEW: SIDE", 1.2)
		elif chase and _chase_side and not _outside and not cinema:
			_chase_side = false
			_chase_front = true
			hud.toast("VIEW: FRONT", 1.2)
		elif chase and MpView.rule() == MpView.THIRD and not _outside and not cinema:  # (the host's THIRD PERSON ONLY: front -> rear, never the cockpit)
			_chase_front = false
			_chase_side = false
			hud.toast("VIEW: REAR", 1.2)
		else:
			_chase_front = false
			_chase_side = false
			_toggle_chase()
	elif event.is_action_pressed("low_res"):  # F6: the next graphics preset, with Shift the one before (saved, as the settings page's PRESET)
		Game.next_quality(-1 if event is InputEventKey and event.shift_pressed else 1)
		hud.toast("GRAPHICS: %s   (Shift+%s: back one)" % [Game.preset_label(), KeyBinds.short("low_res")])
	elif event.is_action_pressed("screen_look"):  # F7: the next cockpit SCREEN LOOK (saved, as the settings page's row)
		cockpit.gesture("scrn")
		Game.set_gfx("screenlook", "", 1)
		var ch: Array = Game.GFX["screenlook"]["choices"]
		hud.toast("SCREEN LOOK: %s" % String(ch[Game.gfx_index("screenlook")][1]).to_upper())
	elif event.is_action_pressed("hud_style"):  # Insert: the next HUD STYLE (saved, as the settings page's row)
		Game.set_gfx("hudstyle", "", 1)
		var hch: Array = Game.GFX["hudstyle"]["choices"]
		hud.toast("HUD STYLE: %s" % String(hch[Game.gfx_index("hudstyle")][1]).to_upper())
	elif event.is_action_pressed("safety_arms") or event.is_action_pressed("safety_pintles"):
		weapons.toggle_safety("arms" if event.is_action_pressed("safety_arms") else "pintles")
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and shots_dir == "" and not Game.automated() \
			and not (pause_menu and pause_menu.is_open) and hud.results.is_empty():
		# (not on the debrief: a click beside its HOW THEY WENT OUT buttons took the cursor away for
		# good; the Developer 2026-10-19 "cant use mouse cursor in afteraction report")
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if Hitch.on and not _summary_done:
		_prof_summary()  # (--hitchlog / --cpuprof: a mission that ends another way than --quit (a death, the debrief) still reports)
	GroundDetail.cancel_job()  # (a load left mid-way: the worker finished and let go, never left reading a freed mission)
	FarmItems.cancel_job()
	MeshLod.wait_save()
	if Wingman._pgn_par:
		var pl := Wingman.pgn_parity_line()  # (--wing-pick-parity: the wing's BETA grid, native against GDScript)
		LogBatch.out(pl if pl != "" else "WING PICK PARITY FAIL: nothing compared (the native grid never ran)")
	if allies != null and allies._par:
		var al := allies.parity_line()  # (--ally-parity: the allies' stage 4 walks against the old ones)
		LogBatch.out(al if al != "" else "ALLY PARITY FAIL: nothing compared")
	LogBatch.flush()
	LogBatch.on = false
	AnimeLook.release()  # (the shaders' own code again outside the sortie)
	get_viewport().disable_3d = false  # the root viewport outlives the mission (lounge, menu)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	Game.zoom = null
	Game.sys_voice = null
	Pilots.persona = {}  # (a story's premade pilot is only ever flown in their own mission)
	Training.in_sim = false  # (the hangar's machine is the pilot's own pick again)
	Pilots.random_voice = ""  # (a pilot with no voice draws a fresh one next start: Pilots.flying_voice)
	MechModel.ground_fn = Callable()  # (the lounge's and the hangar's TSFs stand on their own floors)


## (tests: --os-run) One of its lines: typed at the TSF OS, or T / Z (those keys), BOOT (a sortie's start again, what was just saved, the pilot in
## control), RACK (the RACK SALVO key down, then up).
func _os_run(l: String) -> void:
	if l == "T":
		weapons.toggle()
	elif l == "Z":
		zoom.toggle()
	elif l == "BOOT":
		Weapons.TsfOs.boot(weapons)
		player.input_enabled = true
	elif l == "RACK":
		player.auto["rack_fire"] = not bool(player.auto.get("rack_fire", false))
	elif terminal.is_open:
		terminal.run(l)
	else:
		LogBatch.out("TSF OS > %s : %s" % [l, " / ".join(Weapons.TsfOs.run(l, weapons)["lines"])])
