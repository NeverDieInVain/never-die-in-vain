class_name Stomp
extends RefCounted
## FOOTFALLS (the Developer 2026-10-15: only what the feet come down on dies, not everything near the
## legs). Each time one of the player's machine's feet comes down walking or running (an ankle that was up
## past UP_H back under DOWN_H above the ground: MechModel.feet), the Soldier-class it lands on are
## crushed (Swarm.stomp_under). A Tank-class stands too tall to be stepped on (2.8 m in the reference):
## only a LANDING crushes them (PilotMech.landed at LAND_V or harder: both feet, Tank and Soldier-class,
## Swarm.STOMP_LAND_R). Being walked into keeps Swarm._contact's rules (a Tank-class rammed at speed may
## burst, or grab on). On the legs only. SwordCqb runs it each tick. (A deliberate stomp: later.)

const UP_H := 2.0  # m: the ankle this high above the ground: the foot is up (planted ~1.3, a walk lifts it ~3.5, a run ~5)
const DOWN_H := 1.6  # and back under this: it's come down
## (the Developer 2026-10-17: Soldier-class weren't stepped on enough) The whole sole crushes, heel to toe (two
## reaches along it: SOLE_BACK m behind the ankle, SOLE_FWD ahead), and keeps crushing for SETTLE s after the
## foot comes down (the sole rolling flat; those that run in under it).
const SOLE_BACK := 0.6
const SOLE_FWD := 2.2
const SETTLE := 0.2

var cqb
var player: PilotMech
var model: MechModel
var _up := [false, false]
var _settle := [0.0, 0.0]
var steps := 0
var squashed := 0


const LAND_V := 4.0  # m/s down at touchdown: a landing that crushes what's under it
## STOMP A LASER-CLASS (the Developer 2026-11-18: "let me jump and stomp on laser class"): coming down from a jump or a hover at
## LASER_V or harder, a living Laser-class within reach of the feet is crushed under the machine, a kill to its pilot through
## the swarm's ordinary hit (Swarm.stomp_under: a client asks the host, as for its rounds; the stats, the "lasers" count, the
## missions' Laser-class down, the kill radio all as a gunfire kill). Its reach scales with the Laser-class's size (Swarm.SIZE_K,
## the 1.5x trial): ~6 m flat from between the feet at 1.5x (LASER_REACH x SIZE_K beyond its body's own r x 0.6).
const LASER_V := 6.0
const LASER_REACH := 2.9  # m per unit of SIZE_K["laser"] (4.35 at 1.5x; + its r 2.8 x 0.6 = 6.0 m flat)
const LASER_JOLT := 0.9  # the slam on top of it, felt in the seat (on top of the landing's own jolt)
var lasers := 0


func _init(owner) -> void:
	cqb = owner
	player = owner.player
	model = owner.model
	player.landed.connect(_on_landed)


## The ground under a foot: a Hive's own floor inside one.
static func _g(p: Vector3) -> float:
	return Terrain.interior.floor_at(p) if Terrain.interior != null else Terrain.height(p.x, p.z)


## What a foot at `at` crushes: the swarm's, and a Hive's tunnels' own.
func _under(at: Vector3, kinds := ["warrior"], reach := Swarm.STOMP_R) -> int:
	var n: int = Game.swarm.stomp_under(at, player, kinds, reach)
	if TunnelSwarm.live != null:
		n += TunnelSwarm.live.stomp(at, player.slot, kinds, reach)
	return n


## Touched down from a jump (vn: m/s down): both feet slam onto what's under them.
func _on_landed(vn: float) -> void:
	if vn < LAND_V or model == null or model.feet.size() < 2 or player.phase != "mech" or Game.swarm == null:
		return
	var n := 0
	for i in 2:
		var f: Vector3 = model.feet[i].global_position + Game.origin
		n += _under(Vector3(f.x, _g(f), f.z), ["tank", "warrior"], Swarm.STOMP_LAND_R)
	squashed += n
	if n > 0:
		cqb._sfx("stomp_crush", 2.0)
	if vn >= LASER_V and player.alive:
		_laser_stomp(vn)
	if cqb.log_on:
		LogBatch.out("STOMP landing at %.1f m/s: %d squashed at %.2f" % [vn, n, cqb._t])


## The Laser-class under the landing (LASER_V and harder): crushed, the cockpit slammed (the feet's action: a jolt, no hand gesture).
func _laser_stomp(vn: float) -> void:
	var mid: Vector3 = (model.feet[0].global_position + model.feet[1].global_position) * 0.5 + Game.origin
	var reach := LASER_REACH * float(Swarm.SIZE_K["laser"])
	var sw = Game.swarm
	var n := int(_under(Vector3(mid.x, _g(mid), mid.z), ["laser"], reach))
	if n == 0:
		# (stomp_under looks only at the broken-off ones: a Laser-class still in its formation's mass, the mass not yet woken
		# by the pilot (laser_stomp's test: its one stood under the feet uncrushed), looked for in the Laser-class list)
		var r := float(Swarm.KINDS["laser"]["r"]) * 0.6 + reach
		for c in sw.lasers.duplicate():
			if not Swarm.balive(c):
				continue
			var cp: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (sw.blobs[Swarm.bblob(c)]["pos"] as Vector3) + Swarm.boff(c)
			if Vector2(cp.x - mid.x, cp.z - mid.z).length() <= r:
				sw._crush(c, player, 0)
				n += 1
	if n <= 0:
		return
	lasers += n
	squashed += n
	player.jolt.emit(LASER_JOLT)
	cqb._sfx("stomp_crush", 5.0)
	if Game.sfx != null and Game.sfx.has("metal_twist"):
		Game.sfx.play("metal_twist", -4.0, 0.05, 0.0, 0.7)  # (the legs' struts taking the weight on something that gave)
	if Game.gore != null:
		Game.gore.blood(Vector3(mid.x, _g(mid), mid.z), 3.0)
	if cqb.log_on or OS.get_cmdline_user_args().has("--stomplog"):
		LogBatch.out("STOMP LASER landing at %.1f m/s: %d Laser-class crushed (reach %.1f m + its body) at %.2f (lasers stomped %d)" % [vn, n, reach, cqb._t, lasers])


func update() -> void:
	if model == null or model.feet.size() < 2 or not player.alive or player.phase != "mech" or model.stance > 0.5 			or not player.grounded or player.downed:
		_up = [false, false]
		return
	var sw = Game.swarm
	var dt := player.get_physics_process_delta_time()
	var fw := -player.basis().z
	fw = Vector3(fw.x, 0.0, fw.z).normalized()
	for i in 2:
		var f: Vector3 = model.feet[i].global_position + Game.origin
		var agl := f.y - _g(f)
		var hit := false
		if agl > UP_H:
			_up[i] = true
			_settle[i] = 0.0
		elif _up[i] and agl < DOWN_H:
			_up[i] = false
			steps += 1
			_settle[i] = SETTLE
			hit = true
		elif _settle[i] > 0.0:
			_settle[i] -= dt
			hit = true
		if hit and sw != null:
			var n := 0
			for at in [f - fw * SOLE_BACK, f + fw * SOLE_FWD]:
				n += _under(Vector3(at.x, _g(at), at.z))
			squashed += n
			if n > 0:
				player.jolt.emit(0.25)
				cqb._sfx("stomp_crush", -2.0)
				if cqb.log_on:
					LogBatch.out("STOMP %s foot: %d squashed at %.2f" % ["left" if i == 0 else "right", n, cqb._t])
