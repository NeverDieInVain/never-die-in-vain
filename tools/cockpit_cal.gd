extends SceneTree
## Calibration (tests): the same baked layer three ways, each on its own recorded bus: through an
## AudioStreamGenerator fed sample by sample (the live synth's path), through AudioStreamSynchronized (the baked
## bed's) and through a plain AudioStreamPlayer. Saves <out>/gen.wav, sync.wav, plain.wav.
##   godot --headless --audio-driver Dummy --path . -s tools/cockpit_cal.gd -- --out=<dir> [--layer=bed_brown]

var out := "user://cockpit_cal"
var layer := "bed_brown"
var gain := 1.0  # --gain=x: x times as loud, the generator clamping each sample to +-1, the others through Cockpit's clipper
var _pb: AudioStreamGeneratorPlayback
var _gp: AudioStreamPlayer
var _data := PackedFloat32Array()
var _pos := 0
var _recs := {}
var _t := 0.0


func _bus(n: String) -> void:
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, n)
	var r := AudioEffectRecord.new()
	r.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(i, r)
	_recs[n] = r


var _ready := false


## (CockpitAudio.clipper(): a -s script can't reach the game's autoloads, so its copy)
func _clipper() -> AudioEffect:
	var d := AudioEffectDistortion.new()
	d.mode = AudioEffectDistortion.MODE_CLIP
	d.drive = 0.0
	d.pre_gain = 0.0
	d.post_gain = 0.0
	d.keep_hf_hz = 20000.0
	return d


func _setup() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--layer="):
			layer = a.substr(8)
		if a.begins_with("--gain="):
			gain = float(a.substr(7))
	var st := load("res://audio/cockpit_baked/%s.wav" % layer) as AudioStreamWAV
	st = st.duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = roundi(st.get_length() * st.mix_rate)
	var raw := FileAccess.get_file_as_bytes("res://audio/cockpit_baked/%s.wav" % layer)
	var n := (raw.size() - 44) / 2
	_data.resize(n)
	for i in n:
		_data[i] = raw.decode_s16(44 + i * 2) / 32768.0
	for b in ["Gen", "Sync", "Plain"]:
		_bus(b)
		if b != "Gen":
			AudioServer.add_bus_effect(AudioServer.get_bus_index(b), _clipper(), 0)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.12
	var pg := AudioStreamPlayer.new()
	pg.stream = gen
	pg.bus = "Gen"
	root.add_child(pg)
	pg.play()
	_gp = pg
	var sy := AudioStreamSynchronized.new()
	sy.stream_count = 1
	sy.set_sync_stream(0, st)
	sy.set_sync_stream_volume(0, linear_to_db(gain))
	var ps := AudioStreamPlayer.new()
	ps.stream = sy
	ps.bus = "Sync"
	root.add_child(ps)
	ps.play()
	var pp := AudioStreamPlayer.new()
	pp.stream = st
	pp.bus = "Plain"
	pp.volume_db = linear_to_db(gain)
	root.add_child(pp)
	pp.play()
	for r in _recs.values():
		r.set_recording_active(true)


func _process(delta: float) -> bool:
	if not _ready:
		_ready = true
		_setup()
		return false
	if _pb == null:
		_pb = _gp.get_stream_playback()
		return false
	var k := _pb.get_frames_available()
	var buf := PackedVector2Array()
	buf.resize(k)
	for i in k:
		var v := clampf(_data[_pos] * gain, -1.0, 1.0)
		buf[i] = Vector2(v, v)
		_pos = (_pos + 1) % _data.size()
	_pb.push_buffer(buf)
	_t += delta
	if _t > 4.0:
		DirAccess.make_dir_recursive_absolute(out)
		for b in _recs:
			var w: AudioStreamWAV = _recs[b].get_recording()
			_recs[b].set_recording_active(false)
			w.save_to_wav("%s/%s.wav" % [out, b.to_lower()])
		print("COCKPIT_CAL saved ", out)
		return true
	return false
