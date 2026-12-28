class_name Livery
extends RefCounted
## A TSF's paint job: main / trim / accent colours, a camouflage pattern and pixel decals on
## fixed slots. Stored in the pilot's save as Pilots.me["tsf"] (older saves only have
## {"main", "trim"}: normalize() fills in the rest). Everything here is procedural and tiny:
## a 16x16 pattern tile (triplanar on the armour boxes) and 16x16 decals, cached and shared.
##
## Livery dictionary: {"main": "#rrggbb", "trim": "#rrggbb", "accent": "#rrggbb",
##   "pattern": "solid|split|stripes|digital|splinter", "decals": {slot: decal name},
##   "rifle": "type87|type18" (WeaponMeshes.TYPES; the hangar's choice, default WeaponMeshes.DEFAULT_RIFLE): the RIGHT hand's gun,
##   and the left's too unless "rifle_l" names another (A GUN EACH HAND, list item 40, moistbobo's ask: gun_of; only kept when both
##   hands carry one-handed guns of two kinds; one gun carried: "rifle" is that gun. Read in: "rifle_r" for the right, same as "rifle"),
##   "pintle": "cannon|empty" (PINTLE_LOADS: what rides the shoulder pintle arms; "empty": the arms deploy,
##   stow and track the aim with nothing on them, the cradle a future pintle sword will ride),
##   "pylon_guns": [left, right] (THE PYLON GUNS, list item 6: a gun of THE EQUIPMENT REGISTRY with a "pylon" block in a gun
##   pylon's 87-P place, "" the 87-P; kept only for a pylon whose load is "t87": pylon_gun),
##   "aux_pylons": [left, right] (THE EXTRA PYLON ARMS, AuxPylons: what each extra arm carries, "same" (as that side's pylon), "t87",
##   "ac57", "empty" or a gun that can ride a pylon; left out when both are "same"; drawn and fired only on a machine that has them),
##   "shield": bool (the Type-92 on an arm in place of that hand's weapon: the Kagerou; ShieldBlock),
##   "shield_side": "right|left" (which arm: the right by default, the Developer 2026-10-19),
##   "shield_kind": "t92|jian|<modded id>" (which shield: Equipment "shields"; the Jian's the Developer 2026-11-12),
##   "hand_sword": "none|right|left|both|two" (HAND_SWORDS: a Type-79 carried IN THE HAND from the launch, drawn,
##   no pylon: "right" / "left" that hand, the other its gun (or the Type-92); "both" one in each hand (dual);
##   "two" one in the right, both hands on its grip, the left rifle on its hip. With the shield fitted it is
##   always the shield's other hand. SwordCqb.fit_hand; docs/cqb_module.md "Hand-carried Type-79"),
##   "jump": "detail|plain" (the Kagerou's jump units: the detailed pod, the default, or the plain one:
##   MechV3.jump_glb; the hangar's JUMP UNITS),
##   "marks": {style: [placed decals]} (the decals placed by hand in the hangar, a list per machine, a custom TSF's under its id: TsfDecals. A machine
##   with no list wears the "decals" slots, on their fixed spots, as every livery did before 0.7.6),
##   "palette": [five more colours of the player's own], "paint": {style: [painted areas]} (the hangar's ADVANCED tab, a list
##   per machine: TsfPaint, 0.7.8)}
## Loadout data (a story's persona "tsf", a debug scene's wing entry, a mission's loadouts) may give the hands
## per hand instead: "hands": {"left": "gun|shield|sword", "right": "gun|shield|sword", "grip": "one|two"}
## (normalize turns it into shield / shield_side / hand_sword; apply_loadout lays a loadout over a livery).
## On the wire (lounge hello, mission start) it travels as a short string: pack() / unpack().

const TsfPaint := preload("res://scripts/tsf_paint.gd")

## The built-in shields' wire order (append only: livery codes store a built-in's index, a modded shield's id; the shields
## themselves, their meshes and names, are THE EQUIPMENT REGISTRY's: Equipment "shields", data/equipment/shields/<id>.json).
const SHIELD_KINDS := ["t92", "jian"]


## A built-in's index on the wire, or a modded item's id (an id never parses as a number: Equipment._id_why lets
## through only a-z, 0-9, - and _, and a name of digits alone is turned away below).
static func _wire_item(id: String, builtin: Array) -> String:
	var k := builtin.find(id)
	return str(k) if k >= 0 else (id if not id.is_valid_int() else str(0))


## The wire's field back to an id: a built-in by its index, a modded one by its id IF this machine has it (never a path:
## NET_RULES 3); else dflt (another player's gear I haven't got: the default stands in on my screen).
static func _unwire_item(f: String, builtin: Array, cat: String, dflt: String) -> String:
	if f.is_valid_int():
		return String(builtin[clampi(int(f), 0, builtin.size() - 1)])
	f = f.substr(0, 40)
	return f if Equipment.has(cat, f) else dflt
## What the shoulder pintle arms carry (append only: livery codes store the index).
const PINTLE_LOADS := ["cannon", "empty", "t87", "t87sword", "ac57", "ac57sword", "dualsword", "ac57one", "bare",
	"t87_none", "sword_t87", "sword_none", "none_t87"]  # (bare: nothing on either pylon, no sword: the intro's cadets, the Developer 2026-10-25)  # (ac57one: the 57 mm on the left pylon, the right one bare: CADET, the Developer 2026-10-20)  # (dualsword: a Type-79 on each pylon, the Developer 2026-10-17)  # (t87: V3 / Kagerou, the Type-87-P on both pylons: MechV3.pose_t87; t87sword: the 87-P left, the Type-79 right; empty: the sword alone, right)
## The pylon loads the hangar issues now (the Developer 2026-10-16): the 120 mm autocannons are mothballed (to
## be redone); a livery holding "cannon" is refitted to PINTLE_DEFAULT.
const PINTLE_ISSUED := ["ac57", "ac57sword", "t87", "t87sword", "empty", "dualsword", "ac57one", "t87_none", "sword_t87", "sword_none", "none_t87"]
const PINTLE_NAMES := {"cannon": "120 MM CANNON", "empty": "SWORD ONLY", "t87": "AC TYPE 87-P x2", "t87sword": "87-P + SWORD",
	"ac57": "57 MM AUTOCANNON x2", "ac57sword": "57 MM + SWORD", "dualsword": "TYPE-79 x2", "ac57one": "57 MM x1 (RIGHT BARE)", "bare": "NOTHING (BARE PYLONS)",
	"t87_none": "87-P LEFT (RIGHT EMPTY)", "sword_t87": "SWORD LEFT + 87-P RIGHT", "sword_none": "SWORD LEFT (RIGHT EMPTY)", "none_t87": "87-P RIGHT (LEFT EMPTY)"}
## EACH PYLON ON ITS OWN (the Developer 2026-11-16: "I want to select one pintle at a time, it currently does both"): what a load puts
## on the left and the right pylon, [left, right], each "t87" (the AC Type 87-P), "ac57" (the 57 mm, obsolete: old fits only), "sword"
## (a Type-79) or "none" (empty). The livery still keeps ONE "pintle" load (old saves, story / mission / debug "pylons", the wire's
## index): pylon_sides reads it per side, pylon_load names the load for a pair (the 4 later loads fill in the 87-P / sword / empty
## pairs the old ones missed). Every game path asks per side through these, never by the load's name.
const PYLON_SIDES := {"cannon": ["cannon", "cannon"], "empty": ["none", "sword"], "t87": ["t87", "t87"], "t87sword": ["t87", "sword"],
	"ac57": ["ac57", "ac57"], "ac57sword": ["ac57", "sword"], "dualsword": ["sword", "sword"], "ac57one": ["ac57", "none"], "bare": ["none", "none"],
	"t87_none": ["t87", "none"], "sword_t87": ["sword", "t87"], "sword_none": ["sword", "none"], "none_t87": ["none", "t87"]}
## What the hangar offers on each pylon (the 57 mm isn't offered: the Developer 2026-11-16, "its kinda obsolete").
const PYLON_PICKS := ["t87", "sword", "none"]


## [left, right] for a load (an unknown name: the default's).
static func pylon_sides(load: String) -> Array:
	return (PYLON_SIDES.get(load, PYLON_SIDES[PINTLE_DEFAULT]) as Array).duplicate()


## What pylon i (0 left, 1 right) carries for a load: "t87", "ac57", "sword", "none" (or "cannon", mothballed).
static func pylon_side(load: String, i: int) -> String:
	return String(pylon_sides(load)[clampi(i, 0, 1)])


## The load for a pair (left, right); "" if there's none (a 57 mm with an 87-P: never issued).
static func pylon_load(l: String, r: String) -> String:
	for k in PYLON_SIDES:
		if PYLON_SIDES[k][0] == l and PYLON_SIDES[k][1] == r:
			return String(k)
	return ""


## The load with pylon i changed to what (the other kept); the old load if that pair has no name.
static func pylon_with(load: String, i: int, what: String) -> String:
	var s := pylon_sides(load)
	s[clampi(i, 0, 1)] = what
	var k := pylon_load(String(s[0]), String(s[1]))
	return k if k != "" else load


## Does any pylon of this load carry this ("t87", "ac57", "sword")?
static func pylon_has(load: String, what: String) -> bool:
	return what in pylon_sides(load)


## THE PYLON GUNS (list item 6): the gun on pylon i (0 left, 1 right) in the 87-P's place, a registry gun's id; "" for the 87-P itself
## (or no gun pylon there). Reads the key as it is: a normalized livery is exact.
static func pylon_gun(liv: Dictionary, i: int) -> String:
	var pg = liv.get("pylon_guns", null)
	return String(pg[clampi(i, 0, 1)]) if pg is Array and (pg as Array).size() == 2 else ""


## Both pylons' guns, [left, right] ("" each: the 87-P).
static func pylon_guns(liv: Dictionary) -> Array:
	return [pylon_gun(liv, 0), pylon_gun(liv, 1)]


## "pylon_guns" as normalize keeps it: an id per side only where the load puts a gun ("t87") and the gun can ride a pylon
## (Equipment.pylon_ok: never a path, NET_RULES 3); [] when neither has one.
static func _clean_pylon_guns(v, load: String) -> Array:
	if not v is Array or (v as Array).size() != 2:
		return []
	var out := ["", ""]
	for i in 2:
		var id := String(v[i]).substr(0, 40) if v[i] is String else ""
		if id != "" and pylon_side(load, i) == "t87" and Equipment.pylon_ok(id):
			out[i] = id
	return out if out != ["", ""] else []


## EMPTY HANDS (the Developer 2026-11-16: "an option for empty hand"): the livery's "hand_empty" ("none|left|right|both", a mask's
## names: 1 the left, 2 the right): that hand carries nothing from the launch, no rifle in it or on its hip (MechV3.fit_empty_hands),
## no gun fired for it (Weapons.hand_gun_out). Never the shield's hand, a hand sword's, or the "two" grip's left.
const HAND_EMPTIES := ["none", "left", "right", "both"]
static func empty_mask(liv: Dictionary) -> int:
	return maxi(HAND_EMPTIES.find(String(liv.get("hand_empty", "none"))), 0)
## A Type-79 in the hand from the launch (the Developer 2026-10-20; append only: livery codes store the index).
const HAND_SWORDS := ["none", "right", "left", "both", "two"]
const HAND_SWORD_NAMES := {"none": "NONE", "right": "RIGHT HAND", "left": "LEFT HAND", "both": "BOTH (DUAL)", "two": "TWO-HANDED"}
const PINTLE_DEFAULT := "t87"  # (the generic loadout, the Developer 2026-10-28: an AC Type 87 in each hand, a Type 87-P machine gun on each pylon; 2026-10-16 till then: the 57 mm autocannons)
const PATTERNS := ["solid", "split", "stripes", "digital", "splinter"]
const PATTERN_NAMES := ["SOLID", "TWO-TONE", "STRIPES", "DIGITAL CAMO", "SPLINTER CAMO"]
## Decal slots: where on the machine a decal sits (it goes with that part: lose the arm, lose
## the shoulder emblem). "jump" paints both hip jump units.
const SLOTS := ["l_shoulder", "r_shoulder", "chest", "back", "l_leg", "r_leg", "jump"]
const SLOT_NAMES := ["L SHOULDER", "R SHOULDER", "CHEST", "BACKPACK", "L LEG", "R LEG", "JUMP UNITS"]
## (append only: livery codes store the index. hinomaru: the Japanese flag, the Developer 2026-11-11: "add a japanese flag decal")
const DECALS := ["none", "number", "tri", "insignia", "lead", "wings", "frog", "skull", "sakura", "star", "tally", "hazard", "ace", "firefly", "hinomaru"]
const DECAL_NAMES := ["-", "UNIT NUMBER", "RED TRIANGLE", "SQUADRON SHIELD", "LEADER CHEVRONS", "WINGS", "FROG",
	"SKULL", "SAKURA", "STAR", "KILL TALLY", "HAZARD STRIPES", "ACE STRIPE", "FIREFLY", "HINOMARU (JAPAN)"]

const DEFAULT := {"main": "#d6d4c7", "trim": "#2b3347", "accent": "#b81f1a", "pattern": "solid",
	"decals": {"l_shoulder": "tri", "r_shoulder": "number"}}

## The machine's lights (the Developer 2026-11-11, "that will be a nice livery option"): the glowing lamps, eyes and highlight
## panels, one colour for all of them. "red" is the colour they always were.
const LIGHTS := {"red": "#ff4729", "amber": "#ff9a1f", "yellow": "#ffd23a", "green": "#4dff73", "cyan": "#33e6ff", "blue": "#4d7dff",
	"violet": "#b45cff", "white": "#f2f4ff"}
const LIGHTS_DEFAULT := "red"


static func lights_col(liv: Dictionary) -> Color:
	return Color(String(LIGHTS.get(String(liv.get("lights", LIGHTS_DEFAULT)), LIGHTS[LIGHTS_DEFAULT])))


## The Type-89 Kagerou's stock paint (scripts/mech_t89.gd): slate blue-grey, charcoal frame, yellow accents.
const KAGEROU := {"main": "#6a7eae", "trim": "#2a2e38", "accent": "#e6a81c"}


## A Kagerou's livery: the stock Raijin colours (DEFAULT's main / trim / accent, i.e. never repainted)
## become the Kagerou's own; a pilot's own scheme, pattern, decals and rifle stay as they are.
static func for_kagerou(liv: Dictionary) -> Dictionary:
	for k in ["main", "trim", "accent"]:
		if String(liv.get(k, "")).to_lower() != String(DEFAULT[k]).to_lower():
			return liv
	var out := liv.duplicate(true)
	for k in KAGEROU:
		out[k] = KAGEROU[k]
	return out


## Ready-made schemes for the hangar terminal.
const PRESETS := [
	["IMPERIAL WHITE", {"main": "#d6d4c7", "trim": "#2b3347", "accent": "#b81f1a", "pattern": "solid",
		"decals": {"l_shoulder": "tri", "r_shoulder": "number"}}],
	["KAGEROU SLATE", {"main": "#6a7eae", "trim": "#2a2e38", "accent": "#e6a81c", "pattern": "solid",
		"decals": {"l_shoulder": "insignia", "r_shoulder": "number"}}],
	["UN BLUE", {"main": "#6f8fb5", "trim": "#262e3c", "accent": "#e8e6e0", "pattern": "split",
		"decals": {"l_shoulder": "insignia", "r_shoulder": "number", "chest": "star"}}],
	["DESERT", {"main": "#c9b27a", "trim": "#5a4a32", "accent": "#8a3a1a", "pattern": "digital",
		"decals": {"l_shoulder": "star", "r_shoulder": "number", "jump": "hazard"}}],
	["NIGHT OPS", {"main": "#3a3f47", "trim": "#16181c", "accent": "#6a7a8a", "pattern": "splinter",
		"decals": {"l_shoulder": "skull", "r_shoulder": "number"}}],
	["RED ACE", {"main": "#a02420", "trim": "#1e1e22", "accent": "#e8e6e0", "pattern": "stripes",
		"decals": {"l_shoulder": "ace", "r_shoulder": "number", "chest": "skull", "l_leg": "tally"}}],
	["ROYAL GUARD", {"main": "#55307a", "trim": "#1e1a24", "accent": "#d4ad2a", "pattern": "solid",
		"decals": {"l_shoulder": "lead", "r_shoulder": "number", "chest": "sakura", "jump": "wings"}}],
	["FROG WING", {"main": "#6a7a4a", "trim": "#2a3020", "accent": "#d0c040", "pattern": "digital",
		"decals": {"l_shoulder": "frog", "r_shoulder": "number", "back": "frog"}}],
	# (the A-10 TSA's, the Developer's art: art-inbox/a10 "A10 color" and the kit photo; any machine may wear them)
	["WARTHOG CAMO", {"main": "#8c7f62", "trim": "#3d5238", "accent": "#e0601a", "pattern": "splinter",
		"decals": {"r_shoulder": "number"}}],
	["WARTHOG GREY", {"main": "#7d8a90", "trim": "#4a555c", "accent": "#2a78c8", "pattern": "solid",
		"decals": {"r_shoulder": "number"}}],
]

## The AI wingmates fly their own machines, matching their pilot suits (lounge WINGMATES).
const AI := {
	1: {"main": "#d0cdc3", "trim": "#2b3347", "accent": "#c0392b", "pattern": "split",  # KAGARI: lead, red
		"decals": {"l_shoulder": "lead", "r_shoulder": "number", "chest": "tri", "jump": "ace"}},
	2: {"main": "#8ea4c2", "trim": "#232c3e", "accent": "#2c6ac0", "pattern": "splinter",  # TSUKIKAGE: blue
		"decals": {"l_shoulder": "star", "r_shoulder": "number", "l_leg": "tally"}},
	3: {"main": "#bdb8a6", "trim": "#3a3328", "accent": "#e08a20", "pattern": "stripes",  # HAYABUSA: orange
		"decals": {"l_shoulder": "wings", "r_shoulder": "number", "jump": "hazard"}},
}


## NAMED LOADOUTS (data/loadouts.json, the Developer 2026-10-20): GUN SWEEPER, HEAVY SWEEPER, STORM VANGUARD.
## Each is the livery's weapon fields ("pintle", "shield", "shield_side"); read once.
static var _loadouts := {}


static func loadouts() -> Dictionary:
	if _loadouts.is_empty():
		var d = Mods.read_json("res://data/loadouts.json") if FileAccess.file_exists("res://data/loadouts.json") else null
		_loadouts = d if d is Dictionary else {"order": []}
	return _loadouts


## A named loadout's entry ({} for an unknown key).
static func loadout(key: String) -> Dictionary:
	var lo = loadouts().get(key, null)
	return lo if lo is Dictionary else {}


## liv with the named loadout's weapons on it (the paint untouched); an unknown key: liv as it was.
static func with_loadout(liv: Dictionary, key: String) -> Dictionary:
	var lo := loadout(key)
	if lo.is_empty():
		return liv
	# (apply_loadout: the entry's own "pylons", "shield", "shield_side", "hand_sword" / "hands"; what it leaves out:
	# no shield, nothing in the hands but the guns, so a named fit is always the same fit)
	var full := {"pylons": String(lo.get("pylons", lo.get("pintle", PINTLE_DEFAULT))), "shield": bool(lo.get("shield", false)),
		"shield_side": String(lo.get("shield_side", "right")), "hand_sword": String(lo.get("hand_sword", "none"))}
	for k in ["rifle", "rifle_l", "rifle_r"]:
		if lo.has(k):
			full[k] = lo[k]  # (the fit's own gun: the cadets' Type 87 Support; a gun a hand: gun_of)
	if lo.get("hands") is Dictionary:
		full["hands"] = lo["hands"]
		full.erase("hand_sword")
	return apply_loadout(liv, full)


## Which named loadout a livery's weapons are ("" if none matches).
static func loadout_of(liv: Dictionary) -> String:
	var l := normalize(liv)
	for k in loadouts().get("order", []):
		var w := with_loadout(l, String(k))
		if w["pintle"] == l["pintle"] and w["shield"] == l["shield"] and w["hand_sword"] == l["hand_sword"] and w["hand_empty"] == l["hand_empty"] 				and (not bool(l["shield"]) or w["shield_side"] == l["shield_side"]):
			return String(k)
	return ""


## THE WING'S OWN LOADOUTS (data/loadouts.json "wing_loadouts", the Developer 2026-11-27: "two have shield + mgun, one has
## sword+mgun, one is dual machine gun, all have 2 machine gun pintles"): the loadout key an AI pilot flies by its position in
## the flight (1 the lead .. 4); "" for a position the table leaves out.
static func wing_loadout(pos: int) -> String:
	var t = loadouts().get("wing_loadouts", null)
	return String((t as Dictionary).get(str(pos), "")) if t is Dictionary else ""


## liv with its position's wing loadout on (liv as it was where the table has none).
static func with_wing_loadout(liv: Dictionary, pos: int) -> Dictionary:
	var key := wing_loadout(pos)
	return with_loadout(liv, key) if key != "" else liv


## A livery's weapons in a line (logs: WINGFIT, --wing-log).
static func fit_text(liv: Dictionary) -> String:
	var l := normalize(liv)
	var sd := pylon_sides(String(l["pintle"]))
	for i in 2:
		if pylon_gun(l, i) != "":
			sd[i] = pylon_gun(l, i)  # (a mod's gun in the 87-P's place: list item 6)
	return "L hand %s, R hand %s, pylons %s + %s" % [hand_of(l, 0), hand_of(l, 1), sd[0], sd[1]]


static func preset(name: String) -> Dictionary:
	var key := name.to_upper().replace("_", " ")
	for p in PRESETS:
		if p[0] == key:
			return normalize(p[1])
	return normalize(DEFAULT)


static func ai(slot: int) -> Dictionary:
	return as_ai(normalize(AI.get(slot, DEFAULT)))  # (an AI wingmate's machine: AI_MARKINGS)


## AI-flown machines' markings (the Developer 2026-11-11: "generally speaking all AI should have their wing number as a decal on one
## shoulder, and a japanese flag on the other (to denote who they are who they fight for), leave them out having accents for now since
## it looks a bit too stylised, they can just use what they do now, ill change later"): these decal slots over their scheme's (the
## number on the right shoulder block, the Hinomaru on the left; the rest of their decals as they were), and no accent armour
## (MechV3.ACCENT_ZONES). MechModel lays them on a livery marked "ai" (as_ai): the wing, the other flights, the relief, the escorts,
## the allies, cutscene actors without a scheme of their own. A player's machine (co-op guests included) is never marked.
const AI_MARKINGS := {"decals": {"r_shoulder": "number", "l_shoulder": "hinomaru"}, "accent_trim": false}


## liv marked as an AI's machine (an empty livery stays one: MechModel paints it from the colours it's given, then marks it).
static func as_ai(liv: Dictionary) -> Dictionary:
	var out := liv.duplicate(true)
	if not bool(liv.get("given", false)):  # (a wingmate in a livery of the player's: worn as it was made, WingLiveries)
		out["ai"] = true
	return out


## A (normalized) livery with AI_MARKINGS laid on.
static func ai_markings(liv: Dictionary) -> Dictionary:
	var out := liv.duplicate(true)
	var dec: Dictionary = out.get("decals", {})
	for s in AI_MARKINGS["decals"]:
		dec[s] = AI_MARKINGS["decals"][s]
	out["decals"] = dec
	out.erase("marks")  # (an AI's are the flight's own: the slots above)
	out.erase("paint")
	out["accent_trim"] = AI_MARKINGS["accent_trim"]
	out["ai"] = true
	return out


## A plain two-colour scheme in the old style (default accent and markings).
static func from_colours(main_col: Color, trim_col: Color) -> Dictionary:
	var d := normalize(DEFAULT)
	d["main"] = "#" + main_col.to_html(false)
	d["trim"] = "#" + trim_col.to_html(false)
	return d


## Fill in anything missing (old saves are just {"main", "trim"}) and drop anything unknown.
static func normalize(src) -> Dictionary:
	var s: Dictionary = src if src is Dictionary else {}
	var out := {}
	for k in ["main", "trim", "accent"]:
		var v := String(s.get(k, DEFAULT[k]))
		out[k] = v if Color.html_is_valid(v) else String(DEFAULT[k])
	var pat := String(s.get("pattern", "solid"))
	out["pattern"] = pat if pat in PATTERNS else "solid"
	var dec := {}
	var sd = s.get("decals", DEFAULT["decals"])
	if sd is Dictionary:
		for slot in SLOTS:
			var n := String(sd.get(slot, "none"))
			if n in DECALS and n != "none":
				dec[slot] = n
	out["decals"] = dec
	var mk := TsfDecals.clean(s.get("marks"))  # (placed by hand: checked one by one, whoever wrote them)
	if not mk.is_empty():
		out["marks"] = mk
	var pal := TsfPaint.clean_palette(s.get("palette"))  # (the player's own colours, and what's painted with them: TsfPaint)
	if not pal.is_empty():
		out["palette"] = pal
	var pt := TsfPaint.clean(s.get("paint"))
	if not pt.is_empty():
		out["paint"] = pt
	_hands(s, out)
	out["jump"] = "plain" if String(s.get("jump", "detail")) == "plain" else "detail"
	out["lights"] = String(s.get("lights", LIGHTS_DEFAULT)) if String(s.get("lights", LIGHTS_DEFAULT)) in LIGHTS else LIGHTS_DEFAULT
	# (the gun sweeper's layout, the F-4's Jian pylons only (MechV3.jian_kinds): the pylon guns carried over the shoulders,
	# "overhead", or on the gun arms unfolded beside the hull, level and forward, "forward"; the Developer 2026-11-11: "the option
	# for 2 guns overhead (as we have it now), and 2 guns in a lore accurate forward position")
	# (forward the default, the Developer 2026-11-11: "make the forward pintle the default deployment mode (for now)"; a livery
	# saved before that (no "sweep_v") takes it too, whatever it had stored)
	out["sweep"] = "overhead" if String(s.get("sweep", "forward")) == "overhead" and int(s.get("sweep_v", 0)) >= 2 else "forward"
	out["sweep_v"] = 2
	if bool(s.get("sweep_free", false)):
		out["sweep_free"] = true  # (the Pose Lab / Cockpit Poser: the picked layout kept with a two-handed gun, MechV3.jian_mode; it was dropped here)
	if bool(s.get("ai", false)):
		out["ai"] = true  # (an AI's machine: AI_MARKINGS)
	if bool(s.get("given", false)):
		out["given"] = true  # (kept through a refit: as_ai)
	out["accent_trim"] = bool(s.get("accent_trim", true))  # (the model's accent armour, MechV3.ACCENT_ZONES; AI machines off)
	# (THE PAULDRON RACKS, list item 32: a mod's Equipment "racks" id, kept while this machine has that item; drawn and fired only
	# on a machine that declares mounts: PauldronRack)
	var rk := String(s.get("rack", "")).substr(0, 40) if s.get("rack", "") is String else ""
	if rk != "" and Equipment.has("racks", rk):
		out["rack"] = rk
	var pg := _clean_pylon_guns(s.get("pylon_guns"), String(out["pintle"]))  # (THE PYLON GUNS, list item 6: a mod's gun in a pylon's 87-P place)
	if not pg.is_empty():
		out["pylon_guns"] = pg
	var ax := AuxPylons.clean_loads(s.get("aux_pylons"))  # (THE EXTRA PYLON ARMS: never a path, NET_RULES 3)
	if not ax.is_empty():
		out["aux_pylons"] = ax
	return out


## normalize's part for the hands (the guns, the shield, the hand swords, the empty ones, and the pylons' load beside them): s's into out.
static func _hands(s: Dictionary, out: Dictionary) -> void:
	var iss := WeaponMeshes.issued()
	var rifle := String(s.get("rifle_r", s.get("rifle", WeaponMeshes.DEFAULT_RIFLE)))
	rifle = rifle if rifle in iss else WeaponMeshes.DEFAULT_RIFLE  # (old guns mothballed: refitted)
	var rifle_l := String(s.get("rifle_l", rifle))  # (an old save's, a mod's, a code's lone "rifle": both hands)
	rifle_l = rifle_l if rifle_l in iss else WeaponMeshes.DEFAULT_RIFLE
	out["rifle"] = rifle
	var pin := String(s.get("pintle", PINTLE_DEFAULT))
	out["pintle"] = pin if pin in PINTLE_ISSUED or pin == "bare" else PINTLE_DEFAULT  # (bare isn't issued in the hangar, but a story's cadets fly it)
	out["shield"] = bool(s.get("shield", false))
	out["shield_side"] = "left" if String(s.get("shield_side", "right")) == "left" else "right"
	var sk := String(s.get("shield_kind", "t92"))
	out["shield_kind"] = sk if Equipment.has("shields", sk) else "t92"
	var hs := String(s.get("hand_sword", "none"))
	var he := String(s.get("hand_empty", "none"))
	if s.get("hands") is Dictionary:  # (per hand: {"left": "gun|shield|sword", "right": ..., "grip": "one|two"})
		var hd: Dictionary = s["hands"]
		var hl := String(hd.get("left", hd.get("l", "gun"))).to_lower()
		var hr := String(hd.get("right", hd.get("r", "gun"))).to_lower()
		out["shield"] = hl == "shield" or hr == "shield"
		if out["shield"]:
			out["shield_side"] = "left" if hl == "shield" and hr != "shield" else "right"
		hs = "none"
		he = HAND_EMPTIES[(1 if hl in ["empty", "none"] else 0) | (2 if hr in ["empty", "none"] else 0)]
		if hl == "sword" and hr == "sword":
			hs = "both"
		elif hr == "sword":
			hs = "two" if String(hd.get("grip", "one")) == "two" and hl != "shield" else "right"
		elif hl == "sword":
			hs = "left"
	if not hs in HAND_SWORDS:
		hs = "none"
	if out["shield"] and hs != "none":
		hs = "left" if out["shield_side"] == "right" else "right"  # (the shield's other hand, whatever was asked)
	out["hand_sword"] = hs
	var em := maxi(HAND_EMPTIES.find(he), 0)  # (an empty hand: never the shield's or a hand sword's, those hold them)
	if out["shield"]:
		em &= ~(1 if out["shield_side"] == "left" else 2)
	em &= ~int(MechV3.HAND_SWORD_MASK.get(hs, 0))
	if hs == "two":
		em &= ~1  # (both hands on the right's grip)
	out["hand_empty"] = HAND_EMPTIES[em]
	# (A GUN EACH HAND, list item 40: "rifle_l" kept only while both hands carry guns of two kinds, neither two-handed; one gun
	# carried, "rifle" is that one, so whatever reads "the" hand gun reads the gun in hand. The "two" grip's left rifle on its hip counts.)
	var gun_l: bool = not (out["shield"] and out["shield_side"] == "left") and (em & 1) == 0 and not hs in ["both", "left"]
	var gun_r: bool = not (out["shield"] and out["shield_side"] == "right") and (em & 2) == 0 and not hs in ["both", "right", "two"]
	if gun_l and not gun_r:
		out["rifle"] = rifle_l
	elif gun_l and gun_r and rifle_l != rifle and not WeaponMeshes.two_handed(rifle) and not WeaponMeshes.two_handed(rifle_l):
		out["rifle_l"] = rifle_l


## Only the hands of a saved fit, cleaned as normalize does: for gun_of asked several times a tick (WeaponMeshes.player_type), where the
## whole fit's marks, paint and decals aren't wanted (perf 2026-12-22).
static func hands_only(src) -> Dictionary:
	var out := {}
	_hands(src if src is Dictionary else {}, out)
	return out


## A loadout laid over a livery (story / mission loadouts, debug scenes): "pylons" or "pintle" (PINTLE_LOADS),
## "shield", "shield_side", "hand_sword", or "hands" (per hand, see the top). Unnamed keys stay as they were.
static func apply_loadout(liv: Dictionary, lo: Dictionary) -> Dictionary:
	var out := liv.duplicate(true)
	if lo.has("pylons") or lo.has("pintle"):
		out["pintle"] = String(lo.get("pylons", lo.get("pintle", PINTLE_DEFAULT)))
		if not lo.has("pylon_guns"):
			out.erase("pylon_guns")  # (a fit naming its pylons names the game's 87-P: THE PYLON GUNS, list item 6)
	for k in ["shield", "shield_side", "shield_kind", "hand_sword", "hands", "rifle", "rifle_l", "rifle_r", "hand_empty", "rack", "pylon_guns", "aux_pylons"]:
		if lo.has(k):
			out[k] = lo[k]
	if lo.has("rifle") and not lo.has("rifle_l"):
		out.erase("rifle_l")  # (a fit naming one gun: both hands, gun_of)
	if lo.has("rifle") and not lo.has("rifle_r"):
		out.erase("rifle_r")
	if lo.has("hand_sword") and not lo.has("hands"):
		out.erase("hands")
	if (lo.has("hand_sword") or lo.has("shield")) and not lo.has("hand_empty") and not lo.has("hands"):
		out["hand_empty"] = "none"  # (a fit naming the hands without an empty one: both hands carry, as before)
	return normalize(out)


## What hand i (0 left, 1 right) carries: "gun", "shield", "sword", "holstered" (the "two" grip's left rifle) or "empty".
static func hand_of(liv: Dictionary, i: int) -> String:
	var l := normalize(liv)
	if l["shield"] and (l["shield_side"] == "left") == (i == 0):
		return "shield"
	if empty_mask(l) & (1 << i):
		return "empty"
	match String(l["hand_sword"]):
		"both":
			return "sword"
		"right", "two":
			if i == 1:
				return "sword"
			return "holstered" if l["hand_sword"] == "two" else "gun"
		"left":
			if i == 0:
				return "sword"
	return "gun"


## Hand i's gun (0 left, 1 right): "rifle_l" for the left when it carries a gun of its own kind, else "rifle" (A GUN EACH HAND, list
## item 40; an old save's, a mod's, an old code's lone "rifle" is both hands'). Reads the keys as they are: a normalized livery is exact.
static func gun_of(liv: Dictionary, i: int) -> String:
	if i == 0 and liv.has("rifle_l"):
		return String(liv["rifle_l"])
	return String(liv.get("rifle", WeaponMeshes.DEFAULT_RIFLE))


## liv with one gun in both hands (the left's own gone): every fit that names a single "rifle".
static func set_gun(liv: Dictionary, gun: String) -> Dictionary:
	liv["rifle"] = gun
	liv.erase("rifle_l")
	liv.erase("rifle_r")
	return liv


## The hands in one line (the hangar, the bug note, the HUD): "L HAND TYPE-87   R HAND TYPE-79".
static func hands_text(liv: Dictionary) -> String:
	var l := normalize(liv)
	var gn := [String(Equipment.gun(gun_of(l, 0)).get("name", "TYPE-87")), String(Equipment.gun(gun_of(l, 1)).get("name", "TYPE-87"))]  # (each hand's gun's registry name)
	var out := ""
	for i in 2:
		var names := {"gun": gn[i], "shield": MechV3.shield_name(l), "sword": "TYPE-79", "holstered": gn[i] + " (HIP)", "empty": "EMPTY"}
		out += ("L HAND %s" if i == 0 else "   R HAND %s") % names[hand_of(l, i)]
	return out + ("   2H GRIP" if String(l["hand_sword"]) == "two" else "")


static func col(liv: Dictionary, key: String) -> Color:
	return Color.html(String(liv.get(key, DEFAULT[key])))


# --- wire format: "rrggbb.rrggbb.rrggbb.P.DDDDDDD.R.L.S.H.J" (pattern index, one base-36 char per slot,
# rifle type index (a modded gun: its id), pintle load index, the shield (0 none, 1 left, 2 right), the hand sword (HAND_SWORDS
# index), the jump units (0 detail, 1 plain), the gun layout, the shield kind (a modded one: its id), the empty hands (HAND_EMPTIES index); old codes without
# the later fields mean the defaults, and old readers ignore them). Last, only when the machine you fly has decals placed by
# hand: ".<style>:<base64>" (TsfDecals.pack_marks; NET_PROTOCOL 107), and only when it's painted by part another of the same
# (TsfPaint.pack; NET_PROTOCOL 108; the decals' field is there then, if empty). marks false: the paint and fit alone. After them, only
# when the left hand carries a gun of its own kind ("rifle_l", A GUN EACH HAND, list item 40): its gun as the rifle field is (the two
# before it there then, if empty; an older reader ignores it and shows the right's gun in both hands: no protocol change). After
# that, only when a pauldron rack is fitted ("rack", list item 32): its id (the fields before it there, if empty; an older reader
# ignores it: no racks drawn). After that, only when a pylon carries a mod's gun ("pylon_guns", list item 6): "<left id>,<right id>"
# ("" the 87-P; the fields before it there, if empty; an older reader ignores it and shows the 87-P: no protocol change). After that, only
# when an extra pylon arm's load isn't "same" ("aux_pylons", AuxPylons): "<left>,<right>" (the same; an older reader draws them "same") ---

static func pack(liv: Dictionary, marks := true) -> String:
	var l := normalize(liv)
	var d := ""
	for slot in SLOTS:
		d += "0123456789abcdefghijklmnopqrstuvwxyz"[DECALS.find(String(l["decals"].get(slot, "none")))]
	var mk := TsfDecals.pack_marks(l.get("marks", {}), MechModel.player_style()) if marks and l.has("marks") else ""
	var pt := TsfPaint.pack(l, MechModel.player_style()) if marks and l.has("paint") else ""
	var gl := l.has("rifle_l")
	var pg := ",".join(PackedStringArray(pylon_guns(l))) if l.has("pylon_guns") else ""
	var rk := String(l.get("rack", ""))
	var ax := ",".join(PackedStringArray(l["aux_pylons"])) if l.has("aux_pylons") else ""
	var on := gl or rk != "" or pg != "" or ax != ""  # (a later field follows: the ones before it written, if empty)
	return "%s.%s.%s.%d.%s.%s.%d.%d.%d.%d.%d.%s.%d" % [String(l["main"]).trim_prefix("#"), String(l["trim"]).trim_prefix("#"),
		String(l["accent"]).trim_prefix("#"), PATTERNS.find(l["pattern"]), d, _wire_item(l["rifle"], WeaponMeshes.TYPES),
		PINTLE_LOADS.find(l["pintle"]), (2 if l["shield_side"] == "right" else 1) if l["shield"] else 0, HAND_SWORDS.find(l["hand_sword"]),
		1 if l["jump"] == "plain" else 0, 1 if l["sweep"] == "forward" else 0, _wire_item(l["shield_kind"], SHIELD_KINDS), empty_mask(l)] + ("." + mk if mk != "" or pt != "" or on else "") + ("." + pt if pt != "" or on else "") \
		+ ("." + (_wire_item(String(l["rifle_l"]), WeaponMeshes.TYPES) if gl else "") if on else "") + ("." + rk if rk != "" or pg != "" or ax != "" else "") \
		+ ("." + pg if pg != "" or ax != "" else "") + ("." + ax if ax != "" else "")


static func unpack(s: String) -> Dictionary:
	var p := s.split(".")
	if p.size() < 5:
		return {}
	var dec := {}
	for i in mini(p[4].length(), SLOTS.size()):
		var k := "0123456789abcdefghijklmnopqrstuvwxyz".find(p[4][i])
		if k > 0 and k < DECALS.size():
			dec[SLOTS[i]] = DECALS[k]
	var rifle: String = _unwire_item(p[5], WeaponMeshes.TYPES, "guns", WeaponMeshes.DEFAULT_RIFLE) if p.size() > 5 else WeaponMeshes.DEFAULT_RIFLE
	var pin: String = PINTLE_LOADS[clampi(int(p[6]), 0, PINTLE_LOADS.size() - 1)] if p.size() > 6 else PINTLE_DEFAULT
	var pt := TsfPaint.unpack(p[14]) if p.size() > 14 else {}
	var rifle_l: String = _unwire_item(p[15], WeaponMeshes.TYPES, "guns", WeaponMeshes.DEFAULT_RIFLE) if p.size() > 15 and p[15] != "" else rifle  # (the left's own gun: list item 40)
	return normalize({"main": "#" + p[0], "trim": "#" + p[1], "accent": "#" + p[2],
		"pattern": PATTERNS[clampi(int(p[3]), 0, PATTERNS.size() - 1)], "decals": dec, "rifle": rifle, "rifle_l": rifle_l, "pintle": pin,
		"shield": p.size() > 7 and int(p[7]) > 0, "shield_side": "left" if p.size() > 7 and int(p[7]) == 1 else "right",
		"hand_sword": HAND_SWORDS[clampi(int(p[8]), 0, HAND_SWORDS.size() - 1)] if p.size() > 8 else "none",
		"jump": "plain" if p.size() > 9 and int(p[9]) == 1 else "detail",
		"sweep": "overhead" if p.size() > 10 and int(p[10]) == 0 else "forward", "sweep_v": 2,
		"shield_kind": _unwire_item(p[11], SHIELD_KINDS, "shields", "t92") if p.size() > 11 else "t92",
		"hand_empty": HAND_EMPTIES[clampi(int(p[12]), 0, 3)] if p.size() > 12 else "none",
		"marks": TsfDecals.unpack_marks(p[13]) if p.size() > 13 else {}, "palette": pt.get("palette"), "paint": pt.get("paint"),
		"rack": p[16] if p.size() > 16 else "",  # (normalize keeps it only if this machine has that rack: never a path, NET_RULES 3)
		"pylon_guns": Array(p[17].split(",")).slice(0, 2) if p.size() > 17 else [],
		"aux_pylons": Array(p[18].split(",")).slice(0, 2) if p.size() > 18 else []})  # (THE EXTRA PYLON ARMS: AuxPylons.clean_loads in normalize)  # (THE PYLON GUNS: the same, each a gun this machine has that can ride a pylon)


# --- materials (cached: a wreck duplicates before darkening, nothing else edits them) ---

static var _mats := {}
static var _texs := {}
static var _quad: QuadMesh


static func _mat(c: Color) -> StandardMaterial3D:
	var key := "c" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.roughness = 0.8
		_mats[key] = m
	return _mats[key]


const CAMO_TILE_M := 6.0  # (a pattern's one 16 px tile, m: ~0.37 m camo pixels)
## The armour materials for a livery: {"lt": upper armour, "lo": lower armour (legs, forearms,
## skirts), "dk": trim, "fr": frame, "acc": accent}.
static func materials(liv: Dictionary) -> Dictionary:
	var main := col(liv, "main")
	var trim := col(liv, "trim")
	var out := {"dk": _mat(trim), "fr": _mat(trim.darkened(0.35)), "acc": _mat(col(liv, "accent"))}
	match String(liv["pattern"]):
		"split":
			out["lt"] = _mat(main)
			out["lo"] = _mat(main.lerp(trim, 0.45))
		"stripes", "digital", "splinter":
			var key := "p%s%s%s" % [liv["pattern"], liv["main"], liv["trim"]]
			if not _mats.has(key):
				var m := StandardMaterial3D.new()
				m.albedo_texture = _pattern_tex(String(liv["pattern"]), main, trim)
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				m.uv1_triplanar = true  # box-local projection: no UVs needed, each box gets its own patch
				m.uv1_scale = Vector3.ONE / 6.0  # one 16 px tile per 6 m: ~0.37 m camo pixels
				m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
				m.roughness = 0.8
				_mats[key] = m
			out["lt"] = _mats[key]
			out["lo"] = _mats[key]
		_:
			out["lt"] = _mat(main)
			out["lo"] = out["lt"]
	return out


## A decal quad's material (alpha-scissored: no sorting, no blending), or null for "none".
static func decal_material(name: String, accent: Color, number: int) -> StandardMaterial3D:
	if name == "none" or not (name in DECALS):
		return null
	var key := "d%s%s%d" % [name, "" if name == "hinomaru" else accent.to_html(false), number if name == "number" else 0]  # (the flag never takes the accent: one material for every machine)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = decal_texture(name, accent, number)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		m.roughness = 0.9
		_mats[key] = m
	return _mats[key]


static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad


# --- pattern tiles (16x16, seamless) ---

static func _pattern_tex(pat: String, main: Color, trim: Color) -> ImageTexture:
	var tones := [main, main.darkened(0.25), trim.lerp(main, 0.3)]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cells := []  # digital: 4x4 cells of 4x4 px, each split into 2x2 px blocks
	for i in 64:
		cells.append(rng.randi() % 7)
	for y in 16:
		for x in 16:
			var t := 0
			match pat:
				"stripes":  # bold diagonal bands of the dark tone
					var v := (x + y * 2) % 16
					t = 2 if v < 4 else (1 if v == 4 or v == 15 else 0)
				"digital":  # blocky pixel camo: 2x2 px blocks, wrapping
					var c: int = cells[(y / 2) * 8 + (x / 2)]
					var n: int = cells[((y / 2 + 1) % 8) * 8 + (x / 2)]
					t = 0 if c < 3 else (1 if c < 5 else 2)
					if t == 0 and n >= 5:
						t = 1  # let the dark tones bleed downward a little: clumps, not noise
				"splinter":  # sharp-edged shards: three periodic slanted cuts
					var a := 1 if (x * 1 + y * 2) % 16 < 7 else 0
					var b := 1 if (x * 3 + 16 - y) % 16 < 8 else 0
					var c2 := 1 if (16 - x + y * 3) % 16 < 5 else 0
					t = [0, 1, 0, 2, 1, 0, 2, 1][a + b * 2 + c2 * 4]
			img.set_pixel(x, y, tones[t])
	return ImageTexture.create_from_image(img)


# --- decals: 16x16 pixel art, outlined ---

const _ART := {
	"firefly": [  # Hotaru Flight's emblem (Story Mission 1): a firefly, its tail lit in the accent
		"................",
		".....W....W.....",
		"......W..W......",
		".......KK.......",
		"..WWW.KKKK.WWW..",
		".WWWWWKKKKWWWWW.",
		".WWWWWKKKKWWWWW.",
		"..WWWWRKKRWWWW..",
		"...WW.RKKR.WW...",
		"......RKKR......",
		"......AAAA......",
		".A...AAAAAA...A.",
		".....AAAAAA.....",
		"......AAAA......",
		"...A...AA...A...",
		"................"],
	"skull": [
		"................",
		"................",
		"....WWWWWWWW....",
		"...WWWWWWWWWW...",
		"..WWWWWWWWWWWW..",
		"..WWWWWWWWWWWW..",
		"..WW...WW...WW..",
		"..WW...WW...WW..",
		"..WWW.WWWW.WWW..",
		"...WWWWW.WWWW...",
		"....WWW...WW....",
		".....WWWWWW.....",
		".....W.W.W.W....",
		".....W.W.W.W....",
		"................",
		"................"],
	"frog": [
		"................",
		"..WWW......WWW..",
		".WWWWW....WWWWW.",
		".WW.WWGGGGWW.WW.",
		".WW.WWGGGGWW.WW.",
		".GWWWGGGGGGWWWG.",
		"GGGGGGGGGGGGGGGG",
		"GGgGGGGGGGGGGgGG",
		"GGGgggggggggggGG",
		"GGGGGGGGGGGGGGGG",
		".GGGGRRRRRRGGGG.",
		"..GGGGGGGGGGGG..",
		"...GGGGGGGGGG...",
		"................",
		"................",
		"................"],
	"wings": [
		"................",
		"................",
		"WW............WW",
		"WWWW........WWWW",
		".WWWWW....WWWWW.",
		".WWWWWW..WWWWWW.",
		"..WWWWWAAWWWWW..",
		"..WWWWAAAAWWWW..",
		"...WWWAAAAWWW...",
		"....WWWAAWWW....",
		".....WW..WW.....",
		"......W..W......",
		"................",
		"................",
		"................",
		"................"],
	"sakura": [
		"................",
		".......PP.......",
		"......PPPP......",
		"......PPPP......",
		"..PPP..PP..PPP..",
		"..PPPPPppPPPPP..",
		"...PPPpYYpPPP...",
		"....PPYYYYPP....",
		"....PpYYYYpP....",
		"...PPPPYYPPPP...",
		"...PPPP..PPPP...",
		"..PPPP....PPPP..",
		"..PPP......PPP..",
		"...P........P...",
		"................",
		"................"],
	"insignia": [
		"................",
		"..WWWWWWWWWWWW..",
		"..WAAAAAAAAAAW..",
		"..WAAAAWWAAAAW..",
		"..WAAAWWWWAAAW..",
		"..WAAWWAAWWAAW..",
		"..WAWWAAAAWWAW..",
		"..WAAAAWWAAAAW..",
		"..WAAAWWWWAAAW..",
		"...WAWWAAWWAW...",
		"...WAAAAAAAAW...",
		"....WAAAAAAW....",
		".....WAAAAW.....",
		"......WAAW......",
		".......WW.......",
		"................"],
	"lead": [
		"................",
		"................",
		".......AA.......",
		"......AAAA......",
		".....AAAAAA.....",
		"....AAA..AAA....",
		"...AAA....AAA...",
		"..AAA..AA..AAA..",
		"..AA..AAAA..AA..",
		"......AAAAA.....",
		".....AAA..AAA...",
		"....AAA....AAA..",
		"...AAA......AA..",
		"..AAA...........",
		"................",
		"................"],
}

const _FONT := {"0": "111101101101111", "1": "010110010010111", "2": "111001111100111", "3": "111001111001111",
	"4": "101101111001001", "5": "111100111001111", "6": "111100111101111", "7": "111001010010010",
	"8": "111101111101111", "9": "111101111001111"}


static func decal_texture(name: String, accent: Color, number: int) -> ImageTexture:
	var key := "%s%s%d" % [name, "" if name == "hinomaru" else accent.to_html(false), number]
	if not _texs.has(key):
		_texs[key] = ImageTexture.create_from_image(decal_image(name, accent, number))
	return _texs[key]


## A built-in decal's picture (DECALS and DecalArt.MORE): 16 px square, the flag 48.
static func decal_image(name: String, accent: Color, number: int) -> Image:
	if name == "hinomaru":
		return _hinomaru_img()
	var pal := {"W": Color(0.94, 0.93, 0.88), "K": Color(0.08, 0.08, 0.1), "A": accent, "R": Color(0.75, 0.15, 0.12),
		"G": Color(0.36, 0.66, 0.28), "g": Color(0.16, 0.34, 0.14), "P": Color(0.97, 0.66, 0.78), "p": Color(0.85, 0.4, 0.55),
		"Y": Color(0.98, 0.84, 0.3), "U": Color(0.29, 0.53, 0.8)}
	var g := []  # 16 rows of 16 palette chars
	for y in 16:
		g.append(".".repeat(16))
	var outline := true
	match name:
		"number":
			var s := "%02d" % clampi(number, 0, 99)
			for d in 2:
				var f: String = _FONT[s[d]]
				for py in 5:
					for px in 3:
						if f[py * 3 + px] == "1":
							for sy in 2:
								for sx in 2:
									_put(g, 1 + d * 8 + px * 2 + sx, 3 + py * 2 + sy, "W")
		"tri":
			for y in range(3, 13):
				var half := (13 - y) * 0.62
				for x in 16:
					if absf(x + 0.5 - 8.0) <= half:
						_put(g, x, y, "A")
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var r := 7.4 if i % 2 == 0 else 3.0
				var a := -PI * 0.5 + i * PI / 5.0
				pts.append(Vector2(8, 8.4) + Vector2(cos(a), sin(a)) * r)
			for y in 16:
				for x in 16:
					if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
						_put(g, x, y, "W")
		"tally":
			for k in 4:
				for y in range(3, 13):
					_put(g, 2 + k * 3, y, "W")
			for i in 12:
				_put(g, 1 + i, 11 - int(i * 0.62), "W")
			for y in range(3, 13):
				_put(g, 14, y, "W")
		"hazard":
			outline = false
			for y in 16:
				for x in 16:
					_put(g, x, y, "Y" if ((x + y) / 4) % 2 == 0 else "K")
		"ace":
			outline = false
			for y in 16:
				for x in 16:
					var v := y - x * 0.5
					if v >= 2.0 and v < 9.0:
						_put(g, x, y, "A" if v >= 3.0 and v < 8.0 else "W")
		"n0", "n1", "n2", "n3", "n4", "n5", "n6", "n7", "n8", "n9":  # (one digit, as the unit number's: DecalArt)
			var f: String = _FONT[name[1]]
			for py in 10:
				for px in 6:
					if f[(py / 2) * 3 + px / 2] == "1":
						_put(g, 5 + px, 3 + py, "W")
		_:
			var art: Array = _ART[name] if _ART.has(name) else DecalArt.ART[name]
			for y in 16:
				g[y] = String(art[y]).rpad(16, ".").substr(0, 16)
	if outline:
		var o := g.duplicate()
		for y in 16:
			for x in 16:
				if String(g[y])[x] != ".":
					continue
				for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + dv.x
					var ny: int = y + dv.y
					if nx >= 0 and nx < 16 and ny >= 0 and ny < 16 and String(g[ny])[nx] != "." and String(g[ny])[nx] != "K":
						_put(o, x, y, "K")
						break
		g = o
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var ch := String(g[y])[x]
			img.set_pixel(x, y, pal[ch] if pal.has(ch) else Color(0, 0, 0, 0))
	return img


## The Hinomaru (the national flag of Japan): a white field 2:3, a crimson disc 3/5 of its height across, centred; on a
## square decal, the field across the middle with a dark outline like the other decals'. Finer than the 16 px emblems (48 px:
## a 16 px disc would be a blocky octagon), the same nearest-filtered alpha-scissor material.
static func _hinomaru_img() -> Image:
	const N := 48
	const H := 32  # (the field: 48 x 32, 2:3)
	var top := (N - H) / 2
	var white := Color(0.94, 0.93, 0.88)
	var red := Color(0.737, 0.0, 0.176)  # (#bc002d)
	var outline := Color(0.08, 0.08, 0.1)
	var r := H * 0.3  # (the disc: 3/5 of the height across)
	var c := Vector2(N * 0.5, top + H * 0.5)
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(top, top + H):
		for x in N:
			var edge := x == 0 or x == N - 1 or y == top or y == top + H - 1
			img.set_pixel(x, y, outline if edge else (red if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r else white))
	return img


static func _put(g: Array, x: int, y: int, ch: String) -> void:
	if x < 0 or x > 15 or y < 0 or y > 15:
		return
	var row: String = g[y]
	g[y] = row.substr(0, x) + ch + row.substr(x + 1)
