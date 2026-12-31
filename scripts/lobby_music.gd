class_name LobbyMusic
extends RefCounted
## THE LOBBY'S MUSIC (the lounge port, phase 5: docs/lobby_iso_port_plan.md), drawn out of lounge.gd so the old lounge
## and the iso base share it: the playlist from audio/lounge_music (a lobby / lofi track to start), the JUKEBOX panel
## (a pick plays here and, online, for the whole lobby: lounge message "juke"), the rooms with their own track (the
## Hall of Heroes, the briefing room: looped while you're in one, the playlist back after), and the TV's duck (its
## sound on: the music eases down TV_DUCK_DB). The lobby (L) provides _panel / _label / _button / _close_panel.

## Some rooms have their own music (the Hall of Heroes, the briefing room); leaving puts the lounge's track back on.
const ROOM_TRACKS := {"heroes": "NDIV-hallofheroes.mp3", "briefing": "NDIV-briefingroom1.mp3"}
## The music's level (the jukebox's VOL -/+), and how far under it the music sits now: the lounge TV on with its
## sound (0.6.7 report #11, "TV should reduce volume of lobby music") ducks it TV_DUCK_DB over DUCK_RATE.
const TV_DUCK_DB := -12.0
const DUCK_RATE := 24.0  # dB/s: 0.5 s to the full duck
## The iso base (rec_only, the Developer 2026-10-30: "music needs to go from all rooms except rec room, replace with a
## quiet ambient noise, rec room has the ambient noise or the jukebox music"): the jukebox is heard only in the rec
## room; everywhere else, and in the rec room with the jukebox stopped, the base's own quiet hum (AMBIENT).
## (the Developer 2026-10-31: "a generic background military base ambience sound in rooms that otherwise dont have sound,
## so its not so quiet"): the hum under a bed of the base going about its day (ventilation, distant machinery and a
## hangar crane, footsteps and voices down a corridor, a truck outside), 40 s looped seamlessly
## (ElevenLabs sound effects, tools/sfx_gen.mjs base_amb; the old hum mixed under it)
const AMBIENT := "res://audio/lounge/base_ambience_v2.ogg"
const AMB_DB := -4.0
const GATE_RATE := 45.0  # dB/s: walking in or out, the music fades over about a second
const MUSIC_ROOM := "rec"
## ...but the briefing room keeps its own track there too (the Developer 2026-10-31: "no mission briefing room music,
## like before"; asked, "yes, bring it back"): looped on its own player while you're in it, the hum under it gone.
const ROOM_DB := -8.0
## The jukebox over the lobby's speakers (the Developer 2026-11-02: "have the jukebox music playing in the lobby but not
## as loud as the rec room, have it have a more over the speaker / distance effect"): a second player kept in step with
## the record, on its own bus (LobbyPA: band-limited like a ceiling speaker, a touch of grit, a big hall's reverb), PA_DB
## under the rec room's level while you're in a PA_ROOMS room.
const PA_ROOMS := ["lobby"]
const PA_DB := -9.0
const PA_BUS := "LobbyPA"

var L: Object
var music: AudioStreamPlayer
var music_db := -8.0
var music_duck := 0.0
var tracks: Array[String] = []
var track := 0
var area := ""  # the room the music last heard of (room_music): a room's own track loops there
var _pre_room := -1
var rec_only := false  # (the iso base: set before start)
var ambient: AudioStreamPlayer
var _gate := 0.0  # dB the music sits under while out of the rec room (rec_only)
var _amb_gate := 0.0
var room_player: AudioStreamPlayer  # (rec_only: a room's own track, ROOM_TRACKS)
var _room_gate := -60.0
var pa: AudioStreamPlayer  # (rec_only: the record over the lobby's speakers)
var _pa_gate := -60.0
var on_radio := false  # the jukebox tuned to the radio station (RadioStation), not a record
## NO MUSIC picked on the jukebox (the Developer 2026-12-12: "add a no music plays option as well"): only the base's own
## hum, still so back from a sortie, till a record or the radio is picked (or the game's started again).
static var no_music := false


func _init(lobby: Object = null) -> void:
	L = lobby


## The player and the playlist; a lobby track starts unless `autoplay` is off (the lounge's tests).
func start(parent: Node, autoplay := true) -> void:
	music = AudioStreamPlayer.new()
	music.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
	parent.add_child(music)
	if rec_only:
		_gate = 0.0 if area == MUSIC_ROOM else -60.0
		ambient = AudioStreamPlayer.new()
		ambient.bus = Game.sfx_bus()
		var amb: AudioStream = load(AMBIENT)
		if amb is AudioStreamOggVorbis:
			amb = amb.duplicate()
			(amb as AudioStreamOggVorbis).loop = true
		ambient.stream = amb
		ambient.volume_db = AMB_DB
		ambient.finished.connect(ambient.play)  # (the loop: the hum is periodic over its length, so it joins unheard)
		parent.add_child(ambient)
		ambient.play()
		room_player = AudioStreamPlayer.new()
		room_player.bus = Game.music_bus()
		room_player.volume_db = ROOM_DB + _room_gate
		room_player.finished.connect(room_player.play)
		parent.add_child(room_player)
		pa = AudioStreamPlayer.new()
		pa.bus = _pa_bus()
		pa.volume_db = -80.0
		parent.add_child(pa)
	# The gates on before the record plays: duck() first runs a frame later, after the base has loaded.
	_ch_gate = 0.0 if MyMusic.on_air("base") == "game" else -60.0
	music.volume_db = music_db + _gate + _ch_gate
	# A room's own track loops while you're in that room (the briefing room's never gives way to the
	# lobby playlist); anywhere else the playlist moves on.
	music.finished.connect(func():
		if on_radio:  # (an episode ended: the station goes on with the next)
			tune_radio()
			return
		var own := tracks.find("res://audio/lounge_music/" + String(ROOM_TRACKS.get(area, ""))) if ROOM_TRACKS.has(area) else -1
		play_track(track if own >= 0 and track == own else (track + 1) % maxi(tracks.size(), 1)))
	var dir := DirAccess.open("res://audio/lounge_music")
	if dir:
		for f in dir.get_files():
			var n := f.trim_suffix(".import")
			if (n.ends_with(".mp3") or n.ends_with(".ogg") or n.ends_with(".wav")) and not tracks.has("res://audio/lounge_music/" + n):
				tracks.append("res://audio/lounge_music/" + n)
	tracks.sort()
	if not tracks.is_empty() and autoplay:
		var lobby := tracks.filter(func(t): return "lobby" in t.to_lower() or "lofi" in t.to_lower())
		var first := tracks.find(lobby[randi() % lobby.size()]) if not lobby.is_empty() else 0
		if no_music:
			track = first  # (PLAY starts here)
		else:
			play_track(first)


## How far under its level the jukebox (and a room's own track) sits for the MUSIC CHANNEL: all the way while this player's own
## music, the radio station or nothing is on it (MyMusic). Only here: the lobby's record plays on for the others.
var _ch_gate := 0.0


func play_track(i: int) -> void:
	if tracks.is_empty():
		return
	track = i
	on_radio = false
	no_music = false
	music.bus = Game.music_bus()
	music.stream = load(tracks[i])
	music.play()


## The jukebox on the radio station: the show as it's going out now (RadioStation: off the clock, so the same everywhere).
func tune_radio() -> void:
	on_radio = true
	no_music = false
	music.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
	RadioStation.tune(music)


## The lobby's speaker bus, made once: a ceiling speaker's narrow band (no deep bass, no air), a little lo-fi grit, and
## the hall's reverb (mostly wet: it's heard from down the room).
## `voice`: the same speaker for the radio show (a voice-only twin that sends to the Voice bus; VOICE ACTING: muted with the setting).
static func _pa_bus(voice := false) -> String:
	var bus_name := PA_BUS + "Voice" if voice else PA_BUS
	if AudioServer.get_bus_index(bus_name) >= 0:
		return bus_name
	AudioServer.add_bus()
	var bi := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bi, bus_name)
	AudioServer.set_bus_send(bi, Game.voice_bus() if voice else Game.music_bus())
	var hp := AudioEffectHighPassFilter.new()
	hp.cutoff_hz = 380.0
	AudioServer.add_bus_effect(bi, hp)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 3200.0
	AudioServer.add_bus_effect(bi, lp)
	var dist := AudioEffectDistortion.new()
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.18
	dist.post_gain = -3.0
	AudioServer.add_bus_effect(bi, dist)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.75
	rv.damping = 0.6
	rv.predelay_msec = 45.0
	rv.dry = 0.55
	rv.wet = 0.4
	AudioServer.add_bus_effect(bi, rv)
	return bus_name


## The room changed (a lounge area: "hall", "briefing", ...): its own track on, or the playlist's back.
func room_music(a: String) -> void:
	area = a
	if music == null:
		return
	if rec_only:  # (duck() fades the jukebox in the rec room, a room's own track in its room, out elsewhere)
		if ROOM_TRACKS.has(a) and room_player != null:
			var path := "res://audio/lounge_music/" + String(ROOM_TRACKS[a])
			if room_player.stream == null or room_player.stream.resource_path != path:
				room_player.stream = load(path)
				room_player.play()
				print("LOUNGE room music %s" % path.get_file())
			elif not room_player.playing:
				room_player.play()
		return
	var want := tracks.find("res://audio/lounge_music/" + String(ROOM_TRACKS.get(a, ""))) if ROOM_TRACKS.has(a) else -1
	var room_tracks := []
	for n in ROOM_TRACKS.values():
		room_tracks.append(tracks.find("res://audio/lounge_music/" + n))
	if want >= 0 and track != want:
		if not (track in room_tracks):
			_pre_room = track
		play_track(want)
	elif want < 0 and track in room_tracks and _pre_room >= 0:
		play_track(_pre_room)
		_pre_room = -1


## A record picked on the lobby's JUKEBOX: played here and, online, for everyone in the lobby (lounge message "juke":
## the track's file name; each machine plays its own copy).
func jukebox_pick(i: int) -> void:
	if tracks.is_empty():
		return
	_listen()
	play_track(i)
	Net.send_lounge("juke", {"t": tracks[i].get_file()})


func radio_pick() -> void:
	_listen()
	tune_radio()
	Net.send_lounge("juke", {"radio": true})


## Picked here by this player: the MUSIC CHANNEL back on the base's own music, to hear it.
func _listen() -> void:
	if MyMusic.channel != "game":
		MyMusic.set_channel("game")


## NO MUSIC, for everyone in the lobby like any other pick.
func no_music_pick() -> void:
	_listen()
	_go_quiet()
	Net.send_lounge("juke", {"off": true})


func _go_quiet() -> void:
	no_music = true
	on_radio = false
	if music != null:
		music.stop()


## Another pilot's jukebox pick: the lobby's record changes (in a room with its own music, after it).
func on_juke(data: Dictionary) -> void:
	if bool(data.get("off", false)):
		_go_quiet()
		return
	if bool(data.get("radio", false)):
		if not (ROOM_TRACKS.has(area) and not rec_only):
			tune_radio()
		return
	var i := tracks.find("res://audio/lounge_music/" + String(data.get("t", "")))
	if i < 0:
		return
	if ROOM_TRACKS.has(area) and not rec_only:
		_pre_room = i
	else:
		play_track(i)


## The TV's sound on (`on`): the music eases down TV_DUCK_DB; off, back up to the jukebox's level.
func duck(dt: float, on: bool) -> void:
	if music == null:
		return
	var was := music_duck
	music_duck = move_toward(music_duck, TV_DUCK_DB if on else 0.0, DUCK_RATE * dt)
	var ours := MyMusic.base(L, music_db + music_duck) == "game"  # (this player's MUSIC CHANNEL)
	_ch_gate = move_toward(_ch_gate, 0.0 if ours else -60.0, GATE_RATE * dt)
	if rec_only:
		var here := area == MUSIC_ROOM
		_gate = move_toward(_gate, 0.0 if here else -60.0, GATE_RATE * dt)
		var own := ROOM_TRACKS.has(area) and room_player != null and room_player.stream != null
		_room_gate = move_toward(_room_gate, 0.0 if own else -60.0, GATE_RATE * dt)
		if room_player != null:
			room_player.volume_db = ROOM_DB + _room_gate + _ch_gate
			if _room_gate <= -60.0 and room_player.playing:
				room_player.stop()  # (faded right out: it starts again from the top next time)
		if pa != null:
			_pa_gate = move_toward(_pa_gate, 0.0 if area in PA_ROOMS else -60.0, GATE_RATE * dt)
			var on_air := music.playing and _pa_gate > -60.0
			if on_air and (not pa.playing or pa.stream != music.stream):
				pa.bus = _pa_bus(on_radio)  # (the radio show over the speakers is voice)
				pa.stream = music.stream
				pa.play(music.get_playback_position())  # (in step with the record)
			elif not on_air and pa.playing:
				pa.stop()
			pa.volume_db = music_db + music_duck + PA_DB + _pa_gate + _ch_gate
		var heard := Game.voice_heard() if on_radio else Game.music_heard()  # (MUSIC off: the base's own hum instead, never dead silence)
		_amb_gate = move_toward(_amb_gate, -60.0 if (ours and ((here and music.playing and heard) or (own and Game.music_heard()))) or MyMusic.sounding() else 0.0, GATE_RATE * dt)
		ambient.volume_db = AMB_DB + _amb_gate
	if music_duck != was or not is_equal_approx(music.volume_db, music_db + music_duck + _gate + _ch_gate):
		music.volume_db = music_db + music_duck + _gate + _ch_gate
		if music_duck != was and (music_duck == 0.0 or music_duck == TV_DUCK_DB) and Game.automated():
			print("LOUNGE music %s (%.1f dB under, the TV %s)" % ["ducked" if music_duck != 0.0 else "restored", -music_duck, "on" if on else "off"])


var _juke: Control


## (the JUKEBOX panel up: a song of the player's own came on, or was dropped in the folder)
func _my_music_changed() -> void:
	if is_instance_valid(_juke) and not _juke.is_queued_for_deletion() and L.panel == _juke:
		open_jukebox()


## The JUKEBOX panel: the records, the radio station, the player's own music, PLAY / STOP, NEXT, the volume.
func open_jukebox() -> void:
	var p: Control = L._panel("JUKEBOX", true)
	_juke = p
	if not MyMusic.me.changed.is_connected(_my_music_changed):
		MyMusic.me.changed.connect(_my_music_changed)
	var ch := MyMusic.channel
	var box: VBoxContainer = p.get_meta("box")
	if tracks.is_empty():
		box.add_child(L._label("No records yet. Drop MP3s in the music-inbox folder.", 15, Color(0.8, 0.8, 0.8)))
	box.add_child(L._button(("> " if ch == "game" and no_music else "   ") + "NO MUSIC", func(): no_music_pick(); open_jukebox()))
	for i in tracks.size():
		var name := tracks[i].get_file().get_basename().replace("_", " ").replace("-", " ")
		box.add_child(L._button(("> " if ch == "game" and i == track and music.playing and not on_radio else "   ") + name, func(): jukebox_pick(i); open_jukebox()))
	if RadioStation.on_air():
		box.add_child(L._label("RADIO", 15, Color(1.0, 0.75, 0.4)))
		box.add_child(L._button(("> " if ch == "station" or (ch == "game" and on_radio and music.playing) else "   ") + RadioStation.NAME + "  (live, with May Day)",
			func(): radio_pick(); open_jukebox()))
	box.add_child(L._label("MY MUSIC  (only you hear it)", 15, Color(1.0, 0.75, 0.4)))
	box.add_child(L._button(("> " if ch == "mine" else "   ") + "MY MUSIC  (%s)" % MyMusic.count_text().to_lower(), func(): MyMusic.set_channel("mine", true); open_jukebox()))
	var mine := HBoxContainer.new()
	box.add_child(mine)
	mine.add_child(L._button("SHUFFLE" if MyMusic.shuffle else "IN ORDER", func(): MyMusic.set_shuffle(not MyMusic.shuffle)))
	mine.add_child(L._button("OPEN THE FOLDER", MyMusic.open_folder))
	if ch == "mine" and MyMusic.me.song_name() != "":
		mine.add_child(L._label("  " + MyMusic.me.song_name(), 15, Color(0.8, 0.8, 0.8)))
	var bad := MyMusic.me.unreadable()
	if not bad.is_empty():
		box.add_child(L._label("Can't be played: " + ", ".join(bad.slice(0, 3).map(func(b): return "%s (%s)" % b)) + (" and %d more" % (bad.size() - 3) if bad.size() > 3 else ""), 13, Color(0.8, 0.8, 0.8)))
	var playing := ch in ["mine", "station"] or (ch == "game" and music.playing)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(L._button("STOP" if playing else "PLAY", func():
		if ch in ["mine", "station"]:
			MyMusic.set_channel("off")
		elif ch == "off" and music.playing:
			MyMusic.set_channel("game")
		elif music.playing:
			music.stop()
		elif on_radio:
			radio_pick()
		else:
			jukebox_pick(track)
		open_jukebox()))
	row.add_child(L._button("NEXT", func():
		if ch == "mine":
			MyMusic.next_track()
			return
		jukebox_pick(0 if on_radio else (track + 1) % maxi(tracks.size(), 1))
		open_jukebox()))
	row.add_child(L._button("VOL -", func(): music_db = maxf(music_db - 3.0, -30.0); music.volume_db = music_db + music_duck + _gate + _ch_gate))
	row.add_child(L._button("VOL +", func(): music_db = minf(music_db + 3.0, 6.0); music.volume_db = music_db + music_duck + _gate + _ch_gate))
	row.add_child(L._button("CLOSE", L._close_panel))
