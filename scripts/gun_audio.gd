class_name GunAudio
extends Node
## Other machines' guns (AI wingmen, other players): each shooter gets its own bus (low-pass +
## panner) so a wingmate's rifle comes from where they are, relative to where the pilot is
## looking, and keeps its crack up close (air only takes the highs off further out). A small
## round-robin pool per bus; nothing is allocated per shot.
## Distant takes (ar_near/ar_far, cannon_near/cannon_far) are the pilot's own gun recordings (it's
## the same gun) processed for distance: near gets presence and a slapback, far is duller with a
## rolling echo and less bass, so they still cut through the engines. Crossfaded by distance.

const BUSES := 6  # shooters map onto these by slot
## EMPLACEMENTS (the Developer's playtest 2026-11-09, "audi on turrets crackles when firing": THE SEAWALL's 91 guns, ~14 shots a second, all on the one
## bus: its pan and low-pass snapped under rounds still ringing, and its 8 voices cut each other off mid-sample): each its own bus and one voice,
## a shot takes an idle one or isn't heard; the last EMP_NEAR_KEEP are kept for a gun within EMP_NEAR_M.
const EMP_VOICES := 6
const EMP_NEAR_KEEP := 2
const EMP_NEAR_M := 700.0
const EMP_MAX_M := 3000.0
const EMP_BUS := -1  # (the "bus" in _pending of a shot that picks its voice as it's heard)
const PER_BUS := 8
const FAR_HALF := 700.0  # metres over which the low-pass cutoff halves
const NEAR_M := 150.0  # all 'near' take up to here ...
const FAR_M := 400.0  # ... all 'far' from here (equal-power crossfade between)
## THE WING'S RIFLES SOUND AS YOURS (the Developer 2026-11-21: "allied wings should use the same machingune sound effect player
## uses on their weapons"): "ar_shot" near is the pilot's own AUTO round, RifleFx's CHOP layers (ac36_low_* + ac36_pop_*), both
## played (a list: every take in it at once), NEAR_LAYER_DB on to match the old ar_near takes' loudness over a burst; far it
## crossfades into the distant take as before. ("ar_near" kept on disk.)
const FAMILY := {"ar_shot": [["ac36_low", "ac36_pop"], "ar_far"], "cannon": ["cannon_near", "cannon_far"], "slug120": ["slug120_near", "slug120_far"]}  # (slug120: the 120 mm, tools/make_slug120b.py)
const NEAR_LAYER_DB := 1.0
## (RifleFx.EL36_TRIAL: the wing's near rounds are the trial's slices too, as the pilot's)
const EL36_NEAR := "el36_round"
const RifleFxS := preload("res://scripts/rifle_fx.gd")
const SS36_NEAR := "ss36_shot"  # (RifleFx.SS36: the wing's near rounds, the pilot's own)
const M36_NEAR := "m36_shot"
const SS36_WING_DB := -5.9  # (the wing's own level for it: not raised with the pilot's SS36_DB)
## MANY GUNS (with RifleFx.LOOP36, the Developer 2026-12-10: sound-inbox/gun sounds/ 048-050 "32mmたくさん", lots of guns at once):
## when MANY_MIN or more other machines' rifles are heard firing within MANY_M, a many-guns loop (many36_loop_1..3) fades in
## (MANY_IN s) from the nearest of them (its pan, its distance's dulling and falloff, MANY_DB over one of its rounds), and their
## near rounds step back MANY_NEAR_DUCK_DB under it; fewer firing and it fades out (MANY_OUT s). One shooter alone: as before.
const MANY := true
const MANY_MIN := 2
const MANY_M := 500.0
const MANY_GAP_MS := 200  # a shooter counts as firing this long after its last round is heard (the wing's rounds come <= 14 a second)
const MANY_DB := 2.0
const MANY_NEAR_DUCK_DB := -6.0
const MANY_IN := 0.12
const MANY_OUT := 0.35
const MANY_FLOOR_DB := -50.0
var _many_p: AudioStreamPlayer
var _many_bi := -1
var _many_from := {}  # slot -> [first round heard ms, last round heard ms, where, db, falloff]
var _many_on := false
var _many_lvl := 0.0  # the level it's heading for while on
## THE HELD FIRE (with RifleFx.LOOP36; the Developer 2026-12-16, co-op: "other humans TSF gun sounds appear to be old versions"): the
## pilot's own AUTO has been the held loop since 2026-12-10, the others' near rounds stayed the CHOP layers it replaced. Now theirs is
## that loop too: one per shooter's bus, running while its rounds keep coming (HOLD_MS after the last one heard: the wire's jitter, and
## Weapons lets through one round in two of a fast gun), let go under the same release tails. A lone round is the pilot's own SEMI report;
## the loop takes over from the second. Level, pan, dulling and the crossfade into the distant takes as the rounds had.
const HOLD_MS := 200
const HOLD_DB := 2.0  # (l36_loop_1's average loudness, -10.2 dB, against the layers' at 9 to 14 a second, -9.6 to -7.9)
const HOLD_SINGLE_DB := -1.0
const HOLD_OUT := 0.04  # s: the loop out under its tail, the first round's report out under the loop
var _hold_on := false
var _h_loop: Array[AudioStreamPlayer] = []
var _h_tail: Array[AudioStreamPlayer] = []
var _h_one: Array[AudioStreamPlayer] = []  # the voice of a burst's first round
var _h_last := PackedInt64Array()  # ms of the last round heard
var _h_n := PackedInt32Array()  # rounds in this burst
var _h_lvl := PackedFloat32Array()
## A wingmate right alongside is loud, but never louder than the pilot's own guns.
const CAP_DB := {"ar_shot": 0.0, "cannon": 2.0, "slug120": 3.0}
const OWN_DUCK_DB := 4.0  # the wing's guns step back while the pilot's own are firing
const DUCK_M := 350.0  # shots closer than this dip the pilot's engines/wind (CockpitAudio.wing_shot)
## Heard from the seat, the hull takes a little off the top (as the pilot's own: RifleFx.SPACE);
## outside (on foot, chase view) they roar, full bandwidth, OUTSIDE_DB up.
const SEAT_LP := 5000.0
const SEAT_DB := -2.5
const OUTSIDE_DB := 3.0
## Sound comes at 343 m/s: a gun further off than DELAY_M is heard that much after its flash
## (queued; at most MAX_DELAY s, at most MAX_PENDING waiting).
const SPEED_OF_SOUND := 343.0
const DELAY_M := 60.0
const MAX_DELAY := 2.5
const MAX_PENDING := 96

var inside := true  # Weapons.update: the pilot hears from the seat (else outside)
const _EMPTY: Array = []
var _pending: Array = []  # [due ms, bus, takes, db, pitch, cutoff, pan, family?]

var cockpit  # Cockpit: head_yaw, so the pan follows the pilot's head
var engine: CockpitAudio  # its engines and wind dip for a moment under a nearby shot
var _players: Array[AudioStreamPlayer] = []
var _next := PackedInt32Array()
var _bus := PackedInt32Array()
var _bank := {}  # sound -> Array[AudioStream]
var _n := 0
var log_on := OS.get_cmdline_user_args().has("--gunlog")
var _mute := OS.get_cmdline_user_args().has("--nogunaudio")  # tests: A/B the wing's guns
var _ab := OS.get_cmdline_user_args().has("--gunab")
var _own_ms := -100000


## Weapons.fired (the pilot's own guns).
func own_fired(_cal: float) -> void:
	_own_ms = Time.get_ticks_msec()
	if log_on:
		LogBatch.out("OWNSHOT %.3f" % (Engine.get_frames_drawn() / 30.0))


var _meter_t := 0.0


## --gunlog: every half second, the loudest each bus peaked at (what's masking what).
func _process(dt: float) -> void:
	if not _pending.is_empty():
		var now := Time.get_ticks_msec()
		var k := 0
		while k < _pending.size():
			var q: Array = _pending[k]
			if int(q[0]) <= now:
				if int(q[1]) == EMP_BUS:
					_emp_emit(q[2], q[3], q[4], q[5], q[6], int(q[7]))
				elif (q[2] as Array).is_empty():
					_hold_round(q[1], q[3], q[5], q[6])  # (THE HELD FIRE: no takes of its own)
				else:
					_emit(q[1], q[2], q[3], q[4], q[5], q[6])
				_pending.remove_at(k)
			else:
				k += 1
	if _hold_on:
		_hold_tick(dt)
	if _many_p != null:
		_many_tick(dt)
	if not log_on:
		return
	_meter_t += dt
	var line := ""
	for i in AudioServer.bus_count:
		var pk := maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0))
		_meter[i] = maxf(float(_meter.get(i, -200.0)), pk)
	# Level (post-fader) in three bands per bus, from a spectrum analyser added to each bus.
	for i in AudioServer.bus_count:
		var bn := AudioServer.get_bus_name(i)
		if not _an.has(bn):
			AudioServer.add_bus_effect(i, AudioEffectSpectrumAnalyzer.new())
			_an[bn] = [AudioServer.get_bus_effect_count(i) - 1, 0.0, 0.0, 0.0, 0]
		var a: Array = _an[bn]
		var inst := AudioServer.get_bus_effect_instance(i, a[0]) as AudioEffectSpectrumAnalyzerInstance
		if inst == null:
			continue
		var g := db_to_linear(AudioServer.get_bus_volume_db(i)) * (0.0 if AudioServer.is_bus_mute(i) else 1.0)
		var k := 2
		for r in [[20.0, 16000.0], [20.0, 300.0], [1000.0, 5000.0]]:
			var m := inst.get_magnitude_for_frequency_range(r[0], r[1], AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_AVERAGE)
			var v := (m.x + m.y) * 0.5 * g
			a[k - 1] = float(a[k - 1]) + v * v
			k += 1
		a[4] = int(a[4]) + 1
	if _meter_t < 0.5:
		return
	_meter_t = 0.0
	for i in AudioServer.bus_count:
		if float(_meter[i]) > -60.0:
			line += " %s %.0f" % [AudioServer.get_bus_name(i), float(_meter[i])]
		_meter[i] = -200.0
	LogBatch.out("BUSMETER%s" % line)
	var rl := ""
	for bn in _an:
		var a: Array = _an[bn]
		if int(a[4]) > 0:
			rl += " %s %.1f/%.1f/%.1f" % [bn, 10.0 * log(float(a[1]) / int(a[4]) + 1e-12) / log(10.0), 10.0 * log(float(a[2]) / int(a[4]) + 1e-12) / log(10.0), 10.0 * log(float(a[3]) / int(a[4]) + 1e-12) / log(10.0)]
		_an[bn] = [a[0], 0.0, 0.0, 0.0, 0]
	LogBatch.out("BUSRMS%s" % rl)


var _meter := {}
var _an := {}  # bus name -> [analyser effect index, full, <300, 1-5k power sums, frames]


func _ready() -> void:
	ExplosionAudio.ensure_buses()
	for b in BUSES:
		var bus := "Guns%d" % b
		var bi := AudioServer.get_bus_index(bus)
		if bi == -1:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus)
			AudioServer.set_bus_send(bi, Game.sfx_bus())  # (not World: its trim and ducks would bury them)
			var lp := AudioEffectLowPassFilter.new()
			lp.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(bi, lp)
			AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
		_bus.append(bi)
		_next.append(0)
		for k in PER_BUS:
			var p := AudioStreamPlayer.new()
			p.bus = bus
			add_child(p)
			_players.append(p)
	for e in EMP_VOICES:
		var ebus := "GunsE%d" % e
		if AudioServer.get_bus_index(ebus) == -1:
			AudioServer.add_bus()
			var ei := AudioServer.bus_count - 1
			AudioServer.set_bus_name(ei, ebus)
			AudioServer.set_bus_send(ei, Game.sfx_bus())
			var elp := AudioEffectLowPassFilter.new()
			elp.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(ei, elp)
			AudioServer.add_bus_effect(ei, AudioEffectPanner.new())
		var ep := AudioStreamPlayer.new()
		ep.bus = ebus
		add_child(ep)
		_emp.append(ep)
	for sound in ["ar_shot", "cannon", "ac36_low", "ac36_pop", "el36_round", "ss36_shot", "m36_shot", "ar_far", "cannon_near", "cannon_far", "slug120_near", "slug120_far"]:
		_takes(sound)  # loaded up front: no hitch on the first burst
	if RifleFxS.loop36_on() and not RifleFxS.SS36 and not RifleFxS.EL36_TRIAL and not _takes("l36_loop").is_empty() and not _takes("l36_tail").is_empty() \
			and not _takes("ac36_single").is_empty():
		_hold_on = true
		_looped(_takes("l36_loop"))
		for b in BUSES:
			for list: Array in [_h_loop, _h_tail]:
				var hp := AudioStreamPlayer.new()
				hp.bus = "Guns%d" % b
				add_child(hp)
				list.append(hp)
			_h_one.append(null)
			_h_last.append(-100000)
			_h_n.append(0)
			_h_lvl.append(0.0)
	if MANY and RifleFxS.loop36_on() and not _takes("many36_loop").is_empty():
		_looped(_takes("many36_loop"))
		_many_bi = AudioServer.get_bus_index("GunsMany")
		if _many_bi == -1:
			AudioServer.add_bus()
			_many_bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(_many_bi, "GunsMany")
			AudioServer.set_bus_send(_many_bi, Game.sfx_bus())  # (as the Guns buses)
			var mlp := AudioEffectLowPassFilter.new()
			mlp.cutoff_hz = 20000.0
			AudioServer.add_bus_effect(_many_bi, mlp)
			AudioServer.add_bus_effect(_many_bi, AudioEffectPanner.new())
		_many_p = AudioStreamPlayer.new()
		_many_p.bus = "GunsMany"
		add_child(_many_p)


## The takes run round and round: the whole of each, end to start.
static func _looped(takes: Array) -> void:
	for s in takes:
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		elif s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(s as AudioStreamWAV).loop_end = int(round((s as AudioStreamWAV).get_length() * (s as AudioStreamWAV).mix_rate)) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)


## THE HELD FIRE: one round heard on bus b (its near level db): the first of a burst its own report, from the second on the loop.
func _hold_round(b: int, db: float, cutoff: float, pan: float) -> void:
	var bi := _bus[b]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = cutoff
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan
	var now := Time.get_ticks_msec()
	var n := _h_n[b] + 1 if now - _h_last[b] <= HOLD_MS else 1
	_h_n[b] = n
	_h_last[b] = now
	_h_lvl[b] = db + HOLD_DB
	var lp := _h_loop[b]
	if n == 1 and lp.playing:
		lp.volume_db = _h_lvl[b]  # (still on its way out from the last burst: taken back)
	elif n == 1:
		_h_one[b] = _players[b * PER_BUS + _next[b]]
		_voice(b, _takes("ac36_single"), db + HOLD_SINGLE_DB, randf_range(0.96, 1.03))
	elif not lp.playing:
		var takes := _takes("l36_loop")
		lp.stream = takes[randi() % takes.size()]
		lp.pitch_scale = randf_range(0.95, 1.04)  # (each burst its own: two wingmates firing aren't one gun twice)
		lp.volume_db = _h_lvl[b]
		lp.play()
		if log_on:
			LogBatch.out("GUNHOLD on %d bus %d %.1f dB" % [now, b, _h_lvl[b]])


func _hold_tick(dt: float) -> void:
	var now := Time.get_ticks_msec()
	for b in BUSES:
		var lp := _h_loop[b]
		if not lp.playing:
			continue
		var one := _h_one[b]
		if one != null:  # (the first round's long ring-out, out under the loop)
			one.volume_db -= 60.0 / HOLD_OUT * dt
			if one.volume_db < -50.0 or not one.playing:
				one.stop()
				_h_one[b] = null
		if now - _h_last[b] <= HOLD_MS:
			lp.volume_db = move_toward(lp.volume_db, _h_lvl[b], 60.0 * dt)
			continue
		if _h_n[b] > 0:  # (let go: the tail at the loop's pitch, as RifleFx._loop36_release)
			var tails := _takes("l36_tail")
			var k := randi() % tails.size()
			var t := _h_tail[b]
			t.stream = tails[k]
			t.pitch_scale = lp.pitch_scale
			t.volume_db = _h_lvl[b] + float(RifleFxS.LOOP36_TAIL_TRIM[k % RifleFxS.LOOP36_TAIL_TRIM.size()]) + RifleFxS.LOOP36_SHORT_DB * (1.0 - clampf((_h_n[b] - 1) / 8.0, 0.0, 1.0))
			t.play(RifleFxS.LOOP36_TAIL_SKIP)  # (past its last rounds: the loop has run on HOLD_MS after theirs)
			if log_on:
				LogBatch.out("GUNHOLD off %d bus %d after %d rounds" % [now, b, _h_n[b]])
			_h_n[b] = 0
		lp.volume_db -= 60.0 / HOLD_OUT * dt
		if lp.volume_db < -50.0:
			lp.stop()


var _emp: Array = []  # (EMPLACEMENTS: a player per voice, each on its own bus)


## One round from a fixed gun at `from` (EMPLACEMENTS): as play(), on a voice of its own.
func play_emplacement(sound: String, db: float, from: Vector3, falloff := 160.0) -> void:
	var me = Game.player
	if me == null or _mute:
		return
	var to: Vector3 = from - me.pos
	var d := to.length()
	if d > EMP_MAX_M:
		return
	var lvl := db - 20.0 * log(1.0 + d / falloff) / log(10.0) + randf_range(-1.5, 1.0)
	if Time.get_ticks_msec() - _own_ms < 180:
		lvl -= OWN_DUCK_DB
	lvl += SEAT_DB if inside else OUTSIDE_DB
	var cutoff := clampf(20000.0 * pow(0.5, d / FAR_HALF), 1500.0, 20000.0)
	if inside:
		cutoff = minf(cutoff, SEAT_LP)
	var yaw: float = me.yaw + (float(cockpit.head_yaw) if cockpit else 0.0)
	to.y = 0.0
	var pan := 0.0
	if to.length_squared() > 1.0:
		pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.85
	var delay := minf(d / SPEED_OF_SOUND, MAX_DELAY) if d > DELAY_M else 0.0
	var takes := _takes(sound)
	var keep := 0 if d < EMP_NEAR_M else EMP_NEAR_KEEP
	if delay > 0.0:
		if _pending.size() < MAX_PENDING:
			_pending.append([Time.get_ticks_msec() + int(delay * 1000.0), EMP_BUS, takes, lvl, randf_range(0.94, 1.05), cutoff, pan, keep])
	else:
		_emp_emit(takes, lvl, randf_range(0.94, 1.05), cutoff, pan, keep)


## A round on an idle voice (with more than `keep` idle), its bus set for it alone. None: not heard.
func _emp_emit(takes: Array, db: float, pitch: float, cutoff: float, pan: float, keep: int) -> void:
	if takes.is_empty():
		return
	var pick := -1
	var idle := 0
	for e in _emp.size():
		if not (_emp[e] as AudioStreamPlayer).playing:
			idle += 1
			if pick < 0:
				pick = e
	if pick < 0 or idle <= keep:
		return
	var bi := AudioServer.get_bus_index("GunsE%d" % pick)
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = cutoff
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan
	var p := _emp[pick] as AudioStreamPlayer
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = pitch
	p.volume_db = db
	p.play()


## One shot from `slot`'s gun at `from`. db is the level at the muzzle; falloff the metres over
## which it loses its first ~6 dB. "ar_shot" / "cannon" play the distant near/far takes.
func play(slot: int, sound: String, db: float, from: Vector3, falloff := 160.0) -> void:
	var me = Game.player
	if me == null:
		return
	# --gunab: muted every other 2 s, an A/B inside one run (same fight, same engines).
	var t := Engine.get_frames_drawn() / 30.0
	var mute := _mute or (_ab and int(t / 2.0) % 2 == 1)
	if log_on:  # (logged muted too, so an A/B can compare the same moments)
		LogBatch.out("GUNSHOT %.3f %s %d %d" % [t, sound, int(from.distance_to(me.pos)), int(mute)])
	if mute:
		return
	if engine and from.distance_squared_to(me.pos) < DUCK_M * DUCK_M:
		engine.wing_shot(clampf(1.25 - from.distance_to(me.pos) / DUCK_M, 0.0, 1.0))
	var b := absi(slot) % BUSES
	var bi := _bus[b]
	var to: Vector3 = from - me.pos
	var d := to.length()
	var lvl := minf(db - 20.0 * log(1.0 + d / falloff) / log(10.0), float(CAP_DB.get(sound, CAP_DB["ar_shot"] if sound.begins_with("own:") else 99.0)))
	var rnd := randf_range(-1.5, 1.0)  # (a round's own; not the held loop's)
	lvl += rnd
	if Time.get_ticks_msec() - _own_ms < 180:
		lvl -= OWN_DUCK_DB  # the pilot's own guns are going: they drown the wing's out a little
	var pitch := randf_range(0.94, 1.05)
	lvl += SEAT_DB if inside else OUTSIDE_DB
	var cutoff := clampf(20000.0 * pow(0.5, d / FAR_HALF), 1500.0, 20000.0)
	if inside:
		cutoff = minf(cutoff, SEAT_LP)
	var yaw: float = me.yaw + (float(cockpit.head_yaw) if cockpit else 0.0)
	to.y = 0.0
	var pan := 0.0
	if to.length_squared() > 1.0:
		pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.85
	# The voices: the old single-shot takes, or the near / far takes crossfaded by distance.
	var voices: Array = []
	var fam: Array = FAMILY.get(sound, [])
	var near: Array = (fam[0] if fam[0] is Array else [fam[0]]) if not fam.is_empty() else []
	if sound == "ar_shot" and RifleFxS.EL36_TRIAL and not _takes(EL36_NEAR).is_empty():
		near = [EL36_NEAR]  # (one slice: the old pair's +1 dB layer trim not wanted, its own EL36_DB instead)
	if sound == "ar_shot" and RifleFxS.SS36 and RifleFxS.M36 and not _takes(M36_NEAR).is_empty():
		near = [M36_NEAR]  # (RifleFx.M36: the pilot's round, cut short, no ring-out per round)
	elif sound == "ar_shot" and RifleFxS.SS36 and not _takes(SS36_NEAR).is_empty():
		near = [SS36_NEAR]  # (RifleFx.SS36: the pilot's own report, its full ring-out on the pooled voices)
	if fam.is_empty() or (_takes(near[0]) as Array).is_empty():
		voices.append([_takes(sound), lvl])
	else:
		var x := clampf((d - NEAR_M) / (FAR_M - NEAR_M), 0.0, 1.0)
		var nd := MANY_NEAR_DUCK_DB if _many_on and sound == "ar_shot" else 0.0  # (MANY: under the many-guns loop)
		if x < 0.97 and _hold_on and sound == "ar_shot":
			voices.append([_EMPTY, lvl - rnd + 20.0 * log(maxf(cos(x * PI * 0.5), 0.001)) / log(10.0) + nd])  # (THE HELD FIRE)
		elif x < 0.97:
			for ns in near:  # (layers: all at once)
				voices.append([_takes(ns), lvl + 20.0 * log(maxf(cos(x * PI * 0.5), 0.001)) / log(10.0) + (NEAR_LAYER_DB if near.size() > 1 else 0.0) + (RifleFxS.EL36_DB if ns == EL36_NEAR else 0.0) + (SS36_WING_DB if ns == SS36_NEAR or ns == M36_NEAR else 0.0) + nd])
		if x > 0.03:
			voices.append([_takes(fam[1]), lvl + 20.0 * log(maxf(sin(x * PI * 0.5), 0.001)) / log(10.0)])
	var delay := minf(d / SPEED_OF_SOUND, MAX_DELAY) if d > DELAY_M else 0.0
	if _many_p != null and sound == "ar_shot" and d < MANY_M:  # (MANY: when it's heard, and from where)
		var heard := Time.get_ticks_msec() + int(delay * 1000.0)
		var e = _many_from.get(slot)
		if e == null or heard - int(e[1]) > MANY_GAP_MS:
			_many_from[slot] = [heard, heard, from, db, falloff]
		else:
			e[1] = heard
			e[2] = from
	for v in voices:
		if delay > 0.0:
			if _pending.size() < MAX_PENDING:
				_pending.append([Time.get_ticks_msec() + int(delay * 1000.0), b, v[0], v[1], pitch, cutoff, pan])
		elif _hold_on and (v[0] as Array).is_empty():
			_hold_round(b, v[1], cutoff, pan)
		else:
			_emit(b, v[0], v[1], pitch, cutoff, pan)
	_n += 1
	if log_on and _n % 25 == 1:
		var wi := AudioServer.get_bus_index("World")
		LogBatch.out("GUNAUDIO #%d slot %d %s at %d m: %.1f dB, pan %+.2f, %s, low-pass %.0f Hz, delay %.2f s, peaks: guns bus %.1f, World %.1f (vol %.1f), Master %.1f" % [_n, slot, sound, int(d), lvl, pan,
			"SEAT" if inside else "OUTSIDE", cutoff, delay, AudioServer.get_bus_peak_volume_left_db(bi, 0), AudioServer.get_bus_peak_volume_left_db(wi, 0), AudioServer.get_bus_volume_db(wi),
			AudioServer.get_bus_peak_volume_left_db(0, 0)])


## One shot's voice on bus b, its bus set for where it comes from (the bus is the shooter's: the
## last one heard sets it).
func _emit(b: int, takes: Array, db: float, pitch: float, cutoff: float, pan: float) -> void:
	var bi := _bus[b]
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = cutoff
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan
	_voice(b, takes, db, pitch)


func _voice(b: int, takes: Array, db: float, pitch: float) -> void:
	if takes.is_empty():
		return
	var p := _players[b * PER_BUS + _next[b]]
	_next[b] = (_next[b] + 1) % PER_BUS
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = pitch
	p.volume_db = db
	p.play()


## MANY: how many other rifles are heard firing near now; MANY_MIN or more and the many-guns loop runs, from the nearest of them.
func _many_tick(dt: float) -> void:
	var me = Game.player
	var now := Time.get_ticks_msec()
	var n := 0
	var near_e: Array = []
	var near_d := INF
	for s in _many_from.keys():
		var e: Array = _many_from[s]
		var since := now - int(e[1])
		if since > MANY_GAP_MS:
			if since > 5000:
				_many_from.erase(s)
			continue
		if int(e[0]) > now or me == null:
			continue  # (its first round not heard yet)
		n += 1
		var dd: float = (e[2] as Vector3).distance_to(me.pos)
		if dd < near_d:
			near_d = dd
			near_e = e
	var on := n >= MANY_MIN and not _mute
	if on:
		var lvl := minf(float(near_e[3]) - 20.0 * log(1.0 + near_d / float(near_e[4])) / log(10.0), float(CAP_DB["ar_shot"])) + MANY_DB
		if now - _own_ms < 180:
			lvl -= OWN_DUCK_DB
		lvl += SEAT_DB if inside else OUTSIDE_DB
		var cutoff := clampf(20000.0 * pow(0.5, near_d / FAR_HALF), 1500.0, 20000.0)
		if inside:
			cutoff = minf(cutoff, SEAT_LP)
		var to: Vector3 = (near_e[2] as Vector3) - me.pos
		to.y = 0.0
		var pan := 0.0
		if to.length_squared() > 1.0:
			var yaw: float = me.yaw + (float(cockpit.head_yaw) if cockpit else 0.0)
			pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.85
		var lp := AudioServer.get_bus_effect(_many_bi, 0) as AudioEffectLowPassFilter
		var pn := AudioServer.get_bus_effect(_many_bi, 1) as AudioEffectPanner
		var k := minf(dt * 8.0, 1.0)  # (eased: the nearest changing doesn't jump it across)
		if not _many_p.playing:
			k = 1.0
		lp.cutoff_hz = lerpf(lp.cutoff_hz, cutoff, k)
		pn.pan = lerpf(pn.pan, pan, k)
		_many_lvl = lvl
		if not _many_p.playing:
			var takes := _takes("many36_loop")
			_many_p.stream = takes[randi() % takes.size()]
			_many_p.pitch_scale = randf_range(0.96, 1.04)
			_many_p.volume_db = MANY_FLOOR_DB
			_many_p.play(randf() * _many_p.stream.get_length() * 0.8)  # (somewhere in it: never the same start twice)
	if on != _many_on and log_on:
		LogBatch.out("GUNMANY %s: %d firing, nearest %d m, %.1f dB" % ["on" if on else "off", n, int(near_d) if on else -1, _many_lvl])
	_many_on = on
	if _many_p.playing:
		var target := _many_lvl if on else MANY_FLOOR_DB
		var rate := maxf(_many_lvl - MANY_FLOOR_DB, 10.0) / (MANY_IN if on else MANY_OUT)
		_many_p.volume_db = move_toward(_many_p.volume_db, target, rate * dt)
		if not on and _many_p.volume_db <= MANY_FLOOR_DB + 0.01:
			_many_p.stop()


func _takes(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	if sound.begins_with("own:"):  # (a mod gun's own report: Weapons._distant_rifle)
		_bank[sound] = Equipment.sound_takes(sound.substr(4))
		return _bank[sound]
	var list: Array = []
	for n in range(1, 9):
		for ext in ["ogg", "wav", "mp3"]:
			var path := "res://audio/sfx/%s_%d.%s" % [sound, n, ext]
			if ResourceLoader.exists(path):
				list.append(load(path))
	_bank[sound] = list
	return list
