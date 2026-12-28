class_name BetaBash
extends RefCounted
## BETA-BASH: the card data (data/beta_bash.json), who owns what, decks, and the little table game.
##
## THE RULES (the lounge's mess table, scripts/lounge_beta_bash.gd plays it; BetaBashTable draws it):
##   Each side brings a deck of 10-15 cards it owns (the starter deck + reward unlocks "card:<id>").
##   The deck is shuffled: the top card is your ACTIVE monster, the next two your BENCH.
##   Sides take turns. On your turn, do ONE thing: use one of your active's two attacks, or swap
##   it with a bench monster (not while it's latched on to / locked in).
##   An attack whose element is the target's WEAKNESS does double damage. Attack texts do what
##   they say (heal, charge then fire, latch, dodge, guard, stun, boost, burn, splash ...; the
##   effects dict in the data, see its _doc).
##   A knocked-out active is replaced by the bench monster that fares best, and the bench is
##   refilled from the deck. KNOCK OUT 3 TO WIN (or leave the other side with nothing to field).
##   No stand-offs: a monster can dodge every other turn at most; from turn OVERTIME every hit does
##   OVERTIME_DMG more; at TURN_LIMIT turns the side with the most HP left on the table wins.
## Match state is a plain Dictionary (net-friendly: the host sends it whole after every move).

const PATH := "res://data/beta_bash.json"
const TIERS := ["D", "C", "B", "A", "S"]
const KO_TO_WIN := 3
const TURN_LIMIT := 80
const OVERTIME := 40  # from this turn on every hit does OVERTIME_DMG more (no endless heal / dodge stand-offs)
const OVERTIME_DMG := 20
const DECK_MIN := 10
const DECK_MAX := 15
const DECK_AUTO := 12
const BOOST_CAP := 80

static var _data: Dictionary = {}
static var _by_id: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = Mods.read_json(PATH)
		_data = d if d is Dictionary else {"cards": [], "elements": {}}
		for c in _data["cards"]:
			_by_id[String(c["id"])] = c
	return _data


static func cards() -> Array:
	return data()["cards"]


static func elements() -> Dictionary:
	return data()["elements"]


static func card(id: String) -> Dictionary:
	data()
	return _by_id.get(id, {})


## Every card a sortie of this grade (D..S) can award ("unlock" == tier), for the reward roll.
static func reward_cards(tier: String) -> Array:
	return cards().filter(func(c): return String(c.get("unlock", "")) == tier)


## Tests and dev: --bb-all-cards owns the lot.
static func all_granted() -> bool:
	return "--bb-all-cards" in OS.get_cmdline_user_args()


static func owns(id: String) -> bool:
	var c := card(id)
	if c.is_empty():
		return false
	return String(c.get("unlock", "")) == "starter" or all_granted() or Pilots.has_unlock("card:" + id)


static func owned_ids() -> Array:
	var out: Array = []
	for c in cards():
		if owns(String(c["id"])):
			out.append(String(c["id"]))
	return out


## A decent deck out of `pool` (ids): strong cards first, a spread of elements, a little luck.
static func auto_deck(pool: Array, rng: RandomNumberGenerator, n := DECK_AUTO) -> Array:
	var scored: Array = []
	for id in pool:
		var c := card(String(id))
		if c.is_empty():
			continue
		var best := 0
		for a in c["attacks"]:
			best = maxi(best, int(a[1]))
		scored.append([float(c["hp"]) + best * 0.8 + int(c.get("rarity", 1)) * 12 + rng.randf() * 30.0, String(id)])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array = []
	var per_el := {}
	for pass_i in 2:  # first pass: at most 3 of an element; second: fill up
		for s in scored:
			if out.size() >= n:
				break
			var id: String = s[1]
			if id in out:
				continue
			var el := String(card(id)["element"])
			if pass_i == 0 and int(per_el.get(el, 0)) >= 3:
				continue
			per_el[el] = int(per_el.get(el, 0)) + 1
			out.append(id)
	return out


## A deck as sent over the net or saved: known ids only, no repeats, DECK_MIN..DECK_MAX (topped
## up from the starters if short).
static func clean_deck(ids) -> Array:
	var out: Array = []
	if ids is Array:
		for id in ids:
			if id is String and not card(id).is_empty() and not (id in out) and out.size() < DECK_MAX:
				out.append(id)
	for c in cards():
		if out.size() >= DECK_MIN:
			break
		if String(c["unlock"]) == "starter" and not (String(c["id"]) in out):
			out.append(String(c["id"]))
	return out


## The player's deck: the one saved on the account (still owned), else auto-built.
static func my_deck() -> Array:
	var saved = Pilots.account.get("bb_deck", [])
	var out: Array = []
	if saved is Array:
		for id in saved:
			if id is String and owns(id) and not (id in out):
				out.append(id)
	if out.size() >= DECK_MIN:
		return out.slice(0, DECK_MAX)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Pilots.account.get("created", "deck"))
	return auto_deck(owned_ids(), rng)


static func save_deck(ids: Array) -> void:
	Pilots.account["bb_deck"] = ids.duplicate()
	Pilots.save_account()


## Wins / losses on the account ({"w", "l", "bot_w", "bot_l"}).
static func record() -> Dictionary:
	var r = Pilots.account.get("beta_bash", {})
	return r if r is Dictionary else {}


static func add_result(won: bool, vs_bot: bool) -> void:
	var r := record().duplicate()
	var k := ("bot_" if vs_bot else "") + ("w" if won else "l")
	r[k] = int(r.get(k, 0)) + 1
	Pilots.account["beta_bash"] = r
	Pilots.save_account()


# --- the match ---

static func _mon(id: String) -> Dictionary:
	var c := card(id)
	return {"id": id, "hp": int(c.get("hp", 10)), "max": int(c.get("hp", 10)), "charged": false, "latch": 0,
		"dodge": false, "guard": 0, "weaken": 0, "blind": false, "burn": 0, "burn_n": 0, "stun": false}


## A new match. sides: [{"name", "deck": [ids]}, ...] (2). The first turn is random.
static func new_match(sides: Array, seed_v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var m := {"sides": [], "turn": rng.randi() % 2, "n": 0, "seq": 0, "over": false, "winner": -1, "why": "", "seed": seed_v, "rs": 0}
	for s in sides:
		var deck: Array = clean_deck(s.get("deck", []))
		for i in range(deck.size() - 1, 0, -1):  # (Fisher-Yates on the match's own rng)
			var j := rng.randi_range(0, i)
			var tmp = deck[i]
			deck[i] = deck[j]
			deck[j] = tmp
		var side := {"name": String(s.get("name", "?")), "deck": deck.slice(3), "active": _mon(deck[0]),
			"bench": [_mon(deck[1]), _mon(deck[2])], "ko": 0, "boost": 0}
		m["sides"].append(side)
	m["rs"] = rng.state
	return m


static func _rng(m: Dictionary) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(m["seed"])
	rng.state = int(m["rs"])
	return rng


## What side `s` may do now: [{"t": "atk", "i": 0|1}, {"t": "swap", "b": 0|1}, ...].
static func legal(m: Dictionary, s: int) -> Array:
	var out: Array = []
	if m["over"] or int(m["turn"]) != s:
		return out
	var side: Dictionary = m["sides"][s]
	var act: Dictionary = side["active"]
	var c := card(act["id"])
	for i in (c["attacks"] as Array).size():
		var fx := attack_fx(c["attacks"][i])
		if String(fx.get("needs", "")) == "charge" and not bool(act["charged"]):
			continue
		out.append({"t": "atk", "i": i})
	if int(act["latch"]) <= 0:
		for b in (side["bench"] as Array).size():
			out.append({"t": "swap", "b": b})
	if out.is_empty():
		out.append({"t": "pass"})
	return out


static func attack_fx(a: Array) -> Dictionary:
	return a[3] if a.size() > 3 and a[3] is Dictionary else {}


static func is_legal(m: Dictionary, s: int, act: Dictionary) -> bool:
	for l in legal(m, s):
		if String(l["t"]) == String(act.get("t", "")) and int(l.get("i", -1)) == int(act.get("i", -1)) and int(l.get("b", -1)) == int(act.get("b", -1)):
			return true
	return false


## Side `s` does `act`. Returns the events to show ({"k": kind, ...}); [] if it wasn't legal.
## Also runs the start of the next side's turn (burns, a stun) and ends the match when it's won.
static func apply(m: Dictionary, s: int, act: Dictionary) -> Array:
	if not is_legal(m, s, act):
		return []
	var rng := _rng(m)
	var ev: Array = []
	var me: Dictionary = m["sides"][s]
	var them: Dictionary = m["sides"][1 - s]
	match String(act["t"]):
		"swap":
			var b := int(act["b"])
			var out: Dictionary = me["active"]
			out["burn"] = 0  # (a swap shakes off a burn and any short-term stance)
			out["dodge"] = false
			out["guard"] = 0
			me["active"] = me["bench"][b]
			me["bench"][b] = out
			ev.append({"k": "swap", "s": s, "from": out["id"], "to": me["active"]["id"]})
		"atk":
			_attack(m, s, int(act["i"]), rng, ev)
		_:
			ev.append({"k": "say", "s": s, "text": "%s waits." % me["name"]})
	me["last"] = String(act["t"])
	me["idle"] = int(me.get("idle", 0)) + 1 if ev.is_empty() or ev[0].get("k", "") != "atk" or int(ev[0].get("dmg", 0)) <= 0 else 0
	# End of this side's turn: its locks wear off, its dodge cools down.
	if int(me["active"]["latch"]) > 0:
		me["active"]["latch"] = int(me["active"]["latch"]) - 1
	if int(me["active"].get("dodge_cd", 0)) > 0:
		me["active"]["dodge_cd"] = int(me["active"]["dodge_cd"]) - 1
	if int(m["n"]) + 1 == OVERTIME:
		ev.append({"k": "say", "s": s, "text": "OVERTIME! The PEEPMASTER is out of COFEFE: every hit +%d." % OVERTIME_DMG, "banner": "OVERTIME!"})
	_mark(m, ev)
	_check_kos(m, rng, ev)
	_mark(m, ev)
	m["n"] = int(m["n"]) + 1
	m["seq"] = int(m["seq"]) + 1
	if not m["over"]:
		m["turn"] = 1 - s
		_turn_start(m, rng, ev)
	if not m["over"] and int(m["n"]) >= TURN_LIMIT:
		_end_on_hp(m, ev)
	_mark(m, ev)
	m["rs"] = rng.state
	return ev


## The table's picture of the match (who's where, their HP), attached to an event as "v": the
## table shows it once that event has played.
static func view(m: Dictionary) -> Array:
	var out: Array = []
	for side in m["sides"]:
		var a: Dictionary = side["active"]
		out.append({"a": [] if a.get("gone", false) else [a["id"], int(a["hp"]), int(a["max"])],
			"b": (side["bench"] as Array).map(func(b): return [b["id"], int(b["hp"]), int(b["max"])]),
			"ko": int(side["ko"]), "boost": int(side["boost"]), "deck": (side["deck"] as Array).size(),
			"st": _status(a)})
	return out


static func _status(a: Dictionary) -> String:
	var t: Array = []
	if bool(a.get("charged", false)):
		t.append("CHARGED")
	if int(a.get("latch", 0)) > 0:
		t.append("LATCHED")
	if bool(a.get("dodge", false)):
		t.append("DODGE")
	if int(a.get("guard", 0)) > 0:
		t.append("GUARD %d" % int(a["guard"]))
	if int(a.get("weaken", 0)) > 0:
		t.append("-%d NEXT" % int(a["weaken"]))
	if bool(a.get("blind", false)):
		t.append("BLIND")
	if int(a.get("burn", 0)) > 0:
		t.append("BURN")
	if bool(a.get("stun", false)):
		t.append("STUN")
	return "  ".join(t)


static func _mark(m: Dictionary, ev: Array) -> void:
	if not ev.is_empty():
		ev[ev.size() - 1]["v"] = view(m)


static func _attack(m: Dictionary, s: int, i: int, rng: RandomNumberGenerator, ev: Array) -> void:
	var me: Dictionary = m["sides"][s]
	var them: Dictionary = m["sides"][1 - s]
	var a_mon: Dictionary = me["active"]
	var d_mon: Dictionary = them["active"]
	var ac := card(a_mon["id"])
	var dc := card(d_mon["id"])
	var atk: Array = ac["attacks"][i]
	var fx := attack_fx(atk)
	var e := {"k": "atk", "s": s, "id": a_mon["id"], "name": String(atk[0]), "i": i, "dmg": 0, "x2": false, "miss": false, "blocked": ""}
	if String(fx.get("needs", "")) == "charge":
		a_mon["charged"] = false
	var base := int(atk[1])
	var dmg := 0
	if base > 0:
		dmg = base
		if fx.get("swarm", false):
			var n := 0
			for mon in [me["active"]] + me["bench"]:
				if String(card(mon["id"])["element"]) == "BETA":
					n += 1
			dmg = base * maxi(n, 1)
		if fx.get("wild", false):
			dmg = int(round(base * rng.randf_range(0.0, 2.0) / 10.0)) * 10
		dmg += int(me["boost"])
		me["boost"] = 0
		if int(m["n"]) >= OVERTIME:
			dmg += OVERTIME_DMG
		if String(ac["element"]) == String(dc.get("weakness", "")):
			dmg *= 2
			e["x2"] = true
		dmg = maxi(dmg - int(a_mon["weaken"]), 0)
		a_mon["weaken"] = 0
		if bool(a_mon["blind"]):
			a_mon["blind"] = false
			if String(ac["element"]) == "LASER" or rng.randf() < 0.5:
				e["miss"] = true
				dmg = 0
		if not e["miss"]:
			if bool(d_mon["dodge"]):
				d_mon["dodge"] = false
				e["blocked"] = "dodge"
				dmg = 0
			elif int(d_mon["guard"]) > 0:
				dmg = maxi(dmg - int(d_mon["guard"]), 0)
				d_mon["guard"] = 0
				e["blocked"] = "guard"
		d_mon["hp"] = maxi(int(d_mon["hp"]) - dmg, 0)
	e["dmg"] = dmg
	ev.append(e)
	var landed: bool = base > 0 and not e["miss"] and e["blocked"] != "dodge"
	# Effects on yourself.
	if fx.has("heal"):
		var before := int(a_mon["hp"])
		a_mon["hp"] = mini(int(a_mon["hp"]) + int(fx["heal"]), int(a_mon["max"]))
		ev.append({"k": "heal", "s": s, "n": int(a_mon["hp"]) - before})
	if fx.get("charge", false):
		a_mon["charged"] = true
		ev.append({"k": "charge", "s": s})
	if fx.has("boost"):
		me["boost"] = mini(int(me["boost"]) + int(fx["boost"]), BOOST_CAP)
		ev.append({"k": "boost", "s": s, "n": int(me["boost"])})
	if fx.get("dodge", false):
		if int(a_mon.get("dodge_cd", 0)) > 0:  # (dodged last turn: every other turn at most)
			ev.append({"k": "stance", "s": s, "text": "too puffed to dodge"})
		else:
			a_mon["dodge"] = true
			a_mon["dodge_cd"] = 2
			ev.append({"k": "stance", "s": s, "text": "dodging"})
	if fx.has("guard"):
		a_mon["guard"] = int(fx["guard"])
		ev.append({"k": "stance", "s": s, "text": "guard %d" % int(fx["guard"])})
	if fx.get("lock_self", false):
		a_mon["latch"] = 2  # (through its own next turn: decremented at the end of this one)
	if fx.get("steal", false) and int(them["boost"]) > 0:
		me["boost"] = mini(int(me["boost"]) + int(them["boost"]), BOOST_CAP)
		ev.append({"k": "say", "s": s, "text": "Snatched a +%d boost!" % int(them["boost"])})
		them["boost"] = 0
	if fx.has("recoil"):
		a_mon["hp"] = maxi(int(a_mon["hp"]) - int(fx["recoil"]), 0)
		ev.append({"k": "recoil", "s": s, "n": int(fx["recoil"])})
	if fx.get("self_ko", false):
		a_mon["hp"] = 0
		ev.append({"k": "say", "s": s, "text": "%s goes off. K, K." % String(ac["name"])})
	# Effects on them.
	if fx.has("weaken"):
		d_mon["weaken"] = int(fx["weaken"])
		ev.append({"k": "stance", "s": 1 - s, "text": "-%d next attack" % int(fx["weaken"])})
	if fx.get("blind", false):
		d_mon["blind"] = true
		ev.append({"k": "stance", "s": 1 - s, "text": "blinded"})
	if int(d_mon["hp"]) > 0:
		if fx.get("latch", false) and landed:
			d_mon["latch"] = 1
			ev.append({"k": "stance", "s": 1 - s, "text": "latched: can't swap"})
		if fx.has("burn") and landed:
			d_mon["burn"] = 2
			d_mon["burn_n"] = int(fx["burn"])
			ev.append({"k": "stance", "s": 1 - s, "text": "burning"})
		if fx.has("stun") and rng.randf() < float(fx["stun"]):
			d_mon["stun"] = true
			ev.append({"k": "stance", "s": 1 - s, "text": "stunned!"})
		if fx.get("shove", false) and landed:
			var alive: Array = []
			for b in (them["bench"] as Array).size():
				if int(them["bench"][b]["hp"]) > 0:
					alive.append(b)
			if not alive.is_empty():
				var b: int = alive[rng.randi() % alive.size()]
				var out: Dictionary = them["active"]
				them["active"] = them["bench"][b]
				them["bench"][b] = out
				ev.append({"k": "swap", "s": 1 - s, "from": out["id"], "to": them["active"]["id"], "forced": true})
	if fx.has("splash"):
		for b in them["bench"]:
			b["hp"] = maxi(int(b["hp"]) - int(fx["splash"]), 0)
		if not (them["bench"] as Array).is_empty():
			ev.append({"k": "splash", "s": 1 - s, "n": int(fx["splash"])})


## The start of side turn's turn: its active burns, or is stunned (and the turn passes back).
static func _turn_start(m: Dictionary, rng: RandomNumberGenerator, ev: Array) -> void:
	for _guard in 2:
		var s := int(m["turn"])
		var side: Dictionary = m["sides"][s]
		var act: Dictionary = side["active"]
		if int(act["burn"]) > 0:
			act["burn"] = int(act["burn"]) - 1
			act["hp"] = maxi(int(act["hp"]) - int(act["burn_n"]), 0)
			ev.append({"k": "burn", "s": s, "n": int(act["burn_n"])})
			_mark(m, ev)
			_check_kos(m, rng, ev)
			if m["over"]:
				return
		if bool(side["active"]["stun"]):
			side["active"]["stun"] = false
			ev.append({"k": "stunned", "s": s, "id": side["active"]["id"]})
			if int(side["active"]["latch"]) > 0:
				side["active"]["latch"] = int(side["active"]["latch"]) - 1
			m["turn"] = 1 - s
			m["n"] = int(m["n"]) + 1
			continue
		return


## Knocked-out monsters leave: the other side scores; an active is replaced from the bench (the
## best fit against their active), the bench refilled from the deck.
static func _check_kos(m: Dictionary, rng: RandomNumberGenerator, ev: Array) -> void:
	for s in 2:
		var side: Dictionary = m["sides"][s]
		var other: Dictionary = m["sides"][1 - s]
		var keep: Array = []
		for b in side["bench"]:
			if int(b["hp"]) <= 0:
				other["ko"] = int(other["ko"]) + 1
				ev.append({"k": "ko", "s": s, "id": b["id"], "bench": true})
			else:
				keep.append(b)
		side["bench"] = keep
		if int(side["active"]["hp"]) <= 0 and not side["active"].get("gone", false):
			other["ko"] = int(other["ko"]) + 1
			ev.append({"k": "ko", "s": s, "id": side["active"]["id"]})
			side["active"]["gone"] = true
		while (side["bench"] as Array).size() < 2 and not (side["deck"] as Array).is_empty():
			var id: String = side["deck"].pop_front()
			side["bench"].append(_mon(id))
			ev.append({"k": "draw", "s": s, "id": id})
	for s in 2:  # (after both sides' KOs: a promotion picks against their new active)
		var side: Dictionary = m["sides"][s]
		if side["active"].get("gone", false) and not (side["bench"] as Array).is_empty():
			var b := best_bench(m, s)
			side["active"] = side["bench"][b]
			side["bench"].remove_at(b)
			if not (side["deck"] as Array).is_empty():
				var id: String = side["deck"].pop_front()
				side["bench"].append(_mon(id))
				ev.append({"k": "draw", "s": s, "id": id})
			ev.append({"k": "send", "s": s, "id": side["active"]["id"]})
	for s in 2:
		var side: Dictionary = m["sides"][s]
		var empty: bool = side["active"].get("gone", false) and (side["bench"] as Array).is_empty()
		if int(m["sides"][1 - s]["ko"]) >= KO_TO_WIN or empty:
			m["over"] = true
			m["winner"] = 1 - s
			m["why"] = "ko" if not empty else "empty"
			ev.append({"k": "win", "s": 1 - s})
			return


## The bench monster that fares best against their active (not weak to it, more HP).
static func best_bench(m: Dictionary, s: int) -> int:
	var side: Dictionary = m["sides"][s]
	var foe := card(m["sides"][1 - s]["active"]["id"])
	var best := 0
	var best_v := -INF
	for b in (side["bench"] as Array).size():
		var mon: Dictionary = side["bench"][b]
		var c := card(mon["id"])
		var v := float(mon["hp"])
		if String(c["weakness"]) == String(foe.get("element", "")):
			v -= 80.0
		if String(c["element"]) == String(foe.get("weakness", "")):
			v += 60.0
		if v > best_v:
			best_v = v
			best = b
	return best


static func _end_on_hp(m: Dictionary, ev: Array) -> void:
	var hp := [0, 0]
	for s in 2:
		var side: Dictionary = m["sides"][s]
		for mon in [side["active"]] + side["bench"]:
			if not mon.get("gone", false):
				hp[s] += int(mon["hp"])
	m["over"] = true
	m["winner"] = 0 if hp[0] >= hp[1] else 1
	m["why"] = "time"
	ev.append({"k": "say", "s": m["winner"], "text": "Lights out! Most HP left on the table wins."})
	ev.append({"k": "win", "s": m["winner"]})


## Forfeit (left the table, walked off to a sortie): the other side wins.
static func forfeit(m: Dictionary, s: int) -> Array:
	if m["over"]:
		return []
	m["over"] = true
	m["winner"] = 1 - s
	m["why"] = "forfeit"
	m["seq"] = int(m["seq"]) + 1
	return [{"k": "say", "s": s, "text": "%s folds." % m["sides"][s]["name"]}, {"k": "win", "s": 1 - s, "v": view(m)}]


# --- the bot ---

## A simple heuristic: take a knock-out, hit weak spots, swap off a bad matchup, heal when low,
## set up charges; a little randomness so it isn't a machine.
static func bot_choice(m: Dictionary, s: int, rng: RandomNumberGenerator) -> Dictionary:
	var opts := legal(m, s)
	var best: Dictionary = opts[0]
	var best_v := -INF
	for o in opts:
		var v := _value(m, s, o) + rng.randf_range(-12.0, 12.0)
		if v > best_v:
			best_v = v
			best = o
	return best


static func _value(m: Dictionary, s: int, o: Dictionary) -> float:
	var me: Dictionary = m["sides"][s]
	var them: Dictionary = m["sides"][1 - s]
	var a_mon: Dictionary = me["active"]
	var d_mon: Dictionary = them["active"]
	var ac := card(a_mon["id"])
	var dc := card(d_mon["id"])
	var threat := _max_hit(dc, a_mon, ac)  # what their active can do to mine
	match String(o["t"]):
		"swap":
			var b: Dictionary = me["bench"][int(o["b"])]
			var bc := card(b["id"])
			var v := -25.0
			if String(dc["element"]) == String(ac["weakness"]):
				v += 45.0  # I'm weak to them: get out
			if String(dc["element"]) == String(bc["weakness"]):
				v -= 60.0
			if String(bc["element"]) == String(dc["weakness"]):
				v += 35.0
			if threat >= int(a_mon["hp"]) and int(b["hp"]) > threat:
				v += 30.0
			v += (float(b["hp"]) - float(a_mon["hp"])) * 0.1
			if String(me.get("last", "")) == "swap":
				v -= 50.0  # (no swapping back and forth all night)
			return v
		"atk":
			var atk: Array = ac["attacks"][int(o["i"])]
			var fx := attack_fx(atk)
			var dmg := float(atk[1])
			if dmg > 0:
				if fx.get("swarm", false):
					var n := 0
					for mon in [me["active"]] + me["bench"]:
						if String(card(mon["id"])["element"]) == "BETA":
							n += 1
					dmg *= n
				dmg += me["boost"]
				if String(ac["element"]) == String(dc["weakness"]):
					dmg *= 2.0
				dmg -= float(a_mon["weaken"])
				if bool(d_mon["dodge"]):
					dmg = 0.0
				else:
					dmg -= float(d_mon["guard"])
				if bool(a_mon["blind"]):
					dmg *= 0.0 if String(ac["element"]) == "LASER" else 0.5
			dmg = maxf(dmg, 0.0)
			var v := minf(dmg, float(d_mon["hp"]))
			if dmg <= 0.0:
				v -= 20.0 * int(me.get("idle", 0))  # (set-up moves in a row get less and less tempting: no stand-offs)
			if dmg >= float(d_mon["hp"]):
				v += 70.0
			if fx.has("heal"):
				var missing := float(int(a_mon["max"]) - int(a_mon["hp"]))
				v += minf(float(fx["heal"]), missing) * (1.0 if int(a_mon["hp"]) < threat * 1.5 else 0.4)
			if fx.get("charge", false) and not bool(a_mon["charged"]):
				v += 45.0 if int(a_mon["hp"]) > threat else 5.0
			if fx.has("boost"):
				v += float(mini(int(fx["boost"]), BOOST_CAP - int(me["boost"]))) * (0.7 if int(a_mon["hp"]) > threat else 0.2)  # (nothing for a boost already at the cap)
			if (fx.get("dodge", false) and int(a_mon.get("dodge_cd", 0)) <= 0) or fx.has("guard"):
				v += maxf(minf(float(threat), float(fx.get("guard", threat))) - float(a_mon["guard"]), 0.0) * 0.5
			if fx.has("stun"):
				v += float(fx["stun"]) * 45.0
			if fx.has("weaken"):
				v += float(fx["weaken"]) * 0.6
			if fx.get("blind", false):
				v += 35.0 if String(dc["element"]) == "LASER" else 15.0
			if fx.has("burn"):
				v += float(fx["burn"]) * 1.5
			if fx.has("splash"):
				v += float(fx["splash"]) * (them["bench"] as Array).size() * 0.8
			if fx.has("recoil"):
				v -= float(fx["recoil"]) * (2.0 if int(a_mon["hp"]) <= int(fx["recoil"]) else 0.5)
			if fx.get("self_ko", false):
				v -= 60.0 if dmg < float(d_mon["hp"]) else 20.0
			if fx.get("latch", false):
				v += 8.0
			return v
	return -50.0


static func _max_hit(ac: Dictionary, target: Dictionary, tc: Dictionary) -> int:
	var best := 0
	for a in ac.get("attacks", []):
		var d := int(a[1])
		if String(ac["element"]) == String(tc.get("weakness", "")):
			d *= 2
		best = maxi(best, d)
	return best
