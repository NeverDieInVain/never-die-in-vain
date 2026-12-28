class_name DuelPuppet
extends MeleeAI
## A SPARRING TSF (the Developer 2026-10-16: a CQB debug scene with a TSF that walks at you in a two-handed
## sword grip; then "my opponent never approaches me to swordfight": it fights). Since 2026-10-18 it is a
## hostile MeleeAI (scripts/melee_ai.gd) held to its legs (`modes` ["foot"]: no drive-bys, no jumps), going for
## you alone, getting back up when it's put down (spar). It fights as its pilot class (a debug scene wing entry's
## "class", default VETERAN): its tell (the held wind-up), which cuts, its reads, parries and counters, its
## spacing and its mistakes are the class's (data/pilot_ranks.json "melee").
## Your cuts find it through the "sword_target" group; your parry stuns it (SwordCqb.defend -> parried_by_player).

var p: PilotMech
var hits: int:
	get:
		return int((stats.get(String(w.callsign), {}) as Dictionary).get("hits", 0.0))
var parried: int:
	get:
		return int((stats.get(String(w.callsign), {}) as Dictionary).get("parried", 0.0))


func _init(wm: Wingman, player: PilotMech, p_cls := "VETERAN", p_modes := ["foot"]) -> void:
	w = wm
	p = player
	name = "DuelPuppet"
	hostile = true
	spar = true
	foe_pick = "me"
	modes = p_modes
	wm.hostile = true
	wm.melee = self
	(func() -> void:
		if get_parent() == null:
			wm.add_child(self)
		setup(p_cls)).call_deferred()
