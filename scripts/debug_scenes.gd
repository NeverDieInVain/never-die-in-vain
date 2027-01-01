class_name DebugScenes
extends Node
## Debug scenes: preset situations loaded straight into the game from the main menu
## (SETTINGS > DEBUG SCENES) or with `-- --debug-scene=<id>`. Data: data/debug_scenes.json.
## Off the record like the menu's test flight (Game.debug_flight): no sortie, no stats, no story.
## In a scene: a DEBUG SCENE tag at the top of the screen, F9 restarts it, Esc goes back to the
## menu (its DEBUG SCENES page).
##
## How it plugs in (three small hooks): main.gd _parse_args (--debug-scene=) calls select();
## main.gd _ready swaps the mission JSON for mission_data() (zone, start, formations) and at the
## end calls attach(), which adds this node to do the rest (the player's state, the wing, the
## BETA's placing and prey, the timed triggers, the view, the tag and keys); Swarm.formations_for
## takes the scene's formations from formations().
##
## A preset (all keys optional except id / name):
##   "id", "name", "about"   the menu shows name with about under it (one line)
##   "dummies"               [{"at": [x, ahead], "yaw": deg, "scale": k}]: CQB training dummies facing you (TrainingDummy; k: its size, 1 an 18 m TSF's)
##   "category"              the menu's group (CATEGORIES: BETA, CQB (the Type-79 sword), TSF, COCKPIT ...; none: MISC)
##   "sub"                   a folder inside the category (TSF > A-10): its own page, listed first
##   "zone"                  data/zones/<zone>.json; default the corridor
##   "start"                 a named point in the zone (Terrain.point), or {"x", "z", "yaw"}, or {"x", "z", "yaw"}, or {"road_z": z, "off": m,
##                           "yaw": deg} (default: the corridor highway at z 9000, facing north)
##   "weather"               as a mission's ("clear", "rain" ...); default clear
##   "player": {"state": "ground" | "hover" | "noe" | "foot" | "weev", "alt": m (hover), "speed": m/s (noe),
##              "walk": m, "side": m (foot: out of the TSF, standing that far ahead of its lift and
##              that far to its right (- left), the hatch open and the lift down: walk over, G boards),
##              "invuln": bool, "prey": bool (false: the BETA ignore you), "climb": m/s with
##              "climb_margin": m (hover: rise until that close to the laser ceiling),
##              "boost": bool (Shift held all through: an autopilot's; "w": 1.0 with it, W held too), "shed_all": bool (every
##              clinger is thrown off at once: logs the heights leaps reach it at, REACH),
##              "weightless": bool (clingers ride without their weight: it holds its height with them on),
##              "sword": bool (the Type-79 drawn at the start, two-handed: SwordCqb), "pintles": "empty"
##              (no autocannons on the pintles: only the sword's pylon has anything on it), "unarmed":
##              bool (no rifles at all, bare hands: the sword deploys into them, LMB grabs: SwordCqb),
##              "hand_sword": "right|left|both|two" or "hands": {"left", "right": "gun|shield|sword", "grip":
##              "one|two"} (a Type-79 carried in the hand from the launch, drawn, no pylon: Livery / SwordCqb.fit_hand),
##              "pylons": "t87" (the pintle load, Livery PINTLE_LOADS: main.my_livery fits it; "t87" the
##              Type-87's pintle variant on both of V3's / the Kagerou's pylons, no sword: the GUN RANGE),
##              "voice_as": "02" (your own Soldier-class death in that pilot's own voice, clean in the
##              seat: CockpitDeath.voice_as)}
##   "canon_wing": bool      the AI slots are the Zero wing's own three (Kagari 01, Tsukikage 02,
##                           Hayabusa 03), never generated pilots (PilotGen.for_mission)
##   "wing": [{"slot": 2..4, "at": [right, ahead], "park": bool (stands there), "tsf": "f4" (its own machine, whatever yours is:
##             MechModel.style_for), "scripted": bool
##             (never panics / self-destructs, dies only when breached), "tough": bool (gets back
##             up when knocked down), "duel": bool (a sparring TSF walking at you, sword two-handed:
##             DuelPuppet), MELEE AI (scripts/melee_ai.gd): "class": ROOKIE | PILOT | VETERAN | ACE (its
##             PILOT CLASS: the guns' skill and the blade's), "ace": a style (data/pilot_ranks.json ace_styles:
##             kenjutsu, duelist, berserker, gunner, steady), "pylons": a pintle load (Livery PINTLE_LOADS:
##             "empty" a sword, "dualsword" one each side), "hand_sword": "right|left|both|two" or "hands":
##             {"left", "right": "gun|shield|sword", "grip"} and "shield" / "shield_side" (its hands, Livery
##             apply_loadout: a Type-79 in the hand from the launch), "melee": bool (the blade from the start, never the
##             guns), "hostile": bool (an enemy TSF: its MeleeAI drives it, at you and the wing; "foe": "me" |
##             "wing" | "any", "spar": bool gets back up, "modes": ["foot", "noe", "boost"] the ones it may use;
##             a "duel" takes "class" and "modes" too), "hp": the hostile's pool (150)}]   absent / []: you fly alone
##   "hostiles": [{"at": [right, ahead], "class", "ace", "pylons", "foe", "modes", "hp", "spar"}]  enemy TSFs beyond
##                           the four pilot slots (slots 11+, callsigns E1, E2 ...: a flight of them, MeleeAI)
##   "beta": [{"kind": tank | warrior | grappler | destroyer | laser, "count": n,
##             "near": "me" | "wing:<slot>" (what "at" is measured from; default me),
##             "at": [right, ahead], "spread": m, "layout": "scatter" | "line" | "ring",
##             "step": [right, ahead] (line spacing), "prey": "me" | "wing:<slot>" | null (null:
##             whoever's nearest), "face": "me" | "away" | "wing:<slot>" (default: its prey),
##             "active": bool (false: left in the herd's mass, e.g. Laser-class far off; default
##             true: broken off and hunting at once), "hold": bool (held in place, still alive),
##             "t": s (when it's brought in; default at once), "walk": m/s (the mass advances south at
##             that speed; default 0: it holds), "walk_dir": deg (with walk: that way instead, a world yaw, 0 north, 180 south, and at
##             its full pace with a pilot near too: only the ones that break off for a pilot leave the march), "ashore": bool (with walk: out of the sea, it keeps
##             walking even engaged till it's on dry land), "column": m (laid out as a
##             stream that long headed at you, as a story's columns: spread is its half-width;
##             "aim": [right, ahead] heads it at that spot instead, e.g. to pass you by),
##             "roll": m/s (the formation rolls on at you at that and on over where you stand, as the
##             story's streams do: with "active": false they break off as they come in reach),
##             "dust": k (the herd's dust cloud scale: 0 none, 1 the default),
##             "pack": m (instead of scattered over "spread": a square block, staggered rows that far apart,
##             centre to centre; the Tank-class is ~6.3 m across, so 6.5 is shoulder to shoulder),
##             "hp": n (each one's health set to n: a target that lives to show its hit reactions),
##             "inert": bool (no AI, as the lineup's: Swarm.debug_inert; with "idle": true it stands idling), "bring": bool (a Laser-class
##             group broken off and placed like the rest, not left in the mass)}]
##             absent / []: no BETA
##   "tsf_kneel": k          your machine held kneeling (0 standing .. 1 on its knee: MechModel.set_kneel)
##   "infantry": [{"at": [right, ahead], "yaw": deg (0 facing as you start, default 180: at you), "pose": n (Infantry.POSE_*)}]
##                           army soldiers standing there (the front line's figures)
##   "pilot_figures": [{"at": [right, ahead], "yaw": deg}]  your pilot standing there in their own look (Set4Figure, as boarding)
##   "civilians": [{"at": [right, ahead], "n": figures, "spread": m, "seed": k}]  people standing about (REFUGEE's figures:
##                           EvacCrowd; "beta": gi with "front": m instead of "at": that far in front of that group's first BETA,
##                           towards you); the "eat" trigger feeds on them
##   "fort": {"at": [right, ahead]}  a Fort-class there, facing you (FortClass: it walks in and fights with
##                           its stinger; not in the swarm)
##   "forts": [{"at": [right, ahead]}]  more of them (after "fort"; each its own: FortClass.all)
##   "reaver": {"at": [right, ahead], "yaw": deg, "show": bool, "hp", "attack": lunge | cleave | snare | lash (only that), "prey": slot (only that machine)}  THE REAVER, facing you (Reaver: "show", its actions in turn, no fight)
##   "tunnel_swarm": {"waves": [...]}  on a tunnel map (the Hive's stab): its BETA, coming at you through the tunnels'
##                           graph (TunnelSwarm, scripts/tunnel_swarm.gd: the waves' keys there; docs/maps/hive_tunnel_swarm.md)
##   "heavy_lasers": [{"at": [right, ahead]}]  Heavy Laser-class there, facing you (HeavyLaser: it charges and fires
##                           at anything above the deck in its sight, or a TSF within 3 km; 45 s between shots)
##   "triggers": [{"t": s, "do": what, ...}]:
##             down {who}          knocked over (me | wing:<slot>; "no_panic": true, a wingman makes no choice)
##             breach {who, s}     a downed machine has s seconds of hull left (the base rate)
##             latch {who, n, part}  the n nearest free Tank-class land on it (put on the hull at once: tests;
##                                 part: a Swarm.CLING_PARTS name, all on that part: r_leg twice = thigh and shin)
##             retrocheck {burns, min_v0, max_land, max_heat, min_heat, min_prop, tag}  tests: the C C fall's retro-burn
##                                 (PilotMech.retro_stats); prints RETROTEST <scene> <tag> PASS | FAIL
##             grabcheck {latched, left, right, gap, tag}  tests: the free hands' grabs (HandGrab) against these;
##                                 prints GRABTEST <scene> <tag> PASS | FAIL
##             hdcheck {dashes, dist, prop, refused, shed, fewer, tag}  tests: your HARD DASHES (PilotMech.hd_log) against
##                                 these; prints HDTEST <scene> <tag> PASS | FAIL
##             hdaicheck {min_ace, max_rookie, tag}  tests: the AI wing's hard dashes by PILOT CLASS (Wingman.hd_stats);
##                                 prints HDAI <scene> <tag> PASS | FAIL
##             leap {who, n}       the n nearest free Tank-class within 85 m spring at it now, for real
##                                 (Swarm.test_leap: the arc, the slam and the latch as in a fight)
##             pin {who, n}        latch n, then pinned under them
##             break {who, part}   a part blown off (torso, l_jump, legs ...)
##             kill {group, share, sword, dmg} that share of a "beta" group (by index) dies where it stands
##                                 (sword: as the Type-79's kill, its corpses; dmg: the killing blow's size, 1.5 a
##                                 rifle round's: picks the corpse as that would, with the group's "hp" under it)
##             chaff {at, up}      your chaff fired now; with "at": [right, ahead] a cloud bursts there at once ("up" m
##                                 over the ground, default your height): the chaff refraction (LaserNet._refract)
##             refractcheck {min}  tests: at least min beams refracted on your chaff, you alive, the hull untouched
##                                 since the chaff trigger; prints CHAFFREFRACT <scene> PASS | FAIL
##             lasered {}          a Laser-class beam on your machine (LastResort.lasered: the cockpit's laser death)
##             lase {who, from, heavy}  a real beam on who (you or a wingmate) from [right, ahead, up] m off them (LaserKill:
##                                 the hole burned through, then flames or a breakup; heavy: a Heavy Laser-class's)
##             eat {civ, group}    THE FEEDING (BetaFeed): the nearest Soldier- / Tank-class of beta group "group" grabs a person
##                                 of the civ'th "civilians" clump and eats them (its feed cycle, three chomps, nothing left)
##             say {id}            a radio event       toast {text}  a HUD toast
##             weapons {order, bark}  the flight's WEAPONS HOLD / FREE ("hold" | "free"; WeaponsOrder)
##             blades {on}         the AI flight's BLADES order (on) / GUNS (off): MeleeAI.order_blades
##             auto {set, clear}   the player's autopilot keys (PilotMech.auto): set {"d": 1} strafes
##                                 right, {"noe": false} drops to jump mode; clear ["d"] lets go
##             alt {m, reset, at}  hover at m over the ground (reset: put there at once, still,
##                                 every clinger thrown off first; at: [right, ahead] of the start, or xz: [x, z] in
##                                 the world with yaw: deg, for a story scene)
##             fort {xz, at, face}  a Fort-class brought in now, awake (xz: world [x, z]; at: [right, ahead]; face: [x, z])
##             look {xz}           you turned to face world [x, z] (in the machine or on foot: a story scene's screenshots)
##             shed {who, n}       n clingers thrown off (default all)
##             hurt {who, part, amount}  damage to a part as a blow would do it (torso, legs ...)
##             sd {who, how}       the self-destruct: K, K (yours; the countdown, then CockpitDeath's flash);
##                                 who wing:<slot>: that wingman's own (how: sd | sdeject)
##             eject {who, jam}    J: the eject (EJECTION v2; jam n: your next n pulls jam: LastResort.force_jams; a
##                                 wingman's jam n: once downed and breached it tries to bail, its next n pulls jam)
##             podgrab {who, n, hull}  tests: who's landed pod got at (n Tank-class on it; yours: its armour to hull,
##                                 default 0); nothing unless they're sat in it, landed, no death under way
##             podcheck {who, reacts}  tests: the pod breach's scene played, one fate (PODBREACH <scene> <who> PASS | FAIL)
##             panic {who, choice} a wingman cracks: "sd" | "sdeject" | "escape" | "retreat" (Wingman.start_panic; "sd" / "sdeject" only if it's cornered, else it retreats; "force": true, as given)
##             stress {who, amount}  a wingman's stress raised (toward its breaking point: its own crack decides)
##             check {who, panic, phase, alive, sd, dying}  tests: the wingman's state against these (panic: the
##                                 choices allowed, "" none; dying: a death under way, its scream running);
##                                 prints PANICTEST <scene> <cs> PASS | FAIL
##             wflip {who, s}      trailer v8: wingman <who> burns round 180 in NOE and flies on backwards s seconds (then back)
##             wspin {who, dir}    trailer v8: wingman <who> spins a full 360 on its units now (as the AI's Q+E)
##             aim {group}         your TSF turns to the group's first live one and aims at its middle,
##                                 and keeps on it (group -1: let go)
##             watch {side, back, up}  (with aim) a camera of its own beside the one being shot at, looking at it
##                                 (side m to its right as you see it, back m toward you, up m): the reactions' close-up
##             guns {pintles, alt} the pylon cannons deployed (T) and / or the arm guns' 120 mm (G) on or off
##             blast {at, size, kind} tests: a heavy shell's blast there now (ShellImpact.blast, size m: 155 mm ~18), nothing hurt;
##                                 kind "shell" / "rocket": the army's 155 mm / rocket landing (Allies.impact_fx, its sound and crater too),
##                                 "naval": a 46 cm shell's (its sound and crater too)
##             crush {by}          downed: killed by a grappler | destroyer (LastResort.crushed: the
##                                 cockpit caves in, CockpitDeath) unless a death is already running
##   "weapons": "hold" | "free"  the flight's starting weapons order (WeaponsOrder; default free), with
##                           "weapons_auto": false so only a trigger frees it (else an AI lead does on contact)
##   "view": "cockpit" | "chase" | "foot_chase" (on foot: over the pilot's shoulder, their 3D figure)
##   "pilot_look": {...}     whose body the cockpit wears ("body": female|male, "bust": 0..1), not the flying
##                           pilot's (CockpitDress._body_look; the COCKPIT BODY scenes)
##   "lineup": bool         the BETA lineup (beta_lineup): each "beta" group's "label" is written over it in the
##                           world (Label3D), a group with "corpse": true is killed where it stands (the death
##                           plays, the corpse stays), and ] steps the live ones through IDLE then their
##                           DEATH (F9 puts them back; the Laser-class are left alone: the last one down calls
##                           the bombers). Each live one is Swarm.debug_inert (no AI: never moves, turns, attacks
##                           or hunts) and LaserNet.mute stops the Laser-class's ceiling, sight and fire.
##   "laser_near": {"skim_r", "kill_r", "skim_feet"}   THE NEAR FIELD round the Laser-class (LaserNet; a mission's "laser_near")
##   "mute_lasers": bool    the Laser-class there never fire (no ceiling, no sight), as the lineup's
##   "radio_script": bool    the sortie's timed radio script (default off; barks stay on)
##   "mute_radio": bool      no radio at all (the wing's barks, calls, screams): the Radio bus muted till the scene is left
##   "music_track": path       this track (looped) instead of the mission's random battle music
##   "shorts_hud": bool      a big BETA KILLED count and the FPS, top centre inside a vertical Short's 9:16 crop (ShortsHud)
##   a "beta" group's "charge": m   (with "roll" and "aim") it stops with its middle at its aim; its mass within m of the aim breaks off and charges
##   "waves": {"to", "min", "every", "ahead": [m, m], "side": m, "mix": {kind: share}, "far": m}   new waves rolled in
##                           from a stowed reserve (the "beta" groups with "reserve": true): _waves
##   "log": s                prints a WEIGHT line that often: your height, climb, clingers, the
##                           hull load (PilotMech.load_level), propellant, heat (and the wing's)
##   "scene": "res://x.tscn" not a mission at all: that scene instead (FIREFLIES' funeral, funeral.tscn;
##                           it does its own Esc / F9); every other key is ignored (but the scene's own:
##   "carrier": {...}        the TSF carrier's launch scene (scenes/carrier/carrier_launch.tscn): "cam", "tod",
##                           "timing", "cfg" (CarrierLaunch settings), as its --carrier-* args (scripts/carrier_scene.gd))
##   "bship": {...}          the fleet's bombardment (scenes/carrier/bombardment.tscn): "cam", "tod", "carrier"
##                           (false: no carrier), as its --bship-* args (scripts/bombard_scene.gd)
##   "story": {...}          not a made-up scene: a story mission (its real JSON and script) started
##                           part-way through, every other key ignored (Story.debug_start does it: the
##                           --beat machinery plus a fast-forward within the beat):
##             "mission"     data/missions/<id>.json (story_01: FIREFLIES; hunt_laser: the modular LASERJAGD)
##             "roll", "seed"  a modular sortie: its variants ("stage:variant,..."; the rest rolled from seed)
##                             "seed": "fresh" rolls a new one each time (the real-start PLAYTESTING scenes with a forced map)
##             "tier"        its grade / tier as --sortie-grade / --sortie-tier would give it (the flag wins)
##             "spectate"    true: the story's autopilot flies you, the free camera on (scripts/free_cam.gd), to the mission's end
##             "invuln", "tough"  the player invulnerable, the wing tough (as --invuln / --tough: a benchmark)
##           A story preset with a "bench" block is an FPS benchmark too (bench_lj_hold): its "auto" route
##           with "world": true is in world x, z (the story puts the flight; the rail takes the player over).
##             "beat"        the beat it starts at (as --beat=<id>: the flight at the beat's "start",
##                           who's dead by then from its "dead" list)
##             "from"        start at the first of the beat's cues whose action or first argument is
##                           this (a line id, "jump_wreck" ...): the cues before it are fast-forwarded
##                           (how things stand applied, the lines taken as said, scripted deaths done
##                           off screen, formations rolled on as far as they'd have come); no "from":
##                           the beat's top
##             "t"           the beat's clock at "from" (s): the clock the rest of the beat runs on,
##                           and how far the BETA have rolled in
##             "start", "start_heading"   where the flight is (a story point) over the beat's own
##             "player"      "post" (landed on your perimeter post, facing out; wingmen on theirs),
##                           "hover" (jump mode, "alt" m), "noe" (default: "speed" m/s, as --beat)
##             "alt", "speed" for "player"
##             "jump_wreck"  true: the jump units already torn out (the last stand's wreck)
##             "open_fire"   true: the hold-fire order's long past (fire open, no "wait..." calls)
##             "pre"         cues from earlier beats applied on the way in, their time = seconds ago
##                           (the run's music, still playing)
##           Unlike the made-up scenes it plays on to the mission's own end (FIREFLIES: the epilogue,
##           the funeral, the debrief; R from there: the menu), still off the record (Game.debug_flight:
##           no story progress, no stats, no saves).
## Positions are [right, ahead] metres in the player's start frame. To add a preset: add an
## entry to data/debug_scenes.json; it shows on the menu page at once.

const FILE := "res://data/debug_scenes.json"
var _latch_p0 := Vector3.ZERO  # (tests: where "test_wall" found the player)
const MORE_FILES := ["res://data/debug_scenes_melee.json", "res://data/debug_scenes_radio.json", "res://data/debug_scenes_tutorials.json", "res://data/debug_scenes_stress.json"]  # (scenes kept in their own file: the MELEE AI's, the radio's, Kurenai's tutorials)
const DEFAULT_ROAD_Z := 9000.0

static var current := ""  # the preset being played ("": none)
## A story preset's "inspect": true (the Developer 2026-11-18: "a debug scenes where AI is off and beta are static and im solo,
## so i can fly around and inspect"): no AI wing (as --solo), the BETA frozen where the mission put them (no prey, no
## speed, the director off), the Laser-class muted. main.gd / StorySortie read it.
static var inspect := false
var _esc_ms := -100000  # (ESC: the first press asks, a second within 3 s leaves)
static var menu_page := false  # back in the menu: open on the DEBUG SCENES page
static var menu_cat := ""  # the category of the scene last played: the menu reopens on it
## The menu's category order (a preset's "category"; any other name follows these, none: MISC). YOUTUBE SHORTS: showcase
## spots to jump into and record moves in, no BETA (the Developer 2026-11-14).
const CATEGORIES := ["MISSIONS", "YOUTUBE SHORTS", "PLAYTESTING", "FPS / PERFORMANCE", "GUN RANGE", "BETA", "DEATH SCENES", "CQB", "TSF", "COCKPIT", "WINGMATES", "COMBAT", "WORLD / TERRAIN", "STYLE / GRAPHICS", "CINEMATIC", "MULTIPLAYER", "MISC"]
## THE MISSIONS PAGE (the Developer 2026-11-09: "re organise it all so its easier to navigate, by mission"): one folder a mission. A
## scene goes in its mission's by its story's "mission", or its id's prefix; the benchmarks and the real-start PLAYTESTING scenes stay put.
const MISSION_FOLDERS := {"hive_landing": "OPERATION: BEACHHEAD", "hive_landing_horde": "OPERATION: BEACHHEAD", "seawall": "THE SEAWALL", "story_01": "FIREFLIES", "hunt_laser": "LASERJAGD",
	"hunt_laser_v2": "LASERJAGD", "refugee_evac": "REFUGEE EXTRACTION", "intro_sim_1": "THE NEW INTRO"}
const MISSION_PREFIXES := {"beachhead_": "OPERATION: BEACHHEAD", "seawall_": "THE SEAWALL", "ff_": "FIREFLIES", "fireflies_": "FIREFLIES", "lj_": "LASERJAGD", "refugee_": "REFUGEE EXTRACTION"}
const FOLDER_ORDER := ["OPERATION: BEACHHEAD", "THE SEAWALL", "LASERJAGD", "REFUGEE EXTRACTION", "FIREFLIES", "THE NEW INTRO", "OTHER"]
static var _mission := {}
static var _anchors := {}  # "me" / "wing:<slot>" -> world point (x, 0, z), from mission_data()

var m  # main.gd
var cfg := {}
var _groups: Array = []  # [preset group, blob index, done]
var _preyed: Array = []  # (the "prey" trigger's Destroyer-class: their ids)
var _triggers: Array = []
var _holds: Array = []  # [creature id, spot, yaw]
var _weev_hint: Label
var _jump_gate := 0
var _jump_clears := 0
var _jump_miss := ""
var _jump_feedback := ""
var _chase_time := -1.0
var _inf = null  # the "infantry" key's soldiers (scripts/infantry.gd)
var _civ: EvacCrowd = null  # the "civilians" key's figures (REFUGEE's own: EvacCrowd)
var _civ_h := {}  # their clumps, by index in "civilians"
var _brought := {}  # group index -> the creatures it brought in, by id (the "aim" trigger)
## THE BETA STORE (docs/beta_store_plan.md, stage 3): the scenes hold a BETA by its ID (_brought, _holds, _preyed,
## _lineup_live) and read / write its store fields in the swarm's arrays (Swarm._cur._pos[id], _alive, _yaw, _hp, _det,
## _ki kind index, _bl formation); its record (Game.swarm.creatures[id]) only for a key that still lives in it, or a
## swarm call that takes one.
const KIND_OF: Array[String] = ["tank", "warrior", "grappler", "destroyer", "laser"]  # (Swarm.KIND_I's order)
var _blast_was := []  # the "slugdrop" triggers' creatures: [id, m off, hp before] (the "blastcheck")
var _slug_ids := []  # the "slugfire" triggers' slugs, in order (Weapons.slug_hits keys: the "slugcheck")
var _r36_hp := []  # (r36fire: the hp of its group as the round left)
var _aim_group := -1
var _watch := false  # the "watch" trigger: the chase camera beside the one being shot at
var _watch_off := Vector3.ZERO
var _watch_at := Vector3.INF  # (world) the one being shot at's middle, and the camera's spot
var _watch_eye := Vector3.INF
var _climb := 0.0
var _climb_margin := 6.0
var _tag: Label
var _yaw0 := 0.0  # the start's facing (deg)
var _anch := {}  # _anchors as this scene began
var _hull0 := {}  # (the "chaff" trigger) your hull then: "refractcheck" compares
var _leaving := false  # F9 / Esc pressed: one is enough
var _board_walk := false  # tests (BOARD@t): walking to the lift to board
## Tests (--footstep-test, with --inputlog to name the sounds): on foot, walk then run, walk to the
## lift and board, walk the TSF, stop, G out again and walk off. FOOTTEST lines mark each stage.
var _foot_test := "--footstep-test" in OS.get_cmdline_user_args()
var _ft_stage := 0
var _ft_t := 0.0
var _ft_other: PilotFigure  # someone else on foot (as a wingman's or remote pilot's figure), 25 m off
var _ft_other_at := Vector3.ZERO
var _log_dt := 0.0  # "log": every this many s (0: off)
var _log_t := 0.0
var _shed_all := false
var _lineup_state := 0  # beta_lineup: 0 idle, 1 dead (N)
var _lineup_live: Array = []  # beta_lineup: the live row's creatures (ids)
## Tests: --debug-keys=F9@3,ESC@4 presses those keys that many seconds into the scene, in order
## (across the F9 restart: the next one counts from the restarted scene's start). Also G@t (the
## embark key) and BOARD@t (on foot: walk to the lift, then G).
static var _test_keys = null


static func presets() -> Array:
	if not FileAccess.file_exists(FILE):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var out: Array = (d.get("presets", []) as Array).duplicate() if d is Dictionary else []
	for f in MORE_FILES:
		if FileAccess.file_exists(f):
			var y = JSON.parse_string(FileAccess.get_file_as_string(f))
			if y is Dictionary:
				out.append_array(y.get("presets", []))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--debug-scenes-file="):  # tools: extra presets (e.g. tools/trailer/trailer_scenes.json), never the menu's
			var x = JSON.parse_string(FileAccess.get_file_as_string(a.substr(20)))
			if x is Dictionary:
				out.append_array(x.get("presets", []))
	# "base": another preset's keys under this one's (the FPS benchmark's fly-through: the full battle's scene,
	# its own player and bench).
	var by_id := {}
	for p in out:
		by_id[String(p.get("id", ""))] = p
	for i in out.size():
		var p: Dictionary = out[i]
		if p.has("base") and by_id.has(String(p["base"])):
			var merged: Dictionary = (by_id[String(p["base"])] as Dictionary).duplicate(true)
			merged.merge(p, true)
			merged.erase("base")
			out[i] = merged
	out = out.filter(func(p: Dictionary) -> bool: return MechModel.in_build(String((p.get("player", {}) as Dictionary).get("tsf", ""))))
	if Reaver.held_back() or OS.has_feature("template"):  # (its test fights: never in a build, the Developer 2026-12-24; a mission of a mod's still has it)
		out = out.filter(func(p: Dictionary) -> bool: return not p.has("reaver"))
	for p in out:
		_file_by_mission(p)
	return out


static func _file_by_mission(p: Dictionary) -> void:
	var cat := String(p.get("category", "MISC")).to_upper()
	if cat in ["FPS / PERFORMANCE", "PLAYTESTING"]:
		return
	var folder := String(MISSION_FOLDERS.get(String((p.get("story", {}) as Dictionary).get("mission", "")), ""))
	if folder == "":
		var id := String(p.get("id", ""))
		for pre in MISSION_PREFIXES:
			if id.begins_with(pre):
				folder = MISSION_PREFIXES[pre]
				break
	if folder == "" and cat.begins_with("MISSIONS"):
		folder = "OTHER"
	if folder != "":
		p["category"] = "MISSIONS"
		p["sub"] = folder


## The MISSIONS page's scenes: folder by folder, each folder's "watch the whole thing" first.
static func _mission_order(list: Array) -> Array:
	var out := []
	for f in FOLDER_ORDER:
		for pinned in [true, false]:
			for p in list:
				if String(p.get("sub", "")) == f and bool((p.get("story", {}) as Dictionary).get("spectate", false)) == pinned:
					out.append(p)
	return out


## The presets by category, in the menu's order: [[category, [preset, ...]], ...] (empty ones left out).
static func by_category() -> Array:
	var got := {}
	for p in presets():
		if OS.has_feature("template") and p.get("story") is Dictionary and Pilots.campaign_closed(MissionBoard.load_mission(String(p["story"].get("mission", "story_01")))):
			continue  # (a build: the campaign past its end for now isn't in here either)
		if p.get("story") is Dictionary and p["story"].has("mission") and MissionBoard.held_back(MissionBoard.load_mission(String(p["story"]["mission"]))):
			continue
		var c := String(p.get("category", "MISC")).to_upper()
		if not got.has(c):
			got[c] = []
		(got[c] as Array).append(p)
	if got.has("MISSIONS"):
		got["MISSIONS"] = _mission_order(got["MISSIONS"])
	var out := []
	for c in CATEGORIES:
		if got.has(c):
			out.append([c, got[c]])
			got.erase(c)
	for c in got:
		out.append([c, got[c]])
	return out


static func category_of(id: String) -> String:  # (with its "sub": "TSF > A-10", the menu's page for it)
	var p := preset(id)
	var cat := String(p.get("category", "MISC")).to_upper()
	return cat if String(p.get("sub", "")) == "" else "%s > %s" % [cat, p["sub"]]


## One preset by its id, a copy of its own each time. Kept once found: a scene's load asks ~30 times, and each read every one of
## the files again (0.7 s of the load, perf 2026-12-24). A file edited while the game runs is read again (its time).
static func preset(id: String) -> Dictionary:
	var at := []
	for f in [FILE] + MORE_FILES:
		at.append(FileAccess.get_modified_time(f))
	if at != _kept_at:
		_kept_at = at
		_kept.clear()
	if not _kept.has(id):
		_kept[id] = {}
		for p in presets():
			if String(p.get("id", "")) == id:
				_kept[id] = p
				break
	return (_kept[id] as Dictionary).duplicate(true)


static var _kept := {}
static var _kept_at := []


## A preset's wing slot as flown: yours if you fly in it (a save can put you in 04) goes to the first slot nobody has, so the
## scene still brings its whole wing.
static func wing_slot(s: int, p: Dictionary) -> int:
	if s != Net.my_slot:
		return s
	var taken := [Net.my_slot]
	for w in p.get("wing", []):
		taken.append(int(w["slot"]))
	for f in range(1, Net.MAX_PILOTS + 1):
		if not f in taken:
			return f
	return s


## Set the game up to play preset `id` next time main.tscn loads (the menu, --debug-scene).
static func select(id: String) -> void:
	var p := preset(id)
	if p.is_empty():
		push_error("debug scene '%s' isn't in %s" % [id, FILE])
		return
	current = id
	menu_page = true
	if p.has("ground_patch"):  # the GROUND test patch (TerrainView.ground_patch): x, z, half
		var gp: Dictionary = p["ground_patch"]
		Engine.set_meta("ground_patch", Vector4(float(gp["x"]), float(gp["z"]), float(gp.get("half", 200.0)), 1.0))
	elif Engine.has_meta("ground_patch"):
		Engine.remove_meta("ground_patch")
	if p.has("scene"):
		return  # (its own scene: nothing of a mission to set up)
	if p.has("story"):
		# The real story mission from a midpoint (Story.debug_start): its own flight, off the record.
		Game.debug_flight = true
		if not (SimBout.chained and SimBout.is_mission(Game.mission_id)):  # (the bout's next round: not back to the preset's first)
			Game.mission_id = String(p["story"].get("mission", "story_01"))
		Game.ai_wing = null
		inspect = bool(p["story"].get("inspect", false))
		if inspect:
			Game.ai_wing = []  # (INSPECT: solo)
		if bool(p["story"].get("solo", false)):
			Game.ai_wing = []  # ("solo": no AI wing, nothing else changed: THE DOGFIGHT ARENA's 1 v n)
		if String(p.get("category", "")) == "PLAYTESTING" and (PilotGen.pt_wing == "solo" or "--pt-wing=solo" in OS.get_cmdline_user_args()):
			Game.ai_wing = []  # (PILOT AND WING > WING PILOTS: NONE: you fly alone)
		if p["story"].has("roll"):
			# A modular sortie (scripts/sortie_gen.gd) at a midpoint: its variants forced ("roll":
			# "stage:variant,..."), the rest from "seed".
			var tpl = JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % Game.mission_id))
			var forced := {}
			for q in String(p["story"]["roll"]).split(","):
				if q.contains(":"):
					forced[q.get_slice(":", 0)] = q.get_slice(":", 1)
			SortieGen.forget(Game.mission_id)
			# (--sortie-grade / --sortie-tier: the preset at that difficulty, as the board would roll it)
			var tier := SortieGen._arg_tier()
			if tier == "":
				tier = String(p["story"].get("tier", ""))  # (the preset's own grade: a benchmark's sortie as the Developer flew it)
			if p.has("bench"):
				seed(int(p["bench"].get("seed", 1)))  # (the FPS benchmark: the same draws through the load every run)
			var sraw = p["story"].get("seed", 1)
			var sseed: int = randi() if sraw is String and sraw == "fresh" else int(sraw)  # ("fresh": a new roll each time, the PLAYTESTING page's LASERJAGD by map)
			if p.has("soak"):
				# THE SWARM BEHAVIOUR SOAK: its seed and zone from the command line (--soak-seed=n, --soak-zone=kitayama|coast)
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--soak-seed="):
						sseed = int(a.substr(12))
					elif a.begins_with("--soak-zone="):
						forced["zone"] = a.substr(12)
				seed(sseed)
				LogBatch.out("SOAK seed %d zone %s" % [sseed, forced.get("zone", "")])
			SortieGen.set_roll(Game.mission_id, SortieGen.roll(tpl, sseed, forced, tier))
		return
	Game.debug_flight = true  # off the record (main.gd _return_to_base, the story)
	if p.has("bench"):
		seed(int(p["bench"].get("seed", 1)))  # (the FPS benchmark: the same draws through the load every run)
	Game.mission_id = "debug/" + id  # (no such file: the mission is mission_data())
	var slots := []
	for w in p.get("wing", []):
		slots.append(wing_slot(int(w["slot"]), p))
	Game.ai_wing = slots


## The current preset's "story" block (a story mission from a midpoint), or {}.
static func story_cfg() -> Dictionary:
	if current == "":
		return {}
	var s = preset(current).get("story", {})
	return s if s is Dictionary else {}


## A PLAYTESTING scene that is the real sortie from its very start (no "beat" to jump to): it keeps the start's
## intro (the boarding, the pad crew's fuelling) and is left standing where the sortie puts it, not thrown into NOE
## (the Developer 2026-11-16: "laserjagd missions started from the menu cause the player to slide forward, with no
## intro sequence e.g. no fueling frames, no board sequence").
static func from_start(id := current) -> bool:
	if id == "":
		return false
	var p := preset(id)
	var s = p.get("story", {})
	return String(p.get("category", "")) == "PLAYTESTING" and s is Dictionary and not (s as Dictionary).has("beat") and not (s as Dictionary).has("player")


## The scene a preset plays instead of a mission ("scene"), or "".
static func scene_of(id: String) -> String:
	return String(preset(id).get("scene", ""))


## Back to normal play (the menu, Esc).
static func clear() -> void:
	if current == "":
		return
	current = ""
	_mission = {}
	CockpitDeath.voice_as = ""
	Game.debug_flight = false
	Game.ai_wing = null
	Game.mission_id = "hunt_laser"


## main.gd: the scene as a mission dictionary (zone, start, weather, formations ...).
static func mission_data(id: String) -> Dictionary:
	var p := preset(id)
	if p.has("story"):
		# The story mission itself (no embark: you're already flying, mid-story).
		var md = SortieGen.load_mission(Game.mission_id if SimBout.chained and SimBout.is_mission(Game.mission_id) else String(p["story"].get("mission", "story_01")))  # (a modular sortie: compiled for its roll)
		_mission = (md as Dictionary).duplicate() if md is Dictionary else {}
		if not from_start(id):  # (a PLAYTESTING sortie from its start keeps them: the boarding, the pad's fuelling and arming)
			_mission.erase("embark")
			_mission.erase("pad_service")  # (nor the start's ground crew: scripts/pad_service.gd)
		_anchors = {}
		return _mission
	var zone := String(p.get("zone", Terrain.DEFAULT_ZONE))
	SeawallSite.launch_set(String(p.get("launch", "hangar")))  # ("launch": "tube": THE SEAWALL's launch tubes at its site, not the box hangar)
	Terrain.set_zone(zone)
	SeawallSite.launch_set(SeawallSite.launch_kind)
	var st = p.get("start", {})
	var at := Vector3.ZERO
	var yaw := 0.0
	if st is String:
		var pt := Terrain.point(st)
		at = Vector3(float(pt.get("x", 0.0)), 0, float(pt.get("z", 0.0)))
		yaw = float(pt.get("yaw", 0.0))
	elif st.has("x"):
		at = Vector3(float(st["x"]), 0, float(st["z"]))
		yaw = float(st.get("yaw", 0.0))
	else:
		var z := float(st.get("road_z", DEFAULT_ROAD_Z))
		at = Vector3(Terrain.road_x(z) + float(st.get("off", 0.0)), 0, z)
		yaw = float(st.get("yaw", 0.0))
	_anchors = {"me": at}
	LogBatch.out("DEBUG SCENE origin (%.0f, %.0f), ground %.1f m, yaw %.0f deg (for --freecam-at)" % [at.x, at.z, Terrain.height(at.x, at.z), yaw])
	for w in p.get("wing", []):
		if w.has("at"):
			_anchors["wing:%d" % int(w["slot"])] = _rel(at, yaw, w["at"])
	var forms := []
	for g in p.get("beta", []):
		var c := _rel(_anchors.get(String(g.get("near", "me")), at), yaw, g.get("at", [0, 100]))
		var sp := maxf(float(g.get("spread", 20.0)), 10.0)
		var n := int(g.get("count", 1))
		var f := {"wx": c.x, "z": c.z, "rx": sp, "rz": sp, "drift": float(g.get("walk", 0.0)), "count": n, "mix": {String(g["kind"]): 1.0}}
		if g.has("walk_dir"):
			var wd := deg_to_rad(float(g["walk_dir"]))
			f["heading"] = float(g["walk_dir"])
			f["face"] = [-sin(wd), -cos(wd)]
			f["keep_pace"] = true
		if g.has("pack"):
			f["pack"] = float(g["pack"])  # (a block of them that far apart, body to body: Swarm.pack_layout)
		if g.has("nest"):
			f["nest"] = int(g["nest"])  # (a group the "carpet" trigger's sweep takes: Bombing.start_carpet's groups)
		if g.has("classes"):
			f["classes"] = g["classes"]  # (a mod's BETA classes: id -> their share, BetaClasses)
		if g.has("dust"):
			f["dust"] = float(g["dust"])  # (the herd's dust cloud scale, Swarm: 0 none)
		if bool(g.get("ashore", false)):
			f["ashore"] = true  # (Swarm: it walks on out of the sea, engaged or not, till it's on dry land)
		if g.has("column"):
			# a stream headed at you, that long (Swarm's "column"); "aim": [right, ahead] at that spot instead
			var aim := _rel(at, yaw, g["aim"]) if g.has("aim") else at
			f["column"] = [aim.x, aim.z, float(g["column"])]
		if String(g["kind"]) == "laser":
			f["count"] = 0
			f["mix"] = {}
			f["lasers"] = n
			f["laser_spread"] = maxf(float(g.get("spread", 20.0)), 0.5)  # (exact: a Laser-class where the scene puts it)
		forms.append(f)
	if p.get("tunnel_swarm", {}).has("pool"):  # (the tunnels' leaping Tank-class: TunnelSwarm's stand-ins; asleep in a far corner, never drawn there)
		forms.append({"wx": clampf(at.x - 9000.0, -15000.0, 15000.0), "z": clampf(at.z + 12000.0, -15000.0, 15000.0), "rx": 20.0, "rz": 20.0, "count": TunnelSwarm.LEAP_CLINGERS, "drift": 0.0, "asleep": true, "nest": TunnelSwarm.LEAP_NEST,
			"dust": 0.0, "mix": {"tank": 1.0}})
	# Last, one Tank-class asleep in a far corner (never drawn or simulated): the mission code
	# takes the last formation for "the main herd" (and with no BETA at all, needs one).
	forms.append({"wx": clampf(at.x + 9000.0, -15000.0, 15000.0), "z": clampf(at.z - 12000.0, -15000.0, 15000.0),
		"rx": 20.0, "rz": 20.0, "count": 1, "drift": 0.0, "asleep": true, "mix": {"tank": 1.0}})
	var pl: Dictionary = p.get("player", {})
	# main.gd puts you at the start point plus your wing slot's offset (04 flies 110 m back):
	# the start goes that much the other way, so you stand on the scene's own spot.
	var slot_off: Dictionary = load("res://scripts/main.gd").SLOT_OFFSET
	var st_at: Vector3 = at - Basis(Vector3.UP, deg_to_rad(yaw)) * (slot_off.get(Net.my_slot, Vector3.ZERO) as Vector3)
	_mission = {"id": "debug_" + id, "name": "DEBUG: " + String(p.get("name", id)), "zone": zone,
		"weather": p.get("weather", "clear"), "start": {"x": st_at.x, "z": st_at.z, "yaw": yaw, "ground": true},
		"formations": forms, "allies_spectator": not bool(pl.get("prey", true)), "haf": true,
		"weapons": String(p.get("weapons", "free")), "weapons_auto": bool(p.get("weapons_auto", true))}
	_mission["launch"] = SeawallSite.launch_kind  # (THE SEAWALL's site as this preview asked for it: main.gd reads the mission's)
	if p.has("allies"):
		# The army (scripts/allies.gd groups): "at" / "target" as [right, ahead] of the start, "face" from its facing.
		var al := []
		for a in p["allies"]:
			var e: Dictionary = (a as Dictionary).duplicate()
			var w := _rel(at, yaw, a.get("at", [0, 0]))
			e["at"] = [w.x, w.z]
			if a.has("route"):
				e["route"] = (a["route"] as Array).map(func(q): var rw := _rel(at, yaw, q); return [rw.x, rw.z])
			if a.has("target"):
				var tw := _rel(at, yaw, a["target"])
				e["target"] = [tw.x, tw.z]
			e["face"] = yaw + float(a.get("face", 0.0))
			al.append(e)
		_mission["allies"] = al
	if p.has("ride_home"):
		# (THE RIDE HOME: a mission's home point, GroundRide; [right, ahead] of the start)
		var rh := _rel(at, yaw, p["ride_home"])
		_mission["ride_home"] = {"x": rh.x, "z": rh.z, "name": "THE TEST POINT"}
	if p.has("defences"):
		# Front-line defences (scripts/defences.gd's block), each line's points and "enemy" as [right, ahead] of the start.
		var df: Dictionary = (p["defences"] as Dictionary).duplicate(true)
		for ln in df.get("lines", []):
			var pts := []
			for q in ln.get("line", []):
				var w := _rel(at, yaw, q)
				pts.append([w.x, w.z])
			ln["line"] = pts
			if ln.has("enemy"):
				var ew := _rel(at, yaw, ln["enemy"])
				ln["enemy"] = [ew.x, ew.z]
		_mission["defences"] = df
	if p.has("zone_defences"):
		_mission["zone_defences"] = bool(p["zone_defences"])
	return _mission


## Swarm.formations_for: the scene's formations.
static func formations() -> Array:
	return _mission.get("formations", [])


## main.gd, the end of _ready: the scene takes over from here.
static func attach(main) -> void:
	var n := DebugScenes.new()
	n.name = "DebugScene"
	main.add_child(n)
	n.setup(main)


static func _rel(origin: Vector3, yaw_deg: float, ra) -> Vector3:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return origin + b * Vector3(float(ra[0]), 0, -float(ra[1]))


var _radio_muted := false


func _exit_tree() -> void:
	for id in _saves:  # (the screenshots still being written: _save_shot)
		WorkerThreadPool.wait_for_task_completion(id)
	_saves.clear()
	if _radio_muted:
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Radio"), "--mute-radio" in OS.get_cmdline_user_args())

func setup(main) -> void:
	m = main
	cfg = preset(current)
	if cfg.has("story"):
		# (the story does it all, Story.debug_start: here only the tag, F9 and Esc)
		_make_tag()
		LogBatch.out("DEBUG SCENE %s: %s (story %s from beat %s%s)" % [current, cfg.get("name", ""), cfg["story"].get("mission", ""),
			cfg["story"].get("beat", ""), (", cue " + String(cfg["story"]["from"])) if cfg["story"].has("from") else ""])
		if bool(cfg["story"].get("spectate", false)):
			m.free_cam.spectate_start()  # (the whole mission on the autopilot, the free camera on: scripts/free_cam.gd)
		elif Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--freecam-at=")):
			m.free_cam.start()  # (tests: a shot of a place from a story preset, --freecam-at=x,y,z,yaw,pitch)
		if cfg.has("bench"):
			add_child(FpsBench.make(m, current, cfg))  # (a story moment as an FPS benchmark: bench_lj_hold, a "world" route)
		if cfg.has("soak"):
			# THE SWARM BEHAVIOUR SOAK (docs/swarm_bugs_2026-10-25.md): the story's autopilot flies you through it (LOD
			# transitions, the wing's fight), its own timed triggers (the wing knocked down, ejecting, self-destructing:
			# targets that go), the stall watch on (StallWatch.wanted).
			if m.auto_name == "":
				m.auto_name = "story"
		if cfg.has("alpha"):
			_alpha_cfg = cfg["alpha"]  # (THE ALPHA TANK-CLASS: spawned once the story has built the drift's cavern, _alpha_spawn)
		if true:  # (was soak / bench only: any story scene's own triggers, e.g. hh_heavy_early's heavy_kill)
			# (a benchmark's own timed triggers too: a forced event mid-run, e.g. spike_hl_wing's wingmate downed)
			for t in cfg.get("triggers", []):
				_triggers.append(t)
			_triggers.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
		return
	_yaw0 = float(_mission["start"]["yaw"])
	_anch = _anchors.duplicate()  # (this scene's own copy: the statics change when it's left)
	process_physics_priority = 1000  # after main.gd's tick (the swarm has moved: holds re-pin)
	if not bool(cfg.get("radio_script", false)):
		m.radio.SCRIPT = []  # (the sortie's timed script; barks and calls stay on)
	if bool(cfg.get("mute_radio", false)):
		_radio_muted = true  # (no barks, calls or screams on the air: the Radio bus muted while the scene runs)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Radio"), true)
		# (and the radio itself shut, as the debrief does: the Developer 2026-11-15, horde_1500_dustbowl_a10, "im getting barks
		# even though I have no wingmates": the sortie's own calls (laser warnings, "through", sound-offs) still went out in
		# the empty wing slots' voices, and the bus mute alone let them be heard)
		m.radio.close()
	if bool(cfg.get("shorts_hud", false)):
		var sh := preload("res://scripts/shorts_hud.gd").new()  # (a big kill count + FPS, inside a Short's 9:16 crop)
		sh.name = "ShortsHud"  # (F11 finds it: main.gd)
		m.add_child(sh)
		sh.setup(m.swarm)
	# The sortie's approach calls ("contact, eight thousand", "closing on the main herd") would
	# be nonsense here: already said. The BETA calls, the wing's barks and screams stay on.
	m._contact = true
	for id in ["contact", "close", "me_close", "main_herd", "me_through"]:
		m.radio._said[id] = true
	var p: PilotMech = m.player
	var pl: Dictionary = cfg.get("player", {})
	p.invuln = p.invuln or bool(pl.get("invuln", false))
	p.invuln_downs = p.invuln_downs or bool(pl.get("invuln_downs", false))  # (unkillable, but still put down: the Grappler pounce)
	p.weightless = bool(pl.get("weightless", false))
	if bool(pl.get("sword", false)):
		m._sword_at = 0.4  # (the Type-79 drawn just after the start: SwordCqb)
	if String(pl.get("pintles", "")) == "empty":  # (no autocannons on the pintles: the CQB scenes)
		m.weapons.set_pintle_load("empty")
		m.fp_arms.set_pintle_load("empty")
	if bool(pl.get("unarmed", false)) and m.sword != null:  # (no rifles: bare hands, the sword on its pylon)
		m.sword.set_unarmed(true)
	for inf_d in cfg.get("infantry", []):  # (army soldiers standing: the front line's figures, scripts/infantry.gd)
		if _inf == null:
			_inf = load("res://scripts/infantry.gd").new()
		var iat := _rel(_anch["me"], _yaw0, inf_d.get("at", [0, 20]))
		_inf.add(0, iat, deg_to_rad(_yaw0 + float(inf_d.get("yaw", 180.0))), int(inf_d.get("pose", 0)), randf())
	if _inf != null:
		_inf.commit(m.world_root)
	for pf in cfg.get("pilot_figures", []):  # (your pilot standing there in the hardsuit: the out-of-the-machine figure, Set4Figure)
		var fig := Set4Figure.make(Pilots.flying_look())
		m.world_root.add_child(fig)
		var fat := _rel(_anch["me"], _yaw0, pf.get("at", [0, 10]))
		fig.position = Vector3(fat.x, Terrain.height(fat.x, fat.z), fat.z)
		fig.rotation.y = deg_to_rad(_yaw0 + float(pf.get("yaw", 180.0)))
		if "anim" in fig:
			fig.anim = "idle"
	for ci in (cfg.get("civilians", []) as Array).size():  # (people standing about: REFUGEE's figures, EvacCrowd)
		var cv: Dictionary = cfg["civilians"][ci]
		if not cv.has("beta"):
			_civ_place(ci, _rel(_anch["me"], _yaw0, cv.get("at", [0, 30])))
	for d in cfg.get("dummies", []):  # (the CQB training dummy, facing you: TrainingDummy)
		var td := TrainingDummy.new()
		var dat := _rel(_anch["me"], _yaw0, d.get("at", [0, 14]))
		dat.y = Terrain.height(dat.x, dat.z)
		m.player_model.get_parent().add_child(td)
		td.setup(dat, deg_to_rad(_yaw0 + float(d.get("yaw", 0.0))), float(d.get("scale", 1.0)))
	CockpitDeath.voice_as = String(pl.get("voice_as", ""))
	match String(pl.get("state", "ground")):
		"hover":
			var alt := float(pl.get("alt", 20.0))
			p.set_hover(true)
			p.pos.y = Terrain.ground_top(p.pos.x, p.pos.z) + alt
			p.vel = Vector3.ZERO
			p.hover_alt = alt
			p.grounded = false
		"weev":
			# Face down the road with the parked machine clear of the chase camera.
			p.dismount(p.pos + p.flat_forward() * 16.0, p.yaw)
			p.dismounted = false  # as after an ejection, no boarding prompt
			m.set_outside(true)
			m.cockpit.set_screens("dark")
			var rides := PilotMech.EvacScooter.Rides.IDS
			m.last_resort.mount_scooter(maxi(0, rides.find(pl.get("ride", "weev"))))
		"foot":
			# Out of the machine, a short walk off, the hatch open and the lift down.
			var lf: Vector3 = m.embark.lift_foot()
			var spot: Vector3 = lf + Basis(Vector3.UP, p.yaw) * Vector3(float(pl.get("side", -8.0)), 0, -float(pl.get("walk", 26.0)))
			m.embark.ready_on_foot(spot)
			if bool(pl.get("ejected", false)):
				p.dismounted = false  # (as out of a lost machine: GroundRide's test)
		"noe":
			p.set_noe(true)
			p.pos.y = Terrain.ground_top(p.pos.x, p.pos.z) + 9.0
			p.vel = p.flat_forward() * float(pl.get("speed", 60.0))
			p.cruise = 0.6
			p.grounded = false
	p.prev_pos = p.pos
	if Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--freecam-at=")):
		m.free_cam.start()  # (tests: a shot of a place from any preset, --freecam-at=x,y,z,yaw,pitch: the CITY LAB's)
	_climb = float(pl.get("climb", 0.0))
	_climb_margin = float(pl.get("climb_margin", 6.0))
	if bool(pl.get("boost", false)):
		p.auto = {"boost": true, "dodge": false}  # (Shift held; "dodge": not an old autopilot's jump-dodge)
		if pl.has("w"):
			p.auto["w"] = float(pl["w"])  # (W held too: boost-sprinting along the ground, "boost_skim")
	if bool(pl.get("walk_slow", false)):
		p.walk_slow = true  # (walking, not running: the walk toggle on, for filming the walk)
	_shed_all = bool(pl.get("shed_all", false))
	_log_dt = float(cfg.get("log", 0.0))
	for w in cfg.get("wing", []):
		var wm: Wingman = m._wingman(wing_slot(int(w["slot"]), cfg))
		if wm == null:
			continue
		wm.scripted = bool(w.get("scripted", false))
		wm.story_tough = bool(w.get("tough", false))
		wm.story_park = bool(w.get("park", false))
		_wing_livery(wm, w)
		_wing_post(wm, w)
		if w.has("hand_sword") or w.has("hands") or w.has("shield") or (w.has("pylons") and String(w["pylons"]) in Livery.PINTLE_LOADS):  # (its hands: a hand-carried Type-79, the Type-92: Livery.apply_loadout; its pintle load: a sword, two)
			# (a fit the scene names is the whole fit: what it leaves out is the plain two guns, not the slot's wing loadout,
			# THE WING'S OWN LOADOUTS 2026-11-27; so a scene written before them flies what it always flew)
			var lo := {} if w.has("hands") else {"shield": false, "hand_sword": "none"}
			for k in ["pylons", "shield", "shield_side", "hand_sword", "hands", "rack", "rifle"]:
				if w.has(k):
					lo[k] = w[k]
			wm.refit_loadout(lo)
			# (a hand the wing loadout had the shield or the sword in carries a gun again: loaded, as on a machine built with this fit)
			for hi2 in 2:
				if not wm.rifle_out(hi2):
					wm.ammo["rifle"][hi2] = wm.rmag
					if not wm._long_gun:
						wm.he[hi2] = int(Weapons.ALT_120["mag"])
			if wm.shield_arm < 0:
				wm.shield = null
		if w.has("class"):  # (its PILOT CLASS: the guns' and the blade's skill)
			wm.pilot_class = String(w["class"]).to_upper()
			wm.set_skill(PilotRanks.skill(wm.pilot_class))
		var modes: Array = w.get("modes", ["foot", "noe", "boost"])
		if bool(w.get("duel", false)):  # (a sparring TSF: walks at you, the Type-79 two-handed: DuelPuppet)
			wm.puppet = DuelPuppet.new(wm, p, String(w.get("class", "VETERAN")).to_upper(), w.get("modes", ["foot"]))
		elif bool(w.get("hostile", false)):  # (an enemy TSF: MeleeAI drives it whole)
			_make_hostile(wm, w)
		elif bool(w.get("melee", false)) or w.has("ace"):
			if wm.melee == null:
				wm.melee = MeleeAI.of(wm)
				wm.add_child(wm.melee)
			wm._melee_cls = wm.pilot_class
			wm.melee.setup(wm.pilot_class, String(w.get("ace", "")))
			if w.has("ace"):
				wm.melee.style = String(w["ace"])
				wm.melee.sk = PilotRanks.melee(wm.melee.cls, wm.melee.style)
			wm.melee.forced = bool(w.get("melee", false))
			wm.melee.modes = modes
		var key := "wing:%d" % int(w["slot"])
		if _anch.has(key):
			var at: Vector3 = _anch[key]
			wm.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
			wm.yaw = p.yaw
			wm.vel = Vector3.ZERO
			wm.position = wm.pos
			wm.reset_physics_interpolation()
	# Trailer v6 (tools/trailer/trailer_scenes.json): friendly TSFs past the four pilot slots ("allies": slots 5+,
	# another flight in its own "livery"), each set up as a wing entry is ("post", "livery", "class", "hands" ...).
	var ai_n := 0
	for al in cfg.get("allies", []):
		if al.has("type"):
			continue  # (the army's: a vehicle or a TSA, Allies' own; it was also getting a TSF here)
		var aat := _rel(_anch["me"], _yaw0, al.get("at", [0, 100]))
		aat.y = Terrain.height(aat.x, aat.z)
		var awm: Wingman = m.make_wingman(5 + ai_n, String(al.get("callsign", "SH%d" % (ai_n + 1))),
			Vector3(float(al.get("at", [0, 0])[0]), 0, 20.0), aat, Color(0.5, 0.55, 0.65), Livery.ai(1 + ai_n % 3))
		ai_n += 1
		m.world_root.add_child(awm)
		Game.wing.append(awm)
		awm.yaw = deg_to_rad(_yaw0)
		awm.position = awm.pos
		awm.story_tough = bool(al.get("tough", true))
		awm.story_park = bool(al.get("park", false))
		_wing_livery(awm, al)
		_wing_post(awm, al)
		if al.has("hand_sword") or al.has("hands"):
			var alo := {}
			for k in ["pylons", "shield", "shield_side", "hand_sword", "hands", "rack", "rifle"]:
				if al.has(k):
					alo[k] = al[k]
			awm.refit_loadout(alo)
		if al.has("class"):
			awm.pilot_class = String(al["class"]).to_upper()
			awm.set_skill(PilotRanks.skill(awm.pilot_class))
	var hi := 0
	for h in cfg.get("hostiles", []):
		# Enemy TSFs past the four pilot slots (slots 11+: a flight of them, MeleeAI's), facing you.
		var hat := _rel(_anch["me"], _yaw0, h.get("at", [0, 300]))
		hat.y = Terrain.height(hat.x, hat.z)
		var hwm: Wingman = m.make_wingman(11 + hi, "E%d" % (hi + 1), Vector3.ZERO, hat, Color(0.5, 0.24, 0.2), Livery.ai(1 + hi % 3))
		hi += 1
		m.world_root.add_child(hwm)
		Game.wing.append(hwm)
		hwm.yaw = deg_to_rad(_yaw0) + PI
		hwm.position = hwm.pos
		if h.has("pylons"):
			hwm.refit_pylons(String(h["pylons"]))
		hwm.pilot_class = String(h.get("class", "VETERAN")).to_upper()
		hwm.set_skill(PilotRanks.skill(hwm.pilot_class))
		h["hostile"] = true
		_make_hostile(hwm, h)
	var fi := 0
	for f in cfg.get("flight2", []):
		# Another flight on our side (slots 5+, callsigns B1, B2 ...: AI TSFs in the fight beside the wing, as a
		# sortie's other flight), facing the way you face.
		var fat := _rel(_anch["me"], _yaw0, f.get("at", [0, -60]))
		fat.y = Terrain.height(fat.x, fat.z)
		var fra: Array = f.get("at", [0, -60])
		var fwm: Wingman = m.add_wingman(5 + fi, "B%d" % (fi + 1), Vector3(float(fra[0]), 0.0, -float(fra[1])), fat, Color(0.62, 0.66, 0.74), Livery.ai(1 + fi % 3))
		fi += 1
		fwm.yaw = deg_to_rad(_yaw0)
		fwm.position = fwm.pos
		fwm.story_tough = bool(f.get("tough", false))
		fwm.reset_physics_interpolation()
	var fcs: Array = ([cfg["fort"]] if cfg.has("fort") else []) + (cfg.get("forts", []) as Array)
	for fk in fcs.size():
		# A Fort-class (FortClass: its stinger), facing you.
		var fc: Dictionary = fcs[fk]
		var fat := _rel(_anch["me"], _yaw0, fc.get("at", [0, 260]))
		fat.y = Terrain.height(fat.x, fat.z)
		var to_me: Vector3 = _anch["me"] - fat
		var fort := XinbaMake.fort(m, fat, atan2(-to_me.x, -to_me.z))
		fort.net_id = fk
		m.world_root.add_child(fort)
	if cfg.has("reaver"):
		# THE REAVER (Reaver), facing you.
		var rvc: Dictionary = cfg["reaver"]
		var rva := _rel(_anch["me"], _yaw0, rvc.get("at", [0, 400]))
		rva.y = Terrain.height(rva.x, rva.z)
		var rvt: Vector3 = _anch["me"] - rva
		var rv := Reaver.new(m, rva, atan2(-rvt.x, -rvt.z) + deg_to_rad(float(rvc.get("yaw", 0.0))))
		rv.show_off = bool(rvc.get("show", false))
		rv.hp = float(rvc.get("hp", Reaver.HP))
		rv.only = String(rvc.get("attack", ""))
		rv.only_prey = int(rvc.get("prey", -1))
		m.player.invuln_downs = true  # (unkillable, it still throws you)
		m.world_root.add_child(rv)
	if cfg.has("tunnel_swarm") and Terrain.interior != null:
		# The tunnels' BETA (TunnelSwarm over the shared TunnelNav layer): their waves through the graph at you.
		m.world_root.add_child(TunnelSwarm.make(m, cfg["tunnel_swarm"]))
	for hl in cfg.get("heavy_lasers", []):
		# A Heavy Laser-class (HeavyLaser), facing you.
		var hat := _rel(_anch["me"], _yaw0, hl.get("at", [0, 3000]))
		var to_me2: Vector3 = _anch["me"] - hat
		m.world_root.add_child(XinbaMake.heavy_laser(m, hat, atan2(-to_me2.x, -to_me2.z)))
	var gi := 0
	for g in cfg.get("beta", []):
		_groups.append([g, gi, false])
		gi += 1
	for t in cfg.get("triggers", []):
		_triggers.append(t)
	_triggers.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	# (--chase / --zonecam: the chase view's camera from the start, as an autopilot's run has it: captures)
	m.no_music = not bool(cfg.get("music", true))
	if cfg.has("music_track") and not m.no_music and ResourceLoader.exists(String(cfg["music_track"])):
		# (the mission's random battle track swapped for this one, looped: "music_track")
		var tr := load(String(cfg["music_track"])) as AudioStream
		if tr is AudioStreamMP3:
			(tr as AudioStreamMP3).loop = true
		var was: bool = m.music.playing
		m.music.stream = tr
		if was:
			m.music.play()
		LogBatch.out("DEBUG SCENE music: %s (playing %s)" % [String(cfg["music_track"]).get_file(), str(was)])
	var want_chase: bool = (String(cfg.get("view", "cockpit")) == "chase" or m._force_chase) and not "--cockpit" in OS.get_cmdline_user_args()  # (--cockpit: captures from the seat)
	if want_chase and not m.chase:
		m._toggle_chase()
	# The HUD's waypoint: the first BETA group (else straight ahead), not the absent Laser-class.
	var first: Array = cfg.get("beta", [])
	m.hud.waypoint = _rel(_anch.get(String(first[0].get("near", "me")), _anch["me"]), _yaw0,
		first[0].get("at", [0, 100])) if not first.is_empty() else _rel(_anch["me"], _yaw0, [0, 2000])
	if p.phase == "foot":
		m.hud.waypoint = m.embark.lift_foot()  # (your TSF)
	if bool(cfg.get("mute_lasers", false)):
		m.lasers.mute = true  # (the Laser-class there: no ceiling, no sight, no fire)
	if cfg.has("laser_near"):  # (THE NEAR FIELD, as a mission's "laser_near": LaserNet)
		m.lasers.near_skim_r = float(cfg["laser_near"].get("skim_r", 0.0))
		m.lasers.near_kill_r = float(cfg["laser_near"].get("kill_r", 0.0))
		m.lasers.near_skim_feet = float(cfg["laser_near"].get("skim_feet", 3.0))
	if bool(cfg.get("lineup", false)):
		_lineup_labels()
		m.lasers.mute = true  # (the Laser-class there: no ceiling, no sight, no fire)
		m.hud.waypoint = _rel(_anch["me"], _yaw0, [0, 2000])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--melee-cam"):  # (review clips: the camera beside the AI melee, tools/melee_cam.gd)
			var mc_slot := int(a.substr(12)) if a.length() > 12 else -1
			add_child(load("res://tools/melee_cam.gd").new(m, mc_slot, String(cfg.get("name", ""))))
	_make_tag()
	LogBatch.out("DEBUG SCENE %s: %s (%d BETA groups, %d wing, %d triggers)" % [current, cfg.get("name", ""), _groups.size(),
		cfg.get("wing", []).size(), _triggers.size()])
	if cfg.has("bench"):
		add_child(FpsBench.make(m, current, cfg))  # (the FPS / PERFORMANCE scenes: the warm-up lock, GO, the results)


## Trailer v6: a wing / ally entry's "livery": a Livery.PRESETS name ("UN BLUE", "ROYAL GUARD" ...) or a livery
## dictionary: the machine repainted (its weapons kept), so each flight on screen has its own scheme.
func _wing_livery(wm: Wingman, w: Dictionary) -> void:
	if not w.has("livery") or wm.model == null:
		return
	var src = w["livery"]
	var liv: Dictionary = Livery.preset(String(src)) if src is String else Livery.normalize(src)
	for k in ["pintle", "shield", "shield_side", "hand_sword", "hands"]:
		if wm.model.livery.has(k):
			liv[k] = wm.model.livery[k]
	wm.refit_pylons(String(liv.get("pintle", Livery.PINTLE_DEFAULT)), liv)


## Trailer v6: a wing / ally entry's "post": true holds it on its spot (Wingman.story_post: feet planted, firing
## at what comes), facing "face" deg off the start's heading (0 ahead, 90 right, 180 back).
func _wing_post(wm: Wingman, w: Dictionary) -> void:
	if not bool(w.get("post", false)):
		return
	var key := "wing:%d" % wm.slot
	var at: Vector3 = _anch[key] if _anch.has(key) else wm.pos
	wm.story_post = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	var fd := Basis(Vector3.UP, deg_to_rad(_yaw0 - float(w.get("face", 0.0)))) * Vector3(0, 0, -1)
	wm.story_face = atan2(-fd.x, -fd.z)
	wm.yaw = wm.story_face


## An enemy TSF (a wing entry's "hostile", or a "hostiles" one): its MeleeAI drives it whole (the puppet).
func _make_hostile(wm: Wingman, w: Dictionary) -> void:
	var hm := MeleeAI.of(wm)
	hm.hostile = true
	hm.spar = bool(w.get("spar", false))
	hm.foe_pick = String(w.get("foe", "any"))
	hm.modes = w.get("modes", ["foot", "noe", "boost"])
	hm.hp = float(w.get("hp", MeleeAI.HOSTILE_HP))
	wm.hostile = true
	wm.melee = hm
	wm.puppet = hm
	wm.add_child(hm)
	hm.setup(wm.pilot_class, String(w.get("ace", "")))
	if w.has("ace"):
		hm.style = String(w["ace"])
		hm.sk = PilotRanks.melee(hm.cls, hm.style)


## beta_lineup: a name over each group's spot (a billboard in the world), the height of its kind.
func _lineup_labels() -> void:
	for g in cfg.get("beta", []):
		if not g.has("label"):
			continue
		var at := _rel(_anch.get(String(g.get("near", "me")), _anch["me"]), _yaw0, g.get("at", [0, 100]))
		var h := float(Swarm.KINDS[String(g["kind"])]["h"])
		var l := Label3D.new()
		l.text = String(g["label"])
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.shaded = false
		l.fixed_size = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		l.font_size = 64
		l.pixel_size = 0.1  # (a name ~6 m tall: readable from the player's start and from beside it)
		l.outline_size = 16
		l.double_sided = true
		l.modulate = Color(0.6, 0.6, 0.6) if bool(g.get("corpse", false)) else Color(1.0, 0.68, 0.2)
		var stagger := 9.0 if int(Swarm.KIND_I.get(String(g["kind"]), 0)) % 2 == 1 else 0.0  # (neighbours' names clear of each other)
		l.position = Vector3(at.x, Terrain.height(at.x, at.z) + h + 5.0 + stagger, at.z)
		m.world_root.add_child(l)  # (the world's own viewport: this node isn't in it)


## Test (--lineup-test, with --debug-scene=beta_lineup): at 2 s the live row's spots, at 6 s still there and
## alive (nothing moved them), at 6.5 s ] (their death), at 10 s all of them dead and the player alive.
var _lineup_test := "--lineup-test" in OS.get_cmdline_user_args()
var _lineup_spots: Array = []
var _lineup_reported := false


func _lineup_test_tick(t: float) -> void:
	if t >= 2.0 and _lineup_spots.is_empty():
		for id: int in _lineup_live:
			_lineup_spots.append(Swarm._cur._pos[id])
		LogBatch.out("LINEUP live row: %d standing" % _lineup_live.size())
	elif t >= 6.0 and _lineup_state == 0 and not _lineup_spots.is_empty():
		var ok := _lineup_live.size() == 4
		for i in _lineup_live.size():
			var id: int = _lineup_live[i]
			var moved := Swarm._cur._pos[id].distance_to(_lineup_spots[i])
			if Swarm._cur._alive[id] == 0 or moved > 0.05:
				ok = false
				LogBatch.out("LINEUP FAIL %s alive %s moved %.2f m" % [KIND_OF[Swarm._cur._ki[id]], Swarm._cur._alive[id] != 0, moved])
		LogBatch.out("LINEUP idle %s: nothing moved, nothing attacked (player alive %s)" % ["PASS" if ok and m.player.alive else "FAIL", m.player.alive])
		_lineup_step()
	elif t >= 10.0 and _lineup_state == 1 and not _lineup_reported:
		_lineup_reported = true
		var dead := 0
		for id: int in _lineup_live:
			dead += 0 if Swarm._cur._alive[id] != 0 else 1
		LogBatch.out("LINEUP death %s: %d of %d dead" % ["PASS" if dead == _lineup_live.size() and m.player.alive else "FAIL", dead, _lineup_live.size()])


## beta_lineup, ]: the live row's next animation state (idle -> death; F9 resets).
func _lineup_step() -> void:
	if _lineup_state >= 1:
		return
	_lineup_state = 1
	for id: int in _lineup_live:
		if Swarm._cur._alive[id] != 0:
			Game.swarm.hit(Game.swarm.creatures[id], 99999.0, m.player.pos)
	LogBatch.out("DEBUG SCENE lineup: DEATH (%d killed)" % _lineup_live.size())


func _lineup_hint() -> String:
	if not bool(cfg.get("lineup", false)):
		return ""
	return "    ] ANIMATION: %s" % ["IDLE (]: DEATH)", "DEATH (F9: BACK)"][_lineup_state]


## A corpse group (beta_lineup): everything in its formation killed where it stands.
func _kill_group(bi: int) -> void:
	if bi < Game.swarm.blobs.size():
		for c in (Game.swarm.blobs[bi]["creatures"] as Array).duplicate():
			Game.swarm.hit(c, 99999.0, m.player.pos)


func _forest_run(off: float) -> void:
	var props = m.props
	var me: Vector3 = m.player.pos
	var best := Vector2i.ZERO
	var most := 0
	for k in props._tree_grid:
		var kk: Vector2i = k
		var cx := (kk.x + 0.5) * Props.TREE_CELL
		var cz := (kk.y + 0.5) * Props.TREE_CELL
		if Vector2(cx - me.x, cz - me.z).length() > 2500.0:
			continue
		var n := 0
		for id in props._tree_grid[k]:
			if props.prop_hx[id] <= 0.0 and not props.is_broken(id):
				n += 1
		if n > most:
			most = n
			best = kk
	var c := Vector3((best.x + 0.5) * Props.TREE_CELL, 0.0, (best.y + 0.5) * Props.TREE_CELL)
	var to := Vector3(m.player.pos.x - c.x, 0.0, m.player.pos.z - c.z)
	var dir := to.normalized() if to.length() > 1.0 else Vector3(0, 0, 1)
	var pp := c + dir * off
	pp.y = Terrain.height(pp.x, pp.z)
	m.player.pos = pp
	m.player.prev_pos = pp
	m.player.vel = Vector3.ZERO
	var sw: Swarm = Game.swarm
	var n := 0
	for cr in sw.creatures:
		if Swarm._cur._ki[cr["id"]] != Swarm.K_DESTROYER or Swarm._cur._alive[cr["id"]] == 0 or Swarm._cur._det[cr["id"]] == 0:
			continue
		var a := c - dir * off + dir.cross(Vector3.UP) * (float(n) - 2.5) * 36.0
		a.y = Terrain.height(a.x, a.z)
		Swarm._cur._pos[cr["id"]] = a
		Swarm._cur._yaw[cr["id"]] = atan2(-dir.x, -dir.z)
		sw._glide_reset(int(cr["id"]))
		sw._place(cr)
		n += 1
	LogBatch.out("FOREST RUN: %d trees in the 100 m cell at (%.0f, %.0f); you %.0f m past it, %d Destroyer-class %.0f m short" % [most, c.x, c.z, off, n, off])


func _who(s) -> Node:
	if s == null:
		return null
	var w := String(s)
	if w == "me":
		return m.player
	if w.begins_with("wing:"):
		return m._wingman(int(w.substr(5)))
	if w == "guest":  # (co-op tests: the host's first other human, tools/mp_test.sh; nobody on a guest's own machine or solo)
		if Net.is_host() and Net.online():
			for sl in m.remotes:
				return m.remotes[sl]
		return null
	return null


## Tests ("podgrab"): the n nearest free Tank-class put round the pod at `at` (game coordinates), let go of any
## "hold", so they're really at it (the bark rules count the BETA at the pod) when they latch on.
func _to_pod(at: Vector3, n: int) -> void:
	var sw: Swarm = Game.swarm
	var cand: Array = []
	for c in sw._active:
		if Swarm._cur._alive[c["id"]] != 0 and Swarm._cur._ki[c["id"]] == Swarm.K_TANK and not Swarm.blatched(c):
			cand.append([Swarm._cur._pos[c["id"]].distance_to(at), c])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var i := 0
	for e in cand.slice(0, n):
		var c: Dictionary = e[1]
		var ang := TAU * float(i) / float(maxi(n, 1)) + 0.4
		var spot := at + Vector3(cos(ang), 0.0, sin(ang)) * 3.5
		Swarm._cur._pos[c["id"]] = Vector3(spot.x, Terrain.height(spot.x, spot.z), spot.z)
		sw._place(c)
		for h in _holds:
			if int(h[0]) == int(c["id"]):
				h[1] = Swarm._cur._pos[c["id"]]  # (held there now, at the pod)
		i += 1


func _physics_process(dt: float) -> void:
	if m == null or m.player == null or current == "":  # (Esc: the scene is being left)
		return
	var t: float = m.mission_t
	if cfg.has("story"):
		_keys_tick(t)
		while not _triggers.is_empty() and t >= float(_triggers[0].get("t", 0.0)):
			_fire(_triggers.pop_front())  # (the soak's: the wing's machines going down, out, up)
		_tag.text = "DEBUG SCENE: %s    F9 RESTART    ESC MENU%s" % [String(cfg.get("name", current)), ("" if m.player.alive else "    (KIA)") + _lineup_hint()]
		return
	for e in _groups:
		if not e[2] and t >= float(e[0].get("t", 0.0)):
			e[2] = true
			_bring(e[0], e[1])
	for e in _groups:
		if e[2] and e[0].has("roll") and e[1] < Game.swarm.blobs.size():
			# Rolled on at you (and on over where you stand) as a story rolls its streams: the ones
			# that come within reach break off and charge, the rest keep coming.
			var b: Dictionary = Game.swarm.blobs[e[1]]
			var bp: Vector3 = b["pos"]
			var back: Vector3 = b.get("column", Vector3(0, 0, -1))
			# ("charge": m (with "aim"): it rolls till its middle reaches its aim and stops there, and every CHARGE_EVERY s
			# the ones in its mass within that of the aim break off and charge (Swarm.story_charge, past the swarm's
			# broken-off cap): never left standing about in a mass that's stopped, nor rolling on through and away behind
			# what it's rolling on, nor broken off out of reach (let go as statues): the Developer 2026-11-15,
			# horde_1500_dustbowl_a10: the A-10s "seemed to decide to stop firing", then "a tank class here stopped with
			# his mates instead of constantly moving forward")
			var go := true
			if e[0].has("charge") and e[0].has("aim"):
				var aim_at := _rel(_anch["me"], _yaw0, e[0]["aim"])
				go = (aim_at - bp).dot(-back) > 0.0
				if t >= float(_charge_t.get(e[1], 0.0)):
					_charge_t[e[1]] = t + CHARGE_EVERY
					var nc: int = Game.swarm.story_charge(b, aim_at, float(e[0]["charge"]))
					if nc > 0 and not cfg.has("bench"):
						LogBatch.out("DEBUG SCENE charge: group %d, %d broke off" % [e[1], nc])
			if go:
				Game.swarm.move_formation(b, bp - back * float(e[0]["roll"]) * dt)
			if bool(e[0].get("tide", false)):
				_tide(e, b, t)
	if cfg.has("waves"):
		_waves(t)
	while not _triggers.is_empty() and t >= float(_triggers[0].get("t", 0.0)):
		var tr: Dictionary = _triggers.pop_front()
		var tf := Hitch.t()
		_fire(tr)
		Hitch.lap("scene." + String(tr.get("do", "")), tf)  # (--hitchlog, the benchmark's worst frames: a trigger's own cost)
		if float(tr.get("every", 0.0)) > 0.0:
			# (a repeating trigger: the FPS / PERFORMANCE scenes' barrages and carpet, on a timer)
			var again := tr.duplicate()
			again["t"] = float(tr.get("t", 0.0)) + float(tr["every"])
			again["n"] = int(tr.get("n", 0)) + 1
			_triggers.append(again)
			_triggers.sort_custom(func(a, b): return float(a.get("t", 0.0)) < float(b.get("t", 0.0)))
	if cfg.has("tsf_kneel") and m.player_model != null:
		m.player_model.set_kneel(float(cfg["tsf_kneel"]))  # (your machine held on its knee: MechModel's boarding kneel)
	for ci in (cfg.get("civilians", []) as Array).size():
		# ("beta": gi: put "front" m in front of that group's first BETA, between it and you, once it's brought in)
		var cv: Dictionary = cfg["civilians"][ci]
		var gi := int(cv.get("beta", -1))
		if gi >= 0 and not _civ_h.has(ci) and gi < _groups.size() and _groups[gi][2] and gi < Game.swarm.blobs.size():
			var cs: Array = Game.swarm.blobs[gi]["creatures"]
			if not cs.is_empty():
				var cp: Vector3 = Swarm._cur._pos[cs[0]["id"]]
				var to: Vector3 = m.player.pos - cp
				to.y = 0.0
				_civ_place(ci, cp + to.normalized() * float(cv.get("front", 2.5)))
	for h in _holds:
		var hid: int = h[0]
		var c: Dictionary = Game.swarm.creatures[hid]  # (its "latched" / "swing" / "air": the record's still)
		if Swarm._cur._alive[hid] != 0 and not Swarm.blatched(c) and not c.has("swing") and not Swarm.bair(c):
			Swarm._cur._pos[hid] = h[1]
			Swarm._cur._yaw[hid] = h[2]
			Game.swarm._place(c)
	m.hud.intercept = -1.0  # (no herd to intercept)
	if _aim_group >= 0:
		_aim_tick()
	if _keys_tick(t):
		return
	if _lineup_test:
		_lineup_test_tick(t)
	var p: PilotMech = m.player
	if current == "weev_chase":
		_weev_chase(p, dt)
	elif _weev_hint != null:
		_jump_practice(p)
	if _foot_test:
		_foot_test_tick(t, p)
	if _board_walk and p.phase == "foot" and not m.embark.busy():
		# (tests) Walk to the lift's foot, then G.
		var lf: Vector3 = m.embark.lift_foot()
		var to := Vector3(lf.x - p.pos.x, 0, lf.z - p.pos.z)
		if to.length() < 5.0:
			_board_walk = false
			LogBatch.out("DEBUG SCENE: at the lift (%.1f m), G at %.1f s" % [to.length(), t])
			m.embark.press()
		else:
			p.yaw = atan2(-to.x, -to.z)
			p.yaw_target = p.yaw
			p.pos += to.normalized() * PilotMech.FOOT_WALK * dt
			p.pos.y = Terrain.height(p.pos.x, p.pos.z)
			p.stride += PilotMech.FOOT_WALK * dt * 2.0
	if _shed_all and p.latched > 0:
		LogBatch.out("REACH %d on at agl %.1f (hover_alt %.0f) t=%.1f" % [p.latched, p.agl, p.hover_alt, t])
		Game.swarm.shake_off(p.slot, 99)
	if _log_dt > 0.0 and t >= _log_t:
		_log_t = t + _log_dt
		var line := "WEIGHT t=%.1f agl=%.1f vy=%+.1f on=%d load=%d short=%.1f prop=%.1f heat=%.0f%s boost=%s" % [t, p.agl, p.vel.y,
			p.latched, p.load_level(), p.load_short, p.propellant, p.heat, " OVERHEAT" if p.overheated else "", p.boosting]
		for w in Game.wing:
			if w is Wingman and w.alive and w.phase == "mech":
				line += "  %s agl=%.1f vy=%+.1f on=%d" % [w.callsign, w.agl, w.vel.y, w.latched]
		print(line)
	if _climb > 0.0 and p.hover and p.alive:
		if m.lasers.margin > _climb_margin:
			p.hover_alt = minf(p.hover_alt + _climb * dt, 1500.0)
		else:
			_climb = 0.0  # at the ceiling: the stick's yours
			LogBatch.out("DEBUG SCENE: at the laser ceiling (margin %.0f m, %.0f m up) at %.1f s" % [m.lasers.margin, p.agl, t])
	_tag.text = "DEBUG SCENE: %s    F9 RESTART    ESC MENU%s" % [String(cfg.get("name", current)), ("" if p.alive else "    (KIA)") + _lineup_hint()]


## The pack waits for the rider's first move. From then on the usual hunt,
## leap and catch rules apply, even if the rider stops again.
func _weev_chase(p: PilotMech, dt: float) -> void:
	if p.scooter == null or not p.alive:
		_weev_hint.text = "RIDE OVER    /    %.1f s    /    F9 RETRY" % maxf(0.0, _chase_time)
		_weev_hint.modulate = Color("ffbc65")
		return
	if _chase_time < 0.0:
		if absf(p.scooter.speed) < 0.01:
			_weev_hint.text = "WEEV CHASE     |     %s  RIDE TO START" % KeyBinds.short("fwd")
			return
		for group in _brought.values():
			for id in group:
				Swarm.set_binert(Game.swarm.creatures[id], false)
		_chase_time = 0.0
	_chase_time += dt
	# A leaping Tank can reach the rider before a closer Soldier.
	var nearest: Dictionary = {}
	var best := 600.0
	var warning := false
	for group in _brought.values():
		for id in group:
			var c: Dictionary = Game.swarm.creatures[id]
			if not Swarm.balive(c):
				continue
			var distance := p.pos.distance_to(Swarm.bpos(c))
			var pounce := distance < 85.0 and Swarm.bkind(c) == "tank" and (Swarm.bfx(c, Swarm.X_WU, "wu") or Swarm.bair(c))
			if (pounce and not warning) or (pounce == warning and distance < best):
				best = distance
				nearest = c
				warning = pounce
	var threat := "ALL CLEAR"
	_weev_hint.modulate = Color.WHITE
	if not nearest.is_empty():
		var offset := (Swarm.bpos(nearest) - p.pos).rotated(Vector3.UP, -p.yaw)
		var sector := roundi(atan2(offset.x, -offset.z) / (PI / 4.0))
		var bearing := ["AHEAD", "FRONT RIGHT", "RIGHT", "REAR RIGHT", "BEHIND", "REAR LEFT", "LEFT", "FRONT LEFT"]
		var kind := "TANK" if Swarm.bkind(nearest) == "tank" else "SOLDIER"
		if warning:
			kind = "TANK LEAP" if Swarm.bair(nearest) else "TANK CROUCH"
		threat = "%s   %s    %d m" % [kind, bearing[posmod(sector, 8)], roundi(best)]
		if warning or best < 24.0:
			_weev_hint.modulate = Color("ff9c61")
	_weev_hint.text = "CHASE    %.1f s      |      %s" % [_chase_time, threat]


## Practice scores clearance over the target's body, even though the rider
## can't be grabbed in midair. The held targets are in course order.
func _jump_practice(p: PilotMech) -> void:
	var s = p.scooter
	_weev_hint.visible = s != null
	if s == null or _holds.is_empty():
		return
	var total := _holds.size()
	if _jump_gate >= total:
		var finish := "COURSE COMPLETE" if _jump_feedback == "CLEAR" else _jump_feedback
		_weev_hint.text = "%s     /     %d OF %d CLEARED     /     F9 RETRY" % [finish, _jump_clears, total]
		return
	var gate: Array = _holds[_jump_gate]
	var kind := String(Swarm.bkind(Game.swarm.creatures[gate[0]]))
	var radius := float(Swarm.KINDS[kind]["r"])
	var height := float(Swarm.KINDS[kind]["h"])
	var delta := (gate[1] as Vector3) - p.pos
	var along := delta.rotated(Vector3.UP, -deg_to_rad(_yaw0))
	var ahead := -along.z
	if absf(ahead) < radius:
		if absf(ahead) < 0.5 and absf(along.x) > radius:
			_jump_miss = "OFF LINE"
		elif _jump_miss == "" and p.agl < height:
			_jump_miss = "JUMP EARLIER" if ahead >= 0.0 else "JUMP LATER"
	elif ahead <= -radius:
		if _jump_miss == "":
			_jump_clears += 1
		_jump_feedback = "CLEAR" if _jump_miss == "" else _jump_miss
		_jump_gate += 1
		_jump_miss = ""
		return
	var cue := "BUILD SPEED" if s.speed < s.CRUISE - 2.0 else "READY"
	var eta := ahead / maxf(s.speed, 1.0)
	_weev_hint.modulate = Color.WHITE
	if s.battery_s <= 0.0:
		cue = "EMPTY   /   F9 RETRY"
	elif _jump_feedback != "" and ahead > maxf(33.0, s.speed * 1.45):
		cue = "%s    /    %d OF %d" % [_jump_feedback, _jump_clears, _jump_gate]
		_weev_hint.modulate = Color("6fffe1") if _jump_feedback == "CLEAR" else Color("ffbc65")
	elif _jump_miss != "":
		cue = _jump_miss
		_weev_hint.modulate = Color("ffbc65")
	elif not p.grounded:
		cue = "ABOVE REACH" if p.agl >= height else "RISING" if p.vel.y > 0.0 else "DESCENDING"
	elif s.charge < s.JUMP_COST:
		cue = "RELEASE BOOST" if p.boosting else "RECHARGING"
	elif s.speed >= s.CRUISE - 2.0 and eta <= s.TIME_TO_PEAK + 0.21 and eta >= s.TIME_TO_PEAK - 0.05:
		cue = "%s   JUMP NOW" % KeyBinds.short("jump")
		_weev_hint.modulate = Color("6fffe1")
	elif eta < s.TIME_TO_PEAK - 0.05:
		cue = "LATE"
	_weev_hint.text = "%02d / %02d     %s    %d m      |      %s" % [_jump_gate + 1, total, "TANK" if kind == "tank" else "SOLDIER", maxi(0, roundi(ahead)), cue]


## The "aim" trigger: turned square on to the group's first live one, the guns on its middle.
func _aim_tick() -> void:
	var p: PilotMech = m.player
	var list: Array = _brought.get(_aim_group, [])
	if _aim_mass(list) and _aim_group >= 0 and _aim_group < Game.swarm.blobs.size():
		list = [_aim_nearest(Game.swarm.blobs[_aim_group]["creatures"], p.pos)]  # (a group left in its mass: its nearest one, where it's drawn)
	for id: int in list:
		if id < 0 or Swarm._cur._alive[id] == 0:
			continue
		var at: Vector3 = _aim_spot(id)
		var eye: Vector3 = p.pos + Vector3(0, lerpf(15.0, 6.5, p.stance), 0)
		if m.weapons.chase_aim():
			eye = m.weapons.aim_from()  # (third person: the aim's ray is the chase camera's: Weapons.aim_from)
		var to := at - eye
		p.yaw = atan2(-to.x, -to.z)
		p.yaw_target = p.yaw
		p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())
		if _watch:
			var fl := Vector3(to.x, 0, to.z).normalized()  # (from you to it)
			var rt := fl.cross(Vector3.UP)
			_watch_eye = at - fl * _watch_off.z - rt * _watch_off.x
			_watch_eye.y = Terrain.height(_watch_eye.x, _watch_eye.z) + _watch_off.y
			_watch_at = at
		return


## The "aim" trigger on a group with nothing brought ("active": false, or every one it brought dead): its mass.
func _aim_mass(list: Array) -> bool:
	for id: int in list:
		if Swarm._cur._alive[id] != 0:
			return false
	return true


## The nearest living one of a formation's list (records: the swarm's own), by its id (-1: none).
func _aim_nearest(list: Array, at: Vector3) -> int:
	var best := -1
	var bd := INF
	for c in list:
		if Swarm._cur._alive[c["id"]] != 0:
			var d: float = (Game.swarm._where_c(c) as Vector3).distance_squared_to(at)
			if d < bd:
				bd = d
				best = c["id"]
	return best


## Where the reticle goes on it: its middle where it's drawn (one still in its formation's mass: its place there, on the ground).
func _aim_spot(id: int) -> Vector3:
	var c: Dictionary = Game.swarm.creatures[id]  # (its "lift", and the swarm's _where_c: the record's still)
	var w: Vector3 = Game.swarm._where_c(c)
	if Swarm._cur._det[id] == 0:
		w.y = Terrain.height(w.x, w.z)
	return w + Vector3(0, float(Swarm.KINDS[KIND_OF[Swarm._cur._ki[id]]]["h"]) * 0.5 + float(Swarm.blift_or(c, 0.0)), 0)


func _foot_test_tick(t: float, p: PilotMech) -> void:
	var st := _ft_stage
	# Someone else on foot alongside (stages 1-2: walking, then running, 25 m off), then off past
	# PilotFigure.STEP_HEAR_M (stage 3: no more of their steps), gone at stage 4.
	if _ft_stage in [1, 2, 3]:
		if _ft_other == null:
			_ft_other = PilotFigure.make({})
			_ft_other.footsteps = true
			m.world_root.add_child(_ft_other)
			_ft_other_at = p.pos + p.flat_right() * 25.0
		var spd := PilotMech.FOOT_RUN if _ft_stage == 2 else PilotMech.FOOT_WALK
		if _ft_stage == 3 and _ft_other_at.distance_to(p.pos) < PilotFigure.STEP_HEAR_M + 20.0:
			_ft_other_at += p.flat_right() * 40.0  # (off out of earshot)
		_ft_other_at += p.flat_forward() * spd * get_physics_process_delta_time()
		_ft_other_at.y = Terrain.height(_ft_other_at.x, _ft_other_at.z)
		_ft_other.position = _ft_other_at
	elif _ft_other != null:
		_ft_other.queue_free()
		_ft_other = null
	match _ft_stage:
		0:  # on foot from the start: walk away from the TSF
			if t >= 1.0 and p.phase == "foot":
				p.auto["w"] = 1.0
				p.auto["boost"] = false
				_ft_stage = 1
		1:
			if t >= 4.5:  # run
				p.auto["boost"] = true
				_ft_stage = 2
		2:
			if t >= 8.0:  # stop, then walk back to the lift and board
				p.auto.erase("w")
				p.auto.erase("boost")
				_board_walk = true
				_ft_stage = 3
		3:
			if p.phase == "mech" and not m.embark.busy():  # aboard: walk the TSF
				p.auto["w"] = 1.0
				_ft_t = t
				_ft_stage = 4
		4:
			if t >= _ft_t + 4.0:  # stop the machine
				p.auto["w"] = 0.0
				_ft_t = t
				_ft_stage = 5
		5:
			if t >= _ft_t + 4.0:  # standing still: get out again
				p.auto.erase("w")
				m.embark.press()
				_ft_stage = 6
		6:
			if p.phase == "foot" and not m.embark.busy():  # out: walk off, the TSF left standing
				p.auto["w"] = 1.0
				_ft_t = t
				_ft_stage = 7
		7:
			if t >= _ft_t + 3.0:
				p.auto.erase("w")
				_ft_t = t
				_ft_stage = 8
		8:
			if t >= _ft_t + 3.0:
				LogBatch.out("FOOTTEST done")
				_foot_test = false
	if _ft_stage != st:
		LogBatch.out("FOOTTEST stage %d at %.1f s (phase %s, at %s, ground %s)" % [_ft_stage, t, p.phase, p.pos.round(), Terrain.ground_kind(p.pos.x, p.pos.z)])


## Tests (--debug-keys=): presses the next key once its time comes (F9, ESC, K, R, ], Z; G and BOARD
## on foot); true when it was G / BOARD (this tick's done).
func _keys_tick(t: float) -> bool:
	if _test_keys == null:
		_test_keys = []
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--debug-keys="):
				_test_keys.append_array(a.substr(13).split(","))
	if not _test_keys.is_empty() and not _leaving and t >= float(String(_test_keys[0]).get_slice("@", 1)):
		var k := String(_test_keys.pop_front()).get_slice("@", 0)
		if k == "G" or k == "BOARD":
			LogBatch.out("DEBUG SCENE test key %s at %.1f s" % [k, t])
			if k == "G":
				m.g_key()  # (as the key: a self-destruct counting takes it as the abort)
			else:
				_board_walk = true
			return true
		var ev := InputEventKey.new()
		ev.keycode = {"F9": KEY_F9, "K": KEY_K, "R": KEY_R, "]": KEY_BRACKETRIGHT, "Z": KEY_Z}.get(k, KEY_ESCAPE)
		ev.physical_keycode = ev.keycode
		ev.pressed = true
		LogBatch.out("DEBUG SCENE test key %s at %.1f s" % [k, t])
		Input.parse_input_event(ev)
	return false


## "tide" (a "beta" group with "roll"): an endless stream (the FPS / PERFORMANCE scenes). Every TIDE_CHECK s the
## rolled formation is looked at: once its mass has rolled TIDE_PAST m on past where you started, or under
## TIDE_LEFT of it is still in the mass (the rest dead, or broken off and hunting), it's recycled
## (Swarm.story_revive: the dead and the stragglers back into the mass, whole, bar any fighting within 350 m of
## you; never grown, so memory stays what the scene made) and put back where it began, to roll in again.
const TIDE_CHECK := 2.0
const TIDE_PAST := 700.0
const TIDE_LEFT := 0.3
var _tide_home := {}  # group index -> [its formation's first spot, the next check (mission t)]


func _tide(e: Array, b: Dictionary, t: float) -> void:
	var gi: int = e[1]
	if not _tide_home.has(gi):
		_tide_home[gi] = [b["pos"], t + TIDE_CHECK + fposmod(gi * 0.37, 1.0)]  # (staggered: one group's count a tick)
		return
	var h: Array = _tide_home[gi]
	if t < float(h[1]):
		return
	h[1] = t + TIDE_CHECK
	var back: Vector3 = b.get("column", Vector3(0, 0, -1))
	var past := ((b["pos"] as Vector3) - (_anch["me"] as Vector3)).dot(-back)
	var n := 0
	var left := 0
	for c in b["creatures"]:
		n += 1
		if Swarm._cur._alive[c["id"]] != 0 and Swarm._cur._det[c["id"]] == 0:
			left += 1
	if past < TIDE_PAST and left > n * TIDE_LEFT:
		return
	var got: int = Game.swarm.story_revive(b, m.player.pos, 350.0)
	Game.swarm.move_formation(b, h[0])
	_tides += 1
	if not cfg.has("bench"):  # (a print mid-benchmark is a hitch of its own)
		LogBatch.out("DEBUG SCENE tide: group %d back in at its start (%d revived; %d of %d were still in the mass)" % [gi, got, left, n])


var _tides := 0


## "waves" (the Developer 2026-11-15, horde_1500_dustbowl_a10: "just spawn in new waves periodically without removing old
## ones ... e.g. if its down to 1000, spawn a 400 wave, if its 1200, spawn a 200 wave"). The "beta" groups with
## "reserve": true are the pool: laid out far off ("at"), each stowed at the start (Swarm.story_stow: dead, quietly,
## no kill counted). Every "every" s the swarm's living are counted; "min" or more short of "to", a wave of the
## shortfall: split by "mix" over the kinds, each kind's share brought back (Swarm.story_revive_n, only reserve bodies
## past "far" m off, or buried) into one of its reserve groups whose mass is empty (none of it alive in it: an old
## wave is never moved), first put down "ahead" m out (random in the range) and up to "side" m to either side, the
## kinds side by side; it rolls in from there ("roll"). Nothing on the field is moved or taken away. A spent reserve
## is spent: the waves end.
var _wave_next := 0.0
const CHARGE_EVERY := 0.5
var _charge_t := {}  # group index -> its next "charge" look (mission t)
var _stowed := false
var waves_n := 0


func _waves(t: float) -> void:
	var w: Dictionary = cfg["waves"]
	var sw: Swarm = Game.swarm
	if not _stowed:
		_stowed = true
		var st := 0
		for e in _groups:
			if bool(e[0].get("reserve", false)) and e[1] < sw.blobs.size():
				st += sw.story_stow(sw.blobs[e[1]])
		_wave_next = t + float(w.get("every", 10.0))
		LogBatch.out("DEBUG SCENE waves: %d stowed in reserve" % st)
		return
	if t < _wave_next:
		return
	_wave_next = t + float(w.get("every", 10.0))
	var alive := 0
	for b: Dictionary in sw.blobs:
		for c in b["creatures"]:
			if Swarm._cur._alive[c["id"]] != 0:
				alive += 1
	var want: int = int(w.get("to", 1400)) - alive
	if want < int(w.get("min", 100)):
		return
	var me: Vector3 = _anch["me"]
	var ah: Array = w.get("ahead", [2800, 3400])
	var side := float(w.get("side", 600.0))
	var ahead := randf_range(float(ah[0]), float(ah[1]))
	var lat := randf_range(-side, side)
	var mix: Dictionary = w.get("mix", {"tank": 1.0})
	var tot := 0.0
	for k in mix:
		tot += float(mix[k])
	var got := 0
	var slot := 0
	for k in mix:
		var nk := roundi(want * float(mix[k]) / tot)
		for e in _groups:
			if nk <= 0:
				break
			if not bool(e[0].get("reserve", false)) or String(e[0]["kind"]) != String(k) or e[1] >= sw.blobs.size():
				continue
			var b: Dictionary = sw.blobs[e[1]]
			var busy := false
			for c in b["creatures"]:
				if Swarm._cur._alive[c["id"]] != 0 and Swarm._cur._det[c["id"]] == 0:
					busy = true
					break
			if busy:
				continue
			sw.move_formation(b, _rel(me, _yaw0, [lat + (slot - 1.5) * 140.0, ahead + 60.0 * (slot % 2)]))
			var r: int = sw.story_revive_n(b, nk, me, float(w.get("far", 5000.0)))
			nk -= r
			got += r
		slot += 1
	waves_n += 1
	LogBatch.out("DEBUG SCENE waves: %d alive, wave %d of %d (%d wanted) %.0f m out" % [alive, waves_n, got, want, ahead])


## A "beta" group's creatures: broken off the mass where they stand (or laid out), turned and
## set on their prey.
func _bring(g: Dictionary, bi: int) -> void:
	var sw: Swarm = Game.swarm
	if bi >= sw.blobs.size() or not bool(g.get("active", true)) or (String(g["kind"]) == "laser" and not bool(g.get("bring", false))):
		if bool(g.get("corpse", false)):
			_kill_group(bi)
		# (the live Laser-class is never killed by the key: the last one down calls the sortie's bombers in)
		return
	if not sw.authority:
		return  # (a client in the same scene draws the host's from its snapshots)
	var prey = _who(g.get("prey", "me")) if g.has("prey") else null
	var look_at: Node = _who(g["face"]) if g.has("face") and String(g["face"]) != "away" else (prey if prey != null else m.player)
	var away := String(g.get("face", "")) == "away"
	var yaw_deg := _yaw0
	var anchor := _rel(_anch.get(String(g.get("near", "me")), _anch["me"]), yaw_deg, g.get("at", [0, 100]))
	var step: Array = g.get("step", [0, 20])
	var layout := String(g.get("layout", "scatter"))
	var list: Array = sw.blobs[bi]["creatures"]
	var n := 0
	# (not one an earlier group of its kind already laid out: two groups of a kind stole each other's, 2026-10-25;
	# only the other groups' ids, so a big group's own bringing stays as cheap as it was)
	var placed: Array = []
	var gk: int = Swarm.KIND_I.get(String(g["kind"]), -1)
	for obi in _brought:
		for oid: int in _brought[obi]:
			if Swarm._cur._ki[oid] == gk:
				placed.append(oid)
	for i in list.size():
		var c: Dictionary = list[i]
		if Swarm._cur._alive[c["id"]] == 0:
			continue
		var spot: Vector3 = Swarm._cur._pos[c["id"]]
		if layout == "line":
			spot = _rel(anchor, yaw_deg, [float(step[0]) * i, float(step[1]) * i])
		elif layout == "ring":
			var a := TAU * i / list.size()
			spot = anchor + Vector3(cos(a), 0, sin(a)) * float(g.get("spread", 20.0))
		var face := Vector3.ZERO
		if look_at != null:
			face = Vector3(look_at.pos.x - spot.x, 0, look_at.pos.z - spot.z)
		if away:
			face = Vector3(spot.x - m.player.pos.x, 0, spot.z - m.player.pos.z)
		var got: Dictionary = sw.story_bring(KIND_OF[Swarm._cur._ki[c["id"]]], Swarm._cur._pos[c["id"]], face, placed)  # (itself: it's on the spot)
		if got.is_empty():
			continue
		var gid: int = got["id"]
		if spot != Swarm._cur._pos[gid]:
			Swarm._cur._pos[gid] = Vector3(spot.x, Terrain.height(spot.x, spot.z), spot.z)
			sw._place(got)
		if prey != null:
			sw.story_prey(got, prey)
		if g.has("hp"):
			Swarm._cur._hp[gid] = float(g["hp"])
		if bool(g.get("inert", false)) or (current == "weev_chase" and _chase_time < 0.0):
			sw.debug_inert(got)
			if bool(g.get("idle", false)):
				sw._anim_set(got, 4)  # (standing about, not its run cycle in place: an inert one keeps the level it's given)
		if not _brought.has(bi):
			_brought[bi] = []
		_brought[bi].append(gid)
		if bool(g.get("hold", false)):
			_holds.append([gid, Swarm._cur._pos[gid], Swarm._cur._yaw[gid]])
		if bool(g.get("corpse", false)):
			sw.hit(got, 99999.0, m.player.pos)
		elif bool(cfg.get("lineup", false)):
			sw.debug_inert(got)
			_lineup_live.append(gid)
		n += 1
	LogBatch.out("DEBUG SCENE: %d %s brought in (group %d)" % [n, g["kind"], bi])


func _civ_place(ci: int, at: Vector3) -> void:
	var cv: Dictionary = cfg["civilians"][ci]
	if _civ == null:
		_civ = EvacCrowd.new()
		m.world_root.add_child(_civ)
	_civ_h[ci] = _civ.clump_new(Vector3(at.x, Terrain.height(at.x, at.z), at.z), int(cv.get("n", 1)), int(cv.get("seed", 3)), 0.0, float(cv.get("spread", 1.2)))


func _fire(e: Dictionary) -> void:
	var who = _who(e.get("who", "me"))
	var what := String(e.get("do", ""))
	if int(e.get("n", 0)) == 0 or not cfg.has("bench"):  # (a repeat mid-benchmark: no print, a hitch of its own)
		LogBatch.out("DEBUG SCENE trigger %.1f s: %s %s" % [m.mission_t, what, e.get("who", e.get("group", ""))])
	match what:
		"chase_side":  # (the chase camera from the left side, as F3's SIDE view)
			if not m.chase:
				m._toggle_chase()
			m._chase_side = true
		"eat":
			# THE FEEDING (BetaFeed, as REFUGEE has it): the nearest Soldier- or Tank-class of a "beta" group ("group") grabs one
			# person of a "civilians" clump ("civ": its index), lifts them and eats them over three chomps.
			var ci := int(e.get("civ", 0))
			var gi := int(e.get("group", 0))
			if _civ != null and _civ_h.has(ci) and gi < Game.swarm.blobs.size():
				var at: Vector3 = _civ.clumps[_civ_h[ci]]["pos"]
				var best: Dictionary = {}
				for c in Game.swarm.blobs[gi]["creatures"]:
					if Swarm._cur._alive[c["id"]] != 0 and Swarm._cur._ki[c["id"]] in [Swarm.K_WARRIOR, Swarm.K_TANK] and (best.is_empty() or Swarm._cur._pos[c["id"]].distance_to(at) < Swarm._cur._pos[best["id"]].distance_to(at)):
						best = c
				var fig := _civ.take(at, 4.0) if not best.is_empty() else -1
				if fig >= 0 and not BetaFeed.start(best, _civ, fig):
					_civ.release(fig)
		"down":
			if who:
				who.knock_down("DEBUG")
				if bool(e.get("no_panic", false)) and who is Wingman:
					who._decide_t = -1.0  # (no self-destruct or ejecting: it stays down for what comes)
					who.stay_down = true  # (nor up again when it's clear: Wingman._clear_up)
		"breach":
			# How much of the hatch the downed machine has left (LastResort.BREACH_TIME: the full one), the
			# chest armour taken to its floor first (the hatch stage).
			# The breach itself is the ordinary one (last_resort.gd _breached / wingman.gd
			# _update_downed): they start the drag-out and its inset (BreachScene.begin), nothing else to call.
			var s := float(e.get("s", 10.0))
			if who != null and float(who.parts["torso"]) > LastResort.torso_floor():
				who.parts["torso"] = LastResort.torso_floor()
			if who == m.player:
				m.last_resort.breach = s
				m.last_resort.test_rate = 1.0  # (a test: the hatch at a steady second a second)
			elif who is Wingman:
				who._breach = s
				who.test_rate = 1.0
		"latch":
			if who:
				LogBatch.out("DEBUG SCENE: %d latched on%s" % [Game.swarm.test_latch(who, int(e.get("n", 4)), String(e.get("part", ""))), (" (" + String(e["part"]) + ")") if e.has("part") else ""])
		"bash":
			if m.shield != null:
				m.shield.bash()  # (tests: MMB with the Type-92, THE BASH: ShieldBlock)
		"leap":
			if who:
				LogBatch.out("DEBUG SCENE: %d leapt" % Game.swarm.test_leap(who, int(e.get("n", 4))))
		"pin":
			if who and Game.swarm.test_latch(who, int(e.get("n", 6))) > 0:
				who.pin()
		"support_carry":  # tests: THE SUPPORT CARRY asked for by the player, or "who" (SupportCarry.ask), home "home": [right, ahead] m off where the scene starts
			if e.has("home"):
				SupportCarry.reset(m)
				SupportCarry.test_goal = _rel(_anch["me"], _yaw0, e["home"])
			LogBatch.out("SCENE support carry: %s" % str(SupportCarry.ask(m, int(who.slot) if who else Net.my_slot)))
		"support_carry_fuel":  # tests: the player's tanks at "v" %
			m.player.propellant = float(e.get("v", 0.0))
		"support_carry_glb":  # tests: the machines as they're posed now, to a .glb at $CARRY_GLB/<name>.glb (tools/blender/carry_look.py renders it)
			load("res://tools/support_carry/carry_glb.gd").write(m, String(e.get("name", "carry")))
		"support_carry_do":  # tests: "what" done to "who" / to you round a carry (SupportCarry.test_do)
			SupportCarry.test_do(m, who, e)
		"support_carry_go":  # tests: I while it's on
			LogBatch.out("SCENE support carry let go: %s" % SupportCarry.press(m))
		"support_carry_log":  # tests: where everyone is
			LogBatch.out("SCENE support carry: %s" % SupportCarry.state_line(m))
		"support_carry_shot":  # tests: a picture of it from "from": [right, up, back] m off the carried machine, looking at "look" (the same)
			_carry_shot(e)
		"break":
			if who:
				who.break_part(String(e.get("part", "l_jump")))
		"kill_group":
			# (an allied group destroyed: {"group": its name})
			Game.allies.kill_group(String(e.get("group", "")))
		"pod_grab":
			# (THE POD CARRY's pose, forced: `who` is put beside the landed pod of "pod" and takes it, home far off so it holds it;
			# "input": true, the player's own held grab through HandGrab instead of a forced one; "hold_i": true, put beside it
			# with both rifles in hand and I held: THE POD PICKUP, PodPickup; "place": true, only put beside it; "own_home": true,
			# its own home kept, the mission's (the carry home tested: PodCarry._home_for))
			var ow = _who(e.get("pod", ""))
			if who != null and ow != null and PodCarry.grabbable(ow):
				var hh: int = int(e.get("hand", 0)) if who == m.player else who._carry_hand()
				var sb := Basis(Vector3.UP, float(who.yaw))
				who.pos = (ow.pos as Vector3) - sb * PodCarry.HAND_AT
				who.pos.y = Terrain.height(who.pos.x, who.pos.z)
				who.agl = 0.0
				who.vel = Vector3.ZERO
				if who == m.player and not bool(e.get("hold_i", false)) and not bool(e.get("place", false)):
					m.player_model.holster_hand(hh, true, false)
				if not bool(e.get("own_home", false)):
					PodCarry.home[who.get_instance_id()] = who.pos + Vector3(9000.0, 0.0, 0.0)
				if who == m.player and bool(e.get("place", false)):
					LogBatch.out("DEBUG SCENE pod_grab: put beside the pod, nothing pressed")
				elif who == m.player and bool(e.get("hold_i", false)):
					PodPickup.test_hold = true
					LogBatch.out("DEBUG SCENE pod_grab: I held beside the pod, both rifles in hand")
				elif who == m.player and bool(e.get("input", false)):
					m.player.auto["grab" if hh == 0 else "grab_r"] = true  # ("input": the player's own held grab, HandGrab's, not forced)
					LogBatch.out("DEBUG SCENE pod_grab: the player's own grab, %s hand" % ["left", "right"][hh])
				else:
					LogBatch.out("DEBUG SCENE pod_grab: %s" % PodCarry.grab(who, ow, hh))
		"hold_i":
			# (tests: I held where you are, as if pressed: THE POD PICKUP's pickup or, a pod in hand, its set-down)
			PodPickup.test_hold = true
		"pod_gap":
			# (tests: how far the pod is from the carrying palm, and what's left in that hand)
			var cc = _who(e.get("who", "me"))
			for k in PodCarry.held:
				var pw = PodCarry.pilot(int(k))
				var hd: int = int(PodCarry.held[k][1])
				if pw != null and cc != null:
					var cm = PodCarry.model_of(cc)
					LogBatch.out("POD POSE arm weight %.2f, gun dropped %s" % [cm.arm_ovr_w[hd], cm.gun_dropped[hd]])
					var px: Transform3D = cm.carry_xform(hd).affine_inverse()
					var near := INF
					var near_at := ""
					var buried := 0
					var hand_y := [99.0, -99.0]
					for nd in cm.find_children("*", "MeshInstance3D", true, false):
						var mi := nd as MeshInstance3D
						if mi.mesh == null or not mi.is_visible_in_tree():
							continue
						var own: bool = cm.forearms[hd].is_ancestor_of(mi)
						var arrs := []
						for sf in mi.mesh.get_surface_count():
							arrs.append(mi.mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX])
						for a0 in arrs:
							for v0 in a0:
								var v: Vector3 = px * (mi.global_transform * v0)
								var d := Vector3(maxf(absf(v.x) - 0.8, 0.0), maxf(maxf(-0.75 - v.y, v.y - 0.75), 0.0), maxf(absf(v.z) - 1.1, 0.0)).length()
								if own:
									if d <= 0.0:
										buried += 1  # (the hand or forearm inside the shell)
									elif absf(v.x) < 0.4 and v.z > -0.75 and v.z < 0.15 and v.y > -1.05:
										buried += 1  # (in the keel)
									if absf(v.x) < 0.6 and absf(v.z) < 1.0:
										hand_y = [minf(hand_y[0], v.y), maxf(hand_y[1], v.y)]
								elif d < near:
									near = d
									near_at = str(mi.get_parent().name)
					LogBatch.out("POD POSE nearest other part of the machine to the shell %.2f m (%s); carrying hand/forearm verts in the shell or keel %d; its highest under the pod y %.2f (the floor -0.75, the keel to -1.31)" % [near, near_at, buried, hand_y[1]])
					if cc is Wingman:
						LogBatch.out("POD POSE ammo %s, spare mags %s, ammo_frac %.2f, dry %s" % [cc.ammo["rifle"], cc.spare_mags, cc.ammo_frac(), cc.dry()])
		"home":
			# (GOING HOME: where a wingmate pulls out to; "at" from the start, as the scene's spots)
			if who is Wingman:
				who._home_pt = _rel(_anchors.get("me", Vector3.ZERO), _yaw0, e.get("at", [0, -1500]))
			elif who == m.player:
				PodCarry.home[who.get_instance_id()] = who.pos  # (tests: a pod in your hand is set down here, now)
		"fort_fire":
			# (tests: rounds from you at each Fort-class ("fort": its index, else all) through weapons.gd's own trace,
			# FortClass.trace_all: "aim" "knee" (the "legs", LEG_NAMES indices) or "body"; "splash": true a burst there
			# instead (Swarm.splash_hit, r "r" m); "dmg" each)
			var from: Vector3 = m.player.pos + FortClass.TORSO
			for f in FortClass.all.duplicate():
				if not is_instance_valid(f) or (e.has("fort") and f.net_id != int(e["fort"])):
					continue
				var aims: Array = [f.body_at()] if String(e.get("aim", "knee")) == "body" else (e.get("legs", [0, 1, 2]) as Array).map(func(li): return f.knee_at(int(li)))
				for at in aims:
					if bool(e.get("splash", false)):
						Game.swarm.splash_hit(at, float(e.get("r", 15.0)), float(e.get("dmg", 200.0)))
						LogBatch.out("DEBUG SCENE: fort_fire a burst at #%d (%.0f, %.0f, %.0f)" % [f.net_id, at.x, at.y, at.z])
						continue
					var hit := FortClass.trace_all(from, at + (at - from).normalized() * 30.0)
					if hit.is_empty():
						LogBatch.out("DEBUG SCENE: fort_fire at #%d: nothing hit" % f.net_id)
						continue
					(hit[2] as FortClass).hit(hit[0], float(e.get("dmg", 200.0)), hit[1], (at - from).normalized())
					LogBatch.out("DEBUG SCENE: fort_fire at #%d hit #%d %s (body %.0f)" % [f.net_id, (hit[2] as FortClass).net_id, str(hit[0]), (hit[2] as FortClass).body_hp])
		"fort":
			# tests: a Fort-class brought in now, awake, at world "xz": [x, z] (a story scene: it has no start frame) or "at":
			# [right, ahead] of the start, facing "face": [x, z] (default: you). Its net id after the highest so far.
			var fat: Vector3 = Vector3(float(e["xz"][0]), 0.0, float(e["xz"][1])) if e.has("xz") else _rel(_anch["me"], _yaw0, e.get("at", [0, 260]))
			fat.y = Terrain.height(fat.x, fat.z)
			var ff: Vector3 = Vector3(float(e["face"][0]), 0.0, float(e["face"][1])) if e.has("face") else m.player.pos
			var fid := -1
			for f in FortClass.all:
				if is_instance_valid(f):
					fid = maxi(fid, f.net_id)
			var fort := XinbaMake.fort(m, fat, atan2(-(ff.x - fat.x), -(ff.z - fat.z)))
			fort.net_id = fid + 1
			m.world_root.add_child(fort)
			LogBatch.out("DEBUG SCENE: a Fort-class #%d at (%.0f, %.0f)" % [fort.net_id, fat.x, fat.z])
		"look":
			var lp: PilotMech = m.player
			lp.yaw = atan2(-(float(e["xz"][0]) - lp.pos.x), -(float(e["xz"][1]) - lp.pos.z))
			lp.yaw_target = lp.yaw
		"kill":
			var gi := int(e.get("group", 0))
			if gi < Game.swarm.blobs.size():
				var list: Array = Game.swarm.blobs[gi]["creatures"]
				var k := int(ceil(list.size() * float(e.get("share", 1.0))))
				Game.swarm.hit_sword = bool(e.get("sword", false))  # (the sword's corpses: Swarm.CAUSE_SWORD)
				for c in list.slice(0, k):
					Game.swarm.hit(c, float(e.get("dmg", 99999.0)), m.player.pos)
				Game.swarm.hit_sword = false
		"prey":
			# As KillPressure's charge (the Developer 2026-11-02 #5): the n Destroyer-class of a "beta" group (by index)
			# nearest you broken out of its mass and sent at who; with "release": true, let go again (no prey).
			var gi := int(e.get("group", 0))
			if gi < Game.swarm.blobs.size():
				var sw: Swarm = Game.swarm
				if bool(e.get("release", false)):
					for pid: int in _preyed:
						sw.story_prey(sw.creatures[pid], null)
					LogBatch.out("DEBUG SCENE: %d let go at %.1f s" % [_preyed.size(), m.mission_t])
				elif who != null:
					var ds: Array = (sw.blobs[gi]["creatures"] as Array).filter(func(c): return Swarm._cur._alive[c["id"]] != 0 and Swarm._cur._ki[c["id"]] == Swarm.K_DESTROYER)
					ds.sort_custom(func(a, b): return Swarm._cur._pos[a["id"]].distance_to(who.pos) < Swarm._cur._pos[b["id"]].distance_to(who.pos))
					for c in ds.slice(0, int(e.get("n", 3))):
						var cc: Dictionary = sw.story_bring("destroyer", Swarm._cur._pos[c["id"]], Vector3.ZERO) if Swarm._cur._det[c["id"]] == 0 else c
						sw.story_prey(cc, who)
						if not cc.is_empty():
							_preyed.append(int(cc["id"]))
					LogBatch.out("DEBUG SCENE: %d Destroyer-class sent at %s at %.1f s" % [_preyed.size(), who.name, m.mission_t])
		"preylog":
			# (tests: where the "prey" trigger's Destroyer-class are: distance to you, speed, state)
			var line := "PREYLOG %.1f s:" % m.mission_t
			var who_log: Array = _preyed
			if e.has("group") and int(e["group"]) < Game.swarm.blobs.size():
				who_log = (Game.swarm.blobs[int(e["group"])]["creatures"] as Array).filter(func(c): return Swarm._cur._ki[c["id"]] == Swarm.K_DESTROYER).map(func(c): return int(c["id"]))  # (a whole group's Destroyer-class)
			for pid: int in who_log:
				var sw: Swarm = Game.swarm
				var c: Dictionary = sw.creatures[pid]  # (its "prey" key, the swarm's own lists: the record's still)
				line += "  #%d %s d %.0f m at (%.0f, %.0f)%s%s%s" % [int(c["id"]), "alive" if Swarm._cur._alive[c["id"]] != 0 else "dead", Swarm._cur._pos[c["id"]].distance_to(m.player.pos),
					Swarm._cur._pos[c["id"]].x, Swarm._cur._pos[c["id"]].z, " prey" if c.has("prey") else "", " active" if sw._active.has(c) else "", " dormant" if sw._dormant.has(c) else ""]
			print(line)
		"chase":
			m._toggle_chase()  # (F3's first press: cockpit to the rear chase view)
		"cutunits":
			m.player.cut_units()  # (C C in the air: the dead drop, landing as hard as the fall)
		"impaled":
			m.last_resort.impaled("FORT-CLASS")  # (a Fort-class's stinger through the screen: the cockpit's impale death)
		"lasered":
			m.last_resort.lasered()  # (a Laser-class's beam on your machine, as LaserNet's shot ends: the cockpit's laser death)
		"lase":
			# A real beam on `who` (you or a wingmate) from `from` ([right, ahead, up] m off them, their frame;
			# default far ahead and below), as LaserNet's shot: the beam, then LaserKill's burn-through and outcome.
			if who != null and m.lasers != null:
				var fo: Array = e.get("from", [0.0, 900.0, -60.0])
				var yw := float(who.yaw)
				var src: Vector3 = who.pos + Basis(Vector3.UP, yw) * Vector3(float(fo[0]), float(fo[2]), -float(fo[1]))
				var heavy := bool(e.get("heavy", false))
				var tgt: Vector3 = who.pos + Vector3(0, 5, 0)
				m.lasers.beam(src, tgt, who if who is Wingman else null, true, 2.2 if heavy else 1.0, HeavyLaser.BEAM_TINT if heavy else Color(0, 0, 0, 0))
				var tw := create_tween()
				tw.tween_interval(LaserNet.BEAM_TIME)
				if who == m.player:
					tw.tween_callback(m.last_resort.lasered.bind(src, heavy))
				elif who is Wingman:
					tw.tween_callback(who.lasered.bind(src, heavy))
		"say":
			m.radio.event(String(e.get("id", "")), true, true)
		"alt":
			var p: PilotMech = m.player
			var alt := float(e.get("m", 20.0))
			if bool(e.get("reset", false)):
				Game.swarm.shake_off(p.slot, 99)
				if e.has("at"):
					var to := _rel(_anch["me"], _yaw0, e["at"])
					p.pos = Vector3(to.x, 0.0, to.z)
				elif e.has("xz"):  # (world x, z: a story scene has no start frame of its own; "yaw": deg, the facing)
					p.pos = Vector3(float(e["xz"][0]), 0.0, float(e["xz"][1]))
					if e.has("yaw"):
						p.yaw = deg_to_rad(float(e["yaw"]))
						p.yaw_target = p.yaw
				p.pos.y = Terrain.ground_top(p.pos.x, p.pos.z) + alt
				p.vel = Vector3.ZERO
				p.heat = 0.0
				p.overheated = false
				p.grounded = false
			if not p.hover:
				p.set_hover(true)
			p.hover_alt = alt
		"auto":  # tests: the player's autopilot keys, e.g. {"set": {"d": 1}} (A / D), {"set": {"noe": false}}, {"clear": ["d"]}
			var p: PilotMech = m.player
			for key in e.get("set", {}):
				p.auto[key] = e["set"][key]
			for key in e.get("clear", []):
				p.auto.erase(key)
		"aim":
			_aim_group = int(e.get("group", -1))
		"drain":  # tests: the pylon guns' loaded rounds down to "left" (the F-4's stow-to-reload, Weapons.PYLON_MAG)
			for g: Dictionary in m.weapons.guns["pintles"]:
				g["left"] = mini(int(g["left"]), int(e.get("left", 10)))
			if bool(e.get("arms_safe", false)):  # (the hand guns held SAFE: only the pylon guns fire, for filming)
				m.weapons.safe["arms"] = true
		"wheel":  # tests: the RADIO WHEEL opened (6) and the item with each of "keys" picked in turn, ring by ring (the pod's ring: one key)
			var rw = RadioWheel.live
			if rw != null and is_instance_valid(rw):
				rw.open()
				var picked := []
				for k in e.get("keys", []):
					for i in rw._items.size():
						if int(rw._items[i]["key"]) == int(k):
							picked.append("%s%s" % [String(rw._items[i]["label"]), "" if bool(rw._items[i]["ok"]) else " (not offered)"])
							rw._choose(i)
							break
				LogBatch.out("DEBUG SCENE wheel: %s, picked %s, refusal '%s'" % ["open" if rw.step != 0 else "closed", picked, rw._refusal()])
		"pitch":  # tests: the weapons' elevation, deg (the pylon guns' clipping checks)
			(m.player as PilotMech).aim_pitch = deg_to_rad(float(e.get("deg", 0.0)))
		"wflip":  # trailer v8: a wingman's NOE burn-and-turn (Wingman.tr_flip): round 180, flying backwards s seconds, then back
			if who is Wingman:
				who.tr_flip = float(e.get("s", 2.0))
		"wspin":  # trailer v8: a wingman's Q+E spin (a full 360 on the units) now, dir +1 left / -1 right
			if who is Wingman and who._spin_t < 0.0:
				who._spin_t = 0.0
				who._spin_dir = float(e.get("dir", 1.0))
		"watch":
			_watch = true
			_watch_off = Vector3(float(e.get("side", 18.0)), float(e.get("up", 6.0)), float(e.get("back", 30.0)))
			if not m.chase:
				m._toggle_chase()
		"shot":  # tests: the screen saved now, on the scene's own clock (--shot-at's is the wall's: a slow load threw it): <--shot-dir>/<name>.png
			DirAccess.make_dir_recursive_absolute(_shot_dir)
			var sp := "%s/%s.png" % [_shot_dir, String(e.get("name", "shot_%.1f" % float(e.get("t", 0.0))))]
			_save_shot(sp)
			LogBatch.out("SHOT -> %s" % ProjectSettings.globalize_path(sp))
		"sword":  # tests: 5, the Type-79's draw off its pylon / back onto it (SwordCqb.toggle)
			if m.sword != null:
				m.sword.toggle()
		"rifles":  # tests: H + a click (SwordCqb.toggle_rifles): "mask" 1 left, 2 right - a hand's rifle up onto a pylon, or a pylon's gun down into an empty hand
			if m.sword != null:
				m.sword.toggle_rifles(int(e.get("mask", 2)))
		"shield_rip":  # tests: the player's Type-92 torn away as a Fort-class stinger does it (ShieldBlock.stinger_block's loss)
			if m.shield != null and m.shield.fitted():
				m.shield.melted = true
				m.shield.ripped = m.shield.rip(m.shield.model)
				if m.shield.ripped != null:
					m.shield.ripped.held = false  # (no Fort-class barb to carry it off: it falls)
				m.shield._shield_lost()
				LogBatch.out("SHIELD RIPPED (debug) at %.1f s" % m.mission_t)
		"partlog":  # tests: the player's parts (armour left) and speed now
			var pp: Dictionary = m.player.parts
			LogBatch.out("PARTLOG at %.1f s: legs L %.0f R %.0f, torso %.0f, pintles %.0f / %.0f, %.0f km/h, %s" % [m.mission_t, float(pp["l_leg"]), float(pp["r_leg"]),
				float(pp["torso"]), float(pp.get("l_pintle", 0.0)), float(pp.get("r_pintle", 0.0)), Vector2(m.player.vel.x, m.player.vel.z).length() * 3.6,
				"grounded" if m.player.grounded else "air %.0f m" % m.player.agl])
		"reaver_hit":  # tests: "dmg" on the Reaver now, as rounds in its middle, or its "part" ("whip", "jump_l", "jump_r"; "held": only while it holds you)
			for rv in Reaver.all.duplicate():
				if is_instance_valid(rv) and not rv.dead and (rv.action == "hold" or not bool(e.get("held", false))):
					rv.hit(float(e.get("dmg", 100.0)), rv.centre(), Vector3.UP, true, String(e.get("part", "")))
		"heavy_kill":  # tests: every Heavy Laser-class still up killed now (as if shot)
			for hl in HeavyLaser.all:
				if is_instance_valid(hl) and hl.state != "dead":
					hl._die()
			LogBatch.out("HEAVY KILL (debug) at %.1f s" % m.mission_t)
		"gunlog":  # tests: each hand gun's magazine and spares, each pylon's gun
			var gl := []
			for k in ["arms", "pintles"]:
				for g: Dictionary in m.weapons.guns[k]:
					gl.append("%s %s %d+%d" % [k, g.get("name", "?"), int(g.get("left", 0)), int(g.get("spare", 0))])
			var drawn := []  # (the machine's hand guns drawn: the model's rifle mesh shown, and the seat's; 2026-11-28 #4/#5)
			var pmo: MechModel = m.player_model
			for i in 2:
				var gm: Node3D = MechV3._rifle_mesh(pmo.rifles[i]) if pmo != null and i < pmo.rifles.size() else null
				drawn.append("%s/%s" % [gm != null and gm.is_visible_in_tree(), m.fp_arms != null and not bool(m.fp_arms.holstered[i])])
			LogBatch.out("GUNLOG at %.1f s: %s; shield arm %d melted %s; hand out %s %s; drawn (model/seat) %s" % [m.mission_t, ", ".join(gl), m.weapons.shield_arm, m.weapons.shield_melted, m.weapons.hand_gun_out(0), m.weapons.hand_gun_out(1), " ".join(drawn)])
		"poselog":  # tests: your machine's pose fixes from mods (PoseOffsets): its style, what its hands hold, the fixes in use, the shield's turn
			var pm2: MechModel = m.player_model
			if pm2 != null:
				var sh2: Node3D = pm2.style_state.get("v3_shield")
				LogBatch.out("POSELOG at %.1f s: style %s hands %s fixes %s shield %s basis x %s y %s" % [m.mission_t, pm2.style, PoseOffsets.loadout(pm2),
					PoseOffsets.current(pm2).keys(), "shown" if sh2 != null and sh2.is_visible_in_tree() else "hidden",
					sh2.transform.basis.x.snappedf(0.001) if sh2 != null else "-", sh2.transform.basis.y.snappedf(0.001) if sh2 != null else "-"])
		"guns":
			if e.has("pintles") and bool(e["pintles"]) != m.weapons.use_pintles:
				m.weapons.toggle()
			if e.has("alt") and bool(e["alt"]) != m.weapons.alt_mode:
				m.weapons.toggle_alt()
				m.weapons.refill_alt()  # (a full 120 mm load each time: the review scene shoots it at every kind)
		"shed":
			if who:
				Game.swarm.shake_off(who.slot, int(e.get("n", 99)))
		"zoom":  # tests: the pilot's zoom (Z) pressed "n" times (1 x5, 2 x10, 3 x20)
			for i in int(e.get("n", 1)):
				m.zoom.press()
		"toast":
			m.hud.toast(String(e.get("text", "")), 3.0)
		"weapons":
			WeaponsOrder.apply(String(e.get("order", "free")), bool(e.get("bark", true)))
		"blades":  # (the AI flight to the Type-79 (on) or back to the guns: an order, taken up after its words: MeleeAI)
			MeleeAI.order_blades(bool(e.get("on", true)))
		"hurt":
			if who:
				who.take_damage(String(e.get("part", "torso")), float(e.get("amount", 50.0)), "DEBUG")
		"throw":
			# THROWN (PilotMech.throw_tumble): "push" [x, y, z] m/s, "spin" rad/s, "dur" s
			if who is PilotMech:
				var pu: Array = e.get("push", [8.0, 4.0, 0.0])
				who.throw_tumble(Vector3(float(pu[0]), float(pu[1]), float(pu[2])), float(e.get("spin", 6.0)), float(e.get("dur", 1.4)), "DEBUG")
		"stress":
			if who is Wingman:
				who.stress += float(e.get("amount", 100.0))  # (pushed toward its breaking point: its own crack decides, Wingman._maybe_break)
		"ammo":
			# A wingman's load set (THE WING'S PICTURE tests): "rifle" rounds in each hand's magazine, "mags" spares a hand,
			# "cannon" rounds on each pylon gun, "he" 120 mm slugs a hand (each key optional: left as it is)
			if who is Wingman:
				for i in 2:
					if e.has("rifle"):
						who.ammo["rifle"][i] = int(e["rifle"])
					if e.has("mags"):
						who.spare_mags[i] = int(e["mags"])
					if e.has("cannon"):
						who.ammo["cannon"][i] = int(e["cannon"])
					if e.has("he"):
						who.he[i] = int(e["he"])
		"reverse":
			# Tests (THE TURN BURN): your machine turned about on the spot, its flight path reversed (as if you'd pivoted and
			# braked and boosted back out): the wing's slots now behind it, a reversal wanted
			var rp: PilotMech = m.player
			rp.yaw = wrapf(rp.yaw + PI, -PI, PI)
			rp.yaw_target = rp.yaw
			rp.vel = Vector3(-rp.vel.x, rp.vel.y, -rp.vel.z)
		"wingcap":
			# The AI wing's height cap forced to "m" over the ground, as a low laser ceiling would (Wingman.dza_test_cap;
			# "m": null lets go): the wing kept low, under a Grappler-class's crown
			Wingman.dza_test_cap = NAN if e.get("m") == null else float(e["m"])
		"wingdumb":
			# THE WATCHDOG's counts so far against the scene's limits (tests: WINGDUMBTEST lines): "max": {check: n} each at
			# most n (WingWatch.CHECKS), "min": {check: n} at least n (a scene that proves the check itself fires).
			var ok := true
			for k in (e.get("max", {}) as Dictionary):
				ok = ok and int(WingWatch.counts.get(k, 0)) <= int(e["max"][k])
			for k in (e.get("min", {}) as Dictionary):
				ok = ok and int(WingWatch.counts.get(k, 0)) >= int(e["min"][k])
			if bool(e.get("player_free", false)):
				ok = ok and not m.player.pinned and int(m.player.latched) == 0  # (THE RESCUE: you, shot free)
			if e.has("saved"):
				ok = ok and PodCarry.saved >= int(e["saved"])  # (THE POD CARRY: pods delivered)
			LogBatch.out("WINGDUMBTEST %s %s %s: %s" % [current, String(e.get("tag", "")), "PASS" if ok else "FAIL", WingWatch.summary()])
			LogBatch.out("WINGDUMBTEST %s %s %s" % [current, String(e.get("tag", "")), WingWatch.rescue_summary()])
		"check":
			# A wingman's state now against the scene's expectation (tests: PANICTEST lines; qa_sweep looks for PASS):
			# "panic": the choices it may have taken ([] none), "phase": mech | pod | foot, "alive", "sd": a countdown running.
			if who is Wingman:
				var w: Wingman = who
				var ok := true
				if e.has("panic"):
					ok = ok and (e["panic"] as Array).has(w.panic)
				if e.has("phase"):
					ok = ok and w.phase == String(e["phase"])
				if e.has("alive"):
					ok = ok and w.alive == bool(e["alive"])
				if e.has("sd"):
					ok = ok and (w._sd_t > 0.0) == bool(e["sd"])
				if e.has("dry_up"):
					ok = ok and w.dry_up == bool(e["dry_up"])  # (THE DRY RULE's hold, up over their reach: WingDecide.supply)
				if e.has("dying"):
					ok = ok and (w._end_t >= 0.0) == bool(e["dying"])  # (a death on its way: caught, its scream running)
				LogBatch.out("PANICTEST %s %s %s: panic '%s', dry_up %s, phase %s, alive %s, cause '%s', countdown %.1f, agl %.1f, cornered %s, arms %d/%d" % [current,
					w.callsign, "PASS" if ok else "FAIL", w.panic, w.dry_up, w.phase, w.alive, w.cause, w._sd_t, w.agl, w.cornered(),
					roundi(float(w.parts["l_arm"])), roundi(float(w.parts["r_arm"]))])
		"podgrab":
			# Tests (the pod breach): who's landed pod got at. Nothing unless they're sat in it, landed, and no death's
			# under way (so the scene can list it at several times for a pod whose landing time isn't fixed). Yours: n
			# Tank-class onto the pod (Swarm.test_latch: gnawing at it) and its armour taken to "hull" (default 0: it gives
			# now, then POD_GETIN on they're in: LastResort._pod_siege); a wingmate's: n Tank-class latched on (they're in).
			var lr = m.last_resort
			if who == m.player and m.player.alive and m.player.phase == "pod" and lr._land_t >= 0.0 and lr._death_t < 0.0 and lr._pod_open < 0.0:
				_to_pod(who.pos, int(e.get("n", 2)) + 2)  # (two more round it, not on it)
				var got: int = Game.swarm.test_latch(who, int(e.get("n", 2)))
				lr.pod_hull = minf(lr.pod_hull, float(e.get("hull", 0.0)))
				LogBatch.out("DEBUG SCENE: the pod got at: %d on it, its armour %.0f" % [got, lr.pod_hull])
			elif who is Wingman and who.alive and who.phase == "pod" and who._land_t >= 0.0 and who._end_t < 0.0:
				_to_pod(who.pos, int(e.get("n", 2)) + 2)  # (two more round it, not on it)
				LogBatch.out("DEBUG SCENE: %s's pod got at: %d on it" % [who.callsign, Game.swarm.test_latch(who, int(e.get("n", 2)))])
		"podtrample":
			# Tests (the pod run over): a Destroyer-class's charge over your landed pod, as Swarm._under_foot lands it
			# (main.gd _on_player_hit: 999, "destroyer"): the block caves in from the seat (CockpitDeath.crush, the pod's).
			var lr = m.last_resort
			if who == m.player and m.player.alive and m.player.phase == "pod" and lr._land_t >= 0.0 and lr._death_t < 0.0:
				m._on_player_hit("torso", 999.0, "destroyer")
				LogBatch.out("DEBUG SCENE: a Destroyer-class over the pod: %s, dead in %.1f s" % [lr.crush_kind if lr.crush_kind != "" else "no crush", lr._death_t])
		"podcheck":
			# Tests: the pod breach played as the machine's does (PODBREACH <scene> <who> PASS | FAIL): one death, POD
			# BREACHED; the drag-out on the pod begun (BreachScene.pod_log); yours: torn open from the seat (HatchCam's
			# pod tear), killed once (LastResort); a wingmate's: on your DATALINK inset, the wing's reactions scheduled.
			var pl: Dictionary = BreachScene.pod_log
			var ok := who != null and not bool(who.alive) and String(who.cause) == "POD BREACHED" and int(pl["scenes"]) == 1
			var more := ""
			if who == m.player:
				ok = ok and HatchCam.inst != null and HatchCam.inst.pod_tears == 1 and int(m.last_resort._pod_deaths) == 1 and bool(m.last_resort.pod_scene)
				more = "seat tears %d, deaths %d" % [HatchCam.inst.pod_tears if HatchCam.inst else -1, int(m.last_resort._pod_deaths)]
			elif who != null:
				ok = ok and int(pl["insets"]) == 1 and (not bool(e.get("reacts", true)) or int(pl["reacts"]) == 1)
				more = "insets %d, reactions %d" % [int(pl["insets"]), int(pl["reacts"])]
			LogBatch.out("PODBREACH %s %s %s: alive %s, cause '%s', pod scenes %d, %s" % [current, String(e.get("who", "me")), "PASS" if ok else "FAIL",
				bool(who.alive) if who != null else false, String(who.cause) if who != null else "-", int(pl["scenes"]), more])
		"chaff":
			# Your chaff (Y) fired now, or with "at": [right, ahead] a cloud burst there at once, "up" m over the
			# ground (default your height): the refraction scenes (LaserNet._refract).
			_hull0 = (m.player.parts as Dictionary).duplicate()
			if e.has("at"):
				var to := _rel(_anch["me"], _yaw0, e["at"])
				var y: float = (Terrain.height(to.x, to.z) + float(e["up"])) if e.has("up") else m.player.pos.y
				Game.chaff._cloud(Vector3(to.x, y, to.z))
			else:
				Game.chaff.deploy(m.player)
		"refractcheck":
			# Tests (CHAFFREFRACT lines): at least "min" beams refracted on your chaff, you alive and not a scratch
			# on the hull since the "chaff" trigger.
			var p: PilotMech = m.player
			var hurt := []
			for k in _hull0:
				if float(p.parts.get(k, 0.0)) < float(_hull0[k]) - 0.01:
					hurt.append(k)
			var n: int = Game.lasers.refracts if Game.lasers != null else -1
			var ok := p.alive and hurt.is_empty() and n >= int(e.get("min", 1))
			LogBatch.out("CHAFFREFRACT %s %s: refracted %d (drawn %d), alive %s, hull hurt %s, beams %d" % [current, "PASS" if ok else "FAIL", n,
				Game.lasers.refracts_drawn if Game.lasers != null else -1, p.alive, hurt, Game.lasers.shots_fired if Game.lasers != null else -1])
		"retrocheck":
			# The C C fall's retro-burn (PilotMech.retro_relight, retro_stats) against the scene's expectation (tests:
			# RETROTEST lines): "burns" lit at least, "min_v0" falling at least that fast as it lit (a true dead drop
			# before it), "max_land" touched down no harder, "max_heat" the units no hotter (no boost heat), "min_prop"
			# propellant spent at least (it runs on the units' own thrust).
			var rs: Dictionary = m.player.retro_stats
			var ok := not rs.is_empty() and int(rs.get("n", 0)) >= int(e.get("burns", 1))
			if ok and e.has("min_v0"):
				ok = float(rs["v0"]) >= float(e["min_v0"])
			if ok and e.has("max_land"):
				ok = float(rs["land"]) >= 0.0 and float(rs["land"]) <= float(e["max_land"])
			if ok and e.has("max_heat"):
				ok = float(rs["heat"]) <= float(e["max_heat"])
			if ok and e.has("min_heat"):
				ok = float(rs["heat"]) >= float(e["min_heat"])
			if ok and e.has("min_prop"):
				ok = float(rs["prop"]) >= float(e["min_prop"])
			LogBatch.out("RETROTEST %s %s %s: %s, grounded %s, alive %s" % [current, String(e.get("tag", "")), "PASS" if ok else "FAIL", rs, m.player.grounded, m.player.alive])
		"test_wall":
			# THE LATCH's tests: a hard wall [right, ahead] m off (world axes: the player's turned to face -Z, "turn_deg" off it),
			# "size" [x, height, z]; a plain block to hit, not scenery. "turn_deg" -999: leave the hull.
			var pw: PilotMech = m.player
			var wa: Array = e.get("at", [0, 70])
			var ws: Array = e.get("size", [300, 60, 20])
			if float(e.get("turn_deg", 0.0)) > -900.0:
				pw.yaw = deg_to_rad(float(e.get("turn_deg", 0.0)))
				pw.yaw_target = pw.yaw
			var wc := pw.pos + Vector3(float(wa[0]), 0.0, -float(wa[1]))
			var wg := Terrain.ground_top(wc.x, wc.z)
			var wbox := AABB(Vector3(wc.x - float(ws[0]) * 0.5, wg - 2.0, wc.z - float(ws[2]) * 0.5), Vector3(float(ws[0]), float(ws[1]) + 2.0, float(ws[2])))
			m.props.solids.append(wbox)
			var wmi := MeshInstance3D.new()
			var wbm := BoxMesh.new()
			wbm.size = wbox.size
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color(0.5, 0.5, 0.48)
			wbm.material = wmat
			wmi.mesh = wbm
			wmi.position = wbox.get_center()
			Game.world_root.add_child(wmi)
			_latch_p0 = pw.pos
		"test_cliff":
			# THE LATCH's tests: the nearest terrain steeper than the latch's slope, the player put "stand" m down it, "up" m off
			# the ground, hovering, facing up it.
			var pc: PilotMech = m.player
			var found := false
			var ny_min := 1.0
			var cr := 60.0
			while cr < 6000.0 and not found:
				var an := 0.0
				while an < TAU and not found:
					var cq := pc.pos + Vector3(cos(an), 0.0, sin(an)) * cr
					var cn := Terrain.normal(cq.x, cq.z)
					ny_min = minf(ny_min, cn.y)
					if cn.y < HardDash.LATCH_SLOPE_NY - 0.06 and Terrain.in_bounds(cq.x, cq.z) and Terrain.water_depth(cq.x, cq.z) < 0.5:
						found = true
						var nh := Vector3(cn.x, 0.0, cn.z).normalized()
						var st := cq + nh * float(e.get("stand", 50.0))
						pc.pos = Vector3(st.x, Terrain.ground_top(st.x, st.z) + float(e.get("up", 12.0)), st.z)
						pc.vel = Vector3.ZERO
						pc.yaw = atan2(nh.x, nh.z)
						pc.yaw_target = pc.yaw
						pc.set_hover(true, false)
						pc.hover_alt = pc.pos.y
						pc.grounded = false
						LogBatch.out("LATCH test cliff: normal.y %.2f at %s, %.0f m off" % [cn.y, cq.round(), cr])
					an += 0.2
				cr += 40.0
			if not found:
				LogBatch.out("LATCH test cliff: none on this map (steepest normal.y %.2f)" % ny_min)
		"latchcheck":
			# THE LATCH (PilotMech.wl_log; HDTEST lines): "latches" and "kicks" counted; the last kick's "ang" [min, max] degrees off
			# the normal, "in_max" its dot on the way it came; "over": above the top now; "hover" / "noe" / "grounded": as now;
			# "gap" most metres a sole was off the surface; "x" / "z" [min, max] m from where the test wall was put.
			var pl: PilotMech = m.player
			var nl := 0
			var nk := 0
			var kick := {}
			var gap := 0.0
			for ev: Dictionary in pl.wl_log:
				match String(ev["ev"]):
					"latch":
						nl += 1
					"kick":
						nk += 1
						kick = ev
					"feet":
						gap = maxf(gap, maxf(absf(float(ev["l"])), absf(float(ev["r"]))))
			var okl := nl == int(e.get("latches", 1)) and nk == int(e.get("kicks", 0))
			if e.has("ang"):
				okl = okl and not kick.is_empty() and float(kick["ang"]) >= float(e["ang"][0]) and float(kick["ang"]) <= float(e["ang"][1])
			if e.has("in_max"):
				okl = okl and not kick.is_empty() and float(kick["in"]) <= float(e["in_max"])
			if bool(e.get("over", false)):
				okl = okl and not kick.is_empty() and pl.pos.y > float(kick["top"])
			if e.has("hover"):
				okl = okl and pl.hover == bool(e["hover"])
			if e.has("noe"):
				okl = okl and pl.noe == bool(e["noe"])
			if e.has("grounded"):
				okl = okl and pl.grounded == bool(e["grounded"])
			if e.has("gap"):
				okl = okl and gap <= float(e["gap"])
			var dp := pl.pos - _latch_p0
			if e.has("x"):
				okl = okl and dp.x >= float(e["x"][0]) and dp.x <= float(e["x"][1])
			if e.has("z"):
				okl = okl and dp.z >= float(e["z"][0]) and dp.z <= float(e["z"][1])
			LogBatch.out("HDTEST %s %s %s: latches %d kicks %d, kick %s, soles off the surface at most %.2f m, from the start (%.1f, %+.1f, %.1f), hover %s noe %s grounded %s agl %.1f, refused %d, alive %s" % [current, String(e.get("tag", "latch")), "PASS" if okl else "FAIL", nl, nk, str(kick), gap, dp.x, dp.y, dp.z, pl.hover, pl.noe, pl.grounded, pl.agl, pl.hd_refused, pl.alive])
		"hp":  # tests: every live one of a "beta" group ("group"), in its mass or not, given "hp" health (a target that lasts: HITCHECK's hit rate)
			var gi := int(e.get("group", 0))
			if gi < Game.swarm.blobs.size():
				for c: Dictionary in Game.swarm.blobs[gi]["creatures"]:
					if Swarm._cur._alive[c["id"]] != 0:
						Swarm._cur._hp[c["id"]] = float(e.get("hp", 100.0))
		"revive":  # tests: a "beta" group's dead (and stragglers) back in its mass, whole, as the WaveDirector recycles a spent wave (Swarm.story_revive)
			var gi := int(e.get("group", 0))
			if gi < Game.swarm.blobs.size():
				LogBatch.out("DEBUG SCENE: %d of group %d revived into its mass" % [Game.swarm.story_revive(Game.swarm.blobs[gi]), gi])
		"rejoin":
			# tests: every broken-off one of a "beta" group ("group") back into its formation's mass at its place there, as
			# the swarm's own let-go does it (Swarm._activate_forget / _shield_let_go: out of the grid, _to_mass): the ATTN rejoin
			# that, in BEACHHEAD's long fights, left Tank-class rolling with their mass nobody could hit (the Developer 2026-11-13)
			var sw: Swarm = Game.swarm
			var gi := int(e.get("group", 0))
			var n := 0
			if sw.authority and gi < sw.blobs.size() and not sw.blobs[gi].get("asleep", false):
				for c: Dictionary in sw.blobs[gi]["creatures"]:
					if Swarm._cur._alive[c["id"]] == 0 or Swarm._cur._det[c["id"]] == 0 or Swarm.blatched(c) or c.has("swing"):
						continue
					if sw._fl[int(c["id"])] & Swarm.F_PREY:
						sw.story_prey(c, null)
					sw._active.erase(c)
					sw._dormant.erase(c)
					sw._gdel(int(c["id"]))
					sw._atk[int(c["id"])] = 0
					sw._to_mass(c)
					n += 1
			LogBatch.out("DEBUG SCENE: %d of group %d back in its mass" % [n, gi])
		"hitcheck":
			# tests (the Developer 2026-11-13: "STILL cant target beta moving here"): your rounds fired and how many met
			# a BETA (Game.stats, a round counted once), the scene group's ("group") dead and how many of it are broken off,
			# the swarm's broken-off count against its cap. "min_hits" / "min_kills": PASS at least that many.
			var st: Dictionary = Game.stats.get(m.player.slot, {})
			var gi := int(e.get("group", 0))
			var dead := 0
			var off := 0
			var n := 0
			var np := 0
			if gi < Game.swarm.blobs.size():
				for c in Game.swarm.blobs[gi]["creatures"]:
					n += 1
					if Swarm._cur._alive[c["id"]] == 0:
						dead += 1
					elif Swarm._cur._det[c["id"]] != 0:
						off += 1
					elif Swarm.bch(c).get("np", false):
						np += 1  # (in its mass, in a chunk _activate's scan passes over: it can't break off)
			var ok := float(st.get("hits", 0.0)) >= float(e.get("min_hits", 1)) and dead >= int(e.get("min_kills", 1))
			LogBatch.out("HITCHECK %s %s shots %d hits %d | group %d: %d of %d dead, %d broken off, %d in a chunk passed over | active %d / %d | %s" % [current, String(e.get("tag", "")),
				int(st.get("shots", 0.0)), int(st.get("hits", 0.0)), gi, dead, n, off, np, Game.swarm._active.size(), Swarm.MAX_ACTIVE, "PASS" if ok else "FAIL"])
		"hdcheck":
			# THE HARD DASH (PilotMech hd_log, HardDash) against the scene's expectation (tests: HDTEST lines, qa_sweep looks
			# for PASS): "dashes" finished at least; "dist": {"<way>": [min, max]} metres by way (0 forward, 1 back, 2 left,
			# 3 right); "prop": [min, max] propellant each; "refused": presses swallowed (on cooldown) at least; "shed":
			# clingers thrown off by them all at least; "fewer": fewer clinging now than at the first one's start.
			var p: PilotMech = m.player
			var ok := p.hd_log.size() >= int(e.get("dashes", 1))
			var shed := 0
			var lines := []
			for d: Dictionary in p.hd_log:
				shed += int(d["shed"])
				var k := str(int(d["k"]))
				var good := true
				if e.has("dist") and (e["dist"] as Dictionary).has(k):
					var r: Array = e["dist"][k]
					good = float(d["dist"]) >= float(r[0]) and float(d["dist"]) <= float(r[1])
				if e.has("prop_k") and (e["prop_k"] as Dictionary).has(k):  # (a way's own propellant: the big jump's, NOE's hard burn's)
					good = good and float(d["prop"]) >= float(e["prop_k"][k][0]) and float(d["prop"]) <= float(e["prop_k"][k][1])
				elif e.has("prop"):
					good = good and float(d["prop"]) >= float(e["prop"][0]) and float(d["prop"]) <= float(e["prop"][1])
				# (2026-11-11, the Alt set rework: "apex" [min, max] m the big jump rose; "land_max" m/s down at its touch at most, and
				# planted; "dir": {"<way>": [min, max]} degrees off the hull's heading it went, + right; "v_end": {"<way>": [min, max]}
				# m/s along its way when it ended (NOE's hard burn: near 0); "g_min": {"<way>": g} the kick's G event at least)
				if int(d["k"]) == HardDash.K_JUMP:
					if e.has("apex"):
						good = good and float(d.get("apex", 0.0)) >= float(e["apex"][0]) and float(d.get("apex", 0.0)) <= float(e["apex"][1])
					if e.has("land_max"):
						good = good and bool(d.get("planted", false)) and float(d.get("land_v", 99.0)) >= 0.0 and float(d.get("land_v", 99.0)) <= float(e["land_max"])
				if e.has("dir") and (e["dir"] as Dictionary).has(k):
					good = good and float(d.get("dir_deg", 0.0)) >= float(e["dir"][k][0]) and float(d.get("dir_deg", 0.0)) <= float(e["dir"][k][1])
				if e.has("v_end") and (e["v_end"] as Dictionary).has(k):
					good = good and float(d.get("v_end", 0.0)) >= float(e["v_end"][k][0]) and float(d.get("v_end", 0.0)) <= float(e["v_end"][k][1])
				if e.has("g_min") and (e["g_min"] as Dictionary).has(k):
					good = good and float(d.get("g", 0.0)) >= float(e["g_min"][k])
				if bool(d.get("vert", false)):
					# (the vertical dash, Alt + Space / Alt + C: "min_agl" m over the ground after any of them at least (a down
					# one stops at its floor), "reach_max" s from the press to the new height at most)
					if e.has("min_agl"):
						good = good and float(d["agl"]) >= float(e["min_agl"])
					if e.has("reach_max"):
						good = good and float(d["t_reach"]) >= 0.0 and float(d["t_reach"]) <= float(e["reach_max"])
				if e.has("dv") and (e["dv"] as Dictionary).has(k):
					var rv: Array = e["dv"][k]  # (NOE: the speed the slam left along its way, over the flight's: the retro's cut, the surge's gain)
					good = good and float(d["dv"]) >= float(rv[0]) and float(d["dv"]) <= float(rv[1])
				ok = ok and good
				lines.append("%s%s %.0f m %.2f s top %.0f dv %+.0f prop %.2f heat %.0f shed %d %s" % ["NOE " if bool(d.get("noe", false)) else "", HardDash.NAMES[int(d["k"])],
					float(d["dist"]), float(d["t"]), float(d["vmax"]), float(d.get("dv", 0.0)), float(d["prop"]), float(d["heat"]), int(d["shed"]), "ok" if good else "OUT"])
				if bool(d.get("vert", false)):
					lines[-1] += " (dy %+.1f m, agl %.1f -> %.1f, at the new height %.2f s from the press)" % [float(d["dy"]), float(d["agl0"]), float(d["agl"]), float(d["t_reach"])]
				lines[-1] += " [%.0f deg off the heading, %+.0f m over the ground along its way, left at %.1f m/s along it, G %.0f%s]" % [float(d.get("dir_deg", 0.0)), float(d.get("ground", 0.0)), float(d.get("v_end", 0.0)), float(d.get("g", 0.0)),
					", apex %.1f m, %.1f m/s down at the touch, planted %s" % [float(d.get("apex", 0.0)), float(d.get("land_v", -1.0)), d.get("planted", false)] if int(d["k"]) == HardDash.K_JUMP else ""]
			if e.has("refused"):
				ok = ok and p.hd_refused >= int(e["refused"])
			if e.has("refused_max"):  # (a chain: none swallowed)
				ok = ok and p.hd_refused <= int(e["refused_max"])
			if e.has("chained"):  # (CHAINING: at least this many cut the last one's brake or recovery short)
				ok = ok and p.hd_chained >= int(e["chained"])
			if bool(e.get("overheat", false)):  # (the chain's end: the units overheated by the dashes)
				var hot := false
				for d: Dictionary in p.hd_log:
					hot = hot or float(d["heat"]) >= 99.0
				ok = ok and hot
			var over := ""
			if e.has("over"):  # (NOE Alt + W's overspeed, PilotMech.hd_over: "peak" / "at1" / "at2" / "at3": [min, max] m/s over NOE's top)
				for key: String in (e["over"] as Dictionary):
					var ov := float(p.hd_over.get(key, -999.0))
					ok = ok and ov >= float(e["over"][key][0]) and ov <= float(e["over"][key][1])
				over = ", overspeed %s" % str(p.hd_over)
			if e.has("max_heat"):  # (the units no hotter than this through any of them, and never overheated)
				for d: Dictionary in p.hd_log:
					ok = ok and float(d["heat"]) <= float(e["max_heat"])
				ok = ok and not p.overheated
			if e.has("shed"):
				ok = ok and shed >= int(e["shed"])
			if bool(e.get("fewer", false)) and not p.hd_log.is_empty():
				ok = ok and p.latched < int(p.hd_log[0]["latched0"])
			LogBatch.out("HDTEST %s %s %s: %d dashes (%s), refused %d, chained %d, shed %d, clinging %d, propellant %.1f, heat %.0f overheated %s, alive %s, legs %.2f%s" % [current, String(e.get("tag", "")),
				"PASS" if ok else "FAIL", p.hd_log.size(), "; ".join(lines), p.hd_refused, p.hd_chained, shed, p.latched, p.propellant, p.heat, p.overheated, p.alive, float(p.parts["l_leg"]) / float(PilotMech.PART_MAX["l_leg"]), over])
		"hdaicheck":
			# The AI wing's hard dashes by PILOT CLASS (Wingman.hd_stats; tests: HDAI lines): the good ones (a charge
			# dodged, a breakout, off a laser's line, in for a lunge; each against the thinks the moment was there, "seen")
			# and the green ones' blunders. PASS: the ACE made at least "min_ace" good ones, and took its moments at least
			# as often as the ROOKIE did (dashes per moment-think); the ROOKIE no more good ones than "max_rookie".
			var good := ["destroyer", "breakout", "laser", "lunge"]
			var tally := {}
			var rate := {}
			for cls in ["ROOKIE", "PILOT", "VETERAN", "ACE"]:
				var st: Dictionary = Wingman.hd_stats.get(cls, {})
				var g := 0
				var seen := 0
				for wy in good:
					g += int(st.get(wy, 0))
					seen += int(st.get("seen_" + wy, 0))
				tally[cls] = g
				rate[cls] = float(g) / float(seen) if seen >= 5 else -1.0  # (-1: too few moments to judge it by)
				LogBatch.out("HDAI %s: %d good of %d moment-thinks (%s), %d blunders" % [cls, g, seen,
					", ".join(good.map(func(wy): return "%s %d/%d" % [wy, int(st.get(wy, 0)), int(st.get("seen_" + wy, 0))])), int(st.get("blunder", 0))])
			# (and the rule itself, from the classes' data: the chance a think of going in a plain emergency rises with the
			# class, the blunder's falls)
			var mono := true
			var last_go := -1.0
			var last_bl := 2.0
			var rule := []
			for cls in ["ROOKIE", "PILOT", "VETERAN", "ACE"]:
				var hd := float(PilotRanks.skill(cls).get("hd", 0.7))
				var go := HardDash.ai_chance(hd, 1.0)
				var bl := HardDash.ai_blunder(hd, 1.0)
				mono = mono and go > last_go and bl <= last_bl
				last_go = go
				last_bl = bl
				rule.append("%s hd %.2f: goes %.3f a think, blunders %.4f, keeps %.0f%%" % [cls, hd, go, bl, HardDash.ai_reserve(hd)])
			LogBatch.out("HDAI rule: %s%s" % ["; ".join(rule), "" if mono else "  NOT MONOTONIC"])
			var ok: bool = mono and int(tally["ACE"]) >= int(e.get("min_ace", 1)) and (float(rate["ACE"]) < 0.0 or float(rate["ROOKIE"]) < 0.0 or float(rate["ACE"]) >= float(rate["ROOKIE"])) \
				and int(tally["ROOKIE"]) <= int(e.get("max_rookie", 99))
			LogBatch.out("HDAI %s %s %s: ACE %d good (%.2f a moment), VETERAN %d (%.2f), ROOKIE %d (%.2f)" % [current, String(e.get("tag", "")), "PASS" if ok else "FAIL",
				int(tally["ACE"]), float(rate["ACE"]), int(tally["VETERAN"]), float(rate["VETERAN"]), int(tally["ROOKIE"]), float(rate["ROOKIE"])])
		"grabcheck":
			# The free hands' grabs so far against the scene's expectation (tests: GRABTEST lines, qa_sweep looks for
			# PASS): "latched" clinging now, "left" / "right" taken off the hull by that hand at least, "gap": every
			# hull grab's hand within that many metres of the one it took (HandGrab.max_gap).
			var hg: HandGrab = Game.sword.grab if Game.sword != null else null
			if hg != null:
				var ok := true
				if e.has("latched"):
					ok = ok and int(m.player.latched) == int(e["latched"])
				if e.has("left"):
					ok = ok and int(hg.hull_by[0]) >= int(e["left"])
				if e.has("right"):
					ok = ok and int(hg.hull_by[1]) >= int(e["right"])
				if e.has("gap"):
					ok = ok and hg.max_gap <= float(e["gap"])
				LogBatch.out("GRABTEST %s %s %s: latched %d, off the hull left %d right %d, grabs left %d right %d, hand off its target by up to %.1f m" % [current,
					String(e.get("tag", "")), "PASS" if ok else "FAIL", int(m.player.latched), int(hg.hull_by[0]), int(hg.hull_by[1]),
					int(hg.grabs_by[0]), int(hg.grabs_by[1]), hg.max_gap])
		"sd":
			if who is Wingman:
				who.start_panic(String(e.get("how", "sd")), true)  # (forced: wherever it is) (a wingman's own: its farewell, the countdown, the blast)
			else:
				m.last_resort.press_sd()
				m.last_resort.press_sd()
		"eject":
			# J (EJECTION v2): yours through LastResort.press_eject ("jam": n: the next n pulls jam, the bent rails:
			# the charges fire, the block stays; J again after EJECT_RETRY); a wingman's own pod (Wingman._eject).
			if who is Wingman and e.has("jam"):
				who.force_jams = int(e["jam"])  # (downed and breached later: it tries to bail, the next n pulls jam: Wingman._jammed)
			elif who is Wingman:
				who.start_panic("sdeject", true)
			elif who == m.player:
				if e.has("jam"):
					m.last_resort.force_jams = int(e["jam"])
				m.last_resort.press_eject()
		"forest_run":
			# tests (bugs 2026-10-25 #2): the densest stand of trees within 2.5 km, you put "off" m past it, the scene's
			# Destroyer-class the same distance short of it, so their charge at you goes through it (FELL CHECK)
			_forest_run(float(e.get("off", 260.0)))
		"slugfire":
			# tests (120MM: SLUG RANGE): one 120 mm slug (Weapons.test_slug: the player's own, the real tracer and damage
			# path) from the pilot's 120 mm height at creature "pick" (-1 the last) of beta group "group", "up" of its
			# height above its feet: down a lane of BETA standing in line
			var lst: Array = _brought.get(int(e.get("group", 0)), [])
			if "--slug-notest" in OS.get_cmdline_user_args():
				pass  # (the review clips: the range left standing for the pilot's own shots)
			elif lst.is_empty():
				LogBatch.out("SLUG FIRE: group %d has nothing brought in" % int(e.get("group", 0)))
			else:
				var sid: int = lst[int(e.get("pick", -1)) if int(e.get("pick", -1)) >= 0 else lst.size() - 1]
				var skind: String = KIND_OF[Swarm._cur._ki[sid]]
				var to: Vector3 = Swarm._cur._pos[sid] + Vector3(0, float(Swarm.KINDS[skind]["h"]) * float(e.get("up", 0.4)), 0)
				if e.has("beside"):  # (into the ground this far from it instead: [x, z] m)
					to = Swarm._cur._pos[sid] + Vector3(float(e["beside"][0]), 0, float(e["beside"][1]))
					to.y = Terrain.height(to.x, to.z) - 1.0
				var from: Vector3 = m.player.pos + Vector3(0, float(e.get("from_up", 13.0)), 0)
				from += (Vector3(to.x - from.x, 0, to.z - from.z)).normalized() * 4.0
				_slug_ids.append(m.weapons.test_slug(from, to))
				LogBatch.out("SLUG FIRE #%d at a %s (%.0f, %.0f) %.0f m off, %.1f m up (from %.1f m up)" % [int(_slug_ids[-1]), skind, to.x, to.z, Vector2(to.x - from.x, to.z - from.z).length(),
					to.y - Terrain.height(to.x, to.z), from.y - Terrain.height(from.x, from.z)])
		"slugdrop":
			# tests (120MM: BLAST CHECK): one 120 mm slug straight down into the ground "off" m beside each creature of group
			# "group" in turn (the real tracer and damage path), and what its blast took off it: SLUG BLAST lines at "blastcheck".
			# "direct": the blast alone, half a metre up, with no round (a round that close strikes the BETA itself). "remote":
			# another player's round as this machine draws it (Weapons.remote_shot): it must hurt nothing here
			var dl: Array = _brought.get(int(e.get("group", 0)), [])
			var offs: Array = e.get("off", [])
			for k in mini(dl.size(), offs.size()):
				var dp: Vector3 = Swarm._cur._pos[dl[k]] + Vector3(float(offs[k]), 0, 0)
				dp.y = Terrain.height(dp.x, dp.z)
				_blast_was.append([dl[k], float(offs[k]), float(Swarm._cur._hp[dl[k]]), "the blast alone" if bool(e.get("direct", false)) else ("another player's round" if bool(e.get("remote", false)) else "a round")])
				if bool(e.get("direct", false)):
					m.weapons.slug_fx.hurt(dp + Vector3(0, 0.5, 0), m.player.slot, {})
				elif bool(e.get("remote", false)):
					m.weapons.remote_shot(dp + Vector3(0, 90.0, 0), Vector3(0, -Weapons.BULLET_SPEED, 0), 2.4, Weapons.AP_NET, 3)
				else:
					m.weapons.test_slug(dp + Vector3(0, 90.0, 0), dp)
		"slugstorm":
			# tests (120MM: SIX MACHINES FIRING, the frame cost): one 120 mm round from each of "guns" machines stood either side
			# of you, down the AI wing's own path (Weapons.ai_fire), at the ground and the BETA 90-170 m ahead
			var fwd: Vector3 = m.player.basis() * Vector3(0, 0, -1)
			var rgt := Vector3(-fwd.z, 0, fwd.x)
			for k in int(e.get("guns", 6)):
				var gp: Vector3 = m.player.pos + rgt * (float(k) - 2.5) * 22.0 + fwd * 12.0
				gp.y = Terrain.height(gp.x, gp.z) + 13.0
				var tp: Vector3 = m.player.pos + rgt * randf_range(-60.0, 60.0) + fwd * randf_range(90.0, 170.0)
				tp.y = Terrain.height(tp.x, tp.z) + randf_range(-1.0, 2.0)
				m.weapons.ai_fire(gp, (tp - gp).normalized(), Weapons.ALT_120, 2 + k % 3)
		"blastcheck":
			# tests: no big kind or Laser-class hurt, no Tank-class dead, a Soldier-class dead only within 3.5 m of its middle
			var okb := not _blast_was.is_empty()
			for bw in _blast_was:
				var bk: String = KIND_OF[Swarm._cur._ki[bw[0]]]
				var alive: bool = Swarm._cur._alive[bw[0]] != 0
				var took := float(bw[2]) - float(Swarm._cur._hp[bw[0]])
				okb = okb and (alive or (bk == "warrior" and float(bw[1]) <= 3.5)) and (took < 0.001 or (bk in ["warrior", "tank"] and not String(bw[3]).begins_with("another")))
				LogBatch.out("SLUG BLAST %s %.1f m off (%s): hp %.2f, took %.2f, %s" % [bk, bw[1], bw[3], bw[2], took, "alive" if alive else "DEAD"])
			LogBatch.out("BLAST120 CHECK %s" % ("PASS" if okb else "FAIL"))
		"r36fire":
			# tests (36MM: THROUGH A TANK-CLASS): one 36 mm round ("dmg", the Type 87's 1.5; the real tracer and damage path,
			# Weapons._thru_tank) at the first creature of beta group "group", down its line
			var l36: Array = _brought.get(int(e.get("group", 0)), [])
			if not l36.is_empty():
				_r36_hp = l36.map(func(bid: int): return float(Swarm._cur._hp[bid]))
				var to36: Vector3 = Swarm._cur._pos[l36[0]] + Vector3(0, 1.5, 0)
				var from36: Vector3 = m.player.pos + Vector3(0, 1.5, 0)
				from36 += Vector3(to36.x - from36.x, 0, to36.z - from36.z).normalized() * 6.0
				from36.y = Terrain.height(from36.x, from36.z) + 1.5
				m.weapons._spawn(from36, (to36 - from36).normalized() * Weapons.BULLET_SPEED, float(e.get("dmg", 1.5)), 0.0, 1.0, true, m.player.slot)
		"r36check":
			# tests: the hp each of group "group" lost to the round, nearest first, against "lost" (all it had, if that
			# killed it; a Tank-class's hp varies, one to the next): THRU36 CHECK
			var g36: Array = _brought.get(int(e.get("group", 0)), [])
			var got36 := []
			var want36 := []
			var wl: Array = e.get("lost", [])
			var ok36 := g36.size() == wl.size() and g36.size() == _r36_hp.size()
			for k in mini(g36.size(), mini(wl.size(), _r36_hp.size())):
				var left36 := float(Swarm._cur._hp[g36[k]]) if Swarm._cur._alive[g36[k]] != 0 else 0.0
				got36.append(snappedf(float(_r36_hp[k]) - maxf(left36, 0.0), 0.01))
				want36.append(snappedf(minf(float(wl[k]), float(_r36_hp[k])), 0.01))
				ok36 = ok36 and absf(float(got36[k]) - float(want36[k])) < 0.011
			LogBatch.out("THRU36 CHECK %s: hp lost %s, wanted %s (hp before %s)" % ["PASS" if ok36 else "FAIL", str(got36), str(want36), str(_r36_hp)])
		"slugcheck" when not ("--slug-notest" in OS.get_cmdline_user_args()):
			# tests: what each "slugfire" did (Weapons.slug_hits), in order, against "expect": [{"min_kills", "max_kills",
			# "first": the kind it struck first, "zone": that Destroyer-class zone, "first_dead", "first_through": true or
			# false, whether that one died, whether the slug went on through it (false: it stopped there)}]; and
			# every creature of the groups in "dead" dead, of those in "alive" alive (where the slug stopped)
			var ok := true
			var why := []
			var wants: Array = e.get("expect", [])
			for si in wants.size():
				var x: Dictionary = wants[si]
				var hs: Array = m.weapons.slug_hits.get(int(_slug_ids[si]), []) if si < _slug_ids.size() else []
				var kills := 0
				for h in hs:
					kills += 1 if h[1] else 0
				var line := "slug %d: %d hit, %d killed [%s]" % [si, hs.size(), kills, ", ".join(hs.map(func(h): return "%s%s%s%s" % [h[0], " dead" if h[1] else " alive", " THROUGH" if h[2] else " stopped", (" " + String(h[3])) if String(h[3]) != "" else ""]))]
				var bad := kills < int(x.get("min_kills", 0)) or kills > int(x.get("max_kills", 99))
				if x.has("first"):
					bad = bad or hs.is_empty() or String(hs[0][0]) != String(x["first"])
				if x.has("zone"):
					bad = bad or hs.is_empty() or String(hs[0][3]) != String(x["zone"])
				if x.has("first_dead"):
					bad = bad or hs.is_empty() or bool(hs[0][1]) != bool(x["first_dead"])
				if x.has("first_through"):
					bad = bad or hs.is_empty() or bool(hs[0][2]) != bool(x["first_through"])
				LogBatch.out("SLUG CHECK %s %s" % ["ok" if not bad else "BAD", line])
				if bad:
					ok = false
					why.append("slug %d" % si)
			for want_dead in [true, false]:
				for gi in e.get("dead" if want_dead else "alive", []):
					for bid: int in _brought.get(int(gi), []):
						if (Swarm._cur._alive[bid] != 0) == want_dead:
							ok = false
							why.append("group %d %s %s" % [int(gi), KIND_OF[Swarm._cur._ki[bid]], "alive" if want_dead else "dead"])
			LogBatch.out("SLUG120 CHECK %s%s" % ["PASS" if ok else "FAIL", "" if ok else ": " + ", ".join(why)])
		"fellcheck":
			# tests: the trees the Destroyer-class brought down since the start (Swarm.d_felled), at least "min"
			var nf: int = Game.swarm.d_felled
			LogBatch.out("FELL CHECK %s: %d trees felled by the Destroyer-class (at least %d)" % ["PASS" if nf >= int(e.get("min", 3)) else "FAIL", nf, int(e.get("min", 3))])
		"citycheck":
			# tests (STURDY BUILDINGS, the Developer 2026-11-19): the Destroyer-class through a town: houses down under them
			# (Swarm.d_houses), put back out of the sturdy ones (d_walled), and none left standing inside one now
			var sw: Swarm = Game.swarm
			var inside := 0
			var pr = Game.props
			for c in sw.creatures:
				if Swarm._cur._alive[c["id"]] == 0 or Swarm._cur._ki[c["id"]] != Swarm.K_DESTROYER:
					continue
				var p: Vector3 = Swarm._cur._pos[c["id"]]
				if pr._sturdy_collide(p, 0.5, 10.0) != Vector3.ZERO:
					inside += 1
				LogBatch.out("CITY CHECK destroyer #%d at (%.0f, %.0f), %.0f m from you, %.1f m/s" % [int(c["id"]), p.x, p.z, Vector2(p.x - Game.player.pos.x, p.z - Game.player.pos.z).length(), float(Swarm.bv_or(c, 0.0))])
			var down := 0
			for id in pr.sturdy:
				if pr.broken[id] != 0 and pr.big.has(id):
					down += 1  # (THE CITY GOES DOWN: only the BIG ones must stand; the rest, sw.d_blocks)
			# and a TSF's side of it: on the tallest sturdy block's roof Terrain.ground is the roof; at its foot, against its
			# face, Props.collide pushes out (a wall, not a house to go through)
			var best := -1
			for id in pr.sturdy:
				if pr.prop_kind[id] == Props.KIND_FLATS and (best < 0 or (pr.tree_solids[id] as AABB).size.y > (pr.tree_solids[best] as AABB).size.y):
					best = id
			var roof_ok := false
			var wall_ok := false
			if best >= 0:
				var bx: AABB = pr.tree_solids[best]
				var bc := bx.get_center()
				var ry: float = pr._roof_y(best)
				var g := Terrain.ground(Vector3(bc.x, ry + 1.5, bc.z))
				roof_ok = absf(g - ry) < 1.0 or g > ry  # (the roof, or its furniture on it)
				var a: float = pr.prop_yaw[best]
				var side := Vector3(cos(a), 0.0, -sin(a)) * (float(pr.prop_hx[best]) + 1.0)  # (just off its end, local +x)
				var foot := Vector3(bc.x + side.x, bx.position.y + 1.0, bc.z + side.z)
				wall_ok = pr.collide(foot, 4.0, 18.0) != Vector3.ZERO
				LogBatch.out("CITY CHECK roof: block %.0f m tall, roof %.1f, ground there %.1f; its foot: push %s; rounds look for buildings below %.0f m" % [bx.size.y, ry, g, pr.collide(foot, 4.0, 18.0), Props.tallest])
				wall_ok = wall_ok and Props.tallest >= bx.size.y
			var ok := sw.d_houses >= int(e.get("min", 3)) and inside == 0 and down == 0 and roof_ok and wall_ok
			LogBatch.out("CITY CHECK %s: %d houses gone under the Destroyer-class, %d blocks shoved down, %d times put back out of a sturdy building, %d inside one now, %d big down (of %d big, %d sturdy)" % [
				"PASS" if ok else "FAIL", sw.d_houses, sw.d_blocks, sw.d_walled, inside, down, pr.big.size(), pr.sturdy.size()])
		"shoot_town":
			# tests (THE BIG BLOCKS COME APART, 2026-12-14): every big building within "r" m of "at" (world x, z) holed "n" times, "k" of
			# its toughness gone in all (the frame rate of a town shot to pieces)
			var pr = Game.props
			if pr.wounds == null:
				return
			var at: Array = e.get("at", [m.player.pos.x, m.player.pos.z])
			var n := int(e.get("n", 8))
			for id in pr.wounds.whole.keys():
				var box: AABB = pr.tree_solids[id]
				var mid := box.get_center()
				if Vector2(mid.x - float(at[0]), mid.z - float(at[1])).length() > float(e.get("r", 1500.0)):
					continue
				for k in n:
					var a := randf() * TAU
					var p := Vector3(mid.x + cos(a) * box.size.x, box.position.y + box.size.y * randf_range(0.1, 0.8), mid.z + sin(a) * box.size.z)
					pr.damage(id, float(pr.wounds.whole[id]) * float(e.get("k", 0.5)) / n, Vector3(-cos(a), 0, -sin(a)), p)
			pr.wounds._tally()
		"shootwall":
			# tests (THE SCARS ON THE BIG BUILDINGS, 2026-11-20): "n" rounds of "dmg" from 15 m over the player at the sturdy
			# building nearest "at" (world x, z), aimed round its middle "spread" m (traced as rounds are: Props.trace_building,
			# then Props.damage); "blast": shell blasts of that radius on its face instead
			var pr = Game.props
			var at: Array = e.get("at", [m.player.pos.x, m.player.pos.z])
			var c := Vector3(float(at[0]), 0.0, float(at[1]))
			var best := -1
			var bd := 1.0e9
			for id in pr.sturdy:
				var d := Vector2((pr.tree_solids[id] as AABB).get_center().x - c.x, (pr.tree_solids[id] as AABB).get_center().z - c.z).length()
				if d < bd:
					bd = d
					best = id
			if best < 0:
				return
			var box: AABB = pr.tree_solids[best]
			var eye: Vector3 = m.player.pos + Vector3(0, 15, 0)
			var aim := box.get_center()
			aim.y = minf(aim.y, box.position.y + 20.0)
			var sp := float(e.get("spread", 6.0))
			var hit := 0
			for k in int(e.get("n", 50)):
				var tgt := aim + Vector3(randf_range(-sp, sp), randf_range(-sp * 0.6, sp * 0.6), randf_range(-sp, sp))
				var bh: Array = pr.trace_building(eye, eye + (tgt - eye) * 1.5)
				if bh.is_empty() or int(bh[0]) != best:
					continue
				hit += 1
				if e.has("blast"):
					pr.splash(bh[1], float(e["blast"]), float(e.get("dmg", 20.0)))
				else:
					pr.damage(best, float(e.get("dmg", 1.5)), (tgt - eye).normalized(), bh[1])
			if e.get("look", 0.0) > 0.0:
				# (the free camera put "look" m back from the face it shot along the line of fire, looking at it)
				var fc = m.free_cam
				if not fc.on:
					fc.start()
				fc.eye = aim + (eye - aim).normalized() * float(e["look"])  # (on the line of fire)
				var dd: Vector3 = (aim - fc.eye).normalized()
				fc._yaw = atan2(-dd.x, -dd.z)
				fc._pitch = asin(dd.y)
			LogBatch.out("SHOOTWALL #%d at (%.0f, %.0f, %.0f) (%.0f x %.0f x %.0f m) %d hits of %d, scars laid %d, its tally %.0f, tier %d, fires %d" % [best, box.get_center().x, box.position.y, box.get_center().z, box.size.x, box.size.y, box.size.z, hit, int(e.get("n", 50)),
				pr.scars.laid, float(pr.scars._acc.get(best, 0.0)), int(pr.scars._tier.get(best, 0)), pr.scars._fires.size()])
			if pr.wounds != null:
				LogBatch.out("WOUNDS #%d: %.0f left of %.0f, %d wounds, %d opened so far, %d buildings hurt, %.2f ms in all" % [best, pr.prop_hp[best], float(pr.wounds.whole.get(best, 0.0)),
					(pr.wounds._w.get(best, []) as Array).size(), pr.wounds.opened, pr.wounds._slot.size(), pr.wounds.usec / 1000.0])
		"collapse":
			# tests (HOW A BUILDING COMES DOWN, 2026-11-20): every standing breakable building (not a sturdy one) within "r" m of
			# "at" (world x, z) brought down now, pushed away from "from" (x, z; default: from the player), "max" of them at most,
			# nearest first; logs each one's style
			var pr = Game.props
			var at: Array = e.get("at", [0, 0])
			var c := Vector3(float(at[0]), 0.0, float(at[1]))
			var fa: Array = e.get("from", [m.player.pos.x, m.player.pos.z])
			var r := float(e.get("r", 40.0))
			var got: Array = []
			for id in pr.hits(Vector3(c.x, Terrain.height(c.x, c.z), c.z), r, 200.0):
				if pr.is_building(id) and not pr.sturdy.has(id) and not pr.is_broken(id):
					got.append(id)
			got.sort_custom(func(a, b): return (pr.tree_solids[a] as AABB).get_center().distance_to(c) < (pr.tree_solids[b] as AABB).get_center().distance_to(c))
			var names := ["topple", "pancake", "corner", "lean"]
			for id in got.slice(0, int(e.get("max", 6))):
				var bc: Vector3 = (pr.tree_solids[id] as AABB).get_center()
				var dir := Vector3(bc.x - float(fa[0]), 0.0, bc.z - float(fa[1])).normalized()
				pr.break_prop(id, dir, 15.0)
				LogBatch.out("COLLAPSE #%d kind %d at (%.0f, %.0f) %.0f m tall: %s%s" % [id, pr.prop_kind[id], bc.x, bc.z, (pr.tree_solids[id] as AABB).size.y,
					names[pr._col_style(id, pr.prop_kind[id])], ", hesitating" if pr._col_hash(id)[3] < 0.33 else ""])
		"treerow":
			# tests (STREET TREES, 2026-11-20): one of each tree species in a row from "at" (world x, z) along +x, "gap" m
			# apart, each "h" m tall (cosmetic, as a city's are), to look at side by side
			var at: Array = e.get("at", [0, 0])
			var gap := float(e.get("gap", 14.0))
			var tl: Array = []
			for sp in Props.SPECIES_H.size():
				var hh := float(e.get("h", 12.0)) * (0.7 if sp == Props.SP_SAKURA else 1.0)
				tl.append([float(at[0]) + sp * gap, float(at[1]), sp, hh / float(Props.SPECIES_H[sp]), Color(1, 1, 1), 0.3 * sp])
			Game.props.cosmetic_trees(Game.props, tl)
			LogBatch.out("TREEROW %d species from (%.0f, %.0f)" % [tl.size(), float(at[0]), float(at[1])])
		"navcheck":
			# tests (THE CITY'S ROUTES, the Developer 2026-11-19): a machine on the street walked by CityNav.route from "from" to
			# "to" (world x, z), 6 m a step: it gets there, never standing in a sturdy block; then the wing: where each is,
			# how near One, and none inside a block
			var pr = Game.props
			var fa: Array = e.get("from", [-350, 65])
			var ta: Array = e.get("to", [350, 65])
			var p := Vector3(float(fa[0]), 0.0, float(fa[1]))
			p.y = Terrain.ground(p)
			var goal := Vector3(float(ta[0]), 0.0, float(ta[1]))
			goal.y = Terrain.height(goal.x, goal.z)
			goal = CityNav.free_spot(goal)  # (the open ground nearest it: a goal in a block's middle)
			var walked := 0.0
			var inside := 0
			var steps := 0
			while steps < 600 and Vector2(p.x - goal.x, p.z - goal.z).length() > 8.0:
				steps += 1
				var w := CityNav.route(-77, p, goal)
				var d := Vector3(w.x - p.x, 0.0, w.z - p.z)
				if d.length() < 0.5:
					break
				var st := d.limit_length(6.0)
				p += st
				p.y = Terrain.height(p.x, p.z)
				walked += st.length()
				if pr._sturdy_collide(p, 0.5, 10.0) != Vector3.ZERO:
					inside += 1
			var there := Vector2(p.x - goal.x, p.z - goal.z).length() <= 8.0
			var straight := Vector2(goal.x - float(fa[0]), goal.z - float(fa[1])).length()
			LogBatch.out("NAV CHECK walk: %s in %d steps, %.0f m walked (straight line %.0f m, through the blocks), %d steps inside a block, %d routes" % [
				"there" if there else "NOT THERE (at %.0f, %.0f)" % [p.x, p.z], steps, walked, straight, inside, CityNav.routed])
			var wing_in := 0
			for w in Game.wing:
				if not w.alive:
					continue
				var inb: bool = pr._sturdy_collide(w.pos, 0.5, 10.0) != Vector3.ZERO
				wing_in += 1 if inb else 0
				LogBatch.out("NAV CHECK %s at (%.0f, %.0f) agl %.0f, %.0f m from One%s" % [w.callsign, w.pos.x, w.pos.z, w.agl, Vector2(w.pos.x - Game.player.pos.x, w.pos.z - Game.player.pos.z).length(), " INSIDE A BLOCK" if inb else ""])
				var wp := CityNav.route(-90 - int(w.slot), w.pos, Game.player.pos)
				LogBatch.out("NAV CHECK   its way to One now: (%.0f, %.0f), clear %s; top under it %.0f; vel %s; house push %s, solid push %s, settle %s idle %s noe %s" % [wp.x, wp.z, CityNav.clear(w.pos, wp), CityNav.top(w.pos.x, w.pos.z), w.vel,
					pr.house_push(w.pos, 7.0), pr.collide(w.pos, 4.0, 18.0), w._settle, w.idle, w.noe])
			LogBatch.out("NAV CHECK %s" % ("PASS" if there and inside <= 2 and wing_in == 0 else "FAIL"))  # (a step or two scraping a corner: the wing's own push-out has it)
		"traffic":
			# tests (THE CITY'S TRAFFIC, the Developer 2026-11-19): "step": "check" the cars (how many moving, how fast, any
			# overlapping, any off the asphalt); "take": the pilot stood at the nearest car's door and I pressed (in);
			# "keys": the pilot's held keys (p.auto: {"w": 1, "d": 0.5, "jump": true}); "out": I (out, if stopped);
			# "where": the driven car's place and speed
			var p = m.player
			match String(e.get("step", "check")):
				"check":
					var n := 0
					var moving := 0
					var vs := 0.0
					var off := 0
					var close := 0
					var near := 0
					var cs: Array = []
					for t in CityTraffic.all:
						cs.append_array((t as CityTraffic).cars)
					for c in cs:
						n += 1
						moving += 1 if c.v > 0.5 else 0
						vs += c.v
						near += 1 if Vector2(c.pos.x - p.pos.x, c.pos.z - p.pos.z).length() < 250.0 else 0
						if CityGrade.kind(c.pos.x, c.pos.z) != "asphalt":
							off += 1
					for i in cs.size():
						for j in range(i + 1, cs.size()):
							if not cs[i].parked and not cs[j].parked and Vector2(cs[i].pos.x - cs[j].pos.x, cs[i].pos.z - cs[j].pos.z).length() < 1.5:
								close += 1
					LogBatch.out("TRAFFIC CHECK %d cars (%d within 250 m), %d moving, mean %.0f km/h, %d off the asphalt, %d pairs overlapping" % [n, near, moving, vs / maxf(n, 1) * 3.6, off, close])
				"take":
					var best = null
					for t in CityTraffic.all:
						for c in (t as CityTraffic).cars:
							if not c.bus == bool(e.get("bus", false)):
								continue
							if best == null or c.pos.distance_to(p.pos) < best.pos.distance_to(p.pos):
								best = c
					if best != null:
						best.v = 0.0
						p.pos = CityTraffic.door(best)
						var ok: bool = CityTraffic.key(m)
						LogBatch.out("TRAFFIC CHECK take: %s (%s at %.0f, %.0f)" % ["in" if ok and p.car != null else "NOT IN", "bus" if best.bus else "car", best.pos.x, best.pos.z])
				"keys":
					p.auto = e.get("keys", {})
				"out":
					p.auto = {}
					var ok2: bool = CityTraffic.key(m)
					LogBatch.out("TRAFFIC CHECK out: %s, the pilot at (%.0f, %.0f)" % ["out" if ok2 and p.car == null else "STILL IN", p.pos.x, p.pos.z])
				"board":  # (back to the TSF's lift and in: the Developer's way back after a drive)
					p.auto = {}
					var lf: Vector3 = m.embark.lift_foot()
					p.pos = Vector3(lf.x, Terrain.ground(lf + Vector3(0, 2, 0)), lf.z)
					m.embark.press()
				"where":
					if p.car != null:
						LogBatch.out("TRAFFIC CHECK driving: at (%.0f, %.0f) %.0f km/h, heading %.0f deg, on %s" % [p.car.pos.x, p.car.pos.z, absf(p.car.v) * 3.6, rad_to_deg(p.car.yaw), CityGrade.kind(p.car.pos.x, p.car.pos.z)])
		"laserfollow":
			# tests (bugs 2026-10-25 #5): the broken-off Laser-class keep with their group (Swarm._laser_follow): every
			# living one broken off is within "max_m" of its place in its formation's mass, and some did walk after it
			var sw: Swarm = Game.swarm
			var n := 0
			var walked := 0
			var worst := 0.0
			for c in sw.lasers:
				if Swarm._cur._alive[c["id"]] == 0:
					continue
				n += 1
				if Swarm._cur._det[c["id"]] != 0:
					var b: Dictionary = sw.blobs[Swarm._cur._bl[c["id"]]]
					var pl: Vector3 = (b["pos"] as Vector3) + Swarm.boff(c)
					worst = maxf(worst, Vector2(pl.x - Swarm._cur._pos[c["id"]].x, pl.z - Swarm._cur._pos[c["id"]].z).length())
					if c.has("lv"):
						walked += 1
			var ok := n > 0 and walked >= int(e.get("min_walked", 1)) and worst <= float(e.get("max_m", 40.0))
			LogBatch.out("LASER FOLLOW CHECK %s: %d Laser-class alive, %d walking after their group, the furthest broken-off one %.0f m from its place (at most %.0f)" % [
				"PASS" if ok else "FAIL", n, walked, worst, float(e.get("max_m", 40.0))])
		"dsepreset":
			Game.swarm.d_contacts = 0  # (tests: the counts from here: not the scene's own placing)
			Game.swarm.d_inside = 0
		"dsepcheck":
			# tests (bugs 2026-10-25 #7): Destroyer-class never inside one another (Swarm.d_inside: pair-ticks deeper
			# than 3/4 of a body), and they did meet (Swarm.d_contacts: body contacts)
			var sw: Swarm = Game.swarm
			var ok: bool = sw.d_inside <= int(e.get("max_inside", 0)) and sw.d_contacts >= int(e.get("min_contacts", 1))
			LogBatch.out("DSEP CHECK %s: %d body contacts, %d pair-ticks one inside another (at most %d)" % ["PASS" if ok else "FAIL", sw.d_contacts, sw.d_inside, int(e.get("max_inside", 0))])
		"panic":
			if who is Wingman:
				who.start_panic(String(e.get("choice", "sd")), bool(e.get("force", false)))  # (the self-destruct and the pod only if it's cornered: Wingman.cornered)
		"barrage":
			# The army's guns on a spot (Allies.order fire_at: the howitzers / rocket launchers of that group shell
			# it for real, their shells and rockets bursting, smashing what's there; the Laser-class burn what they
			# see). "at": one [right, ahead] or a list taken in turn, one each time the trigger repeats ("every").
			var pts: Array = e.get("at", [0, 1500])
			if not pts.is_empty() and pts[0] is Array:
				pts = pts[int(e.get("n", 0)) % pts.size()]
			var bw := _rel(_anch["me"], _yaw0, pts)
			if m.allies != null:
				m.allies.order(String(e.get("group", "guns")), "fire_at", [bw.x, bw.z])
		"blast":
			# tests (battle effects): a heavy shell's blast at [right, ahead] now, "size" m (ShellImpact.blast: a 155 mm ~18),
			# on the army's effects (Allies' DefenceFx); nothing hurt. Forced, so a clip sees it at a known time.
			var bp := _rel(_anch["me"], _yaw0, e.get("at", [0, 200]))
			bp.y = Terrain.height(bp.x, bp.z)
			var bk := String(e.get("kind", ""))
			if m.allies != null and m.allies._hfx != null:
				if bk == "shell" or bk == "rocket":
					m.allies.impact_fx(bp, float(e.get("size", 24.0 if bk == "shell" else 20.0)), bk == "rocket", Vector3(0, -200, 150))
				elif bk == "naval":
					ShellImpact.blast(m.allies._hfx, bp, float(e.get("size", 38.0)), 0.0, 1.0, Vector3.INF, ShellImpact.NAVAL, Vector3(0, -300, 200))
					if Game.boom:
						Game.boom.play_explosion("naval", bp)
				else:
					ShellImpact.blast(m.allies._hfx, bp, float(e.get("size", 18.0)))
			LogBatch.out("BLAST at %s, %.0f m from you" % [bp, bp.distance_to(m.player.pos)])
		"carpet":
			# The bombers' carpet (Bombing.start_carpet, the LASERJAGD payoff), its stream from our side over your
			# head and walking away up "rows" ([right, ahead] each, "rz" deep), the "nests" groups swept after it;
			# nothing within 750 m of the start. Repeats ("every") once the last run is done (Bombing.reset).
			var bo: Bombing = m.bombing
			if bo == null or (bo.active and not bo.is_done()):
				return
			if bo.finished.is_connected(m._on_bombing_done):
				bo.finished.disconnect(m._on_bombing_done)  # (not the sortie's end: the scene goes on)
			bo.reset()
			var ranks := []
			for r in e.get("rows", []):
				var rw := _rel(_anch["me"], _yaw0, r)
				ranks.append({"c": [rw.x, rw.z], "rz": float(e.get("rz", 300.0))})
			var fwd := _rel(Vector3.ZERO, _yaw0, [0, 1])
			bo.start_carpet(ranks, Vector2(fwd.x, fwd.z), float(e.get("half_w", 1500.0)), e.get("nests", []),
				[[_anch["me"].x, _anch["me"].z]], float(e.get("eta", 25.0)), {"toward": true})
		"heavies":
			# The heavy bombers onto herds (Bombing.start_multi, a mission's call_bombers): "zones" [right, ahead, rx, rz]
			# each, the first drop "eta" s on, the next herd's "stagger" s after. Repeats ("every") once the last is done.
			var bo: Bombing = m.bombing
			if bo == null or (bo.active and not bo.is_done()):
				return
			if bo.finished.is_connected(m._on_bombing_done):
				bo.finished.disconnect(m._on_bombing_done)
			bo.reset()
			var zones := []
			for z in e.get("zones", [[0, 2000, 500, 350]]):
				var zc := _rel(_anch["me"], _yaw0, [z[0], z[1]])
				zc.y = Terrain.height(zc.x, zc.z)
				zones.append([zc, Vector2(float(z[2]), float(z[3]))])
			bo.start_multi(zones, int(e.get("seed", 7)), float(e.get("eta", 20.0)), float(e.get("stagger", 8.0)))
		"crush":
			var p: PilotMech = m.player
			if p.alive and p.downed and m.last_resort._death_t < 0.0 and bool(e.get("force", false)):
				m.last_resort.crushed("GRAPPLER-CLASS" if String(e.get("by", "grappler")) == "grappler" else "DESTROYER-CLASS")  # (even with the self-destruct counting: it cuts it off)
			elif p.alive and p.downed and m.last_resort._death_t < 0.0:
				p.kill("GRAPPLER-CLASS" if String(e.get("by", "grappler")) == "grappler" else "DESTROYER-CLASS")


## "view": "foot_chase": on foot, the camera over the pilot's shoulder and their figure drawn
## (after main.gd has put the camera at their eyes: this node is its child, processed after it).
## Tests: --scene-cam=r,a,u:r,a,u (with the chase view) the camera at that spot looking at that one, each
## [right, ahead, up] in the start's frame (up over the ground there): a fixed close-up for screenshots.
var _scam := []


func _scene_cam() -> bool:
	if _scam.is_empty():
		_scam = [null]
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--scene-cam="):
				var pr := arg.substr(12).split(":")
				var e := pr[0].split_floats(",")
				var l := pr[1].split_floats(",")
				var ew := _rel(_anch["me"], _yaw0, [e[0], e[1]])
				var lw := _rel(_anch["me"], _yaw0, [l[0], l[1]])
				_scam = [Vector3(ew.x, Terrain.height(ew.x, ew.z) + e[2], ew.z), Vector3(lw.x, Terrain.height(lw.x, lw.z) + l[2], lw.z)]
	if _scam[0] == null:
		return false
	if not m.chase:
		m._toggle_chase()
	m.chase_cam.global_position = Game.to_render(_scam[0])
	m.chase_cam.look_at(Game.to_render(_scam[1]))
	m.chase_cam.fov = 50.0
	return true


## "alpha": {"in": 0.6, "lat": 0} (a story scene at BEACHHEAD's drift mouth): THE ALPHA TANK-CLASS (AlphaTank) in the drift's
## cavern that far along its length and across, and you set down inside it at the tunnel's end, facing in.
var _alpha_cfg = null


func _alpha_spawn() -> void:
	if _alpha_cfg == null or not DriftCavern.on or m == null or m.player == null:
		return
	var a: Dictionary = _alpha_cfg
	_alpha_cfg = null
	var t1 := DriftCavern._t1()
	var bk := lerpf(t1, DriftCavern._end(), float(a.get("in", 0.6)))
	var w := DriftCavern._world(bk, float(a.get("lat", 0.0)))
	var at := Vector3(w.x, DriftCavern.floor_at(w.x, w.y), w.y)
	var me2 := DriftCavern._world(t1 + 12.0, 0.0)
	var me := Vector3(me2.x, DriftCavern.floor_at(me2.x, me2.y), me2.y)
	var p: PilotMech = m.player
	p.pos = me
	p.vel = Vector3.ZERO
	p.prev_pos = me
	p.grounded = true
	if p.noe:
		p.set_noe(false)
	p.set_hover(false)
	var into := at - me
	p.yaw = atan2(-into.x, -into.z)
	p.yaw_target = p.yaw
	p.invuln_downs = true  # (unkillable, but its torso slams still throw you and put you down)
	if Net.is_host():  # (co-op: the host's one; a guest's is its puppet, made on the host's word: AlphaTank.on_net)
		m.world_root.add_child(AlphaTank.new(m, at, atan2(into.x, into.z)))
	LogBatch.out("DEBUG SCENE: the Alpha Tank-class in the drift's cavern, %.0f m in" % me.distance_to(at))


## --shot-at=<s>,<s>,... (with a debug scene; --shot-dir=<folder>, default user://shots): the screen saved as
## shot_<s>.png at each of those seconds after the scene starts (before/after shots of effects at the same moments)
var _shot_at: Array = []
var _shot_dir := "user://shots"
var _shot_t0 := -1.0


func _shot_tick() -> void:
	if _shot_t0 < 0.0:
		_shot_t0 = Time.get_ticks_msec() / 1000.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shot-at="):
				for x in a.substr(10).split(","):
					_shot_at.append(float(x))
			elif a.begins_with("--shot-dir="):
				_shot_dir = a.substr(11)
		_shot_at.sort()
	if _shot_at.is_empty() or Time.get_ticks_msec() / 1000.0 - _shot_t0 < float(_shot_at[0]):
		return
	var at := float(_shot_at.pop_front())
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var path := "%s/shot_%03d.png" % [_shot_dir, int(at)] if is_equal_approx(at, roundf(at)) else "%s/shot_%06.2f.png" % [_shot_dir, at]
	_save_shot(path)
	LogBatch.out("SHOTAT %.0f s -> %s" % [at, ProjectSettings.globalize_path(path)])


## (tests) A screenshot: the frame drawn last read here, its PNG written on a worker thread. Written in the tick it was ~250 ms
## of that tick at 1280x720, and the FPS counter's DETAILED "physics" (the worst tick of the last second) showed it in the next
## shot: a missile salvo's "physics 335 ms" (2026-12-21) was the shot before, not the salvo. _exit_tree waits for any still going.
var _saves: Array[int] = []


func _carry_shot(e: Dictionary) -> void:
	m.cam_hold = true
	m.hud.visible = false
	_tag.visible = false
	var c: Camera3D = m.chase_cam
	var fov := c.fov
	var f: Array = e.get("from", [40, 12, 0])
	var l: Array = e.get("look", [0, 9, 0])
	for i in 10:
		await get_tree().process_frame
		var b := Basis(Vector3.UP, m.player.yaw)
		var at: Vector3 = m.player.render_pos()
		c.global_position = Game.to_render(at + b * Vector3(f[0], f[1], f[2]))
		c.look_at(Game.to_render(at + b * Vector3(l[0], l[1], l[2])))
		c.fov = float(e.get("fov", 45.0))
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	_save_shot("%s/%s.png" % [_shot_dir, String(e.get("name", "carry"))], c.get_viewport())  # (the world's own view: no HUD)
	LogBatch.out("SHOT carry -> %s/%s.png" % [_shot_dir, String(e.get("name", "carry"))])
	c.fov = fov
	m.cam_hold = false
	m.hud.visible = true
	_tag.visible = true


func _save_shot(path: String, vp: Viewport = null) -> void:
	while not _saves.is_empty() and WorkerThreadPool.is_task_completed(_saves[0]):
		WorkerThreadPool.wait_for_task_completion(_saves.pop_front())
	var img := (vp if vp != null else get_viewport()).get_texture().get_image()
	_saves.append(WorkerThreadPool.add_task(func(): img.save_png(path), false, "debug scene shot"))


func _process(_dt: float) -> void:
	if current != "":
		_shot_tick()
	if _alpha_cfg != null:
		_alpha_spawn()
	if m != null and current != "" and not _anch.is_empty() and _scene_cam():
		return
	if m != null and _watch and _watch_eye.is_finite() and m.chase:
		var cam: Camera3D = m.chase_cam
		cam.global_position = Game.to_render(_watch_eye)
		cam.look_at(Game.to_render(_watch_at))
		cam.fov = 30.0
		return
	if m == null or current == "" or String(cfg.get("view", "")) != "foot_chase":
		return
	var p: PilotMech = m.player
	var fig: Node3D = m.embark.figure
	if p.phase != "foot" or m.embark.busy() or m.cinema or not p.alive:
		if p.phase == "mech" and not m.embark.busy():
			fig.visible = false
		return
	fig.visible = true
	fig.position = p.pos
	fig.basis = Basis(Vector3.UP, p.yaw)
	var b := Basis(Vector3.UP, p.yaw)
	var at := Game.to_render(p.pos) + Vector3(0, float(fig.get("height")) * 0.84, 0)  # (their shoulders: 1.31 m / 1.39 m)
	var eye := at + b * Vector3(0.65, 0.5 - p.aim_pitch * 2.0, 3.3)
	var cam: Camera3D = m.chase_cam
	cam.global_position = eye
	cam.look_at(at + b * Vector3(0, -p.aim_pitch * 1.5, -4.0) - Vector3(0, 0.2, 0))
	cam.fov = 62.0


func _make_tag() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	layer.visible = not OS.get_cmdline_user_args().has("--notag")  # (tools/trailer: clean footage)
	add_child(layer)
	_tag = Label.new()
	_tag.add_theme_font_override("font", Game.font)
	_tag.add_theme_font_size_override("font_size", 13)
	_tag.add_theme_color_override("font_color", Color(1.0, 0.68, 0.2))
	_tag.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_tag.add_theme_constant_override("shadow_offset_x", 1)
	_tag.add_theme_constant_override("shadow_offset_y", 1)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	_tag.add_theme_stylebox_override("normal", sb)
	_tag.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_tag.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_tag.offset_bottom = -4
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_tag)
	if current in ["weev_jumps", "weev_chase"]:
		_weev_hint = _tag.duplicate() as Label
		layer.add_child(_weev_hint)
		_weev_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_weev_hint.position.y = 56.0
		_weev_hint.add_theme_font_size_override("font_size", 19)
		_weev_hint.add_theme_color_override("font_color", Color.WHITE)


## A line being typed, in the chat or the TSF's console (O): the keys are its own, ESC closes it and not the scene (a player
## 2026-12-15: "using escape to leave the TSF console it will end the playtest"). This _input comes before theirs.
func _typing() -> bool:
	return (m.comms != null and m.comms.typing) or (m.terminal != null and m.terminal.is_open)


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if _leaving:
		return
	if e.keycode == KEY_F9:
		_leaving = true
		get_viewport().set_input_as_handled()
		LogBatch.out("DEBUG SCENE: restart")
		get_tree().reload_current_scene.call_deferred()
	elif e.keycode == KEY_BRACKETRIGHT and bool(cfg.get("lineup", false)) and not _typing():
		_lineup_step()
	elif e.keycode == KEY_BRACKETLEFT and not _typing():
		# [ : the next NOE leg pose to try (MechModel.NOE_POSES; the Developer 2026-10-15), every machine's
		var poses: Array = MechModel.NOE_POSES
		MechModel.noe_pose = poses[(poses.find(MechModel.noe_pose_now()) + 1) % poses.size()]
		MechModel._noe_arg = "-"  # (a --noepose= no longer pins it)
		m.hud.toast("NOE LEGS: %s   ([ next)" % MechModel.noe_pose.to_upper(), 2.0)
		LogBatch.out("NOE POSE: %s" % MechModel.noe_pose)
	elif e.keycode == KEY_ESCAPE and not _typing() and not (is_instance_valid(RackPanel.up) and RackPanel.up.is_open):  # (the supply container's rack shuts on it)
		# (ESC left at once: players 2026-12-15, "i accidentally pressed in a mission and lost progress": a second press
		# within 3 s leaves. Tests' --debug-keys leave on the first.)
		var now := Time.get_ticks_msec()
		if now - _esc_ms > 3000 and not Game.automated() and not "--debug-keys=" in " ".join(OS.get_cmdline_user_args()):
			_esc_ms = now
			get_viewport().set_input_as_handled()
			m.hud.toast("LEAVE TO THE MENU?   ESC AGAIN TO CONFIRM", 3.0)
			return
		_leaving = true
		get_viewport().set_input_as_handled()
		clear()
		menu_page = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file.call_deferred("res://menu.tscn")
