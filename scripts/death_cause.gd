class_name DeathCause
extends RefCounted
## The one place a death's cause is named (the Developer 2026-10-22: "OVERRUN" was the catch-all). The lore:
## Grappler-class and Destroyer-class CRUSH a TSF; Tank-class and Soldier-class peel it open and EAT the
## pilot. A cause string is a lookup key for a lot of consumers (the flight recorder's camera, the hall, the
## memories, the after-action), so every one of them goes through here: kind -> label (for_kind), old
## label -> new label (normalize), label -> family (family), label -> a phrase (human / sentence).
## Rename a label in LABEL (and its PHRASE) only: every lookup below is built from them.

const OVERRUN := "OVERRUN"  # (the last resort: a kind nobody named)
const LABEL := {
	"grappler": "CRUSHED: GRAPPLER-CLASS",
	"destroyer": "CRUSHED: DESTROYER-CLASS",
	"tank": "DEVOURED: TANK-CLASS",
	"warrior": "DEVOURED: SOLDIER-CLASS",
	"herd": "CRASHED INTO THE HERD",
	"tsf": "SHOT DOWN: HOSTILE TSF",
	"tsf_cut": "CUT DOWN: HOSTILE TSF",  # (a TSF's blade: a sparring TSF's, a PvP rival's, list item 38; was OVERRUN)
	# (the Fort-class, list item 41: its blows went in as kind "fort", which had no row, so they read OVERRUN)
	"fort_sting": "IMPALED: FORT-CLASS",
	"spire_breach": "BREACHED: BETA SUPERIOR",
	"spire_sweep": "STRUCK DOWN: BETA SUPERIOR",
	"fort": "CRUSHED: FORT-CLASS",
	"fort_slap": "STRUCK DOWN: FORT-CLASS",
	"fort_acid": "DISSOLVED: FORT-CLASS",
	"big": "STRUCK DOWN: LARGE BETA",  # (a mod's big BETA: BigCreature)
}
## The same, as the hall wall / memories say it (human(); sentence() is its lower case).
const PHRASE := {
	"grappler": "Crushed by a Grappler-class",
	"destroyer": "Crushed by a Destroyer-class",
	"tank": "Devoured by Tank-class",
	"warrior": "Devoured by Soldier-class",
	"herd": "Crashed into the herd",
	"tsf": "Shot down by a hostile TSF",
	"tsf_cut": "Cut down by a hostile TSF",
	"fort_sting": "Impaled by a Fort-class",
	"spire_breach": "Cockpit breached by the BETA Superior",
	"spire_sweep": "Struck down by the BETA Superior",
	"fort": "Crushed by a Fort-class",
	"fort_slap": "Struck down by a Fort-class",
	"fort_acid": "Dissolved by Fort-class acid",
	"big": "Struck down by a large BETA",
}
## A BETA damage "kind" (Swarm.player_hit / Wingman.take_damage) -> the entry in LABEL.
## The Fort-class (FortClass): "fort" the cord's slam, "fort_slap" the tail slap (and the throw's landing: PilotMech._tumble_step),
## "fort_stab" the leg stab's near miss that knocks it flat, "fort_acid" the mist; run through (the stinger, the stab) is "FORT-CLASS".
const KIND := {
	"grappler": "grappler", "grappler_slam": "grappler", "grappler_part": "grappler",
	"destroyer": "destroyer", "destroyer_clip": "destroyer", "destroyer_part": "destroyer", "destroyer_ram": "destroyer", "destroyer_top": "destroyer",
	"tank": "tank", "warrior": "warrior", "ram": "herd", "ram_tank": "herd", "tsf_round": "tsf", "tsf_sword": "tsf_cut", "tsf_grab": "tsf_cut",
	"fort": "fort", "fort_slap": "fort_slap", "fort_stab": "fort_slap", "fort_acid": "fort_acid", "fort_sting": "fort_sting",
	"spire_breach": "spire_breach", "spire_sweep": "spire_sweep",
	"big": "big",
}
## What the code said before 2026-10-22 (still passed round as a damage "what" and in old saves). "FORT-CLASS": the stinger's and
## the stab's run-through (LastResort.impaled, PilotMech.kill, Wingman._die), recorded as IMPALED: FORT-CLASS.
const LEGACY := {"GRAPPLER-CLASS": "grappler", "DESTROYER-CLASS": "destroyer", "FORT-CLASS": "fort_sting"}


## The label for a BETA kind; unknown kinds: `fallback` (OVERRUN).
static func for_kind(kind: String, fallback := OVERRUN) -> String:
	if KIND.has(kind):
		return String(LABEL[KIND[kind]])
	var k := which(kind)  # (already a label: the cling bites pass theirs)
	return String(LABEL[k]) if k != "" else fallback


## A cause as the death records store it: the old "GRAPPLER-CLASS" / "DESTROYER-CLASS" become the crush labels.
static func normalize(what: String) -> String:
	return String(LABEL[LEGACY[what]]) if LEGACY.has(what) else what


## Which entry of LABEL a cause (new label, old label, or a hall/memory phrase in any case) is, or "".
static func which(cause: String) -> String:
	var u := cause.strip_edges().to_upper()
	if LEGACY.has(u):
		return String(LEGACY[u])
	for k in LABEL:
		if u == String(LABEL[k]) or u == String(PHRASE[k]).to_upper():
			return String(k)
	return ""


## "crushed" / "devoured" / "herd" / "overrun" / "" (anything else: LASER STRIKE, CRASHED...): for consumers that only
## care about the sort of death (the after-action's weights, anything that groups causes).
static func family(cause: String) -> String:
	var k := which(cause)
	if k == "grappler" or k == "destroyer":
		return "crushed"
	if k == "tank" or k == "warrior":
		return "devoured"
	if k == "herd":
		return "herd"
	return "overrun" if cause.strip_edges().to_upper() == OVERRUN else ""


## The hall wall / record phrase ("Crushed by a Grappler-class"), or "" if `cause` isn't one of these.
static func human(cause: String) -> String:
	var k := which(cause)
	if k != "":
		return String(PHRASE[k])
	return "Overrun" if cause.strip_edges().to_upper() == OVERRUN else ""


## `human` if it's one of ours, else the cause untouched (records that already read "Killed in action" etc.).
static func tidy(cause: String) -> String:
	var h := human(cause)
	return h if h != "" else cause


## `human` with a fall-back: any other cause as the old code wrote it (capitalised).
static func hall(cause: String) -> String:
	var h := human(cause)
	return h if h != "" else cause.capitalize()


## The lower-case phrase a memory or a funeral line uses ("crushed by a grappler-class", "overrun"); any other cause: its lower case.
static func sentence(cause: String) -> String:
	var h := human(cause)
	return h.to_lower() if h != "" else cause.to_lower()


## True if two causes name the same death (a label and its phrase, any case, hyphens and spaces ignored).
static func same(a: String, b: String) -> bool:
	var ka := which(a)
	var kb := which(b)
	if ka != "" or kb != "":
		return ka == kb
	return a.to_upper().replace(" ", "").replace("-", "") == b.to_upper().replace(" ", "").replace("-", "")
