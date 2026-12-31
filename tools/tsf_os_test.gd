extends SceneTree
## The TSF OS (scripts/tsf_os.gd): what the console makes of a typed line, the presets, what's saved. On test saves, no sortie.
##   Godot --headless --path . -s tools/tsf_os_test.gd -- --auto=none
var bad := 0
var n := 0


func _initialize():
	_run.call_deferred()


func ck(what: String, got, want) -> void:
	n += 1
	if str(got) != str(want):
		bad += 1
		print("TSF OS TEST FAIL %s\n   got  %s\n   want %s" % [what, got, want])


## (a dictionary's keys in one order: the two are compared as text)
func _sorted(d: Dictionary) -> Dictionary:
	var ks := d.keys()
	ks.sort()
	var out := {}
	for k in ks:
		out[k] = d[k]
	return out


func _run():
	var os = load("res://scripts/tsf_os.gd")
	var pilots = root.get_node("Pilots")
	if not pilots._testing:
		print("TSF OS TEST FAIL: not on test saves")
		quit(1)
		return
	# line -> what it asks for
	for c in [
		["pylonLR firemode burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["set the left pylon to burst", {"sides": [0, 2], "mode": "burst"}],
		["PYLON R SEMI", {"sides": [1, 3], "mode": "semi"}], ["pylons burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["all pylons burst", {"sides": [0, 1, 2, 3], "mode": "burst"}],
		["pylon all burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["pylon l/r burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["pylonleft burst", {"sides": [0, 2], "mode": "burst"}],
		["pylon lr fire mode auto", {"sides": [0, 1, 2, 3], "mode": "auto"}], ["pylon full auto", {"sides": [0, 1, 2, 3], "mode": "auto"}], ["pylon semi-auto", {"sides": [0, 1, 2, 3], "mode": "semi"}],
		["pintles 3 round burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["pintles 3-burst", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["slave pintles to handhelds", {"sides": [0, 1, 2, 3], "mode": "follow"}],
		["pylon follow hands", {"sides": [0, 1, 2, 3], "mode": "follow"}], ["pylon lr firmode brust", {"sides": [0, 1, 2, 3], "mode": "burst"}],
		["pylon L range 300", {"sides": [0, 2], "range": 300}], ["pylon range 300m", {"sides": [0, 1, 2, 3], "range": 300}], ["range 0.5km", {"sides": [0, 1, 2, 3], "range": 500}],
		["range 1 km", {"sides": [0, 1, 2, 3], "range": 1000}], ["pylon range full", {"sides": [0, 1, 2, 3], "range": 0}], ["pylon range off", {"sides": [0, 1, 2, 3], "range": 0}],
		["pylon range 9000", {"sides": [0, 1, 2, 3], "range": 0}], ["pylon range 10", {"sides": [0, 1, 2, 3], "range": 50}], ["max range 400", {"sides": [0, 1, 2, 3], "range": 400}],
		["pylon R target tanks", {"sides": [1, 3], "targets": ["tank"]}], ["target lasers and tanks", {"sides": [0, 1, 2, 3], "targets": ["laser", "tank"]}],
		["target only tank class", {"sides": [0, 1, 2, 3], "targets": ["tank"]}], ["pylon target all", {"sides": [0, 1, 2, 3], "targets": []}], ["shoot everything", {"sides": [0, 1, 2, 3], "targets": []}],
		["ignore destroyers", {"sides": [0, 1, 2, 3], "targets": ["laser", "grappler", "tank", "special", "warrior"]}], ["target all but tanks", {"sides": [0, 1, 2, 3], "targets": ["laser", "grappler", "destroyer", "special", "warrior"]}],
		["fire on tanks", {"sides": [0, 1, 2, 3], "targets": ["tank"]}],
		["pylon lr burst range 300 target tanks", {"sides": [0, 1, 2, 3], "mode": "burst", "range": 300, "targets": ["tank"]}],
		["pylon auto on", {"sides": [0, 1, 2, 3], "autofire": "on"}], ["autofire off", {"sides": [0, 1, 2, 3], "autofire": "off"}], ["turn auto fire on", {"sides": [0, 1, 2, 3], "autofire": "on"}],
		["autofire", {"sides": [0, 1, 2, 3], "autofire": "flip"}], ["pylonauto on", {"sides": [0, 1, 2, 3], "autofire": "on"}], ["autofire burst", {"sides": [0, 1, 2, 3], "mode": "burst"}],
		["set burst on left pylon", {"sides": [0, 2], "mode": "burst"}],
		["pylon reset", {"sides": [0, 1, 2, 3], "reset": true}], ["left pylon standard", {"sides": [0, 2], "reset": true}], ["reset pylon range", {"sides": [0, 1, 2, 3], "range": 0}],
		["pylon 1 burst", {"sides": [0], "mode": "burst"}], ["pylon2 semi", {"sides": [1], "mode": "semi"}], ["pylon 1 and 2 semi", {"sides": [0, 1], "mode": "semi"}],
		["pylon 3 semi", {"sides": [2], "mode": "semi"}], ["extra pylons burst", {"sides": [2, 3], "mode": "burst"}], ["extra left pylon burst", {"sides": [2], "mode": "burst"}],
		["pylon burst 3", {"sides": [0, 1, 2, 3], "mode": "burst"}], ["pylon 1 range 300", {"sides": [0], "range": 300}],
		["pylon priority lasers grapplers tanks", {"sides": [0, 1, 2, 3], "first": ["laser", "grappler", "tank"]}], ["pylon l priority tanks lasers", {"sides": [0, 2], "first": ["tank", "laser"]}],
		["target priority lasers", {"sides": [0, 1, 2, 3], "first": ["laser"]}], ["tanks first", {"sides": [0, 1, 2, 3], "first": ["tank"]}], ["lasers before tanks", {"sides": [0, 1, 2, 3], "first": ["laser", "tank"]}],
		["prioritise grapplers over tanks", {"sides": [0, 1, 2, 3], "first": ["grappler", "tank"]}], ["pylon priority off", {"sides": [0, 1, 2, 3], "first": []}], ["reset pylon priority", {"sides": [0, 1, 2, 3], "first": []}],
		["pylon target tanks grapplers priority grapplers", {"sides": [0, 1, 2, 3], "targets": ["grappler", "tank"], "first": ["grappler"]}],
		["pylon 120mm grapplers", {"sides": [0, 1, 2, 3], "big": ["grappler"]}], ["120mm target grapplers", {"sides": [0, 1, 2, 3], "big": ["grappler"]}], ["use the 120 mm on grapplers and destroyers", {"sides": [0, 1, 2, 3], "big": ["grappler", "destroyer"]}],
		["pylon 1 120mm all", {"sides": [0], "big": ["laser", "grappler", "tank", "destroyer", "special", "warrior"]}], ["pylon 120mm off", {"sides": [0, 1, 2, 3], "big": []}], ["pylon 36mm only", {"sides": [0, 1, 2, 3], "big": []}],
		["target soldiers", {"sides": [0, 1, 2, 3], "targets": ["warrior"]}], ["target big beta", {"sides": [0, 1, 2, 3], "targets": ["special"]}], ["ignore forts", {"sides": [0, 1, 2, 3], "targets": ["laser", "grappler", "tank", "destroyer", "warrior"]}],
			["pylon 120mm", {"sides": [0, 1, 2, 3], "big": ["laser", "grappler", "tank", "destroyer", "special", "warrior"]}], ["pylon lr 120mm on", {"sides": [0, 1, 2, 3], "big": ["laser", "grappler", "tank", "destroyer", "special", "warrior"]}], ["autofire 120mm on", {"sides": [0, 1, 2, 3], "big": ["laser", "grappler", "tank", "destroyer", "special", "warrior"]}], ["pylon 120mm on grapplers", {"sides": [0, 1, 2, 3], "big": ["grappler"]}],
		["pylon 120mm except tanks", {"sides": [0, 1, 2, 3], "big": ["laser", "grappler", "destroyer", "special", "warrior"]}], ["autofire 120mm off", {"sides": [0, 1, 2, 3], "big": []}],
		["pylon lr burst target tanks grapplers priority grapplers 120mm grapplers range 400", {"sides": [0, 1, 2, 3], "mode": "burst", "range": 400, "targets": ["grappler", "tank"], "first": ["grappler"], "big": ["grappler"]}],
	]:
		ck(c[0], _sorted(os.parse_pylon(c[0])), _sorted(c[1]))
	ck("pylon 3 burst, four arms", os.parse_pylon("pylon 3 burst", [0, 1, 2, 3]), {"sides": [2], "mode": "burst"})
	ck("pylon 3 round burst, four arms", os.parse_pylon("pylons 3 round burst", [0, 1, 2, 3]), {"sides": [0, 1, 2, 3], "mode": "burst"})
	# the machine's own: line -> a setting and its value
	for c in [["zoom 10", "zoom", 10], ["default zoom x20", "zoom", 20], ["set zoom key to 10x", "zoom", 10], ["zoom 9", "zoom", 10], ["zoom reset", "zoom", 5], ["hands firemode burst", "hands", "burst"],
			["hands semi", "hands", "semi"], ["rifles full auto", "hands", "auto"], ["warn ammo 30", "ammo", 30], ["ammo warning 45%", "ammo", 45], ["warn me when ammo is 30", "ammo", 45], ["warn ammo off", "ammo", 0],
			["warn ammo reset", "ammo", 20], ["warn fuel 40", "fuel", 40], ["low fuel warning 35", "fuel", 35], ["warn fuel 10", "fuel", 35], ["hud brightness 80", "hud", 80], ["hud 10", "hud", 40], ["hud full", "hud", 100],
			["pylon camera off", "cam", false], ["pintle auto cam on", "cam", true], ["start pylons out", "out", "out"], ["start with the pylons auto", "out", "auto"], ["start pylons stowed", "out", ""],
			["missiles priority lasers grapplers", "locks", ["laser", "grappler"]], ["missile priority soldiers tsf", "locks", ["warrior", "tsf"]], ["missiles priority off", "locks", []]]:
		var said = os.run(c[0], null)["lines"]
		ck("machine: " + c[0] + " " + str(said), os.sys[c[1]], c[2])
		ck("pylons left alone: " + c[0], os.cur, os._four())
	for c in [["name raijin", "RAIJIN"], ["name", "RAIJIN"], ["rename  Old Iron 2 ", "OLD IRON 2"], ["name 雷神", "雷神"], ["name 100% %s zoom 10", "100% %S ZOOM 10"], ["name off", ""]]:
		os.run(c[0], null)
		ck(c[0], os.os_name, c[1])
		ck("saved: " + c[0], os.own_name(), c[1])
	ck("a name isn't a command", os.sys["zoom"], 5)
	os.run("name raijin", null)
	os.run("save as named", null)
	ck("a preset leaves the name", os.own_name(), "RAIJIN")
	os.run("lights off", null)
	ck("lights off", os.lamps, false)
	os.run("turn the lights on", null)
	ck("lights on", os.lamps, true)
	for c in [["lights auto", true], ["lights auto off", false], ["flashlight on when dark", true], ["lights manual", false]]:
		os.run(c[0], null)
		ck(c[0], os.sys["light"], c[1])
		ck("the lamp itself left alone: " + c[0], os.lamps, true)
	os.boot()
	ck("off at the start", os.lamps, false)
	os.lamps_tick(false, true)
	ck("by key only: dark leaves it", os.lamps, false)
	os.run("lights auto", null)
	os.lamps_tick(false, true)
	ck("auto: on in the dark", os.lamps, true)
	os.run("lights off", null)
	os.lamps_tick(false, true)
	ck("auto: the key holds", os.lamps, false)
	os.lamps_tick(false, false)
	os.lamps_tick(false, true)
	ck("auto: dark again", os.lamps, true)
	os.lamps_tick(false, false)
	ck("auto: off in the light", os.lamps, false)
	os.run("lights auto off", null)
	os.lamps_tick(true, false)
	ck("underground: on whatever's chosen", os.lamps, true)
	for l in ["zoom", "warn 30", "warn ammo", "hud", "missiles", "start", "start pylons", "right hand semi", "hands", "lights flibber", "zoom flibber 10"]:
		var was := str(os.sys) + str(os.cur)
		ck("answers: " + l, (os.run(l, null)["lines"] as Array).size() > 0, true)
		if l != "lights flibber":
			ck("unchanged: " + l, str(os.sys) + str(os.cur), was)
	ck("lights flibber", os.lamps, true)
	ck("start pylons saved at once", os.saved()["sys"]["out"], "")
	os.apply_sys(os.sys_default())
	# the quick turn
	for c in [["turn 75", 75], ["quick turn 90 degrees", 90], ["turn 60deg", 60], ["set turn to 45", 45], ["pivot 120", 120], ["turn 5", 15], ["turn 400", 180], ["turn held", 0], ["hold to turn", 0],
			["turn half", 180], ["pivot hold", 0], ["turn reset", 180]]:
		os.run(c[0], null)
		ck("turn: " + c[0], os.sys["turn"], c[1])
	for l in ["turn", "turn 0", "turn 30 60", "turn held 75", "pivot flibber", "turn autofire on", "turn lights on", "turn zoom 7"]:
		ck("answers: " + l, (os.run(l, null)["lines"] as Array).size() > 0 or l == "turn autofire on", true)
		ck("turn unchanged: " + l, os.sys["turn"], 180)
	ck("turn zoom 7 is the zoom", os.sys["zoom"], 7)
	os.apply_sys(os.sys_default())
	# lines it must not guess at: an answer, nothing changed
	for l in ["pylon auto", "burst", "pylon", "pylon lr", "pylon burst semi", "pylon range", "pylon target", "pylon flibber", "pylon range 0", "pylon firemode",
			"range 300 400", "pylon priority", "pylon target tanks 120", "pylon priority not tanks", "pylon 120mm 36mm", "pylon 3 semi", "ignore tanks lasers grapplers destroyers soldiers specials", "off", "on"]:
		ck("error: " + l, l == "pylon 3 semi" or os.parse_pylon(l).has("error"), true)
		var was := str(os.cur)
		ck("answers: " + l, (os.run(l, null)["lines"] as Array).size() > 0, true)
		ck("unchanged: " + l, str(os.cur), was)
	# the verbs
	for c in [["help", ""], ["clear", "clear"], ["exit", "exit"], ["quit", "exit"], ["ext camera off", "camera"], ["ext cam", "camera"], ["aim assist on", "aim"], ["aim assist generous", "aim"],
			["turn aim assist off", "aim"], ["turn the camera on", "camera"], ["hepl", ""], ["staus", ""], ["", ""], ["?", ""]]:
		ck("do: " + c[0], os.run(c[0], null)["do"], c[1])
	ck("help typo", os.run("hepl", null)["lines"], os.help())
	ck("help pylon", os.run("help pylons", null)["lines"], os.help_pylon())
	ck("help fits", os.help().size() < 16 and os.help_pylon().size() < 16 and os.help_machine().size() < 16, true)
	ck("suggests", "\n".join(os.run("pylon lr firemode brrrst", null)["lines"]).contains("PYLON LR FIREMODE BURST"), true)
	# every line HELP teaches is understood
	for e in os.EXAMPLES:
		var r = os.run(e, null)
		ck("example: " + e, r["do"] != "" or not "\n".join(r["lines"]).contains("DID YOU MEAN"), true)
	# a pair told different things: neither gun's targets crowd the other's out
	var many: Array = range(40).map(func(k): return [100.0 - k, "tank%d" % k, 100.0 - k, 0.0]) + [[5.0, "grappler", 0.0, 5.0]]
	var by := func(e, g): return e[2 + g]
	os.run("pylon reset", null)
	ck("one list as it was", os.fair(many, 0, by).size(), 41)
	os.run("pylon 1 target tanks", null)
	os.run("pylon 2 target grapplers", null)
	ck("each its own best", os.fair(many, 0, by).slice(0, 3).map(func(e): return e[1]), ["tank0", "grappler", "tank1"])
	ck("the other pair as it was", os.fair(many, 1, by).size(), 41)
	# what a missile locks first (MissileLock.KINDS: tank, warrior, grappler, destroyer, laser, tsf)
	var own := PackedInt32Array([4, 5, 2, 1, 3, 0])
	os.run("missiles priority off", null)
	ck("missiles: the launcher's own", os.lock_rank(own), own)
	os.run("missiles priority lasers tanks", null)
	ck("missiles: the pilot's first", os.lock_rank(own), PackedInt32Array([1, 7, 4, 3, 0, 2]))
	os.apply_sys(os.sys_default())
	# settings, presets, saves
	os.run("pylon reset", null)
	os.run("pylon l burst range 300 target tanks", null)
	ck("left set", os.cur[0], {"mode": "burst", "range": 300, "targets": ["tank"], "first": [], "big": []})
	ck("right as it was", os.cur[1], os.side_default())
	os.run("zoom 10", null)
	os.run("save as laser rush", null)
	os.run("save", null)
	os.run("pylon reset", null)
	ck("reset", os.cur, os._four())
	for l in ["run laser rush", "run laser", "laser rush", "run laser rsuh"]:
		os.run("pylon reset", null)
		os.run(l, null)
		ck(l, os.cur[0]["mode"], "burst")
	os.run("pylon reset", null)
	ck("no such preset", "\n".join(os.run("run nowhere", null)["lines"]).contains("NO PRESET"), true)
	os.boot()
	ck("start-up", os.cur[0], {"mode": "burst", "range": 300, "targets": ["tank"], "first": [], "big": []})
	# (through the file: JSON makes every number a float)
	pilots.account = JSON.parse_string(JSON.stringify(pilots.account))
	pilots.me = {}
	os.boot()
	ck("start-up from the file", os.cur[0], {"mode": "burst", "range": 300, "targets": ["tank"], "first": [], "big": []})
	ck("the machine's own from the file", os.sys["zoom"], 10)
	pilots.account["tsf_os"] = {"start": [{"mode": "semi"}, {"mode": "burst"}]}
	os.boot()
	ck("a save of two pylons", os.cur.map(func(x): return x["mode"]), ["semi", "burst", "semi", "burst"])
	pilots.account["tsf_os"] = {"sys": {"zoom": "x", "ammo": INF, "hud": -4, "locks": 3, "cam": "no", "out": 7}, "start": "junk", "presets": [{"name": "%s", "sides": 3}, 7, {"name": ""}]}
	os.boot()
	ck("a bad save", os.cur, os._four())
	for k in 12:
		os.run("save as p%d" % k, null)
	ck("presets capped", os.saved()["presets"].size(), os.PRESETS_MAX)
	print("TSF OS TEST %s: %d checks, %d failed" % ["PASS" if bad == 0 else "FAIL", n, bad])
	quit(1 if bad > 0 else 0)
