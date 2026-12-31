extends Node
## THE MISSION BUILDER and CUSTOM MISSIONS (one name each since the Developer 2026-12-21, the menu fixes: "Do 1 to 6"; the
## code and the files still say operation: "Game Operations"). Two ways in (the Developer 2026-12-20: "your mission builder should go in developer menu area, and then
## custom missions option somewhere on main menu"): DEVELOPER MENU > MISSION BUILDER opens it to make and edit operations
## (open), and the main menu's CUSTOM MISSIONS opens it to pick one and fly it, nothing to edit (play_open). Keep one draft
## while the menu is open.
## The builder has the whole screen since 2026-12-22 (operation_editor.gd: the map, the ADD list, the timeline, tabs): this
## script keeps the draft and its MISSION, RULES and TEST pages, which that screen shows in its panel (desk). CUSTOM MISSIONS
## shows the same HOME and FILES pages in the menu's own column.
## No world, board selections or mission rolls touched while editing.
## (Codex's page, 2026-12-19, on Claude's variant layer scripts/custom_missions/variant.gd; menu.gd installs it.)
const Ops = preload("res://scripts/custom_missions/variant.gd")
const Editor = preload("res://scripts/custom_missions/operation_editor.gd")
const Audit = preload("res://scripts/custom_missions/op_audit.gd")
const HOME := "operations"
const PICK := "operation_pick"
const RULES := "operation_rules"
const FILES := "operation_files"
const WRITE := "operation_save"
const HELP := "operation_help"
const RESULT := "operation_result"
const TestLog = preload("res://scripts/custom_missions/test_log.gd")
## MISSION BUILDER's HELP (and F1 on its pages): the player guide (the Developer 2026-12-20: "add the player guide", to the
## draft shown in chat). Keep it in step with the builder's captions, and FAQ.txt's
## "How do I make my own mission?" with it.
const GUIDE := [
	["WHAT IT MAKES", "A custom mission is one of the game's own missions, flown on its own map, with your changes. It still runs on its own wave director, line, allies and radio. You change what happens, not how the game plays."],
	["THE SCREEN", "The map is always up. The tabs along the top open what's on its right: MISSION, RULES, UNITS, WAVES, OBJECTIVES, EVENTS, RADIO and TEST. Keys 1 to 8 open them too (LB and RB on a controller).\nThe timeline under the map shows the fight from its start: your events by number, and each wave of your WAVES. Click an event to open it, drag it to change its time, or click an empty spot for a new one. Events that wait for kills, a loss or a place are listed under it, after WHEN. Green marks show when each one fired in your last test.\nCtrl+Z undoes, Ctrl+Y puts it back, Ctrl+S saves.\nWithout a mouse: M goes to the map (Y on a controller). The arrows go from unit to unit, ENTER picks one up and puts it down, Esc goes back."],
	["MAKING ONE", "MISSION picks the mission and where it's flown. The empty maps at the end of the list have no BETA and no objectives: everything on them is yours. MAP IMPORT, under them, makes a map from your own height picture.\nRULES sets what the mission allows (a rule you changed turns amber): GRADE, SCRIPTED BREACH, HOLD (a time, or NO END), EVACUATION (UNTIL ALL ARE OUT keeps the hold going till the town is empty), WAVES (STANDARD or ENDLESS), the waves' SIZE, SPREAD and GAPS, their share of TANK-, GRAPPLER-, WARRIOR- and DESTROYER-CLASS (STANDARD keeps the mission's own mix), LASER-CLASS, HEAVY LASER, FORT-CLASS, WEATHER, TIME OF DAY, START, RESPAWNS, TAKEOVER, MODE, KILL GOAL and ROLL (FRESH for a new roll each flight, FIXED to fly the same one).\nTIME OF DAY: DAWN, DAY, DUSK or NIGHT, with any WEATHER. AS BRIEFED keeps the mission's own. It changes how the map looks, not how the BETA fight. At night, 8 turns on your TSF's flashlight.\nSTART: STANDARD, or ORBITAL DROP: your flight comes down from orbit near the front, in place of its pad, hangar or carrier, or at your START POINT if you put one down (UNITS). ENTER skips the drop. With your wing, everyone drops together, and only the host can skip it, for everyone. CO-OP only.\nRESPAWNS (OFF, 3, 5, 10 or UNLIMITED, for each player): when your TSF is lost, a reserve pilot takes a fresh one a few seconds later, at the nearest RESPAWN POINT or COMMAND POST if you placed any, else at the flight's start.\nTAKEOVER (CO-OP): when your TSF is lost, take over a machine of one of your TSF FLIGHTs (UNITS). TAB picks which, hold T to take it. Each machine can be taken once. With RESPAWNS on too, whichever comes first.\nMODE: CO-OP, or PvP with your wing: TEAMS (two teams) or FREE FOR ALL. The BETA still fight everyone. No AI wingmen fly, and PvP needs RESPAWNS (UNLIMITED unless you pick a number). KILL GOAL: the first team or pilot to that many kills wins; NONE plays to the mission's own end.\nSAVE keeps your changes in your file. The first time, it asks for a name. SAVE AS… makes a new copy.\nOPEN A CUSTOM MISSION lists yours, then the game's examples.\nCOPY AS TEXT puts the whole mission on the clipboard, to send to someone or give to an AI. PASTE TEXT opens one that was sent to you.\nYOUR BRIEFING is what the pilots get before they fly: up to 8 lines, each said on its own. YOUR NAME is shown with the mission."],
	["UNITS", "Click a unit to select it, drag it to move it. The panel on the right changes its orders, size and facing, and lists the events that use it.\nThe ADD list on the left puts down TANKS, IFVs, A-10s, ARTILLERY, a CONVOY, a DEFENCE, ENEMY TSFs, a BETA HERD, a BETA SPAWN, a LASER-CLASS group, a HEAVY LASER, FORT-CLASS, a BETA GENERATOR, a BIG BETA, a START POINT, a COMMAND POST, a FARP, a SUPPLY CONTAINER, a RESPAWN POINT, a POD DROP POINT (where AI pilots take an ejected pilot) or a TSF FLIGHT where you click. Right-click cancels.\nThe START POINT is where your flight starts, in place of the mission's own start. ARRIVE: ON THE GROUND or BY ORBITAL DROP. One per mission.\nA COMMAND POST repairs and rearms any TSF that stands still in its bay. BETA attack it and can destroy it. IF LOST: CARRY ON or YOU LOSE.\nA FARP does the same, but lost pilots don't come back at it. SERVICE: NONE leaves it standing there, out of use.\nA SUPPLY CONTAINER is on the ground from the start. HOLDS: rifles or melee weapons, both with ammunition and three quarters of a tank of fuel, or a FUEL TANK. REFILLS is how long after it's first used it's full again (30 seconds to 30 minutes), or NEVER. The pilots see the time left when they stand by it. Eight at most.\nA BETA GENERATOR is a hole BETA keep coming out of. KEEPS is how many it keeps round it, RATE how many a minute climb out as they're killed. They're all Tank-class unless you set shares. RUNS OUT stops it after that many more. STARTS: ON AN EVENT leaves it empty till an event's SWITCH WAVES turns it on. It can't be destroyed. HOLE: HIDDEN is for a spot that has an opening already.\nA CONVOY drives a ROUTE. Put it down, click the map for each point it drives to, and right-click when it's done. It never stops to fight, so it needs an escort. SETS OFF: AT ONCE, or ON AN EVENT that does ORDER A UNIT. WHEN IT ARRIVES and IF LOST can win and lose the mission, and MUST ARRIVE is how many have to get there.\nENEMY TSFs fight your flight and your TSF FLIGHTs, and leave tanks and trucks alone. ORDERS: HOLD, PATROL a ROUTE, FLY A ROUTE (they're gone at the end of it) or ATTACK YOU. SKILL goes from ROOKIE to KENSEI. RUN FOR IT: with half of them or their leader down, the rest run, and one that gets 3.5 km clear of you has escaped. IF ONE ESCAPES and NONE LEFT can lose and win the mission. Twelve at most.\nA BETA HERD has a SIZE (300 to 2000), a MIX, its own share of TANKS, GRAPPLERS, WARRIORS and DESTROYERS if you want one (NONE leaves a class out), LASER-CLASS with it, and a SPREAD from TIGHT to SCATTERED. A mod's own BETA classes have a row each, here and in WAVES.\nA BETA HERD of yours takes ORDERS: ATTACK (asleep till a pilot comes near, or at its time), HOLD (awake, standing its ground) or ADVANCE along a ROUTE. Click ROUTE, then click the map for each point it walks to. Right-click when it's done.\nGROWS adds more BETA to it every so often, out of the pilots' sight, while it has fewer than UP TO alive. REPEATS sends a fresh copy of it from its point every few minutes.\nCOMES IN: ON THE GROUND, or FALLS FROM a height onto its point (20 to 2000 m). LASER-CLASS groups can too. They can't be hit in the air, and the fall doesn't hurt them.\nA TSF FLIGHT is 2 to 4 friendly AI TSFs. ORDERS: HOLD its point, PATROL a ROUTE (it flies it round and round and stops to fight what it meets), ESCORT YOUR FLIGHT, or ATTACK A HERD of yours. Two flights at most.\nOn the empty maps, ASHFALL and SADO ISLAND, your AI wingmen follow you. If you wait, they wait.\nA LASER-CLASS group fires from the start, or sleeps till an event's WAKE A HERD. Up to 32 in a group and 128 in a mission. More than 32 in all cost frame rate on every pilot's PC, near or far, and most on a weak one.\nLASER-CLASS don't move. They shoot at any TSF high enough for them to see, up to 12 km away. Fly low, or keep a hill in between, and they can't.\nA HEAVY LASER doesn't move either. It can't hit a TSF high overhead, and one near the ground is safe beyond 3 km.\nFORT-CLASS walk at the nearest TSF at 18 km/h, about 3 and a half minutes for each kilometre. On maps with a sea wall, one on the sea side goes for the wall instead. They're awake from the start, or WAKES can keep them asleep until a pilot comes within 1.2 km.\nBIG BETA are prototypes for modders to build on, not finished enemies. TYPE picks which one, and lists any your mods add. WAKES: AT THE START or WHEN A PILOT IS NEAR (1.2 km). Twelve at most.\nARRIVES (ATTACKS for a herd) holds your unit back until a time in the fight, or until an event brings it on.\nHerds close together wake together. Only 320 BETA think at once (200 on THE SEAWALL), 100 of them kept for BETA near the pilots, and the rest wait in the mass. The panel warns when your herds would pass that: spread them out, or set ATTACKS for some.\nDUPLICATE (Ctrl+D) puts a second one beside it, with the same settings. Delete removes it. The mission's own can be moved, but the ones its story needs can't be removed.\nRESET MAP puts everything back. The wheel zooms, right-drag pans."],
	["WAVES", "A wave set of yours keeps sending BETA beside the mission's own waves. It works on any map, ASHFALL and SADO ISLAND too.\nNEW WAVE SET makes one, and ADD SPAWN POINT puts down where its waves form up. With two or more, they take turns.\nIts rows set how big each wave is and what's in it, when the FIRST WAVE comes, how long between them (EVERY) and how many (WAVES). TARGET is YOUR FLIGHT, A POINT, or THE MISSION'S LINE. MAX NEAR TARGET holds the next wave back while that many are still alive there.\nRUNS: FROM THE START, or ON AN EVENT that does SWITCH WAVES.\nMISSION'S WAVES: OFF stops the mission's own, so only yours come."],
	["OBJECTIVES", "Give the pilots several things to do at once, such as holding a FARP while a convoy gets out. Up to 12 in a mission. The HUD shows 4 at a time, each with its number, and says how many more there are.\nNEW OBJECTIVE makes one. Type WHAT TO DO, and set its MARKER: NONE, A PLACE, or one of your units. On a convoy it goes along with it.\nTO WIN: NEEDED, or OPTIONAL. An optional one says so on the HUD, and never wins or loses the mission.\nSHOWS: FROM THE START, or WHEN ADDED: it waits for an event that adds it.\nAn event gets one done, or fails it. MAKE AN EVENT THAT GETS IT DONE writes a likely one, such as when the convoy arrives, and opens it for you to change. One event can do it for several. The first result counts.\nALL DONE: YOU WIN, once every needed one is done. If a needed one still has to come, the win waits for it. ONE FAILS: YOU LOSE, or CARRY ON with the rest.\nFor a second part of the mission, make an event WHEN ALL OBJECTIVES DONE that does ADD AN OBJECTIVE. It comes before the win.\nThe first open one on the list has the waypoint, and an AI flight lead goes there. MOVE UP changes the order. MARK A PLACE in an event comes before it, till CLEAR THE MARK."],
	["EVENTS", "An event is WHEN something happens, DO something.\nWHEN: AT A TIME, A STAGE STARTS, AFTER KILLS, A UNIT IS LOST, BETA REACH A POINT (PICK THE POINT ON THE MAP) or AT ONCE. On BLACK MARROW, also THE SUPERIOR IS DEAD, GATES ARE OPEN or THE FLIGHT IS DEEP. On a mission with an evacuation, also CIVILIANS SAVED or CIVILIANS LOST. With a CONVOY or ENEMY TSFs on the map, also A CONVOY ARRIVES or ENEMY TSFs GET AWAY. With OBJECTIVES of your own, also ALL OBJECTIVES DONE.\nAFTER waits for another event first. That's how chains are built, and a time then counts from that event.\nDO: BRING ON A RESERVE, ORDER A UNIT, WAKE A HERD, MOVE A HERD, SWITCH WAVES, CP SAYS, NEW OBJECTIVE, MARK A PLACE, CLEAR THE MARK, OWN RADIO LINE, PLAY MUSIC, MUSIC FADES OUT, SUPPLY DROP, ARTILLERY BARRAGE, BOMBER RUN, YOU WIN or YOU LOSE. BLACK MARROW has BETA SURGE, and leaves out the ones that need open ground. With OBJECTIVES of your own, also ADD AN OBJECTIVE, OBJECTIVE DONE and OBJECTIVE FAILED. ADD AN ACTION does more than one at once: CP calls it, and the tanks arrive.\nNEW OBJECTIVE changes the one objective's words on the HUD, in a mission without OBJECTIVES of your own. Set THE MARKER to GOES TO A PLACE and the marker moves there too. MARK A PLACE moves the marker on its own, under a name you type. An AI flight lead flies to it, and it stays until you set another or CLEAR THE MARK.\nBRING ON A RESERVE can also bring the mission's own reserves in sooner, such as THE SEAWALL's three A-10s. Their radio calls come with them.\nMOVE A HERD puts what's left of a BETA HERD or LASER-CLASS group of yours at another point at once, on the ground or falling from a height.\nREPEAT fires it again every so often, as many TIMES as you set.\nON THE HUD shows every pilot what an event is waiting for: a countdown, or a count such as 120 / 500, under words of your own. Four at once at most.\nCHANCE is how likely an event is to happen when its moment comes. PICK ONE OF puts events in a group, and only one of the group happens each flight. Leave a way to win that doesn't go by luck.\nTimes count from the start of the fight, not from the hangar. FROM can start the clock at a later stage instead, such as TOWN HOLD on THE SEAWALL.\nCP SAYS uses lines CP has already recorded: 130 general ones for any map, plus the mission's own.\nPILOT SAYS has one of the flight's AI pilots say a short line in their own voice, such as “Moving to the next waypoint.” With no AI pilot flying, nobody says it.\nPLAY MUSIC picks one of the game's own tracks. It loops until another track takes over, or MUSIC FADES OUT brings the mission's own music back."],
	["RADIO", "An event that does OWN RADIO LINE has someone speak on the radio, in words of your own (200 letters at most).\nWHO SPEAKS: CP, one of your own speakers, or a ready-made one: civilians, a bus driver, police, infantry, a tank crew, artillery, a medic, a TSF pilot, a duty officer and more.\nSOUND: your own WAV or MP3 for the line, up to 30 seconds. Without one the words show alone. USE A SOUND FILE picks one from your PC, and PLAY plays it. It goes through the radio's sound and volume like any other call, brought to the same loudness.\nThe RADIO tab is where you make a speaker of your own, with a NAME, a ROLE and a PICTURE, and where your sounds are listed. REPLACE there changes a sound in every line that uses it.\nTHIS MISSION'S CP: THE GAME'S CP, or one of your speakers. With your own, every CP call goes out under their name and the game's CP doesn't speak, so those calls show as text. CP'S CALLS lets you give any of them a sound.\nA mission holds 12 speakers and 40 sounds, 3 MB in all, which is about four minutes. The sounds are saved in the mission's file. With a wing, the others get them while you're in the briefing room. A line whose sound hasn't come across yet shows its words."],
	["PLAYERS", "SCALE TO PLAYERS (RULES) fits the mission to how many are flying it. Say how many it's built for. With fewer players the herds and waves shrink, with more they grow: built for 4, one player gets half as many BETA and eight get 1.4 times as many.\nA herd or a wave never shrinks below 300, and one that's 300 or less keeps its size. With waves, fewer come at once instead. The kills your events wait for change with them. Laser-class, Heavy Laser-class, Fort-class, enemy TSFs and your own side stay as they are.\nMINIMUM PLAYERS, on a unit of yours or a wave set, keeps it out unless at least that many are flying: a second Fort-class for 4 or more, say. An event that waits for something that isn't there doesn't happen, and an objective nothing else can get done is left out. TEST tells you if that leaves no way to win.\nOnly players count, not AI wingmen or anyone who picked WATCH. It's settled at launch, and stays that way if someone joins or leaves. In PvP the BETA change the same way, KILL GOAL doesn't.\nFLY AS, on TEST, tries the mission as if that many were flying."],
	["TESTING IT", "TEST lists everything that stops the mission flying, then what may not play the way you meant. Click a line to go to it.\nWATCH there plays it with your TSF on the autopilot and a free camera: WASD moves, the mouse looks, the wheel zooms. Nothing can hurt your TSF while you watch. TAB follows each TSF of your flight in turn. F6 hands you the controls: on a wingmate, you take its place, and its pilot takes yours. F6 again goes back to watching. It works in FLY too.\nM opens the live map: every unit and herd where it is now, the events that have fired and what the rest are waiting for. Click the map to fly the camera there. STOP by an event halts the fight as it fires, P stops it and starts it, + and - run it at x2 or x4.\nWhen it ends you're back at TEST, with what happened and when."],
	["FLYING IT", "Alone: FLY on TEST, or CUSTOM MISSIONS on the main menu. WATCH beside it plays the mission with the free camera, as on TEST. EDIT there opens the mission here.\nWith your wing: pick it on the mission board's CUSTOM MISSIONS tab, then prime it like any sortie. Everyone flies the same one, even without the file.\nOnce it's primed, each of you can pick FLY or WATCH on the mission board (CO-OP only). With WATCH your TSF flies itself and you get the free camera. F6 takes the controls, and F6 again hands them back. Your TSF can be hurt and lost like any other. There's no live map, stopping or x2 and x4 with a wing.\nIf your TSF is lost, F6 while you spectate is the free camera. The host can turn the free camera off in HOST SETTINGS.\nPlayers can join one that's already started if the host ticks that in HOST SETTINGS. It has to be CO-OP, on an empty map, ASHFALL, SADO ISLAND, LASERJAGD: HORDE or HIVE BEACH: HORDE, and the flight needs a free place: an AI wingman keeps theirs. They land at the RESPAWN POINT or COMMAND POST nearest the flight, else at the flight's start.\nCustom missions are off the record: nobody's pilot is lost, and there are no medals. Your kills earn commissary credits, doubled if you win. A win you come back from gives XP by the mission's grade, if you have the kills for it (15 for D, 40 for C, 90 for B, 160 for A, 240 for S), and a win drops cards and cosmetics. None of those if you joined after the halfway point. WATCH earns nothing, even if you take the controls."],
	["SHARING", "A custom mission is one small file in %APPDATA%\\Godot\\app_userdata\\NDIV\\operations. Send the file, and the other player puts it in the same folder. Your own sounds are in it. Or COPY AS TEXT, and they PASTE TEXT: that leaves the sounds out, and TEST says which are missing.\nAn AI agent can write one for you: see MISSION_KIT in the game folder."],
]

const TAB_OF := {HOME: "mission", PICK: "mission", FILES: "mission", WRITE: "mission", HELP: "mission", RULES: "rules", RESULT: "test"}

var menu
var desk  # operation_editor.gd, while the builder's up
var doc_no := 0  # (one more each time another mission takes the draft's place: the builder's UNDO starts again)
var pages := {}
var catalog := {}
var maps := {}
var doc := {}
var saved := {}
var source := ""
var note: Label
var next_l: Label
var orders: Label
var title_l: Label
var edit_name: LineEdit
var save_note: Label
var fields := {}
var rules_hint: Label
var _heading := ""  # (a RULES heading waiting for its first row: one with none is never drawn)
var play := false  # (CUSTOM MISSIONS: pick and fly only)
var _draft := {}  # (the builder's draft, its saved copy and its file, kept while CUSTOM MISSIONS borrows the page. The file too: without it SAVE wrote the draft over the mission last picked there)
var _picked := ""  # (the file last picked in a list)
var from_list := false  # (CUSTOM MISSIONS' EDIT opened the builder: its BACK goes back to that list)
static var shelf := ""  # (CUSTOM MISSIONS shows only this mod's missions: play_mod. Static: a flight comes back to the same list)
static var _kept := {}  # (the same three when the menu goes: an unsaved mission is still there after flying it)
## Where a flight from here comes back to when the menu's next made: {"to": "builder" (TEST RESULT) / "play" (CUSTOM MISSIONS' list),
## "at": the file, "watch"}. Empty: the main menu, as any other way into it.
static var back := {}


func setup(host, missions_page: VBoxContainer) -> void:
	name = "GameOperations"
	menu = host
	var captions = {HOME:"MISSION", PICK:"CHANGE THE MISSION OR MAP", RULES:"RULES", FILES:"OPEN A CUSTOM MISSION", WRITE:"SAVE AS", HELP:"MISSION BUILDER HELP", RESULT:"TEST"}
	for k in captions:
		pages[k] = menu._page_box(k, "// " + captions[k])
	var home = pages[HOME]
	title_l = _label(home, menu.CYAN)
	title_l.add_theme_font_size_override("font_size", 18)
	orders = _label(home, Color(0.86, 0.92, 0.96))
	orders.add_theme_font_size_override("font_size", 14)
	var under := Control.new()
	under.custom_minimum_size.y = 4
	home.add_child(under)
	_button(home, "CHANGE THE MISSION OR MAP", _missions, "mission")
	_button(home, "OPEN A CUSTOM MISSION", _files, "files")
	_button(home, "SAVE AS…", _save_as, "save_as")
	var text := _pair(home)
	_button(text, "COPY AS TEXT", _copy, "copy").tooltip_text = "The whole mission as text, to send to someone or give to an AI."
	_button(text, "PASTE TEXT", _paste, "paste").tooltip_text = "A mission someone sent you, or one an AI wrote."
	_maker_boxes(home)
	_button(home, "HELP", _help, "help").tooltip_text = "F1"
	var go := _pair(home)
	_button(go, "FLY", _fly, "fly")
	_button(go, "WATCH", _fly.bind(true), "watch")  # (the Developer 2026-12-20: "spectating the mission as built")
	_button(go, "EDIT", _edit, "edit")
	for k in ["copy", "paste", "fly", "watch", "edit"]:
		fields[k].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_l = _label(home, menu.DIM)
	next_l.add_theme_font_size_override("font_size", 13)
	next_l.text = "RULES sets what the mission allows. UNITS and WAVES put things on the map, OBJECTIVES says what to do, and EVENTS make things happen. TEST flies it."
	note = _label(home, menu.AMBER)
	_button(home, "BACK", _close, "back")
	var write = pages[WRITE]
	_label(write, menu.CYAN).text = "NAME"
	edit_name = menu._edit("")
	edit_name.max_length = 60
	edit_name.text_submitted.connect(func(_value): _save())
	write.add_child(edit_name)
	save_note = _label(write, menu.AMBER)
	_button(write, "SAVE", _save)
	_button(write, "BACK", _home.bind("save_as"))
	var help = pages[HELP]
	_button(help, "BACK", _home.bind("help"))  # (first: the menu focuses a page's first button, and a long page follows its focus)
	for g in GUIDE:
		var h: Label = _label(help, menu.CYAN)
		h.text = g[0]
		for para in String(g[1]).split("\n"):
			var l: Label = _label(help, Color(0.86, 0.92, 0.96))
			l.add_theme_font_size_override("font_size", 14)
			l.text = para
		help.add_child(Control.new())  # (a gap before the next heading)
	_button(help, "BACK", _home.bind("help"))
	if not back.is_empty():
		_come_back.call_deferred()


## The maker's own words, on MISSION: YOUR BRIEFING (the mission board's page and the base's briefing room say it before the flight)
## and YOUR NAME under it.
func _maker_boxes(home) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	home.add_child(box)
	fields["maker"] = box
	var h := _label(box, menu.DIM)
	h.add_theme_font_size_override("font_size", 13)
	h.text = "YOUR BRIEFING"
	fields["brief_l"] = h
	var t := TextEdit.new()
	var like: LineEdit = menu._edit("")
	t.add_theme_font_override("font", Game.font)
	t.add_theme_font_size_override("font_size", 14)
	t.add_theme_color_override("font_color", menu.AMBER)
	t.add_theme_color_override("font_placeholder_color", Color(menu.DIM, 0.55))
	for k in ["normal", "focus"]:
		var sb = like.get_theme_stylebox(k).duplicate()
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		t.add_theme_stylebox_override(k, sb)
	like.free()
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.custom_minimum_size.y = 84
	t.placeholder_text = "What the pilots read before they fly. Each line is said on its own."
	t.text_changed.connect(_briefed)
	box.add_child(t)
	fields["briefing"] = t
	var h2 := _label(box, menu.DIM)
	h2.add_theme_font_size_override("font_size", 13)
	h2.text = "YOUR NAME"
	var a: LineEdit = menu._edit("")
	a.max_length = Ops.AUTHOR_MAX
	a.placeholder_text = "Shown with the mission"
	a.add_theme_color_override("font_placeholder_color", Color(menu.DIM, 0.55))
	a.text_changed.connect(func(v): _maker("author", v.strip_edges()))
	box.add_child(a)
	fields["author"] = a


## The briefing as it's typed, held to what a mission can carry (Ops.BRIEF_MAX letters, BRIEF_LINES lines).
func _briefed():
	var t: TextEdit = fields.briefing
	var v := t.text
	while Ops.brief_lines(v).size() > Ops.BRIEF_LINES:
		v = v.left(v.strip_edges(false, true).rfind("\n"))
	v = v.left(Ops.BRIEF_MAX)
	if v != t.text:
		var at := Vector2i(t.get_caret_column(), t.get_caret_line())
		t.text = v
		t.set_caret_line(mini(at.y, t.get_line_count() - 1))
		t.set_caret_column(at.x)
	_brief_count()
	_maker("briefing", v.strip_edges())


func _brief_count():
	var n: int = fields.briefing.text.length()
	fields.brief_l.text = "YOUR BRIEFING" + ("   %d / %d,  %d / %d LINES" % [n, Ops.BRIEF_MAX, Ops.brief_lines(fields.briefing.text).size(), Ops.BRIEF_LINES] if n > 0 else "")


func _maker(key: String, v: String):
	if doc.is_empty() or String(doc.get(key, "")) == v:
		return
	if v == "":
		doc.erase(key)
	else:
		doc[key] = v
	title_l.text = doc.title + ("   (NOT SAVED)" if doc != saved else "")
	if desk != null:
		desk.typed()


## The menu made again after a flight from here: straight back where it was flown from (the Developer 2026-12-22, the test run).
func _come_back():
	var b := back
	back = {}
	if menu._leaving:
		return
	if b.to == "play":  # (the mission's own page, FLY / WATCH / EDIT, not the list: one of the game's examples too. BACK is the list)
		play_open(b.at)
		if b.at != "" and not catalog.is_empty():
			_load(b.at)
			if not doc.is_empty():
				_home("watch" if b.watch else "fly")
		return
	from_list = bool(b.get("from_list", false))
	_builder_back()
	if _catalog():
		_desk_open()
		_test()


## TEST: everything that stops it flying, what may not play as meant, FLY and WATCH, and what the last test did (test_log.gd's
## record). A problem, a warning or an event is a button: it goes to the thing it's about.
func _test():
	var box = pages[RESULT]
	_clear(box)
	var a: Dictionary = Audit.audit(doc)
	var bad: Array = a.problems
	var head := _label(box, Color(0.45, 1.0, 0.6) if bad.is_empty() else menu.AMBER)
	head.add_theme_font_size_override("font_size", 18)
	head.text = "Ready to fly." if bad.is_empty() else ("1 thing to fix before it can fly." if bad.size() == 1 else "%d things to fix before it can fly." % bad.size())
	var first: Button = null
	for p in bad:
		var said := String(p.problem)
		if p.has("try") and not (p["try"] is Array or p["try"] is Dictionary) and not said.contains(str(p["try"])):
			said += "  (try %s)" % str(p["try"])
		var b := _finding(box, p.path, said, menu.AMBER)
		first = b if first == null else first
	if bad.is_empty():
		var go := _pair(box)
		first = _button(go, "WATCH", _fly.bind(true))
		for b in [first, _button(go, "FLY", _fly)]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_line(box, "WATCH: the AI flies your TSF and you look round. M there opens the live map, F6 gives you the controls.", menu.DIM)
		_as_row(box)
	if not a.warnings.is_empty():
		_line(box, "WORTH A LOOK", menu.AMBER)
		for q in a.warnings:
			_finding(box, q.path, q.warning, Color(0.86, 0.92, 0.96))
	if desk != null and not desk.strip.tested().is_empty():
		_last_test(box)
	_show(RESULT, first)


## FLY AS N PLAYERS: a mission that changes with the players (player_scale.gd), tried as any number of them. You still fly it alone.
static var test_as := 1


func _as_row(box):
	if desk == null or not Ops.PlayerScale.used(doc.changes):
		return
	var l: Label
	var says := func(): return Ops.PlayerScale.says(doc.changes, test_as, func(k): return desk.waves.name_of(k.substr(4)) if k.begins_with("set:") else String(desk.map.item(k).get("name", k)))
	desk._row_in(box, "FLY AS", "", func(dir):
		test_as = posmod(test_as - 1 + dir, 8) + 1
		box.get_meta("fly_as").text = "%d PLAYER%s" % [test_as, "" if test_as == 1 else "S"]
		box.get_meta("fly_as_l").text = says.call())
	var b: Button = box.get_child(box.get_child_count() - 1).get_child(2)
	b.text = "%d PLAYER%s" % [test_as, "" if test_as == 1 else "S"]
	b.tooltip_text = "Only the count: the herds, waves and units that many players get. You still fly it alone."
	box.set_meta("fly_as", b)
	l = _line(box, says.call(), menu.CYAN)
	box.set_meta("fly_as_l", l)


## One of TEST's findings: what it's about, what's wrong with it, and a click takes you there.
func _finding(box, path: String, said: String, colour: Color) -> Button:
	var at := _about(path)
	var b: Button = menu._button((at + ":  " if at != "" and not said.begins_with(at) else "") + said, func(): desk.show_path(path))
	b.add_theme_font_size_override("font_size", 14)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_color_override("font_color", colour)
	b.tooltip_text = path
	box.add_child(b)
	return b


## A path in the file as the builder names it: "EVENT 3", "4 IFVs", "HEAVY FLANK".
func _about(path: String) -> String:
	var bits := path.split(".")
	if path.begins_with("changes.events["):
		return "EVENT %d" % (int(path.get_slice("[", 1)) + 1)
	if path.begins_with("changes.place.") and bits.size() > 3 and desk != null:
		var it: Dictionary = desk.map.item(bits[3])
		return String(it.name) if not it.is_empty() else bits[3].replace("_", " ").to_upper()
	if path.begins_with("changes.objectives.list["):
		return "OBJECTIVE %d" % (int(path.get_slice("[", 1)) + 1)
	if path.begins_with("changes.objectives"):
		return "OBJECTIVES"
	if path.begins_with("changes.radio") or path.begins_with("sounds"):
		return "RADIO"
	if path in ["author", "briefing"]:
		return "YOUR NAME" if path == "author" else "YOUR BRIEFING"
	if path.begins_with("changes.director.sets.") and desk != null:
		return desk.waves.name_of(bits[3])
	return ""


func _last_test(box):
	var r: Dictionary = TestLog.last
	_line(box, "THE LAST TEST", menu.AMBER)
	var how := {"won": "The mission was won", "lost": "The mission was lost", "over": "The mission ended", "stopped": "You ended the test", "time": "The time ran out"}
	var into := float(r.ran_s) - float(r.fight_starts_s)
	_line(box, "%s after %s%s." % [how.get(r.ended, "The test ended"), _mmss(into if float(r.fight_starts_s) >= 0.0 else float(r.ran_s)), "" if float(r.fight_starts_s) >= 0.0 else ", before the fight started"], menu.CYAN)
	if int(r.get("players", 0)) > 0:
		_line(box, "Flown as %d player%s." % [int(r.players), "" if int(r.players) == 1 else "s"], menu.DIM)
	var bits := PackedStringArray(["%d BETA killed by your flight" % int(r.beta.killed_by_flight), "%d awake at the most" % int(r.beta.most_awake)])
	var lost := PackedStringArray()
	for a in (r.allies as Dictionary).values():
		if int(a.left) < int(a.had):
			lost.append("%d of %s" % [int(a.had) - int(a.left), a.name] if int(a.left) > 0 else String(a.name))
	bits.append("TSFs lost: %s" % (", ".join(PackedStringArray((r.flight.lost as Dictionary).keys())) if not (r.flight.lost as Dictionary).is_empty() else "none"))
	bits.append("Allies lost: %s" % (", ".join(lost) if not lost.is_empty() else "none"))
	for a in (r.allies as Dictionary).values():
		if a.has("arrived"):
			bits.append("%d of %s got there" % [int(a.arrived), a.name])
	for f in (r.get("enemy_tsfs", {}) as Dictionary).values():
		bits.append("%s: %s" % [f.name, ("not this time" if f.has("not_this_time") else "never came") if float(f.came_s) < 0.0 else ("%d down" % int(f.down)) + (", %d got away" % int(f.got_away) if int(f.got_away) > 0 else "")])
	_line(box, ".  ".join(bits) + ".")
	if bool(r.flight.player_unhurt):
		_line(box, "You couldn't be hurt while you watched." if (r.flight.takeovers as Array).is_empty() else "You took the controls at %s." % _mmss(float(r.flight.takeovers[0].t) - maxf(float(r.fight_starts_s), 0.0)), menu.DIM)
		var sw: Array = r.flight.get("swamped_s", [])
		if not sw.is_empty():
			_line(box, "Your TSF was swamped %s: a player would have been lost." % ("once" if sw.size() == 1 else "%d times" % sw.size()), menu.AMBER)
	for g in (r.get("objectives", {}) as Dictionary).values():
		_line(box, "%s%s: %s" % [g.words, "  (optional)" if g.optional else "", "not done" if String(g.state) == "not done" else "%s at %s" % [g.state, _mmss(float(g.settled_s) - maxf(float(r.fight_starts_s), 0.0))]],
			Color(0.45, 1.0, 0.6) if String(g.state) == "done" else (menu.AMBER if String(g.state) == "failed" else menu.DIM))
	for i in (r.events as Array).size():
		var e: Dictionary = r.events[i]
		var hit := int(e.fired) > 0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		box.add_child(row)
		var t: Label = menu._label(_mmss(float(e.at_s[0]) - maxf(float(r.fight_starts_s), 0.0)) if hit else ("NEVER" if not bool(e.get("not_this_time", false)) else "NO"), 13, Color(0.45, 1.0, 0.6) if hit else (menu.AMBER if not bool(e.get("not_this_time", false)) else menu.DIM))
		t.custom_minimum_size.x = 46
		t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(t)
		var b: Button = menu._button("%d.  %s" % [i + 1, e.text] + ("\n%d times in all" % int(e.fired) if int(e.fired) > 1 else ("\n" + String(e.waiting_for) if not hit and String(e.waiting_for) != "" else "")), _to_event.bind(String(e.id)))
		b.add_theme_font_size_override("font_size", 13)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	for k in r.wave_sets:
		var w: Dictionary = r.wave_sets[k]
		_line(box, "%s: %s" % [w.name, ("%d sent" % int(w.sent)) if int(w.sent) > 0 else ("none sent, and never switched on" if not w.on else "none sent" + ((", held by " + String(w.held_by)) if String(w.held_by) != "" else ""))])


## An event of the last test's, by its id: the list may have changed since.
func _to_event(id: String):
	var evs: Array = doc.changes.get("events", [])
	for i in evs.size():
		if String(evs[i].get("id", "")) == id:
			desk._open_event(i)
			return


func _mmss(t: float) -> String:
	return "%d:%02d" % [int(maxf(t, 0.0)) / 60, int(maxf(t, 0.0)) % 60]


func _line(box, text: String, colour = Color(0.86, 0.92, 0.96)) -> Label:
	var l := _label(box, colour)
	l.add_theme_font_size_override("font_size", 14)
	l.text = text
	return l


## HELP (F1 on any of the builder's pages): the player guide.
func _help():
	_show(HELP, pages[HELP].get_child(0))


func _label(box, color) -> Label:
	var l: Label = menu._label("", 15, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = menu.COL_W - 26
	box.add_child(l)
	return l


func _button(box, caption, cb, key := "") -> Button:
	var b: Button = menu._button(caption, cb)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = caption
	box.add_child(b)
	if key != "":
		fields[key] = b
	return b


## Two buttons side by side, half a row each.
func _pair(box) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	return row


func _clear(box):
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func tab_of(id) -> String:
	return TAB_OF[id]


func _show(id, focus = null):
	if desk != null:
		desk.host(id, focus)
		return
	menu._show_page(id)
	menu._pilot.hide()
	menu._fit_page()
	if is_instance_valid(focus) and focus.visible and focus.focus_mode != Control.FOCUS_NONE:
		focus.grab_focus.call_deferred()


## DEVELOPER MENU > MISSION BUILDER.
func open():
	if menu._leaving:
		return
	from_list = false
	_builder_back()
	if _catalog():
		_desk_open()
		_home("mission")


## The builder's screen, over the menu (operation_editor.gd).
func _desk_open():
	if desk != null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	menu.add_child(layer)
	desk = Editor.new()
	layer.add_child(desk)
	desk.open(menu, self)


func _desk_close():
	if desk == null:
		return
	var d = desk
	desk = null
	d.close()
	d.get_parent().queue_free()


## The builder's own draft back in the page, after CUSTOM MISSIONS had it.
func _builder_back():
	if play:
		play = false
		doc = _draft.get("doc", {})
		saved = _draft.get("saved", {})
		source = _draft.get("source", "")
		_draft = {}
		doc_no += 1


func _exit_tree():
	var d = _draft if play else {"doc": doc, "saved": saved, "source": source}
	if not d.get("doc", {}).is_empty():
		_kept = d


## A mod's entry on the main menu (Mods.mission_tabs): CUSTOM MISSIONS with that mod's alone. "": all of them.
func play_mod(id: String):
	shelf = id
	play_open()


## The main menu's CUSTOM MISSIONS: the player's own and the game's examples, to pick one and fly, watch or edit it.
## at: the file to stand on (coming back from EDIT). The list is the whole one, or a mod's own (play_mod).
func play_open(at := ""):
	if menu._leaving:
		return
	_desk_close()
	if not play:
		_draft = {"doc": doc, "saved": saved, "source": source}
		doc = {}
		saved = {}
		source = ""
	play = true
	if _catalog():
		_files("", at)


## CUSTOM MISSIONS > EDIT (the Developer 2026-12-21: "add the edit button to custom missions too"): the picked mission in the
## builder. Another draft with unsaved changes there is asked about first. This one with unsaved changes: it goes on.
func _edit():
	if menu._leaving:
		return
	var d = doc
	var path = source
	_builder_back()
	from_list = true
	if not _catalog():
		return
	_desk_open()
	if path != "" and path == source and doc != saved:
		_home("mission")
		return
	_replace(d, path)


func _catalog() -> bool:
	if catalog.is_empty():
		for b in Ops.bases():
			if b.zones.is_empty():
				continue
			catalog[b.id] = b
			for z in b.zones:
				maps[z.zone] = z.name
	if catalog.is_empty():
		orders.text = "No missions are available."
		for b in fields.values():
			b.disabled = true
		fields.back.disabled = false
		_show(HOME)
		return false
	if doc.is_empty() and not play and catalog.has(_kept.get("doc", {}).get("base", "")):
		doc = _kept.doc
		saved = _kept.saved
		source = _kept.source
		doc_no += 1
	elif doc.is_empty() and not play:
		var id = "seawall" if catalog.has("seawall") else catalog.keys()[0]
		doc = _fresh(id, "")
		saved = doc.duplicate(true)
		doc_no += 1
	return true


## A new draft: the mission as the game flies it (THE SEAWALL too, which used to open as a 15-minute HOLD OUT).
func _fresh(id, zone) -> Dictionary:
	var d = Ops.new_doc(id)
	if zone != "":
		d.zone = zone
	d.changes = {}
	d.title = catalog[id].name.left(60)
	if not doc.is_empty() and doc.has("author"):
		d.author = doc.author  # (still the same maker)
	return d


func _home(focus := "mission", msg := ""):
	note.text = msg
	note.visible = msg != ""
	if not doc.is_empty():
		var sm := Ops.summary(doc)
		title_l.text = doc.title + ("   (NOT SAVED)" if doc != saved else "") + ("\nBY " + String(doc.author).to_upper() if play and doc.has("author") else "")
		orders.text = ("%s\n%s" % [sm[0], sm[1]]).strip_edges()
		if play and doc.has("briefing"):
			orders.text = "\n".join(Ops.brief_lines(String(doc.briefing))) + "\n\n" + orders.text
		if fields.briefing.text.strip_edges() != String(doc.get("briefing", "")):
			fields.briefing.text = String(doc.get("briefing", ""))
		if fields.author.text.strip_edges() != String(doc.get("author", "")):
			fields.author.text = String(doc.get("author", ""))
		_brief_count()
	fields.maker.visible = not play
	for k in ["mission", "save_as", "files", "copy", "paste", "help"]:
		fields[k].visible = not play  # (CUSTOM MISSIONS: BACK is the way to its list, list item 25)
	next_l.visible = not play
	fields.copy.get_parent().visible = not play
	if Ops.files().is_empty():
		fields.files.visible = false
	fields.fly.get_parent().visible = play and not doc.is_empty()  # (the builder's own are on TEST)
	fields.back.visible = desk == null
	pages[HOME].set_meta("title", "// CUSTOM MISSIONS" if play else "// MISSION")
	_show(HOME, fields.get(focus))


## CHANGE THE MISSION OR MAP: every mission, and under one that flies on several maps, its maps (it was CHOOSE MAP and CHOOSE SORTIE, two
## ways round one choice). The draft's own is amber.
func _missions():
	var box = pages[PICK]
	_clear(box)
	box.set_meta("title", "// CHANGE THE MISSION OR MAP")
	_label(box, menu.CYAN).text = "Pick the mission to build on."
	var focus
	var list: Array = catalog.values()
	var empty := list.filter(func(b): return b.open)
	empty.sort_custom(func(x, y): return String(x.name) < String(y.name))
	for b in list.filter(func(b): return not b.open) + empty:
		if not empty.is_empty() and b == empty[0]:
			_label(box, menu.CYAN).text = "Or an empty map: no BETA, no objectives."
		var several: bool = b.zones.size() > 1
		if several:
			_label(box, menu.DIM).text = b.name
		for z in b.zones:
			var into = box
			if several:
				into = MarginContainer.new()
				into.add_theme_constant_override("margin_left", 22)
				box.add_child(into)
			var button = _button(into, z.name if several else b.name, _choose.bind(b.id, z.zone))
			if b.id == doc.base and z.zone == doc.zone:
				focus = button
				button.add_theme_color_override("font_color", menu.AMBER)
	_label(box, menu.CYAN).text = "Or your own map, from a height picture."
	_button(box, "MAP IMPORT", func(): menu.open_map_import(doc != saved))
	_button(box, "BACK", _home.bind("mission"))
	_show(PICK, focus)


## Units moved, removed or placed on the MAP page (or events naming them): they belong to this map and roll.
func _stock_edits() -> bool:
	var pl = doc.get("changes", {}).get("place")
	return pl is Dictionary and (not pl.get("update", {}).is_empty() or not pl.get("remove", []).is_empty())


func _map_edits() -> bool:
	return doc.get("changes", {}).get("place") is Dictionary or doc.get("changes", {}).get("events") is Array


func _choose(id, zone):
	if id == doc.base:
		if zone != doc.zone and _map_edits():
			_replace(_fresh(id, zone), "", "Your units and events are for %s. Start again on %s?" % [maps[doc.zone], maps[zone]])
			return
		doc.zone = zone
		_home("mission")
		return
	_replace(_fresh(id, zone), "")


## The draft gives way to another: asked first when that loses work (why: the question, when it isn't the unsaved changes).
func _replace(d, path, why := "", pasted := false):
	if doc != saved or why != "":
		var box = pages[PICK]
		_clear(box)
		box.set_meta("title", "// UNSAVED CHANGES" if why == "" else "// ANOTHER MAP")
		_label(box, menu.CYAN).text = why if why != "" else "%s has unsaved changes. Replace it with %s?" % [doc.title, d.title]
		_button(box, "KEEP EDITING", _home.bind("mission"))
		_button(box, "REPLACE IT" if why == "" else "START AGAIN", _accept.bind(d, path, pasted))
		_show(PICK)
		return
	_accept(d, path, pasted)


## pasted: it came off the clipboard, so it's not saved anywhere yet.
func _accept(d, path, pasted := false):
	doc = d.duplicate(true)
	saved = {} if pasted else doc.duplicate(true)
	source = path
	doc_no += 1
	_home("mission" if not play else "fly")


func _pick_back():
	_home("mission")


func _duration(seconds) -> String:
	var n := int(seconds)
	return "%d min" % (n / 60) if n % 60 == 0 else "%d:%02d" % [n / 60, n % 60]


## The draft's title, and its map under it where the two differ (THE SEAWALL is both).
func _named() -> String:
	return doc.title if doc.title == maps[doc.zone] else "%s\n%s" % [doc.title, maps[doc.zone]]


## scroll: where the page stands once it's built (from the top, or where it was when MODE builds it again).
func _rules(scroll := 0):
	var box = pages[RULES]
	_clear(box)
	_label(box, menu.CYAN).text = _named()
	var how := _label(box, menu.DIM)
	how.add_theme_font_size_override("font_size", 13)
	how.text = "Left / right, or click, to change a rule. Changed rules are amber."
	var b = catalog[doc.base]
	var caps = b.caps
	_heading = "MISSION"
	if b.grades.size() > 1:
		_setting("grade", "GRADE", b.grades, b.grades)
	if caps.get("breach", false):
		_setting("breach", "SCRIPTED BREACH", [true,false], ["ON","OFF"])
	if _timed(b):
		var seconds := [0]
		var names := ["STANDARD"]
		for mins in range(ceili(float(caps.hold_min) / 60.0), floori(float(caps.hold_max) / 60.0) + 1):
			seconds.append(mins * 60)
			names.append("%d MIN" % mins)
		if doc.changes.has("hold_s") and not seconds.has(int(doc.changes.hold_s)):
			seconds.append(int(doc.changes.hold_s))
			names.append(_duration(doc.changes.hold_s))
		seconds.append(-1)  # (NO END: variant.gd "no_end")
		names.append("NO END")
		_setting("hold_s", "HOLD", seconds, names)
	if caps.get("evac", false) and _timed(b):
		_setting("evac_all", "EVACUATION", [false,true], ["AS ORDERED","UNTIL ALL ARE OUT"])  # (list item 44)
	_setting("seed", "ROLL", ["fresh",0], ["FRESH","FIXED"])
	_heading = "OPENING"
	if Ops.pvp(doc.changes) == "" and not Ops.landing(doc.base, doc.zone, Ops.Place.start_point(doc.changes.get("place"))).is_empty():
		_setting("insertion", "START", ["", "orbital"], ["STANDARD", "ORBITAL DROP"])  # (THE ORBITAL DROP: scripts/op_orbital.gd)
	var weather := [""]
	var labels := ["AS BRIEFED"]
	for k in Weather.PRESETS:
		if k.begins_with("dusk") and doc.changes.get("weather", "") != k:
			continue  # (TIME OF DAY has DUSK now: only a file that already says it keeps it)
		weather.append(k)
		labels.append(k.capitalize().to_upper())
	_setting("weather", "WEATHER", weather, labels)
	_setting("time_of_day", "TIME OF DAY", [""] + Weather.TIMES, ["AS BRIEFED", "DAWN", "DAY", "DUSK", "NIGHT"])
	if caps.get("tunnels", false):
		_heading = "THE HIVE"
		_setting("tunnel_start", "START", ["rim", "tunnel"], ["ON THE RIM", "IN THE TUNNELS"])
		_setting("tunnel_beta", "TUNNEL BETA", [1.0, 1.5, 2.0, 0.0, 0.5], ["STANDARD", "x1.5", "x2", "NONE", "x0.5"])
		_setting("tunnel_win", "YOU WIN", ["superior", "events"], ["SUPERIOR KILLED", "ON AN EVENT"])
	_heading = "BETA WAVES"
	if not caps.get("tunnels", false):
		_setting("active_cap", "ACTIVE BETA", Ops.ACTIVE_STEPS, ["STANDARD", "500", "1,000", "1,500", "2,000"])  # (Swarm.mission_cap)
	if caps.get("endless", false):
		_setting("endless", "WAVES", [false,true], ["STANDARD","ENDLESS"])
		# (THE WAVES, variant.gd WAVE_KEYS: the wave director's own waves, sized, spread, paced and mixed)
		_setting("wave_size", "WAVE SIZE", [1.0, 1.25, 1.5, 2.0, 0.5, 0.75], ["STANDARD", "x1.25", "x1.5", "x2", "x0.5", "x0.75"])
		_setting("wave_spread", "WAVE SPREAD", [1.0, 1.6, 2.5, 0.6], ["STANDARD", "LOOSE", "SCATTERED", "TIGHT"])
		_setting("wave_gap", "WAVE GAPS", [1.0, 1.5, 2.0, 0.5, 0.75], ["STANDARD", "x1.5 LONGER", "x2 LONGER", "x0.5 SHORTER", "x0.75 SHORTER"])
		_heading = "BETA CLASSES"
		_setting("wave_tank", "TANK-CLASS", [-1.0, 0.0, 0.25, 0.5, 0.75, 1.0], ["STANDARD", "NONE", "25%", "50%", "75%", "100%"])
		_setting("wave_grappler", "GRAPPLER-CLASS", [-1.0, 0.0, 0.1, 0.2, 0.3, 0.4, 0.5], ["STANDARD", "NONE", "10%", "20%", "30%", "40%", "50%"])
		_setting("wave_warrior", "WARRIOR-CLASS", [-1.0, 0.0, 0.05, 0.1, 0.2, 0.3], ["STANDARD", "NONE", "5%", "10%", "20%", "30%"])
		_setting("wave_destroyer", "DESTROYER-CLASS", [-1.0, 0.0, 0.02, 0.05, 0.1, 0.15], ["STANDARD", "NONE", "2%", "5%", "10%", "15%"])
	if not caps.get("endless", false):
		_heading = "BETA CLASSES"
	if caps.get("lasers", false) and not _laser_objective(b):
		_setting("lasers", "LASER-CLASS", [true,false], ["STANDARD","NONE"])
		if caps.get("heavy", false):
			_setting("heavy_lasers", "HEAVY LASER", [true,false], ["STANDARD","NONE"])  # (list item 47: its own switch)
	if caps.get("forts", false):
		_setting("forts", "FORT-CLASS", [true,false], ["STANDARD","NONE"])
	_heading = "PLAYERS"
	_setting("scale_players", "SCALE TO PLAYERS", [0] + range(1, 9), ["OFF", "BUILT FOR 1"] + range(2, 9).map(func(n): return "BUILT FOR %d" % n))  # (player_scale.gd)
	_setting("wing_speed", "WINGMEN'S SPEED", Ops.WING_SPEED_STEPS, ["NO LIMIT", "250 KM/H", "300 KM/H", "350 KM/H", "400 KM/H", "500 KM/H", "600 KM/H"])  # (Wingman.wing_top)
	_heading = "RESPAWNS AND PVP"
	_setting("respawns", "RESPAWNS", Ops.RESPAWN_STEPS, ["OFF", "3 EACH", "5 EACH", "10 EACH", "UNLIMITED"])  # (ARCADE RESPAWNS, list item 37: scripts/op_respawn.gd)
	if Ops.pvp(doc.changes) == "" and not caps.get("tunnels", false):
		_setting("takeover", "TAKEOVER", [false, true], ["OFF", "ON"])  # (TAKEOVER, list item 8: scripts/op_takeover.gd)
	_setting("pvp", "MODE", [""] + Ops.PVP_MODES, ["CO-OP", "TEAMS", "FREE FOR ALL"])  # (PvP, list item 38: scripts/pvp_match.gd)
	if Ops.pvp(doc.changes) != "":
		_setting("kill_goal", "KILL GOAL", Ops.KILL_GOALS, ["NONE", "5", "10", "20"])
	_heading = ""
	rules_hint = _label(box, menu.CYAN)
	rules_hint.hide()
	_refresh()
	_show(RULES, _first_value())
	box.get_meta("scroll").set_deferred("scroll_vertical", scroll)


func _timed(b) -> bool:
	# (variant.gd offers a hold only where the type has fight beats to time and no Laser-class job: THE SEAWALL, LINE CULL, INCURSION)
	return b.caps.get("hold",false)


func _laser_objective(b) -> bool:
	return b.type.begins_with("laserjagd")


## What a rule can't do, or changed with it, said right under its row (the page scrolls: a line at its foot went unseen).
func _tell(key, text):
	rules_hint.text = text
	var f = _field(key)
	if f == null:
		return
	var box = pages[RULES]
	box.move_child(rules_hint, f.get_parent().get_index() + (1 if rules_hint.get_index() > f.get_parent().get_index() else 0))
	rules_hint.show()
	(box.get_meta("scroll") as ScrollContainer).ensure_control_visible.call_deferred(rules_hint)


## A small heading, with a gap over it: the rows under it read as one group.
func _head(box, text):
	var h: Label = _label(box, menu.CYAN)
	h.add_theme_font_size_override("font_size", 13)
	h.text = text
	h.custom_minimum_size.y = 26
	h.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM


func _setting(key, caption, values, labels):
	if _heading != "":
		_head(pages[RULES], _heading)
		_heading = ""
	var row := HBoxContainer.new()
	pages[RULES].add_child(row)
	var l = menu._label(caption, 15, menu.DIM)
	l.custom_minimum_size.x = 138
	row.add_child(l)
	var prev = _button(row, "<", _step.bind(key, -1))
	Editor.slim(prev, 28)
	var b = Editor.slim(_button(row, "", _step.bind(key, 1)))
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.set_meta("key", key)
	b.set_meta("values", values)
	b.set_meta("labels", labels)
	b.set_meta("caption", caption)
	b.gui_input.connect(_arrow.bind(key))
	prev.gui_input.connect(_arrow.bind(key))
	prev.tooltip_text = "Previous " + caption.to_lower()
	var next = Editor.slim(_button(row, ">", _step.bind(key, 1)), 28)
	next.gui_input.connect(_arrow.bind(key))
	next.tooltip_text = "Next " + caption.to_lower()
	row.set_meta("field", b)


func _arrow(event, key):
	if event.is_action_pressed("ui_left", true) or event.is_action_pressed("ui_right", true):
		get_viewport().set_input_as_handled()
		_step(key, -1 if event.is_action_pressed("ui_left", true) else 1)


## The first rule's value, where RULES starts (it stood on its "<": ENTER went backwards).
func _first_value():
	for row in pages[RULES].get_children():
		if row.has_meta("field"):
			return row.get_meta("field")
	return null


func _field(key):
	for row in pages[RULES].get_children():
		if row.has_meta("field") and row.get_meta("field").get_meta("key") == key:
			return row.get_meta("field")
	return null


func _value(key, values):
	if key == "hold_s":
		return -1 if doc.changes.get("no_end", false) else int(doc.changes.get(key, 0))
	if key == "grade":
		return doc.get("grade", "")
	if key == "seed":
		return "fresh" if doc.get("seed", "fresh") is String else 0
	if key == "heavy_lasers":
		return Ops.heavy_on(doc.changes)  # (a file without it: as the Laser-class)
	if key == "respawns":
		return Ops.respawns(doc.changes)  # (a saved file's numbers come back as floats)
	if key == "wing_speed":
		return Ops.WING_SPEED_STEPS.reduce(func(a, s): return s if absf(s - float(doc.changes.get(key, 0))) < absf(a - float(doc.changes.get(key, 0))) else a)
	if key in ["active_cap", "scale_players"]:
		return int(doc.changes.get(key, 0))
	if key == "pvp":
		return Ops.pvp(doc.changes)
	if key == "kill_goal":
		return Ops.kill_goal(doc.changes)
	return doc.changes.get(key, values[0])


func _step(key, direction):
	var b = _field(key)
	var values = b.get_meta("values")
	var idx: int = values.find(_value(key, values))
	var v = values[posmod(idx + direction, values.size())]
	rules_hint.hide()
	if desk != null and not (key in ["grade", "seed"] and _stock_edits()):
		desk._snap()
	var ch: Dictionary = doc.changes
	if key == "respawns" and v == 0 and Ops.pvp(ch) != "":
		v = values[posmod(idx + direction * 2, values.size())]  # (PvP needs respawns: OFF is skipped)
		_tell(key, "PvP needs respawns. Set MODE to CO-OP to turn them off.")
	if key == "pvp":
		# (PvP, list item 38: it needs respawns, UNLIMITED unless a number is set; a kill goal of 10 to start; the page built
		# again for the KILL GOAL row)
		if v == "":
			ch.erase("pvp")
			ch.erase("kill_goal")
		else:
			ch.pvp = v
			if not ch.has("kill_goal"):
				ch.kill_goal = 10
		var said := ""
		if v != "" and Ops.respawns(ch) == 0:
			ch.respawns = Ops.RESPAWNS_UNLIMITED
			said = "PvP needs respawns: RESPAWNS set to UNLIMITED."
		_rules(pages[RULES].get_meta("scroll").scroll_vertical)
		if said != "":
			_tell("pvp", said)
		var f = _field("pvp")
		if f != null:
			f.grab_focus.call_deferred()
		if desk != null:
			desk.changed()
		return
	if key in ["grade", "seed"] and _stock_edits():
		# (the MAP page moved or removed the mission's own units: they're the roll's and the grade's, Codex's review)
		_tell(key, "You changed the mission's own units on the map, so GRADE and ROLL stay as they are. RESET MAP (UNITS) frees them.")
		return
	if key == "grade":
		doc.grade = v
	elif key == "seed":
		doc.seed = "fresh" if v is String else randi()
	elif key in ["lasers", "heavy_lasers"]:
		# (list item 47: the two switches apart; the file keeps "heavy_lasers" only where it differs from "lasers", so a
		# save from before the split, "lasers": false alone, still reads both off)
		var lz: bool = v if key == "lasers" else bool(ch.get("lasers", true))
		var hv: bool = v if key == "heavy_lasers" else Ops.heavy_on(ch)
		if lz:
			ch.erase("lasers")
		else:
			ch.lasers = false
		if hv == lz:
			ch.erase("heavy_lasers")
		else:
			ch.heavy_lasers = hv
	else:
		if key == "hold_s":
			ch.erase("no_end")
		if key == "hold_s" and v == -1:
			ch.erase("hold_s")
			ch.no_end = true
		elif v == values[0]:
			ch.erase(key)
		else:
			ch[key] = float(v) if key == "hold_s" else v
		var caps = catalog[doc.base].caps
		if caps.get("hold_needs_no_breach",true) and caps.get("breach",false):
			# The timed ending starts evacuation. Without it, the intact-wall path
			# would skip both the evacuation trigger and the order to return home.
			if key == "breach":
				if v:
					ch.erase("hold_s")
					ch.erase("no_end")
					ch.erase("evac_all")  # (it waits at the end of a hold: none with the breach)
				elif _timed(catalog[doc.base]):
					ch.hold_s = float(caps.hold_s)
			if key == "hold_s":
				if v == 0:
					ch.erase("breach")
					ch.erase("evac_all")
				else:
					ch.breach = false
			if key == "evac_all" and v and not ch.has("hold_s") and not ch.get("no_end", false):
				ch.breach = false  # (it needs a hold: the type's own)
				ch.hold_s = float(caps.hold_s)
		if key == "scale_players" and v != values[0]:
			_tell(key, _factors(v))
		if key == "active_cap" and v != values[0]:
			_tell(key, "Raise this with caution: every active BETA costs CPU. In multiplayer the host's PC does all of that work, so the host needs a good rig.")
		if source == "" and key in ["hold_s","breach"]:
			doc.title = catalog[doc.base].name + (": HOLD OUT" if ch.has("hold_s") else (": NO END" if ch.get("no_end", false) else ""))
			pages[RULES].get_child(0).text = _named()
	_refresh()
	if desk != null:
		desk.changed()


## SCALE TO PLAYERS' choice in numbers.
func _factors(built: int) -> String:
	var bits := PackedStringArray()
	for n in [1, 2, 4, 6, 8]:
		if n != built:
			bits.append("%d player%s x%s" % [n, "" if n == 1 else "s", str(Ops.PlayerScale.factor({"scale_players": built}, n))])
	return "Herds and waves: %s. None shrinks below 300." % ", ".join(bits)


func _refresh():
	for row in pages[RULES].get_children():
		if not row.has_meta("field"):
			continue
		var b = row.get_meta("field")
		var k = b.get_meta("key")
		var values = b.get_meta("values")
		var idx: int = values.find(_value(k, values))
		b.text = b.get_meta("labels")[idx] if idx >= 0 else "CUSTOM (%s)" % str(_value(k, values))  # (a file's own number, not one of the steps)
		var own: bool = _value(k, values) != catalog[doc.base].grade if k == "grade" else idx != 0
		b.add_theme_color_override("font_color", menu.AMBER if own else menu.DIM)
		(row.get_child(0) as Label).add_theme_color_override("font_color", menu.AMBER if own else menu.DIM)
		b.tooltip_text = "%s   /   %s" % [b.get_meta("caption"), b.text]
		if k == "seed" and idx == 1:
			b.tooltip_text += "   /   %d" % int(doc.seed)


## SAVE (Ctrl+S): over the player's own file. A new mission, or one of the game's examples, is asked its name first.
func _save_now():
	if source == "":
		_save_as()
		return
	var issue = Ops.check(doc)
	if issue != "":
		_home("save_as", issue)
	elif not _write(doc.duplicate(true), source):
		_home("save_as", "Could not save   /   " + source.get_file())


func _save_as():
	edit_name.text = doc.title
	save_note.text = "Makes a new file. The ones you have are kept."
	_show(WRITE, edit_name)
	edit_name.select_all.call_deferred()


func _save():
	var d = doc.duplicate(true)
	d.title = edit_name.text.strip_edges()
	var issue = Ops.check(d)  # (with its placements and events against the mission: Codex's review)
	if issue != "":
		save_note.text = issue
		return
	var stem = d.title.validate_filename().strip_edges().trim_suffix(".")
	if stem == "" or stem == ".":
		save_note.text = "Choose a name with letters or numbers."
		return
	var folder = Ops.FOLDER
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		save_note.text = "Cannot open the custom missions folder."
		return
	var target = folder.path_join(stem + ".json")
	var n := 2
	while FileAccess.file_exists(target):
		target = folder.path_join("%s (%d).json" % [stem,n])
		n += 1
	if not _write(d, target):
		save_note.text = "Could not save   /   " + target.get_file()


## Written beside the file, read back, then put in its place: a save that fails leaves the old file as it was.
func _write(d: Dictionary, target: String) -> bool:
	# JSON loads all numbers as floats. Compare to a round-tripped order, including the seed.
	var expected: Dictionary = JSON.parse_string(JSON.stringify(d))
	var fresh := target + ".new"
	if Ops.save_doc(d, fresh) == "" or Ops.load_doc(fresh) != expected or DirAccess.rename_absolute(fresh, target) != OK:
		if FileAccess.file_exists(fresh):
			DirAccess.remove_absolute(fresh)
		return false
	doc = expected
	saved = expected.duplicate(true)
	source = target
	if desk != null and desk.page != "mission":
		desk._refresh()
		desk.note("Saved   /   " + target.get_file())
	else:
		_home("save_as", "Saved   /   " + target.get_file())
	return true


## COPY AS TEXT: the file's own words, on the clipboard.
func _copy():
	var d: Dictionary = doc.duplicate(true)
	for id in d.get("sounds", {}):
		d.sounds[id].erase("data")  # (their names go, so the other side is told what's missing)
	DisplayServer.clipboard_set(JSON.stringify(d, "\t"))
	_home("copy", "Copied. Paste it into a message, a file or an AI's chat." if not d.has("sounds") else "Copied, without your sounds: text can't carry them. To share those, send the mission's file.")


## PASTE TEXT: a mission off the clipboard, in a ``` block or with words round it as a chat gives it. It's a new draft, not saved.
func _paste():
	var t := DisplayServer.clipboard_get()
	var a := t.find("{")
	var b := t.rfind("}")
	var d = JSON.parse_string(t.substr(a, b - a + 1)) if a >= 0 and b > a else null
	if not d is Dictionary or not String(d.get("format", "")).begins_with("ndiv."):
		_home("paste", "There's no mission on the clipboard. Copy its text first, all of it from the first { to the last }.")
		return
	_picked = ""
	_paste_in = true
	_open_doc(d, "Pasted text")
	_paste_in = false


var _paste_in := false


## The missions to open: the player's own (the newest first), then the game's examples. msg: why the last one didn't open.
## at: the file to stand on.
func _files(msg := "", at := ""):
	var box = pages[FILES]
	_clear(box)
	if msg != "":
		_label(box, menu.AMBER).text = msg
	var focus
	var only := shelf if play else ""
	for sh in Ops.shelves(only):
		if sh[1].is_empty() and sh[0] != "YOURS":
			continue
		_head(box, sh[0])
		if sh[1].is_empty():
			var none := _label(box, menu.DIM)
			none.add_theme_font_size_override("font_size", 14)
			none.text = "None yet. Pick an example and press EDIT to make your own." if play else "None yet. SAVE keeps the one you're making."
		for path in sh[1]:
			var d: Dictionary = Ops.load_doc(path)
			var b = _button(box, String(d.get("title", path.get_file().get_basename())), _load.bind(path))
			b.clip_text = false  # (a long title goes on to a second line)
			b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if path == at or focus == null:
				focus = b
	if play and only == "":
		_button(box, "OPEN MISSIONS FOLDER", Ops.open_folder)  # (where a downloaded one goes)
	_button(box, "BACK", _files_back)
	box.set_meta("title", "// CUSTOM MISSIONS" if play else "// OPEN A CUSTOM MISSION")
	_show(FILES, focus)


## A file that can't be opened: said over CUSTOM MISSIONS' list, or on the builder's first page.
func _refuse(path, why):
	if _paste_in:
		var n: int = Audit.audit(_paste_doc).problems.size()
		_home("paste", "%s%s" % [why, "   (the first of %d things to fix in it)" % n if n > 1 else ""])
		return
	var msg = "%s   /   %s" % [path.get_file(), why]
	if play:
		_files(msg, path)
	else:
		_home("files", msg)


func _files_back():
	if play:
		menu._show_page("main")  # (CUSTOM MISSIONS: the list is its first page)
	else:
		_home("files")


var _paste_doc := {}


func _load(path):
	_picked = path
	_open_doc(Ops.load_doc(path), path)


## A mission from a file or the clipboard, checked, in the draft's place.
func _open_doc(d, path):
	_paste_doc = d if _paste_in else {}
	for k in ["format","title","base","zone","grade","author","briefing"]:
		if not d.get(k,"") is String:
			_refuse(path, "Invalid field in the file: " + k)
			return
	var changes = d.get("changes",{})
	if not changes is Dictionary or not changes.get("weather","") is String:
		_refuse(path, "Invalid changes in the file.")
		return
	var issue = Ops.validate(d)
	if issue != "" or not catalog.has(d.base) or not maps.has(d.zone):
		_refuse(path, issue if issue != "" else "This mission is not available.")
		return
	issue = Ops.check(d)
	if issue != "":
		_refuse(path, issue)
		return
	var b = catalog[d.base]
	if (changes.has("hold_s") or changes.get("no_end", false)) and not _timed(b):
		_refuse(path, "This mission cannot apply a timed hold.")
		return
	if _timed(b) and not changes.get("breach",true) and not changes.has("hold_s") and not changes.get("no_end", false):
		_refuse(path, "An intact wall needs a hold time or NO END.")
		return
	if _laser_objective(b) and not changes.get("lasers",true):
		_refuse(path, "This mission requires Laser-class targets.")
		return
	d.changes = changes
	if _paste_in:
		_replace(d, "", "", true)
		return
	_replace(d, "" if path.begins_with(Ops.EXAMPLES) else path)  # (an example is the game's: SAVE AS writes the player's copy)


## watch: WATCH, the free camera on from the start and your machine on the autopilot (FreeCam.watch).
func _fly(watch := false):
	if menu._leaving:
		return
	var issue = Ops.check(doc)  # (before leaving the network: Codex's review)
	if issue != "":
		if desk != null:
			_test()
		else:
			_home("fly", issue)
		return
	Net.leave()
	if not Ops.launch(doc.duplicate(true), watch, 1 if desk == null or play else test_as):
		_home("fly", "The mission could not be launched.")
		return
	TestLog.last = {}
	back = {"to": "play" if play else "builder", "at": _picked if play else source, "watch": watch, "from_list": from_list}
	_desk_close()
	menu._leave("res://main.tscn", true)


func _close():
	if play:
		_files("", _picked)  # (CUSTOM MISSIONS: back to the list, on the one that was open)
	elif from_list:
		_picked = source if source != "" else _picked
		play_open(_picked)
	else:
		_desk_close()
		menu._show_page("dev")  # (the MISSION BUILDER's home: DEVELOPER MENU)


func _unhandled_input(event):
	if menu == null or not pages.has(menu._page):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1 and not play and menu._page != HELP:
		get_viewport().set_input_as_handled()
		_help()
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	match menu._page:
		HOME: _close()
		PICK: _pick_back()
		RULES: _home("mission")
		FILES: _files_back()
		WRITE: _home("save_as")
		HELP: _home("help")
		RESULT: _home("mission")
