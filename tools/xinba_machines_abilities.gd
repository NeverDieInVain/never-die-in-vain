extends Node
## XINBA'S MOD, BUILT IN: each of his machines' own abilities set off in a real sortie and measured against what his code says it does.
## One process, one short scene a test (tools/xinba_machines_scenes.json). Run (tools/xinba_machines.sh abilities [names]):
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/xinba_machines_abilities.tscn -- --xinba=on \
##       --debug-scenes-file=res://tools/xinba_machines_scenes.json [--xb-only=cocoon_beam,foil]
## XBABIL PASS / FAIL last; a test cut short by a script error has no "done" line and fails.

const X := "res://scripts/xinba/"
const TESTS := ["armour", "speeds", "supercruise", "boom", "j36_land", "rolls", "bonus", "cocoon_beam", "cocoon_dash", "cocoon_heavy", "cocoon_fort", "shield",
	"foil", "blades", "actv", "bmpt", "project100", "phase3", "formation", "soviet", "a10c"]
var fails: Array = []
var h: Node
var m: Node
var p
var test := ""


func check(ok: bool, what: String) -> void:
	print("XBABIL %s  %s: %s" % ["ok  " if ok else "FAIL", test, what])
	if not ok:
		fails.append("%s: %s" % [test, what])


func near(a: float, b: float, share := 0.03) -> bool:
	return absf(a - b) <= maxf(absf(b) * share, 0.001)


func _ready() -> void:
	if name != "XbProbe":
		var q = (get_script() as GDScript).new()
		q.name = "XbProbe"
		get_tree().root.add_child.call_deferred(q)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	h = get_node("/root/Xinba/XinbaResearch")
	h.account.sync_native()
	Pilots.grant_unlock("tech:" + String(h.account.tech_ids.tsf["bmpt"]), "test")
	Research._set_bal("xb_ge", 5000)
	h.account.sync_native()
	h.account._gates(true)
	# the paid extras, bought as his board buys them
	test = "buying"
	var ac = h.account
	var had := int(ac.data.gold)
	check(ac.buy_cocoon("su47e") and ac.buy_cocoon("su37ub") and ac.buy_foil() and ac.buy_j20_blades() and ac.buy_speed() and ac.fit_formation(true, true), "cocoon (2), foil, J-20 blades, J-36 speed, F-47 formation bought: %d -> %d GE (%s)" % [had, int(ac.data.gold), ac.issue])
	check(not ac.buy_foil() and not ac.fit_formation(true, true), "none sold twice")
	var only: Array = TESTS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--xb-only="):
			only = Array(a.get_slice("=", 1).split(","))
	for n: String in only:
		test = n
		await call("t_" + n)
		_free_input()
		print("XBABIL done  %s" % n)
	print("XBABIL %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)


func _free_input() -> void:
	for a in ["fire_l", "fire_r", "jump", "descend", "fwd", "back", "boost"]:
		Input.action_release(a)


func fly(scene: String, tsf: String) -> void:
	_free_input()
	print("XBABIL == %s: %s in %s" % [test, tsf, scene])
	Game.stats.clear()
	MechModel.style_default = tsf
	DebugScenes.select(scene)
	var old := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file("res://main.tscn")
	while true:
		await get_tree().physics_frame
		m = get_tree().current_scene
		if m != null and m.get_instance_id() != old and m.has_method("my_tsf") and m.is_node_ready() and is_instance_valid(m.get("shield")):
			break
	p = m.player
	check(m.player_model.style_id() == tsf and p._abm_id == tsf, "it flies the %s" % tsf)


func secs(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame


## Until `cond` or `s` seconds; true if it came.
func until(s: float, cond: Callable) -> bool:
	for i in int(s * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func flat() -> float:
	return Vector2(p.vel.x, p.vel.z).length()


func lift(alt: float) -> void:
	p.pos.y = Terrain.height(p.pos.x, p.pos.z) + alt


func noe(boost: bool) -> void:
	p.auto = {"w": 1.0, "noe": true, "boost": boost}


# --- figures in flight ---

## The hull's worth from the front and the side, each hit against the game's own (_abm_hit_depth 1: his scaling skipped).
func t_armour() -> void:
	for id: String in ["f4", "f22a", "j36", "su57_022", "bmpt"]:
		await fly("xb_empty", id)
		await secs(0.5)
		var g: Dictionary = p._gen_rates
		var fwd: Vector3 = p.flat_forward()
		var side := fwd.cross(Vector3.UP)
		for c: Array in [["front", fwd, float(g.hull) / (float(g.front) * 0.6)], ["side", side, float(g.hull) / float(g.side)]]:
			var got: Array = []
			for depth: int in [1, 0]:
				p.parts["torso"] = p.part_hp["torso"]
				p._abm_hit_depth = depth
				var a: float = p.parts["torso"]
				p.take_damage("torso", 10.0, "PROBE", c[1])
				got.append(a - float(p.parts["torso"]))
				p._abm_hit_depth = 0
			check(got[0] > 0.0 and near(got[1] / got[0], float(c[2]) / p._gen_armor), "%s, a hit from the %s: x%.3f of the game's, his %.3f" % [id, c[0], got[1] / maxf(got[0], 0.001), float(c[2]) / p._gen_armor])
		p.parts["l_leg"] = p.part_hp["l_leg"]
		p._abm_hit_depth = 1
		var l0: float = p.parts["l_leg"]
		p.take_damage("l_leg", 10.0, "FALL")
		var raw: float = l0 - float(p.parts["l_leg"])
		p._abm_hit_depth = 0
		p.parts["l_leg"] = p.part_hp["l_leg"]
		p.take_damage("l_leg", 10.0, "FALL")
		var perks: Array = h.account.fleet.balance.roster[id].perks
		var want := 0.75 if "carbon_blade" in perks else (0.9 if "contact" in perks else 1.0)
		check(near((l0 - float(p.parts["l_leg"])) / raw, want / p._gen_armor), "%s, a fall: x%.3f, his %.3f" % [id, (l0 - float(p.parts["l_leg"])) / raw, want / p._gen_armor])


## Low flight, dry and boosted, straight and level: his curve's target reached.
func t_speeds() -> void:
	for id: String in ["f4", "f15us", "f22a", "j36", "f47", "a10c"]:
		await fly("xb_empty", id)
		await secs(0.5)
		p.invuln = true
		for b: bool in [false, true]:
			noe(b)
			var best := 0.0
			for i in 60 * 14:
				await get_tree().physics_frame
				lift(40.0)
				p.vel.y = 0.0
				p.heat = 0.0
				p.propellant = 100.0
				best = maxf(best, flat())
			var want: float = p._abm_noe.y if b else p._abm_noe.x
			print("XBABIL %s NOE %s: %.0f km/h now, %.0f at most, his figure %.0f" % [id, "boost" if b else "dry", flat() * 3.6, best * 3.6, want * 3.6])
			check(near(flat(), want, 0.06), "%s low flight %s: %.0f km/h, his %.0f" % [id, "boosted" if b else "dry", flat() * 3.6, want * 3.6])


## High-altitude flight, boosted and dry.
func t_supercruise() -> void:
	for id: String in ["f4", "f22a", "j36", "f47", "a10c"]:
		await fly("xb_empty", id)
		await secs(0.5)
		p.invuln = true
		p.haf_allowed = true
		noe(false)
		var why := []
		p.haf_event.connect(func(e): why.append(e))
		for i in 150:
			lift(minf(40.0 + i * 3.0, 360.0))
			p.vel.y = 0.0
			if i == 140:
				p.auto["haf_press"] = true
			await get_tree().physics_frame
		await secs(0.5)
		check(p.haf, "%s goes into high flight (%s)" % [id, why])
		var from: Vector3 = p.pos
		for b: bool in [false, true]:
			p.pos.x = from.x  # (each run from the middle: 25 s at 2400 km/h is 17 km, and the map ends)
			p.pos.z = from.z
			p.auto["boost"] = b
			for i in 60 * 25:
				await get_tree().physics_frame
				p.heat = 0.0
				p.propellant = 100.0
			var want: float = p._abm_haf.y if b else p._abm_haf.x
			check(p.haf and near(p.vel.length(), want, 0.06), "%s high flight %s: %.0f km/h, his %.0f" % [id, "boosted" if b else "dry", p.vel.length() * 3.6, want * 3.6])
			print("XBABIL (%s %s: %.0f m from the start, %.0f m up, fuel %.0f, hot %s, boosting %s)" % [id, b, Vector2(p.pos.x - from.x, p.pos.z - from.z).length(), p.pos.y, p.propellant, p.overheated, p.boosting])


## The boom at 340 m/s, its 3 s between two; the J-36's centre nozzle from 600 km/h, boosted, in low flight.
func t_boom() -> void:
	await fly("xb_empty", "j36")
	await secs(0.5)
	p.invuln = true
	check(h.get_node_or_null("XinbaSonic") != null and h.get_node("XinbaSonic")._enabled, "the sonic boom runs")
	var sonic = h.get_node("XinbaSonic")
	noe(true)
	var at := -1.0
	var jet_at := -1.0
	for i in 60 * 14:
		await get_tree().physics_frame
		lift(40.0)
		p.heat = 0.0
		p.propellant = 100.0
		if at < 0.0 and not sonic._active.is_empty():
			at = p.vel.length()
		var j = m.player_model.torso.get_node_or_null("XinbaCenterJet")
		if jet_at < 0.0 and j != null and j.visible:
			jet_at = p.vel.length()
	check(at >= 340.0 and at < 350.0, "the boom at %.0f m/s (340)" % at)
	check(jet_at >= 600.0 / 3.6 and jet_at < 190.0, "the centre nozzle lit at %.0f km/h (600)" % (jet_at * 3.6))
	p.auto["boost"] = false
	await secs(1.0)
	check(not m.player_model.torso.get_node("XinbaCenterJet").visible, "and out without boost")


## A J-36 may touch down at up to 400 km/h; others by their generation's "landing" share of 24 m/s.
func t_j36_land() -> void:
	for c: Array in [["j36", 108.0, false], ["j36", 114.0, true], ["f22a", 25.5, false], ["f22a", 27.0, true], ["f4", 21.0, false], ["f4", 23.5, true]]:
		await fly("xb_empty", c[0])
		await secs(0.5)
		p.auto = {}
		lift(30.0)
		p.vel = Vector3.ZERO
		await get_tree().physics_frame
		p.cut_units()
		await secs(0.2)
		var before: float = float(p.parts["l_leg"]) + float(p.parts["r_leg"])
		var hit := [0.0]
		p.landed.connect(func(v): hit[0] = v)
		p.pos.y = Terrain.height(p.pos.x, p.pos.z) + 3.0
		p.vel = Vector3(0, -float(c[1]), 0)
		p._ledge = false  # (lifted off the ground reads as walked off a ledge: the units would catch it at 15 m/s)
		p._leg_air = false  # (a fall off the legs is judged by its height, x0.66: here the speed itself)
		await until(3.0, func(): return p.grounded or not p.alive)
		await secs(0.3)
		var hurt: bool = not p.alive or float(p.parts["l_leg"]) + float(p.parts["r_leg"]) < before - 0.01
		check(hurt == c[2], "%s down at %.0f km/h (the game was told %.1f m/s): %s" % [c[0], c[1] * 3.6, hit[0], "hurt" if hurt else "unhurt"])


## The half turn and the double-tap roll, in his share of the game's time.
func t_rolls() -> void:
	for id: String in ["f4", "f15us", "f22a", "f47"]:
		await fly("xb_empty", id)
		await secs(0.5)
		p.invuln = true
		noe(false)
		lift(80.0)
		await secs(3.0)
		var want: float = 1.3 if id == "f47" else {1: 1.0, 2: 1.1, 3: 1.2}[int(h.account.fleet.balance.roster[id].generation)]
		p.start_pivot(1.0)
		var n := 0
		while p.pivot_t >= 0.0 and n < 300:
			await get_tree().physics_frame
			lift(80.0)
			n += 1
		check(absf(n / 60.0 - PilotMech.PIVOT_T / want) <= 0.04, "%s half turn %.2f s, his %.2f" % [id, n / 60.0, PilotMech.PIVOT_T / want])


## His damage perks, on a BETA's hit points: guns, blades, and the J-36's 1 % every 10 km/h over 700.
func t_bonus() -> void:
	for id: String in ["f4", "f16w", "xfj01", "type00a", "j36"]:
		await fly("xb_beta", id)
		await secs(1.0)
		var perks: Array = h.account.fleet.balance.roster[id].perks
		var gun := 1.1 if "eo_pod" in perks else 1.0
		if id == "j36":
			noe(true)
			for i in 60 * 5:
				await get_tree().physics_frame
				lift(60.0)
				p.heat = 0.0
			h.attack_bonus.next = 0.0
			await get_tree().physics_frame
			var kmh: float = p.speed_kmh()
			gun *= 1.0 + 0.01 * floorf(maxf(0.0, kmh - 700.0) / 10.0)
			check(kmh > 1000.0 and near(h.attack_bonus.scale(p.slot, false), gun, 0.02), "j36 at %.0f km/h: x%.2f" % [kmh, gun])
		var blade := gun * (1.0 + (0.15 if "local" in perks else 0.0) + (0.10 if "contact" in perks or "carbon_blade" in perks else 0.0))
		var c: Dictionary = {}
		for k in m.swarm.creatures:
			if k is Dictionary and Swarm.balive(k) and Swarm.bkind(k) == "tank":
				c = k
				break
		var lost := {}
		for how: String in ["stock", "gun", "blade"]:
			Swarm.set_bhp(c, 1000.0)
			var bonus = m.swarm.xb_bonus
			if how == "stock":
				m.swarm.xb_bonus = null
			m.swarm.hit_sword = how == "blade"
			m.swarm.hit(c, 40.0, Vector3.FORWARD, p.slot)
			m.swarm.hit_sword = false
			m.swarm.xb_bonus = bonus
			lost[how] = 1000.0 - Swarm.bhp(c)
		check(lost.stock > 0.0 and near(lost.gun / lost.stock, gun, 0.02), "%s guns x%.3f, his %.3f" % [id, lost.gun / lost.stock, gun])
		check(near(lost.blade / lost.stock, blade, 0.02), "%s blades x%.3f, his %.3f" % [id, lost.blade / lost.stock, blade])


# --- the cocoon and the shield ---

func charge() -> void:
	await secs(0.6)  # (the sortie's opening score read)
	var c = h.get_node("Cocoon")
	check(c.fitted and not c.active and c.goal == 100, "cocoon fitted, asleep, 100 kills to go")
	Game.stats[Net.my_slot] = {"kills": 60}
	await secs(0.1)
	check(c.progress == 60 and not c.active and not p.has_meta(&"xb_cocoon_active"), "60 kills: not yet")
	check(not m.shield.xb_bound, "the shield is the game's own till then")
	Game.stats[Net.my_slot] = {"kills": 100}
	await secs(0.1)
	check(c.active and p.has_meta(&"xb_cocoon_active"), "100 kills: awake")
	check(m.shield.xb_bound and m.shield._xb_protected(), "and the shield bound to it")


## Standing still (no dodge), the Laser-class' strike lands: taken by the cocoon, once; the next one kills.
func t_cocoon_beam() -> void:
	await fly("xb_laser", "su47e")
	p.input_enabled = false  # (no dodge: his sense only acts for a pilot in control)
	await charge()
	var c = h.get_node("Cocoon")
	var whole: Dictionary = p.parts.duplicate()
	var hit: bool = await until(20.0, func(): return c.goal == 200 or not p.alive)
	check(hit and p.alive and p.parts == whole, "the strike cost the cocoon and nothing else (alive %s, damage %s)" % [p.alive, p.parts != whole])
	check(not c.active and c.progress == 0, "spent: asleep again, 200 kills for the next")
	check(m.last_resort._death_t < 0.0, "no death begun")
	await until(40.0, func(): return not p.alive or m.last_resort._death_t >= 0.0)
	check(not p.alive or m.last_resort._death_t >= 0.0, "the next strike, with none left, kills")


## In control: it dashes clear by itself just before the shot.
func t_cocoon_dash() -> void:
	await fly("xb_laser", "su37ub")
	p.input_enabled = true
	await charge()
	var c = h.get_node("Cocoon")
	var from: Vector3 = p.pos
	var n0: int = p.hd_count
	var went: bool = await until(20.0, func(): return c.goal == 200 or not p.alive)
	check(went and c.dashed == 1 and p.hd_count > n0 and c.last_threat == "laser", "it dashed for the laser: %d dash, threat '%s'" % [c.dashed, c.last_threat])
	await secs(1.5)
	check(p.alive and m.last_resort._death_t < 0.0, "and lived, %.0f m off" % p.pos.distance_to(from))


func t_cocoon_heavy() -> void:
	await fly("xb_heavy", "su47e")
	p.input_enabled = false
	await charge()
	var c = h.get_node("Cocoon")
	var hit: bool = await until(30.0, func(): return c.goal == 200 or not p.alive or m.last_resort._death_t >= 0.0)
	await secs(0.5)
	check(hit and c.goal == 200 and p.alive and m.last_resort._death_t < 0.0, "a Heavy Laser-class' beam taken by the cocoon")


func t_cocoon_fort() -> void:
	await fly("xb_fort", "su47e")
	p.input_enabled = false
	await charge()
	var c = h.get_node("Cocoon")
	var whole: Dictionary = p.parts.duplicate()
	var hit: bool = await until(40.0, func(): return c.goal == 200 or not p.alive)
	check(hit and p.alive and p.parts == whole, "a Fort-class' blow taken by the cocoon (alive %s)" % p.alive)
	await until(40.0, func(): return not p.alive or p.parts != whole)
	check(not p.alive or p.parts != whole, "the next one lands")


## Tuning's own: a carried Type-92 takes a laser even lowered, with its arm; 5 s' grace; then the next kills.
func t_shield() -> void:
	await fly("xb_laser_shield", "f15us")
	check(m.shield.fitted(), "a Type-92 fitted")
	check(await until(0.1, func(): return m.shield.xb_bound and m.lasers.xb_bound), "his shield and lasers bound on the first steps with it")
	var arm: String = p._xb_side(m)
	check(arm != "" and float(p.parts[arm]) > 0.0, "on the %s" % arm)
	var hit: bool = await until(20.0, func(): return p._xb_spent or not p.alive or m.last_resort._death_t >= 0.0)
	check(hit and p._xb_spent and p.alive and m.last_resort._death_t < 0.0, "the strike taken by the shield, not raised")
	check(m.shield.melted and float(p.parts[arm]) == 0.0, "melted, and the arm gone")
	check(p._xb_guard_left > 4.8, "5 s' grace: %.2f" % p._xb_guard_left)
	await secs(4.5)
	check(p.alive and not m.lasers._charging, "nothing charges at it meanwhile")
	await until(40.0, func(): return not p.alive or m.last_resort._death_t >= 0.0)
	check(not p.alive or m.last_resort._death_t >= 0.0, "the next strike kills")
	await fly("xb_empty", "f15us")
	await secs(1.0)
	check(not m.shield.fitted() and not m.shield.xb_bound and not m.lasers.xb_bound, "with no shield fitted: never bound, as in his mod")


# --- the machines' own ---

func t_foil() -> void:
	await fly("xb_empty", "su57_022")
	await secs(1.0)
	var f = h.get_node("Foil")
	check(f.fitted and f.remaining == 5 and Game.chaff.loads == 5, "five loads of chaff: %d" % Game.chaff.loads)
	for i in 5:
		check(Game.chaff.deploy(p), "load %d away" % (i + 1))
		await secs(0.1)
		check(f.remaining == 4 - i and not Game.chaff.deploy(p), "none for a second after: %d left" % f.remaining)
		await secs(1.1)
	check(not Game.chaff.deploy(p) and Game.chaff.loads == 0, "and no sixth")
	await fly("xb_empty", "f22a")
	await secs(1.0)
	check(not f.fitted and Game.chaff.loads <= 1, "another machine: the game's own load (%d)" % Game.chaff.loads)


func t_blades() -> void:
	await fly("xb_blades", "j20")
	await secs(1.0)
	var l = h.get_node("J20Link")
	check(m.sword.drawn and m.sword.dual() and l._usable(m), "a sword in each hand")
	var seen := {}
	var reach := {}
	var count := {}
	var look := func():
		seen[l._motion] = maxi(int(seen.get(l._motion, 0)), l.segments.size())
		if not l.segments.is_empty():
			reach[l._motion] = l._reach
	# on the legs: LMB clicked, the game's chain of five (its fifth both swords at once: his "skill"; RMB would be the guard)
	for i in 60 * 10:
		if i % 20 < 4:
			Input.action_press("fire_l")
		else:
			Input.action_release("fire_l")
		await get_tree().physics_frame
		look.call()
	_free_input()
	count["ground"] = int(Game.stats.get(Net.my_slot, {}).get("kills", 0))
	check(l._four, "four blades with two more on the pylons")
	check(int(seen.get("skill", 0)) == 4, "the chain's fifth cut on the legs swings all four (%s)" % [seen])
	# low flight down the line of Tank-class
	noe(false)
	for i in 60 * 7:
		await get_tree().physics_frame
		look.call()
		p.propellant = 100.0
		p.heat = 0.0
		if i == 60 * 6:
			p._hd_start(0, 100.0)
			if p.hd_phase == 1:
				p._hd_light()
	count["air"] = int(Game.stats.get(Net.my_slot, {}).get("kills", 0))
	check(int(seen.get("noe", 0)) == 4 and is_equal_approx(reach.get("noe", 0.0), 1.2), "low flight holds all four out, x1.2 reach (%s, %s)" % [seen, reach])
	check(int(seen.get("dash", 0)) == 4, "a hard dash cuts with all four")
	check(int(count.air) > int(count.ground), "they kill in passing: %s" % count)
	p.auto = {"w": 1.0, "noe": true}
	await secs(1.5)
	Input.action_press("fire_l")
	Input.action_press("fire_r")
	p.start_pivot(1.0)
	for i in 90:
		await get_tree().physics_frame
		look.call()
	_free_input()
	check(int(seen.get("spin", 0)) == 4 and is_equal_approx(reach.get("spin", 0.0), 1.4), "the half turn's cut: four, x1.4 reach (%s, %s)" % [seen, reach])
	check(h.get_node_or_null("J20Net") != null, "its co-op half runs")


func t_actv() -> void:
	await fly("xb_empty_guns", "f15actv")
	await secs(0.5)
	p.invuln = true
	var mo = m.player_model
	check(mo.has_meta(&"xb_actv") and mo.livery.pintle == "bare" and m.weapons.pintle_load == "bare" and not m.weapons.use_pintles, "the back is the engine's: no pylons (%s)" % mo.livery.pintle)
	noe(false)
	lift(60.0)
	await secs(3.0)
	var j = mo.torso.get_node_or_null("XinbaActvJets")
	check(j != null and j.visible and j.get_child_count() == 2, "its two back nozzles burn in low flight")
	p.auto = {"noe": false}
	await secs(2.0)
	check(j != null and not j.visible, "and are out off it")


func t_bmpt() -> void:
	await fly("xb_beta", "bmpt")
	await secs(1.0)
	var mo = m.player_model
	var v: Dictionary = mo.get_meta(&"_xb_bmpt_view", {})
	var hull: Array = [] if v.is_empty() else v.body.get_children().map(func(c): return String(c.name))
	check(hull.size() >= 6, "its own hull, six meshes: %s" % [hull])
	var shown := 0
	for c in mo.get_children():
		if c is Node3D and c.visible and c != v.body:
			shown += 1
	check(shown == 0, "nothing of the base machine shows (%d)" % shown)
	check(mo.livery.rifle == "type87v3" and mo.livery.pintle == "bare" and not mo.shield_fitted, "fixed guns, no pylons, no shield")
	var a := int(m.weapons.guns.arms[0].left)
	Input.action_press("fire_l")
	Input.action_press("fire_r")
	await secs(1.5)
	_free_input()
	check(int(m.weapons.guns.arms[0].left) < a and int(m.weapons.guns.arms[1].left) < a, "both guns fire: %d, %d of %d left" % [m.weapons.guns.arms[0].left, m.weapons.guns.arms[1].left, a])
	var muz: Vector3 = m.weapons._rifle_muzzle(0)[0] if m.weapons._rifle_muzzle(0) is Array else m.weapons._rifle_muzzle(0)
	var local: Vector3 = mo.to_local(Game.world_root.to_global(muz))
	check(local.distance_to(load(X + "research/BMPTBody.gd").muzzle(0)) < 0.01, "its muzzle at %s of the hull" % local)


func t_project100() -> void:
	await fly("xb_beta", "su30t4")
	await secs(1.0)
	var mo = m.player_model
	check(mo.has_meta(&"xb_t4_kit") and mo.livery.pintle == "bare", "its fixed fit")
	var g: Dictionary = m.weapons.guns.arms[0]
	check(g.get("xb_t4", false) and int(g.mag) == 60, "a 120 mm auto cannon in each arm, 60 loaded (%s, %s)" % [g.name, g.mag])
	Input.action_press("fire_l")
	Input.action_press("fire_r")
	await secs(3.0)
	_free_input()
	check(int(m.weapons.guns.arms[0].left) in [56, 57, 58] and int(m.weapons.guns.arms[1].left) in [56, 57, 58], "60 a minute: %d, %d left after 3 s" % [m.weapons.guns.arms[0].left, m.weapons.guns.arms[1].left])


var _p3_done := 0


## Twice: his Type 82 on the pylons, then our Type 87-P, whose yoke has no "muzzle" of its own (GunFit._extra_shot asks AuxPylons for it:
## before 2026-12-27 the inner 120 mm never fired there). All four 120 mm fire either way.
func t_phase3() -> void:
	_p3_done = 0
	for gun: String in ["type82", "type87v3"]:
		await _phase3(gun)
	check(_p3_done == 2, "both fits checked to the end (%d)" % _p3_done)


func _phase3(gun: String) -> void:
	var fit := {"rifle": gun, "rifle_l": gun, "rifle_r": gun, "pintle": "t87", "pylon_guns": [gun, gun] if gun != "type87v3" else ["", ""], "aux_pylons": ["same", "same"]}
	if Pilots.has_pilot():
		Pilots.set_livery(fit)
	else:
		Pilots.account[Pilots.LAST_TSF] = fit
	await fly("xb_beta_own", "t94p3")
	if not m.weapons.use_pintles:
		m.weapons.toggle()
	await secs(1.0)
	print("XBABIL (pylons %s, inner %s)" % [Livery.pylon_guns(m.player_model.livery), m.weapons.aux.arms.map(func(a): return a.mod)])
	var mo = m.player_model
	check(h.original_paint.phase3.parts.size() == 19, "its body: %d of 19 parts read" % h.original_paint.phase3.parts.size())
	var own := 0
	for mi in mo._part_mis:
		if is_instance_valid(mi) and mi.mesh != null and String(mi.mesh.resource_name).begins_with("Phase3_"):
			own += 1
	check(own >= 19, "%d of them on the machine" % own)
	check(h.quad.high_rack.arms.meshes.size() == 2, "its shoulder linkage read")
	check(mo.has_meta(&"_xb_high_rack"), "the overhead racks fitted")
	var aux = m.weapons.aux
	check(aux != null and aux.get_script().resource_path == X + "research/P3Aux.gd" and aux.xb_bound, "its two inner arms bound")
	var w = m.weapons
	if w.pintle_auto:
		w.toggle_pintle_auto()  # (in AUTO the inner 120 mm wait for the TSF OS' orders: here the triggers)
	w.set("use_pintles", true)
	if not w.use_pintles:
		w.toggle()
	await secs(3.0)
	var was: Array = aux.guns.map(func(g): return [g.get("left", 0), (g.get("alt", {}) as Dictionary).get("left", 0)])
	Input.action_press("fire_l")
	Input.action_press("fire_r")
	await secs(1.0)
	_free_input()
	var now: Array = aux.guns.map(func(g): return [g.get("left", 0), (g.get("alt", {}) as Dictionary).get("left", 0)])
	check(now[0][0] < was[0][0] and now[1][0] < was[1][0], "the inner 36 mm fire: %s -> %s" % [was, now])
	print("XBABIL (second barrel: '%s', alt %s, inner %s %s, use %s, auto %s, safe %s)" % [w.toggle_alt(), w.alt_mode, w.xb_inner(0), w.xb_inner(1), w.use_pintles, w.pintle_auto, w.safe])
	await secs(0.5)
	was = now
	for i in 4:
		Input.action_press("fire_l")
		Input.action_press("fire_r")
		await secs(0.5)
		_free_input()
		await secs(0.5)
	now = aux.guns.map(func(g): return [g.get("left", 0), (g.get("alt", {}) as Dictionary).get("left", 0)])
	check(now[0][1] < was[0][1] and now[1][1] < was[1][1] and now[0][0] == was[0][0], "the inner 120 mm fire, and no 36 mm with them: %s -> %s" % [was, now])
	_p3_done += 1


func t_formation() -> void:
	await fly("xb_wing", "f47")
	var t = h.get_node("TacOrders")
	var was := {}
	for w in Game.wing:
		was[w.slot] = [w.pilot_class, w.sk.duplicate(true)]
	await secs(1.0)
	check(t.formation_tier == 0, "the link is up (tier %d)" % t.formation_tier)
	check(Game.wing.size() == 3 and t._boosted.size() == 3, "%d wingmen, %d raised" % [Game.wing.size(), t._boosted.size()])
	var better := 0
	for w in Game.wing:
		if float(w.sk.react) <= float(was[w.slot][1].react) and w.pilot_class == was[w.slot][0]:
			better += 1
	check(better == Game.wing.size(), "each a class better in skill, their own class kept: %s" % [Game.wing.map(func(w): return [w.pilot_class, w.sk.react])])
	var base := {}
	for e in t._boosted.values():
		base[e.base.slot] = e.base.skill
	p.invuln = false
	p.kill("PROBE")
	await secs(2.0)
	if t.formation_tier == 0:
		print("XBABIL (still up with the pilot in the pod or the wreck: phase %s, alive %s)" % [p.phase, p.alive])
	h.account.fit_formation(false)
	await secs(0.5)
	var back := 0
	for w in Game.wing:
		if base.has(w.slot) and w.sk == base[w.slot]:
			back += 1
	check(t.formation_tier == -1 and t._boosted.is_empty() and back == 3, "link gone: %d of 3 as they were" % back)
	h.account.fit_formation(true)


## His USSR carriers on each machine of theirs, a gun on each pylon.
func t_soviet() -> void:
	for id: String in h.soviet.FLEET:
		await fly("xb_empty_guns", id)
		await secs(0.5)
		var n := 0
		var worst := 0.0
		for side in m.player_model.style_state.get("v3_pint", []):
			var s: Dictionary = side.base.get_meta(&"xb_soviet_rig", {})
			if not s.is_empty() and is_instance_valid(s.rig) and s.rig.get_bone_count() == h.soviet.nodes.size() and not s.hidden.any(func(x): return x.visible):
				n += 1
				worst = maxf(worst, s.error)
		check(n == 2 and worst < 0.05, "%s: %d carriers, off the gun by %.3f m at most" % [id, n, worst])


func t_a10c() -> void:
	await fly("xb_empty", "a10c")
	await secs(0.5)
	p.invuln = true
	noe(true)
	lift(60.0)
	await secs(3.0)
	check(p.noe and not p.tsa_low and p.boosting and p.mv_noe_boost > 0.0, "the A-10C flies low with boost, as a TSF")
	check(TsfCustom.entry("a10c").base == "a10k", "on our A-10's frame")
	await fly("xb_empty", "a10k")
	await secs(0.5)
	p.invuln = true
	noe(true)
	lift(60.0)
	await secs(3.0)
	check(p.tsa_low and not p.boosting, "the A-10 stays a TSA")
	check(near(p.mv_tsa_speed, PilotMech.TSA_SPEED * p._xb_speed_ratio * float(TsfStats.move_of("a10k").hover_speed)), "at his x%.2f: %.1f m/s" % [p._xb_speed_ratio, p.mv_tsa_speed])
