class_name MissionStatus
extends RefCounted
## A mission's STATUS (the Developer, 2026-10-09): one grade for every mission and sortie, from
## whether the objective was done and who came back, used everywhere a result is shown or kept (the
## debrief, MISSION WATCH and the ticker, the pilot and base records, multiplayer reports).
##
##   VICTORY                 objective completed, nobody lost
##   PYRRHIC VICTORY         objective completed, n lost ("PYRRHIC VICTORY - NO SURVIVORS": done,
##                           and nobody came back: it still counts as completed); or completed short
##                           of its mark (`short`: REFUGEE EXTRACTION's evacuation run to its end
##                           with under 60 % out: "PYRRHIC VICTORY - 48 % SAVED"), never a withdrawal
##   FAILURE - WITHDRAWN     objective failed or aborted (bingo, no ammo, ordered out), some or all
##                           extracted ("ALL EXTRACTED" / "3 OF 4 EXTRACTED"); with a `reason`
##                           first when the withdrawal had one ("RECALLED BY CAPT. KURENAI - ALL
##                           EXTRACTED": THE CAPTAIN'S WING's early recall)
##   TOTAL LOSS              objective failed, nobody came back
##
## Lost = killed in action (AI wingmen included: generated pilots' and Zero wing's deaths are for
## good). Extracted = alive at the end, in the machine or out of it (an ejected pilot alive at the
## debrief was picked up). Scripted story endings keep their own presentation and still get a grade
## (FIREFLIES: TOTAL LOSS). Unlocking story progress is NOT the grade: a story's own success()
## (played to one of its endings) still decides that (FIREFLIES must unlock what follows it);
## a sortie's completion is VICTORY or PYRRHIC.

const VICTORY := "victory"
const PYRRHIC := "pyrrhic"
const WITHDRAWN := "withdrawn"
const TOTAL_LOSS := "total_loss"
const COLOURS := {VICTORY: Color(0.45, 1.0, 0.6), PYRRHIC: Color(1.0, 0.78, 0.3), WITHDRAWN: Color(1.0, 0.5, 0.2), TOTAL_LOSS: Color(1.0, 0.22, 0.17)}
const TITLES := {VICTORY: "VICTORY", PYRRHIC: "PYRRHIC VICTORY", WITHDRAWN: "FAILURE - WITHDRAWN", TOTAL_LOSS: "TOTAL LOSS"}
const TITLES_JA := {VICTORY: "作戦成功", PYRRHIC: "辛勝", WITHDRAWN: "作戦失敗・撤退", TOTAL_LOSS: "全滅"}
## CP's debrief line per grade (data/radio_lines_sortie.json; said once at the debrief if it exists).
const LINES := {VICTORY: "st_sj_cp_grade_victory", PYRRHIC: "st_sj_cp_grade_pyrrhic", WITHDRAWN: "st_sj_cp_grade_withdrawn", TOTAL_LOSS: "st_sj_cp_grade_loss"}


## The grade: {id, title, title_ja, sub, colour, completed, lost, extracted, size}.
static func grade(objective_done: bool, lost: int, extracted: int, size: int, short := "", reason := "") -> Dictionary:
	var id := ""
	var sub := ""
	if objective_done and short != "":
		id = PYRRHIC
		sub = short + ("" if lost <= 0 else (", NO SURVIVORS" if extracted <= 0 else ", %d LOST" % lost))
	elif objective_done:
		if lost <= 0:
			id = VICTORY
			sub = "NO LOSSES"
		else:
			id = PYRRHIC
			sub = "NO SURVIVORS" if extracted <= 0 else "%d LOST" % lost
	elif extracted <= 0:
		id = TOTAL_LOSS
		sub = "NOBODY CAME BACK"
	else:
		id = WITHDRAWN
		sub = "ALL EXTRACTED" if extracted >= size else "%d OF %d EXTRACTED" % [extracted, size]
		if reason != "":
			sub = "%s - %s" % [reason, sub]  # (why they were withdrawn: THE CAPTAIN'S WING's recall, "RECALLED BY CAPT. KURENAI")
	return {"id": id, "title": TITLES[id], "title_ja": TITLES_JA[id], "sub": sub, "colour": COLOURS[id],
		"completed": id in [VICTORY, PYRRHIC], "lost": lost, "extracted": extracted, "size": size}


## The grade from the debrief's rows ([slot, name, alive, ...]: main.gd _results_rows).
static func from_rows(objective_done: bool, rows: Array, short := "", reason := "") -> Dictionary:
	var lost := 0
	var out := 0
	for r in rows:
		if bool(r[2]):
			out += 1
		else:
			lost += 1
	return grade(objective_done, lost, out, rows.size(), short, reason)


## One line ("PYRRHIC VICTORY - 1 LOST") for tickers, records and logs.
static func text(g: Dictionary) -> String:
	if g.is_empty():
		return ""
	return "%s - %s" % [g["title"], g["sub"]]
