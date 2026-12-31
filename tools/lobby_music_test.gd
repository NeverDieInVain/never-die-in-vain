extends SceneTree
## The base's jukebox as it starts (scripts/lobby_music.gd): silent from its first instant wherever it isn't to be heard.
## The base is still loading then, and LobbyMusic.duck doesn't run till the frame after (GitHub issue #1).
##   godot --headless --audio-driver Dummy --path . -s tools/lobby_music_test.gd

const SILENT := -50.0  # dB: under this it isn't heard (the gates take 60 off)

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lm = load("res://scripts/lobby_music.gd")  # (at run time: a -s script can't name the autoloads it uses)
	var mm = load("res://scripts/my_music.gd")
	# [MUSIC CHANNEL, the room the pilot starts in, heard?]
	for c in [["game", "rec", true], ["game", "entrance", false], ["off", "rec", false], ["off", "entrance", false]]:
		mm.channel = c[0]  # (set straight: nothing saved)
		var host := Node.new()
		root.add_child(host)
		var j = lm.new()
		j.rec_only = true
		j.area = c[1]
		j.start(host)
		var good: bool = j.music.playing and (j.music.volume_db > SILENT) == c[2]  # (no frame between: as the base loads)
		if not good:
			fails += 1
		print("LOBBY MUSIC TEST %s: channel %s, room %s: %s at the start (playing %s, %.0f dB)" % ["ok" if good else "FAIL", c[0], c[1], "heard" if c[2] else "silent", j.music.playing, j.music.volume_db])
		host.free()
	print("LOBBY MUSIC TEST: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	quit(0 if fails == 0 else 1)
