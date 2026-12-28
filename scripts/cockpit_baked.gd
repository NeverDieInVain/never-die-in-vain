class_name CockpitBaked
extends Node
## The cockpit synth (CockpitAudio's per-sample GDScript generator) baked: the same maths run once offline
## (tools/bake_cockpit_audio.py -> audio/cockpit_baked/*.wav), played here by Godot's own mixer. Per frame this
## only sets a few dozen volumes and pitches; nothing runs per sample in GDScript. CockpitAudio works out the
## frame's state (throttle, airspeed, gusts, alarms, heart rate ...) once and hands it over (update).
##
## THE BED: one AudioStreamSynchronized of every noise the synth filtered from its one white-noise stream,
## baked from one white sequence and played in sync, so the layers sum as coherently as they did in the synth.
## The synth's per-sample filter sweeps (the roar's and the wind's low-pass, the whistle's band) become a
## crossfade between the two nearest baked cut-offs, set per frame:
##   white  scrape * 0.5 + slam * 1.2 (+ 0.05 dead air)      brown  roar * 0.8 + scrape + slam + bombing * 0.88
##   lp2_k  roar * 2.6 + bombing * 1.1 at the roar's cut-off  lp1_k / hp  the wind (0.6 / 0.25)
##   wh_k   the whistle, gusting                              bp     the breathing on foot, its envelope per frame
## ONE-SHOTS: the hull thumps from a pooled set of THUMP_VOICES players (the quietest one stolen when all ring:
## a thump's level and age give how loud it still is), each a baked variant nearest the synth's random pitch,
## re-pitched the rest of the way; the heartbeat's lub-dub on its own two players, retriggered from bpm; the
## squelch click / static burst; the HAF tones. LOOPS (paused, never seeked mid-run except an alarm's start):
## the laser alarms, the self-destruct klaxon, the charge whine and the roar's hum (both re-pitched per frame).
## Its own random numbers (_rng): the game's random sequence is never touched.

const DIR := "res://audio/cockpit_baked/"
const D := preload("res://scripts/cockpit_baked_data.gd")
## Thump voices: in the heaviest fights measured (LASERJAGD C at the nest, the wing firing, a Tank-class pile landing on the
## machine) the live synth had up to 22 thumps ringing at once (jolts from every hit, the 120 mm): 24 voices keep that
## density (a voice only costs while it plays: on the mixer, not in GDScript); past that the quietest is stolen.
const THUMP_VOICES := 24
const SILENT := 0.00001
## The alarms, the klaxon, the charge whine and the system tones: their own bus into Game.alerts_bus() (ALERTS VOLUME), not the
## Cockpit bus with the engines (EFFECTS VOLUME). As loud as they were there: the Engine bus's EQ, and its trim, the World bus's
## (with its dips under a blast) and the synth's, followed each frame (_alarm_level).
const ALARM_BUS := "CockpitAlarms"
var _alarm_bi := -1

var _rng := RandomNumberGenerator.new()
var _bed: AudioStreamPlayer
var _sync: AudioStreamSynchronized
## The bed's layers, by index in _sync.
const WHITE := 0
const BROWN := 1
const HP := 2
const BP := 3
const LP1 := 4
const LP2 := LP1 + 7  # (D.CUTOFFS.size())
const WH := LP2 + 7
var _vol: PackedFloat32Array  # (the bed's volumes last set, linear: a layer's only set again when it moves)
var _scale: PackedFloat32Array
var _hum: AudioStreamPlayer
var _whine: AudioStreamPlayer
var _alarms := {}  # name -> AudioStreamPlayer (looping)
var _klaxon: AudioStreamPlayer
var _tone: AudioStreamPlayer
var _squelch: AudioStreamPlayer
var _thumps: Array[AudioStreamPlayer] = []
var _thump_amp := PackedFloat32Array()  # per voice: its start level and decay, and when it started
var _thump_decay := PackedFloat32Array()
var _thump_t0 := PackedFloat64Array()
var _lub: AudioStreamPlayer
var _dub: AudioStreamPlayer
var _streams := {}  # name -> AudioStream
var _clock := 0.0
var _strike := 0.0
var _beep_t := 0.0
var _level := 0
var _breath_ph := 0.0
var _heart_ph := 0.0
var _whine_t := 0.0


func _init() -> void:
	_rng.randomize()


func _stream(n: String, loop := false) -> AudioStream:
	if _streams.has(n):
		return _streams[n]
	var st: AudioStreamWAV = null
	if ResourceLoader.exists(DIR + n + ".wav"):
		st = load(DIR + n + ".wav") as AudioStreamWAV
	if st != null and loop:
		st = st.duplicate() as AudioStreamWAV
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = roundi(st.get_length() * st.mix_rate) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
	_streams[n] = st
	return st


func _player(stream: AudioStream, bus_name: String) -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	pl.stream = stream
	pl.bus = bus_name
	pl.volume_db = -80.0
	add_child(pl)
	return pl


static func _alarm_bus() -> String:
	if AudioServer.get_bus_index(ALARM_BUS) < 0:
		var to := Game.alerts_bus()  # (made first: a bus only plays into one before it)
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, ALARM_BUS)
		AudioServer.set_bus_send(bi, to)
		AudioServer.add_bus_effect(bi, ExplosionAudio.engine_eq())
	return ALARM_BUS


func _alarm_level() -> void:
	if _alarm_bi < 0 or AudioServer.get_bus_name(_alarm_bi) != ALARM_BUS:
		_alarm_bi = AudioServer.get_bus_index(ALARM_BUS)
	var db := -80.0 if CockpitAudio.MUTE.has("synth") else CockpitAudio.SYNTH_DB
	for n in ["Engine", "World"]:
		var bi := AudioServer.get_bus_index(n)
		if bi >= 0:
			db += AudioServer.get_bus_volume_db(bi)
	if absf(AudioServer.get_bus_volume_db(_alarm_bi) - db) > 0.05:
		AudioServer.set_bus_volume_db(_alarm_bi, db)


func setup(bus_name: String) -> void:
	var alarm_bus := _alarm_bus()
	_alarm_level()
	var names := ["white", "brown", "hp", "bp"]  # (WHITE .. BP)
	for k in D.CUTOFFS.size():
		names.append("lp1_%d" % k)  # (from LP1)
	for k in D.CUTOFFS.size():
		names.append("lp2_%d" % k)  # (from LP2)
	for k in D.WHISTLE_FC.size():
		names.append("wh_%d" % k)  # (from WH)
	_sync = AudioStreamSynchronized.new()
	_sync.stream_count = names.size()
	_vol.resize(names.size())
	_scale.resize(names.size())
	for i in names.size():
		_sync.set_sync_stream(i, _stream("bed_" + names[i], true))
		_sync.set_sync_stream_volume(i, -80.0)
		_scale[i] = float(D.SCALE.get("bed_" + names[i], 1.0))
	_bed = _player(_sync, bus_name)
	_bed.volume_db = 0.0
	_bed.play()
	_hum = _player(_stream("sine_50", true), bus_name)
	_whine = _player(_stream("sine_1000", true), alarm_bus)
	for a in ["caution", "warning", "exposed", "blocked"]:
		_alarms[a] = _player(_stream("alarm_" + a, true), alarm_bus)
	_klaxon = _player(_stream("klaxon", true), alarm_bus)
	_tone = _player(null, alarm_bus)
	_squelch = _player(null, bus_name)
	for i in THUMP_VOICES:
		_thumps.append(_player(null, bus_name))
	_thump_amp.resize(THUMP_VOICES)
	_thump_decay.resize(THUMP_VOICES)
	_thump_t0.resize(THUMP_VOICES)
	_lub = _player(null, bus_name)
	_dub = _player(null, bus_name)
	# (every one-shot loaded now, not on its first hit)
	for k in D.THUMP_F.size():
		_stream("thump_%d" % k)
	for k in D.BOOM_LO_F.size():
		_stream("boom_lo_%d" % k)
		_stream("boom_hi_%d" % k)
	for c in D.GUN_CALS:
		_stream("gun_%d_0" % roundi(c * 10.0))
	_stream("heart_lub_0")
	_stream("heart_dub_0")
	for n in ["squelch_click", "squelch_burst", "tone_deny", "tone_on", "tone_auth", "tone_off"]:
		_stream(n)
	for a in _alarms.values():
		_prime(a)
	for pl in [_hum, _whine, _klaxon]:
		_prime(pl)


## A loop started once, paused and silent (Sfx.loop_prime's pattern): then only paused and resumed.
func _prime(pl: AudioStreamPlayer) -> void:
	if pl.stream != null:
		pl.play()
		pl.stream_paused = true


func _loop(pl: AudioStreamPlayer, on: bool, vol: float, pitch := 1.0) -> void:
	if pl.stream == null:
		return
	if on and vol > SILENT:
		_vol_db(pl, linear_to_db(vol))
		if absf(pl.pitch_scale - pitch) > 0.0005:
			pl.pitch_scale = pitch
		if pl.stream_paused:
			pl.stream_paused = false
	elif not pl.stream_paused:
		pl.stream_paused = true


## (a player's volume only set when it moves: each set reaches the AudioServer)
func _vol_db(pl: AudioStreamPlayer, db: float) -> void:
	if absf(pl.volume_db - db) > 0.05:
		pl.volume_db = db


func _setv(i: int, lin: float) -> void:
	var v := lin * _scale[i]
	var was := _vol[i]
	if v < SILENT:
		if was > 0.0:
			_vol[i] = 0.0
			_sync.set_sync_stream_volume(i, -80.0)
		return
	if absf(v - was) > was * 0.006:  # (~0.05 dB)
		_vol[i] = v
		_sync.set_sync_stream_volume(i, linear_to_db(v))


## A gain spread over a baked table (CUTOFFS / WHISTLE_FC: geometric steps) at x: the two nearest variants,
## weighted linearly by where x sits between them in log terms (they're coherent: the same noise filtered).
func _spread(base: int, table: Array, x: float, gain: float) -> void:
	var n := table.size()
	var lo := 0
	var f := 0.0
	if x <= float(table[0]):
		lo = 0
		f = 0.0
	elif x >= float(table[n - 1]):
		lo = n - 2
		f = 1.0
	else:
		while lo < n - 2 and x > float(table[lo + 1]):
			lo += 1
		f = log(x / float(table[lo])) / log(float(table[lo + 1]) / float(table[lo]))
	for k in n:
		var w := (1.0 - f) if k == lo else (f if k == lo + 1 else 0.0)
		_setv(base + k, gain * w)


## The frame's sound (ca: the CockpitAudio with the frame's state worked out: its _f_* fields).
func update(ca: CockpitAudio, delta: float) -> void:
	_clock += delta
	_alarm_level()
	if not _queued.is_empty():
		var t0 := Hitch.t()
		_flush()
		Hitch.lap("engine_audio.thumps", t0)
	# The slam: (white * 1.2 + brown) * strike, falling 0.6 a second (as the synth did per sample).
	_strike = maxf(_strike - delta * 0.6, 0.0)
	var wd: float = ca._f_wd
	var g: float = ca._gust
	var buffet: float = ca._f_buffet
	var whistle: bool = ca._f_whistle_amp > 0.0005
	var m := (1.0 + g * buffet * 0.6) if whistle else 1.0
	var scrape: float = ca._f_scrape
	var bomb: float = ca._f_bomb
	var roar: float = ca._f_roar_amp
	var dead := 0.05 if ca._f_dead_air and _strike <= 0.05 else 0.0
	_setv(WHITE, scrape * 0.5 + _strike * 1.2 + dead + (_noise_level() if not _noise.is_empty() else 0.0))
	_setv(BROWN, roar * 0.8 + scrape + _strike + bomb * 0.88)
	_spread(LP2, D.CUTOFFS, ca._f_cutoff, roar * 2.6 + bomb * 1.1)
	_spread(LP1, D.CUTOFFS, ca._f_cutoff, ca._f_wind_amp * 0.6 * m)
	_setv(HP, ca._f_wind_amp * 0.25 * m)
	_spread(WH, D.WHISTLE_FC, ca._f_roar_fc, ca._f_whistle_amp * (1.0 + g * buffet) * m if whistle else 0.0)
	var thr: float = ca._f_thr
	_loop(_hum, thr != 0.0, 0.1 * absf(thr), (38.0 + thr * 30.0) / 50.0)
	# On foot: the breathing (its envelope per frame) and the heartbeat's lub-dub, retriggered from bpm.
	if ca._f_foot:
		var bpm: float = ca._f_bpm
		_breath_ph += delta * ca._f_breath_rate
		var bph := fmod(_breath_ph, 1.0)
		var env := sin(bph * PI) ** 2 * (0.9 if bph < 0.45 else 0.6)
		_setv(BP, env * (0.35 + 0.35 * clampf((bpm - 90.0) / 90.0, 0.0, 1.0)))
		var prev := _heart_ph
		_heart_ph += delta * bpm / 60.0
		if floor(_heart_ph) != floor(prev):
			_one(_lub, "heart_lub_0", 0.55 * 0.9)
			_noise_add(0.55 * 0.1, 14.0)
		elif floor(_heart_ph - 0.18) != floor(prev - 0.18):
			_one(_dub, "heart_dub_0", 0.35 * 0.9)
			_noise_add(0.35 * 0.1, 16.0)
	else:
		_setv(BP, 0.0)
	# The laser alarm: caution / warning beeps, the warble crossfaded between exposed and blocked as it eases.
	var level: int = ca._f_level
	if level != _level and not (level >= 3 and _level >= 3):  # (3 <-> 4: the warble's own crossfade, below)
		if _level == 0:
			_beep_t = 0.0
		for a in _alarms.values():
			(a as AudioStreamPlayer).stream_paused = true
		if level == 1:
			_restart(_alarms["caution"], fmod(_beep_t, 0.7))
		elif level == 2:
			_restart(_alarms["warning"], fmod(_beep_t, 0.22))
		elif level >= 3:
			_restart(_alarms["exposed"], 0.0)
			_restart(_alarms["blocked"], 0.0)
	_level = level
	# (the Developer's LASERJAGD notes 2026-10-21 #3: "i press delete and ... start hearing the laser ceiling alarm non
	# stop": the game paused (the bug note, P, the Esc menu) and unpaused, and the player's NOTIFICATION_UNPAUSED
	# un-pauses every primed alarm loop; the alarms were only paused again on a level change, so at level 0 the last
	# one used played on and on. Hold every alarm the level doesn't want paused, every frame, as _loop does the rest.)
	for k in _alarms:
		var al := _alarms[k] as AudioStreamPlayer
		var want: bool = (level == 1 and k == "caution") or (level == 2 and k == "warning") or (level >= 3 and (k == "exposed" or k == "blocked"))
		if not want and not al.stream_paused:
			al.stream_paused = true
	if level != 0:
		_beep_t += delta
	var a_vol := 0.22
	if level == 1:
		_vol_db(_alarms["caution"], linear_to_db(a_vol * 0.6))
	elif level == 2:
		_vol_db(_alarms["warning"], linear_to_db(a_vol))
	elif level >= 3:
		var ex := clampf((ca._warble_k - CockpitAudio.WARBLE_BLOCKED) / (1.0 - CockpitAudio.WARBLE_BLOCKED), 0.0, 1.0)
		_vol_db(_alarms["exposed"], linear_to_db(maxf(a_vol * ex, SILENT)))
		_vol_db(_alarms["blocked"], linear_to_db(maxf(a_vol * (1.0 - ex), SILENT)))
	_loop(_klaxon, ca.sd_alarm, 0.16)
	# The Laser's charge: a whine climbing to the shot, or (story missions) a wavering tone that never says how close.
	var charge: float = ca._f_charge
	if charge > 0.0:
		_whine_t += delta
		var t := _whine_t
		if ca._f_hide:
			_loop(_whine, true, 0.13 * minf(charge * 12.0, 1.0), (1150.0 + 260.0 * sin(t * 9.0) + 140.0 * sin(t * 2.3)) / 1000.0)
		else:
			_loop(_whine, true, 0.18 * charge, (300.0 + 2200.0 * charge * charge) / 1000.0)
	else:
		_loop(_whine, false, 0.0)


func _restart(pl: AudioStreamPlayer, at: float) -> void:
	if pl.stream == null:
		return
	pl.stream_paused = false
	pl.play(at)


func _one(pl: AudioStreamPlayer, n: String, amp: float, pitch := 1.0) -> void:
	var st: AudioStream = _stream(n)
	if st == null:
		return
	pl.stream = st
	pl.volume_db = linear_to_db(amp * float(D.SCALE.get(n, 1.0)))
	pl.pitch_scale = pitch
	pl.play()


## The baked variant of a kind (prefix_k) nearest hz in its table, and the pitch that takes it the rest of the way.
func _nearest(table: Array, hz: float) -> int:
	var k := 0
	for i in table.size():
		if absf(float(table[i]) - hz) < absf(float(table[k]) - hz):
			k = i
	return k


## A thump through the hull (the baked one-shot n, at the synth's start level amp, decaying at decay /s), re-pitched
## by pitch, on a free voice or on the quietest one by now.
func _thump(n: String, amp: float, decay: float, pitch: float) -> void:
	if amp < 0.003:
		return
	var v := 0
	var quietest := INF
	for i in THUMP_VOICES:
		if not _thumps[i].playing:
			v = i
			break
		var left := _thump_amp[i] * exp(-_thump_decay[i] * (_clock - _thump_t0[i]))
		if left < quietest:
			quietest = left
			v = i
	_thump_amp[v] = amp
	_thump_decay[v] = decay * pitch
	_thump_t0[v] = _clock
	_one(_thumps[v], n, amp, pitch)


## Thumps arriving in the same frame (a pile of hits jolting the machine at once: ten or more) ring as one voice per kind
## at their summed level and level-weighted pitch: the live synth started them on the same sample with the same noise
## under every one, so they added up coherently (and clipped), not as separate voices would. Flushed by update.
## A thump's noise (white * nz * its level) was the same white sample under every thump ringing (and the scrape and the
## slam): the baked synth turns the bed's white layer up by their summed envelopes instead, per frame (_noise_level).
var _queued := {}  # one-shot name prefix -> [summed amp, sum of amp * Hz, decay /s, its baked Hz table, noise share]
var _noise := PackedFloat64Array()  # the thumps' noise envelopes ringing: [level, decay /s, start] after one another


func _queue(prefix: String, table: Array, hz: float, amp: float, decay: float, nz: float) -> void:
	if amp <= 0.0:
		return
	var q: Array = _queued.get(prefix, [])
	if q.is_empty():
		_queued[prefix] = [amp, amp * hz, decay, table, nz]
	else:
		q[0] += amp
		q[1] += amp * hz


func _flush() -> void:
	for prefix in _queued:
		var q: Array = _queued[prefix]
		var amp: float = q[0]
		var hz: float = q[1] / amp
		var table: Array = q[3]
		var nz: float = q[4]
		var k := _nearest(table, hz)
		_thump("%s_%d" % [prefix, k], amp * (1.0 - nz), q[2], hz / float(table[k]))
		_noise_add(amp * nz, q[2])
	_queued.clear()


func _noise_add(level: float, decay: float) -> void:
	if level >= 0.003:
		_noise.append_array([level, decay, _clock])


## The thumps' noise now (the white layer's share), the spent ones dropped.
func _noise_level() -> float:
	var sum := 0.0
	var i := 0
	while i < _noise.size():
		var v := _noise[i] * exp(-_noise[i + 1] * (_clock - _noise[i + 2]))
		if v < 0.003:
			_noise.remove_at(i + 2)
			_noise.remove_at(i + 1)
			_noise.remove_at(i)
			continue
		sum += v
		i += 3
	return sum


func thump(strength: float) -> void:
	_queue("thump", D.THUMP_F, 45.0 + _rng.randf() * 20.0, clampf(strength, 0.0, 1.0) * 0.9, 9.0, 0.6)


func boom(strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_queue("boom_lo", D.BOOM_LO_F, 30.0 + _rng.randf() * 8.0, s * 0.85, 1.6, 0.15)
	_queue("boom_hi", D.BOOM_HI_F, 55.0 + _rng.randf() * 15.0, s * 0.6, 7.0, 0.7)


## A big gun's shot (cal >= 1.5: the 57 mm, the 120 mm): the baked calibre nearest, re-pitched to 48 / cal + 22 Hz.
func gun(cal: float) -> void:
	var bc: float = D.GUN_CALS[_nearest(D.GUN_CALS, cal)]
	_queue("gun_%d" % roundi(bc * 10.0), [48.0 / bc + 22.0], 48.0 / cal + 22.0, 0.32 * minf(cal, 2.0), 16.0 / cal, 0.35)


func squelch(amp: float, burst: bool) -> void:
	_one(_squelch, "squelch_burst" if burst else "squelch_click", amp)


func strike() -> void:
	_strike = 1.0


func tone(kind: String, amp: float) -> void:
	if _stream("tone_" + kind) != null:
		_one(_tone, "tone_" + kind, amp * 0.22)


## (--cockpitlog) The thump voices ringing.
func voices() -> int:
	var k := 0
	for pl in _thumps:
		if pl.playing:
			k += 1
	return k
