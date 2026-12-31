class_name PilotRanks
extends RefCounted
## Pilot CLASS (the Developer, 2026-10-11): ROOKIE -> PILOT -> VETERAN -> ACE -> ??? (docs/pilot_ranks.md).
## Not the military rank (2ND LT., 1ST LT., ...): how good a pilot is, earned with XP (the Developer 2026-12-22): every completed
## mission brought home gives some, more for a harder roll (D 1 .. S 10). The numbers are data (data/pilot_ranks.json).
##
##   PilotRanks.of(rec)                       a record's class ("ROOKIE" when it has none)
##   PilotRanks.credit(rec, letter, ok, ...)  a debrief: count it, promote (one class at most); returns the new class or ""
##   PilotRanks.preview(...)                  the same, on a copy (the debrief's PROMOTED notice before the record is written)
##   PilotRanks.after(...)                    the record as that debrief will leave it (a copy)
##   PilotRanks.xp(rec) / xp_of(letter)       a record's XP / what a mission at that letter gives
##   PilotRanks.progress_text(rec)            "NEXT: VETERAN  12/30 XP"
##   PilotRanks.machines(id)                  the TSFs an AI pilot of that class may fly (the board's TSF pick)
##   PilotRanks.skill(id)                     the Wingman skill block an AI pilot of that class flies with
##   PilotRanks.recruit_class(seed, k, mine)  a new recruit's class, from the player's own
##   PilotRanks.letter_for(mission_id, md)    the letter a mission counts as
##
## Records: the player's pilot (Pilots.me), a roster member (generated or Zero wing): "class" and
## "class_done" ({letter: completions}, "S_flawless": S completions with nobody lost, "xp0": the XP someone who came in above
## ROOKIE started on, "custom_xp": what MISSION BUILDER missions gave, never a completion). The XP is worked out from those counts, so a record from before XP has all it ever flew for.
## The top class is hidden ("???", its needs too) until anyone on this base or account reaches it.

const PATH := "res://data/pilot_ranks.json"
const LETTERS := ["D", "C", "B", "A", "S"]
static var _d := {}


static func data() -> Dictionary:
	if _d.is_empty():
		var d = Mods.read_json(PATH) if FileAccess.file_exists(PATH) else null
		_d = d if d is Dictionary else {"classes": [{"id": "ROOKIE", "name": "ROOKIE", "skill": {}}]}
	return _d


static func classes() -> Array:
	return data().get("classes", [])


static func ids() -> Array:
	return classes().map(func(c): return String(c["id"]))


static func index(id: String) -> int:
	return maxi(ids().find(id), 0)


static func def(id: String) -> Dictionary:
	for c in classes():
		if String(c["id"]) == id:
			return c
	return classes()[0]


## The machines an AI pilot of that class may be given on the MISSION BOARD ("tsf", MechModel styles or a mod's custom ones), the
## plainest first. A class that names none: the AI's usual one only (PilotGen.tsf_of).
static func machines(id: String) -> Array:
	var v = def(id).get("tsf")
	return (v as Array).map(func(s): return String(s)) if v is Array and not (v as Array).is_empty() else [MechModel.AI_STYLE]


static func top() -> String:
	return String(classes()[classes().size() - 1]["id"])


## Has anyone here reached the hidden class (its name is shown from then on)?
static func revealed() -> bool:
	return bool(Pilots.account.get("legend_seen", false)) or bool(Pilots.server.get("legend_seen", false))


static func _hidden(id: String) -> bool:
	return bool(def(id).get("hidden", false)) and not revealed()


## The class's name as shown: "VETERAN"; the hidden one "???" until it's been reached.
static func name(id: String) -> String:
	if id == "":
		return ""
	return String(def(id).get("hidden_name", "???")) if _hidden(id) else String(def(id).get("name", id))


static func colour(id: String) -> Color:
	return Color.html(String(def(id).get("colour", "#9aa4ad")))


## The 3-letter badge (the HUD roster): "VET"; the hidden one "???".
static func short(id: String) -> String:
	return "???" if _hidden(id) else String(def(id).get("short", id.substr(0, 3)))


## "[VETERAN]" (the lounge labels, the board, the logs).
static func badge(id: String) -> String:
	return "[%s]" % name(id) if id != "" else ""


static func of(rec: Dictionary) -> String:
	var c := String(rec.get("class", ""))
	return c if c in ids() else "ROOKIE"


static func next_of(id: String) -> String:
	var i := index(id)
	return String(classes()[i + 1]["id"]) if i + 1 < classes().size() else ""


## Completions at or above a letter.
static func count_at(rec: Dictionary, letter: String) -> int:
	var done: Dictionary = rec.get("class_done", {})
	var n := 0
	for i in range(maxi(LETTERS.find(letter), 0), LETTERS.size()):
		n += int(done.get(LETTERS[i], 0))
	return n


## What a completed mission at this letter gives.
static func xp_of(letter: String) -> int:
	return int((data().get("xp", {}) as Dictionary).get(letter, 0))


## A record's XP: every completion it has, at its letter.
static func xp(rec: Dictionary) -> int:
	var done: Dictionary = rec.get("class_done", {})
	var n := 0
	for l in LETTERS:
		n += int(done.get(l, 0)) * xp_of(l)
	n += int(done.get("custom_xp", 0))
	return n + _xp0(rec, n)


## Someone who joined above ROOKIE (a recruit, Zero wing) starts on what their class takes, not on nothing.
static func _xp0(rec: Dictionary, earned: int) -> int:
	var done: Dictionary = rec.get("class_done", {})
	if done.has("xp0"):
		return int(done["xp0"])
	var need := int((def(of(rec)).get("needs", {}) as Dictionary).get("xp", 0))
	return need if earned < need else 0


## The class after this one that a pilot can be promoted to ("" = none). A "closed" class takes no promotions; whoever has it keeps it
## (KENSEI, the Developer 2026-12-23: "disallow promotion to kensai / sword saint for now").
static func open_next(id: String) -> String:
	var nx := next_of(id)
	return "" if nx == "" or bool(def(nx).get("closed", false)) else nx


## The class this record has earned the step into ("" = not yet).
static func check(rec: Dictionary, kills := -1) -> String:
	var nx := open_next(of(rec))
	if nx == "":
		return ""
	var nd: Dictionary = def(nx).get("needs", {})
	if nd.has("xp") and xp(rec) < int(nd["xp"]):
		return ""
	if (nd.has("count") or not nd.has("xp")) and count_at(rec, String(nd.get("grade", "C"))) < int(nd.get("count", 1)):
		return ""
	if nd.has("flawless") and int((rec.get("class_done", {}) as Dictionary).get("S_flawless", 0)) < int(nd["flawless"]):
		return ""
	if nd.has("kills") and (kills if kills >= 0 else int(rec.get("kills", 0))) < int(nd["kills"]):
		return ""
	return nx


## A debrief for this record: a completed mission (ok: VICTORY or PYRRHIC, and this pilot came home)
## at `letter` is counted; then one promotion at most. flawless: a VICTORY (nobody lost). kills: the
## lifetime kills after this mission (-1: rec["kills"]). Returns the new class or "".
static func credit(rec: Dictionary, letter: String, ok: bool, flawless := false, kills := -1) -> String:
	if not rec.has("class"):
		rec["class"] = "ROOKIE"
	if not ok or not letter in LETTERS:
		return ""
	_count(rec, letter, flawless)
	var up := check(rec, kills)
	if up != "":
		rec["class"] = up
		rec["class_since"] = Time.get_date_string_from_system()
		if bool(def(up).get("hidden", false)):
			Pilots.account["legend_seen"] = true  # (the hidden class has a name now, for everyone here)
			Pilots.server["legend_seen"] = true
	return up


static func _count(rec: Dictionary, letter: String, flawless: bool) -> void:
	var done: Dictionary = rec.get("class_done", {})
	var x0 := xp(rec)
	var earned := 0
	for l in LETTERS:
		earned += int(done.get(l, 0)) * xp_of(l)
	earned += int(done.get("custom_xp", 0))
	if x0 > earned:
		done["xp0"] = x0 - earned  # (kept: their own missions add to it from here)
	done[letter] = int(done.get(letter, 0)) + 1
	if flawless and letter == "S":
		done["S_flawless"] = int(done.get("S_flawless", 0)) + 1
	rec["class_done"] = done


## The letter a won MISSION BUILDER mission's XP goes by (data "custom_xp"): its grade, or the best one your own kills bear out
## if that's lower ("" = too few for any), so an empty mission set to S gives nothing. tsf: its enemy TSFs you shot down.
static func custom_letter(grade: String, kills: int, tsf := 0) -> String:
	var c: Dictionary = data().get("custom_xp", {})
	var need: Dictionary = c.get("kills", {})
	var n := maxi(kills, 0) + maxi(tsf, 0) * int(c.get("tsf_kills", 0))
	for i in range(LETTERS.find(grade), -1, -1):
		if need.has(LETTERS[i]) and n >= int(need[LETTERS[i]]):
			return LETTERS[i]
	return ""


## That XP into the record: never a completion or a flawless S (the hidden class's needs). One promotion at most: the class or "".
static func credit_custom(rec: Dictionary, letter: String) -> String:
	var gain := xp_of(letter)
	if gain <= 0:
		return ""
	var x0 := xp(rec)
	var done: Dictionary = rec.get("class_done", {})
	done["custom_xp"] = int(done.get("custom_xp", 0)) + gain
	rec["class_done"] = done
	rec["class"] = of(rec)
	if xp(rec) < x0 + gain:
		done["xp0"] = int(done.get("xp0", 0)) + x0 + gain - xp(rec)  # (someone who came in above ROOKIE keeps what they started on)
	var up := check(rec)
	if up != "":
		rec["class"] = up
		rec["class_since"] = Time.get_date_string_from_system()
	return up


## The record as a debrief will leave it, promotion and all, on a copy (the debrief's XP line and banner).
static func after(rec: Dictionary, letter: String, ok: bool, flawless := false, kills := -1) -> Dictionary:
	var c := rec.duplicate(true)
	if kills >= 0:
		c["kills"] = kills
	c["class"] = of(rec)
	if ok and letter in LETTERS:
		_count(c, letter, flawless)
		var up := check(c, kills)
		if up != "":
			c["class"] = up
	return c


## credit() on a copy: what the debrief will make of it (nothing is written).
static func preview(rec: Dictionary, letter: String, ok: bool, flawless := false, kills := -1) -> String:
	if rec.is_empty():
		return ""
	var c := rec.duplicate(true)
	if not c.has("class"):
		c["class"] = of(rec)
	return _preview(c, letter, ok, flawless, kills)


static func _preview(c: Dictionary, letter: String, ok: bool, flawless: bool, kills: int) -> String:
	if not ok or not letter in LETTERS:
		return ""
	_count(c, letter, flawless)
	return check(c, kills)


## "NEXT: VETERAN  12/30 XP" (the pilot's record); the hidden class "NEXT: ???  ???".
static func progress_text(rec: Dictionary) -> String:
	return ", ".join(progress_parts(rec))


## The same in the language that's on, for the screen (part by part: the whole line is no text a translator has).
static func progress_shown(rec: Dictionary) -> String:
	return ", ".join(progress_parts(rec).map(func(t): return Lang.t(t)))


static func progress_parts(rec: Dictionary) -> Array:
	var nx := open_next(of(rec))
	if nx == "":
		return ["TOP CLASS"]
	if _hidden(nx):
		return ["NEXT: ???  ???"]
	var nd: Dictionary = def(nx).get("needs", {})
	var g := String(nd.get("grade", "C"))
	var out := ["NEXT: %s  %d/%d XP" % [name(nx), mini(xp(rec), int(nd["xp"])), int(nd["xp"])] if nd.has("xp") else "NEXT: %s  %d/%d %s-GRADE%s COMPLETIONS" % [name(nx), mini(count_at(rec, g), int(nd.get("count", 1))), int(nd.get("count", 1)), g, "" if g == "S" else " OR BETTER"]]
	if nd.has("flawless"):
		out.append("%d/%d FLAWLESS" % [mini(int((rec.get("class_done", {}) as Dictionary).get("S_flawless", 0)), int(nd["flawless"])), int(nd["flawless"])])
	if nd.has("kills"):
		out.append("%d/%d KILLS" % [mini(int(rec.get("kills", 0)), int(nd["kills"])), int(nd["kills"])])
	return out


## The requirement in a line for any class ("30 XP"; the hidden one "???").
static func needs_text(id: String) -> String:
	var nd: Dictionary = def(id).get("needs", {})
	if nd.is_empty():
		return "START"
	if _hidden(id):
		return "???"
	var g := String(nd.get("grade", "C"))
	var t := "%d XP" % int(nd["xp"]) if nd.has("xp") else "%d %s-GRADE%s COMPLETIONS" % [int(nd.get("count", 1)), g, "" if g == "S" else " OR BETTER"]
	if nd.has("flawless"):
		t += " (%d FLAWLESS)" % int(nd["flawless"])
	if nd.has("kills"):
		t += ", %d KILLS" % int(nd["kills"])
	return t


## The Wingman skill block for a class (Wingman.set_skill: anything it doesn't name stays a veteran's).
static func skill(id: String) -> Dictionary:
	return (def(id).get("skill", {}) as Dictionary).duplicate()


## The CQB block an AI pilot of class `id` fights with (MeleeAI; data/pilot_ranks.json "melee"), an ACE's
## with its style laid over it ("ace_styles"), then the pilot's own keys (`own`: PilotRanks.own's "melee"). The hidden
## class is the player's alone: an AI given it fights as an ACE (its block is never flown). No class: a VETERAN's.
static func melee(id: String, style := "", own_keys := {}) -> Dictionary:
	if not id in ids() or _hidden_class(id):
		id = "ACE" if id in ids() else "VETERAN"
	var out: Dictionary = (def(id).get("melee", {}) as Dictionary).duplicate(true)
	if id == "ACE" and style != "":
		var st: Dictionary = (data().get("ace_styles", {}) as Dictionary).get(style, {})
		for k in st:
			if k != "w" and k != "name":
				out[k] = st[k]
	for k in own_keys:
		out[k] = own_keys[k]
	out.erase("player_only")
	var tp = out.get("tempo")
	if not (tp is Array and (tp as Array).size() == 2):
		out["tempo"] = [1.0, 2.1]  # (MeleeAI reads both ends: a modded block without it gets a VETERAN's)
	return out


## PER-PILOT AI (list item 36; Kaneko, Discord 2026-12-20: AI behaviour in the modder's kit, "a close-range squad vs a
## ranged one"; docs/MODDING.md "Pilot skill and AI behaviour"): a pilot's own blocks over its class's, key by key.
##   "skill": {key: number}      Wingman.VETERAN's keys (set_skill keeps them over any class block it's given)
##   "melee": {key: number}      the class "melee" keys ("tempo": [min, max] s)
##   "style": {"range": "close" | "mid" | "long", "blade": 0..1}   its fighting distance (Wingman.fight_range) and the
##                               chance it takes up the blade when something big comes close (MeleeAI._wants_blade)
## From the roster record (a member's own "skill" / "melee" / "style") and, over that, the custom pilot standing in for
## them (MODS > CUSTOM PILOTS: CustomPilots.ai, their pilot.json). Unknown keys and non-numbers are dropped (logged);
## chances held to 0..1, the rest to 0..OWN_MAX. Returns {"skill": {}, "melee": {}, "style": {}}.
const RANGES := ["close", "mid", "long"]
const OWN_MAX := 20.0
## Keys that are chances (0..1).
const SKILL_CHANCES := ["poor_pick", "hesitate", "freeze", "dash", "flank", "hd", "reverse", "blind"]
const MELEE_CHANCES := ["read_p", "parry", "whiff", "vary", "panic", "counter", "tactics", "lunge", "feint"]


static func own(rec: Dictionary) -> Dictionary:
	var out := {"skill": {}, "melee": {}, "style": {}}
	if rec.is_empty():
		return out
	var who := String(rec.get("id", ""))
	_own_into(out, rec, who)
	if who != "":
		_own_into(out, CustomPilots.ai(who), who + " (custom pilot)")
	return out


static func _own_into(out: Dictionary, src: Dictionary, who: String) -> void:
	var bad := []
	var sk = src.get("skill")
	if sk is Dictionary:
		for k in sk:
			if Wingman.VETERAN.has(k) and (sk[k] is float or sk[k] is int):
				out["skill"][k] = clampf(float(sk[k]), 0.0, 1.0 if k in SKILL_CHANCES else OWN_MAX)
			else:
				bad.append("skill." + str(k))
	var ml = src.get("melee")
	if ml is Dictionary:
		var ref: Dictionary = def("VETERAN").get("melee", {})
		for k in ml:
			var v = ml[k]
			if k == "tempo" and v is Array and (v as Array).size() == 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int):
				var a := clampf(float(v[0]), 0.1, OWN_MAX)
				out["melee"][k] = [a, clampf(float(v[1]), a, OWN_MAX)]
			elif k != "tempo" and k != "player_only" and ref.has(k) and (v is float or v is int):
				out["melee"][k] = clampf(float(v), 0.0, 1.0 if k in MELEE_CHANCES else OWN_MAX)
			else:
				bad.append("melee." + str(k))
	var st = src.get("style")
	if st is Dictionary:
		for k in st:
			var v = st[k]
			if k == "range" and str(v).to_lower() in RANGES:
				out["style"]["range"] = str(v).to_lower()
			elif k == "blade" and (v is float or v is int):
				out["style"]["blade"] = clampf(float(v), 0.0, 1.0)
			else:
				bad.append("style." + str(k))
	if not bad.is_empty():
		LogBatch.out("PILOTRANKS %s: own AI keys dropped (unknown or not a number): %s" % [who, ", ".join(bad)])


## An ACE's blade style, fixed per pilot: a story pilot's from "cast", else a stable pick (weighted) off
## their roster id or callsign.
static func ace_style(key: String, cast_id := "") -> String:
	var a: Dictionary = data().get("ace_styles", {})
	var c: Dictionary = a.get("cast", {})
	if cast_id != "" and c.has(cast_id):
		return String(c[cast_id])
	var tot := 0.0
	for k in a:
		if a[k] is Dictionary and (a[k] as Dictionary).has("w"):
			tot += float(a[k]["w"])
	var r := float(absi(hash(key)) % 10000) / 10000.0 * tot
	for k in a:
		if a[k] is Dictionary and (a[k] as Dictionary).has("w"):
			r -= float(a[k]["w"])
			if r <= 0.0:
				return String(k)
	return "gunner"


static func ace_style_name(style: String) -> String:
	return String(((data().get("ace_styles", {}) as Dictionary).get(style, {}) as Dictionary).get("name", style.to_upper()))


static func _hidden_class(id: String) -> bool:
	return bool(def(id).get("hidden", false))


## The letter a mission counts as: a modular sortie's DIFFICULTY, a story mission's fixed letter, else
## the default (C: the untiered sorties, as Cosmetics' rewards read them).
static func letter_for(mission_id: String, md: Dictionary) -> String:
	var t := String(md.get("sortie_tier", ""))
	if t in LETTERS:
		return t
	var sg: Dictionary = data().get("story_grades", {})
	if sg.has(mission_id):
		return String(sg[mission_id])
	return String(data().get("default_grade", "C"))


## A new recruit's class from the player's (the host's): data "recruits"[class] gives each recruit
## class's chance (staggered: a rookie base gets rookies and the odd PILOT, an ACE mostly VETERANs and
## rarely an ACE); never the hidden class. Deterministic for (seed, k, mine).
static func recruit_class(seed: int, k: int, mine: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed * 2654435761 + k * 40503 + 977) & 0x7fffffffffffffff
	var top := maxi(classes().size() - 2, 0)  # (never the hidden class off the street)
	var odds: Dictionary = data().get("recruits", {}).get(mine, {})
	var x := rng.randf()
	var acc := 0.0
	for c in ids().slice(0, top + 1):
		acc += float(odds.get(c, 0.0))
		if x < acc:
			return c
	return String(classes()[clampi(index(mine), 0, top)]["id"]) if odds.is_empty() else String(ids()[0])


## The MILITARY rank's order (not the class): CADET -1, 2ND LT. 0, 1ST LT. 1, CAPT. / CAPTAIN 2 (the
## player's record says "CAPTAIN", the roster "CAPT."); anything else counts as a 2ND LT.
const RANK_ORDER := ["2ND LT.", "1ST LT.", "CAPT."]


static func rank_index(rank: String) -> int:
	var r := rank.strip_edges().to_upper()
	if r == "CADET":
		return -1
	if r == "CAPTAIN" or r == "CAPT":
		return 2
	return maxi(RANK_ORDER.find(r), 0)


## Every sortie a pilot has flown, completed or not ("flown"): the CLOCK the cooldowns and the records' stamps run on. Their
## "sorties" is the completed ones, what's shown and what the military rank comes by (count_sortie). A record from before
## "flown" starts from its "sorties": they counted the same until then.
static func flown(rec: Dictionary) -> int:
	return int(rec.get("flown", rec.get("sorties", 0)))


## A sortie is over, on a pilot's record: the player's own (you) or a roster pilot's. completed: VICTORY or PYRRHIC VICTORY,
## and not one they "died" in (THE CAUSALITY GLITCH). The military rank comes by the completed ones and never goes down;
## Zero wing keep theirs.
static func count_sortie(rec: Dictionary, completed: bool, you := false) -> void:
	rec["flown"] = flown(rec) + 1
	if not completed:
		return
	rec["sorties"] = int(rec.get("sorties", 0)) + 1
	var rank := ""
	if int(rec["sorties"]) >= 10:
		rank = "CAPTAIN" if you else "CAPT."  # (a wingmate too: long service can lead)
	elif int(rec["sorties"]) >= (3 if you else 4):
		rank = "1ST LT."
	if rank != "" and not rec.has("zero") and rank_index(rank) > rank_index(String(rec.get("rank", "2ND LT."))):
		rec["rank"] = rank


## The player's own class (the host's pilot: the base's recruits come by it). A premade pilot (Hotaru-4): ROOKIE.
static func player_class() -> String:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--test-class=") and x.substr(13).to_upper() in ids():
			return x.substr(13).to_upper()  # (tests: the chat at a given class)
	if not Pilots.persona.is_empty() or Pilots.me.is_empty():
		return "ROOKIE"
	return of(Pilots.me)


## A chat character's class: the roster's (generated / Zero wing), else the cast's fixed one ("" = unknown).
static func cast_class(cid: String) -> String:
	var cast: Dictionary = data().get("cast", {})
	if cid.begins_with("gen:"):
		for m in PilotGen.living():
			if String(m["id"]) == cid.substr(4):
				return of(m)
		return ""
	for m in PilotGen.living():
		if String(m.get("zero", "")) == cid:
			return of(m)
	return String(cast.get(cid, ""))


static func is_officer(cid: String) -> bool:
	return cid in (data().get("officers", []) as Array)


## Who flies a slot this mission -> their class ("" = unknown): me, another human (their lounge
## hello's "class": Net.classes), a roster pilot, a story's cast pilot (Kurenai: KU, ACE).
static func slot_class(slot: int, label := "") -> String:
	if slot == Net.my_slot:
		return player_class()
	if Net.online() and Net.is_human(slot):
		return String(Net.classes.get(slot, ""))
	if Net.left_flight.has(slot):
		return String(Net.left_flight[slot]["class"])
	var m := PilotGen.flying(slot)
	if not m.is_empty():
		return of(m)
	if label == "KU":
		return String((data().get("cast", {}) as Dictionary).get("kurenai", ""))
	return ""


# --- migration: records from before classes ---

## The player's pilot: rebuilt from the grade history it kept (tier_grades: letter -> {victory, pyrrhic, ...},
## the story missions it completed), with every promotion it would have earned. Returns whether it changed.
static func migrate_player(me: Dictionary) -> bool:
	if me.is_empty() or me.has("class"):
		return false
	me["class"] = "ROOKIE"
	var done := {}
	var tg: Dictionary = me.get("tier_grades", {})
	for l in tg:
		if String(l) in LETTERS:
			var row: Dictionary = tg[l]
			done[String(l)] = int(done.get(String(l), 0)) + int(row.get(MissionStatus.VICTORY, 0)) + int(row.get(MissionStatus.PYRRHIC, 0))
			if String(l) == "S":
				done["S_flawless"] = int(row.get(MissionStatus.VICTORY, 0))
	for sid in me.get("story", {}):
		var sg: Dictionary = data().get("story_grades", {})
		if sg.has(sid) and int(me["story"][sid].get("completed", 0)) > 0:
			var l := String(sg[sid])
			done[l] = int(done.get(l, 0)) + int(me["story"][sid]["completed"])
	me["class_done"] = done
	for i in classes().size():
		var up := check(me)
		if up == "":
			break
		me["class"] = up
	LogBatch.out("PILOTRANKS migrated %s: %s (%s)" % [me.get("name", "?"), me["class"], JSON.stringify(done)])
	return true


## A roster member: Zero wing start at their class (zero_start), a generated pilot by sorties flown.
static func migrate_member(m: Dictionary) -> bool:
	if m.has("class"):
		return false
	if m.has("zero"):
		m["class"] = String(data().get("zero_start", "VETERAN"))
	else:
		m["class"] = "ROOKIE"
		var mg: Dictionary = data().get("migrate", {})
		for id in ["VETERAN", "PILOT"]:
			if mg.has(id) and int(m.get("sorties", 0)) >= int(mg[id]):
				m["class"] = id
				break
	m["class_done"] = {}
	return true


## The LLM's rank block: both classes, and who may call whom what (the Developer, 2026-10-11:
## "stop talking down": a rookie never calls a rookie "rookie"; only someone clearly senior may).
static func chat_block(cid: String) -> String:
	var mine := cast_class(cid)
	var theirs := player_class()
	if mine == "" and not is_officer(cid):
		return ""
	var mi := index(mine) if mine != "" else index(theirs)
	var ti := index(theirs)
	var you := "You are %s %s." % ["an" if name(mine).begins_with("A") else "a", name(mine)] if mine != "" else ""
	var rel := ""
	if is_officer(cid) and mi > ti:
		rel = "The pilot you're talking to is %s, junior to you: you're their commanding officer and keep your command manner; you may call them 'rookie' now and then if they are one, sparingly." % _a(theirs)
	elif is_officer(cid):
		rel = "The pilot you're talking to is %s: you outrank them as an officer and keep your command manner, but you respect their flying as a peer's; never call them 'rookie' or 'kid'." % _a(theirs)
	elif mi > ti + 1:
		rel = "The pilot you're talking to is %s, clearly junior to you: you may be a little protective, and may call them 'rookie' only rarely and in character; never sneer." % _a(theirs)
	elif mi > ti:
		rel = "The pilot you're talking to is %s, a step junior to you: talk to them as a colleague; don't call them 'rookie', 'kid' or 'newbie'." % _a(theirs)
	elif mi == ti:
		rel = "The pilot you're talking to is %s, your equal: talk as peers. Never call them 'rookie', 'kid', 'newbie' or anything that talks down." % _a(theirs)
	else:
		rel = "The pilot you're talking to is %s, senior to you: be respectful of their experience (you might ask their advice); never call them 'rookie', 'kid' or 'newbie'." % _a(theirs)
	return "PILOT CLASS (how good a pilot is, earned by bringing completed missions home: ROOKIE, PILOT, VETERAN, ACE). %s %s Address the pilot as that relationship dictates; let it show in your confidence and tone." % [you, rel]


static func _a(id: String) -> String:
	var n := name(id)
	return "%s %s" % ["an" if n.begins_with("A") else "a", n]
