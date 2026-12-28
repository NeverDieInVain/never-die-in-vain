extends RefCounted
## A TRANSLATOR'S CHECK of their .po file (the Developer 2026-12-27: "Translation check"; what MODS does for a modder's mod):
## how much of the game it covers, and every line the game leaves in English and why, with its line number. SETTINGS > GAMEPLAY >
## TRANSLATION CHECK (SettingsRows "lang_check") is there when there's a translation to check: its value sums it up, a click
## opens the whole report, a text file (REPORT).
##
## The files are Lang.find()'s, and Lang.strays: a .po whose name is no language's. Read here with a small reader of its own:
## Godot's gives nothing at all for a file with one bad line, and never says which. It must hold to what Lang._read does with
## a text (the gaps, the counts); tools/lang_check_test.gd compares the two.
## "How much" is against the game's own template: the modding kit's ndiv.pot beside the game, the project's own from the project.
##
## Cost: nothing without a .po. With one, under a second on a worker the first time the row is shown, and again when the file changes.

signal changed  # a check is done

const REPORT := "user://translation_check.txt"
const MOST := 200  # lines of one kind in the report
const POTS := ["mods/MODDING_KIT/ndiv.pot"]  # (beside the exe)

static var me = new()

var files: Array = []  # what the last check found: [{file, code, bad, all, done, fuzzy, empty, missing, old, wrong: [[line, English, why]], broken: [[line, why]]}]
var _key := ""  # what it was made from: every file and when it was saved
var _task := -1
var _spec := RegEx.create_from_string("%%|%[-+0]*(?:\\d+|\\*)?(?:\\.\\d+)?[sdfcxX]|\\{\\w+\\}")  # (Lang._spec)


static func any() -> bool:
	return not Lang.files.is_empty() or not Lang.strays.is_empty()


## The check, up to date: started if a file is new or was saved since. False: not ready yet (changed says when).
func ready() -> bool:
	if _task != -1:
		return false
	var todo: Array = []
	for c: String in Lang.files:
		todo.append([Lang.files[c], c])
	for p: String in Lang.strays:
		todo.append([p, ""])
	var pot := _pot()
	var key := pot + str(todo.map(func(f): return [f[0], FileAccess.get_modified_time(f[0])]))
	if key == _key:
		return true
	_key = key
	_task = WorkerThreadPool.add_task(func(): _done.call_deferred(_check(todo, pot)), false, "translation check")
	return false


## The file the row sums up: the language that's on, else the first with something wrong, else the first.
func first() -> Dictionary:
	for f in files:
		if Lang.on and f.code == Lang.code:
			return f
	for f in files:
		if f.bad != "" or not f.wrong.is_empty():
			return f
	return {} if files.is_empty() else files[0]


## The report, opened in the player's own text editor.
func open_report() -> void:
	if not ready():
		return
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text().replace("\n", "\r\n"))
	f.close()
	OS.shell_open(ProjectSettings.globalize_path(REPORT))


func text() -> String:
	var out := PackedStringArray(["TRANSLATION CHECK, game version %s" % Version.number(), ""])
	for f in files:
		out.append("==== %s ====" % String(f.file).get_file())
		if f.bad != "":
			out.append("THE GAME CAN'T USE THIS FILE: %s" % f.bad)
			for b in f.broken:
				out.append("  line %d: %s" % b)
			out.append("")
			continue
		out.append("Translated: %d of %d texts (%s)." % [f.done, f.all, percent(f)])
		if f.missing > 0:
			out.append("New in the game, not in your file: %d. In Poedit: Translation > Update from POT file, with this version's ndiv.pot." % f.missing)
		if f.empty > 0:
			out.append("Not translated yet: %d." % f.empty)
		if f.fuzzy > 0:
			out.append("Marked \"needs work\" (fuzzy), so shown in English: %d. Check each one in Poedit and take the mark off." % f.fuzzy)
		if f.old > 0:
			out.append("No longer in the game: %d. They do no harm." % f.old)
		out.append("")
		if f.wrong.is_empty():
			out.append("No mistakes found.")
		else:
			out.append("MISTAKES: %d. Each of these is shown in English, or with something missing, until it's put right." % f.wrong.size())
			for w in f.wrong.slice(0, MOST):
				out.append("  line %d: \"%s\"" % [w[0], String(w[1]).c_escape().replace("\\'", "'").replace("\\\"", "\"")])
				out.append("      %s" % w[2])
			if f.wrong.size() > MOST:
				out.append("  ... and %d more" % (f.wrong.size() - MOST))
		out.append("")
	out.append("Saved your file again? Go out of SETTINGS > GAMEPLAY and back in: it's checked again. To see the change in the")
	out.append("game, switch LANGUAGE to English and back.")
	return "\n".join(out) + "\n"


## Never 100% with something left.
static func percent(f: Dictionary) -> String:
	return "%d%%" % (100 if f.done >= f.all else mini(99, floori(100.0 * f.done / maxf(1.0, f.all))))


func _done(got: Array) -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	files = got
	for f in files:
		LogBatch.out("LANGUAGE CHECK %s: %s" % [String(f.file).get_file(), f.bad if f.bad != "" else "%s translated, %d mistakes" % [percent(f), f.wrong.size()]])
	changed.emit()


## The game closes with a check still running: its worker is waited for.
func finish() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _pot() -> String:
	if not OS.has_feature("template"):
		return "res://localisation/ndiv.pot"
	for p in POTS:
		var at := OS.get_executable_path().get_base_dir().path_join(p)
		if FileAccess.file_exists(at):
			return at
	return ""


# --- on the worker ---

func _check(todo: Array, pot: String) -> Array:
	var ours := {}  # the game's texts: context + CTX + English
	if pot != "":
		for e in read(FileAccess.get_file_as_bytes(pot)).entries:
			if e.id != "":
				ours[_id(e)] = true
	return todo.map(func(f): return check(f[0], f[1], ours))


func check(path: String, code: String, ours: Dictionary) -> Dictionary:
	var out := {"file": path, "code": code, "bad": "", "all": 0, "done": 0, "fuzzy": 0, "empty": 0, "missing": 0, "old": 0, "wrong": [], "broken": []}
	if code == "":
		out.bad = "its name isn't a language code. Call it fr.po for French, pt_BR.po for Brazilian Portuguese."
		return out
	var got := read(FileAccess.get_file_as_bytes(path))
	out.broken = got.broken
	if got.bad != "":
		out.bad = got.bad
		return out
	var rule := ""
	var seen := {}
	for e in got.entries:
		if e.id == "":
			rule = String(e.strs.get(0, "")) if e.ctx == "" else rule
			continue
		var id := _id(e)
		if seen.has(id):
			out.wrong.append([e.line, e.id, "It's in the file twice (first on line %d)." % seen[id]])
			continue
		seen[id] = e.line
		if not ours.is_empty() and not ours.has(id):
			out.old += 1
			continue
		if e.fuzzy:
			out.fuzzy += 1
			continue
		var strs: Array = e.strs.values()
		if strs.is_empty() or strs.has(""):
			out.empty += 1
			continue
		var why := _wrong(e, rule)
		if why != "":
			out.wrong.append([e.line, e.id, why])
		if why == "" or why.begins_with("Shown"):
			out.done += 1
	out.all = seen.size() if ours.is_empty() else ours.size()
	if not ours.is_empty():
		out.missing = ours.keys().filter(func(k): return not seen.has(k)).size()
	if seen.is_empty():
		out.bad = "there's nothing in it."
	elif out.done == 0:
		out.bad = "nothing in it is translated yet."
	return out


static func _id(e: Dictionary) -> String:
	return String(e.ctx) + Lang.CTX + String(e.id)


## What's wrong with a translated text, "" for nothing. "Shown ...": it's used all the same.
func _wrong(e: Dictionary, rule: String) -> String:
	if e.cut:
		return "Shown only up to a \" inside it. Write that one as \\\"."
	if e.plural != "":
		var n := RegEx.create_from_string("nplurals\\s*=\\s*(\\d+)\\s*;\\s*plural\\s*=\\s*[^;\\s]").search(rule)
		if n == null:
			return "It's a count, and the file's Plural-Forms line is missing or isn't filled in (Poedit: Translation > Properties)."
		if int(n.get_string(1)) != e.strs.size():
			return "It has %d plural forms, and the file's Plural-Forms line says %s." % [e.strs.size(), n.get_string(1)]
	var want := _gaps(e.id)
	for s: String in e.strs.values():
		var have := _gaps(s)
		if have != want:
			return "The English has %s, the translation has %s: they must be the same, in the same order." % [_say(want), _say(have)]
	for s: String in e.strs.values():
		for m in _spec.search_all(e.id):
			if m.get_string().begins_with("{") and not s.contains(m.get_string()):
				return "Shown, but without %s: the game fills that in, so keep it exactly as it is." % m.get_string()
	return ""


## The % gaps in order, as Lang._gaps compares them: by their letter.
func _gaps(s: String) -> Array:
	var out := []
	for m in _spec.search_all(s) if s.contains("%") else []:
		var g: String = m.get_string()
		if g.begins_with("%") and g != "%%":
			out.append("%" + g.right(1))
	return out


static func _say(gaps: Array) -> String:
	return "none" if gaps.is_empty() else " ".join(gaps)


## A .po file, read: {entries: [{line, ctx, id, plural, strs: {n: text}, fuzzy}], bad, broken: [[line, why]]}. bad: the game
## can't read the file, and why; broken: where.
static func read(bytes: PackedByteArray) -> Dictionary:
	var out := {"entries": [], "bad": "", "broken": []}
	if bytes.is_empty():
		out.bad = "it's empty, or can't be opened."
		return out
	var text := bytes.get_string_from_utf8()
	if bytes.has(0) or text == "" or text.contains("\ufffd"):
		out.bad = "it isn't saved as UTF-8. Save it again with that encoding."
		return out
	var e := {}
	var part := ""  # what a "..." line on its own goes on with
	var form := 0
	var fuzzy := false
	var n := 0
	for raw in text.trim_prefix("\ufeff").split("\n"):
		n += 1
		var l := raw.strip_edges()
		if l == "":
			continue
		if l.begins_with("#"):
			if part == "strs":  # (a comment after a text: the next one's)
				_close(out, e)
				e = {}
				part = ""
			if l.begins_with("#,") and l.contains("fuzzy"):
				fuzzy = true
			continue
		var word := "" if l.begins_with("\"") else l.get_slice("\"", 0).strip_edges()
		if word != "":
			l = l.substr(l.find("\"")) if l.contains("\"") else ""
			if word in ["msgctxt", "msgid"] and (part == "strs" or part == ""):
				_close(out, e)
				e = {"line": n, "ctx": "", "id": "", "plural": "", "strs": {}, "fuzzy": fuzzy, "cut": false}
				fuzzy = false
			if e.is_empty():
				out.broken.append([n, "\"%s\" with no msgid before it" % word.left(40)])
				continue
			if word == "msgctxt" and part != "id":
				part = "ctx"
			elif word == "msgid" and part != "id":
				part = "id"
				e.line = n
			elif word == "msgid_plural" and part == "id":
				part = "plural"
			elif word == "msgstr" and part == "id":
				part = "strs"
				form = 0
			elif word.begins_with("msgstr[") and word.ends_with("]") and part in ["plural", "strs"] and word.substr(7, word.length() - 8).is_valid_int():
				part = "strs"
				form = int(word.substr(7, word.length() - 8))
			else:
				out.broken.append([n, "\"%s\" isn't expected here" % word.left(40)])
				continue
		elif part == "":
			out.broken.append([n, "text on its own, outside any entry"])
			continue
		var end := _end(l)
		if end < 0:
			out.broken.append([n, "the text has no \" at its end"])
			if part == "strs":
				e.strs[form] = ""
			continue
		if end < l.length() - 1:  # (Godot stops at it too, and goes on)
			e.cut = true
		var t := l.substr(1, end - 1)
		if t.contains("\\"):
			t = t.c_unescape()
		if part == "strs":
			e.strs[form] = String(e.strs.get(form, "")) + t
		else:
			e[part] += t
	_close(out, e)
	if not out.broken.is_empty():
		out.bad = "%d line%s in it can't be read, and one is enough to stop the whole file." % [out.broken.size(), "" if out.broken.size() == 1 else "s"]
		out.broken = out.broken.slice(0, MOST)
	return out


static func _close(out: Dictionary, e: Dictionary) -> void:
	if e.is_empty():
		return
	if e.strs.is_empty():
		out.broken.append([e.line, "a msgid with no msgstr after it"])
	out.entries.append(e)


## Where the text in "..." ends: its first " not written \". -1: nowhere.
static func _end(l: String) -> int:
	if not l.begins_with("\""):
		return -1
	var i := l.find("\"", 1)
	while i > 0:
		var back := 0
		while l[i - 1 - back] == "\\":
			back += 1
		if back % 2 == 0:
			return i
		i = l.find("\"", i + 1)
	return -1
