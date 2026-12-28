extends "res://scripts/allies_audio.gd"
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 6: shells, projectiles, AL rockets, impacts, hits on the BETA (active and in the mass)
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.



## Rotary g's yaw and pitch (the left: turret / gun; the right: its own).
func _mech_basis(u: Unit, g: int) -> Basis:
	var base := u.xf.basis
	return base * Basis(Vector3.UP, u.turret if g == 0 else u.mt1) * Basis(Vector3.RIGHT, u.gun if g == 0 else u.mg1)


static func _flight_time(w: Dictionary, d: float) -> float:
	if String(w["kind"]) == "rocket":
		return clampf(d / 420.0, 5.0, 40.0)
	return clampf(d / 320.0, 4.0, 45.0)


func _muzzle(u: Unit, w: int) -> Vector3:
	var ws: Array = u.def.get("weapons", [])
	if w < 2 and u.def.has("mech") and w < ws.size() and (ws[w] as Dictionary).has("_at"):
		# (each rotary turns on its own shoulder: the pivot level with the muzzle, the barrel's length swung about it)
		var q: Vector3 = (ws[w]["_at"] as PackedVector3Array)[0]
		var piv := u.xf * ((u.kit.turret_at as Vector3) + (u.kit.gun_at as Vector3) + Vector3(q.x, q.y, 0.0))
		# (up on its units the machine is drawn that much higher (_place_walker): the rounds from the guns as drawn, not under
		# them, the Developer's playtest 2026-11-11: "their cannons were like way below them (the tracers)")
		var up := Vector3(0.0, PilotMech.HOVER_HEIGHT * 1.5 * u.mech_hover + u.mech_lift, 0.0)
		return piv + up + _mech_basis(u, w) * Vector3(0.0, 0.0, q.z)
	if w < ws.size() and (ws[w] as Dictionary).has("_at"):
		var at: PackedVector3Array = ws[w]["_at"]
		if u.walker and not u.far and not u.walk_aim.is_empty():
			var now := _mount_now(u, ws[w])
			if now.size() == at.size():
				return now[u.salvos[w] % at.size()]  # (on the arms or the pods as they're drawn, swung to aim: A6Aim)
		return u.gxf * at[u.salvos[w] % at.size()]  # (its barrels in turn)
	if w < ws.size() and String((ws[w] as Dictionary).get("mount", "")) == "mg":
		return u.txf * (u.kit.mg_at as Vector3)
	if u.kit.gun != null:
		return u.gxf * (u.kit.muzzle as Vector3)
	return u.xf * Vector3(0, 2.0, 0)


## A walker weapon's muzzles as drawn this frame (A6Aim: on the arms, "arm", or the pods, "pod"); empty: none.
func _mount_now(u: Unit, wd: Dictionary) -> PackedVector3Array:
	if wd.get("arm", false):
		return u.walk_aim[0].muzzles_now
	if wd.get("pod", false):
		return u.walk_aim[0].pod_now
	return PackedVector3Array()


## (i: a ripple's rocket, which one of the salvo.)
func _shot_sound(u: Unit, wd: Dictionary, from: Vector3, i := 0) -> void:
	if Game.player == null or _mute_audio:
		return
	var snd := String(wd.get("sound", ""))
	if snd == "":
		return
	var kind := String(wd["kind"])
	if kind == "rocket" and _heavy != null and from.distance_squared_to(Game.player.pos) < ROCKET_NEAR_M * ROCKET_NEAR_M:
		# (THE ROCKET TRUCKS UP CLOSE, the Developer's playtest 2026-11-27 #2: "rocket launchers could do with sounds": all a
		# truck's ripple had was the far roar below, one quiet rolling take per six rockets. Within ROCKET_NEAR_M each rocket
		# is its own launch (the ignition crack, the whoosh going away), no two at one pitch, on the heavy guns' voices:
		# HeavyGuns keeps a ripple to ROCKET_VOICES of them, each rocket over the oldest one's tail.)
		_heavy.shot(snd, float(wd.get("db", 0.0)), from, float(wd.get("falloff", 160.0)), "rocket", 0.86, 1.14)
	if (kind == "indirect" or kind == "rocket") and Game.boom != null:
		# (2026-10-25: the guns and the rocket trucks heard as artillery is: a deep report or the ripple's roar, late by
		# the distance (343 m/s), low-passed the further it carries, sitting under the fight: ExplosionAudio's
		# "gun_fire" / "rocket_fire")
		if kind == "indirect" or i % 6 == 0:
			Game.boom.play_explosion("gun_fire" if kind == "indirect" else "rocket_fire", from)
		return
	if kind == "rocket":
		return
	if Game.gun_audio == null:
		return
	# The heavy ones on the army's own voices (allies_audio.gd HeavyGuns: a report plays out); the light ones share GunAudio's bus 0.
	var heavy := String(wd["kind"]) != "direct" or snd == "ally_cannon" or snd == "ac57"
	if heavy and _heavy != null:
		_heavy.shot(snd, float(wd.get("db", 0.0)), from, float(wd.get("falloff", 160.0)), "main" if kind == "shell" else snd)
		return
	Game.gun_audio.play(5 if heavy else 0, snd, float(wd.get("db", 0.0)), from, float(wd.get("falloff", 160.0)))


## A big gun's blast: flash, a ring of muzzle smoke, dust kicked up round the vehicle.
func _muzzle_blast(u: Unit, from: Vector3, size: float) -> void:
	var dir := (u.gxf.basis * Vector3(0, 0, -1)).normalized()
	_glow.emit(from + dir * 1.5, _t, 0.12, 3.0 * size, 7.0 * size, Color(1.0, 0.8, 0.45, 1.0))
	if Game.weapons:
		Game.weapons._flash(from + dir * 1.0, 2.4 * size)
	for k in 4:
		var side := Vector3(randf_range(-1, 1), randf_range(0, 0.5), randf_range(-1, 1)) * 2.0
		_smoke.emit(from + dir * (2.0 + k * 1.6) + side, _t, 2.6, 2.0 * size, 7.0 * size, Color(0.62, 0.6, 0.56, 0.45))
	for k in 5:
		var a := randf() * TAU
		var g := u.pos + Vector3(cos(a), 0, sin(a)) * (u.radius + 1.0)
		g.y = u.pos.y + 0.8
		_smoke.emit(g, _t, 2.2, 2.5 * size, 7.5 * size, Color(0.5, 0.44, 0.34, 0.4))


# --- projectiles ---

func _launch(uid: int, kind: int, from: Vector3, v0: Vector3, T: float, dmg: float, splash: float, sid: int) -> void:
	if _pn >= MAX_PROJ:
		return
	var i := _pn
	_pn += 1
	if kind > 0:
		ind_fired += 1
	_pp0[i] = from
	_pv0[i] = v0
	_pt0[i] = _t
	_pT[i] = T
	_pk[i] = kind
	_pdmg[i] = dmg
	_psp[i] = splash
	_pu[i] = uid
	_ps[i] = sid
	_pchk[i] = 0
	_ptr[i] = 0.0
	var slot := -1
	if kind == AL_K:
		_ptr[i] = 0.0  # (an AL shell: the Laser-class's next look at it)
		if not _al_free.is_empty():
			slot = _al_free[_al_free.size() - 1]
			_al_free.resize(_al_free.size() - 1)
	elif kind == 2:
		if not _rocket_free.is_empty():
			slot = _rocket_free[_rocket_free.size() - 1]
			_rocket_free.resize(_rocket_free.size() - 1)
	elif not _streak_free.is_empty():
		slot = _streak_free[_streak_free.size() - 1]
		_streak_free.resize(_streak_free.size() - 1)
	_pslot[i] = slot


## A shell or rocket is looked at by the Laser-class once it is this close (flat) to where it lands (and past 0.8 of its flight).
const ICPT_NEAR := 1500.0


func _projectiles(dt: float) -> void:
	var landed := 0
	var i := 0
	while i < _pn:
		var age := _t - _pt0[i]
		var T := _pT[i]
		var k := _pk[i]
		var p0 := _pp0[i]
		var v0 := _pv0[i]
		var done := age >= T
		var t := minf(age, T)
		var p := p0 + v0 * t + Vector3(0, -0.5 * GRAVITY * t * t, 0)
		var v := v0 + Vector3(0, -GRAVITY * t, 0)
		if k == AL_K and not done and age >= _ptr[i]:
			_ptr[i] = age + AL_CHECK
			_glow.emit(p - v.normalized() * 6.0, _t, 0.6, 6.0, 9.0, Color(1.0, 0.9, 0.7, 0.85))  # (its trail: a bright dotted line)
			if authority and age > T * AL_LOOK and _al_engage(p):
				# (shot down on the way in: it bursts EARLY, here, wherever that is)
				ind_burned += 1
				al_shot += 1
				_al_note("shot", p, _pp0[i] + _pv0[i] * T + Vector3(0, -0.5 * GRAVITY * T * T, 0))
				if Net.online():
					_ev_intercept(i)
				_al_burst(p, false)
				_kill_proj(i, p, true)
				continue
		# The Laser-class burn anything flying over their ceiling (checked once, coming down on its target: the Developer
		# 2026-11-18, "intercepted near their target, not mid-route". At 0.45 of the flight, near the top, Kitayama's
		# barrages were burned right over the flight, by the Laser-class nearest the player, which then sat recharging).
		# (and within ICPT_NEAR m of where it'll land, or nearly there: DEEP STRIKE's long-range rockets, 25 km shots, were 5 km
		# short of the horde at 0.8 of their flight, past every Laser-class's SHELL_REACH, so none was ever burned: the Developer
		# 2026-11-23, "a large laser class group should skim most of them off anyway, like in horde laserjagd". LASERJAGD's
		# batteries, ~6 km off, are inside it at 0.8 already: unchanged)
		if authority and k > 0 and k != AL_K and _pchk[i] == 0 and age > T * 0.8 				and (age > T * 0.97 or Vector2(p.x - (p0.x + v0.x * T), p.z - (p0.z + v0.z * T)).length() < ICPT_NEAR):
			_pchk[i] = 1
			if _laser_intercept(p, LaserNet.ORD_ROCKET if k == 2 else LaserNet.ORD_SHELL):
				ind_burned += 1
				if Net.online():
					_ev_intercept(i)
				_kill_proj(i, p, true)
				continue
		if not done and k == 2 and age < minf(T * 0.45, 3.2):
			# The motor: flame and a trail of smoke.
			_glow.emit(p - v.normalized() * 2.0, _t, 0.07, 1.6, 2.4, Color(1.0, 0.65, 0.3, 0.9))
			_ptr[i] -= dt
			if _ptr[i] <= 0.0:
				# A puff every ~9 m of flight, so the trail reads as one line.
				_ptr[i] = clampf(9.0 / maxf(v.length(), 1.0), 0.016, 0.05)
				_smoke.emit(p - v.normalized() * 2.5, _t, 3.2, 2.6, 8.0, Color(0.8, 0.79, 0.76, 0.5))
		if done:
			if landed >= IMPACT_BUDGET and k > 0:
				i += 1  # (a barrage's shells landing in one tick: the rest a tick later, where they fell)
				continue
			if k == AL_K:
				# (through: it bursts over its aim, a whole cloud)
				var aim := p0 + v0 * T + Vector3(0, -0.5 * GRAVITY * T * T, 0)
				if authority:
					al_through += 1
					_al_note("through", aim, aim)
				_al_burst(aim, true)
				_kill_proj(i, aim, false)
				continue
			if k > 0:
				landed += 1
			_impact(i, p0 + v0 * T + Vector3(0, -0.5 * GRAVITY * T * T, 0))
			_kill_proj(i, p, false)
			continue
		var slot := _pslot[i]
		if slot >= 0:
			var dir := v.normalized()
			var upv := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
			if k == 2:
				_rocket_mm.set_instance_transform(slot, Transform3D(Basis.looking_at(dir, upv), p))
			elif k == AL_K:
				_alshell_mm.set_instance_transform(slot, Bombardment.streak_xf(p, v, 0.12))  # (an AL round: a long bright streak)
			elif k == 1:
				_ishell_mm.set_instance_transform(slot, Bombardment.streak_xf(p, v, 0.05))  # (a 155 mm shell: a faint streak)
			else:
				var len := clampf(v.length() * 0.02, 1.0, 26.0)
				_streak_mm.set_instance_transform(slot, Transform3D(Basis.looking_at(dir, upv).scaled_local(Vector3(1.0, 1.0, len)), p - dir * len * 0.5))
			if age < 0.02:
				_proj_mm(k).reset_instance_physics_interpolation(slot)
		i += 1


## Indirect rounds (shells, rockets) still climbing to the point the Laser-class get their look at them
## (the host's: the clients' are puppets): 0 = whatever the barrage was going to draw, it has drawn.
func shells_unchecked() -> int:
	var n := 0
	for i in _pn:
		if _pk[i] > 0 and _pchk[i] == 0:
			n += 1
	return n


func _kill_proj(i: int, p: Vector3, burned: bool) -> void:
	if burned:
		_glow.emit(p, _t, 0.35, 4.0, 14.0, Color(1.0, 0.55, 0.3, 1.0))
		_smoke.emit(p, _t, 5.0, 4.0, 16.0, Color(0.2, 0.19, 0.18, 0.7))
		if Game.boom and not _mute_audio:
			Game.boom.play_explosion("shell", p)  # (a shell burst by the Laser-class high up: its crack heard too, note #9)
	var slot := _pslot[i]
	if slot >= 0:
		var mm := _proj_mm(_pk[i])
		mm.set_instance_transform(slot, HIDDEN)
		mm.reset_instance_physics_interpolation(slot)
		if _pk[i] == 2:
			_rocket_free.append(slot)
		elif _pk[i] == AL_K:
			_al_free.append(slot)
		else:
			_streak_free.append(slot)
	var j := _pn - 1
	if i != j:
		_pp0[i] = _pp0[j]
		_pv0[i] = _pv0[j]
		_pt0[i] = _pt0[j]
		_pT[i] = _pT[j]
		_pk[i] = _pk[j]
		_pdmg[i] = _pdmg[j]
		_psp[i] = _psp[j]
		_pu[i] = _pu[j]
		_ps[i] = _ps[j]
		_pchk[i] = _pchk[j]
		_ptr[i] = _ptr[j]
		_pslot[i] = _pslot[j]
	_pn = j


func _laser_intercept(p: Vector3, ord := LaserNet.ORD_SHELL) -> bool:
	var lasers = Game.lasers
	if lasers == null or _swarm == null or _swarm.lasers_alive() == 0:
		return false
	if lasers.has_method("intercept_shell"):
		# Each Laser-class that can see it and is charged burns it down, then recharges
		# (LaserNet.intercept: the real Laser-class, one shot per RECHARGE s each; saturate them and
		# the rest land). The chaff (AL rounds, a pilot's Y) blocks their sight lines too.
		# (intercept_shell: only one within SHELL_REACH of it, and not one with a TSF over its line: the Developer 2026-11-18)
		return lasers.intercept_shell(p, ord)
	var sites: Array = lasers.sites
	if sites.is_empty():
		return false
	if _laser_cd.size() != sites.size():
		_laser_cd.resize(sites.size())
		_laser_cd.fill(-100.0)
	var best := -1
	var bd := INF
	for s in sites.size():
		var sp: Vector3 = sites[s]
		var d := Vector2(sp.x - p.x, sp.z - p.z).length()
		if d < bd and _t - _laser_cd[s] > 3.0:
			bd = d
			best = s
	if best < 0 or bd > lasers.max_range:
		return false
	if p.y <= lasers.site_ceiling(best, p.x, p.z):
		return false
	_laser_cd[best] = _t
	lasers.beam(lasers.eye_at(best), p)  # (from its eyes, not the firing rule's eye over its middle)
	Net.send_fx("beam", sites[best], p)
	return true


## --artylog: one indirect round down at `at` (splash sp): near the player? in their sight?
func _arty_note(at: Vector3, sp: float) -> void:
	var me = Game.player
	if me == null:
		return
	var eye: Vector3 = me.pos + Vector3(0, 4.0, 0)
	var top := at + Vector3(0, sp * 1.2, 0)
	var d := Vector2(at.x - eye.x, at.z - eye.z).length()
	_al_n += 1
	_al_min = minf(_al_min, d)
	if d < 4000.0:
		_al_near += 1
	var seen := true
	for k in range(1, 24):
		var p := eye.lerp(top, k / 24.0)
		if Terrain.height(p.x, p.z) > p.y:
			seen = false
			break
	if seen:
		_al_seen += 1


func _arty_tick() -> void:
	if not _arty_log or _t < _al_t:
		return
	_al_t = _t + 10.0
	if _al_n == 0 and ind_burned == _al_burned0:
		return
	LogBatch.out("ARTY %.1f last 10 s: %d rounds landed (nearest %.0f m from you, %d within 4 km, %d in your sight), %d burned in the air; mission so far %d fired, %d burned, %d landed" % [
		_t, _al_n, _al_min, _al_near, _al_seen, ind_burned - _al_burned0, ind_fired, ind_burned, ind_landed])
	if Game.lasers != null and not (Game.lasers.icpt_why as Dictionary).is_empty():
		LogBatch.out("ARTY %.1f   the shells the Laser-class let by (each of the nearest 4 charged ones that didn't fire): %s" % [_t, str(Game.lasers.icpt_why)])
		Game.lasers.icpt_why.clear()
	_al_n = 0
	_al_near = 0
	_al_seen = 0
	_al_min = INF
	_al_burned0 = ind_burned


## The MultiMesh drawing a round of kind k (0 a direct shell, 1 an indirect shell, 2 a rocket).
func _proj_mm(k: int) -> MultiMesh:
	if k == AL_K:
		return _alshell_mm
	return _rocket_mm if k == 2 else (_ishell_mm if k == 1 else _streak_mm)


## THE AL SHELLS (see AL_K): a salvo of n AL rounds from `group`'s guns (its units with an indirect weapon) onto points
## within r m of `at`, fuzed AL_BURST_H m over the ground there, leaving the guns over AL_STAGGER s (the host's; each
## shell goes to the clients as it's fired: EV_AL). Returns how many were laid (0: no guns: the caller's fallback).
## s from fire_al(group, at) to the salvo's middle round bursting (the first gun's time of flight + half the stagger); -1 no guns.
func al_eta(group: String, at: Vector3) -> float:
	for g in groups:
		if String(g["name"]) != group:
			continue
		for u in g["units"]:
			if not (u as Unit).alive:
				continue
			var ws: Array = u.def.get("weapons", [])
			for w in ws.size():
				if String((ws[w] as Dictionary).get("kind", "")) == "indirect":
					var from := _muzzle(u, w)
					return _flight_time(ws[w], Vector2(at.x - from.x, at.z - from.z).length()) + AL_STAGGER * 0.5
	return -1.0


func fire_al(group: String, at: Vector3, r: float, n: int) -> int:
	if not authority:
		return 0
	var guns: Array = []
	for g in groups:
		if String(g["name"]) != group:
			continue
		for u in g["units"]:
			if not (u as Unit).alive:
				continue
			var ws: Array = u.def.get("weapons", [])
			for w in ws.size():
				if String((ws[w] as Dictionary).get("kind", "")) == "indirect":
					guns.append([u, w])
					break
	if guns.is_empty():
		return 0
	n = mini(n, AL_MAX)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(group) + int(at.x * 3.0 + at.z) + al_fired
	for k in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var q := at + Vector3(sin(a) * d, 0, cos(a) * d)
		q.y = Terrain.height(q.x, q.z) + AL_BURST_H
		var gw: Array = guns[k % guns.size()]
		_al_q.append([_t + AL_STAGGER * float(k) / maxf(float(n - 1), 1.0) + rng.randf_range(0.0, 0.4), (gw[0] as Unit).id, int(gw[1]), q])
	_al_q.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	return n


func _al_tick() -> void:
	while not _al_q.is_empty() and _t >= float(_al_q[0][0]):
		var e: Array = _al_q.pop_front()
		if int(e[1]) < vehicles.size() and (vehicles[int(e[1])] as Unit).alive:
			_al_shot(vehicles[int(e[1])], int(e[2]), e[3], _al_seq)
			if Net.online():
				_evq_begin()
				_evq.put_u8(EV_AL)
				_evq.put_u16(int(e[1]))
				_evq.put_u8(int(e[2]))
				_evq.put_u16(_al_seq & 0xFFFF)
				_evq.put_u16(_qxz((e[3] as Vector3).x))
				_evq.put_u16(_qxz((e[3] as Vector3).z))
				_evq.put_16(clampi(roundi((e[3] as Vector3).y * 4.0), -32768, 32767))
			_al_seq += 1


## One AL round leaves the gun (the host's salvo, a client's copy of it: the same flight from the same muzzle).
func _al_shot(u: Unit, w: int, aim: Vector3, seq: int) -> void:
	var ws: Array = u.def.get("weapons", [])
	if w >= ws.size():
		return
	var wd: Dictionary = ws[w]
	var from := _muzzle(u, w)
	var flat := Vector2(aim.x - from.x, aim.z - from.z).length()
	var T := _flight_time(wd, flat)
	var v0 := (aim - from - Vector3(0, -0.5 * GRAVITY * T * T, 0)) / T
	_launch(u.id, AL_K, from, v0, T, 0.0, 0.0, seq & 0xFFFF)
	if authority:
		al_fired += 1
	_muzzle_blast(u, from, 1.6)
	u.recoil = float(wd.get("recoil", 1.0))
	_shot_sound(u, wd, from)


## A charged Laser-class takes this AL shell (it's in their sky, near enough to bother with; a look's chance): LaserNet's
## own intercept, its recharge, its sight lines, the chaff already up in the way.
func _al_engage(p: Vector3) -> bool:
	var lasers = Game.lasers
	if lasers == null or _swarm == null or _swarm.lasers_alive() == 0 or randf() > AL_ENGAGE_P:
		return false
	return lasers.intercept_shell(p, LaserNet.ORD_CHAFF)  # (only one within SHELL_REACH of it, not one busy with a TSF: the Developer 2026-11-18)


## The chaff of an AL round: a whole cloud over its aim, or a shot-down one's scattered where it was hit.
func _al_burst(at: Vector3, whole: bool) -> void:
	# (the burst: a white flash you can see kilometres off, and the puff of the canister's charge blooming out)
	_glow.emit(at, _t, 0.9 if whole else 0.7, 24.0 if whole else 16.0, 150.0 if whole else 95.0, Color(0.88, 0.95, 1.0, 1.0))
	_smoke.emit(at, _t, 7.0, 30.0 if whole else 20.0, 140.0 if whole else 90.0, Color(0.78, 0.8, 0.84, 0.35))
	if Game.boom and not _mute_audio:
		Game.boom.play_explosion("shell", at)
	if Game.chaff != null and Game.chaff.al_cloud(at, whole) and authority:
		al_clouds += 1


func _al_note(what: String, at: Vector3, aim: Vector3) -> void:
	if al_log.size() < 64:
		al_log.append([_t, what, at, Vector2(at.x - aim.x, at.z - aim.z).length()])
	if OS.get_cmdline_user_args().has("--allog"):
		LogBatch.out("ALSHELL %.1f %s at (%.0f, %.0f) %.0f m up, %.0f m off its aim" % [_t, what, at.x, at.z, at.y - Terrain.height(at.x, at.z), Vector2(at.x - aim.x, at.z - aim.z).length()])


## A shell or rocket lands: the blast for everyone, the damage on the host.
func _impact(i: int, at: Vector3) -> void:
	var sp := _psp[i]
	var dmg := _pdmg[i]
	var g := Terrain.height(at.x, at.z)
	at.y = maxf(at.y, g)
	var big := _pk[i] > 0
	if big:
		ind_landed += 1
		if _arty_log:
			_arty_note(at, sp)
	if big:
		var vin := _pv0[i] + Vector3(0, -GRAVITY * _pT[i], 0)  # (the way it came down)
		impact_fx(at, sp, _pk[i] == 2, vin)
		_impact_hit(at, sp, dmg, big)
		return
	else:
		_glow.emit(at + Vector3(0, 2, 0), _t, 0.15, sp * 0.5, sp * 1.6, Color(1.0, 0.7, 0.4, 1.0))
		for k in 3:
			var o := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * sp * 0.4
			_smoke.emit(at + o + Vector3(0, 1.5 + k * 1.2, 0), _t, randf_range(4.0, 7.0), sp * 0.35, sp * 0.8, Color(0.42, 0.37, 0.3, 0.7))
		_smoke.emit(at + Vector3(0, sp * 0.4, 0), _t, 8.0, sp * 0.3, sp * 1.4, Color(0.18, 0.17, 0.16, 0.5))
		if Game.gore:
			Game.gore.crater(at, sp * 0.45)
			Game.gore.dirt(at, sp * 0.3, 4)
	if Game.boom:
		Game.boom.play_explosion("shell", at)
	_impact_hit(at, sp, dmg, big)


## A 155 mm shell or a rocket landing, looks and sound (2026-10-25 the heavy round's blast, as the fleet's; the Developer
## 2026-12-10: each its own, "so we know what it was", and a crater with debris): ShellImpact's SHELL / ROCKET blast (the
## fireball, the column of earth or the wide fiery burst, the ring, the fragments, the crater: LOD'd, PARTICLES-scaled) and
## ExplosionAudio's "arty_shell" / "arty_rocket" (heard kilometres off). Also the debug scenes' "blast" trigger.
func impact_fx(at: Vector3, sp: float, rocket: bool, vin := Vector3.ZERO) -> void:
	ShellImpact.blast(_hfx, at, sp * (0.6 if rocket else 0.75), 0.0, 1.0, Vector3.INF, ShellImpact.ROCKET if rocket else ShellImpact.SHELL, vin)
	if Game.boom:
		Game.boom.play_explosion("arty_rocket" if rocket else "arty_shell", at)


## A round's damage where it landed (the host).
func _impact_hit(at: Vector3, sp: float, dmg: float, big: bool) -> void:
	if not authority or dmg <= 0.0 or _swarm == null:
		return
	var hq := Hitch.ts()  # (--cpuprof: ally.hit.active / ally.hit.mass, a round's burst on the BETA broken off and on the mass)
	var q0 := Time.get_ticks_usec() if _prof_on else 0
	_active_hit(at, sp, dmg)
	var q1 := Time.get_ticks_usec() if _prof_on else 0
	hq = Hitch.lap2("ally.hit.active", hq)
	_mass_hit(at, sp, dmg, big)
	Hitch.lap_s("ally.hit.mass", hq)
	var q2 := Time.get_ticks_usec() if _prof_on else 0
	if Game.props:
		Game.props.splash(at, sp * 1.2, dmg)
	if _prof_on and Time.get_ticks_usec() - q0 > 2000:
		LogBatch.out("ALLIES slow impact at %s: splash %.2f mass %.2f props %.2f ms" % [at.round(), (q1 - q0) / 1000.0, (q2 - q1) / 1000.0, (Time.get_ticks_usec() - q2) / 1000.0])


## Swarm.splash_hit on the individuals, but only the first few killed burst in gore (a 155 mm
## shell landing in a crowd would otherwise spend milliseconds on gibs); the rest die quietly.
## The blast still comes from where it burst (a Destroyer's frill shrugs off one in front).
func _active_hit(at: Vector3, r: float, dmg: float) -> void:
	var r2 := r * r
	var gory := 0
	_swarm.mute_kills = true
	for c in _ac:
		if not Swarm.balive(c) or Swarm.blatched(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		if p.distance_squared_to(at) > r2:
			continue
		var dir := Swarm._blast_dir(c, at)
		var lethal := float(Swarm.bhp(c)) - Swarm.dealt(c, dmg, dir) <= 0.0
		if not lethal or gory < 3 or not Swarm.plain(c):  # (not plain: a mod's BETA armour, hit() settles its parts)
			if lethal:
				gory += 1
			_swarm.hit(c, dmg, dir, 0, at)
		else:
			c["by"] = 0
			Swarm.set_bhp(c, 0.0)
			_swarm._die(c, true)
	_swarm.mute_kills = false


## Damage the formation's mass (creatures not yet broken off) inside a blast (host). Reads the
## swarm's chunks: only the ones the circle reaches.
func _mass_hit(at: Vector3, r: float, dmg: float, big := false) -> void:
	var r2 := r * r
	var gory := 0  # full death bursts this blast (the rest die quietly, like a self-destruct's)
	var thrown := 0  # (a heavy round near the camera: the first few Tank-class it kills flung end over end)
	var cam := _camera_pos()
	var near := cam.distance_squared_to(at) < 1200.0 * 1200.0
	_swarm.mute_kills = true
	var cur: Swarm = Swarm._cur
	for b in _swarm.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(at.x - bp.x) > (b["ext"] as Vector2).x + r + 60.0 or absf(at.z - bp.z) > (b["ext"] as Vector2).y + r + 60.0:
			continue
		var lx := at.x - bp.x
		var lz := at.z - bp.z
		var chunks: Dictionary = b["chunks"]
		for key in chunks:
			var ch: Dictionary = chunks[key]
			var rect: Rect2 = ch["rect"]
			var qx := clampf(lx, rect.position.x, rect.end.x) - lx
			var qz := clampf(lz, rect.position.y, rect.end.y) - lz
			if qx * qx + qz * qz > r2:
				continue
			for c in ch["list"]:
				var id: int = c["id"]
				if cur._alive[id] == 0 or cur._det[id] != 0:  # (the store's arrays by id through the swarm, no local copy (this loop hits / kills): an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08)
					continue
				var off: Vector3 = cur._off[id]
				var dx := off.x - lx
				var dz := off.z - lz
				var d2 := dx * dx + dz * dz
				if d2 < r2:
					var k := dmg * (1.0 - 0.5 * sqrt(d2) / r)
					if float(Swarm.bhp(c)) - k > 0.0 or not Swarm.plain(c) or (gory < 4 and cam.distance_squared_to(at) < 1200.0 * 1200.0):
						if float(Swarm.bhp(c)) - Swarm.dealt(c, k, Vector3.ZERO) <= 0.0:
							gory += 1
						_swarm.hit(c, k, Vector3.ZERO, 0)
					else:
						c["by"] = 0
						Swarm.set_bhp(c, 0.0)
						if big and near and thrown < THROW_N and Swarm.bkind(c) == "tank":
							# (dead either way: thrown up and out by the blast, tumbling down (Swarm's tumble))
							thrown += 1
							var out := Vector3(dx, 0.0, dz).normalized() if d2 > 0.25 else Vector3.RIGHT
							Swarm.set_blift(c, 3.0)
							Swarm.set_bair(c, true)
							c["lv"] = out * randf_range(14.0, 26.0) + Vector3(0, randf_range(12.0, 20.0), 0)
							c["dk"] = Swarm.CAUSE_BLAST
						_swarm._die(c, true)  # (Swarm.blast_kill does the same past its first few)
	_swarm.mute_kills = false


func _camera_pos() -> Vector3:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam:
		return cam.global_position + Game.origin
	return Game.player.pos if Game.player else Vector3.ZERO


# ------------------------------------------------------------------------------------------
# Network
# ------------------------------------------------------------------------------------------

func _evq_begin() -> void:
	if _evq.get_size() == 0:
		_evq.put_u32(Net.clock_ms() & 0xFFFFFFFF)


func _ev_intercept(i: int) -> void:
	_evq_begin()
	_evq.put_u8(EV_INTERCEPT)
	_evq.put_u16(_pu[i])
	_evq.put_u16(_ps[i])
	_evq.put_u8(_pk[i])


static func _qxz(v: float) -> int:
	return clampi(roundi((v + 16384.0) * 2.0), 0, 65535)
