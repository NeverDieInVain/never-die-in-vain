class_name SortieGrade
extends RefCounted
## THE ROLLED GRADE, THE THREAT ESTIMATE AND THE FINAL GRADE (the Developer 2026-10-26, LASERJAGD (NEW) first;
## docs/laserjagd_v2.md "The rolled grade"). Shared: any sortie type whose sortie.json has a "grade_roll" block rolls its
## own DIFFICULTY instead of the board's pick, an "intel" block gets Kuze's threat estimate, a "hardship" block the
## debrief's final grade. Pure functions over data (the QA job tools/sortie/grade_roll_test.gd samples them):
##   * flight_now()     the pilots in the sortie: [{class, sorties, kills, known}] (the humans' own pilots, the AI wing)
##   * weights(...)     the flight's experience score -> the grade weights, the guardrails applied, and why
##   * pick(...)        a seeded draw from those weights
##   * intel_for(...)   the briefed threat level (the truth most times, one step understated now and then)
##   * hardship_spec()  (compile) the roll's bad rolls as reasons with the beat that makes each one real
##   * final(...)       (debrief) the rolled grade lifted by the reasons that happened
## Only the leader's machine rolls (its prime carries the roll whole: every machine flies the same grade); the history
## is the base's sortie log (Pilots.server "sortie_log": the host's save, synced to the clients).

const LETTERS := ["D", "C", "B", "A", "S"]


## The type's rolled-grade table ({}: the board picks, as before).
static func table(def: Dictionary) -> Dictionary:
	return def.get("grade_roll", {})


## Who flies this sortie, as the leader's machine knows them: my pilot, the other humans (their class from the lounge
## hello: Net.classes; their sorties aren't sent, so "known" is false and they count by class alone), the AI wing the
## WING resolves to (PilotGen.assign over the AI slots: the board's picks, else the default fill).
static func flight_now() -> Array:
	var tf := test_flight()
	if not tf.is_empty():
		return tf
	var out := []
	if Pilots.persona.is_empty() and not Pilots.me.is_empty() and not Pilots.is_stand_in():
		out.append({"who": "me", "class": PilotRanks.of(Pilots.me), "sorties": int(Pilots.me.get("sorties", 0)), "kills": int(Pilots.me.get("kills", 0)), "known": true})
	else:
		out.append({"who": "me", "class": "ROOKIE", "sorties": 0, "kills": 0, "known": true})
	for s in Net.roster:
		if int(s) != Net.my_slot:
			out.append({"who": "slot %d" % int(s), "class": String(Net.classes.get(int(s), "ROOKIE")) if String(Net.classes.get(int(s), "")) != "" else "ROOKIE",
				"sorties": 0, "kills": 0, "known": false})
	var ai := PilotGen.AI_SLOTS.filter(func(s): return not Net.is_human(int(s)) and int(s) != Net.my_slot)
	var who := PilotGen.assign(ai)
	var keys := who.keys()
	keys.sort()
	for s in keys:
		var m: Dictionary = who[s]
		out.append({"who": String(m.get("callsign", m.get("id", "?"))), "class": PilotRanks.of(m), "sorties": int(m.get("sorties", 0)), "kills": int(m.get("kills", 0)), "known": true})
	return out


## Tests (the playtest runs, docs/playtest_ljv2_2026-10-26.md): --test-flight=CLASS[/sorties[/kills]],... the flight
## as given, the player first, then slots 01, 02, 03 (e.g. ACE/40/900,ROOKIE/2/10,ROOKIE,ROOKIE). The roll reads it,
## and PilotGen.test_flight_skills flies the AI wing at those classes. [] without the flag.
static func test_flight() -> Array:
	var out := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-flight="):
			var i := 0
			for e in a.substr(14).split(","):
				var q := e.split("/")
				var c := q[0].to_upper()
				out.append({"who": "me" if i == 0 else "%02d" % i, "class": c if c in PilotRanks.ids() else "ROOKIE",
					"sorties": int(q[1]) if q.size() > 1 else 0, "kills": int(q[2]) if q.size() > 2 else 0, "known": true})
				i += 1
	return out


## One pilot's points (class first, then experience).
static func pilot_pts(gr: Dictionary, p: Dictionary) -> float:
	var cp: Dictionary = gr.get("class_pts", {})
	var v := float(cp.get(String(p.get("class", "ROOKIE")), 0.0))
	v += float(gr.get("sorties_pts", 0.5)) * minf(float(p.get("sorties", 0)) / maxf(float(gr.get("sorties_full", 20)), 1.0), 1.0)
	v += float(gr.get("kills_pts", 0.25)) * minf(float(p.get("kills", 0)) / maxf(float(gr.get("kills_full", 600)), 1.0), 1.0)
	return v


## The flight's score, 0 (fresh rookies) .. 1 (aces): the average of the mean and the median, so one ace among
## three rookies lifts it a bit, not to the top.
static func flight_score(gr: Dictionary, flight: Array) -> float:
	if flight.is_empty():
		return 0.0
	var pts: Array = flight.map(func(p): return pilot_pts(gr, p))
	pts.sort()
	var mean := 0.0
	for v in pts:
		mean += float(v)
	mean /= pts.size()
	var n := pts.size()
	var med := float(pts[n / 2]) if n % 2 == 1 else 0.5 * (float(pts[n / 2 - 1]) + float(pts[n / 2]))
	return clampf(0.5 * (mean + med) / maxf(float(gr.get("score_full", 3.0)), 0.01), 0.0, 1.0)


## The weights at a score (the curve's rows interpolated).
static func curve_at(gr: Dictionary, score: float) -> Dictionary:
	var rows: Array = gr.get("curve", [])
	if rows.is_empty():
		return {"B": 1.0}
	var lo: Array = rows[0]
	var hi: Array = rows[rows.size() - 1]
	for i in rows.size() - 1:
		if score >= float(rows[i][0]) and score <= float(rows[i + 1][0]):
			lo = rows[i]
			hi = rows[i + 1]
			break
	var span := float(hi[0]) - float(lo[0])
	var t := clampf((score - float(lo[0])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var out := {}
	for g in LETTERS:
		var a := float((lo[1] as Dictionary).get(g, 0.0))
		var b := float((hi[1] as Dictionary).get(g, 0.0))
		if a > 0.0 or b > 0.0:
			out[g] = lerpf(a, b, t)
	return out


## The grade weights for this flight and history (history: the base's sortie log, oldest first; mission_name: this
## sortie's name on the log, for the streak). Returns {w: {letter: share, summing to 1}, score, notes: [why]}.
static func weights(gr: Dictionary, flight: Array, history: Array, mission_name: String) -> Dictionary:
	var score := flight_score(gr, flight)
	var w := curve_at(gr, score)
	var notes := []
	# No two A / S in a row for this sortie: the last one at A / S downweights them (not a ban).
	var st: Dictionary = gr.get("streak", {})
	for i in range(history.size() - 1, -1, -1):
		var e = history[i]
		if e is Dictionary and String(e.get("mission", "")).begins_with(mission_name):
			if String(e.get("tier", "")) in (st.get("after", []) as Array):
				_mul(w, st.get("k", {}))
				notes.append("streak (last %s)" % String(e.get("tier", "")))
			break
	# A heavy loss on the base's last sortie (someone in the flight didn't come back): nudged easier.
	var last = history[history.size() - 1] if not history.is_empty() else null
	if last is Dictionary:
		var lost := false
		for f in last.get("flight", []):
			if f is Array and f.size() > 1 and not bool(f[1]):
				lost = true
		if lost:
			_mul(w, (gr.get("loss", {}) as Dictionary).get("k", {}))
			notes.append("loss last sortie")
	# New pilots (their first sorties) are shielded toward C / B, by the share of the flight that is new.
	var nw: Dictionary = gr.get("new", {})
	var n_new := 0
	for p in flight:
		if bool(p.get("known", true)) and int(p.get("sorties", 0)) < int(nw.get("sorties", 3)):
			n_new += 1
	if n_new > 0 and not flight.is_empty():
		var frac := float(n_new) / flight.size()
		var k := {}
		for g in (nw.get("k", {}) as Dictionary):
			k[g] = 1.0 - (1.0 - float(nw["k"][g])) * frac
		_mul(w, k)
		notes.append("new pilots %d/%d" % [n_new, flight.size()])
	var tot := 0.0
	for g in w:
		tot += float(w[g])
	for g in w:
		w[g] = float(w[g]) / tot if tot > 0.0 else 0.0
	return {"w": w, "score": score, "notes": notes}


static func _mul(w: Dictionary, k: Dictionary) -> void:
	for g in k:
		if w.has(g):
			w[g] = float(w[g]) * float(k[g])


## A seeded draw (letters in order: every machine draws the same).
static func pick(w: Dictionary, rng: RandomNumberGenerator) -> String:
	var x := rng.randf()
	var last := ""
	for g in LETTERS:
		if not w.has(g):
			continue
		last = g
		x -= float(w[g])
		if x <= 0.0:
			return g
	return last


## The rng of a sortie's grade roll and its estimate (apart from the roll's own: no other pick moves with it).
static func rng_for(seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("grade_roll:%d" % seed)
	return rng


## The briefed threat level for a grade: its own most of the time, one level lower on the "understate" odds.
static func intel_for(def: Dictionary, grade: String, rng: RandomNumberGenerator) -> String:
	var it: Dictionary = def.get("intel", {})
	if it.is_empty():
		return ""
	var lv := String((it.get("levels", {}) as Dictionary).get(grade, ""))
	var order: Array = it.get("order", [])
	var i := order.find(lv)
	if i > 0 and rng.randf() < float(it.get("understate", 0.0)):
		return String(order[i - 1])
	return lv


static func _short(p: Dictionary) -> String:
	return "%s %ds" % [PilotRanks.short(String(p.get("class", "ROOKIE"))), int(p.get("sorties", 0))] + ("" if bool(p.get("known", true)) else "?")


## The leader's roll of a sortie's grade (SortieGen.compiled): the flight now, the base's log. Prints the GRADE ROLL
## line. Returns {grade, intel, score, w, notes} ({} if the type doesn't roll its grade). forced: --sortie-grade.
static func roll_for(def: Dictionary, mission_name: String, seed: int, forced := "") -> Dictionary:
	var gr := table(def)
	if gr.is_empty():
		return {}
	var rng := rng_for(seed)
	var flight := flight_now()
	var hist: Array = Pilots.server.get("sortie_log", []) if Pilots.server.get("sortie_log", []) is Array else []
	if "--test-history=loss" in OS.get_cmdline_user_args():
		hist = hist + [{"mission": "TEST", "tier": "B", "flight": [["01", true], ["02", false]]}]  # (tests: the base's last sortie lost someone)
	var res := weights(gr, flight, hist, mission_name)
	var g := pick(res["w"], rng)
	if forced != "":
		g = forced
	var intel := intel_for(def, g, rng)
	var ws := " ".join(LETTERS.filter(func(x): return (res["w"] as Dictionary).has(x)).map(func(x): return "%s %.1f%%" % [x, 100.0 * float(res["w"][x])]))
	LogBatch.out("GRADE ROLL %s seed %d | flight %s | score %.2f | weights %s%s | picked %s%s | intel %s" % [String(def.get("id", "?")), seed,
		", ".join(flight.map(_short)), float(res["score"]), ws, (" | " + ", ".join(res["notes"])) if not (res["notes"] as Array).is_empty() else "",
		g, " (forced: --sortie-grade)" if forced != "" else "", intel if intel != "" else "-"])
	return {"grade": g, "intel": intel, "score": snappedf(float(res["score"]), 0.001), "notes": res["notes"]}


# --- THE FINAL GRADE: how hard it turned out ---

## (compile) The roll's reasons that could lift its grade, each with the beat (and the seconds into it) that makes it
## real in flight. {} when the type has no "hardship".
static func hardship_spec(def: Dictionary, r: Dictionary, gs: Dictionary) -> Dictionary:
	var hs: Dictionary = def.get("hardship", {})
	var g := String(r.get("grade", ""))
	if hs.is_empty() or g == "":
		return {}
	var picks: Dictionary = r.get("picks", {})
	var subs: Dictionary = r.get("subs", {})
	var out := []
	for rs in hs.get("reasons", []):
		if rs.has("grades") and not g in (rs["grades"] as Array):
			continue
		if rs.has("pick"):
			var q := String(rs["pick"]).split(":")
			if q.size() < 2 or String(picks.get(q[0], "")) != q[1]:
				continue
		if rs.has("sub") and not bool(subs.get(String(rs["sub"]), false)):
			continue
		if rs.has("sub_eq"):
			var sv = subs.get(String(rs["sub_eq"][0]), null)
			var want = rs["sub_eq"][1]
			var same: bool = (float(sv) == float(want)) if (sv is int or sv is float) and (want is int or want is float) else str(sv) == str(want)
			if not same:
				continue
		if rs.has("strain"):
			var sx := String(subs.get("strain", ""))
			if sx != String(rs["strain"]) and sx != "both":
				continue
		if bool(rs.get("setpiece", false)) and not (gs.get("director", {}) as Dictionary).has("setpiece"):
			continue
		out.append({"id": String(rs.get("id", "")), "en": String(rs.get("en", "")), "pts": float(rs.get("pts", 1.0)),
			"beat": String(rs.get("beat", "")), "after": float(rs.get("after", 0.0))})
	return {"grade": g, "step": float((hs.get("step", {}) as Dictionary).get(g, 99.0)), "reasons": out}


## (debrief) The final grade: the rolled one lifted one letter per `step` points of the reasons that happened. seen:
## beat id -> mission time it began (Story.beats_seen); end_t the mission's time now.
## Returns {grade, rolled, pts, reasons: [en]}.
static func final(h: Dictionary, seen: Dictionary, end_t: float) -> Dictionary:
	var g := String(h.get("grade", ""))
	if g == "":
		return {}
	var pts := 0.0
	var why := []
	for rs in h.get("reasons", []):
		var b := String(rs.get("beat", ""))
		if b != "":
			if not seen.has(b):
				continue
			if end_t - float(seen[b]) < float(rs.get("after", 0.0)):
				continue
		pts += float(rs.get("pts", 1.0))
		why.append(String(rs.get("en", "")))
	var steps := int(floor(pts / maxf(float(h.get("step", 99.0)), 0.01) + 0.0001))
	var fi := mini(LETTERS.find(g) + steps, LETTERS.size() - 1)
	return {"grade": LETTERS[fi] if fi >= 0 else g, "rolled": g, "pts": pts, "reasons": why}
