extends Node
## THE BETA LASERS' NUMBERS' check (0.7.12: data/beta_kinds.json "fire", docs/MODDING.md "The lasers"): one frozen moment of a
## debug battle in the hills (Laser-class, Heavy Laser-class, a herd, a fort-laser), and everything the lasers decide asked of it
## in one go, with fixed seeds and fixed steps: ceilings, floors, masks, who shoots, shells taken, a scripted flight's whole
## ceiling / warning / charge stream, a wingman's exposure, the Heavy Laser-class's and the fort-laser's picks. Every value goes
## into a file, bit for bit: run it before a change and after, and compare the two (tools/laser_fire_cmp.py FILE FILE).
##   godot --headless --audio-driver Dummy --path . res://tools/laser_fire_test.tscn -- --lf-dump=<file>
##     --debug-scenes-file=res://tools/debug/laser_fire_scenes.json --debug-scene=laser_fire
## With a mod on (--mods-dir= --mods=) the same dump shows what the mod's numbers changed.

var l: LaserNet
var sec := {}  # section -> PackedFloat64Array
var cur := PackedFloat64Array()
var wait := 0


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserFireWatch"
	tree.root.add_child(n)
	tree.change_scene_to_file("res://main.tscn")


func put(v: Variant) -> void:
	if v is Vector3:
		cur.append(v.x)
		cur.append(v.y)
		cur.append(v.z)
	elif v is bool:
		cur.append(1.0 if v else 0.0)
	elif v is Array:
		for x in v:
			put(x)
	else:
		cur.append(float(v))


func end(name_: String, t0: int, n: int) -> void:
	sec[name_] = cur
	print("LASERFIRE %-9s %6d values  hash %08x  %.2f us each" % [name_, cur.size(), hash(cur.to_byte_array()), (Time.get_ticks_usec() - t0) / float(maxi(n, 1))])
	cur = PackedFloat64Array()


func _physics_process(_dt: float) -> void:
	if Swarm._cur == null or not is_instance_valid(Swarm._cur) or not Swarm._cur.is_inside_tree() or Game.player == null or Game.lasers == null or Swarm._cur.creatures.is_empty():
		return
	if HeavyLaser.all.size() < 2:
		return
	wait += 1
	if wait < 3:
		return
	set_physics_process(false)
	l = Game.lasers
	_run()


func _spot(rng: RandomNumberGenerator, c: Vector3, r: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := r * sqrt(rng.randf())
	var x := c.x + cos(a) * d
	var z := c.z + sin(a) * d
	return Vector3(x, Terrain.height(x, z), z)


func _run() -> void:
	seed(4242)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var p: PilotMech = Game.player
	var sw: Swarm = Game.swarm
	var m = HeavyLaser.all[0].m
	# (the same moment every run, whatever the frames before it did: each formation's place rounded, the clock from 0)
	for b in sw.blobs:
		var bp: Vector3 = b["pos"]
		b["pos"] = Vector3(snappedf(bp.x, 10.0), bp.y, snappedf(bp.z, 10.0))
	l.now = 100.0
	l._ready_at.clear()
	l._place()
	var t0 := Time.get_ticks_usec()
	for s in l.sites:
		put(s)
	put([l.max_range, l.recharge, l.charge_time, l.ops_ceiling, l.sites.size()])
	end("sites", t0, 1)
	var c: Vector3 = p.pos

	t0 = Time.get_ticks_usec()
	for i in 4000:
		var q := _spot(rng, c, 9000.0 if i % 2 == 0 else 2500.0)
		var top := LaserNet.body_top(float(i % 3) * 0.5)
		put(l.feet_both(q.x, q.z, top))
		put(l.floor_at(q.x, q.z, top))
	end("ceilings", t0, 4000)

	t0 = Time.get_ticks_usec()
	for i in 600:
		var s: Vector3 = l.sites[i % l.sites.size()]
		var q := s + Vector3(rng.randf_range(-160, 160), 0, rng.randf_range(-160, 160))
		put(l.feet_both(q.x, q.z, 6.0))
		put(l.floor_at(q.x, q.z, 6.0))
		put(l._ceiling_from_gd(s, q.x, q.z, 1.0, false))
		put(l.ceiling_from(s, q.x, q.z, 2.0, false))
	for i in 200:
		put(l.envelope(float(i) * 60.0))
		put(LaserNet.curve(float(i) * 60.0))
	end("near", t0, 600)

	t0 = Time.get_ticks_usec()
	var blocked := 0
	for i in 4000:
		var k := i % l.sites.size()
		var q := _spot(rng, c, 2600.0) + Vector3(0, rng.randf_range(0.0, 60.0), 0)
		if i % 5 == 0:
			q = l.sites[k] + Vector3(rng.randf_range(-120, 120), rng.randf_range(0, 30), rng.randf_range(-120, 120))
		var r := l.masked_line(l.sites[k], q, l._who_id[k], i % 3 == 1, i % 3 != 2, i % 7 == 0)
		blocked += 1 if r else 0
		put(r)
		put(hash(l.mask_by) if r else 0)
	print("LASERFIRE lines blocked by BETA: %d of 4000" % blocked)
	end("masks", t0, 4000)

	t0 = Time.get_ticks_usec()
	for i in 1500:
		l.now += 0.05
		l._mask_budget = LaserNet.MASK_BUDGET
		l._solid_left = LaserNet.SOLID_BUDGET
		if i % 20 == 0:
			l._place()
		var q := _spot(rng, c, 3000.0) + Vector3(0, rng.randf_range(0.0, 200.0), 0)
		var fb: Array = l.feet_burn(q.x, q.z, 6.0)
		put(l.shooter_at(q, 6.0, int(fb[1]), i % 4) if int(fb[1]) >= 0 and q.y > float(fb[0]) else -2)
	end("shooters", t0, 1500)

	t0 = Time.get_ticks_usec()
	var took := 0
	for i in 900:
		l.now += 0.25
		var q := _spot(rng, c, 7000.0) + Vector3(0, rng.randf_range(20.0, 900.0), 0)
		var r: bool = l.intercept_shell(q) if i % 2 == 0 else l.intercept(q, INF, i % 3 == 0)
		took += 1 if r else 0
		put(r)
		put(l._ready_at.values().reduce(func(a, x): return a + float(x), 0.0))
	print("LASERFIRE shells taken: %d of 900" % took)
	end("shells", t0, 900)

	# A flight of 90 s through and over the herd, up and down through the ceiling, a tick at a time.
	l.now += 60.0
	l._ready_at.clear()
	t0 = Time.get_ticks_usec()
	var shots := 0
	var under := 0  # (shots at a pilot under the ceiling the HUD showed them: never)
	var last := {}  # Laser-class -> when it last fired; the shortest rest of any
	var rest := INF
	var charge0 := -1.0
	var charged: Array = []
	var agl_c := 0.0
	var at := c
	for i in 5400:
		var t := i / 60.0
		var fwd := Vector3(sin(t * 0.21) * 60.0, 0, -70.0 if t < 45.0 else 70.0)
		at += fwd / 60.0
		var g := Terrain.height(at.x, at.z)
		var agl := maxf(0.0, 45.0 + 70.0 * sin(t * 0.55) + 8.0 * sin(t * 3.1))
		p.pos = Vector3(at.x, g + agl, at.z)
		p.vel = Vector3(fwd.x, 0, fwd.z)
		p.agl = agl
		p.ground_h = g
		var was: float = l.last_beam_t
		l.update_player(p, 1.0 / 60.0)
		if l.charge > 0.0 and charge0 < 0.0:
			charge0 = l.now
		elif l.charge <= 0.0:
			charge0 = -1.0
		agl_c += minf(l.ceiling - g, 1000.0)
		if l.last_beam_t != was:
			shots += 1
			under += 1 if p.pos.y <= l.ceiling else 0
			charged.append(snappedf(l.now - charge0, 0.01))
			for id in l._ready_at:
				if float(l._ready_at[id]) > l.now and float(last.get(id, [0.0, -1.0])[1]) != float(l._ready_at[id]):
					if last.has(id):
						rest = minf(rest, l.now - float(last[id][0]))
					last[id] = [l.now, float(l._ready_at[id])]
		put([l.ceiling, l.margin, l.margin_ahead, l.burn, l.burn_margin, l.level, l.charge, l.masked, l.seen_by, l.alarm(), l.ceil_src, l.ceil_label, l.aim_off])
	print("LASERFIRE the flight: %d shots at the pilot, %d of them under the ceiling the HUD showed%s; charged %s s; the same one again after %.1f s at the least; the ceiling %.1f m up on average" % [
		shots, under, "" if under == 0 else "  FAIL", str(charged), rest, agl_c / 5400.0])
	end("flight", t0, 5400)

	# A wingman's exposure over the same ground.
	var w: Wingman = null
	for x in Game.wing:
		if x is Wingman:
			w = x
	if w != null:
		l.now += 60.0
		t0 = Time.get_ticks_usec()
		at = c
		w.chaff_loads = 0
		var n := 0
		for i in 2400:
			var t := i / 60.0
			at += Vector3(20.0, 0, -60.0) / 60.0
			l.now += 1.0 / 60.0
			l._mask_budget = LaserNet.MASK_BUDGET
			l._solid_left = LaserNet.SOLID_BUDGET
			if i % 10 == 0:
				l._place()
			var g := Terrain.height(at.x, at.z)
			w.pos = Vector3(at.x, g + maxf(0.0, 60.0 + 70.0 * sin(t * 0.7)), at.z)
			w._ceil_res = l.feet_both(w.pos.x, w.pos.z, LaserNet.body_top(w.model.stance))
			w._xcall_t = w._t  # (called already: the shot goes at once)
			var was: int = w.lasered_n
			w._exposure(1.0 / 60.0, l)
			n += w.lasered_n - was
			put([w._expose_t, w._hold_by, w.lasered_n])
		print("LASERFIRE a wingman over it: %d shots" % n)
		end("wingman", t0, 2400)

	# The Heavy Laser-class: what each can hit, the deck as a ceiling, then 200 s of their cycle at the same flight.
	for hl in HeavyLaser.all:
		hl.marked = true
	t0 = Time.get_ticks_usec()
	var hn := [0, 0, 0]
	for i in 1500:
		var q := _spot(rng, c, 5000.0)
		var dc := HeavyLaser.deck_cap(q.x, q.z)
		put(dc)
		p.pos = q + Vector3(0, rng.randf_range(0.0, 130.0), 0)
		var hits: bool = HeavyLaser.all[i % 2].can_hit(p)
		put(hits)
		hn[0] += 1 if hits else 0
		if hits and p.pos.y + 6.0 <= dc - 0.01:
			hn[1 if Vector2(HeavyLaser.all[i % 2].pos.x - q.x, HeavyLaser.all[i % 2].pos.z - q.z).length() <= 3000.0 else 2] += 1
	print("LASERFIRE the Heavy Laser-class can hit %d of 1500; under the ceiling the HUD shows: %d within its 3 km, %d further out" % hn)
	end("heavy_see", t0, 1500)
	t0 = Time.get_ticks_usec()
	at = c
	for i in 6000:
		var t := i / 30.0
		at += Vector3(sin(t * 0.2) * 40.0, 0, -30.0 if t < 100.0 else 30.0) / 30.0
		p.pos = Vector3(at.x, Terrain.height(at.x, at.z) + maxf(0.0, 40.0 + 50.0 * sin(t * 0.3)), at.z)
		for hl in HeavyLaser.all:
			hl._process_body(1.0 / 30.0)
			put([["idle", "charge", "fire", "vent", "dead"].find(hl.state), hl.st, hl.cool, hl.yaw, -1 if hl.target == null else HeavyLaser._slot_of(hl.target)])
			put(hl.aim)
	end("heavy_run", t0, 12000)

	var f = BetaBig.spawn(m, "fort_laser", Vector3(c.x + 100.0, 0, c.z - 900.0), 0.0, 77)
	if f != null:
		f.awake = true
		t0 = Time.get_ticks_usec()
		at = c
		for i in 3000:
			var t := i / 30.0
			at += Vector3(sin(t * 0.2) * 40.0, 0, -8.0) / 30.0
			p.pos = Vector3(at.x, Terrain.height(at.x, at.z) + maxf(0.0, 40.0 + 50.0 * sin(t * 0.3)), at.z)
			f._place_eyes()
			f._choose(1.0 / 30.0)
			for k in f.eyes.size():
				f._eye_tick(k, 1.0 / 30.0)
				put([["idle", "charge", "fire", "dark"].find(f.eyes[k].state), f.eyes[k].st, f.eyes[k].cool])
		end("fort", t0, 3000)

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lf-dump="):
			var fa := FileAccess.open(a.substr(10), FileAccess.WRITE)
			fa.store_var(sec)
			fa.close()
			for k in sec:
				var fb := FileAccess.open(a.substr(10) + "." + k, FileAccess.WRITE)
				fb.store_buffer((sec[k] as PackedFloat64Array).to_byte_array())
				fb.close()
	print("LASERFIRE DONE")
	get_tree().quit()
