extends RefCounted
## WING MODES (tests, --wingmode-log; the Developer 2026-10-19, THE CAPTAIN'S WING reports #21 / #25: "no one
## is moving in NOE just walking slowly", "walking home again"): how the AI flight moves while the story's
## lead is in transit (a route / climb / flee leg that isn't a fight beat) and on the way home (an RTB beat's
## legs), from when the lead's order has been said (ORDER PACE) on. Twice a second each AI wingman of the story's flight that's free to fly (up, in its machine, not
## down / pinned / swarmed / panicking / parked / waiting its turn after an order) is counted as:
##   noe    NOE flight (formation flight on the deck)
##   hover  jump mode up on the units (the NOE auto-cancel at near zero motion, a hop, a fly-over)
##   skim   on the ground at speed (boost-skimming, a run past RUN_SPEED)
##   walk   on the legs, walking or running
##   stand  on the legs, stopped
## WINGMODE lines: each transit / RTB beat's share as it ends, the running totals, and a verdict: the transit
## and RTB time mostly NOE (VERDICT_NOE or more) and little of it on the legs (walk + stand + skim at most
## VERDICT_GROUND): "WINGMODE VERDICT PASS" / "FAIL". (No class_name: preloaded by Story.)
## The fights too (the Developer 2026-11-20, THE CULL: "were your runs flying hard and using jump mode a lot for fighting or
## was there fighting on foot"): the same shares while the story's pilot is "fight" (a hunt's ring, a fight beat), on the
## TOTAL line as "fight:", outside the verdict.

const EVERY := 0.5
const VERDICT_NOE := 0.6
const VERDICT_GROUND := 0.2
const MODES := ["noe", "hover", "skim", "walk", "stand"]

var _t := 0.0
var _tot := {"transit": {}, "rtb": {}}  # phase -> mode -> s
var _fight := {}  # mode -> s (the story's pilot "fight": outside the verdict)
var _beat_acc := {}  # mode -> s (this beat)
var _beat := ""
var _beat_ph := ""
var _sum_t := 0.0


static func mode_of(wm) -> String:
	var hs := Vector2(wm.vel.x, wm.vel.z).length()
	if wm.noe:
		return "noe"
	if wm.agl > 3.0:
		return "hover"
	if hs < 1.0:
		return "stand"
	return "walk" if hs <= PilotMech.RUN_SPEED + 3.0 else "skim"


## "transit" | "rtb" | "" (not counted) for the story's lead now.
static func phase_of(s) -> String:
	if not (s._lead_mode in ["route", "climb", "flee"]) or s._cover or String(s.beat.get("pilot", "")) == "fight":
		return ""
	if OrderPace.pending(s._order_tk):
		return ""  # (the order's still being said: the flight carries on as it was, standing or not: ORDER PACE)
	return "rtb" if String(s.beat.get("id", "")).contains("rtb") else "transit"


static func counted(wm) -> bool:
	return wm is Wingman and wm.alive and wm.phase == "mech" and not wm.downed and not wm.pinned and wm.latched == 0 \
		and wm.panic == "" and not wm.story_park and wm.go_delay <= 0.0 and not wm.jump_lost and not wm.flamed_out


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
		_beat_acc = {}
	var ph := phase_of(s)
	if ph == "":
		if String(s._pilot) == "fight" or String(s.beat.get("pilot", "")) == "fight":
			for wm in s.flight.values():
				if counted(wm):
					var mf := mode_of(wm)
					_fight[mf] = float(_fight.get(mf, 0.0)) + step
		return
	_beat_ph = ph
	for wm in s.flight.values():
		if not counted(wm):
			continue
		var mo := mode_of(wm)
		_beat_acc[mo] = float(_beat_acc.get(mo, 0.0)) + step
		_tot[ph][mo] = float((_tot[ph] as Dictionary).get(mo, 0.0)) + step
	_sum_t += step
	if _sum_t >= 30.0:
		_sum_t = 0.0
		summary(s)


func _beat_done(s) -> void:
	if _beat == "" or _beat_acc.is_empty():
		return
	LogBatch.out("WINGMODE %.1f beat %s (%s): %s" % [s.m.mission_t, _beat, _beat_ph, _shares(_beat_acc)])
	summary(s)


static func _shares(acc: Dictionary) -> String:
	var all := 0.0
	for k in acc:
		all += float(acc[k])
	if all <= 0.0:
		return "-"
	var out := []
	for k in MODES:
		out.append("%s %.0f%%" % [k, 100.0 * float(acc.get(k, 0.0)) / all])
	return "%s (%.0f wingman-s)" % [", ".join(out), all]


## The mission's over (main.gd, at its MISSION STATUS): the totals and the verdict.
var _final := false


func final(s) -> void:
	if _final:
		return
	_final = true
	summary(s, true)


func summary(s, verdict := false) -> void:
	var both := {}
	for ph in _tot:
		for k in _tot[ph]:
			both[k] = float(both.get(k, 0.0)) + float(_tot[ph][k])
	var all := 0.0
	for k in both:
		all += float(both[k])
	if all <= 0.0 and _fight.is_empty():
		return
	if all <= 0.0:
		LogBatch.out("WINGMODE %.1f TOTAL fight: %s" % [s.m.mission_t, _shares(_fight)])
		return
	var noe := float(both.get("noe", 0.0)) / all
	var ground := (float(both.get("walk", 0.0)) + float(both.get("stand", 0.0)) + float(both.get("skim", 0.0))) / all
	LogBatch.out("WINGMODE %.1f TOTAL transit: %s | rtb: %s | fight: %s" % [s.m.mission_t, _shares(_tot["transit"]), _shares(_tot["rtb"]), _shares(_fight)])
	if not verdict:
		return  # (a running total: the verdict's at the end, so a QA sweep reads only the one)
	LogBatch.out("WINGMODE VERDICT %s: NOE %.0f%% (at least %.0f%%), on the legs %.0f%% (at most %.0f%%) of %.0f wingman-s in transit and RTB" % [
		"PASS" if noe >= VERDICT_NOE and ground <= VERDICT_GROUND else "FAIL", noe * 100.0, VERDICT_NOE * 100.0, ground * 100.0, VERDICT_GROUND * 100.0, all])
