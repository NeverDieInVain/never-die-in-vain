extends Node
## THE SEAWALL's people and the Tank-class (a player 2026-12-26: "Civilians keep dying after leaving the bunker, even when there are no
## BETA around"). godot --headless --audio-driver Dummy --path . res://tools/crowd_leap_test.tscn -- --debug-scene=seawall_evac_stops
## (--crowd-cling-old: as it was). Six Tank-class leap at a bus stop's queue; 6 s later every BETA in sight within CLEAR_R of it is
## killed, again every tick: from then on nobody may die there. CROWDLEAP lines.

const N := 6
const CLEAR_R := 700.0
var t := 0.0
var step := 0
var t0 := 0.0
var st: Dictionary = {}
var leapt: Array = []
var at_leap := 0
var at_clear := 0
var bites := 0
var hid := 0


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _evac():
	var m = get_tree().current_scene
	var s = m.get("story") if m != null else null
	var ss = s.get("ss") if s != null else null
	return ss.get("evac") if ss != null else null


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.swarm == null:
		return
	var ev = _evac()
	if ev == null or ev.stops == null:
		return
	t += dt
	var sw = Game.swarm
	if t > 200.0:
		print("CROWD LEAP TEST FAIL (never got to step %d)" % (step + 1))
		get_tree().quit()
		return
	if step == 0:
		for q in ev.stops.stops:
			if int(q["queue"]) > 300:
				st = q
		if st.is_empty():
			return
		var p = st["c"]["proxy"]
		var free: Array = []
		for c in sw._active:
			if sw.balive(c) and sw.bkind(c) == "tank" and not sw.blatched(c) and (sw._fl[int(c["id"])] & (sw.F_AIR | sw.F_SWING | sw.F_WIND)) == 0 and not c.has("wtp") and not c.has("wclimb"):
				free.append(c)
		if free.size() < N:
			return
		at_leap = int(st["queue"])
		for i in N:
			var c: Dictionary = free[i]
			var a := TAU * i / N
			var o: Vector3 = p.sim_pos + Vector3(cos(a), 0, sin(a)) * 30.0
			o.y = Terrain.height(o.x, o.z)
			sw.set_bpos(c, o)
			sw.story_prey(c, p)
			sw._leap(c, p, 30.0)
			leapt.append(c)
		step = 1
		t0 = t
		sw.player_hit.connect(func(slot, _part, _a, kind): bites += 1 if slot == p.slot and kind == "tank" else 0)
	elif step == 1 and t - t0 > 6.0:
		for c in leapt:
			hid += 1 if sw.balive(c) and sw.blatched(c) else 0
		print("CROWDLEAP %d leapt at a queue of %d: %d bites on landing, %d of them hidden in it 6 s on, queue %d" % [N, at_leap, bites, hid, int(st["queue"])])
		at_clear = -1
		step = 2
		t0 = t
	elif step == 2:
		var sp: Vector3 = st["spot"]
		for c in sw._active.duplicate():
			if sw.balive(c) and not sw.blatched(c) and Vector2(sw.bpos(c).x - sp.x, sw.bpos(c).z - sp.z).length() < CLEAR_R:
				sw.hit(c, 99999.0, Vector3.ZERO)
		ev.stops._rel_acc = 0.0
		if at_clear < 0 and t - t0 > 1.0:
			at_clear = ev.dead
		if t - t0 > 21.0:
			var held: int = (sw.latched.get(st["c"]["proxy"].slot, []) as Array).size()
			var all_held := 0
			for c in ev.clumps:
				if c["proxy"] != null:
					all_held += (sw.latched.get(c["proxy"].slot, []) as Array).size()
			var died: int = ev.dead - at_clear
			print("CROWDLEAP no BETA in sight within %.0f m for 20 s: %d died in the town, %d hidden on this queue, %d on all the crowds" % [CLEAR_R, died, held, all_held])
			print("CROWD LEAP TEST %s" % ("PASS" if hid == 0 and all_held == 0 and bites > 0 else "FAIL"))
			get_tree().quit()
