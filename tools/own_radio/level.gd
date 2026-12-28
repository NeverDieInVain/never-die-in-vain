extends Node
## How loud the maker's sounds come out against CP's own takes: each take as the game plays it, then the same take as a maker's WAV
## (loud, and 18 dB down) through import, gain and the radio's mic bus. Read off the Radio bus.

const Own := preload("res://scripts/custom_missions/own_radio.gd")
var dir := ""
var args := {}


func _ready() -> void:
	Radio.mic_bus(Own.MIC)
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 20.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Radio"), cap)
	var pl := AudioStreamPlayer.new()
	add_child(pl)
	var d := [0.0, 0.0]
	var ids := []
	for f in DirAccess.get_files_at("res://audio/radio"):
		if f.begins_with("st_cp_") and f.ends_with(".wav") and ids.size() < 6:
			ids.append(f.get_basename())
	for id in ids:
		var p := "res://audio/radio/%s.wav" % id
		if not ResourceLoader.exists(p):
			continue
		var s: AudioStreamWAV = load(p)
		var tmp := dir + "/files/lv.wav"
		var plain := Own._pcm(s, 12.0)
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		f.store_buffer(plain)
		f.close()
		var soft := plain.duplicate()
		for i in range(44, soft.size() - 1, 2):
			soft.encode_s16(i, soft.decode_s16(i) / 8)
		f = FileAccess.open(dir + "/files/lv2.wav", FileAccess.WRITE)
		f.store_buffer(soft)
		f.close()
		var out := [await _play(pl, cap, s, "Radio", 0.0)]
		for n in ["lv.wav", "lv2.wav"]:
			var r: Dictionary = Own.import_file(dir + "/files/" + n)
			if r.has("error"):
				print("OWNRADIO LEVEL %s %s" % [id, r["error"]])
				continue
			var a: AudioStreamWAV = Own.make(Marshalls.base64_to_raw(r["data"]))
			var g := clampf(Own.LEVEL - Own.level(a), Own.GAIN[0], Own.GAIN[1])
			out.append(await _play(pl, cap, a, Radio.mic_bus(Own.MIC), g))
			out.append(g)
		print("OWNRADIO LEVEL %s: the game's %.1f dB, a maker's %.1f dB (gain %.1f), 18 dB softer %.1f dB (gain %.1f)" % ([id] + out))
	get_tree().quit()


func _play(pl: AudioStreamPlayer, cap: AudioEffectCapture, s: AudioStream, bus: String, db: float) -> float:
	cap.clear_buffer()
	pl.stream = s
	pl.bus = bus
	pl.volume_db = db
	pl.play()
	await get_tree().create_timer(s.get_length() + 0.2).timeout
	var f := cap.get_buffer(cap.get_frames_available())
	var parts := []
	for i in range(0, f.size() - 2205, 2205):
		var e := 0.0
		for k in range(i, i + 2205, 3):
			e += f[k].x * f[k].x
		parts.append(e * 3.0 / 2205.0)
	var top: float = parts.max()
	var on := parts.filter(func(e): return e > top * 0.05)
	return linear_to_db(sqrt(on.reduce(func(a, b): return a + b, 0.0) / on.size()))
