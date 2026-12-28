class_name A10Javelin
## THE JAVELIN CIDS (the Developer 2026-11-15: "build a new special attack / effect that triggers when he's got tank class clinging on
## him, those holes are the javelin system, so have a little mini explosion effect with debris flying off, which should kill the tank
## class"): the A-10's close-in defence. The five round tubes in each thigh plate (tools/blender/a10k_kitbash.py, their mouths and
## bores in assets/tsf/a10k/a10k_javelins.json) fire together a moment after Tank-class latch on: a small blast out of every tube,
## hot fragments and smoke flung off, the clingers' gore, and every Tank-class on it dead (Swarm.shake_off: off the hull and out of
## the fight, their deaths queued). Then the tubes reload (COOLDOWN). Any A-10 (MechModel.is_a10): the AI's (Allies._clingers) and a
## pilot's (Weapons). The host kills; every machine draws.

const JSON_PATH := "res://assets/tsf/a10k/a10k_javelins.json"
const ARM := 0.7  # s of Tank-class on it before the tubes fire (they've a moment to latch; then gone)
const COOLDOWN := 6.0  # s the tubes take to reload
const STAGGER := 0.22  # s the ten tubes' shots spread over (a rippling volley, not one bang)

static var _tubes := {}  # "l" / "r" -> [[mouth, bore], ...] in the thigh's frame
static var _fx: Node3D = null  # (a DefenceFx of its own under the world root: absolute coordinates)


static func _load() -> void:
	if not _tubes.is_empty():
		return
	_tubes = {"l": [], "r": []}
	if not FileAccess.file_exists(JSON_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return
	for g in ["l", "r"]:
		for t in d.get(g, []):
			_tubes[g].append([Vector3(t[0], t[1], t[2]), Vector3(t[3], t[4], t[5]).normalized()])


static func _fxn() -> Node3D:
	if _fx != null and is_instance_valid(_fx):
		return _fx
	if Game.world_root == null:
		return null
	_fx = preload("res://scripts/defence_fx.gd").new()
	Game.world_root.add_child(_fx)
	return _fx


## Each tick for an A-10 with `latched` Tank-class on it (its swarm slot `slot`); `kill`: this machine may kill them (the host).
static func tick(m: MechModel, slot: int, latched: int, dt: float, kill: bool) -> void:
	if m == null or not is_instance_valid(m):
		return
	var s: Dictionary = m.style_state.get("a10_jav", {})
	if s.is_empty():
		s = {"on": 0.0, "cd": 0.0}
		m.style_state["a10_jav"] = s
	s["cd"] = maxf(float(s["cd"]) - dt, 0.0)
	if latched <= 0:
		s["on"] = 0.0
		return
	s["on"] = float(s["on"]) + dt
	if float(s["on"]) < ARM or float(s["cd"]) > 0.0:
		return
	s["on"] = 0.0
	s["cd"] = COOLDOWN
	fire(m)
	if kill and Game.swarm != null:
		if Game.swarm.authority:
			Game.swarm.shake_off(slot, 99)
		else:
			Net.request_shake(99, slot)
	LogBatch.out("A10 JAVELIN: fired, %d Tank-class on it killed (slot %d)" % [latched, slot])


## The volley's look and sound (every machine): a small blast out of each tube, hot fragments flung off along its bore, a puff of
## smoke, the clingers' gore.
static func fire(m: MechModel) -> void:
	_load()
	var fx = _fxn()
	var o: Vector3 = Game.origin
	var mouths: Array = []
	for i in mini(2, m.legs.size()):
		var leg := m.legs[i] as Node3D
		var xf := leg.global_transform
		for t in _tubes["l" if i == 0 else "r"]:
			mouths.append([xf * (t[0] as Vector3) + o, (xf.basis * (t[1] as Vector3)).normalized()])
	var k := 0
	for mt in mouths:
		var at: Vector3 = mt[0]
		var n: Vector3 = mt[1]
		var dl := STAGGER * float(k) / maxf(float(mouths.size() - 1), 1.0) + randf_range(0.0, 0.03)
		k += 1
		if fx != null:
			fx.explosion(at + n * 0.8, 1.7, dl)  # (a small blast out of the tube's mouth: flash, fireball, smoke)
			fx.flash(at + n * 0.4, 0.8, 3.6, 0.2, Color(1.0, 0.85, 0.55, 1.0), dl)  # (the charge's white-hot bang, bright by day)
			for j in 5:  # (hot fragments and the tube's cap flung off along its bore, spreading)
				var spread := Vector3(randf_range(-1, 1), randf_range(-0.4, 1.0), randf_range(-1, 1)) * 0.6
				var v := (n + spread).normalized() * randf_range(16.0, 34.0) + Vector3.UP * randf_range(2.0, 7.0)
				fx.arc(at + n * 0.4, v, 14.0, randf_range(0.6, 1.1), randf_range(0.4, 0.8), Color(1.0, 0.5, 0.15, 0.9), dl)
		if Game.gore != null:  # (the tube's cap and shards of plating blown off: real pieces that tumble and fall)
			Game.gore.scrap(at + n * 0.3, n, k % 2 == 0)
	if Game.gore != null:
		for p in m.clinger_points():  # (the clingers torn apart where they hang)
			Game.gore.burst(p, 1.8, Color(0.62, 0.14, 0.1), 18)
	if Game.sfx != null and Game.player != null:
		var at0: Vector3 = mouths[0][0] if not mouths.is_empty() else m.global_position + o
		var d: float = Game.player.pos.distance_to(at0)
		Game.sfx.play("expl_part", 2.0, 0.08, d, 1.15, 220.0)
		Game.sfx.play("expl_debris", -2.0, 0.1, d, 1.0, 160.0)
