extends Node
## WHO SEES WHOM ROUND THE SEAWALL (2026-12-25): the AI wing's sight (Wingman._sight) and a gun's (Weapons.wall_clear: PINTLE AUTO, the aux
## pylons, the salvo, and as SeawallSite.cut the rounds) against a plain march through the wall's own footprint. A machine across the
## walkway, one behind the wall on the ground, one hovering behind it, one on the beach; BETA on the beach, on the sea face, on the
## walkway and in the town.
##   godot --headless --audio-driver Dummy --path . res://tools/wall_sight_test.tscn -- --debug-scene=seawall_top
## WALL SIGHT PASS / FAIL.

const GUN := Vector2(7.0, 11.0)  # a hand's muzzle, aimed: m on toward the target, m over the feet
const GAPS := [1.5, 10, 25, 50, 75, 100, 125, 150, 175, 200, 250, 300]  # m off the sea face
var wait := 0
var bad := 0
var sw: SeawallSite
var arc := 0.0
var near: Array = []  # the segments round the place


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "WallSightTest"
	tree.root.add_child(n)
	tree.change_scene_to_file("res://main.tscn")


func ok(what: String, yes: bool, more := "") -> void:
	if not yes:
		bad += 1
	print("WALLSIGHT %s  %s  %s" % ["ok  " if yes else "FAIL", what, more])


## A line that only shaves an edge: 0.6 m up or down at the target, or the same at the muzzle, answers otherwise.
func shaves(a: Vector3, b: Vector3) -> bool:
	var u := Vector3(0, 0.6, 0)
	var o := {}
	for q: float in [march(a, b + u), march(a, b - u), march(a + u, b), march(a - u, b), march(a, b)]:
		o[q < 6.0] = true
	return o.size() > 1


## The first concrete on the line a -> b, step by step: how far short of b it is (m), -1 none.
func march(a: Vector3, b: Vector3) -> float:
	var d := a.distance_to(b)
	var n := ceili(d * 2.0)
	for k in n + 1:
		var q := a.lerp(b, float(k) / n)
		if q.y < sw._top and absf(Vector2(q.x, q.z).distance_to(SeawallSite.ARC_C) - arc) < 60.0 and _in(q):
			return d * (1.0 - float(k) / n)
	return -1.0


func _in(q: Vector3) -> bool:
	var p := Vector2(q.x, q.z)
	for i: int in near:
		var ab := sw.seg_b[i] - sw.seg_a[i]
		var u := (p - sw.seg_a[i]).dot(ab.normalized())
		if sw.seg_broken[i] == 0 and u >= 0.0 and u <= ab.length() and absf((p - sw.seg_a[i]).dot(sw.seg_n[i])) <= sw._hw:
			return true
	return false


func _physics_process(_dt: float) -> void:
	sw = SeawallSite.current
	if sw == null or Game.player == null or Game.swarm == null or Game.props == null:
		return
	wait += 1
	if wait < 60:
		return
	set_physics_process(false)
	var si := sw._seg_near(Vector2(0.0, -8800.0))
	var n2: Vector2 = sw.seg_n[si]
	var mid := Vector2(sw.seg_mid[si].x, sw.seg_mid[si].z)
	var at := func(off: float, along := 0.0) -> Vector2: return mid + n2 * off + Vector2(-n2.y, n2.x) * along
	arc = mid.distance_to(SeawallSite.ARC_C)
	for i in sw.seg_a.size():
		if sw.seg_a[i].distance_to(mid) < 700.0:
			near.append(i)
	# up on the walkway: BETA on the beach, along it too
	for off in [-14.0, -8.0, 0.0, 8.0, 14.0]:
		var f2: Vector2 = at.call(off)
		var feet := Vector3(f2.x, sw._top, f2.y)
		var row := ""
		var miss := 0
		var wrong := 0
		for g in GAPS:
			var seen := 0
			var real := 0
			for al in [-60.0, 0.0, 60.0]:
				var t2: Vector2 = at.call(sw._hw + float(g), al)
				var tp := Vector3(t2.x, Terrain.height(t2.x, t2.y) + 1.5, t2.y)
				var fl := Vector3(tp.x - feet.x, 0.0, tp.z - feet.z).normalized()
				var m := march(feet + fl * GUN.x + Vector3(0, GUN.y, 0), tp)
				var r := m < 6.0
				var s := Wingman._sight(feet + Vector3(0, 13.0, 0), tp)
				seen += int(s)
				real += int(r)
				var shave := s != r and shaves(feet + fl * GUN.x + Vector3(0, GUN.y, 0), tp)
				miss += int(r and not s and not shave)
				wrong += int(s and not r and not shave)
			row += "  %s m %d/%d" % [g, seen, real]
		ok("on the walkway %+.0f m off its middle: sees what its guns have a line to" % off, miss == 0 and wrong == 0, "seen/real of 3:%s" % row)
	# on the face and on the walkway itself
	for y in [10.0, 30.0, 50.0]:
		var t2: Vector2 = at.call(sw._hw + 1.5)
		var tp := Vector3(t2.x, y, t2.y)
		var e: Vector2 = at.call(sw._hw - 0.5)
		var c: Vector2 = at.call(0.0)
		ok("a climber %.0f m up the sea face: seen leaning over the edge, not from the middle" % y, Wingman._sight(Vector3(e.x, sw._top + 13.0, e.y), tp) and not Wingman._sight(Vector3(c.x, sw._top + 13.0, c.y), tp))
	for off in [-15.0, 0.0, 15.0]:
		var t2: Vector2 = at.call(off, 60.0)
		var c: Vector2 = at.call(0.0)
		ok("a BETA on the walkway, %+.0f m" % off, Wingman._sight(Vector3(c.x, sw._top + 13.0, c.y), Vector3(t2.x, sw._top + 1.5, t2.y)))
	# from behind it and below it, both ways: hidden (the wall alone, no buildings asked)
	for hover in [0.0, 25.0, 45.0]:
		var through := 0
		var asked := 0
		for back in [12.0, 30.0, 60.0, 120.0, 250.0]:
			for g in GAPS:
				for al in [-60.0, 0.0, 60.0]:
					var l2: Vector2 = at.call(-sw._hw - float(back))
					var b2: Vector2 = at.call(sw._hw + float(g), al)
					var land := Vector3(l2.x, Terrain.height(l2.x, l2.y) + hover, l2.y)
					var sea := Vector3(b2.x, Terrain.height(b2.x, b2.y), b2.y)
					asked += 2
					through += int(Wingman._sight(land + Vector3(0, 13.0, 0), sea + Vector3(0, 1.5, 0)))
					through += int(Wingman._sight(sea + Vector3(0, hover + 13.0, 0), land + Vector3(0, 1.5 - hover, 0)))
		ok("behind the wall %.0f m up: nothing seen through it, from either side" % hover, through == 0, "%d of %d" % [through, asked])
	# a gun's own line (the player's pylons, the rounds) against the march, muzzles anywhere about the wall
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var diff := 0
	var open := 0
	for k in 1500:
		var a2: Vector2 = at.call(rng.randf_range(-60.0, 60.0) if k % 3 == 0 else rng.randf_range(-15.0, 26.0), rng.randf_range(-100.0, 100.0))
		var a := Vector3(a2.x, sw._top + (rng.randf_range(-40.0, 40.0) if k % 3 == 0 else rng.randf_range(4.0, 16.0)), a2.y)
		var b2: Vector2 = at.call(rng.randf_range(-250.0, 350.0), rng.randf_range(-150.0, 150.0))
		var b := Vector3(b2.x, Terrain.height(b2.x, b2.y) + 1.5, b2.y)
		if (a.y < sw._top and _in(a)) or (b.y < sw._top and _in(b)):
			continue
		var m := march(a, b)
		var w := Weapons.wall_clear(a, b)
		open += int(w)
		if w != (m < 6.0) and not shaves(a, b):
			diff += 1
			print("WALLSIGHT differs: %s -> %s, the game %s, the march %.2f m short, cut %.4f" % [a, b, w, m, sw.cut(a, b)])
	ok("a gun's line = the concrete as it stands", diff == 0, "%d differ, %d open" % [diff, open])
	# ...and from the player's own pylons as they sit, across the walkway
	var p = Game.player
	var w = Game.weapons
	for off in [-14.0, 0.0, 14.0]:
		var f2: Vector2 = at.call(off)
		var by := (Vector3(f2.x, sw._top, f2.y) - (p.pos as Vector3))
		var row := ""
		var dis := 0
		for g in GAPS:
			var t2: Vector2 = at.call(sw._hw + float(g))
			var tp := Vector3(t2.x, Terrain.height(t2.x, t2.y) + 1.5, t2.y)
			var both := 0
			for i in 2:
				var from: Vector3 = w._pintle_from(i) + by
				var c := Weapons.wall_clear(from, tp)
				var life: float = sw.round_life(from, tp - from, 1.0, true)  # (the round's own flight, fired at it)
				dis += int(c != (life >= 1.0 or from.distance_to(tp) * (1.0 - life) < 6.0))
				both += int(c)
			row += "  %s m %d" % [g, both]
		ok("the player's pylons %+.0f m off the middle: picks what its rounds reach" % off, dis == 0, "guns with a line:%s" % row)
	print("WALL SIGHT %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(0 if bad == 0 else 1)
