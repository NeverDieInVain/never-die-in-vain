extends Node
## Your rounds landing in BETA flesh, heard (the Developer 2026-10-16: "there is no 'report' to the player
## whilst shooting BETA"; "some kind of splatter noise for when BETA flesh is hit"). Takes from
## tools/make_autocannon.py:
##   flesh_hit_*      a meaty thwack per landed round (a wet impact, a 100-180 Hz thud, a crunch of chitin),
##                    pitched by the creature (a Soldier-class higher, a Grappler-class deep) and at random
##                    (+-2.5 semitones), never the same take twice running. At most HIT_VOICES at once and
##                    one every HIT_GAP s: under sustained fire every round can't be its own thwack (26
##                    identical sounds a second is a buzz), so as the hit rate climbs they thin out
##                    (every 2nd, every 3rd) and the chewing bed comes up under them instead.
##   flesh_chew_loop  that bed: a dense wet chewing, its level following the recent hit rate.
##   flesh_squelch_*  a chunk torn off (a Grappler's wound opening, now and then a Tank-class's hide).
##   flesh_kill_*     a kill: a wet burst of flesh and chitin, chunks slapping down. Heavier on the big ones.
##   death()          every BETA death anyone causes (main.gd's kill sound, the "gore" takes): its own small
##                    pool, rate-limited, never on top of one of your own kills just heard.
## Only your own rounds (Weapons: "mine"); further off is quieter (-6 dB a doubling past NEAR_M, never under
## FAR_DB). On the Gore bus (into World: dips under a big blast), and under the radio with the guns.
## THE MIX (the Developer's playtest 2026-10-19, note #8: "death squelches seem louder than gunfire"): every
## gore layer sits under the guns. The takes (mean level, ffmpeg volumedetect): a 36 mm round -21.5 dB, the 57 mm
## -21 (played +3), the 120 mm -24 (+4.5); a kill -22.9, a squelch -20, a thwack -21, the "gore" death take
## -18.5. Played now: a kill -26.9 (big +2), a thwack -25, a squelch -30, a death -31.5 (within NEAR_M), all
## falling 6 dB a doubling past NEAR_M; before, a kill played at -19.9 (big -16.9), level with or over the guns,
## and every death anyone caused at -27.5 on its own voice with no cap, the guns dipped 3.5 dB under each kill
## and 1.4 under each thwack. Measured in game (--mixrec, GUN RANGE --auto=gunfeel, 13 s): the guns -6.1 LUFS
## (momentary max -3.1) against the gore -14.8 (-9.1) before; -5.7 (-3.2) against -23.0 (-15.9) now. And at
## most STACK of the one-shot gore layers ring at once (kills, squelches, deaths).
## (No class_name: preload it, like rifle_fx.gd.)

const BUS := "Gore"
const BUS_TRIM := 0.0  # dB: the whole gore family, one fader
const HIT_VOICES := 6
const KILL_VOICES := 3
const SQUELCH_VOICES := 2
const DEATH_VOICES := 3
const STACK := 4  # at most this many kill / squelch / death takes sounding at once
const HIT_GAP := 0.05  # s: at most ~20 thwacks a second, before the thinning
const KILL_GAP := 0.12
const SQUELCH_GAP := 0.2
const DEATH_GAP := 0.11
const DEATH_HEAR := 1200.0  # m: further off a death isn't heard over the fight
const NEAR_M := 90.0
const FAR_DB := -24.0
const HIT_DB := -4.0
const KILL_DB := -4.0
const KILL_BIG_DB := 2.0  # a Grappler's / Destroyer's
const SQUELCH_DB := -10.0
const DEATH_DB := -13.0
const DEATH_BIG_DB := 6.0  # a Destroyer's
const CHEW_DB := -12.0  # the bed at its fullest
const CHEW_RATE := 14.0  # hits a second for the bed at full (it starts at 5)
const RADIO_DUCK_DB := -6.0
## Pitch by kind: the small ones higher, the big ones deeper.
const PITCH := {"warrior": 1.18, "tank": 1.0, "laser": 1.05, "grappler": 0.78, "destroyer": 0.68}

var _hits: Array[AudioStreamPlayer] = []
var _kills: Array[AudioStreamPlayer] = []
var _squelches: Array[AudioStreamPlayer] = []
var _deaths: Array[AudioStreamPlayer] = []
var _chew: AudioStreamPlayer
var _death_takes: Array = []
var _nd := 0
var _last_death: AudioStreamPlayer
var _last_death_ms := -100000
var _t_death := 0.0
var _hit_takes: Array = []
var _kill_takes: Array = []
var _squelch_takes: Array = []
var _nh := 0
var _nk := 0
var _ns := 0
var _last_hit := -1
var _last_kill := -1
var _t_hit := 0.0
var _t_kill := 0.0
var _t_sq := 0.0
var _rate := 0.0  # recent hits a second (a leaky count)
var _n := 0  # hits counted, for the thinning
var _duck := 0.0
var log_on := OS.get_cmdline_user_args().has("--gunlog")
var stats := {"hits": 0, "thwacks": 0, "kills": 0, "squelches": 0, "deaths": 0, "capped": 0}


## The Gore bus (into World, so it dips under a huge blast with everything else), BUS_TRIM down.
static func ensure_bus() -> void:
	ExplosionAudio.ensure_buses()
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, BUS)
		AudioServer.set_bus_send(bi, "World")
		AudioServer.set_bus_volume_db(bi, BUS_TRIM)


func _ready() -> void:
	ensure_bus()
	_death_takes = _load_any("gore")
	for k in DEATH_VOICES:
		_deaths.append(_player())
	_hit_takes = _load("flesh_hit")
	_kill_takes = _load("flesh_kill")
	_squelch_takes = _load("flesh_squelch")
	for k in HIT_VOICES:
		_hits.append(_player())
	for k in KILL_VOICES:
		_kills.append(_player())
	for k in SQUELCH_VOICES:
		_squelches.append(_player())
	var path := "res://audio/sfx/flesh_chew_loop.wav"
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStreamWAV
		if st != null:
			st = st.duplicate() as AudioStreamWAV
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD
			st.loop_begin = 0
			st.loop_end = int(st.get_length() * st.mix_rate) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
			_chew = _player()
			_chew.stream = st
			_chew.volume_db = -60.0


func _player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = BUS
	add_child(p)
	return p


func _load(sound: String) -> Array:
	var list: Array = []
	for n in range(1, 13):
		var path := "res://audio/sfx/%s_%d.wav" % [sound, n]
		if ResourceLoader.exists(path):
			list.append(load(path))
	return list


func _load_any(sound: String) -> Array:
	var list: Array = []
	for n in range(1, 9):
		for ext in ["wav", "ogg", "mp3"]:
			var path := "res://audio/sfx/%s_%d.%s" % [sound, n, ext]
			if ResourceLoader.exists(path):
				list.append(load(path))
				break
	return list


## How many of the one-shot gore layers (kills, squelches, deaths) are sounding now (STACK caps them).
func _stacked() -> int:
	var n := 0
	for p in _kills:
		n += 1 if p.playing else 0
	for p in _squelches:
		n += 1 if p.playing else 0
	for p in _deaths:
		n += 1 if p.playing else 0
	return n


## A BETA died (anyone's kill: main.gd _on_beta_killed), `d` m off: a wet burst, quieter the further, at most
## one every DEATH_GAP s, never over the cap, never right on top of one of your own kills (hit() just played it).
func death(kind: String, d: float) -> void:
	if _death_takes.is_empty() or d > DEATH_HEAR or _t_death > 0.0 or _t_kill > KILL_GAP - 0.1:  # (your own kill just heard)
		return
	if _stacked() >= STACK:
		stats["capped"] += 1
		return
	_t_death = DEATH_GAP
	var p := _deaths[_nd]
	_nd = (_nd + 1) % DEATH_VOICES
	p.stream = _death_takes[randi() % _death_takes.size()]
	p.pitch_scale = float(PITCH.get(kind, 1.0)) * randf_range(0.9, 1.1)
	p.volume_db = DEATH_DB + (DEATH_BIG_DB if kind == "destroyer" else 0.0) + _dist_db(d) + RADIO_DUCK_DB * _duck + randf_range(-1.5, 1.0)
	p.play()
	_last_death = p
	_last_death_ms = Time.get_ticks_msec()
	stats["deaths"] += 1


static func _pick(takes: Array, last: int) -> int:
	var k := randi() % takes.size()
	if k == last and takes.size() > 1:
		k = (k + 1 + randi() % (takes.size() - 1)) % takes.size()
	return k


func _dist_db(d: float) -> float:
	return maxf(-20.0 * log(maxf(d, NEAR_M) / NEAR_M) / log(10.0), FAR_DB)  # (-6 dB a doubling: a report, not a simulation)


## One of your rounds into a BETA's flesh: `kind` the creature's, `d` its distance (m), `killed` it died of
## it, `chunk` a piece came off (a wound opening). Weapons' hit path, one call per landed round.
func hit(kind: String, d: float, killed := false, chunk := false) -> void:
	if _hit_takes.is_empty():
		return
	stats["hits"] += 1
	_rate += 2.5  # (with the 2.5/s leak in update: _rate settles at the hits a second)
	_n += 1
	var dist := _dist_db(d) + RADIO_DUCK_DB * _duck
	var pk: float = PITCH.get(kind, 1.0)
	# the thinning: up to ~10 a second every round thwacks; faster, every 2nd (the bed fills in under them)
	var every := 1 if _rate < 10.0 else 2
	if _t_hit <= 0.0 and _n % every == 0:
		_t_hit = HIT_GAP
		var p := _hits[_nh]
		_nh = (_nh + 1) % HIT_VOICES
		_last_hit = _pick(_hit_takes, _last_hit)
		p.stream = _hit_takes[_last_hit]
		p.pitch_scale = pk * pow(2.0, randf_range(-2.5, 2.5) / 12.0)
		p.volume_db = HIT_DB + dist + randf_range(-2.0, 1.0)
		p.play()  # (no dip of the guns under a thwack any more: the guns stay on top, note #8)
		stats["thwacks"] += 1
	if killed and not _kill_takes.is_empty() and _t_kill <= 0.0 and _stacked() < STACK:
		_t_kill = KILL_GAP
		if _last_death != null and Time.get_ticks_msec() - _last_death_ms < 40:
			_last_death.stop()  # (the swarm's death signal came first, this same round: the kill take is the one)
		var p := _kills[_nk]
		_nk = (_nk + 1) % KILL_VOICES
		_last_kill = _pick(_kill_takes, _last_kill)
		p.stream = _kill_takes[_last_kill]
		p.pitch_scale = pk * pow(2.0, randf_range(-1.5, 1.5) / 12.0)
		var big := KILL_BIG_DB if kind in ["grappler", "destroyer"] else 0.0
		p.volume_db = KILL_DB + big + dist + randf_range(-1.5, 0.5)
		p.play()
		if Game.weapons != null and Game.weapons.fx != null:
			Game.weapons.fx.kill_dip()
		stats["kills"] += 1
	if (chunk or (killed and kind in ["grappler", "destroyer"]) or (not killed and randf() < 0.08)) and not _squelch_takes.is_empty() and _t_sq <= 0.0 			and _stacked() < STACK:
		_t_sq = SQUELCH_GAP
		var p := _squelches[_ns]
		_ns = (_ns + 1) % SQUELCH_VOICES
		p.stream = _squelch_takes[randi() % _squelch_takes.size()]
		p.pitch_scale = pk * randf_range(0.9, 1.1)
		p.volume_db = SQUELCH_DB + dist + randf_range(-2.0, 0.5)
		p.play()
		stats["squelches"] += 1
	if log_on:
		LogBatch.out("FLESH %s %.0f m%s%s rate %.1f/s" % [kind, d, " KILL" if killed else "", " CHUNK" if chunk else "", _rate])


## Per physics tick (Weapons.update): the gaps, the hit rate and the chewing bed.
func update(dt: float) -> void:
	_t_hit -= dt
	_t_kill -= dt
	_t_sq -= dt
	_t_death -= dt
	_rate = maxf(_rate - _rate * 2.5 * dt, 0.0)  # (a leaky count: ~0.4 s memory)
	var talk: bool = Game.radio != null and not (Game.radio.current as Array).is_empty()
	_duck = move_toward(_duck, 1.0 if talk else 0.0, dt * (6.0 if talk else 2.0))
	if _chew == null:
		return
	var k := clampf((_rate - 5.0) / (CHEW_RATE - 5.0), 0.0, 1.0)
	if k > 0.01:
		if not _chew.playing:
			_chew.play(randf() * 2.0)
		_chew.volume_db = CHEW_DB + 20.0 * log(maxf(k, 0.001)) / log(10.0) + RADIO_DUCK_DB * _duck
	elif _chew.playing:
		_chew.stop()
