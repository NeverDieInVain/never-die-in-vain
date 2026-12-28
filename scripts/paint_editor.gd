extends RefCounted
## THE HANGAR'S ADVANCED TAB (0.7.8; the Developer 2026-12-17: "a custom paint mode, more colours and players can assign schemes /
## palettes and paint onto areas of the TSF directly ... under a more advanced TSF Livery/customiser menu", then "Build it").
## LoadoutEditor makes one and hands it the tab's columns, the view's mouse and the keys, as it does DecalEditor. On the left the
## eight colours of the palette (the main, trim and accent, five more), any colour for each, and the palettes the player has
## kept (SavedPalettes). On the right the brush: how much a click paints (a face, a plate, the whole part), both sides at once,
## the eraser. A click on the TSF paints what's lit up under the pointer. TsfPaint has the rules and puts it on the model.
##
## The machine holds still (LoadoutEditor.hold_still) and is painted as it stands (MechModel.repaint); only a change of the main,
## trim or accent builds it again, once the picker rests. Saved HOLD_SAVE after the last change, and on leaving the tab.

const TsfPaint := preload("res://scripts/tsf_paint.gd")
const SavedPalettes := preload("res://scripts/saved_palettes.gd")
const Saves := preload("res://scripts/named_saves.gd")
const HOLD_SAVE := 0.6
const HOLD_BUILD := 0.25  # s the picker rests before the machine is built again
const REPAINT_EVERY := 0.06
const UNDO_MAX := 60
const CLICK := 4.0  # px the mouse may go between press and release and still be a click
const SLOT_NAMES := ["ARMOUR", "FRAME / TRIM", "ACCENT", "COLOUR 4", "COLOUR 5", "COLOUR 6", "COLOUR 7", "COLOUR 8"]
const SIZE_NAMES := {"face": "FACE", "plate": "PLATE", "part": "WHOLE PART"}
const SIZE_CTX := "paint brush"  # (a flat face of the armour, not a person's: a translation has its own word for it, make_template.py CONTEXTS)

var E: LoadoutEditor
var slot := 3  # the colour on the brush
var size := "plate"
var both := true  # left and right at once
var erase := false
var _undo: Array = []  # [the livery's look before a change]
var _step := ""  # what the last undo step was made for: a drag over the picker makes one step, not sixty
var _step_t := 0.0
var _mech: MechModel
var _at := Vector2.INF  # the pointer on the view
var _moved := false  # ... since the highlight was last worked out
var _hover := {}  # TsfPaint.pick under it
var _drag := false
var _went := 0.0
var _save_t := -1.0
var _build_t := -1.0
var _paint_t := -1.0
var _marks: Array[MeshInstance3D] = []  # the highlight: under the pointer, and its twin
var _lit := ""  # what the highlight shows now
var _fill: StandardMaterial3D
var _line: StandardMaterial3D
var _typed := ""
var _del := ""
# the tab's pieces that change without building it again
var _swatches: Array[Button] = []
var _picker: ColorPicker
var _slot_label: Label
var _tools: VBoxContainer


func _init(e: LoadoutEditor) -> void:
	E = e


func active() -> bool:
	return E.tab == "advanced" and E.mech != null and TsfPaint.supports(E.mech)


# ============================================================ the paint in and out

func _list() -> Array:
	return TsfPaint.records(E.liv, E.mech.style_id())


func _look() -> Dictionary:
	var out := {}
	for k: String in TsfPaint.BASE + ["palette", "paint"]:
		if E.liv.has(k):
			out[k] = E.liv[k]
	return out


func _remember(what := "") -> void:
	if what != "" and what == _step and E._t - _step_t < 1.0:
		_step_t = E._t
		return
	_step = what
	_step_t = E._t
	_undo.append(_look())
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()


## A new list of painted areas onto the livery and the machine.
func _write(list: Array) -> void:
	var all: Dictionary = (E.liv.get("paint", {}) as Dictionary).duplicate(true)
	if list.is_empty():
		all.erase(E.mech.style_id())
	else:
		all[E.mech.style_id()] = list
	if all.is_empty():
		E.liv.erase("paint")
	else:
		E.liv["paint"] = all
	_put()


## The livery's paint and palette onto the machine as it stands.
func _put() -> void:
	E.liv = Livery.normalize(E.liv)
	for k in ["paint", "palette"]:
		if E.liv.has(k):
			E.mech.livery[k] = E.liv[k]
		else:
			E.mech.livery.erase(k)
	if _build_t < 0.0:
		E._built = E.liv.duplicate(true)  # (the machine is already as the livery says: not built again)
	E.mech.repaint()
	_lit = ""
	_moved = true
	_save_t = HOLD_SAVE
	_show()


func save() -> void:
	if _build_t >= 0.0:
		_build_t = -1.0
		E._rebuild_model()
	if _save_t < 0.0:
		return
	_save_t = -1.0
	E.liv = Livery.normalize(E.liv)
	E._built = E.liv.duplicate(true)
	E.changed.emit(E.liv)


## Off the tab, or the hangar closing.
func leave() -> void:
	save()
	_hover = {}
	_drag = false
	_del = ""
	_clear_marks()
	E.let_go()


# ============================================================ what a click does

func _ray(p: Vector2) -> Dictionary:
	for mi in _marks:
		mi.visible = false  # (the highlight isn't in its own way)
	var h := TsfPaint.pick(E.mech, E._cam.project_ray_origin(p), E._cam.project_ray_normal(p))
	for mi in _marks:
		mi.visible = true
	return h


func _click(p: Vector2) -> void:
	var h := _ray(p)
	if h.is_empty():
		return
	if not h.has("tri"):
		E._say_note("PAINT GOES ON THE TSF, NOT ITS WEAPONS OR HANDS")
		return
	if int(h["role"]) == TsfPaint.NO_ROLE:
		E._say_note("THIS PIECE DOESN'T TAKE PAINT" if TsfPaint.is_own(E.mech, h["part"]) else "LIGHTS AND INTAKES DON'T TAKE PAINT")
		return
	var was := _list()
	var list := _brushed(was, h["part"], h["tri"])
	if both:
		var o := TsfPaint.across(E.mech, h["part"], h["tri"], size)
		if not o.is_empty():
			list = _brushed(list, o[0], o[1])
	if list.size() > TsfPaint.MAX:
		E._say_note("%d PAINTED AREAS AT MOST ON ONE TSF" % TsfPaint.MAX)
		return
	if list == was:
		return
	_remember()
	_write(list)


func _brushed(list: Array, part: String, tri: int) -> Array:
	return TsfPaint.lift(E.mech, list, part, tri, size) if erase else TsfPaint.lay(E.mech, list, part, tri, size, slot)


## The colour under the pointer onto the brush.
func _pick_up(p: Vector2) -> void:
	var h := _ray(p)
	if not h.has("tri") or int(h["role"]) == TsfPaint.NO_ROLE:
		return
	var list := _list()
	var i := TsfPaint.top(E.mech, list, h["part"], h["tri"])
	var s := int(list[i]["c"]) if i >= 0 else TsfPaint.own_slot(E.mech, h["part"], h["role"])
	if s >= 0:
		take(s)


func take(s: int) -> void:
	slot = s
	erase = false
	_lit = ""
	_show()


func set_size(s: String) -> void:
	size = s
	_lit = ""
	_show()


func toggle_both() -> void:
	both = not both
	_lit = ""
	_show()


func toggle_erase() -> void:
	erase = not erase
	_lit = ""
	_show()


func undo() -> void:
	if _undo.is_empty():
		return
	_step = ""
	var was: Dictionary = _undo.pop_back()
	var build := false
	for k: String in TsfPaint.BASE + ["palette", "paint"]:
		if k in TsfPaint.BASE and E.liv[k] != was[k]:
			build = true
		if was.has(k):
			E.liv[k] = was[k]
		else:
			E.liv.erase(k)
	if build:
		_build_t = 0.0
	_put()


func clear_all() -> void:
	if _list().is_empty():
		return
	_remember()
	_write([])


## A TSF in its own textures: all of it in the livery's armour, trim and accent (CLEAR ALL: its own again).
func livery_all() -> void:
	var list := TsfPaint.livery_all(E.mech, _list())
	if list == _list():
		return
	if list.size() > TsfPaint.MAX:
		E._say_note("%d PAINTED AREAS AT MOST ON ONE TSF" % TsfPaint.MAX)
		return
	_remember()
	_write(list)


## The picker's colour into the slot on the brush.
func _colour(c: Color) -> void:
	_remember("slot %d" % slot)
	var h := "#" + c.to_html(false)
	if slot < TsfPaint.BASE.size():
		E.liv[TsfPaint.BASE[slot]] = h
		_build_t = HOLD_BUILD
	else:
		var p: Array = TsfPaint.extra(E.liv).duplicate()
		p[slot - TsfPaint.BASE.size()] = h
		E.liv["palette"] = p
		if _paint_t < 0.0:
			_paint_t = REPAINT_EVERY
	_save_t = HOLD_SAVE
	_show(false)


func _wear(nm: String) -> void:
	for e: Dictionary in SavedPalettes.all():
		if String(e["name"]) == nm:
			_del = ""
			_remember()
			E.liv = SavedPalettes.put_on(E.liv, e["cols"])
			_build_t = 0.0
			_put()
			E.refresh.call_deferred()
			return


func _keep(t: String) -> void:
	var nm := Saves.clean_name(t)
	if nm == "":
		nm = SavedPalettes.free_name()
	var was := SavedPalettes.index_of(nm) >= 0
	if SavedPalettes.keep(nm, E.liv):
		_typed = ""
		E._say_note(("REPLACED:  %s" if was else "SAVED:  %s") % nm)
	else:
		E._say_note("%d PALETTES AT MOST: DELETE ONE FIRST" % SavedPalettes.MAX)
	_del = ""
	E.refresh.call_deferred()  # (not under the button being pressed)


func _delete(nm: String) -> void:
	if _del != nm:
		_del = nm
		E._say_note("PRESS X AGAIN TO DELETE:  %s" % nm)
	else:
		_del = ""
		SavedPalettes.remove(nm)
		E._say_note("DELETED:  %s" % nm)
	E.refresh.call_deferred()


# ============================================================ the mouse, the keys, the clock

## The view's mouse on this tab; false: the hangar's own handling (the wheel's zoom). A press that goes nowhere is a click: the
## left one paints, the right one picks the colour up. Dragged, either turns the TSF.
func view_input(ev: InputEvent) -> bool:
	if not active():
		return false
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if not mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_moved = true
			return false
		if mb.pressed:
			_drag = true
			_went = 0.0
		else:
			if _drag and _went < CLICK:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					_click(mb.position)
				else:
					_pick_up(mb.position)
			_drag = false
			_moved = true
		return true
	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		_at = mm.position
		_moved = true
		_went += mm.relative.length()
		if _drag and _went >= CLICK:
			E._yaw_to -= mm.relative.x * 0.008
			E._pitch_to = clampf(E._pitch_to + mm.relative.y * 0.005, -0.6, 1.3)
			E._yaw = E._yaw_to
			E._pitch = E._pitch_to
		return true
	return false


func key(ev: InputEventKey) -> bool:
	if not active() or not ev.pressed or ev.echo or ev.ctrl_pressed and ev.physical_keycode != KEY_Z:
		return false
	match ev.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			take(ev.physical_keycode - KEY_1)
		KEY_M:
			toggle_both()
		KEY_X:
			toggle_erase()
		KEY_Z:
			undo()
		_:
			return false
	return true


func tick(dt: float) -> void:
	if not active():
		return
	if _mech != E.mech:
		_mech = E.mech
		_marks.clear()  # (they went with the last one)
		_lit = ""
		_moved = true
	E.hold_still(dt)
	if _paint_t >= 0.0:
		_paint_t -= dt
		if _paint_t < 0.0:
			_put()
	if _build_t >= 0.0:
		_build_t -= dt
		if _build_t < 0.0:
			E.liv = Livery.normalize(E.liv)
			E._rebuild_model()
			return
	if _save_t >= 0.0 and not _drag:
		_save_t -= dt
		if _save_t < 0.0:
			_save_t = 0.0
			save()
	_light()


# ============================================================ what the pointer's on, lit up

func _light() -> void:
	var still: bool = E._yaw == E._yaw_to and absf(E._dist - E._dist_to) < 0.01
	if not _moved and still:
		return
	_moved = not still
	if _at == Vector2.INF or _drag or E._vpc.get_viewport().gui_get_hovered_control() != E._vpc:
		_hover = {}
	else:
		_hover = _ray(_at)
		if not _hover.has("tri") or int(_hover["role"]) == TsfPaint.NO_ROLE:
			_hover = {}
	var now := ""
	if not _hover.is_empty():
		var g := {}  # (a whole part needs no plates or faces; the BMPT of XINBA'S MOD has only whole parts)
		if size != "part":
			g = TsfPaint.seg(E.mech, _hover["part"])
			TsfPaint._split(g)
		now = "%s|%d|%s" % [_hover["part"], _hover["role"] if size == "part" else g[size][_hover["tri"]], size]
	if now == _lit:
		return
	_lit = now
	_clear_marks()
	if now == "":
		E._summary.text = status()
		return
	if _fill == null:
		_fill = StandardMaterial3D.new()
		_fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fill.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_line = StandardMaterial3D.new()
		_line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_line.albedo_color = LoadoutEditor.AMBER
	_fill.albedo_color = Color(TsfPaint.slot_col(E.liv, slot), 0.0 if erase else 0.6)
	_mark(_hover["part"], _hover["tri"])
	if both:
		var o := TsfPaint.across(E.mech, _hover["part"], _hover["tri"], size)
		if not o.is_empty():
			_mark(o[0], o[1])
	E._summary.text = status()


func _mark(part: String, tri: int) -> void:
	var at: Array = E.mech.style_state["v3_dest"][part]
	var mi := MeshInstance3D.new()
	mi.mesh = TsfPaint.shell(E.mech, part, tri, size)
	mi.transform = at[1]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, _fill if (mi.mesh as ArrayMesh).surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES else _line)
	(at[0] as Node3D).add_child(mi)
	_marks.append(mi)


func _clear_marks() -> void:
	for mi in _marks:
		if is_instance_valid(mi):
			mi.get_parent().remove_child(mi)  # (gone from the next ray at once)
			mi.queue_free()
	_marks.clear()


# ============================================================ the columns

func build_tab(left: VBoxContainer, right: VBoxContainer) -> void:
	_swatches.clear()
	_picker = null
	_tools = null
	_slot_label = null
	if not TsfPaint.supports(E.mech):
		right.add_child(E._head("ADVANCED", "詳細塗装"))
		right.add_child(E._small("This TSF can't be painted by part."))
		return
	var w := LoadoutEditor.COL_W
	left.add_child(E._head("PALETTE", "配色"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for i in TsfPaint.SLOTS:
		var b := E._swatch(TsfPaint.slot_col(E.liv, i), false, take.bind(i))
		b.name = "Slot_%d" % i
		b.tooltip_text = SLOT_NAMES[i]
		b.custom_minimum_size = Vector2((w - 28.0) / 8.0, 30)
		row.add_child(b)
		_swatches.append(b)
	left.add_child(row)
	_slot_label = E._label("", 12, LoadoutEditor.TEXT)
	left.add_child(_slot_label)
	_picker = ColorPicker.new()
	_picker.name = "Picker"
	_picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	_picker.edit_alpha = false
	_picker.can_add_swatches = false
	_picker.presets_visible = false
	_picker.color_modes_visible = false
	_picker.sampler_visible = false
	_picker.sliders_visible = false
	_picker.hex_visible = true
	_picker.add_theme_constant_override("margin", 0)
	_picker.add_theme_constant_override("sv_width", int(w) - 40)
	_picker.add_theme_constant_override("sv_height", 170)
	_picker.add_theme_constant_override("h_width", 24)
	_picker.color_changed.connect(_colour)
	left.add_child(_picker)
	_fonts(_picker)
	left.add_child(E._head("MY PALETTES", "自作配色"))
	var mine := SavedPalettes.all()
	if not mine.is_empty():
		var sc := E.dec._scroll(minf(mine.size() * 30.0 - 4.0, 146.0))
		for e: Dictionary in mine:
			(sc[1] as VBoxContainer).add_child(_palette_row(String(e["name"]), e["cols"]))
		left.add_child(sc[0])
	left.add_child(E._name_row("PaletteName", Lang.t("name this palette"), _typed, SavedPalettes.index_of, func(t: String): _typed = t, _keep))

	right.add_child(E._head("BRUSH", "筆"))
	_tools = VBoxContainer.new()
	_tools.add_theme_constant_override("separation", 8)
	right.add_child(_tools)
	right.add_child(E._small("Click the TSF to paint what's lit up. Right click picks up the colour under the pointer."))
	right.add_child(E._small("Change a colour on the left and everything painted with it changes too. Each TSF keeps its own paint."))
	_show()


## The picker's own number box in the hangar's letters.
func _fonts(n: Node) -> void:
	if n is Label or n is LineEdit or n is Button:
		(n as Control).add_theme_font_override("font", Game.font)
		(n as Control).add_theme_font_size_override("font_size", 12)
	for c in n.get_children(true):
		_fonts(c)


func _palette_row(nm: String, cols: Array) -> Control:
	var w := LoadoutEditor.COL_W - 14.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var b := E._chip("", cols == SavedPalettes.of(E.liv), _wear.bind(nm))
	b.name = "Wear"
	b.tooltip_text = nm
	b.custom_minimum_size = Vector2(w - 26.0, 26)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -6
	h.add_theme_constant_override("separation", 2)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := E._label(nm, 12, LoadoutEditor.TEXT)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (the player's own words)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)
	for c: String in cols:
		var r := ColorRect.new()
		r.color = Color.html(c)
		r.custom_minimum_size = Vector2(12, 14)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(r)
	b.add_child(h)
	row.add_child(b)
	var x := E._chip("X", _del == nm, _delete.bind(nm))
	x.name = "Delete"
	x.tooltip_text = "Delete this palette"
	x.custom_minimum_size = Vector2(24, 26)
	row.add_child(x)
	return row


## The tab as things stand: the colours, the brush, the counts. picker false: it's the picker that changed it.
func _show(picker := true) -> void:
	E._summary.text = status()
	if _tools == null or not is_instance_valid(_tools):
		return
	for i in _swatches.size():
		for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var s := _swatches[i].get_theme_stylebox(st) as StyleBoxFlat
			s.bg_color = TsfPaint.slot_col(E.liv, i)
			var on := i == slot and not erase
			s.border_color = LoadoutEditor.AMBER if on else (Color(0, 0, 0, 0.6) if st == "normal" else LoadoutEditor.CYAN)
			s.set_border_width_all(3 if on else (1 if st == "normal" else 2))
	_slot_label.text = SLOT_NAMES[slot]
	if picker:
		_picker.set_block_signals(true)
		_picker.color = TsfPaint.slot_col(E.liv, slot)
		_picker.set_block_signals(false)
	for c in _tools.get_children():
		_tools.remove_child(c)
		c.queue_free()
	var w := LoadoutEditor.COL_W
	var sizes := HBoxContainer.new()
	sizes.add_theme_constant_override("separation", 4)
	for k: String in TsfPaint.SIZES:
		var b := E._chip(SIZE_NAMES[k], size == k, set_size.bind(k))
		b.name = "Size_" + k
		b.translation_context = SIZE_CTX
		b.custom_minimum_size = Vector2((w - 8.0) / 3.0, 28)
		sizes.add_child(b)
	_tools.add_child(sizes)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	var n := _list().size()
	for it: Array in [["BOTH SIDES  [M]", both, toggle_both, true, "Both"], ["ERASER  [X]", erase, toggle_erase, true, "Eraser"],
			["UNDO  [Z]", false, undo, not _undo.is_empty(), "Undo"], ["CLEAR ALL", false, clear_all, n > 0, "Clear"]]:
		var b := E._chip(it[0], it[1], it[2])
		b.name = it[4]
		b.custom_minimum_size = Vector2(w * 0.5 - 2.0, 28)
		b.disabled = not it[3]
		b.modulate.a = 1.0 if it[3] else 0.4
		g.add_child(b)
	_tools.add_child(g)
	if TsfPaint.has_own(E.mech):
		var b := E._chip("PAINT IT ALL IN MY LIVERY", false, livery_all)
		b.name = "LiveryAll"
		b.custom_minimum_size = Vector2(w, 28)
		_tools.add_child(b)
		_tools.add_child(E._small("This TSF has its own textures. Paint covers them, CLEAR ALL brings them back."))
	_tools.add_child(E._label("PAINTED AREAS  %d / %d" % [n, TsfPaint.MAX], 12, LoadoutEditor.DIM))


## The line at the foot of the screen: what's under the pointer, or what to do.
func status() -> String:
	if not active():
		return ""
	if _hover.is_empty():
		return "Pick a colour, then click a part of the TSF"
	return "%s      %s      %s" % [TsfPaint.part_name(_hover["part"]), Lang.t(SIZE_NAMES[size], SIZE_CTX), "ERASER" if erase else SLOT_NAMES[slot]]


func hint() -> String:
	return "CLICK  paint      RIGHT CLICK  pick up a colour      DRAG  turn the TSF      WHEEL  zoom      1 - 8  colour      Q / E  tabs      ESC  done"
