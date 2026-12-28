class_name LaserAudio
extends Node
## The sound of a Laser-class firing: "BWAAAA*kaboom*". Every beam (LaserNet.beam: the player,
## AI wingmen, the story's lasering, and other players' beams arriving as "beam" fx) roars here,
## so the whole wing knows at once that someone just got lasered out of the sky.
##   - On the player's own machine: the close take, loud and dry in the cockpit, at once.
##   - Anyone else: heard from the nearest point of the beam (it lances across the sky, so a
##     beam passing overhead is close even if its target is not), arriving at the speed of sound,
##     falling off with distance, low-passed harder the further it travelled, panned toward it
##     relative to where the pilot is looking; past FAR the far takes (rolling echo) are used.
## The takes follow the beam's life (LaserNet.beam): it lances out (0.2 s), burns where it struck
## (0.35 s), then thins and fades (0.5 s). Then "kaboom": the machine's own explosion
## (ExplosionAudio). If that blast is heard while the beam still roars, it cuts the roar dead
## (ExplosionAudio calls blast()). While the roar's body lasts, the World bus (engines, guns,
## music) ducks under it.
## Takes: audio/sfx/laser_beam_<n>.ogg (close) and laser_beam_far_<n>.ogg, preloaded.
## The crack (LJ round 3 report #3, the Developer: "laser sounds arrive delayed, I guess that's realistic"):
## a beam passing within CRACK_R of the pilot, or striking that close, splits the air right there: a short
## crack and sizzle (laser_crack_<n>.ogg) heard at once, the roar from the beam's far reaches still
## arriving at the speed of sound. One voice, nothing else per shot.
## Voices: a fixed pool of players, each on its own bus (low-pass + panner) set per shot.

const SOUND := 343.0  # m/s
const VOICES := 4
const REF := 450.0  # metres: the level falls ~6 dB per doubling past this
const FAR := 1800.0  # past this the far takes take over
const DB := 9.0  # at the beam: over the radio and the engines; the blast that ends it is louder still
const COCKPIT_DB := 8.0
const DUCK := 9.0  # dB the World bus (engines, guns, music) dips under a close beam...
const DUCK_T := 0.6  # ...while its body lasts (seconds; then it fades with the beam)
const HIT_R := 20.0  # a beam ending this close to the player's machine is on the player
const CUT_R := 45.0  # an explosion this close to a beam's target ends that beam...
const CUT_SPEED := 160.0  # ...plus how far a burning machine can have flown since (m/s)
const MAX_PENDING := 8
const CRACK_R := 320.0  # m: a beam's nearest point this close to the pilot cracks the air at once
const CRACK_DB := 4.0  # at the beam; ~-8 dB at 200 m
const CRACK_REF := 60.0

var cockpit  # Cockpit: head_yaw, so the pan follows where the pilot is looking
var log_events := false

var _near: Array[AudioStream] = []
var _far: Array[AudioStream] = []
var _crack: Array[AudioStream] = []
var _crack_p: AudioStreamPlayer
var _players: Array[AudioStreamPlayer] = []
var _buses: PackedInt32Array = PackedInt32Array()
var _target: Array[Vector3] = []  # per voice: the machine the beam is on
var _fade: PackedFloat32Array = PackedFloat32Array()  # per voice: dB/s while being cut (0 = not)
var _t0: PackedFloat32Array = PackedFloat32Array()  # per voice: when it was heard
var _fired: PackedFloat32Array = PackedFloat32Array()  # per voice: when its beam fired
var _close: AudioStreamPlayer
var _close_target := Vector3.INF
var _close_fade := 0.0
var _close_fired := -99.0
var _pending: Array = []  # [site, target, t0]
var _clock := 0.0
var sync_next := false  # the next beam is heard at once (a story's shot: Story._kill), not at the speed of sound


func _ready() -> void:
	ExplosionAudio.ensure_buses()
	for n in range(1, 9):
		for pair in [["laser_beam_%d.ogg", _near], ["laser_beam_far_%d.ogg", _far]]:
			var path := "res://audio/sfx/" + (pair[0] as String) % n
			if ResourceLoader.exists(path):
				(pair[1] as Array).append(load(path))
	for i in VOICES:
		var bus := "Laser%d" % i
		var bi := AudioServer.get_bus_index(bus)
		if bi == -1:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus)
			AudioServer.set_bus_send(bi, Game.sfx_bus())
			var lp := AudioEffectLowPassFilter.new()
			lp.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(bi, lp)
			AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
		_buses.append(bi)
		var p := AudioStreamPlayer.new()
		p.bus = bus
		add_child(p)
		_players.append(p)
		_target.append(Vector3.INF)
		_fade.append(0.0)
		_t0.append(-99.0)
		_fired.append(-99.0)
	_close = AudioStreamPlayer.new()
	_close.bus = "ExplNear"  # open, never ducked: this is the last thing the pilot hears
	add_child(_close)
	for n in range(1, 9):
		var cp := "res://audio/sfx/laser_crack_%d.ogg" % n
		if ResourceLoader.exists(cp):
			_crack.append(load(cp))
	_crack_p = AudioStreamPlayer.new()
	_crack_p.bus = "ExplNear"
	add_child(_crack_p)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto=") or a == "--prof":
			log_events = true


## A Laser-class beam from `site` to `target` (world positions), on the frame it fires.
func beam(site: Vector3, target: Vector3) -> void:
	if _near.is_empty():
		return
	var me = Game.player
	if me and me.alive and target.distance_to(me.pos + Vector3(0, 5, 0)) < HIT_R:
		# On us: no travel time, no direction, nothing between the beam and the pilot.
		_close.stream = _near[randi() % _near.size()]
		_close.volume_db = COCKPIT_DB
		_close.pitch_scale = randf_range(0.97, 1.03)
		_close.play()
		_close_target = target
		_close_fade = 0.0
		_close_fired = _clock
		if log_events:
			LogBatch.out("LASERAUDIO cockpit beam at %.2f s" % _clock)
		return
	if me != null and me.alive and not _crack.is_empty():
		_crack_at(site, target, me)
	if sync_next and me != null:
		# A story's scripted shot (Story._kill "laser"): heard on the frame it fires, the roar
		# leading the beam and its kaboom, not trailing it by the distance.
		sync_next = false
		var ear: Vector3 = me.pos + Vector3(0, 4, 0)
		_arrive(_nearest(site, target, ear), target, _clock, ear, me)
		if log_events:
			LogBatch.out("LASERAUDIO story beam: in sync at %.2f s" % _clock)
		return
	if _pending.size() >= MAX_PENDING:
		_pending.pop_front()
	_pending.append([site, target, _clock])


## An explosion was just heard at `at` (ExplosionAudio, when its front arrives): the beam on the
## machine that went up there stops dead under the blast. The machine kept flying while it
## burned, so the match allows for that; only the nearest beam is cut.
func blast(at: Vector3) -> void:
	var best := -2
	var bd := INF
	if _close.playing and _close_fade == 0.0:
		var d := at.distance_to(_close_target)
		if d < CUT_R + CUT_SPEED * (_clock - _close_fired):
			best = -1
			bd = d
	for k in VOICES:
		if _players[k].playing and _fade[k] == 0.0:
			var d := at.distance_to(_target[k])
			if d < bd and d < CUT_R + CUT_SPEED * (_clock - _fired[k]):
				best = k
				bd = d
	if best == -1:
		_close_fade = 900.0
	elif best >= 0:
		# Close by, gone at once; far off, the echo rolling round the hills dies more slowly.
		_fade[best] = 900.0 if _players[best].stream in _near else 90.0
	if log_events and best > -2:
		LogBatch.out("LASERAUDIO cut %s after %.2f s" % ["cockpit" if best == -1 else "voice %d" % best,
			_clock - (_close_fired if best == -1 else _t0[best])])


func _process(delta: float) -> void:
	_clock += delta
	var me = Game.player
	if _close_fade > 0.0 and _close.playing:
		_close.volume_db -= _close_fade * delta
		if _close.volume_db < -60.0:
			_close.stop()
	# While a beam roars, everything else on the World bus gives way to it (the closer, the more).
	var duck := DUCK if _close.playing and _close_fade == 0.0 and _clock - _close_fired < DUCK_T else 0.0
	for k in VOICES:
		if _fade[k] == 0.0 and _players[k].playing and _clock - _t0[k] < DUCK_T:
			duck = maxf(duck, clampf(DUCK * (_players[k].volume_db + 14.0) / 16.0, 0.0, DUCK))
		if _fade[k] > 0.0:
			var p := _players[k]
			p.volume_db -= _fade[k] * delta
			if p.volume_db < -60.0 or not p.playing:
				p.stop()
				_fade[k] = 0.0
	if duck > 0.5 and Game.boom:
		Game.boom.duck_for(duck, 0.05)  # (released smoothly once the body has passed)
	if _pending.is_empty() or me == null:
		return
	var ear: Vector3 = me.pos + Vector3(0, 4, 0)
	var i := 0
	while i < _pending.size():
		var e: Array = _pending[i]
		var near := _nearest(e[0], e[1], ear)
		if (_clock - float(e[2])) * SOUND >= near.distance_to(ear):
			_pending.remove_at(i)
			_arrive(near, e[1], float(e[2]), ear, me)
		else:
			i += 1


## The beam split the air near the pilot: the crack, at once (no travel time: it's right there).
func _crack_at(site: Vector3, target: Vector3, me) -> void:
	var ear: Vector3 = me.pos + Vector3(0, 4, 0)
	var d := _nearest(site, target, ear).distance_to(ear)
	if d > CRACK_R:
		return
	_crack_p.stream = _crack[randi() % _crack.size()]
	_crack_p.volume_db = CRACK_DB - 20.0 * log(1.0 + d / CRACK_REF) / log(10.0)
	_crack_p.pitch_scale = randf_range(0.94, 1.06)
	_crack_p.play()
	if log_events:
		LogBatch.out("LASERAUDIO crack: the beam %d m from the pilot, heard at once (%.1f dB)" % [int(d), _crack_p.volume_db])


## The point of the beam (site -> target) closest to the listener.
static func _nearest(site: Vector3, target: Vector3, ear: Vector3) -> Vector3:
	var seg := target - site
	var t := clampf((ear - site).dot(seg) / maxf(seg.length_squared(), 0.01), 0.0, 1.0)
	return site + seg * t


func _arrive(at: Vector3, target: Vector3, fired: float, ear: Vector3, me) -> void:
	var d := at.distance_to(ear)
	var att := 20.0 * log(1.0 + d / REF) / log(10.0)
	var far := d > FAR and not _far.is_empty()
	# A free voice, or the one that has been sounding longest.
	var k := 0
	for j in VOICES:
		if not _players[j].playing:
			k = j
			break
		if _t0[j] < _t0[k]:
			k = j
	var p := _players[k]
	p.stop()
	p.stream = (_far if far else _near)[randi() % (_far.size() if far else _near.size())]
	p.volume_db = DB - att
	p.pitch_scale = randf_range(0.96, 1.04)
	var bi := _buses[k]
	# Air eats the highs: open close in, ~5 kHz at 1.4 km, ~1 kHz at 4 km.
	(AudioServer.get_bus_effect(bi, 0) as AudioEffectLowPassFilter).cutoff_hz = clampf(20000.0 * pow(0.5, d / 900.0), 700.0, 20000.0)
	# Toward it, relative to where the pilot is looking (forward is -Z at yaw 0).
	var yaw: float = me.yaw + (float(cockpit.head_yaw) if cockpit else 0.0)
	var to := at - ear
	to.y = 0.0
	var pan := 0.0
	if to.length_squared() > 1.0:
		pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.8
	(AudioServer.get_bus_effect(bi, 1) as AudioEffectPanner).pan = pan
	p.play()
	_target[k] = target
	_fade[k] = 0.0
	_t0[k] = _clock
	_fired[k] = fired
	if log_events:
		LogBatch.out("LASERAUDIO beam heard: %d m from the beam (%d m from its target), %s take, %.1f dB, pan %+.2f, voice %d" % [
			int(d), int(target.distance_to(ear)), "far" if far else "close", p.volume_db, pan, k])
