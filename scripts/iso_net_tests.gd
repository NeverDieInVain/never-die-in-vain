class_name IsoNetTests
extends Node
## Two-process online tests in the iso base (2026-11-16: the old lounge retired, its --lounge-test-* net tests moved here).
## ChibiLobby adds one for an --iso-test-<kind>=<role>:<dir> argument; the shells in tools/ start a host and a client:
##   aishare  AiShareTest.steps (tools/ai_share_test.sh): the AI chat relay; this node is the "lounge" the steps drive
##   bb       BETA-BASH at the rec room's card table (tools/beta_bash_test.sh -m net): both sit at it, the host
##            challenges, the client accepts, bots play the turns; LoungeBetaBash._net_verdict prints the result
##            (solo: a bot game at the table, a sortie primed mid-game pauses it, resumed and finished)
##   sortie   (tools/sortie_test.sh) the client primes a sortie, sits, launches and flies it alone on autopilot (a
##            local sortie: the host stays in the base), back after 25 s; the host sees it go and come back
##   pool     8-ball POOL (tools/pool_test.sh -m net): PoolGame's own host / client steps, on IsoGamesHost
##   lobby    (--lounge-test-fallen / -boardtalk / -moods / -chatround=<case>:, --briefing-test=<mission>:, ChibiLobby
##            passes them on) the old lounge's lobby tests on the iso base: the shared steps (Fallen, CharChat,
##            pilot_mood_test, chat_round_test) with this node as their lounge; the briefing, its own (_briefing_steps)
##   dance    (tools/dance_test.sh) G in the base (LobbyDance): solo, every dance in turn photographed, then walked off;
##            host / client, the client dances and the host sees the same dance and its clock, then sees it end
##   romance  (--romance-test=<case>:<dir>, ChibiLobby passes it on) LoungeRomance.test_steps on the iso base's
##            IsoRomance, this node standing in for the old lounge: ask / herkia / mekia (a sortie flown, back for
##            the answer), rules, gen, genask, stage2, memory (the old lounge's --romance-test cases; not follow:
##            ChibiLobby's own --follow-test)
## The steps are [seconds, Callable] pairs fired in order as _test_t passes them (the old lounge's runner).

var lobby  # ChibiLobby
var kind := ""
var role := ""
var dir := ""
var _steps: Array = []
var _i := 0
var _clock: Object  # (whose _test_t the steps run on: PoolGame's play_until jumps it forward)
var _test_t := 0.0
static var _sortie_round := 0  # (the lobby scene reloads after the flight: round 2 is the return)
var officer = null  # (the old lounge's Kurenai sprite: the iso base's chat ignores it)


func _init(lob, arg: String) -> void:
	lobby = lob
	name = "IsoNetTests"
	var v := arg.substr(arg.find("=") + 1)
	kind = arg.substr(11, arg.find("=") - 11)  # (--iso-test-<kind>=)
	role = v.get_slice(":", 0)
	dir = v.substr(v.find(":") + 1) if ":" in v else ""


func _ready() -> void:
	_clock = self
	match kind:
		"aishare":
			_steps = AiShareTest.steps(self, role)
		"pool":
			_clock = lobby.games
			lobby.games._gather(_use_at("pool"))  # (the table's place and the roster pilots by it: the bots' seats)
			_steps = PoolGame.test_steps(lobby.games, role)
		"bb":
			match role:
				"sim":
					_steps = lobby.games.bb.test_steps("sim")  # (bot games, rules only)
				"solo":
					_steps = _bb_solo_steps()
				_:
					_steps = _bb_steps()
		"sortie":
			_sortie_round += 1
			match role:
				"host", "client":
					_steps = _sortie_steps()
				"host2", "client2", "host3", "client3":
					_steps = _together_steps()
				"hostw", "clientw", "hostv", "clientv":
					_steps = _watch_steps()
				"hostc", "clientc", "soloc":
					_steps = _cancel_steps()
				"hostlock", "clientlock":
					_steps = _lock_steps()
				"hostback", "clientback":
					_steps = _back_steps()
				"hostkiri", "clientkiri":
					_steps = _kiri_steps()
				_:
					push_error("IsoNetTests: no sortie test role '%s'" % role)
		"dance":
			_steps = _dance_steps()
		"voice":
			_steps = _voice_steps()
		"romance":
			_steps = lobby.romance.test_steps(role, self)
		"lobby":
			_steps = _lobby_steps()
		_:
			push_error("IsoNetTests: no test '%s'" % kind)
	print("ISO NET TEST %s %s: %d steps" % [kind, role, _steps.size()])


## A hold step (LoungeRomance.hold_until bound to a condition): the clock stops there and it's tried again each frame until
## it's true (HOLD_MAX seconds at most: a walk across the base takes as long as it takes); the steps after run as much later.
const HOLD_MAX := 90.0
var _hold := 0.0


func _process(dt: float) -> void:
	_clock._test_t += dt
	while _i < _steps.size() and _clock._test_t >= float(_steps[_i][0]):
		var c: Callable = _steps[_i][1]
		if c.get_method() == &"hold_until":
			var r := bool(c.call())
			if not r and _hold < HOLD_MAX:
				_hold += dt
				_clock._test_t = float(_steps[_i][0])
				break
			print("TEST HOLD at %.1f s: %.1f s%s" % [float(_steps[_i][0]), _hold, "" if r else " (gave up)"])
			_hold = 0.0
		else:
			c.call()  # (a plain step; one that awaits runs on as a coroutine)
		_i += 1


# --- the old lounge's members the shared steps call (AiShareTest; IsoGamesHost forwards the same for PoolGame) ---

func _test_port(fixed: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			return int(a.substr(7))
	return fixed


func _close_panel() -> void:
	lobby._close_panel()


func _enter() -> void:
	lobby._enter_pilot()


func _open_char_chat(cid: String, greeting: String, spr = null, talk_cb := Callable(), extra := {}) -> CharChat:
	return lobby._open_char_chat(cid, greeting, spr, talk_cb, extra)


var ui: CanvasLayer:
	get:
		return lobby.ui


# (LoungeRomance.test_steps: the rest of the old lounge it calls)
var _test_mission: String:  # (--lounge-mission=<id>: the sortie a generated pilot is asked along on)
	get:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--lounge-mission="):
				return a.substr(17)
		return ""


func _shot(n: String) -> void:
	if dir != "" and dir != "-" and DisplayServer.get_name() != "headless":  # ("-": no shots, a windowed run timing the frames: a shot is a ~130 ms readback)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])


func _pick_mission(id: String) -> void:
	lobby.board.pick_mission(id)


func _wing_pick(s: int, id: String) -> void:
	lobby.board.wing_pick(s, id)


func _on_msg(slot: int, k: String, d: Dictionary) -> void:
	lobby.romance.on_msg(slot, k, d)


# --- BETA-BASH: both pilots sit at the rec room's card table ---

## A use point's place (ChibiLobby._uses: "cards" the card table, "pool" the pool table).
func _use_at(what: String) -> Vector3:
	for u in lobby._uses:
		if String(u[1]) == what:
			return u[0]
	return Vector3.INF


func _cards_at() -> Vector3:
	return _use_at("cards")


## Sit in the free chair nearest the card table (IsoGamesHost._gather counts a human within 2.2 m of it as at the table).
func _sit_at_cards(at: Vector3) -> int:
	var best := -1
	var bd := 2.2
	for i in lobby._seats.size():
		if lobby._seat_owner.has(i):
			continue
		var d: float = (lobby._seats[i][0] as Vector3).distance_to(at)
		if d < bd:
			best = i
			bd = d
	if best < 0:
		return -1
	lobby.her.position = (lobby._seats[best][0] as Vector3) + Vector3(0, 0, 0.2)
	lobby.her.position.y = 0.0
	lobby._sit_toggle()
	return lobby.seat


func _bb_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var bb: LoungeBetaBash = lobby.games.bb
	var host := role == "host"
	var play_until := func(secs: float, label: String):
		var n := int(secs / 0.25)
		for k in n:
			at.call(0.25, func():
				if bb._done:
					return
				if k % 40 == 0:
					print("BB %s t=%ds: mode=%s seq=%s over=%s" % [label, k / 4, bb.mode, bb.game.get("seq", "-"), bb.game.get("over", "-")])
				if not host and not bb.invite.is_empty() and bb.mode == "":
					print("BB CLIENT accepting ", bb.invite)
					bb.accept()
				bb._autoplay()
				if bb._recorded and (bb.table == null or not bb.table.busy()):
					bb._done = true
					bb._net_verdict(role))
		at.call(0.25, func():
			if not bb._done:
				bb._done = true
				print("BB %s: timed out" % label)
				bb._net_verdict(role))
	Net.port = _test_port(7797)
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
	else:
		at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
		at.call(2.2, func():
			Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
			_close_panel()
			_enter())
	at.call(0.8, func():
		var c := _cards_at()
		print("BB %s: the card table at %s, sat in seat %d" % [role.to_upper(), c, _sit_at_cards(c) if c != Vector3.INF else -1]))
	if host:
		at.call(6.0, func():
			lobby.games.open_cards(_cards_at())  # (the menu, and who's sat at the table: IsoGamesHost._gather)
			var tp: Array = bb.table_pilots()
			print("BB HOST table pilots: %s" % [tp])
			if not tp.is_empty():
				bb.challenge(tp[0]))
		play_until.call(240.0, "host")
	else:
		play_until.call(245.0, "client")
	return s


## BETA-BASH alone against the bot at the card table: the menu opens, a sortie primed mid-game pauses it and puts the
## table away, resumed and played out (BB SOLO RESULT; the old lounge's "solo" test).
func _bb_solo_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var bb: LoungeBetaBash = lobby.games.bb
	var play := func(secs: float, done: Callable):
		for k in int(secs / 0.25):
			at.call(0.25, func():
				if bb._done:
					return
				bb._autoplay()
				if done.is_valid() and bb._recorded and (bb.table == null or not bb.table.busy()):
					bb._done = true
					done.call())
	var verdict := func():
		var r := BetaBash.record()
		var ok: bool = bb._t_menu and bool(bb.game.get("over", false)) and int(r.get("bot_w", 0)) + int(r.get("bot_l", 0)) == 1
		print("BB SOLO RESULT: %s  winner=%s turns=%s record=%s" % ["PASS" if ok else "FAIL", bb._last_winner, bb._last_n, r])
		get_tree().quit()
	at.call(0.5, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		_close_panel()
		_enter())
	at.call(0.8, func():
		var c := _cards_at()
		print("BB SOLO: the card table at %s, sat in seat %d" % [c, _sit_at_cards(c)])
		lobby.games.open_cards(c)
		bb._t_menu = lobby.panel != null and lobby.panel.get_child_count() > 0
		print("BB menu open=%s owned=%d" % [bb._t_menu, BetaBash.owned_ids().size()]))
	at.call(0.3, func():
		bb.start_bot()
		print("BB SOLO vs %s" % bb.opp_name))
	play.call(6.0, Callable())
	at.call(0.1, func(): bb._test_primed = true)  # (a sortie primed mid-game: the bot game pauses, the table closes)
	at.call(0.3, func():
		print("BB PRIMED: paused=%s table=%s  %s" % [bb.paused, bb.table != null, "PASS" if bb.paused and bb.table == null else "FAIL"])
		bb._test_primed = false)
	at.call(0.3, func():
		bb.resume()
		print("BB RESUMED: table=", bb.table != null))
	play.call(200.0, verdict)
	at.call(0.25, func():
		if not bb._done:
			bb._done = true
			print("BB SOLO: timed out")
			verdict.call())
	return s


## The sortie flown alone from an online lobby (the old lounge's sortie test, "alone"): the client primes a mission, sits
## in the briefing room, skips to the launch phase and readies up; it flies a local sortie on autopilot (the shell
## passes --auto) back after 25 s (Net._test_rtb), the lobby scene reloads (round 2). The host sees it go and come back.
func _sortie_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var host := role == "host"
	Net.port = _test_port(7793)
	var tm := "hunt_laser_v2"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-test-mission="):
			tm = a.substr(22)
	if _sortie_round > 1:  # (the client, back from the flight)
		at.call(4.0, func():
			print("SORTIE TEST %s back: slot %d role %s local %s in_sortie %s roster %s others %s" % [role, Net.my_slot, Net.role,
				Net.local_sortie, Net.in_sortie(), str(Net.roster.keys()), str(lobby.net.others.keys())])
			if not PilotGen.last_wire.is_empty():  # (the AI wing it flew = the announced WING)
				var want := {}
				for k in PilotGen.last_wire:
					if String(PilotGen.last_wire[k]) != "":
						want[String(k)] = String(PilotGen.last_wire[k])
				print("SORTIE TEST %s wing: %s - flown %s, announced %s" % [role, "PASS" if PilotGen.flown_wire() == want else "FAIL", PilotGen.flown_wire(), want])
			print("SORTIE TEST client zero: %s" % _zero_state())  # (alonekia: Kagari lost in this sortie)
			print("SORTIE TEST client: %s - back in the base, online (role %s, slot %d)" % ["PASS" if Net.role == "client" and not Net.in_sortie() else "FAIL", Net.role, Net.my_slot]))
		at.call(4.0, func(): get_tree().quit())
		return s
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
		var seen := [false, false]  # (away, back)
		for i in 200:
			at.call(1.0, func():
				if seen[1]:
					return
				var away: bool = lobby.net.others.values().any(func(o): return o["away"])
				if away and not seen[0]:
					seen[0] = true
					print("SORTIE TEST host: the client is away (others %s, phase %s)" % [str(lobby.net.others.keys()), Net.phase()])
				elif seen[0] and not away and not lobby.net.others.is_empty():
					seen[1] = true
					print("SORTIE TEST host: PASS - the client went and is back: others %s, host never left (phase %s, role %s, in_sortie %s)" % [
						str(lobby.net.others.keys()), Net.phase(), Net.role, Net.in_sortie()])
					await get_tree().create_timer(25.0).timeout  # (the client's own last check and its quit come first: with the host gone a guest now leaves the base for the menu (IsoNet._on_host_lost, docs/MP_AUDIT.md 14), so 6 s raced it)
					get_tree().quit())
		at.call(1.0, func():
			print("SORTIE TEST host: FAIL (timeout: away %s, back %s)" % [seen[0], seen[1]])
			get_tree().quit())
		return s
	at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
	at.call(2.2, func():
		Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
		_close_panel()
		_enter())
	at.call(3.0, func():
		lobby.board.view(tm)
		lobby.board.host_prime(true)
		_close_panel()
		print("SORTIE TEST client: primed %s, leader %d (me %d)" % [Game.mission_id, lobby.flow.leader, Net.my_slot]))
	at.call(2.0, func():
		var si: int = lobby.free_seat(["briefing_v2"])
		lobby.her.position = (lobby._seats[si][0] as Vector3) + Vector3(0, 0, 0.3)
		lobby.her.position.y = 0.0
		lobby._sit_toggle()
		print("SORTIE TEST client: sat in seat %d" % lobby.seat))
	at.call(2.5, func():
		lobby.flow.set_phase("launch")
		Net.send_lounge("phase", {"phase": "launch"})
		Net._test_rtb = 25.0
		lobby.flow.set_ready(true)
		print("SORTIE TEST client: ready to launch (phase %s, countdown %.1f)" % [lobby.flow.phase, lobby.flow.countdown]))
	at.call(60.0, func():
		print("SORTIE TEST client: FAIL (never launched: phase %s, countdown %.1f)" % [lobby.flow.phase, lobby.flow.countdown])
		get_tree().quit())
	return s


## A co-op sortie (the old lounge's "together", host2 / client2): the host picks the WING (01 left empty, the most
## experienced generated pilot in 02), the FLIGHT CALLSIGN and the DIFFICULTY, primes it; both sit in the briefing
## room, the host skips to the launch phase, both ready: a host-run co-op sortie (Net.begin with both), back after
## --sortie-test-rtb seconds (25). Back in the base (round 2) each checks it flew the announced WING and is still
## online in its own role; one that left early dead (--kia, --spectate-leave) waits for the sortie's result first.
## SORTIE TEST host2 / client2 lines; "SORTIE TEST host: PASS" / "SORTIE TEST client: PASS" for tools/sortie_test.sh.
func _together_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var host := role.begins_with("host")
	var who := "host" if host else "client"
	Net.port = _test_port(7793)
	var tm := "hunt_laser_v2"
	var trtb := 25.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-test-mission="):
			tm = a.substr(22)
		elif a.begins_with("--sortie-test-rtb="):
			trtb = float(a.substr(18))
	if _sortie_round > 1:  # (back from the sortie)
		var verdict := func():
			print("SORTIE TEST %s back: slot %d role %s local %s in_sortie %s roster %s others %s" % [role, Net.my_slot, Net.role,
				Net.local_sortie, Net.in_sortie(), str(Net.roster.keys()), str(lobby.net.others.keys())])
			print("SORTIE TEST %s flight callsign: %s" % [role, Game.flight_callsign])
			var wing_ok := true
			if not PilotGen.last_wire.is_empty():  # (the AI wing it flew = the announced WING)
				var want := {}
				for k in PilotGen.last_wire:
					if String(PilotGen.last_wire[k]) != "":
						want[String(k)] = String(PilotGen.last_wire[k])
				wing_ok = PilotGen.flown_wire() == want
				print("SORTIE TEST %s wing: %s - flown %s, announced %s" % [role, "PASS" if wing_ok else "FAIL", PilotGen.flown_wire(), want])
			var ok: bool = Net.role == who and not Net.in_sortie() and wing_ok
			print("SORTIE TEST %s: %s - flew the co-op sortie, back in the base online (role %s, slot %d)" % [who, "PASS" if ok else "FAIL", Net.role, Net.my_slot])
		# (4 s to settle; one that left the sortie dead waits for its result first: ChibiLobby._left_early)
		at.call(4.0, func():
			if lobby._await_result:
				print("SORTIE TEST %s: back early, awaiting the sortie's result" % role))
		for i in 600:
			at.call(0.25, func():
				if lobby._await_result or _done[0]:
					return
				_done[0] = true
				verdict.call()
				await get_tree().create_timer(3.0).timeout
				get_tree().quit())
		at.call(0.25, func():
			if not _done[0]:
				print("SORTIE TEST %s: FAIL (no result from the sortie I left)" % who)
				get_tree().quit())
		return s
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
	else:
		at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
		at.call(2.2, func():
			Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
			_close_panel()
			_enter())
	var tg := "A" if SortieGen.grade_allowed(SortieGen.grade_table(String(MissionBoard.load_mission(tm).get("sortie", ""))), "A") else "C"
	if role.ends_with("3"):
		_led_steps(at, host, tm, trtb)
		return s
	if host:
		at.call(3.0, func():
			var b: MissionBoard = lobby.board
			b.view(tm)
			b.wing_pick(1, "")
			b.wing_pick(2, String(PilotGen.experienced()[0]["id"]))
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--wing-tsf="):  # (--wing-tsf=f15,t94: the pilots in 02 and 03 made VETERANs and given these on the board; both logs' PILOTGEN TSF lines must agree)
					var crew := PilotGen.board_wing([2, 3])
					for i in 2:
						(crew[2 + i] as Dictionary)["class"] = "VETERAN"
						PilotGen.set_tsf(String(crew[2 + i]["id"]), a.substr(11).get_slice(",", i))
					Net.send_lounge("server", Pilots.server)
			b.flight_pick(Game.flight_callsign if Game.flight_callsign != "" else "HAYATE")  # (the client flies it too)
			b.grade_pick(tm, tg)  # (the leader's DIFFICULTY: the client shows it, read-only)
			_close_panel()
			print("SORTIE TEST %s: WING picks %s, flight %s, grade %s" % [role, JSON.stringify(PilotGen.picks_wire()), Game.flight_callsign, SortieGen.grade_of(tm)])
			b.host_prime(true)
			_close_panel()
			print("SORTIE TEST %s: primed %s, leader %d" % [role, Game.mission_id, lobby.flow.leader]))
	else:
		at.call(3.0, func():
			print("SORTIE TEST %s: the host's sortie primed %s (%s, leader %d)" % [role, lobby.flow.primed, Game.mission_id, lobby.flow.leader]))
	at.call(2.0, func():  # (both into the briefing room, a chair each)
		var si: int = lobby.free_seat(["briefing_v2"])
		lobby.her.position = (lobby._seats[si][0] as Vector3) + Vector3(0, 0, 0.3)
		lobby.her.position.y = 0.0
		lobby._sit_toggle()
		print("SORTIE TEST %s: sat in seat %d (seated %s)" % [role, lobby.seat, lobby.flow_me_seated()]))
	var watching := Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--watch-pick") or a == "--watch-look")
	if watching:
		at.call(8.0 if host else 3.0, _watch_pick)  # (the host looks once the client has picked)
	if host:
		at.call(7.0, func():  # (the client is seated by then)
			print("SORTIE TEST %s: the others seated %s" % [role, str(lobby.flow_seated_others())])
			lobby.flow.set_phase("launch")
			Net.send_lounge("phase", {"phase": "launch"})
			Net._test_rtb = trtb
			lobby.flow.set_ready(true)
			print("SORTIE TEST %s: launch phase, ready (countdown %.1f)" % [role, lobby.flow.countdown]))
	else:
		at.call(12.0 if watching else 6.0, func():  # (the host's launch phase has come in by now)
			Net._test_rtb = trtb
			print("SORTIE TEST %s: phase %s, readying" % [role, lobby.flow.phase])
			lobby.flow.set_ready(true))
	at.call(60.0, func():
		print("SORTIE TEST %s: FAIL (never launched: phase %s, countdown %.1f)" % [who, lobby.flow.phase, lobby.flow.countdown])
		get_tree().quit())
	return s


## A GUEST LEADS (host3 / client3, tools/sortie_test.sh -m led): the client primes the sortie from the board, both sit
## and press R as players do (seating, then during the briefing; each skips its own briefing), the client's countdown
## launches it with the host aboard: a host-run co-op sortie. (Players 2026-12-14: "network players can start sorties,
## but the ready for sortie becomes desynced".) LED lines: each machine's phase and readies every 2 s.
func _led_steps(at: Callable, host: bool, tm: String, trtb: float) -> void:
	var fl = lobby.flow
	var state := func(what: String):
		print("SORTIE TEST %s LED %s: primed %s leader %d phase %s ready %s readies %s pre %s countdown %.1f seated me %s others %s plotter %s" % [role, what,
			fl.primed, fl.leader, fl.phase, fl.is_ready, str(fl.readies), str(fl.pre_ready), fl.countdown, lobby.flow_me_seated(),
			str(lobby.flow_seated_others()), lobby._plotter != null])
	if not host:
		at.call(3.0, func():
			_prime_board(tm)
			state.call("primed"))
	else:
		at.call(3.0, func(): pass)
	at.call(2.0, func():
		_sit_briefing()
		state.call("sat"))
	at.call(3.0 if host else 2.0, func():  # (R in the seating phase: the guest first, the host a second later)
		Net._test_rtb = trtb
		fl.set_ready(true)
		state.call("R seating"))
	for i in 6:
		at.call(2.0, func():
			if fl.phase == "seating" and not fl.is_ready and lobby.flow_me_seated():
				fl.set_ready(true)  # (the host: R once the guest's prime has come in)
			state.call("wait"))
	at.call(1.0 if host else 3.0, func():  # (R during the briefing; the host first)
		if fl.phase == "briefing":
			fl.set_ready(true)
		state.call("R briefing"))
	at.call(3.0 if host else 5.0, func():  # (each skips its own briefing: the host first)
		if lobby._plotter != null:
			lobby._plotter.skip_all()
		else:
			lobby._brief_q.clear()
			lobby._briefing_over() if fl.phase == "briefing" else null
		state.call("skipped"))
	for i in 5:
		at.call(2.0, func():
			state.call("after")
			if fl.phase == "launch" and not fl.is_ready:
				fl.set_ready(true)
				state.call("R launch"))
	at.call(30.0, func():
		print("SORTIE TEST %s: FAIL (never launched: phase %s, countdown %.1f)" % ["host" if host else "client", fl.phase, fl.countdown])
		get_tree().quit())


## --watch-pick: the MISSION BOARD's WATCH pressed for the primed custom mission (scripts/watch_along.gd), as a player does;
## --watch-look (the host's copy): only looks, once the client has picked; --watch-pick-shot=<png>: the board then, in a windowed run. SORTIE TEST ... WATCH lines.
func _watch_pick() -> void:
	var shot := ""
	var pick := false
	for a in OS.get_cmdline_user_args():
		pick = pick or a == "--watch-pick"
		if a.begins_with("--watch-pick-shot="):
			shot = a.substr(18)
	await get_tree().create_timer(0.6).timeout
	lobby.board.open()
	await get_tree().process_frame
	var b = lobby.panel.find_child("watch_on", true, false) if is_instance_valid(lobby.panel) else null
	var had: String = "missing" if b == null else ("shut" if b.disabled else "offered")
	if pick and b != null and not b.disabled:
		b.pressed.emit()
	await get_tree().create_timer(1.2).timeout
	var n = lobby.panel.find_child("watch_names", true, false) if is_instance_valid(lobby.panel) else null
	print("SORTIE TEST %s WATCH: choice %s, picked %s, board says '%s'" % [role, had, pick, n.text if n != null else ""])
	if shot != "":
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(shot)
	_close_panel()


var _done := [false]


# --- the other sortie modes (tools/sortie_test.sh -m watch / watchhost / cancel / lock / kiri; lounge-cancel solo) ---

## Host or join, a pilot made, into the base (the old lounge's opening for every two-process test).
func _open_steps(at: Callable, host: bool) -> void:
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
	else:
		at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
		at.call(2.2, func():
			Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
			_close_panel()
			_enter())


## The creator's VOICE PREVIEW (PilotEnlist._pv_*): --iso-test-voice=solo:<dir>. Three presses, three lines (the check-in
## two clips one after the other), their words shown; a new voice stops it and starts over. Windowed: a photo of the row.
func _voice_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var fails := []
	var check := func(what: String, good: bool, more := ""):
		print("VOICE TEST: %s %s%s" % [what, "ok" if good else "FAILED", ("  (%s)" % more) if more != "" else ""])
		if not good:
			fails.append(what)
	var shot := func(n: String):
		if dir == "" or DisplayServer.get_name() == "headless":
			return
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	var en: PilotEnlist = lobby.enlist
	var playing := func() -> String:
		return en._pv_player.stream.resource_path.get_file() if en._pv_player.playing and en._pv_player.stream != null else "-"
	var press := func():
		var b := lobby.ui.find_child("VoicePreview", true, false) as Button
		b.pressed.emit()
	var v := ["tsf_f1"]
	at.call(1.0, func():
		en.open_creator()
		v[0] = String(lobby._look["voice"])
		check.call("a PREVIEW button on the VOICE row", lobby.ui.find_child("VoicePreview", true, false) != null, v[0]))
	at.call(0.5, func():
		press.call()
		check.call("1: the check-in, TAKA-1 first", playing.call() == "me_%s_taka1_to_calm.wav" % v[0] and en._pv_queue.size() == 1, playing.call())
		check.call("... its words", en._pv_text.visible and "Taka-1, this is Taka-4." in en._pv_text.text, en._pv_text.text.replace("\n", " / ")))
	var len0 := [0.0]
	at.call(0.1, func():
		len0[0] = en._pv_player.stream.get_length()
		shot.call("voice_preview"))
	at.call(0.8, func():
		check.call("... then this is TAKA-4", playing.call() == "me_%s_taka4_from_calm.wav" % v[0] and en._pv_queue.is_empty(), "%s, the first %.2f s" % [playing.call(), len0[0]]))
	at.call(1.5, func():
		press.call()
		check.call("2: banter", playing.call() == "me_bt_promise_%s.wav" % v[0] and "promise" in en._pv_text.text, en._pv_text.text.replace("\n", " / ")))
	at.call(0.5, func():
		press.call()
		check.call("3: the shout", playing.call() == "me_getoff_%s.wav" % v[0] and "GET OFF" in en._pv_text.text, en._pv_text.text.replace("\n", " / ")))
	at.call(0.3, func(): shot.call("voice_preview_3"))
	at.call(0.2, func():
		press.call()
		check.call("4: round again to the check-in", playing.call() == "me_%s_taka1_to_calm.wav" % v[0]))
	at.call(0.3, func():
		var ob := (lobby.ui.find_child("VoicePreview", true, false) as Button).get_parent().get_child(1) as OptionButton
		ob.select(0)  # (the body's first: not the default it opened on)
		ob.item_selected.emit(0)
		var was: String = v[0]
		v[0] = String(ob.get_item_metadata(0))
		check.call("a new voice stops it", playing.call() == "-" and not en._pv_text.visible and v[0] != was and String(lobby._look["voice"]) == v[0], v[0]))
	at.call(0.3, func():
		press.call()
		check.call("... and starts again from the check-in, in that voice", playing.call() == "me_%s_taka1_to_calm.wav" % v[0], playing.call()))
	at.call(0.5, func():
		print("VOICE TEST: %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
		get_tree().quit())
	return s


## G in the base (LobbyDance), pressed as a key is.
func _dance_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var fails := []
	var check := func(what: String, good: bool, more := ""):
		print("DANCE TEST %s: %s %s%s" % [role, what, "ok" if good else "FAILED", ("  (%s)" % more) if more != "" else ""])
		if not good:
			fails.append(what)
	var done := func():
		print("DANCE TEST %s: %s" % [role, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
		get_tree().quit()
	var key := func(k: Key, down := true):
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		ev.keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
	var shot := func(n: String):
		if dir == "" or DisplayServer.get_name() == "headless":
			return
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
	var s4 := func(c: Chibi) -> Set4Pilot: return Set4Pilot.holder(c) as Set4Pilot
	var hand := [Quaternion()]
	if role == "solo":
		at.call(0.5, func():
			Pilots.create("DANCER", "DANCER", Chibi.default_look())
			_close_panel()
			_enter())
		var fresh := [[]]
		at.call(2.0, func():
			lobby._zoom_user = 3.2
			check.call("a set 4 pilot", s4.call(lobby.chibi) != null)
			fresh[0] = (s4.call(lobby.chibi) as Set4Pilot)._pose())
		for i in LobbyDance.CLIPS.size():
			at.call(1.5 if i == 0 else 3.0, func():
				key.call(KEY_G)
				key.call(KEY_G, false))
			at.call(1.2, func():
				var p: Set4Pilot = s4.call(lobby.chibi)
				var c := String(LobbyDance.CLIPS[i])
				check.call("G: " + c, lobby.chibi.dance_clip == c and p._dance_on == c and not p.ap.active, lobby._toast.text)
				hand[0] = p._sk.get_bone_pose_rotation(p._sk.find_bone("lowerarm_r"))
				shot.call("dance_%d_%s" % [i + 1, c]))
			at.call(0.7, func():
				var p: Set4Pilot = s4.call(lobby.chibi)
				var now := p._sk.get_bone_pose_rotation(p._sk.find_bone("lowerarm_r"))
				check.call("... moving", now.angle_to(hand[0]) > 0.02, "%.3f rad" % now.angle_to(hand[0])))
		at.call(0.1, func():  # (what a dancer costs a frame: one dance_tick, the mean of 200)
			var p: Set4Pilot = s4.call(lobby.chibi)
			var t0 := Time.get_ticks_usec()
			for k in 200:
				p.dance_tick(0.016)
			var us := (Time.get_ticks_usec() - t0) / 200.0
			check.call("a dancer's frame under 0.5 ms", us < 500.0, "%.0f us" % us))
		at.call(1.0, func(): key.call(KEY_W))
		at.call(0.6, func():
			key.call(KEY_W, false)
			var p: Set4Pilot = s4.call(lobby.chibi)
			check.call("walking ends it", lobby.chibi.dance_clip == "" and p._dance_on == "" and p.ap.active))
		var stood := [[]]
		var lean := func(was: Array, now: Array) -> Array:  # (the bones her clips never move: how far from where they were)
			var worst := [0.0, ""]
			var p: Set4Pilot = s4.call(lobby.chibi)
			for b in p._free_bones():
				var a := rad_to_deg((was[b][1] as Quaternion).angle_to(now[b][1] as Quaternion))
				if a > float(worst[0]):
					worst = [a, p._sk.get_bone_name(b)]
			return worst
		at.call(0.8, func():
			shot.call("dance_walked_off")
			stood[0] = (s4.call(lobby.chibi) as Set4Pilot)._pose()
			var w: Array = lean.call(fresh[0], stood[0])
			check.call("after the dances: no lean left", float(w[0]) < 1.0, "%s %.1f deg" % [w[1], w[0]]))
		var run0 := [Vector3.ZERO]
		at.call(0.5, func():  # SHIFT: the sprint (LobbyDance.SPRINT)
			key.call(KEY_SHIFT)
			key.call(KEY_W))
		at.call(0.4, func(): run0[0] = lobby.her.position)
		at.call(0.5, func():
			var p: Set4Pilot = s4.call(lobby.chibi)
			var v := Vector2(lobby.her.position.x - run0[0].x, lobby.her.position.z - run0[0].z).length() / 0.5
			check.call("SHIFT sprints at SPRINT_SPEED", absf(v - LobbyDance.SPRINT_SPEED) < 0.4, "%.2f m/s, %.1f km/h" % [v, v * 3.6])
			check.call("... on Mixamo's Sprint, at her legs' rate", p._dance_on == LobbyDance.SPRINT and not p.ap.active and p._dance_rate > 0.5 and p._dance_rate < 2.0,
				"rate %.2f, legs %.3f m" % [p._dance_rate, float(p._dance_rig.get("leg", 0.0)) * p._sk.global_transform.basis.get_scale().y])
			shot.call("sprint"))
		at.call(0.2, func():
			key.call(KEY_W, false)
			key.call(KEY_SHIFT, false))
		at.call(0.1, func():
			var p: Set4Pilot = s4.call(lobby.chibi)
			check.call("let go: blending back into her own clips", p._dance_on == "" and p._dance_out >= 0.0 and p.ap.active, "%.2f s" % p._dance_out))
		at.call(0.5, func():
			var p: Set4Pilot = s4.call(lobby.chibi)
			check.call("... and back", p._dance_out < 0.0))
		at.call(1.0, func():  # (stood still after it: her own pose again, no lean left over from the sprint)
			var p: Set4Pilot = s4.call(lobby.chibi)
			var now: Array = p._pose()
			var worst := []
			for b in now.size():
				var a := rad_to_deg((stood[0][b][1] as Quaternion).angle_to(now[b][1] as Quaternion))
				var m := ((stood[0][b][0] as Vector3) - (now[b][0] as Vector3)).length()
				worst.append([a, m, p._sk.get_bone_name(b)])
			worst.sort_custom(func(x, y): return x[0] > y[0])
			var keyed := {}
			for a: AnimationPlayer in [p.ap, p.ap_up, p.ap_grip]:
				for an in a.get_animation_list():
					var anim := a.get_animation(an)
					for i in anim.get_track_count():
						keyed[String(anim.track_get_path(i)).get_slice(":", 1)] = true
			var unkeyed := []
			for b in p._sk.get_bone_count():
				if not keyed.has(p._sk.get_bone_name(b)):
					unkeyed.append(p._sk.get_bone_name(b))
			print("DANCE TEST solo: unkeyed bones ", unkeyed)
			print("DANCE TEST solo: most changed ", worst.slice(0, 6).map(func(w): return "%s %.1f deg %.3f m" % [w[2], w[0], w[1]]))
			check.call("stood still after: no lean left from the sprint", float(worst[0][0]) < 6.0, "%s %.1f deg" % [worst[0][2], worst[0][0]])
			shot.call("after_sprint"))
		at.call(0.5, done)
		return s
	if role == "gif":  # (frames for GIFs, under --fixed-fps 30: --dance-gif=<clip>,<clip>.. 5 s each, every 2nd frame, round her)
		var clips: Array = LobbyDance.CLIPS.duplicate()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--dance-gif="):
				clips = Array(a.substr(12).split(","))
		at.call(0.5, func():
			Pilots.create("DANCER", "DANCER", Chibi.default_look())
			_close_panel()
			_enter())
		at.call(2.0, func(): lobby._zoom_user = 2.6)
		if "--sprint-gif" in OS.get_cmdline_user_args():  # (the sprint instead: Shift held, round in a square)
			clips = ["sprint"]
		for c in clips:
			at.call(1.0, func():
				if c == "sprint":
					key.call(KEY_SHIFT)
					var turn := [KEY_W, KEY_D, KEY_S, KEY_A]
					for i in 8:
						key.call(turn[i % 4])
						await get_tree().create_timer(0.62).timeout
						key.call(turn[i % 4], false)
					key.call(KEY_SHIFT, false)
				else:
					lobby.chibi.dance_clip = String(c))
			at.call(0.6, func():
				var cam := get_viewport().get_camera_3d()
				for f in 150:
					await RenderingServer.frame_post_draw
					if f % 2 == 0:
						var mid := cam.unproject_position(lobby.her.global_position + Vector3(0, 0.75, 0))
						var r := Rect2i(Vector2i(mid) - Vector2i(170, 200), Vector2i(340, 400))
						var img := get_viewport().get_texture().get_image()
						r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
						img.get_region(r).save_png("%s/%s_%03d.png" % [dir, c, f / 2]))
			at.call(5.4, func(): lobby.chibi.dance_clip = "")
		at.call(1.0, done)
		return s
	var host := role == "host"
	Net.port = _test_port(7796)
	_open_steps(at, host)
	t[0] = 6.0 if host else 4.0
	var theirs := func() -> Chibi:
		for k in lobby.net.others:
			return (lobby.net.others[k]["w"] as IsoWalker).chibi
		return null
	at.call(0.0, func():
		if not host:
			key.call(KEY_G)
			key.call(KEY_G, false))
	at.call(3.0, func():
		if host:
			var c: Chibi = theirs.call()
			check.call("sees the client dance", c != null and c.dance_clip == LobbyDance.CLIPS[0] and s4.call(c) != null and (s4.call(c) as Set4Pilot)._dance_on == c.dance_clip,
				c.dance_clip if c != null else "nobody")
			if c != null:
				check.call("... on its clock", c.dance_clock() > 0.5, "%.2f s" % c.dance_clock())
		else:
			check.call("dancing", lobby.chibi.dance_clip == LobbyDance.CLIPS[0], "%.2f s" % lobby.chibi.dance_clock()))
	at.call(1.0, func():
		if not host:
			key.call(KEY_G)
			key.call(KEY_G, false))
	at.call(2.0, func():
		if host:
			var c: Chibi = theirs.call()
			check.call("sees the next one", c != null and c.dance_clip == LobbyDance.CLIPS[1], c.dance_clip if c != null else "nobody"))
	at.call(1.0, func():
		if not host:
			key.call(KEY_W))
	at.call(0.6, func():
		if not host:
			key.call(KEY_W, false))
	at.call(2.0, func():
		if host:
			var c: Chibi = theirs.call()
			check.call("sees it end", c != null and c.dance_clip == "" and (s4.call(c) as Set4Pilot)._dance_on == "", c.dance_clip if c != null else "nobody")
		else:
			check.call("walked off", lobby.chibi.dance_clip == ""))
	at.call(1.0, done)
	return s


## Into a free chair in the briefing room; the seat (or -1).
func _sit_briefing() -> int:
	var si: int = lobby.free_seat(["briefing_v2"])
	if si < 0:
		return -1
	lobby.her.position = (lobby._seats[si][0] as Vector3) + Vector3(0, 0, 0.3)
	lobby.her.position.y = 0.0
	if lobby.seat < 0:
		lobby._sit_toggle()
	return lobby.seat


func _prime_board(id: String) -> void:
	lobby.board.view(id)
	lobby.board.host_prime(true)
	_close_panel()


## Zero wing and the roster as this machine sees them (alonekia, lock).
func _zero_state() -> String:
	var z := []
	for id in Pilots.ZERO_WING:
		z.append("%s %s" % [id, "alive" if Pilots.zero_alive(id) else "KIA"])
	var about: Array = lobby.roster.npcs.values().filter(func(w): return (w.get_meta("member") as Dictionary).has("zero")).map(func(w): return String((w.get_meta("member") as Dictionary)["zero"]))
	return "%s; living %d; hall %s; outbox %d; base zero %s" % [", ".join(z), PilotGen.living().size(),
		str((Pilots.server.get("hall", []) as Array).map(func(e): return String(e.get("callsign", "")))), (Pilots.account.get(PilotGen.OUTBOX, []) as Array).size(), str(about)]


func _zero_about() -> int:
	return lobby.roster.npcs.values().filter(func(w): return (w.get_meta("member") as Dictionary).has("zero")).size()


## A GUEST'S PRIME, THE HOST OUT (2026-12-16): the host's board is wiped without a word (as a lobby that was out on a sortie
## when the client primed), then it says its hello as it does walking back in: it must come to know the client's sortie.
func _back_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] = dt; s.append([t[0], f])
	var fl = lobby.flow
	var host := role == "hostback"
	Net.port = _test_port(7795)
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
		at.call(16.0, func():
			print("BACK TEST host: the client's sortie primed here: %s (leader %d)" % [fl.primed, fl.leader])
			fl.leader = -1
			lobby._prime(false, fl.cfg_ai, true)
			print("BACK TEST host: board wiped: primed %s" % fl.primed)
			lobby.net._hello())
		at.call(19.0, func():
			print("SORTIE TEST host: %s - back from its sortie, told of the client's: primed %s, leader %d, phase %s, %s" % ["PASS" if fl.primed and fl.leader > 0 and fl.leader != Net.my_slot and fl.phase == "briefing" else "FAIL", fl.primed, fl.leader, fl.phase, Game.mission_id])
			get_tree().quit())
		return s
	at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
	at.call(5.0, func():
		Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
		_close_panel()
		_enter())
	at.call(10.0, func(): _prime_board("line_cull"))
	at.call(12.0, func():  # (its briefing begun)
		Net.send_lounge("phase", {"phase": "briefing"})
		fl.set_phase("briefing"))
	at.call(17.5, func(): print("SORTIE TEST client: %s - still leads its sortie (leader %d)" % ["PASS" if fl.primed and fl.leader == Net.my_slot else "FAIL", fl.leader]))
	at.call(24.0, func(): get_tree().quit())
	return s


## MISSION WATCH (watch: the client flies alone, the host watches it; watchhost: the other way round). The flier primes,
## sits and launches alone, back after 45 s; the watcher opens the MISSION WATCH once the sortie is up and follows it
## (WATCH TEST lines: feed bytes/s, pilots, formations, datalink; a typed line to the cockpit, the area view, a zoom),
## until it ends. "SORTIE TEST host / client: PASS" on each when the flight went and came back and the feed came in.
func _watch_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var host := role.begins_with("host")
	var who := "host" if host else "client"
	var flier := role in ["clientw", "hostv"]
	Net.port = _test_port(7793)
	if _sortie_round > 1:  # (the flier, back)
		at.call(4.0, func():
			print("SORTIE TEST %s back: slot %d role %s in_sortie %s others %s" % [role, Net.my_slot, Net.role, Net.in_sortie(), str(lobby.net.others.keys())])
			print("SORTIE TEST %s: %s - flew alone and is back in the base online (role %s)" % [who, "PASS" if Net.role == who and not Net.in_sortie() else "FAIL", Net.role]))
		at.call(10.0, func(): get_tree().quit())  # (the watcher sees it back first)
		return s
	_open_steps(at, host)
	if flier:
		at.call(3.0, func():
			_prime_board("hunt_laser_v2")
			print("SORTIE TEST %s: primed %s, leader %d (me %d)" % [role, Game.mission_id, lobby.flow.leader, Net.my_slot]))
		at.call(2.0, func(): print("SORTIE TEST %s: sat in seat %d" % [role, _sit_briefing()]))
		at.call(2.5, func():
			lobby.flow.set_phase("launch")
			Net.send_lounge("phase", {"phase": "launch"})
			Net._test_rtb = 45.0
			lobby.flow.set_ready(true))
		at.call(60.0, func():
			print("SORTIE TEST %s: FAIL (never launched: phase %s)" % [who, lobby.flow.phase])
			get_tree().quit())
		return s
	var st := {"seen": false, "rx": 0.0, "lines": 0, "done": false}
	for i in 220:
		at.call(1.0, func():
			if st["done"]:
				return
			var up := not Net.sorties.is_empty()
			if up and not st["seen"]:
				st["seen"] = true
				print("SORTIE TEST %s: a sortie is up (%s): opening the MISSION WATCH" % [role, str(Net.sorties.keys())])
				lobby._use("watch")
				for k in 5:
					await get_tree().create_timer(4.0).timeout
					var w := lobby.panel as MissionWatch
					if w == null:
						print("WATCH TEST %s: the terminal closed" % role)
						break
					st["rx"] = maxf(float(st["rx"]), w.rx_rate)
					st["lines"] = w._log.size()
					print("WATCH TEST %s: sortie %d, following %d, rx %.0f B/s, pilots %d, formations %d, loose %d, obj '%s', datalink %d lines, signal age %d ms" % [
						role, w.sortie_key, w.follow, w.rx_rate, (w.snap.get("pilots", []) as Array).size(), (w.snap.get("blobs", []) as Array).size(),
						int(w.snap.get("loose", 0)), w._obj, w._log.size(), Time.get_ticks_msec() - w._snap_ms])
					if k == 0:
						w.cycle(1)
						w._send_chat("Good luck out there. Bring them home.")  # (to the pilot's cockpit datalink)
					elif k == 1:
						w.area_mode = true
					elif k == 2:
						w.area_mode = false
						w.range_i = 0
						w.cycle(-1)
			elif not up and st["seen"]:
				st["done"] = true
				await get_tree().create_timer(3.0).timeout
				var good: bool = float(st["rx"]) > 0.0 and not lobby.net.others.is_empty()
				print("WATCH TEST %s: after the sortie: terminal open %s, recent results %s" % [role, lobby.panel is MissionWatch, str(Net.recent_results)])
				print("SORTIE TEST %s: %s - watched the sortie (feed up to %.0f B/s, %d datalink lines) and the flier is back: others %s" % [
					who, "PASS" if good else "FAIL", float(st["rx"]), int(st["lines"]), str(lobby.net.others.keys())])
				await get_tree().create_timer(8.0).timeout
				get_tree().quit())
	at.call(1.0, func():
		print("SORTIE TEST %s: FAIL (timeout: seen %s)" % [who, st["seen"]])
		get_tree().quit())
	return s


## CANCEL SORTIE. soloc (--iso-test-sortie=soloc:<dir>, offline): prime, sit, cancel mid-briefing, prime again, cancel
## in the launch countdown, no launch follows. hostc / clientc (tools/sortie_test.sh -m cancel): the client primes and
## the host cancels it; the host primes and the client is refused; the host cancels in the launch countdown and
## mid-briefing. CANCEL TEST <role>: PASS on each (and SORTIE TEST host / client: PASS for the shell's verdict).
func _cancel_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var fl: SortieFlow = lobby.flow
	var fails := []
	var check := func(what: String, good: bool):
		print("CANCEL TEST %s: %s %s  (primed %s phase %s leader %d countdown %.1f briefing lines %d)" % [role, what, "ok" if good else "FAILED",
			fl.primed, fl.phase, fl.leader, fl.countdown, lobby._brief_q.size()])
		if not good:
			fails.append(what)
	var done := func():
		print("CANCEL TEST %s: %s" % [role, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
		if role != "soloc":
			print("SORTIE TEST %s: %s" % ["host" if role == "hostc" else "client", "PASS" if fails.is_empty() else "FAIL"])
		get_tree().quit()
	if role == "soloc":
		at.call(0.5, func():
			Pilots.create("SOLO", "SOLO", Chibi.default_look())
			_close_panel()
			_enter()
			_prime_board("hunt_laser_v2")
			_sit_briefing())
		at.call(1.0, func(): fl.set_phase("briefing"))
		at.call(2.5, func():
			check.call("briefing on", fl.phase == "briefing")
			fl.cancel())
		at.call(0.4, func(): check.call("cancelled mid-briefing (the plotter gone)", not fl.primed and fl.phase == "idle" and lobby._plotter == null))
		at.call(4.0, func():
			lobby.board.host_prime(true)
			_close_panel())
		at.call(0.5, func():
			fl.set_phase("launch")
			fl.set_ready(true))
		at.call(1.0, func():
			check.call("countdown running", fl.countdown > 0.0)
			fl.cancel())
		at.call(0.3, func(): check.call("cancelled in the countdown", not fl.primed and fl.countdown < 0.0 and fl.phase == "idle"))
		at.call(5.0, func():
			check.call("no launch", lobby.is_inside_tree() and not fl.primed)
			done.call())
		return s
	var host := role == "hostc"
	Net.port = _test_port(7793)
	_open_steps(at, host)
	t[0] = 6.0 if host else 3.3  # (the shell starts the client ~2 s after the host: the client a little ahead of the host's moves)
	# 1. The client primes it; the host (not the leader) cancels it: allowed.
	at.call(0.0, func():
		if not host:
			_prime_board("hunt_laser_v2"))
	at.call(1.5, func(): _sit_briefing())
	at.call(1.5, func():
		check.call("primed by the client", fl.primed and fl.leader != (Net.my_slot if host else -99))
		if host:
			check.call("host may cancel", fl.cancel()))
	at.call(1.5, func(): check.call("scrubbed everywhere", not fl.primed and fl.phase == "idle" and fl.leader == -1))
	# 2. The host primes; the client tries to cancel: refused.
	at.call(1.0, func():
		if host:
			lobby.board.host_prime(true)
			_close_panel())
	at.call(1.5, func():
		if not host:
			check.call("client refused", not fl.cancel() and fl.primed))
	at.call(1.5, func(): check.call("still primed after the refusal", fl.primed))
	# 3. The launch countdown, then the host cancels it.
	at.call(0.5, func():
		if host:
			fl.set_phase("launch")
			Net.send_lounge("phase", {"phase": "launch"}))
	at.call(1.0, func(): fl.set_ready(true))
	at.call(1.2, func(): check.call("countdown running", fl.countdown > 0.0))
	at.call(0.3, func():
		if host:
			check.call("host cancels the countdown", fl.cancel()))
	at.call(1.0, func(): check.call("countdown scrubbed", not fl.primed and fl.countdown < 0.0))
	at.call(4.0, func(): check.call("no launch", lobby.is_inside_tree() and not fl.primed))
	# 4. The briefing: the host cancels mid-line.
	at.call(0.5, func():
		if host:
			lobby.board.host_prime(true)
			_close_panel())
	at.call(1.0, func():
		if host:
			Net.send_lounge("phase", {"phase": "briefing"})
			fl.set_phase("briefing"))
	at.call(2.5, func():
		check.call("briefing playing", fl.phase == "briefing")
		if host:
			fl.cancel())
	at.call(1.0, func(): check.call("briefing scrubbed", not fl.primed and fl.phase == "idle"))
	at.call(2.0, done)
	return s


## The multiplayer STORY LOCK (port 7795; hostlock / clientlock). The client: a story prime refused, a forged one
## ignored by everyone, a sortie primed (allowed) and cancelled. The host: its story refused while the client's sortie
## stands (one at a time), then primed; the seated client isn't counted for it; the host flies it alone, the client
## stays, Zero wing never about the online base. LOCK TEST lines; SORTIE TEST host / client: PASS / FAIL.
func _lock_steps() -> Array:
	var s := []
	var at := func(when: float, f: Callable): s.append([when, f])  # (absolute times on this copy's clock)
	var fails := []
	var ok := func(what: String, cond: bool):
		print("LOCK TEST %s %s: %s" % [role, "PASS" if cond else "FAIL", what])
		if not cond:
			fails.append(what)
	var fl: SortieFlow = lobby.flow
	Net.port = _test_port(7795)
	var host := role == "hostlock"
	var who := "host" if host else "client"
	if _sortie_round > 1:  # (the host, back from its story sortie)
		at.call(3.0, func():
			print("LOCK TEST host back: phase %s primed %s role %s others %s" % [fl.phase, fl.primed, Net.role, str(lobby.net.others.keys())])
			print("SORTIE TEST host: %s - flew the story alone and is back hosting" % ("PASS" if Net.role == "host" and not Net.in_sortie() else "FAIL")))
		at.call(12.0, func(): get_tree().quit())  # (the client checks the base again first)
		return s
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
		at.call(12.0, func(): ok.call("the host ignored a client's forged story prime", not (fl.primed and Game.mission_id == "story_02")))
		at.call(15.0, func():
			ok.call("the host sees the client's sortie primed (leader %d)" % fl.leader, fl.primed and Game.mission_id == "hunt_laser_v2" and fl.leader != Net.my_slot)
			_prime_board("story_02")
			ok.call("one at a time: the host can't prime its story over the client's sortie", fl.primed and Game.mission_id == "hunt_laser_v2" and fl.leader != Net.my_slot))
		at.call(21.0, func():
			ok.call("the board is clear again", not fl.primed)
			_prime_board("story_02")
			ok.call("the host primes Story Mission 2", fl.primed and Game.mission_id == "story_02" and fl.leader == Net.my_slot))
		at.call(29.0, func(): _sit_briefing())
		at.call(31.0, func():
			ok.call("the seated client isn't counted for the story (seated pilots %s)" % str(fl.seated_pilots()), fl.seated_pilots().is_empty())
			fl.set_phase("launch")
			Net.send_lounge("phase", {"phase": "launch"})
			Net._test_rtb = 12.0
			fl.set_ready(true))
		at.call(90.0, func():
			print("LOCK TEST host: FAIL (no launch)")
			print("SORTIE TEST host: FAIL")
			get_tree().quit())
		return s
	at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
	at.call(3.7, func():
		Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
		_close_panel()
		_enter())
	at.call(4.6, func():
		lobby.board.open()
		ok.call("the board opens on SORTIES (tab %s)" % lobby.board.tab, lobby.board.tab == "sortie")
		_close_panel())
	at.call(5.6, func():
		_prime_board("story_02")
		ok.call("priming a story mission is refused", not fl.primed))
	at.call(7.0, func():  # a forged prime of a story, straight onto the network: everyone ignores it
		Net.send_lounge("prime", {"on": true, "id": "story_02", "ai": true, "leader": Net.my_slot}))
	at.call(9.0, func():
		_prime_board("hunt_laser_v2")
		ok.call("priming a sortie is allowed (leader %d = me %d)" % [fl.leader, Net.my_slot], fl.primed and fl.leader == Net.my_slot))
	at.call(15.0, func():
		fl.cancel()
		ok.call("the client cancelled its sortie", not fl.primed))
	at.call(22.0, func():
		ok.call("the client sees the host's story primed", fl.primed and Game.mission_id == "story_02")
		_sit_briefing())
	at.call(24.0, func():
		fl.set_ready(true)
		ok.call("the client can't ready for the host's story", not fl.is_ready and not fl.readies.get(Net.my_slot, false)))
	at.call(38.0, func():
		print("LOCK TEST client: sorties %s, in the base %s, in_sortie %s, %s" % [str(Net.sorties.keys()), lobby.is_inside_tree(), Net.in_sortie(), _zero_state()])
		ok.call("the host flies its story alone; the client stays in the base", lobby.is_inside_tree() and not Net.in_sortie() and not Net.sorties.is_empty())
		ok.call("Zero wing is out with the host's story: not about the base", _zero_about() == 0))
	var back_seen := [false]
	for i in 70:  # once the host is back (its sortie over): still no Zero wing about the base
		at.call(40.0 + i, func():
			if back_seen[0] or not Net.sorties.is_empty():
				return
			back_seen[0] = true
			await get_tree().create_timer(3.0).timeout  # (the roster's check comes round)
			print("LOCK TEST client after the host is back: %s" % _zero_state())
			ok.call("Zero wing stays off the online base with the host back too (2026-12-11)", _zero_about() == 0)
			print("SORTIE TEST client: %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
			get_tree().quit())
	at.call(112.0, func():
		print("SORTIE TEST %s: FAIL (the host never came back)" % who)
		get_tree().quit())
	return s


## PROLOGUE I online (port 7796; hostkiri / clientkiri): the host primes it and sits; the prologue's Kirishima is the
## host (ChibiLobby.kirishima_is_player), so the flight's own Kirishima stays out of sight; the briefing proceeds. The
## client watches. KIRI TEST lines. (The old lounge also drew the host's seat as Kirishima on the client's screen: the
## iso base doesn't, so that line reports the gap instead of failing.) Nobody launches.
func _kiri_steps() -> Array:
	var s := []
	var at := func(when: float, f: Callable): s.append([when, f])
	var fails := []
	var ok := func(what: String, cond: bool):
		print("KIRI TEST %s %s: %s" % [role, "PASS" if cond else "FAIL", what])
		if not cond:
			fails.append(what)
	var fl: SortieFlow = lobby.flow
	Net.port = _test_port(7796)
	var host := role == "hostkiri"
	if host:
		at.call(0.3, func():
			Pilots.create("HOSTY", "HOST", Chibi.default_look())
			Net.host("HOSTY")
			_close_panel()
			_enter())
		at.call(8.0, func():
			_prime_board("prologue_01")
			ok.call("the host primes PROLOGUE I", fl.primed and Game.mission_id == "prologue_01"))
		at.call(20.0, func(): print("KIRI TEST host: sat in seat %d" % _sit_briefing()))
		at.call(21.0, func(): ok.call("I'm the prologue's Kirishima", lobby.kirishima_is_player()))
		at.call(22.0, func(): fl.set_ready(true))
		at.call(36.0, func():
			ok.call("the flight's own Kirishima is out of sight", _kiri_npc_hidden())
			ok.call("the briefing proceeds (phase %s)" % fl.phase, fl.phase in ["briefing", "launch"]))
		at.call(42.0, func():
			print("KIRI TEST host: %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
			print("SORTIE TEST host: %s" % ("PASS" if fails.is_empty() else "FAIL"))
			get_tree().quit())
		return s
	at.call(1.5, func(): Net.join("127.0.0.1", "CLIENTO"))
	at.call(3.7, func():
		Pilots.create("CLIENTO", "CLIENT", Chibi.default_look())
		_close_panel()
		_enter())
	at.call(18.0, func(): ok.call("the client sees PROLOGUE I primed by the host", fl.primed and Game.mission_id == "prologue_01" and fl.leader != Net.my_slot))
	at.call(26.0, func():
		print("KIRI TEST client NOT IN THE ISO BASE: the host's seat drawn as Kirishima on this screen (the old lounge's as_k)")
		ok.call("my own pilot stays mine here", not lobby.kirishima_is_player())
		ok.call("the flight's own Kirishima is about on my screen (the host isn't drawn as him here)", not _kiri_npc_hidden()))
	at.call(34.0, func(): ok.call("the briefing proceeds here too (phase %s)" % fl.phase, fl.phase in ["briefing", "launch"]))
	at.call(40.0, func():
		print("KIRI TEST client: %s" % ("PASS" if fails.is_empty() else "FAIL " + str(fails)))
		print("SORTIE TEST client: %s" % ("PASS" if fails.is_empty() else "FAIL"))
		get_tree().quit())
	return s


## The prologue flight's own Kirishima (IsoCast "s4") not in the flight here (IsoCast._spawn leaves him out when the
## player is him; the walkers' visible flag only says which room you're looking at).
func _kiri_npc_hidden() -> bool:
	if lobby.cast == null:
		return true
	var w = lobby.cast.walkers.get("s4")
	return w == null or not is_instance_valid(w)


# --- the lobby's own tests (ChibiLobby passes --lounge-test-<x>= and --briefing-test= on as --iso-test-lobby=) ---

## The old lounge's other members the shared tests call (Fallen, CharChat.board_talk_steps, pilot_mood_test,
## chat_round_test): answered from the iso base.
var primed: bool:
	get:
		return lobby.flow.primed
var phase: String:
	get:
		return lobby.flow.phase
var panel: Node:
	get:
		return lobby.panel
var romance:
	get:
		return lobby.romance
var tsf_term:
	get:
		return lobby.tsf_term
var _romance_test: String:
	get:
		return lobby._romance_test
	set(v):
		lobby._romance_test = v
var _liv := {}  # (the old lounge's livery for its hangar panels: the iso TsfTerminal keeps its own)
var pos := Vector2.ZERO  # (the old lounge's 2D spot: the iso base has none)
var me := Node2D.new()
var roster_npcs := self  # (pilot_mood_test asks the roster: the iso base's walkers don't wear mood words: npcs stays empty)
var npcs: Array = []


func refresh_moods() -> void:
	pass


func _host_prime(on: bool) -> void:
	lobby.board.host_prime(on)
	_close_panel()


func _photo_panel() -> void:
	lobby.tsf_term._photo_panel()


## A hold in the steps (see _process): true when cond() is.
func hold_until(cond: Callable) -> bool:
	return bool(cond.call())


func _exit_tree() -> void:
	if is_instance_valid(me) and me.get_parent() == null:
		me.free()


func _lobby_steps() -> Array:
	if role.begins_with("chatround-"):
		return load("res://scripts/chat_round_test.gd").steps(self, role.substr(10))
	if role.begins_with("briefing-"):
		return _briefing_steps(role.substr(9))
	match role:
		"fallen":
			return Fallen.test_steps(self)
		"boardtalk":
			return CharChat.board_talk_steps(self)
		"moods":
			return load("res://scripts/pilot_mood_test.gd").steps(self)
	push_error("IsoNetTests: no lobby test '%s'" % role)
	return []


## --briefing-test=<mission>:<dir> in the iso base: prime it, sit, ready; the captain runs the tactical plotter
## (BriefingScreen, ChibiLobby._plotter) once she's at the podium; every step shown (a shot each when windowed), one
## back, skip the rest: the launch phase follows and the plotter's gone. BRIEFING TEST <id>: PASS / FAIL. (The old
## lounge's checks on its 2D captain and guest figures aren't part of it.) <mission>+welcome: a newcomer waiting, Capt. Kurenai's
## welcome first. Each step: the figure talking is the one whose step it is, nobody else.
func _briefing_steps(id: String) -> Array:
	var welcome := id.ends_with("+welcome")
	id = id.trim_suffix("+welcome")
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var fl: SortieFlow = lobby.flow
	if not FileAccess.file_exists("res://data/missions/%s.json" % id):
		at.call(0.1, func():
			print("BRIEFING TEST %s: FAIL (no such mission)" % id)
			get_tree().quit(1))
		return s
	var st := {"n": 0, "back_ok": false, "mouths": [], "spoke": {}}
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		_close_panel()
		_enter()
		if welcome:
			var g := PilotGen.generated()
			if not g.is_empty():
				g[0]["new"] = true  # (test saves: Pilots._testing)
			print("BRIEFING welcome: newcomers %d" % PilotGen.newcomers().size()))
	at.call(0.4, func():
		_prime_board(id)
		print("BRIEFING %s primed %s (leader %d), sat in seat %d" % [id, fl.primed, fl.leader, _sit_briefing()]))  # (at once: a story's flight takes the chairs as it files in)
	at.call(1.0, func(): _shot("%s_room_before" % id))
	at.call(0.5, func(): fl.set_ready(true))
	at.call(0.0, hold_until.bind(func(): return lobby._plotter != null))  # (the flight files in, the captain to the podium)
	at.call(0.5, func():
		var b: BriefingScreen = lobby._plotter
		st["n"] = b.steps.size() if b != null else 0
		print("BRIEFING %s phase %s plotter %s, %d steps; briefer %s at the podium %s, ready %s, readies %s, seated %s" % [id, fl.phase, b != null, st["n"],
			lobby._briefer_name(), lobby._k_podium, fl.is_ready, str(fl.readies), lobby.flow_me_seated()])
		_shot("%s_00_boot" % id))
	var m: Dictionary = MissionBoard.load_mission(id)
	if SortieGen.is_template(m):
		m = SortieGen.load_mission(id)  # (a modular sortie: the briefing of the roll it's primed with)
	for i in (m.get("briefing", []) as Array).size() + (5 if welcome else 2):  # (+2: the plotter can add a step or two of its own)
		at.call(3.4, func():
			var b: BriefingScreen = lobby._plotter
			if b != null and i >= int(st["n"]):  # (spare slots: the last step held up for the back check)
				b._go(b.step, false)
				return
			if b == null or i >= int(st["n"]):
				return
			print("BRIEFING step %d/%d: %s  span %.0f  elems %d  dur %.1f  talking %s" % [i + 1, st["n"], b.steps[i].get("line", "-"), b._cam_span, b._elems.size(), b.dur, b._speaking()])
			if b._speaking() and lobby.brief_seen():
				var by := b.speaker_id()
				var boss: IsoWalker = lobby.kurenai if by == "kurenai" else lobby._briefer()
				st["spoke"][by] = true
				for w in [lobby.kurenai, lobby._briefer()]:
					if (w.talk_t > 0.0) != (w == boss):
						st["mouths"].append("step %d is %s's: %s %s" % [i + 1, by, "Capt. Kurenai" if w == lobby.kurenai else lobby._briefer_name(), "talking" if w.talk_t > 0.0 else "not talking"])
			await _shot("%s_%02d" % [id, i + 1])  # (the picture first: it's taken at the frame's end, and showed the next step)
			if i < int(st["n"]) - 1 and b.step <= i:
				b.next()
			elif i == int(st["n"]) - 1:
				b._go(b.step, false))  # (the last step held up for the back check: its own clock would end the briefing)
	at.call(0.1, func():
		var b: BriefingScreen = lobby._plotter
		if b:
			b.back())
	at.call(1.0, func():
		var b: BriefingScreen = lobby._plotter
		st["back_ok"] = b != null and b.step == int(st["n"]) - 2
		if b:
			b.skip_all()
		print("BRIEFING back ok %s" % st["back_ok"]))
	at.call(0.0, hold_until.bind(func(): return fl.phase == "launch" and lobby._plotter == null))
	at.call(1.0, func():
		_shot("%s_after" % id)
		print("BRIEFING who spoke: %s; the wrong figure talking: %s" % [", ".join(PackedStringArray((st["spoke"] as Dictionary).keys())), str(st["mouths"]) if not (st["mouths"] as Array).is_empty() else "never"])
		var good: bool = (st["mouths"] as Array).is_empty() and bool(st["back_ok"]) and int(st["n"]) > 0 and fl.phase == "launch" and lobby._plotter == null
		print("BRIEFING TEST %s: %s (steps %d, phase %s)" % [id, "PASS" if good else "FAIL", st["n"], fl.phase])
		get_tree().quit(0 if good else 1))
	return s
