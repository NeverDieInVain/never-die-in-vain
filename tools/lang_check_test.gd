extends SceneTree
## TRANSLATION CHECK (scripts/lang_check.gd) on files with known faults, and against what the game itself does with each text.
##   godot --headless --path . -s tools/lang_check_test.gd -- --settings-file=langcheck

var bad := 0


func _init() -> void:
	_run.call_deferred()


func ok(what: String, good: bool, more := "") -> void:
	bad += 0 if good else 1
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, more])


func _run() -> void:
	await process_frame
	var C: GDScript = load("res://scripts/lang_check.gd")
	var L: GDScript = load("res://scripts/lang.gd")
	var dir := "user://lang_check_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var head := "msgid \"\"\nmsgstr \"\"\n\"Content-Type: text/plain; charset=UTF-8\\n\"\n\"Plural-Forms: nplurals=2; plural=(n > 1);\\n\"\n\n"
	var body := "msgid \"SETTINGS\"\nmsgstr \"R\u00c9GLAGES\"\n\nmsgid \"BINGO FUEL  %d%%\"\nmsgstr \"CARBURANT  %s%%\"\n\n#, fuzzy\nmsgid \"AUDIO\"\nmsgstr \"SON\"\n\nmsgid \"BACK\"\nmsgstr \"\"\n\n" \
		+ "msgid \"Hello {name}\"\nmsgstr \"Bonjour\"\n\nmsgid \"%d KILL\"\nmsgid_plural \"%d KILLS\"\nmsgstr[0] \"%d TU\u00c9\"\nmsgstr[1] \"%d TU\u00c9S\"\n\nmsgid \"Say \\\"no\\\"\"\nmsgstr \"\"\n\"Dis \"\n\"\\\"non\\\"\"\n\nmsgid \"GONE FROM THE GAME\"\nmsgstr \"PARTI\"\n"
	var ours := {}
	for id in ["SETTINGS", "BINGO FUEL  %d%%", "AUDIO", "BACK", "Hello {name}", "%d KILL", "Say \"no\"", "NEW ONE"]:
		ours[L.CTX + id] = true
	var c: RefCounted = C.new()
	var made := {"good": head + body, "crlf": (head + body).replace("\n", "\r\n"), "norule": body, "badquote": head + body.replace("RÉGLAGES\"", "RÉGLAGES"), "innerquote": head + body.replace("RÉGLAGES", "RÉ\"GLAGES"),
		"twoforms": head.replace("nplurals=2", "nplurals=3") + body, "nomsgstr": head + "msgid \"A\"\n\n" + body, "loose": head + body + "\noops\n"}
	for k: String in made:
		var f := FileAccess.open(dir.path_join(k + ".po"), FileAccess.WRITE)
		f.store_string(made[k])
		f.close()
		var r: Dictionary = c.check(dir.path_join(k + ".po"), "fr", ours)
		var tr := ResourceLoader.load(dir.path_join(k + ".po"), "", ResourceLoader.CACHE_MODE_IGNORE) as Translation
		print("  %s: Godot %s; %s" % [k, "reads it" if tr != null else "refuses it", r])
		if k in ["good", "crlf"]:
			ok(k + ": counts", r.bad == "" and r.all == 8 and r.done == 4 and r.fuzzy == 1 and r.empty == 1 and r.missing == 1 and r.old == 1 and r.wrong.size() == 2)
			ok(k + ": the lines", r.wrong[0][0] == made[k].substr(0, made[k].find("BINGO")).count("\n") + 1, str(r.wrong))
			ok(k + ": Godot leaves the fuzzy one out too", String(tr.get_message("AUDIO")) == "", String(tr.get_message("AUDIO")))
			ok(k + ": the joined text", String(tr.get_message("Say \"no\"")) == "Dis \"non\"")
		elif k in ["norule", "twoforms"]:
			ok(k + ": the count is named", r.bad == "" and r.wrong.any(func(w): return String(w[2]).contains("Plural-Forms")), str(r.wrong))
		elif k == "innerquote":
			ok("innerquote: read as far as it", r.bad == "" and tr != null and String(tr.get_message("SETTINGS")) == "R\u00c9" and String(r.wrong[0][2]).contains("inside it"), str(r.wrong))
		else:
			ok(k + ": can't be read, and where", r.bad != "" and not r.broken.is_empty(), "%s %s" % [r.bad, r.broken])
	ok("a name that's no language", c.check(dir.path_join("good.po"), "", ours).bad != "")
	var u16 := FileAccess.open(dir.path_join("u16.po"), FileAccess.WRITE)
	u16.store_buffer((head + body).to_utf16_buffer())
	u16.close()
	ok("UTF-16", c.check(dir.path_join("u16.po"), "fr", ours).bad.contains("UTF-8"))
	# Against the game: a whole dummy language with every 40th text spoilt; what Lang keeps in English is what's listed.
	var src := FileAccess.get_file_as_string("res://recordings/lang/fr.po")
	var rows := src.split("\n")
	var spoilt := 0
	for i in rows.size():
		if rows[i].begins_with("msgstr \"") and rows[i].contains("%d") and i % 7 == 0:
			rows[i] = rows[i].replace("%d", "%s")
			spoilt += 1
	var fo := FileAccess.open(dir.path_join("de.po"), FileAccess.WRITE)
	fo.store_string("\n".join(rows))
	fo.close()
	var tpl := {}
	var t0 := Time.get_ticks_usec()
	var pot: Dictionary = C.read(FileAccess.get_file_as_bytes("res://localisation/ndiv.pot"))
	for e in pot.entries:
		if e.id != "":
			tpl[C._id(e)] = true
	var w: Dictionary = c.check(dir.path_join("de.po"), "de", tpl)
	print("LANG CHECK a whole language: %.0f ms, %d texts, %s" % [(Time.get_ticks_usec() - t0) / 1000.0, tpl.size(), C.percent(w)])
	ok("every spoilt text is found, and nothing else", spoilt > 20 and w.wrong.size() == spoilt, "%d spoilt, %d found" % [spoilt, w.wrong.size()])
	ok("the rest is all done", w.bad == "" and w.missing == 0 and w.old == 0 and w.done == w.all - spoilt, "%d of %d" % [w.done, w.all])
	L.files = {"de": dir.path_join("de.po")}
	L.strays = [dir.path_join("french.po")] as Array[String]
	ok("the game takes the file", L.use("de"))
	L.use("en")
	var me: RefCounted = C.me
	ok("not ready at once", not me.ready())
	await me.changed
	ok("ready after", me.ready() and me.files.size() == 2)
	print(me.text().left(1600))
	print("LANG CHECK TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad > 0 else 0)
