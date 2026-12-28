class_name BetaFeed
extends Node
## THE FEEDING (the Developer 2026-11-12: "they grab them by the arms and feed them into their mouth chomping away for
## ~3 chomps. The body should not be visible after"): the one shared system for a Soldier- or Tank-class eating a
## person (REFUGEE's EvacPressure.feed, the debug scenes' "eat"). start() turns the BETA to face the person and plays its
## feed cycle (anim level 5: tools/blender/soldier_v2_anim.py / tank_v2_anim.py pose_feed, swarm.gdshader SV_FEED /
## TV_FEED, one-shot from the level's change); the person (an EvacCrowd figure taken out of its clump, or a corpse) is
## held between the hands along the cycle's own track (the VAT pack's cycles.json "feed": per frame the hold and the
## mouth, the person's tilt, when the hands close, the chomps), tipped head first into the mouth, and a third of them
## bitten off at each chomp (blood at the mouth); after the third nothing is left. Then the BETA goes back to what it
## was doing. Local to each machine (the crowds are), the host's feeders only.

const H := 1.75  # m, a person (the civilian figure's height)
## What's left of them after each chomp (m from the feet; the Developer 2026-11-12: "no head, half torso etc"): the head,
## then the chest and arms, then the rest.
const CUTS := [1.75, 1.42, 0.9, 0.0]
const HEAD := 0.7  # m from the hold (the chest) to the top of the head


## One feeding under way. Typed (2026-11-16; it was a Dictionary of 17 text keys): a misspelt field is a parse error,
## not a silent null at run time. The creature c stays a Dictionary: Swarm and the C++ core share it.
class Feeding:
	var c: Dictionary  # the eater (a swarm creature)
	var t0 := 0.0  # BetaFeed._t at the start
	var dur := 4.0  # s, the feed cycle (the track's "len")
	var grab := 0.17  # 0..1 through the cycle: the hands close
	var bites_at := PackedFloat64Array()  # 0..1: each chomp
	var grip := PackedVector3Array()  # per frame: the hold (the hands), the eater's space, unscaled
	var mouth := PackedVector3Array()  # per frame: the mouth
	var tilt := PackedFloat64Array()  # per frame: 0 upright .. 1 tipped head first into the mouth
	var k := 1.0  # the eater's size (Swarm.SIZE_K)
	var stand := Vector3.ZERO  # where the person stood
	var p0 := Vector3.ZERO  # the eater, at the start
	var p1 := Vector3.ZERO  # ... and where it steps to so its hands reach
	var u := 0.0  # 0..1 through the cycle, this frame
	var bites := 0  # chomps so far
	var stepped := false
	var gone := false  # nothing left to hold
	var own_inert := false  # this feeding made c inert (and lifts it after)
	# Who's held: a crowd figure ...
	var crowd: EvacCrowd = null
	var fig := -1
	var dead := false  # (a body taken up: limp)
	# ... or a node (a pilot on foot)
	var on_node := false
	var node: Node3D = null
	var free_after := false

	## What's left of them now (m from the feet).
	func left() -> float:
		return CUTS[mini(bites, CUTS.size() - 1)]

	## The person's thing is gone (the crowd or the node freed under us).
	func lost() -> bool:
		return not is_instance_valid(node) if on_node else not is_instance_valid(crowd)


static var _inst: BetaFeed = null
var _list: Array[Feeding] = []
var _t := 0.0  # (game time, as the shader's beta_t runs: never the wall clock)


## The feeding track of that kind ({} none: the feed isn't baked, or not this kind).
static func track(kind: String) -> Dictionary:
	if not kind in ["warrior", "tank"]:
		return {}
	var v := Vat.fetch("tank" if kind == "tank" else "soldier")
	if v.is_empty():
		return {}
	return (v["info"] as Dictionary).get("feed", {})


## c (a live Soldier- or Tank-class of the swarm) eats crowd's figure fig (EvacCrowd.take). False: it can't (then the
## figure is put back nowhere: the caller's to release).
static func start(c: Dictionary, crowd: EvacCrowd, fig: int) -> bool:
	if crowd == null or fig < 0:
		return false
	var e := Feeding.new()
	e.crowd = crowd
	e.fig = fig
	e.dead = crowd.last_take_dead
	return _begin(c, crowd.fig_pos(fig), e)


## c eats the person a Node3D stands for (a pilot on foot: LastResort.eaten's PilotFigure), its parent in world space
## (the world root); hidden at the last chomp, freed at the end if free_after.
static func start_node(c: Dictionary, node: Node3D, free_after := true) -> bool:
	if node == null:
		return false
	var e := Feeding.new()
	e.on_node = true
	e.node = node
	e.free_after = free_after
	return _begin(c, node.position, e)


static func _begin(c: Dictionary, stand: Vector3, e: Feeding) -> bool:
	if Game.swarm == null or not Swarm.balive_or(c, false):
		return false
	var info := track(String(Swarm.bkind_or(c, "")))
	if info.is_empty():
		return false
	if _inst == null or not is_instance_valid(_inst):
		_inst = BetaFeed.new()
		_inst.name = "BetaFeed"
		(Engine.get_main_loop() as SceneTree).current_scene.add_child(_inst)
	e.dur = float(info.get("len", 4.0))
	e.grab = float(info.get("grab", 0.17))
	e.bites_at = PackedFloat64Array(info["bites"])
	e.grip = _vecs(info["grip"])
	e.mouth = _vecs(info["mouth"])
	e.tilt = PackedFloat64Array(info["tilt"])
	var cp: Vector3 = Swarm.bpos(c)
	Swarm.set_byaw(c, atan2(-(stand.x - cp.x), -(stand.z - cp.z)))  # (its front, -z, at the person)
	# (the Developer 2026-11-12: "grab someone that is within arms reach and bring it to them": over the reach it steps
	# to where its hands close on the person, the hold at the grab frame that far in front of it, then pulls them in)
	var k := float(Swarm.SIZE_K.get(String(Swarm.bkind(c)), 1.0))
	var gp := _at(e.grip, e.grab)
	var reach_d := Vector2(gp.x, gp.z).length() * k
	var dir := Vector3(stand.x - cp.x, 0.0, stand.z - cp.z)
	dir = dir.normalized() if dir.length() > 0.05 else Basis(Vector3.UP, float(Swarm.byaw(c))) * Vector3.FORWARD
	var p1 := stand - dir * reach_d
	p1.y = Terrain.height(p1.x, p1.z)
	e.own_inert = not Swarm.binert(c)
	Swarm.set_binert(c, true)
	c["feed"] = true
	c["feed_hold"] = true  # (Swarm._anim_step: level 5, the feed cycle)
	Game.swarm._place(c)
	Game.swarm._anim_set(c, 5)
	e.c = c
	e.t0 = _inst._t
	e.k = k
	e.stand = stand
	e.p0 = cp
	e.p1 = p1
	_inst._list.append(e)
	_inst._hold(e, Transform3D(Basis(Vector3.UP, float(Swarm.byaw(c))), stand))
	return true


## Is c eating someone now (and how far through: 0..1; -1 not).
static func progress(c: Dictionary) -> float:
	if _inst == null or not is_instance_valid(_inst):
		return -1.0
	for e in _inst._list:
		if e.c == c:
			return clampf((_inst._t - e.t0) / e.dur, 0.0, 1.0)
	return -1.0


func _hold(e: Feeding, xf: Transform3D) -> void:
	if e.on_node:
		if is_instance_valid(e.node):
			e.node.transform = xf
	else:
		# (alive: fighting once it's in the hands, weaker at each bite; a body taken up: limp)
		var grabbed := e.u >= e.grab - 0.03
		var st := -1.0 if not grabbed else (0.0 if e.dead else maxf(1.0 - 0.3 * e.bites, 0.1))
		e.crowd.hold(e.fig, xf, st, e.dead, e.left())


func _gone(e: Feeding) -> void:
	if e.gone:
		return
	e.gone = true
	if e.on_node:
		if is_instance_valid(e.node):
			e.node.visible = false
	elif is_instance_valid(e.crowd):
		e.crowd.release(e.fig)


## How many are being eaten now.
static func count() -> int:
	return _inst._list.size() if _inst != null and is_instance_valid(_inst) else 0


func _process(dt: float) -> void:
	_t += dt
	var now := _t
	for i in range(_list.size() - 1, -1, -1):
		if _step(_list[i], now):
			_list.remove_at(i)


## One feeding's frame; true when it's over.
func _step(e: Feeding, now: float) -> bool:
	var c := e.c
	if e.lost():
		_end(e)
		return true
	var u := (now - e.t0) / e.dur
	e.u = u
	if not Swarm.balive(c) or u >= 1.0:
		_gone(e)  # (its eater killed mid-meal: what's left goes with it)
		_end(e)
		return true
	var grab := e.grab
	if u <= grab + 0.05 and not e.stepped:
		Swarm.set_bpos(c, e.p0.lerp(e.p1, smoothstep(0.0, grab, u)))
		Game.swarm._place(c)
		e.stepped = u > grab
	while e.bites < e.bites_at.size() and u >= e.bites_at[e.bites]:
		e.bites += 1
		_bite(e, e.bites >= e.bites_at.size())
	if e.gone:
		return false
	var cp: Vector3 = Swarm.bpos(c)
	var yb := Basis(Vector3.UP, float(Swarm.byaw(c)))
	var ground := Vector3(cp.x, Terrain.height(cp.x, cp.z), cp.z)
	var hold: Vector3 = ground + yb * (_at(e.grip, u) * e.k)
	var mouth: Vector3 = ground + yb * (_at(e.mouth, u) * e.k)
	var tilt := _f(e.tilt, u)
	var to_mouth := (mouth - hold).normalized() if (mouth - hold).length() > 0.05 else Vector3.UP
	var up := Vector3.UP.slerp(to_mouth, clampf(tilt, 0.0, 1.0)).normalized()
	var top := (hold + up * HEAD).lerp(mouth, tilt)
	var feet := top - up * e.left()  # (what's left, its bitten end in the mouth)
	var in_hands := smoothstep(grab - 0.05, grab + 0.05, u)
	feet = e.stand.lerp(feet, in_hands)
	up = Vector3.UP.slerp(up, in_hands).normalized()
	var face := (Vector3(cp.x, 0, cp.z) - Vector3(feet.x, 0, feet.z))
	var x := up.cross(face.normalized() if face.length() > 0.01 else Vector3.FORWARD)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	var z := x.cross(up).normalized()
	_hold(e, Transform3D(Basis(x, up, z), feet))
	return false


## A chomp: blood at the mouth; the last, the person gone.
func _bite(e: Feeding, last: bool) -> void:
	var c := e.c
	var u := e.bites_at[e.bites - 1]
	var cp: Vector3 = Swarm.bpos(c)
	var ground := Vector3(cp.x, Terrain.height(cp.x, cp.z), cp.z)
	var mouth: Vector3 = ground + Basis(Vector3.UP, float(Swarm.byaw(c))) * (_at(e.mouth, u) * e.k)
	if Game.gore != null:
		Game.gore.mist(mouth, 1.0, Color(0.55, 0.05, 0.04, 0.85))
		var gp := Vector3(mouth.x, Terrain.height(mouth.x, mouth.z), mouth.z)
		Game.gore.splat(gp, 0.8, false)
		Game.gore.blood(gp + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)), 1.0, false)
		if last:
			Game.gore.burst(mouth, 0.8, Color(0.62, 0.32, 0.27), 4, false)
	if last:
		_gone(e)
	elif e.on_node and is_instance_valid(e.node) and e.node.has_method("feed_bite"):
		e.node.call("feed_bite", e.bites)  # (a pilot figure: the head, then the chest and arms)


func _end(e: Feeding) -> void:
	var c := e.c
	if e.on_node and e.free_after and is_instance_valid(e.node):
		e.node.queue_free()
	c.erase("feed")
	c.erase("feed_hold")
	if e.own_inert:
		Swarm.set_binert(c, false)


## The track's [[x, y, z], ...] (cycles.json) as vectors.
static func _vecs(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size())
	for i in a.size():
		var p: Array = a[i]
		out[i] = Vector3(p[0], p[1], p[2])
	return out


static func _at(a: PackedVector3Array, u: float) -> Vector3:
	var x := clampf(u, 0.0, 1.0) * float(a.size() - 1)
	var i := mini(int(x), a.size() - 2)
	return a[i].lerp(a[i + 1], x - float(i))


static func _f(a: PackedFloat64Array, u: float) -> float:
	var x := clampf(u, 0.0, 1.0) * float(a.size() - 1)
	var i := mini(int(x), a.size() - 2)
	return lerpf(a[i], a[i + 1], x - float(i))
