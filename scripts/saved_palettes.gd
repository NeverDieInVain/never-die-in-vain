extends RefCounted
## MY PALETTES (the Developer 2026-12-17: "players can assign schemes / palettes"): sets of eight colours a player has named and
## kept, in the hangar's ADVANCED tab (PaintEditor): the main, trim and accent, then the five of their own (TsfPaint's slots).
## account["palettes"] = [{"name": String, "cols": [8 x "#rrggbb"]}, ...] (NamedSaves).

const Saves := preload("res://scripts/named_saves.gd")
const TsfPaint := preload("res://scripts/tsf_paint.gd")
const KEY := "palettes"
const MAX := 12


static func all() -> Array:
	return Saves.all(KEY, "cols").filter(func(e): return not _clean(e["cols"]).is_empty())


static func _clean(src) -> Array:
	if not src is Array or (src as Array).size() != TsfPaint.SLOTS:
		return []
	var out: Array = (src as Array).map(func(v): return TsfPaint.hex(v))
	return out if not out.has("") else []


static func index_of(nm: String) -> int:
	return Saves.index_of(KEY, "cols", nm)


static func free_name() -> String:
	return Saves.free_name(KEY, "cols", "PALETTE")


## The eight colours a livery has now.
static func of(liv: Dictionary) -> Array:
	return range(TsfPaint.SLOTS).map(func(i): return "#" + TsfPaint.slot_col(liv, i).to_html(false))


static func keep(nm: String, liv: Dictionary) -> bool:
	return Saves.keep(KEY, "cols", nm, of(liv), MAX)


static func remove(nm: String) -> void:
	Saves.remove(KEY, "cols", nm)


## liv in these eight colours: what's painted stays where it is and takes the new ones.
static func put_on(liv: Dictionary, cols: Array) -> Dictionary:
	var c := _clean(cols)
	var out := liv.duplicate(true)
	if not c.is_empty():
		for i in TsfPaint.BASE.size():
			out[TsfPaint.BASE[i]] = c[i]
		out["palette"] = c.slice(TsfPaint.BASE.size())
	return Livery.normalize(out)
