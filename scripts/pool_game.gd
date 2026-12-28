class_name PoolGame
extends Node
## 8-BALL POOL at the rec-room table (the rules and physics: scripts/pool_rules.gd; the table view:
## scripts/pool_table.gd). A node under the lounge, made on first use (PoolGame.of).
##
## THE LOBBY'S API (scripts/lounge.gd):
##   PoolGame.open_at_table(lounge, players := [], table_pos := Vector2.INF)
##       E at the pool table: the menu (1v1 / 2v2, each seat a bot or a pilot to invite, START;
##       ACCEPT an invite; RESUME a paused game vs bots). players: the lobby slots that may be
##       invited (default: every pilot in the lobby); table_pos: where the table stands (the bots
##       are the roster pilots nearest it; default: the lounge map's "pool" point, else me).
##   PoolGame.prompt_text(lounge) -> String   the E prompt there ("E  POOL: ...")
##   PoolGame.route(lounge, slot, kind, data)  the lounge's _on_msg for kinds "pl_*"
##   PoolGame.test_steps(lounge, role) -> Array   --lounge-test-pool=<role>:<dir>
##   PoolGame.PROP: the table's prop sprite for the room (assets/lounge/pool_table.png, 256x138).
##
## Seats: 1v1 = seats 0 and 1; 2v2 = seats 0 and 2 (team A) against 1 and 3 (team B), the teams
## alternating and each team's shooters taking turns. Whoever opens the game sits in seat 0 and runs
## it (the host of the game, not of the lobby). Any other seat: a bot (a roster pilot near the table,
## with their personality's skill, power and banter; the duty mechanic if nobody's about) or a pilot.
##
## NET (lounge messages, NET_PROTOCOL 23). Host-authoritative and deterministic: the host runs the
## rules; every machine replays each shot itself from its input. pl_inv {m, seat, mode, host} ->
## pl_yes {m, name} / pl_no {m}; pl_start {m, state, seats} to each invited pilot (30 s without an
## answer: a bot takes the seat). A pilot's shot: pl_req {m, seq, shot} to the host (the shooter
## plays it at once: a prediction the host's answer confirms); the host sends everyone pl_shot {m,
## seq, seat, shot, sum}: replayed from the input, the result's checksum compared; a mismatch, a gap
## or a quiet spell asks pl_sync and the host answers pl_st {m, state} (the whole state). pl_aim
## {m, seat, a, p, sx, sy} shows the shooter's cue to the others (8 Hz, while aiming). A shot left
## idle for TURN_IDLE seconds is played by the autopilot. pl_quit: a pilot leaves the table (1v1:
## a forfeit; 2v2: their seat goes to the autopilot); pl_seat {m, seat, name} tells the others.
## Reliable, sequence-numbered and idempotent: latency only slows the shots down.
##
## Missions first: a primed sortie pauses a game against bots (the table closes; E to resume); a
## game with other pilots carries on with a warning, and leaving the lounge for the sortie folds.
## Wins and losses go on the account (Pilots.account["pool"]): against pilots and against bots apart.

const PROP := "res://assets/lounge/pool_table.png"
const TURN_IDLE := 45.0
const SYNC_AFTER := 10.0
const INVITE_WAIT := 30.0
const MECHANICS := ["PVT. MORI (duty mechanic)", "CPL. ANDO (motor pool)", "PFC. SATO (supply)"]
## Bot personalities (the roster's "pers"): aim (skill 0-1), power, banter.
const PERS := {
	"steady": {"label": "Steady", "skill": 0.8, "power": 1.0, "lines": {
		"break": ["Nice and clean.", "Let's see what we've got."], "pot": ["One down.", "As planned."],
		"miss": ["Hm. Too thin.", "Noted."], "scratch": ["...My mistake. Ball in hand."],
		"opp_foul": ["Ball in hand. Thank you.", "I'll take that."], "win": ["Good game. Same time tomorrow?"], "lose": ["Well played. Really."]}},
	"hothead": {"label": "Hothead", "skill": 0.6, "power": 1.3, "lines": {
		"break": ["BREAK! Ha!", "Scatter, you little--!"], "pot": ["IN! Did you see that?!", "Get in there!"],
		"miss": ["Oh come ON!", "That table's crooked!"], "scratch": ["WHAT? No, no, no!"],
		"opp_foul": ["Ha! Choke!", "My table now!"], "win": ["Undefeated! Who's next?!"], "lose": ["Rematch. NOW."]}},
	"joker": {"label": "Joker", "skill": 0.66, "power": 1.05, "lines": {
		"break": ["Ladies and gentlemen... the break!", "Aaand they're off!"], "pot": ["Called it. Totally called it.", "Skill. Pure skill."],
		"miss": ["I meant to do that.", "Strategic miss. You wouldn't understand."], "scratch": ["The cue ball wanted a nap."],
		"opp_foul": ["Oof. Want me to look away?", "Hey, happens to the best of us. Not me, though."], "win": ["Drinks are on you, champ!"], "lose": ["I let you win. Morale is important."]}},
	"nervous": {"label": "Rookie", "skill": 0.45, "power": 0.9, "lines": {
		"break": ["H-here goes...", "Please go in, please go in..."], "pot": ["It went in! It actually went in!", "Oh! Oh wow!"],
		"miss": ["Sorry, sorry...", "I'm still learning..."], "scratch": ["Oh no. I'm so sorry."],
		"opp_foul": ["D-do I get to move it?", "Oh! My turn?"], "win": ["I... won? I WON!"], "lose": ["Good game... you're really good."]}},
	"grim": {"label": "Veteran", "skill": 0.9, "power": 1.0, "lines": {
		"break": ["...", "Rack 'em."], "pot": ["Corner.", "Next."],
		"miss": ["Tch.", "..."], "scratch": ["Hm."],
		"opp_foul": ["Sloppy.", "Focus, pilot."], "win": ["Again tomorrow. If we're both here."], "lose": ["...Good shooting."]}},
}

var L  # the lounge
var role := ""  # "" | "host" (I run the game: bots or pilots) | "guest" (a pilot runs it)
var game: Dictionary = {}
var seats: Array = []  # [{name, kind: me / human / bot, slot, pers, npc}]
var my_seat := -1
var mid := ""
var host_slot := -1
var table: PoolTable
var paused := false
var invite := {}  # an incoming invite: {slot, name, m, seat, mode, at}
var lobby := {}  # my game forming: {mode, pending: {seat: slot}, at}
var players: Array = []
var table_pos := Vector2.INF
var fast := false  # tests: quick bots and playback
var _setup := {"mode": "1v1", "pick": [0, 0, 0, 0]}  # the menu's choices: per seat 0 = bot, k > 0 = players[k - 1]
var _bot := {}  # the bot's shot being lined up: {seat, shot, t, t0, from_a}
var _idle_t := 0.0
var _quiet_t := 0.0
var _recorded := false
var _primed_seen := false
var _pred := {}  # (guest) my own shot, played at once: {seq, sum}
var _vs_bot := false
var _rng := RandomNumberGenerator.new()
var _last_aim_sent := 0
var desyncs := 0


# --- the API ---

static func of(lounge) -> PoolGame:
	var n = lounge.get_node_or_null("PoolGame")
	if n == null:
		n = PoolGame.new()
		n.name = "PoolGame"
		n.L = lounge
		lounge.add_child(n)
	return n


static func open_at_table(lounge, who: Array = [], at := Vector2.INF) -> void:
	var p := of(lounge)
	p.players = who
	p.table_pos = at
	p.open_menu()


static func route(lounge, slot: int, kind: String, data: Dictionary) -> void:
	of(lounge).on_msg(slot, kind, data)


static func prompt_text(lounge) -> String:
	var n = lounge.get_node_or_null("PoolGame")
	return n.prompt() if n != null else "E  POOL TABLE: 8-ball, 1v1 or 2v2"


static func test_steps(lounge, test_role: String) -> Array:
	return of(lounge)._test_steps(test_role)


func _ready() -> void:
	_rng.randomize()


func prompt() -> String:
	if not invite.is_empty():
		return "E  POOL: accept %s's game" % invite["name"]
	if paused and not game.is_empty():
		return "E  POOL: resume the game"
	if not lobby.is_empty():
		return "E  POOL: waiting for the players"
	return "E  POOL TABLE: 8-ball, 1v1 or 2v2"


# --- the record ---

static func record() -> Dictionary:
	var r = Pilots.account.get("pool", {})
	return r if r is Dictionary else {}


static func add_result(won: bool, vs_bot: bool) -> void:
	var r := record().duplicate()
	var k := ("bot_" if vs_bot else "") + ("w" if won else "l")
	r[k] = int(r.get(k, 0)) + 1
	Pilots.account["pool"] = r
	Pilots.save_account()


# --- the menu ---

func open_menu() -> void:
	var p: Control = L._panel("8-BALL POOL", true)
	p.position = Vector2(390, 50)
	var box: VBoxContainer = p.get_meta("box")
	var r := record()
	box.add_child(L._label("Record:  %d W - %d L vs pilots     %d W - %d L vs bots" % [int(r.get("w", 0)), int(r.get("l", 0)), int(r.get("bot_w", 0)), int(r.get("bot_l", 0))], 14, Color(0.8, 0.9, 1.0)))
	if not invite.is_empty():
		box.add_child(L._button("ACCEPT %s's GAME  (%s)" % [invite["name"], invite["mode"]], accept))
		box.add_child(L._button("Decline", decline))
	if paused and role == "host" and not game.is_empty():
		box.add_child(L._button("RESUME THE GAME", resume))
	if not lobby.is_empty():
		var wait: Array = []
		for s in lobby["pending"]:
			wait.append(_slot_name(int(lobby["pending"][s])))
		box.add_child(L._label("Waiting for %s to come to the table..." % ", ".join(wait), 14, Color(1, 0.8, 0.4)))
		box.add_child(L._button("START NOW  (bots take the empty seats)", func(): _start_game()))
		box.add_child(L._button("CANCEL", func(): _cancel_lobby(); open_menu()))
		box.add_child(L._button("CLOSE", L._close_panel))
		return
	if role != "" and not paused and not game.is_empty() and not bool(game.get("over", false)):
		box.add_child(L._label("A game is on.", 14, Color(1, 0.8, 0.4)))
		box.add_child(L._button("CLOSE", L._close_panel))
		return
	var row := HBoxContainer.new()
	box.add_child(row)
	for m in ["1v1", "2v2"]:
		var b: Button = L._button(m.to_upper(), func(): _setup["mode"] = m; open_menu())
		b.toggle_mode = true
		b.button_pressed = _setup["mode"] == m
		row.add_child(b)
	var cands := _invitable()
	var bots := _bot_cast(4)
	var n := 2 if _setup["mode"] == "1v1" else 4
	for s in n:
		var team := "A" if s % 2 == 0 else "B"
		var line := HBoxContainer.new()
		box.add_child(line)
		line.add_child(L._label("%s  seat %d:" % [("TEAM " + team) if n == 4 else ("YOU" if s == 0 else "VS"), s + 1], 14, PoolTable.TEAM_COL[s % 2]))
		if s == 0:
			line.add_child(L._label(_me_name(), 14, Color(1, 1, 1)))
			continue
		var pick := int(_setup["pick"][s])
		if pick > cands.size():
			pick = 0
		var text := ""
		if pick == 0:
			var bc: Dictionary = bots[s - 1]
			text = "BOT: %s (%s)" % [bc["name"], PERS[bc["pers"]]["label"]]
		else:
			text = "INVITE %s" % _slot_name(int(cands[pick - 1]))
		line.add_child(L._button(text, func():
			_setup["pick"][s] = (int(_setup["pick"][s]) + 1) % (cands.size() + 1)
			open_menu()))
	box.add_child(L._button("START", _start_lobby))
	box.add_child(L._button("CLOSE", L._close_panel))
	box.add_child(L._label("Click a seat to switch a bot for a pilot in the lobby.\nMouse aims; hold the left button for power, release to shoot.\nShift: fine aim.  Wheel / W S: spin.  Pot your group, then the 8.", 12, Color(0.6, 0.75, 0.85)))


## Pilots in the lobby I could invite.
func _invitable() -> Array:
	var out: Array = []
	if not Net.online():
		return out
	var src: Array = players if not players.is_empty() else L.others.keys()
	for s in src:
		if int(s) != Net.my_slot and Net.roster.has(int(s)) and L.others.has(int(s)):
			out.append(int(s))
	return out


## The roster pilots nearest the table (distinct), then the duty mechanics.
func _bot_cast(n: int) -> Array:
	var at := table_pos
	if at == Vector2.INF:
		var m: Dictionary = L.MAPS.get(L.area, {})
		at = m["pool"] if m.has("pool") else L.pos
	var npcs: Array = []
	for npc in L.roster_npcs.npcs:
		if is_instance_valid(npc.get("spr")):
			npcs.append(npc)
	npcs.sort_custom(func(a, b): return at.distance_to((a["spr"] as Node2D).position) < at.distance_to((b["spr"] as Node2D).position))
	var out: Array = []
	for i in n:
		if i < npcs.size():
			var mem: Dictionary = npcs[i]["member"]
			var pers := String(mem.get("pers", "steady"))
			out.append({"name": PilotGen.display(mem), "pers": pers if PERS.has(pers) else "steady", "npc": npcs[i]})
		else:
			out.append({"name": MECHANICS[(i - npcs.size()) % MECHANICS.size()], "pers": ["steady", "joker", "nervous"][(i - npcs.size()) % 3], "npc": {}})
	return out


func _me_name() -> String:
	return String(Pilots.me.get("callsign", "")) if String(Pilots.me.get("callsign", "")) != "" else String(Pilots.me.get("name", "YOU"))


func _slot_name(s: int) -> String:
	if L.others.has(s):
		return String(L.others[s]["data"].get("name", "?"))
	return String(Net.roster.get(s, {}).get("name", "?"))


# --- forming a game (I host it) ---

func _start_lobby() -> void:
	var n := 2 if _setup["mode"] == "1v1" else 4
	var cands := _invitable()
	var bots := _bot_cast(4)
	seats = []
	var pending := {}
	for s in n:
		if s == 0:
			seats.append({"name": _me_name(), "kind": "me", "slot": Net.my_slot if Net.online() else 1})
			continue
		var pick := int(_setup["pick"][s])
		if pick > 0 and pick <= cands.size() and not (int(cands[pick - 1]) in pending.values()):
			var sl := int(cands[pick - 1])
			seats.append({"name": _slot_name(sl), "kind": "human", "slot": sl})
			pending[s] = sl
		else:
			var bc: Dictionary = bots[s - 1]
			seats.append({"name": bc["name"], "kind": "bot", "slot": -1, "pers": bc["pers"], "npc": bc["npc"]})
	mid = "%d-%d" % [Net.my_slot, Time.get_ticks_msec()]
	if pending.is_empty():
		_start_game()
		return
	lobby = {"mode": _setup["mode"], "pending": pending, "at": Time.get_ticks_msec()}
	for s in pending:
		Net.send_lounge("pl_inv", {"m": mid, "seat": s, "mode": _setup["mode"], "host": _me_name()}, int(pending[s]))
	_line("You invite %s to a game of pool." % ", ".join(pending.values().map(func(sl): return _slot_name(sl))))
	open_menu()


func _cancel_lobby() -> void:
	for s in lobby.get("pending", {}):
		Net.send_lounge("pl_no", {"m": mid}, int(lobby["pending"][s]))
	for s in seats.size():
		if seats[s]["kind"] == "human":
			Net.send_lounge("pl_no", {"m": mid}, int(seats[s]["slot"]))
	lobby = {}
	seats = []


## Everyone's in (or the wait's over): bots fill the seats still waiting; deal.
func _start_game() -> void:
	var bots := _bot_cast(4)
	for s in lobby.get("pending", {}):
		var bc: Dictionary = bots[int(s) - 1]
		Net.send_lounge("pl_no", {"m": mid}, int(lobby["pending"][s]))
		seats[s] = {"name": bc["name"], "kind": "bot", "slot": -1, "pers": bc["pers"], "npc": bc["npc"]}
		_line("A bot takes seat %d." % (int(s) + 1))
	lobby = {}
	role = "host"
	my_seat = 0
	host_slot = Net.my_slot
	paused = false
	_recorded = false
	_bot = {}
	var names: Array = seats.map(func(st): return String(st["name"]))
	game = PoolRules.new_game(names, _rng.randi())
	_vs_bot = _opponents_all_bots()
	for s in seats.size():
		if seats[s]["kind"] == "human":
			Net.send_lounge("pl_start", {"m": mid, "state": game, "seats": _seats_wire()}, int(seats[s]["slot"]))
	_open_table()
	var hello: Array = []
	for st in seats:
		if st["kind"] == "bot" and not (st["npc"] as Dictionary).is_empty():
			hello.append(st)
	if not hello.is_empty():
		_npc_say(hello[0], ["Rack 'em up.", "You're on, pilot.", "Loser buys the COFEFE."][_rng.randi() % 3])


func _seats_wire() -> Array:
	return seats.map(func(st): return {"name": st["name"], "slot": int(st["slot"]), "bot": st["kind"] == "bot"})


func _opponents_all_bots() -> bool:
	for s in seats.size():
		if s % 2 != my_seat % 2 and seats[s]["kind"] != "bot":
			return false
	return true


func _has_humans() -> bool:
	for st in seats:
		if st["kind"] == "human":
			return true
	return false


func accept() -> void:
	if invite.is_empty():
		return
	Net.send_lounge("pl_yes", {"m": invite["m"], "name": _me_name()}, int(invite["slot"]))
	_line("You join %s's game. Racking up..." % invite["name"])
	invite = {}
	L._close_panel()


func decline() -> void:
	if not invite.is_empty():
		Net.send_lounge("pl_no", {"m": invite["m"]}, int(invite["slot"]))
	invite = {}
	open_menu()


func resume() -> void:
	if game.is_empty():
		return
	paused = false
	_open_table()


# --- the table ---

func _open_table() -> void:
	L._close_panel()
	table = PoolTable.new()
	table.setup(seats.map(func(st): return String(st["name"])), my_seat)
	table.speed = 6.0 if fast else 1.0
	table.set_meta("closable", true)
	table.set_meta("pool", true)
	L.ui.add_child(table)
	L.panel = table
	table.shot.connect(_my_shot)
	table.aim_changed.connect(_my_aim)
	table.fold.connect(func(): L._close_panel())
	table.tree_exiting.connect(_table_gone.bind(table))
	_idle_t = 0.0
	_quiet_t = 0.0
	_primed_seen = L.primed or _test_primed
	table.show_state(game.duplicate(true), _my_turn(), _status())
	if seats.size() == 4:
		table.say("2v2: TEAM A (%s & %s) vs TEAM B (%s & %s)." % [seats[0]["name"], seats[2]["name"], seats[1]["name"], seats[3]["name"]])
	table.say("%s breaks." % seats[int(game["shooter"])]["name"] if not bool(game["broken"]) else "Back at the table.")


func _my_turn() -> bool:
	return not game.is_empty() and not bool(game["over"]) and int(game["shooter"]) == my_seat


func _status() -> String:
	if game.is_empty() or bool(game["over"]):
		return ""
	var s := int(game["shooter"])
	if s == my_seat:
		return ""
	return "%s to shoot%s..." % [seats[s]["name"], " (ball in hand)" if bool(game["bih"]) else ""]


func _table_gone(t: PoolTable) -> void:
	if t != table:
		return
	table = null
	if game.is_empty():
		return
	if bool(game["over"]):
		_clear()
	elif role == "host" and not _has_humans():
		paused = true  # (E at the table: RESUME)
		_bot = {}
	elif role == "host":
		PoolRules.forfeit(game, PoolRules.team_of(my_seat), "%s left the table" % _me_name())
		_send_state_all()
		_finish()
		_clear()
	elif role == "guest":
		Net.send_lounge("pl_quit", {"m": mid}, host_slot)
		if not _recorded:
			_recorded = true
			add_result(false, _vs_bot)
			print("POOL RESULT guest: %s LEFT the table (a loss)" % _me_name())
		_clear()


func _clear() -> void:
	role = ""
	game = {}
	mid = ""
	seats = []
	my_seat = -1
	host_slot = -1
	paused = false
	_bot = {}
	_pred = {}


## A shot from my table (the mouse, or a test through the same path).
func _my_shot(shot: Dictionary) -> void:
	if game.is_empty() or bool(game["over"]) or not _my_turn():
		return
	if role == "host":
		_host_apply(my_seat, shot)
	elif role == "guest":
		var seq0 := int(game["seq"])
		var res := PoolRules.apply_shot(game, shot)  # (played at once: the host's answer confirms it)
		if res.is_empty():
			if table:
				table.show_state(game.duplicate(true), _my_turn(), _status())
			return
		_pred = {"seq": seq0, "sum": PoolRules.checksum(game)}
		Net.send_lounge("pl_req", {"m": mid, "seq": seq0, "shot": shot}, host_slot)
		_quiet_t = 0.0
		_after_shot(res, my_seat)


func _my_aim(a: float, p: float, spot: Vector2) -> void:
	if role == "" or game.is_empty() or not Net.online():
		return
	var msg := {"m": mid, "seat": my_seat, "a": snappedf(a, 0.0001), "p": snappedf(p, 0.01), "sx": spot.x if spot != Vector2.INF else -1.0, "sy": spot.y if spot != Vector2.INF else -1.0}
	if role == "host":
		_send_humans("pl_aim", msg)
	else:
		Net.send_lounge("pl_aim", msg, host_slot)


func _send_humans(kind: String, data: Dictionary, except_slot := -1) -> void:
	for st in seats:
		if st["kind"] == "human" and int(st["slot"]) != except_slot:
			Net.send_lounge(kind, data, int(st["slot"]))


## (host) A seat shoots: the rules run, everyone's told the input, the table plays it.
func _host_apply(seat: int, shot: Dictionary) -> bool:
	if game.is_empty() or bool(game["over"]) or seat != int(game["shooter"]) or not PoolRules.is_legal_shot(game, shot):
		return false
	var seq0 := int(game["seq"])
	var res := PoolRules.apply_shot(game, shot)
	if res.is_empty():
		return false
	_send_humans("pl_shot", {"m": mid, "seq": seq0, "seat": seat, "shot": shot, "sum": PoolRules.checksum(game)})
	_after_shot(res, seat)
	return true


## Every machine after a shot (applied to `game`): the table plays it, banter, the end.
func _after_shot(res: Dictionary, seat: int) -> void:
	_idle_t = 0.0
	_bot = {}
	var v: Dictionary = res["summary"]
	if table:
		table.play(res, game.duplicate(true), _my_turn(), _status())
		var who := String(seats[seat]["name"])
		var pots: Array = (v["potted"] as Array).map(func(b): return str(b))
		if not pots.is_empty():
			table.say("%s pots %s." % [who, ", ".join(pots)])
		if v["assigned"] != "":
			var team := int(v["team"])
			table.banner("%s: %s" % [table._team_name(team), "SOLIDS" if v["assigned"] == "solid" else "STRIPES"])
		if not (v["fouls"] as Array).is_empty():
			table.say("FOUL (%s): %s. Ball in hand." % [who, ", ".join((v["fouls"] as Array).map(func(x): return Lang.t(x)))])
			if not bool(game["over"]):
				table.banner("FOUL: %s" % String(v["fouls"][0]).to_upper())
		if v["spotted8"]:
			table.say("The 8 went down on the break: spotted.")
		if bool(game["over"]):
			table.banner("%s WIN%s!" % [table._team_name(int(game["winner"])), "" if seats.size() == 4 else "S"])
			table.say("%s: %s." % [table._team_name(int(game["winner"])), game["why"]])
	_banter(v, seat)
	if bool(game["over"]):
		_finish()


func _banter(v: Dictionary, seat: int) -> void:
	if role != "host":
		return
	for s in seats.size():
		var st: Dictionary = seats[s]
		if st["kind"] != "bot":
			continue
		var mine := s == seat
		var kind := ""
		if bool(game["over"]):
			kind = "win" if int(game["winner"]) == s % 2 else "lose"
		elif mine and v["break"]:
			kind = "break"
		elif mine and v["scratch"]:
			kind = "scratch"
		elif mine and v["cont"]:
			kind = "pot" if _rng.randf() < 0.45 else ""
		elif mine:
			kind = "miss" if _rng.randf() < 0.35 else ""
		elif not (v["fouls"] as Array).is_empty() and seat % 2 != s % 2:
			kind = "opp_foul" if _rng.randf() < 0.5 else ""
		if kind == "":
			continue
		var lines: Array = PERS[st.get("pers", "steady")]["lines"][kind]
		var line := String(lines[_rng.randi() % lines.size()])
		if table:
			table.say("%s: \"%s\"" % [st["name"], line])
		_npc_say(st, line)
		if bool(game["over"]) or kind in ["break", "scratch"]:
			continue
		break  # (one voice a shot)


func _npc_say(st: Dictionary, line: String) -> void:
	var npc: Dictionary = st.get("npc", {})
	if not npc.is_empty() and is_instance_valid(npc.get("spr")) and is_instance_valid(npc.get("bubble")):
		L.roster_npcs._say(npc, line)


func _finish() -> void:
	if _recorded or game.is_empty() or my_seat < 0:
		return
	_recorded = true
	var won := int(game["winner"]) == PoolRules.team_of(my_seat)
	add_result(won, _vs_bot)
	lobby = {}
	_last = {"seq": int(game["seq"]), "n": int(game["n"]), "winner": int(game["winner"]), "why": String(game["why"]), "sum": PoolRules.checksum(game)}
	print("POOL RESULT %s: %s %s (%s, %d shots, %s) record=%s" % [role, _me_name(), "WON" if won else "LOST", "vs bots" if _vs_bot else "vs pilots", int(game["n"]), game["why"], record()])


func _send_state_all() -> void:
	if role == "host":
		_send_humans("pl_st", {"m": mid, "state": game})


# --- every frame ---

func _process(dt: float) -> void:
	if not lobby.is_empty() and Time.get_ticks_msec() - int(lobby["at"]) > INVITE_WAIT * 1000.0:
		_line("No answer from everyone: bots take the empty seats.")
		_start_game()
	if not invite.is_empty() and Time.get_ticks_msec() - int(invite["at"]) > INVITE_WAIT * 1000.0 + 5000.0:
		invite = {}
	if game.is_empty():
		return
	var primed: bool = L.primed or _test_primed
	if primed and not _primed_seen:
		_primed_seen = true
		if role == "host" and not _has_humans() and table and not bool(game["over"]):
			L._close_panel()
			_line("Sortie primed: the pool game is paused. E at the table to resume.")
			return
		elif table:
			table.say("A sortie is primed! Finish up, or LEAVE TABLE to report to the briefing room.")
	elif not primed:
		_primed_seen = false
	if role == "guest" and not Net.roster.has(host_slot):
		if table:
			table.say("%s left the lobby. No result." % seats[0]["name"])
		game["over"] = true
		_recorded = true
		_clear()
		return
	if role == "host":
		for s in seats.size():
			if seats[s]["kind"] == "human" and not Net.roster.has(int(seats[s]["slot"])):
				_seat_left(s, "%s left the lobby" % seats[s]["name"])
	if bool(game.get("over", true)) or (table == null and role == "host"):
		return
	if role == "host":
		_host_turn(dt)
	elif role == "guest":
		_quiet_t += dt
		if _quiet_t > SYNC_AFTER:
			_quiet_t = 0.0
			Net.send_lounge("pl_sync", {"m": mid}, host_slot)


func _host_turn(dt: float) -> void:
	if table and table.busy():
		return
	var s := int(game["shooter"])
	var st: Dictionary = seats[s]
	if st["kind"] == "bot":
		if _bot.is_empty():
			var pers: Dictionary = PERS[st.get("pers", "steady")]
			var think := (0.15 if fast else _rng.randf_range(1.3, 2.3))
			_bot = {"seat": s, "shot": PoolRules.bot_shot(game, float(pers["skill"]), float(pers["power"]), _rng), "t": 0.0, "t0": think, "from": _rng.randf() * TAU}
		_bot["t"] = float(_bot["t"]) + dt
		var k := clampf(float(_bot["t"]) / float(_bot["t0"]), 0.0, 1.0)
		var shot: Dictionary = _bot["shot"]
		var want := int(shot["a"]) / 10000.0
		var a := lerp_angle(float(_bot["from"]), want, minf(k * 1.6, 1.0))
		var p := clampf((k - 0.6) / 0.4, 0.0, 1.0) * int(shot["p"]) / 1000.0
		var spot := Vector2(int(shot["cx"]) / PoolRules.Q, int(shot["cy"]) / PoolRules.Q) if shot.has("cx") else Vector2.INF
		if table:
			table.remote_aim(a, p, spot)
		if Time.get_ticks_msec() - _last_aim_sent > 125:
			_last_aim_sent = Time.get_ticks_msec()
			_send_humans("pl_aim", {"m": mid, "seat": s, "a": snappedf(a, 0.0001), "p": snappedf(p, 0.01), "sx": spot.x if spot != Vector2.INF else -1.0, "sy": spot.y if spot != Vector2.INF else -1.0})
		if k >= 1.0:
			_host_apply(s, shot)
		return
	if st["kind"] == "me" and not _has_humans():
		return  # (only bots waiting on me: take all the time you like)
	_idle_t += dt
	if _idle_t > TURN_IDLE:
		_idle_t = 0.0
		if table:
			table.say("%s's time is up: the autopilot shoots." % st["name"])
		_host_apply(s, PoolRules.bot_shot(game, 0.6, 1.0, _rng))


## (host) A pilot left the table or the lobby: 1v1 a forfeit; 2v2 the autopilot takes the seat.
func _seat_left(s: int, why: String) -> void:
	if game.is_empty() or bool(game["over"]) or seats[s]["kind"] != "human":
		return
	if seats.size() == 2:
		PoolRules.forfeit(game, PoolRules.team_of(s), why)
		seats[s]["kind"] = "gone"
		if table:
			table.say("%s. %s wins." % [why, seats[my_seat]["name"]])
			table.show_state(game.duplicate(true), false, "")
		_send_state_all()
		_finish()
		return
	seats[s] = {"name": seats[s]["name"] + " (AUTO)", "kind": "bot", "slot": -1, "pers": "steady", "npc": {}}
	if table:
		table.say("%s: the autopilot takes the seat." % why)
		table.names[s] = seats[s]["name"]
	_send_humans("pl_seat", {"m": mid, "seat": s, "name": seats[s]["name"]})


func _exit_tree() -> void:
	if role == "host" and not game.is_empty() and not bool(game["over"]) and _has_humans():
		PoolRules.forfeit(game, PoolRules.team_of(my_seat), "%s left the lounge" % _me_name())
		_send_state_all()
	elif role == "guest" and not game.is_empty() and not bool(game["over"]):
		Net.send_lounge("pl_quit", {"m": mid}, host_slot)


func _line(text: String) -> void:
	L._chat_lines.append([text, Time.get_ticks_msec()])
	while L._chat_lines.size() > 6:
		L._chat_lines.pop_front()
	L.chat_log.text = "\n".join(L._chat_lines.map(func(l): return l[0]))
	L.chat_log.modulate.a = 1.0


# --- net ---

func on_msg(slot: int, kind: String, data: Dictionary) -> void:
	var m := String(data.get("m", ""))
	match kind:
		"pl_inv":
			if (role != "" and not paused) or not lobby.is_empty():  # (a paused game vs bots gives way)
				Net.send_lounge("pl_no", {"m": m, "busy": true}, slot)
				return
			invite = {"slot": slot, "name": String(data.get("host", _slot_name(slot))).substr(0, 20), "m": m, "seat": int(data.get("seat", 1)), "mode": String(data.get("mode", "1v1")), "at": Time.get_ticks_msec()}
			_line("%s invites you to a game of pool (%s)! E at the pool table to join." % [invite["name"], invite["mode"]])
		"pl_no":
			if not invite.is_empty() and m == invite["m"] and slot == int(invite["slot"]):
				invite = {}
				return
			if lobby.is_empty() or m != mid:
				return
			for s in lobby["pending"].keys():
				if int(lobby["pending"][s]) == slot:
					lobby["pending"].erase(s)
					var bc: Dictionary = _bot_cast(4)[int(s) - 1]
					seats[s] = {"name": bc["name"], "kind": "bot", "slot": -1, "pers": bc["pers"], "npc": bc["npc"]}
					_line("%s %s: a bot takes the seat." % [_slot_name(slot), "is busy" if data.get("busy", false) else "declines"])
			if lobby["pending"].is_empty():
				_start_game()
		"pl_yes":
			if lobby.is_empty() or m != mid:
				Net.send_lounge("pl_no", {"m": m}, slot)
				return
			for s in lobby["pending"].keys():
				if int(lobby["pending"][s]) == slot:
					lobby["pending"].erase(s)
					seats[s]["name"] = String(data.get("name", _slot_name(slot))).substr(0, 20)
					_line("%s is in." % seats[s]["name"])
			if lobby["pending"].is_empty():
				_start_game()
			elif L.panel != null and not (L.panel is PoolTable):
				open_menu()
		"pl_start":
			if role != "" and not paused:
				return
			_clear()
			role = "guest"
			host_slot = slot
			mid = m
			game = data.get("state", {})
			seats = []
			my_seat = -1
			var wire: Array = data.get("seats", [])
			for i in wire.size():
				var w: Dictionary = wire[i]
				var me := int(w.get("slot", -1)) == Net.my_slot and not bool(w.get("bot", false))
				if me:
					my_seat = i
				seats.append({"name": String(w.get("name", "?")), "kind": "me" if me else ("bot" if bool(w.get("bot", false)) else "human"), "slot": int(w.get("slot", -1))})
			if my_seat < 0 or game.is_empty():
				_clear()
				return
			_vs_bot = _opponents_all_bots()
			_recorded = false
			paused = false
			invite = {}
			_open_table()
		"pl_req":
			if role != "host" or m != mid or game.is_empty():
				return
			var seat := -1
			for s in seats.size():
				if seats[s]["kind"] == "human" and int(seats[s]["slot"]) == slot:
					seat = s
			var shot = data.get("shot", {})
			if seat < 0 or not (shot is Dictionary) or int(data.get("seq", -1)) != int(game["seq"]) or seat != int(game["shooter"]) \
					or not _host_apply(seat, shot):
				Net.send_lounge("pl_st", {"m": mid, "state": game}, slot)  # (out of step: here's where we are)
		"pl_shot":
			if role != "guest" or slot != host_slot or m != mid:
				return
			_quiet_t = 0.0
			var seq := int(data.get("seq", -1))
			if seq < int(game["seq"]):
				if not _pred.is_empty() and seq == int(_pred["seq"]):
					if int(data.get("sum", 0)) != int(_pred["sum"]):
						_desync("my shot came out differently on the host")
					_pred = {}
				return
			if seq > int(game["seq"]):
				_desync("a shot went missing")
				return
			var res := PoolRules.apply_shot(game, data.get("shot", {}))
			if res.is_empty():
				_desync("an illegal shot here")
				return
			if PoolRules.checksum(game) != int(data.get("sum", 0)):
				_desync("checksum")
			_after_shot(res, int(data.get("seat", 0)))
		"pl_st":
			if role != "guest" or slot != host_slot or m != mid:
				return
			_quiet_t = 0.0
			var st: Dictionary = data.get("state", {})
			if st.is_empty():
				return
			if int(st.get("seq", -1)) < int(game.get("seq", 0)) and _pred.is_empty() and not _resync:
				return  # (stale)
			_resync = false
			_pred = {}
			var was_over := bool(game.get("over", false))
			if int(st.get("seq", -1)) == int(game.get("seq", -1)) and PoolRules.checksum(st) == PoolRules.checksum(game) and bool(st["over"]) == was_over:
				return  # (nothing new)
			game = st
			if table:
				table.show_state(game.duplicate(true), _my_turn(), _status())
				if bool(game["over"]):
					table.say("%s: %s." % [table._team_name(int(game["winner"])), game["why"]])
			if bool(game["over"]):
				_finish()
		"pl_sync":
			if role == "host" and m == mid:
				Net.send_lounge("pl_st", {"m": mid, "state": game}, slot)
		"pl_aim":
			if m != mid or game.is_empty():
				return
			var seat2 := int(data.get("seat", -1))
			if role == "host":
				if seat2 < 0 or seat2 >= seats.size() or int(seats[seat2]["slot"]) != slot:
					return
				_send_humans("pl_aim", data, slot)
			if seat2 == int(game["shooter"]) and seat2 != my_seat and table:
				var sx := float(data.get("sx", -1.0))
				table.remote_aim(float(data.get("a", 0.0)), float(data.get("p", 0.0)), Vector2(sx, float(data.get("sy", -1.0))) if sx >= 0.0 else Vector2.INF)
		"pl_quit":
			if m != mid:
				return
			if role == "host":
				for s in seats.size():
					if seats[s]["kind"] == "human" and int(seats[s]["slot"]) == slot:
						_seat_left(s, "%s left the table" % seats[s]["name"])
		"pl_seat":
			if role == "guest" and slot == host_slot and m == mid:
				var s3 := int(data.get("seat", -1))
				if s3 >= 0 and s3 < seats.size():
					seats[s3]["name"] = String(data.get("name", "?"))
					seats[s3]["kind"] = "bot"
					if table:
						table.names[s3] = seats[s3]["name"]
						table.say("%s: the autopilot takes the seat." % seats[s3]["name"])


var _resync := false


func _desync(why: String) -> void:
	desyncs += 1
	_resync = true
	print("POOL DESYNC (%s): asking the host for the state" % why)
	Net.send_lounge("pl_sync", {"m": mid}, host_slot)


# --- tests ---

## -- --lounge-test-pool=sim:<dir> --pool-sim=N: N bot-vs-bot games of 1v1 and N of 2v2 straight
## through the rules: every game must end; the rules' invariants are checked after every shot (a
## foul hands the other team ball in hand; groups opposite once set; 2v2 shooters alternate; balls
## at rest on the felt and apart); fouls are logged and counted; then each game is re-simulated from
## its seed and its shot log (and from a state sent through the wire's encoding mid-game) and every
## checksum must match. Prints POOL SIM lines and POOL SIM RESULT: PASS / FAIL.
static func sim(n: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8008
	var errors := 0
	var desync := 0
	var shots_total := 0
	var ms_total := 0.0
	var ms_max := 0.0
	var foul_kinds := {}
	var whys := {}
	var wins := [0, 0]
	var games := 0
	for mode in ["1v1", "2v2"]:
		for gi in n:
			var seats := 2 if mode == "1v1" else 4
			var names: Array = []
			var skill: Array = []
			for s in seats:
				names.append("BOT-%s%d" % ["AB"[s % 2], s / 2 + 1])
				skill.append(rng.randf_range(0.35, 0.95))
			var gseed := rng.randi()
			var g := PoolRules.new_game(names, gseed)
			var log: Array = []  # [shot, checksum after]
			var err := ""
			var last_shooter := [-1, -1]
			while not g["over"] and err == "":
				var seat := int(g["shooter"])
				var team := int(g["turn"])
				var shot := PoolRules.bot_shot(g, skill[seat], 1.0, rng)
				var bih := bool(g["bih"])
				var t0 := Time.get_ticks_usec()
				var res := PoolRules.apply_shot(g, shot)
				var ms := (Time.get_ticks_usec() - t0) / 1000.0
				if res.is_empty():
					err = "illegal bot shot %s (bih=%s)" % [shot, bih]
					break
				ms_total += ms
				ms_max = maxf(ms_max, ms)
				shots_total += 1
				log.append([shot, PoolRules.checksum(g)])
				var v: Dictionary = res["summary"]
				for f in v["fouls"]:
					foul_kinds[f] = int(foul_kinds.get(f, 0)) + 1
				# Invariants.
				if not g["over"]:
					if not (v["fouls"] as Array).is_empty():
						if not g["bih"] or int(g["turn"]) == team:
							err = "a foul (%s) didn't give the other team ball in hand" % [v["fouls"]]
					elif v["cont"] and int(g["turn"]) != team:
						err = "a legal pot didn't keep the turn"
					if String(g["groups"][0]) != "" and String(g["groups"][0]) == String(g["groups"][1]):
						err = "both teams on %s" % g["groups"][0]
					if v["spotted8"] and g["in"][8]:
						err = "the 8 potted on the break wasn't spotted"
					if v["break"] and String(g["groups"][0]) != "":
						err = "groups set on the break"
					for b in 16:
						if g["in"][b]:
							continue
						var p := PoolRules.pos(g, b)
						var in_felt := p.x >= PoolRules.R - 0.6 and p.x <= PoolRules.W - PoolRules.R + 0.6 and p.y >= PoolRules.R - 0.6 and p.y <= PoolRules.H - PoolRules.R + 0.6
						var near_mouth := false  # (a ball may hang in the jaws, over the cushion line)
						for k in 6:
							near_mouth = near_mouth or p.distance_to(PoolRules.POCKETS[k]) < 17.0
						if not in_felt and not near_mouth:
							err = "ball %d off the felt at %s" % [b, p]
						for c in range(b + 1, 16):
							if not g["in"][c] and p.distance_to(PoolRules.pos(g, c)) < 2.0 * PoolRules.R - 0.6:
								err = "balls %d and %d overlap at rest" % [b, c]
					if seats == 4 and int(g["turn"]) != team:  # the team that shot: its next shooter is the other one
						if int(g["next"][team]) == seat:
							err = "2v2: seat %d would shoot again for team %d" % [seat, team]
					if seats == 4 and int(g["shooter"]) % 2 != int(g["turn"]):
						err = "the shooter isn't on the team at the table"
				if v["fouls"].size() > 0 and gi < 2:
					print("POOL SIM %s g%d shot %d: %s fouls: %s" % [mode, gi, int(g["n"]), names[seat], ", ".join(v["fouls"])])
				last_shooter[team] = seat
			if err == "" and not g["over"]:
				err = "never ended"
			# Determinism: replay the log from the seed; and from a wire-encoded state halfway.
			var g2 := PoolRules.new_game(names, gseed)
			var half := log.size() / 2
			for i in log.size():
				if i == half:
					g2 = bytes_to_var(var_to_bytes(g2))
				var r2 := PoolRules.apply_shot(g2, log[i][0])
				if r2.is_empty() or PoolRules.checksum(g2) != int(log[i][1]):
					desync += 1
					err = "replay desync at shot %d" % i if err == "" else err
					break
			games += 1
			if err != "":
				errors += 1
			else:
				wins[int(g["winner"])] += 1
				whys[g["why"]] = int(whys.get(g["why"], 0)) + 1
			print("POOL SIM %s game %d: winner=%s shots=%d why=%s fouls A/B=%d/%d groups=%s%s" % [mode, gi, "AB"[int(g["winner"])] if int(g["winner"]) >= 0 else "-", int(g["n"]), g["why"], int(g["fouls"][0]), int(g["fouls"][1]), g["groups"], "  ERROR: " + err if err != "" else ""])
	print("POOL SIM fouls: %s" % [foul_kinds])
	print("POOL SIM endings: %s" % [whys])
	print("POOL SIM perf: %d shots, %.2f ms avg, %.2f ms max per shot simulation" % [shots_total, ms_total / maxf(shots_total, 1), ms_max])
	print("POOL SIM RESULT: %s  games=%d errors=%d desyncs=%d avg_shots=%.1f wins A/B=%d/%d" % ["PASS" if errors == 0 and desync == 0 else "FAIL", games, errors, desync, float(shots_total) / maxf(games, 1), wins[0], wins[1]])
	return errors == 0 and desync == 0


## The lounge test steps (-- --lounge-test-pool=<role>:<dir>, test saves): role
##   sim     --pool-sim=N bot-vs-bot games of each mode through the rules (sim above)
##   solo    the menu; a 1v1 vs a bot played through the table (the mouse for the first shot and
##           any ball in hand, the shot path after); a sortie primed mid-game pauses it; resumed and
##           finished; then a 2v2 (me and a bot vs two bots) to the end; the record must show both
##   host / client (tools/pool_test.sh: two processes, port 7798): the host opens a 2v2, invites
##           the client to seat 2 (team B), bots in seats 3 and 4; a whole game over the net with
##           scripted shots; both must end on the same winner, seq and checksum, no desync
##   shot    (windowed, under 60 s) the menu, then a game mid-play with the cue drawn back: PNGs
var _test_primed := false
var _done := false
var _dones := {}
var _last := {}
var _t_mouse := false


func _test_steps(test_role: String) -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var play_until := func(secs: float, label: String, done: Callable):
		var steps := int(secs / 0.2)
		var end_t: float = t[0] + steps * 0.2 + 0.2  # (done early: the test clock jumps to the block's end)
		var fin: Callable = done if not done.is_valid() else (func(): L._test_t = maxf(L._test_t, end_t); done.call())
		for k in steps:
			at.call(0.2, func():
				if _dones.has(label):
					return
				if k % 50 == 0:
					print("POOL %s t=%ds: role=%s seq=%s over=%s" % [label, k / 5, role, game.get("seq", "-"), game.get("over", "-")])
				if test_role == "client" and not invite.is_empty() and role == "":
					print("POOL CLIENT accepting ", invite)
					accept()
				_autoplay()
				if done.is_valid() and _recorded and (table == null or not table.busy()):
					_dones[label] = true
					fin.call())
		at.call(0.2, func():
			if not _dones.has(label) and done.is_valid():
				_dones[label] = true
				print("POOL %s: timed out" % label)
				fin.call())
	match test_role:
		"sim":
			at.call(0.2, func():
				var n := 40
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--pool-sim="):
						n = int(a.substr(11))
				sim(n)
				L.get_tree().quit())
		"solo":
			fast = true
			at.call(0.5, func():
				Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
				L._close_panel(); L._enter())
			at.call(0.5, func():
				PoolGame.open_at_table(L)
				print("POOL MENU open=%s prompt=%s" % [L.panel != null, PoolGame.prompt_text(L)])
				L._shot("pool_menu")
				_start_lobby()
				print("POOL SOLO 1v1 vs %s (%s): table=%s" % [seats[1]["name"], seats[1]["pers"], table != null]))
			play_until.call(8.0, "solo", Callable())
			at.call(0.1, func(): _test_primed = true)  # a sortie primed mid-game: the bot game pauses, the table closes
			at.call(0.3, func():
				print("POOL PRIMED: paused=%s table=%s  %s" % [paused, table != null, "PASS" if paused and table == null else "FAIL"])
				_test_primed = false)
			at.call(0.3, func():
				print("POOL PROMPT paused: ", PoolGame.prompt_text(L))
				open_menu(); resume(); print("POOL RESUMED: table=", table != null))
			play_until.call(400.0, "solo", func():
				var r := record()
				print("POOL SOLO 1v1 RESULT: %s  winner=%s shots=%s why=%s record=%s mouse=%s" % ["PASS" if int(r.get("bot_w", 0)) + int(r.get("bot_l", 0)) == 1 and _t_mouse else "FAIL", _last.get("winner", "-"), _last.get("n", "-"), _last.get("why", ""), r, _t_mouse])
				L._close_panel()
				_setup["mode"] = "2v2"
				_start_lobby()
				print("POOL SOLO 2v2: %s" % [seats.map(func(st): return "%s (%s)" % [st["name"], st["kind"]])]))
			play_until.call(600.0, "solo2", func():
				var r := record()
				print("POOL SOLO 2v2 RESULT: %s  winner=%s shots=%s why=%s record=%s" % ["PASS" if int(r.get("bot_w", 0)) + int(r.get("bot_l", 0)) == 2 else "FAIL", _last.get("winner", "-"), _last.get("n", "-"), _last.get("why", ""), r])
				L.get_tree().quit())
		"host":
			fast = true
			Net.port = L._test_port(7798)
			at.call(0.3, func():
				Net.host("HOSTY"); L._close_panel(); Pilots.create("HOSTY", "HOST", Chibi.default_look()); L._enter())
			at.call(6.0, func():
				var cands := _invitable()
				print("POOL HOST invitable: %s" % [cands])
				_setup["mode"] = "2v2"
				_setup["pick"] = [0, 1 if not cands.is_empty() else 0, 0, 0]
				_start_lobby()
				print("POOL HOST seats: %s" % [seats.map(func(st): return "%s (%s)" % [st["name"], st["kind"]])]))
			play_until.call(900.0, "host", _net_verdict.bind("host"))
		"client":
			fast = true
			Net.port = L._test_port(7798)
			at.call(0.3, func(): Net.join("127.0.0.1", "CLIENTO"))
			at.call(2.2, func():
				L._close_panel(); Pilots.create("CLIENTO", "CLIENT", Chibi.default_look()); L._enter())
			play_until.call(905.0, "client", _net_verdict.bind("client"))
		"shot":
			at.call(0.5, func():
				Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
				L._close_panel(); L._enter())
			at.call(0.6, func():
				PoolGame.open_at_table(L)
				_setup["mode"] = "2v2"
				open_menu())
			at.call(0.8, func(): L._shot("pool_menu"))
			at.call(0.2, func():
				fast = true
				_start_lobby()
				table.speed = 6.0)
			play_until.call(14.0, "shot", Callable())
			at.call(0.1, func():
				fast = false
				if table:
					table.speed = 1.0)
			# Wait for my shot (the bots shoot at their normal pace now), then hold the cue drawn back.
			for k in 60:
				at.call(0.5, func():
					if _done or table == null or table.busy() or not _my_turn():
						return
					_done = true
					var shot := PoolRules.bot_shot(game, 0.9, 1.0, _rng)
					var c := PoolRules.pos(game, 0)
					if bool(game["bih"]):
						c = Vector2(int(shot["cx"]) / PoolRules.Q, int(shot["cy"]) / PoolRules.Q)
						table._spot = c
					table._mode = "charge"
					table._angle = int(shot["a"]) / 10000.0
					table._charge_t = 0.55
					table._mouse = c + Vector2.from_angle(table._angle) * 60.0
					table.set_process(false)
					table._power = 0.55
					table.queue_redraw()
					L.get_tree().create_timer(0.4).timeout.connect(func():
						L._shot("pool_mid")
						L.get_tree().create_timer(0.3).timeout.connect(L.get_tree().quit)))
			at.call(0.5, func(): L._shot("pool_late"); L.get_tree().quit())
	return s


## My shot on the table: the bot's pick for my seat, through the table (the mouse once, and for a
## ball in hand: the same events a player makes).
func _autoplay() -> void:
	if table == null or table.busy() or not _my_turn() or game.is_empty():
		return
	if table._mode == "place":
		var shot := PoolRules.bot_shot(game, 0.85, 1.0, _rng)
		var spot := Vector2(int(shot["cx"]) / PoolRules.Q, int(shot["cy"]) / PoolRules.Q)
		_mouse_event(spot, -1)
		_mouse_event(spot, MOUSE_BUTTON_LEFT)
		print("POOL BALL IN HAND placed at %s: mode=%s" % [spot, table._mode])
		if table._mode == "aim":
			table.test_shoot(shot)
		return
	if table._mode != "aim":
		return
	var shot2 := PoolRules.bot_shot(game, 0.85, 1.0, _rng)
	if not _t_mouse and not bool(game["bih"]):  # once: the mouse (aim at a point, press, hold, release)
		_t_mouse = true
		var c := PoolRules.pos(game, 0)
		_mouse_event(c + Vector2.from_angle(int(shot2["a"]) / 10000.0) * 50.0, -1)
		_mouse_event(Vector2.ZERO, MOUSE_BUTTON_LEFT)
		L.get_tree().create_timer(0.45).timeout.connect(func():
			if table and table._mode == "charge":
				_mouse_event(Vector2.ZERO, MOUSE_BUTTON_LEFT, false)
				print("POOL MOUSE SHOT: power=%.2f mode=%s" % [table._power, table._mode]))
		return
	table.test_shoot(shot2)


func _mouse_event(p: Vector2, button: int, pressed := true) -> void:
	if button < 0:
		var mm := InputEventMouseMotion.new()
		mm.position = (p + PoolTable.F) * PoolTable.PX
		table._gui_input(mm)
	else:
		var mb := InputEventMouseButton.new()
		mb.button_index = button
		mb.pressed = pressed
		mb.position = (table._mouse + PoolTable.F) * PoolTable.PX
		table._gui_input(mb)


func _net_verdict(test_role: String) -> void:
	var r := record()
	var ok := int(r.get("w", 0)) + int(r.get("l", 0)) == 1 and int(_last.get("seq", 0)) > 0
	print("POOL NET RESULT %s: %s  winner=%s seq=%d sum=%d desyncs=%d record=%s" % [test_role, "PASS" if ok else "FAIL", _last.get("winner", "-"), int(_last.get("seq", -1)), int(_last.get("sum", 0)), desyncs, r])
	L.get_tree().create_timer(3.0).timeout.connect(L.get_tree().quit)
