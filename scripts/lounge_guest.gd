class_name LoungeGuest
extends RefCounted
## A guest briefer in the briefing room: when the primed mission's "briefer" is someone from outside
## the lounge (Col. Kuze, portrait "hq": the modular LASERJAGD sorties), he comes in through the
## briefing room door and takes the podium behind the lectern (BriefingScreen.podium_front hides
## his legs), and Captain Kurenai stands aside by the flag (LoungeCast's spot, as for Tachibana).
## He talks (Chibi.talking: the officer's gesture and head bob) while his own lines play; the
## newcomers' welcome before a sortie briefing is Kurenai's, from her spot beside the flag, with the
## Colonel silent at the podium until she's done (BriefingScreen._room / lounge._briefing).
## Stood down: he walks back out (or, nobody in the room to see it, is just gone).
## Multiplayer: local and deterministic from the synced prime (the mission and its compiled
## briefer), like the captain's walk: every client in the briefing room sees him; nothing new on
## the wire.

const SPEED := 115.0  # px/s: measured, unhurried
static var DOOR: Array = LobbyLayout.pts("briefing", "brief_in", [Vector2(765, 925), Vector2(765, 860)])  # the briefing room's door (LoungeCast.BRIEF_IN)
static var PODIUM: Vector2 = LoungeCaptain.PODIUM
## The guests: a mission briefer's "portrait" id -> name plate and look. Kuze in service dress for a
## briefing (the funeral's face and grey crop, bareheaded indoors: head_row "kuze"; the ribbons and
## buttons, no aiguillette, medals or white gloves: look "service", see Chibi._dress).
const GUESTS := {
	"hq": {"name": "COL. KUZE", "look": {"head": "human", "head_row": "kuze", "hair_style": 0, "hair": "#8a8a8e", "skin": 1, "eyes": "#3a3030",
		"suit": "#3e4632", "officer": true, "service": true, "body": "male"}},
}

var L  # the lounge (scripts/lounge.gd)
var spr: ChibiSprite
var id := ""  # the guest present ("" none)
var area := ""  # "" = not in the building
var pos := Vector2.ZERO
var mode := ""  # in, podium, out
var _path: Array = []


func _init(lounge) -> void:
	L = lounge


## The guest briefing a mission (its "briefer" portrait), or "".
static func guest_of(m: Dictionary) -> String:
	var pid := String((m.get("briefer", {}) as Dictionary).get("portrait", ""))
	return pid if GUESTS.has(pid) else ""


## Primed / stood down (lounge _prime, before the captain is sent): the guest in or out, and the
## captain's place for the briefing (aside, or the podium).
func on_prime(on: bool, snap: bool) -> void:
	var want := guest_of(L.mission) if on else ""
	if on and want == "" and not L.cast.active:
		L.captain.set_brief_spot([], Vector2.ZERO, PI)  # (the podium is hers again)
	if want != "":
		L.captain.set_brief_spot(LoungeCast.KURENAI_LEG, LoungeCast.KURENAI_SPOT, atan2(-1.0, -0.6))
		_come_in(want, snap)
	elif id != "":
		_go_out(snap)


func _come_in(want: String, snap: bool) -> void:
	if id != want and spr != null:
		spr.queue_free()
		spr = null
	if spr == null:
		var g: Dictionary = GUESTS[want]
		spr = ChibiSprite.new(Vector2i(80, 104), g["look"])
		L.world.add_child(spr)
		spr.add_child(L._name_label(String(g["name"]), Color(0.85, 0.88, 0.72)))
	id = want
	spr.chibi.sitting = false
	spr.chibi.using = false
	if snap or L.area != "briefing" or area == "":
		if snap or L.area != "briefing":
			_arrive()
			return
		pos = DOOR[0]  # the room's watching: in through the door
	area = "briefing"
	_path = DOOR.duplicate() + LoungeCast.PODIUM_LEG.duplicate() if pos == DOOR[0] else LoungeCast.PODIUM_LEG.duplicate()
	mode = "in"


func _arrive() -> void:
	_path = []
	area = "briefing"
	pos = PODIUM
	mode = "podium"
	spr.facing = PI  # (to the room)
	spr.chibi.move = 0.0


func _go_out(snap: bool) -> void:
	if snap or L.area != "briefing" or spr == null:
		_gone()
		return
	var back: Array = LoungeCast.PODIUM_LEG.duplicate()
	back.reverse()
	var d: Array = DOOR.duplicate()
	d.reverse()
	_path = back + d
	mode = "out"


func _gone() -> void:
	if spr != null:
		spr.queue_free()
	spr = null
	id = ""
	area = ""
	mode = ""
	_path = []


## Is the guest up at the podium (the briefing can start)?
func at_podium() -> bool:
	return id == "" or mode == "podium"


func update(dt: float) -> void:
	if spr == null:
		return
	if L.phase == "briefing" and mode == "in":  # he must be up front when it starts
		_arrive()
	if not _path.is_empty():
		var to: Vector2 = _path[0]
		var d := to - pos
		var step := SPEED * dt
		if d.length() <= step:
			pos = to
			_path.pop_front()
		else:
			pos += d.normalized() * step
			spr.face(d)
		spr.chibi.move = 0.45
		if _path.is_empty():
			if mode == "out":
				_gone()
				return
			_arrive()
	spr.position = pos
	spr.set_active(area == L.area and L.in_view(pos))
