extends Node
## (tools/beta_gen_test.gd starts it) A BETA GENERATOR (scripts/op_generators.gd): the herd it starts with, the refill after a cull (its
## rate, one at a time, out of the hole and on foot), its mix, "total", off and on, and what it costs. Headless.
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Kills n of g's herd.
func cull(sw: Swarm, g: Dictionary, n: int) -> void:
	for c in g["b"]["creatures"]:
		if n <= 0:
			return
		if Swarm.balive(c):
			sw.hit(c, 1000.0, Vector3.ZERO)
			if not Swarm.balive(c):
				n -= 1


func _run() -> void:
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.get("story") == null or m.story == null:
		await get_tree().physics_frame
	var gn = load("res://scripts/op_generators.gd").live
	ok(gn != null and gn.gens.size() == 2, "two generators in the mission")
	if gn == null:
		get_tree().quit(1)
		return
	var sw: Swarm = Game.swarm
	var a: Dictionary = gn.gens[0]
	var e: Dictionary = gn.gens[1]
	var size: int = a["b"]["creatures"].size()
	ok(gn.near_n(a) == 100 and size == 150, "the first starts with %d of its 100 (%d in the formation)" % [gn.near_n(a), size])
	ok(gn.near_n(e) == 0, "the one that's off has %d" % gn.near_n(e))
	# a pilot beside it, so they come up on foot
	var pl = Game.player
	while pl == null or not pl.alive:
		await get_tree().physics_frame
		pl = Game.player
	var at: Vector3 = a["at"]
	pl.pos = at + Vector3(500, 60, 0)
	await ticks(60)
	print("NEAR A HUMAN: %s" % sw.near_human(at, gn.WALK_R))
	cull(sw, a, 60)
	var after: int = gn.near_n(a)
	var made0 := int(a["made"])
	ok(after <= 45, "60 killed: %d left" % after)
	var ups := {}  # tick -> how many came up in it
	var from_hole := 0
	var seen := {}
	var last := made0
	for i in 20 * 60:
		pl.pos = at + Vector3(500, 60, 0)
		await get_tree().physics_frame
		if int(a["made"]) != last:
			ups[i] = int(a["made"]) - last
			last = int(a["made"])
			for id in sw.gen_walk:
				if not seen.has(id):
					seen[id] = i
					if Vector2(sw._pos[id].x - at.x, sw._pos[id].z - at.z).length() < 12.0:
						from_hole += 1
	var n20 := last - made0
	ok(n20 >= 13 and n20 <= 28, "20 s: %d came up (60 a minute)" % n20)
	ok(ups.size() >= n20 * 0.7, "in %d separate moments" % ups.size())
	ok(from_hole >= n20 * 0.8, "%d of them out of the hole" % from_hole)
	var out := 0
	var old := 0
	for id in seen:
		if 1200 - int(seen[id]) < 600:
			continue
		old += 1
		var place := Vector2(sw._off[id].x, sw._off[id].z)
		if Vector2(sw._pos[id].x - at.x, sw._pos[id].z - at.z).distance_to(place) < maxf(place.length() * 0.5, 14.0):
			out += 1
	ok(old > 3 and out >= old * 0.8, "%d of the %d up for 10 s are at their places or well on the way" % [out, old])
	# to the full, and no further
	var top := 0
	var t := 0
	while t < 60 * 60 and gn.near_n(a) < 100:
		t += 1
		await get_tree().physics_frame
	for i in 600:
		await get_tree().physics_frame
		top = maxi(top, gn.near_n(a))
	ok(top >= 97 and top <= 104, "it fills up to %d and stops" % top)
	# off, on, total, mix
	gn.switch("op_north_hole", false)
	cull(sw, a, 40)
	var m1 := int(a["made"])
	await ticks(300)
	ok(int(a["made"]) == m1, "off: none come up")
	a["total"] = m1 + 5
	gn.switch("op_north_hole", true)
	await ticks(900)
	ok(int(a["made"]) == m1 + 5, "a total: 5 more, then no more (%d)" % (int(a["made"]) - m1))
	while m.mission_t < 75.0 and not e["on"]:
		await get_tree().physics_frame
	await ticks(1200)
	ok(e["on"] and int(e["made"]) > 5, "the event turned the second on: %d up" % int(e["made"]))
	var gr := (e["b"]["creatures"] as Array).filter(func(c): return Swarm.bkind(c) == "grappler").size()
	ok(gr > 0 and gr < e["b"]["creatures"].size() / 2, "its mix: %d of %d Grappler-class" % [gr, e["b"]["creatures"].size()])
	var t0 := Time.get_ticks_usec()
	for i in 200:
		gn._tick(a)
		gn.near_n(a)
	print("COST: %.1f us a look, one look a generator every 0.25 s" % ((Time.get_ticks_usec() - t0) / 200.0))
	print("GENERATOR TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad > 0 else 0)
