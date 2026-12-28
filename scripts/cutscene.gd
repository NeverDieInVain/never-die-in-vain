class_name Cutscene
extends RefCounted
## A CUTSCENE as data (data/cutscenes/<id>.json; the format: docs/cutscenes.md): actors on keyframed
## paths, timed events (fire, slam, kill, boom, subtitles, cards), and a camera track. Everything here is
## a pure function of the scene's clock (pose_at, camera_at): the stage (scripts/cutscene_stage.gd) can
## seek to any frame, play, pause and step frame by frame. The Developer's notes on it live beside it
## (data/cutscenes/notes/<id>.json: CutsceneNotes).
##
## Positions in a file are scene-local metres [x, height above the ground, z] round the scene's "origin"
## (world [x, z] in its zone); yaw in degrees, 0 facing -Z (north), + turning left (Godot's).

const DIR := "res://data/cutscenes/"

var id := ""
var title := ""
var about := ""
var zone := "asagiri"
var origin := Vector2.ZERO
var world_heights := false  # ("heights": "world": every height in the file is the world's: a tunnel's floors aren't the terrain's)
var length := 10.0
var fps := 30
var filter := "clean"  # clean | vhs | gun_cam (CutsceneViewer.FILTERS)
var tod := "day"
var stamp := ""  # (vhs / gun cam) the date stamp burnt into the footage, e.g. "1993.11.07"
var actors: Array = []  # [{id, kind, keys: [...], ...}]
var events: Array = []  # sorted by t
var camera: Array = []  # camera keys, sorted by t
var data := {}


static func path_of(p_id: String) -> String:
	return DIR + p_id + ".json"


static func load_id(p_id: String) -> Cutscene:
	var p := path_of(p_id)
	if not FileAccess.file_exists(p):
		push_error("Cutscene: %s not found" % p)
		return null
	var d = Mods.read_json(p)
	if not d is Dictionary:
		push_error("Cutscene: %s isn't valid JSON" % p)
		return null
	var c := Cutscene.new()
	c._from(p_id, d)
	return c


## Every cutscene on disk: [{id, title, about}], by id.
static func list() -> Array:
	var out := []
	for f in DirAccess.get_files_at(DIR):
		if f.get_extension() != "json":
			continue
		var d = Mods.read_json(DIR + f)
		if d is Dictionary:
			out.append({"id": f.get_basename(), "title": String(d.get("title", f.get_basename())), "about": String(d.get("about", ""))})
	out.sort_custom(func(a, b): return String(a["id"]) < String(b["id"]))
	return out


func _from(p_id: String, d: Dictionary) -> void:
	data = d
	id = p_id
	title = String(d.get("title", p_id))
	about = String(d.get("about", ""))
	zone = String(d.get("zone", zone))
	world_heights = String(d.get("heights", "")) == "world"
	var o = d.get("origin", [0, 0])
	origin = Vector2(float(o[0]), float(o[1]))
	length = float(d.get("length", length))
	fps = int(d.get("fps", fps))
	filter = String(d.get("filter", filter))
	tod = String(d.get("tod", tod))
	stamp = String(d.get("stamp", ""))
	actors = d.get("actors", [])
	for a: Dictionary in actors:
		a["keys"] = _by_time(a.get("keys", []))
	events = _by_time(d.get("events", []))
	camera = _by_time(d.get("camera", []))


## Sorted by time, keeping the file's order among the same time (a shot's last key and the next shot's "cut" key
## share a time: the cut must come second). sort_custom isn't stable, so the order is the tie-break.
static func _by_time(arr: Array) -> Array:
	var idx := []
	for i in arr.size():
		idx.append([float(arr[i]["t"]), i])
	idx.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	var out := []
	for e in idx:
		out.append(arr[e[1]])
	return out


func frames() -> int:
	return int(roundf(length * fps))


func frame_of(t: float) -> int:
	return int(roundf(t * fps))


func t_of(frame: int) -> float:
	return float(frame) / float(fps)


func actor(a_id: String) -> Dictionary:
	for a: Dictionary in actors:
		if String(a.get("id", "")) == a_id:
			return a
	return {}


## Scene-local [x, h, z] (h above the ground) to the world (the ground's height under it added;
## "abs": the height is absolute).
func world(local: Vector3, absolute := false, seabed := false) -> Vector3:
	var wx := origin.x + local.x
	var wz := origin.y + local.z
	# (over the sea a height is above its surface, as a flying TSF holds it: the trailer's run in over the waves;
	# a zone without a sea, the ground as before. "seabed": true on an actor: the ground under the water, wading)
	return Vector3(wx, local.y if absolute or world_heights else (Terrain.height(wx, wz) if seabed else Terrain.surface(wx, wz)) + local.y, wz)


static func _v3(a) -> Vector3:
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func _ease(k: float, how: String) -> float:
	match how:
		"linear":
			return k
		"in":
			return k * k
		"out":
			return k * (2.0 - k)
		"step":
			return 0.0
		_:
			return k * k * (3.0 - 2.0 * k)


## The key span round t: [i, j, k] (k 0..1 between key i and key j, eased by key j's "ease").
static func _span(keys: Array, t: float, dflt_ease := "linear") -> Array:
	var n := keys.size()
	if n == 0:
		return [-1, -1, 0.0]
	if t <= float(keys[0]["t"]):
		return [0, 0, 0.0]
	for j in range(1, n):
		if t < float(keys[j]["t"]):
			var i := j - 1
			var t0 := float(keys[i]["t"])
			var t1 := float(keys[j]["t"])
			var k := (t - t0) / maxf(t1 - t0, 0.0001)
			if bool(keys[j].get("cut", false)):
				k = 0.0  # (a cut: hold the last key until this one, then jump)
			return [i, j, _ease(k, String(keys[j].get("ease", dflt_ease)))]
	return [n - 1, n - 1, 0.0]


## A path through the keys' "at" (Catmull-Rom: smooth through every key; a key's "path": "line" goes
## straight to it). Local, with the height above the ground.
static func _path_at(all_keys: Array, t: float) -> Vector3:
	var keys := all_keys.filter(func(k): return k.has("at"))  # (keys of other channels only: not path points)
	var s := _span(keys, t)
	var i: int = s[0]
	if i < 0:
		return Vector3.ZERO
	var j: int = s[1]
	var k: float = s[2]
	var p1 := _v3(keys[i].get("at", [0, 0, 0]))
	if i == j:
		return p1
	var p2 := _v3(keys[j].get("at", keys[i].get("at", [0, 0, 0])))
	if p1.is_equal_approx(p2):
		return p1  # (a hold: the curve's tangents would carry it off and back over a long one)
	if String(keys[j].get("path", "smooth")) == "line" or bool(keys[j].get("cut", false)):
		return p1.lerp(p2, k)
	var p0 := _v3(keys[i - 1]["at"]) if i > 0 and keys[i - 1].has("at") else p1 - (p2 - p1)
	var p3 := _v3(keys[j + 1]["at"]) if j + 1 < keys.size() and keys[j + 1].has("at") else p2 + (p2 - p1)
	# (the tangents scaled by the spans' lengths in time: uneven key spacing doesn't overshoot)
	var dt := float(keys[j]["t"]) - float(keys[i]["t"])
	var d0 := dt if i == 0 else float(keys[i]["t"]) - float(keys[i - 1]["t"])
	var d1 := dt if j + 1 >= keys.size() else float(keys[j + 1]["t"]) - float(keys[j]["t"])
	var m1 := (p2 - p0) / maxf(dt + d0, 0.0001) * dt
	var m2 := (p3 - p1) / maxf(dt + d1, 0.0001) * dt
	var k2 := k * k
	var k3 := k2 * k
	return (2.0 * k3 - 3.0 * k2 + 1.0) * p1 + (k3 - 2.0 * k2 + k) * m1 + (-2.0 * k3 + 3.0 * k2) * p2 + (k3 - k2) * m2


## A number channel through the keys (keys without it hold the last value): eased as the key says.
static func _num_at(keys: Array, t: float, field: String, dflt: float, angle := false) -> float:
	var prev_t := -INF
	var prev_v := dflt
	var have := false
	var last_t := -INF  # (the key before, of any channel)
	for key: Dictionary in keys:
		if not key.has(field) or not (key[field] is float or key[field] is int):
			last_t = float(key["t"])
			continue
		var kt := float(key["t"])
		var kv := float(key[field])
		if not have:
			# (a channel first set partway through a track: its default until the key before it, then eased
			# in; set on the track's first key: that value from the start)
			if last_t == -INF:
				if t <= kt:
					return kv
				have = true
				prev_t = kt
				prev_v = kv
				continue
			have = true
			prev_t = last_t
			prev_v = dflt
			if t <= prev_t:
				return dflt
		if t < kt:
			var k := clampf((t - prev_t) / maxf(kt - prev_t, 0.0001), 0.0, 1.0)
			k = 0.0 if bool(key.get("cut", false)) else _ease(k, String(key.get("ease", "smooth")))
			if angle:
				return prev_v + wrapf(kv - prev_v, -180.0, 180.0) * k if not key.has("spin") else prev_v + (kv - prev_v) * k
			return lerpf(prev_v, kv, k)
		prev_t = kt
		prev_v = kv
	return prev_v


## The last key at or before t that has `field` (a mode's switch, a "face" target).
static func _last(keys: Array, t: float, field: String, dflt):
	var v = dflt
	for key: Dictionary in keys:
		if float(key["t"]) > t + 0.00001:
			break
		if key.has(field):
			v = key[field]
	return v


## An actor's pose at t: {pos (world), yaw, pitch, roll (radians), vel (world, m/s), mode, keys' extras}.
func pose_at(a: Dictionary, t: float) -> Dictionary:
	var keys: Array = a.get("keys", [])
	var absolute := bool(a.get("abs", false))
	var sb := bool(a.get("seabed", false))
	var lp := _path_at(keys, t)
	var pos := world(lp, absolute, sb)
	var h := 1.0 / 30.0
	var pa := world(_path_at(keys, t - h), absolute, sb)
	var pb := world(_path_at(keys, t + h), absolute, sb)
	var vel := (pb - pa) / (2.0 * h)
	var face = _last(keys, t, "face", "yaw")
	var yaw := deg_to_rad(_num_at(keys, t, "yaw", 0.0, true))
	if face is String and face == "path":
		var hv := Vector2(vel.x, vel.z)
		if hv.length() > 0.5:
			yaw = atan2(-hv.x, -hv.y)
	elif face is String and face != "yaw":
		var other := actor(String(face))
		if not other.is_empty():
			var op := world(_path_at(other.get("keys", []), t), bool(other.get("abs", false)))
			yaw = atan2(-(op.x - pos.x), -(op.z - pos.z)) + deg_to_rad(_num_at(keys, t, "yaw_off", 0.0, true))
	return {"pos": pos, "local": lp, "vel": vel, "yaw": yaw,
		"pitch": deg_to_rad(_num_at(keys, t, "pitch", 0.0)), "roll": deg_to_rad(_num_at(keys, t, "roll", 0.0)),
		"mode": String(_last(keys, t, "mode", a.get("mode", "ground"))),
		"throttle": _num_at(keys, t, "throttle", -1.0), "aim_p": deg_to_rad(_num_at(keys, t, "aim_pitch", 0.0)),
		"aim_y": deg_to_rad(_num_at(keys, t, "aim_yaw", 0.0)), "arms_up": _num_at(keys, t, "arms_up", 0.0),
		"gait": String(_last(keys, t, "gait", "auto"))}


## A point named in the file: an actor's id (its middle: height h up), [x, h, z] local, or
## {"actor": id, "offset": [right, up, back]} in that actor's heading frame.
func point(spec, t: float) -> Vector3:
	if spec is String:
		var a := actor(spec)
		if a.is_empty():
			return world(Vector3.ZERO)
		return pose_at(a, t)["pos"] + Vector3(0, float(a.get("mid", 9.0)), 0)
	if spec is Array:
		return world(_v3(spec))
	if spec is Dictionary:
		var a := actor(String(spec.get("actor", "")))
		var off := _v3(spec.get("offset", [0, 0, 0]))
		if a.is_empty():
			return world(off)
		var p := pose_at(a, t)
		var b := Basis(Vector3.UP, float(p["yaw"])) if not bool(spec.get("hull", false)) else Basis.from_euler(Vector3(p["pitch"], p["yaw"], p["roll"]))
		return p["pos"] + b * Vector3(off.x, off.y, off.z)
	return world(Vector3.ZERO)


## The camera at t: {pos, look, fov, roll, shot (index of its key: a cut changes it)}. Keys: "at" /
## "look" (points, as point()), "fov", "roll" (deg), "shake" (m), "cut": true (no move in from the last
## key: a hard cut at its time), "ease".
func camera_at(t: float) -> Dictionary:
	if camera.is_empty():
		return {"pos": world(Vector3(0, 30, 60)), "look": world(Vector3.ZERO), "fov": 50.0, "roll": 0.0, "shot": 0, "shake": 0.0}
	var s := _span(camera, t, "smooth")
	var i: int = s[0]
	var j: int = s[1]
	var k: float = s[2]
	var a: Dictionary = camera[i]
	var b: Dictionary = camera[j]
	var pa := point(a.get("at", [0, 30, 60]), t)
	var la := point(a.get("look", a.get("at", [0, 0, 0])), t)
	var pb := point(b.get("at", a.get("at", [0, 30, 60])), t)
	var lb := point(b.get("look", a.get("look", [0, 0, 0])), t)
	var shot := i
	if t >= float(b["t"]) - 0.00001:
		shot = j
	return {"pos": pa.lerp(pb, k), "look": la.lerp(lb, k),
		"fov": lerpf(float(a.get("fov", 50.0)), float(b.get("fov", a.get("fov", 50.0))), k),
		"roll": deg_to_rad(lerpf(float(a.get("roll", 0.0)), float(b.get("roll", a.get("roll", 0.0))), k)),
		"shake": lerpf(float(a.get("shake", 0.0)), float(b.get("shake", a.get("shake", 0.0))), k), "shot": shot}


## The events of a kind touching t (started, not over: an event's "dur", default 0 = instant).
func events_at(t: float, what := "") -> Array:
	var out := []
	for e: Dictionary in events:
		if what != "" and String(e.get("do", "")) != what:
			continue
		var et := float(e["t"])
		if et <= t and t <= et + float(e.get("dur", e.get("secs", 0.0))):
			out.append(e)
	return out
