extends "res://scripts/story_core.gd"
## Part of story.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 12: story music: preload, start, per-beat
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is story.gd, which extends the top layer.



func _preload_music() -> void:
	var lists: Array = []
	for bt in data["beats"]:
		lists.append(bt.get("cues", []))
	if data.get("carrier_start") is Dictionary:
		lists.append(data["carrier_start"].get("deck", []))  # (THE WAIT ON THE PADS: its own cues, the dread under the hangar)
	for cl in lists:
		for c in cl:
			if String(c[1]) in ["music", "music_after", "alarm"] and not _tracks.has(String(c[2])):
				var s := load(String(c[2])) as AudioStreamMP3
				s.loop = false  # (looped by hand, between bar lines)
				_tracks[String(c[2])] = s


## The "alarm" cue: a sound in the cockpit over the music and the radio, on its own player. It plays at `db`, eases to
## `low_db` over 3 s once `full_s` is up (the radio comes through), and ends with the file or after `len_s`.
func _alarm_start(c: Array) -> void:
	# A GAME OPERATION's bare ["alarm"] event, or one naming a track the mission's beats don't load: nothing sounds (as
	# docs/MOD_REFERENCE.md says). A debug run stopped here on the missing values, but a release build reads on, so the
	# stream was null and its get_length() crashed the game (NDIV.exe+0xB94AE8: NDIV-4C, NDIV-4F, NDIV-3Y, 0.7.9).
	if c.size() < 6 or not _tracks.get(String(c[2])) is AudioStream:
		if _log:
			var why := "no track given" if c.size() < 3 else ("too few values" if c.size() < 6 else "%s not loaded" % String(c[2]).get_file())
			LogBatch.out("STORY %.1f alarm: %s, nothing sounds" % [m.mission_t, why])
		return
	if is_instance_valid(_alarm):
		_alarm.queue_free()
	_alarm = AudioStreamPlayer.new()
	_alarm.stream = _tracks[String(c[2])]
	_alarm.bus = Game.alerts_bus()  # (open, never ducked; ALERTS VOLUME)
	_alarm.volume_db = float(c[3])
	add_child(_alarm)
	_alarm.play()
	var length := float(c[6]) if c.size() > 6 else _alarm.stream.get_length()
	var tw := _alarm.create_tween()
	tw.tween_interval(float(c[4]))
	tw.tween_property(_alarm, "volume_db", float(c[5]), 3.0)
	tw.tween_interval(maxf(length - float(c[4]) - 6.0, 0.0))
	tw.tween_property(_alarm, "volume_db", -60.0, 3.0)
	tw.tween_callback(_alarm.queue_free)
	if _log:
		LogBatch.out("STORY %.1f alarm: %s for %.1f s" % [m.mission_t, String(c[2]).get_file(), length])


## A story track starts (the "music" cue's, at once or after the crossfade out of the last one).
func _music_start(c: Array) -> void:
	if _music_was == null:
		_music_was = m.music.stream
	# (, fade-in s): from silence up to its level over that long. loop to <= loop from: no loop.
	m.music.stream = _tracks[String(c[2])]
	_music_base = (float(c[6]) if c.size() > 6 else 0.0) + (5.0 if ExplosionAudio.OLD_MIX else 0.0)  # (dB up: it has to carry under the radio)
	if sortie:
		_music_base = minf(_music_base, SORTIE_MUSIC_MAX)  # (a modular sortie's tracks: never pushed past the cap)
	var fade_in := float(c[7]) if c.size() > 7 else 0.0
	m.music_trim = _music_base - (40.0 if fade_in > 0.0 else 0.0)
	_trim_to = _music_base
	_trim_rate = 40.0 / fade_in if fade_in > 0.0 else 0.0
	m.music.volume_db = m.MUSIC_DB + m.music_trim  # (the first hit lands full, the radio ducks it after)
	m.music.play(float(c[3]))
	_music_loop = [float(c[4]), float(c[5])] if float(c[5]) > float(c[4]) else []
	_music_fade = 0.0
	if _log:
		LogBatch.out("STORY %.1f music: %s from %.2f s (loop %s, %+.1f dB, fade in %.1f s)" % [m.mission_t, String(c[2]).get_file(), float(c[3]), str(_music_loop), _music_base, fade_in])


func _music(dt: float) -> void:
	if _music_xfade > 0.0:
		_music_xfade -= dt
		m.music_trim -= 40.0 / MUSIC_XFADE * dt
		if _music_xfade <= 0.0 or m.music_trim <= -40.0:
			_music_xfade = 0.0
			var nc := _music_next
			_music_next = []
			if not nc.is_empty():
				_music_start(nc)
		return
	if not _music_after.is_empty() and (not m.music.playing or m.music.get_playback_position() >= m.music.stream.get_length() - 0.05):
		var ac := _music_after
		_music_after = []
		_music_start(ac)
		return
	if _music_fade <= 0.0 and _trim_rate > 0.0:
		m.music_trim = move_toward(m.music_trim, _trim_to, _trim_rate * dt)
		if is_equal_approx(m.music_trim, _trim_to):
			_trim_rate = 0.0
	if _music_loop.is_empty() and _music_fade <= 0.0:
		return
	if _log and fmod(m.mission_t, 5.0) < dt:
		var wb := AudioServer.get_bus_index(m.music.bus)
		LogBatch.out("STORY %.1f music: playing %s at %.2f s, %.1f dB (trim %.1f), bus %s (%d) at %.1f dB mute %s" % [m.mission_t, m.music.playing, m.music.get_playback_position(), m.music.volume_db, m.music_trim,
			m.music.bus, wb, AudioServer.get_bus_volume_db(wb) if wb >= 0 else 0.0, AudioServer.is_bus_mute(wb) if wb >= 0 else false])
	if _music_fade > 0.0:
		m.music_trim -= 50.0 / _music_fade * dt
		if m.music_trim <= -50.0:
			_music_loop = []
			_music_fade = 0.0
			if _music_was != null and _music_restore:
				m.music.stream = _music_was
				m.music.play()
			else:
				m.music.stop()
			m.music_trim = 0.0
			m.music.volume_db = -30.0  # (and it rises back in at its own pace)
			return
	if not _music_loop.is_empty() and m.music.playing and m.music.get_playback_position() >= float(_music_loop[1]):
		m.music.seek(float(_music_loop[0]) + m.music.get_playback_position() - float(_music_loop[1]))
