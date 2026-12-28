class_name TownVoices
extends Node
## THE TOWN'S VOICES (REFUGEE (NEW), the Developer 2026-11-02: "lots of panicked civilian background chatter, military
## police types barking refugee orders etc, chaos"). One shared ambience for any evacuation whose config has "voices"
## (a data file: data/town_voices.json, {"mp": [{id, file, ...}], "cv": [...]}; the lines' words are subtitles nowhere:
## it's the town's noise, not the radio). Evac owns it. Local to each machine (pure sound, nothing to sync).
##   - THE MEGAPHONE: an MP's loudspeaker on the quay (the evacuation point), carrying far (you hear it from the
##     perimeter), a line every MP_GAP s (MP_GAP_LULL in a lull: the loading's at its most frantic), never the same
##     line again until every one has been heard.
##   - THE CROWD: CV_N voices that hop from crowd to crowd (Evac's clumps with people in them), each saying a line
##     where it is now, every CV_GAP s, heard close (flying over the streets, standing by the quay).
## Stops when the evacuation closes. Missing files are skipped (the lines are recorded apart).
const MP_GAP := Vector2(8.0, 14.0)
const MP_GAP_LULL := Vector2(3.5, 6.5)
const CV_N := 3
const CV_GAP := Vector2(3.0, 7.0)

var ev  # Evac
var _mp: Array = []  # AudioStream
var _cv: Array = []
var _mp_order: Array = []
var _cv_order: Array = []
var _horn: AudioStreamPlayer3D
var _crowd: Array = []  # AudioStreamPlayer3D
var _mp_t := 4.0
var _cv_t: Array = []
var _rng := RandomNumberGenerator.new()


func setup(p_ev, path: String) -> void:
	ev = p_ev
	_rng.randomize()
	if not FileAccess.file_exists(path):
		return
	var d = Mods.read_json(path)
	if not d is Dictionary:
		return
	for e in d.get("mp", []):
		if ResourceLoader.exists(String(e.get("file", ""))):
			_mp.append(load(String(e["file"])))
	for e in d.get("cv", []):
		if ResourceLoader.exists(String(e.get("file", ""))):
			_cv.append(load(String(e["file"])))
	var bus := Game.voice_bus()  # (the megaphone and the crowd are all voices; VOICE ACTING: muted with the setting)
	_horn = AudioStreamPlayer3D.new()
	_horn.bus = bus
	_horn.unit_size = 260.0  # (a horn speaker outdoors: loud and far)
	_horn.max_distance = 1600.0
	_horn.volume_db = 2.0
	_horn.position = (ev.muster as Vector3) + Vector3(0, 9, 0)
	add_child(_horn)
	for i in CV_N:
		var p := AudioStreamPlayer3D.new()
		p.bus = bus
		p.unit_size = 40.0
		p.max_distance = 450.0
		p.volume_db = -2.0
		add_child(p)
		_crowd.append(p)
		_cv_t.append(_rng.randf_range(1.0, 5.0))
	if ev._log:
		LogBatch.out("TOWN VOICES setup: %d megaphone lines, %d crowd lines (%s)" % [_mp.size(), _cv.size(), path])


func _process(dt: float) -> void:
	if ev == null or ev.closed or ev.clock < 0.0:
		return
	var lull: bool = ev.pressure != null and ev.pressure.in_lull()
	_mp_t -= dt
	if _mp_t <= 0.0 and not _mp.is_empty() and not _horn.playing:
		_horn.stream = _mp[_next(_mp_order, _mp.size())]
		_horn.play()
		var gap := MP_GAP_LULL if lull else MP_GAP
		_mp_t = _rng.randf_range(gap.x, gap.y)
	if _cv.is_empty():
		return
	for i in _crowd.size():
		_cv_t[i] -= dt
		var p: AudioStreamPlayer3D = _crowd[i]
		if _cv_t[i] > 0.0 or p.playing:
			continue
		var at := _crowd_spot()
		if at == Vector3.INF:
			_cv_t[i] = 2.0
			continue
		p.position = at + Vector3(0, 1.6, 0)
		p.stream = _cv[_next(_cv_order, _cv.size())]
		p.pitch_scale = _rng.randf_range(0.96, 1.04)
		p.play()
		_cv_t[i] = _rng.randf_range(CV_GAP.x, CV_GAP.y) * (0.6 if lull else 1.0)


## A crowd with people in it (a random one), or INF.
func _crowd_spot() -> Vector3:
	var live: Array = (ev.clumps as Array).filter(func(c): return int(c["people"]) > 0)
	if live.is_empty():
		return Vector3.INF
	return live[_rng.randi() % live.size()]["pos"]


## The next index of a shuffled round (no line again till every one has played).
func _next(order: Array, n: int) -> int:
	if order.is_empty():
		for i in n:
			order.append(i)
		for i in range(n - 1, 0, -1):
			var j := _rng.randi() % (i + 1)
			var t = order[i]
			order[i] = order[j]
			order[j] = t
	return int(order.pop_back())
