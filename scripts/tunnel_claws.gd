class_name TunnelClaws
extends RefCounted
## THE GRAPPLER-CLASS'S CLAWS IN A HIVE (the Developer 2026-12-27: "all beta should have their attacks and function as they do on
## surface"): TunnelSwarm's took every round on the body. The surface's own rules (Swarm._claw_zone, _g_shot, CLAW_*, G_GUARD_*): its claws
## turn most of a round from ahead and break off; under sustained fire it raises them, planted or coming on behind them.
## A guest works out its own rounds' share here and tells the host what the claw took (HV_CLAW_HIT); a lost claw is told to all (HV_CLAW).

const HV_CLAW := 31  # host -> all. index: which BETA; slot: its lost claws' bits
const HV_CLAW_HIT := 32  # guest -> host. index: which BETA; slot: the claw's bit; b.x: what it took
const DROP_S := 1.0  # s the guard takes to come down

var sw: TunnelSwarm
var on := {}  # BETA -> {cl, l, r (each claw's hp), s0, sn, sl (the hits lately), gg, y (its instance's reaction code), yt}


func _init(swarm: TunnelSwarm) -> void:
	sw = swarm


func _of(i: int) -> Dictionary:
	if not on.has(i):
		on[i] = {"cl": 0, "l": Swarm.CLAW_HP, "r": Swarm.CLAW_HP, "s0": -99.0, "sn": 0, "sl": -99.0, "gg": false, "y": 0.0, "yt": 0.0}
	return on[i]


func lost(i: int) -> int:
	return int(on[i]["cl"]) if on.has(i) else 0


func guarding(i: int) -> bool:
	return on.has(i) and bool(on[i]["gg"])


## Its guard up and it stands behind it (else it comes on, slower).
func planted(i: int) -> bool:
	return guarding(i) and not Swarm._g_advances(i)


## The instance's custom y (swarm.gdshader react_get).
func y_of(i: int) -> float:
	return float(on[i]["y"]) if on.has(i) else 0.0


## A round (or a burst: no `at`) on Grappler-class i: what of it goes through to the body.
func through(i: int, dmg: float, at: Vector3, way: Vector3, cause: int, blade: bool) -> float:
	var c := _of(i)
	var fw := sw.nav.a_fwd[i]
	var bit := 0
	if not blade and cause != Swarm.CAUSE_BLAST and at.is_finite() and way.length_squared() > 1e-6 and sw.nav.a_up[i].y > 0.7 and not sw.swings.exposed(i):
		bit = Swarm.claw_at(at - sw.nav.a_pos[i], way, atan2(-fw.x, -fw.z), bool(c["gg"]), planted(i), int(c["cl"]))
	var raw := dmg
	if bit != 0:
		dmg *= Swarm._claw_pass(bit | (4 if cause == Swarm.CAUSE_AP else (Swarm.CLAW_RIFLE_BIT if cause == Swarm.CAUSE_RIFLE else 0)))
		if bool(c["gg"]) and cause != Swarm.CAUSE_RIFLE:
			raw *= Swarm.G_GUARD_CLAW if planted(i) else Swarm.G_GUARD_CLAW_ADV
		if sw.authority:
			took(i, bit & 3, raw)
		else:
			Net.send_fx("hv", Vector3(HV_CLAW_HIT, i, bit & 3), Vector3(raw, 0, 0))
	_shot(i, c, way, raw >= 3.5 or cause == Swarm.CAUSE_AP or cause == Swarm.CAUSE_BLAST)
	return dmg


## (host) A claw takes it.
func took(i: int, bit: int, raw: float) -> void:
	if i < 0 or i >= sw.n or sw.alive[i] == 0 or sw.kind[i] != "grappler" or raw <= 0.0:
		return
	var c := _of(i)
	var k := "r" if bit == Swarm.CLAW_BIT_R else "l"
	c[k] = float(c[k]) - raw
	if float(c[k]) <= 0.0 and (int(c["cl"]) & bit) == 0:
		set_lost(i, int(c["cl"]) | bit)
		if Net.online():
			Net.send_fx("hv", Vector3(HV_CLAW, i, int(c["cl"])), Vector3.ZERO)


## Its claws as they are now, in pieces where one has just gone (every machine).
func set_lost(i: int, bits: int) -> void:
	if i < 0 or i >= sw.n or sw.kind[i] != "grappler":
		return
	var c := _of(i)
	var gone := bits & ~int(c["cl"])
	c["cl"] = bits
	sw._wk[i] = 1
	if sw.swings.on.has(i):
		((sw.swings.on[i]["mi"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("claw_lost", float(bits))
	if Game.gore == null or sw.alive[i] == 0:
		return
	var fw := sw.nav.a_fwd[i]
	var right := fw.cross(sw.nav.a_up[i])
	for bit in [Swarm.CLAW_BIT_L, Swarm.CLAW_BIT_R]:
		if gone & bit:
			var at: Vector3 = sw.nav.a_pos[i] + (right * (7.0 if bit == Swarm.CLAW_BIT_R else -7.0) + fw * 4.8 + sw.nav.a_up[i] * 6.0) * float(Swarm.SIZE_K["grappler"])
			Game.gore.burst(at, 3.2, Game.swarm.CORPSE_COLOURS["grappler"], 22)
			Game.gore.burst(at, 2.0, Color(0.5, 0.05, 0.04), 14)


## A hit counted (Swarm._g_shot): enough of them, or a heavy one, and up go its claws.
func _shot(i: int, c: Dictionary, _way: Vector3, heavy: bool) -> void:
	if sw._t - float(c["s0"]) > Swarm.G_GUARD_WIN:
		c["s0"] = sw._t
		c["sn"] = 0
	c["sn"] = int(c["sn"]) + 1
	c["sl"] = sw._t
	if not c["gg"] and (int(c["sn"]) >= Swarm.G_GUARD_N or heavy) and not sw.swings.on.has(i) and int(c["cl"]) != 3 and sw.nav.a_up[i].y > 0.7:
		c["gg"] = true
		_code(i, c, 4 if Swarm._g_advances(i) else 1)


func _code(i: int, c: Dictionary, g: int) -> void:
	var bt := float(Game.swarm._bt) if Game.swarm != null else 0.0
	c["y"] = -(1.0 + bt + 1024.0 * float(1 + 12 * g))
	c["yt"] = sw._t
	sw._wk[i] = 1


## It attacks: the claws are wanted.
func drop(i: int) -> void:
	if on.has(i) and on[i]["gg"]:
		on[i]["gg"] = false
		on[i]["y"] = 0.0


func tick() -> void:
	for i: int in on:
		var c: Dictionary = on[i]
		if c["gg"]:
			if sw.alive[i] == 0 or sw._t - float(c["sl"]) > Swarm.G_GUARD_HOLD:
				c["gg"] = false
				_code(i, c, 5 if Swarm._g_advances(i) else 3)
		elif float(c["y"]) != 0.0 and sw._t - float(c["yt"]) > DROP_S:
			c["y"] = 0.0
			sw._wk[i] = 1


## Number i starts again (the pool's: another BETA in the same place).
func fresh(i: int) -> void:
	on.erase(i)
