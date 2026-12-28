class_name IsoFollow
extends LoungeFollow
## "Come with me" in the iso base (the lounge port, phase 7: docs/lobby_iso_port_plan.md): the old lounge's follow
## (LoungeFollow: its lines, its rules, CharChat's "Come with me" / "You can head back" and the typed requests reach it
## through LoungeFollow.current()), walking the iso base instead. Your partner (dating, any level) gets up from where
## she's sitting and walks behind you, round the furniture and through the doors; into YOUR bedroom (IsoQuarters) and
## she sits at your desk a while (VISIT_MIN..VISIT_MAX real minutes), even if you go out again, then says she should go
## and walks back to a seat about the base. "You can head back", or her being picked for the sortie's WING, ends it
## early. Online (IsoNet), the old lounge's "follow" message: everyone sees her walk behind you, sit in your room, go
## home; another pilot's partner follows their walker here the same way (one at a time on each machine).

const KEEP := 1.1  # m behind her
var walker: IsoWalker
var _visit_seat := -1


func _init(lobby) -> void:
	super(lobby)
	name = "IsoFollow"


func can_start(c: String) -> String:
	if Romance.stage_with(c) != "dating":
		return "not_dating"
	if cid != "":
		return "busy" if cid != c or slot != Net.my_slot else "already"
	if L.flow.phase == "briefing" or _about(c) == null:
		return "away"
	return ""


func start(c: String) -> bool:
	if can_start(c) != "":
		return false
	var w := _about(c)
	member = w.get_meta("member", {})
	if w == _with_romance(c):  # (she's here already, over from an approach: IsoRomance lets her go to you)
		walker = w
		L.romance._w = null
		L.romance._her = null
		L.romance._walk_t = -1.0
	else:
		walker = L.roster.take(String(member["id"]))
	cid = c
	slot = Net.my_slot
	mode = "follow"
	left = 0.0
	_repath = 0.0
	walker.stand_up()
	walker.say(_pick("start"))
	_send_state("follow")
	print("FOLLOW %s follows %s" % [c, Pilots.me.get("callsign", "?")])
	return true


func send_home(why := "sent") -> void:
	if cid == "":
		return
	if slot == Net.my_slot:
		if why == "sent":
			walker.say(_pick("sent"))
		elif why == "leave":
			walker.say(_pick("leave"))
		_send_state("home")
	print("FOLLOW %s heads back (%s)" % [cid, why])
	var w := walker
	_end()
	L.roster.give_back(w)


## Picked into the sortie's WING: her walker handed over (the wingmates' walk to the briefing room takes it).
func release_walker(member_id: String) -> IsoWalker:
	if not holds(member_id):
		return null
	var w := walker
	_end()
	return w


func _end() -> void:
	if is_instance_valid(walker):
		walker.speed = IsoWalker.SPEED
	if _visit_seat >= 0:
		L._seat_owner.erase(_visit_seat)
	_visit_seat = -1
	cid = ""
	member = {}
	mode = ""
	walker = null


## The roster pilot whose chat id is c, about the base (sat or standing), or null.
func _about(c: String) -> IsoWalker:
	for w: IsoWalker in L.roster.npcs.values():
		if PilotGen.chat_id(w.get_meta("member", {})) == c:
			return w
	var h := _with_romance(c)  # (came over to you: IsoRomance has her walker out of the roster)
	return h


## Her walker if she came over to you (an approach, her answer): IsoRomance holds it, out of the roster.
func _with_romance(c: String) -> IsoWalker:
	var r = L.romance
	if r == null or r._w == null or not is_instance_valid(r._w) or r._own:
		return null
	return r._w if PilotGen.chat_id(r._w.get_meta("member", {})) == c else null


func _process(dt: float) -> void:
	if cid == "" or not is_instance_valid(walker):
		return
	var o: Dictionary = {} if slot == Net.my_slot or L.net == null else L.net.others.get(slot, {})
	if slot != Net.my_slot and (o.is_empty() or bool(o["away"])):
		send_home("gone")  # (their leader left the lobby, or flew)
		return
	if mode == "follow":
		_repath -= dt
		var her: Vector3 = L.her.position if o.is_empty() else (o["w"] as IsoWalker).position
		var mine: int = L.quarters._mine if L.quarters != null else 0
		if o.is_empty() and mine != 0 and L.quarters.room_here() == mine and L.room_of(walker.position) == L.quarters.bedrooms[mine]:
			_start_visit(mine)
			return
		if _repath <= 0.0:
			_repath = 0.5
			var off: Vector3 = walker.position - her
			off.y = 0.0
			walker.speed = 2.6 if off.length() > 3.5 else IsoWalker.SPEED  # (dropped behind: she hurries)
			if off.length() > KEEP * 1.6 or walker.path.is_empty() and off.length() > KEEP * 1.2:
				var to := her + (off.normalized() if off.length() > 0.01 else Vector3(0, 0, 1)) * KEEP
				walker.go(L.nav_path(walker.position, to))
	elif mode == "visit":
		left -= dt
		if left <= 0.0 and slot == Net.my_slot:  # (another pilot's visitor: their machine says when she goes)
			send_home("leave")


## In your room: she sits on your bed a while (never at your desk: the Developer 2026-11-01 "make them only sit on the
## bed, not at the players desk"), on a side of it facing into the room, never towards a wall (L.seat_faces_wall);
## the bed put away or no such place free, she stands.
func _start_visit(k: int) -> void:
	mode = "visit"
	room = k
	left = visit_len if visit_len > 0.0 else randf_range(VISIT_MIN, VISIT_MAX)
	var ir: IsoRoom = L.quarters.bedrooms[k]
	_visit_seat = -1
	for i in L._seats.size():
		if L._seats[i][2] == ir and not L._seat_owner.has(i) and i != L.seat and L._seats[i][3] != null \
				and String((L._seats[i][3] as Node).get_meta("item", "")) == "bed" and not L.seat_faces_wall(i):
			_visit_seat = i
			break
	if _visit_seat >= 0:
		L.seat_walker(walker, _visit_seat, true)
	if slot == Net.my_slot:
		walker.say(_pick("room"))
		_send_state("visit")
	print("FOLLOW %s visits quarters %02d for %.0f s" % [cid, k, left])


## IsoNet "follow": another pilot's partner follows them ("follow"), sits in their room ("visit") or goes home.
func on_msg(from: int, d: Dictionary) -> void:
	var c := String(d.get("with", ""))
	var m := String(d.get("mode", ""))
	if cid == c and slot == from:
		if m == "home":
			send_home("theirs")
		elif m == "visit" and mode != "visit":
			left = float(d.get("left", 0.0))
			_start_visit(int(d.get("room", 0)))
		return
	if m == "home" or cid != "" or not L.quarters.bedrooms.has(int(d.get("room", 1)) if m == "visit" else 1):
		return  # (one at a time on this machine)
	var w := _about(c)
	if w == null:
		return
	member = w.get_meta("member", {})
	walker = L.roster.take(String(member["id"]))
	cid = c
	slot = from
	mode = "follow"
	_repath = 0.0
	walker.stand_up()
	print("FOLLOW %s follows slot %d (%s)" % [c, from, m])
	if m == "visit":
		left = float(d.get("left", 0.0))
		_start_visit(int(d.get("room", 0)))


func where_line(_c: String) -> String:
	return "in your room" if mode == "visit" else "walking with you"
