class_name RadioStation
extends RefCounted
## THE RADIO STATION (the Developer 2026-11-07: "add it as a radio station for the jukebox, and a radio in our bedrooms as a
## buyable commisary option"): Beta Late Than Never, the international late-night phone-in (host May Day; built with
## tools/voice/radio_show_mix.py, voice/radio/beta_late/). Every episode in audio/radio_stations, played back to back
## round the clock off the wall clock, so tuning in always lands mid-broadcast and every machine (and the jukebox and a
## bedroom radio) is on the same moment of the show without sending anything.

const DIR := "res://audio/radio_stations"
const NAME := "BETA LATE THAN NEVER"

static var _eps: Array = []  # [path, seconds], in file order


static func episodes() -> Array:
	if _eps.is_empty():
		var dir := DirAccess.open(DIR)
		if dir != null:
			var names: Array[String] = []
			for f in dir.get_files():
				var n := f.trim_suffix(".import")
				if (n.ends_with(".mp3") or n.ends_with(".ogg")) and not names.has(n):
					names.append(n)
			names.sort()
			for n in names:
				var s: AudioStream = load(DIR + "/" + n)
				if s != null and s.get_length() > 1.0:
					_eps.append([DIR + "/" + n, s.get_length()])
	return _eps


static func on_air() -> bool:
	return not episodes().is_empty()


## What's on now: [path, seconds into it] (empty: no episodes).
static func now() -> Array:
	var eps := episodes()
	if eps.is_empty():
		return []
	var total := 0.0
	for e in eps:
		total += float(e[1])
	var t := fmod(Time.get_unix_time_from_system(), total)
	for e in eps:
		if t < float(e[1]):
			return [e[0], t]
		t -= float(e[1])
	return [eps[0][0], 0.0]


## Tune player p in: what's on now, from where it's got to.
static func tune(p: AudioStreamPlayer) -> void:
	var n := now()
	if n.is_empty():
		return
	if p.stream == null or p.stream.resource_path != String(n[0]):
		p.stream = load(n[0])
	p.play(float(n[1]))
