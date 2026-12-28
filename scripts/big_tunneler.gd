class_name BigTunneler
extends BigCreature
## THE TUNNELER, a template big BETA for mods (BetaBig; the Developer 2026-12-23: "a tunneling class beta as its lore ... something
## that appears on the map and acts as a spawn point for other beta"): the lore's Carrier-class, a huge blind worm. Its model:
## tools/blender/big_tunneler.py, rigid rings set along a curve (no skeleton), under 10,000 triangles.
##   UNDER   in the ground: not hit, on its way to the next place, a trail of dust over it
##   WARN    under the next place: the ground shakes and heaves up, dust, for warn_s
##   RISE    out of the ground, straight up; anyone over the hole is thrown
##   LAY     it comes down along the ground toward the nearest pilot; anyone under it is thrown
##   OPEN    its mouth open (the weak spot), a batch of BETA out of it every batch_gap_s; after up_s, or flee_k of its hp lost, it goes
##   SHUT    the mouth shut, back down the hole
## Killed, it lies where it is a while, then sinks. Nothing more comes out.
## ITS BETA: the swarm can't make BETA mid-mission. They are formations made with the mission's own, asleep, one a batch (mod_reserve,
## put in the list by big_reserve.gd on every machine alike, so ids agree); let out, one is put in the mouth, woken and sent at
## the nearest pilot, and is the swarm's from there. A guest wakes it when the host moves it (Swarm.apply_blobs).
## Till then they are nobody's: parked in the map's corner, of no nest (no bomb or shell on the hole finds them), and asleep, so no
## sensor, map or count has them. It dies: those never let out are gone, no kills (_never).
## The host runs it; a guest gets the phase and its clock and draws the rest itself.

const MOD_NUMS := {
	"hp": [100, 60000, 3600],
	"size": [0.4, 3.0, 1.0],  # 1: a body 26 m thick, 150 m long
	"warn_s": [2.0, 30.0, 6.0],
	"up_s": [5.0, 180.0, 28.0],  # s with its mouth open
	"down_s": [3.0, 180.0, 14.0],  # s under the ground between places
	"move_r": [0.0, 3000.0, 450.0],  # m: the furthest from one place to the next (0: always the same hole)
	"batch": [4, 40, 20],  # BETA at a time
	"batch_gap_s": [2.0, 60.0, 5.0],
	"total": [0, 480, 160],  # all it can let out
	"alive_max": [10, 240, 120],  # it waits while this many of its own are alive
	"tank": [0.0, 1.0, 0.6],  # the shares of each kind (of their sum)
	"warrior": [0.0, 1.0, 0.35],
	"grappler": [0.0, 1.0, 0.05],
	"cut_dmg": [0.0, 5000.0, 150.0],  # what a heavy cut takes, whatever the hide (in its open mouth mouth_k times it)
	"hide_k": [0.0, 3.0, 0.3],  # the share of a hit's damage the hide takes, and the open mouth
	"mouth_k": [0.0, 10.0, 2.0],
	"flee_k": [0.05, 1.0, 0.34],  # it goes under once it has lost this share of its hp in one visit
	"hit_dmg": [0.0, 100.0, 30.0],  # to a TSF it comes up under or comes down on
}
enum {UNDER, WARN, RISE, LAY, OPEN, SHUT}
const NEST0 := 9000  # its formations' "nest": this + its net id
const PARK := Terrain.HALF - 60.0  # m: where those still in it are, x and z
const LIVE_MAX := 300  # alive at once, of every tunneler's together
const RISE_S := 2.2
const LAY_S := 1.3
const GAPE_S := 0.9
const SHUT_S := 1.1
const SINK_S := 4.5
const CORPSE_S := 25.0
const SEND_V := 13.0  # m/s: a batch's mass on its way (its own legs from ~340 m of a pilot)
# the model, m at size 1 (tools/blender/big_tunneler.py)
const BODY_R := 13.0
const HINGE := Vector3(0.0, 14.2, -15.0)
const GAPE := 1.75  # rad: a jaw plate open
const SEG_N := 13
const SEG_GAP := 11.0
const SEG_0 := 12.0  # the head's middle to the first ring's
const MOUTH := 15.0  # the head's middle to its mouth
# its curves, out of the hole (x: forward, y: up): reared up, and along the ground
const REAR: Array[Vector2] = [Vector2(-8, -70), Vector2(-8, -10), Vector2(-4, 36), Vector2(4, 66)]
const LAID: Array[Vector2] = [Vector2(-14, -70), Vector2(-12, 52), Vector2(14, 12), Vector2(54, 12)]
const CURVE_N := 28

static var _scene: PackedScene

var size := 1.0
var phase := UNDER
var _t := 0.0
var _len := 2.0  # s of this UNDER
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _res: Array = []  # the formations still in it
var _out: Array = []  # [formation, s since it came out]
var _left := 0  # BETA still in it
var _gap := 0.0
var _steer := 0.0
var _moved := false  # (past its first place)
var _lost := 0.0  # hp this visit
var _dead_t := -1.0
var _waits := false  # (told once a visit that it's at alive_max)
# the pose
var _up := 0.0
var _lay := 0.0
var _gape := 0.0
var _posed := Vector4(-1, -1, -1, -1)
var _gy := 0.0  # m: the ground at the mouth over the hole's
var _parts: Array = []
var _head_xf := Transform3D.IDENTITY
# the model
var _model: Node3D
var _head: MeshInstance3D
var _mound: MeshInstance3D
var _segs: MultiMesh
var _jaws: MultiMesh
var _mat: ShaderMaterial
var _fx := 0.0
var _jolt := 0.0
var _hp_seen := 0.0
var _flash := 0.0


static func mod_make(main, d: Dictionary, at: Vector3, face: float, id: int) -> Node3D:
	var w := BigTunneler.new()
	w.setup(main, d, at, face, id)
	w.size = float(d["size"])
	w._from = at
	w._to = at
	w._hp_seen = w.hp
	return w


## The formations it needs, for the mission's list: one a batch, asleep.
static func mod_reserve(d: Dictionary, _at: Vector3, id: int, room: int) -> Array:
	var out: Array = []
	var left := mini(int(d["total"]), room)
	var ks := ["tank", "warrior", "grappler"]
	var sum := 0.0
	for k in ks:
		sum += float(d[k])
	if sum <= 0.0:
		return out
	var owed := {"tank": 0.0, "warrior": 0.0, "grappler": 0.0}  # (carried from batch to batch: one Grappler-class in 20 is still one in 20 of small ones)
	while left > 0:
		var n := mini(int(d["batch"]), left)
		left -= n
		var mix := {}
		var got := {}
		for k in ks:
			owed[k] += n * float(d[k]) / sum
		for i in n:
			var best: String = ks[0]
			for k in ks:
				if owed[k] > owed[best]:
					best = k
			owed[best] -= 1.0
			got[best] = int(got.get(best, 0)) + 1
		for k in got:
			mix[k] = (got[k] + 0.01) / n  # (the swarm takes int(count x share))
		out.append({"wx": PARK, "z": PARK, "rx": 12.0, "rz": 12.0, "count": n, "mix": mix, "drift": 0.0, "asleep": true,
			"nest": NEST0 + id, "pack": 4.2, "dust": 0.3, "big": id})
	return out


func _ready() -> void:
	if Game.swarm != null:
		_res = Game.swarm.nest_blobs(NEST0 + net_id)
	for b in _res:
		_left += (b["creatures"] as Array).size()
		b["nest"] = -1
	if _scene == null:
		_scene = load("res://assets/beta/tunneler/tunneler.glb")
	var src := _scene.instantiate()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/big_tunneler.gdshader")
	if def.get("tint") is Color:
		_mat.set_shader_parameter("tint", def["tint"])
	_model = Node3D.new()
	_model.scale = Vector3.ONE * size
	_model.visible = false
	add_child(_model)
	_head = _one(src, "head")
	_mound = _one(src, "mound")
	_segs = _many(src, "segment", SEG_N)
	_jaws = _many(src, "petal", 6)
	src.free()
	print("TUNNELER #%d: %d BETA in it, %d batches" % [net_id, _left, _res.size()])


func _one(src: Node, n: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = (src.find_child(n, true, false) as MeshInstance3D).mesh
	mi.material_override = _mat
	_model.add_child(mi)
	return mi


func _many(src: Node, n: String, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = (src.find_child(n, true, false) as MeshInstance3D).mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.custom_aabb = AABB(Vector3(-40, -90, -110), Vector3(80, 200, 150))
	_model.add_child(mi)
	return mm


func can_be_hit() -> bool:
	return not dead and _up > 0.15


func solid() -> bool:
	return _up > 0.15


func parts() -> Array:
	return _parts if not _parts.is_empty() else [[pos + Vector3.DOWN * 60.0, 1.0, 0.0, "hide"]]


func net_state() -> Array:
	return [phase, _t, _len, _left]


func net_apply(a: Array) -> void:
	if int(a[0]) != phase:
		_enter(int(a[0]))
	_t = float(a[1])
	_len = float(a[2])
	_left = int(a[3])
	_let_go()


## (a guest) Those the host has let out by now are off its list.
func _let_go() -> void:
	var n := 0
	for b in _res:
		n += (b["creatures"] as Array).size()
	while n > _left and not _res.is_empty():
		var b: Dictionary = _res.pop_front()
		n -= (b["creatures"] as Array).size()
		b["nest"] = NEST0 + net_id
		_out.append([b, 0.0])


# --- the host: its rounds -------------------------------------------------------------------------------------------

func _run(dt: float) -> void:
	_t += dt
	match phase:
		UNDER:
			pos = _from.lerp(_to, smoothstep(0.0, 1.0, _t / _len))
			pos.y = Terrain.height(pos.x, pos.z)
			if _t >= _len:
				pos = _to
				_enter(WARN)
		WARN:
			if _t >= float(def["warn_s"]):
				_enter(RISE)
				_strike(pos, pos, 17.0 * size)
		RISE:
			if _t >= RISE_S:
				_enter(LAY)
		LAY:
			if _t >= LAY_S:
				_enter(OPEN)
				_strike(pos, _ahead(LAID[3].x + MOUTH + 8.0), 15.0 * size)
		OPEN:
			_gap -= dt
			if _gap <= 0.0 and _t > GAPE_S:
				_gap = float(def["batch_gap_s"])
				_let_out()
			if _t >= float(def["up_s"]) or _lost >= hp_max * float(def["flee_k"]):
				print("TUNNELER #%d goes under: %s, hp %.0f, %d left in it" % [net_id, "hurt" if _lost >= hp_max * float(def["flee_k"]) else "its time is up", hp, _left])
				_enter(SHUT)
		SHUT:
			if _t >= SHUT_S + SINK_S:
				_len = float(def["down_s"])
				_from = pos
				_moved = true
				_to = _next_place()
				_enter(UNDER)
	_send(dt)


## (every machine) A phase begun: its sounds and its dust.
func _enter(p: int) -> void:
	phase = p
	_t = 0.0
	_fx = 0.0
	match p:
		WARN:
			_lost = 0.0
			_waits = false
			if not puppet and Game.player != null and (_moved or not _yaw_given()):
				var h := _near(pos)
				if h != Vector3.INF:
					yaw = atan2(-(h.x - pos.x), -(h.z - pos.z))
			_sound("fort_groan", 4.0, 0.5, 400.0)
		RISE:
			_sound("expl_debris", 8.0, 0.6, 300.0)
			_sound("fort_groan", 8.0, 0.65, 400.0)
			_burst(pos, 20.0, 56)
		LAY:
			_gap = 0.5
		OPEN:
			_sound("g_slam", 8.0, 0.6, 300.0)
			_burst(_ahead(LAID[3].x), 18.0, 36)
			_shake(1.6)
		SHUT:
			_sound("fort_groan", 4.0, 0.55, 400.0)
	print("TUNNELER #%d %s at (%.0f, %.0f) t %.1f, hp %.0f%s" % [net_id, ["under", "warning", "rising", "coming down", "open", "shut"][p], pos.x, pos.z, m.mission_t, hp,
		" (a guest's: %d of its batches awake here)" % _out.filter(func(o): return not o[0].get("asleep", false)).size() if puppet else ""])


## Its first place faces the way the mission says ("yaw"), else the nearest pilot (there was none yet when it was made).
func _yaw_given() -> bool:
	var l = m.mission_data.get("big_beta")
	return l is Array and net_id < l.size() and l[net_id] is Dictionary and l[net_id].has("yaw")


## m in front of the hole, on the ground (m at size 1).
func _ahead(d: float) -> Vector3:
	var q := pos + Vector3(-sin(yaw), 0.0, -cos(yaw)) * d * size
	q.y = Terrain.height(q.x, q.z)
	return q


## The nearest human's place, INF none.
func _near(p: Vector3) -> Vector3:
	var best := Vector3.INF
	for h in humans():
		if best == Vector3.INF or p.distance_squared_to(h.pos) < p.distance_squared_to(best):
			best = h.pos
	return best


## Where it comes up next: of a few places within move_r, on dry level ground with nothing built there, the one whose mouth is
## nearest to 160 m from a pilot. None good: the same hole.
func _next_place() -> Vector3:
	var r := float(def["move_r"])
	var best := pos
	var bs := INF
	for i in 24:
		var a := randf() * TAU
		var d := r * sqrt(randf_range(0.1, 1.0))
		var p := pos + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var h := _near(p)
		var fw := Vector3(cos(a), 0.0, sin(a)) if h == Vector3.INF else Vector3(h.x - p.x, 0.0, h.z - p.z).normalized()
		var q := p + fw * (LAID[3].x + MOUTH) * size
		if r <= 0.0 or not Terrain.in_bounds(p.x, p.z) or not Terrain.in_bounds(q.x, q.z) or Terrain.water_depth(p.x, p.z) > 0.3 or Terrain.water_depth(q.x, q.z) > 0.3:
			continue
		p.y = Terrain.height(p.x, p.z)
		var s := absf(Terrain.height(q.x, q.z) - p.y) * 4.0
		if s > 40.0 * size or _built(p) or _built(q):
			continue
		if h != Vector3.INF:
			s += absf(Vector2(h.x - q.x, h.z - q.z).length() - 160.0)
		if s < bs:
			bs = s
			best = p
	return best


func _built(p: Vector3) -> bool:
	return Game.props != null and Game.props.roof_at(p.x, p.z, 1.0e4) != -INF


# --- the host: its BETA ---------------------------------------------------------------------------------------------

func _alive_out() -> int:
	var n := 0
	for o in _out:
		n += Scan.alive_n(Game.swarm, o[0])
	return n


## The next batch: its formation put in the mouth, woken, and sent.
func _let_out() -> void:
	var sw = Game.swarm
	if _res.is_empty() or sw == null or not sw.authority:
		return
	var n: int = (_res[0]["creatures"] as Array).size()
	var mine := _alive_out()
	var every := mine
	for c in all:
		if c != self and c is BigTunneler:
			every += (c as BigTunneler)._alive_out()
	if mine + n > int(def["alive_max"]) or every + n > LIVE_MAX:
		if not _waits:
			_waits = true
			print("TUNNELER #%d waits: %d of its BETA alive (%d of every tunneler's)" % [net_id, mine, every])
		return
	var b: Dictionary = _res.pop_front()
	_left -= n
	var at := _ahead(LAID[3].x + MOUTH - 9.0)
	var a := yaw + randf_range(-0.4, 0.4)
	var way := Vector3(-sin(a), 0.0, -cos(a))
	sw.move_formation(b, at)
	at = b["pos"]
	sw._face_mass(b, a)
	for c: Dictionary in b["creatures"]:
		var i := int(c["id"])
		if sw._alive[i] != 0 and sw._det[i] == 0:
			var o: Vector3 = sw._off[i]
			sw._pos[i] = Vector3(at.x + o.x, at.y, at.z + o.z)
	b["asleep"] = false
	b["nest"] = NEST0 + net_id
	b["vel"] = way * SEND_V
	var node: Node3D = b["node"]
	node.visible = true
	node.reset_physics_interpolation()
	_out.append([b, 0.0])
	_sound("beta_squelch", 4.0, 0.7, 150.0)
	print("TUNNELER #%d lets out %d at (%.0f, %.0f) t %.1f: %d of its own alive, %d left in it" % [net_id, n, at.x, at.z, m.mission_t, mine + n, _left])


## Once a second: each batch's mass on toward the nearest pilot (straight out of the mouth for its first 3 s).
func _send(dt: float) -> void:
	if _out.is_empty():
		return
	_steer += dt
	if _steer < 1.0:
		return
	for i in range(_out.size() - 1, -1, -1):
		var b: Dictionary = _out[i][0]
		var was: float = _out[i][1]
		_out[i][1] += _steer
		if was < 8.0 and _out[i][1] >= 8.0:
			print("TUNNELER #%d a batch 8 s on: %d alive, %d off hunting, its mass %.0f m from the hole" % [net_id, Scan.alive_n(Game.swarm, b),
				(b["creatures"] as Array).filter(func(c): return Swarm.balive(c) and Swarm.bdet(c)).size(), pos.distance_to(b["pos"])])
		if Scan.alive_n(Game.swarm, b) == 0:
			b["vel"] = Vector3.ZERO
			_out.remove_at(i)
			continue
		var h := _near(b["pos"])
		if _out[i][1] < 3.0 or h == Vector3.INF:
			continue
		var to := Vector3(h.x - b["pos"].x, 0.0, h.z - b["pos"].z)
		b["vel"] = to.normalized() * SEND_V if to.length() > 25.0 else Vector3.ZERO
	_steer = 0.0


# --- its blows -------------------------------------------------------------------------------------------------------

## The pilots within r of the line a-b, low enough: thrown off it.
func _strike(a: Vector3, b: Vector3, r: float) -> void:
	for h in humans():
		var p: Vector3 = h.pos
		var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0.0, p.z), Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z))
		var off := Vector3(p.x - q.x, 0.0, p.z - q.z)
		if off.length() > r or p.y - Terrain.height(p.x, p.z) > 34.0 * size:
			continue
		if off.length() < 0.5:
			off = Vector3(cos(yaw), 0.0, -sin(yaw))
		blow(h, [off.normalized(), float(def["hit_dmg"])])


## Where it's coming up, then where it's coming down, for the AI wing.
func hazards(out: Array) -> void:
	if dead or not (phase == WARN or phase == RISE):
		return
	var top := pos.y + 34.0 * size
	if phase == WARN:
		out.append([pos, 17.0 * size, maxf(float(def["warn_s"]) - _t, 0.0), top, false])
		return
	var reach := LAID[3].x + MOUTH + 8.0
	for k in 4:
		out.append([_ahead(reach * float(k) / 3.0), 15.0 * size, maxf(RISE_S + LAY_S - _t, 0.0), top, false])


func on_blow(b: Array) -> void:
	var p: PilotMech = m.player
	if p == null or not p.alive or float(b[1]) <= 0.0:
		return
	print("TUNNELER #%d struck you: %.0f" % [net_id, float(b[1])])
	p.note_hit(def["name"])
	m._on_player_hit("torso", float(b[1]), "tunneler")
	p.throw_tumble((b[0] as Vector3) * 24.0 + Vector3.UP * 14.0, 2.6 if randf() < 0.5 else -2.6, 1.1, def["name"])
	p.jolt.emit(2.4)
	if m.sfx:
		m.sfx.play("g_slam_hit", 5.0, 0.06)


func _on_hurt(_part: String, dmg: float) -> void:
	_lost += dmg


func _on_die() -> void:
	_dead_t = 0.0
	_sound("fort_death", 8.0, 0.7, 500.0)
	print("TUNNELER #%d dead t %.1f: %d BETA never came out" % [net_id, m.mission_t, _left])
	_never()


## (every machine) Those never let out: gone, with no kill, no body and no word to anyone (as Swarm.vaporise_groups does a dormant
## formation), so nothing that counts the living waits for them.
func _never() -> void:
	for b in _res:
		for c: Dictionary in b["creatures"]:
			if Swarm.balive(c):
				Swarm.set_balive(c, false)
				Swarm.set_bdet(c, true)
				Swarm.set_bpos(c, (b["pos"] as Vector3) + Swarm.boff(c))
		b["gone"] = true
		(b["node"] as Node3D).visible = false
	_res.clear()  # (_left stays: the host's last word tells a guest how many to take)


# --- every machine: the look of it ----------------------------------------------------------------------------------

func _draw_tick(dt: float) -> void:
	if puppet and not dead and awake:
		_t += dt  # (between the host's words)
	var heave := 0.0
	if dead:
		_dead_t += dt
		_lay = move_toward(_lay, 1.0, dt / LAY_S)
		_gape = move_toward(_gape, 0.7, dt * 0.5)
		_up = minf(_up, 1.0 - smoothstep(CORPSE_S, CORPSE_S + 10.0, _dead_t))
		heave = 1.0 if _up > 0.0 else 0.0
	else:
		match phase:
			UNDER:
				_up = 0.0
			WARN:
				_up = 0.0
				_lay = 0.0
				_gape = 0.0
				heave = clampf(_t / float(def["warn_s"]), 0.0, 1.0) * 0.5
			RISE:
				var k := clampf(_t / RISE_S, 0.0, 1.0)
				_up = 1.0 - (1.0 - k) * (1.0 - k)
				heave = lerpf(0.5, 1.0, minf(k * 3.0, 1.0))
			LAY:
				_up = 1.0
				var k := clampf(_t / LAY_S, 0.0, 1.0)
				_lay = k * k * k
				heave = 1.0
			OPEN:
				_up = 1.0
				_lay = 1.0
				_gape = smoothstep(0.0, GAPE_S, _t) * (1.0 + 0.05 * sin(_t * 2.1))
				heave = 1.0
			SHUT:
				_lay = 1.0
				_gape = 1.0 - smoothstep(0.0, SHUT_S, _t)
				_up = 1.0 - smoothstep(SHUT_S, SHUT_S + SINK_S, _t)
				heave = 1.0 - 0.9 * smoothstep(SHUT_S, SHUT_S + SINK_S, _t)
		_warn_fx(dt)
	_model.visible = heave > 0.0
	if not _model.visible:
		_parts = []
		_posed.x = -1.0
		return
	var now := Vector4(_up, _lay, _gape, yaw)
	if now != _posed:
		_posed = now
		_pose()
	_mound.scale = Vector3(1.0, maxf(heave, 0.02), 1.0)
	if hp < _hp_seen:
		_flash = 1.0
	_hp_seen = hp
	if _flash > 0.0:
		_flash = maxf(_flash - dt * 6.0, 0.0)
		_mat.set_shader_parameter("hurt", _flash * 0.5)


## The ground before and as it comes: the dust over its way, the shaking and heaving where it will come up.
func _warn_fx(dt: float) -> void:
	if phase > RISE or not awake or Game.gore == null:
		return
	_fx -= dt
	_jolt -= dt
	var k := clampf(_t / float(def["warn_s"]), 0.2, 1.0) if phase == WARN else 1.0 if phase == RISE else 0.3
	if _fx <= 0.0:
		_fx = 0.35 if phase == UNDER else 0.12
		for i in (1 if phase == UNDER else 3 if phase == WARN else 6):
			var a := randf() * TAU
			var r := randf_range(2.0, 24.0 * k) * size
			var q := pos + Vector3(cos(a) * r, 0.0, sin(a) * r)
			q.y = Terrain.height(q.x, q.z)
			_puff(q, 5.0 * size * (0.6 + k), (5.0 + 9.0 * k) * (1.8 if phase == RISE else 1.0))
			if phase != UNDER:
				Game.gore.dirt(q, 5.0 if phase == WARN else 9.0 * size, 2)
	if _jolt <= 0.0 and phase == WARN:
		_jolt = 0.4
		_shake(0.2 + 0.5 * k)


func _puff(q: Vector3, s: float, v: float, out := Vector3.ZERO) -> void:
	Game.gore.drop(q + Vector3.UP, out + Vector3(randf_range(-2, 2), v, randf_range(-2, 2)), s, randf_range(1.2, 2.0), Color(0.55, 0.47, 0.37, 0.4), 1.8, 1.4, 0.0, q.y, 0.1)


func _burst(at: Vector3, r: float, n: int) -> void:
	if Game.gore == null:
		return
	for i in n:
		var a := randf() * TAU
		var o := Vector3(cos(a), 0.0, sin(a))
		var q := at + o * r * size * randf_range(0.5, 1.2)
		q.y = Terrain.height(q.x, q.z)
		if i % 2 == 0:
			_puff(q, randf_range(10.0, 16.0) * size, randf_range(16.0, 42.0))
		else:
			_puff(q, randf_range(8.0, 13.0) * size, randf_range(2.0, 6.0), o * randf_range(14.0, 30.0))  # (low, rolling out)
		if i % 4 == 0:
			Game.gore.dirt(q + Vector3.UP * randf_range(2.0, 14.0) * size, 11.0 * size, 7)


## The ground's shaking in this machine's seat: on its feet, within 500 m.
func _shake(s: float) -> void:
	var p: PilotMech = m.player
	if p != null and p.alive and p.grounded:
		var k := 1.0 - p.pos.distance_to(pos) / (500.0 * maxf(size, 1.0))
		if k > 0.0:
			p.jolt.emit(s * k)


func _sound(s: String, db: float, pitch: float, fall: float) -> void:
	if m.sfx != null and m.player != null:
		m.sfx.play(s, db, 0.05, (m.player.pos as Vector3).distance_to(pos), pitch, fall)


## Its rings, head and jaws along the curve, and the spheres a round meets.
func _pose() -> void:
	_gy = (_ahead(LAID[3].x).y - pos.y) / size
	var pts := PackedVector2Array()
	var c: Array[Vector2] = []
	for i in 4:
		c.append(REAR[i].lerp(LAID[i] + (Vector2(0.0, _gy) if i > 1 else Vector2.ZERO), _lay))
	for i in CURVE_N + 1:
		pts.append(c[0].bezier_interpolate(c[1], c[2], c[3], float(i) / CURVE_N))
	var ln := PackedFloat32Array([0.0])
	for i in CURVE_N:
		ln.append(ln[i] + pts[i].distance_to(pts[i + 1]))
	var s := ln[CURVE_N] * _up
	_head_xf = _on_curve(pts, ln, s)
	_head.transform = _head_xf
	var wb := Basis(Vector3.UP, yaw) * size
	_parts = [[pos + wb * (_head_xf * Vector3(0, 0, 1.0)), BODY_R * 1.08 * size, float(def["hide_k"]), "hide"]]
	for i in SEG_N:
		var d := s - SEG_0 - SEG_GAP * i
		var xf := _on_curve(pts, ln, d)
		_segs.set_instance_transform(i, xf)
		if xf.origin.y > -BODY_R * 0.7:
			_parts.append([pos + wb * xf.origin, BODY_R * size, float(def["hide_k"]), "hide"])
	for i in 6:
		_jaws.set_instance_transform(i, _head_xf * Transform3D(Basis(Vector3.BACK, TAU * i / 6.0)) * Transform3D(Basis(Vector3.RIGHT, GAPE * _gape), HINGE))
	if _gape > 0.5:
		_parts.append([pos + wb * (_head_xf * Vector3(0, 0, -MOUTH - 1.0)), BODY_R * 0.85 * size, float(def["mouth_k"]), "mouth"])


## The place d m along the curve (before its start: straight down from it), its front along it.
func _on_curve(pts: PackedVector2Array, ln: PackedFloat32Array, d: float) -> Transform3D:
	var p := pts[0] + Vector2(0.0, d)
	var way := Vector2.DOWN  # (Vector2.DOWN is +y: up here)
	if d > 0.0:
		var i := 1
		while i < ln.size() - 1 and ln[i] < d:
			i += 1
		way = (pts[i] - pts[i - 1]).normalized()
		p = pts[i - 1] + way * (d - ln[i - 1])
	var z := Vector3(0.0, -way.y, way.x)
	return Transform3D(Basis(Vector3.RIGHT, z.cross(Vector3.RIGHT), z), Vector3(0.0, p.y, -p.x))
