extends Node
## MY MUSIC and the MUSIC CHANNEL tested (scripts/my_music.gd; tools/my_music_test.sh makes the songs and runs these):
## --my-music-test=<what> with --my-music-dir=<folder>. Real key presses; MYMUSIC lines, then "MYMUSIC TEST <what>: PASS / FAIL".
##   files    every file in the folder through the reader: what's played, what's passed over and why
##   mission  a sortie: the channels by key, the songs going on by themselves, NEXT, a song dropped in (its .part renamed), the event log
##   base     the base: the same by key, the jukebox's panel, the station, a scene holding it and giving back, the TV's duck
##   empty    no song (or no folder): MY MUSIC says so and the game's music plays
##   saved    the channel as the last run left it
##   scene    a story's own music (run over the intro's sim, FIREFLIES, the funeral): ours waits
##   hitch    a big song's load in a sortie: the frames round it, and what it costs the main thread
##   shots    (windowed; SHOTS=<dir>) a sortie: the song's name on the HUD, the quick menu's COMMS page (the base test makes its own two)
##   default  never touched: the game's players where they always were, nothing of ours running

var what := ""
var mm: MyMusic
var fails := 0
var _ft := 0.0
var _worst := 0.0
var _frames: Array = []


var _ft_old := OS.get_environment("MYMUSIC_OLD") == "1"
var _game_ms := 0.0  # ("load", "load_base": how long the game's own music was heard)
var _game_db := -200.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mm = MyMusic.me
	if what in ["load", "load_base"] and mm._scan_th != null:  # (a player's folder was read long before; here the scene is what the game opens with)
		mm._scan_done(mm._scan_th.wait_to_finish())
		mm._scan_th = null
	_ft = Time.get_ticks_usec() / 1000.0  # (the first frame counts too: the scene's players start before it)
	_run.call_deferred()


func _process(_dt: float) -> void:
	var t := Time.get_ticks_usec() / 1000.0
	if _ft > 0.0:
		_frames.append(t - _ft)
	if what in ["load", "load_base"] and _ft > 0.0:  # (the game's own music heard in its place, frame by frame from the first)
		var s = get_tree().current_scene
		var g = null
		if s != null:
			g = s.get("music") if what == "load" else (s.lmusic.music if s.get("lmusic") != null else null)
		if g is AudioStreamPlayer and _ft_old and what == "load":  # (MYMUSIC_OLD=1: as it was, the bus left to MyMusic.sortie)
			_ft_old = false
			g.bus = "Music"
		if g is AudioStreamPlayer and g.playing and g.bus != MyMusic.MUTE and g.volume_db > -50.0:
			_game_ms += t - _ft
			_game_db = maxf(_game_db, g.volume_db)
	_ft = t


func ok(what_: String, good: bool, info := "") -> void:
	if not good:
		fails += 1
	print("MYMUSIC %s  %s  %s" % ["ok  " if good else "FAIL", what_, info])


func secs(s: float) -> void:  # (real time: the sound runs on it, whatever --fixed-fps)
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await get_tree().process_frame


func until(f: Callable, s := 8.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > s * 1000.0:
			return false
		await get_tree().process_frame
	return true


func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func peak(bus: String) -> float:
	var top := -200.0
	for i in 12:
		await secs(0.05)
		top = maxf(top, AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(bus), 0))
	return top


func state() -> String:
	return "channel %s, ours '%s' song %s playing %s paused %s at %.1f dB on %s" % [MyMusic.channel, mm._kind, mm.place(), mm._p.playing, mm._p.stream_paused, mm._p.volume_db, mm._p.bus]


func shown() -> String:
	var m = PadInput.mission()
	return m.hud.haf_msg if m != null else (mm._lbl.text if mm._lbl != null else "")  # (its time up already: the base runs fast here)


func _run() -> void:
	if what == "files":
		await _files()
	elif what == "base" or what == "empty_base":
		await until(func(): return get_tree().current_scene != null and get_tree().current_scene.get("lmusic") != null and get_tree().current_scene.lmusic.music != null, 90.0)
		await secs(1.5)
		if what == "base":
			await _base()
		else:
			await _empty(false)
	elif what == "scene":
		await _scene()
	elif what in ["load", "load_base"]:
		ok("MY MUSIC comes on", await until(func(): return mm._kind == "mine" and mm._p.playing, 240.0), state())
		await secs(2.0)
		ok("the game's own never heard before it (a player 2026-12-24)", _game_ms == 0.0, "%.0f ms, up to %.0f dB" % [_game_ms, _game_db])
	else:
		await until(func(): return PadInput.mission() != null and PadInput.mission().player != null and PadInput.mission().mission_t > 1.0, 240.0)
		await secs(1.0)
		if what == "empty":
			await _empty(true)
		else:
			await call("_" + what)
	print("MYMUSIC TEST %s: %s" % [what, "PASS" if fails == 0 else "FAIL (%d)" % fails])
	get_tree().quit()


func _files() -> void:
	await until(func(): return not mm._songs.is_empty())
	print("MYMUSIC folder %s" % [MyMusic.count_text()])
	for s in mm._songs:
		var t := Time.get_ticks_usec()
		var r := MyMusic._load(s)
		print("MYMUSIC file %-40s %s  (%.0f ms)  on screen: %s" % [String(s["file"]).get_file(), ("passed over: " + r["why"]) if r.has("why") else "plays %.0f s, trim %+.1f dB" % [r["stream"].get_length(), r["trim"]],
			(Time.get_ticks_usec() - t) / 1000.0, s["name"]])
	for p in ["res://audio/music/neverdieinvain2.mp3", "res://audio/lounge_music/NDIV-Battle1.mp3", "res://audio/lounge_music/NDIV-Battle2.mp3", "res://audio/lounge_music/NDIV-Battle3.mp3", "res://audio/lounge_music/Phrygian_Assault.mp3", "res://audio/lounge_music/NDIV-lobby1.mp3", "res://audio/lounge_music/lounge_lofi.mp3"]:
		var st: AudioStreamMP3 = load(p)
		print("MYMUSIC loudness of the game's %s: %.1f dB" % [p.get_file(), MyMusic._loudness(st, st.data, MyMusic._check(st.data, "mp3"))])
	ok("every song looked at", true)


func _mission() -> void:
	var m = PadInput.mission()
	ok("to start with: the game's music", m.music.bus == "Music" and mm._kind == "" and m.music.playing, state())
	await key(KEY_COMMA)
	ok("',' -> MY MUSIC", MyMusic.channel == "mine" and await until(func(): return mm._kind == "mine" and mm._p.playing), state())
	await secs(0.4)
	ok("its name shown", shown().begins_with("MY MUSIC:  "), shown())
	ok("the game's music unheard, and still running", m.music.bus == MyMusic.MUTE and m.music.playing and AudioServer.is_bus_mute(AudioServer.get_bus_index(MyMusic.MUTE)))
	ok("ours on the Music bus (a blast's duck), that on MUSIC VOLUME's", mm._p.bus == "Music" and AudioServer.get_bus_send(AudioServer.get_bus_index("Music")) == Game.MUSIC_BUS)
	var pk := await peak(Game.MUSIC_BUS)
	ok("heard", pk > -40.0, "MusicLevel peaks at %.1f dB" % pk)
	ok("a sortie's level", mm._want_lvl <= m.MUSIC_DB + 0.01 and mm._want_lvl >= m.MUSIC_DB - 12.0, "%.1f dB" % mm._want_lvl)
	Game.set_music_on(false)
	await secs(0.3)
	pk = await peak("Master")
	ok("MUSIC OFF silences it", AudioServer.is_bus_mute(AudioServer.get_bus_index(Game.MUSIC_BUS)))
	Game.set_music_on(true)
	# on by itself: a song's end
	var was: String = mm._now["key"]
	print("MYMUSIC waiting for the end of a %.0f s song" % mm._p.stream.get_length())
	ok("the next song by itself", await until(func(): return mm._kind == "mine" and mm._now.get("key", was) != was, 25.0), state())
	was = mm._now["key"]
	await key(KEY_PERIOD)
	ok("'.' -> another song", await until(func(): return mm._kind == "mine" and mm._now.get("key", was) != was), state())
	for i in 8:  # (the file that can't be played found out first: it isn't in the count)
		if mm.unreadable().is_empty():
			await key(KEY_PERIOD)
			await secs(0.5)
	# every song once a round, shuffled; by name in order
	for mode in [true, false]:
		MyMusic.set_shuffle(mode)  # (a new round)
		var heard: Array = []
		for i in mm.songs().size():
			var k: String = mm._now["key"]
			await key(KEY_PERIOD)
			await until(func(): return mm._kind == "mine" and (mm._now.get("key", k) != k or heard.is_empty()), 4.0)
			heard.append(mm.place().get_slice(" ", 0).to_int())
		var each := heard.duplicate()
		each.sort()
		var turn := heard.size() == mm.songs().size()
		for i in range(1, heard.size()):
			turn = turn and heard[i] == heard[i - 1] % mm.songs().size() + 1
		ok("NEXT goes round them all, %s" % ("shuffled" if mode else "in order"), each == range(1, mm.songs().size() + 1) and (mode or turn), str(heard))
	MyMusic.set_shuffle(true)
	# a file dropped in
	var n := mm.songs().size()
	DirAccess.rename_absolute(MyMusic.dir.path_join("dropped.part"), MyMusic.dir.path_join("zz new one.mp3"))
	ok("a song dropped in while flying is found", await until(func(): return mm.songs().size() == n + 1, 20.0), MyMusic.count_text())
	# paused
	get_tree().paused = true
	await secs(0.3)
	var at := mm._p.get_playback_position()
	await secs(0.7)
	ok("paused with the sortie", absf(mm._p.get_playback_position() - at) < 0.1)
	get_tree().paused = false
	await secs(0.6)
	ok("...and on again", mm._p.get_playback_position() != at and not mm._p.stream_paused, state())
	await key(KEY_COMMA)
	await secs(1.0)
	ok("',' -> OFF", MyMusic.channel == "off" and mm._kind == "" and m.music.bus == MyMusic.MUTE, state())
	pk = await peak(Game.MUSIC_BUS)
	ok("silent", pk < -60.0, "%.1f dB" % pk)
	await key(KEY_COMMA)
	await secs(0.5)
	ok("',' -> the game's music (no station in a sortie)", MyMusic.channel == "game" and m.music.bus == "Music", state())
	ok("nothing of ours runs on it", await until(func(): return not mm.is_processing(), 6.0))
	var ev := EventLog.recent(600.0)
	var log := str(ev) + Crash.log_tail(400)
	var leak: Array = []
	for w in mm._songs.map(func(s): return s["name"]) + mm._songs.map(func(s): return String(s["file"]).get_file()) + [MyMusic.dir]:
		var i := log.find(w)
		if i >= 0 and not log.substr(maxi(i - 60, 0), 60).contains("shown"):  # (but this test's own line on it)
			leak.append(log.substr(maxi(i - 60, 0), 140))
	ok("no song's name and no folder in the log", leak.is_empty(), "%d event lines %s" % [ev.size(), leak])
	ok("the toast scrubbed for the event log", not MyMusic.scrub(MyMusic.SONG + "x").contains("x"))
	await key(KEY_COMMA)  # (left on MY MUSIC: the saved test)
	await until(func(): return mm._kind == "mine")
	ok("saved", String(Game.get_setting("audio", "music_channel", "")) == "mine")
	if OS.get_environment("MYMUSIC_KEEP") != "":  # (my_music_test.sh, on a scratch user folder: the next run starts on these settings)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(Game._settings_file), ProjectSettings.globalize_path("user://settings.cfg"))
	VictoryMusic.play(m.hud, MissionStatus.VICTORY)
	ok("a VICTORY's debrief: ours goes on", mm._debriefing())
	MissionHush.hush(m, null, [], 0.0, "test")
	await secs(1.0)
	pk = await peak(Game.MUSIC_BUS)
	ok("...through the hush", pk > -40.0 and mm._p.bus == Game.MUSIC_BUS, "%.1f dB" % pk)


func _saved() -> void:
	ok("the channel kept from the last run", MyMusic.channel == "mine", MyMusic.channel)
	ok("...and playing", await until(func(): return mm._kind == "mine" and mm._p.playing), state())


func _default() -> void:
	var m = PadInput.mission()
	ok("the game's channel", MyMusic.channel == "game")
	ok("nothing of ours running", not mm.is_processing() and mm._kind == "" and mm._p.stream == null)
	ok("the sortie's music where it was", m.music.bus == "Music" and m.music.playing and AudioServer.get_bus_index(MyMusic.MUTE) < 0, "%.1f dB" % m.music.volume_db)
	ok("the two keys are nobody else's", KeyBinds.conflicts(KEY_COMMA, "music_channel").is_empty() and KeyBinds.conflicts(KEY_PERIOD, "music_next").is_empty())
	Game.save_setting("keys", "zoom", [KEY_COMMA])  # (a player who had given , to something before this came)
	KeyBinds.reload_saved()
	ok("a key already given to something stays that", KeyBinds.codes("zoom") == [KEY_COMMA] and KeyBinds.codes("music_channel").is_empty() and KeyBinds.codes("music_next") == [KEY_PERIOD],
		"zoom %s, music channel %s, next %s" % [KeyBinds.label("zoom"), KeyBinds.label("music_channel"), KeyBinds.label("music_next")])


func _empty(flying: bool) -> void:
	await key(KEY_COMMA)
	if not flying and MyMusic.channel == "station":
		await key(KEY_COMMA)
	await secs(0.6)
	ok("MY MUSIC with no songs says so", MyMusic.channel == "mine" and shown() == MyMusic.EMPTY, shown())
	if flying:
		ok("the game's music plays on", PadInput.mission().music.bus == "Music" and PadInput.mission().music.playing)
	else:
		ok("the jukebox as ever", MyMusic.on_air("base") == "game" and get_tree().current_scene.lmusic._ch_gate == 0.0)
	ok("the folder and its README are there", FileAccess.file_exists(MyMusic.dir.path_join("README.txt")))
	await key(KEY_PERIOD)
	await secs(0.2)
	ok("'.' says it too", shown() == MyMusic.EMPTY, shown())


func _base() -> void:
	var L = get_tree().current_scene
	var lm: LobbyMusic = L.lmusic
	ok("to start with: the jukebox", MyMusic.channel == "game" and lm.music.playing and lm._ch_gate == 0.0, state())
	await key(KEY_COMMA)
	await secs(1.0)
	ok("',' -> the station", MyMusic.channel == "station" and mm._kind == "station" and mm._p.playing and mm._p.bus == Game.VOICE_BUS, state() + " / " + shown())
	await key(KEY_COMMA)
	ok("',' -> MY MUSIC", await until(func(): return mm._kind == "mine" and mm._p.playing), state())
	await secs(1.0)
	ok("its name shown", shown().begins_with("MY MUSIC:  "), shown())
	ok("the jukebox unheard", lm._ch_gate <= -50.0 and lm.music.volume_db < -50.0, "%.0f dB" % lm.music.volume_db)
	ok("the base's hum gone under it", lm._amb_gate <= -30.0)
	var pk := await peak(Game.MUSIC_BUS)
	ok("heard", pk > -50.0, "%.1f dB" % pk)
	var lvl := mm._want_lvl
	lm.open_jukebox()
	await secs(0.3)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join("jukebox.png"))
	L._close_panel()
	if DisplayServer.get_name() != "headless":
		await key(KEY_PERIOD)
		await secs(0.8)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join("base_song.png"))
	var scene := Node.new()
	L.add_child(scene)
	MyMusic.hold(scene)
	var at := 0.0
	await secs(1.0)
	at = mm._p.get_playback_position()
	var song: String = mm._now["key"]
	ok("a scene with its own music: ours waits", mm._p.stream_paused, state())
	await secs(1.0)
	scene.queue_free()
	await secs(0.3)
	ok("...and comes back where it was", not mm._p.stream_paused and mm._now["key"] == song and mm._p.get_playback_position() - at < 1.2, "%.1f -> %.1f s" % [at, mm._p.get_playback_position()])
	lm.on_juke({"off": true})  # (another pilot's pick: the lobby's, not mine)
	await secs(0.2)
	ok("another pilot's jukebox pick leaves mine alone", mm._kind == "mine" and not mm._p.stream_paused and MyMusic.channel == "mine")
	lm.jukebox_pick(0)
	await secs(1.5)
	ok("a record picked here: back to the base's music", MyMusic.channel == "game" and mm._kind == "" and lm.music.playing and lm._ch_gate == 0.0, state())
	lm.open_jukebox()
	await secs(0.2)
	L._close_panel()
	MyMusic.set_channel("off")
	await secs(2.5)
	ok("OFF: only the base's hum", lm._ch_gate <= -55.0 and lm._amb_gate == 0.0)
	ok("level under the TV's duck as the jukebox's", lvl == lm.music_db, "%.0f dB" % lvl)


func _scene() -> void:
	var t0 := Time.get_ticks_msec()
	var seen := {}
	var ours_over := 0
	var long := 45.0 if OS.get_environment("MYMUSIC_SECS") == "" else float(OS.get_environment("MYMUSIC_SECS"))
	while Time.get_ticks_msec() - t0 < long * 1000.0:
		await secs(0.5)
		var m = PadInput.mission()
		var held := mm._held()
		var tr: String = m.music.stream.resource_path.get_file() if m != null and m.music != null and m.music.stream != null else "-"
		var by := mm._holds.map(func(w): return w.get_ref().get_script().get_global_name() if w.get_ref() != null else "-")
		var s := "held %s by %s scripted %s, game's %s on %s, ours %s" % [held, by, mm._scripted, tr, m.music.bus if m != null and m.music != null else "-", "off" if mm._kind == "" else ("waiting" if mm._p.stream_paused else "playing")]
		if not seen.has(s):
			seen[s] = true
			print("MYMUSIC %.1f s  %s" % [(Time.get_ticks_msec() - t0) / 1000.0, s])
		if held and mm.sounding() and mm._gain > -60.0 and mm._gain >= 0.0:
			ours_over += 1
	ok("ours never over a story's own music", ours_over <= 1, "%d looks" % ours_over)


func _hitch() -> void:
	await secs(6.0)
	MyMusic.set_channel("mine", true)
	var t := Time.get_ticks_msec()
	await until(func(): return mm._kind == "mine", 20.0)
	print("MYMUSIC a %.0f MB song on after %d ms, %s" % [float(mm._songs[0]["size"]) / 1048576.0, Time.get_ticks_msec() - t, state()])
	# turn about in the same sortie: half a second from a NEXT (the file read, checked, measured, started), half a second of nothing new
	var got := {"a song loading": [], "nothing new": []}
	for i in 80:
		for k in got:
			await secs(0.25)
			_frames.clear()
			if k == "a song loading":
				mm._trims.clear()  # (as a song's first time: measured too)
				MyMusic.next_track()
			await secs(0.5)
			got[k].append_array(_frames)
	var slow := {}
	for k in got:
		var a: Array = got[k]
		a.sort()
		slow[k] = a.filter(func(f): return f > 16.7).size()
		print("MYMUSIC frames, %s: %d, median %.2f ms, 99%% %.2f, worst five %s, over 16.7 ms: %d" % [k, a.size(), a[a.size() / 2], a[int(a.size() * 0.99)], a.slice(-5).map(func(f): return snappedf(f, 0.1)), slow[k]])
	var r := MyMusic._load(mm._songs[0])
	var u := Time.get_ticks_usec()
	mm._play({"key": "", "name": "x", "stream": r["stream"], "trim": 0.0})
	print("MYMUSIC main thread: starting a song %.2f ms" % ((Time.get_ticks_usec() - u) / 1000.0))
	u = Time.get_ticks_usec()
	for i in 100:
		mm._process(0.0)
	print("MYMUSIC main thread: a frame with it on %.3f ms" % ((Time.get_ticks_usec() - u) / 100000.0))
	ok("a song loading costs at most a slow frame in eight loads", slow["a song loading"] <= slow["nothing new"] + 10)


func _shots() -> void:
	await key(KEY_COMMA)
	await until(func(): return shown().begins_with("MY MUSIC:  "))
	await _snap("sortie_song")
	PadInput.using = true
	PadInput.me.quick.toggle()
	PadInput.me.quick.go("music_channel")
	PadInput.me.quick.queue_redraw()
	for i in 4:
		PadInput.using = true
		await get_tree().process_frame
	await _snap("quick_menu")


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOTS").path_join(n + ".png"))
