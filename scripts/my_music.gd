class_name MyMusic
extends Node
## MY MUSIC AND THE MUSIC CHANNEL (the Developer 2026-12-16: "can you add a user-dropbox folder for people to put their own mp3
## in , and a radio channel control so people can switch to their own music in game").
##
## THE FOLDER: user-dropbox/ beside the game's exe (Documents/NeverDieInVain/ if it can't be made there; user:// in a dev run),
## made at the start with a README.txt. MP3, OGG (Vorbis) and WAV, FILE_MAX each, one folder deep. Looked at on a thread of its
## own, so a song dropped in mid-game is found within SCAN_S; a file that can't be played is passed over (_check), never an error.
##
## THE CHANNEL (`channel`, saved as [audio] music_channel): what this player hears, on this PC only (nothing goes over the net):
##   game     the game's own music, exactly as without any of this (the default)
##   station  the base's radio station (RadioStation), everywhere at the base; a sortie has the game's music (its talk would bury
##            the wing's radio)
##   mine     the folder's songs, in a sortie and all over the base; with nothing to play in there, the game's music
##   off      no music, but what a story scene plays
## Keys: music_channel and music_next (KeyBinds), the quick menu's COMMS page, SETTINGS > AUDIO, the base's jukebox.
##
## WHO PLAYS WHAT: the game's own players carry on under it unheard (a sortie's music on the MUTE bus: story cues, loops and
## fades untouched; the jukebox gated: LobbyMusic.duck), so changing back is seamless. Ours plays only while a sortie (sortie())
## or the base (base()) ticks it, at the level theirs would have: the radio's dips and a blast's duck reach it the same.
## A STORY'S OWN MUSIC is never replaced: the intro, the simulator's rounds, the funerals and the bed scene hold() ours while
## they're up; a hand-written story mission's own tracks (FIREFLIES, THE ALARM, THE MINAMIDA LINE) too, sortie() sees to those.
## Ours stops where it was and comes back.
##
## LIGHT: a file is read, checked and measured (_loudness: every song at the game's own loudness) on a low-priority thread; one
## song in memory, and the next only for the last NEXT_S of it. On the game's channel nothing here runs at all.
## PRIVATE: no file name or path in a log, an event or a report (the folder's path is a Crash secret, EventLog uses scrub()).
##
## Tests: --my-music-dir=<dir>, --music-channel=<channel>, --my-music-home=<dir> (as a build whose exe is there),
## --my-music-test=<what> (tools/my_music_test.gd).

signal changed  # the channel, the songs or what's on

const CHANNELS := ["game", "station", "mine", "off"]
const FOLDER := "user-dropbox"
const EXTS := ["mp3", "ogg", "wav"]
const FILE_MAX := 100 * 1024 * 1024
const SONGS_MAX := 2000
## Subfolders of the folder that are for one place only: menu (the title screen), base (the base), combat (a sortie). A place
## plays its own subfolder when it has songs; the songs loose in the folder (or in any other subfolder) play anywhere, so a
## folder without these three plays exactly as before. The title screen plays nothing of ours unless "menu" has songs.
const ZONES := {"menu": "menu", "base": "base", "combat": "mission"}  # subfolder -> place
const SHORTEST := 1.0  # s
const SCAN_S := 4.0
const NEXT_S := 20.0
const FADE := 120.0  # dB/s
const MUTE := "MusicMuted"
const LOUD := -14.7  # dB: what _loudness() makes of the game's own battle music
const SONG := "MY MUSIC:  "  # (a toast with a song's name starts so: scrub())
const EMPTY := "MY MUSIC: NO SONGS IN THE user-dropbox FOLDER"
const README := """YOUR OWN MUSIC

Put your own music in this folder: MP3, OGG (Vorbis) or WAV, up to 100 MB a file.

In the game, press , (comma) in a sortie or at the base until it says MY MUSIC.
Press . (full stop) for the next song. SETTINGS > AUDIO has the channel, the
order the songs play in and a button that opens this folder. SETTINGS > CONTROLS
has the two keys.

You can add songs while the game is running.

Only you hear this music, in multiplayer too. The files are never sent anywhere.
"""

static var me: MyMusic
static var channel := "game"
static var shuffle := true
static var dir := ""

var _songs: Array = []  # {key, file, name}, in order
var _bad := {}  # key -> [name, why]
var _wait := {}  # key -> true: couldn't be opened (still being copied): tried again after the next look
var _n := 0  # songs that can be played
var _pick := {"menu": [], "base": [], "mission": []}  # place -> the songs it plays (see ZONES), rebuilt by _count()
var _scan_th: Thread
var _scan_t := 0.0
var _scan_again := false
var _load_th: Thread
var _drop := false  # what's being loaded isn't wanted any more
var _bag: Array = []  # (shuffle) the keys still to come this round
var _last := ""
var _trims := {}  # key -> its trim (dB): a song is measured once
var _ready_song := {}  # loaded, its turn next: {key, name, stream, trim}
var _now := {}
var _kind := ""  # what _p has on: "" | "mine" | "station"
var _p: AudioStreamPlayer
var _gain := -60.0
var _lvl := 0.0
var _want_lvl := 0.0
var _where := ""  # "mission" | "base" | "menu"
var _seen_where := ""
var _stale := false  # what's on isn't for this place (the title screen's song at the base): fades out, the place's own next
var _host: WeakRef
var _host_f := -99
var _quiet := false  # (the sortie's music is down: you're dead, a debug scene without it)
var _scripted := false
var _debrief: WeakRef
var _holds: Array = []
var _yield_f := -99
var _tell := false  # say what MY MUSIC is once the folder's been looked at
var _say_song := ""
var _layer: CanvasLayer
var _lbl: Label
var _lbl_t := 0.0


static func setup(parent: Node) -> void:
	me = MyMusic.new()
	me.name = "MyMusic"
	me.process_mode = Node.PROCESS_MODE_ALWAYS  # (the menus over a paused sortie show the folder; the player itself pauses)
	channel = String(Game.get_setting("audio", "music_channel", "game"))
	shuffle = bool(Game.get_setting("audio", "my_music_shuffle", true))
	var test := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--music-channel="):
			channel = a.get_slice("=", 1)
		elif a.begins_with("--my-music-test="):
			test = a.get_slice("=", 1)
	if not channel in CHANNELS:
		channel = "game"
	_make_dir()
	parent.add_child(me)
	me.scan()
	if test != "" and ResourceLoader.exists("res://tools/my_music_test.gd"):
		var t: Node = load("res://tools/my_music_test.gd").new()
		t.what = test
		parent.add_child(t)


func _ready() -> void:
	_p = AudioStreamPlayer.new()
	_p.bus = Game.music_bus()
	_p.process_mode = Node.PROCESS_MODE_PAUSABLE
	_p.finished.connect(_finished)
	add_child(_p)


func _exit_tree() -> void:
	for t in [_scan_th, _load_th]:
		if t != null:
			t.wait_to_finish()
	_scan_th = null
	_load_th = null


# --- the folder ---

static func _make_dir() -> void:
	var home := OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ProjectSettings.globalize_path("user://")
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	docs = (docs if docs != "" else OS.get_user_data_dir()).path_join("NeverDieInVain")
	dir = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--my-music-dir="):
			dir = a.get_slice("=", 1)
		elif a.begins_with("--my-music-home="):
			home = a.get_slice("=", 1)
			docs = home + "_docs"
	if dir == "":
		dir = home.path_join(FOLDER)
		var h := DirAccess.open(home)  # (asked this way a refusal isn't an engine error, which would be in the log with the path)
		if not DirAccess.dir_exists_absolute(dir) and (h == null or h.make_dir(FOLDER) != OK):
			dir = docs.path_join(FOLDER)  # (the game's folder can't be written to: as BugNote's reports)
	for s in [dir, dir.replace("/", "\\")]:
		Crash.add_secret(s)
	if not _can_make(dir):
		print("MY MUSIC: the user-dropbox folder couldn't be made")
		return
	for z in ZONES:  # (the places' own subfolders: menu, base, combat)
		_can_make(dir.path_join(z))
	var readme := dir.path_join("README.txt")
	if not FileAccess.file_exists(readme):
		var f := FileAccess.open(readme, FileAccess.WRITE)
		if f != null:
			f.store_string(README.replace("\n", "\r\n"))


static func _can_make(d: String) -> bool:
	return DirAccess.dir_exists_absolute(d) or DirAccess.make_dir_recursive_absolute(d) == OK


static func open_folder() -> void:
	_can_make(dir)
	OS.shell_open(dir)


## Looks in the folder again (on its own thread; _scan_done has the answer).
func scan() -> void:
	set_process(true)
	if _scan_th != null:
		_scan_again = true
		return
	_scan_t = SCAN_S
	_scan_th = Thread.new()
	_scan_th.start(_scan.bind(dir), Thread.PRIORITY_LOW)


static func _scan(root: String) -> Array:
	var out: Array = []
	var folders := [root]
	if DirAccess.dir_exists_absolute(root):
		for sub in DirAccess.get_directories_at(root):
			folders.append(root.path_join(sub))
	for fo: String in folders:
		var zone := String(fo.get_file()).to_lower() if fo != root and String(fo.get_file()).to_lower() in ZONES else ""
		var names := Array(DirAccess.get_files_at(fo)) if DirAccess.dir_exists_absolute(fo) else []
		names.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
		for n: String in names:
			if not n.get_extension().to_lower() in EXTS or n.begins_with("."):
				continue
			var p := fo.path_join(n)
			var size := FileAccess.get_size(p)
			out.append({"key": "%s|%d|%d" % [p, size, FileAccess.get_modified_time(p)], "file": p, "name": clean(n.get_basename()), "size": size, "zone": zone})
			if out.size() >= SONGS_MAX:
				return out
	return out


func _scan_done(found: Array) -> void:
	var had := {}
	for s in _songs:
		had[s["key"]] = true
	var first := _songs.is_empty()
	var news := found.size() != _songs.size()
	var keys := {}
	for i in found.size():
		var s: Dictionary = found[i]
		keys[s["key"]] = true
		if not had.has(s["key"]):
			news = true
			if int(s["size"]) > FILE_MAX:
				_pass_over(s, "too big", i + 1)
			elif not first and not _bag.is_empty():
				_bag.insert(randi() % (_bag.size() + 1), s["key"])  # (dropped in mid-round: in among what's still to come)
	for k in _bad.keys():
		if not keys.has(k):
			_bad.erase(k)
	news = news or not _wait.is_empty()
	_wait.clear()
	_songs = found
	_count()
	if news:
		LogBatch.out("MY MUSIC: %d songs in the folder, %d can't be played" % [_songs.size(), _bad.size()])
	if _tell:
		_tell = false
		say(_channel_text())
	if news:
		changed.emit()


func _pass_over(s: Dictionary, why: String, nr: int) -> void:
	_bad[s["key"]] = [s["name"], why]
	LogBatch.out("MY MUSIC: song %d passed over (%s)" % [nr, why])  # (its number in the folder: never its name)


func _count() -> void:
	var ok := songs()
	_n = ok.size()
	_pick = pick_lists(ok)


## Which songs each place plays: its own subfolder's when that has any, else the loose ones (not on the title screen).
static func pick_lists(ok: Array) -> Dictionary:
	var own := {"menu": [], "base": [], "mission": []}
	var loose: Array = []
	for s in ok:
		var z := String(s.get("zone", ""))
		if z == "":
			loose.append(s)
		else:
			own[ZONES[z]].append(s)
	var out := {}
	for where in own:
		out[where] = own[where] if not own[where].is_empty() or where == "menu" else loose
	return out


## The songs `where` ("menu" | "base" | "mission") plays.
func songs_for(where: String) -> Array:
	return _pick.get(where, [])


## The songs that can be played.
func songs() -> Array:
	return _songs.filter(func(s): return not _bad.has(s["key"]) and not _wait.has(s["key"]))


## "12 SONGS", for the settings and the jukebox.
static func count_text() -> String:
	var n := me.songs().size()
	var bad := me._bad.size()
	return ("NO SONGS" if n == 0 else ("1 SONG" if n == 1 else "%d SONGS" % n)) + (", %d CAN'T BE PLAYED" % bad if bad > 0 else "")


## The files passed over: [[name, why], ...].
func unreadable() -> Array:
	return _bad.values()


## A file's name for the screen: one line, no control or direction marks, no brackets, not long.
static func clean(s: String) -> String:
	var out := ""
	for c in s.replace("_", " "):
		var u := c.unicode_at(0)
		if u < 32 or (u >= 0x7F and u < 0xA0) or (u >= 0x200B and u <= 0x200F) or (u >= 0x2028 and u <= 0x202E) or (u >= 0x2060 and u <= 0x206F) or u == 0xFEFF or u == 0xFFFD:
			continue
		out += {"[": "(", "]": ")", "{": "(", "}": ")", "<": "(", ">": ")"}.get(c, c)
	out = out.strip_edges()
	if out.length() > 38:
		out = out.left(37).strip_edges() + "…"
	return out if out != "" else "NO NAME"


# --- the channel ---

static func channel_name(ch := channel) -> String:
	match ch:
		"station":
			return RadioStation.NAME
		"mine":
			return "MY MUSIC"
		"off":
			return "OFF"
	return "GAME MUSIC"


## What this player hears where the game would have its own music: "game" | "station" | "mine" | "off".
static func on_air(where: String) -> String:
	match channel:
		"mine":
			return "mine" if me != null and not me.songs_for(where).is_empty() else "game"
		"station":
			return "station" if where == "base" and RadioStation.on_air() else "game"
	return channel


## The channel and the order as saved (SETTINGS > RESET TO DEFAULTS: SettingsRows.load_own).
static func load_settings() -> void:
	var ch := String(Game.get_setting("audio", "music_channel", "game"))
	set_shuffle(bool(Game.get_setting("audio", "my_music_shuffle", true)), false)
	set_channel(ch if ch in CHANNELS else "game", false, false)


static func set_channel(ch: String, tell := false, keep := true) -> void:
	channel = ch
	if keep:
		Game.save_setting("audio", "music_channel", ch)
	LogBatch.out("MY MUSIC channel: %s" % ch)
	if me == null:
		return
	me.set_process(true)
	if ch == "mine":
		me._tell = tell  # (once the folder's been looked at)
		me.scan()
	else:
		me._tell = false
		if tell:
			me.say(me._channel_text())
	me.changed.emit()


## The key, the quick menu: the next channel there is here.
static func step_channel(where: String) -> void:
	var all := CHANNELS.filter(func(c): return c != "station" or (where == "base" and RadioStation.on_air()))
	set_channel(all[(all.find(channel) + 1) % all.size()], true)


func _channel_text() -> String:
	if channel == "mine" and _n == 0:
		return EMPTY if _songs.is_empty() else "MY MUSIC: NONE OF THE FILES CAN BE PLAYED"
	var t := "MUSIC: " + channel_name()
	if channel != "off" and not (Game.voice_heard() if channel == "station" else Game.music_heard()):
		return t + "  (%s IS OFF IN SETTINGS)" % ("VOICE" if channel == "station" else "MUSIC")
	if channel != "game" and _held():
		return t + "  (AFTER THIS SCENE)"
	return t


static func next_track() -> void:
	if me == null:
		return
	if channel != "mine":
		me.say("NEXT SONG: ONLY ON MY MUSIC   [%s] CHANGES CHANNEL" % KeyBinds.short("music_channel"))
	elif me._n == 0:
		me.say(me._channel_text())
	else:
		me.set_process(true)
		me._off()


static func set_shuffle(on: bool, keep := true) -> void:
	shuffle = on
	if keep:
		Game.save_setting("audio", "my_music_shuffle", on)
	if me != null:
		me._bag.clear()
		me._ready_song = {}
		me._drop = me._load_th != null
		me.changed.emit()


## "3 / 12": where the song that's on is in the folder ("": none on).
func place() -> String:
	var ok := songs_for(_where)
	for i in ok.size():
		if ok[i]["key"] == _now.get("key", ""):
			return "%d / %d" % [i + 1, ok.size()]
	return ""


func song_name() -> String:
	return String(_now.get("name", ""))


## Is something of ours being heard now?
static func sounding() -> bool:
	return me != null and me._kind != "" and me._p.playing and not me._p.stream_paused and (Game.voice_heard() if me._kind == "station" else Game.music_heard())


# --- where it's heard ---

## The bus a sortie's own music starts on. It starts while the mission's still being built, seconds before sortie() has its say: on
## "Music" it was heard under the loading screen and into the mission, then gave way (a player 2026-12-24).
static func sortie_bus() -> String:
	return _mute_bus() if on_air("mission") != "game" else "Music"


## Every frame of a sortie (main._process): `level` is what the game's own music would play at (under the radio and the rest);
## `quiet`: its music is down.
static func sortie(m: Node, level: float, quiet: bool) -> void:
	if me == null:
		return
	var over := on_air("mission") != "game"
	if over and m.story != null and not m.story.sortie:
		me._scripted = m.story._tracks.values().has(m.music.stream)  # (faded out too: the silence is the story's)
		over = not me._scripted and not me._held()  # (the simulator's rounds: the sortie's music under them as it always is)
	else:
		me._scripted = false
	var bus := _mute_bus() if over else "Music"
	if m.music.bus != bus:
		m.music.bus = bus
	if channel in ["mine", "station"]:
		me._at("mission", m, level)
		me._quiet = quiet


## Every frame at the base (LobbyMusic.duck): the jukebox's level. The channel that's on there.
static func base(host: Node, level: float) -> String:
	if channel in ["mine", "station"]:
		me._at("base", host, level)
		me._quiet = false
		me._scripted = false
	return on_air("base")


## Every frame of the title screen (menu.gd): ours plays there only from the "menu" subfolder. Returns "mine" when it does (the
## title theme is to be held).
static func menu(host: Node, level: float) -> String:
	if me == null or channel != "mine":
		return "game"
	me._at("menu", host, level)
	me._quiet = false
	me._scripted = false
	return on_air("menu")


## A clean VICTORY's debrief (VictoryMusic): ours carries on through it, in the victory track's place.
static func debrief(hud: Node) -> void:
	me._debrief = weakref(hud)
	me._where = "mission"
	me._want_lvl = VictoryMusic.DB
	me.set_process(true)


## A scene with music of its own: ours waits while `n` is there.
static func hold(n: Node) -> void:
	if me != null:
		me._holds.append(weakref(n))


## Something else has the ear for now (the bedroom's radio): called every frame it does.
static func give_way() -> void:
	if me != null:
		me._yield_f = Engine.get_process_frames()


func _at(where: String, host: Node, level: float) -> void:
	_where = where
	_want_lvl = level
	_host_f = Engine.get_process_frames()
	if _host == null or _host.get_ref() != host:
		_host = weakref(host)
		_lvl = level
	if not is_processing():
		set_process(true)


static func _mute_bus() -> String:
	if AudioServer.get_bus_index(MUTE) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, MUTE)
		AudioServer.set_bus_send(i, Game.music_bus())
		AudioServer.set_bus_mute(i, true)
	return MUTE


func _debriefing() -> bool:
	var h = _debrief.get_ref() if _debrief != null else null
	return h != null and h.is_inside_tree()


func _held() -> bool:
	_holds = _holds.filter(func(w): return w.get_ref() != null and w.get_ref().is_inside_tree() and not w.get_ref().is_queued_for_deletion())
	return not _holds.is_empty() or _scripted or Engine.get_process_frames() - _yield_f <= 2


# --- playing ---

func _process(dt: float) -> void:
	if _scan_th != null and not _scan_th.is_alive():
		var found: Array = _scan_th.wait_to_finish()
		_scan_th = null
		_scan_done(found)
		if _scan_again:
			_scan_again = false
			scan()
	if _load_th != null and not _load_th.is_alive():
		var r: Dictionary = _load_th.wait_to_finish()
		_load_th = null
		_loaded(r)
	if channel == "mine" and _scan_th == null:
		_scan_t -= dt
		if _scan_t <= 0.0:
			scan()
	_label_tick(dt)
	if get_tree().paused:
		return
	var victory := _debriefing()
	var here := victory or Engine.get_process_frames() - _host_f <= 2
	var air := on_air(_where)
	var bus := Game.voice_bus() if _kind == "station" else "Music"
	if bus == "Music" and (victory or _where != "mission" or AudioServer.get_bus_index("Music") < 0):
		bus = Game.MUSIC_BUS
	var hushed := bus == "Music" and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))  # (MissionHush: the world's gone quiet)
	var want := here and air in ["mine", "station"] and (victory or not (_quiet or hushed)) and not _held()
	if _where != _seen_where:
		_seen_where = _where
		if _kind == "mine" and not _plays_here(String(_now.get("key", ""))):
			_stale = true
		if not _ready_song.is_empty() and not _plays_here(String(_ready_song["key"])):
			_ready_song = {}
	if (_kind != "" and _kind != channel) or _stale:
		want = false
	_lvl = move_toward(_lvl, _want_lvl, 12.0 * dt)
	if _kind == "" and want:
		_begin(air)
	elif _kind != "":
		_gain = move_toward(_gain, 0.0 if want else -60.0, FADE * dt)
		if _p.bus != bus:
			_p.bus = bus
		if _gain <= -60.0 and (_kind != channel or _kind == "station" or _stale):
			_off()  # (another channel; the station is live: tuned again)
		else:
			var still := _gain <= -60.0
			if _p.stream_paused != still:
				_p.stream_paused = still
			_p.volume_db = _lvl + _gain + float(_now.get("trim", 0.0))
			if _kind == "mine" and _ready_song.is_empty() and _load_th == null and not still and _p.stream.get_length() - _p.get_playback_position() < NEXT_S:
				_load_next()
	if _say_song != "" and want:
		var m = _hud()
		if m == null or m.haf_msg_t <= 0.0 or m.haf_msg.begins_with("MUSIC: ") or m.haf_msg.begins_with(SONG):  # (never over a message of the machine's)
			say(_say_song, 3.0)
			_say_song = ""
	if channel in ["game", "off"] and _kind == "" and _load_th == null and _scan_th == null and _lbl_t <= 0.0:
		_ready_song = {}
		set_process(false)


func _begin(air: String) -> void:
	if air == "station":
		_kind = "station"
		_now = {}
		_gain = -30.0
		_p.bus = Game.voice_bus()  # (as the jukebox's: the show is voices)
		_p.volume_db = -60.0
		_p.stream_paused = false
		RadioStation.tune(_p)
		changed.emit()
	elif not _ready_song.is_empty():
		_play(_ready_song)
	elif _load_th == null:
		_load_next()


func _play(r: Dictionary) -> void:
	_kind = "mine"
	_now = r
	_ready_song = {}
	_gain = -24.0
	_p.bus = Game.MUSIC_BUS  # (from the station: off the voices' bus; a sortie's "Music" the next frame)
	_p.stream_paused = false
	_p.stream = r["stream"]
	_p.volume_db = _lvl + _gain + float(r["trim"])
	_p.play()
	_say_song = SONG + String(r["name"])
	LogBatch.out("MY MUSIC: playing song %s (%.0f s, %+.1f dB)" % [place(), _p.stream.get_length(), r["trim"]])
	changed.emit()


## What's on stops and is let go of.
func _off() -> void:
	_p.stop()
	_p.stream = null
	_stale = false
	_kind = ""
	_now = {}
	_gain = -60.0


func _finished() -> void:
	if _kind == "station":
		RadioStation.tune(_p)  # (an episode ended: the next)
	elif _kind == "mine":
		_off()


func _load_next() -> void:
	var s := _next_song()
	if s.is_empty():
		return
	_drop = false
	_load_th = Thread.new()
	_load_th.start(_load.bind(s, _trims.get(s["key"], INF)), Thread.PRIORITY_LOW)


func _next_song() -> Dictionary:
	var by := {}
	var order: Array = []
	for s in songs_for(_where):
		by[s["key"]] = s
		order.append(s["key"])
	if order.is_empty():
		return {}
	if shuffle:
		_bag = _bag.filter(func(k): return by.has(k))
		if _bag.is_empty():
			_bag = order.duplicate()
			_bag.shuffle()
			if _bag.size() > 1 and _bag[0] == _last:
				_bag.append(_bag.pop_front())
		_last = _bag.pop_front()
	else:
		_last = order[(order.find(_last) + 1) % order.size()]
	return by[_last]


func _plays_here(key: String) -> bool:
	for s in songs_for(_where):
		if s["key"] == key:
			return true
	return false


func _loaded(r: Dictionary) -> void:
	var s: Dictionary = r["song"]
	if r.has("why"):
		if r["why"] == "busy":
			_wait[s["key"]] = true
		else:
			var i := 0
			while i < _songs.size() and _songs[i]["key"] != s["key"]:
				i += 1
			_pass_over(s, r["why"], i + 1)
		_count()
		if _n == 0 and _wait.is_empty() and channel == "mine":
			say(_channel_text(), 4.0)
		changed.emit()
		return
	_trims[s["key"]] = r["trim"]
	if _drop or channel != "mine" or not _plays_here(String(s["key"])):
		_drop = false
	else:
		_ready_song = {"key": s["key"], "name": s["name"], "stream": r["stream"], "trim": r["trim"]}


# --- a file (on the thread) ---

static func _load(s: Dictionary, trim := INF) -> Dictionary:
	var f := FileAccess.open(s["file"], FileAccess.READ)
	if f == null:
		return {"song": s, "why": "busy"}  # (being copied in, or gone again)
	var size := f.get_length()
	if size > FILE_MAX:
		return {"song": s, "why": "too big"}
	var b := f.get_buffer(size)
	f.close()
	var ext := String(s["file"]).get_extension().to_lower()
	var at := _check(b, ext)
	if at < 0:
		return {"song": s, "why": "empty" if b.is_empty() else "not a readable %s" % ext.to_upper()}
	var st: AudioStream
	match ext:
		"mp3":
			st = AudioStreamMP3.load_from_buffer(b)
		"ogg":
			st = AudioStreamOggVorbis.load_from_buffer(b)
		"wav":
			st = AudioStreamWAV.load_from_buffer(b)
	if st == null or st.get_length() < SHORTEST:
		return {"song": s, "why": "not a readable %s" % ext.to_upper() if st == null else "under a second long"}
	return {"song": s, "stream": st, "trim": trim if trim != INF else clampf(LOUD - _loudness(st, b, at), -15.0, 6.0)}


## Is it what its name says? Looked at here first, as the engine's own readers shout an error about a file that isn't. Where its
## sound starts; -1: no.
static func _check(b: PackedByteArray, ext: String) -> int:
	match ext:
		"mp3":
			var at := 0
			while at + 10 < b.size() and b[at] == 0x49 and b[at + 1] == 0x44 and b[at + 2] == 0x33:  # ("ID3": tags, a cover)
				at += 10 + ((b[at + 6] & 127) << 21 | (b[at + 7] & 127) << 14 | (b[at + 8] & 127) << 7 | (b[at + 9] & 127))
			return _mp3_frames(b, at, 65536)
		"ogg":
			if b.size() < 64 or b.slice(0, 4).get_string_from_ascii() != "OggS" or b.slice(28, 35) != PackedByteArray([1, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73]):
				return -1  # (not Ogg, or not Vorbis in it: Opus)
			var at := 0
			while at < b.size():  # (every page whole, to the end)
				if at + 27 > b.size() or b.decode_u32(at) != 0x5367674F or at + 27 + b[at + 26] > b.size():
					return -1
				var n := b[at + 26]
				var body := 0
				for i in n:
					body += b[at + 27 + i]
				at += 27 + n + body
			return 0 if at == b.size() else -1
		"wav":
			if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE":
				return -1
			var at := 12
			var fmt := false
			while at + 8 <= b.size():
				var id := b.slice(at, at + 4).get_string_from_ascii()
				var n := b.decode_u32(at + 4)
				if id == "fmt " and at + 24 <= b.size():
					fmt = b.decode_u16(at + 8) in [1, 3] and b.decode_u16(at + 10) in [1, 2] and b.decode_u32(at + 12) > 0 and b.decode_u16(at + 22) in [8, 16, 24, 32]
				elif id == "data":
					return at + 8 if fmt and n > 0 and at + 8 + n <= b.size() else -1
				at += 8 + n + (n & 1)
	return -1


const MP3_KBPS := [[0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320], [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]]
const MP3_HZ := [44100, 48000, 32000]


## An MP3 frame's length at `at` (0: none starts there).
static func _mp3_frame(b: PackedByteArray, at: int) -> int:
	if at < 0 or at + 4 > b.size() or b[at] != 0xFF or (b[at + 1] & 0xE6) != 0xE2:  # (the sync, layer III)
		return 0
	var ver := (b[at + 1] >> 3) & 3  # (3: MPEG 1, 2: MPEG 2, 0: MPEG 2.5)
	var br := b[at + 2] >> 4
	var sr := (b[at + 2] >> 2) & 3
	if ver == 1 or br == 0 or br == 15 or sr == 3:
		return 0
	var hz: int = MP3_HZ[sr] >> (0 if ver == 3 else (1 if ver == 2 else 2))
	return (144000 if ver == 3 else 72000) * int(MP3_KBPS[0 if ver == 3 else 1][br]) / hz + ((b[at + 2] >> 1) & 1)


## The first place from `at` (within `reach` bytes) where three frames follow each other; -1: nowhere.
static func _mp3_frames(b: PackedByteArray, at: int, reach: int) -> int:
	for i in range(at, mini(at + reach, b.size() - 4)):
		if b[i] != 0xFF:
			continue
		var n := _mp3_frame(b, i)
		if n > 0:
			var n2 := _mp3_frame(b, i + n)
			if n2 > 0 and _mp3_frame(b, i + n + n2) > 0:
				return i
	return -1


## How loud a song is (dB, both channels' power), by ear for six places along it, the quiet ones left out. An MP3 is cut for
## it: going to a place in one means decoding all the way there (a second, for an hour-long file).
static func _loudness(st: AudioStream, b: PackedByteArray, at: int) -> float:
	const PLACES := 6
	var loud: Array = []
	for i in PLACES:
		var k := (i + 0.5) / PLACES
		var pb: AudioStreamPlayback
		if st is AudioStreamMP3:
			var a := _mp3_frames(b, at + int((b.size() - at) * k), 65536)
			var bit := AudioStreamMP3.load_from_buffer(b.slice(a, mini(a + 65536, b.size()))) if a >= 0 else null
			if bit == null:
				continue
			pb = bit.instantiate_playback()
			pb.start(0.0)
		else:
			pb = st.instantiate_playback()
			pb.start(st.get_length() * k)
		var sum := 0.0
		var n := 0
		var fr := pb.mix_audio(1.0, 24576)  # (half a second)
		for j in range(4096, fr.size(), 9):
			sum += fr[j].length_squared()
			n += 1
		if n > 0 and sum > 0.0:
			loud.append(sum / n)
	if loud.is_empty():
		return LOUD
	var top: float = loud.max()
	var kept := loud.filter(func(v): return v > top * 0.06)
	return 10.0 * log(kept.reduce(func(a, v): return a + v, 0.0) / kept.size()) / log(10.0)


# --- on the screen ---

## The HUD of the sortie we're in (null: not in one).
func _hud():
	var m = PadInput.mission()
	return m.hud if m != null and is_instance_valid(m.hud) else null


## A brief word on it: the HUD's own message in a sortie, a line at the top of the screen at the base.
func say(text: String, secs := 2.5) -> void:
	_say_song = ""
	var h = _hud()
	if h != null:
		h.toast(text, secs)
		return
	if _lbl == null:
		_layer = CanvasLayer.new()
		_layer.layer = 90
		add_child(_layer)
		_lbl = Label.new()
		_lbl.add_theme_font_override("font", Game.font)
		_lbl.add_theme_font_size_override("font_size", 18)
		_lbl.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
		_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		_lbl.add_theme_constant_override("outline_size", 6)
		_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
		_lbl.offset_top = 54.0  # (under the keys' line)
		_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_lbl)
	_lbl.text = text
	_lbl_t = secs
	set_process(true)


func _label_tick(dt: float) -> void:
	if _lbl_t > 0.0:
		_lbl_t -= dt
		_lbl.modulate.a = clampf(_lbl_t / 0.4, 0.0, 1.0)


## A toast as the event log may have it: never a song's name.
static func scrub(t: String) -> String:
	return "MY MUSIC: a song" if t.begins_with(SONG) else t
