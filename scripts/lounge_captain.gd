class_name LoungeCaptain
extends RefCounted
## Captain Kurenai in the lounge. With no mission primed she keeps to her office: at her desk
## working the monitors, now and then over to the filing cabinets or the wall screens and back.
## When the host primes a mission she walks out through her door, down her corridor, across the hall and into the
## briefing room to the podium; stood down (or after the sortie) she walks back. Each client walks
## her itself from the same "prime" message (cosmetic: no extra traffic). Her route is a list of
## [area, waypoint] legs; crossing into the next area she comes through that area's door (the
## lounge opens doors for her like for anyone else).

const SPEED := 175.0  # px/s: brisk
static var OFFICE_DESK: Vector2 = LobbyLayout.pt("office", "desk", Vector2(752, 318))  # sitting at her desk (in her chair, the desk drawn over her lap: lounge.gd MAPS "fronts")
## Idle spots in the office: [walk path from the desk, facing at the end (yaw)].
static var OFFICE_SPOTS: Array = LobbyLayout.spots("office", "spots", [
	[[Vector2(752, 285), Vector2(530, 280), Vector2(530, 520), Vector2(340, 520), Vector2(335, 420)], PI * 0.5],  # filing cabinets
	[[Vector2(752, 285), Vector2(935, 285), Vector2(935, 520), Vector2(1170, 470)], -PI * 0.5],  # the wall screens
	[[Vector2(752, 285), Vector2(935, 285), Vector2(935, 560), Vector2(760, 610)], PI],  # pacing on the rug
])  # (the base: its office's own, LobbyLayout points)
## Office -> briefing podium. Each leg: [area, points]. The first point of each later leg is
## just inside that area's door.
static var TO_BRIEF := _to_brief()


## Her legs: the office, (the hub: the OFFICES corridor), the lobby, the briefing room.
static func _to_brief() -> Array:
	var legs := [["office", LobbyLayout.pts("office", "to_door", [Vector2(752, 285), Vector2(935, 285), Vector2(935, 560), Vector2(735, 690), Vector2(735, 850)])]]
	if LobbyLayout.has_room("offices"):
		# (the hub: out of her door into the OFFICES corridor, down it to its side door to the hub: offices.json "routes")
		var c := [LobbyLayout.door_in("offices", "office")]
		for p in (LobbyLayout.data("offices").get("routes", {}) as Dictionary).get("kurenai", []):
			c.append(LobbyLayout.v(p))
		c.append(LobbyLayout.door_in("offices", "lounge"))
		legs.append(["offices", c])
	# (the lobby: in at the door from her office's side, across to the BRIEFING door: the measured route, pathfound
	# round the furniture: lobby.json "routes"/"kurenai")
	legs.append(["lounge", _lobby_leg()])
	legs.append(["briefing", LobbyLayout.pts("briefing", "brief_in", [Vector2(765, 925), Vector2(765, 860)])
		+ LobbyLayout.pts("briefing", "podium_leg", [Vector2(1110, 800), Vector2(1062, 530), Vector2(1062, 352), Vector2(1135, 352)])])
	return legs


static func _lobby_leg() -> Array:
	var out := [LobbyLayout.door_in("lounge", "offices" if LobbyLayout.has_room("offices") else "office")]
	for p in (LobbyLayout.data("lounge").get("routes", {}) as Dictionary).get("kurenai", []):
		out.append(LobbyLayout.v(p))
	out.append(LobbyLayout.door_in("lounge", "briefing"))
	return out
## Behind the lectern, facing the room (the lectern, BriefingScreen.podium_front, hides the legs).
static var PODIUM: Vector2 = LobbyLayout.pt("briefing", "podium", Vector2(1135, 352))

## Where she stands for a briefing: the podium, or (when a story mission brings its own briefer, see
## LoungeCast) a spot by the wall where she watches: [the briefing-room leg, the spot, facing].
var podium := PODIUM
var podium_face := PI
var brief_leg: Array = TO_BRIEF[-1][1]


## Watch from `at` (facing yaw) instead of taking the podium; empty leg = back to the podium.
func set_brief_spot(leg: Array, at: Vector2, face: float) -> void:
	brief_leg = leg if not leg.is_empty() else TO_BRIEF[-1][1]
	podium = at if not leg.is_empty() else PODIUM
	podium_face = face if not leg.is_empty() else PI


func _legs() -> Array:
	return TO_BRIEF.slice(0, TO_BRIEF.size() - 1) + [["briefing", brief_leg]]

var spr: ChibiSprite
var area := "office"
var pos := OFFICE_DESK
var mode := "desk"  # desk, idle_walk, idle_use, walk (between areas), podium
var briefed := false  # where she's headed: true = the podium
var _path: Array = []  # [[area, point], ...] still to walk
var _t := 8.0  # idle timer
var _spot := -1
var _rng := RandomNumberGenerator.new()
var talk_t := 0.0  # > 0: talking to a pilot who pressed E


func _init(s: ChibiSprite) -> void:
	spr = s
	_rng.randomize()
	_sit_desk()


func _sit_desk() -> void:
	area = "office"
	pos = OFFICE_DESK
	mode = "desk"
	_t = _rng.randf_range(10.0, 18.0)
	spr.facing = PI
	spr.chibi.sitting = true
	spr.chibi.using = true


## Primed: off to the podium. snap = be there already (joining mid-way, tests).
func go_brief(snap := false) -> void:
	briefed = true
	if snap:
		_arrive_podium()
		return
	if mode == "podium":
		return
	_route(_legs(), [])


## Stood down: back to her desk.
func go_office(snap := false) -> void:
	briefed = false
	if snap or (area == "office" and mode != "walk"):
		_sit_desk()
		return
	var legs := []
	var fwd := _legs()
	for i in range(fwd.size() - 1, -1, -1):
		var pts: Array = fwd[i][1].duplicate()
		pts.reverse()
		legs.append([fwd[i][0], pts])
	_route(legs, [["office", OFFICE_DESK]])


## Walk the legs from where she is: from the closest point of the leg for her current area on.
func _route(legs: Array, tail: Array) -> void:
	_path.clear()
	var started := false
	for leg in legs:
		var pts: Array = leg[1]
		var from := 0
		if not started:
			if leg[0] != area:
				continue
			started = true
			var bd := INF
			for i in pts.size():
				var d := pos.distance_to(pts[i])
				if d < bd:
					bd = d
					from = i
		for i in range(from, pts.size()):
			_path.append([leg[0], pts[i]])
	if not started:  # somewhere off the route: start at her door
		for leg in legs:
			for p in leg[1]:
				_path.append([leg[0], p])
	_path.append_array(tail)
	_begin_walk()


func _begin_walk() -> void:
	mode = "walk"
	spr.chibi.sitting = false
	spr.chibi.using = false


func _arrive_podium() -> void:
	_path.clear()
	area = "briefing"
	pos = podium
	mode = "podium"
	spr.facing = podium_face
	spr.chibi.sitting = false
	spr.chibi.using = false
	spr.chibi.move = 0.0


func at_podium() -> bool:
	return mode == "podium"


## Say something to a pilot at `at`: turn to them and talk for a few seconds.
func talk(to: Vector2, secs: float) -> void:
	talk_t = secs
	if mode != "desk" and mode != "podium":
		spr.face(to - pos)


func update(dt: float) -> void:
	if talk_t > 0.0:
		talk_t -= dt
	spr.chibi.talking = talk_t > 0.0
	match mode:
		"desk":
			_t -= dt
			if _t <= 0.0 and talk_t <= 0.0:
				_spot = _rng.randi() % OFFICE_SPOTS.size()
				_path.clear()
				for p in OFFICE_SPOTS[_spot][0]:
					_path.append(["office", p])
				mode = "idle_walk"
				spr.chibi.sitting = false
				spr.chibi.using = false
		"idle_use":
			_t -= dt
			if _t <= 0.0 and talk_t <= 0.0:
				_path.clear()
				var pts: Array = OFFICE_SPOTS[_spot][0].duplicate()
				pts.reverse()
				for p in pts:
					_path.append(["office", p])
				_path.append(["office", OFFICE_DESK])
				mode = "idle_back"
				spr.chibi.using = false
		"idle_walk", "idle_back", "walk":
			if talk_t > 0.0 and mode != "walk":
				spr.chibi.move = 0.0
				return
			_step(dt)


func _step(dt: float) -> void:
	if _path.is_empty():
		_arrived()
		return
	var leg: Array = _path[0]
	if leg[0] != area:  # through the door into the next area
		area = leg[0]
		pos = leg[1]
		_path.pop_front()
		return
	var target: Vector2 = leg[1]
	var d := target - pos
	var step := SPEED * dt * (0.6 if mode != "walk" else 1.0)
	if d.length() <= step:
		pos = target
		_path.pop_front()
		if _path.is_empty():
			_arrived()
		return
	pos += d.normalized() * step
	spr.face(d)
	spr.chibi.move = 0.75 if mode == "walk" else 0.45


func _arrived() -> void:
	spr.chibi.move = 0.0
	match mode:
		"idle_walk":
			mode = "idle_use"
			_t = _rng.randf_range(5.0, 9.0)
			spr.facing = OFFICE_SPOTS[_spot][1]
			spr.chibi.using = true
		"idle_back":
			_sit_desk()
		"walk":
			if briefed:
				_arrive_podium()
			else:
				_sit_desk()
