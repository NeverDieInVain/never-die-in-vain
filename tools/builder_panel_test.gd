extends SceneTree
## The MISSION BUILDER's right-hand panel settles (issue #5): its scroll bar coming and going must not change the width its warnings wrap in.
## When it did, a warning one line longer without the bar switched the bar on and off for good inside one frame, and the game crashed.
##   godot --headless --audio-driver Dummy --path . -s tools/builder_panel_test.gd -- --no-mods
## The width is checked first and the test stops there if it moves: going on would hang the run instead of failing it.
## The two widths a warning had before the fix: the panel's column without the scroll bar, and with it.
const NARROW := 386.0
const WIDE := 388.0
## The mission from the issue. The order of its units is part of it: the warning names them in it.
const MISSION := """{"format":"ndiv.variant.1","title":"PANEL LOOP REPRO","base":"hunt_laser_horde","zone":"sakaigawa","grade":"B","seed":"fresh","changes":{"place":{"add":{
"herd_1":{"kind":"herd","at":[973,-1074],"count":800,"mix":"mixed"},"herd_2":{"kind":"herd","at":[-1200,-1700],"count":1000,"mix":"mixed"},
"laserclass_1":{"kind":"laser","at":[1137,-1148],"count":1},"generator_1":{"kind":"generator","at":[520,-1857],"count":100,"rate":60},
"generator_2":{"kind":"generator","at":[-544,-74],"count":150,"rate":60},"herd_3":{"kind":"herd","at":[-695,-1783],"count":500,"mix":"mixed"},
"herd_4":{"kind":"herd","at":[-538,-585],"count":400,"mix":"mixed"},"laserclass_2":{"kind":"laser","at":[461,-879],"count":8},
"generator_3":{"kind":"generator","at":[-38,-222],"count":100,"rate":60},"herd_5":{"kind":"herd","at":[1053,-1468],"count":300,"mix":"mixed"},
"herd_6":{"kind":"herd","at":[1053,-1327],"count":1000,"mix":"mixed"},"laserclass_3":{"kind":"laser","at":[904,-1458],"count":3}}}}}"""
var bad := 0
var ed


func _initialize() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


func finish() -> void:
	print("BUILDER PANEL TEST: %s" % ("PASS" if bad == 0 else "FAIL"))
	quit(1 if bad > 0 else 0)


func frames(n := 3) -> void:
	for i in n:
		await process_frame


func bar() -> bool:
	return ed.sel_scroll.get_v_scroll_bar().visible


## Its height in a column this wide.
func tall(c: Control, wide: float) -> float:
	var d: Control = c.duplicate(0)
	ed.add_child(d)
	d.show()
	d.size = Vector2(wide, 0)
	await frames()
	var h := d.get_combined_minimum_size().y
	d.queue_free()
	return h


func _run() -> void:
	root.get_node("Pilots")._slots_test = true
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://menu.tscn")
	await scene_changed
	await frames(30)
	var ops = current_scene.get_node("GameOperations")
	ops.open()
	await frames(10)
	ed = ops.desk
	ed._page("units")
	await frames()

	# The list's rows out, one filler in their place: its height is ours to set.
	for c in ed.sel_box.get_children():
		c.hide()
	var filler := Control.new()
	filler.custom_minimum_size.x = ed.menu.COL_W  # (as its real rows are: _wrap)
	ed.sel_box.add_child(filler)
	for c: Control in [ed.crowd_l, ed.issue_b]:
		var what := "the warning" if c == ed.crowd_l else "TO FIX"
		ed.crowd_l.hide()
		ed.issue_b.hide()
		c.text = "x"
		c.show()
		filler.custom_minimum_size.y = 50
		await frames()
		var without := c.size.x
		ok(not bar(), "%s, a short list: no scroll bar" % what)
		filler.custom_minimum_size.y = 3000
		await frames()
		ok(bar(), "%s, a long list: a scroll bar" % what)
		ok(is_equal_approx(without, c.size.x), "%s is as wide with the scroll bar as without: %.0f and %.0f px" % [what, c.size.x, without])
	if bad > 0:
		finish()
		return

	# A text that wraps to another line in the narrower column, and the list's height swept over where the bar comes in.
	for c: Control in [ed.crowd_l, ed.issue_b]:
		var what := "the warning" if c == ed.crowd_l else "TO FIX"
		ed.crowd_l.hide()
		ed.issue_b.hide()
		c.show()
		var step := 0.0
		for n in range(20, 400):
			c.text = "n".repeat(n) if c is Button else "n ".repeat(n / 2) + "n".repeat(n % 7)
			step = await tall(c, NARROW) - await tall(c, WIDE)
			if step > 0.0:
				break
		ok(step > 0.0, "%s: a text %.0f px taller at %.0f than at %.0f" % [what, step, NARROW, WIDE])
		filler.custom_minimum_size.y = 50
		await frames()
		var room := int(ed.sel_scroll.size.y)
		var seen := {}
		for y in range(room - int(step) - 3, room + int(step) + 4):
			filler.custom_minimum_size.y = y
			await frames(2)
			seen[bar()] = true
		ok(seen.size() == 2, "%s: swept over the height where the bar comes in, and it settled each time" % what)

	# The mission that crashed 0.7.12 and 0.8.0 as UNITS was clicked.
	ops._open_doc(JSON.parse_string(MISSION), "")
	await frames(5)
	ed = ops.desk
	ed._tab("units")
	await frames(10)
	ok(ed.page == "units" and ed.crowd_l.visible, "the issue's mission opens on UNITS, with its warning up")
	finish()
