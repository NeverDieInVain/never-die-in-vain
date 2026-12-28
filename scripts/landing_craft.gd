class_name LandingCraft
extends Node3D
## THE LANDING CRAFT (2026-11-03, OPERATION: BEACHHEAD; the Developer: "do the rest of the jobs like a landing craft
## vehicle"): the landing force's vehicles come in on LCUs from the fleet, ground on the strand, drop the bow ramp and
## drive off up their routes. The Blender model: tools/blender/landing_craft.py -> assets/naval/landing_craft/landing_craft.glb
## (a 46 m JMSDF-style LCU, the hull number 2103; nodes Craft, Craft_LOD, Ramp hinged at its bottom edge).
##
## DATA (a mission's "landing_craft" block):
##   "landing_craft": {"from": [x, z] (the fleet: where they set out), "speed": m/s (default 9),
##     "waves": {"<wave>": {"beach": [[x, z], ...] one per craft (its beaching point at the waterline),
##                          "eta": s from the cue to grounding, "hit": [craft indices hit on the way in]}}}
## THE CUE: [t, "craft_run", "<wave>"] (scripts/story_sortie.gd; every machine: a CLIENT_CUE). The wave's craft sail
## from "from" to their beach points (a smooth curve, the last 500 m straight in, bow first, the wake (Sea.hull) and
## bow spray), ground exactly `eta` s after the cue, drop the ramp (RAMP_S), and then the mission's
## "allies_later"[<wave>] groups come ashore: group i on craft i, each spec's route starting on the craft's ramp (the
## spec's own first point, the old waterline spawn, dropped) and driving on up the rest of its route to its "at".
## Groups past the craft count come in as ally_spawn would (their own route), at the same moment.
## A HIT craft (its index in "hit"): struck ~HIT_R m out, she slews to a stop, settles and burns in the shallows; her
## group is NEVER spawned (on any machine: ids stay matched). After unloading the others raise the ramp, back off,
## turn and sail away (cosmetic).
##
## DETERMINISM: the vehicles spawn at (the cue's mission time + eta + RAMP_S) in craft order, the wave's craft in one
## go, waves in due order (one queue): never from per-machine frame timing, so Game.allies.spawn_group runs in the
## same order everywhere and the units' ids match. The beaching point is snapped along the approach to where the
## water is GROUND_DEPTH deep (Terrain.height: the same on every machine).
## THE DECK: while a craft is beached her well deck and ramp are ground for the allied vehicles (Allies._ground asks
## deck_top while deck_n > 0): they sit in the well, roll down the ramp and wade ashore.
## Cosmetic otherwise: no Allies unit, BETA ignore them. Perf: a craft is 2 draws near (hull + ramp; 1,472 + 150 tris),
## 1 far (54 tris, past LOD_FAR); nothing runs per frame with no craft under way (set_process off), a burning wreck
## only puffs smoke every SMOKE_EVERY s.

const GLB := "res://assets/naval/landing_craft/landing_craft.glb"
# The model's numbers (tools/blender/landing_craft.py: keep in step)
const BOW_Z := -23.0
const HALF_LEN := 23.0
const HALF_BEAM := 5.7
const WELL_HW := 3.9
const WELL_Y := 0.45
const WELL_AFT := 9.0
const HINGE := Vector3(0.0, 0.45, -22.8)
const RAMP_L := 3.4
# The run
const SPEED := 9.0  # m/s (default)
const GROUND_DEPTH := 0.8  # m of water at the bow where she grounds (her forefoot draws 0.3)
const STRAIGHT := 500.0  # m of straight final approach, bow on to the beach
const EASE_S := 10.0  # s of slowing onto the beach
const RAMP_S := 3.0  # s the ramp takes to drop (or rise)
const RAMP_DOWN_MAX := 38.0  # degrees below level at most (the tip on the bottom ahead)
const STAY_MIN := 20.0  # s beached at least after the ramp is down
const STAY_MAX := 150.0  # s at most (then she goes, whoever's left aboard)
const BACK_S := 30.0  # s backing off stern first
const BACK_D := 160.0  # m backed off
const TURN_S := 30.0  # s for the turn about
const TURN_R := 70.0
const AWAY_D := 3000.0  # m out she's gone (freed)
const HIT_R := 320.0  # m from the beach a hit craft is struck
const SMOKE_EVERY := 0.5
const LOD_FAR := 1500.0

static var current: LandingCraft = null
static var deck_n := 0  # craft whose deck is ground right now (Allies._ground asks deck_top only while > 0)
static var _decks: Array = []  # Craft
static var _mesh := {}  # node name -> Mesh
static var _from := ""  # the file they came from (Game.army_model: ARMY & CIVILIAN MODELS)

var m  # the mission (main: mission_t, world_root)
var mission: Dictionary
var craft: Array = []  # Craft
var _queue: Array = []  # [t due, seq, wave, craft index or -1, spec]: the vehicles to spawn
var _seq := 0
var _runs := {}
var fx = null
var _log := true


class Craft:
	extends RefCounted
	var node: Node3D
	var ramp: Node3D
	var wave := ""
	var i := 0
	var pts := PackedVector3Array()  # the run's path (world, y 0), the last point the grounded origin
	var acc := PackedFloat32Array()  # arc length to each point
	var length := 0.0
	var fwd := Vector3.FORWARD  # her heading on the beach (bow, landward)
	var origin := Vector3.ZERO  # grounded: her origin (waterline amidships)
	var t0 := 0.0  # mission time of the cue
	var eta := 60.0
	var speed := SPEED
	var hit := false
	var hit_s := -1.0  # (hit) arc length she was struck at
	var state := "run"  # run / ramp / beached / up / leave / burn / gone
	var t_state := 0.0
	var ramp_k := 0.0  # 0 up .. 1 down
	var ramp_down := 25.0  # degrees below level when down
	var group := -1  # her Allies group, once ashore
	var cargo: Array = []  # (convoy cargo: the Resupply trucks she carried, Allies units)
	var check_t := 0.0
	var smoke_t := 0.0
	var spray_t := 0.0
	var yaw := 0.0
	var pos := Vector3.ZERO


## The story cue [t, "craft_run", wave] (every machine). Once per wave.
static func run(p_m, p_mission: Dictionary, wave: String) -> void:
	var blk: Dictionary = p_mission.get("landing_craft", {})
	var w: Dictionary = (blk.get("waves", {}) as Dictionary).get(wave, {})
	if w.is_empty():
		push_warning("LandingCraft: no wave '%s' in the mission's landing_craft block" % wave)
		LogBatch.out("CRAFT no wave '%s': its allies come in as ally_spawn would" % wave)
		_spawn_plain(p_mission, wave)
		return
	var lc := current
	if lc == null or not is_instance_valid(lc):
		lc = LandingCraft.new()
		lc.name = "LandingCraft"
		lc.m = p_m
		lc.mission = p_mission
		p_m.world_root.add_child(lc)
		current = lc
	lc._run(blk, w, wave)


## No craft data for a wave: the groups straight in (the old ally_spawn).
static func _spawn_plain(p_mission: Dictionary, wave: String) -> void:
	if Game.allies == null:
		return
	for spec in (p_mission.get("allies_later", {}) as Dictionary).get(wave, []):
		if spec is Dictionary and not (spec as Dictionary).has("_convoy"):
			Game.allies.spawn_group(spec)


## A vehicle's ground on a beached craft's well deck or ramp at (x, z), world; -INF off every deck (Allies._ground).
static func deck_top(x: float, z: float) -> float:
	var best := -INF
	for c: Craft in _decks:
		var dx := x - c.origin.x
		var dz := z - c.origin.z
		if dx * dx + dz * dz > 900.0:  # (30 m: the well and the ramp)
			continue
		# her frame: forward (bow) = fwd = -local z
		var lz := -(dx * c.fwd.x + dz * c.fwd.z)
		var lx := dx * -c.fwd.z + dz * c.fwd.x
		if absf(lx) > WELL_HW:
			continue
		var y0 := c.origin.y + WELL_Y
		if lz >= HINGE.z and lz <= WELL_AFT:
			best = maxf(best, y0)
		else:
			var a := deg_to_rad(c.ramp_down) * c.ramp_k
			var run := RAMP_L * cos(a)
			if lz < HINGE.z and lz >= HINGE.z - run and c.ramp_k > 0.95:
				best = maxf(best, y0 - (HINGE.z - lz) * tan(a))
	return best


## Is a craft still to bring the resupply convoy's trucks ashore (a "_convoy" group in the queue)?
static func brings_convoy() -> bool:
	if current == null or not is_instance_valid(current):
		return false
	return current._queue.any(func(q): return (q[4] as Dictionary).has("_convoy"))


func _exit_tree() -> void:
	if current == self:
		current = null
	_decks.clear()
	deck_n = 0


func _run(blk: Dictionary, w: Dictionary, wave: String) -> void:
	if _runs.has(wave):
		return
	_runs[wave] = true
	var from := _xz(blk.get("from", [0.0, 12600.0]))
	var speed := float(blk.get("speed", SPEED))
	var eta := float(w.get("eta", 60.0))
	var hits: Array = w.get("hit", [])
	var beaches: Array = w.get("beach", [])
	var specs: Array = (mission.get("allies_later", {}) as Dictionary).get(wave, [])
	var t0: float = m.mission_t
	var due := t0 + eta + RAMP_S
	for i in beaches.size():
		var c := Craft.new()
		c.wave = wave
		c.i = i
		c.t0 = t0
		c.eta = eta
		c.speed = speed
		c.hit = hits.has(i) or hits.has(float(i))
		_plan(c, from, _xz(beaches[i]), i, beaches.size())
		_make_node(c)
		craft.append(c)
		if i < specs.size() and specs[i] is Dictionary and not c.hit:
			_queue.append([due, _seq, wave, i, specs[i]])
			_seq += 1
		if _log:
			LogBatch.out("CRAFT %.1f %s #%d: from (%.0f, %.0f) to the beach at (%.0f, %.0f) heading (%.2f, %.2f), %.0f m run, %s, grounds at %.1f%s" % [
				t0, wave, i, from.x, from.z, c.origin.x, c.origin.z, c.fwd.x, c.fwd.z, c.length, "%.0f s at %.0f m/s" % [c.length / speed, speed],
				t0 + eta, " (HIT on the way in: her group never lands)" if c.hit else ""])
	for k in range(beaches.size(), specs.size()):  # (more groups than craft: straight in at the same moment)
		if specs[k] is Dictionary:
			_queue.append([due, _seq, wave, -1, specs[k]])
			_seq += 1
	_queue.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	set_process(true)


static func _xz(p) -> Vector3:
	if p is Array and (p as Array).size() >= 2:
		return Vector3(float(p[0]), 0.0, float(p[1]))
	if p is Dictionary:
		return Vector3(float(p.get("x", 0.0)), 0.0, float(p.get("z", 0.0)))
	return Vector3.ZERO


## Her run: the heading on the beach (up the slope), the grounding point (the bow GROUND_DEPTH deep), the path from
## the fleet (a curve onto the final straight).
func _plan(c: Craft, from: Vector3, beach: Vector3, i: int, n: int) -> void:
	var sea := Terrain.sea_level if Terrain.has_sea() else 0.0
	var e := 40.0
	var g := Vector3(Terrain.height(beach.x + e, beach.z) - Terrain.height(beach.x - e, beach.z), 0.0,
		Terrain.height(beach.x, beach.z + e) - Terrain.height(beach.x, beach.z - e))
	var app := Vector3(beach.x - from.x, 0.0, beach.z - from.z).normalized()
	var fwd := g.normalized() if g.length() > 0.05 else app
	if fwd.dot(app) < 0.5:  # (never more than 60 degrees off the run in: a lumpy beach)
		fwd = app.slerp(fwd, 0.4).normalized() if fwd.dot(app) > -0.5 else app
	c.fwd = fwd
	# the bow's grounding point: along the heading through the beach point, where the water is GROUND_DEPTH deep
	var want := sea - GROUND_DEPTH
	var bow := beach
	# (marched in from the land, not bisected: the shallows have bars, the first water deep enough going out wins)
	for k in 181:
		var d := 300.0 - k * 5.0
		if Terrain.height(beach.x + fwd.x * d, beach.z + fwd.z * d) <= want:
			bow = beach + fwd * d
			break
	c.origin = Vector3(bow.x, sea, bow.z) - fwd * HALF_LEN
	c.yaw = atan2(-fwd.x, -fwd.z)
	# the down ramp's angle: its tip on the bottom ahead
	var hinge_w := c.origin + fwd * -HINGE.z
	var tip := hinge_w + fwd * RAMP_L
	var drop := (sea + WELL_Y) - maxf(Terrain.height(tip.x, tip.z), sea - 3.0)
	c.ramp_down = clampf(rad_to_deg(asin(clampf(drop / RAMP_L, -1.0, 1.0))), 4.0, RAMP_DOWN_MAX)
	# the path: from the fleet (spread a little per craft) on a curve to the final straight's start, then straight in
	var side := Vector3(-app.z, 0.0, app.x)
	var s0 := from + side * (float(i) - (n - 1) * 0.5) * 90.0
	s0.y = 0.0
	var a := c.origin - fwd * STRAIGHT
	var span := s0.distance_to(a)
	var p1 := s0 + (a - s0) * 0.33
	var p2 := a - fwd * span * 0.35
	var pts := PackedVector3Array()
	for k in 41:
		var t := float(k) / 40.0
		var u := 1.0 - t
		pts.append(s0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + a * t * t * t)
	for k in range(1, 11):
		pts.append(a.lerp(Vector3(c.origin.x, 0.0, c.origin.z), float(k) / 10.0))
	c.pts = pts
	c.acc.resize(pts.size())
	c.acc[0] = 0.0
	for k in range(1, pts.size()):
		c.acc[k] = c.acc[k - 1] + pts[k - 1].distance_to(pts[k])
	c.length = c.acc[pts.size() - 1]
	if c.hit:  # (HIT_R out; a short run (she starts nearer than that): 60 % of the way along what's seen of it)
		c.hit_s = maxf(c.length - HIT_R, c.length - _remaining(c, c.eta) * 0.6)


func _make_node(c: Craft) -> void:
	if (_mesh.is_empty() or _from != Game.army_model(GLB)) and ResourceLoader.exists(GLB):
		_mesh = {}
		_from = Game.army_model(GLB)
		var root: Node = (load(_from) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_mesh[String(mi.name)] = mi.mesh
		root.free()
	var n := Node3D.new()
	n.name = "Craft_%s_%d" % [c.wave, c.i]
	add_child(n)
	var mat := PropDetail.vc("hull", 12.0, false, 900.0)
	for key in ["Craft", "Craft_LOD"]:
		if not _mesh.has(key):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh[key]
		mi.material_override = mat
		if key == "Craft":
			mi.visibility_range_end = LOD_FAR
			mi.visibility_range_end_margin = 60.0
		else:
			mi.visibility_range_begin = LOD_FAR
			mi.visibility_range_begin_margin = 60.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	var r := Node3D.new()
	r.position = HINGE
	n.add_child(r)
	if _mesh.has("Ramp"):
		var rm := MeshInstance3D.new()
		rm.mesh = _mesh["Ramp"]
		rm.material_override = mat
		rm.visibility_range_end = LOD_FAR
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(rm)
	c.node = n
	c.ramp = r
	_place(c, _pos_at(c, 0.0), c.yaw)
	Sea.hull(n, HALF_BEAM, HALF_LEN)


## Where she is on her run at arc length s (past the start: back along the first leg).
func _pos_at(c: Craft, s: float) -> Array:
	if s <= 0.0:
		var d0 := (c.pts[1] - c.pts[0]).normalized()
		return [c.pts[0] + d0 * s, atan2(-d0.x, -d0.z)]
	if s >= c.length:
		return [Vector3(c.origin.x, 0.0, c.origin.z), c.yaw]
	var k := c.acc.bsearch(s) - 1
	k = clampi(k, 0, c.pts.size() - 2)
	var seg := c.acc[k + 1] - c.acc[k]
	var t := (s - c.acc[k]) / seg if seg > 0.0 else 0.0
	var d := c.pts[k + 1] - c.pts[k]
	var yaw := atan2(-d.x, -d.z)
	if k + 2 < c.pts.size():  # (the heading eased across the corner: no snap at each point)
		var d2 := c.pts[k + 2] - c.pts[k + 1]
		yaw = lerp_angle(yaw, atan2(-d2.x, -d2.z), t * 0.5)
	return [c.pts[k].lerp(c.pts[k + 1], t), yaw]


## The distance still to run tau_left s before grounding (at speed, easing onto the beach over EASE_S).
func _remaining(c: Craft, tau_left: float) -> float:
	if tau_left >= EASE_S:
		return c.speed * (tau_left - EASE_S * 0.5)
	return c.speed * maxf(tau_left, 0.0) * maxf(tau_left, 0.0) / (2.0 * EASE_S)


func _place(c: Craft, pv: Array, yaw: float, bob := 0.0, roll := 0.0, pitch := 0.0) -> void:
	var sea := Terrain.sea_level if Terrain.has_sea() else 0.0
	var p: Vector3 = pv[0]
	c.pos = Vector3(p.x, sea + bob, p.z)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	c.node.transform = Transform3D(b, c.pos)


func _process(dt: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	var now: float = m.mission_t
	# the vehicles due ashore, in order (every machine the same)
	while not _queue.is_empty() and float(_queue[0][0]) <= now:
		var q: Array = _queue.pop_front()
		_unload(q)
	var busy := not _queue.is_empty()
	var cam := ShellImpact.cam_pos()
	for c: Craft in craft:
		if c.state == "gone":
			continue
		busy = true
		_tick(c, now, dt, cam)
	if not busy:
		set_process(false)


func _tick(c: Craft, now: float, dt: float, cam: Vector3) -> void:
	var tau := now - c.t0
	var near := c.pos.distance_squared_to(cam) < 2500.0 * 2500.0
	match c.state:
		"run":
			var s := c.length - _remaining(c, c.eta - tau)
			if c.hit and s >= c.hit_s:
				_strike(c, now)
				return
			var pv := _pos_at(c, s)
			var sp := c.speed if c.eta - tau > EASE_S else c.speed * maxf(c.eta - tau, 0.0) / EASE_S
			_place(c, pv, float(pv[1]), sin(now * 0.9 + c.i) * 0.12, sin(now * 0.7 + c.i * 1.7) * 0.012, -0.012 * sp / c.speed)
			if near and sp > 2.0:
				c.spray_t -= dt
				if c.spray_t <= 0.0:
					c.spray_t = 0.25
					var bow := c.pos + Vector3(-sin(float(pv[1])), 0.0, -cos(float(pv[1]))) * (HALF_LEN - 1.0)
					Sea.splash(bow, 3.5, 1, 3.0 + sp * 0.3)
			if tau >= c.eta:
				c.state = "ramp"
				c.t_state = c.t0 + c.eta
				_place(c, [Vector3(c.origin.x, 0.0, c.origin.z)], c.yaw)
				if near:
					Sea.splash(c.pos + c.node.transform.basis * Vector3(0, 0, BOW_Z), 6.0, 4, 4.0)
		"ramp":
			c.ramp_k = clampf((now - c.t_state) / RAMP_S, 0.0, 1.0)
			_ramp(c)
			if c.ramp_k >= 1.0:
				c.state = "beached"
				c.t_state = c.t_state + RAMP_S
				if near:
					Sea.splash(c.pos + c.node.transform.basis * Vector3(0, 0, BOW_Z - RAMP_L), 5.0, 3, 3.0)
				if not _decks.has(c):
					_decks.append(c)
					deck_n = _decks.size()
		"beached":
			c.check_t -= dt
			if c.check_t > 0.0:
				return
			c.check_t = 1.0
			var on := now - c.t_state < STAY_MIN
			if not on and now - c.t_state < STAY_MAX:
				on = _aboard(c)
			if not on:
				c.state = "up"
				c.t_state = now
				_decks.erase(c)
				deck_n = _decks.size()
		"up":
			c.ramp_k = 1.0 - clampf((now - c.t_state) / RAMP_S, 0.0, 1.0)
			_ramp(c)
			if c.ramp_k <= 0.0:
				c.state = "leave"
				c.t_state = now
		"leave":
			_leave(c, now - c.t_state)
		"burn":
			var k := clampf((now - c.t_state) / 6.0, 0.0, 1.0)
			var ease := 1.0 - (1.0 - k) * (1.0 - k)
			var pv := _pos_at(c, c.hit_s + c.speed * 3.0 * ease)
			_place(c, pv, float(pv[1]) + 0.35 * ease, -0.6 * ease, 0.09 * ease, -0.03 * ease)
			if near:
				c.smoke_t -= dt
				if c.smoke_t <= 0.0:
					c.smoke_t = SMOKE_EVERY
					_burn_fx(c)


## Any of her group's vehicles still aboard (or on the ramp)?
func _aboard(c: Craft) -> bool:
	if Game.allies == null:
		return false
	var us: Array = c.cargo.duplicate()
	if c.group >= 0 and c.group < Game.allies.groups.size():
		us.append_array(Game.allies.groups[c.group]["units"])
	for u in us:
		if not u.alive:
			continue
		var d := Vector3(u.pos.x - c.origin.x, 0.0, u.pos.z - c.origin.z)
		if d.length() < HALF_LEN + RAMP_L + 4.0:
			return true
	return false


func _ramp(c: Craft) -> void:
	var k := c.ramp_k * c.ramp_k * (3.0 - 2.0 * c.ramp_k)
	c.ramp.rotation = Vector3(-deg_to_rad(90.0 + c.ramp_down) * k, 0.0, 0.0)


## Backing off stern first, the turn about, then away out to sea; gone (freed) AWAY_D out.
func _leave(c: Craft, t: float) -> void:
	var back := c.fwd * -1.0
	var p0 := Vector3(c.origin.x, 0.0, c.origin.z)
	if t < BACK_S:
		var k := t / BACK_S
		_place(c, [p0 + back * BACK_D * k * k * (3.0 - 2.0 * k)], c.yaw)
		return
	var p1 := p0 + back * BACK_D
	var side := Vector3(-c.fwd.z, 0.0, c.fwd.x) * (1.0 if c.i % 2 == 0 else -1.0)
	if t < BACK_S + TURN_S:
		var k := (t - BACK_S) / TURN_S
		var ctr := p1 + side * TURN_R
		var a := PI * k
		var p := ctr - side * TURN_R * cos(a) + back * TURN_R * sin(a)
		var turn := (1.0 if c.i % 2 == 0 else -1.0) * PI * k
		_place(c, [p], c.yaw + turn, sin(t) * 0.1)
		return
	var p2 := p1 + side * TURN_R * 2.0
	var d := (t - BACK_S - TURN_S) * c.speed
	_place(c, [p2 + back * d], c.yaw + PI, sin(t * 0.9) * 0.12)
	if d > AWAY_D:
		c.state = "gone"
		c.node.queue_free()


## A hit: the blast, she slews to a stop and burns.
func _strike(c: Craft, now: float) -> void:
	c.state = "burn"
	c.t_state = now
	_fx_ready()
	var at := c.pos + c.node.transform.basis * Vector3(0.0, 2.5, -8.0)
	if fx != null:
		ShellImpact.blast(fx, at, 14.0)
	Sea.splash(at, 10.0, 8, 12.0)
	if _log:
		LogBatch.out("CRAFT %.1f %s #%d HIT %.0f m off the beach: she burns, her vehicles never land" % [now, c.wave, c.i, c.length - c.hit_s])


func _burn_fx(c: Craft) -> void:
	_fx_ready()
	if fx == null:
		return
	var b := c.node.transform.basis
	var at := c.pos + b * Vector3(randf_range(-2.5, 2.5), 2.0, randf_range(-16.0, 2.0))
	fx.flash(at, 4.0, 8.0, 1.0, Color(1.0, 0.45, 0.12, 0.8))  # (the well deck's fuel and ammunition burning)
	fx.smoke(at + Vector3(0, 6.0, 0), 8.0, 24.0, 12.0, Color(0.08, 0.08, 0.08, 0.8))
	fx.smoke(at + Vector3(randf_range(-3, 3), 18.0, randf_range(-3, 3)), 14.0, 34.0, 14.0, Color(0.14, 0.13, 0.12, 0.6))


func _fx_ready() -> void:
	if fx != null and is_instance_valid(fx):
		return
	if ZoneFleet.current != null and is_instance_valid(ZoneFleet.current) and ZoneFleet.current.fx != null:
		fx = ZoneFleet.current.fx
		return
	fx = preload("res://scripts/defence_fx.gd").new()
	fx.flash_fog_free = true
	add_child(fx)


## The ramp's down: craft i's group comes ashore (q: [t, seq, wave, craft index or -1, spec]).
func _unload(q: Array) -> void:
	if Game.allies == null:
		return
	var spec: Dictionary = (q[4] as Dictionary).duplicate(true)
	var ci := int(q[3])
	var c: Craft = null
	for k: Craft in craft:
		if k.wave == String(q[2]) and k.i == ci:
			c = k
	if c == null:
		Game.allies.spawn_group(spec)
		return
	var b := Basis(Vector3.UP, c.yaw)
	var lip := c.origin + b * (HINGE + Vector3(0.0, 0.0, -RAMP_L))
	var ashore := lip + c.fwd * 30.0
	if spec.has("_convoy"):
		# CONVOY CARGO (THE FOB, the Developer 2026-11-05: "fuel trucks, and other vehicles, tanks etc want to be unloaded via
		# those landing craft boat so we have a little FOB"): the "allies_later" placeholder {"_convoy": k, "of": n} puts
		# the resupply convoy's trucks (Resupply.craft_cargo: its k-th share of n) in her well, every machine at once
		var rs = m.story.rs if m.story != null else null
		if rs == null:
			return
		var wells: Array = []
		var z := HINGE.z + 0.5
		for k in 4:
			wells.append(c.origin + b * Vector3(0.0, WELL_Y, z + k * 7.7))
		c.cargo = rs.craft_cargo(int(spec["_convoy"]), int(spec.get("of", 1)), wells, c.yaw, [lip, ashore])
		if _log:
			LogBatch.out("CRAFT %.1f %s #%d ramp down: %d of the convoy's trucks ashore from (%.0f, %.0f)" % [m.mission_t, c.wave, c.i, c.cargo.size(), lip.x, lip.z])
		return
	var r: Array = spec.get("route", [])
	var route: Array = [[lip.x, lip.z], [ashore.x, ashore.z]]
	route.append_array(r.slice(1))
	spec["route"] = route
	var gi: int = Game.allies.spawn_group(spec)
	c.group = gi
	if gi < 0:
		return
	# the vehicles in the well deck in single file, front first (its nose out over the hinge), facing the bow: Allies
	# shoulders vehicles apart by their radii (Allies._drive), so they're spaced just clear of that, never abreast
	var units: Array = Game.allies.groups[gi]["units"]
	var z := HINGE.z + 0.5
	for k in units.size():
		var u = units[k]
		if (u.route as PackedVector3Array).is_empty():
			continue  # (towed guns: placed at their spot, as ally_spawn does)
		var p := c.origin + b * Vector3(0.0, WELL_Y, z)
		z += float(u.radius) * 2.0 + 0.1
		u.pos = p
		u.sim_pos = p
		u.yaw = c.yaw
		u.up = Vector3.UP
		u.dirty = true
		u.hull_dirty = true
	if _log:
		LogBatch.out("CRAFT %.1f %s #%d ramp down: %s ashore (%d %s) from (%.0f, %.0f)" % [m.mission_t, c.wave, c.i,
			spec.get("name", "?"), units.size(), spec.get("type", "?"), lip.x, lip.z])
