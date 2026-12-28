class_name LoungeCast
extends RefCounted
## Story Mission 1's Hotaru Flight in the lounge: 1st Lt. Tachibana and her seven rookies (Morishita,
## Ogata, Kirishima, Kurosawa, Iwasaki, Fujimura, Asakura: Ogata's loud childhood friend; Kirishima is FIREFLIES' premade Hotaru-4, the pilot the
## player flies in FIREFLIES and Tutorial 2 (data/personas.json): in the lounge the player is their own
## created pilot, another pilot on the base, and the flight are people they pass in the hall) as NPC chibis, while the selected (or primed) mission's JSON
## says so: "lounge_cast": {"cast": "hotaru", "lobby": ..., "progress": ..., "banter": ...}
## (FIREFLIES; Tutorial 2, PROLOGUE II, their training flight the day before, with its own "t_" banter; PROLOGUE I,
## their first day in the real machines, "p_").
## Tachibana briefs either.
##   * the first time (lobby "first_time_only" and the progress mission, FIREFLIES, never attempted
##     on this base: Pilots.base_story_state, the host's record), not primed: they hang around the
##     lobby (Tachibana at the MISSION BOARD and checking on her rookies, Morishita looking after
##     Iwasaki on the TV sofa, Ogata strutting, Kurosawa apart, Fujimura alone at the computer desk), with
##     banter in speech bubbles; E talks to one.
##   * a repeat (FIREFLIES attempted, failed or not), not primed: never in the hub. They wait in the
##     briefing room (each one's "room" spot: Tachibana at the lectern going over her notes, Ogata up
##     at the map, Kurosawa apart in the back corner, the others in the back row), banter and E as
##     in the hub.
##   * primed: they walk out to the briefing room (or, already there, across it); the rookies take
##     seats, Tachibana takes the podium and gives the briefing; Captain Kurenai watches from beside
##     the flag.
##   * after FIREFLIES has been flown (they die in it): their names go on the Hall of Heroes (the
##     host's server record, synced to clients like any other hall entry), fireflies drift by the
##     memorial wall and a single flower lies on the TV corner's table, by Kaede's place on the sofa. They stay
##     for replays, in the briefing room only.
## Multiplayer: the host's progress decides (the server record clients get with the hall).
## Everything is local and deterministic from synced state (the selected mission, the phase, the
## server record): nothing new goes over the network. Hidden NPCs stop rendering (ChibiSprite.set_active).

const MISSION := "story_01"
const TUTORIAL := "tutorial_02"  # Tutorial 2: the same flight, a training flight (they're all alive for it)
const CAST_ID := "hotaru"  # a mission's "lounge_cast": {"cast": "hotaru"} brings this flight
const DONE_KEY := "story_done"  # Pilots.server[DONE_KEY]: {mission id: date flown}
const SPEED := 130.0
static var HUB_DOOR := LoungeWalk.HUB_DOOR   # inside the lobby's briefing-room doorway (H3c: LobbyLayout)
static var HUB_LANE := LoungeWalk.HUB_LANE   # in front of it
static var BRIEF_IN: Array = LobbyLayout.pts("briefing", "brief_in", [Vector2(765, 925), Vector2(765, 860)])  # through the briefing room's door
static var PODIUM_LEG: Array = LobbyLayout.pts("briefing", "podium_leg", [Vector2(1110, 800), Vector2(1062, 530), Vector2(1062, 352), Vector2(1135, 352)])  # round the lectern, behind it
static var PODIUM: Vector2 = LobbyLayout.pt("briefing", "podium", Vector2(1135, 352))
static var KURENAI_LEG: Array = LobbyLayout.pts("briefing", "kurenai_leg", [Vector2(765, 925), Vector2(765, 860), Vector2(420, 800), Vector2(445, 445)])
static var KURENAI_SPOT: Vector2 = LobbyLayout.pt("briefing", "kurenai_spot", Vector2(445, 445))  # beside the flag, watching
const BRIEF_SEATS := [4, 5, 6, 7, 3, 2, 1, 0]  # the rookies fill the back row first
## On the mess table in front of Kaede's chair (the original hub, the default lobby); H3c: on the TV corner's low
## table, in front of her place on the sofa (the lobby build has no mess table).
static var FLOWER_AT: Vector2 = Vector2(828, 490) if LobbyLayout.is_hub() else Vector2(285, 948)

const HOTARU := {"head": "human", "suit": "#b8cc30", "suit_base": "#1c1e26", "plate": "#8c929e", "glow": "#d8f040", "officer": false}

## The flight. hub: "seat" (a hub seat index) or "pts" (a ping-pong walk: [point, facing or null
## = just passing], "gate" = the index that connects to HUB_LANE in a straight line); "out" = the
## points from the seat to that lane. "room": where they wait in the briefing room on a repeat
## (see the header): {"seat": briefing seat} or {"at": point, "face": facing}, "use": true = the
## chibi's using pose (hands forward, head down: notes, a notebook). CAST_H3C's lobby places are the lobby build's;
## the original hub (the default lobby) puts them where they always were (HUB_PLACES).
static var CAST: Array = _cast_for_lobby()
const CAST_H3C := [
	{"id": "s1", "name": "1LT. TACHIBANA", "who": "Lt. Tachibana", "look": {"body": "female", "head_row": "s1", "hair_style": 1, "hair": "#3a271e", "skin": 0, "eyes": "#c08a2a"},
		"pts": [[Vector2(710, 300), 0.0], [Vector2(960, 420), null], [Vector2(1100, 600), null], [Vector2(1120, 760), -PI * 0.5]], "gate": 1,  # (H3c: at the MISSION BOARD, then over to her rookies)
		"room": {"at": Vector2(1135, 352), "face": PI, "use": true},  # at the lectern, going over her notes
		"lines": ["Straighten up, rookies. You're pilots now. Act like it.", "Ogata. Less mouth, more checklist.",
			"Kirishima. Briefing room the moment the board's primed. Don't make me come find you.", "Iwasaki, breathe. Listen to me out there and you'll be fine.",
			"Questions? Good. Save them for the briefing.", "You fly the way I taught you. Nothing fancy."],
		"hall": {"rank": "CAPTAIN (POSTH.)", "callsign": "HOTARU-1", "full": "AYANE TACHIBANA", "cause": "Laser strike, leading her flight home", "kills": 167, "sorties": 41}},
	{"id": "s2", "name": "MORISHITA", "who": "Morishita", "look": {"body": "female", "head_row": "s2", "hair_style": 1, "hair": "#6a2e24", "skin": 0, "eyes": "#8a4e26"},
		"seat": 6, "out": [Vector2(375, 935), Vector2(375, 790), Vector2(600, 700)], "room": {"seat": 6},  # (H3c: the TV sofa, beside Iwasaki) back row, beside Iwasaki
		"lines": ["Eat something, Haruto. You'll fly better.", "Everyone check your harness straps, okay?", "We'll all be back for dinner. I'll save the seats.",
			"Yuma, you look pale. Drink some water.", "Class rep's orders: nobody does anything stupid today."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-2", "full": "KAEDE MORISHITA", "cause": "Holed tank; forced down, killed at the Nishi-sawa farmhouse", "kills": 2}},
	{"id": "s3", "name": "OGATA", "who": "Ogata", "look": {"body": "male", "head_row": "s3", "hair_style": 0, "hair": "#1a1a22", "skin": 1, "eyes": "#d09028"},
		"pts": [[Vector2(1150, 620), 0.0], [Vector2(1050, 520), null], [Vector2(1000, 640), -PI * 0.5]], "gate": 1,  # (H3c: strutting on the open floor)
		"room": {"at": Vector2(790, 425), "face": 0.0},  # up at the big map, sizing it up
		"lines": ["First live sortie. Bet I outscore the lot of you.", "Tank-class are just slow targets with teeth.", "Top of the class. Just saying.",
			"Kills are points. Kirishima's keeping score. Want in?", "Relax, Iwasaki. I'll leave you a couple."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-3", "full": "SHUN OGATA", "cause": "Grappler-class", "kills": 5}},
	{"id": "s4", "name": "KIRISHIMA", "who": "Kirishima", "look": {"body": "male", "head_row": "s4", "portrait": "kirishima", "hair_style": 0, "hair": "#2a1f18", "skin": 1, "eyes": "#6e4626"},
		"pts": [[Vector2(1020, 330), 0.0], [Vector2(900, 420), null], [Vector2(800, 330), 0.0]], "gate": 1,  # (H3c: by the board and the watch)
		"room": {"seat": 5},  # back row, beside Morishita (FIREFLIES' premade Hotaru-4: data/personas.json, keep the look in step)
		"lines": ["Kirishima. Hotaru-4. ...You're new on the base too?", "Ogata thinks he's top of the class. The gap's closing.",
			"My brother flew with the Lieutenant. I'm not going to be the one she has to carry.", "If the Lieutenant asks, I was checking my machine.",
			"First live patrol tomorrow. ...Today. It's today."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-4", "full": "YUMA KIRISHIMA", "cause": "Overrun at the Nishi-sawa farmhouse", "kills": 3}},
	{"id": "s5", "name": "KUROSAWA", "who": "Kurosawa", "look": {"body": "female", "head_row": "s5", "hair_style": 4, "hair": "#17171d", "skin": 0, "eyes": "#6a7480"},
		"pts": [[Vector2(1250, 560), null], [Vector2(1460, 480), PI * 0.5 + PI], [Vector2(1470, 620), PI * 0.5 + PI]], "gate": 0,  # (H3c: apart, by the cue room)
		"room": {"at": Vector2(1150, 795), "face": PI * 0.25},  # apart, in the back corner, watching the room
		"lines": ["Talking won't make the BETA any smaller.", "Read the manual. Then read it again.", "...", "Noise gets rookies killed. Not BETA.",
			"Don't stand so close."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-5", "full": "RIN KUROSAWA", "cause": "Destroyer-class, at the Nishi-sawa farmhouse", "kills": 4}},
	{"id": "s6", "name": "IWASAKI", "who": "Iwasaki", "look": {"body": "male", "head_row": "s6", "hair_style": 0, "hair": "#7a5434", "skin": 0, "eyes": "#4a9a4a"},
		"seat": 7, "out": [Vector2(375, 985), Vector2(375, 790), Vector2(600, 700)], "room": {"seat": 7, "use": true},  # (H3c: the TV sofa) nose in his notebook
		"lines": ["Is it normal not to sleep the night before?", "I graduated early. Maybe... too early.", "I-I read the ARCHIVE twice. Is that enough?",
			"My hands are cold. Are your hands cold?", "It's just a patrol. It's just a patrol."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-6", "full": "HARUTO IWASAKI", "cause": "Laser strike", "kills": 0}},
	{"id": "s7", "name": "FUJIMURA", "who": "Fujimura", "look": {"body": "male", "head_row": "s7", "hair_style": 0, "hair": "#2a2420", "skin": 2, "eyes": "#4a3020"},
		"seat": 4, "out": [Vector2(580, 505), Vector2(700, 600)], "room": {"seat": 4},  # (H3c: alone at the computer desk) alone at the far end
		"lines": ["...", "Rice back home'll be ready to harvest about now.", "...I'm fine.", "Weakest flyer in the class. Still here.", "...Good luck out there."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-7", "full": "DAICHI FUJIMURA", "cause": "Crashed flying nap-of-the-earth", "kills": 1}},
	{"id": "s8", "name": "ASAKURA", "who": "Asakura", "look": {"body": "female", "head_row": "s8", "hair_style": 0, "hair": "#c8642a", "skin": 0, "eyes": "#d89a28"},
		# Orbiting Ogata, needling him, on open floor east of the mess table, never closer than a sprite's
		# width to his stops (1150, 390) / (985, 430): her old second stop (900, 420) was inside the
		# table's east chair row, right behind Morishita (899, 466) and under the table top's front
		# overlay, so she drew almost entirely hidden there; the first (1090, 360) half behind Ogata.
		"pts": [[Vector2(1110, 520), -2.03], [Vector2(1120, 700), 1.13]], "gate": 0,  # (H3c: round Ogata on the open floor)
		"room": {"seat": 3},  # back row, as close to Ogata's map as she can get
		"lines": ["Asakura, Hotaru-8! The fun one. You're welcome.", "Shun counts his kills on his fingers. I've seen him do it.",
			"First live patrol! Somebody tell me it's not just rice paddies.", "Fujimura, smile! ...Okay, that'll do.",
			"If the Lieutenant asks, I was never here."],
		"hall": {"rank": "2ND LT. (POSTH.)", "callsign": "HOTARU-8", "full": "HINATA ASAKURA", "cause": "Grappler-class, covering Fujimura at the Kamiyama depot", "kills": 3}},
]

## The cast's places in the ORIGINAL hub (scripts/lounge_cast.gd before the lobby build, verbatim): Tachibana at the
## MISSION BOARD and checking on her rookies, Morishita looking after Iwasaki at the mess table, Ogata strutting,
## Kurosawa apart, Fujimura alone on the sofa, Asakura round Ogata.
const HUB_PLACES := {
	"s1": {"pts": [[Vector2(530, 335), 0.0], [Vector2(760, 300), null], [Vector2(950, 330), null], [Vector2(975, 610), -PI * 0.5]], "gate": 1},
	"s2": {"seat": 4, "out": [Vector2(965, 450), Vector2(1000, 330)]},  # (the 2 x 2 x 2 x 2 table, 2026-10-16: the east side's north chair)
	"s3": {"pts": [[Vector2(1150, 390), 0.0], [Vector2(1000, 330), null], [Vector2(985, 430), -PI * 0.5]], "gate": 1},
	"s4": {"pts": [[Vector2(880, 300), 0.0], [Vector2(760, 300), null], [Vector2(640, 330), 0.0]], "gate": 1},
	"s5": {"pts": [[Vector2(1000, 330), null], [Vector2(1200, 480), PI * 0.5 + PI], [Vector2(1265, 560), PI * 0.5 + PI]], "gate": 0},
	"s6": {"seat": 5, "out": [Vector2(965, 515), Vector2(1000, 330)]},  # (beside her: the east side's south chair)
	"s7": {"seat": 10, "out": [Vector2(360, 525), Vector2(560, 500), Vector2(560, 320)]},
	"s8": {"pts": [[Vector2(1060, 345), -2.03], [Vector2(1070, 470), 1.13]], "gate": 0},
}


## The flight with the running lobby's places (LobbyLayout.variant: the original hub by default).
static func _cast_for_lobby() -> Array:
	var out: Array = CAST_H3C.duplicate(true)
	if LobbyLayout.is_hub():
		for c in out:
			c.merge(HUB_PLACES.get(String(c["id"]), {}), true)
	return out


## A test's spot in the lobby: the lobby build's, or the original hub's.
static func _tp(h3c: Vector2, hub: Vector2) -> Vector2:
	return hub if LobbyLayout.is_hub() else h3c


## Banter: [context, [[who, line], ...]] (context: hub = not primed, brief = seated, waiting for the
## briefing; launch = after it).
const BANTER := [
	["hub", [["s3", "Bet the Lieutenant's got a hundred kills."], ["s1", "And a hundred reasons to ground you, Ogata."]]],
	["hub", [["s6", "Do you think there'll be BETA today?"], ["s2", "It's a patrol, Haruto. We'll be back for dinner."], ["s5", "Don't promise things you can't control."]]],
	["hub", [["s2", "When this is over, show us around Akita, Daichi."], ["s7", "...Yeah. All the rice you can eat."]]],
	["hub", [["s3", "Kurosawa. A drink says I outscore you."], ["s5", "I don't drink. And I don't bet."]]],
	["hub", [["s6", "Lieutenant, is it true you fought in Kyushu?"], ["s1", "Long time ago. Check your straps, Iwasaki."]]],
	["hub", [["s6", "My hands won't stop shaking..."], ["s7", "...Mine too."], ["s2", "Everyone's do. It's okay."]]],
	["hub", [["s3", "Kirishima! Loser buys dinner."], ["s4", "Bring your wallet, Ogata."]]],
	["hub", [["s8", "Shun! You did your hair. For the BETA?"], ["s3", "Go away, Hinata."], ["s8", "Never!"]]],
	["hub", [["s8", "Fujimura, if you overshoot the pad again I'm taking a photo."], ["s7", "...Please don't."]]],
	["hub", [["s5", "Asakura. Radio discipline applies on the ground too."], ["s8", "Copy that, Kurosawa! ...Loudly."]]],
	["hub", [["s4", "Lieutenant... is it bad luck, flying with his tag?"], ["s1", "Your brother flew with worse. Wear it, Kirishima."]]],
	["hub", [["s7", "...Kyushu has rice too, right?"], ["s4", "Better rice. Don't tell Akita."]]],
	["brief", [["s6", "My stomach's doing flips..."], ["s2", "Sit up straight. She's about to start."]]],
	["brief", [["s3", "Finally. The real thing."], ["s5", "Quiet."]]],
	["brief", [["s6", "Kirishima-san, are you nervous?"], ["s4", "Only about Ogata's scoring."]]],
	["brief", [["s7", "..."], ["s6", "Fujimura? You okay?"], ["s7", "...Yeah."]]],
	["brief", [["s8", "Psst. Shun. Shun. ...Bet you blink first."], ["s3", "Shut up, she's starting."]]],
	["launch", [["s3", "Let's go rack up some points!"], ["s2", "Ogata. Don't jinx it."]]],
	["launch", [["s6", "Okay... okay. Just like training."], ["s7", "...See you all at dinner."]]],
	# Tutorial 2: the training flight, the day before.
	["t_hub", [["s3", "A training flight? I could fly that in my sleep."], ["s1", "Then stay awake for mine, Ogata."]]],
	["t_hub", [["s4", "Lieutenant, how high is HAF, really?"], ["s1", "High enough to remember it, Kirishima."]]],
	["t_hub", [["s6", "Lieutenant, will there be a written test after?"], ["s5", "There's always a test. It's called landing."]]],
	["t_hub", [["s7", "...They say the valley's beautiful from up high."], ["s2", "We'll see it together, Daichi."]]],
	["t_hub", [["s2", "Haruto, you packed three notebooks?"], ["s6", "One's for questions. One's for answers. One's spare."]]],
	["t_hub", [["s3", "Bet I beat you all to the first checkpoint."], ["s1", "It's formation flying, Ogata. Nobody beats anyone."]]],
	["t_hub", [["s8", "HAF! High altitude! I'm gonna wave at the satellites."], ["s1", "You'll hold formation, Asakura."]]],
	["t_brief", [["s6", "Do we get to go high? Is it safe? Is it allowed?"], ["s2", "Let her explain, Haruto."]]],
	["t_brief", [["s3", "No live rounds. What's the point?"], ["s5", "Learning to fly. Try it."]]],
	["t_launch", [["s7", "...Please don't let me overshoot the pad again."], ["s3", "No promises from the pad, Fujimura."]]],
	["t_launch", [["s1", "Formation, fireflies. Like I showed you."], ["s2", "Yes, Lieutenant!"]]],
	["t_launch", [["s8", "Last one to the pad buys the drinks!"], ["s1", "Asakura."], ["s8", "...Formation. Yes, ma'am."]]],
	["t_hub", [["s8", "Paint rounds at Bravo, Shun. Pink ones. For you."], ["s3", "Cyan's the winning colour, Hinata."]]],
	# Prologue I: their first day in the real machines.
	["p_hub", [["s3", "Real machines today. Finally."], ["s8", "Try not to fall over in this one, Shun."]]],
	["p_hub", [["s6", "Lieutenant, what if I press the wrong key?"], ["s1", "Then you press the right one, Iwasaki."]]],
	["p_hub", [["s7", "...I painted the range targets."], ["s5", "We'll see."]]],
	["p_hub", [["s2", "Yuma, first time in the seat? You'll be fine."], ["s4", "My brother said the same. Then he laughed."]]],
	["p_hub", [["s8", "Bet Kirishima trips on the apron!"], ["s4", "Bet I don't."], ["s3", "I'll take that bet."]]],
	["p_hub", [["s1", "Fireflies. Hangar Four, ten minutes. Don't make me wait."], ["s2", "Yes, Lieutenant!"]]],
	["p_brief", [["s6", "Do we really get live rounds on the range?"], ["s5", "Plywood doesn't shoot back. Relax."]]],
	["p_brief", [["s3", "Walking drills. Seriously?"], ["s1", "Seriously, Ogata."]]],
	["p_launch", [["s7", "...Please let the targets look okay from up close."], ["s8", "They look like potatoes, Daichi."]]],
	["p_launch", [["s1", "Legs first, then jets. In that order."], ["s3", "Yes, ma'am!"]]],
]

var L  # the lounge (scripts/lounge.gd)
var npcs: Array = []  # [{def, spr, bubble, area, pos, path, mode, seat, i, dir, dwell, talk_t}]
var active := false
var _rng := RandomNumberGenerator.new()
var _banter_t := 6.0
var _say_q: Array = []  # [[npc index, text], ...] still to say
var _say_t := 0.0
var _check_t := 0.0
var _was_primed := false
var flower: Node2D
var fireflies: Fireflies
var room_only := false  # a repeat: waiting in the briefing room, never in the hub (_room_only)
var _cfg_id := "-"
var _cfg_d := {}


func _init(lounge) -> void:
	L = lounge
	_rng.seed = 1701  # deterministic idle routines


static func flown() -> bool:
	return (Pilots.server.get(DONE_KEY, {}) as Dictionary).has(MISSION)


## Back from a sortie (lounge _ready): if it was FIREFLIES, the flight is gone. The host records it
## (their names on the Hall of Heroes); clients get the record with the server state.
static func on_return(back: Dictionary) -> void:
	if back.is_empty() or back.get("simulation", false) or Game.mission_id != MISSION or not Net.is_host():
		return
	record_flown(back.get("kills_by_slot", {}))


## kills: the run's own kills per wing slot (the debrief's); anyone missing from it keeps the
## hall entry's stock figure.
static func record_flown(kills: Dictionary = {}) -> void:
	if flown():
		return
	var date := Time.get_date_string_from_system()
	if not Pilots.server.has(DONE_KEY):
		Pilots.server[DONE_KEY] = {}
	Pilots.server[DONE_KEY][MISSION] = date
	for k in range(CAST.size() - 1, -1, -1):  # Tachibana ends up first on the wall
		var c: Dictionary = CAST[k]
		var h: Dictionary = c["hall"]
		var id := "%s-%s" % [MISSION, c["id"]]
		var known := false
		for e in Pilots.server["hall"]:
			known = known or e.get("id", "") == id
		if not known:
			var e := {"name": h["full"], "callsign": h["callsign"], "rank": h["rank"], "sorties": h.get("sorties", 1),
				"kills": int(kills.get(int(String(c["id"]).substr(1)), h["kills"])), "mission": "FIREFLIES", "cause": h["cause"], "date": date, "look": _look_of(c), "id": id}
			Pilots.server["hall"].push_front(e)
			# (the death record: the whole flight was there, and none came home: scripts/fallen.gd)
			Fallen.record(e, "canon", CAST.map(func(o): return {"name": String(o["hall"]["callsign"]), "key": String(o["id"]), "human": false, "alive": false}))
	Pilots.save_server()


static func _look_of(c: Dictionary) -> Dictionary:
	var lk: Dictionary = HOTARU.duplicate()
	lk.merge(c["look"], true)
	return lk


## The selected mission's "lounge_cast" block ({} = none), cached per mission id.
func _cfg() -> Dictionary:
	if _cfg_id != Game.mission_id:
		_cfg_id = Game.mission_id
		_cfg_d = L._load_mission(_cfg_id).get("lounge_cast", {})
	return _cfg_d


func _want() -> bool:
	return String(_cfg().get("cast", "")) == CAST_ID


## Waiting in the briefing room instead of the hub: always ("never" in the lobby), or once the
## progress mission has been attempted on this base ("first_time_only"; the host's record).
func _room_only() -> bool:
	var c := _cfg()
	match String(c.get("lobby", "first_time_only")):
		"always":
			return false
		"never":
			return true
	return Pilots.base_story_state(String(c.get("progress", Game.mission_id))) != "new"


## Does a story mission bring its own flight (no AI wingmates seated for it)?
func own_flight() -> bool:
	return _want()


# --- lifecycle ---

func _spawn() -> void:
	if not npcs.is_empty():
		return
	for c in CAST:
		var spr := ChibiSprite.new(Vector2i(80, 104), _look_of(c))
		L.world.add_child(spr)
		spr.add_child(L._name_label(String(c["name"]), Color(0.82, 0.9, 0.5) if c["id"] != "s1" else Color(1, 0.85, 0.45)))
		var b := ChatBubble.new()
		b.position = Vector2(0, -122)
		spr.add_child(b)
		npcs.append({"def": c, "spr": spr, "bubble": b, "area": "lounge", "pos": Vector2.ZERO, "path": [], "mode": "hub",
			"seat": -1, "i": 0, "dir": 1, "dwell": 0.0, "talk_t": 0.0})


func _set_active(on: bool) -> void:
	active = on
	if on:
		_spawn()
		L.captain.set_brief_spot(KURENAI_LEG, KURENAI_SPOT, atan2(-1.0, -0.6))
		_place_all()
	else:
		L.captain.set_brief_spot([], Vector2.ZERO, PI)
		for n in npcs:
			(n["spr"] as ChibiSprite).set_active(false)
		_say_q.clear()
	_was_primed = L.primed


## Everyone straight to where they belong now (no walking): the briefing room when primed, else
## the hub, or (a repeat) their waiting spots in the briefing room.
func _place_all() -> void:
	for n in npcs:
		n["seat"] = -1
	for n in npcs:  # the chairs they wait in first, so the walk-ins don't take them
		if room_only and n["def"]["room"].has("seat"):
			_room_home(n, true)
	for n in npcs:
		if L.primed:
			_to_brief(n, true)
		elif room_only:
			if not n["def"]["room"].has("seat"):
				_room_home(n, true)
		else:
			_home(n)


## A repeat: their waiting spot in the briefing room ("room"), walked to across the room when the
## player is in there to see it (stood down), else just there.
func _room_home(n: Dictionary, snap: bool) -> void:
	var r: Dictionary = n["def"]["room"]
	var spr: ChibiSprite = n["spr"]
	var to: Vector2
	if r.has("seat"):
		var want := int(r["seat"])
		if n["seat"] != want:
			n["seat"] = -1
			n["seat"] = want if _brief_seat_free(want) else _free_brief_seat()
		to = L.MAPS["briefing"]["seats"][n["seat"]][0] if n["seat"] >= 0 else _stand_spot(n)
	else:
		n["seat"] = -1
		to = r["at"]
	if snap or n["area"] != "briefing" or L.area != "briefing":
		n["area"] = "briefing"
		n["path"] = []
		n["pos"] = to
		_room_arrived(n)
		return
	spr.chibi.sitting = false
	spr.chibi.using = false
	var path := []
	for p in _room_path(n["pos"], to):
		path.append(["briefing", p])
	n["path"] = path
	n["mode"] = "room_go"
	if path.is_empty():
		_room_arrived(n)


## Inside the briefing room: out along the gap between the chairs (x + 72 of a seat), down it,
## then across: never through the chairs.
func _room_path(from: Vector2, to: Vector2) -> Array:
	if from.distance_to(to) < 4.0:
		return []  # (there already: Tachibana's lectern is her podium)
	var lane := _lane_x(to.x) if from.y < 470.0 or from.y > 760.0 else _lane_x(from.x)
	return [Vector2(lane, from.y), Vector2(lane, to.y), to]


## From a chair to another chair (or a standing spot at the back): out to the gap beside it, down
## to the back of the room, along, and up the gap beside the new one: never through the rows.
func _chair_path(from: Vector2, to: Vector2) -> Array:
	if from.distance_to(to) < 4.0:
		return []
	if LobbyLayout.pt("briefing", "brief_aisle", Vector2.INF) != Vector2.INF:  # (the base: out to the lane, round, in)
		return LoungeWalk.brief_out(from) + LoungeWalk.brief_seat_pts(to)
	var out := [Vector2(from.x + 72, from.y), Vector2(from.x + 72, 780)]
	if to.y < 760.0:
		out.append_array([Vector2(to.x + 72, 780), Vector2(to.x + 72, to.y)])
	out.append(to)
	return out


func _lane_x(x: float) -> float:
	var best := 612.0
	for lx in [612.0, 757.0, 922.0, 1067.0]:
		if absf(lx - x) < absf(best - x):
			best = lx
	return best


func _room_arrived(n: Dictionary) -> void:
	var r: Dictionary = n["def"]["room"]
	var spr: ChibiSprite = n["spr"]
	spr.chibi.move = 0.0
	spr.chibi.using = bool(r.get("use", false))
	if n["seat"] >= 0:
		n["mode"] = "brief_sit"
		n["pos"] = L.MAPS["briefing"]["seats"][n["seat"]][0]
		spr.facing = L.MAPS["briefing"]["seats"][n["seat"]][1]
		spr.chibi.sitting = true
	else:
		n["mode"] = "idle"
		spr.facing = float(r.get("face", PI))
		spr.chibi.sitting = false


## Briefing chair i free for one of the flight: no human in it (they come first), no AI wingmate,
## none of the flight. A newcomer waiting in it gives it up (LoungeRoster._settle_brief: the
## story's own flight sits; they stand at the back till it's gone).
func _brief_seat_free(i: int) -> bool:
	if L.brief_human_seat(i) or L._mate_seat(i):
		return false
	for n in npcs:
		if n["seat"] == i:
			return false
	return true


## Out of chairs: a standing spot of their own at the back (not on anyone else's).
func _stand_spot(n: Dictionary) -> Vector2:
	var claimed := []
	for o in npcs:
		if o != n and o.has("stand") and o["seat"] < 0 and o["area"] == "briefing" and o["def"]["id"] != "s1":
			claimed.append(o["stand"])
	var p: Vector2 = L.brief_stand_spot(n["pos"], claimed)
	n["stand"] = p
	return p


## Someone got the chair one of the flight holds (a human sat down in it: theirs now, or an AI
## wingmate): that one moves to another chair, or stands at the back. Across the room if the player
## is in there to see it, else just there.
func _settle_seats() -> void:
	for n in npcs:
		var i: int = n["seat"]
		if i < 0 or _stood_in(n) or n["area"] != "briefing" or not (L.brief_human_seat(i) or L._mate_seat(i)):
			continue
		n["seat"] = -1
		n["seat"] = _free_brief_seat()
		var to: Vector2 = L.MAPS["briefing"]["seats"][n["seat"]][0] if n["seat"] >= 0 else _stand_spot(n)
		print("CAST SEAT %s: chair %d is taken, to %s" % [n["def"]["id"], i, ("chair %d" % n["seat"]) if n["seat"] >= 0 else "stand at %s" % to])
		var spr: ChibiSprite = n["spr"]
		spr.chibi.sitting = false
		spr.chibi.using = false
		var path := []
		if L.area == "briefing" and n["path"].is_empty():
			for p in _chair_path(n["pos"], to):
				path.append(["briefing", p])
		elif not n["path"].is_empty():
			path = n["path"]
			path[path.size() - 1] = ["briefing", to]
		n["path"] = path
		if path.is_empty():
			n["pos"] = to
			if L.primed:
				_arrive_brief(n)
			else:
				_room_arrived(n)
		elif n["mode"] not in ["go", "room_go"]:
			n["mode"] = "go" if L.primed else "room_go"


## At home in the hub: in their chair, or at the first stop of their walk.
func _home(n: Dictionary) -> void:
	var c: Dictionary = n["def"]
	var spr: ChibiSprite = n["spr"]
	n["area"] = "lounge"
	n["path"] = []
	n["seat"] = -1
	if c.has("seat"):
		var s: Array = L.MAPS["lounge"]["seats"][int(c["seat"])]
		if L.seats.taken("lounge", int(c["seat"]), "cast:" + String(c["id"])):
			n["pos"] = c["out"][0]  # (someone's in their chair: they wait beside it, LoungeSeats)
			spr.face(s[0] - n["pos"])
			spr.chibi.sitting = false
			n["mode"] = "wait_seat"
		else:
			n["pos"] = s[0]
			spr.facing = s[1]
			spr.chibi.sitting = true
			n["mode"] = "sit"
	else:
		var pts: Array = c["pts"]
		var k := 0
		while pts[k][1] == null:
			k += 1
		n["i"] = k
		n["pos"] = pts[k][0]
		spr.facing = pts[k][1]
		spr.chibi.sitting = false
		n["mode"] = "stop"
		n["dwell"] = _rng.randf_range(3.0, 9.0)
	spr.chibi.move = 0.0
	spr.chibi.using = false


## The hub points from where they are to the lane by the briefing room door.
func _hub_out(n: Dictionary) -> Array:
	var c: Dictionary = n["def"]
	var out := []
	if c.has("seat"):
		out.append_array(c["out"])
	elif n["area"] == "lounge":
		var i: int = n["i"]
		var g: int = c["gate"]
		var pts: Array = c["pts"]
		if n["mode"] == "stroll":  # on the way to pts[i]
			for leg in n["path"]:
				out.append(leg[1])
		while i != g:
			i += 1 if g > i else -1
			out.append(pts[i][0])
	out.append(HUB_LANE)
	return out


func _seat_pts(seat: int) -> Array:
	return LoungeWalk.brief_seat_pts(L.MAPS["briefing"]["seats"][seat][0])


## The flight's next chair (BRIEF_SEATS order): one nobody waits in first, then one a newcomer
## waits in (they give it up). -1 = none: stand at the back.
func _free_brief_seat() -> int:
	for pass_ in 2:
		for i in BRIEF_SEATS:
			if _brief_seat_free(i) and (pass_ == 1 or not L.roster_npcs.seat_taken("briefing", i)):
				return i
	return -1


## Primed: to the briefing room (a seat, or the podium for Tachibana). snap = be there already.
func _to_brief(n: Dictionary, snap: bool) -> void:
	var spr: ChibiSprite = n["spr"]
	var lead: bool = n["def"]["id"] == "s1"
	if not lead and n["area"] == "briefing" and n["seat"] >= 0 and (n["mode"] == "brief_sit" or snap):
		n["path"] = []  # (already in a chair: waiting there since before it was primed)
		n["pos"] = L.MAPS["briefing"]["seats"][n["seat"]][0]
		_arrive_brief(n)
		return
	var seat := -1
	if not lead:
		n["seat"] = -1
		seat = _free_brief_seat()
		n["seat"] = seat
	var dest: Array = PODIUM_LEG if lead else (_seat_pts(seat) if seat >= 0 else [_stand_spot(n)])
	if n["area"] == "briefing" and not snap and L.area == "briefing":
		# Already in here (a repeat: waiting around the room): across it to the chair / podium.
		spr.chibi.sitting = false
		spr.chibi.using = false
		var path := []
		for p in _room_path(n["pos"], dest[dest.size() - 1]):
			path.append(["briefing", p])
		n["path"] = path
		n["mode"] = "go"
		if path.is_empty():
			_arrive_brief(n)
		return
	if snap or n["area"] == "briefing":
		n["area"] = "briefing"
		n["path"] = []
		n["pos"] = dest[dest.size() - 1]
		_arrive_brief(n)
		return
	var path := []
	if n["mode"] == "sit":  # get up first
		spr.chibi.sitting = false
	for p in _hub_out(n):
		path.append(["lounge", p])
	path.append(["lounge", HUB_DOOR])
	for p in BRIEF_IN:
		path.append(["briefing", p])
	for p in dest:
		path.append(["briefing", p])
	n["path"] = path
	n["mode"] = "go"


func _arrive_brief(n: Dictionary) -> void:
	var spr: ChibiSprite = n["spr"]
	spr.chibi.move = 0.0
	spr.chibi.using = false
	if n["def"]["id"] == "s1":
		n["mode"] = "podium"
		spr.facing = PI
		spr.chibi.sitting = false
	elif n["seat"] >= 0:
		n["mode"] = "brief_sit"
		spr.facing = L.MAPS["briefing"]["seats"][n["seat"]][1]
		spr.chibi.sitting = true
	else:
		n["mode"] = "podium"  # no chair left: stands at the back
		spr.facing = 0.0


## Stood down: back to the hub.
func _to_hub(n: Dictionary) -> void:
	if room_only:  # (a repeat: they never go back out to the hub)
		_room_home(n, false)
		return
	var spr: ChibiSprite = n["spr"]
	spr.chibi.sitting = false
	if n["area"] != "briefing" or L.area != "briefing":
		if n["area"] == "briefing" or n["mode"] == "go":
			_home(n)  # nobody's watching the walk
		return
	var path := [["briefing", BRIEF_IN[1]], ["briefing", BRIEF_IN[0]], ["lounge", HUB_DOOR], ["lounge", HUB_LANE]]
	var c: Dictionary = n["def"]
	if c.has("seat"):
		var back: Array = c["out"].duplicate()
		back.reverse()
		for p in back:
			path.append(["lounge", p])
		path.append(["lounge", L.MAPS["lounge"]["seats"][int(c["seat"])][0]])
	else:
		var pts: Array = c["pts"]
		var i: int = c["gate"]
		path.append(["lounge", pts[i][0]])
		while pts[i][1] == null:
			i += 1
			path.append(["lounge", pts[i][0]])
		n["i"] = i
	n["seat"] = -1
	n["path"] = path
	n["mode"] = "back"


# --- per frame ---

func update(dt: float) -> void:
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.5
		var want := _want()
		var room := want and _room_only()
		if want != active:
			room_only = room
			_set_active(want)
		elif active and room != room_only:  # (the host's record changed under us)
			room_only = room
			_place_all()
		if active:
			_settle_seats()
		_memento()
		for n in npcs:
			if n["mode"] == "wait_seat" and not L.seats.taken("lounge", int(n["def"]["seat"]), "cast:" + String(n["def"]["id"])):
				_home(n)
	if not active:
		return
	if L.primed != _was_primed:
		_was_primed = L.primed
		for n in npcs:
			if L.primed:
				_to_brief(n, false)
			else:
				_to_hub(n)
	for n in npcs:
		_step(n, dt)
		var spr: ChibiSprite = n["spr"]
		spr.set_active(n["area"] == L.area and not _stood_in(n) and L.in_view(n["pos"]))
		spr.position = n["pos"]
		if n["talk_t"] > 0.0:
			n["talk_t"] -= dt
	# Tachibana gives the briefing; Kurenai only talks when someone talks to her.
	var lead: Dictionary = npcs[0]
	(lead["spr"] as ChibiSprite).chibi.talking = (L._brief_i >= 0 and lead["mode"] == "podium") or lead["talk_t"] > 0.0
	if L.captain.podium != LoungeCaptain.PODIUM:
		L.officer.chibi.talking = L.captain.talk_t > 0.0
	for k in range(1, npcs.size()):
		(npcs[k]["spr"] as ChibiSprite).chibi.talking = npcs[k]["talk_t"] > 0.0
	if L.phase == "briefing" and lead["mode"] != "podium":  # she must be up front when it starts
		_to_brief(lead, true)
	_banter(dt)


func _step(n: Dictionary, dt: float) -> void:
	var spr: ChibiSprite = n["spr"]
	var path: Array = n["path"]
	if not path.is_empty():
		var leg: Array = path[0]
		if leg[0] != n["area"]:  # through the door
			n["area"] = leg[0]
			n["pos"] = leg[1]
			path.pop_front()
			return
		var d: Vector2 = leg[1] - n["pos"]
		var step := SPEED * dt
		if d.length() <= step:
			n["pos"] = leg[1]
			path.pop_front()
		else:
			n["pos"] += d.normalized() * step
			spr.face(d)
		spr.chibi.move = 0.5
		spr.chibi.sitting = false
		if path.is_empty():
			match n["mode"]:
				"go":
					_arrive_brief(n)
				"back", "stroll":
					_home_arrived(n)
				"room_go":
					_room_arrived(n)
		return
	if n["mode"] == "stop" and n["talk_t"] <= 0.0:
		n["dwell"] -= dt
		if n["dwell"] <= 0.0:
			_next_stop(n)


func _home_arrived(n: Dictionary) -> void:
	var c: Dictionary = n["def"]
	var spr: ChibiSprite = n["spr"]
	spr.chibi.move = 0.0
	if c.has("seat"):
		var s: Array = L.MAPS["lounge"]["seats"][int(c["seat"])]
		if L.seats.taken("lounge", int(c["seat"]), "cast:" + String(c["id"])):
			n["pos"] = c["out"][0]
			spr.face(s[0] - n["pos"])
			spr.chibi.sitting = false
			n["mode"] = "wait_seat"
			return
		n["pos"] = s[0]
		spr.facing = s[1]
		spr.chibi.sitting = true
		n["mode"] = "sit"
	else:
		spr.facing = c["pts"][n["i"]][1]
		n["mode"] = "stop"
		n["dwell"] = _rng.randf_range(4.0, 10.0)


## The ping-pong walk: on to the next point that is a stop.
func _next_stop(n: Dictionary) -> void:
	var pts: Array = n["def"]["pts"]
	var path := []
	var i: int = n["i"]
	while true:
		if i + n["dir"] < 0 or i + n["dir"] >= pts.size():
			n["dir"] = -n["dir"]
		i += n["dir"]
		path.append(["lounge", pts[i][0]])
		if pts[i][1] != null:
			break
	n["i"] = i
	n["path"] = path
	n["mode"] = "stroll"


# --- speech ---

func _ctx() -> String:
	var pre := String(_cfg().get("banter", ""))  # (Tutorial 2: a training flight, its own chatter: "t_")
	if L.phase == "idle":
		return pre + ("brief" if room_only else "hub")  # (a repeat: waiting in the briefing room)
	if L.phase == "seating":
		return pre + "brief"
	if L.phase == "launch":
		return pre + "launch"
	return ""  # the briefing itself: quiet


func _banter(dt: float) -> void:
	if not _say_q.is_empty():
		_say_t -= dt
		if _say_t <= 0.0:
			var item: Array = _say_q.pop_front()
			_say(npcs[item[0]], item[1])
			_say_t = 2.6 + String(item[1]).length() * 0.04
		return
	_banter_t -= dt
	if _banter_t > 0.0:
		return
	_banter_t = _rng.randf_range(9.0, 16.0)
	var ctx := _ctx()
	if ctx == "" or L.panel != null:
		return
	var opts := []
	for b in BANTER:
		if b[0] != ctx:
			continue
		var ok := true
		for line in b[1]:
			var n: Dictionary = npcs[_index(line[0])]
			ok = ok and n["area"] == L.area and not _stood_in(n) and n["path"].is_empty() and L.pos.distance_to(n["pos"]) < 700.0
		if ok:
			opts.append(b[1])
	if opts.is_empty():
		return
	if not L.primed and L.phase == "idle":
		# Unprimed (0.6.3 playtest: "obsess over it and reference it constantly"): an exchange about the
		# sortie only now and then (CharChat.mention_ok), the rest of the time the calm ones.
		var calm := opts.filter(func(o): return not (o as Array).any(func(l): return CharChat.imminent(String(l[1]))))
		if calm.size() < opts.size() and CharChat.mention_ok():
			calm = opts.filter(func(o): return not calm.has(o))
		opts = calm
		if opts.is_empty():
			return
	for line in opts[_rng.randi() % opts.size()]:
		_say_q.append([_index(line[0]), line[1]])
	_say_t = 0.0


func _index(id: String) -> int:
	for k in CAST.size():
		if CAST[k]["id"] == id:
			return k
	return 0


func _say(n: Dictionary, text: String) -> void:
	if n["area"] != L.area:
		return
	(n["bubble"] as ChatBubble).say(text)
	n["talk_t"] = 1.6 + text.length() * 0.03


## E prompts: talk to whoever of them is close (lounge _interactions).
func add_interactions(cands: Array) -> void:
	if not active or L.phase == "briefing":
		return
	for n in npcs:
		if n["area"] != L.area or not n["path"].is_empty() or _stood_in(n):
			continue
		var d: float = L.pos.distance_to(n["pos"])
		if d < 90.0:
			cands.append([minf(d, 30.0), "E  Talk to %s" % n["def"]["who"], _talk.bind(n)])


func _talk(n: Dictionary) -> void:
	var lines: Array = n["def"]["lines"]
	var line: String = CharChat.pick_line(lines, L.primed or L.phase != "idle")  # (unprimed: the sortie only now and then)
	_say(n, line)
	if n["mode"] in ["stop", "idle"]:  # (idle: waiting in the briefing room, turns to you and stays put)
		(n["spr"] as ChibiSprite).face(L.pos - n["pos"])
		n["dwell"] = maxf(n["dwell"], 4.0)
	if CharChat.has_character(n["def"]["id"]):  # the conversation window (scripts/char_chat.gd), opening on that line
		L._open_char_chat(n["def"]["id"], line, n["spr"], func(secs: float):
			n["talk_t"] = secs
			if n["mode"] == "stop":
				n["dwell"] = maxf(n["dwell"], secs + 3.0))


## How many of them are sitting in the briefing room (the projector's "pilots seated").
func seated() -> int:
	var k := 0
	if active:
		for n in npcs:
			if n["mode"] == "brief_sit" and not _stood_in(n):
				k += 1
	return k


## The briefing room's full house: the rookies plus the player, or `normal`.
func wing_size(normal: int) -> int:
	return (CAST.size() - (1 if L.kirishima_is_player() else 0)) if active else normal  # (a player as Kirishima: he's one of them)


## Does one of the flight hold briefing chair i (a stood-in Kirishima's too: it's the player's)?
func holds_seat(i: int) -> bool:
	if not active:
		return false
	for n in npcs:
		if n["seat"] == i:  # (a briefing chair: in it, or on the way to it)
			return true
	return false


## Is seat i of this area theirs (so nobody sits on them)?
func seat_taken(area: String, i: int) -> bool:
	if not active:
		return false
	for n in npcs:
		if _stood_in(n):
			continue
		if area == "briefing" and n["seat"] == i:
			return true
		if area == "lounge" and n["mode"] == "sit" and n["area"] == "lounge" and int(n["def"].get("seat", -1)) == i:
			return true
	return false


# --- test: -- --lounge-test-cast=<dir> (test saves): FIREFLIES selected (the flight in the hub,
# banter, talking to one), primed (they walk to the briefing room; Tachibana briefs, Kurenai
# watches), then flown (out of the hub, waiting in the briefing room for a replay; the Hall of Heroes, the flower, the fireflies) ---

## Kirishima when a player is him (the new game's prologue, or his story primed: lounge.gd
## kirishima_is_player): out of sight, out of the banter, his seat free.
func _stood_in(n: Dictionary) -> bool:
	return n["def"]["id"] == "s4" and L.kirishima_is_player()


func _npc(id: String) -> Dictionary:
	return npcs[_index(id)]


func test_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var put := func(p: Vector2): L.pos = p; L.me.position = p
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		L._close_panel(); L._enter()
		L._pick_mission(L._test_mission if L._test_mission != "" else MISSION)  # (--lounge-mission=tutorial_02: the training flight)
		put.call(_tp(Vector2(1250, 640), Vector2(1060, 560))))
	at.call(1.5, func():
		print("CAST active=", active, " flown=", flown(), " npcs=", npcs.size())
		for n in npcs:
			print("  ", n["def"]["id"], " ", n["area"], " ", n["pos"], " ", n["mode"])
		L._shot("cast_hub"))
	at.call(0.1, func(): _banter_t = 0.0)
	at.call(1.2, func(): L._shot("cast_banter"))
	at.call(0.1, func(): put.call(_npc("s3")["pos"] + Vector2(40, 30)); L._test_e("ogata"))
	at.call(0.6, func(): L._shot("cast_talk_ogata"); L._close_panel())
	at.call(0.1, func(): put.call(_tp(Vector2(560, 900), Vector2(470, 470))); L._test_e("west"))
	at.call(0.6, func(): L._shot("cast_hub_west"))
	at.call(0.1, func(): print("hub seat %d taken (Morishita): " % (4 if LobbyLayout.is_hub() else 6), L._seat_taken(4 if LobbyLayout.is_hub() else 6), "  seat %d free: " % (7 if LobbyLayout.is_hub() else 10), not L._seat_taken(7 if LobbyLayout.is_hub() else 10)))
	# Primed: they get up and file out to the briefing room.
	at.call(0.2, func(): put.call(_tp(Vector2(1250, 640), Vector2(1060, 560))); L._host_prime(true); print("PRIMED mates (want none): ", L.mates.keys()))
	at.call(1.6, func(): L._shot("cast_filing_out"))
	at.call(6.0, func():
		for n in npcs:
			print("  ", n["def"]["id"], " ", n["area"], " ", n["pos"], " ", n["mode"], " seat ", n["seat"])
		L._go_area("briefing", Vector2(600, 760)))
	at.call(0.5, func(): L._shot("cast_brief_room"))
	at.call(9.0, func():
		print("captain at side spot: ", L.captain.at_podium(), " ", L.captain.pos, "  tachibana ", _npc("s1")["mode"])
		put.call(Vector2(690, 600)); L._test_e("seat"))
	at.call(0.4, func(): L._shot("cast_seated"); print("seats taken by rookies: ", BRIEF_SEATS.filter(func(i): return seat_taken("briefing", i))); L._key(KEY_R))
	at.call(1.5, func(): print("phase: ", L.phase, "  tachibana talking: ", _npc("s1")["spr"].chibi.talking, "  kurenai talking: ", L.officer.chibi.talking); L._shot("cast_briefing"))
	at.call(0.1, func(): L._skip_lines(0))
	at.call(1.0, func(): print("phase: ", L.phase); _banter_t = 0.0)
	at.call(1.0, func(): L._shot("cast_launch_banter"))
	# Flown: back from FIREFLIES.
	at.call(0.2, func():
		L._host_prime(false)
		on_return({"returned": true, "kia": {}})
		print("FLOWN: ", flown(), "  hall: ", Pilots.server["hall"].map(func(e): return e["name"]))
		L._go_area("lounge", _tp(Vector2(1250, 640), Vector2(1000, 560))))
	at.call(1.2, func():
		print("after: active=", active, " room_only (want true: in the briefing room for a replay)=", room_only, " visible in the hub (want 0)=", npcs.filter(func(n): return n["spr"].visible).size())
		L._shot("after_hub"))
	at.call(0.1, func(): put.call(FLOWER_AT + (Vector2(130, 8) if LobbyLayout.is_hub() else Vector2(70, 40))))
	at.call(0.6, func(): L._shot("after_table"))
	at.call(0.1, func(): L._go_area("hall", Vector2(770, 640)))
	at.call(1.5, func(): L._shot("after_hall"); L._open_hall())
	at.call(0.4, func(): L._shot("after_hall_names"); L._close_panel())
	at.call(0.3, func(): L.get_tree().quit())
	return s


## -- --lounge-test-cast-room=<dir> --story-progress=story_01:<new|attempted|completed> (test saves;
## the progress is an in-memory override, nothing is written): FIREFLIES selected, the hub and the
## briefing room shot (new: the flight in the hub; otherwise nobody in the hub, everyone waiting in
## the briefing room), talking to Ogata wherever he is, then primed: they take their seats.
## Prints CAST ROOM TEST ... PASS / FAIL.
func room_test_steps() -> Array:
	var t := [0.0]
	var s := []
	var at := func(dt: float, f: Callable): t[0] += dt; s.append([t[0], f])
	var put := func(p: Vector2): L.pos = p; L.me.position = p
	var state := Pilots.base_story_state(MISSION)
	var mid: String = L._test_mission if L._test_mission != "" else MISSION  # (--lounge-mission=prologue_01 / tutorial_02: the same flight)
	var stand_in := "--cast-stand-in" in OS.get_cmdline_user_args()  # (a new game's prologue: the player is Kirishima, Pilots.sync_stand_in)
	var tag := "cast_%s_%s%s" % [mid, state, "_standin" if stand_in else ""]
	var res := [false]
	var where := func() -> Dictionary:
		var w := {"lounge": 0, "briefing": 0}
		for n in npcs:
			w[n["area"]] = int(w.get(n["area"], 0)) + 1
		return w
	var news := 0  # --cast-newcomers=N: N recruits not yet welcomed, waiting in the briefing room's chairs too
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cast-newcomers="):
			news = int(a.get_slice("=", 1))
	var crowd := [[]]  # every crowding seen (two people within a sprite's half-width: L.brief_crowding)
	var check := func(when: String):
		var bad: Array = L.brief_crowding()
		print("CAST CROWDING %s %s: %s  people %s" % [tag, when, "none" if bad.is_empty() else str(bad), str(L.brief_people().map(func(p): return "%s@%s" % [p[0], p[1]]))])
		crowd[0].append_array(bad)
	at.call(0.6, func():
		Pilots.create("SAKURA", "BLOSSOM", Chibi.default_look())
		if stand_in:
			Pilots.me["premade"] = Pilots.STAND_IN
		L._close_panel(); L._enter()
		if news > 0:
			var g := PilotGen.generated()
			for k in mini(news, g.size()):
				g[k]["new"] = true  # (test saves: Pilots._testing)
			print("CAST ROOM newcomers waiting: %d" % PilotGen.newcomers().size())
		L._pick_mission(mid)
		put.call(_tp(Vector2(1250, 640), Vector2(1060, 560))))
	at.call(1.5, func():
		var w: Dictionary = where.call()
		res[0] = w.get("lounge" if state == "new" else "briefing", 0) == npcs.size()  # all in the hub the first time, else all in the briefing room
		print("CAST ROOM mission=", mid, " stand_in=", stand_in, " state=", state, " active=", active, " room_only=", room_only, " where=", w, " ok=", res[0])
		log_places(tag + " lobby")
		L._shot(tag + "_lobby"))
	at.call(0.1, func(): put.call(_tp(Vector2(560, 900), Vector2(470, 470))))
	at.call(0.6, func(): L._shot(tag + "_lobby_west"))
	at.call(10.0, func(): log_places(tag + " lobby_later"))  # (the walkers at their other stop)
	at.call(0.1, func(): L._go_area("briefing", Vector2(770, 800)))
	at.call(1.2, func(): _banter_t = 0.0)
	at.call(1.4, func(): log_places(tag + " briefing_room"); check.call("waiting"); L._shot(tag + "_briefing_room"))
	at.call(0.1, func():
		var o := _npc("s3")
		print("OGATA in ", o["area"], " (player in ", L.area, ")")
		if o["area"] == L.area:
			put.call(o["pos"] + Vector2(40, 30)); L._test_e("ogata"))
	at.call(0.6, func(): L._shot(tag + "_talk_ogata"); L._close_panel())
	at.call(0.2, func(): put.call(Vector2(770, 800)); L._host_prime(true))
	at.call(20.0, func():  # (the lobby build's lobby is bigger: the flight walks further to the briefing room)
		for n in npcs:
			print("  primed ", n["def"]["id"], " ", n["area"], " ", n["pos"], " ", n["mode"], " seat ", n["seat"])
		L._go_area("briefing", Vector2(770, 800)))
	at.call(0.6, func():  # the player takes a free chair too (the chairs E offers: L._seat_taken): the whole flight seated
		for i in L.MAPS["briefing"]["seats"].size():
			if L.sitting < 0 and not L._seat_taken(i):
				put.call(L.MAPS["briefing"]["seats"][i][0]); L._sit(i)
		print("CAST player seat=", L.sitting)
		log_places(tag + " primed"); check.call("primed"); L._shot(tag + "_primed"))
	at.call(0.2, func():
		var w: Dictionary = where.call()
		var ok: bool = res[0] and active and room_only == (state != "new") and crowd[0].is_empty()
		var in_seat := npcs.filter(func(n): return n["mode"] == "brief_sit").size()
		var podium: bool = _npc("s1")["mode"] == "podium"
		var drawn := npcs.filter(func(n): return n["spr"].visible).size()  # (everyone but a stood-in Kirishima drawn)
		var want_drawn := npcs.size() - (1 if L.kirishima_is_player() else 0)
		var want_seated := npcs.size() - 1  # (the flight's chairs come first: a newcomer without one stands at the back)
		ok = ok and w.get("briefing", 0) == npcs.size() and in_seat == want_seated and podium and drawn == want_drawn and L.sitting >= 0
		print("CAST ROOM TEST %s %s: %s (primed: %d in the briefing room, %d seated (want %d), %d drawn of %d, player seat %d, Tachibana at the podium %s, crowding %s)" % [mid, state, "PASS" if ok else "FAIL",
			w.get("briefing", 0), in_seat, want_seated, drawn, want_drawn, L.sitting, podium, "none" if crowd[0].is_empty() else str(crowd[0])]))
	# Another player (a stand-in remote avatar, slot 7) sits down in a chair Morishita has on this
	# machine (their own copy of the flight seated them elsewhere): she gets up for them.
	var took := [-1]
	at.call(0.2, func():
		took[0] = int(_npc("s2")["seat"])
		L._spawn_other(7, {"name": "REMOTE", "look": Chibi.default_look()})
		var o: Dictionary = L.others[7]
		var sp: Vector2 = L.MAPS["briefing"]["seats"][took[0]][0]
		o["area"] = "briefing"; o["sitting"] = took[0]; o["tx"] = sp.x; o["ty"] = sp.y
		(o["spr"] as Node2D).position = sp
		L._show_other(7))
	at.call(8.0, func():  # (she has walked round by now)
		check.call("remote")
		var n := _npc("s2")
		var ok2: bool = L.brief_crowding().is_empty() and int(n["seat"]) != took[0]
		print("CAST REMOTE TEST %s %s: %s (a remote player sat in Morishita's chair %d: she is in chair %d, mode %s at %s)" % [mid, state, "PASS" if ok2 else "FAIL", took[0], n["seat"], n["mode"], n["pos"]])
		L._shot(tag + "_remote")
		(L.others[7]["spr"] as Node).queue_free()
		L.others.erase(7)
		L._host_prime(false))
	at.call(1.0, func():
		print("stood down: ", where.call(), " room_only ", room_only)
		for n in npcs:
			print("  down ", n["def"]["id"], " ", n["area"], " ", n["mode"], " seat ", n["seat"]))
	at.call(4.0, func(): check.call("stood_down"); L._shot(tag + "_stood_down"))
	at.call(0.3, func(): L.get_tree().quit())
	return s


## Tests: one line per member of the flight (where, drawn or not, in a chair or not, head row).
func log_places(tag: String) -> void:
	for n in npcs:
		var spr: ChibiSprite = n["spr"]
		var behind := []  # flight members drawn over this one (y-sorted in front, within half a sprite's width)
		for o in npcs:
			var d: Vector2 = o["pos"] - n["pos"]
			if o != n and o["area"] == n["area"] and not _stood_in(o) and d.y > 0.0 and d.y < 90.0 and absf(d.x) < 40.0:
				behind.append(o["def"]["id"])
		print("CAST PLACE %s %s %-10s area=%s (player in %s) pos=%s mode=%s seat=%d drawn=%s stood_in=%s head_row=%d hidden_behind=%s" % [tag, n["def"]["id"], n["def"]["name"],
			n["area"], L.area, n["pos"], n["mode"], n["seat"], spr.visible, _stood_in(n), Chibi.head_row(_look_of(n["def"])), behind])


# --- after FIREFLIES: a flower where Kaede sat, fireflies by the memorial wall ---

func _memento() -> void:
	var gone := flown()
	if gone and flower == null:
		flower = Flower.new()
		flower.position = FLOWER_AT
		flower.scale = Vector2(1.6, 1.6)
		flower.z_index = 1  # on the table top (which is drawn again over the seated pilots)
		L.world.add_child(flower)
		fireflies = Fireflies.new()
		fireflies.z_index = 5
		L.world.add_child(fireflies)
	if flower != null:
		flower.visible = gone and L.area == "lounge"
		fireflies.visible = gone and L.area == "hall"
		fireflies.set_process(fireflies.visible)


class Flower:
	extends Node2D
	## A single white chrysanthemum lying on the table.

	func _draw() -> void:
		draw_line(Vector2(-9, 3), Vector2(6, -1), Color(0.22, 0.42, 0.2), 2.0)
		draw_circle(Vector2(-6, -3), 2.0, Color(0.25, 0.48, 0.22))
		for k in 8:
			var a := TAU * k / 8.0
			draw_circle(Vector2(8, -2) + Vector2(cos(a), sin(a)) * 3.2, 2.2, Color(0.95, 0.95, 0.9))
		draw_circle(Vector2(8, -2), 2.0, Color(0.92, 0.85, 0.5))


class Fireflies:
	extends Node2D
	## Eight slow lights drifting in front of the memorial wall, one for each of Hotaru Flight.

	const AT := [Vector2(440, 470), Vector2(550, 430), Vector2(660, 480), Vector2(770, 440), Vector2(880, 470), Vector2(990, 440),
		Vector2(1100, 470), Vector2(1200, 440)]
	var _t := 0.0

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		for k in AT.size():
			var p: Vector2 = AT[k] + Vector2(sin(_t * 0.31 + k * 1.7) * 38.0, sin(_t * 0.47 + k * 2.3) * 22.0)
			var glow := 0.5 + 0.5 * sin(_t * (1.1 + k * 0.13) + k)
			draw_circle(p, 8.0, Color(0.85, 1.0, 0.4, 0.16 * glow))
			draw_circle(p, 4.5, Color(0.88, 1.0, 0.45, 0.3 * glow))
			draw_circle(p, 2.2, Color(0.95, 1.0, 0.6, 0.45 + 0.55 * glow))
