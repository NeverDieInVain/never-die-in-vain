class_name FarPose
## THE FAR POSE (the Developer 2026-12-29, for 0.8.1: "100 metres", baked TSF animation past it). A machine small on screen is
## posed from a table instead of MechModel._pose's sums: the real pose code is run once per machine shape through a set of moves
## (standing, walking and running each way, hovering, climbing, the NOE glide, its dive and its flare), its joints kept, and a
## far machine blends those. So a tweak to the animation is in the table by itself, and a mod's machine gets its own.
##
## Live on top: the aim (the forearms and rifles laid on it, so a round still leaves along the drawn bore), the bank, the jump
## units turned to the thrust and their flames, the back guns. Left out: the legs' springs, the feet on a slope, recoil, the gimbals' swing, the RCS.
##
## By height on screen (PX: about 100 m at 1440p), so the zoom brings the full pose back; faded over FADE s both ways.
## Anything the table hasn't got (a sword out, a shield, a reload, a fall, a lost limb, a slide ...: plain()) is the full pose.
##
## ON from 0.8.1 (the Developer 2026-12-30: "ok put both in for 0.8.1"); --far-pose=0: off, for A/B. --far-pose-px=<n>: from another height. --far-pose-log: what each was refused for.

const PX := 186.0  # on-screen height under which it's used (ANIM_TIERS' px: 300 is ~62 m at 1440p)
const FADE := 0.3
const BINS := 24  # a gait cycle's kept poses
const DT := 1.0 / 30.0
const WARM := 45  # poses to settle into a move before it's kept
const CYCLE_MAX := 90
const SLICE_US := 1000  # a table made in a fight: this much a frame
const CODE := 2  # (BuildCache: bump it when a table's layout changes)
const SCRIPTS := ["res://scripts/far_pose.gd", "res://scripts/mech_model.gd", "res://scripts/mech_model_arms.gd", "res://scripts/mech_model_core.gd",
	"res://scripts/mech_model_falls.gd", "res://scripts/mech_model_fx.gd", "res://scripts/mech_model_meshes.gd", "res://scripts/mech_model_state.gd",
	"res://scripts/mech_model_style.gd", "res://scripts/mech_v3.gd", "res://scripts/tsf_bodies.gd", "res://scripts/tsf_custom.gd", "res://scripts/livery.gd"]
const WALK_V := 10.0
const RUN_V := 25.0
enum { IDLE, WALK_F, WALK_B, WALK_L, WALK_R, RUN_F, RUN_B, RUN_L, RUN_R, HOVER, CLIMB, FLY_F, GLIDE, GLIDE_AIM, DIVE, FLARE, N_CLIPS }
## Per clip: velocity (right, up, forward), stance, throttle, on the ground, arms up, dive, flare, a cycle
const CLIPS := {
	IDLE: [Vector3.ZERO, 0.0, 0.3, true, 1.0, 0.0, 0.0, false],
	WALK_F: [Vector3(0, 0, WALK_V), 0.0, 0.3, true, 1.0, 0.0, 0.0, true],
	WALK_B: [Vector3(0, 0, -WALK_V), 0.0, 0.3, true, 1.0, 0.0, 0.0, true],
	WALK_L: [Vector3(-WALK_V, 0, 0), 0.0, 0.3, true, 1.0, 0.0, 0.0, true],
	WALK_R: [Vector3(WALK_V, 0, 0), 0.0, 0.3, true, 1.0, 0.0, 0.0, true],
	RUN_F: [Vector3(0, 0, RUN_V), 0.0, 0.4, true, 1.0, 0.0, 0.0, true],
	RUN_B: [Vector3(0, 0, -RUN_V), 0.0, 0.4, true, 1.0, 0.0, 0.0, true],
	RUN_L: [Vector3(-RUN_V, 0, 0), 0.0, 0.4, true, 1.0, 0.0, 0.0, true],
	RUN_R: [Vector3(RUN_V, 0, 0), 0.0, 0.4, true, 1.0, 0.0, 0.0, true],
	HOVER: [Vector3.ZERO, 0.0, 0.5, false, 1.0, 0.0, 0.0, false],
	CLIMB: [Vector3(0, 15, 0), 0.0, 0.8, false, 1.0, 0.0, 0.0, false],
	FLY_F: [Vector3(0, 0, 70), 0.0, 0.7, false, 1.0, 0.0, 0.0, false],
	GLIDE: [Vector3(0, 0, 90), 1.0, 0.8, false, 0.0, 0.0, 0.0, false],
	GLIDE_AIM: [Vector3(0, 0, 90), 1.0, 0.8, false, 1.0, 0.0, 0.0, false],
	DIVE: [Vector3(0, 0, 90), 1.0, 0.8, false, 1.0, 1.0, 0.0, false],
	FLARE: [Vector3(0, 0, 90), 1.0, 0.8, false, 1.0, 0.0, 1.0, false],
}

static var on := not "--far-pose=0" in OS.get_cmdline_user_args()
static var px := Hitch._arg_f("--far-pose-px=", PX)
static var logging := "--far-pose-log" in OS.get_cmdline_user_args()
static var _tabs := {}  # key -> Table
static var _bakes := {}  # key -> Bake, one in the making in a fight (table_soon)
static var _slice_f := -1
static var poses := 0
static var _asked := 0
static var refused := {}  # why -> times (--far-pose-log)


## One machine shape's kept poses. A row: 4 floats a joint (a quaternion in its parent's frame), then the hips' place, then for
## each arm the upper arm, forearm and rifle in the hull's frame at a level aim.
class Table:
	var ok := false
	var why := ""
	var joints := 0
	var size := 0
	var clips: Array = []  # by clip: its rows (one, or BINS)
	var cycle_m := PackedFloat32Array()  # by clip: metres a gait cycle (0: none)
	var wo: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # the rifle's place off the grip, its own frame
	var ref := PackedFloat32Array()  # the row every quaternion's sign is matched to
	var ms := 0.0


class State:
	var tab: Table
	var on := false  # the last pose was the table's
	var armed := false  # one full pose with nothing special on since it was last refused
	var ph := 0.0
	var nodes: Array[Node3D] = []
	var row := PackedFloat32Array()
	var from: Array[Quaternion] = []  # the fade's start: joints, then arms, forearms, rifles
	var from_hip := Vector3.ZERO
	var fade := 1.0  # into the table's pose (1 done)
	var out := 1.0  # back into the full one (1 done)
	var legs_w := 1.0
	var last_step := 0


## The joints a table keeps, in its order. The rest of a machine rides on these, or is laid live.
static func joints_of(m: MechModel) -> Array[Node3D]:
	var a: Array[Node3D] = [m.hips, m.torso, m.head]
	for l: Array in [m.legs, m.shins, m.feet, m.units, m.unit_fins, m.back_fins]:
		for n: Node3D in l:
			a.append(n)
	for k in ["v3_pads", "v3_guards"]:
		for n: Node3D in m.style_state.get(k, []):
			a.append(n)
	for k in ["v3_front", "v3_rear"]:
		if m.style_state.has(k):
			a.append(m.style_state[k])
	return a


static func key_of(m: MechModel) -> String:
	return "%s|%s|%s|%s|%s" % [m.shape_key(), Livery.gun_of(m.livery, 0), Livery.gun_of(m.livery, 1), str(m._arm_free), str(m.no_units)]


## This machine's table, made here and now if it isn't yet (0.4 s a shape: the mission's load, warm(), and the test scenes only).
static func table_for(m: MechModel) -> Table:
	var key := key_of(m)
	if not _tabs.has(key):
		var b: Bake = _bakes.get(key)
		if b == null:
			b = Bake.new(m, key)
		_bakes.erase(key)
		while not b.step():
			pass
		_done(key, b)
	return _tabs[key]


## In a fight: the table, or null while it's being made (the caller keeps the full pose). A machine that came in after the load (a relief
## flight, a diver, a player joining) has its made SLICE_US a frame, one at a time.
static func table_soon(m: MechModel) -> Table:
	var key := key_of(m)
	if _tabs.has(key):
		return _tabs[key]
	var f := Engine.get_process_frames()
	if f != _slice_f and (_bakes.is_empty() or _bakes.has(key)):
		_slice_f = f
		if not _bakes.has(key):
			_bakes[key] = Bake.new(m, key)
			return null
		var b: Bake = _bakes[key]
		var t0 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t0 < SLICE_US:
			if b.step():
				_bakes.erase(key)
				_done(key, b)
				break
		b.worst = maxi(b.worst, Time.get_ticks_usec() - t0)
	return null


static func _done(key: String, b: Bake) -> void:
	_tabs[key] = b.t
	LogBatch.out("FARPOSE table %s: %s, %d joints, %.0f ms%s (its machine %.1f ms, %s)" % [key, "ok" if b.t.ok else "none (" + b.t.why + ")", b.t.joints, b.t.ms,
		" from the disk" if b.disk else "", b.made_ms, "in slices, the longest %.1f ms" % (b.worst / 1000.0) if b.worst > 0 else "in one go"])


## The tables of every machine flying now, in the mission's load (main_prof.gd _warmup).
static func warm(ms: Array) -> void:
	if not on:
		return
	for x in ms:
		if x is MechModel and is_instance_valid(x):
			table_for(x)


# --- The bake ------------------------------------------------------------------------------------------------------------

## One shape's table in the making: a machine of its own put through the clips, a pose a step(). Kept on disk between runs (BuildCache).
class Bake:
	var t := Table.new()
	var m: MechModel
	var nodes: Array[Node3D]
	var disk := false
	var worst := 0
	var made_ms := 0.0
	var _key := ""
	var _c := 0  # the clip
	var _i := 0  # its pose
	var _rows: Array = []
	var _ph0 := 0.0
	var _run := 0.0
	var _dist := 0.0

	func _init(like: MechModel, key: String) -> void:
		var t0 := Time.get_ticks_usec()
		if not MechModel.is_v3(like.style) or like.style_state.has("skel") or MechModel.is_a10(like.style):
			t.why = "not this kind of machine"
			return
		var liv := like.livery.duplicate(true)
		liv["shield"] = false
		m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, like.number, like.style_id())
		nodes = FarPose.joints_of(m)
		t.joints = nodes.size()
		t.size = t.joints * 4 + 3 + 24
		t.cycle_m.resize(N_CLIPS)
		var rest: Array = []
		for l: Array in [nodes, m.arms, m.forearms, m.rifles]:
			for n: Node3D in l:
				rest.append(n.transform)
				if not n.basis.get_scale().is_equal_approx(Vector3.ONE):
					t.why = "a scaled joint"
		if t.why == "" and BuildCache.enabled():
			_key = BuildCache.digest(BuildCache.code_key("far_pose", CODE, SCRIPTS) + [key, rest, m._grip, _plain(m.rig)])
			var d := BuildCache.fetch("far_pose", _key)
			if d.get("size", -1) == t.size:
				t.cycle_m = d["cycle_m"]
				t.clips = d["clips"]
				t.wo.assign(d["wo"])
				t.ok = true
				disk = true
		made_ms = (Time.get_ticks_usec() - t0) / 1000.0
		t.ms = made_ms

	## (a rig's numbers, what a mod's machine may change: no meshes or nodes, whose ids differ every run)
	static func _plain(rig: Dictionary) -> Array:
		var a: Array = []
		for k in rig:
			if not typeof(rig[k]) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY, TYPE_CALLABLE, TYPE_RID]:
				a.append([str(k), rig[k]])
		return a

	## One pose on. True: the table's finished (or there's none to make).
	func step() -> bool:
		if t.ok or t.why != "":
			if m != null:
				m.free()
				m = null
			return true
		var t0 := Time.get_ticks_usec()
		_pose_on()
		if _c >= N_CLIPS:
			for i in 2:
				var rb := m.rifles[i].basis
				t.wo[i] = rb.inverse() * (m.rifles[i].position - m._grip)
			t.ok = true
			if _key != "":
				BuildCache.store("far_pose", _key, {"size": t.size, "cycle_m": t.cycle_m, "clips": t.clips, "wo": Array(t.wo)})
		t.ms += (Time.get_ticks_usec() - t0) / 1000.0
		return false

	func _pose_on() -> void:
		var d: Array = CLIPS[_c]
		var v: Vector3 = d[0]
		var move := Vector3(v.x, v.y, -v.z)
		if _i == 0:
			FarPose._start_clip(m, d)
		_i += 1
		if _i <= WARM:
			FarPose._step(m, move)
			if _i < WARM:
				return
			if not bool(d[7]):
				t.clips.append([FarPose._row_of(m, nodes, t)])
				_next()
				return
			# a gait: kept round one whole cycle, by its phase
			_rows = []
			_rows.resize(BINS)
			_ph0 = FarPose.phase_of(m)
			_run = 0.0
			_dist = 0.0
			return
		var b := int(_ph0 * BINS) % BINS
		if _rows[b] == null:
			_rows[b] = FarPose._row_of(m, nodes, t)
		FarPose._step(m, move)
		var p := FarPose.phase_of(m)
		_run += wrapf(p - _ph0, -0.5, 0.5)
		_dist += v.length() * DT
		_ph0 = p
		if _i < WARM + CYCLE_MAX:
			return
		t.cycle_m[_c] = _dist / maxf(absf(_run), 0.05) * (1.0 if _run >= 0.0 else -1.0)
		for e in BINS:  # (a bin the steps jumped over: the one before it)
			if _rows[e] == null:
				for k in range(1, BINS):
					if _rows[posmod(e - k, BINS)] != null:
						_rows[e] = _rows[posmod(e - k, BINS)]
						break
		t.clips.append(_rows)
		_next()

	func _next() -> void:
		_c += 1
		_i = 0


static func _start_clip(m: MechModel, d: Array) -> void:
	m.stance = d[1]
	m._stance_eased = m.stance
	m.throttle = d[2]
	m.grounded = d[3]
	m.arms_up = d[4]
	m._arms_k = m.arms_up
	m.aim = Vector2.ZERO
	m.thrust_dir = Vector3(0.0, 0.37, 0.0) if d == CLIPS[HOVER] or d == CLIPS[CLIMB] else Vector3.ZERO  # (the units as the pose alone has them: the thrust turns them live, _units)
	m.auto_pose = false  # (the dive, the flare and the bank set here, none of its own)
	m.dive = Vector2(d[5], 0.0)
	m.flare = Vector2(d[6], 0.0)
	m.bank = Vector2.ZERO
	m.position = Vector3.ZERO
	m._have_prev = false
	m._hist.clear()
	m._clock = 0.0
	m._vel_fresh = true
	m._t_land = 9.0
	m._was_grounded = m.grounded
	m._air = 0.0 if m.grounded else 1.0
	m._jet = 0.0 if m.grounded else 1.0


static func _step(m: MechModel, move: Vector3) -> void:
	m.position += move * DT
	if m.grounded:
		m.stride += Vector2(move.x, move.z).length() * DT / 7.0
	m._pose(DT)


static func phase_of(m: MechModel) -> float:
	return fposmod(m._ra_ph if m._ra_w > 0.5 else m._ph / TAU, 1.0)


static func _row_of(m: MechModel, nodes: Array[Node3D], t: Table) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(t.size)
	var o := 0
	for n in nodes:
		_put(r, o, n.basis.get_rotation_quaternion(), t.ref)
		o += 4
	r[o] = m.hips.position.x
	r[o + 1] = m.hips.position.y
	r[o + 2] = m.hips.position.z
	o += 3
	var tb := m.hips.basis * m.torso.basis
	for i in 2:
		var a := tb * m.arms[i].basis
		var f := a * m.forearms[i].basis
		_put(r, o, a.get_rotation_quaternion(), t.ref)
		_put(r, o + 4, f.get_rotation_quaternion(), t.ref)
		_put(r, o + 8, (f * m.rifles[i].basis).get_rotation_quaternion(), t.ref)
		o += 12
	if t.ref.is_empty():
		t.ref = r.duplicate()
	return r


static func _put(r: PackedFloat32Array, o: int, q: Quaternion, ref: PackedFloat32Array) -> void:
	if not ref.is_empty() and q.x * ref[o] + q.y * ref[o + 1] + q.z * ref[o + 2] + q.w * ref[o + 3] < 0.0:
		q = -q
	r[o] = q.x
	r[o + 1] = q.y
	r[o + 2] = q.z
	r[o + 3] = q.w


# --- A far machine's pose ------------------------------------------------------------------------------------------------

## What this machine is doing that no table has ("" nothing: its pose can be a table's).
static func special(m: MechModel) -> String:
	if (m.broken & ~3) != 0:
		return "a part lost"
	if m.fallen or m._dn_t >= 0.0 or m._rs_t >= 0.0:
		return "down"
	if m.sword_held or m.sword2_held or m.sword_two_hand or m.sword_act != "" or m._carry_cut >= 0:
		return "sword"
	if m.shield_fitted or m.gun_two_hand or m.rifle_two_hand:
		return "shield or a two-handed gun"
	if m._reload[0] >= 0.0 or m._reload[1] >= 0.0:
		return "reload"
	if m._holster[0] >= 0.0 or m._holster[1] >= 0.0 or m._carry_busy or m.carry_pose != null:
		return "holster or carry"
	if m.sliding or m._slide > 0.0 or m.vdash != 0.0 or m.spin_k != 0.0 or m.retro_k > 0.0 or m.crouch > 0.0:
		return "dash or slide"
	if m.haf > 0.0 or (m.grounded and m.throttle > 0.6 and m.stance < 0.5):
		return "high flight or skim"
	if m.kneel > 0.0 or m._brace_w > 0.0 or m.brace_n != Vector3.ZERO or m.dance != null:
		return "kneel, latch or dance"
	if m.grab_w > 0.0 or m.punch_lean != 0.0 or float(m.punch_w[0]) > 0.0 or float(m.punch_w[1]) > 0.0 or m.arm_ovr_w[0] > 0.0 or m.arm_ovr_w[1] > 0.0:
		return "hands"
	if float(m.unit_health[0]) < 0.5 or float(m.unit_health[1]) < 0.5 or m.units_dead or m.legs_air:
		return "jump units"
	if not m._poff_undo.is_empty() or not m._clingers.is_empty() or m._legs_crawl():
		return "clingers or a limp"
	return ""


## Poses m from its table. False: it can't be (the caller runs the full pose).
static func run(m: MechModel, dt: float) -> bool:
	if logging:
		_asked += 1
		if _asked % 1000 == 0:
			LogBatch.out("FARPOSE of %d asked: %d from the table, refused %s" % [_asked, poses, str(refused)])
	var s: State = m._fp
	var why := special(m) if m._anim_px < px else "near"
	if why != "":
		if logging:
			refused[why] = int(refused.get(why, 0)) + 1
		if s != null:
			if s.on:
				_leave(m, s)
			s.armed = false
		return false
	if s == null:
		var tab := table_soon(m)
		if tab == null:
			return false
		s = State.new()
		s.tab = tab
		s.nodes = joints_of(m)
		m._fp = s
	if not s.tab.ok or s.nodes.size() != s.tab.joints:
		return false
	if not s.armed:
		s.armed = true  # (one full pose with it over first: a jet put out, a hand back on its gun)
		return false
	if not s.on:
		_enter(m, s)
	_lay(m, s, dt)
	poses += 1
	return true


static func _keep(m: MechModel, s: State) -> void:
	s.from.clear()
	for n in s.nodes:
		s.from.append(n.quaternion)
	for l: Array in [m.arms, m.forearms, m.rifles]:
		for n: Node3D in l:
			s.from.append(n.quaternion)
	s.from_hip = m.hips.position


static func _enter(m: MechModel, s: State) -> void:
	s.on = true
	s.out = 1.0
	s.fade = 0.0
	s.ph = phase_of(m)
	s.last_step = int(s.ph * 2.0)
	_keep(m, s)


## Back to the full pose: what it eases from is set where the table has it, so nothing starts over.
static func _leave(m: MechModel, s: State) -> void:
	s.on = false
	s.out = 0.0
	_keep(m, s)
	m._ra_ph = s.ph
	m._gait_ph = s.ph * TAU
	m._ph_off = s.ph * TAU - m.stride
	m._hip_y = m.hips.position.y
	m._hip_base = m._hip_y
	m._was_grounded = m.grounded
	m._t_land = 9.0


## After a full pose: the last table pose faded out of it.
static func after_full(m: MechModel, dt: float) -> void:
	var s: State = m._fp
	if s == null or s.out >= 1.0:
		return
	s.out = minf(s.out + dt / FADE, 1.0)
	if m.fallen or m._dn_t >= 0.0:
		s.out = 1.0
		return
	_fade(m, s, smoothstep(0.0, 1.0, s.out))


static func _fade(m: MechModel, s: State, k: float) -> void:
	var j := 0
	for n in s.nodes:
		n.quaternion = s.from[j].slerp(n.quaternion, k)
		j += 1
	for l: Array in [m.arms, m.forearms, m.rifles]:
		for n: Node3D in l:
			n.quaternion = s.from[j].slerp(n.quaternion, k)
			j += 1
	m.hips.position = s.from_hip.lerp(m.hips.position, k)


static func _add(s: State, c: int, w: float) -> void:
	if w < 0.02:
		return
	var rows: Array = s.tab.clips[c]
	var r: PackedFloat32Array = rows[int(s.ph * BINS) % BINS if rows.size() > 1 else 0]
	for i in r.size():
		s.row[i] += r[i] * w


static func _lay(m: MechModel, s: State, dt: float) -> void:
	var t := s.tab
	var d := clampf(dt, 0.0005, 0.05)
	m._stance_eased = lerpf(m._stance_eased, m.stance, 1.0 - exp(-10.0 * dt))
	var se := smoothstep(0.0, 1.0, m._stance_eased)
	m._flavour(dt, se)  # (its speed, its bank, its dive and flare: kept going, so the full pose finds them)
	_timers(m, d)
	var up := 1.0 - se
	m._air = move_toward(m._air, 0.0 if m.grounded else 1.0, d * 9.0)
	m._jet = move_toward(m._jet, 0.0 if m.grounded else 1.0, d * 4.0)
	m._was_grounded = m.grounded
	var v := m._vloc
	var h := Vector2(v.x, v.z).length()
	m._amp = lerpf(m._amp, clampf(h / 2.5, 0.0, 1.0) if m.grounded else 0.0, 1.0 - exp(-5.0 * d))
	m._run = lerpf(m._run, clampf((h - WALK_V) / (RUN_V - WALK_V), 0.0, 1.0), 1.0 - exp(-3.0 * d))
	if h > 2.0:
		m._gdir = MechModel._turn_dir(m._gdir, Vector2(v.x, v.z) / h, 1.0 - exp(-6.0 * d))
	# what it's doing, as shares of the clips
	s.row.resize(t.size)
	s.row.fill(0.0)
	var gw := up * (1.0 - m._air)
	if gw > 0.02:
		_add(s, IDLE, gw * (1.0 - m._amp))
		var g := gw * m._amp
		if g > 0.02:
			var x2 := m._gdir.x * m._gdir.x
			var y2 := m._gdir.y * m._gdir.y
			var fb := 0 if m._gdir.y >= 0.0 else 1
			var lr := 2 if m._gdir.x < 0.0 else 3
			var wr := m._run
			var cyc := lerpf(t.cycle_m[WALK_F + fb], t.cycle_m[RUN_F + fb], wr) * y2 + lerpf(t.cycle_m[WALK_F + lr], t.cycle_m[RUN_F + lr], wr) * x2
			s.ph = fposmod(s.ph + h * dt / (cyc if absf(cyc) > 1.0 else 7.0), 1.0)
			_add(s, WALK_F + fb, g * y2 * (1.0 - wr))
			_add(s, RUN_F + fb, g * y2 * wr)
			_add(s, WALK_F + lr, g * x2 * (1.0 - wr))
			_add(s, RUN_F + lr, g * x2 * wr)
			var st := int(s.ph * 2.0)
			if st != s.last_step:
				s.last_step = st
				m.footfalls += 1
	var aw := up * m._air
	if aw > 0.02:
		var cl := smoothstep(2.0, 9.0, v.y) * (1.0 - smoothstep(20.0, 60.0, h))
		var ff := clampf(v.z / 70.0, 0.0, 1.0) * (1.0 - cl)
		_add(s, CLIMB, aw * cl)
		_add(s, FLY_F, aw * ff)
		_add(s, HOVER, aw * (1.0 - cl - ff))
	if se > 0.02:
		var dv := clampf(m.dive.x, 0.0, 1.0)
		var fl := clampf(m.flare.x, 0.0, 1.0 - dv)
		var gl := 1.0 - dv - fl
		_add(s, DIVE, se * dv)
		_add(s, FLARE, se * fl)
		_add(s, GLIDE_AIM, se * gl * m._arms_k)
		_add(s, GLIDE, se * gl * (1.0 - m._arms_k))
	var r := s.row
	# the joints
	var o := 0
	for n in s.nodes:
		n.quaternion = Quaternion(r[o], r[o + 1], r[o + 2], r[o + 3]).normalized()
		o += 4
	m.hips.position = Vector3(r[o], r[o + 1], r[o + 2])
	o += 3
	if absf(m.bank.x) > 0.005:
		m.hips.quaternion = Quaternion(Vector3.BACK, m.bank.x) * m.hips.quaternion
	_units(m, d, gw)
	# the arms and the guns, on the aim
	m._aim_p = MechModel._spring(m._aim_p, clampf(m.aim.x, deg_to_rad(-40.0), deg_to_rad(30.0)), 11.0, 0.8, d)
	m._aim_y = MechModel._spring(m._aim_y, clampf(m.aim.y, deg_to_rad(-60.0), deg_to_rad(60.0)), 9.0, 0.8, d)
	# (the chest part way round to the aim, the head further: MechModel._pose's shares)
	var tw := m._aim_y.x * (0.25 * up + 0.4 * se * m._arms_k)
	m.torso.quaternion = Quaternion(Vector3.UP, tw) * m.torso.quaternion
	m.head.quaternion = Quaternion(Vector3.UP, m._aim_y.x * 0.75 * up - tw) * m.head.quaternion * Quaternion(Vector3.RIGHT, m._aim_p.x * 0.5 * up)
	var aq := Quaternion(Vector3.UP, m._aim_y.x) * Quaternion(Vector3.RIGHT, m._aim_p.x)
	var fq := Quaternion.IDENTITY.slerp(aq, lerpf(1.0, m._arms_k, se))
	var uq := Quaternion.IDENTITY.slerp(fq, 0.35)
	var ti := (m.hips.quaternion * m.torso.quaternion).inverse()
	for i in 2:
		var a := uq * Quaternion(r[o], r[o + 1], r[o + 2], r[o + 3]).normalized()
		var f := (Quaternion.IDENTITY if m._arm_free[i] else fq) * Quaternion(r[o + 4], r[o + 5], r[o + 6], r[o + 7]).normalized()
		var g := aq * Quaternion(r[o + 8], r[o + 9], r[o + 10], r[o + 11]).normalized()
		o += 12
		m.arms[i].quaternion = ti * a
		m.forearms[i].quaternion = a.inverse() * f
		var gb := Basis(f.inverse() * g)
		m.rifles[i].transform = Transform3D(gb, m._grip + gb * t.wo[i])
	if s.fade < 1.0:
		s.fade = minf(s.fade + dt / FADE, 1.0)
		_fade(m, s, smoothstep(0.0, 1.0, s.fade))
	_knees(m)
	_flames(m)
	if not m._pintles_quiet(dt):
		m._pose_pintles(dt, rad_to_deg((m.hips.basis * m.torso.basis).get_euler().x))
		m._lite_gap = 0.0
		m._lite_ps = m.pintle_state
		m._lite_br = m.broken
	m.head.visible = (m.broken & 1) == 0


## The countdowns _motion runs: the arms' hold after a shot, the muzzle flash.
static func _timers(m: MechModel, d: float) -> void:
	m._fire_hold = maxf(m._fire_hold - d, 0.0)
	m._fire_stance = maxf(m._fire_stance - d, 0.0)
	m._arms_k = move_toward(m._arms_k, maxf(m.arms_up, 1.0 if m._fire_hold > 0.0 else 0.0), d * 5.0)
	m._flame_k = move_toward(m._flame_k, 0.0 if m.grounded and m.throttle < 0.6 else 1.0, d * (3.0 if m.grounded else 8.0))
	for i in 2:
		m._fire_side[i] = maxf(m._fire_side[i] - d, 0.0)
		m._rkick[i] = move_toward(m._rkick[i], 0.0, d * 12.0)
		var was := m._rflash[i]
		if was > 0.0 or m._rflash_mi[i].visible:
			m._rflash[i] = maxf(was - d, 0.0)
			m._rflash_mi[i].visible = m._rflash[i] > 0.0
			if m._rflash[i] > 0.0:
				m._rflash_mi[i].scale = Vector3.ONE * randf_range(2.2, 3.8)


## The jump units turned to the thrust, off the way the table's pose has them (MechModel._pose_units' gimbals; the F-4's arm out to the side).
static func _units(m: MechModel, d: float, gw: float) -> void:
	if m.no_units:
		return
	var td := m.thrust_dir.limit_length(1.5)
	var z := m.units[0].basis.z
	var pose := rad_to_deg(atan2(-z.y, z.z)) + rad_to_deg(m.hips.rotation.x) - float(m.rig.get("unit_stand_tilt", 0.0)) * gw
	var aim := m._unit_aim(td, pose)
	var has_arm := m.rig.has("unit_arm")
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if has_arm:
			m._uarm_want[i] = deg_to_rad(float(m.rig.get("unit_side_swing", 75.0))) * clampf(-td.x * side * 1.4, 0.0, 1.0) \
				- deg_to_rad(float(m.rig.get("unit_side_lean", 12.0))) * clampf(td.x * side * 1.4, 0.0, 1.0)
		var gm := m._gimbal_step(i, Vector2(aim.x, 0.0) if has_arm else aim, d)
		m._gimbal[i] = gm
		var b := Basis(Vector3.RIGHT, deg_to_rad(gm.x)) * m.units[i].basis
		m._ubase[i] = b if gm.y == 0.0 else Basis(b.z.cross(Vector3.RIGHT).normalized(), deg_to_rad(gm.y)) * b
		m._uout[i] = 0.0  # (the table's units have their splay in them)
	m._units_lay(d)


## The knee guards sit on the knee and turn about their own tip (MechV3.pose_extra).
static func _knees(m: MechModel) -> void:
	var kg: Array = m.style_state.get("kguards", [])
	if kg.is_empty():
		return
	var kk := MechV3.kguard_k(m)
	for i in mini(2, kg.size()):
		var kb := Basis(Quaternion.IDENTITY.slerp(m.shins[i].quaternion.inverse(), kk))
		var kp: Vector3 = m.rig.get("knee_guard_pivot", Vector3.ZERO) * Vector3(1.0 if i == 0 else -1.0, 1.0, 1.0)
		(kg[i] as Node3D).transform = Transform3D(kb, kp - kb * kp)


## The jump units' plumes, MechModel._pose_units' sizes without the dashes' and the retros'.
static func _flames(m: MechModel) -> void:
	if m.no_units:
		return
	var fk := m._flame_k
	var lit := fk > 0.02
	for i in 2:
		m.flames[i].visible = lit
	if not lit:
		return
	var thr := maxf(m.throttle, m.plume_lit)
	var push := minf(m.thrust_dir.length(), 1.0)
	var boost := smoothstep(0.8, 1.0, m.throttle)
	var burn := maxf(m.burn_k, m.skim_k)
	var power := thr * (0.55 + 0.45 * push + 0.5 * maxf(m.surge.x, 0.0))
	var pf: Vector2 = m.rig.get("plume", Vector2.ONE)
	var wd := (0.85 + 0.25 * minf(power, 1.0) + 0.15 * boost) * (1.0 + 0.35 * burn)
	var w := maxf(fk, 0.05)
	for i in 2:
		var pulse := 1.0 + 0.07 * sin(Time.get_ticks_msec() * 0.031 + i * 2.1) * minf(thr * 2.0, 1.0)
		var fl := (1.0 + power * 7.0) * pulse * (1.0 + 0.35 * boost) * (1.0 + 1.6 * burn) * fk
		var sc := Vector3(wd * pf.x * w, maxf(fl, 0.01), wd * pf.y * w)
		if m.nozzle_fx.is_empty():
			m.flames[i].scale = sc
			m.flames[i].position = m.unit_nozzle + Vector3(0, 0, 0.1 + fl * 0.5)
		else:
			m.flame_put(i, sc)
	m.flame_mat.set_shader_parameter(MechModel.FP_ALPHA, (0.35 + 0.6 * thr) * fk)
	m.flame_mat.set_shader_parameter(MechModel.FP_POWER, clampf(thr * (0.6 + 0.4 * push) + 0.3 * maxf(m.surge.x, 0.0), 0.0, 1.0))
	m.flame_mat.set_shader_parameter(MechModel.FP_BOOST, maxf(boost, burn))
