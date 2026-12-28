extends RefCounted
## MY LIVERIES (a player 2026-12-17: "save liveries/presets of customized TSF ... swap between custom liveries they have
## designed"): the paint jobs a player has named and kept, in the hangar's PAINT tab (LoadoutEditor). On the account, so they
## outlive the pilot who wore them: account["liveries"] = [{"name": String, "liv": the LOOK keys}, ...], oldest first.
## A livery is the look alone: guns, pylons and shield stay as they are, as with the ready-made PRESETS.

const LOOK := ["main", "trim", "accent", "pattern", "decals", "marks", "palette", "paint", "lights", "jump"]  # (marks and paint: every machine's own list)
const Saves := preload("res://scripts/named_saves.gd")
const KEY := "liveries"
const MAX := 12


static func all() -> Array:
	return Saves.all(KEY, "liv").filter(func(e): return e["liv"] is Dictionary)


static func index_of(nm: String) -> int:
	return Saves.index_of(KEY, "liv", nm)


static func free_name() -> String:
	return Saves.free_name(KEY, "liv", "LIVERY")


## Keeps liv's look under nm, over the one of that name if there is one. False: no room.
static func keep(nm: String, liv: Dictionary) -> bool:
	var l := Livery.normalize(liv)
	var look := {}
	for k: String in LOOK:
		if l.has(k):
			look[k] = l[k]
	return Saves.keep(KEY, "liv", nm, look.duplicate(true), MAX)


static func remove(nm: String) -> void:
	Saves.remove(KEY, "liv", nm)


## liv wearing a saved look.
static func put_on(liv: Dictionary, look: Dictionary) -> Dictionary:
	var out := liv.duplicate(true)
	for k in ["marks", "palette", "paint"]:
		out.erase(k)  # (one kept with no decals placed by hand, or nothing painted by part: none)
	for k: String in LOOK:
		if look.has(k):
			out[k] = (look[k] as Dictionary).duplicate(true) if look[k] is Dictionary else look[k]
	return Livery.normalize(out)


## Is this the look liv has on now? (By the code it goes out on: what a save rounds off doesn't count.)
static func worn(liv: Dictionary, look: Dictionary) -> bool:
	var l := Livery.normalize(liv)
	var p := put_on(liv, look)
	return p["lights"] == l["lights"] and Livery.pack(p) == Livery.pack(l)  # (the lights aren't in the code)
