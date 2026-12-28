class_name LoungeFollow
extends Node
## "Come with me" (the Developer 2026-10-21: "a system for her to follow you, e.g. if you suggest let's go back to
## your room, she can follow you there and will reside there for a set time (5 to 10 minutes)"; any dating level).
## The partner (Romance: you're dating, any level) gets up from her hub seat and walks behind you, room to room;
## take her into YOUR bedroom (your claimed quarters room) and she stays there, at the desk, for VISIT_MIN..VISIT_MAX
## real minutes, even if you go out again. Then she says she should go and walks back to her seat (LoungeWalk "home").
## "You can head back" in her chat (or a sortie wanting her: picked, out, the briefing) sends her back early.
##
## While she's with you her hub figure is gone (LoungeRoster._wanted skips holds()); this script owns her figure.
## E talks to her (the chat's DATING block says where you are: where_line). Multiplayer: the leader's machine
## decides and broadcasts "follow" {with, slot, mode, room, left}; every machine walks her itself behind that
## player's avatar (others[slot]) or in their room, like LoungeWalk's walkers. (A machine joining mid-visit
## doesn't see her until the next state.) Picked into the primed sortie's WING (a mate seated in the briefing room:
## lounge.gd _seat_mate), she walks to the briefing from where she is: release() hands this figure's place over, so
## there's only ever one of her.

const SPEED := 150.0  # a little quicker than walking pace: she keeps up
const GAP := 52.0  # how far behind you she stays
const VISIT_MIN := 300.0  # seconds in your room (real time)
const VISIT_MAX := 600.0
const DESK_SIT := Vector2(0, 6)  # from the desk's use point (LobbyLayout "DESK") to where she sits (a room with no "chair")
const CHAIR_FORWARD := Vector2(0, 8)  # on the chair's front edge (in front of its back, for the room's depth test)
const CHAIR_FACING := PI  # seated facing south, into the room
const LINES := {
	"start": ["Lead the way.", "Alright. Where to?", "...Sure. I'm with you."],
	"room": ["So this is your room. ...It's tidier than I expected.", "Your room, huh. I'll sit a while.", "Close the door. ...Just for a bit."],
	"leave": ["I should get back before someone notices.", "I'd better go. ...Thanks for this.", "Duty calls. See you out there."],
	"sent": ["Alright. See you later.", "Okay. Don't be a stranger."],
}

var L  # the lounge
var cid := ""  # who (chat id), "" = nobody
var member := {}
var slot := -1  # whose: the leader's slot (Net.my_slot: me)
var mode := ""  # follow | visit
var room := 0  # visit: the bedroom she's in
var left := 0.0  # visit: seconds she still stays
var spr: ChibiSprite
var area := "lounge"
var _path: Array = []
var _repath := 0.0
var _seen_area := ""  # the leader's area last frame (they went through a door: she comes through after them)
var _lag := 0.0  # seconds till she comes through the door after them
var _sent := 0.0  # broadcast the remaining visit time now and then
var visit_len := -1.0  # tests (--follow-visit=<s>): the visit's length instead of VISIT_MIN..MAX


func _init(lounge) -> void:
	L = lounge
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--follow-visit="):
			visit_len = float(a.substr(15))


## The lounge's follow (null outside the lounge: CharChat, Romance.prompt_block run anywhere).
static func current() -> LoungeFollow:
	var tree := Engine.get_main_loop() as SceneTree
	var sc: Node = tree.current_scene if tree != null else null
	if sc == null or not ("follow" in sc):
		return null
	var f = sc.get("follow")
	return f if f is LoungeFollow and is_instance_valid(f) and f.is_inside_tree() else null


## Is this roster member (id) with someone right now? (LoungeRoster keeps their hub figure away.)
func holds(member_id: String) -> bool:
	return cid != "" and String(member.get("id", "")) == member_id


## Mine: is she following / visiting me?
func mine(c: String) -> bool:
	return cid == c and slot == Net.my_slot


## Can she come with me now? "" = yes, else why not: not_dating | busy (with someone already) | away (not in the hub).
func can_start(c: String) -> String:
	if Romance.stage_with(c) != "dating":
		return "not_dating"
	if cid != "":
		return "busy" if cid != c else "already"
	if L.phase == "briefing" or _hub_npc(c).is_empty():
		return "away"
	return ""


## "Come with me" (her chat: CharChat.come_with_me): she gets up and follows me.
func start(c: String) -> bool:
	if can_start(c) != "":
		return false
	_begin(c, Net.my_slot, "follow", 0, 0.0)
	_say(_pick("start"))
	_send()
	print("FOLLOW %s follows %s" % [c, Pilots.me.get("callsign", "?")])
	return true


## "You can head back" (or a sortie needs her): she walks back to her seat.
func send_home(why := "sent") -> void:
	if cid == "":
		return
	if slot == Net.my_slot:
		if why == "sent":
			_say(_pick("sent"))
		_send_state("home")
	print("FOLLOW %s heads back (%s)" % [cid, why])
	_home()


func _begin(c: String, s: int, m: String, r: int, l: float) -> void:
	var n := _hub_npc(c)
	member = n.get("member", {}) if not n.is_empty() else _member(c)
	if member.is_empty():
		return
	cid = c
	slot = s
	mode = m
	room = r
	left = l
	var at := {}
	if not n.is_empty():
		at = L.roster_npcs.take(String(member["id"]))
	spr = ChibiSprite.new(Vector2i(80, 104), ChibiOutfits.dressed(member["look"], member))
	L.world.add_child(spr)
	var nl: Label = L._name_label(PilotGen.display(member) if member.has("zero") else PilotGen.full_name(member), Color(1.0, 0.7, 0.8))
	spr.add_child(nl)
	var b := ChatBubble.new()
	b.name = "Bubble"
	b.position = Vector2(0, -122)
	spr.add_child(b)
	area = String(at.get("area", _leader_area()))
	spr.position = at.get("pos", _leader_pos())
	spr.facing = float(at.get("facing", 0.0))
	spr.chibi.sitting = false
	_seen_area = _leader_area()
	_path = []
	if m == "visit":
		area = "bedroom"
		spr.position = _desk(room)
		spr.chibi.sitting = true
		spr.facing = CHAIR_FACING
		spr.no_room_depth = true
	elif area == "bedroom":
		room = _leader_room()
	spr.set_meta("area", area)
	L.roster_npcs.refresh()


func _home() -> void:
	var id := String(member.get("id", ""))
	var s := spr
	var was := mode
	cid = ""
	mode = ""
	spr = null
	_path = []
	if not is_instance_valid(s):
		L.roster_npcs.refresh()
		return
	# Back to her seat (a LoungeWalk "home" walker, drawn only where you are): out of the room she's in, through
	# the quarters, into the lobby and round the table. The hub figure takes over when she sits down.
	var si: int = L.roster_npcs.hub_seat(member)
	if si < 0:
		s.queue_free()
		L.roster_npcs.refresh()
		return
	if s.no_room_depth:  # (up from the desk chair and away from the desk: the room's depth test again)
		var ref: WeakRef = weakref(s)  # (not the walker: home and freed, or the base left, inside 3.5 s: "Lambda capture at index 0 was freed", list item 76)
		get_tree().create_timer(3.5).timeout.connect(func():
			var s2 = ref.get_ref()
			if s2 != null:
				s2.no_room_depth = false)
	var walk: LoungeWalk = L.walk
	var legs := _legs_out(s)
	var from: Vector2 = legs[-1][1] if not legs.is_empty() else s.position
	legs += walk.to_hub("lounge", from, L.MAPS["lounge"]["seats"][si][0])
	walk.walk(s, area, s.position, legs, id, "home", func():
		s.queue_free()
		L.roster_npcs.refresh(), 1.5 if was == "visit" else 0.0, ["lounge", si])
	L.roster_npcs.refresh()


## Legs from where she is to the lobby (her area's door, the quarters, the lobby's door): [] in the lobby already.
func _legs_out(s: ChibiSprite) -> Array:
	var legs := []
	var a := area
	var p := s.position
	var seen: bool = L.area == a and (a != "bedroom" or L._bed_room == room)  # (in view: she walks to the door; else the bedroom's nav may be another room's)
	if a == "bedroom":
		if seen:
			legs += LoungeWalk.route_legs(L, "bedroom", p, LobbyLayout.door_in("bedroom", "door"))
		var corr := LobbyLayout.room_corridor(maxi(room, 1))  # (the rooms: 09-13 up the stem in QUARTERS B)
		p = LobbyLayout.door_lane(corr, "r%d" % maxi(room, 1), 30.0)
		legs.append([corr, p])
		a = corr
	if a == "quarters_b":  # (down the stem into the dorm corridor)
		legs += LoungeWalk.route_legs(L, a, p, LobbyLayout.door_in(a, "quarters"))
		p = LobbyLayout.door_lane("quarters", "quarters_b", 30.0)
		legs.append(["quarters", p])
		a = "quarters"
	if a == "lounge":
		return legs
	var back := "lounge"  # (the room's door to the lobby: the hub's rooms all open off it)
	if LobbyLayout.door(a, back).is_empty():
		for d in LobbyLayout.data(a).get("doors", []):
			if String(d.get("to", "")) == "lounge":
				back = String(d["id"])
	if LobbyLayout.door(a, back).is_empty():
		legs.append(["lounge", LoungeWalk.HALL_STAIRS])
		return legs
	if seen or a == "quarters":
		legs += LoungeWalk.route_legs(L, a, p, LobbyLayout.door_in(a, back))
	var lane := LobbyLayout.door_lane("lounge", a, 30.0)
	legs.append(["lounge", lane if lane != Vector2.ZERO else LoungeWalk.HALL_STAIRS])
	return legs


## lounge.gd _seat_mate: she's picked into the primed sortie's WING and walks to the briefing from here.
## {area, pos, facing} where she is (her figure's gone: the mate walking in is her now), {} = not with anyone.
func release(member_id: String) -> Dictionary:
	if not holds(member_id) or not is_instance_valid(spr):
		return {}
	var out := {"area": area, "pos": spr.position, "facing": spr.facing}
	if area == "bedroom":  # (the briefing walk starts in the lobby: she's simply out of the quarters, unseen)
		out = {"area": "lounge", "pos": LobbyLayout.door_lane("lounge", "quarters", 30.0), "facing": 0.0}
	elif area != "lounge" and area != "briefing":
		var lane := LobbyLayout.door_lane("lounge", area, 30.0)
		out = {"area": "lounge", "pos": lane if lane != Vector2.ZERO else LoungeWalk.HALL_STAIRS, "facing": 0.0}
	print("FOLLOW %s picked for the sortie: walks to the briefing from %s %s" % [cid, out["area"], out["pos"]])
	spr.queue_free()
	spr = null
	cid = ""
	mode = ""
	_path = []
	return out


## Is she (member id) a mate seated for the primed sortie (lounge.gd mates)?
func _picked(member_id: String) -> bool:
	for s in L.mates:
		if L._mate_id(s) == member_id:
			return true
	return false


func _process(dt: float) -> void:
	if cid == "" or not is_instance_valid(spr):
		return
	if not Romance.alive(cid) or (slot == Net.my_slot and Romance.stage_with(cid) != "dating"):
		send_home("over")  # (it ended, or she's gone)
		return
	if slot == Net.my_slot and (L.phase == "briefing" or PilotGen.out_ids().has(String(member.get("id", ""))) or _picked(String(member.get("id", "")))):
		send_home("sortie")
		return
	if slot != Net.my_slot and slot >= 0 and not L.others.has(slot):
		_home()  # (her leader left the lobby)
		return
	match mode:
		"follow":
			_follow(dt)
		"visit":
			_visit(dt)
	if not is_instance_valid(spr):
		return  # (she headed back)
	spr.set_meta("area", area)
	var here: bool = L.area == area and (area != "bedroom" or L._bed_room == room)
	spr.set_active(here and L.in_view(spr.position))


func _follow(dt: float) -> void:
	var la := _leader_area()
	if la != _seen_area:  # they went through a door: she follows through it a beat later
		_seen_area = la
		_lag = 0.7
	if _lag > 0.0:
		_lag -= dt
		if _lag <= 0.0:
			area = la
			room = _leader_room()
			spr.position = _door_in(_leader_pos())
			_path = []
			print("FOLLOW %s comes through after them: %s%s" % [cid, area, (" %d" % room) if area == "bedroom" else ""])
		return
	if area == "bedroom" and slot == Net.my_slot and _my_room(room):  # into YOUR room: she stays a while
		mode = "visit"
		left = visit_len if visit_len > 0.0 else randf_range(VISIT_MIN, VISIT_MAX)
		_path = LoungeWalk.route(L, "bedroom", spr.position, _desk(room))
		_say(_pick("room"))
		_send()
		print("FOLLOW %s stays in %s's room %d for %.0f s" % [cid, Pilots.me.get("callsign", "?"), room, left])
		return
	var to := _leader_pos()
	var d := spr.position.distance_to(to)
	spr.chibi.sitting = false
	if d <= GAP:
		spr.chibi.move = 0.0
		_path = []
		return
	_repath -= dt
	if _path.is_empty() or _repath <= 0.0:
		_repath = 0.5
		_path = LoungeWalk.route(L, area, spr.position, to)
	_step(dt, SPEED * (1.4 if d > GAP * 4.0 else 1.0), GAP)


func _visit(dt: float) -> void:
	left -= dt
	if not _path.is_empty():
		_step(dt, SPEED, 0.0)
		if _path.is_empty():
			spr.chibi.sitting = true
			spr.facing = CHAIR_FACING  # (turned round in the desk chair, facing the room: the chair back and desk would hide her)
			spr.no_room_depth = true  # (the room's depth picture counts the whole desk + chair as in front of her)
	if slot != Net.my_slot:
		return
	_sent -= dt
	if _sent <= 0.0:
		_sent = 30.0
		_send()
	if left <= 0.0:
		if L.area == "bedroom" and L._bed_room == room:
			_say(_pick("leave"))
		CharMemory.note(cid, "You spent a while with the pilot in their room in the quarters, just the two of you.")
		send_home("time")


## Walk the path (stopping `keep` short of its end), facing the way she goes.
func _step(dt: float, speed: float, keep: float) -> void:
	var step := speed * dt
	while step > 0.0 and not _path.is_empty():
		var p: Vector2 = _path[0]
		if p == LoungeNav.JUMP:  # (a door inside the room: straight through it)
			_path.pop_front()
			if not _path.is_empty():
				spr.position = _path[0]
			continue
		if _path.size() == 1 and keep > 0.0:
			p = p + (spr.position - p).limit_length(keep)
		var d := spr.position.distance_to(p)
		if d <= step:
			spr.position = p
			_path.pop_front()
			step -= d
		else:
			spr.face(p - spr.position)
			spr.position += (p - spr.position) / d * step
			step = 0.0
	spr.chibi.move = 0.0 if _path.is_empty() else 0.8


# --- the leader (me, or another player's avatar) ---

func _leader_pos() -> Vector2:
	if slot == Net.my_slot or not L.others.has(slot):
		return L.pos
	var o: Dictionary = L.others[slot]
	return Vector2(float(o["tx"]), float(o["ty"]))


func _leader_area() -> String:
	if slot == Net.my_slot or not L.others.has(slot):
		return L.area
	return String(L.others[slot]["area"])


func _leader_room() -> int:
	if slot == Net.my_slot or not L.others.has(slot):
		return L._bed_room
	return int(L.others[slot].get("room", 0))


## Is bedroom r the one I claimed? (Pilots.server["rooms"]: {pilot: name, id, state}, Pilots.claim)
func _my_room(r: int) -> bool:
	var st: Dictionary = L._room_state(r)
	return r > 0 and String(st.get("state", "")) == "claimed" and String(st.get("id", "")) == String(Pilots.me.get("id", "x"))


## Where she sits in bedroom r: its desk chair (the hub's eight rooms each have their own: LobbyLayout variants
## "chair"), else just in front of the desk.
func _desk(r: int) -> Vector2:
	var m: Dictionary = L.MAPS["bedroom"]
	var vs: Array = m.get("variants", [])
	var vd: Dictionary = vs[clampi(r - 1, 0, vs.size() - 1)] if not vs.is_empty() else m
	if vd.get("chair", Vector2.ZERO) != Vector2.ZERO:
		return (vd["chair"] as Vector2) + CHAIR_FORWARD
	var d = vd.get("desk")
	return (d as Vector2) + DESK_SIT if d is Vector2 else L.pos + Vector2(40, 0)


## Just inside the door the leader came through (its doorway: a step behind them).
func _door_in(at: Vector2) -> Vector2:
	var best := at + Vector2(0, 30)
	var bd := INF
	for id in L.MAPS[area].get("doors", {}):
		var g = (L.MAPS[area]["doors"][id] as Dictionary).get("gate")
		if g is Rect2 and (g as Rect2).get_center().distance_to(at) < bd:
			bd = (g as Rect2).get_center().distance_to(at)
			best = (g as Rect2).get_center()
	return best if bd < 160.0 else at + Vector2(0, 30)


# --- her figure, lines, chat ---

func _hub_npc(c: String) -> Dictionary:
	for n in L.roster_npcs.npcs:
		if PilotGen.chat_id(n["member"] as Dictionary) == c and is_instance_valid(n["spr"]):
			return n
	return {}


func _member(c: String) -> Dictionary:
	for m in PilotGen.living():
		if PilotGen.chat_id(m) == c:
			return m
	return {}


## One of her lines of a kind (start | room | leave | sent): CharChat's answer to a typed request.
func line(k: String) -> String:
	return _pick(k)


func _pick(k: String) -> String:
	var ls: Array = LINES[k]
	return String(ls[randi() % ls.size()])


func _say(t: String) -> void:
	if is_instance_valid(spr) and spr.has_node("Bubble"):
		(spr.get_node("Bubble") as ChatBubble).say(t)


## E on her while she's with you: her chat.
func add_interactions(cands: Array) -> void:
	if cid == "" or not is_instance_valid(spr) or not spr.visible or L.panel != null:
		return
	var d: float = L.pos.distance_to(spr.position)
	if d < 80.0:
		cands.append([minf(d, 30.0), "E  Talk to %s" % Romance.name_of(cid), func():
			spr.face(L.pos - spr.position)
			L._open_char_chat(cid, "", spr, Callable())])


## For her chat prompt (Romance.prompt_block): where the two of you are right now, or "".
func where_line(c: String) -> String:
	if not mine(c):
		return ""
	if mode == "visit":
		return "- RIGHT NOW: you're in the pilot's own room in the quarters, the two of you alone, door shut, for a little while before you have to get back (about %d minutes). Relaxed, private, a little intimate; fade to black if it heads that way, never explicit." % maxi(1, int(ceil(left / 60.0)))
	return "- RIGHT NOW: you're walking around the base with the pilot; they asked you to come with them. If they suggest going back to their room, you're happy to (just go with them)."


# --- multiplayer ---

func _send() -> void:
	_send_state(mode)


func _send_state(m: String) -> void:
	Net.send_lounge("follow", {"with": cid, "mode": m, "room": room, "left": left})


## lounge.gd _on_msg "follow": another player's partner follows them / visits / heads back.
func on_msg(from: int, d: Dictionary) -> void:
	var c := String(d.get("with", ""))
	var m := String(d.get("mode", ""))
	if m == "home":
		if cid == c and slot == from:
			_home()
		return
	if cid == c and slot == from:
		mode = m
		room = int(d.get("room", 0))
		left = float(d.get("left", 0.0))
		if m == "visit":
			area = "bedroom"
			if _path.is_empty():
				spr.position = _desk(room)
				spr.chibi.sitting = true
				spr.facing = CHAIR_FACING
				spr.no_room_depth = true
		return
	if cid != "":
		return  # (one at a time on this machine)
	_begin(c, from, m, int(d.get("room", 0)), float(d.get("left", 0.0)))


# --- typed requests ---

const ASK := ["come with me", "follow me", "walk with me", "come along", "let's go to my room", "lets go to my room", "come to my room", "back to my room",
	"to my quarters", "come back to my room", "let's go somewhere", "lets go somewhere", "want to come with me", "wanna come with me"]
const DISMISS := ["you can go back", "you can head back", "you can go now", "see you later", "head back now", "go back to your seat"]


## "come with me" / "let's go to my room" typed in her chat: "come"; "you can head back": "go"; else "".
static func detect(text: String) -> String:
	var t := " " + text.to_lower().replace("’", "'") + " "
	for k in DISMISS:
		if t.contains(k):
			return "go"
	for k in ASK:
		if t.contains(k):
			return "come"
	return ""
