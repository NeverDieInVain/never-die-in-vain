extends RefCounted
const Speech = preload("res://scripts/pilot_comms/speech.gd")
const Comms = preload("res://scripts/pilot_comms/comms.gd")
const SPEAKERS = ["S1","S7"]
const NAMES = ["1LT. TACHIBANA","FUJIMURA"]
const IDS = ["st_s1_easy","st_s7_paddies","st_s1_c_south","st_s7_keepcoming","st_s1_go"]
var lines := {}
var streams: Array[AudioStream] = []
var speech = Speech.new()

func _init():
	lines = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines.json"))["lines"]
	for id in IDS:
		streams.append(load("res://audio/radio/"+id+".wav"))

func drive(feeds: Array, t: float, line: int, player: AudioStreamPlayer, override_mood := -1, override_mouth := -1):
	var motion: Vector4 = speech.playing(player)
	for i in feeds.size():
		var active: bool = line>=0 and lines[IDS[line]].speaker==SPEAKERS[i]
		var mood: int = Comms.emotion(lines[IDS[line]]) if active else 0
		var phase := fmod(t+1.35+i*.91,3.84+i*.47)
		if phase<.24: feeds[i].blink_at = t-phase
		feeds[i].animate(t,override_mood if override_mood>=0 else mood,override_mouth,motion if active else Vector4.ZERO)
