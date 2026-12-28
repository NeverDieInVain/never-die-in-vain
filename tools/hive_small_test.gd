extends Node
## A Hive's Soldier- and Tank-class up against a machine do what the surface's do (Swarm._contact, _nx_bite; the Developer 2026-12-27).
## HIVESMALL lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_small_test.tscn -- --debug-scene=hive_spire

# what's up against it, how the machine is, s
const CASES := [["warrior", "stand", 4.0], ["warrior", "wing", 4.0], ["tank", "fast", 8.0], ["tank", "still", 20.0]]
var ci := -1
var t := 0.0
var st := ""
var at := Vector3.ZERO
var far := Vector3.ZERO
var id := -1
var legs := 0.0
var got := {}
var fails := 0
var mate: Wingman = null


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _next() -> void:
	ci += 1
	t = 0.0
	got = {"hits": 0, "dmg": 0.0, "crushed": 0, "held": 0, "flung": 0}
	legs = -1.0
	if ci >= CASES.size():
		print("HIVESMALL %s (%d)" % ["PASS" if fails == 0 else "FAIL", fails])
		st = "done"
		get_tree().quit()
		return
	var tun := TunnelSwarm.live
	id = tun.kind.find(String(CASES[ci][0]))


func _physics_process(_dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null or st == "done":
		return
	t += _dt
	var p: PilotMech = Game.player
	var tun := TunnelSwarm.live
	var nav := tun.nav
	if st == "":
		if t > 4.0:
			far = p.pos
			at = Vector3(0, -208, -605)
			at.y = Terrain.interior.floor_at(at + Vector3(0, 12, 0))
			for w in Game.wing:
				if w is Wingman and mate == null:
					mate = w
			print("HIVESMALL stand-ins %d" % Game.swarm.blobs.filter(func(b): return int(b.get("nest", -1)) == TunnelSwarm.LEAP_NEST).size())
			st = "run"
			_next()
		return
	var how := String(CASES[ci][1])
	if tun.director != null:
		tun.director.phase = "quiet"
		tun.director.t_in = 0.0
	for i in tun.n:
		if i != id and nav.a_mode[i] != TunnelNav.M_OFF:
			nav.a_mode[i] = TunnelNav.M_OFF
			tun.released[i] = 0
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
			w.cease_fire = true
			w.hold_fire = true
			w.pos = far + Vector3(20.0 * w.slot, 0, 0)
	p.invuln = false
	p.pos = at + Vector3(0, 0, 60) if how == "wing" else at
	p.vel = Vector3(0, 0, -70) if how == "fast" else Vector3.ZERO
	var who = p
	if how == "wing":
		who = mate
		mate.pos = at
		mate.vel = Vector3.ZERO
	var l := float(who.parts["l_leg"]) + float(who.parts["r_leg"]) + float(who.parts["torso"])
	if legs >= 0.0 and l < legs - 0.01:
		got["hits"] += 1
		got["dmg"] = snappedf(float(got["dmg"]) + legs - l, 0.01)
	for k in ["l_leg", "r_leg", "torso"]:
		who.parts[k] = maxf(float(who.parts[k]), 60.0)
	legs = float(who.parts["l_leg"]) + float(who.parts["r_leg"]) + float(who.parts["torso"])
	# (put back against its legs whenever it's gone: crushed, on the machine, thrown)
	var gone: bool = tun.alive[id] == 0 or nav.a_mode[id] == TunnelNav.M_OFF or nav.a_mode[id] == TunnelNav.M_FALL or nav.a_mode[id] == TunnelNav.M_DEAD
	if gone and t > 0.1:
		got["crushed" if tun.alive[id] == 0 else ("held" if nav.a_mode[id] == TunnelNav.M_OFF else "flung")] += 1
	if gone or t < 0.05:
		for q in tun._clings:
			Game.swarm.hit(q[0], 99.0, Vector3.ZERO)
		tun._clings.clear()
		tun.alive[id] = 1
		tun.hp[id] = 2.0
		tun.released[id] = 1
		tun._unseen[id] = 0
		tun._ramt.clear()
		nav.a_mode[id] = TunnelNav.M_FREE
		nav.a_up[id] = Vector3.UP
		nav.a_pos[id] = at + Vector3(0, 0, -5.0)
		nav.a_pos[id].y = Terrain.interior.floor_at(nav.a_pos[id] + Vector3(0, 6, 0))
		tun.cd[id] = 0.0
	tun._look[id] = 0
	nav.wake(id)
	tun._lp[id] = 9.0  # (no leaps)
	if t > float(CASES[ci][2]):
		_judge(how)
		_next()


func _judge(how: String) -> void:
	var ok := false
	var h: int = got["hits"]
	match how:
		"stand":
			ok = h == 0
		"wing":
			ok = h >= 2 and h <= 5
		"still":
			ok = int(got["held"]) > 0
		"fast":
			ok = int(got["crushed"]) > int(got["held"]) and h > 0
	fails += 0 if ok else 1
	print("HIVESMALL %s %s / %s: %s%s" % ["ok " if ok else "BAD", CASES[ci][0], how, str(got), "" if ok or mate == null else " (the wingman: %s, among the prey %s, %s off, mode %d, held %d)" % [mate.get("phase"), TunnelSwarm.live._mechs.has(mate),
		mate.pos.distance_to(TunnelSwarm.live.nav.a_pos[id]), TunnelSwarm.live.nav.a_mode[id], TunnelSwarm.live.nav.held[id]]])
