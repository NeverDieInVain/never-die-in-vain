class_name Inventory
## THE INVENTORY (the Developer 2026-10-31: "simple, opens with I, anything we buy goes into inventory, and we can use
## it from there e.g. click cigarette pack puts cigarette in mouth, clicking lighter lights cigarette"): what the
## PEEPMASTER has vended (LoungeScript.VEND, by name) and how many, kept in user://inventory.json across pilots.
## A pack of smokes is one item with CIGS_PER_PACK uses; the lighter is never used up. The panel: InventoryPanel;
## the icons (drawn in pixels, the vending menu's too): draw_icon().

const LoungeScript := preload("res://scripts/lobby_consts.gd")
const PATH := "user://inventory.json"
const CIGS_PER_PACK := 20

static var _items := {}   # name -> count (smokes: cigarettes left over all its packs)
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k in d:
				if int(d[k]) > 0:
					_items[String(k)] = int(d[k])


static func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_items))


## The stock entry [name, kind, colour, line] for an item's name ([] if it isn't one).
static func info(n: String) -> Array:
	for v in LoungeScript.VEND:
		if v[0] == n:
			return v
	return []


## Every held item's name, in the PEEPMASTER's order.
static func names() -> Array:
	_load()
	var out := []
	for v in LoungeScript.VEND:
		if _items.get(v[0], 0) > 0:
			out.append(v[0])
	return out


static func count(n: String) -> int:
	_load()
	return int(_items.get(n, 0))


## One vended (a pack of smokes: its twenty).
static func add(n: String) -> void:
	_load()
	var k: Array = info(n)
	if k.is_empty():
		return
	if k[1] == "lighter" and count(n) > 0:
		return  # (one lighter does)
	_items[n] = count(n) + (CIGS_PER_PACK if k[1] == "smokes" else 1)
	_save()


static func take(n: String) -> void:
	_load()
	_items[n] = maxi(0, count(n) - 1)
	if _items[n] == 0:
		_items.erase(n)
	_save()


## An item's icon in r (whole pixels of `px` screen pixels each): a can, a crisp packet, a pack of smokes, a lighter.
## Drawn with rects only, so it stays crisp at any whole scale.
static func draw_icon(ci: CanvasItem, kind: String, col: Color, at: Vector2, px: float) -> void:
	var R := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		ci.draw_rect(Rect2(at + Vector2(x, y) * px, Vector2(w, h) * px), c)
	var ink := Color("#1c1a22")
	match kind:
		"can":  # 8 x 12
			R.call(0, 1, 8, 11, ink)
			R.call(1, 2, 6, 9, col)
			R.call(1, 1, 6, 1, Color("#c8ccd2"))
			R.call(1, 10, 6, 1, Color("#8e949c"))
			R.call(2, 5, 4, 2, col.lightened(0.6))
			R.call(1, 2, 1, 8, col.lightened(0.3))
			R.call(6, 2, 1, 8, col.darkened(0.3))
			R.call(3, 0, 2, 1, ink)
		"packet":  # 10 x 12
			R.call(0, 0, 10, 12, ink)
			R.call(1, 1, 8, 10, col)
			for x in range(1, 9, 2):
				R.call(x, 0, 1, 1, Color(0, 0, 0, 0))
				R.call(x, 1, 1, 1, col.darkened(0.25))
				R.call(x, 10, 1, 1, col.darkened(0.25))
			R.call(3, 4, 4, 4, Color("#f4ecd8"))
			R.call(4, 5, 2, 2, col.darkened(0.35))
			R.call(1, 2, 1, 8, col.lightened(0.3))
		"smokes":  # 9 x 12: a flip-top box, the cigarettes' filters showing
			R.call(0, 0, 9, 12, ink)
			R.call(1, 3, 7, 8, Color("#f2efe8"))
			R.call(1, 3, 7, 3, col)
			R.call(1, 6, 7, 1, Color("#d9d4c8"))
			R.call(3, 8, 3, 2, Color("#5a9a3a"))  # (the frog's little face)
			R.call(3, 8, 1, 1, Color("#f4ecd8"))
			R.call(5, 8, 1, 1, Color("#f4ecd8"))
			R.call(2, 1, 5, 2, Color("#c98a4a"))  # (the filters)
			R.call(3, 1, 1, 2, Color("#a86c34"))
			R.call(5, 1, 1, 2, Color("#a86c34"))
			R.call(1, 3, 1, 8, Color(1, 1, 1, 0.35))
		"lighter":  # 6 x 12
			R.call(0, 0, 6, 12, ink)
			R.call(1, 1, 4, 3, Color("#c8ccd2"))
			R.call(3, 1, 2, 2, Color("#5a5e66"))
			R.call(1, 4, 4, 7, col)
			R.call(1, 4, 1, 7, col.lightened(0.35))
			R.call(4, 4, 1, 7, col.darkened(0.3))
