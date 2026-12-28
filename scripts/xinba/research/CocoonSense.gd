extends RefCounted
## Read-only warning adapter for the local 0.7.10 PilotMech.
## Coordinates are simulation metres, unaffected by the camera or origin rebasing.
## Call only during the active window and while free to start a dash. Reset on exit.

const LEAD := 0.25
const WARNING_HORIZON := 3.5
const WARN_AGL := 24.0
# A live charge can knock the TSF back at 20 m, before the 12 m hull contact.
const IMPACT := 20.0
const CLEARANCE := 5.0
const PARTNER_RADIUS := 50.0

var reason: String = ""
var heavy_source:Node
var _world: Node
var _actors: Array[Node] = []
var _time := 0.0
var _next_check := 0.0
var _spent := {}
var _pilot := 0

func reset() -> void:
	if is_instance_valid(_world) and _world.child_entered_tree.is_connected(_added):
		_world.child_entered_tree.disconnect(_added)
	_world = null
	_pilot = 0
	_time = 0.0
	_next_check = 0.0
	_actors.clear()
	_spent.clear()
	reason = ""

func _added(actor: Node) -> void:
	var script: Script = actor.get_script()
	if script == null: return
	var path := script.resource_path
	# Includes the pack's Xb_ subclasses. No scene-wide search on a physics tick.
	if path.ends_with("fort_class.gd") or path.ends_with("heavy_laser.gd"):
		if actor not in _actors: _actors.append(actor)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _side(ray: Vector3, velocity: Vector3) -> Vector3:
	var side := Vector3.UP.cross(ray).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	return -side if side.dot(velocity) < 0.0 else side

func _beam(p, source: Vector3) -> Vector3:
	var side := _side(p.pos - source, p.vel)
	# Break across the line of fire and descend toward cover only with clearance.
	if p.agl > WARN_AGL:
		side.y = -minf(1.25, (p.agl - WARN_AGL) / 42.0)
	return side.normalized()

func _escape(p, sw, id: int, pos: Vector3) -> Vector3:
	var away := _flat(p.pos - pos).normalized()
	if away.is_zero_approx(): away = Vector3.RIGHT
	var second := Vector3.ZERO
	var best := PARTNER_RADIUS * PARTNER_RADIUS
	var choice := 2147483647
	# The spatial grid is queried once, only on a confirmed imminent charge.
	for c in sw.near(p.pos, PARTNER_RADIUS):
		if not c is Dictionary or not c.has("id") or c.id == id: continue
		if not sw.balive(c) or sw.bkind(c) != "destroyer": continue
		var v := _flat(p.pos - sw.bpos(c))
		var d := v.length_squared()
		if d < 0.000001 or d > best or (d == best and c.id >= choice): continue
		best = d
		choice = c.id
		second = v.normalized()
	# Unit bearings give the angle bisector irrespective of the two ranges.
	# Opposite bearings make both perpendicular exits equally safe.
	var bisector := away + second
	return _side(away, p.vel) if bisector.length_squared() < 0.000001 else bisector.normalized()

func _ram(sc, p) -> Vector3:
	if p.agl > WARN_AGL or not is_instance_valid(sc.swarm): return Vector3.ZERO
	var sw = sc.swarm
	var hud = sc.get("hud")
	# Reuse the HUD's prediction. Its stored distance can be 100 ms old and
	# the warning can linger for 400 ms after a turn or kill, so refresh near contact.
	if is_instance_valid(hud) and not sc.get("_no_hud"):
		var warn: Dictionary = hud.d_warn
		if warn.is_empty(): return Vector3.ZERO
		var id := int(warn.get("id", -1))
		if id >= 0 and id < sw.creatures.size():
			var c = sw.creatures[id]
			if c is Dictionary and c.get("id") == id and sw.balive(c):
				if _flat(p.pos - sw.bpos(c)).length_squared() > 32.0 * 32.0 and warn.get("n", 1) == 1:
					return Vector3.ZERO
	else:
		if _time < _next_check: return Vector3.ZERO
		_next_check = _time + 0.05
	var current: Dictionary = sw.destroyer_charge_on(p.pos, WARNING_HORIZON)
	# The native predictor may report tti == 0 while a charge is passing behind us.
	if current.is_empty() or current.tti <= 0.0 or current.dist > IMPACT + CLEARANCE: return Vector3.ZERO
	var key := -1 - int(current.id)
	var already: bool = _spent.get(key, 0.0) > _time
	_spent[key] = _time + 0.6
	if already: return Vector3.ZERO
	reason = "destroyer"
	return _escape(p, sw, current.id, current.pos)

func _laser(l, p) -> Vector3:
	if not is_instance_valid(l) or not l._charging or l._firing or l.blind:
		_spent.erase(0)
		return Vector3.ZERO
	var index: int = l.seen_by
	if index < 0 or index >= l.sites.size() or l.charge <= 0.0: return Vector3.ZERO
	# charge is a normalized fraction. Derive the duration actually in use,
	# including scenario-specific charge rates. Ignore the post-shot hold.
	if l._charge_t * (1.0 / l.charge - 1.0) > LEAD + 0.00001: return Vector3.ZERO
	if _spent.get(0, -1) == index: return Vector3.ZERO
	_spent[0] = index
	reason = "laser"
	return _beam(p, l.sites[index])

func _fort(f, p) -> Vector3:
	if f.dead or f.submerged: return Vector3.ZERO
	var away := _flat(p.pos - f.pos)
	if away.length_squared() > 130.0 * 130.0: return Vector3.ZERO
	# Leg stabs have their own clock and can hit a pilot other than the tail target.
	if f._stab_leg >= 0 and not f._stab_done and f._stab_t >= 1.15 - LEAD - 0.00001:
		var out := _flat(p.pos - f._stab_pt)
		if p.agl <= 9.0 and out.length_squared() <= 25.0:
			return out.normalized() if not out.is_zero_approx() else _side(away,p.vel)
	if f.target != p: return Vector3.ZERO
	match f.state:
		"aim":
			if f.st >= 1.60 - LEAD - 0.00001:
				return _side(away, p.vel)
		"coil":
			if f._slap_t >= 0.65 - LEAD - 0.00001:
				return away.normalized() if not away.is_zero_approx() else _side(away,p.vel)
		"acid":
			if f._acid_t >= 0.70 - LEAD - 0.00001 and f._acid_t < 0.70:
				return _side(away, p.vel)
	return Vector3.ZERO

func _special(p) -> Vector3:
	for i in range(_actors.size() - 1, -1, -1):
		var a = _actors[i]
		if not is_instance_valid(a) or a.get_parent() != _world or a.is_queued_for_deletion():
			_actors.remove_at(i)
			continue
		var key: int = a.get_instance_id()
		if _spent.get(key, 0.0) > _time: continue
		if a.has_method("_charging_me"):
			if a.hp > 0.0 and a.state == "charge" and a._charging_me() and a.charge_t() - a.st <= LEAD + 0.00001:
				heavy_source = a
				reason = "heavy_laser"
				_spent[key] = _time + 0.5
				return _beam(p, a.pos)
		else:
			var dir := _fort(a, p)
			if not dir.is_zero_approx():
				reason = "fort"
				_spent[key] = _time + 0.5
				return dir
	return Vector3.ZERO

func sense(player: Node, dt: float) -> Vector3:
	reason = ""
	if not is_instance_valid(player) or not player.is_inside_tree():
		reset()
		return Vector3.ZERO
	var sc = player.get_tree().current_scene
	if not is_instance_valid(sc) or sc.get("player") != player or not player.get("alive") or not is_instance_valid(sc.get("world_root")):
		reset()
		return Vector3.ZERO
	if _world != sc.world_root or _pilot != player.get_instance_id():
		reset()
		_world = sc.world_root
		_pilot = player.get_instance_id()
		_world.child_entered_tree.connect(_added)
		for child in _world.get_children(): _added(child)
	_time += maxf(0.0, dt)
	var d := _ram(sc, player)
	if not d.is_zero_approx(): return d
	d = _laser(sc.get("lasers"), player)
	if not d.is_zero_approx(): return d
	return _special(player)
