extends "res://scripts/main.gd"
## Solo custom sorties use the normal game's world and pilot stack.
## The director replaces the campaign's mission and end-of-sortie rules.
var director
var initial = {}
var pilot_links = []
var previous: Dictionary
var default_style = "f4"
var first_group = ""
var first_fit = {}
var player_group = ""
const Reader = preload("res://scripts/custom_missions/plan.gd")
var leaving = false
var insertion


func _ready() -> void:
	if not Game.has_meta("custom_battle"):
		get_tree().change_scene_to_file.call_deferred("res://menu.tscn")
		return
	var snapshot = Game.get_meta("custom_battle")
	player_group = Reader.opening_flight(snapshot.plan) if snapshot.get("fly",false) else ""
	LoadingScreen.begin(snapshot.plan.title)
	Game.remove_meta("custom_battle")
	previous = {"id": Game.mission_id, "debug": Game.debug_flight, "slot": Net.my_slot,
		"mission": DebugScenes._mission, "origin": Game.origin, "charge": Game.hide_laser_charge,
		"terrain":Terrain.version, "rate":Engine.time_scale, "ticks":Engine.physics_ticks_per_second, "steps":Engine.max_physics_steps_per_frame,
		"clips": Set4Pilot._srcs.keys(), "half": Swarm.half_on}
	Terrain.set_version(3)
	Game.debug_flight = true
	Game.mission_id = "debug/custom_battle"
	director = preload("res://scripts/custom_missions/director.gd").new()
	var formations = director.prepare(self, snapshot)
	# The first TSF to arrive will inherit the native sortie's model. Resolve
	# ties in plan order, just as the director does when spawning a wave.
	var earliest = INF
	for g in director.groups.values():
		if g.kind == "tsf" and not g.spec.get("reserve",false) and g.spec.get("arrival_s", 0) < earliest:
			earliest = g.spec.get("arrival_s", 0)
			default_style = g.spec.unit
			first_group = g.id
	Net.my_slot = 1
	var pad = {"x":0,"z":0,"ground":true}
	if first_group != "":
		var flight = director.groups[first_group]
		first_fit = _fit(flight,0)
		Game.set_meta("custom_rifle",first_fit.rifle)
		Game.set_meta("custom_rifle_l",Livery.gun_of(Livery.normalize(first_fit),0))  # (its left's own gun: list item 40)
		var at = flight.at + director._offset(flight.spec,0)
		pad = {"x":at.x,"z":at.z,"yaw":-flight.spec.heading_deg,"ground":true}
	mission_data = {"name": snapshot.plan.title, "zone": snapshot.plan.map, "formations": formations,
		"solo": true, "zone_defences": false, "start": pad, "formation":{"slots":{"1":[0,0,0]}}}
	DebugScenes._mission = mission_data
	await super._ready()
	if Terrain.zone != snapshot.plan.map or Terrain.loaded_version != int(snapshot.catalogue.terrain_version) or swarm.blobs.size() != formations.size():
		push_error("Custom mission requires the selected terrain and a valid swarm.")
		return_to_menu()
		return
	radio.SCRIPT.clear()  # Events in this plan replace the demo sortie's timed chatter.
	auto_name = ""
	free_cam.process_mode = Node.PROCESS_MODE_DISABLED
	pause_menu.process_mode = Node.PROCESS_MODE_DISABLED
	formation.allowed = false
	if DisplayServer.get_name() == "headless":
		# The dummy renderer cannot upload the foliage wind texture.
		props.set_process(false)
	# This template becomes the first actual seat. It never appears among the
	# swarm targets or on screen before its scheduled arrival.
	initial = {"pilot": player, "model": player_model, "weapons": weapons, "sword": sword, "shield": shield, "rescue": last_resort}
	player.input_enabled = false
	if not player_group:
		player_model.visible = false
	for signal_name in ["died", "haf_event", "assist_event", "units_event", "jolt", "shook", "pinned_changed",
			"damaged", "shrugged", "knocked_down", "part_destroyed", "pod_landed"]:
		for item in player.get_signal_connection_list(signal_name):
			if item.callable.get_object() != last_resort:
				pilot_links.append([signal_name, item.callable])
			if not player_group:
				player.disconnect(signal_name, item.callable)
	# Warm shaders and cockpit assets at launch, not during the first takeover.
	if not _warmed:
		_warmed = true
		_warmup()
	director.start()
	if DisplayServer.get_name() != "headless" and Reader.orbital(director.plan,player_group):
		insertion = preload("res://scripts/custom_missions/orbital_start.gd").new()
		add_child(insertion)
		insertion.begin(self)
	print("CUSTOM BATTLE ", director.plan.title, "  ", director.seats.size(), " seats")


func my_tsf() -> String:
	return player_model.style if director and director.owner_slot and player_model else default_style


func my_livery() -> Dictionary:
	if director and director.owner_slot and player_model:
		return player_model.livery.duplicate(true)
	return first_fit.duplicate(true) if first_fit else Livery.ai(1)


# Every four pilots form a section. Start with the game's wing fits, then
# honour the mission's per-seat choices before building any meshes or guns.
func _fit(group, index: int) -> Dictionary:
	var pos = index % 4 + 1
	var profile = group.spec.get("slots",{}).get(str(index),{})
	var own = group.id == player_group and index == 0
	var scheme = ["IMPERIAL WHITE", "KAGEROU SLATE", "DESERT", "WARTHOG GREY",
		"UN BLUE", "NIGHT OPS", "KAGEROU SLATE", "IMPERIAL WHITE"]
	var colour = (index + 4 * (group.flight_index % 2)) % scheme.size()
	var liv = super.my_livery() if own else Livery.as_ai(Livery.preset(scheme[colour]))
	match profile.get("loadout",""):
		"STRIKER": liv = Livery.with_loadout(liv, "gun_sweeper")
		"GUNNER": liv = Livery.with_loadout(liv, "heavy_sweeper")
		"VANGUARD": liv = Livery.with_loadout(liv, "wing_sword")
		_:
			if not own:
				liv = Livery.with_wing_loadout(liv, pos)
	if not own or profile.has("loadout"):
		Livery.set_gun(liv, WeaponMeshes.DEFAULT_RIFLE)  # (both hands: list item 40)
	if profile.has("pylons"):
		# "cannon" is the old mission spelling. Use the issued 57 mm pair.
		liv.pintle = "ac57" if profile.pylons == "cannon" else profile.pylons
	if MechModel.RIGS.get(group.spec.unit,{}).get("no_pintles",false):
		liv.pintle = "bare"
	return liv


func machine(group, index: int, slot: int) -> Dictionary:
	var style = group.spec.unit
	var s = initial
	if initial.is_empty() or group.id != first_group or index != 0:
		var fit = _fit(group,index)
		var p = PilotMech.new()
		p.slot = slot
		p.input_enabled = false
		add_child(p)
		var model = MechModel.new(Color.WHITE, Color.WHITE, true, fit, slot, style)
		model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		world_root.add_child(model)
		var w = XinbaMake.weapons()
		w.mission_rifle = model.livery.rifle
		w.mission_rifle_l = Livery.gun_of(model.livery, 0)
		w.pintle_load = model.livery.pintle
		world_root.add_child(w)
		w.player = p
		for signal_name in ["fired", "ammo_low"]:
			for item in weapons.get_signal_connection_list(signal_name):
				w.connect(signal_name, item.callable)
		s = {"pilot": p, "model": model, "weapons": w}
	else:
		initial = {}
	s.profile = group.spec.get("slots",{}).get(str(index),{})
	s.weapons.model = s.model
	s.weapons.mission_rifle = s.model.livery.rifle
	s.weapons.mission_rifle_l = Livery.gun_of(s.model.livery, 0)  # (each hand its own gun: list item 40)
	s.weapons.pintle_load = s.model.livery.pintle
	s.weapons.set_loadout(s.profile.get("loadout","STRIKER"))
	s.role = "SHIELD" if s.model.shield_fitted else ("SWORD" if s.model.hand_sword else ("HEAVY" if s.weapons.pintle_load == "ac57" else "RIFLES"))
	if slot != 1 or not player_group:
		s.weapons.fp = null
		s.weapons.cockpit = null
		s.weapons.sfx = null
	s.pilot.shook.connect(_ai_shook.bind(slot))
	return s


func _ai_shook(n: int, slot: int):
	if slot != director.owner_slot:
		swarm.shake_off(slot, n)


# The native sortie has already wired its pilot and cockpit. Leave those
# connections alone. No spectator frame or seat change is needed to launch.
func start_flight(s: Dictionary):
	cockpit.model = player_model
	cockpit.unit_label = s.id.to_upper()
	player.auto = {}
	chase = false
	_outside = false
	_apply_view()
	_update_order()
	if not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func take(s: Dictionary):
	# The simulation objects stay on the battlefield. Only the local pilot's
	# views, audio and input listeners move to another set of those objects.
	player = s.pilot
	player_model = s.model
	cockpit.model = player_model
	weapons = s.weapons
	Game.player = player
	Game.weapons = weapons
	Game.set_meta("custom_rifle",weapons.mission_rifle)
	Game.set_meta("custom_rifle_l",weapons.mission_rifle_l)
	Net.my_slot = player.slot
	player.auto = {}
	player.input_enabled = false
	for link in pilot_links:
		player.connect(link[0], link[1])
	hud.p = player
	hud.weapons = weapons
	formation.p = player
	ceil_holo.p = player
	comms.player = player
	comms.show()
	terminal.player = player
	speed_fx.p = player
	embark.p = player
	audio.p = player
	footfalls.player = player
	weapons.fp = fp_arms
	weapons.cockpit = cockpit
	weapons.sfx = sfx
	weapons.view_cam = chase_cam
	if not s.has("sword"):
		s.sword = SwordCqb.new(self)
		s.shield = XinbaMake.shield(self)
		s.rescue = LastResort.new()
		add_child(s.rescue)
		s.rescue.setup(self)
	last_resort = s.rescue
	Game.last_resort = last_resort
	_rescue_listeners(true)
	sword = s.sword
	shield = s.shield
	Game.sword = sword
	ShieldBlock.me = shield
	fp_arms.set_pintle_load(weapons.pintle_load)
	fp_arms.set_palette(player_model.style_state.get("v3_P", {}), player_model.held_cols,
		player_model.armour_material((Livery.materials(player_model.livery)["lt"] as StandardMaterial3D).albedo_texture, true),
		player_model.style_state.get("v3_parts", {}), player_model)
	if MechModel.is_v3(player_model.style):
		fp_arms.mirror_pylons(player_model)
	cockpit.unit_label = s.id.to_upper()
	cockpit.static_amount = 0.0
	cockpit.look = Vector2.ZERO
	cockpit.look_off = Vector2.ZERO
	cockpit.set_emergency(false)
	dead_t = 0.0
	chase = false
	_outside = false
	_chase_front = false
	_chase_side = false
	_chase_high = false
	hud.visible = true
	zoom._over.show()
	hud.marker.show()
	hud.process_mode = Node.PROCESS_MODE_INHERIT
	audio.process_mode = Node.PROCESS_MODE_INHERIT
	_apply_view()
	_update_order()
	if not Game.automated():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.toast("%s    /    %s TO RETURN TO AI" % [s.id.to_upper(), KeyBinds.short("skip_debrief")], 3.0)


func _rescue_listeners(on: bool):
	# A pilot going down elsewhere must never start the local cockpit's death sequence.
	for event in ["part_destroyed", "pod_landed", "knocked_down"]:
		var listener = Callable(last_resort, "_on_" + event)
		if on and not player.is_connected(event, listener):
			player.connect(event, listener)
		elif not on and player.is_connected(event, listener):
			player.disconnect(event, listener)


# The cockpit HUD is hidden in Watch. Route its own portrait and subtitles
# into the spectator canvas so one transmission survives a camera change.
func draw_spectator_radio(canvas: Control):
	if radio.current.is_empty():
		return
	var previous = hud._ci
	var previous_t = hud.t
	hud._ci = canvas
	hud.t = radio.t
	hud._radio_box(hud._static_fonts[2], canvas.size.y)
	hud.t = previous_t
	hud._ci = previous


func watch():
	radio.set_crisis(false)
	# Radio.line_started still records every call in the normal comms log.
	# Its cockpit text would sit directly under the spectator's flight card.
	comms.close()
	comms.hide()
	player.input_enabled = false
	_rescue_listeners(false)
	if hud.tac.held:
		hud.tac._close()
	zoom.level = -1
	zoom.shown = false
	zoom.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	zoom.tex.hide()
	zoom._over.hide()
	pintle_cam._hide()
	laser_cam._hide("spectator")
	for link in pilot_links:
		if player.is_connected(link[0], link[1]):
			player.disconnect(link[0], link[1])
	weapons.fp = null
	weapons.cockpit = null
	weapons.sfx = null
	weapons.view_cam = null
	hud.show_controls = false
	hud.waypoint_hidden = true
	hud.marker.hide()
	hud.visible = false
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	audio.process_mode = Node.PROCESS_MODE_DISABLED
	chase = true
	_outside = false
	_apply_view()
	if not initial.is_empty():
		initial.model.visible = false
	director.view.camera.make_current()
	Game.player = null
	Game.last_resort = null
	Game.sword = null
	ShieldBlock.me = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _beta_detail() -> String:
	if not director or not director.running:
		return super._beta_detail()
	# The engine's awake_count includes the entire mass of every awake nest.
	# Use the same sample as the spectator HUD, including live Fort-class.
	var stats = director.swarm_stats
	return "BETA %d alive   %d in swarm   %d active AI" % [stats.alive,stats.mass,stats.active]


func _physics_process(dt: float) -> void:
	if insertion or not director or not director.running or director.paused or LoadingScreen.showing():
		return
	if director.status != "running":
		# Finish the last call over the results without advancing the battle.
		if not radio.closed:
			radio.update(dt)
			if radio.current.is_empty() and radio.queue.is_empty():
				radio.close()
		return
	var t0 = Time.get_ticks_usec() if _prof_live else 0
	director.before_step(dt)
	if director.owner_slot:
		# Native controls, jump units, collisions, combat, mounted weapons and
		# the pilot's own projectiles are all stepped once by the base sortie.
		super._physics_process(dt)
	else:
		mission_t += dt
		# The base sortie already advances the radio while a pilot is in control.
		radio.update(dt / maxf(Engine.time_scale, 0.01))
		Swarm.half_on = false
		if _prof_live:
			_prof("orders",t0)
			t0 = Time.get_ticks_usec()
		swarm.update(dt, _swarm_targets())
		if _prof_live:
			_prof("swarm",t0)
			t0 = Time.get_ticks_usec()
		allies.update(dt)
		if _prof_live:
			_prof("allies",t0)
		if director.seats.is_empty():
			weapons._move_tracers(dt)
	director.after_step()


func _swarm_targets() -> Array:
	var targets = []
	for seat in director.seats.values():
		if seat.pilot.alive and seat.pilot.phase == "mech":
			targets.append(seat.pilot)
	allies.swarm_targets(targets)
	return targets


func _on_swarm_hit(slot: int, part: String, amount: float, kind: String) -> void:
	if slot == director.owner_slot and slot != 0:
		super._on_swarm_hit(slot, part, amount, kind)
	else:
		director.hit(slot, part, amount, kind)


func _on_swarm_latched(slot: int, count: int) -> void:
	if slot == director.owner_slot and slot != 0:
		super._on_swarm_latched(slot, count)
	else:
		director.latch(slot, count)


func _process(dt: float) -> void:
	if not director or not director.running or director.paused or director.status != "running":
		return
	if director.owner_slot:
		super._process(dt)
	else:
		if _prof_live:
			_live_frames += 1
		LogBatch.flush()
		weather.follow(director.view.camera.position, dt)


func _unhandled_input(event: InputEvent) -> void:
	if insertion:
		if event is InputEventKey and event.keycode==KEY_ESCAPE and event.pressed and not event.echo:
			insertion.leave()
		get_viewport().set_input_as_handled()
		return
	if not director or not director.running or director.paused or not director.owner_slot or director.awaiting_neutral or LoadingScreen.showing():
		return
	if event.is_action_pressed("skip_debrief"):
		director.request = 0
		get_viewport().set_input_as_handled()
	elif not event.is_action_pressed("embark"):
		super._unhandled_input(event)


func _mission(_dt: float) -> void:
	# Protection, timed waves and sandbox completion belong to the plan.
	hud.intercept = -1.0
	_update_order()


func _update_order():
	var seat = director.seats[director.owner_slot]
	var g = director.groups[seat.group]
	var target = g.at + seat.offset
	target.y = Terrain.height(target.x, target.z)
	hud.waypoint = target
	hud.waypoint_hidden = g.order not in ["move", "withdraw"]
	hud.set_marker("route", 0.0, false, g.order.to_upper())
	hud.names[player.slot] = ["%02d" % player.slot, seat.id.to_upper()]
	hud.objective_title = "%s   /   %s" % [seat.id.to_upper().left(20),g.order.to_upper()]
	hud.lasers_unknown = true
	var active_lasers = swarm.lasers_alive()
	hud.laser_text = "LASER  %d" % active_lasers if active_lasers>0 else ""
	hud.objective = g.order.capitalize()+" position" if g.order=="hold" else g.order.capitalize()
	hud.objective_note = ""
	if director.stage!="":
		hud.objective = director.stage
		if director.stage_mark!=null:
			var marker = director.mark(director.stage_mark)
			marker.y = Terrain.height(marker.x,marker.z)
			hud.waypoint = marker
			hud.waypoint_hidden = director.flat(marker - player.pos).length()<65.0
			hud.set_marker("route",0.0,false,"OBJECTIVE")
	for o in director.plan.objectives:
		if not director.results.has(o.id):
			var remain = maxi(0,ceili(o.seconds - float(director.tick)/director.hz))
			var live = director.count(director.groups[o.group])
			hud.objective = "Protect %s   •   %02d:%02d left" % [o.group.to_upper(),remain/60,remain%60]
			hud.objective_note = "%d operational   /   %d required" % [live,o.min_alive]
			break


func _on_died(_cause: String) -> void:
	director.request = 0


func return_to_menu():
	if leaving:
		return
	leaving = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var destination = "res://scripts/custom_missions/builder.tscn" if Game.has_meta("builder_return") else "res://menu.tscn"
	get_tree().change_scene_to_file.call_deferred(destination)


func _exit_tree() -> void:
	if not previous:
		return
	super._exit_tree()
	# Set4 keeps detached figures and source scenes for one sortie. Release
	# only animation sources brought in by this run when returning to menu.
	Set4Figure.warm([])
	for file in Set4Pilot._srcs.keys():
		if file not in previous.clips:
			var source = Set4Pilot._srcs[file][2]
			Set4Pilot._srcs.erase(file)
			if is_instance_valid(source):
				source.free()
	for s in director.seats.values() + [initial]:
		if s.has("sword"):
			# These three RefCounted helpers hold their owner back.
			s.sword.grab.cqb = null
			s.sword.stomp.cqb = null
			s.sword.knife.cqb = null
	Engine.time_scale = previous.rate
	Engine.physics_ticks_per_second = previous.ticks
	Engine.max_physics_steps_per_frame = previous.steps
	Terrain.set_version(previous.terrain)
	Swarm.half_on = previous.half
	if Game.has_meta("custom_rifle"):
		Game.remove_meta("custom_rifle")
	if Game.has_meta("custom_rifle_l"):
		Game.remove_meta("custom_rifle_l")
	Game.mission_id = previous.id
	Game.debug_flight = previous.debug
	Game.hide_laser_charge = previous.charge
	DebugScenes._mission = previous.mission
	Net.my_slot = previous.slot
	Game.origin = previous.origin
	RenderingServer.global_shader_parameter_set("origin_xz", Vector2(Game.origin.x, Game.origin.z))
	for key in ["player", "swarm", "weapons", "props", "allies", "lasers", "gore", "world_root", "last_resort",
			"boom", "laser_audio", "gun_audio", "radio", "sfx", "chaff", "bombing", "sword"]:
		Game.set(key, null)
	ShieldBlock.me = null
	if Game.fps_counter:
		Game.fps_counter.set_mode(int(Game.gfx("fps")))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
