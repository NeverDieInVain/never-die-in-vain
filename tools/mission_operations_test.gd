extends SceneTree
var out=OS.get_environment("NDIV_CUSTOM_TEST")
var mode=OS.get_environment("NDIV_CUSTOM_MODE")
var ui
var errors=0


func _initialize():
	run.call_deferred()


func check(ok,what):
	if ok:
		print("PASS ",what)
	else:
		errors+=1
		push_error("FAIL "+what)


func shot(id):
	for i in 8:
		await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(id+".png"))


func key(k,down=true):
	var e=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	root.push_input(e)
	if down and k!=KEY_T:
		key(k,false)


func run():
	if not out.is_absolute_path() or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(out.simplify_path()):
		quit(1)
		return
	create_timer(520).timeout.connect(func(): quit(1))
	root.get_node("Pilots")._slots_test=true
	if DisplayServer.get_name()=="headless":
		root.size=Vector2i(1280,720)
	change_scene_to_file("res://scripts/custom_missions/builder.tscn")
	await scene_changed
	await shot("blank")
	ui=current_scene
	var t=ui.workshop
	t.open("Templates")
	t.chosen_template=1
	t.chosen_zone="asagiri"
	t.render()
	await shot("templates")
	t._create()
	await shot("asagiri")
	var doc=ui.doc
	check(doc.plan.map=="asagiri" and doc.check(),"new map and laser mission")
	ui.duplicate_selection()
	check(doc.plan.groups.size()==3,"copy formation")
	ui._undo(false)
	ui.choose("raven")
	t.open("Group setup")
	t._profile("Crow","pilot")
	t._profile("GUNNER","loadout")
	t._profile("veteran","skill")
	t._profile("t87","pylons")
	t._axis(125,0)
	t.render()
	await shot("group")
	t.close()
	t.open("Review")
	t.report=t.Review.report(doc)
	t.render()
	await shot("review")
	var path=t.Review.route(Vector2.ZERO,Vector2(100,150),true)
	check(path.size()>0,"terrain route")
	var evidence=t.Review.context(ui.plot.center,doc)
	check(evidence.nearby_road_segments_x_z_hazard.size()>0,"road evidence for map focus")
	t.close()
	t.open("AI planner")
	var changed=doc.plan.duplicate(true)
	changed.title="Signal test"
	t._answer({"text":JSON.stringify(changed)},doc,doc.encode(),"change title")
	check(t.suggestion!=null,"AI response validation")
	var previous=doc.plan.title
	doc.plan.title="Local change"
	t._accept()
	check(not t.suggestion and doc.plan.title=="Local change","discard stale proposal")
	doc.plan.title=previous
	t._answer({"text":JSON.stringify(changed)},doc,doc.encode(),"change title")
	t._accept()
	check(doc.plan.title=="Signal test","AI edit applied")
	t.open("Share")
	var file=out.path_join("fixture.ndiv")
	t._export(file)
	check(doc.reader.read(file) and doc.reader.plan.title=="Signal test","package reload")
	t.close()
	doc.plan.groups.support=t.Presets.ally("mbt",2,ui.plot.center)
	doc.plan.groups.support.reserve=true
	var extra={"id":"deploy","when":"time","value":1,"action":"spawn","target":"support","cue":"reinforce","radio":"The tanks are here. Cover the bridge."}
	doc.plan.events.append(extra)
	doc.plan.events.append({"id":"link","after":"deploy","when":"time","value":1,"action":"move","target":"support","to":[100,500]})
	doc.plan.events.append({"id":"timed","when":"time","value":24,"action":"win","cue":"success"})
	if mode.begins_with("stress"):
		doc.plan.groups.raven.count=16
		doc.plan.groups.support.count=128
		doc.plan.groups.support.spacing_m=30
		for g in doc.plan.groups.values():
			if g.unit=="beta_mixed":
				g.count=10000
				g.width_m=2600
	var plan=JSON.parse_string(doc.encode())
	doc.reset(plan)
	t.open("Events")
	await shot("events")
	t._edit_event(3)
	await shot("trigger")
	t.close()
	var deploy = doc.plan.events.filter(func(e): return e.id=="deploy")[0]
	var caption = deploy.radio
	for bad in ["","   ","wrong\nline","A".repeat(151),42]:
		deploy.radio = bad
		check(not doc.check(),"invalid radio caption")
	deploy.radio = caption
	check(doc.check(),"event plan "+doc.issue)
	var watch_only = doc.plan.duplicate(true)
	for id in watch_only.start.takeover:
		watch_only.groups[id].arrival_s=20
	check(doc.reader.opening_flight(watch_only)=="","delayed flights cannot spawn early")
	check(ui.watch_button.visible and ui.launch.text.contains("FLY"),"pilot and spectator actions")
	doc.save_as(out.path_join("signal.json"))
	if mode.begins_with("author"):
		quit(errors)
		return
	ui.run_trial=mode.begins_with("auto")
	ui.play()
	await scene_changed
	var m=current_scene
	while not m.get("director") or not m.director.running:
		await physics_frame
	var b=m.director
	if b.view.trial:
		await scene_changed
		await shot("balance")
		check(current_scene.trial_result.get("factor",0)>0,"AI trial returned")
		quit(errors)
		return
	if mode.begins_with("stress"):
		var start=Time.get_ticks_msec()
		var tick0=b.tick
		while b.tick<tick0+180 and b.status=="running":
			await physics_frame
		var n=0
		for g in b.groups.values():
			n+=g.members.size()
		check(n==10144 and b.tick>=tick0+180,"capacity battle %s entities in %s ms" % [n,Time.get_ticks_msec()-start])
		check("ERROR:" not in FileAccess.get_file_as_string(out.path_join("game.log")),"no engine errors")
		quit(errors)
		return
	while b.tick<160:
		await physics_frame
	check(b.groups.support.active and b.groups.support.order=="move" and b.fired.size()==3,"chain of 3 events")
	check(b.seats[1].id=="Crow" and b.seats[1].weapons.loadout_name=="GUNNER","native per-slot equipment")
	check(b.swarm.lasers_alive()==5,"five laser-class")
	var radio = b.main.radio
	check(radio.history.any(func(row): return row[1]=="CP" and row[0].begins_with("st_builder_cp_")),"opening CP on sortie radio")
	# Wait for the opening transmission to finish before checking the next.
	var authored = func(row): return row[1]=="CP" and row[2]==caption and row[5]==null
	while not radio.history.any(authored) and b.tick<b.hz*10 and b.status=="running":
		await process_frame
	check(radio.history.any(authored),"authored CP subtitle without stock audio")
	check(b.main.comms._log.any(func(row): return row[1]=="[CP]" and "tanks" in row[2]),"authored CP in game comms log")
	check(b.seats[1].weapons.pintle_load=="t87" and b.seats[1].model.livery.pintle=="t87","pylons on both mesh and weapons")
	check(b.seats[1].model.livery.main!=b.seats[2].model.livery.main and b.seats[2].role=="SHIELD","AI wing fits and markings")
	await shot("flight")
	key(KEY_C)
	await shot("cinema")
	key(KEY_C)
	key(KEY_V)
	key(KEY_SPACE)
	var tick=b.tick
	await shot("tactical")
	check(b.tick==tick and b.paused,"tactical pause")
	b.view.tactical.selected="support"
	b.view.tactical.command(true)
	check(b.groups.support.order=="hold" and b.live_orders==1,"live order")
	key(KEY_SPACE)
	key(KEY_EQUAL)
	check(Engine.time_scale==2,"accelerate")
	key(KEY_TAB)
	key(KEY_T)
	await create_timer(1.7).timeout
	key(KEY_T,false)
	check(b.owner_slot>0 and Engine.time_scale==1,"normal speed on takeover")
	await shot("cockpit")
	key(KEY_BACKSPACE)
	for i in 5:
		await physics_frame
	key(KEY_EQUAL)
	key(KEY_EQUAL)
	while b.status=="running" and b.tick<b.hz*25:
		await physics_frame
	await shot("debrief")
	check(b.view.summary and b.status=="passed","debrief")
	key(KEY_ENTER)
	await scene_changed
	await shot("back")
	check(current_scene.name=="MissionBuilder" and Engine.time_scale==1 and Engine.physics_ticks_per_second==60,"restore editor and clock")
	if "ERROR:" in FileAccess.get_file_as_string(out.path_join("game.log")):
		errors+=1
	quit(errors)
