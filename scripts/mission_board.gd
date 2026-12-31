class_name MissionBoard
extends RefCounted
## THE MISSION BOARD (the lounge port, phase 4: docs/lobby_iso_port_plan.md): pick, configure (DIFFICULTY, MAP,
## FLIGHT CALLSIGN, WING) and prime a sortie; drawn out of lounge.gd so the old lounge and the iso base share it. The
## sortie's rules and state are SortieFlow's (L.flow).
##
## The lobby (L) provides: flow (SortieFlow), mission (the selected / primed mission), panel (the open panel), the
## panel helpers _panel / _label / _button / _small_button / _close_panel, _say, _prime(on, ai, snap),
## _sortie_compile(), _is_modular(), _reseat_mates(), _mate_def(slot), _cancel_sortie(), WINGMATES, and
## board_mission_shown() (the selected mission changed: the projector / screen follows).

const Ops = preload("res://scripts/custom_missions/variant.gd")  # (custom missions: the CUSTOM MISSIONS tab)
const WatchAlong := preload("res://scripts/watch_along.gd")
const GRADE_COLOURS := {"S": Color(1, 0.3, 0.3), "A": Color(1, 0.5, 0.25), "B": Color(1, 0.8, 0.3), "C": Color(0.5, 1, 0.5), "D": Color(0.5, 0.85, 1), "E": Color(0.7, 0.75, 0.85)}
const BOARD_TABS := [["story", "STORY  /  本編"], ["training", "TRAINING  /  訓練"], ["sortie", "SORTIES  /  出撃"], ["custom", "CUSTOM MISSIONS"],
	["recruit", "RECRUITMENT  /  補充"], ["flight2", "FLIGHT 2  /  第2小隊"]]  # (the last two: the wing's, scripts/board_wing_tabs.gd)

var L: Object
var board_id := ""  # the mission the board is showing
var note := ""  # a one-off line on the board (a cancel refused)
var tab := ""  # the board's list: "story" (the campaign, tutorials), "training" (the simulator), "sortie" (repeatable ops) or "custom" (CUSTOM MISSIONS)
static var tab_last := ""  # the tab last picked (the board reopens on it: the lounge is rebuilt after a sortie)
var wing_sel := 0  # the slot whose pick list is open on the board (0 = none)
var flight_open := false  # the FLIGHT CALLSIGN's pick list is open on the board
## CUSTOM MISSIONS, a tab of their own (the Developer 2026-12-22: "so its a bit more obvious what you are playing, e.g. custom missions
## the player has downloaded or created appear in a logical place"; a row on each sortie's page before): what's picked there, a
## file's path or "map:<mission id>" (AN OPEN MAP, empty), "" on any other tab. So SORTIES always flies the game's own. The
## prime puts it in the roll it sends: every machine flies it, with or without the file.
static var custom := ""
static var custom_base := ""  # the mission it's made from ("": the file can't be flown)
static var custom_was := ""  # the last one picked (the tab opens on it again)
static var shelf := ""  # A MOD'S OWN TAB (Mods.mission_tabs): CUSTOM MISSIONS with that mod's alone, its id; "": the whole list
var custom_issue := ""  # why the picked file can't be flown
var _custom_seen := ""  # the pick as it was last checked: the file and its time (edited or replaced since: checked again)


func _init(lobby: Object = null) -> void:
	L = lobby
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--prime-test="):  # (tests, perf 2026-12-01: the board shows this sortie 6 s in and primes it 3 s later; PRIME TIMES lines)
			var id := a.substr(13)
			var tree := Engine.get_main_loop() as SceneTree
			tree.create_timer(6.0).timeout.connect(func(): view(id))
			tree.create_timer(9.0).timeout.connect(func(): host_prime(true))


# (the lobby's, typed)
var flow: SortieFlow:
	get:
		return L.flow
var mission: Dictionary:
	get:
		return L.mission
	set(v):
		L.mission = v
var panel: Node:
	get:
		return L.panel


func _label(t: String, size: int, col: Color) -> Label:
	return L._label(t, size, col)


func _button(t: String, cb: Callable) -> Button:
	return L._button(t, cb)


func _small_button(t: String, cb: Callable) -> Button:
	return L._small_button(t, cb)


func _panel(title: String, closable: bool) -> Control:
	return L._panel(title, closable)


func _close_panel() -> void:
	L._close_panel()

## May this machine change the WING now? Before priming (whoever primes it leads it), or the leader
## of the primed sortie until the launch countdown.
func wing_editable(shown: Dictionary) -> bool:
	if not flow.wing_open(shown) or flow.story_locked(shown) or prologue_lock(shown) != "":
		return false
	return not flow.primed or (flow.is_leader() and flow.countdown < 0.0)

## May the FLIGHT CALLSIGN be changed on the board? Whoever may change the WING; and a story that
## lets the player choose its flight ("flight_pick": Story Mission 2) has no WING, so the same rule.
func flight_editable(shown: Dictionary) -> bool:
	if wing_editable(shown):
		return true
	if flow.wing_open(shown) or not Radio.flight_pickable(String(shown.get("id", Game.mission_id))):
		return false
	if flow.story_locked(shown) or prologue_lock(shown) != "":
		return false
	return not flow.primed or (flow.is_leader() and flow.countdown < 0.0)

## The board: pick `id` ("" = leave it empty) for slot s.
func wing_pick(s: int, id: String) -> void:
	var why := PilotGen.set_pick(flow.wing_slots(), s, id, flow.wing_alone())
	if why != "":
		note = why
		LogBatch.out("WING pick refused: slot %d <- %s: %s" % [s, id, why])
	else:
		wing_sel = 0
		if flow.primed:
			Net.send_lounge("wing", {"wing": PilotGen.picks_wire(), "flight": Game.flight_callsign})
			L._reseat_mates()
	if panel != null:
		open()
		wing_focus(s)

func wing_focus(s: int) -> void:
	if panel == null:
		return
	var want := "wing_pick_0" if wing_sel > 0 else "wing_slot_%d" % s
	var n := panel.find_child(want, true, false)
	if n is Control:
		(n as Control).grab_focus.call_deferred()

## A heart if I'm dating them (Zero wing or a generated pilot); NEW for a recruit not yet welcomed (waiting in the briefing room: pickable).
func wing_heart(m: Dictionary) -> String:
	return ("  ♥" if Romance.stage_with(PilotGen.chat_id(m)) == "dating" else "") + ("  NEW" if bool(m.get("new", false)) else "")

## A roster pilot on the board: CALLSIGN  Full Name   n SORTIES  n KILLS  (and a heart: dating her).
func wing_line(m: Dictionary) -> String:
	if m.is_empty():
		return "(EMPTY)"
	if PilotGen.is_merc(m):
		return "%s   %s   ACE   MERC: THIS SORTIE ONLY" % [PilotGen.shown_callsign(m), PilotGen.full_name(m)]
	var nm := PilotGen.full_name(m)
	if m.has("zero"):
		nm = "%s %02d" % [String(PilotGen.ZERO[String(m["zero"])]["rank"]), int(PilotGen.ZERO[String(m["zero"])]["slot"])]
	elif CustomPilots.name_of(m) != "":
		nm = String(m.get("rank", ""))  # (a player's own character: the name's there already)
	return "%s   %s   %s   %d SORTIES  %d KILLS%s" % [PilotGen.shown_callsign(m), nm, PilotRanks.name(PilotRanks.of(m)), int(m.get("sorties", 0)), int(m.get("kills", 0)), wing_heart(m)]

func wing_face(m: Dictionary) -> Texture2D:
	if m.is_empty():
		return null
	if m.has("zero"):
		var own := CustomPilots.face(String(m["id"]))
		if own != null:
			return own
		var path := "res://assets/portraits/0%d.png" % int(PilotGen.ZERO[String(m["zero"])]["slot"])
		if ResourceLoader.exists(path):
			return load(path)
	return PilotPortrait.texture(m["look"])

func wing_button(t: String, face: Texture2D, cb: Callable) -> Button:
	var b := _small_button(t, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.icon = face
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 34)
	b.custom_minimum_size = Vector2(0, 38)
	return b

## The type's grades for a mission ({}: a fixed mission, no DIFFICULTY choice).
func grade_table(m: Dictionary) -> Dictionary:
	return SortieGen.grade_table(String(m["sortie"])) if SortieGen.is_template(m) else {}

## The grade letter shown for a mission: a primed sortie's roll, else this board's pick (the type's
## default), else a fixed mission's own "difficulty".
func grade_letter(m: Dictionary) -> String:
	if grade_table(m).is_empty():
		return String(m.get("difficulty", "?"))
	var id := String(m.get("id", ""))
	if flow.primed and id == Game.mission_id and String(SortieGen.rolls.get(id, {}).get("grade", "")) != "":
		return String(SortieGen.rolls[id]["grade"])
	return SortieGen.grade_of(id)

## May this machine change the grade? Before it's primed (whoever primes leads it); primed, it's the
## roll's: read-only for everyone (cancel to change it).
func grade_editable(shown: Dictionary) -> bool:
	return not flow.primed and not flow.story_locked(shown) and prologue_lock(shown) == ""

func grade_pick(id: String, g: String) -> void:
	if not SortieGen.choose_grade(id, g):
		note = "%s TIER is not offered for this sortie." % g
	LogBatch.out("DIFFICULTY %s: %s TIER" % [id, SortieGen.grade_of(id)])
	if panel != null:
		open()

## The board's DIFFICULTY row (under CONFIGURATION).
func board_grade(info: VBoxContainer, shown: Dictionary) -> void:
	var row := HBoxContainer.new()
	info.add_child(row)
	var dl := _label("DIFFICULTY", 14, Color(0.75, 0.85, 0.95))
	dl.custom_minimum_size = Vector2(170, 0)
	row.add_child(dl)
	var gt := grade_table(shown)
	if gt.is_empty():
		row.add_child(_label("STANDARD  (this mission's grade is fixed)", 14, Color(0.6, 0.65, 0.7)))
		return
	var id := String(shown.get("id", ""))
	if SortieGen.grade_rolled(id):  # (LASERJAGD (NEW) rolls its own grade on launch, by the flight's experience: scripts/sortie_grade.gd; no picker)
		row.add_child(_label("THREAT: ROLLED ON LAUNCH  (the flight's experience weighs it; Command briefs an estimate)", 14, Color(0.95, 0.75, 0.4)))
		return
	var cur := grade_letter(shown)
	var edit := grade_editable(shown)
	for g in gt.get("order", []):
		var ok := SortieGen.grade_allowed(gt, String(g))
		var b := _small_button(("> " if String(g) == cur else "  ") + String(g) + "  ", grade_pick.bind(id, String(g)))
		b.name = "grade_" + String(g)
		b.disabled = not ok or not edit
		b.tooltip_text = String(gt[g].get("desc", "")) if ok else String(gt[g].get("why", "Not offered for this sortie."))
		if ok and String(g) == cur:
			b.add_theme_color_override("font_color", GRADE_COLOURS.get(String(g), Color.WHITE))
			b.add_theme_color_override("font_disabled_color", GRADE_COLOURS.get(String(g), Color.WHITE))
		row.add_child(b)
	if not edit:
		row.add_child(_label("  (the sortie's leader picked it)" if flow.primed and not flow.is_leader() else ("  (primed: cancel to change)" if flow.primed else ""), 12, Color(0.6, 0.6, 0.6)))
	var desc := _label("%s TIER:  %s" % [cur, String(gt.get(cur, {}).get("desc", ""))], 13, GRADE_COLOURS.get(cur, Color.WHITE))
	desc.name = "grade_desc"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(560, 0)
	info.add_child(desc)

## --- the MAP (the MISSION BOARD, beside the DIFFICULTY; the Developer 2026-10-19: "for sorties, need an option
## to choose which map the mission takes place on"): RANDOM (the template's weighted roll, the default) or one of
## the maps the sortie flies (SortieGen.map_options; the ones it doesn't fly not shown). It forces the roll's zone
## (the same "zone" key --sortie-roll takes); everything else stays seeded and weighted. It rides in the roll
## (the prime message: "map"), so the lobby sees the leader's, read-only; kept per sortie for the session.
## What's picked on mission `id`: the custom mission's key, or "" (the sortie itself).
static func custom_of(id: String) -> String:
	return custom if custom != "" and custom_base == id else ""

## The board picks a custom mission: a file, or "map:<id>" (an open map, empty). A file that can't be flown stays picked, with
## the reason on its page and no PRIME.
func custom_pick(key: String) -> void:
	_custom_set(key)
	if panel != null and panel.has_meta("board"):
		open()

func _custom_set(key: String) -> void:
	_custom_seen = _custom_stamp(key)
	custom = key
	custom_was = key
	custom_issue = ""
	custom_base = key.substr(4)
	if not key.begins_with("map:"):
		var d: Dictionary = Ops.load_doc(key)
		custom_issue = Ops.check(d)
		custom_base = String(d["base"]) if custom_issue == "" else ""
	LogBatch.out("CUSTOM MISSION picked: %s%s" % [key, "" if custom_issue == "" else "  (%s)" % custom_issue])
	tab = "custom"
	tab_last = tab
	wing_sel = 0
	if custom_base != "" and not flow.primed:
		board_id = custom_base
		Game.mission_id = custom_base
		mission = load_mission(custom_base)
		if SortieGen.is_template(mission):
			SortieGen.warm(String(mission["sortie"]))
		L.board_mission_shown()

func _custom_stamp(key: String) -> String:
	return "%s %d" % [key, 0 if key.begins_with("map:") else FileAccess.get_modified_time(key)]

## The mission's name on the ready room's screen: the custom mission picked, or the mission itself.
func slide_name() -> String:
	return String(custom_doc().get("title", "")) if not flow.primed and custom_of(Game.mission_id) != "" else String(mission.get("name", ""))

## (tests, --sortie-op=) `path` flown on mission `id`; "": the sortie itself.
func orders_pick(id: String, path: String) -> void:
	if path == "":
		view(id)
	else:
		custom_pick(path)

## The custom mission of the primed sortie (from the roll that went out: a guest may not have the leader's file), or the one
## picked: {} if none.
func custom_doc() -> Dictionary:
	if flow.primed:
		var r: Dictionary = SortieGen.rolls.get(Game.mission_id, {})
		if not r.get("variant") is Dictionary:
			return {}
		var ch: Dictionary = (r["variant"] as Dictionary).duplicate()
		var t := String(ch.get("title", ""))
		var own := {"author": String(ch.get("author", "")), "briefing": String(ch.get("briefing", ""))}
		for k in Ops.ROLL_KEYS:
			ch.erase(k)
		return own.merged({"title": t, "base": Game.mission_id, "zone": String(r.get("zone", "")), "grade": String(r.get("grade", "")), "changes": ch})
	if custom.begins_with("map:"):
		return Ops.new_doc(custom.substr(4))
	return Ops.load_doc(custom) if custom != "" else {}

## Its page on the board: the mission it's made from (its art, its flight, its wing) under its own name and its own words.
func custom_shown() -> Dictionary:
	var doc := custom_doc()
	var id := String(doc.get("base", ""))
	var known := not Ops.base(id).is_empty()
	var m: Dictionary = load_mission(id).duplicate() if known else {}
	m["custom"] = true
	m["name"] = String(doc.get("title", custom.get_file().get_basename()))
	m["name_ja"] = ""
	m["params"] = []
	if custom_issue != "" and not flow.primed:
		m["description"] = ""
	elif is_open_map(m) and (doc.get("changes", {}) as Dictionary).is_empty():
		m["custom_kind"] = "OPEN MAP"
	elif known:
		var sm := Ops.summary(doc)
		m["custom_on"] = sm[0]
		m["description"] = sm[1]
		m["custom_by"] = Lang.t("BY %s") % String(doc["author"]) if doc.get("author") is String and String(doc["author"]).strip_edges() != "" else ""
		if doc.get("briefing") is String and String(doc["briefing"]).strip_edges() != "":
			m["description"] = "\n".join(Ops.brief_lines(String(doc["briefing"]))) + "\n\n" + sm[1]  # (their own words first)
	return m

## The CUSTOM MISSIONS tab's list: the player's own, their mods', the game's examples, and the open maps with nothing on them.
func custom_list(list: VBoxContainer) -> void:
	var head := func(box: VBoxContainer, t: String): box.add_child(_label(t, 13, Color(1, 0.7, 0.3)))
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()  # (many missions: they scroll, the board keeps its size)
	scroll.name = "custom_list"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(0, 470)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	list.add_child(scroll)
	var up := String(custom_doc().get("title", "")) if flow.primed else ""  # (the primed one stays marked, by its name: a guest's list has it if they have the file)
	var add := func(key: String, title: String):
		var on := title == up if flow.primed else custom == key
		var b := _button(("> " if on else "") + title, custom_pick.bind(key))
		b.name = "custom_" + key.get_file().get_basename().validate_node_name()
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = flow.primed
		if on:
			b.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
			b.add_theme_color_override("font_disabled_color", Color(1, 0.8, 0.35))
		rows.add_child(b)
	for sh in Ops.shelves(shelf):
		if sh[1].is_empty() and sh[0] != "YOURS":
			continue
		head.call(rows, sh[0] if sh[0] != "YOURS" else "YOURS  (made or downloaded)")
		if sh[1].is_empty():
			var none := _label("None yet. Make one in DEVELOPER MENU > MISSION BUILDER, or put one you've downloaded in the missions folder.", 13, Color(0.75, 0.85, 0.95, 0.8))
			none.name = "custom_none"
			none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			none.custom_minimum_size = Vector2(400, 0)
			rows.add_child(none)
		for p in sh[1]:
			add.call(p, String(Ops.load_doc(p).get("title", p.get_file().get_basename())))
	if shelf != "":
		return  # (a mod's own tab: its missions and nothing else)
	head.call(rows, "OPEN MAPS  (no BETA)")
	for m in open_maps():
		add.call("map:" + String(m["id"]), String(m["name"]))
	var fb := _small_button("OPEN MISSIONS FOLDER", Ops.open_folder)
	fb.name = "custom_folder"
	fb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	list.add_child(fb)

## The tab opened with nothing picked: the last one picked if it's still there, else the first on the list.
func custom_first() -> String:
	var keys := []
	for sh in Ops.shelves(shelf):
		keys.append_array(sh[1])
	for m in (open_maps() if shelf == "" else []):
		keys.append("map:" + String(m["id"]))
	return custom_was if keys.has(custom_was) else (String(keys[0]) if not keys.is_empty() else "")

## A custom mission is off the record, no medals and no fates (after_action.gd, main_debrief.gd; the Developer 2026-12-21:
## "Add it as written"): its page says so before the wing flies it. It pays credits and drops since 2026-12-22 (_custom_rewards).
func _off_record(info: VBoxContainer) -> void:
	var l := _label("OFF THE RECORD: nobody dies, no medals. You still earn XP, credits and cards.", 13, Color(0.75, 0.85, 0.95, 0.8))
	l.name = "orders_off_record"
	info.add_child(l)

## Online, a custom co-op mission primed: each pilot's own FLY or WATCH (scripts/watch_along.gd), till it launches.
func _watch_row(box: Control) -> void:
	var why := WatchAlong.offered(mission)
	if why == "-":
		return
	var r := HBoxContainer.new()
	r.name = "watch_row"
	r.add_theme_constant_override("separation", 8)
	box.add_child(r)
	var l := _label("YOU", 14, Color(0.75, 0.85, 0.95))
	l.custom_minimum_size = Vector2(60, 0)
	r.add_child(l)
	var fly := _small_button(("" if WatchAlong.wants else "> ") + "FLY", func(): WatchAlong.choose(false); open())
	fly.name = "watch_off"
	r.add_child(fly)
	var w := _small_button(("> " if WatchAlong.wants else "") + "WATCH", func(): WatchAlong.choose(true); open())
	w.name = "watch_on"
	w.disabled = why != ""
	r.add_child(w)
	r.add_child(_label(why if why != "" else "WATCH: your TSF flies itself and you get the free camera. %s takes the controls. You earn nothing." % KeyBinds.short("free_camera"), 13, Color(0.75, 0.85, 0.95, 0.8)))
	if WatchAlong.names() != "":
		var n := _label("WATCHING: %s" % WatchAlong.names(), 13, Color(1, 0.8, 0.35))
		n.name = "watch_names"
		box.add_child(n)

## The prime's roll for what the board has picked: a custom mission's own (Ops.roll_for), or a fresh one after a custom mission
## was flown before (the standard sortie never inherits its roll). False: it can't be flown.
func orders_roll(id: String) -> bool:
	if custom != "" and custom_issue != "":
		note = custom_issue
		return false
	var key := custom_of(id)
	if key == "":
		if (SortieGen.rolls.get(id, {}) as Dictionary).get("variant") is Dictionary:
			SortieGen.forget(id)
		return true
	var d := custom_doc()
	var issue := Ops.check(d)
	if issue != "":
		note = issue
		return false
	SortieGen.rolls[id] = Ops.roll_for(d)  # (an open map: no changes, so named as the map, and off the record as any)
	return true

func map_pick(id: String, z: String) -> void:
	if not SortieGen.choose_map(id, z):
		note = "That map is not offered for this sortie."
	LogBatch.out("MAP %s: %s" % [id, SortieGen.map_of(id) if SortieGen.map_of(id) != "" else "RANDOM"])
	if panel != null and panel.has_meta("board"):
		open()
		var n := panel.find_child("map_" + (z if z != "" else "random"), true, false)
		if n is Control:
			(n as Control).grab_focus.call_deferred()

func board_map(info: VBoxContainer, shown: Dictionary) -> void:
	# (only the maps the sortie flies, 2026-12-01 report "remove unavailable maps from the selector if they arent used
	# for a mission type": they were all listed, the rest greyed out with a reason; one map: its name, no choice)
	var opts := SortieGen.map_options(String(shown.get("id", ""))).filter(func(o): return bool(o["ok"]))
	if opts.is_empty():
		return  # (a fixed mission flies its own map)
	var id := String(shown.get("id", ""))
	var row := HBoxContainer.new()
	row.name = "map_row"
	info.add_child(row)
	var ml := _label("MAP", 14, Color(0.75, 0.85, 0.95))
	ml.custom_minimum_size = Vector2(170, 0)
	row.add_child(ml)
	if opts.size() == 1:
		row.add_child(_label(String(opts[0]["name"]), 14, Color(1, 0.8, 0.35)))
		return
	var edit := grade_editable(shown)
	var cur := SortieGen.map_of(id)
	var rolled := ""
	if flow.primed and id == Game.mission_id:
		cur = String(SortieGen.rolls.get(id, {}).get("map", cur))
		rolled = String(SortieGen.rolls.get(id, {}).get("zone", ""))
	var rb := _small_button(("> " if cur == "" else "  ") + "RANDOM  ", map_pick.bind(id, ""))
	rb.name = "map_random"
	rb.disabled = not edit
	rb.tooltip_text = "Any map this sortie flies, rolled when it's primed" + ((" (rolled: %s)" % rolled.to_upper()) if rolled != "" and cur == "" else "")
	if cur == "":
		rb.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
		rb.add_theme_color_override("font_disabled_color", Color(1, 0.8, 0.35))
	row.add_child(rb)
	for o in opts:
		var z := String(o["zone"])
		var b := _small_button(("> " if cur == z else "  ") + String(o["name"]) + "  ", map_pick.bind(id, z))
		b.name = "map_" + z
		b.disabled = not bool(o["ok"]) or not edit
		b.tooltip_text = String(o["why"]) if not bool(o["ok"]) else "Fly it on the %s" % String(o["name"])
		if bool(o["ok"]) and cur == z:
			b.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
			b.add_theme_color_override("font_disabled_color", Color(1, 0.8, 0.35))
		row.add_child(b)
	if flow.primed and id == Game.mission_id and rolled != "":
		row.add_child(_label("  (%s)" % rolled.to_upper(), 12, Color(0.6, 0.6, 0.6)))

## A flight callsign from the wire or the board: one of the choices, or "" (the sortie's default).
func apply_flight(v) -> void:
	var f := String(v).to_upper() if v is String else ""
	if f == "" or f in Radio.flight_choices():
		Game.flight_callsign = f

## The board: fly the sortie as `f` (whoever may change the WING may change this).
func flight_pick(f: String) -> void:
	if not flight_editable(mission if flow.primed else load_mission(board_id if board_id != "" else Game.mission_id)):
		return
	apply_flight(f)
	flight_open = false
	LogBatch.out("FLIGHT CALLSIGN picked: %s" % Game.flight_callsign)
	if flow.primed:
		Net.send_lounge("wing", {"wing": PilotGen.picks_wire(), "flight": Game.flight_callsign})
		flight_recompile()
	if panel != null:
		open()
		flight_focus()

## The FLIGHT CALLSIGN changed while primed: a modular sortie's text names the flight
## (SortieGen.flightify), so the primed mission and the projector follow (same roll, nothing re-rolled).
func flight_recompile() -> void:
	if not flow.primed or not L._is_modular():
		return
	mission = SortieGen.load_mission(Game.mission_id)
	L.board_mission_shown()

func flight_toggle() -> void:
	flight_open = not flight_open
	wing_sel = 0
	open()
	flight_focus()

func flight_focus() -> void:
	if panel == null:
		return
	var n := panel.find_child("flight_pick_0" if flight_open else "flight_cs", true, false)
	if n is Control:
		(n as Control).grab_focus.call_deferred()

## The flight callsign mission m flies with (a wings key: "TAKA").
func flight_shown(m: Dictionary) -> String:
	return Radio.flight_for(m, String(m.get("id", Game.mission_id)))

func flight_text(f: String) -> String:
	return "%s  %s" % [f, String(Radio.callsigns().get("wings", {}).get(f, {}).get("ja", ""))]

## The board's FLIGHT CALLSIGN row (under CONFIGURATION, by the WING): a sortie picks it, a story
## shows its canon flight, locked.
func board_flight(info: VBoxContainer, shown: Dictionary) -> void:
	var f := flight_shown(shown)
	var row := HBoxContainer.new()
	info.add_child(row)
	var hl := _label("FLIGHT CALLSIGN", 14, Color(0.75, 0.85, 0.95))
	hl.custom_minimum_size = Vector2(170, 0)
	row.add_child(hl)
	if not Radio.flight_pickable(String(shown.get("id", Game.mission_id))):
		var why := "LOCKED - a story flies as its canon flight" if mission_category(shown) == "story" else "LOCKED - the simulator"
		var l := _label("%s   (%s)" % [flight_text(f), why], 13, Color(0.6, 0.6, 0.6))
		l.name = "flight_locked"
		row.add_child(l)
		return
	var en := Radio.flight_en(f)
	var edit := flight_editable(shown)
	if edit:
		var b := _small_button(("v " if flight_open else "> ") + flight_text(f), flight_toggle)
		b.name = "flight_cs"
		b.tooltip_text = "The name the radio calls your flight (Enter / click to pick)"
		b.custom_minimum_size.x = 150
		row.add_child(b)
	else:
		var l := _label(flight_text(f), 14, Color(0.6, 0.9, 1.0))
		l.name = "flight_cs"
		row.add_child(l)
	row.add_child(_label("   \"%s-2, break left!\"   \"%s, weapons free!\"" % [en, en], 12, Color(0.55, 0.65, 0.75)))
	if edit and flight_open:
		var grid := GridContainer.new()
		grid.columns = 5
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 2)
		info.add_child(grid)
		var i := 0
		for c in Radio.flight_choices():
			var cb := _small_button(("> " if c == f else "") + flight_text(c), flight_pick.bind(String(c)))
			cb.name = "flight_pick_%d" % i
			cb.tooltip_text = String(Radio.callsigns().get("wings", {}).get(c, {}).get("means", "")) + ("   (the default)" if c == Radio.flight_default() else "")
			cb.custom_minimum_size = Vector2(108, 0)
			if c == f:
				cb.add_theme_color_override("font_color", Color(1, 0.8, 0.35))
			grid.add_child(cb)
			i += 1

## THE MERC ACE (list item 39, PilotGen's merc_*): the board's MERC ACES row, single player only (hidden online): hire 0-3
## ACEs for this sortie only. They take AI wing slots (the WING below shows them) and never go down; the more you hire,
## the less the sortie pays (1 half, 2 a quarter, 3 nothing).
func board_merc(info: VBoxContainer, shown: Dictionary) -> void:
	if not PilotGen.merc_offered() or not flow.wing_open(shown):
		return
	var row := HBoxContainer.new()
	row.name = "merc_row"
	info.add_child(row)
	var ml := _label("MERC ACES", 14, Color(0.75, 0.85, 0.95))
	ml.custom_minimum_size = Vector2(170, 0)
	row.add_child(ml)
	var edit := wing_editable(shown)
	var cur := PilotGen.merc_count()
	var gold := Color(1, 0.8, 0.35)
	for n in PilotGen.MERC_MAX + 1:
		var b := _small_button(("> " if n == cur else "  ") + ("NONE" if n == 0 else str(n)) + "  ", merc_pick.bind(n))
		b.name = "merc_%d" % n
		b.disabled = not edit
		b.tooltip_text = "Hire ACE mercenaries for this sortie only. They fly AI wing slots and never go down.\nThe more you hire, the less the sortie pays: 1 halves it, 2 quarter it, 3 leave nothing."
		if n == cur:
			b.add_theme_color_override("font_color", gold)
			b.add_theme_color_override("font_disabled_color", gold)
		row.add_child(b)
	var pl := _label("   PAY: %s" % PilotGen.MERC_PAY_WORD[cur], 14, Color(0.6, 1.0, 0.7) if cur == 0 else Color(1.0, 0.6, 0.4))
	pl.name = "merc_pay"
	row.add_child(pl)


func merc_pick(n: int) -> void:
	if not wing_editable(mission if flow.primed else load_mission(board_id if board_id != "" else Game.mission_id)):
		return
	PilotGen.merc_hire(n)
	wing_sel = 0
	if flow.primed:
		L._reseat_mates()  # (the briefing room's seats: a pilot a merc takes the place of goes back to the base)
	if panel != null:
		open()
		var nb := panel.find_child("merc_%d" % n, true, false)
		if nb is Control:
			(nb as Control).grab_focus.call_deferred()


## A machine's short name on a WING row: "GEKISHIN" (the last word of SettingsRows.tsf_name).
func tsf_short(st: String) -> String:
	return SettingsRows.tsf_name(st).get_slice(" (", 0).get_slice(" ", SettingsRows.tsf_name(st).get_slice(" (", 0).get_slice_count(" ") - 1).left(12)


## The TSF of the pilot in slot s, at the end of their WING row: the host steps it through what their class may fly
## (PilotGen.tsf_choices); everyone else reads it.
func wing_tsf(row: HBoxContainer, m: Dictionary, s: int) -> void:
	var can := PilotGen.tsf_choices(m)
	var cur := PilotGen.tsf_of(m)
	var open_to: bool = Net.role != "client" and flow.countdown < 0.0 and can.size() > 1
	var b := _small_button("TSF: %s%s" % [tsf_short(cur), "  >" if open_to else ""], tsf_step.bind(String(m["id"]), s))
	b.name = "wing_tsf_%d" % s
	b.custom_minimum_size = Vector2(132, 38)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.7, 0.78))  # (read, not pressed: still legible)
	b.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END  # (one column down the rows' right edge, however long the names are)
	b.disabled = not open_to
	var tip := "%s flies the %s. Looks only." % [PilotGen.shown_callsign(m), SettingsRows.tsf_name(cur)]
	if Net.role == "client":
		tip += "\nThe host picks."
	elif can.size() > 1:
		tip += "\nClick to change it."
	for c in PilotRanks.classes():
		if not bool(c.get("hidden", false)):
			tip += "\n%s: %s" % [PilotRanks.name(String(c["id"])), ", ".join(PilotRanks.machines(String(c["id"])).map(tsf_short))]
	b.tooltip_text = tip
	row.add_child(b)


func tsf_step(id: String, s: int) -> void:
	var m := PilotGen.by_id(id)
	var can := PilotGen.tsf_choices(m)
	if can.is_empty() or flow.countdown >= 0.0:
		return
	var why := PilotGen.set_tsf(id, String(can[(can.find(PilotGen.tsf_of(m)) + 1) % can.size()]))
	if why != "":
		note = why
	elif Net.online():
		Net.send_lounge("server", Pilots.server)
	if panel != null:
		open()
		var n := panel.find_child("wing_tsf_%d" % s, true, false)
		if n is Control:
			(n as Control).grab_focus.call_deferred()


## The board's WING section (under CONFIGURATION).
func board_wing(info: VBoxContainer, shown: Dictionary) -> void:
	info.add_child(_label("WING  /  編隊", 13, Color(1, 0.7, 0.3)))
	if not flow.wing_open(shown):
		if mission_category(shown) == "story":
			var cast_names: Array = L.WINGMATES.values().map(func(w): return String(w["name"]))
			if String((shown.get("lounge_cast", {}) as Dictionary).get("cast", "")) == LoungeCast.CAST_ID:
				cast_names = LoungeCast.CAST.map(func(c): return String(c["name"]))
			var l := _label("LOCKED - a story flies its canon cast: %s" % ", ".join(cast_names), 13, Color(0.6, 0.6, 0.6))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(560, 0)
			l.name = "wing_locked"
			info.add_child(l)
		else:
			info.add_child(_label("The simulator: you fly alone.", 13, Color(0.6, 0.6, 0.6)))
		return
	var edit := wing_editable(shown)
	var who := PilotGen.board_wing(flow.wing_slots())
	for s in flow.wing_slots():
		var m: Dictionary = who.get(s, {})
		var row := HBoxContainer.new()
		info.add_child(row)
		var human: bool = Net.roster.has(s) and s != Net.my_slot
		var sl := _label(("> " if wing_sel == s else "  ") + "0%d" % s, 14, Color(0.75, 0.85, 0.95))
		sl.custom_minimum_size = Vector2(44, 0)
		row.add_child(sl)
		var t := wing_line(m) + ("   [%s's slot if they board]" % String(Net.roster[s]["name"]) if human else "")
		if edit and PilotGen.is_merc(m):
			var mb := wing_button(t, wing_face(m), func(): pass)
			mb.name = "wing_slot_%d" % s
			mb.custom_minimum_size.x = 510
			mb.disabled = true  # (hired for this sortie: MERC ACES picks how many, not who)
			mb.tooltip_text = "A MERC ACE flies 0%d this sortie. Hire fewer in MERC ACES to pick a pilot here." % s
			mb.add_theme_color_override("font_disabled_color", Color(1.0, 0.72, 0.4))
			row.add_child(mb)
		elif edit:
			var b := wing_button(t, wing_face(m), func(): wing_sel = 0 if wing_sel == s else s; flight_open = false; open(); wing_focus(s))
			b.name = "wing_slot_%d" % s
			b.custom_minimum_size.x = 510
			b.tooltip_text = "Pick who flies 0%d (Enter / click)" % s
			if m.is_empty():
				b.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
			row.add_child(b)
			b.custom_minimum_size.x = maxf(510.0, b.get_minimum_size().x + 40.0)  # (a long name keeps the face: an expanding icon only gets the room left over. In the tree: its real font)
		else:
			var tr := TextureRect.new()
			tr.texture = wing_face(m)
			tr.custom_minimum_size = Vector2(34, 34)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(tr)
			row.add_child(_label(t, 12, Color(0.6, 0.9, 1.0) if not m.is_empty() else Color(0.55, 0.55, 0.55)))
		if not m.is_empty() and not PilotGen.is_merc(m):
			wing_tsf(row, m, s)
	if edit and wing_sel in flow.wing_slots():
		var s := wing_sel
		info.add_child(_label("PICK FOR 0%d   (the veterans fly their own slot numbers only)" % s, 12, Color(1, 0.8, 0.35)))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 2)
		info.add_child(grid)
		var cur := String((who.get(s, {}) as Dictionary).get("id", ""))
		var i := 0
		for m in PilotGen.choices(s):
			var why := PilotGen.unavailable(m, s)
			var nm := ("%s %02d" % [String(PilotGen.ZERO[String(m["zero"])]["rank"]), s]) if m.has("zero") else ("%s %s" % [String(m.get("given", "")), String(m.get("surname", "")).capitalize()]).strip_edges()
			if CustomPilots.name_of(m) != "":
				nm = String(m.get("rank", ""))
			var b := wing_button("%s%s  %s\n%s  %d SORTIES  %d KILLS%s%s" % ["> " if String(m["id"]) == cur else "", PilotGen.shown_callsign(m), nm,
				PilotRanks.name(PilotRanks.of(m)), int(m.get("sorties", 0)), int(m.get("kills", 0)), wing_heart(m), ("   " + why) if why != "" else ""],
				wing_face(m), wing_pick.bind(s, String(m["id"])))
			b.custom_minimum_size = Vector2(275, 40)
			b.disabled = why != ""
			b.name = "wing_pick_%d" % i
			i += 1
			grid.add_child(b)
		var e := wing_button(("> " if cur == "" else "") + "LEAVE EMPTY\n(a smaller flight: harder)", null, wing_pick.bind(s, ""))
		e.custom_minimum_size = Vector2(275, 40)
		e.name = "wing_pick_%d" % i
		grid.add_child(e)
	var n := "Leave every slot empty to fly alone." if flow.wing_alone() else "Other pilots in the lobby: the AI slots may all stay empty."
	if not edit and flow.primed and not flow.is_leader():
		n = "The sortie's leader picks the WING."
	info.add_child(_label(n, 11, Color(0.55, 0.6, 0.65)))

## Prime (or stand down) the sortie on the board, and tell the wing: whoever primes it leads it.
func host_prime(on: bool) -> void:
	if not on:
		L._cancel_sortie()
		return
	if flow.primed:
		return
	if flow.story_locked(mission):
		L._say("MISSION BOARD", "ストーリーはホスト専用。\nStory missions are host only for now: the lobby owner flies them.", 4.0)
		note = "STORY missions: HOST ONLY. Prime a SORTIE instead."
		LogBatch.out("STORY LOCK: refused - slot %d may not prime story mission %s" % [Net.my_slot, Game.mission_id])
		return
	if prologue_lock(mission) != "":
		L._say("MISSION BOARD", "That part of the story isn't out yet." if Pilots.campaign_closed(mission) else "Not yet, cadet: %s.\n%s" % [prologue_lock(mission).to_lower(), "プロローグを先に。"], 3.5)
		return
	if flow.wing_open() and not flow.wing_flyable():
		L._say("MISSION BOARD", "単独出撃は禁止。僚機を選べ。
You can't fly alone: pick at least one wingman in the WING.", 4.0)
		note = "You can't fly alone: pick at least one wingman."
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-op=") and L._is_modular():
			orders_pick(Game.mission_id, a.substr(12))  # (tests: the board's ORDERS as a pilot would pick them)
	if L._is_modular() and not orders_roll(Game.mission_id):
		L._say("MISSION BOARD", note, 4.0)  # (the operation's file no longer checks: nothing primed)
		return
	flow.leader = Net.my_slot
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sortie-map=") and L._is_modular():
			map_pick(Game.mission_id, a.substr(13))  # (tests: the board's MAP as a pilot would pick it)
	var t0 := Time.get_ticks_usec()  # (PRIME TIMES: the prime's parts, perf 2026-12-01: "quite a lengthy hitch selecting mission when priming", 1.1 s)
	if flow.wing_open():
		flow.cfg_ai = true  # (a sortie: the WING says who comes; an empty slot stays empty)
		PilotGen.fix_picks(flow.wing_slots())
	var t1 := Time.get_ticks_usec()
	L._sortie_compile()
	var t2 := Time.get_ticks_usec()
	L._prime(true, flow.cfg_ai, false)
	var t3 := Time.get_ticks_usec()
	LogBatch.out("PRIME TIMES %s: wing picks %.1f ms, the sortie compiled %.1f ms, primed (the briefing room, the PA) %.1f ms" % [Game.mission_id, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
	Net.send_lounge("prime", {"on": true, "id": Game.mission_id, "ai": flow.cfg_ai, "leader": flow.leader, "roll": SortieGen.roll_of(Game.mission_id) if L._is_modular() else {}, "wing": PilotGen.picks_wire(), "flight": Game.flight_callsign, "tv": Terrain.version})

## Why mission m is locked in the prologue ("" = it isn't): the next prologue mission and the
## simulator only. And the campaign's missions past its end for now, for everyone (Pilots.campaign_closed).
func prologue_lock(m: Dictionary) -> String:
	if not tab_open(mission_category(m)):
		return "SORTIE PILOTS ONLY" if Pilots.campaign else "CAMPAIGN ONLY"
	if Pilots.campaign_closed(m):
		return "COMING LATER"
	if not Pilots.is_stand_in() or m.get("simulation", false):
		return ""
	var id := String(m.get("id", ""))
	if Pilots.campaign_replay and Pilots.PROLOGUE.has(id):
		return ""  # (finished, and flown again: any of them)
	var nx := Pilots.next_prologue()
	if id == nx:
		return ""
	if mission_category(m) != "story":
		return "COMPLETE THE PROLOGUE"
	var i := Pilots.PROLOGUE.find(id)
	if i < 0:
		return "AFTER THE PROLOGUE"
	return "FLOWN" if i < Pilots.PROLOGUE.find(nx) else "LOCKED"

## Is a tab on the board of whoever's looking? The campaign's missions are its own character's, the sorties (and who flies them:
## RECRUITMENT, FLIGHT 2) the sortie pilots' (Pilots: PILOT SLOTS AND THE CAMPAIGN). The simulator is everyone's.
func tab_open(t: String) -> bool:
	if not Pilots.split():
		return true
	return t in ["story", "training"] if Pilots.campaign else t != "story"

## The board's tab: picked by a click or Q / E (the board open); remembered.
## "mod:<id>": a mod's own tab, which is CUSTOM MISSIONS with only its missions.
func set_tab(t: String) -> void:
	shelf = t.substr(4) if t.begins_with("mod:") else ""
	if shelf != "":
		t = "custom"
	tab = t
	tab_last = t
	if t == "custom" and not flow.primed:
		_custom_set(custom_first())
		open()
		return
	var host_only := Net.online() and not Net.is_host()
	if not flow.primed:
		# (the list's first mission on that tab is shown, unless the board's is on it already)
		if board_tab(load_mission(board_id)) != t:
			for m in all_missions():
				if board_tab(m) == t and prologue_lock(m) == "" and not (host_only and t == "story"):
					board_id = String(m["id"])
					break
	open()

func tab_cycle(d: int) -> void:
	var ids: Array = BOARD_TABS.map(func(t): return t[0]).filter(tab_open)
	if tab_open("custom"):
		ids.append_array(Mods.mission_tabs.map(func(t): return "mod:" + String(t["id"])))
	var host_only := Net.online() and not Net.is_host()
	var i := ids.find("mod:" + shelf if tab == "custom" and shelf != "" else tab)
	for k in ids.size():
		i = posmod(i + d, ids.size())
		if not (host_only and ids[i] == "story"):
			break
	set_tab(String(ids[i]))

## A mission's board tab: its "category" ("story" | "sortie"); untagged ones by their kind.
static func mission_category(m: Dictionary) -> String:
	if m.has("category"):
		return String(m["category"])
	return "story" if m.get("story_mission", false) or m.get("tutorial", false) or m.get("simulation", false) else "sortie"

static func load_mission(id: String) -> Dictionary:
	var path := "res://data/missions/%s.json" % id
	if not Net.safe_mission_id(id) or not FileAccess.file_exists(path):  # (an id from the wire: never "../" out of the folder)
		path = "res://data/missions/hunt_laser_horde.json"  # (was hunt_laser_v2: off the board 2026-11-27)
	return Mods.read_json(path)

## A mission's "unreleased": true keeps it out of an exported build: off the board, PLAYTESTING (DebugScenes.by_category) and flight
## 2's sorties (FlightTwo.pool). Run from the project, it's there as ever.
static func held_back(m: Dictionary) -> bool:
	return OS.has_feature("template") and bool(m.get("unreleased", false))


## THE OPEN MAPS (ASHFALL, SADO ISLAND; the Developer 2026-12-22: "can you allow ashfall and sado island maps for multiplayer
## sorties"): a base with no sortie of its own ("operation_only") that is on the board all the same ("open_map"), in CUSTOM
## MISSIONS: the wing flies the custom missions made on it, or the empty map.
static func is_open_map(m: Dictionary) -> bool:
	return bool(m.get("operation_only", false)) and bool(m.get("open_map", false))

## Them all, A to Z.
static func open_maps() -> Array:
	var l := all_missions().filter(is_open_map)
	l.sort_custom(func(x, y): return String(x["name"]) < String(y["name"]))
	return l

## The tab a mission is on.
static func board_tab(m: Dictionary) -> String:
	return "custom" if is_open_map(m) else mission_category(m)

static func all_missions(include_operation_bases := false) -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://data/missions"):
		if f.ends_with(".json"):
			var m := load_mission(f.get_basename())
			if held_back(m) or (bool(m.get("operation_only", false)) and not include_operation_bases and not is_open_map(m)):
				continue
			if not bool(m.get("dev", false)) and not bool(m.get("obsolete", false)) and not bool(m.get("intro", false)):  # (intro: the intro's own exercise, flown from scripts/intro.gd)  # dev-only test missions (e.g. dev_frontline) and retired ones (op_three_nests: still runs by --mission) stay off the board
				out.append(m)
	out.sort_custom(func(a, b): return int(a.get("order", 99)) < int(b.get("order", 99)))
	return out

## Change the mission (only while nothing is primed).
func pick_mission(id: String) -> void:
	Game.mission_id = id
	mission = load_mission(id)
	L.board_mission_shown()
	if Net.is_host():
		Net.send_lounge("mission", {"id": id})

func view(id: String) -> void:
	if not flow.primed:
		custom = ""  # (the sortie itself)
		shelf = ""
		if is_open_map(load_mission(id)):
			_custom_set("map:" + id)
			open()
			return
	board_id = id
	wing_sel = 0
	tab = mission_category(load_mission(id))
	if not flow.primed:
		Game.mission_id = id  # (picked here only; the wing hears it when it's primed)
		var t0 := Time.get_ticks_usec()
		mission = load_mission(id)
		if SortieGen.is_template(mission):
			SortieGen.warm(String(mission["sortie"]))  # (its files read on a worker now: the prime's roll doesn't wait on the disk)
		var t1 := Time.get_ticks_usec()
		L.board_mission_shown()
		LogBatch.out("PRIME TIMES view %s: loaded %.1f ms, shown (the screens) %.1f ms" % [id, (t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0])
	var t2 := Time.get_ticks_usec()
	open()
	LogBatch.out("PRIME TIMES view %s: the board opened %.1f ms" % [id, (Time.get_ticks_usec() - t2) / 1000.0])

func open() -> void:
	if board_id == "" and not flow.primed and bool(load_mission(Game.mission_id).get("obsolete", false)):
		# (the first look with a mission that is off the board, the game's default hunt_laser_v2 since 2026-11-27: the
		# first one on the board of its kind instead. A mission shown by view() stays: the tests, --mission.)
		var cat0 := mission_category(load_mission(Game.mission_id))
		for m0 in all_missions():
			if mission_category(m0) == cat0 and prologue_lock(m0) == "":
				Game.mission_id = String(m0["id"])
				mission = m0
				break
	if board_id == "" or flow.primed:
		board_id = Game.mission_id
	if not flow.primed and (tab == "custom" or tab == "" and tab_last == "custom") and tab_open("custom"):
		tab = "custom"  # (back on the tab, after a flight say: what was picked, if it's still there)
		if custom == "" or not custom.begins_with("map:") and not FileAccess.file_exists(custom):
			_custom_set(custom_first())
		elif _custom_seen != _custom_stamp(custom):
			_custom_set(custom)
		if custom_base != "":
			board_id = custom_base
	var p := _panel("MISSION BOARD  /  作戦板", true)
	p.set_meta("board", true)
	UiFrame.apply(p, "MISSION BOARD", "作戦板")  # the operations-board frame (scripts/ui_frame.gd): the look only
	var box: VBoxContainer = p.get_meta("box")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)
	var list := VBoxContainer.new()
	cols.add_child(list)
	var all := all_missions()
	var shown: Dictionary = {}
	for m in all:
		if m["id"] == board_id:
			shown = m
	if flow.primed and not flow.is_leader():
		shelf = ""  # (another pilot's: the whole list, where it's marked if it's here)
	var in_custom := tab == "custom" if not flow.primed else not custom_doc().is_empty()
	if in_custom:
		tab = "custom" if not (flow.primed and tab in BoardWingTabs.TABS) else tab
		shown = custom_shown()
	elif (flow.primed and not tab in BoardWingTabs.TABS) or tab == "":  # (primed, or first look: the tab the board's mission is on; else the last one picked)
		tab = tab_last if tab_last != "" and not flow.primed else board_tab(shown if not shown.is_empty() else mission)
	var host_only := Net.online() and not Net.is_host()  # the story lock: the STORY tab is the host's
	var shut := func(t: String) -> bool: return not tab_open(t) or (host_only and t == "story")
	var cat := mission_category(shown if not shown.is_empty() and not in_custom else mission)
	if not flow.primed and not in_custom and (shut.call(tab) or shut.call(cat)):
		tab = cat if not shut.call(cat) else ("sortie" if tab_open("sortie") else "story")  # (a client lands on SORTIES, showing the first of them)
		for m in (all if cat != tab else []):
			if board_tab(m) == tab and prologue_lock(m) == "":
				shown = m
				board_id = String(m["id"])
				break
	if not flow.primed and not in_custom:
		custom = ""  # (the other tabs fly the game's own)
	var tabs := HBoxContainer.new()
	list.add_child(tabs)
	for t in BOARD_TABS:
		if not tab_open(String(t[0])):
			continue
		if t[0] in BoardWingTabs.TABS and not "roster_npcs" in L:
			continue  # (RECRUITMENT / FLIGHT 2 need the lounge's roster pilots: not in the iso base yet)
		var locked: bool = host_only and t[0] == "story"
		var here: bool = tab == t[0] and not (t[0] == "custom" and shelf != "")
		var tb := _small_button(("> " if here else "") + String(t[1]) + ("  (HOST ONLY)" if locked else ""), set_tab.bind(String(t[0])))
		tb.name = "tab_" + String(t[0])
		tb.tooltip_text = "Q / E: the tab before / after"
		if locked:
			tb.disabled = true
			tb.tooltip_text = "Story missions are host only in multiplayer (for now): the lobby owner primes and flies them."
		elif here:
			tb.add_theme_color_override("font_color", Color(1, 0.7, 0.3))
		tabs.add_child(tb)
	if tab_open("custom") and not Mods.mission_tabs.is_empty():  # (the mods' own, on a row under the game's)
		var mods_row := HBoxContainer.new()
		list.add_child(mods_row)
		for t in Mods.mission_tabs:
			var on: bool = tab == "custom" and shelf == t["id"]
			var tb := _small_button(("> " if on else "") + String(t["tab"]), set_tab.bind("mod:" + String(t["id"])))
			tb.name = "tab_mod_" + String(t["id"])
			if on:
				tb.add_theme_color_override("font_color", Color(1, 0.7, 0.3))
			mods_row.add_child(tb)
	if tab in BoardWingTabs.TABS:  # THE TWO-FLIGHT WING: RECRUITMENT / FLIGHT 2 (their content: scripts/board_wing_tabs.gd)
		BoardWingTabs.build(L, list, tab)
		var crow := HBoxContainer.new()
		box.add_child(crow)
		crow.add_child(_button("CLOSE", _close_panel))
		return
	var zero_out := PilotGen.zero_out_with()
	if zero_out != "":
		list.add_child(_label("KURENAI'S WING: on sortie with %s" % zero_out, 12, Color(1.0, 0.62, 0.55)))
	if Pilots.is_stand_in():
		var pl := _label(Lang.t("PROLOGUE: you are Cadet Yuma Kirishima, Hotaru-4. You've finished it: fly any part again.\nKurenai's simulator is always open. The sorties are for your own pilots: SORTIES on the main menu.") if Pilots.campaign_replay
			else Lang.t("PROLOGUE: you are Cadet Yuma Kirishima, Hotaru-4. Fly the prologue in order.\nKurenai's simulator is always open. The sorties are for your own pilots: SORTIES on the main menu."), 12, Color(0.82, 0.9, 0.5))
		list.add_child(pl)
	if host_only and tab_open("story"):
		var hl := _label("STORY: HOST ONLY (the lobby owner flies the story).\nSORTIES: any pilot can prime one while nothing else is primed.", 12, Color(0.6, 0.6, 0.6))
		list.add_child(hl)
	if tab == "custom":
		custom_list(list)
	else:
		list.add_child(_label({"story": "STORY MISSIONS", "training": "TRAINING  (Capt. Kurenai's simulator)"}.get(tab, "SORTIES  (repeatable operations)"), 13, Color(1, 0.7, 0.3)))
	for m in all:
		if board_tab(m) != tab or tab == "custom":
			continue
		var tag := "> " if m["id"] == Game.mission_id else "   "
		var kind := "SIM: " if m.get("simulation", false) else ""
		var lock := prologue_lock(m)
		var gl := "" if SortieGen.grade_rolled(String(m["id"])) else "[%s] " % grade_letter(m)  # (a rolled grade: no D-S letter, main.gd SHOW_GRADE)
		var b := _button("%s%s%s%s%s" % [tag, gl, kind, m["name"], ("   (%s)" % lock) if lock != "" else ""], view.bind(String(m["id"])))
		b.disabled = flow.primed or lock != ""
		list.add_child(b)
	if tab == "story" and Pilots.campaign_ends() and (not Pilots.is_stand_in() or Pilots.campaign_replay):
		list.add_child(_label("The story goes as far as FIREFLIES for now. More of it comes in a later update.", 12, Color(0.82, 0.9, 0.5)))
	if shown.is_empty():
		shown = mission
	cols.add_child(UiFrame.vrule())  # (the frame's divider between the list and the mission)
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(560, 0)
	cols.add_child(info)
	if shown.get("simulation", false):
		info.add_child(_label("SIMULATION  /  シミュレーター訓練", 14, Color(0.5, 0.85, 1)))
	var pic := Mods.picture(String(shown.get("board_art", "")))  # (the game's, or a mod's own file)
	if pic != null:
		# The mission's own art card over its name (THE CAPTAIN'S WING): a letterboxed band, cropped to fill.
		var art := TextureRect.new()
		art.name = "board_art"
		art.texture = pic
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.custom_minimum_size = Vector2(560, 200)
		art.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # (a wide page stretched the band and cut the picture's top and bottom off)
		art.clip_contents = true
		info.add_child(art)
	if in_custom:
		info.add_child(_label(String(shown.get("custom_kind", "CUSTOM MISSION")), 14, Color(0.5, 0.85, 1)))
	var nl := _label(String(shown["name"]), 22, Color(1, 0.75, 0.3))
	nl.name = "board_name"
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nl.custom_minimum_size = Vector2(560, 0)
	info.add_child(nl)
	if in_custom:
		if String(shown.get("custom_on", "")) != "":
			info.add_child(_label(String(shown["custom_on"]), 14, Color(0.75, 0.85, 0.95)))
		if String(shown.get("custom_by", "")) != "":
			info.add_child(_label(String(shown["custom_by"]), 14, Color(0.75, 0.85, 0.95)))
		if custom_issue != "" and not flow.primed:
			var bad := _label("This file can't be flown: " + custom_issue, 14, Color(1, 0.45, 0.35))
			bad.name = "custom_issue"
			bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			bad.custom_minimum_size = Vector2(560, 0)
			info.add_child(bad)
	else:
		info.add_child(_label(String(shown.get("name_ja", "")), 14, Color(0.6, 0.6, 0.6)))
	var g := grade_letter(shown)
	if not SortieGen.grade_rolled(String(shown.get("id", ""))) and not in_custom:  # (a rolled grade: no D-S rating shown, main.gd SHOW_GRADE)
		info.add_child(_label(("GRADE:  %s TIER" % g) if grade_table(shown).size() > 0 else ("GRADE:  %s  -  %s" % [g, shown.get("difficulty_name", "")]), 18, GRADE_COLOURS.get(g, Color.WHITE)))
	var desc :=String(shown.get("description", ""))
	if Radio.flight_pickable(String(shown.get("id", ""))):
		desc = String(SortieGen.flightify({"d": desc}, flight_shown(shown))["d"])  # ("Hayate Flight goes over the line...")
	var d := _label(desc, 15, Color(0.6, 1.0, 0.7))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(560, 0)
	info.add_child(d)
	var picking := (wing_sel > 0 or flight_open) and (wing_editable(shown) or flight_editable(shown))  # (the WING's or the FLIGHT CALLSIGN's pick list is open: it takes the description's room)
	d.visible = not picking
	if SortieGen.is_template(shown) and not picking and not in_custom:
		# A modular sortie: nothing rolled is shown before the briefing tells it (the Developer: the
		# game is about surprises); once briefed, what was briefed.
		var known := "VARIABLE: every sortie is rolled when primed. Command briefs what it knows." if Game.sortie_revealed.is_empty() or Game.sortie_revealed_key != SortieGen.reveal_key(String(shown.get("id", ""))) \
			else "BRIEFED:  " + " / ".join(Game.sortie_revealed)
		var kl := _label(known, 13, Color(0.95, 0.75, 0.4))
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		kl.custom_minimum_size = Vector2(560, 0)
		info.add_child(kl)
	for row in ([] if picking else shown.get("params", [])):
		var l := _label("%s:  %s" % [row[0], row[1]], 13, Color(0.55, 0.75, 0.95))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(560, 0)
		info.add_child(l)
	# Configuration.
	var flyable := not in_custom or custom_issue == "" or flow.primed
	if flyable:
		info.add_child(_label("CONFIGURATION", 13, Color(1, 0.7, 0.3)))
	var host_edit := not flow.primed
	var ai_row := HBoxContainer.new()
	ai_row.visible = flyable and not flow.wing_open(shown)  # (a sortie: the WING below says who comes)
	info.add_child(ai_row)
	var al := _label("AI WINGMATES", 14, Color(0.75, 0.85, 0.95))
	al.custom_minimum_size = Vector2(170, 0)
	ai_row.add_child(al)
	if host_edit:
		var ai_names := ", ".join(L.WINGMATES.keys().filter(func(s): return not Net.is_human(s)).map(func(s): return String(L._mate_def(s)["name"])))
		ai_row.add_child(_small_button(("> " if flow.cfg_ai else "") + "ON: %s fill the empty slots" % ai_names, func(): flow.cfg_ai = true; open()))
		ai_row.add_child(_small_button(("> " if not flow.cfg_ai else "") + "OFF", func(): flow.cfg_ai = false; open()))
	else:
		ai_row.add_child(_label("ON (fill the empty slots)" if flow.cfg_ai else "OFF (humans only)", 14, Color(0.6, 0.9, 1.0)))
	if not flyable:
		pass
	elif in_custom:
		_off_record(info)  # (its map and grade are its own: in the line under its name)
	else:
		board_grade(info, shown)
		board_map(info, shown)
	if flyable:  # (not a file that can't be flown)
		board_flight(info, shown)
		board_merc(info, shown)
		board_wing(info, shown)
	var row := HBoxContainer.new()
	box.add_child(row)
	if flow.primed:
		row.add_child(_label("PRIMED: %s%s   " % [mission.get("name", "?"), "  (%s)" % String(shown.get("custom_kind", "CUSTOM MISSION")).to_lower() if in_custom else ""], 15, Color(1, 0.8, 0.35)))
		if not flow.is_leader():
			row.add_child(_label("(led by %s)   " % (Net.roster[flow.leader]["name"] if Net.roster.has(flow.leader) else "another pilot"), 14, Color(0.6, 0.6, 0.6)))
		if flow.story_primed() and not Net.is_host():
			row.add_child(_label("STORY: HOST ONLY - you stay in the lobby   ", 14, Color(1, 0.55, 0.4)))
		row.add_child(_button("CANCEL SORTIE  /  スクランブル中止", func(): L._cancel_sortie(); open()))
		if note != "":
			row.add_child(_label("  " + note, 13, Color(1, 0.45, 0.35)))
			note = ""
	elif in_custom and custom_issue != "":
		var pb := _button("PRIME MISSION", func(): pass)
		pb.disabled = true
		row.add_child(pb)
	elif flow.story_locked(shown):
		var pb := _button("PRIME MISSION  (HOST ONLY)", func(): pass)
		pb.disabled = true
		row.add_child(pb)
	elif prologue_lock(shown) != "":
		var pb := _button("PRIME MISSION  (%s)" % prologue_lock(shown), func(): pass)
		pb.disabled = true
		row.add_child(pb)
	else:
		row.add_child(_button("PRIME MISSION", func():
			pick_mission(String(shown["id"]))
			host_prime(true)
			if flow.primed:
				_close_panel()
			else:
				open()))
		if note != "":
			row.add_child(_label("  " + note, 13, Color(1, 0.45, 0.35)))
			note = ""
	if flow.primed and in_custom:
		_watch_row(box)
	row.add_child(_button("CLOSE", _close_panel))
