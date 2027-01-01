class_name SeawallSite
extends Node3D
## THE SEAWALL's wall on the map (docs/missions/seawall_design.md): on a zone with a "wall" feature (data/zones/seawall.json,
## raised in the heights by scripts/zone_builder.gd _f_wall), its kit (tools/blender/seawall_kit.py: 100 m pieces, the
## walkway 66 m up, textured concrete) lined along the wall's line, each piece stretched to fit (<= 100 m), its sea face
## toward the feature's "sea" point.
##
## THE SEGMENTS (the Developer 2026-11-03: "give the concrete wall proper segments with hp"): every piece is a segment with
## its own HP (the feature's "hp", default 1000). damage(at, amount) hurts the segment nearest the point (within 90 m of
## its middle): it darkens as it goes (the instance colour: whole -> cracked -> crumbling) and at 0 it's BREACHED: its
## piece swaps for the breach (wall_breach.glb, Meshy's, fitted), its stretch of walkway no longer holds a TSF (top_at),
## and breached(i, at) fires. integrity() is the whole wall's share left (the HUD's bar, later). The host's to call; the
## clients' copy follows the mission's sync (later). --wall-damage-test hurts three segments by the middle at load.

##
## THE BETA AT THE WALL (the Developer 2026-11-03, the attack steps; swarm_pass, called by Swarm.update after its step and
## separation, native or not, so the C++ step is untouched; the host's):
##   BLOCKED      a standing segment is a barrier: a creature that ends a step inside it or past its sea face is set back
##                on the sea face, its closing speed given up. They pile up against it.
##   THROUGH      a breached segment lets them all through (its envelope is a low footing: no ridge to climb).
##   DESTROYERS   the first contact at speed is a RAM (RAM_DMG at full charge); after that, pressed against the face, a
##                HEADBUTT every BUTT_EVERY s. The one whose blow breaches a segment stays WEDGED in the hole (inert,
##                still killable), in a burst of dust (the anime's shot).
##   TANK-CLASS   CLIMB: held against the face CLIMB_S s, drawn rising up it, then over the top (on the walkway while
##                they're on it) and down the far side.
##   GRAPPLERS    and the rest: nothing to the wall; they wait at its foot for a breach.
##   FORT-CLASS   (each of FortClass.all, its own tick here) within ACID_R of a standing segment's sea face: its acid mist melts
##                it at ACID_DPS, a green mist where it hits.

signal breached(i: int, at: Vector3)
signal damaged(i: int, hp: float)

const RAM_DMG := 120.0  # (at full charge; a slow bump hits for less)
const RAM_V := 18.0  # m/s: a charge's speed at full
const BUTT_DMG := 20.0  # (10 till the playtest of 2026-11-06, #11: a blow you could see nothing come of)
const BUTT_BACK := 11.0  # m it backs off the face between blows (under CLIMB_REACH: still at the wall)
const BUTT_REAR := 3.5  # m its body rears up in the swing
const BUTT_STRIKE := 0.1  # (the last share of BUTT_EVERY: the lunge)
const RAM_SCAR := 44.0  # m across: a full charge's crater
const RAM_SCAR_H := 13.0
const BUTT_SCAR := 22.0
const BUTT_SCAR_H := 12.0
const GUN_BANG_DB := 5.0  # (#5: a punchy bang off Allies' cannon take)
const GUN_BANG_FALLOFF := 420.0
const TUBE_AMBIENT := 0.5  # (0.32 left the machine a flat grey: the Developer 2026-11-28 #1)
const BUTT_EVERY := 3.0
const CLIMB_S := 9.0
const CLIMB_CODE := 1000.0  # (added to a climber's lift for the shader: swarm.gdshader's "flat against the wall")
const CLIMB_REACH := 12.0  # m out from the face a Tank-class starts up it
const TANK_GUN_SEGS := 4  # (on the walkway: a living gun within this many segments either way draws it along to it)
## (the Developer's playtest 2026-12-05 #8, "tnaks move very slowly on walls": these were 9 / 14 m/s against the Tank-class's old 14 m/s
## run; the run went to 22.2 (2026-12-02) and its run cycle with it (swarm.gdshader plays it at the kind's speed, whatever it walks at),
## so on the walkway the legs ran at 80 km/h over 25-37 km/h of ground: a crawl. Now kept in the same share of the kind's speed.)
static var TANK_WALK_V := float(Swarm.KINDS["tank"]["speed"]) * 9.0 / 14.0  # m/s along the walkway (14.3 at 22.2)
const TANK_FALL_G := 24.0  # m/s/s: off the land side
const TANK_DRAW := 85.0  # m out from the face a Tank-class off its mass runs straight at the wall (inside ARC_PAD)
static var TANK_RUN_V := float(Swarm.KINDS["tank"]["speed"])  # (its run at the face: the kind's own)
const GUN_TEAR_R := 9.0  # m from a gun: at it, tearing it apart
const ACID_R := 90.0
const ACID_DPS := 45.0
var seg_n := PackedVector2Array()  # each segment's unit normal, toward the sea
var seg_a := PackedVector2Array()  # its ends (world xz)
var seg_b := PackedVector2Array()
var _acid_fx := 0.0
var _first := {}  # (the log: each kind's first contact)
var _log_on := "--wall-log" in OS.get_cmdline_user_args()  # (tests: every 10 s, the formations, the hunters, the wall)
var _log_t := 0.0

## THE WALL AS PREY (Allies' unit contract, as the defences' DefUnit): a target every TARGET_EVERY segments, just inside
## the sea face, so the BETA go at the wall (the swarm's own hunt) and press into it, where the barrier holds them and the
## Destroyer-class's blows land (swarm_pass: the only damage; the swarm's own hits, sized for TSFs, don't count).
## Exposed (Allies.swarm_targets takes it) only while a BETA formation is within EXPOSE_R. A formation that has halted
## within EXPOSE_R (engaged) is sent in: BREAK members a second broken off its mass to go at the wall (the swarm's own
## break-off reach is a pilot's, ACTIVE_R, and a formation halts at the wall's targets further out than that).
## Dead with its segment (a breach): the BETA go on through to what's behind.
class WallUnit extends RefCounted:
	var slot := 0
	var owner: Object
	var seg := 0
	var pos := Vector3.ZERO
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := true
	var targetable := true
	var radius := 30.0
	var threat := INF
	var exposed := false
	var no_cling := true  # (no Tank-class latches on: nothing to draw them on, nothing pins it: they press the wall instead)

	func ally_hit(_part: String, _amount: float, _kind: String) -> void:
		pass  # (the wall's damage is swarm_pass's: the rams and headbutts)

	func ally_latched(_count: int) -> void:
		pass

const TARGET_EVERY := 2
const EXPOSE_R := 350.0  # (a formation marches right up before the wall draws it: its hunters then stay inside the swarm's keep reach)
const BREAK := 6.0  # members a second sent in from a formation halted at the wall
const SEEN_BREAK_R := 420.0  # m: the cap full, a walled mass's members this near a pilot still come off (inside the swarm's crowded forget reach, 442 m)
const SEEN_EXTRA := 40  # ...this many over the swarm's cap at the most (and up to Swarm.MAX_ACTIVE whatever the pace's cap)
var _units: Array = []
var _reg := false
var _expose_t := 0.0

static var current: SeawallSite = null  # (the zone's wall, for the BETA and the mission: null on every other zone)

var quay_decks: Array[AABB] = []
var quay_min_z := INF

# (THE WALL'S ART by path, loaded as the wall is built: this script is in every mission, and preloaded here its 110 MB, 74 of it
# the launch tubes, was in memory on every map: perf 2026-12-24)
const SECTION := "res://assets/seawall/wall_section.glb"
const WALL_SHADER := preload("res://shaders/wall_section.gdshader")
const WALL_FACE := "res://assets/seawall/wall_face.png"
const WALL_TOP := "res://assets/seawall/concrete.png"
const WALL_DECALS := "res://assets/seawall/wall_decals.png"  # (the stencils and graffiti, tools/bake_wall_decals.py)
const BREACH := "res://assets/seawall/wall_breach.glb"
const TURRET := "res://assets/seawall/wall_turret.glb"
## THE WALL'S GUNS (2026-11-03: "heavy gun emplacements"; Tank-class "if they get over they start destroying gun emplacements"):
## a turret every 150 m on the walkway (every third of the old 25 / 75 m slots, 9 m in from the sea face; the Developer
## 2026-11-04: "way too many turrets on the wall imo, id reduce to a third"), each firing a heavy shell at the
## BETA on the beach in front of it every GUN_EVERY s (Swarm.splash_hit: the host's; every machine sees the burst). Wrecked
## by a Tank-class that's climbed onto the walkway beside it for GUN_WRECK_S, by its segment's breach, or by a Heavy
## Laser-class's burn.
## (the Developer 2026-11-05: "their behavior should be slow firing autocannon / cannon rounds ... long range but kinda
## slow firing rate"): one cannon round each every GUN_EVERY s out to GUN_R, a tracer to where it's aimed, the burst there
## its flight time later (GUN_SHELL_V): at the nearest BETA off its mass on the sea side, else into a mass on the beach
## (Swarm.mass_strike). The turrets face the sea (the model's barrel is its +z: turned round, _guns_build).
const GUN_EVERY := Vector2(5.0, 8.0)
const GUN_R := 2000.0
const GUN_ARC := 0.82  # (cos of the turret's traverse each way off straight out to sea: ~35 deg)
const GUN_SPLASH := 5.0
const GUN_DMG := 8.0  # (suppressing fire: 70 with a 14 m burst cut a whole landfall to nothing on the beach)
const GUN_SCATTER := 18.0  # m at GUN_R (less nearer)
const GUN_SHELL_V := 650.0
## THE LAY (the Developer's playtest 2026-12-05 #2, "check the turret guns actually shoot out their barrels properly, have inclination
## declination etc."): the turret stood fixed, its barrel level out to sea, and its rounds left from 9.5 m behind its back (the muzzle's z
## was given the half turn a second time) for wherever they were aimed, up to 35 deg off the barrel's line and 30 deg under it. Now each
## traverses on its housing's middle (GUN_PIVOT) and the barrel elevates on its trunnion (GUN_TRUNNION) to where its next round goes, at
## GUN_SLEW deg/s, and the round leaves the barrel's tip once it's laid (GUN_LAY_MAX s at most). All in the model's frame (its barrel +z).
const GUN_MUZZLE := Vector3(0.32, 7.85, 9.3)  # (the barrel's tip)
const GUN_PIVOT := Vector3(-0.1, 0.0, -2.45)  # (the housing's middle, what it turns on)
const GUN_TRUNNION := Vector3(0.32, 7.85, 2.9)  # (the barrel's breech end in the mantle)
const GUN_SLEW := 25.0  # deg/s
const GUN_TRAV := 45.0  # deg either way off straight out to sea
const GUN_ELEV := Vector2(-55.0, 15.0)  # deg: depression (the beach under the face), elevation
const GUN_LAY_MAX := 3.0
var _gun_lay := PackedFloat32Array()  # per gun: yaw, pitch (rad), as laid now
var _gun_want := PackedFloat32Array()  # per gun: yaw, pitch wanted
var _gun_due: Array = []  # per gun: where its next round goes once laid (INF: none waiting)
var _gun_due_t := PackedFloat32Array()
var _gun_c := PackedVector3Array()  # per gun: its housing's middle (world), the solid's (_gun_push)
var _shells: Array = []  # [t, at, dir, host]: rounds in flight (the burst at t)
var _shell_clock := 0.0
const GUN_WRECK_S := 14.0  # (5 till the Developer 2026-11-08: "tanks destroy turrets a little slower")
## ON THE GUN (the Developer's playtest 2026-11-09, "tanks need to climb onto turrets and visibly eat them r pull on them with arms"): a Tank-class at a
## gun goes up it, GUN_UP_S s to its place (a third of them each: on the top, flat on the housing high, flat on it low: GUN_SPOTS, [m out from the gun's
## middle, m up it, flat to it], the model's cone 6.5 m wide at the foot, 12 m high), drawn tearing at it (Swarm's feeding, its "feed" mark); the gun rocks and leans
## as they work (_maul_tick, the share of GUN_WRECK_S gone), sparks and dust and metal groaning.
const GUN_UP_S := 2.2
const GUN_SPOTS := [[3.2, 9.2, false], [5.0, 8.4, true], [7.4, 3.4, true]]
const GUN_MAUL_R := 900.0  # m from the pilot: further off the rocking isn't drawn
var _mauled := {}  # gun -> [_clock when last worked at, share 0..1, s to its next sparks]
var gun_pos := PackedVector3Array()
var gun_alive := PackedByteArray()
var _gun_t := PackedFloat32Array()
var _gun_parts: Array = []  # [MultiMesh, local transform]
const TURRET_WRECK := "res://assets/seawall/turret_wreck.glb"
var _wreck_parts: Array = []  # (the same for the wrecks: assets/seawall/turret_wreck.glb, an instance only once that gun's wrecked: _wreck_slot)
var _gun_xf: Array = []
var _gun_seg := PackedInt32Array()  # (the segment each gun stands on)
var _seg_guns := {}  # segment -> [its guns' indices] (and its vehicles' posts: index _ngun on)
## THE WALKWAY'S ARMOUR (the Developer 2026-12-05: half the guns, one every 300 m, the army's tanks and IFVs parked in the slots between, firing
## down over the edge at the beach): Allies' own mbt / ifv (scripts/allies_units.gd: its guns, its rounds cut by the wall, its dead zone under
## the edge: "_dz"), POST_IN m in from the sea edge, facing out. Each is a "gun" to the wall passes (index _ngun on in gun_pos / gun_alive): a
## Tank-class that goes at one and reaches it clings to it (Swarm._latch_on, as on a vehicle anywhere: Allies' gnaw, the clingers drawn on it,
## let go alive when it's wrecked), up to POST_CLING; more come while there's room. An MBT lasts longer than an IFV (its hp and armour).
const POST_EVERY := 6  # (the 50 m slots: a gun at slot 1, a vehicle at POST_SLOT, every POST_EVERY: 300 m apart each)
const POST_SLOT := 4
const POST_IN := 5.0  # m in from the sea edge to the hull's middle (an MBT's 4.6 m round: its nose at the edge)
const POST_TYPES := ["mbt", "ifv"]
const POST_CLING := 6  # (Allies.CLING_SPOTS: what's drawn on it)
var _ngun := 0
var _post_seg := PackedInt32Array()
var _post_yaw := PackedFloat32Array()
var _post_type: Array = []
var _post_unit: Array = []  # post -> its Allies.Unit (empty till spawned, _posts_tick)
var _post_hot := false  # (a Tank-class at a post, not on it yet: _posts_latch)
var _post_t := 0.0
const DFx := preload("res://scripts/defence_fx.gd")
var _sfx = null  # (the guns' tracers: a DefenceFx of the wall's own)
const DAMAGED := Color(0.5, 0.46, 0.42)  # (the instance colour at 0 HP: soot, wet and grime over the concrete)
const CASEMATE := "res://assets/seawall/casemate.glb"
## THE BLUFFS' CASEMATES (2026-11-03, "D day style"): over each of the zone's "defences" positions (the army's guns there,
## scripts/defences.gd, are infantry scale and vanish on the bluffs), a TSF-scale concrete casemate
## (tools/blender/seawall_casemate.py), facing its "facing", sized by what it holds; none over rockets and mortars.
const CASE_K := {"strongpoint": 1.0, "heavy_battery": 1.1, "heavy": 0.95, "bunker": 0.8, "pillbox": 0.6, "autocannon": 0.65}
const L := 100.0
const CELL := 250.0  # (the walkway's segments bucketed for top_at)
var _top := 66.0
var _hw := 20.0
var _grid := {}  # Vector2i -> [[a, b, segment], ...]
var seg_xf: Array[Transform3D] = []  # each segment's piece
var seg_mid := PackedVector3Array()  # its middle, world (on the walkway)
var seg_hp := PackedFloat32Array()
var seg_max := 1000.0
var seg_broken := PackedByteArray()
var _mm: MultiMesh  # the whole pieces
## The breaches: an instance each only once its segment breaks (_broken_at). All 136 of them, hidden in a zero basis, were 816k triangles
## for the graphics card to work through every frame at every setting, a third of a POTATO frame's (perf 2027-01-01).
var _mm_b: MultiMesh
var _b_slot := {}  # segment -> its instance in _mm_b
var _wreck_slot := {}  # gun -> its instance in _wreck_parts' MultiMeshes
var _all_hidden := OS.get_cmdline_user_args().has("--wall-hidden")  # (tests, A/B: every breach and wreck drawn from the start, as before)


const GALLERY := "res://assets/seawall/launch_tubes.glb"
## THE LAUNCH TUBES (v4, the Developer 2026-11-08: "a solo tunnel look, with some kind of catapault platform propelling you
## forward, quite long, a door at the far end that opens as you rapidly get closer", "abit more cylindrical ... with a
## cylindrical end", "nice and long too"; tools/blender/seawall_tubes.py, these its sizes): four round bores TUBE_LEN m into
## the east mountain, under the heightmap's hill. Inside one the floor is the tube's (tunnel_at: Terrain.ground and the AI's
## decked ground ask it, so the mountain's surface over it never counts; on the catapult's sled, its top), a body's kept in its
## bore (_tube_push). THE SEQUENCE (tube_seq: the lights, beacons, klaxon) before the catapult runs a TSF down its bore on the
## sled; the round blast door at the mouth opens as it comes (_tube_seq_tick), and out of the portal (StorySortie "catapult").
const TUBE_LEN := 1400.0
const TUBE_BH := 23.0  # (the crown over the deck)
const TUBE_ROW_DY := 40.0  # (EIGHT BORES, the Developer 2026-11-08: "a face for 8 tubes ... 4 and a row of 4 beneath": the upper row's deck over the lower's; the flight's own four are the upper row)
const TUBE_PITCH := 30.0
const TUBE_HALF := 68.0  # (the four bores' outside, and some)
const TUBE_ROOM := 7.6  # (a bore's deck either side of its middle a body keeps to)
const TUBE_R := 13.0  # (a bore's radius)
const TUBE_START := 1340.0  # (the flight's spot: the sleds)
const TUBE_DOOR_Z := -9.6  # (the round blast doors, flush in the cliff's face)
const TUBE_DOOR_OPEN := 320.0  # (they open with the shuttle this far off: at speed, ~2 s out)
const SLED_TOP := 1.7
const SLED_STOP := 20.0  # (the sled's arrested just behind the door; the machine flies on)
const TUBE_SEQ := preload("res://shaders/tube_seq.gdshader")
const TUBE_LIT := ["tube_strip", "tube_lamp", "panel_light", "lamp_red", "lamp_amber"]  # (emissive: left shaded, they glow)
const TUBE_TINT := {"tube_wall": Color(0.86, 0.88, 0.92), "tube_pillar": Color(0.78, 0.8, 0.84), "tube_floor": Color(0.84, 0.84, 0.83),
	"tube_steel": Color(0.72, 0.74, 0.74), "door": Color(0.6, 0.62, 0.62), "tube_grating": Color(0.9, 0.9, 0.92),
	"pipe_yellow": Color(0.66, 0.54, 0.24), "pipe_red": Color(0.5, 0.17, 0.13), "pipe_grey": Color(0.5, 0.53, 0.56)}
const TUBE_DOOR := 1.4  # (the back's end wall, its frame ring)
static var tube_o := Vector3.INF  # the portal's mouth line's middle, on the floor (world)
static var tube_in := Vector2.ZERO  # the way in (world xz, unit)
static var tube_lat := Vector2.ZERO  # across (world xz, unit)
## THE LAUNCH KIND (the Developer 2026-12-04: "id like to go back to the basic rectangular box hanger and a quicker sequecne, the
## tubes can go to a space mission one day in the future"): what stands at the zone's "gallery" site. "hangar": THE BOX HANGAR
## (scripts/seawall_hangar.gd), THE SEAWALL's own now; "tube": the launch tubes below, kept whole behind this switch (the
## sortie's start variant "farp", the debug scenes seawall_tube_launch / seawall_tubes). Set before the zone's built
## (launch_set: main.gd from the mission, DebugScenes from a preview's "launch"); `hangar`: the box hangar is what's there.
static var launch_kind := "hangar"
static var hangar := false


static func launch_set(kind: String) -> void:
	launch_kind = kind if kind in ["hangar", "tube"] else "hangar"
	hangar = launch_kind == "hangar" and tube_o != Vector3.INF


## The launch kind a mission asks for: its own "launch", else by its sortie's start variant ("farp": the tubes), else the hangar.
static func launch_of(md: Dictionary) -> String:
	if md.has("launch"):
		return String(md["launch"])
	var pick := String((md.get("sortie_roll", {}) as Dictionary).get("picks", {}).get("start", ""))
	return "tube" if pick == "farp" else "hangar"


## The zone's tubes (its "gallery" feature) read as the zone loads (Terrain.set_zone): none, INF.
static func tubes_load(zd: Dictionary) -> void:
	tube_o = Vector3.INF
	for f in zd.get("features", []):
		if String(f.get("type", "")) == "gallery" and f.has("level"):
			var out := deg_to_rad(float(f.get("yaw", 90.0)))
			tube_o = Vector3(float(f["c"][0]), float(f["level"]), float(f["c"][1]))
			tube_in = -Vector2(sin(out), -cos(out))
			tube_lat = Vector2(-tube_in.y, tube_in.x)
	hangar = launch_kind == "hangar" and tube_o != Vector3.INF


## Inside the tubes' volume at (x, z) with feet at y (INF: whatever height, placing a machine): the floor's height; else -INF.
static func tunnel_at(x: float, z: float, y := INF) -> float:
	if tube_o == Vector3.INF:
		return -INF
	if hangar:
		return SeawallHangar.floor_at(x, z, y)  # (THE BOX HANGAR in the tubes' place: its one floor)
	var rx := x - tube_o.x
	var rz := z - tube_o.z
	var d := rx * tube_in.x + rz * tube_in.y
	if d < -1.0 or d > TUBE_LEN:
		return -INF
	if absf(rx * tube_lat.x + rz * tube_lat.y) > TUBE_HALF:
		return -INF
	if y != INF and y > tube_o.y + TUBE_ROW_DY + TUBE_BH + 12.0:
		return -INF  # (up on the hill over them)
	var row := tube_row(y)
	var fl := tube_o.y + TUBE_ROW_DY * row
	var l := rx * tube_lat.x + rz * tube_lat.y
	var k := _tube_k(l)
	var sd: float = _sled_d[k + 4 * row]
	if absf(d - sd) < 5.5 and absf(l + (k - 1.5) * TUBE_PITCH) < 3.4:
		return fl + SLED_TOP  # (stood on the catapult's sled)
	return fl


## The bore (0-3, the model's order) at l across the tubes. (The model's +x is the world's -tube_lat: read straight, the shuttle that ran
## was the bore next door's, the Developer 2026-11-08: "the catapult doesnt actually move with us".)
static func _tube_k(l: float) -> int:
	return clampi(roundi(-l / TUBE_PITCH + 1.5), 0, 3)


## Which row of bores a body with its feet at y is in (INF, placing one: the upper, the flight's).
static func tube_row(y: float) -> int:
	return 1 if y == INF or y > tube_o.y + TUBE_ROW_DY - 8.0 else 0


## A body (feet at p, this radius) in the tubes kept inside its bore: off the walls between and the blast door at the back.
static func _tube_push(p: Vector3, radius: float) -> Vector3:
	if hangar:
		return Vector3.ZERO  # (THE BOX HANGAR: its walls and roof are Props' solids, SeawallHangar.build)
	if tube_o == Vector3.INF or p.y > tube_o.y + TUBE_ROW_DY + TUBE_BH + 4.0 or p.y < tube_o.y - 10.0:
		return Vector3.ZERO
	if p.y > tube_o.y + TUBE_BH + 4.0 and p.y < tube_o.y + TUBE_ROW_DY - 8.0:
		return Vector3.ZERO  # (in the rock between the rows: nothing to keep it in)
	var rx := p.x - tube_o.x
	var rz := p.z - tube_o.z
	var d := rx * tube_in.x + rz * tube_in.y
	if d < 0.0 or d > TUBE_LEN + radius:
		return Vector3.ZERO
	var l := rx * tube_lat.x + rz * tube_lat.y
	if absf(l) > TUBE_HALF + radius:
		return Vector3.ZERO
	var k := clampi(roundi(l / TUBE_PITCH + 1.5), 0, 3)
	var cx := (k - 1.5) * TUBE_PITCH
	var room := maxf(TUBE_ROOM - radius * 0.5, 1.0)  # (its bore's deck: the round walls close over it)
	var push := Vector2.ZERO
	if l - cx > room:
		push -= tube_lat * (l - cx - room)
	elif cx - l > room:
		push += tube_lat * (cx - l - room)
	var back := TUBE_LEN - TUBE_DOOR - radius
	if d > back:
		push -= tube_in * (d - back)
	return Vector3(push.x, 0.0, push.y)
const LIFT_DECK := "res://assets/seawall/lift_deck.glb"
const LIFT_PLAT := "res://assets/seawall/lift_platform.glb"
## THE LIFT (the Developer 2026-11-03: "an elevator ... would in theory raise and lower down to a fortified hangar type area
## for refuels"; "keep polishing ... do all"): the lift pad is a fortified tower on the east mountain's top
## (tools/blender/seawall_lift.py: these sizes are its H / P / G / I / W / SLAB). Its roof is the landing deck: the platform
## flush in the roof ring. The reloading frame (Resupply) rides on the platform: a TSF standing in a bay up top takes
## the platform down LIFT_H m into the hangar (LIFT_V m/s, after LIFT_WAIT s), the frame's arms only clamp once it's down
## (Resupply.lift), and when no bay is still busy it rises again with whoever's on it. The roof ring and the platform are
## Terrain.deck floors (top_at: the ring only for a body up at its level, so one in the hangar walks under it); the walls
## and the ring's slab are solids (Game.props.solids), the shaft open above the platform.
const LIFT_H := 430.0  # (the deck on the mountain's summit over the hangar floor: tools/blender/seawall_lift.py H; 36 till 2026-11-06)
const LIFT_HALL := 36.0  # the hangar's ceiling; the shaft's lining above it
const LIFT_APRON := 130.0  # the summit deck's half-size
const LIFT_P := 38.0
const LIFT_S := 39.5
const LIFT_I := 52.0
const LIFT_O := 58.0
const LIFT_SLAB := 4.0
const LIFT_DOOR := Vector3(38.0, 52.0, 14.0)  # the east wall's trucks' door: z from, z to, height
const LIFT_REST := 1.3  # the platform's top over the hangar floor, down
const LIFT_V := 26.0  # (16 s in the shaft)
const LIFT_WAIT := 1.5
static var lift_c := Vector3.INF  # the hangar floor's middle (world)
static var lift_y := LIFT_H  # the platform's top over the hangar floor
static var _lift_plat: Node3D
static var _lift_light: OmniLight3D
var _lift_t := 0.0  # s a bay's been busy (or idle) toward the next move
var _lift_dir := 0  # -1 going down, 1 going up, 0 stopped


static func attach(props: Node3D) -> void:
	for f in Terrain.zone_data.get("features", []):
		if String(f.get("type", "")) == "lift_deck":
			# THE LIFT PAD's elevator deck (tools/blender/seawall_lift.py) on the post's level ground; the frame stands on it.
			var ld: Node3D = (load(LIFT_DECK) as PackedScene).instantiate()
			var lc := Vector2(float(f["c"][0]), float(f["c"][1]))
			lift_c = Vector3(lc.x, Terrain.height(lc.x, lc.y), lc.y)
			lift_y = LIFT_H
			ld.position = lift_c  # (axis-aligned: the feature's yaw is 0; the solids and top_at assume it)
			props.add_child(ld)
			_lift_plat = (load(LIFT_PLAT) as PackedScene).instantiate()
			_lift_plat.position = Vector3(0.0, lift_y, 0.0)
			ld.add_child(_lift_plat)
			_lift_light = OmniLight3D.new()  # (the hall's light: no shadow)
			_lift_light.position = Vector3(0.0, 22.0, 0.0)
			_lift_light.omni_range = 56.0  # (inside the walls: no shadow, so nothing outside or on the platform's top up)
			_lift_light.light_energy = 1.8
			_lift_light.visible = false  # (only with the platform down the shaft: _lift_tick)
			_lift_light.light_color = Color(1.0, 0.9, 0.75)
			_lift_light.shadow_enabled = false
			ld.add_child(_lift_light)
			# (THE FLOODLIGHTS, 2026-11-05: the two lattice masts' lamp heads (tools/blender/seawall_lift.py mast) light the deck
			# for real: a spot each aimed in at the shaft, no shadow, the deck's pools of light at dusk and in rain)
			for mxz in [Vector2(-42.0, 54.0), Vector2(42.0, -54.0)]:
				var sp := SpotLight3D.new()
				sp.position = Vector3(mxz.x, LIFT_H + 27.0, mxz.y)
				sp.light_color = Color(1.0, 0.95, 0.85)
				sp.light_energy = 6.0
				sp.spot_range = 130.0
				sp.spot_angle = 38.0
				sp.spot_attenuation = 0.6
				sp.shadow_enabled = false
				ld.add_child(sp)
				sp.look_at_from_position(sp.position, Vector3(mxz.x * 0.25, LIFT_H, mxz.y * 0.25), Vector3.UP)
			if "solids" in props:
				var c := lift_c
				var top := LIFT_H - 0.5  # (flush with the deck: the summit deck runs on round it, walked across)
				for b in [[-LIFT_O, LIFT_O, -LIFT_O, -LIFT_I], [-LIFT_O, LIFT_O, LIFT_I, LIFT_O], [-LIFT_O, -LIFT_I, -LIFT_I, LIFT_I],
						[LIFT_I, LIFT_O, -LIFT_I, LIFT_DOOR.x]]:
					props.solids.append(AABB(c + Vector3(b[0], -10.0, b[2]), Vector3(b[1] - b[0], top + 10.0, b[3] - b[2])))
				props.solids.append(AABB(c + Vector3(LIFT_I, LIFT_DOOR.z, LIFT_DOOR.x), Vector3(LIFT_O - LIFT_I, top - LIFT_DOOR.z, LIFT_DOOR.y - LIFT_DOOR.x)))
				# (the roof ring's slab: a TSF in the hangar can't rise through it, only up the shaft)
				for b in [[-LIFT_I, LIFT_I, -LIFT_I, -LIFT_S], [-LIFT_I, LIFT_I, LIFT_S, LIFT_I], [-LIFT_I, -LIFT_S, -LIFT_S, LIFT_S], [LIFT_S, LIFT_I, -LIFT_S, LIFT_S]]:
					props.solids.append(AABB(c + Vector3(b[0], LIFT_HALL, b[2]), Vector3(b[1] - b[0], LIFT_H - LIFT_HALL - 0.5, b[3] - b[2])))  # (the ring's slab and the shaft's lining under it)
		if String(f.get("type", "")) == "gallery":
			# THE LAUNCH GALLERY (tools/blender/seawall_tubes.py): set into the mountain at the zone's cut, its mouth at "c"
			# facing "yaw" (0 north, 90 east: the way out); collision: its walls and roof as solids round the tunnel.
			if launch_kind == "hangar":
				SeawallHangar.build(props, f)  # (THE BOX HANGAR at the same site instead: the launch kind's switch)
				continue
			var g: Node3D = (load(GALLERY) as PackedScene).instantiate()
			var c := Vector2(float(f["c"][0]), float(f["c"][1]))
			var out := deg_to_rad(float(f.get("yaw", 90.0)))
			var fwd := Vector2(sin(out), -cos(out))  # (the way out, world xz)
			g.position = Vector3(c.x, float(f.get("level", Terrain.height(c.x, c.y))), c.y)
			g.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.y), 0.0)  # (the model's -z: out of its mouth)
			# (inside the mountain no distance fog: it tinted the whole hall the sky's colour; the portal's own concrete keeps it)
			for mi in g.find_children("*", "MeshInstance3D", true, false):
				var mesh: Mesh = (mi as MeshInstance3D).mesh
				for si in mesh.get_surface_count():
					var mat := mesh.surface_get_material(si)
					if mat is BaseMaterial3D and mat.resource_name in ["portal", "portal_frame", "door_metal"]:
						# (the outcrop reads light whatever the hour: the sea face is often in its own shadow, the Developer 2026-11-08 "a proper light concrete")
						var pm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						pm.emission_enabled = true
						pm.emission = Color.BLACK  # (white here is ADDED to the texture: a flat glow over everything)
						pm.emission_texture = pm.albedo_texture
						if mat.resource_name == "door_metal":  # (the sky's sheen was a flat grey over the dark steel, the same as the concrete's: none, so its own paint and plates read)
							pm.metallic_specular = 0.0
							pm.roughness = 1.0
						pm.emission_energy_multiplier = {"portal": 0.22, "portal_frame": 0.55, "door_metal": 1.6}[mat.resource_name]  # (the Developer 2026-11-08: "a bit too bright now"; the frame's and the doors' textures are darker, so lifted a little more)
						(mi as MeshInstance3D).set_surface_override_material(si, pm)
					if mat is BaseMaterial3D and not (mat.resource_name in ["concrete", "portal", "portal_frame", "door_metal"]):
						var mm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						mm.disable_fog = true
						if TUBE_TINT.has(mat.resource_name):
							mm.albedo_color = TUBE_TINT[mat.resource_name]  # (inside the mountain: the textures dimmed, the reference's blue-grey gloom)
						if not (mat.resource_name in TUBE_LIT):
							# (the hall's own light, baked into its vertex colours: tools/blender/seawall_tubes.py bake_light. Not the
							# sky's or the sun's: a sunset turned the whole inside of the mountain orange)
							mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
							mm.vertex_color_use_as_albedo = true
						(mi as MeshInstance3D).set_surface_override_material(si, mm)
			props.add_child(g)
			_tube_fit(g)
			# (THE FACE LIT: GPT's critique 2026-11-08, "pools, not white dots": five shadowless spots from under the lintel washing
			# down the face, so it reads at dusk and in rain; the face faces the sea, often in its own shadow)
			for k in 5:
				var fl := SpotLight3D.new()
				fl.position = Vector3(-64.0 + 32.0 * k, 77.0, -13.0)
				fl.light_color = Color(1.0, 0.93, 0.8)
				fl.light_energy = 1.2
				fl.spot_range = 150.0
				fl.spot_angle = 34.0
				fl.spot_attenuation = 0.8
				fl.shadow_enabled = false
				fl.transform = Transform3D(Basis.looking_at(Vector3(0.0, -108.0, 9.0), Vector3.FORWARD), fl.position)  # (local: down the face)
				g.add_child(fl)
	# Keep one deck, collision grid and damage index across parallel lines.
	var lines: Array = []
	for f in Terrain.zone_data.get("features", []):
		if String(f.get("type", "")) == "wall":
			lines.append(f)
	if not lines.is_empty():
		var s := SeawallSite.new()
		s.name = "SeawallSite"
		props.add_child(s)
		s._build(lines)
		s._casemates(props)
		current = s
		Terrain.deck = s
	SeawallTowers.attach(props)  # (the ridges' batteries, radars and relay masts: scripts/seawall_towers.gd)


func _ready() -> void:
	Net.fx.connect(_on_fx)
	# (the wall's scars and their smoke and chips, made now, in the load, under main's warm-up sweep: on the first Destroyer-class's
	# ram they were built, and their pipelines compiled, on that frame: the Developer's playtest 2026-11-28 #2, "big fps hitch", 1031 ms
	# at T+0:42 on "the first destroyer at the wall")
	if _scars == null:
		_scar_setup()
	if _sfx == null:
		_sfx = DFx.new()
		add_child(_sfx)


func _exit_tree() -> void:
	if HeavyLaser.ship_src == self:
		HeavyLaser.ship_src = null
	if Terrain.deck == self:
		Terrain.deck = null
	if current == self:
		current = null
	lift_c = Vector3.INF
	_lift_plat = null
	_lift_light = null


## THE WALKWAY (Terrain.deck): its height at (x, z), world, within the walkway's half-width of the wall's line and on a
## segment still standing; -INF off it. (The heightmap's envelope under it is lower and narrower: the concrete hides it.)
func top_at(x: float, z: float, y := INF) -> float:
	if not quay_decks.is_empty() and z >= quay_min_z:
		for box in quay_decks:
			if x >= box.position.x and x <= box.end.x and z >= box.position.z and z <= box.end.z:
				return box.end.y
	if lift_c != Vector3.INF:
		var lx := absf(x - lift_c.x)
		var lz := absf(z - lift_c.z)
		if lx < LIFT_S and lz < LIFT_S:
			return lift_c.y + lift_y  # (the platform, wherever it is)
		if lx < LIFT_APRON and lz < LIFT_APRON and y > lift_c.y + LIFT_H - 8.0:
			return lift_c.y + LIFT_H  # (the roof ring and the walls' tops: for a body up at their level)
	var p := Vector2(x, z)
	for seg in _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var a: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_squared_to(a + ab * t) < _hw * _hw and seg_broken[int(seg[2])] == 0:
			return _top if y >= _top - WALL_STEP else -INF  # (only for a body up at its level: one at the foot walks into the face, collide())
	if not ramps.is_empty():
		var rh := ramp_h(x, z)
		if rh > -INF and y >= rh - WALL_STEP:
			return rh  # (THE RAMPS: for a body on them, or a look ahead)
	if y != INF and y > 10.0 and Game.props != null:
		return Game.props.roof_at(x, z, y)  # (THE ROOFS: the tallest flats carry a machine)
	return -INF


## THE WALL AS A SOLID (the Developer 2026-11-05: "the wall is very buggy with collision ... Needs proper collision
## modelling"): a body (feet at p, this radius) below the walkway inside a standing segment's 60 m of concrete is pushed
## straight back out of the nearer face; up on the walkway, or in a breach, nothing. Props.collide asks it, so the
## player's TSF, the wingmen's and a pilot on foot all meet the same wall. Returns the push-out, or ZERO.
const WALL_STEP := 4.0  # m under the walkway's top a body still steps up onto it
func collide(p: Vector3, radius: float) -> Vector3:
	var tp := _tube_push(p, radius)
	if tp != Vector3.ZERO:
		return tp
	if not ramps.is_empty():
		var rp := _ramp_push(p, radius)
		if rp != Vector3.ZERO:
			return rp
	if p.y >= _top - WALL_STEP:
		return _gun_push(p, radius) if p.y < _top + GUN_SOLID_H else Vector3.ZERO
	var cell = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)))
	if cell == null:
		return Vector3.ZERO
	var p2 := Vector2(p.x, p.z)
	var r := _hw + radius
	var best := Vector2.ZERO
	var bd := 0.0
	for seg in cell:
		var si := int(seg[2])
		if seg_broken[si] != 0:
			continue
		var a: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - a
		var tu := (p2 - a).dot(ab) / ab.length_squared()
		if tu < 0.0 or tu > 1.0:
			continue  # (square ends, not rounded: a cap bulged 30 m into a breach's gap; the next segment covers its own run)
		var off := p2 - (a + ab * tu)
		var d := off.length()
		if d >= r or r - d <= bd:
			continue
		bd = r - d
		best = off / d if d > 0.01 else seg_n[si]
	if bd <= 0.0:
		return Vector3.ZERO
	return Vector3(best.x, 0.0, best.y) * bd


## THE GUNS AS SOLIDS (the Developer's playtest 2026-12-05 #9, "gun turrets have no collision with TSF"): a body up on the walkway
## below a gun's top, inside its housing (a GUN_SOLID_R round on its middle, GUN_PIVOT), is pushed straight back out. A wreck as well,
## while its segment stands.
const GUN_SOLID_R := 5.5
const GUN_SOLID_H := 12.0
func _gun_push(p: Vector3, radius: float) -> Vector3:
	var cell = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)))
	if cell == null:
		return Vector3.ZERO
	var r := GUN_SOLID_R + radius
	for seg in cell:
		var si := int(seg[2])
		if seg_broken[si] != 0:
			continue
		for g in _seg_guns.get(si, []):
			if g >= _ngun:
				continue  # (a vehicle's post: no housing)
			var c := _gun_c[g]
			var off := Vector2(p.x - c.x, p.z - c.z)
			var d := off.length()
			if d < r:
				var nn := off / d if d > 0.01 else seg_n[si]
				return Vector3(nn.x, 0.0, nn.y) * (r - d)
	return Vector3.ZERO


## Hurt the segment nearest `at` (world; within 90 m of its middle) by `amount`. Returns its index, -1 if none.
func damage(at: Vector3, amount: float) -> int:
	var best := -1
	var bd := 90.0 * 90.0
	for i in seg_mid.size():
		var d := Vector2(seg_mid[i].x - at.x, seg_mid[i].z - at.z).length_squared()
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		hurt(best, amount)
	return best


## Hurt segment i by `amount` (by: the creature that did it, if one: a Destroyer-class's breaching blow wedges it in the
## hole). True if this blow breached it.
## THE WALL HOLDS (the story's "wall_breakable" false: THE SEAWALL's HOLD, DIVERT and BACK; 2026-11-05 audit: a pack of
## Destroyer-class headbutted a segment through 4 minutes into THE HOLD, skipping the divert, THE SURGE and the evacuation
## order; the Developer: "leave it until things are looking dire as the mission starts casual defence"): a segment is
## cracked down to HOLD_FLOOR of its HP at worst, never through, till THE SURGE lets it go (or a forced breach).
const HOLD_FLOOR := 0.12
var breakable := true
# THE STRETCH THAT CAN GO (2 full runs, 2026-11-06: the first holes opened 1.3 and 1.7 km off the middle, where the odd strays and the
# Heavy Laser-class had worn it down over the hold): holes only within BAND_HALF segments of the middle; the rest cracks and scars.
const BAND_HALF := 7
# (the same runs: everything cracked to the floor in the hold went the moment the wall could break, always 5 s after: a stretch
# braced back up to this share of its HP as it's let go, so it's the surge that brings it down)
const UNLOCK_K := 0.5


func in_band(i: int) -> bool:
	return absi(i - seg_mid.size() / 2) <= (POUR_BAND_HALF if pour_on else BAND_HALF)


## The story's "wall_breakable" true.
## (k: the share of its HP a worn stretch is braced back up to, the cue's own)
func unlock(k := UNLOCK_K) -> void:
	breakable = true
	for i in seg_hp.size():
		if in_band(i) and seg_broken[i] == 0 and seg_hp[i] < seg_max * k:
			seg_hp[i] = seg_max * k
			_mm.set_instance_color(i, Color.WHITE.lerp(DAMAGED, 1.0 - k))
			if Net.online():
				Net.send_fx("wall", Vector3(i, seg_hp[i], 0.0), Vector3.ZERO)


func hurt(i: int, amount: float, by: Dictionary = {}) -> bool:
	if i < 0 or seg_broken[i] != 0 or not Net.is_host():
		return false  # (the host's: the clients get it in "wall" fx, _on_fx)
	if pour_on:
		amount *= POUR_WALL_K  # (THE LAST STAND: no one left to hold the rest of it)
	var was := seg_hp[i]
	seg_hp[i] = maxf(seg_hp[i] - amount, 0.0 if breakable and in_band(i) else minf(seg_max * HOLD_FLOOR, was))
	_hurt_at[i] = _clock
	damaged.emit(i, seg_hp[i])
	if Net.online() and (seg_hp[i] <= 0.0 or int(was / seg_max * NET_STEPS) != int(seg_hp[i] / seg_max * NET_STEPS)):
		Net.send_fx("wall", Vector3(i, seg_hp[i], 0.0), Vector3.ZERO)  # (THE WALL ON THE CLIENTS: every 5 % and the breach)
	if seg_hp[i] > 0.0:
		_mm.set_instance_color(i, Color.WHITE.lerp(DAMAGED, 1.0 - seg_hp[i] / seg_max))
		if seg_hp[i] < seg_max * 0.45:
			_lines("crack", ["st_sw_wall_crack"])
		return false
	_breach(i, by)
	return true


const NET_STEPS := 20  # (the host sends a segment's HP each 1/NET_STEPS of it lost)


## A client: a segment's HP from the host ("wall" fx).
func _on_fx(kind: String, a: Vector3, _b: Vector3) -> void:
	if kind == "wallgun" and not Net.is_host():
		var gk := -1  # (the gun it came from, laid on it: the host fires once its own's laid)
		var gd := 30.0 * 30.0
		for k in _ngun:
			if gun_pos[k].distance_squared_to(a) < gd:
				gd = gun_pos[k].distance_squared_to(a)
				gk = k
		if gk >= 0:
			_gun_lay_on(gk, _b)
			_gun_slew(gk, 1000.0)
		_gun_fx(a, _b)
		return
	if kind == "wallgunx" and not Net.is_host():
		gun_wreck(int(a.x))
		return
	if kind == "wallsq":
		# (THE COLUMN: a wave squeezed for a hole, or laid back (y -1), as the host has it; z: closing in that fast (m/s), 0 at once;
		# numbers from the wire checked)
		if Net.is_host() or Game.swarm == null or not (is_finite(a.x) and is_finite(a.y) and is_finite(a.z)):
			return
		var bi := int(a.x)
		var h := int(a.y)
		if bi >= 0 and bi < Game.swarm.blobs.size() and h >= -1 and h < seg_a.size():
			squeeze(Game.swarm.blobs[bi], h, clampf(a.z, 0.0, 100.0))
		return
	if kind != "wall" or Net.is_host():
		return
	var i := int(a.x)
	if i < 0 or i >= seg_hp.size() or seg_broken[i] != 0:
		return
	seg_hp[i] = a.y
	_hurt_at[i] = _clock
	damaged.emit(i, seg_hp[i])
	_tremor(seg_mid[i], 0.4)  # (the clients: a step of damage felt as a blow)
	_scar(i, (seg_a[i] + seg_b[i]) * 0.5 + (seg_b[i] - seg_a[i]) * randf_range(-0.4, 0.4), randf_range(7.0, 16.0), BUTT_SCAR, false)
	if seg_hp[i] > 0.0:
		_mm.set_instance_color(i, Color.WHITE.lerp(DAMAGED, 1.0 - seg_hp[i] / seg_max))
	else:
		_breach(i, {})


## THE WALL'S RADIO (data/radio_lines_seawall.json, the st_sw_ set): the first time each thing happens on the wall, its calls
## through the story's radio (the host's story drives the radio for everyone, as every story line). Once each.
var _said := {}
func _lines(key: String, ids: Array) -> void:
	if _said.has(key) or not Net.is_host():
		return
	_said[key] = true
	var st = get_tree().current_scene.get("story") if get_tree().current_scene != null else null
	if st == null:
		return
	var first := true
	for id in ids:
		st._cue([0.0, "urgent" if first else "say", String(id)])
		first = false


## THE WALL SHUDDERS (GPT's dread list, 2026-11-03: "wall-wide impact tremors, dust puffs and concrete groans"): a blow on
## the wall shakes the cockpit of whoever's within TREMOR_R of it (less the further off), with its boom (audio/sfx
## wall_ram, wall_breach: ElevenLabs), dust off the face. Every machine its own pilot.
## A CROWD AT THE WALL shakes it no harder than its hardest blow (a player 2026-12-26, NDIV-7N: "If chargers hit the wall alot it
## will cause the whole screen to shake"): each blow only makes up what's faded of the last ones'. A lone one's as it was, and the
## breach's own always whole.
const TREMOR_R := 900.0
const TREMOR_FADE := 1.5  # a second (Cockpit.trauma's own)
var _tremor_lvl := 0.0  # the shake the blows have left in the cockpit
var _tremor_t := 0.0  # s (_clock): as of then


func _tremor(at: Vector3, k: float, sound := "wall_ram") -> void:
	var sc = get_tree().current_scene
	var pl = sc.get("player") if sc != null else null
	if Game.gore != null and k >= 0.3:
		Game.gore.dust(at + Vector3(randf_range(-20.0, 20.0), randf_range(-30.0, 0.0), randf_range(-10.0, 10.0)), 5.0)
	if pl == null or not is_instance_valid(pl):
		return
	var d := Vector2((pl.pos as Vector3).x - at.x, (pl.pos as Vector3).z - at.z).length()
	if d > TREMOR_R * (2.0 if sound == "wall_breach" else 1.0):
		return
	var near := 1.0 - d / (TREMOR_R * (2.0 if sound == "wall_breach" else 1.0))
	var j := clampf(k * near, 0.0, 1.0)
	if sound != "wall_breach":
		var left := maxf(_tremor_lvl - (_clock - _tremor_t) * TREMOR_FADE, 0.0)
		_tremor_lvl = maxf(left, j)
		_tremor_t = _clock
		j -= left
	if j > 0.0:
		pl.jolt.emit(j)
	if sc.get("sfx") != null:
		sc.sfx.play(sound, lerpf(-14.0, 2.0, near) + (2.0 if sound == "wall_breach" else 0.0), 0.08)


## THE WALL'S RECORD (the debrief, GPT's ending advice 2026-11-03: "end on the evacuation count, flight survivors,
## wall-held time ... not 'Mission Failed'"): when it was first breached and how it stood at the end, as lines under the
## debrief's evacuation ledger (hud.debrief_lines), kept up to date as it goes.
var _first_breach_t := -1.0
var _rec_line: Array = []


func _record() -> void:
	var sc = get_tree().current_scene
	if sc == null or sc.get("hud") == null:
		return
	var t := float(sc.get("mission_t"))
	var guns := 0
	for g in _ngun:
		guns += gun_alive[g]
	var held := "THE WALL HELD %d:%02d BEFORE IT WAS FIRST BREACHED" % [int(_first_breach_t) / 60, int(_first_breach_t) % 60] if _first_breach_t >= 0.0 \
		else "THE WALL WAS NEVER BREACHED"
	var txt := "%s   -   %d OF %d SECTIONS DOWN, %d OF %d GUNS STILL FIRING   (%d:%02d)" % [held, breaches(), seg_broken.size(), guns, _ngun, int(t) / 60, int(t) % 60]
	if _rec_line.is_empty():
		_rec_line = [txt, Color(0.95, 0.85, 0.55)]
		sc.hud.debrief_lines.append(_rec_line)
	else:
		_rec_line[0] = txt


const RUBBLE_K := 0.07  # (the breach piece's height kept: a low bed of broken concrete, ~5 m; the gap stays open, the Developer 2026-11-08)
## THE SCREE (the Developer 2026-11-08: "have the breach be more rubble than a clean break", then "leave the break more open but with a
## bit of rubble and jagged wall edges, and texture the rubble"): shattered concrete chunks (tools/blender/seawall_rubble.py) in GPT's
## fractured concrete (rubble_concrete.png): a scatter down both sides of the gap, thickest under the stubs; shards stuck out of each
## stub's cut face and along its crown (a neighbour's, gone if it breaks too). Looks only: the gap walks as before.
const RUBBLE_GLB := "res://assets/seawall/rubble_chunks.glb"
const RUBBLE_N := 30
const RUBBLE_EDGE := 16  # shards a broken end
const RUBBLE_TEX := "res://assets/seawall/rubble_concrete.png"
var _rubble_meshes: Array = []
var _rubble_edges := {}  # segment -> the nodes of the broken ends that are its
var _rubble_mat: StandardMaterial3D = null


## The segment broken: the breach piece in, the walkway gone, the dust; a Destroyer-class's blow (by) wedges it.
func _breach(i: int, by: Dictionary) -> void:
	seg_broken[i] = 1
	for k in _scar_seg.size():
		if _scar_seg[k] == i:
			_scars.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			_scar_seg[k] = -1
	_breach_gen += 1  # (swarm_pass's still ones looked at again: a hole may be in reach now)
	if _first_breach_t < 0.0:
		var sc = get_tree().current_scene
		_first_breach_t = float(sc.get("mission_t")) if sc != null and sc.get("mission_t") != null else 0.0
	_tremor(seg_mid[i], 1.0, "wall_breach")
	_lines("breach", ["st_sw_wall_breach"])  # (the story's breach beat has CP's and the flight's: town_breach)
	_breach_points(i)
	for k in _seg_guns.get(i, []):
		if k >= _ngun:
			_post_fall(int(k) - _ngun)
			continue
		gun_wreck(int(k))
		_wreck_drop(int(k))
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), seg_xf[i].origin))
	_mm_b.set_instance_transform(_broken_at(_b_slot, i, [_mm_b]), seg_xf[i] * Transform3D(Basis.from_scale(Vector3(1.0, RUBBLE_K, 1.0)), Vector3.ZERO))  # (the whole block gone: a heap)
	_rubble(i)
	_ramps_fall(i)
	var m := seg_mid[i]
	if Game.gore != null:
		for k in 8:
			Game.gore.dust(Vector3(m.x + randf_range(-40.0, 40.0), Terrain.height(m.x, m.z) + randf_range(5.0, 50.0), m.z + randf_range(-25.0, 25.0)), 5.0)
	if not by.is_empty() and String(Swarm.bkind_or(by, "")) == "destroyer" and Swarm.balive(by):
		# (WEDGED: it stays in the hole it made, its head through: the anime's shot)
		var n := seg_n[i]
		var at := Vector2(m.x, m.z) + n * 8.0
		Swarm.set_bpos(by, Vector3(at.x, Terrain.height(at.x, at.y), at.y))
		Swarm.set_byaw(by, atan2(n.x, n.y))
		Swarm.set_binert(by, true)
		by["wedged"] = i
		_wedged.append([by, WEDGE_S])
	breached.emit(i, m)
	LogBatch.out("SEAWALL: segment %d BREACHED at (%.0f, %.0f)%s" % [i, m.x, m.z, " by a Destroyer-class, wedged in it" if by.has("wedged") else ""])


## A ramp leaning on segment i (or butted against it from the next) comes down with it (the Developer's playtest 2026-11-21: "check
## ramps when their wall is demolished": they stood on, their landing running into the hole): hidden, no deck or side to it any
## more, no route up it, a cloud of dust along it.
func _ramps_fall(i: int) -> void:
	for r: Dictionary in ramps:
		if r.get("gone", false) or i < int(r["k0"]) - 1 or i > int(r["k1"]) + 1:
			continue
		r["gone"] = true
		if r.get("mi") != null and is_instance_valid(r["mi"]):
			(r["mi"] as MeshInstance3D).visible = false
		if Game.gore != null:
			for k in 10:
				var wa: Array = _wall_at(lerpf(float(r["lo"]), float(r["hi"]), k / 9.0))
				var q: Vector2 = (wa[0] as Vector2) + (wa[1] as Vector2) * (_hw + 0.5 + RAMP_W * 0.5)
				Game.gore.dust(Vector3(q.x, Terrain.height(q.x, q.y) + randf_range(3.0, 30.0), q.y), 5.0)
		LogBatch.out("SEAWALL RAMPS: the ramp at %.0f-%.0f m along the wall came down with segment %d" % [float(r["lo"]), float(r["hi"]), i])


func _rubble(i: int) -> void:
	if _rubble_meshes.is_empty():
		var glb = load(RUBBLE_GLB)
		if glb == null:
			return
		var sc: Node = glb.instantiate()
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			_rubble_meshes.append((mi as MeshInstance3D).mesh)
		sc.free()
		if _rubble_meshes.is_empty():
			return
	# (the broken ends belong to the neighbours: gone with them if they go too)
	if _rubble_edges.has(i):
		for nd in _rubble_edges[i]:
			if is_instance_valid(nd):
				nd.queue_free()
		_rubble_edges.erase(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (i + 3)
	var a := seg_a[i]
	var b := seg_b[i]
	var along := (b - a).normalized()
	var n := seg_n[i]
	var yaw := atan2(along.x, along.y)
	var top := seg_mid[i].y
	# THE SCREE: a scatter down both sides, thickest under the stubs, the middle of the gap open
	var g := _rubble_group(RUBBLE_N)
	for k in RUBBLE_N:
		var end := 0.0 if k % 2 == 0 else 1.0
		var t := absf(end - pow(rng.randf(), 1.7) * 0.5)
		var s := rng.randf_range(-1.6, 1.6)
		var near := 1.0 - minf(t, 1.0 - t) / 0.5  # (1 at a stub, 0 mid-gap)
		var sz := rng.randf_range(5.0, 11.0) + near * rng.randf_range(0.0, 12.0)
		var h := rng.randf_range(0.5, 2.5) + near * near * rng.randf_range(0.0, 9.0)
		var p2 := a.lerp(b, t) + n * s * _hw
		_rubble_put(g, rng, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_euler(Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2))) * Basis.from_scale(Vector3.ONE * sz), Vector3(p2.x, Terrain.height(p2.x, p2.y) + h, p2.y)))
	# THE BROKEN ENDS: shards stuck in each stub's cut face, standing out of it more the lower down, and a broken crown along its top
	for side in [0, 1]:
		var j := i - 1 if side == 0 else i + 1
		if j < 0 or j >= seg_xf.size() or seg_broken[j] != 0:
			continue
		var e := a if side == 0 else b
		if (seg_b[j] if side == 0 else seg_a[j]).distance_to(e) > 6.0:
			continue  # (not a neighbour on the line)
		var into := along if side == 0 else -along  # (out of the stub, into the gap)
		var eg := _rubble_group(RUBBLE_EDGE)
		var base := Terrain.height(e.x, e.y)
		for k in RUBBLE_EDGE:
			var crown := k >= RUBBLE_EDGE - 5
			var hf := rng.randf() if not crown else 1.0
			var y := base + hf * (top - base) - (rng.randf_range(0.0, 5.0) if crown else 0.0)
			var out := rng.randf_range(-6.0, 4.0) + (1.0 - hf) * rng.randf_range(2.0, 12.0) if not crown else rng.randf_range(-14.0, 2.0)
			var q := e + into * out + n * rng.randf_range(-0.95, 0.95) * _hw
			var sz := rng.randf_range(10.0, 20.0)
			var bas := Basis(Vector3.UP, yaw + rng.randf_range(-0.6, 0.6)) * Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.5, 0.5)))
			_rubble_put(eg, rng, Transform3D(bas * Basis.from_scale(Vector3(sz, sz * rng.randf_range(0.8, 1.6), sz)), Vector3(q.x, y, q.y)))
		if not _rubble_edges.has(j):
			_rubble_edges[j] = []
		_rubble_edges[j].append_array(eg[1])


## A set of MultiMeshes for count rubble pieces (one per chunk shape): [mms, their nodes].
func _rubble_group(count: int) -> Array:
	var mms: Array = []
	var nodes: Array = []
	for me in _rubble_meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = me
		mm.instance_count = count
		mm.visible_instance_count = 0
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.material_override = _rubble_mat
		add_child(inst)
		mms.append(mm)
		nodes.append(inst)
	return [mms, nodes]


func _rubble_put(g: Array, rng: RandomNumberGenerator, xf: Transform3D) -> void:
	var mm: MultiMesh = g[0][rng.randi() % g[0].size()]
	mm.set_instance_transform(mm.visible_instance_count, xf)
	mm.visible_instance_count += 1


## THE BETA AT THE WALL (see the top): the barrier, the rams and headbutts, the climbers. Swarm.update, after its step.
## (perf audit 2026-11-04: the pass looked every active up in the wall's grid every tick, ~0.5-0.9 ms in the surge. The
## wall lies near a circle about ARC_C: anything well off its band of radii [_arc_lo, _arc_hi] is nowhere near it.)
const ARC_C := Vector2(0.0, -55.0)
const ARC_PAD := 90.0  # m: past the reach the pass cares about (the sea side's CLIMB_REACH, the land side's 40 m)
var _arc_lo := INF
var _arc_hi := 0.0


## THE PASS'S SKIP (perf sweep 2026-11-05: every BETA against the wall every frame, ~0.2 ms a frame and 11 ms spikes
## in the breach's pour): one found WSKIP_FAR m or more clear of the wall isn't looked at again for as many frames as
## the fastest thing in the swarm (WALL_VMAX: a Destroyer's body shove) would need to close that gap; at most WSKIP_MAX.
const WALL_VMAX := 90.0
const WSEG_KEEP := 4.0  # m: a BETA's wall segment kept while it's within this of where it was looked up
const WSKIP_MAX := 12


var _breach_gen := 0


var _wtick := 0  # (swarm_pass's own count: "wsk" holds the last tick a BETA is skipped to, read-only while it waits)


func _wskip(c: Dictionary, margin: float, dt: float) -> void:
	var n := mini(int(margin / (WALL_VMAX * maxf(dt, 0.001))) - 6, WSKIP_MAX)  # (less 6: a far one's LOD step lands 6 ticks' move at once)
	if n > 0:
		c["wsk"] = _wtick + n


## THE PASS, native or not (Swarm.update, every tick after its step): SwarmCore.wall_pass (native/swarm/src/wall_pass.cpp,
## swarm_pass in C++: the perf audit 2026-11-12 left 225-290 Tank-class a tick on the wall at ~6 us each here, the Developer:
## "do the tank class climbing and walking wall to c++") when the swarm's native step runs; swarm_pass below otherwise
## (--swarm=gd, or --wall-gd to A/B it). The two share the creature state (the same keys) and the callbacks (_nw_*).
var _nw = null
var _nw_tried := false
func wall_pass(sw, dt: float) -> void:
	if not _nw_tried:
		_nw_tried = true
		if sw.native_on and sw._nx != null and sw._nx.has_method("wall_bind") and not "--wall-gd" in OS.get_cmdline_user_args():
			if sw._nx.wall_bind(self, _nw_params()):
				_nw = sw._nx
		LogBatch.out("SEAWALL PASS: %s" % ("native (C++)" if _nw != null else "GDScript"))
	_hold_climbers(sw, dt)
	if _nw != null:
		_nw.wall_pass(dt)
	else:
		swarm_pass(sw, dt)
	_ctick += 1
	if _ctick % STUCK_EVERY == 0:
		_free_stuck(sw)
	if not ramps.is_empty():
		_ramp_swarm(sw)


## Going up, a Tank-class keeps to its line up the face (the Developer 2026-12-22, "Fix the sliding"): its own step still ran it at its
## prey, and set back on the face each tick that came out as skating along the wall at 15-25 m/s. CLIMB_SIDE m/s is left it, so the
## ones that start up on one spot still spread. The climbers are looked for every CLIMB_LOOK-th tick, held every tick.
const CLIMB_SIDE := 1.5
const CLIMB_LOOK := 3
var _climbers: Array = []
var _hold_t := 0
func _hold_climbers(sw, dt: float) -> void:
	_hold_t += 1
	if _hold_t % CLIMB_LOOK == 0:
		_climbers.clear()
		for c: Dictionary in sw._active:
			if c.has("wclimb") and not c.has("wtp"):
				_climbers.append(c)
	for c: Dictionary in _climbers:
		var cl = c.get("wclimb")
		if cl == null or float(cl) >= CLIMB_S or c.has("wtp") or not Swarm.balive(c) or Swarm.blatched(c):
			c.erase("wcx")
			continue
		var p: Vector3 = Swarm.bpos(c)
		var at := Vector2(p.x, p.z)
		var was = c.get("wcx")
		if was != null and at.distance_squared_to(was) < 9.0:  # (further: put somewhere else, not walked there)
			at = (was as Vector2).move_toward(at, CLIMB_SIDE * dt)
			Swarm.set_bpos(c, Vector3(at.x, p.y, at.y))
		c["wcx"] = at


## A Tank-class part way up a face that the pass has stopped lifting (pushed off it: half a metre is enough on the city side) hung
## there for good, neither climbing nor let down: no higher than at the last look, it's let go, and the swarm sets it down.
const STUCK_EVERY := 15
var _ctick := 0
func _free_stuck(sw) -> void:
	for c: Dictionary in sw._active:
		var cl = c.get("wclimb")
		if cl == null or float(cl) >= CLIMB_S or c.has("wtp"):
			continue
		if c.get("wclk") == cl:
			c.erase("wclk")
			sw.release_climber(c)
		else:
			c["wclk"] = cl


## THE RAMPS against the BETA (2026-11-21: they walked through the ramps' concrete): every RAMP_SWARM_EVERY-th tick, each
## broken-off one in a cell a ramp reaches, below its surface at its side, set out past its outer edge (as the wall's faces
## set them back; the formations' masses are their own). At the ramp's foot (under WALL_STEP of rise) they walk on.
const RAMP_SWARM_EVERY := 4
const RAMP_BETA_R := 5.0
var _rtick := 0
func _ramp_swarm(sw) -> void:
	_rtick += 1
	if _rtick % RAMP_SWARM_EVERY != 0:
		return
	var cur: Swarm = Swarm._cur  # (the store's arrays by id through the swarm, no local copy (this loop moves BETA): an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08)
	for c: Dictionary in sw._active:
		var id: int = c["id"]
		if cur._alive[id] == 0 or c.has("wtp") or c.has("wclimb") or c.has("wfall") or (cur._fl[id] & Swarm.F_LATCHED) != 0:
			continue
		var p: Vector3 = cur._pos[id]
		if not _ramp_grid.has(Vector2i(floori(p.x / CELL), floori(p.z / CELL))):
			continue
		var rp := _ramp_push(p, RAMP_BETA_R)
		if rp != Vector3.ZERO:
			var q := Vector3(p.x + rp.x, 0.0, p.z + rp.z)
			Swarm.set_bpos(c, Vector3(q.x, Terrain.height(q.x, q.z), q.z))


## What the native pass binds to (once): the segments, the grid (flattened), the guns by segment, the constants.
func _nw_params() -> Dictionary:
	var sg0 := PackedInt32Array()
	var sg := PackedInt32Array()
	for k in seg_a.size():
		sg0.append(sg.size())
		for g in _seg_guns.get(k, []):
			sg.append(int(g))
	sg0.append(sg.size())
	var cx := PackedInt32Array()
	var cz := PackedInt32Array()
	var c0 := PackedInt32Array()
	var cs := PackedInt32Array()
	for key: Vector2i in _grid:
		cx.append(key.x)
		cz.append(key.y)
		c0.append(cs.size())
		for e in _grid[key]:
			cs.append(int(e[2]))
	c0.append(cs.size())
	var spots := PackedFloat64Array()
	for sp in GUN_SPOTS:
		spots.append_array([float(sp[0]), float(sp[1]), 1.0 if sp[2] else 0.0])
	return {"seg_a": seg_a, "seg_b": seg_b, "seg_n": seg_n, "gun_pos": gun_pos, "sg_start": sg0, "sg": sg, "cell_x": cx,
		"cell_z": cz, "cell_start": c0, "cell_seg": cs, "spots": spots, "top": _top, "hw": _hw, "arc_lo": _arc_lo,
		"arc_hi": _arc_hi, "arc_cx": ARC_C.x, "arc_cz": ARC_C.y, "ARC_PAD": ARC_PAD, "CELL": CELL, "CLIMB_REACH": CLIMB_REACH,
		"CLIMB_S": CLIMB_S, "CLIMB_CODE": CLIMB_CODE, "TANK_WALK_V": TANK_WALK_V, "TANK_FALL_G": TANK_FALL_G,
		"TANK_DRAW": TANK_DRAW, "TANK_RUN_V": TANK_RUN_V, "GUN_TEAR_R": GUN_TEAR_R, "GUN_UP_S": GUN_UP_S,
		"GUN_WRECK_S": GUN_WRECK_S, "WALL_VMAX": WALL_VMAX, "WSEG_KEEP": WSEG_KEEP, "WSKIP_MAX": WSKIP_MAX,
		"POUR_THRU_V": POUR_THRU_V, "POUR_EXIT": POUR_EXIT, "POUR_SLIDE_V": POUR_SLIDE_V, "POUR_SLIDE_SEGS": POUR_SLIDE_SEGS,
		"BUTT_EVERY": BUTT_EVERY, "BUTT_BACK": BUTT_BACK, "BUTT_REAR": BUTT_REAR, "BUTT_STRIKE": BUTT_STRIKE,
		"TANK_P_GUN": TANK_P_GUN, "TANK_P_PROWL": TANK_P_PROWL, "TANK_P_REGUN": TANK_P_REGUN, "TANK_GUN_CROWD": TANK_GUN_CROWD,
		"TANK_GUN_SEGS": TANK_GUN_SEGS, "TANK_LANE": TANK_LANE, "TANK_EDGE_SPREAD": TANK_EDGE_SPREAD,
		"peer0": TANK_PEER_S.x, "peer1": TANK_PEER_S.y, "prowl0": TANK_PROWL_M.x, "prowl1": TANK_PROWL_M.y,
		"pause0": TANK_PAUSE_S.x, "pause1": TANK_PAUSE_S.y, "speed0": TANK_SPEED.x, "speed1": TANK_SPEED.y,
		"TANK_WEAVE": TANK_WEAVE, "leap_h0": TANK_LEAP_H.x, "leap_h1": TANK_LEAP_H.y, "TANK_LEAP_UP": TANK_LEAP_UP,
		"TANK_DOWN_S": TANK_DOWN_S, "LAND_OFF": LAND_OFF, "D_VAT": 1.0 if Swarm._D_VAT else 0.0, "D_WIND_T": Swarm.D_WIND_T}


## The passes' rare things (both passes call these).
func _nw_first(ki: int, si: int) -> void:
	var kind: String = Swarm.KIND_I.find_key(ki)
	if not _first.has(kind):
		_first[kind] = true
		LogBatch.out("SEAWALL: the first %s at the wall (segment %d)" % [kind, si])


func _nw_climb() -> void:
	_lines("climb", ["st_sw_wall_tank", "st_sw_cp_tank", "st_sw_02_tanks"])


func _nw_wreck(gk: int) -> void:
	if gk >= _ngun:
		return  # (a vehicle's post: its hp ends it, Allies' gnaw)
	gun_wreck(gk)
	if Net.online():
		Net.send_fx("wallgunx", Vector3(gk, 0, 0), Vector3.ZERO)


func _maul_at(gk: int, share: float) -> void:
	if gk >= _ngun:
		_post_hot = true  # (one at a vehicle: onto it, _posts_latch)
		return
	var m: Array = _mauled.get(gk, [0.0, 0.0, 0.0])
	m[0] = _clock
	m[1] = maxf(float(m[1]), share)
	_mauled[gk] = m


func _nw_maul(gs: PackedInt32Array, sh: PackedFloat32Array) -> void:
	for i in gs.size():
		_maul_at(gs[i], sh[i])


## A Destroyer-class's first blow at the wall (its ram), then each headbutt's.
func _nw_ram(c: Dictionary, si: int, p2: Vector2, v: float) -> void:
	c["wram"] = true
	c["wbutt"] = BUTT_EVERY
	_tremor(seg_mid[si], 0.9)
	_lines("ram", ["st_sw_wall_ram"])
	_scar(si, p2, RAM_SCAR_H, RAM_SCAR, true)
	hurt(si, RAM_DMG * clampf(v / RAM_V, 0.25, 1.0), c)


## A VAT Destroyer-class's coil before a headbutt: the wind-up's look alone (Swarm._d_wind's gz / gq), none of its charge (no "dwu":
## no launch, no DESTROYER CHARGE warning). From swarm_pass and the native pass; EvacPressure's batter too.
static func coil_look(sw, c: Dictionary) -> void:
	c["gq"] = 0  # (_d_gait leaves z alone while it stands)
	Swarm.set_bgz(c, -2.0 - float(sw._bt))
	sw._set_lift(c, 0.0)


func _nw_coil(c: Dictionary) -> void:
	if Game.swarm != null:
		coil_look(Game.swarm, c)


func _nw_butt(c: Dictionary, si: int, p2: Vector2) -> void:
	_tremor(seg_mid[si], 0.55)
	_ram_t = _clock
	_scar(si, p2, randf_range(BUTT_SCAR_H * 0.6, BUTT_SCAR_H * 1.3), BUTT_SCAR * randf_range(0.8, 1.2), false)
	hurt(si, BUTT_DMG, c)


func swarm_pass(sw, dt: float) -> void:
	var hw := _hw + 0.5
	var lo2 := maxf(_arc_lo - hw - ARC_PAD, 0.0)
	lo2 *= lo2
	var hi2 := _arc_hi + hw + ARC_PAD
	hi2 *= hi2
	_wtick += 1
	if _gun_cnt_nx.size() != gun_pos.size():
		_gun_cnt_nx.resize(gun_pos.size())
	_gun_cnt = _gun_cnt_nx
	_gun_cnt_nx = PackedInt32Array()
	_gun_cnt_nx.resize(gun_pos.size())  # (zeroed: this pass's count of who's going at each gun)
	for c: Dictionary in sw._active:
		var sk = c.get("wsk")
		if sk != null and int(sk) >= _wtick:
			continue  # (still clear of the wall: a read, no write (a countdown written back every tick was a third of THE SEAWALL breach's 1.4 ms here, perf audit 2026-11-12))
		if not Swarm.balive(c) or Swarm.binert(c) or Swarm.blatched(c):
			continue
		if c.has("wfall"):
			_tank_fall(sw, c, dt)  # (leapt off the land side: in the air, then down in the city)
			continue
		if c.has("wtp") and (sw._fl[int(c["id"])] & (Swarm.F_AIR | Swarm.F_WIND)) != 0:
			sw._end_wind(c)  # (a crouch or a leap begun before it was up here: its walk, not that pose slid along: "they just slide")
			sw._fl[int(c["id"])] &= ~Swarm.F_AIR
			Swarm.set_bgz(c, 0.0)
			Swarm.set_bair(c, false)
		var p: Vector3 = Swarm.bpos(c)
		if c.get("wlp") == p and c.get("wlb") == _breach_gen:
			continue  # (pressed to a face last pass and not moved since: still set back; no hole come in reach)
		if c.has("wtp"):
			var w2: Vector2 = c["wtp"]  # (on the walkway after a gun: where this pass left it, not where the swarm's step took it)
			p = Vector3(w2.x, _top, w2.y)
		var r2 := (p.x - ARC_C.x) * (p.x - ARC_C.x) + (p.z - ARC_C.y) * (p.z - ARC_C.y)
		if r2 < lo2 or r2 > hi2:
			if c.has("wclimb") or c.has("wtp"):
				sw.release_climber(c)
			var rr := sqrt(r2)
			_wskip(c, maxf(sqrt(lo2) - rr, rr - sqrt(hi2)), dt)
			continue
		# The nearest segment here and which side of it this one is on (s: m toward the sea from the line). (Kept on it
		# while it's within WSEG_KEEP m of where it was last looked up, and not near the segment's ends: no grid lookup.)
		var p2 := Vector2(p.x, p.z)
		var si := -1
		var ws = c.get("wsq")
		if ws != null and p2.distance_squared_to(ws) < WSEG_KEEP * WSEG_KEEP:
			si = c["wsi"]
		else:
			var cell = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)))
			if cell == null:
				if c.has("wclimb") or c.has("wtp"):
					sw.release_climber(c)
				# (no segment within the grid's grow of this cell: 12 m clear of its edge at least, and this one is its own way in
				# from that edge: a 2-tick skip for every one deep in an empty cell was most of the breach's lookups)
				var ex := p.x - floorf(p.x / CELL) * CELL
				var ez := p.z - floorf(p.z / CELL) * CELL
				_wskip(c, 12.0 + minf(minf(ex, CELL - ex), minf(ez, CELL - ez)), dt)
				continue
			var bd := INF
			var tbest := 0.0
			for seg in cell:
				var a: Vector2 = seg[0]
				var ab: Vector2 = seg[1] - a
				var t := clampf((p2 - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var d := p2.distance_squared_to(a + ab * t)
				if d < bd:
					bd = d
					si = int(seg[2])
					tbest = t * ab.length()
			var slen := (seg_b[si] - seg_a[si]).length()
			if tbest > WSEG_KEEP * 2.0 and tbest < slen - WSEG_KEEP * 2.0:
				c["wsq"] = p2
				c["wsi"] = si
			elif ws != null:
				c.erase("wsq")
		var s := (p2 - seg_a[si]).dot(seg_n[si])
		var reach := hw + (TANK_DRAW if Swarm.bkind(c) == "tank" else CLIMB_REACH + 1.0)
		if s > reach or s < -hw - 40.0:
			_wskip(c, s - reach if s > reach else -hw - s, dt)
			continue  # (well clear on the sea side; or past the wall inland)
		if seg_broken[si] != 0:
			if c.has("wtp") or c.has("wclimb"):
				sw.release_climber(c)  # (the walkway's gone from under it: the Developer's playtest 2026-11-09, "flying tank class")
			# THROUGH: the breach, one way (2026-11-05 audit: slid along the face to the hole's mouth, their own steering
			# walked them back out after prey on the sea side: they milled in the mouth, 0-3 ever in the city). Anything in the
			# hole's footprint is pushed on through to POUR_EXIT m past the land face, at POUR_THRU_V.
			if pour_on and s > -hw - POUR_EXIT:
				p2 -= seg_n[si] * POUR_THRU_V * dt
				Swarm.set_bpos(c, Vector3(p2.x, p.y, p2.y))  # (the ground it stood on: a step's worth on, the swarm's own step sets it)
				Swarm.set_byaw(c, atan2(seg_n[si].x, seg_n[si].y))
			continue
		var kind: String = Swarm.bkind(c)
		var n := seg_n[si]
		if not _first.has(kind):
			_nw_first(Swarm.KIND_I[kind], si)
		if kind == "tank":
			# CLIMB: up the face, over the top, down the far side.
			var cl := float(c.get("wclimb", 0.0))
			if cl <= 0.0 and s >= hw + CLIMB_REACH:
				# (the Developer 2026-11-05: "i dont think tanks can climb the walls yet": broken off a halted mass they went
				# back into it before they ever reached the face. Within TANK_DRAW of it they run straight in, and stay out of
				# the mass: "wdraw", Swarm._rejoin_ok)
				p2 -= n * minf(TANK_RUN_V * dt, s - hw - CLIMB_REACH + 1.0)
				Swarm.set_bpos(c, Vector3(p2.x, Terrain.height(p2.x, p2.y), p2.y))
				Swarm.set_byaw(c, atan2(n.x, n.y))
				c["wdraw"] = true
				continue
			if cl < CLIMB_S and s < hw + CLIMB_REACH and s > -hw - 1.0:  # (one that reached the foot to claw at the wall climbs it)
				if s < 0.0 and cl <= 0.0 and _clock < float(c.get("wcd", -1.0)):
					# (just down off it into the city (TANK_DOWN_S): the people first, not straight back up; set back off the land face,
					# turned to the city, 2026-11-28 #14: pressed on the face it shook there)
					var bf := p2 - n * (hw + LAND_OFF + s)
					Swarm.set_bpos(c, Vector3(bf.x, Terrain.height(bf.x, bf.y), bf.y))
					Swarm.set_byaw(c, atan2(n.x, n.y))  # (facing -n: inland, as a climber's sea-side yaw faces the wall)
					continue
				cl += dt
				c["wclimb"] = cl
				if not _said.has("climb"):
					_nw_climb()
				# (the face it came at: from the city side up the land face (it went through the concrete to the beach's before,
				# the Developer 2026-11-12 pass), facing into the wall)
				var sea := s >= 0.0
				var face := p2 + n * ((hw + 0.5 if sea else -hw - 0.5) - s)
				var fh := Terrain.height(face.x, face.y)
				p = Vector3(face.x, fh + (_top - fh) * clampf(cl / CLIMB_S, 0.0, 1.0), face.y)
				Swarm.set_bpos(c, p)
				Swarm.set_byaw(c, atan2(n.x, n.y) if sea else atan2(-n.x, -n.y))
				Swarm.set_bv(c, 0.0)
				_lift(sw, c, true)
			elif cl >= CLIMB_S:
				_tank_top(sw, c, p2, si, hw, dt)  # (ON THE WALKWAY: its gun, the edge, or a prowl first)
			continue
		if s > -hw and s < 0.0:
			# (one on the land side, in the city after the breach, walking into the back of the wall: set back on the land
			# face, never through the concrete to the beach)
			var bf := p2 - n * (hw + 0.5 + s)
			Swarm.set_bpos(c, Vector3(bf.x, Terrain.height(bf.x, bf.y), bf.y))
			c["wlp"] = Swarm.bpos(c)
			c["wlb"] = _breach_gen
			continue
		if s > -hw:
			if s < hw + 0.5:
				# BLOCKED: set back on the sea face.
				var face := p2 + n * (hw + 0.5 - s)
				var fy := p.y  # (set back a step's worth at most: the ground it stood on, no height lookup)
				var h := _hole_near(si) if pour_on else -1
				if h >= 0:
					# (THE POUR: pressed against the wall near a hole, they're squeezed along the face to it and through)
					var tg := Vector2(seg_mid[h].x, seg_mid[h].z) + n * (hw - 2.0) - face
					face += tg.normalized() * minf(POUR_SLIDE_V * dt, tg.length())  # (fy as it was: the beach under the face, the swarm's step sets it)
				Swarm.set_bpos(c, Vector3(face.x, fy, face.y))
				Swarm.set_bv(c, minf(float(Swarm.bv_or(c, 0.0)), 1.5))
				if h < 0 and kind != "destroyer" and kind != "grappler":
					c["wlp"] = Swarm.bpos(c)  # (still against the face: not looked at again until it moves: the top of the loop)
					c["wlb"] = _breach_gen
			if kind == "grappler" and s < hw + 3.0:
				var gb := float(c.get("wbash", randf_range(0.5, 3.0))) - dt
				c["wbash"] = gb
				if gb <= 0.0 and (sw._fl[int(c["id"])] & Swarm.F_SWING) == 0:
					_nw_bash(c, si, p2)
			if kind == "destroyer":  # (at the face or striking at it from CLIMB_REACH out: its blows land)
				var v := float(Swarm.bv_or(c, 0.0))
				if not c.has("wram"):
					_nw_ram(c, si, p2, v)
				else:
					# THE HEADBUTT (#11): it backs off the face, rears up, and throws itself at it: the blow lands as it hits.
					var bt := float(c.get("wbutt", BUTT_EVERY)) - dt
					var u := clampf(bt / BUTT_EVERY, 0.0, 1.0)
					var back := BUTT_BACK * (smoothstep(1.0, 0.45, u) if u > BUTT_STRIKE else u / BUTT_STRIKE)
					var fb := p2 + n * (hw + 0.5 - s + back)
					Swarm.set_bpos(c, Vector3(fb.x, float(Swarm.bpos(c).y), fb.y))
					Swarm.set_byaw(c, atan2(n.x, n.y))
					if Swarm._D_VAT:
						# (the Blender model's cycles, the Developer's playtest 2026-11-28 #9, "destroyers near models didnt load in properly": the
						# rig's rear (the whole body lifted 3.5 m) and a speed flipping 3 / 30 m/s every blow floated it and blended its coiled
						# wind-up into the gallop on the spot: a dark, crumpled heap at the wall. Now it stands while it backs off, coils (its
						# charge's wind-up look, coil_look) D_WIND_T s before the lunge, and gallops into the blow.)
						Swarm.set_bv(c, 30.0 if u <= BUTT_STRIKE else 0.5)
						if bt <= BUTT_STRIKE * BUTT_EVERY + Swarm.D_WIND_T and not c.has("wcoil"):
							c["wcoil"] = true
							coil_look(sw, c)
						Swarm.set_blift(c, 0.0)
					else:
						Swarm.set_bv(c, 30.0 if u <= BUTT_STRIKE else 3.0)
						var rear := BUTT_REAR * sin(clampf((1.0 - u) / (1.0 - BUTT_STRIKE), 0.0, 1.0) * PI)
						Swarm.set_blift(c, rear)
						sw._set_lift(c, rear)
					c["wbutt"] = bt
					if bt <= 0.0:
						c["wbutt"] = BUTT_EVERY
						c.erase("wcoil")
						_nw_butt(c, si, p2)


## ON THE WALKWAY (the Developer 2026-11-04: "Tanks should go up walls and rip off gun emplacements before trying to get into
## the city itself and eat peeps"; 2026-11-12: "when on the wall, they dont all move in exact lines towards a nearest turret.
## The spread out a little, some move towards turrets, some approach the edge and jump off down into the city to try and eat
## people"). Each picks what it does as it comes over the top ("wr"): WR_GUN, a gun within TANK_GUN_SEGS segments (not always
## the nearest: a little chance in it, and at most TANK_GUN_CROWD at one: more pick another, or the edge); WR_LEAP, a point on
## the land edge up to TANK_EDGE_SPREAD m along the wall (they fan out across the top, not straight over), where it stops,
## peers down TANK_PEER_S s and leaps (_tank_fall); WR_PROWL, along the top a way first, a look about, then a gun or the edge.
## Each walks its own line ("wln": across the walkway), at its own pace ("wsp") with a weave ("wph"). A gun wrecked or gone:
## another, or the edge. MIRRORED in native/swarm/src/wall_pass.cpp (the native pass, the default): an edit here is an edit there.
const WR_GUN := 0
const WR_LEAP := 1
const WR_PROWL := 2
const TANK_P_GUN := 0.45  # (the share that go for a gun as they come over the top)
const TANK_P_PROWL := 0.15  # (the share that prowl first; the rest go for the edge)
const TANK_P_REGUN := 0.5  # (a gun gone, or a prowl done: the share that go for a gun, the rest the edge)
const TANK_GUN_CROWD := 4
const TANK_LANE := 6.0  # m either way across the walkway a walker's own line is
const TANK_EDGE_SPREAD := 35.0
const TANK_PEER_S := Vector2(0.4, 1.6)
const TANK_PROWL_M := Vector2(40.0, 90.0)
const TANK_PAUSE_S := Vector2(1.0, 3.0)
const TANK_SPEED := Vector2(0.8, 1.15)  # (x TANK_WALK_V)
const TANK_WEAVE := 0.3  # (sideways share of its heading, swaying)
const TANK_LEAP_H := Vector2(10.0, 15.0)  # m/s out from the edge
const TANK_LEAP_UP := 7.0  # m/s up
const LAND_OFF := 4.0  # m off the land face a Tank-class just down off the wall is set back to
const TANK_DOWN_S := 30.0  # s down in the city off a leap before it'll climb the wall again ("wcd")
var _gun_cnt := PackedInt32Array()  # gun -> Tank-class going at it (last pass's count)
var _gun_cnt_nx := PackedInt32Array()


## A gun for it: near, a little chance in which, and not one TANK_GUN_CROWD are already at. -1: none.
func _gun_pick(si: int, p2: Vector2) -> int:
	var best := -1
	var bs := INF
	for k in range(maxi(si - TANK_GUN_SEGS, 0), mini(si + TANK_GUN_SEGS, seg_broken.size() - 1) + 1):
		for g in _seg_guns.get(k, []):
			var n := _gun_cnt[g] if g < _gun_cnt.size() else 0
			if gun_alive[g] != 0 and n < TANK_GUN_CROWD:
				var sc := p2.distance_to(Vector2(gun_pos[g].x, gun_pos[g].z)) * randf_range(0.8, 1.4) + 30.0 * n
				if sc < bs:
					bs = sc
					best = int(g)
	if best >= 0 and best < _gun_cnt.size():
		_gun_cnt[best] += 1  # (the next to pick this pass sees it)
	return best


## What it does next (r: WR_*), from p2 on segment si.
func _tank_pick(c: Dictionary, p2: Vector2, si: int, hw: float, r: int) -> void:
	_off_the_gun(c)
	c.erase("wgun")
	c.erase("wpk")
	if r == WR_GUN:
		var gk := _gun_pick(si, p2)
		if gk >= 0:
			c["wr"] = WR_GUN
			c["wgk"] = gk
			return
		r = WR_LEAP
	c.erase("wgk")
	c["wr"] = r
	var n := seg_n[si]
	var s := (p2 - seg_a[si]).dot(n)
	var u := randf_range(-TANK_EDGE_SPREAD, TANK_EDGE_SPREAD)
	var to_s := -hw + 1.0
	if r == WR_PROWL:
		u = randf_range(TANK_PROWL_M.x, TANK_PROWL_M.y) * (1.0 if randf() < 0.5 else -1.0)
		to_s = clampf(float(c["wln"]), -hw + 4.0, hw - 4.0)
	c["wtg"] = p2 + Vector2(n.y, -n.x) * u + n * (to_s - s)


## A step of its walk toward tg (d m off), weaving; its heading and pace set.
func _tank_step(c: Dictionary, p2: Vector2, tg: Vector2, d: float, spd: float, dt: float) -> Vector2:
	var dir := (tg - p2) / d
	var w := sin(_clock * 1.7 + float(c["wph"])) * TANK_WEAVE * clampf(d / 20.0, 0.0, 1.0)
	dir = (dir + Vector2(-dir.y, dir.x) * w).normalized()
	Swarm.set_byaw(c, atan2(-dir.x, -dir.y))
	Swarm.set_bv(c, spd)
	return p2 + dir * minf(spd * dt, d)


func _tank_top(sw, c: Dictionary, p2: Vector2, si: int, hw: float, dt: float) -> void:
	var n := seg_n[si]
	if not c.has("wr"):
		c["wsp"] = randf_range(TANK_SPEED.x, TANK_SPEED.y)
		c["wln"] = randf_range(-TANK_LANE, TANK_LANE)
		c["wph"] = randf() * TAU
		var r := randf()
		_tank_pick(c, p2, si, hw, WR_GUN if r < TANK_P_GUN else (WR_PROWL if r < TANK_P_GUN + TANK_P_PROWL else WR_LEAP))
	var spd := TANK_WALK_V * float(c["wsp"])
	var gk := int(c.get("wgk", -1))
	if int(c["wr"]) == WR_GUN and (gk < 0 or gun_alive[gk] == 0):
		_tank_pick(c, p2, si, hw, WR_GUN if randf() < TANK_P_REGUN else WR_LEAP)
		gk = int(c.get("wgk", -1))
	var up_it := 0.0
	var spot: Array = GUN_SPOTS[int(c["id"]) % GUN_SPOTS.size()]
	if int(c["wr"]) == WR_GUN:
		_gun_cnt_nx[gk] += 1
		var g2 := Vector2(gun_pos[gk].x, gun_pos[gk].z)
		var gd := p2.distance_to(g2)
		if gd > GUN_TEAR_R:
			_off_the_gun(c)
			# (its own line across the walkway till it's close: they come at a gun from all over the top, not in file)
			var tg := g2 + n * float(c["wln"]) * clampf((gd - GUN_TEAR_R) / 40.0, 0.0, 1.0)
			p2 = _tank_step(c, p2, tg, maxf(p2.distance_to(tg), 0.001), spd, dt)
		else:
			if not c.has("wga"):
				c["wga"] = atan2(p2.y - g2.y, p2.x - g2.x) + randf_range(-0.9, 0.9)  # (spread round it from the side it came)
			up_it = minf(float(c.get("wgc", 0.0)) + dt / GUN_UP_S, 1.0)
			c["wgc"] = up_it
			c["feed"] = true
			var toward := Vector2(cos(float(c["wga"])), sin(float(c["wga"])))
			p2 = g2 + toward * lerpf(GUN_TEAR_R, float(spot[0]), up_it)
			Swarm.set_byaw(c, atan2(toward.x, toward.y))
			Swarm.set_bv(c, 0.0)
			c["wgun"] = float(c.get("wgun", 0.0)) + dt
			_maul_at(gk, float(c["wgun"]) / GUN_WRECK_S)
			if float(c["wgun"]) >= GUN_WRECK_S:
				up_it = 0.0
				_nw_wreck(gk)  # (wrecked first: the next gun it picks is never this one)
				_tank_pick(c, p2, si, hw, WR_GUN if randf() < TANK_P_REGUN else WR_LEAP)
	else:
		var tg: Vector2 = c["wtg"]
		var pk = c.get("wpk")
		if pk == null:
			var d := p2.distance_to(tg)
			if d > 1.0:
				p2 = _tank_step(c, p2, tg, d, spd, dt)
			else:
				Swarm.set_bv(c, 0.0)
				if int(c["wr"]) == WR_LEAP:
					c["wpk"] = randf_range(TANK_PEER_S.x, TANK_PEER_S.y)
					Swarm.set_byaw(c, atan2(n.x, n.y))  # (over the edge, at the city)
				else:
					c["wpk"] = randf_range(TANK_PAUSE_S.x, TANK_PAUSE_S.y)
					Swarm.set_byaw(c, atan2(n.x, n.y) if randf() < 0.5 else atan2(-n.x, -n.y))  # (the city, or out to sea)
		else:
			Swarm.set_bv(c, 0.0)
			pk = float(pk) - dt
			c["wpk"] = pk
			if pk <= 0.0:
				if int(c["wr"]) == WR_LEAP:
					_tank_leap(c, p2, si)
					return
				_tank_pick(c, p2, si, hw, WR_GUN if randf() < TANK_P_REGUN else WR_LEAP)
	# (kept on the walkway: a weave or a lane never takes it off the side)
	var s2 := (p2 - seg_a[si]).dot(n)
	if s2 < -hw + 0.5 or s2 > hw - 0.5:
		p2 += n * (clampf(s2, -hw + 0.5, hw - 0.5) - s2)
	Swarm.set_bpos(c, Vector3(p2.x, _top + float(spot[1]) * up_it, p2.y))
	c["wtp"] = p2
	_lift(sw, c, up_it > 0.5 and bool(spot[2]))  # (on the housing's side: flat to it, as on the wall's face)


## Off the land edge: a leap out over the city (its air pose), falling the wall's height.
func _tank_leap(c: Dictionary, p2: Vector2, si: int) -> void:
	var n := seg_n[si]
	var h := randf_range(TANK_LEAP_H.x, TANK_LEAP_H.y)
	var al := Vector2(n.y, -n.x) * randf_range(-2.5, 2.5)
	_off_the_gun(c)
	for k in ["wtp", "wr", "wtg", "wpk", "wgk", "wgun"]:
		c.erase(k)
	c["wlv"] = Vector3(-n.x * h + al.x, TANK_LEAP_UP, -n.y * h + al.y)
	c["wfp"] = Vector3(p2.x, _top, p2.y)
	c["wfs"] = si
	c["wfall"] = 0.0
	Swarm.set_byaw(c, atan2(n.x, n.y))
	Swarm.set_bv(c, 0.0)


func _tank_fall(sw, c: Dictionary, dt: float) -> void:
	var t := float(c["wfall"]) + dt
	var lv: Vector3 = c["wlv"]
	lv.y -= TANK_FALL_G * dt
	var fp: Vector3 = c["wfp"] + lv * dt
	var gh := Terrain.height(fp.x, fp.z)
	if fp.y <= gh:
		var si := int(c.get("wfs", -1))
		sw.release_climber(c)
		Swarm.set_bgz(c, 0.0)
		c["wcd"] = _clock + TANK_DOWN_S
		Swarm.set_bpos(c, Vector3(fp.x, gh, fp.z))
		_lift(sw, c)
		_tank_landed(c, si)
		return
	c["wfall"] = t
	c["wlv"] = lv
	c["wfp"] = fp
	Swarm.set_bgz(c, Swarm._air_pose(t))
	Swarm.set_bpos(c, fp)
	_lift(sw, c)


## Down in the city off the wall: dust where it lands, and a lure to lead it to the people (_climb_lure).
## THE GRAPPLER-CLASS AT THE WALL (the Developer 2026-11-28: "allow htem to bash the wall ineffectually so its not quite as much tank class
## spam"): one pressed to the sea face clubs at the concrete every G_BASH_EVERY s, a slam or a swipe at nothing (Swarm._start_swing with
## no target: its swing, its groan, no hit) and a puff of dust off the face. No damage to the segment, no scar, no tremor. Only within
## G_BASH_R of this machine's camera (a swing is its own mesh while it lasts); further off it just stands pressed to the face as before.
const G_BASH_EVERY := Vector2(2.5, 4.5)
const G_BASH_R := 900.0
func _nw_bash(c: Dictionary, si: int, p2: Vector2) -> void:
	c["wbash"] = randf_range(G_BASH_EVERY.x, G_BASH_EVERY.y)
	var sw = Game.swarm
	if sw == null or c.has("swing") or not Swarm.balive(c):
		return
	var view: Array = sw.seen_view()
	if view.is_empty() or (view[0] as Vector3).distance_to(Swarm.bpos(c)) > G_BASH_R:
		return
	var n := seg_n[si]
	Swarm.set_byaw(c, atan2(n.x, n.y))  # (facing the wall)
	sw._start_swing(c, null, Swarm.ATK_SLAM if randf() < 0.4 else Swarm.ATK_SWIPE)
	if _log_on:
		LogBatch.out("SEAWALL %.1f a Grappler-class clubs the wall at segment %d (%.0f, %.0f)" % [_clock, si, p2.x, p2.y])
	if Game.gore != null:
		var hp: Vector3 = Swarm.bpos(c)
		Game.gore.dust(Vector3(p2.x - n.x * 4.0, hp.y + 4.0, p2.y - n.y * 4.0), 1.2)


func _tank_landed(c: Dictionary, si: int) -> void:
	if Game.gore != null:
		Game.gore.dust(Swarm.bpos(c), 3.0)
	if si >= 0:
		_climb_lure(si)
		_lead_inland(c, si)
		_landed.append([c, si, _clock])


## DOWN IN THE CITY OFF THE WALL (the Developer's playtest 2026-11-28 #7/#14: "tanks acting strangely after jumping down from wall, they
## should go into the city?", "tanks shaking back and forth on the spot"): a lure only went out now and then (one a segment per 30 s,
## four at most, none in the pour), and nothing put the one landed on it: it went for the wall's own nearest prey across the concrete,
## walked into the land face and was set back on it every tick, shaking there. Now each one lands on a lure's trail (the nearest
## one going, or one of its own out from that segment) and is kept on one while it's still down by the wall (_landed_tick).
const LAND_LEAD_R := 900.0  # m: a lure this near takes it
const LAND_LURE_MAX := 10  # climbers' lures alive at most, the ones put out for those already down included
const LAND_KEEP_S := 60.0  # s it's watched after it lands
var _landed: Array = []  # [creature, segment, _clock it landed]
var _landed_t := 0.0


func _lead_inland(c: Dictionary, si: int) -> void:
	if Game.swarm == null or Game.allies == null or not Swarm.balive(c):
		return
	var pr = c.get("prey")
	if pr is Lure and (pr as Lure).alive or Game.swarm.yielded(int(c["id"])):
		return
	var p: Vector3 = Swarm.bpos(c)
	var u: Lure = null
	var bd := LAND_LEAD_R * LAND_LEAD_R
	var climbs := 0
	for l: Lure in _lures:
		if not l.alive:
			continue
		climbs += 1 if l.climb else 0
		var d := Vector2(l.pos.x - p.x, l.pos.z - p.z).length_squared()
		if d < bd:
			bd = d
			u = l
	if u == null and not pour_pts.is_empty() and climbs < LAND_LURE_MAX and si >= 0:
		_climb_lure_t[si] = Time.get_ticks_msec() / 1000.0
		_lure_out(si)
		u = _lures.back()
		u.climb = true
	if u != null:
		Game.swarm.story_prey(c, u)


func _landed_tick(dt: float) -> void:
	_landed_t -= dt
	if _landed_t > 0.0 or _landed.is_empty():
		return
	_landed_t = 1.0
	for i in range(_landed.size() - 1, -1, -1):
		var e: Array = _landed[i]
		var c: Dictionary = e[0]
		if not Swarm.balive(c) or _clock - float(e[2]) > LAND_KEEP_S or float(c.get("wclimb", 0.0)) > 0.0:
			_landed.remove_at(i)
			continue
		_lead_inland(c, int(e[1]))

## THE WALL AS PREY: registered once Allies is up; exposed near the BETA's formations; dead with their segments.
func _units_tick(dt: float) -> void:
	if Game.allies == null:
		return
	_posts_tick(dt)
	if not _bp_def:
		_breach_points(-1)  # (the story's "sw_breach" / "sw_city" there from the start: a debug scene at the breach beat)
	if not _reg:
		_reg = true
		for i in range(TARGET_EVERY / 2, seg_mid.size(), TARGET_EVERY):
			var u := WallUnit.new()
			u.owner = self
			u.seg = i
			var at := Vector2(seg_mid[i].x, seg_mid[i].z) + seg_n[i] * (_hw - 3.0)  # (just inside the face: they press into it)
			u.pos = Vector3(at.x, Terrain.height(at.x, at.y), at.y)
			u.sim_pos = u.pos
			Game.allies.register(u)
			_units.append(u)
	if _log_on and Game.swarm != null:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 10.0
			var bl := []
			var adv: Dictionary = {}
			var mn = get_tree().current_scene
			var st = mn.story if mn != null and "story" in mn else null
			if st != null and "_advancing" in st:
				adv = st._advancing
			for bi in Game.swarm.blobs.size():
				var b: Dictionary = Game.swarm.blobs[bi]
				bl.append("(%.0f, %.0f)%s%s%s v%.1f" % [b["pos"].x, b["pos"].z, " ENG" if b.get("engaged", false) else "", " ADV" if adv.has(bi) else "", " WALLED" if b.get("walled", false) else "", (b["vel"] as Vector3).length()])
			var ex := 0
			for u in _units:
				ex += 1 if u.exposed else 0
			var alive := 0
			for cc in Game.swarm.creatures:
				alive += 1 if Swarm.balive(cc) else 0
			var guns := 0
			for g in _ngun:
				guns += gun_alive[g]
			var posts := 0
			var laid := 0
			for g in range(_ngun, gun_alive.size()):
				posts += gun_alive[g]
				var pu = _post_unit[g - _ngun] if g - _ngun < _post_unit.size() else null
				laid += 1 if pu != null and pu.alive and pu.aim != Vector3.INF else 0
			var up := 0
			for cc in Game.swarm._active:
				if Swarm.balive(cc) and float(cc.get("wclimb", 0.0)) >= CLIMB_S:
					up += 1
			LogBatch.out("WALL LOG: blobs %s | active %d | exposed %d | integrity %.3f | BETA alive %d | guns %d | vehicles %d (%d laid on BETA) | on the walkway %d" % [", ".join(bl), Game.swarm._active.size(), ex, integrity(), alive, guns, posts, laid, up])
	_expose_t -= dt
	if _expose_t > 0.0 or Game.swarm == null:
		return
	_expose_t = 0.5
	var sw = Game.swarm
	var hx := Hitch.ts()
	for u in _units:
		u.alive = seg_broken[u.seg] == 0
		u.exposed = false
		if not u.alive or (pour_on and _hole_near(u.seg) >= 0):
			continue  # (THE POUR: by a hole the wall's no prey: the hole's lure is, and they go through)
		for b in sw.blobs:
			if not b.get("asleep", false) and Vector2(b["pos"].x - u.pos.x, b["pos"].z - u.pos.z).length() < EXPOSE_R + float(b.get("rz_m", 0.0)):
				u.exposed = true
				break
	hx = Hitch.lap2("seawall.expose", hx)
	if not Net.is_host():
		return
	# BREAK: from every formation halted near the wall, a few more broken off its mass each tick (on the ground where they
	# stand, as the swarm's own break-off does), to go at the wall.
	for bi in sw.blobs.size():
		var b: Dictionary = sw.blobs[bi]
		var pouring := pour_on and breach_near(b["pos"], POUR_BREAK_R)  # (THE POUR: a mass by an open hole goes into it)
		if b.get("asleep", false) or not (b.get("engaged", false) or b.get("walled", false) or pouring) or not (pouring or _near_wall(b["pos"], EXPOSE_R + float(b.get("rz_m", 0.0)))):
			continue
		var bp: Vector3 = b["pos"]
		var left := int(BREAK * (POUR_BREAK_K if pouring else 0.5))  # (THE POUR: far faster by a hole: 120-250 behind the wall at the most in 2 full runs, 2026-11-06)
		var mine := _break_lists(b)
		var pick: Array = mine[0] + mine[1]
		if not pouring:
			# (the Developer 2026-11-28: "Inrease grappler ratio in the waves a little bit and allow htem to bash the wall ineffectually so its not
			# quite as much tank class spam": the Grapplers in a walled mass go first (a few a wave), or the Tank-class all went before them)
			pick = mine[1].filter(func(x): return Swarm.bkind(x) == "grappler") + pick
		if pouring:
			# (the Developer's playtest 2026-11-09: "ridiculous wave here of 100% grappelrs why???": everything but Tank-class went first, so the Grapplers
			# came off a wave together: now each tick's share in the mass's own mix)
			var nt := roundi(float(left) * mine[0].size() / maxf(float(mine[0].size() + mine[1].size()), 1.0))
			pick = mine[0].slice(0, nt) + mine[1].slice(0, left - nt)
		for c in pick:
			if left <= 0:
				break
			if Swarm.bdet(c):
				continue  # (a Grappler listed twice: gone already)
			var off: Vector3 = Swarm.boff(c)
			var wx := bp.x + off.x
			var wz := bp.z + off.z
			# (a hole's own allowance: MAX_ACTIVE, 320, was always full with the wall's hunters, so nothing broke off to go through: 35-77 behind
			# the wall at the most in 2 full runs, 2026-11-06)
			if sw._active.size() >= (maxi(POUR_ACTIVE, sw.mission_cap) if pouring else sw.max_active):
				# (the Developer's playtest 2026-11-28 #2, "tanks standing still here not doing much": with the cap full (the hold's 200: the
				# fights on the beach and the wall fill it) a walled mass stood on the beach in front of the flight for minutes, and this pass gave up on every formation after
				# it, the pours' too. Full, a walled one's members within SEEN_BREAK_R of a pilot still come off, SEEN_EXTRA over the cap at
				# the most (the hold's perf cap is the fights' cost: never past the game's own MAX_ACTIVE by more); the rest wait in the
				# mass; the next formation is looked at all the same)
				if pouring or sw._active.size() >= sw.max_active + SEEN_EXTRA:  # (not up to MAX_ACTIVE: 320 in the hold cost the bench's 1% low 40 -> 29 fps, 2026-11-28)
					break
				if not sw.near_human(Vector3(wx, 0.0, wz), SEEN_BREAK_R):
					continue
			# (THE FLOOD gone, the Developer 2026-11-08: "stop just spawning stuff AT the breach ... they should always stream in from the ocean":
			# these came out of the rubble in the hole from up to a kilometre away. Now on the ground where they stand, and walk to it.)
			Swarm.set_bdet(c, true)
			Swarm.set_bpos(c, Vector3(wx, Terrain.height(wx, wz), wz))
			sw._glide_reset(int(c["id"]))  # (as Swarm._activate breaks one off)
			sw._nd[int(c["id"])] = 0.0
			sw._active.append(c)
			b["pinned"].append(c)
			left -= 1
			if pouring:
				_send_through(c)
	Hitch.lap_s("seawall.break", hx)


## THE WALKWAY'S ARMOUR (see POST_EVERY): spawned on the first tick (every machine, in the same order: Allies' ids), then each post alive
## while its vehicle is (the passes read gun_alive), and those Tank-class at one onto it.
func _posts_tick(dt: float) -> void:
	if _post_unit.is_empty() and not _post_seg.is_empty():
		for j in _post_seg.size():
			var p: Vector3 = gun_pos[_ngun + j]
			var gi: int = Game.allies.spawn_group({"name": "sw_post_%d" % j, "type": _post_type[j], "at": [p.x, p.z],
				"face": rad_to_deg(_post_yaw[j]), "orders": "hold"})
			var u = (Game.allies.groups[gi]["units"] as Array)[0] if gi >= 0 else null
			if u != null:
				u.def = u.def.duplicate()
				u.def["_dz"] = tan(-u.gmin)  # (its gun's floor: nothing nearer under the edge than that, Allies._scan / _weapons)
				u.troops_n = 0  # (an IFV's squad stays aboard: no room on the walkway, and 22 squads' rifles cost the frame, perf 2026-12-05)
			_post_unit.append(u)
		Game.allies.unit_destroyed.connect(_on_post_dead)
		LogBatch.out("SEAWALL: %d guns, %d vehicles posted on the walkway (%s)" % [_ngun, _post_seg.size(), "/".join(POST_TYPES)])
	if _post_hot and Net.is_host():
		_post_hot = false
		_posts_latch()
	_post_t -= dt
	if _post_t > 0.0:
		return
	_post_t = 0.5
	_posts_face_sea()
	for j in _post_unit.size():
		var u = _post_unit[j]
		gun_alive[_ngun + j] = 1 if u != null and u.alive and seg_broken[_post_seg[j]] == 0 else 0


## THE BEACH FIRST (the Developer 2026-12-09 #15: "units on the wall firing into the city when there are targets on the beach"): a
## walkway vehicle with BETA on the sea side in its reach holds its guns out to sea (Allies' focus cone: the scan and its kept
## target both, POST_SEA_COS either side of straight out); none out there, it's free to turn on the ones in the streets.
## One pass over the swarm's awake ones into a coarse grid of the sea side's, then each post reads the cells in its reach.
const POST_SEA_COS := 0.0  # (cos of the cone's half width: 90 deg each way, the whole sea side of the post)
const POST_SEA_CELL := 250.0
func _posts_face_sea() -> void:
	var sw = Game.swarm
	if sw == null or _post_unit.is_empty():
		return
	var grid := {}
	for c: Dictionary in sw._active:
		if not Swarm.balive(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		if _inland(p):
			continue
		grid[Vector2i(floori(p.x / POST_SEA_CELL), floori(p.z / POST_SEA_CELL))] = true
	for j in _post_unit.size():
		var u = _post_unit[j]
		if u == null or not u.alive:
			continue
		var sea := false
		if not grid.is_empty():
			var reach := float(u.def.get("_reach", 0.0)) * float(u.rk)
			var n := ceili(reach / POST_SEA_CELL)
			var cx := floori(u.pos.x / POST_SEA_CELL)
			var cz := floori(u.pos.z / POST_SEA_CELL)
			for gx in range(cx - n, cx + n + 1):
				for gz in range(cz - n, cz + n + 1):
					if grid.has(Vector2i(gx, gz)):
						sea = true
						break
				if sea:
					break
		u.focus_on = sea
		if sea:
			u.focus_dir = seg_n[_post_seg[j]]
			u.focus_cos = POST_SEA_COS


func _on_post_dead(u) -> void:
	var j := _post_unit.find(u)
	if j >= 0:
		gun_alive[_ngun + j] = 0  # (now: those going at it pick again, not after it's a wreck)
		LogBatch.out("SEAWALL: the walkway's %s (post %d, segment %d) wrecked, t %.1f" % [u.type, j, _post_seg[j], _clock])


## The Tank-class at a vehicle's post (both passes: "feed" on it, "wgk" its post) onto it, as one that lands on a vehicle anywhere; it
## full (POST_CLING), off elsewhere.
func _posts_latch() -> void:
	var sw = Game.swarm
	if sw == null:
		return
	for c: Dictionary in sw._active:
		if not c.has("feed") or not Swarm.balive(c) or Swarm.blatched(c):
			continue
		var j := int(c.get("wgk", -1)) - _ngun
		if j < 0 or j >= _post_unit.size():
			continue
		var u = _post_unit[j]
		if u == null or not u.alive:
			continue
		_off_the_gun(c)
		c.erase("wgun")
		if (sw.latched.get(u.slot, []) as Array).size() < POST_CLING:
			sw._latch_on(c, u)
		elif c.has("wtp"):
			_tank_pick(c, c["wtp"], _post_seg[j], _hw + 0.5, WR_LEAP)


## A vehicle's post on a segment that's come down: the vehicle with it, its wreck on the heap.
func _post_fall(j: int) -> void:
	if j < 0 or j >= _post_unit.size() or _post_unit[j] == null:
		return
	var u = _post_unit[j]
	var g := Terrain.height(u.pos.x, u.pos.z)
	u.pos.y = g + (u.pos.y - g) * RUBBLE_K * 0.7
	u.sim_pos = u.pos
	u.hull_dirty = true
	if u.alive and Game.allies.authority:
		Game.allies._destroy(u, "the wall gave way")
	else:
		Game.allies._place(u)


## Done at a gun (or called away from it): feet back on the walkway, walking again.
func _off_the_gun(c: Dictionary) -> void:
	if c.has("wgc"):
		c.erase("wgc")
		c.erase("wga")
		c.erase("feed")


## The guns being torn at: rocking, leaning further as they go, sparks and dust, the steel groaning. Looks only (the host's: its Tank-class).
func _maul_tick(dt: float) -> void:
	if _mauled.is_empty():
		return
	var sc = get_tree().current_scene
	var pl = sc.get("player") if sc != null else null
	for k in _mauled.keys():
		var m: Array = _mauled[k]
		var live := gun_alive[k] != 0
		var gone: bool = not live or _clock - float(m[0]) > 0.6
		var d := (pl.pos as Vector3).distance_to(gun_pos[k]) if pl != null and is_instance_valid(pl) else INF
		if gone or d > GUN_MAUL_R:
			if live:
				_gun_draw(k, _gun_xf[k])
			if gone:
				_mauled.erase(k)
			continue
		var s := float(m[1])
		var a := 0.012 + 0.05 * s
		var xf: Transform3D = _gun_xf[k]
		xf.basis = xf.basis * Basis.from_euler(Vector3(sin(_clock * 13.0 + k) * a + s * 0.1 * cos(float(k)), 0.0, sin(_clock * 9.7 + k * 2.0) * a + s * 0.1 * sin(float(k))))
		_gun_draw(k, xf)
		m[2] = float(m[2]) - dt
		if float(m[2]) <= 0.0:
			m[2] = randf_range(0.35, 0.9)
			var at: Vector3 = gun_pos[k] + Vector3(randf_range(-5.0, 5.0), randf_range(0.0, 7.0), randf_range(-5.0, 5.0))
			if _sfx == null:
				_sfx = DFx.new()
				add_child(_sfx)
			_sfx.flash(at, 1.2, 4.0, 0.1, Color(1.0, 0.8, 0.45, 1.0))
			if Game.gore != null:
				Game.gore.dust(at, 2.5)
			if sc.get("sfx") != null:
				sc.sfx.play("crest_clang", clampf(-6.0 - d / 40.0, -30.0, -6.0), 0.12, d, 0.6)


## A Tank-class up the wall or on the walkway drawn there: the swarm draws its creatures on the ground, raised by their
## "lift" (a leap's height); this one's is its height over the ground under it (0 again once it's down the far side).
func _lift(sw, c: Dictionary, on_face := false) -> void:
	var p: Vector3 = Swarm.bpos(c)
	var h := Terrain.height(p.x, p.z)
	var l := maxf(p.y - h, 0.0)
	# (the Developer's playtest 2026-11-06, "cant shoot tanks climbing": c["pos"] up there AND the lift on top of it put their hit
	# volume, and every aim point, at twice their height: Swarm.trace, Weapons, Wingman all add the lift to pos)
	Swarm.set_bpos(c, Vector3(p.x, h, p.z))
	if not on_face and not c.has("wface") and absf(l - float(Swarm.blift_or(c, -1.0))) < 0.05:
		return  # (along the walkway: the same lift as last frame, the instance's data already set)
	Swarm.set_blift(c, l)
	if on_face:
		c["wface"] = true
		sw._set_lift(c, l + CLIMB_CODE)  # (swarm.gdshader: flat against the wall, nose up)
	else:
		c.erase("wface")
		sw._set_lift(c, l)


## BREAK's picks from formation b: [its Tank-class, the rest] still in the mass, from its own chunks (perf sweep
## 2026-11-05: a walk of the whole swarm, offshore formations and all, per formation by the wall every half second, was
## a 6 ms frame in the pour). At a standing wall the Tank-class go first (they're the ones that climb it), the rest
## after; at a hole (pouring) the rest first. Never a Laser-class.
func _break_lists(b: Dictionary) -> Array:
	var tanks: Array = []
	var rest: Array = []
	var al := Swarm._cur._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var dt := Swarm._cur._det
	var kk := Swarm._cur._ki
	for ch: Dictionary in b["chunks"].values():
		for c: Dictionary in ch["list"]:
			var id: int = c["id"]
			if dt[id] != 0 or al[id] == 0:
				continue
			var k: int = kk[id]
			if k == Swarm.K_LASER:
				continue
			(tanks if k == Swarm.K_TANK else rest).append(c)
	return [tanks, rest]


## A formation's mass moving to `to` (Swarm.move_formation, its march): kept FORM_STOP m out from a standing segment's sea
## face (its members aren't stepped one by one, so the barrier can't hold them: the mass stops, "walled", and BREAK sends
## them in). Past the wall, or at a breach, it moves on.
const FORM_STOP := 60.0
const FORM_STOP_MAX := 520.0
## (the Developer's playtest 2026-11-28 #10/#12, "a wave of tanks just seemed to disappear": the segment grid only reaches ~250 m off
## the wall, a wide wave's stop up to FORM_STOP_MAX: a mass held 400 m out was past the grid, rolled in unheld, met the grid
## and was snapped back out 150-300 m in one step, over and over: SWARM POP-IN CLOSE beside the pilots. Now the cells round it
## out to the stop's reach are looked in too.)
const FORM_STOP_RING := 3  # cells (CELL m each) round `to`: past FORM_STOP_MAX
func formation_stop(b: Dictionary, to: Vector3) -> Vector3:
	if b.has("sq"):
		var col := _sq_front(b, to)  # (THE COLUMN: squeezed for a hole, at it or going through it)
		if col != Vector3.INF:
			return col
	var gk := Vector2i(floori(to.x / CELL), floori(to.z / CELL))
	var cell = _grid.get(gk)
	if cell == null:
		var ra := Vector2(to.x, to.z).distance_to(ARC_C)
		if ra < _arc_lo - _hw - FORM_STOP_MAX - CELL or ra > _arc_hi + _hw + FORM_STOP_MAX + CELL:
			return to  # (nowhere near the wall: no look round)
		var near: Array = []
		for r in range(1, FORM_STOP_RING + 1):
			for gz in range(gk.y - r, gk.y + r + 1):
				for gx in range(gk.x - r, gk.x + r + 1):
					if maxi(absi(gx - gk.x), absi(gz - gk.y)) != r:
						continue
					var cl = _grid.get(Vector2i(gx, gz))
					if cl != null:
						near.append_array(cl)
			if not near.is_empty():
				break
		if near.is_empty():
			return to
		cell = near
	var p2 := Vector2(to.x, to.z)
	var si := -1
	var bd := INF
	for seg in cell:
		var a: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - a
		var t := clampf((p2 - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p2.distance_squared_to(a + ab * t)
		if d < bd:
			bd = d
			si = int(seg[2])
	if seg_broken[si] != 0:
		return _sq_gate(b, si, p2, to) if b.has("sq") else _hole_meet(b, si, p2, to)
	var s := (p2 - seg_a[si]).dot(seg_n[si])
	if s < -_hw:
		return to
	var stop := _hw + maxf(FORM_STOP, minf(_reach(b, seg_n[si]).x + 20.0, FORM_STOP_MAX))  # (its own depth: wide waves' masses drawn through the wall otherwise)
	if s >= stop:
		return to
	b["walled"] = true
	var at := p2 + seg_n[si] * (stop - s)
	return Vector3(at.x, to.y, at.y)


## THE COLUMN (a player's report, NDIV-S: "the soldier class just phasing trough the wall"): a wave sent at a hole (pour_hole) rolled
## through it as its whole mass, 500-800 m across (its rx x FORM_SPREAD), and a formation's members aren't stepped one by one: every
## one either side of the 100 m gap was drawn walking through the standing concrete. Now WaveDirector squeezes such a wave as it's
## put out on the beach (where it appears): its places across the hole's line pressed into a column SQ_W of the hole's length wide,
## their depth as it was (FORM_STOP holds a mass by it). Its mass goes through only in the hole's middle: in front of the hole it's
## held on the stop line, as at a standing piece, and slid in by its own step till it's within SQ_LANE of the middle (_sq_gate);
## then kept in that lane (_sq_lane) till its rear is out past the land face. Its next launch at anything else lays its places
## back as they were. On every machine (the host's "wallsq" fx); the mass's way is the host's, as always.
## (THE SEAWALL leftovers, the Developer 2026-12-18 "fix the seawall leftovers": a wave NOT sent at a hole that slid along the stop
## line into one still went through it whole (the headless check: up to 41 of a 380 in the concrete either side); now any mass
## meeting a hole is squeezed for it there (_hole_meet): at once out of every human's sight (POP_CLEAR from its edge), else closing in
## at SQ_RUN while it's held on the stop line, the pour taking its members off it meanwhile as at a standing piece.)
const SQ_W := 0.4  # (of the hole's length: the column's width, 40 m of a 100 m piece)
const SQ_LANE := 0.15  # (of it, either side of the middle: where the mass goes through; 20 + 15 of the 50 m, a Destroyer's width spare)
const SQ_SAME := 0.9995  # (a hole on the same leg of the wall as the column's: its normal within ~2 deg)
const SQ_PAST := 30.0  # m past the rear's reach (rz_m) beyond either face: through, the lane let go
const SQ_MARGIN := 8.0  # m between the column's edge and the hole's end at the least (the lane narrowed for it)
const SQ_RUN := 22.0  # m/s: a mass squeezed at a hole in sight closes in this fast at its flanks (a Tank-class's run)


## Host (WaveDirector's launch, _hole_meet): this formation squeezed for hole h (a breached segment), or (h < 0) laid back as it
## was; run > 0: closing in at that (m/s, its outermost member), else at once. Its places as they were before any squeeze are kept
## (b["sq"]: "o" each member's, "hm" its own place under a put-back); the members are laid in their places SQ_BATCH a frame
## (_sq_run: 48 were 0.37 ms in the headless check), over and over while it closes in; b["sq_busy"] till they're all there.
const SQ_BATCH := 32
var _sq_jobs: Array = []  # {b, i: the next member, o, hm, u: along the hole (ZERO: laid back), k: across it, scaled, t0, tk: s to close in, kp: this pass's k}
func squeeze(b: Dictionary, h: int, run := 0.0) -> void:
	var sw = Game.swarm
	b.erase("wd")  # (its reach looked at again: _reach)
	if sw == null or (h < 0 and not b.has("sq")) or h >= seg_a.size():
		return
	var cr: Array = b["creatures"]
	var orig := PackedVector3Array()
	var homes := {}
	if b.has("sq"):
		orig = b["sq"]["o"]
		homes = b["sq"]["hm"]
	else:
		orig.resize(cr.size())
		for i in cr.size():
			var id: int = cr[i]["id"]
			orig[i] = sw._off[id]
			if sw._home.has(id):
				homes[id] = sw._home[id]
	var u := Vector2.ZERO
	var k := 1.0
	var ext := 0.0
	var had := b.has("sq")
	b.erase("sq_x")
	b.erase("sq")
	if h >= 0:
		var ab := seg_b[h] - seg_a[h]
		u = ab.normalized()
		var half := ab.length() * SQ_W * 0.5
		for o in orig:
			ext = maxf(ext, absf(o.x * u.x + o.z * u.y))
		for o: Vector3 in homes.values():
			ext = maxf(ext, absf(o.x * u.x + o.z * u.y))
		k = half / ext if ext > half else 1.0
		b["sq"] = {"h": h, "o": orig, "hm": homes, "w": minf(ext, half)}
	for j in range(_sq_jobs.size() - 1, -1, -1):
		if is_same(_sq_jobs[j]["b"], b):
			_sq_jobs.remove_at(j)
	b.erase("sq_busy")
	if had or k < 1.0:  # (already narrower than the column, never squeezed: nothing to lay)
		var tk := ext * (1.0 - k) / run if run > 0.0 and k < 1.0 and not had else 0.0
		_sq_jobs.append({"b": b, "i": 0, "o": orig, "hm": homes, "u": u, "k": k, "t0": _clock, "tk": tk, "kp": k})
		b["sq_busy"] = true
		if Net.online() and Net.is_host():
			Net.send_fx("wallsq", Vector3(sw.blobs.find(b), h, run if tk > 0.0 else 0.0), Vector3.ZERO)


## Its place across the hole's line scaled by k (u: along the wall; ZERO: as it was), the rest as it was.
static func _sq_off(o: Vector3, u: Vector2, k: float) -> Vector3:
	var o2 := Vector2(o.x, o.z)
	var r := o2 - u * o2.dot(u) * (1.0 - k)
	return Vector3(r.x, o.y, r.y)


func _sq_run() -> void:
	var sw = Game.swarm
	if sw == null:
		_sq_jobs.clear()
		return
	var left := SQ_BATCH
	while left > 0 and not _sq_jobs.is_empty():
		var j: Dictionary = _sq_jobs[0]
		var b: Dictionary = j["b"]
		var cr: Array = b["creatures"]
		var orig: PackedVector3Array = j["o"]
		var homes: Dictionary = j["hm"]
		var u: Vector2 = j["u"]
		var bp: Vector3 = b["pos"]
		var i: int = j["i"]
		if i == 0:
			# (a pass's k: closing in, as far as it's got by now; at once, the column's)
			var tk: float = j["tk"]
			var f := 1.0 if tk <= 0.0 else (_clock - float(j["t0"])) / tk
			j["kp"] = float(j["k"]) if f >= 1.0 else lerpf(1.0, float(j["k"]), maxf(f, 0.0))
		var k: float = j["kp"]
		var n := mini(orig.size(), cr.size())
		while i < n and left > 0:
			var c: Dictionary = cr[i]
			var id: int = c["id"]
			if homes.has(id):
				sw._home[id] = _sq_off(homes[id], u, k)  # (its own place, while a put-back has it elsewhere: with the rest)
			else:
				sw._home.erase(id)
			_sq_put(sw, b, c, _sq_off(orig[i], u, k), bp)
			i += 1
			left -= 1
		j["i"] = i
		if i >= n:
			if k == float(j["k"]):
				_sq_jobs.pop_front()
				b.erase("sq_busy")
			else:
				j["i"] = 0  # (closing in: round again)
				_sq_jobs.push_back(_sq_jobs.pop_front())  # (another mass's turn, if there's one)


## One member's place in its mass: the place (as THE PUT-BACK sets it), and where it's drawn if it's in the mass now.
func _sq_put(sw, b: Dictionary, c: Dictionary, off: Vector3, bp: Vector3) -> void:
	var id: int = c["id"]
	sw._set_place(c, b, off)
	if sw._det[id] == 0 and Swarm.balive(c) and (sw._fl[id] & Swarm.F_LATCHED) == 0:
		sw._pos[id] = Vector3(bp.x + off.x, bp.y, bp.z + off.z)
		sw._place(c)


## A squeezed mass's next place `to`: in its lane through a hole (_sq_lane), or at its own hole (in front of its span: the
## grid's look round can find a standing neighbour nearer at the stop line's reach) through _sq_gate; INF: neither, as any mass.
func _sq_front(b: Dictionary, to: Vector3) -> Vector3:
	if b.has("sq_x"):
		var lane := _sq_lane(b, to)
		if lane != Vector3.INF:
			return lane
	var h := int(b["sq"]["h"])
	if seg_broken[h] == 0:
		return Vector3.INF
	var p2 := Vector2(to.x, to.z)
	var ab := seg_b[h] - seg_a[h]
	var t := (p2 - seg_a[h]).dot(ab) / ab.length_squared()
	if t < 0.0 or t > 1.0:
		return Vector3.INF
	return _sq_gate(b, h, p2, to)


## A squeezed mass at a hole (si), `to` its next place: through it in the lane, or held on the stop line and slid in toward it.
func _sq_gate(b: Dictionary, si: int, p2: Vector2, to: Vector3) -> Vector3:
	var s := (p2 - seg_a[si]).dot(seg_n[si])
	var stop := _hw + maxf(FORM_STOP, minf(_reach(b, seg_n[si]).x + 20.0, FORM_STOP_MAX))
	if s >= stop or s < -_hw:
		return to  # (still out beyond the stop line; or on the land side already)
	var ab := seg_b[si] - seg_a[si]
	var u := ab.normalized()
	var mid := seg_a[si] + ab * 0.5
	var al := (p2 - mid).dot(u)
	var lane := _sq_lane_w(b, ab.length())
	var same := lane >= 0.0 and seg_n[si].dot(seg_n[int(b["sq"]["h"])]) > SQ_SAME
	var cur: Vector3 = b["pos"]
	if (Vector2(cur.x, cur.z) - seg_a[si]).dot(seg_n[si]) < -_hw:
		return to  # (coming back out from the land side: as any mass at a hole)
	if same and not b.has("sq_busy") and (absf(al) <= lane or absf((Vector2(cur.x, cur.z) - mid).dot(u)) <= lane + 0.01):
		# (in the lane, or slid to its edge last step: in, its sideways drift held to the lane (a way aimed just past the lane's
		# edge pulled it back out every step: the headless check's first run stood it on the stop line for good))
		b["sq_x"] = si
		var la := p2 - u * (al - clampf(al, -lane, lane))
		return Vector3(la.x, to.y, la.y)
	# (held as at a standing piece; slid in toward the middle by its own step (still closing in: up to the lane's edge, and in
	# once it's done). A hole on another leg of the wall: only held, its column would cross that hole's line aslant)
	var at := mid + u * al + seg_n[si] * stop
	if same:
		var stp := Vector2(to.x - cur.x, to.z - cur.z).length()
		at -= u * signf(al) * clampf(absf(al) - lane, 0.0, stp)
	b["walled"] = true
	return Vector3(at.x, to.y, at.y)


## A mass meeting a hole (si) that isn't squeezed for one (a wave sent elsewhere, slid along the stop line into it; a stream): as a
## squeezed one from here on (squeeze, _sq_gate), held on the stop line till it's narrow enough. Out of every human's sight, or no
## wider than the column already, at once; in sight, closing in at SQ_RUN (no 400 m jump beside a pilot). Out beyond the stop
## line, or from the land side: as before.
func _hole_meet(b: Dictionary, si: int, p2: Vector2, to: Vector3) -> Vector3:
	var n := seg_n[si]
	var s := (p2 - seg_a[si]).dot(n)
	var r := _reach(b, n)
	if s >= _hw + maxf(FORM_STOP, minf(r.x + 20.0, FORM_STOP_MAX)) or s < -_hw:
		return to
	var cur: Vector3 = b["pos"]
	if (Vector2(cur.x, cur.z) - seg_a[si]).dot(n) < -_hw:
		return to
	var sw = Game.swarm
	var narrow := r.y <= (seg_b[si] - seg_a[si]).length() * SQ_W * 0.5
	var seen: bool = sw != null and sw._human_d(cur) - float(b.get("er", 0.0)) < Swarm.POP_CLEAR
	squeeze(b, si, SQ_RUN if seen and not narrow else 0.0)
	if not b.has("sq"):
		return to  # (no swarm: as before)
	return _sq_gate(b, si, p2, to)


## A mass's reach either side of its middle across the wall at a piece with normal n (x: its deepest member's, at the least its
## rz_m; y: its half-width along that piece), for FORM_STOP and THE COLUMN. Every living member's place, the broken-off ones' too
## (put back, they're drawn there: THE PUT-BACK); looked at again at another leg of the wall, after WD_TTL s, or at its next launch
## (squeeze). (THE SEAWALL leftovers, 2026-12-18: rz_m is the layout's depth, not its deepest member's: in the headless check one of
## a formation held at a standing piece stood in the concrete 72% of the time, its deepest 374 m out with its rz_m 330. The _reach
## gap after NDIV-2C, the same day: only the ones in the mass counted, so with its wall side broken off (fighting at the face) a
## held mass closed in by the rest's depth, 58 m in the forced headless check, and a Destroyer-class put back at its own place
## was drawn 38 m into the sea face, past the line once it broke off again.) ~0.3 ms a look for 380.
const WD_TTL := 10.0
func _reach(b: Dictionary, n: Vector2) -> Vector2:
	var wd = b.get("wd")
	if wd != null and (wd[0] as Vector2).dot(n) > SQ_SAME and _clock - float(wd[2]) < WD_TTL:
		return wd[1]
	var dn := float(b.get("rz_m", 0.0))
	var du := 0.0
	var sw = Game.swarm
	if sw != null:
		for c: Dictionary in b["creatures"]:
			if not Swarm.balive(c):
				continue
			var o: Vector3 = sw._off[int(c["id"])]
			dn = maxf(dn, absf(o.x * n.x + o.z * n.y))
			du = maxf(du, absf(o.x * n.y - o.z * n.x))
	var rv := Vector2(dn, du)
	b["wd"] = [n, rv, _clock]
	return rv


## The lane's half-width at a hole `l` m long for this column: SQ_LANE of it, less if the column's too wide for that (another,
## shorter hole); < 0: it doesn't go through that one.
func _sq_lane_w(b: Dictionary, l: float) -> float:
	return minf(l * SQ_LANE, l * 0.5 - float(b["sq"].get("w", 0.0)) - SQ_MARGIN)


## Going through hole sq_x: kept within SQ_LANE of its middle till the rear's out past the land face (or it's back out to sea);
## then INF, the lane let go.
func _sq_lane(b: Dictionary, to: Vector3) -> Vector3:
	var h := int(b["sq_x"])
	var p2 := Vector2(to.x, to.z)
	var s := (p2 - seg_a[h]).dot(seg_n[h])
	var rz := _reach(b, seg_n[h]).x
	if s < -_hw - rz - SQ_PAST or s > _hw + maxf(FORM_STOP, minf(rz + 20.0, FORM_STOP_MAX)) + SQ_PAST:
		b.erase("sq_x")
		return Vector3.INF
	var ab := seg_b[h] - seg_a[h]
	var u := ab.normalized()
	var lane := maxf(_sq_lane_w(b, ab.length()), 0.0)
	var al := (p2 - (seg_a[h] + ab * 0.5)).dot(u)
	if absf(al) <= lane:
		return to
	var at := p2 - u * (al - clampf(al, -lane, lane))
	return Vector3(at.x, to.y, at.y)


## THE FORT-CLASS AT THE WALL (FortClass's THE MARCH, its goal and hunt_r): one on the sea side marches on the nearest
## standing segment (its goal on the face, FORT_GOAL_OFF m out: its acid's reach), turning on a pilot only within
## FORT_HUNT_R; the wall holds it (set back on the face, as the swarm); once a breach is open within its reach it goes
## on through it, to the city behind (FORT_INLAND m in).
const FORT_GOAL_OFF := 45.0
const FORT_HUNT_R := 260.0
const FORT_INLAND := 1500.0
const FORT_HOLE_R := 1800.0
func _fort_march(f, p2: Vector2) -> void:
	var si := -1
	var bd := INF
	var open := -1
	var od := INF
	for i in seg_mid.size():
		var d := p2.distance_to(Vector2(seg_mid[i].x, seg_mid[i].z))
		if seg_broken[i] != 0:
			if d < od and ((i > 0 and seg_broken[i - 1] != 0) or (i + 1 < seg_broken.size() and seg_broken[i + 1] != 0)):  # (two segments wide or more: it fits)
				od = d
				open = i
		elif d < bd:
			bd = d
			si = i
	if si < 0:
		return
	var s := (p2 - seg_a[si]).dot(seg_n[si])
	if s < -_hw:
		return  # (past the wall: the city's)
	f.marching = true
	f.hunt_r = FORT_HUNT_R
	if open >= 0 and od < FORT_HOLE_R:
		# (the Developer's playtest 2026-11-09: "a fort could get through a breach this big if it wanted": from all along the beach; to the mouth first, then in)
		var mid2 := Vector2(seg_mid[open].x, seg_mid[open].z)
		var sh := (p2 - seg_a[open]).dot(seg_n[open])
		var lat := absf((p2 - mid2).dot(Vector2(-seg_n[open].y, seg_n[open].x)))
		var g := mid2 - seg_n[open] * FORT_INLAND if lat < 70.0 or sh < _hw + 60.0 else mid2 + seg_n[open] * (_hw + 90.0)
		f.goal = Vector3(g.x, 0.0, g.y)  # (through the breach)
		return
	var g2 := Vector2(seg_mid[si].x, seg_mid[si].z) + seg_n[si] * (_hw + FORT_GOAL_OFF)
	f.goal = Vector3(g2.x, 0.0, g2.y)
	if s < _hw + 10.0 and s > -_hw:
		# (the wall holds it: set back on the face)
		var back := p2 + seg_n[si] * (_hw + 10.0 - s)
		f.pos = Vector3(back.x, Terrain.height(back.x, back.y), back.y)
		f.position = f.pos


## THE LASER-CLASS DROP (the Developer 2026-11-03: "Laser class then appear deployed by the fort, lowering the ceiling"):
## the first time an awake Fort-class is within LZ_DROP_R of the wall, the story's Laser-class group ("lz", rolled: none
## when the roll says none) is set down at its feet and woken; the ceiling falls as they settle (story "ceiling_fall").
const LZ_DROP_R := 900.0
var _lz_dropped := false
## (THE SURGE, 2026-11-04: the Laser-class come with the final surge, not the first Fort-class: the story's "fort_go" with
## its carrier flag names which one carries them; any other marching first sets lz_wait, so it drops none)
var lz_wait := false
var lz_carrier = null
func _lz_drop(f) -> void:
	var fp: Vector3 = f.pos
	if not _near_wall(fp, LZ_DROP_R):
		return
	_lz_dropped = true
	var st = get_tree().current_scene.get("story") if get_tree().current_scene != null else null
	if st == null or not ("groups" in st) or not (st.groups as Dictionary).has("lz"):
		LogBatch.out("SEAWALL: the Fort-class is at the wall: no Laser-class rolled to drop")
		return
	var k := 0
	for b in Game.swarm.nest_blobs(int(st.groups["lz"])):
		var a := TAU * k / 3.0
		Game.swarm.move_formation(b, fp + Vector3(cos(a), 0.0, sin(a)) * 90.0)
		k += 1
	st._cue([0.0, "wake", "lz"])
	_lines("lz", ["st_sw_cp_lz_drop", "st_sw_01_lz", "st_sw_02_lasers"])  # (Two: the fleet's shells burned out of the sky)
	LogBatch.out("SEAWALL: the Fort-class drops its Laser-class at (%.0f, %.0f)" % [fp.x, fp.z])


## THE HEAVY LASER ON THE WALL (HeavyLaser.ship_src: the "ships" interface, as Evac's ships): its prey here is the wall's
## standing segments where the BETA press (the more hurt, the likelier: it finishes them) and the headlands' batteries.
## A hit takes HL_SEG of a segment's HP (four burn a hole through a sound one), or wrecks a battery (its casemate and every gun and
## crew within 45 m of it). Index: segments 0..; batteries CASE_I + their index.
const HL_SEG := 0.3  # (0.55 till 2027-01-01: one Heavy Laser-class then; now they keep coming, the wall first, and a worn stretch went at the first shot)
const CASE_I := 500
var _case_pos: Array = []
var _case_alive := PackedByteArray()
var _case_mm: Array = []
var _case_xf: Array = []
var _hl_said := false


## THE HEAVY LASER ON THE FLEET (the Developer 2026-11-08: "have HL come and start firing at the battleship to drive that back (or sink
## it) to reduce help i.e. no more guns firing on the beach as its either sank or pulls out"): while a battleship is still afloat, she's
## its prey before the wall (FleetDamage's: the hit guts her, her guns silent, the "heavy_ship" hits sink her); indices SHIP_I + hers.
const SHIP_I := 50000
const A10_I := 90000  # (over the ships' numbers: the A-10s as the Heavy Laser-class's prey)
const SHIP_PRIO := 1000.0


func _fleet_dmg():
	var f = ZoneFleet.current
	return f.damage if f != null and is_instance_valid(f) and f.damage != null else null


func hl_ships() -> Array:
	var out: Array = []
	# (the A-10s before anyone, the Developer 2026-11-08: "not sure why a HL targeted me here? Maybe it should target the A10's first": the 4th field)
	if Game.allies != null:
		for k in _a10_units().size():
			var u = _a10_units()[k]
			out.append([A10_I + k, u.pos, 2000.0, true])
	var fd = _fleet_dmg()
	if fd != null:
		for e in fd.hl_ships():
			if String(fd.ships[int(e[0])]["kind"]) == "battleship" and String(fd.ships[int(e[0])]["state"]) == "ok":
				out.append([SHIP_I + int(e[0]), e[1], SHIP_PRIO])
	for u in _units:
		if u.exposed and u.alive:
			var i: int = u.seg
			out.append([i, hl_ship_pos(i), 100.0 + 80.0 * (1.0 - seg_hp[i] / seg_max)])
	for j in _case_pos.size():
		if _case_alive[j] != 0:
			out.append([CASE_I + j, _case_pos[j], 60.0])
	return out


## One's up (StrainWatch): CP's and One's calls, once.
func burner_up() -> void:
	_lines("hl", ["st_sw_cp_hl", "st_sw_01_hl"])


## THE WALL BURNERS' prey (HeavyLaser.wall_first, the Developer 2027-01-01: "allow HL to target wall segments so if the player doesnt
## hunt them down then the wall is kinda doomed"): the standing segments that can go (in_band), BETA at them or not, the most hurt first.
func hl_wall() -> Array:
	var out: Array = []
	for i in seg_hp.size():
		if seg_broken[i] == 0 and in_band(i):
			out.append([i, hl_ship_pos(i), 100.0 * (1.0 - seg_hp[i] / seg_max) - 0.1 * absi(i - seg_mid.size() / 2)])  # (as sound as each other: the middle's)
	return out


func hl_ship_ok(i: int) -> bool:
	if i >= A10_I:
		return i - A10_I < _a10_units().size()
	if i >= SHIP_I:
		return _fleet_dmg() != null and _fleet_dmg().hl_ship_ok(i - SHIP_I)
	if i >= CASE_I:
		return i - CASE_I < _case_alive.size() and _case_alive[i - CASE_I] != 0
	return i >= 0 and i < seg_broken.size() and seg_broken[i] == 0


func hl_ship_pos(i: int) -> Vector3:
	if i >= A10_I:
		var ul := _a10_units()
		return (ul[i - A10_I].pos as Vector3) + Vector3(0.0, 8.0, 0.0) if i - A10_I < ul.size() else Vector3.ZERO
	if i >= SHIP_I:
		return _fleet_dmg().hl_ship_pos(i - SHIP_I) if _fleet_dmg() != null else Vector3.ZERO
	if i >= CASE_I:
		return _case_pos[i - CASE_I] if i - CASE_I < _case_pos.size() else Vector3.ZERO
	var m := seg_mid[i] if i >= 0 and i < seg_mid.size() else Vector3.ZERO
	var at := Vector2(m.x, m.z) + seg_n[i] * (_hw + 1.0)
	return Vector3(at.x, _top - 34.0, at.y)  # (its sea face, half way up: the burn's aim, +14 m)


## What a charge on prey i is called on the HUD.
func hl_what(i: int) -> String:
	return "AN A-10" if i >= A10_I else ("A SHIP" if i >= SHIP_I else ("A BATTERY" if i >= CASE_I else "THE WALL"))


## The A-10s still up, in a stable order.
func _a10_units() -> Array:
	var out: Array = []
	if Game.allies == null:
		return out
	# (which of the allies' groups are the A-10s': looked up again when the groups' count changes and once a second, not by
	# walking every group's name every tick: the pour's sweep asks every tick, ~80 us of its 100, THE BETA STORE stage 3's measuring)
	var gs: Array = Game.allies.groups
	var f := Engine.get_physics_frames()
	if gs.size() != _a10_gn or f - _a10_gf >= 60 or f < _a10_gf:
		_a10_gn = gs.size()
		_a10_gf = f
		_a10_gs.clear()
		for g in gs:
			if String(g["name"]) in A10_GROUPS:
				_a10_gs.append(g)
	for g in _a10_gs:
		for u in g["units"]:
			if u.alive:
				out.append(u)
	return out


var _a10_gs: Array = []  # the allies' A-10 groups (_a10_units)
var _a10_gn := -1
var _a10_gf := 0


func hl_charging(i: int) -> void:
	if i >= A10_I:
		LogBatch.out("SEAWALL: the Heavy Laser-class charges on an A-10")
		return
	if i >= SHIP_I:
		if _fleet_dmg() != null:
			_fleet_dmg().hl_charging(i - SHIP_I)
		LogBatch.out("SEAWALL: the Heavy Laser-class charges on the fleet (ship %d)" % (i - SHIP_I))
		return
	LogBatch.out("SEAWALL: the Heavy Laser-class charges on %s" % ("battery %d" % (i - CASE_I) if i >= CASE_I else "segment %d" % i))
	_lines("hl", ["st_sw_cp_hl", "st_sw_01_hl"])


func hl_spoiled(_i: int) -> void:
	pass


func hl_hit(i: int, _need: int) -> void:
	if i >= A10_I:
		hl_sink(i)
		return
	if i >= SHIP_I:
		if _fleet_dmg() != null:
			_fleet_dmg().hl_hit(i - SHIP_I, _need)
		return
	hl_sink(i)


func hl_sink(i: int) -> void:
	if not Net.is_host():
		return
	if i >= A10_I:
		var ul := _a10_units()
		if i - A10_I < ul.size():
			ul[i - A10_I].ally_hit("hull", 100000.0, "laser")
			LogBatch.out("SEAWALL: the Heavy Laser-class burns out an A-10 (#%d)" % ul[i - A10_I].id)  # (the Developer 2026-11-11, "did the heavy laser actually blow up an a10?": now the log says)
		return
	if i >= SHIP_I:
		if _fleet_dmg() != null:
			_fleet_dmg().hl_sink(i - SHIP_I)
		return
	if i >= CASE_I:
		var j := i - CASE_I
		if j >= _case_alive.size() or _case_alive[j] == 0:
			return
		_case_alive[j] = 0
		var o: Vector3 = _case_pos[j]
		for mm in _case_mm:
			(mm as MultiMesh).set_instance_transform(j, Transform3D(Basis.from_scale(Vector3.ZERO), o))
		if Game.defences != null:
			for u in Game.defences.units:
				if u != null and u.alive and Vector2(u.pos.x - o.x, u.pos.z - o.z).length() < 45.0:
					u.ally_hit("body", 99999.0, "laser")
		if Game.gore != null:
			for k in 6:
				Game.gore.dust(o + Vector3(randf_range(-15, 15), randf_range(2, 14), randf_range(-15, 15)), 5.0)
		LogBatch.out("SEAWALL: the Heavy Laser-class burns out battery %d" % j)
		_lines("battery", ["st_sw_bat_lost", "st_sw_cp_batt_lost"])
		return
	if hurt(i, seg_max * HL_SEG):
		_lines("burn", ["st_sw_wall_burn"])  # ("burned a hole right through the wall": only when it has)
	LogBatch.out("SEAWALL: the Heavy Laser-class burns into segment %d (%.0f HP left)" % [i, seg_hp[i]])


## Is p within r of a standing segment's middle?
func _near_wall(p: Vector3, r: float) -> bool:
	for u in _units:
		if u.alive and Vector2(u.pos.x - p.x, u.pos.z - p.z).length() < r:
			return true
	return false


## FORT-CLASS ACID (its own tick: the Fort-class isn't in the swarm).
var _rec_t := 0.0


## THE LIFT's ride (every machine: from the bays' state, the host's on a client): a bay busy (a TSF in it, its frame
## sequence not done) takes the platform down; none busy brings it back up. The frame rides on it.
func _lift_tick(dt: float) -> void:
	if _lift_plat == null:
		return
	var sc = get_tree().current_scene
	var story = sc.get("story") if sc != null else null
	var rs = story.rs if story != null else null
	if rs == null:
		return
	if rs.lift == null:
		if rs.frame_at == Vector3.INF or Vector2(rs.frame_at.x - _lift_plat.global_position.x, rs.frame_at.z - _lift_plat.global_position.z).length() > 80.0:
			return  # (2026-11-08: the trucks are at the wall, not on the lift: it stays up)
		rs.lift = self
	var busy := false
	for b in rs.bays:
		busy = busy or (int(b["slot"]) >= 0 and int(b["ph"]) >= 1 and int(b["ph"]) <= 4)
	var want := LIFT_REST if busy else LIFT_H
	if lift_y == want:
		_lift_t = 0.0
	else:
		_lift_t += dt
		if _lift_t >= LIFT_WAIT:
			if _lift_dir == 0:
				_lift_sound("lift_start")
			_lift_dir = signi(int(signf(want - lift_y)))
			lift_y = move_toward(lift_y, want, LIFT_V * dt)
			if lift_y == want:
				_lift_dir = 0
				_lift_sound("lift_stop")
	_lift_plat.position.y = lift_y
	if _lift_dir != 0:
		_lift_carry()
	_lift_light.visible = lift_y < LIFT_HALL + 40.0  # (the hall's light, with the platform near it)
	if rs._frame != null:
		rs._frame.position.y = lift_c.y + lift_y


## Whoever's stood on the moving platform goes with it (26 m/s: it would drop out from under a machine's feet): the player and the AI.
func _lift_carry() -> void:
	var top := lift_c.y + lift_y
	var who: Array = Game.wing.duplicate()
	if Game.player != null:
		who.append(Game.player)
	for w in who:
		if not is_instance_valid(w) or not w.alive or w.phase != "mech":
			continue
		var p: Vector3 = w.pos
		if absf(p.x - lift_c.x) < LIFT_S and absf(p.z - lift_c.z) < LIFT_S and absf(p.y - top) < 34.0:
			var dy: float = top - p.y
			if dy < 0.0 or dy < 3.0:  # (down with it; or up with it, the last few metres under its feet)
				w.pos = Vector3(p.x, top, p.z)
				w.vel = Vector3(w.vel.x, 0.0, w.vel.z)


func lift_down() -> bool:
	return lift_y <= LIFT_REST + 0.01


func lift_up() -> bool:
	return lift_y >= LIFT_H - 0.01


func _lift_sound(nm: String) -> void:
	var sc = get_tree().current_scene
	var pl = sc.get("player") if sc != null else null
	if pl != null and sc.get("sfx") != null:
		sc.sfx.play(nm, 4.0, 0.03, (pl.pos as Vector3).distance_to(lift_c + Vector3(0, lift_y, 0)))
	if Net.is_host() or not Net.online():
		LogBatch.out("SEAWALL LIFT %s at %.1f m (%s)" % [nm, lift_y, "down to the hangar" if lift_y < LIFT_H * 0.5 else "up to the roof"])


## THE WALL'S MARKS (the Developer 2026-11-04: "Only hud markers are for rearming, and then where a wall is being
## attacked"): every machine, once a second, Hud.line_marks tagged "wall": each stretch of the wall hurt in the last
## MARK_HOT s (segments within MARK_JOIN of each other joined), the biggest MARK_N, and each stretch of holes. Red.
const MARK_HOT := 8.0
const MARK_JOIN := 3
const MARK_N := 3
var _hurt_at := {}  # segment -> _clock it was last hurt
var _clock := 0.0
var _mark_t := 0.0


func _marks_tick(dt: float) -> void:
	_mark_t -= dt
	if _mark_t > 0.0:
		return
	_mark_t = 1.0
	var sc = get_tree().current_scene
	var hud = sc.get("hud") if sc != null else null
	if hud == null or not ("line_marks" in hud):
		return
	var lm: Array = (hud.line_marks as Array).filter(func(k): return not bool(k.get("wall", false)))
	var hot: Array = []
	var holes: Array = []
	for i in seg_mid.size():
		if seg_broken[i] != 0:
			holes.append(i)
		elif _hurt_at.has(i) and _clock - float(_hurt_at[i]) < MARK_HOT:
			hot.append(i)
	var runs := _runs(hot)
	runs.sort_custom(func(a, b): return a.size() > b.size())
	for r in runs.slice(0, MARK_N):
		lm.append({"pos": _run_mid(r), "label": "WALL UNDER ATTACK" if r.size() < 4 else "WALL UNDER ATTACK - %d M" % (r.size() * 100), "short": "WALL", "col": "red", "solo": true, "wall": true})
	for r in _runs(holes):
		lm.append({"pos": _run_mid(r), "label": "THE WALL IS BREACHED", "short": "BREACH", "col": "red", "solo": true, "wall": true})
	hud.line_marks = lm


## Segment indices (sorted) into runs: neighbours within MARK_JOIN joined.
func _runs(ids: Array) -> Array:
	var out: Array = []
	for i in ids:
		if not out.is_empty() and int(i) - int(out[-1][-1]) <= MARK_JOIN:
			out[-1].append(i)
		else:
			out.append([i])
	return out


func _run_mid(r: Array) -> Vector3:
	var a: Vector3 = seg_mid[int(r[0])]
	var b: Vector3 = seg_mid[int(r[-1])]
	var m := (a + b) * 0.5
	return Vector3(m.x, Terrain.height(m.x, m.z), m.z)


func _process(dt: float) -> void:
	var h0 := Hitch.t()  # (perf sweep 2026-11-05: the site's own frame, "seawall" in --hitchlog / --cpuprof)
	if not _sq_jobs.is_empty():
		_sq_run()  # (THE COLUMN: a squeezed wave's members into their places, a batch a frame)
	_site_tick(dt)
	if _climb_test >= 0.0:
		_climb_test_tick()
	Hitch.lap("seawall", h0)


## THE SEQUENCE AND THE RUN (v4, 2026-11-08): the bores' sleds, their round doors' leaves, their light strips and lamps (one
## material each, every bore: TUBE_SEQ), a turning amber beacon over each flight's spot, the klaxon. tube_seq(mode) sets the
## lights' mode (see shaders/tube_seq.gdshader: 1 the sequence, 2 the launch, 3 after); StorySortie's catapult tells the
## shuttle's place (tube_cat): the player's sled runs with it, the doors open as it comes.
static var tube_mode := 0
static var tube_mode_t := 0.0
static var tube_cat_d := INF  # the shuttle's depth (m in from the mouth), the player's
static var tube_cat_k := -1  # its bore (+ 4 for the upper row)
static var _sled_d := PackedFloat32Array([TUBE_START, TUBE_START, TUBE_START, TUBE_START, TUBE_START, TUBE_START, TUBE_START, TUBE_START])
static var _sleds: Array = []
static var _doors: Array = []  # [upper leaf, lower leaf] a bore (+ 4 for the upper row)
static var _door_k := 0.0  # 0 shut .. 1 open (all four together: they launch together)
static var _door_snd := false
static var _beacons: Array = []
static var _seq_mats: Array = []
static var _klaxon: AudioStreamPlayer = null


static func _tube_fit(g: Node3D) -> void:
	_sleds.clear()
	_doors.clear()
	_beacons.clear()
	_seq_mats.clear()
	tube_mode = 0
	tube_cat_d = INF
	tube_cat_k = -1
	_door_k = 0.0
	_door_snd = false
	for k in 8:
		_sled_d[k] = TUBE_START
	var tpl := g.find_child("sled", true, false) as Node3D
	for k in 8:
		var cx := (k % 4 - 1.5) * TUBE_PITCH
		var ry := TUBE_ROW_DY * (k / 4)
		if tpl != null:
			var sl := tpl.duplicate() as Node3D
			sl.position = Vector3(cx, ry, TUBE_START)
			sl.visible = true
			g.add_child(sl)
			_sleds.append(sl)
		var t := g.find_child("door_T%d" % k, true, false) as Node3D
		var bo := g.find_child("door_B%d" % k, true, false) as Node3D
		_doors.append([t, bo])
		if k < 4:
			continue
		# the beacon over the flight's spot: a turning amber spot, dark till the sequence
		var b := SpotLight3D.new()
		b.position = Vector3(cx + (TUBE_R - 1.4) * sin(deg_to_rad(52.0)), ry + 10.0 + (TUBE_R - 1.4) * cos(deg_to_rad(52.0)), TUBE_START - 8.0)
		b.light_color = Color(1.0, 0.55, 0.1)
		b.light_energy = 0.0
		b.spot_range = 60.0
		b.spot_angle = 24.0
		b.shadow_enabled = false
		g.add_child(b)
		_beacons.append(b)
	if tpl != null:
		tpl.visible = false
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			if mat != null and mat.resource_name in ["tube_strip", "tube_lamp"]:
				var sm := ShaderMaterial.new()
				sm.shader = TUBE_SEQ
				sm.set_shader_parameter("lamp", 1.0 if mat.resource_name == "tube_lamp" else 0.0)
				(mi as MeshInstance3D).set_surface_override_material(si, sm)
				_seq_mats.append(sm)
	_klaxon = AudioStreamPlayer.new()
	var ks = load("res://audio/sfx/carrier_klaxon_1.mp3")
	if ks is AudioStreamMP3:
		ks = (ks as AudioStreamMP3).duplicate()
		ks.loop = true
	_klaxon.stream = ks
	_klaxon.volume_db = -9.0
	_klaxon.bus = "World"
	g.add_child(_klaxon)


## The sequence's step (StorySortie "tube_seq"): the lights, the beacons, the klaxon.
static func tube_seq(mode: int) -> void:
	tube_mode = mode
	tube_mode_t = 0.0
	if _klaxon != null and is_instance_valid(_klaxon):
		if mode == 1 and not _klaxon.playing:
			_klaxon.play()
		elif mode != 1:
			_klaxon.stop()


## The player's shuttle down its bore (StorySortie._cat_tick), d its depth, l its place across, row its row.
static func tube_cat(d: float, l: float, row: int) -> void:
	tube_cat_d = d
	tube_cat_k = _tube_k(l) + 4 * row


func _tube_seq_tick(dt: float) -> void:
	if _seq_mats.is_empty():
		return
	tube_mode_t += dt
	for sm in _seq_mats:
		(sm as ShaderMaterial).set_shader_parameter("mode", tube_mode)
		(sm as ShaderMaterial).set_shader_parameter("t", tube_mode_t)
		(sm as ShaderMaterial).set_shader_parameter("cat_d", tube_cat_d)
	for i in _beacons.size():
		var b: SpotLight3D = _beacons[i]
		if not is_instance_valid(b):
			continue
		b.light_energy = 9.0 if tube_mode == 1 else 0.0
		if tube_mode == 1:
			b.rotation = Vector3(-0.5, tube_mode_t * TAU * 0.8 + i * 0.9, 0.0)  # (a lamp turning on its post, its beam sweeping the bore)
	# the player's sled with its shuttle, arrested just behind the door
	if tube_cat_k >= 0 and tube_cat_d < INF:
		_sled_d[tube_cat_k] = maxf(tube_cat_d, SLED_STOP)
		if tube_cat_k < _sleds.size() and is_instance_valid(_sleds[tube_cat_k]):
			(_sleds[tube_cat_k] as Node3D).position.z = _sled_d[tube_cat_k]
	# the round doors: open as the shuttle comes (or, no shuttle of ours, a while into the launch)
	var want := tube_mode >= 2 and (tube_cat_d < TUBE_DOOR_OPEN or tube_mode_t > 14.0)
	if want and _door_k < 1.0:
		if not _door_snd:
			_door_snd = true
			var sc = get_tree().current_scene
			if sc != null and sc.get("sfx") != null:
				sc.sfx.play("tube_door", 2.0, 0.02)
		_door_k = minf(_door_k + dt / 1.1, 1.0)
		var e := _door_k * _door_k * (3.0 - 2.0 * _door_k)
		for k in _doors.size():
			var pr: Array = _doors[k]
			for j in 2:
				var leaf = pr[j]
				if leaf != null and is_instance_valid(leaf):
					# (split across the middle: the upper leaf up into the rock, the lower down into its pit under the deck)
					(leaf as Node3D).position.y = (13.5 if j == 0 else -11.0) * e


## IN THE TUBES (the Developer's playtest 2026-11-06, #1: "its so foggy on the TSF model"): the hall's own materials ignore the
## world's fog and light (they're baked), but the machines in it don't: its fog, sky ambient and sun washed them pale. While
## this pilot's inside: no fog, no sun, a low ambient, as Hive tunnels; back as they come out of the portal.
## (2026-11-13, the Developer: "exiting tube the water changes appearance": it was switched at the portal, the sea seen through
## the open door suddenly fogged and sunlit as you crossed it. Now eased over the bore's last TUBE_EASE m: the fog's density,
## the sun's energy and the ambient run back to the world's as you rush the door, all of it the world's at the mouth.)
const TUBE_EASE := 260.0
var _tube_env: Environment = null
var _tube_sun: DirectionalLight3D = null
var _tube_ease := 0.0  # (0 the world's light, 1 the tube's)
var _tube_was := {}
## (the Developer's playtest 2026-11-28 #1, "TSF has no color": with no sun in the bore the machine had only TUBE_AMBIENT,
## a flat grey, its reds gone. A warm fill light rides behind and over it while it's inside, eased out with the rest.)
const TUBE_FILL := 3.0
var _tube_fill: OmniLight3D = null


func _tube_fill_set(k: float) -> void:
	var pm = get_tree().current_scene.get("player_model") if get_tree().current_scene != null else null
	if pm == null or not is_instance_valid(pm) or not (pm is Node3D):
		return
	if k <= 0.0 and (_tube_fill == null or not is_instance_valid(_tube_fill)):
		return
	if _tube_fill == null or not is_instance_valid(_tube_fill) or _tube_fill.get_parent() != pm:
		if _tube_fill != null and is_instance_valid(_tube_fill):
			_tube_fill.queue_free()
		_tube_fill = OmniLight3D.new()
		_tube_fill.omni_range = 45.0
		_tube_fill.light_color = Color(1.0, 0.95, 0.88)
		_tube_fill.shadow_enabled = false
		_tube_fill.position = Vector3(0.0, 9.0, 12.0)  # (behind, +z local, and over the hull)
		(pm as Node3D).add_child(_tube_fill)
	_tube_fill.light_energy = TUBE_FILL * k
	_tube_fill.visible = k > 0.0


func _tube_tick() -> void:
	var pl = Game.player
	if pl == null or not is_instance_valid(pl):
		return
	var k := 0.0
	if tunnel_at(pl.pos.x, pl.pos.z, pl.pos.y) > -INF:
		var d: float = (pl.pos.x - tube_o.x) * tube_in.x + (pl.pos.z - tube_o.z) * tube_in.y
		k = smoothstep(0.0, SeawallHangar.EASE if hangar else TUBE_EASE, d)
	_tube_fill_set(k)
	if absf(k - _tube_ease) < 0.002 and not (k == 0.0 and _tube_ease != 0.0):
		return
	if _tube_env == null:
		var vp := get_viewport()
		for c in vp.get_children():
			if c is WorldEnvironment:
				_tube_env = (c as WorldEnvironment).environment
			elif c is DirectionalLight3D:
				_tube_sun = c
		if _tube_env == null:
			return
	if _tube_ease == 0.0 and k > 0.0:
		_tube_was = {"fog": _tube_env.fog_density, "amb": _tube_env.ambient_light_energy, "sun": _tube_sun.light_energy if _tube_sun != null else 1.0,
				"fhd": _tube_env.fog_height_density, "sat": _tube_env.adjustment_saturation, "bri": _tube_env.adjustment_brightness}
	_tube_ease = k
	if _tube_was.is_empty():
		return
	_tube_env.fog_density = float(_tube_was["fog"]) * (1.0 - k)
	_tube_env.fog_height_density = float(_tube_was["fhd"]) * (1.0 - k)  # (the weather's valley bank: topped at 700 m under an overcast, it filled the bores)
	_tube_env.adjustment_saturation = lerpf(float(_tube_was["sat"]), maxf(float(_tube_was["sat"]), 1.0), k)  # (the sky's grade, 0.62 under an overcast: the reds gone grey)
	_tube_env.adjustment_brightness = lerpf(float(_tube_was["bri"]), maxf(float(_tube_was["bri"]), 1.0), k)
	_tube_env.ambient_light_energy = lerpf(float(_tube_was["amb"]), TUBE_AMBIENT, k)
	var wx = get_tree().current_scene.get("weather") if get_tree().current_scene != null else null
	if wx != null and is_instance_valid(wx):
		wx.sun_cover = 1.0 - k  # (Weather sets the sun every frame: the tubes' cover goes through it)
	if _tube_sun != null:
		_tube_sun.light_energy = float(_tube_was["sun"]) * (1.0 - k)
	if k == 0.0:
		_tube_was = {}


## NO CEILING BEFORE THERE ARE LASER-CLASS (the Developer's playtest 2026-11-06, #7: "no laser ceiling yet there is no lasers on
## the map"; LaserNet's ops ceiling exists while any Laser-class lives, and the Fort-class's are asleep in the swarm's pool far
## out at sea): held off till they've been dropped or the Heavy Laser-class has started firing, or any other Laser-class is
## awake and out of the water (LaserNet.sites: a wave's, or a custom mission's own). Held off, none of them could aim at a TSF:
## a player's report 2026-12-22, "the lasers dont shoot at you for some reason? and theres no warning", 15 of them on the beach.
const CEIL_KEEP := 5.0  # s the ceiling stays once the last of those is gone (one wading in and out of the surf never flickers it)
var _ceil_until := -1.0


func _ceiling_tick() -> void:
	if Game.lasers == null:
		return
	if not Game.lasers.sites.is_empty():
		_ceil_until = Game.lasers.now + CEIL_KEEP
	var up: bool = _lz_dropped or Game.lasers.now < _ceil_until
	if not up:
		for hl in HeavyLaser.all:
			if is_instance_valid(hl) and hl.state != "idle" and hl.state != "dead":
				up = true
				break
	Game.lasers.ops_held = not up


## WHERE THEY'RE POUNDING (the Developer's playtest 2026-11-06, #10: "destroyers massing at wall here and neither TSF wing is doing
## anything"): the flight holds "@front", the point the director last aimed a wave at, not where the Destroyer-class actually are.
## FRONT_RAMS or more of them ramming within FRONT_R m of each other: that's the front now (Story.front_override), kept
## FRONT_KEEP s at least, moved only for a stretch FRONT_R or more away; none for FRONT_KEEP s: the director's again.
const FRONT_RAMS := 2
const FRONT_R := 500.0  # (350 till the stretch was narrowed: the front hopping 400 m along it was the "defend here, no, here")
const FRONT_KEEP := 25.0
var _front_t := 0.0
var _front_at := Vector3.INF
var _front_set_t := -999.0


## THE FLIGHT'S JOB AT THE WALL (the Developer's playtest 2026-11-06: "literaly the job of the TSF here is to hover off the wall, get
## behind destroyers, and shot them"; "and they arent doing it"): while Destroyer-class ram it, a wingman's post is in the air off
## the wall, REAR_BACK m behind the nearest of them on the sea side, its rounds in their soft backs (Swarm.frontal). Returns
## [post, the Destroyer-class], or [] with none ramming within REAR_R.
const REAR_BACK := 85.0
const REAR_R := 1500.0
const REAR_HOVER := 18.0
const REAR_SPREAD := 45.0
var _rams_t := 0.0
var _rams: Array = []


func rear_post(at: Vector3, i: int) -> Array:
	if _clock >= _rams_t:
		_rams_t = _clock + 0.5
		_rams.clear()
		if Game.swarm != null:
			for c: Dictionary in Game.swarm._active:
				if Swarm.balive(c) and Swarm.bkind(c) == "destroyer" and c.has("wram") and not Swarm.binert(c):
					_rams.append(c)
	var best = null
	var bd := REAR_R * REAR_R
	for c: Dictionary in _rams:
		if not Swarm.balive(c):
			continue
		var p: Vector3 = Swarm.bpos(c)
		var d := Vector2(p.x - at.x, p.z - at.z).length_squared()
		if d < bd:
			bd = d
			best = c
	if best == null:
		return []
	var bp: Vector3 = Swarm.bpos(best)
	var si := _seg_near(Vector2(bp.x, bp.z))
	if si < 0:
		return []
	var n := seg_n[si]
	var q := Vector2(bp.x, bp.z) + n * REAR_BACK + Vector2(-n.y, n.x) * REAR_SPREAD * float(i - 1)
	return [Vector3(q.x, Terrain.height(q.x, q.y), q.y), best]


func _front_tick(dt: float) -> void:
	_front_t -= dt
	if _front_t > 0.0 or Game.swarm == null or not Net.is_host():
		return
	_front_t = 2.0
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null or String(st.beat.get("pilot", "")) != "fight" or not bool(st.beat.get("line_posts", true)):
		if st != null and _front_at != Vector3.INF:
			st.front_override = Vector3.INF
			_front_at = Vector3.INF
		return
	var rams: Array = []
	for c: Dictionary in Game.swarm._active:
		if Swarm.balive(c) and Swarm.bkind(c) == "destroyer" and c.has("wram") and not Swarm.binert(c):
			rams.append(Swarm.bpos(c))
	var best := Vector3.INF
	var bn := FRONT_RAMS - 1
	for a in rams:
		var n := 0
		var mid := Vector3.ZERO
		for b in rams:
			if Vector2((a as Vector3).x - (b as Vector3).x, (a as Vector3).z - (b as Vector3).z).length() < FRONT_R:
				n += 1
				mid += b
		if n > bn:
			bn = n
			best = mid / float(n)
	var now := _clock
	if now - _front_set_t < FRONT_KEEP:
		return
	if best != Vector3.INF and (_front_at == Vector3.INF or Vector2(best.x - _front_at.x, best.z - _front_at.z).length() >= FRONT_R):
		_front_at = best
		_front_set_t = now
		st.front_override = best
		LogBatch.out("SEAWALL %.1f the front: %d Destroyer-class ramming at (%.0f, %.0f)" % [now, bn, best.x, best.z])
	elif best == Vector3.INF and _front_at != Vector3.INF:
		_front_at = Vector3.INF
		st.front_override = Vector3.INF


## Is the straight line a-b blocked by the wall? (The Developer's playtest 2026-11-06, #6 and #9: "TSFs firing through the wall",
## "arm guys behind the wall firing through the wall".) Across it, under its top, and not through a hole.
## A round's life cut short where its flight first meets the standing wall (Weapons, as it's fired). `exact`: the concrete itself
## (cut), every pilot's rounds, not the army's guns: 2026-12-24, a player's report "bullets can be fired through the Seawall": blocks() let through a
## line over the top at the land face and under it at the sea face (from a hover behind the wall, or down off the walkway).
func round_life(start: Vector3, vel: Vector3, life: float, exact := false) -> float:
	var b := start + vel * life
	if exact:
		var t := cut(start, b)
		return life if t < 0.0 else maxf(life * t, 0.02)
	if not blocks(start, b):
		return life
	var t0 := 0.0
	var t1 := 1.0
	for k in 6:
		var tm := (t0 + t1) * 0.5
		if blocks(start, start.lerp(b, tm)):
			t1 = tm
		else:
			t0 = tm
	return maxf(life * t1, 0.02)


func blocks(a: Vector3, b: Vector3) -> bool:
	if a.y >= _top - 2.0 and b.y >= _top - 2.0:
		return false
	var ra := Vector2(a.x, a.z).distance_to(ARC_C)
	var rb := Vector2(b.x, b.z).distance_to(ARC_C)
	var lo := _arc_lo - _hw - ARC_PAD
	var hi := _arc_hi + _hw + ARC_PAD
	if (ra < lo and rb < lo) or (ra > hi and rb > hi):
		return false
	var ia := _inland(a)
	if ia == _inland(b):
		return false
	var t0 := 0.0
	var t1 := 1.0
	for k in 7:
		var tm := (t0 + t1) * 0.5
		if _inland(a.lerp(b, tm)) == ia:
			t0 = tm
		else:
			t1 = tm
	var q := a.lerp(b, (t0 + t1) * 0.5)
	if q.y >= _top - 2.0:
		return false
	var si := _seg_near(Vector2(q.x, q.z))
	return si < 0 or seg_broken[si] == 0


## THE WALL IN A HEAVY LASER-CLASS'S LINE (list item 20, a player 2026-12-20: it burned TSFs through THE SEAWALL): where (0..1)
## the straight line a -> b first goes into standing concrete, -1 if it never does. Each standing segment is its footprint (its
## line, _hw either side) from the ground up to the walkway's top; a breached one is open; the quay decks (Sado's piers) are
## solid to their tops. Exact for any number of wall lines and crossings and at any height: only a line over the top is clear.
## (blocks() takes the one crossing of the land face, and a line from up on the wall as from its sea side: the guns' and the
## AI's lines, kept as they are.) 2026-12-24: every pilot's round asks it too: only the stretch of the line in the wall's
## band of radii (as blocks()), and there only the segments of the cells it crosses (_grid), not every segment.
func cut(a: Vector3, b: Vector3) -> float:
	var best := 2.0
	for box in quay_decks:
		var hp = box.intersects_segment(a, b)
		if hp != null:
			best = minf(best, a.distance_to(hp) / maxf(a.distance_to(b), 1e-4))
	if a.y >= _top and b.y >= _top:
		return best if best <= 1.0 else -1.0
	# (the stretch of the line under the top)
	var t_lo := 0.0
	var t_hi := 1.0
	var dy := b.y - a.y
	if dy > 1e-6:
		t_hi = minf((_top - a.y) / dy, 1.0)
	elif dy < -1e-6:
		t_lo = maxf((_top - a.y) / dy, 0.0)  # (never behind a: a start under the top took the wall at its back, and that hid the one ahead)
	var a2 := Vector2(a.x, a.z)
	var d2 := Vector2(b.x - a.x, b.z - a.z)
	var l2 := d2.length_squared()
	if l2 > 1e-6:
		# (...and in the wall's band: inside its outer circle, out of its inner one)
		var ac := a2 - ARC_C
		var tm := -ac.dot(d2) / l2
		var r := _arc_hi + _hw + 1.0
		var h := tm * tm - (ac.length_squared() - r * r) / l2
		if h <= 0.0:
			return best if best <= 1.0 else -1.0
		h = sqrt(h)
		t_lo = maxf(t_lo, tm - h)
		t_hi = minf(t_hi, tm + h)
		r = _arc_lo - _hw - L * 0.25 - 1.0  # (_arc_lo is of the segments' ends and middles)
		h = tm * tm - (ac.length_squared() - r * r) / l2 if r > 0.0 else 0.0
		if h > 0.0:
			h = sqrt(h)
			if tm - h <= t_lo:
				t_lo = maxf(t_lo, tm + h)
			elif tm + h >= t_hi:
				t_hi = minf(t_hi, tm - h)
		if t_lo > t_hi:
			return best if best <= 1.0 else -1.0
	var e0 := a2 + d2 * t_lo
	var e1 := a2 + d2 * t_hi
	var segs: Array = []
	for gz in range(floori(minf(e0.y, e1.y) / CELL), floori(maxf(e0.y, e1.y) / CELL) + 1):
		for gx in range(floori(minf(e0.x, e1.x) / CELL), floori(maxf(e0.x, e1.x) / CELL) + 1):
			var cell = _grid.get(Vector2i(gx, gz))
			if cell != null:
				segs.append_array(cell)
	for seg in segs:
		if seg_broken[int(seg[2])] != 0:
			continue
		var p: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - p
		var ln := ab.length()
		if ln < 1e-3:
			continue
		var u := ab / ln
		var r := a2 - p
		var t0 := t_lo
		var t1 := t_hi
		# along the segment: 0 <= (r + t d2).u <= ln
		var c0 := r.dot(u)
		var c1 := d2.dot(u)
		if absf(c1) < 1e-9:
			if c0 < 0.0 or c0 > ln:
				continue
		else:
			var ta := -c0 / c1
			var tb := (ln - c0) / c1
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
			if t0 > t1:
				continue
		# across it: |(r + t d2).n| <= _hw
		var n := Vector2(-u.y, u.x)
		c0 = r.dot(n)
		c1 = d2.dot(n)
		if absf(c1) < 1e-9:
			if absf(c0) > _hw:
				continue
		else:
			var ta := (-_hw - c0) / c1
			var tb := (_hw - c0) / c1
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
			if t0 > t1:
				continue
		best = minf(best, t0)
	return best if best <= 1.0 else -1.0


## A Tank-class on the wall that stops being simulated (Swarm: let go far from everyone, its formation put to sleep): down at the
## foot of the face, its climb dropped. (Left where it was, its height gone, it stood in the concrete.) False: not on the wall.
func let_go(c: Dictionary) -> bool:
	if not (c.has("wtp") or c.has("wclimb")):
		return false
	var p: Vector3 = Swarm.bpos(c)
	var w = c.get("wtp")
	var p2: Vector2 = w if w != null else Vector2(p.x, p.z)
	var sw = Game.swarm
	_off_the_gun(c)
	sw.release_climber(c)
	sw._land_lift(c)
	var si := _seg_near(p2)
	if si >= 0 and seg_broken[si] == 0:
		var s := (p2 - seg_a[si]).dot(seg_n[si])
		p2 += seg_n[si] * ((_hw + 1.0 if w != null or s >= 0.0 else -_hw - 1.0) - s)
	Swarm.set_bpos(c, Vector3(p2.x, Terrain.height(p2.x, p2.y), p2.y))
	return true


## (a guest) Where a Tank-class the host sent at p, `lift` m up, is on the wall: x 0 neither (a leap by it), 1 on a face, 2 on the
## walkway; y its height over the ground there. The sent height ends at SENT_TOP: past it a climber goes on up at the climb's own
## pace from where it was drawn (`was`), and one on the walkway is on the walkway. v: how it's moving over the ground (a climber slides along the
## face, never off it; a leap goes at it).
const SENT_TOP := 31.7
func puppet_on(p: Vector3, lift: float, was: float, v: Vector2, dt: float) -> Vector2:
	var p2 := Vector2(p.x, p.z)
	var si := _seg_near(p2)
	if si < 0 or seg_broken[si] != 0:
		return Vector2(0.0, lift)
	var s := (p2 - seg_a[si]).dot(seg_n[si])
	var up := _top - Terrain.height(p.x, p.z)
	if absf(s) < _hw + 0.2:
		return Vector2(2.0, maxf(lift, up))
	if absf(absf(s) - _hw - 1.0) > 0.7 or absf(v.dot(seg_n[si])) > 4.0:
		return Vector2(0.0, lift)
	return Vector2(1.0, minf(maxf(lift, was + up / CLIMB_S * dt), up) if lift >= SENT_TOP else lift)


func _seg_near(p2: Vector2) -> int:
	var cell = _grid.get(Vector2i(floori(p2.x / CELL), floori(p2.y / CELL)))
	if cell == null:
		return -1
	var si := -1
	var bd := INF
	for seg in cell:
		var a: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - a
		var d := p2.distance_squared_to(a + ab * clampf((p2 - a).dot(ab) / ab.length_squared(), 0.0, 1.0))
		if d < bd:
			bd = d
			si = int(seg[2])
	return si


## THE SCARS (the Developer's playtest 2026-11-06, #11: "a ram against the wall that reads and does visible damage"): every blow
## leaves its crater on the sea face where it landed, a procedural crack pattern (shaders/wall_scar.gdshader), SCAR_MAX in all,
## the oldest reused; concrete and dust off it. Every machine (a client's from the "wall" fx: where, by the segment's HP).
const SCAR_MAX := 320
const SCAR_SHADER := preload("res://shaders/wall_scar.gdshader")
var _scars: MultiMesh = null
var _scar_i := 0
var _scar_seg := PackedInt32Array()


func _scar_setup() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = SCAR_SHADER
	mat.set_shader_parameter("conc_tex", load(RUBBLE_TEX))  # (the breach rubble's fractured concrete: the Developer 2026-11-28 #7, "wall damage needs textures")
	q.material = mat
	_scars = MultiMesh.new()
	_scars.transform_format = MultiMesh.TRANSFORM_3D
	_scars.use_custom_data = true
	_scars.mesh = q
	_scars.instance_count = SCAR_MAX
	for i in SCAR_MAX:
		_scars.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _scars
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-16000, -100, -16000), Vector3(32000, 400, 32000))
	add_child(mi)
	_scar_seg.resize(SCAR_MAX)
	_scar_seg.fill(-1)


func _scar(si: int, along: Vector2, h: float, size: float, heavy: bool) -> void:
	if _scars == null:
		_scar_setup()
	var n := seg_n[si]
	var ab := (seg_b[si] - seg_a[si]).normalized()
	var off := (along - seg_a[si]).dot(ab)
	var on := seg_a[si] + ab * off + n * (_hw + 0.75)
	var gy := Terrain.height(on.x, on.y)
	var at := Vector3(on.x, clampf(gy + h, gy + size * 0.4, _top - size * 0.3), on.y)
	var x := Vector3(ab.x, 0.0, ab.y)
	var z := Vector3(n.x, 0.0, n.y)
	if x.cross(Vector3.UP).dot(z) < 0.0:
		x = -x
	_scars.set_instance_transform(_scar_i, Transform3D(Basis(x * size, Vector3.UP * size, z), at))
	_scars.set_instance_custom_data(_scar_i, Color(randf(), 1.0 if heavy else 0.55, 0.0, 0.0))
	_scar_seg[_scar_i] = si
	_scar_i = (_scar_i + 1) % SCAR_MAX
	if _sfx == null:
		_sfx = DFx.new()
		add_child(_sfx)
	var col := Color(0.58, 0.57, 0.55, 0.65)
	_sfx.smoke(at + z * 2.0, size * 0.5, size * 1.8, 3.0, col)
	for k in (9 if heavy else 5):
		var v := z * randf_range(6.0, 16.0) + x * randf_range(-10.0, 10.0) + Vector3.UP * randf_range(2.0, 12.0)
		_sfx.arc(at + z, v, 22.0, randf_range(0.8, 1.6), 1.6, Color(0.5, 0.49, 0.46, 1.0))


## THE BATTLE TALK (the Developer's playtest 2026-11-06, #12/#13: "be nice to hear some battle reports or something from the other
## flight", "or team mate barks, chatting about how its going so far"; PilotRadio's banter stays quiet with BETA near, here
## always): every CHAT_GAP s or so while the radio's free, by turns SHIDEN's word on what it's really doing and a word
## between the flight, each once; the speaker's alive. Host (the story's radio is everyone's).
const CHAT_GAP := Vector2(40.0, 65.0)
const CHAT_TAKA := {
	"town_hold": [["st_sw_03_sirens", "st_sw_01_people"], ["st_sw_02_thin", "st_sw_03_count"], ["st_sw_03_felt"], ["st_sw_02_guns"], ["st_sw_01_steady"], ["st_sw_02_ammo", "st_sw_03_ammo"]],
	"town_surge": [["st_sw_02_beach"], ["st_sw_01_shiden"], ["st_sw_02_ammo", "st_sw_03_ammo"]],
	"town_breach": [["st_sw_01_shiden"]],
}
var _chat_t := 30.0
var _chat_turn := false
var _chat_said := {}
var _chat_kills := 0
var _chat_alive := 4


func _chat_tick(dt: float) -> void:
	_chat_t -= dt
	if _chat_t > 0.0 or not Net.is_host():
		return
	_chat_t = 3.0
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null or st.radio == null or not CHAT_TAKA.has(String(st.beat.get("id", ""))) or st.radio.busy() or not st.radio.current.is_empty() or not st.radio.queue.is_empty():
		return
	var said := false
	if _chat_turn:
		said = _chat_taka(st)
	if not said:
		said = _chat_shiden(st)
	if not said and not _chat_turn:
		said = _chat_taka(st)
	if said:
		_chat_turn = not _chat_turn
		_chat_t = randf_range(CHAT_GAP.x, CHAT_GAP.y)


## (tests, --roof-test: the machine dropped onto a block's roof 6 s in, walked off its edge 8 s later; logged)
var _roof_test := "--roof-test" in OS.get_cmdline_user_args()
## (tests: --wall-climb-test[=t]: t (6) s in, the host brings 24 Tank-class to the sea face nearest its machine, every third mid-leap; on every
## machine, each 2 s and at the end a CLIMBTEST line: of the Tank-class drawn up on the wall, the share drawn right: flat to the
## face, its legs going, no leap's pose held, and none in the concrete)
var _climb_test := _climb_test_arg()
var _climb_test_t := 0.0
var _climb_n := {}
var _climb_ids := {}
var _climb_last := {}  # id -> [its place, mission t]: how fast they go along the wall


static func _climb_test_arg() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wall-climb-test"):
			return float(a.get_slice("=", 1)) if a.contains("=") else 6.0
	return -1.0


func _climb_test_tick() -> void:
	var sw = Game.swarm
	var sc = get_tree().current_scene
	if sw == null or sc == null or Game.player == null or sc.get("mission_t") == null:
		return
	var t := float(sc.get("mission_t"))
	if sw.authority and _climb_test > 0.0 and t > _climb_test:
		_climb_test = 0.0
		var pp: Vector3 = Game.player.pos
		var si := 0
		for i in seg_mid.size():
			if seg_broken[i] == 0 and seg_mid[i].distance_squared_to(pp) < seg_mid[si].distance_squared_to(pp):
				si = i
		var along := (seg_b[si] - seg_a[si]).normalized()
		var skip: Array = []
		for i in 24:
			var at := Vector2(seg_mid[si].x, seg_mid[si].z) + along * (3.0 * i - 36.0) + seg_n[si] * (_hw + 16.0)
			var c: Dictionary = sw.story_bring("tank", Vector3(at.x, 0.0, at.y), Vector3.ZERO, skip)
			if c.is_empty():
				continue
			skip.append(int(c["id"]))
			_climb_ids[int(c["id"])] = c
			sw._hp[int(c["id"])] = 1.0e6  # (the wall's guns had every one before it was half way up)
			if i % 3 == 0:
				c["lv"] = Vector3(-seg_n[si].x * 8.0, 12.0, -seg_n[si].y * 8.0)
				sw._fl[int(c["id"])] |= Swarm.F_AIR
				c["at"] = 0.0
		print("CLIMBTEST brought %d at segment %d, %.0f m from the host's machine; the walkway %.1f m over the beach" % [skip.size(), si, seg_mid[si].distance_to(pp),
			_top - Terrain.height(seg_mid[si].x + seg_n[si].x * (_hw + 1.0), seg_mid[si].z + seg_n[si].y * (_hw + 1.0))])
	for c: Dictionary in ((sw._active + sw._dormant) if sw.authority else sw._plist):
		var id: int = c["id"]
		if sw._ki[id] != Swarm.K_TANK or sw._alive[id] == 0 or (sw._fl[id] & Swarm.F_LATCHED) != 0 or c.has("wfall"):
			continue
		var p: Vector3 = sw._pos[id]
		var si := _seg_near(Vector2(p.x, p.z))
		if si < 0 or seg_broken[si] != 0:
			continue
		var s := (Vector2(p.x, p.z) - seg_a[si]).dot(seg_n[si])
		var l: float = sw._lift[id]
		var d: Color = sw._cdm[id]
		if absf(s) < _hw - 0.5:
			_climb_n["top"] = int(_climb_n.get("top", 0)) + 1
			if Terrain.height(p.x, p.z) + l < _top - 2.0:
				_climb_n["top_IN_CONCRETE"] = int(_climb_n.get("top_IN_CONCRETE", 0)) + 1
			if d.b != 0.0:
				_climb_n["top_LEAP_POSE"] = int(_climb_n.get("top_LEAP_POSE", 0)) + 1
		elif absf(absf(s) - _hw - 1.0) < 0.7 and l > 1.0:
			_climb_n["face"] = int(_climb_n.get("face", 0)) + 1
			var cw = _climb_last.get(id)
			if cw != null and t > float(cw[1]) and t - float(cw[1]) < 0.2:
				var sl := absf((Vector2(p.x, p.z) - (cw[0] as Vector2)).dot((seg_b[si] - seg_a[si]).normalized()))
				_climb_n["slide_m"] = float(_climb_n.get("slide_m", 0.0)) + sl
				_climb_n["slide_s"] = float(_climb_n.get("slide_s", 0.0)) + t - float(cw[1])
				_climb_n["SLIDE_AVG_MS"] = snappedf(float(_climb_n["slide_m"]) / float(_climb_n["slide_s"]), 0.01)
			_climb_last[id] = [Vector2(p.x, p.z), t]
			_climb_n["face_max_m"] = maxi(int(_climb_n.get("face_max_m", 0)), int(l))
			if d.g < 999.0:
				_climb_n["face_NOT_FLAT"] = int(_climb_n.get("face_NOT_FLAT", 0)) + 1
			if d.b != 0.0:
				_climb_n["face_LEAP_POSE"] = int(_climb_n.get("face_LEAP_POSE", 0)) + 1
			elif int(c.get("alv", 0)) == 4:
				_climb_n["face_LEGS_STILL"] = int(_climb_n.get("face_LEGS_STILL", 0)) + 1
	if t >= _climb_test_t:
		_climb_test_t = t + 2.0
		var near := INF
		for c: Dictionary in sw._plist:
			near = minf(near, (sw._pos[c["id"]] as Vector3).distance_to(Game.player.pos))
		if sw.authority:
			var fate := {}
			for id in _climb_ids:
				var c: Dictionary = _climb_ids[id]
				var f := "dead" if sw._alive[id] == 0 else ("face" if c.has("wface") else ("top" if c.has("wtp") else ("fall" if c.has("wfall") else ("climb" if c.has("wclimb") else "loose"))))
				if not sw._active.has(c):
					f += "/inactive"
				fate[f] = int(fate.get(f, 0)) + 1
			print("CLIMBTEST fates t %.1f %s" % [t, JSON.stringify(fate)])
		print("CLIMBTEST %s t %.1f (creature-frames so far) %s; %d puppets, the nearest %.0f m; this machine at (%.0f, %.0f)" % ["host" if sw.authority else "GUEST", t,
			JSON.stringify(_climb_n), sw._plist.size(), near, Game.player.pos.x, Game.player.pos.z])


## (tests: --wall-tank-test: at 46 s, past the launch, a dozen Tank-class brought up on the walkway about the gun nearest the wall's middle, walking at it; prints where they are)
var _tank_test := "go" if "--wall-tank-test" in OS.get_cmdline_user_args() else ""
var _tank_test_log := 0.0
var _tank_test_list: Array = []


func _tank_test_tick() -> void:
	var sc = get_tree().current_scene
	var t := float(sc.get("mission_t"))
	if _tank_test == "go" and t > 46.0 and Game.swarm != null:
		_tank_test = "on"
		Swarm.anim_r = 30000.0  # (the pilot's far off, the catapult's flung it: drawn as if near)
		var si := seg_mid.size() / 2
		var gk := _gun_near(si, 6, Vector2(seg_mid[si].x, seg_mid[si].z))
		var g2 := Vector2(gun_pos[gk].x, gun_pos[gk].z)
		var along := (seg_b[si] - seg_a[si]).normalized()
		var skip: Array = []
		for i in 12:
			var at := g2 + along * (40.0 + 6.0 * i) * (1.0 if i % 2 == 0 else -1.0)
			var c: Dictionary = Game.swarm.story_bring("tank", Vector3(at.x, 0.0, at.y), Vector3.ZERO, skip)
			if c.is_empty():
				continue
			skip.append(int(c["id"]))
			c["wclimb"] = CLIMB_S
			c["wtp"] = at
			_tank_test_list.append(c)
		print("TANKTEST gun ", gk, " at ", gun_pos[gk], " seg ", si, " brought ", _tank_test_list.size())
	if _tank_test == "on" and t >= _tank_test_log:
		_tank_test_log = t + 1.0
		var st := []
		for c: Dictionary in _tank_test_list:
			var ln := "%d:%s" % [c["id"], ["gun", "leap", "prowl"][int(c["wr"])] if c.has("wr") else "-"]
			if c.has("wfall"):
				ln += " fall"
			if c.has("feed"):
				ln += " feed"
			if not c.has("wtp") and not c.has("wfall"):
				ln += " down"
			ln += " %s->%s pk %s v %.1f%s y %.1f l %.1f" % [c.get("wtp"), c.get("wtg"), c.get("wpk"), float(Swarm.bv_or(c, 0.0)), "" if Swarm.balive(c) else " DEAD", Swarm.bpos(c).y, float(Swarm.blift_or(c, 0.0))]
			st.append(ln)
		print("TANKTEST t ", snappedf(t, 0.1), " ", ", ".join(st))
var _rt_id := -1
var _rt_t := 0.0


## Tests (--wall-post-test=<mbt|ifv>[:n], a debug scene on THE SEAWALL with Tank-class in it): 8 s in, n (4) Tank-class put on the walkway
## 30-50 m either side of the post of that kind nearest the wall's middle, sent at it; each second a POSTTEST line (its hp, how many on it,
## the brought ones' state) till it's a wreck and 5 s after.
var _post_test: String = _post_test_arg()[0]
var _post_test_n: int = _post_test_arg()[1]
var _post_test_j := -1
var _post_test_t := 0.0
var _post_test_end := INF
var _post_test_list: Array = []
static func _post_test_arg() -> Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wall-post-test="):
			var v := a.get_slice("=", 1)
			return [v.get_slice(":", 0), int(v.get_slice(":", 1)) if ":" in v else 4]
	return ["", 4]


func _post_test_tick() -> void:
	var sc = get_tree().current_scene
	var t := float(sc.get("mission_t")) if sc != null and sc.get("mission_t") != null else _clock
	if _post_test_j < 0:
		if t < 8.0 or Game.swarm == null or _post_unit.is_empty():
			return
		var mid := seg_mid.size() / 2
		var bd := 1 << 30
		for j in _post_unit.size():
			if _post_type[j] == _post_test and absi(_post_seg[j] - mid) < bd:
				bd = absi(_post_seg[j] - mid)
				_post_test_j = j
		if _post_test_j < 0:
			_post_test = ""
			return
		var j := _post_test_j
		var si := _post_seg[j]
		var g2 := Vector2(gun_pos[_ngun + j].x, gun_pos[_ngun + j].z)
		var along := (seg_b[si] - seg_a[si]).normalized()
		var skip: Array = []
		for i in _post_test_n:
			var at := g2 + along * (30.0 + 5.0 * i) * (1.0 if i % 2 == 0 else -1.0) - seg_n[si] * 6.0
			var c: Dictionary = Game.swarm.story_bring("tank", Vector3(at.x, 0.0, at.y), Vector3.ZERO, skip)
			if c.is_empty():
				continue
			skip.append(int(c["id"]))
			c["wclimb"] = CLIMB_S
			c["wtp"] = at
			c["wsp"] = 1.0
			c["wln"] = randf_range(-TANK_LANE, TANK_LANE)
			c["wph"] = randf() * TAU
			c["wr"] = WR_GUN
			c["wgk"] = _ngun + j
			_post_test_list.append(c)
		_post_test_t = t + 1.0
		var u = _post_unit[j]
		LogBatch.out("POSTTEST %s post %d segment %d at %s: hp %.0f armour %.1f, %d Tank-class brought" % [_post_test, j, si, gun_pos[_ngun + j].round(), u.hp, u.armour, _post_test_list.size()])
		return
	if t >= _post_test_end:
		_post_test = ""
		return
	if t < _post_test_t:
		return
	_post_test_t = t + 1.0
	var u = _post_unit[_post_test_j]
	var st := []
	for c: Dictionary in _post_test_list:
		st.append("%d:%s%s" % [c["id"], "ON" if Swarm.blatched(c) else (["gun", "leap", "prowl"][int(c["wr"])] if c.has("wr") else "-"), "" if Swarm.balive(c) else " DEAD"])
	LogBatch.out("POSTTEST t %.1f %s hp %.1f/%.0f on it %d alive %s | %s" % [t, u.type, u.hp, u.hp_max, int(u.latched), u.alive, ", ".join(st)])
	if not u.alive and _post_test_end == INF:
		_post_test_end = t + 5.0


func _roof_test_tick() -> void:
	var pl = Game.player
	if pl == null or _clock < 6.0 or Game.props == null:
		return
	if _rt_id < 0:
		Game.props.roof_at(0.0, 0.0, 0.0)
		_rt_id = int(Game.props._roof_ids.keys().filter(func(i): return Game.props.broken[i] == 0)[3])
		var c: Vector3 = (Game.props.tree_solids[_rt_id] as AABB).get_center()
		pl.pos = Vector3(c.x + 22.0 * cos(Game.props.prop_yaw[_rt_id]), (Game.props.tree_solids[_rt_id] as AABB).end.y + 12.0, c.z - 22.0 * sin(Game.props.prop_yaw[_rt_id]))
		pl.vel = Vector3.ZERO
		_rt_t = _clock
		LogBatch.out("ROOFTEST dropped over block %d, roof at %.1f" % [_rt_id, (Game.props.tree_solids[_rt_id] as AABB).end.y])
	pl.hover = false
	pl.noe = false
	if int(_clock * 2.0) != int((_clock - get_process_delta_time()) * 2.0):
		LogBatch.out("ROOFTEST %.1f y %.1f grounded %s ground %.1f broken %d mode noe %s hp torso" % [_clock - _rt_t, pl.pos.y, pl.grounded, pl.ground_h, Game.props.broken[_rt_id], pl.noe])
	if _clock - _rt_t > 16.0:
		_roof_test = false


## THE AIR RAID SIRENS (the Developer's playtest 2026-11-06, #15: "no air raid sirens :( come on"): Evac's own was a 3D sound at the muster
## square, its cue lost when it came before the town's stage was up, and under the guns past a km. Over the whole bay from the
## first second, by the listener's distance from the city; off for the RTB.
const RAID_DB := Vector2(-3.0, -15.0)  # dB at RAID_NEAR, at RAID_FAR
const RAID_NEAR := 2500.0
const RAID_FAR := 16000.0
var _raid: AudioStreamPlayer = null


func _raid_tick(dt: float) -> void:
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null or Game.player == null:
		return
	if _raid == null:
		_raid = AudioStreamPlayer.new()
		var snd = load("res://audio/sfx/seawall_raid.ogg")
		if snd is AudioStreamOggVorbis:
			(snd as AudioStreamOggVorbis).loop = true
		_raid.stream = snd
		_raid.bus = Game.sfx_bus()
		_raid.volume_db = RAID_DB.y
		add_child(_raid)
		_raid.play()
	var lp: Vector3 = Game.player.pos
	var d := Vector2(lp.x - 260.0, lp.z + 7150.0).length()  # (Shiomi's middle)
	var want := lerpf(RAID_DB.x, RAID_DB.y, clampf((d - RAID_NEAR) / (RAID_FAR - RAID_NEAR), 0.0, 1.0))
	if String(st.beat.get("stage", "")) == "rtb":
		want = -60.0
	_city_pa_tick(dt, d, want)
	if _pa != null and _pa.playing:
		want -= PA_DUCK
	_raid.volume_db = move_toward(_raid.volume_db, want, dt * 8.0)


## THE CITY'S PA (the Developer 2026-11-09: "have a loud PA system ring out of the city from a panicked dude about how theyve broken through and full evac is in
## effect"): from the breach on, over the sirens, from the city's horns: by the listener's distance from it, in turn, a breath between.
const PA_CLIPS := ["res://audio/sfx/city_pa_breach_1.ogg", "res://audio/sfx/city_pa_breach_2.ogg"]
const PA_DB := Vector2(1.0, -16.0)
const PA_DUCK := 7.0
const PA_FIRST := 8.0
var _pa: AudioStreamPlayer = null
var _pa_t := PA_FIRST
var _pa_i := 0


## THE CITY DYING (the Developer 2026-11-09: "upsell the deaths of civlians wiht ambience e.g. screaming , I want this to be really horrific for the player"): thousands screaming, from the breach until you're gone: by the listener's distance from it.
const BED_DB := Vector2(-3.0, -20.0)
## (the Developer 2026-11-13: "lots of ambient background screams and shouting as this stage progresses": the bed builds: BED_RISE dB
## under its level as the breach opens, up to it over BED_SWELL s, and BED_PEAK over it by the last minute)
const BED_RISE := 9.0
const BED_SWELL := 150.0
const BED_PEAK := 2.0
var _bed: AudioStreamPlayer = null
var _bed_on_t := 0.0  # (s the city's been dying)


func _bed_tick(dt: float, d: float, on: bool) -> void:
	if _bed == null:
		if not on:
			return
		_bed = AudioStreamPlayer.new()
		var snd = load("res://audio/sfx/city_dying_bed.ogg")
		if snd is AudioStreamOggVorbis:
			(snd as AudioStreamOggVorbis).loop = true
		_bed.stream = snd
		_bed.bus = Game.voice_bus()  # (the city screaming) (VOICE ACTING: muted with the setting)
		_bed.volume_db = -50.0
		add_child(_bed)
		_bed.play()
	if on:
		_bed_on_t += dt
	var grow := lerpf(-BED_RISE, BED_PEAK, clampf(_bed_on_t / BED_SWELL, 0.0, 1.0))
	var want := lerpf(BED_DB.x, BED_DB.y, clampf((d - RAID_NEAR) / (RAID_FAR - RAID_NEAR), 0.0, 1.0)) + grow if on else -70.0
	_bed.volume_db = move_toward(_bed.volume_db, want, dt * 5.0)


## THE STREETS SHOUTING (the Developer 2026-11-13: "lots of ambient background screams and shouting as this stage progresses"):
## people and police shouting in Japanese at the crowds round you (tools/voice/city_shouts.mjs: 11 civilians, 4 police through a
## megaphone), more often as the breach goes on: one every SHOUT_GAP.x s at first, SHOUT_GAP.y by BED_SWELL s in. At a crowd within
## SHOUT_R m of you (the police at the muster's or now and then elsewhere), else somewhere in the streets near you. Local, no network.
const SHOUT_CIV := ["c01", "c02", "c03", "c04", "c06", "c07", "c08", "c09", "c10", "c11", "c12"]
const SHOUT_POLICE := ["p01", "p02", "p03", "p04"]
const SHOUT_GAP := Vector2(4.5, 1.4)
const SHOUT_R := 700.0
const SHOUT_N := 3
var _shout_pool: Array[AudioStreamPlayer3D] = []
var _shout_streams := {}
var _shout_t := 2.0
var _shout_k := 0


func _shouts_tick(dt: float, st) -> void:
	_shout_t -= dt
	if _shout_t > 0.0 or Game.player == null:
		return
	_shout_t = lerpf(SHOUT_GAP.x, SHOUT_GAP.y, clampf(_bed_on_t / BED_SWELL, 0.0, 1.0)) * randf_range(0.6, 1.4)
	if _shout_pool.is_empty():
		for i in SHOUT_N:
			var a := AudioStreamPlayer3D.new()
			a.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
			a.unit_size = 40.0
			a.max_distance = 1000.0
			a.attenuation_filter_cutoff_hz = 4000.0
			a.attenuation_filter_db = -14.0
			add_child(a)
			_shout_pool.append(a)
	var a: AudioStreamPlayer3D = null
	for b in _shout_pool:
		if not b.playing:
			a = b
			break
	if a == null:
		return
	var lp: Vector3 = Game.player.pos
	# (a crowd near you: who's shouting; the police at the muster, or one time in four anywhere)
	var ev = st.ss.evac if "ss" in st and st.ss != null and "evac" in st.ss else null
	var near: Array = []
	if ev != null:
		for c in ev.clumps:
			if int(c["people"]) > 0 and String(c["state"]) in ["walk", "flee", "trapped", "muster"] and Vector2(c["pos"].x - lp.x, c["pos"].z - lp.z).length() < SHOUT_R:
				near.append(c)
	var at: Vector3
	var police := false
	if not near.is_empty():
		var c: Dictionary = near[randi() % near.size()]
		var c2: Dictionary = near[randi() % near.size()]  # (of two, the nearer: mostly the crowds round you)
		if (c2["pos"] as Vector3).distance_squared_to(lp) < (c["pos"] as Vector3).distance_squared_to(lp):
			c = c2
		at = (c["pos"] as Vector3) + Vector3(randf_range(-15.0, 15.0), 0.0, randf_range(-15.0, 15.0))
		police = String(c["state"]) == "muster" or randf() < 0.25
	else:
		if Vector2(lp.x - 260.0, lp.z + 7150.0).length() > 3500.0:
			return  # (out of the city: nobody's near enough to hear)
		var ang := randf() * TAU
		at = lp + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(150.0, 450.0)
	at.y = Terrain.height(at.x, at.z) + 2.0
	var pick: Array = SHOUT_POLICE if police else SHOUT_CIV
	_shout_k += 1
	var id := String(pick[(_shout_k * 7 + randi() % 3) % pick.size()])
	if not _shout_streams.has(id):
		_shout_streams[id] = load("res://audio/sfx/city_shout_%s.ogg" % id)
	a.stream = _shout_streams[id]
	a.position = at
	a.pitch_scale = randf_range(0.96, 1.04)
	a.volume_db = randf_range(-3.0, 2.0) + (3.0 if police else 0.0)
	a.play()


func _city_pa_tick(dt: float, d: float, raid_want: float) -> void:
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null:
		return
	var pb := String(st.beat.get("id", ""))
	_bed_tick(dt, d, pb in ["town_breach", "exit_wall_last", "exit_wall_go"])
	if not pb in ["town_breach", "exit_wall_last"]:
		return
	_shouts_tick(dt, st)
	if _pa == null:
		_pa = AudioStreamPlayer.new()
		_pa.bus = Game.voice_bus()  # (VOICE ACTING: muted with the setting)
		add_child(_pa)
	_pa.volume_db = lerpf(PA_DB.x, PA_DB.y, clampf((d - RAID_NEAR) / (RAID_FAR - RAID_NEAR), 0.0, 1.0)) if raid_want > -50.0 else -60.0
	if _pa.playing:
		return
	_pa_t -= dt
	if _pa_t <= 0.0:
		_pa_t = randf_range(6.0, 12.0)
		_pa.stream = load(PA_CLIPS[_pa_i % PA_CLIPS.size()])
		_pa_i += 1
		_pa.play()


## THE NEWS (the Developer's playtest 2026-11-06: "tons of nonsense barks talking about stuff that isnt remotely happening",
## "is anyone actually being eaten", "its literally not on fire the city is fine", "not even any beta around"): the calls that
## say something's happening, said when it is, off the real counts, each once. Host; once a second.
const NEWS_FORT_R := 1350.0  # m from the wall: a Fort-class this near, up out of the water, is "on the beach"
const LEFT_EATEN_MIN := 12  # a second, at least, with any BETA behind the wall
const NEWS_THROUGH := 25  # BETA behind the wall: they're in the streets
const NEWS_FIRES := 4
const NEWS_FIRES_MANY := 14
var _news_t := 2.0
var _news_said := {}
var _fort_called := {}
var _fort_call_t := -99.0


## How many BETA are behind the wall (awake, in the streets or on their way there).
func through_count() -> int:
	var n := 0
	if Game.swarm != null:
		for c: Dictionary in Game.swarm._active:
			if Swarm.balive(c) and _inland(Swarm.bpos(c)):
				n += 1
	return n


func _news_say(st, key: String, kind: String, id: String) -> void:
	if _news_said.has(key):
		return
	_news_said[key] = true
	st._cue([0.0, kind, id])


func _news_tick(dt: float) -> void:
	_news_t -= dt
	if _news_t > 0.0 or not Net.is_host():
		return
	_news_t = 1.0
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null:
		return
	for f in FortClass.all:
		if not is_instance_valid(f) or f.dead or not f.marching or f.submerged or _fort_called.has(f):
			continue
		var fd := INF
		for sm in seg_mid:
			fd = minf(fd, Vector2(f.pos.x - sm.x, f.pos.z - sm.z).length())
		# (the Developer's playtest 2026-11-09: "walls already melted stop cp repeating that line": a couple of times while it's still standing, never after)
		if fd < NEWS_FORT_R and Terrain.height(f.pos.x, f.pos.z) > 0.5 and _clock - _fort_call_t > 120.0 and _fort_called.size() < 2 and breaches() == 0:
			_fort_called[f] = true
			_fort_call_t = _clock
			st._cue([0.0, "urgent", "st_sw_cp_fort"])
			if _fort_called.size() == 1:
				st._cue([0.0, "say", "st_sw_01_fort"])
	var ev = st.ss.evac if st.ss != null and "evac" in st.ss else null
	if ev == null:
		return
	var through := through_count()
	_through_n = through
	if bool(ev.shelter_on) and int(ev.clock) < 0 and int(ev.shelter_left) <= 0 and int(ev.shelter_walking) <= 0:
		_news_say(st, "sealed", "say", "st_sw_ev_sealed")
	# THE PEOPLE LEFT BEHIND (2 full runs, 2026-11-06: ~2,500 of them stopped being counted at the withdrawal, 0-14 ever killed): with BETA in
	# the streets they die, off the "left" ledger, screams and all, while the flight goes south.
	if bool(ev.closed) and int(ev.left) > 0 and breaches() > 0:
		var k: int = mini(int(ev.left), maxi(LEFT_EATEN_MIN, through / 2))
		ev.left -= k
		ev.dead += k
		if ev.get("pressure") != null:
			ev.pressure.scream_at(ev.centre, k)
	if through >= NEWS_THROUGH and int(ev.dead) > 0:
		_news_say(st, "eaten", "urgent", "st_sw_ev_city")
	if through >= NEWS_THROUGH * 3 and _news_said.has("eaten"):
		_news_say(st, "jam", "say", "st_sw_ev_jam")
	var fires: int = ev.pressure.fires_n() if ev.get("pressure") != null else 0
	if fires >= NEWS_FIRES:
		_news_say(st, "burning", "say", "st_sw_01_burning")
	if fires >= NEWS_FIRES_MANY:
		_news_say(st, "burning2", "say", "st_sw_ev_burning")
	var down := 0
	for b in seg_broken:
		down += 1 if b != 0 else 0
	if down >= 3:
		_news_say(st, "falling", "say", "st_sw_wall_fall")


func _chat_say(st, ids: Array) -> bool:
	var ow = st.ss.other if st.ss != null else null
	for id in ids:
		if _chat_said.has(id):
			return false
		if id in ["st_sw_01_shiden", "st_sw_01_reply"] and (ow == null or ow.alive_n() == 0):
			return false
		var who := String(id).get_slice("_", 2)
		if who in ["01", "02", "03"]:
			var w = st.flight.get(who)
			if w == null or not w.alive:
				return false
	var d := 0.0
	for id in ids:
		_chat_said[id] = true
		st._queue_line(String(id), d, false)
		d += 7.0
	return true


func _chat_taka(st) -> bool:
	for ids in CHAT_TAKA[String(st.beat.get("id", ""))]:
		if String(ids[0]).ends_with("felt") and _clock - _ram_t > 6.0:
			continue  # (just after a blow, or not at all)
		if _chat_say(st, ids):
			return true
	return false


func _chat_shiden(st) -> bool:
	var ss = st.ss
	var ow = ss.other if ss != null else null
	if ow == null or ow.alive_n() == 0:
		return false
	var ids: Array = []
	var n: int = ow.alive_n()
	if n < _chat_alive:
		ids.append(["st_sw_sd_loss"])
	_chat_alive = n
	if ow.hunt_kills > _chat_kills:
		ids.append(["st_sw_sd_kill"])
	_chat_kills = ow.hunt_kills
	match String(ow._hunt_kind):
		"city":
			ids.append(["st_sw_sd_city"])
		"laser":
			ids.append(["st_sw_sd_lasers"])
	var up := 0
	for c: Dictionary in Game.swarm._active:
		if Swarm.balive(c) and c.has("wtp"):
			up += 1
	if up >= 8:
		ids.append(["st_sw_sd_tanks"])
	for w in ow.pilots:
		if w is Wingman and w.alive and w.ammo_frac() < 0.3:
			ids.append(["st_sw_sd_rearm"])
			break
	ids.append(["st_sw_sd_holding", "st_sw_01_reply"])
	for e in ids:
		if _chat_say(st, e):
			return true
	return false


var _ram_t := -99.0


func _site_tick(dt: float) -> void:
	_clock += dt
	if _roof_test:
		_roof_test_tick()
	_raid_tick(dt)
	_chat_tick(dt)
	_news_tick(dt)
	_tube_tick()
	_tube_seq_tick(dt)
	_ceiling_tick()
	_front_tick(dt)
	var h0 := Hitch.ts()
	_units_tick(dt)
	_landed_tick(dt)
	_overrun_tick()
	h0 = Hitch.lap2("seawall.units", h0)
	_lift_tick(dt)
	_rec_t -= dt
	if _rec_t <= 0.0:
		_rec_t = 2.0
		_record()
	_maul_tick(dt)
	if _tank_test != "":
		_tank_test_tick()
	if _post_test != "":
		_post_test_tick()
	if Net.is_host():
		h0 = Hitch.ts()
		_guns_tick(dt)
		Hitch.lap_s("seawall.guns", h0)
	if HeavyLaser.ship_src != self and not seg_mid.is_empty():
		HeavyLaser.ship_src = self  # (THE HEAVY LASER ON THE WALL: the wall and its batteries are its prey; the battleships first, through the fleet's FleetDamage: hl_ships)
	if seg_mid.is_empty() or not Net.is_host():
		return
	h0 = Hitch.ts()
	var hp := Hitch.ts()  # (--cpuprof: seawall.pour's parts, perf pass 2026-12-05)
	_pour_tick(dt)
	hp = Hitch.lap2("sw.pour_tick", hp)
	_city_tick(dt)
	if pour_on and not pour_pts.is_empty() and Game.allies != null and Game.swarm != null:
		_sweep_to_holes(ceili(POUR_SWEEP * (2.0 if Swarm.half_on else 1.0) * Engine.time_scale / float(Engine.physics_ticks_per_second)))
	hp = Hitch.lap2("sw.city", hp)
	_fleet_aim_tick(dt)
	Hitch.lap2("sw.fleet_aim", hp)
	h0 = Hitch.lap2("seawall.pour", h0)
	_fw_n += 1
	for f in FortClass.all:
		if is_instance_valid(f) and not f.dead:
			_fort_wall(f, dt)
	Hitch.lap_s("seawall.forts", h0)


## THE ACID SHOWS (the Developer's playtest 2026-11-09, "didn acid, but doesnt seem to actually melt the wall": it did, to the floor THE HOLD keeps, with only
## a darker tint to show for it): eaten patches up the face where it's working, ACID_SCARS a segment at most. Looks only.
const ACID_SCAR_EVERY := 1.4
const ACID_SCARS := 14
var _acid_scar_t := 0.0
var _acid_scars := {}  # segment -> patches on it


func _acid_melt(i: int, dt: float) -> void:
	_acid_scar_t -= dt
	var had := int(_acid_scars.get(i, 0))
	if _acid_scar_t > 0.0 or had >= ACID_SCARS:
		return
	_acid_scar_t = ACID_SCAR_EVERY
	_acid_scars[i] = had + 1
	var m := Vector2(seg_mid[i].x, seg_mid[i].z)
	_scar(i, m + (seg_b[i] - seg_a[i]).normalized() * randf_range(-42.0, 42.0), randf_range(8.0, 58.0), randf_range(12.0, 26.0), false)


const FW_EVERY := 4
var _fw_n := 0
var _fw_best := {}  # FortClass -> the segment its acid is on (-1: none), as its last look found


## One Fort-class at the wall (the host's): the Laser-class drop, its march, its acid on the nearest face.
func _fort_wall(f: FortClass, dt: float) -> void:
	if f.awake and not _lz_dropped and (not lz_wait or f == lz_carrier):
		_lz_drop(f)
	if not f.awake:
		return  # (waiting out at sea for the story's "fort_go")
	var fp: Vector3 = f.pos
	var p2 := Vector2(fp.x, fp.z)
	# (its two walks of every segment, the march's and the acid's, every 4th tick, each Fort-class on its own tick: at 5 m/s it's a third
	# of a metre between; every tick for all of them was ~0.4 ms a tick in THE SEAWALL's breach, perf audit 2026-11-12. The acid lands
	# every tick on the face last found.)
	var best := int(_fw_best.get(f, -1))
	if not _fw_best.has(f) or (_fw_n + f.net_id) % FW_EVERY == 0 or (best >= 0 and seg_broken[best] != 0):
		_fort_march(f, p2)
		best = -1
		var bd := ACID_R + _hw
		for i in seg_mid.size():
			if seg_broken[i] != 0:
				continue
			var d := p2.distance_to(Vector2(seg_mid[i].x, seg_mid[i].z))
			if d < bd + 50.0:
				var s := (p2 - seg_a[i]).dot(seg_n[i])
				if s > 0.0 and s < bd:
					bd = s
					best = i
		_fw_best[f] = best
	if best < 0:
		return
	hurt(best, ACID_DPS * dt)
	_acid_melt(best, dt)
	_lines("acid", ["st_sw_wall_acid"])
	_acid_fx -= dt
	if _acid_fx <= 0.0 and Game.gore != null:
		_acid_fx = 0.25
		var m := seg_mid[best]
		var hit := Vector2(m.x, m.z) + seg_n[best] * (_hw + 2.0) + (seg_b[best] - seg_a[best]).normalized() * randf_range(-30.0, 30.0)
		Game.gore.mist(Vector3(hit.x, randf_range(10.0, 55.0), hit.y), 5.0, Color(0.55, 0.85, 0.2))


## THE THUNDERBOLTS (the Developer 2026-11-08: "bring in 3 of my fancy new A10 big boy mechs ... They can jet ontop of the wall and
## fire, then when the wall is breached fall back and try to cover the breach with their guns, before they get overrun"): the
## mission's "allies_later" a10 groups (gen_seawall.py, "ally_spawn" in THE SURGE) up on the walkway; at the first hole each drops
## back off the wall to a post A10_BACK m behind it, spread A10_SPREAD m along it either side of the hole, and holds there, its guns on
## what pours through. Nothing saves them: they hold till they're dry and eaten (docs/a10_tsa_role.md: weak once surrounded).
const A10_GROUPS := ["a10_0", "a10_1", "a10_2"]
const A10_BACK := 190.0  # (380 / 230 till the Developer 2026-11-08: "taking off, landing near the breach and trying to cover it")
const A10_SPREAD := 160.0


func _a10_fall_back(i: int, _bp: Vector3) -> void:
	if Game.allies == null or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()):
		return
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	var n := 0
	var rs0 = st.rs if st != null and "rs" in st else null
	if rs0 != null and rs0.get("cfg") is Dictionary and (rs0.cfg as Dictionary).has("convoy"):
		rs0.cfg["convoy"]["allies_stop"] = true  # (no more rounds from the trucks: they hold till they're dry; the Destroyer-class's front shrugs off their guns as it does anyone's)
	for k in A10_GROUPS.size():
		var gi := -1
		for j in Game.allies.groups.size():
			if String(Game.allies.groups[j]["name"]) == A10_GROUPS[k]:
				gi = j
		if gi < 0:
			continue
		var along := Vector2(-seg_n[i].y, seg_n[i].x) * A10_SPREAD * float(k - 1)
		var g := Vector2(seg_mid[i].x, seg_mid[i].z) - seg_n[i] * (_hw + A10_BACK * (1.0 if k == 1 else 0.8)) + along
		var rs = st.rs if st != null and "rs" in st else null
		var busy := false
		if rs != null:
			for u in Game.allies.groups[gi]["units"]:
				if rs.ally_rs.has(u.id):
					rs.ally_rs[u.id]["home"] = Vector3(g.x, 0.0, g.y)  # (at the trucks: it goes to its new post when it's loaded)
					busy = true
		if not busy:
			Game.allies.order(gi, "go", [g.x, g.y])
			for u in Game.allies.groups[gi]["units"]:
				# (guns cold and up on its units till it's there, the Developer 2026-11-08: "shooting but his cannons are facing the other way,
				# have them stop firing to reposition": it won't lift off while it's firing. Its new post is home: no leash back to the walkway)
				u.mech_redeploy = true
				u.mech_home = Vector3(g.x, 0.0, g.y)
		n += 1
	if n > 0:
		if st != null and st.has_method("_cue"):
			# (the Developer's playtest 2026-11-09: "she should say THE WALLS BREACHED first": this one, urgent, cut it off)
			var ref: WeakRef = weakref(st)  # (not the node: the mission left inside 4.5 s, "Lambda capture at index 0 was freed", list item 76)
			get_tree().create_timer(4.5).timeout.connect(func():
				var st2 = ref.get_ref()
				if st2 != null:
					st2._cue([0.0, "urgent", "st_sw_cp_a10_back"]))
		LogBatch.out("SEAWALL the A-10s fall back off the wall to cover the hole at segment %d: %d of them" % [i, n])


## The first hole's places for the story (every machine: the beats' waypoints after it): "sw_breach" BREACH_IN m behind
## it, "sw_city" half way from there to the nearest of the city's points (Evac's muster and districts), the fight's.
const BREACH_IN := 250.0
var _bp_done := false
var _bp_def := false
func _breach_points(i: int) -> void:
	var st = get_tree().current_scene.get("story") if get_tree().current_scene != null else null
	if st == null or not ("points" in st) or (_bp_done and i >= 0) or (i < 0 and (_bp_def or _bp_done)):
		return
	var ev = st.ss.evac if "ss" in st and st.ss != null and "evac" in st.ss else null
	if i < 0 and ev == null:
		return  # (the defaults wait for the evacuation's places)
	_bp_done = _bp_done or i >= 0
	_bp_def = true
	if i < 0:
		i = seg_mid.size() / 2  # (the defaults, till the first hole: the wall's middle)
	var g := Vector2(seg_mid[i].x, seg_mid[i].z) - seg_n[i] * (_hw + BREACH_IN)
	var bp := Vector3(g.x, Terrain.height(g.x, g.y), g.y)
	var cp := bp
	if ev != null:
		var best := INF
		for q in [ev.muster] + (ev.districts as Array):
			var d := Vector2(q.x - bp.x, q.z - bp.z).length()
			if d < best:
				best = d
				cp = bp.lerp(q, 0.5)
	cp.y = Terrain.height(cp.x, cp.z)
	if ev != null and pour_pts.is_empty():
		pour_pts = ev.city_pts()  # (the climbers' lures go there before any pour)
	st.points["sw_breach"] = bp
	st.points["sw_city"] = cp
	if _bp_done:
		_a10_fall_back(i, bp)
	LogBatch.out("SEAWALL: %s at segment %d: sw_breach (%.0f, %.0f), sw_city (%.0f, %.0f)" % ["the first hole" if _bp_done else "the defaults", i, bp.x, bp.z, cp.x, cp.z])


## THE POUR (the Developer 2026-11-04: "do the breach where beta pour into the city and start killing and eating and
## levelling it"): once the story says (its "pour" cue, the city's points: Evac's muster and districts), every breach
## puts out a LURE every LURE_EVERY s (at most LURE_MAX about at once): an Allies prey point (the wall units' contract)
## in the hole, that walks away inland ahead of the BETA, through the gap, LURE_IN m behind the wall and on to one of the
## city's points (the nearest three to the hole, in turn). It only moves on while a BETA is within LURE_LEAD of it (it
## waits for them, LURE_WAIT); at its end it holds LURE_HOLD s, then it's gone and they hunt what's about (the crowds, the
## convoys, the flight). The swarm hunts the nearest prey: the BETA at a hole follow it through and into the streets.
## Formations near an open hole are broken off into it (BREAK, as at the wall's face). The Destroyer-class level what
## they run through (EvacPressure's raze), the rest kill and feed on the crowds (Evac's own). The host's.
class Lure extends RefCounted:
	var slot := 0
	var pos := Vector3.ZERO
	var sim_pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var alive := true
	# (the Developer's playtest 2026-11-28 #18, "fort class stabbing the destroyed already wall": a lure is a point the BETA follow, not a
	# thing to strike, but FortClass._pick took it as a unit in its barb's reach (an ally_hit, alive, targetable): the Fort-class at a hole
	# stood stabbing the lure in the rubble, over and over, instead of going through. Not targetable: the Fort-class passes it by;
	# the swarm's own hunting (Allies' targets) never looks at this)
	var targetable := false
	var radius := 20.0
	var threat := INF
	var exposed := true
	var no_cling := true  # (as WallUnit's)
	var yields := true  # (a pilot right beside one that's after it comes first: Swarm.YIELD_R)
	var v := 10.0  # m/s
	var lead := 80.0  # m: moves on only with a BETA this close
	var climb := false  # (a climber's, off a standing segment: apart from the holes')
	var idle := 0.0
	var dd := false  # (a Destroyer-class's own, leading its charge through the streets: not counted among the pour's)
	var path: Array = []  # Vector2s
	var i := 0
	var hold := 0.0
	var life := 0.0

	func ally_hit(_part: String, _amount: float, _kind: String) -> void:
		pass

	func ally_latched(_count: int) -> void:
		pass

const LURE_V := 10.0
const LURE_LEAD := 80.0
const LURE_WAIT := 260.0
const LURE_IN := 160.0
const LURE_EVERY := 20.0
const LURE_MAX := 18
const CLIMB_LURE_MAX := 4  # (the climbers' own, apart: 9 of them idle from before the breach held every slot, so the first hole got none for minutes)
const LURE_IDLE_S := 45.0  # s with no BETA near it: it's given up
const LURE_HOLD := 60.0
const LURE_LIFE := 360.0
const POUR_BREAK_K := 6.0
## The fighters' cap while a hole pours (Swarm.max_active, 320, otherwise): 1100 till the Developer 2026-12-05 (#13 "30 fps": 854
## fighting, swarm 11 ms + mission 8 ms a tick). The rest wait in their masses on the beach and come through as places free.
## (400 till 2026-12-05's whole-mission run: the breach at 380-400 fighting was 16.4 ms CPU frames; 240 keeps the pour flooding the
## town over the pace's 200)
const POUR_ACTIVE := 240
var _through_n := 0  # (_news_tick's count, once a second, and those sent through since)
const POUR_BREAK_R := 900.0  # m from a hole: a formation there is broken off into it
const POUR_FOCUS := 0.65  # (0.92 till the Developer 2026-11-08: "dont have one breach become the sole focus": the rest go on at the standing wall; 0.35 till 2026-11-09: "big breach but nothing is happenign through it, more waves should becoming from th sea for it including destroyers")
const POUR_BAND_HALF := 22  # (THE LAST STAND, the Developer 2026-11-09: "other areasof the wall arent defended so they get breached too": segments either way of the middle that can go once they're through; BAND_HALF's 7 had the waves 2 km off grinding at wall that couldn't break)
const POUR_WALL_K := 2.5  # (damage to what's left of it)
const POUR_LURE_V := 24.0  # m/s (10 had them queueing behind it)
const POUR_SWEEP := 300  # hunters looked at a second
const COLLAPSE_EVERY := Vector2(18.0, 30.0)  # s: the most hurt stretch under attack gets a Destroyer's worth more
const COLLAPSE_K := 0.2  # of a segment's HP, before POUR_WALL_K
const POUR_THRU_V := 18.0  # m/s: through a hole's footprint, inland (swarm_pass)
const POUR_EXIT := 30.0  # m past the land face before they're their own again
const POUR_SLIDE_V := 45.0  # m/s: along the wall's face to a hole (14 was undone by their own walking along it: 2026-11-05 audit)
const POUR_SLIDE_SEGS := 4  # (16 till 2026-11-08: BETA at the wall a kilometre and a half off left it for the hole; those further on keep at the segment before them)  # (a hole within this many segments of the one they're pressed against)  # (the share of the waves WaveDirector sends at a hole once the pour's on: pour_hole)
var pour_pts: Array = []  # Vector3: the city's points (Evac's muster and districts: set as soon as the evacuation's known)
var pour_on := false  # (the story's "pour": the BETA at the holes sent through; the climbers' lures don't need it)
var _lures: Array = []
var _lure_t := {}  # segment -> s to its next lure
var _lure_k := 0
var _pour_dt := 0.0


func pour(pts: Array) -> void:
	pour_pts = pts.filter(func(q): return q is Vector3 and q != Vector3.INF)
	pour_on = true
	_hole_gen = -1
	for u in _lures:
		if u.climb:
			u.alive = false
	LogBatch.out("SEAWALL: THE POUR on: %d city points, %d breaches open" % [pour_pts.size(), breaches()])


## THE POUR's waves (WaveDirector's line ring): a hole to go for, [POUR_THROUGH m behind it (on the ground: the wave rolls on
## through the gap, Swarm.move_formation lets a mass pass a breached segment), the way to the sea (a unit Vector3), the hole's
## sea face (40 m out), the hole (its segment: THE COLUMN's squeeze)]; [] none open or the pour's off.
const POUR_THROUGH := 400.0
func pour_hole(rng: RandomNumberGenerator) -> Array:
	if not pour_on:
		return []
	var holes: Array = []
	for i in seg_broken.size():
		if seg_broken[i] != 0:
			holes.append(i)
	if holes.is_empty():
		return []
	var i: int = holes[rng.randi() % holes.size()]
	var n := seg_n[i]
	var along := (seg_b[i] - seg_a[i]).normalized()
	var j := along * rng.randf_range(-25.0, 25.0)
	var p := Vector2(seg_mid[i].x, seg_mid[i].z) - n * (_hw + POUR_THROUGH) + j
	var f := Vector2(seg_mid[i].x, seg_mid[i].z) + n * (_hw + 40.0) + j  # (its sea face: a wave that can't be put out for the far side goes here)
	return [Vector3(p.x, Terrain.height(p.x, p.y), p.y), Vector3(n.x, 0.0, n.y), Vector3(f.x, Terrain.height(f.x, f.y), f.y), i]


## THE CITY OVERRUN (the Developer 2026-11-12: "the breach into the city itself needs some checks and rework, since ive barely got
## to that point ... max chaos, screams, people being eaten, a general overrun scene"): spec's BETA ({kind: n}) brought out of the
## formations into Shiomi's streets at once, each 50-140 m off a crowd that's out (or a district, a few), there to hunt what's
## about; the Destroyer-class among the buildings (EvacPressure's raze). The debug scene "seawall_overrun" calls it once the crowds
## are up out of the shelters, to get at the city's phase in seconds; any later beat can too. The host's.
const OVERRUN_AFTER := 14.0  # s of the pour (the debug scene's): the shelters' first crowds up and in the streets
const OVERRUN_SCENE := {"tank": 70, "warrior": 90, "destroyer": 5, "grappler": 8}
const OVERRUN_MISSION := {"tank": 45, "warrior": 50, "destroyer": 3, "grappler": 4}  # (the mission's "overrun" cue: THE SEAWALL's city falling fast)
var _overrun_done := false
var _overrun_t := 0.0
func overrun(spec: Dictionary) -> void:
	_overrun_done = true
	var sc := get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	var ev = st.ss.evac if st != null and st.ss != null and "evac" in st.ss else null
	if ev == null or Game.swarm == null or not Game.swarm.authority:
		return
	var spots: Array = []
	for i in range(1, ev.clumps.size()):
		var cl: Dictionary = ev.clumps[i]
		if String(cl["state"]) in ["walk", "flee", "trapped"] or (String(cl["state"]) == "stop" and int(cl["people"]) > 0):
			spots.append(cl["pos"])
	for d in ev.districts:
		spots.append(d)
	if spots.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1112
	_overrun_q.clear()
	_overrun_placed.clear()
	_overrun_n = 0
	for kind in spec:
		for k in int(spec[kind]):
			var at: Vector3 = spots[rng.randi() % spots.size()] if kind != "destroyer" else ev.districts[k % ev.districts.size()]
			var a := rng.randf() * TAU
			var r := rng.randf_range(50.0, 140.0)
			var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
			p.y = Terrain.height(p.x, p.z)
			_overrun_q.append([String(kind), p, at])
	_overrun_spots = spots.size()


## (the overrun's BETA brought OVERRUN_PER_TICK a tick: all ~100 at once were a 32-62 ms frame on the cue, the Developer's playtest
## 2026-11-28 at T+15:06; ~9 ticks this way, still in the streets in a sixth of a second)
const OVERRUN_PER_TICK := 12
var _overrun_q: Array = []  # [kind, place, the crowd it's put round]
var _overrun_placed: Array = []
var _overrun_n := 0
var _overrun_spots := 0


func _overrun_tick() -> void:
	if _overrun_q.is_empty() or Game.swarm == null:
		return
	for i in mini(OVERRUN_PER_TICK, _overrun_q.size()):
		if _overrun_q.is_empty():
			break  # (the filter below emptied it: a kind with none left to bring)
		var e: Array = _overrun_q.pop_front()
		var p: Vector3 = e[1]
		var got: Dictionary = Game.swarm.story_bring(String(e[0]), p, (e[2] as Vector3) - p, _overrun_placed)
		if got.is_empty():
			_overrun_q = _overrun_q.filter(func(q): return q[0] != e[0])  # (none of that kind left to bring)
			continue
		_overrun_placed.append(int(got["id"]))
		Swarm.set_bpos(got, p)
		Game.swarm._place(got)
		_overrun_n += 1
	if _overrun_q.is_empty():
		LogBatch.out("SEAWALL OVERRUN: %d BETA put in Shiomi's streets round %d crowds and districts" % [_overrun_n, _overrun_spots])


## The nearest living gun to p within `segs` segments of si either way, or -1.
func _gun_near(si: int, segs: int, p: Vector2) -> int:
	var best := -1
	var bd := INF
	for k in range(maxi(si - segs, 0), mini(si + segs, seg_broken.size() - 1) + 1):
		for g in _seg_guns.get(k, []):
			if gun_alive[g] != 0:
				var d := p.distance_squared_to(Vector2(gun_pos[g].x, gun_pos[g].z))
				if d < bd:
					bd = d
					best = int(g)
	return best


## A Tank-class down off the walkway into the city (before any hole, or away from one): a lure out from that segment's foot
## (one every CLIMB_LURE_EVERY s a segment, within LURE_MAX), to lead it and those after it to the people.
const CLIMB_LURE_EVERY := 30.0
var _climb_lure_t := {}  # segment -> mission_t its last lure went out
func _climb_lure(si: int) -> void:
	if pour_pts.is_empty() or Game.allies == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_climb_lure_t.get(si, -1.0e9)) < CLIMB_LURE_EVERY:
		return
	var alive := 0
	for u in _lures:
		alive += 1 if u.alive and u.climb else 0
	if alive >= CLIMB_LURE_MAX or pour_on:
		return
	_climb_lure_t[si] = now
	_lure_out(si)
	_lures.back().climb = true


## The nearest open hole within POUR_SLIDE_SEGS segments of segment si along the wall, or -1.
## (cached per segment, rebuilt when a breach opens (_breach_gen): every BETA pressed to the face asked it every frame, up
## to 2 x POUR_SLIDE_SEGS looks each: perf 2026-11-05)
var _hole_of := PackedInt32Array()
var _hole_gen := -1
func _hole_near(si: int) -> int:
	if _hole_gen != _breach_gen or _hole_of.size() != seg_broken.size():
		_hole_gen = _breach_gen
		_hole_of.resize(seg_broken.size())
		for j in seg_broken.size():
			var h := -1
			for k in range(1, POUR_SLIDE_SEGS + 1):
				if j - k >= 0 and seg_broken[j - k] != 0:
					h = j - k
					break
				if j + k < seg_broken.size() and seg_broken[j + k] != 0:
					h = j + k
					break
			_hole_of[j] = h
	return _hole_of[si]


## THE LAST STAND's plumbing (the Developer's playtest 2026-11-09: "big breach but nothing is happenign through it", "grappelrs stopped here not sure why"): by a hole
## the wall's no prey, so a hunter there with no lure in reach just stood on the sand. Sent at the hole's lure, by name, wherever it's stood; one in a pilot's face fights him.
var _hole_lure := {}  # segment -> its newest Lure
var _sweep_i := 0
var _collapse_t := 12.0


func _send_through(c: Dictionary) -> void:
	if Swarm.bkind(c) == "laser" or pour_pts.is_empty():
		return
	var p: Vector3 = Swarm.bpos(c)
	var h := _hole_for(Vector2(p.x, p.z))
	if h < 0:
		return
	var u = _hole_lure.get(h)
	if u == null or not u.alive:
		_lure_out(h)
		u = _hole_lure.get(h)
	if u != null:
		Game.swarm.story_prey(c, u)


## (POUR_SWEEP a second, a share a tick from the per-tick path: all 300 in the once-a-second city tick was a 3-8 ms tick
## through THE SEAWALL's breach, perf pass 2026-12-05)
var _sweep_holes: Array[Vector2] = []
var _sweep_standing := -1
var _sweep_holes_n := -1


func _sweep_to_holes(count := POUR_SWEEP) -> void:
	var t0 := Hitch.ts()  # (--cpuprof: sw.sweep)
	_sweep_pass(count)
	Hitch.lap_s("sw.sweep", t0)


func _sweep_pass(count := POUR_SWEEP) -> void:
	var sw = Game.swarm
	var n: int = sw._active.size()
	if n == 0:
		return
	# (the holes' list kept while the count of standing stretches is the same: built afresh every tick it was most of this
	# pass's 0.1 ms, THE BETA STORE stage 3's measuring)
	var standing := seg_broken.count(0)
	if standing != _sweep_standing or _sweep_holes_n != seg_broken.size():
		_sweep_standing = standing
		_sweep_holes_n = seg_broken.size()
		_sweep_holes.clear()
		for i in seg_broken.size():
			if seg_broken[i] != 0:
				_sweep_holes.append(Vector2(seg_mid[i].x, seg_mid[i].z))
	var holes := _sweep_holes
	if holes.is_empty():
		return
	var r2 := POUR_BREAK_R * POUR_BREAK_R
	var a10s := _a10_units().filter(func(u): return not u.downed)
	for k in mini(count, n):
		_sweep_i = (_sweep_i + 1) % n
		var c: Dictionary = sw._active[_sweep_i]
		if not Swarm.balive(c) or Swarm.binert(c) or Swarm.blatched(c) or c.has("wgc") or Swarm.bkind(c) == "laser":
			continue
		var p: Vector3 = Swarm.bpos(c)
		# (the Developer's playtest 2026-11-09: "nothings attack a10 just ignoring it", "or they could have peeled off for the A10 nearby": sent past it at the holes, they never looked)
		var dd: bool = Swarm.bkind(c) == "destroyer"
		var mob = null
		if dd or int(c["id"]) % 4 == 0:
			var mr := A10_MOB_DD_R if dd else A10_MOB_R
			for au in a10s:
				if Vector2(au.pos.x - p.x, au.pos.z - p.z).length() < mr:
					mob = au
					break
		if mob != null:
			if not (c.get("prey") in a10s):
				sw.story_prey(c, mob)
			continue
		if c.has("prey"):
			continue
		var q := Vector2(p.x, p.z)
		var near := false
		for hp in holes:
			if q.distance_squared_to(hp) < r2:
				near = true
				break
		if near and not _inland(p) and not sw.near_human(p, 140.0):
			_send_through(c)


## Once they're through the rest of it goes: every so often the most hurt in-band stretch with a mass at it takes a heavy blow (it needs BETA there: none of it falls by itself).
func _collapse_tick(step: float) -> void:
	if not pour_on or not Net.is_host():
		return
	_collapse_t -= step
	if _collapse_t > 0.0:
		return
	_collapse_t = randf_range(COLLAPSE_EVERY.x, COLLAPSE_EVERY.y)
	var best := -1
	var low := INF
	for u in _units:
		if u.alive and u.exposed and in_band(u.seg) and seg_hp[u.seg] < low:
			low = seg_hp[u.seg]
			best = u.seg
	if best >= 0:
		hurt(best, seg_max * COLLAPSE_K)


## A hole within r of p (xz)?
func breach_near(p: Vector3, r: float) -> bool:
	for i in seg_broken.size():
		if seg_broken[i] != 0 and Vector2(seg_mid[i].x - p.x, seg_mid[i].z - p.z).length() < r:
			return true
	return false


func _pour_tick(dt: float) -> void:
	if pour_pts.is_empty() or Game.allies == null or Game.swarm == null:
		return
	if DebugScenes.current == "seawall_overrun" and not _overrun_done:
		_overrun_t += dt
		if _overrun_t > OVERRUN_AFTER:
			overrun(OVERRUN_SCENE)
	_pour_dt += dt
	if _pour_dt < 0.25:
		return
	var step := _pour_dt
	_pour_dt = 0.0
	var alive := 0
	for u in _lures:
		alive += 1 if u.alive and not u.dd and not u.climb else 0
	for i in seg_broken.size():
		if seg_broken[i] == 0 or not pour_on:
			continue
		var t := float(_lure_t.get(i, 0.0)) - step
		if t <= 0.0 and alive < LURE_MAX:
			t = LURE_EVERY
			_lure_out(i)
			alive += 1
		_lure_t[i] = t
	for u in _lures:
		if u.alive:
			_lure_move(u, step)
	_collapse_tick(step)
	_pour_log -= step
	if _pour_log <= 0.0:
		_pour_log = 10.0
		_lures = _lures.filter(func(q): return q.alive)
		var inland := 0
		for c: Dictionary in Game.swarm._active:
			if Swarm.balive(c) and _inland(Swarm.bpos(c)):
				inland += 1
		var ls: Array = []
		for u in _lures:
			if u.alive:
				ls.append("(%.0f, %.0f) leg %d%s" % [u.pos.x, u.pos.z, u.i, " moving" if u.vel.length() > 0.5 else ""])
		LogBatch.out("SEAWALL POUR LOG: %d BETA behind the wall; lures %s" % [inland, ", ".join(ls) if not ls.is_empty() else "none"])


var _pour_log := 0.0


## THROUGH THE HOLE, once a second (the Developer 2026-11-08): "if destroyers get through here just have them charge into the city and start trashing
## buildings": a Destroyer-class past the wall goes for a lure of its own, running on ahead of it street to street (EvacPressure's raze levels what
## it runs through). "destroyers getting stuck trying to pass through, have old corpses get trampled and fade into the ground at the breach": the
## dead in the gap sink away; a Destroyer-class wedged in its hole comes free after WEDGE_S.
const DD_CHARGE_MAX := 26  # (8 till the Developer's playtest 2026-11-09: "desroyers went through breach, looped around then got stuck on wall, they should charge through the town and wreck shit": the rest had nothing to run at but the back of the wall)
const A10_MOB_R := 320.0  # m: BETA this near an A-10 go for it, one in four of them
const A10_MOB_DD_R := 600.0  # (a Destroyer-class: always)
const DD_LURE_V := 30.0
const DD_LURE_LEAD := 150.0
const WEDGE_S := 25.0
const TRAMPLE_R := 80.0
var _city_t := 0.0
var _wedged: Array = []  # [creature, s left]


func _city_tick(dt: float) -> void:
	_city_t -= dt
	if _city_t > 0.0 or Game.swarm == null or not Net.is_host():
		return
	_city_t = 1.0
	for w in _wedged.duplicate():
		w[1] = float(w[1]) - 1.0
		if not Swarm.balive(w[0]) or float(w[1]) <= 0.0:
			Swarm.set_binert((w[0] as Dictionary), false)
			(w[0] as Dictionary).erase("wedged")
			_wedged.erase(w)
	for i in seg_broken.size():
		if seg_broken[i] != 0:
			Game.swarm.trample_near(Vector2(seg_mid[i].x, seg_mid[i].z), TRAMPLE_R, 14)
	if not pour_on or pour_pts.is_empty() or Game.allies == null:
		return
	var n := 0
	for u in _lures:
		n += 1 if u.alive and u.dd else 0
	for c: Dictionary in Scan.awake_of(Game.swarm, Scan.M_DESTROYER):  # (THE BETA STORE stage 3: the living Destroyer-class picked out natively)
		if n >= DD_CHARGE_MAX:
			break  # (see DD_CHARGE_MAX)
		if String(Swarm.bkind(c)) != "destroyer" or not Swarm.balive(c) or Swarm.binert(c):
			continue
		var was = c.get("dgo")
		if was != null and was.alive or Game.swarm.yielded(int(c["id"])):
			continue
		if not _inland(Swarm.bpos(c)):
			continue
		var pts := pour_pts.duplicate()
		pts.shuffle()
		var u := Lure.new()
		u.dd = true
		u.v = DD_LURE_V
		u.lead = DD_LURE_LEAD
		u.pos = Swarm.bpos(c) + (Vector3(pts[0].x, 0.0, pts[0].z) - Vector3(Swarm.bpos(c).x, 0.0, Swarm.bpos(c).z)).normalized() * 30.0
		u.pos.y = Terrain.height(u.pos.x, u.pos.z)
		u.sim_pos = u.pos
		for q in pts.slice(0, mini(3, pts.size())):
			u.path.append(Vector2(q.x, q.z))
		u.life = LURE_LIFE
		Game.allies.register(u)
		_lures.append(u)
		c["dgo"] = u
		Game.swarm.story_prey(c, u)
		n += 1


## THE FLEET ON THE BETA (the Developer 2026-11-08: "ship artillery doesnt actually seem to fire at stuff just randomly hits empt beach"): every
## FLEET_AIM_S s the battleships' points are laid on the biggest masses on the beach, led by how they're moving, kept off the wall and whoever's on it.
const FLEET_AIM_S := 8.0
const FLEET_AIM_N := 6
const FLEET_TOF := 18.0  # s a shell's up, about
const FLEET_WALL_CLEAR := 180.0  # m: never nearer the wall than this
var _fleet_aim_t := 0.0
var _fleet_was := {}  # blob index -> where it was last time


func _fleet_aim_tick(dt: float) -> void:
	_fleet_aim_t -= dt
	if _fleet_aim_t > 0.0 or Game.swarm == null:
		return
	_fleet_aim_t = FLEET_AIM_S
	var picks: Array = []
	var seen := {}
	for bi in Game.swarm.blobs.size():
		var b: Dictionary = Game.swarm.blobs[bi]
		if b.get("asleep", false):
			continue
		var p: Vector3 = b["pos"]
		if bool(_land_side(Vector2(p.x, p.z))):
			continue
		var n := Scan.mass_n(Game.swarm, b)  # (THE BETA STORE stage 3: the native head count)
		var was = _fleet_was.get(bi)
		seen[bi] = p
		if n < 12:
			continue
		var v := (p - (was as Vector3)) / FLEET_AIM_S if was != null else Vector3.ZERO
		if v.length() > 40.0:
			v = Vector3.ZERO  # (put down somewhere new, not moving)
		var at := p + v * FLEET_TOF
		if _near_wall(at, FLEET_WALL_CLEAR):
			at = p
		if _near_wall(at, FLEET_WALL_CLEAR):
			var si := _nearest_seg(Vector2(at.x, at.z))
			if si < 0:
				continue
			var a2 := Vector2(seg_mid[si].x, seg_mid[si].z) + seg_n[si] * (_hw + FLEET_WALL_CLEAR)
			at = Vector3(a2.x, 0.0, a2.y)
		picks.append([n, [at.x, at.z]])
	_fleet_was = seen
	if picks.is_empty():
		return
	picks.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	# The biggest masses with none of ours on them first (the Developer's playtest 2026-11-28 21:54 #3, "why do the battleships stop
	# firing": with the flight down on the beach every one of the six biggest was in ZoneFleet's check-fire reach, so the guns sat
	# silent while masses further along the beach went unshelled); the rest after, in case there's nothing else.
	var zf = ZoneFleet.current
	if zf != null and is_instance_valid(zf):
		var clear: Array = []
		var held: Array = []
		for q in picks:
			var qa: Array = q[1]
			var qp := Vector3(float(qa[0]), Terrain.height(float(qa[0]), float(qa[1])), float(qa[1]))
			(held if zf._danger(qp) else clear).append(q)
		picks = clear + held
	var pts: Array = []
	for q in picks.slice(0, FLEET_AIM_N):
		pts.append(q[1])
	ZoneFleet.aim_quiet(pts)


func _land_side(p2: Vector2) -> bool:
	var si := _nearest_seg(p2)
	return si >= 0 and (p2 - seg_a[si]).dot(seg_n[si]) < 0.0


func _nearest_seg(p2: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in seg_mid.size():
		var d := p2.distance_squared_to(Vector2(seg_mid[i].x, seg_mid[i].z))
		if d < bd:
			bd = d
			best = i
	return best


## The nearest open hole to p2 (a segment's index), -1 none.
func _hole_for(p2: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in seg_broken.size():
		if seg_broken[i] != 0:
			var d := p2.distance_squared_to((seg_a[i] + seg_b[i]) * 0.5)
			if d < bd:
				bd = d
				best = i
	return best


## Behind the wall (on its land side)?
func _inland(p: Vector3) -> bool:
	var cell = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)))
	if cell == null:
		return Vector2(p.x, p.z).distance_to(Vector2(0.0, -55.0)) < 8700.0  # (off the wall's cells: inside its arc, ~a circle about (0, -55) of 8745 m)
	var p2 := Vector2(p.x, p.z)
	var si := -1
	var bd := INF
	for seg in cell:
		var a: Vector2 = seg[0]
		var ab: Vector2 = seg[1] - a
		var t := clampf((p2 - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p2.distance_squared_to(a + ab * t)
		if d < bd:
			bd = d
			si = int(seg[2])
	return (p2 - seg_a[si]).dot(seg_n[si]) < -_hw


func _lure_out(i: int) -> void:
	var n := seg_n[i]
	var gap := Vector2(seg_mid[i].x, seg_mid[i].z)
	var inl := gap - n * (_hw + LURE_IN)
	var near := pour_pts.duplicate()
	near.sort_custom(func(a, b): return Vector2(a.x, a.z).distance_to(inl) < Vector2(b.x, b.z).distance_to(inl))
	var to: Vector3 = near[_lure_k % mini(3, near.size())]
	_lure_k += 1
	var u := Lure.new()
	u.v = POUR_LURE_V
	u.path = [gap - n * (_hw + 10.0), inl, Vector2(to.x, to.z)]
	if seg_broken[i] != 0:
		_hole_lure[i] = u
	var st: Vector2 = gap if seg_broken[i] != 0 else u.path[0]  # (a standing segment, the climbers': out from its land-side foot)
	u.pos = Vector3(st.x, Terrain.height(st.x, st.y), st.y)
	u.sim_pos = u.pos
	u.life = LURE_LIFE
	Game.allies.register(u)
	_lures.append(u)
	LogBatch.out("SEAWALL POUR: a lure out of the hole at segment %d, on to (%.0f, %.0f)" % [i, to.x, to.z])


func _lure_move(u: Lure, step: float) -> void:
	u.life -= step
	if u.life <= 0.0:
		u.alive = false
		return
	if u.i >= u.path.size():
		u.vel = Vector3.ZERO
		u.hold -= step
		if u.hold <= 0.0:
			u.alive = false
			LogBatch.out("SEAWALL POUR: a lure done at (%.0f, %.0f): they hunt the city" % [u.pos.x, u.pos.z])
		return
	var c: Dictionary = Scan.nearest(Game.swarm, u.pos, LURE_WAIT)
	if c.is_empty() or Vector2(Swarm.bpos(c).x - u.pos.x, Swarm.bpos(c).z - u.pos.z).length() > u.lead:
		u.vel = Vector3.ZERO
		u.idle += step
		if u.idle > LURE_IDLE_S:
			u.alive = false
		return
	u.idle = 0.0
	var p2 := Vector2(u.pos.x, u.pos.z)
	var to: Vector2 = u.path[u.i]
	var d := p2.distance_to(to)
	var mv := minf(u.v * step, d)
	var nx := p2 + (to - p2).normalized() * mv if d > 0.01 else to
	u.vel = Vector3(nx.x - p2.x, 0.0, nx.y - p2.y) / maxf(step, 0.01)
	u.pos = Vector3(nx.x, Terrain.height(nx.x, nx.y), nx.y)
	u.sim_pos = u.pos
	if d - mv < 2.0:
		u.i += 1
		if u.i >= u.path.size():
			# (the Developer's playtest 2026-11-09: "whats grapplers doing here?": at the end of a lure's road they stood in a field: on through the streets while it lasts)
			if u.life > 40.0 and pour_on and not pour_pts.is_empty():
				var q: Vector3 = pour_pts[randi() % pour_pts.size()]
				u.path.append(Vector2(q.x + randf_range(-350.0, 350.0), q.z + randf_range(-350.0, 350.0)))
			else:
				u.hold = LURE_HOLD


## THE BREACH FORCED (the story's "breach_force", THE SEAWALL's safety net: the surge has had its time and the wall still
## stands): the standing segment within r of `near` with the least left is breached now.
## `apart` > 0 (THE SPREADING BREACHES): only a segment at least that far from every hole already open.
const MORE_APART := 250.0
func force_breach(near: Vector3, r := 2500.0, apart := 0.0) -> int:
	var best := -1
	var low := INF
	var bd := INF
	for i in seg_mid.size():
		var d := Vector2(seg_mid[i].x - near.x, seg_mid[i].z - near.z).length()
		if seg_broken[i] != 0 or d >= r or not in_band(i):
			continue
		if apart > 0.0 and breach_near(seg_mid[i], apart):
			continue
		# (the least left; a tie (within 1 HP: none hurt yet) to the nearest. It went to the first in the list: a hole 2.4 km
		# off down the wall from the fight, the pour waiting on BETA that were all at the front: 2026-11-05 audit)
		if seg_hp[i] < low - 1.0 or (absf(seg_hp[i] - low) <= 1.0 and d < bd):
			low = seg_hp[i]
			bd = d
			best = i
	if best < 0:
		return -1
	breakable = true
	_tremor(seg_mid[best], 1.0)
	hurt(best, seg_hp[best] + 1.0)
	LogBatch.out("SEAWALL: the breach forced at segment %d (it had %.0f HP)" % [best, low])
	return best


## BETA at the wall (the breach's wait, StorySortie._breach_wait): the living broken off within AT_WALL_R m of the stretch that can go.
const AT_WALL_R := 120.0
func at_wall() -> int:
	var n := 0
	for c: Dictionary in Game.swarm._active if Game.swarm != null else []:
		if not Swarm.balive(c):
			continue
		var p2 := Vector2(Swarm.bpos(c).x, Swarm.bpos(c).z)
		var i := _seg_near(p2)
		if i >= 0 and in_band(i) and absf((p2 - seg_a[i]).dot(seg_n[i])) < AT_WALL_R:
			n += 1
	return n


## How many segments are breached.
## THE WALL FAILING (the evacuation's early order, StorySortie "evac_when"): the standing segments in the fight's band under
## k of their HP. Every machine (the clients get each segment's HP in "wall" fx, every 1/NET_STEPS of it).
func failing(k: float) -> int:
	var n := 0
	for i in seg_hp.size():
		if in_band(i) and seg_broken[i] == 0 and seg_hp[i] < seg_max * k:
			n += 1
	return n


func breaches() -> int:
	var n := 0
	for b in seg_broken:
		n += b
	return n


## The whole wall's share of HP left, 0..1.
func integrity() -> float:
	var t := 0.0
	for h in seg_hp:
		t += h
	return t / maxf(seg_max * seg_hp.size(), 1.0)


## The casemates' flat grey (once a mesh): the wall's GPT concrete, 12 m a tile, its colours kept.
func _case_concrete(mesh: Mesh) -> void:
	if mesh.has_meta("sw_mats"):
		return
	mesh.set_meta("sw_mats", true)
	for si in mesh.get_surface_count():
		var mat := mesh.surface_get_material(si)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture == null:
			var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			m.albedo_texture = load(WALL_TOP)
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE / 12.0
			(mesh as ArrayMesh).surface_set_material(si, m)


func _casemates(props: Node3D) -> void:
	var dfn = Terrain.zone_data.get("defences", {})
	if not dfn is Dictionary:
		return
	var sc: Node = (load(CASEMATE) as PackedScene).instantiate()
	var parts: Array = []
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		parts.append([(n as MeshInstance3D).mesh, (n as Node3D).transform])
	sc.free()
	var xf: Array = []
	for q in dfn.get("positions", []):
		var k := float(CASE_K.get(String(q.get("prefab", "")), 0.0))
		if k <= 0.0:
			continue
		var at := Vector2(float(q["at"][0]), float(q["at"][1]))
		var yaw := -deg_to_rad(float(q.get("facing", 0.0)))
		var o := Vector3(at.x, Terrain.height(at.x, at.y), at.y)
		xf.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), o))
		_case_pos.append(o)
		_case_alive.append(1)
		var e := 15.0 * k
		props.solids.append(AABB(Vector3(at.x - e, o.y - 2.0, at.y - e), Vector3(e * 2.0, 11.0 * k, e * 2.0)))
	for pt in parts:
		_case_concrete(pt[0] as Mesh)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pt[0]
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, (xf[i] as Transform3D) * (pt[1] as Transform3D))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
	_case_mm = []
	for mi in get_children():
		if mi is MultiMeshInstance3D and (mi as MultiMeshInstance3D).multimesh.instance_count == xf.size() and xf.size() != seg_xf.size():
			_case_mm.append((mi as MultiMeshInstance3D).multimesh)
	_case_xf = xf
	LogBatch.out("SEAWALL: %d casemates" % xf.size())


func _append_line(f: Dictionary) -> void:
	var pts: Array = f["pts"]
	var sea := Vector2(float(f["sea"][0]), float(f["sea"][1]))
	var y0 := float(f["top"]) - 66.0
	for i in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
		var n := ceili(a.distance_to(b) / L)
		for k in n:
			var p := a.lerp(b, float(k) / n)
			var q := a.lerp(b, float(k + 1) / n)
			var d := Vector3(q.x - p.x, 0.0, q.y - p.y)
			var o := Vector3(p.x, y0, p.y)
			var z := d.normalized().cross(Vector3.UP)
			if Vector2(z.x, z.z).dot(sea - p) > 0.0:  # (the sea must be on -z: run the piece the other way)
				d = -d
				o = Vector3(q.x, y0, q.y)
				z = -z
			var si := seg_xf.size()
			seg_xf.append(Transform3D(Basis(d.normalized() * (d.length() / L), Vector3.UP, z), o))
			seg_n.append(-Vector2(z.x, z.z).normalized())  # (-z: the sea side)
			seg_a.append(p)
			seg_b.append(q)
			var m := (p + q) * 0.5
			seg_mid.append(Vector3(m.x, _top, m.y))
			seg_hp.append(seg_max)
			seg_broken.append(0)
			var bb := Rect2(p, Vector2.ZERO).expand(q).grow(_hw + 12.0)  # (+ a body's radius: collide())
			for gz in range(floori(bb.position.y / CELL), floori(bb.end.y / CELL) + 1):
				for gx in range(floori(bb.position.x / CELL), floori(bb.end.x / CELL) + 1):
					var gk := Vector2i(gx, gz)
					if not _grid.has(gk):
						_grid[gk] = []
					_grid[gk].append([p, q, si])


func _build(lines: Array) -> void:
	var mesh := _mesh_of(load(SECTION))
	var mesh_b := _mesh_of(load(BREACH))
	if mesh == null or mesh_b == null:
		push_error("SeawallSite: no mesh in the wall kit")
		return
	var f: Dictionary = lines[0]
	_top = float(f["top"])
	_hw = float(f.get("hw", 20.0)) - 0.5
	seg_max = float(f.get("hp", 1000.0))
	# All lines use the same kit. Ramp distances are local to each line.
	var starts: Array[float] = []
	var total := 0.0
	for line in lines:
		starts.append(total)
		var begin := seg_a.size()
		_append_line(line)
		for k in range(begin, seg_a.size()):
			total += seg_a[k].distance_to(seg_b[k])
	starts.append(total)
	var access: Array = []
	for i in lines.size():
		for ramp in lines[i].get("ramps", []):
			var at := lerpf(starts[i], starts[i + 1], float(ramp[0]))
			access.append([at / total, ramp[1]])
	for k in seg_a.size():
		for q in [seg_a[k], seg_b[k], (seg_a[k] + seg_b[k]) * 0.5]:
			var r := (q as Vector2).distance_to(ARC_C)
			_arc_lo = minf(_arc_lo, r)
			_arc_hi = maxf(_arc_hi, r)
	_mm = _multi(mesh, true)
	_mm_b = _multi(mesh_b, false)
	for ch in get_children():
		if ch is MultiMeshInstance3D and (ch as MultiMeshInstance3D).multimesh == _mm_b:
			# (THE RUBBLE, the Developer 2026-11-08: "have a bigger wall opening, the entire block, also its not textured when broken": the breach
			# piece flattened to a heap in the gap (RUBBLE_K of its height), the wall's own concrete on it, mapped from the world)
			var rm := StandardMaterial3D.new()
			rm.albedo_texture = load(RUBBLE_TEX)  # (GPT's fractured concrete, the Developer 2026-11-08: "texture the rubble")
			rm.albedo_color = Color(0.92, 0.92, 0.9)
			rm.uv1_triplanar = true
			rm.uv1_world_triplanar = true
			rm.uv1_scale = Vector3.ONE / 9.0
			rm.roughness = 0.95
			(ch as MultiMeshInstance3D).material_override = rm
			_rubble_mat = rm
	for i in seg_xf.size():
		_mm.set_instance_transform(i, seg_xf[i])
		_mm.set_instance_color(i, Color.WHITE)
		_mm_b.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), seg_xf[i].origin))
	_mm_b.visible_instance_count = -1 if _all_hidden else 0
	_mitres()
	_ramps_build({"ramps": access} if lines.size() > 1 else f)
	_guns_build()
	LogBatch.out("SEAWALL: %d wall segments, %.0f HP each, %d guns" % [seg_xf.size(), seg_max, gun_pos.size()])
	if "--wall-damage-test" in OS.get_cmdline_user_args():
		# (tests: by the middle of the wall, one segment cracked, one crumbling, one breached)
		var mid := seg_xf.size() / 2
		for t in [[mid - 1, 0.35], [mid + 1, 0.75], [mid + 3, 1.0]]:
			damage(seg_mid[int(t[0])], seg_max * float(t[1]))


# --- THE RAMPS -------------------------------------------------------------------------------------------------------------
## THE RAMPS UP THE WALL (the Developer 2026-11-21: "on the walls, they need access ramps (flat to the wall), shallow enough for
## things to drive up"): the wall feature's "ramps": [[at, dir], ...], each a concrete roadway RAMP_W m wide laid flat against
## the wall's land face, from the ground at `at` (a share of the wall's length along its points) up to the walkway at
## RAMP_GRADE (1 in 10: a loaded lorry's, a tank's, an easy walk for a TSF), rising the way `dir` says (+1: on along the
## points). Its top level with the walkway beside it: off the ramp's end onto the walkway. A deck (top_at: a body on it stands
## on it) and a solid (collide: a body at its side, below its surface, is pushed out); a curb along its outer edge.
const RAMP_W := 24.0
const RAMP_GRADE := 0.1
const RAMP_STEP := 8.0
## (the Developer 2026-11-21: "no need to give them lips, give them a square top section that marries to the wall properly though,
## texture to match": no curb; a level square landing RAMP_W long at the top, flush with the walkway; the wall's own concrete)
const RAMP_LAND := 24.0
const RAMP_SHADER := preload("res://shaders/wall_ramp.gdshader")
var ramps: Array = []  # {"lo", "hi" (m along the wall), "s_foot", "len" (with the landing), "slope", "foot" (its height at the foot), "k0", "k1" (its segments)}
var _wall_s := PackedFloat32Array()  # each segment's start, m along the wall
var _ramp_grid := {}  # Vector2i -> [ramp index, ...]


func _ramps_build(f: Dictionary) -> void:
	var cum := 0.0
	_wall_s.clear()
	for k in seg_a.size():
		_wall_s.append(cum)
		cum += seg_a[k].distance_to(seg_b[k])
	var total := cum
	var m := ShaderMaterial.new()
	m.shader = RAMP_SHADER
	m.set_shader_parameter("face_tex", load(WALL_FACE))
	m.set_shader_parameter("top_tex", load(WALL_TOP))
	for rd in f.get("ramps", []):
		var s_foot := float(rd[0]) * total
		var dir := 1.0 if float(rd[1]) >= 0.0 else -1.0
		var fp: Array = _wall_at(s_foot)
		var mid: Vector2 = (fp[0] as Vector2) + (fp[1] as Vector2) * (_hw + 0.5 + RAMP_W * 0.5)
		var foot := Terrain.height(mid.x, mid.y)
		var sl := maxf(_top - foot, 1.0) / RAMP_GRADE
		var ln := sl + RAMP_LAND
		var lo := minf(s_foot, s_foot + dir * ln)
		var hi := maxf(s_foot, s_foot + dir * ln)
		if lo < 0.0 or hi > total:
			push_warning("SeawallSite: a ramp at %.2f runs off the wall's end" % float(rd[0]))
			continue
		var r := {"lo": lo, "hi": hi, "s_foot": s_foot, "len": ln, "slope": sl, "foot": foot, "k0": _seg_at(lo), "k1": _seg_at(hi)}
		var ri := ramps.size()
		ramps.append(r)
		var bb := Rect2()
		var first := true
		for k in range(int(r["k0"]), int(r["k1"]) + 1):
			for q in [seg_a[k], seg_b[k]]:
				var qq: Vector2 = q
				var nl := -seg_n[k]
				for o in [0.0, _hw + RAMP_W + 30.0]:
					var e: Vector2 = qq + nl * o
					if first:
						bb = Rect2(e, Vector2.ZERO)
						first = false
					else:
						bb = bb.expand(e)
		bb = bb.grow(20.0)
		for gz in range(floori(bb.position.y / CELL), floori(bb.end.y / CELL) + 1):
			for gx in range(floori(bb.position.x / CELL), floori(bb.end.x / CELL) + 1):
				var gk := Vector2i(gx, gz)
				if not _ramp_grid.has(gk):
					_ramp_grid[gk] = []
				(_ramp_grid[gk] as Array).append(ri)
		# (each its own mesh: it comes down with the wall it leans on, _ramps_fall)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_ramp_mesh(st, r)
		var mi := MeshInstance3D.new()
		mi.name = "Ramp%d" % ri
		mi.mesh = st.commit()
		mi.material_override = m
		add_child(mi)
		r["mi"] = mi
	if ramps.is_empty():
		return
	LogBatch.out("SEAWALL RAMPS: %d up the wall's land face, %s" % [ramps.size(), ", ".join(ramps.map(func(r): return "%.0f m from %.0f m up" % [float(r["len"]), float(r["foot"])]))])


## The wall's line at s m along it: [point, land-side unit normal, segment].
func _wall_at(s: float) -> Array:
	var k := _seg_at(s)
	var ln := seg_a[k].distance_to(seg_b[k])
	var t := clampf((s - _wall_s[k]) / maxf(ln, 0.001), 0.0, 1.0)
	return [seg_a[k].lerp(seg_b[k], t), -seg_n[k], k]


## As _wall_at, but at a bend (s on a segment's start, within 0.05 m) the normal is the mitre of the two segments' (scaled so an
## offset along it is that far from both lines).
func _wall_mitre(s: float) -> Array:
	var wa := _wall_at(s)
	var k := int(wa[2])
	for j in [k, k + 1]:
		if j > 0 and j < _wall_s.size() and absf(_wall_s[j] - s) < 0.05:
			var n0 := -seg_n[j - 1]
			var n1 := -seg_n[j]
			var m := (n0 + n1).normalized()
			var c := maxf(m.dot(n1), 0.3)
			return [seg_a[j], m / c, j]
	return wa


func _seg_at(s: float) -> int:
	var k := 0
	while k < _wall_s.size() - 1 and _wall_s[k + 1] <= s:
		k += 1
	return k


## THE WAY UP for a vehicle (Allies.spawn_group: one posted on the walkway, the Developer 2026-11-21 "fix the ramps"): from
## `from` (on the ground) to `to` (on the walkway) by the ramp that makes the shortest trip: in line with its foot, up its
## middle, across onto the walkway while still on it (never off its high end: a 60 m drop), then along the walkway's middle to
## beside `to`. The points between (not `from` or `to`); none with no ramps or `to` not on the wall.
func ramp_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if ramps.is_empty() or seg_a.is_empty():
		return out
	var tf := _line_frame(Vector2(to.x, to.z))
	if absf(float(tf[1])) > _hw:
		return out
	var mid := _hw + 0.5 + RAMP_W * 0.5
	var best := -1
	var bc := INF
	for ri in ramps.size():
		var r: Dictionary = ramps[ri]
		if r.get("gone", false):
			continue
		var dir := signf(float(r["hi"]) + float(r["lo"]) - 2.0 * float(r["s_foot"]))
		var s_top := float(r["s_foot"]) + dir * float(r["len"])
		var foot := _route_pt(float(r["s_foot"]), mid)
		var c := Vector2(from.x, from.z).distance_to(Vector2(foot.x, foot.z)) + float(r["len"]) + absf(s_top - float(tf[0]))
		if c < bc:
			bc = c
			best = ri
	if best < 0:
		return out  # (every ramp down with the wall)
	var r: Dictionary = ramps[best]
	var dir := signf(float(r["hi"]) + float(r["lo"]) - 2.0 * float(r["s_foot"]))
	var s_foot := float(r["s_foot"])
	var ln := float(r["len"])
	var s_top := s_foot + dir * ln
	out.append(_route_pt(s_foot - dir * 60.0, mid + 50.0))  # (out on the ground, in line with the foot)
	out.append(_route_pt(s_foot - dir * 20.0, mid))
	var k := 1
	while k * 60.0 < ln - 40.0:
		out.append(_route_pt(s_foot + dir * k * 60.0, mid))
		k += 1
	out.append(_route_pt(s_top - dir * 30.0, mid))
	out.append(_route_pt(s_top - dir * 8.0, _hw - 10.0))  # (across onto the walkway while the ramp's still beside it)
	var s_to := float(tf[0])
	var n := maxi(1, ceili(absf(s_to - (s_top - dir * 8.0)) / 150.0))
	for i in range(1, n):
		out.append(_route_pt(lerpf(s_top - dir * 8.0, s_to, float(i) / n), -5.0))
	out.append(_route_pt(s_to, -5.0))
	return out


## The point s m along the wall, o m out from its line on the land side (minus: the sea side), on whatever's there.
func _route_pt(s: float, o: float) -> Vector3:
	var wa: Array = _wall_at(clampf(s, 0.0, _wall_s[_wall_s.size() - 1] + seg_a[seg_a.size() - 1].distance_to(seg_b[seg_b.size() - 1])))
	var p: Vector2 = (wa[0] as Vector2) + (wa[1] as Vector2) * o
	return Vector3(p.x, maxf(Terrain.height(p.x, p.y), top_at(p.x, p.y)), p.y)


## p's [s along the wall, o out from its line on the land side], by the nearest segment.
func _line_frame(p: Vector2) -> Array:
	var best := INF
	var out := [0.0, INF]
	for k in seg_a.size():
		var a := seg_a[k]
		var ab := seg_b[k] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var q := a + ab * t
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			out = [_wall_s[k] + t * ab.length(), (p - q).dot(-seg_n[k])]
	return out


## A ramp's surface at s m along the wall.
func _ramp_y(r: Dictionary, s: float) -> float:
	var u := clampf(absf(s - float(r["s_foot"])) / float(r["slope"]), 0.0, 1.0)  # (past the slope: the landing, level with the walkway)
	return lerpf(float(r["foot"]), _top, u)


## p's place by ramp r: [s along the wall, o out from the wall's line on the land side], or [] off its segments.
func _ramp_frame(r: Dictionary, p: Vector2) -> Array:
	var best := INF
	var out := []
	for k in range(int(r["k0"]), int(r["k1"]) + 1):
		var a := seg_a[k]
		var ab := seg_b[k] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var q := a + ab * t
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			out = [_wall_s[k] + t * ab.length(), (p - q).dot(-seg_n[k])]
	return out


## The ramps' surface at (x, z), or -INF off them.
func ramp_h(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for ri in _ramp_grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var r: Dictionary = ramps[ri]
		if r.get("gone", false):
			continue
		var fr := _ramp_frame(r, p)
		if fr.is_empty():
			continue
		var o: float = fr[1]
		var sv: float = fr[0]
		if o > _hw - 1.0 and o < _hw + 0.5 + RAMP_W and sv >= float(r["lo"]) and sv <= float(r["hi"]):
			return _ramp_y(r, sv)
	return -INF


## A body (feet at p) at a ramp's side, below its surface: pushed straight out from the wall past its outer edge.
func _ramp_push(p: Vector3, radius: float) -> Vector3:
	var p2 := Vector2(p.x, p.z)
	for ri in _ramp_grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var r: Dictionary = ramps[ri]
		if r.get("gone", false):
			continue
		var fr := _ramp_frame(r, p2)
		if fr.is_empty():
			continue
		var o: float = fr[1]
		var sv: float = fr[0]
		var edge := _hw + 0.5 + RAMP_W
		if o <= _hw or o >= edge + radius or sv < float(r["lo"]) or sv > float(r["hi"]):
			continue
		if p.y >= _ramp_y(r, sv) - WALL_STEP:
			continue
		var k := _seg_at(sv)
		var nl := -seg_n[k]
		var push := edge + radius - o
		return Vector3(nl.x * push, 0.0, nl.y * push)
	return Vector3.ZERO


## Ramp r's concrete: its deck (the slope, then the square landing level with the walkway, butted against the wall's face), the
## outer face down into the ground, and the end faces. UV: the deck m along the wall / out from it, the faces m along / height (the
## wall's own tiling, shaders/wall_ramp.gdshader); COLOR.r 1 on the deck.
func _ramp_mesh(st: SurfaceTool, r: Dictionary) -> void:
	var s_foot := float(r["s_foot"])
	var dir := signf(float(r["hi"]) + float(r["lo"]) - 2.0 * s_foot)
	var sl := float(r["slope"])
	var ds := []
	var n := maxi(2, ceili(sl / RAMP_STEP))
	for i in n + 1:
		ds.append(sl * float(i) / n)
	ds.append(float(r["len"]))
	# (THE BENDS, the Developer's playtest 2026-11-21: "seam on the ramp and missing edge mesh": where the wall's line turns under a
	# ramp, the rows either side were set out square to two different segments, the deck and its face jumping apart there. A row
	# at every bend, set out along the mitre (_wall_mitre), so both sides meet it.)
	for k in range(int(r["k0"]) + 1, int(r["k1"]) + 1):
		var d := (_wall_s[k] - s_foot) * dir
		if d > 0.05 and d < float(r["len"]) - 0.05:
			ds.append(d)
	ds.sort()
	var o_in := _hw + 0.5  # (the wall's land face)
	var o_out := _hw + 0.5 + RAMP_W
	var prev := {}
	for i in ds.size():
		var sv := s_foot + dir * float(ds[i])
		var wa: Array = _wall_mitre(sv)
		var c: Vector2 = wa[0]
		var nl: Vector2 = wa[1]  # (at a bend the mitre, longer than a unit: the offsets land on both segments' lines)
		var y := _ramp_y(r, sv) + 0.03  # (a hair over the walkway: no flicker where they meet)
		var a := c + nl * (o_in - 0.05)
		var e := c + nl * o_out
		var g := minf(Terrain.height(e.x, e.y) - 3.0, y - 1.0)
		var row := {"a": Vector3(a.x, y, a.y), "e": Vector3(e.x, y, e.y), "g": Vector3(e.x, g, e.y), "s": sv, "nl": nl}
		if not prev.is_empty():
			# (the deck)
			_quad(st, [prev["a"], row["a"], row["e"], prev["e"]], Vector3.UP,
				[Vector2(prev["s"], o_in), Vector2(sv, o_in), Vector2(sv, o_out), Vector2(prev["s"], o_out)], true)
			# (the outer face)
			var fn := Vector3(nl.x, 0.0, nl.y)
			_quad(st, [prev["e"], row["e"], row["g"], prev["g"]], fn,
				[Vector2(prev["s"], prev["e"].y), Vector2(sv, row["e"].y), Vector2(sv, row["g"].y), Vector2(prev["s"], prev["g"].y)], false)
		if i == 0 or i == ds.size() - 1:
			# (the end: at the top a square face down to the ground; at the foot hardly anything)
			var ga := minf(Terrain.height(a.x, a.y) - 3.0, y - 1.0)
			# (its outward normal from the ramp's own run, away from the next row in: the Developer's playtest 2026-11-28 #15, "missing
			# ramp wall texture/mesh": worked out from the wall's normal its sign came out inward, the end culled from outside)
			var j := 1 if i == 0 else i - 1
			var cj: Vector2 = (_wall_mitre(s_foot + dir * float(ds[j])) as Array)[0]
			var away := (c - cj).normalized()
			var en := Vector3(away.x, 0.0, away.y)
			var ag := Vector3(a.x, ga, a.y)
			_quad(st, [row["a"], row["e"], row["g"], ag], en,
				[Vector2(sv + o_in, y), Vector2(sv + o_out, y), Vector2(sv + o_out, row["g"].y), Vector2(sv + o_in, ga)], false)
		prev = row


## A quad facing n (its winding put right for that), its UVs in metres (the shader tiles them), COLOR.r 1 on the deck.
func _quad(st: SurfaceTool, q: Array, n: Vector3, uv: Array, deck: bool) -> void:
	var p0: Vector3 = q[0]
	var p1: Vector3 = q[1]
	var p2: Vector3 = q[2]
	var order := [0, 1, 2, 0, 2, 3]
	if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:  # (Godot's front faces wind clockwise)
		order = [0, 2, 1, 0, 3, 2]
	var col := Color(1, 1, 1) if deck else Color(0, 0, 0)
	for j in order:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uv[j])
		st.add_vertex(q[j])


func _guns_build() -> void:
	var sc: Node = (load(TURRET) as PackedScene).instantiate()
	var parts: Array = []  # [mesh, its local transform, the barrel (it elevates)]
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (n as MeshInstance3D).mesh
		# (the model's one mesh: the housing and the barrel ("turret_barrel") as its surfaces, split so the barrel elevates on its own)
		for si in m.get_surface_count():
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(m.surface_get_primitive_type(si), m.surface_get_arrays(si))
			var mat := m.surface_get_material(si)
			am.surface_set_material(0, mat)
			parts.append([am, (n as Node3D).transform, mat != null and mat.resource_name == "turret_barrel"])
	sc.free()
	var posts: Array = []  # [segment, its place (world, on the walkway), the yaw that faces the sea]
	for i in seg_xf.size():
		var b := seg_xf[i].basis
		var along := b.x.length()
		for gi in 2:
			var slot := (i * 2 + gi) % POST_EVERY
			var gx := 25.0 + 50.0 * gi
			if slot == POST_SLOT:
				var po := seg_xf[i] * Vector3(gx, 66.0, -(_hw + 0.5) + POST_IN)
				var sea := -b.z.normalized()
				posts.append([i, Vector3(po.x, _top, po.z), atan2(-sea.x, -sea.z)])
			if slot != 1:
				continue
			# (the segment's own frame: x along it (stretched to fit), -z the sea; the turret unstretched, its barrel to the sea)
			var o := seg_xf[i] * Vector3(gx, 66.0, -(_hw + 0.5) + 9.0)
			# (the model's barrel is its +z: turned half round so it points out to sea, -z; the Developer 2026-11-05: "the wall
			# guns face the wrong way")
			var xf := Transform3D(Basis(-b.x / along, Vector3.UP, -b.z.normalized()), Vector3(o.x, _top, o.z))
			_gun_xf.append(xf)
			_gun_c.append(xf * GUN_PIVOT)
			gun_pos.append(Vector3(o.x, _top + 4.0, o.z))
			gun_alive.append(1)
			_gun_lay.append_array([0.0, 0.0])
			_gun_want.append_array([0.0, 0.0])
			_gun_due.append(Vector3.INF)
			_gun_due_t.append(0.0)
			_gun_seg.append(i)
			if not _seg_guns.has(i):
				_seg_guns[i] = []
			(_seg_guns[i] as Array).append(gun_alive.size() - 1)
			_gun_t.append(randf_range(0.0, GUN_EVERY.y))
	_ngun = gun_pos.size()
	for j in posts.size():
		# (the vehicles' posts after the guns: gun_pos / gun_alive / _seg_guns, so both wall passes send Tank-class at them as at a gun; alive
		# once the vehicle's there, _posts_tick)
		var si: int = posts[j][0]
		gun_pos.append(posts[j][1] + Vector3(0.0, 1.5, 0.0))
		gun_alive.append(0)
		if not _seg_guns.has(si):
			_seg_guns[si] = []
		(_seg_guns[si] as Array).append(gun_pos.size() - 1)
		_post_seg.append(si)
		_post_yaw.append(posts[j][2])
		_post_type.append(POST_TYPES[j % POST_TYPES.size()])
	for pt in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pt[0]
		mm.instance_count = _gun_xf.size()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)
		_gun_parts.append([mm, pt[1], pt[2]])
	for k in _gun_xf.size():
		_gun_draw(k, _gun_xf[k])
	if ResourceLoader.exists(TURRET_WRECK):
		var ws: Node = (load(TURRET_WRECK) as PackedScene).instantiate()
		for wn in ws.find_children("*", "MeshInstance3D", true, false):
			var wm := MultiMesh.new()
			wm.transform_format = MultiMesh.TRANSFORM_3D
			wm.mesh = (wn as MeshInstance3D).mesh
			wm.instance_count = _gun_xf.size()
			for k in _gun_xf.size():
				wm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), gun_pos[k]))
			wm.visible_instance_count = -1 if _all_hidden else 0
			var wi := MultiMeshInstance3D.new()
			wi.multimesh = wm
			add_child(wi)
			_wreck_parts.append([wm, (wn as Node3D).transform])
		ws.free()


## A wall gun wrecked: gone, a burst of fire and dust where it stood.
func gun_wreck(k: int) -> void:
	if k < 0 or k >= _ngun or gun_alive[k] == 0:
		return
	gun_alive[k] = 0
	for pp in _gun_parts:
		(pp[0] as MultiMesh).set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), gun_pos[k]))
	var slot := _broken_at(_wreck_slot, k, _wreck_parts.map(func(pp): return pp[0]))
	for pp in _wreck_parts:
		(pp[0] as MultiMesh).set_instance_transform(slot, (_gun_xf[k] as Transform3D) * (pp[1] as Transform3D))
	if Game.gore != null:
		Game.gore.burst(gun_pos[k], 3.0, Color(1.0, 0.55, 0.2), 10, false)
		Game.gore.dust(gun_pos[k], 5.0)
	_lines("gun", ["st_sw_wall_tank"])


## (the Developer's playtest 2026-11-09: "turret hovering when wall destroyed": the wreck stayed up where the walkway had been, those already wrecked
## before the segment went too) Down on the heap of its segment, tipped over.
func _wreck_drop(k: int) -> void:
	var xf: Transform3D = _gun_xf[k]
	var g := Terrain.height(xf.origin.x, xf.origin.z)
	xf.origin.y = g + (xf.origin.y - g) * RUBBLE_K * 0.7
	xf.basis = xf.basis * Basis.from_euler(Vector3(0.28 * sin(float(k) * 1.7), 0.0, 0.34 * cos(float(k) * 2.3)))
	var slot := _broken_at(_wreck_slot, k, _wreck_parts.map(func(pp): return pp[0]))
	for pp in _wreck_parts:
		(pp[0] as MultiMesh).set_instance_transform(slot, xf * (pp[1] as Transform3D))


## The instance broken piece k (a segment, a gun) has in these MultiMeshes: the next one, drawn from now on, the first time it's asked for.
func _broken_at(slots: Dictionary, k: int, mms: Array) -> int:
	if _all_hidden:
		return k
	if not slots.has(k):
		slots[k] = slots.size()
		for mm: MultiMesh in mms:
			mm.visible_instance_count = slots.size()
	return slots[k]


## The guns' fire (the host's: the shells' damage; the tracer, the burst and the boom on every machine through Net "fx").
func _guns_tick(dt: float) -> void:
	_shell_clock += dt
	_shells_tick()
	if Game.swarm == null:
		return
	for k in _ngun:
		if gun_alive[k] == 0:
			continue
		var due: Vector3 = _gun_due[k]
		if due != Vector3.INF:
			# (laying on it: the round goes once the barrel's on it)
			_gun_due_t[k] -= dt
			if _gun_slew(k, dt) or _gun_due_t[k] <= 0.0:
				_gun_due[k] = Vector3.INF
				var from := _gun_muzzle(k)
				_gun_fx(from, due, true)
				if Net.online():
					Net.send_fx("wallgun", from, due)
			continue
		_gun_t[k] -= dt
		if _gun_t[k] > 0.0:
			continue
		_gun_t[k] = randf_range(GUN_EVERY.x, GUN_EVERY.y)
		var at := _gun_aim(k)
		if at == Vector3.INF:
			_gun_t[k] = 1.0  # (nothing in reach: look again soon)
			continue
		at += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * GUN_SCATTER * clampf(gun_pos[k].distance_to(at) / GUN_R, 0.2, 1.0)
		at.y = Terrain.height(at.x, at.z)
		_gun_lay_on(k, at)
		_gun_due[k] = at
		_gun_due_t[k] = GUN_LAY_MAX


## Where gun k aims: the nearest BETA off its mass on its sea side within GUN_R, else a point in the nearest awake mass
## on the beach in front of it; INF for none.
func _gun_aim(k: int) -> Vector3:
	var t0 := Hitch.ts()  # (--cpuprof: scan.gun_aim)
	var at := _gun_aim_at(k)
	Hitch.lap_s("scan.gun_aim", t0)
	return at


func _gun_aim_at(k: int) -> Vector3:
	var si := _gun_seg[k]
	var n := seg_n[si]
	var g := gun_pos[k]
	var best := Vector3.INF
	var bd := GUN_R * GUN_R
	# (THE BETA STORE stage 3: the walk of every awake BETA per gun, ~280 us a call and two dozen calls a second through the
	# breach, is AreaScan's nearest_arc; one on the walkway ("wtp", the record's own) picked: the GDScript walk, which skips them)
	var sw = Game.swarm
	var nat := false
	if Scan.on(sw):
		var id := Scan.nearest_arc(sw, g, GUN_R, n.x, n.y, _hw * 0.5, GUN_ARC * GUN_ARC)
		if id < 0 or not (sw.creatures[id] as Dictionary).has("wtp"):
			nat = true
			if id >= 0:
				best = Swarm.bpos(sw.creatures[id])
	if not nat:
		best = _gun_aim_beta(g, n)
	if best != Vector3.INF:
		return best
	for b in Game.swarm.blobs:
		if b.get("asleep", false) or int(b.get("n", 1)) <= 0:
			continue
		var bp: Vector3 = b["pos"]
		var dx := bp.x - g.x
		var dz := bp.z - g.z
		var d2 := dx * dx + dz * dz
		var out := dx * n.x + dz * n.y
		if d2 < bd and out > _hw and out * out > GUN_ARC * GUN_ARC * d2:
			bd = d2
			var rx := float(b.get("rx", 20.0)) * 0.6
			var rz := float(b.get("rz", 20.0)) * 0.6
			best = bp + Vector3(randf_range(-rx, rx), 0.0, randf_range(-rz, rz))
	return best


## _gun_aim's BETA, the GDScript walk (a client; one on the walkway in the way).
func _gun_aim_beta(g: Vector3, n: Vector2) -> Vector3:
	var best := Vector3.INF
	var bd := GUN_R * GUN_R
	for c in Game.swarm._active:
		if not Swarm.balive(c) or c.has("wtp"):
			continue
		var p: Vector3 = Swarm.bpos(c)
		var dx := p.x - g.x
		var dz := p.z - g.z
		var d2 := dx * dx + dz * dz
		var out := dx * n.x + dz * n.y
		if d2 < bd and out > _hw * 0.5 and out * out > GUN_ARC * GUN_ARC * d2:  # (out on its sea side, in its arc)
			bd = d2
			best = p
	return best


func _gun_muzzle(k: int) -> Vector3:
	return (_gun_xf[k] as Transform3D) * _gun_local(k, true) * GUN_MUZZLE


## Gun k's lay in the model's frame: the traverse on GUN_PIVOT, and (barrel) the elevation on GUN_TRUNNION after it.
func _gun_local(k: int, barrel: bool) -> Transform3D:
	var t := Transform3D(Basis(Vector3.UP, _gun_lay[k * 2]), GUN_PIVOT) * Transform3D(Basis.IDENTITY, -GUN_PIVOT)
	if barrel:
		t = t * Transform3D(Basis(Vector3.RIGHT, -_gun_lay[k * 2 + 1]), GUN_TRUNNION) * Transform3D(Basis.IDENTITY, -GUN_TRUNNION)
	return t


## Gun k's parts drawn on `base` (its place on the walkway; rocked while a Tank-class works at it, _maul_tick), as laid.
func _gun_draw(k: int, base: Transform3D) -> void:
	var h := base * _gun_local(k, false)
	var bl := base * _gun_local(k, true)
	for pp in _gun_parts:
		(pp[0] as MultiMesh).set_instance_transform(k, (bl if pp[2] else h) * (pp[1] as Transform3D))


## The yaw and pitch that put gun k's barrel on `at` (world), within its traverse and elevation: _gun_want.
func _gun_lay_on(k: int, at: Vector3) -> void:
	var l := (_gun_xf[k] as Transform3D).affine_inverse() * at
	var yaw := clampf(atan2(l.x - GUN_PIVOT.x, l.z - GUN_PIVOT.z), -deg_to_rad(GUN_TRAV), deg_to_rad(GUN_TRAV))
	var q := Basis(Vector3.UP, -yaw) * (l - GUN_PIVOT) + GUN_PIVOT - GUN_TRUNNION
	_gun_want[k * 2] = yaw
	_gun_want[k * 2 + 1] = clampf(atan2(q.y, maxf(q.z, 0.01)), deg_to_rad(GUN_ELEV.x), deg_to_rad(GUN_ELEV.y))


## A step of gun k's lay toward _gun_want at GUN_SLEW (drawn); true once it's there.
func _gun_slew(k: int, dt: float) -> bool:
	var st := deg_to_rad(GUN_SLEW) * dt
	var done := true
	for j in 2:
		var d := _gun_want[k * 2 + j] - _gun_lay[k * 2 + j]
		if absf(d) > st:
			done = false
		_gun_lay[k * 2 + j] += clampf(d, -st, st)
	if not _mauled.has(k):
		_gun_draw(k, _gun_xf[k])  # (_maul_tick draws one being worked at, rocking)
	return done


## A round from a wall gun: the muzzle's flash and the boom, a tracer out to `at`, its burst there when it lands (the host
## applies the damage then: `host`).
func _gun_fx(from: Vector3, at: Vector3, host := false) -> void:
	var tof := from.distance_to(at) / GUN_SHELL_V
	if _sfx == null:
		_sfx = DFx.new()
		add_child(_sfx)
	_sfx.tracer(from, at, GUN_SHELL_V, 30.0, Color(1.0, 0.75, 0.4, 1.0))
	_shells.append([_shell_clock + tof, at, (at - from).normalized(), host])
	# (the Developer's playtest 2026-11-06, #5: "cannons bleed when they shoot, also have no sound effects, give them punchy
	# bang sounds": the muzzle was Gore.burst, gibs and blood; "def_heavy" isn't a Sfx sound, so it played nothing)
	_sfx.flash(from, 3.0, 9.0, 0.14, Color(1.0, 0.8, 0.45, 1.0))
	_sfx.smoke(from, 2.5, 10.0, 2.2, Color(0.6, 0.58, 0.55, 0.45))
	if Game.gun_audio != null:
		Game.gun_audio.play_emplacement("ally_cannon", GUN_BANG_DB, from, GUN_BANG_FALLOFF)


## The rounds landing: dust and the burst; the host's hurt the BETA there (off their mass, and in it).
func _shells_tick() -> void:
	var i := 0
	while i < _shells.size():
		var sh: Array = _shells[i]
		if float(sh[0]) > _shell_clock:
			i += 1
			continue
		_shells.remove_at(i)
		var at: Vector3 = sh[1]
		if _sfx != null:
			_sfx.explosion(at + Vector3(0, 1, 0), 5.0)
		if bool(sh[3]) and Game.swarm != null:
			Game.swarm.splash_hit(at, GUN_SPLASH, GUN_DMG)
			Game.swarm.mass_strike(at, at.y, sh[2], GUN_DMG, GUN_SPLASH)


## The joints: each piece's ends cut on the plane halfway between it and its neighbour (the polyline turns up to ~10 deg where its
## straights meet: a wedge open on the outside of the bend, the pieces through each other on the inside). Instance custom: x its
## x = 0 end's shear (local x per local z), y its far end's, z the wall's run so far (the texture's u runs on round the bend).
func _mitres() -> void:
	var n := seg_xf.size()
	var t0 := PackedFloat32Array()
	var t1 := PackedFloat32Array()
	t0.resize(n)
	t1.resize(n)
	var run := 0.0
	for i in n:
		var xf: Transform3D = seg_xf[i]
		var dx := xf.basis.x.normalized()
		var k := xf.basis.x.length()
		if i + 1 < n and seg_b[i].is_equal_approx(seg_a[i + 1]):
			var dn: Vector3 = (seg_xf[i + 1] as Transform3D).basis.x.normalized()
			var m := (dx + dn).normalized()
			var zi := xf.basis.z
			var zn: Vector3 = (seg_xf[i + 1] as Transform3D).basis.z
			var flip := Vector2(xf.origin.x, xf.origin.z).distance_to(seg_b[i]) < 1.0  # (run the other way: the joint's at its x = 0)
			var si := -zi.dot(m) / dx.dot(m) / k
			var sn := -zn.dot(m) / dn.dot(m) / (seg_xf[i + 1] as Transform3D).basis.x.length()
			if flip:
				t0[i] = si
				t1[i + 1] = sn
			else:
				t1[i] = si
				t0[i + 1] = sn
		_mm.set_instance_custom_data(i, Color(t0[i], t1[i], run, 0.0))
		run += k * L


func _mesh_of(scene: PackedScene) -> Mesh:
	var sc: Node = scene.instantiate()
	var mesh: Mesh = null
	for n in sc.find_children("*", "MeshInstance3D", true, false):
		mesh = (n as MeshInstance3D).mesh
		break
	sc.free()
	return mesh


## A MultiMesh of `mesh` over every segment (tinted: the instance colour multiplies the concrete, for the damage).
func _multi(mesh: Mesh, tinted: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = tinted
	mm.use_custom_data = tinted
	mm.mesh = mesh
	mm.instance_count = seg_xf.size()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if tinted:
		# (the concrete only: the surfaces with a texture; the turrets' dark steel keeps its own colour)
		# (THE WALL'S LOOK, the Developer's playtest 2026-11-06: "fix seams in the wall from the slight curve and give them proper concrete wall
		# textures": shaders/wall_section.gdshader, every surface so the joints' plates and lanes follow the mitres)
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			var m2 := ShaderMaterial.new()
			m2.shader = WALL_SHADER
			m2.set_shader_parameter("face_tex", load(WALL_FACE))
			m2.set_shader_parameter("top_tex", load(WALL_TOP))
			m2.set_shader_parameter("decals", load(WALL_DECALS))
			var conc: bool = mat == null or not (mat.resource_name in ["turret", "paint"])  # (none: the land face's pilasters, joined in without one)
			m2.set_shader_parameter("concrete", conc)
			m2.set_shader_parameter("plain", (mat as BaseMaterial3D).albedo_color if mat is BaseMaterial3D else Color.GRAY)
			(mesh as ArrayMesh).surface_set_material(si, m2)  # (a MultiMeshInstance3D has no per-surface override)
	add_child(mi)
	return mm
