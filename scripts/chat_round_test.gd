extends RefCounted
## The lounge chat / romance round of 2026-10-22, headless (test saves only):
##   -- --lounge-test-chatround=<case>:<dir> --chat-nokey [--chat-mock] --test-cast=MUFFIN:female,BISCUIT:male,MOCHI:female
##   hooks     ChatHooks: the TOPIC HOOKS block (at most 4, different categories), the voice card, the home, the
##             time of day; the topic memory (after_reply: RECENTLY USED / RECENT OPENINGS); the validator
##             (the forbidden word, a repeated opening, the vending machine unasked) and scrub; relative dates;
##             rank titles; the greetings about a fallen Zero wing pilot; the model setting (the test settings file)
##   menu      the TALK MENU: categories, numbered items (1-9 picks), NEW / said marks, Tab, ASK ABOUT and its
##             keyless answer, no overlap with the dialogue boxes; shots at 1280x720, 1920x1080, 2560x1440
##             (windowed only: --position 1900,600 --audio-driver Dummy)
##   gift      the DEV gift (no partner: one is made): they walk over, the keepsake scene, the photo unlocked,
##             the hangar's COCKPIT PHOTO panel (pick it, a place), the cockpit's photo node
##   approach  the partner comes over: a topic (LATER: owed), the owed one next (DECLINE: the cost), time (ACCEPT:
##             a date, they come along), a moment (ACCEPT: the chat carries on); the pacing (one a visit, cooldown)
## Prints CHATROUND <case> PASS|FAIL: <check> lines and CHATROUND <case> DONE <n> failed.

static func steps(L, kase: String) -> Array:
	return [[0.6, func(): _run(L, kase)]]


static func _until(L, cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await L.get_tree().create_timer(0.2).timeout
		t += 0.2
	return bool(cond.call())


static func _run(L, kase: String) -> void:
	var box := {"fails": 0}
	var ok := func(what: String, cond: bool, info := ""):
		print("CHATROUND %s %s: %s%s" % [kase, "PASS" if cond else "FAIL", what, ("   (%s)" % info) if info != "" and not cond else ""])
		if not cond:
			box["fails"] = int(box["fails"]) + 1
	ok.call("test saves only", Pilots.PILOT_FILE.contains("test_") and Pilots.ACCOUNT_FILE.contains("test_"), Pilots.PILOT_FILE)
	Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
	L._close_panel()
	L._enter()
	PilotGen.ensure()
	L._romance_test = "chatround"  # (LoungeRomance holds the test clock while someone walks over)
	match kase:
		"hooks":
			await _hooks(L, ok)
		"menu":
			await _menu(L, ok)
		"gift":
			await _gift(L, ok)
		"approach":
			await _approach(L, ok)
	print("CHATROUND %s DONE %d failed" % [kase, int(box["fails"])])
	L.get_tree().quit()


static func _gen(body: String) -> String:
	for m in PilotGen.generated():
		if String((m["look"] as Dictionary).get("body", "")) == body:
			return PilotGen.chat_id(m)
	return PilotGen.chat_id(PilotGen.generated()[0]) if not PilotGen.generated().is_empty() else ""


# --- hooks ---

static func _hooks(L, ok: Callable) -> void:
	Fallen.seed_test()
	var cid := _gen("male")
	ok.call("a generated pilot", cid != "", cid)
	var blk := ChatHooks.block(cid)
	print("CHATROUND hooks block:\n" + blk)
	var avail := blk.get_slice("AVAILABLE:", 1).get_slice("RECENTLY", 0).strip_edges().split("\n", false)
	var cats := {}
	for l in avail:
		cats[l.get_slice("[", 1).get_slice("]", 0)] = true
	ok.call("4 hooks, each a different category", avail.size() == ChatHooks.PICK and cats.size() == avail.size(), str(avail))
	ok.call("the block says: one hook, follow the pilot when specific", blk.contains("At most one hook") and blk.contains("answer THAT"))
	ok.call("a voice card for their temper", ChatHooks.voice_block(cid).begins_with("HOW YOU TALK"), ChatHooks.voice_key(cid))
	ok.call("a voice card for Kagari, none for the cast", ChatHooks.voice_block("kagari") != "" and ChatHooks.voice_block("s1") == "")
	var home := ChatHooks.home_of(cid)
	ok.call("a home town, the same every time", not home.is_empty() and ChatHooks.home_of(cid) == home, str(home))
	ok.call("the time of day (--chat-hour)", ChatHooks.hour() == 2 and ChatHooks.time_slot() == "late" and ChatHooks.time_line().contains("0200"), ChatHooks.time_line())
	# the topic memory
	var hooks: Array = ChatHooks._offered.get(cid, [])
	var h: Dictionary = hooks[0]
	var reply := "Hey you. Funny thing, %s, isn't it." % String(h["keys"][0]) if not (h["keys"] as Array).is_empty() else "Hey you."
	var used := ChatHooks.after_reply(cid, reply)
	ok.call("after_reply: the hook it used is remembered", used == String(h["id"]), "%s vs %s" % [used, h["id"]])
	var mem := CharMemory.load_mem(cid)
	ok.call("the memory record keeps it and the opening", (mem.get("recent_topics", []) as Array).size() == 1 and (mem.get("recent_openings", []) as Array).has("hey you. funny thing,"), JSON.stringify(mem.get("recent_openings", [])))
	var blk2 := ChatHooks.block(cid)
	ok.call("the next block lists it as RECENTLY USED and the opening", blk2.contains("RECENTLY USED") and blk2.contains(String(h["text"]).substr(0, 40)) and blk2.contains("\"hey you. funny thing,\""))
	var again := 0
	for i in 20:
		ChatHooks.pick(cid).map(func(x): return x)
		if (ChatHooks.pick(cid) as Array).any(func(x): return String(x["id"]) == String(h["id"])):
			again += 1
	ok.call("a used topic comes back rarely (%d / 20 picks)" % again, again <= 8)
	# the validator
	ok.call("check: the forbidden word", ChatHooks.check(cid, "We hit the nest at dawn.", "hi").contains("nest"))
	ok.call("check: a repeated opening", ChatHooks.check(cid, "Hey you. Funny thing, the rain.", "hi").contains("Begin differently"))
	ChatHooks._offered[cid] = []
	ok.call("check: the vending machine unasked; fine when the pilot asked", ChatHooks.check(cid, "The PEEPMASTER ate my coin.", "hi") != "" and ChatHooks.check(cid, "The PEEPMASTER ate my coin.", "Is the PEEPMASTER working?") == "")
	ok.call("check: a fine reply passes", ChatHooks.check(cid, "Rain again. The road to the hangars is soup.", "hi") == "")
	ok.call("scrub", ChatHooks.scrub("Two nests and a nest.") == "Two Hives and a Hive.", ChatHooks.scrub("Two nests and a nest."))
	ok.call("relative dates", CharChat.relative_dates("- %s: Flew X." % Time.get_date_string_from_system()) == "- today: Flew X.")
	ok.call("rank titles", PilotGen.rank_title("2ND LT.") == "2nd Lt." and PilotGen.rank_title("CAPT.") == "Capt.")
	# a fallen Zero wing pilot: the greetings that talk about her as if she's about are gone
	var hz := {}
	for m in PilotGen.living():
		if String(m.get("zero", "")) == "hayabusa":
			hz = m
	var lines := ["Hayabusa's been at the COFEFE again.", "Quiet tonight."]
	ok.call("greetings: Hayabusa fallen (seed_test): her line is dropped", hz.is_empty() and CharChat.alive_lines(lines) == ["Quiet tonight."], str(CharChat.alive_lines(lines)))
	# the whole prompt: the blocks, within the budget
	var c: CharChat = L._open_char_chat(cid, "Hey.", null)
	var sp := c.system_prompt()
	ok.call("the prompt: voice, home, how to answer, hooks, rules; no real dates; within budget (%d)" % sp.length(),
		sp.contains("HOW YOU TALK") and sp.contains("YOUR HOME") and sp.contains("HOW TO ANSWER") and sp.contains("TOPIC HOOKS") and sp.contains("RULES")
		and RegEx.create_from_string("20\\d\\d-\\d\\d-\\d\\d").search(sp) == null and sp.length() <= CharChat.PROMPT_BUDGET + 200)
	ok.call("no '2 Nd Lt.' in the persona", not sp.contains(" Nd Lt") and not sp.contains(" St Lt"))
	L._close_panel()
	# the model setting (the test settings file)
	ok.call("the model: the default", CharChat.model() == CharChat.MODEL, CharChat.model())
	CharChat.cycle_model(1)
	ok.call("SETTINGS > AI CHAT MODEL cycles (%s)" % CharChat.model(), CharChat.model() == String(CharChat.MODEL_CHOICES[1][0]))
	CharChat.cycle_model(-1)
	ok.call("and back", CharChat.model() == CharChat.MODEL)


# --- menu ---

static func _rect(c: Control) -> Rect2:
	return c.get_global_rect()


static func _menu(L, ok: Callable) -> void:
	Fallen.seed_test()
	var sizes := [Vector2i(1280, 720)]
	if DisplayServer.get_name() != "headless":
		sizes += [Vector2i(1920, 1080), Vector2i(2560, 1440)]
	for sz in sizes:
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_size(sz)
			await L.get_tree().create_timer(0.6).timeout
		var vs: Vector2 = L.get_viewport().get_visible_rect().size
		# dating Kagari: every category on offer
		Pilots.me["romance"] = {"with": "kagari", "stage": "dating", "since": Time.get_date_string_from_system(), "level": 1, "asked": Time.get_date_string_from_system(), "sorties_together": 1, "dating_at": 0}
		var c: CharChat = L._open_char_chat("kagari", "Hey, you.", null)
		await L.get_tree().create_timer(1.2).timeout
		var items := c._choices.get_children().filter(func(b): return not b.is_queued_for_deletion() and not bool(b.get_meta("header", false)))
		var heads := c._choices.get_children().filter(func(b): return bool(b.get_meta("header", false))).map(func(b): return (b as Button).text)
		print("CHATROUND menu %s: headers %s, items %s" % [sz, str(heads), str(items.map(func(b): return (b as Button).text))])
		ok.call("%s: categories TALK / ROMANCE / LEAVE" % [sz], heads.has("TALK") and heads.has("ROMANCE") and heads.has("LEAVE"), str(heads))
		ok.call("%s: every together topic on offer (more than the old row's 3)" % [sz], items.size() >= 8, str(items.size()))
		var numbered := items.filter(func(b): return int(b.get_meta("key", 0)) > 0)
		ok.call("%s: items numbered 1-9" % [sz], numbered.size() == mini(9, items.filter(func(b): return not (b as Button).disabled).size()) and int(numbered[0].get_meta("key", 0)) == 1)
		ok.call("%s: NEW marks on options not chosen yet" % [sz], items.any(func(b): return (b.get_node("Tag") as Label).text == "NEW"))
		var menu: Control = c.get_node("TalkMenu")
		var mr := _rect(menu)
		var hr := _rect(c._her_box)
		var me := _rect(c._me_box)
		if DisplayServer.get_name() == "headless":  # (no real window: the layout by its anchors)
			mr = Rect2(Vector2(menu.anchor_left, menu.anchor_top), Vector2(menu.anchor_right - menu.anchor_left, menu.anchor_bottom - menu.anchor_top))
			hr = Rect2(Vector2(c._her_box.anchor_left, c._her_box.anchor_top), Vector2(c._her_box.anchor_right - c._her_box.anchor_left, c._her_box.anchor_bottom - c._her_box.anchor_top))
			me = Rect2(Vector2(c._me_box.anchor_left, c._me_box.anchor_top), Vector2(c._me_box.anchor_right - c._me_box.anchor_left, c._me_box.anchor_bottom - c._me_box.anchor_top))
			vs = Vector2.ONE
		ok.call("%s: the menu clear of both dialogue boxes, inside the window" % [sz], not mr.intersects(hr) and not mr.intersects(me) and Rect2(Vector2.ZERO, vs).encloses(mr),
			"menu %s her %s me %s" % [mr, hr, me])
		L._shot("chat_menu_%dx%d" % [sz.x, sz.y])
		if sz == sizes[0]:
			# 1: the first topic, keyless (topic answer); the topic dims with a tick
			var first := String((numbered[0] as Button).text)
			ok.call("key 1 picks the first item", c.pick_option(1))
			await L.get_tree().create_timer(4.0).timeout
			var again := c._choices.get_children().filter(func(b): return not b.is_queued_for_deletion() and (b as Button).text == first)
			ok.call("the said topic is dimmed with a tick", not again.is_empty() and (again[0].get_node("Tag") as Label).text == "✓", first)
			c._show_tab("LOG")
			ok.call("Tab pages: LOG shows the backlog, OPTIONS hidden", c._backlog.visible and not c._menu_scroll.visible)
			c._show_tab("OPTIONS")
			await L.get_tree().create_timer(3.2).timeout
		L._close_panel()
		Pilots.me.erase("romance")
		# a generated pilot: ASK ABOUT from their home, sortie, losses
		var gc := _gen("female")
		var g: CharChat = L._open_char_chat(gc, "Hey.", null)
		await L.get_tree().create_timer(1.0).timeout
		var gheads := g._choices.get_children().filter(func(b): return bool(b.get_meta("header", false))).map(func(b): return (b as Button).text)
		var fam := g._choices.get_children().filter(func(b): return (b as Button).text.begins_with("Your family"))
		ok.call("%s: ASK ABOUT for a generated pilot, with their home town" % [sz], gheads.has("ASK ABOUT") and not fam.is_empty(), str(gheads))
		if sz == sizes[0] and not fam.is_empty():
			(fam[0] as Button).pressed.emit()
			await L.get_tree().create_timer(3.5).timeout
			var last: Array = CharChat._history.get(gc, [])
			ok.call("ASK ABOUT's keyless answer comes from their home", not last.is_empty() and String(last[-1]["content"]).begins_with("Last I heard") and not String(last[-1]["content"]).contains("Last I heard? You"), JSON.stringify(last.slice(-1)))
		L._shot("chat_menu_gen_%dx%d" % [sz.x, sz.y])
		L._close_panel()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(1280, 720))
		await L.get_tree().create_timer(0.6).timeout
	# the approach's reply (accept / later / decline) in the menu, and the hangar's photo panel (shots)
	var gc2 := _gen("female")
	var a: CharChat = L._open_char_chat(gc2, "", null, Callable(), {"scene": [["shy", "Hey. Got a minute? There's something on my mind."], ["serious", "My family... a younger brother on a refugee train toward Nagoya."]]})
	await _until(L, func(): return not a._scene, 20.0)
	a.offer_choices([["ApproachYes", "Sure. Talk to me.", CharChat.PINK, func() -> bool: return false],
		["ApproachLater", "Can it wait? Later, I promise.", CharChat.DIM, func() -> bool: return false], ["ApproachNo", "Not now.", CharChat.DIM, func() -> bool: return false]])
	await L.get_tree().create_timer(0.8).timeout
	ok.call("the approach's three replies, numbered", a._choices.has_node("ApproachYes") and int(a._choices.get_node("ApproachNo").get_meta("key", 0)) == 3)
	L._shot("approach_reply")
	L._close_panel()
	KeepsakePhoto.grant(gc2, "test")
	KeepsakePhoto.grant("kagari", "test")
	KeepsakePhoto.choose(KeepsakePhoto.key_of(gc2), "wall")
	L._liv = Pilots.livery()
	L._photo_panel()
	await L.get_tree().create_timer(1.0).timeout
	L._shot("hangar_photo_panel")
	L._close_panel()


# --- gift ---

static func _gift(L, ok: Callable) -> void:
	ok.call("no partner, no photos", Romance.mine().is_empty() and KeepsakePhoto.owned().is_empty())
	L.romance.debug_gift()
	var cid := String(Romance.mine().get("with", ""))
	ok.call("the DEV gift made a partner (dating, the host's claim)", cid != "" and Romance.stage_with(cid) == "dating" and String(Romance.claim_of(cid).get("state", "")) == "dating", cid)
	var came: bool = await _until(L, func(): return L.panel is CharChat, 90.0)
	ok.call("they walked over and the chat opened (%s)" % L.romance._came_as, came)
	L._shot("gift_scene")
	var got: bool = await _until(L, func(): return not KeepsakePhoto.owned().is_empty(), 60.0)
	var id := KeepsakePhoto.key_of(cid)
	ok.call("the keepsake scene played and the photo is an account unlock", got and Pilots.has_unlock(id) and KeepsakePhoto.info(id).get("cid", "") == cid, str(KeepsakePhoto.owned()))
	ok.call("no longer due", Romance.keepsake_due() == "")
	await L.get_tree().create_timer(1.0).timeout
	L._close_panel()
	L._liv = Pilots.livery()
	L.tsf_term._tsf_panel("cockpit")  # (THE TSF HANGAR, its COCKPIT tab: the photo and pinup)
	var pb = L.panel.find_child("CockpitPhoto", true, false)
	ok.call("the TSF terminal has COCKPIT PHOTO (none chosen)", pb != null and (pb as Button).text.begins_with("NONE"), str(pb.text if pb else ""))
	(pb as Button).pressed.emit()
	await L.get_tree().create_timer(0.3).timeout
	var pick = L.panel.find_child("Photo_" + id.replace(":", "_"), true, false)
	ok.call("the photo panel lists it", pick != null)
	(pick as Button).pressed.emit()
	await L.get_tree().create_timer(0.3).timeout
	ok.call("picked: in the cockpit, by the screen", String(KeepsakePhoto.chosen().get("id", "")) == id and String(KeepsakePhoto.chosen().get("place", "")) == "wall")
	var hi = L.panel.find_child("Place_high", true, false)
	(hi as Button).pressed.emit()
	await L.get_tree().create_timer(0.3).timeout
	ok.call("placed HIGH UP", String(KeepsakePhoto.chosen().get("place", "")) == "high")
	L._shot("gift_photo_panel")
	var n := KeepsakePhoto.build_3d()
	ok.call("the cockpit's photo node: frame, picture, caption at the chosen place", n != null and n.get_child_count() >= 3 and n.position.is_equal_approx(KeepsakePhoto.PLACES["high"]["at"]))
	if n != null:
		n.free()
	ok.call("saved with the pilot (test file)", (JSON.parse_string(FileAccess.get_file_as_string(Pilots.PILOT_FILE)) as Dictionary).get("cockpit_photo", {}).get("place", "") == "high")
	# The COCKPIT PINUP row (scripts/cockpit_pinup.gd): the Captain's by default; an unlocked cover can be picked, or none.
	L._close_panel()
	Pilots.grant_unlock(CockpitPinup.UNLOCK_PREFIX + "yashiro", "test")
	L.tsf_term._tsf_panel("cockpit")  # (THE TSF HANGAR, its COCKPIT tab: the photo and pinup)
	var pk = L.panel.find_child("Pinup_kurenai", true, false)
	ok.call("COCKPIT PINUP: the Captain's by default", pk != null and (pk as Button).text.begins_with(">") and CockpitPinup.chosen() == "kurenai", str(pk.text if pk else ""))
	var py = L.panel.find_child("Pinup_yashiro", true, false)
	ok.call("COCKPIT PINUP lists an unlocked cover", py != null)
	if py != null:
		(py as Button).pressed.emit()
		await L.get_tree().create_timer(0.3).timeout
	ok.call("COCKPIT PINUP picked Yashiro (account, test file)", CockpitPinup.chosen() == "yashiro" and String((JSON.parse_string(FileAccess.get_file_as_string(Pilots.ACCOUNT_FILE)) as Dictionary).get("cockpit_pinup", "")) == "yashiro")
	var pn = L.panel.find_child("Pinup_none", true, false)
	if pn != null:
		(pn as Button).pressed.emit()
		await L.get_tree().create_timer(0.3).timeout
	ok.call("COCKPIT PINUP: none", CockpitPinup.chosen() == "")
	L._close_panel()


# --- approach ---

static func _approach(L, ok: Callable) -> void:
	var cid: String = L.romance.debug_partner()
	ok.call("a partner (DEV)", cid != "" and Romance.level_of(cid) >= 1, cid)
	var lr: LoungeRomance = L.romance
	ok.call("pacing: not before APPROACH_FIRST", lr._approach_t < LoungeRomance.APPROACH_FIRST or lr._approached)
	# a topic: LATER
	lr.debug_approach("topic")
	var came: bool = await _until(L, func(): return L.panel is CharChat and (L.panel as CharChat)._choices.has_node("ApproachLater"), 90.0)
	ok.call("a topic: they came over, the replies offered (accept / later / decline)", came and (L.panel as CharChat)._choices.has_node("ApproachYes") and (L.panel as CharChat)._choices.has_node("ApproachNo"))
	L._shot("approach_topic")
	ok.call("their prompt knows why they came over", came and (L.panel as CharChat).system_prompt().contains("YOU CAME OVER TO THEM"))
	if came:
		((L.panel as CharChat)._choices.get_node("ApproachLater") as Button).pressed.emit()
	await L.get_tree().create_timer(2.0).timeout
	ok.call("LATER: they're owed it, and remember", Romance.mine().get("approach_owed") is Dictionary and CharMemory.load_mem(cid)["events"].any(func(e): return String(e).contains("said later")))
	ok.call("pacing: one a visit, then the cooldown", lr._approached and lr._approach_cooldown(Romance.mine()) == "")  # (owed: free again)
	L._close_panel()
	# the owed one, next: DECLINE
	lr._linger = 0.0
	await _until(L, func(): return lr._her == null, 40.0)
	lr.debug_approach("any")
	came = await _until(L, func(): return L.panel is CharChat and (L.panel as CharChat)._choices.has_node("ApproachNo"), 90.0)
	ok.call("the owed topic comes back (\"you said later\")", came and bool(lr._plan.get("owed", false)), JSON.stringify(lr._plan))
	var mood_before := PilotMood.state_of(cid)["v"] as float
	if came:
		((L.panel as CharChat)._choices.get_node("ApproachNo") as Button).pressed.emit()
	await L.get_tree().create_timer(2.0).timeout
	var mood_after := PilotMood.state_of(cid)["v"] as float
	ok.call("DECLINE: a small cost (mood %.2f -> %.2f, closeness %d), remembered" % [mood_before, mood_after, int(Romance.mine().get("closeness", 0))],
		mood_after < mood_before and int(Romance.mine().get("closeness", 0)) < 0 and not Romance.mine().has("approach_owed")
		and CharMemory.load_mem(cid)["events"].any(func(e): return String(e).contains("brushed you off")))
	L._close_panel()
	lr._linger = 0.0
	await _until(L, func(): return lr._her == null, 40.0)
	# time: ACCEPT -> a date, they come along
	var dates := Romance.dates_of(Romance.mine())
	lr.debug_approach("time")
	came = await _until(L, func(): return L.panel is CharChat and (L.panel as CharChat)._choices.has_node("ApproachYes"), 90.0)
	if came:
		((L.panel as CharChat)._choices.get_node("ApproachYes") as Button).pressed.emit()
	var closed: bool = await _until(L, func(): return L.panel == null, 10.0)
	ok.call("TIME + ACCEPT: a date recorded (%d -> %d), the chat closes" % [dates, Romance.dates_of(Romance.mine())], came and closed and Romance.dates_of(Romance.mine()) == dates + 1)
	var fl := LoungeFollow.current()
	ok.call("and they come along with you", fl != null and fl.mine(cid))
	L._shot("approach_time_follow")
	if fl != null and fl.mine(cid):
		fl.send_home()
	await L.get_tree().create_timer(1.0).timeout
	lr._linger = 0.0
	await _until(L, func(): return lr._her == null, 40.0)
	# a moment: ACCEPT -> the chat carries on (keyless: their follow-up)
	lr.debug_approach("moment")
	came = await _until(L, func(): return L.panel is CharChat and (L.panel as CharChat)._choices.has_node("ApproachYes"), 90.0)
	if came:
		((L.panel as CharChat)._choices.get_node("ApproachYes") as Button).pressed.emit()
	await L.get_tree().create_timer(4.0).timeout
	var hist: Array = CharChat._history.get(cid, [])
	ok.call("MOMENT + ACCEPT: you said yes and they carried on", came and hist.size() >= 2 and String(hist[-2]["content"]) == String(LoungeRomance.APPROACH_ACCEPT["moment"]), JSON.stringify(hist.slice(-2)))
	L._close_panel()
	# pacing: after an approach this visit, the roll doesn't fire again
	lr._approach_t = 999.0
	lr._approach_roll_t = 0.0
	lr._approach_tick(0.1)
	ok.call("pacing: no second approach this visit", lr._answer == "")
	var r := Romance.mine()
	ok.call("pacing: cooldown until a sortie is flown", lr._approach_cooldown(r) == "cooldown")
	Pilots.me["flown"] = PilotRanks.flown(Pilots.me) + 1
	ok.call("a sortie later: free again", lr._approach_cooldown(r) == "")
