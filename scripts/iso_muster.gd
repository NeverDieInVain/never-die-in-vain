class_name IsoMuster
extends RefCounted
## FLIGHT 2 MUSTERS BEFORE IT FLIES (the Developer 2026-11-02: "suddenly a sortie of bots went out, they should have had
## their own little briefing or at least move to the mission room ... then depart"). When flight 2's turn comes up in the
## iso base (FlightTwo.turn_due_at, not ASK ME FIRST: then the board's SEND THEM starts it), or the board sends them,
## the crew FlightTwo.launch would take are taken off the roster's hands and:
##   GATHER  to the briefing room: their lead to the podium, the rest into the front chairs (the PA calls them)
##   BRIEF   the lead's few lines, over their heads
##   GO      out through the hangar way to the hangar, and only then FlightTwo.launch: off the base, airborne
## Not while the player's own sortie has the room (primed, or being briefed): it waits, or stands down and tries again.
## Host / solo only (the roster isn't synced online). The walkers go back to the roster if the launch is held.

const GATHER_MAX := 50.0  # s: the briefing starts by then, whoever's still on the way
const GO_MAX := 60.0  # s: launched by then, at the hangar or not
const LINE_GAP := 4.2
const HANGAR := Vector3(15.5, 0, 11.0)  # the hangar's own metres: by the bay doors (ChibiLobby's hangar spot)
const LINES := ["Listen up, {fl}. Command's handed us a sortie.", "Same drill as ever: we go in, we do the job, and we all come home.",
	"Watch your fuel, watch your wingman, and nobody plays the hero today.", "Wheels up in five. Move it."]

var L  # the iso base (scripts/chibi_lobby.gd)
var phase := ""  # "" / "gather" / "brief" / "go"
var crew: Array = []  # [member Dictionary, IsoWalker or null], the lead first
var _t := 0.0
var _lines: Array = []
var _holds := {}


func _init(lobby) -> void:
	L = lobby


func busy() -> bool:
	return phase != ""


## Is roster member `id` mustering (off the roster's hands)?
func holds(id: String) -> bool:
	return _holds.has(id)


## One of them wanted for the player's own sortie (ChibiLobby._from_other_hands): their walker, no longer the muster's, or null.
func let_go(id: String) -> IsoWalker:
	for c in crew:
		var w = c[1]
		if is_instance_valid(w) and (w as IsoWalker).id == id:
			c[1] = null
			return w
	return null


## The player's own sortie has the briefing room.
func _room_taken() -> bool:
	return L.flow.primed or String(L.flow.phase) != "idle"


## Host / solo, once a second (ChibiLobby._flight2): flight 2's turn is due and nothing's asked first: muster them.
func due() -> bool:
	if busy() or Net.role == "client" or FlightTwo.is_out() or FlightTwo.ask_first() or _room_taken():
		return false
	var t := FlightTwo.turn_due_at()
	if t == INF or FlightTwo.now() < t:
		return false
	return FlightTwo.crew_now(L.mate_ids()).size() >= int(FlightTwo.cfg().get("min_crew", 3))


## Muster flight 2 (their turn, or the board's SEND THEM). Too few at home: FlightTwo.launch's own stand-down.
func start() -> void:
	if busy() or FlightTwo.is_out():
		return
	var ms: Array = FlightTwo.by_seniority(FlightTwo.crew_now(L.mate_ids()))
	if ms.size() < int(FlightTwo.cfg().get("min_crew", 3)) or _room_taken():
		_launch()
		return
	ms = ms.slice(0, int(Recruitment.cfg().get("wing", {}).get("flight2", 4)))
	crew.clear()
	for m in ms:
		var id := String(m["id"])
		_holds[id] = true
		var w: IsoWalker = L.roster.take(id)
		crew.append([m, w])
	var lead: IsoWalker = crew[0][1]
	if lead != null:
		lead.stand_up()
		lead.go(L.nav_path(lead.position, L.K_PODIUM))
	for i in range(1, crew.size()):
		var w: IsoWalker = crew[i][1]
		if w == null:
			continue
		w.stand_up()
		var si: int = L.free_seat(["briefing_v2"])
		if si >= 0:
			L.seat_walker(w, si, true)
		else:
			w.go(L.nav_path(w.position, L.open_spot(L.K_PODIUM + Vector3(i - 2.0, 0, 3.0))))
	L._say("FLIGHT 2", "第2小隊、ブリーフィングルームへ集合。\n%s, to the briefing room." % FlightTwo.flight_name(), 7.0)
	phase = "gather"
	_t = GATHER_MAX
	print("MUSTER %s to the briefing room: %s" % [FlightTwo.flight_name(), ", ".join(ms.map(func(m): return String(m["id"])))])


func update(d: float) -> void:
	if phase == "":
		return
	_t -= d
	if phase != "go" and _room_taken():
		_stand_down()  # (the player's own sortie wants the room: back to it later)
		return
	match phase:
		"gather":
			var there := crew.all(func(c): return c[1] == null or not (c[1] as IsoWalker).walking())
			if there or _t <= 0.0:
				var lead: IsoWalker = crew[0][1]
				if lead != null:
					lead.rotation.y = PI  # (facing the seats)
				phase = "brief"
				_lines = LINES.map(func(l): return String(l).format({"fl": FlightTwo.fl()}))
				_t = 0.6
		"brief":
			if _t > 0.0:
				return
			if _lines.is_empty():
				_depart()
				return
			var lead: IsoWalker = crew[0][1]
			var line := String(_lines.pop_front())
			if lead != null:
				lead.say(line)
			_t = LINE_GAP
		"go":
			var gone := crew.all(func(c): return c[1] == null or not (c[1] as IsoWalker).walking())
			if gone or _t <= 0.0:
				_launch()


func _depart() -> void:
	phase = "go"
	_t = GO_MAX
	var to: Vector3 = L.at_room("hangar", HANGAR)
	for i in crew.size():
		var w: IsoWalker = crew[i][1]
		if w == null:
			continue
		L.free_seat_of(w)
		w.stand_up()
		w.go(L.nav_path(w.position, L.open_spot(to + Vector3(-1.2 * (i % 2), 0, -1.0 * (i / 2)))))


## Off they go: FlightTwo.launch (the record, the ticker, the board), the walkers gone with them.
func _launch() -> void:
	var ev: Dictionary = FlightTwo.launch(L.mate_ids())
	if not ev.is_empty():
		L._flight2_notice(ev)
		if Net.online():
			Net.send_lounge("server", Pilots.server)
	var off := ev.has("launched")
	for c in crew:
		var w: IsoWalker = c[1]
		if w == null or not is_instance_valid(w):
			continue
		if off:
			L.drop_walker(w)
		else:
			L.roster.give_back(w)
	crew.clear()
	_holds.clear()
	phase = ""


## Called off before they went: everyone back to the roster (their turn's still due: they muster again later).
func _stand_down() -> void:
	for c in crew:
		var w: IsoWalker = c[1]
		if w != null and is_instance_valid(w):
			L.roster.give_back(w)
	crew.clear()
	_holds.clear()
	phase = ""
	print("MUSTER stood down (the briefing room's wanted)")
