extends SceneTree
## Run only under an isolated profile with tools/mission_kit_smoke.py.
var errors = 0


func _initialize():
	run.call_deferred()


func verify(ok,label):
	if ok:
		print("PASS ",label)
	else:
		push_error("FAIL "+label)
		errors+=1


func run():
	var temp=OS.get_environment("NDIV_CUSTOM_TEST").simplify_path()
	var user=ProjectSettings.globalize_path("user://").simplify_path()
	var mods=root.get_node("Mods")
	if not temp.is_absolute_path() or not user.begins_with(temp+"/") or not mods.dir.simplify_path().begins_with(temp+"/"):
		quit(1)
		return
	var game=root.get_node("Game")
	root.get_node("Pilots")._slots_test=true
	root.size=Vector2i(1280,720)
	var arg=OS.get_environment("NDIV_KIT_TEST")
	if arg=="share":
		await test_zip(temp,mods,game)
		print("MISSION KIT SMOKE share errors=",errors)
		quit(errors)
		return
	elif arg=="local":
		var port=OS.get_environment("NDIV_KIT_PORT")
		if not port.is_valid_int():
			quit(1)
			return
		game.set_setting("ai","service","other")
		game.set_setting("ai","other_url","http://127.0.0.1:"+port+"/v1")
		game.set_setting("ai","other_model","local-test")
	elif arg=="router" and OS.get_cmdline_user_args().has("--chat-relay-mock"):
		game.set_setting("ai","service","openrouter")
		game.set_setting("ai","openrouter_key","local-mock-only")
	else:
		quit(1)
		return
	change_scene_to_file("res://scripts/custom_missions/builder.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var ui=current_scene
	var t=ui.workshop
	t.open("Templates")
	t.chosen_template=1
	t._create()
	t.open("AI planner")
	t.notes="Rename this mission to Beacon"
	t._generate()
	while t.waiting:
		await process_frame
	if arg=="router":
		verify(t.reply.begins_with("Proposal rejected."),"OpenRouter relay returned non-JSON mock safely")
	else:
		verify(t.suggestion and t.suggestion.plan.title=="Beacon","local HTTP response parsed")
		t._accept()
		verify(ui.doc.plan.title=="Beacon","apply model edit")
	t.open("Share")
	t.pack_name="Raven Pack"
	t._save_mod()
	verify(t.pack_id=="raven_pack" and "raven_pack" in game.get_setting("mods","enabled",[]),"create and enable a mod")
	var dir=mods.dir.path_join("raven_pack/data/custom_missions/raven_pack")
	t._save_mod()
	verify(DirAccess.get_files_at(dir).size()==2,"second save retains both files")
	var original=FileAccess.get_file_as_string(dir.path_join(DirAccess.get_files_at(dir)[0]))
	var result=t.Packs.save(ui.doc.plan,t.pack_id,DirAccess.get_files_at(dir)[0].get_basename())
	verify(result.has("error") and original==FileAccess.get_file_as_string(dir.path_join(DirAccess.get_files_at(dir)[0])),"duplicate key fails without overwrite")
	verify(mods.scan(mods.find_mod(t.pack_id).file)=="","normal mod scanner accepts pack")
	verify(t.Packs.entries().is_empty(),"disabled or unmounted mods are hidden")
	if arg=="local":
		var zip=mods.zip_of(mods.find_mod(t.pack_id).file)
		verify(ProjectSettings.load_resource_pack(zip,true),"mount scanned mod")
		mods.active.append(mods.find_mod(t.pack_id))
		verify(t.Packs.entries().size()==2,"discover both mounted missions")
		change_scene_to_file("res://menu.tscn")
		await scene_changed
		for i in 8:
			await process_frame
		var page=current_scene.get_node("CustomMissions")
		page.open_builder()  # (open() is GAME OPERATIONS' play list since 948003ec7)
		page._library()
		verify(page.library.get_child_count()>=3,"My Missions lists mod missions")
		page._choose_file(page.mod_files.keys()[0])
		verify(page.reader.plan.title=="Beacon" and not page.launch.disabled,"load a mod mission from My Missions")
	print("MISSION KIT SMOKE ",arg," errors=",errors)
	quit(errors)


func zip_button(t):
	for button in t.pane.find_children("*","Button",true,false):
		if button.text=="Export Mod ZIP":
			return button
	return null


func test_zip(temp,mods,game):
	change_scene_to_file("res://scripts/custom_missions/builder.tscn")
	await scene_changed
	var ui=current_scene
	var t=ui.workshop
	var dir=temp.path_join("Shared missions")
	DirAccess.make_dir_recursive_absolute(dir)
	t.zip_folder=dir
	t.open("Share")
	var button=zip_button(t)
	verify(button!=null,"Share has Export Mod ZIP")
	if not button:
		return
	button.pressed.emit()
	verify(not t.info.text.is_empty() and DirAccess.get_files_at(dir).is_empty(),"reject an empty plan without a file")
	var plan=JSON.parse_string(FileAccess.get_file_as_string("res://data/ndiv_five_lanterns.json"))
	plan.title="Évacuation / 第五章: convoy?"
	ui.doc.reset(plan)
	t.open("Share")
	for i in 5:
		await process_frame
	button=zip_button(t)
	verify(button.is_visible_in_tree() and t.scroll.get_global_rect().encloses(button.get_global_rect()),"ZIP button in view at 1280x720")
	var enabled=game.get_setting("mods","enabled",[]).duplicate()
	var saved=ui.doc.saved
	var briefing=t.pane.find_children("*","TextEdit",true,false)[0]
	briefing.grab_focus()
	briefing.text="Keep five tanks alive. 最後の便"
	button.pressed.emit()
	var path=t.last_zip
	verify(t.reveal_zip.visible and FileAccess.file_exists(path) and path.get_base_dir()==dir,"single click creates ZIP and offers its location")
	if not FileAccess.file_exists(path):
		print(t.info.text)
		return
	var manifest=mods.read_manifest(path)
	verify(manifest.ok and manifest.name==plan.title and mods.scan(path)=="","normal scanner accepts ZIP with sanitized filename and original title")
	verify(ui.doc.path=="" and ui.doc.saved==saved and ui.doc.encode()!=saved,"sharing keeps the unsaved draft")
	var key=t.Packs.slug(plan.title)
	var resource="data/custom_missions/"+manifest.id+"/"+key+".json"
	var zip=ZIPReader.new()
	var opened=zip.open(path)==OK
	verify(opened,"ZIP reopens")
	if not opened:
		return
	var files=Array(zip.get_files()).filter(func(f): return not f.ends_with("/"))
	verify(files.size()==2 and "mod.json" in files and resource in files,"only the manifest and one mission")
	verify(zip.read_file(resource).get_string_from_utf8()==ui.doc.encode() and ui.doc.plan.briefing==briefing.text,"includes current briefing, orders, events and unsaved edits")
	zip.close()
	var hash_before=FileAccess.get_sha256(path)
	button.pressed.emit()
	verify(t.last_zip!=path and FileAccess.file_exists(t.last_zip) and mods.read_manifest(t.last_zip).id==manifest.id,"repeat uses a fresh filename and stable ID")
	verify(t.Packs.package(ui.doc.plan,manifest.id,key,path).has("error") and FileAccess.get_sha256(path)==hash_before,"no overwrite on duplicate path")
	verify(t.Packs.package(ui.doc.plan,"../unsafe",key,dir.path_join("unsafe.zip")).has("error"),"block unsafe mod ID")
	verify(DirAccess.get_files_at(dir).size()==2 and game.get_setting("mods","enabled",[])==enabled and mods.active.is_empty(),"no temporary files or mod activation")
	# Simulate receiving one ZIP in the normal mods directory.
	DirAccess.make_dir_recursive_absolute(mods.dir)
	var received=mods.dir.path_join(path.get_file())
	verify(DirAccess.copy_absolute(path,received)==OK,"recipient copies the ZIP intact")
	mods.refresh()
	var pack=mods.find_mod(manifest.id)
	verify(pack.get("ok",false) and mods.scan(received)=="" and ProjectSettings.load_resource_pack(received,true),"recipient mounts the ZIP")
	if pack.is_empty():
		return
	mods.active.append(pack)
	change_scene_to_file("res://menu.tscn")
	await scene_changed
	for i in 8:
		await process_frame
	var page=current_scene.get_node("CustomMissions")
	page.open_builder()  # (open() is GAME OPERATIONS' play list since 948003ec7)
	page._library()
	var res_path="res://"+resource
	verify(page.mod_files.has(res_path),"My Missions lists the exported ZIP")
	if page.mod_files.has(res_path):
		page._choose_file(res_path)
		verify(not page.launch.disabled and page.reader.plan.title==plan.title and page.reader.plan.events.size()==plan.events.size(),"recipient can play the shared mission")
