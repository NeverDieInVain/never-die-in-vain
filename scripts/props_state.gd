extends Node3D
## Part of props.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 1 of 7: every member variable, constant, enum, signal and inner class
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is props.gd, which extends the top layer.

## A building came down (every machine; its centre): the city's ears (EvacPressure: screams as buildings fall).
signal building_collapsed(at: Vector3)
## Sparse, cheap scenery: trees, the highway bridge, the road's telegraph line, an industrial
## district. Big hard objects are kept as boxes for collision (solids). Trees and telegraph
## poles are BREAKABLES: one list (tree_solids, indexed by prop id, bucketed in _tree_grid) that
## an 18 m TSF snaps by walking or flying into it (break_prop: the instance falls over, a stump
## and splinters are left). Prop ids come from the seeded layout, so they match on every machine.
##
## On a map zone (Terrain.zone_data, built by zone_props.gd) the breakables also include flimsy
## BUILDINGS (houses, barns, sheds, storehouses, silos, greenhouses, fences, prefab huts): an
## oriented box each (prop_hx/hz/yaw), knocked down by walking or flying through them, or by fire
## (trace_building/damage/splash: hit points, only on the machine whose rounds do damage). They
## collapse in place (squashed and leaning, darkened, a rubble heap and a dust cloud: no physics).
## Drawn as MultiMeshes per village / 2 km farm chunk and kind, with a one-box far LOD per group.

const FxPool := preload("res://scripts/fx_pool.gd")
var farmsteads: Array[Vector2] = []  # a map zone's farmsteads (centres), for missions: "farm:<x>,<z>" points
var farmstead_yaws: Array[float] = []  # (each one's yaw: its yard runs back along +z of Basis(UP, yaw), "farm_open:" points)
const TREE_CHUNK := 2000.0
const TREE_CELL := 100.0  # bucket size of the tree collision grid
const POLE_H := 13.0  # telegraph pole, base to cap (0.5 m of it in the ground)
const POLE_GAP := 60.0  # metres between poles along the road
const POLE_SIDE := 34.0  # metres right of the road's centre line
const KIND_CONIFER := 0
const KIND_LEAFY := 1
const KIND_POLE := 2
const KIND_HOUSE1 := 3  # one-storey wooden house
const KIND_HOUSE2 := 4  # two-storey house
const KIND_BARN := 5
const KIND_SHED := 6
const KIND_KURA := 7  # white plaster storehouse
const KIND_SILO := 8
const KIND_GREENHOUSE := 9
const KIND_FENCE := 10  # one ~10 m panel
const KIND_HUT := 11  # prefab hut / barracks
const KIND_HALL := 12  # village hall / school
const KIND_FLATS := 13  # a town's block of flats
const KIND_WAREHOUSE := 14  # a port's warehouse, a town's works shed
const KIND_SHOP := 15  # a town's shop, the family upstairs
const KIND_GLASS := 16  # a glass office tower (THE LOOKS, CityPlan.LOOKS: a planned city's)
const KIND_FIRST_BUILDING := 3
## Per building kind: [mass (how hard it hits a TSF, trees are 0.5-1.1), hit points (36 mm: 1.5
## a round), name, near draw range (m)]. The near range is per draw group: the far box takes over
## from every kind at once, at the furthest of the group's kinds (fences have no box: theirs alone).
const BUILDING := {
	3: [0.7, 24.0, "HOUSE", 2600.0], 4: [0.85, 32.0, "HOUSE", 2600.0], 5: [0.9, 26.0, "BARN", 2600.0],
	6: [0.3, 6.0, "SHED", 1800.0], 7: [1.0, 40.0, "STOREHOUSE", 2600.0], 8: [0.95, 30.0, "SILO", 2600.0],
	9: [0.12, 2.0, "GREENHOUSE", 2200.0], 10: [0.05, 1.5, "FENCE", 900.0], 11: [0.5, 12.0, "HUT", 2600.0],
	12: [1.0, 45.0, "HALL", 2600.0], 13: [1.0, 45.0, "FLATS", 2600.0], 14: [1.0, 45.0, "WAREHOUSE", 2600.0],
	15: [0.85, 32.0, "SHOP", 2600.0], 16: [1.0, 45.0, "OFFICE TOWER", 2600.0],
}
## The close-up mesh of each building kind (balconies, gutters, aerials, awnings) is drawn out to
## here; the plain one (the same silhouette) from here to the kind's near range.
const NEAR_DETAIL := 480.0
## Building shader surfaces (CUSTOM1.x) and wall patterns (CUSTOM1.y): see shaders/building.gdshader.
class BS:
	const PLASTER := 1.0
	const WOOD_H := 2.0
	const WOOD_V := 3.0
	const CONCRETE := 4.0
	const CORR_WALL := 5.0
	const PREFAB := 6.0
	const KAWARA := 7.0
	const CORR_ROOF := 8.0
	const FLAT_ROOF := 9.0
	const STONE := 10.0
	const NAMAKO := 11.0
	const AUTO_WALL := 12.0  # boards if the wall colour is timber, else plaster
	const TILE_CLAD := 13.0
	const AWNING := 14.0
	const RAIL := 15.0
	const AUTO_ROOF := 16.0  # kawara, or corrugated tin for the tin roof colours
	const STEEL := 17.0
	const AUTO_WARE := 18.0  # corrugated sheet or concrete block
	const AUTO_SHOP := 19.0
	const GLASS := 20.0
class BP:
	const HOUSE_FRONT := 1
	const HOUSE_BACK := 2
	const HOUSE_SIDE := 3
	const FLATS_FRONT := 4
	const FLATS_BACK := 5
	const FLATS_END := 6
	const SHOP_FRONT := 7
	const WARE := 8
	const WARE_FRONT := 9
	const HALL_FRONT := 10
	const HALL_BACK := 11
	const HALL_END := 12
	const HUT_SIDE := 13
	const HUT_FRONT := 14
	const KURA_FRONT := 15
	const KURA_SIDE := 16
	const BARN_FRONT := 17
	const BARN_SIDE := 18
	const SHED_FRONT := 19
	const HANGAR_SIDE := 20
	const TOWER := 21
	const ROOF_SIGN := 22  # (a rooftop sign's board: the signs atlas over the whole face)
	const VSIGN := 23  # (a hanging sign, tategaki: one of the ads atlas's vertical boards)
	const BILLBOARD := 24  # (a billboard: one of the ads atlas's adverts)
	const GLASS := 26  # (a glass tower's curtain wall)
const TALLEST := 26.0  # no breakable building is taller than this over its ground (a village's, a town's: see tallest)
## This map's tallest building over its ground, at least TALLEST (THE CITY PLANNER's towers: to 165 m): rounds below it look for
## buildings (Weapons, its native tracers: bound at a mission's first round, after the props are built). Set by add_building.
static var tallest := TALLEST
const FAR_END := 9000.0  # the one-box far LOD of the buildings is drawn out to here
## Hysteresis on the building LOD swaps (m either side of the handover; see commit_buildings).
const LOD_MARGIN_NEAR := 6.0
const LOD_MARGIN_FAR := 20.0
## A draw group's fixed AABB is its buildings' bounds plus this (a collapse tips them a little out).
const LOD_AABB_PAD := 12.0

var solids: Array[AABB] = []  # world-space collision boxes (buildings, bridge, ...)
var hive_rocks = null  # HiveRocks (scripts/hive_rocks.gd: a Hive zone's big rocks, hard), else null
var hive_spire = null  # HiveSpireShape (scripts/hive_spire_shape.gd: a Hive monument's own outline, hard), else null
var tunnels = null  # HiveTunnels (scripts/hive_tunnels.gd) on a tunnel zone, else null
var landmarks = null  # Landmarks (scripts/landmarks.gd: TERRAIN PHASE 3), or null when they're off
var tree_solids: Array[AABB] = []  # world-space boxes of every breakable (trees, poles), by prop id
var prop_kind := PackedByteArray()  # KIND_* by prop id
var prop_size := PackedFloat32Array()  # trunk scale (trees: their instance scale; poles: 1)
var broken := PackedByteArray()  # 1 = snapped (no collision, no whoosh, nothing to hop)
var _prop_mm := PackedInt32Array()  # prop id -> index into _mms
var _prop_inst := PackedInt32Array()  # prop id -> instance in that MultiMesh
var _mms: Array[MultiMesh] = []
## OUR OWN COPY of where the props are (prop_xf, prop_far_xf, prop_cu in props_damage.gd): index into _mms -> its instances'
## transforms / custom data, the lists they were laid from. Never asked of the MultiMesh: on RENDER THREAD SEPARATE that waits
## for the render thread, up to a whole frame of a slow graphics card for each tree that fell (docs/perf_audit.md 2026-12-16).
var _mm_xf := {}
var _mm_cu := {}
var _pole_wires := {}  # pole prop id -> [wire MultiMesh, instance, ...] spans hanging off it
var _tree_grid := {}  # Vector2i(floor(x/TREE_CELL), floor(z/TREE_CELL)) -> Array of prop ids
var _mat: Material  # the vertex-coloured props (scripts/prop_detail.gd: the shared surface detail)
var _stumps: MultiMesh
var _stump_n := 0
const STUMP_CAP := 1024
var _falling: Array = []  # [prop id, t, duration, pivot, start transform, axis, angle]
var _splinter_pool
var _puff_pool
var _debris: Array = []  # [pool, slot, pos, vel, life, max life, size, spin axis, colour, kind]
var _hidden := Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0))
# Buildings (zones).
var prop_hx := PackedFloat32Array()  # half extents of a building's footprint (0 for trees, poles)
var prop_hz := PackedFloat32Array()
var prop_yaw := PackedFloat32Array()
var prop_hp := PackedFloat32Array()
var _prop_far_mm := PackedInt32Array()  # prop id -> far-LOD MultiMesh (index into _mms), or -1
var _prop_far_inst := PackedInt32Array()
var building_count := 0
var _bmat: ShaderMaterial
var _bgroups := {}  # group key -> {kind -> [ids, transforms, customs]}
var _bld_grid := {}  # buildings only (for rounds): Vector2i(cell) -> Array of ids
var _collapsing: Array = []  # [id, t, dur, pivot, start transform, axis, lean, squash, style, hesitation s]
## HOW A BUILDING COMES DOWN (the Developer 2026-11-20: "building destruction for smaller buildings, improved for performance and
## randomised a little"): each its own way, from its id (the same on every machine: Props._col_style): TOPPLE (the old way: it
## sags, tips 16-28 degrees the way it was pushed and sinks into its wreck), PANCAKE (straight down on itself, bulging out, a big
## dust), CORNER (one corner gives: it tips over a diagonal, further), LEAN (it leans right over before the frame goes); and a
## third of them hesitate first, a shudder before it goes.
const COL_TOPPLE := 0
const COL_PANCAKE := 1
const COL_CORNER := 2
const COL_LEAN := 3
## The debris, dust and sound of a collapse cost a few tenths of a ms each (2026-11-20, CITY LAB's Destroyer charge: 0.3 ms,
## the worst 1.1): full near the player, thinned further out, almost none far off; and past COL_FULL_PER_FRAME in one physics
## frame (a Destroyer through a row of houses) the rest thinned too; the crash heard at most every COL_SOUND_GAP s.
const COL_FX_NEAR := 300.0
const COL_FX_MID := 800.0
const COL_FULL_PER_FRAME := 2
const COL_SOUND_GAP := 0.12
var _col_frame := -1
var _col_in_frame := 0
var _col_snd_ms := -100000
var _kind_count := {}  # building kind -> how many the zone has (the wreck MultiMesh's capacity)
var town_fronts := {}  # building ID -> [facade MultiMesh, slot] for Sado's homes, shops and public buildings
var town_wrecks := {}  # building ID -> its local wreck batch, when a city supplies one
var town_shade := {}  # building ID -> [ground shade MultiMesh, slot]
var _wreck_mm := {}  # building kind -> MultiMesh of its wrecks (all variants in one mesh, picked per instance)
var _wreck_n := {}  # building kind -> wrecks placed so far
var _smoke: Array = []  # [point, time left, next puff, size]: dust and smoke hanging over fresh wrecks
var _fx_k := 1.0  # debris scale for the break in hand (a shell flattening a stand of trees spreads it thin)
var _lane_st: SurfaceTool
var _road_st: SurfaceTool  # (asphalt streets: a town's "streets": "asphalt", shaders/city_street.gdshader)
var _road_n := 0
var country_cells := 0  # (the quads of a map's country roads: Props._country_poly, for the log)
var _junctions: Array = []  # [point (xz), heading into the road (xz), street width]: an asphalt street meeting the main road (traffic lights)
## Shootable trees: only this machine's damaging rounds within TREE_BUBBLE of the player test
## against trees (weapons.gd), through 12.5 m sub-cells of the 100 m tree grid, built lazily.
## A blast's trees go by it too (Props._near_pilot). How far: SETTINGS > GRAPHICS > TREE DESTRUCTION RANGE (CPU), Game.GFX "treehits"
## (the Developer 2026-12-17: "turn on 300 metres but only for higher settings"; a player's "Make trees destructible": trees further
## out took no rounds): 160 m (TREE_BUBBLE) or 300, set by Main._apply_quality through set_tree_range. 300 m in tools/perf tsff_7, 8
## TSFs firing: tree traces ~520 -> ~1200 a second, the weapons' CPU ~236 -> ~246-266 ms a second of play (native tracers), about
## 0.2-0.5 ms a frame at 60 fps. --tree-bubble=<m> beats the setting for a run (the A/B).
const TREE_BUBBLE := 160.0
static var tree_bubble2 := _tree_bubble2(TREE_BUBBLE)


static func _tree_bubble2(m: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tree-bubble="):
			m = a.substr(14).to_float()
	return pow(clampf(m, 10.0, 2000.0), 2.0)


## TREE DESTRUCTION RANGE (CPU): rounds look for trees out to `m` from the pilot. True if it changed (the native pass then needs telling:
## Weapons.tree_range_changed).
static func set_tree_range(m: float) -> bool:
	var b2 := _tree_bubble2(m)
	if is_equal_approx(b2, tree_bubble2):
		return false
	tree_bubble2 = b2
	return true
const TREE_TOP := 32.0  # no tree stands taller than this over its ground
const SUB_N := 8
const SUB := TREE_CELL / SUB_N
var _sub := {}  # Vector2i 100 m cell -> [Array of SUB_N*SUB_N Arrays of ids, PackedFloat32Array tops]
static var tree_usec := 0  # --prof: time in the tree traces, tree hits and tree splash
static var collapse_usec := 0  # --prof: time in buildings' collapses (Props._collapse: the wreck laid, the debris thrown), their count, the worst one
static var collapse_n := 0
static var collapse_worst := 0
static var tree_calls := 0  # --prof: tree traces
static var prof_usec := 0  # --prof: props' own per-frame update (falls, collapses, debris, smoke)
static var _prof_on := "--prof" in OS.get_cmdline_user_args()
const WRECK_VARIANTS := 3
var _kind_mesh := {}
var _mm_twin := {}  # index into _mms of a building MultiMesh -> its close-up twin (same instances)
## Per building draw group, its LOD tiers: [MultiMeshInstance3D, tier (0 close-up, 1 plain, 2 far
## box), prop ids, the AABB of its instances as built]. For the --bldlod checks.
var _lod_groups: Array = []
## tests: --bldlod=audit|tint|break (comma-separated): audit prints, for cameras swept out from every
## draw group, how often a building is drawn by two LOD tiers at once (the coplanar walls z-fight:
## flicker) or by none, by the engine's rule (each instance's distance is to its AABB's centre), as
## built and as it would be after a building in each group came down; tint colours the tiers
## (close-up green, plain blue, far box red); break brings one building down in every group 2 s in.
static var _lod_debug := _lod_arg()


static func _lod_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bldlod="):
			return a.substr(9)
	return ""

# Muted industrial palette.
const WALLS := [Color(0.46, 0.45, 0.42), Color(0.38, 0.39, 0.40), Color(0.45, 0.32, 0.23),
	Color(0.29, 0.41, 0.39), Color(0.34, 0.40, 0.31), Color(0.50, 0.46, 0.38), Color(0.42, 0.40, 0.37)]
const ROOFS := [Color(0.27, 0.27, 0.28), Color(0.39, 0.26, 0.18), Color(0.24, 0.35, 0.35), Color(0.33, 0.33, 0.31)]
const DOOR := Color(0.16, 0.16, 0.17)
const GLASS := Color(0.50, 0.56, 0.60)
const STEEL := Color(0.30, 0.30, 0.32)
const RED := Color(0.62, 0.17, 0.13)
const WHITE := Color(0.78, 0.77, 0.73)


## The graphics page's BUILDING DETAIL (how far the facades keep their material detail) and
## VEGETATION (how far trees are drawn), set by main.gd through set_detail. Drawing only: the
## trees' solids (rounds, collisions) are the same at any setting.
static var building_far := 520.0


## How far a building's close-up mesh (windows, signs, wear modelled) is drawn: NEAR_DETAIL, or BUILDING DETAIL's range when
## that's shorter (the Developer 2026-11-21 "cut the load": POTATO drew Shiomi's 5.3 M triangles the same as the rest; its
## facade detail fades by 160 m, so the close-up mesh past it bought nothing). STANDARD and FAR as before.
static func near_detail() -> float:
	return minf(NEAR_DETAIL, building_far)
static var tree_far := 3500.0


## The buildings' material (shaders/building.gdshader with its detail textures; PROPS STYLE
## PAINTERLY's twin while that's on: scripts/props_style.gd). building_mats: every one made (weak).
static var _building_mats: Array[WeakRef] = []
static var building_mats: Array:
	get:
		var out := []
		var keep: Array[WeakRef] = []
		for w in _building_mats:
			var m = w.get_ref()
			if m != null:
				out.append(m)
				keep.append(w)
		_building_mats = keep
		return out


## main.gd sets it before adding the node: _ready builds nothing, main calls build_parts() one by one with the
## loading screen drawing a frame between them (the build was one frozen frame of 2-3 s on a zone).
var staged := false
## THE SIMULATOR DECK (scripts/sim_deck.gd): nothing on the land at all (no trees, poles, bridge, landmarks,
## ruins): set by SimDeck.begin before the build.
static var bare := false
var _zp  # (ZoneProps, between its parts)
var _build_t0 := 0


## THE FRONT: what became of a telegraph pole at (x, z) (FrontBand's band; a hash of the place):
## FATE_UP standing; FATE_LEAN leaning hard (still a breakable); FATE_SNAPPED, FATE_FALLEN, FATE_BASE
## (a charred base) and FATE_GONE cosmetic or nothing. In the band's heart (strength 0.75 and up) gone
## or a base; toward its edges a mix, fewer standing the stronger it is; outside it, standing.
const FATE_UP := 0
const FATE_LEAN := 1
const FATE_SNAPPED := 2
const FATE_FALLEN := 3
const FATE_BASE := 4
const FATE_GONE := 5


static var _poles_wrecked := not "--front-poles=off" in OS.get_cmdline_user_args()  # (A/B grabs only: world data, not for multiplayer)


## THE TREES HEARD (the Developer's playtest 2026-10-19, note #7: "trees have same knock down sound"): by
## size and kind. A thin tree (under BIG_TREE m) snaps (tree_snap_small_*: a green-wood crack, twigs, a leafy
## swish), a big trunk splits (tree_snap_big_*: a deep crack and a tearing groan), and when it comes down a
## crash of branches and a thud (tree_fall_*, at the end of its fall: _step); three takes each, pitched by its
## height (a tall one deeper) and its kind (a conifer a touch lower) on top of Sfx's own spread, and at most
## one snap every SNAP_GAP s and one fall every FALL_GAP s (a forest flattened at speed is a roar of them,
## not 24 voices at once).
const BIG_TREE := 14.0
const SNAP_GAP := 0.07
const FALL_GAP := 0.16
const TREE_HEAR := 900.0
var _snap_ms := -100000
var _fall_ms := -100000


# --- Zone buildings (see zone_props.gd for the layout) --------------------------------

var prop_col := PackedColorArray()  # a building's wall colour (its debris), by prop id (trees: unused)


## Every lane laid ([a, b, w]: village lanes, a town's streets): where people walk and vehicles
## drive (scripts/evac_paths.gd routes the evacuation's crowds and convoys along them).
var lanes: Array = []



## THE TRAFFIC LIGHTS (Quaternius' Street Pack, tools/blender/traffic_light_q.py; the Developer 2026-11-04): one at every
## junction an asphalt street makes with the main road, on the street's near-side kerb (Japan drives on the left) a few
## metres back from the mouth, its arm out over the street's lanes, its lamps to the traffic coming up to it. One
## MultiMesh a surface for the lot (cosmetic: no collider).
const TRAFFIC_LIGHT := "res://assets/props/traffic_light_q.glb"


## THE MOUTHS (the Developer 2026-11-12, "do a pass on all the roads there, there is still a lot of mismatching"): every place a
## street ends against the side of another (a grid street at the ring road, an arterial's link onto it: street_mouths; a street
## at a paved road's kerb: _junctions). A curved street or an arterial laid past one is split there (_split_mouths), so each
## piece runs mouth to mouth as a grid street runs junction to junction: its kerb and pavement open at the mouth and its paint
## pauses (city_street.gdshader), instead of running on across the other street's end.
var street_mouths: Array = []  # world xz points
## THE LINKS (zone_props, the same pass): an arterial's end that stopped short of a town's ring road, carried on to it: road
## feature name + ":0" (its first point) or ":1" (its last) -> the points beyond that end (world xz, outward from it).
var road_ext := {}
var _mouth_b := {}
var _mouth_n := -1


## THE PAVEMENTS (the Developer 2026-11-08: the streets "still hideous and look cartoonish"): every street's mesh carries a pavement
## this wide either side of its asphalt (city_street.gdshader "walk": slabs, the kerb between); UV2.x stays the asphalt's width.
const STREET_WALK := 3.0


## Trees that are drawing only (no collision, no prop id: a graphics layer's, e.g. FarmItems' tree belts by
## the farmsteads and villages), drawn as the zone's own: the same species meshes and material, TREES CLASSIC
## or PAINTERLY with the rest (set_tree_style swaps them too), the painted cards far off. list: [x, z,
## species, scale, tint, yaw]. Batched per COSMETIC_CHUNK and species under `parent` (hidden with it): a few
## draws for a whole zone's belts (a big chunk: its batch drawn COSMETIC_MARGIN further, few trees in it).
const COSMETIC_CHUNK := 6000.0
const COSMETIC_MARGIN := 2800.0  # (the 6 km chunk's half-diagonal over a 2 km one's, CHUNK_R)


## THE FRONT: what became of a zone tree at (x, z) (FrontBand's band; a hash of the place). TREE_UP
## standing (scorched at the band's outer fade: tree_pl.gdshader); in the band, burnt out: in its heart
## mostly shattered stumps and a few tall stripped trunks; toward its edges burnt bare trees, some
## stumps and trunks. World data (the mission and the zone), the same on every machine.
const TREE_UP := 0
const TREE_STUMP := 1
const TREE_TRUNK := 2
const TREE_BARE := 3
static var _trees_burnt := not "--front-trees=off" in OS.get_cmdline_user_args()  # (A/B grabs only: world data)


# --- THE FRONT's ruined buildings ------------------------------------------------------------

## (the Developer 2026-10-16: "houses in the no man's land area, entire towns, perfect, when they should
## be destroyed at least a bit"): every breakable building in THE FRONT's band and out over the BETA's
## side comes through the war in a state of its own (ruin_fate): standing but scarred (soot-dark), sagging
## (the frame gone: leaning, squashed, its rubble spilt round it), a burnt-out or bombed roofless shell,
## or a rubble footprint; more of them, and worse, toward the enemy, the BETA's side all but flattened
## (ruin_strength). Done at load with the zone's own meshes: the building MultiMeshes' instances moved or
## re-tinted and the kinds' wreck MultiMeshes (one each, already drawn: no new draws, no new mesh).
## WORLD DATA (the mission's front line, the zone's seed, the place: FrontBand's hash), the same on
## every machine: a shell or a rubble footprint is broken (no collision), a sagging one keeps a collider
## its sagged height (NET_PROTOCOL 46). Kept whole: the airfield, the starts / pads / posts and
## REFUGEE EXTRACTION's crowds' ground (Landmarks' raster). --front-ruins=off: A/B grabs only.
const RUIN_UP := 0
const RUIN_SCARRED := 1
const RUIN_SAGGING := 2
const RUIN_SHELL := 3
const RUIN_RUBBLE := 4
static var _ruins_on := not "--front-ruins=off" in OS.get_cmdline_user_args()
const RUIN_CHUNK := 2000.0
const RUIN_FAR := 2000.0  # (m past a batch's chunk: a shell is a few pixels by then)
var _ruin_static := false  # (commit_buildings laying THE RUINED TOWNS' wrecks: ruin_now into _ruin_batches)
var _ruin_batches := {}  # Vector3i(chunk x, chunk z, kind) -> [transforms, customs]: _front_ruins' wrecks


var _wreck_meshes := {}  # kind -> its wreck mesh (shared by the fight's wreck MultiMesh and the ruins')
var ruin_counts := [0, 0, 0, 0, 0]  # (tests: RUINS line) buildings per RUIN_*


## THE ROOFS (THE SEAWALL, the Developer 2026-11-06: "have the largest apartment blocks strong enough for a TSF to land on, not sure how
## realistic but it happens in the anime"): the tallest quarter of the map's flats carry a machine: their roofs are floors (SeawallSite.top_at,
## Terrain.deck) and standing on one doesn't bring it down; they still go to a Destroyer-class, shells or a machine flying into the side.
const ROOF_SHARE := 0.25
const ROOF_MARGIN := 2.5  # m in from the roof's edge a machine's feet still stand on it
var _roofs := {}  # cell -> [ids]
var _roof_ids := {}
var _roofs_ready := false
static var roof_src: Props = null  # (this mission's props once THE ROOFS are worked out: Terrain.ground stands a body on them)
var roofs_live := false  # (the zone's buildings all in: Terrain.ground may ask roof_at; before, a lazy _roofs_build would miss the rest)

## STURDY BUILDINGS (the Developer 2026-11-19: "decide which buildings shouldnt be smashable by TSFs just by touch i.e.
## bigger ones, add collision for landing on them"): a concrete block (flats, offices, a hall: a school) STURDY_H m tall or
## more, or any building STURDY_ANY_H m or more. A machine doesn't go through one: it's a wall (collide(): a crash, a
## glance, THE LATCH) and its roof a floor (THE ROOFS, every one: roof_at, Terrain.ground). Punches, cuts, rounds and
## blasts still wear it down, its hit points by its bulk (STURDY_BULK of a standard 34 x 15 x 14 block of flats each).
## A Destroyer-class charge goes round one (Swarm._sturdy_push) and through anything less (Swarm._fell_at).
## Houses, shops, sheds, storehouses, works sheds, a low hall: as ever, through them at a touch.
const STURDY_H := 12.0
const STURDY_ANY_H := 20.0
const STURDY_BULK := 7140.0  # m3 (34 x 15 x 14): a block this size keeps its kind's hit points; bigger, more (to x40)
## ...but THE BIG ONES STAND (the Developer 2026-11-20: "some kind of visible damage system for larger buildings that dont get
## destroyed"): a standard block came down to 30 rifle rounds (45 hit points). Now rounds, blasts, cuts and punches only scar
## a sturdy building (BuildingScars) and wear it to its last hit point, never bring it down; what still can: a single blow of
## STURDY_FELL_DMG or more (THE CITY BURNING's Destroyer-class battering, EvacPressure: 99999). false: the old way back.
const STURDY_STANDS := true
const STURDY_FELL_DMG := 5000.0
var sturdy := {}  # id -> true
## THE CITY GOES DOWN (the Developer 2026-12-10: "make the destroyers knock down all the buildings fairly quickly except the
## biggest ones ... whats vaguely realistic", "and performacne friendly"): a Destroyer-class stands ~17 m and weighs as a
## ship; a walk-up block, a school, an office of a few storeys, a works shed, even a manshon slab gives way to it shoving
## (Swarm._fell_at: shove_need m of shoving at its face, by its bulk: a walk-up block in one charge, a long slab two). Only
## the BIG ones, BIG_H m tall and up (the core's towers, 15 storeys and more), it goes round as before (and, in an evacuated
## town, batters for a long while: EvacPressure). --dd-blocks-old: every sturdy building stands to a charge, as before.
const BIG_H := 45.0
const SHOVE_PER := 6.0  # m of shoving a standard block's bulk (STURDY_BULK)
var big := {}  # id -> true
static var dd_blocks := not ("--dd-blocks-old" in OS.get_cmdline_user_args())
var ruin_scar: Array = []  # THE RUINED TOWNS: big ones left standing, holed and scorched at commit (BuildingScars.ruin_marks)
var ruin_after: Array = []  # THE RUINED TOWNS: [id, dir] laid as wrecks at the end of commit_buildings (Props.ruin_now)
var scars: BuildingScars  # THE SCARS ON THE BIG BUILDINGS (scripts/building_scars.gd): the sturdy ones' damage, drawn
var wounds  # (scripts/building_wounds.gd, loaded where a map asks for it) THE BIG BLOCKS COME APART: only on a map whose zone says "fell" (null: they stand)
var _sturdy_grid := {}  # TREE_CELL cell -> [ids]


## THE ROOFS, VARIED: each set's housings (the flats mesh's, x0, x1, z0, z1 in the model, height in metres over the roof).
const ROOF_SETS := [[[-2.5, 2.5, -1.0, 4.0, 2.6]], [[-13.5, -9.0, -2.0, 3.0, 2.8], [8.5, 13.0, -2.0, 3.0, 2.8]],
	[[-11.0, -6.0, -1.5, 3.5, 2.6]], [[-16.0, -1.0, -5.0, 6.0, 2.9], [6.0, 10.0, -1.0, 3.0, 2.4]]]


# --- Building meshes (front = -z; vertex alpha: 1 wall, 0.5 roof, 0 fixed) --------------

const _W := Color(1.0, 1.0, 1.0, 1.0)  # wall (tinted per instance)
const _R := Color(0.3, 0.3, 0.3, 0.5)  # roof (tinted per instance)
const _GLASS := Color(0.24, 0.29, 0.33, 0.0)
const _DARK := Color(0.12, 0.11, 0.1, 0.0)
const _STONE := Color(0.46, 0.45, 0.42, 0.0)
const _WOOD := Color(0.30, 0.22, 0.15, 0.0)


## Tree species (scripts/props.gd meshes, assets/trees/tree_atlas.png tiles; tools/make_tree_atlas.py
## paints the atlas). Breakage only cares about conifer vs broadleaf (prop_kind).
const SP_SUGI := 0  # Japanese cedar: tall, narrow, tiered: the plantations up the slopes
const SP_PINE := 1  # red pine: a bent trunk, flat clumps of needles
const SP_KEYAKI := 2  # zelkova: short trunk forking into a wide vase of leaf clusters
const SP_BAMBOO := 3  # a bamboo clump: leaning culms, leaf sprays on crossed cards
## STREET TREES (the Developer 2026-11-19: "need more tree types to line the streets, more variation"): the city's
## pavement trees, cosmetic (CityBuild via cosmetic_trees; never zone_trees' shootable ones), painted cards in
## columns 4-7 of the atlas (docs/art/style/painterly_src/street_trees_gpt.png).
const SP_GINKGO := 4  # ginkgo (icho): a narrow upright column, fan leaves
const SP_SAKURA := 5  # cherry in summer leaf: a short trunk under a wide flat umbrella
const SP_KUSU := 6  # camphor (kusunoki): a big heavy dark dome
const SP_PLANE := 7  # London plane: a tall mottled trunk, a high oval crown
const SPECIES_H := [18.0, 15.0, 13.0, 11.0, 14.0, 8.0, 12.0, 15.0]  # local mesh heights, before instance scaling
const SPECIES_KIND := [KIND_CONIFER, KIND_CONIFER, KIND_LEAFY, KIND_LEAFY, KIND_LEAFY, KIND_LEAFY, KIND_LEAFY, KIND_LEAFY]
var _species := {}
var _tree_mat: Material


# --- TREES PAINTERLY -------------------------------------------------------------------

## TREES (graphics; Game.GFX "treestyle", main.gd _apply_quality): 0 CLASSIC (the meshes above), 1
## PAINTERLY: the same MultiMeshes (the same instances, draws, breakage) with the painted species meshes
## (_pl_mesh) and shaders/tree_pl.gdshader. Drawing only.
static var tree_style := 0
var _tree_mmis: Array = []  # [MultiMeshInstance3D, species]: every tree batch
var _pl_species := {}
var _pl_mat: ShaderMaterial
static var _pl_mat_live: ShaderMaterial  # (the live one, for tree_look)
static var _look := [Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0]
## PAINTERLY's handoffs (m): the near tree to its one camera-turned card over NEAR_A..NEAR_B; the card
## dissolves into the painted forest canopy over FAR_BAND up to far_b. A batch's visibility range is
## measured from its 2 km chunk's centre (up to ~1,420 m from a tree in it), so a batch is drawn to
## far_b + CHUNK_R: every tree has dissolved before its batch stops being drawn, and no tree ever pops.
## far_b: VEGETATION less CHUNK_R (the same batches drawn as CLASSIC at FAR), but at least 60% of it (at
## the nearer settings the batches reach a little further than CLASSIC's, still fewer than at FAR).
const NEAR_A := 230.0
const NEAR_B := 320.0
const FAR_BAND := 550.0
const CHUNK_R := 1450.0
static var _pl_extra := 0.0  # (--trees-extra=m, benches: PAINTERLY's trees that much further, more batches)


## The whole-tree cards (assets/props/painterly_trees.png row 0, tools/style/key_trees.py): per species
## [atlas column, u0, u1 (the tree's painted width in the cell), v top (the trunk's foot at v 0.979)].
const PL_TREE := {SP_SUGI: [0, 0.188, 0.820, 0.010], SP_KEYAKI: [1, 0.010, 0.958, 0.168], SP_BAMBOO: [2, 0.148, 0.849, 0.010], SP_PINE: [3, 0.010, 0.924, 0.141],
	SP_GINKGO: [4, 0.310, 0.701, 0.010], SP_SAKURA: [5, 0.065, 0.987, 0.439], SP_KUSU: [6, 0.042, 0.987, 0.262], SP_PLANE: [7, 0.159, 0.839, 0.010]}
## The street trees' own leaf clumps (row 1, columns 4-7): [column, u0, u1, v0, v1].
const PL_STREET_CLUMP := {SP_GINKGO: [4, 0.01, 0.99, 0.066, 0.936], SP_SAKURA: [5, 0.01, 0.99, 0.164, 0.838], SP_KUSU: [6, 0.01, 0.99, 0.148, 0.850], SP_PLANE: [7, 0.01, 0.99, 0.094, 0.904]}
const PL_FOOT := 0.979
## The foliage cards (row 1): [column, u0, u1, v0, v1]: a sugi spray, a leaf clump, a sugi crown and a
## broadleaf crown from above.
const PL_SPRAY := [0, 0.01, 0.99, 0.258, 0.740]
const PL_CLUMP := [1, 0.01, 0.987, 0.148, 0.852]
const PL_SUGI_TOP := [2, 0.01, 0.99, 0.094, 0.906]
const PL_LEAF_TOP := [3, 0.01, 0.99, 0.141, 0.861]
## Each species' paint (the cards' colour times this): the reference's deep greens; the broadleaf's
## sunny yellow cards calmed.
const PL_TINT := {SP_SUGI: Color(0.86, 0.92, 0.92), SP_PINE: Color(0.86, 0.9, 0.9), SP_KEYAKI: Color(0.68, 0.8, 0.76), SP_BAMBOO: Color(0.86, 0.92, 0.84),
	SP_GINKGO: Color(0.66, 0.76, 0.72), SP_SAKURA: Color(0.78, 0.84, 0.82), SP_KUSU: Color(0.84, 0.88, 0.86), SP_PLANE: Color(0.64, 0.74, 0.72)}  # (graded to the keyaki: GPT 2026-11-20)
var _pl_shade := Color(1, 1, 1)


## The snapped trees' stumps (_breakage): CLASSIC's atlas stump, or under PAINTERLY GroundDetail's splintered
## stump in its painted material (the Developer 2026-10-16: no old tree art left under PAINTERLY).
var _stump_mmi: MultiMeshInstance3D
var _stump_classic: Mesh
const STUMP_GONE := 900.0  # (m: GroundDetail's dissolve, per stump)


## THE WASH (tree_pl.gdshader; the Developer's playtest 2026-10-19, note #7): every frame the TSFs low over the
## trees (this machine's pilot first, then the wing) go to the painted trees' one material as up to WASH_N
## sources: where it is, its reach, its heading and speed, how hard it pushes. The shader bends, shakes and
## springs the trees round each; nothing per tree, no nodes, four vec4 pairs a frame (only while any is low,
## and once more to clear them).
const WASH_N := 4
const WASH_AGL := 60.0  # m: higher than this, the trees don't feel it
const WASH_JETS := 8.0  # m: the jets over the machine's feet
var _wash_p := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _wash_v := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
var _wash_on := false
var _wash_ab := "--wash-ab" in OS.get_cmdline_user_args()  # tests: the wash off every other second (A/B shots)
var _wash_off := "--nowash" in OS.get_cmdline_user_args()
var _wash_log := "--washlog" in OS.get_cmdline_user_args()  # tests: the sources every half second


var _pl_cc := Vector3.ZERO
var _pl_cr := Vector3.ZERO


## The painterly mesh of a species (local frame as _species_mesh: the foot at the origin, SPECIES_H
## tall), both levels of detail (UV2.x): far, one card the shader turns to the camera; near, a properly
## round tree (the Developer 2026-11-14: close-up trees looked flat, cross-sectional): a low-poly painted
## trunk, the whole painted tree crossed only up into the crown (its trunk and forks; its flat top edges,
## seen side on from above, were the cross-section lines), and the crown a volume of leaf cards spread
## through it at all angles and depths, lit as one rounded crown with its inside and underside in shadow
## (_pl_quad). The sugi and the bamboo keep their whole painted tree crossed (its spire, its culms): their
## sprays round it. Built once per species: near 84 / 84 / 86 / 40 triangles (sugi, pine, keyaki, bamboo;
## were 46 / 34 / 38 / 8), the far card 2.
## PL_CROWN: per species [crown centre, radii, where the crossed whole-tree cards stop (of the height)].
const PL_CROWN := {SP_SUGI: [Vector3(0, 10.4, 0), Vector3(5.0, 8.0, 5.0), 1.2], SP_KEYAKI: [Vector3(0, 8.7, 0), Vector3(4.9, 3.5, 4.9), 0.6],
	SP_PINE: [Vector3(0.3, 11.0, -0.2), Vector3(4.2, 4.4, 4.2), 0.66], SP_BAMBOO: [Vector3(0, 7.8, 0), Vector3(3.4, 3.4, 3.4), 1.2],
	SP_GINKGO: [Vector3(0, 8.2, 0), Vector3(2.5, 5.4, 2.5), 0.5], SP_SAKURA: [Vector3(0, 5.6, 0), Vector3(4.8, 1.9, 4.8), 0.62],
	SP_KUSU: [Vector3(0, 6.8, 0), Vector3(4.7, 4.3, 4.7), 0.4], SP_PLANE: [Vector3(0, 10.6, 0), Vector3(3.6, 4.2, 3.6), 0.62]}
