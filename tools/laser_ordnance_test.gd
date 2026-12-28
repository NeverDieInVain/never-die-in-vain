extends Node
## THE LASER-CLASS AND THE ORDNANCE: LaserNet's native pick (LaserSight.ic_pick) against the script's (_pick_gd), one frozen horde with
## 128 Laser-class in it, thousands of shells at fixed seeds: high, low behind the hills, down among the BETA, out of reach; Laser-class at rest,
## busy, stunned, asleep, dead; BETA broken off, clinging, leaping, on post. The same one, and the same reasons, or ORDNANCE FAIL. Then what
## each costs, and what a mod's numbers do.
##   godot --headless --audio-driver Dummy --path . res://tools/laser_ordnance_test.tscn --
##     --debug-scenes-file=res://tools/debug/laser_fire_scenes.json --debug-scene=laser_ordnance

const N := 6000
const WHY := ["", "tried", "busy", "at rest", "asleep", "below its line", "masked by BETA"]
var l: LaserNet
var wait := 0


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserOrdnanceWatch"
	get_tree().root.add_child(n)
	get_tree().change_scene_to_file("res://main.tscn")


func _physics_process(_dt: float) -> void:
	if Swarm._cur == null or not is_instance_valid(Swarm._cur) or not Swarm._cur.is_inside_tree() or Game.player == null or Game.lasers == null or Swarm._cur.creatures.is_empty():
		return
	wait += 1
	if wait < 3:
		return
	set_physics_process(false)
	l = Game.lasers
	_run()
	print("ORDNANCE DONE")
	get_tree().quit()


func _shell(rng: RandomNumberGenerator, sw: Swarm, i: int) -> Vector3:
	var c: Dictionary = sw.lasers[rng.randi() % sw.lasers.size()]
	var w := LaserNet._where(sw, c["id"])
	var far := 6500.0 if i % 5 == 0 else (400.0 if i % 5 == 1 else 3500.0)
	var a := rng.randf() * TAU
	var d := far * sqrt(rng.randf())
	var x := w.x + cos(a) * d
	var z := w.z + sin(a) * d
	var up := rng.randf_range(0.0, 25.0) if i % 3 == 0 else (rng.randf_range(0.0, 200.0) if i % 3 == 1 else rng.randf_range(200.0, 2500.0))
	return Vector3(x, Terrain.height(x, z) + up, z)


func _run() -> void:
	seed(77)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sw: Swarm = Game.swarm
	for b in sw.blobs:
		var bp: Vector3 = b["pos"]
		b["pos"] = Vector3(snappedf(bp.x, 10.0), bp.y, snappedf(bp.z, 10.0))
	l.now = 100.0
	l._ready_at.clear()
	l._ic_n = -1
	l._place()
	l._pick(Vector3.ZERO, 10.0, 0)
	print("ORDNANCE %d Laser-class of %d BETA; the native pick %s" % [sw.lasers.size(), sw.creatures.size(), "on" if l._ic == 1 else "OFF"])
	# A third of the horde broken off, some of them clinging, leaping, on post.
	var broke := 0
	for c: Dictionary in sw.creatures:
		var id: int = c["id"]
		if rng.randf() < 0.33 and sw._det[id] == 0 and sw._ki[id] != Swarm.K_LASER:
			sw._break_off(c, sw.blobs[sw._bl[id]])
			sw._gput(c, id, sw._pos[id])
			broke += 1
			var x := rng.randf()
			if x < 0.1:
				sw._fl[id] = sw._fl[id] | Swarm.F_LATCHED
			elif x < 0.2:
				sw._fx[id] = sw._fx[id] | Swarm.X_SP
			elif x < 0.4:
				sw._lift[id] = rng.randf_range(0.0, 40.0)
		if rng.randf() < 0.03:
			sw._alive[id] = 0
	var fl0 := LaserNet.IC_OPEN | LaserNet.IC_LOG
	var same := 0
	var bad := 0
	var hits := 0
	var tot := PackedInt64Array([0, 0, 0, 0, 0, 0, 0])
	var none := 0
	for i in N:
		l.now += 0.03
		var id: int = sw.lasers[rng.randi() % sw.lasers.size()]["id"]
		if i % 2 == 0:
			l._shot(id)
		if i % 3 == 0:
			l._mark_busy(rng.randi() % l._who_id.size())
		if i % 50 == 0:
			sw._blade_stuns[id] = Vector2(sw._herd_t + 1000.0, sw._herd_t + 1000.0) if sw._blade_stuns.size() < 6 else Vector2.ZERO
		if i % 400 == 0:
			var lb: Dictionary = sw.blobs[sw._bl[id]]
			lb["asleep"] = not lb.get("asleep", false)
		var q := _shell(rng, sw, i)
		var fl := fl0 | (LaserNet.IC_BUSY if i % 4 != 0 else 0) | (LaserNet.IC_ASLEEP if i % 7 < 4 else 0) | (LaserNet.IC_NO_ENV if i % 11 == 0 else 0) | (LaserNet.IC_NO_MASK if i % 13 == 0 else 0)
		if i % 6 == 0:
			fl &= ~LaserNet.IC_LOG  # (the short way through the list too)
		var r := LaserNet.SHELL_REACH if i % 3 != 2 else (l.max_range if i % 2 == 0 else 600.0)
		var a := l._pick(q, r, fl)
		var ra: PackedInt32Array = l._ls.ic_report() if l._ic == 1 else l._ic_rep
		var g := l._pick_gd(q, r, fl)
		var rg := l._ic_rep
		if a != g or ((fl & LaserNet.IC_LOG) != 0 and ra != rg):
			bad += 1
			if bad <= 8:
				print("ORDNANCE differs #%d at %s: native %d %s, script %d %s" % [i, q, a, ra, g, rg])
		else:
			same += 1
		hits += 1 if g >= 0 else 0
		if fl & LaserNet.IC_LOG:
			none += 1 if rg[1] + rg[2] + rg[3] + rg[4] == 0 else 0
			for k in range(1, 7):
				tot[k] += rg[k]
	var why := PackedStringArray()
	for k in range(1, 7):
		why.append("%s %d" % [WHY[k], tot[k]])
	print("ORDNANCE %s: %d shells, %d the same, %d different; %d taken; none in reach %d; Laser-class: %s; %d BETA broken off" % ["PASS" if bad == 0 and l._ic == 1 else "FAIL", N, same, bad, hits, none, ", ".join(why), broke])
	# What it costs: the same 3,000 shells, no counting, everyone charged.
	for b in sw.blobs:
		b["asleep"] = false
	sw._blade_stuns.clear()
	l.now += 1000.0
	for low in [0, 1]:
		var qs := PackedVector3Array()
		for i in 3000:
			var q := _shell(rng, sw, 2 if low == 0 else i * 3 + 1)
			qs.append(q)
		var fl := LaserNet.IC_OPEN | LaserNet.IC_BUSY
		var t0 := Time.get_ticks_usec()
		for q in qs:
			l._pick(q, LaserNet.SHELL_REACH, fl)
		var t1 := Time.get_ticks_usec()
		for q in qs:
			l._pick_gd(q, LaserNet.SHELL_REACH, fl)
		var t2 := Time.get_ticks_usec()
		print("ORDNANCE COST %s: native %.1f us a shell, script %.1f (a barrage's 40 in a tick: %.2f ms, %.2f)" % ["high over them" if low == 0 else "low over them", (t1 - t0) / 3000.0, (t2 - t1) / 3000.0, (t1 - t0) / 75000.0, (t2 - t1) / 75000.0])
	# What a mod's numbers (or the game's) do, whole looks: 1,500 shells of each sort, everyone charged at the start of each.
	for o in 5:
		l._ready_at.clear()
		l._busy.clear()
		l._ic_n = -1
		l.now += 1000.0
		rng.seed = 31
		var took := 0
		for i in 1500:
			l.now += 0.05
			took += 1 if l.intercept_shell(_shell(rng, sw, i), o) else 0
		print("ORDNANCE TAKEN %-10s %d of 1500" % [["shells", "rockets", "chaff", "containers", "missiles"][o], took])
