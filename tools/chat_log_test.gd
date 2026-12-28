extends SceneTree
## ChatLog.self_test on test saves: the chat log's lines, the GIDS marker, recall into the prompt, the 1 MB rollover.
##   Godot --headless --path . -s tools/chat_log_test.gd
func _initialize():
	_run.call_deferred()


func _run():
	var pilots = root.get_node("Pilots")
	pilots.PILOT_FILE = "user://test_saves/test_chat_log_pilot.json"  # (ChatLog.root() is the test folder then)
	pilots.me = {"id": "chatlogtest", "callsign": "KESTREL"}
	var cl = load("res://scripts/chat_log.gd")  # (at run time: a -s script can't name the autoloads ChatLog uses)
	var ok: bool = cl.self_test()
	# The real chat window: its header, a line each way (as shown: no mood tags), in this pilot's file for Kurenai.
	var cc = load("res://scripts/char_chat.gd").new()
	root.add_child(cc)
	cc.open("kurenai", "[happy] Good to see you back in one piece.", {"where": "the hangar"})
	cc._say("you", "Thanks. The landing was rough.")
	await process_frame
	var text := FileAccess.get_file_as_string(cl.path("kurenai"))
	print("CHAT LOG TEST window file:\n" + text)
	var good := text.contains("·  the hangar  ·") and text.contains(": Good to see you back in one piece.") and not text.contains("[happy]") \
		and text.contains("KESTREL: Thanks. The landing was rough.")
	print("CHAT LOG TEST %s: the chat window writes its header and lines" % ("ok" if good else "FAIL"))
	quit(0 if ok and good else 1)
