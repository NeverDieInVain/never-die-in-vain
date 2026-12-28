class_name GearGround
extends RefCounted
## WEAPONS ON THE GROUND (the Developer 2026-12-22: "okay do all 3": a dropped weapon can be taken back up, by you or a wingmate).
## What a pilot lets go of (H + a hand's button held, a full hand at a supply container's rack, off the rack panel) lies where it falls
## for the mission, with the rounds it had. H + an EMPTY hand's button held (SwordCqb._holster_keys, the drop's own key) standing by it,
## low and slow: that hand takes it. A rifle only by a machine that carries that gun (any Type 87 by any Type 87 hand), a shield only on
## its own arm, with the plates it had left.
##   - note(m, place) before the weapon goes (what it is, what's in it), laid(m, note, i) after: the place it lands is worked out once,
##     by the machine that dropped it, so it's in the same spot for everyone.
##   - The host keeps the list: "gg" {"k2": "drop", ...} guest -> host, {"k2": "add", ...} host -> all, {"k2": "take", id, h} guest -> host,
##     {"k2": "took", id, slot, h} host -> all. Two pilots for one weapon: the first the host hears.
##   - What falls is the model's own debris (MechV3.let_go), taken over (_adopt) and flown to its spot.
## In the sea it's gone. A gun let go for the pod carry, a torn-off arm's: not here (as before). Log: GEARGROUND lines.

const REACH := 14.0  # m
const REACH_H := 9.0
const SLOW := 6.0  # m/s
const MARK_R := 150.0
const MOST := 24  # (the oldest goes)
const G := 15.7
const WORDS := {"rifle": "RIFLE", "sword": "SWORD", "shield": "SHIELD"}
const HINT_T := 5.0

static var items := {}  # id -> {id, slot, k (WORDS' keys), gun, rack (a Type 87), l (rounds), a (120 mm, -1 none), pl (plates), p (where it lies), node, fly, t}
static var _next := 1
static var _main = null
static var _asked := {}  # id -> s left of a guest's asking
static var _hint_t := 0.0
static var _hint := ""


static func reset(m) -> void:
	_main = m
	for it: Dictionary in items.values():
		_free_node(it)
	items = {}
	_asked = {}
	_next = 1
	_hint = ""
	if not Net.sortie_ev.is_connected(_on_ev):
		Net.sortie_ev.connect(_on_ev)


# --- dropping ---

## What's in a place ("h0" / "h1" the hands, "p0" / "p1" the pylons) of our own machine, before it goes. {} nothing.
static func note(m, place: String) -> Dictionary:
	var mo: MechModel = m.player_model
	var i := int(place.right(1))
	var w = m.weapons
	if place.begins_with("p"):
		if not MechV3.pylon_can_give(mo, i) or w == null:
			return {}
		var p: Dictionary = w.guns["pintles"][i]
		var pg: Dictionary = w.main_barrel(p)
		return {"k": "rifle", "gun": "", "rack": true, "l": Weapons.rounds_total(pg), "a": int(w.alt_barrel(p).get("left", -1)), "pl": 0}
	var it := MechV3.hand_item(mo, i)
	if it == "hip":
		it = "rifle"
	if not it in WORDS:
		return {}
	var d := {"k": it, "gun": "", "rack": false, "l": 0, "a": -1, "pl": 0}
	if it == "rifle":
		d["gun"] = Livery.gun_of(mo.livery, i)
		d["rack"] = bool(Equipment.gun(d["gun"]).get("pylon_rack", false))
		if w != null:
			d["l"] = int(w.main_barrel(w.guns["arms"][i]).get("left", 0))
			d["a"] = int(w.alt_barrel(w.guns["arms"][i]).get("left", -1))
	elif it == "shield" and m.shield != null:
		d["pl"] = int(m.shield.plates)
	return d


## It has gone (note()'s, from side i): where it lands, and everyone told.
static func laid(m, d: Dictionary, i: int) -> void:
	if d.is_empty():
		return
	_see(m)
	var p = m.player
	var side: Vector3 = Basis(Vector3.UP, float(p.yaw)) * Vector3(-7.0 if i == 0 else 7.0, 0.0, -3.0)
	var t := (5.0 + sqrt(25.0 + 2.0 * G * (maxf(float(p.agl), 0.0) + 9.0))) / G
	var at: Vector3 = p.pos + Vector3(p.vel.x, 0.0, p.vel.z) * t + side
	at.y = PodCarry._ground(at)
	var under: float = float(p.pos.y) - float(p.agl)
	if float(p.agl) < 5.0 and absf(at.y - under) > 4.0:  # (off a deck's edge, onto a roof: at our own feet instead)
		at = Vector3(p.pos.x, under, p.pos.z)
	if not PodCarry._dry(at):
		LogBatch.out("GEARGROUND the %s went in the sea" % d["k"])
		return
	d["p"] = at
	d["slot"] = int(p.slot)
	if Net.is_host() or not Net.online():
		_host_add(d)
	else:
		Net.send_sortie_ev("gg", d.merged({"k2": "drop"}))


static func _host_add(d: Dictionary) -> void:
	d["id"] = _next
	_next += 1
	_add(d)
	Net.send_sortie_ev("gg", _wire(d).merged({"k2": "add"}))


static func _wire(d: Dictionary) -> Dictionary:
	var o := {}
	for k in ["id", "slot", "k", "gun", "rack", "l", "a", "pl", "p"]:
		o[k] = d[k]
	return o


static func _add(d: Dictionary) -> void:
	var it := _wire(d)
	it["node"] = null
	it["fly"] = null
	it["t"] = 0.0
	items[int(it["id"])] = it
	while items.size() > MOST:
		_remove(int(items.keys()[0]))
	_adopt(it)
	LogBatch.out("GEARGROUND %d: slot %d's %s (%d rounds, 120 mm %d, plates %d) at (%.0f, %.0f, %.0f)" % [it["id"], it["slot"], it["k"], it["l"], it["a"], it["pl"], it["p"].x, it["p"].y, it["p"].z])


static func _remove(id: int) -> void:
	if items.has(id):
		_free_node(items[id])
		items.erase(id)
	_asked.erase(id)


static func _free_node(it: Dictionary) -> void:
	if it["node"] != null and is_instance_valid(it["node"]):
		(it["node"] as Node).queue_free()
	it["node"] = null


## The falling copy the model threw (its debris; the shield's husk) is this item's from here on, flown to where it lies.
static func _adopt(it: Dictionary) -> void:
	var mo: MechModel = model_of(int(it["slot"]))
	if mo == null:
		return
	var n: Node3D = null
	var v := Vector3.UP * 4.0
	if it["k"] == "shield":
		var h = mo.get_meta("gg_husk") if mo.has_meta("gg_husk") else null
		if h != null and is_instance_valid(h):
			h.held = true  # (its own fall off)
			n = h
			mo.remove_meta("gg_husk")
	else:
		for k in range(mo._pdebris.size() - 1, -1, -1):
			if String(mo._pdebris[k].get("what", "")) == String(it["k"]):
				n = mo._pdebris[k]["node"]
				v = mo._pdebris[k]["vel"]
				mo._pdebris.remove_at(k)
				break
	if n == null:
		return
	it["node"] = n
	if n.get_parent() != _main.world_root:
		var xf := n.global_transform
		n.get_parent().remove_child(n)
		_main.world_root.add_child(n)
		n.top_level = true
		n.global_transform = xf
	var from: Vector3 = n.global_position + Game.origin
	var up := clampf(v.y, 0.0, 7.0)
	var t := (up + sqrt(up * up + 2.0 * G * maxf(from.y - it["p"].y, 0.5))) / G
	it["fly"] = {"from": from, "v": Vector3((it["p"].x - from.x) / t, up, (it["p"].z - from.z) / t), "t": 0.0, "T": t, "scale": n.global_basis.get_scale(), "b": n.global_basis.orthonormalized()}


## Down: on its side (a shield flat), the same way for everyone.
static func _lie(it: Dictionary) -> void:
	var n: Node3D = it["node"]
	var yaw := Basis(Vector3.UP, fmod(float(it["id"]) * 2.4, TAU))
	var sc := Basis.from_scale(it["fly"]["scale"])
	var up := 0.6
	if it["k"] == "shield" and n is MeshInstance3D:
		var bb: AABB = (n as MeshInstance3D).mesh.get_aabb()
		var ax := Vector3.BACK if bb.size.z <= bb.size.x and bb.size.z <= bb.size.y else (Vector3.RIGHT if bb.size.x <= bb.size.y else Vector3.UP)
		var b := yaw * Basis(Quaternion(ax, Vector3.UP)) * sc
		var low := INF
		for q in 8:
			low = minf(low, (b * bb.get_endpoint(q)).y)
		up = -low - 0.15
		n.global_basis = b
	else:
		n.global_basis = yaw * Basis(Vector3.FORWARD, PI * 0.5) * sc
	it["up"] = up
	it["fly"] = null


static func model_of(slot: int) -> MechModel:
	if _main == null or not is_instance_valid(_main):
		return null
	if slot == int(_main.player.slot):
		return _main.player_model
	for w in Game.wing:
		if int(w.slot) == slot:
			return w.model
	return null


# --- taking ---

## Why our hand i can't take that item ("" it can).
static func block(m, i: int, it: Dictionary) -> String:
	var mo: MechModel = m.player_model
	var p = m.player
	var s = m.sword
	if mo == null or s == null or not MechModel.is_v3(mo.style) or s.unarmed:
		return "NOT ON THIS MACHINE"
	if p.part_ratio("l_arm" if i == 0 else "r_arm") <= 0.0:
		return "THAT ARM IS GONE"
	if p.downed or p.pinned or s.grab.phase != "" or mo._carry[i] or mo.holstering() or s.act == "draw" or s.act == "sheathe" or s.knife.hand == i:
		return "HANDS BUSY"
	if MechV3.hand_item(mo, i) != "" or (i == 0 and mo.gun_two_hand):
		return "HAND FULL"
	match String(it["k"]):
		"shield":
			if mo.style_state.get("v3_shield") == null:
				return "NOT ON THIS MACHINE"
			return "" if i == mo.shield_side else "SHIELDS GO ON THE %s ARM" % ["LEFT", "RIGHT"][mo.shield_side]
		"sword":
			if mo.gun_two_hand:
				return "NOT WITH A TWO-HANDED GUN"
			return "STOW YOUR SWORD FIRST" if mo.hand_sword == 0 and s.drawn else ""
	var gun := Livery.gun_of(mo.livery, i)
	if gun == String(it["gun"]) or (bool(it["rack"]) and bool(Equipment.gun(gun).get("pylon_rack", false))):
		return "NOT WITH THE SWORD IN BOTH HANDS" if mo.hand_sword == 0 and s.drawn and not mo.sword_one_hand else ""
	return "YOUR LOADOUT USES ANOTHER GUN"


static func _low_slow(p) -> bool:
	return p.alive and p.phase == "mech" and Resupply.on_feet(p) and Vector2(p.vel.x, p.vel.z).length() < SLOW


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The nearest item our hand i can take from here ({} none; `any`: whatever's in its way); of those as near as each other
## the last one dropped, so a wrong drop is taken straight back.
static func reach(m, i: int, any := false) -> Dictionary:
	var best := {}
	if items.is_empty() or not _low_slow(m.player):
		return best
	var bd := INF
	for it: Dictionary in items.values():
		var d := _flat(it["p"], m.player.pos)
		if d < REACH and d < bd + 2.0 and absf(it["p"].y - (m.player.pos.y - m.player.agl)) < REACH_H and not _asked.has(int(it["id"])) and (any or block(m, i, it) == ""):
			bd = d
			best = it
	return best


## H + our empty hand i's button held: true if there was something to say or take.
static func take(m, i: int) -> bool:
	if MechV3.hand_item(m.player_model, i) != "":
		return false
	var it := reach(m, i)
	if it.is_empty():
		it = reach(m, i, true)
		if it.is_empty():
			return false
		m.hud.toast(block(m, i, it), 2.5)
		return true
	if Net.is_host() or not Net.online():
		_host_take(int(m.player.slot), int(it["id"]), i)
	else:
		_asked[int(it["id"])] = 1.5
		Net.send_sortie_ev("gg", {"k2": "take", "id": int(it["id"]), "h": i})
	return true


static func _host_take(slot: int, id: int, h: int) -> void:
	if not items.has(id) or not h in [0, 1]:
		return
	_took(slot, id, h)
	Net.send_sortie_ev("gg", {"k2": "took", "id": id, "slot": slot, "h": h})


## Every machine: it's in that pilot's hand now.
static func _took(slot: int, id: int, h: int) -> void:
	if not items.has(id):
		return
	var it: Dictionary = items[id]
	_remove(id)
	LogBatch.out("GEARGROUND %d: the %s taken by slot %d, %s hand" % [id, it["k"], slot, ["left", "right"][h]])
	fit(_main, slot, String(it["k"]), h)
	if slot != int(_main.player.slot):
		return
	if it["k"] == "rifle" and _main.weapons != null:
		_main.weapons.hand_rounds(h, int(it["l"]), int(it["a"]))
	elif it["k"] == "shield" and _main.shield != null:
		_main.shield.plates = int(it["pl"])
		_main.shield._had_shield = true  # (not a fresh one: its plates as they were)
	_main.hud.toast("%s PICKED UP" % SwordCqb.item_words(String(it["k"]), h), 2.0)
	if _main.sfx != null:
		_main.sfx.play("rs_canister_open", -8.0)
	if _main.get("cockpit") != null:
		_main.cockpit.gesture("holster")


## A weapon into that machine's empty hand h, on every machine (off the ground; off a supply container's rack: Resupply._gear_apply).
static func fit(m, slot: int, what: String, h: int) -> void:
	var mo := model_of(slot)
	if mo == null:
		return
	var mine: bool = slot == int(m.player.slot)
	match what:
		"shield":
			mo.shield_gone = false
			mo.gun_dropped[h] = true  # (no rifle in that hand any more, should the shield go too)
			mo.holster_hand(h, true, false)
			if mine and m.shield != null:
				m.shield.let_go()  # (a lost one's "SHIELD LOST" with it)
			MechV3.set_shield(mo, true)
			if mine and m.sword != null and m.sword.drawn and not mo.sword_one_hand:
				m.sword._set_grip(true)
		"sword":
			mo.hand_sword |= 1 << h
			mo.hand_sword_two = false
			mo.gun_dropped[h] = true
			mo.holster_hand(h, true, false)
			if mine and m.sword != null:
				m.sword.fit_hand()
			else:
				MechV3.hold_hand_swords(mo)
		"rifle":
			if mine and m.sword != null and m.sword.drawn and not mo.sword_one_hand:
				m.sword._set_grip(true)
			MechV3.take_rifle(mo, h)
			if mine and m.weapons != null:
				m.weapons.take_rack_rifle(h)


# --- every machine ---

static func _see(m) -> void:
	if m != _main:
		reset(m)


static func _on_ev(kind: String, d: Dictionary, from: int) -> void:
	if kind != "gg" or _main == null or not is_instance_valid(_main):
		return
	match String(d.get("k2", "")):
		"drop":
			if Net.is_host() and String(d.get("k", "")) in WORDS and d.get("p") is Vector3 and (d["p"] as Vector3).is_finite():
				_host_add({"slot": from, "k": String(d["k"]), "gun": String(d.get("gun", "")), "rack": bool(d.get("rack", false)), "l": clampi(int(d.get("l", 0)), 0, 9999),
					"a": clampi(int(d.get("a", -1)), -1, 99), "pl": clampi(int(d.get("pl", 0)), 0, 9), "p": d["p"]})
		"take":
			if Net.is_host() and items.has(int(d.get("id", -1))):
				var w = Net.my_slot  # (never the host's own)
				for o in Game.wing:
					if int(o.slot) == from:
						w = o
				if w is RemotePilot and w.alive and w.phase == "mech" and _flat(w.pos, items[int(d["id"])]["p"]) < REACH + 20.0:
					_host_take(from, int(d["id"]), int(d.get("h", -1)))
		"add":
			if not Net.is_host():
				_add(d)
		"took":
			if not Net.is_host():
				_took(int(d["slot"]), int(d["id"]), int(d["h"]))


## Every physics tick (main.gd): what's falling, and the HUD's line.
static func tick(m, dt: float) -> void:
	_see(m)
	if items.is_empty():
		return
	for k in _asked.keys():
		_asked[k] = float(_asked[k]) - dt
		if float(_asked[k]) <= 0.0:
			_asked.erase(k)
	for it: Dictionary in items.values():
		it["t"] = float(it["t"]) + dt
		if it["node"] == null:
			if float(it["t"]) < 3.0:
				_adopt(it)  # (the drop itself still on its way here)
			continue
		if not is_instance_valid(it["node"]):
			it["node"] = null
			continue
		var n: Node3D = it["node"]
		var f = it["fly"]
		if f == null:
			n.global_position = it["p"] - Game.origin + Vector3(0, it["up"], 0)
			continue
		f["t"] = float(f["t"]) + dt
		var t: float = f["t"]
		if t >= float(f["T"]):
			_lie(it)
			continue
		n.global_position = f["from"] + f["v"] * t - Vector3(0, 0.5 * G * t * t, 0) - Game.origin
		n.global_basis = f["b"] * Basis(Vector3(0.6, 0.2, 0.77).normalized(), 3.5 * t) * Basis.from_scale(f["scale"])
	# (beside one with a hand free for it: the keys, a few seconds each time you come up to one)
	var line := ""
	if m.hud.pod_hint == "" and _low_slow(m.player):
		var a := reach(m, 0)
		var b := reach(m, 1)
		if not a.is_empty() or not b.is_empty():
			var one: Dictionary = a if not a.is_empty() else b
			if PadInput.using:
				line = "QUICK MENU: PICK UP THE %s" % WORDS[one["k"]]
			else:
				var ks := PackedStringArray()
				if not a.is_empty():
					ks.append(KeyBinds.short("fire_l"))
				if not b.is_empty():
					ks.append(KeyBinds.short("fire_r"))
				line = "HOLD %s + %s  PICK UP THE %s" % [KeyBinds.short("holster"), " / ".join(ks), WORDS[one["k"]]]
	if line != _hint:
		_hint = line
		_hint_t = 0.0
	_hint_t += dt
	if line != "" and _hint_t < HINT_T:
		m.hud.pod_hint = line
		m.hud.pod_hint_a = clampf(HINT_T - _hint_t, 0.0, 1.0)


## The HUD: a small mark over each one near that this machine has a free hand for.
static func draw_marks(hud, f: Font, w: float, h: float) -> void:
	if items.is_empty() or _main == null or not is_instance_valid(_main) or hud.p == null or not hud.p.alive or hud.p.phase != "mech":
		return
	var ci: CanvasItem = hud._ci
	for it: Dictionary in items.values():
		var d := _flat(it["p"], hud.p.pos)
		if d > MARK_R or it["fly"] != null or (block(_main, 0, it) != "" and block(_main, 1, it) != ""):
			continue
		var q: Vector3 = hud._proj(it["p"] + Vector3(0, 2.5, 0))
		if q.z <= 0.0 or not hud._on_screen(q, w, h, 30.0):
			continue
		var s := Vector2(q.x, q.y)
		ci.draw_rect(Rect2(s - Vector2(4, 4), Vector2(8, 8)), hud.CYAN, false, 1.5)
		var tag := "%s  %s" % [Lang.t(WORDS[it["k"]]), hud._dist_text(d)]
		ci.draw_string_outline(f, s + Vector2(-60.0, -10.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, 4, Color(0, 0, 0, 0.7))
		ci.draw_string(f, s + Vector2(-60.0, -10.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, hud.CYAN)
