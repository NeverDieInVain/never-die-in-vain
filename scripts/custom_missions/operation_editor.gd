extends Control
## THE MISSION BUILDER'S SCREEN. The map stays up the whole time (the Developer 2026-12-22: "The mission buidler could be made more
## visually intuitive with a better UI"): tabs along the top (MISSION, RULES, UNITS, WAVES, EVENTS, TEST), the ADD list on the
## map's left with each thing's own symbol, one panel on the right for whatever is picked, and the timeline under the map
## (builder_strip.gd). MISSION, RULES and TEST are operations_page.gd's own pages, held in the panel here (host).
##
## It was EDIT MAP (the Developer 2026-12-19: "we still want to be able to plonk down units, say "Beta wave spawns here and
## here", but it should all still use the original games systems"; "the UI wants to look refined and made for human usage as
## well as LLM"), on the tactical map's own ground (operation_map.gd). It edits only the operation's "place" change
## (placements.gd), its "events" and its "director", so what it makes is the same file an AI or a text editor writes
## (tools/mission_kit/OPERATIONS.md). Nothing is compiled while editing but the stock mission, to list what's there, and the
## whole operation's check (variant.gd check) half a second after the last edit.

const Ops = preload("res://scripts/custom_missions/variant.gd")
const Place = preload("res://scripts/custom_missions/placements.gd")
const MapView = preload("res://scripts/custom_missions/operation_map.gd")
const Events = preload("res://scripts/custom_missions/operation_events.gd")
const Waves = preload("res://scripts/custom_missions/operation_waves.gd")
const OwnRadioPage = preload("res://scripts/custom_missions/operation_radio.gd")
const Goals = preload("res://scripts/custom_missions/operation_objectives.gd")
const OpDirector = preload("res://scripts/custom_missions/op_director.gd")
const Strip = preload("res://scripts/custom_missions/builder_strip.gd")
const Symbols = preload("res://scripts/custom_missions/map_symbols.gd")

const TABS := [["mission", "MISSION"], ["rules", "RULES"], ["units", "UNITS"], ["waves", "WAVES"], ["objectives", "OBJECTIVES"], ["events", "EVENTS"], ["radio", "RADIO"], ["test", "TEST"]]
## The ADD list, in the order it's drawn (ADDS below has what each puts down).
const RAIL := [["YOUR SIDE", ["TANKS", "IFVs", "A-10s", "ARTILLERY", "CONVOY", "DEFENCE", "TSF FLIGHT", "START POINT", "COMMAND POST", "FARP", "SUPPLY CONTAINER", "RESPAWN POINT", "POD DROP POINT"]],
	["THE ENEMY", ["BETA HERD", "BETA SPAWN", "LASER-CLASS", "HEAVY LASER", "FORT-CLASS", "BETA GENERATOR", "ENEMY TSFs", "BIG BETA"]]]
const BAR_H := 42.0
const STRIP_H := 102.0
const RAIL_W := 154.0
const WAKE_R := 1200.0  # (a herd asleep stirs with a pilot this near)

const ALLY_NAMES := {"mbt": "TANKS", "ifv": "IFVs", "spg": "SP GUNS", "howitzer": "HOWITZERS", "mlrs": "ROCKET LAUNCHERS", "truck": "TRUCKS", "jeep": "JEEPS", "a10": "A-10s"}
const ALLY_ONE := {"mbt": "TANK", "ifv": "IFV", "spg": "SP GUN", "howitzer": "HOWITZER", "mlrs": "ROCKET LAUNCHER", "truck": "TRUCK", "jeep": "JEEP", "a10": "A-10"}
const DEFENCE_NAMES := {"strongpoint": "STRONGPOINT", "bunker": "BUNKER", "pillbox": "PILLBOX", "hmg": "MACHINE GUN", "autocannon": "AUTOCANNON",
	"heavy": "HEAVY GUN", "mortar": "MORTAR", "rockets": "ROCKET LAUNCHER", "mortar_battery": "MORTAR BATTERY", "heavy_battery": "GUN BATTERY",
	"command": "COMMAND BUNKER", "ammo": "AMMUNITION DUMP"}
const ORDER_NAMES := {"hold": "HOLD", "advance": "ADVANCE", "patrol": "PATROL", "retreat": "FALL BACK", "convoy": "DRIVE A ROUTE", "drive": "DRIVE ON", "stop": "STOP"}
const ROAD_MS := {"mlrs": 25.0, "truck": 30.0, "jeep": 33.4}  # (its "road_speed"s)
const DRIVE_MS := {"mbt": 13.0, "ifv": 14.0, "spg": 12.0, "mlrs": 14.0, "truck": 15.0, "jeep": 19.0}  # (data/allies.json's speeds: a convoy's time on the road)
const TSF_ORDER_NAMES := {"hold": "HOLD", "patrol": "PATROL", "route": "FLY A ROUTE", "attack": "ATTACK YOU"}
## The events a unit's own rows write and take away again, by the start of their ids ("lost_<id>"): what each ends the mission with. A
## command post's, a FARP's or a convoy's IF LOST; a convoy's WHEN IT ARRIVES; enemy TSFs' IF ONE ESCAPES.
const OWN_ENDS := {"lost": "lose", "there": "win", "away": "lose"}
const TsfFit := preload("res://scripts/custom_missions/tsf_fit.gd")
const TSFS_GONE := "enemy_tsfs_gone"  # (NONE LEFT: one event for all the enemy TSFs on the map)
const MIX_NAMES := {"light": "MOSTLY TANK-CLASS", "mixed": "MIXED", "heavy": "HEAVY"}
## A herd of yours's ORDERS (list item 8, scripts/op_herds.gd): attack (asleep till disturbed, or on its time), hold its point, or
## advance along its ROUTE.
const HERD_ORDER_NAMES := {"wait": "ATTACK", "hold": "HOLD", "advance": "ADVANCE"}
const FLIGHT_ORDER_NAMES := {"hold": "HOLD", "patrol": "PATROL", "escort": "ESCORT YOUR FLIGHT", "attack": "ATTACK A HERD"}
## A herd of yours's GROWS ([add, every s]; [0, 0] off) and its UP TO (alive at most), and REPEATS (s; 0 off): the file's "ramp"
## and "repeat_s" (list item 8, scripts/op_herds.gd).
const GROWS := [[0, 0], [25, 30], [50, 30], [50, 60], [100, 60], [200, 120]]
const REPEATS := [0, 120, 180, 300, 480, 600, 900]
## A Laser-class group, Heavy Laser-class or Fort-class of yours's REPEATS (the players' Discord 2026-12-21: scripts/op_strains.gd).
const LOAD_NAMES := {"rifles": "RIFLES AND AMMO", "melee": "MELEE AND AMMO", "fuel": "FUEL TANK"}  # (a SUPPLY CONTAINER's)
const REFILLS := [0, 30, 60, 120, 180, 300, 480, 600, 900, 1800]  # s; 0: used once
const HEIGHTS := [0, 50, 100, 200, 300, 500, 750, 1000, 1500, 2000]  # m; 0: on the ground (BetaDrop.HEIGHT)
const STRAIN_REPEAT_TIP := "A fresh one at its spot this long after it's killed. It waits until no pilot can see the spot."
const HERD_SIZES := [300, 400, 500, 600, 800, 1000, 1500, 2000]  # (no pack under ~300: the Developer's rule for the BETA's scale)
## A herd's own class shares over its MIX (-1: as the mix), and its SPREAD (the Developer 2026-12-20: "more control for beta herd
## spawning density and composition").
## Every class a row (list item 47: "per-class spawn control for every BETA class"): Tank-class too (0: none, the others fill it).
const SHARES := {"tank": [-1.0, 0.0, 0.25, 0.5, 0.75, 1.0], "grappler": [-1.0, 0.0, 0.1, 0.2, 0.3, 0.4, 0.5], "warrior": [-1.0, 0.0, 0.05, 0.1, 0.2, 0.3],
	"destroyer": [-1.0, 0.0, 0.02, 0.05, 0.1, 0.15]}
const SHARE_NAMES := {"tank": "TANKS", "grappler": "GRAPPLERS", "warrior": "WARRIORS", "destroyer": "DESTROYERS"}  # (short: the panel's caption column)
const GEN_SIZES := [20, 40, 60, 100, 150, 200, 300]  # (a BETA GENERATOR: how many it keeps round it)
const GEN_RATES := [15, 30, 60, 90, 120, 180, 300, 600]  # a minute
const GEN_TOTALS := [0, 100, 200, 300, 500, 1000, 2000, 5000]  # 0: no end
const HERD_LASERS := [0, 1, 2, 3, 4, 6, 8]  # (Laser-class with a herd)
const LASER_COUNTS := [1, 2, 3, 4, 6, 8, 12, 16, 24, 32]  # (a lone Laser-class group)
const SPREADS := [0.6, 1.0, 1.6, 2.5]
const SPREAD_NAMES := ["TIGHT", "NORMAL", "LOOSE", "SCATTERED"]
const FACES := [0, 45, 90, 135, 180, 225, 270, 315]
const FACE_NAMES := ["NORTH", "NORTH-EAST", "EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST"]
const DRIVES := [0, 1000, 2000, 3000, 5000]  # (DRIVES IN: m behind a reserve unit of yours, where it drives up from)
const TIMES := [0, 60, 120, 180, 300, 420, 600, 900, 1200, 1800, -1]  # (-1: ON AN EVENT, the events page's BRING ON)
const ADDS := [
	["TANKS", "ally", {"type": "mbt", "count": 4, "orders": "hold", "face": 0}, "A tank platoon. Holds where you put it."],
	["IFVs", "ally", {"type": "ifv", "count": 4, "orders": "hold", "face": 0}, "Infantry fighting vehicles."],
	["A-10s", "ally", {"type": "a10", "count": 3, "orders": "hold", "face": 0}, "A-10 Thunderbolts: slow, heavy, and they hold a line. They stand far apart, like THE SEAWALL's on the wall."],
	["ARTILLERY", "ally", {"type": "spg", "count": 4, "orders": "hold", "face": 0}, "Self-propelled guns, firing on the BETA they can see."],
	["CONVOY", "ally", {"type": "truck", "count": 4, "orders": "convoy"}, "Trucks that drive a route you click on the map, to its last point. They keep going under fire. You win when they arrive and lose if they can't, unless you change that."],
	["DEFENCE", "defence", {"prefab": "strongpoint", "facing": 0}, "A fixed position: a strongpoint, bunker, gun or battery."],
	["BETA HERD", "herd", {"count": 300, "mix": "mixed"}, "A herd asleep till a pilot comes within 1.2 km, or attacking at a set time. ORDERS can make it hold its ground or walk a route."],
	["BETA SPAWN", "spawn", {"pace": ""}, "Where BETA waves form up and set off. Place two or more and they take turns."],
	["LASER-CLASS", "laser", {"count": 4}, "A Laser-class group on its own. Up and firing from the start, or held asleep till an event wakes it."],
	["BETA GENERATOR", "generator", {"count": 100, "rate": 60}, "A hole BETA keep coming out of. As its herd is killed, more climb out one at a time, so there are always some round it. Eight at most."],
	["HEAVY LASER", "heavy", {}, "One Heavy Laser-class. It doesn't move, and it can't hit a TSF high overhead."],
	["FORT-CLASS", "fort", {"count": 1, "awake": true}, "Fort-class. Awake from the start and walking at the nearest TSF, or asleep until a pilot comes within 1.2 km."],
	["COMMAND POST", "fcp", {"face": 0}, "Stand still in its bay to repair and rearm, or change your loadout. With RESPAWNS on, lost pilots come back here. BETA attack it and can destroy it."],
	["FARP", "farp", {"face": 0, "service": "full"}, "Stand still in its bay to refuel, repair and rearm, or change your loadout. Lost pilots don't come back here. BETA attack its ammunition and can destroy it."],
	["SUPPLY CONTAINER", "supply", {"face": 0, "load": "rifles", "refill_s": 180}, "A container of ammunition, fuel and weapons, or a fuel tank, there from the start. It fills up again a while after it's used, as often as you like."],
	["START POINT", "start", {"face": 0}, "Where your flight starts, in place of the mission's own start. It can start on the ground or land there by orbital drop. One per mission."],
	["RESPAWN POINT", "respawn", {"face": 0}, "With RESPAWNS on: a lost pilot's fresh TSF comes out at the nearest respawn point or command post."],
	["POD DROP POINT", "pod_drop", {}, "Where AI pilots take an ejected pilot's pod. Pods set down here are safe. They go to the nearest one with no BETA by it."],
	["TSF FLIGHT", "flight", {"count": 4, "face": 0}, "A friendly AI flight of 2 to 4 TSFs. It can hold a point, patrol a route, escort your flight or attack a herd of yours. Two flights at most."],
	["ENEMY TSFs", "enemy_tsf", {"count": 4, "class": "PILOT", "face": 0}, "Hostile TSFs, marked UNKNOWN. They fight your flight and your TSF FLIGHTs. They can hold a point, patrol, fly a route or come for you, from the start or later. Twelve in all at most."],
	["BIG BETA", "big", {"beta": "tunneler"}, "Prototypes for modders to build on, not finished enemies: a tunneler, a spitter, a fort-laser class and more, and any your mods add. Twelve at most."],
]
const UNDO_MAX := 80

var menu  # menu.gd
var ops  # operations_page.gd, whose draft this edits (none: a test run's read_only)
var _doc := {}
var doc: Dictionary:
	get: return ops.doc if ops != null else _doc
	set(v): _doc = v
var stock_m := {}
var stock := {}  # id -> the stock mission's placeable (placements.gd placeables)
var order: Array = []
var map
var strip  # builder_strip.gd
var shade: ColorRect
var edge: ColorRect
var bar_bg: ColorRect
var bar: HBoxContainer
var title_l: Label
var saved_l: Label
var panel: Control  # (the right-hand panel: its heading, then `area`)
var head_l: Label
var area: Control  # (operations_page.gd's page, or `own`)
var own: VBoxContainer  # UNITS, WAVES and EVENTS
var sel_box: VBoxContainer
var sel_scroll: ScrollContainer
var crowd_l: Label
var issue_b: Button
var rail: PanelContainer
var banner: Panel
var status_l: Label
var tabs := {}
var page := "mission"
var events
var waves  # operation_waves.gd: the WAVES page
var radio  # operation_radio.gd: the RADIO page
var goals  # operation_objectives.gd: the OBJECTIVES page
var _point_cb := Callable()
var undo_b: Button
var redo_b: Button
var save_b: Button
var add_buttons := {}
var undos: Array = []
var redos: Array = []
var arm: Array = []  # the armed ADD (an ADDS entry)
var old_zone := ""
var issue := ""  # what stops it flying, "" if nothing (Ops.check, a moment after the last edit)
var _check_in := -1.0
var _was: Array = []  # (the mission, map, roll and rules the units listed here are from: _sync)
var _was_doc := -1
var _panel_was: Array = []


func open(host, operations) -> void:
	menu = host
	ops = operations
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	old_zone = Terrain.zone
	events = Events.new(self)
	waves = Waves.new(self)
	radio = OwnRadioPage.new(self)
	goals = Goals.new(self)
	_build()
	resized.connect(_layout)
	sync()


## The draft as operations_page.gd has it now: another mission, map, roll or rule there changes what's on the map here.
func sync() -> void:
	var rules: Dictionary = (doc.get("changes", {}) as Dictionary).duplicate()
	for k in ["place", "events", "director", "objectives"]:
		rules.erase(k)
	var now := [doc.get("base"), doc.get("zone"), doc.get("grade", ""), doc.get("seed", "fresh"), rules.hash()]
	var other: bool = _was_doc != ops.doc_no
	var land: bool = map == null or _was.is_empty() or now[0] != _was[0] or now[1] != _was[1]
	if other:
		undos.clear()
		redos.clear()
		events.editing = -1
		events.picking = -1
		waves.pick = ""
		goals.open = ""
		radio.stop()
	if other or now != _was:
		stock_m = Ops.stock(doc)
		stock = {}
		order = []
		for p in Place.placeables(stock_m):
			stock[p["id"]] = p
			order.append(p["id"])
		events._cp_lines = []
		_check_in = 0.05
	_was = now
	_was_doc = ops.doc_no
	if land:
		_new_map()
	elif other:
		map.selected = ""
	_refresh()
	if land or other:
		_fit.call_deferred()


func _new_map() -> void:
	var zone := String(doc.get("zone", ""))
	Terrain.set_zone(zone if zone != "" else String(stock_m.get("zone", "")))
	if map != null:
		remove_child(map)
		get_tree().create_timer(2.0).timeout.connect(map.queue_free)  # (its ground may still be drawing: TacMap._bake_finish)
	map = MapView.new()
	add_child(map)
	move_child(map, 1)
	map.picked.connect(_picked)
	map.opened.connect(func(_id): _page("units"))
	map.moved.connect(_moved)
	map.placed.connect(_placed)
	map.disarmed.connect(_disarm)
	_layout()


## Everything placed in the view, with where the flight comes in when that's near it.
func _fit() -> void:
	await get_tree().process_frame
	if map == null:
		return
	var pts := []
	for it in map.items:
		pts.append(it["at"])
	if map.start != Vector2.INF and (pts.is_empty() or pts.any(func(q): return q.distance_to(map.start) < 6000.0)):
		pts.append(map.start)
	if pts.size() == 1:
		pts.append_array([pts[0] + Vector2(3000, 3000), pts[0] - Vector2(3000, 3000)])
	map.fit(pts)


## This page's names and sentences without the page (a test run's panel and report: test_run.gd): `view` is an operation_map.gd in
## the tree. Returns the map's items as EDIT MAP lists them. The caller frees this.
func read_only(d: Dictionary, view) -> Array:
	doc = d
	map = view
	stock_m = Ops.stock(doc)
	for p in Place.placeables(stock_m):
		stock[p["id"]] = p
		order.append(p["id"])
	events = Events.new(self)
	waves = Waves.new(self)
	radio = OwnRadioPage.new(self)
	goals = Goals.new(self)
	map.items = _items()
	map.no_fronts = stock_m.get("front_lines") is Array and (stock_m["front_lines"] as Array).is_empty()
	return map.items.duplicate()


# --- the screen -------------------------------------------------------------------------------

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.004, 0.018, 0.028)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	strip = Strip.new(self)
	add_child(strip)
	strip.opened.connect(_open_event)
	strip.wave_set.connect(func(k): waves.pick = k; _page("waves"))
	strip.retimed.connect(_retime)
	strip.wanted.connect(func(t): events.new_at(t); _page("events"))
	_build_rail()
	banner = Panel.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.02, 0.03, 0.035, 0.94)
	bs.border_color = menu.AMBER
	bs.border_width_left = 3
	banner.add_theme_stylebox_override("panel", bs)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)
	status_l = menu._label("", 14, Color(1.0, 0.86, 0.6))
	status_l.position = Vector2(12, 6)
	banner.add_child(status_l)
	banner.hide()
	# the panel
	shade = ColorRect.new()
	shade.color = Color(0.008, 0.035, 0.05, 0.97)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	edge = ColorRect.new()
	edge.color = Color(menu.CYAN, 0.35)
	add_child(edge)
	panel = Control.new()
	add_child(panel)
	head_l = menu._label("", 13, menu.AMBER)
	panel.add_child(head_l)
	var rule := ColorRect.new()
	rule.color = Color(menu.CYAN, 0.45)
	rule.position = Vector2(0, 21)
	rule.size = Vector2(menu.COL_W, 1)
	panel.add_child(rule)
	area = Control.new()
	area.clip_contents = true
	panel.add_child(area)
	own = VBoxContainer.new()
	own.add_theme_constant_override("separation", 5)
	own.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.add_child(own)
	crowd_l = _wrap(menu._label("", 13, menu.AMBER))  # (the live AI cap: Place.crowd_warning, list item 42)
	own.add_child(crowd_l)
	sel_scroll = ScrollContainer.new()
	sel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# (the bar's room is kept while it's hidden: it coming and going changed the width crowd_l and issue_b wrap in, and one line more
	# or less in them brought it back or took it away, for good within one frame: a crash, issue #5, tools/builder_panel_test.gd)
	sel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	sel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sel_scroll.follow_focus = true
	own.add_child(sel_scroll)
	sel_box = VBoxContainer.new()
	sel_box.add_theme_constant_override("separation", 3)
	sel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sel_scroll.add_child(sel_box)
	issue_b = menu._button("", func(): ops._test())
	issue_b.add_theme_font_size_override("font_size", 14)
	issue_b.add_theme_color_override("font_color", menu.AMBER)
	issue_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	issue_b.tooltip_text = "TEST lists everything to fix."
	own.add_child(issue_b)
	# the bar
	bar_bg = ColorRect.new()
	bar_bg.color = Color(0.008, 0.035, 0.05, 0.98)
	add_child(bar_bg)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	add_child(bar)
	title_l = menu._label("", 16, menu.CYAN)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.clip_text = true
	saved_l = menu._label("NOT SAVED", 12, menu.AMBER)
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_l.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(title_l)
	bar.add_child(saved_l)
	var sg := Control.new()
	sg.custom_minimum_size.x = 14
	bar.add_child(sg)
	for i in TABS.size():
		var tb: Button = slim(menu._button(TABS[i][1], _tab.bind(TABS[i][0])), 0, 10, 10)
		tb.add_theme_font_size_override("font_size", 17)
		tb.tooltip_text = "%s  (%d)" % [TABS[i][1], i + 1]
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if TABS[i][0] == "test":
			tb.custom_minimum_size.x = 76  # (TEST !)
		bar.add_child(tb)
		tabs[TABS[i][0]] = tb
	var g := Control.new()
	g.custom_minimum_size.x = 14
	bar.add_child(g)
	undo_b = menu._button("UNDO", _undo)
	undo_b.tooltip_text = "Ctrl+Z"
	redo_b = menu._button("REDO", _redo)
	redo_b.tooltip_text = "Ctrl+Y"
	save_b = menu._button("SAVE", func(): ops._save_now())
	save_b.tooltip_text = "Ctrl+S"
	for b in [undo_b, redo_b, save_b, menu._button("BACK", func(): ops._close())]:
		slim(b, 0, 9, 9)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_disabled_color", Color(menu.DIM, 0.35))
		bar.add_child(b)


## The ADD list down the map's left: each thing with the symbol it has on the map.
func _build_rail() -> void:
	rail = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.008, 0.035, 0.05, 0.9)
	sb.border_color = Color(menu.CYAN, 0.3)
	sb.border_width_right = 1
	sb.content_margin_left = 6
	sb.content_margin_right = 4
	sb.content_margin_top = 6
	rail.add_theme_stylebox_override("panel", sb)
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(rail)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	rail.add_child(v)
	v.add_child(menu._label("ADD", 13, menu.AMBER))
	for g in RAIL:
		if g != RAIL[0]:
			v.add_child(_gap(5))
		v.add_child(menu._label(g[0], 11, menu.DIM))
		for nm in g[1]:
			var a: Array = []
			for q in ADDS:
				if q[0] == nm:
					a = q
			var b: Button = menu._button(nm, _arm.bind(a))
			b.add_theme_font_size_override("font_size", 14)
			slim(b, RAIL_W - 12.0, 36, 2)
			b.custom_minimum_size.y = 25  # (twenty-one of them, and the timeline under them)
			b.tooltip_text = a[3]
			v.add_child(b)
			var it: Dictionary = (a[2] as Dictionary).duplicate()
			it["kind"] = a[1]
			it.erase("face")
			var ic := Symbols.Icon.of(it)
			ic.position = Vector2(3, 1)
			ic.size = Vector2(32, 24)
			b.add_child(ic)
			add_buttons[nm] = b


func _layout() -> void:
	if map == null:
		return
	var w := size.x
	var h := size.y
	var k := clampf(h / 720.0, 0.75, 3.0)
	var pw: float = (menu.COL_W + 40.0) * k
	var top := BAR_H * k
	map.position = Vector2(0, top)
	map.size = Vector2(maxf(w - pw, 64.0), maxf(h - top - STRIP_H * k, 64.0))
	map.inset = RAIL_W * k
	strip.position = Vector2(0, h - STRIP_H * k)
	strip.size = Vector2(maxf(w - pw, 64.0), STRIP_H * k)
	UiFrame.sharp(rail, k)
	rail.position = Vector2(0, top)
	rail.size = Vector2(RAIL_W, (h - top) / k - STRIP_H)
	shade.position = Vector2(w - pw, top)
	shade.size = Vector2(pw, h - top)
	edge.position = Vector2(w - pw, top)
	edge.size = Vector2(maxf(1.0, k), h - top)
	UiFrame.sharp(panel, k)
	panel.position = Vector2(w - pw + 20.0 * k, top + 10.0 * k)
	panel.size = Vector2(menu.COL_W, (h - top) / k - 20.0)
	area.position = Vector2(0, 30)
	area.size = Vector2(menu.COL_W + 6.0, panel.size.y - 30.0)
	bar_bg.position = Vector2.ZERO
	bar_bg.size = Vector2(w, top)
	UiFrame.sharp(bar, k)
	bar.position = Vector2(14.0 * k, 5.0 * k)
	bar.size = Vector2(w / k - 22.0, BAR_H - 10.0)
	map.project()
	_fit_banner()


## The line over the map: what to do next, or why something wasn't done. "" takes it away.
func note(t: String) -> void:
	status_l.text = t
	banner.visible = t != ""
	_fit_banner()


func _fit_banner() -> void:
	if banner == null or not banner.visible or map == null:
		return
	var k := clampf(size.y / 720.0, 0.75, 3.0)
	var f: Font = status_l.get_theme_font("font")
	var room: float = minf((map.size.x - map.inset) / k - 40.0, 540.0)
	var wide := f.get_string_size(status_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	var px := f.get_multiline_string_size(status_l.text, HORIZONTAL_ALIGNMENT_LEFT, room if wide else -1.0, 14)
	status_l.size = Vector2(room if wide else px.x + 2.0, px.y)
	UiFrame.sharp(banner, k)
	banner.size = Vector2(status_l.size.x + 24.0, px.y + 12.0)
	banner.position = Vector2(map.inset + (map.size.x - map.inset - banner.size.x * k) * 0.5, BAR_H * k + 8.0 * k)


# --- the tabs ---------------------------------------------------------------------------------

func _tab(t: String) -> void:
	match t:
		"mission":
			ops._home("mission")
		"rules":
			ops._rules()
		"test":
			ops._test()
		_:
			_page(t)


## One of operations_page.gd's pages in the panel (its _show).
func host(id: String, focus = null) -> void:
	_disarm()
	if ops.tab_of(id) != page or page in ["units", "waves", "objectives", "events", "radio"]:
		map.selected = ""
	page = ops.tab_of(id)
	_say_where()
	sync()
	own.hide()
	rail.hide()
	for k in ops.pages:
		var sc: ScrollContainer = ops.pages[k].get_meta("scroll")
		if sc.get_parent() != area:
			sc.reparent(area, false)
		sc.custom_minimum_size = Vector2.ZERO
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sc.visible = k == id
	head_l.text = String(ops.pages[id].get_meta("title"))
	menu._page = id
	if focus is Control and is_instance_valid(focus) and focus.is_visible_in_tree() and focus.focus_mode != Control.FOCUS_NONE:
		_grab.call_deferred(focus)
	else:
		_first_in(ops.pages[id])


## Its pages back in the menu's column.
func give_back() -> void:
	for k in ops.pages:
		var sc: ScrollContainer = ops.pages[k].get_meta("scroll")
		if sc.get_parent() == area:
			sc.visible = false
			sc.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			sc.reparent(menu._col, false)


func _first_in(box: Node) -> bool:
	for c in box.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and not c.disabled:
			_grab.call_deferred(c)
			return true
	return false


func _grab(c) -> void:
	if is_instance_valid(c) and c.is_visible_in_tree():
		c.grab_focus()


func _open_event(i: int) -> void:
	events.editing = i
	events.picking = -1
	map.selected = ""
	_page("events")


## A place in the file, as a problem names it (op_audit.gd's "path"): the tab and the thing it's about.
func show_path(path: String) -> void:
	var bits := path.split(".")
	if path.begins_with("changes.events["):
		_open_event(int(path.get_slice("[", 1)))
	elif path.begins_with("changes.objectives"):
		var gl: Array = goals.list()
		var gi := int(path.get_slice("[", 1)) if path.contains("[") else -1
		goals.open = String(gl[gi]["id"]) if gi >= 0 and gi < gl.size() else ""
		_page("objectives")
	elif path.begins_with("changes.place.") and bits.size() > 3:
		_show_unit(bits[3])
	elif path.begins_with("changes.place"):
		_page("units")
	elif path.begins_with("changes.director"):
		waves.pick = bits[3] if bits.size() > 3 and waves.sets().has(bits[3]) else ""
		_page("waves")
	elif path == "title":
		ops._save_as()
	elif path in ["author", "briefing"]:
		ops._home(path)
	elif path in ["base", "zone"]:
		ops._missions()
	elif path.begins_with("changes.radio") or path.begins_with("sounds"):
		if path.begins_with("changes.radio.cp_lines."):
			radio.calls = true
			radio.call_id = bits[3]
		_page("radio")
	elif path == "changes.events":
		_page("events")
	else:
		ops._rules()


func _show_unit(id: String) -> void:
	_page("units")
	if map.item(id).is_empty():
		return
	map.selected = id
	map.show_at(map.item(id)["at"])
	_refresh()


func _picked(id: String) -> void:
	if id != "" and (page in ["mission", "rules", "test"] or page == "events" and events.editing < 0 or page == "waves" and waves.pick == ""):
		_page("units")
	elif page == "units":
		_refresh()


## An event's flag dragged along the timeline: this second of the fight.
func _retime(i: int, at: int) -> void:
	var evs := _events()
	if i >= evs.size():
		return
	var base: float = strip.known(evs)[i][1]
	_snap()
	evs[i]["when"]["t"] = maxi(at - int(base), 0)
	_after("Event %d: %s." % [i + 1, _clock(at)])


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = menu.COL_W
	return l


func _gap(px: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, px)
	return c


# --- what's on the map ------------------------------------------------------------------------

func _place() -> Dictionary:
	var ch: Dictionary = doc["changes"]
	if not ch.get("place") is Dictionary:
		ch["place"] = {}
	var pl: Dictionary = ch["place"]
	for k in ["add", "update"]:
		if not pl.get(k) is Dictionary:
			pl[k] = {}
	if not pl.get("remove") is Array:
		pl["remove"] = []
	return pl


## Empty parts out of the file (an operation with nothing moved has no "place" at all, so it is the stock mission).
func _tidy() -> void:
	var ch: Dictionary = doc["changes"]
	var pl = ch.get("place")
	if pl is Dictionary:
		for k in pl.keys():
			if (pl[k] is Dictionary or pl[k] is Array) and pl[k].is_empty():
				pl.erase(k)
		if pl.is_empty():
			ch.erase("place")
	if ch.get("events") is Array and (ch["events"] as Array).is_empty():
		ch.erase("events")
	var dr = ch.get("director")
	if dr is Dictionary:
		if dr.get("sets") is Dictionary and (dr["sets"] as Dictionary).is_empty():
			dr.erase("sets")
		if dr.is_empty():
			ch.erase("director")


func _fields(id: String) -> Dictionary:
	var pl: Dictionary = (doc["changes"] as Dictionary).get("place", {})
	var add: Dictionary = pl.get("add", {})
	if add.has(id):
		return add[id]
	var p: Dictionary = stock[id].duplicate()
	for k in (pl.get("update", {}) as Dictionary).get(id, {}):
		p[k] = pl["update"][id][k]
	return p


func _mine(id: String) -> bool:
	return ((doc["changes"] as Dictionary).get("place", {}) as Dictionary).get("add", {}).has(id)


## Everything on the map now: the mission's own units (less the ones taken away), then the player's.
func _items() -> Array:
	var pl: Dictionary = (doc["changes"] as Dictionary).get("place", {})
	var gone: Array = pl.get("remove", [])
	var items := []
	for id in order:
		if not gone.has(id):
			items.append(_item(id, _fields(id), false))
	for id in pl.get("add", {}):
		items.append(_item(id, pl["add"][id], true))
	return items


func _refresh() -> void:
	var pl: Dictionary = (doc["changes"] as Dictionary).get("place", {})
	var gone: Array = pl.get("remove", [])
	var items := _items()
	var n := {"ally": 0, "defence": 0, "herd": 0, "spawn": 0, "laser": 0, "heavy": 0, "fort": 0, "fcp": 0, "flight": 0, "respawn": 0, "pod_drop": 0, "start": 0, "farp": 0, "supply": 0, "enemy_tsf": 0, "big": 0, "generator": 0}
	for it in items:
		n[it["kind"]] = int(n.get(it["kind"], 0)) + (int(it["count"]) if it["kind"] in ["laser", "fort", "enemy_tsf"] else 1)
	map.items = items
	map.no_fronts = stock_m.get("front_lines") is Array and (stock_m["front_lines"] as Array).is_empty()
	var st := Place.flight_start(stock_m)
	map.start = Vector2(float(st[0]), float(st[1])) if not st.is_empty() and n["start"] == 0 else Vector2.INF  # (the player's START POINT is a unit of its own)
	map.start_note = "YOUR FLIGHT LANDS HERE" if String((doc["changes"] as Dictionary).get("insertion", "")) == "orbital" else ""
	map.linked = []
	map.marks = []
	map.queue_redraw()
	strip.read()
	var parts := PackedStringArray()
	parts.append("%d allied unit%s" % [n["ally"], "" if n["ally"] == 1 else "s"])
	parts.append("%d defence%s" % [n["defence"], "" if n["defence"] == 1 else "s"])
	if n["herd"] > 0:
		parts.append("%d BETA herd%s" % [n["herd"], "" if n["herd"] == 1 else "s"])
	for k in [["laser", "Laser-class"], ["heavy", "Heavy Laser-class"], ["fort", "Fort-class"], ["big", "big BETA"], ["generator", "BETA generators"]]:
		if n[k[0]] > 0:
			parts.append("%d %s" % [n[k[0]], k[1]])
	parts.append(("%d BETA spawn points" % n["spawn"]) if n["spawn"] != 1 else "1 BETA spawn point")
	if n["fcp"] > 0:
		parts.append(("%d forward command posts" % n["fcp"]) if n["fcp"] != 1 else "1 forward command post")
	if n["farp"] > 0:
		parts.append(("%d FARPs" % n["farp"]) if n["farp"] != 1 else "1 FARP")
	if n["supply"] > 0:
		parts.append(("%d supply containers" % n["supply"]) if n["supply"] != 1 else "1 supply container")
	if n["respawn"] > 0:
		parts.append(("%d respawn points" % n["respawn"]) if n["respawn"] != 1 else "1 respawn point")
	if n["pod_drop"] > 0:
		parts.append(("%d pod drop points" % n["pod_drop"]) if n["pod_drop"] != 1 else "1 pod drop point")
	if n["flight"] > 0:
		parts.append(("%d TSF flights" % n["flight"]) if n["flight"] != 1 else "1 TSF flight")
	if n["enemy_tsf"] > 0:
		parts.append(("%d enemy TSFs" % n["enemy_tsf"]) if n["enemy_tsf"] != 1 else "1 enemy TSF")
	var edits := (pl.get("add", {}) as Dictionary).size() + (pl.get("update", {}) as Dictionary).size() + gone.size()
	_summary = ", ".join(Array(parts).map(func(t): return Lang.t(t))) + ("." if edits == 0 else ".  %d change%s to the mission's map." % [edits, "" if edits == 1 else "s"])
	if n["spawn"] == 0 and _has_director():
		_summary += "  Waves come from the mission's own lines."
	crowd_l.text = "\n".join([Place.crowd_warning(stock_m, pl, doc["changes"]), Place.laser_warning(pl)].filter(func(t): return t != ""))
	crowd_l.visible = crowd_l.text != ""
	undo_b.disabled = undos.is_empty()
	redo_b.disabled = redos.is_empty()
	var unsaved: bool = ops.doc != ops.saved
	title_l.text = String(doc.get("title", ""))
	title_l.tooltip_text = title_l.text
	saved_l.visible = unsaved
	save_b.add_theme_color_override("font_color", menu.AMBER if unsaved else menu.DIM)
	for k in tabs:
		_tab_look(k)
	map.rings = []
	var evs: Array = (doc["changes"] as Dictionary).get("events", [])
	for i in evs.size():
		var en = (evs[i].get("when", {}) as Dictionary).get("enter") if evs[i] is Dictionary and evs[i].get("when", {}) is Dictionary else null
		if en is Dictionary and en.get("at") is Array:
			map.rings.append([Vector2(float(en["at"][0]), float(en["at"][1])), float(en.get("r", 1000)), str(i + 1), page == "events" and events.editing == i])
	if page in ["units", "waves", "objectives", "events", "radio"]:
		_panel()
	issue_b.visible = issue != ""
	issue_b.text = "TO FIX:  " + issue


var _summary := ""
var _said := ""


func _tab_look(k: String) -> void:
	var b: Button = tabs[k]
	var on: bool = k == page
	b.add_theme_color_override("font_color", menu.AMBER if on or k == "test" and issue != "" else menu.DIM)
	for st in ["normal", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st)
		sb.bg_color = Color(menu.AMBER, 0.12) if on else Color(0, 0, 0, 0)
		sb.border_width_left = 0
		sb.border_width_bottom = 2 if on else 0
		sb.border_color = menu.AMBER
	if k == "test":
		b.text = "TEST" if issue == "" else "TEST !"


## UNITS, WAVES or EVENTS in the panel, built again after every change: the keyboard stays on the row it was on.
func _panel() -> void:
	var now := [page, map.selected if page == "units" else "", events.editing, events.picking, waves.pick, radio.speaker, radio.sound, radio.call_id, goals.open]
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var at := []
	if f != null and sel_box.is_ancestor_of(f):
		var n: Node = f
		while n != sel_box:
			at.push_front(n.get_index())
			n = n.get_parent()
	var was := _panel_was
	if not at.is_empty() and (f is LineEdit or f is TextEdit):
		# (what's typed is kept first: a box taken out with the keyboard still on it keeps its text there and then, which built
		# this panel again in the middle of remove_child: rows missing, others left behind; crash report 20261227_045817's hunt)
		f.release_focus()
	map.marks = waves.marks() if page == "waves" else (goals.marks() if page == "objectives" else [])
	for c in sel_box.get_children():
		sel_box.remove_child(c)
		c.queue_free()
	match page:
		"units":
			_show_sel()
		"waves":
			waves.show_in(sel_box)
		"events":
			events.show_in(sel_box)
		"radio":
			radio.show_in(sel_box)
		"objectives":
			goals.show_in(sel_box)
	if now == was and not at.is_empty():
		var n: Node = sel_box
		for i in at:
			if i >= n.get_child_count():
				n = null
				break
			n = n.get_child(i)
		if n is Control and n.focus_mode != Control.FOCUS_NONE and not (n is LineEdit):
			n.grab_focus()
	elif now != was:
		sel_scroll.scroll_vertical = 0
		if f != null and at.size() > 0:
			_first_in(sel_box)
	_panel_was = now


## The tab, for a crash report ("Was doing": 20261227_045817 said "on the main menu, nothing picked yet" from in here).
func _say_where() -> void:
	if _said != page:
		_said = page
		Crash.note_doing("in the MISSION BUILDER (%s)" % page.to_upper())


func _page(p: String) -> void:
	_disarm()
	if page != p and p != "units":
		map.selected = ""
	page = p
	_say_where()
	sync()
	for k in ops.pages:
		var sc: ScrollContainer = ops.pages[k].get_meta("scroll")
		if sc.get_parent() == area:
			sc.hide()
	own.show()
	rail.visible = p == "units" and not tunnels()
	menu._page = ops.HOME
	head_l.text = "// " + p.to_upper()
	var f := get_viewport().gui_get_focus_owner()
	if (f == null or not f.is_visible_in_tree()) and not (_first_in(sel_box) if map.selected != "" or p != "units" else false):
		_first_in(rail if p == "units" else sel_box)


## The events page's PICK THE POINT: the next click on the map is that point.
func arm_point(cb: Callable) -> void:
	arm = []
	_point_cb = cb
	map.arming = "EVENT POINT"
	map.grab_focus()
	note("Click the map where it should happen. Right-click to cancel.")
	map.queue_redraw()


## The mission has waves of its own (a wave director of its own, not one made for the operation's wave sets).
func _has_director() -> bool:
	return ((stock_m.get("story", {}) as Dictionary).get("director") is Dictionary) and not bool(stock_m.get("_op_director_made", false))


func _item(id: String, p: Dictionary, mine: bool) -> Dictionary:
	var kind := String(p.get("kind", id.get_slice(":", 0)))
	var at = p.get("at", [0, 0])
	var it := {"id": id, "kind": kind, "at": Vector2(float(at[0]), float(at[1])), "mine": mine, "locked": bool(p.get("locked", false)),
		"reserve": bool(p.get("reserve", false)), "count": int(p.get("count", 1)), "face": null, "sub": ""}
	var sub := PackedStringArray()
	match kind:
		"ally":
			it["type"] = String(p.get("type", "mbt"))
			it["face"] = float(p.get("face", 0))
			it["name"] = "%d %s" % [it["count"], (ALLY_ONE if it["count"] == 1 else ALLY_NAMES).get(it["type"], it["type"].to_upper())]
			var ao := String(p.get("orders", "hold"))
			sub.append("CONVOY" if ao == "convoy" else ORDER_NAMES.get(ao, "HOLD"))
			if p.get("from") is Array:
				it["from"] = Vector2(float(p["from"][0]), float(p["from"][1]))
			if p.get("route") is Array:
				it["route"] = _points(p["route"])  # (the map draws its road, or its round)
				it["loop"] = ao == "patrol"
			if ao == "convoy":
				it["face"] = null  # (it faces the way it drives)
				if bool(p.get("waits", false)):
					sub.append("WAITS")
				if _end_at("lost", id) >= 0:
					sub.append("MUST ARRIVE")
		"defence":
			it["face"] = float(p.get("facing", 0))
			it["name"] = DEFENCE_NAMES.get(String(p.get("prefab", "")), String(p.get("prefab", "")).to_upper())
		"herd":
			it["name"] = "%d BETA" % it["count"]
			sub.append("OWN MIX" if p.has("tank") or Place.CLASS_KEYS.any(func(k): return p.has(k)) else MIX_NAMES.get(String(p.get("mix", "mixed")), "MIXED"))
			if int(p.get("lasers", 0)) > 0:
				sub.append("+%d LASER-CLASS" % int(p["lasers"]))
			var ords := String(p.get("orders", "wait"))
			if ords != "wait":
				sub.append("HOLDS" if ords == "hold" else "ADVANCES")
			if p.get("ramp") is Dictionary:
				sub.append("GROWS")
			if p.has("height"):
				sub.append("FALLS FROM %d m" % int(p["height"]))
			if p.has("repeat_s"):
				sub.append("REPEATS")
			if p.get("route") is Array:
				var rt := PackedVector2Array()
				for q in p["route"]:
					rt.append(Vector2(float(q[0]), float(q[1])))
				it["route"] = rt  # (the map draws its way)
			if ords == "wait" and not it["reserve"]:
				it["wakes"] = WAKE_R
		"spawn":
			it["name"] = "BETA SPAWN"
			sub.append(_pace_name(String(p.get("pace", ""))))
			var wt = (waves.sets().get(String(p.get("pace", "")), {}) as Dictionary).get("toward")
			if wt is Array:
				it["to"] = Vector2(float(wt[0]), float(wt[1]))  # (the map draws its waves' way to their point)
		"laser":
			it["name"] = "%d LASER-CLASS" % it["count"]
			if bool(p.get("asleep", false)):
				sub.append("ASLEEP")
			if p.has("height"):
				sub.append("FALLS FROM %d m" % int(p["height"]))
			if p.has("repeat_s"):
				sub.append("REPEATS")
		"heavy":
			it["name"] = "HEAVY LASER-CLASS"
			it["face"] = float(p["face"]) if p.has("face") else null
			if p.has("repeat_s"):
				sub.append("REPEATS")
		"fort":
			it["name"] = ("%d FORT-CLASS" % it["count"]) if it["count"] > 1 else "FORT-CLASS"
			it["face"] = float(p.get("face", 0))
			sub.append("AWAKE" if bool(p.get("awake", false)) else "ASLEEP")
			if p.has("repeat_s"):
				sub.append("REPEATS")
		"generator":
			it["name"] = "BETA GENERATOR"
			sub.append("KEEPS %d" % it["count"])
			if bool(p.get("off", false)):
				sub.append("OFF")
		"big":
			it["name"] = String(BetaBig.get_def(String(p.get("beta", ""))).get("name", "BIG BETA")).to_upper()
			it["face"] = float(p["face"]) if p.has("face") else null
			if bool(p.get("asleep", false)):
				sub.append("ASLEEP")
		"fcp", "respawn":
			it["name"] = "FORWARD COMMAND POST" if kind == "fcp" else "RESPAWN POINT"
			it["face"] = float(p.get("face", 0))
			if kind == "fcp" and _if_lost(id) >= 0:
				sub.append("MUST SURVIVE")
			if kind == "respawn" and Ops.respawns(doc.get("changes", {})) == 0:
				sub.append("RESPAWNS OFF")
		"farp":
			it["name"] = "FARP"
			it["face"] = float(p.get("face", 0))
			if String(p.get("service", "full")) == "none":
				sub.append("NOT IN USE")
			if _if_lost(id) >= 0:
				sub.append("MUST SURVIVE")
		"supply":
			it["load"] = String(p.get("load", "rifles"))
			it["name"] = "FUEL TANK" if it["load"] == "fuel" else "SUPPLY CONTAINER"
			it["face"] = float(p.get("face", 0))
			if it["load"] != "fuel":
				sub.append("MELEE" if it["load"] == "melee" else "RIFLES")
			sub.append(("REFILLS " + _clock(int(p["refill_s"]))) if p.has("refill_s") else "USED ONCE")
		"start":
			it["name"] = "YOUR FLIGHT LANDS HERE" if Ops.orbital(doc.get("changes", {})) else "YOUR FLIGHT STARTS HERE"
			it["face"] = float(p.get("face", 0))
		"pod_drop":
			it["name"] = "POD DROP POINT"
		"enemy_tsf":
			it["name"] = "%d ENEMY TSFs" % it["count"] if it["count"] != 1 else "1 ENEMY TSF"
			if bool(p.get("essential", false)):
				sub.append("ESSENTIAL")
			it["face"] = float(p.get("face", 0))
			var eo := String(p.get("orders", "hold"))
			sub.append({"hold": "HOLD", "patrol": "PATROL", "route": "FLY A ROUTE", "attack": "ATTACK"}.get(eo, "HOLD") + ("S" if it["count"] == 1 and eo != "route" else ""))
			if p.get("route") is Array:
				it["route"] = _points(p["route"])
				it["loop"] = eo == "patrol"
		"flight":
			it["name"] = "%d TSFs" % it["count"]
			if p.has("callsign"):
				sub.append(String(p["callsign"]))
			if bool(p.get("essential", false)):
				sub.append("ESSENTIAL")
			it["face"] = float(p.get("face", 0))
			var fo := String(p.get("orders", "hold"))
			sub.append({"hold": "HOLDS", "patrol": "PATROLS", "escort": "ESCORTS", "attack": "ATTACKS"}.get(fo, "HOLDS"))
			if p.get("route") is Array:
				var rt := PackedVector2Array()
				for q in p["route"]:
					rt.append(Vector2(float(q[0]), float(q[1])))
				it["route"] = rt  # (the map draws its patrol: round and round)
			var tg: Dictionary = _place()["add"].get(String(p.get("target", "")), {})
			if tg.get("at") is Array:
				it["to"] = Vector2(float(tg["at"][0]), float(tg["at"][1]))  # (the map draws its way to the herd)
	if it["reserve"]:
		var t := _arrival(id)
		sub.append(("ARRIVES " if kind in ["ally", "heavy", "fort", "enemy_tsf"] or String(p.get("orders", "wait")) != "wait" else "ATTACKS ") + (_clock(t) if t > 0 else "ON AN EVENT"))
	if it["locked"]:
		sub.append("STORY")
	if mine and Ops.PlayerScale.min_of(p) > 0:
		sub.append(Ops.PlayerScale.tag(Ops.PlayerScale.min_of(p)))
	it["sub"] = "  ".join(sub)
	return it


static func _points(rt: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in rt:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out


## MAKE A WAVE SET FOR IT (a spawn point on a map with no waves of its own): a new wave set (WAVES), this point its own.
func _wave_set_for(id: String) -> void:
	waves._new()
	if waves.pick != "" and waves.sets().has(waves.pick):
		_put(id, "pace", waves.pick)


## A spawn point's WAVES: every wave, one of the operation's wave sets (its name), or one of the mission's own paces.
func _pace_name(p: String) -> String:
	if p == "":
		return "EVERY WAVE"
	if waves.sets().has(p):
		return waves.name_of(p)
	return OpDirector.label(stock_m, p) + " WAVES"


static func _clock(t: int) -> String:
	return "%d:%02d" % [t / 60, t % 60]


# --- the picked unit --------------------------------------------------------------------------

## A tunnel map (BLACK MARROW): its BETA are its own (RULES), and there's no open ground to put a unit on.
func tunnels() -> bool:
	return stock_m.get("tunnels") is Dictionary


func _show_sel() -> void:
	if tunnels():
		sel_box.add_child(_wrap(menu._label("This map is all underground, so there's nowhere to put units. Its BETA live in the tunnels: set how many on RULES, and call a surge from EVENTS.", 13, menu.DIM)))
		return
	var id: String = map.selected
	if id == "" or map.item(id).is_empty():
		_overview()
		return
	var it: Dictionary = map.item(id)
	var p := _fields(id)
	var kind := String(it["kind"])
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	sel_box.add_child(top)
	top.add_child(Symbols.Icon.of(it))
	top.add_child(menu._label(String(it["name"]), 19, Color(1.0, 0.93, 0.8)))
	var who := "Yours." if it["mine"] else ("The mission's own. The story needs it, so it can move but can't go." if it["locked"] else "The mission's own.")
	sel_box.add_child(_wrap(menu._label(who, 13, menu.DIM)))
	match kind:
		"ally":
			var ao := String(p.get("orders", "hold"))
			var type := String(p.get("type", "mbt"))
			var types: Array = Place.DRIVERS if p.has("route") or p.has("speed") or ao == "convoy" else Place.ALLY_TYPES  # (a howitzer is towed, an A-10 walks: no road for them)
			_row("TYPE", ALLY_NAMES.get(type, "?"), func(dir): _put(id, "type", types[posmod(types.find(type) + dir, types.size())]))
			_row("COUNT", str(int(p.get("count", 1))), func(dir): _set_ally_count(id, clampi(int(p.get("count", 1)) + dir, Place.ALLY_COUNT[0], Place.ALLY_COUNT[1])))
			var ords := ["hold", "advance", "convoy", "patrol"] if it["mine"] and Place.DRIVERS.has(type) else ["hold", "advance", "patrol"]  # (the two with a route side by side: it's kept from one to the other)
			_row("ORDERS", ORDER_NAMES.get(ao, "HOLD"), func(dir): _set_ally_orders(id, ords[posmod(ords.find(ao) + dir, ords.size())]))
			if it["mine"] and Place.DRIVERS.has(type) and ao in ["convoy", "patrol"]:
				_route_row(id, p, "NONE" if ao == "convoy" else "AROUND ITS SPOT", "Click, then click the map for each point it drives to. < takes the last point off." if ao == "convoy" \
					else "Click, then click the map for each point it drives to. It drives them round and round. < takes the last point off.")
			if it["mine"] and Place.DRIVERS.has(type):
				_speed_row(id, p)
			if ao == "convoy":
				_convoy_rows(id, p)
			else:
				_face_row(id, "face", p)
			if it["mine"]:
				_time_row(id, "ARRIVES", "AT THE START")
				if bool(p.get("reserve", false)):
					_drive_row(id, p)
		"defence":
			var prefabs: Array = Place.DEFENCES
			_row("TYPE", DEFENCE_NAMES.get(String(p.get("prefab", "")), "?"), func(dir): _put(id, "prefab", prefabs[posmod(prefabs.find(String(p.get("prefab", ""))) + dir, prefabs.size())]))
			_face_row(id, "facing", p)
		"herd":
			var cnt := int(p.get("count", 200))
			var si := 0
			for i in HERD_SIZES.size():
				if absi(HERD_SIZES[i] - cnt) < absi(HERD_SIZES[si] - cnt):
					si = i
			_row("SIZE", str(cnt), func(dir): _set_herd_size(id, HERD_SIZES[clampi(si + dir, 0, HERD_SIZES.size() - 1)]))
			var mixes: Array = Place.HERDS.keys()
			_row("MIX", MIX_NAMES.get(String(p.get("mix", "mixed")), "MIXED"), func(dir): _put(id, "mix", mixes[posmod(mixes.find(String(p.get("mix", "mixed"))) + dir, mixes.size())]))
			# (the MIX fills every class's row; a row set to a share of its own wins over the mix: Place.remix)
			_share_rows(id, p, Place.HERDS.get(String(p.get("mix", "mixed")), Place.HERDS["mixed"]), "AS THE MIX (%d%%)")
			var nl := int(p.get("lasers", 0))
			var li := maxi(HERD_LASERS.find(nl), 0)
			_row("LASER-CLASS", "NONE" if nl <= 0 else "%d WITH IT" % nl, func(dir):
				var v: int = HERD_LASERS[clampi(li + dir, 0, HERD_LASERS.size() - 1)]
				_put(id, "lasers", null if v <= 0 else v))
			for r: Dictionary in BetaClasses.rows(p):  # (a mod's own BETA classes)
				_row(r["name"], r["shown"], func(dir): _put(id, "classes", (r["put"] as Callable).call(dir)))
			var sp := float(p.get("spread", 1.0))
			var spi := 0
			for i in SPREADS.size():
				if absf(SPREADS[i] - sp) < absf(SPREADS[spi] - sp):
					spi = i
			_row("SPREAD", SPREAD_NAMES[spi], func(dir):
				var v: float = SPREADS[clampi(spi + dir, 0, SPREADS.size() - 1)]
				_put(id, "spread", null if v == 1.0 else v))
			if it["mine"]:
				var ords := String(p.get("orders", "wait"))
				_row("ORDERS", HERD_ORDER_NAMES.get(ords, "ATTACK"), func(dir): _set_herd_orders(id, Place.HERD_ORDERS[posmod(Place.HERD_ORDERS.find(ords) + dir, Place.HERD_ORDERS.size())]))
				if ords == "advance":
					var nr: int = (p.get("route", []) as Array).size()
					_row("ROUTE", "NONE" if nr == 0 else ("1 POINT" if nr == 1 else "%d POINTS" % nr), func(dir):
						if dir < 0:
							_route_back(id)
						else:
							_pick_route(id))
					sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "Click, then click the map for each point it walks to. < takes the last point off."
				if ords == "wait":
					_time_row(id, "ATTACKS", "WHEN DISTURBED")
				else:
					_time_row(id, "ARRIVES", "AT THE START")
				_height_row(id, p)
				var rp: Dictionary = p.get("ramp", {}) if p.get("ramp") is Dictionary else {}
				var gi := 0
				for i in GROWS.size():
					if not rp.is_empty() and int(GROWS[i][0]) == int(rp.get("add", 0)) and int(GROWS[i][1]) == int(rp.get("every", 0)):
						gi = i
				_row("GROWS", "OFF" if rp.is_empty() else "+%d EVERY %d s" % [int(rp["add"]), int(rp["every"])], func(dir): _set_ramp(id, GROWS[posmod(gi + dir, GROWS.size())]))
				sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "More BETA join it every so often while it has fewer than UP TO alive. They come up out of the pilots' sight."
				if not rp.is_empty():
					var ups: Array = HERD_SIZES.filter(func(v): return v > cnt)
					var ui := 0
					for i in ups.size():
						if absi(int(ups[i]) - int(rp["max"])) < absi(int(ups[ui]) - int(rp["max"])):
							ui = i
					_row("UP TO", "%d ALIVE" % int(rp["max"]), func(dir):
						if not ups.is_empty():
							_set_ramp_max(id, int(ups[clampi(ui + dir, 0, ups.size() - 1)])))
				_repeat_row(id, p, "EVERY %d MIN", "A fresh herd at its point every so often: its dead come back there and it sets off again. It waits while the old one is still in a pilot's sight.")
		"generator":
			var kept := int(p.get("count", 100))
			_row("KEEPS", "%d ALIVE" % kept, func(dir): _put(id, "count", GEN_SIZES[clampi(_nearest(GEN_SIZES, kept) + dir, 0, GEN_SIZES.size() - 1)]))
			var gr := int(p.get("rate", 60))
			_row("RATE", "%d A MINUTE" % gr, func(dir): _put(id, "rate", GEN_RATES[clampi(_nearest(GEN_RATES, gr) + dir, 0, GEN_RATES.size() - 1)]))
			_share_rows(id, p, Place.GEN_MIX, "THE REST (%d%%)")
			for r: Dictionary in BetaClasses.rows(p):  # (a mod's own BETA classes)
				_row(r["name"], r["shown"], func(dir): _put(id, "classes", (r["put"] as Callable).call(dir)))
			var gt := int(p.get("total", 0))
			_row("RUNS OUT", "NEVER" if gt <= 0 else "AFTER %d MORE" % gt, func(dir):
				var v: int = GEN_TOTALS[clampi(_nearest(GEN_TOTALS, gt) + dir, 0, GEN_TOTALS.size() - 1)]
				_put(id, "total", null if v <= 0 else v))
			var goff := bool(p.get("off", false))
			_row("STARTS", "ON AN EVENT" if goff else "AT THE START", func(_dir): _put(id, "off", null if goff else true))
			if goff:
				sel_box.add_child(_wrap(menu._label("An event's SWITCH WAVES turns it on.", 13, menu.DIM)))
			var gh := bool(p.get("hole", true))
			_row("HOLE", "SHOWN" if gh else "HIDDEN", func(_dir): _put(id, "hole", false if gh else null))
			sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "Hide it where the map already has an opening, like a Hive's tunnel mouth."
		"spawn":
			var paces: Array = [""] + OpDirector.mission_paces(stock_m) + waves.sets().keys()
			var cur := String(p.get("pace", ""))
			_row("WAVES", _pace_name(cur), func(dir): _put(id, "pace", paces[posmod(paces.find(cur) + dir, paces.size())]))
			var dur: Array = OpDirector.during(stock_m, cur) if cur != "" and not waves.sets().has(cur) else []
			if not dur.is_empty():
				sel_box.add_child(_wrap(menu._label("DURING: " + ", ".join(PackedStringArray(dur)), 13, menu.DIM)))
			if not _has_director() and waves.sets().is_empty() and it["mine"]:
				# (ASHFALL, SADO ISLAND: no waves of their own, so a spawn point waits for a wave set of the operation's)
				sel_box.add_child(_wrap(menu._label("This map has no waves of its own. Make a wave set for this spawn point.", 13, menu.AMBER)))
				var mk: Button = menu._button("MAKE A WAVE SET FOR IT", _wave_set_for.bind(id))
				mk.add_theme_font_size_override("font_size", 16)
				sel_box.add_child(mk)
		"laser":
			var cnt := int(p.get("count", 4))
			var ci := maxi(LASER_COUNTS.find(cnt), 0)
			_row("COUNT", str(cnt), func(dir): _put(id, "count", LASER_COUNTS[clampi(ci + dir, 0, LASER_COUNTS.size() - 1)]))
			var zz := bool(p.get("asleep", false))
			_row("WAKES", "ON AN EVENT" if zz else "AT THE START", func(_dir): _put(id, "asleep", null if zz else true))
			if it["mine"]:
				_height_row(id, p)
				_repeat_row(id, p, "AFTER %d MIN", STRAIN_REPEAT_TIP)
		"heavy":
			var fi := (posmod(int(round(float(p["face"]) / 45.0)), 8) + 1) if p.has("face") else 0
			_row("FACING", FACE_NAMES[fi - 1] if fi > 0 else "THE FLIGHT'S START", func(dir):
				var nf := posmod(fi + dir, 9)
				_put(id, "face", null if nf == 0 else FACES[nf - 1]))
			if it["mine"]:
				_time_row(id, "ARRIVES", "AT THE START")
				_repeat_row(id, p, "AFTER %d MIN", STRAIN_REPEAT_TIP)
		"fort":
			_row("COUNT", str(int(p.get("count", 1))), func(dir): _put(id, "count", clampi(int(p.get("count", 1)) + dir, Place.FORT_COUNT[0], Place.FORT_COUNT[1])))
			_face_row(id, "face", p)
			_wake_row(id, p, "WHEN A PILOT IS NEAR")
			if it["mine"]:
				_time_row(id, "ARRIVES", "AT THE START")
				_repeat_row(id, p, "AFTER %d MIN", STRAIN_REPEAT_TIP)
		"big":
			var bids := _big_ids()
			var bid := String(p.get("beta", ""))
			_row("TYPE", String(BetaBig.get_def(bid).get("name", bid)).to_upper(), func(dir): _put(id, "beta", bids[posmod(maxi(bids.find(bid), 0) + dir, bids.size())]))
			var bf := (posmod(int(round(float(p["face"]) / 45.0)), 8) + 1) if p.has("face") else 0
			_row("FACING", FACE_NAMES[bf - 1] if bf > 0 else "THE FLIGHT'S START", func(dir):
				var nf := posmod(bf + dir, 9)
				_put(id, "face", null if nf == 0 else FACES[nf - 1]))
			var bz := bool(p.get("asleep", false))
			_row("WAKES", "WHEN A PILOT IS NEAR" if bz else "AT THE START", func(_dir): _put(id, "asleep", null if bz else true))
			sel_box.add_child(_wrap(menu._label("A prototype for modders to build on, not a finished enemy.", 13, menu.AMBER)))
			if BetaBig.is_fort(bid):
				sel_box.add_child(_wrap(menu._label("Model by depibon. Events and objectives can tell when it's killed.", 13, menu.DIM)))
			else:
				sel_box.add_child(_wrap(menu._label("Events and objectives can't tell when it's killed. Of these, only the Fort-Laser works with them so far.", 13, menu.DIM)))
		"fcp", "respawn":
			_face_row(id, "face", p)
			if kind == "fcp":
				_row("IF LOST", "YOU LOSE" if _if_lost(id) >= 0 else "CARRY ON", func(_dir): _set_if_lost(id))
		"enemy_tsf":
			_row("TSFs", str(int(p.get("count", 4))), func(dir): _put(id, "count", clampi(int(p.get("count", 4)) + dir, 1, Place.MAX_TSF - _tsfs() + int(p.get("count", 4)))))
			var cl := String(p.get("class", "PILOT"))
			_row("SKILL", cl, func(dir): _put(id, "class", Place.TSF_CLASSES[clampi(Place.TSF_CLASSES.find(cl) + dir, 0, Place.TSF_CLASSES.size() - 1)]))
			_fit_rows(id, p)
			var eo := String(p.get("orders", "hold"))
			_row("ORDERS", TSF_ORDER_NAMES.get(eo, "HOLD"), func(dir): _set_tsf_orders(id, Place.TSF_ORDERS[posmod(Place.TSF_ORDERS.find(eo) + dir, Place.TSF_ORDERS.size())]))
			if eo in ["patrol", "route"]:
				_route_row(id, p, "NONE", "Click, then click the map for each point they fly to. They fly them round and round. < takes the last point off." if eo == "patrol" \
					else "Click, then click the map for each point they fly to. At the last one they're gone: they got away. < takes the last point off.")
			_face_row(id, "face", p)
			_time_row(id, "ARRIVE", "AT THE START")
			var runs := bool(p.get("runs", true))
			_row("RUN FOR IT", "WHEN HALF ARE DOWN" if runs else "NEVER", func(_dir): _put(id, "runs", false if runs else null))
			if runs or eo == "route" or _end_at("away", id) >= 0:
				_row("IF ONE ESCAPES", "YOU LOSE" if _end_at("away", id) >= 0 else "CARRY ON", func(_dir): _set_end("away", id, {"arrive": {"of": "tsf:op_" + id, "pct": 1}}))
			_row("NONE LEFT", "YOU WIN" if _gone_at() >= 0 else "CARRY ON", func(_dir): _set_gone())
			sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "When every enemy TSF on the map is shot down or has got away. The ones that arrive later count too."
		"farp":
			_face_row(id, "face", p)
			var off := String(p.get("service", "full")) == "none"
			_row("SERVICE", "NONE" if off else "REFIT + LOADOUT", func(_dir): _put(id, "service", "full" if off else "none"))
			sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "REFIT + LOADOUT: stand still in its bay to refuel, repair and rearm, or change your loadout. NONE: it only stands there, like the FARPs on the game's own maps."
			_row("IF LOST", "YOU LOSE" if _if_lost(id) >= 0 else "CARRY ON", func(_dir): _set_if_lost(id))
		"supply":
			var lds: Array = Place.SUPPLY_LOADS
			var ld := String(p.get("load", "rifles"))
			_row("HOLDS", LOAD_NAMES.get(ld, "?"), func(dir): _put(id, "load", lds[posmod(lds.find(ld) + dir, lds.size())]))
			_face_row(id, "face", p)
			var rs := int(p.get("refill_s", 0))
			var ri := 0
			for i in REFILLS.size():
				if absi(REFILLS[i] - rs) < absi(REFILLS[ri] - rs):
					ri = i
			_row("REFILLS", "NEVER: USED ONCE" if rs <= 0 else "%s AFTER USE" % _clock(rs), func(dir):
				var v: int = REFILLS[posmod(ri + dir, REFILLS.size())]
				_put(id, "refill_s", null if v <= 0 else v))
			sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "The time starts when someone first takes something. What's left can still be taken. When it's up, everything is back."
		"start":
			_face_row(id, "face", p)
			if Ops.pvp(doc["changes"]) == "" and not Ops.landing(String(doc["base"]), String(doc["zone"]), {"at": p["at"], "face": 0}).is_empty():
				_row("ARRIVE", "BY ORBITAL DROP" if Ops.orbital(doc["changes"]) else "ON THE GROUND", func(_dir): _set_drop())
		"flight":
			_row("TSFs", str(int(p.get("count", 4))), func(dir): _put(id, "count", clampi(int(p.get("count", 4)) + dir, Place.FLIGHT_COUNT[0], Place.FLIGHT_COUNT[1])))
			var cs: Array = [null] + OpFlights.names()
			if p.has("callsign") and not p["callsign"] in cs:
				cs.append(p["callsign"])  # (one written into the file by hand)
			_row("CALLSIGN", String(p.get("callsign", "AUTOMATIC")), func(dir): _put(id, "callsign", cs[posmod(maxi(cs.find(p.get("callsign")), 0) + dir, cs.size())]))
			_tip("The flight's name on the HUD and the map. If your own flight already has it, this one gets another.")
			var fc: Array = [null] + Place.TSF_CLASSES
			_row("SKILL", String(p.get("class", "MIXED")), func(dir): _put(id, "class", fc[posmod(maxi(fc.find(p.get("class")), 0) + dir, fc.size())]))
			_tip("How good its pilots are. MIXED: a VETERAN leading two PILOTs and a ROOKIE.")
			_fit_rows(id, p)
			var fo := String(p.get("orders", "hold"))
			_row("ORDERS", FLIGHT_ORDER_NAMES.get(fo, "HOLD"), func(dir): _set_flight_orders(id, Place.FLIGHT_ORDERS[posmod(Place.FLIGHT_ORDERS.find(fo) + dir, Place.FLIGHT_ORDERS.size())]))
			if fo == "patrol":
				var nr: int = (p.get("route", []) as Array).size()
				_row("ROUTE", "NONE" if nr == 0 else ("1 POINT" if nr == 1 else "%d POINTS" % nr), func(dir):
					if dir < 0:
						_route_back(id)
					else:
						_pick_route(id))
				sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "Click, then click the map for each point it flies to. It flies them round and round. < takes the last point off."
			if fo in ["patrol", "attack"]:
				_speed_row(id, p)
			if fo == "attack":
				var hs := _my_herds()
				var tg := String(p.get("target", ""))
				var ti := hs.find(tg)
				_row("TARGET", tg.replace("_", " ").to_upper() if tg != "" else "NO HERD OF YOURS", func(dir):
					if not hs.is_empty():
						_put(id, "target", hs[posmod(ti + dir, hs.size())]))
			_face_row(id, "face", p)
	if it["mine"] and not kind in Place.PLAYERS_ALWAYS:
		_row("MINIMUM PLAYERS", Waves.min_text(p), func(dir): _put(id, "min_players", Waves.min_step(p, dir)))
		sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = Waves.MIN_TIP
	var used := _events_naming(id)
	if not used.is_empty():
		sel_box.add_child(_gap(4))
		sel_box.add_child(menu._label("ITS EVENTS", 13, menu.AMBER))
		for i in used:
			var eb: Button = menu._button(events._sentence(_events()[i], i), _open_event.bind(i))
			eb.add_theme_font_size_override("font_size", 14)
			eb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sel_box.add_child(eb)
	sel_box.add_child(_gap(4))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	sel_box.add_child(foot)
	var du: Button = menu._button("DUPLICATE", _duplicate.bind(id))
	du.disabled = not (it["mine"] or kind in ["ally", "defence"]) or kind == "start"
	du.tooltip_text = "Ctrl+D"
	var rm: Button = menu._button("REMOVE", _remove.bind(id))
	rm.disabled = bool(it["locked"])
	rm.tooltip_text = "Delete"
	for b in [du, rm]:
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_disabled_color", Color(menu.DIM, 0.35))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(b)


## UNITS with nothing picked: what's on the map, and yours to pick from.
func _overview() -> void:
	sel_box.add_child(_wrap(menu._label(_summary, 14, Color(0.86, 0.92, 0.96))))
	sel_box.add_child(_gap(2))
	sel_box.add_child(_wrap(menu._label("Pick something on the left, then click the map to put it down. Click a unit to change it, or drag it to move it.", 13, menu.DIM)))
	var mine: Array = map.items.filter(func(it): return it["mine"])
	if not mine.is_empty():
		sel_box.add_child(_gap(4))
		sel_box.add_child(menu._label("YOURS", 13, menu.AMBER))
	for it in mine:
		var b: Button = slim(menu._button(String(it["name"]) + ("   " + String(it["sub"]) if it["sub"] != "" else ""), _show_unit.bind(it["id"])), 0, 42, 4)
		b.add_theme_font_size_override("font_size", 14)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.y = 28
		sel_box.add_child(b)
		var ic := Symbols.Icon.of(it)
		ic.position = Vector2(6, 2)
		ic.size = Vector2(32, 24)
		b.add_child(ic)
	if (doc["changes"] as Dictionary).get("place") is Dictionary:
		sel_box.add_child(_gap(6))
		var rb: Button = menu._button("RESET MAP", _reset)
		rb.add_theme_font_size_override("font_size", 15)
		rb.tooltip_text = "Put every unit back as the mission has it."
		sel_box.add_child(rb)


## The last row's tip.
func _tip(s: String) -> void:
	sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = s


## A TSF FLIGHT's and ENEMY TSFs' LOADOUT, ARMOUR and ESSENTIAL (tsf_fit.gd).
func _fit_rows(id: String, p: Dictionary) -> void:
	var lo = p.get("loadout")
	_row("LOADOUT", TsfFit.say(lo), func(dir): _put(id, "loadout", TsfFit.step(lo, dir, Pilots.sortie_livery())))
	_tip("What each of them carries. YOUR OWN: the weapons on your own TSF now. Set them in the hangar, then pick it here. It stays as it was when you picked it." \
		+ ("" if not lo is Dictionary else "\n" + Livery.hands_text(lo)))
	var ar := float(p.get("armour", 1.0))
	_row("ARMOUR", "NORMAL" if is_equal_approx(ar, 1.0) else "x%s" % String.num(ar, 2), func(dir): _put(id, "armour", TsfFit.armour_step(ar, dir)))
	_tip("How much damage they take before they go down. A Laser-class beam, a Destroyer-class running them over or being pulled down and eaten still kills them.")
	var es := bool(p.get("essential", false))
	_row("ESSENTIAL", "YES: NEVER LOST" if es else "NO", func(_dir): _put(id, "essential", null if es else true))
	_tip("They can be hurt and knocked down, but nothing kills them. They get up and fight on.")


func _row(caption: String, value: String, step: Callable) -> void:
	_row_in(sel_box, caption, value, step)


## A row's button with less padding: a caption, "<", the value and ">" share the column (RULES' rows and these).
static func slim(b: Button, w := 0.0, left := 6, right := 6) -> Button:
	for k in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		var sb = b.get_theme_stylebox(k).duplicate()
		sb.content_margin_left = left
		sb.content_margin_right = right
		b.add_theme_stylebox_override(k, sb)
	if w > 0.0:
		b.custom_minimum_size.x = w
	return b


## A setting row as the RULES page draws them (operations_page.gd _setting): caption, "<", the value (click: next), ">".
func _row_in(parent: Control, caption: String, value: String, step: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l: Label = menu._label(caption, 15, menu.DIM)
	l.custom_minimum_size.x = 140  # (WAYPOINT NUMBER, the longest)
	row.add_child(l)
	var prev: Button = menu._button("<", step.bind(-1))
	slim(prev, 24)
	row.add_child(prev)
	var b: Button = slim(menu._button(value, step.bind(1)))
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = "%s: %s" % [caption.capitalize(), value]
	var next: Button = slim(menu._button(">", step.bind(1)), 24)
	for c in [prev, b, next]:
		c.gui_input.connect(func(e: InputEvent):
			if e.is_action_pressed("ui_left", true) or e.is_action_pressed("ui_right", true):
				get_viewport().set_input_as_handled()
				step.call(-1 if e.is_action_pressed("ui_left", true) else 1))
	row.add_child(b)
	row.add_child(next)


func _face_row(id: String, key: String, p: Dictionary) -> void:
	var f := posmod(int(round(float(p.get(key, 0)) / 45.0)), 8)
	_row("FACING", FACE_NAMES[f], func(dir): _put(id, key, FACES[posmod(f + dir, 8)]))


## Every class's share: base's own till it's set.
func _share_rows(id: String, p: Dictionary, base: Dictionary, as_is: String) -> void:
	var eff: Dictionary = Place.remix(base, p)
	for k in ["tank"] + Place.CLASS_KEYS:
		var steps: Array = SHARES[k]
		var cur := float(p.get(k, -1.0))
		var ci := _nearest(steps, cur)
		var share := roundi(float(eff.get(k, 0.0)) * 100.0)
		var shown := ("NONE" if share <= 0 and base.size() == 1 else as_is % share) if cur < 0.0 else ("NONE" if cur <= 0.0 else "%d%%" % roundi(cur * 100.0))
		_row(Lang.t(SHARE_NAMES[k], Lang.BETA), shown, func(dir):
			var v := float(steps[clampi(ci + dir, 0, steps.size() - 1)])
			_put(id, k, null if v < 0.0 else v))


static func _nearest(steps: Array, v: float) -> int:
	var ci := 0
	for i in steps.size():
		if absf(float(steps[i]) - v) < absf(float(steps[ci]) - v):
			ci = i
	return ci


## The BIG BETA TYPE offers. Not the game's own Reaver: it's a surprise in 0.7.12 (the Developer 2026-12-24), named only in the
## modding files. A mod's copy of it is offered, and a file that names it still loads.
static func _big_ids() -> Array:
	return BetaBig.ids().filter(func(k): return k != "reaver")


## A Fort-class's WAKES: awake from the start ("awake": true, written into every one put down here) or asleep till a pilot is
## near (the file leaves "awake" out: older files and hand-written ones without it stay asleep).
func _wake_row(id: String, p: Dictionary, asleep: String) -> void:
	var on := bool(p.get("awake", false))
	_row("WAKES", "AT THE START" if on else asleep, func(_dir): _put(id, "awake", null if on else true))


## Where a reserve unit of yours comes from when it arrives: it appears where it's put, or drives up from 1-5 km behind it
## (away from where it faces): the file's "from", the dashed route on the map. It keeps its place behind the unit when the
## unit moves or turns (_put).
func _drive_row(id: String, p: Dictionary) -> void:
	var d := _drive_of(p)
	var di := 0
	for i in DRIVES.size():
		if absi(DRIVES[i] - d) < absi(DRIVES[di] - d):
			di = i
	_row("FLIES IN" if String(p.get("type", "")) == "a10" else "DRIVES IN", "NO: APPEARS THERE" if d == 0 else "FROM %d KM BEHIND" % roundi(d / 1000.0), func(dir): _set_drive(id, DRIVES[clampi(di + dir, 0, DRIVES.size() - 1)]))


static func _drive_of(p: Dictionary) -> int:
	if not p.get("from") is Array or not p.get("at") is Array:
		return 0
	return roundi(Vector2(float(p["from"][0]) - float(p["at"][0]), float(p["from"][1]) - float(p["at"][1])).length())


static func _behind(p: Dictionary, d: float) -> Array:
	var f := deg_to_rad(float(p.get("face", 0)))  # (0 north, toward -z; 90 east)
	var w := (Vector2(float(p["at"][0]), float(p["at"][1])) + Vector2(-sin(f), cos(f)) * d).clamp(Vector2.ONE * -12990.0, Vector2.ONE * 12990.0)
	return [int(round(w.x)), int(round(w.y))]


func _set_drive(id: String, d: int) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	_snap()
	if d <= 0:
		a.erase("from")
	else:
		a["from"] = _behind(a, d)
	_after()


## When a unit of yours comes on: at the start (on the map, or a herd asleep till disturbed), or at a time: it waits off
## the map (a reserve) till its "arrive_<id>" event brings it on, the game's own cue for it.
func _time_row(id: String, caption: String, first: String) -> void:
	var res := bool(_fields(id).get("reserve", false))
	var t := _arrival(id) if res else 0
	if res and t == 0:
		t = -1  # (waiting for an event of the player's own)
	var ti := maxi(TIMES.find(t), 0)
	_row(caption, first if t == 0 else ("ON AN EVENT" if t < 0 else "AT " + _clock(t)), func(dir): _set_arrival(id, TIMES[posmod(ti + dir, TIMES.size())]))


## The mission's first beat after the hangar, the launch and the flight out ("start_*"): where the fight starts. Times
## the editor writes count from it ("AT 5:00" = five minutes into the fight): from the mission's start they shifted with
## the hangar, which took 27 s on one test flight and 81 s on the next (2026-12-20). "" if the mission has none.
func fight_beat() -> String:
	for b in (stock_m.get("story", {}) as Dictionary).get("beats", []):
		var id := String((b as Dictionary).get("id", "")) if b is Dictionary else ""
		if id != "" and not id.begins_with("start_"):
			return id
	return ""


## The fight's beats in order (the hangar's and the flight out's start_ beats left out). AT A TIME counts from any of them
## (EVENTS' FROM row: THE SEAWALL's hold countdown starts at town_hold, a few seconds after the fight's first beat).
func fight_beats() -> Array:
	var out := []
	for b in (stock_m.get("story", {}) as Dictionary).get("beats", []):
		var id := String((b as Dictionary).get("id", "")) if b is Dictionary else ""
		if id != "" and not id.begins_with("start_"):
			out.append(id)
	return out


## A WHEN for "t seconds into the fight" (scripts/story_events.gd: "t" with "reached" counts from that beat).
func time_when(t: int) -> Dictionary:
	var fb := fight_beat()
	return {"reached": fb, "t": t} if fb != "" else {"t": t}


## True for a WHEN the editor shows as a time: {"t"}, or {"reached": one of the fight's beats, "t"}.
func is_time_when(w: Dictionary) -> bool:
	var keys := w.keys()
	keys.sort()
	return keys == ["t"] or (keys == ["reached", "t"] and String(w["reached"]) in fight_beats())


func _events() -> Array:
	var ch: Dictionary = doc["changes"]
	if not ch.get("events") is Array:
		ch["events"] = []
	return ch["events"]


func _arrival(id: String) -> int:
	for e in (doc["changes"] as Dictionary).get("events", []):
		if e is Dictionary and String(e.get("id", "")) == "arrive_" + id:
			return int((e.get("when", {}) as Dictionary).get("t", 0))
	return 0


## The unit's timer is edited where it stands in the list (an event AFTER it stays after it: Codex's review); taken away only
## when nothing waits for it.
func _set_arrival(id: String, t: int) -> void:
	var it: Dictionary = _place()["add"][id]
	var evs := _events()
	var was := bool(it.get("reserve", false))
	var at := -1
	for i in evs.size():
		if evs[i] is Dictionary and String(evs[i].get("id", "")) == "arrive_" + id:
			at = i
	if t <= 0 and at >= 0 and _waited_for("arrive_" + id):
		note("Another event waits for this arrival (AFTER). Change that one first.")
		return
	_snap()
	if t <= 0 and at >= 0:
		evs.remove_at(at)
	if t != 0 and not was and String(it["kind"]) == "fort":
		it["awake"] = true  # (it comes on hunting, not asleep; WAKES can still be set back after, and another time leaves that be)
	if t == 0:
		it.erase("reserve")
	elif t < 0:
		it["reserve"] = true  # (an event of the player's own brings it on: EVENTS > BRING ON A RESERVE)
	else:
		it["reserve"] = true
		var cue: String = {"ally": "ally_spawn", "heavy": "raise", "fort": "raise", "enemy_tsf": "tsf_spawn"}.get(String(it["kind"]), "release")
		if at >= 0:
			# (keep what else the event does, CP calling it in, and the stage its time counts FROM)
			var w: Dictionary = evs[at]["when"]
			if is_time_when(w) and w.has("reached"):
				w["t"] = t
			else:
				evs[at]["when"] = time_when(t)
			var acts: Array = evs[at]["do"]
			if not acts.any(func(c): return c is Array and c.size() > 1 and str(c[1]) == "op_" + id):
				acts.insert(0, [cue, "op_" + id])
		else:
			evs.append({"id": "arrive_" + id, "when": time_when(t), "do": [[cue, "op_" + id]]})
			_after("That's event %d in EVENTS, where it can do more too (CP calling it in)." % evs.size())
			return
	_after()


func _waited_for(event_id: String) -> bool:
	for e in (doc["changes"] as Dictionary).get("events", []):
		if e is Dictionary and (e.get("after", []) as Array).has(event_id):
			return true
	return false


## A command post's IF LOST: YOU LOSE, an event of the editor's own ("lost_<id>"). Its place in the list, -1 none.
func _if_lost(id: String) -> int:
	return _end_at("lost", id)


func _set_if_lost(id: String) -> void:
	_set_end("lost", id, {"loss": {"of": "post:op_" + id, "pct": 100}})


## One of a unit's own endings (OWN_ENDS): its event's place in the list, -1 none.
func _end_at(pre: String, id: String) -> int:
	return _ending_at(pre + "_" + id, OWN_ENDS[pre])


func _ending_at(eid: String, ending: String) -> int:
	var evs = (doc.get("changes", {}) as Dictionary).get("events", [])
	for i in (evs as Array).size():
		if evs[i] is Dictionary and String(evs[i].get("id", "")) == eid and (evs[i].get("do", []) as Array).any(func(c): return c is Array and not c.is_empty() and String(c[0]) == ending):
			return i
	return -1


## The other way round: its event put in the list (w: its WHEN), or taken out.
func _set_end(pre: String, id: String, w: Dictionary) -> void:
	_set_ending(pre + "_" + id, OWN_ENDS[pre], w)


func _set_ending(eid: String, ending: String, w: Dictionary) -> void:
	var at := _ending_at(eid, ending)
	if at >= 0 and _waited_for(eid):
		note("Another event waits for this one (AFTER). Change that one first.")
		return
	_snap()
	if at >= 0:
		_events().remove_at(at)
		_after()
		return
	_events().append({"id": eid, "when": w, "do": [[ending]]})
	_after("That's event %d in EVENTS, where it can do more too." % _events().size())


## NONE LEFT: every enemy TSF on the map down or gone.
func _gone_at() -> int:
	return _ending_at(TSFS_GONE, "win")


func _set_gone() -> void:
	_set_ending(TSFS_GONE, "win", {"loss": {"of": "tsf", "pct": 100}})


## A unit's own endings out of the list, as it wrote them.
func _drop_ends(id: String) -> void:
	var evs := _events()
	for i in range(evs.size() - 1, -1, -1):
		if _timer_of(evs[i], id) and not String(evs[i].get("id", "")).begins_with("arrive_"):
			evs.remove_at(i)


## Does another event wait for one of a unit's own?
func _held(id: String) -> bool:
	return (["arrive"] + OWN_ENDS.keys()).any(func(pre): return _waited_for("%s_%s" % [pre, id]))


## With the last enemy TSFs gone from the map, so is NONE LEFT.
func _drop_gone() -> void:
	var evs := _events()
	var i := _gone_at()
	if i >= 0 and evs[i].get("do", []) == [["win"]] and not _waited_for(TSFS_GONE) \
			and not (_place()["add"] as Dictionary).values().any(func(a): return String(a.get("kind", "")) == "enemy_tsf"):
		evs.remove_at(i)


## The START POINT's ARRIVE: standing there already, or by the orbital drop (the RULES page's START).
func _set_drop() -> void:
	_snap()
	if Ops.orbital(doc["changes"]):
		(doc["changes"] as Dictionary).erase("insertion")
	else:
		doc["changes"]["insertion"] = "orbital"
	_after()


## With the START POINT gone, the drop has nowhere to land on a map with no landing zone of its own.
func _drop_fits() -> void:
	var ch: Dictionary = doc["changes"]
	if ch.has("insertion") and Ops.landing(String(doc["base"]), String(doc["zone"]), Place.start_point(ch.get("place"))).is_empty():
		ch.erase("insertion")


## An event the editor wrote for a unit's arrival time (ARRIVES / ATTACKS) or one of its endings (OWN_ENDS: IF LOST), as it wrote it.
static func _timer_of(e, uid: String) -> bool:
	for pre in (OWN_ENDS if e is Dictionary else {}):
		if String(e.get("id", "")) == "%s_%s" % [pre, uid]:
			var wn: Dictionary = e.get("when", {})
			var l = wn.values()[0] if wn.size() == 1 else null
			return l is Dictionary and String(l.get("of", "")).get_slice(":", 1) == "op_" + uid and e.get("do", []) == [[OWN_ENDS[pre]]] \
				and not ["after", "every", "show", "chance", "one_of"].any(func(k): return e.has(k))
	if not (e is Dictionary and String(e.get("id", "")) == "arrive_" + uid):
		return false
	var w: Dictionary = e.get("when", {})
	var d: Array = e.get("do", [])
	var keys := w.keys()
	keys.sort()
	return (keys == ["t"] or keys == ["reached", "t"]) and d.size() == 1 and d[0] is Array and d[0].size() == 2 and String(d[0][1]) == "op_" + uid \
		and String(d[0][0]) in ["ally_spawn", "release", "raise", "tsf_spawn"] and not ["after", "every", "show", "chance", "one_of"].any(func(k): return e.has(k))


## Does an event other than the unit's own timer name it (op_<id>, ally:op_<id>, group:op_<id>)?
func _named_by_events(uid: String) -> bool:
	for e in (doc["changes"] as Dictionary).get("events", []):
		if _timer_of(e, uid):
			continue
		var txt := JSON.stringify(e)
		if txt.contains("\"op_%s\"" % uid) or txt.contains(":op_%s\"" % uid):
			return true
	return false


## A herd of yours's ORDERS: ATTACK (the file leaves "orders" out), HOLD or ADVANCE; only an advancing herd keeps a route, and
## one with none yet has its points picked at once.
func _set_herd_orders(id: String, o: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	_snap()
	if o == "wait":
		a.erase("orders")
	else:
		a["orders"] = o
	if o != "advance":
		a.erase("route")
	_after()
	if o == "advance" and not a.get("route") is Array:
		_pick_route(id)


## ROUTE (a unit, a convoy, enemy TSFs): how many points; a click picks the next, < takes the last off.
func _route_row(id: String, p: Dictionary, none: String, tip: String) -> void:
	var nr: int = (p.get("route", []) as Array).size()
	_row("ROUTE", none if nr == 0 else ("1 POINT" if nr == 1 else "%d POINTS" % nr), func(dir):
		if dir < 0:
			_route_back(id)
		else:
			_pick_route(id))
	sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = tip


## SPEED (a ground unit's, or a TSF flight's on the move): km/h here, m/s in the file; < and > step, its own speed at the end.
const UNIT_KMH := [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120]
const FLIGHT_KMH := [250, 300, 350, 400, 500, 600, 700]


func _speed_row(id: String, p: Dictionary) -> void:
	var fly := String(p.get("kind", "")) == "flight"
	var opts: Array = [null] + (FLIGHT_KMH if fly else UNIT_KMH.filter(func(v): return v <= _drive_ms(p, true) * 3.6))
	var i := 0
	if p.has("speed"):
		var now := roundi(float(p["speed"]) * 3.6)
		for j in range(1, opts.size()):
			if i == 0 or absi(opts[j] - now) < absi(opts[i] - now):
				i = j
	_row("SPEED", "%d KM/H" % roundi(float(p["speed"]) * 3.6) if p.has("speed") else "STANDARD", func(dir):
		var v = opts[posmod(i + dir, opts.size())]
		_put(id, "speed", null if v == null else snappedf(v / 3.6, 0.01)))
	_tip("How fast it flies on its way. In a fight it moves as it likes." if fly else ("The fastest it drives, on roads and off. STANDARD: %d km/h on a road, %d across country." % [roundi(_drive_ms(p, true) * 3.6), roundi(_drive_ms(p, false) * 3.6)] if ROAD_MS.has(String(p.get("type", ""))) \
		else "The fastest it drives. STANDARD is its own top speed."))


## A ground unit's own top speed, on a road or across country (m/s).
static func _drive_ms(p: Dictionary, road: bool) -> float:
	var t := String(p.get("type", "truck"))
	return ROAD_MS.get(t, DRIVE_MS.get(t, 14.0)) if road else DRIVE_MS.get(t, 14.0)


## A convoy's own rows: when it sets off, and what its arrival or its loss means. The two endings are events of the editor's own
## ("there_<id>", "lost_<id>"), kept to one number: MUST ARRIVE.
func _convoy_rows(id: String, p: Dictionary) -> void:
	var waits := bool(p.get("waits", false))
	_row("SETS OFF", "ON AN EVENT" if waits else "AT ONCE", func(_dir): _put(id, "waits", null if waits else true))
	sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "ON AN EVENT: it stands where it is till one of your events tells it to DRIVE ON (EVENTS, ORDER A UNIT)."
	var n := int(p.get("count", 1))
	var win := _end_at("there", id) >= 0
	var lose := _end_at("lost", id) >= 0
	var need := _convoy_need(id, n)
	_row("WHEN IT ARRIVES", "YOU WIN" if win else "CARRY ON", func(_dir): _set_end("there", id, _convoy_when("there", id, n, need)))
	_row("IF LOST", "YOU LOSE" if lose else "CARRY ON", func(_dir): _set_end("lost", id, _convoy_when("lost", id, n, need)))
	if (win or lose) and n > 1:
		_row("MUST ARRIVE", "ALL %d" % n if need >= n else "%d OF %d" % [need, n], func(dir): _set_convoy_need(id, n, clampi(need + dir, 1, n)))
	var way := _road(p)
	if way.size() > 1:
		var d := 0.0
		for i in way.size() - 1:
			d += way[i].distance_to(way[i + 1])
		# (each 25 m of it at the speed it's driven: on a road or across country, or a SPEED of its own)
		var secs := 0.0
		for i in way.size() - 1:
			var steps := maxi(ceili(way[i].distance_to(way[i + 1]) / 25.0), 1)
			for k in steps:
				var q := way[i].lerp(way[i + 1], (k + 0.5) / steps)
				var ms := minf(_drive_ms(p, p.has("speed") or (ROAD_MS.has(String(p.get("type", ""))) and Allies._on_road(Vector3(q.x, 0.0, q.y)))), float(p.get("speed", 99.0)))
				secs += way[i].distance_to(way[i + 1]) / steps / maxf(ms, 1.0)
		sel_box.add_child(_wrap(menu._label("%.1f km, about %s on the road." % [d / 1000.0, _clock(int(ceilf(secs / 10.0)) * 10)], 13, menu.DIM)))
		if wet_road(way):
			sel_box.add_child(_wrap(menu._label("Part of its way is in the sea. Lead it round.", 13, menu.AMBER)))


## Where a unit with a route drives, from where it starts.
static func _road(p: Dictionary) -> PackedVector2Array:
	if not p.get("route") is Array or not p.get("at") is Array:
		return PackedVector2Array()
	return _points(([p["from"]] if p.get("from") is Array else []) + [p["at"]] + (p["route"] as Array))


## Does a road on the map in hand (Terrain's zone) run into the sea?
static func wet_road(way: PackedVector2Array) -> bool:
	if not Terrain.has_sea():
		return false
	for i in way.size() - 1:
		var n := maxi(ceili(way[i].distance_to(way[i + 1]) / 100.0), 1)
		for k in n + 1:
			var q := way[i].lerp(way[i + 1], float(k) / n)
			if Terrain.height(q.x, q.y) < Terrain.sea_level - 0.5:
				return true
	return false


## How many of a convoy must arrive: what its events say, or half of it.
func _convoy_need(id: String, n: int) -> int:
	var i := _end_at("there", id)
	if i >= 0:
		return clampi(ceili(n * float(_events()[i]["when"]["arrive"].get("pct", 100)) / 100.0 - 0.001), 1, n)
	i = _end_at("lost", id)
	if i >= 0:
		return clampi(n - ceili(n * float(_events()[i]["when"]["loss"].get("pct", 100)) / 100.0 - 0.001) + 1, 1, n)
	return ceili(n / 2.0)


## The WHEN of a convoy's ending: need of its n there; or so many lost that need can't be.
static func _convoy_when(pre: String, id: String, n: int, need: int) -> Dictionary:
	if pre == "there":
		return {"arrive": {"of": "ally:op_" + id, "pct": floori(100.0 * need / n)}}
	return {"loss": {"of": "ally:op_" + id, "pct": floori(100.0 * (n - need + 1) / n)}}


func _set_convoy_need(id: String, n: int, need: int) -> void:
	_snap()
	_fit_convoy(id, n, need)
	_after()


func _fit_convoy(id: String, n: int, need: int) -> void:
	for pre in ["there", "lost"]:
		var i := _end_at(pre, id)
		if i >= 0:
			_events()[i]["when"] = _convoy_when(pre, id, n, need)


## A unit's COUNT: a convoy's MUST ARRIVE stays the same share of it.
func _set_ally_count(id: String, v: int) -> void:
	var p := _fields(id)
	var n := int(p.get("count", 1))
	if String(p.get("orders", "")) != "convoy" or v == n:
		_put(id, "count", v)
		return
	var need := clampi(roundi(float(_convoy_need(id, n)) * v / n), 1, v)
	_put(id, "count", v)
	_fit_convoy(id, v, need)
	_after()


## A unit's ORDERS: only a convoy and a patrol keep a route; a convoy with none yet has its points picked at once.
func _set_ally_orders(id: String, o: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		_put(id, "orders", o)
		return
	if String(a.get("orders", "hold")) == "convoy" and o != "convoy" and _used_as_convoy(id):
		return
	_snap()
	a["orders"] = o
	if not o in ["convoy", "patrol"]:
		a.erase("route")
	if o != "convoy":
		a.erase("waits")
		_drop_ends(id)
		if not a.has("face"):
			a["face"] = 0
	_after()
	if o == "convoy" and not a.get("route") is Array:
		_pick_route(id)


## Events of the player's own that only a convoy can do (it arrives; DRIVE ON, STOP): said, and it stays one.
func _used_as_convoy(id: String) -> bool:
	var nos := []
	for i in _events().size():
		var e: Dictionary = _events()[i]
		if _timer_of(e, id):
			continue
		var ar = (e.get("when", {}) as Dictionary).get("arrive")
		if (ar is Dictionary and String(ar.get("of", "")) == "ally:op_" + id) or (e.get("do", []) as Array).any(func(c):
				return c is Array and c.size() > 2 and String(c[0]) == "ally_order" and String(c[1]) == "op_" + id and str(c[2]) in ["drive", "stop"]):
			nos.append(i)
	if nos.is_empty() and not _held(id):
		return false
	note("Your %s need%s it to be a convoy. Change %s first (EVENTS)." % [event_nos(nos), "s" if nos.size() == 1 else "", "it" if nos.size() == 1 else "them"] if not nos.is_empty()
		else "Another event waits for its arrival or its loss (AFTER). Change that one first.")
	return true


## Enemy TSFs' ORDERS: HOLD (the file leaves "orders" out), PATROL and FLY A ROUTE (their points picked at once when they have none), ATTACK YOU.
func _set_tsf_orders(id: String, o: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	_snap()
	if o == "hold":
		a.erase("orders")
	else:
		a["orders"] = o
	if not o in ["patrol", "route"]:
		a.erase("route")
	_after()
	if o in ["patrol", "route"] and not a.get("route") is Array:
		_pick_route(id)


## A herd of yours's SIZE: its UP TO stays above it.
func _set_herd_size(id: String, v: int) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty() or not a.get("ramp") is Dictionary:
		_put(id, "count", v)
		return
	_snap()
	a["count"] = v
	if int(a["ramp"]["max"]) <= v:
		a["ramp"]["max"] = mini(Place.HERD_COUNT[1], _up_from(v))
		if int(a["ramp"]["max"]) <= v:
			a.erase("ramp")  # (already as big as a herd can be: nothing to grow to)
	_after()


## The first UP TO past a SIZE: the next herd size, at least twice as many unless that's past the most.
static func _up_from(v: int) -> int:
	for hs in HERD_SIZES:
		if hs >= v * 2:
			return hs
	return Place.HERD_COUNT[1]


## GROWS: [add, every] ([0, 0]: off; on from off: UP TO twice its size).
func _set_ramp(id: String, g: Array) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	var cnt := int(a.get("count", 300))
	if int(g[0]) > 0 and cnt >= Place.HERD_COUNT[1]:
		note("A herd of %d can't grow: that's the most a herd can be." % Place.HERD_COUNT[1])
		return
	_snap()
	if int(g[0]) <= 0:
		a.erase("ramp")
	else:
		var mx := int((a.get("ramp", {}) as Dictionary).get("max", 0)) if a.get("ramp") is Dictionary else 0
		a["ramp"] = {"add": int(g[0]), "every": int(g[1]), "max": mx if mx > cnt else mini(Place.HERD_COUNT[1], _up_from(cnt))}
	_after()


func _set_ramp_max(id: String, v: int) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty() or not a.get("ramp") is Dictionary:
		return
	_snap()
	a["ramp"]["max"] = v
	_after()


## REPEATS: OFF, or a time from REPEATS (fmt: "EVERY %d MIN" for a herd, "AFTER %d MIN" for the big ones).
func _height_row(id: String, p: Dictionary) -> void:
	var h := int(p.get("height", 0))
	_row("COMES IN", "ON THE GROUND" if h <= 0 else "FALLS FROM %d m" % h, func(dir):
		var v := step_height(h, dir)
		_put(id, "height", null if v <= 0 else v))
	sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = "It falls from the sky onto its point, and nothing can hurt it on the way down."


## The next height up or down HEIGHTS from this one (a file's own may be between two).
static func step_height(h: int, dir: int) -> int:
	var i := 0
	for k in HEIGHTS.size():
		if absi(HEIGHTS[k] - h) < absi(HEIGHTS[i] - h):
			i = k
	return HEIGHTS[posmod(i + dir, HEIGHTS.size())]


func _repeat_row(id: String, p: Dictionary, fmt: String, tip: String) -> void:
	var rs := int(p.get("repeat_s", 0))
	var ri := maxi(REPEATS.find(rs), 0)
	_row("REPEATS", "OFF" if rs <= 0 else fmt % roundi(rs / 60.0), func(dir): _set_repeat(id, REPEATS[posmod(ri + dir, REPEATS.size())]))
	sel_box.get_child(sel_box.get_child_count() - 1).get_child(2).tooltip_text = tip


func _set_repeat(id: String, v: int) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	_snap()
	if v <= 0:
		a.erase("repeat_s")
	else:
		a["repeat_s"] = v
	_after()


## A TSF flight of yours's ORDERS: HOLD (the file leaves "orders" out), PATROL (its route: picked at once when it has none),
## ESCORT, ATTACK (a herd of yours: the first, or none yet).
func _set_flight_orders(id: String, o: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	if o == "attack" and _my_herds().is_empty():
		note("Put down a BETA HERD of yours first: a flight can only attack one of yours.")
		return
	_snap()
	if o == "hold":
		a.erase("orders")
	else:
		a["orders"] = o
	if not o in ["patrol", "attack"]:
		a.erase("speed")
	if o != "patrol":
		a.erase("route")
	if o != "attack":
		a.erase("target")
	elif not _my_herds().has(String(a.get("target", ""))):
		a["target"] = _my_herds()[0]
	_after()
	if o == "patrol" and not a.get("route") is Array:
		_pick_route(id)


## The herds of yours, by id (a flight's TARGET).
func _my_herds() -> Array:
	var out := []
	var add: Dictionary = _place()["add"]
	for k in add:
		if String(add[k].get("kind", "")) == "herd":
			out.append(String(k))
	return out


## ROUTE: each click on the map is the herd's next point (MAX_ROUTE at most); a right-click or Esc stops.
func _pick_route(id: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	if (a.get("route", []) as Array).size() >= Place.MAX_ROUTE:
		note("That's the most points a route can have (%d)." % Place.MAX_ROUTE)
		return
	arm = []
	_point_cb = _add_route_point.bind(id)
	map.arming = "ROUTE POINT"
	map.grab_focus()
	note("Click the map for each point it %s to, in order. Right-click when it's done." % {"flight": "flies", "ally": "drives", "enemy_tsf": "flies"}.get(String(a.get("kind", "")), "walks"))
	map.queue_redraw()


func _add_route_point(at: Vector2, id: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty():
		return
	_snap()
	if not a.get("route") is Array:
		a["route"] = []
	a["route"].append([int(at.x), int(at.y)])
	_after()
	_pick_route(id)


func _route_back(id: String) -> void:
	var a: Dictionary = _place()["add"].get(id, {})
	if a.is_empty() or not a.get("route") is Array:
		return
	_snap()
	(a["route"] as Array).pop_back()
	if (a["route"] as Array).is_empty():
		a.erase("route")
	_after()


# --- edits ------------------------------------------------------------------------------------

## UNDO's picture of the draft: everything in it but its name, RULES' changes too.
func _state() -> Array:
	return [(doc["changes"] as Dictionary).duplicate(true), doc.get("seed", "fresh"), doc.get("grade", ""), map.selected, (doc.get("sounds", {}) as Dictionary).duplicate()]


func _snap() -> void:
	undos.append(_state())
	redos.clear()
	if undos.size() > UNDO_MAX:
		undos.pop_front()


## The maker's name or briefing (MISSION's boxes): nothing on the map to draw again.
func typed() -> void:
	saved_l.visible = ops.doc != ops.saved
	save_b.add_theme_color_override("font_color", menu.AMBER if ops.doc != ops.saved else menu.DIM)
	_check_in = 0.5


## A change made on one of operations_page.gd's pages: RULES' rows.
func changed() -> void:
	sync()
	_check_in = 0.5


func _process(dt: float) -> void:
	if ops == null or _check_in < 0.0:
		return
	_check_in -= dt
	if _check_in >= 0.0:
		return
	_check_in = -1.0
	var was := issue
	issue = Ops.check(doc)
	if issue != was:
		_tab_look("test")
		issue_b.visible = issue != ""
		issue_b.text = "TO FIX:  " + issue


func _after(said := "") -> void:
	_tidy()
	var pl = (doc["changes"] as Dictionary).get("place")
	var e := Place.check_shape(pl) if pl is Dictionary else ""
	var evs = (doc["changes"] as Dictionary).get("events")
	if e == "" and evs is Array:
		e = Place.check_events(evs, {}, pl if pl is Dictionary else {})
	var dr = (doc["changes"] as Dictionary).get("director")
	if e == "" and dr != null:
		e = OpDirector.check_shape(dr)
	if e == "" and (doc["changes"] as Dictionary).has("objectives"):
		e = Ops.Objectives.check(doc["changes"]["objectives"])
	if e == "":
		e = Ops.Objectives.check_events(doc["changes"])
	if e == "" and (doc["changes"] as Dictionary).has("radio"):
		e = Ops.OwnRadio.check(doc["changes"]["radio"])
	note(e if e != "" else said)
	_check_in = 0.5
	_refresh()


## A stock unit changed: the roll is fixed (as it is previewed), so the mission's units are where the player put them.
func _pin() -> String:
	if doc.get("seed", "fresh") is String:
		doc["seed"] = 0
		return "The roll is fixed now, so the mission's own units stay where you put them."
	return ""


func _put(id: String, key: String, value) -> void:
	_snap()
	var pl := _place()
	var said := ""
	if pl["add"].has(id):
		var a: Dictionary = pl["add"][id]
		var d := _drive_of(a) if key in ["at", "face"] else 0
		if value == null:
			a.erase(key)  # (back to the default: a herd's AS THE MIX, NORMAL spread)
		else:
			a[key] = value
		if d > 0:
			a["from"] = _behind(a, d)  # (DRIVES IN keeps its distance behind the unit)
	else:
		said = _pin()
		var up: Dictionary = pl["update"].get(id, {})
		if value == null or _same(stock[id].get(key), value):
			up.erase(key)
		else:
			up[key] = value
		if up.is_empty():
			pl["update"].erase(id)
		else:
			pl["update"][id] = up
	_after(said)


static func _same(a, b) -> bool:
	if a is Array and b is Array and a.size() == 2 and b.size() == 2:
		return is_equal_approx(float(a[0]), float(b[0])) and is_equal_approx(float(a[1]), float(b[1]))
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return a == b


func _moved(id: String, at: Vector2) -> void:
	_put(id, "at", [int(at.x), int(at.y)])


func _remove(id: String) -> void:
	if id == "" or map.item(id).is_empty():
		return
	if bool(map.item(id).get("locked", false)):
		note("The story needs this one. Move it instead.")
		return
	var pl := _place()
	if pl["add"].has(id):
		if _named_by_events(id) or _held(id):
			var used := _events_naming(id).filter(func(i): return not _timer_of(_events()[i], id) or _held(id))
			note("Your %s need%s this unit. Change %s first (ITS EVENTS, on the right)." % [event_nos(used), "s" if used.size() == 1 else "", "it" if used.size() == 1 else "them"])
			return
		_snap()
		pl["add"].erase(id)
		pl["update"].erase(id)
		_drop_fits()
		for k in pl["add"]:
			if String(pl["add"][k].get("target", "")) == id:
				pl["add"][k].erase("target")  # (a flight that attacked it: it holds instead)
				pl["add"][k].erase("orders")
		goals.forget(id)  # (an objective's marker on it)
		var evs := _events()
		for i in range(evs.size() - 1, -1, -1):
			if _timer_of(evs[i], id):
				evs.remove_at(i)
		_drop_gone()
		map.selected = ""
		_after()
		return
	_snap()
	var said := _pin()
	if not pl["remove"].has(id):
		pl["remove"].append(id)
	pl["update"].erase(id)
	map.selected = ""
	_after(said)


func _arm(a: Array) -> void:
	if (_place()["add"] as Dictionary).size() >= Place.MAX_ADDS:
		_tidy()
		note("That's the most a custom mission can add (%d)." % Place.MAX_ADDS)
		return
	if String(a[1]) == "enemy_tsf":
		if Place.own_tsfs(stock_m):
			_tidy()
			note("This mission has enemy TSFs of its own. Put yours on another mission.")
			return
		if _tsfs() >= Place.MAX_TSF:
			_tidy()
			note("That's the most enemy TSFs a custom mission can have (%d)." % Place.MAX_TSF)
			return
	_tidy()
	_disarm()
	arm = a
	map.arming = String(a[0])
	_lit()
	if map.keys:
		map.key_start()
	map.grab_focus()
	note("Click the map to put the %s down. Right-click to cancel." % String(a[0]).to_lower().replace("ifvs", "IFVs").replace("beta", "BETA").replace("farp", "FARP").replace("tsfs", "TSFs").replace("tsf ", "TSF "))
	map.queue_redraw()


func _disarm() -> void:
	arm = []
	_point_cb = Callable()
	map.arming = ""
	note("")
	_lit()
	map.queue_redraw()


## The ADD in hand stays lit on the list.
func _lit() -> void:
	for k in add_buttons:
		add_buttons[k].add_theme_color_override("font_color", menu.AMBER if not arm.is_empty() and arm[0] == k else menu.DIM)


func _placed(at: Vector2) -> void:
	if _point_cb.is_valid():
		var cb := _point_cb
		_disarm()
		cb.call(at)
		return
	if arm.is_empty():
		return
	_snap()
	var pl := _place()
	var base := String(arm[0]).to_lower().replace(" ", "_").replace("beta_", "").replace("-", "")  # ("A-10s": a10s_1)
	var id := _new_id(base)
	var it := {"kind": String(arm[1]), "at": [int(at.x), int(at.y)]}
	it.merge((arm[2] as Dictionary).duplicate(true))
	if it["kind"] == "start":
		for k in (pl["add"] as Dictionary).keys():
			if String(pl["add"][k].get("kind", "")) == "start":
				it["face"] = pl["add"][k].get("face", 0)  # (one per mission: it moves)
				pl["add"].erase(k)
				id = k
	pl["add"][id] = it
	if it["kind"] == "enemy_tsf":
		it["count"] = clampi(Place.MAX_TSF - _tsfs() + int(it["count"]), 1, int(it["count"]))
	if String(it.get("orders", "")) == "convoy" and not Ops.Objectives.wins_by_all(doc["changes"]) and not _events().any(func(e): return (e.get("do", []) as Array).has(["win"])):
		# (the escort mission's two endings, on its own rows; a second convoy, or a mission with a win of its own already, is left at CARRY ON)
		_events().append({"id": "there_" + id, "when": _convoy_when("there", id, int(it["count"]), ceili(int(it["count"]) / 2.0)), "do": [["win"]]})
		_events().append({"id": "lost_" + id, "when": _convoy_when("lost", id, int(it["count"]), ceili(int(it["count"]) / 2.0)), "do": [["lose"]]})
	arm = []
	map.arming = ""
	_lit()
	map.selected = id
	if page != "waves":
		_page("units")
	_after()
	if String(it.get("orders", "")) == "convoy":
		_pick_route(id)


## The enemy TSFs on the map (MAX_TSF at most).
func _tsfs() -> int:
	var n := 0
	var add: Dictionary = _place()["add"]
	for k in add:
		if String(add[k].get("kind", "")) == "enemy_tsf":
			n += int(add[k].get("count", 4))
	return n


func _undo() -> void:
	_go_to(undos, redos)


func _redo() -> void:
	_go_to(redos, undos)


func _go_to(from: Array, to: Array) -> void:
	if from.is_empty():
		return
	to.append(_state())
	var u: Array = from.pop_back()
	doc["changes"] = u[0]
	doc["seed"] = u[1]
	doc["grade"] = u[2]
	if (u[4] as Dictionary).is_empty():
		doc.erase("sounds")
	else:
		doc["sounds"] = u[4]
	map.selected = ""
	note("")
	_tidy()
	sync()
	map.selected = u[3] if not map.item(u[3]).is_empty() else ""
	if events.editing >= events.list().size():
		events.editing = -1
	_tidy()
	_check_in = 0.5
	_refresh()
	if page == "rules":
		ops._rules(ops.pages[ops.RULES].get_meta("scroll").scroll_vertical)


## A second one like it, beside it. Its arrival time comes along; what your events do with the first stays the first's.
func _duplicate(id: String) -> void:
	if id == "" or map.item(id).is_empty():
		return
	if (_place()["add"] as Dictionary).size() >= Place.MAX_ADDS:
		_tidy()
		note("That's the most a custom mission can add (%d)." % Place.MAX_ADDS)
		return
	var it: Dictionary = map.item(id)
	if not (it["mine"] or it["kind"] in ["ally", "defence"]) or it["kind"] == "start":
		return
	var a: Dictionary = _fields(id).duplicate(true)
	if not it["mine"]:
		a["kind"] = it["kind"]
		var takes: Array = Place.fields_of(String(it["kind"]))
		for k in a.keys():
			if not takes.has(k):
				a.erase(k)
	_snap()
	var off := Vector2(maxf(300.0, 34.0 * map._ui * map.mpx), 0.0)
	if float(a["at"][0]) + off.x > map.HALF_PLAY:
		off = -off
	for k in ["at", "from"]:
		if a.get(k) is Array:
			a[k] = [roundi(clampf(float(a[k][0]) + off.x, -map.HALF_PLAY, map.HALF_PLAY)), roundi(float(a[k][1]))]
	for q in a.get("route", []):
		q[0] = roundi(clampf(float(q[0]) + off.x, -map.HALF_PLAY, map.HALF_PLAY))
	var base: String = id.rsplit("_", true, 1)[0] if it["mine"] and id.rsplit("_", true, 1).size() == 2 and id.rsplit("_", true, 1)[1].is_valid_int() else (id if it["mine"] else String(it["kind"]))
	var nid := _new_id(base)
	_place()["add"][nid] = a
	if bool(a.get("reserve", false)):
		for e in _events():
			if String(e.get("id", "")) == "arrive_" + id and _timer_of(e, id):  # (its arrival, not its own YOU WIN or YOU LOSE)
				_events().append({"id": "arrive_" + nid, "when": (e["when"] as Dictionary).duplicate(true), "do": [[e["do"][0][0], "op_" + nid]]})
				break
	map.selected = nid
	_after()


func _new_id(base: String) -> String:
	var n := 1
	while _place()["add"].has("%s_%d" % [base, n]) or stock.has("%s_%d" % [base, n]):
		n += 1
	return "%s_%d" % [base, n]


## The events that name a unit of yours (its arrival's too), by their places in the list.
func _events_naming(uid: String) -> Array:
	var out := []
	var evs: Array = (doc["changes"] as Dictionary).get("events", [])
	var ref := "op_" + uid if _mine(uid) else uid.trim_prefix("ally:")
	for i in evs.size():
		var txt := JSON.stringify(evs[i])
		if txt.contains("\"%s\"" % ref) or txt.contains(":%s\"" % ref):
			out.append(i)
	return out


## "event 2", "events 2 and 5": where to look before something can go.
func event_nos(list: Array) -> String:
	var nos := list.map(func(i): return str(i + 1))
	return ("event " + nos[0]) if nos.size() == 1 else "events %s and %s" % [", ".join(PackedStringArray(nos.slice(0, -1))), nos[-1]]


func _reset() -> void:
	var ch: Dictionary = doc["changes"]
	if not ch.has("place"):
		return
	var adds: Dictionary = (ch["place"] as Dictionary).get("add", {})
	for uid in adds:
		if _named_by_events(uid) or _held(uid):
			note("Some of your events use your units. Take those events out first (EVENTS).")
			return
	_snap()
	ch.erase("place")
	_drop_fits()
	goals.forget("")
	var evs := _events()
	for i in range(evs.size() - 1, -1, -1):
		for uid in adds:
			if _timer_of(evs[i], uid):
				evs.remove_at(i)
				break
	if _gone_at() >= 0 and (evs[_gone_at()] as Dictionary).get("do", []) == [["win"]]:
		evs.remove_at(_gone_at())
	map.selected = ""
	_after("Every unit is back where the mission has it. UNDO brings your changes back.")


## The map's ground back as it was (the menu's own backdrops read Terrain).
func close() -> void:
	Crash.note_doing("")
	radio.stop()
	give_back()
	if old_zone != "" and old_zone != Terrain.zone:
		Terrain.set_zone(old_zone)


func _input(event: InputEvent) -> void:
	if ops == null or not is_visible_in_tree():
		return
	var f := get_viewport().gui_get_focus_owner()
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if f == ops.fields.get("briefing") or f == ops.fields.get("author"):  # (typing: Esc is out of the box, not out of the builder)
			ops.fields["mission"].grab_focus()
			return
		if map.drop():
			return
		if not arm.is_empty() or _point_cb.is_valid():
			_disarm()
		elif page == "events" and events.picking >= 0:
			events.picking = -1
			_refresh()
		elif page == "events" and events.editing >= 0:
			events.editing = -1
			_refresh()
		elif page == "waves" and waves.pick != "":
			waves.pick = ""
			_refresh()
		elif page == "radio" and radio.shut() or page == "objectives" and goals.shut():
			_refresh()
		elif page == "units" and map.selected != "":
			map.selected = ""
			_refresh()
		elif f == map:
			_focus_panel()
		elif menu._page != ops.HOME or page != "mission":
			ops._home("mission")
		else:
			ops._close()
		return
	if event is InputEventJoypadButton and event.pressed:
		if PadInput.me != null and not PadInput.me._live():
			return
		if PadInput.me != null and not PadInput.using:
			PadInput.me._use(true)
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			get_viewport().set_input_as_handled()
			_next_tab(1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1)
		elif event.button_index == JOY_BUTTON_Y:
			get_viewport().set_input_as_handled()
			_focus_map()
		return
	if not event is InputEventKey or not event.pressed or event.echo or f is LineEdit or f is TextEdit:
		if event is InputEventKey and event.pressed and event.keycode == KEY_S and event.ctrl_pressed:
			get_viewport().set_input_as_handled()
			ops._save_now()
		return
	var took := true
	if event.ctrl_pressed:
		match event.keycode:
			KEY_Z:
				if event.shift_pressed:
					_redo()
				else:
					_undo()
			KEY_Y:
				_redo()
			KEY_D:
				_duplicate(map.selected)
			KEY_S:
				ops._save_now()
			_:
				took = false
	elif event.keycode in [KEY_DELETE, KEY_BACKSPACE] and map.selected != "":
		_remove(map.selected)
	elif event.keycode >= KEY_1 and event.keycode < KEY_1 + TABS.size():
		_tab(TABS[event.keycode - KEY_1][0])
	elif event.keycode == KEY_M:
		_focus_map()
	elif event.keycode == KEY_F1:
		ops._help()
	else:
		took = false
	if took:
		get_viewport().set_input_as_handled()


func _next_tab(d: int) -> void:
	var i := 0
	for k in TABS.size():
		if TABS[k][0] == page:
			i = k
	_tab(TABS[posmod(i + d, TABS.size())][0])


## The map by keyboard or controller (M / Y), and back to the panel (Esc / B).
func _focus_map() -> void:
	map.grab_focus()
	map.key_start()


func _focus_panel() -> void:
	if page in ["units", "waves", "objectives", "events", "radio"]:
		if not _first_in(sel_box):
			_first_in(rail)
	else:
		_first_in(ops.pages[menu._page])
