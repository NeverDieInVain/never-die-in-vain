class_name LobbyLayout
extends RefCounted
## The lobby's layout: every room's floor, collision, seats, standing spots, doors and interactables, read from
## one source of truth per room, assets/lounge/<variant>/<room>.json. Two lobbies (the Developer 2026-10-16:
## "revert to the original chibi lobby build for now"):
##
##   hub   THE DEFAULT. The original chibi lobby (hub.png, as it was before the 2026-10-11 continuous lobby,
##         8ae44da4): the mess table and BETA-BASH, the sofa corner, the MISSION BOARD and MISSION WATCH, the
##         ARCHIVE, the jukebox, the PEEPMASTER; the QUARTERS corridor (bedrooms 01-08, the WARDROBE) with the old
##         washroom off it, the C.O. OFFICE, the HALL OF HEROES, the hangar stairs. assets/lounge/hub/<room>.json,
##         the old lounge.gd's numbers verbatim (tools/lobby_hub_export.py; docs/lounge_floorplan.md maps it).
##   h3c   the lobby build (H3c, the Developer's "Go" 2026-10-16: docs/lobby_redesign/options.md): the hub scaled
##         ~1.75x with the TV corner, the CRT terminal, the pool table, the showers room, sliding rim doors.
##         assets/lounge/h3c/<room>.json (tools/lobby_export.py, from tools/lobby_redesign.py's plans); its art is
##         composed from the same files (tools/lobby_art.py). Kept, switchable: --lobby=h3c, or the saved setting
##         [display] lobby = "h3c". Both ends of an online game must run the same one (Version.wire "lobby").
##
##   lounge   the lobby                                quarters  the quarters (8 bedrooms)
##   showers  the washroom / showers off the quarters  hangar    your TSF and the paint terminal
##   briefing / office / hall / bedroom
##   offices   (the hub only) the OFFICES corridor behind the hub's east door: the C.O. OFFICE, the CLASSROOM, STORES
##   classroom (the hub only) desks facing the big screen and lectern, 4 computers (sit, E: the CRT terminal)
## A room the running lobby has no file for (the lobby build has no offices corridor or classroom) is left out.
##
## Coordinates are world px. A seat is [hips, facing, approach, kind, group] (facing: the vector
## (-sin a, -cos a); approach: where you walk to before sitting, null = the lounge fills it in); collision rects
## are the art footprints (H3c: inset 6 px); a pilot's own radius (lounge.gd R) is added when testing a point.

##   base  THE CONNECTED BASE (the Developer 2026-10-23: "Layout approved. Wire the 3D base into the game's lounge"):
##         the 24-room base of docs/lobby_designs/base/ (tools/lobby_editor/base_plan.py), exported for the lounge by
##         tools/lobby_editor/base_export.py into assets/lounge/base/: its rooms grouped into the lounge's areas, every
##         coordinate the base's own world px, the people's routes as named points. Drawn in 3D (Base3DWorld): --lobby=base.
##   rooms THE ROOMS (the Developer 2026-10-25: "Wire the new 3D rooms into the game's lounge, with the doors as
##         loading-screen transitions per my layout"): the rooms built to the approved room standard (room kit), one area
##         at a time, laid out per the Developer's base plan (docs/story/base_layout.md): assets/lounge/rooms/<room>.json
##         (tools/rooms_export.py), drawn by LoungeBase3D with RoomsWorld: --lobby=rooms. Shares the base's 2D/3D bridge.
##
## THE ISO BASE (the lounge port, docs/lobby_iso_port_plan.md; the switch-over, phase 9, 2026-10-29): the lobby the game
## walks into (the menu, the intro's end, the firing squad, a sortie's return) is the iso base (scenes/chibi_lobby.tscn,
## ChibiLobby, its own rooms: data/iso_rooms/) unless the old lounge is chosen: MULTIPLAYER > LOBBY (the saved
## [display] iso_lobby = false), or --lobby=<hub|h3c|base|rooms> / --lobby=old. iso() says which; variant() stays the
## old lounge's layout (hub by default) for when it runs. Both ends of an online game must run the same lobby
## (Version.wire "lobby": "iso" or the old lounge's variant).
const VARIANTS := ["hub", "h3c", "base", "rooms"]
const ISO_SCENE := "res://scenes/chibi_lobby.tscn"
const DIR := "res://assets/lounge/h3c/"  # (the lobby build's files; dir() is the running lobby's)
const DIR_HUB := "res://assets/lounge/hub/"
const DIR_BASE := "res://assets/lounge/base/"
const DIR_ROOMS := "res://assets/lounge/rooms/"
## lounge.gd area -> the layout file
const FILES := {"lounge": "lobby", "quarters": "quarters", "showers": "showers", "hangar": "hangar",
	"briefing": "briefing", "office": "office", "hall": "hall", "bedroom": "bedroom", "offices": "offices", "classroom": "classroom",
	"rec": "rec", "galley": "galley", "entrance": "entrance", "quarters_b": "quarters_b"}  # (quarters_b: THE ROOMS' upper dorm corridor)  # (the last three: the connected base's own rooms)

static var _variant := ""
static var _data := {}

## Lobby seats by group (indices into MAPS["lounge"]["seats"]). H3c: the ready bench 0-3 (ZERO_SEATS 0-2, you 3),
## the computer desk 4 (E: the CRT terminal), the TV sofa 5-8 (sitting fades the TV view up), the BETA-BASH table
## 9-11. The hub: the mess table's 12 chairs (0-11) are the BETA-BASH table; no ready bench, computer or TV.
static var SEAT_READY: Array = seat_group("ready")
static var SEAT_COMPUTER: int = (seat_group("computer") + [-1])[0]  # (-1: none)
static var SEAT_TV: Array = seat_group("tv")
static var SEAT_CARDS: Array = seat_group("cards")


## Which lobby this run uses: "hub" (the default) or "h3c" (--lobby=h3c, or the saved [display] lobby).
static func variant() -> String:
	if _variant == "":
		var v := "hub"  # (the painted hub again, the Developer 2026-10-25: THE ROOMS shelved for posterity: --lobby=rooms, git tag rooms-lobby-3d-2026-10-25)
		var tree := Engine.get_main_loop() as SceneTree
		var game: Node = tree.root.get_node_or_null("Game") if tree != null and tree.root != null else null
		if game != null and game.has_method("get_setting"):
			v = String(game.get_setting("display", "lobby", "hub"))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--lobby="):
				v = a.substr(8)
		_variant = v if v in VARIANTS else "hub"
	return _variant




## The iso base is the lobby. Always, since the old lounge was retired (2026-11-16: archive/mothballed/); kept so the
## callers (Version.wire, the briefing, the menu) need no change. The old lounge's layouts (variant(), data(), the seat
## groups) stay: the briefing, the hall wall and BETA-BASH's card seats still read them.
static func iso() -> bool:
	return true


## Forget the choice (the menu's LOBBY toggle changed it).
static func reset() -> void:
	_variant = ""


## The lobby as the join handshake compares it: "iso", or the old lounge's layout.
static func wire() -> String:
	return "iso" if iso() else variant()


## The scene the game walks into: the iso base.
static func scene() -> String:
	return ISO_SCENE


static func is_hub() -> bool:
	return variant() == "hub"


## The running lobby's layout files.
static func dir() -> String:
	return DIR_HUB if is_hub() else (DIR_ROOMS if is_rooms() else (DIR_BASE if is_base() else DIR))


## The connected base, drawn in 3D (Base3DWorld) under the lounge's 2D logic.
static func is_base() -> bool:
	return variant() == "base" or variant() == "rooms"  # (the rooms ride the base's 2D/3D bridge: LoungeBase3D)


## The corridor bedroom `room`'s door is in: the rooms' QUARTERS B for 09-13 (where the running lobby has one), else the quarters.
static func room_corridor(room: int) -> String:
	return "quarters_b" if room > 8 and has_room("quarters_b") else "quarters"


## THE ROOMS (one area at a time, each its own Blender build: RoomsWorld).
static func is_rooms() -> bool:
	return variant() == "rooms"


## The rooms: the fixed camera of area `a` (its "r3d" cam / target): [floor centre (world px), the view's height (m)].
static func room_cam(a: String) -> Array:
	var r: Dictionary = data(a).get("r3d", {})
	if r.is_empty():
		return [Vector2.ZERO, 8.0]
	var t: Array = r["target"]
	var tilt := deg_to_rad(RoomsWorld.ROOM_TILT)
	var fz := float(t[2]) - float(t[1]) / tan(tilt)  # (the target's height down the view onto the floor)
	return [Vector2((float(t[0]) + float(r["W"]) * 0.5) * 100.0, (fz + float(r["D"]) * 0.5) * 100.0), cam_at(float(r["cam"]), float(r["D"]), float(r["H"]), RoomsWorld.ROOM_TILT)]


## A room's camera height (ortho size, m), framed at 38 degrees, for the same framing at `tilt`: scaled by how tall the
## room stands on screen at each (its floor's depth foreshortened, its walls' height).
static func cam_at(cam38: float, D: float, H: float, tilt: float) -> float:
	var a := deg_to_rad(38.0)
	var b := deg_to_rad(tilt)
	return cam38 * (D * sin(b) + H * cos(b)) / (D * sin(a) + H * cos(a))


## A named point of a room's layout, else `fb` (the hub's own number: the base's layout names where its people walk).
static func pt(room: String, key: String, fb: Vector2) -> Vector2:
	var p = (data(room).get("points", {}) as Dictionary).get(key)
	return v(p) if _is_xy(p) else fb


## A named list of points (a route), else `fb`.
static func pts(room: String, key: String, fb: Array) -> Array:
	var p = (data(room).get("points", {}) as Dictionary).get(key)
	if p is Array and not (p as Array).is_empty() and _is_xy(p[0]):
		return (p as Array).map(func(q): return v(q))
	return fb


## Named [route, facing] pairs (the captain's idle spots in her office), else `fb`.
static func spots(room: String, key: String, fb: Array) -> Array:
	var p = (data(room).get("points", {}) as Dictionary).get(key)
	if not (p is Array) or (p as Array).is_empty():
		return fb
	return (p as Array).map(func(s): return [(s[0] as Array).map(func(q): return v(q)), float(s[1])])


static func _is_xy(p) -> bool:
	return p is Array and (p as Array).size() == 2 and (p[0] is float or p[0] is int)


static func data(room: String) -> Dictionary:
	if not _data.has(room):
		var path := dir() + String(FILES.get(room, room)) + ".json"
		var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_data[room] = j if j is Dictionary else {}
	return _data[room]


## The lobby's seats of a group (the file's "seat_groups", else its seats' own "group").
static func seat_group(group: String) -> Array:
	var d := data("lounge")
	var g = (d.get("seat_groups", {}) as Dictionary).get(group)
	if g is Array:
		return (g as Array).map(func(i): return int(i))
	var out := []
	var ss: Array = d.get("seats", [])
	for i in ss.size():
		if String(ss[i].get("group", "")) == group:
			out.append(i)
	return out


## A room's seats of a group (its seats' own "group"): the classroom's computers.
static func seat_group_of(room: String, group: String) -> Array:
	var out := []
	var ss: Array = data(room).get("seats", [])
	for i in ss.size():
		if String(ss[i].get("group", "")) == group:
			out.append(i)
	return out


## A named point of a room (the file's "points": the hub's cards on the mess table, the watch's feet...). INF: none.
static func point(room: String, key: String) -> Vector2:
	var p = (data(room).get("points", {}) as Dictionary).get(key)
	return v(p) if _is_xy(p) else Vector2.INF


static func v(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func r(a) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


## The use point of the interactable called `label` in a room (Vector2.INF: none).
static func use(room: String, label: String) -> Vector2:
	for u in data(room).get("uses", []):
		if String(u["label"]) == label:
			return v(u["at"])
	return Vector2.INF


## The art rect of the prop called `label` (Rect2(): none).
static func prop(room: String, label: String) -> Rect2:
	for p in data(room).get("props", []):
		if String(p["label"]) == label:
			return r(p["rect"])
	return Rect2()


static func door(room: String, id: String) -> Dictionary:
	for d in data(room).get("doors", []):
		if String(d["id"]) == id:
			return d
	return {}


## Inside door `id`'s doorway (its gate's centre): where a walker coming through it appears.
static func door_in(room: String, id: String) -> Vector2:
	var d := door(room, id)
	return r(d["gate"]).get_center() if not d.is_empty() and d.get("gate") != null else Vector2.ZERO


## A step into the room from door `id` (the lane in front of it), `out` px past the doorway's room edge.
static func door_lane(room: String, id: String, out := 110.0) -> Vector2:
	var d := door(room, id)
	if d.is_empty() or d.get("gate") == null:
		return Vector2.ZERO
	var g := r(d["gate"])
	var dir := v(d["dir"])
	return g.get_center() - dir * (absf(dir.x) * g.size.x + absf(dir.y) * g.size.y) * 0.5 - dir * out


## Standing spots of a kind ("" = all): [[point, kind], ...].
static func stands(room: String, kind := "") -> Array:
	var out := []
	for s in data(room).get("stands", []):
		if kind == "" or String(s["kind"]) == kind:
			out.append([v(s["at"]), String(s["kind"])])
	return out


## Does the running lobby have this room (a layout file for it)?
static func has_room(area: String) -> bool:
	return not data(area).is_empty()


## lounge.gd's map for an area, built from its layout file ({} if the running lobby has no such room).
static func build(area: String) -> Dictionary:
	var d := data(area)
	if d.is_empty():
		return {}
	var room := String(FILES.get(area, area))
	var img := r(d["image"])
	var m := {
		"tex": String(d.get("tex", dir() + room + ".png")),
		"tall": dir() + room + "_tall.json",
		"origin": img.position,
		"walk": [], "block": [], "seats": [], "spawns": [], "doors": {}, "stands": [],
	}
	if d.has("south_rim"):
		m["south_rim"] = float(d["south_rim"])  # (H3c: the low south rim the camera keeps in view)
	if d.has("scale"):
		m["scale"] = float(d["scale"])  # (the hub's bedroom: its picture drawn at 0.6)
	if d.has("fronts"):
		m["fronts"] = (d["fronts"] as Array).map(func(f): return [String(f[0]), r(f[1])])
	if d.has("chair"):
		m["chair"] = String(d["chair"])
	if d.has("sprites"):
		m["sprites"] = d["sprites"]
	if d.has("walk_mask"):
		m["walk_mask"] = String(d["walk_mask"])  # (a dressed room: its 3D build's collision, in the painted lobby too)
	for f in d["floor"]:
		m["walk"].append(r(f))
	for p in d["props"]:
		if p.get("coll") != null:  # (null: an interactable's art only, off the floor)
			m["block"].append(r(p["coll"]))
	for s in d["seats"]:
		m["seats"].append([v(s["at"]), float(s["face"]), v(s["approach"]) if s.get("approach") != null else null, "", String(s.get("group", ""))])
	for s in d["spawns"]:
		m["spawns"].append(v(s))
	for s in d.get("stands", []):
		m["stands"].append([v(s["at"]), String(s["kind"])])
	m["doors"] = _doors_of(d["doors"])
	if is_base():  # (the base: any room's interactables are found wherever they stand)
		for k in [["board", "BOARD"], ["watch", "WATCH"], ["archive", "ARCHIVE"], ["computer", "COMPUTER"], ["wardrobe", "WARDROBE"],
				["jukebox", "JUKEBOX"], ["peep", "PEEPMASTER"], ["recruit", "RECRUIT"]]:
			m[k[0]] = use(area, k[1])
	match area:
		"lounge":
			m["board"] = use(area, "BOARD")
			m["watch"] = use(area, "WATCH")
			m["archive"] = use(area, "ARCHIVE")
			m["computer"] = use(area, "COMPUTER")
			m["wardrobe"] = use(area, "WARDROBE")
			m["jukebox"] = use(area, "JUKEBOX")
			m["peep"] = use(area, "PEEPMASTER")
			m["recruit"] = use(area, "RECRUIT")
			m["cards"] = prop(area, "BETA-BASH").get_center()
			m["pool_rect"] = prop(area, "POOL")
			m["pool"] = m["pool_rect"].get_center() if m["pool_rect"].size != Vector2.ZERO else Vector2.INF  # (INF: no pool table)
			m["pool_spots"] = stands(area, "pool").map(func(s): return s[0])
			m["pool_scale"] = float(d.get("pool_scale", 1.0))  # (the hub's small table: its rack of balls drawn to it)
			m["pool_rack"] = bool(d.get("pool_rack", true))  # (false: the balls at rest are painted on the table)
			m["tv_rect"] = prop(area, "TV")
			m["tv_at"] = v(d["tv_at"]) if d.get("tv_at") != null else Vector2.ZERO
			m["keep_clear"] = (d.get("keep_clear", []) as Array).map(func(k): return r(k["rect"]))
		"quarters":
			m["wardrobe"] = use(area, "WARDROBE")
		"showers":
			var sh := []
			var st := []
			var ba := []
			for i in 4:
				sh.append(use(area, "SHOWER %d" % (i + 1)))
			for i in 3:
				st.append(use(area, "STALL %d" % (i + 1)))
				ba.append(use(area, "BASIN %d" % (i + 1)))
			m["showers"] = sh
			m["stalls"] = st
			m["sinks"] = ba
			m["shower_rects"] = range(4).map(func(i): return prop(area, "SHOWER %d" % (i + 1)))
			m["stall_rects"] = range(3).map(func(i): return prop(area, "STALL %d" % (i + 1)))
		"hangar":
			m["terminal"] = use(area, "TSF TERMINAL")
			var t := prop(area, "TSF")
			m["bay"] = Vector2(t.get_center().x, t.end.y)  # the TSF's feet: the bottom of its pad block
			m["terminal_rect"] = prop(area, "TSF TERMINAL")  # (Rect2(): none drawn, the hub's terminal is on the workbench)
		"briefing":
			if not m.has("chair"):
				m["chair"] = dir() + "brief_chair.png" if ResourceLoader.exists(dir() + "brief_chair.png") else "res://assets/lounge/brief_chair.png"
		"hall":
			m["wall"] = use(area, "WALL OF NAMES")
		"bedroom":
			m["desk"] = use(area, "DESK")
			m["wardrobe"] = use(area, "WARDROBE")  # (THE ROOMS: the WARDROBE terminal is your bedroom's wardrobe; INF: none)
			# (the hub: eight different rooms, each its own picture and furniture: {tex, walk, block, desk, chair} by room 1-8;
			# chair: the desk chair's seat, where a visiting partner sits, LoungeFollow)
			m["variants"] = (d.get("variants", []) as Array).map(func(vd): return {"tex": String(vd["tex"]),
				"walk": (vd["floor"] as Array).map(func(f): return r(f)),
				"block": (vd["props"] as Array).filter(func(p): return p.get("coll") != null).map(func(p): return r(p["coll"])),
				"desk": v(vd["desk"]), "chair": v(vd["chair"]) if vd.get("chair") != null else Vector2.ZERO, "walk_mask": String(vd.get("walk_mask", "")),
				"doors": _doors_of(vd["doors"]) if vd.has("doors") else {}, "spawns": (vd.get("spawns", []) as Array).map(func(s): return v(s)),
				"seats": (vd.get("seats", []) as Array).map(func(s): return [v(s["at"]), float(s["face"]), v(s["approach"]) if s.get("approach") != null else null, "", String(s.get("group", ""))])})
		"classroom":
			m["computers"] = seat_group_of(area, "computer")
			m["screen"] = r(d["screen"]) if d.get("screen") != null else Rect2()
	for k in (d.get("points", {}) as Dictionary):  # (named points override the derived ones: the hub's cards, the bay)
		if _is_xy(d["points"][k]):  # (the base's routes are named lists: LobbyLayout.pts)
			m[k] = point(area, k)
	return m


## A layout file's doors as lounge.gd's map has them: {id: {dir, face, kind, heavy, label, gate, trigger, to, to_door, ...}}.
static func _doors_of(doors: Array) -> Dictionary:
	var out := {}
	for dd in doors:
		var o := {"dir": v(dd.get("dir", [0, -1])), "face": r(dd["face"]) if dd.get("face") != null else null, "kind": String(dd.get("kind", "front")),
			"heavy": bool(dd.get("heavy", false)), "label": String(dd.get("label", dd["id"]))}
		if dd.get("gate") != null:
			o["gate"] = r(dd["gate"])
			o["trigger"] = r(dd["trigger"]) if dd.get("trigger") != null else o["gate"]
		if bool(dd.get("manual", false)):
			o["manual"] = true  # (opened by script: the washroom's stalls)
		if dd.has("open_tex"):  # (the hub's side-wall doors: GPT's open state, faded in over the painted closed one)
			o["open_tex"] = String(dd["open_tex"])
			o["open_at"] = v(dd["open_at"])
			o["lamp"] = v(dd["lamp"])
		if bool(dd.get("locked", false)):
			o["locked"] = true  # (never opens: the offices corridor's STORES)
		if dd.has("to"):
			o["to"] = String(dd["to"])
			o["to_door"] = String(dd["to_door"])
		elif o.has("gate"):
			o["arrivals"] = true  # (the MAIN ENTRANCE: it opens and shuts, nobody walks out through it)
		if dd.has("room"):
			o["room"] = int(dd["room"])
		out[String(dd["id"])] = o
	return out


## The tall props of an area (drawn over the pilots behind them): [[atlas rect, world top-left, sort y], ...].
static func tall(area: String) -> Array:
	var path := dir() + String(FILES.get(area, area)) + "_tall.json"
	if not FileAccess.file_exists(path):
		return []
	var j = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out := []
	for t in (j.get("tall", []) if j is Dictionary else []):
		out.append([r(t["atlas"]), v(t["at"]), float(t["sort_y"])])
	return out
