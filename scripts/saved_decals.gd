extends RefCounted
## MY DECAL SETS (the Developer 2026-12-19: "add ability to save decal sets in the livery / hangar system"): a TSF's placed
## decals named and kept on their own, in the hangar's DECALS tab (DecalEditor), to put back on over any paint job. MY LIVERIES
## keeps decals too, but only with the whole look. On the account, so they outlive the pilot:
## account["decal_sets"] = [{"name": String, "set": {"style": the machine, "marks": [TsfDecals marks]}}, ...] (NamedSaves).
## A set belongs to the machine it was made on (marks sit in its parts' own frames: no two TSFs share a shape), so the tab
## lists only the sets of the machine on the stand.

const Saves := preload("res://scripts/named_saves.gd")
const KEY := "decal_sets"
const MAX := 12


static func all() -> Array:
	return Saves.all(KEY, "set").filter(_good)


static func _good(e: Dictionary) -> bool:
	return e["set"] is Dictionary and String(e["set"].get("style", "")) != "" and e["set"].get("marks") is Array


## The sets made on this machine.
static func of_style(style: String) -> Array:
	return all().filter(func(e): return String(e["set"]["style"]) == style)


static func index_of(nm: String) -> int:
	return Saves.index_of(KEY, "set", nm)


static func free_name() -> String:
	return Saves.free_name(KEY, "set", "DECALS")


## The marks kept under nm for this machine, over the set of that name if there is one. False: no room.
static func keep(nm: String, style: String, marks: Array) -> bool:
	var clean := TsfDecals.clean_list(marks)
	for e in clean:
		if String(e["d"]).begins_with("c:"):
			DecalImages.keep(String(e["d"]).substr(2))  # (the player's own image kept, as a livery's is: the file may go)
	return Saves.keep(KEY, "set", nm, {"style": style, "marks": clean}, MAX)


static func remove(nm: String) -> void:
	Saves.remove(KEY, "set", nm)


## A set's marks, checked as anything out of a save is.
static func marks(e: Dictionary) -> Array:
	return TsfDecals.clean_list(e["set"]["marks"])
