class_name CockpitAudio
extends AudioStreamPlayer
## Everything the pilot hears from inside the hull: jump unit roar, wind, guns through the frame,
## impacts, alarms and radio squelch, plus the recorded jump-unit loops, canopy rattle and slide.
## The synth was a per-sample GDScript generator (the hottest GDScript in the game: 4-8 ms spikes in a
## barrage); it's baked now (CockpitBaked: tools/bake_cockpit_audio.py runs the same maths offline into
## audio/cockpit_baked, Godot's mixer plays it, per frame only volumes and pitches). This node works out the
## frame's state once (_inputs: the _f_* fields) for whichever plays it.
## --cockpit-synth=live: the old live synth (A/B, fallback); =both: both at once, the live one on its own bus
## (CockpitLive, the baked one on Cockpit), for matched A/B recordings (--mixrec records both buses).

const RATE := 22050.0
## Tests: --mutelayer=body,hard,synth,rattle,music + bus families laser,expl,guns,radio,engine
## mutes those layers (mix measurements).
static var MUTE: PackedStringArray = _mute_arg()
static var SYNTH_MODE := _synth_arg()  # "baked" (default), "live" or "both"


static func _synth_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cockpit-synth="):
			var m := a.substr(16)
			if m in ["live", "both", "baked"]:
				return m
	return "baked"


static func _mute_arg() -> PackedStringArray:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mutelayer="):
			return a.substr(12).split(",")
	return PackedStringArray()

var p: PilotMech
var lasers: LaserNet
var _pb: AudioStreamGeneratorPlayback
var _t := 0.0
var _lp1 := 0.0
var _lp2 := 0.0
var _brown := 0.0
var _hp_prev := 0.0
var _hp := 0.0
var _thumps: Array = []  # [freq, amp, decay, phase, noise]
var _squelch := 0.0
var _squelch_amp := 0.5
var _strike := 0.0
## Short system tones (HAF): [start s, length s, Hz] blips of a square wave.
const TONES := {"deny": [[0.0, 0.13, 310.0], [0.19, 0.13, 310.0]], "on": [[0.0, 0.09, 660.0], [0.12, 0.16, 990.0]],
	"auth": [[0.0, 0.08, 520.0], [0.11, 0.08, 660.0], [0.22, 0.14, 880.0]], "off": [[0.0, 0.09, 990.0], [0.12, 0.14, 660.0]]}
var _tone: Array = []
var _tone_t := -1.0
var _tone_amp := 0.3
var _beep_t := 0.0
var _whine := 0.0
var breach_alarm := false  # downed, the hull going (HatchCam): the fast warble on top of everything
var sd_alarm := false  # the self-destruct is counting down: a klaxon nobody could ignore
var _sd_ph := 0.0
var _breath_ph := 0.0
var _heart_ph := 0.0
var _bp := 0.0
var _bp2 := 0.0
# Wind roar: a band of noise whose pitch climbs with airspeed, gusting (buffet) when fast.
var _wl := 0.0
var _wb := 0.0
var _gust := 0.0
var _gust_prev := 0.0
# Recorded jump-unit roar: a dark body loop under any lit jets, a brighter hard-thrust loop
# faded in as they work harder, and one-shot kicks (Game.sfx) on ignition, dashes, climbs,
# boost and retro-burns. The synth roar stays underneath as sub-bass.
var _eng_body: AudioStreamPlayer
var _eng_hard: AudioStreamPlayer
var _eng_lvl := 0.0
## (More TSF-Lore sound, 2026-11-11: these two loops are only the low body under JetAudio's flight bed now: -7 / -5 before)
const BODY_DB := -14.0
const HARD_DB := -13.0
var _lit_prev := false
var _eng_hard_lvl := 0.0
var _ducking := false  # a radio line is playing: the engines step back
var _duck := 0.0
var _kick_seen := 0
var _kick_t := 0.0


## Godot's AudioStreamGeneratorPlayback keeps only a raw pointer to its AudioStreamGenerator, and
## after stop() the audio thread mixes it once more (its fade-out) before it lets it go. Freeing
## the generator along with this node let that last mix read freed memory: the intermittent access
## violation on the audio thread at quit (and a possible one leaving a mission). So a stopped
## player's generator is kept here until the audio thread has mixed again since (at least twice
## seen at quit; a couple of seconds' grace otherwise: under load it can lag well behind).
static var _retired: Array = []  # [AudioStreamGenerator, ticks_msec when stopped]
const RETIRE_HOLD_MS := 2000


func _exit_tree() -> void:
	if _prof_on and not _prof_us.is_empty():
		var v := _prof_us.duplicate()
		v.sort()
		var sum := 0
		for x in v:
			sum += x
		var q := func(f: float) -> float: return v[mini(int(f * v.size()), v.size() - 1)] / 1000.0
		LogBatch.out("COCKPITPROF %s: %d frames  mean %.3f ms  p50 %.3f  p99 %.3f  p99.9 %.3f  worst %.3f ms" % [SYNTH_MODE, v.size(),
			sum / 1000.0 / v.size(), q.call(0.5), q.call(0.99), q.call(0.999), v[-1] / 1000.0])
		for l in _prof_slow:
			LogBatch.out("COCKPITPROF slow frame " + l)
	if _pb != null:
		stop()
		_retired.append([stream, Time.get_ticks_msec()])
		_pb = null


## Drops the retired generators the audio thread can no longer touch. wait (the clean quit:
## Crash, once the scene's nodes are freed): waits until it has mixed twice more (each mix resets
## AudioServer.get_time_since_last_mix; at most 1 s), then drops them all.
static func release_retired(wait := false) -> void:
	if not wait:
		var now := Time.get_ticks_msec()
		_retired = _retired.filter(func(e): return now - int(e[1]) < RETIRE_HOLD_MS)
		return
	if _retired.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var mixes := 0
	var last := AudioServer.get_time_since_last_mix()
	while mixes < 2 and Time.get_ticks_msec() - t0 < 1000:
		OS.delay_msec(1)
		var since := AudioServer.get_time_since_last_mix()
		if since < last:
			mixes += 1
		last = since
	_retired = []


## The synth's level: the generator played at -4 dB (on Engine); the baked bus carries it as its fader, after a
## clipper at 0 dBFS where the generator clamped each sample to +-1 (a slam, stacked thumps: the same hard edge).
const SYNTH_DB := -4.0
var _bk: CockpitBaked  # (the baked synth: not in --cockpit-synth=live)
var _rng := RandomNumberGenerator.new()  # (the gusts when the live synth isn't drawing them from randf())


## Clamps to +-1 as the generator did (AudioEffectDistortion's CLIP at no drive: all but the top octave through it).
static func clipper() -> AudioEffect:
	var d := AudioEffectDistortion.new()
	d.mode = AudioEffectDistortion.MODE_CLIP
	d.drive = 0.0
	d.pre_gain = 0.0
	d.post_gain = 0.0
	d.keep_hf_hz = 20000.0
	return d


static func _synth_bus(bus_name: String, clip: bool) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Engine")
	AudioServer.set_bus_volume_db(i, -80.0 if MUTE.has("synth") else SYNTH_DB)
	if clip:
		AudioServer.add_bus_effect(i, clipper())


func _ready() -> void:
	release_retired()
	ExplosionAudio.ensure_buses()
	bus = "Engine"
	_rng.randomize()
	if SYNTH_MODE != "baked":
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = RATE
		gen.buffer_length = 0.12
		stream = gen
		if SYNTH_MODE == "both":
			_synth_bus("CockpitLive", false)
			bus = "CockpitLive"
			volume_db = 0.0
		else:
			volume_db = -80.0 if MUTE.has("synth") else SYNTH_DB
			bus = "Engine"  # (into World: dips under a huge blast)
		play()
		_pb = get_stream_playback()
	if SYNTH_MODE != "live":
		_synth_bus("Cockpit", true)
		_bk = CockpitBaked.new()
		add_child(_bk)
		_bk.setup("Cockpit")
	_eng_body = _loop_player("res://audio/sfx/jet_body.ogg")
	_eng_hard = _loop_player("res://audio/sfx/jet_hard.ogg")
	_rattle = _loop_player("res://audio/sfx/canopy_rattle_loop.ogg")  # loose panels at speed
	for pl in [_eng_body, _eng_hard]:  # (started now, paused: _engine only pauses and resumes them)
		if pl.stream != null:
			pl.play()
			pl.stream_paused = true
	Sfx.loop_prime(_rattle, 3.0)  # (started at its random point now, paused: Sfx.loop_on)
	_skid_dirt = _skid_loop("res://audio/sfx/skid_dirt_loop.wav")  # (loaded now: not in the first frame's audio)
	_skid_hard = _skid_loop("res://audio/sfx/skid_hard_loop.wav")
	if Game.sfx:
		for k in ["jet_burst", "jet_retro"]:
			Game.sfx.has(k)  # (the kicks' takes loaded now, not in the frame of the first kick: 1.3-1.5 ms)


var _rattle: AudioStreamPlayer
var _rattle_lvl := 0.0
const REFILL_AHEAD := 0.03  # (s) the refill cap's margin over two usual frames (_process)
var _frame_avg := 1.0 / 60.0  # (s) the usual frame, real time (a slow average: a stall barely moves it)
var _last_us := 0
var _buf := PackedVector2Array()  # (one frame's samples, pushed in one go)
var _wh := PackedFloat64Array()  # (its white noise)
var _ts := PackedFloat64Array()  # (its thumps, summed)


func _loop_player(path: String) -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		var st: AudioStream = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		pl.stream = st
	pl.volume_db = -80.0
	pl.bus = "Engine"
	add_child(pl)
	return pl


## Radio.line_started / line_ended: duck the engines ~5 dB under a voice.
static var radio_duck := false  # (JetAudio's dash layers step back too)
func duck(on: bool) -> void:
	_ducking = on
	radio_duck = on


## A wingmate's shot nearby (GunAudio, 0..1): the engines, wind and rattle dip a few dB for a
## moment, so the crack gets through (and doesn't just push everything into the limiter).
const WING_DUCK_DB := 3.0
var _wing_duck := 0.0


func wing_shot(amount: float) -> void:
	_wing_duck = maxf(_wing_duck, amount)


func _engine(delta: float, alive: bool, in_mech: bool) -> void:
	var lit := alive and in_mech and not p.downed and not p.jump_lost and (p.noe or p.hover or (p.jets_lit and not p.grounded) or p.boosting)
	var thr := clampf(p.throttle, 0.0, 1.3) if lit else 0.0
	var b := p.burst if lit else 0.0
	var body := (0.55 + 0.45 * minf(thr, 1.0) + b * 0.35) if lit else 0.0
	var hard := clampf((thr - 0.45) / 0.45, 0.0, 1.0) + b * 0.8 + (0.35 if p.boosting else 0.0) + p.strain * 0.5 if lit else 0.0
	var sag := p.strain * 0.07 if lit else 0.0  # labouring under a load: the note sags as they strain
	_eng_lvl = lerpf(_eng_lvl, body, 1.0 - exp(-10.0 * delta))
	_eng_hard_lvl = lerpf(_eng_hard_lvl, minf(hard, 1.4), 1.0 - exp(-(16.0 if hard > _eng_hard_lvl else 5.0) * delta))
	_duck = move_toward(_duck, 1.0 if _ducking else 0.0, delta * 5.0)
	_wing_duck = move_toward(_wing_duck, 0.0, delta * 7.0)  # ~0.15 s release
	var duck_db := -5.0 * _duck - WING_DUCK_DB * _wing_duck
	var jet: JetAudio = Game.sfx.jet if Game.sfx != null else null
	var was_lit := _lit_prev
	_lit_prev = lit
	if jet != null:  # (More TSF-Lore sound: the flight bed's roar, whine and hull over every lit mode, JetAudio.bed)
		jet.bed(delta, lit, thr, lit and p.boosting, b, lit and p.haf, p.strain if lit else 0.0, p.vel.length() if lit else 0.0,
			p.hd_phase != HardDash.PHASE_NONE)
	if _eng_body.stream != null:
		# (paused and resumed, never stopped and restarted: an Ogg's play() from the top was 1.1-1.4 ms in the
		# frame the jets lit again)
		if _eng_lvl < 0.01:
			if _eng_body.playing and not _eng_body.stream_paused:
				_eng_body.stream_paused = true
				_eng_hard.stream_paused = true
		else:
			if not _eng_body.playing or _eng_body.stream_paused:
				_eng_body.stream_paused = false
				if not _eng_body.playing:
					_eng_body.play()
				if _eng_hard.stream != null:
					_eng_hard.stream_paused = false
					if not _eng_hard.playing:
						_eng_hard.play()
			_eng_body.volume_db = BODY_DB + duck_db + linear_to_db(_eng_lvl)
			_eng_body.pitch_scale = 0.9 + 0.1 * thr + 0.05 * b - sag
			_eng_hard.volume_db = HARD_DB + duck_db + linear_to_db(maxf(_eng_hard_lvl, 0.0001))
			_eng_hard.pitch_scale = 0.94 + 0.12 * thr + 0.06 * b - sag
			if MUTE.has("body"):
				_eng_body.volume_db = -80.0
			if MUTE.has("hard"):
				_eng_hard.volume_db = -80.0
	# Canopy rattle: a recorded loop of loose panels and brackets, from brisk speeds up, louder
	# flat out and on boost, a touch higher pitched the faster you go.
	if _rattle.stream != null:
		var spd := p.vel.length() if p.alive and in_mech else 0.0
		var want := clampf((spd - 55.0) / 150.0, 0.0, 1.0) * (1.25 if p.boosting else 1.0) + p.scraping * 0.6
		_rattle_lvl = lerpf(_rattle_lvl, minf(want, 1.3), 1.0 - exp(-4.0 * delta))
		if _rattle_lvl < 0.02:
			Sfx.loop_off(_rattle)
		else:
			Sfx.loop_on(_rattle, 3.0)
			_rattle.volume_db = -16.0 + duck_db + linear_to_db(_rattle_lvl)
			_rattle.pitch_scale = 0.95 + 0.12 * clampf(spd / 220.0, 0.0, 1.0)
			if MUTE.has("rattle"):
				_rattle.volume_db = -80.0
	_skid(delta, alive and in_mech, duck_db)
	_kick_t -= delta
	if p.kick_n != _kick_seen:
		_kick_seen = p.kick_n
		if lit and _kick_t <= 0.0 and Game.sfx:
			_kick_t = 0.3
			Game.sfx.play("jet_retro" if p.kick_kind == 1 else "jet_burst", -3.0 + duck_db * 0.5, 0.06)
			if jet != null and was_lit and p.hd_phase == HardDash.PHASE_NONE:  # (not the lighting itself: jet_light)
				jet.bed_kick(p.kick_kind, 0.0)


## THE SLIDE (the Developer's playtest 2026-10-19, note #13: "maybe include a SFX when you are sliding"): the
## landing slide on the legs (PilotMech.skidding: faster than a run, braced, the feet ploughing) heard as a
## looping scrape (ElevenLabs SFX: skid_dirt_loop, steel feet ploughing earth and gravel; skid_hard_loop, steel
## grinding on asphalt and concrete), louder and higher the faster it's sliding, crossfaded by the ground under
## it (Terrain.ground_kind, read 4 times a second), plus a low grind in the synth (scrape) and skid_k for the
## seat's rumble (Cockpit). Two players made up front; nothing per frame but their levels.
const SKID_DB := -3.0  # at a full slide (~30 m/s over a run): the loops -20.5 (earth) / -17.3 (paved) LUFS
const SKID_SPAN := 30.0  # m/s over the run speed for the slide at full
var skid_k := 0.0  # 0..1, eased: how hard it's sliding (Cockpit's rumble reads it)
var _skid_dirt: AudioStreamPlayer
var _skid_hard: AudioStreamPlayer
var _skid_hard_k := 0.0  # 0 earth .. 1 paved
var _skid_ground_t := 0.0
var _skid_want_hard := 0.0


func _skid_loop(path: String) -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStreamWAV
		if st != null:
			st = st.duplicate() as AudioStreamWAV
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
			pl.stream = st
	pl.volume_db = -80.0
	pl.bus = "World"  # (not Engine: its EQ scoops the grit out)
	add_child(pl)
	return pl


func _skid(delta: float, live: bool, duck_db: float) -> void:
	if _skid_dirt == null:
		_skid_dirt = _skid_loop("res://audio/sfx/skid_dirt_loop.wav")
		_skid_hard = _skid_loop("res://audio/sfx/skid_hard_loop.wav")
	var want := 0.0
	if p.scooter != null and p.alive and p.grounded:
		# The WEEV's little tyre uses the same surface mix at a much lower level.
		want = absf(p.scooter.slide) * 0.35
	elif live and p.skidding and p.grounded:
		want = clampf((Vector2(p.vel.x, p.vel.z).length() - PilotMech.RUN_SPEED) / SKID_SPAN, 0.25, 1.0)
	skid_k = lerpf(skid_k, want, 1.0 - exp(-(12.0 if want > skid_k else 4.0) * delta))
	_skid_ground_t -= delta
	if want > 0.0 and _skid_ground_t <= 0.0:
		_skid_ground_t = 0.25
		_skid_want_hard = 1.0 if Terrain.ground_kind(p.pos.x, p.pos.z) == "asphalt" else 0.0
	_skid_hard_k = move_toward(_skid_hard_k, _skid_want_hard, delta * 3.0)
	for i in 2:
		var pl := _skid_dirt if i == 0 else _skid_hard
		if pl.stream == null:
			continue
		var share := (1.0 - _skid_hard_k) if i == 0 else _skid_hard_k
		var lvl := skid_k * sqrt(share)
		if lvl < 0.01:
			if pl.playing:
				pl.stop()
			continue
		if not pl.playing:
			pl.play(randf() * 3.0)
		pl.volume_db = SKID_DB + duck_db * 0.5 + linear_to_db(lvl)
		pl.pitch_scale = 0.85 + 0.3 * skid_k
	if _skid_log and skid_k > 0.01 and snappedf(want, 0.1) != _skid_logged:
		_skid_logged = snappedf(want, 0.1)
		LogBatch.out("SKID %.0f km/h  k %.2f  %s %.0f%%  loops %.1f / %.1f dB" % [Vector2(p.vel.x, p.vel.z).length() * 3.6, skid_k,
			"paved" if _skid_want_hard > 0.5 else "earth", 100.0 * _skid_hard_k, _skid_dirt.volume_db, _skid_hard.volume_db])


var _skid_log := "--skidlog" in OS.get_cmdline_user_args()  # tests: the slide's level as it changes
var _skid_logged := -1.0


## EFFECTS & ANIMATION (CPU) LOW: at most this many thumps ringing at once (the synth's per-sample loop is the cost:
## perf audit 2026-10-20/21, engine_audio); a new one drops the quietest. 0: no cap (the other settings: as ever).
static var thump_cap := 0


func _add_thump(th: Array) -> void:
	if thump_cap > 0 and _thumps.size() >= thump_cap:
		var qi := 0
		for i in _thumps.size():
			if float(_thumps[i][1]) < float(_thumps[qi][1]):
				qi = i
		if float(_thumps[qi][1]) >= float(th[1]):
			return  # (quieter than everything ringing: not heard under them)
		_thumps.remove_at(qi)
	_thumps.append(th)


func thump(strength: float) -> void:
	if _pb != null:
		_add_thump([45.0 + randf() * 20.0, clampf(strength, 0.0, 1.0) * 0.9, 9.0, 0.0, 0.6])
	if _bk != null:
		_bk.thump(strength)


## A big blast's shockwave reaching the machine: a deep, slow sub-bass swell through the frame
## and a noisy slam on top (the recorded boom carries the rest).
func boom(strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	if _pb != null:
		_add_thump([30.0 + randf() * 8.0, s * 0.85, 1.6, 0.0, 0.15])
		_add_thump([55.0 + randf() * 15.0, s * 0.6, 7.0, 0.0, 0.7])
	if _bk != null:
		_bk.boom(s)


## Each shot thumps through the hull: a low body hit under the recorded bark.
func gun(cal: float) -> void:
	# Only felt from the seat: in the chase view the gun is heard from outside (RifleFx.inside).
	if Game.weapons != null and Game.weapons.fx != null and not Game.weapons.fx.inside:
		return
	# (The 36 mm guns fire fast enough that the thumps overlap into a rumble: lighter each.)
	if cal < 1.5:
		pass  # (36 mm: the round's own take carries the kick now (tools/make_autocannon.py); a synth thump per
		# round under it read as a second, muffled gun (the Developer 2026-10-16))
	else:
		if _pb != null:
			_add_thump([48.0 / cal + 22.0, 0.32 * minf(cal, 2.0), 16.0 / cal, 0.0, 0.35])
		if _bk != null:
			_bk.gun(cal)


## A new radio line: just a soft key-up click now (the old 0.12 s of noise grated).
func squelch() -> void:
	_squelch = 0.018
	_squelch_amp = 0.12
	if _bk != null:
		_bk.squelch(0.12, false)


## The radio drops out: a hard burst of static where a voice just was.
func static_burst() -> void:
	_squelch = 0.45
	_squelch_amp = 0.5
	if _bk != null:
		_bk.squelch(0.5, true)


func strike() -> void:
	_strike = 1.0
	if _bk != null:
		_bk.strike()


## A system tone: "deny" (two flat low blips), "on", "off", "auth".
func tone(kind: String) -> void:
	_tone = TONES.get(kind, [])
	_tone_t = 0.0
	_tone_amp = 0.5 if kind == "deny" else 0.3
	if _bk != null:
		_bk.tone(kind, _tone_amp)


func _tone_sample(dt: float) -> float:
	_tone_t += dt
	var out := 0.0
	var last := 0.0
	for b in _tone:
		last = maxf(last, float(b[0]) + float(b[1]))
		if _tone_t >= float(b[0]) and _tone_t < float(b[0]) + float(b[1]):
			out = signf(sin(_t * TAU * float(b[2]))) * _tone_amp
	if _tone_t > last:
		_tone_t = -1.0
	return out


func _process(delta: float) -> void:
	if not MUTE.is_empty():  # tests: also whole bus families (laser, expl, guns, radio)
		for i in AudioServer.bus_count:
			var bn := AudioServer.get_bus_name(i).to_lower()
			for m in MUTE:
				if m in ["laser", "expl", "guns", "radio", "engine"] and bn.begins_with(m):
					AudioServer.set_bus_mute(i, true)
	if p == null or (_pb == null and _bk == null):
		return
	var t_prof := Hitch.t()
	var t_us := Time.get_ticks_usec() if _prof_on else 0
	var alive := p.alive
	var in_mech := p.phase == "mech"
	_engine(delta, alive, in_mech)
	var t1 := Hitch.t()
	var t1_us := Time.get_ticks_usec() if _prof_on else 0
	Hitch.lap("engine_audio.loops", t_prof)  # (the recorded jet loops, rattle and slide)
	_inputs(delta, alive, in_mech)
	var t2 := Hitch.t()
	var t2_us := Time.get_ticks_usec() if _prof_on else 0
	Hitch.lap("engine_audio.state", t1)
	if _bk != null:
		_bk.update(self, delta)
	if _pb != null:
		_synth(delta)
	Hitch.lap("engine_audio.synth", t2)  # (baked: volumes and pitches; live: the samples)
	Hitch.lap("engine_audio", t_prof)
	if _prof_on and Hitch.mission_t > 6.0:  # (past the load's first seconds, as --cpuprof)
		var now := Time.get_ticks_usec()
		_prof_us.append(now - t_us)
		if now - t_us > 700:
			_prof_slow.append("%.2f s: loops %.2f state %.2f synth %.2f ms" % [Hitch.mission_t, (t1_us - t_us) / 1000.0,
				(t2_us - t1_us) / 1000.0, (now - t2_us) / 1000.0])
	if _cockpit_log:
		_log_t -= delta
		if _log_t <= 0.0:
			_log_t = 0.25
			LogBatch.out("COCKPITSYN %.2f thr %.2f roar %.3f cut %.3f wind %.3f whistle %.3f fc %.0f buffet %.2f gust %+.2f scrape %.2f lvl %d bomb %.2f charge %.2f strike %.2f thumps %d foot %s bpm %.0f" % [
				Time.get_ticks_msec() / 1000.0, _f_thr, _f_roar_amp, _f_cutoff, _f_wind_amp, _f_whistle_amp, _f_roar_fc, _f_buffet, _gust,
				_f_scrape, _f_level, _f_bomb, _f_charge, _strike if _pb != null else _bk._strike, _thumps.size() if _pb != null else _bk.voices(),
				_f_foot, _f_bpm])


var _cockpit_log := "--cockpitlog" in OS.get_cmdline_user_args()  # tests: the synth's frame state 4 times a second
## Tests (--cockpitprof): every frame's cockpit audio (engine_audio) time from 6 s in, its mean, percentiles and worst
## printed at exit (COCKPITPROF): a worst alone is mostly the machine on a busy PC, the 99.9th percentile isn't.
var _prof_on := "--cockpitprof" in OS.get_cmdline_user_args()
var _prof_us := PackedInt32Array()
var _prof_slow := PackedStringArray()  # (the frames over 0.7 ms, by part)
var _log_t := 0.0


## The frame's state, worked out once for the synth (baked or live): what it reads per sample.
var _f_thr := 0.0
var _f_roar_amp := 0.0
var _f_cutoff := 0.02
var _f_wd := 1.0
var _f_wind_amp := 0.0
var _f_roar_fc := 220.0
var _f_whistle_amp := 0.0
var _f_buffet := 0.0
var _f_scrape := 0.0
var _f_level := 0
var _f_foot := false
var _f_bpm := 70.0
var _f_breath_rate := 0.3
var _f_bomb := 0.0
var _f_charge := 0.0
var _f_hide := false
var _f_dead_air := false


func _inputs(delta: float, alive: bool, in_mech: bool) -> void:
	var speed := Vector2(p.vel.x, p.vel.z).length()
	var thr := p.throttle if alive and in_mech else 0.0
	var surge := p.burst if alive and in_mech else 0.0  # ignition, retro-brake, catch burn
	var sub := 0.35 if _eng_body.stream != null else 1.0  # under the recording: the sub-bass layer (2026-11-16: 0.6, the synth's hiss read as a hairdryer under the new jet roar)
	sub *= db_to_linear(-WING_DUCK_DB * _wing_duck)  # (the roar dips under a wingmate's shot)
	_f_thr = thr
	_f_roar_amp = (0.08 + thr * 0.42 + surge * 0.3) * sub if alive and in_mech else 0.0
	_f_cutoff = 0.02 + thr * 0.12 + surge * 0.1
	var wd := db_to_linear(-WING_DUCK_DB * _wing_duck)
	_f_wd = wd
	_f_wind_amp = clampf(speed / 200.0, 0.0, 1.2) ** 2 * 0.11 * wd if alive and in_mech else 0.0  # (2026-11-16: 0.22, the synth's wind hiss over the jet roar read as a hairdryer)
	var air := p.vel.length() if alive and in_mech else 0.0
	var fast := clampf((air - 140.0) / 80.0, 0.0, 1.0)
	_f_roar_fc = clampf(220.0 + air * 7.0, 220.0, 1900.0)
	_f_whistle_amp = clampf(air / 220.0, 0.0, 1.15) ** 2 * (0.05 + (0.02 if p.boosting else 0.0)) * wd  # (2026-11-16: 0.16 / 0.06, about 10 dB down: the band-passed whistle was the "hairdryer", the Developer)
	# Buffet: the airflow gusting over the hull, felt as the roar surging; canopy rattle on top. (The live synth
	# drew it from randf(), as it always had; the baked one from its own generator: the game's sequence untouched.)
	_gust_prev = _gust
	_gust = clampf(_gust * 0.9 + (randf_range(-1.0, 1.0) if _pb != null else _rng.randf_range(-1.0, 1.0)) * 0.35, -1.0, 1.0)
	_f_buffet = fast * (0.55 if p.boosting else 0.35)
	# (Canopy rattle is a recorded loop now: see _rattle.)
	_f_scrape = (p.scraping * 0.35 + skid_k * 0.12) if alive and in_mech else 0.0  # (+ the landing slide's grind: note #13)
	# The laser alarm (LaserNet.alarm(), the HUD box's own answer): 1 caution, 2 warning, 3 over the
	# ceiling but every line BLOCKED (the warble slower and a little lower), 4 over it and EXPOSED.
	var level: int = maxi(lasers.alarm(), 2 if breach_alarm else 0) if alive else 0
	if level >= 3:
		# (the warble's rate eases between the two: no stutter if the answer changes on a ridge line)
		var want := 1.0 if level == 4 else WARBLE_BLOCKED
		_warble_k = lerpf(_warble_k, want, 1.0 - exp(-12.0 * delta)) if _warble_on else want
	_warble_on = level >= 3
	if level != _beep_state:
		if _beep_log:
			LogBatch.out("LASERBEEP %.2f %s -> %s" % [lasers.now,  # (game seconds)
				 BEEP_NAMES[clampi(_beep_state, 0, 4)], BEEP_NAMES[clampi(level, 0, 4)]])
		_beep_state = level
	_f_level = level
	# Out of the machine: your own breathing and heartbeat, faster the closer they get.
	var lr = Game.last_resort
	_f_foot = alive and not in_mech and lr != null
	_f_bpm = lr.heart if _f_foot else 70.0
	_f_breath_rate = clampf((_f_bpm - 60.0) / 140.0, 0.0, 1.0) * 0.9 + 0.3 + (0.35 if p.boosting else 0.0)
	_f_bomb = Game.bombing.intensity if Game.bombing else 0.0
	_f_charge = lasers.charge if alive else 0.0
	_f_hide = Game.hide_laser_charge
	_f_dead_air = not alive and in_mech


## The live synth (--cockpit-synth=live / both): the frame's samples, one by one, into the generator.
func _synth(_delta: float) -> void:
	var n := _pb.get_frames_available()
	# After a stall (a load, a long frame) the mixer has drained the whole buffer (up to 4096 samples) and the
	# synth used to refill all of it in one frame: 10-12 ms of GDScript, more with a firefight's thumps ringing,
	# a second hitch right behind the first. Refill at most what keeps the next frames fed (twice the usual
	# frame's samples plus 30 ms; it tops up over the next frames). Steady play never reaches the cap (a frame
	# asks for one frame's samples), so the sound is the same. Real time, not delta (time_scale).
	var now_us := Time.get_ticks_usec()
	if _last_us > 0:
		_frame_avg = lerpf(_frame_avg, minf((now_us - _last_us) / 1e6, 0.1), 0.05)
	_last_us = now_us
	n = mini(n, int(RATE * (REFILL_AHEAD + 2.0 * _frame_avg)))
	var thr := _f_thr
	var roar_amp := _f_roar_amp
	var cutoff := _f_cutoff
	var wind_amp := _f_wind_amp
	var wf := 2.0 * sin(PI * _f_roar_fc / RATE)
	var whistle_amp := _f_whistle_amp
	var buffet := _f_buffet
	var scrape := _f_scrape
	var level := _f_level
	var dt := 1.0 / RATE
	var foot := _f_foot
	var bpm := _f_bpm
	var breath_rate := _f_breath_rate
	# The per-sample loop is the hottest GDScript in the game (22050 a second, and a whole buffer's
	# worth at once whenever the mixer drains it): the filter state lives in locals for the loop
	# (written back after it), everything fixed for the frame is read once, and the block goes out
	# in one push_buffer. The thumps (one per 36 mm round: ten or more ring at once in a firefight,
	# and they were most of the cost) are summed thump by thump over the block first, from packed
	# arrays. The noise is drawn first too: the same randf() calls in the same order, so the game's
	# random sequence is untouched; the samples are the same as before bar float rounding in the
	# order the thumps are added.
	var t := _t
	var brown := _brown
	var lp1 := _lp1
	var lp2 := _lp2
	var hp := _hp
	var hp_prev := _hp_prev
	var wl := _wl
	var wb := _wb
	var f38 := 38.0 + thr * 30.0
	var whistle := whistle_amp > 0.0005
	var nf := maxf(n, 1.0)
	var gp := _gust_prev
	var gn := _gust
	var bomb := _f_bomb
	var charge := _f_charge
	var hide := _f_hide
	if level == 0:
		_beep_t = 0.0  # (what _alarm(0) does each sample)
	var dead_air := _f_dead_air
	if _buf.size() != n:
		_buf.resize(n)
		_wh.resize(n)
		_ts.resize(n)
	var wh := _wh  # (locals: no copy-on-write; the members keep the storage between frames)
	_wh = PackedFloat64Array()
	for i in n:
		wh[i] = randf() * 2.0 - 1.0
	var ts := _ts
	_ts = PackedFloat64Array()
	var thumped := not foot and not _thumps.is_empty()  # (on foot the heartbeat adds thumps mid-block: summed inline)
	if thumped:
		ts.fill(0.0)
		for k in range(_thumps.size() - 1, -1, -1):
			var th: Array = _thumps[k]
			var step: float = dt * th[0] * TAU
			var ph: float = th[3]
			var amp: float = th[1]
			var mul: float = 1.0 - th[2] * dt
			var nz: float = th[4]
			var tone: float = 1.0 - nz
			var gone := false
			for i in n:
				ph += step
				ts[i] += (sin(ph) * tone + wh[i] * nz) * amp
				amp *= mul
				if amp < 0.003:
					gone = true
					break
			if gone:
				_thumps.remove_at(k)
			else:
				th[3] = ph
				th[1] = amp
	for i in n:
		t += dt
		var white := wh[i]
		brown = clampf(brown * 0.995 + white * 0.04, -1.0, 1.0)
		lp1 += (white - lp1) * cutoff
		lp2 += (lp1 - lp2) * cutoff
		var roar := (lp2 * 2.6 + brown * 0.8) * roar_amp
		if thr != 0.0:
			roar += sin(t * TAU * f38) * 0.1 * thr
		hp = 0.97 * (hp + white - hp_prev)
		hp_prev = white
		var wind := (hp * 0.25 + lp1 * 0.6) * wind_amp
		if whistle:
			wl += wf * wb  # state-variable band-pass on the white noise
			wb += wf * (white - wl - 0.7 * wb)
			var g := lerpf(gp, gn, float(i) / nf)
			wind += wb * whistle_amp * (1.0 + g * buffet)
			wind *= 1.0 + g * buffet * 0.6
		var s := roar + wind
		if scrape != 0.0:
			s = s + white * scrape * 0.5 + brown * scrape
		if thumped:
			s += ts[i]
		elif foot and not _thumps.is_empty():
			for k in range(_thumps.size() - 1, -1, -1):
				var th: Array = _thumps[k]
				th[3] += dt * th[0] * TAU
				s += (sin(th[3]) * (1.0 - th[4]) + white * th[4]) * th[1]
				th[1] *= 1.0 - th[2] * dt
				if th[1] < 0.003:
					_thumps.remove_at(k)
		if _squelch > 0.0:
			_squelch -= dt
			s += hp * _squelch_amp
		if _strike > 0.0:
			s += white * _strike * 1.2 + brown * _strike
			_strike = maxf(_strike - dt * 0.6, 0.0)
		if dead_air and _strike <= 0.05:
			s += white * 0.05  # dead air
		if level != 0:
			_t = t
			s += _alarm(level, dt) * 0.22
		if _tone_t >= 0.0:
			_t = t
			s += _tone_sample(dt) * 0.22
		if sd_alarm:
			# Two-tone klaxon, harsh square wave.
			_sd_ph += dt
			var fq := 620.0 if fmod(_sd_ph, 0.5) < 0.25 else 880.0
			s += signf(sin(t * TAU * fq)) * 0.16
		if foot:
			_breath_ph += dt * breath_rate
			var bph := fmod(_breath_ph, 1.0)
			var env := sin(bph * PI) ** 2 * (0.9 if bph < 0.45 else 0.6)  # in, then out
			_bp += (white - _bp) * 0.25
			_bp2 += (_bp - _bp2) * 0.25
			s += (_bp - _bp2) * env * (0.35 + 0.35 * clampf((bpm - 90.0) / 90.0, 0.0, 1.0))
			var prev := _heart_ph
			_heart_ph += dt * bpm / 60.0
			if floor(_heart_ph) != floor(prev):
				_thumps.append([52.0, 0.55, 14.0, 0.0, 0.1])
			elif floor(_heart_ph - 0.18) != floor(prev - 0.18):
				_thumps.append([46.0, 0.35, 16.0, 0.0, 0.1])  # lub-dub
		if bomb > 0.0:
			s += (brown * 1.6 + lp2 * 2.0) * bomb * 0.55  # the ground itself roaring
		if charge > 0.0:
			if hide:
				# Story missions: a wavering tone that never tells you how close the shot is.
				_whine += dt * TAU * (1150.0 + 260.0 * sin(t * 9.0) + 140.0 * sin(t * 2.3))
				s += sin(_whine) * 0.13 * minf(charge * 12.0, 1.0)
			else:
				# The charge-up whine climbing toward the shot.
				_whine += dt * TAU * (300.0 + 2200.0 * charge * charge)
				s += sin(_whine) * 0.18 * charge
		s = clampf(s, -1.0, 1.0)
		_buf[i] = Vector2(s, s)
	_t = t
	_brown = brown
	_lp1 = lp1
	_lp2 = lp2
	_hp = hp
	_hp_prev = hp_prev
	_wl = wl
	_wb = wb
	_wh = wh
	_ts = ts
	if n > 0:
		_pb.push_buffer(_buf)


## The exposed warble: 1500 / 1100 Hz, a 0.12 s cycle. Blocked (LOS BLOCKED): the same warble at
## WARBLE_BLOCKED of its rate (0.18 s) and WARBLE_BLOCKED_PITCH of its pitch: not safe, not AS in danger.
const WARBLE_PERIOD := 0.12
const WARBLE_BLOCKED := 0.65
const WARBLE_BLOCKED_PITCH := 0.85
const BEEP_NAMES := ["off", "caution", "warning", "blocked", "exposed"]
var _warble_k := 1.0  # 1 exposed .. WARBLE_BLOCKED blocked (eased)
var _warble_on := false
var _warble_ph := 0.0
var _osc_ph := 0.0
var _beep_state := 0
var _beep_log := "--beeplog" in OS.get_cmdline_user_args() or "--masklog" in OS.get_cmdline_user_args()


func _alarm(level: int, dt: float) -> float:
	if level == 0:
		_beep_t = 0.0
		return 0.0
	_beep_t += dt
	match level:
		1:
			return signf(sin(_t * TAU * 880.0)) * 0.6 if fmod(_beep_t, 0.7) < 0.09 else 0.0
		2:
			return signf(sin(_t * TAU * 1250.0)) if fmod(_beep_t, 0.22) < 0.11 else 0.0
		_:
			# One phase for the cycle and one for the tone, both carried on as the rate eases: no click.
			_warble_ph = fmod(_warble_ph + dt * _warble_k / WARBLE_PERIOD, 1.0)
			var pitch := lerpf(WARBLE_BLOCKED_PITCH, 1.0, (_warble_k - WARBLE_BLOCKED) / (1.0 - WARBLE_BLOCKED))
			var f := (1500.0 if _warble_ph < 0.5 else 1100.0) * pitch
			_osc_ph = fmod(_osc_ph + dt * f, 1.0)
			return 1.0 if _osc_ph < 0.5 else -1.0
