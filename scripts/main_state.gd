extends Node
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 9: every member variable, constant, enum, signal and inner class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.

const START_Z := 13500.0
const LOW_RES := Vector2i(854, 480)
const SIDE_RES := Vector2i(320, 320)
const CHIN_RES := Vector2i(960, 480)  # the chin screen is big and close: enough pixels not to blur
const RESET_AFTER := 5.0  # seconds of dead air before a new sortie

var comms: Comms
var terminal: TsfOsConsole
var pause_menu: PauseMenu
var player: PilotMech
var player_model: MechModel
var world_vp: SubViewport
var world_root: Node3D
var terrain_view
var sensor_cam: Camera3D
var chase_cam: Camera3D
var chase_view: TextureRect
var cockpit: Cockpit
var hud: Hud
var audio: CockpitAudio
var lasers: LaserNet
var ceil_holo: CeilingHolo  # the laser ceiling hologram near / over it (scripts/ceiling_holo.gd)
var swarm: Swarm
var allies: Allies  # allied ground units (and the registry static defences join): Game.allies
var showcase: AlliesShowcase = null  # --allies-test / data/missions/dev/allies.json
var props: Props
var radio: Radio
var weapons: Weapons
var speed_fx: SpeedFx
var footfalls: BetaFootfalls
var misconduct: Misconduct  # leaving the AO against orders, firing on our own: the warnings, the remote lockout (scripts/misconduct.gd)
var flight_recorder: FlightRecorder  # every pilot's last seconds, and the replays of how they died (L; the debrief)
var chase := false
## F3's second press: the chase camera out in front, looking back at the machine (judging its body on the move).
var _chase_front := false
var _ah_on := 0.0  # (tests, the "alphahunt" autopilot: s its aim has held on the Alpha)
var _chase_high := false  # F4's high chase view: up behind, looking down over the machine and ahead
const CHASE_HIGH := Vector3(0, 30, 46)  # (in the machine's frame: +z behind)
## THIRD PERSON QOL (the Developer 2026-11-16): the rear and high chase views sit over a shoulder (F5 swaps), so the
## machine stops hiding the reticle; the wheel zooms them (not in NOE: there it's the throttle); V (free look) swings them
## round the machine, back when let go.
const FF_LEAN_PIVOT := Vector3(0, 8, 0)  # the chest: JUMP MODE STYLE FOREFRONT leans the drawn machine about it
const CHASE_SHOULDER := 10.5  # m to the side (the high view 1.25x): far enough the reticle clears the machine (the Developer 2026-11-16)
var _chase_sh := 1.0  # +1 over the right shoulder, -1 the left, 0 directly behind (F5 goes round the three)
var _chase_sh_s := 0.0  # eased
var _chase_zoom := 1.0  # x the distance: 0.55 .. 1.8
var _chase_zoom_s := 1.0
var _chase_in := 40.0  # m: how far back a Hive's rock lets the third-person camera (main.gd)
const CHASE_HIGH_AIM := Vector3(0, 4, -25)  # (looked at: a little ahead of the machine, so it sits low in the frame with the ground ahead above it)
const CHASE_HIGH_DOWN := 0.351  # rad: how far down it looks (CHASE_HIGH to CHASE_HIGH_AIM: atan(26 / 71)), so where a level aim is above its middle
const CHASE_TILT := 0.95  # its tilt per angle of aim above level, once past the ease (under 1: the reticle still climbs a little)
const CHASE_TILT_EASE := 0.087  # rad: eased in over about this, no jolt as the aim crosses level
const CHASE_TILT_MAX := 0.7  # rad of aim it follows at most (the guns stop at 30 deg; the hull may add some)
var _chase_side := false  # F3's side view (the machine's left, off the road's pole line), and --auto=legsside
var mission_t := 0.0
var dead_t := 0.0
var max_speed := 0.0
var _contact := false
var _through_t := -1.0
var _was_inside := false
const INSIDE_R := 300.0  # m: "we're in them" (_mission): INSIDE_N+ BETA this close
const INSIDE_N := 6
const OUTSIDE_R := 450.0  # ...and through once fewer than OUTSIDE_N are this close
const OUTSIDE_N := 3
var _inside_t := 0.0
## Formation slots relative to the launch point (x right, z behind), and each pilot's colours.
## 05-08 (WING SIZE 8, humans only: list item 26): out wide on the flanks a little behind the lead, and a pair trailing 04.
const SLOT_OFFSET := {1: Vector3(0, 0, 0), 2: Vector3(-60, 0, -80), 3: Vector3(60, 0, -80), 4: Vector3(0, 0, 110),
	5: Vector3(-130, 0, 30), 6: Vector3(130, 0, 30), 7: Vector3(-60, 0, 180), 8: Vector3(60, 0, 180)}
const SLOT_COLOUR := {1: Color(0.62, 0.66, 0.74), 2: Color(0.6, 0.62, 0.7), 3: Color(0.55, 0.6, 0.55), 4: Color(0.66, 0.6, 0.56),
	5: Color(0.6, 0.64, 0.62), 6: Color(0.64, 0.6, 0.66), 7: Color(0.58, 0.62, 0.68), 8: Color(0.66, 0.64, 0.58)}
const STATE_RATE := 1.0 / 30.0
const SNAPSHOT_RATE := 1.0 / 20.0
var remotes := {}  # slot -> RemotePilot
var _state_t := 0.0
var _blob_t := 0.0
var _my_lasers_said := 0
var bombing: Bombing
var _results_t := -1.0
var _dline_t := 0.0
var sfx: Sfx
var boom: ExplosionAudio  # layered, distance-delayed explosions
var music: AudioStreamPlayer
const MUSIC_DB := -2.0
const MUSIC_DUCK := 2.0  # how far the music dips while someone's on the radio (the radio carries anyway; 3 until 2026-11-05: the music too quiet under BEACHHEAD's constant chatter)
var music_trim := 0.0  # dB on top (a story fading its own track out)
var fp_arms: FpArms
var sword: SwordCqb  # the Type-79 CQB module (V3 / k89): draw on 5, LMB cuts, RMB parries
var shield: ShieldBlock  # the Type-92's block (the Kagerou, fitted: LMB held; the sword's guard through it)
var _sword_at := -1.0  # (--sword / a debug scene's "sword": drawn this many seconds in)
var kills := 0
var fort_kills := 0  # Fort-class killed this sortie (the cull's count: a beat's "fort_kills" each, Story._kills_now)
var _bite_t := 0.0
var _peel_t := 0.0
var _peel_n := 0
## (the Developer's playtest 2026-11-11, "breh shoot this tank class of me, AI could do with helping nearby players (and wingmates I guess)
## with tanks stuck on ... unless hes really got other important targets": a pilot with one on the hull PEEL_WAIT s and more, a wingman
## near enough turns onto them to shoot it off, as for a mate, unless it's on a big one close (Wingman.peel_helper's busy test))
const PEEL_WAIT := 4.0
var _latched_since := {}  # slot -> mission_t its first clinger came on
var _wind_t := 0.0
var _hit_said_t := -100.0
var _me_said := {}  # your own pilot's barks: id -> when last said
var _my_kills_seen := 0
var _kill_times: Array = []
var _kill_bark_t := -100.0  # last time your pilot called a kill (any kind): one shared cooldown
const KILL_BARK_GAP := 40.0  # at most one kill call this often, whatever was killed
var training: Training = null  # the simulator tutorial (Game.mission_id == "training")
var operation: Operation = null  # a multi-phase operation (its mission JSON has an "operation" block)
var story: Story = null  # a scripted story mission (its mission JSON has a "story" block)
var pairs: WingPairs = null  # THE PAIRS: the flight in two elements in the jump-mode fight (scripts/wing_pairs.gd, host)
var mission_data := {}  # data/missions/<Game.mission_id>.json
var last_resort: LastResort  # self-destruct, eject, on foot
var _signal_lost_t := -1.0  # after you die: CP's last call for you
var spectate: Spectate  # dead in co-op: ride in a living pilot's cockpit (scripts/spectate.gd)
var free_cam: FreeCam  # debug scenes: F6, a camera to fly round the whole fight (scripts/free_cam.gd)
var cockpit_poser: CockpitPoser  # the COCKPIT POSER scene (or --cockpit-poser): the cockpit arms posed from the seat (scripts/cockpit_poser.gd)
var left_early := false  # a dead client going back to the lobby before the sortie ends (RETURN TO LOBBY)
var _left_pilots := {}  # slot -> the RemotePilot of a human who left the sortie early (the debrief still counts them)
var after_action: AfterAction = null  # a sortie's after-action (the last human died: the rest resolved, scripts/after_action.gd)
var aa_objective := -1  # the after-action's word on the objective (1 done, 0 not; -1: none)
var _aa_die := ""  # tests: --aa-die-at=<stage>[:<s>]
var _aa_die_s := 0.0
var _aa_after_end := 0  # tests: --aa-die-after-end (1 armed, 2 done)
var _aa_stage_t := {}
var weather: Weather  # the mission's sky, fog and rain ("weather" in its JSON; --weather=)
var env: Environment
var sun: DirectionalLight3D
var anime: AnimeLook  # the ANIME LOOK test treatment (scripts/anime_look.gd)
var skystyle: SkyStyle
var simdeck: SimDeck  # (Kurenai's simulator runs only: scripts/sim_deck.gd)
var mstyle: MissionStyle  # MISSION STYLE: CLASSIC / PAINTED (scripts/mission_style.gd)
## Where the sortie starts: a named place in the zone (mission "start", or --start=<name>), e.g.
## {"x", "z", "y", "yaw", "ground"} for the airfield's launch pad. Empty: NOE up the highway.
var start_point := {}
var _zone_arg := ""
var _weather_arg := ""
var _start_name := ""
var _outside := false  # the view is the pilot's own eyes (pod / on foot), not the cockpit
var formation: Formation  # formation lock (F): the machine holds its place on a friendly TSF
var tsf_bodies: TsfBodies  # TSF-to-TSF collision: shoves, no damage (scripts/tsf_bodies.gd)
var zoom: ZoomView  # optical zoom inset (Z); Game.zoom for story cues
var pintle_cam: PintleCam  # the PINTLE AUTO targeting-computer camera, bottom left (scripts/pintle_cam.gd)
var laser_cam: LaserCam  # the LASER-CLASS camera feed in the corner (M; comes up by itself near a group: scripts/laser_cam.gd)
var sensor_vps: Array = []  # the left, right and chin sensors' viewports (sized by the graphics quality)
var flashlight: Node3D  # the TSF's flashlight (scripts/flashlight.gd)
var sys_voice: SysVoice  # the onboard computer's voice (B): riroodo, mode callouts, formation
var embark: Embark  # boarding and leaving the TSF (G), the mission-start embark
var pad_service: PadService  # the start's ground crew: bowsers, ammo trucks, the reloading frame (null: none)
var cinema := false  # Embark's exterior camera has the view
var cam_hold := false  # (captures) another script places the chase camera: main leaves it be (front_life --frontcam)
## The sensor feed switched off (N): the panels show the operating screen and the world and sensor
## viewports stop rendering (only the cockpit's own little 3D and the HUD are drawn).
var feed_off := false
var _feed_static := 0.0  # the picture coming back up through static
const FEED_STATIC_FADE := 3.0  # /s: a hit's burst of static clears this fast (0.4 in 0.13 s)
const HEAD_FUZZ_AT := 0.5  # head health under which the feed stays fuzzy
var _keys: Array = []  # tests: --keys=G@14,N@20 (G board / get out, N feed, SPACE skip)
## tests: flight keys held through an autopilot ("--keys=Q+D@5,D*2@9": a chord pressed together for
## 0.25 s, D held 2 s). Q E A D W S ALT (the dodge) JUMP (Space) C. Name -> release time.
var _key_holds := {}
const HOLD_KEYS := ["Q", "E", "A", "D", "W", "S", "ALT", "JUMP", "C"]
## tests: --realkeys=... real key events through the input system (Input.parse_input_event), the
## autopilot off and the controls live, as a player's keyboard would send them. Entries:
## KEY@t (a 0.06 s press), KEY@t+dur (held dur s), KEY~period@a-b (spammed every period s from a
## to b). Key names as OS.find_keycode_from_string: T, W, Space, Shift, Ctrl, X, C ...; LMB / RMB:
## the mouse triggers. --rk-aim=<deg> holds the aim that far up (- down) in the hull frame.
## --inputlog: every 0.1 s (and on any change) the boost flag, the boost key, throttle, speed, the
## HUD mode and the sounds played (see _log_inputs).
var _real_keys: Array = []  # [keycode, press time, release time, pressed?, released?]
var _input_log := "--inputlog" in OS.get_cmdline_user_args()
var _body_log := "--bodylog" in OS.get_cmdline_user_args()  # (tests: every TSF-vs-big-BETA body contact, BODYLOG lines, and each wing KIA)
## tests: --footlog prints, twice a second, your TSF's soles against the terrain under them (the
## lowest and highest sole corner above it, per foot) and the ground's slope there.
var _foot_log := "--footlog" in OS.get_cmdline_user_args()
var _no_hud := "--nohud" in OS.get_cmdline_user_args()  # tests: a clean cockpit picture (gesture captures)
var _no_comms := "--nocomms" in OS.get_cmdline_user_args()  # (with --nohud: the radio's subtitle box too; trailer v5)
var _foot_log_t := 0.0


## Your pilot speaks up (in the voice you chose), at most once every `gap` seconds per line.
## Drawing a CQB blade with BETA near (the Developer 2026-10-16): the pilot's battle cry ("come get some,
## monsters": me_melee / me_melee2, one at random), not more than once every BATTLE_CRY_GAP s.
const BATTLE_CRY_R := 300.0
const BATTLE_CRY_GAP := 25.0


## FURY (the Developer 2026-11-05: "DIE MONSTERS!!"): your pilot's battle cry in the thick of it, on a kill
## of yours with PilotRadio.FURY_N+ BETA within Wingman.CROWD_R of you or FURY_ME_STREAK kills inside 5 s:
## me_fury_a..e, the one said longest ago, at most once every FURY_ME_GAP s and never on the heels of a kill
## call. The wing's: PilotRadio._fury.
const FURY_ME_GAP := 35.0
const FURY_ME_STREAK := 5
const FURY_ME := ["me_fury_a", "me_fury_b", "me_fury_c", "me_fury_d", "me_fury_e"]
var _fury_me_t := -1.0e9

# test mode
var shots_dir := ""
var start_z := START_Z
var auto_name := ""
var _live: LivePilot = null  # --auto=live
var quit_at := 0.0
var _force_chase := false
var _chase_kick := 0.0  # the guns' shudder through the chase camera (Weapons.fired)
var _chase_tr := 0.0  # the cockpit's jolts (footfalls, landings, hits) through the chase camera, a slower-fading copy
## (the Developer 2026-11-19: "a very slight screen shake when in third person as well when walking and running and landing
## etc, not too much"): m the chase camera shifts at full trauma; its turn, rad
const CHASE_SHAKE_M := 0.45
const CHASE_SHAKE_ROT := 0.004
var _arm_cam := -1
var _wing_cam := false  # tests: --wingcam frames the whole wing from behind and above (liveries)
var _flight_cam := false  # tests: --wingcam=flight: behind and above the AI flight's middle, along its way
var _flight_dir := Vector3.ZERO
var _qcam_from := 0.0  # tests: --qcam-from=<s>: with --wingcam, the --qcam view from then on
var _evac_ov := Vector3.ZERO  # (trailer v6: --evaccam-at=<orbit>,<up>[,<fov>] overrides the evac camera's orbit, height, lens; the radio box hidden)
var _evac_cam := ""  # tests: --evaccam=muster|lot|road|ships (REFUGEE EXTRACTION's town: scripts/evac.gd)
var _fix_cam: Array = []  # tests: --fixcam=x,z,up,tx,tz,tup,fov (a held camera)
var _follow_cam: Array = []  # tests: --followcam=right,fwd,up,look_up,fov (a camera riding with the machine, its frame the start's facing)
var _follow_yaw := INF
var tube_cam := false  # THE SEAWALL's launch tube: the chase view held behind the machine down the bore (StorySortie "cat_lock" / "catapult")
var no_music := false  # (a debug scene's "music": false: to hear the guns)
var _arc_cam := 0  # tests: --arccam=<slot> watches that AI wingman from off its shoulder (its guns, its tracers)
## tools/trailer: --trcam=<slot>:<mode>[:a[:b]] films that AI wingman from outside (_trailer_cam); your own
## machine is never filmed from outside (the Developer, 2026-10-11): it's hidden while it runs (as with --hideme).
var _tr_cam: PackedStringArray = []
var _tr_fix := Vector3.INF  # (flyby: the camera's fixed spot, world)
var _tr_yaw := INF  # (chase: the heading it follows, eased)
var _hide_me := false
var _tr_show_me := false  # (trailer v13, --trshowme: a --trcam=me:... camera films your own machine instead of hiding it: your Q+E spin from outside)
var _blow_cam := false  # tests: --blowcam watches a scripted Grappler-class blow side on (Story.blow_view), pictures every 0.3 s
var _blow_shot_t := 0.0
var _beta_cam := ""  # tests: --betacam=tank|grappler|destroyer close on one BETA; slot number: on that pilot; ptop: straight down over the player
var _beta_cam_c: Dictionary = {}
var _beta_hold := 0.0
var _brace_cam := ""  # tests: --bracecam=front|side (THE LATCH)
var _brace_gap_seen := 0  # (tests, --hdlog: the latches whose soles have been measured)
var _side_cam := false  # tests: --sidecam watches the TSF from its front-left quarter
var _side_right := "--sidecam=right" in OS.get_cmdline_user_args()  # (--sidecam=right: the front-right quarter)
var _sole_log := "--solelog" in OS.get_cmdline_user_args()
## tests: --skeloverlay draws your machine's joints over everything (white bones, red joints) after it's posed: for gait review
## pictures (2026-10-18).
var _skel_mi: MeshInstance3D
var _chew_cam := -1.0  # tests: --chewcam[=m[:deg[:h]]] circles your own TSF's chest that far out (default 14), no HUD: the clingers eating it
var _chew_cam_a := INF  # (deg: held at that bearing, 0 dead ahead, 90 its left; INF: circling)
var _chew_cam_h := 12.0
var _pyl_cam: Array = []  # tests: --pylcam=<pylon 0 left / 1 right>:<m>:<az deg, 0 ahead, 90 its left>:<el deg>: close on that pylon gun's clamp (the body's frame)
var _form_cam := false  # tests: --formcam: high behind the TSF, the whole flight ahead of it
## tests: --qcam=<metres>[:kind] frames the BETA nearest the player (of that kind) from that far
## off, from the player's side, at a TSF's eye height, with the sensor's own field of view: the
## world view full screen (the graphics quality comparison shots).
var _qcam := -1.0
var _qcam_kind := ""
## tests: --zonecam=x,y,z,tx,ty,tz: a fixed camera at world (x, y, z) looking at (tx, ty, tz), no HUD
## (zone screenshots: the coast from the air, a beach). With a 7th value 1: both relative to the player
## (2: and the heights over the ground there).
var _zone_cam := PackedFloat32Array()
## tests: --zonecams=x,y,z,tx,ty,tz;x,y,z,tx,ty,tz;... a list of --zonecam=...,3 cameras (world x / z, heights
## over the ground at the look-at point), each held for --zonecams-every=S seconds (default 6) in turn: several
## scenic shots in one run (with --shots=DIR --at=...).
var _zone_cams: Array = []
var _zone_cams_every := 6.0
## tests: --bldcam=ax,az,ah,bx,bz,bh[,secs]: heights over the ground. No secs: a fixed camera at A
## looking at B. With secs: it flies from A to B in that time, looking ahead along the line and down
## at the ground 250 m on (the building fly-over FPS runs). No HUD.
var _bld_cam := PackedFloat32Array()
## tests: --bldshot=kind,n,dist,h[,min_height[,side]]: the n-th nearest to the player's start of
## the breakable buildings of Props kind `kind` (at least min_height tall; kind -1: n is a prop id), from `dist` m off its front corner (side: +-1, which corner;
## 0 square on), h m over the ground. Prints BLDSHOT with where it is.
var _bld_shot := PackedFloat32Array()
var _qcam_target := {}
var _hold_fire := false  # tests: the autopilot never fires (to hear the wing's guns on their own)
var _manual_reload := false  # tests: autopilots don't reload by themselves (the HUD's EMPTY prompt)
var _low_mags := false  # tests: --lowmags leaves every rifle magazine almost empty at 1 s
var shot_times: Array = []


var _float_probe_t := -1.0  # (--float-probe[=s]: FloatProbe.run that far in, then quit)


## THE LATCH, the chase camera: backed into a wall its usual place, behind the hull, is inside the wall. It comes out to the open side
## while it would be (eased in and out, looking at the machine), and goes back when the machine has left.
var _lc_on := false
var _lc_k := 0.0
var _lc_n := Vector3.UP
var _lc_at := Vector3.ZERO


const WALL_LETHAL_V := 70.0  # m/s square on into THE SEAWALL's concrete: fatal from here (252 km/h)
const ROCK_LETHAL_V := 70.0  # m/s square on into the Hive's rock (its outcrops, blocks, slabs, the spire, the drift's walls): fatal from here (252 km/h), as THE SEAWALL
const GLANCE_COS := 0.85  # of the speed into the surface: below this (more than ~32 deg off square on) a glancing blow
const GLANCE_MAX := 27.0  # m/s: the most a glancing blow counts as (CRASH_LETHAL 44; was 43, a scrape at 300 km/h took a leg to its floor and both pintles: the Developer's playtest 2026-11-21, HORDE)
const GLANCE_KEEP := 0.75  # of the speed along the surface kept skidding off it
const SWORD_LEG_OFF := 0.15  # a Fort-class's leg this far (sine) off dead ahead on the sword's side: clipped on a flyby cut, Main._sword_side_leg
const SWORD_LEG_DMG := 6.0  # off the legs, once a pass (a glancing blow there was up to 32, and the pylons)
const SWORD_LEG_KEEP := 0.92  # of the speed kept
const SWORD_LEG_FALL := 1.2  # s from its going down that its body is a scrape too (its collision is the fallen one's at once)
const SWORD_LEG_GAP := 0.8  # s: one leg, one clip
const CARCASS_TOP := 0.3  # (of the push, upward) a dead Fort-class met from above, not its flank square on
const FORT_WALK_HARD := 0.35  # x the speed into a Fort-class's hide on the legs (buildings 1.3): walking or running into it (the legs top out ~25 m/s) only shoves; a hard dash into it still hurts


## Trees and telegraph poles: an 18 m, 50+ t TSF snaps them. Under STRIKE_SAFE (walking, a slow
## hover) the machine shrugs it off and the prop just goes over. Faster, the part that hits
## takes damage that grows with the closing speed and the tree's size: the legs when it only
## reaches the feet, the legs and a jump unit to mid height, the torso and an arm above that
## (more into the torso head-on). A full NOE-boost hit on a big tree costs about a third of a leg
## (STRIKE_SNAP), a pole about a tenth; no hit one-shots a healthy machine (the torso's share stays under its 150): it
## kills a machine that's already broken. Buildings, the bridge and the industry stay hard.
const STRIKE_SAFE := 28.0  # m/s closing speed (~100 km/h)
const STRIKE_FULL := 170.0  # m/s (~610 km/h): a full NOE-boost hit
const STRIKE_SNAP := 0.35  # x a tree's or a pole's damage, any part (the Developer 2026-12-17: "tree strike is still excessively damaging, tone it down and for poles as well"; it was 0.8 on the legs, trees only); buildings and wires take STRIKE_DMG whole
const STRIKE_DMG := 125.0  # total damage of a STRIKE_FULL hit on a full-weight tree, square on
const MECH_R := 3.5  # the TSF's reach either side for snapping things


## SIMULATION LOD (perf pass 3, 2026-10-22; host): what's far from every human is simulated coarser, never
## less. Every AI_LOD_EVERY s: the humans' eyes (this machine's pilot and camera, every other human pilot in
## the co-op) go to Swarm.eyes, and each AI machine of the wing (and any other AI TSF in Game.wing; an
## OtherWing flight keeps its own, lod_ext) takes OtherWing's LOD by its distance to the nearest: every tick
## within AI_LOD_MID m, every 2nd tick out to AI_LOD_FAR, then every 3rd (with that many ticks' time: the
## same fight, in bigger steps), and its lod_k for the BETA round it (Swarm._tlk; contact still every tick).
## The swarm does the same for the allied units it hunts (Swarm._cache_targets) and the army for its
## vehicles (Allies.update). Nothing changes on the wire: clients interpolate the snapshots as ever.
## --ai-lod-off: all of it off (the A/B; OtherWing's own is --ow-lod-off). --ailodlog: an AILOD line every 2 s.
const AI_LOD_EVERY := 0.5
const AI_LOD_MID := 1200.0
const AI_LOD_FAR := 2600.0
## AI_LOD_NEAR (perf 2026-11-08, THE SEAWALL's whole fight inside AI_LOD_MID of the wall): past it every 2nd tick too
## (its lod_k as before: the BETA round it at their usual rates), never while it's in the zoom's view.
const AI_LOD_NEAR := 600.0
## (perf 2026-11-17, the Developer: "i suspect allied TSFs are much costlier": the 1,500 BETA horde, 11 AI TSFs formed
## up round the player: their ticks ~2 ms a frame quiet, 3.5-4.5 ms on a loaded PC; this took ~20% off, 99th pct 21 -> 15 ms) Inside AI_LOD_NEAR too: every 2nd tick past AI_LOD_CLOSE m from
## every human (a flight formed up on you, behind you, included), unless it's on this machine's screen within
## AI_LOD_SEEN m, in the zoom's view, or in a blade fight. Between its ticks it coasts on its velocity
## (Wingman._lod_coast), so the hull moves every tick.
const AI_LOD_CLOSE := 40.0
const AI_LOD_SEEN := 150.0  # (300 till the perf pass 2026-12-05: THE SEAWALL's breach, the wing on screen round you, ~3.4 updates a tick)
## The BETA round an AI machine further than this from every human eye take its 1.5 lod_k though the machine
## itself still runs every tick (the Developer 2026-10-25 #2, "big FPS drops here", LASERJAGD's find_exact: ~300
## BETA broken off round a flight spread 500-600 m wide were all stepped every tick, within 160 m of any of the
## four, swarm.step 4 ms a tick, physics 12-15 ms a frame at 41 fps). Out there the ones 107-240 m from that machine
## think every third tick with three ticks' time (50 ms hops, 350 m+ from any eye); within 107 m of it, contact
## and the close fight, still every tick, as for a far flight. The fight is the same, in bigger steps.
const AI_LOD_BETA := 350.0
## THE THIRD TICK (0.8.1; --ai-third=<m>, 0 off, for A/B): an AI TSF on every 2nd tick this far from every human (and out of the
## zoom, and not in a blade fight) takes every 3rd, coasting between as before. Its hand guns' 18 a second still fit (one round a
## tick at most, 20 ticks a second). Not with the half-rate AI on: every 4th there would cost them rounds.
static var ai_third := Hitch._arg_f("--ai-third=", 100.0)
var _ai_lod_beta_off := "--ai-lod-beta-off" in OS.get_cmdline_user_args()  # (the A/B)
var _ai_lod_t := 0.0
var _ai_lod_off := "--ai-lod-off" in OS.get_cmdline_user_args()


var _ai_lod_log := "--ailodlog" in OS.get_cmdline_user_args()
var _ai_lod_n := 0
var _near_log := Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--nearlog"))
var _near_log_n := 0
const NEAR_LOG_R := 1000.0
## QA (--nearlog, tools/qa_sweep.py near_sim_*): within NEAR_LOG_R of every human the BETA are simulated as near:
## no far-LOD k (perf pass 3's eyes) on one, no formation rolled in lurches (a throttled driver), none left lying
## dormant (a statue) while the swarm isn't crowded, and the ones on the think-rate LOD glide between their steps.
## "NEARSIM CHECK FAIL: ..." at once; "NEARSIM CHECK PASS" once NEAR_CHECK_T s in with BETA seen near and none.
var NEAR_CHECK_T := 200.0  # (--nearlog=S: the check's PASS from S s in)
var _near_fail := false
var _near_passed := false
var _near_dorm_run := 0
var _near_seen := 0
var _near_coarse := 0
var _near_glide := 0


var _smash_layers: Array[Node3D] = []


## The laser ceiling's radio calls wait this long over the line before they go out (the HUD doesn't).
const CEIL_CALL_DELAY := 0.8
var _ceil_call_t := 0.0
var _descend_t := -1.0  # (_on_laser_charge: when the charge began, its call pending)


var _hl_held: Array = []


## tests: --net-echo: a remote copy of your own machine (slot 2's puppet, RemotePilot) fed your state packet as it
## would go out (PilotMech.pack_state, STATE_RATE), flying NET_ECHO_OFF m off you (behind on the left: past you from --sidecam=right): what the other players see
## of you (the swords' moves: NET_PROTOCOL 42 / 90). Offline only.
var _net_echo := "--net-echo" in OS.get_cmdline_user_args()
var _echo: RemotePilot
var _echo_t := 0.0
const NET_ECHO_OFF := Vector3(-40, 0, 40)


## Back to the lounge: credit my pilot (or record their death), then change scene.
var _returned := false
var _host_lost := false  # a guest: the host went mid-sortie (main_net)
var _home_wait := false  # _return_to_base: the way home's loading screen up, its frame being drawn


var _max_latched := 0
var _self_clear_t := -100.0  # mission_t: you took one off yourself (knife, scrape, grab, shaking them off)
const SELF_CLEAR_S := 1.5
var cling_spots: Array = []  # where each clinging Tank-class is on my mech (part names: Swarm.CLING_PARTS)
var cling_parts := PackedByteArray()  # the same as the host sent them (Swarm.latched_parts)


var _story_recorded := false
var _rewards_done := false


## THE FINAL GRADE (a rolled grade's sortie: mission_data "hardship", scripts/sortie_grade.gd): the rolled grade
## lifted by the bad rolls that really happened in flight (the beats reached), shown on the debrief with its reasons.
var sortie_final := {}
## THE D-S RATING on the screen (the Developer 2026-10-29: "remove the D - S rating I don't like that"): a rolled grade's
## letter is never shown (the debrief's "THAT WAS A B-GRADE SORTIE", the payout's grade bonus line, the debrief title's
## TIER). It's still rolled and still sets the sortie and the pay behind the scenes.
const SHOW_GRADE := false


## The debrief is up: the mission is over on this machine (the Developer, 2026-10-10: "when the stats
## screen comes up, the game is still running in the background, I hear barks etc."). Any mission
## end, alive or dead: the radio closes (nothing more goes on the air), every sound the world makes
## fades out with the picture (scripts/mission_hush.gd; lifted on leaving), and once the fade to the
## debrief's black is done the simulation behind it stops (WORLD_STOP_AFTER s: the swarm, the wing,
## the story, the guns; _physics_process). Per machine: a co-op client stops its own when its
## debrief comes (Net results); the debrief and back-to-base flow over the network is untouched.
const WORLD_STOP_AFTER := 2.2
var world_stopped := false
var _victory_music_done := false
var _world_stop_at := -1.0


## The big BETA are solid (Swarm.body_push): this machine is pushed off a Grappler-class or a
## Destroyer and bounces; what the blow does depends on what it hit (_body_hit). The host does the
## same for its AI wingmen. (The small ones aren't solid: Swarm._contact stomps and rams them.)
## The Destroyer's own charge is its contact hit (Swarm._charge): one blow per collision
## (_bump_t), so the two never stack.
const BODY_R := 3.5
## Grappler-class. Its rock clubs are held out in front (BetaMeshes.grappler: the clubs reach
## 3-12 m ahead of its middle, 5-8 m out, their scythes on to 17 m): a contact within acos(G_CLAW_COS) of its facing is the
## claws: the TSF takes CLAW_DMG0 + CLAW_DMG per m/s over CLAW_SAFE and is thrown back
## (CLAW_BOUNCE); the Grappler barely shifts. Anywhere else is its body: the TSF takes G_BODY_DMG
## per m/s over G_BODY_SAFE, and at G_KNOCK_V or more the Grappler goes over (Swarm.knock_g, down
## Swarm.DOWN_MIN + G_DOWN_V per m/s over that, to DOWN_MAX) and takes G_HURT per m/s over
## G_BODY_SAFE (of its 6 hp; at most G_HURT_MAX).
const G_CLAW_COS := 0.5
const CLAW_SAFE := 3.0
const CLAW_DMG0 := 8.0
const CLAW_DMG := 0.7
const CLAW_BOUNCE := 0.6
const G_BODY_SAFE := 8.0
const G_BODY_DMG := 0.6
const G_BOUNCE := 0.25
const G_KNOCK_V := 9.0
const G_DOWN_V := 0.06
const G_HURT := 0.08
const G_HURT_MAX := 2.0
## Destroyer-class: too heavy to move. Into the crest (its frontal arc, Swarm.CREST_ARC_DEG), or
## onto its back (DestroyerImpact.TOP_Y): DestroyerImpact's blow, by the closing speed (yours plus
## its charge) as a share of its top speed: a shove, knocked flat, or down for good; the legs from
## above. Into its softer flanks and rear: you bounce off (D_REAR_BOUNCE), D_REAR_DMG per m/s
## over D_REAR_SAFE to both.
const D_CREST_BOUNCE := 0.8
const D_REAR_SAFE := 12.0
const D_REAR_DMG := 0.3
const D_REAR_HURT := 0.03
const D_REAR_BOUNCE := 0.45
var _bump_t := 0.0


## --betacam=<kind>: a low camera ~3 bodies off one BETA of that kind near the player (held on
## the same one until it dies); --betacam=<slot>: on that wingman from its side.
## tools/trailer (--trcam=<slot>:<mode>[:a[:b]]): an AI wingman filmed from outside, no HUD.
##   chase    behind and above it (a: m back, default 40; b: m up, 13), its heading eased
##   low      low off its right quarter, looking up past it along its heading (the herd beyond)
##   side     broadside from its left (a: m off, default 45)
##   front    ahead of it looking back at it (a: m ahead, default 50)
##   flyby    a fixed spot a m ahead along its path at the start (default 240), b m to the side (30),
##            near the ground: it comes at the camera and past, the camera panning after it
##   orbit    round it at a m (default 45), b m up (10), slowly; a 5th c: looks c m up its body (8)
## Trailer v4 (tools/trailer/shots_v4.sh) adds:
##   dolly    beside it (a m to its right, - left; default 28), starting b m ahead (40) and sliding back
##            along its path at 14 m/s against it: it overtakes the camera
##   crane    starts low behind it (2 m up, 16 back) and rises over a s (default 6) to b m up (45),
##            pulling back, looking ahead past it at what it's flying into
##   top      straight over it a m up (default 70), north locked to its heading: the wing over the herd
##   under    a fixed spot on the ground a m ahead on its path (default 160), b m aside (6): it passes
##            right over the camera, wide lens
##   tele     a long lens from far off its right side (a m, default 260; fov 12): the background compressed
##   shoulder close over its right shoulder (a m back, default 12), looking down its line of fire
##   whip     a fast orbit at a m (default 28), b m up (6)
## The subject may also be a BETA: --trcam=grappler:side (the kind's nearest live one to the wing's 02,
## held until it dies), so its lunge or charge fills the frame.
## --trroll=<deg>: a dutch angle; --trshake=<k>: a handheld drift (k 1: a few tenths of a metre);
## --trfov=<deg>: overrides the mode's lens; --trlook=<x,y,z>: the look point offset (subject frame).
## --trsmooth=<s>: v5 camera smoothing, the eye and the look point eased toward the mode's with that time
## constant (0.25-0.6: a steadier operator; the subject's own bob and jolts no longer shake the frame).
var _tr_t := 0.0
var _tr_smooth := 0.0
var _tr_eye_s := Vector3.INF
var _tr_look_s := Vector3.INF
var _tr_at_s := Vector3.ZERO
var _tr_at_v := Vector3.ZERO
var _tr_beta: Dictionary = {}
var _tr_beta_last := Vector3.INF
var _tr_roll := 0.0
var _tr_shake := 0.0
var _tr_fov := 0.0
var _tr_look := Vector3.ZERO
## Trailer v6: --trbank=<k> rolls the frame into the subject's turns (k deg per deg/s of its yaw rate, smoothed,
## capped at 14 deg: the camera operator leaning with a machine weaving through a herd); --trsway=<deg>[,<hz>] a
## slow rolling sway on top. A subject "fort" films the nearest Fort-class (FortClass) as a BETA subject.
var _tr_bank := 0.0
var _tr_sway := Vector2.ZERO
var _tr_bank_r := 0.0
var _tr_prev_yaw := INF


## Is this Destroyer-class driving its crest into the TSF (pushed out along n, flat)? Then the
## TSF isn't shoved ahead of it (that carried it along at the charge's speed for as long as it
## lived): it goes under, and _body_hit's crest blow (and the knock-down) settle it.
const D_PUSH_V := 3.0  # m/s: slower than this, it's barely moving and a TSF is only shoved off


## --ramlog: a TSF shoved by a Destroyer-class (the carry bug): how far it was moved, summed per
## second (a contact where it was run down instead moves it 0).
var _dpush := {}


## FAST CONTACT WITH A GRAPPLER-CLASS (the Developer 2026-10-25: "make TSFs a bit more bouncy off them, similar to
## Destroyers, so they don't get body-checked so hard whilst flying fast": decent pilots clipped one's head at NOE,
## were reflected to a standstill in the herd and eaten). The same for your machine, the AI wing (host) and each
## client's own machine (_beta_bodies). A machine at G_SKIM_V or more that meets one glancing (its speed into it under
## GLANCE_COS of its speed), or only over its body (feet above Swarm.G_BODY_Y: the shoulders, the crown), is DEFLECTED
## (_g_deflect) and flies on having lost G_SKIM_LOSS of its speed (15% grazing .. 35% square on): over its body its
## feet clip it and it's thrown up over it (G_OVER_LIFT), turned only a little off its line (G_OVER_TURN of its speed
## into it); low, it glances off along its side, springing a little out (G_SKIM_OUT) and up (G_SKIM_LIFT). A jolt, the head thrown, a
## stagger, and the blow's damage (on the legs over its body: they clip it; the hull lower), at most G_SKIM_DMG_MAX.
## Square on into its body low, or slow, is the old collision: thrown back off the clubs or the body, stopped; and at
## G_FLAT_V or more into a mass of them (G_MASS_N+ BETA within G_MASS_R) knocked flat there (G_FLAT_T s): brought down.
const G_SKIM_V := 30.0
const G_SKIM_LOSS := Vector2(0.15, 0.35)
const G_SKIM_OUT := 0.15
const G_SKIM_LIFT := 4.0
const G_OVER_TURN := 0.35
const G_OVER_LIFT := 9.0
const G_SKIM_DMG_MAX := 45.0
const G_FLAT_V := 45.0
const G_MASS_N := 8
const G_MASS_R := 35.0
const G_FLAT_T := 2.5


var _dimpact_log := "--dimpact-test" in OS.get_cmdline_user_args() or "--dimpactlog" in OS.get_cmdline_user_args()


## --grapplog: what a Grappler-class blow did to this machine (hits: [[part, damage], ...]).
## One part of a Grappler-class blow on this machine, on its feet or in the air. A blow that would
## finish the hull leaves it GRAPPLE_FLOOR of its torso instead (returns true: the caller knocks it
## down and the beating on the ground is LastResort's), unless it's the rare readable kill: the slam
## (the 1.3 s reared-up telegraph) on a hull already under GRAPPLE_LETHAL_BELOW (torso0, before
## the blow). (LJ round 3, report #2: arms gone, every swipe's arm share spilled into the hull.)
const GRAPPLE_FLOOR := 0.04
const GRAPPLE_LETHAL_BELOW := 0.2
const G_SWAT_STUN := 2.5  # (s) swatted out of the air: flat before it can heave itself up
const G_SWAT_GRACE := 6.0  # (s) put down by a would-be killing blow: no slam crush yet, the hatch beaten in
var _gswat_t := -100.0

## A second of Tank-class eating machine `who` (PilotMech / Wingman): each bites the part it holds
## (CLING_BITE a second); --shots runs log it (BITES lines: the part, how many, what's left).
const CLING_BITE := {"torso": 0.8, "head": 1.2, "l_arm": 1.4, "r_arm": 1.4, "l_leg": 1.4, "r_leg": 1.4, "l_jump": 1.4, "r_jump": 1.4}
var _wbite_t := 0.0


## The bites (THE BITE QUEUE, perf 2026-10-27): a second's bites are queued, not applied at once. With a dozen or
## more Tank-class on a hull (and several of the wing being eaten) one tick took every part's damage for everyone,
## 13-15 ms in a LASERJAGD - ANIME kill. Now BITES_PER_TICK of them land each tick (_bite_drain): the same damage, inside
## the same second.
const BITES_PER_TICK := 2
var _bite_q: Array = []  # [who, part, amount]


var _bark_t := -100.0
const DESCEND_DELAY := 1.6  # s the charge on you must hold before "DESCEND NOW!" (a brief dip over the line isn't screamed at; the charge is 2.5 s)
const DESCEND_GAP := 45.0  # s between the wing's "descend!" at you (6 till 2026-10-29, 14 till 2026-11-20: the Developer, "the SECOND i do it I get bombarded with spam")


var _confirm_call_t := -100.0


## The world camera (chase / outside / boarding shots) or the cockpit, from the flags.
var _view_phase := "mech"


## THE WRECK LET GO (the Developer's playtest 2026-11-11, "tank unshootable here": a pile of Tank-class on a dead wingmate's machine,
## none of it could be shot (Weapons._shoot_clinger only knows the living's) and it never came off: "infinite tank class pile on").
## WRECK_LET_GO s after a machine is dead, what's on it lets go alive and hunts on from beside the wreck (Swarm.release, as an
## allied vehicle's do). Host, once a second.
const WRECK_LET_GO := 12.0
var _wreck_t := {}  # slot -> mission time it was first seen dead with something on it


## GRAPHICS & PERFORMANCE (Game.GFX, read through Game.gfx) on every view and system, live (on
## Game.quality_changed and a window resize): the world view's resolution, anti-aliasing and
## filtering (the cockpit's screens and the chase view sample it smoothly above the pixel modes),
## the side and chin sensors' resolution and refresh (no MSAA: small, 20-30 Hz, off to the side),
## the zoom inset, the cockpit's own 3D (MSAA with the world's) and FOV, the BETA / TSF detail
## distances, the zoom's swarm detail, the view distance (with fog to hide the edge), shadows,
## building facade detail, how far trees are drawn, and the gore / particle thinning. Nothing here
## changes what exists or what's simulated.
var _fog_base := -1.0  # the weather's fog density (view distance only ever thickens it)
var _building := true  # (main._ready is still building the mission: _build_link, _qsub)
var _bc_hits0 := 0  # (BuildCache's hits and misses when this load began: --build-cache-test)
var _bc_misses0 := 0


# --- Test mode: scripted flights that save screenshots ---

var _breaks: Array = []  # "--break=" entries: part[@t][:slot]
var _panics: Array = []  # "--panic=" entries: slot:outcome[@t]
var _downs: Array = []  # "--down=" entries: me|slot[@t]
var _kias: Array = []  # "--kia=" entries: me|slot|laser:me|laser:slot[@t] (tests: killed outright, e.g. the romance tests; laser: lased)
var _kia_slots := {}  # (wing slots the --kia test killed: their report says so even if the wingman lingers)
var _test_rtb := -1.0  # "--test-rtb=T": tests return to base T seconds in (solo; Net._test_rtb is the lobby's)
var _breach_tests: Array = []  # "--breach=" entries: slot[@t] (BreachScene tests)
var _pins: Array = []  # "--pin=" entries: me|slot[@t] (tests: pinned under six Tank-class)
var _down_log := "--downlog" in OS.get_cmdline_user_args()
var _down_at := {}  # (--downlog) machine -> where it went down


## Forced part losses and wingman panics for tests.
var _dmgtest_done := false


## tests: --wd-keys=R@3,BACKSPACE@6: real key events (press + release through the input system), each
## that many seconds into the sortie's wind-down home (the skip-to-debrief key against the reload).
var _wd_keys: Array = []
var _wd_keys_t0 := -1.0


## THE COCKPIT'S OWN SWORD (the Developer 2026-11-14: "I changed the alignments for the sword IN THIRD PERSON in pose studio ... that shouldnt have
## overwritten FIRST PERSON alignments"): the first-person blade used to be the machine's own, seen from the seat, so a new TSF or a third-person pose
## moved it off the cockpit's fists. It's now a hidden Kagerou's, the machine the cockpit's arms were laid out for, mirroring the machine's sword state:
## first person as it was, whatever the TSF or its poses. Never drawn; it only poses (_catch_up) when the sword's out. --fp-own-sword: the old way.
## ("grounded" / "legs_air" / "run_mode" too, 2026-11-15, the Developer: "jump mode first person with 2 swords out, the left sword wobbles like mad":
## without them the ghost thought it was running on the ground the whole flight, its walk cycle swinging the swords' arms.)
const FP_GHOST_STYLE := "k89"
const FP_GHOST_COPY := ["stance", "throttle", "stride", "grounded", "legs_air", "run_mode", "aim", "onehand", "sword_one_hand", "sword_hand", "sword_from", "hand_sword_two",
	"sword_act", "sword_var", "sword_u", "sword_seq", "sword_play", "sword_cut_r", "sword_scrape", "sword_kick", "sword_brace",
	"sword2_act", "sword2_var", "sword2_u", "sword2_seq", "sword2_cut_r", "sword2_brace", "sword2_scrape",
	"shield_side", "shield_block", "shield_broken", "shield_gone", "holster_arm", "_holster", "holster_to", "_rack_on", "grab_side", "grab_w", "grab_palm"]
var _fp_ghost: MechModel


## tests: --glance-test=<deg>@<s>: at <s> the machine is put 30 m off the nearest building's wall, flying at
## it at 100 m/s, <deg> off square on (0 straight in, 70 a shallow glance): the glancing-blow check.
var _glance_test := Vector2.INF


## --sd-hammer (tests): while a self-destruct is armed (yours, or an AI wingmate's), everything that
## can end a machine is thrown at it twice a second; it must still be standing when the blast comes.
var _sd_hammer := "--sd-hammer" in OS.get_cmdline_user_args()
var _sd_hammer_t := 0.0


## The 'ace' autopilot: flies the whole sortie like a good pilot, for recordings.
## Fast NOE up the highway (boost when cool), hops the Destroyer lines, drops into hover at
## the main herd and fights through to the Laser-class (cannons on them), then climbs clear of
## the bombers and watches.
var _ace_phase := "approach"
var _ace_target := Vector3.ZERO


## --realkeys: send the scheduled key events (see _real_keys) with the modifier flags a real
## keyboard sets, controls live, no autopilot.
var _rk_down := {}  # keycode -> true while held
var _rk_aim_pitch := _rk_aim_arg()
const SLIDE_DIRT_EVERY := 5  # frames between the slide's kicks of dirt (per foot)
const SLIDE_DIRT_COL := Color(0.42, 0.35, 0.26)
const SLIDE_DIRT_THROW := 0.2  # of the slide's speed, as Gore.rubble's push (its 0.3 of it, so ~3 m/s on at a 50 m/s plant: was 0.8, the clods' 16 m/s cap)
var _rk_pan := _rk_pan_arg()
var _rk_yaw := _rk_yaw_arg()  # (tests: --rk-yaw=<deg> holds the blade cursor that far round, + left)


static func _rk_pan_arg() -> PackedFloat32Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rk-pan="):
			var out := PackedFloat32Array()
			for seg in a.substr(9).split(","):  # (several: dx:t0:t1,dx:t0:t1; dx/dy:t0:t1 moves it up / down too, + down)
				var f := seg.split(":")
				out.append_array([float(f[0].get_slice("/", 0)), float(f[0].get_slice("/", 1)) if f[0].contains("/") else 0.0, float(f[1]), float(f[2])])
			return out
	return PackedFloat32Array()


static func _rk_yaw_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rk-yaw="):
			return deg_to_rad(float(a.substr(9)))
	return NAN


static func _rk_aim_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rk-aim="):
			return deg_to_rad(float(a.substr(9)))
	return NAN


var _il_last := ""
var _il_t := -1.0


## --auto=bankturn: NOE turn performance (bank-to-turn). Each case is set up at the same spot and
## speed with the roll put where the case wants it (past ROLL_LEVEL it holds), then a full left
## mouse turn (the commanded heading kept MAX_TURN_LEAD ahead) until the flight path has come
## round 180 degrees. BANKTURN lines: time to 180, the turn's diameter (across from the entry
## line), the speed out and the most height lost. --bt-speed=boost flies them on boost.
const _BT_CASES := [["swipe_level", 0.0, "swipe"], ["swipe_bank45", 45.0, "swipe"], ["swipe_bank70", 70.0, "swipe"], ["swipe_counter45", -45.0, "swipe"], ["lead_level", 0.0, "lead"], ["lead_bank45", 45.0, "lead"], ["lead_bank70", 70.0, "lead"], ["lead_counter45", -45.0, "lead"], ["bankonly45", 45.0, "none"], ["bankonly70", 70.0, "none"]]
var _bt := {}


## --auto=rollpath [--pivot-feet]: NOE, the machine held still 40 m up; from 2 s Q held for a full
## 360 degree roll. Logs the sensor eye's world position (as drawn) every 0.1 s and the most it
## strayed from where it started: rolling about the cockpit it should barely move. --pivot-feet
## forces the old pivot (about the feet) for the comparison.
var _rp := {}


## --auto=ram --ram=pole|tree[,km/h]: put the TSF on the road and drive it square into the
## nearest telegraph pole (or a big roadside tree) at that speed: on the legs at walking pace,
## NOE on boost when fast. Logs a STRIKE line (damage, parts, speed after).
var _ram_id := -1
var _ram_dir := Vector3.ZERO
var _ram_v := 0.0


## --auto=route --route=pad,alpha,bravo [--alt=40]: a zone tour through named places (Terrain.point),
## NOE at `alt` metres over the ground (boost on the long legs), circling the last one.
var _route: Array = []
var _route_alt := -1.0


## --auto=raze [--village=kamiyama] [--razekmh=250]: put the TSF 600 m short of a village and run
## it NOE at that speed, low, straight through the houses (strike log: STRIKE lines).
var _raze_dir := Vector3.ZERO
var _raze_v := 0.0


## --auto=shootbld [--village=kamiyama]: stand 140 m off a house near the village centre and fire
## into it (rifles, then the pintle cannons), then the next one.
var _sb_id := -1


## --auto=longshot [--range=1200]: stand off the biggest awake formation at about that range
## (stepping back as it comes on) and fire into its mass: rifles, the pintle cannons now and
## then, the aim swept across its front. "LONGSHOT" lines log the range and the kills.
var _ls_blob := -1
var _ls_log := 0.0


## --auto=apslug [--range=260] [--aimrand]: the 120 mm AP slugs. Stand off the biggest awake
## formation (rifles SAFE, pintles out) and put slugs down the longest column of BETA in reach
## (--aimrand: at any one, centre mass, as a pilot under pressure would). APSLUG lines (Weapons)
## log every BETA a slug goes through; APBAL lines are the dry-run balance against the old
## 15 m HE burst on the same BETA as they stand (aimed at random ones, and down the best columns).
var _ap_yaw := 0.0
var _ap_pick := 0.0
var _ap_bal := 0.0
var _ap_tp := Vector3.ZERO  # where the slugs are going (the --apcam looks across it)
var _ap_cam := "--apcam" in OS.get_cmdline_user_args()


## --auto=wrecks [--village=kamiyama]: every 4 s the next building kind (house, two-storey house,
## barn, shed, storehouse, silo, greenhouse, fence, hut, hall): the nearest one to the village and
## up to two more of that kind close by are knocked down sideways across the view, the TSF
## standing off it looking on (screenshots: --at=3,7,11,...).
var _wk_slot := -1


## --auto=shoottrees: stand 130 m off a dense stand of trees near the start and shoot it up: a
## sweep of 36 mm, then the 120 mm cannons too (TREES lines: how many are down).
var _st_aim := Vector3.ZERO
var _st_yaw := 0.0


## --auto=treetour: a repeatable look at the forests for before/after comparisons. 0-12 s NOE
## at 25 m over the densest stand of trees (100 m grid cell with the most), 250 km/h; 12-24 s
## held still 90 m up (under the laser ceiling), 1.5 km off, looking across the forest; 24-30 s standing
## at the forest edge looking in.
var _tt_c := Vector3.INF
var _tt_dir := Vector3.ZERO


## --auto=dtest (with --dlog): on foot in front of a Destroyer line. Faces the nearest one and
## fires, rifles and pintles in turn (its crest should shrug both off); when one charges in
## close, sidesteps hard (D + boost held), lets it thunder past, and keeps shooting its flank
## and rear as it overshoots and swings round (that should hurt). --dstand: it stands its ground.
## --daim=legs: aims low and wide at a front leg (Swarm.weak_point: that should hurt even from
## ahead); --daim=cycle: shield and legs in turn, 4 s each. Shield fire logs DHIT CREST, leg fire
## DHIT LEG + WEAKPOINT, flank/rear fire DHIT body.
var _dt_side := 0.0


## --auto=gfight [--gfight=stand|react|strafe]: on the legs among Grappler-class, never firing
## (with --grapplog: what each swipe and slam did). stand: holds still, facing the nearest one.
## react: the same, but when one within 30 m rears up for a slam it hops aside (Alt + A/D) and
## backs off. strafe: walks side to side (2.5 s each way), hopping aside every 1.2 s.
var _gf_side := 1.0
var _gf_hop := 0.0


## --auto=pounce [--pounce=stand|react|late|walk]: on the legs among Tank-class, never firing
## (with --tlog / --tshoot: the pounce numbers). stand: holds still, facing the nearest. react:
## 0.3 s after one within 85 m starts its crouch (the tell, seen) it hops aside (Alt + A/D).
## late: hops aside 0.15 s after one leaps at it (the leap seen). walk: walks side to side
## (3 s each way: a moving target for the leap's lead).
var _pc_seen := {}
var _pc_hop := 0.0
var _pc_side := 1.0


## --auto=bump [--bump=grappler|destroyer|tank]: on foot, runs at the nearest one of that kind
## (boost held the whole run in), and after each contact backs off for 3 s and goes again: the
## BODY lines say how hard it hit and what it did. tank: walks (no boost) through a pack of them.
var _bump_back := 0.0
var _bump_c: Dictionary = {}
var _bump_log := 0.0


## --auto=tsfbump: TSF-to-TSF collision. On the legs, walks into the nearest AI wingmate (no
## boost), and after each knock (a TSFBUMP line) backs off 2.5 s and goes again; at 9 s the
## same on boost (a harder shove). TSFBUMPTEST lines: the gap and both speeds every half second.
var _tb_back := 0.0
var _tb_seen := 0


## --auto=iff [--pin=2@7.5]: IFF fire inhibit. The machine (and wingmate 02, the one it sweeps
## across) is put ~350 m off the nearest Tank-class pack, standing (the Destroyer-class are
## killed off: not this test); from 1 s the triggers are held while the aim sweeps across 02:
## 1-3 s a sweep, 3-5 held on 02 (IFF HOLD: nothing fires), 5-7 sweeping, 7-8 off the trigger
## (pinned there with --pin), 8-11 held on 02 again (IFF OVERRIDE: firing, the clingers shot
## off), 11-14 sweeping. IFF lines on every change; IFFTEST every half second; IFFPERF at the end.
var _iff_w: Wingman = null


## Self-destruct / eject tests: walk into the BETA shooting, then (selfdestruct) K, K, J and
## walk toward them on foot; (sdstay) K, K and stay inside; (bailout) J as soon as the machine is
## crippled enough to allow it (pair with --break=...).
var _auto_keys := {}


## The showcase recording: fly NOE into the first wave, drop to the ground and fight, (with
## --panic/--down flags: a wingman breaks, you get knocked down) then, once downed and swarmed,
## self-destruct (K, K), eject (J) and walk out among the BETA on foot.
var _show_down_t := -1.0


## --auto=jumpctl: the jump-mode controls one after another, a JUMPCTL line per event.
var _jc := 0
var _jc_t := 0.0  # mission_t the step began
var _jc_mark := 0.0
var _jc_mark2 := 0.0
var _jc_flag := false
var _jc_flag2 := false
var _jc_peak := 0.0
var _jc_peak2 := 0.0
var _jc_vmax := 0.0
var _jc_pos := Vector3.ZERO
var _jc_legs := 0.0


## Autopilots hold Shift like a person would: a committed burn of a few seconds, a proper
## release, then boost again. Never flickering frame to frame.
const AUTO_BOOST_MIN_ON := 3.0
const AUTO_BOOST_MIN_OFF := 2.0
var _auto_boost := false
var _auto_boost_t := -100.0  # mission_t when the boost key last changed


# --- pipeline warm-up (scripts/warmup.gd) ---
var _warmed := false
var _views_synced := false  # _sync_views has set the world view's updates (the end of a loading-screen _ready leaves them)
var _loading := false  # the loading screen is up through _ready (LoadingScreen): the mission held still till the end


# --- profiling (prints with --prof) ---
var _prof_acc := {}
var _prof_t := 0.0
var _prof_frames := 0
var _profiling := "--prof" in OS.get_cmdline_user_args() or Hitch.on  # (--hitchlog: the frame pacing alone, without the modules' own reports)


## The DETAILED FPS counter (scripts/fps_counter.gd, Game.prof_detail): the mission's sections
## since it last asked, ms per frame, the costliest first (no printing; works without --prof).
var _prof_live := false
var _live_acc := {}
var _live_frames := 0


class _ProfMark extends Node:
	var physics := false
	var t := 0  # last time it ran
	var prev_t := 0  # (process: the time before that)
	var t0 := 0  # (physics: the first tick's time this frame)
	var frame := -1

	func _process(_d: float) -> void:
		if not physics:
			prev_t = t
			t = Time.get_ticks_usec()

	func _physics_process(_d: float) -> void:
		if physics:
			t = Time.get_ticks_usec()
			if frame != Engine.get_process_frames():
				frame = Engine.get_process_frames()
				t0 = t


var _marks: Array = []  # process first, process last, physics first, physics last
var _prof_span := Vector3.ZERO  # summed us this window: process pass, physics ticks, render + wait


# Frame pacing (--prof): wall time between frames, the worst frame of each 2 s window and what ran in it
# (the subsystems timed since the previous frame, the physics ticks it took), and a PERF summary at the end.
var _prof_cur := {}
var _prof_last_us := 0
var _prof_last_phys := 0
var _prof_worst_us := 0
var _prof_worst := ""
var _prof_slow := 0
var _prof_dts := PackedInt32Array()
var _prof_gpu := Vector2.ZERO  # GPU ms summed over the window: the window's own view, the world view
var _prof_pipes := 0  # pipeline compilations so far (all kinds)
var _prof_pipes_win := 0
var _cpu_quiet := Hitch.cpuprof and not "--prof" in OS.get_cmdline_user_args() and not Hitch.hitchlog
var _cpu_n := -1  # (--cpuprof) frames tallied since the warm-up (-1: not started)
var _cpu_span := Vector3.ZERO  # (--cpuprof) summed us: process pass, physics ticks, render + wait


# --proplog: propellant burn per flight mode (seconds in each, % burnt, %/min), every 60 s and at the end.
var _proplog := "--proplog" in OS.get_cmdline_user_args()
var _pm := {}
var _pm_t := 0.0


# --detail-ab (with --prof): the BETA's surface detail (swarm.gdshader, the global beta_detail_on)
# off and on in turns of DAB_N frames, the world view's GPU time averaged for each (the first
# frames after a flip left out: the timing lags), so its cost is read off the same fight.
# --look-ab: the same for the BETA's new look (the global beta_look: old "off", new "on").
# --mat-ab: the same for MATERIAL DETAIL (the global mat_detail: scripts/material_detail.gd).
var _detail_ab := "--detail-ab" in OS.get_cmdline_user_args() or "--look-ab" in OS.get_cmdline_user_args() or "--mat-ab" in OS.get_cmdline_user_args()
var _ab_param := "beta_look" if "--look-ab" in OS.get_cmdline_user_args() else ("mat_detail" if "--mat-ab" in OS.get_cmdline_user_args() else "beta_detail_on")
var _dab := [0.0, 0, 0.0, 0]  # off: sum ms, frames; on: sum ms, frames
var _dab_f := 0
const DAB_N := 20


var _summary_done := false


## --reload-at=<s> (a test flag): the mission reloads itself once, s seconds in (the session's second load of the same
## mission: what the caches kept across missions save; LOAD lines for both). --quit then counts from the reload.
static var _reload_at := _reload_arg()
static var _reloaded := false


static func _reload_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--reload-at="):
			return float(a.substr(12))
	return -1.0


## --screenlook-shots=DIR[@t] (a windowed run): the SCREEN LOOK comparison. The x5 optics come up
## a second before t; at t the game pauses (the same moment and camera for every picture) and
## each look is shot without the inset (DIR/look_<i>_<name>.png) and then with it
## (DIR/look_<i>_<name>_zoom.png); then the raw world view (DIR/feed_raw.png), and quit.
var _look_dir := ""
var _look_at := 10.0
var _look_state := 0


# --- the graphics presets' A/B bench (tests) ---
## --gfx-bench=low,native[@secs[@warmup]]: from `warmup` s into the mission (default 6) switch between
## the listed presets (or CUSTOM-free preset names only) every `secs` (default 6), the same scene
## for all of them, interleaved so the fight's growth hits each alike; the first 1.5 s after each
## switch isn't counted (pipelines, resizes). At the end (--quit): GFXBENCH <preset>: frames, mean
## frame time, fps, p95, p99, worst. With --gfx-bench-dir=DIR: one shot per preset (its first
## slice) and, after the last slice, the Esc menu's GRAPHICS page over the scene.
var _bench: Array = []
var _bench_slice := 6.0
var _bench_warm := 6.0
var _bench_dir := ""
var _bench_i := -1
var _bench_t0 := 0.0
var _bench_last := 0
var _bench_dts := {}  # preset -> Array of frame times (us)
var _bench_shot := {}
