extends RefCounted
## WHAT A MISSION MAKER'S OWN TSFs FLY AND HOW MUCH THEY TAKE (moistbobo 2026-12-27: "let flights placed in mission builder (friendly and
## hostile) use custom loadouts", "an essential flag for some NPCs ... or at least be able to modify their stats"): four optional
## fields of a placed "flight" and "enemy_tsf" (placements.gd), the same for every TSF of the group:
##   "class":     how good they are (TSF_CLASSES). A flight's left out: its usual mix (OpFlights.CLASSES).
##   "loadout":   a named loadout's key (data/loadouts.json, a mod's too), or a fit of the maker's own: the weapon fields of a livery
##                (FIT_KEYS, as the hangar saves them). Left out: as before. One this PC doesn't know (a mod that isn't on): as before.
##   "armour":    ARMOUR: a hit takes 1 / armour of what it would (Wingman.hurt_k). What kills outright still does: a Laser-class's beam,
##                a Destroyer-class running it over, being pulled down and eaten.
##   "essential": true: never lost (Wingman.undying, the MERC ACE's rules: hurt, knocked flat, up again, fights on).
## The fit is on every machine (it's in the mission, so a guest's puppets carry it too); the rest is the host's alone.
const FIELDS := ["class", "loadout", "armour", "essential"]
const ARMOUR := [0.25, 10.0]
const ARMOURS := [0.5, 1.0, 1.5, 2.0, 3.0, 5.0]  # (the builder's steps)
const FIT_KEYS := ["pintle", "shield", "shield_side", "shield_kind", "hand_sword", "hand_empty", "rifle", "rifle_l", "pylon_guns", "rack", "aux_pylons"]


## "" or what's wrong with these fields of an item.
static func check(it: Dictionary) -> String:
	if it.has("loadout"):
		var lo = it["loadout"]
		if lo is String:
			if lo == "" or lo.length() > 60:
				return "\"loadout\" is a loadout's name (%s) or a fit of your own" % ", ".join(PackedStringArray(names()))
		elif lo is Dictionary:
			for k in lo:
				if not k in FIT_KEYS:
					return "a loadout has no \"%s\" (%s)" % [str(k).left(40), ", ".join(FIT_KEYS)]
			if JSON.stringify(lo).length() > 1000:
				return "\"loadout\" is too long"
		else:
			return "\"loadout\" is a loadout's name or a fit of your own"
	if it.has("armour") and not ((it["armour"] is float or it["armour"] is int) and float(it["armour"]) >= ARMOUR[0] and float(it["armour"]) <= ARMOUR[1]):
		return "\"armour\" is a number from %s to %s (1: as usual)" % ARMOUR
	if it.has("essential") and not it["essential"] is bool:
		return "\"essential\" is true or false"
	return ""


## The placed item's fields into the mission's own entry for it.
static func copy(it: Dictionary, to: Dictionary) -> void:
	for k in FIELDS:
		if it.has(k):
			to[k] = it[k].duplicate(true) if it[k] is Dictionary else it[k]


## The named loadouts, the game's and the mods', in the hangar's order.
static func names() -> Array:
	return (Livery.loadouts().get("order", []) as Array).filter(func(k): return not Livery.loadout(String(k)).is_empty())


static func known(lo) -> bool:
	return lo is Dictionary or (lo is String and not Livery.loadout(lo).is_empty())


## liv with the group's loadout on; liv as it was without one, or with one that isn't here.
static func fitted(liv: Dictionary, e: Dictionary) -> Dictionary:
	var lo = e.get("loadout")
	if lo is String and lo != "":
		return Livery.with_loadout(liv, lo)
	if lo is Dictionary:
		return Livery.apply_loadout(liv, own(lo))
	return liv


## A fit out of a livery (the pilot's own, for the builder): its weapon fields alone, no paint. Cleaned.
static func own(liv: Dictionary) -> Dictionary:
	var l := Livery.normalize(liv)
	var out := {}
	for k in FIT_KEYS:
		if l.has(k):
			out[k] = l[k]
	return out


## Is there anything in it to fight with?
static func armed(lo) -> bool:
	if not lo is Dictionary:
		return true
	var l := Livery.normalize(lo)
	return Livery.hand_of(l, 0) in ["gun", "sword"] or Livery.hand_of(l, 1) in ["gun", "sword"] or String(l["pintle"]) != "bare"


## Host: how much one of them takes. (Its class is set by whoever makes it.)
static func toughen(wm, e: Dictionary) -> void:
	wm.hurt_k = 1.0 / clampf(float(e.get("armour", 1.0)), ARMOUR[0], ARMOUR[1])
	wm.undying = bool(e.get("essential", false))


# --- the builder's words ---

static func say(lo) -> String:
	if lo is Dictionary:
		return "YOUR OWN"
	if lo is String and lo != "":
		return String(Livery.loadout(lo).get("name", lo)).to_upper()
	return "STANDARD"


## What LOADOUT's < and > go to: standard, each named one, the pilot's own as it is now. null: standard.
static func step(lo, dir: int, mine: Dictionary):
	var all: Array = [null] + names() + [own(mine)]
	var at := all.size() - 1 if lo is Dictionary else maxi(all.find(lo), 0)
	return all[posmod(at + dir, all.size())]


static func armour_step(v: float, dir: int):
	var at := 0
	for i in ARMOURS.size():
		if absf(ARMOURS[i] - v) < absf(ARMOURS[at] - v):
			at = i
	var to: float = ARMOURS[clampi(at + dir, 0, ARMOURS.size() - 1)]
	return null if to == 1.0 else to
