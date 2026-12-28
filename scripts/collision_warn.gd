class_name CollisionWarn
extends RefCounted
## THE COLLISION WARNING (0.7.10; a player's suggestion 2026-12-21, "Proximity warning for Grappler class": "if we decide to look
## away from the direction we're moving there is no warning if we're about to crash to a grappler"; the Developer: "could tie into
## the flight marker that's in, a collision warning for the player if their current course is on track to whack into something e.g.
## grappler, destroyer, fort class, wall?"). SETTINGS > HUD & CAMERA > COLLISION WARNING (Game.col_warn, on by default).
##
## The course: straight on as the machine is going now (its velocity, what the FLIGHT PATH MARKER shows), feet to head
## (LaserNet.body_top), looked along out to warn_s() + LOOK_PAD s in four parts (PARTS: one a frame, each every PART_EVERY s). The
## first thing on it that it would hit hard enough to hurt, by the shapes the machine really collides with:
##   - a Grappler-class or a Destroyer-class: Swarm._grid's cells along the course (the ones Swarm.body_push shoves a machine off),
##     their own motion counted (one coming at you is met sooner); never the Tank-class or smaller (in a horde they're everywhere),
##   - a Fort-class's legs, hide and abdomen (FortClass.collide, sampled near it),
##   - a building: a sturdy one's walls, or a house (a hut up, HOUSE_MASS) met fast enough to be a strike (Props' footprints),
##   - Props.solids (bridges, piers, works) and the zone's hard landmarks (their boxes), and the rest of Props.collide, sampled:
##     THE SEAWALL's concrete, the Hive's rocks and spire, the tunnels' walls, the drift cavern, the simulator's blocks,
##   - in NOE, the ground or the sea: with the terrain assist on, only ground it couldn't climb over at its best (a cliff, a sheer
##     bank); with it off, any rise in the way.
## On the ground (0.7.11, a player on THE SEAWALL: "Buildings and the seawall don't have the collision warning"): boosting along it
## (Shift, up to 360 km/h) or sliding on from that, GROUND_V or more, the walls and buildings only (part 1), the feet's line
## following the ground (_floor). It was off there. Slower, on the legs: nothing (they stop in a few metres).
## Never trees or poles (the woods are everywhere low down: FORMATION LOCK and the strike say those).
## Into it at HURT_V or more (a bump slower; a house: STRIKE_V, as main_combat._strike). Warned from warn_s() out (1.5 s slow,
## 2.5 s at full boost), held on while the same threat stays under warn_s() + LOOK_PAD, HOLD s after. Drawn (draw, the HUD's over
## layer, every layout and both views): the FLIGHT PATH MARKER red (Hud._fp_marker, even with the marker's own setting off),
## brackets round it, COLLISION over it and what and the seconds under it; the marker off the screen (looking away) or behind the
## zoom: a red arrow at the screen's edge toward the threat, the same words by it; the threat itself marked when it's in view.
## The tone: the cockpit's two low blips (CockpitAudio "deny", FORMATION RELEASED - COLLISION WARNING's: Formation.HOP_GONE), once
## a new threat that's off the screen (the Developer 2026-12-21: "silent if in view": one in front of you has the red marker only;
## TONE_GAP s apart at least; the same one again inside TONE_SAME s: none). A tell only: nothing steered, slowed or
## softened. The local player's HUD only: nothing sent.
## --cwlog: CW ON / OFF lines (HIT: it came to the impact; MISS: it didn't) and each part's cost every 5 s (CWCOST).
## Tests: --col-warn=on|off (Game), --cw-assist=off (NOE's terrain assist off at the start), --cw-aim=grappler|fortleg|hill (the
## machine turned at that, straight on, till the warning's on).

const PARTS := 4  # the look in parts, one a frame at most, in turn ...
const PART_EVERY := 0.08  # s: ... each again once its last look is this old (at 60 fps: 4 looks in 5 frames, each part every 5th)
const MIN_LEAD := 0.6  # s: a threat first seen nearer than this isn't warned of (too late to do anything: the crash says it)
const MIN_V := 15.0  # m/s: slower, nothing (Hud.FP_MIN: the marker isn't drawn either)
const GROUND_V := 35.0  # m/s on the ground: over any run (PilotMech.RUN_SPEED 25; the Shift skim's 100)
const GROUND_RISE := 60.0  # m the ground may climb or fall along the course (on the ground)
const STEP_UP := 1.5  # m: ... a box no higher than this over it is stepped up onto
const WARN_MIN := 1.5  # s out, slow
const WARN_MAX := 2.5  # s out, fast
const WARN_K := 150.0  # warn_s: 1.2 s + the speed / this
const LOOK_PAD := 0.6  # s looked past warn_s(): a warning on stays on through it
const LOOK_MAX := 900.0  # m: the most of the course looked along
const HOLD := 0.35  # s on after the last yes
const TONE_GAP := 1.5  # s between tones at least
const TONE_SAME := 5.0  # s: the same threat again inside this gets no tone of its own
const R := 4.0  # m: the machine's reach against walls and buildings (main_combat._props_collision: Props.collide's radius)
const BODY_R := 3.5  # against the BETA's bodies (main_state BODY_R: Swarm.body_push)
const HURT_V := 10.0  # m/s into it: PilotMech.CRASH_HARMLESS (slower: a bump); the Grappler-class hurts from 8 (G_BODY_SAFE)
const STRIKE_V := 28.0  # a house: main_state STRIKE_SAFE, by its closing speed or a third of the speed (main_combat._strike)
const STRIKE_SIDE := 0.35
const VN_HOLD := 0.7  # (the warning on: that threat holds it down to this much of HURT_V / STRIKE_V, so a speed near the line doesn't flicker it)
const HOUSE_MASS := 0.5  # Props.prop_mass: huts up (HardDash.LATCH_MASS); a shed, a greenhouse or a fence bursts
const ROOF_SKIM := 2.0  # m under a house's top: skimming it, not a strike
const STURDY_ROOF := 4.5  # (Props._sturdy_collide: that close to its roof, it's stood on)
const GRID := 32.0  # (Swarm._grid's cell)
const BETA_LANE := 26.0  # m either side of the course its cells are read (a Destroyer-class's 15.8 m half-width, the machine, slack)
const BETA_RUN := 60.0  # m/s: the course read further on by this (one coming at you: a Destroyer-class's top is 56)
const CELL := 100.0  # (Props.TREE_CELL: the buildings' grid)
const COARSE := 24.0  # m between the sampled looks (each R + COARSE / 2 round, so nothing between them is missed)
const FINE := 4.0  # m between the looks round a coarse one that met something
const FORT_R := 94.0  # m round a Fort-class's middle it's looked for (FortClass.collide: nothing past 90)
const FORT_STEP := 6.0  # m between FortClass.collide's looks, where the course is over a leg or its body (_fort_win)
const GROUND_STEP := 36.0  # m between the ground's samples (_gnd: ~1.5 us each, ~8 us with a deck: THE SEAWALL) ...
const GROUND_N := 10  # ... at most
const ASSIST_A := 40.0  # m/s^2: the NOE terrain assist's climb at its hardest (PilotMech: G + 40)
const ASSIST_V := 65.0  # m/s: its fastest climb (PilotMech.NOE_PULLUP_V)

enum {K_NONE, K_GRAPPLER, K_DESTROYER, K_FORT, K_SEAWALL, K_BUILDING, K_OBSTACLE, K_TERRAIN}
const WHAT := ["", "GRAPPLER-CLASS", "DESTROYER-CLASS", "FORT-CLASS", "THE SEAWALL", "BUILDING", "OBSTACLE", "TERRAIN"]

static var on := false  # the warning's up
static var tti := 0.0  # s to the impact
static var at := Vector3.ZERO  # what it'll hit (world): the BETA's body, else the point on the course
static var kind := K_NONE
static var key := 0  # the threat (one tone each)
static var _hold := 0.0
static var _tone_t := 0.0
static var _toned := -1
static var _toned_ms := -100000
static var _on_t := 0.0
static var _lead := 0.0  # (--cwlog) s out when this threat was first warned of
static var _hit := false  # (--cwlog) it came within a look of the impact
# Each part's last look (PARTS: one a frame, so no frame pays for them all): what it found, how long ago.
static var _pt := PackedFloat32Array([INF, INF, INF, INF])  # s to the impact, as of that look (INF: nothing)
static var _page := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
static var _pk := PackedInt32Array([0, 0, 0, 0])
static var _pkey := PackedInt32Array([0, 0, 0, 0])
static var _pat := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
static var _pvn := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
# A look's best so far, and what it's looking with.
static var _bt := INF
static var _bk := K_NONE
static var _bkey := 0
static var _bat := Vector3.ZERO
static var _bvn := 0.0
static var _hk := K_NONE  # (_hard: whose push it was)
static var _a := Vector3.ZERO  # the machine's feet
static var _v := Vector3.ZERO  # its velocity
static var _hz := 0.0  # s looked along
static var _top := 16.0
static var _gd := false  # on the ground (GROUND_V): the look follows it
static var _sw: Swarm
static var _kis := PackedByteArray()  # (Swarm._ki, during a look only)
static var _pr: Props
static var _stamp := PackedInt32Array()  # (buildings: last look's number, each counted once)
static var _stamp_n := 0
static var _lstamp := PackedInt32Array()  # (landmarks: the same)
static var _lmo: Landmarks
static var _win := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])  # (_fort_win: up to 9 stretches)
static var _wn := 0
static var _dia := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # (_mark)
static var _sax := -1  # (_slab: the axis it went in by, -1 already inside; _sneg: in by the low face)
static var _sneg := false
static var _log := "--cwlog" in OS.get_cmdline_user_args()
static var _cost_n := PackedInt32Array([0, 0, 0, 0])
static var _cost_us := PackedInt64Array([0, 0, 0, 0])  # BETA, walls and buildings, Fort-class, ground
static var _cost_max := PackedInt64Array([0, 0, 0, 0])
static var _cost_t := 0.0
static var _cost_frames := 0
static var _next := 0  # (the part whose turn it is)
static var _plain := false  # (_gnd)
static var _aim := _arg("--cw-aim=")
static var _assist_off := "--cw-assist=off" in OS.get_cmdline_user_args()
static var _aim_pt := Vector3.INF


static func _arg(pre: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(pre):
			return a.substr(pre.length())
	return ""


## s out it warns at this speed (m/s).
static func warn_s(spd: float) -> float:
	return clampf(1.2 + spd / WARN_K, WARN_MIN, WARN_MAX)


## THE collision tone (one shared one: the cockpit's two low blips, CockpitAudio "deny"; FORMATION RELEASED - COLLISION
## WARNING's too). `main`: main.gd. Any caller's tone holds off the next for TONE_GAP s (no two on top of each other).
static func cue(main: Node) -> void:
	if _tone_t > 0.0:
		return
	_tone_t = TONE_GAP
	if main != null and "audio" in main and main.audio != null:
		main.audio.tone("deny")


static func tick(hud: Hud, delta: float) -> void:
	_tone_t = maxf(_tone_t - delta, 0.0)
	for i in PARTS:
		_page[i] += delta
	var p: PilotMech = hud.p
	var live: bool = Game.col_warn and p != null and p.alive and p.phase == "mech" and not p.downed \
			and hud.results.is_empty()
	var spd := p.vel.length() if live else 0.0
	_gd = live and p.grounded and not p.noe
	live = live and spd >= (GROUND_V if _gd else MIN_V)
	var ws := warn_s(spd)
	if live:
		if _aim != "" or _assist_off:
			_test_hooks(p)
		# This frame's part, if its turn has come (one a frame at most: no frame pays for them all).
		var part := 1 if _gd else _next
		if _gd:
			_pt[0] = INF
			_pt[2] = INF
			_pt[3] = INF
		if _page[part] >= PART_EVERY:
			_next = (_next + 1) % PARTS
			var t0 := Time.get_ticks_usec() if _log else 0
			_look(p, part, ws + LOOK_PAD)
			_pt[part] = _bt
			_page[part] = 0.0
			if _bt < INF:
				_pk[part] = _bk
				_pkey[part] = _bkey
				_pat[part] = _bat
				_pvn[part] = _bvn
			if _log:
				_cost(part, Time.get_ticks_usec() - t0)
		if _log:
			_cost_t += delta
	else:
		_pt.fill(INF)
	# The soonest of the parts' (each as of its look, less the time since).
	var bi := -1
	var bt := INF
	for i in PARTS:
		var ti := _pt[i] - _page[i]
		if _pt[i] < INF and ti > -0.15 and ti < bt:
			bt = maxf(ti, 0.0)
			bi = i
	if bi >= 0 and (bt <= ws or (on and _pkey[bi] == key and bt <= ws + LOOK_PAD)) and (bt >= MIN_LEAD or (on and _pkey[bi] == key)):
		_set_on(hud, p, spd, delta, bi, bt)
		return
	if not on:
		return
	tti = maxf(tti - delta, 0.0)
	_hold -= delta
	_on_t += delta
	if _hold <= 0.0 or not live:
		if _log:
			LogBatch.out("CW OFF after %.1f s: %s %s (warned %.2f s out)" % [_on_t, WHAT[kind], "HIT" if _hit else "MISS", _lead])
		on = false
		kind = K_NONE


static func _set_on(hud: Hud, p: PilotMech, spd: float, step: float, bi: int, bt: float) -> void:
	var fresh := not on or _pkey[bi] != key
	if fresh:
		if on and _log:
			LogBatch.out("CW OFF after %.1f s: %s %s (warned %.2f s out; another threat now)" % [_on_t, WHAT[kind], "HIT" if _hit else "MISS", _lead])
		_on_t = 0.0
		_lead = bt
		_hit = false
	else:
		_on_t += step
	on = true
	tti = bt
	at = _pat[bi]
	kind = _pk[bi]
	key = _pkey[bi]
	_hold = HOLD
	if bt <= 0.12:
		_hit = true
	if not fresh:
		return
	var now := Time.get_ticks_msec()
	var q: Vector3 = hud._proj(at)
	var seen := q.z > 0.0 and hud._on_screen(q, hud.size.x, hud.size.y, 60.0)  # (in view, as draw's: the marker says it, no tone)
	var tone := not seen and _tone_t <= 0.0 and not (key == _toned and now - _toned_ms < int(TONE_SAME * 1000.0))
	if _log:
		var mn = p.get_parent()
		LogBatch.out("CW ON %s #%x: %.2f s out (warns at %.2f), %.0f m, into it %.0f m/s, %.0f km/h, agl %.1f, noe %s assist %s%s%s" % [WHAT[kind], key, bt,
			warn_s(spd), bt * spd, _pvn[bi], spd * 3.6, p.agl, p.noe, p.assist, " at %.1f s" % float(mn.mission_t) if mn != null and "mission_t" in mn else "",
			", TONE" if tone else (", in view" if seen else "")])
	if tone:
		_toned = key
		_toned_ms = now
		cue(p.get_parent())


## Along the course, `hz` s out, one part (0 the big BETA, 1 walls and buildings, 2 Fort-class, 3 the ground): the first thing
## it'd hit hard enough to hurt (_bt, _bk, _bkey, _bat, _bvn; _bt INF: nothing).
static func _look(p: PilotMech, part: int, hz: float) -> void:
	_bt = INF
	_bk = K_NONE
	_a = p.pos
	_v = Vector3(p.vel.x, 0.0, p.vel.z) if _gd else p.vel
	_hz = minf(hz, LOOK_MAX / maxf(_v.length(), 1.0))
	_top = LaserNet.body_top(p.stance)
	match part:
		0:
			var sw = Game.swarm
			if sw != null and is_instance_valid(sw):
				_sw = sw
				_kis = sw._ki
				_look_beta()
				_sw = null
				_kis = PackedByteArray()  # (never held past the look: a second owner would make the swarm's next write copy its buffer)
		1:
			var pr = Game.props
			if pr != null and is_instance_valid(pr):
				_pr = pr
				_stamp_n += 1
				_look_solids()
				_look_buildings()
				_look_landmarks()
				_look_sampled()
				_pr = null
		2:
			if not FortClass.all.is_empty():
				_look_forts()
		3:
			if p.noe:
				_look_ground(p)


static func _consider(t: float, k: int, kk: int, where: Vector3, vn: float, need: float) -> void:
	if t >= _bt or vn < (need * VN_HOLD if on and kk == key else need):
		return
	_bt = t
	_bk = k
	_bkey = kk
	_bat = where
	_bvn = vn


## The cells of a grid of `size` m cells within `lane` m of the flat line a -> b, each once (no list made): walked along the
## line's longer axis, each column's cross range. mode 0: Swarm._grid (the big BETA); 1: Props._bld_grid (the buildings);
## 2: Landmarks._grid (the zone's hard landmarks).
static func _walk(mode: int, grid: Dictionary, ax: float, az: float, bx: float, bz: float, lane: float, size: float) -> void:
	var dx := bx - ax
	var dz := bz - az
	var along_x := absf(dx) >= absf(dz)
	var u0 := ax if along_x else az  # (the long axis)
	var u1 := bx if along_x else bz
	var w0 := az if along_x else ax  # (the cross axis)
	var du := dx if along_x else dz
	var slope := ((dz / dx) if along_x else (dx / dz)) if absf(du) > 0.001 else 0.0
	var wl := lane * sqrt(1.0 + slope * slope)  # (the lane across the line, measured on the cross axis)
	var lo := minf(u0, u1)
	var hi := maxf(u0, u1)
	for cu in range(floori((lo - lane) / size), floori((hi + lane) / size) + 1):
		var ua := clampf(cu * size, lo, hi)
		var ub := clampf((cu + 1) * size, lo, hi)
		var wa := w0 + (ua - u0) * slope
		var wb := w0 + (ub - u0) * slope
		for cw in range(floori((minf(wa, wb) - wl) / size), floori((maxf(wa, wb) + wl) / size) + 1):
			var cell = grid.get(Vector2i(cu, cw) if along_x else Vector2i(cw, cu))
			if cell == null:
				continue
			if mode == 0:
				_beta_cell(cell)
			elif mode == 1:
				_bld_cell(cell)
			else:
				_lm_cell(cell)


# --- The big BETA ----------------------------------------------------------------------------------------------------------

static func _look_beta() -> void:
	var grid: Dictionary = _sw._grid
	if grid.is_empty():
		return
	var hs := Vector2(_v.x, _v.z).length()
	if hs < 1.0:
		return
	var run := (hs + BETA_RUN) * _hz
	_walk(0, grid, _a.x, _a.z, _a.x + _v.x / hs * run, _a.z + _v.z / hs * run, BETA_LANE, GRID)


static func _beta_cell(cell: Array) -> void:
	for c: Dictionary in cell:
		var ki := _kis[int(c["id"])]
		if ki == Swarm.K_GRAPPLER:
			_grappler(c)
		elif ki == Swarm.K_DESTROYER:
			_destroyer(c)


## A Grappler-class: its body's round (Swarm.g_solid_r) to G_BODY_Y, its neck and crown over that, its abdomen behind
## (G_ABD_C, G_ABD_R, low): as Swarm._g_push has it. Going as it faces at its speed.
static func _grappler(c: Dictionary) -> void:
	if not Swarm.balive(c):
		return
	var cp: Vector3 = Swarm.bpos(c)
	var yaw := float(Swarm.byaw(c))
	var bs := float(Swarm.bv_or(c, c.get("pvs", 0.0)))
	var sy := sin(yaw)
	var cy := cos(yaw)
	var vx := _v.x + sy * bs  # (its facing: (-sin, 0, -cos))
	var vz := _v.z + cy * bs
	var ox := _a.x - cp.x
	var oz := _a.z - cp.z
	var oy := _a.y - cp.y
	var r0 := Swarm.g_solid_r(0.0)
	var t := INF
	if Swarm.G_OLD:
		t = _cyl(ox, oz, oy, vx, vz, 0.0, 0.0, r0 + BODY_R, -_top, Swarm.G_TOP)
	else:
		t = _cyl(ox, oz, oy, vx, vz, 0.0, 0.0, r0 + BODY_R, -_top, Swarm.G_BODY_Y)
		t = minf(t, _cyl(ox, oz, oy, vx, vz, sy * Swarm.G_CROWN_Z, cy * Swarm.G_CROWN_Z, Swarm.G_NECK_R + BODY_R, Swarm.G_BODY_Y, Swarm.G_TOP))
		t = minf(t, _cyl(ox, oz, oy, vx, vz, sy * Swarm.G_ABD_C, cy * Swarm.G_ABD_C, Swarm.G_ABD_R + BODY_R, -_top, Swarm.G_BODY_Y))
	if t >= _bt:
		return
	var ex := ox + vx * t
	var ez := oz + vz * t
	var el := sqrt(ex * ex + ez * ez)
	var vn := -(vx * ex + vz * ez) / el if el > 0.01 else Vector2(vx, vz).length()
	_consider(t, K_GRAPPLER, (K_GRAPPLER << 26) | int(c["id"]), cp + Vector3(0, 8.0, 0), vn, HURT_V)


## When (s) a point starting at (ox, oy, oz) going (vx, _v.y, vz) first comes within rr (flat) of (cx, cz), its height between
## ylo and yhi; INF: not inside _hz. Already inside: 0.
static func _cyl(ox: float, oz: float, oy: float, vx: float, vz: float, cx: float, cz: float, rr: float, ylo: float, yhi: float) -> float:
	var px := ox - cx
	var pz := oz - cz
	var aa := vx * vx + vz * vz
	var bb := 2.0 * (px * vx + pz * vz)
	var cc := px * px + pz * pz - rr * rr
	var t0 := 0.0
	var t1 := _hz
	if cc > 0.0:
		if aa < 1e-6 or bb >= 0.0:
			return INF
		var disc := bb * bb - 4.0 * aa * cc
		if disc < 0.0:
			return INF
		var sq := sqrt(disc)
		t0 = (-bb - sq) / (2.0 * aa)
		t1 = minf(t1, (-bb + sq) / (2.0 * aa))
	elif aa > 1e-6:
		t1 = minf(t1, (-bb + sqrt(maxf(bb * bb - 4.0 * aa * cc, 0.0))) / (2.0 * aa))
	if t0 > t1:
		return INF
	var vy := _v.y
	if absf(vy) < 1e-4:
		if oy <= ylo or oy >= yhi:
			return INF
	else:
		var ta := (ylo - oy) / vy
		var tb := (yhi - oy) / vy
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	return t0 if t0 <= t1 else INF


## A Destroyer-class: its boxes (Swarm.D_BOXES, as Swarm._d_push / _d_enter have them), going as it faces at its speed.
static func _destroyer(c: Dictionary) -> void:
	if not Swarm.balive(c):
		return
	var cp: Vector3 = Swarm.bpos(c)
	var yaw := float(Swarm.byaw(c))
	var bs := float(Swarm.bv_or(c, c.get("pvs", 0.0)))
	var cy := cos(yaw)
	var sy := sin(yaw)
	var vr := _v + Vector3(sy, 0.0, cy) * bs
	# Into its frame: x right (cos, 0, -sin), z back (sin, 0, cos).
	var rel := _a - cp
	var o := Vector3(rel.x * cy - rel.z * sy, rel.y, rel.x * sy + rel.z * cy)
	var d := Vector3(vr.x * cy - vr.z * sy, vr.y, vr.x * sy + vr.z * cy)
	var best := INF
	var bax := -1
	var bneg := false
	for bx in Swarm.D_BOXES:
		var t := _slab(o, d, (bx[0] as Vector3) - Vector3.ONE * BODY_R, (bx[1] as Vector3) + Vector3.ONE * BODY_R, minf(_hz, _bt))
		if t < best:
			best = t
			bax = _sax
			bneg = _sneg
	if best >= _bt:
		return
	var nl := Vector3.ZERO  # (the face it goes in by, its frame: out of it)
	if bax >= 0:
		nl[bax] = -1.0 if bneg else 1.0
	else:
		nl = -d.normalized()
	var n := Vector3(nl.x * cy + nl.z * sy, nl.y, -nl.x * sy + nl.z * cy)
	_consider(best, K_DESTROYER, (K_DESTROYER << 26) | int(c["id"]), cp + Vector3(0, 8.0, 0), -vr.dot(n), HURT_V)


## The ray o + d t against the box lo..hi: when it goes in (0: inside already), INF if not before tmax. _sax / _sneg: the face.
static func _slab(o: Vector3, d: Vector3, lo: Vector3, hi: Vector3, tmax: float) -> float:
	var t0 := 0.0
	var t1 := tmax
	_sax = -1
	for i in 3:
		if absf(d[i]) < 1e-6:
			if o[i] <= lo[i] or o[i] >= hi[i]:
				return INF
			continue
		var ta := (lo[i] - o[i]) / d[i]
		var tb := (hi[i] - o[i]) / d[i]
		var tn := minf(ta, tb)
		if tn > t0:
			t0 = tn
			_sax = i
			_sneg = d[i] > 0.0
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return INF
	return t0


# --- Walls, buildings, the rest of Props.collide -----------------------------------------------------------------------------

## Props.solids (world boxes: bridge decks, piers, the works' sheds): the feet's line against each, grown by R round and the
## machine's height under it (Props.collide's overlap). In through its top: coming down onto it, a landing: not this.
static func _look_solids() -> void:
	var sol: Array[AABB] = _pr.solids
	if sol.is_empty():
		return
	var b := _a + _v * _hz
	var lo := Vector3(minf(_a.x, b.x) - R, minf(_a.y, b.y), minf(_a.z, b.z) - R)
	var hi := Vector3(maxf(_a.x, b.x) + R, maxf(_a.y, b.y) + _top, maxf(_a.z, b.z) + R)
	if _gd:  # (the ground may climb or fall on the way: _met says)
		lo.y -= GROUND_RISE
		hi.y += GROUND_RISE
	var pb := AABB(lo, hi - lo)
	var up := GROUND_RISE if _gd else 0.0
	for i in sol.size():
		var box: AABB = sol[i]
		if not box.intersects(pb):
			continue
		var t := _slab(_a, _v, box.position - Vector3(R, _top + up, R), box.end + Vector3(R, up, R), minf(_hz, _bt))
		if t == INF or (_sax == 1 and not _sneg) or (_gd and not _met(t, box.position.y, box.end.y)):
			continue
		var n := -_v.normalized()
		if _sax >= 0:
			n = Vector3.ZERO
			n[_sax] = -1.0 if _sneg else 1.0
		_consider(t, K_OBSTACLE, (K_OBSTACLE << 26) | i, _a + _v * t + Vector3(0, _top * 0.5, 0), -_v.dot(n), HURT_V)


## (on the ground) Standing on the ground t s along the course, does it meet a box from y0 up to y1? Not one it steps up onto (a
## bridge's deck off its road), not one over its head.
static func _met(t: float, y0: float, y1: float) -> bool:
	var g := _floor(_a + _v * t, _a.y)
	return y1 > g + STEP_UP and y0 < g + _top


## The buildings by Props._bld_grid's cells along the course: a sturdy one's walls (Props._sturdy_collide: under its roof's
## level), a house a hut or bigger (main_combat._strike: fast enough to hurt). Their turned footprints, R round.
static func _look_buildings() -> void:
	var grid: Dictionary = _pr._bld_grid
	if grid.is_empty():
		return
	var n := _pr.broken.size()
	if _stamp.size() < n:
		_stamp.resize(n + 256)
	var b := _a + _v * _hz
	_walk(1, grid, _a.x, _a.z, b.x, b.z, R + 1.0, CELL)


static func _bld_cell(cell: Array) -> void:
	for id: int in cell:
		if _stamp[id] == _stamp_n:
			continue
		_stamp[id] = _stamp_n
		_building(id)


static func _building(id: int) -> void:
	var pr := _pr
	if pr.broken[id] != 0 or pr.prop_hx[id] <= 0.0:
		return
	var st: bool = pr.sturdy.has(id)
	if not st and pr.prop_mass(id) < HOUSE_MASS:
		return
	var box: AABB = pr.tree_solids[id]
	var top_y := box.end.y - (STURDY_ROOF if st else ROOF_SKIM)
	# (the feet under its roof's level: when)
	var tv0 := 0.0
	var tv1 := minf(_hz, _bt)
	if absf(_v.y) < 1e-4:
		if _a.y >= top_y:
			return
	elif _v.y > 0.0:
		if _a.y >= top_y:
			return
		tv1 = minf(tv1, (top_y - _a.y) / _v.y)
	elif _a.y >= top_y:
		tv0 = (top_y - _a.y) / _v.y
	if tv0 >= tv1:
		return
	# (its footprint's frame, as Props.house_push)
	var c := box.get_center()
	var ang := pr.prop_yaw[id]
	var ca := cos(ang)
	var sa := sin(ang)
	var rx := _a.x - c.x
	var rz := _a.z - c.z
	var o := Vector3(rx * ca - rz * sa, 0.0, rx * sa + rz * ca)
	var d := Vector3(_v.x * ca - _v.z * sa, 0.0, _v.x * sa + _v.z * ca)
	var hx := pr.prop_hx[id] + R
	var hzz := pr.prop_hz[id] + R
	var te := _slab(o, d, Vector3(-hx, -1.0, -hzz), Vector3(hx, 1.0, hzz), tv1)
	if te == INF or te < tv0:
		return  # (over its roof when it's over the footprint: a skim or a landing)
	var nl := -d.normalized()
	if _sax >= 0:
		nl = Vector3.ZERO
		nl[_sax] = -1.0 if _sneg else 1.0
	var n := Vector3(nl.x * ca + nl.z * sa, 0.0, -nl.x * sa + nl.z * ca)
	var vn := -_v.dot(n)
	var where := _a + _v * te + Vector3(0, _top * 0.5, 0)
	if st:
		_consider(te, K_BUILDING, (K_BUILDING << 26) | id, where, vn, HURT_V)
	elif te >= MIN_LEAD or (on and key == (K_BUILDING << 26) | id):  # (one at its shoulder, too near to warn of, never hides the wall past it)
		_consider(te, K_BUILDING, (K_BUILDING << 26) | id, where, maxf(vn, STRIKE_SIDE * Vector2(_v.x, _v.z).length()), STRIKE_V)


## The zone's hard landmarks (Landmarks.collide's turned boxes: works, pylons, walls; not the wires) by their grid's cells along
## the course: each box grown by R round and the machine's height under it, the feet's line against it in its own frame. In
## through its top: a landing, not this.
static func _look_landmarks() -> void:
	var lm = _pr.landmarks
	if lm == null or lm._grid.is_empty():
		return
	_lmo = lm
	var n: int = lm._ob_c.size()
	if _lstamp.size() < n:
		_lstamp.resize(n + 64)
	var b := _a + _v * _hz
	_walk(2, lm._grid, _a.x, _a.z, b.x, b.z, R + 1.0, Landmarks.CELL)
	_lmo = null


static func _lm_cell(ids: PackedInt32Array) -> void:
	var lm: Landmarks = _lmo
	for id in ids:
		if id < 0 or _lstamp[id] == _stamp_n:
			continue
		_lstamp[id] = _stamp_n
		var c := lm._ob_c[id]
		var hh := lm._ob_h[id]
		var cs := lm._ob_cs[id]
		var sn := lm._ob_sn[id]
		var dx := _a.x - c.x
		var dz := _a.z - c.z
		var o := Vector3(dx * cs - dz * sn, _a.y - c.y, dx * sn + dz * cs)
		var d := Vector3(_v.x * cs - _v.z * sn, _v.y, _v.x * sn + _v.z * cs)
		var up := GROUND_RISE if _gd else 0.0
		var t := _slab(o, d, Vector3(-hh.x - R, -hh.y - _top - up, -hh.z - R), Vector3(hh.x + R, hh.y + up, hh.z + R), minf(_hz, _bt))
		if t == INF or (_sax == 1 and not _sneg) or (_gd and not _met(t, c.y - hh.y, c.y + hh.y)):
			continue
		var nl := -d.normalized()
		if _sax >= 0:
			nl = Vector3.ZERO
			nl[_sax] = -1.0 if _sneg else 1.0
		var n := Vector3(nl.x * cs + nl.z * sn, nl.y, -nl.x * sn + nl.z * cs)
		_consider(t, K_OBSTACLE, (K_OBSTACLE << 26) | (id & 0x3FFFFFF), _a + _v * t + Vector3(0, _top * 0.5, 0), -_v.dot(n), HURT_V)


## The rest of Props.collide (not the landmarks: _look_landmarks), by sampling (their own shapes, each its own lookup): COARSE m apart, each R + COARSE / 2 round,
## then FINE m apart round one that meets something. Nothing on this map: nothing asked.
static func _look_sampled() -> void:
	var pr := _pr
	if not DriftCavern.on and pr.hive_rocks == null and pr.hive_spire == null and SimCity.current == null \
			and SeawallSite.current == null and pr.tunnels == null:
		return
	var spd := _v.length()
	var ln := spd * _hz
	var half := COARSE * 0.5
	var slack := absf(_v.y) / spd * half  # (its height changes over the half step)
	var s := 0.0
	var y := _a.y
	while s <= ln + 0.01:
		var t := s / spd
		if t >= _bt:
			return
		var q := _a + _v * t
		var y0 := y
		if _gd:
			y = _floor(q, y)
			q.y = y
		if _hard(q - Vector3(0, slack, 0), R + half, _top + slack * 2.0) != Vector3.ZERO:
			if _fine_hard(maxf(s - half, 0.0), minf(s + half, ln), spd, y0):
				return
		s += COARSE


static func _fine_hard(s0: float, s1: float, spd: float, y0: float) -> bool:
	var s := s0
	var y := y0
	while s <= s1 + 0.01:
		var t := s / spd
		if t >= _bt:
			return true
		var q := _a + _v * t
		if _gd:
			y = _floor(q, y)
			q.y = y
		var push := _hard(q, R, _top)
		if push != Vector3.ZERO:
			var n := push.normalized()
			if n.y > 0.7:
				return true  # (onto its top: a landing; Props.collide's "landed on top of something")
			_consider(t, _hk, _qkey(_hk, q), q + Vector3(0, _top * 0.5, 0), -_v.dot(n), HURT_V)
			return true
		s += FINE
	return false


## (on the ground) The floor under q for a machine coming along at height y: a ramp or the walkway once it's up at its level.
static func _floor(q: Vector3, y: float) -> float:
	return Terrain.ground(Vector3(q.x, y, q.z))


## Props.collide less its solids, sturdy buildings, landmarks and Fort-class (looked at on their own): _hk, whose push it was.
static func _hard(q: Vector3, r: float, h: float) -> Vector3:
	var pr := _pr
	if DriftCavern.on:
		var dp := DriftCavern.collide(q, r, h)
		if dp != Vector3.ZERO:
			_hk = K_OBSTACLE
			return dp
	if pr.hive_rocks != null:
		var hp: Vector3 = pr.hive_rocks.collide(q, r, h)
		if hp != Vector3.ZERO:
			_hk = K_OBSTACLE
			return hp
	if pr.hive_spire != null:
		var sp: Vector3 = pr.hive_spire.collide(q, r, h)
		if sp != Vector3.ZERO:
			_hk = K_OBSTACLE
			return sp
	if SimCity.current != null:
		var cp := SimCity.current.collide(q, r)
		if cp != Vector3.ZERO:
			_hk = K_BUILDING
			return cp
	if SeawallSite.current != null:
		var wp := SeawallSite.current.collide(q, r)
		if wp != Vector3.ZERO:
			_hk = K_SEAWALL
			return wp
	if pr.tunnels != null:
		var tp: Vector3 = pr.tunnels.collide(q, r, h)
		if tp != Vector3.ZERO:
			_hk = K_OBSTACLE
			return tp
	return Vector3.ZERO


## A sampled threat's name: its kind and the 60 m square it's met in.
static func _qkey(k: int, q: Vector3) -> int:
	return (k << 26) | ((floori(q.x / 60.0) & 0x1FFF) << 13) | (floori(q.z / 60.0) & 0x1FFF)


## Each Fort-class the course comes within FORT_R of: in its own frame (FortClass's trace caches, the numbers collide() uses), the
## stretches of the course that pass over a leg's or its body's flat outline (_fort_win), and only there FortClass.collide
## sampled FORT_STEP m apart (each R + half the step round, so nothing between them is missed): the first that meets it.
static func _look_forts() -> void:
	var hv2 := _v.x * _v.x + _v.z * _v.z
	if hv2 < 1.0:
		return
	var spd := _v.length()
	for i in FortClass.all.size():
		var f: FortClass = FortClass.all[i]
		if not is_instance_valid(f) or f.submerged or f.vat.is_empty() or f._foot_tr.is_empty():
			continue
		var fx := f.pos.x - _a.x
		var fz := f.pos.z - _a.z
		var tc := clampf((fx * _v.x + fz * _v.z) / hv2, 0.0, _hz)
		var ex := _a.x + _v.x * tc - f.pos.x
		var ez := _a.z + _v.z * tc - f.pos.z
		var rr := FORT_R + R
		var dd := ex * ex + ez * ez
		if dd > rr * rr:
			continue
		var half_t := sqrt(rr * rr - dd) / sqrt(hv2)
		var t0 := maxf(tc - half_t, 0.0)
		var t1 := minf(minf(tc + half_t, _hz), _bt)
		if t0 >= t1:
			continue
		_fort_win(f, t0, t1)
		var half := FORT_STEP * 0.5
		var slack := absf(_v.y) / spd * half
		var done := -1.0
		for w in _wn:
			var t := maxf(_win[w * 2], done)
			var te := minf(_win[w * 2 + 1], _bt)
			while t <= te:
				var q := _a + _v * t
				var push := f.collide(q - Vector3(0, slack, 0), R + half, _top + slack * 2.0)
				if push != Vector3.ZERO:
					var n := push.normalized()
					if n.y <= 0.7:  # (onto its top: a landing; on a fallen one's back)
						_consider(t, K_FORT, (K_FORT << 26) | i, q + Vector3(0, _top * 0.5, 0), -_v.dot(n), HURT_V)
					te = -1.0
					break
				t += FORT_STEP / spd
			done = maxf(done, t)
			if te < 0.0:
				break


## (_look_forts) The times t0..t1 the course is over one of its legs' or its body's outlines (flat boxes in its frame, grown by
## R + FORT_STEP / 2 and a metre), in order: _win[2k], _win[2k + 1], k < _wn.
static func _fort_win(f: FortClass, t0: float, t1: float) -> void:
	f._tr_prep_xf()
	f._tr_prep_pose()
	var xi: Transform3D = f._tr_xi
	var la := xi * (_a + _v * t0)
	var d := (xi.basis * _v) * (t1 - t0)  # (its way over t0..t1, its frame: the slab's 0..1)
	var g := R + FORT_STEP * 0.5 + 1.0
	_wn = 0
	var low := f._low()
	# its body: standing, HIDE and ABDO_CAPS; down or dead, LOW_HIDE
	if low:
		_fort_box(la, d, t0, t1, -32.0 - g, 26.0 + g, -42.0 - g, 15.0 + g)
	else:
		_fort_box(la, d, t0, t1, -17.0 - g, 17.0 + g, -42.0 - g, 22.0 + g)
	var lr: float = FortClass.COL_LEG_R[1] + g
	for li in 8:
		var kn := f._tr_kf[li * 2]
		var ft := f._tr_kf[li * 2 + 1]
		var tp := f._leg_top(li, kn)
		_fort_box(la, d, t0, t1, minf(minf(kn.x, ft.x), tp.x) - lr, maxf(maxf(kn.x, ft.x), tp.x) + lr,
			minf(minf(kn.z, ft.z), tp.z) - lr, maxf(maxf(kn.z, ft.z), tp.z) + lr)
	# (in order of the time in: a few, an insertion sort)
	for k in range(1, _wn):
		var j := k
		while j > 0 and _win[j * 2 - 2] > _win[j * 2]:
			var sa := _win[j * 2 - 2]
			var sb := _win[j * 2 - 1]
			_win[j * 2 - 2] = _win[j * 2]
			_win[j * 2 - 1] = _win[j * 2 + 1]
			_win[j * 2] = sa
			_win[j * 2 + 1] = sb
			j -= 1


static func _fort_box(la: Vector3, d: Vector3, t0: float, t1: float, x0: float, x1: float, z0: float, z1: float) -> void:
	var u0 := 0.0
	var u1 := 1.0
	if absf(d.x) < 1e-5:
		if la.x < x0 or la.x > x1:
			return
	else:
		var a := (x0 - la.x) / d.x
		var b := (x1 - la.x) / d.x
		u0 = maxf(u0, minf(a, b))
		u1 = minf(u1, maxf(a, b))
	if absf(d.z) < 1e-5:
		if la.z < z0 or la.z > z1:
			return
	else:
		var a := (z0 - la.z) / d.z
		var b := (z1 - la.z) / d.z
		u0 = maxf(u0, minf(a, b))
		u1 = minf(u1, maxf(a, b))
	if u0 > u1 or _wn >= 9:
		return
	_win[_wn * 2] = lerpf(t0, t1, u0)
	_win[_wn * 2 + 1] = lerpf(t0, t1, u1)
	_wn += 1


# --- The ground (NOE) --------------------------------------------------------------------------------------------------------

## The feet's line against the ground's (Terrain.ground_look: the sea's surface counts, THE SEAWALL's walkway doesn't, as the
## assist's own look): with the terrain assist on, the line it'd fly climbing its hardest (_climb), so only ground it can't
## get over warns; off, the line as it goes.
static func _look_ground(p: PilotMech) -> void:
	var spd := _v.length()
	var n := clampi(ceili(spd * _hz / GROUND_STEP), 5, GROUND_N)
	var assist := p.assist
	var pt := 0.0
	_plain = Terrain.interior == null and Terrain.deck == null and not DriftCavern.on and SeawallSite.current == null
	var pgap := _a.y - _gnd(_a)
	for i in range(1, n + 1):
		var t := _hz * float(i) / float(n)
		if t >= _bt:
			return
		var q := _a + _v * t
		var g := _gnd(q)
		var gap := (_a.y + _climb(_v.y, t) if assist else q.y) - g
		if gap < 0.0:
			var tc := t if pgap <= 0.0 else lerpf(pt, t, pgap / (pgap - gap))
			var qc := _a + _v * tc
			var nn: Vector3 = Terrain.normal(qc.x, qc.z)
			var vv := Vector3(_v.x, minf(_v.y + ASSIST_A * tc, maxf(_v.y, ASSIST_V)) if assist else _v.y, _v.z)
			_consider(tc, K_TERRAIN, K_TERRAIN << 26, Vector3(qc.x, _gnd(qc) + 3.0, qc.z), -vv.dot(nn), HURT_V)
			return
		pt = t
		pgap = gap


## The ground under q as the assist sees it (Terrain.ground_look); on a plain map (no deck, launch tubes, cavern or interior) that's
## Terrain.surface, the same number at a fifth of the cost.
static func _gnd(q: Vector3) -> float:
	return Terrain.surface(q.x, q.z) if _plain else Terrain.ground_look(q, true, false)


## m the NOE assist can lift the machine in t s at its hardest, starting at vy m/s up.
static func _climb(vy: float, t: float) -> float:
	if vy >= ASSIST_V:
		return vy * t
	var t1 := (ASSIST_V - vy) / ASSIST_A
	if t <= t1:
		return vy * t + 0.5 * ASSIST_A * t * t
	return vy * t1 + 0.5 * ASSIST_A * t1 * t1 + ASSIST_V * (t - t1)


# --- The HUD ------------------------------------------------------------------------------------------------------------------

## The warning on the HUD's over layer (after Hud._fp_marker, which has drawn the marker red and left where in hud.fp_at).
static func draw(hud: Hud, f: Font, w: float, h: float, blink: bool) -> void:
	if not on:
		return
	var ci: CanvasItem = hud._ci
	var pul := 0.5 + 0.5 * sin(hud.t * 16.0)
	var col := Color(Hud.RED, 1.0 if blink else 0.7)  # (red only: it's often on a target's amber marks)
	var line2 := "%s   %.1f s" % [Lang.t(String(WHAT[kind])), tti]
	var fp := hud.fp_at
	var marker := fp.x > -1.0e5 and not hud.fp_caged
	if marker:
		_brackets(ci, fp, 16.0 + 5.0 * pul)
		_text(ci, f, fp + Vector2(0, -40), Lang.t("COLLISION"), 17, col)  # (over the target's range label)
		_text(ci, f, fp + Vector2(0, 62), line2, 14, col)  # (under its ring)
	var q: Vector3 = hud._proj(at)
	if q.z > 0.0 and hud._on_screen(q, w, h, 60.0):
		var c := Vector2(q.x, q.y)
		if marker and c.distance_to(fp) < 70.0:
			return  # (on the marker: its brackets say it)
		_mark(ci, c, pul)
		if not marker:
			_text(ci, f, c + Vector2(0, -28), Lang.t("COLLISION"), 17, col)
			_text(ci, f, c + Vector2(0, 36), line2, 14, col)
		return
	# Off the screen (looking away, or behind): an arrow at the edge on the side to turn to, as the DESTROYER CHARGE's.
	var mid := Vector2(w * 0.5, h * 0.5)
	var d := (Vector2(q.x, q.y) - mid) if q.z > 0.0 else Vector2(q.x, q.y)
	if q.z <= 0.0:
		d = Vector2(1.0 if d.x >= 0.0 else -1.0, clampf(d.y / (absf(d.x) + absf(d.y) + 0.001), -0.15, 0.15))
	if d.length_squared() < 0.0001:
		d = Vector2(1, 0)
	d = d.normalized()
	var hw := maxf(w * 0.5 - 390.0, w * 0.2)  # (in from the edge: clear of the side columns, inside the DESTROYER CHARGE's arrow)
	var hh := (h * 0.5 - 210.0) if d.y > 0.0 else (h * 0.5 - 160.0)
	var pt := mid + d * minf(hw / maxf(absf(d.x), 0.001), hh / maxf(absf(d.y), 0.001))
	var nrm := Vector2(-d.y, d.x)
	var sz := 1.0 + 0.2 * pul
	hud._tri[0] = pt + d * 34.0 * sz
	hud._tri[1] = pt - d * 12.0 + nrm * 20.0 * sz
	hud._tri[2] = pt - d * 12.0 - nrm * 20.0 * sz
	ci.draw_colored_polygon(hud._tri, Color(0, 0, 0, 0.45))
	hud._tri[0] = pt + d * 30.0 * sz
	hud._tri[1] = pt - d * 10.0 + nrm * 17.0 * sz
	hud._tri[2] = pt - d * 10.0 - nrm * 17.0 * sz
	ci.draw_colored_polygon(hud._tri, Color(Hud.RED, 0.95))
	var tp := pt - d * 44.0
	_text(ci, f, tp + Vector2(0, -6), Lang.t("COLLISION"), 17, col)
	_text(ci, f, tp + Vector2(0, 14), line2, 14, col)


## Four red corners round the marker, a dark edge under them.
static func _brackets(ci: CanvasItem, c: Vector2, s: float) -> void:
	var k := s * 0.45
	for pass_i in 2:
		var o := pass_i == 0
		var col := Color(0, 0, 0, 0.5) if o else Color(Hud.RED, 0.95)
		var wd := 4.5 if o else 2.5
		for corner in 4:
			var sx := -1.0 if (corner & 1) == 0 else 1.0
			var sy := -1.0 if corner < 2 else 1.0
			var cn := c + Vector2(sx, sy) * s
			ci.draw_line(cn, cn - Vector2(sx * k, 0), col, wd)
			ci.draw_line(cn, cn - Vector2(0, sy * k), col, wd)


## The threat itself in view: a red diamond on it.
static func _mark(ci: CanvasItem, c: Vector2, pul: float) -> void:
	var s := 11.0 + 3.0 * pul
	_dia[0] = c + Vector2(0, -s)
	_dia[1] = c + Vector2(s, 0)
	_dia[2] = c + Vector2(0, s)
	_dia[3] = c + Vector2(-s, 0)
	_dia[4] = _dia[0]
	for pass_i in 2:
		var o := pass_i == 0
		ci.draw_polyline(_dia, Color(0, 0, 0, 0.5) if o else Color(Hud.RED, 0.95), 4.5 if o else 2.5)


static func _text(ci: CanvasItem, f: Font, c: Vector2, s: String, size: int, col: Color) -> void:
	ci.draw_string(f, c + Vector2(-160.0 + 1.0, 1.0), s, HORIZONTAL_ALIGNMENT_CENTER, 320, size, Color(0, 0, 0, 0.7))
	ci.draw_string(f, c + Vector2(-160.0, 0.0), s, HORIZONTAL_ALIGNMENT_CENTER, 320, size, col)


# --- Tests ---------------------------------------------------------------------------------------------------------------------

## --cwlog: each part's cost (its frame's), every 5 s.
static func _cost(part: int, us: int) -> void:
	_cost_n[part] += 1
	_cost_us[part] += us
	_cost_max[part] = maxi(_cost_max[part], us)
	_cost_frames += 1
	if _cost_t < 5.0 or (part != PARTS - 1 and not _gd):
		return
	var s := ""
	for i in PARTS:
		s += "%s %.0f us (max %d)%s" % [["BETA", "walls/buildings", "Fort-class", "ground"][i], float(_cost_us[i]) / maxi(_cost_n[i], 1), _cost_max[i],
			", " if i < PARTS - 1 else ""]
	LogBatch.out("CWCOST %d looks a part in %.1f s (%.0f frames a second, %d with a look), a part's frame: %s" % [_cost_n[0], _cost_t,
		Engine.get_frames_per_second(), _cost_frames, s])
	_cost_frames = 0
	_cost_n.fill(0)
	_cost_us.fill(0)
	_cost_max.fill(0)
	_cost_t = 0.0


## --cw-assist=off: NOE's terrain assist off. --cw-aim=grappler|fortleg|hill: the machine turned straight at that (its heading
## and its way), every look till the warning's on; then left to fly on as it goes.
static func _test_hooks(p: PilotMech) -> void:
	if _assist_off and p.noe and p.assist:
		p.assist = false
		LogBatch.out("CW TEST: NOE terrain assist off")
	if _aim == "":
		return
	if on:
		LogBatch.out("CW TEST: aimed at the %s, left to fly on" % _aim)
		_aim = ""
		return
	var tgt := _aim_at(p) if _aim != "hill" or _aim_pt == Vector3.INF else _aim_pt
	if _aim == "hill" and _aim_pt == Vector3.INF and tgt != Vector3.INF:
		_aim_pt = tgt
		LogBatch.out("CW TEST: the hillside at %s, %.0f m up on here" % [tgt.round(), Terrain.height(tgt.x, tgt.z) - Terrain.height(p.pos.x, p.pos.z)])
	if tgt == Vector3.INF:
		return
	var d := Vector3(tgt.x - p.pos.x, 0.0, tgt.z - p.pos.z)
	if d.length() < 40.0:
		return
	d = d.normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.yaw_target = p.yaw
	var hs := Vector2(p.vel.x, p.vel.z).length()
	p.vel.x = d.x * hs
	p.vel.z = d.z * hs


static func _aim_at(p: PilotMech) -> Vector3:
	match _aim:
		"grappler":
			var sw = Game.swarm
			if sw == null:
				return Vector3.INF
			var best := Vector3.INF
			var bd := INF
			for c: Dictionary in sw._active:
				if sw._ki[int(c["id"])] != Swarm.K_GRAPPLER or not Swarm.balive(c):
					continue
				var cp: Vector3 = Swarm.bpos(c)
				var dd := Vector2(cp.x - p.pos.x, cp.z - p.pos.z).length()
				if dd < bd:
					bd = dd
					best = cp
			return best
		"fortleg":
			if FortClass.all.is_empty() or not is_instance_valid(FortClass.all[0]):
				return Vector3.INF
			return FortClass.all[0].latch_point(0, 0.3)  # (leg 0's shin, a third of the way up from the foot)
		"hill":
			# of 36 ways round, the one with the most rise 350-1500 m out over ground that stays low for the first 250 m
			var best := Vector3.INF
			var bh := 8.0
			var g0: float = Terrain.height(p.pos.x, p.pos.z)
			for k in 36:
				var a := TAU * k / 36.0
				var dir := Vector3(-sin(a), 0.0, -cos(a))
				var near := -INF
				for i in range(1, 6):
					var q := p.pos + dir * (50.0 * i)
					near = maxf(near, Terrain.height(q.x, q.z) - g0)
				if near > 4.0:
					continue
				for i in range(7, 31):
					var q := p.pos + dir * (50.0 * i)
					var rise: float = Terrain.height(q.x, q.z) - g0
					if rise > bh:
						bh = rise
						best = q
			return best
	return Vector3.INF
