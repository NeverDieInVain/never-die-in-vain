class_name BetaFootfalls
extends Node
## The heavy BETA's weight, heard and felt: Destroyers galloping (sub-bass booms, the ground
## cracking, a charging herd a rolling thunder; up close the cockpit shakes and the panels
## rattle) and Grapplers charging (thudding, claws biting into the earth), plus a faint skitter
## under a swarm of the small ones. A herd still far off is a low rumble growing out of the
## ground long before it's in sight: the heavy BETA coming is the cue.
##
## Never a sound per creature. Every AGG_DT s the swarm is read (read-only: the individuals
## Swarm._active, the same list on a client, plus each formation's mass) and summed per kind
## into SECTORS compass sectors around the pilot; each sector plays a looping bed per kind (near
## and far takes, crossfaded by distance) whose level follows the count, the distance and the
## speed, with granular footfalls on top as the count rises. The closest few Destroyers and
## Grapplers (TRACK_D / TRACK_G) are taken out of the beds and given their own footfalls in
## step with their gait (Swarm._stride_rate). All voices are a fixed pool of players made up
## front, positional in the cockpit's own world (the pilot's head is the listener, so the pan
## follows where they look); they go to the "Footfalls" bus (into World: under a huge blast
## they dip with everything else, and the master volume applies). Purely local: nothing is
## networked; it reads whatever this machine's swarm shows (host simulation or client puppets).
## The Destroyers' dust (BetaDust) is fed from the same pass.
##
## Up close (2026-10-12), the small ones heard as flesh: a wet chittering, clicking bed (the
## Tank- and Warrior-class within CLOSE_R, one bed at where most of them are), wet squelching
## steps grained on it as they crowd in, and the chewing of every Tank-class eating the pilot's
## own machine (Swarm.latched). These close layers step back CLOSE_DUCK dB under a radio line
## (duck(), from Radio's line_started / line_ended), so the radio stays clear.
##
## Tests: --footlog (levels, voices, shake every 0.5 s), --nofootfalls (A/B).

const AGG_DT := 0.2
const SECTORS := 8
const TRACK_D := 3  # Destroyers given their own footfalls
const TRACK_G := 2
const D_TOP := 56.0  # Swarm.KINDS destroyer speed
const G_TOP := 26.0
const D_HEAR := 4500.0  # a Destroyer herd is heard from this far off (in the formation's mass: m)
const G_HEAR := 1600.0
const S_HEAR := 450.0
const D_TRACK_R := 420.0
const G_TRACK_R := 220.0
const NEAR_VOICES := 10
const GRAIN_VOICES := 6
const BUS := "Footfalls"
const BUS_TRIM := 1.0  # dB
const BED_DT := 1.0 / 30.0
const BED_TRIM := [-2.0, 1.0, -6.0, -5.0]  # per layer (dB): the beds sit under the footfalls
const CLOSE_R := 70.0  # the small ones heard as flesh inside this (m)
const SQUELCH_VOICES := 3
const CLOSE_DUCK := 7.0  # dB off the close layers under a radio line
const CHIT_DB := -17.0  # the chitter bed at full (dB)
const CHEW_DB := -11.0  # the chewing at full (a clinger or two on the machine)

var cockpit: Cockpit
var swarm: Swarm
var player: PilotMech
var dust: BetaDust

var _off := OS.get_cmdline_user_args().has("--nofootfalls")
var _log := OS.get_cmdline_user_args().has("--footlog")

# Per-creature measured motion (indexed by creature id): last position and when, smoothed speed.
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _pt := PackedFloat32Array()
var _pv := PackedFloat32Array()
var _clock := 0.0
var _pass := 0
var _agg_t := 0.0

# Per formation: how many of each heavy kind are still in its mass (refreshed round-robin).
var _bd := PackedInt32Array()
var _bg := PackedInt32Array()
var _bx := PackedFloat32Array()
var _bz := PackedFloat32Array()
var _bv := PackedFloat32Array()
var _brr := 0

# Per sector: power sums [d_near, d_far, g_near, g_far, skitter], direction sums, grain counts.
const L_DN := 0
const L_DF := 1
const L_GN := 2
const L_GF := 3
const LAYERS := 4
var _pow := PackedFloat32Array()  # SECTORS * LAYERS
var _dirx := PackedFloat32Array()  # SECTORS: weighted direction (world x, z) of what's in it
var _dirz := PackedFloat32Array()
var _dcount := PackedFloat32Array()  # SECTORS: weighted count of Destroyers (grain rate)
var _gcount := PackedFloat32Array()
var _spd := PackedFloat32Array()  # SECTORS * 2: weighted speed factor (Destroyer, Grappler), for the beds' pitch
var _skit := 0.0
var _skit_x := 0.0
var _skit_z := 0.0

# The beds: one player per sector per layer, plus the skitter.
var _bed: Array[AudioStreamPlayer3D] = []
var _bed_lvl := PackedFloat32Array()  # current (linear), eased toward _bed_want
var _bed_want := PackedFloat32Array()
var _bed_pitch := PackedFloat32Array()
var _skit_p: AudioStreamPlayer3D
var _skit_lvl := 0.0
# The close layers: chitter bed, squelch grains, chewing.
var _close := 0.0
var _close_x := 0.0
var _close_z := 0.0
var _chit_p: AudioStreamPlayer3D
var _chit_lvl := 0.0
var _chew_p: AudioStreamPlayer3D
var _chew_lvl := 0.0
var _sq: Array[AudioStreamPlayer3D] = []
var _sq_next := 0
var _sq_acc := 0.0
var _ducking := false
var _duck := 0.0  # 0..1, eased
var _rattle: AudioStreamPlayer  # loose panels and instruments buzzing as a herd thunders close
var _rattle_lvl := 0.0
var _rattle_want := 0.0

# Granular footfalls on the beds.
var _grain: Array[AudioStreamPlayer3D] = []
var _grain_next := 0
var _grain_acc := PackedFloat32Array()  # SECTORS * 2

# The tracked individuals: [creature, kind 0 Destroyer / 1 Grappler, gait phase, last event index].
var _track: Array = []
var _track_ph := PackedFloat32Array()
var _near: Array[AudioStreamPlayer3D] = []
var _near_t := PackedFloat32Array()  # when each started (oldest is stolen)
var _near_next := 0

var _bed_dt := 0.0
var _shake := 0.0  # continuous ground rumble wanted (cockpit.ground_rumble)
var _bank := {}

# Scratch for the nearest candidates (no allocation per pass).
var _cand_c: Array = []
var _cand_d := PackedFloat32Array()
var _cand_k := PackedInt32Array()
var _fast: Array = []  # Destroyers above the dust speed (BetaDust)
var _fast_v := PackedFloat32Array()

# --footlog
var _log_t := 0.0
var _stat_steps := 0
var _stat_grains := 0
var _stat_jolt := 0.0
var _stat_us := 0
var _stat_n := 0
var _stat_worst := 0
var _stat_agg := 0


func setup(p_cockpit: Cockpit, p_swarm: Swarm, p_player: PilotMech) -> void:
	cockpit = p_cockpit
	swarm = p_swarm
	player = p_player
	if _off:
		return
	ExplosionAudio.ensure_buses()
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		var bi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, BUS)
		AudioServer.set_bus_send(bi, "World")
		AudioServer.set_bus_volume_db(bi, BUS_TRIM)
	for s in ["d_step", "d_far", "g_step"]:
		_takes(s)
	var loops := ["d_herd_loop", "d_herd_far_loop", "g_pack_loop", "g_pack_far_loop"]
	_pow.resize(SECTORS * LAYERS)
	_dirx.resize(SECTORS)
	_dirz.resize(SECTORS)
	_dcount.resize(SECTORS)
	_gcount.resize(SECTORS)
	_spd.resize(SECTORS * 2)
	_grain_acc.resize(SECTORS * 2)
	_bed_lvl.resize(SECTORS * LAYERS)
	_bed_want.resize(SECTORS * LAYERS)
	_bed_pitch.resize(SECTORS * LAYERS)
	_bed_pitch.fill(1.0)
	for s in SECTORS:
		for l in LAYERS:
			var p := _player3d()
			p.stream = _loop(loops[l])
			_bed.append(p)
	_skit_p = _player3d()
	_skit_p.stream = _loop("skitter_loop")
	_chit_p = _player3d()
	_chit_p.stream = _loop("beta_chitter_loop")
	_chew_p = _player3d()
	_chew_p.stream = _loop("beta_chew_loop")
	_takes("beta_squelch")
	for i in SQUELCH_VOICES:
		_sq.append(_player3d())
	for i in GRAIN_VOICES:
		_grain.append(_player3d())
	for i in NEAR_VOICES:
		_near.append(_player3d())
		_near_t.append(-100.0)
	_rattle = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://audio/sfx/canopy_rattle_loop.ogg"):
		var st: AudioStream = load("res://audio/sfx/canopy_rattle_loop.ogg").duplicate()
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_rattle.stream = st
	_rattle.bus = BUS
	_rattle.volume_db = -80.0
	add_child(_rattle)
	Sfx.loop_prime(_rattle, 3.0)  # (started at its random point now, paused: Sfx.loop_on)
	for k in TRACK_D + TRACK_G:
		_cand_c.append(null)
	_cand_d.resize(TRACK_D + TRACK_G)
	_cand_k.resize(TRACK_D + TRACK_G)
	_track_ph.resize(TRACK_D + TRACK_G)


func _player3d() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.panning_strength = 1.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	p.bus = BUS
	p.volume_db = -80.0
	p.position = Vector3(0, 0, -2)
	cockpit.add_child(p)
	return p


func _loop(sound: String) -> AudioStream:
	var path := "res://audio/sfx/%s.wav" % sound
	if not ResourceLoader.exists(path):
		return null
	var st: AudioStreamWAV = load(path)
	st = st.duplicate()
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.get_length() * st.mix_rate) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
	return st


func _takes(sound: String) -> Array:
	if _bank.has(sound):
		return _bank[sound]
	var list: Array = []
	for n in range(1, 9):
		var path := "res://audio/sfx/%s_%d.wav" % [sound, n]
		if ResourceLoader.exists(path):
			list.append(load(path))
	_bank[sound] = list
	return list


## Every frame (main._process): the beds ease to their levels, the tracked ones step, the
## cockpit shakes. Every AGG_DT the swarm is summed up again.
func update(dt: float) -> void:
	if _off or swarm == null:
		return
	var t0 := Time.get_ticks_usec()
	_clock += dt
	var live: bool = player.alive
	_agg_t -= dt
	if _agg_t <= 0.0:
		_agg_t = AGG_DT
		if live:
			var ta := Time.get_ticks_usec()
			_aggregate()
			_stat_agg = maxi(_stat_agg, Time.get_ticks_usec() - ta)
		else:
			_pow.fill(0.0)
			_track.clear()
			_skit = 0.0
			_close = 0.0
			_fast.clear()
	var inv := player.render_basis().inverse()
	_bed_dt += dt
	if _bed_dt >= BED_DT:
		_beds(_bed_dt, inv)  # (levels, pitch, pan: 30 Hz is plenty)
		_bed_dt = 0.0
	_steps(dt, inv)
	_close_layers(dt, inv, live)
	if dust != null:
		dust.feed(_fast, _fast_v, dt)
	# The ground trembling: eased, and only while the pilot is in the machine and it's standing on
	# that ground (a TSF flying, NOE or on the jump units, doesn't feel it: the sound still carries).
	var want := _shake * _ground_k() if live and player.phase == "mech" else 0.0
	cockpit.ground_rumble = lerpf(cockpit.ground_rumble, want, 1.0 - exp(-6.0 * dt))
	_rattle_lvl = lerpf(_rattle_lvl, _rattle_want * _ground_k() if live else 0.0, 1.0 - exp(-4.0 * dt))
	if _rattle.stream != null:
		if _rattle_lvl < 0.02:
			Sfx.loop_off(_rattle)
		else:
			Sfx.loop_on(_rattle, 3.0)
			_rattle.volume_db = -14.0 + linear_to_db(_rattle_lvl)
			_rattle.pitch_scale = 0.78 + 0.1 * _rattle_lvl
	var us := Time.get_ticks_usec() - t0
	_stat_us += us
	_stat_n += 1
	_stat_worst = maxi(_stat_worst, us)
	if _log:
		_footlog(dt)


## The pass: individuals and formations into sector power sums; the nearest few kept apart.
func _aggregate() -> void:
	_pow.fill(0.0)
	_dirx.fill(0.0)
	_dirz.fill(0.0)
	_dcount.fill(0.0)
	_gcount.fill(0.0)
	_spd.fill(0.0)
	_skit = 0.0
	_skit_x = 0.0
	_skit_z = 0.0
	_close = 0.0
	_close_x = 0.0
	_close_z = 0.0
	_fast.clear()
	_fast_v.clear()
	var n := swarm.creatures.size()
	if _px.size() < n:
		var o := _px.size()
		_px.resize(n)
		_pz.resize(n)
		_pt.resize(n)
		_pv.resize(n)
		for i in range(o, n):
			_pt[i] = -1.0
	var me := player.pos
	var mx := me.x
	var mz := me.z
	var now := _clock
	for k in _cand_c.size():
		_cand_c[k] = null
		_cand_d[k] = INF
	# The individuals (host: its simulation; client: the puppets).
	var ki := swarm._ki
	var nki := ki.size()
	_pass += 1
	var sample := _pass & 3
	for c: Dictionary in swarm._active:
		var id: int = c["id"]
		var kk: int = ki[id] if id < nki else -1
		var heavy := 0 if kk == Swarm.K_DESTROYER else (1 if kk == Swarm.K_GRAPPLER else (2 if kk == Swarm.K_TANK or kk == Swarm.K_WARRIOR else -1))
		if heavy < 0 or (heavy == 2 and (id & 3) != sample):
			continue  # (the small ones: a quarter of them each pass is plenty for a bed)
		if not Swarm.balive(c):
			continue
		var pos: Vector3 = Swarm.bpos(c)
		var dx := pos.x - mx
		var dz := pos.z - mz
		var d := sqrt(dx * dx + dz * dz)
		if heavy == 2:
			if d < S_HEAR:
				var w := 1.0 - d / S_HEAR
				_skit += w * w * 4.0
				_skit_x += dx / maxf(d, 1.0) * w
				_skit_z += dz / maxf(d, 1.0) * w
				if d < CLOSE_R:
					var wc := 1.0 - d / CLOSE_R
					_close += wc * 4.0  # (a quarter sampled: x4 is the whole count, weighted)
					_close_x += dx / maxf(d, 1.0) * wc
					_close_z += dz / maxf(d, 1.0) * wc
			continue
		# Its speed, measured from where it was last pass (the same on host and client).
		var v := 0.0
		if id < _pt.size():
			var lt := _pt[id]
			if lt >= 0.0 and now - lt < 1.0 and now > lt:
				var mv := Vector2(pos.x - _px[id], pos.z - _pz[id]).length() / (now - lt)
				v = lerpf(_pv[id], minf(mv, 80.0), 0.6)
			_px[id] = pos.x
			_pz[id] = pos.z
			_pt[id] = now
			_pv[id] = v
		if heavy == 0:
			if v > D_TOP * 0.62:
				_fast.append(c)
				_fast_v.append(v)
			if d > D_HEAR:
				continue
			var m := _d_motion(v)
			if m <= 0.0:
				continue
			if d < D_TRACK_R and v > 3.0 and _offer(c, 0, d, 0, TRACK_D):
				continue
			_add(0, dx, dz, d, m, v / D_TOP, 1.0)
		else:
			if d > G_HEAR:
				continue
			var m := clampf(v / G_TOP, 0.0, 1.0)
			if m < 0.05:
				continue
			if d < G_TRACK_R and v > 3.0 and _offer(c, 1, d, TRACK_D, TRACK_G):
				continue
			_add(1, dx, dz, d, m, v / G_TOP, 1.0)
	# The tracked ones (the nearest few) leave the beds: they step on their own.
	_retrack()
	# The formations' masses: a herd still out there, marching (or standing).
	var nb := swarm.blobs.size()
	if _bd.size() != nb:
		_bd.resize(nb)
		_bg.resize(nb)
		_bx.resize(nb)
		_bz.resize(nb)
		_bv.resize(nb)
		for i in nb:
			_count_blob(i)
			_bv[i] = 0.0
	if nb > 0:
		_recount(nb)
	for i in nb:
		var b: Dictionary = swarm.blobs[i]
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var bv := Vector2(bp.x - _bx[i], bp.z - _bz[i]).length() / AGG_DT
		_bv[i] = lerpf(_bv[i], minf(bv, 60.0), 0.5)
		_bx[i] = bp.x
		_bz[i] = bp.z
		if _bd[i] + _bg[i] == 0:
			continue
		var dx := bp.x - mx
		var dz := bp.z - mz
		var dc := sqrt(dx * dx + dz * dz)
		var d := maxf(dc - 0.5 * maxf(float(b["rx"]), float(b["rz"])), 20.0)
		var v := _bv[i]
		if _bd[i] > 0 and d < D_HEAR:
			_add(0, dx, dz, d, _d_motion(v), v / D_TOP, float(_bd[i]))
		if _bg[i] > 0 and d < G_HEAR:
			_add(1, dx, dz, d, clampf(v / G_TOP, 0.12, 1.0), v / G_TOP, float(_bg[i]))
	# Shake and rattle: what's thundering close (the beds' near power; the tracked add their jolts).
	var near_pow := 0.0
	for s in SECTORS:
		near_pow += _pow[s * LAYERS + L_DN] + _pow[s * LAYERS + L_GN] * 0.15
	for k in _track.size():
		var tr: Array = _track[k]
		var c: Dictionary = tr[0]
		var d := Vector2(Swarm.bpos(c).x - mx, Swarm.bpos(c).z - mz).length()
		var a := _amp(int(tr[1]), d, true) * (_d_motion(float(tr[3])) if int(tr[1]) == 0 else clampf(float(tr[3]) / G_TOP, 0.0, 1.0) * 0.3)
		near_pow += a * a
	var near_amp := sqrt(near_pow)
	_shake = clampf((near_amp - 0.12) * 0.35, 0.0, 0.32)
	_rattle_want = clampf((near_amp - 0.18) * 1.4, 0.0, 1.2)


## Speed to how hard a Destroyer hits the ground (0..1): a walk still stomps, the full charge thunders.
func _d_motion(v: float) -> float:
	if v < 0.8:
		return 0.06  # standing: it shifts its weight
	return 0.3 + 0.7 * clampf(v / D_TOP, 0.0, 1.0)


## Amplitude (linear, 1 = right under it) at distance d: near bed (1/r from a reference) or far
## (the sub-bass carries: a much gentler fall-off).
func _amp(kind: int, d: float, near: bool) -> float:
	if kind == 0:
		return 70.0 / (70.0 + d) if near else 400.0 / (400.0 + d)
	return 35.0 / (35.0 + d) if near else 160.0 / (160.0 + d)


## Sum `count` creatures of `kind` at (dx, dz) into its sector (power: a herd of N is sqrt(N) louder).
func _add(kind: int, dx: float, dz: float, d: float, m: float, vk: float, count: float) -> void:
	var s := int(fposmod(atan2(dx, dz) / TAU * SECTORS + 0.5, SECTORS))
	var xn := clampf((d - 150.0) / 450.0, 0.0, 1.0) if kind == 0 else clampf((d - 80.0) / 250.0, 0.0, 1.0)  # near -> far bed
	var an := _amp(kind, d, true) * m
	var af := _amp(kind, d, false) * m * (0.55 if kind == 0 else 0.4)
	var pn := an * an * count * (1.0 - xn)
	var pf := af * af * count * xn
	var base := s * LAYERS + (0 if kind == 0 else 2)
	_pow[base] += pn
	_pow[base + 1] += pf
	var w := sqrt(pn + pf)
	var inv := 1.0 / maxf(d, 1.0)
	_dirx[s] += dx * inv * w
	_dirz[s] += dz * inv * w
	_spd[s * 2 + kind] += clampf(vk, 0.0, 1.0) * w
	var cw := count * clampf(1.0 - d / (1200.0 if kind == 0 else 500.0), 0.0, 1.0)
	if kind == 0:
		_dcount[s] += cw
	else:
		_gcount[s] += cw


## Keep the nearest few of a kind (insertion into fixed slots). True if it was taken.
func _offer(c: Dictionary, kind: int, d: float, from: int, count: int) -> bool:
	# Not taken in a slot: it stays in the bed. Taken: whoever it pushed out goes into the bed.
	var worst := -1
	var wd := d
	for k in range(from, from + count):
		if _cand_c[k] == null:
			_cand_c[k] = c
			_cand_d[k] = d
			_cand_k[k] = kind
			return true
		if _cand_d[k] > wd:
			wd = _cand_d[k]
			worst = k
	if worst < 0:
		return false
	var out: Dictionary = _cand_c[worst]
	_cand_c[worst] = c
	_cand_d[worst] = d
	# The one pushed out goes into the bed.
	var op: Vector3 = Swarm.bpos(out)
	var oid: int = out["id"]
	var ov := _pv[oid] if oid < _pv.size() else 0.0
	if kind == 0:
		_add(0, op.x - player.pos.x, op.z - player.pos.z, wd, _d_motion(ov), ov / D_TOP, 1.0)
	else:
		_add(1, op.x - player.pos.x, op.z - player.pos.z, wd, clampf(ov / G_TOP, 0.0, 1.0), ov / G_TOP, 1.0)
	return true


## The candidates become the tracked set; ones already tracked keep their gait phase.
func _retrack() -> void:
	var keep_ph := {}
	for k in _track.size():
		keep_ph[int(((_track[k] as Array)[0] as Dictionary)["id"])] = _track_ph[k]
	_track.clear()
	for k in _cand_c.size():
		var c = _cand_c[k]
		if c == null:
			continue
		var id: int = c["id"]
		var ph: float = keep_ph.get(id, randf() * TAU)
		_track_ph[_track.size()] = ph
		_track.append([c, _cand_k[k], -1, _pv[id] if id < _pv.size() else 0.0])


## The beds: each sector's loops eased to their power, positioned at what's in that sector.
func _beds(dt: float, inv: Basis) -> void:
	var ease := 1.0 - exp(-2.5 * dt)  # (a herd swells in; a pass every 0.2 s mustn't step)
	for s in SECTORS:
		var dx := _dirx[s]
		var dz := _dirz[s]
		var dl := sqrt(dx * dx + dz * dz)
		var rel := Vector3.FORWARD * 2.0
		if dl > 0.0001:
			var r := inv * Vector3(dx / dl, 0.0, dz / dl)
			rel = Vector3(r.x, 0.0, r.z).normalized() * 2.0
		for l in LAYERS:
			var i := s * LAYERS + l
			var a := sqrt(_pow[i])
			var lv := lerpf(_bed_lvl[i], a, ease)
			_bed_lvl[i] = lv
			var p := _bed[i]
			if p.stream == null:
				continue
			if lv < 0.004:
				if p.playing:
					p.stop()
				continue
			if not p.playing:
				p.play(randf() * 6.0)
			var kind := 0 if l < 2 else 1
			var sk := _spd[s * 2 + kind] / maxf(dl, 0.0001) if dl > 0.0001 else 0.0
			var want_pitch := (0.82 + 0.26 * clampf(sk, 0.0, 1.0)) if kind == 0 else (0.85 + 0.3 * clampf(sk, 0.0, 1.0))
			_bed_pitch[i] = lerpf(_bed_pitch[i], want_pitch, ease)
			p.pitch_scale = _bed_pitch[i]
			p.volume_db = BED_TRIM[l] + linear_to_db(minf(lv, 1.6))
			p.position = rel
		# Grains: separate footfalls rolling over the bed as the count rises.
		for kind in 2:
			var cnt := _dcount[s] if kind == 0 else _gcount[s]
			if cnt <= 0.2:
				continue
			var rate := minf(cnt * (1.3 if kind == 0 else 2.0), 7.0 if kind == 0 else 9.0)
			var gi := s * 2 + kind
			_grain_acc[gi] += rate * dt
			if _grain_acc[gi] >= 1.0:
				_grain_acc[gi] -= 1.0 + randf() * 0.5
				var base := s * LAYERS + kind * 2
				var lvl := sqrt(_bed_lvl[base] * _bed_lvl[base] + _bed_lvl[base + 1] * _bed_lvl[base + 1])
				if lvl > 0.01:
					var far := _bed_lvl[base + 1] > _bed_lvl[base]
					var takes: Array = _takes("d_far" if kind == 0 and far else ("d_step" if kind == 0 else "g_step"))
					var p := _grain[_grain_next]
					_grain_next = (_grain_next + 1) % GRAIN_VOICES
					p.stream = takes[randi() % takes.size()]
					p.pitch_scale = randf_range(0.85, 1.05) * (0.85 if far else 1.0)
					p.volume_db = linear_to_db(lvl) - randf_range(4.0, 10.0) - (0.0 if kind == 0 else 4.0)
					p.position = rel + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
					p.play()
					_stat_grains += 1
	# The small ones' skitter: one bed, at where most of them are.
	if _skit_p.stream != null:
		var a := clampf(sqrt(_skit) * 0.35, 0.0, 1.0)
		_skit_lvl = lerpf(_skit_lvl, a, ease)
		if _skit_lvl < 0.01:
			if _skit_p.playing:
				_skit_p.stop()
		else:
			if not _skit_p.playing:
				_skit_p.play(randf() * 5.0)
			_skit_p.volume_db = -15.0 + linear_to_db(_skit_lvl)
			var sl := Vector2(_skit_x, _skit_z).length()
			if sl > 0.001:
				var r := inv * Vector3(_skit_x / sl, 0, _skit_z / sl)
				_skit_p.position = Vector3(r.x, 0, r.z).normalized() * 2.0


## Radio.line_started / line_ended: the close layers step back under a voice.
func duck(on: bool) -> void:
	_ducking = on


## The close layers (every frame): the chitter bed at where the crowd is, squelching steps grained
## on it, the chewing of the clingers on the pilot's own machine.
func _close_layers(dt: float, inv: Basis, live: bool) -> void:
	_duck = move_toward(_duck, 1.0 if _ducking else 0.0, dt * 4.0)
	var dk := -CLOSE_DUCK * _duck
	var ease := 1.0 - exp(-3.0 * dt)
	var rel := Vector3.FORWARD * 2.0
	var cl := Vector2(_close_x, _close_z).length()
	if cl > 0.001:
		var r := inv * Vector3(_close_x / cl, 0, _close_z / cl)
		rel = Vector3(r.x, 0, r.z).normalized() * 2.0
	# (a handful close by is already loud; a crowd saturates)
	var a := clampf(sqrt(_close) * 0.3, 0.0, 1.0) if live else 0.0
	_chit_lvl = lerpf(_chit_lvl, a, ease)
	if _chit_p.stream != null:
		if _chit_lvl < 0.01:
			if _chit_p.playing:
				_chit_p.stop()
		else:
			if not _chit_p.playing:
				_chit_p.play(randf() * 5.0)
			_chit_p.volume_db = CHIT_DB + dk + linear_to_db(_chit_lvl)
			_chit_p.position = rel
	# Squelching steps: more of them the thicker the crowd.
	var takes: Array = _takes("beta_squelch")
	if not takes.is_empty() and _chit_lvl > 0.05:
		_sq_acc += dt * clampf(_close * 0.25, 0.0, 7.0)
		while _sq_acc >= 1.0:
			_sq_acc -= randf_range(0.6, 1.0)
			var pl := _sq[_sq_next]
			_sq_next = (_sq_next + 1) % _sq.size()
			pl.stream = takes[randi() % takes.size()]
			pl.pitch_scale = randf_range(0.75, 1.1)
			pl.volume_db = CHIT_DB + 2.0 + dk + linear_to_db(_chit_lvl) - randf_range(0.0, 8.0)
			pl.position = rel + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.0, 1.0))
			pl.play()
	else:
		_sq_acc = 0.0
	# Chewing: the Tank-class eating this machine.
	var n := 0
	if live and swarm.latched.has(player.slot):
		n = (swarm.latched[player.slot] as Array).size()
	_chew_lvl = lerpf(_chew_lvl, clampf(n * 0.55, 0.0, 1.0), 1.0 - exp(-5.0 * dt))
	if _chew_p.stream != null:
		if _chew_lvl < 0.01:
			if _chew_p.playing:
				_chew_p.stop()
		else:
			if not _chew_p.playing:
				_chew_p.play(randf() * 4.0)
			_chew_p.volume_db = CHEW_DB + dk + linear_to_db(_chew_lvl)
			_chew_p.pitch_scale = 0.92 + 0.06 * sin(_clock * 0.7)
			_chew_p.position = Vector3(0, 0.3, 1.2)  # (on the hull, all round: behind and above the seat)


## The tracked ones: footfalls on their gait (a gallop's two pairs of feet for a Destroyer, a
## quick six-legged patter for a Grappler), a jolt for each Destroyer foot close by.
const D_FEET := [0.0, 0.11, 0.5, 0.61]  # fractions of a stride: front pair, hind pair (the gallop's ba-dum)
const D_GAIN := [1.0, 0.72, 0.92, 0.66]
## The Blender hexapod (BetaMeshes.destroyer_vat): its six feet's plants per gait, from the bake
## (FL FR ML MR HL HR), timed on the swarm shader's own stride clock (Swarm._d_gait's gq / goff),
## so each thump and puff lands with the foot the player sees come down. The gait by speed as the
## shader blends them (walk .. trot at 10 m/s, trot .. gallop at 25).
const D6_GAIN := [1.0, 0.8, 0.85, 0.7, 0.95, 0.75]
static var _d6 := {}


static func _d6_feet(v: float) -> Array:
	if _d6.is_empty():
		var vat := BetaMeshes.destroyer_vat()
		_d6 = vat["info"].get("feet", {"none": []}) if not vat.is_empty() else {"none": []}
	if not _d6.has("gallop"):
		return []
	return _d6["gallop"] if v >= 25.0 else (_d6["trot"] if v >= 10.0 else _d6["walk"])
const G_FEET := [0.0, 0.17, 0.33, 0.5, 0.67, 0.83]
const G_GAIN := [1.0, 0.6, 0.8, 0.95, 0.6, 0.8]


## A CROWD CLOSE BY shakes the cockpit no harder than the hardest of them would alone (a player 2026-12-26, NDIV-7N): three
## galloping within 80 m put in more than fades, and held the shake at its limit. How much of `id`'s own jolt is felt over
## what the others have left; one alone, all of it.
const JOLT_FADE := 1.5  # a second (Cockpit.trauma's own)
var _felt := {}  # BETA id -> [the shake it alone would have left, when (_clock)]; -1: what all of them have


func _felt_now(id: int) -> float:
	var f = _felt.get(id)
	return maxf(float(f[0]) - (_clock - float(f[1])) * JOLT_FADE, 0.0) if f != null else 0.0


func _crowd_jolt(id: int, j: float) -> float:
	if _felt.size() > 16:
		_felt = {-1: _felt[-1]}  # (the ones long gone)
	var own := minf(_felt_now(id) + j, 1.4)
	var all := _felt_now(-1)
	_felt[id] = [own, _clock]
	_felt[-1] = [maxf(all, own), _clock]
	return maxf(own - all, 0.0)


func _steps(dt: float, inv: Basis) -> void:
	var me := player.pos
	var in_mech: bool = player.alive and player.phase == "mech"
	for k in _track.size():
		var tr: Array = _track[k]
		var c: Dictionary = tr[0]
		if not Swarm.balive(c):
			continue
		var kind: int = tr[1]
		var id: int = c["id"]
		var v := _pv[id] if id < _pv.size() else 0.0
		tr[3] = v
		if v < 2.0:
			continue
		var rate: float
		if kind == 0:
			rate = Swarm._stride_rate(v) / TAU  # strides a second, as the shader draws them
		else:
			rate = 6.5 / TAU * clampf(v / G_TOP, 0.35, 1.25)  # (Swarm.KINDS grappler scuttle)
		var ph0 := _track_ph[k]
		var ph1 := ph0 + rate * dt
		var feet: Array = D_FEET if kind == 0 else G_FEET
		var gains: Array = D_GAIN if kind == 0 else G_GAIN
		var six := kind == 0 and not _d6_feet(v).is_empty() and int(c.get("gq", -2)) > 0
		if six:
			# (the shader's own stride phase: TIME as _d_gait reckons it, the speed it was set at)
			var q := int(c["gq"])
			var tt := fmod(Time.get_ticks_usec() / 1000000.0, 3600.0)
			var u := fposmod((tt * Swarm._stride_rate(float(q)) + float(c["goff"])) / TAU, 1.0)
			ph1 = floorf(ph0) + u
			if ph1 < ph0:
				ph1 += 1.0
			if ph1 - ph0 > 0.5:
				ph0 = ph1  # (first sight, or a big jump in speed: no burst of footfalls)
			feet = _d6_feet(v)
			gains = D6_GAIN
		_track_ph[k] = fmod(ph1, 64.0)
		var pos: Vector3 = Swarm.bpos(c)
		var to := pos - me
		var d := Vector2(to.x, to.z).length()
		for f in feet.size():
			var ft: float = feet[f]
			if floorf(ph1 - ft) == floorf(ph0 - ft):
				continue
			# A foot comes down.
			var m := _d_motion(v) if kind == 0 else clampf(v / G_TOP, 0.25, 1.0)
			var a := _amp(kind, d, true) * m * float(gains[f])
			var db := linear_to_db(maxf(a, 0.0001)) + (3.0 if kind == 0 else 1.0)
			if db < -40.0:
				continue
			var far := kind == 0 and d > 260.0
			var takes: Array = _takes("d_far" if far else ("d_step" if kind == 0 else "g_step"))
			if takes.is_empty():
				continue
			var p := _steal()
			p.stream = takes[randi() % takes.size()]
			p.pitch_scale = randf_range(0.9, 1.06) * (0.92 if kind == 0 and v > 40.0 else 1.0)
			p.volume_db = db
			var r := inv * Vector3(to.x, 0, to.z)
			p.position = Vector3(r.x, 0, r.z).normalized() * 2.0 if d > 1.0 else Vector3(0, 0, -2)
			p.play()
			_stat_steps += 1
			if in_mech:
				# Felt: the closer and faster, the harder (a Grappler only right on top of you).
				var j := 0.0
				if kind == 0:
					var prox := clampf(1.0 - d / 260.0, 0.0, 1.0)
					j = prox * prox * (0.12 + 0.3 * clampf(v / D_TOP, 0.0, 1.0)) * float(gains[f])
				else:
					var prox := clampf(1.0 - d / 60.0, 0.0, 1.0)
					j = prox * prox * 0.08 * m
				j *= _ground_k()
				if j > 0.01:
					j = _crowd_jolt(id, j)
				if j > 0.01:
					cockpit.jolt(j)
					_stat_jolt = maxf(_stat_jolt, j)
			if dust != null:
				if kind == 0:
					dust.footfall(c, v, f, six)
				else:
					dust.footfall_g(c, v, f)


func _steal() -> AudioStreamPlayer3D:
	for k in NEAR_VOICES:
		var i := (_near_next + k) % NEAR_VOICES
		if not _near[i].playing:
			_near_next = (i + 1) % NEAR_VOICES
			_near_t[i] = _clock
			return _near[i]
	var oldest := 0
	for i in NEAR_VOICES:
		if _near_t[i] < _near_t[oldest]:
			oldest = i
	_near_t[oldest] = _clock
	return _near[oldest]


## The masses' counts change slowly (break-offs, deaths): recounted a slice at a time, COUNT_SLICE
## creatures a pass, one formation after another.
const COUNT_SLICE := 160
var _cb_i := 0
var _cb_nd := 0
var _cb_ng := 0


func _recount(nb: int) -> void:
	var bi := _brr % nb
	var list: Array = swarm.blobs[bi]["creatures"]
	var end := mini(_cb_i + COUNT_SLICE, list.size())
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var dt := Swarm._cur._det
	var kk := Swarm._cur._ki
	for j in range(_cb_i, end):
		var id: int = list[j]["id"]
		if dt[id] != 0 or al[id] == 0:
			continue
		var k: int = kk[id]
		if k == Swarm.K_DESTROYER:
			_cb_nd += 1
		elif k == Swarm.K_GRAPPLER:
			_cb_ng += 1
	_cb_i = end
	if end >= list.size():
		_bd[bi] = _cb_nd
		_bg[bi] = _cb_ng
		_cb_i = 0
		_cb_nd = 0
		_cb_ng = 0
		_brr += 1


func _count_blob(i: int) -> void:
	var b: Dictionary = swarm.blobs[i]
	var nd := 0
	var ng := 0
	for c: Dictionary in b["creatures"]:
		if Swarm.bdet(c) or not Swarm.balive(c):
			continue
		var k: String = Swarm.bkind(c)
		if k == "destroyer":
			nd += 1
		elif k == "grappler":
			ng += 1
	_bd[i] = nd
	_bg[i] = ng
	if _bx.size() > i and _bv[i] == 0.0:
		var bp: Vector3 = b["pos"]
		_bx[i] = bp.x
		_bz[i] = bp.z


## --footlog: every 0.5 s, what's heard: per layer the loudest sector (dB), voices playing,
## the shake, the nearest Destroyer / Grappler and their speeds, and the cost.
func _footlog(dt: float) -> void:
	_log_t += dt
	if _log_t < 0.5:
		return
	_log_t = 0.0
	var best := PackedFloat32Array([-99, -99, -99, -99])
	var playing := 0
	for i in _bed.size():
		if _bed[i].playing:
			playing += 1
			best[i % LAYERS] = maxf(best[i % LAYERS], _bed[i].volume_db)
	var nv := 0
	for p in _near:
		if p.playing:
			nv += 1
	var gv := 0
	for p in _grain:
		if p.playing:
			gv += 1
	var nd := INF
	var ndv := 0.0
	var ng := INF
	var ngv := 0.0
	for c: Dictionary in swarm._active:
		if not Swarm.balive(c):
			continue
		var k: String = Swarm.bkind(c)
		if k != "destroyer" and k != "grappler":
			continue
		var d := Vector2(Swarm.bpos(c).x - player.pos.x, Swarm.bpos(c).z - player.pos.z).length()
		var id: int = c["id"]
		if k == "destroyer" and d < nd:
			nd = d
			ndv = _pv[id] if id < _pv.size() else 0.0
		elif k == "grappler" and d < ng:
			ng = d
			ngv = _pv[id] if id < _pv.size() else 0.0
	var mass_d := 0
	var mass_dd := INF
	for i in _bd.size():
		if _bd[i] > 0 and not swarm.blobs[i].get("asleep", false):
			mass_d += _bd[i]
			mass_dd = minf(mass_dd, Vector2(_bx[i] - player.pos.x, _bz[i] - player.pos.z).length())
	var fb := AudioServer.get_bus_index(BUS)
	var pk := AudioServer.get_bus_peak_volume_left_db(fb, 0) if fb >= 0 else -200.0
	LogBatch.out("FOOT t %.1f  beds dN %.1f dF %.1f gN %.1f gF %.1f (%d playing) skit %.1f  near %d grains %d (+%d steps +%d grains)  tracked %d  shake %.2f jolt %.2f rattle %.2f  bus pk %.1f  nearest D %.0f m @ %.0f  G %.0f m @ %.0f  mass D %d @ %.0f m  fast %d  %.3f ms avg %.3f worst (pass %.3f)" % [
		_clock, best[0], best[1], best[2], best[3], playing, (_skit_p.volume_db if _skit_p.playing else -99.0), nv, gv, _stat_steps, _stat_grains,
		_track.size(), cockpit.ground_rumble, _stat_jolt, _rattle_lvl, pk, nd, ndv, ng, ngv, mass_d, mass_dd, _fast.size(),
		_stat_us / 1000.0 / maxi(_stat_n, 1), _stat_worst / 1000.0, _stat_agg / 1000.0])
	_stat_agg = 0
	_stat_steps = 0
	_stat_grains = 0
	_stat_jolt = 0.0
	_stat_us = 0
	_stat_n = 0
	_stat_worst = 0


## How much of the ground's trembling reaches the machine: all of it on its feet (or lying
## there), none once it's flying a few metres up.
func _ground_k() -> float:
	var p = Game.player
	if p == null:
		return 0.0
	if p.grounded or p.downed:
		return 1.0
	return clampf(1.0 - (float(p.agl) - 1.0) / 3.0, 0.0, 1.0)
