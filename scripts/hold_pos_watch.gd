extends RefCounted
## HOLD POSITION (tests, --holdpos-log; the Developer 2026-10-20, THE CAPTAIN'S WING report #9: "we are meant
## to hold but the squad is hanging out way far at the back"): on a hold beat (the story's lead "hold", the
## pilot's "fight", a HOLD area: the beat's marker ring round its waypoint), from SETTLE s into it, twice a
## second each AI pilot of the story's flight up in its machine (Kurenai too) is counted as:
##   in      within the area (marker_r) plus SLACK m: on the line with the player
##   out     past that, but not far
##   back    more than BACK_M m past the area's edge: hanging back (the bug)
## HOLDPOS lines: each hold beat's shares as it ends; the verdict at the mission's end: "HOLDPOS VERDICT
## PASS" with at least VERDICT_IN of the counted time in and at most VERDICT_BACK back. (No class_name:
## preloaded by Story.)

const EVERY := 0.5
const SETTLE := 25.0
const SLACK := 150.0
const BACK_M := 400.0
const VERDICT_IN := 0.7
const VERDICT_BACK := 0.05

var _t := 0.0
var _beat := ""
var _acc := {}  # in / out / back -> wingman-s (this beat)
var _tot := {}
var _final := false


static func counted(wm) -> bool:
	return wm is Wingman and wm.alive and wm.phase == "mech" and not wm.downed and not wm.pinned


func tick(dt: float, s) -> void:
	_t += dt
	if _t < EVERY:
		return
	var step := _t
	_t = 0.0
	var bid := String(s.beat.get("id", ""))
	if bid != _beat:
		_beat_done(s)
		_beat = bid
		_acc = {}
	var r := float(s.beat.get("marker_r", 0.0))
	if s._lead_mode != "hold" or String(s.beat.get("pilot", "")) != "fight" or r <= 0.0 or float(s.beat_t) < SETTLE:
		return
	var c: Vector3 = s._waypoint()
	for wm in s.flight.values():
		if not counted(wm) or s.leader_for(wm) != s.lead:
			continue  # (THE CAPTAIN'S WING's second element out on a job of its own: scripts/captain_element.gd)
		var d := Vector2(wm.pos.x - c.x, wm.pos.z - c.z).length()
		var k := "in" if d <= r + SLACK else ("out" if d <= r + BACK_M else "back")
		_acc[k] = float(_acc.get(k, 0.0)) + step
		_tot[k] = float(_tot.get(k, 0.0)) + step


func _beat_done(s) -> void:
	if _beat == "" or _acc.is_empty():
		return
	LogBatch.out("HOLDPOS %.1f beat %s: %s" % [s.m.mission_t, _beat, _shares(_acc)])


static func _shares(acc: Dictionary) -> String:
	var all := 0.0
	for k in acc:
		all += float(acc[k])
	if all <= 0.0:
		return "-"
	return "in %.0f%%, out %.0f%%, back %.0f%% (%.0f wingman-s)" % [100.0 * float(acc.get("in", 0.0)) / all,
		100.0 * float(acc.get("out", 0.0)) / all, 100.0 * float(acc.get("back", 0.0)) / all, all]


func final(s) -> void:
	if _final:
		return
	_final = true
	_beat_done(s)
	var all := 0.0
	for k in _tot:
		all += float(_tot[k])
	if all <= 0.0:
		LogBatch.out("HOLDPOS VERDICT NONE: no hold beat counted")
		return
	var fin := float(_tot.get("in", 0.0)) / all
	var fback := float(_tot.get("back", 0.0)) / all
	LogBatch.out("HOLDPOS VERDICT %s: %s (in at least %.0f%%, back at most %.0f%%)" % ["PASS" if fin >= VERDICT_IN and fback <= VERDICT_BACK else "FAIL",
		_shares(_tot), VERDICT_IN * 100.0, VERDICT_BACK * 100.0])
