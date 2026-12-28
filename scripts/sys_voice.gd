class_name SysVoice
extends Node
## The TSF's onboard system voice: a calm, slightly robotic Japanese female computer (ElevenLabs
## "River", the same voice and treatment as "riroodo"), speaking Engrish-flavoured callouts:
##   sys_reload        "riroodo... riroodo" (weapons.gd, an empty magazine)
##   sys_mode_<mode>   a flight-mode change: noe ("noey-modo", ノイモード: one flowing word), haf, jump, walk ("Walk-oo Modo")
##                     (sys_mode_hover is retired: hovering IS jump mode, the terrain assist a sub-state)
##   sys_assist_on/off "chikei tsuijuu, kidou / kaijo" (地形追従、起動 / 解除): jump mode's terrain
##                     assist switched (main.gd _on_assist_event; X, or C held through it)
##   sys_feed_off      "eizou, teishi" (映像停止): the sensor feed switched off (N)
##   sys_boot          "shisutemu, kidou" (システム起動): the screens booting after boarding (Embark)
##   sys_armed         "anzen souchi, kaijo" (安全装置解除): the safeties released on the lead's order
##                     (story.gd's "safeties" cue: FIREFLIES' first fight, "Hotaru, weapons free!")
##   sys_class_<kind>  a BETA class identified (target_id.gd): "Gurappuraa-kyuu, kakunin" (グラップラー級、確認),
##                     tank, warrior (ソルジャー級), grappler, destroyer, laser
## Clips live in audio/sfx/<name>_<n>.wav. Rate-limited: never over itself, a short gap after
## each clip, per-clip cooldowns, and a mode callout only once the mode has settled (flicking
## Ctrl / X / H says only where you ended up). B toggles it all (Game.sys_voice_on, saved).
## COCKPIT VOICE (SETTINGS > AUDIO; list item 46, 2026-12-21: country voices "based on common TSF makers"): the same 15 lines
## in American English, Russian, German or Mandarin, each a designed ElevenLabs voice (Claude Actors - TSF System Voice ...,
## docs/voices.md), at audio/sfx/sys_<lang>_<name minus "sys_">_<n>.wav (sys_ru_class_laser_1.wav); a missing one says the
## Japanese clip. Left on JAPANESE, a custom TSF's tsf.json "cockpit_voice" picks it (TsfCustom); built-in machines stay Japanese.

const DB := -3.0
const GAP := 0.35  # s of quiet after a clip before the next may start
const SETTLE := 0.6  # s a flight mode must hold before it's announced
const MODE_COOLDOWN := 3.0  # the same mode callout no more often than this

var hud: Hud
var _player: AudioStreamPlayer
var _bank := {}  # name (Japanese) or "<lang>:<name>" -> Array[AudioStream]
var _busy_until := 0.0
var _last := {}  # name -> when it last played (s)
var _announced := ""  # the mode family last announced ("" before the sortie settles)
var _pending := ""
var _settle := 0.0
var _clock := 0.0
var _log := false
var _machine := ""  # the player's custom TSF's own cockpit voice ("" none: TsfCustom "cockpit_voice")

## COCKPIT VOICE: a language code -> its name on the settings row. "ja" first: the default.
const LANGS := {"ja": "JAPANESE", "en": "AMERICAN", "ru": "RUSSIAN", "de": "GERMAN", "zh": "CHINESE"}
static var _lang := ""  # the setting ("" until read from the settings file)


## The COCKPIT VOICE setting: "ja" (the default), "en", "ru", "de" or "zh".
static func setting() -> String:
	if _lang == "":
		var v := str(Game.get_setting("audio", "cockpit_voice", "ja"))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--cockpit-voice="):  # (tests: this run's, never saved)
				v = a.get_slice("=", 1)
		_lang = lang_of(v) if lang_of(v) != "" else "ja"
	return _lang


static func set_setting(l: String) -> void:
	_lang = l if LANGS.has(l) else "ja"
	Game.save_setting("audio", "cockpit_voice", _lang)


## A language code from a code or a name ("ru", "RUSSIAN", "russian"); "" if it's none of them.
static func lang_of(v: String) -> String:
	var s := v.strip_edges().to_lower()
	if LANGS.has(s):
		return s
	for k: String in LANGS:
		if String(LANGS[k]).to_lower() == s:
			return k
	return ""


func _ready() -> void:
	ExplosionAudio.ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.bus = Game.sys_voice_bus()  # (VOICE VOLUME; it dips with the World bus as ever: _level)
	add_child(_player)
	for a in OS.get_cmdline_user_args():
		_log = _log or a.begins_with("--shots=") or a == "--sysvlog"
	var st := MechModel.player_style()
	if TsfCustom.has(st):
		_machine = String(TsfCustom.entry(st).get("cockpit_voice", ""))


## The language said now: the setting, or with it on JAPANESE the custom machine's own.
func lang() -> String:
	var l := setting()
	return _machine if l == "ja" and _machine != "" else l


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func has(name: String) -> bool:
	return not _takes(name).is_empty()


## Say a clip unless the voice is off, already speaking, or it said this one under `cooldown`
## seconds ago. Returns true if it's playing.
static var _mute_test := "--nosysvoice" in OS.get_cmdline_user_args()  # (tests: sound captures without the callouts)


func say(name: String, cooldown := 0.0) -> bool:
	var now := _now()
	if _mute_test or not Game.sys_voice_on or now < _busy_until or now - float(_last.get(name, -1.0e9)) < cooldown:
		return false
	var takes := _takes(name)
	if takes.is_empty():
		return false
	var s: AudioStream = takes[randi() % takes.size()]
	_player.stream = s
	_player.volume_db = DB
	_level()
	_player.play()
	DevFlags.note("sys_voice", name, _player, {"speaker_name": "SYSTEM VOICE"})
	_last[name] = now
	_busy_until = now + s.get_length() + GAP
	if _log:
		LogBatch.out("SYSVOICE %.1f %s %s %s" % [_clock, name, lang(), s.resource_path.get_file()])
	return true


## B: the system voice on / off, saved; a brief toast says which.
func toggle() -> void:
	Game.sys_voice_on = not Game.sys_voice_on
	Game.save_setting("audio", "sys_voice", Game.sys_voice_on)
	if not Game.sys_voice_on and _player.playing:
		_player.stop()
		_busy_until = 0.0
	if hud:
		hud.toast("SYSTEM VOICE ON   [B]" if Game.sys_voice_on else "SYSTEM VOICE OFF   [B]")


## Its level: VOICE VOLUME, and down with the World bus under a huge blast or the radio (it used to play on World, which
## the EFFECTS VOLUME turns down now).
func _level() -> void:
	var wb := AudioServer.get_bus_index("World")
	var bi := AudioServer.get_bus_index(Game.SYS_VOICE_BUS)
	if wb >= 0 and bi >= 0:
		AudioServer.set_bus_volume_db(bi, AudioServer.get_bus_volume_db(wb) + Game.level_db(Game.voice_volume))


## Per frame: announce the flight mode once it has settled after a change.
func update(dt: float, p: PilotMech) -> void:
	_clock += dt
	if _player.playing:
		_level()
	var fam := _family(p)
	if fam == "":
		_pending = ""
		return
	if _announced == "":
		_announced = fam  # the sortie's opening mode goes unsaid
		_pending = fam
		return
	if fam != _pending:
		_pending = fam
		_settle = 0.0
	_settle += dt
	if _pending == _announced or _settle < SETTLE:
		return
	var word := _pending
	if _pending == "upright":
		# Upright: "walk" (Walk-oo Modo) once it's on its legs; still in the air after a while
		# (falling off a ledge, the units idle), "jump".
		if p.grounded:
			word = "walk"
		elif _settle >= 1.6 or p.agl > 30.0:
			word = "jump"
		else:
			return
	# (third person: unsaid unless Game.mode_voice_3p; the mode still counts as announced, so a later switch to the cockpit says nothing stale)
	var quiet := not Game.mode_voice_3p and hud != null and hud.world_cam != null and hud.world_cam.current and hud.world_cam.is_inside_tree()
	if quiet or not Game.sys_voice_on or say("sys_mode_" + word, MODE_COOLDOWN) or _now() - float(_last.get("sys_mode_" + word, -1.0e9)) < MODE_COOLDOWN:
		_announced = _pending  # said (or off, or just said: no repeat)


func _family(p: PilotMech) -> String:
	if p == null or not p.alive or p.phase != "mech" or p.downed or p.jump_lost:
		return ""
	if p.haf:
		return "haf"
	if p.noe:
		return "noe"
	if p.hover or (p.jets_lit and not p.grounded):
		return "jump"  # JUMP MODE: up on the units (the terrain assist on or off: the same mode)
	return "upright"


## A clip's takes in the cockpit voice's language (lang()); none recorded in it, the Japanese ones.
func _takes(name: String) -> Array:
	var l := lang()
	if l == "ja":
		return _load_takes(name, name)
	var key := "%s:%s" % [l, name]
	if not _bank.has(key):
		var own := _load_takes(key, "sys_%s_%s" % [l, name.trim_prefix("sys_")])
		if own.is_empty():
			_bank[key] = _load_takes(name, name)
	return _bank[key]


## The takes res://audio/sfx/<stem>_1..8.wav, loaded once (kept under `key`).
func _load_takes(key: String, stem: String) -> Array:
	if not _bank.has(key):
		var list: Array = []
		for n in range(1, 9):
			var path := "res://audio/sfx/%s_%d.wav" % [stem, n]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_bank[key] = list
	return _bank[key]
