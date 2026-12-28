class_name JetAudio
extends Node
## THE JET LAYERS (the Developer 2026-11-11: "for that jump and the alt dash especially ... some more 'jet engine' flying
## type sound effects"): recorded jet-engine layers over the hard dash's and the BIG JUMP's existing kicks (jet_burst /
## jet_retro, jump_push, the plant's stomp), our own ElevenLabs takes (tools/jet_sfx.py: audio/sfx/jet_*), heard:
##   the pilot's own (own / release): on the JetOwn bus. From the seat (GunAudio.inside) muffled and felt, the highs off
##     (SEAT_LP) and the low end up; outside (chase view, on foot) full and bright, OUTSIDE_DB up.
##   another machine's (other / other_release: a wingman, a co-op pilot): one of FAR_N voices, each its own bus (low-pass +
##     panner, as GunAudio's), tracked every frame from the machine (its pos / vel): the distance fade, the air taking the
##     highs off with distance, the pan round the pilot's head and a Doppler pitch from the closing speed, so a wingman's
##     dash past reads as a jet going by.
## A layer can be HELD: the burn's roar runs as long as the burn does (a take longer than any burn), and release() fades it
## out at the brake, so it never plays on past the retro. Everything steps back under a radio line (CockpitAudio.radio_duck).
## Players and buses are made once (Sfx's child); per frame only levels, pitches, pans and cutoffs.
##
## MORE TSF-LORE SOUND (the Developer 2026-11-11: "the other modes e.g. noe need similar SFX, a general re-work"): THE
## FLIGHT BED, under every mode the units are lit in (NOE, HAF, jump mode, hover, a jump's burn), bed() from CockpitAudio
## each frame. Three loops (tools/jet_sfx.py LOOPS), paused, never restarted:
##   jet_bed_roar  the torch roar and its tight low rumble: its level is the flame (fast in, a quick cut), its pitch rises
##                 with throttle, boost and airspeed.
##   jet_bed_air   the fighter-jet swoosh of the air over the airframe (the Developer 2026-11-13: "a more 'fighter jet
##                 flying swoosh' type noise for general flight"; it was the turbine's whistle, jet_bed_whine), on its own
##                 bus (WHINE_BUS, keeps its top from the seat): its level is the RPM and the airspeed (half at a hover),
##                 quick up, slow to run down; its pitch rises with both.
##   jet_bed_turbine the turbine's metallic scream (the Developer 2026-11-16: "the reactive whine of a turbine constantly
##                 spinning up and down"), on WHINE_BUS: its pitch and level the RPM, quick to spool up, slow to run down.
##   jet_bed_seat  the engines through the airframe, from the seat only.
## The units lighting play jet_light, cutting out of the air jet_cut; a kick in flight (a mode switch, boost, a climb)
## a swoosh (jet_swoosh), a retro kick a retro blast (bed_kick). Other machines (wingmen, co-op pilots) flying with their units
## lit: the BED_FAR_N nearest each get one voice (jet_bed_far, roar and air in one loop) with the far voices' distance
## fade, air, pan and Doppler, its pitch and level from their throttle.

const OWN_BUS := "JetOwn"
const OWN_VOICES := 8
const FAR_N := 4
const SEAT_LP := 3200.0  # Hz: through the hull (2026-11-16: 1700 as Sfx.HULL_LP took the jet's crackle off: only hiss reached the seat)
const SEAT_LOW_DB := 4.0  # the frame's weight: the low end felt in the seat
const OUTSIDE_DB := 4.0  # (the layers matched to the kicks: the dash outside, new and old each about -11 LUFS in the reel)
const SEAT_DB := 4.0  # (the hull takes the top off: made up so the muffled roar still sits with the kicks)
const DUCK_DB := -5.0  # under a radio line (as the engines: CockpitAudio.duck)
const FALLOFF := 90.0  # m over which another machine's jets lose their first ~6 dB (they carry: Sfx's default is 60)
const FAR_HALF := 600.0  # m over which the outside low-pass cutoff halves (GunAudio.FAR_HALF 700)
const SPEED_OF_SOUND := 343.0
const DOPPLER_MIN := 0.7
const DOPPLER_MAX := 1.45
const WHINE_BUS := "JetWhine"
const WHINE_SEAT_LP := 4200.0  # Hz: the whine from the seat keeps its 3-6 kHz (the hull rings with it)
const WHINE_SEAT_DB := 0.0  # (over the seat's level: the turbine note carried by the frame, over the wind)
const BED_ROAR_DB := -10.5  # (each loop at -14 LUFS; then the bus's SEAT_DB / OUTSIDE_DB)
const BED_AIR_DB := -15.0  # (2026-11-16: -9, the hiss under the new jet roar read as a hairdryer)
const BED_TURB_DB := -11.0
## THE FLY-BY (the Developer 2026-11-16: "cheat with that distinctive doppler overhead sound of an aircraft wooshing by"):
## a wingmate's / co-op pilot's machine with its units lit, passing fast (closing over FLYBY_MIN_V) within FLYBY_MISS of
## the pilot: jet_flyby (its own approach, roar and Doppler drop baked in: no Doppler added) from that machine, started
## FLYBY_LEAD s before the closest point so its peak lands there; FLYBY_GAP s before the same machine again.
const FLYBY_DB := 4.0
const FLYBY_MIN_V := 45.0  # m/s (162 km/h) relative
const FLYBY_MISS := 70.0  # m
const FLYBY_LEAD := Vector2(0.5, 0.9)  # s before the closest point: the takes peak 0.6-0.9 s in
const FLYBY_GAP := 5.0  # s
const BED_SEAT_DB := -9.5
const BED_FAR_DB := 1.0
const BED_FAR_N := 3
const BED_FAR_RANGE := 1500.0  # m: further, a machine's flight bed isn't given a voice
const LIGHT_DB := -3.0
const CUT_DB := -4.0

var _takes_cache := {}  # sound -> Array[AudioStream]
var _own: Array[AudioStreamPlayer] = []
var _own_next := 0
var _own_fade := PackedFloat32Array()  # dB/s a voice is fading out at (0: not fading)
var _held := PackedByteArray()  # 1: that own voice is held (the burn's roar and whine)
var _own_bus := -1
var _inside := true
var _inside_set := false
var _far: Array[AudioStreamPlayer] = []
var _far_bus := PackedInt32Array()
var _far_src: Array = []  # the machine each far voice follows (Wingman / RemotePilot: pos, vel), or null
var _far_db := PackedFloat32Array()  # its base level
var _far_pitch := PackedFloat32Array()  # its take's pitch before the Doppler
var _far_dop := PackedFloat32Array()  # the Doppler pitch, eased
var _far_fade := PackedFloat32Array()  # dB/s fading out (0 not)
var _far_gain := PackedFloat32Array()  # dB the fade has taken off so far
var _far_nodop := PackedByteArray()  # 1: its take has its own Doppler (the fly-by)
var _flyby_t := {}  # machine -> its last fly-by (s)
var _far_last := PackedVector3Array()  # where its machine last was (kept if the machine goes)
var _far_next := 0
var _duck := 0.0
var _whine_bus := -1
var _bed_roar: AudioStreamPlayer
var _bed_air: AudioStreamPlayer
var _bed_turb: AudioStreamPlayer
var _bed_seat: AudioStreamPlayer
var _rpm := 0.0  # 0..~1.2 the turbines' spin (the whine)
var _flame := 0.0  # 0..~1.5 the burn (the roar)
var _bed_on := false
var _lit_was := false
var _bf: Array[AudioStreamPlayer] = []  # other machines' beds
var _bf_bus := PackedInt32Array()
var _bf_src: Array = []  # the machine each follows, or null (paused)
var _bf_thr := PackedFloat32Array()  # its throttle, eased
var _bf_dop := PackedFloat32Array()
var _bf_t := 0.0  # s till the nearest are picked again
var _bf_cand: Array = []  # (reused: the picking's list)
var _log := "--inputlog" in OS.get_cmdline_user_args() or "--hdlog" in OS.get_cmdline_user_args()


func _ready() -> void:
	_own_bus = _make_bus(OWN_BUS, false)
	for i in OWN_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = OWN_BUS
		add_child(p)
		_own.append(p)
	_own_fade.resize(OWN_VOICES)
	_held.resize(OWN_VOICES)
	for i in FAR_N:
		var bn := "JetFar%d" % i
		_far_bus.append(_make_bus(bn, true))
		var p := AudioStreamPlayer.new()
		p.bus = bn
		add_child(p)
		_far.append(p)
		_far_src.append(null)
	_far_nodop.resize(FAR_N)
	for a: PackedFloat32Array in [_far_db, _far_pitch, _far_dop, _far_fade, _far_gain]:
		a.resize(FAR_N)
	_far_last.resize(FAR_N)
	_whine_bus = _make_bus(WHINE_BUS, false)
	_bed_roar = _bed_player("jet_bed_roar", OWN_BUS)
	_bed_air = _bed_player("jet_bed_air", WHINE_BUS)
	_bed_turb = _bed_player("jet_bed_turbine", WHINE_BUS)
	_bed_seat = _bed_player("jet_bed_seat", OWN_BUS)
	for i in BED_FAR_N:
		var bn := "JetBed%d" % i
		_bf_bus.append(_make_bus(bn, true))
		_bf.append(_bed_player("jet_bed_far", bn))
		_bf_src.append(null)
	_bf_thr.resize(BED_FAR_N)
	_bf_dop.resize(BED_FAR_N)
	for k in ["jet_light", "jet_cut", "jet_ignite", "jet_thrust", "jet_swoosh", "jet_whine", "jet_retro_blast", "jet_spooldown", "jet_big_spool", "jet_big_launch", "jet_big_dive", "jet_big_flare", "jet_flyby"]:
		_takes(k)  # (loaded now, not in the frame of the first dash)


## A flight bed's loop: started now at a random point and paused (_bed_run only pauses and resumes it: an Ogg's play()
## from the top was 1.1-1.4 ms in the frame, CockpitAudio's note).
func _bed_player(sound: String, bus_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = -80.0
	var path := "res://audio/sfx/%s.ogg" % sound
	if ResourceLoader.exists(path):
		var st: AudioStream = load(path)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		p.stream = st
	add_child(p)
	if p.stream != null:
		p.play(randf() * 8.0)
		p.stream_paused = true
	return p


func _bed_run(p: AudioStreamPlayer, on: bool) -> void:
	if p.stream == null:
		return
	if on:
		if p.stream_paused or not p.playing:
			p.stream_paused = false
			if not p.playing:
				p.play(randf() * 8.0)
	elif p.playing and not p.stream_paused:
		p.stream_paused = true


## THE FLIGHT BED, the pilot's own (CockpitAudio._engine, every frame): lit, the units burning (any flying mode);
## thr the throttle (0..1.3), burst a surge (ignition, a retro, the catch), speed m/s; quiet: a hard dash owns the
## one-shots just now (its own layers), so no light / cut here.
func bed(dt: float, lit: bool, thr: float, boost: bool, burst: float, haf: bool, strain: float, speed: float, quiet: bool) -> void:
	var t1 := minf(thr, 1.0)
	var rpm_want := clampf(0.6 + 0.35 * t1 + (0.12 if boost else 0.0) + (0.08 if haf else 0.0) + 0.15 * burst, 0.0, 1.2) if lit else 0.0
	var flame_want := ((0.4 + 0.6 * t1) * (1.0 + 0.35 * burst) + (0.3 if boost else 0.0) + (0.25 if quiet else 0.0)) if lit else 0.0  # (quiet: a hard dash, the burn under its layers)
	_rpm = lerpf(_rpm, rpm_want, 1.0 - exp(-(7.0 if rpm_want > _rpm else 0.9) * dt))  # (spools fast, runs down slow)
	_flame = lerpf(_flame, flame_want, 1.0 - exp(-(16.0 if flame_want > _flame else 11.0) * dt))  # (a quick cut)
	if lit != _lit_was:
		if not quiet:
			if lit:
				own("jet_light", LIGHT_DB, false, 1.0, 0.04)
			elif _flame > 0.25:
				own("jet_cut", CUT_DB, false, 1.0, 0.04)
		_lit_was = lit
	var on := _rpm > 0.01 or _flame > 0.01
	if on != _bed_on:
		_bed_on = on
		_bed_run(_bed_roar, on)
		_bed_run(_bed_air, on)
		_bed_run(_bed_turb, on)
		_bed_run(_bed_seat, on)
	if not on:
		return
	var air := clampf(speed / 220.0, 0.0, 1.0)
	_bed_roar.volume_db = BED_ROAR_DB + linear_to_db(maxf(_flame, 0.0001))
	_bed_roar.pitch_scale = 0.86 + 0.14 * t1 + (0.05 if boost else 0.0) + 0.06 * air - strain * 0.07
	_bed_air.volume_db = BED_AIR_DB + linear_to_db(maxf(_rpm * (0.5 + 0.5 * air), 0.0001))
	_bed_air.pitch_scale = 0.8 + 0.12 * _rpm + 0.15 * air
	_bed_turb.volume_db = BED_TURB_DB + linear_to_db(maxf((0.35 + 0.75 * _rpm) * minf(_rpm / 0.3, 1.0), 0.0001))
	_bed_turb.pitch_scale = 0.7 + 0.55 * _rpm  # (the Developer's "Whine B" demo: 0.7 at rest, ~1.36 at full spool)
	_bed_seat.volume_db = (BED_SEAT_DB + linear_to_db(maxf(maxf(_flame, _rpm * 0.6), 0.0001))) if _inside else -80.0
	_bed_seat.pitch_scale = 0.88 + 0.14 * _rpm


## A kick of the units in flight (CockpitAudio, a new PilotMech.kick_n): kind 0 a thrust kick (a mode switch, boost, a
## climb) a swoosh, 1 a retro blast. Not the lighting itself (bed's jet_light) nor a hard dash's own.
func bed_kick(kind: int, db_off: float) -> void:
	if kind == 1:
		own("jet_retro_blast", -5.0 + db_off, false, 1.05)
	else:
		own("jet_swoosh", -7.0 + db_off)


## Other machines' flight beds: the BED_FAR_N nearest lit ones (picked 4 times a second) each get a voice.
func _bed_far(dt: float) -> void:
	var me = Game.player
	_bf_t -= dt
	if _bf_t <= 0.0:
		_bf_t = 0.25
		_bf_pick(me)
	for i in BED_FAR_N:
		var src = _bf_src[i]
		if src == null:
			continue
		if me == null or not is_instance_valid(src):
			_bf_src[i] = null
			_bed_run(_bf[i], false)
			continue
		_bf_thr[i] = lerpf(_bf_thr[i], minf(float(src.model.throttle), 1.3), minf(dt * 6.0, 1.0))
		var at: Vector3 = src.pos
		var d := _place(_bf_bus[i], at)
		_bf_dop[i] = lerpf(_bf_dop[i], _doppler_of(src, at), minf(dt * 8.0, 1.0))
		var p := _bf[i]
		_flyby(src, at, me)
		p.pitch_scale = (0.84 + 0.22 * minf(_bf_thr[i], 1.2)) * _bf_dop[i]
		p.volume_db = BED_FAR_DB + linear_to_db(maxf(_bf_thr[i], 0.0001)) - 20.0 * log(1.0 + d / FALLOFF) / log(10.0) + (SEAT_DB if _inside else OUTSIDE_DB) + DUCK_DB * _duck


## THE FLY-BY: `src` (one of the flight beds' machines) about to pass close and fast: its jet_flyby, peaking as it goes by.
func _flyby(src, at: Vector3, me) -> void:
	var r: Vector3 = at - me.pos
	var v: Vector3 = (src.vel as Vector3) - (me.vel as Vector3)
	var vv := v.length_squared()
	if vv < FLYBY_MIN_V * FLYBY_MIN_V:
		return
	var tca := -r.dot(v) / vv  # s to the closest point
	if tca < FLYBY_LEAD.x or tca > FLYBY_LEAD.y or (r + v * tca).length() > FLYBY_MISS:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_flyby_t.get(src, -100.0)) < FLYBY_GAP:
		return
	if _flyby_t.size() > 32:
		_flyby_t.clear()  # (machines gone: never read again)
	_flyby_t[src] = now
	other(src, "jet_flyby", FLYBY_DB, 1.0, false)


## A machine whose units are lit (a Wingman, a RemotePilot): in its machine, alive, the throttle up.
static func _flying(src) -> bool:
	if src == null or not is_instance_valid(src):
		return false
	var m = src.get("model")
	return m != null and float(m.throttle) > 0.12 and bool(src.get("alive")) and src.get("phase") == "mech" and not bool(src.get("downed"))


func _bf_pick(me) -> void:
	_bf_cand.clear()
	if me != null:
		for w in Game.wing:
			if _flying(w) and (w.pos as Vector3).distance_to(me.pos) < BED_FAR_RANGE:
				_bf_cand.append(w)
		var main = me.get_parent()
		var rem = main.get("remotes") if main != null else null
		if rem is Dictionary:
			for k in rem:
				var r = rem[k]
				if _flying(r) and (r.pos as Vector3).distance_to(me.pos) < BED_FAR_RANGE:
					_bf_cand.append(r)
		if _bf_cand.size() > BED_FAR_N:
			_bf_cand.sort_custom(func(a, b): return (a.pos as Vector3).distance_squared_to(me.pos) < (b.pos as Vector3).distance_squared_to(me.pos))
			_bf_cand.resize(BED_FAR_N)
	for i in BED_FAR_N:  # (gone, or no longer among the nearest: the voice is freed)
		if _bf_src[i] != null and not _bf_cand.has(_bf_src[i]):
			_bf_src[i] = null
			_bed_run(_bf[i], false)
	for c in _bf_cand:
		if _bf_src.has(c):
			continue
		for i in BED_FAR_N:
			if _bf_src[i] == null:
				_bf_src[i] = c
				_bf_thr[i] = minf(float(c.model.throttle), 1.3)
				_bf_dop[i] = _doppler_of(c, c.pos)
				_bf[i].volume_db = -80.0
				_bed_run(_bf[i], true)
				if _log:
					LogBatch.out("JETSFX %.2f bed far %d <- %s at %.0f m" % [Time.get_ticks_msec() / 1000.0, i, str(c.get("slot")), (c.pos as Vector3).distance_to(me.pos)])
				break


## A bus into World (dips under a huge blast, as every other one-shot): [low-pass, EQ6] (+ a panner for the far voices).
func _make_bus(bn: String, pan: bool) -> int:
	var bi := AudioServer.get_bus_index(bn)
	if bi >= 0:
		return bi
	bi = AudioServer.bus_count
	AudioServer.add_bus(bi)
	AudioServer.set_bus_name(bi, bn)
	AudioServer.set_bus_send(bi, "World" if AudioServer.get_bus_index("World") >= 0 else Game.sfx_bus())
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(bi, lp)
	AudioServer.add_bus_effect(bi, AudioEffectEQ6.new())
	if pan:
		AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
	return bi


func _takes(sound: String) -> Array:
	if _takes_cache.has(sound):
		return _takes_cache[sound]
	var list: Array = []
	for n in range(1, 9):
		var path := "res://audio/sfx/%s_%d.ogg" % [sound, n]
		if ResourceLoader.exists(path):
			list.append(load(path))
	_takes_cache[sound] = list
	return list


## The pilot's own machine: `sound` (a few takes, one picked) at volume_db, a little pitch spread. held: the layer that
## runs as long as the phase does (the burn's roar, its whine), till release() fades every held one out.
func own(sound: String, volume_db := 0.0, held := false, pitch := 1.0, spread := 0.05) -> void:
	var takes := _takes(sound)
	if takes.is_empty():
		return
	var i := _own_next
	_own_next = (_own_next + 1) % OWN_VOICES
	var p := _own[i]
	p.bus = WHINE_BUS if sound == "jet_whine" else OWN_BUS  # (the dash's whine: kept bright from the seat, as the bed's)
	p.stream = takes[randi() % takes.size()]
	p.pitch_scale = pitch * (1.0 + randf_range(-spread, spread))
	p.volume_db = volume_db + randf_range(-1.0, 0.5)
	_own_fade[i] = 0.0
	p.play()
	_held[i] = 1 if held else 0
	if _log:
		LogBatch.out("JETSFX %.2f own %s %.1f dB%s (%s)" % [Time.get_ticks_msec() / 1000.0, sound, volume_db, " held" if held else "", "seat" if _inside else "outside"])


## The held layers fade out over `secs` (the brake: the roar gives way to the retro; a chained dash: the last one's burn).
func release(secs := 0.2) -> void:
	if _log:
		LogBatch.out("JETSFX %.2f release %.2f s" % [Time.get_ticks_msec() / 1000.0, secs])
	for i in OWN_VOICES:
		if _held[i] == 1:
			_held[i] = 0
			if _own[i].playing:
				_own_fade[i] = 40.0 / maxf(secs, 0.02)


## Another machine's jets (`src`: a Wingman or a RemotePilot, anything with pos / vel), followed while it plays.
## held: one voice per machine is its held layer, other_release fades it.
## dop false: the take carries its own Doppler (the fly-by), none added.
func other(src: Object, sound: String, volume_db := 0.0, pitch := 1.0, dop := true) -> void:
	var takes := _takes(sound)
	if takes.is_empty() or src == null or Game.player == null:
		return
	var i := _far_next
	_far_next = (_far_next + 1) % FAR_N
	var p := _far[i]
	p.stream = takes[randi() % takes.size()]
	_far_src[i] = src
	_far_db[i] = volume_db + randf_range(-1.0, 0.5)
	_far_pitch[i] = pitch * randf_range(0.95, 1.05)
	_far_fade[i] = 0.0
	_far_gain[i] = 0.0
	_far_nodop[i] = 0 if dop else 1
	_far_last[i] = src.get("pos")
	_far_dop[i] = _doppler(i) if dop else 1.0
	_far_update(i, 1.0)
	p.play()
	if _log:
		LogBatch.out("JETSFX %.2f other %s %.1f dB at %.0f m, doppler %.2f" % [Time.get_ticks_msec() / 1000.0, sound, volume_db, Game.player.pos.distance_to(_far_last[i]), _far_dop[i]])


## That machine's layers fade out over `secs` (its brake).
func other_release(src: Object, secs := 0.2) -> void:
	for i in FAR_N:
		if _far_src[i] == src and _far[i].playing and _far_fade[i] == 0.0:
			_far_fade[i] = 40.0 / maxf(secs, 0.02)


func _process(dt: float) -> void:
	_duck = move_toward(_duck, 1.0 if CockpitAudio.radio_duck else 0.0, dt * 5.0)
	var inside: bool = Game.gun_audio.inside if Game.gun_audio != null else true
	if inside != _inside or not _inside_set:
		_inside = inside
		_inside_set = true
		(AudioServer.get_bus_effect(_own_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = SEAT_LP if inside else 20000.0
		var eq := AudioServer.get_bus_effect(_own_bus, 1) as AudioEffectEQ6
		eq.set_band_gain_db(0, SEAT_LOW_DB if inside else 1.0)
		eq.set_band_gain_db(1, SEAT_LOW_DB * 0.5 if inside else 0.0)
		(AudioServer.get_bus_effect(_whine_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = WHINE_SEAT_LP if inside else 20000.0
		for b in _far_bus + _bf_bus:
			var feq := AudioServer.get_bus_effect(b, 1) as AudioEffectEQ6
			feq.set_band_gain_db(0, SEAT_LOW_DB * 0.5 if inside else 0.0)
	AudioServer.set_bus_volume_db(_own_bus, (SEAT_DB if inside else OUTSIDE_DB) + DUCK_DB * _duck)
	AudioServer.set_bus_volume_db(_whine_bus, (SEAT_DB + WHINE_SEAT_DB if inside else OUTSIDE_DB) + DUCK_DB * _duck)
	for i in OWN_VOICES:
		if _own_fade[i] > 0.0:
			var p := _own[i]
			p.volume_db -= _own_fade[i] * dt
			if p.volume_db < -60.0 or not p.playing:
				p.stop()
				_own_fade[i] = 0.0
	for i in FAR_N:
		if _far[i].playing:
			_far_update(i, dt)
	_bed_far(dt)


## Where the far voice's machine is now: its level, cutoff, pan and Doppler.
func _far_update(i: int, dt: float) -> void:
	var me = Game.player
	if me == null:
		return
	var src = _far_src[i]
	if src != null and is_instance_valid(src):
		_far_last[i] = src.pos
	else:
		_far_src[i] = null
	if _far_fade[i] > 0.0:
		_far_gain[i] -= _far_fade[i] * dt
		if _far_gain[i] < -60.0:
			_far[i].stop()
			_far_fade[i] = 0.0
			return
	var d := _place(_far_bus[i], _far_last[i])
	if _far_nodop[i] == 0:
		_far_dop[i] = lerpf(_far_dop[i], _doppler(i), minf(dt * 8.0, 1.0))
	var p := _far[i]
	p.pitch_scale = _far_pitch[i] * _far_dop[i]
	p.volume_db = _far_db[i] + _far_gain[i] - 20.0 * log(1.0 + d / FALLOFF) / log(10.0) + (SEAT_DB if _inside else OUTSIDE_DB) + DUCK_DB * _duck


## A far voice's bus placed for a machine at `at`: the air's low-pass, the pan round the pilot's head. Returns the distance.
func _place(bi: int, at: Vector3) -> float:
	var me = Game.player
	var to: Vector3 = at - me.pos
	var d := to.length()
	var cutoff := clampf(20000.0 * pow(0.5, d / FAR_HALF), 1200.0, 20000.0)
	if _inside:
		cutoff = minf(cutoff, SEAT_LP * 1.6)
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = cutoff
	var cp = Game.weapons.cockpit if Game.weapons != null else null
	var yaw: float = float(me.yaw) + (float(cp.head_yaw) if cp != null else 0.0)
	to.y = 0.0
	var pan := 0.0
	if to.length_squared() > 1.0:
		pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.85
	(AudioServer.get_bus_effect(bi, 2) as AudioEffectPanner).pan = pan
	return d


## The Doppler pitch: the speed the machine and the pilot close at, against the speed of sound.
func _doppler(i: int) -> float:
	var me = Game.player
	var src = _far_src[i]
	if me == null or src == null or not is_instance_valid(src):
		return _far_dop[i] if _far_dop[i] > 0.0 else 1.0
	return _doppler_of(src, _far_last[i])


## The Doppler pitch of a machine at `at`: its closing speed against the pilot's, over the speed of sound.
func _doppler_of(src, at: Vector3) -> float:
	var me = Game.player
	if me == null:
		return 1.0
	var to: Vector3 = me.pos - at
	if to.length_squared() < 1.0:
		return 1.0
	var n := to.normalized()
	var closing: float = (src.vel as Vector3).dot(n) - (me.vel as Vector3).dot(n)
	return clampf(SPEED_OF_SOUND / maxf(SPEED_OF_SOUND - closing, 50.0), DOPPLER_MIN, DOPPLER_MAX)
