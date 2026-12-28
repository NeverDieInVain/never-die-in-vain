extends SceneTree
## Run with the isolated profile from docs/custom_missions.md.
var out = OS.get_environment("NDIV_CUSTOM_TEST")
var mode = OS.get_environment("NDIV_CUSTOM_MODE")
var b
var saved_file
var json
var failed = false


func _initialize():
	if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out) or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(out.simplify_path()):
		push_error("Use an isolated test profile in NDIV_CUSTOM_TEST.")
		quit(1)
		return
	run.call_deferred()


func check(ok, what):
	if not ok:
		failed = true
		push_error("BUILDER FAIL " + what)
		quit(1)
	else:
		print("PASS ", what)


func frames(n = 4):
	for i in n:
		await process_frame


func shot(id):
	await frames(6)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(id + ".png"))


func key(code, ctrl=false, down=true):
	var event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = down
	root.push_input(event)
	if down and code != KEY_T:
		key(code,ctrl,false)


func mouse(pos, button=0, down=false):
	var e
	if button == 0:
		e = InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	else:
		e = InputEventMouseButton.new()
		e.pressed = down
		e.button_index = button
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = pos
	e.global_position = pos
	root.push_input(e)


func click(node):
	await frames(2)
	var pos = node.get_global_rect().get_center()
	mouse(pos)
	mouse(pos,1,true)
	mouse(pos,1,false)
	await frames(2)


func position_on_map(pos):
	return b.plot.get_global_transform() * b.plot.screen(pos)


func draw_path(points):
	var first = position_on_map(points.front())
	mouse(first)
	mouse(first,1,true)
	for pt in points:
		mouse(position_on_map(pt),0,true)
	mouse(position_on_map(points.back()),1,false)
	await frames()


func run():
	create_timer(300).timeout.connect(func(): check(false,"timeout"))
	# The dummy window can otherwise be only 64 px wide. Keep both
	# inspector and map inside the viewport for the same mouse gestures.
	if DisplayServer.get_name()=="headless":
		root.size = Vector2i(1280,720)
	root.get_node("Pilots")._slots_test = true
	if mode.begins_with("direct"):
		change_scene_to_file("res://scripts/custom_missions/builder.tscn")
	else:
		change_scene_to_file("res://menu.tscn")
		await scene_changed
		var menu = current_scene
		if menu.welcome.visible:
			menu.welcome.close()
		if menu.ac_panel.visible:
			menu.ac_panel.close()
		root.get_node("Game").fps_counter.set_mode(0)
		var page = menu.get_node("CustomMissions")
		page.open()
		await create_timer(1.0).timeout
		await shot("menu")
		await click(page.page.get_child(0))
	if not current_scene or current_scene.name!="MissionBuilder":
		await scene_changed
	b = current_scene
	await frames(8)
	check(b.name == "MissionBuilder" and b.launch.disabled,"empty editor from menu")
	await shot("blank")
	b.title.grab_focus()
	b.title.text = "River Watch"
	await click(b.palette.f15)
	await draw_path([Vector2(-1300,2150)])
	check(b.doc.selected=="f15_01" and not b.launch.disabled and b.doc.plan.title=="River Watch","place F-15 flight and commit title")
	b.number.value=4
	b.spacing.value=100
	b.formation.select(2)
	b.formation.item_selected.emit(2)
	await draw_path([Vector2(-1300,2150),Vector2(-1000,2250)])
	check(b.doc.current().at == [-1000,2250] and b.doc.current().formation == "wedge","drag formation with four units")
	var knob = b.plot.world(b.plot._knob(b.doc.current()))
	await draw_path([knob,Vector2(-600,1850)])
	check(b.doc.current().heading_deg == 45,"rotate to 45 degrees")
	await click(b.commands.move)
	await draw_path([Vector2(-550,1480),Vector2(220,890),Vector2(610,250)])
	key(KEY_ESCAPE)
	check(b.doc.current().orders.size()==3 and b.plot.tool=="","draw multi-leg route")
	await draw_path([Vector2(220,890),Vector2(45,730)])
	check(b.doc.current().orders[1].to == [45,730],"move waypoint")
	key(KEY_Z,true)
	check(b.doc.current().orders[1].to == [220,890],"undo waypoint drag")
	key(KEY_Y,true)
	check(b.doc.current().orders[1].to == [45,730],"redo waypoint drag")
	await click(b.commands.wait)
	await click(b.commands.hold)
	check(b.doc.current().orders.back().do=="hold" and b.doc.current().orders[3].do=="wait","add wait and hold")
	b._edit_order(3,-1)
	check(b.doc.current().orders[2].do=="wait","reorder commands")
	b._edit_order(2,0)
	check(b.doc.current().orders.size()==4,"delete one command")
	b.group_name.grab_focus()
	b.group_name.text="Raven"
	b.unfocus()
	check(b.doc.plan.start.takeover==["raven"],"renamed takeover permission")
	await click(b.palette.mbt)
	await draw_path([Vector2(1340,2130)])
	await click(b.protect)
	await frames(6)
	check(b.doc.plan.objectives.size()==1,"add survival objective")
	await shot("objective")
	b.arrival.value=30
	check(b.launch.disabled,"block impossible late protection")
	b.arrival.value=0
	await click(b.palette.beta_mixed)
	await draw_path([Vector2(1400,-980)])
	await click(b.commands.advance)
	await draw_path([Vector2(1120,290)])
	await draw_path([Vector2(1340,2130)])
	key(KEY_ESCAPE)
	check(b.doc.current().orders.size()==2,"BETA advance orders")
	await click(b.palette.a10)
	await draw_path([Vector2(-2190,120)])
	b.arrival.value=12
	check(b.doc.current().arrival_s==12,"delayed walker")
	key(KEY_DELETE)
	check(b.doc.plan.groups.size()==3,"delete group")
	key(KEY_Z,true)
	check(b.doc.plan.groups.size()==4,"restore removed group")
	b.choose("raven")
	await frames()
	await click(b.save_button)
	saved_file = b.doc.path
	check(FileAccess.file_exists(saved_file) and not b.dirty,"first save")
	var model = b.doc
	b.seed_box.value=577
	key(KEY_S,true)
	check(b.doc.path==saved_file and not b.dirty,"save revision in place")
	json = b.doc.encode()
	check(FileAccess.get_file_as_string(saved_file)==json,"stored plan matches editor")
	b._new()
	b.open_dialog.file_selected.emit(saved_file)
	check(b.doc != model and b.doc.plan.seed==577 and b.doc.path==saved_file and b.doc.check(),"load file into fresh editor")
	await shot("routes")
	b.plot.focus_formation()
	await shot("formation")
	b.plot.fit()
	b._delete()
	b._load_path(saved_file)
	check(b.confirm.visible and not b.doc.plan.groups.has("raven"),"ask before discarding changes")
	b.confirm.hide()
	b.confirm.confirmed.emit()
	check(b.doc.plan.groups.has("raven"),"discard changes and reopen saved plan")
	b.seed_box.value=578
	check(b.doc.plan.seed==578,"unsaved revision ready to test")
	if mode.begins_with("direct"):
		b._save()
		var backup_path = out.path_join("outside.json")
		b.save_dialog.file_selected.emit(backup_path)
		check(b.doc.path==backup_path and FileAccess.file_exists(backup_path),"Save as to a separate file")
		b._load_path(backup_path)
		check(b.doc.path.is_empty(),"protect externally imported original")
		b._load_path("res://data/ndiv_quick_contact.json")
		var group = b.doc.plan.groups.kestrel
		check(group.orders[1].to=="front.c" and group.orders[2].to=="front.approach","import and expand via route")
		b.choose("kestrel")
		await click(b.takeover)
		check(b.doc.plan.start.takeover.is_empty(),"make the flight AI only")
		b._save()
		check(b.doc.path.begins_with(b.doc.folder()),"save local copy of bundled mission")
		var reader = b.doc.reader
		reader.plan = b.doc.plan.duplicate(true)
		reader.plan.groups.kestrel.at = [16001,0]
		check(not reader.validate(),"reject out-of-zone positions")
		reader.plan.groups.kestrel.at = [45,5]
		reader.plan.groups.kestrel.orders[1].to = ["x",4]
		check(not reader.validate(),"reject nonnumeric waypoints")
		quit(int(failed))
		return
	await click(b.launch)
	if not current_scene or current_scene.name!="CustomSortie":
		await scene_changed
	var m = current_scene
	while not m.get("director") or not m.director.running:
		await physics_frame
	for i in 40:
		await physics_frame
	var d = m.director
	check(d.seats.size()==4 and d.groups.raven.at == Vector3(-550,0,1480) and d.plan.seed==578,"play unsaved revision with correct route and seats")
	await shot("spectator")
	key(KEY_T)
	await create_timer(0.9).timeout
	key(KEY_T,false,false)
	check(d.owner_slot==1 and m.sensor_cam.current and m.player.input_enabled,"take control of editor-created TSF")
	await shot("cockpit")
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	await scene_changed
	b=current_scene
	await frames(6)
	check(b.name=="MissionBuilder" and b.doc.plan.seed==578 and b.dirty,"return to working plan after playtest")
	key(KEY_Z,true)
	check(not b.dirty and b.doc.plan.seed==577,"history survives playtest")
	b._back()
	await scene_changed
	await frames(6)
	root.get_node("Game").fps_counter.set_mode(0)
	var page = current_scene.get_node("CustomMissions")
	check(current_scene._page=="missions" and page.source==saved_file and not page.launch.disabled,"saved battle selected in menu")
	await create_timer(1.0).timeout
	await shot("saved")
	await click(page.my_missions)
	check(current_scene._page=="mission_files" and page.library.get_child_count() >= 2,"My Missions lists player files")
	await click(page.library.get_child(0))
	check(page.source==saved_file and page.reader.plan.seed==577,"library opens saved revision")
	await click(page.edit)
	if not current_scene or current_scene.name!="MissionBuilder":
		await scene_changed
	await frames(5)
	b=current_scene
	check(b.doc.path==saved_file and not b.dirty and b.doc.plan.seed==577,"continue editing from menu")
	if "ERROR:" in FileAccess.get_file_as_string(out.path_join("game.log")):
		check(false,"engine log")
	quit(int(failed))
