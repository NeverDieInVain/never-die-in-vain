class_name LobbyDance
extends RefCounted
## G IN THE BASE: DANCE (the Developer 2026-12-19: "find all the mixamo dances and rig them to the pilot avatar bodies, hotkey
## to dance"). Mixamo's dances (DanceClip's clips: tools/blender/mixamo_dance_keys.py off the Avatar Project's Rick clips) put
## on a set 4 pilot's own skeleton by Set4Pilot.dance_tick, as the cutscenes' pilots are (DanceClip.apply_figure). G starts
## one, G again the next; walking or a chair stops it (ChibiLobby). Online, the dance and its clock ride on the end of the
## base's state (IsoNet: two more floats, which an older game doesn't read).
## Left out: Gangnam Groove (the Developer 2026-12-19: "a bit cringe"; the hive dance video still has it), Breakdance 1990 (its
## file holds 31 frames, half a second) and Victory (a cheer, not a dance).

const CLIPS := ["bubble_dance", "cherish_pop_dance", "funnydancing_03", "bass_beats"]
const NAMES := ["BUBBLE DANCE", "POP DANCE", "FUNNY DANCE", "BASS BEATS"]
const TRAVEL := 0.35  # of the dancer's wander about the floor (she stays about where she stood)
const BLEND := 0.35  # s from the pose she was in (and from one dance to the next)
const BLEND_OUT := 0.25  # s back into her own clips when it ends
## SHIFT IN THE BASE: SPRINT (talos1279 on Discord 2026-12-19, "the current running speed is too slow"; the Developer: "shift as
## the fast run/sprint" off a Mixamo running animation). Mixamo's Sprint (Asset Packs Purchased/mixamo/Sprint.fbx ->
## assets/anim/dance/sprint.json) on the same path as a dance, its own travel dropped (the walker moves her) and played at
## the rate that puts her feet down at SPRINT_SPEED (Set4Pilot works it out from her own legs). Chibi.move SPRINT_MOVE marks
## it, here and on the wire (IsoNet's move: an older game sees a run); nobody else's walk is above SPRINT_AT.
const SPRINT := "sprint"
const SPRINT_SPEED := 4.6  # m/s (16.6 km/h; the old Shift run was 2.7, the walk 1.25)
const SPRINT_MOVE := 1.3
const SPRINT_AT := 1.15
const SPRINT_BLEND := 0.12


## How much of the clip's own wander she keeps, and how long it takes to blend in.
static func travel(c: String) -> float:
	return 0.0 if c == SPRINT else TRAVEL


static func blend(c: String) -> float:
	return SPRINT_BLEND if c == SPRINT else BLEND


## The clip's own travel, leg lengths a second (DanceClip's "h", start to end): the sprint's stride.
static func stride(c: String) -> float:
	var d := DanceClip.clip(c)
	var ks: Array = d.get("keys", [])
	if ks.size() < 2 or float(d.get("length", 0.0)) <= 0.0:
		return 0.0
	var a: Array = ks[0]["h"]
	var b: Array = ks[-1]["h"]
	return Vector2(float(b[0]) - float(a[0]), float(b[2]) - float(a[2])).length() / float(d["length"])


## The dance after c ("" or the last: the first).
static func next(c: String) -> String:
	return CLIPS[(CLIPS.find(c) + 1) % CLIPS.size()]


static func name_of(c: String) -> String:
	var i := CLIPS.find(c)
	return NAMES[i] if i >= 0 else ""


## On the wire: 0 none, else its place + 1.
static func code(c: String) -> int:
	return CLIPS.find(c) + 1


static func from_code(n: int) -> String:
	return CLIPS[n - 1] if n >= 1 and n <= CLIPS.size() else ""
