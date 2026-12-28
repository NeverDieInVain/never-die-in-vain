extends Node
## THE SWORD BALANCE of 2026-12-27. godot --headless --audio-driver Dummy --path . res://tools/sword_balance_test.tscn -- --debug-scene=sword_balance
## The seconds a cut of each stance takes; 40 Grappler-class cut once, half two-handed, half one-handed; a Destroyer-class cut head on
## with each; what each special move strains on foot, with two swords, and in NOE. SWORDBAL lines.

var t := 0.0
var step := 0
var fails := 0
var _d: Array = []
var _at: Array = []


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _ok(yes: bool, what: String) -> void:
	if not yes:
		fails += 1
	print("SWORDBAL %s  %s" % ["PASS" if yes else "FAIL", what])


func _physics_process(dt: float) -> void:
	var sw = Swarm._cur
	if get_tree().current_scene == self or Game.player == null or sw == null or Game.sword == null:
		return
	t += dt
	var p: PilotMech = Game.player
	var heavy := Swarm.HIT_SWORD_BIT | Swarm.HIT_HEAVY_BIT
	if step == 1 and int(t * 60) % 15 == 0 and t < 3.5:
		print("SWORDBAL      %.1f s: %s m/s" % [t, _d.map(func(c): return roundi(sw._v[int(c["id"])]))])
	if step == 0 and t > 1.5:
		step = 1
		for r in [["one hand", SwordGround.Chain.SINGLE, SwordGround.Chain.SWING_RATE, 2], ["two hands", SwordGround.Chain.GREAT, SwordGround.Chain.GREAT_RATE, 4]]:
			var ls := PackedStringArray()
			var sum := 0.0
			for i in int(r[3]):
				var s: float = (r[1][i][3] - r[1][i][0]) / 60.0 / float(r[2])
				sum += s
				ls.append("%.2f" % s)
			print("SWORDBAL      %s: %s s a cut, %.2f on average" % [r[0], ", ".join(ls), sum / int(r[3])])
		var n := [0, 0]
		var dead := [0, 0]
		var most := 0.0
		for c in sw._active.duplicate():
			if Swarm.bkind(c) == "destroyer":
				_d.append(c)
			if Swarm.bkind(c) != "grappler" or not Swarm.balive(c):
				continue
			var h: int = (n[0] + n[1]) % 2
			most = maxf(most, sw._hp[int(c["id"])])
			var bits := heavy if h == 0 else Swarm.HIT_SWORD_BIT
			var at: Vector3 = Swarm.bpos(c) + Vector3(0, 8, 0)
			sw.hit_cause = Swarm.CAUSE_AP
			sw.blade_hit(c, SwordCqb.vs("grappler", 4.0, bits), (at - p.pos).normalized(), p.slot, at, bits)
			n[h] += 1
			dead[h] += 0 if Swarm.balive(c) else 1
		_ok(n[0] > 10 and dead[0] == n[0], "two hands: %d of %d Grappler-class dead in one cut (the toughest had %.2f hp)" % [dead[0], n[0], most])
		print("SWORDBAL      one hand: %d of %d" % [dead[1], n[1]])
		_ok(_d.size() == 2, "two Destroyer-class")
	elif step == 1 and t > 3.5:
		step = 2
		for i in 2:
			var c: Dictionary = _d[i]
			var y := float(Swarm.byaw(c))
			var fw := Vector3(-sin(y), 0, -cos(y))
			var at: Vector3 = Swarm.bpos(c) + fw * 14.0 + Vector3(0, 9, 0)
			sw.hit_cause = Swarm.CAUSE_AP
			var hp: float = sw._hp[int(c["id"])]
			c.erase("dfh")
			sw.blade_hit(c, 6.0, -fw, p.slot, at, heavy if i == 0 else Swarm.HIT_SWORD_BIT, -1, 0.5 if i == 0 else 0.0)
			_at.append(Swarm.bpos(c))
			print("SWORDBAL      Destroyer-class %d (%s) at %.0f m/s: %.2f damage, staggers %s" % [i, "two hands" if i == 0 else "one hand", float(sw._v[int(c["id"])]), hp - sw._hp[int(c["id"])],
				int(c.get("dfh", 0)) > 255])
		_ok(int(_d[0].get("dfh", 0)) > 255, "the heavy cut on its shield staggers it, seen")
		_ok(sw.blade_stunned(int(_d[0]["id"])), "and holds it")
	elif step == 2 and t > 3.9:
		step = 3
		var a: float = Swarm.bpos(_d[0]).distance_to(_at[0])
		var b: float = Swarm.bpos(_d[1]).distance_to(_at[1])
		_ok(a < 2.0, "0.4 s later: %.1f m on (the one cut one-handed: %.1f m)" % [a, b])
		var s := p.servo
		var mo: MechModel = Game.sword.model
		var two: bool = mo.sword2_held
		var got := {}
		for w in [["foot", false, false], ["foot, two swords", false, true], ["NOE", true, false], ["NOE, two swords", true, true]]:
			p.noe = w[1]
			mo.sword2_held = w[2]
			s.strain = 0.0
			s.special(p, "lunge")
			got[w[0]] = s.strain
			s.strain = 0.0
		p.noe = false
		mo.sword2_held = two
		_ok(got["foot"] == 15.0 and got["foot, two swords"] < got["foot"] and got["NOE"] > got["foot"], "the lunge's strain: %s" % got)
		print("SWORD BALANCE TEST: %s" % ("PASS" if fails == 0 else "FAIL"))
		get_tree().quit(1 if fails else 0)
