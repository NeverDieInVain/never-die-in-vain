class_name SortiePayout
extends RefCounted
## THE SORTIE PAYOUT (the Developer 2026-10-26; data/sortie_payout.json, docs/laserjagd_v2.md "The payout"): commissary
## credits on each player's own debrief (main.gd _award_rewards: every co-op player is paid on their own machine). A base
## every sortie by the outcome, plus a bonus by the sortie's FINAL grade (SortieGrade.final) x the outcome's share. The
## credits are the account's (the COMMISSARY's save, user://bedroom.json "credits", shared with scripts/bedroom.gd and
## scripts/lounge_bedroom.gd): kept across pilots, the dead don't take them with them. Tests write a test save only.
## Shared: a mission pays when data/sortie_payout.json lists it (every sortie on the board; the retired LASERJAGDs too).
## The MISSION BUILDER's missions pay by kills instead (compute_custom).

const PATH := "res://data/sortie_payout.json"
const SAVE := "user://bedroom.json"
const CATALOG := "res://data/bedroom_catalog.json"
static var _d := {}
static var _last = null  # the last payout's line, read once (the COMMISSARY draws it every frame)


static func data() -> Dictionary:
	if _d.is_empty():
		var j = Mods.read_json(PATH) if FileAccess.file_exists(PATH) else null
		_d = j if j is Dictionary else {}
	return _d


## Does this mission pay? ({} = no; else its row: "bonus" false = the base only).
static func row(mission_id: String) -> Dictionary:
	return (data().get("missions", {}) as Dictionary).get(mission_id, {})


## The payout's maths (pure): {total, base, bonus, grade, outcome, text}. outcome: a MissionStatus id.
static func compute(d: Dictionary, grade: String, outcome: String, with_bonus := true) -> Dictionary:
	var base := int((d.get("base", {}) as Dictionary).get(outcome, 0))
	var bonus := 0
	if with_bonus and grade != "":
		bonus = roundi(float((d.get("grade_bonus", {}) as Dictionary).get(grade, 0)) * float((d.get("outcome_k", {}) as Dictionary).get(outcome, 0.0)))
	var tot := base + bonus
	var txt := "+%d COMMISSARY CREDITS: base %d" % [tot, base] + ((", %s grade +%d" % [grade, bonus]) if bonus > 0 else "")
	return {"total": tot, "base": base, "bonus": bonus, "grade": grade, "outcome": outcome, "text": txt}


## A MISSION BUILDER mission's pay (the Developer 2026-12-22: "can you allow rewards for custom missions", "make credits rewarded
## scale with kills"): your own kills x "per_kill", x "win_x" when the mission's won. Nothing else in it, so an empty mission pays
## nothing. (pure)
## tsf: the enemy TSFs of a mission maker's you shot down (TsfFight), "per_tsf" each.
static func compute_custom(d: Dictionary, kills: int, outcome: String, tsf := 0) -> Dictionary:
	var c: Dictionary = d.get("custom", {})
	var won := outcome in [MissionStatus.VICTORY, MissionStatus.PYRRHIC]
	var tot := roundi((maxi(kills, 0) * float(c.get("per_kill", 0.0)) + maxi(tsf, 0) * float(c.get("per_tsf", 0.0))) * (float(c.get("win_x", 1.0)) if won else 1.0))
	return {"total": tot, "kills": kills, "outcome": outcome, "text": "+%d COMMISSARY CREDITS: %d kills%s%s" % [tot, kills, "" if tsf <= 0 else (", 1 enemy TSF" if tsf == 1 else ", %d enemy TSFs" % tsf), ", doubled for the win" if won and is_equal_approx(float(c.get("win_x", 1.0)), 2.0) else ""]}


static func save_path() -> String:
	return Crash.test_path("test_bedroom.json") if Pilots._testing else SAVE  # (as the lounge bedroom: tests never touch the real save)


## Pay it into the commissary's save (made as the bedroom would make it if there's none yet). Returns the new balance.
static func pay(p: Dictionary, why: String) -> int:
	var path := save_path()
	var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var save: Dictionary
	if j is Dictionary:
		save = j
	else:
		var cat = Mods.read_json(CATALOG)
		var owned := []
		for k in ["furniture", "rugs", "posters"]:
			for id in cat[k]:
				if bool(cat[k][id].get("default", false)):
					owned.append(id)
		save = {"credits": int(cat["start_credits"]), "owned": owned, "layout": (cat["default_layout"] as Dictionary).duplicate(true)}
	save["credits"] = int(save.get("credits", 0)) + int(p.get("total", 0))
	save["last_pay"] = "%s (%s)" % [String(p.get("text", "")), why]  # (the COMMISSARY shows it: scripts/tsf_net.gd)
	_last = String(save["last_pay"])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(save, " "))
	return int(save["credits"])


## The last payout's line, for the COMMISSARY ("" = none yet).
static func last_text() -> String:
	if _last == null:
		var path := save_path()
		var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_last = String(j.get("last_pay", "")).replace(" CHITS", " COMMISSARY CREDITS") if j is Dictionary else ""  # (a line saved before the rename, the Developer 2026-12-11: "not chits -commissary credit")
	return String(_last)
