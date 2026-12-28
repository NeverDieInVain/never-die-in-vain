extends "res://scripts/allies_units.gd"
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 6: multiplayer: state packets, events, client puppets' updates
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.



## A rotary's pitch in a byte, a degree a step: -185 (over its back) to +70.
static func _mech_qg(g: float) -> int:
	return clampi(roundi(rad_to_deg(g) + 185.0), 0, 255)


static func _mech_dg(q: int) -> float:
	return deg_to_rad(q - 185.0)


static func _dq(q: int) -> float:
	return q / 2.0 - 16384.0


func _net_send(dt: float) -> void:
	_ev_t -= dt
	if _ev_t <= 0.0:
		_ev_t = 1.0 / EVENT_HZ
		if _evq.get_size() > 0:
			Net.send_ally_events(_evq.data_array)
			_evq.clear()
	_state_t -= dt
	if _state_t > 0.0:
		return
	_state_t = 1.0 / STATE_HZ
	var b := StreamPeerBuffer.new()
	b.put_u32(Net.clock_ms() & 0xFFFFFFFF)
	var any := false
	for u in vehicles:
		var mech := u.def.has("mech")
		var q := PackedInt32Array([_qxz(u.pos.x), _qxz(u.pos.z), int(fposmod(u.yaw, TAU) / TAU * 256.0) & 255,
			int(fposmod(u.turret, TAU) / TAU * 256.0) & 255, _mech_qg(u.gun) if mech else clampi(roundi((rad_to_deg(u.gun) + 10.0) * 3.0), 0, 255),
			clampi(roundi(u.speed * 4.0), 0, 255),
			(1 if u.alive else 0) | (2 if u.troops_out else 0) | (4 if u.stopped_t > 0.5 else 0) | (mini(u.latched, 7) << 3)
				| (64 if u.downed else 0) | (128 if u.down_side > 0.0 else 0) | (4 if u.downed and u.down_side == 0.0 else 0),
			(int(fposmod(u.mt1, TAU) / TAU * 256.0) & 255) if mech else 0, _mech_qg(u.mg1) if mech else 0])  # (the A-10's right rotary: its own lay, co-op 2026-11-07)
		var changed := absi(q[0] - u.sent[0]) > 1 or absi(q[1] - u.sent[1]) > 1 or q[2] != u.sent[2] or q[3] != u.sent[3] \
			or absi(q[4] - u.sent[4]) > 1 or q[5] != u.sent[5] or q[6] != u.sent[6] or q[7] != u.sent[7] or absi(q[8] - u.sent[8]) > 1
		if not changed and _t - u.sent_t < REFRESH:
			continue
		u.sent = q
		u.sent_t = _t
		b.put_u16(u.id)
		b.put_u16(q[0])
		b.put_u16(q[1])
		b.put_u8(q[2])
		b.put_u8(q[3])
		b.put_u8(q[4])
		b.put_u8(q[5])
		b.put_u8(q[6])
		if mech:
			b.put_u8(q[7])
			b.put_u8(q[8])
		any = true
		if b.get_size() > 1100:
			Net.send_ally_state(b.data_array)
			b = StreamPeerBuffer.new()
			b.put_u32(Net.clock_ms() & 0xFFFFFFFF)
			any = false
	if any:
		Net.send_ally_state(b.data_array)


## Client: the host's vehicle states.
func _apply_state(data: PackedByteArray) -> void:
	if authority or data.size() < 4:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u32()
	var n := data.size()
	while b.get_position() + 11 <= n:
		var id := b.get_u16()
		var x := _dq(b.get_u16())
		var z := _dq(b.get_u16())
		var yaw := b.get_u8() / 256.0 * TAU
		var tur := b.get_u8() / 256.0 * TAU
		var gq := b.get_u8()
		var spd := b.get_u8() / 4.0
		var fl := b.get_u8()
		if id >= vehicles.size():
			return  # (not ours: the rest can't be read - a mech's two more bytes or not)
		var u: Unit = vehicles[id]
		var gun := deg_to_rad(gq / 3.0 - 10.0)
		if u.def.has("mech"):
			gun = _mech_dg(gq)  # (the A-10's rotaries: down and over behind it, to -180)
			if b.get_position() + 2 > n:
				return
			u.net_t1 = b.get_u8() / 256.0 * TAU
			u.net_g1 = _mech_dg(b.get_u8())
		u.snap_pos = Vector3(x, 0, z)
		u.snap_yaw = yaw
		u.snap_speed = spd
		u.snap_t = _t
		u.want_turret = tur
		u.want_gun = gun
		u.flags = fl
		u.latched = (fl >> 3) & 7
		u.stopped_t = 1.0 if fl & 4 else 0.0
		if (fl & 2 != 0) != u.troops_out and u.troops_n > 0:
			_troops(u, fl & 2 != 0)
		if fl & 64 != 0 and not u.downed and u.walker:
			if fl & 4 != 0:
				_walker_knock(u, 0.0)
			else:
				_walker_fall(u, 1 if fl & 128 != 0 else 0)
		elif fl & 64 == 0 and u.downed and u.walker and u.alive and u.down_t >= 0.0:
			_walker_getup(u)
		if fl & 1 == 0 and u.alive:
			_destroy(u, "host")


## Client: the host's fire / intercept / destroyed events.
func _apply_events(data: PackedByteArray) -> void:
	if authority or data.size() < 4:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	b.get_u32()
	var n := data.size()
	while b.get_position() < n:
		var code := b.get_u8()
		match code:
			EV_FIRE:
				var id := b.get_u16()
				var w := b.get_u8()
				var at := Vector3(_dq(b.get_u16()), 0, _dq(b.get_u16()))
				at.y = b.get_16() / 4.0
				if id < vehicles.size() and vehicles[id].alive:
					var u: Unit = vehicles[id]
					var ws: Array = u.def.get("weapons", [])
					if w < ws.size():
						_start(u, w, ws[w], at)
			EV_INTERCEPT:
				var uid := b.get_u16()
				var sid := b.get_u16()
				var k := b.get_u8()
				for i in _pn:
					if _pu[i] == uid and _ps[i] == sid and _pk[i] == k:
						var age := _t - _pt0[i]
						var p := _pp0[i] + _pv0[i] * age + Vector3(0, -0.5 * GRAVITY * age * age, 0)
						if k == AL_K:
							_al_burst(p, false)  # (the host's Laser-class shot it down: its chaff scattered here too)
						_kill_proj(i, p, true)
						break
			EV_AL:
				var id := b.get_u16()
				var w := b.get_u8()
				var seq := b.get_u16()
				var at := Vector3(_dq(b.get_u16()), 0, _dq(b.get_u16()))
				at.y = b.get_16() / 4.0
				if id < vehicles.size() and vehicles[id].alive:
					_al_shot(vehicles[id], w, at, seq)
			EV_DEAD:
				var id := b.get_u16()
				if id < vehicles.size():
					_destroy(vehicles[id], "host")
			EV_A10RL:
				var id := b.get_u16()
				var mask := b.get_u8()
				if id < vehicles.size() and vehicles[id].alive and vehicles[id].walker is MechModel:
					var rk := A10Rack.near(vehicles[id].pos)
					if rk != null:
						if mask & 4:
							rk.restock()
						A10Reload.start(vehicles[id].walker, rk, [0, 1].filter(func(s): return mask & (1 << s)))
					if vehicles[id].mech_log:
						LogBatch.out("A10AI #%d t %.1f (client) the host's drum change: mask %d, %s" % [id, _t, mask, "at a stand" if rk != null else "NO STAND HERE"])
			_:
				return
