extends Node
## XINBA'S MOD, BUILT IN: his GUNS proven in a sortie. One case after another in one run, each its own load of a flat range with held
## BETA: the guns in the hands and on the pylons fire, run dry, reload, then the 120 mm (G); what came out is set against his
## weapons.json worked through his rules (nation 4 %, upgrades, the EO pod's cone, F-47's NGAD). Run by tools/xinba_weapons.sh:
##   --xb-cases=<tsf>/<left>+<right>[/<pylon l>+<pylon r>][/key=value ...][;...]      (key: ammo=AP|HE|CAN, mk=<code>, up=<gun>:damage:cadence, auto=1)
## XBW lines; XBW PASS / FAIL last.

const SCENE := "xb_range"
const TWO := ["t87s", "amws21s", "mk57", "jf120", "oth1200", "rail99"]
var fails: Array = []
var cases: Array = []
var cs := {}
var ci := -1
var t := 0.0
var bound_w = null
var rec := {}
var base := {}
var phase := 0
var loading := false
var target = null
var wait_to := 0.0
var saw := {}
var json := {}


func _arg(n: String, dflt: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.substr(n.length() + 3)
	return dflt


func check(ok: bool, what: String) -> void:
	print("XBW %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func near(a: float, b: float, k := 0.01) -> bool:
	return absf(a - b) <= maxf(absf(b) * k, 0.00001)


func _ready() -> void:
	if get_tree().current_scene == self or get_parent() != get_tree().root or name != "XbProbe":
		var p = (get_script() as GDScript).new()
		p.name = "XbProbe"
		get_tree().root.add_child.call_deferred(p)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 500
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	for tid: String in Research.tree_ids():
		for nd: String in Research.trees[tid]["nodes"]:
			Pilots.grant_unlock("tech:" + nd, "test")
	Pilots.grant_unlock("tech:xb_tsf_bmpt", "test")  # (in the tree only once all the others are owned)
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	host().account.sync_native()
	host().account._gates(true)
	json = JSON.parse_string(FileAccess.get_file_as_string("res://xinba/NDIV_Research/weapons.json"))
	for c in _arg("xb-cases", "").split(";", false):
		var f: PackedStringArray = c.split("/")
		var d := {"tsf": f[0], "hands": Array(f[1].split("+")), "pyl": [], "text": c, "opt": {}}
		for i in range(2, f.size()):
			if f[i].contains("="):
				d.opt[f[i].get_slice("=", 0)] = f[i].substr(f[i].find("=") + 1)
			elif f[i] != "":
				d.pyl = Array(f[i].split("+"))
		cases.append(d)
	_next()


func host() -> Node:
	return get_node_or_null("/root/Xinba/XinbaResearch")


func _scene() -> void:
	DebugScenes.preset(SCENE)
	DebugScenes._kept[SCENE] = {"id": SCENE, "category": "GUN RANGE", "name": "XB RANGE", "about": "", "zone": "dustbowl_flat", "start": {"x": 0, "z": 0, "yaw": 0},
		"weather": "clear", "player": {"state": "ground", "invuln": true}, "wing": [], "allies": [], "view": "cockpit", "beta": [
		{"kind": "tank", "count": 30, "at": [-60, 170], "layout": "line", "step": [4, 0], "hold": true, "face": "me"},
		{"kind": "tank", "count": 30, "at": [-60, 200], "layout": "line", "step": [4, 0], "hold": true, "face": "me"},
		{"kind": "tank", "count": 30, "at": [-60, 230], "layout": "line", "step": [4, 0], "hold": true, "face": "me"},
		{"kind": "grappler", "count": 10, "at": [-60, 300], "layout": "line", "step": [12, 0], "hold": true, "face": "me"},
		{"kind": "destroyer", "count": 2, "at": [150, 260], "layout": "line", "step": [40, 0], "hold": true, "face": "me"}]}
	DebugScenes.select(SCENE)


func _next() -> void:
	ci += 1
	for a in ["fire_l", "fire_r"]:
		Input.action_release(a)
	if ci >= cases.size():
		print("XBW %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
		get_tree().quit(0 if fails.is_empty() else 1)
		return
	cs = cases[ci]
	print("XBW ==== ", cs.text)
	var ac = host().account
	host().ammunition.mode = cs.opt.get("ammo", "AP")
	ac.data.gun_parts.clear()
	if cs.opt.has("up"):
		var u: PackedStringArray = cs.opt.up.split(":")
		ac.data.gun_parts[u[0]] = Array(u.slice(1))
	if cs.opt.has("mk"):
		ac.data["mk57_loadout"] = int(cs.opt.mk)
	MechModel.style_default = cs.tsf
	var liv := {"rifle": cs.hands[-1], "rifle_r": cs.hands[-1], "rifle_l": cs.hands[0], "pintle": "t87" if not cs.pyl.is_empty() else "empty", "pylon_guns": cs.pyl}
	liv = _livery(liv)
	if Pilots.has_pilot():
		Pilots.set_livery(liv)
	else:
		Pilots.account[Pilots.LAST_TSF] = liv
	t = 0.0
	phase = 0
	rec = {}
	saw = {}
	target = null
	bound_w = null
	_scene()
	loading = true
	get_tree().change_scene_to_file("res://main.tscn")


func _livery(liv: Dictionary) -> Dictionary:
	return liv


func _fired(_cal: float) -> void:
	var w = bound_w
	var k := "%s%d%s" % [w.last_slot, w.last_gun, "b" if phase >= 5 else ""]
	if not rec.has(k):
		var tr: Dictionary = {} if w._tracers.is_empty() else w._tracers.back()
		var g: Dictionary = w.guns[w.last_slot][w.last_gun]
		rec[k] = {"f": [], "tr": tr.duplicate(), "g": g.duplicate(), "sp": ((tr.get("vel", Vector3.ZERO) as Vector3) - get_tree().current_scene.player.vel).length()}
	rec[k].f.append(Engine.get_physics_frames())


## The sortie's tally, with the hit points left in every BETA of the range ("hp").
func _stats() -> Dictionary:
	var d: Dictionary = (Game.stats.get(Net.my_slot, {}) as Dictionary).duplicate()
	var sw = get_tree().current_scene.swarm
	d.hp = 0.0
	d.live = 0
	for b in sw.blobs:
		for c in b.creatures:
			if c is Dictionary and not c.is_empty() and sw.balive(c):
				d.hp += maxf(sw.bhp(c), 0.0)
				d.live += 1
	return d


func _aim(m: Node) -> void:
	var sw = m.swarm
	var p = m.player
	if target == null or not sw.balive(target):
		target = null
		var best := INF
		for c in sw.near(p.pos, 900.0):
			if sw.balive(c) and (sw.bkind(c) == cs.opt.get("at", "tank") or cs.opt.get("at", "") in ["fort", "heavy"] and sw.bkind(c) == "tank"):
				var q: float = sw.bpos(c).distance_to(p.pos)
				var off := absf(sw.bpos(c).x - p.pos.x)
				if q > 100.0 and q + off * 0.2 < best:
					best = q + off * 0.2
					target = c
	if target == null:
		return
	var to: Vector3 = sw.bpos(target) + Vector3.UP * (1.2 if sw.bkind(target) == "tank" else 4.0) - m.weapons.aim_from()
	p.yaw = atan2(-to.x, -to.z)
	p.yaw_target = p.yaw
	p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _hold(on: bool) -> void:
	for a in ["fire_l", "fire_r"]:
		if on:
			Input.action_press(a)
		else:
			Input.action_release(a)


func _all_guns(w) -> Dictionary:
	var out := {}
	for i in 2:
		if not w.hand_gun_out(i):
			out["arms%d" % i] = w.guns.arms[i]
		if not cs.pyl.is_empty() and int(w.guns.pintles[i].get("ammo", 0)) > 0:
			out["pintles%d" % i] = w.guns.pintles[i]
	return out


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if not loading or m == null or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")) or not is_instance_valid(m.get("weapons")):
		return
	var w = m.weapons
	if bound_w == null:
		if t == 0.0 and w.get_instance_id() == base.get("wid", 0):
			return  # (the last case's scene still)
		base = {"wid": w.get_instance_id()}
		bound_w = w
	t += dt
	if t > 1.0:
		_aim(m)
	_watch(m)
	match phase:
		0:
			if t > 2.0:
				w.fired.connect(_fired)
				w.fire_mode = "AUTO" if "AUTO" in w.gun_modes() else String(w.gun_modes()[0])  # (the last case's SEMI-only gun leaves its position: the game's rule)
				print("XBW fit: %s hands %s/%s pylons %s nation %s perks %s" % [m.player_model.style_id(), m.player_model.livery.get("rifle_l", "(same)"), m.player_model.livery.get("rifle"), m.player_model.livery.get("pylon_guns", []),
					host().account.fleet.balance.roster.get(host().account.key_for(cs.tsf), {}).get("nation", "?"), host().account.fleet.balance.roster.get(host().account.key_for(cs.tsf), {}).get("perks", [])])
				if not cs.pyl.is_empty() and not w.use_pintles:
					w.toggle()
				if cs.opt.has("auto"):
					w.toggle_pintle_auto()
				phase = 1
		1:
			if t > 4.5:
				base.st = _stats()
				base.left = {}
				var gs := _all_guns(w)
				for k in gs:
					base.left[k] = int(gs[k].left)
				rec.clear()  # (AUTO pylons have been at it since they came up)
				_hold(true)
				phase = 2
				wait_to = t + float(cs.opt.get("secs", "3"))
		2:
			if t > wait_to:
				_hold(false)
				var gs := _all_guns(w)
				base.used = {}
				base.n = {}
				for k in gs:
					base.n[k] = rec[k].f.size() if rec.has(k) else 0
					base.used[k] = base.left.get(k, 0) - int(gs[k].left)
				phase = 3
				wait_to = t + 1.5
		3:
			if t > wait_to:
				var s := _stats()
				print("XBW dealt: ", _diff(base.st, s))
				var gs := _all_guns(w)
				for k in gs:
					if float(gs[k].get("reload", 0.0)) <= 0.0:
						gs[k].left = 0  # (emptied by hand: the reload's what's measured)
					saw[k] = {"spare": int(gs[k].get("spare", -1)), "a": -1, "b": -1}
				w.manual_reload()
				phase = 4
				wait_to = t + float(cs.opt.get("rl", "9"))
		4:
			if Input.is_action_pressed("fire_l"):
				_hold(false)
			w.manual_reload()  # (R again: a gun a press)
			var gs := _all_guns(w)
			var open := false
			for k in gs:
				var r := float(gs[k].get("reload", 0.0))
				if r > 0.0 and saw[k].a < 0:
					saw[k].a = Engine.get_physics_frames()
				if r <= 0.0 and saw[k].a >= 0 and saw[k].b < 0:
					saw[k].b = Engine.get_physics_frames()
					saw[k].left = int(gs[k].left)
					saw[k].spare2 = int(gs[k].spare)
				open = open or saw[k].b < 0
			if not open or t > wait_to:
				_report(w)
				if w.alt_ok() and w.toggle_alt() != "":
					base.st = _stats()
					phase = 5
					wait_to = t + 5.0
				else:
					phase = 7
		5:
			_hold(t < wait_to and t > wait_to - 4.3)
			if t > wait_to + 1.5:
				print("XBW dealt 120 mm %s: " % host().ammunition.mode, _diff(base.st, _stats()))
				_report_alt(w)
				phase = 7
		7:
			loading = false
			_next()


## The special guns' own counters, printed as they change.
func _watch(_m: Node) -> void:
	var sw = host().get_node("SpecialWeapons")
	var now := {"events": sw.events, "detonations": sw.detonations, "rail": "" if sw.rail.is_empty() else ("charge" if sw.rail.age < 0.0 else "beam"), "samples": 0 if sw.rail.is_empty() else sw.rail.sample}
	var was: Dictionary = base.get("sp", {})
	if now.hash() != was.hash():
		if int(now.samples) in [0, 1, 20] or now.rail != was.get("rail", ""):
			print("XBW special t=%.2f %s" % [t, now])
		base.sp = now


func _diff(a: Dictionary, b: Dictionary) -> String:
	return "shots %d hits %d kills %d; BETA %d -> %d, hit points taken %.1f" % [b.get("shots", 0) - a.get("shots", 0), b.get("hits", 0) - a.get("hits", 0), b.get("kills", 0) - a.get("kills", 0),
		a.live, b.live, a.hp - b.hp]


func _find(d, id: String):
	if d is Dictionary:
		if d.has(id) and d[id] is Dictionary:
			return d[id]
		for k in d:
			var r = _find(d[k], id)
			if r != null:
				return r
	elif d is Array:
		for e in d:
			if e is Dictionary and e.get("id", "") == id:
				return e
	return null


## His figure worked out here from his table: [rate, dmg, spread, speed, reload, mag, spares]
func _want(id: String) -> Dictionary:
	var ac = host().account
	var e = _find(json, id)
	if e == null:
		return {}
	var s: Dictionary = e.stats if e.has("stats") else e
	var ros: Dictionary = ac.fleet.balance.roster.get(ac.key_for(cs.tsf), {})
	var def: Dictionary = ac.gun_defs[id]
	var r := 0.0
	if def.get("affinity", false):
		r = 0.02 if ros.get("nation", "") == "EX" else (0.04 if ros.get("nation", "") == def.nation else 0.0)
	var up: Array = ac.data.gun_parts.get(id, [])
	var sp := 1.0
	var dm := 1.0
	if cs.tsf == "f47" and "ngad" in ros.get("perks", []):
		sp = 0.4
		dm = 1.1
	elif "eo_pod" in ros.get("perks", []):
		sp = 0.8
	return {"rate": s.rate * (1 + r) * (1 + 0.1 * up.count("cadence")), "dmg": s.dmg * (1 + r) * (1 + 0.05 * up.count("damage")) * dm, "k": (1 + r) * (1 + 0.05 * up.count("damage")) * dm,
		"spread": s.spread * (1 - r) * (1 - 0.1 * up.count("accuracy")) * sp, "speed": s.speed * (1 + r), "reload": s.reload * (1 - r), "mag": s.mag,
		"spares": s.spares + up.count("magazine") + int(def.get("shared_spares", 0)), "r": r}


func _id(k: String) -> String:
	var i := int(k.substr(k.length() - 1))
	if k.begins_with("arms"):
		return cs.hands[i] if cs.hands.size() > i else cs.hands[-1]
	return cs.pyl[i] if cs.pyl.size() > i else cs.pyl[-1]


## A pylon on AUTO picks its own moments and stays on 36 mm.
func _auto(k: String) -> bool:
	return cs.opt.has("auto") and k.begins_with("pintles")


func _gap(f: Array) -> float:
	return 0.0 if f.size() < 2 else float(f[-1] - f[0]) / (f.size() - 1) / Engine.physics_ticks_per_second


func _report(w) -> void:
	var gs := _all_guns(w)
	for k in gs:
		var id := _id(k)
		var want := _want(id)
		if not rec.has(k):
			check(cs.opt.has("auto"), "%s %s fired" % [id, k])
			continue
		var q: Dictionary = rec[k]
		var g: Dictionary = q.g
		var s: Dictionary = saw.get(k, {})
		var gap := _gap(q.f)
		var rl: float = float(s.get("b", 0) - s.get("a", 0)) / Engine.physics_ticks_per_second if s.get("b", -1) > 0 else -1.0
		print("XBW %-9s %-9s '%s' rounds %d used %d  rate %.2f (his %.2f)  dmg %.3f (his %.3f) tracer %.2f  spread %.6f (his %.6f)  speed %.0f (his %.0f)  pen %.2f  mag %d/%d spare %d/%d  reload %.2f s (his %.2f) loaded %s spare %s>%s  slug %s"
			% [id, k, g.name, q.f.size(), base.used.get(k, -1), 1.0 / gap if gap > 0 else 0.0, want.get("rate", 0), g.dmg, want.get("dmg", 0), q.tr.get("dmg", -1), g.spread, want.get("spread", 0), q.sp, want.get("speed", 0), g.get("pen", 0),
			g.get("mag", 0), want.get("mag", 0), g.get("spare", 0), want.get("spares", 0), rl, want.get("reload", 0), s.get("left", "-"), s.get("spare", "-"), s.get("spare2", "-"), q.tr.get("slug", false)])
		if want.is_empty() or id in ["mk57", "oth1200", "rail99", "j36l", "jf120"]:
			continue  # (their own rules: read off the line)
		check(near(g.dmg, want.dmg), "%s %s damage" % [id, k])
		check(near(g.rate, want.rate) and (q.f.size() < 8 or near(1.0 / gap, want.rate, 0.05) or _auto(k)), "%s %s rate" % [id, k])
		check(near(g.spread, want.spread), "%s %s spread" % [id, k])
		check(near(q.sp, want.speed, 0.01), "%s %s speed" % [id, k])
		check(base.used.get(k, -1) == base.n.get(k, 0), "%s %s a round a shot" % [id, k])
		if k.begins_with("arms"):
			check(int(g.mag) == int(want.mag), "%s %s magazine" % [id, k])
			check(absf(rl - want.reload) < 0.06, "%s %s reload" % [id, k])


func _report_alt(w) -> void:
	for k in rec:
		if not k.ends_with("b"):
			continue
		var q: Dictionary = rec[k]
		var g: Dictionary = q.g
		var id := _id(k.trim_suffix("b"))
		var want := _want(id)
		var gap := _gap(q.f)
		print("XBW %-9s %-9s '%s' rounds %d  rate %.2f (g.rate %.2f)  g.dmg %.2f tracer dmg %.2f life %.2f  spread %.6f  speed %.0f  left %d/%d" % [id, k, g.name, q.f.size(), 1.0 / gap if gap > 0 else 0.0, g.rate, g.dmg, q.tr.get("dmg", -1), q.tr.get("life", -1), g.spread, q.sp, g.left, g.mag])
		if want.is_empty() or host().ammunition.mode != "AP" or id == "j36l" or _auto(k):
			continue
		check(near(q.tr.get("dmg", 0), 82.5 * want.k), "%s %s AP 82.5 x %.3f" % [id, k, want.k])
		if id != "amws120" and id != "jf120":
			check(near(g.rate, 0.8 * want.rate / _want(id).rate * (want.rate / json_rate(id))), "%s %s 120 mm rate" % [id, k])
			check(near(q.sp, 1100.0 * (1 + want.r)), "%s %s 120 mm speed" % [id, k])


func json_rate(id: String) -> float:
	var e = _find(json, id)
	return (e.stats if e.has("stats") else e).rate
