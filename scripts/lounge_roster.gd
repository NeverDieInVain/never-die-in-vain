class_name LoungeRoster
extends RefCounted
## The base's generated pilots (scripts/pilot_gen.gd) hanging about the lobby: in its free seats or at
## its standing spots under their callsigns, chatting to each other (bubbles, by name), and E to talk
## (the conversation window, their personality: PilotGen.chat_def). Pilots seated in the briefing
## room as the primed sortie's AI wingmates (the lounge's `mates`) aren't in the hub at the same time.
## Zero wing (Kagari, Tsukikage, Hayabusa) are roster members too: together on the table's north side
## while they live (PilotGen: a sortie KIA is for good), E talks to their characters.json persona.
## A story mission's own seating of them (the lounge's WINGMATES, Story Mission 2: canon cast, alive
## or not) takes them out of the hub the same way.
## Newcomers (PilotGen.newcomers: recruits not yet welcomed) aren't in the hub: they sit in the
## briefing room (`brief`) until the next sortie briefing's welcome (docs/pilot_gen.md, three at a time).

## Lobby seats (lounge MAPS["lounge"]["seats"], the H3c plan's: LobbyLayout) clear of Zero wing's ready bench
## and your place on it (seat 3): one at the BETA-BASH table, then the TV sofa and the computer desk, the card
## table's other two chairs last (kept free for players while there are other seats). With
## 8 seats for up to 14 pilots, the rest take a STANDING SPOT (the plan's, with its idle: studying the board,
## at the PEEPMASTER, leaning on a wall, chatting in a group; STANDS), else they're away in another room.
## The ORIGINAL hub (the default lobby: LobbyLayout.variant; its layout file's "roster_seats" / "zero_seats"): round the
## mess table and on the sofa corner, clear of the Hotaru cast's and Zero wing's (the north row, Kagari in the middle),
## as it always was: [3, 10, 12, 16, 5, 9, 4, 8].
static var SEATS: Array = (LobbyLayout.data("lounge").get("roster_seats", [9, 5, 7, 6, 8, 4, 10, 11]) as Array).map(func(i): return int(i))  # (H3c: one pilot at the card table, waiting for a game; its other two chairs last, kept for players)
static var ZERO_SEATS: Dictionary = LobbyLayout.data("lounge").get("zero_seats", {"tsukikage": 0, "kagari": 1, "hayabusa": 2})  # (H3c: the wing's ready bench east of the BRIEFING door, Kagari in the middle; you: 3)
## Standing spot kinds the roster idles at (the pool table's six are for players; the briefing door's two
## stay clear for the wing walking in).
const STAND_KINDS := ["board", "watch", "archive", "peep", "wardrobe", "jukebox", "watch BB", "wall", "chat", "entrance", "office", "recruit"]
const ZERO_COL := Color(1.0, 0.62, 0.55)
## Two pilots' exchanges: {a} says the first line, {b} answers, so a first line names {b} and an answer names {a} (a player
## 2026-12-13: "NPCs become schizo and talk to themselves": one had them the wrong way round).
const BANTER := [
	["{b}, you owe me five yen from the last sortie.", "Put it on my tab, {a}."],
	["Anyone seen my lucky charm? {b}, was it you?", "Check your pockets, {a}."],
	["{b}, you snore. Loud.", "Says the one who talks in their sleep, {a}."],
	["The COFEFE's worse today.", "It's the same COFEFE, {a}."],
	["{b}. If I don't come back, the cards are yours.", "Shut up and deal, {a}."],
	["How many on the wall now?", "...Don't count, {a}."],
	["Next sortie, I'm beating your kill count, {b}.", "You said that last time, {a}."],
	["{b}, fix your harness. It's twisted.", "Thanks, {a}."],
]

var L  # the lounge
var npcs: Array = []  # [{member, spr, bubble, seat, talk_t}]
var _rng := RandomNumberGenerator.new()
var _check_t := 0.0
var _banter_t := 12.0
var _q: Array = []  # [[member id, text]] (who says it, not their place in npcs: that shifts as pilots come and go)
var _say_t := 0.0
var _sig := ""
var brief: Array = []  # newcomers waiting in the briefing room: [{member, spr, bubble, seat, talk_t, area}]
var _bsig := ""
var _seat_of := {}  # member id -> their hub seat (kept while they're away: they come back to it)
var _spot_of := {}  # member id -> their standing spot (no seat for them: LoungeRoster.hub_spot)
var brief_hint := {}  # member id -> a briefing seat to wait in (a newcomer picked, then dropped, stays put)


func _init(lounge) -> void:
	L = lounge
	_rng.randomize()


## Who should be in the hub: living roster members not seated in the briefing room as mates.
func _wanted() -> Array:
	var seated := {}
	for s in L.mates:
		var d: Dictionary = L._mate_def(s)
		if d.has("member"):
			seated[d["member"]["id"]] = true
		else:  # a story's own wing (WINGMATES): Zero wing in the briefing room
			for zid in PilotGen.ZERO:
				if int(PilotGen.ZERO[zid]["slot"]) == s:
					seated["zero:" + zid] = true
	var zero_out := PilotGen.zero_out_with() != ""  # (out with a story that flies them: Story Mission 2)
	var away := PilotGen.out_ids()  # (out on someone else's sortie: its announced WING)
	# (newcomers aren't in the hub yet: they wait in the briefing room for their welcome, _wanted_brief)
	var walk: LoungeWalk = L.walk  # (on their way somewhere: the walker is them till they sit down)
	var fl: LoungeFollow = L.follow  # (with you: "come with me", LoungeFollow owns her figure)
	return PilotGen.living().filter(func(m): return hub_ok(m, seated, away, zero_out) and walk.walking(String(m["id"])).is_empty() and not (fl != null and fl.holds(String(m["id"]))))


## May roster member m be about the base (the old lounge's hub, the iso base's rooms; shared): not seated in the
## briefing room as a wingmate (`seated`), not out on someone's sortie (`away`), not Zero wing out with a story,
## not a newcomer waiting in the briefing room for their welcome.
static func hub_ok(m: Dictionary, seated: Dictionary, away: Dictionary, zero_out: bool) -> bool:
	return not seated.has(m["id"]) and not away.has(String(m["id"])) and not (zero_out and m.has("zero")) and not bool(m.get("new", false))


## Newcomers (PilotGen.newcomers: recruits not yet welcomed) sit in the briefing room, waiting for
## the next sortie briefing, unless the primed sortie already seats them as a wingmate.
func _wanted_brief() -> Array:
	if L.cast != null and L.cast.active:
		return []  # (a story's own flight has the briefing room, FIREFLIES' Hotaru Flight: no strangers waiting in it; the Developer 2026-10-18, "another random pilot is already in there")
	var seated := {}
	for s in L.mates:
		var d: Dictionary = L._mate_def(s)
		if d.has("member"):
			seated[d["member"]["id"]] = true
	var away := PilotGen.out_ids()
	var walk: LoungeWalk = L.walk
	return PilotGen.newcomers().filter(func(m): return not seated.has(m["id"]) and not away.has(String(m["id"])) and walk.walking(String(m["id"])).is_empty())


func update(dt: float) -> void:
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 1.0
		# (the briefing room first: a welcomed newcomer gets up to walk to the hub, and the hub
		# doesn't seat them till they get there)
		var wb := _wanted_brief()
		var bsig := ",".join(wb.map(func(m): return String(m["id"])))
		if bsig != _bsig:
			_bsig = bsig
			_rebuild_brief(wb)
		var want := _wanted()
		var sig := ",".join(want.map(func(m): return String(m["id"])))
		if sig != _sig:
			_sig = sig
			_rebuild(want)
		_settle_brief()
	for n in npcs + brief:
		var spr: ChibiSprite = n["spr"]
		spr.set_active(L.area == String(n.get("area", "lounge")) and L.in_view(spr.position))
		if n["talk_t"] > 0.0:
			n["talk_t"] -= dt
		spr.chibi.talking = n["talk_t"] > 0.0
	_banter(dt)


## Who's in the hub changed: the ones who left go (they walked off: LoungeWalk), the ones who came sit
## down in their own seat. Everyone else stays put (no shuffling round the table in view).
func _rebuild(want: Array) -> void:
	var ids := {}
	for m in want:
		ids[String(m["id"])] = true
	for n in npcs.duplicate():
		if not ids.has(String(n["member"]["id"])) or not is_instance_valid(n["spr"]):
			if is_instance_valid(n["spr"]):
				(n["spr"] as Node).queue_free()
			npcs.erase(n)
	var have := {}
	for n in npcs:
		have[String(n["member"]["id"])] = true
	var seats: Array = L.MAPS["lounge"]["seats"]
	for m in want:
		if have.has(String(m["id"])):
			continue
		var si := hub_seat(m)
		var spot := hub_spot(m) if si < 0 else -1
		if si >= 0:
			_spot_of.erase(String(m["id"]))
		if si < 0 and spot < 0:
			continue  # (no seat, no spot: away in another room)
		var spr := ChibiSprite.new(Vector2i(80, 104), ChibiOutfits.dressed(m["look"], m))  # (in their class's suit)
		L.world.add_child(spr)
		if si >= 0:
			spr.position = seats[si][0]
			spr.facing = seats[si][1]
			spr.chibi.sitting = true
		else:  # standing at their spot, with its idle (facing what they're there for)
			spr.position = L.MAPS["lounge"]["stands"][spot][0]
			spr.facing = spot_facing(spot)
			spr.chibi.sitting = false
			spr.chibi.using = String(L.MAPS["lounge"]["stands"][spot][1]) in ["board", "watch", "archive", "peep", "wardrobe", "jukebox", "recruit"]
		var nl: Label = L._name_label(PilotGen.display(m) if m.has("zero") else PilotGen.full_name(m), ZERO_COL if m.has("zero") else Color(0.7, 0.9, 0.75))
		if m.get("zero", "") == "kagari":
			nl.position.y -= 13.0  # (the north row sits close: the middle name a line up)
		class_tag(nl, m)
		mood_tag(nl, m)
		spr.add_child(nl)
		var b := ChatBubble.new()
		b.position = Vector2(0, -122)
		spr.add_child(b)
		npcs.append({"member": m, "spr": spr, "bubble": b, "seat": si, "spot": spot, "talk_t": 0.0})


## A standing spot for a member with no seat (STAND_KINDS, the plan's standing spots; nobody stands on anybody:
## not one another roster pilot holds, nor where a player or anyone else stands). -1 = none free.
func hub_spot(m: Dictionary) -> int:
	var id := String(m["id"])
	var stands: Array = L.MAPS["lounge"].get("stands", [])
	var mine := int(_spot_of.get(id, -1))
	var held := {}
	for n in npcs:
		if int(n.get("spot", -1)) >= 0 and String(n["member"]["id"]) != id:
			held[int(n["spot"])] = true
	for k in _spot_of:
		if String(k) != id:
			held[int(_spot_of[k])] = true
	var order := range(stands.size())
	if mine >= 0:
		order.erase(mine)
		order.push_front(mine)
	for k in order:
		if held.has(k) or not String(stands[k][1]) in STAND_KINDS:
			continue
		var p: Vector2 = stands[k][0]
		if L.area == "lounge" and L.pos.distance_to(p) < 30.0:
			continue
		if not L._floor_free_in("lounge", p):
			continue  # (a plan spot that isn't on clear floor: reported by the export as a plan issue, never used)
		_spot_of[id] = k
		return k
	return -1


## Which way a roster pilot faces at standing spot k: at a terminal / the board / a machine, towards it; in a
## chat group, towards the others in it; against a wall or by a door, out into the room (south).
func spot_facing(k: int) -> float:
	var stands: Array = L.MAPS["lounge"]["stands"]
	var p: Vector2 = stands[k][0]
	var kind := String(stands[k][1])
	var at := Vector2.INF
	match kind:
		"chat":
			var c := Vector2.ZERO
			var n := 0
			for s in stands:
				if String(s[1]) == "chat":
					c += s[0]
					n += 1
			at = c / maxf(n, 1)
		"watch BB":
			at = L.MAPS["lounge"]["cards"]
		"board", "watch", "archive", "peep", "wardrobe", "jukebox", "recruit":
			var key: String = kind
			var u: Vector2 = L.MAPS["lounge"].get(key, Vector2.INF)
			var r := LobbyLayout.prop("lounge", {"board": "BOARD", "watch": "WATCH", "archive": "ARCHIVE", "peep": "PEEPMASTER", "wardrobe": "WARDROBE", "jukebox": "JUKEBOX", "recruit": "RECRUIT"}[kind])
			at = r.get_center() if r.size != Vector2.ZERO else u
	if at == Vector2.INF or at.distance_to(p) < 1.0:
		return PI
	var d := at - p
	return atan2(-d.x, -d.y)


## A member's hub seat: Zero wing's own on the north row; a roster pilot keeps the one they had
## (coming back from the briefing room or a sortie), else the first free of SEATS. -1 = none free.
func hub_seat(m: Dictionary) -> int:
	var id := String(m["id"])
	if m.has("zero"):  # their own on the north row, unless someone's sitting in it (then the first free one)
		var z := int(ZERO_SEATS.get(String(m["zero"]), -1))
		var zo: String = L.seats.owner("lounge", z)
		if z < 0 or zo == "" or zo == "roster:" + id or zo == "walk:" + id:
			return z
	var mine := int(_seat_of.get(id, -1))
	var taken := {}
	for k in _seat_of.keys():
		if String(k) == id:
			continue
		var o := PilotGen.by_id(String(k))
		if o.is_empty() or String(o.get("status", "")) == "kia":
			_seat_of.erase(k)  # (gone from the roster: their seat's free)
			continue
		taken[int(_seat_of[k])] = true
	var seats: LoungeSeats = L.seats
	var mine_ok: bool = mine >= 0 and not taken.has(mine) and not (seats.taken("lounge", mine, "roster:" + id) and seats.owner("lounge", mine) != "walk:" + id)
	if mine_ok:
		return mine
	for si in SEATS:
		if not taken.has(si) and (not seats.taken("lounge", si, "roster:" + id) or seats.owner("lounge", si) == "walk:" + id):
			_seat_of[id] = si
			return si
	return -1


## The hub figure (or a newcomer's in the briefing room) of member `id` gets up to walk somewhere:
## {area, pos, facing, seat} where it was, and it's gone from here (the walker is them now). {} = not here.
func take(id: String) -> Dictionary:
	for list in [npcs, brief]:
		for n in list:
			if String(n["member"]["id"]) == id and is_instance_valid(n["spr"]):
				var spr: ChibiSprite = n["spr"]
				var out := {"area": String(n.get("area", "lounge")), "pos": spr.position, "facing": spr.facing, "seat": int(n["seat"])}
				spr.queue_free()
				list.erase(n)
				return out
	return {}


## A newcomer's chair in the briefing room let go: welcomed (no longer "new", still on the roster,
## not out on a sortie), they get up and walk to their hub seat (LoungeWalk: the hub figure takes
## over when they sit down). false = not that (gone, away): the caller removes the figure.
func _walk_to_hub(n: Dictionary) -> bool:
	var id := String(n["member"]["id"])
	var m := {}
	for x in PilotGen.living():
		if String(x["id"]) == id:
			m = x
	if m.is_empty() or bool(m.get("new", false)) or PilotGen.out_ids().has(id):
		return false
	var si := hub_seat(m)
	if si < 0:
		return false
	var spr: ChibiSprite = n["spr"]
	for c in spr.get_children():
		if c is Label:
			c.text = PilotGen.full_name(m)
			c.add_theme_color_override("font_color", Color(0.7, 0.9, 0.75))
	var walk: LoungeWalk = L.walk
	walk.walk(spr, "briefing", spr.position, walk.to_hub("briefing", spr.position, L.MAPS["lounge"]["seats"][si][0]), id, "home", func():
		spr.queue_free()
		refresh(), 0.6, ["lounge", si])
	return true


## Check now (a walker sat down, or someone got up), not at the next 1 s tick.
func refresh() -> void:
	_check_t = 0.0


## The mood words again, from the current record (a client took the host's: the moods moved).
func refresh_moods() -> void:
	for n in npcs:
		var m := PilotGen.by_id(String(n["member"]["id"]))
		if m.is_empty():
			continue
		for nl in (n["spr"] as Node).get_children():
			if nl is Label and nl.has_node("class_tag"):
				var old := nl.get_node_or_null("mood_tag")
				if old != null:
					old.free()
				mood_tag(nl, m)


## The newcomers in the briefing room: the back row first (humans sit up front), clear of the
## seated wingmates and anyone sitting there.
func _rebuild_brief(want: Array) -> void:
	var ids := {}
	for m in want:
		ids[String(m["id"])] = true
	for n in brief.duplicate():
		if not ids.has(String(n["member"]["id"])) or not is_instance_valid(n["spr"]):
			brief.erase(n)
			if is_instance_valid(n["spr"]) and not _walk_to_hub(n):
				(n["spr"] as Node).queue_free()
	var seats: Array = L.MAPS["briefing"]["seats"]
	var used := {}
	for n in brief:
		used[int(n["seat"])] = true
	for m in want:
		if brief.any(func(n): return String(n["member"]["id"]) == String(m["id"])):
			continue
		var si := _brief_chair(String(m["id"]), used)
		var spr := ChibiSprite.new(Vector2i(80, 104), ChibiOutfits.dressed(m["look"], m))  # (in their class's suit)
		L.world.add_child(spr)
		if si >= 0:
			used[si] = true
			spr.position = seats[si][0]
			spr.facing = seats[si][1]
			spr.chibi.sitting = true
		else:  # no chair left (a story's own flight in them): standing at the back, waiting
			spr.position = L.brief_stand_spot(Vector2(-999, -999), _stand_claims(null))
			spr.facing = 0.0
		var lead_in := m.get("transfer") is Dictionary and bool(m["transfer"].get("lead", false))  # (THE FLIGHT LEAD: a transfer-in veteran)
		var nn: Label = L._name_label(("NEW FLIGHT LEAD: " if lead_in else "NEW: ") + PilotGen.full_name(m), Color(1.0, 0.8, 0.45))
		class_tag(nn, m)
		spr.add_child(nn)
		var b := ChatBubble.new()
		b.position = Vector2(0, -122)
		spr.add_child(b)
		brief.append({"member": m, "spr": spr, "bubble": b, "seat": si, "talk_t": 0.0, "area": "briefing"})
	if not want.is_empty():
		print("ROSTER newcomers in the briefing room: %s" % str(brief.map(func(n): return "%s@%d" % [n["member"]["callsign"], n["seat"]])))


## A briefing chair a newcomer may wait in: no human in it, no AI wingmate, none of Hotaru Flight
## (LoungeCast: the story's own flight sits first), no other newcomer (used). Their hint first
## (a newcomer picked, then dropped, stays put), then the back row first. -1 = none: they stand.
func _brief_chair(id: String, used: Dictionary) -> int:
	var seats: Array = L.MAPS["briefing"]["seats"]
	var ok := func(i: int) -> bool:
		return i >= 0 and not used.has(i) and not L._mate_seat(i) and not L.brief_human_seat(i) and not L.cast.holds_seat(i)
	var hint := int(brief_hint.get(id, -1))
	if ok.call(hint):
		return hint
	for i in range(seats.size() - 1, -1, -1):
		if ok.call(i):
			return i
	return -1


func _stand_claims(except) -> Array:
	var out := []
	for n in brief:
		if n != except and int(n["seat"]) < 0 and is_instance_valid(n["spr"]):
			out.append((n["spr"] as Node2D).position)
	return out


## The newcomers waiting in the briefing room give way: one whose chair someone else now has
## (a human sat in it, an AI wingmate, Hotaru Flight for their story) moves to another free chair
## or stands at the back; one standing sits again once a chair is free. (Snapped: they're waiting.)
func _settle_brief() -> void:
	var seats: Array = L.MAPS["briefing"]["seats"]
	for n in brief:
		if String(n.get("area", "briefing")) != "briefing" or not is_instance_valid(n["spr"]):
			continue
		var si := int(n["seat"])
		var used := {}
		for o in brief:
			if o != n and int(o["seat"]) >= 0:
				used[int(o["seat"])] = true
		if si >= 0 and not used.has(si) and not L._mate_seat(si) and not L.brief_human_seat(si) and not L.cast.holds_seat(si):
			continue  # (their chair is still theirs)
		var to := _brief_chair(String(n["member"]["id"]), used)
		if to == si:
			continue
		var spr: ChibiSprite = n["spr"]
		if si >= 0 and to < 0:
			brief_hint[String(n["member"]["id"])] = si  # (back to it when it's free)
		if to < 0 and si < 0:
			continue  # (standing already, still no chair)
		n["seat"] = to
		if to >= 0:
			spr.position = seats[to][0]
			spr.facing = seats[to][1]
			spr.chibi.sitting = true
		else:
			spr.chibi.sitting = false
			spr.position = L.brief_stand_spot(spr.position, _stand_claims(n))
			spr.facing = 0.0
		print("ROSTER newcomer %s: %s" % [n["member"].get("callsign", "?"), ("to chair %d" % to) if to >= 0 else "stands at %s (no chair free)" % spr.position])


func seat_taken(area: String, i: int) -> bool:
	for n in (npcs if area == "lounge" else (brief if area == "briefing" else [])):
		if int(n["seat"]) == i:
			return true
	return false


func _banter(dt: float) -> void:
	if not _q.is_empty():
		_say_t -= dt
		if _say_t <= 0.0:
			var it: Array = _q.pop_front()
			var who := npcs.filter(func(n): return String(n["member"]["id"]) == String(it[0]))
			if who.is_empty():
				_q.clear()  # (they left before their line: the exchange ends there)
				return
			_say(who[0], it[1])
			_say_t = 2.8 + String(it[1]).length() * 0.04
		return
	_banter_t -= dt
	if _banter_t > 0.0 or npcs.size() < 2 or L.area != "lounge" or L.panel != null:
		return
	_banter_t = _rng.randf_range(14.0, 26.0)
	var moody := []  # (scripts/pilot_mood.gd: a pilot who isn't themselves says a line of their own now and then)
	var easy := []
	for i in npcs.size():
		var cur := PilotGen.by_id(String(npcs[i]["member"]["id"]))  # (the current record's: a client's copy is replaced on each sync)
		var lab := String(PilotMood.state(cur if not cur.is_empty() else npcs[i]["member"])["label"])
		if lab != "":
			moody.append(i)
		if not lab in ["grieving", "haunted"]:
			easy.append(i)
	if not moody.is_empty() and _rng.randf() < 0.35:
		var mi: int = moody[_rng.randi() % moody.size()]
		if L.pos.distance_to((npcs[mi]["spr"] as Node2D).position) <= 650.0:
			var ml := PilotMood.canned_line(PilotGen.chat_id(npcs[mi]["member"]), _rng)
			var said := ml.get_slice("] ", 1) if ml.begins_with("[") else ml
			if said != "" and not said.contains("{"):
				_q.append([String(npcs[mi]["member"]["id"]), said])
				_say_t = 0.0
		return
	if easy.size() < 2:
		return  # (the grieving keep out of the banter)
	var a: int = easy[_rng.randi() % easy.size()]
	var b: int = easy[(easy.find(a) + 1 + _rng.randi() % (easy.size() - 1)) % easy.size()]
	if L.pos.distance_to((npcs[a]["spr"] as Node2D).position) > 650.0:
		return
	var ex: Array = BANTER[_rng.randi() % BANTER.size()]
	if FlightTwo.is_out() and _rng.randf() < 0.4:  # (THE TWO-FLIGHT WING: flight 2 is out, and the lounge knows it)
		var tk: Array = Recruitment.cfg().get("talk", {}).get("out", [])
		if not tk.is_empty():
			ex = (tk[_rng.randi() % tk.size()] as Array).map(func(x): return String(x).replace("{fl}", FlightTwo.fl()))
	var na := PilotGen.display(npcs[a]["member"])
	var nb := PilotGen.display(npcs[b]["member"])
	_q.append([String(npcs[a]["member"]["id"]), String(ex[0]).format({"a": na, "b": nb})])
	_q.append([String(npcs[b]["member"]["id"]), String(ex[1]).format({"a": na, "b": nb})])
	_say_t = 0.0


func _say(n: Dictionary, text: String) -> void:
	(n["bubble"] as ChatBubble).say(text)
	n["talk_t"] = 1.6 + text.length() * 0.03


## E prompts (the lounge's _interactions).
func add_interactions(cands: Array) -> void:
	if L.area != "lounge" or L.phase == "briefing":
		return
	for n in npcs:
		var d: float = L.pos.distance_to((n["spr"] as Node2D).position)
		if d < 80.0:
			cands.append([minf(d, 30.0), "E  Talk to %s" % PilotGen.display(n["member"]), _talk.bind(n)])


func _talk(n: Dictionary) -> void:
	var m: Dictionary = n["member"]
	var cid := PilotGen.chat_id(m)
	var def: Dictionary = PilotGen.chat_def(cid) if not m.has("zero") else (CharChat.data().get("characters", {}) as Dictionary).get(cid, {})
	var greet: Array = def.get("greet", def.get("canned", ["..."]))
	if m.has("zero"):
		greet = PilotMood.greet_lines(cid, greet)  # (Zero wing: their characters.json greetings, unless they're grieving: scripts/pilot_mood.gd)
	var line := CharChat.pick_line(greet, L.primed)  # (unprimed: the sortie only now and then: CharChat.IMMINENT)
	_say(n, line)
	(n["spr"] as ChibiSprite).face(L.pos - (n["spr"] as Node2D).position)
	L._open_char_chat(cid, line, n["spr"], func(secs: float): n["talk_t"] = secs)


## Tests: the hub's pilots ([callsign, seat]).
func roll() -> Array:
	return npcs.map(func(n): return [n["member"]["callsign"], n["seat"]])


# --- test: -- --lounge-test-roster=<dir> (test saves): the roster in the hub, a chat with one of them,
# then LASERJAGD primed (the duty three seated in the briefing room under their callsigns) ---

func test_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var put := func(p: Vector2): L.pos = p; L.me.position = p
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		L._pick_mission("hunt_laser")
		put.call(Vector2(1225, 600)))
	at.call(1.6, func():
		print("ROSTER TEST living: ", PilotGen.living().map(func(m): return PilotGen.full_name(m)))
		print("ROSTER TEST hub: ", roll())
		L._shot("roster_hub"))
	at.call(0.2, func():
		if not npcs.is_empty():
			put.call((npcs[0]["spr"] as Node2D).position + Vector2(0, -60))
			_talk(npcs[0]))
	at.call(1.2, func(): L._shot("roster_chat"); print("ROSTER TEST chat open: ", L.panel is CharChat); L._close_panel())
	at.call(0.2, func(): L._host_prime(true))
	at.call(0.4, func():
		for sl in L.mates:
			print("ROSTER TEST mate slot %d: %s" % [sl, L._mate_def(sl)["name"]])
		L._go_area("briefing", L.MAPS["briefing"]["seats"][0][0]))
	at.call(1.0, func(): L._shot("roster_briefing"))
	at.call(0.3, func(): L._open_board())
	at.call(0.4, func(): L._shot("roster_board"); L._close_panel())
	at.call(0.3, func(): L._open_hall())
	at.call(0.4, func(): L._shot("roster_hall"); L._close_panel())
	at.call(0.3, func(): L.get_tree().quit())
	return s


## A roster pilot's MOOD under their name label (scripts/pilot_mood.gd), only when they're not their usual
## self: GRIEVING, LOW, SHAKEN, UP, HAPPY..., small and in the mood's muted colour.
static func mood_tag(nl: Label, m: Dictionary) -> void:
	var st := PilotMood.state(m)
	if String(st["label"]) == "":
		return
	var l := Label.new()
	l.name = "mood_tag"
	l.text = String(st["word"])
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color.html(String(st["colour"])) if String(st["colour"]) != "" else Color(0.75, 0.8, 0.9))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(nl.size.x, 11)
	l.position = Vector2(0, nl.size.y + 1)
	nl.add_child(l)


## PILOT CLASS over a roster pilot's name label (scripts/pilot_ranks.gd): a small badge in its colour.
static func class_tag(nl: Label, m: Dictionary) -> void:
	var c := PilotRanks.of(m)
	var l := Label.new()
	l.name = "class_tag"
	l.text = PilotRanks.name(c)
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", PilotRanks.colour(c))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(nl.size.x, 11)
	l.position = Vector2(0, -10)
	nl.add_child(l)
