class_name StallWatch
extends RefCounted
## THE STALL WATCH (the Developer 2026-10-25: "quite a lot of bugs with BETA just hanging out running on the
## spot, not updating"; docs/swarm_bugs_2026-10-25.md). A watchdog on the host's swarm: every tick it samples a
## rotating slice of the creatures (each one SAMPLE_HZ times a second: a few hundred dictionary reads a tick at
## the most, cheap enough to leave on) and flags the ones that are stuck:
##   spot      its gait is playing (the shader's walk / run cycle) but it hasn't moved SPOT_M in SPOT_T s:
##             running on the spot (simulated or not: a dormant one keeps the gait it was let go with)
##   goal      it has somewhere to go (a hunt, the vanguard's goal, its herd's place, the creep) and is far from
##             it, standing still GOAL_T s (no gait: not "running", just stopped)
##   state     a passing state that never ends: coiled for a leap, in the air, mid-swing, knocked down, a
##             Destroyer-class winding up its charge (STATE_T each)
##   dead      dead but still in the active list (stepped, drawn as alive)
##   nogoal    active (simulated) with nothing at all to do while there are targets, NOGOAL_T s
##   overlap   a Destroyer-class inside another (closer than OVERLAP_K x D_SPACING) for OVERLAP_T s
##   ground    under the ground or floating (off the terrain by more than GROUND_M), not in the air or on a hull
##   lod       active but not stepped for LOD_T s (the think-rate LOD never woke it)
##   dormant   left dormant (a statue, not simulated) within DORM_R of a pilot it should be hunting, the swarm
##             not full, DORM_T s
## A Laser-class standing (its group at a stand, or firing) is allowed; one left behind by its group is a "goal".
## A creature keeping with a herd that stands is allowed to stand (the herd guard), within HERD_T.
## Each flag: a STALL line (id, class, state, goal, position, how long, its LOD, the last few states); at the end
## (Swarm._exit_tree: finish) a summary STALL WATCH line, a log and a json in the run's folder (--stall-out=dir,
## default user://stall_watch/<time>), PASS / FAIL against the budget (--stall-budget=n, default 0).
## On (--stall-watch) in any mission or debug scene; the SWARM BEHAVIOUR SOAK scene turns it on itself.
## Windowed: flagged creatures get a red marker over them (markers()) and the first few flags a screenshot.

const SAMPLE_HZ := 3.0
const C_SPOT := 1
const C_GOAL := 2
const C_STATE := 4
const C_DEAD := 8
const C_NOGOAL := 16
const C_OVERLAP := 32
const C_GROUND := 64
const C_LOD := 128
const C_DORMANT := 256
const CAUSES := {C_SPOT: "spot", C_GOAL: "goal", C_STATE: "state", C_DEAD: "dead", C_NOGOAL: "nogoal", C_OVERLAP: "overlap",
	C_GROUND: "ground", C_LOD: "lod", C_DORMANT: "dormant"}
const KIND_NAME := ["Tank", "Soldier", "Grappler", "Destroyer", "Laser"]
const KIND_KEY := ["tank", "warrior", "grappler", "destroyer", "laser"]  # (Swarm.KIND_I's order: the swarm's own name for a kind index)
## per kind (Swarm.K_*): metres that count as a move, seconds of gait in place before "spot"
const SPOT_M := [1.2, 1.0, 1.5, 3.0, 1.0]
const SPOT_T := [3.0, 3.0, 3.0, 2.5, 3.0]
const GOAL_T := [8.0, 8.0, 10.0, 8.0, 12.0]
const AT_PREY := [12.0, 10.0, 30.0, 30.0, 0.0]  # m from its hunted prey: in its face
const GOAL_NEAR := [45.0, 30.0, 60.0, 90.0, 60.0]  # m from its goal: closer than this, standing is fighting (or arrived)
const HERD_PLACE_M := 60.0  # keeping with its herd further than this from its place, standing HERD_T s: a goal flag
const HERD_T := 20.0
const GUARD_T := 30.0
const STATE_T := {Swarm.F_WIND: 3.0, Swarm.F_AIR: 8.0, Swarm.F_SWING: 10.0, Swarm.F_DOWN: 25.0}
const DWU_T := 3.0
const NOGOAL_T := 6.0
const OVERLAP_K := 0.55
const OVERLAP_T := 1.5
const OVERLAP_G := 0.5  # a Grappler-class pair (or one and a Destroyer-class) closer than this share of their separation
const GROUND_M := 6.0
const LOD_T := 1.5
const DORM_R := 300.0
const DORM_T := 6.0
const HIST := 4
const TURN_RAD := 0.6  # rad of turn that counts as a move

var sw = null  # the Swarm
var t := 0.0
var _cur := 0
var _n := 0
var _ax := PackedFloat32Array()  # the anchor: where it was when it last moved
var _az := PackedFloat32Array()
var _ay := PackedFloat32Array()
var _amt := PackedFloat32Array()  # when it last moved (t)
var _gon := PackedFloat32Array()  # when its gait came on (t; -1 off)
var _sig := PackedInt32Array()
var _ain := PackedFloat64Array()  # the swarm clock it was (last) seen becoming active (-1: not active): the lod check counts from there
var _sgt := PackedFloat32Array()  # when its state last changed
var _flt := PackedFloat32Array()  # when its current F_ flags came on
var _dwt := PackedFloat32Array()  # when its Destroyer wind-up began (-1: none)
var _ovt := PackedFloat32Array()  # when its overlap began (-1)
var _ngt := PackedFloat32Array()  # when its no-goal began (-1)
var _dmt := PackedFloat32Array()  # when its dormant-near began (-1)
var _ddt := PackedFloat32Array()  # when it was first seen dead in the active list (-1)
var _hs := PackedInt32Array()  # HIST signatures each
var _ht := PackedFloat32Array()
var _on := PackedInt32Array()  # its flags now (C_ bits)
var flags := {}  # "id:cause" -> {id, kind, cause, t0, t1, worst, pos, state, goal, lod, hist}
var counts := {}  # cause -> n flags raised
var by_kind := {}  # "kind/cause" -> n
var raised := 0
var _print_left := 60
var _traced := {}
var _act := {}  # id -> true (the active list this sample)
var _act_t := -1.0
var _dgrid := {}  # Vector2i (40 m) -> PackedInt32Array of Destroyer ids, rebuilt with _act
var out_dir := ""
var budget := 0
var _shots_left := 6
var _marks: MultiMeshInstance3D = null
var _mark_n := 0


func _init(swarm) -> void:
	sw = swarm
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stall-out="):
			out_dir = a.substr(12)
		elif a.begins_with("--stall-budget="):
			budget = int(a.substr(15))
	if out_dir == "":
		out_dir = "user://stall_watch/%s" % Time.get_datetime_string_from_system().replace(":", "")


static func wanted() -> bool:
	if OS.get_cmdline_user_args().has("--stall-watch"):
		return true
	return DebugScenes.current != "" and DebugScenes.preset(DebugScenes.current).has("soak")  # (the SWARM BEHAVIOUR SOAK)


func _grow(n: int) -> void:
	var o := _n
	_n = n
	_ax.resize(n); _az.resize(n); _ay.resize(n); _amt.resize(n); _sgt.resize(n); _flt.resize(n)
	_gon.resize(n); _dwt.resize(n); _ovt.resize(n); _ngt.resize(n); _dmt.resize(n); _ddt.resize(n)
	_sig.resize(n); _on.resize(n); _ain.resize(n)
	_hs.resize(n * HIST); _ht.resize(n * HIST)
	for i in range(o, n):
		_ax[i] = INF
		_amt[i] = t
		_gon[i] = -1.0; _dwt[i] = -1.0; _ovt[i] = -1.0; _ngt[i] = -1.0; _dmt[i] = -1.0; _ddt[i] = -1.0
		_ain[i] = -1.0
		_sig[i] = -1
		_sgt[i] = t
		_flt[i] = t
		for k in HIST:
			_hs[i * HIST + k] = -1


## Host, the end of each swarm tick.
func tick(dt: float) -> void:
	t += dt
	var cr: Array = sw.creatures
	var n := cr.size()
	if n == 0:
		return
	if n != _n:
		_grow(n)
	if t - _act_t >= 0.3:
		_act_t = t
		_act.clear()
		for c in sw._active:
			_act[int(c["id"])] = true
		_build_dgrid()
	var k := mini(n, ceili(n * dt * SAMPLE_HZ))
	for _i in k:
		_cur = (_cur + 1) % n
		_sample(cr[_cur], _cur)
	if _marks != null:
		_draw_marks()


var _big := PackedInt32Array()  # the Destroyer- and Grappler-class, by id
var _big_n := -1


func _build_dgrid() -> void:
	_dgrid.clear()
	# (its own list, Destroyer- and Grappler-class: the swarm's _dall is the Destroyer-class only, its anchors')
	if _big_n != sw.creatures.size():
		_big_n = sw.creatures.size()
		_big.clear()
		var kis: PackedByteArray = sw._ki
		for q in _big_n:
			if kis[q] == Swarm.K_DESTROYER or kis[q] == Swarm.K_GRAPPLER:
				_big.append(q)
	# (THE BETA STORE: by id, straight from the store's arrays)
	var alv: PackedByteArray = sw._alive
	var det: PackedByteArray = sw._det
	for id in _big:
		if alv[id] == 0 or (det[id] == 0 and sw.blobs[sw._bl[id]].get("asleep", false)):
			continue  # (a formation asleep isn't drawn or simulated: nothing there to run into)
		if sw._ki[id] == Swarm.K_GRAPPLER and det[id] == 0:
			continue  # (a Grappler-class in its mass: at its fixed place, nothing steps it)
		var p := _where(id)
		var key := Vector2i(floori(p.x / 40.0), floori(p.z / 40.0))
		if not _dgrid.has(key):
			_dgrid[key] = PackedInt32Array()
		var a: PackedInt32Array = _dgrid[key]
		a.append(id)
		_dgrid[key] = a


## Where it really is (one in its formation's mass is drawn at its place in it).
func _where(id: int) -> Vector3:
	var c: Dictionary = sw.creatures[id]  # (its "latched" and its offset: still the record's, stage 2 / slice 1c)
	if sw._det[id] != 0 or Swarm.blatched(c):
		return sw._pos[id]
	var b: Dictionary = sw.blobs[sw._bl[id]]
	var bp: Vector3 = b["pos"]
	var off: Vector3 = Swarm.boff(c)
	return Vector3(bp.x + off.x, bp.y, bp.z + off.z)


## Where it is in the swarm's life: 0 in its formation's mass, 1 active (simulated), 2 dormant, 3 on a hull.
func _loc(c: Dictionary, id: int) -> int:
	if Swarm.blatched(c):
		return 3
	if sw._det[id] == 0:
		return 0
	return 1 if _act.has(id) else 2


## Its gait (the shader's walk / run cycle) is playing.
func _gait(c: Dictionary, id: int, ki: int) -> bool:
	var fl: int = sw._fl[id]
	if fl & (Swarm.F_LATCHED | Swarm.F_AIR | Swarm.F_WIND | Swarm.F_SWING | Swarm.F_DOWN):
		return false
	match ki:
		Swarm.K_TANK, Swarm.K_WARRIOR:
			return Swarm.new_look and (int(c.get("alv", 0)) == 0 or (ki == Swarm.K_TANK and int(c.get("alv", 0)) == Swarm.TL_WALK))
		Swarm.K_GRAPPLER:
			# (z: its turn signal; + G_BRACE_Z braced (+ G_PIN_Z pinning), or + G_RUN_Z its charge cycle (the v2, broken off))
			var z := float(Swarm.bgz_or(c, 0.0))
			return not (z >= Swarm.G_BRACE_Z - 1.5 and z < Swarm.G_RUN_Z - 1.5)
		Swarm.K_DESTROYER:
			return int(c.get("gq", -2)) > 0
	return false


func _sample(c: Dictionary, id: int) -> void:
	if Swarm.binert(c):
		return
	var ki: int = sw._ki[id]
	var alive: bool = sw._alive[id] != 0
	var loc := _loc(c, id)
	if not alive:
		if loc == 1:
			if _ddt[id] < 0.0:
				_ddt[id] = t
			elif t - _ddt[id] > 2.0:
				_raise(c, id, C_DEAD, t - _ddt[id], loc, ki)
		else:
			_ddt[id] = -1.0
			_clear(id, C_DEAD)
		return
	_ddt[id] = -1.0
	if loc != 1:
		_ain[id] = -1.0
	elif _ain[id] < 0.0:
		_ain[id] = sw._herd_t  # (broken off again, or woken: its last think is from before it went back into its mass)
	if loc == 0:
		_on[id] = 0  # (in the mass: the formation's to move)
		_ax[id] = INF
		_gon[id] = -1.0
		return
	var p: Vector3 = sw._pos[id]
	var fl: int = sw._fl[id]
	var goal: int = sw._goal[id] if loc == 1 else -1
	if loc != 2:
		_dmt[id] = -1.0
	if loc != 1:
		_ngt[id] = -1.0
	if loc != (_sig[id] & 3) or _sig[id] < 0 or (goal >= 0 and goal != ((_sig[id] >> 2) & 15)):
		_ax[id] = INF  # (a fresh start where it is now: broken off, woken, let go, a new goal; the time it lay dormant, rode in its mass or stood at its herd's place isn't "standing")
	var gait := _gait(c, id, ki)
	# the state's signature and its short history
	var sg := loc | (maxi(goal, 0) << 2) | (fl << 6) | ((1 if gait else 0) << 13) | ((1 if sw._atk[id] != 0 else 0) << 14) \
		| ((1 if Swarm.bfx(c, Swarm.X_DWL, "dwl") else 0) << 15) | ((1 if Swarm.bfx(c, Swarm.X_DWU, "dwu") else 0) << 16)
	if sg != _sig[id]:
		var o := id * HIST
		for q in range(HIST - 1, 0, -1):
			_hs[o + q] = _hs[o + q - 1]
			_ht[o + q] = _ht[o + q - 1]
		_hs[o] = sg
		_ht[o] = t
		if (sg >> 6) & 63 != (_sig[id] >> 6) & 63 or _sig[id] < 0:
			_flt[id] = t
		_sig[id] = sg
		_sgt[id] = t
	# moved?
	var yaw: float = sw._yaw[id]
	if _ax[id] == INF or Vector2(p.x - _ax[id], p.z - _az[id]).length() > SPOT_M[ki] or absf(angle_difference(_ay[id], yaw)) > TURN_RAD:
		_ax[id] = p.x
		_az[id] = p.z
		_ay[id] = yaw  # (turning round counts as moving: a Destroyer-class swinging round at a crawl strides on the spot)
		_amt[id] = t
	var still := t - _amt[id]
	if gait:
		if _gon[id] < 0.0:
			_gon[id] = t
	else:
		_gon[id] = -1.0
	var hit := 0
	var how := 0.0
	# running on the spot (a Laser-class has no gait of its own here)
	if gait and _gon[id] >= 0.0 and not (goal == Swarm.G_HUNT and float(sw._nd[id]) < AT_PREY[ki]):
		# (pressed on its prey with the rest of the mob - a downed machine, the hull shoving them off - is the fight, not a stall)
		var g := minf(still, t - _gon[id])
		if g > SPOT_T[ki]:
			hit |= C_SPOT
			how = maxf(how, g)
	# a passing state that never passes
	for f in STATE_T:
		if fl & int(f) and t - _flt[id] > float(STATE_T[f]):
			hit |= C_STATE
			how = maxf(how, t - _flt[id])
	if ki == Swarm.K_DESTROYER and Swarm.bfx(c, Swarm.X_DWU, "dwu"):
		if _dwt[id] < 0.0:
			_dwt[id] = t
		elif t - _dwt[id] > DWU_T:
			hit |= C_STATE
			how = maxf(how, t - _dwt[id])
	else:
		_dwt[id] = -1.0
	if loc == 1:
		# active: is it being stepped at all?
		var thk: float = sw._thk[id]
		if sw._tn > 0 and thk >= 0.0 and sw._herd_t - maxf(thk, _ain[id]) > LOD_T:
			hit |= C_LOD
			how = maxf(how, sw._herd_t - thk)
			if not (_on[id] & C_LOD):
				LogBatch.out("STALL lod detail #%d: last stepped %.2f, swarm clock %.2f, in active %s, in dormant %s, detached %s" % [id, thk, sw._herd_t,
					sw._active.has(c), sw._dormant.has(c), sw._det[id] != 0])
		if goal == Swarm.G_NONE and sw._tn > 0 and ki != Swarm.K_LASER:
			if _ngt[id] < 0.0:
				_ngt[id] = t
			elif t - _ngt[id] > NOGOAL_T:
				hit |= C_NOGOAL
				how = maxf(how, t - _ngt[id])
		else:
			_ngt[id] = -1.0
		# somewhere to go, far from it, standing
		if not gait and (fl & (Swarm.F_AIR | Swarm.F_WIND | Swarm.F_SWING | Swarm.F_DOWN | Swarm.F_LATCHED)) == 0 and not Swarm.bfx(c, Swarm.X_GB, "gb") and not c.has("hold"):
			var gd := _goal_d(c, id, goal, ki)
			var lim: float = HERD_T if goal == Swarm.G_HERD or goal == Swarm.G_GROUP else float(GOAL_T[ki])
			if Swarm.bfx(c, Swarm.X_GG, "gg") or (Swarm.bpst(c) != null) or (ki == Swarm.K_TANK and sw._vrole[id] == Swarm.ROLE_HANG):
				lim = GUARD_T  # (a Grappler-class planted behind its claws under fire, or reeling from a parry; a Tank-class hanger off its pilot, waiting its moment: within limits)
			if gd > (HERD_PLACE_M if goal == Swarm.G_HERD or goal == Swarm.G_GROUP else float(GOAL_NEAR[ki])) and still > lim:
				hit |= C_GOAL
				how = maxf(how, still)
		# on the ground
		if (fl & (Swarm.F_AIR | Swarm.F_LATCHED | Swarm.F_SWING)) == 0 and not c.has("lift_on"):
			var gh := Terrain.height(p.x, p.z)
			if absf(p.y - gh) > GROUND_M and absf(float(Swarm.blift_or(c, 0.0))) < 0.01:
				hit |= C_GROUND
				how = maxf(how, 0.0)
	elif loc == 2:
		# dormant: a statue in a pilot's reach while the swarm has room?
		var near := false
		if sw._active.size() < int(sw.max_active * Swarm.WAKE_CROWD):
			for j in sw._tn:
				if sw._tpil[j] != 0 and Vector2(sw._tpx[j] - p.x, sw._tpz[j] - p.z).length() < DORM_R:
					near = true
					break
		if near:
			if _dmt[id] < 0.0:
				_dmt[id] = t
			elif t - _dmt[id] > DORM_T:
				hit |= C_DORMANT
				how = maxf(how, t - _dmt[id])
		else:
			_dmt[id] = -1.0
	# inside another Destroyer-class
	if ki == Swarm.K_DESTROYER or ki == Swarm.K_GRAPPLER:
		var inside := _inside(id, p)
		if inside:
			if _ovt[id] < 0.0:
				_ovt[id] = t
			elif t - _ovt[id] > OVERLAP_T:
				hit |= C_OVERLAP
				how = maxf(how, t - _ovt[id])
		else:
			_ovt[id] = -1.0
	for bit in CAUSES:
		if hit & int(bit):
			_raise(c, id, int(bit), how, loc, ki)
		elif _on[id] & int(bit):
			_clear(id, int(bit))


## How far it is from where its goal wants it.
func _goal_d(c: Dictionary, id: int, goal: int, ki: int) -> float:
	var p: Vector3 = sw._pos[id]
	if (Swarm.bsp(c) != null) and goal == Swarm.G_HERD:
		var sp: Vector2 = Swarm.bsp(c)  # (THE SHIELDS: on post duty its goal is its post, not its place in the mass)
		return Vector2(sp.x - p.x, sp.y - p.z).length()
	match goal:
		Swarm.G_HERD, Swarm.G_GROUP:
			var b: Dictionary = sw.blobs[sw._bl[id]]
			var bp: Vector3 = b["pos"]
			var off: Vector3 = Swarm.boff(c)
			return Vector2(bp.x + off.x - p.x, bp.z + off.z - p.z).length()
		Swarm.G_HUNT, Swarm.G_CREEP, Swarm.G_VANGUARD:
			if goal == Swarm.G_VANGUARD and (Swarm.blp(c) != null):
				var lp: Vector2 = Swarm.blp(c)
				return Vector2(lp.x - p.x, lp.y - p.z).length()
			if goal == Swarm.G_CREEP:
				var cs: float = minf(float(Swarm.ATTN_PICK_R[mini(ki, 3)]) * Swarm.ATTN_CREEP_STOP, Swarm.ATTN_CREEP_MAX)
				return float(sw._nd[id]) - cs
			return float(sw._nd[id])
	return 0.0


func _inside(id: int, p: Vector3) -> bool:
	var gi: bool = sw._ki[id] == Swarm.K_GRAPPLER
	var cx := floori(p.x / 40.0)
	var cz := floori(p.z / 40.0)
	for gx in range(cx - 1, cx + 2):
		for gz in range(cz - 1, cz + 2):
			var a = _dgrid.get(Vector2i(gx, gz))
			if a == null:
				continue
			for j in (a as PackedInt32Array):
				if j == id:
					continue
				if sw._alive[j] == 0 or (not _act.has(id) and not _act.has(j)):
					continue  # (neither simulated - a dormant one and one in a mass - is no collision the swarm steps: see the doc's not-fixed list)
				var q := _where(j)
				var go: bool = sw._ki[j] == Swarm.K_GRAPPLER
				if (gi or go) and not (_act.has(id) and _act.has(j) and float(sw._nd[id]) < Swarm.SEP_NEAR and float(sw._nd[j]) < Swarm.SEP_NEAR):
					continue  # (a Grappler-class pair: both simulated and inside the separation's reach, Swarm.SEP_NEAR)
				# (Destroyer-class pairs: OVERLAP_K of their spacing; with a Grappler-class (2026-10-26): its body in the
				# other's, OVERLAP_G of their separation)
				var lim := Swarm.D_SPACING * OVERLAP_K if not gi and not go else (Swarm.G_SEP if gi and go else Swarm.GD_SEP) * OVERLAP_G
				if Vector2(q.x - p.x, q.z - p.z).length() < lim:
					if not (_on[id] & C_OVERLAP) and _ovt[id] >= 0.0 and t - _ovt[id] > OVERLAP_T:
						LogBatch.out("STALL overlap detail #%d with #%d (%s, %s, %.1f m)" % [id, j, "active" if _act.has(j) else ("dormant" if sw._det[j] != 0 else "in its mass"),
							"asleep formation" if sw.blobs[sw._bl[j]].get("asleep", false) else "awake", Vector2(q.x - p.x, q.z - p.z).length()])
					return true
	return false


func _state_text(sg: int) -> String:
	if sg < 0:
		return "-"
	var loc: int = sg & 3
	var goal: int = (sg >> 2) & 15
	var fl: int = (sg >> 6) & 127
	var s: String = ["mass", "active", "dormant", "latched"][loc]
	if loc == 1:
		s += "/" + ["none", "hunt", "herd", "creep", "vanguard", "busy", "group"][clampi(goal, 0, 6)]
	var fs := []
	for f in [[Swarm.F_LATCHED, "latched"], [Swarm.F_SWING, "swing"], [Swarm.F_AIR, "air"], [Swarm.F_WIND, "coiled"], [Swarm.F_PREY, "prey"], [Swarm.F_DOWN, "down"]]:
		if fl & int(f[0]):
			fs.append(f[1])
	if (sg >> 13) & 1:
		fs.append("gait")
	if (sg >> 14) & 1:
		fs.append("claim")
	if (sg >> 15) & 1:
		fs.append("charging")
	if (sg >> 16) & 1:
		fs.append("windup")
	if not fs.is_empty():
		s += " [" + ",".join(fs) + "]"
	return s


func _lod_text(c: Dictionary, id: int, loc: int) -> String:
	if loc != 1:
		return "-"
	var nd: float = sw._lod[id] if sw._nd[id] > 0.0 else 0.0
	return "every %d (%.0f m)" % [(1 if nd <= Swarm.LOD_CLOSE else 2) if nd <= Swarm.LOD_NEAR else (3 if nd <= Swarm.LOD_FAR else 6), nd]


func _raise(c: Dictionary, id: int, cause: int, how: float, loc: int, ki: int) -> void:
	var key := "%d:%d" % [id, cause]
	var p: Vector3 = sw._pos[id]
	if flags.has(key) and (_on[id] & cause):
		var f: Dictionary = flags[key]
		f["t1"] = t
		f["worst"] = maxf(float(f["worst"]), how)
		return
	_on[id] |= cause
	var hist := []
	for q in HIST:
		var sg := _hs[id * HIST + q]
		if sg >= 0:
			hist.append("%.1fs %s" % [_ht[id * HIST + q], _state_text(sg)])
	var goal := "-"
	if loc == 1:
		goal = ["none", "hunt", "herd", "creep", "vanguard", "busy", "group"][clampi(int(sw._goal[id]), 0, 6)]
		goal += " (%.0f m off)" % _goal_d(c, id, int(sw._goal[id]), ki)
	var cname: String = CAUSES[cause]
	if flags.has(key):
		var f: Dictionary = flags[key]
		f["t1"] = t
		f["n"] = int(f.get("n", 1)) + 1
		f["worst"] = maxf(float(f["worst"]), how)
	else:
		flags[key] = {"id": id, "kind": KIND_NAME[ki], "cause": cname, "t0": t, "t1": t, "worst": how, "n": 1, "pos": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)],
			"state": _state_text(_sig[id]), "goal": goal, "lod": _lod_text(c, id, loc), "blob": int(sw._bl[id]), "hist": hist}
	counts[cname] = int(counts.get(cname, 0)) + 1
	var kk: String = KIND_NAME[ki] + "/" + cname
	by_kind[kk] = int(by_kind.get(kk, 0)) + 1
	raised += 1
	if _print_left > 0:
		var tk: String = KIND_NAME[ki] + "/" + CAUSES[cause] + "/" + str(sw._goal[id])
		if loc == 1 and not _traced.has(tk) and _traced.size() < 24:
			_traced[tk] = true
			sw.trace_ids[id] = 6  # (its next few thinks printed: STALLTRACE; one of each class, cause and goal)
		_print_left -= 1
		LogBatch.out("STALL %s #%d %s at (%.0f, %.0f, %.0f) %.1f s | state %s | goal %s | lod %s | formation %d | history: %s" % [cname, id, KIND_NAME[ki],
			p.x, p.y, p.z, how, _state_text(_sig[id]), goal, _lod_text(c, id, loc), int(sw._bl[id]), "; ".join(hist)])
		if ki == Swarm.K_DESTROYER and Swarm.bfx(c, Swarm.X_DWU, "dwu"):
			LogBatch.out("STALL wind-up detail #%d: dwu %.2f, in the swarm's active %s, dormant %s, its Destroyer list %s (%d of %d), detached %s, sp %s" % [id, Swarm.bdwu(c),
				sw._active.has(c), sw._dormant.has(c), sw._dall.has(c), sw._dall_n, sw.creatures.size(), sw._det[id] != 0, (Swarm.bsp(c) != null)])
	if _shots_left > 0 and DisplayServer.get_name() != "headless":
		_shots_left -= 1
		_shot.call_deferred(id, cname)


func _clear(id: int, cause: int) -> void:
	_on[id] &= ~cause


## Flagged now (for the bug note: a report filed while stalls are on).
func active_list(most := 12) -> Array:
	var out := []
	for key in flags:
		var f: Dictionary = flags[key]
		var id: int = f["id"]
		if id < _on.size() and _on[id] != 0 and t - float(f["t1"]) < 2.0:
			out.append({"id": id, "kind": f["kind"], "cause": f["cause"], "for_s": snappedf(float(f["worst"]), 0.1), "pos": f["pos"], "state": f["state"], "goal": f["goal"], "lod": f["lod"]})
			if out.size() >= most:
				break
	return out


func summary() -> Dictionary:
	var worst := flags.values()
	worst.sort_custom(func(a, b): return float(a["worst"]) > float(b["worst"]))
	return {"t": snappedf(t, 0.1), "creatures": _n, "flags": flags.size(), "raised": raised, "by_cause": counts, "by_kind_cause": by_kind,
		"worst": worst.slice(0, 20), "budget": budget}


func finish() -> void:
	var s := summary()
	var n: int = s["flags"]
	var line := "STALL WATCH %s: %d creatures stuck (budget %d) over %.0f s; by cause %s; by class %s" % ["PASS" if n <= budget else "FAIL",
		n, budget, t, JSON.stringify(counts), JSON.stringify(by_kind)]
	print(line)
	for f in (s["worst"] as Array).slice(0, 8):
		LogBatch.out("STALL WORST %s #%d %s %.1f s at %s | %s | goal %s | lod %s" % [f["cause"], f["id"], f["kind"], f["worst"], str(f["pos"]), f["state"], f["goal"], f["lod"]])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var fj := FileAccess.open(out_dir.path_join("stall_watch.json"), FileAccess.WRITE)
	if fj != null:
		fj.store_string(JSON.stringify(s, "  "))
	var fl := FileAccess.open(out_dir.path_join("stall_watch.log"), FileAccess.WRITE)
	if fl != null:
		fl.store_line(line)
		var all := flags.values()
		all.sort_custom(func(a, b): return float(a["worst"]) > float(b["worst"]))
		for f in all:
			fl.store_line(JSON.stringify(f))


# --- windowed: the markers and the shots ---------------------------------------------------

func _shot(id: int, cause: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	await RenderingServer.frame_post_draw
	var img := tree.root.get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	img.save_png(out_dir.path_join("stall_%s_%d.png" % [cause, id]))


## The red markers over the flagged ones (windowed): one MultiMesh, rewritten a few times a second.
func markers(parent: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or _marks != null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var m := PrismMesh.new()
	m.size = Vector3(5, -6, 5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.1, 0.1)
	mat.no_depth_test = true
	m.material = mat
	mm.mesh = m
	mm.instance_count = 64
	mm.visible_instance_count = 0
	_marks = MultiMeshInstance3D.new()
	_marks.multimesh = mm
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
	_marks.top_level = true
	parent.add_child(_marks)


func _draw_marks() -> void:
	_mark_n += 1
	if _mark_n % 10 != 0:
		return
	var mm := _marks.multimesh
	var k := 0
	for id in _on.size():
		if _on[id] == 0 or k >= mm.instance_count:
			continue
		if sw._alive[id] == 0 and (_on[id] & C_DEAD) == 0:
			continue
		var p := _where(id)
		mm.set_instance_transform(k, Transform3D(Basis(), p + Vector3(0, float(Swarm._HALF_H[KIND_KEY[sw._ki[id]]]) * 2.0 + 8.0, 0)))
		k += 1
	mm.visible_instance_count = k
