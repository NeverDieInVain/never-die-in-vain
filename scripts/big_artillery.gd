class_name BigArtillery
extends BigCreature
## THE ARTILLERY: a big BETA that fights from far off (0.7.12, the Developer 2026-12-23: "maybe do an artillery type beta, long
## range, and can create gas/ smoke clouds or something"). A prototype for modders to build on.
## It plants itself and lobs salvos from range_min to range_max at wherever the most TSFs stand together (human or AI). Its defence
## is its distance: with a pilot inside range_min it can't fire, only shuffle away. Model: tools/blender/big_artillery.py.
##   SALVO    the sacs swell and glow (wind_s), then `salvo` shells, salvo_gap_s apart, each on a high arc of FLIGHT_MIN s or more
##            to a spot within `spread` of where they stood as the first one left: never led, so anyone who moves is clear of it.
##   MARKER   a ring of light on the ground at every landing spot, as wide as what it will do there; a pilot in one gets the
##            tone and INCOMING, and the seconds left.
##   A SHELL  bursts: shell_dmg at the middle, less out to shell_radius. "gas" 1: it leaves a cloud that eats a TSF in it (gas_dps
##            a second, for gas_s). "smoke" 1: it goes to the BETA nearest them instead, and leaves a bank that hides what's in it
##            (BetaSmoke: the wing's AI can't see into it). Both 1: turn about.
## Its tubes and sacs are its weak spot (tube_k), the hide sheds rounds (hide_k). Nothing of it hurts BETA.
## Online: the host decides; a guest's copy flies the same shells from the same numbers, and bursts them on the host's word.

const MOD_NUMS := {
	"hp": [50, 50000, 2200], "size": [0.4, 3.0, 1.0], "speed": [0, 20, 3], "turn": [2, 90, 14],  # (m/s, deg/s)
	"cut_dmg": [0.0, 5000.0, 150.0], "hide_k": [0.0, 5.0, 0.4], "tube_k": [0.0, 10.0, 2.0],
	"range_min": [50, 2000, 300], "range_max": [200, 6000, 3000],
	"salvo": [1, 8, 4], "salvo_gap_s": [0.2, 5, 0.8], "cool_s": [2, 120, 14], "wind_s": [1, 15, 3.5], "spread": [0, 300, 55],
	"shell_speed": [80, 800, 220], "shell_dmg": [0, 300, 30], "shell_radius": [3, 60, 16],
	"gas": [0, 1, 1], "gas_dps": [0, 100, 7], "gas_radius": [8, 60, 26], "gas_s": [2, 60, 14],
	"smoke": [0, 1, 0], "smoke_radius": [10, 90, 48], "smoke_s": [3, 90, 25],
}
const SHELLS_MAX := 24  # in the air at once, every one's together
const CLOUDS_MAX := 8  # lying at once, every one's together (the oldest goes early)
const PUFFS := 24  # a cloud's
const FLIGHT_MIN := 5.0
const FLIGHT_MAX := 16.0
const SMOKE_LOOK := 600.0  # m round its target it looks for BETA to hide
const GROUP_R := 130.0  # m: TSFs this close together are one target
const GAS_H := 0.55  # a cloud's height, a share of its radius: a jump gets you over it
const GAS_TICK := 0.5
const FADE := 3.0  # s a cloud takes to thin away
const GROW := 1.5
const GAS_TINT := Color(0.56, 0.55, 0.22, 0.27)
const SMOKE_TINT := Color(0.42, 0.39, 0.37, 0.85)
const STATES := ["plant", "wind", "fire", "flee"]
# the model (big_artillery.py; metres at size 1, front -Z)
const HIP := Vector3(6.6, 7.2, 0)
const LEG_Z := [-6.0, 7.0]
const SACS_AT := Vector3(0, 11.2, 0)
const TUBE_L := 9.5
## [root, lean back (deg), lean out (deg), size]
const TUBES := [[Vector3(-2.7, 11.8, -3.2), 2, -11, 0.85], [Vector3(2.9, 11.8, -3.0), 5, 8, 0.95], [Vector3(-3.9, 12.0, 1.4), 14, -17, 1.0],
	[Vector3(3.9, 12.0, 1.6), 10, 15, 0.9], [Vector3(0.0, 12.6, -0.2), 7, 1, 1.15], [Vector3(0.3, 11.8, 5.0), 22, -2, 1.05]]
const FIRE_ORDER := [4, 0, 3, 5, 1, 2]

static var shells_live := 0
static var clouds: Array = []  # every one's: {id, at, r, smoke, age, life, node, from}
static var _cloud_n := 0
static var _puffs: MultiMesh
static var _cloud_mat: ShaderMaterial
static var _mark_mat: ShaderMaterial
static var _shell_mesh: SphereMesh

var state := "plant"
var st := 0.0
var size := 1.0
var _cd := 4.0
var _look_t := 0.0
var _near := INF  # m to the nearest TSF
var _aim := Vector3.ZERO
var _fired := 0
var _shells: Array = []  # {id, a, b, dur, peak, t, smoke, gas, node, mark, warned}
var _next := 0
var _bursts: Array = []  # [id, where, smoke, gas, age]: the ones that still matter, for the guests
var _seen := {}  # (a guest's: the bursts it has had)
var _muzzle: Array = []  # [node, age, radius]: a shot's own puff
var _gas_t := 0.0
var _full_t := 0.0
var _in_gas := 0.0  # s this machine's pilot is still told it's in gas
var _t := 0.0
var _hurt := 0.0
var _dead_t := 0.0
var _walk := 0.0
var _npos := Vector3.INF  # (a guest's: the host's word, eased to)
var _nyaw := 0.0
var _last_pos := Vector3.INF
var _legs_at := Vector3.INF
var _parts: Array = []
var _parts_f := -1
var _rig: Node3D
var _hull: Node3D
var _sacs: MeshInstance3D
var _tubes: Array[MeshInstance3D] = []
var _legs: Array[MeshInstance3D] = []
var _kick := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _mat: ShaderMaterial
var _tone: AudioStreamPlayer
var _log := "--biglog" in OS.get_cmdline_user_args()


static func mod_make(main, d: Dictionary, at: Vector3, face_yaw: float, id: int) -> Node3D:
	for x in OS.get_cmdline_user_args():  # (tests: --artnum=smoke:1,gas:0)
		if x.begins_with("--artnum="):
			for kv in x.substr(9).split(","):
				d[kv.get_slice(":", 0)] = float(kv.get_slice(":", 1))
	var s := BigArtillery.new()
	s.setup(main, d, at, face_yaw, id)
	s.size = float(d["size"])
	return s


func _ready() -> void:
	var inst: Node = (load("res://assets/beta/artillery/artillery.glb") as PackedScene).instantiate()
	var mesh := {}
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mesh[String(mi.name)] = mi.mesh
	inst.free()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/big_artillery.gdshader")
	_mat.set_shader_parameter("grain", load("res://assets/beta/mat_detail_organic.png"))
	if def.get("tint") is Color:
		var c: Color = (def["tint"] as Color).srgb_to_linear()
		_mat.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * size
	add_child(_rig)
	_hull = BigSpitter._piece(mesh["body"], _mat, _rig)
	_sacs = BigSpitter._piece(mesh["sacs"], _mat, _hull)
	_sacs.position = SACS_AT
	for t in TUBES:
		var tb := BigSpitter._piece(mesh["tube"], _mat, _hull)
		tb.transform = _tube_xf(t)
		_tubes.append(tb)
	for z in LEG_Z:
		for sd in [-1.0, 1.0]:
			var lg := BigSpitter._piece(mesh["leg"], _mat, _rig)
			lg.position = Vector3(sd * HIP.x, HIP.y, z)
			_legs.append(lg)
	_make_shared()
	_legs_pose()
	if _log:
		LogBatch.out("ARTILLERY #%d stands at (%.0f, %.0f, %.0f)" % [net_id, pos.x, pos.y, pos.z])


static func _tube_xf(t: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, -deg_to_rad(t[2])) * Basis(Vector3.RIGHT, deg_to_rad(t[1])) * Basis.from_scale(Vector3.ONE * float(t[3])), t[0])


## What every one of them shares: the puffs, the markers' light, the shell.
static func _make_shared() -> void:
	if _puffs != null:
		return
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = load("res://shaders/beta_cloud.gdshader")
	_cloud_mat.set_shader_parameter("puff_tex", load("res://assets/fx/smoke_atlas.png"))
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load("res://shaders/shell_mark.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_puffs = MultiMesh.new()
	_puffs.transform_format = MultiMesh.TRANSFORM_3D
	_puffs.use_colors = true
	_puffs.use_custom_data = true
	_puffs.mesh = q
	_puffs.instance_count = PUFFS
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	for i in PUFFS:
		var a := i * 2.39996  # (spread evenly round: no gaps in it to see through)
		var r := sqrt((i + 0.5) / PUFFS)
		_puffs.set_instance_transform(i, Transform3D())
		_puffs.set_instance_color(i, Color(cos(a) * r * 0.5 + 0.5, rng.randf() * (1.0 - r * 0.6), sin(a) * r * 0.5 + 0.5))
		_puffs.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 1.5
	_shell_mesh.height = 3.0
	_shell_mesh.radial_segments = 8
	_shell_mesh.rings = 5
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.4, 0.2, 0.12)
	mt.roughness = 0.9
	mt.emission_enabled = true
	mt.emission = Color(1.0, 0.4, 0.1)
	mt.emission_energy_multiplier = 1.2
	_shell_mesh.material = mt


func _exit_tree() -> void:
	super()
	for s in _shells:
		_shell_free(s)
	shells_live = maxi(shells_live - _shells.size(), 0)
	_shells = []
	for p in _muzzle:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	_muzzle = []
	for i in range(clouds.size() - 1, -1, -1):
		if clouds[i]["from"] == self:
			_cloud_end(i)


func _n(k: String) -> float:
	return float(def[k])


func _on(k: String) -> bool:
	return float(def[k]) >= 0.5


func _at(local: Vector3) -> Vector3:
	return Transform3D(Basis(Vector3.UP, yaw), pos) * (local * size)


## How far wound up it is, 0..1.
func _wound() -> float:
	match state:
		"wind":
			return smoothstep(0.0, 1.0, st / _n("wind_s"))
		"fire":
			return 1.0 - clampf(st / (_n("salvo_gap_s") * _n("salvo")), 0.0, 1.0)
	return 0.0


func parts() -> Array:
	var fr := Engine.get_process_frames()
	if fr != _parts_f or _parts.is_empty():
		_parts_f = fr
		var h := _n("hide_k")
		var k := _n("tube_k")
		_parts = [[_at(Vector3(0, 7.0, 3.5)), 5.8 * size, h, "body"], [_at(Vector3(0, 7.0, -4.0)), 5.4 * size, h, "shoulders"],
			[_at(Vector3(0, 5.2, -11.0)), 3.4 * size, h, "head"], [_at(Vector3(0, 13.0, 0.5)), 4.8 * size, k, "sacs"], [_at(Vector3(0, 17.5, 0.8)), 5.2 * size, k, "tubes"]]
	return _parts


# --- who it fires at ---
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


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The middle of the biggest group in reach (now and then another one's): INF, nobody.
func _pick() -> Vector3:
	var in_reach: Array = []
	for h in _prey():
		var d := _flat(h.get("pos"), pos)
		if d >= _n("range_min") and d <= _n("range_max"):
			in_reach.append(h.get("pos"))
	if in_reach.is_empty():
		return Vector3.INF
	in_reach.shuffle()
	var best := Vector3.INF
	var bn := 0
	for a: Vector3 in in_reach:
		var sum := Vector3.ZERO
		var n := 0
		for b: Vector3 in in_reach:
			if _flat(a, b) < GROUP_R:
				sum += b
				n += 1
		if n > bn:
			bn = n
			best = sum / n
		if randf() < 0.2:
			break
	return best


func _go(s: String) -> void:
	state = s
	st = 0.0
	if s == "wind":
		_snd("fort_groan", 6.0, pos, 0.7, 2500.0)
		_snd("flesh_squelch", 5.0, pos, 0.5)


# --- the host's: its fight ---
func _run(dt: float) -> void:
	st += dt
	_cd -= dt
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.5
		_near = INF
		for h in _prey():
			_near = minf(_near, _flat(h.get("pos"), pos))
	match state:
		"plant":
			if _near < _n("range_min"):
				if _log:
					LogBatch.out("ARTILLERY #%d someone %.0f m off: it shuffles away" % [net_id, _near])
				_go("flee")
			elif _cd <= 0.0:
				_aim = _pick()
				if _aim == Vector3.INF:
					_cd = 1.0
				else:
					_go("wind")
		"wind":
			_turn_to(_aim - pos, dt)
			if st >= _n("wind_s"):
				var a := _pick()  # (where they are now)
				_aim = a if a != Vector3.INF else _aim
				_fired = 0
				if _log:
					LogBatch.out("ARTILLERY #%d SALVO of %d at (%.0f, %.0f), %.0f m off" % [net_id, int(_n("salvo")), _aim.x, _aim.z, _flat(_aim, pos)])
				_go("fire")
		"fire":
			var n := int(_n("salvo"))
			while _fired < n and st >= _n("salvo_gap_s") * _fired:
				_shoot(_fired)
				_fired += 1
			if st >= _n("salvo_gap_s") * n:
				_cd = _n("cool_s")
				_go("plant")
		"flee":
			_shuffle(dt)
			if _near > _n("range_min") * 1.1:
				_cd = maxf(_cd, 2.0)
				_go("plant")


func _turn_to(to: Vector3, dt: float) -> void:
	yaw = rotate_toward(yaw, atan2(-to.x, -to.z), deg_to_rad(_n("turn")) * dt)


## Away from whoever's nearest, slowly; along the bank or the slope if that way is shut.
func _shuffle(dt: float) -> void:
	var from := Vector3.INF
	for h in _prey():
		var p: Vector3 = h.get("pos")
		if from == Vector3.INF or _flat(p, pos) < _flat(from, pos):
			from = p
	if from == Vector3.INF:
		return
	var way := pos - from
	way.y = 0.0
	way = way.normalized()
	for turn in [0.0, 0.9, -0.9]:
		var w := way.rotated(Vector3.UP, turn)
		var np := pos + w * _n("speed") * dt
		np.y = Terrain.height(np.x, np.z)
		if Terrain.water_depth(np.x, np.z) > 3.0 * size or np.y - pos.y > _n("speed") * dt * 1.2 + 0.01:
			continue
		_turn_to(w, dt)
		pos = np
		return


# --- the shells ---
static func _ground(x: float, z: float) -> float:
	return Terrain.height(x, z) + maxf(Terrain.water_depth(x, z), 0.0)


func _mouth(i: int) -> Vector3:
	var t: Transform3D = _tube_xf(TUBES[i])
	return _at(t * Vector3(0, TUBE_L, 0))


func _shoot(i: int) -> void:
	if shells_live >= SHELLS_MAX:
		return
	var a := _mouth(FIRE_ORDER[i % FIRE_ORDER.size()])
	var off := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * _n("spread") * (0.2 if i == 0 else 1.0)  # (the first is the ranged one)
	var smoke := _on("smoke") and (not _on("gas") or i % 2 == 1)
	var on := _smoke_spot() if smoke else _aim
	var b := Vector3(on.x + off.x, 0.0, on.z + off.y)
	b.y = _ground(b.x, b.z)
	var d := _flat(a, b)
	_next += 1
	_shell_add(_next, a, b, clampf(d / _n("shell_speed"), FLIGHT_MIN, FLIGHT_MAX), maxf(d * 0.3, 160.0), 0.0, smoke, _on("gas") and not smoke)
	if _log:
		LogBatch.out("ARTILLERY #%d shell %d away to (%.0f, %.0f), %.0f m, lands in %.1f s" % [net_id, _next, b.x, b.z, d, _shells[-1]["dur"]])


## Where smoke does BETA some good: over the ones nearest its target, else a screen this side of it for the next to come through.
func _smoke_spot() -> Vector3:
	var c: Dictionary = Game.swarm.nearest_active(_aim, SMOKE_LOOK) if Game.swarm != null else {}
	if not c.is_empty():
		return Swarm.bpos(c)
	return _aim.move_toward(Vector3(pos.x, _aim.y, pos.z), _n("smoke_radius") * 2.0)


## How far round its landing spot a shell matters.
func _reach(s: Dictionary) -> float:
	return maxf(_n("shell_radius") if _n("shell_dmg") > 0.0 or not s["smoke"] else _n("smoke_radius"), _n("gas_radius") if s["gas"] else 0.0)


func _shell_add(id: int, a: Vector3, b: Vector3, dur: float, peak: float, t: float, smoke: bool, gas: bool) -> void:
	var n := MeshInstance3D.new()
	n.mesh = _shell_mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.world_root.add_child(n)
	n.position = BigSpitter._on_arc(a, b, peak, t / dur)
	var s := {"id": id, "a": a, "b": b, "dur": dur, "peak": peak, "t": t, "smoke": smoke, "gas": gas, "node": n, "mark": null, "warned": false}
	var mk := _marker(b, _reach(s))
	mk.set_instance_shader_parameter("tint", Color(0.85, 0.85, 0.8) if smoke and _n("shell_dmg") <= 0.0 else Color(1.0, 0.16, 0.08))
	s["mark"] = mk
	_shells.append(s)
	shells_live += 1
	if t < 0.5:
		_snd("shell_blast", 4.0, a, 0.6, 5000.0)
		_snd("gore", 5.0, a, 0.5)
		var ti := 0
		for i in TUBES.size():
			if _mouth(i).distance_squared_to(a) < _mouth(ti).distance_squared_to(a):
				ti = i
		_kick[ti] = 1.0
		if _muzzle.size() < 4:
			_muzzle.append([_cloud_node(a, 9.0 * size, SMOKE_TINT), 0.0, 9.0 * size])


## The ring round a landing spot, laid over the ground there, and the post in its middle: one small mesh.
func _marker(at: Vector3, r: float) -> MeshInstance3D:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	var h := 5.0
	for i in 33:
		var a := TAU * i / 32.0
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = _ground(at.x + p.x, at.z + p.z) - at.y - 0.3
		v.append_array([p, p + Vector3.UP * h])
		uv.append_array([Vector2(i / 32.0, 0.0), Vector2(i / 32.0, 1.0)])
		if i < 32:
			ix.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var k := v.size()
		v.append_array([-side * 0.7, -side * 0.7 + Vector3.UP * 45.0, side * 0.7, side * 0.7 + Vector3.UP * 45.0])
		uv.append_array([Vector2(0, 0.1), Vector2(0, 1), Vector2(1, 0.1), Vector2(1, 1)])
		ix.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := BigSpitter._piece(am, _mark_mat, m.world_root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.position = at
	return mi


static func _shell_free(s: Dictionary) -> void:
	for k in ["node", "mark"]:
		if is_instance_valid(s[k]):
			s[k].queue_free()


func _shells_tick(dt: float) -> void:
	for i in range(_shells.size() - 1, -1, -1):
		var s: Dictionary = _shells[i]
		var n: MeshInstance3D = s["node"]
		var was := n.position
		s["t"] = float(s["t"]) + dt
		var k := float(s["t"]) / float(s["dur"])
		var now := BigSpitter._on_arc(s["a"], s["b"], s["peak"], k)
		var way := now - was
		n.position = now
		if way.length() > 0.05 and absf(way.normalized().y) < 0.995:
			n.basis = Basis.looking_at(way).scaled_local(Vector3(1, 1, 2.2) * sqrt(size))
		(s["mark"] as MeshInstance3D).set_instance_shader_parameter("left", maxf(float(s["dur"]) - float(s["t"]), 0.0))
		if puppet:
			n.visible = k < 1.0
			if float(s["t"]) > float(s["dur"]) + 3.0:
				_shell_end(i)  # (its burst never came)
			continue
		var at := Vector3.INF
		if k > 0.5:
			var b := BigSpitter._building(was, now)
			if not b.is_empty():
				at = b[1]
			elif now.y <= _ground(now.x, now.z) or k >= 1.0:
				at = Vector3(now.x, _ground(now.x, now.z), now.z)
		if at != Vector3.INF:
			_shell_end(i)
			_bursts.append([s["id"], at, s["smoke"], s["gas"], 0.0])
			_burst(at, int(s["id"]))
			_burst_look(int(s["id"]), at, s["smoke"], s["gas"], 0.0)


func _shell_end(i: int) -> void:
	_shell_free(_shells[i])
	_shells.remove_at(i)
	shells_live = maxi(shells_live - 1, 0)


## Every machine's: the burst (age: how long ago it was, for a guest who joined late) and the cloud it leaves.
func _burst_look(id: int, at: Vector3, smoke: bool, gas: bool, age: float) -> void:
	if age < 1.0:
		_snd("shell_blast", 5.0, at, 0.85, 2500.0)
		if gas:
			_snd("acid_sizzle", 5.0, at, 0.8)
		if Game.gore:
			Game.gore.dirt(at, 3.5, 16)
			if at.y < Terrain.height(at.x, at.z) + 3.0:
				Game.gore.crater(at, 6.0)
	if smoke:
		_cloud_add(id, at, _n("smoke_radius"), true, _n("smoke_s"), age)
	elif gas:
		_cloud_add(id, at, _n("gas_radius"), false, _n("gas_s"), age)
	elif age < 1.0 and _muzzle.size() < 4:
		_muzzle.append([_cloud_node(at, _n("shell_radius"), SMOKE_TINT), 0.0, _n("shell_radius")])


## The host's: what a burst does, by how far off they are.
func _burst(at: Vector3, id: int) -> void:
	var r := _n("shell_radius")
	var near := INF
	for h in _prey():
		var p: Vector3 = h.get("pos")
		var d := maxf(at.distance_to(Geometry3D.get_closest_point_to_segment(at, p, p + Vector3.UP * 15.0)) - 2.5, 0.0)
		near = minf(near, d)
		if d >= r or _n("shell_dmg") <= 0.0:
			continue
		var away := p - at
		away.y = 0.0
		_strike(h, String(["l_leg", "r_leg", "l_leg", "r_leg", "torso"].pick_random()), _n("shell_dmg") * (1.0 - 0.7 * d / r), away.normalized())
	if _log:
		LogBatch.out("ARTILLERY #%d shell %d lands at (%.0f, %.0f): %s" % [net_id, id, at.x, at.z, "nobody about" if near == INF else "%s, nearest TSF %.0f m off" % ["HIT" if near < r and _n("shell_dmg") > 0.0 else "MISS", near]])


# --- the clouds ---
func _cloud_node(at: Vector3, r: float, tint: Color) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _puffs
	mi.material_override = _cloud_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3(-r, -r * 0.4, -r) * 1.4, Vector3(r, r, r) * 2.8)
	m.world_root.add_child(mi)
	mi.position = at
	mi.rotation.y = randf() * TAU
	mi.set_instance_shader_parameter("radius", r * 0.4)
	mi.set_instance_shader_parameter("density", 1.0)
	mi.set_instance_shader_parameter("tint", tint)
	return mi


func _cloud_add(id: int, at: Vector3, r: float, smoke: bool, life: float, age: float) -> void:
	if age >= life:
		return
	if clouds.size() >= CLOUDS_MAX:
		_cloud_end(0)
	at.y = _ground(at.x, at.z)
	_cloud_n += 1
	clouds.append({"id": _cloud_n, "at": at, "r": r, "smoke": smoke, "age": age, "life": life, "from": self,
		"node": _cloud_node(at, r, SMOKE_TINT if smoke else GAS_TINT)})
	if smoke:
		BetaSmoke.add(_cloud_n, at, r)
	if _log:
		LogBatch.out("ARTILLERY #%d %s up at (%.0f, %.0f), %.0f m round, for %.0f s (%d lying)%s" % [net_id, "SMOKE" if smoke else "GAS", at.x, at.z, r, life - age, clouds.size(), " (guest)" if puppet else ""])


static func _cloud_end(i: int) -> void:
	var c: Dictionary = clouds[i]
	BetaSmoke.drop(int(c["id"]))
	if is_instance_valid(c["node"]):
		c["node"].queue_free()
	clouds.remove_at(i)


## This one's clouds: swelling, lying, thinning; the host's gas at work twice a second.
func _clouds_tick(dt: float) -> void:
	_in_gas = maxf(_in_gas - dt, 0.0)
	for i in range(_muzzle.size() - 1, -1, -1):
		var p: Array = _muzzle[i]
		p[1] = float(p[1]) + dt
		var k := float(p[1]) / 2.0
		(p[0] as Node3D).position.y += dt * 3.0
		(p[0] as GeometryInstance3D).set_instance_shader_parameter("density", 1.0 - k)
		(p[0] as GeometryInstance3D).set_instance_shader_parameter("radius", float(p[2]) * lerpf(0.4, 1.0, sqrt(k)))
		if k >= 1.0:
			p[0].queue_free()
			_muzzle.remove_at(i)
	var gas := false
	for i in range(clouds.size() - 1, -1, -1):
		var c: Dictionary = clouds[i]
		if c["from"] != self:
			continue
		c["age"] = float(c["age"]) + dt
		var left := float(c["life"]) - float(c["age"])
		if left <= 0.0:
			if _log:
				LogBatch.out("ARTILLERY #%d %s gone at (%.0f, %.0f)" % [net_id, "SMOKE" if c["smoke"] else "GAS", c["at"].x, c["at"].z])
			_cloud_end(i)
			continue
		if left < FADE * 0.5:
			BetaSmoke.drop(int(c["id"]))  # (you can see through it by now)
		gas = gas or not c["smoke"]
		var g := 1.0 - clampf(float(c["age"]) / GROW, 0.0, 1.0)
		(c["node"] as GeometryInstance3D).set_instance_shader_parameter("radius", float(c["r"]) * (1.0 - 0.6 * g * g))
		(c["node"] as GeometryInstance3D).set_instance_shader_parameter("density", clampf(left / FADE, 0.0, 1.0))
	if puppet or not gas:
		return
	_gas_t -= dt
	if _gas_t > 0.0:
		return
	_gas_t = GAS_TICK
	for h in _prey():
		var d := _gas_depth(h.get("pos"))
		if d <= 0.0:
			_gas_bite(h)
		elif _log and d < 300.0 and fmod(_t, 2.0) < GAS_TICK:
			LogBatch.out("ARTILLERY #%d gas: %s is %.0f m outside it, unhurt (torso %.0f)" % [net_id, _who(h), d, _torso(h)])


## m from the edge of this one's nearest gas (0 or less: in it; two clouds together bite as one).
func _gas_depth(p: Vector3) -> float:
	var best := INF
	for c in clouds:
		if c["from"] != self or c["smoke"] or float(c["age"]) < 0.5 or float(c["life"]) - float(c["age"]) < FADE * 0.3:
			continue
		var at: Vector3 = c["at"]
		best = minf(best, maxf(_flat(p, at) - float(c["r"]), p.y - at.y - float(c["r"]) * GAS_H))
	return best


# --- what it does to a machine ---
## Half of gas_dps to the torso, a quarter to each leg. A human's on their own machine (on_blow), an AI's here.
func _gas_bite(h: Object) -> void:
	var dmg := _n("gas_dps") * GAS_TICK
	if h == m.player or h is RemotePilot:
		blow(h, ["gas", dmg])
	elif h is PilotMech:
		_gas_on(h as PilotMech, dmg)
	else:
		for pt in [["torso", 0.5], ["l_leg", 0.25], ["r_leg", 0.25]]:
			(h as Wingman).take_damage(pt[0], dmg * float(pt[1]), "big")
	if _log and h != m.player:
		LogBatch.out("ARTILLERY #%d GAS on %s: %.1f (torso now %.0f)" % [net_id, _who(h), dmg, _torso(h)])


## Straight on the parts: no hit barks or thuds twice a second.
func _gas_on(p: PilotMech, dmg: float) -> void:
	var why := DeathCause.for_kind("big")
	p.take_damage("torso", dmg * 0.5, why)
	p.take_damage("l_leg", dmg * 0.25, why)
	p.take_damage("r_leg", dmg * 0.25, why)


func _strike(who: Object, part: String, dmg: float, away: Vector3) -> void:
	if _log:
		LogBatch.out("ARTILLERY #%d burst strikes %s: %s %.0f" % [net_id, _who(who), part, dmg])
	if who == m.player or who is RemotePilot:
		blow(who, ["shell", part, dmg, away])
	elif who is PilotMech:
		(who as PilotMech).take_damage(part, dmg, DeathCause.for_kind("big"))
	else:
		(who as Wingman).take_damage(part, dmg, "big")
		if who.alive and who.phase == "mech" and not who.downed:
			who.vel += away * 6.0


## On this machine's own pilot (the host's at once, a guest's on the host's word).
func on_blow(b: Array) -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive or b.size() < 2:
		return
	if b[0] == "gas":
		if p.phase != "mech":
			return
		if _in_gas <= 0.0:
			m.sfx.play("acid_sizzle", 0.0, 0.06)
		_in_gas = GAS_TICK * 2.0
		var was := float(p.parts["torso"])
		_gas_on(p, float(b[1]))
		if _log:
			LogBatch.out("ARTILLERY #%d GAS on this machine: torso %.1f -> %.1f" % [net_id, was, float(p.parts["torso"])])
		return
	if b.size() < 4 or not PilotMech.PART_NAMES.has(b[1]):
		return
	p.note_hit("%s: %s" % [def["name"], PilotMech.PART_NAMES[b[1]]])
	var had := float(p.parts.get(b[1], 0.0))
	m._on_player_hit(b[1], float(b[2]), "big")
	if _log:
		LogBatch.out("ARTILLERY #%d burst on this machine: %s %.0f -> %.0f" % [net_id, b[1], had, float(p.parts.get(b[1], 0.0))])
	if p.alive and p.phase == "mech":
		if not p.downed:
			p.vel += (b[3] as Vector3) * 6.0
		p.jolt.emit(1.6)


static func _torso(who: Object) -> float:
	var pt = who.get("parts")
	return float(pt["torso"]) if pt is Dictionary and pt.has("torso") else -1.0


func _who(who: Object) -> String:
	return "YOU" if who == m.player else "slot %d" % int(who.get("slot"))


# --- the net ---
## The shells and bursts of the last few seconds each time, every one of them every 2 s (a guest who joined late, a word lost).
func net_state() -> Array:
	var full := _t - _full_t > 2.0
	if full:
		_full_t = _t
	var ss := []
	for s in _shells:
		if full or float(s["t"]) < 1.5:
			ss.append([s["id"], s["a"], s["b"], s["dur"], s["peak"], s["t"], s["smoke"], s["gas"]])
	var bs := []
	for b in _bursts:
		if full or float(b[4]) < 1.5:
			bs.append(b)
	return [STATES.find(state), st, ss, bs]


func net_apply(a: Array) -> void:
	# (its place eased to, not jumped: the base has just set it)
	_npos = pos
	_nyaw = yaw
	if _last_pos != Vector3.INF and _last_pos.distance_to(pos) < 40.0:
		pos = _last_pos
		yaw = rotation.y
	if a.size() < 4:
		return
	var s: String = STATES[clampi(int(a[0]), 0, STATES.size() - 1)]
	if s != state:
		_go(s)
	st = float(a[1])
	for b in a[3]:
		var id := int(b[0])
		if _seen.has(id):
			continue
		_seen[id] = true
		for i in _shells.size():
			if int(_shells[i]["id"]) == id:
				_shell_end(i)
				break
		_burst_look(id, b[1], b[2], b[3], float(b[4]))
	for g in a[2]:
		var id := int(g[0])
		if not _seen.has(id) and not _shells.any(func(x): return int(x["id"]) == id):
			_shell_add(id, g[1], g[2], g[3], g[4], g[5], g[6], g[7])
			if _log:
				LogBatch.out("ARTILLERY #%d (guest) shell %d in the air" % [net_id, id])


# --- every machine: its look, its sounds, its warnings ---
func _draw_tick(dt: float) -> void:
	_t += dt
	if puppet and _npos != Vector3.INF:
		st += dt
		pos = pos.lerp(_npos, minf(dt * 8.0, 1.0))
		yaw = lerp_angle(yaw, _nyaw, minf(dt * 8.0, 1.0))
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i][4] = float(_bursts[i][4]) + dt
		if float(_bursts[i][4]) > (_n("smoke_s") if _bursts[i][2] else (_n("gas_s") if _bursts[i][3] else 3.0)):
			_bursts.remove_at(i)
	if not _shells.is_empty():
		_shells_tick(dt)
		_warn()
	_clouds_tick(dt)
	if dead and _dead_t > 4.0:
		return
	if dead:
		_dead_t += dt
	_hurt = move_toward(_hurt, 0.0, dt * 5.0)
	_mat.set_shader_parameter("hurt", _hurt)
	var w := 0.0 if dead else _wound()
	var fall := smoothstep(0.0, 1.0, _dead_t / 2.0)
	_sacs.set_instance_shader_parameter("glow", w)
	_sacs.scale = Vector3.ONE * (1.0 + 0.02 * sin(_t * 1.3) + 0.22 * w + 0.02 * w * sin(_t * 27.0)) * Vector3(1.0, 1.0 - 0.5 * fall, 1.0)
	for i in _tubes.size():
		_kick[i] = move_toward(_kick[i], 0.0, dt * 2.2)
		var tb := _tubes[i]
		var k := _kick[i]
		tb.set_instance_shader_parameter("glow", maxf(w, k))
		var sway := Basis(Vector3.RIGHT, 0.025 * sin(_t * 0.9 + i * 1.7) + 0.7 * fall * (0.6 + 0.12 * i)) * Basis(Vector3.BACK, 0.025 * cos(_t * 0.7 + i) + 0.35 * fall * (1.0 if i % 2 else -1.0))
		var x := _tube_xf(TUBES[i])
		tb.transform = Transform3D(sway * x.basis * Basis.from_scale(Vector3(1.0 + 0.12 * w + 0.2 * k, 1.0 - 0.06 * w - 0.28 * k, 1.0 + 0.12 * w + 0.2 * k)), x.origin)
	var moved := 0.0 if _last_pos == Vector3.INF else _flat(pos, _last_pos)
	_last_pos = pos
	_walk += moved / size
	var kick := 0.0
	for k in _kick:
		kick = maxf(kick, k)
	# (it hunkers down as it winds up, is driven down by each shot, sinks on its legs when it dies)
	_hull.position = Vector3(0, 0.1 * sin(_t * 1.3) - 0.8 * w - 0.9 * kick * kick - 5.0 * fall, 0)
	_hull.rotation = Vector3(0.0, 0.0, 0.02 * sin(_walk * 1.1) + 0.14 * fall)
	if moved > 0.0001 or fall > 0.0 or _legs_at.distance_squared_to(pos) > 0.01:
		_legs_pose()
	elif moved == 0.0 and _walk != 0.0:
		_walk = 0.0  # (planted: every foot down)
		_legs_pose()


## Thick legs from the hip, one lifted at a time as it shuffles; each let down or up a little to the ground under it.
func _legs_pose() -> void:
	_legs_at = pos
	var fall := smoothstep(0.0, 1.0, _dead_t / 2.0)
	for i in _legs.size():
		var sd := -1.0 if i % 2 == 0 else 1.0
		var lg := _legs[i]
		var hp := Vector3(sd * HIP.x, HIP.y, LEG_Z[i >> 1])
		var g := _at(Vector3(hp.x, 0, hp.z))
		var dy := clampf((Terrain.height(g.x, g.z) - pos.y) / size, -2.0, 2.0)
		var ph := fposmod(_walk * 0.22 + [0.0, 0.5, 0.75, 0.25][i], 1.0) if _walk > 0.0 else 0.5
		var lift := sin(ph / 0.25 * PI) if ph < 0.25 else 0.0
		var sw := lerpf(-1.0, 1.0, ph / 0.25) if ph < 0.25 else lerpf(1.0, -1.0, (ph - 0.25) / 0.75)
		if _walk <= 0.0:
			sw = 0.0
		lg.position = hp + Vector3(0, dy + lift * 1.3, 0)
		lg.basis = Basis(Vector3.BACK, sd * 0.75 * fall) * Basis(Vector3.RIGHT, sw * 0.16) * (Basis(Vector3.UP, PI) if sd < 0.0 else Basis())


func _on_hurt(_part: String, _dmg: float) -> void:
	_hurt = 1.0


func hit(part: String, dmg: float, at: Vector3, dir: Vector3, mine: bool) -> void:
	_hurt = 1.0
	if _log and not dead:
		LogBatch.out("ARTILLERY #%d hit in the %s for %.1f (hp %.0f)" % [net_id, part, dmg, hp])
	super(part, dmg, at, dir, mine)


func _on_die() -> void:
	state = "plant"
	_dead_t = 0.001
	_snd("fort_death", 5.0, pos, 0.9, 2000.0)
	_snd("gore", 6.0, pos, 0.5)
	if Game.gore:
		Game.gore.blood(pos, 16.0)


func _snd(sound: String, db: float, at: Vector3, pitch := 1.0, far := 900.0) -> void:
	if m.sfx == null or m.player == null:
		return
	var d: float = at.distance_to(m.player.pos)
	if d < far:
		m.sfx.play(sound, db, 0.06, d, pitch, 70.0 if far <= 900.0 else 220.0)


## The tone, once a shell, for a pilot who is where one will land.
func _warn() -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive:
		return
	for s in _shells:
		if s["warned"] or float(s["dur"]) - float(s["t"]) > 5.0 or not _under(s, p.pos):
			continue
		s["warned"] = true
		if _tone == null:
			_tone = AudioStreamPlayer.new()
			_tone.bus = Game.alerts_bus()
			_tone.stream = FortClass.warn_wav()
			_tone.volume_db = -6.0
			add_child(_tone)
		if not _tone.playing:
			_tone.play()
		if _log:
			LogBatch.out("ARTILLERY #%d warns this pilot: shell %d in %.1f s, its spot %.0f m off" % [net_id, s["id"], float(s["dur"]) - float(s["t"]), _flat(s["b"], p.pos)])


## The landing spots (not a smoke shell's: nothing in it hurts) and the gas, for the AI wing.
func hazards(out: Array) -> void:
	for s in _shells:
		if s["smoke"] and _n("shell_dmg") <= 0.0:
			continue
		var b: Vector3 = s["b"]
		out.append([b, _reach(s), maxf(float(s["dur"]) - float(s["t"]), 0.0), b.y + _n("shell_radius") + 3.0, false])
	for c in clouds:
		if c["from"] == self and not c["smoke"] and float(c["life"]) - float(c["age"]) > FADE * 0.3:
			out.append([c["at"], float(c["r"]), 0.0, (c["at"] as Vector3).y + float(c["r"]) * GAS_H, false])


## Inside range_min it can't fire: that's the place to fight it from.
func stand_off() -> Vector2:
	return Vector2(0.0, _n("range_min") * 0.8)


func _under(s: Dictionary, p: Vector3) -> bool:
	return _flat(s["b"], p) < _reach(s) + 6.0 and not (s["smoke"] and _n("shell_dmg") <= 0.0)


## Under a shell: INCOMING and the seconds left. Each spot near by: its own seconds over it. In gas: GAS.
func draw_hud(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive or p.phase != "mech":
		return
	var red := Color(1.0, 0.18, 0.15)
	var soon := INF
	for s in _shells:
		var left := maxf(float(s["dur"]) - float(s["t"]), 0.0)
		if _under(s, p.pos):
			soon = minf(soon, left)
		var d := _flat(s["b"], p.pos)
		if d > 500.0:
			continue
		var q: Vector3 = m.hud._proj((s["b"] as Vector3) + Vector3.UP * 7.0)
		if q.z > 0.0 and Rect2(20, 20, w - 40, h - 40).has_point(Vector2(q.x, q.y)):
			var c := Vector2(q.x, q.y)
			ci.draw_colored_polygon(PackedVector2Array([c, c + Vector2(-9, -15), c + Vector2(9, -15)]), red)
			ci.draw_string(f, c + Vector2(-50, -20), "%.1f" % left, HORIZONTAL_ALIGNMENT_CENTER, 100, 15, red)
	if soon < INF:
		_banner(ci, f, w, h * 0.24, "INCOMING  砲撃警報  %.1f" % soon, Color(red, 0.55 + 0.45 * sin(_t * 26.0)))
	elif _in_gas > 0.0:
		_banner(ci, f, w, h * 0.24, "GAS  有毒ガス", Color(0.9, 0.95, 0.3, 0.65 + 0.35 * sin(_t * 12.0)))


static func _banner(ci: CanvasItem, f: Font, w: float, y: float, msg: String, col: Color) -> void:
	var s := Lang.t(msg)
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	ci.draw_string(f, Vector2((w - tw) * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, col)
