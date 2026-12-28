class_name Bombing
extends Node3D
## The finale: with the Laser-class dead, the sky is open. CP sends a flight of heavy bombers;
## the TSFs have 30 seconds to climb to a safe height. Then a handful of huge bombs fall, one
## after another, and each detonation simply erases every BETA within its blast radius (no
## gore, no corpses, no per-kill sounds: vaporised). The drop plan comes from the seed and the
## clock alone, so every machine sees the same bombs land at the same moment and removes the
## same BETA itself: no per-kill network traffic. Each pilot checks their own mech.

signal bombs_away
signal finished
signal detonated(at: Vector3)
## The carpet's stream (from our side) about to pass over this machine's pilot (StorySortie: the strike
## lead's call; the flyover's drone starts with it). Once a run.
signal stream_overhead

const ETA := 30.0  # first detonation
const SAFE_AGL := 150.0  # below this inside a blast, you're dead
const ALT := 650.0
const SPEED := 230.0
const FALL_T := 7.0  # seconds from release to impact
const CARRY := SPEED * 0.85 * FALL_T  # how far a bomb travels forward as it falls
const KILL_R := 720.0  # every BETA inside this radius of a detonation is gone
## A pilot (you, a wingman) dies within this of a herd strike's bomb, not KILL_R: 720 m killed the Developer 360 m behind HORDE's
## line, the herd it was aimed at near the trench (2026-11-20: "died here to carpet bombing when i shouldnt have, no beta near me").
## The carpet's own blasts: CARPET_R (300).
const PILOT_KILL_R := 250.0
# Where the bombs land, as fractions of the herd's half-extents: three bombers, three lanes.
const PLAN := [[-0.62, -0.4], [-0.62, 0.4], [0.0, -0.66], [0.0, 0.0], [0.0, 0.66], [0.62, -0.4], [0.62, 0.4]]

var active := false
var t := 0.0  # seconds since the call
var centre := Vector3.ZERO
var zone := Vector2(1800, 1300)  # half-extents of the danger zone (x, z) for the HUD
var _drops: Array = []  # {at: ground point, lane, rel_t, imp_t, mi, from, done}
var _lanes: Array = []  # {x, off, node, zone, out}
var _zones: Array = []  # {centre, zone, t0, z_max}: one per herd under the bombs
var eta_s := ETA  # seconds from the call to the first detonation
var _z_max := 0.0
var _last_t := 0.0
const FxPool := preload("res://scripts/fx_pool.gd")
const MAX_FX := 220
var _fx: Array = []  # {pool, slot, at, life, max, size, grow, rise, add}
var _pools := {}  # material -> FxPool: every fireball, ring and smoke puff is a MultiMesh instance
var _done := false
var _rng := RandomNumberGenerator.new()
var _flash_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
const _DFX := preload("res://scripts/defence_fx.gd")
var _plane_mesh := PlaneMesh.new()
var _core_mat: StandardMaterial3D
var _fire_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var intensity := 0.0  # 0..1 how hard the blasts are shaking things (cockpit rumble)


func _ready() -> void:
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.billboard_keep_scale = true
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_texture = BetaMeshes.soft_dot()
	_flash_mat.albedo_color = Color(1.0, 0.7, 0.3, 1.0)
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_smoke_mat.billboard_keep_scale = true
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.albedo_texture = BetaMeshes.soft_dot()
	_smoke_mat.albedo_color = Color(0.16, 0.14, 0.12, 0.85)
	_flash_mat.disable_fog = true
	_smoke_mat.disable_fog = true
	Weather.dims(_smoke_mat)
	_core_mat = _flash_mat.duplicate()
	_core_mat.albedo_color = Color(1.0, 0.95, 0.85, 1.0)
	_fire_mat = _flash_mat.duplicate()
	_fire_mat.albedo_color = Color(1.0, 0.45, 0.08, 1.0)
	_plane_mesh.size = Vector2(1, 1)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.disable_fog = true
	_ring_mat.albedo_color = Color(0.85, 0.78, 0.65, 0.75)
	Weather.dims(_ring_mat)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.7, 0.86, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ring := GradientTexture2D.new()
	ring.gradient = g
	ring.fill = GradientTexture2D.FILL_RADIAL
	ring.fill_from = Vector2(0.5, 0.5)
	ring.fill_to = Vector2(0.5, 0.0)
	_ring_mat.albedo_texture = ring
	# A MultiMesh isn't depth-sorted per quad, so fix the layering instead: ground rings, then
	# smoke, then the glowing fireballs over it (as they mostly sorted before, fire nearer).
	_ring_mat.render_priority = -3
	_smoke_mat.render_priority = -2
	_fire_mat.render_priority = -1
	_core_mat.render_priority = -1
	# Per-instance alpha: the instance colour (white, fading alpha) multiplies the material's.
	# (the billboards on DefenceFx's octagon fitted round the soft dot: the same pixels, ~17% less fill)
	for m in [_core_mat, _fire_mat, _smoke_mat, _ring_mat]:
		(m as StandardMaterial3D).vertex_color_use_as_albedo = true
		if m != _ring_mat:
			(m as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
		_pools[m] = FxPool.new(self, _plane_mesh if m == _ring_mat else _DFX.disc_mesh(), m, MAX_FX + 2, true)
	# (made while the mission loads, hidden till used: each DefenceFx takes ~25 ms to make, a hitch at the bombers' call
	# 2026-11-18; the carpet's bench, --carpet-ab, still makes its own at the call)
	_ensure_fx()
	_hfx.visible = false
	_make_cbfx()
	_cbfx.visible = false
	if not _ab_on:
		_make_cfx()
		_cfx.visible = false


## Call the bombers onto the herd. `seed` keeps every machine's bombs identical.
func start(herd_centre: Vector3, herd_half: Vector2, seed: int) -> void:
	start_multi([[herd_centre, herd_half]], seed)


## THE STAGGER (the Developer 2026-11-17: "make the bombs dropped from the plane a bit more staggered rather than almost all
## at once"): a herd's three bombers come over in trail, LANE_TRAIL s apart (were abreast, 0-0.9 s), each stick spaced
## wider (STICK_DT), and every bomb of the lead's stick bursts on the ground where it lands (_stick_blast: drawn, the
## one real bomb's blast is still the only one that counts), so the drop walks across the herd over ~8 s.
const LANE_TRAIL := 2.6
## Several herds (an operation's nests): one flight of three bombers per herd, the first over
## its target `eta` seconds after the call and each next one `stagger` seconds later.
## zones: [[centre, half-extents], ...]
func start_multi(zones: Array, seed: int, p_eta := ETA, stagger := 0.0) -> void:
	if active or zones.is_empty():
		return
	active = true
	t = 0.0
	eta_s = p_eta
	_rng.seed = seed
	for zi in zones.size():
		var zc: Vector3 = zones[zi][0]
		var zh: Vector2 = zones[zi][1]
		var zn := {"centre": zc, "zone": zh + Vector2(KILL_R * 0.75, KILL_R * 0.75), "t0": p_eta + zi * stagger, "z_max": -INF}
		_zones.append(zn)
		var first := _lanes.size()
		for i in 3:
			_lanes.append({"x": 0.0, "off": i * LANE_TRAIL + _rng.randf_range(0.0, 0.8), "node": null, "zone": zi, "out": false})
		var drops: Array = []
		for p in PLAN:
			var o := Vector3(p[0] * zh.x + _rng.randf_range(-50, 50), 0.0, p[1] * zh.y + _rng.randf_range(-50, 50))
			zn["z_max"] = maxf(float(zn["z_max"]), o.z)
			var lane := first + (0 if p[0] < -0.1 else (2 if p[0] > 0.1 else 1))
			var gp := zc + o
			gp.y = Terrain.height(gp.x, gp.z)
			drops.append({"at": gp, "lane": lane, "done": false})
			_lanes[lane]["x"] = gp.x
		# Every bomber flies due north down its lane; a bomb lands when its bomber has carried it over.
		for d in drops:
			var o: Vector3 = d["at"] - zc
			d["imp_t"] = float(zn["t0"]) + float(_lanes[d["lane"]]["off"]) + (float(zn["z_max"]) - o.z) / SPEED
			d["rel_t"] = float(d["imp_t"]) - FALL_T
			_last_t = maxf(_last_t, float(d["imp_t"]))
		_drops.append_array(drops)
	_ensure_fx()  # (each drop's blast is laid as its stick goes, in _process: ~2 ms a drop, spread over the run)
	_sd_hide_t = -1.0  # (the bombers' now: a self-destruct's never hides it again, self_destruct)
	centre = _zones[0]["centre"]
	zone = _zones[0]["zone"]
	_z_max = _zones[0]["z_max"]


## The CARPET (LASERJAGD's broad front; the Developer, 2026-10-10: "The bombing run should be a large
## horizontal formation as well ... they destroy HUGE waves of beta thanks to your efforts hitting the
## laser class", and "the whole lot is bombed as long as there are 0 laser class left"): a wide line
## abreast of bombers (one every LANE m across the whole front) comes back over the wave from the
## enemy side after the heavies have hit the herds, each laying its stick along its lane: as the line
## crosses each rank of the BETA front a wall of blasts walks along it (the formation flies a shallow
## echelon), every BETA within CARPET_R of a bomb vaporised. Then the sweep: every BETA of the wave's
## groups that's left, wherever it wandered, is gone (bar any within SPARE_R of a pilot: those are
## the ones fighting the flight, and the host's to settle). Places the flight is sent to hold
## (`keep`) get no bombs within KEEP_R. All from the seed and the clock (every machine the same).
## ranks: [{"c": [x, z], "rz": m}]; dir: the front's front_dir (toward the enemy); groups: the swarm
## nest indices the sweep clears.
const LANE := 440.0
const CARPET_R := 300.0
const JITTER := 40.0  # m a carpet bomb lands off its place in the row, either way
const KEEP_R := 750.0
const SPARE_R := 450.0
const ECHELON := 900.0  # m the formation's west end leads its east (the walk along the line)
const ECHELON_TOWARD := 300.0
signal carpet_rank(at: Vector3)  # the first bombs on a rank of the front
## CARPET_MOST of the carpet's bombs down (the Developer 2026-10-29, "radio call to good hits was possibly a little too long,
## dead air": the strike lead's "good hits" waited for the last row and the sweep, ~45 s after the carpet reached the front;
## the strike lead's in the first rank, done well before the last: StorySortie says it on this)
signal carpet_most
const CARPET_MOST := 0.6
var _c_down := 0
var _carpet_groups: Array = []
var _carpet: Array = []  # {at, imp_t, rel_t, from, mi, done, rank, first}
var _c_lanes: Array = []  # {u, e, node}
var _c_dir := Vector3(0, 0, -1)
var _c_right := Vector3(1, 0, 0)
var _c_mid := Vector3.ZERO
var _c_s0 := 0.0
var _c_t0 := 0.0
var _c_alt := 0.0
var _cfx: Node3D  # DefenceFx: the carpet's blasts, all laid at the call (born in the future)
const FAR_D := 3000.0  # m past the safe line: a far row (seen from 5 km and more), its base slabs merged
## --carpet-ab (a windowed --prof bench): beside the carpet as this machine's settings lay it ("v6"), the v5 carpet
## (square quads, v5's slabs) and v6 as PARTICLES REDUCED and MINIMAL lay it, each in its own DefenceFx, and "off"
## (none of them: the scene's own cost at that moment); one shown
## at a time, in turn every AB_T s (0.7: out of step with the 2 s reports, so no layer gets all their frames; the
## settings' own kept on round the --at shots) and the GPU time split between them: CARPET GPU lines.
const AB_T := 0.7
var _ab_on := "--carpet-ab" in OS.get_cmdline_user_args()
var _bench: Array = []  # [{name, fx, q (PARTICLES; -1: v5)}], [0] the carpet itself
var _bench_i := 0
var _c_late := 0.0  # s the first row laid lands after the nearest of them all would have (_clear_of_safe)
var _c_first_imp := INF  # the carpet's first bomb (s since the call)
var carpet_bombs := 0
var carpet_kills := 0
var carpet_worst_ms := 0.0  # (diagnostic) the dearest single carpet blast's sweep of the BETA
var carpet_worst_n := 0


## opts (the payoff, the Developer 2026-10-19: "once the bombers arrive the ENTIRE valley north of the
## extraction point gets carpet-bombed"): "valley": more rows [{"c": [x, z], "rz"}] up the valley from the
## safe line into the search sector, bombed like the ranks (a lighter blast each, a dust wall hanging);
## "toward": true: the stream comes in from our side over the flight's heads and the carpet walks AWAY up
## the valley (else: from the enemy side, back toward us, as built); "safe": [x, z], the safe line: the
## end sweep takes every formation beyond it too (bar what's fighting a pilot), and anyone of ours caught
## beyond it near a blast is hurt (DANGER_R); "contrails": the stream's white trails at altitude.
const DANGER_R := 560.0  # m: a carpet blast this close hurts a TSF on the ground beyond the safe line
var _c_sg := -1.0  # -1 the stream comes from the enemy side, +1 from ours
var _c_safe := Vector3.INF
var _c_trail := true
var _c_trail_t := 0.0
## The stream's contrails (LJ round 3 report #6, "did bombers arrive? I didn't see them flying"): one
## solid white trail behind each carpet bomber, a thin cylinder that grows to TRAIL_MAX m behind it and
## widens and fades toward its tail (one mesh and one draw each, no per-frame cost but its length); on
## by default (opts "trails": false turns them off). The old dotted puffs ("contrails") stay off.
const TRAIL_MAX := 4500.0
const TRAIL_R := 7.0
var _c_trails := true
var _trail_mesh: CylinderMesh
var _trail_mat: ShaderMaterial
var _over_said := false
var _over_lead := 10.0  # s before the stream is overhead: the call and the drone's swell
var valley_rows := 0


func start_carpet(ranks: Array, dir: Vector2, half_w: float, groups: Array, keep: Array, first_t: float, opts := {}) -> void:
	if ranks.is_empty():
		return
	ranks = ranks.duplicate()
	valley_rows = 0
	for vr in opts.get("valley", []):
		var v2: Dictionary = (vr as Dictionary).duplicate()
		v2["valley"] = true
		ranks.append(v2)
	_c_sg = 1.0 if bool(opts.get("toward", false)) else -1.0
	set_safe(opts.get("safe", null), dir)
	_c_trail = bool(opts.get("contrails", false))  # (off: puffs 460 m apart read as white dots across the sky)
	_c_trails = bool(opts.get("trails", true))
	active = true
	_carpet_groups = groups.duplicate()
	_c_dir = Vector3(dir.x, 0, dir.y).normalized()
	_c_right = Vector3(-_c_dir.z, 0, _c_dir.x)
	var mid := Vector3.ZERO
	var smax := -INF
	for rk in ranks:
		mid += Vector3(float(rk["c"][0]), 0, float(rk["c"][1]))
	mid /= ranks.size()
	_c_mid = mid
	var smin := INF
	for rk in ranks:
		smax = maxf(smax, (Vector3(float(rk["c"][0]), 0, float(rk["c"][1])) - mid).dot(_c_dir))
		smin = minf(smin, (Vector3(float(rk["c"][0]), 0, float(rk["c"][1])) - mid).dot(_c_dir))
	# (the run's middle and clock are the whole list's: a row still laid lands where and when it would with them all, and the
	# bombers come into view when they would)
	ranks = _clear_of_safe(ranks)
	var near := INF
	for rk in ranks:
		var s := (Vector3(float(rk["c"][0]), 0, float(rk["c"][1])) - mid).dot(_c_dir)
		near = minf(near, s)
		smax = maxf(smax, s)  # (the one moved out, from the enemy side: no sooner than first_t)
		if rk.get("valley", false):
			valley_rows += 1
	_c_late = (near - smin) / SPEED if _c_sg > 0.0 else 0.0
	_c_alt = Terrain.height(mid.x, mid.z) + ALT + 60.0
	var n := maxi(3, ceili(half_w * 2.0 / LANE))
	for i in n:
		var u := -half_w + LANE * (i + 0.5) * (half_w * 2.0 / (LANE * n))
		# (from our side, the payoff: a tight echelon, each row a quick ripple across the valley's width,
		# ~1.3 s end to end, the rows ~4 s apart: one carpet sweeping up the valley, not scattered pops)
		_c_lanes.append({"u": u, "e": (u + half_w) / (half_w * 2.0) * (ECHELON_TOWARD if _c_sg > 0.0 else ECHELON), "node": null, "out": false})
	# The line comes in (from the enemy side: its lead bomber over the furthest rank at first_t; from ours,
	# over the nearest). A bomber's s along dir from the middle: s0 + sg (SPEED (t - t0) - e).
	var s_first := smax if _c_sg < 0.0 else smin
	_c_s0 = s_first - _c_sg * (1500.0 + CARRY)
	_c_t0 = first_t - FALL_T - 1500.0 / SPEED
	if _cfx != null:
		_cfx.visible = true
	if _cfx == null:
		_make_cfx()
		if _ab_on:
			_bench = [{"name": "v6", "fx": _cfx, "q": Gore.fx_k}]
			for b in [["v5", -1.0], ["v6 reduced", 0.6], ["v6 minimal", 0.35]]:
				var bf = _DFX.new()
				bf.flash_fog_free = true
				bf.smoke_glow = true
				bf.fitted = b[1] >= 0.0  # (v5: the old square quads, every fragment blended)
				bf.visible = false
				add_child(bf)
				_bench.append({"name": b[0], "fx": bf, "q": b[1]})
			_bench.append({"name": "off", "fx": null, "q": 0.0})  # (no carpet drawn: the scene's own cost then)
	for ri in ranks.size():
		var rk: Dictionary = ranks[ri]
		var rc := Vector3(float(rk["c"][0]), 0, float(rk["c"][1]))
		var sr := (rc - mid).dot(_c_dir)
		var first := true
		var rt0 := INF
		for li in _c_lanes.size():
			var ln: Dictionary = _c_lanes[li]
			var p := rc + _c_right * (float(ln["u"]) + (mid - rc).dot(_c_right) + _rng.randf_range(-JITTER, JITTER)) + _c_dir * _rng.randf_range(-JITTER, JITTER)
			var skip := false
			for q in keep:
				if Vector2(p.x - float(q[0]), p.z - float(q[1])).length() < KEEP_R:
					skip = true
			if skip:
				continue
			p.y = Terrain.height(p.x, p.z)
			# The bomber lets go CARRY short of the rank (s = sr - sg CARRY) and the bomb lands FALL_T later.
			var imp := _c_t0 + (float(ln["e"]) + _c_sg * (sr - _c_s0) - CARRY) / SPEED + FALL_T
			var vl := bool(rk.get("valley", false))
			var bl := _carpet_billows_on(imp - t)
			_carpet.append({"at": p, "imp_t": imp, "rel_t": imp - FALL_T, "lane": li, "done": false, "rank": ri, "first": first, "valley": vl, "bl": bl})
			first = false
			rt0 = minf(rt0, imp)
			_c_first_imp = minf(_c_first_imp, imp)
			_last_t = maxf(_last_t, imp)
			_carpet_fx(_cfx, Gore.fx_k, p, imp - t, vl, first, ri, li, bl)
			for bi in range(1, _bench.size()):
				var bq: float = _bench[bi]["q"]
				if _bench[bi]["fx"] == null:
					continue
				if bq < 0.0:
					_carpet_fx_v5(_bench[bi]["fx"], p, imp - t, vl, first, ri)
				else:
					_carpet_fx(_bench[bi]["fx"], bq, p, imp - t, vl, first, ri, li)
		_c_rows.append({"s": sr, "left": _carpet.filter(func(q): return int(q["rank"]) == ri).size()})
		var zn := {"centre": rc, "zone": Vector2(absf(_c_right.x) * half_w + absf(_c_dir.x) * CARPET_R, absf(_c_right.z) * half_w + absf(_c_dir.z) * CARPET_R) + Vector2(CARPET_R, CARPET_R),
			"t0": rt0 if rt0 < INF else first_t, "z_max": 0.0, "carpet": true}
		_zones.append(zn)
	carpet_bombs = _carpet.size()
	_c_half_w = half_w
	_c_keep = keep


## THE SAFE LINE (a player 2026-12-16: the bombing run killed them behind it): the place (and the way to the enemy) nothing
## of ours is hurt behind, by the carpet or a herd strike (_behind_safe). StorySortie sets it at the call, with or without
## a carpet; null: none (an operation, a debug scene).
func set_safe(sf, dir: Vector2) -> void:
	if sf is Array and (sf as Array).size() >= 2:
		_c_safe = Vector3(float(sf[0]), 0, float(sf[1]))
		_c_dir = Vector3(dir.x, 0, dir.y).normalized()


## The rows whose bombs can't reach back over the safe line (Kitayama's front ranks stood on it and 2.2 km behind it). Their
## BETA are the end sweep's. Never none (the mission waits on the carpet): with no such row, the furthest moved out to where
## it can't. From the rows alone: every machine the same.
func _clear_of_safe(ranks: Array) -> Array:
	if _c_safe == Vector3.INF:
		return ranks
	var reach := CARPET_R + JITTER
	var out: Array = []
	var far: Dictionary = {}
	var far_s := -INF
	for rk in ranks:
		var s := (Vector3(float(rk["c"][0]), 0, float(rk["c"][1])) - _c_safe).dot(_c_dir)
		if s >= reach:
			out.append(rk)
		if s > far_s:
			far_s = s
			far = rk
	if out.is_empty():
		far = far.duplicate()
		far["c"] = [float(far["c"][0]) + _c_dir.x * (reach - far_s), float(far["c"][1]) + _c_dir.z * (reach - far_s)]
		out.append(far)
	return out


## THE ROW'S STRIP (the Developer 2026-10-30: "beta still alive walking even though the bomb dropped"): a bomb only took
## CARPET_R round itself, so most of the wave (1191 of 1855 one run) walked on between the bursts until the end sweep.
## When a row's last bomb is down, the carpet's groups in its strip are gone: along the run from halfway to the rows
## either side of it (at least CARPET_R each way), across the carpet's width (half_w + CARPET_R); the same pilots spared
## as the end sweep, and nothing within KEEP_R of a kept place (no bombs fell there).
var _c_rows: Array = []  # per rank: {s (along _c_dir from _c_mid), left (bombs still to land)}
var _c_half_w := 0.0
var _c_keep: Array = []
var strip_kills := 0


func _carpet_strip(ri: int) -> void:
	if Game.swarm == null or _carpet_groups.is_empty():
		return
	var s := float(_c_rows[ri]["s"])
	var below := -INF
	var above := INF
	for rw in _c_rows:
		var o := float(rw["s"])
		if o < s - 1.0:
			below = maxf(below, o)
		elif o > s + 1.0:
			above = minf(above, o)
	var lo := minf((below + s) * 0.5 if below > -INF else s - CARPET_R, s - CARPET_R)
	var hi := maxf((above + s) * 0.5 if above < INF else s + CARPET_R, s + CARPET_R)
	var spare: Array = []
	if Game.player != null and Game.player.alive:
		spare.append(Game.player.pos)
	for w in Game.wing:
		if w.alive:
			spare.append(w.pos)
	for q in _c_keep:
		spare.append(Vector3(float(q[0]), 0.0, float(q[1])))
	var t0 := Time.get_ticks_usec()
	var n: int = Game.swarm.vaporise_groups(_carpet_groups, spare, KEEP_R if not _c_keep.is_empty() else SPARE_R,
		{"o": _c_mid, "dir": _c_dir, "s0": lo, "s1": hi, "right": _c_right, "w": _c_half_w + CARPET_R})
	strip_kills += n
	carpet_kills += n
	LogBatch.out("BOMB row %d strip %.0f..%.0f m: %d BETA gone (%.2f ms)" % [ri, lo, hi, n, (Time.get_ticks_usec() - t0) / 1000.0])


## The carpet each tick: the line abreast in view (from ~20 s before its first release), the bombs
## falling and landing (each lands: the BETA round it gone, the boom, the craters, anyone under it).
func _carpet_tick() -> void:
	if _carpet.is_empty():
		return
	var first_rel := INF
	for d in _carpet:
		first_rel = minf(first_rel, float(d["rel_t"]))
	for i in _c_lanes.size():
		var ln: Dictionary = _c_lanes[i]
		if not ln["out"] and t >= first_rel - _c_late - (34.0 if _c_sg > 0.0 else 20.0):  # (from our side: over the line on the way)
			ln["out"] = true
			var node := _plane_group()
			node.rotation.y = atan2(_c_dir.x, _c_dir.z) if _c_sg < 0.0 else atan2(-_c_dir.x, -_c_dir.z)  # (nose the way it flies)
			node.position = _c_plane(i, t)
			add_child(node)
			node.reset_physics_interpolation()
			ln["node"] = node
			ln["born"] = t
			if _c_trails:
				# (the lead's trail; the wingmen's too on PARTICLES FULL: a vic of three white lines)
				var trs: Array = [_trail_for(node)]
				if Gore.fx_k >= 0.9:
					for w in node.get_children():
						if w.has_meta("wingman"):
							trs.append(_trail_for(w))
				ln["trail"] = trs
		var nd = ln["node"]
		if nd != null:
			(nd as Node3D).position = _c_plane(i, t)
			# (behind it the way it came: as long as it has flown since it came into view, to TRAIL_MAX)
			var tl := clampf((t - float(ln["born"])) * SPEED, 1.0, TRAIL_MAX)
			for tr in ln.get("trail", []):
				if is_instance_valid(tr):
					(tr as Node3D).position = Vector3(0, 0, tl * 0.5 + 18.0)
					(tr as Node3D).scale = Vector3(1.0, tl, 1.0)
			if _c_trail and _c_trail_t <= 0.0:
				# (the stream's contrails: a white puff behind each bomber at altitude, hanging; the carpet's own
				# DefenceFx ring, so no per-frame cost and no nodes)
				var tp := _c_plane(i, t) - _c_dir * _c_sg * 30.0
				_cfx.smoke(tp, 14.0, 70.0, 22.0, Color(0.92, 0.93, 0.95, 0.5))
			if t > _last_t + 25.0:
				(nd as Node).queue_free()
				ln["node"] = null
	if _c_trail_t <= 0.0:
		_c_trail_t = 2.0
	_c_trail_t -= get_physics_process_delta_time()
	_overhead_tick()
	for d in _carpet:
		if d["done"]:
			continue
		if not d.get("stick", false) and t >= float(d["rel_t"]) - STICK_LEAD:
			d["stick"] = true  # (the stick: drawn only, the blast below is the bomb that counts)
			_stick_drop(d, _c_lanes[int(d["lane"])]["node"], _c_plane)
			if d.get("bl", false):
				_carpet_billows(d["at"], float(d["imp_t"]) - t)  # (laid as its stick goes, not all at the call: 50 ms -> spread)
		if t < float(d["rel_t"]):
			continue
		if t >= float(d["imp_t"]):
			d["done"] = true
			_carpet_blast(d)
			var rw: Dictionary = _c_rows[int(d["rank"])]
			rw["left"] = int(rw["left"]) - 1
			if int(rw["left"]) == 0:
				_carpet_strip(int(d["rank"]))
			_c_down += 1
			if _c_down == ceili(_carpet.size() * CARPET_MOST):
				carpet_most.emit()


func _carpet_blast(d: Dictionary) -> void:
	var at: Vector3 = d["at"]
	_carpet_light(at)
	if Game.boom:
		Game.boom.play_explosion("carpet", at)
	if Game.gore:
		for k in 4:
			var a := randf() * TAU
			var r := sqrt(randf()) * CARPET_R * 0.7
			Game.gore.crater(at + Vector3(cos(a) * r, 0, sin(a) * r), randf_range(35.0, 70.0))
	var me = Game.player
	if me and _behind_safe(me.pos):
		me = null  # (behind the safe line: nothing of it reaches you)
	if me and me.alive and Vector2(me.pos.x - at.x, me.pos.z - at.z).length() < CARPET_R and me.agl < SAFE_AGL:
		me.kill("CARPET BOMBING")
	elif me and me.alive and _beyond_safe(me.pos) and me.agl < SAFE_AGL:
		# Danger close (hard, never a power fantasy): caught north of the safe line, the blasts round you
		# tear at the machine (each machine its own pilot; the host its AI wing, below)
		var dd := Vector2(me.pos.x - at.x, me.pos.z - at.z).length()
		if dd < DANGER_R:
			var k := 1.0 - (dd - CARPET_R) / (DANGER_R - CARPET_R)
			me.take_damage("torso", 14.0 + 30.0 * k, "bomb", (me.pos - at).normalized())
			for part in ["l_arm", "r_arm", "legs", "l_jump", "r_jump"]:
				me.take_damage(part, 8.0 + 16.0 * k, "bomb", (me.pos - at).normalized())
			danger_hits += 1
	elif me and me.alive and me.agl < SHOCK_AGL and Vector2(me.pos.x - at.x, me.pos.z - at.z).length() < CARPET_R:
		# Over the carpet, above SAFE_AGL: you live, but the blast's shock and the debris column batter the machine
		# (the Developer's LASERJAGD notes 2026-10-22 #3: a wingmate hung over the carpet at 260 m came out untouched)
		var ks := _shock_k(me.agl, Vector2(me.pos.x - at.x, me.pos.z - at.z).length())
		me.take_damage("torso", 6.0 + 18.0 * ks, "bomb", (me.pos - at).normalized())
		for part in ["l_jump", "r_jump", "l_arm", "r_arm"]:
			me.take_damage(part, 4.0 + 12.0 * ks, "bomb", (me.pos - at).normalized())
		shock_hits += 1
	for w in Game.wing:
		if w is Wingman and _behind_safe(w.pos):
			continue
		if w is Wingman and w.alive and Vector2(w.pos.x - at.x, w.pos.z - at.z).length() < CARPET_R and w.agl < SAFE_AGL:
			w.take_damage("torso", 999.0, "bomb")
		elif w is Wingman and w.alive and w.agl < SHOCK_AGL and Vector2(w.pos.x - at.x, w.pos.z - at.z).length() < CARPET_R:
			var kw := _shock_k(w.agl, Vector2(w.pos.x - at.x, w.pos.z - at.z).length())
			w.take_damage("torso", 6.0 + 18.0 * kw, "bomb")  # (the torso gone: CARPET BOMBING)
			shock_hits += 1
		elif w is Wingman and w.alive and _beyond_safe(w.pos) and w.agl < SAFE_AGL and Vector2(w.pos.x - at.x, w.pos.z - at.z).length() < DANGER_R:
			w.take_damage("torso", 30.0, "bomb")
	if Game.swarm:
		var t0 := Time.get_ticks_usec()
		var n: int = Game.swarm.vaporise(at, CARPET_R)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		if ms > carpet_worst_ms:
			carpet_worst_ms = ms
			carpet_worst_n = n
		carpet_kills += n
	if bool(d["first"]):
		carpet_rank.emit(at)
	detonated.emit(at)


var danger_hits := 0  # (logs) blasts that hurt this machine's pilot beyond the safe line
var shock_hits := 0  # (logs) blasts that battered a machine hanging over the carpet between SAFE_AGL and SHOCK_AGL

## Hung over the carpet between SAFE_AGL and SHOCK_AGL: the blast's shock and its debris column still reach you
## (alive, never unharmed). 1 at SAFE_AGL right over the bomb, toward 0 at SHOCK_AGL / CARPET_R out.
const SHOCK_AGL := 340.0


static func _shock_k(agl: float, d: float) -> float:
	return clampf(1.0 - (agl - SAFE_AGL) / (SHOCK_AGL - SAFE_AGL), 0.0, 1.0) * (1.0 - 0.5 * clampf(d / CARPET_R, 0.0, 1.0))


## North of the safe line (beyond it, toward the enemy), with the carpet coming?
func _beyond_safe(p: Vector3) -> bool:
	return _c_safe != Vector3.INF and (p - _c_safe).dot(_c_dir) > 0.0


## On our side of the safe line: no bomb hurts you here, however near. No safe line: nowhere is.
func _behind_safe(p: Vector3) -> bool:
	return _c_safe != Vector3.INF and not _beyond_safe(p)


## The stream from our side about to cross over this machine's pilot (within _over_lead s of it, the
## pilot inside the stream's width give or take 2 km): stream_overhead, once.
func _overhead_tick() -> void:
	if _over_said or _c_sg < 0.0 or _c_lanes.is_empty():
		return
	var mid: int = _c_lanes.size() / 2
	if _c_lanes[mid]["node"] == null:
		return
	var me = Game.player
	if me == null or not is_instance_valid(me):
		return
	var mp: Vector3 = me.pos
	var lead: Vector3 = _c_plane(mid, t)
	var ahead := (mp - lead).dot(_c_dir) * _c_sg  # (m the stream still has to fly to be over the pilot)
	var across := absf((mp - _c_mid).dot(_c_right))
	var half_w := absf(float(_c_lanes[0]["u"])) + 2000.0
	if ahead < SPEED * _over_lead and ahead > -SPEED * 3.0 and across < half_w:
		_over_said = true
		stream_overhead.emit()


## A carpet bomber's contrail: a child of its node, along its +z (the way it came), grown each tick.
func _trail_for(node: Node3D) -> Node3D:
	if _trail_mesh == null:
		_trail_mesh = CylinderMesh.new()
		_trail_mesh.top_radius = TRAIL_R
		_trail_mesh.bottom_radius = TRAIL_R
		_trail_mesh.height = 1.0
		_trail_mesh.radial_segments = 6
		_trail_mesh.rings = 1
		_trail_mesh.cap_top = false
		_trail_mesh.cap_bottom = false
		_trail_mat = ShaderMaterial.new()
		_trail_mat.shader = _TRAIL_SHADER
	var mi := MeshInstance3D.new()
	mi.mesh = _trail_mesh
	mi.material_override = _trail_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.x = PI * 0.5  # (the cylinder's y along the bomber's +z: behind it)
	mi.extra_cull_margin = TRAIL_MAX
	node.add_child(mi)
	return mi


## The trail (shaders/contrail.gdshader): white, widening x3.2 and fading out toward its tail.
const _TRAIL_SHADER := preload("res://shaders/contrail.gdshader")


## Where carpet lane i's bomber is at time `when`.
func _c_plane(i: int, when: float) -> Vector3:
	var ln: Dictionary = _c_lanes[i]
	var s := _c_s0 + _c_sg * (SPEED * (when - _c_t0) - float(ln["e"]))
	return _c_mid + _c_right * float(ln["u"]) + _c_dir * s + Vector3(0, _c_alt + (i % 3) * 30.0 - _c_mid.y, 0)


## One carpet bomb's blast, laid now to be born at its moment (DefenceFx: no per-frame cost): the
## flash, the fireball, the smoke and the dust thrown up, debris flung out.
## The carpet's lights and glow (each blast, in _carpet_blast): GROUND_LIGHTS omni lights round-robin,
## each flaring and fading over LIGHT_T s; the smoke's underlight (DefenceFx.set_glow) on the latest blast.
const GROUND_LIGHTS := 4
const LIGHT_T := 1.1
var _glights: Array = []
var _gl_i := 0
var _gl_t := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _glow_at := Vector3.INF
var _glow_e := 0.0


func _make_cfx() -> void:
	_cfx = _DFX.new()
	_cfx.flash_fog_free = true  # (the blasts read through the haze at 2-8 km)
	_cfx.smoke_glow = true  # (the smoke wall lit orange from below by the blasts that follow)
	add_child(_cfx)
	_make_lights()


func _make_lights() -> void:
	if not _glights.is_empty():
		return
	for k in GROUND_LIGHTS:
		# A small capped pool of lights: each blast takes the next in turn, lights the ground and the
		# smoke round it for a moment (no shadows; they never all burn at once).
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.62, 0.3)
		ol.omni_range = 1300.0
		ol.omni_attenuation = 1.2
		ol.light_energy = 0.0
		ol.shadow_enabled = false
		ol.light_volumetric_fog_energy = EnvFx.fx_fog(0.25)  # (VOLUMETRIC HAZE: the blast lights the smoke round it)
		ol.visible = false
		add_child(ol)
		_glights.append(ol)


## THE HEAVIES' BLASTS (the Developer 2026-11-17: "give better bomb explosions"): the heavy bombers' drops get the carpet's
## look (the v6 blast the Developer passed, _carpet_fx: white core, rolling fireball, a smoke column that hangs, the dust
## wall, burning ground, debris flung up), with a second wider fireball for the bigger bomb, in their own DefenceFx (_hfx:
## the carpet's rings stay the carpet's), laid at the call to be born at the moment (no per-frame cost); the stick's
## other bombs a smaller burst each (_stick_blast). The billboard fx of before only for the core flash and the shock rings.
const STICK_FLASH_CAP := 560  # (of DefenceFx.FLASHES 768: the heavies' real blasts keep the rest)
var _hfx: Node3D
var _hfx_flashes := 0


func _ensure_fx() -> void:
	if _hfx != null:
		_hfx.visible = true
	if _hfx == null:
		_hfx = _DFX.new()
		_hfx.flash_fog_free = true
		_hfx.smoke_glow = false  # (BLAST v2: the glowing smoke turns its fireballs into flat flashes; these need the billows)
		add_child(_hfx)
	_make_lights()


## BLAST v2 (the Developer 2026-11-18: "explosions still havent been upgraded, from bombers": v1 was the carpet's
## look, additive flashes that wash out to a pale glow by day). On PARTICLES FULL the body of it is opaque billows
## (DefenceFx.fireball: white-hot in the core, cooling to black smoke): a boiling fireball, fire climbing a stem
## into a dark cap, the dust surge rolling out along the ground in two rings, earth flung up, the ground left burning.
## Below FULL each billow is an orange flash (DefenceFx's own fallback). Per bomb ~30 smoke, ~8 flashes, 10 streaks.
## (perf 2026-11-18) A bomb landing within HV_SHARE_R m and HV_SHARE_T s of one already drawn shares its dust surge, cap
## and ground fires (half the near ring, no outer ring, one cap puff, one fire): a herd's ~9 bursts 150-250 m apart
## laid 9 rings of 170-470 m over each other, ~400 smoke quads a herd for a minute, so LASERJAGD's herds (one call,
## 8 s apart) overran DefenceFx.SMOKE (1536) and cut the first herds' columns short. Its own fireball, stem and column
## stay whole. --hv-share=off: the before.
const HV_SHARE_R := 300.0
const HV_SHARE_T := 10.0
var _hv_recent: Array = []  # [pos, the DefenceFx time it lands]
var _hv_share_off := "--hv-share=off" in OS.get_cmdline_user_args()


func _hv_shared(at: Vector3, delay: float) -> bool:
	var land: float = _hfx.now + delay
	var near := false
	for i in range(_hv_recent.size() - 1, -1, -1):
		var e: Array = _hv_recent[i]
		if absf(float(e[1]) - land) > HV_SHARE_T * 3.0:
			_hv_recent.remove_at(i)
		elif absf(float(e[1]) - land) < HV_SHARE_T and Vector2(at.x - e[0].x, at.z - e[0].z).length() < HV_SHARE_R:
			near = true
	if not near:
		_hv_recent.append([at, land])  # (only the whole ones: what the next ones share)
	return near and not _hv_share_off


func _heavy_fx(at: Vector3, delay: float) -> void:
	if _hfx == null or delay < 0.0:
		return
	var f = _hfx
	var full := Gore.fx_k >= 0.9
	var low := Gore.fx_k < 0.5
	var shared := _hv_shared(at, delay)
	var dust := Color(0.36, 0.29, 0.21, 0.9)
	var soot := Color(0.07, 0.06, 0.055, 0.95)
	# The flash: white heat, then the sky over it lit for a moment
	f.flash(at + Vector3(0, 60, 0), 260.0, 700.0, 0.35, Color(1.0, 0.96, 0.88, 1.0), delay)
	f.flash(at + Vector3(0, 700, 0), 1500.0, 2800.0, 1.2, Color(1.0, 0.5, 0.22, 0.35), delay + 0.05)
	# The dust surge first (drawn under the fire: one pool draws in the order written): a ring thrown out low and
	# fast, then a wider, slower one, a brown wall that hangs
	var n1 := 10 if full else (6 if not low else 4)
	if shared:
		n1 = n1 / 2
	for k in n1:
		var a := k * TAU / n1 + randf() * 0.4
		var r := randf_range(170.0, 240.0)
		f.smoke(at + Vector3(cos(a) * r, 35.0, sin(a) * r), 120.0, 330.0, randf_range(24.0, 34.0), dust, delay + 0.25)
	if not low and not shared:
		for k in n1:
			var a := (k + 0.5) * TAU / n1 + randf() * 0.4
			var r := randf_range(380.0, 470.0)
			f.smoke(at + Vector3(cos(a) * r, 45.0, sin(a) * r), 150.0, 400.0, randf_range(30.0, 42.0), Color(0.42, 0.35, 0.26, 0.75), delay + 0.9)
	# The column's smoke: soot climbing behind the fire and a dark cap spreading over it, hanging a minute
	var nc := 5 if full else 3
	for k in nc:
		var h := 220.0 + k * 150.0
		f.smoke(at + Vector3(randf_range(-90, 90), h, randf_range(-90, 90)), 200.0 + k * 40.0, 420.0 + k * 90.0, 60.0 + k * 6.0, soot, delay + 1.2 + k * 0.45)
	for k in (3 if full and not shared else 1):
		var a := randf() * TAU
		f.smoke(at + Vector3(cos(a) * 160.0, 1000.0, sin(a) * 160.0), 300.0, 720.0, 80.0, Color(0.1, 0.09, 0.085, 0.9), delay + 3.2 + k * 0.4)
	# The fireball: billows boiling up out of the ground, the hottest first and lowest
	var nf := 7 if full else 4
	for k in nf:
		var a := randf() * TAU
		var r := randf_range(0.0, 110.0)
		f.fireball(at + Vector3(cos(a) * r, 70.0 + k * 35.0, sin(a) * r), 160.0, randf_range(330.0, 430.0), randf_range(3.5, 5.5), 1.0 - 0.06 * k, delay + 0.03 + k * 0.06)
	# The stem: fire climbing, each billow higher, later and cooler, the last of it black
	var ns := 6 if full else 3
	for k in ns:
		var jx := Vector3(randf_range(-80, 80), 0.0, randf_range(-80, 80))
		f.fireball(at + jx + Vector3(0, 240.0 + k * 95.0, 0), 220.0, 360.0 + k * 35.0, 4.5 + k * 0.6, 0.85 - 0.14 * k, delay + 0.4 + k * 0.32)
	# The ground left burning, and the core still glowing through the dust
	f.flash(at + Vector3(0, 40, 0), 200.0, 360.0, 6.0, Color(1.0, 0.42, 0.1, 0.55), delay + 0.3)
	for k in (3 if full and not shared else 1):
		f.flash(at + Vector3(randf_range(-260, 260), 6.0, randf_range(-260, 260)), randf_range(30.0, 45.0), randf_range(55.0, 80.0), randf_range(40.0, 80.0), Color(1.0, 0.4, 0.08, 0.8), delay + 1.0 + k * 0.5)
	# Earth and rock flung up, falling back trailing
	for k in (10 if full else (5 if not low else 2)):
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(60, 160), randf_range(110, 220), sin(a) * randf_range(60, 160))
		f.arc(at + Vector3(0, 30, 0), v, 30.0, randf_range(4.0, 7.0), 28.0, Color(0.95, 0.45, 0.15, 0.8), delay + 0.05)
	_hfx_flashes += 6


## One stick bomb's burst where it lands (drawn only): a flash, a fireball, a dust puff, a couple of clods flung up.
func _stick_blast(at: Vector3, delay: float) -> void:
	if _hfx == null or delay < 0.0 or _hfx_flashes >= STICK_FLASH_CAP:
		return
	_hfx_flashes += 2
	_hfx.flash(at + Vector3(0, 25, 0), 70.0, 210.0, 0.4, Color(1.0, 0.93, 0.8, 1.0), delay)
	_hfx.smoke(at + Vector3(0, 40, 0), 90.0, 230.0, 30.0, Color(0.3, 0.24, 0.18, 0.85), delay + 0.15)  # (dust, under the fire)
	_hfx.fireball(at + Vector3(0, 50, 0), 70.0, 160.0, 2.5, 0.9, delay + 0.03)  # (BLAST v2: a billow, not a flat flash)
	if Gore.fx_k >= 0.9:
		for k in 2:
			var a := randf() * TAU
			_hfx.arc(at + Vector3(0, 10, 0), Vector3(cos(a) * randf_range(30, 80), randf_range(60, 120), sin(a) * randf_range(30, 80)), 30.0,
				randf_range(2.5, 4.0), 16.0, Color(0.95, 0.45, 0.15, 0.8), delay + 0.05)


func _carpet_light(at: Vector3) -> void:
	if _glights.is_empty():
		return
	var ol: OmniLight3D = _glights[_gl_i]
	ol.position = at + Vector3(0, 140, 0)
	ol.omni_range = 1300.0  # (as made: a self-destruct's flare may have had it, _sd_light)
	ol.visible = true
	_gl_t[_gl_i] = LIGHT_T
	_gl_i = (_gl_i + 1) % _glights.size()
	_glow_at = at
	_glow_e = minf(_glow_e + 0.9, 2.2)


func _lights_tick(dt: float) -> void:
	for k in _glights.size():
		if _gl_t[k] <= 0.0:
			continue
		_gl_t[k] = maxf(_gl_t[k] - dt, 0.0)
		var ol: OmniLight3D = _glights[k]
		var f: float = _gl_t[k] / LIGHT_T
		ol.light_energy = 14.0 * f * f
		if _gl_t[k] <= 0.0:
			ol.visible = false
	if _cfx != null and _glow_at != Vector3.INF:
		_glow_e = maxf(_glow_e - dt * 0.55, 0.0)
		_cfx.set_glow(Game.to_render(_glow_at) if Game.has_method("to_render") else _glow_at, 2200.0, _glow_e)
		for bi in range(1, _bench.size()):
			if _bench[bi]["fx"] != null:
				_bench[bi]["fx"].set_glow(Game.to_render(_glow_at) if Game.has_method("to_render") else _glow_at, 2200.0, _glow_e)


## One carpet bomb's blast, laid now to be born at its moment (DefenceFx: no per-frame cost). The payoff (the
## Developer 2026-10-19: "the whole valley being flattened ... dramatic and readable through the haze"): a
## fog-free core flash and fireballs big enough to read at 2-8 km, tall rolling smoke columns and a dust wall that
## hang for a minute and merge across the lanes into a wall marching north (lit from below by the blasts after
## them: the smoke's glow), earth and debris flung up on the near rows; the first bomb of a row also flares the
## haze and the cloud base over it (a sky glow). Per bomb: 3 flashes, 4 smoke, 2-8 streaks (the pools' rings
## hold a whole carpet and the contrails).
## CARPET BLAST v2 (the Developer 2026-11-18, "Yes, carpet too": the heavies' solid fireballs, BLAST v2, on the carpet):
## on PARTICLES FULL each bomb's fireball is opaque billows (DefenceFx.fireball, white-hot cooling to black), boiling up
## and climbing into the column, in their own DefenceFx (_cbfx: the carpet's smoke glows from below, and glowing smoke
## draws a fireball as a flat flash). Its additive fireball flashes then go (billows true). Below FULL: as before.
## 5 billows a bomb, short-lived (3-6 s), laid as the bomb's stick goes (_carpet_tick).
var _cbfx: Node3D


## (at the call) Will this bomb have billows? Makes their DefenceFx.
func _carpet_billows_on(delay: float) -> bool:
	if delay < 0.0 or not _DFX.rich() or _ab_on or OS.get_cmdline_user_args().has("--carpet-billows=off"):  # (off: the bench's before)
		return false
	if _cbfx == null:
		_make_cbfx()
	_cbfx.visible = true
	return true


func _make_cbfx() -> void:
	_cbfx = _DFX.new()
	_cbfx.flash_fog_free = true
	_cbfx.smoke_glow = false
	add_child(_cbfx)


func _carpet_billows(at: Vector3, delay: float) -> void:
	if _cbfx == null or delay < 0.0:
		return
	for k in 3:  # the fireball, the hottest first and lowest
		var a := randf() * TAU
		var r := randf_range(0.0, 80.0)
		_cbfx.fireball(at + Vector3(cos(a) * r, 60.0 + k * 40.0, sin(a) * r), 130.0, randf_range(260.0, 330.0), randf_range(3.2, 4.6), 1.0 - 0.08 * k, delay + 0.03 + k * 0.06)
	for k in 2:  # climbing into the column, cooling
		_cbfx.fireball(at + Vector3(randf_range(-60, 60), 230.0 + k * 100.0, randf_range(-60, 60)), 170.0, 290.0 + k * 30.0, 4.5 + k * 0.8, 0.7 - 0.2 * k, delay + 0.4 + k * 0.35)
	# CARPET v3 (the Developer 2026-11-18: "the bombing scene still has buggy graphics, old overlaid the new"): the smoke
	# solid too, the heavies' textured puffs (this DefenceFx's smoke isn't the glowing soft dot): the dust wall low (the
	# lanes' merge into one wall along the row), soot climbing behind the fire into the column, a dark pall over every
	# third bomb. ~10 a bomb with the billows: a 152-bomb carpet fits DefenceFx.SMOKE (1536).
	var lane := int(at.x * 0.01 + at.z * 0.013)
	_cbfx.smoke(at + Vector3(randf_range(-40, 40), 50.0, randf_range(-40, 40)), 300.0, 680.0, 90.0, Color(0.3, 0.24, 0.18, 0.9), delay + 0.2)
	for k in 4:  # (from the dust up, overlapping: a column standing on the ground, not blobs hung in the sky)
		_cbfx.smoke(at + Vector3(randf_range(-50, 50) * (1 + k * 0.5), 110.0 + k * 125.0, randf_range(-50, 50) * (1 + k * 0.5)), 170.0 + k * 40.0, 360.0 + k * 70.0, 70.0 + k * 6.0, Color(0.08, 0.068, 0.06, 0.95), delay + 0.6 + k * 0.4)
	if lane % 3 == 0:
		_cbfx.smoke(at + Vector3(randf_range(-150, 150), 820.0, randf_range(-150, 150)), 340.0, 760.0, 95.0, Color(0.1, 0.09, 0.085, 0.9), delay + 3.0)


func _carpet_fx(f, q: float, at: Vector3, delay: float, valley := false, first := false, row := 0, lane := 0, billows := false) -> void:
	if delay < 0.0:
		return
	# (v6, 2026-10-19: the v5 look the Developer passed, for less fill. DefenceFx draws each on a disc fitted to the
	# soft dot and drops the invisible fragments; the base slabs go sooner, under the dust wall and the pall that
	# hold on; a far row's two base slabs are one; and the graphics page's PARTICLES thins the lot below FULL.)
	# q: the graphics page's PARTICLES (Gore.fx_k): 1 FULL (as passed), 0.6 REDUCED, 0.35 MINIMAL
	var full := q >= 0.9
	var low := q < 0.5
	var pick := lane + row  # (the thinned lanes alternate from row to row: no gaps lined up the valley)
	var far := _c_safe != Vector3.INF and (at - _c_safe).dot(_c_dir) > FAR_D
	var j := Vector3(randf_range(-60, 60), 0, randf_range(-60, 60))
	f.flash(at + Vector3(0, 80, 0), 300.0, 820.0, 0.55, Color(1.0, 0.95, 0.82, 1.0), delay)  # the core: white heat
	if billows:  # (CARPET BLAST v2: the fireball is the billows; a glow left low in them, lighting the dust)
		f.flash(at + Vector3(0, 50, 0) + j, 160.0, 300.0, 3.5, Color(1.0, 0.42, 0.1, 0.5), delay + 0.2)
	else:
		f.flash(at + Vector3(0, 150, 0) + j, 280.0, 640.0, 2.6, Color(1.0, 0.52, 0.14, 0.95), delay + 0.08)  # the fireball
		if not low:
			f.flash(at + Vector3(0, 260, 0) - j, 200.0, 480.0, 3.4, Color(1.0, 0.36, 0.08, 0.8), delay + 0.35)  # rolling up
	var dark := Color(0.075, 0.06, 0.05, 0.96)
	# (CARPET v3: with billows the column, the dust wall and the pall are solid puffs in _carpet_billows: the soft
	# glowing smoke here read as see-through streaks over the solid fireballs)
	if billows:
		pass
	# The column: a rolling pillar, upright slabs stacked 80-640 m, widening as it climbs, 70-100 s
	elif full:
		for k in 5:
			var hk := 80.0 + k * 140.0
			var life := 85.0 + k * 4.0
			if k < 2:
				if far:
					if k == 0:  # (a far row, 3 km and more past the safe line: its two base slabs as one)
						f.smoke(at + Vector3(randf_range(-75, 75), 140.0, randf_range(-75, 75)), 140.0, 300.0, 74.0, dark, delay + 0.3)
					continue
				life = 70.0 + k * 6.0  # (the base slabs go first: the dust wall and the pall over them hold on)
			f.smoke(at + Vector3(randf_range(-50, 50) * (1 + k), hk, randf_range(-50, 50) * (1 + k)), 110.0 + k * 50.0, 230.0 + k * 95.0, life, dark, delay + 0.3 + k * 0.6)
	elif not low:  # REDUCED: three slabs over the same 0-1150 m
		for k in 3:
			f.smoke(at + Vector3(randf_range(-60, 60) * (1 + k), 120.0 + k * 260.0, randf_range(-60, 60) * (1 + k)), 150.0 + k * 60.0, 330.0 + k * 140.0, 72.0 + k * 13.0, dark, delay + 0.3 + k * 0.9)
	else:  # MINIMAL: two
		for k in 2:
			f.smoke(at + Vector3(randf_range(-70, 70) * (1 + k), 200.0 + k * 400.0, randf_range(-70, 70) * (1 + k)), 220.0 + k * 60.0, 420.0 + k * 190.0, 74.0 + k * 26.0, dark, delay + 0.3 + k * 1.2)
	# The dust wall (merges across the lanes; the smoke stands 1.7x tall: DefenceFx) and the column tops: a dirty
	# pall under the cloud base. Below FULL: fewer, a little bigger.
	if billows:
		pass
	elif not low or pick % 2 == 0:
		var dk := 1.0 if not low else 1.3
		f.smoke(at + Vector3(0, 60, 0), 360.0 * dk, 760.0 * dk, 95.0, Color(0.15, 0.115, 0.085, 0.93), delay + 0.2)
	if billows:
		pass
	elif full or (not low and pick % 3 != 2) or (low and pick % 2 == 1):
		var pk := 1.0 if full else (1.15 if not low else 1.3)
		f.smoke(at + Vector3(randf_range(-150, 150), 780.0, randf_range(-150, 150)), 380.0 * pk, 820.0 * pk, 100.0, Color(0.11, 0.095, 0.085, 0.8), delay + 3.0)
	# The ground burning after it at the base (fog-free flashes, long-lived)
	# (low ragged fires flickering and dying over 50-90 s: burning ground, not glowing domes; two a bomb on FULL)
	var fires := 2 if full else (1 if not low or pick % 2 == 0 else 0)
	if billows:
		fires = 0  # (CARPET v4, the Developer 2026-12-01 "the old explosion FX": the rows of glowing dots along the ground read as the old look under the billows)
	for k in fires:
		var fs := 1.0 if full else 1.15
		f.flash(at + Vector3(randf_range(-200, 200), 4.0, randf_range(-200, 200)), randf_range(22.0, 38.0) * fs, randf_range(40.0, 60.0) * fs, randf_range(50.0, 90.0), Color(1.0, 0.4, 0.08, 0.8), delay + 1.0 + k * 0.7)
	var near := not valley or row < 3
	var arcs := (6 if near else 2) if full else ((4 if near else 1) if not low else (2 if near else pick % 2))
	for k in arcs:  # earth, rock and BETA flung up
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(50, 130), randf_range(80, 170), sin(a) * randf_range(50, 130))
		f.arc(at + Vector3(0, 20, 0), v, 30.0, randf_range(3.5, 6.0), 24.0, Color(0.95, 0.45, 0.15, 0.8), delay + 0.05)
	if first:
		# The sky over the row: the haze and the cloud base flare (one big, faint, fog-free flash high up)
		f.flash(at + Vector3(0, 900, 0), 1800.0, 3400.0, 1.6, Color(1.0, 0.5, 0.22, 0.4), delay + 0.1)


## (--carpet-ab, the bench) the v5 carpet as the Developer passed it (2026-10-19), laid in a second DefenceFx of
## square quads beside the v6 one (_bench).
func _carpet_fx_v5(f, at: Vector3, delay: float, valley := false, first := false, row := 0) -> void:
	if delay < 0.0:
		return
	var j := Vector3(randf_range(-60, 60), 0, randf_range(-60, 60))
	f.flash(at + Vector3(0, 80, 0), 300.0, 820.0, 0.55, Color(1.0, 0.95, 0.82, 1.0), delay)  # the core: white heat
	f.flash(at + Vector3(0, 150, 0) + j, 280.0, 640.0, 2.6, Color(1.0, 0.52, 0.14, 0.95), delay + 0.08)  # the fireball
	f.flash(at + Vector3(0, 260, 0) - j, 200.0, 480.0, 3.4, Color(1.0, 0.36, 0.08, 0.8), delay + 0.35)  # rolling up
	for k in 5:  # the column: a rolling pillar, five upright slabs stacked 80-640 m, widening as it climbs, 85-100 s
		var hk := 80.0 + k * 140.0
		f.smoke(at + Vector3(randf_range(-50, 50) * (1 + k), hk, randf_range(-50, 50) * (1 + k)), 110.0 + k * 50.0, 230.0 + k * 95.0, 85.0 + k * 4.0, Color(0.075, 0.06, 0.05, 0.96), delay + 0.3 + k * 0.6)
	f.smoke(at + Vector3(0, 60, 0), 360.0, 760.0, 95.0, Color(0.15, 0.115, 0.085, 0.93), delay + 0.2)  # the dust wall (merges across the lanes; the smoke stands 1.7x tall: DefenceFx)
	f.smoke(at + Vector3(randf_range(-150, 150), 780.0, randf_range(-150, 150)), 380.0, 820.0, 100.0, Color(0.11, 0.095, 0.085, 0.8), delay + 3.0)  # the column tops: a dirty pall under the cloud base
	# The ground burning after it at the base (fog-free flashes, long-lived)
	# (two low ragged fires a bomb, flickering and dying over 50-90 s: burning ground, not glowing domes; the
	# flash ring holds ~5 a bomb for a whole carpet)
	for k in 2:
		f.flash(at + Vector3(randf_range(-200, 200), 4.0, randf_range(-200, 200)), randf_range(22.0, 38.0), randf_range(40.0, 60.0), randf_range(50.0, 90.0), Color(1.0, 0.4, 0.08, 0.8), delay + 1.0 + k * 0.7)
	var near := not valley or row < 3
	for k in (6 if near else 2):  # earth, rock and BETA flung up
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(50, 130), randf_range(80, 170), sin(a) * randf_range(50, 130))
		f.arc(at + Vector3(0, 20, 0), v, 30.0, randf_range(3.5, 6.0), 24.0, Color(0.95, 0.45, 0.15, 0.8), delay + 0.05)
	if first:
		# The sky over the row: the haze and the cloud base flare (one big, faint, fog-free flash high up)
		f.flash(at + Vector3(0, 900, 0), 1800.0, 3400.0, 1.6, Color(1.0, 0.5, 0.22, 0.4), delay + 0.1)


## THE LOST PACKAGE (LASERJAGD's EXIT "shot down" variants; the Developer 2026-10-19: "bombers delayed /
## shot down, new ones en route, so you have to hold longer than planned"): a flight of LOST_N heavies
## flies in from behind our line toward the wave (over the flight's heads on the way), and LOST_SHORT m
## short of it a Laser-class nobody killed (`site`: a group the hunt missed, or one deep in the BETA's rear)
## lances each in turn: a beam, a burst of fire, and it goes down burning, nose over, rolling, trailing
## fire and smoke, and hits the ground kilometres off with its whole bomb load (a huge fireball, no
## damage: the ground there is the BETA's). It never bombs: `active` is untouched, so the real run (the
## next package, start_multi / start_carpet) is called as ever. All from the seed and the clock: every
## machine flies the same package (the cue runs on each: StorySortie "bombers_lost").
const LOST_N := 3
const LOST_SHORT := 2600.0  # m short of the target the beams find them
const LOST_GAP := 1.7  # s between the beams (one bomber each)
signal package_hit(at: Vector3, first: bool)  # a beam strikes a bomber (the radio, the inset)
signal package_down(at: Vector3)  # a bomber hits the ground
var lost_called := false
var lost_lost := false  # every bomber hit (the package is gone: StorySortie's "package_lost")
var _lost: Array = []  # per bomber: {node, u, a, hit, hit_p, crash, crashed, puff}
var _lost_t := 0.0
var _lost_eta := 0.0  # the HUD's countdown to the first bomb that never falls
var _lost_dir := Vector3(0, 0, -1)
var _lost_s := Vector3.ZERO  # the shot point (the lead's position at its hit)
var _lost_site := Vector3.ZERO
var _lost_alt := 0.0
var _lost_rng := RandomNumberGenerator.new()


## `target`: what the package was going for; `from`: where it comes from (behind our line); `site`: the
## Laser-class's eye; hit_s: s from now the first beam; eta_s: what the HUD counts down (the first bomb).
func start_lost(target: Vector3, from: Vector3, site: Vector3, hit_s: float, eta_show: float, seed: int) -> void:
	if lost_called:
		return
	lost_called = true
	_lost_rng.seed = seed
	_lost_t = 0.0
	_lost_eta = eta_show
	_lost_site = site
	var d := Vector3(target.x - from.x, 0, target.z - from.z)
	_lost_dir = d.normalized() if d.length() > 1.0 else Vector3(0, 0, -1)
	_lost_s = target - _lost_dir * LOST_SHORT
	_lost_s.y = 0.0
	_lost_alt = maxf(Terrain.height(_lost_s.x, _lost_s.z), Terrain.height(target.x, target.z)) + ALT
	for i in LOST_N:
		_lost.append({"node": null, "u": (i - (LOST_N - 1) * 0.5) * 150.0 + _lost_rng.randf_range(-25.0, 25.0), "a": -i * 90.0,
			"hit": hit_s + i * LOST_GAP + _lost_rng.randf_range(-0.3, 0.3), "crash": -1.0, "crashed": false, "puff": 0.0,
			"roll": _lost_rng.randf_range(-1.6, 1.6), "drop": _lost_rng.randf_range(5.0, 7.5), "drag": _lost_rng.randf_range(7.0, 11.0)})


## (the HUD) s to the bomb that never falls, while the package is still flying in; -1 otherwise.
func lost_eta() -> float:
	if not lost_called or lost_lost:
		return -1.0
	return maxf(_lost_eta - _lost_t, 0.0)


## Bomber i's place at time `when` (s since the call): flying in level until its hit, then falling.
func _lost_pos(i: int, when: float) -> Vector3:
	var b: Dictionary = _lost[i]
	var right := Vector3(-_lost_dir.z, 0, _lost_dir.x)
	var hit := float(b["hit"])
	var base := _lost_s + right * float(b["u"]) + _lost_dir * float(b["a"])
	if when <= hit:
		var p := base + _lost_dir * SPEED * (when - hit)
		p.y = _lost_alt + i * 25.0
		return p
	# Hit: the way on bleeds off (drag s), the lift goes (it drops faster and faster).
	var tf := when - hit
	var k := float(b["drag"])
	var p2 := base + _lost_dir * SPEED * k * (1.0 - exp(-tf / k)) + right * float(b["roll"]) * 9.0 * tf
	p2.y = _lost_alt + i * 25.0 - 0.5 * float(b["drop"]) * tf * tf
	return p2


func _lost_tick(dt: float) -> void:
	if not lost_called or _lost.is_empty():
		return
	_lost_t += dt
	var t_now := _lost_t
	var all_hit := true
	for i in _lost.size():
		var b: Dictionary = _lost[i]
		if b["crashed"]:
			continue
		var hit := float(b["hit"])
		if b["node"] == null and t_now >= hit - 46.0:
			var node := _plane()
			add_child(node)
			b["node"] = node
			node.position = _lost_pos(i, t_now)
			node.reset_physics_interpolation()
		var p := _lost_pos(i, t_now)
		if t_now < hit:
			all_hit = false
		elif not b.has("struck"):
			b["struck"] = true
			# The beam: from the Laser-class's eye onto the bomber (drawn and heard on every machine; no
			# Laser-class marked here: StorySortie does that for a real group).
			if Game.lasers != null:
				Game.lasers.beam(_lost_site, p, null, false)
			explosion(p, 1.6, true)
			package_hit.emit(p, i == 0)
		var nd = b["node"]
		if nd != null:
			var v := _lost_pos(i, t_now + 0.1) - p
			(nd as Node3D).position = p
			if v.length() > 0.01:
				var tf := maxf(t_now - hit, 0.0)
				(nd as Node3D).basis = Basis.looking_at(v.normalized(), Vector3.UP) * Basis(Vector3(0, 0, 1), float(b["roll"]) * tf * 0.35)
		if t_now >= hit:
			b["puff"] = float(b["puff"]) - dt
			if float(b["puff"]) <= 0.0:
				b["puff"] = 0.2
				burn_puff(p, 7.0)
			var g := Terrain.height(p.x, p.z)
			if p.y <= g + 4.0:
				b["crashed"] = true
				if nd != null:
					(nd as Node).queue_free()
					b["node"] = null
				var at := Vector3(p.x, g, p.z)
				# The whole bomb load goes up where it comes down: the bombs' own fireball, ring and smoke, no kill.
				_add_fx(_core_mat, at + Vector3(0, 40, 0), 0.6, 220.0, 700.0, 0.0)
				_add_fx(_fire_mat, at + Vector3(0, 90, 0), 2.6, 260.0, 420.0, 40.0)
				_add_fx(_ring_mat, at + Vector3(0, 4.0, 0), 1.4, 60.0, 900.0, 0.0, true)
				for k in 2:
					_add_fx(_smoke_mat, at + Vector3(_lost_rng.randf_range(-80, 80), 120.0 + k * 140.0, _lost_rng.randf_range(-80, 80)), 12.0 + k * 2.0, 260.0, 420.0, 22.0)
				if Game.gore:
					Game.gore.crater(at, 90.0)
				if Game.boom:
					Game.boom.play_explosion("carpet", at)
				package_down.emit(at)
	if all_hit and not lost_lost:
		lost_lost = true


func eta() -> float:
	return maxf(eta_s - t, 0.0) if active else -1.0


## Are bombs coming down on or near p soon (within lead_s of the first detonation, or falling now)?
## The AI wing climbs over a bombing run only then: a flight withdrawing well clear of the target
## stays on the deck (the Developer, 2026-10-10: the wing hovered high and then flew home "looking
## left, upright", because `active` never goes false once the bombers have been called).
func threat_near(p: Vector3, margin := 500.0, lead_s := 25.0) -> bool:
	if not active or _done or eta() > lead_s:
		return false
	for zn in _zones:
		if zn.has("carpet") and float(zn["t0"]) - t > lead_s:
			continue  # (a rank of the front the carpet hasn't come to yet)
		var c: Vector3 = zn["centre"]
		var z: Vector2 = zn["zone"] + Vector2(margin, margin)
		if Vector2((p.x - c.x) / z.x, (p.z - c.z) / z.y).length() < 1.0:
			return true
	return false


## The run is over (the last bomb down and the box swept): `active` stays true for the HUD and the
## missions' "bombers already called" checks.
func is_done() -> bool:
	return _done


## Seconds since the carpet's last bomb landed (-1: no carpet, or still to land). StorySortie's "carpet_done".
func carpet_since() -> float:
	if not active or _carpet.is_empty():
		return -1.0
	var last := 0.0
	for d in _carpet:
		last = maxf(last, float(d["imp_t"]))
	return t - last if t >= last else -1.0


## A finished run cleared away so the bombers can be called again (the FPS / PERFORMANCE debug scenes'
## carpet on a timer: scripts/debug_scenes.gd "carpet"). Every list the run filled is emptied (memory stays
## bounded however many runs); the blasts' own pools and lights are kept and reused. Only once is_done().
func reset() -> void:
	if active and not _done:
		return
	for ln in _lanes + _c_lanes:
		if ln.get("node") != null and is_instance_valid(ln["node"]):
			(ln["node"] as Node).queue_free()
	_lanes.clear()
	_c_lanes.clear()
	_drops.clear()
	_carpet.clear()
	_c_rows.clear()
	_c_down = 0
	_zones.clear()
	_carpet_groups.clear()
	active = false
	_done = false
	t = 0.0
	_last_t = 0.0
	_c_first_imp = INF
	_c_safe = Vector3.INF
	_over_said = false
	valley_rows = 0
	carpet_bombs = 0
	_hfx_flashes = 0
	_hv_recent.clear()
	if has_meta("said_away"):
		remove_meta("said_away")


func in_zone(p: Vector3) -> bool:
	if _behind_safe(p):
		return false  # (the HUD's "climb": not for a pilot the bombs can't hurt)
	for zn in _zones:
		var c: Vector3 = zn["centre"]
		var z: Vector2 = zn["zone"]
		if Vector2((p.x - c.x) / z.x, (p.z - c.z) / z.y).length() < 1.0:
			return true
	return false


## Where lane i's bomber is at time `when` (it releases each bomb CARRY metres short).
func _plane_pos(i: int, when: float) -> Vector3:
	var ln: Dictionary = _lanes[i]
	var zn: Dictionary = _zones[int(ln["zone"])]
	var c: Vector3 = zn["centre"]
	var z := c.z + float(zn["z_max"]) + CARRY - SPEED * (when - (float(zn["t0"]) - FALL_T + float(ln["off"])))
	return Vector3(float(ln["x"]), Terrain.height(c.x, c.z) + ALT + (i % 3) * 25.0, z)


## --prof (windowed): the world view's GPU time a frame while there's a carpet, split before its first bomb
## ("pre") and from it on ("carpet"; with --carpet-ab "carpet v5" / "carpet v6"), the frames round the --at
## shots left out (the picture saves hitch): CARPET GPU <part>: median, p95, peak, the worst frame. Every 10 s
## and at the end.
var _gpu_on := "--prof" in OS.get_cmdline_user_args()
var _gpu: Dictionary = {}  # part -> [Array of GPU ms (an Array: shared, not copied), the worst frame ms]
var _gpu_print := 0.0
var _gpu_skip := 0
var _shot_at := PackedFloat32Array()


func _process(dt: float) -> void:
	if _stick_mat != null:
		_stick_clock += dt
		_stick_mat.set_shader_parameter("t_now", _stick_clock)
	if not _gpu_on or _carpet.is_empty():
		return
	var vp := get_viewport().get_viewport_rid()
	if _gpu.is_empty():
		RenderingServer.viewport_set_measure_render_time(vp, true)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--at="):
				for x in a.substr(5).split(","):
					_shot_at.append(float(x))
		_gpu["pre"] = [[], 0.0]
	var sc := get_tree().current_scene
	var mt = sc.get("mission_t") if sc != null else null
	var now_t: float = float(mt) if mt != null else t
	var near_shot := false
	for st in _shot_at:
		if absf(now_t - st) < 0.7:
			near_shot = true
	if not _bench.is_empty():
		var bi := 0 if near_shot else int(floorf(t / AB_T)) % _bench.size()
		if bi != _bench_i:
			if _bench[_bench_i]["fx"] != null:
				_bench[_bench_i]["fx"].visible = false
			if _bench[bi]["fx"] != null:
				_bench[bi]["fx"].visible = true
			_bench_i = bi
			_gpu_skip = 4  # (the measured time lags a few frames)
	if _gpu_skip > 0:
		_gpu_skip -= 1
	elif not near_shot:
		var part := "pre" if t < _c_first_imp else ("carpet" if _bench.is_empty() else "carpet " + String(_bench[_bench_i]["name"]))
		if not _gpu.has(part):
			_gpu[part] = [[], 0.0]
		(_gpu[part][0] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		_gpu[part][1] = maxf(float(_gpu[part][1]), dt * 1000.0)
	_gpu_print += dt
	if _gpu_print >= 10.0:
		_gpu_print = 0.0
		_gpu_report()


func _gpu_report() -> void:
	for part in _gpu:
		var a := PackedFloat32Array(_gpu[part][0] as Array)
		if a.size() < 10:
			continue
		a.sort()
		LogBatch.out("CARPET GPU %s (t %.0f, PARTICLES %.2f): frames %d  median %.2f  p95 %.2f  peak %.2f ms  worst frame %.1f ms" % [part, t, Gore.fx_k, a.size(),
			a[a.size() / 2], a[int(a.size() * 0.95)], a[a.size() - 1], float(_gpu[part][1])])


func _exit_tree() -> void:
	if _gpu_on and not _gpu.is_empty():
		_gpu_report()


func _physics_process(dt: float) -> void:
	_lost_tick(dt)
	if not active:
		intensity = maxf(intensity - dt * 0.3, 0.0)
		_update_fx(dt)  # self-destructs and wrecks use the same fireballs outside the bombing
		_lights_tick(dt)  # (a self-destruct's flare: _sd_light)
		if _sd_hide_t > 0.0 and _hfx != null and _hfx.now > _sd_hide_t:
			_sd_hide_t = -1.0
			_hfx.visible = false  # (the self-destruct's smoke gone: hidden again till used, as made)
		return
	t += dt
	intensity = maxf(intensity - dt * 0.3, 0.0)
	# Each flight of bombers comes into view well before its first release.
	for i in _lanes.size():
		var ln: Dictionary = _lanes[i]
		if not ln["out"] and t >= float(_zones[int(ln["zone"])]["t0"]) - FALL_T - 14.0:
			ln["out"] = true
			var node := _plane_group()
			node.position = _plane_pos(i, t)
			add_child(node)
			node.reset_physics_interpolation()
			ln["node"] = node
	for i in _lanes.size():
		var node = _lanes[i]["node"]
		if node:
			(node as Node3D).position = _plane_pos(i, t)
			if t > _last_t + 25.0:
				(node as Node).queue_free()
				_lanes[i]["node"] = null
	for d in _drops:
		if d["done"]:
			continue
		var rel := float(d["rel_t"])
		if not d.get("stick", false) and t >= rel - STICK_LEAD:
			d["stick"] = true
			_stick_drop(d, _lanes[int(d["lane"])]["node"], _plane_pos, true)
			_heavy_fx(d["at"], float(d["imp_t"]) - t)
		if t < rel:
			continue
		if not has_meta("said_away"):
			set_meta("said_away", true)
			bombs_away.emit()
		if t >= float(d["imp_t"]):
			d["done"] = true
			_detonate(d["at"])
	_carpet_tick()
	_lights_tick(dt)
	_update_fx(dt)
	# A few seconds after the last blast: sweep the box for anything that wandered clear.
	if not _done and t > _last_t + 3.0:
		_done = true
		if Game.swarm:
			for zn in _zones:
				if zn.has("carpet"):
					continue  # (a rank of the front: its own sweep, below)
				var zz: Vector2 = zn["zone"]
				var n: int = Game.swarm.vaporise(zn["centre"], maxf(zz.x, zz.y) * 1.3)
				if OS.get_cmdline_user_args().has("--prof"):
					LogBatch.out("BOMB sweep t=%.1f vaporised %d" % [t, n])
			if _c_safe != Vector3.INF and not _c_rows.is_empty():
				# The payoff: the whole valley beyond the safe line (every formation out there, whatever group)
				for b in Game.swarm.blobs:
					var g := int(b.get("nest", -1))
					if g >= 0 and not _carpet_groups.has(g) and _beyond_safe(b["pos"]):
						_carpet_groups.append(g)
			if not _carpet_groups.is_empty():
				var spare: Array = []
				if Game.player != null and Game.player.alive:
					spare.append(Game.player.pos)
				for w in Game.wing:
					if w.alive:
						spare.append(w.pos)
				var t0 := Time.get_ticks_usec()
				var n: int = Game.swarm.vaporise_groups(_carpet_groups, spare, SPARE_R)
				carpet_kills += n
				LogBatch.out("BOMB carpet sweep t=%.1f: the rest of the wave gone, %d more (%d by the carpet's bombs; %.2f ms; the dearest blast %.2f ms, %d BETA)" % [t, n, carpet_kills - n, (Time.get_ticks_usec() - t0) / 1000.0,
					carpet_worst_ms, carpet_worst_n])
		finished.emit()


## THE STICK (the Developer on the trailer's bomb run, 2026-10-25: one bomber dropping one bomb "looks like it's doing a
## poo"): every bomber of the lane's formation (the lead and its wingmen) lets go a stick of bombs, STICK_DT s apart,
## centred on the moment the drop's one real bomb goes (its blast at d["imp_t"] is the only one that counts: the stick
## is drawn, nothing else). Each keeps the bomber's way on and falls faster and faster onto the ground under where it
## was let go, nose dropping as it goes (shaders/bomb_stick.gdshader). One MultiMesh ring of the Blender bomb
## (assets/aircraft/bombers.glb), animated on the GPU from its release (written once, never stepped), hidden past
## its LOD range. PARTICLES (Gore.fx_k) sets the stick's length: 8 FULL, 6 REDUCED, 4 MINIMAL.
const STICK_MAX := 1536
const STICK_DT := 0.3  # (0.13 until 2026-11-17: THE STAGGER)
const STICK_LEAD := 1.6  # s before the drop's moment the stick starts going (half of it goes first)
const STICK_SIZE := 1.3  # x the 3 m bomb (it reads from a chase camera 150 m back)
var _stick_mm: MultiMesh
var _stick_mat: ShaderMaterial
var _stick_i := 0
var _stick_clock := 0.0  # (the shader's clock, a frame's; births are laid on it from the run's clock)


func _stick_init() -> void:
	if _stick_mm != null:
		return
	_stick_mat = ShaderMaterial.new()
	_stick_mat.shader = preload("res://shaders/bomb_stick.gdshader")
	_stick_mat.set_shader_parameter("life", FALL_T)
	_stick_mat.set_shader_parameter("size", STICK_SIZE)
	_stick_mm = MultiMesh.new()
	_stick_mm.transform_format = MultiMesh.TRANSFORM_3D
	_stick_mm.use_custom_data = true
	_stick_mm.mesh = _meshes().get("bomb")
	_stick_mm.instance_count = STICK_MAX
	for i in STICK_MAX:
		_stick_mm.set_instance_transform(i, Transform3D())
		_stick_mm.set_instance_custom_data(i, Color(-1.0e6, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _stick_mm
	mmi.material_override = _stick_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-60000, -2000, -60000), Vector3(120000, 8000, 120000))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)


## Drop d's stick from its lane's formation (node: the lead, its wingmen its children; plane_at(lane, when): where the
## lead is then). The real bomb's line (from the lead's bay at rel_t onto d["at"]) sets the way on; each bomb falls
## onto the ground under its own path in FALL_T.
func _stick_drop(d: Dictionary, node, plane_at: Callable, lead_bursts := false) -> void:
	_stick_init()
	var lane := int(d["lane"])
	var a: Vector3 = plane_at.call(lane, float(d["rel_t"])) + Vector3(0, -4, 0)
	var b: Vector3 = d["at"]
	var vh := Vector3(b.x - a.x, 0.0, b.z - a.z) / FALL_T
	var bs := (node as Node3D).basis if node != null and is_instance_valid(node) else Basis()
	var n := 8 if Gore.fx_k >= 0.9 else (6 if Gore.fx_k >= 0.5 else 4)
	var offs: Array = [Vector3.ZERO]
	offs.append_array(WING_OFF)
	for oi in offs.size():
		for k in n:
			var rel := float(d["rel_t"]) + (k - (n - 1) * 0.5) * STICK_DT + oi * 0.21
			var p0: Vector3 = plane_at.call(lane, rel) + bs * (offs[oi] as Vector3) + Vector3(0, -3.5, 0)
			var land := p0 + vh * FALL_T
			var g := Terrain.height(land.x, land.z)
			var i := _stick_i
			_stick_i = (_stick_i + 1) % STICK_MAX
			_stick_mm.set_instance_transform(i, Transform3D(Basis(), p0))
			_stick_mm.set_instance_custom_data(i, Color(_stick_clock + (rel - t), vh.x, vh.z, 2.0 * maxf(p0.y - g, 50.0) / (FALL_T * FALL_T)))
			if oi == 0 and lead_bursts and (Gore.fx_k >= 0.9 or k % 2 == 0):
				_stick_blast(Vector3(land.x, g, land.z), rel + FALL_T - t)  # (THE STAGGER: the lead's stick walks across the herd)


## One huge detonation: a blinding flash, a towering fireball, a shockwave racing out over the
## ground, a smoke column, scorched earth, one deep LOUD boom, and every BETA inside KILL_R gone.
func _detonate(at: Vector3) -> void:
	_add_fx(_core_mat, at + Vector3(0, 80, 0), 0.7, 450.0, 1300.0, 0.0)
	if _hfx == null:  # (no DefenceFx blast laid for it: the billboard fireballs and smoke of before)
		for k in 4:  # (was 6 smaller ones: same fireball, less overdraw)
			var a := k * TAU / 4.0 + randf() * 0.5
			var o := Vector3(cos(a) * 130.0, 70.0 + k * 50.0, sin(a) * 130.0)
			_add_fx(_fire_mat, at + o, 2.3 + k * 0.35, 430.0, 580.0, 40.0)
		_add_fx(_fire_mat, at + Vector3(0, 160, 0), 3.2, 560.0, 620.0, 50.0)
		for k in 3:  # the smoke column: (was 4 puffs living 14-17 s, the worst of the overdraw)
			_add_fx(_smoke_mat, at + Vector3(randf_range(-160, 160), 120.0 + k * 150.0, randf_range(-160, 160)), 10.0 + k, 360.0, 560.0, 26.0 + k * 8.0)
	_add_fx(_ring_mat, at + Vector3(0, 4.0, 0), 1.6, 120.0, KILL_R * 2.6, 0.0, true)
	_add_fx(_ring_mat, at + Vector3(0, 6.0, 0), 2.4, 60.0, KILL_R * 1.6, 0.0, true)
	_carpet_light(at)
	if Game.gore:
		for k in 36:  # scorched ground across the blast
			var a := randf() * TAU
			var r := sqrt(randf()) * KILL_R * 0.8
			Game.gore.crater(at + Vector3(cos(a) * r, 0, sin(a) * r), randf_range(40.0, 90.0))
		Game.gore.dirt(at, 16.0, 10)
	var me = Game.player
	if Game.boom:
		# The boom, the ground rumble and the jolt all arrive at the speed of sound (ExplosionAudio).
		Game.boom.play_explosion("carpet", at)
	if me and not _behind_safe(me.pos):
		if me.alive and Vector2(me.pos.x - at.x, me.pos.z - at.z).length() < PILOT_KILL_R and me.agl < SAFE_AGL:
			me.kill("CARPET BOMBING")
	for w in Game.wing:
		if w is Wingman and w.alive and not _behind_safe(w.pos) and Vector2(w.pos.x - at.x, w.pos.z - at.z).length() < PILOT_KILL_R and w.agl < SAFE_AGL:
			w.take_damage("torso", 999.0, "bomb")
	if Game.swarm:
		var n: int = Game.swarm.vaporise(at, KILL_R)  # every machine runs the same bombs
		if OS.get_cmdline_user_args().has("--prof"):
			LogBatch.out("BOMB t=%.1f at %s vaporised %d" % [t, at.round(), n])
	detonated.emit(at)


## A TSF going up (self-destruct, a lost jump unit, a lasered machine) or a part blown off:
## the bomb's flash, fireball, ring and smoke, scaled down. size ~1 = a self-destruct.
## A burning wreck's trail: one gout of fire and a smoke puff (no sound, no crater).
## A burning building's smoke alone (EvacPressure's fires: their flames are their own): the burn's smoke, a little longer.
func smoke_puff(at: Vector3, size: float) -> void:
	_add_fx(_smoke_mat, at, 4.0, 12.0 * size, 48.0 * size, 3.5 * size)


func burn_puff(at: Vector3, size: float) -> void:
	_add_fx(_fire_mat, at, 0.5, 14.0 * size, 20.0 * size, 4.0 * size)
	_add_fx(_smoke_mat, at + Vector3(0, 2.0, 0), 3.0, 10.0 * size, 40.0 * size, 3.0 * size)


func explosion(at: Vector3, size: float, loud := true) -> void:
	FlightRecorder.note(FlightRecorder.EV_BOOM, at, Vector3(size, 0.0, 0.0))  # (the replays have them)
	_add_fx(_core_mat, at + Vector3(0, 6, 0) * size, 0.45, 40.0 * size, 120.0 * size, 0.0)
	for k in 5:
		var a := k * TAU / 5.0 + randf() * 0.6
		_add_fx(_fire_mat, at + Vector3(cos(a) * 10.0, 6.0 + k * 4.0, sin(a) * 10.0) * size, 1.2 + k * 0.15, 30.0 * size, 50.0 * size, 8.0 * size)
	if size >= 0.5:
		_add_fx(_ring_mat, at + Vector3(0, 2.0, 0), 0.9, 10.0 * size, 160.0 * size, 0.0, true)
	for k in 3:
		_add_fx(_smoke_mat, at + Vector3(randf_range(-8, 8), 10.0 + k * 12.0, randf_range(-8, 8)) * size, 6.0 + k, 30.0 * size, 60.0 * size, 6.0 * size)
	if Game.gore:
		Game.gore.crater(at, 18.0 * size)
		Game.gore.dirt(at, 6.0 * size, int(6 + 8 * size))
	if Game.boom:
		# Sound, rumble and jolt arrive with the shockwave (ExplosionAudio): a self-destruct, a
		# smaller wreck going up (lasered, jump unit lost), or a part blown off.
		Game.boom.play_explosion(("selfdestruct" if size >= 0.9 else "wreck") if loud else "part", at)


## THE SELF-DESTRUCT'S BLAST (list item 55, the Developer 2026-12-21: "can we get a better/bigger boom, maybe a lil mushroom cloud"):
## LastResort.blast's big one (yours, a wingmate's, another human's: the "blast" fx brings it to every machine), in place of
## explosion(at, 1.0). The white flash and the shock rings over the ground as explosion()'s (the pooled billboards); the rest laid at
## once in the heavies' DefenceFx (_hfx: each billow born at its moment, the GPU grows, cools and fades it, no per-frame cost), as
## _heavy_fx's look at a TSF's scale: a fireball boiling up off the ground and climbing into a column, a cap rolling out over the top
## of it, the dust thrown out along the ground in rings racing away (each further ring later), the soot of the column and the cap
## hanging most of a minute, the ground left burning; one of the carpet's ground lights flares. ~65 puffs on PARTICLES FULL, ~35 on
## LOW (a heavy bomb's ~30, three times the size). Its sound: ExplosionAudio "sd" (louder, longer, a late low rumble; each machine's
## cockpit shaken by its distance when the front reaches it).
const SD_TOP := 240.0  # m over the blast: the cap
const SD_LIGHT_R := 700.0
const SD_FX_T := 60.0  # s: the last of its soot gone (the _hfx it turned on hidden again then, outside a bombing)
var _sd_hide_t := -1.0  # (_hfx's clock)


func self_destruct(at: Vector3) -> void:
	FlightRecorder.note(FlightRecorder.EV_BOOM, at, Vector3(1.0, 0.0, 0.0))  # (the replays have it, as explosion()'s)
	var mine := _hfx == null or not _hfx.visible or _sd_hide_t > 0.0  # (the bombers' own when they've shown it: left to them)
	_ensure_fx()
	var f = _hfx
	if mine:
		_sd_hide_t = maxf(_sd_hide_t, float(f.now) + SD_FX_T)
	var full := Gore.fx_k >= 0.9
	var low := Gore.fx_k < 0.5
	var g := Terrain.height(at.x, at.z)
	var gr := Vector3(at.x, g, at.z)  # (the ground under it: blown in the air, the dust only if it's close over the ground)
	var soot := Color(0.075, 0.065, 0.06, 0.92)
	# The flash: white heat, and the sky over it lit for a moment
	_add_fx(_core_mat, at + Vector3(0, 10, 0), 0.55, 60.0, 260.0, 0.0)
	f.flash(at + Vector3(0, 20, 0), 80.0, 260.0, 0.35, Color(1.0, 0.96, 0.88, 1.0))
	f.flash(at + Vector3(0, 160, 0), 500.0, 1100.0, 1.0, Color(1.0, 0.5, 0.22, 0.3), 0.05)
	_sd_light(at)
	if at.y - g < 60.0:
		# The shock over the ground: two rings racing out, and the dust thrown up behind them, ring by ring (the surge going out
		# at ~300 m/s), a brown wall that hangs. (Drawn first: one pool draws in the order written, the fire over it.)
		_add_fx(_ring_mat, gr + Vector3(0, 2.0, 0), 1.2, 30.0, 620.0, 0.0, true)
		_add_fx(_ring_mat, gr + Vector3(0, 3.0, 0), 2.2, 20.0, 340.0, 0.0, true)
		var dust := Color(0.38, 0.31, 0.23, 0.88)
		# [radius m, delay s, size at birth, at death, life s]
		var rings := [[55.0, 0.12, 26.0, 70.0, 7.0], [120.0, 0.36, 34.0, 95.0, 10.0], [195.0, 0.66, 42.0, 120.0, 13.0]]
		for ri in (2 if low else 3):
			var rg: Array = rings[ri]
			var nr := 8 if full else (6 if not low else 5)
			for k in nr:
				var a := (k + 0.5 * ri) * TAU / nr + randf() * 0.3
				var r := float(rg[0]) * randf_range(0.9, 1.1)
				f.smoke(gr + Vector3(cos(a) * r, 14.0 + ri * 4.0, sin(a) * r), float(rg[2]), float(rg[3]), float(rg[4]) * randf_range(0.85, 1.15), dust, float(rg[1]))
	# The column's soot, climbing behind the fire and hanging
	for k in (4 if full else 2):
		f.smoke(at + Vector3(randf_range(-12, 12), 70.0 + k * 50.0, randf_range(-12, 12)), 45.0, 95.0 + k * 10.0, 32.0 + k * 5.0, soot, 0.9 + k * 0.35)
	# The cap's soot: rolled out over the top of the column, then curling down at its rim; it hangs longest
	var nc := 8 if full else 5
	for k in nc:
		var a := k * TAU / nc + randf() * 0.4
		var r := randf_range(55.0, 70.0)
		f.smoke(at + Vector3(cos(a) * r, SD_TOP - 5.0, sin(a) * r), 50.0, 120.0, randf_range(40.0, 50.0), soot, 2.4 + randf() * 0.3)
	if full:
		for k in 6:
			var a := (k + 0.5) * TAU / 6.0 + randf() * 0.4
			var r := randf_range(95.0, 115.0)
			f.smoke(at + Vector3(cos(a) * r, SD_TOP - 30.0, sin(a) * r), 55.0, 115.0, randf_range(36.0, 46.0), Color(0.1, 0.09, 0.085, 0.85), 3.4 + randf() * 0.4)
	f.smoke(at + Vector3(0, SD_TOP + 15.0, 0), 70.0, 150.0, 50.0, soot, 2.2)
	# The fireball: billows boiling up off the ground, the hottest first and lowest
	var nf := 6 if full else 3
	for k in nf:
		var a := randf() * TAU
		var r := randf_range(0.0, 30.0)
		f.fireball(at + Vector3(cos(a) * r, 18.0 + k * 10.0, sin(a) * r), 40.0, randf_range(95.0, 120.0), randf_range(2.6, 3.4), 1.0 - 0.05 * k, 0.02 + k * 0.04)
	# The stem: fire climbing, each billow higher, later and cooler, the top of it already sooty
	var ns := 7 if full else 4
	for k in ns:
		var u := float(k) / float(ns - 1)
		f.fireball(at + Vector3(randf_range(-10, 10), lerpf(60.0, SD_TOP - 30.0, u), randf_range(-10, 10)), 40.0, 70.0 + u * 20.0, 3.2 + u * 1.6, 0.95 - 0.5 * u, 0.25 + u * 1.5)
	# The head of the column bursting out into the cap, glowing on its underside as it rolls out
	var nh := 6 if full else 4
	for k in nh:
		var a := k * TAU / nh + randf() * 0.5
		var r := randf_range(25.0, 45.0)
		f.fireball(at + Vector3(cos(a) * r, SD_TOP - 15.0, sin(a) * r), 45.0, randf_range(90.0, 110.0), randf_range(3.4, 4.2), 0.6, 1.75 + randf() * 0.25)
	f.fireball(at + Vector3(0, SD_TOP, 0), 60.0, 130.0, 4.4, 0.7, 1.7)
	f.flash(at + Vector3(0, SD_TOP - 30.0, 0), 80.0, 170.0, 2.6, Color(1.0, 0.45, 0.15, 0.5), 1.8)
	# The ground left burning, the core glowing through the dust
	f.flash(at + Vector3(0, 12, 0), 60.0, 110.0, 6.0, Color(1.0, 0.42, 0.1, 0.55), 0.3)
	if full:
		for k in 3:
			f.flash(gr + Vector3(randf_range(-60, 60), 4.0, randf_range(-60, 60)), randf_range(12.0, 18.0), randf_range(24.0, 34.0), randf_range(14.0, 24.0),
				Color(1.0, 0.4, 0.08, 0.8), 0.8 + k * 0.4)
	# Burning pieces flung out, falling back trailing
	for k in (10 if full else (5 if not low else 3)):
		var a := randf() * TAU
		var v := Vector3(cos(a) * randf_range(30, 90), randf_range(60, 130), sin(a) * randf_range(30, 90))
		f.arc(at + Vector3(0, 10, 0), v, 30.0, randf_range(3.0, 5.0), 16.0, Color(0.95, 0.45, 0.15, 0.8), 0.05)
	if Game.gore:
		Game.gore.crater(at, 26.0)
		Game.gore.dirt(at, 8.0, 14)
	if Game.boom:
		Game.boom.play_explosion("sd", at)


## One of the ground lights (the carpet's, _make_lights) flaring over a self-destruct, SD_LIGHT_R round.
func _sd_light(at: Vector3) -> void:
	if _glights.is_empty():
		return
	var ol: OmniLight3D = _glights[_gl_i]
	ol.position = at + Vector3(0, 60, 0)
	ol.omni_range = SD_LIGHT_R
	ol.visible = true
	_gl_t[_gl_i] = LIGHT_T
	_gl_i = (_gl_i + 1) % _glights.size()


## A shockwave ring racing out over the ground (ShellImpact: the heavy shells' and rockets'): from s0 to s1 m across
## over `life` s, fading. One of the pooled flat rings.
func ring(at: Vector3, s0: float, s1: float, life: float) -> void:
	_add_fx(_ring_mat, at, life, s0, s1 - s0, 0.0, true)


func _add_fx(mat: Material, at: Vector3, life: float, size: float, grow: float, rise := 0.0, flat := false) -> void:
	if _fx.size() > MAX_FX:
		return
	var pool = _pools.get(mat)
	if pool == null:
		return
	var slot: int = pool.take(Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	if slot < 0:
		return
	pool.mm.set_instance_color(slot, Color(1, 1, 1, 1))
	_fx.append({"pool": pool, "slot": slot, "at": at, "life": life, "max": life, "size": size, "grow": grow, "rise": rise,
		"add": (mat as StandardMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD})


func _update_fx(dt: float) -> void:
	var n := _fx.size()
	var i := 0
	while i < n:
		var f: Dictionary = _fx[i]
		f["life"] = float(f["life"]) - dt
		var slot: int = f["slot"]
		if float(f["life"]) <= 0.0:
			f["pool"].put(slot)
			n -= 1
			_fx[i] = _fx[n]  # swap-remove
			_fx.resize(n)
			continue
		var k := 1.0 - float(f["life"]) / float(f["max"])
		var at: Vector3 = f["at"]
		at.y += float(f["rise"]) * dt * (1.0 - k * 0.6)
		f["at"] = at
		var mm: MultiMesh = f["pool"].mm
		mm.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * (float(f["size"]) + float(f["grow"]) * (1.0 - (1.0 - k) * (1.0 - k)))), at))
		mm.set_instance_color(slot, Color(1, 1, 1, 1.0 - k if f["add"] else 1.0 - k * k))
		i += 1


## A big four-engined bomber (tools/blender/bombers.py -> assets/aircraft/bombers.glb, v2 2026-10-25; v1 was built
## here with a SurfaceTool): the lofted fuselage with its glazed nose and tail, tapered wings with four nacelles,
## spinners and props, the fin and tailplanes, roundels and the fin flash, the bomb bay open; vertex-coloured, the
## props' surface detail over it (scripts/prop_detail.gd). Its far LOD past LOD_D; the four exhaust glows unshaded.
const BOMBERS_GLB := "res://assets/aircraft/bombers.glb"
const LOD_D := 2500.0
## The formation (the Developer, 2026-10-25: "multiple bombers in formation"): each lane's lead flies with two wingmen
## in a vic (local frame: x right, y up, +z behind), cosmetic: the drops, the timing and the kills are the lead's.
const WING_OFF := [Vector3(-78.0, -10.0, 52.0), Vector3(78.0, 12.0, 64.0)]
static var _glb := {}
static var _glow_mat: StandardMaterial3D


static func _meshes() -> Dictionary:
	if _glb.is_empty():
		var ps := load(BOMBERS_GLB) as PackedScene
		if ps == null:
			push_error("Bombing: %s missing (tools/blender/bombers.py builds it)" % BOMBERS_GLB)
			return _glb
		var root := ps.instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			_glb[String(n.name)] = (n as MeshInstance3D).mesh
		root.free()
	return _glb


static func _body_mat() -> Material:
	return PropDetail.vc("aircraft", 8.0, false, 900.0)


## One bomber: nose toward -Z (flying north over the herd unless turned).
func _plane() -> Node3D:
	var m := _meshes()
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.albedo_color = Color(1.0, 0.6, 0.3)
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = m.get("bomber")
	body.material_override = _body_mat()
	body.visibility_range_end = LOD_D
	body.visibility_range_end_margin = 150.0
	n.add_child(body)
	var far := MeshInstance3D.new()
	far.mesh = m.get("bomber_far")
	far.material_override = _body_mat()
	far.visibility_range_begin = LOD_D
	far.visibility_range_begin_margin = 150.0
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(far)
	var glow := MeshInstance3D.new()
	glow.mesh = m.get("bomber_glow")
	glow.material_override = _glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = LOD_D
	n.add_child(glow)
	return n


## A lane's formation: the lead (this node) and its wingmen (children at WING_OFF, meta "wingman").
func _plane_group() -> Node3D:
	var lead := _plane()
	for o in WING_OFF:
		var w := _plane()
		w.position = o
		w.set_meta("wingman", true)
		lead.add_child(w)
	return lead


## The meshes and materials a bombing run draws, for the mission's shader warm-up (Warmup.add).
func warm_items() -> Array:
	var m := _meshes()
	_plane().free()  # (makes the glow material)
	_stick_init()
	return [[m.get("bomber"), _body_mat()], [m.get("bomber_far"), _body_mat()], [m.get("bomber_glow"), _glow_mat], [m.get("bomb"), _stick_mat]]
