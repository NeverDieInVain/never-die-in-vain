extends "res://scripts/swarm_api.gd"
## Part of swarm.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 7: snapshots, client prediction and puppets, blob sync, remote hits
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is swarm.gd, which extends the top layer.



## A client: a hunt group the host has awake (drawn; hidden or not is set_hidden's).
func client_wake_nest(nest: int) -> void:
	for b in blobs:
		if int(b.get("nest", -1)) == nest:
			_client_wake(b)


## A guest: the host took these back into their formations' masses, whole (the wave recycled).
## out: they come up out of a generator's hole (Swarm.gen_out), so none is drawn till the host's snapshot says where it is.
func remote_revive(ids: PackedInt32Array, host_ms: int, out := false) -> void:
	if authority:
		return
	var ht := _host_t(host_ms)
	var touched := {}
	var n := 0
	for id in ids:
		if id < 0 or id >= creatures.size():
			continue
		var c: Dictionary = creatures[id]
		if (_fl[c["id"]] & F_LATCHED) != 0:
			continue  # (a Laser-class too: only an operation's group that comes again sends one, Swarm.revive_lasers)
		c["rj_t"] = ht  # (a snapshot from before this is stale for it: apply_snapshot)
		if int(c.get("pi", -1)) >= 0:
			_puppet_remove(c)
		c.erase("hide_at")
		c.erase("at")
		c.erase("hid_t")
		var b: Dictionary = blobs[bblob(c)]
		_revive_one(c, b)
		touched[int(bblob(c))] = true
		n += 1
	for bi in touched:
		var b: Dictionary = blobs[bi]
		b["pinned"] = (b["pinned"] as Array).filter(func(c): return bdet(c) or not balive(c))
	remote_revived += n
	if out:
		for id in ids:
			if id >= 0 and id < creatures.size() and _alive[id] != 0:
				_det[id] = 1
				_hide(creatures[id])
		return
	LogBatch.out("SWARM revive: %d of %d back in their masses on the host's word (%d formations)" % [n, ids.size(), touched.size()])


## Client: the host put it back into its formation's mass (_rejoin) at host_ms: the puppet goes, it's
## drawn in the mass where the host has it (off: its place there from the formation's middle, x and z; yaw: THE PUT-BACK); a snapshot from before then that arrives late doesn't
## bring the puppet back (a later one does: it broke off again).
func remote_rejoin(id: int, host_ms: int, off: Vector2, yaw: float) -> void:
	if id < 0 or id >= creatures.size():
		return
	var c: Dictionary = creatures[id]
	if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0):
		return
	c["rj_t"] = _host_t(host_ms)
	_client_wake(blobs[bblob(c)])  # (the host only puts one back into an awake formation)
	_puppet_remove(c)
	c.erase("hide_at")
	c.erase("at")
	_to_mass(c, Vector3(off.x, _off[id].y, off.y), yaw)
	if _attn_log:
		# (drawn where: in its formation's mass at its own place, no longer a puppet. The instance
		# transforms can't be read back headless: its position in the mass against its place)
		var b: Dictionary = blobs[bblob(c)]
		var local: Vector3 = bpos(c) - (b["pos"] as Vector3)
		var at: Vector3 = boff(c)
		LogBatch.out("ATTN rejoin #%d (%s): back in its mass (detached %s, puppet %s), %.2f m from its place in it%s" % [id, bkind(c),
			bdet(c), int(c.get("pi", -1)) >= 0, Vector2(local.x - at.x, local.z - at.z).length(),
			" (its formation is asleep here: drawn where this machine still has the mass)" if b.get("asleep", false) else ""])


## Host: this snapshot's packets for the pilot in `slot`, centred on `at`. Kept cheap: the
## near and mid-range creatures come from this tick's 32 m grid (only cells within SNAP_MID),
## the far ones from a round-robin walk of at most SNAP_SCAN individuals per snapshot.
func snapshot_packets(slot: int, at: Vector3) -> Array:
	var st: Dictionary = _snap_state.get(slot, {})
	var n_cr := creatures.size()
	if st.is_empty():
		var rf := PackedFloat64Array()
		rf.resize(n_cr * 6)
		var ri := PackedInt32Array()
		ri.resize(n_cr * 2)
		var has := PackedByteArray()
		has.resize(n_cr)
		st = {"rf": rf, "ri": ri, "has": has, "rr": 0}
		_snap_state[slot] = st
	if _sn.size() != n_cr:
		_sn.resize(n_cr)
	_snap_seq += 1
	# (packed arrays are shared by reference until written: take them out while building,
	# put them back after, so the writes don't copy)
	_sp_rf = st["rf"]
	_sp_ri = st["ri"]
	_sp_has = st["has"]
	st["rf"] = PackedFloat64Array()
	st["ri"] = PackedInt32Array()
	st["has"] = PackedByteArray()
	_sp_ms = Net.clock_ms()  # simulation time: samples are evenly spaced even if frames are not
	_sp_now = _sp_ms / 1000.0
	_sp_ax = roundf(at.x)
	_sp_az = roundf(at.z)
	_sp_packets = []
	_sp_due = SNAP_DUE_N if beta_smooth else 0
	_sp_buf = null
	_sp_in = 0
	# 1) Everything within SNAP_MID, from the grid, with a distance histogram.
	var nbins := int(SNAP_MID / SNAP_BIN) + 1
	if _snap_hist.size() != nbins:
		_snap_hist.resize(nbins)
	_snap_hist.fill(0)
	_snap_cand.clear()
	_snap_d2.clear()
	var mid_r2 := SNAP_MID * SNAP_MID
	var inv_bin := 1.0 / SNAP_BIN
	var cx := floori(at.x / 32.0)
	var cz := floori(at.z / 32.0)
	var span := int(ceil(SNAP_MID / 32.0))
	for gx in range(cx - span, cx + span + 1):
		for gz in range(cz - span, cz + span + 1):
			var cell = _grid.get(Vector2i(gx, gz))
			if cell == null:
				continue
			for c in cell:
				var p: Vector3 = _pos[c["id"]]
				var d2 := (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
				if d2 > mid_r2 or not (_alive[c["id"]] != 0):
					continue
				_snap_cand.append(c)
				_snap_d2.append(d2)
				_snap_hist[mini(int(sqrt(d2) * inv_bin), nbins - 1)] += 1
	# 2) The nearest SNAP_NEAR, always: the bins below `edge`, plus the first few in it.
	var edge := nbins
	var cum := 0
	for i in nbins:
		if cum + _snap_hist[i] >= SNAP_NEAR:
			edge = i
			break
		cum += _snap_hist[i]
	var near_r2 := pow(edge * SNAP_BIN, 2.0)
	var edge_r2 := pow((edge + 1) * SNAP_BIN, 2.0)
	var edge_room := SNAP_NEAR - cum
	var n := _snap_cand.size()
	for i in n:
		var d2: float = _snap_d2[i]
		if d2 < near_r2 or (d2 < edge_r2 and edge_room > 0):
			if d2 >= near_r2:
				edge_room -= 1
			_snap_emit(_snap_cand[i], d2, false)
			_snap_d2[i] = -1.0
	# 3) Mid-range ones the client has drifted on get first call on the budget...
	var budget := SNAP_FAR_BUDGET
	for i in n:
		if budget <= 0:
			break
		var d2: float = _snap_d2[i]
		if d2 >= 0.0 and _snap_emit(_snap_cand[i], d2, true):
			budget -= 1
	var seq := _snap_seq
	for c in _snap_cand:
		_sn[c["id"]] = seq  # (all of these were looked at)
	# 4) ...then the rest of the SNAP_RADIUS set, round-robin over the individuals (active,
	# then dormant), at most SNAP_SCAN looked at per snapshot.
	var na := _active.size()
	var total := na + _dormant.size()
	var rr: int = int(st["rr"]) % maxi(total, 1)
	var r2 := SNAP_RADIUS * SNAP_RADIUS
	var k := 0
	var scan := mini(total, SNAP_SCAN)
	while k < scan and budget > 0:
		var idx := (rr + k) % total
		k += 1
		var c: Dictionary = _active[idx] if idx < na else _dormant[idx - na]
		if _sn[c["id"]] == seq or not (_alive[c["id"]] != 0) or ((_fl[c["id"]] & F_LATCHED) != 0):
			continue
		var p: Vector3 = _pos[c["id"]]
		var d2 := (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
		if d2 <= r2 and _snap_emit(c, d2, true):
			budget -= 1
	st["rr"] = (rr + k) % maxi(total, 1)
	st["rf"] = _sp_rf
	st["ri"] = _sp_ri
	st["has"] = _sp_has
	_sp_rf = PackedFloat64Array()
	_sp_ri = PackedInt32Array()
	_sp_has = PackedByteArray()
	var out: Array = []
	for b in _sp_packets:
		out.append((b as StreamPeerBuffer).data_array)
	_sp_packets = []
	return out


## Host: append one creature to the snapshot being built. With `only_if_needed`, skip it
## (return false) unless the client's guess of it (_extrap of what we last sent) has drifted
## past a distance-scaled tolerance, its pose changed, or it hasn't been refreshed for a while.
func _snap_emit(c: Dictionary, d2: float, only_if_needed: bool) -> bool:
	var p: Vector3 = _pos[c["id"]]
	var id: int = c["id"]
	var qyaw := int(fposmod(float(_yaw[c["id"]]), TAU) / TAU * 256.0) & 255
	# (lift 255 is never reached by a leap, ~25 m at most: it says "crouched for a pounce")
	var qlift := 255 if _fl[id] & F_WIND else clampi(roundi(_lift[c["id"]] * 8.0), 0, 254)
	var o := id * 6
	var oi := id * 2
	var had := _sp_has[id] != 0
	if only_if_needed and had:
		var t1: float = _sp_rf[o]
		if _sp_now - t1 < SNAP_REFRESH and absi(qlift - _sp_ri[oi + 1]) < 4 \
				and absi(((qyaw - _sp_ri[oi]) + 128) % 256 - 128) < 12:
			# _extrap(t1, x1, z1, t0, x0, z0, _sp_now), inlined.
			var x1: float = _sp_rf[o + 1]
			var z1: float = _sp_rf[o + 2]
			var t0: float = _sp_rf[o + 3]
			var gx := x1
			var gz := z1
			var gap := t1 - t0
			if not (t0 < 0.0 or gap <= 0.001 or gap > 1.0 or _sp_now <= t1):
				var ahead := minf(_sp_now - t1, clampf(gap * 1.5, 0.1, 0.6))
				var guess := Vector2(x1 + (x1 - _sp_rf[o + 4]) / gap * ahead, z1 + (z1 - _sp_rf[o + 5]) / gap * ahead)
				gx = guess.x
				gz = guess.y
			else:
				var guess := Vector2(x1, z1)
				gx = guess.x
				gz = guess.y
			var tol := 0.15 + sqrt(d2) * 0.003
			if (p.x - gx) * (p.x - gx) + (p.z - gz) * (p.z - gz) < tol * tol:
				if _sp_due <= 0 or d2 <= SNAP_MID * SNAP_MID or _sp_now - t1 < SNAP_DUE or absf(p.x - x1) + absf(p.z - z1) < SNAP_DUE_M:
					return false
				_sp_due -= 1  # (near enough to the client's guess, but on the move and due)
	var qx := clampi(roundi((p.x - _sp_ax) * SNAP_Q), -32767, 32767)
	var qz := clampi(roundi((p.z - _sp_az) * SNAP_Q), -32767, 32767)
	var x := _sp_ax + qx / SNAP_Q
	var z := _sp_az + qz / SNAP_Q
	if _sp_buf == null or _sp_in >= SNAP_PER_PACKET:
		_sp_buf = StreamPeerBuffer.new()
		_sp_buf.put_u32(_sp_ms & 0xFFFFFFFF)
		_sp_buf.put_float(_sp_ax)
		_sp_buf.put_float(_sp_az)
		_sp_packets.append(_sp_buf)
		_sp_in = 0
	# u16 id, s16 x, s16 z, u8 yaw, u8 lift, little-endian: as one 64-bit write.
	_sp_buf.put_64(id | ((qx & 0xFFFF) << 16) | ((qz & 0xFFFF) << 32) | (qyaw << 48) | (qlift << 56))
	_sp_in += 1
	if not had:
		_sp_has[id] = 1
		_sp_rf[o] = _sp_now
		_sp_rf[o + 1] = x
		_sp_rf[o + 2] = z
		_sp_rf[o + 3] = -1.0
		_sp_rf[o + 4] = x
		_sp_rf[o + 5] = z
	else:
		_sp_rf[o + 3] = _sp_rf[o]
		_sp_rf[o + 4] = _sp_rf[o + 1]
		_sp_rf[o + 5] = _sp_rf[o + 2]
		_sp_rf[o] = _sp_now
		_sp_rf[o + 1] = x
		_sp_rf[o + 2] = z
	_sp_ri[oi] = qyaw
	_sp_ri[oi + 1] = qlift
	return true


## Where a client draws a creature at time t from its two newest samples (t1 newest): on
## along their velocity for a little longer than the gap between them (at most 0.6 s), then it
## holds. The host runs the same sum to decide what each client needs to be sent.
static func _extrap(t1: float, x1: float, z1: float, t0: float, x0: float, z0: float, t: float) -> Vector2:
	var gap := t1 - t0
	if t0 < 0.0 or gap <= 0.001 or gap > 1.0 or t <= t1:
		return Vector2(x1, z1)
	var ahead := minf(t - t1, clampf(gap * 1.5, 0.1, 0.6))
	return Vector2(x1 + (x1 - x0) / gap * ahead, z1 + (z1 - z0) / gap * ahead)


func _host_t(host_ms: int) -> float:
	if _hbase < 0:
		_hbase = host_ms
	return float(host_ms - _hbase) / 1000.0


## Client: the host's clock from a packet stamped ht that just came in.
func _clock_sample(ht: float, lnow: float) -> void:
	if ht > _newest_ht + 0.0005:
		# A new snapshot: track the arrival jitter, and nudge the playback clock towards
		# (this snapshot - the delay) a little every time instead of jumping.
		if _newest_ht >= 0.0 and ht - _newest_ht < 0.2:
			# (only between consecutive snapshots: with no BETA near, the host sends none)
			var d := (lnow - _last_arr) - (ht - _newest_ht)
			_jit += (absf(d) - _jit) / 16.0
			_interval = lerpf(_interval, clampf(ht - _newest_ht, 0.03, 0.1), 0.1)
		_last_arr = lnow
		_newest_ht = ht
		# Two intervals + jitter + one of our own frames (packets are only read between frames:
		# at a low frame rate they arrive in lumps).
		snap_delay = clampf(2.0 * _interval + 2.0 * _jit + 1.0 / maxf(Engine.get_frames_per_second(), 10.0), 0.08, 0.35)
		var want := ht - snap_delay
		if _rclock < 0.0 or absf(want - _rclock) > 0.5:
			_rclock = want
			_rclock_e = 0.0
		elif clock_even:
			_rclock_e = want - _rclock  # (_puppet works it off)
		else:
			_rclock += (want - _rclock) * 0.06


func apply_snapshot(data: PackedByteArray) -> void:
	if data.size() < 12:
		return
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	var ht := _host_t(buf.get_u32())
	var ax := buf.get_float()
	var az := buf.get_float()
	var lnow := Time.get_ticks_usec() / 1000000.0
	_snap_arr = lnow
	_clock_sample(ht, lnow)
	var n := data.size()
	while buf.get_position() + 8 <= n:
		var id := buf.get_u16()
		var x := ax + buf.get_16() / SNAP_Q
		var z := az + buf.get_16() / SNAP_Q
		var yaw := buf.get_u8() / 256.0 * TAU
		var ql := buf.get_u8()
		var lift := ql / 8.0 if ql < 255 else -1.0  # (-1: crouched for a pounce, on the ground)
		if id >= creatures.size():
			continue
		var c: Dictionary = creatures[id]
		if not (_alive[c["id"]] != 0):
			# A kill we predicted that the host never made: it's still out there.
			if c.has("pk") and ht > float(c["pk"]):
				_revive(c)
			else:
				continue
		if ht <= float(c.get("hid_t", -1.0)) and not c.has("hide_at"):
			continue  # taken before it latched on (the hide overtook it)
		if ht <= float(c.get("rj_t", -1.0)):
			continue  # taken before it went back into its mass (remote_rejoin overtook it)
		var r: Array
		if int(c.get("pi", -1)) < 0:
			# New (or back after being dropped): start its track afresh.
			r = c.get("ring", [])
			if r.size() != RING * 5:
				r.resize(RING * 5)
				c["ring"] = r
			c["rn"] = 0
			_det[c["id"]] = 1
			_pos[c["id"]] = Vector3(x, Terrain.height(x, z), z)
			_yaw[c["id"]] = yaw
			_place(c)
			_puppet_add(c)
		else:
			r = c["ring"]
		var rn: int = c["rn"]
		if rn > 0 and ht <= float(r[(rn - 1) * 5]):
			continue  # older than what we have (packets can arrive out of order)
		if rn == RING:
			r = r.slice(5)
			r.resize(RING * 5)
			c["ring"] = r
			rn -= 1
		var o := rn * 5
		r[o] = ht
		r[o + 1] = x
		r[o + 2] = z
		r[o + 3] = yaw
		r[o + 4] = lift
		c["rn"] = rn + 1
		c["rt"] = lnow


func _puppet(dt: float) -> void:
	_active = _plist  # (the same array: near(), nearest_active() and trace see the puppets)
	if _rclock < 0.0:
		return
	var fix := clampf(_rclock_e * RCLOCK_EASE, -RCLOCK_MAX * dt, RCLOCK_MAX * dt)
	_rclock_e -= fix
	_rclock += dt + fix
	var rt := _rclock
	var pf := Engine.get_physics_frames()
	_sm_ext_n += _plist.size()
	_dpup.clear()
	_stale_t -= dt
	if _stale_t <= 0.0:
		_stale_t = 0.25
		_drop_stale()
	var gone: Array = []
	for c in _plist:
		if c.has("hide_at") and rt >= float(c["hid_t"]):
			gone.append(c)  # (latched on: remote_hidden)
		var r: Array = c["ring"]
		var rn: int = c["rn"]
		var x: float
		var z: float
		var yaw: float
		var lift: float
		var i := rn - 1
		while i >= 0 and float(r[i * 5]) > rt:
			i -= 1
		if i < 0:
			if rn == RING:
				_sm_short += 1
			x = r[1]  # before its first sample: hold there
			z = r[2]
			yaw = r[3]
			lift = r[4]
		elif i == rn - 1:
			_sm_ext += 1
			var o := i * 5
			if i > 0:
				var g := _extrap(r[o], r[o + 1], r[o + 2], r[o - 5], r[o - 4], r[o - 3], rt)
				x = g.x
				z = g.y
			else:
				x = r[o + 1]
				z = r[o + 2]
			yaw = r[o + 3]
			var ta := rt - float(r[o])
			lift = r[o + 4] if ta < 0.15 else 0.0  # (a leap we lost the end of lands)
			var gap := float(r[o]) - float(r[o - 5]) if i > 0 else 0.0
			if float(r[o + 4]) > 0.0 and i > 0 and float(r[o - 1]) >= 0.0 and gap > 0.001 and gap < 0.5 and ta < 0.6:
				# In the air past the newest sample (a far one, sent less often): on along its
				# ballistic arc (its rate at the newest sample, the leap's fall), till it's down.
				var vy := (float(r[o + 4]) - float(r[o - 1])) / gap - 0.5 * LEAP_G * gap
				lift = maxf(float(r[o + 4]) + vy * ta - 0.5 * LEAP_G * ta * ta, 0.0)
		else:
			var o := i * 5
			var k := clampf((rt - float(r[o])) / maxf(float(r[o + 5]) - float(r[o]), 0.001), 0.0, 1.0)
			x = lerpf(r[o + 1], r[o + 6], k)
			z = lerpf(r[o + 2], r[o + 7], k)
			yaw = lerp_angle(r[o + 3], r[o + 8], k)
			lift = lerpf(maxf(r[o + 4], 0.0), maxf(r[o + 9], 0.0), k)
			if float(r[o + 4]) < 0.0:
				lift = -1.0
		var p: Vector3 = _pos[c["id"]]
		var kind: String = KIND_OF[_ki[c["id"]]]
		if kind == "tank":
			# The crouch before a pounce (snapshot lift -1): from when we first see it.
			var crouch := lift < 0.0
			if crouch != ((_fx[c["id"]] & X_WU) != 0):
				if crouch:
					_wu[c["id"]] = 1.0
					_fx[c["id"]] |= X_WU
					_gz[c["id"]] = 1.0 + _bt
					_hiss(p)
				else:
					_fx[c["id"]] &= ~X_WU
					_gz[c["id"]] = 0.0
				_set_lift(c, 0.0)
			lift = maxf(lift, 0.0)
			var on_wall := 0
			var n0 := (rn - 1) * 5
			if SeawallSite.current != null and maxf(lift, float(r[n0 + 4])) > 0.5:
				# (THE SEAWALL's climbers, a guest's view: the snapshot has no word for "on the wall", so every one was drawn in a
				# leap's pose; its height stops at 31.75 m of the wall's 62; and one standing still up there, sent only now and then,
				# was taken for a leap whose end was lost: 0 m up, in the concrete)
				var hs := Vector2.ZERO  # (how it goes over the ground, from the host's own samples: p trails them a little)
				if rn > 1:
					hs = Vector2(float(r[n0 + 1]) - float(r[n0 - 4]), float(r[n0 + 2]) - float(r[n0 - 3])) / maxf(float(r[n0]) - float(r[n0 - 5]), 0.01)
				var wl: Vector2 = SeawallSite.current.puppet_on(Vector3(x, 0.0, z), maxf(lift, float(r[n0 + 4])) if i == rn - 1 else lift, float(_lift[c["id"]]), hs, dt)
				on_wall = int(wl.x)
				if on_wall > 0:
					lift = wl.y
			if on_wall == 1:
				c["wface"] = true
			elif c.has("wface"):
				c.erase("wface")
			# In the air: the host's air pose, from its time off the ground (Swarm._air_pose), and
			# how fast it's going (a kill up there tumbles on along it: _tumble).
			if on_wall > 0:
				c.erase("at")
				if not crouch:
					_gz[c["id"]] = 0.0
			elif lift > 0.01:
				var at := float(c.get("at", -1.0))
				if at < 0.0:
					at = 0.0
					c["avl"] = Vector3.ZERO  # (its air velocity: "avl", not _anim_step's level "alv" - the two shared a key, 1,000 script errors a client sortie)
					if _tlog_on:
						tl["c_leaps"] = int(tl["c_leaps"]) + 1
				elif dt > 0.0:
					var nv := Vector3(x - p.x, lift - _lift[c["id"]], z - p.z) / dt
					c["avl"] = (c.get("avl", Vector3.ZERO) as Vector3).lerp(nv, minf(1.0, dt * 12.0))
				c["at"] = at + dt
				_gz[c["id"]] = _air_pose(at + dt)
				if _tlog_on:
					tl["c_lift"] = maxf(float(tl["c_lift"]), lift)
					c["atop"] = maxf(float(c.get("atop", 0.0)), lift)
			elif c.has("at"):
				if _tlog_on:
					tl["c_air_s"] = float(tl["c_air_s"]) + float(c["at"])
					LogBatch.out("CLEAP #%d landed: %.2f s in the air, top lift %.1f m" % [c["id"], float(c["at"]), float(c.get("atop", 0.0))])
					c.erase("atop")
				c.erase("at")
				if not crouch:
					_gz[c["id"]] = 0.0
		elif kind == "grappler" and dt > 0.0:
			if ((_fx[c["id"]] & X_DN) != 0):
				_down_step(c, dt)  # (knocked over: the host's remote_down)
			elif c.has("swing"):
				# Mid-attack (the host's remote_swing): its track still moves and turns it.
				_pos[c["id"]] = Vector3(x, Terrain.height(x, z), z)
				_yaw[c["id"]] = yaw
				_do_swing(c, dt)
				if c.has("swing"):
					_smooth_stat(c, _pos[c["id"]], dt)
					_grid_add(c)
					continue
			else:
				# Braced (the host doesn't send it): stood still a moment, it's planted against prey.
				var still: float = float((_pst[c["id"]] if (_fx[c["id"]] & X_PST) != 0 else 0.0)) + dt if Vector2(x - p.x, z - p.z).length() < 1.5 * dt else 0.0
				_pst[c["id"]] = still
				_fx[c["id"]] |= X_PST
				if (still > 0.25) != ((_fx[c["id"]] & X_GB) != 0):
					if still > 0.25:
						_fx[c["id"]] |= X_GB
					else:
						_fx[c["id"]] &= ~X_GB
					_g_turn(c, angle_difference(float(_yaw[c["id"]]), yaw) / dt, true)
				else:
					_g_turn(c, angle_difference(float(_yaw[c["id"]]), yaw) / dt)
		if kind == "destroyer" and dt > 0.0:
			# Its gallop from how fast it's coming on (the host doesn't send speeds).
			var sv: float = lerpf(float(c.get("pvs", 0.0)), Vector2(x - p.x, z - p.z).length() / dt, minf(1.0, dt * 3.0))
			c["pvs"] = sv
			_dpup.append(c)
			if (_fx[c["id"]] & (X_DWU | X_DWL)) != 0:
				# (its wind-up, the host's remote_swing: run down here, or it would count as winding up for good; then
				# "launched" for D_PUP_LAUNCH s, till its speed says it's charging)
				_dwu[c["id"]] = float(_dwu[c["id"]]) - dt
				if float(_dwu[c["id"]]) <= 0.0:
					_fx[c["id"]] = (_fx[c["id"]] & ~X_DWU) | X_DWL
				if float(_dwu[c["id"]]) <= -D_PUP_LAUNCH:
					_fx[c["id"]] &= ~X_DWL
			_d_gait(c, sv, yaw, dt)
		# (or its formation has moved under it: standing still it was carried along with it, its place being in the formation's space)
		if absf(x - p.x) + absf(z - p.z) > 0.004 or absf(angle_difference(float(_yaw[c["id"]]), yaw)) > 0.002 or int(blobs[_bl[c["id"]]].get("mvf", -1)) == pf:
			p = Vector3(x, Terrain.height(x, z), z)
			_pos[c["id"]] = p
			_yaw[c["id"]] = yaw
			_place(c)
		var was := _lift[c["id"]]
		if lift > 0.01 or was > 0.01:
			_lift[c["id"]] = lift
			_set_lift(c, lift)
		_smooth_stat(c, p, dt)
		_grid_add(c)
	for c in gone:
		_hide_puppet(c)


## Client: puppets the host has stopped sending are dropped (hidden) instead of standing
## frozen: soon if they're outside the snapshot radius (they walked off, or I flew away),
## after a few seconds even inside it (they went somewhere we'll never hear about).
func _drop_stale() -> void:
	var lnow := Time.get_ticks_usec() / 1000000.0
	var me := _guest_at()
	var edge := (SNAP_RADIUS - 30.0) * (SNAP_RADIUS - 30.0)
	for i in range(_plist.size() - 1, -1, -1):
		var c: Dictionary = _plist[i]
		var age := lnow - float(c.get("rt", lnow))
		if age < 0.6:
			continue
		var p: Vector3 = bpos(c)
		if age > 4.0 or (p.x - me.x) * (p.x - me.x) + (p.z - me.z) * (p.z - me.z) > edge:
			_puppet_remove(c)
			_hide(c)
			if _lift[c["id"]] > 0.0:
				_lift[c["id"]] = 0.0
				_set_lift(c, 0.0)


## Client: where this pilot is; lost and watching, where the watched one is (the BETA are sent from round there).
func _guest_at() -> Vector3:
	var sc := get_tree().current_scene
	var sp = sc.get("spectate") if sc != null else null
	if sp != null and sp.active and is_instance_valid(sp.target):
		return sp.target.pos
	return targets[0].pos if not targets.is_empty() else Vector3.ZERO


func _puppet_add(c: Dictionary) -> void:
	c.erase("smv")  # (the smoothness stat starts afresh)
	c.erase("smp")
	c["pi"] = _plist.size()
	_plist.append(c)


## Client: a burst from my own shell (Net.local_splash): the same prediction for everything
## it catches (the host gets the one splash request and decides).
func predict_splash(at: Vector3, radius: float, dmg: float) -> void:
	if authority:
		return
	for c in near(at, radius):
		if bkind(c) == "destroyer":
			_predict_hit(c, float(d_damage(c, dmg, _blast_dir(c, at), at, CAUSE_BLAST)[0]), Vector3.ZERO)
		elif weak_point(c, at):
			_predict_hit(c, dmg * WEAK_MULT, Vector3.ZERO)
		elif back_point(c, at, _blast_dir(c, at)):
			_predict_hit(c, dmg * BACK_MULT, Vector3.ZERO)
		else:
			# (BETA ARMOUR: a mod's parts, as the host's splash_hit has them: a burst's by its line, the heavy share)
			var parts: Array = PARTS_K[_ax(c["id"])]
			var part := -1 if parts.is_empty() else part_of(c, _blast_dir(c, at), at, true)
			_predict_hit(c, dmg * (float((parts[part] as Array)[1]) if part >= 0 else 1.0), _blast_dir(c, at))


## LaserNet: Laser-class `c` is irradiating (charging, or it just fired): its firing animation
## starts `lead` s in (where the charge already is) and holds `hold` s from now unless refreshed.
func laser_firing(c: Dictionary, lead := 0.0, hold := LASER_FIRE_HOLD) -> void:
	if not balive_or(c, false) or bkind_or(c, null) != "laser":
		return
	var now := Time.get_ticks_msec() * 0.001
	c["lfu"] = maxf(float(c.get("lfu", 0.0)), now + hold)
	if not c.has("lfs"):
		c["lfs"] = fposmod(_bt - lead, BT_WRAP)
		c.erase("lre")
		_laser_write(c)


func _laser_anim(dt: float) -> void:
	_laser_anim_t -= dt
	if _laser_anim_t > 0.0 or lasers.is_empty():
		return
	_laser_anim_t = LASER_ANIM_EVERY
	if _laser_vat < 0:
		_laser_vat = 1 if BetaMeshes.laser_vat_on() else 0
	if _laser_vat == 0:
		return
	var now := Time.get_ticks_msec() * 0.001
	var lbi := -1
	var z := 0.0
	for c in lasers:
		var id: int = c["id"]
		if _alive[id] == 0:
			continue
		if _det[id] == 0 and not c.has("lfs") and not c.has("lre"):
			# (in its formation's mass, not firing: nearly all of them. _laser_write's answer, the formation's part once a run)
			var bi := _bl[id]
			if bi != lbi:
				lbi = bi
				z = _laser_drive(blobs[bi])
			var was = c.get("lcd")
			if was != null and was == Color(0.0, _cy(c, _lift[id]), z, float(_ph[id])):
				continue
			_laser_write(c)
			continue
		if not authority and (_det[c["id"]] != 0):
			# (a client: its walk after its group from how far the host's snapshots moved it, _laser_follow's c["lv"] on the host)
			var lp: Vector3 = c.get("lpp", _pos[c["id"]])
			var cp: Vector3 = _pos[c["id"]]
			c["lpp"] = cp
			var sp := Vector2(cp.x - lp.x, cp.z - lp.z).length() / LASER_ANIM_EVERY
			c["lv"] = lerpf(float(c.get("lv", 0.0)), sp if sp < LASER_FOLLOW_V * 2.0 else 0.0, 0.5)
		if c.has("lfs") and now > float(c.get("lfu", 0.0)):
			c.erase("lfs")
			c["lre"] = _bt
			c["lrt"] = now
		elif c.has("lre") and now - float(c["lrt"]) > 1.0:
			c.erase("lre")
		_laser_write(c)


func _revive(c: Dictionary) -> void:
	c.erase("pk")
	set_balive(c, true)
	set_bhp(c, maxf(_hp0(c["id"]) * 0.25, 0.5))
	c.erase("gq")
	_gz[c["id"]] = 0.0
	c.erase("dmx")
	c.erase("mvd")
	_laser_reset(c)
	var data := Color(0.0, 0.0, 0.0, float(_ph[c["id"]]))
	(_mmv[c["id"]] as MultiMesh).set_instance_custom_data(_idx[c["id"]], data)
	_cdm[int(c["id"])] = data
	(_ffv[c["id"]] as MultiMesh).set_instance_custom_data(_fi[c["id"]], data)
	if c.has("mv"):
		c.erase("mv")
		_place(c)  # (out of its corpse mesh's chunk, back into the live one)
	(blobs[bblob(c)]["pinned"] as Array).erase(c)  # (up again, it's a puppet: _puppet puts it in its place, and hides it when it's gone. Only a guest's dead are pinned: _die)
	revived += 1


func _smooth_stat(c: Dictionary, p: Vector3, dt: float) -> void:
	if not _sm_on or targets.is_empty() or dt <= 0.0:
		return
	var me: Vector3 = targets[0].pos
	var md := Vector2(p.x - me.x, p.z - me.z).length()
	if md > SNAP_MID and md < SNAP_RADIUS:
		var fv := Vector3(p.x - c.get("smp", p).x, 0.0, p.z - c.get("smp", p).z) / dt
		if c.has("smv"):
			_sm_fn += 1
			if (fv - (c["smv"] as Vector3)).length() > 8.0:
				_sm_fh += 1
		c["smv"] = fv
		c["smp"] = p
		return
	if md > 150.0:
		c.erase("smv")
		c["smp"] = p
		return
	var v := Vector3(p.x - c.get("smp", p).x, 0.0, p.z - c.get("smp", p).z) / dt
	if c.has("smv"):
		var dv := (v - (c["smv"] as Vector3)).length()
		_sm_acc += dv / dt
		_sm_n += 1
		if dv > 8.0:
			_sm_hitch += 1
	c["smv"] = v
	c["smp"] = p


func _smooth_report(dt: float) -> void:
	if not _sm_on:
		return
	_sm_t += dt
	if _sm_t >= 2.0:
		LogBatch.out("SMOOTHFAR samples %d hitches %d short %d of %d" % [_sm_fn, _sm_fh, _sm_short, _sm_ext_n])
		_sm_fn = 0
		_sm_fh = 0
		_sm_short = 0
		LogBatch.out("SMOOTH near-beta samples %d  mean|accel| %.1f m/s2  hitches %.1f/s (%.2f%%) | puppets %d (%.1f%% extrapolated)  delay %.0fms  jitter %.0fms | kills predicted %d confirmed %d revived %d" % [
			_sm_n, _sm_acc / maxf(_sm_n, 1), _sm_hitch / _sm_t, 100.0 * _sm_hitch / maxf(_sm_n, 1),
			_plist.size(), 100.0 * _sm_ext / maxf(_sm_ext_n, 1), snap_delay * 1000.0, _jit * 1000.0, predicted, confirmed, revived])
		_sm_t = 0.0
		_sm_n = 0
		_sm_acc = 0.0
		_sm_hitch = 0
		_sm_ext = 0
		_sm_ext_n = 0


func remote_killed(id: int) -> void:
	if id < 0 or id >= creatures.size():
		return
	var c: Dictionary = creatures[id]
	if balive(c):
		_die(c, _blasting > 0.0)
	elif c.has("pk"):
		c.erase("pk")  # the host agrees with the kill we predicted
		confirmed += 1


## A TSF self-destructing (host): every BETA within the radius dies, including any clinging to
## a mech caught in it. The nearest few burst in gore; the rest just die (cheap). Returns how many.
func blast_kill(at: Vector3, radius: float, by := 0) -> int:
	if not authority:
		return 0
	var n := 0
	mute_kills = true
	var list: Array = []
	for c in _active:
		var id: int = c["id"]
		if _alive[id] != 0 and not ((_fl[id] & F_LATCHED) != 0):  # (the arrays, not the accessors: a static call per BETA is ~5x a read, perf 2026-12-08)
			var d := (_pos[id] - at).length()
			if d < radius:
				list.append([d, c])
	for b in blobs:  # the formation's mass, if the blast is inside it
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		if absf(at.x - bp.x) > (b["ext"] as Vector2).x + radius or absf(at.z - bp.z) > (b["ext"] as Vector2).y + radius:
			continue
		for c in b["pending"]:
			var id: int = c["id"]
			if _alive[id] != 0 and _det[id] == 0:
				var w: Vector3 = bp + _off[id]
				var d := (w - at).length()
				if d < radius:
					list.append([d, c])
	list.sort_custom(func(x, y): return x[0] < y[0])
	for i in list.size():
		var c: Dictionary = list[i][1]
		if not balive(c) or c.has("_hp_k"):
			continue  # (_hp_k: a test's tougher Laser-class, --rs-clear-hp: the blast's kill radius doesn't take them)
		c["by"] = by
		c["dk"] = CAUSE_BLAST
		_die(c, i >= 18)
		n += 1
	for slot in latched.keys():
		var t = null
		for tt in targets:
			if tt.slot == slot:
				t = tt
		var p: Vector3 = t.sim_pos if t else Vector3(INF, 0, INF)
		if slot == by or Vector2(p.x - at.x, p.z - at.z).length() < radius:
			for c in latched[slot]:
				_fl[c["id"]] &= ~F_LATCHED
				_set_flag(c, F_LATCHED, false)
				set_bdet(c, true)
				set_bpos(c, Vector3(p.x, 0, p.z) if t else at)
				c["by"] = by
				c["dk"] = CAUSE_BLAST
				_die(c, true)
				n += 1
			latched[slot] = []
			latched_changed.emit(slot, 0)
	mute_kills = false
	return n


## A heavy bomb: every BETA within the radius is simply gone, no gore, no corpse, no sound,
## no network message. Runs on every machine from the same bombing seed. Returns how many.
func vaporise(at: Vector3, radius: float) -> int:
	var n := 0
	var r2 := radius * radius
	for b in blobs:
		var bp: Vector3 = b["pos"]
		if absf(at.x - bp.x) > (b["ext"] as Vector2).x + radius + 400.0 or absf(at.z - bp.z) > (b["ext"] as Vector2).y + radius + 400.0:
			continue
		for c in b["creatures"]:
			if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0):
				continue  # clingers ride with their pilot
			var w: Vector3 = bpos(c) if bdet(c) else bp + boff(c)
			if (w.x - at.x) * (w.x - at.x) + (w.z - at.z) * (w.z - at.z) < r2:
				set_balive(c, false)
				set_bdet(c, true)
				set_bpos(c, w)
				if c.has("swing"):
					(c["swing"]["mi"] as Node).queue_free()
					c.erase("swing")
					_pouncing.erase(c)  # (a pounce cut short: off the list too, or pounce_break trips on it)
					_set_flag(c, F_SWING, false)
				_hide(c)
				_puppet_remove(c)
				n += 1
	if n > 0:
		vaporised.emit(n)
	return n


## (diagnostic, --frontlog / --prof) The broad front's flanks (formations "line": SortieGen._wave_line):
## [living, broken off and hunting now, dead] over all of them.
func line_stats() -> Array:
	var alive := 0
	var dead := 0
	for b in blobs:
		if not b.get("line", false):
			continue
		for c in b["creatures"]:
			if balive(c):
				alive += 1
			else:
				dead += 1
	var act := 0
	for c in _active:
		if balive(c) and blobs[int(bblob(c))].get("line", false):
			act += 1
	return [alive, act, dead]


## Host, every LINE_EVERY: promote the dormant sections a pilot is nearing, let go the ones left behind.
func _line_watch() -> void:
	if _line_old:
		return
	if not _line_init:
		_line_init = true
		for bi in blobs.size():
			if blobs[bi].get("line", false):
				_line_bis.append(bi)
		if _line_log and not _line_bis.is_empty():
			var ls := []
			for bi in _line_bis:
				var bp: Vector3 = blobs[bi]["pos"]
				ls.append("h%d (%.0f, %.0f) %d" % [bi, bp.x, bp.z, (blobs[bi]["creatures"] as Array).size()])
			LogBatch.out("LINE %d dormant sections of the broad front: %s" % [_line_bis.size(), ", ".join(ls)])
	if _line_bis.is_empty():
		return
	var woke := false
	for bi in _line_bis:
		var b: Dictionary = blobs[bi]
		if b.get("gone", false):
			continue  # (carpeted)
		var bp: Vector3 = b["pos"]
		var rx := float(b["rx"])
		var rz := float(b["rz"])
		var dmin := INF
		for t in targets:
			if not t.alive or int(t.slot) >= Allies.SLOT_BASE:
				continue
			var sp: Vector3 = t.sim_pos
			var dx := maxf(absf(sp.x - bp.x) - rx, 0.0)
			var dz := maxf(absf(sp.z - bp.z) - rz, 0.0)
			dmin = minf(dmin, sqrt(dx * dx + dz * dz))
		if b.get("asleep", false):
			if dmin < LINE_WAKE_R and not woke:
				woke = true
				var t0 := Time.get_ticks_usec()
				_line_set(bi, true)
				line_wakes += 1
				line_section.emit(bi, true)
				if _line_log:
					LogBatch.out("LINE %.1f section h%d promoted: real BETA (%d), a pilot %.0f m off its edge (%.2f ms); %d promoted so far" % [Time.get_ticks_msec() / 1000.0, bi,
						(b["creatures"] as Array).size() - (b["pinned"] as Array).size(), dmin, (Time.get_ticks_usec() - t0) / 1000.0, line_wakes])
			continue
		if dmin < LINE_SLEEP_R or _hunting(bi):
			_line_far[bi] = 0.0
			continue
		var far := float(_line_far.get(bi, 0.0)) + LINE_EVERY
		_line_far[bi] = far
		if far >= LINE_SLEEP_T:
			_line_far.erase(bi)
			_line_set(bi, false)
			line_sleeps += 1
			line_section.emit(bi, false)
			if _line_log:
				LogBatch.out("LINE %.1f section h%d dormant again: no pilot within %.0f m for %.0f s" % [Time.get_ticks_msec() / 1000.0, bi, LINE_SLEEP_R, LINE_SLEEP_T])


## Is any of this formation's broken-off individuals hunting (active)?
func _hunting(bi: int) -> bool:
	for c in _active:
		if int(bblob(c)) == bi and balive(c):
			return true
	return false


## A section of the broad front real (awake) or dormant (asleep: still drawn where it stands).
func _line_set(bi: int, awake: bool) -> void:
	var b: Dictionary = blobs[bi]
	if awake:
		b["asleep"] = false
	else:
		sleep_blob(b)
	(b["node"] as Node3D).visible = not b.get("gone", false)


## Client: the host promoted (or let go) a section of the broad front.
func set_line_awake(bi: int, awake: bool) -> void:
	if bi < 0 or bi >= blobs.size() or not blobs[bi].get("line", false):
		return
	if awake == not blobs[bi].get("asleep", false):
		return
	_line_set(bi, awake)
	if awake:
		line_wakes += 1
	else:
		line_sleeps += 1
	if _line_log:
		LogBatch.out("LINE %.1f section h%d %s (the host's word)" % [Time.get_ticks_msec() / 1000.0, bi, "promoted: real BETA" if awake else "dormant again"])


## The carpet's sweep (Bombing.start_carpet): every living BETA of these groups (nest indices) is
## gone as vaporise() does it, bar any within spare_r of a point in `spare` (the ones on a pilot)
## and any clinging to one. One pass over those formations' lists: bulk, no per-kill work beyond
## hiding. Returns how many.
## `strip` (a carpet row, Bombing._carpet_strip): only what stands in it, {"o", "dir", "s0", "s1", "right", "w"}: s0 <= (pos - o).dir
## <= s1 and |(pos - o).right| <= w.
func vaporise_groups(groups: Array, spare: Array, spare_r: float, strip := {}) -> int:
	var n := 0
	var r2 := spare_r * spare_r
	var st := not strip.is_empty()
	var so: Vector3 = strip.get("o", Vector3.ZERO)
	var sd: Vector3 = strip.get("dir", Vector3.FORWARD)
	var sr: Vector3 = strip.get("right", Vector3.RIGHT)
	var s0 := float(strip.get("s0", 0.0))
	var s1 := float(strip.get("s1", 0.0))
	var sw := float(strip.get("w", 0.0))
	for b in blobs:
		if not (int(b.get("nest", -1)) in groups):
			continue
		var bp: Vector3 = b["pos"]
		if st:
			# (the whole formation clear of the strip: skipped without a look at its members)
			var bm := maxf(float(b["rx"]), float(b["rz"]))
			var bs := (bp - so).dot(sd)
			if bs < s0 - bm or bs > s1 + bm or absf((bp - so).dot(sr)) > sw + bm:
				continue
		if not st and b.get("asleep", false) and (b["pinned"] as Array).is_empty() and not _near_any(bp, float(b["rx"]) + spare_r, float(b["rz"]) + spare_r, spare):
			# A dormant section nobody ever broke off from, no pilot near it: gone in bulk (its node
			# hidden: no per-instance writes), its records marked dead.
			for c in b["creatures"]:
				if balive(c):
					set_balive(c, false)
					set_bdet(c, true)
					set_bpos(c, bp + boff(c))
					n += 1
			b["gone"] = true
			(b["node"] as Node3D).visible = false
			continue
		for c in b["creatures"]:
			if not balive(c) or ((_fl[c["id"]] & F_LATCHED) != 0):
				continue
			var w: Vector3 = bpos(c) if bdet(c) else bp + boff(c)
			if st:
				var ws := (w - so).dot(sd)
				if ws < s0 or ws > s1 or absf((w - so).dot(sr)) > sw:
					continue
			var keep := false
			for q in spare:
				var sq: Vector3 = q
				if (w.x - sq.x) * (w.x - sq.x) + (w.z - sq.z) * (w.z - sq.z) < r2:
					keep = true
					break
			if keep:
				continue
			set_balive(c, false)
			set_bdet(c, true)
			set_bpos(c, w)
			if c.has("swing"):
				(c["swing"]["mi"] as Node).queue_free()
				c.erase("swing")
				_pouncing.erase(c)  # (a pounce cut short: off the list too, or pounce_break trips on it)
				_set_flag(c, F_SWING, false)
			_hide(c)
			_puppet_remove(c)
			n += 1
	if n > 0:
		vaporised.emit(n)
	return n


static func _near_any(at: Vector3, hx: float, hz: float, pts: Array) -> bool:
	for q in pts:
		var p: Vector3 = q
		if absf(p.x - at.x) < hx and absf(p.z - at.z) < hz:
			return true
	return false


## Client: it latched onto a pilot (host_ms: when, by the host's clock). Snapshots taken
## before then that arrive late must not bring it back.
func remote_hidden(id: int, host_ms := -1) -> void:
	if id >= 0 and id < creatures.size():
		var c: Dictionary = creatures[id]
		if host_ms >= 0 and c.has("at") and int(c.get("pi", -1)) >= 0 and balive(c):
			# Mid-leap as drawn here (snap_delay behind the host): it flies on to the hull and
			# goes when the playback reaches the moment it latched on (_puppet), not ~0.2 s short.
			c["hid_t"] = _host_t(host_ms)
			c["hide_at"] = true
			return
		_hide_puppet(c, host_ms)


func _hide_puppet(c: Dictionary, host_ms := -1) -> void:
	c.erase("hide_at")
	_puppet_remove(c)
	if host_ms >= 0:
		c["hid_t"] = _host_t(host_ms)
	_hide(c)
	if c.has("at"):  # (taken off the board mid-leap: it latched on. Not in the air any more:
		# killed on the hull, it doesn't tumble out of the sky where it was last drawn)
		if _tlog_on:
			tl["c_air_s"] = float(tl["c_air_s"]) + float(c["at"])
			LogBatch.out("CLEAP #%d latched: %.2f s in the air, top lift %.1f m" % [c["id"], float(c["at"]), float(c.get("atop", 0.0))])
			c.erase("atop")
		c.erase("at")
		_lift[c["id"]] = 0.0
		_gz[c["id"]] = 0.0


## Host: the formations' places, every PACK_EVERY s: the ones that moved (and once more after they stop, so a guest doesn't
## run on past it) or changed state; all of them every PACK_FULL sends. u32 host ms, then 11 B each: u16 which, f32 x, f32 z,
## u8 state (1 awake, 2 engaged).
func blob_packets() -> Array:
	var n := blobs.size()
	if _pk_x.size() != n:
		_pk_x.resize(n)
		_pk_z.resize(n)
		_pk_mv.resize(n)
		_pk_st.resize(n)
		_pk_n = 0
	var full := _pk_n % PACK_FULL == 0
	_pk_n += 1
	var out: Array = []
	if not full and not pack_smooth:
		return out
	var buf: StreamPeerBuffer = null
	var k := 0
	for i in n:
		var b: Dictionary = blobs[i]
		var bp: Vector3 = b["pos"]
		var st := (0 if b.get("asleep", false) else 1) | (2 if b["engaged"] else 0)
		var mv := 1 if absf(bp.x - _pk_x[i]) + absf(bp.z - _pk_z[i]) > 0.02 else 0
		if not full and mv == 0 and _pk_mv[i] == 0 and st == _pk_st[i]:
			continue
		_pk_mv[i] = mv
		_pk_st[i] = st
		_pk_x[i] = bp.x
		_pk_z[i] = bp.z
		if buf == null or k >= PACK_PER_PACKET:
			buf = StreamPeerBuffer.new()
			buf.put_u32(Net.clock_ms() & 0xFFFFFFFF)
			out.append(buf)
			k = 0
		buf.put_u16(i)
		buf.put_float(bp.x)
		buf.put_float(bp.z)
		buf.put_u8(st)
		k += 1
	for i in out.size():
		out[i] = (out[i] as StreamPeerBuffer).data_array
	return out


func apply_blobs(data: PackedByteArray) -> void:
	if data.size() < 4:
		return
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	var ht := _host_t(buf.get_u32())
	var lnow := Time.get_ticks_usec() / 1000000.0
	if lnow - _snap_arr > 0.25:
		_ps_clk += 0 if _plist.is_empty() else 1
		_clock_sample(ht, lnow)  # (no BETA near enough for snapshots: a herd still far off comes in on these alone)
	while buf.get_position() + 11 <= data.size():
		var i := buf.get_u16()
		var x := buf.get_float()
		var z := buf.get_float()
		var st := buf.get_u8()
		if i >= blobs.size() or not is_finite(x) or not is_finite(z):
			continue
		var b: Dictionary = blobs[i]
		var bp: Vector3 = b["pos"]
		if b.get("asleep", false) and not b.get("hidden", false) and Vector2(x - bp.x, z - bp.z).length() > 0.5:
			_client_wake(b)  # (the host moves it: it's awake there, whatever woke it: a story's "wake" cue runs on the host only)
		elif b.get("asleep", false) and not b.get("hidden", false) and not b.get("line", false) and not b.has("drop") and st & 1:
			_client_wake(b)  # (... or it woke and stands where it was: a guest had such a Laser-class group neither drawn nor
			# boxed, found 2026-12-25. The broad front's sections and what's still falling have words of their own)
		b["engaged"] = st & 2 != 0
		if not pack_smooth or b.get("asleep", false) or not b.has("ntr"):
			b["pos"] = Vector3(x, bp.y, z)  # (not drawn, or its first: straight there)
			b["ntr"] = [ht, x, z]
			b["ntp"] = Vector2(x, z)
			continue
		var r: Array = b["ntr"]
		var m := r.size() - 3
		var gap := ht - float(r[m])
		if gap <= 0.0005:
			continue
		if Vector2(x - float(r[m + 1]), z - float(r[m + 2])).length() > PACK_JUMP_V * maxf(gap, PACK_EVERY):
			r.clear()
			b["pos"] = Vector3(x, bp.y, z)
			b["ntp"] = Vector2(x, z)
		r.append_array([ht, x, z])
		if r.size() > PACK_RING * 3:
			b["ntr"] = r.slice(3)


## Client, each tick before the formations are placed: every awake one to where the host had it at the playback clock. Far ones
## in fewer, bigger steps, as the host rolls them (Story._advance_groups): each step re-places all that left the mass.
func _play_packs(dt: float) -> void:
	if not pack_smooth or _rclock < 0.0:
		return
	var rt := _rclock + dt  # (_puppet moves the clock on by dt after this: the same moment for both)
	_pk_tick += 1
	var me := _guest_at()  # (humans is the host's list, empty here)
	for i in blobs.size():
		var b: Dictionary = blobs[i]
		if b.get("asleep", false) or not b.has("ntr"):
			continue
		var r: Array = b["ntr"]
		var m := r.size() - 3
		if m == 0:
			continue
		var bp: Vector3 = b["pos"]
		var was: Vector2 = b["ntp"]
		if absf(bp.x - was.x) + absf(bp.z - was.y) > 0.01:
			b.erase("ntr")  # (something else put it there, BetaDrop: it stays till the host's next word)
			continue
		var d2 := (bp.x - me.x) * (bp.x - me.x) + (bp.z - me.z) * (bp.z - me.z)
		if d2 > 500.0 * 500.0 and not in_zoom(bp):
			var every := 2 if d2 < ROLL_NEAR * ROLL_NEAR else (3 if d2 < 3000.0 * 3000.0 else 9)
			if (_pk_tick + i) % every != 0:
				continue
		var o := m
		while o > 0 and float(r[o]) > rt:
			o -= 3
		var x := float(r[o + 1])
		var z := float(r[o + 2])
		if o < m:
			var k := clampf((rt - float(r[o])) / maxf(float(r[o + 3]) - float(r[o]), 0.001), 0.0, 1.0)
			x = lerpf(x, float(r[o + 4]), k)
			z = lerpf(z, float(r[o + 5]), k)
		elif rt > float(r[m]):
			var k := minf(rt - float(r[m]), PACK_AHEAD) / maxf(float(r[m]) - float(r[m - 3]), 0.001)
			x += (x - float(r[m - 2])) * k
			z += (z - float(r[m - 1])) * k
		if absf(x - bp.x) + absf(z - bp.z) > 0.004:
			b["pos"] = Vector3(x, bp.y, z)
			var np: Vector3 = b["pos"]
			b["ntp"] = Vector2(np.x, np.z)


## --netstats on a guest: how evenly the formations move on screen. Per tick, each awake one's step within 1,200 m; "hop": over
## 1 m in a tick (60 m/s; none rolls that fast).
var _ps_n := 0
var _ps_hop := 0
var _ps_max := 0.0
var _ps_us := 0
var _ps_t := 0.0
var _ps_clk := 0  # times the formations' packets set the clock with broken-off BETA on screen (all in)
func _pack_stat(dt: float) -> void:
	var me := _guest_at()
	for b in blobs:
		if b.get("asleep", false):
			continue
		var p: Vector3 = (b["node"] as Node3D).position
		var d := p.distance_to(b.get("psp", p))
		b["psp"] = p
		if d < 0.001 or d > FACE_JUMP or Vector2(p.x - me.x, p.z - me.z).length() > ROLL_NEAR:
			continue
		_ps_n += 1
		_ps_max = maxf(_ps_max, d)
		if d > 1.0:
			_ps_hop += 1
	_ps_t += dt
	if _ps_t >= 2.0:
		LogBatch.out("PACKS moves %d  hops %d  biggest step %.2f m  formations' pass %.3f ms a tick  clock %d" % [_ps_n, _ps_hop, _ps_max, _ps_us / 1000.0 / (_ps_t / dt), _ps_clk])
		_ps_t = 0.0
		_ps_n = 0
		_ps_hop = 0
		_ps_max = 0.0
		_ps_us = 0


## Client: a formation the host has awake (it moves, or one of it went back into its mass) is awake
## here too: simulated as a puppet formation (its node follows the host's position) and drawn.
func _client_wake(b: Dictionary) -> void:
	if authority or not b.get("asleep", false) or b.get("gone", false):
		return
	b["asleep"] = false
	(b["node"] as Node3D).visible = true
