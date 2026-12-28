class_name BigCreature
extends Node3D
## A BIG BETA's common part (BetaBig; the tunneler and the spitter extend it): hit volumes, rounds, blasts and blades into it, its
## death, and the net: the host runs it, a guest's copy is a puppet moved by the host's word.
## A creature fills in: parts() (its spheres now), _run(dt) (the host's: its fight), _draw_tick(dt) (every machine: its model),
## net_state() / net_apply(a) (what a guest needs), on_blow(b) (the host's word that it struck THIS machine's pilot), _on_hurt, _on_die.

const NET_HZ := 12.0
const SLUG_HIT := 45.0  # a 120 mm slug (its own SLUG_DMG kills anything: as AlphaTank's)
const HIT_MAX := 500.0  # the most one guest's hit can do

static var all: Array = []
static var _wired: Object = null  # the main the net's word is wired for

var m
var def := {}
var net_id := 0
var hp := 1000.0
var hp_max := 1000.0
var dead := false
var awake := true
var pos := Vector3.ZERO
var yaw := 0.0
var puppet := false
var _net_t := 0.0
var _hurt_by_me := false


func setup(main, d: Dictionary, at: Vector3, face_yaw: float, id: int) -> void:
	m = main
	def = d
	net_id = id
	hp = float(d.get("hp", 1000.0))
	hp_max = hp
	pos = at
	yaw = face_yaw
	awake = float(d.get("wake_r", 0.0)) <= 0.0
	puppet = Net.online() and not Net.is_host()
	position = pos
	rotation.y = yaw


func _enter_tree() -> void:
	all.append(self)
	add_to_group("sword_target")
	if _wired != m:
		_wired = m
		Net.sortie_ev.connect(_on_ev.bind(m))


func _exit_tree() -> void:
	all.erase(self)
	if _wired == m and all.is_empty():
		_wired = null
		for c in Net.sortie_ev.get_connections():
			if (c["callable"] as Callable).get_method() == &"_on_ev":
				Net.sortie_ev.disconnect(c["callable"])


# --- for the creature to fill in ---
## Its hit spheres now: [[centre (world), radius, damage share, part name], ...].
func parts() -> Array:
	return [[pos + Vector3.UP * 4.0, 5.0, 1.0, "body"]]
func can_be_hit() -> bool:  # (false: under the ground)
	return not dead
func solid() -> bool:  # (true: a TSF bumps off its spheres, Props.collide)
	return false
func _run(_dt: float) -> void:
	pass
func _draw_tick(_dt: float) -> void:
	pass
func net_state() -> Array:
	return []
func net_apply(_a: Array) -> void:
	pass
func on_blow(_b: Array) -> void:
	pass
func draw_hud(_ci: CanvasItem, _f: Font, _w: float, _h: float) -> void:  # (its warnings, drawn with the Fort-class's: hud.gd)
	pass
func hazards(_out: Array) -> void:  # (the ground the AI wing stays off: WingHazards' entries, added to the list)
	pass
func aims_at(_who: Object) -> bool:  # (its blow is coming down on this one now, and following it)
	return false
func stand_off() -> Vector2:  # (m from it the AI wing fights it at: nearest, furthest)
	return Vector2(0.0, INF)
func _on_hurt(_part: String, _dmg: float) -> void:
	pass
func _on_die() -> void:
	pass


func centre() -> Vector3:
	return parts()[0][0]


func _process(dt: float) -> void:
	if not puppet and not dead:
		if not awake:
			var r := float(def.get("wake_r", 0.0))
			for h in humans():
				awake = awake or (h.pos as Vector3).distance_to(pos) < r
		if awake:
			_run(dt)
	_draw_tick(dt)
	position = pos
	rotation.y = yaw
	if not puppet and Net.online():
		_net_t -= dt
		if _net_t <= 0.0:
			_net_t = 1.0 / NET_HZ
			_tell()


## The human pilots alive and in their machines (the host's own and the guests').
func humans() -> Array:
	var out: Array = []
	if m.player != null and m.player.alive:
		out.append(m.player)
	for s in m.remotes:
		if Net.is_human(s) and is_instance_valid(m.remotes[s]) and m.remotes[s].alive:
			out.append(m.remotes[s])
	return out


## The host: it struck this human. Its own pilot at once, a guest's on their machine: on_blow(b) there.
func blow(who: Object, b: Array) -> void:
	if who == m.player:
		on_blow(b)
	elif int(who.get("slot")) > 0:
		Net.send_sortie_ev("big", {"id": net_id, "blow": b}, int(who.get("slot")))


func _tell() -> void:
	Net.send_sortie_ev("big", {"id": net_id, "p": pos, "y": yaw, "hp": hp, "d": dead, "a": awake, "st": net_state()})


static func draw_all(ci: CanvasItem, f: Font, w: float, h: float) -> void:
	for c in all:
		if is_instance_valid(c) and not c.dead:
			c.draw_hud(ci, f, w, h)


static func by_id(id: int) -> BigCreature:
	for b in all:
		if is_instance_valid(b) and b.net_id == id:
			return b
	return null


static func _on_ev(kind: String, d: Variant, _from: int, _main) -> void:
	if not d is Dictionary:
		return
	if kind == "big" and not Net.is_host():
		var b := by_id(int(d.get("id", -1)))
		if b == null:
			return
		if d.has("blow"):
			b.on_blow(d["blow"])
			return
		b.pos = d["p"]
		b.yaw = float(d["y"])
		b.hp = float(d["hp"])
		b.awake = bool(d["a"])
		b.net_apply(d["st"])
		if bool(d["d"]) and not b.dead:
			b._die()
	elif kind == "cq" and Net.is_host() and str(d.get("op", "")) == "bbh":  # (a guest's hit on it)
		var b := by_id(int(d.get("id", -1)))
		var at = d.get("at")
		var dir = d.get("dir")
		var dmg := float(d.get("dmg", 0.0))
		if b != null and is_finite(dmg) and at is Vector3 and dir is Vector3 and at.is_finite() and dir.is_finite():
			b.hit(str(d.get("part", "body")), clampf(dmg, 0.0, HIT_MAX), at, dir, false)


# --- rounds, blasts, blades ---
## The first one a round from a to b goes into: [it, part, the point], or [].
static func trace_all(a: Vector3, b: Vector3) -> Array:
	var best: Array = []
	var bt := INF
	var d := b - a
	var l2 := maxf(d.length_squared(), 1e-8)
	for c in all:
		if not is_instance_valid(c) or not c.can_be_hit():
			continue
		for p in c.parts():
			var t := clampf(((p[0] as Vector3) - a).dot(d) / l2, 0.0, 1.0)
			var q := a + d * t
			if t < bt and q.distance_to(p[0]) < float(p[1]):
				bt = t
				best = [c, String(p[3]), q]
	return best


## A TSF (feet at p, `radius` round, `h` tall) against the solid ones: the push out of the deepest sphere, as FortClass.collide_all.
static func collide_all(p: Vector3, radius: float, h: float) -> Vector3:
	var out := Vector3.ZERO
	var deep := 0.0
	for c in all:
		if not is_instance_valid(c) or not c.solid():
			continue
		for s in c.parts():
			var o: Vector3 = s[0]
			var v := Vector3(p.x, clampf(o.y, p.y, p.y + h), p.z) - o
			var gap := float(s[1]) + radius - v.length()
			if gap > deep:
				deep = gap
				out = (v.normalized() if v.length() > 0.1 else Vector3.UP) * gap
	return out


# --- what the AI wing and missiles go for: every big one, a mod's Alphas (AlphaTank) with them ---
## Those that can be hit now. The Alpha in BEACHHEAD's cavern (no mod_id) is never one of them.
static func marks() -> Array:
	var out: Array = []
	for c in all:
		if markable(c):
			out.append(c)
	for a in AlphaTank.all:
		if markable(a):
			out.append(a)
	return out


static func markable(c) -> bool:
	if not is_instance_valid(c):
		return false
	return (c as BigCreature).can_be_hit() if c is BigCreature else c.mod_id != "" and not c.dead and not c.withdrawn


## Where to shoot it from `eye`: the middle of its softest part that nothing else of it stands in front of.
static func soft_at(c, eye: Vector3) -> Vector3:
	if not c is BigCreature:
		return c.centre()
	var ps: Array = (c as BigCreature).parts()
	var out: Vector3 = ps[0][0]
	var best := -1.0
	for p in ps:
		if float(p[2]) <= best:
			continue
		var d: Vector3 = (p[0] as Vector3) - eye
		var l2 := maxf(d.length_squared(), 1e-6)
		var clear := true
		for o in ps:
			var t := ((o[0] as Vector3) - eye).dot(d) / l2
			if not is_same(o, p) and t > 0.0 and t < 1.0 and (eye + d * t).distance_to(o[0]) < float(o[1]):
				clear = false
				break
		if clear:
			best = float(p[2])
			out = p[0]
	return out


## The first of them from a to b (ProjectilePass's missiles, shells and beams): [it, part, the point], or [].
static func trace_marks(a: Vector3, b: Vector3) -> Array:
	var h := trace_all(a, b)
	if h.is_empty() and not AlphaTank.all.is_empty():
		var ah: Array = AlphaTank.trace_all(a, b)
		if not ah.is_empty() and markable(ah[0]):
			return [ah[0], ah[1], ah[2]]
	return h


## The native tracer's hand-back spheres (weapons.gd _trn_ctx).
static func spheres(hc: PackedVector3Array, hr: PackedFloat32Array) -> void:
	for c in all:
		if is_instance_valid(c) and c.can_be_hit():
			for p in c.parts():
				hc.append(p[0])
				hr.append(float(p[1]) + 2.0)


## A burst (the host's, Swarm.splash_hit).
static func splash_all(at: Vector3, radius: float, dmg: float) -> void:
	for c in all.duplicate():
		if not is_instance_valid(c) or not c.can_be_hit():
			continue
		var near := INF
		var pn := ""
		for p in c.parts():
			var g := at.distance_to(p[0]) - float(p[1])
			if g < near:
				near = g
				pn = p[3]
		if near < radius:
			c.hit(pn, dmg * (1.0 - 0.6 * clampf(near / maxf(radius, 0.1), 0.0, 1.0)), at, (c.centre() - at).normalized(), false)


## dmg before the part's share. mine: this machine's pilot did it.
func hit(part: String, dmg: float, at: Vector3, dir: Vector3, mine: bool) -> void:
	if dead or dmg <= 0.0:
		return
	if Game.gore:
		Game.gore.spurt(at, dir, 2.0)
	_hurt_by_me = _hurt_by_me or mine
	if puppet:
		if mine and Game.swarm != null:
			Game.swarm.cq_send("bbh", {"id": net_id, "part": part, "dmg": dmg, "at": at, "dir": dir})
		return
	var k := 1.0
	for p in parts():
		if String(p[3]) == part:
			k = float(p[2])
			break
	hp -= dmg * k
	awake = true
	if hp <= 0.0:
		_die()
	else:
		_on_hurt(part, dmg * k)


func sword_test(b: PackedVector3Array, _a: PackedVector3Array) -> Dictionary:
	if not can_be_hit():
		return {}
	for p in parts():
		for i in b.size() - 1:
			var q := Geometry3D.get_closest_point_to_segment(p[0], b[i], b[i + 1])
			if q.distance_to(p[0]) < float(p[1]) + 0.5:
				return {"part": p[3], "at": q}
	return {}


## A blade goes through the hide a round glances off: a heavy cut takes "cut_dmg" of its hp whatever its hide_k (a weak spot more, by
## its share), a quick one, a stab or a fist its part of that. A hide of 0 is nothing's to hurt.
func sword_hit(h: Dictionary, way: Vector3, dmg: float, _by, _what := "cut") -> String:
	var k := 1.0
	for p in parts():
		if String(p[3]) == String(h["part"]):
			k = float(p[2])
			break
	var cut := dmg / SwordCqb.SLASH_DMG * float(def.get("cut_dmg", 100.0))
	hit(String(h["part"]), cut / clampf(k, 0.05, 1.0), h["at"], way.normalized(), true)
	return "%s DOWN" % def["name"] if dead else "%s HIT" % def["name"]


func _die() -> void:
	dead = true
	hp = 0.0
	remove_from_group("sword_target")
	print("BIG BETA: %s #%d dead" % [def.get("id", "?"), net_id])
	_on_die()
	if not puppet and Net.online():
		_tell()
