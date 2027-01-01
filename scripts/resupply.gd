class_name Resupply
extends Node3D
## TSF resupply in the field, two reusable modules (docs/sortie_modules.md "RESUPPLY"): a story's (or a
## modular sortie's) cues call them; the mission's "resupply" block (a sortie pack's, merged by
## SortieGen.compile) configures them. Created by Story.setup on every machine when the mission uses
## them (Resupply.wanted), so the convoy's trucks get the same Allies ids everywhere.
##
## (a) THE SUPPLY CONVOY AND THE RELOADING FRAME
##   Three trucks (Allies vehicles "supply_frame" / "supply_ammo" / "supply_fuel") wait at the convoy's
##   start behind the line. "convoy_call" sends them up the road (the zone's road graph: Resupply.plan,
##   the same places at compile time and in flight) to the rendezvous; they park, the frame truck
##   unfolds the RELOADING FRAME (DEPLOY_S): a steel gantry of `bays` bays a TSF walks into and stands
##   in. Standing still in a bay: the arms swing in and clamp (T_CLAMP), the magazines go onto the hip
##   racks one by one (T_MAG each), the pintle rounds (T_SHELLS), the propellant boom tops the tanks up
##   (PROP_RATE % a second), the arms swing out (T_RELEASE). Leaving the bay stops it: what's been
##   loaded stays loaded. The trucks carry the STOCK (TRUCK_STOCK, by kind): a truck lost on the road
##   (BETA hunt them like any allied vehicle; a pack can be sent at the convoy: "ambush") takes its load
##   with it, so the flight gets partial loads. The frame truck lost before it's up: no frame, the
##   convoy is lost. Several TSFs: one per bay, the rest wait; AI wingmen that need it take a free bay
##   when nothing's on them (their story post moved there and back).
## (b) THE MISSILE-DELIVERED SUPPLY DROP (the Developer 2026-11-06, canon's Supply Container: the old artillery canister's place)
##   "supply_drop" (a place, or "flight": where the flight is): the rear battery launches `rounds` supply
##   missiles at it. Each is aimed with an error (sigma, a WILD chance of a far miss) and the fire control's
##   guess at the wind; it flies a lob to its separation point SEP_AGL up, throws off its fairings and motor
##   (they tumble away), the container rights itself, falls at FALL and lights its four retro thrusters from
##   RETRO_AGL down (no chute, for now). Laser-class that can see it (LaserNet.intercept: the ceiling, the
##   sight lines, the recharge, chaff) burn it: in flight every LASE_FLIGHT s, it's gone; falling, it may lose
##   the thrusters and come in hard (a smashed container, a hazard where it lands). Some retros fail anyway
##   (weak: a hard landing; dead: smashed). Landed: a green smoke beacon and a beacon tone; BETA are drawn to it
##   (the "pack" group woken and sent there). Stand at it OPEN_S seconds to blow it open: its door swings, its
##   rack slides out, and its load (CANISTER_LOAD x its state: intact 1.0, hard landing 0.7, smashed 0.3) goes to
##   whoever opened it (what's left stays in it for the next one).
##   GEAR (the Developer 2026-11-06: "grab a sword shield etc", "swap out in main hands and leave pintles alone"): an
##   open container's rack also holds GEAR_STOCK (none if it's smashed). A pilot standing at it: [7] opens the rack's
##   panel (RackPanel, 2026-12-22): drag a thing to a hand or a pylon; the magazines stay. (2026-12-22: a rack of rifles gives a Type 87 to either hand, and whatever's in the way in that hand, sword and
##   shield too, is dropped for it.) An AI wingman takes a rifle for a hand that lost its own (ai_gun_hand), nothing else off it. The host's word on the stock: "rs_gear" -> "gear".
##   What can't be taken says why, on the panel (a player's report: "is pressing 7 and 8 next
##   to a supply really can grab weapons?"): _gear_block, _rack_why.
## (c) PLACED CONTAINERS (the MISSION BUILDER's SUPPLY CONTAINER, the Developer 2026-12-23: "allow mission buiilder to have
##   unlimited refuel/restock locker pods but on a cooldown"): the mission's "supply_pods" [{"id", "at": [x, z], "face": deg,
##   "load": "rifles" | "melee" | "fuel", "refill_s": 30-1800 (none: used once)}], at most PODS_MAX: the same container or fuel
##   tank, down and intact from the start (_place_pods), opened and emptied as a dropped one is. With "refill_s": the first thing
##   taken out of it starts its clock (_pod_used), what's left can still be had, and when it runs out the whole load and rack are
##   back (_pod_full), for ever. The host's clock: "dr_cd" {i, in}, "dr_full" {i}. They don't count as the story's drops.
##
##   cues   [t, "convoy_call"(, {overrides})]   the convoy rolls (once; ignored after)
##          [t, "convoy_pack"]                    the frame folds up and the convoy goes home
##          [t, "supply_drop", place | "flight"(, n(, {"delay": s, ...}))]  CP warns; the guns fire
##                                                after delay s (default cfg drop.delay)
##   until  "convoy_open": true                   the frame is up
##          "convoy_done": true                   packed / gone / lost
##          "convoy_lost": beat                   the convoy was lost -> beat
##          "drop_landed": true                   every canister of the last salvo down (or burned)
##          "drop_secured": n                     n canisters opened (in all)
##          "drop_secured_new": n                 n opened since this beat began (a later restock: the first drop's don't count)
##
## HOST AUTHORITATIVE (multiplayer): the host runs the convoy (the trucks are Allies units: their
## motion reaches every machine), the bays, the canisters' fates; clients get Net.sortie_ev "rs"
## events: {k: "cv_go" | "cv_frame" | "cv_state" | "bays" | "restock" | "dr_fire" | "dr_burn" |
## "dr_land" | "dr_open" | "say"}. Every machine flies the canisters from the host's own numbers
## (dr_fire carries each one's flight), snapped to the host's landing (dr_land). Each machine loads its
## own pilot: the host decides how much ("restock" {slot, mags, shells, prop}) from the pilot's own
## report of what it's missing (a "supply" report with "mm" / "ms" every 2 s while resupply is live).
## NET_PROTOCOL 26.
##
## Tests: RESUPPLY log lines (always on): the convoy, each bay's sequence with the pilot's rounds and
## tank before and after, each canister (fired, lased, drift, landed, opened), a SUMMARY at the end.
## --rs-test=convoy (a short run in, 700 m) | drop (a salvo on the flight 4 s in); --rs-drain (the test
## pilot down to one magazine, a quarter of its pintle rounds and 35 % propellant; --rs-drain-wing: the
## AI wing too; --rs-dry-wing: the AI wing with nothing at all to shoot, THE DRY RULE's test); --rs-nolase (Laser-class don't shoot canisters: A/B). Debug scenes lj_resupply_*.

const Meshes := preload("res://scripts/resupply_meshes.gd")
const AllyMeshesR := preload("res://scripts/ally_meshes.gd")
const CUES := ["convoy_call", "convoy_pack", "supply_drop", "frame_all"]

# --- the frame ---
const BAY_R := 9.0  # m from a bay's stand mark: in the bay
const BAY_OUT := 13.0  # m: past this the occupant has left (stops the sequence)
const STILL := 4.0  # m/s: standing still
const T_CLAMP := 2.2
const T_MAG := 1.6
const T_SHELLS := 4.0
const PROP_RATE := 6.0  # % of a tank a second
const T_RELEASE := 1.6
const DEPLOY_S := 16.0  # the frame unfolding off its truck
const PACK_S := 8.0
const AI_NEED_AMMO := 0.55  # an AI wingman under this share of its rounds (or tank) goes to a bay
const AI_NEED_PROP := 55.0
const AI_NEED_SHELLS := 0.5  # (or its pylon guns half empty: the 57 mm's rounds, which ammo_frac leaves out)
const AI_DRY := 0.25  # (rounds / tank under this, or the pylon guns 85% gone: it goes to rearm even in the fight)
const AI_BAY_TIMEOUT := 75.0
const AI_AGAIN := 60.0  # s: a wingman whose claim timed out (it couldn't get there) leaves the bays to its mates before it tries again
var _ai_again := {}  # wingman slot -> mission t
const AI_TRIP_V := 70.0  # m/s: a claim's allowance for the way there
var _all_on_t := 0.0
const ALL_NEAR := 700.0  # m from the frame: THE DIVERT's AI take a bay from here
## What each truck carries: magazines (2000-round TSF rifle magazines, Weapons.MAG_ROUNDS; a two-gun machine's full load is 4 of
## them since 0.7.6, 6 of 1000 before: every stock of magazines x 4/6, rounded up, 4 + 14 -> 3 + 10), pintle loads (1.0 = both
## pintles' full load, any loadout) and propellant (% of a tank).
const TRUCK_STOCK := {"frame": {"mags": 3, "shells": 0.5, "prop": 0.0},
	"ammo": {"mags": 10, "shells": 3.0, "prop": 0.0},
	"fuel": {"mags": 0, "shells": 0.0, "prop": 260.0}}
const TRUCK_TYPE := {"frame": "supply_frame", "ammo": "supply_ammo", "fuel": "supply_fuel"}
## THE RIG TRUCKS (the Developer 2026-11-05: "do a simpler reloading frame, a truck with a telescoping bit on the back";
## convoy "rigs": true): no gantry. One rig truck a bay (the frame truck the first, "rig" trucks the rest, kind "frame" /
## "rig", Allies "supply_rig": tools/blender/army_vehicles.py) backs up behind its bay, drops its outriggers, raises its
## mast off the bed and telescopes it up; the crossbar's clamp arms take the TSF's shoulders, the hose hangs from the
## head. A rig truck lost: its bay's gone (_bay_ok). The deck and stand marks as before (resupply_meshes.rig_deck).
const RIG_Z := 7.5  # m behind the stand line (bay frame +Z) the rig truck's centre parks, its back to the TSF
## THE G-05 (the Developer 2026-12-14, Codex's mobile repair truck in place of the rig truck: "add all three"): the same truck
## a bay, the same sequence; its jacks, outriggers, two masts and two work baskets move by Codex's own 145 frames
## (assets/allies/field_fleet_g05.json: a rigid part's place under its parent, a frame; frames 1-138 the deployment, by the
## frame's unfolding; 138-145 the baskets in on the machine, by the bay's clamp). The magazines come down on a line from each
## basket's hoist, the propellant hose from the right basket's outlet, a lamp on each, a welder in each once it's up
## (yellow hard hats). --fleet=old, or the files missing: the rig truck and its mast as before.
const G05_Z := 7.282  # (its own stand distance: Codex's fit of the Gekishin between the masts)
## ROOM TO DEPLOY (the Developer 2026-12-14: "make sure they have enough space between them to deploy", "for all truck types"):
## a G-05 is 16.88 m across its pads as it unfolds, 12 cm from its neighbour at the old 17 m: its bays stand G05_BAY_W apart
## (3.1 m between two gantries' pads). And as the frame comes up, every parked truck's ground against every other's is
## measured (_clearance: the G-05s at their widest, the bowsers and the ammunition trucks as they stand) and logged, a
## warning under CLEAR_MIN.
const G05_BAY_W := 20.0
const G05_HALF := Vector2(8.45, 4.6)  # its ground deployed, half x and z, about G05_MID_Z
const G05_MID_Z := 0.85
const TRUCK_HALF := Vector2(1.5, 3.75)
const CLEAR_MIN := 2.0
const G05_JSON := "res://assets/allies/field_fleet_g05.json"
const G05_DEPLOY := 138.0  # the frame the deployment ends at
const G05_LAST := 145.0
## truck-local at frame 145, the right side's (x mirrored for the left): the hoist's fairlead, the hose's outlet, the lamp
## housings' middle, a welder's feet.
const G05_HOIST := Vector3(6.223, 15.130, 8.929)
const G05_HOSE := Vector3(6.198, 15.158, 8.187)
const G05_LAMP := Vector3(7.010, 15.193, 7.633)
const G05_FEET := Vector3(6.868, 13.994, 8.682)
const PODS_MAX := 8  # placed containers
const POD_LOADS := {"rifles": "guns", "melee": "melee", "fuel": "fuel"}  # (the file's word -> rack_kind)
const REFILL_S := [30, 1800]  # s: a placed container's cooldown
const POD_LOOK := 0.1  # s between looks at who stands by a placed one (they're there all mission)
const POD_SMOKE_R := 1500.0  # m: a placed one's green smoke, seen from inside this
static var _g05_keys := {}  # part -> [parent, PackedVector3Array, Array of Quaternion], a frame each
static var _g05_tried := false


static func _g05_on() -> bool:
	if not _g05_tried:
		_g05_tried = true
		if AllyMeshesR.field_on() and FileAccess.file_exists(G05_JSON) and AllyMeshesR.part("g05_chassis") != null:
			var d = JSON.parse_string(FileAccess.get_file_as_string(G05_JSON))
			if d is Dictionary and d.has("parts"):
				for k: String in d["parts"]:
					var pos := PackedVector3Array()
					var rot: Array[Quaternion] = []
					for key: Array in d["parts"][k]["keys"]:
						pos.append(Vector3(key[1][0], key[1][1], key[1][2]))
						rot.append(Quaternion(key[2][0], key[2][1], key[2][2], key[2][3]).normalized())
					_g05_keys[k] = [String(d["parts"][k]["parent"]), pos, rot]
	return not _g05_keys.is_empty()
const RIG_MAST_Z := 3.0  # truck-local: the mast's hinge at the very back
const RIG_HINGE_Y := 3.5
const RIG_EXT := 2.9  # each telescoping section's reach
const RIG_DROP := 2.8  # the hose's pay-out (the old gantry's 9 m from its 23 m beam: the nozzle ends ~14 m up the same)

# --- the drop ---
## The ammunition container's load. "prop": % of a TSF's tank. It carried none from 2026-11-19 (the Developer: "lore doesnt have
## refueling from canisters, its just ammo ... refuel woudl be from one of the truck frame things") to 2026-12-15, reversed then:
## "the rocket resupply pod things, allow them to refuel, people gettin killed out there", "just give them some fuel as well as
## ammo". Half a tank an intact one, three quarters from 2026-12-23 ("make it 100% actually", then "actually 75%"), x its state as the rest of it; what the opener has no room for stays in it for the next.
const CANISTER_LOAD := {"mags": 4, "shells": 0.6, "prop": 75.0}  # (mags 6 -> 4 as they went from 1000 rounds to 2000, 2026-12-15; 3 -> 6, the Developer 2026-11-06: "a bit stingy": a full rifle load)
const OPEN_R := 15.0
const OPEN_S := 4.0
const TAKE_S := 2.0  # a canister already open: what's left, in this long
const SEP_AGL := 420.0  # the fairings off, this far up
const FALL := 55.0  # m/s: the container falling, before its retros
const RETRO_AGL := 110.0  # the retros light (a steady braking to the landing's speed)
const V_LAND := 3.0
const V_LAND_WEAK := 16.0  # (a weak retro: a hard landing)
const DRIFT := 0.3  # the share of the wind a falling container takes
const LASE_FLIGHT := 1.5  # s between a Laser-class's looks at a missile, in flight
const SEP_TURN := 2.2  # s the container takes to right itself
const GEAR_STOCK := {"melee": {"shield": 1, "sword": 2, "rifle": 0}, "guns": {"shield": 0, "sword": 0, "rifle": 6}}  # (by rack_kind)
## What's asked for -> its stock: _l / _r that hand, _pl / _pr that pylon; "sword" whichever hand suits (_gear_hand).
const GEAR := {"shield": "shield", "sword": "sword", "sword_l": "sword", "sword_r": "sword", "rifle_l": "rifle", "rifle_r": "rifle", "rifle_pl": "rifle", "rifle_pr": "rifle"}
const GEAR_AT := ["left hand", "right hand", "left pylon", "right pylon"]  # (_gear_hand)
const POD_GLB := "res://assets/resupply/supply_pod.glb"
const POD_ALBEDO := "res://assets/resupply/supply_pod_albedo.png"
const POD_SHELL := "res://assets/resupply/supply_pod_shell.png"
## The retro thrusters' exits, the container's frame (tools/blender/supply_pod.py).
## Its size (the Developer 2026-11-21: "about 15 metres tall and about the width of a TSF"): the model's built at the old
## 3.94 x 3.12 x 10 m and scaled by these (tools/blender/supply_pod.py SX, SY): 7 x 5.5 x 15 m.
const POD_KXZ := 7.0 / 3.94
const POD_KY := 1.5
const RETRO_AT := [Vector3(-1.38 * POD_KXZ, 0.02, -0.98 * POD_KXZ), Vector3(1.38 * POD_KXZ, 0.02, -0.98 * POD_KXZ), Vector3(-1.38 * POD_KXZ, 0.02, 0.98 * POD_KXZ), Vector3(1.38 * POD_KXZ, 0.02, 0.98 * POD_KXZ)]
const BOOSTER_AT := Vector3(0, -3.6 * POD_KY, 0)
const DOOR_OUT := 6.0  # m: the front face slides straight out this far on its rails (the Developer 2026-11-21: "one of the
## faces slides out showing a weapons rack" "with the loadout e.g. sword shield guns etc")
const OPEN_T := 2.6  # s: the face out on its rails, the rack on the back of it (the Developer 2026-11-21: "the inner rack can
## just be part of the door when it opens up"): the gear comes out into the open with it
## The landing legs (the Developer 2026-11-21: "little legs that fold out from the corners for stability when landing"): one
## at each lower corner, folded up the edge in flight, swung down over LEG_T once the container's righted itself.
const LEG_H0 := 1.25  # the hinges' height (supply_pod.py)
const LEG_AT := Vector2(3.6, 2.87)  # the corners' hinges (the container's half width and depth, a little out)
const LEG_FOLD := PI * 0.5 + 0.407  # rad up from deployed: the strut along the corner (0.407: its slope, atan2(1.25, 2.9))
const LEG_T := 1.3
## THE FUEL TANK (the Developer 2026-11-21: "another locker in this style but it would be more cylindrical and be for refuelling
## during special missions with a little arm that comes out to connect to TSF"): the same missile, a round tank
## (tools/blender/fuel_pod.py), only propellant in it. A salvo is fuel when its drop's opts say "kind": "fuel" (a special
## mission's; the ordinary drop is ammunition and three quarters of a tank, CANISTER_LOAD). Stand still by it: the crane arm on its top unfolds,
## reaches to the TSF's back and couples; the tank pumps FUEL_RATE into it while it stands there.
const FUEL_GLB := "res://assets/resupply/fuel_pod.glb"
const FUEL_ALBEDO := "res://assets/resupply/fuel_pod_albedo.png"
const FUEL_RETRO_AT := [Vector3(2.3, 0.02, 0.0), Vector3(-2.3, 0.02, 0.0), Vector3(0.0, 0.02, 2.3), Vector3(0.0, 0.02, -2.3)]
const FUEL_BOOSTER_AT := Vector3(0, -3.2, 0)
const FUEL_LEG_AT := Vector2(2.58, 2.58)  # (the legs on the diagonals, round the skirt)
const FUEL_LOAD := 250.0  # % of a TSF's tank it holds (two and a half fills)
const FUEL_RATE := 12.0  # % of a tank a second through the arm
const FUEL_R := 12.0  # m from its middle a TSF stands to be reached
const ARM_LA := 3.6  # the first boom (fuel_pod.py LA)
const ARM_LB := 3.55  # the second boom to its nozzle's wrist, the stage in (LB0 + 0.15)
const ARM_EXT := 3.5  # the stage's slide
const ARM_NOZ := 1.1
const ARM_BX := 0.62  # (the second boom's offset beside the first)
const ARM_T := 3.0  # s: folded to coupled
const SHELL_SPEED := 260.0  # m/s along the ground: the time of flight
const LASE_EVERY := 0.5
const HAZARD_R := 11.0  # (the container's 7 m across now)

## Every line the modules say (Resupply.check: they exist). Speakers: CP, FD (the guns), FP (the
## frame's crew chief), 01 (the SL), 02, 03.
## "": not said. The old artillery supply rounds' calls (chutes, canisters, the guns holding for the Laser-class) are
## off the air: the drop is the rocket-landed container now (the Developer 2026-11-20: "old lines re artillery shells
## resupply need removing"). Their recordings stay in data/radio_lines_resupply.json.
const LINES := {
	"convoy_call": "st_rs_cp_convoy", "convoy_1min": "st_rs_cp_convoy_1min", "convoy_hit": "st_rs_cp_convoy_hit",
	"convoy_breach": "st_rs_cp_convoy_breach", "drop_warn_clear": "",
	"truck_lost": "st_rs_cp_truck_lost", "convoy_lost": "st_rs_cp_convoy_lost", "frame_up": "st_rs_fp_frame_up",
	"frame_sl": "st_rs_01_frame", "frame_next": "st_rs_fp_next", "frame_empty": "st_rs_fp_empty", "frame_hit": "st_rs_fp_hit",
	"escort": "st_rs_01_escort", "drop_warn": "", "drop_shot": "",
	"drop_lased": "", "drop_wide": "", "drop_down": "",
	"drop_beta": "", "drop_none": "", "reloaded_02": "st_rs_02_reloaded",
	"reloaded_03": "st_rs_03_reloaded", "burned_03": "",
	"guns_holding": "", "guns_reminder": "", "guns_free": "",
	"guns_timeout": "", "req_none": ""}

var s  # Story
var m  # main
var cfg := {}
var authority := true
var _log := true
var _t := 0.0

# --- the convoy ---
var cv_state := "idle"  # idle | rolling | deploying | open | packing | gone | lost
var _cv_t := 0.0
var trucks: Array = []  # {kind, u (Allies.Unit), stock: {mags, shells, prop}, lost}
var route := PackedVector3Array()
var frame_at := Vector3.INF
var frame_yaw := 0.0
var bays: Array = []  # {slot, ph, t, plan, got, acc, ai, cool: {slot: true}}
var _frame: Node3D
var _bay_vis: Array = []  # {arms: [Node3D, Node3D], mags: [Node3D, Node3D], boom: Node3D, nozzle: Node3D, lamp: StandardMaterial3D}
var _frame_k := 0.0  # 0 folded on its truck .. 1 up
var _said_1min := false
var _ambush_done := false
var _ambush_hit_t := -100.0
var all_on := false  # (THE DIVERT: "frame_all")
var all_done := {}  # slot -> true: through a bay since the order
var lift = null  # a lift the frame rides on (THE SEAWALL's, SeawallSite: lift_down()): a bay's arms only clamp once it's down
var _escort = null  # the AI wingman covering the convoy (a Wingman), its post kept
var _escort_post := Vector3.INF
var _escort_until := 0.0
var _ai_bay := {}  # wingman slot -> {bay, w, t} (her post moved there and back: FlightNav.Rearm)
var _empty_t := 0.0
var _bays_send_t := 0.0
var _hit_say_t := -100.0
var given := {}  # slot -> {mags, shells, prop} (the summary)

# --- the drop ---
var drops: Array = []  # canisters (see _dr_new)
var _salvo: Array = []  # the indices of the last salvo
var _opened_beat := ""  # ("drop_secured_new": the beat counted, and opened_n as it began)
var _opened_base := 0
var _salvo_t := -1.0e9  # (mission time it was fired: "drop_lost" judges only a salvo of the beat's own)
var _drop_pending: Array = []  # [due mission t, aim, n, opts]
var hold_left := 0.0  # s the guns will still hold the supply rounds for (the "clear" group's Laser-class up); 0: not holding
var hold_up := 0  # how many of them are still up
var _gh_t := 0.0
var _pack_sent := false
var _opening := {}  # canister index -> [slot, t]
var lased_n := 0
var _lased_said_t := -1000.0  # (mission time CP last called a canister burned)
const LASED_GAP := 45.0
var opened_n := 0
var _beacon_players: Array = []

# --- local (every machine: its own pilot) ---
var my_bay := -1
var reports := {}  # host: slot -> {mm, ms, prop, t}
var _rep_t := 0.0
var _marker: WaypointMarker
var _ap_go := false
var _ap_target := Vector3.INF
var _mat: StandardMaterial3D
var _test := ""
var _drain := false
var _tough_trucks := false
var _drain_wing := false
var _dry_wing := false
var _nolase := false
var _drained := false
var _pump: AudioStreamPlayer3D


## Does this mission use the modules? (Its "resupply" block, or a beat cue that calls one.)
static func wanted(mission: Dictionary) -> bool:
	if mission.has("resupply") or (mission.get("supply_pods") is Array and not (mission["supply_pods"] as Array).is_empty()):
		return true
	var st: Dictionary = mission.get("story", {})
	var txt := JSON.stringify(st.get("beats", [])) + JSON.stringify(st.get("events", []))
	# (a custom mission's own SUPPLY DROP too: on the open maps, whose story has no supply cue, it did nothing, 2026-12-22)
	for c in CUES:
		if txt.contains("\"%s\"" % c):
			return true
	return false


func setup(story, mission: Dictionary) -> void:
	s = story
	m = story.m
	cfg = (mission.get("resupply", {}) as Dictionary).duplicate(true)
	authority = Net.is_host()
	name = "Resupply"
	_mat = Meshes.material()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rs-test="):
			_test = a.substr(10)
		elif a == "--rs-tough-trucks":
			_tough_trucks = true  # (tests: the convoy can't be killed, a debug scene's beach not having been cleared first)
		elif a == "--rs-drain":
			_drain = true
		elif a == "--rs-drain-wing":
			_drain_wing = true
			_drain = true
		elif a == "--rs-dry-wing":
			_drain_wing = true  # (as --rs-drain-wing, the AI wing bone dry: no rounds, no spares, no pylon rounds)
			_dry_wing = true
			_drain = true
		elif a == "--rs-nolase":
			_nolase = true
	# A debug scene's "resupply": {"convoy_ago": s (the convoy that far down the road already),
	# "drop_delay": s, "no_drop" / "no_convoy" (one module at a time), "drain" (as --rs-drain)}.
	_dbg = (DebugScenes.story_cfg().get("resupply", {}) as Dictionary).duplicate()
	if bool(_dbg.get("drain", false)):
		_drain = true
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--rs-kill-lasers="):
			_kill_lz = [a2.substr(17).get_slice("@", 0), float(a2.substr(17).get_slice("@", 1))]
		if a2.begins_with("--rs-kill-truck="):
			_kill_truck = [a2.substr(16).get_slice("@", 0), float(a2.substr(16).get_slice("@", 1))]
		if a2.begins_with("--rs-chute="):
			_dbg["chute_agl"] = float(a2.substr(11))  # (the separation's height)
		if a2.begins_with("--rs-nest-down-at="):
			_nest_down_at = float(a2.substr(18))
			_dbg["nest_down"] = true
		if a2.begins_with("--rs-nest-keep="):
			_nest_keep = int(a2.substr(15))
		if a2.begins_with("--rs-drop-ago="):
			_dbg["drop_ago"] = float(a2.substr(14))
		if a2.begins_with("--rs-clear-hp="):
			_clear_hp = float(a2.substr(14))  # (tests: the drop's "clear" Laser-class that much tougher and out of the blasts' kill radius, so the line's fire doesn't kill them before the guns hold: the hunt team)
		if a2.begins_with("--rs-ago="):
			_dbg["convoy_ago"] = float(a2.substr(9))  # (captures: the convoy that far in already)
	if "--rs-nodrop" in OS.get_cmdline_user_args():
		_dbg["no_drop"] = true  # (tests: the convoy alone)
	if "--rs-noconvoy" in OS.get_cmdline_user_args():
		_dbg["no_convoy"] = true  # (tests: the drop alone)
	_cam_args()
	Net.sortie_ev.connect(_on_net)
	var cc: Dictionary = cfg.get("convoy", {})
	if not cc.is_empty() and not bool(cc.get("later", false)):
		_convoy_setup(cc)  # ("later": the trucks only come in with the "convoy_call" (OPERATION: BEACHHEAD's off a landing craft))
	elif _test in ["convoy", "both"]:
		_defer_convoy = true  # (tests: planned from where the flight is once it's been placed: the first tick)
	# The reloading frame's meshes made now, with the load (perf 2026-10-20: built when the convoy came in, with
	# their first pipelines, a 26-33 ms frame); main._warmup draws their materials (warm_items).
	for what in ["arm", "mag", "boom", "nozzle"]:
		_mesh(what)
	_pod_load()
	_place_pods(mission.get("supply_pods"))
	_frame_base(clampi(int((cfg.get("convoy", {}) as Dictionary).get("bays", 2)), 1, 4))
	if Game.allies != null and not Game.allies.unit_destroyed.is_connected(_on_unit_destroyed):
		Game.allies.unit_destroyed.connect(_on_unit_destroyed)
	if _log:
		LogBatch.out("RESUPPLY setup: convoy %s (%d trucks, %d bays, route %d pts, %.0f m), drop %s%s" % ["yes" if not trucks.is_empty() else "no", trucks.size(), bays.size(),
			route.size(), _route_len(), "yes" if cfg.has("drop") else "no", (" (test %s)" % _test) if _test != "" else ""])


# =========================================================================================
# The road graph and the places (static: SortieGen's compile reads them as role:resupply.*)
# =========================================================================================

static var _graphs := {}
static var _plans := {}
static var _zone_json := {}


static func _zone(zone: String) -> Dictionary:
	if not _zone_json.has(zone):
		var p := "res://data/zones/%s.json" % zone
		var d = Mods.read_json(p) if FileAccess.file_exists(p) else null
		_zone_json[zone] = d if d is Dictionary else {}
	return _zone_json[zone]


static func _road_x(r: Array, z: float) -> float:
	return float(r[0]) * sin(z / float(r[1])) + float(r[2]) * sin(z / float(r[3]) + float(r[4])) + float(r[5])


## The zone's roads as a graph: the main road (x = road_x(z)) and the builder's road features,
## resampled every 80 m, joined where they meet (within 60 m). {pts: PackedVector2Array, astar: AStar2D}
static func road_graph(zone: String) -> Dictionary:
	if _graphs.has(zone):
		return _graphs[zone]
	var zd := _zone(zone)
	var lines: Array = []
	if zd.has("road"):
		var r: Array = zd["road"]
		var rz: Array = zd.get("road_z", [-16000.0, 16000.0])
		var pl := PackedVector2Array()
		var z := maxf(float(rz[0]), -16000.0)
		while z <= minf(float(rz[1]), 16000.0):
			pl.append(Vector2(_road_x(r, z), z))
			z += 80.0
		lines.append(pl)
	for f in zd.get("features", []):
		if String(f.get("type", "")) != "road":
			continue
		var pl := PackedVector2Array()
		var pts: Array = f["pts"]
		for i in pts.size() - 1:
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
			var n := maxi(ceili(a.distance_to(b) / 80.0), 1)
			for k in n:
				pl.append(a.lerp(b, float(k) / n))
		if not pts.is_empty():
			pl.append(Vector2(float(pts[-1][0]), float(pts[-1][1])))
		lines.append(pl)
	var all := PackedVector2Array()
	var line_of := PackedInt32Array()
	var astar := AStar2D.new()
	for li in lines.size():
		var pl: PackedVector2Array = lines[li]
		for i in pl.size():
			var id := all.size()
			all.append(pl[i])
			line_of.append(li)
			astar.add_point(id, pl[i])
			if i > 0:
				astar.connect_points(id - 1, id)
	# Junctions: a hashed grid, 100 m cells; points of different lines within 60 m are joined.
	var grid := {}
	for i in all.size():
		var key := Vector2i(floori(all[i].x / 100.0), floori(all[i].y / 100.0))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	for i in all.size():
		var key := Vector2i(floori(all[i].x / 100.0), floori(all[i].y / 100.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for j in grid.get(key + Vector2i(dx, dz), []):
					if j > i and line_of[j] != line_of[i] and all[i].distance_to(all[j]) < 60.0:
						astar.connect_points(i, j)
	var g := {"pts": all, "astar": astar}
	_graphs[zone] = g
	return g


static func _nearest(g: Dictionary, p: Vector2, within: float) -> int:
	var pts: PackedVector2Array = g["pts"]
	var best := -1
	var bd := within
	for i in pts.size():
		var d := pts[i].distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best


## The convoy's places for an anchor (the place the flight holds) and the way back from it (our
## side: the opposite of the front's facing): {frame: [x, z], yaw (deg: the way a TSF in a bay faces),
## route: [[x, z]...] (from the start to the frame's road), park: [[x, z] x3], from, ambush, drop}.
## The same numbers at compile (SortieGen) and in flight.
static func plan(zone: String, anchor: Vector2, back: Vector2, opts := {}) -> Dictionary:
	var key := "%s|%.0f|%.0f|%.2f|%.2f|%s" % [zone, anchor.x, anchor.y, back.x, back.y, JSON.stringify(opts)]
	if _plans.has(key):
		return _plans[key]
	back = back.normalized() if back.length() > 0.01 else Vector2(0, 1)
	var g := road_graph(zone)
	var want_frame := anchor + back * float(opts.get("back", 550.0))
	var want_from := anchor + back * float(opts.get("from_back", 2000.0))
	var fi := _nearest(g, want_frame, float(opts.get("snap", 900.0)))
	var si := _nearest(g, want_from, float(opts.get("snap", 900.0)) * 1.6)
	var road: Array = []
	var pts: PackedVector2Array = g["pts"]
	if fi >= 0 and si >= 0 and fi != si:
		var path: PackedInt64Array = (g["astar"] as AStar2D).get_id_path(si, fi)
		for id in path:
			road.append(pts[id])
	if road.size() < 2:
		road = [want_from, want_frame + back * 40.0]
	var rv: Vector2 = road[-1]
	var dir: Vector2 = (road[-1] - road[-2]).normalized() if road.size() > 1 else -back
	var perp := Vector2(-dir.y, dir.x)
	if perp.dot(anchor - rv) < 0.0:
		perp = -perp  # (the frame stands off the road on the anchor's side)
	var frame := rv + perp * 36.0
	var face := (anchor - frame).normalized()
	var yaw := rad_to_deg(atan2(-face.x, -face.y))
	var park: Array = []
	for k in 3:
		var q := rv - dir * (14.0 + k * 22.0) + perp * 8.0
		park.append([q.x, q.y])
	var rt: Array = []
	for q in road:
		rt.append([q.x, q.y])
	# The ambush: off the road's middle, out on the far flank (away from the anchor).
	var mid: Vector2 = road[road.size() / 2]
	var amb := mid - perp * float(opts.get("ambush_off", 520.0))
	var drop := anchor + back * 120.0
	var out := {"frame": [frame.x, frame.y], "yaw": yaw, "route": rt, "park": park, "from": rt[0], "ambush": [amb.x, amb.y],
		"drop": [drop.x, drop.y], "road": fi >= 0}
	_plans[key] = out
	return out


## role:resupply.<frame|yaw|route|park|from|ambush|drop> for SortieGen._role: the plan for the zone's
## hold point (front.hold) and the way back from the front (front.front_dir reversed).
static func role(ctx: Dictionary, parts: PackedStringArray):
	var anchor = SortieGen._role(ctx, "front.hold")
	if anchor is Dictionary and anchor.has("x"):
		anchor = [anchor["x"], anchor["z"]]
	if not (anchor is Array):
		return null
	var fd = SortieGen._role(ctx, "front.front_dir")
	var back := Vector2(0, 1)
	if fd is Array and (fd as Array).size() >= 2:
		back = -Vector2(float(fd[0]), float(fd[1]))
	var pl := plan(String(ctx["zone"]), Vector2(float(anchor[0]), float(anchor[1])), back)
	var what := parts[1] if parts.size() > 1 else "frame"
	return pl.get(what, null)


func _route_len() -> float:
	var d := 0.0
	for i in range(1, route.size()):
		d += Vector2(route[i].x - route[i - 1].x, route[i].z - route[i - 1].z).length()
	return d


# =========================================================================================
# The convoy
# =========================================================================================

func _convoy_setup(cc: Dictionary) -> void:
	var fr = cc.get("frame", null)
	var rt: Array = cc.get("route", [])
	if not (fr is Array) or rt.size() < 2:
		# (a story's cue with only an anchor, or the test: the plan from here)
		var anchor: Vector3 = s.pt(cc.get("anchor", "lead")) if cc.has("anchor") else (s.points.get("line", s.p.pos) if s.points.has("line") else s.p.pos)
		if _test == "convoy" or _test == "both":
			anchor = s.p.pos
		var bk: Array = cc.get("back_dir", [0, 1])
		var opts := {"back": float(cc.get("back", 260.0 if _test != "" else 550.0)), "from_back": float(cc.get("from_back", 900.0 if _test != "" else 2000.0))}
		var pl := plan(Terrain.zone, Vector2(anchor.x, anchor.z), Vector2(float(bk[0]), float(bk[1])), opts)
		fr = pl["frame"]
		cc["yaw"] = pl["yaw"]
		rt = pl["route"]
		cc["park"] = pl["park"]
	if _test == "convoy" and cc.has("route") and rt.size() >= 2:
		# (tests: the last 700 m of the road only)
		var keep: Array = [rt[-1]]
		var acc := 0.0
		for i in range(rt.size() - 2, -1, -1):
			acc += Vector2(float(rt[i][0]) - float(rt[i + 1][0]), float(rt[i][1]) - float(rt[i + 1][1])).length()
			keep.push_front(rt[i])
			if acc > 700.0:
				break
		rt = keep
	frame_at = Vector3(float(fr[0]), 0.0, float(fr[1]))
	frame_at.y = Terrain.height(frame_at.x, frame_at.z)
	frame_yaw = deg_to_rad(float(cc.get("yaw", 0.0)))
	for q in rt:
		var v := Vector3(float(q[0]), 0.0, float(q[1]))
		v.y = Terrain.height(v.x, v.z)
		route.append(v)
	if float(cc.get("clear", 0.0)) > 0.0 and Game.props != null:
		# (THE SEAWALL's trucks on the wall road, 2026-11-08: the houses where the bays and the trucks stand gone, no wreck)
		Game.props.clear_round(frame_at, float(cc["clear"]))
	var nb := clampi(int(cc.get("bays", 2)), 1, 4)
	for i in nb:
		bays.append({"slot": -1, "ph": 0, "t": 0.0, "plan": {}, "got": {"mags": 0, "shells": 0.0, "prop": 0.0}, "acc": 0.0, "cool": {}})
	var park: Array = cc.get("park", [])
	var kinds: Array = cc.get("trucks", ["frame", "ammo", "fuel"])
	rigs = bool(cc.get("rigs", false))
	var bay_order: Array = []
	if rigs:
		# (one truck a bay: the frame truck and nb-1 rig trucks first in the column; the lead takes the bay farthest from
		# the road's end, so none drives past one already parked)
		var k2: Array = ["frame"]
		for i in nb - 1:
			k2.append("rig")
		for kd in kinds:
			if String(kd) != "frame":
				k2.append(kd)
		kinds = k2
		var end: Vector3 = route[-1]
		for i in nb:
			bay_order.append(i)
		bay_order.sort_custom(func(a, b): return _flat2(rig_spot(a), end) > _flat2(rig_spot(b), end))
	var dir := (route[1] - route[0]) if route.size() > 1 else Vector3.FORWARD
	dir.y = 0.0
	dir = dir.normalized()
	if Game.allies == null:
		return
	for i in kinds.size():
		var kind := String(kinds[i])
		var at: Vector3 = route[0] - dir * (30.0 * i + 10.0)
		var gi: int = Game.allies.spawn_group({"type": ("supply_rig" if rigs and kind in ["frame", "rig"] else TRUCK_TYPE.get(kind, "truck")), "count": 1, "at": [at.x, at.z],
			"face": rad_to_deg(atan2(-dir.x, -dir.z)), "name": "rs_truck_%s" % kind, "orders": "hold"})
		if gi < 0:
			continue
		var u = Game.allies.groups[gi]["units"][0]
		if _tough_trucks:
			u.hp *= 1.0e6
		var stk: Dictionary = (TRUCK_STOCK.get(kind, {}) as Dictionary).duplicate()
		var k := float(cc.get("stock_k", 1.0))
		stk["mags"] = int(round(float(stk.get("mags", 0)) * k))
		stk["shells"] = float(stk.get("shells", 0.0)) * k
		stk["prop"] = float(stk.get("prop", 0.0)) * k
		var pi := i if not rigs else (i - nb + 1)  # (rigs: the ammo and fuel trucks take park[1], park[2])
		var pk = park[pi] if pi >= 0 and pi < park.size() else null
		var pv := Vector3(float(pk[0]), 0, float(pk[1])) if pk is Array else route[-1] - dir * (14.0 + 22.0 * i)
		var bi := -1
		if rigs and i < nb:
			bi = int(bay_order[i])
			pv = rig_spot(bi)
		pv.y = Terrain.height(pv.x, pv.z)
		trucks.append({"kind": kind, "u": u, "stock": stk, "lost": false, "park": pv, "bay": bi})
		if bi >= 0:
			_rig_build(trucks[-1])
	cfg["convoy"] = cc


var _dbg := {}


func convoy_call(ago := 0.0) -> void:
	if cv_state != "idle" or trucks.is_empty() or bool(_dbg.get("no_convoy", false)):
		return
	ago += float(_dbg.get("convoy_ago", 0.0))
	cv_state = "rolling"
	_cv_t = 0.0
	var spd := float(cfg.get("convoy", {}).get("speed", 14.0))
	var lead = null
	for i in trucks.size():
		var tk: Dictionary = trucks[i]
		var pts := route.duplicate()
		if tk.has("pre"):
			pts = PackedVector3Array(tk["pre"]) + pts  # (off a landing craft: down her ramp first)
		if int(tk.get("bay", -1)) >= 0:
			pts.append(rig_spot(int(tk["bay"]), -18.0))  # (in front of the stand line, then straight back: it ends facing away)
		pts.append(tk["park"])
		if tk["u"].alive:
			Game.allies.drive(tk["u"], pts, lead, 30.0, spd)
			lead = tk["u"]
	if ago > 0.0:
		_ff_convoy(ago, spd)
	var call_line: String = "st_sw_cp_convoy" if SeawallSite.current != null else LINES["convoy_call"]  # (the Developer's playtest 2026-11-09: "keep the road clear? wrong line": no road to clear on the wall)
	_say(call_line, false)
	_send({"k": "cv_go", "say": call_line})
	if _log:
		LogBatch.out("RESUPPLY %.1f convoy called: %d trucks, %.0f m of road at %.0f m/s (ETA %.0f s), the frame at (%.0f, %.0f), %d bays" % [m.mission_t, trucks.size(),
			_route_len(), spd, _route_len() / maxf(spd * 0.85, 1.0), frame_at.x, frame_at.z, bays.size()])


## A debug scene started part-way through: the convoy as far down the road as it would have come.
func _ff_convoy(ago: float, spd: float) -> void:
	var go := minf(ago * spd * 0.85, _route_len() - 40.0)  # (never past the end of the road: they still pull in and park)
	for i in trucks.size():
		var u = trucks[i]["u"]
		var d := maxf(go - 30.0 * i, 0.0)
		var acc := 0.0
		for j in range(1, route.size()):
			var seg := route[j] - route[j - 1]
			var sl := Vector2(seg.x, seg.z).length()
			if acc + sl >= d:
				var q := route[j - 1] + seg * ((d - acc) / maxf(sl, 0.01))
				u.pos = Vector3(q.x, Terrain.height(q.x, q.z), q.z)
				u.wi = j
				u.yaw = atan2(-seg.x, -seg.z)
				break
			acc += sl


func convoy_pack() -> void:
	if not cv_state in ["open", "deploying"]:
		return
	cv_state = "packing"
	_cv_t = 0.0
	for b in bays:
		if int(b["slot"]) >= 0:
			_bay_finish(b, "packing up")
	_ai_release_all()
	_send({"k": "cv_state", "state": "packing"})
	if _log:
		LogBatch.out("RESUPPLY %.1f the frame packs up: stock left %s" % [m.mission_t, _stock_str()])


func stock() -> Dictionary:
	var o := {"mags": 0, "shells": 0.0, "prop": 0.0}
	for tk in trucks:
		if tk["lost"]:
			continue
		o["mags"] += int(tk["stock"]["mags"])
		o["shells"] += float(tk["stock"]["shells"])
		o["prop"] += float(tk["stock"]["prop"])
	return o


## What the AI may take of it: the trucks' propellant less HUMAN_KEEP for each human pilot up (a player 2026-12-14, hurt leg,
## "stuck at 51% as max refillable": two flights' AI had the fuel truck dry, the last of it was all a late player got, and
## the bay ran its whole sequence for nothing after). Ammunition as ever.
const HUMAN_KEEP := 80.0  # % of a tank
func ai_stock() -> Dictionary:
	var st := stock()
	var n := 1 if m.player.alive and m.player.phase == "mech" else 0
	for w in Game.wing:
		if not (w is Wingman) and w.alive and w.phase == "mech":
			n += 1
	st["prop"] = maxf(float(st["prop"]) - HUMAN_KEEP * n, 0.0)
	return st


func _stock_str() -> String:
	var st := stock()
	return "mags %d, pintle loads %.1f, propellant %.0f" % [int(st["mags"]), float(st["shells"]), float(st["prop"])]


## THE ALLIES' TURN AT THE TRUCKS (convoy "allies": Allies group names; THE SEAWALL's A-10s, the Developer 2026-11-08: "let them
## reload at the frames"): one low on rounds (under ALLY_LOW of its load) walks or hovers to a spot beside the bays (too big for
## one), stands ALLY_LOAD_S while the crews feed it, takes ALLY_MAGS magazines' worth off the trucks and goes back to its post.
## One at a time; none once the trucks have no magazines left. Host.
const ALLY_LOW := 0.3
const ALLY_LOAD_S := 25.0
const ALLY_MAGS := 3  # (4 of the 1000-round ones)
const ALLY_GIVE_UP_S := 150.0
var ally_rs := {}  # unit id -> {gi, name, ph "go" | "load", t, spot, home}
## The A-10s' reloading stand beside the bays (the Developer 2026-11-08, its drum change "looks good put it in"): built with the frame
## (host and clients) when the convoy serves an A-10 group. An A-10 sent to rearm walks onto its spot and changes its drums there
## (Allies.mech_reload_at); the trucks restock the stand first (ALLY_MAGS off them); it's loaded once its drums are in, not by the clock.
var a10_rack: A10Rack = null
const A10_RL_BELOW := 0.95  # (at the stand: every rotary under this much of its load gets a new drum)


func _ally_spot() -> Vector3:
	return frame_at + Basis(Vector3.UP, frame_yaw) * Vector3(-(_bay_w() * bays.size() * 0.5 + 40.0), 0.0, 12.0)


static func _is_mech(u) -> bool:
	return u.def.has("mech") and u.walker is MechModel


## (with the frame) The stand, if the convoy serves an A-10: its A-10 on the old ally spot beside the bays, facing as a bay's TSF does.
func _a10_stand() -> void:
	if a10_rack != null or Game.allies == null:
		return
	var names: Array = cfg.get("convoy", {}).get("allies", [])
	var any := false
	for g in Game.allies.groups:
		if names.has(String(g["name"])):
			for u in g["units"]:
				any = any or u.def.has("mech")
	if not any:
		return
	var at := _ally_spot() - Basis(Vector3.UP, frame_yaw) * Vector3(0.0, 0.0, A10Rack.STAND_Z)
	at.y = Terrain.height(at.x, at.z)
	a10_rack = A10Rack.make(at, frame_yaw)
	add_child(a10_rack)


func _allies_tick() -> void:
	var names: Array = cfg["convoy"].get("allies", [])
	if names.is_empty() or Game.allies == null:
		return
	for gi in Game.allies.groups.size():
		var g: Dictionary = Game.allies.groups[gi]
		if not names.has(String(g["name"])):
			continue
		for u in g["units"]:
			var e = ally_rs.get(u.id)
			if not u.alive:
				ally_rs.erase(u.id)
				continue
			if e == null:
				if bool(cfg["convoy"].get("allies_stop", false)):
					continue  # (THE SEAWALL's breach: the A-10s hold what they've got, the Developer 2026-11-08: "they might ... just run out of ammo")
				if not ally_rs.is_empty() or int(stock()["mags"]) <= 0:
					continue
				var have := 0.0
				var full := 0.0
				var ws: Array = u.def.get("weapons", [])
				for w in mini(ws.size(), u.ammo.size()):
					have += float(u.ammo[w])
					full += float((ws[w] as Dictionary).get("ammo", 0)) * float(g.get("ammo_k", 1.0))
				if full <= 0.0 or have / full >= (0.99 if OS.get_cmdline_user_args().has("--ally-rs-test") else ALLY_LOW):  # (test: any of them goes)
					continue
				var spot := _ally_spot()
				if _is_mech(u) and a10_rack != null:
					spot = a10_rack.stand_spot()
				ally_rs[u.id] = {"gi": gi, "name": String(g["name"]), "ph": "go", "t": m.mission_t, "spot": spot, "home": u.mech_home}
				Game.allies.order(gi, "go", [spot.x, spot.z])
				if _log:
					LogBatch.out("RESUPPLY %.1f ally %s (rounds %.0f%%) to the trucks" % [m.mission_t, g["name"], 100.0 * have / full])
			elif e["ph"] == "go":
				if _flat2(u.pos, e["spot"]) < 25.0 and u.speed < 1.0:
					e["ph"] = "load"
					e["t"] = m.mission_t
					if _is_mech(u) and a10_rack != null:
						# (the A-10: the stand restocked off the trucks, then its drums changed by hand; loaded as they're in)
						var got := _draw("mags", ALLY_MAGS)
						e["a10"] = Game.allies.mech_reload_at(u, a10_rack, 1.01 if OS.get_cmdline_user_args().has("--ally-rs-test") else A10_RL_BELOW, got > 0.0)
						if not e["a10"]:
							_ally_back(u, e, "no drums for it at the stand")
			elif e.get("a10", false):
				if not A10Reload.busy(u.walker):
					_ally_back(u, e, "its drums changed at the stand")
				elif m.mission_t - float(e["t"]) > ALLY_GIVE_UP_S:
					_ally_back(u, e, "never got there")
			elif m.mission_t - float(e["t"]) >= ALLY_LOAD_S:
				var got := _draw("mags", ALLY_MAGS)
				if got > 0.0:
					Game.allies.rearm(String(e["name"]))
				_ally_back(u, e, "loaded (%d mags off the trucks)" % int(got))


func _ally_back(u, e: Dictionary, why: String) -> void:
	ally_rs.erase(u.id)
	var h: Vector3 = e["home"]
	Game.allies.order(int(e["gi"]), "go", [h.x, h.z])
	if _log:
		LogBatch.out("RESUPPLY %.1f ally %s back to (%.0f, %.0f): %s" % [m.mission_t, e["name"], h.x, h.z, why])


## Take up to `want` of a resource from the trucks still alive (the frame truck's first). Returns what it got.
func _draw(what: String, want: float) -> float:
	var got := 0.0
	for tk in trucks:
		if tk["lost"] or got >= want:
			continue
		var have := float(tk["stock"][what])
		var take := minf(have, want - got)
		tk["stock"][what] = (int(have - take) if what == "mags" else have - take)
		got += take
	return got


func _put_back(what: String, n: float) -> void:
	for tk in trucks:
		if not tk["lost"] and n > 0.0:
			tk["stock"][what] = (int(tk["stock"][what]) + int(n)) if what == "mags" else float(tk["stock"][what]) + n
			return


func _on_unit_destroyed(u) -> void:
	for tk in trucks:
		if tk["u"] == u and not tk["lost"]:
			tk["lost"] = true
			if _log:
				LogBatch.out("RESUPPLY %.1f the %s truck DESTROYED (state %s): its load is gone (%s)" % [m.mission_t, tk["kind"], cv_state, JSON.stringify(tk["stock"])])
			if not authority:
				return
			var any := false
			for t2 in trucks:
				any = any or not t2["lost"]
			if int(tk.get("bay", -1)) >= 0:
				var bb: Dictionary = bays[int(tk["bay"])]
				if int(bb["slot"]) >= 0:
					_bay_finish(bb, "its rig truck's gone")
				var anyb := false
				for i in bays.size():
					anyb = anyb or _bay_ok(i)
				if not anyb:
					_convoy_lost("every rig truck")
				else:
					_say(LINES["truck_lost"], true)
					_send({"k": "say", "say": LINES["truck_lost"], "urgent": true})
				return
			if (tk["kind"] == "frame" and cv_state in ["idle", "rolling", "deploying"]) or not any:
				_convoy_lost("the %s truck" % tk["kind"])
			else:
				_say(LINES["truck_lost"], true)
				_send({"k": "say", "say": LINES["truck_lost"], "urgent": true})


func _convoy_lost(why: String) -> void:
	if cv_state in ["lost", "gone"]:
		return
	var was := cv_state
	cv_state = "lost"
	for b in bays:
		if int(b["slot"]) >= 0:
			_bay_finish(b, "the convoy's lost")
	_ai_release_all()
	_escort_end("the convoy's lost")
	_drop_stale([LINES["escort"], LINES["convoy_1min"], LINES["convoy_hit"], LINES["truck_lost"]])
	for tk in trucks:
		if not tk["lost"] and tk["u"].alive and was != "open":
			var back := route.duplicate()
			back.reverse()
			Game.allies.drive(tk["u"], back, null, 30.0, 16.0)
	_say(LINES["convoy_lost"], true)
	_send({"k": "cv_state", "state": "lost", "say": LINES["convoy_lost"]})
	if _log:
		LogBatch.out("RESUPPLY %.1f the convoy is LOST (%s, it was %s)" % [m.mission_t, why, was])


func _convoy_tick(dt: float) -> void:
	_cv_t += dt
	match cv_state:
		"rolling":
			if not authority:
				return
			var ft = _truck("frame")
			if ft == null:
				return
			var u = ft["u"]
			var dleft := _route_left(u)
			if not _said_1min and dleft < float(cfg["convoy"].get("speed", 14.0)) * 60.0 and dleft > 350.0 and _cv_t > 20.0:  # (not once it's pulling in)
				_said_1min = true
				_say(LINES["convoy_1min"], false)
				_send({"k": "say", "say": LINES["convoy_1min"]})
			_ambush_tick(u)
			_escort_tick()
			var pk: Vector3 = ft["park"]
			if rigs:
				if _rigs_in(dt):
					_deploy()
			elif Vector2(u.pos.x - pk.x, u.pos.z - pk.z).length() < 16.0 and u.speed < 1.5:
				_deploy()
		"deploying":
			_frame_k = clampf(_cv_t / DEPLOY_S, 0.0, 1.0)
			if authority:
				_escort_tick()
			if authority and _cv_t >= DEPLOY_S:
				cv_state = "open"
				_cv_t = 0.0
				if _frames_talk():
					_say(LINES["frame_up"], true)
					_say(LINES["frame_sl"], false)
					_send({"k": "cv_state", "state": "open", "say": LINES["frame_up"], "say2": LINES["frame_sl"]})
				else:
					_send({"k": "cv_state", "state": "open"})
				if _log:
					LogBatch.out("RESUPPLY %.1f the frame is UP: %d bays, stock %s" % [m.mission_t, bays.size(), _stock_str()])
					_clearance()
		"open":
			_frame_k = 1.0
			if authority:
				_bays_tick(dt)
				_ai_tick(dt)
				_allies_tick()
				_escort_tick()
				var st := stock()
				var busy := false
				for b in bays:
					busy = busy or int(b["slot"]) >= 0
				if int(st["mags"]) <= 0 and float(st["shells"]) < 0.05 and float(st["prop"]) < 1.0 and not busy:
					_empty_t += dt
					if _empty_t > 8.0:
						if _frames_talk():
							_say(LINES["frame_empty"], false)
							_send({"k": "say", "say": LINES["frame_empty"]})
						convoy_pack()
				_frame_hit_tick()
		"packing":
			_frame_k = clampf(1.0 - _cv_t / PACK_S, 0.0, 1.0)
			if authority and _cv_t >= PACK_S:
				cv_state = "gone"
				for tk in trucks:
					if not tk["lost"] and tk["u"].alive:
						var back := route.duplicate()
						back.reverse()
						Game.allies.drive(tk["u"], back, null, 30.0, 14.0)
				_send({"k": "cv_state", "state": "gone"})
				if _log:
					LogBatch.out("RESUPPLY %.1f the convoy heads home" % m.mission_t)
		"gone":
			if authority and _cv_t > 60.0:
				for tk in trucks:
					if not tk["lost"] and tk["u"].alive and not tk.get("retired", false):
						Game.allies.retire(tk["u"])
						tk["retired"] = true
	_frame_visual(dt)


func _truck(kind: String) -> Variant:
	for tk in trucks:
		if tk["kind"] == kind and not tk["lost"]:
			return tk
	return null


func _route_left(u) -> float:
	var d := 0.0
	var wi := clampi(int(u.wi), 0, route.size() - 1)
	d += Vector2(route[wi].x - u.pos.x, route[wi].z - u.pos.z).length()
	for j in range(wi + 1, route.size()):
		d += Vector2(route[j].x - route[j - 1].x, route[j].z - route[j - 1].z).length()
	return d


const ESCORT_FRAME_R := 350.0  # m: BETA this close to the frame keep the escort there (deploying, open)
const ESCORT_FRAME_S := 45.0  # s more she may stay once it's in
## THE SEAWALL's lift pad: its frames are up from early on, a long way from the wall: "Frame's up! Rotate through it" 2 min in, "We're packing
## up" 12 min in, with the flight at the wall (the Developer's playtest 2026-11-06, "nonsense barks"): only while THE DIVERT has the flight there.
func _frames_talk() -> bool:
	return lift == null or all_on  # (2026-11-08: THE SEAWALL's trucks are at the wall now, no lift: they talk)


func _deploy() -> void:
	cv_state = "deploying"
	_cv_t = 0.0
	if _escort != null:
		_escort_until = maxf(_escort_until, m.mission_t + ESCORT_FRAME_S)  # (she stays while it unfolds, if they're about it: _escort_tick)
	_cam_place()
	_build_frame()
	if m.sfx != null:
		m.sfx.play("rs_truck_arrive", -2.0, 0.04, s._flat(m.player.pos, frame_at), 1.0, 160.0)
	_send({"k": "cv_frame", "x": frame_at.x, "z": frame_at.z, "yaw": frame_yaw})
	if _log:
		LogBatch.out("RESUPPLY %.1f the convoy is IN: the frame deploying at (%.0f, %.0f); trucks alive %s" % [m.mission_t, frame_at.x, frame_at.z,
			str(trucks.filter(func(t): return not t["lost"]).map(func(t): return t["kind"]))])


## A pack sent at the convoy on the road (the config's "ambush": {group, at (share of the road), ahead m, speed}).
func _ambush_tick(u) -> void:
	var am: Dictionary = cfg["convoy"].get("ambush", {})
	if _ambush_done or am.is_empty() or not (s.groups as Dictionary).has(String(am.get("group", ""))):
		return
	var share := 1.0 - _route_left(u) / maxf(_route_len(), 1.0)
	if share < float(am.get("at", 0.4)):
		return
	_ambush_done = true
	var fwd: Vector3 = (route[mini(int(u.wi) + 1, route.size() - 1)] - u.pos)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var at: Vector3 = u.pos + fwd * float(am.get("ahead", 260.0))
	s.points["rs_ambush"] = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	s._cue([m.mission_t, "wake", String(am["group"])])
	s._cue([m.mission_t, "advance", String(am["group"]), "rs_ambush", float(am.get("speed", 17.0)), 0.0])
	_ambush_hit_t = m.mission_t
	_say(LINES["convoy_hit"], true)
	_send({"k": "say", "say": LINES["convoy_hit"], "urgent": true})
	_escort_start()
	if _log:
		LogBatch.out("RESUPPLY %.1f AMBUSH: %s sent onto the road at (%.0f, %.0f), %.0f%% of the way in" % [m.mission_t, am["group"], at.x, at.z, share * 100.0])


## A BREAK-THROUGH (the Developer 2026-10-29: the hidden ambush behind the line "makes no sense"; the convoy's danger is
## the waves that get through): a hold wave reaching the line (WaveDirector._break_tick) goes on for the convoy, the trucks
## on the road or the frame up behind the line. CP's call and an escort as the old ambush (once in BREAK_CALL_S).
## Returns where it goes; INF with no convoy out there to go for.
const BREAK_CALL_S := 40.0


func break_through() -> Vector3:
	if not authority or cv_state in ["idle", "gone", "lost", "packing"]:
		return Vector3.INF
	var at := frame_at
	if cv_state == "rolling":
		var ft = _truck("frame")
		var t2 = ft if ft != null else _truck("ammo")
		if t2 == null:
			return Vector3.INF
		at = t2["u"].pos
	if at == Vector3.INF:
		return Vector3.INF
	if m.mission_t - _ambush_hit_t > BREAK_CALL_S:
		_ambush_hit_t = m.mission_t
		_say(LINES["convoy_breach"], true)
		_send({"k": "say", "say": LINES["convoy_breach"], "urgent": true})
		if _escort == null:
			_escort_start()
	return at


## The SL sends a wingman back to cover the trucks (its post rides the lead truck) until they're in.
func _escort_start() -> void:
	var pick = null
	for want in [3, 2]:
		for w in Game.wing:
			if pick == null and w is Wingman and w.alive and w.phase == "mech" and int(w.slot) == want and not _ai_bay.has(int(w.slot)) and not (not _team.is_empty() and w == _team.get("ai")):
				pick = w
	if pick == null:
		return
	_escort = pick
	_escort_post = pick.story_post
	_escort_until = m.mission_t + 60.0
	_say(LINES["escort"], true)
	_send({"k": "say", "say": LINES["escort"], "urgent": true})
	if _log:
		LogBatch.out("RESUPPLY %.1f %s sent back to cover the convoy" % [m.mission_t, pick.callsign])


func _escort_tick() -> void:
	if _escort == null:
		return
	if cv_state in ["deploying", "open"]:
		# (the convoy's in, the pack that chased it still coming: she stays at the frame while it unfolds and any BETA
		# are about it. She used to turn back as the trucks parked and the ambush ate the frame on its truck: LASERJAGD
		# report 2026-10-25 #9, the frame lost 14 s after it was up; the report's roll from the fall-back lost it
		# deploying 2 runs in 3)
		var coming: bool = m.mission_t - _ambush_hit_t < 45.0  # (a break-through still on its way to the frame: she waits for it)
		if not _escort.alive or m.mission_t > _escort_until or Game.swarm == null or (not coming and Scan.nearest(Game.swarm, frame_at, ESCORT_FRAME_R).is_empty()):
			_escort_end("the convoy's in" if _escort.alive and m.mission_t <= _escort_until else ("time" if _escort.alive else "it's down"))
			return
		var side := Basis(Vector3.UP, frame_yaw) * Vector3(0.0, 0.0, -40.0)
		_escort.story_post = Vector3(frame_at.x + side.x, Terrain.height(frame_at.x + side.x, frame_at.z + side.z), frame_at.z + side.z)
		return
	if not _escort.alive or m.mission_t > _escort_until or cv_state != "rolling":
		_escort_end("time" if _escort.alive else "it's down")
		return
	var ft = _truck("frame")
	var t2 = ft if ft != null else _truck("ammo")
	if t2 == null:
		_escort_end("no trucks")
		return
	var at: Vector3 = t2["u"].pos
	_escort.story_post = Vector3(at.x + 30.0, Terrain.height(at.x + 30.0, at.z), at.z)


## The story's line posts are off (or given up) under this wingman (Story._lp_forget): the post it was to go back to after the
## escort or the hunt team was one of them: it goes back into the fight instead, not to a line the flight has left (list item 24).
func post_gone(w) -> void:
	if w == _escort:
		_escort_post = Vector3.INF
	if not _team.is_empty() and w == _team.get("ai"):
		_team["post0"] = Vector3.INF


func _escort_end(why: String) -> void:
	if _escort == null:
		return
	if is_instance_valid(_escort):
		_escort.story_post = _escort_post
	if _log:
		LogBatch.out("RESUPPLY %.1f %s back from the convoy (%s)" % [m.mission_t, _escort.callsign if is_instance_valid(_escort) else "?", why])
	_escort = null


# --- the hunt team (the drop's "team": the guns hold for the "clear" group's Laser-class) ---
## CP orders the hold wave's Laser-class down (the guns are holding the supply rounds for them): an AI SL
## keeps the line and sends the player and one wingman ("Four, Two, take those Laser-class, we'll hold
## here!", a "pair" call: Radio.pair). The wingman's post rides the Laser-class (TEAM_POST m short of
## them, on the line's side) and they're its targets first (Wingman.hunt_nest); the player's marker and
## objective are the Laser-class (Story.set_detour). When they're dead (or the beat ends, or the player's
## down) the pair rejoins: the post back, the detour off, the SL's "Down on the line!".
## Not the whole wing: the SL and the rest stay on the line. Not with a human SL (it's their call), nor
## without a second machine to send (the order's CP's then, as before).
const TEAM_POST := 230.0
const TEAM_LOG_EVERY := 5.0
var _team := {}  # {group, ni, human, mate, ai (Wingman or null), post0, face0, beat, t, killed: {creature id: by}}
var _team_t := 0.0
var _team_log_t := 0.0


func _human_up(n: int) -> bool:
	if n == int(m.player.slot):
		return m.player.alive and m.player.phase == "mech"
	return Net.online() and Net.is_human(n) and m.remotes.has(n) and m.remotes[n].alive and m.remotes[n].visible


func _team_start(cg: String, dc: Dictionary) -> void:
	var tc = dc.get("team", null)
	if not (tc is Dictionary) or not authority or not _team.is_empty() or s == null or s.ss == null:
		return
	var why := ""
	var sl: Array = s.ss.sl()
	var human := -1
	for n in [4, 3, 2]:
		if human < 0 and n != int(sl[0]) and _human_up(n):
			human = n
	var mate = null
	var mate_slot := -1
	for want in [2, 3, 4]:
		for w in Game.wing:
			if mate == null and w is Wingman and w.alive and w.phase == "mech" and int(w.slot) == want and want != human and want != int(sl[0]) \
					and not _ai_bay.has(want) and w != _escort:
				mate = w
	if mate != null:
		mate_slot = int(mate.slot)
	else:
		for n in [4, 3, 2]:
			if mate_slot < 0 and n != human and n != int(sl[0]) and _human_up(n):
				mate_slot = n
	if int(sl[0]) != 1 or not bool(sl[1]):
		why = "the SL isn't an AI 01 (slot %d, %s): the call is theirs" % [int(sl[0]), "AI" if bool(sl[1]) else "human"]
	elif human < 0:
		why = "no pilot to send"
	elif mate_slot < 0:
		why = "no second machine to send with them"
	if why != "":
		if _log:
			LogBatch.out("RESUPPLY %.1f TEAM not sent: %s" % [m.mission_t, why])
		return
	_team = {"group": cg, "ni": int(s.groups[cg]), "human": human, "mate": mate_slot, "ai": mate, "beat": String(s.beat.get("id", "")),
		"t": m.mission_t, "killed": {}, "line": String(tc.get("call", "st_rs_01_team")), "back": String(tc.get("back", "st_sj_01_hold"))}
	for c in m.swarm.lasers:
		if not Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == int(_team["ni"]):
			_team["killed"][int(c["id"])] = -1  # (down before the team was sent: not theirs)
	if mate != null:
		_team["post0"] = mate.story_post
		_team["face0"] = mate.story_face
		mate.hunt_nest = int(_team["ni"])
	_team_t = 0.0
	_team_log_t = 0.0
	_team_tick(0.0)
	_team_local(true, cg, human, mate_slot)
	_say(String(_team["line"]), true)
	_send({"k": "team", "on": true, "g": cg, "h": human, "w": mate_slot, "say": String(_team["line"]), "urgent": true})
	if _log:
		LogBatch.out("RESUPPLY %.1f TEAM SENT: the SL holds the line, slot %02d (%s) and slot %02d (%s) after %s's Laser-class (%d up)" % [m.mission_t, human,
			"human", mate_slot, "AI" if mate != null else "human", cg, int(m.lasers.nest_state(int(_team["ni"]))[0])])


## Every machine: the radio's pair (who the call names) and, for a pilot in the team, the detour.
func _team_local(on: bool, cg: String, human: int, mate_slot: int) -> void:
	if on and Game.radio != null:
		Game.radio.pair = [human, mate_slot]
	var me := int(m.player.slot)
	if me != human and me != mate_slot:
		return
	if not on:
		s.set_detour({})
		return
	var other := mate_slot if me == human else human
	var fl: String = Game.radio.flight_label() if Game.radio != null else "TAKA"
	s.set_detour({"waypoint": "lasers:" + cg, "marker": "near", "marker_r": 220.0, "marker_label": "LASER-CLASS",
		"objective": "TAKE DOWN THE LASER-CLASS - THE GUNS ARE HOLDING", "key": "WITH %s-%d - THE FLIGHT HOLDS THE LINE" % [fl, other], "note": ""})


func _team_tick(dt: float) -> void:
	if _team.is_empty():
		return
	_team_t -= dt
	var ni := int(_team["ni"])
	var up := int(m.lasers.nest_state(ni)[0]) if m.lasers != null else 0
	for c in m.swarm.lasers:
		if not Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni and not (_team["killed"] as Dictionary).has(int(c["id"])):
			_team["killed"][int(c["id"])] = int(c.get("by", 0))
			if _log:
				LogBatch.out("RESUPPLY %.1f TEAM a Laser-class down (by slot %02d), %d left" % [m.mission_t, int(c.get("by", 0)), up])
	var why := ""
	if up == 0:
		why = "the Laser-class are dead"
	elif String(s.beat.get("id", "")) != String(_team["beat"]):
		why = "the beat's over (%s)" % s.beat.get("id", "")
	elif not _human_up(int(_team["human"])) and not _human_up(int(_team["mate"])) and (_team["ai"] == null or not _team["ai"].alive):
		why = "nobody left in it"
	elif not _human_up(int(_team["human"])) and _team["ai"] != null and not Net.online():
		why = "the player's down"
	if why != "":
		_team_end(why, up == 0)
		return
	var ai = _team["ai"]
	if ai != null and is_instance_valid(ai) and ai.alive and _team_t <= 0.0:
		_team_t = 1.0
		# The post: TAKE_POST m short of the Laser-class nearest it, on the line's side (where it came from).
		var lz := Vector3.INF
		var bd := INF
		for c in m.swarm.lasers:
			if Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
				var cp: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else (m.swarm.blobs[Swarm.bblob(c)]["pos"] as Vector3) + Swarm.boff(c)
				var d: float = s._flat(cp, ai.pos)
				if d < bd:
					bd = d
					lz = cp
		if lz != Vector3.INF:
			var back := Vector3(s.lead.pos.x - lz.x, 0, s.lead.pos.z - lz.z)
			back = back.normalized() if back.length() > 1.0 else Vector3.BACK
			var post := lz + back * TEAM_POST
			ai.story_post = Vector3(post.x, Terrain.height(post.x, post.z), post.z)
			ai.story_face = atan2(back.x, back.z)  # (facing the Laser-class: its forward is -back)
	_team_log_t -= dt
	if _log and _team_log_t <= 0.0:
		_team_log_t = TEAM_LOG_EVERY
		var tgt := "-"
		var d_ai := -1.0
		if ai != null and is_instance_valid(ai) and ai.alive:
			tgt = String(Swarm.bkind_or(ai._target, "-")) if not ai._target.is_empty() else "-"
			if not ai._target.is_empty() and String(Swarm.bkind_or(ai._target, "")) == "laser":
				tgt += " %.0f m" % Swarm.bpos(ai._target).distance_to(ai.pos)
			d_ai = s._flat(ai.pos, s._laser_herd_point(ni))
		var hp: Vector3 = m.player.pos if int(_team["human"]) == int(m.player.slot) else (m.remotes[int(_team["human"])].pos if m.remotes.has(int(_team["human"])) else Vector3.ZERO)
		LogBatch.out("RESUPPLY %.1f TEAM hunting %s: %d Laser-class up; slot %02d %.0f m from them; slot %02d%s %s m from them, post %.0f m off, target %s; the SL %.0f m from the hold" % [m.mission_t,
			_team["group"], up, int(_team["human"]), s._flat(hp, s._laser_herd_point(ni)), int(_team["mate"]), " (AI)" if ai != null else "",
			("%.0f" % d_ai) if d_ai >= 0.0 else "-", s._flat(ai.pos, ai.story_post) if ai != null and is_instance_valid(ai) and ai.story_post != Vector3.INF else -1.0, tgt,
			s._flat(s.lead.pos, s._lead_to)])


## (log) The drop's "clear" group's Laser-class as they die, and who killed them (0: not a pilot: the
## line, the guns): whether the guns will have anything to hold for.
var _clear_dead := {}
var _clear_hp := 0.0
func _clear_watch() -> void:
	if m.swarm == null or fmod(m.mission_t, 1.0) > 0.05:
		return
	var cg := String(cfg.get("drop", {}).get("clear", ""))
	if cg == "" or not (s.groups as Dictionary).has(cg):
		return
	var ni := int(s.groups[cg])
	if _clear_hp > 0.0:
		for c in m.swarm.lasers:
			if Swarm.balive(c) and not c.has("_hp_k") and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
				c["_hp_k"] = true
				Swarm.set_bhp(c, float(Swarm.bhp(c)) * _clear_hp)
				LogBatch.out("RESUPPLY TEST %s's Laser-class x%.0f hp (--rs-clear-hp)" % [cg, _clear_hp])
	if not _log:
		return
	for c in m.swarm.lasers:
		if not Swarm.balive(c) and not _clear_dead.has(int(c["id"])) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni:
			_clear_dead[int(c["id"])] = true
			var cp: Vector3 = Swarm.bpos(c)
			LogBatch.out("RESUPPLY %.1f %s's Laser-class down by slot %02d at (%.0f, %.0f), %.0f m from the lead%s" % [m.mission_t, cg, int(c.get("by", 0)), cp.x, cp.z, s._flat(cp, s.lead.pos),
				" (the team's)" if not _team.is_empty() else ""])


func _team_end(why: String, killed: bool) -> void:
	var ai = _team.get("ai")
	if ai != null and is_instance_valid(ai):
		ai.story_post = _team.get("post0", Vector3.INF)
		ai.story_face = float(_team.get("face0", 0.0))
		ai.hunt_nest = -1
	var by := {}
	for k in _team["killed"]:
		var n := int(_team["killed"][k])
		if n >= 0:
			by[n] = int(by.get(n, 0)) + 1
	if _log:
		LogBatch.out("RESUPPLY %.1f TEAM over: %s after %.0f s; Laser-class killed by slot %s; the pair rejoins the line" % [m.mission_t, why, m.mission_t - float(_team["t"]),
			JSON.stringify(by)])
	var say := ""
	var sl: Array = s.ss.sl() if s.ss != null else [-1, false]
	if killed and int(sl[0]) == 1 and bool(sl[1]):
		say = String(_team["back"])  # ("Down on the line! Nothing gets through!": back on it)
	_team_local(false, String(_team["group"]), int(_team["human"]), int(_team["mate"]))
	if say != "":
		s._queue_line(say, 1.5, false)  # (after CP's "Guns free!")
	_send({"k": "team", "on": false, "g": String(_team["group"]), "h": int(_team["human"]), "w": int(_team["mate"]), "say2": say})
	_team = {}


func _frame_hit_tick() -> void:
	if Game.swarm == null or m.mission_t - _hit_say_t < 45.0:
		return
	if fmod(m.mission_t, 2.0) > 0.05:
		return
	if not Scan.nearest(Game.swarm, frame_at, 160.0).is_empty():
		_hit_say_t = m.mission_t
		_say(LINES["frame_hit"], true)
		_send({"k": "say", "say": LINES["frame_hit"], "urgent": true})


# --- the bays ---

## The bays' spacing: the frame's, or the G-05's wider one.
func _bay_w() -> float:
	return G05_BAY_W if rigs and _g05_on() else Meshes.BAY_W


## The gap between two boxes on the ground (centre, yaw, half x and z each): under 0 they overlap.
static func _box_gap(c1: Vector2, y1: float, h1: Vector2, c2: Vector2, y2: float, h2: Vector2) -> float:
	var ax := [Vector2(cos(y1), -sin(y1)), Vector2(sin(y1), cos(y1)), Vector2(cos(y2), -sin(y2)), Vector2(sin(y2), cos(y2))]
	var best := -INF
	for a: Vector2 in ax:
		var r1 := absf(a.dot(ax[0])) * h1.x + absf(a.dot(ax[1])) * h1.y
		var r2 := absf(a.dot(ax[2])) * h2.x + absf(a.dot(ax[3])) * h2.y
		best = maxf(best, absf(a.dot(c2 - c1)) - r1 - r2)
	return best


## ROOM TO DEPLOY: the tightest gap between any two of the convoy's parked trucks' ground, logged (a warning under CLEAR_MIN).
func _clearance() -> void:
	var boxes: Array = []
	for tk in trucks:
		if tk["lost"] or not tk["u"].alive:
			continue
		var u = tk["u"]
		var g05: bool = tk.has("rig") and (tk["rig"] as Dictionary).has("g05")
		var fwd := Vector2(-sin(u.yaw), -cos(u.yaw))
		var c := Vector2(u.pos.x, u.pos.z) - fwd * (G05_MID_Z if g05 else 0.0)
		boxes.append([c, u.yaw, G05_HALF if g05 else TRUCK_HALF, "%s%s" % [tk["kind"], (" bay %d" % (int(tk["bay"]) + 1)) if int(tk.get("bay", -1)) >= 0 else ""]])
	var tight := INF
	var who := ""
	var under: Array = []
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var g := _box_gap(boxes[i][0], boxes[i][1], boxes[i][2], boxes[j][0], boxes[j][1], boxes[j][2])
			if g < tight:
				tight = g
				who = "%s / %s" % [boxes[i][3], boxes[j][3]]
			if g < CLEAR_MIN:
				under.append("%s / %s %.2f m" % [boxes[i][3], boxes[j][3], g])
	if boxes.size() > 1:
		LogBatch.out("RESUPPLY %.1f CLEARANCE: %d trucks parked, the tightest %.2f m (%s)%s" % [m.mission_t, boxes.size(), tight, who,
			(" - UNDER %.1f m: %s" % [CLEAR_MIN, ", ".join(under)]) if not under.is_empty() else ""])


func bay_point(i: int) -> Vector3:
	var w := _bay_w() * bays.size()
	var lx := -w * 0.5 + (i + 0.5) * _bay_w()
	var q := frame_at + Basis(Vector3.UP, frame_yaw) * Vector3(lx, 0, -1.0)
	q.y = Terrain.height(q.x, q.z)
	return q


## Everyone who could stand in a bay: [slot, pos, vel, agl, ok (alive, in the machine), who].
func _pilots() -> Array:
	var out: Array = []
	var p = m.player
	out.append([int(p.slot), p.pos, p.vel, p.agl, p.alive and p.phase == "mech" and not p.downed, p])
	for w in Game.wing:
		out.append([int(w.slot), w.pos, w.vel, w.agl, w.alive and w.phase == "mech" and not w.downed, w])
	return out


## Standing on its feet: what rearming, refuelling and taking gear need. A hover in jump mode sits at PilotMech.HOVER_HEIGHT
## (4 m), under the old "agl < 5" test (a player 2026-12-23: rearmed floating). w: a PilotMech or a RemotePilot (its owner's
## own "grounded", on the wire), or a Wingman (none: down on the ground, not in NOE). A machine with both legs gone can't
## stand: low and slow serves it, as before.
const FEET_AGL := 1.0  # m: a step or a bump that leaves "grounded" for a moment
static func on_feet(w) -> bool:
	var g = w.get("grounded")
	if not bool(w.noe) and ((g != null and bool(g)) or float(w.agl) < FEET_AGL):
		return true
	return float(w.agl) < 5.0 and _no_legs(w)


static func _no_legs(w) -> bool:
	if w is PilotMech:
		return w.legless()
	if w is Wingman:
		return w._legless()
	var legs := (1 << PilotMech.PART_BITS.find("l_leg")) | (1 << PilotMech.PART_BITS.find("r_leg"))
	return (int(w.model.broken) & legs) == legs


func _still(pp: Array) -> bool:
	return bool(pp[4]) and on_feet(pp[5]) and Vector2(pp[2].x, pp[2].z).length() < STILL + (2.5 if pp[5] is Wingman else 0.0)


## The propellant this machine can still take on, % of a whole tank: up to what its tanks hold, a lost leg's gone with it
## (PilotMech.cap_of: 65 with one off, 30 with both). Measured to 100 the hose ran its full time into tanks already full,
## "PROP +70%" on the panel and the gauge where it was, the fuel truck's stock gone with it, and a legless wingman back in
## the bay for ever (a player 2026-12-14: "being refuelled during the beach mission but didnt actually receive propellent").
static func _tank_room(w) -> float:
	return maxf(PilotMech.cap_of(w.parts) - float(w.propellant), 0.0)


## What a pilot is missing: {mags, shells (share of a pintle load), prop}.
func need_of(slot: int) -> Dictionary:
	if slot == int(m.player.slot):
		return local_need()
	for w in Game.wing:
		if int(w.slot) == slot and w is Wingman:
			var mm := 0
			for i in 2:
				if w.rifle_out(i):
					continue  # (the Type-92's hand, or a gun it let go: no gun to feed)
				mm += maxi(w.spare_cap(i) - int(w.spare_mags[i]), 0) + (1 if int(w.ammo["rifle"][i]) <= 0 else 0)
			var cn: Array = w.ammo.get("cannon", [80, 80])
			var cap := float(w.pylon_full(0) + w.pylon_full(1))  # (the loadout's pylon guns: the 57 mm's 120, the 87-P's 4000, none)
			var ms := (cap - float(cn[0]) - float(cn[1])) / cap if cap > 0.0 else 0.0
			return {"mags": mm, "shells": clampf(ms, 0.0, 1.0), "prop": _tank_room(w)}
	var r: Dictionary = reports.get(slot, {})
	return {"mags": int(r.get("mm", 2)), "top": bool(r.get("top", false)), "shells": float(r.get("ms", 0.3)), "prop": maxf(float(r.get("cap", 100.0)) - float(r.get("prop", 70.0)), 0.0)}


## The local pilot's own: missing magazines on the arm guns (loaded + racked), the pintles' missing
## share, the tank's missing %.
func local_need() -> Dictionary:
	var mm := 0
	var top := false
	var miss := 0.0
	var full := 0.0
	if m.weapons != null:
		for g0 in m.weapons.guns.get("arms", []):
			var g: Dictionary = m.weapons.main_barrel(g0)  # (the 36 mm, whichever barrel is in use)
			if g.has("mag"):
				var cap := int(g.get("ammo", 0)) / maxi(int(g["mag"]), 1)
				var have := int(g.get("spare", 0)) + (1 if int(g.get("left", 0)) > 0 or float(g.get("reload", 0.0)) > 0.0 else 0)
				mm += maxi(cap - have, 0)
		if mm == 0 and (m.weapons.alt_short() or (m.weapons.pauldron != null and m.weapons.pauldron.short()) or (m.weapons.aux != null and m.weapons.aux.short())):
			top = true
			mm = 1  # (the 120 mm's top magazines want filling, or a pauldron rack's missiles (list item 32): a stop for that alone)
		for g0 in m.weapons.guns.get("pintles", []):
			var g: Dictionary = m.weapons.main_barrel(g0)
			if not g.get("melee", false) and int(g.get("ammo", 0)) > 0:
				miss += maxf(float(int(g["ammo"]) - _pylon_rounds(g)), 0.0)  # (its spare magazines too: the F-4's and the newer machines' pylon guns read two thirds empty, full)
				full += float(g["ammo"])
	return {"mags": mm, "top": top, "shells": miss / maxf(full, 1.0), "prop": _tank_room(m.player)}


## The 36 mm magazines a pilot's missing, a stop for the 120 mm alone ("top") not counted. One is 2,000 rounds, a quarter of two
## guns' load: low enough to send a pilot for more (it was two of the 1000-round ones).
static func mags36(nd: Dictionary) -> int:
	return 0 if bool(nd.get("top", false)) else int(nd["mags"])


## Is there something on the trucks this pilot could take?
func _can_load(nd: Dictionary, st: Dictionary) -> bool:
	return (int(nd["mags"]) > 0 and int(st["mags"]) > 0) or (float(nd["shells"]) >= 0.08 and float(st["shells"]) > 0.05) or (float(nd["prop"]) >= 8.0 and float(st["prop"]) > 1.0)


## Does this pilot really need a bay (THE DIVERT's tally)? A few rounds or a little of the tank burned getting here is no reason to queue.
func _wants_bay(nd: Dictionary, st: Dictionary) -> bool:
	return (mags36(nd) >= 1 and int(st["mags"]) > 0) or (float(nd["shells"]) >= 0.25 and float(st["shells"]) > 0.05) or (float(nd["prop"]) >= 25.0 and float(st["prop"]) > 1.0)


## Something in this canister / fuel tank's load this pilot's missing (a wingman walks to it, and stays till it's not so).
func _wants_from(nd: Dictionary, ld: Dictionary) -> bool:
	if ld.is_empty():
		return false
	return (int(nd["mags"]) > 0 and int(ld.get("mags", 0)) > 0) or (float(nd["shells"]) >= 0.08 and float(ld.get("shells", 0.0)) > 0.05) 			or (float(nd["prop"]) >= 8.0 and float(ld.get("prop", 0.0)) > 1.0)


func _needs(n: Dictionary) -> bool:
	return int(n["mags"]) >= 1 or float(n["shells"]) >= 0.08 or float(n["prop"]) >= 8.0


func _bays_tick(dt: float) -> void:
	if _bay_test and m.player.alive and not bays.is_empty():  # (tests: --rs-bay-test: the player held in the first bay)
		var bp := bay_point(0)
		m.player.pos = Vector3(bp.x, Terrain.height(bp.x, bp.z), bp.z)
		m.player.vel = Vector3.ZERO
	var pil := _pilots()
	var busy := {}
	for b in bays:
		if int(b["slot"]) >= 0:
			busy[int(b["slot"])] = true
	var changed := false
	for i in bays.size():
		var b: Dictionary = bays[i]
		var at := bay_point(i)
		# (a pilot who finished here goes off cool-down once it's walked out)
		for sl in (b["cool"] as Dictionary).keys():
			for pp in pil:
				if int(pp[0]) == int(sl) and s._flat(pp[1], at) > BAY_OUT + 4.0:
					(b["cool"] as Dictionary).erase(sl)
		if int(b["slot"]) < 0 and not _bay_ok(i):
			continue
		if int(b["slot"]) < 0:
			if int(b["ph"]) == 5:
				b["t"] = float(b["t"]) + dt
				if float(b["t"]) >= T_RELEASE:
					b["ph"] = 0
					changed = true
				continue
			var st := stock()
			var ast := ai_stock()
			for pp in pil:
				var sl := int(pp[0])
				if busy.has(sl) or (b["cool"] as Dictionary).has(sl) or s._flat(pp[1], at) > BAY_R or not _still(pp):
					continue
				if _ai_bay.has(sl) and int(_ai_bay[sl]["bay"]) != i:
					continue  # (a wingman on her way to her own bay isn't clamped in the ones she passes: in and out of each, BEACHHEAD's FOB 2026-11-06)
				var nd := need_of(sl)
				if not _can_load(nd, ast if pp[5] is Wingman else st):
					if all_on and not all_done.has(sl):
						all_done[sl] = true  # (THE DIVERT: in a bay with nothing it can take: done)
						if _ai_bay.has(sl):
							_ai_release(sl, "nothing it needs")
					elif _ai_bay.has(sl):
						# (the stock it came for gone to its mates on the way: it stood in its bay with nothing to take till the claim ran out,
						# list item 24; back to the fight now)
						_ai_release(sl, "nothing left it needs")
						_ai_again[sl] = m.mission_t + AI_AGAIN
					continue
				b["slot"] = sl
				b["ph"] = 1
				b["t"] = 0.0
				b["got"] = {"mags": 0, "shells": 0.0, "prop": 0.0}
				b["acc"] = 0.0
				b["before"] = _supply_str(sl)
				busy[sl] = true
				changed = true
				_bay_sound(i, "rs_servo")
				if _log:
					LogBatch.out("RESUPPLY %.1f bay %d: slot %d in (needs mags %d, pintle %.0f%%, propellant %.0f) - before: %s" % [m.mission_t, i + 1, sl,
						int(nd["mags"]), float(nd["shells"]) * 100.0, float(nd["prop"]), b["before"]])
				break
			continue
		# Occupied: still there?
		var sl2 := int(b["slot"])
		var here := false
		for pp in pil:
			if int(pp[0]) == sl2:
				here = bool(pp[4]) and s._flat(pp[1], at) < BAY_OUT and on_feet(pp[5]) and Vector2(pp[2].x, pp[2].z).length() < STILL + 4.0
		if not here:
			_bay_finish(b, "left the bay")
			if pil.any(func(pp): return int(pp[0]) == sl2 and not on_feet(pp[5])):
				(b["cool"] as Dictionary).erase(sl2)  # (off its feet, not out of the bay: landed again, it's served)
			changed = true
			continue
		b["t"] = float(b["t"]) + dt
		match int(b["ph"]):
			1:
				if lift != null and not lift.lift_down():
					b["t"] = 0.0  # (riding down: the arms wait for the hangar)
				elif float(b["t"]) >= T_CLAMP:
					var nd := need_of(sl2)
					if pil.any(func(pp): return int(pp[0]) == sl2 and pp[5] is Wingman):
						nd["prop"] = minf(float(nd["prop"]), float(ai_stock()["prop"]))
					var pl := {"mags": int(_draw("mags", float(nd["mags"]))), "shells": _draw("shells", float(nd["shells"])), "prop": _draw("prop", float(nd["prop"]))}
					b["plan"] = pl
					_bay_next(b, i, 2)
					changed = true
					_bay_sound(i, "rs_clamp")
			2:
				if int(b["got"]["mags"]) >= int(b["plan"]["mags"]):
					_bay_next(b, i, 3)
					changed = true
				elif float(b["t"]) >= T_MAG:
					b["t"] = 0.0
					b["got"]["mags"] = int(b["got"]["mags"]) + 1
					_give(sl2, 1, 0.0, 0.0, "frame")
					_bay_sound(i, "rs_mag_feed")
					changed = true
			3:
				if float(b["plan"]["shells"]) <= 0.0:
					_bay_next(b, i, 4)
					changed = true
				elif float(b["t"]) >= T_SHELLS:
					b["got"]["shells"] = float(b["plan"]["shells"])
					_give(sl2, 0, float(b["plan"]["shells"]), 0.0, "frame")
					_bay_sound(i, "rs_mag_feed")
					_bay_next(b, i, 4)
					changed = true
			4:
				var want := float(b["plan"]["prop"])
				var add := minf(PROP_RATE * dt, want - float(b["got"]["prop"]))
				b["got"]["prop"] = float(b["got"]["prop"]) + add
				b["acc"] = float(b["acc"]) + add
				if float(b["acc"]) >= 6.0 or float(b["got"]["prop"]) >= want - 0.01:
					_give(sl2, 0, 0.0, float(b["acc"]), "frame")
					b["acc"] = 0.0
				if float(b["got"]["prop"]) >= want - 0.01:
					_bay_finish(b, "done")
					changed = true
	_bays_send_t -= dt
	if changed or (_bays_send_t <= 0.0 and Net.online()):
		_bays_send_t = 0.5
		_send_bays()


func _bay_next(b: Dictionary, i: int, ph: int) -> void:
	b["ph"] = ph
	b["t"] = 0.0
	if ph == 4 and float(b["plan"]["prop"]) > 0.0:
		_bay_sound(i, "rs_servo")


## A bay's sequence ends (done, or the pilot left): what wasn't loaded goes back to the trucks.
func _bay_finish(b: Dictionary, why: String) -> void:
	var sl := int(b["slot"])
	if sl < 0:
		return
	if float(b["acc"]) > 0.0:
		_give(sl, 0, 0.0, float(b["acc"]), "frame")
		b["acc"] = 0.0
	var pl: Dictionary = b.get("plan", {})
	if not pl.is_empty():
		_put_back("mags", float(int(pl["mags"]) - int(b["got"]["mags"])))
		_put_back("shells", float(pl["shells"]) - float(b["got"]["shells"]))
		_put_back("prop", float(pl["prop"]) - float(b["got"]["prop"]))
	if _log:
		LogBatch.out("RESUPPLY %.1f bay %d: slot %d out (%s) after %s: loaded mags %d, pintle %.0f%%, propellant %.0f - before: %s - after: %s - stock left %s" % [m.mission_t,
			bays.find(b) + 1, sl, why, PH_NAME[int(b["ph"])], int(b["got"]["mags"]), float(b["got"]["shells"]) * 100.0, float(b["got"]["prop"]),
			String(b.get("before", "-")), _supply_str(sl), _stock_str()])
	if why == "done":
		_reloaded_line(sl)
	if all_on:
		all_done[sl] = true  # (THE DIVERT: through a bay since the order, done or walked out: the until's)
	(b["cool"] as Dictionary)[sl] = true
	b["slot"] = -1
	b["ph"] = 5
	b["t"] = 0.0
	b["plan"] = {}
	_bay_sound(bays.find(b), "rs_servo")
	if _ai_bay.has(sl):
		if why == "done" and lift != null and not lift.lift_up():
			(_ai_bay[sl] as Dictionary)["ride"] = true  # (down in the hangar: it rides back up first, _ai_tick lets it go)
		else:
			_ai_release(sl, why)
			if why == "left the bay":
				_ai_again[sl] = m.mission_t + AI_AGAIN  # (driven or thrown out of it: not straight back in, in and out for ever, NDIV-4V)
	_send_bays()


const PH_NAME := ["IDLE", "CLAMP", "MAGAZINES", "PINTLE ROUNDS", "PROPELLANT", "RELEASE"]


func _reloaded_line(sl: int) -> void:
	if sl == 2 or sl == 3:
		for w in Game.wing:
			if w is Wingman and int(w.slot) == sl:
				var id: String = LINES["reloaded_0%d" % sl]
				_say(id, false)
				_send({"k": "say", "say": id})
	if _bays_done_lines < 1 and sl == int(m.player.slot):
		_bays_done_lines += 1
		_say(LINES["frame_next"], false)
		_send({"k": "say", "say": LINES["frame_next"]})


var _bays_done_lines := 0


func _send_bays() -> void:
	if not Net.online():
		return
	var bl: Array = []
	for b in bays:
		var pl: Dictionary = b.get("plan", {})
		bl.append([int(b["slot"]), int(b["ph"]), snappedf(float(b["t"]), 0.01), int(pl.get("mags", 0)), int(b["got"]["mags"]),
			snappedf(float(pl.get("shells", 0.0)), 0.01), snappedf(float(pl.get("prop", 0.0)), 0.1), snappedf(float(b["got"]["prop"]), 0.1)])
	var st := stock()
	_send({"k": "bays", "b": bl, "st": [int(st["mags"]), snappedf(float(st["shells"]), 0.01), snappedf(float(st["prop"]), 0.1)]})


## AI wingmen that need it take a free bay when nothing's on them (their post moved there and back).
var _ai_t := 0.0


func _ai_tick(dt: float) -> void:
	_ai_t -= dt
	if _ai_t > 0.0:
		return
	_ai_t = 1.0
	for sl in _ai_bay.keys():
		var e: Dictionary = _ai_bay[sl]
		var w = e["w"]
		if e.get("ride", false) and lift != null and lift.lift_up():
			_ai_release(sl, "done, up from the hangar")
		elif not is_instance_valid(w) or not w.alive or m.mission_t - float(e["t"]) > _ai_allow(e):  # (a lift: the ride down and up on top; "trip": the flight there)
			_ai_release(sl, "timeout" if is_instance_valid(w) and w.alive else "it's down")
			_ai_again[sl] = m.mission_t + AI_AGAIN
		elif w is Wingman and w.going_home:
			_ai_release(sl, "out for home")  # (it never comes to the bay: the flight's one place in the rotation, "ai_max_flight", is its mates')
		elif not FlightNav.Rearm.is_out(w, "frame") and not e.get("ride", false) and int(bays[int(e["bay"])]["slot"]) != int(sl):
			# (WAITING ON NOTHING, list item 24: called off the trip by something else (the BETA on the supply: FlightNav.Rearm's safety
			# net; a rally round a salvo), it held its bay and its flight's one place in the rotation till the claim ran out)
			_ai_release(sl, "called off the trip")
			_ai_again[sl] = m.mission_t + AI_AGAIN
		elif int(bays[int(e["bay"])]["slot"]) < 0 and not _bay_ok(int(e["bay"])):
			_ai_release(sl, "its bay's gone")  # (its rig truck lost on the way: it stood at a bay that would never take it, the claim's time out; another now)
	if s != null and String(s.beat.get("stage", "")) == "rtb":
		# (going home: the flight's AI out of the bays and none sent to one. THE SEAWALL 2026-12-05, the Developer's "taka 1 is
		# dead": Taka-1, the RTB's lead, had a claim out at the wall's bays when the beat turned, timed out and took a bay again,
		# and stood at the wall 2.7 km off the route home till a Fort-class's stinger got her: FAIRDEATH "a route bug")
		for sl in _ai_bay.keys():
			var wr = _ai_bay[sl]["w"]
			if is_instance_valid(wr) and not OtherWing.owns(int(wr.slot)):
				var old: Vector3 = (FlightNav.Rearm.out.get(wr, {}) as Dictionary).get("post", Vector3.INF)
				_ai_release(sl, "going home")
				if old != Vector3.INF and wr.story_post == old:
					wr.story_post = Vector3.INF  # (not back to her post on the wall: the line's posts went off without her, she was rearming)
		return
	var st := ai_stock()
	if int(st["mags"]) <= 0 and float(st["prop"]) < 1.0 and float(st["shells"]) < 0.05:
		return
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or w.phase != "mech" or w.going_home or _ai_bay.has(int(w.slot)) or m.mission_t < float(_ai_again.get(int(w.slot), -1.0)) or w == _escort or (not _team.is_empty() and w == _team.get("ai")) or (OtherWing.owns(w.slot) and not bool(cfg["convoy"].get("other_wing", false))):  # (THE OTHER FLIGHT: not the flight's frame; THE SEAWALL's lift pad serves both flights: "other_wing")
			continue
		# (the Developer's LASERJAGD notes 2026-10-21 #12, "i don't think wingmates can reload at the frame": a wingman
		# with 194 / 192 in the rifles, two spares each and its 57s down to 42 / 41 of 120 never went: ammo_frac counts
		# the racked magazines and not the 57 mm pylon guns at all; the pylon load's missing share counts now, and one
		# nearly dry falls back to rearm even with BETA about, the frame's crew being right there to feed it)
		var nd := need_of(int(w.slot))
		var dry: bool = w.ammo_frac() < AI_DRY or float(nd["shells"]) >= 0.85 or w.propellant < AI_DRY * 100.0
		if all_on and OtherWing.owns(w.slot):
			continue  # (THE DIVERT: the other flight's holding the wall, the bays and the lift are the flight's: 2026-11-05 audit)
		var ordered := all_on  # (THE DIVERT: the whole flight through the bays, whatever it needs)
		if ordered and (all_done.has(int(w.slot)) or w.pos.distance_to(frame_at) > ALL_NEAR or not _wants_bay(nd, st)):
			continue  # (done; or still on the way in with the lead: a bay only once she's at the pad, FlightNav.Rearm's timeout is a walk's; or no real need of one)
		dry = dry or ordered
		if not ordered and w.ammo_frac() >= AI_NEED_AMMO and w.propellant >= AI_NEED_PROP and float(nd["shells"]) < AI_NEED_SHELLS:
			continue
		if not ordered and not ((int(nd["mags"]) > 0 and int(st["mags"]) > 0) or (float(nd["shells"]) >= 0.08 and float(st["shells"]) > 0.05) or (float(nd["prop"]) >= 8.0 and float(st["prop"]) > 1.0)):
			continue  # (nothing on the trucks it needs)
		if int(cfg["convoy"].get("ai_max_flight", 0)) > 0 and not ordered:
			# (THE ROTATION, THE SEAWALL's trucks at the wall 2026-11-08: one of each flight off the walkway at a time, never the
			# whole wing at once)
			var mine := 0
			for e3 in _ai_bay.values():
				if is_instance_valid(e3["w"]) and OtherWing.owns(e3["w"].slot) == OtherWing.owns(w.slot):
					mine += 1
			if mine >= int(cfg["convoy"]["ai_max_flight"]):
				continue
		if w.pos.distance_to(frame_at) > float(cfg["convoy"].get("ai_reach", 2500.0)):
			continue  # (THE SEAWALL's lift pad: "ai_reach" the whole wall's length: they fly back to it, rearm and return)
		if not dry and Game.swarm != null and not Scan.nearest(Game.swarm, w.pos, 220.0).is_empty():
			continue  # (fighting: not now)
		var free := -1
		for i in bays.size():
			var taken := int(bays[i]["slot"]) >= 0
			for e2 in _ai_bay.values():
				taken = taken or int(e2["bay"]) == i
			if not taken and _bay_ok(i) and not _human_near(bay_point(i)):
				free = i
				break
		if free < 0:
			return
		# ("trip": the time to get there at AI_TRIP_V on top of the timeout: THE SEAWALL's lift pad is up to 9 km off the wall,
		# and a claim from there timed out on the way, 2026-11-05 audit)
		var claim := {"bay": free, "w": w, "t": m.mission_t, "trip": w.pos.distance_to(bay_point(free)) / AI_TRIP_V}
		FlightNav.Rearm.send(w, bay_point(free), frame_yaw, "frame", _ai_allow(claim) + 10.0)  # (the shared resupply approach: her post to the bay and back; its safety net past our own clock)
		if not FlightNav.Rearm.is_out(w, "frame"):
			continue  # (not sent: the BETA on the bay, or just called back from one: no claim held for a trip nobody's making)
		_ai_bay[int(w.slot)] = claim
		if _log:
			LogBatch.out("RESUPPLY %.1f %s (rounds %.0f%%, tank %.0f%%) walks to bay %d" % [m.mission_t, w.callsign, w.ammo_frac() * 100.0, w.propellant, free + 1])


var _rearm_t := 0.0


## How long a wingman's bay claim stands before it's given up: the walk in and the bay's turn, the lift's ride on top, the flight there.
func _ai_allow(e: Dictionary) -> float:
	return AI_BAY_TIMEOUT * (1.6 if lift != null else 1.0) + float(e.get("trip", 0.0))


## (a human on that bay or right by it: HUMAN_BAY_R. It was 60 m with the bays 17 m apart: a player at the frame
## kept every bay from the AI, the Developer's LASERJAGD note 2026-10-21 #12)
const HUMAN_BAY_R := 12.0
func _human_near(at: Vector3) -> bool:
	if s._flat(m.player.pos, at) < HUMAN_BAY_R and m.player.alive:
		return true
	for w in Game.wing:
		if not (w is Wingman) and w.alive and s._flat(w.pos, at) < HUMAN_BAY_R:
			return true
	return false


func _ai_release(sl: int, why: String) -> void:
	var e: Dictionary = _ai_bay.get(sl, {})
	if e.is_empty():
		return
	_ai_bay.erase(sl)
	# (THE DIVERT's tally: through a bay, down, or a claim of the divert's own that failed; a claim from before it (THE HOLD's,
	# timed out on the way) isn't "through": 2026-11-05 audit, the flight counted rearmed with none of it rearmed)
	if all_on and (why.begins_with("done") or why == "it's down" or float(e["t"]) >= _all_on_t):
		all_done[sl] = true
	var w = e["w"]
	if is_instance_valid(w) and FlightNav.Rearm.is_out(w, "frame"):
		FlightNav.Rearm.back(w)  # (only the frame's trip: one a rally's taken over since is the rally's to end)
	if _log:
		LogBatch.out("RESUPPLY %.1f %s back to its post (%s)" % [m.mission_t, w.callsign if is_instance_valid(w) else "?", why])


func _ai_release_all() -> void:
	for sl in _ai_bay.keys():
		_ai_release(sl, "the frame's closing")


## THE AI WING AT THE CANISTERS (the Developer's LASERJAGD report 2026-10-25 #9 / #10: "there was no ammo or resupply
## when we were told to hold the line", "my squad ran out of ammo"): only the frame sent the AI anywhere; a canister
## was the player's alone. Now a wingman of the flight that needs it (the frame's rules: under AI_NEED_*, or dry and
## then even in the fight) walks to the nearest landed canister within AI_DROP_R with something in it she can use,
## one wingman a canister and never one a human's at, through the shared approach (FlightNav.Rearm "canister": her
## post there, Wingman.rearming); standing at it she opens it (_dr_open_tick: whoever stands there in need) and
## goes back once it's opened for her, emptied, gone, or after Rearm's timeout. Host.
const AI_DROP_R := 1500.0
var _ai_drop := {}  # wingman slot -> {"i": canister index, "w": the Wingman, "t": mission t}
var _ai_dt := 0.0
func _ai_drops(dt: float) -> void:
	_ai_dt -= dt
	if _ai_dt > 0.0:
		return
	_ai_dt = 1.0
	for sl in _ai_drop.keys():
		var e: Dictionary = _ai_drop[sl]
		var w = e["w"]
		var d: Dictionary = drops[int(e["i"])] if int(e["i"]) < drops.size() else {}
		var why := ""
		if not is_instance_valid(w) or not w.alive or w.phase != "mech":
			why = "it's down"
		elif d.is_empty() or not String(d["state"]) in ["landed", "open"]:
			why = "the canister's %s" % ("gone" if d.is_empty() else String(d["state"]))
		elif not FlightNav.Rearm.is_out(w, "canister"):
			why = "timeout"
		elif not _wants_from(need_of(int(sl)), d["load"]) and not _ai_gun_from(w, d):
			why = "loaded"
		elif _leaving():
			why = "the flight's moving on"
		if why != "":
			_ai_drop.erase(sl)
			if is_instance_valid(w):
				FlightNav.Rearm.back(w)
			if _log:
				LogBatch.out("RESUPPLY %.1f %s back from canister %d (%s)" % [m.mission_t, w.callsign if is_instance_valid(w) else "?", int(e["i"]), why])
	if _leaving():
		return  # (the exit, the bombers called: nobody off to a canister now)
	var claimed := {}
	for e2 in _ai_drop.values():
		claimed[int(e2["i"])] = true
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or w.phase != "mech" or w.downed or w.going_home or _ai_drop.has(int(w.slot)) \
				or w == _escort or (not _team.is_empty() and w == _team.get("ai")):
			continue
		var wfl := flight_of(int(w.slot))
		var rallied := FlightNav.Rearm.is_out(w, "rally_" + wfl)  # (on the perimeter round her flight's salvo: takes her turn at it)
		if FlightNav.Rearm.out.has(w) and not rallied:
			continue
		if wfl == "shiden" and not _rally.has("shiden"):
			continue  # (SHIDEN only at its own salvo)
		var nd := need_of(int(w.slot))
		var gun := ai_gun_hand(w) >= 0 and drops.any(func(q: Dictionary) -> bool: return not q.is_empty() and String(q["state"]) in ["landed", "open"] and _ai_gun_from(w, q))  # (a hand with its gun gone, a rifle to be had)
		var dry: bool = w.dry() or w.ammo_frac() < AI_DRY or float(nd["shells"]) >= 0.85 or w.propellant < AI_DRY * 100.0
		if not rallied and not dry and not gun and w.ammo_frac() >= AI_NEED_AMMO and float(nd["shells"]) < AI_NEED_SHELLS and w.propellant >= AI_NEED_PROP:
			continue
		if rallied and not gun and not (int(nd["mags"]) >= 1 or float(nd["shells"]) >= 0.08 or float(nd["prop"]) >= 8.0):
			continue  # (nothing a canister or a fuel tank carries that she needs: either has propellant)
		if not dry and not rallied and Game.swarm != null and not Scan.nearest(Game.swarm, w.pos, 220.0).is_empty():
			continue  # (fighting: not now)
		var best := -1
		var bd := AI_DROP_R
		for d in drops:
			if d.is_empty() or not String(d["state"]) in ["landed", "open"] or claimed.has(int(d["i"])) or String(d.get("flight", "taka")) != wfl:
				continue
			var arms := _ai_gun_from(w, d)
			if not _wants_from(nd, d["load"]) and not arms:
				continue  # (nothing left in it she needs: magazines, pylon rounds or propellant)
			var dd: float = s._flat(w.pos, d["pos"])
			if dd >= AI_DROP_R or _human_near(d["pos"]):
				continue
			if arms:
				dd -= AI_DROP_R  # (a rifle for its empty hand first, wherever it's down)
			if dd < bd:
				bd = dd
				best = int(d["i"])
		if best < 0:
			continue
		claimed[best] = true
		_ai_drop[int(w.slot)] = {"i": best, "w": w, "t": m.mission_t}
		if rallied:
			FlightNav.Rearm.back(w)  # (off her perimeter post to the canister; _rally_tick puts her back on it after)
		var cp: Vector3 = drops[best]["pos"]
		FlightNav.Rearm.send(w, cp, atan2(-(cp.x - w.pos.x), -(cp.z - w.pos.z)), "canister")
		if _log:
			LogBatch.out("RESUPPLY %.1f %s (rounds %.0f%%, tank %.0f%%%s) walks to canister %d, %.0f m%s" % [m.mission_t, w.callsign, w.ammo_frac() * 100.0, w.propellant,
				", DRY" if w.dry() else "", best, bd if bd >= 0.0 else bd + AI_DROP_R, " (for a rifle)" if bd < 0.0 else ""])


# =========================================================================================
# Giving: every machine loads its own pilot (the host decides how much)
# =========================================================================================

func _give(slot: int, mags: int, shells: float, prop: float, src: String) -> void:
	if not given.has(slot):
		given[slot] = {"mags": 0, "shells": 0.0, "prop": 0.0}
	given[slot]["mags"] = int(given[slot]["mags"]) + mags
	given[slot]["shells"] = float(given[slot]["shells"]) + shells
	given[slot]["prop"] = float(given[slot]["prop"]) + prop
	if slot == int(m.player.slot):
		_apply_local(mags, shells, prop, src)
		return
	for w in Game.wing:
		if int(w.slot) == slot:
			if w is Wingman:
				_apply_wingman(w, mags, shells, prop)
				if w.missiles != null and mags > 0 and src.begins_with("frame"):
					w.missiles.refill()  # (its pauldron racks, as the player's)
			else:
				_send({"k": "restock", "slot": slot, "mags": mags, "shells": snappedf(shells, 0.001), "prop": snappedf(prop, 0.01), "src": src})
			return


func _apply_local(mags: int, shells: float, prop: float, src: String) -> void:
	var w = m.weapons
	var before := _supply_str(int(m.player.slot))
	if w != null:
		for k in mags:
			# the gun with the fewest rounds first: an empty loaded magazine is replaced, else racked
			var best = null
			var bd := INF
			for g0 in w.guns.get("arms", []):
				var g: Dictionary = w.main_barrel(g0)  # (the 36 mm's side-fed magazines, whichever barrel is in use)
				if not g.has("mag"):
					continue
				var cap := int(g.get("ammo", 0)) / maxi(int(g["mag"]), 1)
				var have := int(g.get("spare", 0)) + (1 if int(g.get("left", 0)) > 0 or float(g.get("reload", 0.0)) > 0.0 else 0)
				if have >= cap:
					continue
				var r := float(Weapons.rounds_total(g))
				if r < bd:
					bd = r
					best = g
			if best == null:
				break
			if int(best["left"]) <= 0 and float(best.get("reload", 0.0)) <= 0.0:
				best["left"] = int(best["mag"])
			else:
				best["spare"] = int(best.get("spare", 0)) + 1
		if mags > 0 or shells > 0.0:
			w.refill_alt()  # (and the 120 mm's top magazines: the Developer 2026-10-15, resupply feeds both barrels)
		if shells > 0.0:
			for g0 in w.guns.get("pintles", []):
				var g: Dictionary = w.main_barrel(g0)
				if not g.get("melee", false) and int(g.get("ammo", 0)) > 0:
					_fill_pylon(g, roundi(shells * float(g["ammo"])))
		if w.pauldron != null and mags > 0 and src.begins_with("frame"):
			w.pauldron.refill()  # (the pauldron racks, list item 32: a RELOADING FRAME's arms load them, nothing else does)
		if w.aux != null and (shells > 0.0 or (mags > 0 and src.begins_with("frame"))):
			w.aux.refill()  # (THE EXTRA PYLON ARMS: filled as the pylons are)
		w._racks_synced = false
		w._low_warned = false
	if prop > 0.0:
		m.player.propellant = minf(float(m.player.propellant) + prop, m.player.prop_cap())
	if _log:
		LogBatch.out("RESUPPLY %.1f restock slot %d (%s): +mags %d, +pintle %.0f%%, +propellant %.1f : %s -> %s" % [m.mission_t, int(m.player.slot), src, mags, shells * 100.0, prop, before, _supply_str(int(m.player.slot))])


## Every round a pylon gun has: loaded, spare, and the magazine a reload has already taken off the spares.
static func _pylon_rounds(g: Dictionary) -> int:
	return Weapons.rounds_total(g) + (int(g.get("mag", 0)) if float(g.get("reload", 0.0)) > 0.0 else 0)


## `n` rounds into a pylon gun: its drum, or (Weapons.PYLON_MAG) its loaded magazine and the spare ones, never over its full
## load. (They all went into the loaded magazine: 2,800 rounds in one of 1,000, and more than the gun carries.)
static func _fill_pylon(g: Dictionary, n: int) -> void:
	var tot := mini(_pylon_rounds(g) + n, int(g["ammo"]))
	var mag := int(g.get("mag", 0))
	if mag <= 0:
		g["left"] = tot
	elif float(g.get("reload", 0.0)) > 0.0:
		g["spare"] = maxi(tot / mag - 1, int(g.get("spare", 0)))  # (the one on its way in lands full by itself)
	else:
		var sp := Weapons._split_mags(tot, mag, int(g["ammo"]) / mag - 1)
		g["left"] = sp.x
		g["spare"] = sp.y


func _apply_wingman(w, mags: int, shells: float, prop: float) -> void:
	var mg := int(w.rmag)
	for k in mags:
		var i := 0 if int(w.ammo["rifle"][0]) + int(w.spare_mags[0]) * mg <= int(w.ammo["rifle"][1]) + int(w.spare_mags[1]) * mg else 1
		for tries in 2:
			var j := (i + tries) % 2
			if w.rifle_out(j):
				continue  # (the Type-92's hand, or a gun it let go)
			if int(w.ammo["rifle"][j]) <= 0:
				w.ammo["rifle"][j] = mg
				break
			elif int(w.spare_mags[j]) < w.spare_cap(j):  # (one gun carried: both hips')
				w.spare_mags[j] = int(w.spare_mags[j]) + 1
				break
	for j in 2:  # (the Type 87s' 120 mm slugs: every restock fills both top magazines, as the player's refill_alt)
		if j != int(w.shield_arm) and (mags > 0 or shells > 0.0):
			w.he[j] = int(Weapons.ALT_120["mag"])
	if shells > 0.0 and w.ammo.has("cannon"):
		for j in 2:
			var full: int = w.pylon_full(j)
			w.ammo["cannon"][j] = mini(int(w.ammo["cannon"][j]) + roundi(shells * full), full)
	w.propellant = minf(float(w.propellant) + prop, PilotMech.cap_of(w.parts))


func _supply_str(slot: int) -> String:
	if slot == int(m.player.slot):
		var n := 0
		var full := 0
		var mags := 0
		var pin := 0
		var pms := ""  # (a pylon gun with magazines: loaded + spares)
		if m.weapons != null:
			for g0 in m.weapons.guns.get("arms", []):
				var g: Dictionary = m.weapons.main_barrel(g0)
				if g.has("mag"):
					n += Weapons.rounds_total(g)
					full += int(g.get("ammo", 0))
					mags += int(g.get("spare", 0)) + (1 if int(g.get("left", 0)) > 0 else 0)
			for g0 in m.weapons.guns.get("pintles", []):
				if not g0.get("melee", false):
					var g: Dictionary = m.weapons.main_barrel(g0)
					pin += _pylon_rounds(g)
					if g.has("mag"):
						pms += " [%d + %d x %d]" % [int(g["left"]), int(g.get("spare", 0)), int(g["mag"])]
		var a120 := 0
		if m.weapons != null:
			for g0 in m.weapons.guns.get("arms", []):
				var b: Dictionary = m.weapons.alt_barrel(g0)
				if not b.is_empty():
					a120 += Weapons.rounds_total(b)
		return "rifle %d rds (%d mags, %.0f%%) 120mm %d pintle %d%s prop %.1f" % [n, mags, 100.0 * n / maxf(full, 1.0), a120, pin, pms, float(m.player.propellant)]
	for w in Game.wing:
		if int(w.slot) == slot and w is Wingman:
			return "rifle %d+%d rds, mags %d+%d, cannon %d prop %.1f" % [int(w.ammo["rifle"][0]), int(w.ammo["rifle"][1]), int(w.spare_mags[0]), int(w.spare_mags[1]),
				int(w.ammo.get("cannon", [0, 0])[0]) + int(w.ammo.get("cannon", [0, 0])[1]), float(w.propellant)]
	var r: Dictionary = reports.get(slot, {})
	return "(reported) missing mags %d pintle %.0f%% prop %.0f" % [int(r.get("mm", -1)), float(r.get("ms", 0.0)) * 100.0, float(r.get("prop", -1.0))]


# =========================================================================================
# The drop
# =========================================================================================

func supply_drop(where, n: int, opts: Dictionary, ago := 0.0) -> void:
	var dc: Dictionary = (cfg.get("drop", {}) as Dictionary).duplicate()
	for k in opts:
		dc[k] = opts[k]
	if bool(_dbg.get("no_drop", false)):
		return
	var on_flight: bool = where is String and String(where) == "flight"
	var aim: Vector3 = _flight_point() if on_flight else s.pt(where)
	dc["_on_flight"] = on_flight
	if _dbg.has("chute_agl"):
		dc["chute_agl"] = float(_dbg["chute_agl"])
	if _dbg.has("drop_delay"):
		dc["clear"] = ""  # (a debug scene: now)
	if "--rs-pod-fail" in OS.get_cmdline_user_args():
		dc["fail"] = 1.0
	if _dbg.has("kind"):
		dc["kind"] = String(_dbg["kind"])  # (a debug scene: "fuel")
	var delay := maxf(float(_dbg.get("drop_delay", dc.get("delay", 35.0))) - ago, 0.0)
	_drop_pending.append([m.mission_t + delay, aim, n if n > 0 else int(dc.get("rounds", 3)), dc])
	if delay > 3.0 and not bool(dc.get("quiet", false)):  # ("quiet": a second salvo on the same call, THE CULL's stop: one warning for both)
		var warn: String = LINES["drop_warn"] if PilotRadio.lasers_up() else LINES["drop_warn_clear"]  # (no "clear the Laser-class" once they're dead)
		_say(warn, true)
		_send({"k": "say", "say": warn, "urgent": true})
	if _log:
		LogBatch.out("RESUPPLY %.1f supply drop called on (%.0f, %.0f): %d canisters, fired in %.0f s" % [m.mission_t, aim.x, aim.z, n if n > 0 else int(dc.get("rounds", 3)), delay])


func _flight_point() -> Vector3:
	var at: Vector3 = m.player.pos
	var nn := 1.0
	for w in Game.wing:
		if w.alive and w.phase == "mech" and s._flat(w.pos, m.player.pos) < 1500.0:
			at += w.pos
			nn += 1.0
	at /= nn
	at.y = Terrain.height(at.x, at.z)
	return at


## The guns fire a salvo (host): each canister's flight worked out here and sent to everyone.
func _fire(aim: Vector3, n: int, dc: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(int(aim.x * 3.0 + aim.z) + int(m.mission_t * 10.0))
	var bat: Vector3
	var bp = dc.get("battery", null)
	if bp is Array or (bp is String and String(bp) != ""):
		bat = s.pt(bp)
	else:
		var back: Array = dc.get("back_dir", [0, 1])
		bat = aim + Vector3(float(back[0]), 0, float(back[1])).normalized() * 6500.0
	bat.y = Terrain.surface(bat.x, bat.z) + 6.0  # (a battery at sea, the fleet's guns: on the water, not the seabed)
	var wa := rng.randf() * TAU
	var wv := Vector2(sin(wa), cos(wa)) * rng.randf_range(float(dc.get("wind_lo", 2.0)), float(dc.get("wind_hi", 7.0)))
	var sigma := float(dc.get("sigma", 60.0)) * (1.0 + wv.length() / 12.0)
	var list: Array = []
	_salvo = []
	_salvo_t = m.mission_t
	for k in n:
		var i := drops.size() + k
		var err := Vector2(rng.randfn(0.0, sigma), rng.randfn(0.0, sigma))
		var wild := rng.randf() < float(dc.get("wild", 0.18))
		if wild:
			err = err.normalized() * rng.randf_range(sigma * 3.0, sigma * 5.5) if err.length() > 0.1 else Vector2(sigma * 4.0, 0)
		var fail := 0
		var fr := rng.randf()
		if fr < float(dc.get("fail", 0.06)):
			fail = 2
		elif fr < float(dc.get("fail", 0.06)) + float(dc.get("torn", 0.1)):
			fail = 1
		var agl := float(dc.get("chute_agl", SEP_AGL))
		if String(dc.get("profile", "low")) != "arc":
			agl = minf(agl, LOW_SEP)  # (the low path's pop-up: no higher than it must)
		var t_desc := agl / FALL
		var est := wv * rng.randf_range(0.6, 1.4)  # (the fire control's guess at the wind)
		var land := Vector2(aim.x, aim.z) + err
		var pop := land - est * DRIFT * t_desc  # (it separates upwind of where it should land)
		var true_land := pop + wv * DRIFT * t_desc
		var c := Vector3(pop.x, Terrain.height(pop.x, pop.y) + agl, pop.y)
		var dist := Vector2(c.x - bat.x, c.z - bat.z).length()
		var T := maxf(dist / SHELL_SPEED, 6.0)
		var H := minf(dist * 0.22, 1600.0) if String(dc.get("profile", "low")) == "arc" else -1.0  # (-1: the low path, _dr_path)
		var fire_in := float(k) * float(dc.get("gap", 2.5)) - float(_dbg.get("drop_ago", 0.0))  # (a debug scene / capture: already that far into the flight)
		list.append([i, snappedf(fire_in, 0.01), snappedf(bat.x, 0.1), snappedf(bat.y, 0.1), snappedf(bat.z, 0.1), snappedf(c.x, 0.1), snappedf(c.y, 0.1), snappedf(c.z, 0.1),
			snappedf(T, 0.01), snappedf(H, 0.1), snappedf(wv.x, 0.01), snappedf(wv.y, 0.01), fail, snappedf(aim.x, 0.1), snappedf(aim.z, 0.1), wild, String(dc.get("kind", ""))])
		if _log:
			LogBatch.out("RESUPPLY %.1f canister %d: aim (%.0f, %.0f), error %.0f m%s, wind %.1f m/s (fire control guessed %.1f), separates at %.0f m%s, lands ~%.0f m off the aim (drift residual %.0f m)" % [m.mission_t, i,
				aim.x, aim.z, err.length(), " (WILD)" if wild else "", wv.length(), est.length(), agl, ["", " RETRO WEAK", " RETRO DEAD"][fail],
				(true_land - Vector2(aim.x, aim.z)).length(), (wv - est).length() * DRIFT * t_desc])
	_dr_spawn(list)
	for di in _salvo:
		drops[di]["flight"] = String(dc.get("flight", "taka"))  # (whose salvo: that flight's wingmen take it, _ai_drops)
	if not (dc.get("pack", "") as String).is_empty():
		cfg["_pack"] = String(dc["pack"])
	var shot: String = "" if bool(dc.get("quiet", false)) else LINES["drop_shot"]
	if shot != "":
		_say(shot, false)
	_send({"k": "dr_fire", "c": list, "say": shot, "pack": String(dc.get("pack", ""))})


func _dr_spawn(list: Array) -> void:
	_salvo = []
	for e in list:
		var d := {"i": int(e[0]), "state": "queued", "fire_t": m.mission_t + float(e[1]), "b": Vector3(float(e[2]), float(e[3]), float(e[4])),
			"c": Vector3(float(e[5]), float(e[6]), float(e[7])), "T": float(e[8]), "H": float(e[9]), "w": Vector2(float(e[10]), float(e[11])),
			"fail": int(e[12]), "aim": Vector3(float(e[13]), 0, float(e[14])), "wild": bool(e[15]), "pos": Vector3(float(e[2]), float(e[3]), float(e[4])),
			"vel": Vector3.ZERO, "chk": 0.0, "dmg": 1.0, "smoke_t": 0.0, "load": {}, "whistle": false, "node": null, "pop_at": Vector3.INF,
			"debris": [], "parts": {}, "flames": [], "open_k": 0.0, "open_on": false, "lit": false, "turn": 0.0, "q0": Quaternion.IDENTITY,
			"kind": String(e[16]) if e.size() > 16 else ""}
		while drops.size() <= int(e[0]):
			drops.append({})
		drops[int(e[0])] = d
		_salvo.append(int(e[0]))


## (every machine, as the mission's set up: the same list, so the same numbers) The mission's own containers, on the ground and intact.
func _place_pods(list) -> void:
	if not list is Array:
		return
	for e in (list as Array).slice(0, PODS_MAX):
		if not (e is Dictionary and e.get("at") is Array and (e["at"] as Array).size() >= 2 and (e["at"] as Array).slice(0, 2).all(func(v): return (v is float or v is int) and is_finite(float(v)))):
			continue
		var at := Vector3(float(e["at"][0]), 0.0, float(e["at"][1]))
		at.y = Terrain.height(at.x, at.z)
		var i := drops.size()
		_dr_spawn([[i, 0.0, at.x, at.y, at.z, at.x, at.y, at.z, 1.0, -1.0, 0.0, 0.0, 0, at.x, at.z, false, POD_LOADS.get(str(e.get("load", "rifles")), "guns")]])
		var d: Dictionary = drops[i]
		d["placed"] = true
		d["state"] = "landed"
		d["load"] = _dr_load(d, 1.0)
		d["yaw"] = -deg_to_rad(float(e["face"])) if e.get("face") is float or e.get("face") is int else 0.0  # (a Godot yaw: "face" is the map's, 0 north, 90 east)
		d["turn"] = 1.0
		d["leg_k"] = 0.99  # (its legs down at once)
		d["look_t"] = POD_LOOK * float(i) / PODS_MAX
		var rf = e.get("refill_s")
		if (rf is float or rf is int) and float(rf) > 0.0:
			d["refill_s"] = clampf(float(rf), REFILL_S[0], REFILL_S[1])
		_dr_node(d)
		for part in ["booster", "bflame"]:
			(d["parts"][part] as Node3D).visible = false  # (no motor: it dropped off on the way in)
		LogBatch.out("RESUPPLY placed container %d (%s) at (%.0f, %.0f), %s" % [i, _rack_name(d), at.x, at.z,
			("full again %.0f s after it's used" % float(d["refill_s"])) if d.has("refill_s") else "used once"])
	_salvo = []  # (no salvo of the story's)


## (host) Something's been taken out of it: a placed one's cooldown starts, if it isn't running.
func _pod_used(d: Dictionary) -> void:
	if not d.has("refill_s") or d.has("ready_t"):
		return
	d["ready_t"] = m.mission_t + float(d["refill_s"])
	_send({"k": "dr_cd", "i": int(d["i"]), "in": float(d["refill_s"])})
	LogBatch.out("RESUPPLY %.1f container %d used: full again in %.0f s" % [m.mission_t, int(d["i"]), float(d["refill_s"])])


## (every machine, on the host's word) The cooldown's over: its load and its rack are whole again.
func _pod_full(d: Dictionary) -> void:
	d.erase("ready_t")
	d.erase("gear")
	d["load"] = _dr_load(d, float(d["dmg"]))
	if String(d["state"]) == "empty":
		d["state"] = "open"
	LogBatch.out("RESUPPLY %.1f container %d is full again" % [m.mission_t, int(d["i"])])


## "FULL AGAIN IN 1:24" while a placed container's cooldown runs, else "".
func _cool_note(d: Dictionary) -> String:
	if not d.has("ready_t"):
		return ""
	var t := ceili(maxf(float(d["ready_t"]) - m.mission_t, 0.0))
	return "FULL AGAIN IN %d:%02d" % [t / 60, t % 60]


func _drops_tick(dt: float) -> void:
	for i in range(_drop_pending.size() - 1, -1, -1):
		if m.mission_t >= float(_drop_pending[i][0]):
			var e: Array = _drop_pending[i]
			var dc: Dictionary = e[3]
			# The guns hold the supply rounds while the group's Laser-class live ("clear": group), up to
			# "max_hold" s past the time: kill them and the canisters come in under an open sky; else
			# they're fired anyway, into the beams.
			var cg := String(dc.get("clear", ""))
			var up := int(m.lasers.nest_state(int(s.groups[cg]))[0]) if cg != "" and (s.groups as Dictionary).has(cg) and m.lasers != null else 0
			var mh := float(dc.get("max_hold", 120.0))
			var held := bool(dc.get("_held", false))
			if up > 0 and m.mission_t < float(e[0]) + mh:
				if not held:
					# CP says so, clearly: the guns are waiting on those Laser-class (kill them: the drop comes in clean).
					dc["_held"] = true
					_say(LINES["guns_holding"], true)
					_send({"k": "say", "say": LINES["guns_holding"], "urgent": true})
					if _log:
						LogBatch.out("RESUPPLY %.1f GUNS HOLDING the supply rounds: %s's Laser-class still up (%d), up to %.0f s" % [m.mission_t, cg, up, mh])
					_team_start(cg, dc)  # (the SL sends the player and a wingman after them)
				elif not bool(dc.get("_reminded", false)) and mh > 70.0 and m.mission_t >= float(e[0]) + mh - 60.0:
					# ("Guns are still holding! One more minute, then they fire...": a minute before they do)
					dc["_reminded"] = true
					_say(LINES["guns_reminder"], true)
					_send({"k": "say", "say": LINES["guns_reminder"], "urgent": true})
					if _log:
						LogBatch.out("RESUPPLY %.1f guns still holding: %d Laser-class up, %.0f s left" % [m.mission_t, up, float(e[0]) + mh - m.mission_t])
				hold_left = float(e[0]) + mh - m.mission_t
				hold_up = up
				_gh_t -= get_physics_process_delta_time()
				if _gh_t <= 0.0:
					_gh_t = 2.0
					_send({"k": "gh", "left": snappedf(hold_left, 0.1), "up": up})
				continue
			_drop_pending.remove_at(i)
			if hold_left > 0.0:
				_send({"k": "gh", "left": 0.0, "up": 0})
			hold_left = 0.0
			if authority:
				var aim: Vector3 = e[1]
				if bool(dc.get("_on_flight", false)):
					aim = _flight_point()  # (where the flight is now)
				if held:
					var clear := up == 0
					var ln: String = LINES["guns_free"] if clear else LINES["guns_timeout"]
					_say(ln, true)
					_send({"k": "say", "say": ln, "urgent": true})
					if _log:
						LogBatch.out("RESUPPLY %.1f the supply rounds go: %s (held %.0f s)" % [m.mission_t, "GUNS FREE, the sky's clear" if clear else "TIMEOUT, fired with %d Laser-class up" % up, m.mission_t - float(e[0])])
				dc["_fired_clear"] = up == 0
				_fire(aim, int(e[2]), dc)
	for d in drops:
		if d.is_empty():
			continue
		match String(d["state"]):
			"queued":
				if m.mission_t >= float(d["fire_t"]):
					d["state"] = "flight"
					_dr_node(d)
			"flight":
				var u: float = (m.mission_t - float(d["fire_t"])) / float(d["T"])
				var b: Vector3 = d["b"]
				var c: Vector3 = d["c"]
				var p := _dr_path(d, u)
				var p2 := _dr_path(d, u + 0.01)
				d["vel"] = (p2 - p) / maxf(float(d["T"]) * 0.01, 0.001)
				d["pos"] = p
				_dr_trail(d, p, dt)
				if not bool(d["whistle"]) and float(d["T"]) * (1.0 - u) < 3.0 and s._flat(p, m.player.pos) < 1800.0 and m.sfx != null:
					d["whistle"] = true
					m.sfx.play("rs_whistle", -3.0, 0.05, p.distance_to(m.player.pos) * 0.4, 1.0, 300.0)
				if authority and not _nolase and u > (0.1 if float(d["H"]) < 0.0 else 0.35):  # (a missile's easier to see than a shell: looked at all the way in; the low one under the Laser-class's sight lines, the terrain's own, till its pop-up)
					d["chk"] = float(d["chk"]) - dt
					if float(d["chk"]) <= 0.0:
						d["chk"] = LASE_FLIGHT
						if _lased(p) and not _dr_chaff(d, p):
							_dr_burn(d, false)
							continue
				if u >= 1.0:
					d["pos"] = c
					d["pop_at"] = c
					d["state"] = "fall" if int(d["fail"]) == 2 else "retro"
					d["dmg"] = 0.3 if int(d["fail"]) == 2 else (0.7 if int(d["fail"]) == 1 else 1.0)
					d["chk"] = 0.0
					_dr_separate(d)
					if m.sfx != null:
						m.sfx.play("rs_chute", 0.0, 0.06, c.distance_to(m.player.pos), 1.0, 220.0)
					if _log:
						LogBatch.out("RESUPPLY %.1f canister %d: fairings off at %.0f m over (%.0f, %.0f)%s" % [m.mission_t, int(d["i"]), c.y - Terrain.height(c.x, c.z), c.x, c.z, ["", ", retro weak", ", retro dead"][int(d["fail"])]])
			"retro", "fall":
				var w: Vector2 = d["w"]
				var p: Vector3 = d["pos"]
				var g := Terrain.height(p.x, p.z)
				var h := p.y - g
				var sink := FALL
				if String(d["state"]) == "retro" and h < RETRO_AGL:
					var vl := V_LAND if int(d["fail"]) == 0 else V_LAND_WEAK
					sink = sqrt(vl * vl + (FALL * FALL - vl * vl) * clampf(h / RETRO_AGL, 0.0, 1.0))
					if not bool(d["lit"]):
						d["lit"] = true
						if m.sfx != null:
							m.sfx.play("jet_retro", 2.0, 0.08, p.distance_to(m.player.pos), 1.0, 300.0)
				var k := DRIFT * sink / FALL
				p += Vector3(w.x * k, -sink, w.y * k) * dt
				d["vel"] = Vector3(w.x * k, -sink, w.y * k)
				d["pos"] = p
				if authority and not _nolase and String(d["state"]) == "retro":
					d["chk"] = float(d["chk"]) - dt
					if float(d["chk"]) <= 0.0:
						d["chk"] = LASE_EVERY
						if _lased(p) and not _dr_chaff(d, p):
							_dr_burn(d, randf() < 0.5)
							continue
				if p.y <= g + 0.05:
					if authority:
						_dr_land(d, Vector3(p.x, g, p.z), float(d["dmg"]))
					else:
						d["pos"] = Vector3(p.x, g, p.z)  # (the host's word on where it landed follows)
			"landed", "open":
				_dr_beacon(d, dt)
				if authority and not d.has("placed"):
					_dr_open_tick(d, dt)
		if authority and d.has("placed"):
			if d.has("ready_t") and m.mission_t >= float(d["ready_t"]):
				_pod_full(d)
				_send({"k": "dr_full", "i": int(d["i"])})
			d["look_t"] = float(d["look_t"]) + dt
			if float(d["look_t"]) >= POD_LOOK:
				if String(d["state"]) != "empty":
					_dr_open_tick(d, float(d["look_t"]))
				d["look_t"] = 0.0
		_dr_visual(d, dt)


## THE LOW PATH (the Developer 2026-11-20, "Yes, fly low"): every canister burned high in its arc over HORDE's valley of Laser-class,
## 45 s at 1.7 km in sight of them all. Now the supply missile flies in low, LOW_AGL over the ground and climbing no steeper
## than LOW_CLIMB to clear what's ahead (the terrain under the Laser-class's sight lines hides it, as it hides a TSF on the
## deck), and pops up only in the last POP_D to its separation height: seconds in the open, where the AL cover and its own
## chaff are. H < 0 (the default, dc "profile": "low"); "profile": "arc" flies the old lob, H its apex. The same on every
## machine (the terrain's the same).
const LOW_AGL := 12.0
const LOW_CLIMB := 0.35  # the steepest it climbs to clear the ground ahead (rise per metre)
const LOW_LOOK := [0.0, 100.0, 200.0, 350.0, 500.0, 700.0, 900.0]  # m ahead it looks
const POP_D := 600.0  # m short of the separation point it pulls up (~2.3 s; 1100 m and a 300 m separation: every one burned in the climb, 2026-11-20)
const LOW_SEP := 160.0  # m: the low path's separation height, at most (just over RETRO_AGL: the retros light a second after)


func _dr_path(d: Dictionary, u: float) -> Vector3:
	var b: Vector3 = d["b"]
	var c: Vector3 = d["c"]
	var uc := clampf(u, 0.0, 1.0)
	var H := float(d["H"])
	if H >= 0.0:
		return b.lerp(c, uc) + Vector3(0, 4.0 * H * u * (1.0 - u), 0)
	var p := b.lerp(c, uc)
	var fl := Vector2(c.x - b.x, c.z - b.z)
	var dist := maxf(fl.length(), 1.0)
	var dir := fl / dist
	var rem := dist * (1.0 - uc)
	var low := -INF
	for a in LOW_LOOK:
		var s := minf(float(a), rem)
		low = maxf(low, Terrain.height(p.x + dir.x * s, p.z + dir.y * s) - s * LOW_CLIMB)
	low += LOW_AGL
	if uc < 0.04:
		low = lerpf(b.y, low, smoothstep(0.0, 0.04, uc))  # (off the launcher)
	p.y = lerpf(low, maxf(c.y, low), smoothstep(POP_D, 0.0, rem))
	return p


## THE CANISTER'S CHAFF (the Developer 2026-11-19: "have them have their own chaff system ... chaff is a emergency measure for
## the canister"): each canister carries one burst. A Laser-class that has it in its sight fires; the canister blows its chaff
## round itself as the beam comes (an AL round's cloud, there): CHAFF_SAVE of the time the beam refracts and it flies on; else
## it burns all the same. Spent either way. True: it got through.
const CHAFF_SAVE := 0.6


func _dr_chaff(d: Dictionary, p: Vector3) -> bool:
	if int(d.get("chaff", 1)) <= 0:
		return false
	d["chaff"] = 0
	if Game.chaff != null:
		Game.chaff.al_cloud(p, true)
	var ok := randf() < CHAFF_SAVE
	if _log:
		LogBatch.out("RESUPPLY %.1f canister %d CHAFF at %.0f m: %s" % [m.mission_t, int(d["i"]), p.y - Terrain.height(p.x, p.z), "the beam refracts, it flies on" if ok else "not enough: it burns"])
	return ok


func _lased(p: Vector3) -> bool:
	if Game.lasers == null or Game.swarm == null or Game.swarm.lasers_alive() == 0 or not Game.lasers.has_method("intercept"):
		return false
	return Game.lasers.intercept_shell(p, LaserNet.ORD_CONTAINER)  # (as a shell: only a Laser-class within SHELL_REACH of it, and not one busy with a TSF; at full range every
	# canister over a valley of Laser-class was burned high in its arc, wherever it was aimed: the flights' salvos, 2026-11-19)


## A Laser-class burned it: in flight (or 50 % of the time under its canopy) it's gone; else the canopy
## burns and it falls (smashed where it lands).
func _dr_burn(d: Dictionary, canopy_only: bool) -> void:
	lased_n += 1
	var p: Vector3 = d["pos"]
	if canopy_only:
		d["state"] = "fall"
		d["dmg"] = 0.3
	else:
		d["state"] = "burned"
		if Game.bombing != null:
			Game.bombing.explosion(p, 0.6)
	if _log:
		LogBatch.out("RESUPPLY %.1f canister %d LASED at %.0f m (%s): %d lased so far" % [m.mission_t, int(d["i"]), p.y - Terrain.height(p.x, p.z), "the thrusters burn, it falls" if canopy_only else "destroyed", lased_n])
	# (CP's call: the first one burned, then not again within LASED_GAP s: three burned in a salvo was the same line twice in
	# 7 s, the Developer 2026-11-04: "CP spamming lines here")
	var call: bool = lased_n == 1 or float(m.mission_t) - _lased_said_t >= LASED_GAP
	if call:
		_lased_said_t = m.mission_t
		_say(LINES["drop_lased"], true)
	if lased_n == 1:
		_say(LINES["burned_03"], false)
	_send({"k": "dr_burn", "i": int(d["i"]), "x": snappedf(p.x, 0.1), "y": snappedf(p.y, 0.1), "z": snappedf(p.z, 0.1), "fall": canopy_only,
		"say": LINES["drop_lased"] if call else "", "say2": LINES["burned_03"] if lased_n == 1 else ""})
	_salvo_check()


func _dr_land(d: Dictionary, at: Vector3, dmg: float) -> void:
	d["state"] = "landed"
	d["pos"] = at
	d["dmg"] = dmg
	d["load"] = _dr_load(d, dmg)
	var off: float = s._flat(at, d["aim"])
	var drift: float = s._flat(at, d["pop_at"]) if d["pop_at"] != Vector3.INF else 0.0
	if _log:
		LogBatch.out("RESUPPLY %.1f canister %d LANDED at (%.0f, %.0f): %.0f m off the aim (drift %.0f m), %s, load %s" % [m.mission_t, int(d["i"]), at.x, at.z, off, drift,
			"intact" if dmg >= 1.0 else ("hard landing" if dmg >= 0.6 else "SMASHED"), JSON.stringify(d["load"])])
	_dr_impact(d)
	if _cam == "drop" and not _cam_placed and authority and float(d["dmg"]) >= 0.6:
		_cam_place_at(at)
	if authority:
		_hazard(at, dmg)
		var first := true
		for j in _salvo:
			if j != int(d["i"]) and j < drops.size() and String(drops[j].get("state", "")) in ["landed", "open", "empty"]:
				first = false
		if first:
			_draw_beta(at)
			_say(LINES["drop_down"], false)
		if off > 260.0:
			_say(LINES["drop_wide"], false)
	_send({"k": "dr_land", "i": int(d["i"]), "x": snappedf(at.x, 0.1), "y": snappedf(at.y, 0.1), "z": snappedf(at.z, 0.1), "dmg": dmg,
		"say": LINES["drop_wide"] if off > 260.0 else ""})
	_salvo_check()


## Where it comes down hard: a TSF under it is hit (each machine its own pilot; the host the AI), BETA crushed.
func _hazard(at: Vector3, dmg: float) -> void:
	var hurt := 6.0 if dmg >= 1.0 else (16.0 if dmg >= 0.6 else 55.0)
	if s._flat(m.player.pos, at) < HAZARD_R and m.player.alive and m.player.phase == "mech":
		m.player.take_damage("torso", hurt, "SUPPLY CONTAINER", (m.player.pos - at).normalized())
		LogBatch.out("RESUPPLY %.1f a canister came down on the player: %.0f damage" % [m.mission_t, hurt])
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and s._flat(w.pos, at) < HAZARD_R:
			w.take_damage("torso", hurt, "ram")
			LogBatch.out("RESUPPLY %.1f a canister came down on %s: %.0f damage" % [m.mission_t, w.callsign, hurt])
	if Game.swarm != null:
		Game.swarm.splash_hit(at, 10.0, 40.0 if dmg < 0.6 else 14.0)


func _draw_beta(at: Vector3) -> void:
	var pk := String(cfg.get("_pack", cfg.get("drop", {}).get("pack", "")))
	if pk == "" or not (s.groups as Dictionary).has(pk):
		return
	s.points["rs_drop"] = at
	s._cue([m.mission_t, "wake", pk])
	s._cue([m.mission_t, "advance", pk, "rs_drop", 14.0, 0.0])
	_say(LINES["drop_beta"], true)
	_send({"k": "say", "say": LINES["drop_beta"], "urgent": true})
	if _log:
		LogBatch.out("RESUPPLY %.1f the drop draws BETA: %s woken and sent at (%.0f, %.0f)" % [m.mission_t, pk, at.x, at.z])


func _salvo_check() -> void:
	if _salvo.is_empty():
		return
	var all_down := true
	var any_ok := false
	for j in _salvo:
		var st := String(drops[j].get("state", ""))
		all_down = all_down and st in ["landed", "open", "empty", "burned"]
		any_ok = any_ok or st in ["landed", "open", "empty"]
	if all_down and not any_ok and authority:
		_say(LINES["drop_none"], true)
		_send({"k": "say", "say": LINES["drop_none"], "urgent": true})


## This pilot needs something this container still has (unopened: it hasn't said what it holds yet, so any need will do).
func _can_take(d: Dictionary, nd: Dictionary) -> bool:
	if not _needs(nd):
		return false
	if String(d["state"]) == "landed":
		return true
	var ld: Dictionary = d["load"]
	return (int(nd["mags"]) > 0 and int(ld["mags"]) > 0) or (float(nd["shells"]) >= 0.05 and float(ld["shells"]) >= 0.05) or (float(nd["prop"]) >= 1.0 and float(ld["prop"]) >= 1.0)


func _dr_open_tick(d: Dictionary, dt: float) -> void:
	if rack_kind(d) == "fuel":
		_fuel_tick(d, dt)
		return
	var at: Vector3 = d["pos"]
	var i := int(d["i"])
	var op: Array = _opening.get(i, [-1, 0.0])
	var who := -1
	for pp in _pilots():
		if s._flat(pp[1], at) < OPEN_R and _still(pp) and (_can_take(d, need_of(int(pp[0]))) or (String(d["state"]) == "landed" and not (pp[5] is Wingman) and _gear_left(d) > 0) or _ai_gun_from(pp[5], d)):
			if int(op[0]) == int(pp[0]) or who < 0:
				who = int(pp[0])
	if who < 0:
		_opening.erase(i)
		return
	if int(op[0]) != who:
		op = [who, 0.0]
	op[1] = float(op[1]) + dt
	_opening[i] = op
	var need_t := OPEN_S if String(d["state"]) == "landed" else TAKE_S
	if float(op[1]) < need_t:
		return
	_opening.erase(i)
	var first := String(d["state"]) == "landed"
	for w in Game.wing:
		if int(w.slot) == who and _ai_gun_from(w, d):
			d["state"] = "open"
			_gear_grant(who, i, "rifle_l" if ai_gun_hand(w) == 0 else "rifle_r")  # (before its magazines: the new gun wants some)
			break
	var nd := need_of(who)
	var ld: Dictionary = d["load"]
	var mg := mini(int(ld["mags"]), int(nd["mags"]))
	var sh := minf(float(ld["shells"]), float(nd["shells"]))
	var pr := minf(float(ld["prop"]), float(nd["prop"]))
	ld["mags"] = int(ld["mags"]) - mg
	ld["shells"] = float(ld["shells"]) - sh
	ld["prop"] = float(ld["prop"]) - pr
	if first and not d.has("placed"):
		opened_n += 1
	if mg > 0 or sh > 0.0 or pr > 0.0:
		_pod_used(d)
	var empty := int(ld["mags"]) <= 0 and float(ld["shells"]) < 0.05 and float(ld["prop"]) < 1.0 and _gear_left(d) <= 0
	d["state"] = "empty" if empty else "open"
	var before := _supply_str(who)
	_give(who, mg, sh, pr, "canister %d" % i)
	if _log:
		LogBatch.out("RESUPPLY %.1f canister %d %s by slot %d: mags %d, pintle %.0f%%, propellant %.0f (left in it %s) - before: %s - after: %s" % [m.mission_t, i,
			"OPENED" if first else "emptied", who, mg, sh * 100.0, pr, JSON.stringify(ld), before, _supply_str(who)])
	_send({"k": "dr_open", "i": i, "slot": who, "state": d["state"], "first": first, "ld": [int(ld["mags"]), snappedf(float(ld["shells"]), 0.01), snappedf(float(ld["prop"]), 0.1)]})  # ("ld": what's left, for a guest's prompts)
	_dr_opened_fx(d, first)


## The fuel tank (host): the pilot it's coupled to keeps it while it stands there and isn't full; else the first still one
## near that wants a fill. The arm takes ARM_T to reach; then it pumps, given in 5 % lots (every machine fills its own).
func _fuel_tick(d: Dictionary, dt: float) -> void:
	var at: Vector3 = d["pos"]
	var i := int(d["i"])
	var ld: Dictionary = d["load"]
	var cur := int(d.get("arm_slot", -1))
	var who := -1
	if float(ld["prop"]) >= 1.0:
		for pp in _pilots():
			if s._flat(pp[1], at) > FUEL_R or not _still(pp):
				continue
			var nd := need_of(int(pp[0]))
			if int(pp[0]) == cur and float(nd["prop"]) >= 0.5:
				who = cur
				break
			if who < 0 and float(nd["prop"]) >= 8.0:
				who = int(pp[0])
	if who != cur:
		if cur >= 0 and float(d.get("pump_acc", 0.0)) > 0.0:
			_give(cur, 0, 0.0, float(d["pump_acc"]), "fuel tank %d" % i)
		d["pump_acc"] = 0.0
		d["arm_slot"] = who
		d["arm_t"] = 0.0
		_send({"k": "fu_arm", "i": i, "slot": who})
		if _log:
			LogBatch.out("RESUPPLY %.1f fuel tank %d: the arm %s (left in it %.0f%%)" % [m.mission_t, i, ("to slot %d" % who) if who >= 0 else "folds away", float(ld["prop"])])
	if who < 0:
		return
	d["arm_t"] = float(d["arm_t"]) + dt
	if float(d["arm_t"]) < ARM_T:
		return
	if String(d["state"]) == "landed":
		d["state"] = "open"
		if not d.has("placed"):
			opened_n += 1
		_send({"k": "dr_open", "i": i, "slot": who, "state": "open", "first": true})
		_dr_opened_fx(d, true)
	var need := float(need_of(who)["prop"]) - float(d["pump_acc"])
	var pr := minf(minf(FUEL_RATE * dt, maxf(need, 0.0)), float(ld["prop"]))
	ld["prop"] = float(ld["prop"]) - pr
	if pr > 0.0:
		_pod_used(d)
	d["pump_acc"] = float(d["pump_acc"]) + pr
	if float(d["pump_acc"]) >= 5.0 or need - pr < 0.5 or float(ld["prop"]) < 1.0:
		_give(who, 0, 0.0, float(d["pump_acc"]), "fuel tank %d" % i)
		d["pump_acc"] = 0.0
	if float(ld["prop"]) < 1.0:
		d["state"] = "empty"
		_send({"k": "dr_open", "i": i, "slot": who, "state": "empty", "first": false})


func _dr_opened_fx(d: Dictionary, first: bool) -> void:
	if first and m.sfx != null:
		m.sfx.play("rs_canister_open", 0.0, 0.05, s._flat(m.player.pos, d["pos"]), 1.0, 120.0)
	d["open_on"] = true


# --- the canisters' look (every machine) ---

# --- the gear on the container's rack (every machine; the host's word on the stock) ---

func _gear_stock(d: Dictionary) -> Dictionary:
	if not d.has("gear"):
		d["gear"] = (GEAR_STOCK[rack_kind(d)] as Dictionary).duplicate() if float(d["dmg"]) >= 0.6 and GEAR_STOCK.has(rack_kind(d)) else {"shield": 0, "sword": 0, "rifle": 0}
	return d["gear"]


func _gear_left(d: Dictionary) -> int:
	var g := _gear_stock(d)
	return int(g["shield"]) + int(g["sword"]) + int(g["rifle"])


func _pilot_model(slot: int) -> MechModel:
	if slot == int(m.player.slot):
		return m.player_model
	for w in Game.wing:
		if int(w.slot) == slot:
			return w.model
	return null


## The hand that gear would go into (0 left, 1 right; 2, 3: that pylon), -1 none: the shield its own side's; a rifle the hand asked for; a sword an empty
## hand first, else the one that isn't the shield's (what it holds is dropped), never the shield's own or one with a sword already.
static func _gear_hand(mo: MechModel, g: String) -> int:
	match g:
		"shield":
			return mo.shield_side
		"rifle_l", "sword_l":
			return 0
		"rifle_r", "sword_r":
			return 1
		"rifle_pl":
			return 2
		"rifle_pr":
			return 3
	var order := [1 - mo.shield_side, mo.shield_side]
	var free := order.filter(func(i: int) -> bool: return not MechV3.hand_item(mo, i) in ["sword", "shield"])
	for i: int in free:
		if MechV3.hand_item(mo, i) == "":
			return i
	return int(free[0]) if not free.is_empty() else -1


## Why this machine can't take that gear ("" it can; what's in the way in that hand is dropped, the Developer 2026-12-22). Any machine
## on the V3 code (all but the old V1 / V2 / T-89 test); the Type-92 needs a shield mount too (MechV3.ASSETS "shield": the A-10, the
## F-16, the J-16 and V3 have none), a Type 87 a machine whose hand gun is one. A custom machine: its base's.
func _gear_block(mo: MechModel, g: String) -> String:
	if mo == null or not MechModel.is_v3(mo.style) or (g == "shield" and mo.style_state.get("v3_shield") == null):
		return "NOT ON THIS MACHINE"
	var h := _gear_hand(mo, g)
	if h >= 2:
		return _pylon_block(mo, h - 2)
	if mo.gun_two_hand and GEAR[g] == "rifle":
		return "NOT WITH A TWO-HANDED GUN"
	if g == "shield" and mo.shield_fitted:
		return "ALREADY FITTED"
	if h < 0:
		return "NO HAND FREE FOR ONE"
	if GEAR[g] == "sword" and MechV3.hand_item(mo, h) == "sword":
		return "A SWORD'S THERE ALREADY"
	if GEAR[g] == "rifle" and not bool(Equipment.gun(Livery.gun_of(mo.livery, h)).get("pylon_rack", false)):
		return "YOUR LOADOUT USES ANOTHER GUN"
	# (your own sword out of its pylon; another player's (the host's check): their model's, never the host's own sword)
	if mo.hand_sword == 0 and ((m.sword != null and m.sword.drawn) if mo == m.player_model else mo.sword_held):
		return "STOW YOUR SWORD FIRST"
	if mo == m.player_model:
		if m.player.part_ratio("l_arm" if h == 0 else "r_arm") <= 0.0:
			return "THAT ARM IS GONE"
		if m.sword != null and MechV3.hand_item(mo, h) not in ["", "hip"] and m.sword.drop_block(h) != "":
			return m.sword.drop_block(h)
	return ""


const NO_GEAR := [[], []]


## Why pylon j can't take a rifle off the rack ("" it can; a Type 87 or a mod's gun already there falls).
func _pylon_block(mo: MechModel, j: int) -> String:
	var load := String(mo.livery.get("pintle", Livery.PINTLE_DEFAULT))
	if Livery.pylon_side(load, j) == "sword":
		return "THAT'S THE SWORD'S PYLON"
	if not MechV3.racks(mo) or not (MechV3.pylon_can_take(mo, j) or MechV3.pylon_has_gun(mo, j)) or Livery.pylon_load("t87" if j == 0 else Livery.pylon_side(load, 0), "t87" if j == 1 else Livery.pylon_side(load, 1)) == "":
		return "CAN'T CARRY A TYPE 87"
	if mo == m.player_model:
		if m.player.part_ratio("l_pintle" if j == 0 else "r_pintle") <= 0.0:
			return "THAT PYLON IS GONE"
		if mo.holstering():
			return "HANDS BUSY"
	return ""




## The supply panel's gear for the open container `d`: [what this machine can take (GEAR's keys, for the controller's quick menu), its
## lines: the key that opens the rack, and what's on it].
func _gear_note(d: Dictionary) -> Array:
	var st := _gear_stock(d)
	var take: Array = []
	for g: String in ["rifle_l", "rifle_r"] if rack_kind(d) == "guns" else ["shield", "sword"]:
		if int(st[GEAR[g]]) > 0 and _gear_block(m.player_model, g) == "":
			take.append(g)
	var has := PackedStringArray()
	for k: String in ["shield", "sword", "rifle"]:
		var n := int(st[k])
		if n > 0:
			has.append("%d %s%s" % [n, {"shield": "SHIELD", "sword": "SWORD", "rifle": "RIFLE"}[k], "S" if n > 1 else ""])
	return [take, [[("QUICK MENU: TAKE GEAR" if PadInput.using else "[%s]  OPEN THE RACK" % KeyBinds.short("gear_shield")) + "   " + ", ".join(has), true]]]


## What to do at a supply container, on the HUD: whole texts, so each can be translated.
static func _drop_note(feet: bool, open: bool, gear: bool) -> String:
	if not open:
		return "STAND STILL TO OPEN IT" if feet else "LAND AND STAND STILL TO OPEN IT"
	if gear:
		return "STAND STILL TO TAKE GEAR" if feet else "LAND AND STAND STILL TO TAKE GEAR"
	return "STAND STILL TO REARM" if feet else "LAND AND STAND STILL TO REARM"


## 7 pressed within OPEN_R of the container `d` (at_it: standing still on the ground there): its rack's panel, or a toast saying why not.
func _rack_key(d: Dictionary, at_it: bool) -> void:
	var why := _rack_why(d, at_it)
	if why == "":
		_rack_panel().open(self, d)
	elif m.hud != null:
		m.hud.toast(why, 2.5)
	if _log and why != "":
		LogBatch.out("RESUPPLY %.1f rack key at container %d refused: %s" % [m.mission_t, int(d["i"]), why])


func _rack_why(d: Dictionary, at_it: bool) -> String:
	if float(d["dmg"]) < 0.6:
		return "RACK SMASHED: NOTHING TO TAKE"
	if not at_it:
		return "STAND STILL TO TAKE GEAR" if on_feet(m.player) else "LAND AND STAND STILL TO TAKE GEAR"
	if String(d["state"]) == "empty":
		return "NOTHING LEFT" + ("" if _cool_note(d) == "" else "   " + _cool_note(d))
	return "" if String(d["state"]) == "open" else "WAIT FOR IT TO OPEN"


var _panel: RackPanel
static var _live: Resupply  # (this mission's, for take_now)
var _rack_d := {}  # the open container the player stands still at ({} none)


func _rack_panel() -> RackPanel:
	if _panel == null or not is_instance_valid(_panel):
		_panel = RackPanel.new()
		m.hud.get_parent().add_child(_panel)
	return _panel


## The controller's quick menu: that gear off the rack the player's at.
static func take_now(g: String) -> void:
	if _live != null and is_instance_valid(_live) and not _live._rack_d.is_empty():
		_live._gear_ask(_live._rack_d, g)


var _gear_held := {}  # action -> held at the last look


## Pressed since the last look (--half-ai: the mission looks every 2nd tick, where is_action_just_pressed misses half of them).
func _gear_pressed(a: String) -> bool:
	if not Swarm.half_on:
		return Input.is_action_just_pressed(a)
	var now := Input.is_action_pressed(a)
	var was: bool = _gear_held.get(a, false)
	_gear_held[a] = now
	return now and not was


func _gear_ask(d: Dictionary, g: String) -> void:
	if int(_gear_stock(d)[GEAR[g]]) <= 0 or _gear_block(m.player_model, g) != "":
		return
	if authority:
		_gear_grant(int(m.player.slot), int(d["i"]), g)
	else:
		Net.send_sortie_ev("rs_gear", {"i": int(d["i"]), "g": g})


## Host: the stock checked, the gear handed over, everyone told.
func _gear_grant(slot: int, i: int, g: String) -> void:
	if i < 0 or i >= drops.size() or drops[i].is_empty() or not g in GEAR:
		return
	var d: Dictionary = drops[i]
	var st := _gear_stock(d)
	var mo := _pilot_model(slot)
	if String(d["state"]) != "open" or int(st[GEAR[g]]) <= 0 or _gear_block(mo, g) != "":
		return
	if not _pilots().any(func(pp): return int(pp[0]) == slot and on_feet(pp[5])):  # (a guest's ask too: not from a hover)
		return
	st[GEAR[g]] = int(st[GEAR[g]]) - 1
	_pod_used(d)
	var h := _gear_hand(mo, g)
	_gear_apply(slot, g, h)
	_send({"k": "gear", "slot": slot, "i": i, "g": g, "h": h, "left": int(st[GEAR[g]])})
	if _log:
		LogBatch.out("RESUPPLY %.1f slot %d took a %s from container %d into the %s (%s left)" % [m.mission_t, slot, g, i, GEAR_AT[h], JSON.stringify(st)])


## The gear into that machine's hand h (on every machine): what was in it falls to the ground.
func _gear_apply(slot: int, g: String, h: int) -> void:
	var mo := _pilot_model(slot)
	if mo == null or not h in [0, 1, 2, 3]:
		return
	var mine: bool = slot == int(m.player.slot)
	var had := MechV3.hand_item(mo, h) if h < 2 else ("rifle" if MechV3.pylon_can_give(mo, h - 2) else ("gun" if MechV3.pylon_has_gun(mo, h - 2) else ""))
	var fell := GearGround.note(m, ("h%d" if h < 2 else "p%d") % (h % 2)) if mine and had != "" else {}  # (what falls can be picked up again)
	if h >= 2:
		MechV3.pylon_rifle(mo, h - 2, true, true)
		if mine and m.weapons != null:
			m.weapons.load_pylon(h - 2)
	elif had != "":
		if mine and m.sword != null:
			m.sword.let_go_hand(h)
		else:
			MechV3.let_go(mo, h)
	if h < 2:
		GearGround.fit(m, slot, GEAR[g], h)
	if mine:
		GearGround.laid(m, fell, h % 2)
	else:
		_ai_fitted(slot, h)
	if m.sfx != null:
		m.sfx.play("rs_canister_open", -4.0, 0.05, 0.0 if mine else mo.global_position.distance_to(m.player_model.global_position), 1.0, 120.0)
	if mine:
		if m.hud != null:
			var got: String = ("%s SHIELD FITTED" % MechV3.shield_name(mo.livery)) if g == "shield" else ("TYPE-79 IN YOUR %s" if GEAR[g] == "sword" else ("TYPE 87 IN YOUR %s" if h < 2 else "TYPE 87 ON YOUR %s")) % String(GEAR_AT[h]).to_upper()
			m.hud.toast(got + ("" if had == "" else "   %s DROPPED" % SwordCqb.ITEM_NAME[had]), 2.5)
		if m.get("cockpit") != null and m.cockpit.dress != null:
			m.cockpit.dress.gesture("sply")  # (a hand on the supply link's switch)


## THE AI WING TAKES RIFLES (the Developer 2026-12-22: "okay do all 3"): a wingman whose hand lost its gun (let go for a pod: gun_lost; its
## shield melted or torn off) takes a Type 87 off a rifle rack: _ai_drops walks it there for that alone, _dr_open_tick hands it over.
## The hand it goes in, -1 none.
static func ai_gun_hand(w) -> int:
	var mo: MechModel = w.model
	if mo == null or not MechModel.is_v3(mo.style) or mo.gun_two_hand or w._long_gun or mo.sword_held or PodCarry.carrying(w):
		return -1
	for i in 2:
		if (bool(w.gun_lost[i]) or (i == mo.shield_side and mo.shield_gone)) and float(w.parts["l_arm" if i == 0 else "r_arm"]) > 0.0 and MechV3.hand_item(mo, i) == "" \
				and bool(Equipment.gun(Livery.gun_of(mo.livery, i)).get("pylon_rack", false)):
			return i
	return -1


func _ai_gun_from(w, d: Dictionary) -> bool:
	return w is Wingman and rack_kind(d) == "guns" and int(_gear_stock(d)["rifle"]) > 0 and ai_gun_hand(w) >= 0


## (host) That AI wingman has a rifle in hand h now: loaded, its hips' spares shared out again.
func _ai_fitted(slot: int, h: int) -> void:
	for w in Game.wing:
		if int(w.slot) == slot and w is Wingman and h < 2:
			w.gun_lost[h] = false
			if h == int(w.shield_arm):
				w.shield_arm = -1
			w.ammo["rifle"][h] = int(w.rmag)
			w.he[h] = int(Weapons.ALT_120["mag"])
			w._reload[h] = 0.0
			w._pool_hip_mags()


static var _pod := {}  # part -> [mesh, its pivot]
static var _pod_atlas: StandardMaterial3D
static var _pod_shell: StandardMaterial3D
static var _pod_flame: StandardMaterial3D


## The pod's parts and materials, loaded once (tools/blender/supply_pod.py).
static var _pod_distance_mat: StandardMaterial3D


static func _pod_load() -> void:
	if not _pod.is_empty():
		return
	var sc := (load(POD_GLB) as PackedScene).instantiate()
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		_pod[String(mi.name)] = [mi.mesh, mi.position]
	sc.free()
	_pod_atlas = _pod_mat_tex(POD_ALBEDO)
	_pod_shell = _pod_mat_tex(POD_SHELL)
	_pod_flame = StandardMaterial3D.new()
	_pod_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pod_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_pod_flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pod_flame.cull_mode = BaseMaterial3D.CULL_DISABLED
	_pod_flame.albedo_color = Color(1.0, 0.62, 0.25, 0.85)


static func _pod_mat_tex(path: String) -> StandardMaterial3D:
	var mt := StandardMaterial3D.new()
	mt.albedo_texture = load(path)
	mt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mt.roughness = 0.75
	return mt


func _pod_part(parent: Node3D, part: String) -> MeshInstance3D:
	var e: Array = _pod[part]
	var mi := MeshInstance3D.new()
	mi.mesh = e[0]
	mi.position = e[1]
	mi.material_override = _pod_shell if part == "shell" or part == "door" else (_pod_flame if part == "flame" else _pod_atlas)
	# A distance mesh inherits all part motion and visibility. Renderer selects range.
	var proxy: Array = _pod.get(part + "_far", [])
	if not proxy.is_empty():
		var distant := MeshInstance3D.new()
		distant.mesh = proxy[0]
		if _pod_distance_mat == null:
			_pod_distance_mat = StandardMaterial3D.new()
			_pod_distance_mat.vertex_color_use_as_albedo = true
			_pod_distance_mat.roughness = 0.8
		distant.material_override = _pod_distance_mat
		var bounds := mi.mesh.get_aabb().merge(distant.mesh.get_aabb())
		mi.custom_aabb = bounds
		distant.custom_aabb = bounds
		distant.visibility_range_begin = 400.0
		mi.visibility_range_end = 400.0
		mi.add_child(distant)
	parent.add_child(mi)
	return mi


func _dr_node(d: Dictionary) -> void:
	if rack_kind(d) == "fuel":
		_fuel_node(d)
		return
	_pod_load()
	var n := Node3D.new()
	var parts := {}
	for part in ["shell", "bay", "thrusters", "rack", "rail", "fairing_l", "fairing_r", "booster", "slide_s", "slide_m", "slide_i"]:
		parts[part] = _pod_part(n, part)
	for part in ["fairing_l", "fairing_r"]:
		(parts[part] as Node3D).visible = false  # (no fairings: the pod flies in itself, _dr_separate)
	_rack_gear(d, parts["rack"])
	var door: MeshInstance3D = _pod_part(n, "door")
	parts["door"] = door
	var door_in: MeshInstance3D = _pod_part(n, "door_in")
	parts["door_in"] = door_in
	var bf := _pod_part(parts["booster"], "flame")  # (the motor's flame)
	bf.position = BOOSTER_AT
	bf.scale = Vector3(1.9 * POD_KXZ, 11.0 * POD_KY, 1.9 * POD_KXZ)
	parts["bflame"] = bf
	var legs: Array = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var lg := _pod_part(n, "leg")
		lg.position = Vector3(c.x * LEG_AT.x, LEG_H0, c.y * LEG_AT.y)
		lg.set_meta("yaw", Basis(Vector3.UP, atan2(-c.y * LEG_AT.y, c.x * LEG_AT.x)))
		lg.basis = (lg.get_meta("yaw") as Basis) * Basis(Vector3(0, 0, 1), LEG_FOLD)
		legs.append(lg)
	d["legs"] = legs
	var fl: Array = []
	for at: Vector3 in RETRO_AT:
		var f := _pod_part(n, "flame")
		f.position = at
		f.visible = false
		fl.append(f)
	d["flames"] = fl
	d["parts"] = parts
	add_child(n)
	d["node"] = n
	n.position = d["pos"]


static var _fuel := {}  # part -> [mesh, its pivot]
static var _fuel_atlas: StandardMaterial3D


func _fuel_part(parent: Node3D, part: String) -> MeshInstance3D:
	if _fuel.is_empty():
		var sc := (load(FUEL_GLB) as PackedScene).instantiate()
		for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
			_fuel[String(mi.name)] = [mi.mesh, mi.position]
		sc.free()
		_fuel_atlas = _pod_mat_tex(FUEL_ALBEDO)
	var e: Array = _fuel[part]
	var mi := MeshInstance3D.new()
	mi.mesh = e[0]
	mi.position = e[1]
	mi.material_override = _pod_flame if part == "flame" else _fuel_atlas
	# A distance mesh inherits all part motion and visibility. Renderer selects range.
	var proxy: Array = _fuel.get(part + "_far", [])
	if not proxy.is_empty():
		var distant := MeshInstance3D.new()
		distant.mesh = proxy[0]
		if _pod_distance_mat == null:
			_pod_distance_mat = StandardMaterial3D.new()
			_pod_distance_mat.vertex_color_use_as_albedo = true
			_pod_distance_mat.roughness = 0.8
		distant.material_override = _pod_distance_mat
		var bounds := mi.mesh.get_aabb().merge(distant.mesh.get_aabb())
		mi.custom_aabb = bounds
		distant.custom_aabb = bounds
		distant.visibility_range_begin = 400.0
		mi.visibility_range_end = 400.0
		mi.add_child(distant)
	parent.add_child(mi)
	return mi


func _fuel_node(d: Dictionary) -> void:
	_pod_load()  # (the flame's material)
	var n := Node3D.new()
	var parts := {}
	for part in ["tank", "thrusters", "fairing_l", "fairing_r", "booster"]:
		parts[part] = _fuel_part(n, part)
	for part in ["fairing_l", "fairing_r"]:
		(parts[part] as Node3D).visible = false  # (no fairings: the tank flies in itself, _dr_separate)
	var bf := _fuel_part(parts["booster"], "flame")
	bf.position = FUEL_BOOSTER_AT
	d["bflame_k"] = Vector3(2.8, 15.0, 2.8)
	bf.scale = d["bflame_k"]
	parts["bflame"] = bf
	# (the arm: each part a child of the one before, placed off its pivot's rest position)
	var chain: Array = []
	var parent: Node3D = n
	var prev := Vector3.ZERO
	for part in ["arm_t", "arm_a", "arm_b", "arm_bx", "arm_n"]:
		var mi := _fuel_part(parent, part)
		var piv: Vector3 = (_fuel[part] as Array)[1]
		mi.position = piv - prev
		prev = piv
		parent = mi
		chain.append(mi)
	d["arm"] = chain
	d["arm_bx0"] = (chain[3] as Node3D).position
	var legs: Array = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var lg := _fuel_part(n, "leg")
		lg.position = Vector3(c.x * FUEL_LEG_AT.x, LEG_H0, c.y * FUEL_LEG_AT.y)
		lg.set_meta("yaw", Basis(Vector3.UP, atan2(-c.y * FUEL_LEG_AT.y, c.x * FUEL_LEG_AT.x)))
		lg.basis = (lg.get_meta("yaw") as Basis) * Basis(Vector3(0, 0, 1), LEG_FOLD)
		legs.append(lg)
	d["legs"] = legs
	var fl: Array = []
	for at: Vector3 in FUEL_RETRO_AT:
		var f := _fuel_part(n, "flame")
		f.position = at
		f.visible = false
		fl.append(f)
	d["flames"] = fl
	d["parts"] = parts
	add_child(n)
	d["node"] = n
	n.position = d["pos"]


## The TSF's back, where the nozzle couples (the node space): the top of its back pack off the torso, else over its middle.
func _fuel_port(slot: int) -> Variant:
	var mo := _pilot_model(slot)
	if mo != null and is_instance_valid(mo) and mo.torso != null and is_instance_valid(mo.torso) and mo.is_inside_tree():
		var tb: Basis = mo.torso.global_basis
		return mo.torso.global_position + tb.y.normalized() * 4.4 + tb.z.normalized() * 2.0
	for pp in _pilots():
		if int(pp[0]) == slot:
			return (pp[1] as Vector3) + Vector3(0, 13.0, 0)
	return null


## The arm (every machine): folded on the top, or reaching for the coupled pilot's back. The pose: the turret's yaw, each
## boom's pitch above level (phi), the stage's slide; a two-bone reach with the second boom's length free (the stage) so the
## elbow keeps a good angle, the nozzle hanging straight down onto the port. Unfolding: the second boom swings up and over
## first, then the turret turns and the first boom rises, the stage slides out last.
func _fuel_arm(d: Dictionary, dt: float) -> void:
	var chain: Array = d.get("arm", [])
	var n: Node3D = d.get("node")
	if chain.is_empty() or n == null:
		return
	var slot := int(d.get("arm_slot", -1))
	var k := move_toward(float(d.get("arm_k", 0.0)), 1.0 if slot >= 0 else 0.0, dt / ARM_T)
	if slot < 0 and k <= 0.0 and float(d.get("arm_k", -1.0)) == 0.0:
		return  # (folded away and staying so)
	d["arm_k"] = k
	if slot >= 0:
		var port = _fuel_port(slot)
		if port != null:
			var tl: Vector3 = n.global_transform.affine_inverse() * (port as Vector3)
			var rel: Vector3 = tl - ((_fuel["arm_t"] as Array)[1] as Vector3)
			var hh := Vector2(rel.x, rel.z).length()
			var hf := sqrt(maxf(hh * hh - ARM_BX * ARM_BX, 0.01))
			var yaw := atan2(-rel.x, -rel.z) + atan2(ARM_BX, hf)
			var sh_y: float = ((_fuel["arm_a"] as Array)[1] as Vector3).y - ((_fuel["arm_t"] as Array)[1] as Vector3).y
			var v := rel.y + ARM_NOZ + 0.05 - sh_y
			var dd := Vector2(hf, v).length()
			var lb := clampf(dd - ARM_LA * 0.55, ARM_LB, ARM_LB + ARM_EXT)
			var pa := atan2(v, hf)
			var pb := pa
			if dd < ARM_LA + lb:
				var cb := clampf((ARM_LA * ARM_LA + dd * dd - lb * lb) / (2.0 * ARM_LA * dd), -1.0, 1.0)
				pa = atan2(v, hf) + acos(cb)
				var el := Vector2(cos(pa), sin(pa)) * ARM_LA
				pb = atan2(v - el.y, hf - el.x)
			d["arm_goal"] = [yaw, pa, pb, lb - ARM_LB]
	var g: Array = d.get("arm_goal", [0.0, 0.0, PI, 0.0])
	var kb := _sm(k, 0.0, 0.5)
	var ky := _sm(k, 0.2, 0.7)
	var ka := _sm(k, 0.3, 0.8)
	var ke := _sm(k, 0.7, 1.0)
	var pa2 := lerpf(0.0, float(g[1]), ka)
	var pb2 := lerpf(PI, float(g[2]), kb)
	var pn2 := lerpf(PI, -PI * 0.5, kb)
	(chain[0] as Node3D).rotation = Vector3(0, lerp_angle(0.0, float(g[0]), ky), 0)
	(chain[1] as Node3D).rotation = Vector3(pa2, 0, 0)
	(chain[2] as Node3D).rotation = Vector3(pb2 - pa2, 0, 0)
	(chain[3] as Node3D).position = (d["arm_bx0"] as Vector3) + Vector3(0, 0, -float(g[3]) * ke)
	(chain[4] as Node3D).rotation = Vector3(pn2 - pb2, 0, 0)


## The weapons on the rack (children of it: they come out with it). Two kinds of container (the Developer 2026-11-21: "it
## wouldn't fit it all, it's either a melee loadout, or a rack of guns"), every other one of a salvo (rack_kind):
##   "melee"  the Type-92 to the left, two Type-79s to the right: GEAR_STOCK, [7] / [8]
##   "guns"   six Type-87s standing in a row, each with a loaded magazine: [7] into the left hand, [8] the right (2026-12-22)
## Both hold the tray of magazines and the propellant as before (CANISTER_LOAD). The rack-local frame: the container's own,
## less the rack's pivot (z 2.42 m).
## The swords shown a little short of the hand's (x1.2, not sword_scale's 1.4: a 14.6 m blade won't stand in a 15 m box).
const RACK_SWORD_K := 1.2
const RACK_RIFLE_K := 0.62  # (MechModel.RIFLE_MESH_SCALE)
const RACK_Z := 2.42
const RACK_FLOOR := 1.45
static var _rack_shield: Mesh
static var _rack_shield_mat: Material


static func rack_kind(d: Dictionary) -> String:
	if String(d.get("kind", "")) != "":
		return String(d["kind"])  # ("fuel")
	return "melee" if int(d["i"]) % 2 == 1 else "guns"


## Its rack's name for the panel and the map.
static func _rack_name(d: Dictionary) -> String:
	if rack_kind(d) == "fuel":
		return "FUEL"
	return "SMASHED" if float(d.get("dmg", 1.0)) < 0.6 else ("RIFLE RACK" if rack_kind(d) == "guns" else "MELEE RACK")


## What a landed one holds (its kind's; a hard landing's share).
static func _dr_load(d: Dictionary, dmg: float) -> Dictionary:
	if rack_kind(d) == "fuel":
		return {"mags": 0, "shells": 0.0, "prop": FUEL_LOAD * dmg}
	return {"mags": int(round(CANISTER_LOAD["mags"] * dmg)), "shells": float(CANISTER_LOAD["shells"]) * dmg, "prop": float(CANISTER_LOAD["prop"]) * dmg}


func _rack_gear(d: Dictionary, rack: Node3D) -> void:
	if rack_kind(d) == "guns":
		var rf: Array = WeaponMeshes.t87()
		var rifles: Array = []
		for k in 6:
			var r_ := MeshInstance3D.new()
			r_.mesh = rf[0]
			r_.material_override = rf[1]
			r_.basis = Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)).scaled(Vector3.ONE * RACK_RIFLE_K)
			r_.position = Vector3(-2.5 + k * 1.0, RACK_FLOOR + 5.39 * RACK_RIFLE_K, 0.9 - RACK_Z)
			rack.add_child(r_)
			rifles.append(r_)
		d["rack_gear"] = {"rifle": rifles}
		return
	if _rack_shield == null:
		var root := (load(MechV3.SHIELD_GLB) as PackedScene).instantiate()
		var smi := root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_rack_shield = smi.mesh
		_rack_shield_mat = smi.get_active_material(0)
		root.free()
	var sh := MeshInstance3D.new()
	sh.mesh = _rack_shield
	sh.material_override = _rack_shield_mat
	sh.position = Vector3(-1.05, RACK_FLOOR + 4.38, 0.75 - RACK_Z)
	rack.add_child(sh)
	var sw: Array = MechV3.sword()
	var swords: Array = []
	for x in [1.75, 2.6]:
		var s_ := MeshInstance3D.new()
		s_.mesh = sw[0]
		s_.material_override = sw[1]
		s_.scale = Vector3.ONE * RACK_SWORD_K
		s_.position = Vector3(x, RACK_FLOOR + 1.37 * RACK_SWORD_K, 0.1 - RACK_Z)
		rack.add_child(s_)
		swords.append(s_)
	d["rack_gear"] = {"shield": [sh], "sword": swords}


## The rack shows what's left on it (the host's word on the stock, every machine).
func _rack_show(d: Dictionary) -> void:
	var rg: Dictionary = d.get("rack_gear", {})
	if rg.is_empty():
		return
	var st := _gear_stock(d)
	for what in rg:
		var ns: Array = rg[what]
		for j in ns.size():
			(ns[j] as Node3D).visible = j < int(st[what])


## The legs: folded till it's righted itself off the fairings, then down (a smashed one comes down with them half out).
func _dr_legs(d: Dictionary, dt: float) -> void:
	var st := String(d["state"])
	var want := 0.0 if st in ["queued", "flight"] or (st in ["retro", "fall"] and float(d["turn"]) < 0.7) else 1.0
	if float(d["dmg"]) < 0.6 and st in ["landed", "open", "empty"]:
		want = minf(float(d.get("leg_k", 0.0)), 1.0)
	var k := move_toward(float(d.get("leg_k", 0.0)), want, dt / LEG_T)
	if is_equal_approx(k, float(d.get("leg_k", -1.0))):
		return
	d["leg_k"] = k
	var a := LEG_FOLD * (1.0 - smoothstep(0.0, 1.0, k))
	for lg: Node3D in d.get("legs", []):
		lg.basis = (lg.get_meta("yaw") as Basis) * Basis(Vector3(0, 0, 1), a)


## The fairings and the motor off: they go on as loose pieces, thrown out to the sides (every machine, only a look).
const FAIR_THROW := 45.0  # m/s the clamshell halves are blown out sideways (was 17: they came down by the container)


func _dr_separate(d: Dictionary) -> void:
	var n: Node3D = d.get("node")
	if n == null:
		return
	var parts: Dictionary = d["parts"]
	(parts["bflame"] as Node3D).visible = false
	var v: Vector3 = d["vel"]
	var x := n.global_basis.x.normalized()
	var deb: Array = d["debris"]
	# (NO FAIRINGS, the Developer's playtest 2026-11-22: "why do the fairings float down to the ground so slowly, just dont have
	# them have the pods fly in themselves": the container flies in bare (_dr_node / _fuel_node hide the halves); only the
	# motor comes off, dropped straight down and back, no upward kick)
	for e: Array in [["booster", -v.normalized() * 22.0 + v * 0.5, Vector3(0.9, 0.3, 0.2)]]:
		var pn: Node3D = parts[e[0]]
		pn.reparent(self, true)
		deb.append({"n": pn, "v": e[1], "w": e[2], "t": 0.0})
	d["q0"] = n.global_basis.get_rotation_quaternion()
	d["turn"] = 0.0


func _dr_debris(d: Dictionary, dt: float) -> void:
	var deb: Array = d["debris"]
	for i in range(deb.size() - 1, -1, -1):
		var e: Dictionary = deb[i]
		var pn: Node3D = e["n"]
		e["t"] = float(e["t"]) + dt
		var v: Vector3 = e["v"]
		v.y -= 9.8 * dt
		v *= 1.0 - minf(0.12 * dt, 1.0)
		e["v"] = v
		pn.position += v * dt
		var w: Vector3 = e["w"]
		pn.rotate(w.normalized(), w.length() * dt)
		if float(e["t"]) > 12.0 or pn.position.y < Terrain.height(pn.position.x, pn.position.z) - 3.0:
			pn.queue_free()
			deb.remove_at(i)


## Tests: --rs-watch: a camera on the ground by the first drop's aim, following it down (captures of the whole sequence).
var _watch_cam: Camera3D
static var _watch := "--rs-watch" in OS.get_cmdline_user_args()


func _watch_tick(d: Dictionary) -> void:
	if int(d["i"]) != int(get_meta("gt_i", 0)) or String(d["state"]) == "queued":
		return
	if _watch_cam == null:
		_watch_cam = Camera3D.new()
		_watch_cam.fov = 50.0
		_watch_cam.far = 9000.0
		_watch_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		m.world_vp.add_child(_watch_cam)  # (the world's viewport: run with the chase view, --chase, and --nohud)
	var c: Vector3 = d["c"]
	var at := Vector3(c.x + 42.0, 0.0, c.z - 58.0)
	at.y = Terrain.height(at.x, at.z) + 9.0
	var tgt: Vector3 = d["pos"] + Vector3(0, 5, 0)
	if _fuel_test and String(d["state"]) in ["landed", "open", "empty"] and d.get("node") != null:  # (the arm's side, the machine under it)
		at = (d["pos"] as Vector3) + (d["node"] as Node3D).global_basis * Vector3(30.0, 17.0, -4.0)
		tgt = (d["pos"] as Vector3) + (d["node"] as Node3D).global_basis * Vector3(0.0, 11.0, -5.5)
	elif _gear_test and String(d["state"]) in ["landed", "open", "empty"] and d.get("node") != null:  # (the door's side, the machine beside it)
		at = (d["pos"] as Vector3) + (d["node"] as Node3D).global_basis * Vector3(-27.0, 10.0, -22.0)
		tgt = (d["pos"] as Vector3) + (d["node"] as Node3D).global_basis * Vector3(0.0, 7.0, -5.0)
	_watch_cam.look_at_from_position(at - Game.origin, tgt - Game.origin, Vector3.UP)
	_watch_cam.make_current()


## Tests: --rs-bay-test: the player stood still in the first frame bay once the frames are up (a pauldron rack's refill, list item 32).
static var _bay_test := "--rs-bay-test" in OS.get_cmdline_user_args()


## Tests: --rs-gear-test: the first sound container opens by itself once landed, the player beside it, then the shield and a
## sword are taken (a forced repro of the pickup).
static var _gear_test: bool = Array(OS.get_cmdline_user_args()).any(func(a): return String(a).begins_with("--rs-gear-test"))
static var _gear_test_kind: String = String(Array(OS.get_cmdline_user_args()).filter(func(a): return String(a).begins_with("--rs-gear-test=")).front() if Array(OS.get_cmdline_user_args()).any(func(a): return String(a).begins_with("--rs-gear-test=")) else "=").split("=")[1]  # (melee | guns: that kind's container)


## --rs-gear-keys (with --rs-gear-test): the rack panel worked with the real key and mouse, as a player does (GEAR_TEST), each step's
## outcome logged (--rs-gear-shots=<dir>, windowed: a picture of each, and of the drag half way); --rs-gear-keys=drop: H + a button held;
## --rs-gear-keys=none: nothing taken (an MP check's host, the guest pressing).
static var _gear_keys: String = _test_arg("--rs-gear-keys", "on")
static var _gear_shots: String = _test_arg("--rs-gear-shots")
## [from, to] a drag on the panel (RackPanel's places); a key; "L" / "R": H + that button, held. One each GEAR_TEST_STEP s.
const GEAR_TEST := {
	"melee": [KEY_7, ["r_shield", "p0"], ["r_shield", "shield"], ["r_sword", "gun"], ["gun", "shield"], ["gun", "p0"], ["gun", "out"], ["r_sword", "gun"], ["shield", "out"],
		["gun", "shield"], ["p0", "gun"], ["shield", "p1"], ["p1", "p0"], ["gun", "shield"], ["p0", "out"], KEY_W],
	"guns": [KEY_7, ["r_rifle", "p0"], ["p0", "out"], ["h0", "p0"], ["p1", "h0"], ["h0", "out"], ["p0", "p1"], ["r_rifle", "p0"], ["h1", "h0"], ["r_rifle", "h1"], ["h0", "h1"], ["h1", "out"], ["p1", "h1"], KEY_ESCAPE],
	# (--rs-gear-keys=swap: rifle for rifle, hands and pylons; the left hand's 777 rounds and the left pylon's 1234 followed about)
	"blades": [KEY_7, ["r_shield", "shield"], ["r_sword", "gun"], KEY_ESCAPE, "R", "R", "L", "L"],  # (melee: both dropped, both taken back up)
	# (--rs-gear-keys=mod with --pylon-gun=<id>: a mod's gun on each pylon falls for a rifle from a hand, from the other pylon, off the rack)
	"mod": [KEY_7, ["r_rifle", "p0"], ["p0", "p1"], ["r_rifle", "p0"], KEY_ESCAPE], "mod_hand": [KEY_7, "", "", "", ["h0", "p0"], ["h1", "p1"], ["p0", "h0"], KEY_ESCAPE],
	"swap": [KEY_7, ["h0", "h1"], ["h1", "h0"], ["r_rifle", "p1"], ["h0", "p1"], ["p1", "p0"], ["p0", "h1"], ["p0", "out"], KEY_ESCAPE]}
const GEAR_TEST_DROP := ["L", "R"]
const GEAR_TEST_PICK := ["L", "", "L", "R", "L", "", "R", "", "R"]  # (--rs-gear-keys=pick: dropped, taken back up; the 4th: both on the ground, 5th, 7th: each taken; =pick_mate, a guest beside a host on =drop_l: the host's taken)
const GEAR_TEST_STEP := 1.25


## A test flag's value: "--k=v" v, a bare "--k" `bare`, none "".
static func _test_arg(k: String, bare := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == k:
			return bare
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return ""


## A real key (code) or mouse button (-code) event: down `since` 0, up `held` s after.
func _test_press(code: int, since: float, held: float, dt: float) -> void:
	var down := since >= 0.0 and since < dt
	if not down and not (since >= held and since < held + dt):
		return
	var ev: InputEvent
	if code < 0:
		ev = InputEventMouseButton.new()
		ev.button_index = -code
	else:
		ev = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


## The mouse to a place on the rack panel (its button down / up there), as real events in the window.
func _test_mouse(id: String, button: int) -> void:
	var pn := _rack_panel()
	var at: Vector2 = pn.get_viewport().get_screen_transform() * pn.get_global_transform_with_canvas() * pn.spot(id)
	var ev: InputEventMouse = InputEventMouseMotion.new() if button < 0 else InputEventMouseButton.new()
	ev.position = at
	ev.global_position = at
	if button >= 0:
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = button == 1
	Input.parse_input_event(ev)


func _gear_test_tick(d: Dictionary, dt: float) -> void:
	if not String(d["state"]) in ["landed", "open"] or float(d["dmg"]) < 0.6 or bool(get_meta("gt_done", false)) or (has_meta("gt_i") and int(get_meta("gt_i")) != int(d["i"])):
		return
	if _gear_test_kind != "" and rack_kind(d) != _gear_test_kind:
		return
	set_meta("gt_i", int(d["i"]))
	var t := float(get_meta("gt_t", 0.0)) + dt
	set_meta("gt_t", t)
	var at: Vector3 = d["pos"]
	var bs: Basis = (d["node"] as Node3D).global_basis if d.get("node") != null else Basis()
	var by := at + bs * Vector3(13.0, 0.0, 7.0 if authority else (1.0 if _gear_keys == "pick_mate" else -3.0))  # (to its side: the face and the rack in the open; a guest beside the host)
	if _gear_keys == "pick_mate":
		for q: Dictionary in GearGround.items.values():
			if int(q["slot"]) != int(m.player.slot):
				by = q["p"]  # (stood by the host's)
	if _gear_shots != "" and t > 4.0 and not GearGround.items.is_empty():
		by = (GearGround.items.values()[-1]["p"] as Vector3) + Basis(Vector3.UP, m.player.yaw) * Vector3(3.0, 0.0, 26.0)  # (a picture of it: just ahead)
	m.player.pos = Vector3(by.x, Terrain.height(by.x, by.z), by.z)
	m.player.vel = Vector3.ZERO
	if String(d["state"]) == "landed" and t > 2.0:
		d["state"] = "open"
		_dr_opened_fx(d, true)
	if _gear_keys != "":
		if _gear_keys != "none":
			m.player.input_enabled = true  # (off in a test run: main.gd)
		if t >= 2.5 and not has_meta("gt_r"):
			set_meta("gt_r", true)
			m.weapons.main_barrel(m.weapons.guns["arms"][0])["left"] = 777
			if MechV3.pylon_can_give(m.player_model, 0):
				m.weapons.main_barrel(m.weapons.guns["pintles"][0])["left"] = 1234
		var steps: Array = [] if _gear_keys == "none" else (GEAR_TEST_DROP if _gear_keys == "drop" else (GEAR_TEST_PICK if _gear_keys == "pick" else (["L"] if _gear_keys == "drop_l" else (["", "L", "", "L", "", "L"] if _gear_keys == "pick_mate" else GEAR_TEST[_gear_keys if GEAR_TEST.has(_gear_keys) else rack_kind(d)]))))
		var k := int((t - 3.0) / GEAR_TEST_STEP) if t >= 3.0 else -1
		var u := t - 3.0 - k * GEAR_TEST_STEP
		var past := func(x: float) -> bool: return u >= x and u - dt < x
		if k >= 0 and k < steps.size():
			var e = steps[k]
			if e is Array:
				var sh := "h%d" % m.player_model.shield_side
				var ids: Array = (e as Array).map(func(q: String) -> String: return sh if q == "shield" else ("h%d" % (1 - m.player_model.shield_side) if q == "gun" else q))
				if past.call(0.0) or past.call(0.35):
					_test_mouse(ids[0] if u < 0.3 else ids[1], -1)
				if past.call(0.1):
					_test_mouse(ids[0], 1)
				if past.call(0.6):
					_gear_test_shot("%02d_drag" % k)
				if past.call(0.75):
					_test_mouse(ids[1], 0)
			elif e is String and e == "":
				pass
			elif e is String:
				_test_press(KEY_H, u - 0.05, 1.05, dt)
				_test_press(-MOUSE_BUTTON_LEFT if e == "L" else -MOUSE_BUTTON_RIGHT, u - 0.15, 0.85, dt)
			else:
				_test_press(int(e), u - 0.1, 0.15, dt)
		if past.call(1.15) and k >= 0 and (k < steps.size() or (_gear_keys == "none" and k < 24)):
			var hands := func(mo: MechModel) -> String:
				var py := func(q: int) -> String: return "rifle" if MechV3.pylon_can_give(mo, q) else ("empty" if MechV3.pylon_can_take(mo, q) else "other")
				return "L %s, R %s, pylons %s / %s" % [MechV3.hand_item(mo, 0), MechV3.hand_item(mo, 1), py.call(0), py.call(1)]
			var others := ""  # (MP: the other humans' machines as this PC has them)
			var rem = m.get("remotes")
			for sl in (rem as Dictionary).keys() if rem is Dictionary else []:
				var rm: MechModel = _pilot_model(int(sl))
				if rm != null:
					others += " | slot %d here: %s" % [int(sl), hands.call(rm)]
			var w = m.weapons
			var rounds := []
			for g in w.guns["arms"] + w.guns["pintles"]:
				rounds.append("%d+%dx%d" % [int(w.main_barrel(g).get("left", 0)), int(w.main_barrel(g).get("spare", 0)), int(w.main_barrel(g).get("mag", 0))])
			others += " | ground: %s, hint %s" % [GearGround.items.values().map(func(q: Dictionary) -> String: return "%s %d %.0f m%s" % [q["k"], q["l"], s._flat(q["p"], m.player.pos), "" if q["node"] != null else " NO NODE"]), JSON.stringify(m.hud.pod_hint)] + (" plates %d" % m.shield.plates if m.shield != null else "")
			LogBatch.out("GEARTEST %d %s: %s, rounds %s, left %s, panel %s, trigger %s, toast %s%s" % [k, steps[k] if k < steps.size() else "-", hands.call(m.player_model), " ".join(PackedStringArray(rounds)), JSON.stringify(_gear_stock(d)),
				_panel != null and _panel.is_open, m.player.input_enabled, JSON.stringify(m.hud.haf_msg if m.hud.haf_msg_t > 0.0 else ""), others])
			_gear_test_shot("%02d_done" % k)
		return
	if t > 9.0 and int(_gear_stock(d)["shield"]) == 1:
		_gear_grant(int(m.player.slot), int(d["i"]), "shield")
	if t > 12.0 and int(_gear_stock(d)["sword"]) == 2:
		_gear_grant(int(m.player.slot), int(d["i"]), "sword")
		set_meta("gt_done", true)


func _gear_test_shot(nm: String) -> void:
	if _gear_shots != "" and DisplayServer.get_name() != "headless":
		get_tree().root.get_texture().get_image().save_png(_gear_shots.path_join("%s_%s.png" % [MechModel.player_style(), nm]))  # (the window: the HUD over the world's viewport)


## Tests: --rs-fuel-test (with a debug scene whose drop is "kind": "fuel", and --rs-drain): the player stood still beside the
## first fuel tank down, its back to it, till it's full.
static var _fuel_test := "--rs-fuel-test" in OS.get_cmdline_user_args()


func _fuel_test_tick(d: Dictionary, dt: float) -> void:
	if rack_kind(d) != "fuel" or not String(d["state"]) in ["landed", "open", "empty"] or float(d["dmg"]) < 0.6 or (has_meta("gt_i") and int(get_meta("gt_i")) != int(d["i"])):
		return
	set_meta("gt_i", int(d["i"]))
	var bs: Basis = (d["node"] as Node3D).global_basis if d.get("node") != null else Basis()
	var by: Vector3 = (d["pos"] as Vector3) + bs * Vector3(0.0, 0.0, -10.5)
	m.player.pos = Vector3(by.x, Terrain.height(by.x, by.z), by.z)
	m.player.vel = Vector3.ZERO


## Tests: --rs-pod-test[=smashed]: the player stood still beside the first ammunition container down (or the first one smashed),
## nothing else done for it: the opening and the load are the game's own (_dr_open_tick). --rs-pod-fail: every retro dead.
static var _pod_test: String = String((Array(OS.get_cmdline_user_args()).filter(func(a): return String(a).begins_with("--rs-pod-test")) + [""]).front())


func _pod_test_tick(d: Dictionary) -> void:
	if not authority or rack_kind(d) == "fuel" or not String(d["state"]) in ["landed", "open", "empty"] or (has_meta("gt_i") and int(get_meta("gt_i")) != int(d["i"])):
		return
	if (float(d["dmg"]) < 0.6) != _pod_test.ends_with("=smashed"):
		return
	set_meta("gt_i", int(d["i"]))
	var by: Vector3 = (d["pos"] as Vector3) + Vector3(OPEN_R - 3.0, 0.0, 0.0)
	m.player.pos = Vector3(by.x, Terrain.height(by.x, by.z), by.z)
	m.player.vel = Vector3.ZERO


func _dr_visual(d: Dictionary, dt: float) -> void:
	_dr_debris(d, dt)
	if _pod_test != "":
		_pod_test_tick(d)
	if _fuel_test:
		_fuel_test_tick(d, dt)
	if _gear_test:
		_gear_test_tick(d, dt)
	if _watch:
		_watch_tick(d)
	var n: Node3D = d.get("node")
	if n == null:
		return
	var st := String(d["state"])
	if st == "burned":
		if not (d["debris"] as Array).is_empty() or String(d.get("gone", "")) == "":
			d["gone"] = "y"
		n.queue_free()
		d["node"] = null
		return
	var p: Vector3 = d["pos"]
	if n.position != p:
		n.position = p
	_dr_legs(d, dt)
	var upright := Basis(Vector3.UP, float(d["yaw"]) if d.has("yaw") else deg_to_rad(float(int(d["i"]) * 97 % 360)))
	match st:
		"flight":
			var v: Vector3 = d["vel"]
			if v.length() > 0.5:
				var dir := v.normalized()
				var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
				n.basis = Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI * 0.5)  # (+Y along the motion: nose first)
			var f: Node3D = (d["parts"] as Dictionary)["bflame"]
			var bk: Vector3 = d.get("bflame_k", Vector3(1.9 * POD_KXZ, 11.0 * POD_KY, 1.9 * POD_KXZ))
			f.scale = Vector3(bk.x, bk.y * (1.0 + sin(float(m.mission_t) * 37.0) * 0.18), bk.z)
		"retro", "fall":
			# (righting itself off the fairings; a dead retro's still turning when it hits)
			d["turn"] = minf(float(d["turn"]) + dt / SEP_TURN, 1.0)
			var q: Quaternion = (d["q0"] as Quaternion).slerp(upright.get_rotation_quaternion(), smoothstep(0.0, 1.0, float(d["turn"])))
			n.basis = Basis(q)
			var lit := bool(d["lit"]) and st == "retro"
			var fl: Array = d["flames"]
			var on := 2 if int(d["fail"]) == 1 else 4
			var flick := 0.8 + 0.2 * sin(float(m.mission_t) * 41.0 + float(d["i"]))
			for j in fl.size():
				var ff: Node3D = fl[j]
				ff.visible = lit and j < on
				ff.scale = Vector3(0.3 * POD_KXZ, 5.5 * POD_KY * flick, 0.3 * POD_KXZ)
			if lit:
				var g := Terrain.height(p.x, p.z)
				d["smoke_t"] = float(d["smoke_t"]) - dt
				if p.y - g < 40.0 and float(d["smoke_t"]) <= 0.0:
					d["smoke_t"] = 0.12
					var al = Game.allies
					if al != null and al._smoke != null:
						al._smoke.emit(Vector3(p.x, g + 1.0, p.z), al._t, 6.0, 4.0, 10.0, Color(0.62, 0.57, 0.5, 0.5))
		"landed", "open", "empty":
			if not d.has("stood"):
				d["stood"] = true
				for ff: Node3D in d["flames"]:
					ff.visible = false
				var lean := 0.0 if float(d["dmg"]) >= 0.9 else (0.07 if float(d["dmg"]) >= 0.6 else 0.2)
				n.basis = upright * Basis(Vector3(0, 0, 1), lean)
			_rack_show(d)
			if d.has("arm"):
				_fuel_arm(d, dt)
			elif bool(d["open_on"]) and float(d["open_k"]) < 1.0:
				d["open_k"] = minf(float(d["open_k"]) + dt / OPEN_T, 1.0)
				var dk: float = smoothstep(0.0, 1.0, float(d["open_k"]))
				var ps: Dictionary = d["parts"]
				(ps["door"] as Node3D).position = ((_pod["door"] as Array)[1] as Vector3) + Vector3(0, 0, -DOOR_OUT * dk)
				(ps["door_in"] as Node3D).position = ((_pod["door_in"] as Array)[1] as Vector3) + Vector3(0, 0, -DOOR_OUT * dk)
				(ps["slide_i"] as Node3D).position = Vector3(0, 0, -DOOR_OUT * dk)
				(ps["slide_m"] as Node3D).position = Vector3(0, 0, -DOOR_OUT * 0.5 * dk)
				var rk0: Vector3 = (_pod["rack"] as Array)[1]
				(ps["rack"] as Node3D).position = rk0 + Vector3(0, 0, -DOOR_OUT * dk)
				(ps["rail"] as Node3D).position = rk0 + Vector3(0, 0, -DOOR_OUT * 0.5 * dk)


func _dr_impact(d: Dictionary) -> void:
	var at: Vector3 = d["pos"]
	var hard := float(d["dmg"]) < 0.6
	if m.sfx != null:
		m.sfx.play("rs_canister_crash" if hard else "rs_canister_land", 2.0 if hard else 0.0, 0.05, s._flat(m.player.pos, at), 1.0, 160.0)
	if Game.gore != null:
		Game.gore.dirt(at, 3.0 if hard else 1.6, 10 if hard else 5)
		if hard:
			Game.gore.crater(at, 3.0)


## In flight: the motor's smoke trail, so a salvo's arcs read in the sky (Allies' smoke ring: no nodes).
func _dr_trail(d: Dictionary, p: Vector3, dt: float) -> void:
	d["smoke_t"] = float(d["smoke_t"]) - dt
	if float(d["smoke_t"]) > 0.0:
		return
	d["smoke_t"] = 0.09
	var al = Game.allies
	if al != null and al._smoke != null:
		var back: Vector3 = d["vel"] * 0.09  # (a puff every few metres of the way: a solid trail, not dots)
		for j in 4:
			al._smoke.emit(p - back * (float(j) / 4.0), al._t, 5.0, 3.0, 11.0, Color(0.85, 0.83, 0.78, 0.6))


func _dr_beacon(d: Dictionary, dt: float) -> void:
	if String(d["state"]) == "empty":
		return
	d["smoke_t"] = float(d["smoke_t"]) - dt
	if float(d["smoke_t"]) > 0.0:
		return
	d["smoke_t"] = 0.45
	if d.has("placed"):
		# (there all mission: thinner, only from near, no strobe or tone; none while it's empty)
		d["smoke_t"] = 0.9
		if Game.allies != null and Game.allies._smoke != null and s._flat(m.player.pos, d["pos"]) < POD_SMOKE_R:
			Game.allies._smoke.emit((d["pos"] as Vector3) + Vector3(randf_range(-1, 1), 2.0, randf_range(-1, 1)), Game.allies._t, 9.0, 3.0, 16.0, Color(0.35, 0.8, 0.3, 0.6))
		return
	var al = Game.allies
	if al != null and al._smoke != null:
		var at: Vector3 = d["pos"]
		al._smoke.emit(at + Vector3(randf_range(-1, 1), 2.0, randf_range(-1, 1)), al._t, 9.0, 3.0, 16.0, Color(0.35, 0.8, 0.3, 0.6))
		if fmod(m.mission_t, 1.2) < 0.5:
			al._glow.emit(at + Vector3(0, 3.0, 0), al._t, 0.25, 1.2, 2.2, Color(1.0, 0.25, 0.15, 1.0))
	if m.sfx != null and s._flat(m.player.pos, d["pos"]) < 500.0 and fmod(m.mission_t, 4.0) < 0.5:
		m.sfx.play("rs_beacon", -10.0, 0.0, s._flat(m.player.pos, d["pos"]), 1.0, 60.0)


var _meshes := {}


func _frame_base(n: int) -> Mesh:
	var key := "base%d" % n
	if not _meshes.has(key):
		_meshes[key] = Meshes.frame_base(n)
	return _meshes[key]


## For main._warmup: the reloading frame's material (on its arm) and the bay lamps' (made at the deploy).
func warm_items() -> Array:
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.8, 0.8)
	_pod_load()
	var out := [[_mesh("arm"), _mat], [bm, lm], [(_pod["shell"] as Array)[0], _pod_shell], [(_pod["rack"] as Array)[0], _pod_atlas], [(_pod["flame"] as Array)[0], _pod_flame]]
	# (the convoy's own, made now, not on the convoy_call's frame (HIVE BEACH: HORDE's deploy, perf 2026-11-20: 32 ms): the rig
	# trucks' magazine, boom and nozzle meshes (~18 ms the first rig), and Allies' kit for each truck type (~15 ms the first))
	var cc: Dictionary = cfg.get("convoy", {})
	if not cc.is_empty():
		for w in ["mag", "boom", "nozzle"]:
			out.append([_mesh(w), _mat])
		if Game.allies != null:
			var specs: Array = []
			for kd in cc.get("trucks", ["frame", "ammo", "fuel"]):
				specs.append({"type": TRUCK_TYPE.get(String(kd), "truck")})
			if bool(cc.get("rigs", false)):
				specs.append({"type": "supply_rig"})
			Game.allies.prewarm_mechs(specs)
	return out


func _mesh(what: String) -> Mesh:
	if not _meshes.has(what):
		match what:
			"arm":
				_meshes[what] = Meshes.frame_arm()
			"mag":
				_meshes[what] = Meshes.frame_mag()
			"boom":
				_meshes[what] = Meshes.frame_boom()
			"nozzle":
				_meshes[what] = Meshes.frame_nozzle()
	return _meshes[what]


# =========================================================================================
# The frame's look (every machine)
# =========================================================================================

func _build_frame() -> void:
	if _frame != null:
		return
	_frame = Node3D.new()
	_frame.name = "ReloadingFrame"
	_frame.position = frame_at
	_frame.basis = Basis(Vector3.UP, frame_yaw)
	add_child(_frame)
	_a10_stand()  # (the A-10s' stand beside the bays, if it serves any)
	var base := MeshInstance3D.new()
	base.mesh = _frame_base(bays.size()) if not rigs else Meshes.rig_deck(bays.size(), _bay_w())
	base.material_override = _mat
	_frame.add_child(base)
	if rigs:
		_frame_visual(0.0)
		return
	var w := Meshes.BAY_W * bays.size()
	for i in bays.size():
		var cx := -w * 0.5 + (i + 0.5) * Meshes.BAY_W
		var v := {"arms": [], "mags": [], "boom": null, "nozzle": null, "lamp": null}
		for side in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(cx + side * Meshes.BAY_W * 0.5, Meshes.ARM_H, Meshes.BEAM_Z)
			_frame.add_child(pv)
			var am := MeshInstance3D.new()
			am.mesh = _mesh("arm")
			am.material_override = _mat
			if side > 0.0:
				am.rotation = Vector3(0, PI, 0)  # (the right column's arm reaches -X)
			pv.add_child(am)
			var mg := MeshInstance3D.new()
			mg.mesh = _mesh("mag")
			mg.material_override = _mat
			mg.position = Vector3(-side * Meshes.ARM_L, -1.2, 0)
			mg.visible = false
			pv.add_child(mg)
			v["arms"].append(pv)
			v["mags"].append(mg)
		var boom := MeshInstance3D.new()
		boom.mesh = _mesh("boom")
		boom.material_override = _mat
		boom.position = Vector3(cx, Meshes.COL_H - 0.7, Meshes.BEAM_Z - 1.4)
		_frame.add_child(boom)
		var nz := MeshInstance3D.new()
		nz.mesh = _mesh("nozzle")
		nz.material_override = _mat
		_frame.add_child(nz)
		var lamp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.8, 0.8)
		lamp.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.albedo_color = Color(0.2, 1.0, 0.3)
		lamp.material_override = lm
		lamp.position = Vector3(cx + 2.5, Meshes.COL_H + 2.0, Meshes.BEAM_Z - 0.9)
		_frame.add_child(lamp)
		v["boom"] = boom
		v["nozzle"] = nz
		v["lamp"] = lm
		_bay_vis.append(v)
	_frame_visual(0.0)


func _frame_visual(dt: float) -> void:
	if _frame == null:
		return
	_frame.visible = _frame_k > 0.01 or cv_state in ["deploying", "open"]
	if rigs:
		_frame.scale = Vector3.ONE
		_pump_tick()
		return
	# Unfolding: the steel rises off the truck (scaled up out of the ground), the arms last.
	var k := smoothstep(0.0, 1.0, _frame_k)
	_frame.scale = Vector3(1.0, maxf(k, 0.05), 1.0)
	for i in _bay_vis.size():
		var v: Dictionary = _bay_vis[i]
		var b: Dictionary = bays[i] if i < bays.size() else {}
		var ph := int(b.get("ph", 0))
		var t := float(b.get("t", 0.0))
		# arm swing: 0 folded (pointing back, +Z) .. 1 in the bay (pointing at the TSF)
		var sw := 0.0
		match ph:
			1:
				sw = smoothstep(0.0, T_CLAMP * 0.8, t)
			2, 3, 4:
				sw = 1.0
			5:
				sw = 1.0 - smoothstep(0.0, T_RELEASE, t)
		var lift := 0.0
		if ph == 3:
			lift = smoothstep(0.0, 1.0, t) * 0.35  # (up to the shoulders: the pintles)
		for side_i in 2:
			var side := -1.0 if side_i == 0 else 1.0
			var pv: Node3D = v["arms"][side_i]
			var fold := side * PI * 0.5  # (folded: the arm along the column's back, +Z)
			pv.rotation = Vector3(0, lerpf(fold, 0.0, sw), -side * lift)
			var mg: Node3D = v["mags"][side_i]
			mg.visible = ph == 2 and sw > 0.95
			if mg.visible:
				var cyc := fmod(t, T_MAG) / T_MAG
				mg.position = Vector3(-side * (Meshes.ARM_L + cyc * 1.6), -1.2 - cyc * 1.5, 0)
		var boom: Node3D = v["boom"]
		var drop := 1.0
		if ph == 4:
			drop = lerpf(1.0, 9.0, smoothstep(0.0, 1.5, t))
		elif ph == 5 and boom.scale.y > 1.0:
			drop = maxf(boom.scale.y - dt * 8.0, 1.0)
		boom.scale = Vector3(1, drop, 1)
		var nz: Node3D = v["nozzle"]
		nz.position = boom.position - Vector3(0, drop, 0)
		var lm: StandardMaterial3D = v["lamp"]
		var col := Color(0.2, 1.0, 0.3)
		if int(b.get("slot", -1)) >= 0:
			col = Color(1.0, 0.65, 0.1) if fmod(_t, 0.6) < 0.35 else Color(0.35, 0.2, 0.03)
		elif ph == 5:
			col = Color(1.0, 0.15, 0.1)
		elif cv_state != "open":
			col = Color(0.3, 0.05, 0.05)
		if lm.albedo_color != col:
			lm.albedo_color = col
	_pump_tick()


# --- CONVOY CARGO (a landing craft brings the trucks: LandingCraft._unload) ---

## Share k of n of the convoy's trucks into a beached craft's well (`wells`: world points, bow first) facing `yaw`, their
## road starting down her ramp (`pre`: [lip, ashore]). Every machine, in the craft's own deterministic order: the convoy
## set up here (a "later" one) so the trucks' Allies ids match. Returns the Allies units put aboard.
func craft_cargo(k: int, n: int, wells: Array, yaw: float, pre: Array) -> Array:
	if trucks.is_empty() and cfg.has("convoy"):
		_convoy_setup(cfg["convoy"])
		if _log:
			LogBatch.out("RESUPPLY %.1f the convoy's trucks come off the landing craft: %d trucks" % [m.mission_t, trucks.size()])
	var per := ceili(float(trucks.size()) / float(maxi(n, 1)))
	var out: Array = []
	var j := 0
	for i in range(k * per, mini((k + 1) * per, trucks.size())):
		var tk: Dictionary = trucks[i]
		var u = tk["u"]
		if j >= wells.size():
			break
		var p: Vector3 = wells[j]
		j += 1
		u.pos = p
		u.sim_pos = p
		u.yaw = yaw
		u.up = Vector3.UP
		u.dirty = true
		u.hull_dirty = true
		tk["pre"] = pre
		out.append(u)
	return out


# --- THE RIG TRUCKS (convoy "rigs") ---

var rigs := false


func _flat2(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Where bay i's rig truck parks (its centre; `dz`: further along the bay's +Z, negative towards the TSF's front).
func rig_spot(i: int, dz := 0.0) -> Vector3:
	var w := _bay_w() * bays.size()
	var lx := -w * 0.5 + (i + 0.5) * _bay_w()
	var q := frame_at + Basis(Vector3.UP, frame_yaw) * Vector3(lx, 0, ((G05_Z - 1.0) if _g05_on() else RIG_Z) + dz)  # (the G-05: G05_Z from the stand mark itself, bay_point's)
	q.y = Terrain.height(q.x, q.z)
	return q


## Bay i usable: always without rigs; with them while its truck lives.
func _bay_ok(i: int) -> bool:
	if not rigs:
		return true
	for tk in trucks:
		if int(tk.get("bay", -1)) == i:
			return not tk["lost"] and tk["u"].alive
	return false


var _rigs_wait := 0.0


## The rig trucks in: each off the road and stopped by its bay (the lead's wait for the rest capped at 45 s), then set square.
func _rigs_in(dt: float) -> bool:
	var ok := true
	var lead_in := false
	for tk in trucks:
		if int(tk.get("bay", -1)) < 0 or tk["lost"] or not tk["u"].alive:
			continue
		var u = tk["u"]
		var d := _flat2(u.pos, tk["park"])
		if d < 70.0:
			u.lead = null  # (the column's gap no more: the next bay's truck pulls in beside it)
		var inn: bool = d < 6.0 and u.speed < 1.5
		if tk["kind"] == "frame":
			lead_in = inn
		ok = ok and inn
	if lead_in:
		_rigs_wait += dt
	if not (ok or (lead_in and _rigs_wait > 45.0)):
		return false
	for tk in trucks:
		if int(tk.get("bay", -1)) < 0 or tk["lost"] or not tk["u"].alive:
			continue
		var u = tk["u"]
		if _flat2(u.pos, tk["park"]) < 12.0:
			u.pos = tk["park"]
			u.yaw = frame_yaw + PI
			u.face = u.yaw
			u.speed = 0.0
			u.hull_dirty = true
	return true


## ONE DRAW A GANTRY (Codex's scripts/g05_gpu.gd, the Developer 2026-12-14: "make sure performance is all in GPU", "yes, all
## of it"): the 40 moving parts merged into one mesh, each vertex carrying its part's number, their 145 frames in a small
## texture the vehicles' shader reads: the graphics card moves them, a frame number a gantry all the CPU sends; a 480-triangle
## stand-in past 280 m. Built here from the same parts and frames as the nodes were (no baked file to fall out of step).
## The two baskets keep a node each, for the hoists, hose, lamps and welders. --g05-cpu, or no rendering device (headless):
## a node a part, as before.
const G05GPU := preload("res://scripts/g05_gpu.gd")
var _g05_draw: G05GPU
var _g05_attempted := false


## The G-05's moving parts (the chassis is the truck's own hull, Allies'), riding on it from the start, folded.
func _g05_build(tk: Dictionary, r: Node3D, mat: Material) -> void:
	var gpu_state := {}
	if mat is ShaderMaterial and not "--g05-cpu" in OS.get_cmdline_user_args() and RenderingServer.get_rendering_device() != null:
		if not _g05_attempted:
			_g05_attempted = true
			var cand := G05GPU.new()
			if cand.build(_g05_keys, func(k: String) -> Mesh: return AllyMeshesR.part(k), mat as ShaderMaterial):
				_g05_draw = cand
			LogBatch.out("RESUPPLY G-05: %s" % ("one draw a gantry (the parts moved on the graphics card)" if _g05_draw != null else "a node a part (the one-draw build failed)"))
		if _g05_draw != null:
			gpu_state = _g05_draw.attach(r)
	var nodes: Dictionary = gpu_state.get("nodes", {})
	var pending: Array = _g05_keys.keys() if gpu_state.is_empty() else []
	while not pending.is_empty():  # (a part after its parent)
		var left := []
		for k: String in pending:
			var par: String = _g05_keys[k][0]
			if par != "" and not nodes.has(par):
				left.append(k)
				continue
			var nd: Node3D
			if k == "g05_chassis":
				nd = Node3D.new()
			else:
				var mi := MeshInstance3D.new()
				mi.mesh = AllyMeshesR.part(k)
				mi.material_override = mat
				mi.visibility_range_end = 1800.0
				nd = mi
			nd.name = k
			(nodes[par] if par != "" else r).add_child(nd)
			nodes[k] = nd
		if left.size() == pending.size():
			break  # (a parent that isn't there: those parts left out)
		pending = left
	var v := {"root": r, "g05": true, "nodes": nodes, "f": -1.0, "mags": [], "lines": [], "men": []}
	if not gpu_state.is_empty():
		v["gpu_state"] = gpu_state
	tk["rig"] = v
	_g05_pose(v, G05_LAST)  # (the anchors are given at the last frame: each put under its basket there)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.3, 0.05, 0.05)
	v["lamp"] = lm
	for side in [-1.0, 1.0]:
		var bk: Node3D = nodes.get("g05_basket_l" if side < 0.0 else "g05_basket_r")
		if bk == null:
			continue
		var inv := (r.global_transform.affine_inverse() * bk.global_transform).affine_inverse()
		var mir := Vector3(side, 1, 1)
		var hoist := Node3D.new()
		hoist.position = inv * (G05_HOIST * mir)
		bk.add_child(hoist)
		var line := MeshInstance3D.new()
		line.mesh = _mesh("boom")
		line.material_override = _mat
		line.visible = false
		hoist.add_child(line)
		var mg := MeshInstance3D.new()
		mg.mesh = _mesh("mag")
		mg.material_override = _mat
		mg.visible = false
		hoist.add_child(mg)
		v["mags"].append(mg)
		v["lines"].append(line)
		var lamp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.3, 0.3)
		lamp.mesh = bm
		lamp.material_override = lm
		lamp.position = inv * (G05_LAMP * mir)
		lamp.visibility_range_end = 1800.0
		bk.add_child(lamp)
		var man := Node3D.new()
		man.position = inv * (G05_FEET * mir)
		man.rotation.y = side * PI * 0.5  # (facing in, at the machine)
		bk.add_child(man)
		for lod in 2:
			var wm := AllyMeshesR.part("crew_welder_near" if lod == 0 else "crew_welder_far")
			if wm == null:
				continue
			var wi := MeshInstance3D.new()
			wi.mesh = wm
			wi.material_override = mat
			wi.visibility_range_begin = 0.0 if lod == 0 else 160.0
			wi.visibility_range_end = 160.0 if lod == 0 else 900.0
			man.add_child(wi)
		v["men"].append(man)
		if side > 0.0:
			var boom := MeshInstance3D.new()
			boom.mesh = _mesh("boom")
			boom.material_override = _mat
			boom.position = inv * G05_HOSE
			bk.add_child(boom)
			var nz := MeshInstance3D.new()
			nz.mesh = _mesh("nozzle")
			nz.material_override = _mat
			bk.add_child(nz)
			v["boom"] = boom
			v["nozzle"] = nz
	# Record the native ranges once. The renderer still selects one level per camera.
	var ranged: Array = []
	for piece in gpu_state.get("visuals", nodes.values()):
		if piece is GeometryInstance3D:
			ranged.append([piece, piece.visibility_range_begin, piece.visibility_range_end])
	for k in ["g05_basket_l", "g05_basket_r"]:
		if nodes.has(k):
			for child in nodes[k].find_children("*", "GeometryInstance3D", true, false):
				if child.visibility_range_end > 0.0 and not nodes.values().has(child):
					ranged.append([child, child.visibility_range_begin, child.visibility_range_end])
	v["zoom_ranges"] = ranged
	v["zoom_k"] = 1.0
	_g05_pose(v, 1.0)


## Use the same apparent distance as the vehicle. At narrow fields of view a
## basket can be in shot while the truck's origin is outside the inset.
func _g05_zoom(v: Dictionary) -> void:
	var k := 1.0
	var z = Game.zoom
	if z != null and z.shown and is_instance_valid(z.cam):
		var chassis: Node3D = v["root"]
		k = ZoomView.mag_at(chassis.global_position)
		if k <= 1.0:
			for worker: Node3D in v["men"]:
				k = ZoomView.mag_at(worker.global_position + Vector3.UP)
				if k > 1.0:
					break
	if k == v["zoom_k"]:
		return
	v["zoom_k"] = k
	for row: Array in v["zoom_ranges"]:
		var piece: GeometryInstance3D = row[0]
		piece.visibility_range_begin = float(row[1]) * k
		piece.visibility_range_end = float(row[2]) * k


## The G-05 at frame f (1 folded on the road .. 138 up .. 145 the baskets in): each part's place between its two frames.
func _g05_pose(v: Dictionary, f: float) -> void:
	if v.has("gpu_state"):
		_g05_draw.pose(v["gpu_state"], f)
		v["f"] = v["gpu_state"]["f"]
		return
	f = clampf(f, 1.0, G05_LAST)
	if absf(f - float(v["f"])) < 0.004:
		return
	v["f"] = f
	var i0 := int(floor(f)) - 1
	var t: float = f - floor(f)
	for k: String in v["nodes"]:
		var e: Array = _g05_keys[k]
		var pos: PackedVector3Array = e[1]
		var rot: Array = e[2]
		var i1 := mini(i0 + 1, pos.size() - 1)
		(v["nodes"][k] as Node3D).transform = Transform3D(Basis((rot[i0] as Quaternion).slerp(rot[i1], t)), pos[i0].lerp(pos[i1], t))


## A G-05's bay this frame: deployed by `up`, the baskets in by the clamp `sw`, the magazines down their lines in the
## magazine phase, the hose paid out in the propellant phase.
func _g05_visual(v: Dictionary, up: float, sw: float, ph: int, t: float, dt: float) -> void:
	_g05_pose(v, 1.0 + up * (G05_DEPLOY - 1.0) + (sw * (G05_LAST - G05_DEPLOY) if up > 0.999 else 0.0))
	_g05_zoom(v)
	for man: Node3D in v["men"]:
		man.visible = up > 0.3  # (aboard their baskets as the masts come up; in the cab on the road)
	for i in (v["mags"] as Array).size():
		var mg: Node3D = v["mags"][i]
		var line: Node3D = v["lines"][i]
		mg.visible = ph == 2 and sw > 0.95
		line.visible = mg.visible
		if mg.visible:
			var cyc := fmod(t + i * T_MAG * 0.5, T_MAG) / T_MAG
			var down := 1.2 + cyc * 5.6
			mg.position = Vector3(0, -down, 0)
			line.scale = Vector3(0.3, down, 0.3)
	if v.has("boom"):
		var boom: Node3D = v["boom"]
		var drop := 0.05
		if ph == 4:
			drop = lerpf(0.05, RIG_DROP, smoothstep(0.0, 1.5, t))
		elif ph == 5 and boom.scale.y > 0.05:
			drop = maxf(boom.scale.y - dt * 3.0, 0.05)
		boom.scale = Vector3(1, drop, 1)
		boom.visible = drop > 0.06
		(v["nozzle"] as Node3D).position = boom.position - Vector3(0, drop, 0)
		(v["nozzle"] as Node3D).visible = boom.visible


## A bay's lamp: green free, amber flashing in use, red releasing, dim until the frame's open.
func _rig_lamp(lm: StandardMaterial3D, b: Dictionary, ph: int) -> void:
	var col := Color(0.2, 1.0, 0.3)
	if int(b.get("slot", -1)) >= 0:
		col = Color(1.0, 0.65, 0.1) if fmod(_t, 0.6) < 0.35 else Color(0.35, 0.2, 0.03)
	elif ph == 5:
		col = Color(1.0, 0.15, 0.1)
	elif cv_state != "open":
		col = Color(0.3, 0.05, 0.05)
	if lm.albedo_color != col:
		lm.albedo_color = col


## A rig truck's moving parts, riding on it from the start (the mast folded along the bed).
func _rig_build(tk: Dictionary) -> void:
	var r := Node3D.new()
	r.name = "Rig%d" % int(tk["bay"])
	add_child(r)
	var mat: Material = Game.allies._veh_mat if Game.allies != null and Game.allies._veh_mat != null else null  # (the trucks' own look)
	if mat == null:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.9
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat = sm
	if _g05_on():
		_g05_build(tk, r, mat)
		return
	var mk := func(part: String, parent: Node3D) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = AllyMeshesR.part(part)
		mi.material_override = mat
		mi.visibility_range_end = 1800.0
		parent.add_child(mi)
		return mi
	var v := {"root": r, "legs": [], "jacks": [], "pads": [], "secs": [], "bars": [], "arms": [], "mags": []}
	for corner in [[-1.0, RIG_MAST_Z], [1.0, RIG_MAST_Z], [-1.0, -0.9], [1.0, -0.9]]:
		var lg := Node3D.new()
		lg.position = Vector3(float(corner[0]) * 0.95, 1.05, float(corner[1]))
		lg.scale = Vector3(float(corner[0]), 1, 1)
		r.add_child(lg)
		mk.call("rig_beam", lg)
		var jk: MeshInstance3D = mk.call("rig_jack", lg)
		jk.position = Vector3(1.0, -0.1, 0)
		var pd: MeshInstance3D = mk.call("rig_pad", lg)
		v["legs"].append(lg)
		v["jacks"].append(jk)
		v["pads"].append(pd)
	var mast := Node3D.new()
	mast.position = Vector3(0, RIG_HINGE_Y, RIG_MAST_Z)
	r.add_child(mast)
	v["mast"] = mast
	mk.call("rig_mast0", mast)
	for k in 3:
		v["secs"].append(mk.call("rig_mast%d" % (k + 1), mast))
	var head := Node3D.new()
	mast.add_child(head)
	mk.call("rig_head", head)
	v["head"] = head
	for side in [-1.0, 1.0]:
		var bar := Node3D.new()
		bar.scale = Vector3(side, 1, 1)
		bar.position = Vector3(0, 0.3, 0)
		head.add_child(bar)
		mk.call("rig_bar", bar)
		var pv := Node3D.new()
		pv.position = Vector3(2.5, -0.1, 0)
		bar.add_child(pv)
		mk.call("rig_arm", pv)
		var mg := MeshInstance3D.new()
		mg.mesh = _mesh("mag")
		mg.material_override = _mat
		mg.visible = false
		pv.add_child(mg)
		v["bars"].append(bar)
		v["arms"].append(pv)
		v["mags"].append(mg)
	var boom := MeshInstance3D.new()
	boom.mesh = _mesh("boom")
	boom.material_override = _mat
	boom.position = Vector3(0, 0.25, 1.75)
	head.add_child(boom)
	var nz := MeshInstance3D.new()
	nz.mesh = _mesh("nozzle")
	nz.material_override = _mat
	head.add_child(nz)
	var lamp := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.5, 0.5)
	lamp.mesh = bm
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.3, 0.05, 0.05)
	lamp.material_override = lm
	lamp.position = Vector3(0.3, 1.2, -0.2)
	head.add_child(lamp)
	v["boom"] = boom
	v["nozzle"] = nz
	v["lamp"] = lm
	tk["rig"] = v
	_rig_pose(tk, 0.0)


func _sm(k: float, a: float, b: float) -> float:
	return smoothstep(0.0, 1.0, clampf((k - a) / (b - a), 0.0, 1.0))


## Deploy k (0 folded .. 1 up): the outriggers 0-0.15, the mast raised 0.15-0.45, telescoped 0.45-0.8, the bar out 0.8-0.92.
func _rig_pose(tk: Dictionary, k: float) -> void:
	var v: Dictionary = tk["rig"]
	var kl := _sm(k, 0.0, 0.15)
	for i in 4:
		var lg: Node3D = v["legs"][i]
		lg.position.x = lg.scale.x * lerpf(0.55, 1.15, kl)
		(v["jacks"][i] as Node3D).scale = Vector3(1, maxf(kl, 0.05), 1)
		(v["pads"][i] as Node3D).position = Vector3(1.0, -0.26 - kl * 0.95, 0)
	(v["mast"] as Node3D).rotation = Vector3(lerpf(-PI * 0.5, 0.0, _sm(k, 0.15, 0.45)), 0, 0)
	var y := 0.8
	for j in 3:
		var e := _sm(k, 0.45 + j * 0.115, 0.45 + (j + 1) * 0.115)
		y = (0.9 + e * 3.3) if j == 0 else (y + 0.1 + e * (RIG_EXT - 0.1))
		(v["secs"][j] as Node3D).position.y = y
	(v["head"] as Node3D).position.y = y + 3.3
	var kb := _sm(k, 0.8, 0.92)
	for bar in v["bars"]:
		(bar as Node3D).position.x = (bar as Node3D).scale.x * lerpf(-1.1, 0.0, kb)


func _rig_visual(dt: float) -> void:
	var up := _frame_k if cv_state in ["deploying", "open", "packing"] else 0.0
	for tk in trucks:
		var bi := int(tk.get("bay", -1))
		if bi < 0 or not tk.has("rig"):
			continue
		var v: Dictionary = tk["rig"]
		var r: Node3D = v["root"]
		var u = tk["u"]
		r.visible = u.alive and not tk["lost"]
		if not r.visible:
			continue
		r.transform = u.xf if u.xf != Transform3D() else Transform3D(Basis(Vector3.UP, u.yaw), u.pos)
		if not v.has("g05"):
			_rig_pose(tk, up)
		var b: Dictionary = bays[bi] if bi < bays.size() else {}
		var ph := int(b.get("ph", 0))
		var t := float(b.get("t", 0.0))
		var sw := 0.0
		match ph:
			1:
				sw = smoothstep(0.0, T_CLAMP * 0.8, t)
			2, 3, 4:
				sw = 1.0
			5:
				sw = 1.0 - smoothstep(0.0, T_RELEASE, t)
		if v.has("g05"):
			# on its jacks it stands level whatever the ground (a 15 m mast on a tilted truck swung its basket metres off the machine)
			u.level = up > 0.0
			if u.level and u.up.dot(Vector3.UP) < 0.99999:
				u.up = u.up.lerp(Vector3.UP, clampf(up * 8.0, 0.05, 1.0)).normalized()
				u.dirty = true
				u.hull_dirty = true
			_g05_visual(v, up, sw, ph, t, dt)
			_rig_lamp(v["lamp"], b, ph)
			continue
		var lift := smoothstep(0.0, 1.0, t) * 0.35 if ph == 3 else 0.0
		for side_i in 2:
			var pv: Node3D = v["arms"][side_i]
			# (folded: swung up and over the truck; in: down and back onto the shoulder; the pintle lift raises it)
			pv.rotation = Vector3(lerpf(PI * 0.62, 0.0, sw) - lift * 0.6, 0, 0)
			var mg: Node3D = v["mags"][side_i]
			mg.visible = ph == 2 and sw > 0.95
			if mg.visible:
				var cyc := fmod(t, T_MAG) / T_MAG
				mg.position = Vector3(-0.9, -6.6 - cyc * 1.5, 1.6 + cyc * 0.8)
		var boom: Node3D = v["boom"]
		var drop := 1.0
		if ph == 4:
			drop = lerpf(1.0, RIG_DROP, smoothstep(0.0, 1.5, t))
		elif ph == 5 and boom.scale.y > 1.0:
			drop = maxf(boom.scale.y - dt * 3.0, 1.0)
		boom.scale = Vector3(1, drop, 1)
		(v["nozzle"] as Node3D).position = boom.position - Vector3(0, drop, 0)
		var lm: StandardMaterial3D = v["lamp"]
		var col := Color(0.2, 1.0, 0.3)
		if int(b.get("slot", -1)) >= 0:
			col = Color(1.0, 0.65, 0.1) if fmod(_t, 0.6) < 0.35 else Color(0.35, 0.2, 0.03)
		elif ph == 5:
			col = Color(1.0, 0.15, 0.1)
		elif cv_state != "open":
			col = Color(0.3, 0.05, 0.05)
		if lm.albedo_color != col:
			lm.albedo_color = col


func _pump_tick() -> void:
	var pumping := false
	for b in bays:
		pumping = pumping or int(b["ph"]) == 4
	if pumping and _pump == null:
		var path := "res://audio/sfx/rs_pump_1.wav"
		if ResourceLoader.exists(path):
			_pump = AudioStreamPlayer3D.new()
			var st = load(path)
			if st is AudioStreamWAV:
				st = (st as AudioStreamWAV).duplicate()
				st.loop_mode = AudioStreamWAV.LOOP_FORWARD
				st.loop_end = int(st.get_length() * st.mix_rate) - 1  # (the last sample, not one past it: the mixer plays the loop's end too)
			_pump.stream = st
			_pump.bus = Game.sfx_bus()
			_pump.unit_size = 30.0
			_pump.max_distance = 600.0
			_pump.volume_db = -4.0
			_pump.position = frame_at + Vector3(0, 6, 0)
			add_child(_pump)
	if _pump != null:
		if pumping and not _pump.playing:
			_pump.play()
		elif not pumping and _pump.playing:
			_pump.stop()


func _bay_sound(i: int, snd: String) -> void:
	_bay_sound_local(i, snd)
	if authority and Net.online():
		_send({"k": "snd", "i": i, "s": snd})


func _bay_sound_local(i: int, snd: String) -> void:
	if m.sfx == null or i < 0:
		return
	var d: float = s._flat(m.player.pos, bay_point(i))
	if d < 900.0:
		m.sfx.play(snd, -1.0, 0.06, d, 1.0, 70.0)


# =========================================================================================
# The tick, the cues, the untils
# =========================================================================================

var _defer_convoy := false
var _call_held: Array = []  # (host) a "convoy_call" that came before the trucks' landing craft: cue


# =========================================================================================
# The emergency supply drop, called on the radio (the Developer's LASERJAGD notes 2026-10-22 #19: "I'm bingo fuel
# and ammo here, this is where the artillery ammo crate supply thing was a good idea, emergency ammo"): a mission's
# resupply "request" {max, delay, rounds, battery, sigma, wild, fail, torn, chute_agl, pack, min_t} (LASERJAGD: the
# arty packs that have guns; none on arty:none). The RADIO WHEEL, 6 > CP > REQUEST SUPPLY: the guns fire `rounds` canisters on the caller's
# position after `delay` s (CP's "Supply rounds in forty seconds!"), `max` a sortie for the whole flight; the Laser-
# class burn what they can see as ever (nothing holds the guns for them), a canister lands wide or smashed, and the
# BETA come for it if the pack says so. It costs the flight its one salvo: hard, never a free refill.
# =========================================================================================


var _req_used := 0  # (host) salvos called, every flight (the radio wheel's test)
## (host) flight ("taka" | "shiden") -> salvos it has called: `max` EACH (the Developer 2026-11-19: "allow shiden to call
## resupplier canisters, as well as my own squad, so 2 potential resupplies")
var _req_by := {}


## The flight a slot flies in: "shiden" (OtherWing's) or "taka".
static func flight_of(slot: int) -> String:
	return "shiden" if OtherWing.owns(slot) else "taka"


func used_of(flight: String) -> int:
	return int(_req_by.get(flight, 0))
var _req_hint := false
## --rs-request-at=T (tests): key 6 at mission time T, again 5 s later (on the way: refused) and 80 s later (used: CP's no)
var _req_test: Array = []


func _req_cfg() -> Dictionary:
	return cfg.get("request", {})


## Can a salvo be called now (host)? "" yes, else why not (the HUD's word).
func _req_block(flight := "taka") -> String:
	var rq := _req_cfg()
	if rq.is_empty():
		return "NO GUNS TO FIRE SUPPLY ROUNDS"
	if used_of(flight) >= int(rq.get("max", 1)):
		return "used"
	if _rally.has(flight):
		return "SUPPLY ROUNDS ALREADY ON THE WAY"
	if m.mission_t < float(rq.get("min_t", 0.0)):
		return "THE GUNS AREN'T READY FOR SUPPLY ROUNDS YET"
	if not _drop_pending.is_empty():
		return "SUPPLY ROUNDS ALREADY ON THE WAY"
	for d in drops:
		if not d.is_empty() and String(d["state"]) in ["queued", "flight", "retro", "fall"] and String(d.get("flight", "taka")) == flight:
			return "SUPPLY ROUNDS ALREADY ON THE WAY"
	return ""


## Is the salvo there to call (the RADIO WHEEL shows REQUEST SUPPLY under CP only then)? The host knows what's
## been used; a client only that the mission has guns for it (the host answers with CP's "none left").
func request_available() -> bool:
	var p = m.player
	if _req_cfg().is_empty() or p == null or not p.alive or p.phase != "mech" or s == null or s.ending != "":
		return false
	return not authority or _req_block() == ""


## The RADIO WHEEL's 6 > CP > REQUEST SUPPLY on this machine, once the pilot's own call is out (CP answers
## after it): the pilot calls for the salvo (the host decides; a client asks it). (It was key 6 itself; the
## wheel took the key, 2026-10-22.)
func request_input() -> void:
	var p = m.player
	if p == null or not p.alive or p.phase != "mech" or s == null or s.ending != "":
		return
	if _req_cfg().is_empty():
		m.hud.toast("NO GUNS TO FIRE SUPPLY ROUNDS", 2.5)
		return
	if authority:
		request_drop(int(p.slot))
	else:
		Net.send_sortie_ev("rs_req", {})
	m.hud.toast("REQUESTING EMERGENCY SUPPLY ROUNDS", 2.5)


## Host: slot `slot` calls the salvo, on where it is now.
func request_drop(slot: int) -> void:
	var fl := flight_of(slot)
	var why := _req_block(fl)
	if why != "":
		if why == "used":
			var none_id: String = REQ_ANSWER + "none" if bool(_req_cfg().get("cp_answer", false)) else LINES["req_none"]
			_say(none_id, true)
			_send({"k": "say", "say": none_id, "urgent": true})
		elif slot == int(m.player.slot):
			m.hud.toast(why, 2.5)
		elif Net.online():
			Net.send_sortie_ev("rs", {"k": "req_no", "why": why}, slot)  # (a guest's own call: why not, on their HUD; an older guest ignores it)
		if _log:
			LogBatch.out("RESUPPLY %.1f slot %d's emergency supply call refused: %s" % [m.mission_t, slot, why])
		return
	var at: Vector3 = m.player.pos
	var ai := false
	for w in Game.wing:
		if int(w.slot) == slot:
			at = w.pos
			ai = w is Wingman
	# (a guest's is a pilot's own call, as the host's: held to the AI's rule, with Laser-class within RALLY_LASER all round it was dropped without a word)
	var spot := _rally_spot(at, ai)  # (out of the herd; an AI's call out of the Laser-class' reach too)
	if spot == Vector3.INF:
		if _log and Engine.get_physics_frames() % 600 == 0:
			LogBatch.out("RESUPPLY %.1f %s waits to call its salvo: nowhere the Laser-class wouldn't burn it" % [m.mission_t, fl.to_upper()])
		return
	at = spot
	_req_used += 1
	_req_by[fl] = used_of(fl) + 1
	var opts: Dictionary = (_req_cfg() as Dictionary).duplicate()
	for k in ["max", "min_t", "rounds"]:
		opts.erase(k)
	opts["clear"] = ""  # (nothing holds the guns: the Laser-class burn what they see)
	opts["team"] = null  # (no hunt team for it)
	if not opts.has("pack"):
		opts["pack"] = ""
	opts["flight"] = fl
	supply_drop([at.x, at.z], int(_req_cfg().get("rounds", 2)), opts)
	_rally_start(fl, at)  # (its AL cover: _rally_tick, timed to the canisters' pop-up)
	if bool(_req_cfg().get("cp_answer", false)):
		_say(REQ_ANSWER + "ok", false)
		_send({"k": "say", "say": REQ_ANSWER + "ok"})
	if _log:
		LogBatch.out("RESUPPLY %.1f slot %d (%s) calls the emergency supply salvo on (%.0f, %.0f): %d of %d used" % [m.mission_t, slot, fl.to_upper(), at.x, at.z, used_of(fl), int(_req_cfg().get("max", 1))])


## Low on rounds or propellant, the salvo still there: the key, once a sortie (the HUD's toast).
const REQ_HINT_PROP := 60.0  # % of a tank missing
func _req_hint_tick() -> void:
	if _req_hint or _req_cfg().is_empty() or not m.player.alive or m.player.phase != "mech":
		return
	var n := local_need()
	var ammo: bool = int(n["mags"]) >= 2 or float(n["shells"]) >= 0.75
	if ammo or float(n["prop"]) >= REQ_HINT_PROP:  # (the containers carry propellant again: CANISTER_LOAD)
		_req_hint = true
		m.hud.toast("%s LOW - 6 > CP > SUPPLY FOR EMERGENCY RESUPPLY (ONCE PER SORTIE)" % ("AMMO" if ammo else "PROPELLANT"), 4.0)


# =========================================================================================
# THE FLIGHTS' OWN SALVOS (the Developer 2026-11-19: "allow shiden to call resupplier canisters, as well as my own squad, so 2
# potential resupplies. If resupply is called, that wing can take a moment to gather round, form a perimeter, and resupply
# each"): each flight has its own `max` (_req_by). An AI flight lead calls it when half its flight is low (CALL_LOW of their
# rounds, or dry, or of a tank since the containers carry propellant again, 2026-12-15; the player's own count in TAKA's), on the lead; a human leading TAKA calls TAKA's (the wheel). On the call
# the flight rallies there (_rally_start): TAKA's lead on a detour to it (Story.set_detour: the flight with it), SHIDEN's
# held there (OtherWing.rally_at); the AI of that flight on a ring of posts RALLY_R round it, facing out (FlightNav.Rearm
# "rally_<flight>"); once the canisters are down each in turn walks to one (_ai_drops: her own flight's, any need) and back to
# her post. Over (_rally_tick) once the flight's canisters are down and nobody's at one with a need left, RALLY_AFTER s after
# the last one landed, or RALLY_MAX s after the call. Host.
# =========================================================================================

const CALL_LOW := 0.3  # a pilot under this share of her rounds (or dry), or of a tank, is low; half the flight low: its lead calls the salvo
const RALLY_R := 70.0  # m: the perimeter's ring round the call
const RALLY_MAX := 110.0  # s after the call: the rally's over whatever
const RALLY_AFTER := 35.0  # s after the flight's last canister landed: over
var _rally := {}  # flight -> {"at", "t0", "posts": {Wingman: [post, face]}, "land_t", "detour"}
var _call_dt := 0.0
## --rs-low=T (tests): at mission time T every AI pilot's rounds cut to a tenth (spare magazines gone, the drums near dry): the
## flights' calls and rallies forced.
var _low_at := -1.0


## The AI that calls a flight's salvo: its lowest slot alive in its machine; none for TAKA when a human leads it.
func _caller_of(flight: String):
	if flight == "taka" and m.player != null and int(m.player.slot) == 1:
		return null
	var best = null
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not w.downed and flight_of(int(w.slot)) == flight:
			if best == null or int(w.slot) < int(best.slot):
				best = w
	return best


func _ai_call_tick(dt: float) -> void:
	_call_dt -= dt
	if _call_dt > 0.0:
		return
	_call_dt = 2.0
	if _low_at == -1.0:
		_low_at = -2.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--rs-low="):
				_low_at = float(a.substr(9))
	if _low_at >= 0.0 and m.mission_t >= _low_at:
		_low_at = -2.0
		for w in Game.wing:
			if w is Wingman and w.alive:
				for i in 2:
					w.ammo["rifle"][i] = int(w.ammo["rifle"][i] * 0.1)
					w.spare_mags[i] = 0
					w.ammo["cannon"][i] = int(w.ammo["cannon"][i] * 0.1)
		LogBatch.out("RESUPPLY %.1f (test) every AI pilot's rounds cut to a tenth" % m.mission_t)
	if _req_cfg().is_empty() or s == null or s.ending != "" or _moving_on():
		return
	for fl in ["taka", "shiden"]:
		if _req_block(fl) != "":
			continue
		var caller = _caller_of(fl)
		if caller == null:
			continue
		var n := 0
		var low := 0
		for w in Game.wing:
			if w is Wingman and w.alive and w.phase == "mech" and flight_of(int(w.slot)) == fl:
				n += 1
				var nd := need_of(int(w.slot))
				if w.dry() or w.ammo_frac() < CALL_LOW or float(nd["shells"]) >= 0.75 or w.propellant < CALL_LOW * 100.0:
					low += 1
		if fl == "taka" and m.player != null and m.player.alive and m.player.phase == "mech":
			n += 1
			if _player_frac() < CALL_LOW or float(m.player.propellant) < CALL_LOW * 100.0:  # (every gun's rounds, as the AI's ammo_frac: "4 used magazines" called it with the pylons full, 2026-11-20)
				low += 1
		if n > 0 and low * 2 > n:  # (more than half: half of a two-ship was the player alone "low", Taka-3 calling it at 76 %, 2026-11-20)
			if _log:
				LogBatch.out("RESUPPLY %.1f %s is low (%d of %d): %s calls the salvo" % [m.mission_t, fl.to_upper(), low, n, caller.callsign])
			request_drop(int(caller.slot))


const RALLY_CLEAR := 350.0  # m: no BETA this close to a rally spot
const RALLY_LASER := 3000.0  # m: no live Laser-class this close to the rally (an AI's call; they burn a canister within LaserNet.SHELL_REACH)
const RALLY_RINGS := [0.0, 400.0, 800.0, 1200.0, 1800.0, 2500.0, 3500.0]


## Where a flight calling from `at` rallies (and the salvo's aimed): the nearest ground clear of BETA (RALLY_CLEAR; a flight
## calling mid-grind stood in the herd and its perimeter posts were refused, "the BETA are on the supply"), on rings out to
## 3.5 km, the one farthest from the Laser-class on the nearest ring. safe (an AI's call): also RALLY_LASER from every live
## Laser-class, none such: INF (the AI waits). A human's call: there if nothing clearer.
func _rally_spot(at: Vector3, safe: bool) -> Vector3:
	if Game.swarm == null:
		return at
	var lz: Array = []
	if safe:
		for c in Game.swarm.lasers:
			if Swarm.balive(c):
				lz.append(Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z))
	for ring in RALLY_RINGS:
		var best := Vector3.INF
		var bl := -1.0
		for k in (1 if float(ring) == 0.0 else 12):
			var ang := TAU * float(k) / 12.0
			var p: Vector3 = at + Vector3(sin(ang), 0.0, cos(ang)) * float(ring)
			if not (Scan.nearest(Game.swarm, p, RALLY_CLEAR) as Dictionary).is_empty():
				continue
			if Terrain.has_sea() and Terrain.height(p.x, p.z) < Terrain.sea_level + 0.5:
				continue
			var ld := INF
			for q in lz:
				ld = minf(ld, (q as Vector2).distance_to(Vector2(p.x, p.z)))
			if safe and ld < RALLY_LASER:
				continue
			if ld > bl:
				bl = ld
				best = Vector3(p.x, Terrain.height(p.x, p.z), p.z)
		if best != Vector3.INF:
			return best
	return Vector3.INF if safe else at


## THE AL COVER (the Developer 2026-11-19: "time the canisters with an artillery salvo ... why not both"): the corps' guns fire
## AL_COVER_N AL rounds over the salvo's aim, timed to reach it AL_LEAD s after its first canister pulls up out of the low path
## (_al_due, from _rally_tick): HORDE's Laser-class shoot every AL round down 1.3-6 km short, ~10-15 s before it would have
## got there, so they're recharging (LaserNet.RECHARGE 12 s) as the canisters climb, and the clouds hang along the way in.
## (It fired at the call: with the low path the canisters came ~50 s after, every Laser-class charged again.)
const AL_LEAD := 6.0
const AL_COVER_N := 8
const AL_COVER_R := 450.0


var _al_t := -1000.0


## Is it time for flight `fl`'s AL cover: its first canister's pull-up less than the AL rounds' time of flight + AL_LEAD away?
func _al_due(fl: String, at: Vector3) -> bool:
	var eta := 25.0
	if Game.allies != null and Game.allies.has_method("al_eta"):
		eta = float(Game.allies.al_eta(StorySortie.AL_GUNS, at))
	for d in drops:
		if d.is_empty() or String(d.get("flight", "taka")) != fl or not String(d["state"]) in ["queued", "flight"]:
			continue
		var b: Vector3 = d["b"]
		var c: Vector3 = d["c"]
		var dist := maxf(Vector2(c.x - b.x, c.z - b.z).length(), 1.0)
		var t_pop := float(d["fire_t"]) + float(d["T"]) * (clampf(1.0 - POP_D / dist, 0.0, 1.0) if float(d["H"]) < 0.0 else 0.6)
		if m.mission_t >= t_pop + AL_LEAD - eta:
			return true
	return false


func _al_cover(at: Vector3) -> void:
	if Game.allies == null:
		return
	var n: int = Game.allies.fire_al(StorySortie.AL_GUNS, at, AL_COVER_R, AL_COVER_N)
	_al_t = m.mission_t
	if _log:
		LogBatch.out("RESUPPLY %.1f AL cover: %d AL rounds from %s over (%.0f, %.0f) ahead of the canisters%s" % [m.mission_t, n, StorySortie.AL_GUNS, at.x, at.z, "" if n > 0 else " (no guns)"])


## The mission's moving on (an exit beat, the bombers called): no salvo called, no rally held, nobody off to a canister
## (the Developer 2026-11-20: "one of the dudes didnt bother retreating back when the bombing run was called": Taka-3 on
## its perimeter post at the drop 7 km back while the flight went home ahead of the carpet).
func _moving_on() -> bool:
	if s != null and String(s.beat.get("id", "")).begins_with("exit"):
		return true
	return Game.bombing != null and bool(Game.bombing.active)


## The same for a wingman's walk to a container, but a timed hold isn't leaving: LASERJAGD's holds are "exit..." beats too, and their
## own salvo comes down on them. From 2026-11-20 to 2026-12-15 _moving_on kept the AI wing off it there, rounds or propellant.
func _leaving() -> bool:
	if Game.bombing != null and bool(Game.bombing.active):
		return true
	return _moving_on() and not bool((s.beat.get("until", {}) as Dictionary).get("timer", false))


## The player's rounds left over the full load, every gun: the hand guns' magazines and the pylon guns' (the Developer
## 2026-11-20: "my ammo was absolutely not at 25% ... I had 4 guns").
func _player_frac() -> float:
	if m.weapons == null:
		return 1.0
	var have := 0.0
	var full := 0.0
	for g0 in m.weapons.guns.get("arms", []):
		var g: Dictionary = m.weapons.main_barrel(g0)
		if g.has("mag") and int(g.get("ammo", 0)) > 0:
			have += float(Weapons.rounds_total(g))
			full += float(g["ammo"])
	for g in m.weapons.guns.get("pintles", []):
		if not g.get("melee", false) and int(g.get("ammo", 0)) > 0:
			have += float(Weapons.rounds_total(g) if g.has("mag") else int(g["left"]))  # ("ammo": the whole load, the hip rack's too)
			full += float(g["ammo"])
	return have / full if full > 0.0 else 1.0


func _rally_members(flight: String) -> Array:
	var r: Array = []
	for w in Game.wing:
		if w is Wingman and w.alive and w.phase == "mech" and not w.downed and flight_of(int(w.slot)) == flight:
			r.append(w)
	return r


func _rally_start(flight: String, at: Vector3) -> void:
	if s == null:
		return
	var r := {"at": at, "t0": m.mission_t, "posts": {}, "land_t": -1.0, "detour": false, "al": false}
	_rally[flight] = r
	if flight == "taka":
		if s.detour.is_empty() or s.detour.has("op_mark"):  # (a mission maker's mark waits: the flight's back to it after)
			s.set_detour({"pt": [at.x, at.z], "r": 250.0, "label": "RESUPPLY"})
			r["detour"] = true
	elif s.ss != null and s.ss.other != null:
		s.ss.other.rally_at = at
	var mem := _rally_members(flight)
	for k in mem.size():
		var a := TAU * float(k) / float(mem.size()) + 0.4
		var out := Vector3(sin(a), 0.0, cos(a))
		var post := at + out * RALLY_R
		var face := atan2(-out.x, -out.z)  # (facing out, away from the canisters)
		r["posts"][mem[k]] = [post, face]
		FlightNav.Rearm.back(mem[k])
		FlightNav.Rearm.send(mem[k], post, face, "rally_" + flight)
	if _log:
		LogBatch.out("RESUPPLY %.1f %s rallies on (%.0f, %.0f): %d on the perimeter (%.0f m)%s" % [m.mission_t, flight.to_upper(), at.x, at.z, mem.size(), RALLY_R,
			", the flight's lead on a detour to it" if r["detour"] else ""])


## THE CULL's RESUPPLY STOPS (the Developer's CULLING playtest 2026-11-22 #4 / #8: "is wasabi out of fuel?", "add proper
## stops for resupply and refuel using the new container for fuel": the whole of both flights at 0 % by 14 minutes, one ammo
## salvo a flight and nothing to refuel from): between herds, called by SortieHunt (_stop_tick), a salvo of ammunition canisters
## and two fuel tanks on a rally spot clear of the herds and out of the Laser-class' reach; the flight rallies round it as for
## its own salvo (_rally_start: posts facing out, each wingman in turn to a canister / a tank, _ai_drops), and the rally lasts
## until everyone's filled (propellant too) or STOP_MAX. Doesn't count against the flight's own emergency salvo. Host.
## Returns the rally spot (INF: nowhere safe now, or that flight's already rallying).
const STOP_MAX := 170.0  # s: a stop's longest (one tank: four wingmen and the player through it at FUEL_RATE, and the walks)
const STOP_AFTER := 80.0  # s after the last landed with somebody still short: over
func stop_drop(flight: String, near: Vector3, ammo_n := 2) -> Vector3:
	if _rally.has(flight) or not authority:
		return Vector3.INF
	var spot := _rally_spot(near, true)
	if spot == Vector3.INF:
		return Vector3.INF
	var opts: Dictionary = (_req_cfg() as Dictionary).duplicate()
	for k in ["max", "min_t", "rounds", "_doc"]:
		opts.erase(k)
	opts["clear"] = ""
	opts["team"] = null
	opts["pack"] = ""
	opts["flight"] = flight
	if ammo_n > 0:
		supply_drop([spot.x, spot.z], ammo_n, opts)
	var fo := opts.duplicate()
	fo["kind"] = "fuel"
	fo["quiet"] = ammo_n > 0  # (one warning for the pair)
	fo["sigma"] = 30.0  # (the fuel tank: aimed close, never wild, never a dead retro: the stop's whole point)
	fo["wild"] = 0.0
	fo["fail"] = 0.0
	fo["torn"] = 0.0
	fo["delay"] = float(opts.get("delay", 8.0)) + 3.0
	supply_drop([spot.x, spot.z], 2, fo)  # (two tanks: one's 250 % is short of five empty tanks, and two arms halve the queue)
	_rally_start(flight, spot)
	if _rally.has(flight):
		_rally[flight]["max"] = STOP_MAX
		_rally[flight]["after"] = STOP_AFTER
		_rally[flight]["fuel"] = true
		_rally[flight]["stop"] = true
	if _log:
		LogBatch.out("RESUPPLY %.1f %s RESUPPLY STOP on (%.0f, %.0f): %d canisters + 2 fuel tanks" % [m.mission_t, flight.to_upper(), spot.x, spot.z, ammo_n])
	return spot


## Where the supplies are (the AO: Misconduct counts them in, so going to your own resupply stop is never "leaving the area";
## the Overnight agent's DEEP STRIKE playtest 2026-11-23: a stop put 4 km outside it, the test pilot arrested for fetching it):
## every rally spot on, and every landed canister or fuel tank not yet empty.
func ao_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for fl in _rally:
		out.append(_rally[fl]["at"])
	for d in drops:
		if not d.is_empty() and String(d.get("state", "")) in ["landed", "open"]:
			out.append(d["pos"])
	return out


## Ammunition down and not taken yet: a landed or open canister with magazines in it (Taka's dry stop waits while there is).
func ammo_down() -> bool:
	for d in drops:
		if not d.is_empty() and String(d.get("state", "")) in ["landed", "open"] and int((d.get("load", {}) as Dictionary).get("mags", 0)) > 0:
			return true
	return false


## Propellant down and not taken yet: that flight's landed or open containers, the fuel tanks with them.
func _prop_down(flight: String) -> bool:
	for d in drops:
		if not d.is_empty() and String(d["state"]) in ["landed", "open"] and String(d.get("flight", "taka")) == flight and float((d["load"] as Dictionary).get("prop", 0.0)) > 1.0:
			return true
	return false


func rallying(flight: String) -> bool:
	return _rally.has(flight)


## That flight's newest landed fuel tank with propellant left in it (INF: none).
func fuel_at(flight: String) -> Vector3:
	for i in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[i]
		if d.is_empty() or String(d.get("kind", "")) != "fuel" or String(d.get("flight", "taka")) != flight or not String(d["state"]) in ["landed", "open"]:
			continue
		if float((d["load"] as Dictionary).get("prop", 0.0)) >= 1.0:
			return d["pos"]
	return Vector3.INF


func _rally_tick(_dt: float) -> void:
	if _rally.is_empty() or Engine.get_physics_frames() % 30 != 0:
		return
	for fl in _rally.keys():
		var r: Dictionary = _rally[fl]
		var by: String = "rally_" + String(fl)
		if not bool(r.get("al", true)) and _al_due(String(fl), r["at"]):
			r["al"] = true
			_al_cover(r["at"])
		var falling := false
		var any := false
		for d in drops:
			if d.is_empty() or String(d.get("flight", "taka")) != fl:
				continue
			any = true
			if String(d["state"]) in ["queued", "flight", "retro", "fall"]:
				falling = true
		if not falling and any and float(r["land_t"]) < 0.0:
			r["land_t"] = m.mission_t
		var at_can := 0
		for e in _ai_drop.values():
			if is_instance_valid(e["w"]) and flight_of(int(e["w"].slot)) == fl:
				at_can += 1
		var why := ""
		if _moving_on():
			why = "the flight's moving on"
		elif m.mission_t - float(r["t0"]) > float(r.get("max", RALLY_MAX)):
			why = "time"
		elif float(r["land_t"]) >= 0.0 and at_can == 0:
			var need := false
			var fuel: bool = bool(r.get("fuel", false)) or _prop_down(String(fl))  # (a stop's fuel tanks, or an ammunition container with propellant left)
			for w in _rally_members(fl):
				var nd := need_of(int(w.slot))
				if int(nd["mags"]) >= 1 or float(nd["shells"]) >= 0.08 or (fuel and float(nd["prop"]) >= 8.0):
					need = true
			if fuel and fl == flight_of(int(m.player.slot)) and m.player.alive and m.player.phase == "mech" and s._flat(m.player.pos, r["at"]) < 400.0 					and float(local_need()["prop"]) >= 15.0:
				need = true  # (the player at a stop's fuel tank, or with a container's propellant still to take)
			if not need:
				why = "everyone's loaded"
			elif m.mission_t - float(r["land_t"]) > float(r.get("after", RALLY_AFTER)):
				why = "the canisters are done"
		if why == "":
			# (back from a canister: on her post again)
			for w in r["posts"]:
				if is_instance_valid(w) and w.alive and w.phase == "mech" and not FlightNav.Rearm.out.has(w) and not _ai_drop.has(int(w.slot)):
					var pf: Array = r["posts"][w]
					FlightNav.Rearm.send(w, pf[0], float(pf[1]), by)
			continue
		for w in FlightNav.Rearm.of(by):
			FlightNav.Rearm.back(w, "the resupply's over")
		if bool(r["detour"]) and s != null:
			s.set_detour({})
		if fl == "shiden" and s != null and s.ss != null and s.ss.other != null:
			s.ss.other.rally_at = Vector3.INF
		_rally.erase(fl)
		if _log:
			LogBatch.out("RESUPPLY %.1f %s's rally over (%s), %.0f s after the call" % [m.mission_t, fl.to_upper(), why, m.mission_t - float(r["t0"])])


func tick(dt: float) -> void:
	_t += dt
	if int(_t * 2.0) != int((_t - dt) * 2.0):
		_req_hint_tick()
	if _t <= dt:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--rs-request-at="):
				var t0 := float(a.substr(16))
				_req_test = [t0, t0 + 5.0, t0 + 80.0]
	if not _req_test.is_empty() and m.mission_t >= float(_req_test[0]):
		_req_test.pop_front()
		LogBatch.out("RESUPPLY %.1f (test) key 6" % m.mission_t)
		request_input()
	if _defer_convoy and m.mission_t > 0.5:
		_defer_convoy = false
		_convoy_setup({})
		LogBatch.out("RESUPPLY (test) convoy planned from the flight: %d trucks, route %d pts, %.0f m, the frame at (%.0f, %.0f)" % [trucks.size(), route.size(), _route_len(), frame_at.x, frame_at.z])
	if not _call_held.is_empty() and not LandingCraft.brings_convoy():
		var held := _call_held
		_call_held = []
		cue(held)
	_test_tick()
	var rq := Hitch.ts()  # (--cpuprof: rs.* parts of the resupply tick, perf pass 2026-12-05)
	if not trucks.is_empty():
		_convoy_tick(dt)
		rq = Hitch.lap2("rs.convoy", rq)
		if rigs:
			_rig_visual(dt)  # (every machine, every state: the rigs ride their trucks)
			rq = Hitch.lap2("rs.rigs", rq)
	if not drops.is_empty() or not _drop_pending.is_empty():
		_drops_tick(dt)
		rq = Hitch.lap2("rs.drops", rq)
	if authority:
		_rearm_t -= dt
		if _rearm_t <= 0.0:
			# (FlightNav.Rearm's safety net, once a second whatever's on: it ran only once a canister had come down, so a trip to the
			# frame that nothing ended (its own clock stopped with the frame) had no timeout at all: list item 24)
			_rearm_t = 1.0
			FlightNav.Rearm.tick()
		_team_tick(dt)
		rq = Hitch.lap2("rs.team", rq)
		_clear_watch()
		if not drops.is_empty():
			_ai_drops(dt)
		_ai_call_tick(dt)
		_rally_tick(dt)
		rq = Hitch.lap2("rs.ai", rq)
	if not authority and hold_left > 0.0:
		hold_left = maxf(hold_left - dt, 0.0)
	_local_tick(dt)
	Hitch.lap2("rs.local", rq)


func cue(c: Array, ago := 0.0) -> bool:
	if not authority:
		return true  # (the host's: its events reach us)
	match String(c[1]):
		"convoy_call":
			if ago <= 0.0 and trucks.is_empty() and LandingCraft.brings_convoy():
				# (called with their landing craft still coming in: held till the trucks are aboard her (tick). Set up here, on the host
				# alone, they took the ids of the vehicles landing with them: a guest had tanks standing in the bays and the rigs
				# wherever the next vehicles were, HIVE BEACH: HORDE, NDIV-7S)
				_call_held = c
				return true
			if c.size() > 2 and c[2] is Dictionary and trucks.is_empty():
				_convoy_setup(c[2])
			elif trucks.is_empty() and bool((cfg.get("convoy", {}) as Dictionary).get("later", false)):
				_convoy_setup(cfg["convoy"])  # (a "later" convoy: here now, at the start of its road)
			# ([t, "convoy_call", setup | false, ahead]: the trucks already `ahead` s down the road when it's called (LASERJAGD's
			# hold: the frame up while there's still a hold to rearm in, the Developer 2026-11-19 "bring them in much faster")
			convoy_call(ago + (float(c[3]) if c.size() > 3 and (c[3] is float or c[3] is int) else 0.0))
		"convoy_pack":
			convoy_pack()
		"supply_drop":
			supply_drop(c[2] if c.size() > 2 else "flight", int(c[3]) if c.size() > 3 else 0, c[4] if c.size() > 4 and c[4] is Dictionary else {}, ago)
		"frame_all":
			# [t, "frame_all"(, false)]: THE DIVERT (THE SEAWALL, the Developer 2026-11-04: "a landing on the mountain base top
			# bit where the elevator is, re-arm and refuel at the frames there, go back out"): every one of the flight's AI
			# takes a bay in turn whatever it needs and even with BETA about; the until "flight_rearmed" waits on the whole
			# flight (the humans too) having been through one. false: the order's over.
			all_on = not (c.size() > 2 and c[2] is bool and not c[2])
			all_done.clear()
			_all_on_t = m.mission_t
			if all_on:
				# (a claim from THE HOLD still open (a wingman low on rounds sent 9 km to the pad) dropped: the divert's follow
				# kept them on the lead and they sat out its 300 s waiting on it, none rearmed: 2026-11-05 audit. Each takes a bay
				# afresh once at the pad: _ai_tick's "ordered")
				for sl in _ai_bay.keys():
					# (one already in a bay stays and finishes: thrown out mid-clamp it counted "through" with nothing loaded, the
					# flight rearmed with none of it rearmed, BEACHHEAD's FOB 2026-11-06)
					if not _bay_of(int(sl)):
						_ai_release(int(sl), "THE DIVERT's own order now")
			if _log:
				LogBatch.out("RESUPPLY %.1f THE DIVERT: %s" % [m.mission_t, "the whole flight through the bays" if all_on else "over"])
		_:
			return false
	return true


func until(u: Dictionary, to: String) -> String:
	if u.has("convoy_open") and cv_state == "open":
		return to
	if u.has("flight_rearmed") and all_on and _flight_through():
		return to
	if u.has("convoy_done") and cv_state in ["gone", "lost", "packing"]:
		return to
	if u.has("convoy_lost") and cv_state == "lost":
		return String(u["convoy_lost"])
	if u.has("fob_lost") and not _fob_usable():
		return String(u["fob_lost"])  # (a restock that goes to the FOB: its trucks gone, never landed, or no bay left)
	if u.has("drop_landed") and not _salvo.is_empty():
		var all_down := true
		for j in _salvo:
			all_down = all_down and String(drops[j].get("state", "")) in ["landed", "open", "empty", "burned"]
		if all_down:
			return to
	if u.has("drop_secured") and opened_n >= int(u["drop_secured"]):
		return to
	if (u.has("drop_secured") or u.has("drop_secured_new")) and _drop_unwanted():
		return to  # (the canisters are down and nobody has a use for one: topped up before they landed)
	if u.has("drop_secured_new"):
		var bid := String(s.beat.get("id", ""))
		if bid != _opened_beat:
			_opened_beat = bid
			_opened_base = opened_n
		if opened_n - _opened_base >= int(u["drop_secured_new"]):
			return to
	if u.has("drop_lost") and not _salvo.is_empty() and _salvo_t >= m.mission_t - float(s.beat_t) - 0.01:
		# ("drop_lost": beat: every canister of the last salvo burned before it was opened: that beat; OPERATION: BEACHHEAD's
		# restock all lased and the story waited on, the Developer 2026-11-04: "restock got shot down but mission didn't update")
		var all_burned := true
		for j in _salvo:
			all_burned = all_burned and String(drops[j].get("state", "")) == "burned"
		if all_burned:
			return String(u["drop_lost"])
	return ""


## This beat's salvo is on the ground and the whole flight is full: nothing to wait for (a beat waiting on a canister being opened
## sat out its timer, 2026-11-09).
func _drop_unwanted() -> bool:
	if _salvo.is_empty() or _salvo_t < m.mission_t - float(s.beat_t) - 0.01:
		return false
	var landed := false
	for j in _salvo:
		var st := String(drops[j].get("state", ""))
		if not st in ["landed", "open", "empty", "burned"]:
			return false
		landed = landed or st != "burned"
	if not landed:
		return false
	for w in Game.wing:
		if w.alive and not OtherWing.owns(w.slot) and (not "phase" in w or w.phase == "mech") and _needs(need_of(int(w.slot))):
			return false
	return not (m.player.alive and m.player.phase == "mech" and _needs(need_of(int(m.player.slot))))


## A pilot at the open frames (the lead's "form up" holds off: Story._drift_bark).
const AT_FRAMES_R := 160.0
func at_frames(who) -> bool:
	return cv_state in ["open", "deploying"] and s._flat(who.pos, frame_at) < AT_FRAMES_R


## Is there still a FOB to rearm at? (its trucks ashore, alive, and at least one bay with its rig truck)
func _fob_usable() -> bool:
	if trucks.is_empty() or cv_state in ["lost", "gone", "packing"]:
		return false
	for i in bays.size():
		if _bay_ok(i):
			return true
	return bays.is_empty()  # (still rolling: the bays aren't laid out yet)


## Can the flight still rearm here? (StorySortie._dry: running dry isn't a recall while it can.)
func can_rearm() -> bool:
	if cv_state in ["rolling", "deploying"]:
		return true
	if cv_state == "open":
		var st := stock()
		if int(st["mags"]) > 0 or float(st["shells"]) > 0.05:
			return true
	if not _drop_pending.is_empty():
		return true
	for d in drops:
		if not d.is_empty() and String(d["state"]) in ["queued", "flight", "retro", "fall", "landed", "open"] and int(d.get("load", {}).get("mags", 1)) > 0:
			return true
		if d.has("ready_t") and rack_kind(d) != "fuel":
			return true  # (a placed one, full again soon)
	return false


## The test autopilot (--auto=story): where to go to resupply, or INF.
func ap_rearm() -> Vector3:
	if my_bay >= 0:
		return bay_point(my_bay)  # (in a bay: stay till the frame's done)
	var nd := local_need()
	var low := mags36(nd) >= 1 or float(nd["prop"]) >= 45.0 or float(nd["shells"]) >= 0.5
	low = low or (all_on and not all_done.has(int(m.player.slot)) and m.player.pos.distance_to(frame_at) < ALL_NEAR)  # (THE DIVERT)
	if not _ap_go and low:
		_ap_go = true
	elif _ap_go and not _needs(nd) and not (all_on and not all_done.has(int(m.player.slot))):
		_ap_go = false
	if not _ap_go:
		return Vector3.INF
	if my_bay >= 0:
		return bay_point(my_bay)
	var best := Vector3.INF
	var bd := 2600.0
	if cv_state in ["open", "deploying"]:  # (deploying: walk over while it goes up)
		var st := stock()
		if int(st["mags"]) > 0 or float(st["prop"]) > 1.0:
			for i in bays.size():
				var sl := int(bays[i]["slot"])
				if (sl < 0 and _bay_ok(i)) or sl == int(m.player.slot):
					var d: float = s._flat(m.player.pos, bay_point(i))
					if d < bd:
						bd = d
						best = bay_point(i)
	for d in drops:
		if not d.is_empty() and String(d["state"]) in ["landed", "open"] and not (d.has("placed") and not _wants_from(nd, d["load"])):
			var dd: float = s._flat(m.player.pos, d["pos"])
			if dd < bd:
				bd = dd
				best = d["pos"]
	if best == Vector3.INF:
		_ap_go = false
	return best


# =========================================================================================
# Local: the HUD, the marker, the cockpit gesture, the reports (every machine, its own pilot)
# =========================================================================================

func _local_tick(dt: float) -> void:
	var p = m.player
	var hud = m.hud
	my_bay = -1
	for i in bays.size():
		if int(bays[i]["slot"]) == int(p.slot):
			my_bay = i
	var link := 0
	var panel := {}
	if my_bay >= 0:
		var b: Dictionary = bays[my_bay]
		var ph := int(b["ph"])
		var pl: Dictionary = b.get("plan", {})
		link = 1 if ph <= 1 else 2
		var steps := ["CLAMP", "MAGS %d/%d" % [int(b["got"]["mags"]), int(pl.get("mags", 0))], "PINTLE", "PROP +%.0f%%" % float(b["got"]["prop"]), "RELEASE"]
		var total := T_CLAMP + T_MAG * float(pl.get("mags", 0)) + (T_SHELLS if float(pl.get("shells", 0.0)) > 0.0 else 0.0) + float(pl.get("prop", 0.0)) / PROP_RATE
		var done := 0.0
		match ph:
			1:
				done = float(b["t"])
			2:
				done = T_CLAMP + T_MAG * float(b["got"]["mags"]) + float(b["t"])
			3:
				done = T_CLAMP + T_MAG * float(pl.get("mags", 0)) + float(b["t"])
			4:
				done = total - (float(pl.get("prop", 0.0)) - float(b["got"]["prop"])) / PROP_RATE
		panel = {"title": "RELOADING FRAME - BAY %d" % (my_bay + 1), "steps": steps, "step": ph - 1, "prog": clampf(done / maxf(total, 0.1), 0.0, 1.0),
			"note": "THE LIFT IS TAKING YOU DOWN - STAND STILL" if lift != null and not lift.lift_down() else "STAND STILL - LEAVE THE BAY TO ABORT", "stock": _stock_short()}
	elif _frame != null and cv_state == "open" and s._flat(p.pos, frame_at) < 90.0:
		var free := false
		for b in bays:
			free = free or int(b["slot"]) < 0
		panel = {"title": "RELOADING FRAME", "steps": [], "step": -1, "prog": -1.0,
			"note": ("LAND AND STAND STILL TO REARM" if not on_feet(p) else "WALK INTO A FREE BAY AND STAND STILL" if free else "ALL BAYS BUSY - WAIT") if _needs(local_need()) else "FULLY LOADED", "stock": _stock_short()}
	# a canister being opened (our own count: the host's word decides)
	var k7: bool = _gear_pressed("gear_shield") and p.input_enabled  # (looked at every tick, answered by the container it was pressed at)
	_live = self
	_rack_d = {}
	for d in drops:
		if d.is_empty() or not String(d["state"]) in ["landed", "open", "empty"]:
			continue
		var dd: float = s._flat(p.pos, d["pos"])
		var near: bool = dd < OPEN_R and p.alive and p.phase == "mech" and rack_kind(d) != "fuel"
		var at_it: bool = near and on_feet(p) and Vector2(p.vel.x, p.vel.z).length() < STILL
		if at_it and String(d["state"]) == "open":
			_rack_d = d
		if near and k7:
			_rack_key(d, at_it)
			k7 = false
		var cool := _cool_note(d)  # (a placed one's cooldown)
		if String(d["state"]) == "empty":
			if cool != "" and panel.is_empty() and dd < (FUEL_R if rack_kind(d) == "fuel" else OPEN_R) and p.alive and p.phase == "mech":
				panel = {"title": ("FUEL TANK %d" % (int(d["i"]) + 1)) if rack_kind(d) == "fuel" else "SUPPLY CONTAINER %d: %s" % [int(d["i"]) + 1, _rack_name(d)], "steps": [], "step": -1,
					"prog": clampf(1.0 - (float(d["ready_t"]) - m.mission_t) / maxf(float(d.get("refill_s", 1.0)), 1.0), 0.0, 1.0), "note": "EMPTY - WAIT   " + cool, "stock": ""}
			continue  # (only for its answer to 7, and its cooldown)
		if rack_kind(d) == "fuel":
			# (the fuel tank: the arm's out to us, coupled, pumping; the gauge our own tank)
			if dd < FUEL_R and p.alive and p.phase == "mech":
				var feet := on_feet(p)
				var mine := feet and int(d.get("arm_slot", -1)) == int(p.slot)
				var ak := float(d.get("arm_k", 0.0))
				var full := _tank_room(p) < 0.5
				panel = {"title": "FUEL TANK %d - %s" % [int(d["i"]) + 1, "INTACT" if float(d["dmg"]) >= 1.0 else ("DAMAGED" if float(d["dmg"]) >= 0.6 else "SMASHED")],
					"steps": ["ARM OUT", "COUPLE", "PUMP"], "step": (2 if ak >= 1.0 else (1 if ak > 0.6 else 0)) if mine else -1, "prog": clampf(float(p.propellant) / maxf(p.prop_cap(), 1.0), 0.0, 1.0) if mine else -1.0,
					"note": "FULL - YOU CAN GO" if full else "LAND AND STAND STILL BY IT" if not feet else ("PUMPING - STAND STILL" if mine and ak >= 1.0 else ("STAND STILL" if mine else ("ARM BUSY - WAIT" if int(d.get("arm_slot", -1)) >= 0 else "STAND STILL BY IT"))), "stock": cool}
				if mine and ak >= 1.0:
					link = 2
			continue
		var gear: Array = _gear_note(d) if at_it and String(d["state"]) == "open" and _gear_left(d) > 0 else NO_GEAR  # ([what can be taken, the lines])
		var gear_lines: Array = gear[1]
		var title := "SUPPLY CONTAINER %d: %s" % [int(d["i"]) + 1, _rack_name(d)]
		if at_it and not _can_take(d, local_need()) and not gear_lines.is_empty():
			_open_t.erase(int(d["i"]))
			panel = {"title": title, "steps": [], "step": -1, "prog": -1.0, "note": cool, "lines": gear_lines, "stock": "", "take": gear[0]}
		elif at_it and (_can_take(d, local_need()) or (String(d["state"]) == "landed" and _gear_left(d) > 0)):
			var key := int(d["i"])
			_open_t[key] = float(_open_t.get(key, 0.0)) + dt
			var need_t := OPEN_S if String(d["state"]) == "landed" else TAKE_S
			link = 1 if float(_open_t[key]) < need_t * 0.5 else 2
			panel = {"title": title,
				"steps": ["CONNECT", "BLOW BOLTS", "LOAD"], "step": mini(int(float(_open_t[key]) / need_t * 3.0), 2), "prog": clampf(float(_open_t[key]) / need_t, 0.0, 1.0),
				"note": "STAND STILL", "lines": gear_lines, "stock": cool, "take": gear[0]}
		else:
			_open_t.erase(int(d["i"]))
			if near and (_gear_left(d) > 0 or (not on_feet(p) and _can_take(d, local_need()))) and panel.is_empty():  # (by it, something for us, but moving or off the ground)
				panel = {"title": title, "steps": [], "step": -1, "prog": -1.0,
					"note": _drop_note(on_feet(p), String(d["state"]) == "open", _gear_left(d) > 0), "stock": cool}
			elif near and cool != "" and panel.is_empty():  # (used, nothing left in it for this machine)
				panel = {"title": title, "steps": [], "step": -1, "prog": -1.0, "note": cool, "stock": ""}
	if panel.is_empty():
		panel = _nav_hint()
	hud.supply = panel
	Game.supply_link = link if p.alive and p.phase == "mech" else 0
	_marks_acc += dt
	if _marks_acc >= 0.1:
		_marks(_marks_acc)  # (the minimap's crates and the world marker: 10 Hz is plenty)
		_marks_acc = 0.0
	_report(dt)


var _marks_acc := 0.0


var _open_t := {}


func _stock_short() -> String:
	var st := stock()
	return "STOCK  MAG %d   PINTLE %.1f   PROP %.0f" % [int(st["mags"]), float(st["shells"]), float(st["prop"])]


## Low and something's out there: where it is (a line under the panel).
func _nav_hint() -> Dictionary:
	var p = m.player
	if not p.alive or p.phase != "mech":
		return {}
	if hold_left > 0.0:
		return {"title": "", "steps": [], "step": -1, "prog": -1.0, "note": "GUNS HOLDING THE SUPPLY ROUNDS - %d LASER-CLASS UP - TAKE THEM DOWN  %d S" % [hold_up, ceili(hold_left)], "stock": ""}
	var nd := local_need()
	var low := mags36(nd) >= 1 or float(nd["prop"]) >= 40.0 or float(nd["shells"]) >= 0.5
	if not low:
		return {}
	var best := ""
	var bd := 3500.0
	if cv_state == "open" and _frame != null and _can_load(nd, stock()):
		var d: float = s._flat(p.pos, frame_at)
		if d < bd:
			bd = d
			best = "RELOADING FRAME  %03d / %d M" % [_brg(frame_at), roundi(d)]
	for d2 in drops:
		if not d2.is_empty() and String(d2["state"]) in ["landed", "open"] and _wants_from(nd, d2["load"]):  # (one with only magazines left is no use to a dry tank)
			var dd: float = s._flat(p.pos, d2["pos"])
			if dd < bd:
				bd = dd
				best = "SUPPLY CONTAINER %d (%s)  %03d / %d M" % [int(d2["i"]) + 1, _rack_name(d2), _brg(d2["pos"]), roundi(dd)]
	if best == "":
		for d2 in drops:  # (nothing to be had now: the nearest placed one that's on its cooldown)
			if d2.has("ready_t") and _wants_from(nd, _dr_load(d2, 1.0)):
				var dd: float = s._flat(p.pos, d2["pos"])
				if dd < bd:
					bd = dd
					best = "SUPPLY CONTAINER %d (%s)  %s  %03d / %d M" % [int(d2["i"]) + 1, _rack_name(d2), _cool_note(d2), _brg(d2["pos"]), roundi(dd)]
	if best == "" and cv_state in ["rolling", "deploying"]:
		best = "SUPPLY CONVOY INBOUND - THE FRAME AT %03d / %d M" % [_brg(frame_at), roundi(s._flat(p.pos, frame_at))]
	if best == "":
		return {}
	return {"title": "", "steps": [], "step": -1, "prog": -1.0, "note": best, "stock": ""}


func _brg(at: Vector3) -> int:
	var p = m.player
	return roundi(fposmod(rad_to_deg(atan2(at.x - p.pos.x, -(at.z - p.pos.z))), 360.0)) % 360


## The minimap's green crates (the frame, each landed canister, the trucks on the road) and the world
## marker on the nearest when the pilot needs it.
func _marks(dt: float) -> void:
	var hud = m.hud
	var mk: Array = []
	var nd := local_need()
	var low := _needs(nd) and (int(nd["mags"]) >= 1 or float(nd["prop"]) >= 25.0)
	if _frame != null and cv_state == "open":
		mk.append({"pos": frame_at, "label": "FRAME", "hot": low})
	elif cv_state == "rolling":
		var ft = _truck("frame")
		if ft != null:
			mk.append({"pos": ft["u"].pos, "label": "CONVOY", "hot": false})
	for d in drops:
		if not d.is_empty() and (String(d["state"]) in ["landed", "open"] or d.has("ready_t")):
			mk.append({"pos": d["pos"], "label": "SUPPLY" if _gear_left(d) <= 0 else ("RIFLES" if rack_kind(d) == "guns" else "MELEE"), "hot": low and _wants_from(nd, d["load"])})
	hud.supply_marks = mk
	var target := Vector3.INF
	var r := 14.0
	var on := false
	if low and m.player.alive and m.player.phase == "mech":
		var bd := 2500.0
		if cv_state == "open" and _frame != null and (my_bay >= 0 or _can_load(nd, stock())):
			for i in bays.size():
				if (int(bays[i]["slot"]) < 0 and _bay_ok(i)) or i == my_bay:
					var d: float = s._flat(m.player.pos, bay_point(i))
					if d < bd:
						bd = d
						target = bay_point(i)
						r = BAY_R
						on = i == my_bay
		for d2 in drops:
			if not d2.is_empty() and String(d2["state"]) in ["landed", "open"] and (_open_t.has(int(d2["i"])) or _wants_from(nd, d2["load"])):
				var dd: float = s._flat(m.player.pos, d2["pos"])
				if dd < bd:
					bd = dd
					target = d2["pos"]
					r = OPEN_R
					on = _open_t.has(int(d2["i"]))
	hud.supply_to = Vector3.INF if on else target  # (an arrow at the screen's edge while it's off screen: Hud._supply_arrow)
	if target == Vector3.INF:
		if _marker != null:
			_marker.hide_all()
		return
	if _marker == null:
		_marker = WaypointMarker.new()
		add_child(_marker)
		_marker.designate()
	_marker.show_spot(target, r, on, s._flat(m.player.pos, target), dt)


## Clients report what they're missing (the host plans their loads from it).
func _report(dt: float) -> void:
	if authority or not Net.online():
		return
	if not (cv_state in ["rolling", "deploying", "open"] or not drops.is_empty()):
		return
	_rep_t -= dt
	if _rep_t > 0.0:
		return
	_rep_t = 1.5
	var nd := local_need()
	var ammo := 1.0
	if s.ss != null:
		ammo = s.ss.player_ammo
	Net.send_sortie_ev("supply", {"prop": float(m.player.propellant), "cap": m.player.prop_cap(), "ammo": ammo, "mm": int(nd["mags"]), "top": bool(nd.get("top", false)), "ms": snappedf(float(nd["shells"]), 0.01)})


# =========================================================================================
# The network
# =========================================================================================

func _send(d: Dictionary) -> void:
	if authority and Net.online():
		Net.send_sortie_ev("rs", d)


## Lines still waiting that the news has overtaken (the convoy's gone: no "cover the trucks").
func _drop_stale(ids: Array) -> void:
	if s == null:
		return
	s._queue = (s._queue as Array).filter(func(q): return not (String(q[1]) in ids))


## CP's answer to a pilot's own supply call (request "cp_answer": true; HIVE BEACH: HORDE, the Developer 2026-11-21: "Yes, CP answers"):
## a reply to the pilot, so it's said even under the mission's "quiet" rule.
const REQ_ANSWER := "st_rs_cp_req_"


func _say(id: String, urgent: bool) -> void:
	if id == "" or s == null:
		return
	if bool(cfg.get("quiet", false)) and not id.begins_with(REQ_ANSWER) and Game.radio != null and Game.radio.EVENTS.has(id) and String(Game.radio.EVENTS[id][0]) in ["CP", "FD"]:
		return  # (the mission's "resupply": {"quiet": true}: CP and fire direction keep off the air, the flight's own calls only; OPERATION: BEACHHEAD, the Developer 2026-11-04: "CP needs to shut up")
	s._queue_line(id, 0.0, urgent)


func _on_net(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind == "rs_req":
		if authority:
			request_drop(from_slot)  # (a client pilot's key 6)
		return
	if kind == "rs_gear":
		if authority:
			_gear_grant(from_slot, int(d.get("i", -1)), String(d.get("g", "")))
		return
	if kind == "supply":
		if authority and d.has("mm"):
			reports[from_slot] = {"mm": int(d["mm"]), "top": bool(d.get("top", false)), "ms": float(d.get("ms", 0.0)), "prop": float(d.get("prop", 100.0)), "cap": float(d.get("cap", 100.0)), "t": m.mission_t}
		return
	if kind != "rs" or authority:
		return
	var k := String(d.get("k", ""))
	match k:
		"cv_go":
			if cv_state == "idle":
				cv_state = "rolling"
				_cv_t = 0.0
		"cv_frame":
			frame_at = Vector3(float(d["x"]), 0, float(d["z"]))
			frame_at.y = Terrain.height(frame_at.x, frame_at.z)
			frame_yaw = float(d["yaw"])
			cv_state = "deploying"
			_cv_t = 0.0
			_build_frame()
			if m.sfx != null:
				m.sfx.play("rs_truck_arrive", -2.0, 0.04, s._flat(m.player.pos, frame_at), 1.0, 160.0)
			LogBatch.out("RESUPPLY CLIENT %.1f the frame deploying at (%.0f, %.0f)" % [m.mission_t, frame_at.x, frame_at.z])
		"req_no":
			m.hud.toast(String(d.get("why", "")).left(60), 2.5)
		"cv_state":
			cv_state = String(d["state"])
			_cv_t = 0.0
			if cv_state == "lost":
				_drop_stale([LINES["escort"], LINES["convoy_1min"], LINES["convoy_hit"], LINES["truck_lost"]])
			LogBatch.out("RESUPPLY CLIENT %.1f convoy %s" % [m.mission_t, cv_state])
		"bays":
			var bl: Array = d.get("b", [])
			for i in mini(bl.size(), bays.size()):
				var e: Array = bl[i]
				var b: Dictionary = bays[i]
				b["slot"] = int(e[0])
				b["ph"] = int(e[1])
				b["t"] = float(e[2])
				b["plan"] = {"mags": int(e[3]), "shells": float(e[5]), "prop": float(e[6])}
				b["got"] = {"mags": int(e[4]), "shells": 0.0, "prop": float(e[7])}
			var st: Array = d.get("st", [0, 0, 0])
			_client_stock = st
			for tk in trucks:
				tk["stock"] = {"mags": 0, "shells": 0.0, "prop": 0.0}
			if not trucks.is_empty():
				trucks[0]["stock"] = {"mags": int(st[0]), "shells": float(st[1]), "prop": float(st[2])}
		"team":
			# (the hunt team: who the SL's call names, and our own detour if we're in it)
			_team_local(bool(d.get("on", false)), String(d.get("g", "")), int(d.get("h", -1)), int(d.get("w", -1)))
			LogBatch.out("RESUPPLY CLIENT %.1f TEAM %s: slots %02d + %02d after %s's Laser-class" % [m.mission_t, "SENT" if bool(d.get("on", false)) else "OVER", int(d.get("h", -1)), int(d.get("w", -1)), d.get("g", "")])
		"gh":
			hold_left = float(d.get("left", 0.0))
			hold_up = int(d.get("up", 0))
		"snd":
			_bay_sound_local(int(d["i"]), String(d["s"]))
		"restock":
			if int(d["slot"]) == int(m.player.slot):
				_apply_local(int(d["mags"]), float(d["shells"]), float(d["prop"]), String(d.get("src", "host")) + " (host)")
		"dr_fire":
			_dr_spawn(d.get("c", []))
			LogBatch.out("RESUPPLY CLIENT %.1f %d canisters fired" % [m.mission_t, (d.get("c", []) as Array).size()])
		"dr_burn":
			var i := int(d["i"])
			if i < drops.size() and not drops[i].is_empty():
				drops[i]["pos"] = Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
				lased_n += 1
				if bool(d.get("fall", false)):
					drops[i]["state"] = "fall"
					drops[i]["dmg"] = 0.3
				else:
					drops[i]["state"] = "burned"
				LogBatch.out("RESUPPLY CLIENT %.1f canister %d LASED (%s)" % [m.mission_t, i, "falls" if bool(d.get("fall", false)) else "destroyed"])
		"dr_land":
			var i := int(d["i"])
			if i < drops.size() and not drops[i].is_empty():
				var at := Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
				var dd: Dictionary = drops[i]
				dd["pos"] = at
				dd["dmg"] = float(d["dmg"])
				dd["state"] = "landed"
				dd["load"] = _dr_load(dd, float(d["dmg"]))
				_dr_impact(dd)
				# (our own pilot under it: each machine hurts its own)
				var hurt := 6.0 if float(d["dmg"]) >= 1.0 else (16.0 if float(d["dmg"]) >= 0.6 else 55.0)
				if s._flat(m.player.pos, at) < HAZARD_R and m.player.alive and m.player.phase == "mech":
					m.player.take_damage("torso", hurt, "SUPPLY CONTAINER", (m.player.pos - at).normalized())
				LogBatch.out("RESUPPLY CLIENT %.1f canister %d LANDED at (%.0f, %.0f) dmg %.1f" % [m.mission_t, i, at.x, at.z, float(d["dmg"])])
		"gear":
			var gi := int(d["i"])
			if gi < drops.size() and not drops[gi].is_empty():
				_gear_stock(drops[gi])[GEAR[String(d["g"])]] = int(d["left"])
			_gear_apply(int(d["slot"]), String(d["g"]), int(d.get("h", -1)))
		"dr_cd", "dr_full":
			var ci := int(d.get("i", -1))
			if ci >= 0 and ci < drops.size() and drops[ci].has("placed"):
				if k == "dr_full":
					_pod_full(drops[ci])
				else:
					drops[ci]["ready_t"] = m.mission_t + float(d.get("in", 0.0))
					LogBatch.out("RESUPPLY CLIENT %.1f container %d used: full again in %.0f s" % [m.mission_t, ci, float(d.get("in", 0.0))])
		"fu_arm":
			var fi := int(d["i"])
			if fi < drops.size() and not drops[fi].is_empty():
				drops[fi]["arm_slot"] = int(d["slot"])
		"dr_open":
			var i := int(d["i"])
			if i < drops.size() and not drops[i].is_empty():
				var first := bool(d.get("first", false))
				drops[i]["state"] = String(d.get("state", "open"))
				var ld = d.get("ld", [])
				if ld is Array and ld.size() == 3:
					drops[i]["load"] = {"mags": int(ld[0]), "shells": float(ld[1]), "prop": float(ld[2])}
				if first and not drops[i].has("placed"):
					opened_n += 1
				_dr_opened_fx(drops[i], first)
				LogBatch.out("RESUPPLY CLIENT %.1f canister %d opened by slot %d (%s)" % [m.mission_t, i, int(d["slot"]), drops[i]["state"]])
	if d.has("say") and String(d["say"]) != "":
		_say(String(d["say"]), bool(d.get("urgent", false)))
	if d.has("say2") and String(d["say2"]) != "":
		_say(String(d["say2"]), false)


var _client_stock: Array = []


# =========================================================================================
# Tests and the summary
# =========================================================================================

func _test_tick() -> void:
	for v in _visits:
		if m.mission_t >= v[2] and m.mission_t < v[3] and m.player.alive and m.player.phase == "mech":
			if not v[4]:
				v[4] = true
				_drained = false  # (with --rs-drain: low again for each)
				LogBatch.out("RESUPPLY TEST %.1f the test pilot set down at (%.0f, %.0f)" % [m.mission_t, v[0], v[1]])
			m.player.pos = Vector3(v[0], Terrain.height(v[0], v[1]), v[1])
			m.player.vel = Vector3.ZERO
	if _lose_gun and authority and not has_meta("lg") and m.mission_t > 2.0:
		set_meta("lg", true)
		for w in Game.wing:
			if w is Wingman and flight_of(int(w.slot)) == "taka" and w.alive and w.model != null and not w.rifle_out(1):
				w.lose_hand_gun(1)
				w.model.drop_gun(1)
				LogBatch.out("RESUPPLY (test) %s without its right gun" % w.callsign)
				break
	if (_drain or _drain_wing) and not _drained and m.mission_t > 1.0:
		_drained = true
		if m.weapons != null and not _drain_fuel:
			for g0 in m.weapons.guns.get("arms", []):
				var g: Dictionary = m.weapons.main_barrel(g0)
				if g.has("mag"):
					g["spare"] = 0
					g["left"] = int(g["mag"]) if g0 == m.weapons.guns["arms"][0] else 0
				var b: Dictionary = m.weapons.alt_barrel(g0)
				if not b.is_empty():
					b["spare"] = 0
					b["left"] = 1  # (the 120 mm all but spent too: the restock must fill it)
			for g0 in m.weapons.guns.get("pintles", []):
				var g: Dictionary = m.weapons.main_barrel(g0)
				if not g.get("melee", false):
					g["left"] = int(int(g.get("ammo", 0)) * 0.25)
					if g.has("mag"):
						g["spare"] = 0
			m.weapons._racks_synced = false
		m.player.propellant = minf(m.player.propellant, _drain_prop)
		LogBatch.out("RESUPPLY TEST %.1f the test pilot drained: %s" % [m.mission_t, _supply_str(int(m.player.slot))])
		if _drain_wing and authority:
			for w in Game.wing:
				if w is Wingman and not OtherWing.owns(w.slot):
					if not _drain_fuel:
						w.ammo["rifle"] = [0, 0] if _dry_wing else [120, 0]
						w.spare_mags = [0, 0]
					if _dry_wing:
						w.ammo["cannon"] = [0, 0]  # (--rs-dry-wing: nothing at all to shoot: THE DRY RULE's test)
					w.propellant = minf(w.propellant, _drain_prop if _drain_fuel else (60.0 if _dry_wing else 40.0))
					LogBatch.out("RESUPPLY TEST %.1f %s drained: %s" % [m.mission_t, w.callsign, _supply_str(int(w.slot))])
	if bool(_dbg.get("nest_down", false)) and not _nest_downed and m.mission_t > _nest_down_at and authority and (s.groups as Dictionary).has("nest"):
		# (a debug scene after the hunt: the wave's Laser-class dead as if it had been flown; the hold wave's live)
		_nest_downed = true
		var ni := int(s.groups["nest"])
		var n := 0
		var live: Array = m.swarm.lasers.filter(func(c): return Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == ni)
		for k in maxi(live.size() - _nest_keep, 0):
			m.swarm.hit(live[k], 99999.0, Vector3.ZERO)
			n += 1
		LogBatch.out("RESUPPLY TEST %.1f the hunted wave's %d Laser-class killed (as if the hunt had been flown)" % [m.mission_t, n])
	if authority and not _kill_lz.is_empty() and m.mission_t >= float(_kill_lz[1]) and (s.groups as Dictionary).has(String(_kill_lz[0])):
		# (tests, --rs-kill-lasers=<group>@<s>: that group's Laser-class shot down then, as if the flight had)
		var gi := int(s.groups[String(_kill_lz[0])])
		var n := 0
		for c in m.swarm.lasers:
			if Swarm.balive(c) and int(m.swarm.blobs[Swarm.bblob(c)].get("nest", -1)) == gi:
				m.swarm.hit(c, 99999.0, Vector3.ZERO, m.player.slot)
				n += 1
		LogBatch.out("RESUPPLY TEST %.1f %d Laser-class of %s killed for the test" % [m.mission_t, n, _kill_lz[0]])
		_kill_lz = []
	if authority and not _kill_truck.is_empty() and m.mission_t >= float(_kill_truck[1]):
		# (tests, --rs-kill-truck=<kind>@<s>: that truck destroyed then: the load lost, a partial frame, or no frame)
		var tk = _truck(String(_kill_truck[0]))
		_kill_truck = []
		if tk != null and Game.allies != null:
			LogBatch.out("RESUPPLY TEST %.1f the %s truck destroyed for the test" % [m.mission_t, tk["kind"]])
			Game.allies._destroy(tk["u"], "TEST")
	if not authority or _test == "":
		return
	if _test in ["convoy", "both"] and cv_state == "idle" and m.mission_t > 2.0:
		convoy_call()
	if _test in ["drop", "both"] and drops.is_empty() and _drop_pending.is_empty() and m.mission_t > 4.0 and not _test_dropped:
		_test_dropped = true
		supply_drop("flight", 3, {"delay": 0.0, "clear": ""})


var _test_dropped := false
## --rs-visit=x,z@from-to;...: the test pilot held on that spot between those mission times (a placed container's, a FARP's bay).
var _visits: Array = Array(_test_arg("--rs-visit").split(";", false)).map(func(v: String) -> Array:
	var a := v.split("@")
	var q := a[0].split_floats(",")
	var w := a[1].split_floats("-")
	return [q[0], q[1], w[0], w[1], false])
var _nest_downed := false
var _kill_truck: Array = []  # (--rs-kill-truck=<kind>@<s>)
var _kill_lz: Array = []  # (--rs-kill-lasers=<group>@<s>)
var _nest_down_at := 0.5  # (--rs-nest-down-at=T: when; captures)
var _nest_keep := 0  # (--rs-nest-keep=N: that many of the hunted wave's Laser-class left alive: captures)

## Captures (a windowed run with --shots=<dir> --at=...): --rscam=frame | drop puts the chase camera on
## the reloading frame (a slow orbit; the test pilot is set down in front of bay 1 as it deploys) or on
## the salvo (from the ground near the aim, following the canister lowest in the sky); --rscam-cockpit=
## a-b,c-d: the cockpit view in those windows (the HUD panel, the hand on the SUPPLY switch).
var _cam := ""
var _cam_ck: Array = []
var _cam_placed := false
var _cam_in_bay := false  # (--rscam-inbay: set down on bay 1's mark itself)
static var _lose_gun := "--rs-lose-gun" in OS.get_cmdline_user_args()  # (tests: one AI wingman of the flight without its right gun from the start: ai_gun_hand)
var _drain_prop := 35.0  # (--rs-drain-prop=N: the tank the drain leaves)
static var _drain_fuel := "--rs-drain-fuel" in OS.get_cmdline_user_args()  # (--rs-drain-fuel, with --rs-drain / --rs-drain-wing: only the tanks, to --rs-drain-prop, every round kept)


func _cam_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rscam="):
			_cam = a.substr(8)
		elif a == "--rscam-inbay":
			_cam_in_bay = true
		elif a.begins_with("--rs-drain-prop="):
			_drain_prop = float(a.substr(16))
		elif a.begins_with("--rscam-cockpit="):
			for w in a.substr(16).split(","):
				_cam_ck.append([float(w.get_slice("-", 0)), float(w.get_slice("-", 1))])


func _process(_delta: float) -> void:
	if _cam == "" or m == null or m.chase_cam == null:
		return
	var ck := false
	for w in _cam_ck:
		ck = ck or (m.mission_t >= float(w[0]) and m.mission_t < float(w[1]))
	if m.chase == ck and m.mission_t > 0.3:
		m._toggle_chase()
	if not m.chase:
		m.hud.visible = true
		return
	var at := Vector3.INF
	var eye := Vector3.INF
	var ang: float = m.mission_t * 0.035
	match _cam:
		"frame":
			if frame_at != Vector3.INF:
				var c: Vector3 = frame_at
				if cv_state == "rolling":
					var ft = _truck("frame")
					if ft != null:
						c = ft["u"].pos
				var fb := Basis(Vector3.UP, frame_yaw + 0.55 + ang)
				at = c + Vector3(0, 9.0, 0)
				eye = c + fb * Vector3(0, 0, -78.0)
				eye.y = Terrain.height(eye.x, eye.z) + 26.0
		"drop":
			var best = null
			for d in drops:
				if d.is_empty() or String(d["state"]) in ["queued", "burned"]:
					continue
				if best == null or (String(best["state"]) in ["landed", "open", "empty"] and String(d["state"]) in ["flight", "retro", "fall"]) \
						or (String(d["state"]) == String(best["state"]) and (float(d["pos"].y) < float(best["pos"].y) if String(d["state"]) in ["flight", "retro", "fall"] else s._flat(d["pos"], m.player.pos) < s._flat(best["pos"], m.player.pos))):
					best = d
			if best != null:
				at = best["pos"]
				var aim: Vector3 = best["aim"]
				if String(best["state"]) in ["landed", "open", "empty"]:
					var ob := Basis(Vector3.UP, ang * 3.0)
					eye = at + ob * Vector3(0, 0, 46.0)
					eye.y = Terrain.height(eye.x, eye.z) + 14.0
				else:
					eye = aim + Vector3(140.0, 0, 90.0)
					eye.y = Terrain.height(eye.x, eye.z) + 30.0
			elif not _salvo.is_empty() or not _drop_pending.is_empty():
				at = m.player.pos + Vector3(0, 300.0, 0)
				eye = m.player.pos + Vector3(140.0, 0, 90.0)
				eye.y = Terrain.height(eye.x, eye.z) + 30.0
	if at == Vector3.INF:
		return
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(at))
	m.chase_cam.fov = 55.0
	m.hud.visible = false


## (captures) The test pilot set down 30 m from the first canister down: the walk to it is short.
func _cam_place_at(at: Vector3) -> void:
	_cam_placed = true
	var dir := Vector3(m.player.pos.x - at.x, 0, m.player.pos.z - at.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(0, 0, 1)
	var q := at + dir * 30.0
	q.y = Terrain.height(q.x, q.z)
	m.player.pos = q
	m.player.vel = Vector3.ZERO
	m.player.yaw = atan2(dir.x, dir.z)
	if "prev_pos" in m.player:
		m.player.prev_pos = q
	LogBatch.out("RESUPPLY (capture) the test pilot set down 30 m from the canister")


## (captures) The test pilot set down in front of bay 1 as the frame deploys: the walk in is short.
func _cam_place() -> void:
	if _cam != "frame" or _cam_placed or not authority:
		return
	_cam_placed = true
	var q := bay_point(0) + Basis(Vector3.UP, frame_yaw) * Vector3(0, 0, -1.0 if _cam_in_bay else -60.0)
	q.y = Terrain.height(q.x, q.z)
	var p = m.player
	p.pos = q
	p.vel = Vector3.ZERO
	p.yaw = frame_yaw if _cam_in_bay else frame_yaw + PI
	if "prev_pos" in p:
		p.prev_pos = q
	LogBatch.out("RESUPPLY (capture) the test pilot set down %s" % ("on bay 1's mark" if _cam_in_bay else "60 m in front of bay 1"))


func summary() -> String:
	var parts: Array = []
	parts.append("convoy %s" % cv_state)
	if not trucks.is_empty():
		parts.append("trucks lost %s" % str(trucks.filter(func(t): return t["lost"]).map(func(t): return t["kind"])))
		parts.append("stock left (%s)" % _stock_str())
	var nd := 0
	var nl := 0
	for d in drops:
		if d.is_empty():
			continue
		nd += 1
		if String(d["state"]) in ["landed", "open", "empty"]:
			nl += 1
	parts.append("canisters fired %d, lased %d, landed %d, opened %d" % [nd, lased_n, nl, opened_n])
	for sl in given:
		parts.append("slot %d got mags %d, pintle %.0f%%, propellant %.0f" % [int(sl), int(given[sl]["mags"]), float(given[sl]["shells"]) * 100.0, float(given[sl]["prop"])])
	return "; ".join(parts)


func _exit_tree() -> void:
	Game.supply_link = 0
	if _log and (not trucks.is_empty() or not drops.is_empty()):
		LogBatch.out("RESUPPLY SUMMARY: %s" % summary())


## The mission's resupply block and the cues that call it: its places resolved, its groups there, its
## lines recorded (SortieGen.check, --sortie-validate). known: every radio line id.
static func check(mission: Dictionary, known: Dictionary) -> Array:
	var probs: Array = []
	var rs: Dictionary = mission.get("resupply", {})
	var groups: Dictionary = mission.get("story", {}).get("groups", {})
	var uses := {}
	for b in mission.get("story", {}).get("beats", []):
		for c in b.get("cues", []):
			if String(c[1]) in CUES:
				uses[String(c[1])] = true
				# (a story point by name is fine too: THE STRIKE's strike_drop, laid in flight by SortieHunt._strike_drop over its placeholder)
				if String(c[1]) == "supply_drop" and c.size() > 2 and not (c[2] is Array or (c[2] is String and (String(c[2]) == "flight" or (mission.get("story", {}).get("points", {}) as Dictionary).has(String(c[2]))))):
					probs.append("%s: supply_drop not laid on a place (%s)" % [b["id"], str(c[2])])
		for k in b.get("until", {}):
			if String(k) == "convoy_lost" and not (mission.get("story", {}).get("beats", []) as Array).any(func(x): return String(x["id"]) == String(b["until"][k])):
				probs.append("%s: until convoy_lost -> '%s' missing" % [b["id"], b["until"][k]])
	if uses.is_empty() and rs.is_empty():
		return probs
	if (uses.has("convoy_call") or uses.has("convoy_pack")) and not rs.has("convoy"):
		probs.append("resupply: a convoy cue with no resupply.convoy block")
	if rs.has("convoy"):
		var cc: Dictionary = rs["convoy"]
		if not (cc.get("frame") is Array) or (cc["frame"] as Array).size() < 2 or (cc["frame"][0] is Array):
			probs.append("resupply.convoy: no frame place")
		if (cc.get("route", []) as Array).size() < 2 or not (cc["route"][0] is Array):
			probs.append("resupply.convoy: no route (%s)" % str(cc.get("route", "-")).left(60))
		var am: Dictionary = cc.get("ambush", {})
		if not am.is_empty() and not groups.has(String(am.get("group", ""))):
			probs.append("resupply.convoy.ambush: no group %s" % am.get("group", "-"))
		for t in cc.get("trucks", ["frame", "ammo", "fuel"]):
			if not TRUCK_TYPE.has(String(t)):
				probs.append("resupply.convoy: unknown truck %s" % t)
		if not uses.has("convoy_call"):
			probs.append("resupply.convoy: never called (no convoy_call cue)")
	if rs.has("request") and not ((rs["request"] as Dictionary).get("battery") is Array):
		probs.append("resupply.request: the battery isn't a place (%s)" % str((rs["request"] as Dictionary).get("battery", "-")))
	if rs.has("drop"):
		var dc: Dictionary = rs["drop"]
		if dc.has("pack") and not groups.has(String(dc["pack"])):
			probs.append("resupply.drop: no group %s" % dc["pack"])
		if String(dc.get("clear", "")) != "" and not groups.has(String(dc["clear"])):
			probs.append("resupply.drop: clear waits on an unknown group %s" % dc["clear"])
		if dc.has("battery") and not (dc["battery"] is Array):
			probs.append("resupply.drop: the battery isn't a place (%s)" % str(dc["battery"]))
		var tm = dc.get("team", null)
		if tm is Dictionary:
			if String(dc.get("clear", "")) == "":
				probs.append("resupply.drop.team: no \"clear\" group to send the team after")
			for k in ["call", "back"]:
				if tm.has(k) and not known.is_empty() and not known.has(String(tm[k])):
					probs.append("resupply.drop.team: no radio line %s" % tm[k])
	elif uses.has("supply_drop"):
		pass  # (a drop with the defaults: fine)
	if not known.is_empty():
		for k in LINES:
			if String(LINES[k]) != "" and not known.has(String(LINES[k])):
				probs.append("resupply: no radio line %s" % LINES[k])
	return probs


## THE DIVERT's until: every living member of the flight (the player, the other humans, the AI; not the other flight) has
## been through a bay since the order, or the trucks have nothing left; and the lift's back up top. A human who hasn't
## (didn't need it, or won't) is waited for ALL_GRACE s after the AI are all through, no longer.
const ALL_GRACE := 40.0
const ALL_AI_WAIT := 90.0  # s after the order: past this only a wingman at or on its way to a bay is waited for
var _all_ai_t := -1.0
func _flight_through() -> bool:
	if lift != null and not lift.lift_up():
		return false
	var st := stock()
	if int(st["mags"]) <= 0 and float(st["prop"]) < 1.0 and float(st["shells"]) < 0.05:
		return true
	var humans := true
	for w in Game.wing:
		if not w.alive or OtherWing.owns(w.slot) or ("phase" in w and w.phase != "mech") or all_done.has(int(w.slot)):
			continue
		# (the Developer 2026-11-09: "a bug with reloading before it becomes an objective, seemed to break progression": a machine
		# already topped up before the order had no way to count as through: the beat sat out its 240 s. Nothing it could take: through)
		if not _bay_of(int(w.slot)) and not _ai_bay.has(int(w.slot)) and not _wants_bay(need_of(int(w.slot)), ai_stock() if w is Wingman else st):
			continue
		# (a wingman that never got near the frames, a legless one gone home, say, holds nobody up for long)
		if w is Wingman and not _ai_bay.has(int(w.slot)) and m.mission_t - _all_on_t > ALL_AI_WAIT:
			continue
		if w is Wingman or _bay_of(int(w.slot)):
			_all_ai_t = -1.0 if w is Wingman else _all_ai_t
			return false  # (an AI not through yet; a human in a bay right now: wait for it)
		humans = false
	if m.player.alive and m.player.phase == "mech" and not all_done.has(int(m.player.slot)):
		if _bay_of(int(m.player.slot)):
			return false
		if _wants_bay(need_of(int(m.player.slot)), st):
			humans = false
	if _all_ai_t < 0.0:
		_all_ai_t = m.mission_t
	return humans or m.mission_t - _all_ai_t >= ALL_GRACE


## Is that slot in a bay now (its sequence under way)?
func _bay_of(sl: int) -> bool:
	for b in bays:
		if int(b["slot"]) == sl:
			return true
	return false
