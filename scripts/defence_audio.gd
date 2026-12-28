extends Node
## The defences' sound (scripts/defences.gd): emplacement gunfire, mortar thumps, rocket
## salvos, the trench's rifle crackle, soldiers' shouts and a distant-battle bed. Positional like
## scripts/gun_audio.gd: every source is heard from where it is relative to the pilot (and where
## they're looking): level falls off with distance, the air takes the highs off far ones (a
## low-pass per bus), it's panned, and it arrives late (343 m/s). Small round-robin voice pools
## on a few buses chosen by bearing (left / ahead / right / behind), so nearby sounds from one
## side share a pan; nothing is allocated per sound. Far and crowded sounds are dropped first
## (a per-source gap and a global budget per 100 ms).
## Loops: two rifle-crackle voices follow the two nearest sections in a firefight, and the
## distant-battle bed swells with how much is firing anywhere on the line.
## (No class_name: preloaded.)

const SOUND := 343.0
const BUSES := 4
const PER_BUS := 7
const BUDGET := 6  # one-shots started per 100 ms at most
const FAR_HALF := 650.0  # metres over which the low-pass cut-off halves
## Heard from inside a TSF's armoured cockpit: the crack is gone, only the thump comes through
## the hull. (Out of the machine, on foot, they're heard as they are.)
const HULL_CUTOFF := 2600.0
const HULL_DB := -5.0
const PENDING := 128  # (48 until 2026-11-27: THE SAKAIGAWA LINE's ~190 guns heard from 2 km had it full, 178 of 681 sounds dropped in 140 s)
## THE LINE'S GUNS RING OUT (the Developer's playtest 2026-11-27 #2 on THE SAKAIGAWA LINE, ~190 guns: "tank sounds get clipped
## off when firing, sound channel issue?"): the one-shots were BUSES x PER_BUS round-robin voices, a bus by bearing, so with the
## line ahead one bus's 7 voices took nearly everything (the next burst took the oldest voice whatever it was: a heavy gun's 3 s
## report cut by a far mortar), and each sound re-set that bus's pan and low-pass under the ones still ringing. Now VOICES voices,
## each on a bus of its own (set once, for its sound); a sound takes an idle one, else the one worth least now (its level less
## what its tail has already played out), and only when it is louder than that is worth (a sound in its first PROTECT s gives way
## only to one 5 dB louder, else the new one goes unheard); the voice taken fades over FADE s, never a hard cut. (--defvoices=old: the round-robin buses, for A/Bs; --deflog: the counts every 10 s.)
const VOICES := 16
const FADE := 0.04
const PROTECT := 0.6  # s: a sound's body; inside it a voice is worth PROTECT_DB over its level (only a much louder, nearer one takes it)
const PROTECT_DB := 3.0
const WORTH_DROP := 40.0  # dB a second its worth falls after that (the tail)
const STEAL_MARGIN := 2.0  # dB a sound must be over the least voice's worth to take it
## Per sound: [db at the source, falloff m (first ~6 dB), audible out to m].
const SOUNDS := {
	"def_hmg": [2.0, 120.0, 2600.0],
	"def_ac": [5.0, 160.0, 3800.0],
	"def_heavy": [8.0, 220.0, 9000.0],
	"def_mortar": [3.0, 90.0, 2200.0],
	"def_rockets": [9.0, 220.0, 6000.0],
	"def_shout": [-3.0, 25.0, 380.0],
	"def_scream": [4.0, 45.0, 650.0],  # a man dying in the trench (defences.gd _lose): the shared intense_male_death takes
}
## Sounds whose takes are another pool's files: name -> [path pattern, count].
const TAKES := {"def_scream": ["res://audio/sfx/intense_male_death_%d.wav", 10]}

var _players: Array[AudioStreamPlayer] = []
var _bus := PackedInt32Array()
var _next := PackedInt32Array()
var _bank := {}
var _budget_t := 0.0
var _budget := 0
# Sounds still travelling (arrival time, sound, level, position), a fixed ring.
var _p_t := PackedFloat64Array()
var _p_snd: Array[String] = []
var _p_db := PackedFloat32Array()
var _p_at := PackedVector3Array()
var _p_n := 0
var _clock := 0.0
var _loops: Array[AudioStreamPlayer] = []
var _loop_bus := PackedInt32Array()
var _bed: AudioStreamPlayer
var _bed_db := -60.0
var intensity := 0.0  # rounds and bursts per second along the line (defences.gd counts)
var muted := OS.get_cmdline_user_args().has("--nodefaudio")  # tests: A/B the defences' sound
var log_on := OS.get_cmdline_user_args().has("--deflog")
var stats := {"played": 0, "dropped": 0, "far": 0, "unheard": 0, "taken": 0, "cut": 0, "heavy_cut": 0, "busy_max": 0}
var old_voices := OS.get_cmdline_user_args().has("--defvoices=old")
var _v_db := PackedFloat32Array()  # per voice: the level it started at, when, how long its take lasts, what it is
var _v_t0 := PackedFloat64Array()
var _v_len := PackedFloat32Array()
var _v_snd: Array[String] = []
var _v_fade := PackedFloat32Array()  # > 0: fading out, its queued sound (_v_next) starts at 0
var _v_next: Array = []  # [stream, level, pitch, cut-off, pan, sound]
var _log_t := 0.0


func _ready() -> void:
	ExplosionAudio.ensure_buses()
	var shots := BUSES if old_voices else VOICES  # (the one-shots' buses: by bearing, or one per voice)
	for b in shots + 2:
		var name := (("Def%d" if old_voices else "DefV%d") % b) if b < shots else ("DefLoop%d" % (b - shots))
		var bi := AudioServer.get_bus_index(name)
		if bi == -1:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, name)
			AudioServer.set_bus_send(bi, Game.sfx_bus())  # (like GunAudio: not World, whose trim and ducks would bury them)
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(bi, lp)
			AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
		if b < shots:
			_bus.append(bi)
			_next.append(0)
			for k in (PER_BUS if old_voices else 1):
				var p := AudioStreamPlayer.new()
				p.bus = name
				add_child(p)
				_players.append(p)
				_v_db.append(-99.0)
				_v_t0.append(-99.0)
				_v_len.append(0.0)
				_v_snd.append("")
				_v_fade.append(0.0)
				_v_next.append(null)
		else:
			_loop_bus.append(bi)
			var lp := AudioStreamPlayer.new()
			lp.bus = name
			var st := load("res://audio/sfx/def_rifles_loop.ogg") as AudioStreamOggVorbis
			if st:
				st = st.duplicate()
				st.loop = true
				lp.stream = st
			lp.volume_db = -80.0
			add_child(lp)
			Sfx.loop_prime(lp, 3.5)  # (paused at its random point: Sfx.loop_on)
			_loops.append(lp)
	_bed = AudioStreamPlayer.new()
	var bs := load("res://audio/sfx/def_battle_loop.ogg") as AudioStreamOggVorbis
	if bs:
		bs = bs.duplicate()
		bs.loop = true
		_bed.stream = bs
	_bed.bus = Game.sfx_bus()
	_bed.volume_db = -80.0
	add_child(_bed)
	Sfx.loop_prime(_bed, 15.0)  # (started at its random point now, paused: Sfx.loop_on)
	for s in SOUNDS:
		_takes(s)
	_p_t.resize(PENDING)
	_p_db.resize(PENDING)
	_p_at.resize(PENDING)
	_p_snd.resize(PENDING)


## A sound made at `at` now: it reaches the pilot when sound would.
func play(sound: String, at: Vector3, db_add := 0.0) -> void:
	var me = Game.player
	if me == null or muted:
		return
	var info: Array = SOUNDS[sound]
	var d := at.distance_to(me.pos)
	if d > float(info[2]):
		stats["far"] += 1
		return
	if _p_n >= PENDING:
		stats["dropped"] += 1
		return
	_p_t[_p_n] = _clock + d / SOUND
	_p_snd[_p_n] = sound
	_p_db[_p_n] = db_add
	_p_at[_p_n] = at
	_p_n += 1


func _process(dt: float) -> void:
	_clock += dt
	_budget_t -= dt
	if _budget_t <= 0.0:
		_budget_t = 0.1
		_budget = BUDGET
	var i := 0
	while i < _p_n:
		if _p_t[i] <= _clock:
			_voice(_p_snd[i], _p_at[i], _p_db[i])
			_p_n -= 1
			_p_t[i] = _p_t[_p_n]
			_p_snd[i] = _p_snd[_p_n]
			_p_db[i] = _p_db[_p_n]
			_p_at[i] = _p_at[_p_n]
			continue
		i += 1
	if not old_voices:
		for v in _players.size():
			if _v_fade[v] > 0.0:
				_v_fade[v] -= dt
				_players[v].volume_db -= dt / FADE * 50.0
				if _v_fade[v] <= 0.0:
					_start(v, _v_next[v])
					_v_next[v] = null
	if log_on:
		var busy := 0
		for v in _players.size():
			busy += 1 if _players[v].playing and _clock - _v_t0[v] < _v_len[v] else 0
		stats["busy_max"] = maxi(int(stats["busy_max"]), busy)
		_log_t += dt
		if _log_t >= 10.0:
			_log_t = 0.0
			LogBatch.out("DEFAUDIO %.0f s (%s, %d voices): %s" % [_clock, "old round-robin" if old_voices else "own-bus voices", _players.size(), str(stats)])
	# The bed: always faintly there near a front line, swelling with the fire along it.
	var want := -80.0
	if not muted and _bed.stream != null:
		want = clampf(-32.0 + 8.0 * log(1.0 + intensity) / log(10.0), -32.0, -19.0)
		Sfx.loop_on(_bed, 15.0)
	_bed_db = move_toward(_bed_db, want, dt * 6.0)
	_bed.volume_db = _bed_db + _hull_db()


func _voice(sound: String, at: Vector3, db_add: float) -> void:
	var me = Game.player
	if me == null:
		return
	if not Game.voice_heard() and (sound == "def_shout" or sound == "def_scream"):
		return  # (VOICE ACTING off: the men's shouts and screams share these gun buses, so they are not played at all)
	if _budget <= 0:
		stats["dropped"] += 1
		return
	_budget -= 1
	var takes: Array = _takes(sound)
	if takes.is_empty():
		return
	var info: Array = SOUNDS[sound]
	var to: Vector3 = at - me.pos
	var d := to.length()
	var lvl := float(info[0]) + db_add - 20.0 * log(1.0 + d / float(info[1])) / log(10.0) + randf_range(-1.5, 1.0)
	var pan := _pan(to)
	var cut := minf(clampf(20000.0 * pow(0.5, d / FAR_HALF), 900.0, 20000.0), _hull_cut())
	if not old_voices:
		lvl += _hull_db()
		# An idle voice, else the one worth least now, if this is louder than that is worth.
		var pick := -1
		var low := INF
		for v in _players.size():
			var w := INF if _v_fade[v] > 0.0 else (-INF if not _players[v].playing or _clock - _v_t0[v] > _v_len[v] + 0.05 else _v_db[v] + (PROTECT_DB if _clock - _v_t0[v] < minf(PROTECT, _v_len[v] * 0.5) else -WORTH_DROP * (_clock - _v_t0[v] - minf(PROTECT, _v_len[v] * 0.5))))
			if w < low:
				low = w
				pick = v
		if pick < 0 or low > lvl - STEAL_MARGIN:
			stats["unheard"] += 1
			return
		var q := [takes[randi() % takes.size()], lvl, randf_range(0.94, 1.05), cut, pan, sound]
		stats["played"] += 1
		if low == -INF:
			_start(pick, q)
		else:
			stats["taken"] += 1
			if _clock - _v_t0[pick] < PROTECT:
				stats["cut"] += 1
				if _v_snd[pick] == "def_heavy" or _v_snd[pick] == "def_rockets":
					stats["heavy_cut"] += 1
			_v_fade[pick] = FADE  # (it fades; this one starts as it ends)
			_v_next[pick] = q
		if log_on:
			LogBatch.out("DEFSOUND %.2f %s at %d m: %.1f dB, pan %+.2f, voice %d%s" % [_clock, sound, int(d), lvl, pan, pick, "" if low == -INF else " (taken from %s)" % _v_snd[pick]])
		return
	# (--defvoices=old) The bus by bearing: left, ahead, right, behind.
	var b := 1
	if pan < -0.35:
		b = 0
	elif pan > 0.35:
		b = 2
	var yaw: float = me.yaw + _head_yaw()
	if (Basis(Vector3.UP, yaw) * Vector3.FORWARD).dot(Vector3(to.x, 0, to.z).normalized()) < -0.3:
		b = 3
	var bi := _bus[b]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = minf(clampf(20000.0 * pow(0.5, d / FAR_HALF), 900.0, 20000.0), _hull_cut())
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan
	var pi := b * PER_BUS + _next[b]
	var p := _players[pi]
	_next[b] = (_next[b] + 1) % PER_BUS
	if p.playing and _clock - _v_t0[pi] < _v_len[pi] - 0.15:
		stats["taken"] += 1  # (--deflog's counts on the old path: a voice restarted under a take still sounding, by the clock)
		if _clock - _v_t0[pi] < PROTECT:
			stats["cut"] += 1
			if _v_snd[pi] == "def_heavy" or _v_snd[pi] == "def_rockets":
				stats["heavy_cut"] += 1
	_v_snd[pi] = sound
	_v_t0[pi] = _clock
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = randf_range(0.94, 1.05)
	_v_len[pi] = p.stream.get_length() / p.pitch_scale
	p.volume_db = lvl + _hull_db()
	p.play()
	stats["played"] += 1
	if log_on:
		LogBatch.out("DEFSOUND %.2f %s at %d m: %.1f dB, pan %+.2f, bus %d" % [_clock, sound, int(d), lvl, pan, b])


## A voice of its own bus started on a sound: [stream, level, pitch, cut-off, pan, sound].
func _start(v: int, q: Array) -> void:
	var bi := _bus[v]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = float(q[3])
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = float(q[4])
	var p := _players[v]
	p.stream = q[0]
	p.pitch_scale = float(q[2])
	p.volume_db = float(q[1])
	p.play()
	_v_db[v] = float(q[1])
	_v_t0[v] = _clock
	_v_len[v] = (q[0] as AudioStream).get_length() / maxf(float(q[2]), 0.1)
	_v_snd[v] = String(q[5])
	_v_fade[v] = 0.0


## In the seat (the cockpit on screen), as GunAudio and the pilot's own guns hear it (Weapons.update sets GunAudio.inside): the
## chase view is OUTSIDE, open air. (It was "in the machine at all": in the chase view the trench's guns and rocket launchers
## were the hull's dull thump, 5 dB down under 2.6 kHz, beside tanks heard full and 3 dB up: the Developer's playtest
## 2026-11-27 #2, walking the line in the rear view, "rocket launchers could do with sounds".)
func _in_hull() -> bool:
	var me = Game.player
	if me == null or String(me.phase) != "mech":
		return false
	return Game.gun_audio == null or bool(Game.gun_audio.inside)


func _hull_cut() -> float:
	return HULL_CUTOFF if _in_hull() else 20000.0


func _hull_db() -> float:
	return HULL_DB if _in_hull() else 0.0


func _head_yaw() -> float:
	var ga = Game.gun_audio
	if ga != null and ga.cockpit != null:
		return float(ga.cockpit.head_yaw)
	return 0.0


func _pan(to: Vector3) -> float:
	var me = Game.player
	var yaw: float = me.yaw + _head_yaw()
	var flat := Vector3(to.x, 0, to.z)
	if flat.length_squared() < 1.0:
		return 0.0
	return (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(flat.normalized()) * 0.85


## The rifle crackle: `spots` = up to two firing sections' positions (Vector3.INF = none).
func set_crackle(k: int, at: Vector3) -> void:
	var lp := _loops[k]
	var me = Game.player
	if lp.stream == null or me == null or muted or at == Vector3.INF:
		lp.volume_db = move_toward(lp.volume_db, -80.0, 6.0)
		if lp.volume_db <= -79.0:
			Sfx.loop_off(lp)
		return
	var to: Vector3 = at - me.pos
	var d := to.length()
	var want := -4.0 - 20.0 * log(1.0 + d / 60.0) / log(10.0) + _hull_db()
	if d > 1500.0:
		want = -80.0
	if not lp.playing and want > -70.0:
		lp.volume_db = -60.0
		Sfx.loop_on(lp, 3.5)
	lp.volume_db = move_toward(lp.volume_db, want, 4.0)
	var bi := _loop_bus[k]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = minf(clampf(20000.0 * pow(0.5, d / FAR_HALF), 900.0, 20000.0), _hull_cut())
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = _pan(to)


func _takes(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	var list: Array = []
	if TAKES.has(sound):
		for n in range(1, int(TAKES[sound][1]) + 1):
			var tp := String(TAKES[sound][0]) % n
			if ResourceLoader.exists(tp):
				list.append(load(tp))
		_bank[sound] = list
		return list
	for n in range(1, 9):
		for ext in ["wav", "ogg"]:  # (one-shots are WAV: an Ogg start costs ~0.5 ms of main thread)
			var path := "res://audio/sfx/%s_%d.%s" % [sound, n, ext]
			if ResourceLoader.exists(path):
				list.append(load(path))
				break
	_bank[sound] = list
	return list
