class_name Sfx
extends Node
## One-shot sounds heard in the cockpit: picks one of a sound's recorded takes
## (audio/sfx/<name>_<n>.mp3|wav|ogg) and plays it with a slight random pitch and level, so
## repeated shots never sound identical. Missing sounds are skipped silently (the synthesised
## cockpit audio still carries a thump for guns and hits).

const VOICES := 24
static var voice_n := VOICES  # (EFFECTS & ANIMATION (CPU) LOW: the round-robin over fewer: the oldest cut sooner)
const DIR := "res://audio/sfx/"

var _bank := {}  # name -> Array[AudioStream]
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _files := {}  # every take in DIR (path -> true), loading in the background from the start
var _log := "--inputlog" in OS.get_cmdline_user_args()  # tests: name every sound played
var jet: JetAudio  # the hard dash's and the big jump's jet-engine layers (own and other machines')


func _ready() -> void:
	ExplosionAudio.ensure_buses()
	jet = JetAudio.new()
	add_child(jet)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "World"  # ducks under a huge blast (ExplosionAudio)
		add_child(p)
		_players.append(p)
	# Every take starts loading in the background now (as the radio's lines do): the first kill,
	# trample or claw hit of a mission used to load its takes from disk mid-fight (1.5-4 ms each).
	var pre := Prefetch.new()
	add_child(pre)
	for f in DirAccess.get_files_at(DIR):
		var path := DIR + f.trim_suffix(".import").trim_suffix(".remap")
		if path.get_extension() in ["mp3", "wav", "ogg"] and not _files.has(path):
			_files[path] = true
			pre.request(path)


# --- Looping beds that come and go (perf 2026-10-21) ------------------------------------------------
## AudioStreamPlayer.play(from) seeks the stream on the main thread, and an Ogg Vorbis seek decodes its way
## there: 2-7 ms each time a loop came back in at a random point (the canopy rattle, the front's battle
## bed...). A loop is started once at its random point when it's made (loop_prime: paused, silent) and then
## only paused and resumed (loop_on / loop_off): the same sound, never a seek mid-mission.
static func loop_prime(pl: AudioStreamPlayer, max_from: float) -> void:
	if pl.stream != null and pl.is_inside_tree():
		pl.play(randf() * max_from)
		pl.stream_paused = true


static func loop_on(pl: AudioStreamPlayer, max_from: float) -> void:
	if pl.stream_paused:
		pl.stream_paused = false
	elif not pl.playing:
		pl.play(randf() * max_from)


static func loop_off(pl: AudioStreamPlayer) -> void:
	if pl.playing and not pl.stream_paused:
		pl.stream_paused = true


func has(sound: String) -> bool:
	return not _takes(sound).is_empty()


## volume_db is the base level; distance (metres) fades sounds heard from outside the mech.
## falloff: the distance (m) over which it loses its first ~6 dB (gunfire carries further).
func play(sound: String, volume_db := 0.0, pitch_spread := 0.06, distance := 0.0, pitch := 1.0, falloff := 60.0) -> void:
	var takes := _takes(sound)
	if takes.is_empty():
		return
	if _log:
		LogBatch.out("SFX %s %.1f dB%s" % [sound, volume_db, " at %.0f m" % distance if distance > 0.0 else ""])
	var p := _players[_next]
	_next = (_next + 1) % clampi(voice_n, 1, VOICES)
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_spread, pitch_spread))
	p.volume_db = volume_db + randf_range(-1.5, 1.0) - (20.0 * log(1.0 + distance / falloff) / log(10.0) if distance > 0.0 else 0.0)
	p.play()


## Streams handed in, not a name in audio/sfx (a mod gun's own reload: Equipment.sound_takes).
func play_takes(takes: Array, volume_db := 0.0, pitch_spread := 0.06) -> void:
	if takes.is_empty():
		return
	if _log:
		LogBatch.out("SFX own %s %.1f dB" % [(takes[0] as AudioStream).resource_path, volume_db])
	var p := _players[_next]
	_next = (_next + 1) % clampi(voice_n, 1, VOICES)
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	p.volume_db = volume_db + randf_range(-1.5, 1.0)
	p.play()


## One voice of its own for `sound`: while it's still playing a new call does nothing (no stacked
## copies). For machinery that can be re-commanded mid-travel (the pintle servo: spamming T used to
## pile up to six overlapping 0.8 s takes, a broadband roar that read as the jump units boosting).
## Returns true if it started.
var _single := {}  # sound -> AudioStreamPlayer


func play_single(sound: String, volume_db := 0.0, pitch_spread := 0.06) -> bool:
	var takes := _takes(sound)
	if takes.is_empty():
		return false
	var p: AudioStreamPlayer = _single.get(sound)
	if p == null:
		p = AudioStreamPlayer.new()
		p.bus = "World"
		add_child(p)
		_single[sound] = p
	if p.playing:
		return false
	if _log:
		LogBatch.out("SFX %s %.1f dB (single)" % [sound, volume_db])
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	p.volume_db = volume_db + randf_range(-1.5, 1.0)
	p.play()
	return true


func _takes(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	var list: Array = []
	for n in range(1, 9):
		for ext in ["mp3", "wav", "ogg"]:
			var path := XinbaContent.file("res://audio/sfx/%s_%d.%s" % [sound, n, ext])
			if _exists(path):
				list.append(load(path))
	if list.is_empty():
		for ext in ["mp3", "wav", "ogg"]:
			var path := "res://audio/sfx/%s.%s" % [sound, ext]
			if _exists(path):
				list.append(load(path))
	_bank[sound] = list
	return list


func _exists(path: String) -> bool:
	return _files.has(path) if not _files.is_empty() and not path.begins_with(XinbaContent.ROOT) else ResourceLoader.exists(path)


# --- Heard through the hull (the Developer 2026-10-15: the melee sounds, remembering we're inside a cockpit) ---

## The machine's own melee (the sword, the fists, the grab, the stomps: SwordCqb / HandGrab / Stomp) as the
## pilot hears it: through the frame, the highs gone (HULL_LP), a short boxy metal ring (the cockpit's
## shell: HULL_ROOM), a little weight added low. Its own bus, MeleeHull, into World (the blasts' ducking).
const HULL_BUS := "MeleeHull"
const HULL_LP := 2600.0  # Hz
const HULL_VOICES := 8
var _hull_players: Array[AudioStreamPlayer] = []
var _hull_next := 0


func _hull_setup() -> void:
	if AudioServer.get_bus_index(HULL_BUS) < 0:
		var bi := AudioServer.bus_count
		AudioServer.add_bus(bi)
		AudioServer.set_bus_name(bi, HULL_BUS)
		AudioServer.set_bus_send(bi, "World" if AudioServer.get_bus_index("World") >= 0 else Game.sfx_bus())
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = HULL_LP
		AudioServer.add_bus_effect(bi, lp)
		var eq := AudioEffectEQ6.new()  # (the frame's weight: a little more low end, less upper-mid)
		eq.set_band_gain_db(0, 3.0)
		eq.set_band_gain_db(1, 2.0)
		eq.set_band_gain_db(3, -2.0)
		AudioServer.add_bus_effect(bi, eq)
		var rv := AudioEffectReverb.new()  # (the cockpit's metal shell: small, hard, short)
		rv.room_size = 0.18
		rv.damping = 0.35
		rv.spread = 0.6
		rv.wet = 0.18
		rv.dry = 0.9
		rv.predelay_msec = 8.0
		AudioServer.add_bus_effect(bi, rv)
	for i in HULL_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = HULL_BUS
		add_child(p)
		_hull_players.append(p)


## A melee sound through the hull (MeleeHull).
func play_hull(sound: String, volume_db := 0.0, pitch_spread := 0.06, pitch := 1.0) -> void:
	var takes := _takes(sound)
	if takes.is_empty():
		return
	if _hull_players.is_empty():
		_hull_setup()
	if _log:
		LogBatch.out("SFX (hull) %s %.1f dB" % [sound, volume_db])
	var p := _hull_players[_hull_next]
	_hull_next = (_hull_next + 1) % _hull_players.size()
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_spread, pitch_spread))
	p.volume_db = volume_db + randf_range(-1.5, 1.0)
	p.play()

