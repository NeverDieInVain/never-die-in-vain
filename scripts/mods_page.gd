extends RefCounted
## The main menu's MODS page (page "mods", built by menu.gd): every mod in the mods folder (Mods, scripts/mods.gd), a
## tick box each, its name / version / author and what happened to it, UP / DN for the load order (the last one wins
## where two mods change the same file). Ticks and order save to [mods] enabled / order; they apply on the next launch.
## NEW MOD (the Developer 2026-12-04): a name, and mods/<id>/ is made with mod.json, README.txt and CHANGELOG.txt (Mods.create_mod)
## for the tools' SAVE TO <NAME> MOD (ModSavePanel) to write into, or for files put in by hand.
## REQUIRES (MOD COMPATIBILITY, the Developer 2026-12-21; mod.json "requires", Mods.needs_missing): ticking a mod ticks the
## mods it needs, unticking one unticks the mods that need it, and a ticked mod missing one says so. The list is the load
## order, a mod's needs above it (Mods.ordered); UP / DN never move a mod above one it needs.

var menu  # the main menu (scripts/menu.gd): its page / button / label makers
var page: VBoxContainer
var rows: VBoxContainer
var note: Label
var new_name: LineEdit
var _built := false  # (the page is made with the menu: the mods are looked over when it's first opened)
var _all := {}  # mod ids whose problems are all shown (SHOW ALL)
const SHOWN := 8  # of a mod's problems, till SHOW ALL
var apply_btn: Button  # APPLY: RESTART NOW (shown while the ticks differ from what's loaded)


func build(m) -> void:
	menu = m
	page = m._page_box("mods", "// MODS")
	# WIDE (the Developer 2026-12-26: "very cramped", "use more of the title screen"): the mods on the left, scrolling in their own
	# box; the page's words and buttons beside them, always in sight.
	var cols: Array[VBoxContainer] = m.wide_columns(page)
	rows = cols[0]
	rows.add_theme_constant_override("separation", 14)
	var side := cols[1]
	note = m.side_text("", Color(m.AMBER, 0.85))
	side.add_child(note)
	side.add_child(m._spacer(6))
	# APPLY: RESTART NOW (the Developer 2026-12-14: "if i tick to enable them, I think it needs a restart of the game to
	# actually apply the mod"; 2026-12-15: "yes"): mods are packs laid over the game's files before anything else loads, so
	# they can only change at a launch; this closes the game and starts it again, as it was started.
	apply_btn = m._button("APPLY: RESTART NOW", _restart)
	apply_btn.visible = false
	side.add_child(apply_btn)
	var nr := HBoxContainer.new()
	new_name = LineEdit.new()
	new_name.placeholder_text = "new mod's name"
	new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_name.max_length = 60
	nr.add_child(new_name)
	nr.add_child(m._button("NEW MOD", _new_mod))
	side.add_child(nr)
	side.add_child(m._button("CUSTOM PILOTS", func(): m.custom_page.fill(); m._show_page("custom")))  # (your own characters as pilots: scripts/custom_pilots_page.gd)
	side.add_child(m._button("TSF BUILDER", func(): m.open_tsf_builder()))  # (your own TSF model as a machine to fly: scripts/tsf_builder.gd)
	side.add_child(m._button("MAP IMPORT", func(): m.open_map_import()))  # (your own map from a height picture: scripts/map_import_page.gd)
	side.add_child(m._button("OPEN MODS FOLDER", func(): OS.shell_open(Mods.dir)))
	side.add_child(m._button("LOOK AGAIN", func(): Mods.refresh(); fill()))
	side.add_child(m._button("BACK", func(): m._show_page("main")))
	fill()
	_built = true
	for a in OS.get_cmdline_user_args():  # (test runs: --mods-tick=<id,id> presses those mods' tick boxes, in turn; with --menu-test=DIR:page=mods for a shot)
		if a.begins_with("--mods-tick=") and Mods.testing:
			for id in a.get_slice("=", 1).split(",", false):
				if not Mods.find_mod(id).is_empty():
					_toggle(Mods.find_mod(id))
					print("MODS PAGE: pressed %s: ticked %s" % [id, _enabled()])


func _enabled() -> Array:
	return Array(Game.get_setting("mods", "enabled", []))


func _order() -> Array:
	return Mods.ordered(Array(Game.get_setting("mods", "order", []))).map(func(x): return x.id).filter(func(x): return x != "")


func fill() -> void:
	if _built:
		Mods.look_over()  # (once a launch: each mod's problems, below)
	for c in rows.get_children():
		c.queue_free()
	var on := _enabled()
	var list := Mods.ordered(Array(Game.get_setting("mods", "order", [])))
	var loaded := Mods.active.map(func(x): return x.id)
	var want := list.filter(func(x): return x.ok and x.id in on).map(func(x): return x.id)
	var lines := PackedStringArray()
	if Mods.off_reason != "":
		lines.append(Mods.off_reason + ".")
	lines.append("Mods change the game's models, sounds, textures and data. They can't run code: a mod carrying any is refused.")
	if list.is_empty():
		lines.append("No mods found. Put mod .zip files in the mods folder (OPEN MODS FOLDER), or make your own: NEW MOD.")
	# FILE CLASHES (Mods.clashes, the Developer 2026-12-19): two ticked mods with the same file; the lower one's is used
	for c: Dictionary in Mods.clashes(list.filter(func(x): return x.ok and x.id in on)):
		var fs: PackedStringArray = c["files"]
		lines.append("FILE CLASH: %s and %s both change %s%s. %s's version is used because it's lower in the list." % [c["a"].name, c["b"].name,
			fs[0], (" and %d more file%s" % [fs.size() - 1, "s" if fs.size() > 2 else ""]) if fs.size() > 1 else "", c["b"].name])
	for md: Dictionary in list.filter(func(x): return x.ok and x.id in on):  # (REQUIRES: a ticked mod that won't load)
		var miss := Mods.needs_missing(md, on, want)
		if not miss.is_empty():
			lines.append("%s WON'T LOAD: it needs %s." % [md.name, ", ".join(miss)])
	var ill := loaded.filter(func(id): return Mods.problems.has(id)).size()
	if ill > 0:
		lines.append("%s. The rest of the mod still works. What the game left out or changed is listed under it." % ("1 mod has problems" if ill == 1 else "%d mods have problems" % ill))
	var due: bool = want != loaded and Mods.off_reason == ""
	if due:
		lines.append("RESTART THE GAME to apply your changes: APPLY: RESTART NOW does it for you.")
	if apply_btn != null:
		apply_btn.visible = due
	note.text = "\n".join(lines)
	for i in list.size():
		var md: Dictionary = list[i]
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		var line := HBoxContainer.new()
		var ticked: bool = md.id in on and md.id != ""
		var t: Button = menu._button("%s %s  %s%s" % ["[X]" if ticked else "[  ]", md.name, ("v" + md.version) if md.version != "" else "",
			"  (folder)" if md.get("folder", false) else ""], Callable())
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.clip_text = true
		t.disabled = not md.ok and not ticked
		t.pressed.connect(_toggle.bind(md))
		line.add_child(t)
		if md.id != "":
			var up: Button = menu._button("UP", func(): _move(md.id, -1))
			up.disabled = i == 0 or list[i - 1].id in md.get("requires", [])  # (never above a mod it needs)
			line.add_child(up)
			var dn: Button = menu._button("DN", func(): _move(md.id, 1))
			dn.disabled = i == list.size() - 1 or md.id in list[i + 1].get("requires", [])
			line.add_child(dn)
		box.add_child(line)
		var info := PackedStringArray()
		if String(md.get("author", "")) != "":
			info.append("by " + md.author)
		var miss := Mods.needs_missing(md, on, want) if ticked and md.ok else PackedStringArray()
		info.append(_status(md, ticked, md.id in loaded) if miss.is_empty() else "NEEDS " + ", ".join(miss))
		if not (md.get("requires", []) as Array).is_empty():
			info.append("needs: " + ", ".join((md.requires as Array).map(func(r): return String(Mods.find_mod(r).get("name", r)))))
		if not (md.get("settings", []) as Array).is_empty():
			info.append("HAS SETTINGS: SETTINGS > MOD SETTINGS" if md.id in loaded else "HAS SETTINGS")
		if String(md.get("description", "")) != "":
			info.append(md.description)
		var l: Label = menu._label("   ".join(info), 14, Color(menu.CYAN, 0.75) if md.ok and miss.is_empty() else Color(1.0, 0.45, 0.35))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_inset(l))
		if md.id in loaded:
			_problems(md, box)
		rows.add_child(box)


## A line under a mod's name, in line with the name.
func _inset(l: Label) -> MarginContainer:
	var c := MarginContainer.new()
	c.add_theme_constant_override("margin_left", 18)
	c.add_child(l)
	return c


## PROBLEMS (0.8.0, the Developer 2026-12-26; Mods.problems): what a loaded mod asked for and didn't get, under its line.
func _problems(md: Dictionary, box: VBoxContainer) -> void:
	var bad: Array = Mods.problems.get(md.id, [])
	if bad.is_empty():
		return
	var n := bad.size() if _all.has(md.id) else mini(bad.size(), SHOWN)
	var l: Label = menu._label("\n".join(bad.slice(0, n).map(func(s): return "- " + String(s))), 14, Color(menu.AMBER, 0.95))
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (file names and keys)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", 5)
	box.add_child(_inset(l))
	if bad.size() > SHOWN:
		box.add_child(menu._button("SHOW FEWER" if _all.has(md.id) else "SHOW ALL %d PROBLEMS" % bad.size(), func():
			if not _all.erase(md.id):
				_all[md.id] = true
			fill()))


func _new_mod() -> void:
	var r := Mods.create_mod(new_name.text)
	fill()
	if r.has("error"):
		note.text = "Couldn't make the mod: %s." % r.error
		return
	new_name.text = ""
	# (The tools that SAVE TO ... MOD are named while the Developer Menu is in builds: menu.gd DEV_MENU_IN_BUILDS.)
	note.text = "Made mods/%s/ (mod.json, README.txt, CHANGELOG.txt). Save into it from POSE LAB, CLOTHING STUDIO or COCKPIT POSER (SAVE TO ... MOD), or put files in it at the game's paths. Tick it and restart to play with it." % r.id


## Close the game and start it again with the same arguments (a build: none), so the ticked mods load. The renderer the player
## launched with comes back too (Game.launch_renderer_args: a shortcut's --rendering-method / --rendering-driver).
func _restart() -> void:
	var renderer := Game.launch_renderer_args()
	var args := Array(renderer) + Array(VrRig.launch_args()) + Array(OS.get_cmdline_args())
	var user := Array(OS.get_cmdline_user_args())
	if not user.is_empty() and not "--" in args:
		args.append("--")
		args.append_array(user)
	LogBatch.out("MODS: restarting to apply (%d arguments; renderer kept: %s)" % [args.size(), " ".join(renderer) if not renderer.is_empty() else "none needed"])
	Net.leave()
	OS.set_restart_on_exit(true, PackedStringArray(args))
	menu.get_tree().quit()


func _status(md: Dictionary, ticked: bool, loaded: bool) -> String:
	if not md.ok:
		return String(md.status)
	if loaded:
		if ticked and Mods.problems.has(md.id):
			var n: int = Mods.problems[md.id].size()
			return "LOADED, 1 PROBLEM" if n == 1 else "LOADED, %d PROBLEMS" % n
		return "LOADED" if ticked else "LOADED (off from the next launch)"
	return "ON from the next launch" if ticked else "off"


func _toggle(md: Dictionary) -> void:
	var on := _enabled()
	var also: Array = []  # (REQUIRES: the other mods' names, ticked or unticked with it)
	if md.id in on:
		_untick(md.id, on, also)
	elif md.ok:
		_tick(md, on, also)
	Game.set_setting("mods", "enabled", on)
	Game.set_setting("mods", "order", _order())
	fill()
	if not also.is_empty():
		var names := ", ".join(PackedStringArray(also))
		var one := also.size() == 1
		note.text = ("Ticked %s too: %s needs %s.\n" % [names, md.name, "it" if one else "them"] if md.id in on else
			"Unticked %s too: %s %s %s.\n" % [names, "it" if one else "they", "needs" if one else "need", md.name]) + note.text


## Ticks md after checking it (now, so a refused mod says so before the restart), and the mods it needs, theirs too, each
## found and checked; one that isn't found or is refused stays off and MODS says md WON'T LOAD.
func _tick(md: Dictionary, on: Array, also: Array) -> void:
	if md.id in on or not md.ok:
		return
	note.text = "Checking %s..." % md.name
	var why := Mods.scan(md.file)
	if why != "":
		md.ok = false
		md.status = "REFUSED: " + why
		return
	on.append(md.id)
	for r: String in md.get("requires", []):
		var d := Mods.find_mod(r)
		if not d.is_empty() and not r in on:
			_tick(d, on, also)
			if r in on:
				also.append(d.name)


## Unticks id, and every ticked mod that needs it (theirs too).
func _untick(id: String, on: Array, also: Array) -> void:
	on.erase(id)
	for d: Dictionary in Mods.found:
		if d.id in on and id in d.get("requires", []):
			also.append(d.name)
			_untick(d.id, on, also)


func _move(id: String, step: int) -> void:
	var order := _order()
	var i := order.find(id)
	var j := i + step
	if i < 0 or j < 0 or j >= order.size():
		return
	order[i] = order[j]
	order[j] = id
	Game.set_setting("mods", "order", order)
	fill()
