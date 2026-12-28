class_name BarkRepeatTest
extends RefCounted
## -- --bark-repeat-test[=N[,old][,seed=S]]: how often a generated pilot's line (or theme) comes back
## (the Developer 2026-10-20: "I'm getting a lot of repeats about sleeping for a week"). Simulates N
## sorties (default 30) of one 3-pilot roster: each sortie asks PilotRadio.pick for a typical sortie's
## categories (SORTIE: the chatter, the distress, the reactions) from a random pilot of the three, and
## picks LULLS banter exchanges the way PilotRadio._banter does (theme, used this sortie, the memory).
## The memory is in memory only (never written). "old": the picking without the memory and themes (the
## before). Prints per category the takes and the worst repeat, then:
##   BARK REPEAT chatter: worst gap <g> sorties (<line>), max <k> times in any 10 sorties
##   BARK REPEAT sleep-a-week: heard in <x>/<N> sorties
##   BARK REPEAT theme clusters: <c> (a theme twice in one sortie's chatter / banter)
##   BARK REPEAT PASS|FAIL  (PASS: no chatter line back within ONCE_MIN_GAP sorties, sleep-a-week in <= 1/6 of
##   sorties, no theme cluster)

# (category, times a sortie): roughly what a LASERJAGD / S&D / THE CAPTAIN'S WING sortie asks for
const SORTIE := [["humour", 2], ["humour_reply", 1], ["quiet", 2], ["lull", 1], ["gripe", 1], ["tired", 1], ["home", 1],
	["relief", 2], ["more", 1], ["shock", 1], ["n_food", 1], ["n_drinks", 1], ["n_scared", 1], ["n_promise", 1],
	["onme", 3], ["panic", 1], ["c_hit", 3], ["c_ammo", 1], ["downed", 2], ["c_downed", 1], ["n_react_down", 2],
	["n_react_hit", 2], ["n_react_dead", 1], ["warning", 2], ["destroyers", 1], ["inside", 1], ["through", 1],
	["thanks", 2], ["grief", 1], ["wingdown", 1], ["c_grief", 1], ["x_surround", 1], ["x_jump", 1], ["ammo", 1]]
const LULLS := 4
const SLEEP_WEEK := "when we get back, i'm sleeping for a week. don't wake me unless there's food"


static func run(tree: SceneTree, arg: String) -> void:
	var n := 30
	var seed := 7
	for p in arg.split(","):
		if p.is_valid_int():
			n = int(p)
		elif p.begins_with("seed="):
			seed = int(p.substr(5))
	PilotRadio.mem_off = "old" in arg
	PilotRadio.mem_clear()
	var lines: Dictionary = PilotGen.pool()["lines"]
	var once := {}
	var crew := []
	var taken := {"voice": {}, "callsign": {}, "portrait": {}}
	for k in 3:
		var m := PilotGen.generate(seed, k, taken)
		taken["voice"][m["voice"]] = true
		taken["callsign"][m["callsign"]] = true
		crew.append(m)
	print("BARK REPEAT %d sorties, %s, crew %s" % [n, "OLD picking (no memory, no themes)" if PilotRadio.mem_off else "with the memory",
		crew.map(func(m): return "%s (%s, %s)" % [m["callsign"], m["voice"], m["pers"]])])
	var heard := {}  # text key -> [sortie, ...]
	var cat_of := {}
	var clusters := 0
	var cluster_ex := []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for s in n:
		PilotRadio._said.clear()
		PilotRadio._theme_now.clear()
		PilotRadio._mem_on = false
		var themes := {}
		var asks := []
		for e in SORTIE:
			for i in int(e[1]):
				asks.append(e[0])
		# (the lulls' exchanges, spread through the sortie)
		for i in LULLS:
			asks.insert(rng.randi() % (asks.size() + 1), "#banter")
		for cat in asks:
			if cat == "#banter":
				var ex := _exchange(lines, crew)
				if ex.is_empty():
					continue
				for part in ["a", "b", "c"]:
					if ex.has(part):
						var lid := PilotRadio.pick(crew[rng.randi() % 3], String(ex[part]))
						if lid != "":
							_note(heard, cat_of, lines, lid, s, "bt")
				var th := String(ex.get("theme", ""))
				if th != "":
					if themes.has(th):
						clusters += 1
						cluster_ex.append("%d:%s" % [s, th])
					themes[th] = true
				continue
			var who: Dictionary = crew[rng.randi() % 3]
			var lid := PilotRadio.pick(who, String(cat))
			if "trace" in arg and String(cat) in ["humour", "quiet"]:
				print("BARK TRACE s%d %s %s -> %s (age now %d)" % [s, who["callsign"], cat, lid, PilotRadio.mem_age("l", PilotRadio._key(String(lines[lid]["en"]))) if lid != "" else -1])
			if lid == "":
				continue
			_note(heard, cat_of, lines, lid, s, String(cat))
			var th := String(lines[lid].get("theme", ""))
			if th != "" and PilotRadio.once(String(cat)):
				if themes.has(th):
					clusters += 1
					cluster_ex.append("%d:%s" % [s, th])
				themes[th] = true
			once[String(cat)] = PilotRadio.once(String(cat))
	# per category: takes heard, the worst gap
	var by_cat := {}
	for k in heard:
		var c := String(cat_of[k])
		if not by_cat.has(c):
			by_cat[c] = []
		by_cat[c].append(k)
	var worst_gap := 999
	var worst_line := ""
	var worst_win := 0
	for c in by_cat:
		var gap := 999
		var gl := ""
		var win := 0
		for k in by_cat[c]:
			var ss: Array = heard[k]
			for i in range(1, ss.size()):
				if int(ss[i]) - int(ss[i - 1]) < gap:
					gap = int(ss[i]) - int(ss[i - 1])
					gl = k
			for i in ss.size():
				var w := 0
				for j in range(i, ss.size()):
					if int(ss[j]) - int(ss[i]) < 10:
						w += 1
				win = maxi(win, w)
		var chat: bool = c == "bt" or bool(once.get(c, false))
		print("BARK REPEAT cat %-14s %s %3d takes heard, worst gap %s, max %d in 10 sorties%s" % [c, "chatter " if chat else "distress", by_cat[c].size(),
			("%d sorties" % gap) if gap < 999 else "none", win, ("  (" + gl.left(60) + ")") if gl != "" else ""])
		if chat:
			if gap < worst_gap:
				worst_gap = gap
				worst_line = gl
			worst_win = maxi(worst_win, win)
	var sleep: Array = heard.get(SLEEP_WEEK, [])
	print("BARK REPEAT chatter: worst gap %s sorties (%s), max %d times in any 10 sorties" % [str(worst_gap) if worst_gap < 999 else "none", worst_line.left(70), worst_win])
	print("BARK REPEAT sleep-a-week: heard in %d/%d sorties" % [sleep.size(), n])
	print("BARK REPEAT theme clusters: %d %s" % [clusters, str(cluster_ex.slice(0, 8))])
	var ok := worst_gap >= PilotRadio.ONCE_MIN_GAP and sleep.size() * 6 <= n and clusters == 0
	print("BARK REPEAT %s" % ("PASS" if ok else "FAIL"))
	PilotRadio._mem_dirty = false  # (never written)
	tree.quit()


static func _note(heard: Dictionary, cat_of: Dictionary, lines: Dictionary, lid: String, s: int, cat: String) -> void:
	var k := PilotRadio._key(String(lines[lid]["en"]))
	if not heard.has(k):
		heard[k] = []
	if (heard[k] as Array).is_empty() or int(heard[k][-1]) != s:
		heard[k].append(s)
	cat_of[k] = cat


## A lull exchange as PilotRadio._banter picks one (ungated by the sortie's "when": the plain ones only).
static func _exchange(lines: Dictionary, crew: Array) -> Dictionary:
	var opts := []
	var weights := []
	for ex in PilotGen.pool().get("banter", []):
		if not ex.has("id") or ex.has("when"):
			continue
		var th := String(ex.get("theme", ""))
		if th != "" and PilotRadio._theme_now.has(th) and not PilotRadio.mem_off:
			continue
		var fits := false
		for a in crew:
			for b in crew:
				if a == b:
					continue
				if ex.has("a_pers") and not (a["pers"] in ex["a_pers"]):
					continue
				if ex.has("b_pers") and not (b["pers"] in ex["b_pers"]):
					continue
				if PilotRadio.pick(a, String(ex["a"]), false) == "" or PilotRadio.pick(b, String(ex["b"]), false) == "":
					continue
				fits = true
		if fits:
			opts.append([ex])
			weights.append(2.0 if ex.has("a_pers") else 1.0)
	if opts.is_empty():
		return {}
	var fw := PilotRadio.bt_fresh(opts, weights)
	var o: Array = fw[0]
	var ex: Dictionary = o[randi() % o.size()][0]
	if not PilotRadio.mem_off:
		PilotRadio._mem_mark("bt", String(ex["id"]))
		if String(ex.get("theme", "")) != "":
			PilotRadio._theme_now[String(ex["theme"])] = 0.0
			PilotRadio._mem_mark("th", String(ex["theme"]))
	return ex
