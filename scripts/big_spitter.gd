class_name BigSpitter
extends BigCreature
## THE SPITTER: a big BETA that fights from range (0.7.12, the Developer 2026-12-23: "a ranged beta of some kind, maybe it spits a
## projectile, or has a long range tentacle whip like fort class"). Both, each on its own switch: a mod keeps either or both.
## It walks on six legs, keeps between range_min and range_max of whoever it's after and turns to face them (the pilots, human
## or AI). Model: tools/blender/big_spitter.py (body, sac, one leg's two halves, the whip), moved from here: no rig.
##   SPIT  the throat's sac fills (spit_wind_s: it swells and glows, the pilot it's after gets the brackets and the tone), then
##         spit_count globs, each lobbed at where its target will be if it holds its course. A glob is slow (spit_speed): turn,
##         stop or jump after it leaves and it lands behind you. It bursts on the ground, a building or a TSF: spit_dmg at the
##         middle, less out to spit_radius.
##   WHIP  someone inside whip_range and not behind it: the tail rears over them (whip_wind_s, STRIKE IMMINENT as the Fort-class's),
##         then lashes out. It follows a TSF across its line at TRACK_V, no faster: outrun that, or get a building between.
##         It strikes one part: a limb (the machine judders) or the torso (knocked down or thrown).
## The throat's sac is its weak spot (sac_k), the hide sheds rounds (hide_k).
## Online: the host decides; a guest's copy flies the same globs from the same numbers, and bursts them on the host's word.

const MOD_NUMS := {
	"hp": [50, 50000, 3000], "size": [0.4, 3.0, 1.0], "speed": [0, 40, 7], "turn": [5, 180, 35],  # (m/s, deg/s)
	"cut_dmg": [0.0, 5000.0, 150.0], "hide_k": [0.0, 5.0, 0.5], "sac_k": [0.0, 10.0, 2.0],
	"range_min": [0, 1000, 90], "range_max": [20, 1500, 240],
	"spit": [0, 1, 1], "spit_range": [30, 1500, 420], "spit_speed": [20, 300, 75], "spit_dmg": [0, 300, 32], "spit_radius": [3, 60, 14],
	"spit_wind_s": [0.3, 10, 1.6], "spit_cd_s": [0.5, 60, 6.0], "spit_count": [1, 6, 1],
	"whip": [0, 1, 1], "whip_range": [15, 200, 80], "whip_dmg": [0, 300, 28], "whip_wind_s": [0.3, 10, 1.3], "whip_cd_s": [0.5, 60, 5.0],
}
const GLOBS_MAX := 24  # in flight at once, every spitter's together
const VOLLEY_GAP := 0.4  # s between a volley's globs
const LEAD_V := 110.0  # m/s: the most of a target's speed it leads by
const GLOB_R := 1.3
const HULL_R := 5.0  # m round a TSF's torso: a glob bursts on it
const TRACK_V := 62.0  # m/s the whip's aim follows across its line (the Fort-class's stinger: 72)
const WHIP_HIT_R := 7.5  # m from the aim to the torso
const WHIP_ARC := 2.3  # rad each side of its heading
const LASH_T := 0.18
const LASH_HOLD := 0.3
const BACK_T := 0.8
const TORSO_P := 0.35  # the chance the whip goes into the torso
const STATES := ["walk", "fill", "spit", "rear", "lash", "back"]
# the model (big_spitter.py; metres at size 1, front -Z)
const THIGH := 8.0
const SHIN := 11.5
const LEG_Z := [-3.8, 1.2, 6.2]
const HIP := Vector2(4.8, 9.6)  # out, up
const FOOT_X := 12.5
const STEP := 3.0  # m a foot trails before it's lifted
const STEP_T := 0.32
const MOUTH := Vector3(0, 12.8, -11.5)
const SAC_AT := Vector3(0, 10.6, -6.4)
const TAIL := Vector3(0, 14.6, 7.8)
const TAIL_REST := Vector3(0, 23.0, -5.0)
const FAR := 1400.0  # m from the camera: the legs aren't stepped

static var globs_live := 0
static var _glob_mesh: SphereMesh

var state := "walk"
var st := 0.0
var target: Object = null
var target_slot := -1  # (a guest's copy: who the host's is after)
var size := 1.0
var _spit_cd := 2.0
var _whip_cd := 1.0
var _pick_t := 0.0
var _arc_ok := true
var _to_spit := 0
var _globs: Array = []  # {id, a, b, dur, peak, t, slot, node, drip}
var _next_glob := 0
var _bursts: Array = []  # [id, where]: the last few, for the guests
var _seen_burst := -1
var aim_pt := Vector3.ZERO
var tip := Vector3.ZERO
var _tip_from := Vector3.ZERO
var _t := 0.0
var _hurt := 0.0
var _dead_t := 0.0
var _vel := Vector3.ZERO
var _last_pos := Vector3.INF
var _npos := Vector3.INF  # (a guest's: the host's word, eased to)
var _nyaw := 0.0
var _parts: Array = []
var _parts_f := -1
# the model
var _rig: Node3D
var _hull: Node3D
var _sac: MeshInstance3D
var _legs: Array = []  # [thigh, shin, hip (rig), the foot's rest (rig), group]
var _feet: Array = []  # [where (world), from, to, step 0..1 (1: down)]
var _tail: MeshInstance3D
var _tail_mat: ShaderMaterial
var _hide_mat: ShaderMaterial
var _shin_mat: ShaderMaterial  # (the hide with mud up from the foot)
var _sac_mat: ShaderMaterial
var _tone: AudioStreamPlayer
var _log := "--biglog" in OS.get_cmdline_user_args()


static func mod_make(main, d: Dictionary, at: Vector3, face_yaw: float, id: int) -> Node3D:
	var s := BigSpitter.new()
	s.setup(main, d, at, face_yaw, id)
	s.size = float(d["size"])
	return s


func _ready() -> void:
	var inst: Node = (load("res://assets/beta/spitter/spitter.glb") as PackedScene).instantiate()
	var mesh := {}
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mesh[String(mi.name)] = mi.mesh
	inst.free()
	_hide_mat = _flesh(0.0)
	_shin_mat = _flesh(0.0)
	_shin_mat.set_shader_parameter("foot", 11.5)
	_sac_mat = _flesh(1.0)
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * size
	add_child(_rig)
	_hull = _piece(mesh["body"], _hide_mat, _rig)
	_sac = _piece(mesh["sac"], _sac_mat, _hull)
	_sac.position = SAC_AT
	for i in LEG_Z.size():
		for sd in [-1.0, 1.0]:
			_legs.append([_piece(mesh["thigh"], _hide_mat, _rig), _piece(mesh["shin"], _shin_mat, _rig),
				Vector3(sd * HIP.x, HIP.y, LEG_Z[i]), Vector3(sd * FOOT_X, 0.0, LEG_Z[i] * 1.5 - 0.6), (i + (1 if sd > 0.0 else 0)) % 2])
			var f := _foot_home(_legs.size() - 1)
			_feet.append([f, f, f, 1.0])
	# the whip: in the world's space, its shader bends it (as the Fort-class's cord)
	_tail_mat = ShaderMaterial.new()
	_tail_mat.shader = load("res://shaders/fort_tentacle.gdshader")
	_tail_mat.set_shader_parameter("seg", FortClass.TENT_LEN / float(FortClass.JOINTS - 1))
	_tail_mat.set_shader_parameter("rest_len", FortClass.TENT_LEN)
	_tail_mat.set_shader_parameter("sting_from", FortClass.STING_FROM)
	_tail = _piece(mesh["tentacle"], _tail_mat, m.world_root)
	_tail.extra_cull_margin = 16384.0
	_tail.visible = _on("whip")
	tip = _xf() * (TAIL_REST * size)


func _exit_tree() -> void:
	super()
	for g in _globs:
		if is_instance_valid(g["node"]):
			g["node"].queue_free()
	globs_live = maxi(globs_live - _globs.size(), 0)
	_globs = []
	if is_instance_valid(_tail):
		_tail.queue_free()


func _flesh(sac: float) -> ShaderMaterial:
	var mt := ShaderMaterial.new()
	mt.shader = load("res://shaders/big_spitter.gdshader")
	mt.set_shader_parameter("sac", sac)
	if def.get("tint") is Color:
		var c: Color = (def["tint"] as Color).srgb_to_linear()
		mt.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	return mt


static func _piece(mesh: Mesh, mat: Material, under: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	under.add_child(mi)
	return mi


func _n(k: String) -> float:
	return float(def[k])


func _on(k: String) -> bool:
	return float(def[k]) >= 0.5


func _xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func _at(local: Vector3) -> Vector3:
	return _xf() * (local * size)


## How full the sac is, 0..1.
func _fill() -> float:
	match state:
		"fill":
			return smoothstep(0.0, 1.0, st / _n("spit_wind_s"))
		"spit":
			return 1.0 - clampf(st / (VOLLEY_GAP * _n("spit_count")), 0.0, 1.0)
	return 0.0


func solid() -> bool:
	return not dead


func parts() -> Array:
	var fr := Engine.get_process_frames()
	if fr != _parts_f or _parts.is_empty():
		_parts_f = fr
		var h := _n("hide_k")
		_parts = [[_at(Vector3(0, 10.0, -1.0)), 5.2 * size, h, "body"], [_at(Vector3(0, 9.8, 5.5)), 5.0 * size, h, "rear"],
			[_at(Vector3(0, 13.2, -7.8)), 3.4 * size, h, "head"], [_at(Vector3(0, 7.5, -7.0)), 3.5 * size * (1.0 + 0.3 * _fill()), _n("sac_k"), "sac"]]
	return _parts


# --- who it's after ---
## A machine it can go for or hurt: a human pilot (this machine's or a guest's) or one of the wing's AI, in its TSF.
func _can_take(who: Object) -> bool:
	if who == null or not is_instance_valid(who) or not bool(who.get("alive")) or who.get("phase") != "mech":
		return false
	if who is Wingman:
		return (who as Wingman).held_by == null and not (who as Wingman).hostile
	return who is PilotMech or (who is RemotePilot and Net.is_human(int(who.get("slot"))))


func _prey() -> Array:
	var out: Array = []
	for h in humans() + Game.wing:
		if not h in out and _can_take(h):
			out.append(h)
	return out


## The nearest one on its feet mostly, now and then any in range: not always the same pilot.
func _pick() -> void:
	var near: Object = null
	var nd := INF
	var some: Array = []
	for h in _prey():
		if bool(h.get("downed")):
			continue
		var d := pos.distance_to(h.get("pos"))
		if d < nd:
			nd = d
			near = h
		if d < maxf(_n("range_max"), _n("spit_range")):
			some.append(h)
	target = some[randi() % some.size()] if some.size() > 1 and randf() < 0.35 else near


func _slot_of(who: Object) -> int:
	return int(who.get("slot")) if who != null and is_instance_valid(who) else -1


func _go(s: String) -> void:
	state = s
	st = 0.0
	match s:
		"fill":
			_snd("fort_groan", 4.0, pos, 1.5)
			_snd("flesh_squelch", 4.0, pos, 0.7)
			_warn()
		"rear":
			_tip_from = tip
			_snd("fort_groan", 3.0, pos, 1.9)
			_warn()
		"lash":
			_tip_from = tip
			_snd("fort_strike", 5.0, pos, 1.25)
		"back":
			_tip_from = tip


# --- the host's: its fight ---
func _run(dt: float) -> void:
	st += dt
	_spit_cd -= dt
	_whip_cd -= dt
	_pick_t -= dt
	if state == "walk" and (_pick_t <= 0.0 or not _can_take(target)):
		_pick_t = 4.0
		_pick()
		_arc_ok = target != null and (not _on("spit") or _arc_clear(_lob(target, 0.0)))
	if not _can_take(target):
		target = null
	target_slot = _slot_of(target)
	match state:
		"walk":
			_walk(dt)
			_choose()
		"fill":
			_face(dt)
			if target == null:
				_spit_cd = 1.0
				_go("walk")
			elif st >= _n("spit_wind_s"):
				_to_spit = int(_n("spit_count"))
				_go("spit")
		"spit":
			_face(dt)
			var n := int(_n("spit_count"))
			if _to_spit > 0 and st >= VOLLEY_GAP * (n - _to_spit) and target != null:
				_spit(5.0 * (n - _to_spit))
				_to_spit -= 1
			if st >= VOLLEY_GAP * n + 0.2:
				_spit_cd = _n("spit_cd_s")
				_go("walk")
		"rear":
			_face(dt)
			_whip_aim(dt)
			if target == null or not _in_whip(target, 1.2):
				_whip_cd = _n("whip_cd_s") * 0.4  # (got away before the blow)
				_go("back")
			elif st >= _n("whip_wind_s"):
				_go("lash")
		"lash":
			var was := st - dt
			if was < LASH_T:
				_whip_aim(dt)
				if st >= LASH_T:
					_whip_land()
			if st >= LASH_T + LASH_HOLD:
				_whip_cd = _n("whip_cd_s")
				_go("back")
		"back":
			_face(dt)
			if st >= BACK_T:
				_go("walk")


## A whip for anyone in its reach first, else a spit at its target.
func _choose() -> void:
	if _on("whip") and _whip_cd <= 0.0:
		var who: Object = null
		for h in _prey():
			if not bool(h.get("downed")) and _in_whip(h) and (who == null or h == target):
				who = h
		if who != null:
			target = who
			target_slot = _slot_of(who)
			aim_pt = FortClass.torso_of(who)
			_go("rear")
			return
	if _on("spit") and _spit_cd <= 0.0 and target != null:
		var d := pos.distance_to(target.get("pos"))
		if d <= _n("spit_range") and d > 12.0 * size and _bearing() < 0.5:
			_arc_ok = _arc_clear(_lob(target, 0.0))
			if _arc_ok:
				_go("fill")
			else:
				_spit_cd = 1.0  # (a hill or a building in the way: closer, then look again)


func _bearing() -> float:
	var to: Vector3 = target.get("pos") - pos
	return absf(angle_difference(yaw, atan2(-to.x, -to.z)))


func _face(dt: float) -> void:
	if target == null:
		return
	var to: Vector3 = target.get("pos") - pos
	yaw = rotate_toward(yaw, atan2(-to.x, -to.z), deg_to_rad(_n("turn")) * dt)


func _walk(dt: float) -> void:
	if target == null:
		return
	_face(dt)
	var to: Vector3 = target.get("pos") - pos
	to.y = 0.0
	var near := _n("range_min")
	var far := maxf(_n("range_max"), near + 5.0)
	if not _on("spit") and _on("whip"):  # (only a whip to fight with: in to where it reaches)
		far = minf(far, _n("whip_range") * 0.75)
		near = minf(near, far * 0.5)
	var v := 0.0
	if to.length() > far or not _arc_ok:
		v = _n("speed") if _bearing() < 0.9 else 0.0
	elif to.length() < near:
		v = -_n("speed") * 0.7
	if v == 0.0:
		return
	var np := pos + Basis(Vector3.UP, yaw) * Vector3.FORWARD * v * dt
	if Terrain.water_depth(np.x, np.z) > 3.0 * size:
		return
	np.y = Terrain.height(np.x, np.z)
	if np.y - pos.y > absf(v) * dt * 1.6 + 0.02:
		return  # (too steep to climb)
	pos = np


# --- the spit ---
## A lob at who: [from, to, seconds, the arc's height]. off: m it may be out by.
func _lob(who: Object, off: float) -> Array:
	var a := _at(MOUTH)
	var p: Vector3 = FortClass.torso_of(who) if float(who.get("agl")) > 6.0 else (who.get("pos") as Vector3) + Vector3.UP
	var v: Vector3 = who.get("vel")
	v = (Vector3(v.x, clampf(v.y, -20.0, 20.0) if float(who.get("agl")) > 6.0 else 0.0, v.z)).limit_length(LEAD_V)
	var b := p
	var dur := 0.0
	for i in 3:
		dur = clampf(a.distance_to(b) / _n("spit_speed"), 0.4, 8.0)
		b = p + v * dur
	b += Vector3(randf_range(-off, off), 0.0, randf_range(-off, off))
	b.y = maxf(b.y, Terrain.height(b.x, b.z))
	return [a, b, dur, a.distance_to(b) * 0.2]


static func _on_arc(a: Vector3, b: Vector3, peak: float, s: float) -> Vector3:
	return a.lerp(b, s) + Vector3.UP * 4.0 * peak * s * (1.0 - s)  # (past 1 it goes on down)


func _arc_clear(l: Array) -> bool:
	var was: Vector3 = l[0]
	for i in range(1, 10):
		var q := _on_arc(l[0], l[1], l[3], i / 10.0)
		if q.y < Terrain.height(q.x, q.z) or not _building(was, q).is_empty():
			return false
		was = q
	return true


static func _building(a: Vector3, b: Vector3) -> Array:
	if Game.props == null or (Game.props.hive_spire == null and minf(a.y, b.y) > Terrain.height(b.x, b.z) + Props.tallest):
		return []
	return Game.props.trace_building(a, b)


func _spit(off: float) -> void:
	if globs_live >= GLOBS_MAX:
		return
	var l := _lob(target, off)
	_next_glob += 1
	_glob_add(_next_glob, l[0], l[1], l[2], l[3], 0.0, target_slot)
	if _log:
		LogBatch.out("SPITTER #%d SPIT %d at %s: %.0f m, lands in %.1f s" % [net_id, _next_glob, _who(target), (l[0] as Vector3).distance_to(l[1]), l[2]])


func _glob_add(id: int, a: Vector3, b: Vector3, dur: float, peak: float, t: float, slot: int) -> void:
	if _glob_mesh == null:
		_glob_mesh = SphereMesh.new()
		_glob_mesh.radius = GLOB_R
		_glob_mesh.height = GLOB_R * 2.0
		_glob_mesh.radial_segments = 10
		_glob_mesh.rings = 6
		var mt := StandardMaterial3D.new()
		mt.albedo_color = Color(0.72, 0.78, 0.2)
		mt.roughness = 0.15
		mt.emission_enabled = true
		mt.emission = Color(0.55, 0.7, 0.1)
		mt.emission_energy_multiplier = 0.9
		_glob_mesh.material = mt
	var n := MeshInstance3D.new()
	n.mesh = _glob_mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.scale = Vector3.ONE * sqrt(size)
	m.world_root.add_child(n)
	n.position = _on_arc(a, b, peak, t / dur)
	_globs.append({"id": id, "a": a, "b": b, "dur": dur, "peak": peak, "t": t, "slot": slot, "node": n, "drip": 0.0})
	globs_live += 1
	_snd("acid_spray", 4.0, a, 0.8)
	_snd("beta_squelch", 5.0, a, 0.6)
	if Game.gore:
		Game.gore.mist(a, 3.0, Color(0.6, 0.65, 0.15))


func _globs_tick(dt: float) -> void:
	for i in range(_globs.size() - 1, -1, -1):
		var g: Dictionary = _globs[i]
		var n: MeshInstance3D = g["node"]
		var was := n.position
		g["t"] = float(g["t"]) + dt
		var now := _on_arc(g["a"], g["b"], g["peak"], float(g["t"]) / float(g["dur"]))
		var way := now - was
		n.position = now
		if way.length() > 0.05 and absf(way.normalized().y) < 0.99:
			n.basis = Basis.looking_at(way).scaled_local(Vector3(0.85, 0.85, 1.5) * sqrt(size))  # (drawn out along its flight)
		g["drip"] = float(g["drip"]) - dt
		if float(g["drip"]) <= 0.0 and Game.gore:
			g["drip"] = 0.06
			Game.gore.drop(now, way / maxf(dt, 0.001) * 0.3, randf_range(0.6, 1.1), 0.7, Color(0.62, 0.7, 0.18, 0.7), 1.5, 0.6, 0.0, Terrain.height(now.x, now.z), 1.0, 0.0, 1.0)
		if puppet:
			n.visible = now.y > Terrain.height(now.x, now.z) - 1.0
			if float(g["t"]) > float(g["dur"]) * 3.0 + 2.0:
				_glob_end(i)  # (its burst never came)
			continue
		var at := Vector3.INF
		var on: Object = null
		var b := _building(was, now)
		if not b.is_empty():
			at = b[1]
		for h in _prey():
			var q := Geometry3D.get_closest_point_to_segment(FortClass.torso_of(h), was, now)
			if q.distance_to(FortClass.torso_of(h)) < HULL_R + GLOB_R and (at == Vector3.INF or was.distance_to(q) < was.distance_to(at)):
				at = q
				on = h
		if at == Vector3.INF and now.y <= Terrain.height(now.x, now.z):
			at = Vector3(now.x, Terrain.height(now.x, now.z), now.z)
		if at == Vector3.INF and float(g["t"]) > float(g["dur"]) * 4.0:
			at = now
		if at != Vector3.INF:
			_glob_end(i)
			_bursts.append([g["id"], at])
			if _bursts.size() > 8:
				_bursts.pop_front()
			_burst_fx(at)
			_burst(at, on, int(g["id"]), "a TSF" if on != null else ("a building" if not b.is_empty() else "the ground"))


func _glob_end(i: int) -> void:
	_globs[i]["node"].queue_free()
	_globs.remove_at(i)
	globs_live = maxi(globs_live - 1, 0)


func _burst_fx(at: Vector3) -> void:
	_snd("gore", 5.0, at, 0.8)
	_snd("acid_sizzle", 5.0, at, 1.0)
	if Game.gore == null:
		return
	var gh := Terrain.height(at.x, at.z)
	for i in 26:
		var a := randf() * TAU
		var v := Vector3(cos(a), randf_range(0.5, 1.6), sin(a)) * randf_range(6.0, 15.0)
		Game.gore.drop(at + Vector3.UP, v, randf_range(0.8, 2.2), randf_range(0.7, 1.4), Color(0.66, 0.74, 0.18, 0.85), 0.8, 0.5, 0.0, gh, 1.0, 0.0, 1.0)
	Game.gore.mist(at + Vector3.UP * 2.0, 5.0, Color(0.55, 0.62, 0.15))
	if at.y < gh + 3.0:
		Game.gore.crater(at, 5.0)


## The host's: what a burst does. on: the machine it hit square (all of it), the rest by how far off they are.
func _burst(at: Vector3, on: Object, id: int, what: String) -> void:
	var r := _n("spit_radius")
	var near := INF
	for h in _prey():
		var p: Vector3 = h.get("pos")
		var d := 0.0 if h == on else maxf(at.distance_to(Geometry3D.get_closest_point_to_segment(at, p, p + Vector3.UP * 15.0)) - 2.5, 0.0)
		near = minf(near, d)
		if d >= r:
			continue
		var low := at.y < p.y + 6.0
		var part: String = (["l_leg", "r_leg"] if low else ["torso", "torso", "l_arm", "r_arm"]).pick_random()
		var away := p - at
		away.y = 0.0
		_strike(h, ["glob", part, _n("spit_dmg") * (1.0 - 0.7 * d / r), away.normalized()])
	if _log:
		LogBatch.out("SPITTER #%d GLOB %d bursts on %s: %s" % [net_id, id, what, "nobody about" if near == INF else ("%s, nearest %.0f m off" % ["HIT" if near < r else "MISS", near])])


## The globs' landing spots, and the tail's reach to keep out of, for the AI wing.
func hazards(out: Array) -> void:
	for g in _globs:
		var b: Vector3 = g["b"]
		out.append([b, _n("spit_radius"), maxf(float(g["dur"]) - float(g["t"]), 0.0), b.y + _n("spit_radius") + 3.0, false])
	if not dead and awake and _on("whip"):
		out.append([pos, _n("whip_range") + 6.0, 0.0, pos.y + _n("whip_range"), true])


func aims_at(who: Object) -> bool:
	return not dead and (state == "rear" or (state == "lash" and st < LASH_T)) and is_same(target, who)


func stand_off() -> Vector2:
	return Vector2(_n("whip_range") + 25.0 if _on("whip") else 0.0, INF)


# --- the whip ---
func _in_whip(who: Object, k := 1.0) -> bool:
	var at := FortClass.torso_of(who)
	var to := at - pos
	return at.distance_to(_at(TAIL)) <= _n("whip_range") * k and absf(angle_difference(yaw, atan2(-to.x, -to.z))) < WHIP_ARC


## The aim onto its target: along the whip's line at once, across it no faster than TRACK_V.
func _whip_aim(dt: float) -> void:
	if target == null:
		return
	var to := FortClass.torso_of(target)
	var los := (to - _at(TAIL)).normalized()
	var d := to - aim_pt
	var along := los * d.dot(los)
	aim_pt += along + (d - along).limit_length(TRACK_V * dt)


func _whip_land() -> void:
	var from := _at(TAIL)
	var b := _building(from, aim_pt)
	if not b.is_empty():
		aim_pt = b[1]  # (it cracks into the wall)
	var gh := Terrain.height(aim_pt.x, aim_pt.z)
	aim_pt.y = maxf(aim_pt.y, gh)
	var who: Object = null
	var wd := WHIP_HIT_R
	var off := INF
	for h in _prey():
		var d := FortClass.torso_of(h).distance_to(aim_pt)
		off = minf(off, d)
		if d < wd and b.is_empty():
			wd = d
			who = h
	if who != null:
		var away: Vector3 = who.get("pos") - pos
		away.y = 0.0
		var part := "torso" if randf() < TORSO_P else String(["l_arm", "r_arm", "l_jump", "r_jump", "l_leg", "r_leg"].pick_random())
		_strike(who, ["whip", part, _n("whip_dmg"), away.normalized()])
	else:
		_snd("ground_hit", 4.0, aim_pt)
		if Game.gore:
			Game.gore.dirt(Vector3(aim_pt.x, gh, aim_pt.z), 2.5, 12)
	if _log:
		LogBatch.out("SPITTER #%d WHIP %s" % [net_id, "HIT %s" % _who(who) if who != null else ("stopped by a building" if not b.is_empty() else "MISS, %.0f m off" % off)])


# --- a blow on a machine ---
## b: ["glob" | "whip", part, damage, the way it's pushed]. A human's lands on their own machine (on_blow), an AI's here.
func _strike(who: Object, b: Array) -> void:
	if _log:
		LogBatch.out("SPITTER #%d %s strikes %s: %s %.0f" % [net_id, b[0], _who(who), b[1], b[2]])
	if who == m.player or who is RemotePilot:
		blow(who, b)
		return
	var torso: bool = b[0] == "whip" and b[1] == "torso"
	var away: Vector3 = b[3]
	if who is PilotMech:  # (an AI in a pilot's machine: its own damage, never this player's)
		var p := who as PilotMech
		p.take_damage(b[1], b[2], DeathCause.for_kind("big"))
		if torso and p.alive:
			p.knock_down(String(def["name"]), "", away * 14.0)
		return
	var w := who as Wingman
	w.take_damage(b[1], b[2], "big")
	if w.alive and w.phase == "mech" and not w.downed:
		if torso and w.agl < 2.0:
			w.knock_down(String(def["name"]), "", away * 14.0)
		else:
			w.vel += away * (22.0 if torso else 6.0)
	if b[0] == "whip":
		_snd("fort_strike_hit", 5.0, w.pos)


## On this machine's own pilot (the host's at once, a guest's on the host's word).
func on_blow(b: Array) -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive or b.size() < 4 or not PilotMech.PART_NAMES.has(b[1]):
		return
	var whip: bool = b[0] == "whip"
	var torso: bool = whip and b[1] == "torso"
	var away: Vector3 = b[3]
	p.note_hit("%s: %s" % [def["name"], PilotMech.PART_NAMES[b[1]]])
	var was := float(p.parts.get(b[1], 0.0))
	m._on_player_hit(b[1], float(b[2]), "big")
	if _log:
		LogBatch.out("SPITTER #%d %s on this machine: %s %.0f -> %.0f" % [net_id, b[0], b[1], was, float(p.parts.get(b[1], 0.0))])
	m.sfx.play("fort_strike_hit" if whip else "acid_sizzle", 5.0, 0.06)
	if whip:
		m.sfx.play("hull_tear", 1.0, 0.08)
	if not p.alive or p.phase != "mech":
		return
	if Game.weapons != null and Game.weapons.model != null:
		Game.weapons.model.impact(1.0 if torso else 0.6, p.basis().inverse() * away)
	if torso and p.grounded:
		p.knock_down(String(def["name"]), "", away * 14.0)
	elif torso:
		p.throw_tumble(away * 26.0 + Vector3.UP * 5.0, randf_range(1.8, 2.8) * (1.0 if randf() < 0.5 else -1.0), 0.9, String(def["name"]))
	elif not p.downed:
		p.vel += away * 6.0
	p.jolt.emit(2.2 if torso else (1.3 if whip else 0.9))


func _who(who: Object) -> String:
	return "nobody" if who == null else ("YOU" if who == m.player else "slot %d" % _slot_of(who))


# --- the net ---
func net_state() -> Array:
	var gs := []
	for g in _globs:
		gs.append([g["id"], g["a"], g["b"], g["dur"], g["peak"], g["t"], g["slot"]])
	return [STATES.find(state), st, target_slot, aim_pt, gs, _bursts]


func net_apply(a: Array) -> void:
	# (its place eased to, not jumped: the base has just set it)
	_npos = pos
	_nyaw = yaw
	if _last_pos != Vector3.INF and _last_pos.distance_to(pos) < 40.0:
		pos = _last_pos
		yaw = rotation.y
	if a.size() < 6:
		return
	var s: String = STATES[clampi(int(a[0]), 0, STATES.size() - 1)]
	target_slot = int(a[2])
	aim_pt = a[3]
	if s != state:
		_go(s)
	st = float(a[1])
	for b in a[5]:
		var id := int(b[0])
		if id <= _seen_burst:
			continue
		_seen_burst = id
		for i in _globs.size():
			if int(_globs[i]["id"]) == id:
				_glob_end(i)
				break
		_burst_fx(b[1])
		if _log:
			LogBatch.out("SPITTER #%d (guest) glob %d bursts" % [net_id, id])
	for g in a[4]:
		if int(g[0]) > _next_glob:
			_next_glob = int(g[0])
			_glob_add(int(g[0]), g[1], g[2], g[3], g[4], g[5], int(g[6]))


# --- every machine: its look, its sounds, its warnings ---
func _draw_tick(dt: float) -> void:
	_t += dt
	if puppet and _npos != Vector3.INF:
		st += dt
		pos = pos.lerp(_npos, minf(dt * 8.0, 1.0))
		yaw = lerp_angle(yaw, _nyaw, minf(dt * 8.0, 1.0))
	if not _globs.is_empty():
		_globs_tick(dt)
	if dead and _dead_t > 3.0:
		return
	if dead:
		_dead_t += dt
	_vel = (pos - _last_pos) / maxf(dt, 0.001) if _last_pos != Vector3.INF else Vector3.ZERO
	_last_pos = pos
	_hurt = move_toward(_hurt, 0.0, dt * 5.0)
	_hide_mat.set_shader_parameter("hurt", _hurt)
	_shin_mat.set_shader_parameter("hurt", _hurt)
	_sac_mat.set_shader_parameter("hurt", _hurt)
	var f := 0.0 if dead else _fill()
	var fall := smoothstep(0.0, 1.0, _dead_t / 1.3)
	_sac_mat.set_shader_parameter("fill", f)
	var breath := sin(_t * 1.7) * 0.03
	_sac.scale = (Vector3.ONE * (1.0 + breath + 0.38 * f + (sin(_t * 31.0) * 0.02 * f))).lerp(Vector3(1.1, 0.3, 1.1), fall)
	# the hull: a breath, a rear back as it fills or lifts the tail, thrown forward as it lets go
	var lean := 0.0
	match state:
		"fill":
			lean = 0.13 * f
		"spit":
			lean = 0.13 - 0.24 * sin(clampf(fmod(st, VOLLEY_GAP) / VOLLEY_GAP, 0.0, 1.0) * PI)
		"rear":
			lean = -0.09 * clampf(st / _n("whip_wind_s"), 0.0, 1.0)
	_hull.rotation = Vector3(lerpf(_hull.rotation.x, lean, minf(dt * 9.0, 1.0)), 0.0, 0.16 * fall)
	_hull.position = Vector3(0, sin(_t * 1.7) * 0.12 - 6.4 * fall, 0)
	_legs_tick(dt)
	if _tail.visible:
		_tail_tick(dt)


func _foot_home(i: int) -> Vector3:
	var h := _at(_legs[i][3])
	h.y = Terrain.height(h.x, h.z)
	return h


## Each foot stands where it was put till the body has left it STEP behind; then it's lifted over, three at a time.
func _legs_tick(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(global_position) > FAR and not dead:
		for i in 6:
			_leg_pose(i, _legs[i][3])  # (stood on their rests, gliding: nobody can see)
		return
	var up := [false, false]
	for i in 6:
		if float(_feet[i][3]) < 1.0:
			up[_legs[i][4]] = true
	var inv := _xf().affine_inverse()
	for i in 6:
		var ft: Array = _feet[i]
		if float(ft[3]) < 1.0:
			ft[3] = minf(float(ft[3]) + dt / STEP_T, 1.0)
			ft[0] = (ft[1] as Vector3).lerp(ft[2], smoothstep(0.0, 1.0, ft[3])) + Vector3.UP * sin(PI * float(ft[3])) * 2.2 * size
			if float(ft[3]) >= 1.0:
				_snd("d_step", -6.0, ft[0], 1.3)
		elif not dead and not up[1 - int(_legs[i][4])]:
			var h := _foot_home(i)
			if h.distance_to(ft[0]) > STEP * size:
				ft[1] = ft[0]
				ft[2] = h + Vector3(_vel.x, 0, _vel.z).limit_length(40.0) * STEP_T
				ft[2].y = Terrain.height(ft[2].x, ft[2].z)
				ft[3] = 0.0
				up[_legs[i][4]] = true
				if h.distance_to(ft[0]) > 30.0 * size:
					ft[0] = h  # (moved a long way at once)
					ft[3] = 1.0
		_leg_pose(i, inv * (ft[0] as Vector3) / size)


## Two bones from the hip to the foot, the knee up (the rig's space).
func _leg_pose(i: int, foot: Vector3) -> void:
	var hip: Vector3 = _hull.transform * (_legs[i][2] as Vector3)
	var d := foot - hip
	var l := clampf(d.length(), SHIN - THIGH + 0.3, THIGH + SHIN - 0.05)
	var n := d.normalized()
	var c := clampf((THIGH * THIGH + l * l - SHIN * SHIN) / (2.0 * THIGH * l), -1.0, 1.0)
	var side := (Vector3.UP - n * n.y)
	side = side.normalized() if side.length() > 0.02 else Vector3.RIGHT * signf(hip.x)
	var knee := hip + (n * c + side * sqrt(1.0 - c * c)) * THIGH
	_bone(_legs[i][0], hip, knee)
	_bone(_legs[i][1], knee, hip + n * l)


static func _bone(b: Node3D, a: Vector3, to: Vector3) -> void:
	var d := (to - a).normalized()
	b.transform = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.BACK), a)


## The tail over its back, swaying; reared at its target; out along the lash; down in the dirt when it's dead.
func _tail_tick(dt: float) -> void:
	var root := _xf() * (_hull.transform * TAIL * size)
	var fw := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var rest := _at(TAIL_REST + Vector3(sin(_t * 0.9) * 2.5, sin(_t * 1.3) * 1.2, cos(_t * 0.7) * 1.5))
	var along := (fw - Vector3.UP * 0.5).normalized()
	if dead:
		var g := _at(Vector3(9.0, 0, -14.0))
		g.y = Terrain.height(g.x, g.z) + 0.6
		tip = tip.lerp(g, minf(dt * 3.0, 1.0))
		along = fw
	elif state == "rear":
		var to := (aim_pt - root).normalized()
		var k := smoothstep(0.0, 1.0, st / minf(_n("whip_wind_s"), 0.8))
		tip = _tip_from.lerp(root + Vector3.UP * 15.0 * size + to * 5.0 * size, k)
		along = along.slerp((aim_pt - tip).normalized(), k).normalized()
	elif state == "lash":
		var k := pow(clampf(st / LASH_T, 0.0, 1.0), 1.6)
		tip = _tip_from.lerp(aim_pt, k)
		along = (aim_pt - _tip_from).normalized()
	elif state == "back":
		tip = _tip_from.lerp(rest, smoothstep(0.0, 1.0, st / BACK_T))
		along = (tip - root).normalized().slerp(along, clampf(st / BACK_T, 0.0, 1.0)).normalized()
	else:
		tip = tip.lerp(rest, minf(dt * 5.0, 1.0))
	FortClass.pose_cord_on(_tail_mat, root, (Vector3.UP - fw * 0.55).normalized(), tip, along, yaw)
	_tail_mat.set_shader_parameter("girth", clampf(sqrt(40.0 / maxf(root.distance_to(tip), 10.0)), 0.65, 1.2) * size)


func _on_hurt(_part: String, _dmg: float) -> void:
	_hurt = 1.0


func hit(part: String, dmg: float, at: Vector3, dir: Vector3, mine: bool) -> void:
	_hurt = 1.0
	if _log and not dead:
		LogBatch.out("SPITTER #%d hit in the %s for %.1f (hp %.0f)" % [net_id, part, dmg, hp])
	super(part, dmg, at, dir, mine)


func _on_die() -> void:
	target = null
	target_slot = -1
	state = "walk"
	_dead_t = 0.001
	_snd("fort_death", 5.0, pos, 1.4)
	_snd("gore", 6.0, pos, 0.6)
	if Game.gore:
		_burst_fx(_at(Vector3(0, 6.0, -7.0)))  # (the sac goes)
		Game.gore.blood(pos, 14.0)


func _snd(sound: String, db: float, at: Vector3, pitch := 1.0) -> void:
	if m.sfx == null or m.player == null:
		return
	var d: float = at.distance_to(m.player.pos)
	if d < 900.0:
		m.sfx.play(sound, db, 0.06, d, pitch, 70.0)


func _at_me() -> bool:
	return target_slot >= 0 and m.player != null and m.player.alive and target_slot == int(m.player.slot)


## The Fort-class's tone, when it's this pilot it's about to strike.
func _warn() -> void:
	if not _at_me():
		return
	if _tone == null:
		_tone = AudioStreamPlayer.new()
		_tone.bus = Game.alerts_bus()
		_tone.stream = FortClass.warn_wav()
		_tone.volume_db = -6.0
		add_child(_tone)
	_tone.play()
	if _log:
		LogBatch.out("SPITTER #%d warns this pilot: %s" % [net_id, state])


## The whip coming: the Fort-class's STRIKE IMMINENT. A spit: red brackets on the filling sac, then on the glob, its range under it.
func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	if m.player == null or not m.player.alive:
		return
	var me := FortClass.torso_of(m.player)
	if _at_me() and state in ["rear", "lash"] and (state == "rear" or st < LASH_T):
		FortClass.draw_strike_warning(m.hud, ci, f, w, h, tip, tip.distance_to(me), _t)
	elif _at_me() and state in ["fill", "spit"]:
		_mark(ci, f, w, h, _at(Vector3(0, 7.5, -7.0)), me)
	for g in _globs:
		if int(g["slot"]) == int(m.player.slot):
			_mark(ci, f, w, h, g["node"].position, me)


func _mark(ci: CanvasItem, f: Font, w: float, h: float, at: Vector3, me: Vector3) -> void:
	var red := Color(1.0, 0.18, 0.15)
	var q: Vector3 = m.hud._proj(at)
	var s := Vector2(q.x, q.y)
	var d := at.distance_to(me)
	if q.z <= 0.0 or not Rect2(20, 20, w - 40, h - 40).has_point(s):
		return
	var r := clampf(3500.0 / maxf(d, 1.0), 12.0, 40.0)
	for i in 4:
		var a := _t * 2.5 + i * TAU / 4.0
		var c := s + Vector2.from_angle(a) * r
		ci.draw_polyline(PackedVector2Array([c + Vector2.from_angle(a + 2.4) * r * 0.45, c, c + Vector2.from_angle(a - 2.4) * r * 0.45]), red, 2.5)
	ci.draw_string(f, s + Vector2(-60, r + 18), "%d m" % roundi(d), HORIZONTAL_ALIGNMENT_CENTER, 120, 14, red)
