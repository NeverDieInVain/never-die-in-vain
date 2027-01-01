class_name LobbyPa
extends RefCounted
## THE BASE PA (drawn out of lounge.gd's _pa for the iso base; the Developer 2026-10-31: "no voice over for the mission
## call"): the recorded announcement from data/pa_lines.json (the mission's own, pa_<mission id>, else the generic
## pa_primed with the mission's name in the English subtitle; a scrub is Col. Kuze's pa_scrub_hq), played from
## audio/lounge/pa/<id>.wav, and its subtitle handed to the lobby's `say` (who, text, secs, face).

var _player: AudioStreamPlayer
var _lines := {}
var _host: Node
var _call := 0  # (which announcement is on: a newer one stops an older one's "parts")


func _init(host: Node) -> void:
	_host = host


## The base's routine announcements (pa_lines.json "ambient": the duty NCO, CP), one picked at random, never the one
## just heard (the Developer 2026-10-31: "record some PA lines suitable for a military base ... that play periodically").
var _last_amb := ""
func ambient(say: Callable) -> void:
	_load()
	var pool := []
	for id in _lines:
		if bool(_lines[id].get("ambient", false)) and id != _last_amb:
			pool.append(id)
	if pool.is_empty():
		return
	_last_amb = pool[randi() % pool.size()]
	call_out(_last_amb, "", say)


func _load() -> void:
	if _lines.is_empty() and FileAccess.file_exists("res://data/pa_lines.json"):
		for l in Mods.read_json("res://data/pa_lines.json").get("lines", []):
			_lines[String(l["id"])] = l


func call_out(id: String, en_fallback: String, say: Callable, generic := "pa_primed") -> void:
	_load()
	_call += 1
	if not _lines.has(id) and id.ends_with("_v2"):
		id = id.trim_suffix("_v2")  # (hunt_laser_v2, THE LASERJAGD now: the call recorded for it as hunt_laser)
	var l: Dictionary = _lines.get(id, {})
	var text := "%s\n%s" % [l["ja"], l["en"]] if not l.is_empty() else en_fallback
	if id == generic and not l.is_empty():
		text = "%s\n%s" % [l["ja"], en_fallback]  # (a generic call: the English names the sortie)
	elif l.is_empty() and not id.begins_with("pa_scrub") and _lines.has(generic):
		l = _lines[generic]  # (the generic call; the subtitle still names the mission)
		text = "%s\n%s" % [l["ja"], en_fallback]
	var secs := 6.0
	var path := "res://audio/lounge/pa/%s.wav" % String(l.get("id", id))
	if ResourceLoader.exists(path):
		if _player == null:
			_player = AudioStreamPlayer.new()
			_player.bus = Game.pa_bus()  # (BASE PA VOLUME, and VOICE ACTING: muted with the setting)
			_host.add_child(_player)
		_player.volume_db = float(l.get("db", 0.0))  # (a line recorded louder than the rest, levelled with them: about -16.5 LUFS)
		_player.stream = load(path)
		_player.play()
		DevFlags.note("pa", String(l.get("id", id)), _player, {"subtitle": Game.subtitle(text)})
		secs = maxf((_player.stream as AudioStream).get_length() - 2.5, 4.0)  # (the room's tail rings on after the words)
	print("PA %s: %s (%s)" % [id, path if ResourceLoader.exists(path) else "no audio", text.replace("\n", " / ")])
	# Whose voice: the captain's, or the line's "speaker" (HQ for a scrub: radio_lines.json speakers) with their own
	# name and portrait.
	var sp := String(l.get("speaker", ""))
	if sp != "":
		var info: Dictionary = Mods.read_json("res://data/radio_lines.json").get("speakers", {}).get(sp, {})
		var face_path := "res://assets/portraits/%s.png" % String(info.get("portrait", sp.to_lower()))
		_show(l, "%s  (PA)" % String(info.get("name", sp)), text, secs, load(face_path) if ResourceLoader.exists(face_path) else null, say)
		return
	_show(l, "CAPT. KURENAI  (PA)", text, secs, null, say)


## The subtitle: whole, or a long line's "parts" ([{at, ja, en}], at = seconds into the recording) one after another.
func _show(l: Dictionary, who: String, text: String, secs: float, face: Texture2D, say: Callable) -> void:
	var parts: Array = l.get("parts", [])
	if parts.is_empty():
		say.call(who, text, secs, face)
		return
	var n := _call
	for i in parts.size():
		var at := float(parts[i].get("at", 0.0))
		var till := float(parts[i + 1].get("at", 0.0)) if i + 1 < parts.size() else maxf(secs, at + 4.0)
		var t := "%s\n%s" % [parts[i].get("ja", ""), parts[i].get("en", "")]
		_host.get_tree().create_timer(maxf(at, 0.01), false).timeout.connect(func() -> void:
			if n == _call and say.is_valid():
				say.call(who, t, till - at + 0.05, face))
