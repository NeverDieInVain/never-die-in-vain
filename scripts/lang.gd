class_name Lang
extends RefCounted
## THE GAME'S LANGUAGE (the Developer 2026-12-16: "can you build a localisation template file?", "Yes, hook it up").
##
## A language is one .po file made from localisation/ndiv.pot (tools/localisation/make_template.py): res://localisation/<code>.po
## in the build, or <code>.po in the user-dropbox folder beside the exe, so a translator sees their work without a build (theirs
## wins). SETTINGS > GAMEPLAY > LANGUAGE; saved as [display] language. English needs no file and is the default.
##
## TEXT IS TRANSLATED AS IT'S SHOWN, NEVER BEFORE. The game's own strings stay English (missions compare them, saves and the net
## carry them). Two ways to the screen:
##   Label, Button, RichTextLabel.text, Label3D, tooltips: Godot asks the Book below for each by itself. Nothing to write.
##   draw_string() and what measures it: Lang.t("...") round the text. A text cut up before it's drawn (typed out, wrapped by
##     hand) goes through Lang.t() first, whole.
## One English word with two meanings: Lang.t("FACE", "paint brush"), or translation_context on a Button or Label; the template
## has the word a second time with that msgctxt (make_template.py CONTEXTS). A file without it: the plain entry. BETA is a class of
## theirs where the plain entry is one of ours: "TANK" the vehicle, Lang.t("TANK", Lang.BETA) the Tank-class; texts with gaps and counts too.
## Counts ("3 KILLS"): the code writes the English as ever; the template has both ends of it (make_template.py PLURALS), and the
## number on screen picks the file's msgstr[n] by its own Plural-Forms.
##
## WHAT t() FINDS, in order: the text itself; the same in capitals; a template it was made from ("BINGO FUEL  %d%%" for
## "BINGO FUEL  12%", {name} too; never one that swallows a column with a translation of its own), what filled it translated in
## turn; "LABEL: text" where both are known; its lines, or its columns (two spaces or more), one by one; its words without the marks round them ("// AUDIO"); a place and its distance ("POST 1.6 km"); its known ending ("Hotaru-1, " + a line). Anything else stays English.
##
## LIGHT: in English t() is one check and the Book doesn't exist. In another language each text is looked up once (_seen).
## Tests: --lang=<code>, --lang-dir=<dir>, --lang-missed=<file> (what stayed English, written at the end of the run).

const DIR := "res://localisation"
const LangCheck := preload("res://scripts/lang_check.gd")
const SEEN_MAX := 6000
const DEPTH := 3
const BETA := "beta"
const CTX := "\u0004"  # (between a context and its text, as gettext and Translation.get_message_list have it)

static var on := false
static var code := "en"
static var files := {}  # code -> path
static var strays: Array[String] = []  # .po files whose name is no language's (LangCheck says so)
static var missed := {}  # (--lang-missed)
static var _exact := {}
static var _upper := {}  # THE TEXT IN CAPITALS -> its translation, in capitals
static var _pats := {}  # a word -> the templates that hold it: [[template, its translation, letters, RegEx or null, a count's msgid or ""], ...]
static var _ctx := {}  # context + CTX + text -> its translation
static var _ctx_pats := {}  # context -> its templates, as in _pats
static var _counts: Translation  # the file itself, for its plural forms
static var _seen := {}
static var _book: Book
static var _home := ""  # the PC's own locale
static var _missed_file := ""
static var _word: RegEx
static var _spec: RegEx
static var _gap: RegEx
static var _mood: RegEx
static var _edge: RegEx
static var _rank: RegEx
static var _dist: RegEx
static var _paren: RegEx
static var _slot: RegEx  # "TAKA-2", "02", "LEAD 02": what stands before a pilot's callsign in a row
static var _dense: RegEx  # letters of the scripts that are written without spaces
static var _cuts := {}  # a run of them -> where it may be cut
static var _names := {}  # callsigns (uppercase): they stay as entered when they fill a template
static var _names_ready := false


## A callsign (a player's own, or one from the list): never translated when it fills a template's gap.
static func keep_name(s: String) -> void:
	var k := s.strip_edges().to_upper()
	if k != "":
		_names[k] = true


static func _read_names() -> void:
	if _names_ready:
		return
	_names_ready = true
	if FileAccess.file_exists("res://data/pilot_pool.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/pilot_pool.json"))
		if d is Dictionary:
			for c in d.get("callsigns", []):
				if c is Dictionary:
					keep_name(String(c.get("en", "")))


static func _kept_name(s: String) -> bool:
	_read_names()
	return _names.has(s.strip_edges().to_upper())


## Whose name it is, by itself (a roster row, who's on the radio): a callsign as it is ("BUNKER"), anybody else's as the file has it.
static func who(s: String) -> String:
	return s if not on or _kept_name(s) else t(s)


## Godot's way in: every Control's and Label3D's text comes through here while a language is on.
class Book extends Translation:
	func _get_message(src: StringName, context: StringName) -> StringName:
		var s := String(src)
		if context != &"":
			var c = Lang._ctx.get(String(context) + Lang.CTX + s)
			if c != null:
				return StringName(c)
		# (another thread: the plain lookup only, _seen is the main thread's)
		return StringName(Lang.t(s, String(context))) if OS.get_thread_caller_id() == OS.get_main_thread_id() else StringName(Lang._exact.get(s, s))


static func setup() -> void:
	_home = TranslationServer.get_locale()
	var want := String(Game.get_setting("display", "language", "en"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			want = a.get_slice("=", 1)
		elif a.begins_with("--lang-missed="):
			_missed_file = a.get_slice("=", 1)
	find()
	Game.get_tree().root.tree_exiting.connect(finish)
	if want != "en":
		use(want)


## The languages there are now (looked up again each time the setting is stepped: a file can be dropped in mid-game).
static func find() -> void:
	files.clear()
	strays.clear()
	var dirs := [DIR, MyMusic.dir]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang-dir="):
			dirs.append(a.get_slice("=", 1))
	for d: String in dirs:
		if d == "" or not DirAccess.dir_exists_absolute(d):
			continue
		for n in (ResourceLoader.list_directory(d) if d.begins_with("res://") else DirAccess.get_files_at(d)):
			if n.get_extension().to_lower() != "po":
				continue
			var c := TranslationServer.standardize_locale(n.get_basename().trim_prefix("ndiv").lstrip("_-. "))
			if c != "en" and TranslationServer.get_language_name(c.get_slice("_", 0)) != "":
				files[c] = d.path_join(n)
			elif c != "en":
				strays.append(d.path_join(n))


static func codes() -> Array:
	var out := files.keys()
	out.sort()
	return ["en"] + out


## "FRENCH", for the setting.
static func title(c := code) -> String:
	return "ENGLISH" if c == "en" else TranslationServer.get_locale_name(c).to_upper()


static func step(d: int) -> void:
	find()
	var all := codes()
	var i := maxi(all.find(code), 0)
	for k in all.size():  # (past a file that can't be read)
		i = posmod(i + d, all.size())
		if use(all[i]):
			break
	Game.save_setting("display", "language", code)


## The language as saved (SETTINGS > RESET TO DEFAULTS: SettingsRows.load_own).
static func load_settings() -> void:
	var c := String(Game.get_setting("display", "language", "en"))
	if c != code and not use(c):
		use("en")


## Puts a language on, at once. False: no such file, or nothing in it (the language stays as it was).
static func use(c: String) -> bool:
	var tr: Translation = null
	var plurals := {}
	if c != "en":
		if files.has(c):
			tr = _load(files[c], plurals)
		if tr == null or tr.get_message_count() == 0:
			LogBatch.out("LANGUAGE %s: no file, or nothing translated in it" % c)
			return false
	var t0 := Time.get_ticks_usec()
	if _book != null:
		TranslationServer.remove_translation(_book)
		_book = null
	for d: Dictionary in [_exact, _upper, _pats, _seen, _cuts, _ctx, _ctx_pats]:
		d.clear()
	_counts = null
	on = c != "en"
	code = c
	if on:
		_read(tr, plurals)
		_book = Book.new()
		_book.locale = c
		TranslationServer.add_translation(_book)
	TranslationServer.set_locale(c if on else _home)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.is_inside_tree():
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	LogBatch.out("LANGUAGE %s: %d texts, %.0f ms" % [c, _exact.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	return true


## The file, and the English plurals in it (msgid, its context in front -> msgid_plural: Godot keeps only the first). Godot refuses a whole file whose
## Plural-Forms line is missing or doesn't fit its msgstr[n]: that one is read again without its counts, and the log says so.
static func _load(path: String, plurals: Dictionary) -> Translation:
	var text := FileAccess.get_file_as_string(path)
	var tr := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Translation
	if not text.contains("\nmsgid_plural "):
		return tr
	text = text.replace("\r\n", "\n") + "\n"
	if tr != null:
		for m in RegEx.create_from_string("(?m)^(?:msgctxt (\".*\\n(?:\".*\\n)*))?msgid (\".*\\n(?:\".*\\n)*)msgid_plural (\".*\\n(?:\".*\\n)*)").search_all(text):
			plurals[(_unquote(m.get_string(1)) + CTX if m.get_string(1) != "" else "") + _unquote(m.get_string(2))] = _unquote(m.get_string(3))
		return tr
	text = RegEx.create_from_string("(?m)^msgid_plural .*\\n(?:\".*\\n)*(?:msgstr\\[\\d+\\].*\\n(?:\".*\\n)*)*").sub(text, "msgstr \"\"\n", true)
	text = RegEx.create_from_string("(?m)^\"Plural-Forms:[\\s\\S]*?\\\\n\"\\n").sub(text, "")
	var tmp := "user://lang_%d.po" % OS.get_process_id()
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return null
	f.store_string(text)
	f.close()
	tr = ResourceLoader.load(tmp, "", ResourceLoader.CACHE_MODE_IGNORE) as Translation
	DirAccess.remove_absolute(tmp)
	if tr != null:
		LogBatch.out("LANGUAGE its counts (msgid_plural) stay in English: the file's Plural-Forms line is missing, or doesn't match its msgstr[n]")
	return tr


static func _unquote(s: String) -> String:
	var out := ""
	for l in s.split("\n", false):
		out += l.strip_edges().trim_prefix("\"").trim_suffix("\"")
	return out.c_unescape()


static func _read(tr: Translation, plurals := {}) -> void:
	if _word == null:
		_word = RegEx.create_from_string("\\p{L}{2,}")
		_spec = RegEx.create_from_string("%%|%[-+0]*(?:\\d+|\\*)?(?:\\.\\d+)?[sdfcxX]|\\{\\w+\\}")
		_mood = RegEx.create_from_string("^\\[\\w+\\] ")
		_edge = RegEx.create_from_string("^([^\\p{L}\\d]*)(.*?)([^\\p{L}\\d.!?)%]*)$")
		_dist = RegEx.create_from_string("^(\\D*\\p{L}\\D*?)( +[-+]?\\d[\\d.]*(?: ?(?:m|km|s|%)|/\\d+)?)$")
		_rank = RegEx.create_from_string("^(1ST LT\\.|2ND LT\\.|CAPT\\.|COL\\.|CAPTAIN|CADET)( .+)$")
		_paren = RegEx.create_from_string("^(.+) (\\([^()]+\\))$")
		_gap = RegEx.create_from_string("\\n| {2,}")
		_slot = RegEx.create_from_string("^(?:LEAD )?(?:\\p{L}+-)?\\d{1,2}$")
	var made: Array = []
	var often := {}  # word -> templates with it
	var all := {}
	var unsafe := 0
	for m in tr.get_message_list():
		if String(m).contains(CTX):
			var src := String(m).get_slice(CTX, 1)
			var ctx := String(m).get_slice(CTX, 0)
			var own: Array = []
			if plurals.has(String(m)):
				var fits := _count_ok(tr, src, ctx)
				unsafe += 1 if fits < 0 else 0
				if fits > 0:
					for one: String in [src, plurals[String(m)]]:
						_template(own, {}, one.strip_edges(), "", src, ctx)
					_counts = tr
					_ctx_pats.get_or_add(ctx, []).append_array(own.map(func(e): return e[1]))
				continue
			var ours := String(tr.get_message(src, ctx))
			if ours != "" and _gaps(src) == _gaps(ours):
				_ctx[String(m)] = ours
				_template(own, {}, src, ours)
				_ctx_pats.get_or_add(ctx, []).append_array(own.map(func(e): return e[1]))
			elif ours != "":
				unsafe += 1
			continue
		if plurals.has(String(m)):
			var fit := _count_ok(tr, String(m))
			unsafe += 1 if fit < 0 else 0
			if fit > 0:
				for one: String in [String(m), plurals[String(m)]]:
					_template(made, often, one.strip_edges(), "", String(m))
				_counts = tr
			continue
		var d := String(tr.get_message(m))
		if String(m) == "" or d == "":
			continue
		all[String(m)] = d
		var mood := _mood.search(String(m))  # ("[happy] ...": the face is taken off before the line is shown)
		if mood != null:
			all[String(m).substr(mood.get_end())] = _mood.sub(d, "")
	for m: String in all.keys():  # (a piece of a longer text has a space at its end: found without it too)
		if not all.has(m.strip_edges()):
			all[m.strip_edges()] = String(all[m]).strip_edges()
		var cols := _gap.search_all(m.strip_edges())
		if cols.size() > 1 or m.strip_edges().contains("\n"):  # (a row of key hints, a page of lines: each on its own too, the game shows more or fewer of them)
			var a := _columns(m)
			var b := _columns(String(all[m]))
			for i in a.size() if a.size() == b.size() else 0:
				if not all.has(a[i]) and _word.search(_spec.sub(a[i], "", true)) != null:  # (never a bare number or "%s")
					all[a[i]] = b[i]
	for src: String in all:
		var dst: String = all[src]
		if _gaps(src) != _gaps(dst):  # (a translator's %d for our %s, or the gaps swapped: `% args` on it stops with "String formatting error: a number is required"; the English is shown instead)
			unsafe += 1
			continue
		_exact[src] = dst
		var up := src.to_upper()
		if up != src and not _upper.has(up):
			_upper[up] = dst.to_upper()
		_template(made, often, src, dst)
	if unsafe > 0:
		LogBatch.out("LANGUAGE %d texts kept in English: their %%s / %%d gaps don't match ours" % unsafe)
	for e in made:  # under its rarest word: few to try for any text
		var best: String = e[0][0]
		for w in e[0]:
			if often[w] < often[best]:
				best = w
		if not _pats.has(best):
			_pats[best] = []
		(_pats[best] as Array).append(e[1])


## One text with gaps in it, for _pats. count: the msgid of a counted one (its translation is picked by the number on screen).
static func _template(made: Array, often: Dictionary, src: String, dst: String, count := "", ctx := "") -> void:
	if not (src.contains("%") or src.contains("{")) or _spec.search(src) == null:
		return
	var words := {}
	var letters := 0
	for w in _word.search_all(_spec.sub(src, " ", true)):
		words[w.get_string()] = true
		letters += w.get_string().length()
	if letters < 3:
		return  # ("%s: %s" would be found in everything)
	for w in words:
		often[w] = int(often.get(w, 0)) + 1
	made.append([words.keys(), [src, dst, letters + (1 if count != "" else 0), null, count, ctx]])  # (+1: before "KILL%s" from an older template)


## A counted text's forms: 1 all there with our gaps, 0 not translated (or not all of it), -1 the gaps don't match.
static func _count_ok(tr: Translation, m: String, ctx := "") -> int:
	var seen := {}
	for n in 121:  # (every language's rule repeats within 100)
		seen[String(tr.get_plural_message(m, m, n, ctx))] = true
	if seen.has(""):
		return 0
	for d: String in seen:
		if _gaps(d) != _gaps(m):
			return -1
	return 1


## A text's printf gaps in order, by their letter (%5.1f -> f; %% and {name} left out): what `%` needs to match.
static func _gaps(s: String) -> String:
	var out := ""
	if s.contains("%"):
		for m in _spec.search_all(s):
			var g := m.get_string()
			if g.begins_with("%") and g != "%%":
				out += g.right(1)
	return out


static func _columns(s: String) -> Array:
	return Array(_gap.sub(s.strip_edges(), "\n", true).split("\n", false))


## The text in the language that's on (itself when there's nothing for it). ctx: which meaning of it, where English has one word
## for two (the template's msgctxt).
static func t(s: String, ctx := "") -> String:
	if not on or s.length() < 2:
		return s
	if ctx != "":
		var c = _ctx.get(ctx + CTX + s)
		if c != null:
			return c
		if _ctx_pats.has(ctx):
			var key := ctx + CTX + s
			if not _seen.has(key):
				_seen[key] = _in_context(s, _ctx_pats[ctx])
			if _seen[key] != "":
				return _seen[key]
	var hit = _seen.get(s)
	if hit != null:
		return hit
	var out := _find(s, 0)
	if _seen.size() >= SEEN_MAX:
		_seen.clear()
	_seen[s] = out
	_seen[out] = out  # (shown again by something that had it translated already)
	if _missed_file != "" and out == s and _word.search(s) != null:
		missed[s] = true
	return out


## A text with gaps or a count, in a context ("3 TANKS" on the hatch); "": the file has none for it.
static func _in_context(s: String, pats: Array) -> String:
	for p: Array in pats:
		if p[3] == null:
			p[3] = _regex(p[0])
		var m: RegExMatch = p[3].search(s)
		if m != null:
			return _filled(p, m, 0)
	return ""


## A text with its gaps filled after it's translated: for one with too few letters of its own to be known again once they're in
## ("TO %s   %s"). What goes in is translated too.
static func fill(s: String, with: Array) -> String:
	if not on:
		return s % with
	var d: String = _exact.get(s, s)  # (a translation that lost a %s: the English, never a broken line)
	return (d if _spec.search_all(d).size() == with.size() else s) % with.map(func(x): return t(x) if x is String else x)


## The same for words that may be somebody's own (a player's chat, an AI's answer): a text of ours from end to end, or as it is.
static func whole(s: String) -> String:
	return _find(s, DEPTH) if on else s


## A text cut where a line may end, for what wraps its lines by hand. A piece that had a space before it keeps it, so a line is
## the pieces put together: cur + piece, and piece.trim_prefix(" ") at the start of one. English is cut at its spaces (empties:
## as in String.split()). Thai, Chinese and Japanese have none: Godot's line rules say where, from the data that
## internationalization/locale/include_text_server_data puts in a build (without it: one long piece).
static func pieces(s: String, empties := true) -> PackedStringArray:
	if _dense == null:
		_dense = RegEx.create_from_string("[\\x{0E00}-\\x{0EFF}\\x{1000}-\\x{109F}\\x{1780}-\\x{17FF}\\x{2E80}-\\x{A4CF}\\x{F900}-\\x{FAFF}\\x{FF00}-\\x{FFEF}\\x{20000}-\\x{3FFFF}]")
	var dense := _dense.search(s) != null
	var out := PackedStringArray()
	var gap := ""
	for w in s.split(" ", empties):
		if dense and _dense.search(w) != null:
			for p: String in _cut(w):
				out.append(gap + p)
				gap = ""
		else:
			out.append(gap + w)
		gap = " "
	return out


static func _cut(w: String) -> PackedStringArray:
	if _cuts.has(w):
		return _cuts[w]
	var ts := TextServerManager.get_primary_interface()
	var r := ts.create_shaped_text()
	ts.shaped_text_add_string(r, w, Game.font.get_rids(), 16, {}, code if on else "")
	var out := PackedStringArray()
	var b := ts.shaped_text_get_line_breaks(r, 1.0, 0, TextServer.BREAK_WORD_BOUND)  # (a line 1 px wide: cut wherever it may be)
	for i in range(0, b.size() - 1, 2):
		out.append(w.substr(b[i], b[i + 1] - b[i]))
	ts.free_rid(r)
	if "".join(out) != w:
		out = PackedStringArray([w])
	if _cuts.size() >= 1000:
		_cuts.clear()
	_cuts[w] = out
	return out


static func _find(s: String, depth: int) -> String:
	if _exact.has(s):
		return _exact[s]
	var core := s.strip_edges()
	if core == "":
		return s
	if core.length() != s.length():
		var at := s.find(core)
		return s.left(at) + _find(core, depth) + s.substr(at + core.length())
	if _upper.has(s):
		return _upper[s]
	if _word.search(s) == null:
		return s
	var made := _from_template(s, depth)
	if made != s or depth >= DEPTH:
		return made
	var l := s.find(": ")  # "SAFE: what the setting does.  Applies at once.": both known, the second whole ("POD: TURN THE ...: ...": the 2nd ": ")
	for k in 3:
		if l < 1:
			break
		var head := s.left(l)
		if _exact.has(head) or _upper.has(head):
			var body := s.substr(l + 2)
			var got: String = _exact.get(body, "")
			if got == "":
				got = _from_template(body, depth + 1)
			if got != body:
				return String(_exact.get(head, _upper.get(head, head))) + ": " + got
		l = s.find(": ", l + 2)
	var gaps := _gap.search_all(s)
	if not gaps.is_empty():
		var out := ""
		var at := 0
		var pilot := false  # (the column after "TAKA-2" or "02": a callsign there is a name, "BUNKER" too)
		for g in gaps:
			var col := s.substr(at, g.get_start() - at)
			out += (col if pilot and _kept_name(col) else _find(col, depth + 1)) + g.get_string()
			pilot = _slot.search(col) != null
			at = g.get_end()
		var last := s.substr(at)
		return out + (last if pilot and _kept_name(last) else _find(last, depth + 1))
	var e := _edge.search(s)  # "// AUDIO", "> AUDIO": the words without the marks round them
	if e != null and e.get_string(2) != "" and e.get_string(2).length() < s.length():
		if e.get_string(1).ends_with("\"") and e.get_string(3).begins_with("\"") and _kept_name(e.get_string(2)):
			return s  # ("BUNKER" in quotes: a pilot's callsign, on their plaque or card)
		return e.get_string(1) + _find(e.get_string(2), depth + 1) + e.get_string(3)
	var b := _paren.search(s)  # "TYPE-79 SWORD (2H)"
	if b != null:
		var what := _find(b.get_string(1), depth + 1)
		if what != b.get_string(1):
			return what + " " + _find(b.get_string(2), depth + 1)
	var c := s.find(": ")  # "LOST: HEAD, L.ARM": its beginning, then what's listed after it
	if c > 0 and _exact.has(s.left(c + 1)):
		var rest := s.substr(c + 2)
		var got := _find(rest, depth + 1)
		if got == rest:
			got = ", ".join(Array(rest.split(", ")).map(func(x): return _find(x, depth + 1)))
		return String(_exact[s.left(c + 1)]) + " " + got
	var n := _dist.search(s)  # "POST 1.6 km": a place and how far; "TAKA 3/4": a flight and how many are left
	if n != null:
		var place := _find(n.get_string(1), depth + 1)
		if place != n.get_string(1):
			return place + n.get_string(2)
	var r := _rank.search(s)  # "2ND LT. CINDER"
	if r != null:
		return String(_exact.get(r.get_string(1), r.get_string(1))) + r.get_string(2)
	return _by_ending(s, depth)


static func _from_template(s: String, depth: int) -> String:
	var best: Array = []
	var got: RegExMatch
	var tried := {}
	# ("LASER HUNTER BADGE   <its Japanese>" isn't "LASER %s": a template of one column never takes a row where a column has its own)
	var row := false
	if depth < DEPTH and _gap.search(s) != null:
		for c in _columns(s):
			row = row or _exact.has(c) or _upper.has(c)
	for w in _word.search_all(s):
		var word := w.get_string()
		if tried.has(word) or not _pats.has(word):
			continue
		tried[word] = true
		for p: Array in _pats[word]:
			if not best.is_empty() and p[2] <= best[2]:
				continue
			if p[3] == null:
				p[3] = _regex(p[0])
			var m: RegExMatch = p[3].search(s)
			if m != null and not (row and _gap.search(p[0]) == null):
				best = p
				got = m
	if best.is_empty():
		return s
	return _filled(best, got, depth)


static func _filled(best: Array, got: RegExMatch, depth: int) -> String:
	# What filled the template, put into the translation's: {name} by its name, %s and %d in their order.
	var fills: Array = []
	var named := {}
	var n := -1  # the first number: the one that's counted
	var i := 1
	for f in _spec.search_all(best[0]):
		var k := f.get_string()
		if k == "%%":
			continue
		var v := got.get_string(i)
		i += 1
		if k.ends_with("s") or k.begins_with("{"):
			if not _kept_name(v):
				v = _find(v, depth + 1) if depth < DEPTH else v
		elif n < 0:
			n = absi(v.to_int())
		if k.begins_with("{"):
			named[k] = v
		else:
			fills.append(v)
	var dst: String = best[1] if best[4] == "" else String(_counts.get_plural_message(best[4], best[4], maxi(n, 0), best[5])).strip_edges()
	var out := ""
	var at := 0
	for f in _spec.search_all(dst):
		var k := f.get_string()
		out += dst.substr(at, f.get_start() - at)
		at = f.get_end()
		if k == "%%":
			out += "%"
		elif k.begins_with("{"):
			out += String(named.get(k, k))
		elif not fills.is_empty():
			out += String(fills.pop_front())
	return out + dst.substr(at)


static func _regex(src: String) -> RegEx:
	var out := "^"
	var at := 0
	for f in _spec.search_all(src):
		out += _plain(src.substr(at, f.get_start() - at))
		at = f.get_end()
		var k := f.get_string()
		if k == "%%":
			out += "%"
		elif k == "{body}":  # (a radio call's whole message, after the names: Radio._assemble)
			out += "([^\\n]{0,600}?)"
		elif k.begins_with("{") or k.ends_with("s") or k.ends_with("c"):
			out += "([^\\n]{0,90}?)"
		elif k.to_lower().ends_with("x"):
			out += "([0-9a-fA-F]+)"
		else:
			out += "( *[-+]?\\d+(?:\\.\\d+)?)"
	return RegEx.create_from_string(out + _plain(src.substr(at)) + "$")


static func _plain(s: String) -> String:
	var out := ""
	for c in s:
		out += ("\\" + c) if c in "\\^$.|?*+()[]{}" else c
	return out


## "Hotaru-1, weapons free! Light them up!": a name in front of a line there is a translation for.
static func _by_ending(s: String, depth: int) -> String:
	var at := s.find(" ")
	for k in 4:
		if at < 1:
			break
		if not s[at - 1] in ",.:!?":  # (a name and its comma, never half a sentence)
			at = s.find(" ", at + 1)
			continue
		var tail := s.substr(at + 1)
		var dst: String = _exact.get(tail, "")
		if dst == "" and tail.length() > 1:  # (the line's first word lost its capital after the name, or got one)
			dst = _exact.get(tail[0].to_upper() + tail.substr(1), _exact.get(tail[0].to_lower() + tail.substr(1), ""))
		if dst != "" and tail.contains(" "):
			return _find(s.left(at), depth + 1) + " " + dst
		at = s.find(" ", at + 1)
	return s


## The game is closing. The Book comes off first: Godot's own list of translations outlives the scripts, and a scripted one left in
## it crashed the exit. (--lang-missed: what was shown and stayed English is written here.)
static func finish() -> void:
	LangCheck.me.finish()
	if _book != null:
		TranslationServer.remove_translation(_book)
		_book = null
	if _missed_file == "":
		return
	var f := FileAccess.open(_missed_file, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(missed.keys().map(func(k): return String(k).c_escape())))
