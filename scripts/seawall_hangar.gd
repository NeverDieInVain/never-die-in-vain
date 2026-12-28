class_name SeawallHangar
extends Node3D
## THE BOX HANGAR (THE SEAWALL's launch, the Developer 2026-12-04: "id like to go back to the basic rectangular box hanger and a
## quicker sequecne, the tubes can go to a space mission one day in the future. Just basic room, blast directors, room for 4 TSFs
## to launch at a time. Mission starts with 4 TSfs going, then we move into position and launch shortly after"; "note the rails on
## the ground, launch catapult platforms for each foot I think we step on"). At the launch tubes' own site (the zone's "gallery"
## feature: the same mouth line, facing and level, SeawallSite.tube_o / tube_in / tube_lat), in their place when the mission's
## launch kind is "hangar" (SeawallSite.launch_kind; the tubes are kept: kind "tube").
##
## A plain concrete hall HW * 2 wide, H high, LEN deep, its mouth open to the sea through the tubes' headwall block. FOUR LANES
## side by side (PITCH apart, the tubes' own): in each a pair of rails set in the floor from the launch spot (SPOT_D in from the
## mouth line) out to the mouth, a CATAPULT PLATE on each rail (one a foot), and behind the spot a hinged BLAST DEFLECTOR that
## rises out of the floor. A second row stands ROW2_D in, behind the deflectors.
##
## THE SEQUENCE (the story's cues, StorySortie): "hangar_seq" 1 the alarm, the deflectors up; "hangar_first" the four on the
## plates (the other flight) shot out; "hangar_seq" 2 the deflectors down; "hangar_walk" the flight's AI walk up their lanes onto
## the plates (the player walks their own: StorySortie._hangar_tick takes the machine once it stands on its plates); the beat's
## "until": {"hangar": true} (flight_ready) and "hangar_seq" 3, the deflectors up again; "catapult": every machine on its plates
## run down the rails (CAT_A up to CAT_V, about 1.8 s) and let go at the mouth.
## Who does what: the host drives the AI machines (Wingman.park_drive, while they're parked); every machine's own pilot is its
## own (StorySortie, as the tubes' sled); the plates, the deflectors' glow and the lamps follow what the machines are seen to do,
## so a guest's hangar shows the same launch without a message of its own.
## Cheap on purpose (the game must run on very weak PCs): boxes in a handful of unshaded meshes, one a material, their light
## worked out in their shaders (no lamps but three shadowless ones for the machines).
## THE LOOK (the Developer 2026-12-06: "texture everything and check for Z fighting, generally improve the ambience of the launch
## room, and tidy up the outside it curently looks very odd and artificial (the cliff face)"): every surface carries one of the
## launch tubes' own tiles, laid in metres by its position (shaders/seawall_hangar*.gdshader: no UVs, nothing stretched, a second
## larger layer and stains against repetition). NO STACKED FACES: the floor is one surface with holes cut for the deflectors' pits
## and everything painted or burnt on it drawn in its shader; a fitting is a real box that leaves out the face lying in another's
## plane (--hangar-zaudit lists any two faces looking the same way within ZA_NEAR m: none). The air: the day's shaft through the
## mouth, warning beacons through the alarm and the shot, steam along a lane after a launch, by the graphics knobs. Outside: a
## concrete frame and lip set back in a skirt of the hill's own rock that covers the terrain's cut (no terrain changed).

const HW := 64.0  # the hall's half width
const H := 34.0  # its height
const LEN := 200.0  # its depth, in from the mouth line (the second row 60 m off the back wall: room for the view behind a machine)
const FACE := 10.0  # the headwall's thickness out from the mouth line (the tubes' portal block: the terrain's cut is its size)
const BLOCK_HW := 72.0
const BLOCK_T := 48.0  # (the tubes' block is 80: two rows of bores. The terrain's cut is lowered to match: TerrainView._zone_params)
const BLOCK_B := -15.0
const BLOCK_BACK := 40.0
const MOUTH_HW := 61.0
const MOUTH_H := 31.0
const PITCH := 30.0
const SPOT_D := 95.0  # the launch spots: the plates
const ROW2_D := 140.0  # the second row
const DEFL_D := 111.0  # a deflector's hinge
const DEFL_LEN := 11.0
const DEFL_W := 18.0
const DEFL_UP := 0.9  # rad, raised
const PLATE_TOP := 0.4
const PLATE_W := 2.6
const PLATE_L := 6.0
const PLATE_END := 3.0  # where a plate is arrested, short of the mouth line
const PLATE_BACK_V := 60.0  # m/s back up the rails, empty (home ~2 s after its machine has gone: before the next can walk to it)
const TRACK_IN := 0.3  # a foot's track in the floor, from the lane's middle
const TRACK_OUT := 4.9
const STANCE := 2.4  # a plate's place off the lane's middle with no machine to set it by
const STANCE_MIN := 1.6
const STANCE_MAX := 3.5
const CAT_A := 60.0  # m/s/s down the rails (~6 g)
const CAT_V := 110.0  # m/s at the mouth
const RELEASE_D := -6.0  # let go just past the mouth line
const CAPTURE_R := 3.2  # how near its spot's middle a machine must stand for the plates to take it
const CAPTURE_V := 27.0  # ... and no faster than this (a flat-out run on the legs is 25: any pace on foot)
const WALK_V := 13.0  # the AI's walk up its lane (PilotMech.WALK_SPEED)
const EASE := 70.0  # the world's light gone this far in (SeawallSite._tube_tick)
const LATE_AFTER := 1.2  # s from the clamps to the shot for a machine stepping on after the flight has gone
const LIP_Z := -8.0  # the floor's edge out over the drop (its hazard nose 0.8 m more: 1.3 m out of the rock round the frame)
const LIP_Y := -3.0  # the lip slab's underside
const FRAME_Z0 := -3.0  # the portal frame: its face out, its back in (the hall's walls and roof start there)
const FRAME_Z1 := 8.0  # (11 m through: a portal for a cliff, its soffit deep over the lanes)
const FRAME_HW := 70.0
const FRAME_T := 40.8
const PIT_GAP := 0.15  # the gap round a deflector lying in its pit
const PIT_DEEP := 1.8
const ROCK_Z := -6.5  # the rock outcrop's face round the mouth (the frame sits 3.5 m back in it)
const ROCK_UNDER := 2.5  # m under the real ground the skirt lies out at its edges
const ROCK_FADE := 22.0  # m from the frame over which the collar falls back under the hillside (v2's ground comes out to the frame)
const ZA_NEAR := 0.06  # the z-fighting audit: two faces looking the same way in planes nearer than this
const BCN_OFF := 0.12  # a warning beacon's lamp's glow, out (its amber glass in the hall's light) and lit
const BCN_ON := 2.1
const SH_HALL := preload("res://shaders/seawall_hangar.gdshader")
const SH_FLOOR := preload("res://shaders/seawall_hangar_floor.gdshader")
const SH_PORTAL := preload("res://shaders/seawall_portal.gdshader")
const SH_FX := preload("res://shaders/seawall_hangar_fx.gdshader")
const SH_STEAM := preload("res://shaders/seawall_hangar_steam.gdshader")

static var current: SeawallHangar = null
static var seq := 0  # 0 quiet, 1 the alarm (deflectors up), 2 move up (down), 3 clearance (up), 4 after (down)
static var my_lane := -1  # the local pilot's lane
static var flight_gone := false  # the flight's own launch has been fired (a machine stepping on after it goes by itself)
static var first_gone := false  # the first four have gone (or there were none)

var _acc := {}
var _mats := {}
var _plates: Array = []  # [left, right] a lane
var _plate_d := PackedFloat32Array([SPOT_D, SPOT_D, SPOT_D, SPOT_D])
var _plate_x := PackedFloat32Array([STANCE, STANCE, STANCE, STANCE])
var _plate_wait := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _defl: Array = []
var _defl_k := 0.0
var _blast := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _blast_sent := Vector4(-1.0, -1.0, -1.0, -1.0)  # (what the floor's shader and the deflectors' faces were last told)
var _sig: ShaderMaterial = null
var _sig_state := -1
var _klaxon: AudioStreamPlayer = null
var _tone: AudioStreamPlayer = null
var _wind: AudioStreamPlayer = null
var _hall_mats: Array = []  # the hall's own materials (the alarm's sweep is theirs)
var _portal_mats: Array = []  # the outside's (kept in the ground's light: _look_tick)
var _haz: Texture2D = null
var _faces = null  # the z-fighting audit's list (--hangar-zaudit), else null
var _group := "hall"
var _defl_face: Array = []
var _defl_want := false
var _rams: Array = []  # [the ram's node, its foot in the pit, its head on the panel (the panel's space), the panel]
var _shaft: MeshInstance3D = null
var _beacons: Node3D = null
var _steam: Array = []
var _steam_on := [false, false, false, false]
var _look_t := 0.0
var _hiss_t := -10.0
var _rider := [null, null, null, null]  # the machine riding each lane's plates now (_riders)
var _drv := {}  # (host) Wingman -> {"lane", "ph": row / walk / plate / stroke, "d", "sp", "t"}
var _stance := {}  # instance id -> a machine's stance half-width, as last measured standing
var _stance_raw := {}
var _t := 0.0
var _log := true
var _watch := -1.0 if "--hangar-watch" in OS.get_cmdline_user_args() else INF  # (tests: every pilot's state once a second, _watch_line)


# --- where things are (world) ---

## p as (depth in from the mouth line, across).
static func dl(p: Vector3) -> Vector2:
	var o := SeawallSite.tube_o
	var rx := p.x - o.x
	var rz := p.z - o.z
	return Vector2(rx * SeawallSite.tube_in.x + rz * SeawallSite.tube_in.y, rx * SeawallSite.tube_lat.x + rz * SeawallSite.tube_lat.y)


static func world(d: float, l: float, up := 0.0) -> Vector3:
	var o := SeawallSite.tube_o
	return Vector3(o.x + SeawallSite.tube_in.x * d + SeawallSite.tube_lat.x * l, o.y + up, o.z + SeawallSite.tube_in.y * d + SeawallSite.tube_lat.y * l)


static func out_dir() -> Vector3:
	return Vector3(-SeawallSite.tube_in.x, 0.0, -SeawallSite.tube_in.y)


static func out_yaw() -> float:
	var o := out_dir()
	return atan2(-o.x, -o.z)


static func lane_of(l: float) -> int:
	return clampi(roundi(l / PITCH + 1.5), 0, 3)


static func lane_l(k: int) -> float:
	return (k - 1.5) * PITCH


## A lane's launch spot: where a machine stands on its plates.
static func spot(k: int) -> Vector3:
	return world(SPOT_D, lane_l(k), PLATE_TOP)


static func inside(p: Vector3) -> bool:
	return SeawallSite.hangar and floor_at(p.x, p.z, p.y) > -INF


## The hall's floor at (x, z) for a body with its feet at y (INF: whatever height): its height, or -INF outside it.
static func floor_at(x: float, z: float, y := INF) -> float:
	var o := SeawallSite.tube_o
	var rx := x - o.x
	var rz := z - o.z
	var d := rx * SeawallSite.tube_in.x + rz * SeawallSite.tube_in.y
	if d < -FACE - 1.0 or d > LEN:
		return -INF
	if absf(rx * SeawallSite.tube_lat.x + rz * SeawallSite.tube_lat.y) > HW:
		return -INF
	if y != INF and y > o.y + H + 8.0:
		return -INF
	return o.y


## The chase camera kept inside the hall while what it looks at is in it (the hill's surface over the hall is not its floor).
static func cam_fix(eye: Vector3, at: Vector3) -> Vector3:
	var q := dl(eye)
	var a := dl(at)
	var d := clampf(q.x, -400.0, LEN - 3.0)
	var l := clampf(q.y, -HW + 12.0, HW - 12.0) if d > -FACE else q.y  # (well clear of the pipes and trays along the walls: they run at the eye's height)
	if a.x > -FACE and d <= -FACE:
		l = clampf(l, -MOUTH_HW + 3.0, MOUTH_HW - 3.0)  # (out through the mouth, not through the headwall)
	var w := world(d, l)
	var top := SeawallSite.tube_o.y + (H if d > 0.0 else MOUTH_H) - 2.5
	return Vector3(w.x, clampf(eye.y, SeawallSite.tube_o.y + 1.5, top) if d > -FACE else maxf(eye.y, SeawallSite.tube_o.y + 1.5), w.z)


# --- the build ---

static func build(props: Node, f: Dictionary) -> void:
	var hn := SeawallHangar.new()
	hn.name = "SeawallHangar"
	var c := Vector2(float(f["c"][0]), float(f["c"][1]))
	var out := deg_to_rad(float(f.get("yaw", 90.0)))
	var fwd := Vector2(sin(out), -cos(out))
	hn.position = Vector3(c.x, float(f.get("level", Terrain.height(c.x, c.y))), c.y)
	hn.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.y), 0.0)  # (local -z: out of the mouth; +z: in; +x: the world's -tube_lat)
	props.add_child(hn)
	seq = 0
	my_lane = -1
	flight_gone = false
	first_gone = false
	current = hn
	hn._make()
	if "solids" in props:
		# (the walls, the back, the roof and the headwall over the mouth, as solids: Props.collide, the player's and the AI's alike)
		for b in [[-HW - 20.0, -HW, -5.0, H + 46.0, -FACE, LEN + 20.0], [HW, HW + 20.0, -5.0, H + 46.0, -FACE, LEN + 20.0],
				[-HW - 20.0, HW + 20.0, -5.0, H + 46.0, LEN, LEN + 20.0], [-HW - 20.0, HW + 20.0, H, H + 46.0, 0.0, LEN + 20.0],
				[-HW - 20.0, HW + 20.0, MOUTH_H, BLOCK_T, -FACE, 0.0], [-BLOCK_HW, -MOUTH_HW, -5.0, BLOCK_T, -FACE, 0.0], [MOUTH_HW, BLOCK_HW, -5.0, BLOCK_T, -FACE, 0.0]]:
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for i in 8:
				var w: Vector3 = hn.transform * Vector3(b[i & 1], b[2 + ((i >> 1) & 1)], b[4 + ((i >> 2) & 1)])
				lo = lo.min(w)
				hi = hi.max(w)
			props.solids.append(AABB(lo, hi - lo))


func _exit_tree() -> void:
	if current == self:
		current = null


func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	# key -> [shader, texture (assets/seawall/, or a full path), m a repeat, tint, macro, grime, dado, glow]
	var spec := {
		"floor": ["floor", "launch_tubes_floor", 16.0, Color(0.92, 0.96, 1.0), 0.0, 0.0, 0.0, 0.0],
		"wall": ["hall", "launch_tubes_wall_face", 16.0, Color(0.74, 0.8, 0.88), 0.55, 0.7, 1.0, 0.0],
		"panel": ["hall", "launch_tubes_wall", 12.0, Color(0.72, 0.78, 0.86), 0.45, 0.5, 0.0, 0.0],
		"ceil": ["hall", "launch_tubes_lining", 10.0, Color(0.46, 0.5, 0.56), 0.5, 0.0, 0.0, 0.0],
		"beam": ["hall", "launch_tubes_portal_concrete", 9.0, Color(0.62, 0.66, 0.72), 0.5, 0.35, 0.0, 0.0],
		"steel": ["hall", "launch_tubes_steel", 7.0, Color(0.7, 0.74, 0.74), 0.4, 0.3, 0.0, 0.0],
		"dsteel": ["hall", "launch_tubes_dark_steel", 5.0, Color(1.5, 1.55, 1.65), 0.3, 0.0, 0.0, 0.0],
		"rail": ["hall", "launch_tubes_rail_steel", 3.0, Color(0.8, 0.83, 0.88), 0.2, 0.0, 0.0, 0.0],
		"grate": ["hall", "launch_tubes_grating", 2.4, Color(0.7, 0.72, 0.75), 0.0, 0.0, 0.0, 0.0],
		"pipe": ["hall", "launch_tubes_pipe", 5.0, Color(0.74, 0.76, 0.8), 0.3, 0.0, 0.0, 0.0],
		"door": ["hall", "launch_tubes_door_plate", 7.0, Color(1.1, 1.14, 1.2), 0.3, 0.3, 0.0, 0.0],
		"yellow": ["hall", "launch_tubes_hazard_yellow", 5.0, Color(0.6, 0.56, 0.5), 0.4, 0.3, 0.0, 0.0],
		"haz": ["hall", "#haz", 3.0, Color(0.72, 0.72, 0.72), 0.0, 0.3, 0.0, 0.0],
		"lamp_c": ["hall", "launch_tubes_concrete", 4.0, Color(0.62, 0.86, 1.0), 0.0, 0.0, 0.0, 1.15],
		"lamp_w": ["hall", "launch_tubes_concrete", 4.0, Color(1.0, 0.94, 0.8), 0.0, 0.0, 0.0, 1.5],
		"win": ["hall", "launch_tubes_wall", 9.0, Color(0.5, 0.86, 0.74), 0.0, 0.0, 0.0, 0.5],
		"sig": ["hall", "launch_tubes_concrete", 4.0, Color(0.25, 0.27, 0.3), 0.0, 0.0, 0.0, 1.0],
		"bcn": ["hall", "launch_tubes_concrete", 3.0, Color(1.0, 0.42, 0.05), 0.0, 0.0, 0.0, BCN_OFF],
		"vbcn": ["hall", "launch_tubes_concrete", 3.0, Color(1.0, 0.5, 0.08), 0.0, 0.0, 0.0, BCN_OFF],
		"veh": ["hall", "launch_tubes_steel", 9.0, Color(1.05, 1.08, 1.05), 0.0, 0.25, 0.0, 0.0],
		"move_steel": ["part", "launch_tubes_rail_steel", 3.0, Color(0.7, 0.73, 0.78), 0.2, 0.0, 0.0, 0.0],
		"move_dark": ["part", "launch_tubes_dark_steel", 4.0, Color(1.7, 1.75, 1.85), 0.3, 0.0, 0.0, 0.0],
		"move_green": ["part", "launch_tubes_steel", 6.0, Color(0.5, 0.58, 0.54), 0.3, 0.0, 0.0, 0.0],
		"move_haz": ["part", "#haz", 2.4, Color(0.75, 0.75, 0.75), 0.0, 0.0, 0.0, 0.0],
		"pconc": ["portal", "launch_tubes_wall_face", 15.0, Color(0.7, 0.72, 0.72), 0.0, 0.0, 0.0, 0.0],
		"phaz": ["portal", "#haz", 3.0, Color(0.7, 0.7, 0.7), 0.0, 0.0, 0.0, 0.0],
		"rock": ["rock", "res://assets/terrain/mountain_rock.png", 60.0, Color(0.86, 0.86, 0.86), 0.0, 0.0, 0.0, 0.0],
	}
	var sp: Array = spec.get(key, spec["beam"])
	var sm := ShaderMaterial.new()
	sm.resource_name = key
	var kind := String(sp[0])
	sm.shader = {"floor": SH_FLOOR, "portal": SH_PORTAL, "rock": SH_PORTAL}.get(kind, SH_HALL)
	var tn := String(sp[1])
	var tex: Texture2D = null
	if tn == "#haz":
		tex = _haz_tex()
	else:
		var p := tn if tn.begins_with("res://") else "res://assets/seawall/%s.png" % tn
		if ResourceLoader.exists(p):
			tex = load(p)
	sm.set_shader_parameter("tex", tex)
	sm.set_shader_parameter("tile_m", float(sp[2]))
	sm.set_shader_parameter("tint", sp[3])
	# (the big surfaces: a second sheet in broad patches over the first and the tile never seen twice the same, the Developer
	# 2026-12-06: "better textures in the hangar etc, so the same tile isnt repeating": key -> [its sheet, m a repeat, how much])
	var p2: Array = {"floor": ["launch_tubes_portal_concrete", 13.0, 0.8], "wall": ["launch_tubes_portal_concrete", 14.0, 0.6],
		"panel": ["launch_tubes_portal_concrete_light", 11.0, 0.45], "ceil": ["launch_tubes_concrete", 9.0, 0.5],
		"beam": ["launch_tubes_wall_face", 10.0, 0.45]}.get(key, [])
	if not p2.is_empty():
		sm.set_shader_parameter("tex2", load("res://assets/seawall/%s.png" % p2[0]))
		sm.set_shader_parameter("tile2_m", float(p2[1]))
		if kind != "floor":
			sm.set_shader_parameter("patch_k", float(p2[2]))
	if kind in ["floor", "hall"] and "--hangar-tiling=1" in OS.get_cmdline_user_args():
		sm.set_shader_parameter("tiling", 1)  # (the earlier tiling, for a before/after still)
	match kind:
		"floor":
			sm.set_shader_parameter("signs", load("res://assets/seawall/launch_tubes_signs.png"))
			sm.set_shader_parameter("spot_d", SPOT_D)
			sm.set_shader_parameter("row2_d", ROW2_D)
			sm.set_shader_parameter("defl_d", DEFL_D)
			sm.set_shader_parameter("defl_len", DEFL_LEN)
			sm.set_shader_parameter("track_in", TRACK_IN)
			sm.set_shader_parameter("track_out", TRACK_OUT)
			sm.set_shader_parameter("lip_z", LIP_Z)
		"portal", "rock":
			sm.set_shader_parameter("rock", 1.0 if kind == "rock" else 0.0)
			sm.set_shader_parameter("strata", 1.0 if "--cliff-strata" in OS.get_cmdline_user_args() else 0.0)  # (a trial: OFF by default)
			sm.set_shader_parameter("top_y", FRAME_T)
			# (the rock's mapping as the ground's: along the contour, up the face: shaders/terrain_pl.gdshader)
			var dn := Vector2(out_dir().x, out_dir().z)
			var tang := Vector2(-dn.y, dn.x)
			var xw := Vector3(global_basis.x.x, 0.0, global_basis.x.z)
			sm.set_shader_parameter("suv0", Vector3(Vector2(SeawallSite.tube_o.x, SeawallSite.tube_o.z).dot(tang), Vector2(xw.x, xw.z).dot(tang), SeawallSite.tube_o.y))
			_portal_mats.append(sm)
		_:
			sm.set_shader_parameter("macro", float(sp[4]))
			sm.set_shader_parameter("grime", float(sp[5]))
			sm.set_shader_parameter("dado", float(sp[6]))
			sm.set_shader_parameter("glow", float(sp[7]))
			sm.set_shader_parameter("lit_k", 0.0 if kind == "part" else 1.0)
			sm.set_shader_parameter("haze_k", 0.0 if kind == "part" else 1.0)
			sm.set_shader_parameter("jumble", 1.0 if key in ["wall", "panel", "ceil", "beam"] else 0.0)
			sm.set_shader_parameter("flat_l", 0.5)
	if kind in ["floor", "hall"]:
		_hall_mats.append(sm)
	_mats[key] = sm
	return sm


## Yellow and black warning stripes: a small texture made here.
func _haz_tex() -> Texture2D:
	if _haz == null:
		var im := Image.create(64, 64, true, Image.FORMAT_RGB8)
		for y in 64:
			for x in 64:
				im.set_pixel(x, y, Color(0.93, 0.72, 0.1) if ((x + y) / 16) % 2 == 0 else Color(0.07, 0.07, 0.08))
		im.generate_mipmaps()
		_haz = ImageTexture.create_from_image(im)
	return _haz


## THE GROUND CREW'S KIT (the Developer 2026-12-09, "ambience"): a 1998 JSDF hangar's vehicles and gear, few and parked out of
## the way, all along the walls and the back wall, clear of the lanes, the deflectors and the machines' walk from the second
## row to the plates (|x| < 54 kept clear): two fuel bowsers and a crew truck (the army's own trucks, AllyMeshes, drawn in the
## hall's light), a tow tug and a cart by the back wall, a forklift with a pallet, hose reels, drums and crates. The
## vehicles' roof lights blink amber through the alarm (set_seq). All merged into the hall's meshes: a few draw calls.
func _dressing() -> void:
	var am = load("res://scripts/ally_meshes.gd")
	var fuel: Mesh = am.build("supply_fuel")["hull"]
	var truck: Mesh = am.build("truck")["hull"]
	for v in [[fuel, Vector3(58.7, 0.0, 26.0), 0.0], [fuel, Vector3(-58.7, 0.0, 131.0), PI], [truck, Vector3(58.7, 0.0, 142.0), 0.0]]:
		var xf := Transform3D(Basis(Vector3.UP, float(v[2])), v[1])
		var top := _mesh_in("veh", v[0], xf)
		_lathe("dsteel", xf * (top + Vector3(0.0, -0.02, 0.0)), Vector3.UP, [[0.17, 0.0], [0.17, 0.08]], 8, Color(0.4, 0.4, 0.4))
		_lathe("vbcn", xf * (top + Vector3(0.0, 0.06, 0.0)), Vector3.UP, [[0.13, 0.0], [0.13, 0.16], [0.07, 0.24], [0.0, 0.26]], 8)
	# hose reels on the wall behind the first bowser, a hose run down to the floor
	for z in [33.5, 36.0]:
		_box("dsteel", HW - 1.2, HW, 0.0, 2.1, z - 0.6, z + 0.6, Color(0.6, 0.6, 0.6), "rb")
		_lathe("yellow", Vector3(HW - 1.25, 1.35, z), Vector3.LEFT, [[0.0, 0.0], [0.62, 0.0], [0.62, 0.06], [0.3, 0.06], [0.3, 0.5], [0.62, 0.5], [0.62, 0.56], [0.0, 0.56]], 12, Color(0.9, 0.9, 0.9))
		_lathe("veh", Vector3(HW - 1.37, 1.35, z), Vector3.LEFT, [[0.5, 0.0], [0.5, 0.32]], 12, Color(0.25, 0.25, 0.25))
	_yard_lift(-HW + 3.2, 70.0)
	# drums on pallets and stacked crates along the -x wall, near the mouth
	for i in 6:
		var dx := -HW + 1.0 + (i % 2) * 0.75
		var dz := 41.0 + (i / 2) * 0.75
		_lathe("steel", Vector3(dx, 0.12, dz), Vector3.UP, [[0.3, 0.0], [0.3, 0.88], [0.27, 0.9], [0.0, 0.9]], 10, Color(0.42, 0.5, 0.38) if i != 3 else Color(0.85, 0.5, 0.2))
	_box("steel", -HW + 0.5, -HW + 2.3, 0.0, 0.12, 40.5, 43.3, Color(0.7, 0.6, 0.45), "b")
	for c in [[46.0, 0.0, 1.2], [47.4, 0.0, 1.2], [46.0, 1.2, 1.0], [49.2, 0.0, 0.9]]:
		_box("steel", -HW + 0.4, -HW + 0.4 + float(c[2]) * 1.4, float(c[1]), float(c[1]) + float(c[2]), float(c[0]), float(c[0]) + float(c[2]) * 1.1, Color(0.55, 0.6, 0.45), "b")
	_yard_train(-22.0, LEN - 4.0)


# Static ground equipment. Same five hall batches, world-space paint and existing beacon circuit.
func _yard_wheel(p: Vector3, axis: Vector3, r: float, width: float) -> void:
	_lathe("veh", p, axis, [[r * 0.88, 0.0], [r, width * 0.23], [r, width * 0.80], [r * 0.86, width]], 10, Color(0.115, 0.122, 0.128))
	_lathe("steel", p + axis * (width - 0.015), axis, [[r * 0.57, 0.0], [r * 0.52, 0.042]], 10, Color(0.80, 0.79, 0.69))
	_lathe("dsteel", p + axis * (width + 0.021), axis, [[r * 0.25, 0.0], [r * 0.25, 0.061]], 6, Color(0.43, 0.48, 0.5))


func _yard_case(x: float, y: float, z: float, w: float, h: float, d: float) -> void:
	var paint := Color(0.52, 0.60, 0.43)
	var strap := Color(0.28, 0.33, 0.27)
	_box("steel", x-w, x+w, y, y+h-0.12, z-d, z+d, paint, "bt")
	_box("steel", x-w-0.02, x+w+0.02, y+h-0.12, y+h, z-d-0.02, z+d+0.02, Color(0.69, 0.73, 0.55), "b")
	for sign_x in [-1.0, 1.0]:
		var sx: float = x + w*0.66*sign_x
		_box("veh", sx-0.04, sx+0.04, y+h, y+h+0.072, z-d-0.095, z+d+0.095, strap, "b")
		_box("veh", sx-0.04, sx+0.04, y, y+h, z-d-0.095, z-d, strap, "btk")
		_box("veh", sx-0.04, sx+0.04, y, y+h, z+d, z+d+0.095, strap, "btf")
		_box("dsteel", sx-0.10, sx+0.10, y+h-0.21, y+h-0.103, z-d-0.17, z-d-0.08, Color(0.82, 0.8, 0.7), "k")


func _yard_lift(x: float, z: float) -> void:
	var iron := Color(0.38, 0.43, 0.47)
	var black := Color(0.14, 0.16, 0.17)
	var trim := Color(0.73, 0.78, 0.76)
	_box("dsteel",x-0.55,x+0.55,0.15,0.49,z-1.11,z+1.39,iron)
	_box("yellow",x-0.57,x+0.57,0.49,0.93,z+0.14,z+1.39,Color.WHITE,"b")
	_box("yellow",x-0.50,x+0.50,0.51,1.10,z-0.94,z-0.58,Color.WHITE,"b")
	_box("dsteel",x-0.54,x+0.54,0.34,0.87,z+1.39,z+1.60,iron,"f")
	for j in 3:
		_box("veh",x-0.33,x+0.33,0.43+j*0.14,0.495+j*0.14,z+1.60,z+1.69,black,"f")
	_box("veh",x-0.30,x+0.30,0.93,1.05,z+0.17,z+0.74,black,"b")
	_box("veh",x-0.285,x+0.285,1.05,1.60,z+0.62,z+0.75,black,"b")
	_tube("dsteel",Vector3(x,0.96,z-0.67),Vector3(x,1.24,z-0.29),0.044,iron)
	_lathe("veh",Vector3(x,1.25,z-0.29),Vector3(0,0.82,0.57),[[0.18,0.0],[0.18,0.045]],8,black)
	for side in [-1.0,1.0]:
		var a: float = x + side * 0.49
		var axis := Vector3(side,0,0)
		_yard_wheel(Vector3(a,0.34,z-0.76),axis,0.34,0.23)
		_yard_wheel(Vector3(a,0.285,z+1.02),axis,0.285,0.205)
		_box("yellow",a-0.18,a+0.18,0.69,0.79,z-1.10,z-0.39,Color.WHITE,"b")
		_box("dsteel",a-0.147,a+0.147,0.24,0.32,z-0.27,z+0.08,iron)
		_box("dsteel",a-0.045,a+0.045,0.79,2.23,z-0.52,z-0.43,iron,"tb")
		_box("dsteel",a-0.045,a+0.045,0.93,2.23,z+0.90,z+0.99,iron,"tb")
		_box("yellow",a-0.082,a+0.082,2.23,2.36,z-0.60,z+1.06,Color.WHITE)
		var m: float = x + side * 0.41
		_box("dsteel",m-0.071,m+0.071,0.10,2.60,z-1.30,z-1.125,iron)
		_tube("steel",Vector3(m-0.14*side,0.29,z-1.19),Vector3(m-0.14*side,2.48,z-1.19),0.044,trim)
		var f: float = x + 0.30*side
		_box("dsteel",f-0.067,f+0.067,0.095,0.17,z-2.5,z-1.31,iron)
		_box("dsteel",f-0.067,f+0.067,0.17,0.98,z-1.39,z-1.27,iron,"b")
		_box("steel",m-0.08,m+0.08,2.06,2.20,z-0.705,z-0.53,trim)
	for j in 4:
		var rz := z-0.59+j*0.49
		_box("dsteel",x-0.408,x+0.408,2.245,2.331,rz,rz+0.13,iron,"lr")
	_box("dsteel",x-0.34,x+0.34,2.42,2.57,z-1.276,z-1.153,iron,"lr")
	_box("dsteel",x-0.34,x+0.34,0.50,0.72,z-1.30,z-1.20,iron,"lr")
	_lathe("vbcn",Vector3(x,2.33,z+0.945),Vector3.UP,[[0.089,0.0],[0.085,0.12],[0.05,0.17]],8)
	_box("steel",x-0.6,x+0.6,0.17,0.30,z-2.60,z-1.41,Color(0.73,0.60,0.41),"b")
	_yard_case(x,0.30,z-2.01,0.52,0.76,0.465)


func _yard_train(x: float, z: float) -> void:
	var iron := Color(0.38,0.43,0.46)
	var black := Color(0.15,0.16,0.18)
	var trim := Color(0.76,0.77,0.72)
	var deck := Color(0.48,0.56,0.48)
	_box("dsteel",x-1.70,x+1.70,0.27,0.62,z-0.84,z+0.84,iron)
	_box("yellow",x-1.65,x+1.65,0.62,0.94,z-0.88,z+0.88,Color.WHITE,"b")
	_box("yellow",x-1.65,x-0.44,0.94,1.17,z-0.80,z+0.80,Color.WHITE,"b")
	_box("yellow",x+0.78,x+1.66,0.94,1.26,z-0.83,z+0.83,Color.WHITE,"b")
	_box("dsteel",x+1.70,x+1.80,0.35,0.57,z-1.02,z+1.02,iron,"l")
	_box("dsteel",x-1.79,x-1.70,0.35,0.57,z-1.02,z+1.02,iron,"r")
	_box("veh",x+1.67,x+1.75,0.76,1.15,z-0.45,z+0.45,black,"l")
	for j in 3:
		_box("steel",x+1.76,x+1.84,0.81+0.115*j,0.852+0.115*j,z-0.42,z+0.42,iron,"l")
	for s in [-1.0,1.0]:
		var a: float = z+s*0.80
		for wx in [-1.10,1.10]:
			_yard_wheel(Vector3(x+wx,0.4,a),Vector3(0,0,s),0.4,0.305)
			_box("yellow",x+wx-0.46,x+wx+0.46,0.855,1.023,a-0.27,a+0.27,Color.WHITE,"b")
		var seat: float = z+s*0.38
		_box("veh",x-0.33,x+0.18,0.94,1.095,seat-0.27,seat+0.27,black,"b")
		_box("veh",x-0.32,x-0.20,1.095,1.59,seat-0.258,seat+0.258,black,"b")
		_box("steel",x+1.67,x+1.79,0.91,1.10,z+s*0.64-0.108,z+s*0.64+0.108,Color.WHITE,"l")
		_box("veh",x-1.734,x-1.66,0.69,0.82,z+s*0.65-0.098,z+s*0.65+0.098,Color(0.92,0.13,0.065),"r")
		_box("dsteel",x-0.40,x+0.40,0.34,0.43,a-0.24,a+0.24,iron)
	_tube("dsteel",Vector3(x+0.92,1.19,z+0.38),Vector3(x+0.51,1.41,z+0.38),0.04,iron)
	_lathe("veh",Vector3(x+0.51,1.41,z+0.38),Vector3(-0.60,0.8,0),[[0.19,0.0],[0.19,0.05]],10,black)
	_tube("dsteel",Vector3(x-0.61,1.17,z-0.69),Vector3(x-0.61,1.75,z-0.69),0.061,iron)
	_lathe("vbcn",Vector3(x-0.61,1.75,z-0.69),Vector3.UP,[[0.105,0.0],[0.095,0.155],[0.055,0.204]],8)
	var cart := x-6.0
	_box("steel",cart-2.0,cart+2.0,0.64,0.78,z-0.91,z+0.91,deck)
	_box("dsteel",cart-1.83,cart+1.83,0.41,0.64,z-0.64,z+0.64,iron,"t")
	for s in [-1.0,1.0]:
		var rz: float = z+s*0.86
		for wx in [-1.38,1.38]:
			_yard_wheel(Vector3(cart+wx,0.315,z+s*0.63),Vector3(0,0,s),0.315,0.22)
		for i in 5:
			var px := cart - 1.92 + i*0.96
			_box("steel",px-0.043,px+0.043,0.78,1.125,rz-0.039,rz+0.039,deck,"bt")
		_box("steel",cart-2.0,cart+2.0,1.125,1.205,rz-0.05,rz+0.05,deck)
		_tube("dsteel",Vector3(cart+1.76,0.52,z+s*0.57),Vector3(x-1.94,0.54,z),0.066,iron)
	_box("dsteel",x-2.04,x-1.78,0.42,0.66,z-0.16,z+0.16,iron)
	_yard_case(cart-0.78,0.78,z,0.77,0.91,0.62)
	_yard_case(cart+0.91,0.78,z,0.68,0.63,0.55)


## A vehicle's mesh into the hall's mesh for `key`, placed by `xf` (its colours lifted into the hall's range: the army's
## trucks keep theirs dark for their own shader). Returns the top of its cab, in its own frame (for a roof light).
func _mesh_in(key: String, m: Mesh, xf: Transform3D) -> Vector3:
	if not _acc.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc[key] = st0
	var st: SurfaceTool = _acc[key]
	var a: Array = m.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix = a[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = ix if ix != null and (ix as PackedInt32Array).size() > 0 else PackedInt32Array(range(vs.size()))
	var top := Vector3(0.0, -INF, 0.0)
	for v in vs:
		if v.z < -2.2 and v.y > top.y and absf(v.x) < 0.5:
			top = Vector3(0.0, v.y, v.z)
	if top.y == -INF:
		top = Vector3(0.0, m.get_aabb().end.y, 0.0)
	var t := 0
	while t + 2 < order.size():
		for k in 3:
			var i: int = order[t + k]
			st.set_normal((xf.basis * ns[i]).normalized())
			var c: Color = cs[i] if i < cs.size() else Color(0.04, 0.04, 0.03)
			var g := (c.r + c.g + c.b) / 3.0  # (a duller olive drab: under the hall's light the army green read lime)
			st.set_color(Color(minf(lerpf(g, c.r, 0.55) * 4.2, 1.0), minf(lerpf(g, c.g, 0.55) * 4.2, 1.0), minf(lerpf(g, c.b, 0.55) * 4.2, 1.0)))
			st.add_vertex(xf * vs[i])
		t += 3
	return top


## A face into the mesh being gathered for `key` (and into the z-fighting audit's list: _zaudit).
func _face(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	if not _acc.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc[key] = st0
	var st: SurfaceTool = _acc[key]
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)
	if _faces != null:
		var ax := 0 if absf(n.x) > 0.5 else (1 if absf(n.y) > 0.5 else 2)
		var lo: Vector3 = a.min(b).min(c).min(d)
		var hi: Vector3 = a.max(b).max(c).max(d)
		_faces.append([_group, ax, signf(n[ax]), a[ax], lo, hi, key])


## A box of `key`: no UVs (its shader maps it by position), `col` its own tint. `skip`: faces left out, a string of
## "t" top, "b" bottom, "l" -x, "r" +x, "f" -z (toward the mouth), "k" +z: a face that would lie in another's plane.
func _box(key: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col := Color.WHITE, skip := "") -> void:
	if not skip.contains("t"):
		_face(key, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col)
	if not skip.contains("b"):
		_face(key, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col)
	if not skip.contains("l"):
		_face(key, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, col)
	if not skip.contains("r"):
		_face(key, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.RIGHT, col)
	if not skip.contains("f"):
		_face(key, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.FORWARD, col)
	if not skip.contains("k"):
		_face(key, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.BACK, col)


## The inside of a box (a room, a pit): its faces looking in.
func _room(key: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col := Color.WHITE, skip := "") -> void:
	if not skip.contains("t"):
		_face(key, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.DOWN, col)
	if not skip.contains("b"):
		_face(key, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.UP, col)
	if not skip.contains("l"):
		_face(key, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.RIGHT, col)
	if not skip.contains("r"):
		_face(key, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.LEFT, col)
	if not skip.contains("f"):
		_face(key, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.BACK, col)
	if not skip.contains("k"):
		_face(key, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.FORWARD, col)


## An eight-sided pipe of `key` from a to b.
func _tube(key: String, a: Vector3, b: Vector3, r: float, col := Color.WHITE) -> void:
	if not _acc.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc[key] = st0
	var st: SurfaceTool = _acc[key]
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	for i in 8:
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		for q in [[a, n0], [b, n0], [b, n1], [a, n0], [b, n1], [a, n1]]:
			st.set_normal(q[1])
			st.set_color(col)
			st.add_vertex((q[0] as Vector3) + (q[1] as Vector3) * r)


## A turned shape about an axis (a lamp's lens, a beacon's dome, a base): `prof` [[radius, along], ...] from the foot `a`
## along `ax`, `sides` round, smooth normals, its ends capped where the radius isn't 0 (the light fittings: the Developer
## 2026-12-09, "lights are blocky squares").
func _lathe(key: String, a: Vector3, ax: Vector3, prof: Array, sides: int, col := Color.WHITE) -> void:
	if not _acc.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc[key] = st0
	var st: SurfaceTool = _acc[key]
	ax = ax.normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	st.set_color(col)
	for k in prof.size() - 1:
		var r0: float = prof[k][0]
		var h0: float = prof[k][1]
		var r1: float = prof[k + 1][0]
		var h1: float = prof[k + 1][1]
		var slope := Vector2(h1 - h0, -(r1 - r0)).normalized()  # (the profile's outward normal: x radial, y along)
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var d0 := u * cos(a0) + v * sin(a0)
			var d1 := u * cos(a1) + v * sin(a1)
			var p00 := a + ax * h0 + d0 * r0
			var p01 := a + ax * h0 + d1 * r0
			var p10 := a + ax * h1 + d0 * r1
			var p11 := a + ax * h1 + d1 * r1
			var n0 := (d0 * slope.x + ax * slope.y).normalized()
			var n1 := (d1 * slope.x + ax * slope.y).normalized()
			for q in [[p00, n0], [p11, n1], [p10, n0], [p00, n0], [p01, n1], [p11, n1]]:
				st.set_normal(q[1])
				st.add_vertex(q[0])
	for e in [[0, -1.0], [prof.size() - 1, 1.0]]:  # (the caps)
		var rr: float = prof[e[0]][0]
		if rr < 0.001:
			continue
		var c := a + ax * float(prof[e[0]][1])
		var nn := ax * float(e[1])
		for i in sides:
			var d0 := u * cos(TAU * i / sides) * rr + v * sin(TAU * i / sides) * rr
			var d1 := u * cos(TAU * (i + 1) / sides) * rr + v * sin(TAU * (i + 1) / sides) * rr
			var tri := [c, c + d1, c + d0] if e[1] > 0.0 else [c, c + d0, c + d1]
			for pt in tri:
				st.set_normal(nn)
				st.add_vertex(pt)


## A board off the tubes' sign sheet (its cell: 0-3 the numbers 01-04, 4 CATAPULT LANE KEEP CLEAR, 5 BLAST AREA, 6 the
## exit), w x h m, its middle at `at`, facing `n` (an axis).
func _sign(cell: int, at: Vector3, w: float, h: float, n: Vector3) -> void:
	var cells := [[40, 86, 394, 492], [418, 86, 757, 492], [781, 86, 1122, 492], [1145, 86, 1495, 492],
		[40, 517, 394, 921], [418, 517, 757, 921], [781, 517, 1122, 921], [1145, 517, 1495, 921]]
	var c: Array = cells[clampi(cell, 0, 7)]
	if not _acc.has("signs"):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		_acc["signs"] = st0
	var st: SurfaceTool = _acc["signs"]
	var right := Vector3.UP.cross(n).normalized()
	var p := [at - right * w * 0.5 + Vector3.UP * h * 0.5, at + right * w * 0.5 + Vector3.UP * h * 0.5, at + right * w * 0.5 - Vector3.UP * h * 0.5, at - right * w * 0.5 - Vector3.UP * h * 0.5]
	var uv := [Vector2(c[0], c[1]), Vector2(c[2], c[1]), Vector2(c[2], c[3]), Vector2(c[0], c[3])]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_uv((uv[i] as Vector2) / 1536.0)
		st.add_vertex(p[i])


## What's been gathered, as one MeshInstance3D a material under `parent`.
func _flush(parent: Node3D) -> Dictionary:
	var out := {}
	for key in _acc:
		var st: SurfaceTool = _acc[key]
		var mi := MeshInstance3D.new()
		mi.name = String(key)
		mi.mesh = st.commit()
		if String(key) == "signs":
			var sg := StandardMaterial3D.new()
			sg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sg.albedo_texture = load("res://assets/seawall/launch_tubes_signs.png")
			sg.albedo_color = Color(0.5, 0.52, 0.55)
			sg.disable_fog = true
			sg.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			mi.material_override = sg
		else:
			mi.material_override = _mat(String(key))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out[String(key)] = mi
	_acc.clear()
	return out


func _make() -> void:
	if "--hangar-zaudit" in OS.get_cmdline_user_args():
		_faces = []
	_group = "hall"
	_make_hall()
	_make_fittings()
	_make_portal()
	_flush(self)
	_make_rock()
	_group = "plate"
	_make_plates()
	_group = "deflector"
	_make_deflectors()
	_make_fx()
	_make_sound()
	_sig = _mat("sig") as ShaderMaterial
	# three shadowless lamps down the hall for the machines in it (the hall itself is lit in its shaders)
	for z in [28.0, 92.0, 148.0]:
		var ol := OmniLight3D.new()
		ol.position = Vector3(0.0, H - 6.0, z)
		ol.omni_range = 105.0
		ol.omni_attenuation = 0.7
		ol.light_color = Color(1.0, 0.96, 0.9)
		ol.light_energy = 2.4
		ol.shadow_enabled = false
		add_child(ol)
	_look_tick()
	if _faces != null:
		_zaudit()
	if _log:
		LogBatch.out("HANGAR built at %s: %.0f x %.0f x %.0f m, spots %.0f m in, the second row %.0f m" % [SeawallSite.tube_o, HW * 2.0, H, LEN, SPOT_D, ROW2_D])


## The shell: ONE floor surface (holes cut for the deflectors' pits; everything painted on it is in its shader), the walls,
## the roof and its beams, the back wall and its door, the lights.
func _make_hall() -> void:
	var px := DEFL_W / 2.0 + PIT_GAP
	var pz0 := DEFL_D - PIT_GAP
	var pz1 := DEFL_D + DEFL_LEN + PIT_GAP
	var up := Vector3.UP
	_face("floor", Vector3(-HW, 0, LIP_Z), Vector3(HW, 0, LIP_Z), Vector3(HW, 0, pz0), Vector3(-HW, 0, pz0), up, Color.WHITE)
	_face("floor", Vector3(-HW, 0, pz1), Vector3(HW, 0, pz1), Vector3(HW, 0, LEN), Vector3(-HW, 0, LEN), up, Color.WHITE)
	var xs: Array = [-HW]
	for k in [3, 2, 1, 0]:
		xs.append(-lane_l(k) - px)
		xs.append(-lane_l(k) + px)
	xs.append(HW)
	for i in range(0, xs.size(), 2):
		_face("floor", Vector3(xs[i], 0, pz0), Vector3(xs[i + 1], 0, pz0), Vector3(xs[i + 1], 0, pz1), Vector3(xs[i], 0, pz1), up, Color.WHITE)
	for k in 4:  # (the pits the deflectors lie in: dark steel, a grating floor)
		var cx := -lane_l(k)
		_room("dsteel", cx - px, cx + px, -PIT_DEEP, 0.0, pz0, pz1, Color(0.5, 0.5, 0.52), "tb")
		_room("grate", cx - px, cx + px, -PIT_DEEP, 0.0, pz0, pz1, Color(0.6, 0.6, 0.62), "tlrfk")
	# the walls (from the portal frame's back), the roof, the back
	_room("wall", -HW, HW, 0.0, H, FRAME_Z1, LEN, Color.WHITE, "tbfk")
	_room("ceil", -HW, HW, 0.0, H, FRAME_Z1, LEN, Color.WHITE, "blrfk")
	_room("panel", -HW, HW, 0.0, H, FRAME_Z1, LEN, Color(0.9, 0.9, 0.9), "tblrf")
	for sx in [-1.0, 1.0]:
		var zp := 24.0
		while zp < LEN - 6.0:  # (the wall's piers)
			_box("beam", minf(sx * (HW - 1.4), sx * HW), maxf(sx * (HW - 1.4), sx * HW), 0.0, H, zp, zp + 5.0, Color(0.95, 0.95, 0.95), "tb" + ("r" if sx > 0.0 else "l"))
			zp += 30.0
		# (the strip lights along each wall on their rail: real fittings, 0.4 m proud)
		_box("dsteel", minf(sx * (HW - 0.3), sx * HW), maxf(sx * (HW - 0.3), sx * HW), 20.9, 21.4, FRAME_Z1 + 1.0, LEN - 2.0, Color(0.8, 0.8, 0.8), "r" if sx > 0.0 else "l")
		var zl := 11.4
		while zl < LEN - 6.0:
			if fposmod(zl + 3.2 - 24.0, 30.0) < 8.2:
				zl += 5.4
				continue  # (none across a pier)
			var lw := fposmod(sin(zl * 12.9898 + sx * 4.1) * 43758.5453, 1.0)  # (one in eight out, a few dim: a hall hard used)
			# (a linear fitting: a steel back box on the rail, a round diffuser along it, end caps)
			var lc := Color(0.08, 0.09, 0.1) if lw < 0.125 else (Color(0.5, 0.5, 0.5) if lw < 0.3 else Color.WHITE)
			_box("dsteel", minf(sx * (HW - 0.42), sx * (HW - 0.3)), maxf(sx * (HW - 0.42), sx * (HW - 0.3)), 21.55, 22.55, zl, zl + 3.2, Color(0.75, 0.75, 0.75), "r" if sx > 0.0 else "l")
			_lathe("lamp_c", Vector3(sx * (HW - 0.62), 22.05, zl + 0.18), Vector3.BACK, [[0.24, 0.0], [0.24, 2.84]], 10, lc)
			for ze in [zl, zl + 3.02]:
				_box("dsteel", minf(sx * (HW - 0.9), sx * (HW - 0.42)), maxf(sx * (HW - 0.9), sx * (HW - 0.42)), 21.75, 22.35, ze, ze + 0.18, Color(0.7, 0.7, 0.7))
			zl += 5.4
	var zb := 15.0
	while zb < LEN - 4.0:  # (the roof's beams)
		_box("beam", -HW, HW, H - 1.8, H, zb, zb + 2.2, Color(0.9, 0.9, 0.9), "tlr")
		zb += 15.0
	# the roof's strip lights, a pair along each lane, in dark housings
	for k in 4:
		var cx := -lane_l(k)
		var zc := 7.6
		while zc < LEN - 8.0:
			for dx in [-6.0, 6.0]:
				# (a long linear fitting between the beams: a steel housing, a round opal diffuser along its belly, end plates.
				# The floor's sheen mirrors these rows: shaders/seawall_hangar_floor.gdshader, keep the two together)
				var cwk := fposmod(sin(zc * 7.233 + (cx + dx) * 3.71) * 43758.5453, 1.0)
				var lc := Color(0.07, 0.07, 0.06) if cwk < 0.12 else (Color(0.55, 0.55, 0.55) if cwk < 0.3 else Color.WHITE)
				_box("dsteel", cx + dx - 0.55, cx + dx + 0.55, H - 0.6, H, zc - 4.4, zc + 6.9, Color(0.7, 0.7, 0.7), "t")
				_lathe("lamp_w", Vector3(cx + dx, H - 0.62, zc - 4.15), Vector3.BACK, [[0.4, 0.0], [0.4, 10.8]], 10, lc)
				for ze in [zc - 4.4, zc + 6.65]:
					_box("dsteel", cx + dx - 0.5, cx + dx + 0.5, H - 1.02, H - 0.6, ze, ze + 0.25, Color(0.6, 0.6, 0.6), "t")
			zc += 15.0
		# the lane's signal lamp and its number board, hung from the beam ahead of the spot
		_box("dsteel", cx - 3.4, cx + 3.4, H - 3.6, H - 1.8, 60.5, 61.7, Color(0.6, 0.6, 0.6), "t")
		_box("sig", cx - 2.8, cx - 0.4, H - 3.35, H - 2.05, 61.7, 62.1, Color.WHITE, "f")
		_sign(3 - k, Vector3(cx + 1.6, H - 2.7, 62.0), 2.2, 1.5, Vector3.BACK)
	# the back wall's big door, shut: its leaves 0.8 m proud in a steel frame, a kerb at its foot
	_box("door", -40.0, 40.0, 1.2, 26.0, LEN - 0.8, LEN, Color.WHITE, "k")
	_box("haz", -40.0, 40.0, 0.0, 1.2, LEN - 1.3, LEN, Color.WHITE, "bk")
	_box("dsteel", -42.0, -40.0, 0.0, 28.0, LEN - 1.6, LEN, Color.WHITE, "bk")
	_box("dsteel", 40.0, 42.0, 0.0, 28.0, LEN - 1.6, LEN, Color.WHITE, "bk")
	_box("dsteel", -40.0, 40.0, 26.0, 28.0, LEN - 1.6, LEN, Color.WHITE, "klr")
	_box("dsteel", -0.4, 0.4, 1.2, 26.0, LEN - 1.1, LEN - 0.8, Color(0.6, 0.6, 0.6), "ktb")  # (where the leaves meet)
	# the rails: two a foot track, real steel 0.25 m high on the floor, a stop at the lip
	for k in 4:
		var cx := -lane_l(k)
		for sx in [-1.0, 1.0]:
			for rx in [cx + sx * (TRACK_IN + 0.5), cx + sx * (TRACK_OUT - 0.5)]:
				_box("rail", rx - 0.14, rx + 0.14, 0.0, 0.25, LIP_Z + 1.4, SPOT_D + 5.0, Color.WHITE, "b")
			_box("dsteel", cx + minf(sx * TRACK_IN, sx * TRACK_OUT), cx + maxf(sx * TRACK_IN, sx * TRACK_OUT), 0.0, 0.8, LIP_Z + 0.6, LIP_Z + 1.4, Color(0.9, 0.9, 0.9), "b")


## What says a working launch bay: ducts and a crane under the roof, pipes and trays along the walls, a control room with
## a lit window, doors, signs, service gear against the walls well clear of the lanes.
func _make_fittings() -> void:
	for sx in [-1.0, 1.0]:
		# an air duct under the roof beams, flanged, on hangers
		var dx0 := minf(sx * 50.0, sx * 54.0)
		_box("pipe", dx0, dx0 + 4.0, H - 6.6, H - 3.4, FRAME_Z1 + 2.0, LEN - 6.0, Color(0.8, 0.82, 0.84))
		var zf := 12.0
		while zf < LEN - 8.0:
			_box("pipe", dx0 - 0.3, dx0 + 4.3, H - 6.9, H - 3.1, zf, zf + 0.5, Color(0.6, 0.62, 0.64))
			_box("dsteel", dx0 + 1.8, dx0 + 2.2, H - 3.1, H, zf + 0.05, zf + 0.45, Color(0.6, 0.6, 0.6), "tb")
			zf += 15.0
		# three pipes and a cable tray along the wall on brackets
		var cols := [Color(0.95, 0.72, 0.2), Color(0.75, 0.2, 0.15), Color(0.6, 0.63, 0.66)]
		for i in 3:
			_tube("pipe", Vector3(sx * (HW - 2.1), 8.6 + i * 1.3, FRAME_Z1 + 1.0), Vector3(sx * (HW - 2.1), 8.6 + i * 1.3, LEN - 3.0), 0.42, cols[i])
		_box("grate", minf(sx * (HW - 2.9), sx * (HW - 1.6)), maxf(sx * (HW - 2.9), sx * (HW - 1.6)), 25.0, 25.3, FRAME_Z1 + 1.0, LEN - 3.0)
		var zk := 16.0  # (the brackets: between the piers, never in a pier's face)
		while zk < LEN - 4.0:
			# (a bracket: a plate out from the wall under the three pipes, on a wall plate, so it reads as fixed there)
			_box("pipe", minf(sx * (HW - 2.8), sx * HW), maxf(sx * (HW - 2.8), sx * HW), 7.7, 12.4, zk, zk + 0.35, Color(0.55, 0.57, 0.6), "r" if sx > 0.0 else "l")
			_box("pipe", minf(sx * (HW - 0.25), sx * HW), maxf(sx * (HW - 0.25), sx * HW), 7.1, 12.85, zk - 0.6, zk + 0.95, Color(0.5, 0.52, 0.55), "r" if sx > 0.0 else "l")
			_box("steel", minf(sx * (HW - 3.0), sx * HW), maxf(sx * (HW - 3.0), sx * HW), 24.3, 25.0, zk, zk + 0.35, Color(0.8, 0.8, 0.8), "tr" if sx > 0.0 else "tl")
			zk += 15.0
		# a crane's runway girder under the beams
		_box("dsteel", minf(sx * 30.0, sx * 31.6), maxf(sx * 30.0, sx * 31.6), H - 3.4, H - 1.8, FRAME_Z1 + 0.5, LEN - 2.0, Color(0.85, 0.8, 0.6), "t")
		# two doors, a lamp over each, and the warning boards
		for dz in [40.0, 158.0]:
			_box("door", minf(sx * (HW - 0.35), sx * HW), maxf(sx * (HW - 0.35), sx * HW), 0.0, 5.2, dz, dz + 3.4, Color(0.8, 0.85, 0.9), "b" + ("r" if sx > 0.0 else "l"))
			_box("dsteel", minf(sx * (HW - 0.6), sx * HW), maxf(sx * (HW - 0.6), sx * HW), 5.2, 5.7, dz - 0.4, dz + 3.8, Color(0.8, 0.8, 0.8), "r" if sx > 0.0 else "l")
			# (a bulkhead lamp: a round base on the wall, a glass dome out from it)
			_lathe("dsteel", Vector3(sx * HW, 6.45, dz + 1.7), Vector3(-sx, 0, 0), [[0.42, 0.0], [0.42, 0.14]], 10, Color(0.7, 0.7, 0.7))
			_lathe("lamp_w", Vector3(sx * (HW - 0.14), 6.45, dz + 1.7), Vector3(-sx, 0, 0), [[0.33, 0.0], [0.31, 0.12], [0.24, 0.26], [0.12, 0.34], [0.0, 0.37]], 10)
		_sign(5, Vector3(sx * (HW - 0.3), 12.5, DEFL_D + 4.0 + 12.0), 7.0, 7.0, Vector3(-sx, 0, 0))
		_sign(4, Vector3(sx * (HW - 0.3), 12.5, SPOT_D - 22.0), 7.0, 7.0, Vector3(-sx, 0, 0))
		_sign(6, Vector3(sx * (HW - 0.3), 8.6, 37.0), 3.6, 3.6, Vector3(-sx, 0, 0))
	# the crane: its bridge across the hall at the back, a trolley, the hook's block
	_box("yellow", -30.0, 30.0, H - 6.0, H - 3.4, 176.0, 179.0, Color.WHITE)
	_box("dsteel", 30.0, 31.6, H - 4.4, H - 3.4, 174.5, 180.5, Color.WHITE, "t")
	_box("dsteel", -31.6, -30.0, H - 4.4, H - 3.4, 174.5, 180.5, Color.WHITE, "t")
	_box("dsteel", 6.0, 10.5, H - 7.2, H - 6.0, 175.4, 179.6, Color(0.8, 0.8, 0.8), "t")
	_tube("dsteel", Vector3(8.2, H - 7.2, 177.5), Vector3(8.2, H - 13.0, 177.5), 0.12, Color(0.5, 0.5, 0.5))
	_box("yellow", 7.4, 9.0, H - 14.6, H - 13.0, 176.9, 178.1, Color(0.9, 0.9, 0.9))
	# the control room: a cabin out of the wall on legs, its long window lit
	var cw := HW - 7.0
	_box("panel", cw, HW, 13.0, 21.0, 52.0, 84.0, Color.WHITE, "r")
	_box("win", cw - 0.35, cw, 16.0, 19.6, 54.0, 82.0, Color.WHITE, "r")
	_box("dsteel", cw - 0.6, cw, 15.4, 16.0, 53.4, 82.6, Color.WHITE, "rt")
	_box("dsteel", cw - 0.6, cw, 19.6, 20.2, 53.4, 82.6, Color.WHITE, "rb")
	for wz in [57.5, 61.0, 64.5, 68.0, 71.5, 75.0, 78.5]:
		_box("dsteel", cw - 0.5, cw - 0.35, 16.0, 19.6, wz - 0.2, wz + 0.2, Color.WHITE, "rtb")
	for lz in [54.0, 80.5]:
		_box("beam", cw + 0.4, cw + 1.9, 0.0, 13.0, lz, lz + 1.5, Color(0.9, 0.9, 0.9), "tb")
	_box("grate", cw + 0.2, HW, 12.6, 13.0, 84.0, 96.0, Color.WHITE, "rf")  # (its landing and the stair down the wall)
	for i in 12:
		_box("grate", HW - 2.6, HW, 12.0 - i * 1.0, 12.3 - i * 1.0, 96.0 + i * 1.5, 97.5 + i * 1.5, Color.WHITE, "r")
	# service gear against the other wall, behind the second row: crates, drums, a bottle rack, a tow cart
	var gx := -HW
	_box("door", gx + 0.3, gx + 4.3, 0.0, 3.2, 150.0, 156.0, Color(0.9, 0.95, 1.0), "b")
	_box("door", gx + 0.5, gx + 4.0, 3.2, 6.0, 150.6, 155.2, Color(0.75, 0.8, 0.85), "b")
	_box("steel", gx + 0.4, gx + 4.9, 0.0, 2.8, 157.5, 164.5, Color(0.8, 0.9, 0.85), "b")
	_box("yellow", gx + 0.6, gx + 3.6, 0.0, 2.2, 167.0, 172.0, Color.WHITE, "b")
	_box("dsteel", gx + 1.0, gx + 3.2, 2.2, 3.4, 168.0, 170.2, Color.WHITE, "b")
	for i in 5:
		_tube("pipe", Vector3(gx + 1.2, 0.0, 181.4 + i * 1.1), Vector3(gx + 1.2, 2.9, 181.4 + i * 1.1), 0.45, Color(0.3, 0.5, 0.35) if i % 2 == 0 else Color(0.7, 0.72, 0.75))
	_box("dsteel", gx + 0.3, gx + 2.2, 0.0, 1.6, 180.5, 180.8, Color.WHITE, "b")
	_box("dsteel", gx + 0.3, gx + 2.2, 0.0, 1.6, 186.6, 186.9, Color.WHITE, "b")
	for i in 3:
		_tube("steel", Vector3(gx + 2.0 + i * 1.5, 0.0, 190.5), Vector3(gx + 2.0 + i * 1.5, 2.0, 190.5), 0.62, Color(0.85, 0.5, 0.2))
	_box("door", HW - 5.0, HW - 0.4, 0.0, 3.0, 164.5, 171.5, Color(0.85, 0.9, 0.95), "b")
	_box("steel", HW - 4.4, HW - 0.5, 0.0, 2.4, 181.5, 186.5, Color(0.85, 0.9, 0.88), "b")
	_dressing()
	# the warning beacons' lamps (lit through the alarm, the clearance and the shot: set_seq; their beams and the light they
	# sweep round the hall: _make_fx and the shaders' hg_beacons, which keep the same places)
	for b in beacon_spots():
		var p: Vector3 = b[0]
		if bool(b[2]):  # (on the wall, on a bracket; or on the control cabin's roof)
			var sx := signf(p.x)
			if p.y > 20.0:
				_box("dsteel", p.x - 0.25, p.x + 0.25, 21.0, p.y - 0.55, p.z - 0.25, p.z + 0.25, Color(0.7, 0.7, 0.7), "b")
			else:
				_box("dsteel", minf(sx * (HW - 1.0), sx * HW), maxf(sx * (HW - 1.0), sx * HW), p.y - 0.95, p.y - 0.6, p.z - 0.3, p.z + 0.3, Color(0.7, 0.7, 0.7), "r" if sx > 0.0 else "l")
		else:  # (a post behind the lane's deflector)
			# (a slim round post, the lamp on its top at 3.4 m: a warning beacon, not a fire extinguisher; the Developer 2026-12-09)
			_lathe("dsteel", Vector3(p.x, 0.5, p.z), Vector3.UP, [[0.09, 0.0], [0.09, p.y - 1.05]], 8, Color(0.75, 0.72, 0.5))
			_box("haz", p.x - 0.32, p.x + 0.32, 0.0, 0.5, p.z - 0.32, p.z + 0.32, Color.WHITE, "b")
		# (a rotating beacon: a round base, an amber lens with a domed top, four guard bars round it)
		_lathe("dsteel", Vector3(p.x, p.y - 0.55, p.z), Vector3.UP, [[0.5, 0.0], [0.5, 0.18], [0.42, 0.24]], 12, Color(0.55, 0.55, 0.55))
		_lathe("bcn", Vector3(p.x, p.y - 0.31, p.z), Vector3.UP, [[0.36, 0.0], [0.38, 0.08], [0.38, 0.5], [0.35, 0.7], [0.27, 0.86], [0.14, 0.97], [0.0, 1.0]], 12)
		for ang in [0.4, 2.0, 3.5, 5.1]:
			var cp := p + Vector3(cos(ang) * 0.47, 0.0, sin(ang) * 0.47)
			_box("dsteel", cp.x - 0.035, cp.x + 0.035, p.y - 0.31, p.y + 0.62, cp.z - 0.035, cp.z + 0.035, Color(0.3, 0.3, 0.3), "b")


## The warning beacons: [the lamp's middle (the hall's own frame), its phase, on the wall]. Along both walls every 40 m from 20
## m in (the one by the control cabin on its roof), and either side of each lane behind its deflector's pit. The shaders'
## hg_beacons light the hall from the same places at the same phases (HG_BCN_*): keep the two together.
static func beacon_spots() -> Array:
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for k in 5:
			var y := 22.3 if (sx > 0.0 and k == 1) else 15.5
			out.append([Vector3(sx * 62.6, y, 20.0 + 40.0 * k), k * 1.9 + (0.8 if sx > 0.0 else 0.0), true])
	for kf in 4:
		var cx := 45.0 - 30.0 * kf
		for sx in [-1.0, 1.0]:
			out.append([Vector3(cx + sx * 10.9, 3.4, DEFL_D + DEFL_LEN + 1.6), kf * 2.3 + (1.6 if sx > 0.0 else 0.0) + 0.4, false])
	return out


## The mouth as built: a weathered concrete frame (jambs and a lintel, hazard-striped inside), the floor's lip over the
## drop on corbels, lamps under the lintel. Painted and lit as the ground is (the portal's shader).
func _make_portal() -> void:
	for sx in [-1.0, 1.0]:
		_box("phaz", minf(sx * MOUTH_HW, sx * (MOUTH_HW + 0.7)), maxf(sx * MOUTH_HW, sx * (MOUTH_HW + 0.7)), 0.0, MOUTH_H, FRAME_Z0, FRAME_Z1, Color.WHITE, "b" + ("r" if sx > 0.0 else "l"))
		_box("pconc", minf(sx * (MOUTH_HW + 0.7), sx * FRAME_HW), maxf(sx * (MOUTH_HW + 0.7), sx * FRAME_HW), LIP_Y, FRAME_T, FRAME_Z0, FRAME_Z1, Color.WHITE, "bl" if sx > 0.0 else "br")
		_box("pconc", minf(sx * MOUTH_HW, sx * (MOUTH_HW + 0.7)), maxf(sx * MOUTH_HW, sx * (MOUTH_HW + 0.7)), MOUTH_H, FRAME_T, FRAME_Z0, FRAME_Z1, Color.WHITE, "blr")
	_box("phaz", -MOUTH_HW, MOUTH_HW, MOUTH_H, MOUTH_H + 0.7, FRAME_Z0, FRAME_Z1, Color.WHITE, "tlr")
	_box("pconc", -MOUTH_HW, MOUTH_HW, MOUTH_H + 0.7, FRAME_T, FRAME_Z0, FRAME_Z1, Color.WHITE, "blr")
	# the lip: the floor's slab out past the frame (its top is the floor's own surface), a hazard nose, a wall under it
	_box("pconc", -HW, HW, LIP_Y, 0.0, LIP_Z, FRAME_Z1, Color(0.92, 0.92, 0.92), "tfk")
	_box("phaz", -HW, HW, LIP_Y, 0.0, LIP_Z - 0.8, LIP_Z, Color.WHITE, "k")
	_box("pconc", -FRAME_HW, FRAME_HW, LIP_Y - 4.0, LIP_Y, FRAME_Z0 + 0.4, FRAME_Z1, Color(0.85, 0.85, 0.85), "tk")  # (the wall under the slab)
	# the roof's cap behind the frame, under the hill where it leans back over the lintel (the terrain's cut stops at the
	# frame's top now: TerrainView._zone_params; the hill's own ground comes up through it a few metres back)
	_box("rock", -FRAME_HW, FRAME_HW, H, FRAME_T, FRAME_Z1, FRAME_Z1 + 34.0, Color(0.5, 1.0, 0.5), "bf")  # (rubble and rock over it)
	# lamps under the lintel's outer edge, and the lanes' numbers on its face
	for k in 4:
		var cx := -lane_l(k)
		_box("lamp_w", cx - 5.0, cx + 5.0, MOUTH_H - 0.5, MOUTH_H, FRAME_Z0 + 0.5, FRAME_Z0 + 1.3, Color.WHITE, "t")
		_sign(3 - k, Vector3(cx, MOUTH_H + 3.4, FRAME_Z0 - 0.3), 4.6, 3.6, Vector3.FORWARD)


## THE ROCK round the mouth (the Developer 2026-12-06: "tidy up the outside it curently looks very odd and artificial (the
## cliff face)"): the cliff here is near sheer and passes ~11 m behind the mouth line, so the old headwall stood out of it as
## a box with the terrain's rectangular cut round it. In its place a skirt of the hill's own rock: a sheet that follows the
## real ground (read off the heightmap, column by column) and lies just under it out at its edges, swelling out round the
## mouth into an outcrop the frame sits ROCK_REVEAL m back in. It covers the cut whole. No terrain is changed.
func _make_rock() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 87
	var ny := 72
	var x_at := func(i: int) -> float: return -150.5 + 3.5 * i
	var y_at := func(j: int) -> float: return -152.5 + 3.8 * j
	var pts: Array = []
	var cols: Array = []  # (per point: the ground's own normal (world, 0..1) and how much of the collar is there: the shader
	# lights it with the ground's normal at its edge, so the collar's edge and the hillside meet in one tone)
	var prof := PackedFloat32Array()
	prof.resize(131)
	for i in nx:
		var x: float = x_at.call(i)
		for s in 131:  # (the ground's height along this column, from 50 m out in front to 80 m in: 1 m steps)
			var w := world(-50.0 + s, -x)
			prof[s] = Terrain.height(w.x, w.z) - SeawallSite.tube_o.y
		var col: Array = []
		var ccol: Array = []
		var s0 := 0
		for j in ny:
			var y: float = y_at.call(j)
			while s0 < 130 and prof[s0 + 1] < y:  # (the cliff's face at this height: where the ground first rises past it)
				s0 += 1
			var cz := -50.0 + s0 + clampf((y - prof[s0]) / maxf(prof[mini(s0 + 1, 130)] - prof[s0], 0.01), 0.0, 1.0)
			# (how much of the outcrop is here: all of it round the frame, falling away to the sides and above over ROCK_FADE m,
			# its edge ragged, and more slowly down the cliff: a rib of rock under the mouth, not a pad round it)
			var dxo := maxf(absf(x) - (FRAME_HW + 2.0), 0.0)
			var up := maxf(y - (FRAME_T + 3.0), 0.0)
			var down := maxf(LIP_Y - 17.0 - y, 0.0)
			var rag := 0.7 + 0.6 * (0.5 + 0.5 * sin(x * 0.045 + 1.7 * sin(y * 0.031 + 0.6)) * cos(y * 0.052 - 0.9 * sin(x * 0.027)))
			var r := sqrt(dxo * dxo + up * up * 1.6 + down * down * 0.5) / rag  # (over the lintel a brow leaning back to the face)
			var b := 1.0 - smoothstep(0.0, ROCK_FADE, r)
			b = b * b * (3.0 - 2.0 * b)
			var n := _rock_noise(x, y)
			n = lerpf(n, snappedf(n, 0.45), 0.7)  # (broken into steps: ledges and blocks, not a swelling)
			var z := lerpf(cz + ROCK_UNDER, minf(ROCK_Z, cz - 1.0), b) + n * (0.5 + 3.8 * b)
			col.append(Vector3(x, y, z))
			var wp := world(cz, -x)
			var gn := Vector3(Terrain.height(wp.x - 16.0, wp.z) - Terrain.height(wp.x + 16.0, wp.z), 32.0, Terrain.height(wp.x, wp.z - 16.0) - Terrain.height(wp.x, wp.z + 16.0)).normalized()  # (at the ground mesh's own scale)
			ccol.append(Color(gn.x * 0.5 + 0.5, gn.y * 0.5 + 0.5, gn.z * 0.5 + 0.5, b))
		pts.append(col)
		cols.append(ccol)
	# the hole for the frame, on the grid's own lines; its rim's reveal runs back to behind the frame's face
	var hi0 := 23  # x = -70
	var hi1 := 63  # x = 70
	var hj0 := 39  # y = -4.3 (under the lip's slab)
	var hj1 := 51  # y = 41.3
	for i in range(hi0, hi1 + 1):
		for j in range(hj0, hj1 + 1):
			if i == hi0 or i == hi1 or j == hj0 or j == hj1:
				(pts[i] as Array)[j] = Vector3((pts[i][j] as Vector3).x, (pts[i][j] as Vector3).y, minf((pts[i][j] as Vector3).z, ROCK_Z + 1.2))
	for i in nx - 1:
		for j in ny - 1:
			if i >= hi0 and i < hi1 and j >= hj0 and j < hj1:
				continue
			var q4 := [[i, j], [i + 1, j + 1], [i, j + 1], [i, j], [i + 1, j], [i + 1, j + 1]]
			for ij in q4:
				st.set_color(cols[ij[0]][ij[1]])
				st.add_vertex(pts[ij[0]][ij[1]])
	var back := FRAME_Z0 + 2.0
	st.set_color(Color(0.5, 0.0, 0.5, 1.0))  # (the reveal: in the recess, out of the sun: lit by the sky only)
	for i in range(hi0, hi1):  # (the reveal's sill and head)
		for q in [[pts[i][hj0], pts[i + 1][hj0], true], [pts[i][hj1], pts[i + 1][hj1], false]]:
			var a: Vector3 = q[0]
			var b2: Vector3 = q[1]
			var a2 := Vector3(a.x, a.y, back)
			var b3 := Vector3(b2.x, b2.y, back)
			for v in ([a, b2, b3, a, b3, a2] if bool(q[2]) else [a, b3, b2, a, a2, b3]):
				st.add_vertex(v)
	for j in range(hj0, hj1):  # (its two sides)
		for q in [[pts[hi0][j], pts[hi0][j + 1], false], [pts[hi1][j], pts[hi1][j + 1], true]]:
			var a: Vector3 = q[0]
			var b2: Vector3 = q[1]
			var a2 := Vector3(a.x, a.y, back)
			var b3 := Vector3(b2.x, b2.y, back)
			for v in ([a, b2, b3, a, b3, a2] if bool(q[2]) else [a, b3, b2, a, a2, b3]):
				st.add_vertex(v)
	st.generate_normals()  # (each face its own: the rock's planes catch the light one by one, as a cliff's)
	var mi := MeshInstance3D.new()
	mi.name = "rock"
	mi.mesh = st.commit()
	mi.material_override = _mat("rock")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## The rock's own roughness: broad swells and blocky ledges, -1..1 (a fixed pattern: the same outcrop every time).
func _rock_noise(x: float, y: float) -> float:
	var a := sin(x * 0.071 + 1.3 * sin(y * 0.043)) * cos(y * 0.089 + 1.1 * sin(x * 0.037))
	var b := sin(x * 0.19 + y * 0.11 + 2.0) * sin(y * 0.23 - x * 0.07)
	var led := absf(fposmod(y * 0.11 + 0.6 * sin(x * 0.05), 1.0) - 0.5) * 2.0  # (ledges: level bands, wavering)
	var gul := sin(x * 0.21 + 1.6 * sin(y * 0.017))  # (gullies: running down the face)
	return clampf(0.45 * a + 0.25 * b + 0.25 * (led - 0.5) + 0.3 * gul, -1.0, 1.0)


## The catapults' plates: a steel shoe on each foot track, a toe stop and heel cheeks, a hazard-striped heel.
func _make_plates() -> void:
	var hw := PLATE_W / 2.0
	var hl := PLATE_L / 2.0
	_box("move_dark", -hw, hw, 0.05, PLATE_TOP, -hl, hl - 0.5, Color(0.9, 0.9, 0.95))
	_box("move_haz", -hw, hw, 0.05, PLATE_TOP, hl - 0.5, hl, Color.WHITE, "f")
	_box("move_steel", -hw, hw, PLATE_TOP, PLATE_TOP + 0.55, -hl, -hl + 0.5, Color.WHITE, "b")
	_box("move_steel", -hw, -hw + 0.3, PLATE_TOP, PLATE_TOP + 0.4, hl - 1.9, hl - 0.5, Color.WHITE, "b")
	_box("move_steel", hw - 0.3, hw, PLATE_TOP, PLATE_TOP + 0.4, hl - 1.9, hl - 0.5, Color.WHITE, "b")
	var tpl := Node3D.new()
	_flush(tpl)
	for k in 4:
		var pair: Array = []
		for sx in [-1.0, 1.0]:
			var pn := tpl.duplicate() as Node3D
			pn.position = Vector3(-lane_l(k) + sx * STANCE, 0.0, SPOT_D)
			pn.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (placed each drawn frame: _process)
			add_child(pn)
			pair.append(pn)
		_plates.append(pair)
	tpl.free()


## The blast deflectors: a panel hinged at its edge nearest the spot, lying flush in its pit; ribbed underneath; two rams
## from the pit's floor push it up. Its face glows after a launch (the shader's `heat`, set per panel).
func _make_deflectors() -> void:
	var hw := DEFL_W / 2.0
	_box("move_dark", -hw, hw, -0.25, 0.0, 0.0, DEFL_LEN - 0.9, Color(0.75, 0.75, 0.8), "bk")
	_box("move_haz", -hw, hw, -0.25, 0.0, DEFL_LEN - 0.9, DEFL_LEN, Color.WHITE, "bf")
	_box("move_green", -hw, hw, -0.5, -0.25, 0.0, DEFL_LEN, Color.WHITE, "t")
	for i in 7:
		var rx := -hw + 0.3 + i * (DEFL_W - 1.1) / 6.0
		_box("move_green", rx, rx + 0.5, -1.15, -0.5, 0.3, DEFL_LEN - 0.3, Color(1.25, 1.25, 1.25), "t")
	for j in 4:
		var rz := 1.2 + j * (DEFL_LEN - 2.9) / 3.0
		_box("move_green", -hw + 0.55, hw - 0.55, -0.85, -0.5, rz, rz + 0.5, Color(1.1, 1.1, 1.1), "t")
	var dtp := Node3D.new()
	var parts := _flush(dtp)
	_group = "ram"
	_tube("move_steel", Vector3.ZERO, Vector3(0, 0, 1), 0.32, Color(1.3, 1.3, 1.35))
	var rtp := Node3D.new()
	_flush(rtp)
	_group = "deflector"
	for k in 4:
		var hn := dtp.duplicate() as Node3D
		hn.position = Vector3(-lane_l(k), 0.0, DEFL_D)
		add_child(hn)
		_defl.append(hn)
		_defl_face.append(hn.get_node_or_null("move_dark"))
		for sx in [-1.0, 1.0]:
			var rn := rtp.duplicate() as Node3D
			add_child(rn)
			_rams.append([rn, Vector3(-lane_l(k) + sx * 5.2, -PIT_DEEP + 0.1, DEFL_D + 9.6), Vector3(sx * 5.2, -1.15, 5.6), hn])
	dtp.free()
	rtp.free()
	if parts.is_empty():
		return
	_defl_pose(0.0)


## The deflectors at k (0 flat .. 1 raised), and their rams run out to them.
func _defl_pose(k: float) -> void:
	var e := k * k * (3.0 - 2.0 * k)
	for hn in _defl:
		(hn as Node3D).rotation.x = -DEFL_UP * e
	for r in _rams:
		var rn: Node3D = r[0]
		var a: Vector3 = r[1]
		var b: Vector3 = (r[3] as Node3D).transform * (r[2] as Vector3)
		var d := b - a
		var zax := d.normalized()
		var xax := Vector3.RIGHT
		var yax := zax.cross(xax).normalized()
		rn.transform = Transform3D(Basis(xax, yax, zax * d.length()), a)


## The air: the day's shaft through the mouth, the warning beacons, the steam a launch leaves. All scaled by the graphics
## knobs (LIGHT SHAFTS off: no shaft, no beacon beams; PARTICLES: the steam's count, none at the lowest).
func _make_fx() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:  # (sheets of lit haze, each from the mouth down to the floor, one under another)
		var y0 := MOUTH_H - 1.0 - 6.0 * i
		var z1 := 78.0 - 15.0 * i
		var a := Vector3(-MOUTH_HW, y0, -8.0 - 2.0 * i)
		var b := Vector3(MOUTH_HW, y0, -8.0 - 2.0 * i)
		var slope := y0 / (z1 + 8.0)
		var c := Vector3(MOUTH_HW, 0.3, z1)
		var d := Vector3(-MOUTH_HW, 0.3, z1)
		var n := Vector3(0.0, 1.0, slope).normalized()
		for v in [a, b, c, a, c, d]:
			st.set_normal(n)
			st.add_vertex(v)
	_shaft = MeshInstance3D.new()
	_shaft.name = "shaft"
	_shaft.mesh = st.commit()
	var shm := ShaderMaterial.new()
	shm.shader = SH_FX
	shm.set_shader_parameter("kind", 0)
	shm.set_shader_parameter("strength", 0.1)
	_shaft.material_override = shm
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shaft)
	# the beacons' beams: two turning from each lamp (beacon_spots: on the walls and at the lanes), one MultiMesh, each lamp's
	# phase its custom data; shown through the alarm, the clearance and the shot with LIGHT SHAFTS on (the lamps themselves and
	# the light they sweep over the hall are the hall's own: the "bcn" material and hg_beacons, on whatever the knobs)
	var bt := SurfaceTool.new()
	bt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sgn in [-1.0, 1.0]:
		for plane in 2:
			var up := Vector3(0, 0.3, 0) if plane == 0 else Vector3(0, 0, 0)  # (thin at the lens, fanning out)
			var side := Vector3(0, 0, 0.3) if plane == 1 else Vector3(0, 0, 0)
			var e := Vector3(sgn * 17.0, 0, 0)  # (a lamp's glare turning: reaching the wall beside it and the floor round it)
			var e0 := Vector3(sgn * 0.42, 0, 0)  # (from the lens's face)
			var q := [[e0 - up - side, Vector2(0, 0)], [e - (up + side) * 13.0, Vector2(1, 0)], [e + (up + side) * 13.0, Vector2(1, 1)], [e0 + up + side, Vector2(0, 1)]]
			for i in [0, 1, 2, 0, 2, 3]:
				bt.set_color(Color(1, 0, 0))
				bt.set_uv(q[i][1])
				bt.set_normal(Vector3.BACK if plane == 0 else Vector3.UP)  # (each sheet's own facing: the shader fades it edge on)
				bt.add_vertex(q[i][0])
	# (no glowing head: the lamp's own lens is the glow now, round, in the hall's material)
	var bmesh := bt.commit()
	var bm := ShaderMaterial.new()
	bm.shader = SH_FX
	bm.set_shader_parameter("kind", 1)
	bm.set_shader_parameter("tint", Color(1.0, 0.45, 0.06))
	bm.set_shader_parameter("strength", 0.8)
	var spots := beacon_spots()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = bmesh
	mm.instance_count = spots.size()
	for i in spots.size():
		var on_wall := bool(spots[i][2])
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (1.0 if on_wall else 0.55)), spots[i][0]))
		mm.set_instance_custom_data(i, Color(float(spots[i][1]), 0.0, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "beacons"
	mmi.multimesh = mm
	mmi.material_override = bm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	_beacons = mmi
	add_child(_beacons)
	# the steam: a few puffs a lane, let go while a launch's blast is on, drifting on along the floor
	var pk := float(Game.gfx("particles"))
	if pk > 0.25:
		var qm := QuadMesh.new()
		qm.size = Vector2(2.0, 2.0)
		var sm := ShaderMaterial.new()
		sm.shader = SH_STEAM
		qm.material = sm
		for k in 4:
			var pm := ParticleProcessMaterial.new()
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
			pm.emission_box_extents = Vector3(6.5, 0.6, 9.0)
			pm.direction = Vector3(0.0, 0.25, -1.0)
			pm.spread = 75.0
			pm.initial_velocity_min = 1.5
			pm.initial_velocity_max = 7.0
			pm.gravity = Vector3(0.0, 0.5, 0.0)
			pm.damping_min = 0.6
			pm.damping_max = 1.2
			pm.scale_min = 4.5
			pm.scale_max = 9.0
			var cv := Curve.new()
			cv.add_point(Vector2(0.0, 0.5))
			cv.add_point(Vector2(1.0, 1.9))
			var ct := CurveTexture.new()
			ct.curve = cv
			pm.scale_curve = ct
			var gp := GPUParticles3D.new()
			gp.name = "steam%d" % k
			gp.process_material = pm
			gp.draw_pass_1 = qm
			gp.amount = maxi(int(30.0 * pk), 6)
			gp.lifetime = 6.0
			gp.randomness = 0.6
			gp.one_shot = true
			gp.explosiveness = 0.7  # (let go over the launch's two seconds, then drifting)
			gp.emitting = false
			gp.position = Vector3(-lane_l(k), 1.2, (SPOT_D + DEFL_D) * 0.5 + 1.0)
			gp.visibility_aabb = AABB(Vector3(-40, -3, -60), Vector3(80, 34, 110))
			gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(gp)
			_steam.append(gp)


## The hall's own sounds, from what the project has: its room tone (the carrier hangar's) and the wind at the mouth (two
## loops, heard while the local pilot's inside, set twice a second), the klaxon; the deflectors' rams (rs_servo), the clank
## as they seat (popup_clank), the steam after a launch (carrier_steam): Sfx one-shots from _physics_process / _riders.
func _make_sound() -> void:
	_klaxon = _loop("res://audio/sfx/carrier_klaxon_1.mp3", -11.0)
	_tone = _loop("res://audio/sfx/carrier_hangar_amb_1.mp3", -60.0)
	_wind = _loop("res://audio/sfx/fs_wind.mp3", -60.0)


func _loop(path: String, db: float) -> AudioStreamPlayer:
	var pl := AudioStreamPlayer.new()
	var ks = load(path) if ResourceLoader.exists(path) else null
	if ks is AudioStreamMP3:
		ks = (ks as AudioStreamMP3).duplicate()
		ks.loop = true
	elif ks is AudioStreamOggVorbis:
		ks = (ks as AudioStreamOggVorbis).duplicate()
		ks.loop = true
	pl.stream = ks
	pl.volume_db = db
	pl.bus = "World"
	add_child(pl)
	return pl


## Twice a second: the outside's rock and concrete kept in the ground's own light (TerrainView's look: its sun and tint),
## the room tone and the wind by where the local pilot is, the shaft and the beacons by the graphics knobs.
func _look_tick() -> void:
	var sc = get_tree().current_scene if is_inside_tree() else null
	var tv = sc.get("terrain_view") if sc != null else null
	if tv != null and tv.get("_look") is Array and (tv._look as Array).size() >= 2:
		var sd: Vector3 = tv._look[0]
		var tc: Color = tv._look[1]
		for sm in _portal_mats:
			(sm as ShaderMaterial).set_shader_parameter("sun_dir", sd)
			(sm as ShaderMaterial).set_shader_parameter("light_tint", Vector3(tc.r, tc.g, tc.b))
	var shafts := int(Game.gfx("shafts")) > 0
	if _shaft != null:
		_shaft.visible = shafts
	if _mats.has("floor"):
		(_mats["floor"] as ShaderMaterial).set_shader_parameter("sheen", 1.0 if shafts and not "--hangar-nosheen" in OS.get_cmdline_user_args() else 0.0)
	if _beacons != null:
		_beacons.visible = shafts and seq in [1, 3]
	var pl = Game.player
	var d := INF
	if pl != null and is_instance_valid(pl):
		var q := dl(pl.pos)
		if q.x > -60.0 and q.x < LEN and absf(q.y) < HW + 30.0 and absf(pl.pos.y - SeawallSite.tube_o.y) < 80.0:
			d = q.x
	if _tone != null and _tone.stream != null:
		var want := -17.0 if d < INF and d > -FACE else -60.0
		_tone.volume_db = move_toward(_tone.volume_db, want, 9.0)
		if want > -50.0 and not _tone.playing:
			_tone.play()
		elif _tone.volume_db <= -59.0 and _tone.playing:
			_tone.stop()
	if _wind != null and _wind.stream != null:
		var want := lerpf(-13.0, -27.0, clampf(d / 150.0, 0.0, 1.0)) if d < INF else -60.0
		_wind.volume_db = move_toward(_wind.volume_db, want, 9.0)
		if want > -50.0 and not _wind.playing:
			_wind.play()
		elif _wind.volume_db <= -59.0 and _wind.playing:
			_wind.stop()


## --hangar-gpulog (a perf check, windowed): the world view's measured GPU time, A/B'd in one run so the GPU's clocks are
## the same for both: every 90 frames the hall's looks switch between the configurations in --hangar-gpuab (comma list of
## "now": as built, "old": the earlier tiling with no sheen, "nosheen", "nohex": the walls' older 2-fetch tiling, "flat":
## no tiling at all on the walls); 30 frames settle after a switch. Logged (HANGAR GPU) per configuration after 2400 frames.
var _gpulog := "--hangar-gpulog" in OS.get_cmdline_user_args()
var _gpu_n := 0
var _gpu_s := {}


func _gpu_cfgs() -> Array:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--hangar-gpuab="):
			return String(a).trim_prefix("--hangar-gpuab=").split(",")
	return ["now"]


func _gpu_apply(cfg: String) -> void:
	for sm in _hall_mats:
		var m := sm as ShaderMaterial
		var fl := m.shader == SH_FLOOR
		m.set_shader_parameter("tiling", 1 if cfg == "old" or (cfg in ["nohex", "flat"] and not fl) else 2)
		if fl:
			m.set_shader_parameter("sheen", 0.0 if cfg in ["old", "nosheen"] else 1.0)
		elif cfg == "flat":
			m.set_shader_parameter("jumble", 0.0)
		else:
			m.set_shader_parameter("jumble", 1.0 if String(m.resource_name) in ["wall", "panel", "ceil", "beam"] else 0.0)


func _gpu_sample() -> void:
	_gpu_n += 1
	var rid := get_viewport().get_viewport_rid()
	var cfgs := _gpu_cfgs()
	if _gpu_n == 1:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	if _gpu_n < 240:
		return
	var k := (_gpu_n - 240) / 90
	var cfg: String = cfgs[k % cfgs.size()]
	if (_gpu_n - 240) % 90 == 0:
		_gpu_apply(cfg)
	elif (_gpu_n - 240) % 90 > 30:
		if not _gpu_s.has(cfg):
			_gpu_s[cfg] = []
		(_gpu_s[cfg] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	if _gpu_n == 2640:
		for c in _gpu_s:
			var a: Array = (_gpu_s[c] as Array).duplicate()
			a.sort()
			var sum := 0.0
			for v in a:
				sum += float(v)
			print("HANGAR GPU %s: mean %.2f ms  median %.2f ms  (%d frames, %s)" % [c, sum / a.size(), float(a[a.size() / 2]), a.size(), Game.quality_label()])
		_gpu_apply("now")


## THE Z-FIGHTING AUDIT (--hangar-zaudit): every pair of the builder's flat faces that look the same way in planes within
## ZA_NEAR m of each other and overlap (the same part: the hall's fixed faces among themselves, a plate's, a deflector's).
## Each is a fault: one would be drawn through the other at range. The log lists them; none is the pass.
func _zaudit() -> void:
	var n := 0
	var by := {}
	for f in _faces:
		var k := "%s/%d/%d" % [f[0], f[1], int(f[2])]
		if not by.has(k):
			by[k] = []
		(by[k] as Array).append(f)
	for k in by:
		var fs: Array = by[k]
		fs.sort_custom(func(a, b): return float(a[3]) < float(b[3]))
		for i in fs.size():
			for j in range(i + 1, fs.size()):
				if float(fs[j][3]) - float(fs[i][3]) > ZA_NEAR:
					break
				var lo: Vector3 = (fs[i][4] as Vector3).max(fs[j][4] as Vector3)
				var hi: Vector3 = (fs[i][5] as Vector3).min(fs[j][5] as Vector3)
				var ax := int(fs[i][1])
				var u := (ax + 1) % 3
				var v := (ax + 2) % 3
				if hi[u] - lo[u] > 0.02 and hi[v] - lo[v] > 0.02:
					n += 1
					if n <= 40:
						LogBatch.out("HANGAR ZAUDIT pair %d: %s and %s, %s faces %.3f m apart (planes at %.3f / %.3f), overlapping %.2f x %.2f m at %s" % [n, fs[i][6], fs[j][6],
							["x", "y", "z"][ax], float(fs[j][3]) - float(fs[i][3]), float(fs[i][3]), float(fs[j][3]), hi[u] - lo[u], hi[v] - lo[v], (lo + hi) * 0.5])
	LogBatch.out("HANGAR ZAUDIT: %d flat faces, %d pairs facing the same way within %.2f m and overlapping" % [_faces.size(), n, ZA_NEAR])
	_faces = null


## The local pilot's spot painted for them: chevrons up the lane to their plates (in the floor's own shader, theirs alone).
func mark_spot(k: int) -> void:
	(_mat("floor") as ShaderMaterial).set_shader_parameter("my_lane", k)


# --- the sequence ---

## The sequence's step (the story's "hangar_seq"): the lamps, the klaxon, the deflectors.
static func set_seq(mode: int) -> void:
	seq = mode
	var h := current
	if h == null or not is_instance_valid(h):
		return
	if h._klaxon != null:
		if mode in [1, 3] and not h._klaxon.playing:
			h._klaxon.play()
		elif not (mode in [1, 3]):
			h._klaxon.stop()
	for sm in h._hall_mats:
		(sm as ShaderMaterial).set_shader_parameter("alarm", 1.0 if mode in [1, 3] else 0.0)
	if h._beacons != null:
		h._beacons.visible = mode in [1, 3] and int(Game.gfx("shafts")) > 0
	if h._mats.has("bcn"):
		(h._mats["bcn"] as ShaderMaterial).set_shader_parameter("glow", BCN_ON if mode in [1, 3] else BCN_OFF)
		(h._mats["bcn"] as ShaderMaterial).set_shader_parameter("flash", 0.0)  # (they turn, never blink: the Developer 2026-12-09)
	if h._mats.has("vbcn"):  # (the parked vehicles' roof lights: blinking amber through the alarm)
		(h._mats["vbcn"] as ShaderMaterial).set_shader_parameter("glow", 1.6 if mode in [1, 3] else BCN_OFF)
		(h._mats["vbcn"] as ShaderMaterial).set_shader_parameter("flash", 1.0 if mode in [1, 3] else 0.0)
	if h._log:
		LogBatch.out("HANGAR %.1f seq %d (%s)" % [h._mt(), mode, ["quiet", "the alarm: deflectors up", "move up: deflectors down", "clearance: deflectors up", "after"][clampi(mode, 0, 4)]])


func _mt() -> float:
	var sc = get_tree().current_scene
	return float(sc.get("mission_t")) if sc != null and sc.get("mission_t") != null else _t


## Every machine in the world: the local pilot's, the wing's, the other flight's, the guests'.
func _machines() -> Array:
	var out: Array = []
	if Game.player != null and is_instance_valid(Game.player):
		out.append(Game.player)
	for w in Game.wing:
		if is_instance_valid(w):
			out.append(w)
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st != null and st.get("ss") != null and st.ss.other != null:
		for w in st.ss.other.pilots:
			if is_instance_valid(w) and not (w in out):
				out.append(w)
	return out


func _name(mc) -> String:
	if mc == Game.player:
		return "the player"
	var lb = mc.get("label")
	return String(lb) if lb is String and String(lb) != "" else String(mc.get("callsign")) if mc.get("callsign") != null else "slot %s" % str(mc.get("slot"))


func _model_of(mc) -> Node3D:
	if mc == Game.player:
		var sc = get_tree().current_scene
		return sc.get("player_model") if sc != null else null
	return mc.get("model")


## How far out from its middle a machine's feet stand (the plates are set to it): measured off its model while it stands or
## walks, kept as last seen; STANCE with none. (The F-4 and the F-15 stand differently: each lane's plates slide to their machine.)
func _stance_of(mc) -> float:
	var id: int = mc.get_instance_id()
	var md := _model_of(mc)
	if md != null and is_instance_valid(md) and md.get("feet") is Array and (md.feet as Array).size() >= 2 and Vector2(mc.vel.x, mc.vel.z).length() < 0.05:
		var sx := 0.0
		for i in 2:
			var ft = md.feet[i]
			if ft is Node3D and (ft as Node3D).is_inside_tree():
				sx += absf((md.global_transform.affine_inverse() * (ft as Node3D).global_position).x) * 0.5
		# (only once it reads the same two steps running: at the end of a walk the feet are still coming together)
		if sx > 0.8 and absf(sx - float(_stance_raw.get(id, 0.0))) < 0.005:
			if _log and not _stance.has(id):
				LogBatch.out("HANGAR %.1f stance of %s: %.2f m from its middle to each foot" % [_mt(), _name(mc), sx])
			_stance[id] = clampf(sx, STANCE_MIN, STANCE_MAX)
		_stance_raw[id] = sx
	return float(_stance.get(id, STANCE))


## Is a lane's pair of plates home and empty? (not: a machine standing on them, or out down the rails)
func plates_free(k: int, but = null) -> bool:
	if _plate_d[k] < SPOT_D - 0.3:
		return false
	var sp := spot(k)
	for mc in _machines():
		if mc == but or not bool(mc.get("alive")):
			continue
		if Vector2(mc.pos.x - sp.x, mc.pos.z - sp.z).length() < 6.0 and absf(mc.pos.y - sp.y) < 6.0:
			return false
	return true


func _physics_process(dt: float) -> void:
	if not SeawallSite.hangar:
		return
	_t += dt
	var want_up := seq in [1, 3]
	if want_up != _defl_want:
		_defl_want = want_up
		_snd("rs_servo", -5.0, world(DEFL_D, 0.0))  # (the deflectors' rams: the reloading frame's servo, 2.5 s)
	var k0 := _defl_k
	_defl_k = move_toward(_defl_k, 1.0 if want_up else 0.0, dt / 1.3)
	if _defl_k != k0:
		_defl_pose(_defl_k)
		if _defl_k == 0.0 or _defl_k == 1.0:
			_snd("popup_clank", -6.0, world(DEFL_D, 0.0))  # (seated)
	# the lamps: red flashing through the alarm, amber steady at the clearance, green on a launch, dim otherwise
	var any_blast := false
	for k in 4:
		any_blast = any_blast or _blast[k] > 0.25
	var sig_state := 3 if any_blast else (1 if seq == 1 else (2 if seq == 3 else 0))
	if _sig != null and sig_state != _sig_state:
		_sig_state = sig_state
		_sig.set_shader_parameter("tint", [Color(0.22, 0.24, 0.27), Color(1.0, 0.1, 0.06), Color(1.0, 0.6, 0.08), Color(0.15, 1.0, 0.32)][sig_state])
		_sig.set_shader_parameter("flash", 1.0 if sig_state == 1 else 0.0)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.5
		_look_tick()
	_riders(dt)
	if Net.is_host():
		_drive(dt)
	_defl_block()
	if _watch != INF:
		_watch -= dt
		if _watch <= 0.0:
			_watch = 1.0
			_watch_line()


## Tests (--hangar-watch): once a second, every pilot's machine as this machine sees it: walking in the hall, held on its
## plates, launched down the rails, or out of the hall flying.
func _watch_line() -> void:
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	var ss = st.get("ss") if st != null else null
	var parts: PackedStringArray = []
	for mc in _machines():
		if mc != Game.player and not (mc is RemotePilot and Net.is_human(int(mc.slot))):
			continue
		var what := "dead"
		if bool(mc.get("alive")):
			var q := dl(mc.pos)
			var v := Vector2(mc.vel.x, mc.vel.z).length()
			var mine: bool = mc == Game.player and ss != null
			if not inside(mc.pos):
				what = "flying (out of the hall)"
			elif (mine and not (ss._cat as Dictionary).is_empty()) or (not mine and v > 30.0 and q.x < SPOT_D + 1.0):
				what = "launched (%.0f m/s, %.0f m in)" % [v, q.x]
			elif (mine and ss.hangar_locked()) or (not mine and absf(q.x - SPOT_D) < 2.5 and v < 2.0):
				what = "in the catapult (on its plates)"
			else:
				what = "in the hall (%.0f m in)" % q.x
		parts.append("%s %s" % ["me (%02d)" % Net.my_slot if mc == Game.player else "pilot %02d" % int(mc.slot), what])
	LogBatch.out("HANGAR WATCH %.1f beat %s, seq %d, flight gone %s: %s" % [_mt(), String(st.beat.get("id", "?")) if st != null else "?", seq, flight_gone, "; ".join(parts)])


## The plates follow what's seen: a machine low in a lane going out down the rails carries its lane's plates with it (and the
## deflector behind glows with its blast); with none, they wait at the end a moment and run back up to the spot. Home, they
## slide across to the stance of the machine that will step on them next.
func _riders(dt: float) -> void:
	var out := out_dir()
	var rider := [null, null, null, null]
	var nxt := [null, null, null, null]
	var nxt_d := [INF, INF, INF, INF]
	for mc in _machines():
		if not bool(mc.get("alive")):
			continue
		var q := dl(mc.pos)
		if q.x < RELEASE_D - 4.0 or q.x > LEN or absf(q.y) > HW or mc.pos.y > SeawallSite.tube_o.y + 5.0:
			continue
		var k := lane_of(q.y)
		if absf(q.y - lane_l(k)) > 6.0:
			continue
		var vo: float = Vector3(mc.vel.x, 0.0, mc.vel.z).dot(out)
		if vo > 14.0 and q.x < SPOT_D + 1.0:
			rider[k] = mc
		elif q.x > SPOT_D - 2.0 and q.x - SPOT_D < float(nxt_d[k]):
			nxt[k] = mc
			nxt_d[k] = q.x - SPOT_D
	for k in 4:
		if rider[k] != null:
			var d: float = dl(rider[k].pos).x
			_plate_d[k] = clampf(d, PLATE_END, SPOT_D)
			_plate_wait[k] = 0.6
			if d > SPOT_D - 70.0:
				_blast[k] = minf(_blast[k] + dt * 6.0, 1.0)
		else:
			_blast[k] = maxf(_blast[k] - dt / 1.1, 0.0)
			if _plate_d[k] < SPOT_D:
				_plate_wait[k] -= dt
				if _plate_wait[k] <= 0.0:
					_plate_d[k] = minf(_plate_d[k] + PLATE_BACK_V * dt, SPOT_D)
			elif nxt[k] != null:
				_plate_x[k] = move_toward(_plate_x[k], _stance_of(nxt[k]), dt * 1.5)
		_rider[k] = rider[k]
	# (a launch's heat on its lane and its deflector's face, and its steam: told to the shaders only as it changes)
	var bv := Vector4(_blast[0], _blast[1], _blast[2], _blast[3])
	if bv.distance_squared_to(_blast_sent) > 0.0004:
		_blast_sent = bv
		(_mat("floor") as ShaderMaterial).set_shader_parameter("blast", bv)
		for k in mini(4, _defl_face.size()):
			if _defl_face[k] != null:
				(_defl_face[k] as GeometryInstance3D).set_instance_shader_parameter("heat", _blast[k] * 0.9)
		for k in mini(4, _steam.size()):
			var on: bool = _blast[k] > 0.3
			if on != bool(_steam_on[k]):
				_steam_on[k] = on
				if on:
					(_steam[k] as GPUParticles3D).restart()
					(_steam[k] as GPUParticles3D).emitting = true
				if on and _t - _hiss_t > 2.5:
					_hiss_t = _t
					_snd("carrier_steam", -7.0, world(DEFL_D, lane_l(k)))


## A raised deflector is in the way: the local pilot on the floor is kept from walking through it (no bump, no damage).
func _defl_block() -> void:
	var pl = Game.player
	if _defl_k < 0.3 or pl == null or not is_instance_valid(pl) or not bool(pl.get("alive")):
		return
	var q := dl(pl.pos)
	var k := lane_of(q.y)
	if q.x < DEFL_D - 3.0 or q.x > DEFL_D + 10.0 or absf(q.y - lane_l(k)) > DEFL_W / 2.0 + 3.0 or pl.pos.y > SeawallSite.tube_o.y + 9.0:
		return
	var to := DEFL_D - 3.0 if q.x < DEFL_D + 3.5 else DEFL_D + 10.0
	var w := world(to, q.y)
	pl.pos.x = w.x
	pl.pos.z = w.z
	var tin := Vector3(SeawallSite.tube_in.x, 0.0, SeawallSite.tube_in.y)
	var vn: float = pl.vel.dot(tin)
	if (to < DEFL_D and vn > 0.0) or (to > DEFL_D and vn < 0.0):
		pl.vel -= tin * vn


# --- the AI's machines (the host's) ---

## The parked AI machines standing in the hall are taken on: on the plates already (the first four), or in the second row.
func _adopt() -> void:
	for mc in _machines():
		if not (mc is Wingman) or _drv.has(mc):
			continue
		var w: Wingman = mc
		if not w.alive or not w.story_park or not inside(w.pos):
			continue
		var q := dl(w.pos)
		var k := lane_of(q.y)
		var on_plate := absf(q.x - SPOT_D) < 8.0
		_drv[w] = {"lane": k, "ph": "plate" if on_plate else "row", "d": SPOT_D if on_plate else q.x, "sp": 0.0, "t": 0.0}
		if _log:
			LogBatch.out("HANGAR %.1f %s in lane %d %s" % [_mt(), _name(w), 4 - k, "on its plates" if on_plate else "in the second row, %.0f m in" % q.x])


func _drive(dt: float) -> void:
	_adopt()
	var out := out_dir()
	var yaw := out_yaw()
	var gone: Array = []
	for w in _drv.keys():
		if not is_instance_valid(w) or not w.alive or not w.story_park:
			gone.append(w)
			continue
		var st: Dictionary = _drv[w]
		var k := int(st["lane"])
		var l := lane_l(k)
		match String(st["ph"]):
			"row":
				w.park_drive = {}
			"walk":
				st["t"] = float(st["t"]) - dt
				var d := float(st["d"])
				var go := float(st["t"]) <= 0.0
				if go and d - SPOT_D < 10.0 and not plates_free(k, w):
					go = false  # (its plates not back yet, or someone's on them)
				if go:
					for hm in _machines():
						if hm == w or hm is Wingman or not bool(hm.get("alive")):
							continue
						var hq := dl(hm.pos)
						if absf(hq.y - l) < 8.0 and hq.x < d and hq.x > d - 15.0:
							go = false  # (a pilot's machine in its way: it waits)
				var left := d - SPOT_D
				var want := minf(WALK_V, sqrt(maxf(2.0 * 9.0 * left, 0.0)) + 0.6) if go else 0.0
				st["sp"] = move_toward(float(st["sp"]), want, 9.0 * dt)
				d = maxf(d - float(st["sp"]) * dt, SPOT_D)
				st["d"] = d
				var on := d - SPOT_D
				w.park_drive = {"at": world(d, l, PLATE_TOP * clampf(1.0 - (on - 1.0) / 2.0, 0.0, 1.0)), "vel": out * float(st["sp"]), "yaw": yaw, "thr": 0.0}
				if d <= SPOT_D:
					st["ph"] = "plate"
					st["sp"] = 0.0
					_clamp_snd(w.pos)
					if _log:
						LogBatch.out("HANGAR %.1f %s on its plates, lane %d (stance %.2f m)" % [_mt(), _name(w), 4 - k, _stance_of(w)])
			"plate":
				w.park_drive = {"at": world(SPOT_D, l, PLATE_TOP), "vel": Vector3.ZERO, "yaw": yaw, "thr": 0.35 if seq in [1, 3] else 0.0, "crouch": 0.45 if seq in [1, 3] else 0.0}
			"stroke":
				st["t"] = float(st["t"]) - dt
				if float(st["t"]) > 0.0:
					w.park_drive = {"at": world(SPOT_D, l, PLATE_TOP), "vel": Vector3.ZERO, "yaw": yaw, "thr": 1.0, "crouch": 0.7}
					continue
				st["sp"] = minf(float(st["sp"]) + CAT_A * dt, CAT_V)
				st["d"] = float(st["d"]) - float(st["sp"]) * dt
				w.park_drive = {"at": world(float(st["d"]), l, PLATE_TOP), "vel": out * float(st["sp"]), "yaw": yaw, "thr": 1.3, "crouch": 0.7, "ride": true}
				if float(st["d"]) < RELEASE_D:
					_release(w, float(st["sp"]))
					gone.append(w)
	for w in gone:
		_drv.erase(w)


## One of the project's sounds heard from `at` (Sfx: fades with the local pilot's distance).
func _snd(sound: String, db: float, at: Vector3) -> void:
	var sc = get_tree().current_scene
	if sc != null and sc.get("sfx") != null and Game.player != null and is_instance_valid(Game.player):
		var d: float = at.distance_to(Game.player.pos)
		if d < 320.0:
			sc.sfx.play(sound, db, 0.04, d)


func _clamp_snd(at: Vector3) -> void:
	var sc = get_tree().current_scene
	if sc != null and sc.get("sfx") != null and Game.player != null:
		sc.sfx.play("rs_clamp", -2.0, 0.05, at.distance_to(Game.player.pos))


## A machine let go at the mouth: flying, at the catapult's speed, its own pilot's again.
func _release(w: Wingman, sp: float) -> void:
	var out := out_dir()
	w.park_drive = {}
	w.story_park = false
	w.noe = true
	w.vel = out * sp + Vector3(0.0, 4.0, 0.0)
	w.pos = world(RELEASE_D, lane_l(int(_drv[w]["lane"])), 2.0)
	w.position = w.pos
	w.model.crouch = 0.0
	w.model.sliding = false
	w.model.grounded = false
	var other: bool = w.flight == "other"
	if _log:
		LogBatch.out("HANGAR %.1f %s out of the mouth at %.0f m/s" % [_mt(), _name(w), sp])
	var sc = get_tree().current_scene
	var st = sc.get("story") if sc != null else null
	if st == null:
		return
	var left := 0
	for o in _drv:
		if o != w and is_instance_valid(o) and (o.flight == "other") == other and String(_drv[o]["ph"]) == "stroke":
			left += 1
	# (the point each flight forms on, out of the mouth with its machines: left in the hall it had them turn back for it)
	var at := world(RELEASE_D - 40.0, 0.0)
	if other:
		if left == 0 and st.get("ss") != null and st.ss.other != null:
			st.ss.other.cat_out(at, out * sp, out_yaw())
			first_gone = true
	elif st.lead.vel.length() < sp * 0.5:
		st.lead.pos = Vector3(at.x, st.lead.pos.y, at.z)
		st.lead.vel = out * sp
		st.lead.yaw = out_yaw()


## The first four go (the story's "hangar_first"; the host's): every AI machine of the other flight on its plates.
func fire_first() -> void:
	var n := 0
	for w in _drv:
		if is_instance_valid(w) and w.flight == "other" and String(_drv[w]["ph"]) == "plate":
			_drv[w]["ph"] = "stroke"
			_drv[w]["t"] = 0.08 * n
			n += 1
	if n == 0:
		first_gone = true
	_launch_snd(n)
	if _log:
		LogBatch.out("HANGAR %.1f the first four: %d on the plates shot out" % [_mt(), n])


## The flight goes (the story's "catapult"; the host's): every AI machine of the flight on its plates. One still walking
## up goes as it gets there.
func fire_flight() -> void:
	var n := 0
	for w in _drv:
		if is_instance_valid(w) and w.flight != "other" and String(_drv[w]["ph"]) == "plate":
			_drv[w]["ph"] = "stroke"
			_drv[w]["t"] = 0.0
			n += 1
	if _log:
		LogBatch.out("HANGAR %.1f the flight: %d AI on the plates shot out" % [_mt(), n])


func _launch_snd(n: int) -> void:
	var sc = get_tree().current_scene
	if n > 0 and sc != null and sc.get("sfx") != null:
		sc.sfx.play("catapult_launch", -3.0, 0.0)
		if Game.player != null and is_instance_valid(Game.player) and inside(Game.player.pos):
			Game.player.jolt.emit(0.45)


## The flight's AI walk up onto their plates (the story's "hangar_walk", after the order's been said; the host's): one after
## another, the nearest the lead's lane first.
func walk_up() -> void:
	var i := 0
	var ws: Array = _drv.keys().filter(func(w): return is_instance_valid(w) and w.flight != "other" and String(_drv[w]["ph"]) == "row")
	ws.sort_custom(func(a, b): return int(a.slot) < int(b.slot))
	for w in ws:
		_drv[w]["ph"] = "walk"
		_drv[w]["t"] = 0.2 + 0.7 * i
		i += 1
	if _log:
		LogBatch.out("HANGAR %.1f the flight's AI walk up: %d" % [_mt(), i])


## A machine that's missed the flight's launch (still walking up, or stopped for someone): it goes by itself from its plates.
func _stragglers() -> void:
	for w in _drv:
		if is_instance_valid(w) and w.flight != "other" and String(_drv[w]["ph"]) == "plate":
			_drv[w]["ph"] = "stroke"
			_drv[w]["t"] = LATE_AFTER


## Is the flight on its plates? (the beat's "until": {"hangar": true}; the host's) Every AI machine of the flight still in the
## hall on its plates; every pilot's machine in the hall standing on its lane's spot (the local one: taken by its plates,
## `local_on`). One that has flown out of the mouth by itself, or is dead, isn't waited for.
func flight_ready(local_on: bool) -> bool:
	if not first_gone:
		return false
	var held := {}  # lanes with a machine of the flight on their plates
	for w in _drv:
		if is_instance_valid(w) and w.flight != "other" and w.alive:
			if String(_drv[w]["ph"]) != "plate":
				return false
			held[int(_drv[w]["lane"])] = true
	# THE QUEUE (WING SIZE 8, list item 26): four lanes, up to eight in the flight. A pilot whose lane's plates are taken waits
	# behind (05-08 start a row back: the sortie's "sortie_park") and doesn't hold the launch; once the four have gone the
	# plates run home, it walks on and they shoot it out by itself (StorySortie._hangar_tick: LATE_AFTER).
	var waiting := []  # the lane of each pilot in the hall not yet on its plates
	var pl = Game.player
	if pl != null and is_instance_valid(pl) and bool(pl.alive) and inside(pl.pos):
		var k := lane_of(dl(pl.pos).y)
		if local_on:
			held[k] = true
		else:
			waiting.append(k)
	for mc in Game.wing:
		if is_instance_valid(mc) and mc is RemotePilot and bool(mc.get("alive")) and Net.is_human(int(mc.slot)) and inside(mc.pos):
			var q := dl(mc.pos)
			var sp := Vector2(mc.vel.x, mc.vel.z).length()
			if absf(q.x - SPOT_D) > 2.0 or absf(q.y - lane_l(lane_of(q.y))) > 2.0 or sp > 2.0:
				waiting.append(lane_of(q.y))
			else:
				held[lane_of(q.y)] = true
	for k in waiting:
		if not held.has(k):
			return false
	return true


func _process(_dt: float) -> void:
	if _gpulog:
		_gpu_sample()
	if flight_gone and Net.is_host():
		_stragglers()
	# (the plates drawn under the machine as it's drawn this frame: at 100 m/s a physics step is 1.7 m, and they trailed its feet)
	for k in _plates.size():
		var d := _plate_d[k]
		var rd = _rider[k]
		if rd != null and is_instance_valid(rd):
			var md := _model_of(rd)
			if md != null and is_instance_valid(md) and md.is_inside_tree():
				d = clampf(to_local(md.global_position).z, PLATE_END, SPOT_D)
		var cx := -lane_l(k)
		var pr: Array = _plates[k]
		(pr[0] as Node3D).position = Vector3(cx - _plate_x[k], 0.0, d)
		(pr[1] as Node3D).position = Vector3(cx + _plate_x[k], 0.0, d)
