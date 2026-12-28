extends Node3D
## The front, alive in the background (LASERJAGD; the Developer, 2026-10-10: "more background battle
## noises and stuff going on, e.g. artillery firing, rocket trucks, static machine gun emplacements").
## Purely cosmetic and cheap: no nodes per effect, no gameplay load, no network traffic.
##   * the corps' other batteries firing (muzzle flashes along the gun lines behind the front, their
##     booms arriving late with distance), the shells landing on the BETA's broad front kilometres out;
##   * rocket trucks ripple-firing salvos (the rockets climbing out on smoke trails), the salvo landing
##     along the wave a while later;
##   * machine-gun posts and bunkers along the line (the line's own trench, extended either side of
##     the defences the flight can see up close) hosing tracers out into the wave, mortars, flares;
##   * the army net (scripts/army_net.gd) faint under the radio, more often the worse the day.
## Every effect is one instance in DefenceFx's GPU-animated ring buffers (born now or in the future:
## nothing is stepped per frame); the batteries' and rocket trucks' shells land as ShellImpact's heavy blasts (LOD'd:
## kilometres off, a flash, the fireball, the column and the skirt) and their firing is heard as artillery firing
## (ExplosionAudio "gun_fire" / "rocket_fire", 2026-10-25); each boom one quiet "distant" voice of ExplosionAudio (only into a
## quiet pool). What fires and how often follows the sortie's roll ("front_life" from SortieGen:
## the artillery pick and the front pick): no artillery is a quieter, more desperate front (mortars,
## the guns on the line, flares, and the net); after the bombing run it dies down to mopping up.
## Every machine runs its own from the roll's seed (the same guns at the same places: cosmetic, so
## the moments needn't match). Only what's within VIEW_R of the camera is drawn, HEAR_R heard.
## (No class_name: preloaded by StorySortie.)

const DefenceFx := preload("res://scripts/defence_fx.gd")
const FrontFlights := preload("res://scripts/front_flights.gd")  # (the other flights fighting far off: spec "flights")
const VIEW_R := 14000.0
const HEAR_R := 14000.0  # (= VIEW_R: every blast drawn is heard, a far one as a late low rumble; 9 km left the far ones silent, note #9)
const EXTEND := 3200.0  # m the line's posts run on past the trench's ends
const POST_EVERY := 260.0

var fx: Node3D
var m  # main.gd
var story  # Story
var spec: Dictionary
var _rng := RandomNumberGenerator.new()
var _fwd := Vector3(0, 0, -1)  # toward the enemy
var _right := Vector3(1, 0, 0)
var _mid := Vector3.ZERO
var _posts: Array = []  # [pos, next t, kind ("mg" | "mortar")]
var _guns: Array = []  # batteries: [centre, next t, guns]
var _mlrs: Array = []  # rocket trucks: [centre, next t]
var _flare_t := 0.0
var _impact_rows: Array = []  # [centre, half span] where the wave stands (the broad front's ranks)
var _t := 0.0
var _rate := 1.0  # 1 the fight; after the bombing run, mopping up
var _arty_k := 1.0  # spec "arty_k": x the batteries' and rocket trucks' rate of fire
var _net: ArmyNet = null
var flights = null  # the other flights far off (scripts/front_flights.gd), when the spec has "flights"
var _net_t := 20.0
var _desperate := false
var _engaged := false
var _sounds := 0  # (diagnostic)
var _shots := 0
var _log := false
var _stat_t := 10.0
var _line_act_max := 0
var _frontcam_on :="--frontcam" in OS.get_cmdline_user_args()
var _stream_win: Vector2 = (func() -> Vector2:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--streamcam="):
			var q := a.substr(12).split("-")
			return Vector2(float(q[0]), float(q[1]) if q.size() > 1 else 9999.0)
	return Vector2.ZERO).call()
## --frontcam-at=<back>,<up>[,<side>] (trailer v5): the front view's eye that far back from the safe point (default
## 2200 m) and that high (300 m), side m to the right: closer and lower, the carpet's pillars fill the frame.
var _fc_at: Vector3 = (func() -> Vector3:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frontcam-at="):
			var q := a.substr(14).split(",")
			return Vector3(float(q[0]), float(q[1]) if q.size() > 1 else 300.0, float(q[2]) if q.size() > 2 else 0.0)
	return Vector3(2200.0, 300.0, 0.0)).call()
## Story Mission 2 drives it from the story (scripts/story_front.gd): off till the probe's contact, the
## shells walked onto wherever the BETA are (set_impact), and its own army net (spec "net": false here).
var on := true


func setup(p_story, p_spec: Dictionary, wave_line: Dictionary) -> void:
	story = p_story
	m = story.m
	spec = p_spec
	_log = "--frontlog" in OS.get_cmdline_user_args() or "--prof" in OS.get_cmdline_user_args() or Game.automated()
	_rng.seed = int(spec.get("seed", 0)) * 7919 + 17
	if _frontcam_on:
		process_priority = 1100  # (after main.gd has placed the chase camera)
	fx = DefenceFx.new()
	add_child(fx)
	var arty := String(spec.get("arty", "none"))
	var fp := String(spec.get("front_pick", "quiet"))
	_desperate = arty == "none"
	_engaged = fp in ["engaged", "hit"]
	var fd = spec.get("front_dir", [0, -1])
	_fwd = Vector3(float(fd[0]), 0, float(fd[1])).normalized()
	_right = Vector3(-_fwd.z, 0, _fwd.x)
	var line: Array = spec.get("line", [])
	var pts := PackedVector2Array()
	for q in line:
		if q is Array and (q as Array).size() >= 2:
			pts.append(Vector2(float(q[0]), float(q[1])))
	if pts.size() < 2:
		var c = spec.get("c", [0, 0])
		pts = PackedVector2Array([Vector2(float(c[0]), float(c[1])) - Vector2(_right.x, _right.z) * 1500.0,
			Vector2(float(c[0]), float(c[1])) + Vector2(_right.x, _right.z) * 1500.0])
	var a := Vector3(pts[0].x, 0, pts[0].y)
	var b := Vector3(pts[pts.size() - 1].x, 0, pts[pts.size() - 1].y)
	_mid = (a + b) * 0.5
	# The posts: along the trench and on past its ends (other companies' sectors), a little behind it.
	var run: Array = [a - (b - a).normalized() * EXTEND]
	for p in pts:
		run.append(Vector3(p.x, 0, p.y))
	run.append(b + (b - a).normalized() * EXTEND)
	for i in run.size() - 1:
		var p0: Vector3 = run[i]
		var p1: Vector3 = run[i + 1]
		var n := maxi(1, int(p0.distance_to(p1) / POST_EVERY))
		for k in n:
			var p := p0.lerp(p1, (k + _rng.randf()) / n) - _fwd * _rng.randf_range(10.0, 60.0)
			var kind := "mortar" if _rng.randf() < (0.22 if _desperate else 0.12) else "mg"
			_posts.append([p, _rng.randf_range(0.0, 8.0), kind])
	# The batteries: the corps' guns behind the line (other sectors', or this one's between fire
	# missions), and the rocket trucks. None with no artillery today: only the line's own weapons.
	# (spec "batteries" / "rocket_sites": how many, for a story that wants a heavier day, e.g. Story
	# Mission 2's corps artillery (the Developer, 2026-10-11: more artillery); "arty_k": x how often they fire)
	_arty_k = float(spec.get("arty_k", 1.0))
	if not _desperate:
		var nb := int(spec.get("batteries", 4 if arty == "conventional" else 5))
		for i in nb:
			var lat := lerpf(-6500.0, 6500.0, (i + 0.5) / nb) + _rng.randf_range(-600.0, 600.0)
			var back := _rng.randf_range(4200.0, 7500.0)
			_guns.append([_mid + _right * lat - _fwd * back, _rng.randf_range(1.0, 6.0), 4 + _rng.randi() % 3])
		var nr := int(spec.get("rocket_sites", 2))
		for i in nr:
			var lat := (-1.0 if i % 2 == 0 else 1.0) * _rng.randf_range(2200.0, 4200.0) * (1.0 + 0.35 * float(i >> 1))
			_mlrs.append([_mid + _right * lat - _fwd * _rng.randf_range(2800.0, 4200.0), _rng.randf_range(12.0, 40.0)])
	# Where the shells land: the wave's broad front (its ranks), else a band 2-5 km out.
	var wl: Dictionary = wave_line
	for rk in wl.get("ranks", []):
		var c = rk["c"]
		_impact_rows.append([Vector3(float(c[0]), 0, float(c[1])), float(wl.get("half_w", 2600.0))])
	for q in spec.get("impact", []):  # ([x, z, half span]: where the shells land, given)
		_impact_rows.append([Vector3(float(q[0]), 0, float(q[1])), float(q[2])])
	if _impact_rows.is_empty():
		_impact_rows.append([_mid + _fwd * 3500.0, 4000.0])
	_flare_t = _rng.randf_range(4.0, 10.0)
	# The army net: the line's companies, faint under the radio while the flight's near the line.
	# (its context: the sortie's "net_ctx", else the zone's: a beach landing, a Hive)
	var pool := ArmyNet.pool_for(["an_"], spec.get("net_ctx", ArmyNet.ctx_of_zone(Terrain.zone)))
	if not pool.is_empty() and m.radio != null and bool(spec.get("net", true)):
		_net = ArmyNet.new(m.radio, pool)
		add_child(_net)
	# The other flights far off: wings of TSFs fighting their own sectors, the odd one lased down (scripts/front_flights.gd).
	# (--front-flights=<file.json>: tests: that "flights" block where the sortie has none yet)
	var fspec = spec.get("flights")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--front-flights=") and not (fspec is Dictionary):
			fspec = JSON.parse_string(FileAccess.get_file_as_string(arg.substr(16)))
	if fspec is Dictionary and not ("--no-flights" in OS.get_cmdline_user_args()):
		flights = FrontFlights.new()
		add_child(flights)
		flights.setup(self, fspec)
	if _log:
		LogBatch.out("FRONT life: arty %s, front %s: %d posts, %d batteries, %d rocket sites, %d wave rows%s" % [arty, fp, _posts.size(), _guns.size(), _mlrs.size(),
			_impact_rows.size(), " (desperate: no guns)" if _desperate else ""])


## The bombing run has done its work: the front dies down (mopping up).
func wind_down() -> void:
	_rate = 0.3
	if flights != null:
		flights.wind_down()
	if _log:
		LogBatch.out("FRONT life %.1f: the wave's gone: mopping up" % _t)


func _cam() -> Vector3:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position
	return Game.player.pos if Game.player != null else _mid


## --frontcam (captures, with --chase): the camera up behind the line looking out over the wave's
## front (the ranks, the shells landing, the carpet), panning slowly along it.
func _frontcam() -> void:
	var cc = m.get("chase_cam")
	if cc == null:
		return
	m.set("cam_hold", true)
	if not bool(m.get("chase")) and m.has_method("_toggle_chase") and _t > 0.3:
		m._toggle_chase()  # (the world camera: the one this places)
	# (--streamcam=a-b: from a to b s of mission time, close behind and below one of the carpet's bombers,
	# the stream filling the frame (it read as specks from the ground); the front view the rest of the time)
	var b = Game.bombing
	if _stream_win.x < _stream_win.y and m.mission_t >= _stream_win.x and m.mission_t < _stream_win.y and b != null and not b._c_lanes.is_empty():
		var ln: Dictionary = b._c_lanes[mini(b._c_lanes.size() / 2, b._c_lanes.size() - 1)]
		var nd = ln["node"]
		if nd != null:
			var bp: Vector3 = (nd as Node3D).position
			var fly: Vector3 = b._c_dir * b._c_sg
			var side := Vector3(-fly.z, 0, fly.x)
			var eye := bp - fly * 150.0 - Vector3(0, 40, 0) + side * 55.0
			_cam_put(cc, eye, bp + fly * 120.0, "the stream")
			return
	# The front view (the payoff): from the safe side, south of the extraction point, up the valley at the
	# carpet as it walks north (where its bombs are landing now, else the next row due), 300 m up.
	var eye2: Vector3
	var look: Vector3
	var safe = (m.get("mission_data") as Dictionary).get("wave_line", {}).get("safe", null) if m.get("mission_data") is Dictionary else null
	if safe is Array and b != null and not b._carpet.is_empty():
		var sp := Vector3(float(safe[0]), 0, float(safe[1]))
		eye2 = sp - _fwd * _fc_at.x + _right * _fc_at.z
		var c := Vector3.ZERO
		var n := 0
		var nxt := Vector3.INF
		var nxt_t := INF
		for d in b._carpet:
			var dt_imp: float = float(d["imp_t"]) - b.t
			if dt_imp > -3.0 and dt_imp < 3.0:
				c += d["at"]
				n += 1
			elif dt_imp >= 3.0 and dt_imp < nxt_t:
				nxt_t = dt_imp
				nxt = d["at"]
		if n > 0:
			_cam_front = c / n
		elif nxt != Vector3.INF and _cam_front == Vector3.INF:
			_cam_front = nxt
		if _cam_front == Vector3.INF:
			_cam_front = sp + _fwd * 1500.0
		look = Vector3(eye2.x, 0, eye2.z).lerp(Vector3(_cam_front.x, 0, _cam_front.z), 1.0)
		# (keep the valley's axis: the look drifts along the carpet's front, not off to a flank)
		look += _right * (sp - look).dot(_right) * 0.6
	else:
		eye2 = _mid - _fwd * 900.0
		var tgt: Vector3 = _impact_rows[0][0]
		for row in _impact_rows:  # (the nearest rank: the one in front)
			if (row[0] as Vector3).distance_to(_mid) < tgt.distance_to(_mid):
				tgt = row[0]
		look = tgt + _right * sin(_t * 0.07) * 1600.0
	eye2.y = Terrain.height(eye2.x, eye2.z) + _fc_at.y
	look.y = Terrain.height(look.x, look.z) + 120.0 * clampf(_fc_at.y / 300.0, 0.4, 1.0)
	_cam_put(cc, eye2, look, "the front")


var _cam_front := Vector3.INF
var _cam_log_t := 0.0


## The capture camera at eye looking at `at` (world space; the camera lives in render space: the floating origin).
func _cam_put(cc, eye: Vector3, at: Vector3, what: String) -> void:
	(cc as Camera3D).global_transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), Game.to_render(eye))
	(cc as Camera3D).far = maxf((cc as Camera3D).far, 30000.0)
	if m.mission_t >= _cam_log_t:
		_cam_log_t = m.mission_t + 2.0
		var dv := at - eye
		LogBatch.out("FRONTCAM %.1f %s: eye (%.0f, %.0f, %.0f) looking %s (heading %.0f deg, %.0f m off)" % [m.mission_t, what, eye.x, eye.y, eye.z,
			"NORTH" if dv.z < -absf(dv.x) else ("SOUTH" if dv.z > absf(dv.x) else ("EAST" if dv.x > 0.0 else "WEST")), fposmod(rad_to_deg(atan2(dv.x, -dv.z)), 360.0), Vector2(dv.x, dv.z).length()])


## Where the shells land from now on: [[centre, half span], ...] (the story's BETA as they move).
func set_impact(rows: Array) -> void:
	if not rows.is_empty():
		_impact_rows = rows


func _process(dt: float) -> void:
	if not on:  # (off on a quiet patrol: the story turns it on at contact)
		return
	if _log and Game.swarm != null:
		_stat_t -= dt
		if _stat_t <= 0.0:
			_stat_t = 10.0
			var ls: Array = Game.swarm.line_stats()
			_line_act_max = maxi(_line_act_max, int(ls[1]))
			LogBatch.out("FRONT %.0f the broad front's flanks: %d standing, %d broken off hunting now (most so far %d), %d dead; %s" % [m.mission_t, int(ls[0]) - int(ls[1]),
				int(ls[1]), _line_act_max, int(ls[2]), stats()])
	var t0 := Time.get_ticks_usec() if _log else 0
	_tick(dt)
	if _log:
		var us := Time.get_ticks_usec() - t0
		_pf_us += us
		_pf_n += 1
		_pf_worst = maxi(_pf_worst, us)


var _pf_us := 0  # (--frontlog / --prof) this machine's cost: total us, frames, the worst frame us
var _pf_n := 0
var _pf_worst := 0


func _tick(dt: float) -> void:
	_t += dt
	if _frontcam_on:
		_frontcam()
	var cam := _cam()
	var mult := _rate * (1.6 if _engaged else 1.0)
	# The line's posts: only the ones near enough to see (each due in turn).
	for p in _posts:
		p[1] = float(p[1]) - dt * mult
		if float(p[1]) > 0.0:
			continue
		var at: Vector3 = p[0]
		var d := Vector2(at.x - cam.x, at.z - cam.z).length()
		if String(p[2]) == "mg":
			p[1] = _rng.randf_range(2.5, 7.0) * (0.7 if _desperate else 1.0)
			if d < VIEW_R * 0.6:
				_mg(at)
		else:
			p[1] = _rng.randf_range(6.0, 14.0)
			if d < VIEW_R * 0.7:
				_mortar(at, d)
	for g in _guns:
		g[1] = float(g[1]) - dt * _rate * _arty_k
		if float(g[1]) <= 0.0:
			g[1] = _rng.randf_range(3.0, 7.0)
			var c: Vector3 = g[0]
			if Vector2(c.x - cam.x, c.z - cam.z).length() < VIEW_R:
				_salvo(c, int(g[2]))
	for r in _mlrs:
		r[1] = float(r[1]) - dt * _rate * _arty_k
		if float(r[1]) <= 0.0:
			r[1] = _rng.randf_range(40.0, 75.0)
			var c: Vector3 = r[0]
			if Vector2(c.x - cam.x, c.z - cam.z).length() < VIEW_R:
				_ripple(c)
	_flare_t -= dt * mult
	if _flare_t <= 0.0:
		_flare_t = _rng.randf_range(5.0, 11.0) * (0.7 if _desperate else 1.0)
		_flare(cam)
	# The net: a transmission now and then while the flight's within reach of the line's radios.
	if _net != null:
		_net_t -= dt
		if _net_t <= 0.0:
			_net_t = _rng.randf_range(18.0, 40.0) * (0.6 if _desperate or _engaged else 1.0) / maxf(_rate, 0.3)
			if Vector2(cam.x - _mid.x, cam.z - _mid.z).length() < 7000.0:
				_net.poke()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, Terrain.height(p.x, p.z), p.z)


func _boom(at: Vector3, delay: float, kind := "distant") -> void:
	# (a quiet distant boom, arriving with the sound; the delay is the flight time before it lands)
	if Game.boom == null or Game.player == null:
		return
	if at.distance_to(Game.player.pos) > HEAR_R:
		return
	_sounds += 1
	Game.boom.play_explosion(kind, at, delay)  # (queued in ExplosionAudio: no timer per boom)


## A burst from a machine-gun post: 4-8 tracers out over the wire into the wave's side.
func _mg(at: Vector3) -> void:
	var g := _ground(at) + Vector3(0, 2.5, 0)
	var aim := g + _fwd * _rng.randf_range(500.0, 1300.0) + _right * _rng.randf_range(-250.0, 250.0)
	aim = _ground(aim) + Vector3(0, _rng.randf_range(1.0, 6.0), 0)
	var n := 4 + _rng.randi() % 5
	var col := Color(1.0, 0.55, 0.22, 1.0)
	for k in n:
		var j := Vector3(_rng.randf_range(-12, 12), _rng.randf_range(-3, 4), _rng.randf_range(-12, 12))
		fx.tracer(g, aim + j, 850.0, 28.0, col, k * 0.09)
	fx.flash(g + _fwd * 1.5, 1.2, 2.0, 0.08, Color(1.0, 0.8, 0.4, 0.9))
	_shots += n


## A mortar round: a short lob out in front of the line, a small burst where it lands.
func _mortar(at: Vector3, d: float) -> void:
	var g := _ground(at)
	var to := _ground(g + _fwd * _rng.randf_range(700.0, 1600.0) + _right * _rng.randf_range(-200.0, 200.0))
	var tof := _rng.randf_range(9.0, 14.0)
	var gr := 9.8
	var vel := (to - g) / tof + Vector3(0, 0.5 * gr * tof, 0)
	fx.flash(g + Vector3(0, 2, 0), 3.0, 6.0, 0.12, Color(1.0, 0.75, 0.4, 1.0))
	fx.smoke(g + Vector3(0, 2, 0), 3.0, 9.0, 2.5, Color(0.6, 0.58, 0.55, 0.5))
	fx.arc(g + Vector3(0, 2, 0), vel, gr, tof, 6.0, Color(1.0, 0.6, 0.3, 0.35))
	fx.explosion(to, 9.0, tof)
	_boom(to, tof)
	_shots += 1


## A battery's salvo: muzzle flashes and smoke along the gun line; the shells land on the wave's
## front a while later (a big flash, smoke and thrown dirt; one boom).
func _salvo(c: Vector3, guns: int) -> void:
	var g0 := _ground(c)
	for i in guns:
		var gp := _ground(c + _right * (i - guns * 0.5) * 45.0 + _fwd * _rng.randf_range(-15, 15)) + Vector3(0, 3, 0)
		var dl := i * _rng.randf_range(0.05, 0.3)
		fx.flash(gp + _fwd * 6.0, 10.0, 26.0, 0.18, Color(1.0, 0.78, 0.45, 1.0), dl)
		fx.smoke(gp + _fwd * 10.0, 10.0, 34.0, 6.0, Color(0.55, 0.53, 0.5, 0.55), dl)
	_boom(g0, 0.0, "gun_fire")  # (the battery firing: a deep report, late by the distance)
	var tof := _rng.randf_range(16.0, 28.0)
	var cam := _cam()
	for i in guns:
		var hit := _wave_point(c)
		if hit == Vector3.INF:
			break
		ShellImpact.blast(fx, hit, _rng.randf_range(16.0, 22.0), tof + i * _rng.randf_range(0.1, 0.5), 1.0, cam)
	var any := _wave_point(c)
	if any != Vector3.INF:
		_boom(any, tof)
	_shots += guns


## A rocket truck's ripple: a dozen rockets climbing out a third of a second apart on smoke trails,
## the salvo walking along the wave's front a while later.
func _ripple(c: Vector3) -> void:
	var g := _ground(c) + Vector3(0, 3, 0)
	var n := 12
	var aim := _wave_point(c)
	if aim == Vector3.INF:
		return
	var dir := (aim - g)
	dir.y = 0.0
	dir = dir.normalized()
	for i in n:
		var dl := i * 0.32
		var v := (dir * 210.0 + Vector3(0, 230.0, 0)) + Vector3(_rng.randf_range(-8, 8), _rng.randf_range(-6, 6), _rng.randf_range(-8, 8))
		fx.arc(g, v, 9.8, 6.0, 40.0, Color(1.0, 0.7, 0.35, 1.0), dl)
		fx.flash(g, 6.0, 14.0, 0.25, Color(1.0, 0.8, 0.5, 1.0), dl)
		for k in 6:  # the smoke trail along the climb (born as the rocket passes)
			var tt := 0.6 + k * 0.9
			var p := g + v * tt - Vector3(0, 0.5 * 9.8 * tt * tt, 0)
			fx.smoke(p, 6.0, 26.0, 7.0, Color(0.72, 0.7, 0.68, 0.45), dl + tt)
	_boom(g, 0.0, "rocket_fire")  # (the ripple going up: the rockets' roar, late by the distance)
	var tof := _rng.randf_range(22.0, 30.0)
	var along := _right * _rng.randf_range(-1.0, 1.0)
	var cam := _cam()
	for i in n:
		var hit := aim + along * (i - n * 0.5) * 40.0 + Vector3(_rng.randf_range(-30, 30), 0, _rng.randf_range(-30, 30))
		ShellImpact.blast(fx, _ground(hit), _rng.randf_range(12.0, 16.0), tof + i * 0.3, 1.0, cam)
		if i % 4 == 3:
			_boom(_ground(hit), tof + i * 0.3)  # (the salvo walking along the wave, heard as it walks)
	_boom(aim, tof)
	_shots += n


## An illumination flare over no-man's-land: a bright point hanging in the overcast, smoke over it.
func _flare(cam: Vector3) -> void:
	var lat := clampf((cam - _mid).dot(_right), -6000.0, 6000.0) + _rng.randf_range(-3000.0, 3000.0)
	var p := _ground(_mid + _right * lat + _fwd * _rng.randf_range(400.0, 2200.0))
	if Vector2(p.x - cam.x, p.z - cam.z).length() > VIEW_R:
		return
	var h := p + Vector3(0, _rng.randf_range(260.0, 420.0), 0)
	var col := Color(1.0, 0.95, 0.8, 1.0) if _rng.randf() < 0.75 else Color(1.0, 0.35, 0.25, 1.0)
	for k in 6:  # (sinking slowly: a chain of points born one after another, lower each time)
		fx.flash(h - Vector3(0, k * 22.0, 0), 9.0, 7.0, 2.6, col, k * 2.2)
	fx.smoke(h + Vector3(0, 8, 0), 6.0, 30.0, 14.0, Color(0.75, 0.74, 0.72, 0.35))


## A point on the wave's front for a shell from `from`: one of the ranks, along its span (well clear
## of the camera: no surprise flashes in the pilot's face). INF: none.
func _wave_point(from: Vector3) -> Vector3:
	var cam := _cam()
	for tries in 4:
		var row: Array = _impact_rows[_rng.randi() % _impact_rows.size()]
		var c: Vector3 = row[0]
		var hw := float(row[1])
		var u := _rng.randf_range(-hw, hw)
		var p := c + _right * u + _fwd * _rng.randf_range(-120.0, 160.0)
		if Vector2(p.x - cam.x, p.z - cam.z).length() < 900.0:
			continue
		return _ground(p)
	return Vector3.INF


func stats() -> String:
	var out := "shots %d, booms %d, %.3f ms a frame (worst %.2f ms)" % [_shots, _sounds, _pf_us / 1000.0 / maxf(_pf_n, 1), _pf_worst / 1000.0]
	_pf_us = 0
	_pf_n = 0
	_pf_worst = 0
	return out
