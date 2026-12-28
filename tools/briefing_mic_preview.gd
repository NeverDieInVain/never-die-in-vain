extends SceneTree
## Renders briefing takes through the briefing room mic (scripts/briefing_mic.gd) to a WAV, for an
## A/B by ear or Gemini. Default: each take dry, then through the room ("--ab"); "--wet" / "--dry"
## render every take one way only (a run of lines as heard in the room / as recorded).
##   godot --headless --path . -s tools/briefing_mic_preview.gd -- <out.wav> [--wet|--dry] <res://take.wav> ...
## (headless: the dummy driver mixes in real time, so this takes as long as the audio.)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var takes: Array = Array(args.slice(1)).filter(func(a): return not String(a).begins_with("--"))
	var buses: Array = ["BriefDry", "BriefRoom"]
	if "--wet" in args:
		buses = ["BriefRoom"]
	elif "--dry" in args:
		buses = ["BriefDry"]
	await process_frame
	for b in ["BriefDry", "BriefRoom"]:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, b)
		AudioServer.set_bus_send(bi, "Master")
		if b == "BriefRoom":
			load("res://scripts/briefing_mic.gd").apply(bi)
	var rec := AudioEffectRecord.new()
	rec.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, rec)
	var p := AudioStreamPlayer.new()
	root.add_child(p)
	rec.set_recording_active(true)
	for path in takes:
		for bus in buses:
			p.bus = bus
			# (a WAV outside the imported tree, e.g. an archive folder with a .gdignore: read it directly)
			p.stream = load(path) if ResourceLoader.exists(path) else AudioStreamWAV.load_from_file(path)
			p.play()
			print("%s on %s (%.2f s)" % [path, bus, p.stream.get_length()])
			await p.finished
			p.stream = null
			await create_timer(0.7).timeout
	rec.set_recording_active(false)
	var wav: AudioStreamWAV = rec.get_recording()
	if wav == null:
		print("BRIEF MIC PREVIEW: nothing recorded")
	else:
		wav.save_to_wav(out)
		print("BRIEF MIC PREVIEW wrote %s (%.1f s)" % [out, wav.get_length()])
	quit()
