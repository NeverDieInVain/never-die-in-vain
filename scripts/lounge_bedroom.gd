class_name LoungeBedroom
extends Node
## YOUR BEDROOM in the painted hub (2026-10-25, the Developer: back to the painted lobby, "go with your recco #2"; "make
## the players room like the original, not that love cubby cut out style window (someone else can have that room)").
## Your own claimed room (only yours, on your machine: anyone else's stays its painted variant) is the original bedroom
## painted empty (assets/lounge/hub_bedroom/shell.png) with the catalogue's furniture as painted cut-outs you place
## (tools/lobby_hub_bedroom.py builds them): y-sorted with the pilots, each its footprint for walking round, its seats
## and its use (the desk: your record and the COMMISSARY; the locker: the WARDROBE; the card box: your BETA-BASH cards).
##
## TAB in your room: EDIT MODE. Click a piece to pick it up, move the mouse, click to put it down (on the floor, clear of
## the other pieces and the doorway); R turns a side piece round (the sofa, the shelves: flipped), Delete puts it in
## storage; the bar at the bottom is storage (click to take one out); click a frame on the north wall to change its
## poster. Tab / Esc leaves it.
## The save: user://bedroom.json (the chits, what you own, this room's layout as its "hub" entry, world px). It was the 3D
## bedroom's (scripts/bedroom.gd, obsolete since 2026-10-26); its old "layout" entry is left alone.
## The desk's CRT is the room's computer (TSF-NET: the archive and the COMMISSARY); your record and unlocks are on the
## notice board (read standing under it, wherever it hangs).

const DIR := "res://assets/lounge/hub_bedroom/"
const CAT_PATH := "res://data/bedroom_catalog.json"
const Gear = preload("res://scripts/commissary_gear.gd")
const SAVE := "user://bedroom.json"
const S := 0.6  # the room's scale (world px per painting px)
const FLOOR := Rect2(304, 290, 314, 172)  # the shell's floor (world px)
const DOOR_LANE := Rect2(416, 428, 90, 36)  # kept clear for the door
const SLOT_SIZE := Vector2(52, 64)
## The wall's four places (world px middles), the original room's: the F-22A poster's, the shelves', the notice board's,
## and one more past it. Each holds a poster or a wall piece (WALL).
const SLOTS := [Vector2(331, 176), Vector2(430, 187), Vector2(530, 190), Vector2(600, 182)]
## Wall pieces (items/<id>.png, the original room's): the F-22A poster and the notice board are always yours; the shelves
## are the catalogue's "shelf" / "shelf2" (owned).
const WALL := {"f22": "F-22A poster", "corkboard": "Notice board", "shelf": "Wall shelves", "shelf2": "Second wall shelves"}
## Each piece: foot (its footprint's depth on the floor, world px, up from its feet: a piece against the north wall reaches
## up over the wall in the picture, only its floor part blocks), lift (the footprint starts this far above the feet: the
## desk's chair stays walkable), flat (a rug: walked over, under everyone), side (a side piece: R flips it), seats
## [[dx, dy from the feet, face (0 up the screen, PI down), group, approach dx, dy (from the seat: beside the bed, behind
## the desk's chair; mirrored for a flipped piece)]], use (the lounge point it carries).
const ITEMS := {
	"bed": {"foot": 120.0, "seats": [[0.0, -44.0, PI, "bed", 56.0, 0.0], [0.0, -86.0, PI, "bed", 56.0, 0.0]]},
	"desk": {"foot": 22.0, "lift": 35.0, "use": "desk", "seats": [[12.0, -36.0, 0.0, "desk", 0.0, 34.0]]},
	"wardrobe": {"foot": 40.0, "use": "wardrobe"},
	"cardbox": {"foot": 44.0, "use": "cards"},
	"plant": {"foot": 26.0},
	"table": {"foot": 44.0},
	"sofa": {"foot": 116.0, "side": true, "seats": [[0.0, -36.0, PI, "sofa", 40.0, 0.0], [0.0, -78.0, PI, "sofa", 40.0, 0.0]]},
	"croaka_fridge": {"foot": 30.0, "use": "fridge"},
	"croaka_crate": {"foot": 18.0},
	"rug": {"foot": 0.0, "flat": true},
}
## The first layout: the original room as it was painted (the bed down the west wall with the crate at its foot, the desk
## under the notice board, the locker in the corner, the rug in the middle; the F-22A poster, the shelves, the board).
const DEFAULT := {"furniture": [{"item": "bed", "x": 335.0, "y": 412.0}, {"item": "desk", "x": 497.0, "y": 347.0},
	{"item": "wardrobe", "x": 607.0, "y": 335.0}, {"item": "cardbox", "x": 326.0, "y": 452.0}, {"item": "rug", "x": 452.0, "y": 400.0}],
	"posters": ["f22", "shelf", "corkboard", ""]}

var L  # lounge.gd
var cat := {}
var save := {}
var _sprites: Array = []
var _here := false  # in your own room now
var editing := false
var _held := {}  # the piece in your hand: {item, x, y, flip, spr, dx, dy, new}
var _ui: CanvasLayer
var _hint: Label
var _bar: HBoxContainer
var _info: Label


func _init(lounge) -> void:
	L = lounge
	cat = Mods.read_json(CAT_PATH)
	_load()


func _ready() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	_hint = Label.new()
	_hint.text = "TAB  rearrange your room"
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 5)
	_hint.position = Vector2(20, 120)
	_hint.visible = false
	_ui.add_child(_hint)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 15)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 5)
	_info.position = Vector2(20, 120)
	_info.visible = false
	_ui.add_child(_info)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 8)
	_bar.visible = false
	_ui.add_child(_bar)


# ---------------------------------------------------------------- the save (shared with scripts/bedroom.gd)
var save_path := SAVE


func _load() -> void:
	if Pilots._testing:
		save_path = Crash.test_path("test_bedroom.json")  # (tests never touch the real save)
	var j = JSON.parse_string(FileAccess.get_file_as_string(save_path)) if FileAccess.file_exists(save_path) else null
	if j is Dictionary:
		save = j
	else:
		var owned := []
		for k in ["furniture", "rugs", "posters"]:
			for id in cat[k]:
				if bool(cat[k][id].get("default", false)):
					owned.append(id)
		save = {"credits": int(cat["start_credits"]), "owned": owned, "layout": (cat["default_layout"] as Dictionary).duplicate(true)}
	if not save.has("hub"):
		save["hub"] = DEFAULT.duplicate(true)
		_write()


func _write() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(save, " "))


func _layout() -> Array:
	return (save["hub"]["furniture"] as Array).filter(func(p): return not bool(p.get("stored", false)) and ITEMS.has(String(p["item"])))


func _owned(id: String) -> bool:
	return (save["owned"] as Array).has(id)


# ---------------------------------------------------------------- your room in the lounge
## Is bedroom `room` yours (claimed by this pilot)?
func mine(room: int) -> bool:
	if not Pilots.has_pilot():
		return false
	var st: Dictionary = L._room_state(room)
	return String(st.get("state", "")) == "claimed" and (String(st.get("id", "")) == String(Pilots.me.get("id", "")) or String(st.get("pilot", "")) == String(Pilots.me.get("name", "")))


## Called as the lounge goes into an area (after the bedroom's variant): your room's picture, floor, footprints, seats
## and uses in MAPS["bedroom"].
func prepare(a: String) -> void:
	_here = a == "bedroom" and mine(L._bed_room)
	if not _here:
		if editing:
			_edit(false)
		return
	var m: Dictionary = L.MAPS["bedroom"]
	m["variant_room"] = -1  # (the next room in is its own painted variant again unless it's yours)
	m["tex"] = DIR + "shell.png"
	m["walk"] = [FLOOR]
	_apply(m)


func _apply(m: Dictionary) -> void:
	var blocks := []
	var seats := []
	m["desk"] = Vector2.INF
	m["desk_at"] = Vector2.INF
	m["wardrobe"] = Vector2.INF
	m["cards_at"] = Vector2.INF
	m["fridge_at"] = Vector2.INF
	for p in _layout():
		var it: Dictionary = ITEMS[String(p["item"])]
		var feet := Vector2(float(p["x"]), float(p["y"]))
		if not bool(it.get("flat", false)):
			blocks.append(_foot(String(p["item"]), feet))
		var fx := -1.0 if bool(p.get("flip", false)) else 1.0
		for st in it.get("seats", []):
			var sp: Vector2 = feet + Vector2(float(st[0]), float(st[1]))
			var ap: Vector2 = sp + Vector2(float(st[4]) * fx, float(st[5]))
			seats.append([sp, float(st[2]), ap, "", String(st[3])])
		match String(it.get("use", "")):
			"desk": m["desk_at"] = feet + Vector2(-14, 10)  # (the CRT: the lounge's own "desk" prompt is the notice board's, below)
			"wardrobe": m["wardrobe"] = feet + Vector2(0, 14)
			"cards": m["cards_at"] = feet + Vector2(0, 12)
			"fridge": m["fridge_at"] = feet + Vector2(0, 12)
	var posters: Array = save["hub"].get("posters", [])
	var board := posters.find("corkboard")
	if board >= 0:  # (your record and unlocks on the notice board: read standing under it)
		m["desk"] = Vector2(SLOTS[board].x, FLOOR.position.y + 8.0)
	m["block"] = blocks
	m["seats"] = seats
	L._ff_cache.erase("bedroom")
	for st in seats:  # (its own approach when that's clear floor, else the lounge's search)
		if not L._roomy_in("bedroom", st[2]):
			st[2] = L._seat_approach("bedroom", st[0])
	L._ff_cache.erase("bedroom")
	L.nav.forget("bedroom")


## A piece's footprint (world px): its width, `foot` deep, `lift` above its feet.
func _foot(id: String, feet: Vector2) -> Rect2:
	var it: Dictionary = ITEMS[id]
	var w := _size(id).x * 0.92
	var d := float(it.get("foot", 30.0))
	var lift := float(it.get("lift", 0.0))
	return Rect2(feet.x - w * 0.5, feet.y - lift - d, w, d)


func _size(id: String) -> Vector2:
	var tex: Texture2D = load(DIR + "items/%s.png" % id)
	return tex.get_size() * S if tex != null else Vector2(40, 40)


## After the lounge has built the area: your room's pieces and posters (cleared anywhere else).
func place(_a: String) -> void:
	for s in _sprites:
		if is_instance_valid(s):
			if (s as Node).has_meta("holder"):
				((s as Node).get_meta("holder") as Node).queue_free()
			(s as Node).queue_free()
	_sprites.clear()
	_hint.visible = _here and not editing
	if not _here:
		return
	for p in _layout():
		_sprites.append(_piece(String(p["item"]), Vector2(float(p["x"]), float(p["y"])), bool(p.get("flip", false))))
	var posters: Array = save["hub"].get("posters", ["", "", "", ""])
	for i in SLOTS.size():
		var pid := String(posters[i]) if i < posters.size() else ""
		var path := _wall_tex(pid)
		if path != "":
			var sp := Sprite2D.new()
			sp.texture = load(path)
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.scale = Vector2.ONE * S
			sp.position = SLOTS[i]  # (high on the wall: sorted behind everyone standing on the floor)
			L.world.add_child(sp)
			_sprites.append(sp)


## A wall place's picture: a wall piece (items/) or a poster (posters/); "" none.
func _wall_tex(pid: String) -> String:
	if pid == "":
		return ""
	var path := DIR + ("items/%s.png" if WALL.has(pid) else "posters/%s.png") % pid
	return path if ResourceLoader.exists(path) else ""


func _piece(id: String, feet: Vector2, flip: bool) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = load(DIR + "items/%s.png" % id)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.scale = Vector2.ONE * S
	sp.offset = Vector2(0, -sp.texture.get_height() * 0.5)  # (its feet at its position: y-sorted with the pilots)
	sp.flip_h = flip
	sp.position = feet
	if bool(ITEMS[id].get("flat", false)):  # (a rug: under everyone, through a holder sorted before the whole room)
		sp.offset = Vector2.ZERO
		var hold := Node2D.new()
		hold.position = Vector2(0, -2000)
		sp.position = feet + Vector2(0, 2000)
		hold.add_child(sp)
		L.world.add_child(hold)
		sp.set_meta("holder", hold)
		return sp
	L.world.add_child(sp)
	return sp


## E prompts in your room: the card box, the fridge, the COMMISSARY at the desk ([distance, text, callable, target]).
func add_interactions(cands: Array) -> void:
	if not _here or editing:
		return
	var m: Dictionary = L.MAPS["bedroom"]
	var p: Vector2 = L.pos
	if m.get("cards_at", Vector2.INF) != Vector2.INF:
		cands.append([p.distance_to(m["cards_at"]), "E  Look through your BETA-BASH cards", L._open_cards, m["cards_at"]])
	if m.get("fridge_at", Vector2.INF) != Vector2.INF:
		cands.append([p.distance_to(m["fridge_at"]), "E  Grab a Croaka-Cola", _soda, m["fridge_at"]])
	if m.get("desk_at", Vector2.INF) != Vector2.INF:
		cands.append([p.distance_to(m["desk_at"]) - 4.0, "E  COMPUTER (TSF-NET): archive, mail, the COMMISSARY (credits: %d)" % int(save["credits"]), _computer, m["desk_at"]])


func _soda() -> void:
	L._play_sfx("res://audio/lounge/tap.mp3", 1.6)
	L._say("CROAKA-COLA", "クローカ・コーラで、ひと跳び！\nHop to it! (Ice cold. Slightly too sweet.)", 2.5)


## The desk's CRT: TSF-NET (the lobby terminal's desktop) with this room's COMMISSARY on its icon bar.
func _computer() -> void:
	var t: TsfNet = L._open_terminal()
	t.shop = self


# ---------------------------------------------------------------- the COMMISSARY (TsfNet's shop hook)
const SHOP_KINDS := [["posters", "POSTERS"], ["furniture", "FURNITURE"], ["rugs", "RUGS"]]


func shop_items() -> Array:
	var out := []
	for kc in SHOP_KINDS:
		for id in cat[kc[0]]:
			var it: Dictionary = cat[kc[0]][id]
			var price := int(it.get("price", 0))
			var thumb := (DIR + "posters/%s.png" % id) if kc[0] == "posters" else (DIR + "items/%s.png" % id)
			out.append({"id": id, "name": String(it["name"]), "cat": kc[1], "price": price, "owned": _owned(id),
				"can": price <= int(save["credits"]), "thumb": thumb, "note": String(it.get("note", ""))})
	out.append(Gear.listing(cat, save))
	return out


func shop_credits() -> int:
	return int(save["credits"])


func shop_buy(id: String) -> bool:
	if id == Gear.WEEV:
		return Gear.buy(cat, save, save_path)
	var kind := "posters" if cat["posters"].has(id) else ("furniture" if cat["furniture"].has(id) else "rugs")
	var it: Dictionary = cat[kind][id]
	var price := int(it.get("price", 0))
	if _owned(id) or price > int(save["credits"]):
		return false
	save["credits"] = int(save["credits"]) - price
	save["owned"].append(id)
	_write()
	L._say("COMMISSARY", "Bought: %s.\n%s" % [it["name"], "Hang it: TAB in your room, click a frame." if kind == "posters" else "It's in storage: TAB in your room to place it."], 3.0)
	return true


# ---------------------------------------------------------------- EDIT MODE
func _unhandled_input(ev: InputEvent) -> void:
	if not _here or L.panel != null or L.chat_edit.visible:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_TAB or (editing and ev.keycode == KEY_ESCAPE):
			_edit(not editing)
			get_viewport().set_input_as_handled()
		elif editing and ev.keycode == KEY_R and not _held.is_empty() and bool(ITEMS[String(_held["item"])].get("side", false)):
			_held["flip"] = not bool(_held["flip"])
			(_held["spr"] as Sprite2D).flip_h = _held["flip"]
			get_viewport().set_input_as_handled()
		elif editing and (ev.keycode == KEY_DELETE or ev.keycode == KEY_BACKSPACE) and not _held.is_empty():
			_store_held()
			get_viewport().set_input_as_handled()
	elif editing and ev is InputEventMouseMotion and not _held.is_empty():
		_move_held()
	elif editing and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_click(L.world.get_local_mouse_position())
		get_viewport().set_input_as_handled()


func _edit(on: bool) -> void:
	if not on and not _held.is_empty():
		_store_held() if bool(_held.get("new", false)) else _drop_back()
	editing = on
	L._busy = on  # (you stand still while you rearrange)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hint.visible = _here and not on
	_info.visible = on
	_bar.visible = on
	if on:
		_refresh_bar()
	_say_info()


func _say_info() -> void:
	_info.text = "EDIT MODE  -  click a piece to pick it up, click to put it down.   R: turn a side piece.   DEL: to storage.\nClick a frame on the wall to change its poster.   TAB / ESC: done." \
		+ ("\n\nHolding: %s" % String(cat["furniture"].get(_held["item"], cat["rugs"].get(_held["item"], {})).get("name", _held["item"])) if not _held.is_empty() else "")


## Storage: what you own and haven't placed (one of each).
func _stored() -> Array:
	var placed := _layout().map(func(p): return String(p["item"]))
	var out := []
	for k in ["furniture", "rugs"]:
		for id in cat[k]:
			if _owned(id) and not (id in placed) and ITEMS.has(id) and not WALL.has(id) and (_held.is_empty() or String(_held["item"]) != id):
				out.append(id)
	return out


func _refresh_bar() -> void:
	for c in _bar.get_children():
		c.queue_free()
	var vs := L.get_viewport().get_visible_rect().size as Vector2
	var lb := Label.new()
	lb.text = "STORAGE:"
	lb.add_theme_font_size_override("font_size", 14)
	_bar.add_child(lb)
	for id in _stored():
		var b := Button.new()
		b.icon = load(DIR + "items/%s.png" % id)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(64, 64)
		b.tooltip_text = String(cat["furniture"].get(id, cat["rugs"].get(id, {})).get("name", id))
		b.pressed.connect(_take.bind(id))
		_bar.add_child(b)
	if _stored().is_empty():
		var e := Label.new()
		e.text = "(empty: buy more at the COMMISSARY, on your desk's TSF-NET)"
		e.add_theme_font_size_override("font_size", 13)
		_bar.add_child(e)
	_bar.position = Vector2(20, vs.y - 92)


func _take(id: String) -> void:
	if not _held.is_empty():
		return
	var spr := _piece(id, FLOOR.get_center(), false)
	_held = {"item": id, "x": FLOOR.get_center().x, "y": FLOOR.get_center().y, "flip": false, "spr": spr, "dx": 0.0, "dy": 0.0, "new": true}
	_refresh_bar()
	_move_held()
	_say_info()


func _click(at: Vector2) -> void:
	if not _held.is_empty():
		if _valid(String(_held["item"]), Vector2(float(_held["x"]), float(_held["y"]))):
			_put_down()
		return
	var cur: Array = save["hub"].get("posters", [])
	for i in SLOTS.size():  # a place on the wall: the next poster / wall piece you have that isn't up, then none
		var sz := SLOT_SIZE
		var tp := _wall_tex(String(cur[i]) if i < cur.size() else "")
		if tp != "":
			sz = (load(tp) as Texture2D).get_size() * S
		if Rect2(SLOTS[i] - sz * 0.5, sz).has_point(at):
			_cycle_poster(i)
			return
	var best := -1
	var by := -INF
	var lay: Array = _layout()
	for k in lay.size():  # the frontmost piece under the mouse
		var p: Dictionary = lay[k]
		var sz := _size(String(p["item"]))
		var feet := Vector2(float(p["x"]), float(p["y"]))
		var r := Rect2(feet.x - sz.x * 0.5, feet.y - sz.y, sz.x, sz.y) if not bool(ITEMS[String(p["item"])].get("flat", false)) else Rect2(feet - sz * 0.5, sz)
		if r.has_point(at) and feet.y > by:
			by = feet.y
			best = k
	if best < 0:
		return
	var p: Dictionary = lay[best]
	(save["hub"]["furniture"] as Array).erase(p)
	_apply(L.MAPS["bedroom"])
	place("bedroom")  # (re-drawn without it)
	var spr := _piece(String(p["item"]), Vector2(float(p["x"]), float(p["y"])), bool(p.get("flip", false)))
	_held = {"item": String(p["item"]), "x": float(p["x"]), "y": float(p["y"]), "flip": bool(p.get("flip", false)), "spr": spr,
		"dx": float(p["x"]) - at.x, "dy": float(p["y"]) - at.y, "new": false, "from": p}
	_say_info()


func _move_held() -> void:
	var at: Vector2 = L.world.get_local_mouse_position()
	var feet := (at + Vector2(float(_held["dx"]), float(_held["dy"]))).snapped(Vector2(2, 2))
	_held["x"] = feet.x
	_held["y"] = feet.y
	var spr: Sprite2D = _held["spr"]
	spr.position = feet + (Vector2(0, 2000) if spr.has_meta("holder") else Vector2.ZERO)
	spr.modulate = Color.WHITE if _valid(String(_held["item"]), feet) else Color(1.0, 0.45, 0.45, 0.85)


## On the floor (its footprint inside it: a rug wholly on it), clear of the other pieces' footprints and the doorway.
func _valid(id: String, feet: Vector2) -> bool:
	var it: Dictionary = ITEMS[id]
	var r: Rect2
	if bool(it.get("flat", false)):
		var sz := _size(id)
		r = Rect2(feet - sz * 0.5, sz)
		return FLOOR.grow(6.0).encloses(r)
	r = _foot(id, feet)
	if not FLOOR.grow(2.0).encloses(r) or r.intersects(DOOR_LANE):
		return false
	for p in _layout():
		if bool(ITEMS[String(p["item"])].get("flat", false)):
			continue
		if r.intersects(_foot(String(p["item"]), Vector2(float(p["x"]), float(p["y"]))).grow(-1.0)):
			return false
	var me_at: Vector2 = L.pos
	return not r.grow(6.0).has_point(me_at)  # (not on top of you)


func _put_down() -> void:
	var p := {"item": String(_held["item"]), "x": float(_held["x"]), "y": float(_held["y"])}
	if bool(_held["flip"]):
		p["flip"] = true
	(save["hub"]["furniture"] as Array).append(p)
	_free_spr(_held["spr"])
	_held = {}
	_write()
	_apply(L.MAPS["bedroom"])
	place("bedroom")
	_refresh_bar()
	_say_info()


func _drop_back() -> void:
	if _held.has("from"):
		(save["hub"]["furniture"] as Array).append(_held["from"])
	_free_spr(_held["spr"])
	_held = {}
	_apply(L.MAPS["bedroom"])
	place("bedroom")


func _store_held() -> void:
	_free_spr(_held["spr"])
	_held = {}
	_write()
	_apply(L.MAPS["bedroom"])
	place("bedroom")
	_refresh_bar()
	_say_info()


func _cycle_poster(i: int) -> void:
	var posters: Array = save["hub"].get("posters", ["", "", "", ""])
	while posters.size() < SLOTS.size():
		posters.append("")
	var choices: Array = ["f22", "corkboard"] + ["shelf", "shelf2"].filter(func(id): return _owned(id)) + (cat["posters"] as Dictionary).keys().filter(func(id): return _owned(id))
	var mine_p := choices.filter(func(id): return id == posters[i] or not (id in posters))
	var cur := String(posters[i])
	var k := mine_p.find(cur)
	posters[i] = "" if mine_p.is_empty() or k == mine_p.size() - 1 else String(mine_p[k + 1])
	save["hub"]["posters"] = posters
	_write()
	_apply(L.MAPS["bedroom"])
	place("bedroom")
	L._say("THE WALL", String(WALL.get(posters[i], cat["posters"].get(posters[i], {}).get("name", "(left bare)"))), 1.6)


func _free_spr(spr: Node) -> void:
	if spr.has_meta("holder"):
		(spr.get_meta("holder") as Node).queue_free()
	spr.queue_free()
