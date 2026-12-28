class_name LoungeSeats
extends RefCounted
## Who is in (or on the way to) each seat of the lounge, so nobody ever sits on anybody: one answer
## for the player's E prompt, the AI wingmates, the roster pilots, the newcomers, the Hotaru cast and
## the other pilots online. A seat's owner is worked out from who sits there now (never stale):
##
##   "me"            you (lounge.gd sitting)
##   "slot:N"        another pilot online, by the seat in their state
##   "mate:S"        the primed sortie's AI wingmate of slot S (seated, or walking to that chair)
##   "cast:ID"       the Hotaru cast (LoungeCast: their chair, or the one they're walking to)
##   "roster:ID"     a roster pilot in the hub (LoungeRoster.npcs)
##   "new:ID"        a newcomer waiting in the briefing room (LoungeRoster.brief)
##   "walk:ID"       anyone walking to a seat (LoungeWalk: its "seat")
##   claims          anything else that holds one (claim / release): the BETA-BASH table, tests
##
## Seats are [area, index] into MAPS[area]["seats"].

var L  # the lounge
var _claims := {}  # "area:i" -> owner


func _init(lounge) -> void:
	L = lounge


func claim(area: String, i: int, who: String) -> bool:
	var o := owner(area, i)
	if o != "" and o != who:
		return false
	_claims["%s:%d" % [area, i]] = who
	return true


func release(who: String) -> void:
	for k in _claims.keys():
		if _claims[k] == who:
			_claims.erase(k)


## Who has seat i of area ("" = free).
func owner(area: String, i: int) -> String:
	if i < 0:
		return ""
	var c: String = _claims.get("%s:%d" % [area, i], "")
	if c != "":
		return c
	if L.sitting == i and L.area == area:
		return "me"
	for slot in L.others:
		var o: Dictionary = L.others[slot]
		if int(o["sitting"]) == i and o["area"] == area and not o.get("away", false):
			return "slot:%d" % slot
	if area == "briefing":
		for s in L.mates:
			if int(L.mates[s].get_meta("seat", -1)) == i:
				return "mate:%d" % s
	if L.cast.active:  # (as LoungeCast.seat_taken: a briefing chair from when they pick it, a hub chair while in it)
		for n in L.cast.npcs:
			if L.cast._stood_in(n):
				continue
			if area == "briefing" and int(n["seat"]) == i:
				return "cast:" + String(n["def"]["id"])
			if area == "lounge" and n["mode"] == "sit" and n["area"] == "lounge" and int(n["def"].get("seat", -1)) == i:
				return "cast:" + String(n["def"]["id"])
	for n in (L.roster_npcs.npcs if area == "lounge" else (L.roster_npcs.brief if area == "briefing" else [])):
		if int(n["seat"]) == i:
			return ("new:" if area == "briefing" else "roster:") + String(n["member"]["id"])
	for w in L.walk.walkers:
		var st = w.get("seat")
		if st is Array and st.size() == 2 and String(st[0]) == area and int(st[1]) == i:
			return "walk:" + String(w["id"])
	return ""


## Is seat i of area someone else's (not `who`'s)?
func taken(area: String, i: int, who := "") -> bool:
	var o := owner(area, i)
	return o != "" and o != who


## The first free seat of `order` (indices), or -1.
func first_free(area: String, order: Array, who := "") -> int:
	for i in order:
		if not taken(area, int(i), who):
			return int(i)
	return -1


## Every pilot drawn seated in this area: [what, position] (the audit's list).
func seated_figures(area: String) -> Array:
	var out := []
	if L.sitting >= 0 and L.area == area and L.me.visible:
		out.append(["me", L.pos])
	for slot in L.others:
		var o: Dictionary = L.others[slot]
		if o["area"] == area and int(o["sitting"]) >= 0 and int(o["sitting"]) < 1000 and (o["spr"] as Node2D).visible:
			out.append(["slot:%d" % slot, (o["spr"] as Node2D).position])
	for s in L.mates:
		var spr: ChibiSprite = L.mates[s]
		if is_instance_valid(spr) and String(spr.get_meta("area", "briefing")) == area and spr.chibi.sitting:
			out.append(["mate:%d" % s, spr.position])
	if L.cast.active:
		for n in L.cast.npcs:
			if n["area"] == area and (n["spr"] as ChibiSprite).chibi.sitting:
				out.append(["cast:" + String(n["def"]["id"]), n["pos"]])
	for n in L.roster_npcs.npcs:
		if area == "lounge" and is_instance_valid(n["spr"]):
			out.append(["roster:" + String(n["member"]["id"]), (n["spr"] as Node2D).position])
	for n in L.roster_npcs.brief:
		if area == "briefing" and is_instance_valid(n["spr"]):
			out.append(["new:" + String(n["member"]["id"]), (n["spr"] as Node2D).position])
	if L.captain.area == area and L.captain.spr.chibi.sitting:
		out.append(["captain", L.captain.pos])
	return out


## Two pilots drawn in one seat (closer than half a seat apart), or a seated pilot not on any seat:
## [] when all is well. The seat tests call it every half second.
func audit(area: String) -> Array:
	var bad := []
	var f := seated_figures(area)
	var seats: Array = L.MAPS[area].get("seats", [])
	for a in f.size():
		for b in range(a + 1, f.size()):
			if (f[a][1] as Vector2).distance_to(f[b][1]) < 24.0:
				bad.append("%s and %s both at %s" % [f[a][0], f[b][0], f[a][1]])
	return bad
