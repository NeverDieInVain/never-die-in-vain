class_name Set4Motion
extends RefCounted
## HOW A PILOT IN THE BASE GOES FROM ONE CLIP TO THE NEXT (data/pilot_motion.json, which a mod patches: docs/MODDING.md "Pilot
## motion"): the blend's length, where the new clip starts, its speed, and the speeds she walks, jogs and sprints above.
## Set4Pilot.drive asks at every change of clip, and dance_tick for the sprint the game lays over her clips (LobbyDance).
## "clips" goes by the clip she goes to, under the name the pack has it by (Walk, ual2/Idle_FoldArms), "*" for every
## clip; a row's "from" holds the same values for one clip she comes from. The nearest row that has a value gives it (_rows).
## Only this machine's drawing: nothing on the wire, and not in the gameplay key (Mods.LOCAL_ONLY).

const PATH := "res://data/pilot_motion.json"
const ANY := "*"
const STEP := "step"  # a "start": the point of the step she's in
const STEPS := ["walk", "jog_fwd", "sprint"]
const STATES := ["idle", "idle_talking", "sitting_idle", "sitting_talking"] + STEPS  # Set4Pilot.drive's; the rest are IsoLife's (play_clip)
const RANGE := {"blend": [0.0, 3.0], "start": [0.0, 1.0], "speed": [0.1, 4.0], "above": [0.0, 5.0]}
## The game's own (the file it ships holds these), under whatever a mod's file leaves out.
const GAME := {
	ANY: {"blend": 0.2, "start": 0.0, "speed": 1.0, "from": {"sprint": {"blend": LobbyDance.BLEND_OUT}}},
	"walk": {"above": 0.05},
	"jog_fwd": {"above": 0.62},  # (the lounge's walk is ~0.55, its run 1.0)
	"sprint": {"above": LobbyDance.SPRINT_AT, "blend": LobbyDance.SPRINT_BLEND},
}

static var _clips := {}  # GAME with the file laid over it, checked
static var _laid := {}  # (_stride, of the sprint LobbyDance lays over her)


## A clip's row in the table: its pack name, or its name on a pilot's player ("x/ual2_idle_foldarms": Set4Pilot.pack_clip).
static func key(clip: String) -> String:
	return clip.trim_prefix("x/").replace("/", "_").to_lower()


static func num(to: String, from: String, what: String) -> float:
	return float(_value(to, from, what))


## Above this Chibi.move she walks, jogs or sprints (`clip`).
static func above(clip: String) -> float:
	_load()
	return _clips[clip]["above"]


static func _value(to: String, from: String, what: String) -> Variant:
	for row: Dictionary in _rows(to, from):
		if row.has(what):
			return row[what]
	return GAME[ANY][what]


static func _rows(to: String, from: String) -> Array:
	_load()
	var out := []
	for k in [to, ANY]:
		var row: Dictionary = _clips.get(k, {})
		out.append((row.get("from", {}) as Dictionary).get(from, {}))
		out.append(row)
	return out


# --- where the new clip starts ---

## Where the clip a pilot goes to starts (s): a part of it, or the point of the step she was in last frame.
static func start(p: Set4Pilot, to: String, length: float) -> float:
	var from := key(p._seen)
	var v = _value(to, from, "start")
	if not v is String:
		return float(v) * length
	if to not in STEPS or from not in STEPS:
		return 0.0
	var was := _stride(p, from)
	var now := _stride(p, to)
	if was.is_empty() or now.is_empty():
		return 0.0
	var step := fposmod(p._seen_at / was.length * was.steps - was.at, 1.0)
	return fposmod((step + now.at) / now.steps, 1.0) * length


## The steps in her walk, jog or sprint (her own clip, else the one LobbyDance lays over her), off the swing of the thighs:
## {length: s, steps: pairs of steps in a loop, at: where in a pair the left leg is furthest forward, 0 to 1}; {} if they don't swing.
static func _stride(p: Set4Pilot, clip: String) -> Dictionary:
	if not p.ap.has_animation(clip):
		if _laid.is_empty():
			_laid = _measure(DanceClip.length(clip), func(t: float) -> float:
				var q: Dictionary = DanceClip.sample(clip, t).get("q", {})
				return ((q["thigh_l"] * Vector3.DOWN) - (q["thigh_r"] * Vector3.DOWN)).dot(Vector3.FORWARD) if q else 0.0)
		return _laid
	var a := p.ap.get_animation(clip)
	if not a.has_meta("stride"):
		var ahead := (p._chain(p._sk).basis.inverse() * Vector3.BACK).normalized()
		var legs := ["thigh_l", "calf_l", "thigh_r", "calf_r"].all(func(b): return p._sk.find_bone(b) >= 0)
		a.set_meta("stride", _measure(a.length, func(t: float) -> float: return (_thigh(p, a, "l", t) - _thigh(p, a, "r", t)).dot(ahead)) if legs else {})
	return a.get_meta("stride")


static func _measure(length: float, swing: Callable) -> Dictionary:
	var best := Vector2.ZERO
	var steps := 0
	for k in range(1, 5):  # (the swing's strongest beat: once a loop, twice ..)
		var v := Vector2.ZERO
		for i in 32:
			v += Vector2.from_angle(TAU * k * i / 32.0) * float(swing.call(length * i / 32.0)) / 16.0
		if v.length() > best.length():
			best = v
			steps = k
	return {"length": length, "steps": steps, "at": fposmod(best.angle() / TAU, 1.0)} if best.length() > 0.1 else {}


## Which way a thigh points at t in a clip, in the skeleton's frame.
static func _thigh(p: Set4Pilot, a: Animation, side: String, t: float) -> Vector3:
	var sk := p._sk
	var b := sk.find_bone("thigh_" + side)
	var dir := sk.get_bone_rest(sk.find_bone("calf_" + side)).origin.normalized()
	while b >= 0:
		var i := a.find_track(NodePath("%s:%s" % [p.model.get_path_to(sk), sk.get_bone_name(b)]), Animation.TYPE_ROTATION_3D)
		dir = (a.rotation_track_interpolate(i, t) if i >= 0 else sk.get_bone_rest(b).basis.get_rotation_quaternion()) * dir
		b = sk.get_bone_parent(b)
	return dir


# --- the file ---

static func _load() -> void:
	if not _clips.is_empty():
		return
	_clips = GAME.duplicate(true)
	var d = Mods.read_json(PATH)
	if not d is Dictionary:
		_note("", "not a JSON object: the game's own numbers are used")
		return
	for k: String in d:
		if k == "clips" and d[k] is Dictionary:
			for clip: String in d[k]:
				if clip == ANY or _named(clip, "clips." + clip):
					_row(clip, d[k][clip], "clips." + clip)
		elif k == "clips":
			_note(k, "must be an object: left out")
		elif k != "about" and not k.begins_with("_"):
			_note(k, "isn't one the game knows: left out")


## Whether a row's name is a clip's ("_..": a comment).
static func _named(clip: String, at: String) -> bool:
	if clip.begins_with("_"):
		return false
	if key(clip) in STATES or Set4Pilot.has_clip(clip):
		return true
	_note(at, "no clip is called \"%s\": left out" % clip.left(60))
	return false


## A clip's values laid over what's there, `from` the row of a pair.
static func _row(clip: String, src, at: String, from := "") -> void:
	if not src is Dictionary:
		_note(at, "must be an object: left out")
		return
	var to: Dictionary = _clips.get_or_add(key(clip), {})
	if from != "":
		to = (to.get_or_add("from", {}) as Dictionary).get_or_add(key(from), {})
	for k: String in src:
		if k == "from" and from == "" and not src[k] is Dictionary:
			_note(at + ".from", "must be an object: left out")
		elif k == "from" and from == "":
			for f: String in src[k]:
				if _named(f, "%s.from.%s" % [at, f]):
					_row(clip, src[k][f], "%s.from.%s" % [at, f], f)
		elif RANGE.has(k) and (k != "above" or (from == "" and key(clip) in STEPS)):
			var v = _checked(k, src[k], key(clip), at + "." + k)
			if v != null:
				to[k] = v
		elif not k.begins_with("_"):
			_note(at + "." + k, "isn't one the game knows here: left out")


static func _checked(k: String, v, clip: String, at: String) -> Variant:
	if k == "start" and v is String and v == STEP:
		if clip == ANY or clip in STEPS:
			return v
		_note(at, "\"step\" is for Walk, Jog_Fwd and Sprint: left out")
		return null
	if not (v is float or v is int) or not is_finite(float(v)):
		_note(at, "must be a number%s: left out" % (" or \"step\"" if k == "start" else ""))
		return null
	var n := clampf(float(v), RANGE[k][0], RANGE[k][1])
	if n != float(v):
		_note(at, "%s -> %s (%s to %s)" % [v, n, RANGE[k][0], RANGE[k][1]])
	return n


static func _note(at: String, s: String) -> void:
	var text := (at + " " + s).strip_edges()
	print("PILOT MOTION: " + text)
	Mods.problem_in(PATH, text, at)
