class_name IsoGamesHost
extends Node
## The old lounge's games and terminals in the iso base (the lounge port, phase 6: docs/lobby_iso_port_plan.md): 8-ball
## POOL (PoolGame), BETA-BASH (LoungeBetaBash) and the CRT terminal (LoungeAmenities.CrtTerminal) were written against
## the lounge's own members; this is the lounge as they see it, answered from the iso base (L): its panels, its sortie,
## the roster pilots nearby as the opponents they pick (their positions in the lounge's pixels, 1 m = 100 px, as
## LoungeBase3D maps them), the chat log their table talk lands in. Online, `others` is the other humans (IsoNet keeps
## it: their hello as "data", their chair as "sitting"); the pool table invites them, the card table challenges those
## sat at it.

var L  # the iso base (scripts/chibi_lobby.gd)
var others := {}  # slot -> {"data": their hello, "area": "lounge", "sitting": their chair (ChibiLobby._seats) or -1}
var area := "lounge"
var MAPS := {"lounge": {}}
var roster_npcs := self  # (the games ask the roster for npcs and _say: this answers)
var npcs: Array = []  # [{"spr": a Node2D at the pilot's spot, "member", "seat", "walker"}]
var _chat_lines: Array = []
var chat_log: Label
var bb: LoungeBetaBash
# (the green-screen ARCHIVE's state: LobbyPanels.open_archive)
var _lore: Array = []
var _arch_cat := 0
var _arch_page := 0
var _arch_list: VBoxContainer
var _arch_title: Label
var _arch_body: Label
var _arch_graphic: LoreGraphic
var _bm_i := 0
var _bm_card: BetaBashCard
var _bm_label: Label
var _proxies: Array[Node2D] = []
var crt: LoungeAmenities.CrtTerminal

var pos: Vector2:
	get:
		return _px(L.her.position)
var ui: CanvasLayer:
	get:
		return L._ui
var panel: Node:
	get:
		return L.panel
	set(v):
		L.panel = v
var primed: bool:
	get:
		return L.flow.primed


func _init(lobby) -> void:
	L = lobby
	name = "IsoGamesHost"


func _ready() -> void:
	chat_log = Label.new()
	chat_log.add_theme_font_override("font", Game.font)
	chat_log.add_theme_font_size_override("font_size", 15)
	chat_log.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	chat_log.add_theme_color_override("font_outline_color", Color.BLACK)
	chat_log.add_theme_constant_override("outline_size", 5)
	chat_log.position = Vector2(16, 120)
	L._ui.add_child(chat_log)
	bb = LoungeBetaBash.new(self)


func _process(d: float) -> void:
	chat_log.modulate.a = maxf(0.0, chat_log.modulate.a - d * 0.08)
	bb.update(d)


## A terminal or game of its own up (the CRT is its own layer, not the lobby's panel): she stays put.
func busy() -> bool:
	return crt != null


static func _px(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) * 100.0


## The roster pilots in her room, as the games' npcs (nearest first is theirs to sort).
func _gather(table_at: Vector3) -> void:
	for n in _proxies:
		n.free()
	_proxies.clear()
	npcs.clear()
	for w: IsoWalker in L.roster.npcs.values():
		if L.room_of(w.position) != L.room:
			continue
		var n := Node2D.new()
		n.position = _px(w.position)
		_proxies.append(n)
		npcs.append({"spr": n, "member": w.get_meta("member"), "seat": -1, "walker": w})
	MAPS["lounge"]["pool"] = _px(table_at)
	# (the humans sat at this table: the old lounge's card-table seats, as BETA-BASH looks for them)
	for s in others:
		var si := int(L.net.others.get(s, {}).get("seat", -1)) if L.net != null else -1
		var at_table := si >= 0 and (L._seats[si][0] as Vector3).distance_to(table_at) < 2.2 and not LobbyLayout.SEAT_CARDS.is_empty()
		others[s]["sitting"] = int(LobbyLayout.SEAT_CARDS[0]) if at_table else -1


func _exit_tree() -> void:
	for n in _proxies:
		n.free()
	_proxies.clear()


## A line in the chat log (typed chat, the games' table talk).
func log_line(text: String) -> void:
	_chat_lines.append([text, Time.get_ticks_msec()])
	while _chat_lines.size() > 6:
		_chat_lines.pop_front()
	chat_log.text = "
".join(_chat_lines.map(func(l): return l[0]))
	chat_log.modulate.a = 1.0


func _say(npc: Dictionary, line: String) -> void:
	var w: IsoWalker = npc.get("walker")
	if is_instance_valid(w):
		w.say(line)


func open_pool(table_at: Vector3) -> void:
	_gather(table_at)
	PoolGame.open_at_table(self, [], _px(table_at))


## PING-PONG (scripts/ping_pong.gd): against the roster pilot in the room nearest the table, else a mechanic.
func open_pingpong(table_at: Vector3) -> void:
	_gather(table_at)
	var at := _px(table_at)
	npcs.sort_custom(func(a, b): return at.distance_to((a["spr"] as Node2D).position) < at.distance_to((b["spr"] as Node2D).position))
	var pp := PingPong.new()
	pp.host = self
	if npcs.is_empty():
		pp.opp = {"name": "Sgt. Oda (mechanic)", "look": {}, "skill": 0.55, "walker": null}
	else:
		var mem: Dictionary = npcs[0]["member"]
		var h := absi(hash(String(mem.get("id", mem.get("name", ""))))) % 1000 / 1000.0
		pp.opp = {"name": PilotGen.display(mem), "look": mem.get("look", {}), "skill": 0.6 + 0.3 * h, "walker": npcs[0]["walker"]}
	pp.me_name = String(Pilots.me.get("callsign", "")) if String(Pilots.me.get("callsign", "")) != "" else String(Pilots.me.get("name", "YOU"))
	pp.me_look = Pilots.me.get("look", {})
	L._close_panel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pp.set_meta("closable", true)
	L._ui.add_child(pp)
	L.panel = pp
	pp.closed.connect(L._close_panel)


func open_cards(table_at: Vector3) -> void:
	_gather(table_at)
	bb.open_menu()


func open_crt() -> void:
	if crt != null:
		return
	crt = LoungeAmenities.CrtTerminal.new()
	crt.lounge = self
	L.add_child(crt)
	crt.closed.connect(func(): crt = null)


# --- the lounge's members the games call ---

func _panel(title: String, closable: bool) -> Control:
	return L._panel(title, closable)


func _label(t: String, size: int, col: Color) -> Label:
	return L._label(t, size, col)


func _button(t: String, cb: Callable) -> Button:
	return L._button(t, cb)


func _small_button(t: String, cb: Callable) -> Button:
	return L._small_button(t, cb)


func _close_panel() -> void:
	L._close_panel()


func _open_archive() -> void:
	LobbyPanels.open_archive(self)


func _open_watch() -> void:
	L._use("watch")


func open_recruitment(tab := "recruit") -> void:
	L.open_recruitment(tab)


# (the online tests' runner: PoolGame's test steps, run by IsoNetTests on this clock)
var _test_t := 0.0


func _test_port(fixed: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			return int(a.substr(7))
	return fixed


func _enter() -> void:
	L._enter_pilot()


func _shot(_n: String) -> void:
	pass  # (headless: no pixels)


## The BETA-BASH card binder: every card, owned or locked.
func _open_cards() -> void:
	var p := _panel("BETA-BASH  /  ベータバッシュ", true)
	p.set_meta("cards", true)
	p.position = Vector2(400, 20)
	var box: VBoxContainer = p.get_meta("box")
	_bm_card = BetaBashCard.new()
	_bm_card.custom_minimum_size = Vector2(320, 450)
	box.add_child(_bm_card)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_button("<", func(): _cards_flip(-1)))
	_bm_label = _label("", 14, Color(0.6, 0.9, 1.0))
	_bm_label.custom_minimum_size = Vector2(110, 0)
	_bm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_bm_label)
	row.add_child(_button(">", func(): _cards_flip(1)))
	row.add_child(_button("CLOSE", _close_panel))
	_cards_flip(0)


func _cards_flip(by: int) -> void:
	if _bm_card == null or not is_instance_valid(_bm_card):
		return
	var cards: Array = BetaBash.cards()
	_bm_i = (_bm_i + by + cards.size()) % cards.size()
	var owned := BetaBash.owns(String(cards[_bm_i]["id"]))
	_bm_card.show_card(cards[_bm_i], BetaBash.elements(), not owned)
	_bm_label.text = "%d / %d%s" % [_bm_i + 1, cards.size(), "" if owned else "  LOCKED"]
