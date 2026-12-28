extends "res://tools/xinba_weapons.gd"
## XINBA'S MOD, BUILT IN: his CAWS on foot, his blade bonus and blade skins, in a sortie.
##   --xb-cases=su47e/caws;su47e/blade;f5/blade ...      (tools/xinba_weapons_close.tscn; run as tools/xinba_weapons.sh does)

var step_t := 0.0
var swings := 0


func _scene() -> void:
	DebugScenes.preset(SCENE)
	var foot: bool = cs.hands[0] == "caws"
	DebugScenes._kept[SCENE] = {"id": SCENE, "category": "GUN RANGE", "name": "XB RANGE", "about": "", "zone": "dustbowl_flat", "start": {"x": 0, "z": 0, "yaw": 0},
		"weather": "clear", "player": {"state": "foot", "side": -8, "walk": 10, "invuln": true, "prey": false} if foot else {"state": "ground", "invuln": true, "hand_sword": "right"},
		"wing": [], "allies": [], "view": "cockpit", "beta": [
		{"kind": "warrior", "count": 3, "at": [-10, 45], "layout": "line", "step": [6, 0], "hold": true, "face": "me"} if foot else
		{"kind": "grappler", "count": 3, "at": [-7, 14], "layout": "line", "step": [7, 0], "hold": true, "face": "me"},  # (no Tank-class near: one latched on turns every swing into a scrape)
		{"kind": "tank", "count": 4, "at": [4, 60] if foot else [60, 90], "layout": "line", "step": [7, 0], "hold": true, "face": "me"},
		{"kind": "destroyer", "count": 2, "at": [120, 200], "layout": "line", "step": [40, 0], "hold": true, "face": "me"}]}
	DebugScenes.select(SCENE)


func _livery(_liv: Dictionary) -> Dictionary:
	return {"rifle": "type87v3", "pintle": "sword", "hand_sword": "right"}


func _pick(m: Node, kind: String, from: Vector3) -> Dictionary:
	var best := {}
	for b in m.swarm.blobs:
		for c in b.creatures:
			if c is Dictionary and not c.is_empty() and m.swarm.balive(c) and m.swarm.bkind(c) == kind and (best.is_empty() or m.swarm.bpos(c).distance_to(from) < m.swarm.bpos(best).distance_to(from)):
				best = c
	return best


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if not loading or m == null or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")) or not is_instance_valid(m.get("weapons")):
		return
	if bound_w == null:
		if m.weapons.get_instance_id() == base.get("wid", 0):
			return
		base = {"wid": m.weapons.get_instance_id()}
		bound_w = m.weapons
		swings = 0
	t += dt
	if t < 3.0:
		return
	if cs.hands[0] == "caws":
		_caws(m)
	else:
		_blade(m)


func _caws(m: Node) -> void:
	var s = m.last_resort.sidearm
	var p = m.player
	match phase:
		0:
			print("XBW on foot: phase %s, sidearm %s" % [p.phase, s.get_script().resource_path])
			s._arm("caws")
			check(s.rounds == 12 and s.spares == 2, "CAWS 12 rounds + 2 magazines (%d + %d)" % [s.rounds, s.spares])
			check(s._model() != null, "CAWS model loads")
			if not s.drawn:
				s.toggle()
			base.shots = []
			target = null
			phase = 1
			base.kind = "warrior"
			base.nk = 0
			step_t = t + 1.5
		1:  # soldier, then tanks: rounds to the kill; the climb let down each shot
			if t < step_t:
				return
			if target != null and not target.is_empty() and not m.swarm.balive(target):
				print("XBW CAWS %s dead after %d" % [base.kind, base.nk])
				check(base.nk == (1 if base.kind == "warrior" else 2), "CAWS kills a %s in %d" % [base.kind, base.nk])
				base.kind = "tank" if base.kind == "warrior" else ("empty" if base.get("again", false) else "tank")
				if base.kind == "tank" and base.get("tank1", false):
					base.again = true
				base.tank1 = base.kind == "tank"
				target = null
				base.nk = 0
				if base.kind == "empty" or base.get("again", false):
					phase = 2
					return
			if target == null:
				target = _pick(m, base.kind, p.pos)
				print("XBW CAWS at a %s, %.0f m, hp %.2f" % [base.kind, m.swarm.bpos(target).distance_to(p.pos), m.swarm.bhp(target)])
			var spr: float = s.spec.spread
			var to: Vector3 = m.swarm.bpos(target) + Vector3.UP * (1.3 * float(Swarm.SIZE_K.get(base.kind, 1.0))) - (p.pos + Vector3(0, PilotMech.FOOT_EYE, 0))
			p.yaw = atan2(-to.x, -to.z)
			p.yaw_target = p.yaw
			p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())
			var r0: int = s.rounds
			var hp0: float = m.swarm.bhp(target)
			s.fire()
			if s.rounds < r0:
				base.nk += 1
				base.shots.append(Engine.get_physics_frames())
				print("XBW CAWS shot: hp %.3f -> %.3f alive %s, rounds %d (spread %.2f)" % [hp0, m.swarm.bhp(target), m.swarm.balive(target), s.rounds, spr])
				if m.swarm.balive(target) and is_equal_approx(hp0, m.swarm.bhp(target)):
					base.nk -= 1  # (missed: his 0.85 deg of spread)
				if base.shots.size() > 11:
					phase = 2
		2:  # empty it: the pace and the reload
			if s.rounds > 0 and s._reload <= 0.0 and not base.has("rl"):
				var r1: int = s.rounds
				s.fire()
				if s.rounds < r1:
					base.shots.append(Engine.get_physics_frames())
			elif not base.has("rl"):
				base.rl = Engine.get_physics_frames()
			elif s.rounds == 12:
				print("XBW CAWS closest shots %.3f s apart, reload %.2f s, %d magazines left" % [_least(base.shots), (Engine.get_physics_frames() - base.rl) / 60.0, s.spares])
				check(absf(_least(base.shots) - 0.42) < 0.03 and absf((Engine.get_physics_frames() - base.rl) / 60.0 - 2.4) < 0.1 and s.spares == 1, "CAWS pace 0.42 s, reload 2.4 s")
				loading = false
				_next()


func _least(f: Array) -> float:
	var g := 999
	for i in range(1, f.size()):
		g = mini(g, f[i] - f[i - 1])
	return g / 60.0


func _blade(m: Node) -> void:
	var h = host()
	var sw = m.swarm
	var sword = m.sword
	match phase:
		0:
			var perks: Array = h.account.fleet.balance.roster.get(h.account.key_for(cs.tsf), {}).get("perks", [])
			var want := (1.15 if "local" in perks else 1.0) + (0.1 if "contact" in perks or "carbon_blade" in perks else 0.0)
			var eo := 1.1 if "eo_pod" in perks else 1.0
			var d := _pick(m, "destroyer", m.player.pos)
			var at: Vector3 = sw.bpos(d) + Vector3.UP * 4.0
			var loss := {}
			for who in [m.player.slot, 7]:
				for how in ["blade", "round"]:
					var h0: float = sw.bhp(d)
					if how == "blade":
						sw.blade_hit(d, 0.5, Vector3.ZERO, who, Vector3.INF, Swarm.HIT_SWORD_BIT)
					else:
						sw.hit(d, 0.5, Vector3.ZERO, who)
					loss["%s%d" % [how, 0 if who == 7 else 1]] = h0 - sw.bhp(d)
			print("XBW %s perks %s: the same 0.5 blow, yours / another's: blade %.4f / %.4f, round %.4f / %.4f" % [cs.tsf, perks, loss.blade1, loss.blade0, loss.round1, loss.round0])
			check(loss.blade0 > 0.0 and near(loss.blade1 / loss.blade0, want * eo), "%s blade bonus x%.3f (his x%.3f)" % [cs.tsf, loss.blade1 / maxf(loss.blade0, 0.0001), want * eo])
			check(loss.round0 > 0.0 and near(loss.round1 / loss.round0, eo), "%s round bonus x%.3f (his x%.3f)" % [cs.tsf, loss.round1 / maxf(loss.round0, 0.0001), eo])
			print("XBW reach %.2f m, sword in hand %s" % [sword.reach(), m.player_model.sword_held])
			check(near(sword.reach(), SwordCqb.REACH * MechV3.sword_scale), "the sword's reach is the game's")
			var ok := 0
			for it in h.blades.ITEMS:
				if it[0] == "B03" or h.blades._mesh(it[0]) != null:
					ok += 1
				else:
					print("XBW blade %s doesn't load" % it[0])
			check(ok == 9, "his blades load: %d of 9" % ok)
			print("XBW Type 79s his skins hold: %d" % h.blades._live.size())
			check(h.blades._live.size() > 0, "the drawn Type 79s are registered with his skins")
			h.blades.selected = "B15"
			for key in h.blades._live:
				var mi = h.blades._live[key].get_ref()
				if is_instance_valid(mi):
					h.blades._apply(mi)
					check(mi.mesh.resource_name == "Xinba_B15", "%s wears the BWS-3" % mi.name)
			h.blades.selected = "B03"
			base.st = _stats()
			phase = 1
			step_t = t
		1:
			if t > step_t:
				if Input.is_action_pressed("fire_r"):
					Input.action_release("fire_r")
					step_t = t + 1.2
					swings += 1
				else:
					var near_by: Array = []
					for b in m.swarm.blobs:
						for c in b.creatures:
							if c is Dictionary and not c.is_empty() and m.swarm.balive(c) and m.swarm.bpos(c).distance_to(m.player.pos) < 40.0:
								near_by.append((m.swarm.bpos(c) - m.player.pos).round())
					print("XBW swing %d: yaw %.2f, BETA from us %s" % [swings, m.player.yaw, near_by])
					Input.action_press("fire_r")
					step_t = t + 0.12
				if swings >= 5:
					print("XBW %d swings: %s" % [swings, _diff(base.st, _stats())])
					check(_stats().live < base.st.live, "his machine's sword kills what it meets")
					loading = false
					_next()
