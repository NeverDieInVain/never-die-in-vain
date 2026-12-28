class_name ChibiOutfits
## Outfits for the lobby chibi: what the body WEARS, swapped without touching the head or the body's shape
## (Chibi._build reads look["outfit"]). An outfit is a palette plus a few detail flags over the same body mesh:
## suit = the suit cloth; panel = piping / inset panels down the outside of the arms and legs ("trim": the
## pilot's trim colour, look["trim"] else look["suit"]); panel_w = their width (thin = piping); plate = the low
## armour (elbows, knees, shins); shoulder = the pauldrons (default plate); collar = the high collar (default the
## suit, a shade lighter); harness = false drops the webbing, belt and buckles; piping = trim lines down the
## torso front and back; knee_light = the round light on each knee plate; strap / buckle = the harness webbing and
## its metal; glove / boot; spine = the reinforced spine piece + seat hardpoint on the back.
## No outfit (or an unknown id) = the old navy fortified suit, with the pilot's colour on the shoulders.
##
## THE PILOT SUIT (the Developer 2026-10-19): "hardsuit", the original radio portraits' suit
## (docs/gpt/images/v1-hardsuit-design-sheet-20261019084130.png, male: v1-hardsuit-male-sheet-20261019085008.png):
## in the original chibi's navy and greys (the Developer 2026-10-19: all-black "is a bit hard to read in game"),
## thin piping in the pilot's TRIM colour (cosmetic: the wardrobe's TRIM slot), light grey shoulder plates and
## high collar, knee lights, the spine plates + hardpoint; NO chest plate. No headgear (the chibi has none). RANK is on the shoulder plates'
## (look["rank"]: CADET bare, ROOKIE 1 dark bar, PILOT 2, VETERAN 3, ACE one gold bar, KENSEI a gold + a red bar;
## simple marks, the plate never recoloured).
## THE FLIGHT SUIT, closer to the loading screens' (2026-10-24): darker, bolder piping, low round light-grey shoulder caps,
## no knee or shin plates ("shin_plates": false; the loading art's legs are plain suit),
## the trim round the collar, white cuffs and boot bands ("band"; "collar_trim").
## BASE CASUAL (the Developer 2026-10-24, "tank top, uniform trousers"): "casual" = a black sleeveless turtleneck, bare
## arms and hands, navy cargo trousers ("lower") bloused over the boots, a black belt + buckle, dog tags ("dog_tags"); no armour.
## The v2 class-colour suits (suit_ace ...) are parked: kept, worn by nobody.

const OUTFITS := {
	"hardsuit": {"name": "Hardsuit", "suit": "#1d2230", "panel": "trim", "panel_w": 0.014, "plate": "#3c4558",
		"shoulder": "#aeb4c0", "collar": "#2a3142", "collar_trim": true, "band": "#a9afba", "harness": false, "piping": true,
		"shin_plates": false, "chest_plate": false, "strap": "#0d0c10", "buckle": "#8e939d", "glove": "#101014", "boot": "#121217", "spine": true},
	# civilian clothes (the intro's family home, 2026-10-24): the casual build with sleeves ("sleeves": the arms in the top's colour) and no tags
	"civvies_mum": {"name": "Cardigan", "casual": true, "sleeves": true, "suit": "#7d9a7a", "lower": "#4a4e63", "collar": "#e9e2cf", "panel": "#000000",
		"panel_w": 0.0, "plate": "#4a4e63", "harness": false, "chest_plate": false, "strap": "#5a4a3a", "buckle": "#b0a890", "glove": "#101014", "boot": "#3a2e28"},
	"civvies_dad": {"name": "Sweater", "casual": true, "sleeves": true, "suit": "#465f86", "lower": "#55545a", "collar": "#e6e6e0", "panel": "#000000",
		"panel_w": 0.0, "plate": "#55545a", "harness": false, "chest_plate": false, "strap": "#2a2622", "buckle": "#a09a90", "glove": "#101014", "boot": "#2a2420"},
	"civvies_kid": {"name": "T-shirt", "casual": true, "sleeves": false, "suit": "#4f9aa4", "lower": "#33456a", "collar": "#4f9aa4", "panel": "#000000",
		"panel_w": 0.0, "plate": "#33456a", "harness": false, "chest_plate": false, "strap": "#202024", "buckle": "#9a9aa0", "glove": "#101014", "boot": "#d8d8dc"},
	"civvies_me": {"name": "Hoodie", "casual": true, "sleeves": true, "suit": "#5b5f6e", "lower": "#2f3a55", "collar": "#5b5f6e", "panel": "#000000",
		"panel_w": 0.0, "plate": "#2f3a55", "harness": false, "chest_plate": false, "strap": "#18181c", "buckle": "#9a9aa0", "glove": "#101014", "boot": "#e0e0e4"},
	"casual": {"name": "Base casual", "casual": true, "suit": "#1b1b20", "lower": "#2e3d5e", "collar": "#202026", "panel": "#000000",
		"panel_w": 0.0, "plate": "#2e3d5e", "harness": false, "chest_plate": false, "dog_tags": true,
		"strap": "#0f0f12", "buckle": "#a4a7ae", "glove": "#101014", "boot": "#141318"},
	"suit_ace": {"name": "Pilot suit: Ace", "suit": "#1d1c22", "panel": "#b02a2e", "panel_w": 0.012, "plate": "#2e2d35",
		"strap": "#0d0c10", "buckle": "#6a6870", "glove": "#121116", "boot": "#0f0e12", "spine": true},
	"suit_cadet": {"name": "Pilot suit: Cadet", "suit": "#d6d9e0", "panel": "#2b3b66", "panel_w": 0.03, "plate": "#555a66",
		"strap": "#141318", "buckle": "#8a8890", "glove": "#141318", "boot": "#121116", "spine": true},
	"suit_pilot": {"name": "Pilot suit: Pilot", "suit": "#4f5935", "panel": "#323a22", "panel_w": 0.03, "plate": "#3d4529",
		"strap": "#121214", "buckle": "#7a7a72", "glove": "#141318", "boot": "#121116", "spine": true},
	"suit_rookie": {"name": "Pilot suit: Rookie", "suit": "#212c4a", "panel": "#aab1bf", "panel_w": 0.03, "plate": "#3a4562",
		"strap": "#121216", "buckle": "#8a8890", "glove": "#141318", "boot": "#121116", "spine": true},
}

## The hardsuit's cosmetic TRIM colours (the wardrobe's TRIM slot; "" = the pilot's own colour, look["suit"]).
const TRIMS := {"red": ["RED", "#d0302c"], "blue": ["BLUE", "#2f7cf0"], "orange": ["ORANGE", "#ee8226"],
	"green": ["GREEN", "#2fc05a"], "white": ["WHITE", "#eceef4"], "gold": ["GOLD", "#d8b048"]}
const TRIM_ORDER := ["red", "blue", "orange", "green", "white", "gold"]

## The rank marks on the shoulder plates: "bars" dark bars; "gold" adds a gold bar; "mark" adds a red bar.
const RANK_MARKS := {"CADET": {"bars": 0}, "ROOKIE": {"bars": 1}, "PILOT": {"bars": 2}, "VETERAN": {"bars": 3},
	"ACE": {"bars": 0, "gold": true}, "KENSEI": {"bars": 0, "gold": true, "mark": true}}


## The outfit dictionary for an id, or {} (the old fortified suit).
static func get_outfit(id: Variant) -> Dictionary:
	return OUTFITS.get(str(id), {})


## A look's trim colour: its wardrobe TRIM pick, else the pilot's own colour.
static func trim_colour(look: Dictionary, fallback: Color) -> Color:
	var t := String(look.get("trim", ""))
	return Color(TRIMS[t][1]) if TRIMS.has(t) else fallback


# ---------------------------------------------------------------- rank by PILOT CLASS
## (PilotRanks loaded at run time: chibi.gd preloads this script, and the sprite tools run it without the
## autoloads PilotRanks needs.)
static func _ranks() -> GDScript:
	return load("res://scripts/pilot_ranks.gd")


## A pilot record (Pilots.me, a roster member: "class", "class_done") is still a cadet: no completed missions
## (a new recruit, still in training).
static func is_cadet(rec: Dictionary) -> bool:
	if _ranks().of(rec) != "ROOKIE":
		return false
	for k in (rec.get("class_done", {}) as Dictionary):
		if int(rec["class_done"][k]) > 0:
			return false
	return true


## The rank shown on the shoulder plates: CADET, else the PILOT CLASS.
static func rank_of(rec: Dictionary) -> String:
	return "CADET" if is_cadet(rec) else _ranks().of(rec)


## Puts the pilot suit on a look (in place): the hardsuit, the record's rank, the trim pick ("" = own colour).
## A unit's own suit (look "suit_base": Hotaru Flight, the army) and the officers' coats are left alone.
static func dress(look: Dictionary, rec: Dictionary, trim := "") -> Dictionary:
	if look.has("suit_base") or bool(look.get("officer", false)):
		return look
	look["outfit"] = "hardsuit"
	look["rank"] = rank_of(rec)
	if TRIMS.has(trim):
		look["trim"] = trim
	else:
		look.erase("trim")
	return look


## A copy of `look` dressed (dress) for this record; its own trim kept.
static func dressed(look: Dictionary, rec: Dictionary) -> Dictionary:
	if look.has("suit_base") or bool(look.get("officer", false)):
		return look
	return dress(look.duplicate(), rec, String(look.get("trim", "")))
