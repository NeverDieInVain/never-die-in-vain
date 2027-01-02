class_name Wardrobe
extends HBoxContainer
## The WARDROBE terminal's screen (your quarters' wardrobe: iso_quarters.gd). Slots down the side, the slot's items
## in a grid (owned in colour; the rest dark, with their price at the COMMISSARY; only what's made for your pilot's body:
## wardrobe_fit.gd fits), a live preview of
## your pilot's Set 4 model (ChibiLobby.iso_look: the model worn about the base) turning on a stand, APPLY / REVERT. The
## loadout is the ACCOUNT's (Cosmetics.set_loadout): every pilot you fly wears it, a new one inherits it.
## 2026-11-03: the new models' wardrobe (data/wardrobe.json), empty until the first new item; the old pixel-head
## items, the hardsuit TRIM and the old chibi preview are gone from it (Cosmetics' doc).

signal applied
signal closed

const ICON_SHADER := preload("res://shaders/cosmetic_icon.gdshader")
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.7, 0.3)
const TILE := Vector2(100, 112)

var slot := "jacket"
var draft := {}
var preview: Chibi
var _stand: Node3D
var _shown := ""
var _slot_btns := {}
var _one_line := false  # the slots, when there are many: the window has to fit a 720p screen
var _grid: GridContainer
var _title: Label
var _info: Label
var _status: Label
var _icon_mat_cache := {}


func _init() -> void:
	draft = Cosmetics.loadout()
	add_theme_constant_override("separation", 18)


func _ready() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(200, 0)
	left.add_theme_constant_override("separation", 6)
	add_child(left)
	left.add_child(_label("SLOTS", 13, AMBER))
	var slots := Cosmetics.SLOTS.filter(func(s): return not (s in Set4Pilot.OUTFIT.COVERS and Cosmetics.by_slot(s).is_empty()))  # (only mods have those)
	_one_line = slots.size() > 6
	for s in slots:
		var b := Button.new()
		b.custom_minimum_size = Vector2(200, 30 if _one_line else 52)
		b.clip_text = _one_line
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", Game.font)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(select_slot.bind(s))
		left.add_child(b)
		_slot_btns[s] = b
	var owned_n := 0
	for it in Cosmetics.items():
		if Cosmetics.owned(String(it["id"])):
			owned_n += 1
	left.add_child(_label("\nCOLLECTED %d / %d" % [owned_n, Cosmetics.items().size()], 13, CYAN))
	left.add_child(_label("Kept by your account:\nwhatever happens to\nthe pilot.", 12, Color(0.6, 0.65, 0.7)))

	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(560, 0)
	mid.add_theme_constant_override("separation", 8)
	add_child(mid)
	_title = _label("", 18, CYAN)
	mid.add_child(_title)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, 380)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(sc)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(_grid)
	_info = _label("", 13, Color(0.85, 0.88, 0.92))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(560, 64)
	mid.add_child(_info)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(260, 0)
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	right.add_child(_label("PREVIEW", 13, AMBER))
	right.add_child(_stage())
	var turn := HBoxContainer.new()
	right.add_child(turn)
	turn.add_child(_button("<  TURN", func(): _stand.rotation.y -= PI * 0.25))
	turn.add_child(_button("TURN  >", func(): _stand.rotation.y += PI * 0.25))
	var row := HBoxContainer.new()
	right.add_child(row)
	row.add_child(_button("APPLY", apply))
	row.add_child(_button("REVERT", func(): draft = Cosmetics.loadout(); _refresh()))
	row.add_child(_button("CLOSE", func(): closed.emit()))
	_status = _label("", 12, Color(0.6, 0.9, 0.6))
	right.add_child(_status)
	select_slot(slot)


## The preview: your pilot's model about the base (ChibiLobby.iso_look, so casual or hardsuit as you're wearing) on a
## stand in its own little world.
func _stage() -> Control:
	var box := SubViewportContainer.new()
	var area := Vector2(260, 330)
	var hold := Control.new()  # (the picture inside it is drawn at the screen's own pixels: UiScale.fill_sharp)
	hold.custom_minimum_size = area
	hold.add_child(box)
	box.stretch = true
	UiScale.fill_sharp(box, area)
	hold.item_rect_changed.connect(func(): UiScale.fill_sharp(box, area))
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(260, 330)
	vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.1, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.72, 2.5), Vector3(0, 0.6, 0))
	_stand = Node3D.new()
	_stand.rotation.y = PI  # (facing you)
	vp.add_child(_stand)
	preview = Chibi.new()
	_stand.add_child(preview)
	var lk := _look()
	_shown = JSON.stringify(lk)
	preview.setup(lk)
	return hold


func _look() -> Dictionary:
	var lk: Dictionary = (Pilots.me.get("look", {}) as Dictionary).duplicate(true)
	Cosmetics.apply_to(lk, draft if not draft.is_empty() else {"_": ""}, Pilots.me)
	return _about_base(lk)


## As the pilot goes about the base, in the casual clothes or the hardsuit; a mod's clothes are picked in the ones they replace.
func _about_base(lk: Dictionary) -> Dictionary:
	return load("res://scripts/chibi_lobby.gd").iso_look(lk, "hardsuit" if slot == "hardsuit" else "casual" if slot in Set4Pilot.OUTFIT.COVERS else "")


func select_slot(s: String) -> void:
	slot = s
	for c in _grid.get_children():
		c.queue_free()
	var all := Cosmetics.by_slot(s)
	var its := all.filter(_fits)
	its.sort_custom(func(a, b): return Cosmetics.TIERS.find(String(a["tier"])) < Cosmetics.TIERS.find(String(b["tier"])))
	var n := 0
	for it in its:
		if Cosmetics.owned(String(it["id"])):
			n += 1
	_title.text = "%s   %d / %d" % [Cosmetics.slot_name(s), n, its.size()]
	_grid.add_child(_tile({}, true))
	for it in its:
		_grid.add_child(_tile(it, Cosmetics.owned(String(it["id"]))))
	_info.text = "Pick an item. NONE takes it off."
	if its.is_empty():
		_info.text = "Nothing here yet. New gear for this slot comes in later updates." if all.is_empty() else "Nothing here for this pilot."
	var others := all.filter(func(it): return not Set4Pilot.FIT.fits(it, _body())).size()
	if others > 0:
		_info.text += "\n%d more made for the %s." % [others, "women" if _body() == "male" else "men"]
	_refresh()


func _body() -> String:
	return Set4Pilot.FIT.body_of(Pilots.me.get("look", {}))


func _fits(it: Dictionary) -> bool:
	return Set4Pilot.FIT.fits(it, _body()) and not (it.get("slot") in Set4Pilot.OUTFIT.COVERS and Chibi.head_of(Pilots.me.get("look", {})) in Set4Pilot.PETS)


## The draft's item in a slot, "" for none or one that isn't made for this pilot.
func _worn(s: String) -> String:
	var id := String(draft.get(s, ""))
	return id if _fits(Cosmetics.item(id)) else ""


func pick(id: String) -> void:
	if id == "":
		if _worn(slot) != "":  # (one for the others' body isn't shown here: it stays in the loadout)
			draft.erase(slot)
	else:
		var it := Cosmetics.item(id)
		_info.text = _about(it)
		if not Cosmetics.owned(id):
			var try_on := draft.duplicate()
			try_on[slot] = id
			var lk: Dictionary = (Pilots.me.get("look", {}) as Dictionary).duplicate(true)
			lk["cos"] = try_on
			var fitted := _about_base(lk)
			_shown = JSON.stringify(fitted)
			preview.setup(fitted)
			_status.text = "Preview only. Buy at the Commissary."
			return
		draft[slot] = id
	_refresh()


func apply() -> void:
	Cosmetics.set_loadout(draft)
	draft = Cosmetics.loadout()
	_refresh()
	_status.text = "Applied. You look sharp, pilot."
	applied.emit()
	print("WARDROBE applied %s" % JSON.stringify(draft))


func _refresh() -> void:
	_status.text = ""
	for s in _slot_btns:
		var id := _worn(s)
		(_slot_btns[s] as Button).text = "%s%s%s%s" % ["> " if s == slot else "  ", Cosmetics.slot_name(s), ": " if _one_line else "\n   ", String(Cosmetics.item(id).get("name", "-")) if id != "" else "-"]
	for t in _grid.get_children():
		if t.is_queued_for_deletion():
			continue
		var on := _worn(slot) == String(t.get_meta("id", ""))
		(t as Button).modulate = Color(1.3, 1.3, 1.1) if on else Color.WHITE
		var sb: StyleBoxFlat = (t as Button).get_theme_stylebox("normal")
		if sb:
			sb.border_color = Color(1, 1, 0.6) if on else t.get_meta("border", CYAN)
	var lk := _look()
	if preview and JSON.stringify(lk) != _shown:  # (rebuilt only when the look changes)
		_shown = JSON.stringify(lk)
		preview.setup(lk)


func _tile(it: Dictionary, own: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = TILE
	b.focus_mode = Control.FOCUS_NONE
	var id := String(it.get("id", ""))
	b.set_meta("id", id)
	var tier := String(it.get("tier", "starter"))
	var col: Color = Cosmetics.TIER_COLOURS.get(tier, CYAN) if not it.is_empty() else Color(0.5, 0.55, 0.6)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12) if own else Color(0.03, 0.03, 0.05)
	sb.border_color = col if own else Color(col, 0.35)
	sb.set_border_width_all(2)
	b.set_meta("border", sb.border_color)
	b.add_theme_stylebox_override("normal", sb)
	var hov := sb.duplicate()
	hov.bg_color = Color(0.1, 0.15, 0.2)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.pressed.connect(pick.bind(id))
	b.mouse_entered.connect(func():
		if not it.is_empty():
			_info.text = _about(it))
	if it.is_empty():
		var l := _label("NONE", 15, Color(0.7, 0.75, 0.8))
		l.position = Vector2(26, 44)
		b.add_child(l)
		return b
	var thumb := "res://assets/wardrobe/thumbs/%s.png" % id
	if ResourceLoader.exists(thumb):
		var image := TextureRect.new()
		image.texture = load(thumb)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.position = Vector2(3, 12)
		image.size = Vector2(94, 74)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not own:
			image.modulate = Color(0.58, 0.58, 0.62)
		b.add_child(image)
	elif not Cosmetics.icon(it, Pilots.me.get("look", {})).is_empty():
		var ic := Cosmetics.icon(it, Pilots.me.get("look", {}))
		var tr := TextureRect.new()
		tr.texture = ic["tex"]
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.position = Vector2(2, 2)
		tr.size = Vector2(96, 82)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = ICON_SHADER
		m.set_shader_parameter("palette", ic["palette"])
		m.set_shader_parameter("silhouette", not own)
		tr.material = m
		b.add_child(tr)
	else:  # a 3D item: a swatch of its colours
		var sw := ColorRect.new()
		sw.color = (Cosmetics._col(it.get("glow", it.get("a")), Color("#8a8e96"))) if own else Color(0.16, 0.18, 0.24)
		sw.size = Vector2(34, 34)
		sw.position = Vector2(33, 22)
		sw.rotation = PI * 0.25
		sw.pivot_offset = Vector2(17, 17)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(sw)
	var badge := _label("ISSUE" if tier == "starter" else ("" if own else "%d" % int(it.get("price", 0))), 11, col)
	badge.position = Vector2(5, 2)
	b.add_child(badge)
	var nm := _label(String(it["name"]), 10, Color(0.88, 0.9, 0.95) if own else Color(0.5, 0.52, 0.58))
	nm.position = Vector2(4, 86)
	nm.size = Vector2(92, 22)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(nm)
	b.tooltip_text = String(it["name"])
	return b


## The info line: what it is, and whether it's yours or where to get it.
func _about(it: Dictionary) -> String:
	return "%s\n%s\n%s" % [String(it["name"]), Set4Pilot.FIT.how_worn(it) + String(it.get("desc", "")), "OWNED" if Cosmetics.owned(String(it["id"])) else Cosmetics.how_to_get(it)]


func _label(t: String, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", Game.font)
	b.pressed.connect(cb)
	return b
