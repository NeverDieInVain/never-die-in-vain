extends Node
## Installed by Menu._build. Uses the same focus, scrolling and back stack as Sorties.
const Reader = preload("res://scripts/custom_missions/plan.gd")
const EXAMPLES = ["res://data/ndiv_last_line.json", "res://data/ndiv_quick_contact.json",
	"res://data/ndiv_five_lanterns.json"]
const SCENE = "res://custom_mission.tscn"
const EditorDoc = preload("res://scripts/custom_missions/document.gd")
const BUILDER = "res://scripts/custom_missions/builder.tscn"
var menu
var page
var library
var my_missions
var mod_files = {}
var picker: FileDialog
var details: Label
var fly: Button
var launch: Button
var edit: Button
var source = ""
var reader = Reader.new()


func setup(host, main):
	menu = host
	name = "CustomMissions"
	main.add_child(menu._button("CUSTOM MISSIONS", open))
	page = menu._page_box("missions", "// CUSTOM MISSIONS")
	page.add_child(menu._button("MISSION BUILDER", build.bind(false)))
	library = menu._page_box("mission_files", "// MY MISSIONS")
	my_missions = menu._button("MY MISSIONS", _library)
	page.add_child(my_missions)
	page.add_child(menu._button("OPEN MISSION JSON…", browse))
	if examples_shown():
		page.add_child(menu._button("LAST LINE AT NAKAMURA", select.bind(EXAMPLES[0])))
		page.add_child(menu._button("CONTACT AT THE CROSSING", select.bind(EXAMPLES[1])))
		page.add_child(menu._button("FIVE LANTERNS AT SAKAIGAWA", select.bind(EXAMPLES[2])))
		var watch = "res://data/ndiv_ashfall_last_watch.json"
		if Reader.Ops.MAPS.has("ashfall") and FileAccess.file_exists(watch):
			page.add_child(menu._button("ASHFALL   /   LAST WATCH",select.bind(watch)))
	page.add_child(menu._spacer(7))
	details = menu._label("", 15, menu.CYAN)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.custom_minimum_size.x = menu.COL_W - 18
	page.add_child(details)
	fly = menu._button("FLY MISSION", start.bind(true))
	fly.clip_text = true
	page.add_child(fly)
	launch = menu._button("WATCH BATTLE", start)
	page.add_child(launch)
	edit = menu._button("EDIT SELECTED MISSION", build.bind(true))
	page.add_child(edit)
	page.add_child(menu._button("BACK", menu._show_page.bind("main")))
	picker = FileDialog.new()
	picker.title = "Open an NDIV mission plan"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.use_native_dialog = true
	picker.filters = PackedStringArray(["*.json,*.ndiv ; NDIV missions"])
	picker.file_selected.connect(select)
	add_child(picker)
	if builder_shown():
		get_window().files_dropped.connect(_drop)
	if Game.has_meta("builder_file"):
		_return_from_builder.call_deferred()


func _return_from_builder():
	var saved = Game.get_meta("builder_file")
	Game.remove_meta("builder_file")
	open_builder()
	if saved:
		select(saved)


func build(existing: bool):
	if menu._leaving or (existing and launch.disabled):
		return
	var doc = EditorDoc.new()
	if existing:
		doc.reset(reader.plan, source)
	Game.set_meta("builder_open", doc)
	menu._leave(BUILDER)


## The main menu's CUSTOM MISSIONS: the game operations to pick and fly (the Developer 2026-12-20: "your mission builder
## should go in developer menu area, and then custom missions option somewhere on main menu"). Making them: DEVELOPER
## MENU > MISSION BUILDER.
func open():
	menu.get_node("GameOperations").play_mod("")


## This page (the old MISSION BUILDER's plans): DEVELOPER MENU > OLD MISSION BUILDER, in the project only (builder_shown).
func open_builder():
	if not builder_shown():
		return
	mod_files = preload("res://scripts/custom_missions/mission_packs.gd").entries()
	my_missions.visible = not _files().is_empty() or not mod_files.is_empty()
	menu._show_page("missions")
	if source == "":
		if examples_shown():
			select(EXAMPLES[0])
		else:
			_none_selected()


## The MISSION BUILDER page (its plans, files, examples and WATCH BATTLE): the project only. 0.7.9 ships GAME OPERATIONS
## as CUSTOM MISSIONS (the Developer 2026-12-19: "make sure your version is what will eventually be in game for 0.7.9"),
## so an exported build's CUSTOM MISSIONS opens it straight away and never shows this page. --examples-as-build: as a build.
static func builder_shown() -> bool:
	return examples_shown()


## The built-in missions are the Developer's test missions for now (2026-12-19: "hold them back until i get a better one
## built"): on the page when the game runs from the project, never in an exported build. --examples-as-build: the build's page.
static func examples_shown() -> bool:
	return not OS.has_feature("template") and not "--examples-as-build" in OS.get_cmdline_user_args()


## Nothing picked yet (an exported build: no built-in mission to start on).
func _none_selected():
	details.text = ""
	details.tooltip_text = ""
	launch.disabled = true
	fly.visible = false
	edit.disabled = true
	menu._fit_page()


func _files() -> Array:
	var folder = EditorDoc.folder()
	var files = []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension().to_lower() in ["json","ndiv"]:
			files.append(folder.path_join(file))
	return files


func _library():
	for child in library.get_children():
		library.remove_child(child)
		child.queue_free()
	var files = _files()
	var modified = {}
	for file in files:
		modified[file] = FileAccess.get_modified_time(file)
	files.sort_custom(func(a,b): return modified[a] > modified[b])
	for file in files:
		var caption = file.get_file().get_basename().trim_prefix("NDIV - ")
		var b = menu._button(caption, _choose_file.bind(file))
		b.clip_text = true
		b.tooltip_text = file
		library.add_child(b)
	for file in mod_files:
		var pack = mod_files[file]
		var caption = pack.file.get_basename().replace("_"," ").capitalize()
		var b = menu._button("[%s]  %s" % [pack.name,caption],_choose_file.bind(file))
		b.clip_text = true
		b.tooltip_text = pack.name+"   /   "+pack.file
		library.add_child(b)
	library.add_child(menu._button("BACK", open))
	menu._show_page("mission_files")
	menu._pilot.hide()


func _choose_file(file):
	open()
	select(file)
	if not launch.disabled:
		(fly if fly.visible else launch).grab_focus.call_deferred()


func _unhandled_input(event):
	if menu and menu._page == "mission_files" and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		open()


func _drop(paths: PackedStringArray):
	if menu._page == "missions" and paths.size() == 1 and not menu._leaving:
		select(paths[0])


func browse():
	picker.current_dir = EditorDoc.folder()
	picker.popup_centered_ratio(0.8)


func select(path: String):
	source = path
	details.tooltip_text = ""
	launch.disabled = true
	fly.visible = false
	edit.disabled = true
	if not reader.read(path):
		details.text = "CANNOT LOAD    /    " + path.get_file().left(46) + "\n" + reader.error
		details.add_theme_color_override("font_color", Color("ffb19b"))
		menu._fit_page()
		return
	var plan = reader.plan
	var seats = 0
	var beta = 0
	var allies = 0
	for id in plan.groups:
		var g = plan.groups[id]
		if id in plan.start.takeover:
			seats += int(g.count)
		if g.get("reserve",false) or g.get("arrival_s",0)>0:
			continue
		if g.unit == "beta_mixed":
			beta += int(g.count)
		else:
			allies += int(g.count)
	var mode = "SANDBOX"
	if not plan.objectives.is_empty():
		var first = plan.objectives[0]
		mode = "Protect %s for %02d:%02d" % [first.group.to_upper(),int(first.seconds)/60,int(first.seconds)%60]
		if plan.objectives.size() > 1:
			mode += "   +%d" % (plan.objectives.size() - 1)
	elif not plan.get("events",[]).is_empty():
		mode = "Follow CP orders"
	var group = Reader.opening_flight(plan)
	fly.visible = group != ""
	var access = "Spectator only" if not seats else "Flyable reinforcements arrive later."
	if fly.visible:
		var unit = "F-15" if plan.groups[group].unit=="f15" else "F-4"
		fly.text = "FLY MISSION    /    " + Reader.lead(plan,group)
		access = unit
	details.add_theme_color_override("font_color", menu.CYAN)
	details.text = "%s   /   %s\n%s\nOpening forces   ·   %d allies   ·   %d BETA" % [plan.title.strip_edges(),access,mode,allies,beta]
	details.tooltip_text = plan.get("briefing","")
	launch.disabled = false
	edit.disabled = false
	menu._fit_page()


func start(pilot = false):
	if launch.disabled or menu._leaving:
		return
	# Launch precisely the validated preview, even if a generator rewrites the file.
	Net.leave()
	Game.set_meta("custom_battle", {"plan": reader.plan, "catalogue": reader.catalogue, "fly": pilot})
	menu._leave(SCENE)
