class_name ChaffCallTest
extends Node
## Test (--chaff-call-test, any sortie: --mission=hunt_laser --auto=full, or --mission=captain_wing
## --auto=story for Capt. Kurenai): every AI wingman fires its chaff (Wingman._fire_chaff, the
## exposure's own call) one after another from START s, GAP s apart, and each one's chaff call must
## go out on the radio: chaff_<callsign> (Zero wing chaff_01..03, the captain chaff_KU; a generated
## pilot says it their way, PilotRadio's chaff_out). Prints CHAFFCALL TEST PASS / FAIL lines and quits.
## Add --no-zero for generated pilots in every slot.

const START := 30.0
const GAP := 9.0
const SETTLE := 12.0

var m  # main.gd
var _order: Array = []  # [slot, callsign, radio time fired]
var _next := 0
var _done := false
var _seen := {}
var _airings: Array = []


func setup(main_node) -> void:
	m = main_node


func _physics_process(_dt: float) -> void:
	if _done or m == null or m.radio == null:
		return
	for id in m.radio.started:
		var at := float(m.radio.started[id])
		if not _seen.has(id) or float(_seen[id]) != at:
			_seen[id] = at
			_airings.append([String(id), at])
	var ws: Array = Game.wing.filter(func(w): return w is Wingman and not Net.is_human(int(w.slot)))
	ws.sort_custom(func(a, b): return int(a.slot) < int(b.slot))
	if _next < ws.size() and m.mission_t >= START + GAP * _next:
		var w: Wingman = ws[_next]
		_next += 1
		if not w.alive or w.phase != "mech":
			print("CHAFFCALL %s not flying at %.0f s: skipped" % [w.callsign, m.mission_t])
			return
		_order.append([int(w.slot), String(w.callsign), float(m.radio.t)])
		print("CHAFFCALL %s (slot %d, %s) fires chaff at %.1f s" % [w.callsign, w.slot, "generated" if PilotGen.covers(String(w.callsign)) else "cast", m.mission_t])
		w.chaff_loads = maxi(w.chaff_loads, 1)
		w._fire_chaff(m.lasers, -1)
	elif _next > 0 and _next >= ws.size() and m.mission_t >= START + GAP * (_next - 1) + SETTLE:
		_done = true
		var fails := 0
		for o in _order:
			var id := "chaff_%s" % o[1]
			var got := false
			for a in _airings:
				got = got or (a[0] == id and float(a[1]) >= float(o[2]) - 0.05)
			print("CHAFFCALL TEST %s: %s's call %s aired%s" % ["PASS" if got else "FAIL", o[1], id, "" if got else " (not on the air)"])
			fails += 0 if got else 1
		print("CHAFFCALL TEST %s (%d wingmen)" % ["PASS" if fails == 0 and not _order.is_empty() else "FAIL", _order.size()])
		m.get_tree().quit()
