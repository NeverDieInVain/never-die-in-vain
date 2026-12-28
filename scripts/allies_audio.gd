extends "res://scripts/allies_state.gd"
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 6: engine audio
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.



# ------------------------------------------------------------------------------------------
# Audio: engines (the nearest few, positional), shots through GunAudio
# ------------------------------------------------------------------------------------------

const ROCKET_NEAR_M := 3000.0  # a rocket truck's ripple is heard rocket by rocket within this (past it: only ExplosionAudio's far roar)
var _heavy: HeavyGuns  # (null: --allyguns=old)
var _heavy_watch: HeavyGuns


func _engine_audio_setup() -> void:
	ExplosionAudio.ensure_buses()
	# (WAV, not Ogg: starting an Ogg Vorbis voice costs ~0.55 ms of main thread, a WAV ~0.04 ms.)
	for name in ["tank", "truck"]:
		var path := "res://audio/sfx/ally_engine_%s_1.wav" % name
		if ResourceLoader.exists(path):
			var s = load(path)
			if s is AudioStreamWAV:
				var w := s as AudioStreamWAV
				w.loop_mode = AudioStreamWAV.LOOP_FORWARD
				w.loop_begin = 0
				w.loop_end = int(w.get_length() * w.mix_rate) - 1
			_eng_streams[name] = s
	for v in ENGINE_VOICES:
		var bus := "AllyEngine%d" % v
		var bi := AudioServer.get_bus_index(bus)
		if bi == -1:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus)
			AudioServer.set_bus_send(bi, "World")
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(bi, lp)
			AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.volume_db = -80.0
		add_child(p)
		_eng_players.append(p)
		_eng_bus.append(bi)
		_eng_unit.append(-1)
	if not OS.get_cmdline_user_args().has("--allyguns=old"):
		_heavy = HeavyGuns.new()
		add_child(_heavy)
	elif OS.get_cmdline_user_args().has("--allygunlog"):
		_heavy_watch = HeavyGuns.new()  # (the old path: only its watch on GunAudio's bus 5, no shots through it)
		add_child(_heavy_watch)


## Ten times a second: the nearest running engines get the voices, level and low-pass by
## distance, panned to where they are relative to the pilot's head (like GunAudio).
func _engine_audio() -> void:
	var me = Game.player
	if me == null or _eng_streams.is_empty() or _eng_players.is_empty() or _mute_audio:
		return
	var lp: Vector3 = me.pos
	_eng_pick.fill(-1)
	_eng_pd.fill(INF)
	for u in vehicles:
		if not u.alive or String(u.def.get("engine", "")) == "":
			continue
		var d := u.pos.distance_squared_to(lp)
		if d > 900.0 * 900.0:
			continue
		for s in ENGINE_VOICES:
			if d < _eng_pd[s]:
				for q in range(ENGINE_VOICES - 1, s, -1):
					_eng_pd[q] = _eng_pd[q - 1]
					_eng_pick[q] = _eng_pick[q - 1]
				_eng_pd[s] = d
				_eng_pick[s] = u.id
				break
	var yaw: float = me.yaw + (float(Game.gun_audio.cockpit.head_yaw) if Game.gun_audio and Game.gun_audio.cockpit else 0.0)
	for v in ENGINE_VOICES:
		var p := _eng_players[v]
		var uid := _eng_pick[v]
		if uid < 0:
			p.volume_db = move_toward(p.volume_db, -80.0, 12.0)
			if p.volume_db <= -79.0 and p.playing:
				p.stop()
			_eng_unit[v] = -1
			continue
		var u: Unit = vehicles[uid]
		var eng := String(u.def["engine"])
		if _eng_unit[v] != uid or p.stream != _eng_streams.get(eng):
			_eng_unit[v] = uid
			p.stream = _eng_streams.get(eng)
			p.volume_db = -60.0
			p.play(randf() * 3.0)
		elif not p.playing:
			p.play()
		var to := u.pos - lp
		var d := to.length()
		var load := clampf(u.speed / maxf(u.top, 1.0), 0.0, 1.0)
		var base := (-4.0 if eng == "tank" else -7.0) + load * 4.0
		var want := base - 20.0 * log(1.0 + d / 45.0) / log(10.0)
		p.volume_db = lerpf(p.volume_db, want, 0.5)
		p.pitch_scale = 0.88 + load * 0.25
		var bi := _eng_bus[v]
		(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = clampf(20000.0 * pow(0.5, d / 260.0), 900.0, 20000.0)
		to.y = 0.0
		var pan := 0.0
		if to.length_squared() > 1.0:
			pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.8
		(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan


# ------------------------------------------------------------------------------------------
# Audio: the army's heavy guns (tank guns, autocannon, the rocket trucks up close)
# ------------------------------------------------------------------------------------------

## THE ARMY'S HEAVY GUNS RING OUT (the Developer's playtest 2026-11-27 #2 on THE SAKAIGAWA LINE: "tank sounds get clipped off
## when firing, sound channel issue?"). They were on GunAudio's bus 5: eight round-robin voices and ONE low-pass + panner shared
## by every tank, IFV and strike machine of the army, a wingmate's rifle (slots 5 / 11) and the swarm's hit sounds, so the next
## sound from anywhere took the oldest voice whatever it was, and re-set the bus's pan and low-pass under a report still
## ringing (heard as the shot cut off). Here: HeavyGuns.VOICES voices, each on a bus of its own (set once, for its shot); a shot
## takes an idle voice, else the one worth least now (its level, less what its tail has already played out: an IFV's far round,
## a report's last tail), and only when it is louder than that is worth: a report in its first PROTECT s gives way only to one
## 5 dB louder (a nearer gun), else the new, quieter one goes unheard; the voice taken fades over FADE s, never a hard cut. So
## the nearest / loudest report always plays out. (--allyguns=old: the old path, for A/Bs; --allygunlog: the counts.)
class HeavyGuns extends Node:
	const VOICES := 10
	const PENDING := 64
	const FADE := 0.04  # s: a voice taken for a louder shot fades out over this
	const PROTECT := 0.6  # s: a report's body; inside it a voice is worth PROTECT_DB over its level (only a much louder, nearer shot takes it)
	const PROTECT_DB := 3.0
	const WORTH_DROP := 40.0  # dB a second its worth falls after that (the tail)
	const STEAL_MARGIN := 2.0  # dB a shot must be over the least voice's worth to take it
	const FLOOR_DB := -45.0  # quieter than this at the pilot: not played
	const SOUND := 343.0
	const DELAY_M := 60.0  # (as GunAudio: late by the distance past this; MAX_DELAY: out to 3 km it is the true delay, as ExplosionAudio's roar)
	const MAX_DELAY := 9.0
	const FAR_HALF := 700.0
	const ROCKET_VOICES := 3  # a ripple's rockets hold at most this many (the oldest of them gives way first)

	var players: Array[AudioStreamPlayer] = []
	var bus := PackedInt32Array()
	var v_db := PackedFloat32Array()  # the level it started at
	var v_t0 := PackedFloat64Array()
	var v_len := PackedFloat32Array()  # s it lasts at its pitch
	var v_tag: Array[String] = []
	var v_fade := PackedFloat32Array()  # > 0: fading out, its queued shot (v_next) starts at 0
	var v_next: Array = []
	var pending: Array = []  # [due, takes, db, pitch, cutoff, pan, tag]
	var clock := 0.0
	var log_on := OS.get_cmdline_user_args().has("--allygunlog")
	var stats := {"shots": 0, "heard": 0, "far": 0, "unheard": 0, "taken": 0, "taken_early": 0, "main": 0, "main_cut": 0, "busy_max": 0}
	var _log_t := 0.0
	# (--allygunlog on the old path: GunAudio's bus 5 watched from here, a voice restarted before its take was through)
	var _w_stream: Array = []
	var _w_pos := PackedFloat32Array()
	var _w_t0 := PackedFloat64Array()
	var _w_len := PackedFloat32Array()
	var _old := {"starts": 0, "cut": 0, "cannon": 0, "cannon_cut": 0, "cannon_cut_loud": 0, "busy_max": 0}

	func _ready() -> void:
		for v in VOICES:
			var name := "AllyGun%d" % v
			var bi := AudioServer.get_bus_index(name)
			if bi == -1:
				AudioServer.add_bus()
				bi = AudioServer.bus_count - 1
				AudioServer.set_bus_name(bi, name)
				AudioServer.set_bus_send(bi, Game.sfx_bus())  # (as GunAudio's: not World, whose trim and ducks would bury them)
				var lp := AudioEffectLowPassFilter.new()
				lp.cutoff_hz = 20000.0
				AudioServer.add_bus_effect(bi, lp)
				AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
			var p := AudioStreamPlayer.new()
			p.bus = name
			add_child(p)
			players.append(p)
			bus.append(bi)
			v_db.append(-99.0)
			v_t0.append(-99.0)
			v_len.append(0.0)
			v_tag.append("")
			v_fade.append(0.0)
			v_next.append(null)

	## One round at `from` (db: its level at the muzzle; falloff: the metres of its first ~6 dB): heard as GunAudio.play hears a
	## wingmate's (the seat or outside, the pilot's own guns over it, panned to the head, the air's low-pass, late by the distance).
	## pitch: the take's pitch range (a ripple's rockets: wider, no two alike). tag: what it is, for the counts ("main": a tank gun).
	func shot(sound: String, db: float, from: Vector3, falloff: float, tag: String, pitch_lo := 0.94, pitch_hi := 1.05) -> void:
		var me = Game.player
		var ga = Game.gun_audio
		if me == null or ga == null or ga._mute:
			return
		var takes: Array = ga._takes(sound)
		if takes.is_empty():
			return
		stats["shots"] += 1
		var to: Vector3 = from - me.pos
		var d := to.length()
		var lvl := db - 20.0 * log(1.0 + d / falloff) / log(10.0) + randf_range(-1.5, 1.0)
		if Time.get_ticks_msec() - int(ga._own_ms) < 180:
			lvl -= GunAudio.OWN_DUCK_DB
		lvl += GunAudio.SEAT_DB if ga.inside else GunAudio.OUTSIDE_DB
		if lvl < FLOOR_DB:
			stats["far"] += 1
			return
		if log_on and (tag == "main" or tag == "rocket"):
			stats[tag + "_near_m"] = mini(int(stats.get(tag + "_near_m", 99999)), int(d))
			if tag == "rocket":
				stats["rockets"] = int(stats.get("rockets", 0)) + 1
		if ga.engine and d < GunAudio.DUCK_M:
			ga.engine.wing_shot(clampf(1.25 - d / GunAudio.DUCK_M, 0.0, 1.0))
		var cutoff := clampf(20000.0 * pow(0.5, d / FAR_HALF), 1500.0, 20000.0)
		if ga.inside:
			cutoff = minf(cutoff, GunAudio.SEAT_LP)
		var yaw: float = me.yaw + (float(ga.cockpit.head_yaw) if ga.cockpit else 0.0)
		to.y = 0.0
		var pan := 0.0
		if to.length_squared() > 1.0:
			pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.85
		var q := [clock + (minf(d / SOUND, MAX_DELAY) if d > DELAY_M else 0.0), takes, lvl, randf_range(pitch_lo, pitch_hi), cutoff, pan, tag]
		if d <= DELAY_M:
			_start(q)
			return
		if pending.size() >= PENDING:
			# (full: the quietest still on its way gives way, or this one)
			var low := 0
			for i in pending.size():
				if float(pending[i][2]) < float(pending[low][2]):
					low = i
			stats["unheard"] += 1
			if float(pending[low][2]) >= lvl:
				return
			pending.remove_at(low)
		pending.append(q)

	func _process(dt: float) -> void:
		clock += dt
		var i := 0
		while i < pending.size():
			if float(pending[i][0]) <= clock:
				var q: Array = pending[i]
				pending.remove_at(i)
				_start(q)
			else:
				i += 1
		for v in VOICES:
			if v_fade[v] > 0.0:
				v_fade[v] -= dt
				players[v].volume_db -= dt / FADE * 50.0
				if v_fade[v] <= 0.0:
					_play(v, v_next[v])
					v_next[v] = null
		if log_on:
			_log(dt)

	## What a voice is worth now (dB): idle -INF, fading for another shot +INF (that shot's).
	func _worth(v: int) -> float:
		if v_fade[v] > 0.0:
			return INF
		if not players[v].playing or clock - v_t0[v] > v_len[v] + 0.05:
			return -INF  # (idle, or its take is through by the clock: the player's flag can trail the mix)
		var age := clock - v_t0[v]
		var body := minf(PROTECT, v_len[v] * 0.5)
		return v_db[v] + (PROTECT_DB if age < body else -WORTH_DROP * (age - body))

	func _start(q: Array) -> void:
		var pick := -1
		var low := INF
		var rockets := 0
		var old_rocket := -1
		for v in VOICES:
			var w := _worth(v)
			if w < low:
				low = w
				pick = v
			if w > -INF and v_tag[v] == "rocket":
				rockets += 1
				if w < INF and (old_rocket < 0 or v_t0[v] < v_t0[old_rocket]):
					old_rocket = v
		if String(q[6]) == "rocket" and rockets >= ROCKET_VOICES:
			if old_rocket < 0:
				stats["unheard"] += 1
				return
			pick = old_rocket  # (a ripple: the next rocket over the oldest one's tail, never over a gun)
			low = float(q[2]) - STEAL_MARGIN - 1.0
		if pick < 0 or low > float(q[2]) - STEAL_MARGIN:
			stats["unheard"] += 1
			return
		stats["heard"] += 1
		if String(q[6]) == "main":
			stats["main"] += 1
		elif log_on and String(q[6]) == "rocket":
			stats["rockets_heard"] = int(stats.get("rockets_heard", 0)) + 1
		if low == -INF:
			_play(pick, q)
			return
		# Taken from a quieter / older one: that one fades, this one starts as it ends.
		stats["taken"] += 1
		var prog := (clock - v_t0[pick]) / maxf(v_len[pick], 0.05)
		if clock - v_t0[pick] < PROTECT:
			stats["taken_early"] += 1
			if v_tag[pick] == "main":
				stats["main_cut"] += 1
		if log_on:
			LogBatch.out("ALLYGUN take: %s %.1f dB over %s %.1f dB at %d%% of its take" % [q[6], float(q[2]), v_tag[pick], v_db[pick], int(prog * 100.0)])
		v_fade[pick] = FADE
		v_next[pick] = q
		v_tag[pick] = String(q[6])

	func _play(v: int, q: Array) -> void:
		var bi := bus[v]
		(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = float(q[4])
		(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = float(q[5])
		var p := players[v]
		var st: AudioStream = q[1][randi() % (q[1] as Array).size()]
		p.stream = st
		p.pitch_scale = float(q[3])
		p.volume_db = float(q[2])
		p.play()
		v_db[v] = float(q[2])
		v_t0[v] = clock
		v_len[v] = st.get_length() / maxf(float(q[3]), 0.1)
		v_tag[v] = String(q[6])
		v_fade[v] = 0.0

	func _log(dt: float) -> void:
		var busy := 0
		for v in VOICES:
			busy += 1 if _worth(v) > -INF else 0
		stats["busy_max"] = maxi(int(stats["busy_max"]), busy)
		# The old path's bus 5 (GunAudio): a voice restarted (its position back at the start, or another take) before its
		# take was through = a sound cut off; "cannon" = an ally_cannon take, "loud" = cut in its first 0.6 s (the report itself).
		var ga = Game.gun_audio
		if ga != null:
			var n := int(GunAudio.PER_BUS)
			if _w_stream.is_empty():
				_w_stream.resize(n)
				_w_pos.resize(n)
				_w_pos.fill(-1.0)
				_w_t0.resize(n)
				_w_len.resize(n)
			var ob := 0
			for k in n:
				var p: AudioStreamPlayer = ga._players[5 * n + k]
				var pos := p.get_playback_position() if p.playing else -1.0
				ob += 1 if p.playing and clock - _w_t0[k] < _w_len[k] else 0
				var was: AudioStream = _w_stream[k]
				if p.playing and (p.stream != was or pos < _w_pos[k] - 0.02 or _w_pos[k] < 0.0):
					_old["starts"] += 1
					if p.stream.resource_path.contains("ally_cannon"):
						_old["cannon"] += 1
					if was != null and _w_pos[k] >= 0.0 and clock - _w_t0[k] < _w_len[k] - 0.1:  # (by the clock, as the pool's own counts)
						_old["cut"] += 1
						if was.resource_path.contains("ally_cannon"):
							_old["cannon_cut"] += 1
							if clock - _w_t0[k] < 0.6:
								_old["cannon_cut_loud"] += 1
					_w_t0[k] = clock
					_w_len[k] = p.stream.get_length() / maxf(p.pitch_scale, 0.1)
				_w_stream[k] = p.stream if p.playing else null
				_w_pos[k] = pos
			_old["busy_max"] = maxi(int(_old["busy_max"]), ob)
		_log_t += dt
		if _log_t >= 10.0:
			_log_t = 0.0
			LogBatch.out("ALLYGUNS %.0f s: pool %s | GunAudio bus 5 %s" % [clock, str(stats), str(_old)])
