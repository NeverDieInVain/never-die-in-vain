extends Node
## The LANGUAGE system (scripts/lang.gd) against the dummy language (make_template.py --dummy). tools/lang_test.sh runs it.

const PaintEditor := preload("res://scripts/paint_editor.gd")

var bad := 0


func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_is("english: untouched", Lang.t("SETTINGS"), "SETTINGS")
	_is("english: no book", str(Lang._book), "<null>")
	_is("the dummy language goes on", str(Lang.use("fr")), "true")
	for c in [["an exact text", "⚠ ABOVE CEILING"], ["a rank and a name", "2ND LT. CINDER"], ["a template", "BINGO FUEL  12%"], ["marks round it", "// AUDIO"], ["columns", "SELF-DESTRUCT     EATEN ALIVE"],
			["two lines", "SELF-DESTRUCT\nEATEN ALIVE"], ["a place and how far", "SELF-DESTRUCT 1.6 km"], ["spaces kept", "  SELF-DESTRUCT "], ["a name in front", "Hotaru-1, weapons free! Light them up!"]]:
		var got := Lang.t(c[1])
		_ok(c[0], got != c[1] and got.contains("[") and not got.contains("%d"), "%s -> %s" % [c[1].c_escape(), got.c_escape()])
	_ok("the number goes in", Lang.t("BINGO FUEL  12%").contains("12%"), Lang.t("BINGO FUEL  12%"))
	_is("the template's own context", Lang.t("FACE", PaintEditor.SIZE_CTX), "[pâîňť břüŝĥ FÂĆĘ]")
	_is("the template's own counts", Lang.t("1 TARGET HIT") + Lang.t("3 TARGETS HIT") + Lang.t("[4] RECRUITMENT ..... 2 VACANCIES, the wing's candidates"), "[1 ŤÂŘĜĘŤ ĤÎŤ][3 ŤÂŘĜĘŤŜ ĤÎŤ][4] [ŘĘĆŘÜÎŤMĘŇŤ ..... 2 VÂĆÂŇĆÎĘŜ, ťĥę ŵîňĝ'ŝ ćâňďîďâťęŝ]")
	_is("no words: as it is", Lang.t("12:30 / 45%"), "12:30 / 45%")
	_is("not ours: as it is", Lang.t("xyzzy plugh"), "xyzzy plugh")
	_is("twice: the same", Lang.t(Lang.t("SELF-DESTRUCT")), Lang.t("SELF-DESTRUCT"))
	var l := Label.new()
	l.text = "SELF-DESTRUCT"
	add_child(l)
	_is("a Label's own text stays English", l.text, "SELF-DESTRUCT")
	_ok("a Label shows the language", l.atr(l.text).begins_with("["), l.atr(l.text))
	_is("a subtitle, Japanese and the language", Game.subtitle("ja\nSELF-DESTRUCT").get_slice("\n", 0), "SELF-DESTRUCT" if Game.subs != "en" else Lang.t("SELF-DESTRUCT"))
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		Lang.t("BINGO FUEL  %d%%" % i)
	print("LANG TEST 2000 new texts: %.1f us each" % ((Time.get_ticks_usec() - t0) / 2000.0))
	t0 = Time.get_ticks_usec()
	for i in 20000:
		Lang.t("SELF-DESTRUCT")
	print("LANG TEST seen before: %.2f us each" % ((Time.get_ticks_usec() - t0) / 20000.0))
	_meanings()
	_translator()
	await _names()
	Lang.use("en")
	_is("back to English", Lang.t("SELF-DESTRUCT") + l.atr(l.text), "SELF-DESTRUCTSELF-DESTRUCT")
	t0 = Time.get_ticks_usec()
	for i in 100000:
		Lang.t("SELF-DESTRUCT")
	print("LANG TEST in English: %.3f us each" % ((Time.get_ticks_usec() - t0) / 100000.0))
	_is("a missing file", str(Lang.use("de")), "false")
	# A speech bubble is as wide in any language.
	for c in [["English", "All pilots return to base now, the enemy is closing in on our line"], ["a long word", "x".repeat(70)], ["Thai", "นักบินทุกคนกลับฐานทันทีศัตรูกำลังเคลื่อนที่เข้าใกล้ฐานของเรา"],
			["Chinese", "所有飞行员立即返回基地，敌军正在接近我们的防线。机体损坏！"], ["Chinese, nowhere to cut", "—".repeat(3) + "ー".repeat(40)], ["Korean", "모든 조종사는 즉시 기지로 귀환하라 적이 접근하고 있다"]]:
		var rows := ChatBubble._wrap(c[1])
		var w := 0.0
		for r in rows:
			w = maxf(w, Game.font.get_string_size(r, HORIZONTAL_ALIGNMENT_LEFT, -1, ChatBubble.FS).x)
		_ok("a bubble in %s" % c[0], w > 60.0 and w <= 190.0 and "".join(rows).replace(" ", "") == String(c[1]).replace(" ", ""), "%.0f px  %s" % [w, "|".join(rows)])
	# Where a line may end (Lang.pieces), for what wraps its own lines.
	for c in ["RTB now,  the gate is open", " two  spaces ", ""]:
		for e in [true, false]:
			_is("cut at the spaces only", "|".join(Lang.pieces(c, e)), "| ".join(c.split(" ", e)))
	for c in [["Thai", "นักบินทุกคนกลับฐานทันที"], ["Chinese", "所有飞行员立即返回基地。机体损坏！"], ["Japanese", "全機、直ちに基地へ帰投せよ。"], ["mixed", "F-15 所有飞行员 RTB"]]:
		var cut := Lang.pieces(c[1])
		var starts := Array(cut).any(func(p: String) -> bool: return p.trim_prefix(" ").left(1) in ["。", "！", "、", "ั", "ี", "ิ", "ุ"])
		_ok("%s is cut, nothing lost, no line starts with a mark" % c[0], cut.size() > 2 and "".join(cut) == c[1] and not starts, "|".join(cut))
	print("LANG TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad > 0 else 0)


## A translator's report on 0.7.12's template: one word for a BETA and for something of ours, texts put together before they're
## looked up, a plain "20% fewer" taken for a gap. In the dummy language here; in a translator's file below.
func _meanings() -> void:
	for s in ["TANK", "TANKS", "DESTROYER", "SOLDIER", "3 TANKS", "1 TANK", "2 SOLDIERS"]:
		var ours := Lang.t(s)
		var theirs := Lang.t(s, Lang.BETA)
		_ok("%s: ours, and the BETA" % s, theirs.begins_with("[bê") or (theirs != ours and theirs.begins_with("[")), "%s | %s" % [ours, theirs])
	_ok("friendly IFVs", Lang.t("2 IFVs").begins_with("[2 "), Lang.t("2 IFVs"))
	_is("no BETA entry: the plain one", Lang.t("LASER", Lang.BETA), Lang.t("LASER"))
	for s in ["Try 20% fewer BETA", "100% suits most monitors. Try 125% on a laptop, 150% on a TV.", "ON", "NO", "CLOTHING", "Ready to fly.", "WORTH A LOOK", "// UNSAVED CHANGES", "OPENING", "FIGHT START",
			"CHEST ARMOUR 36%", "NOTHING AT THE HATCH", "9 mm PISTOL", "TYPE-79 SWORD (2H)", "AC TYPE 87 (HIP)", "NEXT: ACE  12/100 XP", "TOP CLASS", "1/3 FLAWLESS", "4 allied units", "THE SEAWALL: NO END"]:
		_ok("in the template: %s" % s, Lang.t(s) != s and Lang.t(s).contains("["), Lang.t(s))
	var plain := RegEx.create_from_string("[A-Za-z]{5,}")
	for id in ["pilot_comms", "pod_own_hand", "sword_cam", "aim_assist"]:
		var r := SettingsRows.row(id)
		var s := "%s: %s" % [r["label"], r["hint"]]
		_ok("a setting's line: %s" % id, plain.search(Lang.t(s)) == null, Lang.t(s))


## A translator's file (a report on 0.7.11's template): capitals, joined texts, a context, plural forms; one with its Plural-Forms
## line gone; one made from the template before contexts and plurals.
func _translator() -> void:
	var dir := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang-dir="):
			dir = a.get_slice("=", 1)
	var head := "msgid \"\"\nmsgstr \"\"\n\"Language: pl\\n\"\n\"Content-Type: text/plain; charset=UTF-8\\n\"\n"
	var rule := "\"Plural-Forms: nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<12 || n%100>14) \"\n\"? 1 : 2);\\n\"\n"  # (over two lines, as Poedit wraps it)
	var plain := ""
	for e in [["LASER %s", "LASEROWY %s"], ["Laser Hunter Badge", "Odznaka Łowcy Laserów"], ["Laser Hunter Badge, Silver", "Odznaka Łowcy Laserów, srebrna"], ["Ten Laser-class killed over your career.", "Dziesięć laserowych."],
			["%d kills", "zabójstwa: %d"], ["%d Laser-class", "laserowe: %d"], ["%s, %s (sortie %d)", "%s, %s (lot %d)"], ["FACE", "TWARZ"], ["SAFE", "BEZPIECZNIK"], ["LOST: ", "UTRACONO: "], ["HEAD", "GŁOWA"], ["TORSO", "TUŁÓW"]]:
		plain += "\nmsgid \"%s\"\nmsgstr \"%s\"\n" % e
	var fresh := "\nmsgid \"Awarded:\"\nmsgstr \"Przyznano:\"\n\nmsgctxt \"paint brush\"\nmsgid \"FACE\"\nmsgstr \"ŚCIANKA\"\n"
	for e in [["GIDS: %d EPISODE", "S", "GIDS: %d EPIZOD", "Y", "ÓW"], ["%d TANK", "S", "%d CZOŁG", "I", "ÓW"]]:
		fresh += "\n#, c-format\nmsgid \"%s\"\nmsgid_plural \"%s%s\"\nmsgstr[0] \"%s\"\nmsgstr[1] \"%s%s\"\nmsgstr[2] \"%s%s\"\n" % [e[0], e[0], e[1], e[2], e[2], e[3], e[2], e[4]]
	fresh += "\nmsgid \"%d event.\"\nmsgid_plural \"%d events.\"\nmsgstr[0] \"\"\nmsgstr[1] \"\"\nmsgstr[2] \"\"\n"  # (not translated yet)
	fresh += "\nmsgid \"First line.\\nSecond line.\"\nmsgstr \"Pierwszy.\\nDrugi wiersz.\"\n\nmsgid \"Does this.  And that.\"\nmsgstr \"Robi to.  I tamto.\"\n"
	fresh += "\n#, c-format\nmsgctxt \"beta\"\nmsgid \"%d TANK\"\nmsgid_plural \"%d TANKS\"\nmsgstr[0] \"%d CZO\"\nmsgstr[1] \"%d CZA\"\nmsgstr[2] \"%d CZY\"\n"
	var old := "\nmsgid \"GIDS: %d EPISODE%s\"\nmsgstr \"GIDS: EPIZODY %d%s\"\n"
	for f in [["pl", head + rule + plain + fresh], ["cs", head + plain + fresh], ["sk", head + plain + old], ["sl", (head + rule + plain + fresh + old).replace("\n", "\r\n")]]:
		var o := FileAccess.open(dir.path_join(f[0] + ".po"), FileAccess.WRITE)
		o.store_string(f[1])
		o.close()
	Lang.find()
	for code in ["pl", "sl"]:
		_is("%s goes on" % code, str(Lang.use(code)), "true")
		_is("%s: a name in capitals, by itself" % code, Lang.t("LASER HUNTER BADGE"), "ODZNAKA ŁOWCY LASERÓW")
		_is("%s: ... in its row" % code, Lang.t("LASER HUNTER BADGE   光線級狩猟章   x2"), "ODZNAKA ŁOWCY LASERÓW   光線級狩猟章   x2")
		_is("%s: ... with its tier" % code, Lang.t("LASER HUNTER BADGE, SILVER   光線級狩猟章（銀）"), "ODZNAKA ŁOWCY LASERÓW, SREBRNA   光線級狩猟章（銀）")
		_is("%s: the pattern still works" % code, Lang.t("LASER HEAD"), "LASEROWY GŁOWA")
		_is("%s: a brush's face" % code, Lang.t("FACE", PaintEditor.SIZE_CTX), "ŚCIANKA")
		_is("%s: a person's face" % code, Lang.t("FACE"), "TWARZ")
		_is("%s: a context it has no entry for" % code, Lang.t("SAFE", "xyzzy"), "BEZPIECZNIK")
		var b := Button.new()
		b.text = "FACE"
		b.translation_context = PaintEditor.SIZE_CTX
		add_child(b)
		_is("%s: a Button's context" % code, String(TranslationServer.translate(b.text, b.translation_context)) + "|" + String(TranslationServer.translate(b.text)), "ŚCIANKA|TWARZ")
		b.queue_free()
		var many := PackedStringArray()
		for n in [0, 1, 2, 5, 12, 21, 22]:
			many.append(Lang.t("GIDS: %d EPISODE%s" % [n, "" if n == 1 else "S"]))
		_is("%s: counts" % code, " / ".join(many), "GIDS: 0 EPIZODÓW / GIDS: 1 EPIZOD / GIDS: 2 EPIZODY / GIDS: 5 EPIZODÓW / GIDS: 12 EPIZODÓW / GIDS: 21 EPIZODÓW / GIDS: 22 EPIZODY")
		_is("%s: a count in a row" % code, Lang.t("HEAD   3 TANKS   1 TANK"), "GŁOWA   3 CZOŁGI   1 CZOŁG")
		_is("%s: a count of BETA" % code, Lang.t("1 TANK", Lang.BETA) + Lang.t("3 TANKS", Lang.BETA) + Lang.t("5 TANKS", Lang.BETA), "1 CZO3 CZA5 CZY")
		_is("%s: no BETA entry: the plain one" % code, Lang.t("3 events.", Lang.BETA) + Lang.t("HEAD", Lang.BETA), "3 events.GŁOWA")
		_is("%s: one line of a page of two" % code, Lang.t("Second line."), "Drugi wiersz.")
		_is("%s: a flight and how many are left" % code, Lang.t("HEAD 3/4"), "GŁOWA 3/4")
		_is("%s: a label and its text" % code, Lang.t("HEAD: Does this.  And that."), "GŁOWA: Robi to.  I tamto.")
		_is("%s: a count not translated yet" % code, Lang.t("3 events."), "3 events.")
		_is("%s: a list after its beginning" % code, Lang.t("LOST: HEAD, TORSO"), "UTRACONO: GŁOWA, TUŁÓW")
		var rec := {"def": {"name": "Laser Hunter Badge", "name_ja": "光線級狩猟章", "kind": "badge", "metal": "bronze", "emblem": "eye"}, "count": 1,
			"first": {"for": "Ten Laser-class killed over your career. (164 kills, 32 Laser-class)"}, "all": [{"date": "2026-12-16", "mission": "HEAD", "sortie": 5}, {"date": "2026-12-17", "mission": "TORSO", "sortie": 0}]}
		_is("%s: a badge's card" % code, _card(rec), "ODZNAKA ŁOWCY LASERÓW   光線級狩猟章|Dziesięć laserowych. (zabójstwa: 164, laserowe: 32)|Przyznano: 2026-12-16, GŁOWA (lot 5);  2026-12-17, %s" % Lang.t("2026-12-17, TORSO").trim_prefix("2026-12-17, "))
		var tag := HudLore.safe_word(Game.font, 14, HudLore.SAFE_MOST)
		var wide := Game.font.get_string_size(tag[0], HORIZONTAL_ALIGNMENT_LEFT, -1, tag[1]).x
		_ok("%s: SAFE's tag holds the word" % code, tag[0] == "BEZPIECZNIK" and wide <= tag[2] - 4.0 and tag[2] <= HudLore.SAFE_MOST, "%.1f px at %d in a tag of %.0f" % [wide, tag[1], tag[2]])
	_is("no Plural-Forms line: the rest goes on", str(Lang.use("cs")) + Lang.t("HEAD") + Lang.t("FACE", PaintEditor.SIZE_CTX), "trueGŁOWAŚCIANKA")
	_is("... its counts in English", Lang.t("GIDS: 3 EPISODES"), "GIDS: 3 EPISODES")
	_is("a file from before", str(Lang.use("sk")) + Lang.t("HEAD") + Lang.t("FACE", PaintEditor.SIZE_CTX), "trueGŁOWATWARZ")
	_is("... its counts as they were", Lang.t("GIDS: 3 EPISODES"), "GIDS: EPIZODY 3S")
	Lang.use("en")
	_is("English: a badge's card", _card({"def": {"name": "Laser Hunter Badge", "name_ja": "光", "kind": "badge", "metal": "bronze", "emblem": "eye"}, "count": 2, "first": {"for": "Ten. (164 kills, 32 Laser-class)"},
		"all": [{"date": "2026-12-16", "mission": "HEAD", "sortie": 5}, {"date": "2026-12-17", "mission": "TORSO", "sortie": 0}]}), "LASER HUNTER BADGE   光   x2|Ten. (164 kills, 32 Laser-class)|Awarded: 2026-12-16, HEAD (sortie 5);  2026-12-17, TORSO")
	_is("English: SAFE's tag as it was", str(HudLore.safe_word(Game.font, 14, HudLore.SAFE_MOST)), str(["SAFE", 14, 42.0]))


## GitHub issues 35, 36 and 37: a callsign that's also a word, CP's long calls to a picked flight, a briefing line that says Taka.
## A made-up Japanese file with one translation a text: every flight has to come out of that one.
func _names() -> void:
	var dir := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang-dir="):
			dir = a.get_slice("=", 1)
	var cs := Radio.callsigns()
	var calls: Dictionary = Mods.read_json("res://data/radio_flight_calls.json")["lines"]
	var brief := {}
	for l: Dictionary in Mods.read_json("res://data/briefing_lines.json")["lines"]:
		brief[String(l["id"])] = l
	var po := {"BUNKER": "掩体壕", "2nd Lt.": "少尉", "FLIGHT LEAD": "編隊長", "CP": "CP"}
	for k: String in cs["templates"]:
		po[String(cs["templates"][k]["en"])] = String(cs["templates"][k]["ja"])
	for k: String in cs["wings"]:
		po[String(cs["wings"][k]["en"])] = String(cs["wings"][k]["ja"])
	for d: Dictionary in [calls, {"a": brief["lh_b_open"], "b": brief["hl_b_open"], "c": brief["lj_b2"]}]:
		for k: String in d:
			po[String(d[k]["en"])] = String(d[k]["ja"])
	var text := "msgid \"\"\nmsgstr \"\"\n\"Content-Type: text/plain; charset=UTF-8\\n\"\n"
	for k: String in po:
		text += "\nmsgid \"%s\"\nmsgstr \"%s\"\n" % [k.c_escape(), String(po[k]).c_escape()]
	var o := FileAccess.open(dir.path_join("ja.po"), FileAccess.WRITE)
	o.store_string(text)
	o.close()
	Lang.find()
	var was := [Game.subs, Game.mission_id, Game.flight_callsign]
	Game.subs = "en"
	_is("ja goes on", str(Lang.use("ja")), "true")
	# 37: the newcomer's card, and the rows with a name after the slot
	_is("37: the word itself is translated", Lang.t("BUNKER") + Lang.t("SENSOR   BUNKER"), "掩体壕SENSOR   掩体壕")
	var b := Shown.new()
	b.steps = [{"cards": [{"callsign": "BUNKER", "rank": "2nd Lt.", "name": "Aoi Saeki", "lead": true}]}]
	await _drawn(b, b._welcome_cards)
	_ok("37: the card has the callsign as it is", b.texts.has("BUNKER") and not b.texts.has("掩体壕"), str(b.texts))
	_ok("37: ... its rank and FLIGHT LEAD translated", b.texts.has("少尉") and b.texts.has("編隊長"), str(b.texts))
	for s: String in ["TAKA-2  BUNKER", "02  BUNKER", "LEAD 02  BUNKER", "\"BUNKER\""]:
		_is("37: %s" % s, Lang.t(s), s)
	_is("37: who it is, by itself", Lang.who("BUNKER") + Lang.who("CP") + Lang.who("Shigure"), "BUNKERCPシグレ")
	# 36: every call, every flight
	Game.mission_id = "seawall"
	var t0 := Time.get_ticks_msec()
	var n := 0
	var plain: PackedStringArray = []
	for fl: String in Radio.flight_choices():
		if fl == "TAKA":
			continue
		Game.flight_callsign = fl
		var r := Radio.new()
		r._load_lines()
		for id: String in calls:
			if not r.CALLS.has(id):
				continue
			n += 1
			var got: String = r._subtitle(id, r._call(id)[1])
			if not got.contains(String(calls[id]["ja"])):
				plain.append("%s %s: %s" % [fl, id, got])
		r.free()
	_ok("36: CP's calls to a flight, all translated", n >= 400 and plain.is_empty(), "%d of %d not: %s" % [plain.size(), n, " | ".join(plain.slice(0, 3))])
	print("LANG TEST %d calls: %d ms" % [n, Time.get_ticks_msec() - t0])
	# 35: a briefing line that says Taka, as the picked flight reads it
	for c: Array in [["hunt_laser_horde", "lh_b_open", "SHIGURE", "シグレ小隊"], ["hunt_laser_horde", "lh_b_open", "VIPER", "バイパー小隊"], ["hunt_laser_horde", "lh_b_open", "TAKA", "タカ小隊"],
			["hive_landing", "hl_b_open", "SHIGURE", "シグレ小隊"], ["story_01", "lj_b2", "SHIGURE", "タカ、"]]:
		Game.mission_id = c[0]
		Game.flight_callsign = c[2]
		for lang: String in ["ja", "en"]:
			Lang.use(lang)
			var want: String = c[3] if lang == "ja" else (Radio.flight_en(c[2]) if c[0] != "story_01" else "Taka")
			var s := Shown.new()
			s.mission = {"id": c[0], "player_wing": "TAKA"}
			s.steps = [{"line": c[1]}]
			s._line = brief[c[1]]
			await _drawn(s, s._subtitles.bind(Rect2(0, 0, 740, 70)))
			_ok("35: %s as %s, %s" % [c[1], c[2], lang], s.sub.contains(want) and (want.contains("タカ") or want == "Taka" or not (s.sub.contains("タカ") or s.sub.contains("Taka"))), s.sub)
	# ... never in a step's own words: a newcomer may be called Taka
	Lang.use("en")
	Game.mission_id = "hunt_laser_horde"
	Game.flight_callsign = "SHIGURE"
	var own := Shown.new()
	own.mission = {"id": "hunt_laser_horde", "player_wing": "TAKA"}
	own.steps = [{"line": "welcome_1a", "ja": "タカ。", "en": "Welcome, Taka Mori."}]
	own._line = {"ja": "タカ。", "en": "Welcome, Taka Mori."}
	await _drawn(own, own._subtitles.bind(Rect2(0, 0, 740, 70)))
	_is("35: a newcomer's own name stays", own.sub, "Welcome, Taka Mori.")
	_is("35: Taka the word only", Radio.as_flight("Taka-4, Taka's at Takane. TAKA-1.", "SHIGURE"), "Shigure-4, Shigure's at Takane. SHIGURE-1.")
	Game.subs = was[0]
	Game.mission_id = was[1]
	Game.flight_callsign = was[2]


## Runs a drawing function of the briefing inside a real draw, and frees the screen after it.
func _drawn(b: Shown, what: Callable) -> void:
	b.step = 0
	b._boot = 100.0
	b.t = 100.0
	b._ui = Control.new()
	b._hud = Control.new()
	add_child(b._ui)
	add_child(b._hud)
	var on: Control = b._ui if what.get_method() == &"_welcome_cards" else b._hud
	on.draw.connect(what)
	on.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	b._ui.queue_free()
	b._hud.queue_free()
	b.queue_free()


## The briefing, noting what it puts on the screen.
class Shown extends BriefingScreen:
	var texts := []
	var sub := ""

	func _ready() -> void:
		pass

	func _txt(_ci: CanvasItem, _at: Vector2, s: String, _size: int, _col: Color, _width := -1.0, _align := HORIZONTAL_ALIGNMENT_LEFT, literal := false) -> void:
		texts.append(s if literal else Lang.t(s))

	func _sub_layout(full: String, w: float) -> TextParagraph:
		sub = full
		return super(full, w)


## An award's three lines in the uniform's close-up, as they're shown.
func _card(rec: Dictionary) -> String:
	var d := AwardsDisplay.new(null)
	var row := d._entry(rec)
	add_child(row)
	var out := PackedStringArray()
	for l: Label in row.find_children("*", "Label", true, false):
		out.append(l.atr(l.text) if l.can_auto_translate() else l.text)
	row.queue_free()
	d.free()
	return "|".join(out)


func _is(what: String, got: String, want: String) -> void:
	_ok(what, got == want, "got '%s', wanted '%s'" % [got.c_escape(), want.c_escape()])


func _ok(what: String, ok: bool, more: String) -> void:
	bad += 0 if ok else 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, more])
