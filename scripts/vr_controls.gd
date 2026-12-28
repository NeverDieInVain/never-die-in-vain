class_name VrControls
extends RefCounted
## THE VR CONTROLS' TABLES (docs/VR_CONTROL_SCHEME.md): which key on the LORE cockpit's two console decks does what and where
## it is, the thumb pads' choices, what the on-screen hints call each control in VR, and what the quick list shows there.
## The Developer 2026-12-23: "imrpove the horrendous control scheme somehow e.g. theres 10 million buttons and VR controller has
## maybe 4". The rule: only what a fight needs all the time is on the controllers (move, turn, shoot, jump, dash, boost,
## reload, NOE); everything else is something you reach for, with its name over your fingertip as you get near.

## The decks' keys (assets/cockpit/type92.gd: k0 .. k9 from the far pair toward the elbow, inboard then outboard):
## [what VrRig._press is given, its name over the fingertip]. Where the cockpit's own hand jobs have a key for a thing
## (LoreControls.MAP), this is the same key, so the click and the cap's travel are the right one's.
const DECK := [
	[["scrn", "SCREEN LOOK"], ["map", "TACTICAL MAP"], ["voice", "SYSTEM VOICE"], ["form", "FORMATION LOCK"], ["noe", "NOE"],
		["assist", "TERRAIN ASSIST"], ["chaff", "CHAFF"], ["wheel", "RADIO WHEEL"], ["sword_l", "LEFT SWORD"], ["sd", "SELF-DESTRUCT: HOLD"]],
	[["feed", "SENSOR FEED"], ["lcam", "LASER-CLASS CAMERA"], ["order", "THE WING'S WEAPONS"], ["haf", "HIGH ALTITUDE FLIGHT"], ["sa_arms", "HAND GUNS"],
		["sa_pntl", "PINTLE GUNS"], ["list", "QUICK LIST"], ["embark", "GET OUT / BACK IN"], ["sword_r", "RIGHT SWORD"], ["menu", "GAME MENU"]],
]
const ROW := 0.052  # m between the rows
const COL := 0.028  # m each column off the deck's middle line
## What a press taps ("": VrRig._press does its own). The CLASSIC pods' switches (CockpitDress._sw_pos) go by these too.
const TAPS := {
	"form": &"formation", "voice": &"sys_voice", "scrn": &"screen_look", "chaff": &"chaff",
	"haf": &"haf", "feed": &"feed", "lcam": &"laser_cam", "order": &"weapons_order", "wpn": &"weapon_toggle",
	"sa_arms": &"safety_arms", "sa_pntl": &"safety_pintles", "noe": &"stance", "hover": &"assist", "assist": &"assist",
	"embark": &"embark", "zoom": &"zoom", "pauto": &"pintle_auto", "alt120": &"alt_weapon", "selector": &"fire_mode",
	"sd": &"", "map": &"", "wheel": &"", "list": &"", "menu": &"", "sword_l": &"", "sword_r": &"",
}
## The quick menu's word for a switch's state (QuickMenu.state) is asked for by its action: the ones that have one.
const STATES := ["scrn", "voice", "form", "haf", "feed", "order", "wpn", "sa_arms", "sa_pntl", "zoom", "pauto", "alt120", "selector"]
## THE THUMB PADS: a stick clicked and held, pushed one of four ways, let go. [up, right, down, left], by side.
const PADS := [
	[["chaff", "CHAFF"], ["zoom", "ZOOM"], ["list", "QUICK LIST"], ["wheel", "RADIO WHEEL"]],
	[["wpn", "PINTLES"], ["alt120", "BARREL"], ["pauto", "PINTLE AUTO"], ["selector", "FIRE SELECTOR"]],
]
## The hints on screen ("[X] RELOAD"): what a player in the headset does for an action. Anything else: its key's name.
const HINTS := {
	"fwd": "L STICK UP", "back": "L STICK DOWN", "left": "L STICK LEFT", "right": "L STICK RIGHT", "jump": "R STICK UP", "descend": "R STICK DOWN",
	"boost": "B", "dodge": "A", "reload": "X", "rack_fire": "HOLD X", "stance": "Y", "fire_l": "L TRIGGER", "fire_r": "R TRIGGER",
	"chaff": "L PAD UP", "zoom": "L PAD RIGHT", "radio_wheel": "L PAD LEFT", "weapon_toggle": "R PAD UP", "alt_weapon": "R PAD RIGHT", "pintle_auto": "R PAD DOWN", "fire_mode": "R PAD LEFT",
	"sword": "REACH OVER YOUR SHOULDER", "eject": "BOTH HANDLES", "self_destruct": "LEFT DECK",
	"assist": "LEFT DECK", "formation": "LEFT DECK", "sys_voice": "LEFT DECK", "screen_look": "LEFT DECK", "tactical_map": "LEFT DECK",
	"feed": "RIGHT DECK", "laser_cam": "RIGHT DECK", "weapons_order": "RIGHT DECK", "haf": "RIGHT DECK", "safety_arms": "RIGHT DECK", "safety_pintles": "RIGHT DECK", "embark": "RIGHT DECK",
	"pause": "RIGHT DECK", "holster": "QUICK LIST", "grip": "QUICK LIST", "aux_auto": "QUICK LIST", "walk_toggle": "QUICK LIST", "jump_style": "QUICK LIST",
	"cruise_up": "QUICK LIST", "cruise_down": "QUICK LIST", "music_channel": "QUICK LIST", "music_next": "QUICK LIST", "controls": "QUICK LIST", "gear_shield": "QUICK LIST",
	"radar_zoom": "QUICK LIST", "flashlight": "QUICK LIST",
}
## .. and out of the seat (a pod, on foot, dead, the debrief): VrRig._out_inputs.
const HINTS_OUT := {"restart": "A", "jump": "A", "embark": "X", "skip_debrief": "X", "replay": "Y", "eject": "Y", "stance": "L GRIP", "boost": "R GRIP"}
## Left off the quick list in VR: these have a handle or a covered key of their own, never a row a thumb can slip onto; and
## what VR picks for itself (the graphics preset, the HUD's style: both on the settings pages).
const NOT_LISTED := ["eject", "self_destruct", "low_res", "hud_style"]
const LISTED := {0: [["gear_shield", "SUPPLY RACK"]], 2: [["radar_zoom", "RADAR RANGE"]], 4: [["vr_menu", "GAME MENU"]]}

static var seated := true  # (VrRig: in the machine's seat, or out of it: which hints)


static func short(action: String) -> String:
	if not seated and HINTS_OUT.has(action):
		return HINTS_OUT[action]
	return String(HINTS.get(action, ""))


## A deck's frame, cockpit space: the origin on its middle line at the far row, y up out of it, x outboard, z toward the pilot.
static func deck_xf(side: int) -> Transform3D:
	var s := 2.0 * side - 1.0
	var up := Vector3(-s * 0.208, 0.978, 0.0).normalized()
	var across := Vector3(s * 0.978, 0.208, 0.0).normalized()
	return Transform3D(Basis(across, up, Vector3(0, 0, 1)), Vector3(s * 0.414, -0.53, -0.292 - CockpitLore.EYE_Z) + up * 0.0415)


## The middle of key j on a deck, in that deck's frame.
static func key_at(j: int) -> Vector3:
	return Vector3(COL * (2.0 * (j % 2) - 1.0), 0.0, ROW * floorf(j / 2.0))


## The key nearest a point in the deck's frame.
static func key_near(q: Vector3) -> int:
	return clampi(roundi(q.z / ROW), 0, 4) * 2 + (1 if q.x > 0.0 else 0)


static func list_rows(page: int, rows: Array) -> Array:
	return rows.filter(func(r): return not (r[0] is String and r[0] in NOT_LISTED)) + (LISTED.get(page, []) as Array)
