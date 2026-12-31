extends RefCounted
## THE HANGAR'S OS TAB (LoadoutEditor; 0.7.11, the Developer 2026-12-22: "configs set from the hangar as operating system config"): the TSF OS's
## settings a sortie starts with, and the named presets (the pylons' only) RUN <NAME> puts on in the field. Left: which one is being set. Right: a
## page a pylon (fire mode; autofire's range, targets, order and 120 mm) and the machine's own. Saved at each click (TsfOs.store).

const TsfOs := preload("res://scripts/tsf_os.gd")
const W := 430.0
const RANGES := [0, 150, 300, 450, 600, 1000]
const MODE_CHIPS := [["auto", "FULL AUTO"], ["semi", "SEMI"], ["burst", "BURST"], ["follow", "AS HAND GUNS"]]
const KIND_CHIPS := [["laser", "LASER"], ["grappler", "GRAPPLER"], ["tank", "TANK"], ["destroyer", "DESTROYER"], ["special", "BIG BETA"], ["warrior", "SOLDIER"]]

var ed  # LoadoutEditor
var _d := {}
const MACHINE := 4
const PAGE_NAMES := ["1 LEFT", "2 RIGHT", "3 EXTRA LEFT", "4 EXTRA RIGHT", "MACHINE"]
var _page := 0  # the pylon shown, or MACHINE
var _at := ""  # the preset being set ("" the start-up settings)
var _del := ""
var _typed := ""
var _named = null  # what's being typed for the OS's name (null: nothing)


func _init(editor) -> void:
	ed = editor


func build_tab(left: VBoxContainer, right: VBoxContainer) -> void:
	_d = TsfOs.saved()
	if TsfOs.preset_index(_d["presets"], _at) < 0:
		_at = ""
	left.add_child(ed._head("TSF OS", "機体制御"))
	left.add_child(ed._small("How your pylon guns and your machine are set. In a sortie, [%s] opens the OS: type PYLON LR FIREMODE BURST, or HELP." % KeyBinds.short("os_terminal")))
	left.add_child(ed._head("NAME YOUR OS", "機体制御名"))
	left.add_child(ed._name_row("OsName", Lang.t("name your operating system"), _named if _named != null else TsfOs.own_name(), func(_t: String): return -1, func(t: String): _named = t, _name_it))
	left.add_child(ed._head("PYLONS AND MACHINE", "動作設定"))
	var st: Button = ed._chip("START-UP SETTINGS", _at == "", _open.bind(""))
	st.name = "OsStart"
	st.custom_minimum_size = Vector2(ed.COL_W, 28)
	left.add_child(st)
	left.add_child(ed._head("PRESETS", "登録設定"))
	left.add_child(ed._small("Ready before you need them: RUN and the name puts one on in the field."))
	for p: Dictionary in _d["presets"]:
		var nm := String(p["name"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var b: Button = ed._chip(nm, _at == nm, _open.bind(nm))
		b.name = "Preset"
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (the player's own words)
		b.custom_minimum_size = Vector2(ed.COL_W - 28.0, 26)
		row.add_child(b)
		var x: Button = ed._chip("X", _del == nm, _delete.bind(nm))
		x.name = "Delete"
		x.tooltip_text = "Delete this preset"
		x.custom_minimum_size = Vector2(26, 26)
		row.add_child(x)
		left.add_child(row)
	left.add_child(ed._name_row("PresetName", Lang.t("name a new preset"), _typed, func(t: String): return TsfOs.preset_index(_d["presets"], t), func(t: String): _typed = t, _keep))

	right.custom_minimum_size.x = W
	var pages: Array = [0, 1] + ed.aux_sides().map(func(k): return 2 + int(k))  # (3 and 4: an extra pair of arms, a mod's machine)
	if _at == "":
		pages.append(MACHINE)
	if not _page in pages:
		_page = 0
	_row(right, "", pages.map(func(k): return [PAGE_NAMES[k], _page == k, _turn.bind(k)]))
	if _page == MACHINE:
		_machine(right)
		return
	var i := _page
	right.add_child(ed._head(TsfOs.SIDES[i], ["左兵装担架", "右兵装担架", "左副腕", "右副腕"][i]))
	var s: Dictionary = _sides()[i]
	_row(right, "FIRE MODE", MODE_CHIPS.map(func(m): return [m[1], s["mode"] == m[0], _pick.bind(i, "mode", m[0])]))
	var rs := RANGES.duplicate()
	if not int(s["range"]) in rs:  # (one typed at the console)
		rs.append(int(s["range"]))
		rs.sort()
	_row(right, "AUTOFIRE RANGE", rs.map(func(r): return ["FULL" if r == 0 else "%d M" % r, int(s["range"]) == r, _pick.bind(i, "range", r)]))
	var t: Array = s["targets"]
	_row(right, "AUTOFIRE TARGETS", [["ALL", t.is_empty(), _pick.bind(i, "targets", [])]] + KIND_CHIPS.map(func(k): return [Lang.t(k[1], Lang.BETA), k[0] in t, _target.bind(i, k[0])]))
	_row(right, "AUTOFIRE TAKES FIRST  (IN THE ORDER YOU PRESS THEM)", [["NO ORDER", (s["first"] as Array).is_empty(), _pick.bind(i, "first", [])]]
		+ KIND_CHIPS.map(func(k): return [_nth(s["first"], k[0], Lang.t(k[1], Lang.BETA)), k[0] in s["first"], _pick.bind(i, "first", _flip(s["first"], k[0]))]))
	if i < 2:
		var big: Array = s["big"]
		var some := not big.is_empty() and big.size() < TsfOs.KINDS.size()  # (only on some, typed at the console)
		_row(right, "AUTOFIRE'S 120 MM", [["OFF", big.is_empty(), _pick.bind(i, "big", [])], ["ON", big.size() == TsfOs.KINDS.size(), _pick.bind(i, "big", TsfOs.KINDS.duplicate())]]
			+ ([[TsfOs.listed(big, " + "), true, _pick.bind(i, "big", big)]] if some else []))
	_row(right, "", [["SAME FOR EVERY PYLON", false, _copy.bind(i)]])
	if _at != "":
		var p: Dictionary = _d["presets"][TsfOs.preset_index(_d["presets"], _at)]
		right.add_child(ed._head("AUTOFIRE", "自動射撃"))
		_row(right, "WHEN IT RUNS", [["", "LEAVE AS IT IS"], ["on", "TURN ON"], ["off", "TURN OFF"]].map(func(a): return [a[1], p["autofire"] == a[0], _autofire.bind(a[0])]))
	right.add_child(ed._small("Range and targets only hold autofire back: they never reach further than the pylon's own fire control. On the triggers, you pick the target.", W))


## The machine's own settings, as a sortie starts.
func _machine(right: VBoxContainer) -> void:
	var y: Dictionary = _d["sys"]
	right.add_child(ed._head("MACHINE", "機体設定"))
	_row(right, "ZOOM KEY OPENS AT", TsfOs.ZOOMS.map(func(z): return ["X%d" % z, int(y["zoom"]) == z, _set_sys.bind("zoom", z)]))
	_row(right, "HAND GUNS AT THE START", [["", "AS I LEFT THEM"], ["auto", "FULL AUTO"], ["semi", "SEMI"], ["burst", "BURST"]].map(func(a): return [a[1], y["hands"] == a[0], _set_sys.bind("hands", a[0])]))
	_row(right, "PYLONS AT THE START", TsfOs.OUTS.map(func(o): return [TsfOs.OUT_NAMES[o], y["out"] == o, _set_sys.bind("out", o)]))
	_row(right, "LOW AMMO WARNING", _with([0, 10, 20, 30, 40, 50], y["ammo"]).map(func(n): return ["OFF" if n == 0 else "%d%%" % n, int(y["ammo"]) == n, _set_sys.bind("ammo", n)]))
	_row(right, "LOW FUEL WARNING", _with([20, 30, 40, 50], y["fuel"]).map(func(n): return ["%d%%" % n, int(y["fuel"]) == n, _set_sys.bind("fuel", n)]))
	_row(right, "AUTOFIRE'S CAMERA", [["ON", y["cam"], _set_sys.bind("cam", true)], ["OFF", not y["cam"], _set_sys.bind("cam", false)]])
	_row(right, "HUD BRIGHTNESS", _with([50, 60, 70, 80, 90, 100], y["hud"]).map(func(n): return ["%d%%" % n, int(y["hud"]) == n, _set_sys.bind("hud", n)]))
	_row(right, "QUICK TURN  (TWO KEYS TOGETHER)", _with([0, 45, 60, 75, 90, 120, 180], y["turn"]).map(func(n): return ["HOLD TO TURN" if n == 0 else "%d°" % n, int(y["turn"]) == n, _set_sys.bind("turn", n)]))
	_row(right, "FLASHLIGHT IN LOW LIGHT", [["BY KEY ONLY", not y["light"], _set_sys.bind("light", false)], ["COMES ON BY ITSELF", y["light"], _set_sys.bind("light", true)]])
	if Equipment.wire() != "":  # (the game has no missiles of its own)
		_row(right, "MISSILES LOCK FIRST  (IN THE ORDER YOU PRESS THEM)", [["THEIR OWN ORDER", (y["locks"] as Array).is_empty(), _set_sys.bind("locks", [])]]
			+ TsfOs.LOCK_KINDS.map(func(k): return [_nth(y["locks"], k, Lang.t(TsfOs.SHORT[k], Lang.BETA)), k in y["locks"], _set_sys.bind("locks", _flip(y["locks"], k))]))


static func _with(a: Array, v) -> Array:  # (one typed at the console)
	if not int(v) in a:
		a.append(int(v))
		a.sort()
	return a


static func _nth(a: Array, k: String, title: String) -> String:
	return "%d %s" % [a.find(k) + 1, title] if k in a else title


static func _flip(a: Array, k: String) -> Array:
	return a.filter(func(x): return x != k) if k in a else a + [k]


func _set_sys(k: String, v) -> void:
	_d["sys"][k] = v
	_store()


func _turn(k: int) -> void:
	_page = k
	ed.refresh.call_deferred()


func _copy(i: int) -> void:
	for k in TsfOs.PYLONS:
		if k != i:
			_sides()[k] = _sides()[i].duplicate(true)
	_store()
	ed._say_note("EVERY PYLON SET ALIKE")


func _row(col: VBoxContainer, title: String, chips: Array) -> void:
	if title != "":
		col.add_child(ed._label(title, 11, ed.DIM))
	var f := HFlowContainer.new()
	f.custom_minimum_size = Vector2(W, 0)
	f.add_theme_constant_override("h_separation", 4)
	f.add_theme_constant_override("v_separation", 4)
	for c: Array in chips:
		f.add_child(ed._chip(c[0], c[1], c[2]))
	col.add_child(f)


func _sides() -> Array:
	return _d["start"] if _at == "" else _d["presets"][TsfOs.preset_index(_d["presets"], _at)]["sides"]


func _store() -> void:
	TsfOs.store(_d)
	if _at == "":
		TsfOs.apply_sys(_d["sys"])
		TsfOs.apply(_d["start"])  # (the hangar opened between lives in a sortie: on the next machine)
	ed.refresh.call_deferred()  # (not under the button being pressed)


func _open(nm: String) -> void:
	_at = nm
	_del = ""
	ed.refresh.call_deferred()


func _pick(i: int, key: String, v) -> void:
	_sides()[i][key] = v
	_store()


## A class on or off; the last one off is ALL again.
func _target(i: int, kind: String) -> void:
	var t: Array = (_sides()[i]["targets"] as Array).duplicate()
	if kind in t:
		t.erase(kind)
	else:
		t.append(kind)
	_pick(i, "targets", TsfOs.clean_targets(t))


func _autofire(v: String) -> void:
	_d["presets"][TsfOs.preset_index(_d["presets"], _at)]["autofire"] = v
	_store()


## The operating system's own name ("" takes it off).
func _name_it(t: String) -> void:
	TsfOs.name_it(t)
	_named = null
	ed._say_note("YOUR OS:  %s" % TsfOs.own_name() if TsfOs.own_name() != "" else "NO NAME")
	ed.refresh.call_deferred()


## A new preset under that name, from what's on screen (one already there: replaced by it).
func _keep(t: String) -> void:
	var nm := TsfOs.clean_name(t)
	if nm == "":
		ed._say_note("TYPE A NAME FOR IT FIRST")
		return
	var ps: Array = _d["presets"]
	var i := TsfOs.preset_index(ps, nm)
	if i < 0 and ps.size() >= TsfOs.PRESETS_MAX:
		ed._say_note("%d PRESETS AT MOST: DELETE ONE FIRST" % TsfOs.PRESETS_MAX)
		return
	var p := {"name": nm, "sides": _sides().duplicate(true), "autofire": "" if _at == "" else String(ps[TsfOs.preset_index(ps, _at)]["autofire"])}
	if i < 0:
		ps.append(p)
	else:
		ps[i] = p
	_typed = ""
	_at = nm
	_store()
	ed._say_note("SAVED:  RUN %s" % nm)


func _delete(nm: String) -> void:
	if _del != nm:
		_del = nm
		ed._say_note("PRESS X AGAIN TO DELETE:  %s" % nm)
		ed.refresh.call_deferred()
		return
	_del = ""
	if _at == nm:
		_at = ""
	(_d["presets"] as Array).remove_at(TsfOs.preset_index(_d["presets"], nm))
	_store()
	ed._say_note("DELETED:  %s" % nm)
