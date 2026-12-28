class_name CharDossier
## WHO YOU ARE: a character's private dossier (the Developer 2026-10-31: "a character sheet ... to
## summarise who they are, how they think, what they know"), read into their chat prompt after the
## persona (CharChat.system_prompt). About 2-4k characters under fixed headings: background, family
## and home, how they think, what drives them, fears and flaws, what they know and don't, the people
## around them, habits, how they talk.
##
## The named cast: data/dossiers/<key>.txt, written once by tools/gen_dossiers.py (the Developer can
## read and edit them). The generated pilots: user://dossiers/<key>.txt, written the first time you
## talk to one (ensure: one call through AiShare.request, kind "dossier", so a guest's goes through
## the host's relay), from data/dossier_prompt.txt: the same template the tool fills. Until it
## arrives the prompt simply goes without. A pilot's dossier goes when they die (CharMemory.forget_char).
## Keys: CharMemory.key_of (kurenai, s1, gen_<id>).

const DIR := "res://data/dossiers"
const PROMPT := "res://data/dossier_prompt.txt"
const MAX_CHARS := 5000
const MIN_CHARS := 400  # a shorter answer is a failed one

static var _cache := {}  # cid -> text ("" = none)
static var _asked := {}  # cid -> true: generation started this session


static func user_root() -> String:
	return Crash.test_path("test_dossiers") if Pilots.PILOT_FILE.contains("test_") else "user://dossiers"


static func path(cid: String) -> String:
	return "%s/%s.txt" % [user_root() if RomanceGen.is_gen(cid) else DIR, CharMemory.key_of(cid)]


static func text(cid: String) -> String:
	if not _cache.has(cid):
		var p := path(cid)
		_cache[cid] = FileAccess.get_file_as_string(p).strip_edges().substr(0, MAX_CHARS) if FileAccess.file_exists(p) else ""
	return String(_cache[cid])


static func prompt_block(cid: String) -> String:
	if CustomPilots.background(cid) != "":
		return ""  # (a player's own character: theirs is the background, and none is written)
	var t := text(cid)
	if t == "":
		ensure(cid)
		return ""
	return ("WHO YOU ARE (your own dossier: let it shape how you think and talk; never recite it or read it out as a list. "
		+ "It was written when you arrived: the notes further down are what's true now, and anyone they say has died is dead):\n%s") % t


## A generated pilot without one: write it now (once a session; it lands for the next reply).
static func ensure(cid: String) -> void:
	if not RomanceGen.is_gen(cid) or _asked.has(cid) or text(cid) != "" or AiShare.mode() == "off":
		return
	var p := gen_prompt(cid)
	var tree := Engine.get_main_loop() as SceneTree
	if p == "" or tree == null:
		return
	_asked[cid] = true
	AiShare.request(tree.root, [{"role": "user", "content": p.substr(0, AiShare.MAX_DOSSIER)}], "dossier", func(r: Dictionary):
		var t := String(r.get("text", "")).strip_edges()
		if t.length() < MIN_CHARS:
			LogBatch.out("CharDossier %s: generation failed (%s)" % [cid, String(r.get("error", "short answer"))])
			return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_root()))
		var f := FileAccess.open(path(cid), FileAccess.WRITE)
		if f == null:
			return
		f.store_string(t + "\n")
		f.close()
		_cache[cid] = t.substr(0, MAX_CHARS)
		LogBatch.out("CharDossier %s: written (%d chars)" % [cid, t.length()]))


## data/dossier_prompt.txt filled for this character (tools/gen_dossiers.py fills it the same way).
static func gen_prompt(cid: String) -> String:
	var tpl := FileAccess.get_file_as_string(PROMPT)
	var d := CharChat.data()
	var c: Dictionary = (d.get("characters", {}) as Dictionary).get(cid, {})
	if c.is_empty():
		c = PilotGen.chat_def(cid)
	if tpl == "" or c.is_empty():
		return ""
	var sh: Dictionary = c.get("sheet", {})
	var stats := PackedStringArray()
	var st: Dictionary = sh.get("stats", {})
	for k in st:
		stats.append("%s: %s" % [k, st[k]])
	var nm := String(sh.get("name", sh.get("callsign", cid.to_upper())))
	var card := "%s %s, callsign %s. %s %s" % [sh.get("rank", ""), nm, sh.get("callsign", "-"), sh.get("bio", ""), "; ".join(stats)]
	var age := int(st.get("AGE", "0")) if String(st.get("AGE", "")).is_valid_int() else 0
	var pm := RegEx.create_from_string("^\\(You are (\\d+) years old").search(String(c.get("persona", "")))
	if pm != null:
		age = int(pm.get_string(1))
	var fill := {"AGE": age_line(age), "WORLD": d.get("world", ""), "PRIMER": d.get("primer", ""), "NAME": nm, "SHEET": card, "PERSONA": c.get("persona", ""),
		"VOICE": ChatHooks.voice_block(cid), "HOME": ChatHooks.home_block(cid)}
	for k in fill:
		tpl = tpl.replace("{{%s}}" % k, String(fill[k]))
	return tpl


## ", 22 years old in 1998 (born 1976; born 3 years AFTER Kashgar fell...)": the sums done for the model
## (it put a 1976 birth before 1973's Kashgar). tools/gen_dossiers.py age_line says the same.
static func age_line(age: int) -> String:
	if age <= 0:
		return ""
	var b := 1998 - age
	var k := ("%d years old when the BETA took Kashgar in 1973" % (1973 - b)) if b < 1973 else (("born %d years AFTER Kashgar fell in 1973 (no memory of it, only of growing up in the war)" % (b - 1973)) if b > 1973 else "born the year Kashgar fell (1973)")
	return ", %d years old in 1998 (born %d; %s)" % [age, b, k]


## They died (CharMemory.forget_char): a generated pilot's dossier goes with them.
static func forget(cid: String) -> void:
	_cache.erase(cid)
	if RomanceGen.is_gen(cid) and FileAccess.file_exists(path(cid)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(cid)))
