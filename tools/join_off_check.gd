extends SceneTree
## JOIN IN PROGRESS: a host's "it's off" for one operation never sends a pilot away from the next one (JoinRun._off_word, 2026-12-25).
## The host's words go through JoinRun.word as they do off the network; the mission is a stand-in still being built. JOIN OFF CHECK: PASS | FAIL.
##   godot --headless --audio-driver Dummy --path . -s tools/join_off_check.gd -- --no-mods --settings-file=<a scratch file>

class Stand extends Node:
	var mission_data := {}
	var props = null
	var _building := true
	func _home() -> String:
		return ""

const ID := "hive_landing_horde"
var bad := []


func _initialize() -> void:
	await process_frame
	var J = load("res://scripts/join_run.gd")
	var net = root.get_node("Net")
	var SG = load("res://scripts/sortie_gen.gd")
	var t: Dictionary = SG._json("res://data/missions/%s.json" % ID)
	var word := {"mid": ID, "roll": {"mission": ID, "type": t["sortie"], "zone": t["zone"], "picks": {}, "seed": 7}, "group": [4]}

	# A real one, the word heard between the menu and the mission: it still sends them to the lounge.
	_called_off(net, J)
	var st := _mission(J)
	_say("called off while loading: the mission that loads sends you to the lounge", J.guest_live != null and J._off_word != "")
	# ... and the mission goes before it has built (the host lost, the load failed).
	st.free()
	net.leave()
	_say("that mission gone before it was built: nothing left of it", J._off_word == "")
	_next(net, J, word, "after a mission gone while it was built")

	# The mission never came up at all (it wouldn't load, the menu instead).
	_called_off(net, J)
	net.leave()
	_next(net, J, word, "after a mission that never came up")
	print("JOIN OFF CHECK: %s" % ("PASS" if bad.is_empty() else "FAIL: " + "; ".join(bad)))
	quit()


func _called_off(net, J) -> void:
	net.role = "client"
	net.late = true
	net.sortie_group = [3, 4]
	J.word({"off": "The host ended it."})


func _mission(J) -> Node:
	var st := Stand.new()
	root.add_child(st)
	J.begin(st)
	return st


## The next session: an ordinary launch from the lounge, and an operation joined while it's flown.
func _next(net, J, word: Dictionary, when: String) -> void:
	var was: String = J._off_word
	net.role = "client"
	net.late = false
	net.sortie_group = [3, 4]
	var st := _mission(J)
	_say(when + ": the next ordinary launch is flown as any", J.guest_live == null)
	st.free()
	J.guest_live = null
	net.leave()
	J._off_word = was
	net.role = "client"
	net.late = true
	J.word(word)
	_say(when + ": the next operation's word is taken", net.in_sortie())
	st = _mission(J)
	_say(when + ": the next operation joined isn't called off", J.guest_live != null and J._off_word == "")
	st.free()
	J.guest_live = null
	J._off_word = ""
	net.leave()


func _say(what: String, ok: bool) -> void:
	print("JOIN OFF %s  %s" % ["ok   " if ok else "WRONG", what])
	if not ok:
		bad.append(what)
