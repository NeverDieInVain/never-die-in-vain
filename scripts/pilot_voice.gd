class_name PilotVoice
extends RefCounted
## The generated pilots' voice banks (tools/voice/pilotgen.mjs): one file per pool voice,
## audio/pilots/<key>.wav (8 kHz 8-bit PCM, imported as QOA: 2.5x smaller, 2026-12-11) with every clip of that voice
## end to end, and <key>.json (clip -> [first sample, samples]). A bank is loaded only when a pilot
## with that voice is on the sortie (PilotGen.begin_sortie), never all of them.
## Clips: line_<id> (barks and name-free bodies), to_<zero1|taka2|cp|all>_<calm|urgent|scream>,
## from_<zero3>_<intensity>, name_<CALLSIGN> (spaces as _). "_glue": sq_1..3, bed_1..3.
##
## A line is assembled into ONE AudioStreamWAV (8-bit, the bank's rate) by byte slices plus a short
## equal-power crossfade at each join (a few hundred samples): well under a millisecond. The slices are decoded from
## the bank's QOA by the native VoiceBank (native/swarm/src/voice_bank.cpp), or _qoa8 here without the dll (slow).

const DIR := "res://audio/pilots/"

static var _banks := {}  # key -> {"data": PackedByteArray (signed 8-bit), "clips": {}, "rate": int, "bits": int (0: QOA)} or {} (missing)
static var _cache := {}  # "key|clip" -> AudioStreamWAV (single clips)
static var _native: RefCounted = null  # (VoiceBank)


static func preload_bank(key: String) -> void:
	_bank(key)


static func _bank(key: String) -> Dictionary:
	if _banks.has(key):
		return _banks[key]
	var b := {}
	var path := DIR + key + ".wav"
	if ResourceLoader.exists(path) and FileAccess.file_exists(DIR + key + ".json"):
		var t0 := Hitch.t()
		var s := load(path) as AudioStreamWAV
		if Hitch.mission_t > 0.0:
			Hitch.note("RADIO COLD %s %.1f ms (a voice bank loaded mid-mission)" % [path, (Hitch.t() - t0) / 1000.0])
		var idx = JSON.parse_string(FileAccess.get_file_as_string(DIR + key + ".json"))
		if s != null and idx is Dictionary:
			var bits := {AudioStreamWAV.FORMAT_8_BITS: 8, AudioStreamWAV.FORMAT_16_BITS: 16, AudioStreamWAV.FORMAT_QOA: 0}.get(s.format, -1) as int
			if bits < 0 or s.stereo:
				push_warning("pilot voice bank %s is not mono PCM or QOA; skipped" % path)
			else:
				b = {"data": s.data, "clips": idx.get("clips", {}), "rate": s.mix_rate, "bits": bits}
	_banks[key] = b
	return b


static func has(key: String, clip: String) -> bool:
	return (_bank(key).get("clips", {}) as Dictionary).has(clip)


## Clips of this voice whose names start with `prefix` (e.g. "line_kill.").
static func clips_with(key: String, prefix: String) -> Array:
	var out := []
	for c in _bank(key).get("clips", {}):
		if String(c).begins_with(prefix):
			out.append(c)
	return out


## The raw samples of a clip as 8-bit signed bytes (QOA decoded; 16-bit banks are cut down to 8).
static func _bytes(key: String, clip: String) -> PackedByteArray:
	var b := _bank(key)
	var c: Array = b.get("clips", {}).get(clip, [])
	if c.is_empty():
		return PackedByteArray()
	var a := int(c[0])
	var n := int(c[1])
	if int(b["bits"]) == 0:
		if _native == null and ClassDB.class_exists("VoiceBank"):
			_native = ClassDB.instantiate("VoiceBank")
		return _native.call("decode8", b["data"], a, n) if _native != null else _qoa8(b["data"], a, n)
	if int(b["bits"]) == 8:
		return (b["data"] as PackedByteArray).slice(a, a + n)
	var out := PackedByteArray()
	out.resize(n)
	var d: PackedByteArray = b["data"]
	for i in n:
		out.encode_s8(i, d.decode_s16((a + i) * 2) >> 8)
	return out


## VoiceBank.decode8 in GDScript (native/swarm/src/voice_bank.cpp), for a run without the native dll: tens of ms a clip.
static func _qoa8(d: PackedByteArray, first: int, count: int) -> PackedByteArray:
	var out := PackedByteArray()
	if first < 0 or count <= 0 or d.size() < 16 or _be(d, 0, 4) != 0x716f6166:
		return out
	var end := mini(first + count, _be(d, 4, 4))
	if end <= first:
		return out
	out.resize(end - first)
	out.fill(0)
	const SF := [1, 7, 21, 45, 84, 138, 211, 304, 421, 562, 731, 928, 1157, 1419, 1715, 2048]
	const DQ := [0.75, -0.75, 2.5, -2.5, 4.5, -4.5, 7.0, -7.0]
	var f := first / 5120
	while f * 5120 < end:
		var at := 8 + f * 2072
		if at + 24 > d.size() or d[at] != 1:
			break
		var samples := _be(d, at + 4, 2)
		var hist := [0, 0, 0, 0]
		var wt := [0, 0, 0, 0]
		for i in 4:
			hist[i] = _be(d, at + 8 + i * 2, 2)
			hist[i] -= 65536 if hist[i] > 32767 else 0
			wt[i] = _be(d, at + 16 + i * 2, 2)
			wt[i] -= 65536 if wt[i] > 32767 else 0
		at += 24
		var base := f * 5120
		var s0 := 0
		while s0 < samples and base + s0 < end:
			if at + 8 > d.size():
				return out
			var sf: int = SF[d[at] >> 4]
			for j in mini(20, samples - s0):
				var bit := 4 + j * 3
				var two := (d[at + (bit >> 3)] << 8) | (d[at + (bit >> 3) + 1] if (bit >> 3) < 7 else 0)
				var r := roundi(sf * float(DQ[(two >> (13 - (bit & 7))) & 7]))
				var v := clampi(((wt[0] * hist[0] + wt[1] * hist[1] + wt[2] * hist[2] + wt[3] * hist[3]) >> 13) + r, -32768, 32767)
				var dl := r >> 4
				for i in 4:
					wt[i] += -dl if hist[i] < 0 else dl
				hist = [hist[1], hist[2], hist[3], v]
				var n := base + s0 + j
				if n >= first and n < end:
					out.encode_s8(n - first, clampi((v + 128) >> 8, -128, 127))
			s0 += 20
			at += 8
		f += 1
	return out


## n bytes of d at `at`, big-endian.
static func _be(d: PackedByteArray, at: int, n: int) -> int:
	var v := 0
	for i in n:
		v = (v << 8) | d[at + i]
	return v


## One clip as its own stream (cached).
static func clip(key: String, clip_id: String) -> AudioStreamWAV:
	var ck := key + "|" + clip_id
	if _cache.has(ck):
		return _cache[ck]
	var s := _stream(_bytes(key, clip_id), int(_bank(key).get("rate", 8000))) if has(key, clip_id) else null
	_cache[ck] = s
	return s


static func _stream(data: PackedByteArray, rate: int, later := false) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = rate
	s.stereo = false
	if later:
		fill(s, data)
	else:
		s.data = data
	return s


## A STREAM FILLED OFF THE MAIN THREAD. AudioStreamWAV.data = ... takes the audio driver's lock, and a mixer that can't
## keep up (a 192 kHz device: four times the work) lets go of it for an instant only between one mix and the next, so
## the game stood still for as long as the sound stuttered (a player 2026-12-26, NDIV-7K: 0.8-3.8 s, each on a line
## put together there and then). A worker waits for the lock instead; Radio holds the line till it's ready().
## A task keeps its stream and this script till it's waited for, and one left over crashed every exit: each is waited for on
## the main thread, which holds the stream till then (never the worker's to free): as its line goes out, by sweep() if it
## never does, by finish() as a Radio goes and as the game closes.
static var _filling := {}  # a stream's instance id -> [worker task, the stream, its seconds] (the main thread's own)
static var _hooked := false
static var _closing := false


static func fill(s: AudioStreamWAV, data: PackedByteArray) -> void:
	if not _hooked:
		_hooked = true
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(_close)
	if _closing:
		s.data = data
		return
	sweep()
	var secs_in := float(data.size()) / (2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 1) / s.mix_rate
	_filling[s.get_instance_id()] = [WorkerThreadPool.add_task(_put.bind(s, data), false, "radio line's sound"), s, secs_in]


static func _put(s: AudioStreamWAV, data: PackedByteArray) -> void:
	s.data = data


## The ones that are done, let go of (Radio.update: a line dropped or cut never asks for its own).
static func sweep() -> void:
	for k in _filling.keys():
		ready(_filling[k][1])


## All of them waited for: none left in the worker pool.
static func finish() -> void:
	for k in _filling.keys():
		WorkerThreadPool.wait_for_task_completion(int(_filling[k][0]))
	_filling.clear()


static func _close() -> void:
	_closing = true
	finish()


## Has the stream its sound (any not from fill() has)?
static func ready(s: AudioStream) -> bool:
	if s == null or not _filling.has(s.get_instance_id()):
		return true
	var task := int(_filling[s.get_instance_id()][0])
	if not WorkerThreadPool.is_task_completed(task):
		return false
	WorkerThreadPool.wait_for_task_completion(task)
	_filling.erase(s.get_instance_id())
	return true


## The stream's length in seconds, its sound in it yet or not.
static func secs(s: AudioStream) -> float:
	return s.get_length() if ready(s) else float(_filling[s.get_instance_id()][2])


## Join parts [[voice key, clip, overlap seconds], ...] into one stream (missing parts are skipped).
## overlap: how far the part runs under the end of what's before it (an equal-power crossfade).
## later: for Radio.say, which waits for the sound (fill); played by anything else, it has to be in at once.
static func join(parts: Array, later := false) -> AudioStreamWAV:
	var out := PackedByteArray()
	var rate := 8000
	for p in parts:
		var d := _bytes(String(p[0]), String(p[1]))
		if d.is_empty():
			continue
		rate = int(_bank(String(p[0])).get("rate", rate))
		if out.is_empty():
			out = d
			continue
		var n := mini(maxi(int(float(p[2]) * rate), 8), mini(out.size(), d.size()) / 2)
		var base := out.size() - n
		for i in n:
			var w := (float(i) + 0.5) / n * PI * 0.5
			var v := float(out.decode_s8(base + i)) * cos(w) + float(d.decode_s8(i)) * sin(w)
			out.encode_s8(base + i, clampi(int(v), -128, 127))
		out.append_array(d.slice(n))
	return _stream(out, rate, later) if not out.is_empty() else null
