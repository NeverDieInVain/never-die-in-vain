extends SceneTree
## The multiplayer guard's rules (scripts/net_guard.gd), no connection needed:
##   godot --headless --path . -s tools/net_guard_test.gd
## Prints NETGUARD PASS / FAIL lines, exit 1 on any failure.

var _bad := 0


func _init() -> void:
	_run.call_deferred()


func _ok(what: String, ok: bool) -> void:
	print("NETGUARD %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_bad += 1


func _run() -> void:
	await process_frame
	var G = load("res://scripts/net_guard.gd")
	var net = root.get_node("Net")
	var pilots = root.get_node("Pilots")
	# looks
	var evil := {"look": {"body_file": "//1.2.3.4/x/y", "hair": "#112233", "eyes": Color.RED, "skin": 2, "x": "\\\\h\\s", "y": "C:/a", "z": "../a", "f": NAN,
		"cos": {"hat": "cap", "p": "//h/s"}}, "deep": [{"iso_look": {"set4": "//h/s/a.glb"}}]}
	G.clean_looks(evil)
	var l: Dictionary = evil["look"]
	_ok("a look keeps its plain values", l.get("hair") == "#112233" and l.get("eyes") == Color.RED and l.get("skin") == 2 and l["cos"] == {"hat": "cap"})
	_ok("a look loses its paths", l.size() == 4)
	var s4: String = evil["deep"][0]["iso_look"]["set4"]
	_ok("a model path that isn't ours becomes the stock one", s4.begins_with("res://") and ResourceLoader.exists(s4))
	_ok("a real model path stays", G.clean_look({"set4": s4})["set4"] == s4)
	var mine: Dictionary = pilots.me.get("look", {})
	_ok("a real look comes through whole", G.clean_look(mine) == mine)
	# records
	net.role = "host"
	pilots.server["pilot_roster"] = {"members": [{"id": "ai-1", "status": "active"}, {"id": "ai-2", "status": "kia"}]}
	pilots.me["id"] = "host-1"
	var hello := {"id": "g-1", "slots": ["host-1", "ai-1", "g-2"]}
	net._guest_record_ok(3, "hello", hello)
	_ok("a hello can't list the host's or the AI's pilots", hello["slots"] == ["g-2"])
	for id in ["host-1", "ai-1", "ai-2", "zero:kagari"]:
		net._guest_record_ok(3, "hello", {"id": id})
		_ok("no death record for %s" % id, not net._guest_record_ok(3, "kia", {"id": id}))
	net._guest_record_ok(2, "hello", {"id": "g-1"})
	_ok("no death record for another guest's pilot", not net._guest_record_ok(2, "kia", {"id": "g-1"}))
	var rec := {"id": "g-1", "name": "A", "kills": 12.0, "generated": true, "zero": "kagari", "junk": "x".repeat(900), "look": {"body_file": "//h/s", "skin": 1}}
	_ok("a guest's own death record is taken", net._guest_record_ok(3, "kia", rec))
	_ok("... with known fields only", rec["kills"] == 12 and not rec.has("generated") and not rec.has("zero") and not rec.has("junk") and rec["look"] == {"skin": 1})
	var n := 0
	for i in 60:
		n += 1 if net._guest_record_ok(3, "kia", {"id": "g-1"}) else 0
	_ok("death records are capped (%d more taken)" % n, n == net.RECORDS_HOUR - 1)
	_ok("a guest's room claim is taken", net._guest_record_ok(3, "claim", {"room": 5, "pilot": {"id": "g-1", "name": "A"}}))
	_ok("a room that isn't one is refused", not net._guest_record_ok(3, "claim", {"room": 5000, "pilot": {"id": "g-1", "name": "A"}}))
	# effects
	var o := Vector3.ZERO
	_ok("own self-destruct", G.guest_fx_ok("blast", o, Vector3(75, 3, 1), true, false))
	_ok("own wreck going up", G.guest_fx_ok("blast", o, Vector3(30, 3, 0.55), true, false))
	_ok("a dance: your own machine only", G.guest_fx_ok("dance", Vector3(3, 1, 0), o, true, false) and not G.guest_fx_ok("dance", Vector3(2, 1, 0), o, false, false) and G.fx_slot("dance", Vector3(3, 1, 0), o) == 3)
	_ok("no huge blast", not G.guest_fx_ok("blast", o, Vector3(9000, 3, 1), true, false))
	_ok("no blast for someone else", not G.guest_fx_ok("blast", o, Vector3(75, 2, 1), false, false))
	_ok("weapons order: the lead's only", G.guest_fx_ok("wpn", o, o, true, true) and not G.guest_fx_ok("wpn", o, o, true, false))
	_ok("no lead order, Fort-class blow or wall damage from a guest", not (G.guest_fx_ok("lord", o, o, true, true) or G.guest_fx_ok("ftk", o, o, true, true) or G.guest_fx_ok("wall", o, o, true, true)))
	_ok("hive: rounds yes, a stab no", G.guest_fx_ok("hv", Vector3(6, 0, 3), o, true, false) and not G.guest_fx_ok("hv", Vector3(10, 0, 3), o, true, false))
	_ok("beams, booms and hits still go", G.guest_fx_ok("beam", o, o, false, false) and G.guest_fx_ok("boom", o, Vector3(0.6, 0, 0), false, false) and G.guest_fx_ok("fthit", Vector3(1, 40, 1), o, false, false))
	_ok("slots read from the right place", G.fx_slot("blast", o, Vector3(75, 3, 1)) == 3 and G.fx_slot("podg", Vector3(1, 0, 4), o) == 4)
	print("NETGUARD %s" % ("ALL PASS" if _bad == 0 else "%d FAILED" % _bad))
	quit(1 if _bad else 0)
