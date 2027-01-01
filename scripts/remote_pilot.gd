class_name RemotePilot
extends Node3D
## Another pilot's mech (a human on another machine, or on a client an AI wingman the host
## flies), driven by their state messages. Positions are buffered and drawn a little in the
## past (`delay`: about two send intervals plus the measured jitter) so motion stays smooth
## between packets. Exposes the same fields the swarm, HUD and radar read from a local
## PilotMech: slot, pos, vel, agl, alive, yaw, stance.
##
## `pos` is where we DRAW them (delayed). `sim_pos` is our best guess at where they really are
## right now on their own machine: the newest packet carried forward on its velocity for the
## packet's age (time since it arrived + half the round trip), at most MAX_LEAD. The host's
## BETA hunt, bite, trample and swing at sim_pos, so a remote pilot is judged where they are,
## not where they were 100-300 ms ago.

const MAX_LEAD := 0.2

var slot := 2
var callsign := "02"
var flight := "wing"  # which flight (THE TSF CHOICE, MechModel.style_for): set before setup(), as the host's Wingman's
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var agl := 0.0
var yaw := 0.0
var roll := 0.0
var stance := 1.0
var haf := false  # High Altitude Flight (state bit 2048)
var sim_pos := Vector3.ZERO
var delay := 0.1  # playback delay behind the newest packet (s), from the measured jitter
var _jit := 0.0  # smoothed arrival jitter (s)
var _interval := 1.0 / 30.0  # smoothed send interval (s)
var _newest_t := -1.0  # sender's clock on the newest packet
var _last_arr := 0.0  # local time it arrived (s)
var _newest_p := Vector3.ZERO
var noe := true
var alive := true
var grounded := false
var model: MechModel
var _falls_heard := 0  # (PilotMech.mate_steps: the model's footfalls already stomped, the metres since the last)
var _step_m := 0.0
var _buf: Array = []  # [time, pos, vel, yaw, roll, stance, throttle]
var _clock := 0.0
var _wrecked := false
var locked_out := false  # command locked them out (scripts/misconduct.gd): powered down, standing; never a wreck
var latched := 0
var phase := "mech"  # mech | pod | foot
var carried_by = null  # (THE POD CARRY, "podc": whose hand this pod is in: drawn there)
var carried_hand := 0
var pod_saved := false
var downed := false  # their machine is lying on its side: where the pilot is (from their state)
var pinned := false  # pinned under Tank-class (state bit PilotMech.PINNED_BIT): down, not out; the wing shoots them off first
var cause := ""
var _out := false  # the pilot left the machine: the model stays behind where it was
var _on_deck := false  # (GroundRide: riding on a vehicle)
var _board := 0  # boarding bits from their state (4096 hatch open, 8192 lift down): cosmetic
## Boarding B from their state (PilotMech.board_code, NET_PROTOCOL 72): the timeline, its time as sent, and ours (run
## on between packets), the walk-in's start and the rider's own figure (BoardingB.rider; cosmetic).
var _bcode := Vector2.ZERO
var _bmode := ""
var _bt := 0.0
var _b_from := Vector3.INF
var _b_fig: Node3D
static var _boardlog := "--boardlog" in OS.get_cmdline_user_args()  # (tests: REMOTE BOARD lines as their boarding moves on)
var _b_rider_seen := false
var _hatch := 0.0
var _lift := 0.0
var _pod: Node3D
var _figure: Node3D
const ScooterModel = preload("res://scripts/evac_scooter_model.gd")
const RideModel = preload("res://scripts/evac_ride_model.gd")
const Rides = preload("res://scripts/evac_rides.gd")
var scooter: ScooterModel
var _prev_vel := Vector3.ZERO
var _sword_held_since := -1.0
var _hd_was := false  # (their hard dash as drawn: its kick heard once, its plant's skid on the legs)
var _hs_was := 0.0
var _trail_t := 0.0
var _reload_bits := 0  # which rifles were reloading in the last state (1 left, 2 right)


func set_latched(n: int, parts := PackedByteArray()) -> void:
	latched = n
	model.set_clingers(n, parts, Game.swarm.latched_seeds(slot) if Game.swarm != null else PackedFloat32Array())  # (the host's: a client's has none, plain looks)


func clinger_points() -> Array:
	return model.clinger_points() if alive and not _out else []


func setup(p_slot: int, col: Color, livery := {}) -> void:
	slot = p_slot
	callsign = "0%d" % slot
	# (THE TSF CHOICE: a human's own model as its machine sent it (Net.style_of: it was drawn as the viewer's default); an AI
	# pilot's by the same who as the host's machine for this slot, so every machine in co-op picks the same)
	var own_style := Net.style_of(slot) if Net.is_human(slot) and MechModel.forced_style() == "" else ""
	own_style = Training.machine_for(own_style)  # (a tutorial: their A-10 is a Gekishin here too, as it is on their own PC)
	model = MechModel.new(col, Color(0.18, 0.22, 0.3), false, livery, slot, own_style if own_style != "" else MechModel.style_for({"slot": slot, "flight": flight, "role": "player" if Net.is_human(slot) else "wingman"}))
	add_child(model)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_a10 = MechModel.is_a10(model.style)
	if _a10:
		A10Guns.watch[slot] = model  # (its rounds heard off its rotaries: their barrels spin here, _a10_guns)
	AuxPylons.watch[slot] = model  # (THE EXTRA PYLON ARMS: its rounds heard off them, out and turned to them here; nothing without them)


## data: see PilotMech.pack_state().
func receive(data: PackedFloat32Array) -> void:
	if data.size() < 16:
		return
	var p := Vector3(data[1], data[2], data[3])
	var v := Vector3(data[4], data[5], data[6])
	var t: float = data[0]
	if t <= _newest_t:
		return  # older than one we already have (reordered on the way)
	var lnow := Time.get_ticks_usec() / 1000000.0
	if _newest_t >= 0.0:
		var d := (lnow - _last_arr) - (t - _newest_t)  # arrival spacing vs send spacing
		_jit += (absf(d) - _jit) / 16.0
		_interval = lerpf(_interval, clampf(t - _newest_t, 0.01, 0.2), 0.1)
	_last_arr = lnow
	_newest_t = t
	_newest_p = p
	delay = clampf(2.0 * _interval + 2.0 * _jit + 1.0 / maxf(Engine.get_frames_per_second(), 10.0), 0.06, 0.3)  # (+ a frame: packets are read between frames)
	if _buf.is_empty():
		_clock = t - delay
		pos = p
	else:
		# Nudge the playback clock gently towards (newest - delay) on every packet: no
		# sudden jumps, and it settles within about a second.
		var err := (t - delay) - _clock
		_clock += err if absf(err) > 0.5 else err * 0.05
	var crouching := data.size() >= 18 and (int(data[16]) & 1024) != 0
	var hard_dash := data.size() >= 18 and (int(data[16]) & PilotMech.HD_BIT) != 0  # (NET_PROTOCOL 76: a hard dash under way)
	var brace: bool = hard_dash and crouching and data[15] < 0.5 and absf(v.length() - 1.0) < 0.02  # (THE LATCH, in the bits and velocity slots they already send: PilotMech.pack_state)
	_buf.append([t, p, v, data[7], data[8], data[9], data[10], data[15] > 0.5 and data[12] < 0.5, crouching, hard_dash, brace])
	while _buf.size() > 20:
		_buf.pop_front()
	vel = v
	alive = data[11] > 0.5
	noe = data[12] > 0.5
	agl = data[13]
	grounded = data[15] > 0.5
	if data.size() >= 18:
		model.broken = int(data[16]) & 255
		if data.size() >= 21:
			model.pintle_state = int(data[20])  # (NET_PROTOCOL 9: the pintles jammed / torn off)
		if data.size() >= 29 + Weapons.AUTO_NET:  # (PINTLE AUTO: each pylon gun's own lay and the arm's layout, Weapons.auto_net: NET_PROTOCOL 95)
			for gi in 2:
				var ad: Array = Weapons.auto_decode(data, 29, gi)
				_auto_want[gi] = ad[0]
				model.pyl_slot[gi] = ad[1]
		var kh0: int = model.knife_hand
		MechModel.cqb_net_apply(model, data, 29 + Weapons.AUTO_NET if data.size() >= 29 + Weapons.AUTO_NET + MechModel.CQB_NET else -1)  # (the knife, the punches, the hand's grab)
		if SwordCqb.LOG and model.knife_hand != kh0:
			LogBatch.out("REMOTE KNIFE slot %d: hand %d" % [slot, model.knife_hand])
		# (THE CHAMBERED BLADE, docs/MP_AUDIT.md 2: its progress comes + SWORD_HOLD_U while the cut's held at the top of its
		# wind-up. It was played on here between packets: the cut swung on, snapped back and swung again; walking with it slid)
		var hold: bool = data.size() >= 23 and data[22] >= PilotMech.SWORD_HOLD_U - 0.5
		if data.size() >= 29:
			_sword2_in(int(data[27]), fmod(data[28], PilotMech.SWORD_HOLD_U) if data[28] >= PilotMech.SWORD_HOLD_U - 0.5 else data[28])  # (first: the first's one-handed grip follows it: NET_PROTOCOL 90)
		if data.size() >= 23:
			_sword_in(int(data[21]), data[22] - PilotMech.SWORD_HOLD_U if hold else data[22])
		if hold and _sword_drawn:
			model.sword_play = false  # (held: nothing plays on till the packets say it's let go)
			model.sword_u = data[22] - PilotMech.SWORD_HOLD_U
			if data.size() >= 29 and model.sword2_held:
				model.sword2_u = fmod(data[28], PilotMech.SWORD_HOLD_U)
		# Use the sender's clock so jitter does not turn a tap into a walk.
		if not hold or not _sword_drawn:
			_sword_held_since = -1.0
		elif _sword_held_since < 0.0:
			_sword_held_since = t
		var walking := t - _sword_held_since > SwordCqb.CHAMBER_WALK_WAIT and Vector2(vel.x, vel.z).length() > SwordCqb.CHAMBER_WALK_V
		var hwalk: bool = hold and _sword_drawn and (walking or hard_dash or not grounded)
		if hwalk != bool(model.get_meta("gs_walk", false)):
			model.set_meta("gs_walk", hwalk)  # (chambered and moving: the legs walk, the arms keep the chamber, as on its own screen)
		downed = (int(data[16]) & 256) != 0
		model.pintles_out = (int(data[16]) & 512) != 0
		haf = (int(data[16]) & 2048) != 0  # High Altitude Flight: the prone pose
		pinned = (int(data[16]) & PilotMech.PINNED_BIT) != 0
		locked_out = locked_out or (int(data[16]) & PilotMech.LOCKOUT_BIT) != 0
		if data.size() >= 25:  # (the Type-92's block: NET_PROTOCOL 51)
			var sc := int(data[24])
			model.shield_block = sc == PilotMech.SHIELD_UP
			model.shield_broken = sc == PilotMech.SHIELD_BROKEN
			if sc == PilotMech.SHIELD_GONE and model.shield_fitted and not model.shield_gone:
				ShieldBlock.melt(model, pos)  # (melted or torn off on its own machine: off the arm here too, it stayed on)
		model.down_lethal = downed
		var fall: Array = MechModel.fall_of(int(data[23])) if data.size() >= 24 and int(data[23]) > 0 else ["pounce" if pinned else "blow", Vector3.ZERO]
		model.fall_kind = fall[0]  # (by cause, the way it was hit: NET_PROTOCOL 43)
		model.fall_from = fall[1]
		model.fallen = downed or pinned
		var ph0 := phase
		phase = ["mech", "pod", "foot"][clampi(int(data[17]), 0, 2)]
		if phase == "pod" and ph0 == "mech" and Net.is_host() and Game.swarm != null:
			# (Ejected: its own request has shaken them off (LastResort), but that and this packet don't arrive together: whatever
			# latched onto the machine in between stayed on the pilot's slot, so on the pod. The Developer 2026-12-16.)
			Game.swarm.shake_off(slot, 99)
		_board = int(data[16]) & (4096 | 8192)
		_bcode = Vector2(data[25], data[26]) if data.size() >= 27 else Vector2.ZERO
		if phase == "foot" and alive and _bcode.x < 0.0:
			var ride := Rides.kind(-1 - roundi(_bcode.x))
			if scooter == null or scooter.kind != ride:
				if scooter != null:
					scooter.queue_free()
				scooter = ScooterModel.new() if ride == Rides.SCOOTER else RideModel.new(ride)
				add_child(scooter)
				scooter.build(PilotFigure.look_of(self))
		elif scooter != null:
			scooter.queue_free()
			scooter = null
	model.aim = Vector2(data[14], data[18] if data.size() >= 19 else 0.0)  # (the model's arms ease onto it)
	if data.size() >= 20:  # rifle reloads: start the arm's reload animation as one begins
		var bits := int(data[19])
		for i in 2:
			if ((bits >> i) & 1) == 1 and ((_reload_bits >> i) & 1) == 0:
				model.start_reload(i, float(Equipment.gun_stats(Livery.gun_of(model.livery, i)).get("reload", Weapons.RELOAD_TIME)))  # (that hand's own gun's: list item 40)
		_reload_bits = bits
	_update_sim()


func _physics_process(_dt: float) -> void:
	if _newest_t >= 0.0:
		_update_sim()
	else:
		sim_pos = pos  # nothing heard yet: where they were placed at the start


## Under its own power: down, pinned or a wreck it isn't going anywhere (no running on ahead
## of the last packet on its last speed: that slid lying machines along the ground).
func _moving() -> bool:
	return alive and not downed and not pinned


func _update_sim() -> void:
	var peer := Net.peer_of_slot(slot) if Net.is_host() else 1
	var age := Time.get_ticks_usec() / 1000000.0 - _last_arr + Net.rtt_s(peer) * 0.5
	var lead := clampf(age, 0.0, MAX_LEAD) if _moving() else 0.0
	sim_pos = _newest_p + vel * lead
	sim_pos.y = maxf(sim_pos.y, Terrain.height(sim_pos.x, sim_pos.z))


var _auto_want: Array = [Vector3.ZERO, Vector3.ZERO]  # (PINTLE AUTO: the lays last heard, eased onto between packets)
var _auto_log := "--pintleautolog" in OS.get_cmdline_user_args()
var _auto_log_t := 0


func _process(dt: float) -> void:
	PilotMech.mate_steps(self, dt)
	for gi in 2:
		var aw: Vector3 = _auto_want[gi]
		var cur: Vector3 = model.pyl_auto_dir[gi]
		model.pyl_auto_dir[gi] = aw if aw == Vector3.ZERO or cur == Vector3.ZERO else cur.slerp(aw, 1.0 - exp(-12.0 * dt)).normalized()
	if _auto_log and Time.get_ticks_msec() - _auto_log_t > 1000 and (model.pyl_slot[0] >= 0.0 or model.pyl_slot[1] >= 0.0):  # (tests: --pintleautolog)
		_auto_log_t = Time.get_ticks_msec()
		LogBatch.out("REMOTE PINTLE AUTO slot %d: pintle %s t87 %s rig %s jian %s deploy %.2f out %s v3_pint %d visible %s  want %.2f/%.2f  u %.2f/%.2f k %.2f/%.2f  lay %s %s" % [slot, String(model.livery.get("pintle", "?")), str(model.style_state.get("v3_t87", [])), String(model.livery.get("rig", model.livery.get("model", "?"))), MechV3.jian(model), model.pintle_deploy.x, model.pintles_out, (model.style_state.get("v3_pint", []) as Array).size(), model.is_visible_in_tree(), model.pyl_slot[0], model.pyl_slot[1], model.pyl_slot_u[0], model.pyl_slot_u[1], model.pyl_slot_k[0], model.pyl_slot_k[1], model.pyl_auto_dir[0], model.pyl_auto_dir[1]])
	if _buf.is_empty():
		return
	_clock += dt  # (receive() keeps it about `delay` behind the newest packet)
	# The last packet at or before our playback time, and the one after it.
	var i := -1
	for j in _buf.size():
		if float(_buf[j][0]) <= _clock:
			i = j
	var a: Array
	var b: Array
	var k := 0.0
	if i < 0:
		a = _buf[0]
		b = _buf[0]
		pos = a[1]
	elif i == _buf.size() - 1:
		# Ran past the newest packet: extrapolate a little on its velocity.
		a = _buf[i]
		b = _buf[i]
		pos = (a[1] as Vector3) + (a[2] as Vector3) * (minf(_clock - float(a[0]), 0.25) if _moving() else 0.0)
	else:
		a = _buf[i]
		b = _buf[i + 1]
		k = clampf((_clock - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
		pos = (a[1] as Vector3).lerp(b[1], k)
	yaw = lerp_angle(float(a[3]), float(b[3]), k)
	roll = lerp_angle(float(a[4]), float(b[4]), k)
	stance = lerpf(float(a[5]), float(b[5]), k)
	if carried_by != null and is_instance_valid(carried_by):
		pos = PodCarry.pod_at(carried_by, carried_hand, phase == "foot")  # (in a hand: exactly in it, on every screen, from the carrier it can see)
	elif not SupportCarry.held.is_empty():
		var sc := SupportCarry.place(self)
		if sc != Vector3.INF:
			pos = sc  # (THE SUPPORT CARRY: held, or the second carrier: placed from the first, on every screen)
	position = pos
	# (Down or getting up, the model plays it on a yaw-only basis laid along the slope it's
	# lying on: not the pilot's roll too. A wreck on the ground lies along it as well.)
	if model.down_active() or (not alive and phase == "mech" and agl < 1.0):
		basis = MechModel.ground_basis(yaw, Terrain.normal(pos.x, pos.z), model.lie_weight() if alive else 1.0)
	else:
		basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
		if phase == "mech" and alive:  # (rolled about the cockpit, as the pilot sees it: PilotMech.pivot_offset)
			position = pos + PilotMech.pivot_offset(basis, PilotMech.pivot_h(stance), 1.0)
	if model.get_parent() == self:  # (NOE's drill: the model tipped flat and rolled, SwordMoves.drill_rot)
		model.transform = SwordMoves.model_xf(model)  # (+ a ground sword move's hips: SwordMoves.ground_yaw)
	if phase != "mech" and not _out:
		_leave_machine()
	elif phase == "mech" and _out and alive and not _wrecked:
		_board_again()
	# The hatch and the boarding lift, eased toward what their state says (Embark's are cosmetic).
	var hw := 1.0 if _board & 4096 else 0.0
	var lw := 1.0 if _board & 8192 else 0.0
	if _hatch != hw or _lift != lw:
		_hatch = move_toward(_hatch, hw, dt / float(model.rig.get("hatch_time", 1.4)))  # (a machine's own hatch time: the F-4's nose)
		_lift = move_toward(_lift, lw, dt / 2.0)
		model.set_hatch(_hatch)
		model.set_lift(_lift)
	elif _lift > 0.0:
		model.set_lift(_lift)  # (keeps it plumb)
	_board_b(dt)
	if _out:
		if _pod is EjectPod:
			# (EJECTION v2: it flies on their network position; it times its own beats, lands when it's down)
			var ep := _pod as EjectPod
			ep.landed = (ep.landed or (ep.t > EjectPod.T_DROGUE and agl < EjectPod.REST_H + 0.35)) and carried_by == null
			if phase == "foot" and ep.get_parent() == self:
				ep.reparent(get_parent())  # (the empty pod stays where it landed)
		else:
			_pod.visible = phase == "pod"
		if scooter != null:
			_figure.hide()
			var code := -1 - roundi(_bcode.x)
			var trick := Rides.stunt(code)
			var boost := (code & Rides.JET_BIT) != 0 if scooter.kind == Rides.MANUAL else vel.slide(Vector3.UP).length() > 20.0
			var slide := clampf(_bcode.y, -1.0, 1.0) if trick == 0 and grounded else 0.0
			var progress := clampf(_bcode.y, 0.0, 1.0) if trick != 0 else 0.0
			scooter.pose(dt, -basis.z.dot(vel), slide, 0.0, not grounded, boost, trick, progress, slide)
			return
		_figure.visible = phase == "foot" and alive and not (_b_fig != null and _b_fig.visible)
		var on_deck := GroundRide.riding(slot)
		if on_deck != _on_deck:  # (THE RIDE HOME: sat on the vehicle's deck)
			_on_deck = on_deck
			_figure.set("anim", "sit" if on_deck or _figure.has_meta("rider") else "auto")
			_figure.position.y = -0.4 if on_deck else 0.0
		return
	model.stance = stance
	model.haf = move_toward(model.haf, 1.0 if haf else 0.0, dt * 1.5)
	model.throttle = lerpf(float(a[6]), float(b[6]), k)
	# Nozzle gimbals from how the velocity is changing (no extra network data).
	var acc := (vel - _prev_vel) / maxf(dt, 0.001) + Vector3(0, 11.0, 0)
	_prev_vel = vel
	var local := basis.inverse() * acc
	model.thrust_dir = model.thrust_dir.lerp(local / 30.0 if model.throttle > 0.15 else Vector3.ZERO, minf(dt * 4.0, 1.0))
	# On the legs or not, and a jump's crouch, as of the drawn moment (not the newest packet).
	model.grounded = bool(a[7])
	model.crouch = 1.0 if bool(a[8]) else 0.0
	# THE HARD DASH (HardDash; their state's HD_BIT): the kick's roar once as it goes, and the plant's skid on braced
	# legs (as the local pilot's MechModel.sliding) while it ploughs to a stop. The skim, the plume and the wash come
	# from what's already sent (the speed, the throttle, the height).
	var hd: bool = a.size() > 9 and bool(a[9])
	if hd and not _hd_was and model.throttle > 1.0 and Game.sfx != null and Game.player != null:
		Game.sfx.play("jet_burst", 2.0, 0.05, Game.player.pos.distance_to(pos), 0.72)
		Game.sfx.jet.other(self, "jet_thrust", 6.0)  # (JetAudio: its roar followed as it goes, the Doppler as it passes)
	elif _hd_was and not hd and Game.sfx != null:
		Game.sfx.jet.other_release(self, 0.25)
	_hd_was = hd and (_hd_was or model.throttle > 1.0)  # (heard once a dash: at the kick, the units flat out)
	# (docs/MP_AUDIT.md 2, the Developer 2026-12-02 "landing skids ... will look odd if another player cant see someone doing
	# them": the plant off a jet landing too, as PilotMech.skidding: on the legs faster than a run with the units not driving
	# it. It was the hard dash's alone: a landing slid in on striding legs, no marks, no dirt.)
	var hs := Vector2(vel.x, vel.z).length()
	var slow: bool = hs < _hs_was - 4.0 * dt  # (a slide's held to the end of its braking, as the pilot's own: PilotMech.skidding)
	_hs_was = hs
	model.sliding = model.grounded and ((hd and hs > PilotMech.RUN_SPEED) or (model.throttle < 0.3 and (hs > PilotMech.RUN_SPEED + 2.0 or (model.sliding and slow and hs > 2.0))))
	# (the vertical hard dash's legs, MechModel.vdash: the crouch going up, the braced splay coming down, off its speed)
	model.vdash = signf(vel.y) if hd and not model.grounded and absf(vel.y) > 15.0 and absf(vel.y) > hs else 0.0
	SlideMarks.feed(self, model, model.sliding, vel)
	# THE LATCH: braced on what they hit (its normal in the velocity slots: MechModel.brace_n); the impact heard once, off the bits.
	var braced: bool = a.size() > 10 and bool(a[10])
	if braced and model.brace_n == Vector3.ZERO and Game.sfx != null and Game.player != null:
		Game.sfx.play("g_slam_hit", 2.0, 0.05, Game.player.pos.distance_to(pos), 0.8)
	model.brace_n = (a[2] as Vector3).normalized() if braced else Vector3.ZERO
	if model.grounded:
		model.stride += Vector2(vel.x, vel.z).length() * dt / 7.0 * (0.3 if model.throttle > 0.6 else 1.0)
	if _a10 and alive:
		_a10_guns(dt)
	if not alive and not _wrecked and not locked_out and cause != Misconduct.CAUSE:
		_wrecked = true
		model.wreck()


## Boarding B as they play it (Embark, their board_code): the kneel, the belly, the cable, and them on it.
func _board_b(dt: float) -> void:
	var bd := BoardingB.decode(_bcode)
	var bm: String = bd[0]
	if bm == "" and _bmode == "":
		return
	if bm != _bmode:
		if _boardlog:
			LogBatch.out("REMOTE BOARD %s: %s at %.1f s (theirs %.1f s, phase %s)" % [callsign, bm if bm != "" else "standing", Time.get_ticks_msec() / 1000.0, float(bd[1]), phase])
		_bmode = bm
		_bt = float(bd[1])
		_b_from = Vector3.INF
	else:
		_bt += dt
		if absf(_bt - float(bd[1])) > 0.3:
			_bt = float(bd[1])  # (a late or lost packet: back on their clock)
	BoardingB.apply(model, BoardingB.state(bm, _bt))
	var r: Variant = null
	if (bm == "embark" or bm == "embark_up" or bm == "disembark") and alive and model.is_inside_tree():
		if _b_from == Vector3.INF:
			_b_from = global_position if _out else model.global_transform * Vector3(-3.5, 0, -11.0)
		var pb := model.plumb_basis()
		var to := model.hoist_foot() + pb * Vector3(0, 0, -BoardingB.FIG_FWD) + pb * Vector3(-5.0, 0, -4.0)
		r = BoardingB.rider(model, {}, bm, _bt, _b_from, to)
	if r == null:
		if _b_fig:
			_b_fig.visible = false
		return
	if _b_fig == null:
		_b_fig = Set4Figure.make(PilotFigure.look_of(self))
		get_parent().add_child(_b_fig)
	var d: Dictionary = r
	var at: Vector3 = d["pos"]
	if String(d["anim"]) == "auto":
		at.y = Terrain.height(at.x + Game.origin.x, at.z + Game.origin.z) - Game.origin.y
	_b_fig.visible = true
	if _boardlog and not _b_rider_seen and String(d["anim"]) == "ride":
		_b_rider_seen = true
		LogBatch.out("REMOTE BOARD %s: rider on the cable, %.1f m up" % [callsign, at.y - model.hoist_foot().y])
	_b_fig.set("anim", String(d["anim"]))
	_b_fig.set("phase", float(d.get("k", -1.0)))
	_b_fig.global_position = at
	var f: Vector3 = d["face"]
	f.y = 0.0
	if f.length() > 0.01:
		_b_fig.global_basis = Basis.looking_at(f.normalized(), Vector3.UP)


func _exit_tree() -> void:
	if _b_fig != null and is_instance_valid(_b_fig):
		_b_fig.queue_free()  # (it lives beside us, in the world)
		_b_fig = null
	if _a10 and A10Guns.watch.get(slot) == model:
		A10Guns.watch.erase(slot)
		A10Guns.heard.erase(slot)


## THE A-10's ROTARIES (list item 52: other players see them as its pilot does): out or stowed by their state's pintles bit, swung over
## at A10Guns.SWING_DEG; out, laid on the pilot's aim, or under PINTLE AUTO each on its own lay, ahead or swung behind (the world
## direction Weapons.auto_net sends); the barrels spun up while rounds come off them (A10Guns.hear), hot as they fire.
var _a10 := false
var _a10_pit := PackedFloat32Array([A10Guns.STOW_DEG, A10Guns.STOW_DEG])  # (A10Guns.pit's degrees)
var _a10_yaw := PackedFloat32Array([0.0, 0.0])
var _a10_spin := PackedFloat32Array([0.0, 0.0])
const A10_HEARD_S := 0.3  # s since its last round heard that a rotary still reads as firing
const A10_SPUN_S := 0.3  # s to full speed here (the first rounds only come once it's spun up on its own screen)


func _a10_guns(dt: float) -> void:
	var guns: Array = model.style_state.get("a10_guns", [])
	if guns.size() < 2 or _out:
		return
	var heard: Array = A10Guns.heard.get(slot, [0, 0])
	var now := Time.get_ticks_msec()
	var fire := [false, false]
	for i in 2:
		var gun: Node3D = guns[i]
		var wp := 0.0 if model.pintles_out else A10Guns.STOW_DEG
		var wy := 0.0
		var d: Vector3 = model.pyl_auto_dir[i]
		if model.pintles_out and gun.is_inside_tree():
			if d != Vector3.ZERO:  # (PINTLE AUTO: its lay as sent)
				var l: Vector3 = gun.get_parent_node_3d().global_basis.orthonormalized().inverse() * d
				var el := rad_to_deg(atan2(l.y, Vector2(l.x, l.z).length()))
				if l.z > 0.0:
					wp = 180.0 + clampf(el, -Allies.MECH_SWIVEL_DOWN, 0.0)
				else:
					wp = -clampf(el, -Allies.MECH_SWIVEL_DOWN, A10Guns.AUTO_UP)
					wy = clampf(rad_to_deg(atan2(-l.x, -l.z)), -A10Guns.AUTO_TRAV, A10Guns.AUTO_TRAV)
			else:  # (on the aim, as its pilot's are laid by hand: A10Guns._lay's arcs)
				wp = -clampf(rad_to_deg(model.aim.x), A10Guns.TRACK_PITCH.x, A10Guns.TRACK_PITCH.y)
				wy = clampf(rad_to_deg(model.aim.y), -A10Guns.TRACK_YAW, A10Guns.TRACK_YAW)
		var step := A10Guns.SWING_DEG * dt
		_a10_pit[i] = move_toward(_a10_pit[i], wp, step)
		_a10_yaw[i] = move_toward(_a10_yaw[i], wy, step)
		fire[i] = model.pintles_out and now - int(heard[i]) < int(A10_HEARD_S * 1000.0)
		_a10_spin[i] = move_toward(_a10_spin[i], 1.0 if fire[i] else 0.0, dt / (A10_SPUN_S if fire[i] else A10Guns.SPINDOWN))
	A10Guns.ai_pose(model, deg_to_rad(_a10_yaw[0]), -deg_to_rad(_a10_pit[0]), _a10_spin[0], fire[0], dt, deg_to_rad(_a10_yaw[1]), -deg_to_rad(_a10_pit[1]), 1 if fire[1] else 0, _a10_spin[1])


## The pilot ejected: their machine stays where it was; we now draw the pod / the pilot.
func _leave_machine() -> void:
	_out = true
	var keep := model.global_transform
	remove_child(model)
	get_parent().add_child(model)
	model.global_transform = keep
	if phase == "pod":
		# EJECTION v2: the back door blown off, the block out of the back on the machine's own rails (EjectPod).
		model.blow_back_panel(get_parent())
		var bx := model.block_xform()
		model.show_block(false)
		_pod = EjectPod.make(bx.basis)
		add_child(_pod)
		(_pod as EjectPod).global_position = bx.origin
	else:  # (out by G, Embark: the machine's intact, no pod flew)
		_pod = LastResort.pod_node()
		add_child(_pod)
		_pod.visible = false
	# (out by G: the boarding figure, Set4Figure; ejected, PilotFigure as before)
	_figure = Set4Figure.make(PilotFigure.look_of(self)) if phase != "pod" else LastResort.figure_node(PilotFigure.look_of(self))
	_figure.set("footsteps", true)  # (on foot: their boots, quietly by distance; the machine they left is silent)
	add_child(_figure)


## They got back in (Embark, G): the machine they left takes them again.
func _board_again() -> void:
	_out = false
	model.get_parent().remove_child(model)
	add_child(model)
	model.transform = Transform3D.IDENTITY
	if _pod:
		_pod.queue_free()
		_pod = null
	model.show_block(true)
	if _figure:
		_figure.queue_free()
		_figure = null


## Their machine self-destructed (a blast message): what's left of it is a dark wreck.
func mech_blown() -> void:
	if not _wrecked:
		_wrecked = true
		model.wreck()


## The Type-79 (NET_PROTOCOL 42): drawn or not, the move, its variant and count (SwordCqb.decode), its
## progress; the model plays the move on between packets (MechModel.sword_play).
var _sword_drawn := false
var _hand_seen := false


## The second (left) sword (NET_PROTOCOL 90: SwordCqb.decode2): drawn or not (a pylon's; hand-carried ones are the
## model's own, MechV3.hold_hand_swords), its move, variant, NOE brace and count; the model plays it on between packets.
func _sword2_in(code: int, u: float) -> void:
	if not MechModel.is_v3(model.style):
		return
	var d := SwordCqb.decode2(code)
	var held: bool = d[0]
	if model.hand_sword == 0 and held != model.sword2_held and (not held or model.sword_held):
		MechV3.hold_sword2(model, held)
		if held:
			model.sword_one_hand = true
			model._hands_state()
	if not held or not model.sword2_held:
		return
	var fresh: bool = model.sword2_act != String(d[1]) or model.sword2_var != int(d[2]) or model.sword2_seq != int(d[4])
	model.sword2_act = d[1]
	model.sword2_var = d[2]
	model.sword2_brace = d[3]
	model.sword2_seq = d[4]
	if String(d[1]) == "slash" and SwordCqb.CLICK_COMBO:  # (the click combo: the right one's mirrored)
		model.sword2_cut_r = -SwordCqb.combo_r(int(d[2]), false, 1)
	if fresh and SwordCqb.LOG:
		LogBatch.out("REMOTE SWORD2 slot %d: %s %d (u %.2f)" % [slot, d[1], d[2], u])
	if fresh or absf(model.sword2_u - u) > 0.25:
		model.sword2_u = u


func _sword_in(code: int, u: float) -> void:
	var d := SwordCqb.decode(code)
	var gun_other: bool = d.size() > 5 and bool(d[5])  # (NET_PROTOCOL 61: a rifle in the sword's other hand)
	for i in 2:  # (the rifles on the hips, per hand)
		var h: bool = (d[4] as Array)[i]
		if bool(d[0]) and gun_other and i != model.sword_hand:
			h = false
		if not PodCarry.held.is_empty() and PodCarry.holding(slot, i):
			h = true  # (THE POD CARRY: the carrying hand's gun on the hip, an AI's too: no state bit for it)
		if not SupportCarry.held.is_empty() and SupportCarry.arm_busy(slot, i):
			h = true  # (THE SUPPORT CARRY: the arm's round someone)
		if h != model.holster_arm[i] and (model.hand_sword & (1 << i)) == 0:
			model.holster_hand(i, h)
	if not MechModel.is_v3(model.style):
		return
	if model.hand_sword != 0 and not _hand_seen:
		_hand_seen = true
		_sword_drawn = model.sword_held  # (built with it in hand: MechV3.fit_hand_swords)
	if bool(d[0]) != _sword_drawn:
		_sword_drawn = bool(d[0])
		if model.hand_sword != 0:  # (hand-carried: back in the hands, or out of them with the pilot out of the machine)
			if _sword_drawn:
				MechV3.hold_hand_swords(model)
			else:
				MechV3.hold_sword(model, false)
				if model.sword2_held:
					MechV3.hold_sword2(model, false)
		else:
			if _sword_drawn:  # (NET_PROTOCOL 96: drawn into the free hand across from its pylon, SwordCqb.XHAND)
				model.sword_draw_hand = (1 - MechV3.sword_home(model)) if d.size() > 6 and bool(d[6]) else -1
			MechV3.hold_sword(model, _sword_drawn, true)
		if SwordCqb.LOG:
			LogBatch.out("REMOTE SWORD slot %d: %s" % [slot, "drawn" if _sword_drawn else "stowed"])
	if not _sword_drawn:
		return
	if not model.sword2_held:  # (one-handed with a gun or the Type-92 in the other hand; two hands otherwise)
		var oh := 1 - model.sword_hand
		var one: bool = gun_other or (model.shield_fitted and model.shield_side == oh)
		if one != model.sword_one_hand:
			model.sword_one_hand = one
			model._hands_state()
	model.sword_play = true
	var fresh: bool = model.sword_act != String(d[1]) or model.sword_var != int(d[2]) or model.sword_seq != int(d[3])
	model.sword_act = d[1]
	model.sword_var = d[2]
	if String(d[1]) == "slash" and SwordCqb.CLICK_COMBO:  # (the click combo's cut: its way from its step, the variant)
		var lk := SwordCqb.LUNGE_NET.find(int(d[2]))  # (a dash's lunge: its own way, not the combo's first cut)
		model.sword_cut_r = float(SwordCqb.LUNGE_R[lk]) if lk >= 0 else SwordCqb.combo_r(int(d[2]), model.sword_one_hand and not model.sword2_held, model.sword_hand)
	if String(d[1]) == "" or String(d[1]) == "sweep":
		model.sword_brace = clampi(int(d[2]), 0, 3)  # (at rest, and NOE's sweep, the variant is the NOE brace: SwordCqb)
	model.sword_seq = d[3]
	if fresh and SwordCqb.LOG:
		LogBatch.out("REMOTE SWORD slot %d: %s %d (u %.2f)" % [slot, d[1], d[2], u])
	if fresh or absf(model.sword_u - u) > 0.25:
		model.sword_u = u

