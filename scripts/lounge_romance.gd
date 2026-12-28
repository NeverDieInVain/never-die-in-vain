class_name LoungeRomance
extends Node
## The lounge's side of dating v1 (scripts/romance.gd): the heart in the corner (who you're
## seeing, or who's thinking it over), her coming over to answer when you're back from a sortie
## you both survived (then the VN scene in the chat window), the news if she didn't come back,
## and the host's arbitration of "one request at a time" for the lobby (on_msg). Zero wing's three and
## the generated pilots alike (a generated pilot's answer can be no: Romance.resolve; their scene is
## written for the verdict by the chat model while they walk over, else canned: RomanceGen.answer_scene).
##
## Tests: -- --romance-test=<case>:<dir> (test saves; add --chat-nokey, and --invuln --tough so the test
## pilot comes home):
##   ask    ask Kagari out, fly a real sortie with Zero wing (main.tscn, --test-rtb; --mission=<id> picks
##          the class: hunt_laser by default, refugee_evac, captain_wing, story_02), both come back,
##          she walks over from her seat in the lobby, her answer scene, then a chat that knows
##          (memory + romance prompt). Prints "ROMANCE TEST FLOW PASS|FAIL" (tools/qa_sweep.py).
##   herkia ask Kagari out, she is killed in the sortie (--kia=1@T): it ends, she's gone
##   mekia  ask Kagari out, YOUR pilot is killed (--kia=me@T): a new pilot starts fresh
##   rules  one at a time: you / her / the lobby (host arbitration), without a sortie
##   gen    the generated pilots (scripts/romance_gen.gd), a female and a male one: the free-text detector,
##          every ask outcome (yes, consider, decline, not yet, busy, cooldown), the rolls from affinity,
##          the answer after a sortie together (both verdicts: they walk over, the scene, the heart), the
##          prompt's DATING stage for each state, a dead partner; prints "ROMANCE GEN PASS|FAIL"
##   genask a generated pilot asked out and picked into the WING, a real sortie flown together, both
##          home, they walk over and answer (--romance-answer=yes|no): "ROMANCE TEST FLOW PASS|FAIL"

var L  # the lounge
var T  # tests: whose members the test steps call (_shot, _enter, _pick_mission ...): L, or a test host standing in for the old lounge
var _hud: PanelContainer
var _hud_heart: HeartIcon
var _hud_lbl: Label
var _t := 0.0
var _answer := ""  # her id: she's coming over to answer
var _kind := "answer"  # what she comes over for: "answer" (the ask-out's) or "close" (stage 2: she brings it up)
var _her: Node  # her chibi walking up to you (a ChibiSprite; the iso base's IsoRomance: her IsoWalker)
var _her_id := ""
var _own := false  # _her is a stand-in we spawned (not her lounge NPC)
var _seat_pos := Vector2.ZERO  # where her NPC sat (she goes back there)
var _seat_facing := 0.0
var _going_back := false
var _walk_from := Vector2.ZERO
var _walk_to := Vector2.ZERO
var _walk_t := -1.0
var _path: Array = []  # waypoints still to walk
var _shot_walk := false  # (tests)
var _came_as := ""  # (tests) "npc": her own lounge figure came over; "stand-in": a spawned chibi
const WALK_SPEED := 120.0
const GRID := 16.0
var _linger := 0.0
var _last_status := []
var _scene: Array = []  # a generated pilot's answer scene, written while they walk over (RomanceGen.answer_scene)
var _scene_for := ""
var _scene_wait := -1.0  # arrived, waiting on the scene being written (seconds)
var _check_t := 0.0
static var _round := 0  # tests: the lounge is re-entered after the sortie


func _init(lounge) -> void:
	L = lounge
	name = "LoungeRomance"


func _ready() -> void:
	_hud = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.04, 0.08, 0.72)
	sb.border_color = Color(1.0, 0.5, 0.66, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	_hud.add_theme_stylebox_override("panel", sb)
	_hud.anchor_left = 1.0
	_hud.anchor_right = 1.0
	_hud.offset_right = -14
	_hud.offset_top = 12
	_hud.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_hud.add_child(row)
	_hud_heart = HeartIcon.new(16.0)
	_hud_heart.col = CharChat.PINK
	row.add_child(_hud_heart)
	_hud_lbl = Label.new()
	_hud_lbl.add_theme_font_override("font", Game.font)
	_hud_lbl.add_theme_font_size_override("font_size", 13)
	_hud_lbl.add_theme_color_override("font_color", CharChat.PINK)
	row.add_child(_hud_lbl)
	L.ui.add_child(_hud)
	_update_hud()
	Pilots.zero_kia.connect(_on_zero_kia)


func _exit_tree() -> void:
	if Pilots.zero_kia.is_connected(_on_zero_kia):
		Pilots.zero_kia.disconnect(_on_zero_kia)


## Zero wing's record says she fell (a client getting the host's record, or the host's own debrief
## while in the lounge): it ends, with a word, if she was mine.
func _on_zero_kia(cid: String, entry: Dictionary) -> void:
	var mine := String(Romance.mine().get("with", "")) == cid
	Romance.on_zero_kia(cid)
	if mine:
		var past: Array = Pilots.me.get("romance_past", [])
		if not past.is_empty():
			past[-1]["told"] = true
			Pilots.save_pilot()
		L._say("PERSONNEL", "%s didn't come back (%s). Her locker's been cleared. Her name is on the wall." % [Romance.name_of(cid),
			String(entry.get("mission", "a sortie"))], 10.0)
	_update_hud()


## A generated partner fell on someone else's sortie (the host's record came in): it ends, with a word.
func _check_gen_partner() -> void:
	var her := String(Romance.mine().get("with", ""))
	if not RomanceGen.is_gen(her) or Romance.alive(her):
		return
	if Romance.validate() != "":
		var past: Array = Pilots.me.get("romance_past", [])
		if not past.is_empty():
			past[-1]["told"] = true
			Pilots.save_pilot()
		L._say("PERSONNEL", RomanceGen.narr("kia", her), 10.0)
		_update_hud()


## Back in the lounge (lounge.gd _ready): a romance whose pilot died ends (with a word why), and
## one that's due an answer starts her walking over.
func on_return(_back: Dictionary) -> void:
	var gone := Romance.validate()
	var past: Array = Pilots.me.get("romance_past", [])
	if gone == "" and not past.is_empty() and String(past[-1].get("date", "")) == Time.get_date_string_from_system() \
			and not bool(past[-1].get("told", false)):
		gone = String(past[-1]["with"])  # (ended in the sortie just flown: main.gd -> Romance.after_sortie)
	if gone != "":
		if not past.is_empty():
			past[-1]["told"] = true
			Pilots.save_pilot()
		L._say("PERSONNEL", RomanceGen.narr("kia", gone) if RomanceGen.is_gen(gone) else "%s didn't come back. Her locker's been cleared. Her name is on the wall." % Romance.name_of(gone), 10.0)
	_answer = Romance.answer_due()
	_kind = "answer"
	if _answer == "":  # (stage 2+: she's ready to tell you you've grown close: she comes over the same way)
		_answer = Romance.close_due()
		_kind = "close"
	if _answer == "":  # (PROMISED: she has her photo for you, the keepsake: KeepsakePhoto)
		_answer = Romance.keepsake_due()
		_kind = "gift"
	_approached = _answer != ""  # (one come-over a visit: an answer / CLOSE / the keepsake counts as this visit's)
	_approach_t = 0.0
	_t = 0.0
	_update_hud()


func _update_hud() -> void:
	var st := Romance.status()
	if st == _last_status:
		return
	_last_status = st
	_hud.visible = st[0] != ""
	_hud_heart.filled = st[0] == "dating"
	_hud_lbl.text = String(st[1])
	_hud_heart.pop()


func _process(dt: float) -> void:
	_t += dt
	_update_hud()
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 2.0
		_check_gen_partner()
	_approach_tick(dt)
	if _scene_wait >= 0.0:  # (arrived before their scene was written: a little longer, then canned)
		_scene_wait += dt
		if not _scene.is_empty() or _scene_wait > (8.0 if _kind == "approach" else 12.0):
			_scene_wait = -1.0
			_open_answer()
		return
	if _her != null and not is_instance_valid(_her):  # (the roster rebuilt its NPCs under us)
		_her = null
		_walk_t = -1.0
	if _walk_t >= 0.0:
		_walk_t += dt
		if L._romance_test != "":
			L._test_t -= dt  # (tests: hold the script's clock while she walks, however long the route)
			if _path.size() == 2 and not _going_back and not _shot_walk:  # (rounding the table's end, on her way over)
				_shot_walk = true
				L._shot("she_comes_over")
				print("ROMANCE TEST walk: her at %s, you at %s, %d waypoints left %s" % [_her.position, L.pos, _path.size(), str(_path)])
		var step := WALK_SPEED * dt  # along the route round the furniture (_route)
		while step > 0.0 and not _path.is_empty():
			var to: Vector2 = _path[0]
			if to == LoungeNav.JUMP:  # (through a door within the lobby: out of the far one)
				_path.pop_front()
				if not _path.is_empty():
					_her.position = _path[0]
				continue
			var d: float = _her.position.distance_to(to)
			if d <= step:
				_her.position = to
				_path.pop_front()
				step -= d
			else:
				_her.face(to - _her.position)
				_her.position += (to - _her.position) / d * step
				step = 0.0
		var arrived := _path.is_empty()
		_her.chibi.move = 0.0 if arrived else 0.8
		if arrived and not _going_back:
			_her.face(L.pos - _her.position)
		if arrived:
			_walk_t = -1.0
			if _going_back:
				_going_back = false
				_her.chibi.sitting = true
				_her.facing = _seat_facing
				_her = null
			else:
				_open_answer()
	elif _answer != "" and _her == null and _t > 2.6 and L.panel == null and Pilots.has_pilot() and not L._busy and L.area == "lounge" and L._walk_out <= 0.0:
		if _walking_home(_answer) and _t < 60.0:
			# She's still on her way up from the hangar with the other survivors (lounge.gd
			# _survivors_walk_in): her lounge figure only exists once she's sat down. Coming over now
			# meant a stand-in, a second Kagari beside the one walking in. She sits, then comes over.
			if L._romance_test != "":
				L._test_t -= dt  # (tests: the script's clock waits for her)
		else:
			_come_over(_answer)
	if _her != null and _walk_t < 0.0 and L.panel == null and _answer == "":
		_linger -= dt
		if _linger <= 0.0 or L.area != "lounge":
			_go_back()


## Her lounge NPC (LoungeRoster: Zero wing at the mess table, the generated pilots round it), or {}.
func _npc_of(cid: String) -> Dictionary:
	for n in L.roster_npcs.npcs:
		if PilotGen.chat_id(n["member"] as Dictionary) == cid and is_instance_valid(n["spr"]):
			return n
	return {}


## Is she still walking back to her seat (in from the hangar, or back from the briefing)?
func _walking_home(cid: String) -> bool:
	if L.walk == null:
		return false
	for m in PilotGen.living():
		if PilotGen.chat_id(m) == cid:
			return not L.walk.walking(String(m["id"])).is_empty()
	return false


## She gets up from the table and walks over to you (her own lounge NPC; a stand-in chibi in her
## colours if she isn't in the hub), then the VN scene.
func _come_over(cid: String) -> void:
	_her_id = cid
	_scene = []
	_scene_for = cid
	if RomanceGen.is_gen(cid) and _kind == "answer":  # (their answer, written for the verdict while they walk over)
		RomanceGen.answer_scene(L, cid, Romance.verdict(cid), func(lines: Array):
			if _scene_for == cid:
				_scene = lines)
	if _kind == "approach":  # (what they came over to say, written while they walk: the chat model's, else canned)
		_approach_lines(cid, func(lines: Array):
			if _scene_for == cid:
				_scene = lines)
	var n := _npc_of(cid)
	var side := 1.0 if L.pos.x < 900.0 else -1.0
	_walk_to = L._nearest_free(L.pos + Vector2(48.0 * side, 6.0))
	if not n.is_empty():
		_her = n["spr"]
		_own = false
		_seat_pos = _her.position
		_seat_facing = _her.facing
		_her.chibi.sitting = false
		_walk_from = _her.position
	else:
		var gm := RomanceGen.member(cid)
		_her = ChibiSprite.new(Vector2i(80, 104), ChibiOutfits.dressed(gm["look"], gm) if not gm.is_empty() else L.WINGMATES[Romance.CANDIDATES[cid]]["look"])
		_own = true
		L.world.add_child(_her)
		_her.add_child(L._name_label(Romance.name_of(cid).to_upper(), Color(1.0, 0.7, 0.8)))
		_walk_from = L._nearest_free(L.pos + Vector2(250.0 * side, 30.0))
		_her.position = _walk_from
	_path = _route(_walk_from, _walk_to)
	_walk_t = 0.0
	_came_as = "stand-in" if _own else "npc"
	if L._romance_test != "":
		print("ROMANCE TEST route %s -> %s: %s" % [_walk_from, _walk_to, str(_path)])
	print("ROMANCE %s comes over to %s (%s, %d waypoints)" % [cid, {"answer": "answer", "close": "bring up CLOSE", "gift": "give the keepsake photo",
		"approach": "talk (%s)" % String(_plan.get("kind", "?"))}.get(_kind, _kind), "her lounge NPC" if not _own else "a stand-in chibi", _path.size()])


## Lingered long enough: back to her seat (her NPC), or gone (the stand-in).
func _go_back() -> void:
	if _own:
		_her.queue_free()
		_her = null
		return
	_walk_from = _her.position
	_walk_to = _seat_pos
	_going_back = true
	_path = _route(_walk_from, _walk_to)
	_walk_t = 0.0


## A walkable route from a to b on the lounge floor, round the mess table (LoungeWalk.route: the
## grid search the lounge's walkers share).
func _route(a: Vector2, b: Vector2) -> Array:
	return LoungeWalk.route(L, "lounge", a, b)


func _open_answer() -> void:
	var cid := _answer
	if _kind == "close":
		_open_close(cid)
		return
	if _kind == "gift":
		_open_gift(cid)
		return
	if _kind == "approach":
		if _scene.is_empty() and _scene_wait < 0.0:
			_scene_wait = 0.0  # (still being written: _process opens it when it's in, or canned after a while)
			return
		_open_approach(cid, _scene if not _scene.is_empty() else _approach_canned(cid))
		return
	var scene := Romance.lines(cid, "answer")
	if RomanceGen.is_gen(cid):
		if _scene.is_empty() and _scene_wait < 0.0:
			_scene_wait = 0.0  # (still being written: _process opens it when it's in, or canned after a while)
			return
		scene = _scene if not _scene.is_empty() else RomanceGen.canned(cid, "answer_lead") + [["choice", ""]] + RomanceGen.canned(cid, "answer_" + Romance.verdict(cid))
	_answer = ""
	_linger = 25.0
	_scene_for = ""
	var c: CharChat = L._open_char_chat(cid, "", _her, Callable(), {"scene": scene})
	var done := [false]
	var finish := func():
		if done[0]:
			return
		done[0] = true
		var v := Romance.resolve(cid)  # (Zero wing: always yes; a generated pilot: the verdict rolled when the sortie came home)
		print("ROMANCE %s answered: %s -> stage '%s'" % [cid, v, Romance.stage_with(cid)])
		if is_instance_valid(c):
			c._update_heart()
			if v == "yes":
				c._heart.pop()
			c._build_choices()
		_update_hud()
	c.scene_finished.connect(func(_id): finish.call())
	c.tree_exiting.connect(finish)  # (closed early: she still said it)


## Stage 2: she tells you you've grown close (her "close" scene; the choice is choice_close), then CLOSE.
func _open_close(cid: String) -> void:
	var scene: Array = RomanceGen.canned(cid, "close") if RomanceGen.is_gen(cid) else Romance.lines(cid, "close")
	var ct := String(Romance.data().get("choice_close", "I'm listening."))
	scene = scene.map(func(l): return ["choice", ct] if String(l[0]) == "choice" else l)
	_answer = ""
	_linger = 25.0
	var c: CharChat = L._open_char_chat(cid, "", _her, Callable(), {"scene": scene})
	var done := [false]
	var finish := func():
		if done[0]:
			return
		done[0] = true
		Romance.level_up(cid, 2)
		print("ROMANCE %s brought it up: level %d '%s'" % [cid, Romance.level_of(cid), Romance.level_name(Romance.level_of(cid))])
		if is_instance_valid(c):
			c._update_heart()
			c._heart.pop()
			c._build_choices()
		_update_hud()
	c.scene_finished.connect(func(_id): finish.call())
	c.tree_exiting.connect(finish)


## PROMISED: she gives you her photo (the keepsake: KeepsakePhoto), a short scene; it's an account unlock,
## and the word says where to put it: the hangar's TSF terminal, COCKPIT PHOTO.
func _open_gift(cid: String) -> void:
	var scene: Array = Romance.lines(cid, "keepsake")
	if scene.is_empty():
		scene = [["shy", "Here. A photo. For your cockpit."], ["choice", ""], ["happy", "So you've got me with you out there."]]
	var ct := String(Romance.data().get("choice_keepsake", "Thank you."))
	scene = scene.map(func(l): return ["choice", ct] if String(l[0]) == "choice" else l)
	_answer = ""
	_linger = 25.0
	_scene = []
	_scene_for = ""
	var c: CharChat = L._open_char_chat(cid, "", _her, Callable(), {"scene": scene})
	var done := [false]
	var finish := func():
		if done[0]:
			return
		done[0] = true
		var id := KeepsakePhoto.grant(cid, "keepsake")
		var r := Romance.mine()
		r.erase("keepsake_due")
		Pilots.save_pilot()
		CharMemory.note(cid, "You gave the pilot a photo of yourself for their cockpit, and they said it's going up in it.")
		print("ROMANCE %s gave the keepsake photo: %s" % [cid, id])
		L._say("KEEPSAKE", "NEW COCKPIT PHOTO: %s.\nPick it at the hangar's TSF terminal: COCKPIT PHOTO." % Romance.name_of(cid).to_upper(), 9.0)
		if is_instance_valid(c):
			c._build_choices()
	if c == null:
		finish.call()
		return
	c.scene_finished.connect(func(_id): finish.call())
	c.tree_exiting.connect(finish)


# --- she comes over herself (the Developer 2026-10-22: "characters you are in a relationship with could also
# approach you from time to time, with a topic they want to talk about, asking to spend time, etc") ---
# A partner (dating or later) now and then gets up and walks over: a TOPIC they want to raise (a ChatHooks
# hook: a sortie they flew, someone they lost, home, the news...), asking to SPEND TIME (accept: they come
# along with you, LoungeFollow, and it counts as a date for the stage gates), or a small MOMENT (a coffee,
# checking on you after a bad sortie). You accept, put it off ("later": they remember and bring it up again
# next time) or decline (a small cost: their mood dips, the memory says you brushed them off). Pace: at
# most one come-over a lounge visit (an answer / CLOSE / the keepsake counts), not before APPROACH_FIRST
# seconds in, a roll every APPROACH_EVERY s (likelier after a sortie with losses, when they're owed a
# "later", or after a long gap), and not again until you've flown a sortie or APPROACH_GAP_S have passed.
# Never over a panel, the briefing, a chat or a walk out. Local to your own lounge (your romance is yours;
# their NPC walking over is drawn on your machine only, like the answer come-over): no network message.

const APPROACH_FIRST := 40.0
const APPROACH_EVERY := 8.0
const APPROACH_CHANCE := 0.05
const APPROACH_GAP_S := 1200
const SPOTS := ["sit together on the sofa for a while", "watch whatever's on the TV together", "play a hand of cards at the mess table",
	"get some air outside the hangar doors", "sit by the jukebox and pick something that isn't the same song again"]
## Canned openings by kind ({hook}: the hook's text; {spot}: where) and the canned follow-up after you accept.
const APPROACH_LINES := {
	"topic": [[["shy", "Hey. Got a minute? There's something on my mind."], ["serious", "{hook}"]],
		[["neutral", "Can I sit? I keep thinking about something."], ["serious", "{hook}"]]],
	"moment": [[["happy", "Here. The PEEPMASTER gave me two for once. One's yours."], ["shy", "...I wanted to see how you're doing, that's all."]],
		[["serious", "Hey. I saw the board after we got back."], ["shy", "Are you all right? Honestly?"]]],
	"time": [[["shy", "Are you busy? I thought we could {spot}."], ["happy", "Just us. Just for a bit."]],
		[["neutral", "Come on. Let's {spot}."], ["shy", "I don't get you to myself much."]]],
	"owed": [[["neutral", "You said later. It's later."], ["shy", "{hook}"]]],
}
const APPROACH_ACCEPT := {"topic": "Sure. Talk to me.", "moment": "Thanks. Sit with me?", "time": "I'd like that."}
const APPROACH_LATER := {"topic": "Can it wait? Later, I promise.", "moment": "Thanks. I'm okay, really. Later?", "time": "Later? I've got something first."}
const APPROACH_DECLINE := {"topic": "Not now.", "moment": "I'm fine. Leave it.", "time": "Not today."}

var _approached := false
var _approach_t := 0.0
var _approach_roll_t := 0.0
var _plan := {}
static var force_approach := ""  # tests / the DEV panel: approach now ("any" or a kind)


## Why your partner can't come over now ("" = they can).
func _approach_block(cid: String) -> String:
	if cid == "" or Romance.level_of(cid) < 1:
		return "not together"
	if not Romance.alive(cid):
		return "gone"
	if _npc_of(cid).is_empty():
		return "not in the lounge"
	if _walking_home(cid):
		return "walking"
	if _her != null or _answer != "" or _walk_t >= 0.0:
		return "already coming over"
	if L.panel != null or L._busy or L.area != "lounge" or String(L.phase) != "idle" or L._walk_out > 0.0 or L.chat_edit.visible or not Pilots.has_pilot() or Pilots.is_stand_in():
		return "busy"
	var fl := LoungeFollow.current()
	if fl != null and fl.mine(cid):
		return "already with you"
	return ""


## Cooldown since the last approach: a sortie flown since, or APPROACH_GAP_S of real time ("" = free).
func _approach_cooldown(r: Dictionary) -> String:
	var last: Dictionary = r.get("approach_at", {}) if r.get("approach_at") is Dictionary else {}
	if last.is_empty() or r.has("approach_owed"):
		return ""
	if PilotRanks.flown(Pilots.me) > int(last.get("sorties", -1)):
		return ""
	if int(Time.get_unix_time_from_system()) - int(last.get("t", 0)) >= APPROACH_GAP_S:
		return ""
	return "cooldown"


func _approach_tick(dt: float) -> void:
	_approach_t += dt
	if _approached and force_approach == "":
		return
	var cid := String(Romance.mine().get("with", ""))
	if force_approach == "" and _approach_t < APPROACH_FIRST:
		return
	_approach_roll_t -= dt
	if _approach_roll_t > 0.0 and force_approach == "":
		return
	_approach_roll_t = APPROACH_EVERY
	if _approach_block(cid) != "":
		return
	var r := Romance.mine()
	if force_approach == "":
		if _approach_cooldown(r) != "":
			return
		var p := APPROACH_CHANCE
		if _last_sortie_losses() != "":
			p *= 3.0
		if r.has("approach_owed"):
			p *= 2.5
		var last: Dictionary = r.get("approach_at", {}) if r.get("approach_at") is Dictionary else {}
		if last.is_empty() or PilotRanks.flown(Pilots.me) - int(last.get("sorties", 0)) >= 3:
			p *= 1.5
		if randf() >= p:
			return
	_plan = _approach_plan(cid, force_approach if force_approach not in ["", "any"] else "")
	force_approach = ""
	_approached = true
	r["approach_at"] = {"sorties": PilotRanks.flown(Pilots.me), "t": int(Time.get_unix_time_from_system())}
	Pilots.save_pilot()
	print("ROMANCE APPROACH %s: %s (%s)" % [cid, _plan["kind"], _plan["reason"]])
	_answer = cid
	_kind = "approach"
	_t = 10.0  # (the come-over starts on the next frame: _process)


## The callsigns lost on the base's last sortie, if you or they flew it ("" = none).
func _last_sortie_losses() -> String:
	var es := SortiesFlown.entries()
	if es.is_empty():
		return ""
	var e: Dictionary = es[-1]
	var dead := (e.get("dead", []) as Array).map(func(d): return String(d.get("cs", "")).capitalize())
	return ", ".join(dead)


## What they come over for: {kind, reason (for the prompt), hook (their words for it), spot}.
func _approach_plan(cid: String, kind := "") -> Dictionary:
	var r := Romance.mine()
	if kind == "" and r.get("approach_owed") is Dictionary:
		var o: Dictionary = r["approach_owed"]
		return {"kind": String(o.get("kind", "topic")), "owed": true, "about": String(o.get("about", "")),
			"reason": "earlier you came over (%s) and they said later; now you're holding them to it" % String(o.get("about", "something on your mind")),
			"hook": String(o.get("hook", "")), "spot": String(o.get("spot", SPOTS[0]))}
	var losses := _last_sortie_losses()
	var fl := LoungeFollow.current()
	if kind == "":
		var w := {"topic": 3.0, "moment": 3.0 if losses != "" else 1.0, "time": 2.0 if fl != null and fl.can_start(cid) == "" else 0.0}
		var tot := 0.0
		for k in w:
			tot += float(w[k])
		var x := randf() * tot
		for k in w:
			x -= float(w[k])
			if x <= 0.0:
				kind = k
				break
	match kind:
		"moment":
			return {"kind": "moment", "about": "to check on them" if losses != "" else "with a coffee for them",
				"reason": ("the last sortie was a bad one (%s didn't come back); you brought them a cup of COFEFE and want to check they're all right" % losses) if losses != ""
				else "you brought them a cup of COFEFE, just because, and you want a minute with them", "hook": "", "spot": ""}
		"time":
			var spot: String = SPOTS[randi() % SPOTS.size()]
			return {"kind": "time", "about": "to " + spot, "reason": "you want to spend a little time with them: %s" % spot, "hook": "", "spot": spot}
	var hooks := ChatHooks.pick(cid).filter(func(h): return String(h["cat"]) != "room")
	var h: Dictionary = hooks[0] if not hooks.is_empty() else {"text": "the last sortie", "why": "it's been on your mind", "cat": "sortie", "id": "-"}
	return {"kind": "topic", "about": "to talk about this: " + String(h["text"]), "reason": "you want to talk to them about something on your mind: %s (%s)" % [h["text"], h["why"]],
		"hook": _hook_said(h), "spot": "", "hook_id": String(h.get("id", ""))}


## A hook as something they'd say walking up (keyless): the hook's text, first person where it's about them.
static func _hook_said(h: Dictionary) -> String:
	var t := String(h.get("text", ""))
	match String(h.get("cat", "")):
		"loss":
			return "I keep thinking about %s." % t.get_slice(" (", 0)
		"home":
			return t.replace("Family: ", "My family... ").replace("Something here reminded you of home: ", "Something reminded me of home. ")
		"news":
			return "Did you hear? %s" % t.get_slice(" (", 0)
		"sortie":
			return t.replace(" you flew with ", " I flew with ").replace("stuck with you", "stuck with me")
	return t.replace("You ", "I ").replace(" you ", " me ").replace("Your ", "My ").replace(" your ", " my ")


func _approach_canned(cid: String) -> Array:
	var k := "owed" if bool(_plan.get("owed", false)) and String(_plan.get("hook", "")) != "" else String(_plan.get("kind", "topic"))
	var vs: Array = APPROACH_LINES.get(k, APPROACH_LINES["topic"])
	var v: Array = vs[randi() % vs.size()]
	return v.map(func(l): return [String(l[0]), String(l[1]).replace("{hook}", String(_plan.get("hook", ""))).replace("{spot}", String(_plan.get("spot", "")))])


## Their opening (1-2 beats), written for the plan by the chat model while they walk over; canned without a key.
func _approach_lines(cid: String, cb: Callable) -> void:
	if not RomanceGen._ai_up() or "--chat-mock" in OS.get_cmdline_user_args():
		cb.call(_approach_canned(cid))
		return
	var c := CharChat.new()
	c.id = cid
	c.def = (CharChat.data().get("characters", {}) as Dictionary).get(cid, {})
	if c.def.is_empty():
		c.def = PilotGen.chat_def(cid)
	c.ctx = {"where": "the pilots' lounge", "approach": String(_plan.get("reason", ""))}
	c.greeting = "..."
	var sys := c.system_prompt() + ("\n\nSCENE DIRECTION (the game has decided this): you get up and walk over to the pilot across the lounge, because %s. Write 1 or 2 short "
		+ "beats: what you'd actually say walking up, in your own voice. Each beat on its own line, starting with exactly one mood tag ([neutral] [happy] [shy] [sad] "
		+ "[annoyed] [surprised] [serious]), each under 25 words. Spoken words only. Don't answer for them: end where they can say yes, later or no.") % String(_plan.get("reason", ""))
	c.free()
	AiShare.request(L, [{"role": "system", "content": sys}, {"role": "user", "content": "(You see the pilot across the lounge and walk over.)"}], "chat", func(r: Dictionary):
		var beats := RomanceGen.parse_beats(String(r.get("text", "")))
		print("ROMANCE APPROACH lines %s: %s" % [cid, JSON.stringify(beats) if not beats.is_empty() else "(none: canned)"])
		cb.call(beats.slice(0, 2) if not beats.is_empty() else _approach_canned(cid)))


## They're here: their opening, then your reply (accept / later / decline: CharChat.offer_choices).
func _open_approach(cid: String, scene: Array) -> void:
	var plan := _plan.duplicate()
	_answer = ""
	_linger = 25.0
	_scene = []
	_scene_for = ""
	var c: CharChat = L._open_char_chat(cid, "", _her, Callable(), {"scene": scene, "approach": String(plan.get("reason", ""))})
	if c == null:
		return
	var k := String(plan.get("kind", "topic"))
	c.scene_finished.connect(func(_id):
		c.offer_choices([
			["ApproachYes", String(APPROACH_ACCEPT.get(k, "Sure.")), CharChat.PINK, func() -> bool: return _approach_reply(c, cid, plan, "accept")],
			["ApproachLater", String(APPROACH_LATER.get(k, "Later?")), CharChat.DIM, func() -> bool: return _approach_reply(c, cid, plan, "later")],
			["ApproachNo", String(APPROACH_DECLINE.get(k, "Not now.")), CharChat.DIM, func() -> bool: return _approach_reply(c, cid, plan, "decline")]]), CONNECT_ONE_SHOT)


## Your reply to their approach (true: the reply was said by submit, not by offer_choices).
func _approach_reply(c: CharChat, cid: String, plan: Dictionary, how: String) -> bool:
	var r := Romance.mine()
	var k := String(plan.get("kind", "topic"))
	var m := PilotMood.member_of(cid)
	var host := not Net.online() or Net.is_host()  # (moods live in the host's server record)
	r.erase("approach_owed")
	r["approach_last"] = how
	print("ROMANCE APPROACH reply %s: %s (%s)" % [cid, how, k])
	match how:
		"accept":
			r["closeness"] = int(r.get("closeness", 0)) + 1
			r["approach_declines"] = 0
			if host and not m.is_empty():
				PilotMood.push(m, "cared_for", "approach:%d" % int(Time.get_unix_time_from_system()), "", "the pilot made time for them")
				Pilots.save_server()
			CharMemory.note(cid, "You went over to the pilot (%s), and they made time for you." % String(plan.get("reason", "")).substr(0, 160))
			if k == "time":
				var dates: Array = r.get("dates", []) if r.get("dates") is Array else []
				if not dates.any(func(d): return int(d.get("sortie", -1)) == PilotRanks.flown(Pilots.me)):  # (one date a sortie cycle: docs/romance_stage2.md)
					dates.append({"kind": "lounge", "date": Time.get_date_string_from_system(), "sortie": PilotRanks.flown(Pilots.me), "what": String(plan.get("spot", ""))})
					r["dates"] = dates
					print("ROMANCE APPROACH date recorded (%d dates)" % dates.size())
				Pilots.save_pilot()
				c._follow_req = "come" if LoungeFollow.current() != null and LoungeFollow.current().can_start(cid) == "" else ""
				c._say("you", String(APPROACH_ACCEPT["time"]), "neutral", false, "", true)
				c._answer("[happy] Come on, then.")
				var ref: WeakRef = weakref(c)  # (not the window: closed by hand inside 2.6 s, "Lambda capture at index 0 was freed", list item 76)
				c.get_tree().create_timer(2.6).timeout.connect(func():
					var c2 = ref.get_ref()
					if c2 != null and c2.is_inside_tree():
						c2.closed.emit())
				return true
			Pilots.save_pilot()
			var said := String(APPROACH_ACCEPT.get(k, "Sure."))
			c._ask_map[said] = _approach_followup(cid, plan)  # (keyless: their canned follow-up; with a key the model carries on)
			c.submit(said)
			return true
		"later":
			r["approach_owed"] = {"kind": k, "about": String(plan.get("about", "")).substr(0, 200), "hook": String(plan.get("hook", "")), "spot": String(plan.get("spot", ""))}
			Pilots.save_pilot()
			CharMemory.note(cid, "You went over to the pilot (%s); they said later. You'll hold them to it." % String(plan.get("reason", "")).substr(0, 160))
			c._answer("[neutral] Later, then. I'm holding you to it.")
			return false
	# decline: a small cost (their mood dips, they remember it; twice running stings more)
	r["closeness"] = int(r.get("closeness", 0)) - 1
	r["approach_declines"] = int(r.get("approach_declines", 0)) + 1
	var twice := int(r["approach_declines"]) >= 2
	Pilots.save_pilot()
	if host and not m.is_empty():
		PilotMood.push(m, "brushed_off", "approach:%d" % int(Time.get_unix_time_from_system()), "", "the pilot brushed them off" + (", again" if twice else ""))
		Pilots.save_server()
	CharMemory.note(cid, ("You went over to the pilot (%s) and they brushed you off.%s" % [String(plan.get("reason", "")).substr(0, 140), " That's twice now; it stung." if twice else ""]))
	c._answer("[sad] ...Right. Forget it." if not twice else "[annoyed] Again. Fine. I'll stop asking.")
	return false


## Keyless: what they say once you've said yes to their topic / moment.
func _approach_followup(cid: String, plan: Dictionary) -> String:
	if String(plan.get("kind", "")) == "moment":
		return "[shy] Good. Then I'll just sit here and drink this terrible thing with you. That's all I wanted."
	var mc := PilotMood.canned_line(cid) if not PilotMood.member_of(cid).is_empty() else ""
	return mc if mc != "" else "[sad] It's stupid, maybe. I just didn't want to carry it on my own. ...Thanks for listening."


# --- the DEV panel (F10 in the lounge, dev runs only: DevFlags.quick, the project run from the Godot binary
# or --devflags; never in an exported build) ---

## F10: DEV / LOUNGE: the romance shortcuts for testing (the Developer 2026-10-22: "a debug button for the
## romance system so a GF gifts you a pic so I can then test out placement via the hangar system").
func dev_panel() -> void:
	var p: Control = L._panel("DEV  /  LOUNGE   (F10: dev runs only)", true)
	p.set_meta("dev", true)
	var box: VBoxContainer = p.get_meta("box")
	var cur := String(Romance.mine().get("with", ""))
	box.add_child(L._label(("Partner: %s (%s, level %d)" % [Romance.name_of(cur), Romance.stage_with(cur), Romance.level_of(cur)]) if cur != ""
		else "Partner: none (the gift makes one: a generated pilot in the lounge, set to DATING; solo / host only)", 14, Color(1.0, 0.72, 0.82)))
	box.add_child(L._label("Photos unlocked: %d   ·   in the cockpit: %s" % [KeepsakePhoto.owned().size(),
		KeepsakePhoto.label(String(KeepsakePhoto.chosen()["id"])) if not KeepsakePhoto.chosen().is_empty() else "none"], 13, Color(0.75, 0.85, 0.95)))
	var g: Button = L._button("ROMANCE: YOUR PARTNER GIVES YOU THEIR PHOTO", func(): L._close_panel(); debug_gift())
	g.name = "DevGift"
	box.add_child(g)
	box.add_child(L._label("They walk over and give it (the real keepsake scene); then: hangar > TSF terminal > COCKPIT PHOTO.", 12, Color(0.6, 0.66, 0.74)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for k in ["topic", "time", "moment"]:
		var kk: String = k
		var b: Button = L._small_button("COMES OVER: %s" % kk.to_upper(), func(): L._close_panel(); debug_approach(kk))
		b.name = "DevApproach_" + kk
		row.add_child(b)
	box.add_child(L._button("CLOSE", L._close_panel))


## The DEV gift: your partner (or, with none, a generated pilot put into DATING with you) walks over and
## gives you their photo through the real keepsake path (_open_gift). Saves: it's the Developer's own action.
func debug_gift() -> void:
	var cid := debug_partner()
	if cid == "":
		L._say("DEV", "No one to give you a photo: no partner, and no datable pilot in the lounge (or you're a guest: the host keeps the romance claims).", 6.0)
		return
	if _her != null or _walk_t >= 0.0:
		L._say("DEV", "Someone's already on their way over. Try again in a moment.", 4.0)
		return
	var r := Romance.mine()
	r["keepsake_due"] = true
	Pilots.save_pilot()
	_answer = cid
	_kind = "gift"
	_approached = true
	_t = 10.0
	print("ROMANCE DEV gift: %s walks over with their photo" % cid)


## The DEV approach: your partner (made if need be) comes over now, for that kind.
func debug_approach(kind: String) -> void:
	var cid := debug_partner()
	if cid == "":
		L._say("DEV", "No one to come over: no partner, and no datable pilot in the lounge.", 5.0)
		return
	force_approach = kind
	_approached = false
	_approach_roll_t = 0.0


## Your partner (dating), or a datable generated pilot (in the lounge first; then Zero wing) put into
## DATING with you on the host's record. "" = none / a guest (the host arbitrates the claims).
func debug_partner() -> String:
	var cur := String(Romance.mine().get("with", ""))
	if cur != "" and Romance.stage_with(cur) == "dating" and Romance.alive(cur):
		return cur
	if Net.online() and not Net.is_host():
		return ""
	var me_id := String(Pilots.me.get("id", ""))
	if cur != "":  # (pending / answer due with someone: let it go first)
		Romance.host_set_state(cur, me_id, "none")
		Pilots.me.erase("romance")
	var cands := []
	for m in PilotGen.living():
		var c := PilotGen.chat_id(m)
		if Romance.can_date(c) and Romance.alive(c) and Romance.claim_of(c).is_empty():
			cands.append(c)
	cands.sort_custom(func(a, b): return int(not _npc_of(a).is_empty()) * 2 + int(RomanceGen.is_gen(a)) > int(not _npc_of(b).is_empty()) * 2 + int(RomanceGen.is_gen(b)))
	for c in cands:
		if Romance.host_claim(c, me_id, Pilots.session_callsign()) == "":
			Romance._set_mine(c, "dating")
			Romance.host_set_state(c, me_id, "dating")
			CharMemory.note(c, "You and the pilot started seeing each other.")
			CharMemory.set_romance(c, "dating (stage 1, since %s)" % Time.get_date_string_from_system())
			L._server_changed()
			_update_hud()
			print("ROMANCE DEV partner: %s (now dating)" % c)
			return c
	return ""


## lounge.gd _interactions: while she's still standing with you, E talks to her.
func add_interactions(cands: Array) -> void:
	if _her != null and _own and _walk_t < 0.0 and _answer == "" and L.area == "lounge":  # (her NPC has its own E)
		var d: float = L.pos.distance_to(_her.position)
		if d < 80.0:
			cands.append([d, "E  Talk to " + Romance.name_of(_her_id), func():
				_linger = 25.0
				L._open_char_chat(_her_id, "", _her)])


# --- the lobby: the host decides who she considers (one request at a time) ---

func on_msg(slot: int, kind: String, d: Dictionary) -> void:
	match kind:
		"romance_ask":
			if Net.is_host():
				var code := Romance.host_claim(String(d.get("with", "")), String(d.get("pilot", "")), String(d.get("callsign", "")))
				print("ROMANCE host: slot %d asks %s -> %s" % [slot, d.get("with", ""), code if code != "" else "claimed"])
				Net.send_lounge("romance_reply", {"with": d.get("with", ""), "code": code}, slot)
				L._server_changed()
		"romance_reply":
			Romance.on_reply(String(d.get("with", "")), String(d.get("code", "")))
		"romance_state":
			if Net.is_host():
				Romance.host_set_state(String(d.get("with", "")), String(d.get("pilot", "")), String(d.get("state", "")))
				L._server_changed()


# --- tests ---

static func _mem_dump(cid: String) -> void:
	var p := CharMemory.path(cid, "txt")
	print("MEMORY FILE %s (%s):" % [ProjectSettings.globalize_path(p), "exists" if FileAccess.file_exists(p) else "NONE"])
	if FileAccess.file_exists(p):
		for line in FileAccess.get_file_as_string(p).split("\n"):
			print("  | " + line)


func test_steps(spec: String, host = null) -> Array:
	T = host if host != null else L  # (the test host: the iso base's IsoNetTests answers the old lounge's members)
	var kase := spec
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var box := {}
	_round += 1
	if _round == 1:
		at.call(0.6, func():
			_wipe(CharMemory.root())
			Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
			Pilots.me["sorties"] = 6
			Pilots.save_pilot()
			T._close_panel(); T._enter()
			print("ROMANCE TEST %s: pilot %s (%s)" % [kase, Pilots.me["callsign"], Pilots.me["id"]]))
		if kase == "rules":
			_rules_steps(at)
			return s
		if kase == "gen":
			_gen_steps(at)
			return s
		if kase == "stage2":
			_stage2_steps(at)
			return s
		if kase == "follow":
			_follow_steps(at)
			return s
		if kase == "genask":  # a generated pilot: asked out (thinking it over), picked into the WING's 02, the sortie
			at.call(1.0, func():
				var m := _gen_of("female")
				box["cid"] = PilotGen.chat_id(m)
				RomanceGen.force_ask = "consider"
				box["c"] = T._open_char_chat(box["cid"], "", null)
				print("ROMANCE TEST genask %s (%s), choices: %s" % [box["cid"], PilotGen.full_name(m), (box["c"] as CharChat)._choices.get_children().map(func(b): return b.text)]))
			at.call(2.2, func(): T._shot("gen_vn_chat"); (box["c"] as CharChat).ask_out())
			at.call(6.0, func():
				T._shot("gen_vn_considering")
				print("ROMANCE TEST genask after asking: mine=%s claim=%s status=%s" % [JSON.stringify(Romance.mine()), JSON.stringify(Romance.claim_of(box["cid"])), str(Romance.status())])
				T._close_panel()
				T._pick_mission(T._test_mission if T._test_mission != "" else "hunt_laser")
				T._wing_pick(2, String(box["cid"]).substr(4))
				print("ROMANCE TEST genask WING picks: %s" % JSON.stringify(PilotGen.picks_wire())))
			at.call(0.8, func():
				T._shot("gen_hud_pending")
				print("ROMANCE TEST launching the sortie with %s in 02" % box["cid"])
				T.get_tree().change_scene_to_file("res://main.tscn"))
			return s
		if kase == "memory":
			at.call(1.0, func(): box["c"] = T._open_char_chat("tsukikage", "", null))
			at.call(2.0, func(): (box["c"] as CharChat).submit("Do you ever get used to the lasers?"))
			at.call(3.0, func(): T._close_panel(); _mem_dump("tsukikage"))
			at.call(0.5, func(): print("ROMANCE TEST memory: sortie 1"); T.get_tree().change_scene_to_file("res://main.tscn"))
			return s
		at.call(1.0, func():
			box["c"] = T._open_char_chat("kagari", "", null)
			print("ROMANCE TEST chat open, choices: ", (box["c"] as CharChat)._choices.get_children().map(func(b): return b.text)))
		at.call(2.2, func(): T._shot("vn_chat_kagari"))
		at.call(0.1, func(): (box["c"] as CharChat).ask_out())
		at.call(0.5, func(): T._shot("vn_ask_you_line"))
		at.call(1.6, func(): T._shot("vn_ask_considering"))
		at.call(5.5, func():
			T._shot("vn_ask_considered")
			print("ROMANCE TEST after asking: mine=%s claim=%s status=%s" % [JSON.stringify(Romance.mine()), JSON.stringify(Romance.claim_of("kagari")), str(Romance.status())])
			print("ROMANCE TEST prompt block: ", Romance.prompt_block("kagari"))
			T._close_panel())
		at.call(0.8, func():
			T._shot("hud_pending")
			_mem_dump("kagari")
			print("ROMANCE TEST launching the sortie (Zero wing in the AI slots)")
			T.get_tree().change_scene_to_file("res://main.tscn"))
		return s
	if kase == "memory":
		if _round == 2:
			at.call(3.0, func(): _mem_dump("tsukikage"); print("ROMANCE TEST memory: sortie 2"); T.get_tree().change_scene_to_file("res://main.tscn"))
			return s
		at.call(3.0, func():
			for cid in ["kagari", "tsukikage", "hayabusa"]:
				_mem_dump(cid)
			print("MEMORY prompt block for tsukikage: %d chars" % CharMemory.prompt_block("tsukikage").length())
			box["c"] = T._open_char_chat("tsukikage", "", null))
		at.call(2.2, func(): (box["c"] as CharChat).submit("We keep coming back, huh?"))
		at.call(3.5, func():
			T._shot("memory_chat_tsukikage")
			print("ROMANCE TEST mock reply: ", CharChat._history["tsukikage"][-1]["content"])
			T._close_panel()
			for i in 16:  # compaction: many events -> the oldest fold into "Older history"
				CharMemory.note("hayabusa", "Test event %d: shared a terrible COFEFE in the lounge and complained about the PEEPMASTER." % (i + 1))
			_mem_dump("hayabusa")
			print("MEMORY hayabusa prompt block: %d chars (cap %d)" % [CharMemory.prompt_block("hayabusa").length(), CharMemory.MAX_PROMPT])
			T.get_tree().quit())
		return s
	# Round 2: back from the sortie.
	if kase == "genask":
		at.call(0.3, func():
			var her := String(Romance.mine().get("with", ""))
			box["cid"] = her
			print("ROMANCE TEST genask back: mine=%s claims=%s" % [JSON.stringify(Romance.mine()), JSON.stringify(Pilots.server.get("romance", {}))]))
		at.call(2.0, func(): T._shot("gen_back_lounge"))
		at.call(0.0, hold_until.bind(func(): return Romance.stage_with(String(box.get("cid", ""))) != "answer_due"))  # (a hold: they walk over and answer)
		at.call(6.0, func():
			T._shot("gen_vn_answer")
			var her := String(box.get("cid", ""))
			var want := "dating" if RomanceGen._forced("--romance-answer", "") != "no" else ""
			var ok := her != "" and Romance.stage_with(her) == want and _came_as == "npc" and (want == "" or String(Romance.claim_of(her).get("state", "")) == "dating") \
				and (want != "" or (Romance.claim_of(her).is_empty() and RomanceGen.cooldown_left(her) == RomanceGen.COOLDOWN["answer_no"]))
			print("ROMANCE TEST FLOW %s: generated %s asked -> %s -> answer_due -> came over (%s) -> stage '%s' (want '%s'), tries %s" % ["PASS" if ok else "FAIL", her,
				Game.mission_id, _came_as, Romance.stage_with(her), want, JSON.stringify(RomanceGen.tries_of(her))])
			T._close_panel())
		at.call(1.0, func(): T._shot("gen_hud_after"); _mem_dump(String(box.get("cid", ""))); T.get_tree().quit())
		at.call(60.0, func(): print("ROMANCE TEST timed out"); T.get_tree().quit())
		return s
	at.call(0.3, func():
		print("ROMANCE TEST %s back: has_pilot=%s mine=%s past=%s" % [kase, Pilots.has_pilot(), JSON.stringify(Romance.mine()), JSON.stringify(Pilots.me.get("romance_past", []))])
		print("ROMANCE TEST claims: ", JSON.stringify(Pilots.server.get("romance", {}))))
	match kase:
		"ask":
			at.call(2.0, func(): T._shot("back_lounge"))
			at.call(0.0, hold_until.bind(func(): return Romance.stage_with("kagari") != "answer_due"))  # (a hold: she walks over and answers; the runner retries a step that returns false)
			at.call(1.6, func(): T._shot("vn_answer_1"))
			at.call(2.6, func(): T._shot("vn_answer_2"))
			at.call(2.6, func(): T._shot("vn_answer_choice"))
			at.call(4.5, func():
				T._shot("vn_answer_yes")
				print("ROMANCE TEST after the scene: stage=%s mine=%s claim=%s" % [Romance.stage_with("kagari"), JSON.stringify(Romance.mine()), JSON.stringify(Romance.claim_of("kagari"))])
				var ok := Romance.stage_with("kagari") == "dating" and String(Romance.claim_of("kagari").get("state", "")) == "dating" and _came_as == "npc"
				print("ROMANCE TEST FLOW %s: ask -> %s -> answer_due -> she came over (%s) -> %s" % ["PASS" if ok else "FAIL", Game.mission_id, _came_as, Romance.stage_with("kagari")])
				T._close_panel())
			at.call(0.6, func():
				T._shot("hud_dating")
				_mem_dump("kagari")
				_mem_dump("tsukikage")
				box["c"] = T._open_char_chat("kagari", "", null)
				var sp := (box["c"] as CharChat).system_prompt()
				print("ROMANCE TEST chat prompt (%d chars), romance + memory part:" % sp.length())
				for part in sp.split("\n\n"):
					if part.begins_with("ROMANCE") or part.begins_with("YOUR MEMORY"):
						for line in part.split("\n"):
							print("  > " + line))
			at.call(2.4, func(): T._shot("vn_dating_greet"); (box["c"] as CharChat).submit("That was our first sortie as... you know. Us."))
			at.call(4.0, func(): T._shot("vn_dating_reply"))
			at.call(0.2, func():
				box["h"] = T._open_char_chat("hayabusa", "", null)
				print("ROMANCE TEST hayabusa knows: ", Romance.prompt_block("hayabusa")))
			at.call(2.0, func():
				T._shot("vn_hayabusa_while_dating")
				print("ROMANCE TEST ask hayabusa while dating: ", Romance.ask_block("hayabusa"))
				(box["h"] as CharChat).ask_out() if (box["h"] as CharChat)._choices.has_node("AskOut") else print("ROMANCE TEST (no Ask-out button while dating someone: correct)"))
			at.call(1.0, func():
				T._close_panel()
				_mem_dump("kagari")
				T.get_tree().quit())
		"herkia":
			at.call(3.5, func():
				T._shot("herkia_back")
				print("ROMANCE TEST herkia: stage=%s alive=%s ask_block=%s claim=%s" % [Romance.stage_with("kagari"), Romance.zero_alive("kagari"), Romance.ask_block("kagari"), JSON.stringify(Romance.claim_of("kagari"))])
				_mem_dump("kagari")
				var hall: Array = Pilots.server.get("hall", []).filter(func(h): return String(h.get("zero", "")) == "kagari")
				print("ROMANCE TEST hall entry for Kagari: ", JSON.stringify(hall.map(func(h): return {"callsign": h.get("callsign"), "cause": h.get("cause"), "mission": h.get("mission"), "remembered_by": h.get("remembered_by", "")})), "  zero_alive=", Pilots.zero_alive("kagari")))
			at.call(0.5, func(): box["c"] = T._open_char_chat("tsukikage", "", null))
			at.call(2.0, func():
				T._shot("herkia_tsukikage")
				print("ROMANCE TEST can ask tsukikage now: '%s'" % Romance.ask_block("tsukikage"))
				_mem_dump("tsukikage")
				T.get_tree().quit())
		"mekia":
			at.call(2.5, func():
				T._shot("mekia_back")
				print("ROMANCE TEST mekia: has_pilot=%s claim on kagari=%s" % [Pilots.has_pilot(), JSON.stringify(Romance.claim_of("kagari"))])
				var d := DirAccess.open(CharMemory.root())
				print("ROMANCE TEST memory folders left: ", d.get_directories() if d else []))
			at.call(0.5, func():
				Pilots.create("HANA", "NEWBIE", Chibi.default_look())
				T._close_panel(); T._enter()
				print("ROMANCE TEST new pilot %s: mine=%s ask_block(kagari)='%s'" % [Pilots.me["callsign"], JSON.stringify(Romance.mine()), Romance.ask_block("kagari")])
				_mem_dump("kagari")
				box["c"] = T._open_char_chat("kagari", "", null))
			at.call(2.2, func():
				T._shot("mekia_new_pilot_chat")
				print("ROMANCE TEST new pilot's prompt has memory: ", (box["c"] as CharChat).system_prompt().contains("YOUR MEMORY"))
				T.get_tree().quit())
	at.call(60.0, func(): print("ROMANCE TEST timed out"); T.get_tree().quit())
	return s


## A hold in the test steps (at.call(0.0, hold_until.bind(cond))): IsoNetTests' runner stops its clock there and tries
## it again each frame until cond() is true (a walk across the base takes as long as it takes), then runs on.
func hold_until(cond: Callable) -> bool:
	return bool(cond.call())


func _rules_steps(at: Callable) -> void:
	var box := {}
	at.call(0.5, func():
		# Another pilot in the lobby (the host's record): RIVAL is dating Hayabusa and has asked Tsukikage... no: one at a time.
		print("RULES rival claims hayabusa: '%s'" % Romance.host_claim("hayabusa", "p-rival", "RIVAL"))
		Romance.host_set_state("hayabusa", "p-rival", "dating")
		print("RULES rival also asks tsukikage (has one already): '%s'" % Romance.host_claim("tsukikage", "p-rival", "RIVAL"))
		print("RULES third pilot asks tsukikage: '%s'" % Romance.host_claim("tsukikage", "p-third", "THIRD"))
		print("RULES fourth pilot asks tsukikage (she's considering THIRD's): '%s'" % Romance.host_claim("tsukikage", "p-fourth", "FOURTH"))
		T._on_msg(5, "romance_ask", {"with": "tsukikage", "pilot": "p-fifth", "callsign": "FIFTH"})  # (a client's ask, as the host gets it)
		print("RULES claims now: ", JSON.stringify(Pilots.server["romance"]["claims"]))
		box["c"] = T._open_char_chat("tsukikage", "", null))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(6.0, func():
		T._shot("rules_tsukikage_busy")
		print("RULES me -> tsukikage: '%s'  mine=%s" % [Romance.ask_block("tsukikage"), JSON.stringify(Romance.mine())])
		box["c"] = T._open_char_chat("hayabusa", "", null))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(4.5, func():
		T._shot("rules_hayabusa_dating_other")
		box["c"] = T._open_char_chat("kagari", "", null))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(6.0, func():
		print("RULES me -> kagari: mine=%s claim=%s" % [JSON.stringify(Romance.mine()), JSON.stringify(Romance.claim_of("kagari"))])
		print("RULES another pilot asks kagari: '%s'" % Romance.host_claim("kagari", "p-rival2", "RIVAL2"))
		print("RULES the Tsukikage prompt (someone else's): ", Romance.prompt_block("tsukikage"))
		Romance.host_release_pilot("p-third")
		print("RULES THIRD's request released (KIA): tsukikage claim=%s, my ask_block=%s" % [JSON.stringify(Romance.claim_of("tsukikage")), Romance.ask_block("tsukikage")])
		box["c"] = T._open_char_chat("tsukikage", "", null))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(4.5, func():
		T._shot("rules_me_already_pending")
		print("RULES me -> tsukikage while waiting on kagari: '%s'" % Romance.ask_block("tsukikage"))
		Pilots.memorialise({"id": "p-rival", "name": "RIVAL", "callsign": "RIVAL"})
		print("RULES RIVAL KIA -> hayabusa claim=%s" % JSON.stringify(Romance.claim_of("hayabusa")))
		T._close_panel())
	at.call(0.5, func():
		T._shot("rules_hud")
		# A client hearing from the host's record that she fell (Pilots.zero_kia): mine with her ends.
		Pilots.zero_kia.emit("kagari", {"mission": "OPERATION: TEST", "cause": "Test"})
		print("RULES zero_kia(kagari) signal -> mine=%s past=%s" % [JSON.stringify(Romance.mine()), JSON.stringify(Pilots.me.get("romance_past", []))]))
	at.call(1.0, func(): T._shot("rules_zero_kia_signal"); T.get_tree().quit())


## The first living generated pilot of that body (the QA run casts them: --test-cast).
func _gen_of(body: String) -> Dictionary:
	for m in PilotGen.generated():
		if String((m["look"] as Dictionary).get("body", "")) == body:
			return m
	return {}


## -- --romance-test=gen:<dir> --chat-mock --chat-nokey --test-cast=MUFFIN:female,BISCUIT:male,MOCHI:female
## The generated pilots' dating without a real sortie (CharMemory / Romance.after_sortie take a stand-in
## report): every ask outcome through the chat window (the button and free text), the rules, the rolls,
## both answers after a sortie (they walk over: the scene), the prompt's DATING stage each time, a dead
## partner. "ROMANCE GEN <check> PASS|FAIL" lines, then "ROMANCE GEN PASS|FAIL".
func _gen_steps(at: Callable) -> void:
	var box := {"fails": [], "n": 0}
	var ok := func(what: String, cond: bool, info := ""):
		box["n"] += 1
		print("ROMANCE GEN %s: %s%s" % [what, "PASS" if cond else "FAIL", ("  (" + info + ")") if info != "" else ""])
		if not cond:
			box["fails"].append(what)
	var sortie := func(cid: String, n := 1):  # n sorties flown together, both home (the memory's counters, the romance's step)
		for i in n:
			var row := {"key": cid, "slot": 2, "name": Romance.name_of(cid).to_upper(), "alive": true, "kills": 3, "covered": 1}
			CharMemory.after_sortie([row], true, 4, "OPERATION: TEST %d" % (i + 1))
			Romance.after_sortie([row], true, "OPERATION: TEST %d" % (i + 1))
	var prompt_has := func(cid: String, text: String) -> bool:
		return Romance.prompt_block(cid).contains(text)
	var open := func(cid: String) -> CharChat:
		var c: CharChat = T._open_char_chat(cid, "", null)
		box["c"] = c
		return c
	at.call(0.8, func():
		var F := _gen_of("female")
		var M := _gen_of("male")
		box["F"] = PilotGen.chat_id(F) if not F.is_empty() else ""
		box["M"] = PilotGen.chat_id(M) if not M.is_empty() else ""
		for m in PilotGen.generated():
			print("ROMANCE GEN roster: %s  %s, heart %s" % [PilotGen.chat_id(m), PilotGen.describe(m), RomanceGen.profile(PilotGen.chat_id(m))["trait"]])
		ok.call("roster has a female and a male generated pilot", box["F"] != "" and box["M"] != "", "%s / %s" % [box["F"], box["M"]])
		ok.call("free-text detector", RomanceGen.detect_test().is_empty())
		ok.call("pronouns", RomanceGen.pron(box["F"])["they"] == "she" and RomanceGen.pron(box["M"])["them"] == "him" and Romance.choice_ask(box["M"]) == "Ask him out" and Romance.choice_ask(box["F"]) == "Ask her out")
		ok.call("prompt stage none", prompt_has.call(box["F"], "WHERE YOU STAND: nothing between you yet") and prompt_has.call(box["F"], "THE RULE") and prompt_has.call(box["F"], "HOW YOU ARE ABOUT IT"))
		var sp: String = RomanceGen.prompt_for(box["F"])
		ok.call("prompt: primer, 1998 line, persona gender, DATING block, budget", sp.contains("WORLD PRIMER") and sp.contains("Kyoto has not fallen") and sp.contains("You're a woman")
			and sp.contains("DATING (the game keeps track") and sp.length() <= CharChat.PROMPT_BUDGET, "%d chars" % sp.length())
		ok.call("Zero wing's prompt has the DATING block too", Romance.prompt_block("kagari").contains("WHERE YOU STAND: nothing between you yet"))
		# Pairings (data/romance.json "pairings": male-female and female-female for now): a male player and a male pilot.
		Pilots.me["look"]["body"] = "male"
		ok.call("pairing rule: male player -> male pilot off, -> female pilot on", not Romance.pairing_ok(box["M"]) and Romance.pairing_ok(box["F"])
			and Romance.ask_block(box["M"]) == "pairing" and Romance.prompt_block(box["M"]).contains("comrades and friends") and not Romance.prompt_block(box["M"]).contains("THE RULE"))
		var c0: CharChat = open.call(box["M"])
		ok.call("no ask-out button for a pairing the game doesn't offer", not c0._choices.has_node("AskOut")))
	at.call(2.0, func(): (box["c"] as CharChat).submit("Will you go out with me?"))
	at.call(4.0, func():
		T._shot("gen_m_pairing_off")
		ok.call("the typed ask-out is just talk there (no flow, a normal reply)", RomanceGen.tries_of(box["M"]).is_empty() and Romance.stage_with(box["M"]) == ""
			and String((CharChat._history.get(box["M"], []) as Array)[-1]["content"]).contains("(mock)"))
		T._close_panel()
		Pilots.me["look"]["body"] = "female"
		# A natural roll at 0 sorties together: not yet (or a cold no), never a yes or a maybe.
		var c: CharChat = open.call(box["M"])
		ok.call("the ask-out button for a male pilot (female player)", c._choices.has_node("AskOut") and (c._choices.get_node("AskOut") as Button).text == "Ask him out"))
	at.call(3.2, func(): T._shot("gen_m_chat"); (box["c"] as CharChat).submit("Wanna be my boyfriend?"))  # (free text: the detector)
	at.call(6.5, func():
		T._shot("gen_m_notyet")
		var t := RomanceGen.tries_of(box["M"])
		ok.call("free text 'Wanna be my boyfriend?' at 0 sorties -> not yet / no (rolled)", String(t.get("last", "")) in ["not_yet", "decline"] and Romance.stage_with(box["M"]) == "", JSON.stringify(t))
		ok.call("cooldown after it", Romance.ask_block(box["M"]) == "cooldown" and RomanceGen.cooldown_left(box["M"]) == RomanceGen.COOLDOWN[String(t.get("last", "not_yet"))])
		ok.call("prompt stage after it", prompt_has.call(box["M"], "told them it's too soon") or prompt_has.call(box["M"], "you said no"))
		ok.call("the answer's words reached the history", (CharChat._history.get(box["M"], []) as Array).size() >= 4)
		(box["c"] as CharChat).submit("Go out on a sortie with me tomorrow?"))  # (not an ask-out: a normal reply, nothing changes)
	at.call(4.5, func():
		ok.call("'Go out on a sortie with me' is just talk", RomanceGen.tries_of(box["M"]).get("n", 0) == 1 and String((CharChat._history.get(box["M"], []) as Array)[-1]["content"]).contains("(mock)"))
		T._close_panel()
		sortie.call(box["M"], 2)
		ok.call("the cooldown lifts after sorties together", Romance.ask_block(box["M"]) == "", "ask_block '%s'" % Romance.ask_block(box["M"]))
		# (report #18 2026-10-19: "not yet, ask me again" then asked again -> "I'll think about it": now a real answer)
		var keep: Dictionary = (Pilots.me.get("romance_tries", {}) as Dictionary).get(box["M"], {}).duplicate()
		Pilots.me["romance_tries"][box["M"]] = {"n": 1, "last": "not_yet", "at": int(RomanceGen.affinity(box["M"])["home"]) - 2}
		var re := RomanceGen.roll_ask(box["M"])
		ok.call("asked again after a 'not yet': a real answer (yes / no), never a second deferral", re in ["yes", "decline"], re)
		ok.call("a 'consider' reply that sends them back to ask again is rejected", RomanceGen.contradicts([["shy", "I'll think about it. Ask me after another sortie."]], "consider")
			and not RomanceGen.contradicts([["shy", "Let me think. I'll tell you after we're both home."]], "consider"))
		Pilots.me["romance_tries"][box["M"]] = keep
		RomanceGen.force_ask = "decline"
		open.call(box["M"]))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(6.0, func():
		T._shot("gen_m_decline")
		ok.call("decline (forced): nothing claimed, a 2-sortie cooldown, the prompt knows", Romance.stage_with(box["M"]) == "" and Romance.claim_of(box["M"]).is_empty()
			and RomanceGen.cooldown_left(box["M"]) == 2 and prompt_has.call(box["M"], "you said no"))
		T._close_panel()
		Pilots.me["romance_tries"].erase(box["M"])
		Romance.host_claim(box["M"], "p-rival", "RIVAL")  # (another pilot in the lobby asked him first)
		RomanceGen.force_ask = ""
		open.call(box["M"]))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(5.0, func():
		T._shot("gen_m_busy")
		ok.call("busy (someone else asked first): nothing rolled", Romance.stage_with(box["M"]) == "" and RomanceGen.tries_of(box["M"]).is_empty() and prompt_has.call(box["M"], "has asked you out"))
		Romance.host_set_state(box["M"], "p-rival", "dating")
		ok.call("busy dating", Romance.ask_block(box["M"]) == "busy_dating" and prompt_has.call(box["M"], "is dating you"))
		Romance.host_release_pilot("p-rival")
		T._close_panel()
		sortie.call(box["M"], 2)
		RomanceGen.force_ask = "yes"
		open.call(box["M"]))
	at.call(2.0, func(): (box["c"] as CharChat).submit("Will you go out with me?"))
	at.call(6.0, func():
		T._shot("gen_m_yes")
		ok.call("yes on the spot (forced, free text): dating, the host's claim, the heart", Romance.stage_with(box["M"]) == "dating" and String(Romance.claim_of(box["M"]).get("state", "")) == "dating"
			and Romance.status()[0] == "dating" and (box["c"] as CharChat)._heart.visible and (box["c"] as CharChat)._heart.filled, str(Romance.status()))
		ok.call("prompt stage dating", prompt_has.call(box["M"], "you and the pilot are dating"))
		ok.call("a third pilot hears the gossip", box["F"] == "" or prompt_has.call(box["F"], "The pilot is dating"))
		T._close_panel()
		open.call(box["F"]))
	at.call(2.0, func(): (box["c"] as CharChat).ask_out())
	at.call(4.0, func():
		ok.call("one at a time: asking her while dating him", Romance.stage_with(box["F"]) == "" and Romance.ask_block(box["F"]) == "you_dating")
		T._close_panel()
		# He dies on someone else's sortie: the record comes in, it ends, he's gone, the wall remembers.
		var m := RomanceGen.member(box["M"])
		PilotGen.kia(m, "Test", "OPERATION: TEST")
		_check_gen_partner()
		var past: Array = Pilots.me.get("romance_past", [])
		var hall: Array = Pilots.server.get("hall", []).filter(func(h): return String(h.get("id", "")) == String(box["M"]).substr(4))
		ok.call("a dead partner: it ends (kia), the claim goes, the wall remembers", Romance.mine().is_empty() and not past.is_empty() and String(past[-1].get("ended", "")) == "kia"
			and Romance.claim_of(box["M"]).is_empty() and not hall.is_empty() and String(hall[0].get("remembered_by", "")) != "" and Romance.ask_block(box["M"]) == "gone",
			"past %s" % JSON.stringify(past))
		_update_hud()
		sortie.call(box["F"], 3)
		RomanceGen.force_ask = "consider"
		open.call(box["F"]))
	at.call(1.5, func(): T._shot("gen_f_chat"); (box["c"] as CharChat).ask_out())
	at.call(6.5, func():
		T._shot("gen_f_considering")
		ok.call("consider (forced): pending, claimed, the heart, the prompt", Romance.stage_with(box["F"]) == "pending" and String(Romance.claim_of(box["F"]).get("state", "")) == "pending"
			and Romance.status()[1].contains("THINKING IT OVER") and Romance.status(box["F"])[1].contains("WITH HER") and prompt_has.call(box["F"], "genuinely undecided"), str(Romance.status(box["F"])))
		T._close_panel())
	at.call(0.5, func():
		T._shot("gen_hud_pending")
		RomanceGen.force_answer = "no"
		sortie.call(box["F"])
		ok.call("after the sortie together: answer due, verdict no", Romance.stage_with(box["F"]) == "answer_due" and Romance.verdict(box["F"]) == "no" and prompt_has.call(box["F"], "made up your mind"))
		on_return({}))
	at.call(2.0, func(): pass)
	at.call(0.0, hold_until.bind(func(): return Romance.stage_with(box["F"]) != "answer_due"))  # (she walks over and answers)
	at.call(2.0, func():
		T._shot("gen_f_answer_no")
		ok.call("she came over and said no: nothing, the claim released, a 3-sortie cooldown", Romance.stage_with(box["F"]) == "" and Romance.claim_of(box["F"]).is_empty()
			and String(RomanceGen.tries_of(box["F"]).get("last", "")) == "answer_no" and RomanceGen.cooldown_left(box["F"]) == 3 and prompt_has.call(box["F"], "after the sortie you flew together")
			and _came_as != "", "came as %s, tries %s" % [_came_as, JSON.stringify(RomanceGen.tries_of(box["F"]))])
		T._close_panel()
		if _her != null:
			_go_back()  # (she goes back to her seat before the next answer)
		sortie.call(box["F"], 3)
		RomanceGen.force_ask = "consider"
		RomanceGen.force_answer = "yes"
		open.call(box["F"]))
	at.call(1.5, func(): (box["c"] as CharChat).submit("Okay. Asking again: go on a date with me?"))
	at.call(6.0, func():
		ok.call("asked again after the cooldown (free text): pending", Romance.stage_with(box["F"]) == "pending")
		T._close_panel()
		sortie.call(box["F"])
		on_return({}))
	at.call(2.0, func(): pass)
	at.call(0.0, hold_until.bind(func(): return Romance.stage_with(box["F"]) != "answer_due"))
	at.call(2.0, func():
		T._shot("gen_f_answer_yes")
		ok.call("she came over and said yes: dating, the claim, the heart", Romance.stage_with(box["F"]) == "dating" and String(Romance.claim_of(box["F"]).get("state", "")) == "dating" and Romance.status()[0] == "dating")
		T._close_panel()
		open.call(box["F"]))
	at.call(2.0, func():
		T._shot("gen_f_dating_greet")
		ok.call("the dating greeting", (box["c"] as CharChat).greeting != "" and not (box["c"] as CharChat)._choices.has_node("AskOut"))
		RomanceGen.force_ask = ""
		RomanceGen.force_answer = ""
		# The rolls left to themselves: a third pilot at 0, 3 and 8 sorties together (whatever they say).
		var K := ""
		for m in PilotGen.generated():
			if PilotGen.chat_id(m) != box["F"]:
				K = PilotGen.chat_id(m)
		if K != "":
			var seen := {}
			for n in [0, 3, 8]:
				var mm := CharMemory.load_mem(K)
				mm["counters"]["came_home_together"] = n
				mm["counters"]["sorties_together"] = n
				mm["counters"]["conversations"] = n
				CharMemory.save_mem(K, mm)
				var out := RomanceGen.roll_ask(K)
				seen[n] = out
			ok.call("natural rolls: not yet at 0 sorties together, an outcome at 3 and 8", String(seen[0]) in ["not_yet", "decline"] and String(seen[3]) in RomanceGen.OUTCOMES and String(seen[8]) in RomanceGen.OUTCOMES, JSON.stringify(seen))
		print("ROMANCE GEN %d checks, %d failed: %s" % [box["n"], (box["fails"] as Array).size(), str(box["fails"])])
		print("ROMANCE GEN %s" % ("PASS" if (box["fails"] as Array).is_empty() else "FAIL"))
		T._close_panel())
	at.call(1.0, func(): T.get_tree().quit())


## -- --romance-test=stage2:<dir> --chat-nokey [--romance-level=wait]: dating stage 2+ (docs/romance_stage2.md)
## without a real sortie: a dating save set up directly (Kagari, level 1), stand-in reports through
## Romance.after_sortie up to CLOSE (she comes over: her scene), the crisis, the promise (yes; with
## --romance-level=wait: not yet), greetings and status per level, the break-up (confirm both ways, the
## claim, HEARTBREAK, the cooldowns, the "ex" prompt), the typed break-up detector, keyless topics.
## "ROMANCE S2 <check> PASS|FAIL" lines, then "ROMANCE S2 PASS|FAIL".
func _stage2_steps(at: Callable) -> void:
	var box := {"fails": [], "n": 0}
	var wait := RomanceGen._forced("--romance-level", "") == "wait"
	var ok := func(what: String, cond: bool, info := ""):
		box["n"] += 1
		print("ROMANCE S2 %s: %s%s" % [what, "PASS" if cond else "FAIL", ("  (" + info + ")") if info != "" else ""])
		if not cond:
			box["fails"].append(what)
	var sortie := func(n := 1, covered := 0, lost := false):  # n sorties with Kagari, both home (lost: someone else in the wing died)
		for i in n:
			var rep := [{"key": "kagari", "slot": 1, "name": "KAGARI", "alive": true, "kills": 3, "covered": covered}]
			if lost:
				rep.append({"key": "test-wingmate", "slot": 3, "name": "TESTER", "alive": false})
			Romance.after_sortie(rep, true, "OPERATION: S2 TEST")
	var dates := func(n: int):
		Romance.mine()["dates"] = range(n).map(func(i): return {"n": i})
	var says := func(c: CharChat) -> Array:
		return c._choices.get_children().map(func(b): return (b as Button).text)
	var lines_have := func(what: String, text: String) -> bool:  # (one of Kagari's authored variants)
		return Romance.lines("kagari", what).any(func(l): return String(l[1]) == text)
	var topic := func(tid: String) -> Dictionary:
		for t in CharChat.topics():
			if String(t["id"]) == tid:
				return t
		return {}
	var answered := func(said: String, vs: Array) -> bool:  # (the reply is one of these variants)
		return vs.any(func(v): return said.contains(String(v[1]).left(20)))
	var last_said := func(cid: String) -> String:
		var h: Array = CharChat._history.get(cid, [])
		return String(h[-1].get("content", "")) if not h.is_empty() else ""
	var open := func(cid: String) -> CharChat:
		var c: CharChat = T._open_char_chat(cid, "", null)
		box["c"] = c
		return c
	at.call(0.8, func():
		var pid := String(Pilots.me["id"])
		var today := Time.get_date_string_from_system()
		Pilots.me["romance"] = {"with": "kagari", "stage": "dating", "asked": today, "since": today, "level": 1, "sorties_together": 2, "dating_at": 2}
		dates.call(1)
		Pilots.save_pilot()
		Romance.host_claim("kagari", pid, String(Pilots.me["callsign"]))
		Romance.host_set_state("kagari", pid, "dating")
		ok.call("set up: dating Kagari, level 1", Romance.level_of("kagari") == 1 and String(Romance.claim_of("kagari").get("state", "")) == "dating", JSON.stringify(Romance.mine()))
		ok.call("status DATING", Romance.status() == ["dating", "DATING  KAGARI"] and Romance.status("kagari")[1] == "DATING", str(Romance.status()))
		var g := Romance.greet("kagari")
		ok.call("greet: dating_greet at level 1", not g.is_empty() and lines_have.call("dating_greet", String(g[1])), str(g))
		ok.call("detect_breakup", Romance.detect_breakup("I want to break up") and Romance.detect_breakup("I think we should break up.") and Romance.detect_breakup("We're over.")
			and not Romance.detect_breakup("break up the formation") and not Romance.detect_breakup("We need to break up their charge") and not Romance.detect_breakup("I don't want to break up")
			and not Romance.detect_breakup("How are you holding up?"))
		ok.call("no promise while DATING", Romance.promise_block("kagari") == "level" and Romance.promise("kagari") == "level")
		sortie.call(3)
		ok.call("3 sorties together, 1 date: CLOSE not yet (dates gate)", int(Romance.mine().get("level_due", 0)) == 0 and Romance.together_since(Romance.mine()) == 3, JSON.stringify(Romance.mine()))
		dates.call(2)
		sortie.call()
		if wait:
			ok.call("--romance-level=wait: CLOSE rolled not yet", int(Romance.mine().get("level_due", 0)) == 0)
			Romance.mine()["level_due"] = 2  # (carry on as if she were ready)
		ok.call("4 sorties together, 2 dates: level_due 2", int(Romance.mine().get("level_due", 0)) == 2 and Romance.close_due() == "kagari", JSON.stringify(Romance.mine()))
		ok.call("status: she wants a word", String(Romance.status()[1]).contains("WANTS A WORD WITH YOU"), str(Romance.status()))
		ok.call("prompt: she means to tell them herself", Romance.prompt_block("kagari").contains("meaning to tell them you've grown close"))
		var c: CharChat = open.call("kagari")
		ok.call("chat while dating: no Promise at DATING, BreakUp, together topics", not c._choices.has_node("Promise") and c._choices.has_node("BreakUp")
			and c.topic_group() == "together" and says.call(c).has(String(topic.call("worried").get("say", "?"))) and says.call(c).has(String(topic.call("flirt").get("say", "?"))), str(says.call(c)))
		c.submit("I want to break up"))  # (typed: only ever asks you to confirm)
	at.call(1.0, func():
		var c: CharChat = box["c"]
		ok.call("typed break-up: the confirm (End it / Never mind), nothing ended yet", c._choices.has_node("BreakUpYes") and c._choices.has_node("BreakUpNo") and Romance.level_of("kagari") == 1, str(says.call(c)))
		(c._choices.get_node("BreakUpNo") as Button).pressed.emit())
	at.call(0.5, func():
		var c: CharChat = box["c"]
		ok.call("Never mind: still together, the choices back", Romance.level_of("kagari") == 1 and c._choices.has_node("BreakUp") and not c._choices.has_node("BreakUpYes"), str(says.call(c)))
		T._close_panel()
		on_return({}))  # (back in the lounge: she comes over)
	at.call(2.0, func(): pass)
	at.call(0.0, hold_until.bind(func(): return Romance.level_of("kagari") == 2))  # (she walks over, her CLOSE scene plays)
	at.call(2.0, func():
		T._shot("s2_close_scene")
		ok.call("she came over for CLOSE (%s)" % _came_as, _came_as != "" and _kind == "close")
		T._close_panel())
	at.call(0.5, func():
		ok.call("CLOSE: level 2 after her scene", Romance.level_of("kagari") == 2 and int(Romance.mine().get("level_due", 0)) == 0 and Romance.close_due() == "", JSON.stringify(Romance.mine()))
		ok.call("status CLOSE", Romance.status() == ["dating", "CLOSE  KAGARI"] and Romance.status("kagari")[1] == "CLOSE", str(Romance.status()))
		var g := Romance.greet("kagari")
		ok.call("greet: close_greet at level 2", not g.is_empty() and lines_have.call("close_greet", String(g[1])), str(g))
		ok.call("prompt: CLOSE", Romance.prompt_block("kagari").contains("you've grown CLOSE"))
		ok.call("her memory has it", CharMemory.prompt_block("kagari").contains("grown close"))
		dates.call(4)
		sortie.call(1)
		ok.call("a quiet sortie: no crisis; promise gated on together (%d since the yes)" % Romance.together_since(Romance.mine()), not bool(Romance.mine().get("crisis", false))
			and Romance.promise_block("kagari") == "together", Romance.promise_block("kagari"))
		sortie.call(1)
		ok.call("6 together, 4 dates, no crisis yet: promise gated on the crisis", Romance.promise_block("kagari") == "crisis", Romance.promise_block("kagari"))
		sortie.call(1, 0, true)
		ok.call("someone else in the wing died: the crisis", bool(Romance.mine().get("crisis", false)) and String(Romance.mine().get("crisis_what", "")).contains("TESTER"), JSON.stringify(Romance.mine()))
		dates.call(3)
		ok.call("promise gated on dates", Romance.promise_block("kagari") == "dates", Romance.promise_block("kagari"))
		dates.call(4)
		ok.call("promise open: 7 together, 4 dates, the crisis", Romance.promise_block("kagari") == "", Romance.promise_block("kagari"))
		var c: CharChat = open.call("kagari")
		ok.call("the Promise button", c._choices.has_node("Promise") and not (c._choices.get_node("Promise") as Button).disabled, str(says.call(c)))
		(c._choices.get_node("Promise") as Button).pressed.emit())
	at.call(3.0, func():
		T._shot("s2_promise")
		var c: CharChat = box["c"]
		var said: String = last_said.call("kagari")
		if wait:
			ok.call("promise: not yet (forced): still CLOSE, her words", Romance.level_of("kagari") == 2 and Romance.promise_block("kagari") == "wait"
				and answered.call(said, Romance.lines("kagari", "promise_not_yet")), said)
			ok.call("the button greyed with why", c._choices.has_node("Promise") and (c._choices.get_node("Promise") as Button).disabled
				and (c._choices.get_node("Promise") as Button).text == String(Romance.data()["promise_blocked"]["wait"]), str(says.call(c)))
			sortie.call(1)
			ok.call("after the next sortie together it can be asked again", Romance.promise_block("kagari") == "")
			ok.call("promise again (forced wait): not yet again", Romance.promise("kagari") == "not_yet" and Romance.level_of("kagari") == 2)
		else:
			ok.call("promise: yes -> PROMISED, her words", Romance.level_of("kagari") == 3 and answered.call(said, Romance.lines("kagari", "promise_yes").slice(-1)), said)
			ok.call("status PROMISED", Romance.status() == ["dating", "PROMISED  KAGARI"], str(Romance.status()))
			var g := Romance.greet("kagari")
			ok.call("greet: promised_greet at level 3", not g.is_empty() and lines_have.call("promised_greet", String(g[1])), str(g))
			ok.call("prompt: PROMISED", Romance.prompt_block("kagari").contains("PROMISED to each other"))
			ok.call("no Promise button once promised", not c._choices.has_node("Promise") and Romance.promise_block("kagari") == "level", str(says.call(c)))
		# keyless topics while together: a together-only topic answered from Kagari's own lines
		var w: Dictionary = topic.call("worried")
		var kv: Array = (w.get("answers", {}).get("together", {}) as Dictionary).get("kagari", [])
		var ta := c._topic_answer(String(w.get("say", "")))
		ok.call("topic answer (together, Kagari's own)", answered.call(ta, kv), ta)
		ok.call("not a topic: no keyless answer", c._topic_answer("What's the weather like?") == ""))
	at.call(8.0, func(): (box["c"] as CharChat).submit(String(topic.call("worried").get("say", ""))))  # (after her reply has played out: submit waits for it)
	at.call(3.0, func():
		var c: CharChat = box["c"]
		var w: Dictionary = topic.call("worried")
		var said: String = last_said.call("kagari")
		var kv: Array = (w.get("answers", {}).get("together", {}) as Dictionary).get("kagari", [])
		var tb := c._choices.get_children().filter(func(b): return not b.is_queued_for_deletion() and (b as Button).text == String(w["say"]))  # (the TALK MENU keeps a said topic, ticked and last)
		ok.call("a topic button sent keyless: her topic answer, and the topic marked said", answered.call(said, kv) and not tb.is_empty() and bool(tb[0].get_meta("said", false)), said + " / " + str(says.call(c)))
		(c._choices.get_node("BreakUp") as Button).pressed.emit())
	at.call(0.5, func():
		var c: CharChat = box["c"]
		ok.call("We need to talk: the confirm", c._choices.has_node("BreakUpYes") and c._choices.has_node("BreakUpNo"), str(says.call(c)))
		box["lv"] = Romance.level_of("kagari")
		(c._choices.get_node("BreakUpYes") as Button).pressed.emit())
	at.call(3.0, func():
		T._shot("s2_breakup")
		var past: Array = Pilots.me.get("romance_past", [])
		var said: String = last_said.call("kagari")
		ok.call("End it: over, in the past as a break-up at her level", Romance.mine().is_empty() and not past.is_empty() and String(past[-1].get("ended", "")) == "breakup"
			and int(past[-1].get("level", 0)) == int(box["lv"]), JSON.stringify(past))
		ok.call("her reaction (Kagari: quiet), her words", Romance.breakup_reaction("kagari") == "quiet" and answered.call(said, Romance.lines("kagari", "breakup").slice(-1)), said)
		ok.call("the claim released", Romance.claim_of("kagari").is_empty())
		var st := PilotMood.state_of("kagari")
		ok.call("HEARTBREAK on her mood: HURT", String(st["label"]) == "hurt" and String(st["kind"]) == "heartbreak", JSON.stringify(st))
		ok.call("you_cooldown: nobody for a sortie", Romance.ask_block("tsukikage") == "you_cooldown" and Romance.ask_block("kagari") == "you_cooldown")
		ok.call("stage_key ex, the ex prompt (still stings), the rule back", Romance.stage_key("kagari") == "ex" and Romance.prompt_block("kagari").contains("until the pilot broke it off")
			and Romance.prompt_block("kagari").contains("still stings") and Romance.prompt_block("kagari").contains(Romance.RULE))
		ok.call("no heart for an ex", not Romance.heart_ok("kagari"))
		ok.call("status: nothing", Romance.status()[0] == "", str(Romance.status()))
		var c: CharChat = box["c"]
		ok.call("chat after: no Promise / BreakUp, ex topics", not c._choices.has_node("Promise") and not c._choices.has_node("BreakUp") and c.topic_group() == "ex"
			and says.call(c).has(String(topic.call("okay").get("say", "?"))), str(says.call(c)))
		var oa := c._topic_answer(String(topic.call("okay").get("say", "")))
		ok.call("ex topic answer", oa.begins_with("["), oa)
		Pilots.me["flown"] = PilotRanks.flown(Pilots.me) + 1
		ok.call("a sortie later: free to ask others, not her yet", Romance.ask_block("tsukikage") == "" and Romance.ask_block("kagari") == "ex_cooldown",
			"%s / %s" % [Romance.ask_block("tsukikage"), Romance.ask_block("kagari")])
		Pilots.me["flown"] = PilotRanks.flown(Pilots.me) + 2
		ok.call("three sorties later: her too; the ex prompt has softened", Romance.breakup_wait("kagari") == 0 and Romance.ask_block("kagari") != "ex_cooldown"
			and Romance.prompt_block("kagari").contains("time has taken the edge off"), Romance.ask_block("kagari"))
		T._close_panel()
		var t: CharChat = open.call("tsukikage")
		ok.call("a friend's topics (Tsukikage)", t.topic_group() == "friend" and says.call(t).has(String(topic.call("holding_up").get("say", "?"))) and not says.call(t).has(String(topic.call("flirt").get("say", "?"))), str(says.call(t)))
		var a := t._topic_answer(String(topic.call("home").get("say", "")))
		ok.call("friend topic answer (Tsukikage's own)", answered.call(a, (topic.call("home").get("answers", {}).get("all", {}) as Dictionary).get("tsukikage", [])), a)
		var gm := _gen_of("female")
		if not gm.is_empty():
			var gid := PilotGen.chat_id(gm)
			ok.call("a generated pilot's break-up reaction (by temper)", Romance.breakup_reaction(gid) in ["hurt", "angry", "quiet", "saw_it_coming"], Romance.breakup_reaction(gid))
			T._close_panel()
			var gc: CharChat = open.call(gid)
			var ga := gc._topic_answer(String(topic.call("advice").get("say", "")))
			ok.call("a generated pilot's topic answer (their temper)", ga.begins_with("["), ga)
		# ages (PilotGen.ensure_age): every roster pilot 18+, a generated one's in their class band, on the sheet and in the persona
		var ages := []
		var age_ok := true
		for m in PilotGen.living():
			if m.has("zero"):
				continue
			var band: Array = PilotGen.AGE_BANDS.get(PilotRanks.of(m), [18, 99])
			var d := PilotGen.chat_def(PilotGen.chat_id(m))
			ages.append("%s %s %s" % [m["callsign"], PilotRanks.of(m), m.get("age", "?")])
			age_ok = age_ok and m.has("age") and int(m["age"]) >= 18 and int(m["age"]) <= int(band[1]) and String(d["sheet"]["stats"].get("AGE", "")) == str(m["age"]) \
				and String(d["persona"]).begins_with("(You are %d years old.)" % int(m["age"]))
		var cast_ok := ["kurenai", "kagari", "tsukikage", "hayabusa", "s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8"].all(func(k):
			var cd: Dictionary = CharChat.data().get("characters", {}).get(k, {})
			return int(cd.get("sheet", {}).get("stats", {}).get("AGE", "0")) >= 18 and String(cd.get("persona", "")).begins_with("(You are "))
		ok.call("ages: generated pilots in their class band, sheet + persona; the cast all 18+", age_ok and cast_ok and not ages.is_empty(), ", ".join(ages))
		print("ROMANCE S2 %d checks, %d failed: %s" % [box["n"], (box["fails"] as Array).size(), str(box["fails"])])
		print("ROMANCE S2 %s" % ("PASS" if (box["fails"] as Array).is_empty() else "FAIL"))
		T._close_panel())
	at.call(1.0, func(): T.get_tree().quit())


## -- --romance-test=follow:<dir> --chat-nokey --follow-visit=8: "come with me" (scripts/lounge_follow.gd) without a
## sortie: a dating save (Kagari, level 1) with bedroom 03 claimed. The chat's button: she gets up and follows you through
## the quarters door, into your room (a visit: she sits at the desk), stays when you leave, heads home when the time's up
## (her hub figure back, once); typed "come with me" / "you can head back"; picked for a primed sortie while with you
## (she walks to the briefing, one of her); detect(). Every step: one Kagari (hub figure + walker + follower + mate).
## "ROMANCE FOLLOW <check> PASS|FAIL" lines, then "ROMANCE FOLLOW PASS|FAIL".
func _follow_steps(at: Callable) -> void:
	var box := {"fails": [], "n": 0}
	var F: LoungeFollow = T.follow
	var ok := func(what: String, cond: bool, info := ""):
		box["n"] += 1
		print("ROMANCE FOLLOW %s: %s%s" % [what, "PASS" if cond else "FAIL", ("  (" + info + ")") if info != "" else ""])
		if not cond:
			box["fails"].append(what)
	var kid := "zero:kagari"
	var count := func() -> int:  # her figures: hub, walking, with you, in the briefing room
		var n := 0
		for x in T.roster_npcs.npcs + T.roster_npcs.brief:
			if is_instance_valid(x["spr"]) and String(x["member"]["id"]) == kid:
				n += 1
		for sl in T.mates:
			if String(T.mates[sl].get_meta("member", "")) == kid:
				n += 1
		for w in T.walk.walkers:
			if String(w["id"]) == kid and not T.mates.values().has(w["spr"]):
				n += 1
		if F.holds(kid) and is_instance_valid(F.spr):
			n += 1
		return n
	var one := func(tag: String):
		var n: int = count.call()
		if n != 1:
			box["fails"].append("%s: %d of her" % [tag, n])
			print("ROMANCE FOLLOW census %s: %d of her: FAIL" % [tag, n])
	var sample := func(tag: String, secs: float):
		for k in int(secs / 0.5):
			at.call(0.5, func(): one.call(tag))
	var put := func(p: Vector2):
		T.pos = p
		T.me.position = p
	var open := func() -> CharChat:
		var c: CharChat = T._open_char_chat("kagari", "", null)
		box["c"] = c
		return c
	var says := func(c: CharChat) -> Array:
		return c._choices.get_children().map(func(b): return (b as Button).text)
	var talk_prompt := func() -> String:
		var cs: Array = []
		F.add_interactions(cs)
		return String(cs[0][1]) if not cs.is_empty() else ""
	at.call(0.8, func():
		var pid := String(Pilots.me["id"])
		var today := Time.get_date_string_from_system()
		Pilots.me["romance"] = {"with": "kagari", "stage": "dating", "asked": today, "since": today, "level": 1, "sorties_together": 2, "dating_at": 2}
		Pilots.save_pilot()
		Romance.host_claim("kagari", pid, String(Pilots.me["callsign"]))
		Romance.host_set_state("kagari", pid, "dating")
		Pilots.claim(3, {"name": Pilots.me["name"], "id": pid})
		ok.call("set up: dating Kagari, bedroom 03 mine", Romance.stage_with("kagari") == "dating" and F._my_room(3) and not F._my_room(2), JSON.stringify(T._room_state(3)))
		ok.call("detect", LoungeFollow.detect("Come with me.") == "come" and LoungeFollow.detect("Hey, let’s go to my room?") == "come" and LoungeFollow.detect("wanna come with me") == "come"
			and LoungeFollow.detect("You can head back now") == "go" and LoungeFollow.detect("ok, see you later!") == "go"
			and LoungeFollow.detect("How was the sortie?") == "" and LoungeFollow.detect("Follow the lead element") == "" and LoungeFollow.detect("I'm going to my room") == "")
		ok.call("can_start: yes", F.can_start("kagari") == "", F.can_start("kagari"))
		ok.call("can_start: not dating Tsukikage", F.can_start("tsukikage") == "not_dating")
		ok.call("her hub figure seated", not _npc_of("kagari").is_empty())
		put.call(_npc_of("kagari")["spr"].position + Vector2(0, 110) if not _npc_of("kagari").is_empty() else T.pos)
		one.call("hub"))
	# --- the button: she gets up and follows ---
	at.call(1.0, func():
		var c: CharChat = open.call()
		ok.call("chat: a Come with me button", c._choices.has_node("FollowCome"), str(says.call(c))))
	at.call(1.5, func():
		T._shot("follow_chat")
		((box["c"] as CharChat)._choices.get_node("FollowCome") as Button).pressed.emit())
	at.call(0.6, func():
		ok.call("pressed: chat closed, she's with me", T.panel == null and F.mine("kagari") and F.mode == "follow" and F.area == "lounge", "%s %s %s" % [F.cid, F.mode, F.area])
		ok.call("her hub figure gone", _npc_of("kagari").is_empty())
		ok.call("prompt: walking with them", Romance.prompt_block("kagari").contains("walking around the base with the pilot"))
		one.call("following")
		box["seat"] = T.roster_npcs.hub_seat(F.member)
		put.call(LobbyLayout.door_lane("lounge", "quarters", 120.0)))
	sample.call("following", 5.0)
	at.call(0.1, func():
		T._shot("follow_lounge")
		ok.call("she kept up in the lobby", F.spr.position.distance_to(T.pos) < LoungeFollow.GAP * 2.5, "%.0f px" % F.spr.position.distance_to(T.pos))
		ok.call("E talks to her", (talk_prompt.call() as String).contains("Talk to"), talk_prompt.call())
		T._cross("quarters"))
	at.call(1.2, func():
		ok.call("through the quarters door after me", F.area == "quarters" and T.area == "quarters", F.area)
		put.call(LobbyLayout.door_lane("quarters", "lounge", 200.0)))
	sample.call("quarters", 3.0)
	at.call(0.1, func():
		T._shot("follow_quarters")
		ok.call("following in the quarters", F.area == "quarters" and F.spr.visible and F.spr.position.distance_to(T.pos) < LoungeFollow.GAP * 2.5, "%.0f px" % F.spr.position.distance_to(T.pos))
		put.call(LobbyLayout.door_lane("quarters", "r3", 40.0)))
	at.call(1.5, func(): T._cross("r3"))
	at.call(1.2, func():
		ok.call("into my room: a visit", F.mode == "visit" and F.area == "bedroom" and F.room == 3 and T._bed_room == 3, "%s %s %d" % [F.mode, F.area, F.room])
		ok.call("visit length (test flag)", absf(F.left - F.visit_len) < 2.0, "%.1f s" % F.left)
		ok.call("prompt: in their room", Romance.prompt_block("kagari").contains("in the pilot's own room")))
	at.call(3.0, func(): put.call(F._desk(3) + Vector2(-70, 70)))  # (aside: she's in view at the desk)
	at.call(0.5, func():
		T._shot("follow_room")
		ok.call("in the desk chair", F._desk(3) == (T.MAPS["bedroom"]["variants"][2]["chair"] as Vector2) + LoungeFollow.CHAIR_FORWARD and F.spr.facing == LoungeFollow.CHAIR_FACING, str(F._desk(3)))
		ok.call("sitting at the desk", F.spr.chibi.sitting and F.spr.position.distance_to(F._desk(3)) < 3.0 and F.spr.visible, "%s vs desk %s" % [F.spr.position, F._desk(3)])
		one.call("visit")
		T._cross("door"))
	at.call(1.0, func():
		ok.call("she stays when I leave", F.mine("kagari") and F.mode == "visit" and F.area == "bedroom" and T.area == "quarters" and not F.spr.visible))
	sample.call("visit, I'm out", 2.0)
	at.call(0.1, func(): T._cross("r3"))
	at.call(0.8, func():
		ok.call("still there when I come back", F.mode == "visit" and F.spr.visible)
		T._shot("follow_room_back"))
	at.call(3.5, func():
		ok.call("time's up: she heads home", F.cid == "" and not T.walk.walking(kid, "home").is_empty(), "left %.1f cid '%s'" % [F.left, F.cid])
		one.call("heading home"))
	at.call(1.8, func(): T._shot("follow_leaving"); one.call("heading home"); T._cross("door"))
	at.call(0.6, func(): one.call("heading home"); T._cross("lounge"))
	sample.call("heading home", 2.0)
	at.call(0.1, func(): T._shot("follow_home_walk"); T.walk.finish_all("home"))
	at.call(1.6, func():
		var n := _npc_of("kagari")
		ok.call("her hub figure back, once", not n.is_empty() and count.call() == 1 and T.walk.walking(kid).is_empty(), "%d of her" % count.call())
		ok.call("in her own seat", not n.is_empty() and int(n["seat"]) == int(box.get("seat", -2)), "%s vs %s" % [n.get("seat", "-"), box.get("seat")])
		ok.call("memory noted", FileAccess.file_exists(CharMemory.path("kagari", "txt")) and FileAccess.get_file_as_string(CharMemory.path("kagari", "txt")).contains("in their room")))
	# --- typed: "come with me", then "you can head back" ---
	at.call(0.5, func(): open.call())
	at.call(1.5, func():
		CharChat._last_send = -100.0
		var c: CharChat = box["c"]
		c.submit("Come with me, I want to show you something.")
		ok.call("typed come: the request, her answer", c._follow_req == "come" and F.cid == "" and String(CharChat._history["kagari"][-1]["content"]) in LoungeFollow.LINES["start"], str(CharChat._history["kagari"][-1])))
	at.call(1.0, func(): T._shot("follow_typed_come"); T._close_panel())
	at.call(0.5, func():
		ok.call("closed: she follows", F.mine("kagari") and F.mode == "follow")
		one.call("typed come")
		open.call())
	at.call(1.5, func():
		var c: CharChat = box["c"]
		ok.call("chat while following: You can head back button, no Come", c._choices.has_node("FollowGo") and not c._choices.has_node("FollowCome"), str(says.call(c)))
		CharChat._last_send = -100.0
		c.submit("You can head back now, see you at dinner.")
		ok.call("typed go: the request", c._follow_req == "go"))
	at.call(1.0, func(): T._close_panel())
	at.call(0.5, func():
		ok.call("sent back: she walks home", F.cid == "" and not T.walk.walking(kid, "home").is_empty())
		one.call("sent back")
		T.walk.finish_all("home"))
	at.call(1.6, func(): ok.call("back in the hub", not _npc_of("kagari").is_empty() and count.call() == 1))
	# --- the button "You can head back" ---
	at.call(0.3, func(): F.start("kagari"))
	at.call(0.5, func(): open.call())
	at.call(1.2, func(): ((box["c"] as CharChat)._choices.get_node("FollowGo") as Button).pressed.emit())
	at.call(0.5, func():
		ok.call("button: You can head back", F.cid == "" and not T.walk.walking(kid, "home").is_empty())
		T.walk.finish_all("home"))
	# --- picked for a primed sortie while she's with me ---
	at.call(1.6, func():
		F.start("kagari")
		put.call(LobbyLayout.door_lane("lounge", "quarters", 120.0)))
	at.call(1.5, func():
		ok.call("following again", F.mine("kagari"))
		T._pick_mission("hunt_laser")
		T._host_prime(true)
		var picked: bool = T.mates.values().any(func(m): return String(m.get_meta("member", "")) == kid)
		if not picked:  # (not in the default WING: picked into it now)
			T._wing_pick(int(T._wing_slots()[0]), kid)
			picked = T.mates.values().any(func(m): return String(m.get_meta("member", "")) == kid)
		ok.call("primed, she's picked: not with me now", picked and F.cid == "", "picked %s cid '%s'" % [picked, F.cid])
		one.call("picked"))
	at.call(1.0, func(): T._shot("follow_picked"))
	sample.call("picked", 4.0)
	at.call(0.1, func():
		ok.call("can't come along now (the sortie)", F.can_start("kagari") != "", F.can_start("kagari"))
		print("ROMANCE FOLLOW %d checks, %d failed: %s" % [box["n"], (box["fails"] as Array).size(), str(box["fails"])])
		print("ROMANCE FOLLOW %s" % ("PASS" if (box["fails"] as Array).is_empty() else "FAIL")))
	at.call(1.0, func(): T.get_tree().quit())


static func _wipe(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		_wipe(dir + "/" + sub)
	for f in d.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
