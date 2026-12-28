extends Control
## Full-screen mission authoring. No world objects are created before Play.
const Document = preload("res://scripts/custom_missions/document.gd")
const Workshop = preload("res://scripts/custom_missions/mission_tools.gd")
var workshop
var zone_label
var multi = []
var copied = []
var run_trial = false
var watch_button
var trial_result = {}
const Plot = preload("res://scripts/custom_missions/plot.gd")
const MENU = "res://menu.tscn"
const SORTIE = "res://custom_mission.tscn"
const BG = Color("08121a")
const PANEL = Color("0e1e29")
const TILE = Color("172e3d")
const BORDER = Color("294353")
const PALE = Color("edf6f9")
const DIM = Color("9bb6c6")
const CYAN = Color("68dfed")
const GOLD = Color("ffcb78")
const CORAL = Color("ff917d")
const EXPAND = Control.SIZE_EXPAND_FILL

var doc
var academy = preload("res://scripts/custom_missions/academy.gd").new()
var board
var plot
var title
var seed_box
var status
var state
var tool_hint
var empty
var inspector
var group_name
var group_type
var formation
var number
var spacing
var spacing_label
var heading
var arrival
var takeover
var protect
var objectives
var orders
var order_title
var force_list
var force_count
var focus_button
var force_stats
var force_scroll
var details_scroll
var palette = {}
var commands = {}
var undo_button
var redo_button
var launch
var save_button
var save_copy
var open_dialog: FileDialog
var save_dialog: FileDialog
var confirm: ConfirmationDialog
var pending: Callable
var leaving = false
var dirty = false
var updating = false
var old_zone
var old_version
var strong
var time_limit = 0


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Game.fps_counter:
		Game.fps_counter.set_mode(0)
	old_zone = Terrain.zone
	old_version = Terrain.version
	Terrain.set_version(3)

	var restore = {}
	if Game.has_meta("builder_return"):
		restore = Game.get_meta("builder_return")
		Game.remove_meta("builder_return")
		doc = restore.doc
	elif Game.has_meta("builder_open"):
		doc = Game.get_meta("builder_open")
		Game.remove_meta("builder_open")
	else:
		doc = Document.new()
	Terrain.set_zone(doc.plan.map)
	trial_result = restore.get("result",{})
	strong = FontVariation.new()
	strong.base_font = ThemeDB.fallback_font
	strong.variation_embolden = 0.65
	_board()
	_dialogs()
	workshop = Workshop.new()
	add_child(workshop)
	workshop.setup(self)
	academy.resume(restore)
	resized.connect(_resize)
	_resize()
	after(true)
	get_window().files_dropped.connect(_drop)
	await get_tree().process_frame
	await get_tree().process_frame
	if restore:
		plot.center = restore.center
		plot.metres = restore.metres
		plot.project()
		notice("Back from test flight. Your plan is unchanged.")
		if trial_result:
			workshop.open("Review")
	else:
		plot.fit()


func _exit_tree():
	if Game.fps_counter:
		Game.fps_counter.set_mode(int(Game.gfx("fps")))
	# Even a direct launch from the editor starts a fresh, unmodified terrain.
	Terrain.set_zone(old_zone)
	Terrain.set_version(old_version)


func _resize():
	var factor = clampf(minf(size.x / 1190.0, size.y / 696.0), 0.35, 1.8)
	board.scale = Vector2.ONE * factor
	board.size = size / factor
	if workshop:
		workshop.scale = board.scale
		workshop.size = board.size


func _box(color, edge = Color.TRANSPARENT, margin = 0, vert = 0):
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(1 if edge.a > 0 else 0)
	box.set_corner_radius_all(3)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = vert
	box.content_margin_bottom = vert
	return box


func _add(parent, node, wide = false, tall = false):
	if wide:
		node.size_flags_horizontal = EXPAND
	if tall:
		node.size_flags_vertical = EXPAND
	parent.add_child(node)
	return node


func _row(parent, gap = 6, wide = false):
	var b = _add(parent, HBoxContainer.new(), wide)
	b.add_theme_constant_override("separation", gap)
	return b


func _col(parent, gap = 6, wide = false, tall = false):
	var b = _add(parent, VBoxContainer.new(), wide, tall)
	b.add_theme_constant_override("separation", gap)
	return b


func _panel(parent, width = 0, pad = 14, vert = 12, color = PANEL):
	var p = _add(parent, PanelContainer.new())
	p.custom_minimum_size.x = width
	p.add_theme_stylebox_override("panel", _box(color, Color.TRANSPARENT, pad, vert))
	return p


func _scroll(parent):
	var sc = _add(parent, ScrollContainer.new(), true, true)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	return sc


func _label(parent, text, px = 14, tint = PALE, heavy = false, wide = false):
	var l = _add(parent, Label.new(), wide)
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", tint)
	if heavy:
		l.add_theme_font_override("font", strong)
	if wide:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _rule(parent):
	var line = _add(parent, ColorRect.new())
	line.color = BORDER
	line.custom_minimum_size.y = 1


func _paint(btn, tint, active = false):
	var base = tint if active else TILE
	var ink = BG if active else tint
	btn.add_theme_stylebox_override("normal", _box(base, Color.TRANSPARENT, 9, 5))
	btn.add_theme_stylebox_override("hover", _box(base.lightened(0.11), tint, 9, 5))
	btn.add_theme_stylebox_override("pressed", _box(base.darkened(0.13), tint, 9, 5))
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		btn.add_theme_color_override(key, ink)


func _btn(parent, text, action, tint = PALE, wide = false, tip = ""):
	var b = _add(parent, Button.new(), wide)
	b.text = text
	b.custom_minimum_size.y = 32
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_font_override("font", strong)
	b.add_theme_stylebox_override("disabled", _box(Color("132430"), Color.TRANSPARENT, 9, 5))
	b.add_theme_color_override("font_disabled_color", Color("5d7684"))
	_paint(b, tint)
	b.tooltip_text = tip
	b.pressed.connect(action)
	return b


func _line(parent, tip, length, px = 15):
	var field = _add(parent, LineEdit.new(), true)
	field.max_length = length
	field.placeholder_text = tip
	field.tooltip_text = tip
	field.add_theme_font_size_override("font_size", px)
	field.text_submitted.connect(func(_value): field.release_focus())
	return field


func _spin(parent, lo, hi, callback, width = 80):
	var s = _add(parent, SpinBox.new(), true)
	s.min_value = lo
	s.max_value = hi
	s.custom_minimum_size = Vector2(width, 30)
	s.value_changed.connect(callback)
	var edit = s.get_line_edit()
	edit.add_theme_font_size_override("font_size", 14)
	edit.select_all_on_focus = true
	# SpinBox uses the embedded LineEdit's submit/focus exit for typed values.
	edit.text_submitted.connect(func(_v): edit.release_focus())
	return s


func _field(parent, caption, lo, hi, key):
	var box = _col(parent, 3, true)
	var label = _label(box, caption, 13, DIM)
	if key == "spacing":
		spacing_label = label
	return _spin(box, lo, hi, _property.bind(key))


func _board():
	var bg = _add(self, ColorRect.new())
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board = _col(self, 3)
	board.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	board.theme = Theme.new()
	board.theme.default_font_size = 14
	board.theme.set_stylebox("normal","LineEdit",_box(BG,BORDER,8,5))
	board.theme.set_stylebox("focus","LineEdit",_box(Color.TRANSPARENT,CYAN,8,5))
	board.theme.set_color("font_color","LineEdit",PALE)
	board.theme.set_color("caret_color","LineEdit",CYAN)
	var bar = _row(_panel(board, 0, 14, 12), 8)
	_btn(bar, "‹  Menu", _guard.bind(_back), DIM)
	_label(bar, "MISSION BUILDER", 16, CYAN, true)
	title = _line(bar,"Mission title",100,17)
	title.focus_exited.connect(_commit_title)
	state = _label(bar,"",12,DIM)
	state.custom_minimum_size.x = 64
	_btn(bar,"New",_guard.bind(_new))
	_btn(bar,"Open",_open)
	undo_button = _btn(bar,"Undo",_undo.bind(false),DIM,false,"Ctrl + Z")
	redo_button = _btn(bar,"Redo",_undo.bind(true),DIM,false,"Ctrl + Y")
	save_button = _btn(bar,"Save",_save,CYAN,false,"Ctrl + S    /    Save to My Missions")
	save_copy = _btn(bar,"Save as…",_save_as,CYAN)
	watch_button = _btn(bar,"Watch",play,CYAN,false,"Shift + F5    /    Start in spectator mode")
	launch = _btn(bar,"▶   PLAY",play.bind(true),GOLD,false,"F5    /    Fly the lead TSF if one is available")
	launch.custom_minimum_size = Vector2(110,38)
	_paint(launch,GOLD,true)
	var tools = _row(_panel(board,0,12,4),5)
	for tab in Workshop.TABS:
		_btn(tools,tab,_open_workshop.bind(tab),CYAN if tab in ["Templates","Events"] else PALE,true)
	_btn(tools,"Help   F1",_open_workshop.bind("Help"),GOLD,true,"Mission Builder Academy and player manual")
	_btn(tools,"Duplicate",duplicate_selection,GOLD,false,"Ctrl + D   •   Ctrl drag to select several groups")
	_btn(tools,"Copy",copy_selection,DIM,false,"Ctrl + C")
	_btn(tools,"Paste",paste_selection,DIM,false,"Ctrl + V at the cursor")
	academy.setup(self)
	var body = _add(board, HBoxContainer.new(), true, true)
	body.add_theme_constant_override("separation",3)
	_left(_col(_panel(body,218),8))
	_center(_col(body,3,true,true))
	_right(_col(_panel(body,320),8))
	var foot = _row(_panel(board,0,16,8),10)
	status = _label(foot,"",13,DIM,false,true)
	force_stats = _label(foot,"",13,CYAN,true)


func _left(left):
	_label(left, "DEPLOY UNITS", 13, DIM, true)
	for k in doc.LABELS:
		var names = {"f4":"F-4    Phantom", "f15":"F-15    Eagle", "a10":"A-10    TSA", "mbt":"Type 9X    Tank", "beta_mixed":"Mixed BETA herd"}
		var b = _btn(left,"＋   "+names[k],_toggle.bind(k),CORAL if k=="beta_mixed" else CYAN)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 37
		b.tooltip_text = doc.reader.catalogue.units[k].name + "   /   Click to place on the map"
		palette[k] = b
	_rule(left)
	force_count = _label(left,"",13,DIM,true)
	force_scroll = _scroll(left)
	force_list = _col(force_scroll,4,true)
	_rule(left)
	var row = _row(left)
	_label(row,"Seed",13,DIM)
	seed_box = _spin(row,0,2147483647,_seed,126)
	seed_box.tooltip_text = "Random seed for this battle"


func _center(middle):
	var row = _row(_panel(middle,0,10,7))
	zone_label = _label(row,"",14,PALE,true,true)
	focus_button = _btn(row,"Formation",func(): plot.focus_formation(),CYAN,false,"Zoom in to see individual unit positions")
	_btn(row,"Fit",func(): plot.fit(),CYAN,false,"Frame all groups and routes")
	_btn(row,"Zone",_zone,DIM,false,"See the whole 32 km map")
	_btn(row,"−",func(): plot.zoom(1.4))
	_btn(row,"+",func(): plot.zoom(0.7))
	plot = Plot.new()
	plot.editor = self
	plot.doc = doc
	_add(middle,plot,true,true)
	var strip = _row(_panel(middle,0,12,8))
	tool_hint = _label(strip,"",13,PALE,false,true)
	_btn(strip,"Select",mode.bind(""),CYAN,false,"Leave placement and route drawing    /    Esc")


func _zone():
	plot.center = Vector2.ZERO
	plot.metres = 34000.0 / minf(plot.size.x,plot.size.y)
	plot.project()


func _right(side):
	var row = _row(side)
	_label(row,"GROUP INSPECTOR",13,DIM,true,true)
	_btn(row,"Delete",_delete,CORAL,false,"Delete the selected group and its objectives    /    Del")
	_rule(side)
	empty = _col(side,16,true,true)
	_label(empty,"Plan a battle",21,PALE,true)
	for text in ["1    Choose a unit, then click the map.", "2    Set its formation and heading.", "3    Draw a route and add orders.", "4    Save your plan or press Play."]:
		_label(empty,text,14,DIM)
	_rule(empty)
	_label(empty,"MAP CONTROLS",13,CYAN,true)
	_label(empty,"Wheel    Zoom at cursor\nMiddle drag    Pan\nShift    Place multiple groups\nRight click    Finish drawing",14,PALE)
	_label(empty,"No objectives? Play as a sandbox.",14,GOLD)
	details_scroll = _scroll(side)
	inspector = _col(details_scroll,7,true)
	var top = _row(inspector)
	group_name = _line(top,"Group ID",40)
	group_name.focus_exited.connect(_commit_name)
	group_type = _label(top,"",14,CYAN,true)
	var settings = _row(inspector,10)
	number = _field(settings,"Units",1,10000,"count")
	spacing = _field(settings,"Spacing (m)",1,8000,"spacing")
	var angle = _row(inspector,10)
	heading = _field(angle,"Heading (°)",0,359,"heading_deg")
	arrival = _field(angle,"Arrival (s)",0,86400,"arrival_s")
	var form_row = _row(inspector,10)
	_label(form_row,"Formation",14,DIM)
	formation = _add(form_row, OptionButton.new(),true)
	formation.add_theme_stylebox_override("normal",_box(TILE,BORDER,9,6))
	formation.item_selected.connect(func(i): _property(formation.get_item_text(i).to_lower(),"formation"))
	takeover = _add(inspector,CheckBox.new())
	takeover.text = "Allow player takeover"
	takeover.toggled.connect(_pilot)
	_rule(inspector)
	order_title = _label(inspector,"ORDERS",13,DIM,true)
	var route = _row(inspector)
	for verb in ["move","withdraw","advance"]:
		var caption = {"move":"Draw route", "withdraw":"Withdraw", "advance":"Draw advance"}[verb]
		commands[verb] = _btn(route,caption,_toggle.bind(verb),CYAN,true)
	var more = _row(inspector)
	commands.wait = _btn(more,"+  Wait",_command.bind("wait"),PALE,true)
	commands.hold = _btn(more,"+  Hold",_command.bind("hold"),PALE,true)
	orders = _col(inspector,4)
	_rule(inspector)
	protect = _btn(inspector,"+  Protect this group",_protect,GOLD)
	objectives = _col(inspector,4)


func _clear(container):
	for node in container.get_children():
		container.remove_child(node)
		node.queue_free()


func _roster():
	_clear(force_list)
	var allies = 0
	var enemies = 0
	var seats = 0
	for id in doc.plan.groups:
		var g = doc.plan.groups[id]
		var enemy = g.unit == "beta_mixed"
		if enemy:
			enemies += int(g.count)
		else:
			allies += int(g.count)
		if id in doc.plan.start.takeover:
			seats += int(g.count)
		var c = CORAL if enemy else CYAN
		var b = _btn(force_list, id.to_upper() + "    ×" + str(int(g.count)), _focus_group.bind(id), c)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.tooltip_text = id + "  /  " + doc.LABELS[g.unit] + "  /  Center map"
		_paint(b,c,doc.selected == id)
	force_count.text = "GROUPS    %d" % doc.plan.groups.size()
	var goals = "Sandbox" if not doc.plan.objectives else ("1 objective" if doc.plan.objectives.size()==1 else "%d objectives" % doc.plan.objectives.size())
	var events = doc.plan.get("events",[]).size()
	if events:
		goals = (goals+" + " if doc.plan.objectives else "")+("%d event" % events if events==1 else "%d events" % events)
	force_stats.text = "%d allies     %d BETA     %d seats      /      %s" % [allies,enemies,seats,goals]


func _properties():
	var g = doc.current()
	focus_button.disabled = g.is_empty()
	empty.visible = g.is_empty()
	details_scroll.visible = not g.is_empty()
	if not g:
		return
	var unit = doc.unit(g)
	var herd = unit.side == "beta"
	group_name.text = doc.selected
	group_type.text = doc.LABELS[g.unit]
	group_type.add_theme_color_override("font_color",CORAL if herd else CYAN)
	number.max_value = 10000 if herd else (16 if unit["class"] == "tsf" else 128)
	number.set_value_no_signal(g.count)
	spacing_label.text = "Width (m)" if herd else "Spacing (m)"
	spacing.set_value_no_signal(g.width_m if herd else g.spacing_m)
	heading.set_value_no_signal(g.heading_deg)
	arrival.set_value_no_signal(g.get("arrival_s",0))
	formation.clear()
	var rules = doc.reader.catalogue.rules[unit.side]
	for f in rules.formations:
		formation.add_item(f.capitalize())
	formation.select(rules.formations.find(g.formation))
	takeover.visible = unit["class"] == "tsf"
	takeover.set_pressed_no_signal(doc.selected in doc.plan.start.takeover)
	for k in commands:
		commands[k].visible = k in rules.orders
	commands.hold.disabled = not g.orders.is_empty() and g.orders.back().do == "hold"
	protect.visible = not herd
	protect.disabled = g.get("arrival_s",0) > 0
	protect.tooltip_text = "Protection requires arrival at 0 seconds." if protect.disabled else "Add a timed survival objective"
	_order_list(g)
	_objective_list(g)


func _order_list(g):
	_clear(orders)
	order_title.text = "ORDERS    %d" % g.orders.size()
	if g.orders.is_empty():
		_label(orders, "Stays at spawn until given a route.", 13, DIM)
	var from = doc.point(g.at)
	for i in g.orders.size():
		var o = g.orders[i]
		var row = _row(orders,3)
		var caption = "%d   %s" % [i+1,o.do.capitalize()]
		if o.has("to"):
			var to = doc.point(o.to)
			var name_btn = _btn(row,caption + "   %d m" % from.distance_to(to),plot.aim.bind(to),GOLD if o.do=="withdraw" else CYAN,true)
			name_btn.clip_text = true
			name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			name_btn.tooltip_text = "Center waypoint   /   X %d   Z %d" % [to.x,to.y]
			from = to
		elif o.do == "wait":
			_label(row,caption,13,PALE)
			var timer = _spin(row,1,86400,_duration.bind(o,"seconds"),80)
			timer.set_value_no_signal(o.seconds)
			_label(row,"s",13,DIM)
		else:
			_label(row,caption,13,DIM,false,true)
		if o.do != "hold":
			_btn(row,"↑",_edit_order.bind(i,-1),DIM,false,"Move up").disabled = i == 0
			_btn(row,"↓",_edit_order.bind(i,1),DIM,false,"Move down").disabled = i+1 >= g.orders.size() or g.orders[i+1].do == "hold"
		_btn(row,"×",_edit_order.bind(i,0),CORAL,false,"Remove order")


func _objective_list(g):
	_clear(objectives)
	for i in doc.plan.objectives.size():
		var o = doc.plan.objectives[i]
		if o.group != doc.selected:
			continue
		var row = _row(objectives)
		_label(row,"Keep alive",12,DIM)
		_label(row,"Duration (s)",12,DIM,false,true)
		_btn(row,"×",_remove_goal.bind(i),CORAL,false,"Remove objective")
		var fields = _row(objectives)
		var min_alive = _spin(fields,1,maxi(g.count,o.min_alive),_duration.bind(o,"min_alive"))
		min_alive.set_value_no_signal(o.min_alive)
		var duration = _spin(fields,1,86400,_duration.bind(o,"seconds"))
		duration.set_value_no_signal(o.seconds)
		_btn(fields,"30 min",func(): duration.value=1800,GOLD,false,"Set the protection timer to 1800 seconds")


func mode(tool):
	plot.tool = tool
	academy.refresh()
	for k in palette:
		_paint(palette[k], CORAL if k == "beta_mixed" else CYAN, k == tool)
	for k in ["move","withdraw","advance"]:
		_paint(commands[k],CYAN,k==tool)
	if tool == "":
		tool_hint.text = "Drag to move  ·  Gold arrow to rotate  ·  Wheel to zoom"
	elif tool=="pick":
		tool_hint.text = "Click the event position on the map   /   Esc cancels"
	elif tool in palette:
		tool_hint.text = "Place %s   /   Shift to repeat   ·   Right click to finish" % doc.LABELS[tool]
	else:
		tool_hint.text = "%s   /   Click or drag a path   ·   Right click to finish" % tool.capitalize()
	tool_hint.add_theme_color_override("font_color",PALE if tool == "" else GOLD)
	plot.queue_redraw()


func _toggle(tool):
	mode("" if plot.tool == tool else tool)


func choose(id):
	multi.clear()
	doc.selected = id
	mode("")
	after(true)


func _focus_group(id):
	choose(id)
	plot.aim(doc.point(doc.current().at))


func _open_workshop(tab):
	workshop.open(tab)


func copy_selection():
	if not doc.current():
		notice("Select a group first.",true)
		return
	copied.clear()
	var ids = multi if multi else [doc.selected]
	for id in ids:
		var g = doc.plan.groups[id].duplicate(true)
		g.at = doc.coords(doc.point(g.at))
		for o in g.orders:
			if o.has("to"):
				o.to = doc.coords(doc.point(o.to))
		copied.append({"spec":g,"seat":id in doc.plan.start.takeover})
	notice("Copied %d groups with routes. Ctrl + V pastes at the cursor." % copied.size())


func duplicate_selection():
	if doc.current():
		copy_selection()
		_paste(doc.point(copied[0].spec.at)+Vector2.RIGHT*maxf(plot.metres*50,100))


func paste_selection():
	_paste(plot.world(plot.hover) if plot.hover.is_finite() else plot.center)


func _paste(where):
	if not copied:
		notice("Copy a group first.",true)
		return
	var old = doc.snapshot()
	var delta = where-doc.point(copied[0].spec.at)
	multi.clear()
	for item in copied:
		var g = item.spec.duplicate(true)
		g.erase("reserve")
		g.at = doc.coords(doc.point(g.at)+delta)
		for o in g.orders:
			if o.has("to"):
				o.to = doc.coords(doc.point(o.to)+delta)
		var id = doc.unique("herd" if g.unit=="beta_mixed" else g.unit,doc.plan.groups)
		doc.plan.groups[id]=g
		multi.append(id)
		if item.seat:
			doc.plan.start.takeover.append(id)
	if not doc.check():
		var problem = doc.issue
		doc.plan = old.plan
		multi.clear()
		notice(problem,true)
		return
	doc.selected = multi[0]
	doc.record(old)
	mode("")
	after(true)


func _delete():
	mode("")
	doc.remove()
	after(true)


func _property(value,key):
	if updating or not doc.current():
		return
	var g = doc.current()
	if key == "spacing":
		key = "width_m" if g.unit == "beta_mixed" else "spacing_m"
	var before = doc.snapshot()
	g[key] = value if key == "formation" else int(value)
	if key=="count":
		for k in g.get("slots",{}).keys():
			if k.to_int()>=value:
				g.slots.erase(k)
	doc.record(before)
	protect.disabled = g.get("arrival_s",0) > 0
	if key == "count":
		_roster()
		_objective_list(g)
	_check()
	plot.queue_redraw()


func _pilot(enabled):
	if updating:
		return
	var before = doc.snapshot()
	if enabled:
		doc.plan.start.takeover.append(doc.selected)
	else:
		doc.plan.start.takeover.erase(doc.selected)
	doc.record(before)
	_roster()
	_check()


func _duration(value,o,key):
	if not updating:
		var before = doc.snapshot()
		o[key] = int(value)
		doc.record(before)
		_check()


func _seed(value):
	_duration(value,doc.plan,"seed")


func _command(verb):
	mode("")
	doc.append_orders([{"do":"hold"} if verb=="hold" else {"do":"wait","seconds":30}])
	after()


func _edit_order(i,offset):
	var before = doc.snapshot()
	var queue = doc.current().orders
	var o = queue.pop_at(i)
	if offset != 0:
		queue.insert(i+offset,o)
	doc.record(before)
	after()


func _protect():
	doc.protect()
	after()
	_scroll_to_goal.call_deferred()


func _scroll_to_goal():
	await get_tree().process_frame
	details_scroll.scroll_vertical = ceili(details_scroll.get_v_scroll_bar().max_value)


func _remove_goal(i):
	var before = doc.snapshot()
	doc.plan.objectives.remove_at(i)
	doc.record(before)
	after()


func _commit_name():
	if updating or not doc.current():
		return
	if not doc.rename(group_name.text):
		notice("Use a unique group ID starting with a letter. Letters, numbers and _ are allowed.",true)
	group_name.text = doc.selected
	_roster()
	_check()
	plot.queue_redraw()


func _commit_title():
	if updating:
		return
	var before = doc.snapshot()
	doc.plan.title = title.text.strip_edges()
	doc.record(before)
	_check()


func unfocus():
	var focused = get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		focused.release_focus()


func _undo(redo):
	plot.cancel()
	mode("")
	doc.undo(redo)
	after()


func after(reset = false):
	updating = true
	zone_label.text = doc.plan.map.to_upper()+"   /   V"+str(Terrain.loaded_version)
	multi = multi.filter(func(id): return doc.plan.groups.has(id))
	title.text = doc.plan.title
	seed_box.set_value_no_signal(doc.plan.seed)
	_roster()
	_properties()
	mode(plot.tool)
	_check()
	if reset:
		details_scroll.scroll_vertical = 0
	updating = false
	plot.queue_redraw()


func _check():
	var valid = doc.check()
	launch.disabled = not valid
	watch_button.visible = valid and not academy.progress and doc.reader.opening_flight(doc.plan)!=""
	launch.text = "▶   FLY" if watch_button.visible else "▶   PLAY"
	save_button.disabled = not valid
	save_copy.disabled = not valid
	undo_button.disabled = doc.past.is_empty()
	redo_button.disabled = doc.future.is_empty()
	dirty = doc.encode() != doc.saved
	academy.refresh()
	state.text = "Modified" if dirty else ("Saved" if doc.path else "Draft")
	state.add_theme_color_override("font_color", GOLD if dirty else DIM)
	state.tooltip_text = doc.path
	if not valid:
		_status(doc.issue, GOLD if doc.plan.groups.is_empty() else CORAL)
	elif Time.get_ticks_msec() > time_limit:
		_status("Middle drag to pan    ·    Drag a numbered waypoint to reroute    ·    F5 to test",DIM)


func _status(text,tint):
	status.text = text
	status.tooltip_text = text
	status.add_theme_color_override("font_color",tint)


func notice(text,bad = false):
	time_limit = Time.get_ticks_msec()+4600
	_status(text,CORAL if bad else CYAN)


func _process(_dt):
	if time_limit > 0 and Time.get_ticks_msec() >= time_limit:
		time_limit = 0
		_check()


func _dialogs():
	confirm = ConfirmationDialog.new()
	confirm.title = "Unsaved mission"
	confirm.dialog_text = "Discard the changes to this mission?"
	confirm.ok_button_text = "Discard changes"
	confirm.confirmed.connect(func(): pending.call())
	add_child(confirm)
	open_dialog = _file_dialog(FileDialog.FILE_MODE_OPEN_FILE,"Open mission",_load_path)
	open_dialog.filters=PackedStringArray(["*.json,*.ndiv ; NDIV missions"])
	save_dialog = _file_dialog(FileDialog.FILE_MODE_SAVE_FILE,"Save mission as",_write)


func _file_dialog(kind,caption,callback):
	var picker = FileDialog.new()
	picker.title = caption
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = kind
	picker.filters = PackedStringArray(["*.json ; NDIV mission plans"])
	picker.use_native_dialog = true
	picker.file_selected.connect(callback)
	add_child(picker)
	return picker


func _guard(action):
	unfocus()
	if dirty:
		pending = action
		confirm.popup_centered()
	else:
		action.call()


func _new():
	_replace(Document.new())


func _replace(model):
	academy.end()
	plot.cancel()
	doc = model
	trial_result = {}
	workshop._clear_chat()
	if plot._bake_key.get_slice(":",0)!=doc.plan.map:
		var parent = plot.get_parent()
		var idx = plot.get_index()
		parent.remove_child(plot)
		plot.queue_free()
		Terrain.set_zone(doc.plan.map)
		plot = Plot.new()
		plot.editor = self
		plot.doc = doc
		_add(parent,plot,true,true)
		parent.move_child(plot,idx)
		plot.fit.call_deferred()
	plot.doc = doc
	time_limit = 0
	choose(doc.selected)
	plot.fit()


func _open():
	open_dialog.current_dir = Document.folder()
	open_dialog.popup_centered_ratio(0.8)


func _drop(paths):
	if paths.size() == 1 and not leaving and not confirm.visible and not workshop.visible:
		_load_path(paths[0])


func _load_path(file):
	var model = Document.new()
	if not model.reader.read(file):
		notice(model.reader.error,true)
		return
	model.reset(model.reader.plan,file)
	_guard(_replace.bind(model))


func _save_as():
	unfocus()
	if doc.check():
		save_dialog.current_path = doc.suggest()
		save_dialog.popup_centered_ratio(0.8)


func _save():
	unfocus()
	_write(doc.path if doc.path else doc.suggest())


func _write(file):
	if doc.save_as(file):
		_check()
		notice("Saved   /   " + doc.path)
	else:
		notice(doc.issue,true)


func _back():
	if not leaving:
		leaving = true
		Game.set_meta("builder_file",doc.path)
		get_tree().change_scene_to_file.call_deferred(MENU)


func play(pilot = false):
	unfocus()
	if leaving or not doc.check():
		return
	leaving = true
	Net.leave()
	Game.set_meta("builder_return",{"doc":doc,"center":plot.center,"metres":plot.metres,"trial":run_trial,"academy":academy.progress})
	var fly = pilot and not run_trial and not academy.progress
	Game.set_meta("custom_battle",{"plan":doc.plan.duplicate(true),"catalogue":doc.reader.catalogue,"fly":fly})
	notice("Loading " + doc.plan.title + "…")
	launch.disabled = true
	_begin_flight.call_deferred()


func _begin_flight():
	LoadingScreen.go(get_tree(),SORTIE,doc.plan.title)


func _input(event):
	if leaving or not plot or confirm.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F1 and workshop:
		if workshop.visible and workshop.page=="Help":
			workshop.close()
		else:
			workshop.help()
		get_viewport().set_input_as_handled()
		return
	if workshop and workshop.visible:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			workshop.close()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var focused = get_viewport().gui_get_focus_owner()
		if focused is LineEdit and not focused.get_global_rect().has_point(event.position):
			unfocus()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var editing = get_viewport().gui_get_focus_owner() is LineEdit
	if event.keycode == KEY_ESCAPE:
		if editing:
			unfocus()
		elif plot.tool or plot.drag:
			plot.cancel()
			mode("")
			after()
		else:
			_guard(_back)
	elif event.is_command_or_control_pressed() and event.keycode == KEY_S:
		if event.shift_pressed:
			_save_as()
		else:
			_save()
	elif editing or plot.drag:
		return
	elif event.is_command_or_control_pressed() and event.keycode==KEY_C:
		copy_selection()
	elif event.is_command_or_control_pressed() and event.keycode==KEY_V:
		paste_selection()
	elif event.is_command_or_control_pressed() and event.keycode==KEY_D:
		duplicate_selection()
	elif event.keycode == KEY_F5:
		play(not event.shift_pressed)
	elif event.keycode == KEY_DELETE:
		_delete()
	elif event.is_command_or_control_pressed() and event.keycode in [KEY_Z,KEY_Y]:
		_undo(event.keycode==KEY_Y or event.shift_pressed)
	else:
		return
	get_viewport().set_input_as_handled()
