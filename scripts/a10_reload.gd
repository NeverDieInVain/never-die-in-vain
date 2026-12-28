class_name A10Reload
extends RefCounted
## THE A-10's DRUM CHANGE (the Developer 2026-11-08: "simple animations for it reaching up to the ammo compartment, reaching forward to
## a reloading area to grab another drum"; "it wouldn't carry a spare, it's just if it's near a reloading frame"; then "it reaches up with
## drum in hand, the old one falls / is pushed backwards off the shoulder and new one goes in its place"). At a stand (A10Rack) with a
## rotary low, one side at a time: the hand forward to the stand's near drum on that side, lifts it, brings it up over the shoulder in
## front of the old one (MechV3's druml / drumr node, a10_torso.py), end to end, and slides it back along its cradle: the old one is
## shoved off the back, tips over and falls (it bounces once and lies there a minute); the new one in its place; the arm back down. The
## new drum is the stand's plain unpainted one. Arms by MechModel.arm_ovr (IK, the torso's frame). Allies drives it (host: _mech_reload;
## clients: EV_A10RL) and refills the side as its drum seats (tick's return).

const T_TAKE := 1.5
const T_FRONT := 3.8  # the new one end to end with the old, in front of it
const T_SEAT := 5.3
const T_END := 6.3
const PUSH_F := 5.0 * A10Rack.SCALE  # m in front of its seat the new one starts its push (the drums 5.5 long x the stand's scale: just touching)
const TIP_AT := 2.4 * A10Rack.SCALE  # m the old one's shoved back before it tips off the cradle's back
## The hand's path, keys [t, what]: rest; rack (the stand's near drum, its near end); lift; swing (up, ahead of the housing); front
## (on top of the new drum, it in front of the old); up (on top of it seated: pushed back along the cradle); rest.
const KEYS := [[0.0, "rest"], [1.25, "rack"], [1.7, "rack"], [2.2, "lift"], [3.1, "swing"], [T_FRONT, "front"], [T_SEAT, "up"], [T_END, "rest"]]
const FLY_LIFE := 60.0
const FLY_MAX := 12
const DRUM_R := 1.47 * A10Rack.SCALE

static var _fly: Array = []  # thrown drums: {mi, vel, spin, life, bounced}
static var _snd := {}


static func busy(m: MechModel) -> bool:
	var s: Dictionary = m.style_state.get("a10_rl", {})
	return not s.is_empty() and (int(s["side"]) >= 0 or not (s["queue"] as Array).is_empty())


## Change the drums of `sides` (0 left, 1 right) at `rack`; already at it, they're queued.
static func start(m: MechModel, rack: A10Rack, sides: Array) -> void:
	if rack == null or not m.style_state.has("a10_drums"):
		return
	if not m.style_state.has("a10_rl"):
		m.style_state["a10_rl"] = {"queue": [], "side": -1, "t": 0.0, "rack": null, "slot": -1, "carry": null, "old": null, "off0": Vector3.ZERO, "b0": Basis.IDENTITY}
	var s: Dictionary = m.style_state["a10_rl"]
	s["rack"] = rack
	for i: int in sides:
		if i != int(s["side"]) and not (s["queue"] as Array).has(i):
			(s["queue"] as Array).append(i)


## Stop (it's down, dead): the arms let go; a drum in hand drops.
static func stop(m: MechModel) -> void:
	var s: Dictionary = m.style_state.get("a10_rl", {})
	if s.is_empty():
		return
	for k in ["carry", "old"]:
		var c: MeshInstance3D = s.get(k)
		if c != null and is_instance_valid(c):
			_throw(m, c, m.global_basis * Vector3(0, -1, 0), Vector3(1.0, 0.0, 0.0))  # (let go: it drops)
		s[k] = null
	s["side"] = -1
	(s["queue"] as Array).clear()
	m.arm_ovr_w[0] = 0.0
	m.arm_ovr_w[1] = 0.0


## Each frame (Allies, the machine near or far): the change going on and the thrown drums. Returns the side whose new drum just
## seated, or -1.
static func tick(m: MechModel, dt: float) -> int:
	_tick_fly(dt)
	var s: Dictionary = m.style_state.get("a10_rl", {})
	if s.is_empty():
		return -1
	var i := int(s["side"])
	if i < 0:
		if (s["queue"] as Array).is_empty():
			return -1
		i = int((s["queue"] as Array).pop_front())
		var rack: A10Rack = s["rack"]
		if rack == null or not is_instance_valid(rack) or not rack.has_drum(i):
			return -1
		s["side"] = i
		s["t"] = 0.0
		s["slot"] = -1
	var was: float = s["t"]
	var t := was + dt
	s["t"] = t
	var drums: Array = m.style_state["a10_drums"]
	var dn := drums[i] as Node3D
	var rack: A10Rack = s["rack"]
	var out := -1
	var tg := m.torso.global_transform
	var inv := tg.affine_inverse()
	var slot_b := (inv.basis * dn.global_basis).orthonormalized()  # (the drum's seat, the torso's frame)
	var off_up := (inv * dn.global_position) - _key(m, s, i, "up")  # (the drum's middle off the palm, on top of it seated)
	if was < T_TAKE and t >= T_TAKE and rack != null and is_instance_valid(rack):  # (off the stand)
		var k := rack.slot_for(i)
		if k >= 0:
			var rd := rack.drums[k]
			var c := MeshInstance3D.new()
			c.mesh = rd.mesh
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.add_child(c)
			s["carry"] = c
			s["off0"] = (inv * rd.global_position) - (inv * _palm_w(m, i))
			s["b0"] = (inv.basis * rd.global_basis).orthonormalized()
			s["slot"] = k
			rd.visible = false
			_play(m, "res://audio/sfx/ac36_clank_2.wav", rd.global_position, 0.0)
	var c2: MeshInstance3D = s["carry"]
	if c2 != null and is_instance_valid(c2):
		# (in the hand: level with the body, not turning with the forearm; round onto its seat's line as it comes up, the last moment
		# slid home exactly)
		var kk := smoothstep(T_TAKE + 0.4, T_FRONT, t)
		var off: Vector3 = (s["off0"] as Vector3).lerp(off_up, kk)
		var cb: Basis = (s["b0"] as Basis).slerp(slot_b, kk)
		var at := _palm_w(m, i) + tg.basis * off
		at = at.lerp(dn.global_position, smoothstep(T_SEAT - 0.3, T_SEAT, t))
		c2.global_transform = Transform3D((tg.basis.orthonormalized() * cb).scaled(Vector3.ONE * A10Rack.SCALE), at)  # (the stand's drum, at its scale)
		if t >= T_FRONT - 0.3 and int(s["slot"]) >= 0:
			# The old one shoved back along the cradle ahead of it, end to end; far enough, it tips off the back and falls.
			var old: MeshInstance3D = s.get("old")
			if old == null and dn.visible:
				var mi := _drum_mi(dn)
				if mi != null:
					old = MeshInstance3D.new()
					old.mesh = mi.mesh
					old.material_override = mi.material_override
					old.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					m.add_child(old)
					old.global_transform = dn.global_transform
					s["old"] = old
				dn.visible = false
			if old != null and is_instance_valid(old):
				var back := tg.basis.z.normalized()
				var disp := maxf((at - dn.global_position).dot(back) + PUSH_F, 0.0)
				old.global_transform = Transform3D(dn.global_basis, dn.global_position + back * disp)
				if disp >= TIP_AT:
					_throw(m, old, back * 3.5 + m.global_basis.y * 0.6, Vector3(2.2, 0.0, 0.0))  # (tipping over backwards)
					s["old"] = null
					_play(m, "res://audio/sfx/mag_release_1.mp3", dn.global_position, -2.0)
	if was < T_SEAT and t >= T_SEAT:  # (seated: the stand's plain drum on the shoulder from now on)
		if c2 != null and is_instance_valid(c2):
			if int(s["slot"]) >= 0:
				_seat_plain(m, dn, c2.mesh)
				out = i
			c2.queue_free()
		s["carry"] = null
		var old2: MeshInstance3D = s.get("old")
		if old2 != null and is_instance_valid(old2):
			_throw(m, old2, tg.basis.z * 3.5, Vector3(2.2, 0.0, 0.0))
		s["old"] = null
		dn.visible = true
		_play(m, "res://audio/sfx/latch_1.mp3", dn.global_position, 2.0)
	# the arm
	var w := smoothstep(0.0, 0.6, t) * (1.0 - smoothstep(T_SEAT + 0.2, T_END, t))
	m.arm_ovr_w[i] = w
	m.arm_ovr[i] = _palm(m, s, i, t)
	m.arm_ovr_hint[i] = Vector3(-0.8 if i == 0 else 0.8, -0.3, -0.7)  # (the elbow out and forward: the arm comes up the housing's front)
	if t >= T_END:
		m.arm_ovr_w[i] = 0.0
		s["side"] = -1
	return out


## The hand's place now (the torso's frame), along KEYS, smooth between them.
static func _palm(m: MechModel, s: Dictionary, i: int, t: float) -> Vector3:
	var a := 0
	while a < KEYS.size() - 2 and t >= float(KEYS[a + 1][0]):
		a += 1
	var t0 := float(KEYS[a][0])
	var t1 := float(KEYS[a + 1][0])
	var k := smoothstep(0.0, 1.0, clampf((t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0))
	return _key(m, s, i, String(KEYS[a][1])).lerp(_key(m, s, i, String(KEYS[a + 1][1])), k)


static func _key(m: MechModel, s: Dictionary, i: int, what: String) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	var sh: Vector3 = m.rig["arm"]
	sh.x *= side
	var inv := m.torso.global_transform.affine_inverse()
	var d: Vector3 = inv * (m.style_state["a10_drums"][i] as Node3D).global_position
	var up := d + Vector3(side * 0.2, 1.45, 0.6)  # (on top of the drum, a little behind its middle: pressing it back along the cradle)
	match what:
		"rest":
			return sh + Vector3(side * 0.6, -6.2, -0.4)
		"up":
			return up
		"front":
			return up + Vector3(0.0, 0.3, -PUSH_F)
		"swing":
			return sh + Vector3(side * 2.6, 4.6, -2.4)
		"rack", "lift":
			var rack: A10Rack = s["rack"]
			var p := sh + Vector3(0.0, -4.0, -5.0)
			if rack != null and is_instance_valid(rack):
				var k := int(s["slot"]) if int(s["slot"]) >= 0 else rack.slot_for(i)
				if k >= 0:
					var rd := rack.drums[k]
					# (the near end's top rim: the end towards it, the stand's +z)
					p = inv * (rd.global_transform * Vector3(0.0, A10Rack.DRUM_R * 0.55, A10Rack.DRUM_L * 0.5 - 0.3))
			if what == "lift":
				p += inv.basis * Vector3(0, 1.8, 0) + Vector3(0, 0, 0.8)
			return p
	return up


## The palm's place in the world (the forearm's end: MechModel._grip).
static func _palm_w(m: MechModel, i: int) -> Vector3:
	return m.forearms[i].global_transform * m._grip


## The merged drum mesh on the shoulder's node (MechModel._merge_parts: a MeshInstance child).
static func _drum_mi(dn: Node3D) -> MeshInstance3D:
	for c in dn.get_children():
		if c is MeshInstance3D:
			return c
	return null


## From now on the shoulder carries the plain drum (the painted one's mesh gone).
static func _seat_plain(m: MechModel, dn: Node3D, mesh: Mesh) -> void:
	for c in dn.get_children():
		if c is MeshInstance3D:
			m._part_mis.erase(c)
			c.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * A10Rack.SCALE  # (the stand's drum mesh is the old build's size)
	dn.add_child(mi)


static func _throw(m: MechModel, c: MeshInstance3D, vel: Vector3, spin := Vector3.INF) -> void:
	var g := c.global_transform
	c.get_parent().remove_child(c)
	m.add_child(c)
	c.top_level = true
	c.global_transform = g
	if spin == Vector3.INF:
		spin = Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(2.0, 3.5) * signf(vel.dot(m.global_basis.x)))
	_fly.append({"mi": c, "vel": vel, "spin": spin, "life": FLY_LIFE, "bounced": false})
	while _fly.size() > FLY_MAX:
		var o: Dictionary = _fly.pop_front()
		if is_instance_valid(o["mi"]):
			(o["mi"] as Node).queue_free()


static func _tick_fly(dt: float) -> void:
	if _fly.is_empty():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var gm := tree.root.get_node_or_null(^"/root/Game")
	var o: Vector3 = gm.origin if gm != null else Vector3.ZERO
	for k in range(_fly.size() - 1, -1, -1):
		var f: Dictionary = _fly[k]
		var mi: MeshInstance3D = f["mi"]
		f["life"] = float(f["life"]) - dt
		if not is_instance_valid(mi) or float(f["life"]) <= 0.0:
			if is_instance_valid(mi):
				mi.queue_free()
			_fly.remove_at(k)
			continue
		var v: Vector3 = f["vel"]
		if v == Vector3.ZERO:
			continue  # (lying there)
		v.y -= 9.8 * 1.4 * dt
		var p := mi.global_position + v * dt
		var gy := Terrain.height(p.x + o.x, p.z + o.z) - o.y + DRUM_R
		if p.y <= gy:
			p.y = gy
			if not bool(f["bounced"]):
				f["bounced"] = true
				v = Vector3(v.x * 0.45, absf(v.y) * 0.28, v.z * 0.45)
				f["spin"] = (f["spin"] as Vector3) * 0.5
				_play_at(mi, "res://audio/sfx/crash_impact_1.mp3", 4.0)
			else:
				v = Vector3.ZERO
				var ax := mi.global_basis.z
				ax.y = 0.0
				ax = ax.normalized() if ax.length_squared() > 0.001 else Vector3.BACK
				mi.global_basis = Basis(Vector3.UP.cross(ax), Vector3.UP, ax)  # (on its side: its axis level)
		else:
			var sp: Vector3 = f["spin"]
			mi.global_basis = mi.global_basis.orthonormalized() * Basis(sp.normalized(), sp.length() * dt)
		mi.global_position = p
		f["vel"] = v


static func _play(m: MechModel, path: String, at: Vector3, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = Game.sfx_bus()
	p.stream = _stream(path)
	if p.stream == null:
		p.free()
		return
	p.volume_db = db
	p.unit_size = 60.0
	p.max_distance = 900.0
	p.pitch_scale = randf_range(0.55, 0.65)  # (a drum the size of a car: low)
	m.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


static func _play_at(mi: Node3D, path: String, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = Game.sfx_bus()
	p.stream = _stream(path)
	if p.stream == null:
		p.free()
		return
	p.volume_db = db
	p.unit_size = 60.0
	p.max_distance = 900.0
	p.pitch_scale = randf_range(0.6, 0.75)
	mi.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


static func _stream(path: String) -> AudioStream:
	if not _snd.has(path):
		_snd[path] = load(path) if ResourceLoader.exists(path) else null
	return _snd[path]
