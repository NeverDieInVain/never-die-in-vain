class_name Awards
extends RefCounted
## AWARDS (the Developer 2026-11-04, docs/awards.md; data/awards.json): ribbons, badges and commendations, the
## post-mission recognition beside the commissary's chits and the Beta-Bash cards. Never wearable cosmetics and never
## power: an award changes nothing in a sortie. ONE shared judge for every mission (a new operation is one entry in
## the data's "operations").
##   * Judged on each player's own debrief (main.gd _award_rewards -> debrief): every co-op player on their own
##     machine from their own row of the debrief (kills, rounds, hits, Laser-class, Destroyer-class, blade kills, who
##     came home) plus this machine's own tally (`sortie`: the Fort-class it brought down, the Heavy Laser-class it
##     killed, noted by FortClass / HeavyLaser on the machine whose round or blade did it).
##   * Kept on the PILOT (user://pilot.json "awards": [{id, date, mission, mid, sortie, for}], "award_stats": the
##     lifetime counts the badges read). A pilot who dies takes them along: the Hall of Heroes entry carries them
##     (Pilots.finish_mission). The sortie's history entry carries the ids (SortiesFlown.build).
##   * Ribbons and badges: a debrief line. A commendation (or the Unit Citation): the award ceremony in the hangar
##     corridor on the way home (scripts/awards_ceremony.gd, via Pilots.last_mission["ceremony"]).
##   * Shown on the uniform display in your quarters (scripts/awards_display.gd).
## Tests: --awards-test forces a sortie result with a commendation and several ribbons (debrief() fakes it).

const PATH := "res://data/awards.json"
const GRADES := ["D", "C", "B", "A", "S"]
const METALS := {"bronze": Color(0.72, 0.47, 0.25), "silver": Color(0.80, 0.82, 0.86), "gold": Color(0.93, 0.76, 0.30)}
static var _d := {}
static var _defs := {}  # id -> its definition (operations' tiers expanded; a chain's tiers share its first's stripes)
static var _order: Array = []  # every id, by precedence
## This machine's own tally this sortie (FortClass, HeavyLaser): {"fort": n, "heavy_laser": n}. Reset as a mission starts.
static var sortie := {}
## The last debrief's verdict: {"ids": [...], "ceremony": {...} or {}} (main.gd hands the ceremony to the lobby).
static var last := {}


static func data() -> Dictionary:
	if _d.is_empty():
		var j = Mods.read_json(PATH) if FileAccess.file_exists(PATH) else null
		_d = j if j is Dictionary else {"awards": {}, "operations": {}, "op_tiers": []}
	return _d


static func defs() -> Dictionary:
	if not _defs.is_empty():
		return _defs
	var d := data()
	for id in d.get("awards", {}):
		_defs[id] = (d["awards"][id] as Dictionary).duplicate(true)
	var tiers: Array = d.get("op_tiers", [])
	for op in d.get("operations", {}):
		var o: Dictionary = d["operations"][op]
		var title := String(o["name"]) if String(o["name"]).begins_with("THE ") else "OPERATION: " + String(o["name"])
		title = String(o.get("title", title))
		for i in tiers.size():
			var n := int(tiers[i][0])
			_defs["op_%s_%d" % [op, n]] = {"kind": "ribbon", "chain": "op_" + op, "tier": i + 1, "device": String(tiers[i][1]), "prec": 50,
				"name": "%s Ribbon" % String(o["name"]).capitalize() + ("" if n == 1 else ", %d sorties" % n), "name_ja": String(o.get("name_ja", "")) + "従軍記章",
				"desc": ("Took part in %s." % title) if n == 1 else ("Took part in %d sorties of %s." % [n, title]),
				"stripes": o.get("stripes", []), "rule": "ops", "op": op, "n": n}
	for id in _defs:  # (a chain's later tiers: its first tier's stripes)
		var e: Dictionary = _defs[id]
		if e.has("chain") and not e.has("stripes"):
			for id2 in _defs:
				if String(_defs[id2].get("chain", "")) == String(e["chain"]) and _defs[id2].has("stripes"):
					e["stripes"] = _defs[id2]["stripes"]
					break
	_order = _defs.keys()
	_order.sort_custom(func(a, b): return [int(_defs[a]["prec"]), int(_defs[a].get("tier", 0)), a] < [int(_defs[b]["prec"]), int(_defs[b].get("tier", 0)), b])
	return _defs


static func def(id: String) -> Dictionary:
	return defs().get(id, {})


static func order() -> Array:
	defs()
	return _order


static func is_ceremonial(id: String) -> bool:
	var e := def(id)
	return String(e.get("kind", "")) == "commendation" or bool(e.get("ceremony", false))


static func op_of(mid: String) -> String:
	var ops: Dictionary = data().get("operations", {})
	for op in ops:
		if mid in (ops[op].get("missions", []) as Array):
			return op
	return ""


static func reset_sortie() -> void:
	sortie = {}
	last = {}


## This machine's own credit this sortie (a Fort-class brought down, a Heavy Laser-class killed).
static func note(stat: String, n := 1) -> void:
	sortie[stat] = int(sortie.get(stat, 0)) + n
	LogBatch.out("AWARDS tally %s +%d (this sortie %d)" % [stat, n, int(sortie[stat])])


static func grade_rank(g: String) -> int:
	return GRADES.find(g)


# --- the judge (pure) ---

## What a finished sortie earned. c: the sortie's facts (debrief() builds it): mid, alive, ejected, crippled, secs,
## completed, victory, grade, kills, lasers, destroyers, blade, fort, heavy_laser, shots, hits, others ([{alive, kills,
## name}] the rest of the flight), clean (no misconduct), life (lifetime counts after this sortie), op_count (this
## operation's sorties after it), survived (sorties survived after it). held: ids the pilot already holds. Returns ids:
## ribbons and badges once each (the highest tier and every tier under it); at most ONE commendation (the most senior
## earned), and the Unit Citation, every time they're earned again.
static func judge(c: Dictionary, held: Dictionary) -> Array:
	var out: Array = []
	var others: Array = c.get("others", [])
	var lost := others.filter(func(o): return not bool(o.get("alive", true))).size()
	var kills := int(c.get("kills", 0))
	var avg := 0.0
	for o in others:
		avg += float(o.get("kills", 0))
	avg = avg / maxf(1.0, float(others.size()))
	var alive := bool(c.get("alive", false))
	var base := alive and bool(c.get("completed", false)) and bool(c.get("clean", true))
	var grade := String(c.get("grade", ""))
	var dd := defs()
	var hit := func(id: String) -> bool:
		var e: Dictionary = dd[id]
		match String(e.get("rule", "")):
			"ops":
				return op_of(String(c.get("mid", ""))) == String(e["op"]) and int(c.get("op_count", 0)) >= int(e["n"])
			"sortie":
				return int(c.get(String(e["stat"]), 0)) >= int(e["n"])
			"life":
				return int((c.get("life", {}) as Dictionary).get(String(e["stat"]), 0)) >= int(e["n"])
			"first_sortie":
				return alive
			"eight_minutes":
				return alive and float(c.get("secs", 0.0)) >= float(e.get("secs", 480))
			"wound":
				return alive and (bool(c.get("ejected", false)) or bool(c.get("crippled", false)))
			"marksman":
				var sh := int(c.get("shots", 0))
				return sh >= int(e["shots"]) and kills >= int(e["kills"]) and float(c.get("hits", 0)) / maxf(1.0, float(sh)) >= float(e["acc"])
			"long_service":
				return alive and int(c.get("survived", 0)) >= int(e["n"])
			"comm_third":
				return base and not others.is_empty() and kills >= int(e["kills"]) and float(kills) >= float(e["x_avg"]) * maxf(avg, 1.0)
			"comm_steadfast":
				return base and lost >= int(e["lost"]) and kills >= int(e["kills"])
			"unit_citation":
				return alive and bool(c.get("victory", false)) and bool(c.get("clean", true)) and grade in (e["grades"] as Array) \
					and others.size() + 1 >= int(e["flight"]) and lost == 0
		return false
	var third: bool = dd.has("comm_third") and hit.call("comm_third")
	var steady: bool = dd.has("comm_steadfast") and hit.call("comm_steadfast")
	var comm := ""
	if dd.has("comm_first") and third and steady and kills >= int(dd["comm_first"]["kills"]) and grade_rank(grade) >= grade_rank(String(dd["comm_first"]["min_grade"])):
		comm = "comm_first"
	elif dd.has("comm_second") and base and ((third and steady) or (third and grade in (dd["comm_second"]["grades"] as Array))):
		comm = "comm_second"
	elif steady:
		comm = "comm_steadfast"
	elif third:
		comm = "comm_third"
	for id in order():
		var e: Dictionary = dd[id]
		if String(e.get("kind", "")) == "commendation":
			if id == comm:
				out.append(id)
			continue
		if id == "unit_citation":
			if hit.call(id):
				out.append(id)
			continue
		if not held.has(id) and hit.call(id):
			out.append(id)
	return out


# --- the debrief (main.gd) ---

## Judge this machine's player on the debrief (main.gd _award_rewards), write the record, put the lines on the
## debrief; the ceremony is kept in `last` for the way home (to_lobby). Returns the ids earned.
static func debrief(main) -> Array:
	last = {}
	if Pilots.me.is_empty() or Pilots.is_stand_in() or not Pilots.persona.is_empty():
		return []
	var forced := "--awards-test" in OS.get_cmdline_user_args()
	var mine: Array = []
	var others: Array = []
	for r in main.hud.results:
		if int(r[0]) == Net.my_slot:
			mine = r
		else:
			others.append({"alive": bool(r[2]), "kills": int(r[3]), "name": String(r[1]), "slot": int(r[0])})
	if mine.is_empty():
		return []
	var g: Dictionary = main.hud.grade
	var gid := String(g.get("id", ""))
	var grade := String(main.sortie_final.get("grade", main.mission_data.get("sortie_tier", "")))
	var mc = main.get("misconduct")
	var clean := true
	if mc != null:
		var rec: Dictionary = (mc.rec as Dictionary).get(Net.my_slot, {})
		clean = not mc.locked and not mc.relieved and int(rec.get("warnings", 0)) == 0 and int(rec.get("civ_kills", 0)) == 0 and int(rec.get("army_cas", 0)) == 0
	var p = main.get("player")
	var c := {"mid": String(main.mission_data.get("id", Game.mission_id)), "alive": bool(mine[2]), "ejected": String(mine[8]) == "EJECTED",
		"crippled": p != null and p.has_method("crippled") and bool(p.crippled()), "secs": float(main.mission_t),
		"completed": bool(g.get("completed", false)), "victory": gid == MissionStatus.VICTORY, "grade": grade,
		"kills": int(mine[3]), "shots": int(mine[4]), "hits": int(mine[5]), "lasers": int(mine[10]) if mine.size() > 10 else 0,
		"destroyers": int(mine[11]) if mine.size() > 11 else 0, "blade": int(mine[12]) if mine.size() > 12 else 0,
		"fort": int(sortie.get("fort", 0)), "heavy_laser": int(sortie.get("heavy_laser", 0)), "others": others, "clean": clean}
	if forced:
		c = force_ctx(c)
		others = c["others"]
	var me: Dictionary = Pilots.me
	var st: Dictionary = me.get("award_stats", {})
	for k in ["kills", "lasers", "destroyers", "blade", "fort", "heavy_laser"]:
		st[k] = int(st.get(k, 0)) + int(c.get(k, 0))
	if bool(c["alive"]):
		st["survived"] = int(st.get("survived", 0)) + 1
	var op := op_of(String(c["mid"]))
	var ops: Dictionary = st.get("ops", {})
	if op != "":
		ops[op] = int(ops.get(op, 0)) + 1
	st["ops"] = ops
	me["award_stats"] = st
	c["life"] = st
	c["op_count"] = int(ops.get(op, 0))
	c["survived"] = int(st.get("survived", 0))
	var held := {}
	for a in me.get("awards", []):
		held[String(a.get("id", ""))] = true
	var ids := judge(c, held)
	var mname := String(main.mission_data.get("name", c["mid"]))
	var list: Array = me.get("awards", [])
	# The sortie's number: their "sorties" as it'll be shown once this one's counted (Pilots.finish_mission, on the way home:
	# completed ones only), never "flown", which failed ones raise too (a player 2026-12-23: "sortie 101" before their 101st).
	var counts: bool = gid in [MissionStatus.VICTORY, MissionStatus.PYRRHIC] and (bool(mine[2]) or not Causality.for_you()) and not (mc != null and mc.relieved)
	var n := int(me.get("sorties", 0)) + (1 if counts else 0)
	var cer := ""
	for id in ids:
		list.append({"id": id, "date": Time.get_date_string_from_system(), "mission": mname.substr(0, 48), "mid": String(c["mid"]).substr(0, 40),
			"sortie": n, "for": _for_text(id, c)})
		if cer == "" and is_ceremonial(id):
			cer = id
	me["awards"] = list
	Pilots.save_pilot()
	last = {"ids": ids, "ceremony": {}}
	if cer != "" and bool(c["alive"]):
		var fallen: Array = others.filter(func(o): return not bool(o["alive"])).map(func(o): return String(o["name"]))
		var mean := 0.0
		for o in others:
			mean += float(o["kills"])
		mean /= maxf(1.0, float(others.size()))
		last["ceremony"] = {"id": cer, "mission": mname, "kills": int(c["kills"]), "lasers": int(c["lasers"]), "fallen": fallen,
			"x": snappedf(float(c["kills"]) / maxf(mean, 1.0), 0.1), "rank": String(me.get("rank", "2ND LT.")), "name": String(me.get("name", "")),
			"cs": Pilots.flying_callsign()}
	_debrief_lines(main, ids)
	LogBatch.out("AWARDS %s: %s%s (kills %d, lasers %d, destroyers %d, blade %d, fort %d, heavy %d, clean %s, grade %s)" % [c["mid"],
		", ".join(ids) if not ids.is_empty() else "none", (" -> CEREMONY " + cer) if cer != "" else "", int(c["kills"]), int(c["lasers"]),
		int(c["destroyers"]), int(c["blade"]), int(c["fort"]), int(c["heavy_laser"]), c["clean"], c["grade"]])
	return ids


## --awards-test: a sortie good enough for a Commendation, Second Class and a handful of ribbons and badges.
static func force_ctx(c: Dictionary) -> Dictionary:
	c = c.duplicate()
	c.merge({"alive": true, "completed": true, "victory": false, "grade": "A", "kills": 612, "shots": 2400, "hits": 1380, "lasers": 11,
		"destroyers": 4, "blade": 31, "fort": 1, "heavy_laser": 1, "clean": true, "secs": 760.0, "crippled": true,
		"others": [{"alive": true, "kills": 140, "name": "KAGARI"}, {"alive": false, "kills": 52, "name": "TSUKIKAGE"},
			{"alive": false, "kills": 61, "name": "HAYABUSA"}]}, true)
	return c


static func _for_text(id: String, c: Dictionary) -> String:
	var e := def(id)
	var bits := ["%d kills" % int(c.get("kills", 0))]
	if int(c.get("lasers", 0)) > 0:
		bits.append("%d Laser-class" % int(c["lasers"]))
	if int(c.get("destroyers", 0)) > 0:
		bits.append("%d Destroyer-class" % int(c["destroyers"]))
	return "%s (%s)" % [String(e.get("desc", "")), ", ".join(bits)]


## What an award was for (_for_text, kept in English on the pilot's record), in the game's language: what it's given for and each
## count are texts of their own.
static func for_shown(s: String) -> String:
	var at := s.rfind(" (")
	if not Lang.on or at < 0 or not s.ends_with(")") or not s[at + 2].is_valid_int():
		return Lang.t(s)
	return "%s (%s)" % [Lang.t(s.left(at)), ", ".join(Array(s.substr(at + 2, s.length() - at - 3).split(", ")).map(func(b): return Lang.t(b)))]


static func _debrief_lines(main, ids: Array) -> void:
	var by := {"ribbon": [], "badge": []}
	for id in ids:
		var e := def(id)
		if is_ceremonial(id):
			main.hud.debrief_lines.append(["AWARDED: %s  (%s)  -  the captain will present it in the hangar corridor" % [String(e["name"]).to_upper(), e.get("name_ja", "")], Color(1.0, 0.82, 0.3)])
		elif by.has(String(e["kind"])):
			by[String(e["kind"])].append(String(e["name"]).to_upper())
	for k in ["ribbon", "badge"]:
		var names: Array = by[k]
		var line := ("RIBBONS:  " if k == "ribbon" else "BADGES:  ")
		var n := 0
		for nm in names:
			if n > 0 and (line + nm).length() > 120:  # (wrapped: the debrief draws one line each)
				main.hud.debrief_lines.append([line.trim_suffix(",  "), Color(0.95, 0.85, 0.55)])
				line = "    "
			line += String(nm) + ",  "
			n += 1
		if n > 0:
			main.hud.debrief_lines.append([line.trim_suffix(",  "), Color(0.95, 0.85, 0.55)])
	if not (by["ribbon"] as Array).is_empty() or not (by["badge"] as Array).is_empty():
		main.hud.debrief_lines.append(["(see them on the uniform display in your quarters)", Color(0.6, 0.75, 0.85)])


## The way home (main.gd _return_to_base): the ceremony due, for the lobby's hangar corridor.
static func to_lobby(lm: Dictionary) -> void:
	if not (last.get("ceremony", {}) as Dictionary).is_empty() and bool(lm.get("returned", false)):
		lm["ceremony"] = last["ceremony"]


# --- the record (the display, the Hall of Heroes) ---

## A pilot's awards, one row per award held: [{id, def, count, first (its first record), all: [records]}], by precedence.
static func held_of(pilot: Dictionary) -> Array:
	var by := {}
	for a in pilot.get("awards", []):
		var id := String(a.get("id", ""))
		if def(id).is_empty():
			continue
		if not by.has(id):
			by[id] = {"id": id, "def": def(id), "count": 0, "first": a, "all": []}
		by[id]["count"] = int(by[id]["count"]) + 1
		by[id]["all"].append(a)
	var out: Array = []
	for id in order():
		if by.has(id):
			out.append(by[id])
	return out


## The rack's ribbons: per chain only the highest tier held (its device shows the tier), by precedence.
static func rack_of(pilot: Dictionary, kind: String) -> Array:
	var best := {}
	var out: Array = []
	for h in held_of(pilot):
		var e: Dictionary = h["def"]
		if String(e["kind"]) != kind:
			continue
		var ch := String(e.get("chain", h["id"]))
		if not best.has(ch) or int(e.get("tier", 0)) > int(best[ch]["def"].get("tier", 0)):
			best[ch] = h
	for h in held_of(pilot):
		var ch := String(h["def"].get("chain", h["id"]))
		if best.get(ch) == h:
			out.append(h)
	return out


## One ribbon bar as an image (w x h px): the stripes across, a thin dark edge, the tier's device (a star) in the middle.
static func ribbon_image(e: Dictionary, w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var stripes: Array = e.get("stripes", [["#888888", 1]])
	var tot := 0.0
	for s in stripes:
		tot += float(s[1])
	var x := 0.0
	for s in stripes:
		var x1 := x + float(s[1]) / tot * w
		img.fill_rect(Rect2i(roundi(x), 0, maxi(1, roundi(x1) - roundi(x)), h), Color.html(String(s[0])))
		x = x1
	var edge := Color.html(String(e["frame"])) if e.has("frame") else Color(0.1, 0.08, 0.06, 0.85)
	var bw := 2 if e.has("frame") else 1
	for i in bw:
		img.fill_rect(Rect2i(0, i, w, 1), edge)
		img.fill_rect(Rect2i(0, h - 1 - i, w, 1), edge)
		img.fill_rect(Rect2i(i, 0, 1, h), edge)
		img.fill_rect(Rect2i(w - 1 - i, 0, 1, h), edge)
	var dev := String(e.get("device", ""))
	if dev != "" and METALS.has(dev):
		_star(img, Vector2(w * 0.5, h * 0.5), h * 0.36, METALS[dev])
	return img


static func _star(img: Image, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	var bb := Rect2i(Vector2i(c - Vector2(r, r)) - Vector2i(1, 1), Vector2i(int(r * 2) + 3, int(r * 2) + 3))
	for y in range(bb.position.y, bb.end.y):
		for x in range(bb.position.x, bb.end.x):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				img.set_pixel(x, y, col.darkened(0.25) if (Vector2(x, y) - c).length() > r * 0.6 else col)


## A badge (or a commendation's medal) as an image: a metal disc / shape with its emblem, s x s px.
static func badge_image(e: Dictionary, s: int) -> Image:
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var metal: Color = METALS.get(String(e.get("metal", "bronze")), METALS["bronze"])
	var dark := metal.darkened(0.45)
	var c := Vector2(s, s) * 0.5
	var r := s * 0.46
	var emb := String(e.get("emblem", "medal"))
	for y in s:
		for x in s:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var inside := false
			match emb:
				"shield":
					inside = absf(p.x) < r * 0.8 and p.y > -r * 0.85 and p.y < r * 0.9 - absf(p.x) * 0.9
				"cross":
					inside = (absf(p.x) < r * 0.32 or absf(p.y) < r * 0.32) and p.length() < r
				_:
					inside = p.length() < r
			if not inside:
				continue
			var lit := clampf(0.75 - (p.x + p.y) / (s * 1.4), 0.4, 1.0)
			var col := metal * lit
			col.a = 1.0
			if p.length() > r * 0.86 and emb != "shield" and emb != "cross":
				col = dark
			img.set_pixel(x, y, col)
	var ink := dark.darkened(0.3)
	match emb:
		"eye", "big_eye":
			_disc(img, c, r * (0.42 if emb == "big_eye" else 0.32), Color(0.85, 0.3, 0.15))
			_disc(img, c, r * 0.14, ink)
		"sword":
			img.fill_rect(Rect2i(int(c.x) - 1, int(c.y - r * 0.7), 3, int(r * 1.3)), ink)
			img.fill_rect(Rect2i(int(c.x - r * 0.3), int(c.y + r * 0.3), int(r * 0.6), 2), ink)
		"tower":
			img.fill_rect(Rect2i(int(c.x - r * 0.25), int(c.y - r * 0.55), int(r * 0.5), int(r * 1.1)), ink)
			img.fill_rect(Rect2i(int(c.x - r * 0.55), int(c.y + r * 0.35), int(r * 1.1), 2), ink)
		"ring8":
			_ring(img, c - Vector2(0, r * 0.25), r * 0.22, ink)
			_ring(img, c + Vector2(0, r * 0.25), r * 0.26, ink)
		"cord":
			_ring(img, c, r * 0.5, Color(0.92, 0.88, 0.75))
			_ring(img, c, r * 0.36, Color(0.92, 0.88, 0.75))
		"shield":
			img.fill_rect(Rect2i(int(c.x - r * 0.5), int(c.y - r * 0.1), int(r), 3), ink)
		"cross":
			_disc(img, c, r * 0.2, Color(0.75, 0.15, 0.12))
		_:  # (a commendation's medal: the rising sun's rays round a red disc)
			for i in 16:
				var a := i * TAU / 16.0
				for k in range(int(r * 0.25), int(r * 0.78)):
					var q := c + Vector2(cos(a), sin(a)) * k
					img.set_pixel(clampi(int(q.x), 0, s - 1), clampi(int(q.y), 0, s - 1), metal.lightened(0.3))
			_disc(img, c, r * 0.24, Color(0.78, 0.12, 0.1))
	return img


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r) - 1, int(c.y + r) + 2):
		for x in range(int(c.x - r) - 1, int(c.x + r) + 2):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and (Vector2(x + 0.5, y + 0.5) - c).length() < r:
				img.set_pixel(x, y, col)


static func _ring(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r) - 2, int(c.y + r) + 3):
		for x in range(int(c.x - r) - 2, int(c.x + r) + 3):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and absf((Vector2(x + 0.5, y + 0.5) - c).length() - r) < 1.0:
				img.set_pixel(x, y, col)


# --- the test (--awards-test --awards-shots=<dir>, a short windowed run; test saves only) ---
## In a mission (main.gd _test_hooks): at 6 s the debrief is forced up (a test pilot enlisted if there's none), its
## awards forced (force_ctx: a Commendation, Second Class and a rack of ribbons and badges), the debrief shot, then home
## to the iso base, where the ceremony plays and AwardsDisplay's test shoots the uniform and its close-up.
static var _tt := -1.0
static var _shot := false


static func test_on() -> bool:
	return "--awards-test" in OS.get_cmdline_user_args()


static func test_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--awards-shots="):
			return a.substr(15)
	return ""


static func test_tick(main) -> void:
	if not test_on():
		return
	if main.hud.results.is_empty():
		if main.mission_t < 6.0 or not Net.is_host() or _tt >= 0.0:
			return
		if not Pilots.has_pilot():
			Pilots.create("AOI SAEKI", "REAPER", Chibi.default_look())
		_tt = main.mission_t
		main._show_results(main._results_rows())
		return
	if _tt >= 0.0 and not _shot and main.mission_t > _tt + 7.0:
		_shot = true
		if test_dir() != "":
			main.get_viewport().get_texture().get_image().save_png("%s/awards_debrief.png" % test_dir())
			LogBatch.out("AWARDS TEST shot the debrief")
	if _tt >= 0.0 and main.mission_t > _tt + 9.0:
		_tt = -2.0
		Game.lobby_scene = "res://scenes/chibi_lobby.tscn"
		main._return_to_base()
