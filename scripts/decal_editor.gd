class_name DecalEditor
extends RefCounted
## THE HANGAR'S DECALS TAB (0.7.6; LoadoutEditor makes one and hands it the tab's columns, the view's mouse and the keys): decals
## placed anywhere on the machine's armour (TsfDecals has the rules and the drawing). Pick one on the right, point at the TSF,
## click. The one selected (a click on it, or its row on the left) takes WASD to move, Q / E to turn, the wheel to size, SHIFT
## for small steps; a drag slides it over the armour. DUPLICATE, MIRROR, DELETE, UNDO. The player's own images come from the
## decals folder, looked at again every couple of seconds (DecalImages).
##
## The machine holds still on this tab: its idle is let settle, then its _process stops, and the guns, swords, shield and pylons
## are out of the way (LoadoutEditor.hold_still) till the tab is left. Nothing is rebuilt but the decals' own meshes. Saved HOLD_SAVE after the last change, and on leaving the tab.
## On this tab Q and E turn the decal; they change tabs on the others as they did.
## MY DECAL SETS (SavedDecals, 2026-12-19): this machine's decals named and kept, put back over any paint (UNDO takes it back).

const SavedDecals := preload("res://scripts/saved_decals.gd")
const HOLD_SAVE := 0.6
const MOVE := Vector2(1.0, 0.15)  # m/s: WASD, with SHIFT
const TURN := Vector2(90.0, 15.0)  # deg/s
const GROW := Vector2(1.08, 1.015)  # a wheel step
const UNDO_MAX := 60
const KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E]

var E: LoadoutEditor
var list: Array = []  # the marks being edited (TsfDecals)
var sel := -1
var brush := ""  # the decal in hand, not placed yet
var _size := 0.8  # ... its size and turn
var _turn := 0.0
var _ghost := {}  # ... where it would go
var _undo: Array = []  # [the marks, were they the livery's own (else the standard markings)]
var _step := ""  # what the last undo step was made for: a held key makes one step, not sixty
var _step_t := 0.0
var _held := {}  # keys down
var _shift := false
var _drag := ""  # "" | "view" | "decal"
var _went := 0.0  # px the mouse has gone since the press
var _at := Vector2.INF  # the pointer on the view, when it has moved
var _save_t := -1.0
var _mech: MechModel
var _files: Array = []  # names in the folder
var _seen := ""  # ... with their times, to notice a change
var _todo: Array = []  # ... still to read
var _images: Array = []  # what was read: DecalImages.read_file
var _look_t := 0.0
var _thumbs := {}
var _typed := ""  # MY DECAL SETS: the name being typed
var _del := ""  # ... the set an X was pressed on once (again: deleted)


func _init(e: LoadoutEditor) -> void:
	E = e


func active() -> bool:
	return E.tab == "decals" and E.mech != null and TsfDecals.supports(E.mech)


# ============================================================ the marks in and out

## The machine's marks taken up (the tab opened, or the machine or livery changed under it).
func _take() -> void:
	if _mech != E.mech:
		_mech = E.mech
		_undo.clear()
		sel = -1
	list = TsfDecals.marks_of(E.mech).duplicate(true)
	sel = clampi(sel, -1, list.size() - 1)


func _own() -> bool:
	return E.liv.get("marks") is Dictionary and (E.liv["marks"] as Dictionary).has(E.mech.style_id())


func _remember(what: String) -> void:
	if what != "" and what == _step and E._t - _step_t < 0.7:
		_step_t = E._t
		return
	_step = what
	_step_t = E._t
	_undo.append([list.duplicate(true), _own()])
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()


## The list onto the livery and the machine. own false: back to the standard markings.
func _write(own := true) -> void:
	var mk: Dictionary = (E.liv.get("marks", {}) as Dictionary).duplicate(true)
	if own:
		mk[E.mech.style_id()] = list.duplicate(true)
	else:
		mk.erase(E.mech.style_id())
	if mk.is_empty():
		E.liv.erase("marks")
		E.mech.livery.erase("marks")
	else:
		E.liv["marks"] = mk
		E.mech.livery["marks"] = mk.duplicate(true)
	E._built = E.liv.duplicate(true)  # (the machine is already as the livery says: not built again)
	_show()
	_save_t = HOLD_SAVE


func _show() -> void:
	TsfDecals.build(E.mech, _ghost)
	E._summary.text = status()


## Saved now, if there's anything to (the owner's `changed`: the pilot's save, the wing told).
func save() -> void:
	if _save_t < 0.0:
		return
	_save_t = -1.0
	for h: String in TsfDecals.images_in(E.liv):
		DecalImages.keep(h)
	E.liv = Livery.normalize(E.liv)
	E._built = E.liv.duplicate(true)
	E.changed.emit(E.liv)


## Off the tab, or the hangar closing.
func leave() -> void:
	save()
	brush = ""
	_ghost = {}
	sel = -1
	_held.clear()
	_drag = ""
	E.let_go()
	if E.mech != null and is_instance_valid(E.mech):
		TsfDecals.build(E.mech)


func _say(t: String) -> void:
	E._note = t
	E._note_t = 3.0
	E._note_label.text = t


# ============================================================ what the buttons do

func _images_on(with := "") -> int:
	var own := {}
	for e in list:
		if String(e["d"]).begins_with("c:"):
			own[e["d"]] = true
	if with.begins_with("c:"):
		own[with] = true
	return own.size()


func _room(d: String) -> bool:
	if list.size() >= TsfDecals.MAX:
		_say("%d DECALS AT MOST ON ONE TSF" % TsfDecals.MAX)
		return false
	if _images_on(d) > TsfDecals.MAX_CUSTOM:
		_say("%d DIFFERENT IMAGES OF YOUR OWN AT MOST ON ONE TSF" % TsfDecals.MAX_CUSTOM)
		return false
	return true


func take_brush(d: String) -> void:
	_ghost = {}
	if brush == d:
		brush = ""
	elif _room(d):
		brush = d
		sel = -1
		_turn = 0.0
	_show()
	E.refresh()


func select(i: int) -> void:
	sel = i
	brush = ""
	_ghost = {}
	_show()
	E.refresh()


func duplicate_sel() -> void:
	if sel < 0 or not _room(list[sel]["d"]):
		return
	# (beside it: the first way along the armour there's room)
	var e: Dictionary = list[sel]
	var ax := TsfDecals.axes(TsfDecals.vec(e["n"]), float(e["r"]))
	for way: Vector3 in [ax[0], -(ax[0] as Vector3), -(ax[1] as Vector3), ax[1]]:
		var c := _slid(e, way * float(e["s"]) * 0.6)
		if not c.is_empty():
			_remember("")
			list.append(c)
			sel = list.size() - 1
			_write()
			E.refresh()
			return
	_say("NO ROOM BESIDE IT ON THIS PART")


func mirror_sel() -> void:
	if sel < 0 or not _room(list[sel]["d"]):
		return
	var c := TsfDecals.mirrored(E.mech, list[sel])
	if c.is_empty():
		_say("THE OTHER SIDE HAS NO ARMOUR THERE")
		return
	for e in list:
		if e["p"] == c["p"] and e["d"] == c["d"] and TsfDecals.vec(e["at"]).distance_to(TsfDecals.vec(c["at"])) < 0.08:
			_say("IT'S ALREADY ON THE OTHER SIDE" if e != list[sel] else "IT'S IN THE MIDDLE: BOTH SIDES ARE THE SAME")
			return
	_remember("")
	list.append(c)
	sel = list.size() - 1
	_write()
	E.refresh()


func delete_sel() -> void:
	if sel < 0:
		return
	_remember("")
	list.remove_at(sel)
	sel = -1
	_write()
	E.refresh()


func undo() -> void:
	if _undo.is_empty():
		return
	var u: Array = _undo.pop_back()
	_step = ""
	list = u[0]
	sel = -1
	_write(u[1])
	E.refresh()


## MY DECAL SETS (SavedDecals): this machine's decals put back as they were kept, in place of the ones on it (UNDO takes it back).
func wear_set(nm: String) -> void:
	for e: Dictionary in SavedDecals.of_style(E.mech.style_id()):
		if String(e["name"]) == nm:
			_del = ""
			_remember("")
			list = SavedDecals.marks(e)
			sel = -1
			_write()
			_say("DECALS:  %s" % nm)
			E.refresh.call_deferred()  # (not under the button being pressed)
			return


func keep_set(t: String) -> void:
	if list.is_empty():
		_say("NO DECALS ON THIS TSF TO SAVE")
		return
	var nm := SavedDecals.Saves.clean_name(t)
	if nm == "":
		nm = SavedDecals.free_name()
	var was := SavedDecals.index_of(nm) >= 0
	if SavedDecals.keep(nm, E.mech.style_id(), list):
		_typed = ""
		_say(("REPLACED:  %s" if was else "SAVED:  %s") % nm)
	else:
		_say("%d DECAL SETS AT MOST: DELETE ONE FIRST" % SavedDecals.MAX)
	_del = ""
	E.refresh.call_deferred()


func delete_set(nm: String) -> void:
	if _del != nm:
		_del = nm
		_say("PRESS X AGAIN TO DELETE:  %s" % nm)
	else:
		_del = ""
		SavedDecals.remove(nm)
		_say("DELETED:  %s" % nm)
	E.refresh.call_deferred()


func standard() -> void:
	if not _own():
		return
	_remember("")
	sel = -1
	_write(false)
	list = TsfDecals.marks_of(E.mech).duplicate(true)
	E.refresh()


# ============================================================ where the pointer is

func _ray(p: Vector2) -> Array:
	return [E._cam.project_ray_origin(p), E._cam.project_ray_normal(p)]


## The way a decal of this size should face here: the armour's facing over its whole spread, not the one face's in its middle
## (a bevel or a bolt under the pointer doesn't throw it over).
func _facing(part: String, at: Vector3, n: Vector3, s: float) -> Vector3:
	var ax := TsfDecals.axes(n, 0.0)
	var sum := n
	for k in 8:
		var a := k * TAU / 8.0
		var o: Vector3 = ((ax[0] as Vector3) * cos(a) + (ax[1] as Vector3) * sin(a)) * s * 0.32
		var h := TsfDecals.hit(E.mech, part, at + o + n * 0.5, -n)
		if not h.is_empty() and (h["n"] as Vector3).dot(n) > 0.3 and (h["at"] as Vector3).distance_to(at) < s:
			sum += h["n"]
	return sum.normalized()


## A mark under the pointer, {} where none can go (said why when `tell`). Its top goes the way of `top` (world: straight up for a
## new one, whichever way the part hangs; its own for one being moved), then turned by `turn`.
func _mark_at(p: Vector2, d: String, top: Vector3, turn: float, s: float, tell := false) -> Dictionary:
	var ray := _ray(p)
	var h := TsfDecals.pick(E.mech, ray[0], ray[1])
	if h.is_empty():
		return {}
	if not h.has("at"):
		if tell:
			_say("NO DECALS ON THE HEAD" if h["part"] == "head" else "DECALS GO ON THE ARMOUR, NOT THE WEAPONS OR HANDS")
		return {}
	var n := _facing(h["part"], h["at"], h["n"], s)
	var inv := _xf(h["part"]).basis.inverse()
	var t := (inv * top).normalized()
	if absf(t.dot(n)) > 0.93:  # (armour facing straight up or down: the screen's up)
		t = (inv * E._cam.global_basis.y).normalized()
	return TsfDecals.clean_mark({"d": d, "p": h["part"], "at": TsfDecals.arr(h["at"]), "n": TsfDecals.arr(n, 0.0001), "r": fposmod(TsfDecals.turn_for(n, t - n * t.dot(n)) + turn, 360.0), "s": s})


## The way a mark's top points, in the world.
func _top(e: Dictionary) -> Vector3:
	return (_xf(e["p"]).basis * (TsfDecals.axes(TsfDecals.vec(e["n"]), float(e["r"]))[1] as Vector3)).normalized()


func _xf(part: String) -> Transform3D:
	var at: Array = E.mech.style_state["v3_dest"][part]
	return (at[0] as Node3D).global_transform * (at[1] as Transform3D)


## The decal under the pointer: its place in the list, -1 none. The last placed is on top.
func _under(p: Vector2) -> int:
	var ray := _ray(p)
	var h := TsfDecals.pick(E.mech, ray[0], ray[1])
	if not h.has("at"):
		return -1
	var w := _xf(h["part"]) * (h["at"] as Vector3)
	for i in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[i]
		if e["p"] != h["part"] and not (e["p"] in TsfDecals.BODY and h["part"] in TsfDecals.BODY):
			continue
		if not (E.mech.style_state["v3_dest"] as Dictionary).has(e["p"]):
			continue
		var q := _xf(e["p"]).affine_inverse() * w - TsfDecals.vec(e["at"])
		var ax := TsfDecals.axes(TsfDecals.vec(e["n"]), float(e["r"]))
		var half := _half(e)
		if absf(q.dot(ax[0])) <= half.x and absf(q.dot(ax[1])) <= half.y and absf(q.dot(ax[2])) < float(e["s"]):
			return i
	return -1


func _half(e: Dictionary) -> Vector2:
	var s := float(e["s"]) * 0.5
	var img := TsfDecals.picture(String(e["d"]), Color.WHITE, 0)
	var a := float(img.get_width()) / img.get_height() if img != null else 1.0
	return Vector2(s, s / a) if a >= 1.0 else Vector2(s * a, s)


## The mark moved by `by` (its part's frame) along the armour, its top still pointing the same way; {} off the part's edge.
func _slid(e: Dictionary, by: Vector3) -> Dictionary:
	var n := TsfDecals.vec(e["n"])
	var h := TsfDecals.hit(E.mech, String(e["p"]), TsfDecals.vec(e["at"]) + by + n * 0.6, -n)
	if h.is_empty() or (h["at"] as Vector3).distance_to(TsfDecals.vec(e["at"]) + by) > 0.35:
		return {}
	var top: Vector3 = TsfDecals.axes(n, float(e["r"]))[1]
	var n2 := _facing(String(e["p"]), h["at"], h["n"], float(e["s"]))
	return TsfDecals.clean_mark({"d": e["d"], "p": e["p"], "at": TsfDecals.arr(h["at"]), "n": TsfDecals.arr(n2, 0.0001),
		"r": TsfDecals.turn_for(n2, top - n2 * top.dot(n2)), "s": e["s"]})


## The screen's way (x right, y up) along the armour under a mark, in its part's frame.
func _along(e: Dictionary, v: Vector2) -> Vector3:
	var b := _xf(e["p"]).basis.inverse() * E._cam.global_basis
	var n := TsfDecals.vec(e["n"])
	var out := Vector3.ZERO
	for k in 2:
		var d: Vector3 = b.x if k == 0 else b.y
		d -= n * d.dot(n)
		if d.length() < 0.3:  # (armour seen edge on that way: straight ahead instead)
			d = -b.z - n * (-b.z).dot(n)
		out += d.normalized() * v[k]
	return out


# ============================================================ the mouse and the keys

## The view's mouse on this tab; false: the hangar's own handling (the wheel's zoom).
func view_input(ev: InputEvent) -> bool:
	if not active():
		return false
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		_shift = mb.shift_pressed
		_at = mb.position
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.ctrl_pressed or (brush == "" and sel < 0):
					return false
				if mb.pressed:
					_resize(mb.button_index == MOUSE_BUTTON_WHEEL_UP)
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_went = 0.0
					if brush != "":
						_place(mb.position)
						return true
					var i := _under(mb.position)
					_drag = "decal" if i >= 0 else "view"
					if i >= 0 and i != sel:
						select(i)
				else:
					if _drag == "view" and _went < 4.0 and sel >= 0:
						select(-1)
					_drag = ""
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_went = 0.0
					_drag = "view"
				else:
					if _drag == "view" and _went < 4.0 and (brush != "" or sel >= 0):
						select(-1)
					_drag = ""
		return true
	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		_at = mm.position
		_went += mm.relative.length()
		if _drag == "view":
			E._yaw_to -= mm.relative.x * 0.008
			E._pitch_to = clampf(E._pitch_to + mm.relative.y * 0.005, -0.6, 1.3)  # (further under and over than the other tabs: a foot's top, a skirt's underside)
			E._yaw = E._yaw_to
			E._pitch = E._pitch_to
		return true
	return false


func _place(p: Vector2) -> void:
	var c := _mark_at(p, brush, Vector3.UP, _turn, _size, true)
	if c.is_empty() or not _room(brush):
		return
	_remember("")
	list.append(c)
	brush = ""
	_ghost = {}
	sel = list.size() - 1
	_write()
	E.refresh()


func _resize(up: bool) -> void:
	var k := GROW.y if _shift else GROW.x
	k = k if up else 1.0 / k
	if brush != "":
		_size = clampf(_size * k, TsfDecals.SIZE.x, TsfDecals.SIZE.y)
		if not _ghost.is_empty():
			_ghost["s"] = _size
		_show()
	elif sel >= 0:
		_remember("size")
		list[sel].erase("q")
		list[sel]["s"] = snappedf(clampf(float(list[sel]["s"]) * k, TsfDecals.SIZE.x, TsfDecals.SIZE.y), 0.001)
		_write()


## A key on this tab; true: taken.
func key(ev: InputEventKey) -> bool:
	if not active():
		return false
	var k := ev.physical_keycode
	_shift = ev.shift_pressed
	if k in KEYS:
		if ev.pressed and not ev.ctrl_pressed:
			_held[k] = true
		else:
			_held.erase(k)
		return not ev.ctrl_pressed
	if not ev.pressed or ev.echo:
		return false
	match k:
		KEY_DELETE, KEY_BACKSPACE:
			delete_sel()
		KEY_C:
			duplicate_sel()
		KEY_M:
			mirror_sel()
		KEY_Z:
			undo()
		KEY_ESCAPE:
			if brush == "" and sel < 0:
				return false  # (nothing in hand: the hangar's DONE)
			select(-1)
		_:
			return false
	return true


func tick(dt: float) -> void:
	if not active():
		return
	if _mech != E.mech:
		_take()
	E.hold_still(dt)
	_look(dt)
	var turn := (1.0 if _held.has(KEY_Q) else 0.0) - (1.0 if _held.has(KEY_E) else 0.0)
	var go := Vector2((1.0 if _held.has(KEY_D) else 0.0) - (1.0 if _held.has(KEY_A) else 0.0), (1.0 if _held.has(KEY_W) else 0.0) - (1.0 if _held.has(KEY_S) else 0.0))
	if brush != "":
		if turn != 0.0:
			_turn = fposmod(_turn + turn * (TURN.y if _shift else TURN.x) * dt, 360.0)
		if _drag == "" and (_at != Vector2.INF or turn != 0.0):
			var p := _at if _at != Vector2.INF else E._vpc.get_local_mouse_position()
			_ghost = _mark_at(p, brush, Vector3.UP, _turn, _size)
			_show()
	elif sel >= 0:
		if turn != 0.0:
			_remember("turn")
			list[sel].erase("q")
			list[sel]["r"] = fposmod(float(list[sel]["r"]) + turn * (TURN.y if _shift else TURN.x) * dt, 360.0)
			_write()
		if go != Vector2.ZERO:
			_move(_along(list[sel], go.normalized()) * (MOVE.y if _shift else MOVE.x) * dt)
		if _drag == "decal" and _at != Vector2.INF and _went > 3.0:
			var e: Dictionary = list[sel]
			var c := _mark_at(_at, e["d"], _top(e), 0.0, float(e["s"]))
			if not c.is_empty():
				_remember("drag")
				list[sel] = c
				_write()
	_at = Vector2.INF
	if _save_t >= 0.0 and _held.is_empty() and _drag == "":
		_save_t -= dt
		if _save_t < 0.0:
			_save_t = 0.0
			save()


func _move(by: Vector3) -> void:
	var e: Dictionary = list[sel]
	var c := _slid(e, by)
	if c.is_empty():
		# (over the part's edge: onto whatever armour is there on the screen, if it's right beside it)
		var w := _xf(e["p"]) * (TsfDecals.vec(e["at"]) + by * 3.0)
		if E._cam.is_position_behind(w):
			return
		c = _mark_at(E._cam.unproject_position(w), e["d"], _top(e), 0.0, float(e["s"]))
		if c.is_empty() or (_xf(c["p"]) * TsfDecals.vec(c["at"])).distance_to(w) > 0.5:
			return
	_remember("move")
	list[sel] = c
	_write()


# ============================================================ the player's own images

## The folder looked at again now and then; its images read one a frame.
func _look(dt: float) -> void:
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 2.0
		var f := DecalImages.files()
		var s := ""
		for n: String in f:
			s += "%s %d;" % [n, FileAccess.get_modified_time(DecalImages.folder().path_join(n))]
		if s != _seen:
			_seen = s
			_files = f
			_todo = f.slice(0, DecalImages.FILES_MAX)
			_images = []
			if _todo.is_empty():
				E.refresh()
	elif not _todo.is_empty():
		_images.append(DecalImages.read_file(_todo.pop_front()))
		if _todo.is_empty():
			E.refresh()


# ============================================================ the columns

func _thumb(d: String) -> Texture2D:
	var k := TsfDecals._key(d, Livery.col(E.liv, "accent"), E.number)
	if not _thumbs.has(k):
		var img := TsfDecals.picture(d, Livery.col(E.liv, "accent"), E.number)
		_thumbs[k] = ImageTexture.create_from_image(img) if img != null else null
	return _thumbs[k]


func _pic(d: String, px: float, on: bool, tip: String, cb: Callable) -> Button:
	var b := E._chip("", on, cb)
	b.custom_minimum_size = Vector2(px, px)
	b.tooltip_text = tip
	var t := TextureRect.new()
	t.texture = _thumb(d)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if t.texture == null or t.texture.get_width() <= 48 else CanvasItem.TEXTURE_FILTER_LINEAR
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_left = 4
	t.offset_top = 4
	t.offset_right = -4
	t.offset_bottom = -4
	b.add_child(t)
	return b


func _scroll(h: float) -> Array:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(LoadoutEditor.COL_W, h)
	E._style_bar(sc.get_v_scroll_bar())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	return [sc, box]


func build_tab(left: VBoxContainer, right: VBoxContainer) -> void:
	if not TsfDecals.supports(E.mech):
		right.add_child(E._head("DECALS", "標識"))
		right.add_child(E._small("This TSF can't take placed decals."))
		return
	_take()
	var w := LoadoutEditor.COL_W
	left.add_child(E._head("ON YOUR TSF  %d / %d" % [list.size(), TsfDecals.MAX], "標識"))
	var rows := _scroll(minf(maxf(list.size() * 29.0, 29.0), 290.0))
	for i in list.size():
		var e: Dictionary = list[i]
		var b := E._chip("", i == sel, select.bind(i if i != sel else -1))
		b.name = "Mark_%d" % i
		b.custom_minimum_size = Vector2(w - 14.0, 26)
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 6
		h.offset_right = -8
		h.add_theme_constant_override("separation", 8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := TextureRect.new()
		t.texture = _thumb(e["d"])
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(22, 22)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(t)
		var l := E._label(TsfDecals.decal_name(e["d"]), 12, LoadoutEditor.AMBER if i == sel else LoadoutEditor.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		h.add_child(l)
		h.add_child(E._label(String(TsfDecals.PART_NAMES[e["p"]]), 10, Color(LoadoutEditor.DIM, 0.7)))
		b.add_child(h)
		(rows[1] as VBoxContainer).add_child(b)
	if list.is_empty():
		(rows[1] as VBoxContainer).add_child(E._small("No decals. Pick one on the right, then click on the TSF."))
	left.add_child(rows[0])
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for it: Array in [["DUPLICATE  [C]", duplicate_sel, sel >= 0, "Duplicate"], ["MIRROR  [M]", mirror_sel, sel >= 0, "Mirror"], ["DELETE  [DEL]", delete_sel, sel >= 0, "Delete"], ["UNDO  [Z]", undo, not _undo.is_empty(), "Undo"]]:
		var b := E._chip(it[0], false, it[1])
		b.name = it[3]
		b.custom_minimum_size = Vector2(w * 0.5 - 2.0, 26)
		b.disabled = not it[2]
		b.modulate.a = 1.0 if it[2] else 0.4
		g.add_child(b)
	left.add_child(g)
	var st := E._chip("STANDARD MARKINGS", not _own(), standard)
	st.name = "Standard"
	st.tooltip_text = "Back to this TSF's own places for your paint preset's decals."
	st.custom_minimum_size = Vector2(w, 26)
	left.add_child(st)
	left.add_child(E._small("Each TSF keeps its own decals. A lost arm, leg or jump unit takes its decals with it. Weapons are hidden on this tab."))
	left.add_child(E._head("MY DECAL SETS", "自作標識"))
	var sets := SavedDecals.of_style(E.mech.style_id())
	if not sets.is_empty():
		var sc := _scroll(minf(sets.size() * 30.0 - 4.0, 146.0))
		for e: Dictionary in sets:
			(sc[1] as VBoxContainer).add_child(_set_row(String(e["name"]), SavedDecals.marks(e)))
		left.add_child(sc[0])
	left.add_child(E._name_row("DecalSetName", Lang.t("name this decal set"), _typed, SavedDecals.index_of, func(t: String): _typed = t, keep_set))
	var others := SavedDecals.all().size() - sets.size()
	left.add_child(E._small("A set goes back on the TSF it was made on, over any paint." + ((" %d more on your other TSFs." % others) if others > 0 else "")))

	right.add_child(E._head("DECALS", "標識"))
	var dg := GridContainer.new()
	dg.columns = 7
	dg.add_theme_constant_override("h_separation", 4)
	dg.add_theme_constant_override("v_separation", 4)
	for d: String in TsfDecals.builtin():
		var b := _pic(d, 39.0, brush == d, TsfDecals.decal_name(d), take_brush.bind(d))
		b.name = "Pick_" + d
		dg.add_child(b)
	right.add_child(dg)
	right.add_child(E._head("YOUR IMAGES", "自作"))
	var good := _images.filter(func(e): return e.has("hash"))
	var bad := _images.filter(func(e): return not e.has("hash"))
	if good.is_empty() and bad.is_empty():
		right.add_child(E._small("Put PNG or JPG images in the decals folder and they show up here. They're shrunk to %d pixels; see-through parts stay see-through." % DecalImages.MAX_PX))
	else:
		var sc := _scroll(minf(ceilf(good.size() / 7.0) * 43.0 + bad.size() * 30.0, 150.0))
		var ig := GridContainer.new()
		ig.columns = 7
		ig.add_theme_constant_override("h_separation", 3)
		ig.add_theme_constant_override("v_separation", 4)
		for e: Dictionary in good:
			var d := "c:" + String(e["hash"])
			var b := _pic(d, 38.0, brush == d, String(e["file"]), take_brush.bind(d))
			b.name = "Own_" + String(e["hash"]).left(8)
			ig.add_child(b)
		(sc[1] as VBoxContainer).add_child(ig)
		for e: Dictionary in bad:
			var l := E._label("%s: %s" % [String(e["file"]).left(40), e["why"]], 11, Color(1, 0.45, 0.35, 0.9))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(w - 14.0, 0)
			(sc[1] as VBoxContainer).add_child(l)
		right.add_child(sc[0])
		if _files.size() > DecalImages.FILES_MAX:
			right.add_child(E._small("Only the first %d images are listed." % DecalImages.FILES_MAX))
	var of := E._chip("OPEN DECALS FOLDER", false, func(): OS.shell_open(DecalImages.folder()))
	of.name = "OpenFolder"
	of.custom_minimum_size = Vector2(w, 26)
	right.add_child(of)
	right.add_child(E._small("Other players see your images in private and LAN games; in public games only if they choose to."))


func _set_row(nm: String, marks: Array) -> Control:
	var w := LoadoutEditor.COL_W - 14.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var b := E._chip("", marks == list, wear_set.bind(nm))
	b.name = "WearSet"
	b.tooltip_text = nm
	b.custom_minimum_size = Vector2(w - 26.0, 26)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -6
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := E._label(nm, 12, LoadoutEditor.TEXT)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (the player's own words)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)
	for e: Dictionary in marks.slice(0, 4):
		var t := TextureRect.new()
		t.texture = _thumb(e["d"])
		t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(16, 16)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(t)
	h.add_child(E._label("%d" % marks.size(), 10, Color(LoadoutEditor.DIM, 0.7)))
	b.add_child(h)
	row.add_child(b)
	var x := E._chip("X", _del == nm, delete_set.bind(nm))
	x.name = "DeleteSet"
	x.tooltip_text = "Delete this decal set"
	x.custom_minimum_size = Vector2(24, 26)
	row.add_child(x)
	return row


## The line at the foot of the screen: what's in hand.
func status() -> String:
	var e: Dictionary = list[sel] if sel >= 0 and sel < list.size() else _ghost
	if e.is_empty():
		return "Point at the TSF and click to place it" if brush != "" else "Pick a decal on the right, or click one on the TSF"
	return "%s      %s      %.2f m      %d deg" % [TsfDecals.decal_name(e["d"]), TsfDecals.PART_NAMES[e["p"]], float(e["s"]), roundi(float(e["r"]))]


func hint() -> String:
	if brush != "":
		return "CLICK  place      WHEEL  size      Q / E  turn      RIGHT DRAG  turn the TSF      CTRL + WHEEL  zoom      ESC  put it back"
	if sel >= 0:
		return "WASD or DRAG  move      Q / E  turn      WHEEL  size      SHIFT  small steps      CTRL + WHEEL  zoom      ESC  let go"
	return "DRAG  turn the TSF      WHEEL  zoom      F / B  front / back      ESC  done"


## The selected decal's outline on the machine.
func draw(c: Control) -> void:
	if not active() or sel < 0 or sel >= list.size():
		return
	var e: Dictionary = list[sel]
	if not (E.mech.style_state["v3_dest"] as Dictionary).has(e["p"]):
		return
	var xf := _xf(e["p"])
	var ax := TsfDecals.axes(TsfDecals.vec(e["n"]), float(e["r"]))
	var h := _half(e) + Vector2(0.03, 0.03)
	var pts := PackedVector2Array()
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		var w := xf * (TsfDecals.vec(e["at"]) + (ax[0] as Vector3) * q.x * h.x + (ax[1] as Vector3) * q.y * h.y + (ax[2] as Vector3) * 0.05)
		if E._cam.is_position_behind(w):
			return
		pts.append(E._cam.unproject_position(w))
	var away := (xf.basis * (ax[2] as Vector3)).dot(E._cam.global_position - xf * TsfDecals.vec(e["at"])) < 0.0  # (on the far side: faint)
	c.draw_polyline(pts, Color(LoadoutEditor.AMBER, 0.25 if away else 0.9), 1.5 * E._root.scale.x, true)
