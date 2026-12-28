class_name LoungeBetaBash
extends RefCounted
## BETA-BASH at the BETA-BASH table (the rules: scripts/beta_bash.gd; the table: scripts/beta_bash_table.gd).
##
## Sit at the BETA-BASH table and press E: the BETA-BASH menu. PLAY: a pilot sitting at the table (Kagari
## if she's there, else whoever is nearest; the duty mechanic if nobody is) deals in as a bot. Online,
## CHALLENGE another pilot seated at the table: they get the invite (a chat line; E at the table to
## accept). Also: YOUR DECK (pick 10-15 of the cards you own, or auto-build) and the CARD BINDER.
##
## NET (lounge messages, NET_PROTOCOL 21): the challenger's machine runs the match (host-authoritative:
## BetaBash.apply only runs there). bb_ch (invite) -> bb_yes {deck} / bb_no; the host sends bb_start
## and after every move bb_st {seq, state, ev}; the guest sends bb_act {seq, a} on its turn (a stale
## seq is ignored and answered with the state). Reliable channel, sequence-numbered, idempotent:
## latency only slows the turns down. bb_sync re-asks for the state after a quiet spell; a turn left
## idle for TURN_IDLE seconds is played by the bot; bb_quit folds (closing the table, leaving the
## lounge for a sortie, or the scene ending). A pilot leaving the lobby ends it (no result).
##
## Missions come first: when a sortie is primed a game against the bot is PAUSED (the table closes;
## sit down again to resume); a game against a pilot carries on, with a warning on the table, and
## ends cleanly (a fold) if either of you leaves for the sortie.
## Wins and losses go on the account (BetaBash.add_result): vs pilots and vs the bot apart.

const TURN_IDLE := 45.0
const SYNC_AFTER := 8.0
const BOT_THINK := 0.9
const MECHANIC := "PVT. MORI (duty mechanic)"
const QUIPS := {
	"x2": ["Ha! Right in the weak spot!", "That's what the manual says to do.", "Weakness chart, pilot. Read it."],
	"ko_them": ["Down it goes.", "Next!", "Scratch one."],
	"ko_me": ["Hey! I liked that one.", "...Okay, that one hurt.", "Lucky draw."],
	"win": ["Good game. Coffee's on you.", "Better luck next sortie.", "Told you I was good at this."],
	"lose": ["Rematch. Later. After coffee.", "You've been practising.", "Fine. FINE. Good game."],
}

var L  # the lounge
var mode := ""  # "" | "bot" | "host" (I run a match vs a pilot) | "guest" (a pilot runs it)
var game: Dictionary = {}
var my_side := 0
var opp_slot := -1
var opp_name := ""
var mid := ""  # the match's id (net)
var table: BetaBashTable
var invite := {}  # an incoming challenge: {slot, name, at}
var pending := {}  # my outgoing challenge: {slot, at}
var paused := false  # a bot game put away (sortie primed / table closed)
var _bot_t := 0.0
var _idle_t := 0.0
var _quiet_t := 0.0
var _recorded := false
var _primed_seen := false
var _rng := RandomNumberGenerator.new()
var _npc: Dictionary = {}  # the roster NPC dealt in as the bot (LoungeRoster npcs entry)


func _init(lounge) -> void:
	L = lounge
	_rng.randomize()
	L.tree_exiting.connect(_on_exit)


# --- the menu ---

func open_menu() -> void:
	var p: Control = L._panel("BETA-BASH  /  ベータバッシュ", true)
	p.position = Vector2(400, 60)
	var box: VBoxContainer = p.get_meta("box")
	var r := BetaBash.record()
	box.add_child(L._label("Record:  %d W - %d L vs pilots     %d W - %d L vs the bot" % [int(r.get("w", 0)), int(r.get("l", 0)), int(r.get("bot_w", 0)), int(r.get("bot_l", 0))], 14, Color(0.8, 0.9, 1.0)))
	if not invite.is_empty():
		box.add_child(L._button("ACCEPT %s's CHALLENGE" % invite["name"], accept))
		box.add_child(L._button("Decline", decline))
	if paused and mode == "bot" and not game.is_empty():
		box.add_child(L._button("RESUME vs %s" % opp_name, resume))
	box.add_child(L._button("PLAY vs %s" % _bot_name(), start_bot))
	for s in table_pilots():
		box.add_child(L._button("CHALLENGE %s" % L.others[s]["data"].get("name", "?"), challenge.bind(s)))
	if not pending.is_empty():
		box.add_child(L._label("Waiting for %s to accept..." % _slot_name(int(pending["slot"])), 13, Color(1, 0.8, 0.4)))
	box.add_child(L._button("YOUR DECK  (%d cards)" % BetaBash.my_deck().size(), open_deck))
	box.add_child(L._button("CARD BINDER  (%d / %d owned)" % [BetaBash.owned_ids().size(), BetaBash.cards().size()], L._open_cards))
	box.add_child(L._button("CLOSE", L._close_panel))
	var help: Label = L._label("Knock out 3 to win. Each turn: attack (1, 2) or swap (3, 4).\nAn attack of the target's WEAKNESS element does double damage.", 12, Color(0.6, 0.75, 0.85))
	box.add_child(help)


## Humans seated at the BETA-BASH table (the lobby's card table, H3c seats 9-11: LobbyLayout.SEAT_CARDS), in the lounge with me.
func table_pilots() -> Array:
	var out: Array = []
	for s in L.others:
		var o: Dictionary = L.others[s]
		if o["area"] == "lounge" and int(o["sitting"]) in LobbyLayout.SEAT_CARDS and Net.roster.has(s):
			out.append(s)
	return out


func _slot_name(s: int) -> String:
	if L.others.has(s):
		return String(L.others[s]["data"].get("name", "?"))
	return String(Net.roster.get(s, {}).get("name", "?"))


# --- the deck ---

var _deck_sel: Array = []


func open_deck() -> void:
	_deck_sel = BetaBash.my_deck()
	var p: Control = L._panel("YOUR BETA-BASH DECK", true)
	p.position = Vector2(140, 30)
	var box: VBoxContainer = p.get_meta("box")
	var count: Label = L._label("", 15, Color(1, 0.8, 0.4))
	box.add_child(count)
	var grid := GridContainer.new()
	grid.columns = 5
	box.add_child(grid)
	var buttons := {}
	var refresh := func():
		count.text = "%d cards (10-15).  Click to add / remove." % _deck_sel.size()
		for id in buttons:
			(buttons[id] as Button).button_pressed = id in _deck_sel
	for id in BetaBash.owned_ids():
		var c := BetaBash.card(id)
		var b: Button = L._button("%s  %s" % [c["name"], "*".repeat(int(c.get("rarity", 1)))], func(): pass)
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 13)
		b.custom_minimum_size = Vector2(186, 30)
		b.add_theme_color_override("font_color", Color.html(String(BetaBash.elements().get(c["element"], "#cccccc"))).lightened(0.35))
		b.toggled.connect(func(on: bool):
			if on and not (id in _deck_sel) and _deck_sel.size() < BetaBash.DECK_MAX:
				_deck_sel.append(id)
			elif not on:
				_deck_sel.erase(id)
			refresh.call())
		buttons[id] = b
		grid.add_child(b)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(L._button("AUTO-BUILD", func():
		_deck_sel = BetaBash.auto_deck(BetaBash.owned_ids(), _rng)
		refresh.call()))
	row.add_child(L._button("SAVE", func():
		if _deck_sel.size() >= BetaBash.DECK_MIN:
			BetaBash.save_deck(_deck_sel)
			open_menu()))
	row.add_child(L._button("BACK", open_menu))
	refresh.call()


# --- solo: the bot ---

func _bot_npc() -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for n in L.roster_npcs.npcs:  # (whoever's at the card table first, then the nearest; Kagari likes a game)
		if not is_instance_valid(n["spr"]):
			continue
		var d: float = L.pos.distance_to((n["spr"] as Node2D).position) - (500.0 if n["member"].get("zero", "") == "kagari" else 0.0) - (1000.0 if int(n["seat"]) in LobbyLayout.SEAT_CARDS else 0.0)
		if d < best_d:
			best_d = d
			best = n
	return best


func _bot_name() -> String:
	var n := _bot_npc()
	return PilotGen.display(n["member"]) if not n.is_empty() else MECHANIC


func start_bot() -> void:
	_npc = _bot_npc()
	opp_name = _bot_name()
	var deck: Array = []
	for c in BetaBash.cards():
		if String(c["unlock"]) == "starter":
			deck.append(String(c["id"]))
	var extra: Array = BetaBash.reward_cards("D") + BetaBash.reward_cards("C")
	for i in 3:
		deck.append(String(extra[_rng.randi() % extra.size()]["id"]))
	mode = "bot"
	my_side = 0
	opp_slot = -1
	paused = false
	_recorded = false
	game = BetaBash.new_match([{"name": _me_name(), "deck": BetaBash.my_deck()}, {"name": opp_name, "deck": deck}], _rng.randi())
	_open_table()
	if not _npc.is_empty():
		L.roster_npcs._say(_npc, ["Deal me in.", "You're on, pilot.", "Loser buys the COFEFE."][_rng.randi() % 3])
	_quip_line("%s sits down across from you and deals." % opp_name)


func resume() -> void:
	if game.is_empty():
		return
	paused = false
	_open_table()


func _me_name() -> String:
	return String(Pilots.me.get("callsign", "")) if String(Pilots.me.get("callsign", "")) != "" else String(Pilots.me.get("name", "YOU"))


# --- the table ---

func _open_table() -> void:
	L._close_panel()
	table = BetaBashTable.new()
	table.setup(my_side, [game["sides"][0]["name"], game["sides"][1]["name"]], BetaBash.view(game))
	table.set_meta("closable", true)
	table.set_meta("beta_bash", true)
	L.ui.add_child(table)
	L.panel = table
	table.act.connect(_my_act)
	table.fold.connect(func(): L._close_panel())
	table.tree_exiting.connect(_table_gone.bind(table))
	_idle_t = 0.0
	_quiet_t = 0.0
	_bot_t = BOT_THINK
	_primed_seen = L.primed
	table.play([], _my_legal(), _wait_text())


func _my_legal() -> Array:
	if game.is_empty() or game["over"]:
		return []
	return BetaBash.legal(game, my_side)


func _wait_text() -> String:
	if game.is_empty() or game["over"]:
		return ""
	return "%s is thinking..." % game["sides"][1 - my_side]["name"]


func _table_gone(t: BetaBashTable) -> void:
	if t != table:
		return
	table = null
	if game.is_empty():
		return
	if game["over"]:
		_clear()
	elif mode == "bot":
		paused = true  # (sit down again: RESUME)
	elif mode == "host":
		var ev := BetaBash.forfeit(game, my_side)
		_send_state(ev)
		_finish()
	elif mode == "guest":
		Net.send_lounge("bb_quit", {"m": mid}, opp_slot)
		_record(false)
		_clear()


func _clear() -> void:
	mode = ""
	game = {}
	mid = ""
	opp_slot = -1
	paused = false


func _my_act(a: Dictionary) -> void:
	if game.is_empty() or game["over"]:
		return
	if mode == "guest":
		Net.send_lounge("bb_act", {"m": mid, "seq": int(game["seq"]), "a": a}, opp_slot)
		_quiet_t = 0.0
		if table:
			table.play([], [], "sending...")
		return
	_apply(my_side, a)


## (bot / host) A side moves: the rules run here; the table shows it; a guest is sent it.
func _apply(side: int, a: Dictionary) -> void:
	var ev := BetaBash.apply(game, side, a)
	if ev.is_empty():
		return
	_idle_t = 0.0
	_bot_t = BOT_THINK
	if table:
		table.play(ev, _my_legal(), _wait_text())
	if mode == "host":
		_send_state(ev)
	if mode == "bot":
		_bot_quips(ev)
	if game["over"]:
		_finish()


func _bot_quips(ev: Array) -> void:
	for e in ev:
		var k := String(e["k"])
		var s := int(e.get("s", 0))
		if k == "atk" and s != my_side and e.get("x2", false) and _rng.randf() < 0.6:
			_quip("x2")
		elif k == "ko" and _rng.randf() < 0.5:
			_quip("ko_them" if s == my_side else "ko_me")
		elif k == "win":
			_quip("lose" if s == my_side else "win")


func _quip(kind: String) -> void:
	var list: Array = QUIPS[kind]
	var line := String(list[_rng.randi() % list.size()])
	if table:
		table.say("%s: \"%s\"" % [opp_name, line])
	if not _npc.is_empty() and is_instance_valid(_npc.get("spr")):
		L.roster_npcs._say(_npc, line)


func _finish() -> void:
	if game.is_empty() or _recorded:
		return
	var won := int(game["winner"]) == my_side
	_record(won)
	pending = {}


func _record(won: bool) -> void:
	if _recorded:
		return
	_recorded = true
	BetaBash.add_result(won, mode == "bot")
	_last_seq = int(game.get("seq", -1))
	_last_n = int(game.get("n", -1))
	_last_winner = String(game["sides"][int(game["winner"])]["name"]) if int(game.get("winner", -1)) >= 0 else "-"
	print("BB RESULT %s: %s vs %s, %s in %d turns (%s)" % [mode, _me_name(), opp_name, "WON" if won else "LOST", int(game.get("n", 0)), game.get("why", "")])


# --- every frame (the lounge's _process) ---

func update(dt: float) -> void:
	if not pending.is_empty() and Time.get_ticks_msec() - int(pending["at"]) > 30000:
		_quip_line("%s didn't answer the BETA-BASH challenge." % _slot_name(int(pending["slot"])))
		pending = {}
	if not invite.is_empty() and Time.get_ticks_msec() - int(invite["at"]) > 30000:
		invite = {}
	if game.is_empty():
		return
	# Missions first: a primed sortie puts a bot game away; a pilot game gets a warning.
	var primed: bool = L.primed or _test_primed
	if primed and not _primed_seen:
		_primed_seen = true
		if mode == "bot" and table and not game["over"]:
			L._close_panel()
			_quip_line("Sortie primed: BETA-BASH paused. Sit back down at the BETA-BASH table to resume.")
			return
		elif table:
			table.say("A sortie is primed! Finish up or FOLD to report to the briefing room.")
	elif not primed:
		_primed_seen = false
	if mode in ["host", "guest"] and not Net.roster.has(opp_slot):
		if table:
			table.say("%s left the lobby. No result." % opp_name)
		game["over"] = true
		_recorded = true
		_clear()
		return
	if game["over"] or (table == null and mode == "bot"):
		return
	var turn := int(game["turn"])
	if mode == "bot" and turn != my_side and table and not table.busy():
		_bot_t -= dt
		if _bot_t <= 0.0:
			_apply(turn, BetaBash.bot_choice(game, turn, _rng))
	elif mode == "host":
		_idle_t += dt
		if _idle_t > TURN_IDLE + (0.0 if table == null or not table.busy() else 5.0):
			var who := String(game["sides"][turn]["name"])
			if table:
				table.say("%s's time is up: autopilot plays." % who)
			_apply(turn, BetaBash.bot_choice(game, turn, _rng))
	elif mode == "guest":
		_quiet_t += dt
		if _quiet_t > SYNC_AFTER:
			_quiet_t = 0.0
			Net.send_lounge("bb_sync", {"m": mid}, opp_slot)


func _on_exit() -> void:
	if mode == "host" and not game.is_empty() and not game["over"]:
		_send_state(BetaBash.forfeit(game, my_side))
	elif mode == "guest" and not game.is_empty() and not game["over"]:
		Net.send_lounge("bb_quit", {"m": mid}, opp_slot)


func _quip_line(text: String) -> void:
	L._chat_lines.append([text, Time.get_ticks_msec()])
	while L._chat_lines.size() > 6:
		L._chat_lines.pop_front()
	L.chat_log.text = "\n".join(L._chat_lines.map(func(l): return l[0]))
	L.chat_log.modulate.a = 1.0


## The E prompt at the BETA-BASH table.
func prompt_text() -> String:
	if not invite.is_empty():
		return "E  BETA-BASH: accept %s's challenge     WASD  stand up" % invite["name"]
	if paused and not game.is_empty():
		return "E  BETA-BASH (resume vs %s), cards, deck     WASD  stand up" % opp_name
	return "E  BETA-BASH: play, challenge, cards     WASD  stand up"


# --- net ---

func challenge(slot: int) -> void:
	if mode in ["host", "guest"] or not Net.online():
		return
	pending = {"slot": slot, "at": Time.get_ticks_msec()}
	Net.send_lounge("bb_ch", {"name": _me_name()}, slot)
	_quip_line("You challenge %s to BETA-BASH." % _slot_name(slot))
	if L.panel != null and not (L.panel is BetaBashTable):
		open_menu()


func accept() -> void:
	if invite.is_empty():
		return
	Net.send_lounge("bb_yes", {"deck": BetaBash.my_deck(), "name": _me_name()}, int(invite["slot"]))
	_quip_line("You accept %s's challenge. Dealing..." % invite["name"])
	invite = {}
	L._close_panel()


func decline() -> void:
	if not invite.is_empty():
		Net.send_lounge("bb_no", {}, int(invite["slot"]))
	invite = {}
	open_menu()


func _send_state(ev: Array) -> void:
	if mode == "host" and opp_slot > 0:
		Net.send_lounge("bb_st", {"m": mid, "state": game, "ev": ev}, opp_slot)


## The lounge's _on_msg for kinds "bb_*".
func on_msg(slot: int, kind: String, data: Dictionary) -> void:
	match kind:
		"bb_ch":
			if mode in ["host", "guest"]:
				Net.send_lounge("bb_no", {"busy": true}, slot)
				return
			invite = {"slot": slot, "name": String(data.get("name", _slot_name(slot))).substr(0, 20), "at": Time.get_ticks_msec()}
			_quip_line("%s challenges you to BETA-BASH! Sit at the BETA-BASH table and press E." % invite["name"])
		"bb_no":
			if not pending.is_empty() and int(pending["slot"]) == slot:
				_quip_line("%s %s." % [_slot_name(slot), "is busy at another game" if data.get("busy", false) else "declines the BETA-BASH challenge"])
				pending = {}
		"bb_yes":
			if pending.is_empty() or int(pending["slot"]) != slot or mode in ["host", "guest"]:
				Net.send_lounge("bb_no", {"busy": true}, slot)
				return
			pending = {}
			if mode == "bot" and not game.is_empty():
				paused = false  # (a paused bot game is dropped for the real thing)
			opp_slot = slot
			opp_name = String(data.get("name", _slot_name(slot))).substr(0, 20)
			mode = "host"
			my_side = 0
			_recorded = false
			mid = "%d-%d" % [Net.my_slot, Time.get_ticks_msec()]
			game = BetaBash.new_match([{"name": _me_name(), "deck": BetaBash.my_deck()}, {"name": opp_name, "deck": BetaBash.clean_deck(data.get("deck", []))}], _rng.randi())
			Net.send_lounge("bb_start", {"m": mid, "state": game}, slot)
			_open_table()
		"bb_start":
			if mode in ["host", "guest"]:
				return
			mode = "guest"
			my_side = 1
			opp_slot = slot
			mid = String(data.get("m", ""))
			game = data.get("state", {})
			opp_name = String(game["sides"][0]["name"])
			_recorded = false
			paused = false
			_open_table()
		"bb_st":
			if mode != "guest" or slot != opp_slot or String(data.get("m", "")) != mid:
				return
			var st: Dictionary = data.get("state", {})
			_quiet_t = 0.0
			if int(st.get("seq", -1)) < int(game.get("seq", 0)) or (int(st.get("seq", -1)) == int(game.get("seq", 0)) and (data.get("ev", []) as Array).size() > 0):
				return  # (stale or a repeat)
			game = st
			if table:
				if (data.get("ev", []) as Array).is_empty():
					table.snap(BetaBash.view(game))  # (a resync: straight to where we are)
				table.play(data.get("ev", []), _my_legal(), _wait_text())
			if game["over"]:
				_finish()
		"bb_act":
			if mode != "host" or slot != opp_slot or String(data.get("m", "")) != mid or game["over"]:
				return
			var a = data.get("a", {})
			if int(data.get("seq", -1)) != int(game["seq"]) or not (a is Dictionary) or int(game["turn"]) != 1 - my_side \
					or not BetaBash.is_legal(game, 1 - my_side, a):
				_send_state([])  # (out of step: here's where we are)
				return
			_apply(1 - my_side, a)
		"bb_sync":
			if mode == "host" and slot == opp_slot and String(data.get("m", "")) == mid:
				_send_state([])
		"bb_quit":
			if String(data.get("m", "")) != mid or slot != opp_slot:
				return
			if mode == "host" and not game["over"]:
				var ev := BetaBash.forfeit(game, 1 - my_side)
				if table:
					table.play(ev, [], "")
				_finish()
			elif mode == "guest" and not game["over"]:
				game["over"] = true
				game["winner"] = my_side
				if table:
					table.play([{"k": "say", "s": 0, "text": "%s folds." % opp_name}, {"k": "win", "s": my_side}], [], "")
				_finish()


# --- tests ---

## -- --lounge-test-bb=sim:<dir> --bb-sim=N: N bot-vs-bot games straight through the rules
## (half with the starter decks, half with random decks from all cards): winner, turns, errors.
static func sim(n: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var errors := 0
	var turns_total := 0
	var wins := [0, 0]
	var used := {}
	var all_ids: Array = BetaBash.cards().map(func(c): return String(c["id"]))
	var starters: Array = BetaBash.cards().filter(func(c): return c["unlock"] == "starter").map(func(c): return String(c["id"]))
	for g in n:
		var decks := []
		for s in 2:
			if g % 2 == 0:
				decks.append(starters.duplicate())
			else:
				var pool := all_ids.duplicate()
				pool.shuffle()
				decks.append(pool.slice(0, 10 + rng.randi() % 6))  # (any cards at all: every attack gets a go)
		var m := BetaBash.new_match([{"name": "BOT-A", "deck": decks[0]}, {"name": "BOT-B", "deck": decks[1]}], rng.randi())
		var guard := 0
		var err := ""
		while not m["over"] and guard < 400:
			guard += 1
			var s := int(m["turn"])
			var a := BetaBash.bot_choice(m, s, rng)
			if a["t"] == "atk":
				var mon: Dictionary = m["sides"][s]["active"]
				used["%s/%d" % [mon["id"], int(a["i"])]] = true
			var ev := BetaBash.apply(m, s, a)
			if ev.is_empty():
				err = "illegal bot move %s" % a
				break
			for side in m["sides"]:
				for mon in [side["active"]] + side["bench"]:
					if int(mon["hp"]) < 0 or int(mon["hp"]) > int(mon["max"]):
						err = "hp out of range %s" % mon
			if int(m["sides"][0]["ko"]) > 3 + 2 or int(m["sides"][1]["ko"]) > 3 + 2:
				err = "ko count %d/%d" % [m["sides"][0]["ko"], m["sides"][1]["ko"]]
			if err != "":
				break
			# (a net round trip: the state must survive the wire's Variant encoding)
			if g < 4:
				m = bytes_to_var(var_to_bytes(m))
		if not m["over"] and err == "":
			err = "never ended"
		if err != "":
			errors += 1
		else:
			wins[int(m["winner"])] += 1
			turns_total += int(m["n"])
		print("BB SIM game %d: winner=%s turns=%d why=%s ko=%d-%d%s" % [g, m["sides"][int(m["winner"])]["name"] if int(m["winner"]) >= 0 else "-", int(m["n"]), m["why"], int(m["sides"][0]["ko"]), int(m["sides"][1]["ko"]), "  ERROR: " + err if err != "" else ""])
	var never: Array = []
	for c in BetaBash.cards():
		for i in 2:
			if not used.has("%s/%d" % [c["id"], i]):
				never.append("%s/%s" % [c["name"], c["attacks"][i][0]])
	print("BB SIM attacks never used by the bot: %s" % (", ".join(never) if not never.is_empty() else "none"))
	print("BB SIM RESULT: %s  games=%d errors=%d avg_turns=%.1f wins A/B=%d/%d" % ["PASS" if errors == 0 else "FAIL", n, errors, turns_total / maxf(n - errors, 1), wins[0], wins[1]])
	return errors == 0


## The lounge test steps (-- --lounge-test-bb=<role>:<dir>, test saves): role
##   sim     --bb-sim=N bot-vs-bot games through the rules (sim above)
##   solo    sit at the BETA-BASH table, the menu, the deck, a holo card, a game vs the bot played through
##           the table's own buttons; a sortie primed mid-game pauses it; resumed and finished
##   host / client (tools/beta_bash_test.sh: two processes, port 7797): both sit at the table, the
##           host challenges, the client accepts, a whole game over the net with scripted moves
var _test_primed := false
var _t_menu := false  # (solo test: E at the BETA-BASH table opened the BETA-BASH menu)
var _done := false


## The tests' card-table seat k (1: the solo / host player's, 2: the client's): the lobby build's card table, or on the
## original hub's mess table (2 x 2 x 2 x 2) the south row's east chair and the east side's south chair (never Zero wing's or the roster's).
static func test_seat(k: int) -> int:
	if LobbyLayout.is_hub():
		return 7 if k <= 1 else 5
	return LobbyLayout.SEAT_CARDS[k]


func test_steps(role: String) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var play_until := func(secs: float, label: String, done: Callable):
		var steps := int(secs / 0.25)
		for k in steps:
			at.call(0.25, func():
				if _done:
					return
				if k % 40 == 0:
					print("BB %s t=%ds: mode=%s seq=%s over=%s" % [label, k / 4, mode, game.get("seq", "-"), game.get("over", "-")])
				if role == "client" and not invite.is_empty() and mode == "":
					print("BB CLIENT accepting ", invite)
					accept()
				_autoplay()
				if done.is_valid() and _recorded and (table == null or not table.busy()):
					_done = true
					done.call())
		if done.is_valid():
			at.call(0.25, func():
				if not _done:
					_done = true
					print("BB %s: timed out" % label)
					done.call())
	match role:
		"sim":
			at.call(0.2, func():
				var n := 200
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--bb-sim="):
						n = int(a.substr(9))
				sim(n)
				L.get_tree().quit())
		"solo":
			at.call(0.5, func():
				Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
				L._close_panel(); L._enter()
				L.pos = L.MAPS["lounge"]["seats"][test_seat(1)][2]; L.me.position = L.pos)
			at.call(1.0, func(): L._test_e("table seat"); print("BB sitting=", L.sitting))
			at.call(0.5, func(): L._test_e("beta-bash menu"); _t_menu = L.sitting >= 0 and L.panel != null and L.panel.get_child_count() > 0; L._shot("bb_menu"); print("BB menu open=%s owned=%d deck=%s" % [L.panel != null, BetaBash.owned_ids().size(), BetaBash.my_deck()]))
			at.call(0.3, func(): open_deck(); L._shot("bb_deck"))
			at.call(0.3, func(): L._open_cards(); L._cards_flip(41); L._shot("bb_card_s"))
			at.call(0.3, func(): start_bot(); print("BB SOLO vs %s: decks %d / %d" % [opp_name, game["sides"][0]["deck"].size() + 3, game["sides"][1]["deck"].size() + 3]))
			at.call(1.5, func(): L._shot("bb_table"))
			play_until.call(6.0, "solo", Callable())
			at.call(0.1, func(): _test_primed = true)  # a sortie is primed mid-game: the bot game pauses and the table closes
			at.call(0.3, func():
				print("BB PRIMED: paused=%s table=%s  %s" % [paused, table != null, "PASS" if paused and table == null else "FAIL"])
				_test_primed = false)
			at.call(0.3, func(): L._test_e("resume menu"); resume(); print("BB RESUMED: table=", table != null))
			play_until.call(200.0, "solo", func():
				L._shot("bb_end")
				var r := BetaBash.record()
				var ok: bool = _t_menu and game["over"] and int(r.get("bot_w", 0)) + int(r.get("bot_l", 0)) == 1
				print("BB SOLO RESULT: %s  winner=%s turns=%s record=%s" % ["PASS" if ok else "FAIL", _last_winner, _last_n, r])
				L.get_tree().quit())
		"host":
			Net.port = L._test_port(7797)
			at.call(0.3, func():
				Net.host("HOSTY"); L._close_panel(); Pilots.create("HOSTY", "HOST", Chibi.default_look()); L._enter()
				L.pos = L.MAPS["lounge"]["seats"][test_seat(1)][2]; L.me.position = L.pos)
			at.call(0.5, func(): L._test_e("table seat"); print("BB HOST sitting=", L.sitting))
			at.call(5.5, func():
				var tp := table_pilots()
				print("BB HOST table pilots: %s" % [tp])
				if not tp.is_empty():
					L._test_e("menu")
					challenge(tp[0]))
			play_until.call(240.0, "host", _net_verdict.bind("host"))
		"client":
			Net.port = L._test_port(7797)
			at.call(0.3, func(): Net.join("127.0.0.1", "CLIENTO"))
			at.call(2.2, func():
				L._close_panel(); Pilots.create("CLIENTO", "CLIENT", Chibi.default_look()); L._enter()
				L.pos = L.MAPS["lounge"]["seats"][test_seat(2)][2]; L.me.position = L.pos)
			at.call(0.5, func(): L._test_e("table seat"); print("BB CLIENT sitting=", L.sitting))
			play_until.call(245.0, "client", _net_verdict.bind("client"))
	return s


## My turn on the table: press the button for the bot's pick (the same path as a key press).
func _autoplay() -> void:
	if table == null or table.busy() or table.legal.is_empty() or game.is_empty():
		return
	var a := BetaBash.bot_choice(game, my_side, _rng)
	for i in 4:
		var want := {"t": "atk", "i": i} if i < 2 else {"t": "swap", "b": i - 2}
		if String(want["t"]) == String(a["t"]) and int(want.get("i", -1)) == int(a.get("i", -1)) and int(want.get("b", -1)) == int(a.get("b", -1)):
			table.press(i)
			return


func _net_verdict(role: String) -> void:
	var r := BetaBash.record()
	var ok := int(r.get("w", 0)) + int(r.get("l", 0)) == 1 and _last_seq > 0
	print("BB NET RESULT %s: %s  winner=%s seq=%d turns=%d record=%s" % [role, "PASS" if ok else "FAIL", _last_winner, _last_seq, _last_n, r])
	L.get_tree().create_timer(3.0).timeout.connect(L.get_tree().quit)  # (the last state reaches the other side first)


var _last_seq := -1
var _last_n := -1
var _last_winner := ""


