class_name LoungeLobby
extends RefCounted
## The lobby, layout v2 (2026-10-13, the Developer's hand-drawn plan, "based on the original lobby
## design, expanded": docs/lounge_layout_v2.md). The lounge's "lounge" area is one picture,
## assets/lounge/lobby.png (tools/lounge_props/lobby_v2.py), the camera following you round it:
##
##   BARRACKS (bedrooms 1-4 / 5-8, the WARDROBE) = WEST CORRIDOR (BATHROOM door N, CLASSROOM door S)
##     = THE HALL (north wall: games corner, MISSION BOARD, BRIEFING door, ARCHIVE, KITCHEN; the mess
##       table in the middle; REC AREA 1 (TV, couch) and REC AREA 2 (pool, dance floor, jukebox) on the
##       hangar side, the HANGAR stairs between them) = CAPTAIN'S CORRIDOR (HALL OF HEROES, C.O. OFFICE)
##
##   * the hall is the old hub grown: its mess table, MISSION BOARD, MISSION WATCH, BRIEFING door and
##     ARCHIVE kept their coordinates (x 0..1536, y 0..1024 as they always were);
##   * the bath block (five showers, four stalls that lock, basins, the soaking tub, the wash stools) and
##     the CLASSROOM (the old lecture hall: rows of desks, the big screen run from the lectern, three
##     ARCHIVE lore terminals) are behind the west corridor's doors: drawn below the plan in the same
##     picture and reached through a door pair within the lounge ("to": "lounge"), a fade like any door.
##     The camera keeps to the region you're in ("cam"); LoungeNav routes walkers through those doors.
## The briefing room, the C.O.'s office, the Hall of Heroes, the hangar and the bedrooms stay rooms
## of their own, through their doors.
##
## The generator writes the plan's geometry to assets/lounge/lobby_v2.json (walk/block rects, doors,
## seats and points); the bath block and the classroom are laid out here in their own pictures' pixels.
## Seats: [floor point under the sitter's hips, facing, approach point (where you walk to sit: the
## nav's goal), kind ("" / "soak")]; the hub's 17 keep their indices (LoungeRoster.SEATS, LoungeCast).

const TEX := "res://assets/lounge/lobby.png"
const GEO := "res://assets/lounge/lobby_v2.json"
## Seat indices in MAPS["lounge"]["seats"]: the hub's 17 first (0..16, as they always were), then:
const SEAT_DORM := 17  # the barracks' two benches (4)
const SEAT_STOOLS := 21  # the bath's wash stools (3)
const SEAT_SOAK := 24  # in the soaking tub (4)
const SEAT_SOFA := 28  # the couch in front of the TV (3)
const SEAT_ARMCHAIR := 31
const SEAT_BAR := 32  # the kitchen's breakfast bar stools (3)
const SEAT_HALL := 35  # the classroom's chairs (15: three rows of five, front row first)
const SEAT_END := 50
const BATH := Vector2(-1760, 1400)  # the bath block picture's top-left (lobby_v2_layout.py BATH_AT)
const HALL := Vector2(-180, 1400)  # the classroom (the old lecture hall) picture's top-left (CLASS_AT)

## Names for prompts, tests and the chat's "where" (the zones' rects: lobby_v2.json "zones").
const ZONE_NAMES := {"barracks": "the barracks", "corridor": "the west corridor", "hall": "the pilots' lounge",
	"captain": "the captain's corridor", "bath": "the bathroom", "classroom": "the classroom"}

# --- bath block (its picture's pixels) ---
const SHOWER_X := [292.0, 382.0, 470.0, 557.0, 645.0]  # cubicle centres
const SHOWER_IN := 262.0  # where you stand under the water (behind the curtain)
const SHOWER_TOP := 92.0  # the cubicles' back wall
const STALL_FACES := [Rect2(805, 135, 85, 160), Rect2(912, 135, 78, 160), Rect2(1010, 135, 75, 160), Rect2(1102, 135, 76, 160)]
const BATH_FRONT := 336.0  # the floor in front of the showers and stalls
const SINKS := [Vector2(1198, 318), Vector2(1198, 386), Vector2(1198, 456)]
const TUB := Rect2(268, 520, 280, 160)  # the water
# --- classroom (the lecture hall picture) ---
const SCREEN := Rect2(562, 50, 436, 198)  # the projector screen (drawn over the painted one, bigger: the wall between the chalkboard and the lectern)
const LECTERN := Vector2(978, 300)  # where you stand to run it
const TERMINALS := [Vector2(1262, 392), Vector2(1262, 504), Vector2(1262, 622)]
const HALL_CHAIRS := [  # chair centre x per row, the row's sitter y (lobby.py HALL_CHAIRS: the chair top + 27)
	[[493.0, 630.0, 858.0, 975.0, 1100.0], 462.0],
	[[490.0, 624.0, 858.0, 978.0, 1104.0], 592.0],
	[[482.0, 617.0, 858.0, 979.0, 1109.0], 727.0],
]
const DESKS := [  # [x0, x1] per desk (desk and chair, one block), per row [y0, y1]
	[[[458, 532], [595, 665], [821, 897], [935, 1015], [1058, 1140]], [388, 497]],
	[[[450, 530], [585, 662], [818, 898], [938, 1018], [1062, 1145]], [520, 632]],
	[[[442, 522], [578, 655], [818, 898], [938, 1020], [1068, 1150]], [652, 772]],
]

static var _geo := {}


## The generator's geometry (lobby_v2.json), read once.
static func geo() -> Dictionary:
	if _geo.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string(GEO)) if FileAccess.file_exists(GEO) else null
		_geo = j if j is Dictionary else {"walk": [], "block": [], "doors": {}, "points": {}, "seats": [], "zones": [], "cam": [], "origin": [0, 0]}
	return _geo


static func _v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _rect(a) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## A named point of the plan (lobby_v2.json "points").
static func point(name: String) -> Vector2:
	var p = geo()["points"].get(name, null)
	return _v(p) if p is Array and p.size() >= 2 else Vector2.ZERO


static func rect(name: String) -> Rect2:
	var p = geo()["points"].get(name, null)
	return _rect(p) if p is Array and p.size() >= 4 else Rect2()


static func _r(off: Vector2, r: Rect2) -> Rect2:
	return Rect2(r.position + off, r.size)


static func _rs(off: Vector2, rs: Array) -> Array:
	return rs.map(func(r): return _r(off, r))


## Which part of the lobby p is in ("hall", "barracks", "corridor", "captain", "bath", "classroom").
static func zone(p: Vector2) -> String:
	for z in geo()["zones"]:
		if p.x >= float(z[1]) and p.y >= float(z[2]) and p.x < float(z[3]) and p.y < float(z[4]):
			return String(z[0])
	return "hall"


## The camera region p is in (the plan, the bath, the classroom): its rect, or an empty one.
static func cam_region(p: Vector2) -> Rect2:
	for z in geo()["cam"]:
		var r := Rect2(float(z[1]), float(z[2]), float(z[3]) - float(z[1]), float(z[4]) - float(z[2]))
		if r.has_point(p):
			return r
	return Rect2()


## Bedroom i's door (0..7): where you stand in front of it, in the barracks (its "near" point).
static func bed_at(i: int) -> Vector2:
	var d: Dictionary = geo()["doors"].get("r%d" % (i + 1), {})
	if d.is_empty():
		return Vector2.ZERO
	var g := _rect(d["gate"])
	return g.get_center() - _v(d["dir"]) * 34.0


static func shower_front(i: int) -> Vector2:
	return BATH + Vector2(SHOWER_X[i], BATH_FRONT)


static func shower_in(i: int) -> Vector2:
	return BATH + Vector2(SHOWER_X[i], SHOWER_IN)


static func stall_face(i: int) -> Rect2:
	return _r(BATH, STALL_FACES[i])


static func stall_front(i: int) -> Vector2:
	return BATH + Vector2(STALL_FACES[i].get_center().x, BATH_FRONT)


static func sink(i: int) -> Vector2:
	return BATH + SINKS[i]


static func pool_at() -> Vector2:  # the pool table sprite's feet (bottom middle)
	return point("pool_feet")


static func pool_scale() -> float:
	return float(geo()["points"].get("pool_scale", 1.0))


static func peep_at() -> Vector2:
	return point("peep_feet")


static func screen() -> Rect2:
	return _r(HALL, SCREEN)


## The lobby's map (lounge.gd MAPS["lounge"]): the hub's own (passed in: lounge.gd keeps it, its
## coordinates and seat indices as they were) with the rest of the lobby added on.
static func build(hub: Dictionary, peep_watch_jukebox_blocks: Array) -> Dictionary:
	var g := geo()
	var m := hub.duplicate(true)
	m["tex"] = TEX
	m["origin"] = _v(g["origin"])
	m["fronts_json"] = "res://assets/lounge/lobby_fronts.json"
	m["cam"] = g["cam"]
	var walk: Array = m["walk"]
	var block: Array = m["block"]
	block.append_array(peep_watch_jukebox_blocks)
	# --- the plan (the generator's): the hall, the corridors, the barracks, its furniture
	for r in g["walk"]:
		walk.append(_rect(r))
	for r in g["block"]:
		block.append(_rect(r))
	# --- bath block
	walk.append(_r(BATH, Rect2(140, 310, 1180, 530)))
	walk.append(_r(BATH, Rect2(1135, 838, 110, 22)))  # its door's threshold (lobby_v2.py: the door in its south wall)
	block.append_array(_rs(BATH, [Rect2(140, 60, 560, 245), Rect2(790, 60, 400, 240), Rect2(1228, 270, 110, 265),
		Rect2(165, 195, 70, 110), Rect2(1200, 140, 75, 120), Rect2(282, 395, 262, 90), Rect2(232, 486, 352, 224),
		Rect2(140, 435, 100, 240), Rect2(436, 710, 545, 180), Rect2(980, 728, 120, 128),
		Rect2(1240, 590, 80, 40), Rect2(1240, 760, 80, 40)]))  # (+ the plants by the walled-up east stub)
	# --- classroom (the lecture hall)
	walk.append(_r(HALL, Rect2(275, 300, 1010, 540)))
	walk.append(_r(HALL, Rect2(500, 262, 510, 40)))  # the stage under the screen
	walk.append(_r(HALL, Rect2(690, 838, 110, 22)))  # its door's threshold
	block.append_array(_rs(HALL, [Rect2(345, 125, 45, 160), Rect2(1000, 200, 60, 98), Rect2(1055, 220, 150, 80), Rect2(1270, 195, 60, 95),
		Rect2(225, 665, 95, 165), Rect2(1320, 765, 70, 85), Rect2(1288, 340, 65, 100), Rect2(1288, 446, 65, 112), Rect2(1288, 565, 65, 108),
		Rect2(240, 540, 70, 40)]))  # (+ the plant by the walled-up west stub)
	for row in DESKS:
		for d in row[0]:
			block.append(_r(HALL, Rect2(d[0] + 6, row[1][0], d[1] - d[0] - 12, row[1][1] - row[1][0])))  # (a little in from the desk edges: the aisles between them stay walkable)
	# --- seats (the hub's 17 first, as they were)
	var seats: Array = m["seats"]
	var by_kind := {}
	for s in g["seats"]:
		if not by_kind.has(s["kind"]):
			by_kind[s["kind"]] = []
		by_kind[s["kind"]].append([_v(s["hips"]), float(s["face"]), _v(s["approach"]), ""])
	seats.append_array(by_kind.get("dorm", []))  # the barracks' benches
	for x in [340.0, 418.0, 513.0]:  # the bath's wash stools, facing the taps
		seats.append([BATH + Vector2(x, 470), 0.0, BATH + Vector2(x - 2, 374), ""])
	for p in [Vector2(318, 588), Vector2(402, 588), Vector2(486, 588), Vector2(402, 650)]:  # in the tub, up to the chest
		seats.append([BATH + p, PI, BATH + Vector2(624, 598), "soak"])
	seats.append_array(by_kind.get("sofa", []))  # the couch, facing the TV
	seats.append_array(by_kind.get("armchair", []))
	seats.append_array(by_kind.get("bar", []))  # the breakfast bar's stools
	for row in HALL_CHAIRS:  # the classroom's chairs, facing the screen (approach: worked out below)
		for x in row[0]:
			seats.append([HALL + Vector2(x, row[1]), 0.0, null, ""])
	# --- usables
	m["wardrobe"] = point("wardrobe")
	m["peep"] = point("peep")
	m["pool"] = point("pool")  # the table's middle (PoolGame.open_at_table: the bots are the roster pilots nearest it)
	m["pool_spots"] = (g["points"].get("pool_spots", []) as Array).map(func(p): return _v(p))  # where you play from
	m["darts"] = point("darts")
	m["arcade"] = point("arcade")
	m["jukebox"] = point("jukebox")
	m["lectern"] = HALL + LECTERN
	m["terminals"] = TERMINALS.map(func(p): return HALL + p)
	m["sinks"] = SINKS.map(func(p): return BATH + p)
	# --- doors: the plan's (bedrooms, the corridor doors, the hangar stairs, the office, the Hall of Heroes)
	var doors: Dictionary = m["doors"]
	for id in g["doors"]:
		var d: Dictionary = g["doors"][id]
		var o := {"dir": _v(d["dir"]), "gate": _rect(d["gate"]), "face": _rect(d["face"]) if d["face"] is Array else null}
		for k in ["to", "to_door", "room"]:
			if d.has(k):
				o[k] = int(d[k]) if k == "room" else d[k]
		doors[id] = o
	for i in 4:
		doors["s%d" % (i + 1)] = {"face": stall_face(i), "manual": true}
	# Same-area doors (the bath block's, the classroom's): pairs of points the nav may jump between.
	var links := []
	for id in doors:
		var d: Dictionary = doors[id]
		if String(d.get("to", "")) == "lounge" and doors.has(String(d.get("to_door", ""))) and String(id) < String(d["to_door"]):
			var e: Dictionary = doors[d["to_door"]]
			links.append([_near(d), _near(e), id, d["to_door"]])
	m["links"] = links
	return m


## Where door d is approached from (the doorway's room-side edge, a step out: lounge.gd _door_near).
static func _near(d: Dictionary) -> Vector2:
	var g: Rect2 = d["gate"]
	var dir: Vector2 = d["dir"]
	return g.get_center() - dir * (Vector2(g.size.x, g.size.y) * 0.5 + Vector2(20, 20))


## A seat's approach point: its own, or (none given: the classroom's chairs) the nearest clear floor
## beside or behind it (`free`: the lounge's floor test).
static func fill_approaches(seats: Array, free: Callable) -> void:
	for s in seats:
		if s.size() < 3:
			s.append(null)
			s.append("")
		if s[2] != null:
			continue
		var p: Vector2 = s[0]
		var best := Vector2.INF
		for off in [Vector2(0, 46), Vector2(0, -46), Vector2(-62, 0), Vector2(62, 0), Vector2(-74, -8), Vector2(74, -8), Vector2(-90, 0), Vector2(90, 0),
				Vector2(0, 70), Vector2(0, -70), Vector2(0, -90), Vector2(0, 90)]:
			if free.call(p + off) and (best == Vector2.INF or off.length() < (best - p).length()):
				best = p + off
		s[2] = best if best != Vector2.INF else p + Vector2(0, 46)
