extends Node
## NEW BETA CLASSES' check (0.7.12, scripts/beta_classes.gd, docs/MODDING.md "New BETA classes"): a debug battle with the example
## mod's two classes standing half and half with the game's own of the same base, watched for 25 s: born with their own numbers
## and materials, walk in, break off, hit the pilot, are shot, die, stand again. The originals beside them keep theirs.
## Prints BCLASS ok / FAIL lines, then BCLASS PASS / FAIL. Run (headless, ~1.5 min; --swarm=gd too):
##   godot --headless --audio-driver Dummy --path . res://tools/beta_class_test.tscn -- --mods-dir=<repo>/mods_example
##     --mods=example_beta_class --debug-scenes-file=res://tools/debug/beta_class_scenes.json --debug-scene=beta_class
## Without --mods: the same battle, whose classes no mod has: a line in the log each, and every BETA the game's own.

var fails := 0
var t := 0.0
var step := 0
var s: Swarm
var hits := {}  # "class|part" -> [n, least, most]
var out_n := {}  # class -> the most seen broken off at once
var fast := {}  # class -> the fastest seen on foot, m/s
var was := {}
var by := {}  # class index -> its creatures


func ok(v: bool, what: String) -> void:
	print("BCLASS %s  %s" % ["ok  " if v else "FAIL", what])
	fails += 0 if v else 1


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "BetaClassWatch"
	tree.root.add_child(n)
	tree.change_scene_to_file("res://main.tscn")


func _cls_of(id: int) -> int:
	return 0 if s._cls.is_empty() else int(s._cls[id])


func _key(c: Dictionary) -> String:
	return s._dk(c["id"])


func _physics_process(dt: float) -> void:
	if Swarm._cur == null or not is_instance_valid(Swarm._cur) or not Swarm._cur.is_inside_tree() or Game.player == null or Swarm._cur.creatures.is_empty():
		return
	if s == null:
		s = Swarm._cur
		s.player_hit.connect(func(_slot, part, amount, kind):
			var k := "%s|%s" % [kind, part]
			var h: Array = hits.get(k, [0, INF, -INF])
			hits[k] = [h[0] + 1, minf(h[1], amount), maxf(h[2], amount)])
	t += dt
	if step == 0 and t > 1.0:
		step = 1
		_born()
	if step == 1 and Engine.get_physics_frames() % 6 == 0:
		_watch()
	if step == 1 and t > 25.0:
		step = 2
		_end()


func _mean(l: Array, f: Callable) -> float:
	return l.reduce(func(a, c): return a + float(f.call(c)), 0.0) / maxf(l.size(), 1.0)


func _born() -> void:
	for c in s.creatures:
		var k := _key(c)
		if not by.has(k):
			by[k] = []
		by[k].append(c)
	for k in by:
		var l: Array = by[k]
		print("BCLASS born %s: %d, hp %.2f, speed %.1f m/s, roles %s, unflinching %d" % [k, l.size(), _mean(l, func(c): return Swarm.bhp(c)),
			_mean(l, func(c): return s._vspd[c["id"]]) * float(Swarm.KINDS[Swarm.bkind(c0(l))]["speed"]), str(_roles(l)), l.filter(func(c): return s._vnf[c["id"]] == 1).size()])
	if not BetaClasses.any():
		ok(s._cls.is_empty() and by.keys().all(func(k): return Swarm.KIND_I.has(k)), "no mod: every BETA the game's own, no class store")
		return
	if BetaClasses.find("example_bulwark") < 0 or BetaClasses.find("example_runner") < 0:
		ok(by.keys().all(func(k): return Swarm.KIND_I.has(k) or BetaClasses.find(String(k).get_slice(":", 1)) >= 0), "a mod with only some of them: those it has, the rest the game's own")
		return
	ok(by.has("tank:example_runner") and by.has("grappler:example_bulwark"), "both classes stand in the battle")
	_mass()
	ok(absi((by["tank"] as Array).size() - 1 - (by["tank:example_runner"] as Array).size()) <= 1, "half the Tank-class are runners (and one asleep far off)")
	ok((by["tank:example_runner"] as Array).all(func(c): return s._vrole[c["id"]] == Swarm.ROLE_SPEAR and s._vnf[c["id"]] == 1), "runners: all spearheads, none flinch")
	for k in ["tank:example_runner", "grappler:example_bulwark"]:
		var c: Dictionary = by[k][0]
		var ch: Dictionary = s._chv[c["id"]]
		ok(String(ch["kind"]) == k and (ch["list"] as Array).all(func(x): return _key(x) == k), "%s: in a chunk of its own" % k)
		var m: ShaderMaterial = s._mats[k]
		ok((ch["mi"][0] as MultiMeshInstance3D).material_override == m and m != s._mats[Swarm.bkind(c)], "%s: drawn with its own material, size %.3f (base %.3f), tint %s" % [k, float(m.get_shader_parameter("kind_k")), float(s._mats[Swarm.bkind(c)].get_shader_parameter("kind_k")), str(m.get_shader_parameter("class_tint"))])
	var names: Array = Swarm._cls_shader().get_shader_uniform_list().map(func(u): return String(u["name"]))
	var base: Array = (load("res://shaders/swarm.gdshader") as Shader).get_shader_uniform_list().map(func(u): return String(u["name"]))
	ok("class_tint" in names and not "class_tint" in base and names.size() == base.size() + 1, "the tint's shader reads (%d uniforms), the game's own has no tint (%d)" % [names.size(), base.size()])
	ok(BetaClasses.name_of(by["grappler:example_bulwark"][0]) == "Bulwark-class" and BetaClasses.name_of(by["grappler"][0]) == "", "the sensor computer's names")


## The far tier: still in their formation (never broken off), hit there: their own hit points and armour, and dead in their own chunk.
func _mass() -> void:
	for k in ["tank", "tank:example_runner", "grappler", "grappler:example_bulwark"]:
		var far: Array = by[k].filter(func(c): return Swarm.balive(c) and not Swarm.bdet_or(c, false) and absf(s._xfm[c["id"]].origin.x) < 400.0 and absf((s.blobs[Swarm.bblob(c)]["pos"] as Vector3).x) > 1500.0)
		if far.is_empty():
			ok(false, "%s: some in the far mass" % k)
			continue
		var c: Dictionary = far[0]
		var h := Swarm.bhp(c)
		var fw := -Basis(Vector3.UP, float(Swarm.byaw(c))).z
		s.hit(c, 0.5, -fw, 0)
		var lost := h - Swarm.bhp(c)
		ok(is_equal_approx(lost, 0.2 if k == "grappler:example_bulwark" else 0.5), "far mass, %s: a 0.5 round from the front takes %.2f of %.2f" % [k, lost, h])
		s.hit(c, 200.0, Vector3(0, 0, 1), 0)
		ok(not Swarm.balive(c), "far mass, %s dies there" % k)


func c0(l: Array) -> Dictionary:
	return l[0]


func _roles(l: Array) -> Array:
	var r := [0, 0, 0, 0]
	for c in l:
		r[s._vrole[c["id"]]] += 1
	return r


func _watch() -> void:
	var n := {}
	for k in by:
		for c in by[k]:
			if not Swarm.balive(c) or not Swarm.bdet_or(c, false):
				was.erase(c["id"])
				continue
			n[k] = int(n.get(k, 0)) + 1
			var p: Vector3 = Swarm.bpos(c)
			if was.has(c["id"]):
				var v := Vector2(p.x - was[c["id"]].x, p.z - was[c["id"]].z).length() / 0.1
				if v < 70.0:
					if not fast.has(k):
						fast[k] = []
					if v > 3.0 and Vector2(p.x - Game.player.pos.x, p.z - Game.player.pos.z).length() > 70.0 and not k in ["destroyer"]:
						fast[k].append(v)  # (walking in, not yet round the pilot)
			was[c["id"]] = p
	for k in n:
		out_n[k] = maxi(out_n.get(k, 0), n[k])


## A whole, living one of `k`; `front`: shot from ahead of it.
func _shoot(k: String, dmg: float) -> float:
	for c in by[k]:
		if Swarm.balive(c) and Swarm.bdet_or(c, false):
			var h := Swarm.bhp(c)
			var p: Vector3 = Swarm.bpos(c)
			var fw := -Basis(Vector3.UP, float(Swarm.byaw(c))).z
			s.hit(c, dmg, -fw, 0)  # (from: the way the round flies)
			return h - Swarm.bhp(c)
	return -1.0


func _end() -> void:
	print("BCLASS broken off, most at once: %s" % str(out_n))
	for k in fast:
		(fast[k] as Array).sort()
		if not fast[k].is_empty():
			print("BCLASS walking in %s: median %.1f m/s of %d looks" % [k, fast[k][fast[k].size() / 2], fast[k].size()])
	print("BCLASS hits on the pilot [n, least, most]: %s" % str(hits))
	print("BCLASS stale slots %d" % s.stale_slots)
	if by.has("tank:example_runner") and by.has("grappler:example_bulwark"):
		for k in ["tank:example_runner", "grappler:example_bulwark", "tank", "grappler"]:
			ok(int(out_n.get(k, 0)) > 0, "%s broke off and came on" % k)
		ok(hits.keys().any(func(h): return String(h).begins_with("grappler")) , "Grappler-class of either class hit the pilot")
		var gc: Dictionary = by["grappler"][0]
		var bc: Dictionary = by["grappler:example_bulwark"][0]
		hits.clear()
		for c in [gc, bc]:
			s._grapple_hit(c, Game.player, false, 1.0, 1.0)
		ok(hits.values().any(func(h): return int(h[0]) == 2 and is_equal_approx(float(h[1]), 1.0) and is_equal_approx(float(h[2]), 1.5)) or hits.size() == 2 and hits.values().any(func(h): return is_equal_approx(float(h[2]), 1.5)), "the same swipe: 1.0 from a grappler, 1.5 from a bulwark %s" % str(hits))
		s.latched[-77] = [by["tank"][0], by["tank:example_runner"][0]]
		ok(is_equal_approx(s.cling_k(-77), 0.85), "clinging bites, a tank and a runner: x %.2f" % s.cling_k(-77))
		s.latched.erase(-77)
		var a := _shoot("grappler", 1.0)
		var b := _shoot("grappler:example_bulwark", 1.0)
		ok(a > 0.0 and b >= 0.0 and b < a, "a rifle round from the front: grappler loses %.3f, bulwark %.3f" % [a, b])
		for k in ["tank:example_runner", "grappler:example_bulwark"]:
			var live: Array = by[k].filter(func(c): return Swarm.balive(c) and Swarm.bdet_or(c, false))
			if live.is_empty():
				ok(false, "%s: one left to kill" % k)
				continue
			var c: Dictionary = live[0]
			for i in 60:
				if Swarm.balive(c):
					s.hit(c, 5.0, Vector3(0, 0, 1), 0)
			ok(not Swarm.balive(c), "%s dies" % k)
			for i in 240:
				await get_tree().physics_frame
			var ch: Dictionary = s._chv[c["id"]]
			ok(String(ch["kind"]) == k and (ch["mi"][0] as MultiMeshInstance3D).material_override in [s._mats[k + "_dead"], s._mats[k]], "%s: its corpse in its own class's chunk (%s, variant %d)" % [k, ch["kind"], int(ch.get("mv", 0))])
	print("BCLASS %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit(0 if fails == 0 else 1)
