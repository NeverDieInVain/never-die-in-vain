extends SceneTree
## Renders radio takes through a speaker's mic coloration (Radio.mic_bus) to a WAV, for an A/B by
## ear or Gemini: each take plain (the Radio bus), then through the mic bus.
##   godot --headless --path . -s tools/radio_mic_preview.gd -- <out.wav> <amount> <res://take.wav> ...
## (headless: the dummy driver mixes in real time, so this takes as long as the audio.)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var amount := float(args[1])
	var takes: Array = Array(args.slice(2)).filter(func(a): return not String(a).begins_with("--"))
	await process_frame  # (the autoloads first: radio.gd needs Game)
	var mic: String = load("res://scripts/radio.gd").mic_bus(amount)
	var bi := AudioServer.get_bus_index(mic)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):  # (debugging the chain: just that effect on)
			for k in AudioServer.get_bus_effect_count(bi):
				AudioServer.set_bus_effect_enabled(bi, k, k == int(a.substr(7)))
		if a.begins_with("--skip="):
			AudioServer.set_bus_effect_enabled(bi, int(a.substr(7)), false)
	var rec := AudioEffectRecord.new()
	rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, rec)
	var p := AudioStreamPlayer.new()
	root.add_child(p)
	rec.set_recording_active(true)
	for path in takes:
		for bus in ["Radio", mic]:
			p.bus = bus
			p.stream = load(path)
			p.play()
			print("%s on %s (%.2f s)" % [path, bus, p.stream.get_length()])
			await p.finished  # (the mix's own clock: a headless dummy driver runs behind the game's)
			p.stream = null
			await create_timer(0.6).timeout
	rec.set_recording_active(false)
	var wav: AudioStreamWAV = rec.get_recording()
	if wav == null:
		print("MIC PREVIEW: nothing recorded")
	else:
		wav.save_to_wav(out)
		print("MIC PREVIEW wrote %s (%.1f s)" % [out, wav.get_length()])
	quit()
