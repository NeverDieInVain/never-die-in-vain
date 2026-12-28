class_name BarkTruthTest
extends Node
## Test (--bark-truth-test, any sortie, e.g. --mission=hunt_laser --auto=story --invuln): the false barks of the
## Developer's 2026-10-26 playtest (08-15-26 #1 "wingmates reported being hit, not sure if actually true", #3
## "incorrect death bark here, I'm not being eaten"), each case set up for real in the running mission, at the pad
## with no BETA anywhere near. THE BARK CONTEXT (data/bark_context.json, scripts/bark_context.gd) must judge each one
## the way THE BARK AUDIT would if it went out (BarkContext.check is the audit's own test), and the triggers must
## not raise the false ones at all:
##   hit_a    a wingmate struck for nothing (a story floor, a brush that takes no armour): no HITCALL, and its
##            "I'm hit" doesn't fit; the same wingmate really losing armour: HITCALL, and it fits
##   hit_b    a voice with no machine of its own saying "I'm hit" just after the PLAYER was hurt: doesn't fit
##   eat_a    "they're eating me" with nothing at the player's machine: doesn't fit
##   pod_a    the landed pod's armour gone with nobody left at it: "the armour won't hold" at most, never the eaten
##            line or a death; BETA reaching it then: they're in (POD EATEN), and the eaten line fits
## Prints BARKTRUTH <case> PASS / FAIL lines, then BARKTRUTH PASS / FAIL, and quits.

const AT := 14.0  # s into the mission (on the pad, the wing parked, no BETA in reach)

var m  # main.gd
var _done := false
var _fails := 0


func setup(main_node) -> void:
	m = main_node


func _physics_process(_dt: float) -> void:
	if _done or m == null or m.mission_t < AT:
		return
	_done = true
	_run()
	print("BARKTRUTH %s: %d case(s) failed" % ["PASS" if _fails == 0 else "FAIL", _fails])
	m.get_tree().quit()


func _ok(tag: String, ok: bool, detail: String) -> void:
	if not ok:
		_fails += 1
	print("BARKTRUTH %s %s: %s" % [tag, "PASS" if ok else "FAIL", detail])


func _run() -> void:
	var w: Wingman = null
	for x in Game.wing:
		if x is Wingman and x.alive and x.phase == "mech" and not x.hostile:
			w = x
			break
	if w == null:
		_ok("setup", false, "no AI wingmate in the machine")
		return
	var id := "hit_%s" % w.callsign
	var near := int(BarkContext._near(w.pos, 400.0)[0])
	_ok("setup", near == 0, "%s on the pad, %d BETA within 400 m" % [w.callsign, near])
	# hit_a: struck for nothing. The story's floor: the part already at it, so the blow takes nothing.
	var was_said := float(w._said.get(id, -100.0))
	var part := "l_arm"
	var keep := float(w.parts[part])
	w.take_damage(part, 0.0, "ram")  # (a brush with a body that took nothing)
	_ok("hit_a_nothing", float(w._said.get(id, -100.0)) == was_said and BarkContext.check(id, w.callsign) != "",
		"no armour lost: call %s, the context says '%s'" % ["raised" if float(w._said.get(id, -100.0)) != was_said else "not raised", BarkContext.check(id, w.callsign)])
	w.take_damage(part, 12.0, "tank")
	var lost := keep - float(w.parts[part])
	_ok("hit_a_real", lost > 4.0 and float(w._said.get(id, -100.0)) != was_said and BarkContext.check(id, w.callsign) == "",
		"%.0f armour lost: call %s, the context says '%s'" % [lost, "raised" if float(w._said.get(id, -100.0)) != was_said else "NOT raised", BarkContext.check(id, w.callsign)])
	w.parts[part] = keep
	# hit_b: the player hurt, a voice with no machine (no wingmate flies slot 09) claims the hit
	var p = Game.player
	var inv: bool = p.invuln
	p.invuln = false
	var pk := float(p.parts["l_arm"])
	p.take_damage("l_arm", 10.0, "TEST")
	var why_b := BarkContext.check("hit_09", "09")
	_ok("hit_b", why_b != "", "the player hurt, 'hit_09' from a voice with no machine: '%s'" % why_b)
	_ok("me_hit", BarkContext.check("me_hit", "ME") == "", "the player hurt, me_hit: '%s'" % BarkContext.check("me_hit", "ME"))
	p.parts["l_arm"] = pk
	p.invuln = inv
	# eat_a: nothing at the machine
	var why_e := BarkContext.check("me_breached", "ME")
	_ok("eat_a", why_e != "", "me_breached with no BETA at the machine: '%s'" % why_e)
	var why_w := BarkContext.check("breached_%s" % w.callsign, w.callsign)
	_ok("eat_wing", why_w != "", "breached_%s with no BETA at her machine: '%s'" % [w.callsign, why_w])
	# pod_a: the pod's armour gone, nobody at it (LastResort's own siege, its clock run on by hand)
	var lr = m.last_resort
	var ph: String = p.phase
	p.phase = "pod"
	lr.pod_clingers = 0
	lr.pod_hull = 0.0
	lr._pod_open = -1.0
	for i in 40:
		lr._pod_siege(0.1)
	var quiet: bool = lr._death_t < 0.0 and lr._pod_open > LastResort.POD_GETIN
	_ok("pod_a_empty", quiet, "4 s with the armour gone and nobody at it: %s (open %.1f s)" % ["no death, no eaten line" if quiet else "DEATH started (%s)" % lr._death_cause, lr._pod_open])
	lr.pod_clingers = 2
	_ok("pod_a_fits", BarkContext.check("me_breached", "ME") == "", "two gnawing at it: me_breached '%s'" % BarkContext.check("me_breached", "ME"))
	lr._pod_siege(0.1)
	_ok("pod_a_eaten", lr._death_t >= 0.0 and lr._death_cause == "POD BREACHED", "BETA at the open pod: in, %s" % ("dead in %.1f s" % lr._death_t if lr._death_t >= 0.0 else "NOTHING"))
	# (back as it was: no death, the pod whole, the machine's own phase, the lines dropped)
	lr._death_t = -1.0
	lr._death_cause = ""
	lr.pod_clingers = 0
	lr.pod_hull = LastResort.POD_HULL
	lr._pod_open = -1.0
	p.phase = ph
	m.radio.purge()
