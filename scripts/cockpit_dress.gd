class_name CockpitDress
extends Node3D
## The cockpit's furnishings around the screens: plated and riveted framing, switch pods with
## toggles and a guarded self-destruct switch, annunciator and indicator lamps that read the
## machine's state, conduits and cable bundles, seat edges, grab handles, the yellow-black eject
## handles, and the pilot's own body in their suit (the dark navy suit, blue trim, the chest panel in the
## suit's colour, the bust as the 3D figure's) with gloved hands working the sticks.
## Low-poly and cheap: one atlas material for all the static detail (one mesh), one MultiMesh for
## every lamp, and a few dozen small rounded parts for the arms. Nothing here sits in front of the screens.

const AT := 256.0  # atlas size, pixels
# Atlas regions (pixels).
const R_PLATE := Rect2(0, 0, 32, 32)
const R_WHITE := Rect2(34, 2, 4, 4)
const R_LENS := Rect2(40, 0, 8, 8)
const R_HAZARD := Rect2(48, 0, 32, 8)
const R_RIVET_V := Rect2(80, 0, 8, 64)
const R_RIVET_H := Rect2(88, 0, 64, 8)
const R_QUILT := Rect2(0, 32, 32, 32)
const R_KEYS := Rect2(32, 32, 32, 32)
const R_GAUGE := Rect2(88, 8, 16, 16)
const R_GAUGE2 := Rect2(104, 8, 16, 16)
const R_VENT := Rect2(120, 8, 16, 16)
const R_BRK := Rect2(64, 32, 32, 16)  # circuit breaker rows
const R_PLATE_DARK := Rect2(96, 32, 32, 32)

const AMBER := Color(1.0, 0.62, 0.12)
const RED := Color(1.0, 0.16, 0.1)
const GREEN := Color(0.35, 1.0, 0.45)
const CYAN := Color(0.4, 0.85, 1.0)

# Palette (sRGB): gunmetal greys, a worn yellow, a little red.
const C_FRAME := Color(0.27, 0.285, 0.32)
const C_PANEL := Color(0.34, 0.355, 0.39)
const C_DARK := Color(0.13, 0.14, 0.16)
const C_PAD := Color(0.22, 0.22, 0.24)
const C_LABEL := Color(0.86, 0.87, 0.82)
const C_YEL := Color(0.86, 0.68, 0.16)
const C_RED := Color(0.62, 0.1, 0.08)
const C_PIPE := Color(0.3, 0.31, 0.33)

const FONT := {
	"A": "010101111101101", "B": "110101110101110", "C": "011100100100011", "D": "110101101101110",
	"E": "111100110100111", "F": "111100110100100", "G": "011100101101011", "H": "101101111101101",
	"I": "111010010010111", "J": "001001001101010", "K": "101101110101101", "L": "100100100100111",
	"M": "101111111101101", "N": "110101101101101", "O": "010101101101010", "P": "110101110100100",
	"Q": "010101101110011", "R": "110101110101101", "S": "011100010001110", "T": "111010010010010",
	"U": "101101101101111", "V": "101101101101010", "W": "101101111111101", "X": "101101010101101",
	"Y": "101101010010010", "Z": "111001010100111", "0": "111101101101111", "1": "010110010010111",
	"2": "110001010100111", "3": "110001010001110", "4": "101101111001001", "5": "111100110001110",
	"6": "011100110101010", "7": "111001010010010", "8": "010101010101010", "9": "010101011001110",
	"-": "000000111000000", ".": "000000000000010", "/": "001001010100100", " ": "000000000000000",
	"!": "010010010000010", "+": "000010111010000",
}

var ck: Cockpit
var mat: StandardMaterial3D  # the one atlas material
var _img: Image
var _labels := {}  # text -> Rect2
var _lab_x := 0
var _lab_y := 64
var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var tris := 0

var _lamp_defs: Array = []  # {xf, rect, key, col}
var _lamp_mm: MultiMesh
var _t := 0.0

# Moving switchgear.
var _levers := {}  # name -> {node, on, off, ang, shown}
var _guard: Node3D  # the self-destruct switch's red cover
var _guard_ang := 0.0
var _sd_btn: Node3D  # the big red self-destruct button under the cover (driven home and latched)
var _sd_push := 0.0
## Master arm: the guarded safety switches (1: arm weapons, 2: pintles). Cover down over the
## lever = SAFE; cover up, lever thrown = ARMED. Each has a lamp reading SAFE / ARMED.
const SAFETIES := {"sa_arms": "arms", "sa_pntl": "pintles"}
var _sa_guard := {}  # name -> {node, ang}
var _sa_lamp := {}  # name -> lamp index (its legend is swapped between SAFE and ARMED)
var _sa_legend := {}  # name -> legend shown (true: ARMED)
var _handles: Array[Node3D] = []  # eject handles, left and right
var _handle_rest: Array[Vector3] = []
var _pull := 0.0  # 0..1 eject handle travel
var _pulling := false

# Sticks on springs.
var _stick_ang: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stick_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

# The pilot's arms.
var _unit_box: ArrayMesh  # the arm parts: a unit box with rounded shading (_prism_mesh(4)), the sleeves _unit_oct
var _arm_mi: Array = []  # per side: Dictionary of part name -> MeshInstance3D
var _hand_node: Array[Node3D] = []
var _hand_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_q: Array[Quaternion] = [Quaternion(), Quaternion()]
var _curl: Array = [[1.0, 1.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0]]
var _thumb: Array[float] = [0.0, 0.0]
var _hand_sig: Array = [[], []]  # what each hand's fingers were last posed from (_update_hands)
var _arm_sig: Array = [[], []]  # what each arm was last posed from
var _fire_btn: Array[Node3D] = []  # the sticks' red buttons (sink while held)
var _trig: Array[float] = [0.0, 0.0]  # the trigger blades' pull, 0..1
const BTN_TRAVEL := 0.008  # how far a held fire button sinks (its cap is 12 mm tall)
var _task: Array = [{}, {}]  # per hand: {name, t, dur}
## A hand job has started: `tk` its _task / _thumb_g entry. LORE shows it on its own rig (LoreControls), which marks tk "lore" to play the click itself.
signal hand_job(side: int, job: String, tk: Dictionary)
var fire: Array = [false, false]  # each hand's fire button held, as update() last read it
var _hand_init := false
var held_grip = null  # Transform3D: the right hand round a pistol there, not on its stick (PodPistol)
var held_k := 0.0  # ...0 at the stick .. 1 there
var _held := 0.0  # ...its fingers closed round the grip (_pose_hand)
var _prev := {}
var _lamp_acc := 0.0
var _lamp_last := PackedColorArray()  # what each lamp was last set to (sRGB)
var _tremble := 0.0

# Where the hands go (cockpit space).
var _sw_pos := {}  # switch name -> Transform3D of the switch pivot (y up out of the panel)

## Gestures for keys that had none: main.gd calls gesture(name) on the key press. A hand reaches a
## pod button / the screen knob / the order lever ("hand"), or a thumb works its grip ("thumb": the
## right one flicks the fire selector, the left one pushes the throttle hat) without leaving the
## stick. "hit": seconds to contact (the click is played then); "dur": the whole gesture. They are
## soft: a new flight input on that hand's stick after the contact sends the hand straight back.
const GESTURES := {
	"selector": {"thumb": 1, "dur": 0.3, "hit": 0.07, "snd": ""},  # 4 (Weapons plays the detent on the press)
	"zoom": {"thumb": 0, "dur": 0.3, "hit": 0.08, "snd": "sw_hat"},  # Z
	"scrn": {"hand": 0, "kind": "knob", "dur": 0.62, "hit": 0.3, "snd": "sw_knob"},  # F7
	"voice": {"hand": 0, "kind": "button", "dur": 0.48, "hit": 0.22, "snd": "sw_button"},  # B
	"form": {"hand": 0, "kind": "button", "dur": 0.48, "hit": 0.22, "snd": "sw_button"},  # F
	"chaff": {"hand": 0, "kind": "button", "dur": 0.4, "hit": 0.17, "snd": "sw_button"},  # Y (a quick jab)
	"order": {"hand": 1, "kind": "lever", "dur": 0.55, "hit": 0.26, "snd": "sw_detent"},  # music channel / scripted power-down
	"bash": {"thumb": 1, "dur": 0.3, "hit": 0.07, "snd": ""},  # MMB with the Type-92: THE BASH (ShieldBlock), the right stick's thumb button
	"pauto": {"thumb": 1, "dur": 0.3, "hit": 0.08, "snd": "sw_detent"},  # 3: PINTLE AUTO, a detent tab on the right stick's head beside the 120 MM one
	# (the Developer 2026-11-09: controls with no hardware of their own)
	"reload": {"thumb": 0, "dur": 0.3, "hit": 0.08, "snd": "sw_button"},  # R: the amber button on the left stick's head
	"alt120": {"thumb": 1, "dur": 0.3, "hit": 0.08, "snd": "sw_detent"},  # G: the red 120 MM tab on the right stick's head
	"haf": {"hand": 1, "kind": "button", "dur": 0.48, "hit": 0.22, "snd": "sw_button"},  # U: High Altitude Flight, on the right pod
	"feed": {"hand": 1, "kind": "button", "dur": 0.48, "hit": 0.22, "snd": "sw_button"},  # N: the sensor feed, on the right pod
	"radar": {"hand": 1, "kind": "button", "dur": 0.45, "hit": 0.2, "snd": "sw_button"},  # =: the radar's next range, on the right pod
	"kbd": {"hand": 0, "kind": "button", "dur": 0.55, "hit": 0.24, "snd": "sw_button"},  # O: the keyboard, on the left arm rest
	"lcam": {"hand": 1, "kind": "button", "dur": 0.45, "hit": 0.2, "snd": "sw_button"},  # M: the LASER-CLASS camera feed (LaserCam), its button on the right pod
	"blade": {"hand": 1, "kind": "lever", "dur": 0.62, "hit": 0.3, "snd": "sw_heavy"},  # 5 (+ RMB): the right pylon's Type-79 release, a heavier pull (SwordCqb)
	"blade_l": {"hand": 0, "kind": "lever", "dur": 0.62, "hit": 0.3, "snd": "sw_heavy"},  # 5 + LMB: the left pylon's, its own lever on the left pod, the left hand's (SwordCqb, the Developer 2026-10-19)
	# Tab (the tactical map, held): two fingers up to the visor control on the helmet (its lower left edge),
	# a tap, and back to the throttle; quick and small (scripts/tac_map.gd).
	"visor": {"hand": 0, "kind": "helmet", "dur": 0.5, "hit": 0.19, "snd": "sw_button"},
	# C C / C again (PilotMech.cut_units / retro_relight): the jump units' master switch at the left pod's front
	# corner, flicked off for the fall, thrown back on hard for the retro-burn (main.gd _on_units_event).
	"units": {"hand": 0, "kind": "lever", "dur": 0.5, "hit": 0.2, "snd": "sw_heavy"},
	"track": {"thumb": 0, "dur": 0.3, "hit": 0.07, "snd": "sw_hat"},  # next music track
	"wpn": {"thumb": 1, "dur": 0.26, "hit": 0.12, "snd": "sw_button"},  # Lore grip, manual deployment
	# THE GROUND SWORD STYLE (SwordCqb / SwordGround, the Developer 2026-11-28): the stance set as it comes on (the left thumb rocks the
	# throttle's hat over to the legs' stance detent), each footwork step a flick of that hat, the thrust and the chain's finisher
	# the right stick's thumb button (the thrust a stab of it, the finisher a harder press through its detent).
	"gs_guard": {"thumb": 0, "dur": 0.38, "hit": 0.1, "snd": "sw_detent"},
	"gs_step": {"thumb": 0, "dur": 0.24, "hit": 0.06, "snd": "sw_hat"},
	"gs_thrust": {"thumb": 1, "dur": 0.28, "hit": 0.07, "snd": "sw_button"},
	"gs_fin": {"thumb": 1, "dur": 0.36, "hit": 0.1, "snd": "sw_detent"},
}
const BTN_PUSH := 0.006  # a pod button's travel
## How the hand comes at a switch (_point_at's yaw and pitch, radians; REACH_ANY for the rest): the ones in front of or right beside
## the stick from its inboard side, the arm the short way from the shoulder. (A player's report 2026-12-24: from outboard, as they
## all were, the forearm lay 4-5 cm inside the stick, and the reach was so long that the shoulder slid 23 cm off the torso.)
const REACH_ANY := Vector2(0.25, -1.2)
const REACH := {
	"noe": Vector2(-1.4, -0.8), "hover": Vector2(-1.2, -1.1), "assist": Vector2(-1.1, -1.1), "units": Vector2(-1.4, -0.6),
	"sply": Vector2(-0.6, -1.2), "chaff": Vector2(-0.9, -1.2), "scrn": Vector2(-0.9, -1.1),
	"haf": Vector2(-1.1, -1.2), "feed": Vector2(-1.3, -1.1), "radar": Vector2(-1.3, -0.7),
	"sa_arms": Vector2(-0.6, -1.2), "sa_pntl": Vector2(-1.3, -1.1),
	"form": Vector2(-1.0, -1.2), "voice": Vector2(-0.1, -1.2), "order": Vector2(-0.7, -1.1), "lcam": Vector2(-1.2, -1.1),
	"blade": Vector2(-0.7, -0.9), "blade_l": Vector2(-0.7, -0.9),
}
const OVER_STICK := 0.2  # m: the hand rises this much on the way between its stick and a switch, over the stick's head
var _off_grip: Array[float] = [0.0, 0.0]  # per hand: how far (m) the job it's on, or coming back from, is from its grip; 0: on the stick
var _lift: Array[float] = [0.0, 0.0]  # per hand: how high over that way it is now (eased: a job cut short by another never jerks it)
var _buttons := {}  # name -> Node3D (the cap; sinks under the fingertip)
var _knob: Node3D  # SCREEN LOOK rotary knob
var _knob_ang := 0.0
var _knob_step := 0
var _selector: Node3D  # the right grip's fire selector tab (AUTO / SEMI / BURST)
var _sel_ang := 0.0
var _hat: Node3D  # the left grip's hat (zoom)
const STICK_BTN := Vector3(0.025, 0.436, -0.008)  # (a thumb control on a stick's head: x toward the thumb, inboard, beside the fire button and hat)
var _reload_btn: Node3D  # the left grip's RELOAD button (R)
var _alt_tab: Node3D  # the right grip's 120 MM tab (G)
var _alt_on := false
var _alt_ang := -0.4
var _thumb_g: Array = [{}, {}]  # per hand: {name, t, dur, hit}
var _hand_in: Array = [Vector4.ZERO, Vector4.ZERO]  # each stick's flight inputs last frame
var _glog := "--gesturelog" in OS.get_cmdline_user_args() or "--inputlog" in OS.get_cmdline_user_args()
var _hd_seen := 0  # (the hard dashes already logged)
var _wl_seen := 0  # (the latches already logged)


func build(cockpit: Cockpit) -> void:
	ck = cockpit
	_rng.seed = 1994
	_make_image()
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.85
	mat.metallic = 0.0

	_begin()
	if not ck.lore:  # (COCKPIT LAYOUT LORE: the control unit's model has its own seat, console arms and walls: CockpitLore)
		_framing()
		for side: float in [-1.0, 1.0]:
			_side(side)
	_pods()
	_seat()
	_sticks()
	_body_static()
	var mi := MeshInstance3D.new()
	mi.mesh = _commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# A low console flood light: the hands, switchgear and deck read in the gloom.
	var fl := OmniLight3D.new()
	fl.position = Vector3(0, -0.35, -0.15)
	fl.omni_range = 1.7
	fl.omni_attenuation = 0.8
	fl.light_color = Color(1.0, 0.92, 0.8)
	fl.light_energy = 0.55
	fl.shadow_enabled = false
	add_child(fl)
	var dome := OmniLight3D.new()
	dome.position = Vector3(0, 1.0, 0.9)
	dome.omni_range = 3.6
	dome.light_color = Color(0.75, 0.82, 1.0)
	dome.light_energy = 0.35
	add_child(dome)
	if "--ck-capture-light" in OS.get_cmdline_user_args():
		# (captures only: a bright neutral key and fill round the sticks and the feet, so shapes and colours read)
		for lp: Array in [[Vector3(0.0, 0.1, -0.2), 3.0, 2.2], [Vector3(1.2, -0.3, -1.0), 2.4, 1.6], [Vector3(-1.2, -0.3, -1.0), 2.4, 1.6], [Vector3(0.0, -0.9, -1.2), 1.6, 1.4]]:
			var cl := OmniLight3D.new()
			cl.position = lp[0]
			cl.omni_range = lp[1]
			cl.light_energy = lp[2]
			cl.light_color = Color(1.0, 0.98, 0.95)
			add_child(cl)
	_build_moving()
	_ckb_setup()
	_build_arms()
	_build_body()
	_build_lamps()
	mat.albedo_texture = ImageTexture.create_from_image(_img)
	(_lamp_mm_mat as ShaderMaterial).set_shader_parameter("atlas", mat.albedo_texture)


# --- the static detail ---

## Plating, rivets and labels on the existing frame: sill, pillars, brow beam, console tops.
func _framing() -> void:
	# Front sill (under the front screen): rivet strip, a type plate and three link lamps.
	_quad(Vector3(0, -1.0, -1.517), Vector3(1.95, 0, 0), Vector3(0, 0.04, 0), C_FRAME, R_RIVET_H)
	# (the type plate names the model flown: the player's machine isn't a Shiranui, the Developer 2026-11-02 #6)
	var plate: String = {"t94": "TYPE-94  SHIRANUI", "s94": "TYPE-94  SHIRANUI", "f15": "TYPE-89  KAGEROU", "k89": "TYPE-89  KAGEROU", "v3": "TYPE-89  KAGEROU"}.get(TsfCustom.base_of(MechModel.player_style()), "TYPE-77  GEKISHIN")  # (the Gekishin THE default, the Developer 2026-11-11)
	_label_quad(plate, Vector3(-0.95, -1.0, -1.514), Vector3.RIGHT, Vector3.UP, 0.022, C_LABEL * 0.8)
	_label_quad("SENSOR FEED 1", Vector3(0.95, -1.0, -1.514), Vector3.RIGHT, Vector3.UP, 0.022, C_LABEL * 0.8)
	for i in 3:
		_lamp(Vector3(-0.07 + i * 0.07, -1.0, -1.513), Vector3.RIGHT, Vector3.UP, 0.03, 0.022, "link%d" % i, GREEN)
	# Brow beam: a dark strip with the lamp captions.
	_quad(Vector3(0, 1.25, -1.517), Vector3(1.95, 0, 0), Vector3(0, 0.055, 0), C_DARK, R_RIVET_H)
	var names := ["LASER", "CAUTION", "PROP", "HEAT", "ASSIST", "NOE"]
	for i in names.size():
		_label_quad(names[i], Vector3(-0.85 + i * 0.34, 1.245, -1.514), Vector3.RIGHT, Vector3.UP, 0.03, C_LABEL)
	for side: float in [-1.0, 1.0]:
		# Inner pillars (between the front and side screens): riveted face, hazard tick at the foot.
		var pb := Basis.from_euler(Vector3(0, deg_to_rad(-side * 30.0), 0))
		var pc := Vector3(side * 1.8, 0.125, -1.6) + pb.z * 0.052
		_quad(pc, pb.x * 0.035, Vector3(0, 1.175, 0), C_FRAME, R_RIVET_V)
		_quad(Vector3(side * 1.8, -0.93, -1.6) + pb.z * 0.054, pb.x * 0.035, Vector3(0, 0.06, 0), C_YEL, R_HAZARD)
		# The overhead screen's edge pillars (Cockpit: tilted 50 deg back off the brow), riveted as these.
		var ob := Basis(Vector3.RIGHT, deg_to_rad(50.0))
		_quad(Vector3(side * 1.8, 1.25, -1.6) + ob.y * 0.6 + ob.z * 0.052, Vector3(0.035, 0, 0), ob.y * 0.62, C_FRAME, R_RIVET_V)
		# Far pillars: riveted, with a grab handle standing off them.
		var fb := Basis.from_euler(Vector3(0, deg_to_rad(-side * 60.0), 0))
		var fc := Vector3(side * 2.8, 0.125, 0.132)
		_quad(fc + fb.z * 0.072, fb.x * 0.06, Vector3(0, 1.275, 0), C_FRAME, R_RIVET_V)
		var h0 := fc + fb.z * 0.17
		_bx(Transform3D(fb, h0 + Vector3(0, 0.15, 0)), Vector3(0.035, 0.6, 0.035), C_DARK)
		_bx(Transform3D(fb, h0 + Vector3(0, 0.15, 0)), Vector3(0.038, 0.2, 0.038), C_YEL * 0.8)  # taped grip
		for y in [-0.12, 0.42]:
			_bx(Transform3D(fb, fc + fb.z * 0.12 + Vector3(0, y, 0)), Vector3(0.03, 0.03, 0.11), C_PIPE)
		# Console tops: plates (under the MFDs and sticks too, it's all one deck); a sleek skin has its own surface.
		var riveted := Cockpit.console_skin_now() <= 0
		for zi in (3 if riveted else 0):
			for xi in 2:
				var cx := side * (0.75 + xi * 0.3)
				var cz := Cockpit.console_z(-0.78 + zi * 0.43)
				_quad(Vector3(cx, -1.023, cz), Vector3(0.148, 0, 0), Vector3(0, 0, -0.213 * Cockpit.CONSOLE_K), C_PANEL * _wear(), R_PLATE)
		# Console inner face (toward the knees): plating, a vent and a caption.
		var ix := side * 0.598
		var ib := Basis(Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0))  # faces the centre
		if riveted:
			_quad(Vector3(ix, -1.25, Cockpit.console_z(-0.68)), ib.x * 0.31 * Cockpit.CONSOLE_K, Vector3(0, 0.21, 0), C_PANEL * 0.9, R_PLATE)
			_quad(Vector3(ix, -1.25, Cockpit.console_z(-0.04)), ib.x * 0.33 * Cockpit.CONSOLE_K, Vector3(0, 0.21, 0), C_PANEL * 0.85, R_PLATE)
		_quad(Vector3(ix, -1.3, Cockpit.console_z(-0.68)) + ib.z * 0.002, ib.x * 0.12, Vector3(0, 0.07, 0), C_DARK, R_VENT)
		_label_quad("HYD 2" if side < 0 else "PWR BUS B", Vector3(ix, -1.12, Cockpit.console_z(-0.68)) + ib.z * 0.002, ib.x, Vector3.UP, 0.028, C_LABEL * 0.9)


## One side wall: knee wall and sill under the side screen, panel and conduits above it, the
## outboard console, cables and a few odds and ends behind.
func _side(side: float) -> void:
	var sb := Basis.from_euler(Vector3(0, deg_to_rad(-side * 60.0), 0))  # x along the screen, z inward
	var a := Vector3(side * 1.8, 0, -1.6)
	var u := sb.x * side  # along the screen, front to back
	var inward := sb.z
	# Sill and knee wall under the side screen.
	_bx(Transform3D(sb, a + u * 1.0 + Vector3(0, -1.045, 0) + inward * 0.05), Vector3(2.0, 0.09, 0.12), C_FRAME, R_PLATE, {4: R_RIVET_H})
	for k in 2:
		var c := a + u * (0.5 + k) + Vector3(0, -1.34, 0) - inward * 0.01
		_bx(Transform3D(sb, c), Vector3(0.98, 0.58, 0.05), C_PANEL * _wear(), R_PLATE)
	_quad(a + u * 0.5 + Vector3(0, -1.42, 0) + inward * 0.018, sb.x * 0.16, Vector3(0, 0.07, 0), C_DARK, R_VENT)
	_label_quad("JUMP UNIT FEED" if side < 0 else "COOLANT LOOP 2", a + u * 1.45 + Vector3(0, -1.2, 0) + inward * 0.018, sb.x, Vector3.UP, 0.03, C_YEL)
	# A conduit with clamps along the knee wall, and a cable bundle below it.
	_pipe([a + u * 0.05 + Vector3(0, -1.14, 0) + inward * 0.06, a + u * 1.95 + Vector3(0, -1.14, 0) + inward * 0.06], 0.045, C_PIPE)
	for k in 5:
		_bx(Transform3D(sb, a + u * (0.2 + k * 0.4) + Vector3(0, -1.14, 0) + inward * 0.06), Vector3(0.03, 0.065, 0.065), C_DARK)
	var cols := [Color(0.06, 0.06, 0.07), C_RED * 0.8, Color(0.2, 0.22, 0.2)]
	for k in 3:
		var off := Vector3(0, -1.5 + k * 0.03, 0) + inward * (0.04 + k * 0.012)
		_pipe([a + u * 0.1 + off, a + u * 0.9 + off + Vector3(0, 0.02 * (k - 1), 0), a + u * 1.9 + off], 0.022, cols[k])
	# Upper side panel above the side screen, leaning in: circuit breakers and a lamp row.
	var ub := sb * Basis(Vector3.RIGHT, deg_to_rad(22.0))
	var uc := a + u * 1.0 + Vector3(0, 1.7, 0) + inward * 0.12
	_bx(Transform3D(sb, a + u * 1.0 + Vector3(0, 1.3, 0) + inward * 0.05), Vector3(2.0, 0.1, 0.12), C_FRAME, R_PLATE, {4: R_RIVET_H})
	_bx(Transform3D(ub, uc), Vector3(2.0, 0.78, 0.05), C_PANEL * 0.9, R_PLATE_DARK)
	var face := uc + ub.z * 0.027
	for k in 3:
		_quad(face + u * (-0.6 + k * 0.55) + ub.y * 0.08, sb.x * 0.22, ub.y * 0.11, C_PANEL, R_BRK)
		_label_quad(["CB PANEL A", "CB PANEL B", "CB PANEL C"][k] if side < 0 else ["FCS", "SENSOR", "DATALINK"][k], face + u * (-0.6 + k * 0.55) + ub.y * 0.24, sb.x, ub.y, 0.03, C_LABEL)
	for k in 6:
		_lamp(face + u * (-0.75 + k * 0.3) - ub.y * 0.17, sb.x, ub.y, 0.035, 0.035, "data" if k % 2 == 0 else "pwr", GREEN if k % 2 == 1 else AMBER)
	_pipe([a + u * 0.02 + Vector3(0, 2.05, 0) + inward * 0.3, a + u * 2.0 + Vector3(0, 2.05, 0) + inward * 0.3], 0.06, C_PIPE)
	_pipe([a + u * 0.02 + Vector3(0, 2.0, 0) + inward * 0.4, a + u * 2.0 + Vector3(0, 2.0, 0) + inward * 0.4], 0.03, C_DARK)
	# Outboard console under the side screen (the right one carries the third MFD).
	var top := -1.2 if side > 0.0 else -1.1
	var oc := Vector3(side * 1.55, (top - 1.65) * 0.5, -0.3)
	_bx(Transform3D(Basis(), oc), Vector3(0.68, top + 1.65, 1.2), C_DARK, R_PLATE_DARK, {2: R_PLATE})
	var ot := Vector3(side * 1.55, top + 0.003, -0.3)
	if side < 0.0:
		# Gauges and a keypad on the left; a lamp pair.
		_quad(ot + Vector3(0.12, 0, -0.3), Vector3(0.07, 0, 0), Vector3(0, 0, -0.07), Color(0.9, 0.9, 0.85), R_GAUGE)
		_quad(ot + Vector3(-0.08, 0, -0.3), Vector3(0.07, 0, 0), Vector3(0, 0, -0.07), Color(0.9, 0.9, 0.85), R_GAUGE2)
		_quad(ot + Vector3(0.0, 0, 0.05), Vector3(0.13, 0, 0), Vector3(0, 0, -0.13), C_PANEL * 1.2, R_KEYS)
		_label_quad("NAV / COMM", ot + Vector3(0, 0.001, 0.24), Vector3.RIGHT, Vector3.FORWARD, 0.035, C_LABEL)
		_lamp(ot + Vector3(0.12, 0.002, -0.1), Vector3.RIGHT, Vector3.FORWARD, 0.04, 0.04, "pwr", GREEN)
		_lamp(ot + Vector3(0.05, 0.002, -0.1), Vector3.RIGHT, Vector3.FORWARD, 0.04, 0.04, "data", AMBER)
	else:
		_quad(ot + Vector3(0.1, 0, 0.25), Vector3(0.13, 0, 0), Vector3(0, 0, -0.09), C_PANEL * 1.2, R_KEYS)
		_label_quad("IFF / ECM", ot + Vector3(0.1, 0.001, 0.42), Vector3.RIGHT, Vector3.FORWARD, 0.035, C_LABEL)
		for k in 4:
			_lamp(ot + Vector3(0.0 + k * 0.06, 0.002, 0.1), Vector3.RIGHT, Vector3.FORWARD, 0.035, 0.035, "data" if k != 2 else "pwr", GREEN if k == 2 else CYAN)
	# A cable loom from the outboard console down to the floor.
	var lx := side * 1.22
	for k in 3:
		_pipe([Vector3(lx + side * k * 0.025, top - 0.05, 0.25), Vector3(lx + side * k * 0.025, -1.4, 0.32 + k * 0.02), Vector3(lx - side * 0.15, -1.62, 0.5 + k * 0.03)], 0.025, cols[k])
	# Behind, on the wall: plating and kit (a fire extinguisher on the right, a map case on the left).
	var wx := side * 2.785
	var wb := Basis(Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0))
	_quad(Vector3(wx, 0.0, 0.9), wb.x * 0.6, Vector3(0, 0.75, 0), C_PANEL * 0.8, R_PLATE)
	_quad(Vector3(wx, 0.0, 1.9), wb.x * 0.4, Vector3(0, 0.75, 0), C_PANEL * 0.75, R_PLATE)
	_pipe([Vector3(wx - side * 0.05, 1.8, 0.4), Vector3(wx - side * 0.05, -1.4, 0.4)], 0.05, C_PIPE)
	if side > 0.0:
		_bx(Transform3D(Basis(), Vector3(wx - 0.08, -0.55, 0.7)), Vector3(0.12, 0.38, 0.12), C_RED)
		_bx(Transform3D(Basis(), Vector3(wx - 0.08, -0.32, 0.7)), Vector3(0.06, 0.08, 0.06), C_DARK)
		_bx(Transform3D(Basis(), Vector3(wx - 0.03, -0.55, 0.7)), Vector3(0.04, 0.42, 0.15), C_PIPE)
	else:
		_bx(Transform3D(Basis(), Vector3(wx + 0.08, -0.3, 0.9)), Vector3(0.12, 0.42, 0.5), Color(0.22, 0.24, 0.18), R_PLATE_DARK)
		for z in [0.75, 1.05]:
			_bx(Transform3D(Basis(), Vector3(wx + 0.08, -0.3, z)), Vector3(0.13, 0.44, 0.035), C_DARK)
		_label_quad("MAPS / CODES", Vector3(wx + 0.141, -0.2, 0.9), Vector3(0, 0, -1), Vector3.UP, 0.04, C_LABEL * 0.8)


## The switch pods beside the sticks. Left: stance/hover/assist toggles, the annunciator panel and
## the guarded self-destruct switch. Right: weapon select and the annunciator panel.
var _pod_xf: Array[Transform3D] = []


func _pods() -> void:
	for side: float in [-1.0, 1.0]:
		# In front of each stick, inboard of the MFD: low, sloped toward the pilot.
		var c := Vector3(side * 0.73, -1.0, Cockpit.console_z(-0.79))
		var b := Basis(Vector3.RIGHT, deg_to_rad(24.0))
		_bx(Transform3D(b, c), Vector3(0.24, 0.1, 0.32), C_FRAME if Cockpit.console_skin_now() <= 0 else C_DARK * 1.3, R_PLATE if Cockpit.console_skin_now() <= 0 else R_WHITE)  # (a sleek console: a plain moulded pod)
		var top := Transform3D(b, c + b.y * 0.051)  # pod top surface, y up out of it, -z forward
		var rt := top.basis.x
		var fw := -top.basis.z
		_pod_xf.append(top)
		if side < 0.0:
			# Toggles: stance (Ctrl), jump mode's terrain assist (X), NOE terrain follow (X in NOE)
			# (front row, clear of the stick grip in the pilot's view).
			var tn := ["noe", "hover", "assist"]
			var tl := ["NOE", "TERRAIN", "FOLLOW"]
			for i in 3:
				var sp := Transform3D(top.basis, top * Vector3(-0.075 + i * 0.075, 0.0, -0.11))
				_sw_pos[tn[i]] = sp
				_toggle_pad(sp, Vector3(0.036, 0.012, 0.042), C_DARK)
				_label_quad(tl[i], top * Vector3(-0.075 + i * 0.075, 0.002, -0.068), rt, fw, 0.015, C_LABEL)
			# The jump units' master switch (C C off, C again on: the retro-burn), outboard of NOE in the front row.
			var us := Transform3D(top.basis, top * Vector3(-0.108, 0.0, -0.11))
			_sw_pos["units"] = us
			_toggle_pad(us, Vector3(0.018, 0.012, 0.04), C_RED * 1.1)
			_label_quad("UNIT", top * Vector3(-0.108, 0.002, -0.068), rt, fw, 0.011, C_LABEL)
			# Guarded self-destruct switch: yellow-black base, red cover (moving).
			var gp := Transform3D(top.basis, top * Vector3(-0.04, 0.0, 0.0))
			_sw_pos["sd"] = gp
			_bx(Transform3D(top.basis, gp.origin + top.basis.y * 0.006), Vector3(0.09, 0.012, 0.095), C_YEL, R_HAZARD)
			_label_quad("SELF DESTRUCT", top * Vector3(-0.04, 0.002, 0.065), rt, fw, 0.014, C_LABEL)
			# The SUPPLY LINK toggle (a reloading frame's bay, a supply canister: scripts/resupply.gd),
			# outboard between the annunciators and the rear row, its lamp (legend SPLY) inboard of it.
			var sp2 := Transform3D(top.basis, top * Vector3(0.096, 0.0, 0.064))
			_sw_pos["sply"] = sp2
			_toggle_pad(sp2, Vector3(0.03, 0.012, 0.034), C_DARK)
			_lamp(top * Vector3(0.048, 0.003, 0.064), rt, fw, 0.036, 0.024, "sply", GREEN, _label_rect("SPLY"))
			_lamp(top * Vector3(0.072, 0.003, -0.022), rt, fw, 0.06, 0.036, "mc", AMBER, _label_rect("CAUTN"))
			_lamp(top * Vector3(0.072, 0.003, 0.022), rt, fw, 0.06, 0.036, "sd", RED, _label_rect("S.D."))
			_label_quad("PILOT SYS", top * Vector3(0.0, 0.002, -0.148), rt, fw, 0.014, C_YEL)
			_build_keyboard()
			# The left pylon's Type-79 release (5 + LMB, the Developer 2026-10-19: per-hand draws): the right
			# pod's BLADE lever mirrored, outboard, for the left hand (SwordCqb._gesture).
			var bl := Transform3D(top.basis, top * Vector3(-0.128, 0.0, 0.02))
			_sw_pos["blade_l"] = bl
			_toggle_pad(bl, Vector3(0.03, 0.012, 0.036), C_DARK)
			_label_quad("5 L BLADE", top * Vector3(-0.128, 0.002, 0.05), rt, fw, 0.011, C_LABEL)
			# The rear row: formation link (F), system voice (B), the screen look knob (F7), chaff (Y).
			var rn := ["form", "voice", "scrn", "chaff"]
			var rl := ["FORM", "VOICE", "SCRN", "CHAFF"]
			for i in 4:
				var x := -0.09 + i * 0.06
				_sw_pos[rn[i]] = Transform3D(top.basis, top * Vector3(x, 0.0, 0.125))
				_bx(Transform3D(top.basis, top * Vector3(x, 0.004, 0.125)), Vector3(0.034, 0.008, 0.034), C_YEL if rn[i] == "chaff" else C_DARK, R_HAZARD if rn[i] == "chaff" else R_WHITE)
				if _kit_on() and rn[i] != "scrn":
					_kit("btn_bezel", _sw_pos[rn[i]])
				_label_quad(rl[i], top * Vector3(x, 0.002, 0.097), rt, fw, 0.011, C_LABEL)
		else:
			# Weapon select (front, outboard: where the hand is seen to go), annunciator inboard.
			var wp := Transform3D(top.basis, top * Vector3(0.085, 0.0, -0.075))
			_sw_pos["wpn"] = wp
			_toggle_pad(wp, Vector3(0.042, 0.012, 0.06), C_DARK)
			_label_quad("ARMS", top * Vector3(0.085, 0.002, -0.135), rt, fw, 0.014, C_LABEL)
			_label_quad("PNTL", top * Vector3(0.085, 0.002, -0.017), rt, fw, 0.014, C_LABEL)
			_label_quad("WPN SEL", top * Vector3(0.085, 0.002, 0.012), rt, fw, 0.012, C_YEL)
			# The flight lead's WEAPONS HOLD / FREE (3): a lever of its own, under the selector.
			var od := Transform3D(top.basis, top * Vector3(0.092, 0.0, 0.058))
			_sw_pos["order"] = od
			_toggle_pad(od, Vector3(0.03, 0.012, 0.036), C_DARK)
			_label_quad("ORDER", top * Vector3(0.092, 0.002, 0.088), rt, fw, 0.011, C_LABEL)
			# The Type-79's release (5): a heavy lever inboard of ORDER (SwordCqb).
			var bd := Transform3D(top.basis, top * Vector3(0.128, 0.0, 0.02))
			_sw_pos["blade"] = bd
			_toggle_pad(bd, Vector3(0.03, 0.012, 0.036), C_DARK)
			_label_quad("5 R BLADE", top * Vector3(0.128, 0.002, 0.05), rt, fw, 0.011, C_LABEL)
			# The LASER-CLASS camera feed (M, scripts/laser_cam.gd): a push-button outboard behind the blade lever.
			_sw_pos["lcam"] = Transform3D(top.basis, top * Vector3(0.128, 0.0, 0.094))
			_bx(Transform3D(top.basis, top * Vector3(0.128, 0.004, 0.094)), Vector3(0.03, 0.008, 0.03), C_DARK, R_WHITE)
			if _kit_on():
				_kit("btn_bezel", _sw_pos["lcam"])
			_label_quad("M LCAM", top * Vector3(0.128, 0.002, 0.122), rt, fw, 0.011, C_LABEL)
			# High Altitude Flight (U) and the sensor feed (N): push-buttons in the strip under the annunciators.
			for pb: Array in [["haf", -0.092, "HAF"], ["feed", -0.01, "FEED"], ["radar", 0.072, "RDR"]]:
				var pz := -0.008
				_sw_pos[pb[0]] = Transform3D(top.basis, top * Vector3(pb[1], 0.0, pz))
				_bx(Transform3D(top.basis, top * Vector3(pb[1], 0.004, pz)), Vector3(0.034, 0.008, 0.034), C_DARK, R_WHITE)
				if _kit_on():
					_kit("btn_bezel", _sw_pos[pb[0]])
				_label_quad(pb[2], top * Vector3(pb[1] + 0.039, 0.002, pz), rt, fw, 0.011, C_LABEL)
			_lamp(top * Vector3(-0.075, 0.003, 0.118), rt, fw, 0.06, 0.03, "pntl", GREEN, _label_rect("PNTL"))
			_lamp(top * Vector3(-0.005, 0.003, 0.118), rt, fw, 0.06, 0.03, "arms", GREEN, _label_rect("ARMS"))
			_lamp(top * Vector3(0.07, 0.003, 0.118), rt, fw, 0.06, 0.036, "mw", RED, _label_rect("WARN"))
			# Master arm, across the middle: two guarded safety switches with their lamps.
			_label_rect("SAFE")
			_label_rect("ARMED")
			_quad(top * Vector3(-0.035, 0.001, 0.05), rt * 0.085, fw * 0.036, C_DARK, R_WHITE)
			var sn := ["sa_arms", "sa_pntl"]
			for k in 2:
				var x := -0.098 + k * 0.084
				var sp := Transform3D(top.basis, top * Vector3(x, 0.0, 0.054))
				_sw_pos[sn[k]] = sp
				_bx(Transform3D(top.basis, sp.origin + top.basis.y * 0.006), Vector3(0.032, 0.012, 0.04), C_YEL, R_HAZARD)
				if _kit_on():
					_kit("safety_collar", sp)
				_label_quad(["1 ARMS", "2 PNTL"][k], top * Vector3(x + 0.008, 0.002, 0.024), rt, fw, 0.012, C_LABEL)
				_sa_lamp[sn[k]] = _lamp_defs.size()
				_lamp(top * Vector3(x + 0.044, 0.003, 0.056), rt, fw, 0.044, 0.022, sn[k], RED, _label_rect("ARMED"))
			_label_quad("MASTER ARM", top * Vector3(-0.035, 0.002, 0.083), rt, fw, 0.011, C_YEL)
			var caps := [["HULL", "hull"], ["LATCH", "latch"], ["FUEL", "fuel"], ["OVHT", "ovht"],
				["L JMP", "ljmp"], ["R JMP", "rjmp"], ["L ARM", "larm"], ["R ARM", "rarm"],
				["LEGS", "legs"], ["SENS", "sens"], ["LASER", "laser"], ["BOOST", "boost"]]
			_quad(top * Vector3(-0.032, 0.001, -0.09), rt * 0.084, fw * 0.066, C_DARK, R_WHITE)
			for i in caps.size():
				var p := top * Vector3(-0.085 + (i % 3) * 0.053, 0.003, -0.135 + (i / 3) * 0.03)
				_lamp(p, rt, fw, 0.05, 0.026, caps[i][1], AMBER, _label_rect(caps[i][0]))


## Seat edges, headrest wings and the eject handle brackets.
func _seat() -> void:
	var sculpted := ck.lore or _seat_model()  # (LORE: the connect seat is the pod model's)
	for side: float in [-1.0, 1.0]:
		if not sculpted:
			_bx(Transform3D(Basis(), Vector3(side * 0.34, -0.86, 0.12)), Vector3(0.09, 0.22, 0.42), C_PAD, R_QUILT)
			_bx(Transform3D(Basis(), Vector3(side * 0.25, 0.02, 0.3)), Vector3(0.07, 0.3, 0.18), C_PAD, R_QUILT)
		# Bracket for the eject handle at the seat's front corner.
		_bx(Transform3D(Basis(), Vector3(side * 0.42, -1.03, -0.25)), Vector3(0.07, 0.09, 0.16), C_DARK, R_PLATE_DARK)
		_label_quad("EJECT", Vector3(side * 0.384, -1.035, -0.215), Vector3(0, 0, side), Vector3.UP, 0.025, C_YEL)
		_lamp(Vector3(side * 0.384, -1.035, -0.295), Vector3(0, 0, side), Vector3.UP, 0.03, 0.03, "eject", AMBER)


## The sculpted seat (the Developer 2026-10-23: "a bit more sculpted for a TSF pilot cockpit seat, proper head rest,
## stuff on the back the fortified suit would link to"): tools/blender/cockpit_seat.py -> assets/cockpit/seat.glb, in
## the cockpit's own space, vertex-coloured: the bucket and its cushion, the backrest's shell and pads, the headrest on
## its posts, the suit's shoulder and hip clamps and spine dock, the life-support pack, the pedestal on its rail. It
## replaces the box seat (pan, back, pedestal, bolsters, headrest wings); the eject handles and the pedal tracks stay.
## False if missing (the boxes then). --ck-seat=classic keeps the boxes (captures).
var _seat_sculpted := -1  # (-1 not yet looked; 0 the boxes; 1 the model)


func _seat_model() -> bool:
	if _seat_sculpted >= 0:
		return _seat_sculpted == 1
	_seat_sculpted = 0
	var path := "res://assets/cockpit/seat.glb"
	if "--ck-seat=classic" in OS.get_cmdline_user_args() or Cockpit.low_detail() or not ResourceLoader.exists(path):
		return false
	var sc := (load(path) as PackedScene).instantiate()
	var m := StandardMaterial3D.new()
	var tex := "res://assets/cockpit/seat_albedo.png"  # (its baked texture: the quilted pads, the composite, the metal, AO)
	if ResourceLoader.exists(tex):
		m.albedo_texture = load(tex)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
	m.roughness = 0.8
	m.metallic = 0.05
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		var s := MeshInstance3D.new()
		s.mesh = mi.mesh
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		_seat_sculpted = 1
	sc.free()
	return _seat_sculpted == 1


## The sticks get rubber boots (static) and a grip with a trigger guard, a red fire button and a hat.
func _sticks() -> void:
	for st in ck.sticks:
		if ck.stick_model:
			continue  # (the stick model has its own rubber boot)
		var base: Vector3 = st.position
		_bx(Transform3D(Basis(), base + Vector3(0, 0.02, 0)), Vector3(0.12, 0.04, 0.12), C_DARK, R_QUILT)
		_bx(Transform3D(Basis(), base + Vector3(0, 0.05, 0)), Vector3(0.08, 0.03, 0.08), C_DARK, R_QUILT)


func _build_moving() -> void:
	_build_kbd_cover()
	# Stick grip detail rides on the sticks.
	for st in ck.sticks:
		if not ck.triggers.is_empty():
			pass  # (the v2 stick model: its head cap's bezels, trigger guard and blade replace these boxes)
		else:
			_begin()
			_bx(Transform3D(Basis(), Vector3(0, 0.438, -0.01)), Vector3(0.05, 0.016, 0.05), C_DARK)  # hat base
			_bx(Transform3D(Basis(), Vector3(0, 0.442, -0.025)), Vector3(0.03, 0.004, 0.03), C_DARK)  # fire button's collar
			_bx(Transform3D(Basis(), Vector3(0, 0.33, -0.065)), Vector3(0.02, 0.06, 0.03), C_DARK)  # trigger
			_bx(Transform3D(Basis(), Vector3(0, 0.33, -0.085)), Vector3(0.05, 0.09, 0.012), C_PIPE)  # trigger guard
			_attach(st, _commit())
		# The red fire button on its own node, so it visibly sinks into the collar under the thumb.
		var btn := Node3D.new()
		st.add_child(btn)
		_fire_btn.append(btn)
		_begin()
		_bx(Transform3D(Basis(), Vector3(0, 0.448, -0.025)), Vector3(0.022, 0.012, 0.022), C_RED * 1.4)
		_attach(btn, _commit())
		if st == ck.sticks[1]:
			# The right grip's fire selector: a yellow tab behind the button, turned by the thumb.
			_selector = Node3D.new()
			_selector.position = Vector3(0, 0.447, 0.012)
			st.add_child(_selector)
			_begin()
			_bx(Transform3D(Basis(), Vector3(0, 0.002, 0)), Vector3(0.018, 0.006, 0.008), C_YEL)
			_bx(Transform3D(Basis(), Vector3(0, 0.002, -0.006)), Vector3(0.004, 0.007, 0.006), Color(0.9, 0.9, 0.85))
			_attach(_selector, _commit())
			_alt_tab = _stick_control(st, -1.0, "stick_tab")
		else:
			# The left grip's hat (zoom): a small cap that tips forward under the thumb.
			_hat = Node3D.new()
			_hat.position = Vector3(0, 0.446, 0.008)
			st.add_child(_hat)
			_begin()
			_bx(Transform3D(Basis(), Vector3(0, 0.004, 0)), Vector3(0.016, 0.008, 0.016), Color(0.55, 0.56, 0.6))
			_attach(_hat, _commit())
			_reload_btn = _stick_control(st, 1.0, "stick_cap")
	# Pod push-buttons and the screen knob (gesture()).
	for n in ["form", "voice", "chaff", "lcam", "haf", "feed", "radar"]:
		var bn := Node3D.new()
		bn.transform = _sw_pos[n]
		add_child(bn)
		_begin()
		if _kit_on():
			_kit("btn_cap_red" if n == "chaff" else "btn_cap", Transform3D())
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.013, 0)), Vector3(0.02, 0.01, 0.02), C_RED * 1.3 if n == "chaff" else Color(0.62, 0.64, 0.68))
		var cap := Node3D.new()
		bn.add_child(cap)
		_attach(cap, _commit())
		_buttons[n] = cap
	var kn := Node3D.new()
	kn.transform = _sw_pos["scrn"]
	add_child(kn)
	_knob = Node3D.new()
	kn.add_child(_knob)
	_begin()
	if _kit_on():
		_kit("knob", Transform3D())
	else:
		_bx(Transform3D(Basis(), Vector3(0, 0.015, 0)), Vector3(0.022, 0.016, 0.022), C_DARK)
		_bx(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 0.015, 0)), Vector3(0.022, 0.016, 0.022), C_DARK)
		_bx(Transform3D(Basis(), Vector3(0, 0.024, -0.006)), Vector3(0.004, 0.002, 0.012), Color(0.95, 0.95, 0.9))  # the pointer
	_attach(_knob, _commit())
	# Toggle levers.
	for n in ["noe", "hover", "assist", "wpn", "order", "sply", "blade", "blade_l", "units"]:
		if not _sw_pos.has(n):
			continue
		var sp: Transform3D = _sw_pos[n]
		var node := Node3D.new()
		node.transform = sp
		add_child(node)
		var big: bool = n == "wpn" or n == "order" or n == "blade" or n == "blade_l"
		_begin()
		if _kit_on():
			_kit("toggle_big" if big else "toggle_lever", Transform3D())
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.025 if big else 0.02, 0)), Vector3(0.012, 0.05 if big else 0.04, 0.012), Color(0.72, 0.72, 0.75))
			_bx(Transform3D(Basis(), Vector3(0, 0.05 if big else 0.04, 0)), Vector3(0.02, 0.02, 0.02) if big else Vector3(0.014, 0.012, 0.014), C_YEL if big else Color(0.8, 0.8, 0.8))
		var lever := Node3D.new()
		node.add_child(lever)
		if _kit_on():
			lever.position.y = KIT_PIVOT  # (swinging in the collar's mouth, not down at the panel: it came out of the collar off-centre)
		_attach(lever, _commit())
		_levers[n] = {"node": lever, "ang": 0.0, "shown": false}
	# The safety switches: a lever under a hinged red-and-yellow cover each.
	for n in SAFETIES:
		var sw0 := Node3D.new()
		sw0.transform = _sw_pos[n]
		add_child(sw0)
		var lv0 := Node3D.new()
		sw0.add_child(lv0)
		if _kit_on():
			lv0.position.y = KIT_SAFE_PIVOT
		_begin()
		if _kit_on():
			_kit("safety_lever", Transform3D())
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.017, 0)), Vector3(0.01, 0.034, 0.01), Color(0.75, 0.75, 0.78))
			_bx(Transform3D(Basis(), Vector3(0, 0.034, 0)), Vector3(0.014, 0.01, 0.014), C_RED * 1.4)
		_attach(lv0, _commit())
		_levers[n] = {"node": lv0, "ang": 0.0, "shown": true}
		var gd := Node3D.new()
		gd.position = Vector3(0, 0.012, 0.02)  # hinge at the back edge
		sw0.add_child(gd)
		_begin()
		# A thin lid with low side walls: shut, it sits over the lever; open, it stands up behind.
		if _kit_on():
			_kit("safety_cover", Transform3D())
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.034, -0.021)), Vector3(0.036, 0.006, 0.042), C_RED * 1.3, R_PLATE)
			for sx in [-0.016, 0.016]:
				_bx(Transform3D(Basis(), Vector3(sx, 0.018, -0.021)), Vector3(0.004, 0.028, 0.04), C_RED * 1.1)
		_bx(Transform3D(Basis(), Vector3(0, 0.038, -0.021)), Vector3(0.026, 0.002, 0.03), C_YEL, R_HAZARD)
		_attach(gd, _commit())
		_sa_guard[n] = {"node": gd, "ang": 1.9}
	# The self-destruct switch and its red hinged cover.
	var sd: Transform3D = _sw_pos["sd"]
	var sw := Node3D.new()
	sw.transform = sd
	add_child(sw)
	# The button itself: a fat red mushroom cap on a collar, driven home and latched (K, twice).
	_begin()
	if _kit_on():
		_kit("sd_collar", Transform3D())
	else:
		_bx(Transform3D(Basis(), Vector3(0, 0.008, 0)), Vector3(0.04, 0.008, 0.04), C_DARK)
	_attach(sw, _commit())
	_sd_btn = Node3D.new()
	sw.add_child(_sd_btn)
	_begin()
	if _kit_on():
		_kit("sd_button", Transform3D())
	else:
		_bx(Transform3D(Basis(), Vector3(0, 0.016, 0)), Vector3(0.016, 0.012, 0.016), Color(0.75, 0.75, 0.78))
		_bx(Transform3D(Basis(), Vector3(0, 0.026, 0)), Vector3(0.032, 0.01, 0.032), C_RED * 1.5)
		_bx(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 0.025, 0)), Vector3(0.03, 0.008, 0.03), C_RED * 1.4)
	_attach(_sd_btn, _commit())
	_guard = Node3D.new()
	_guard.position = Vector3(0, 0.012, 0.045)  # hinge at the back edge
	sw.add_child(_guard)
	_begin()
	if _kit_on():
		_kit("sd_cover", Transform3D())
	else:
		_bx(Transform3D(Basis(), Vector3(0, 0.03, -0.045)), Vector3(0.08, 0.06, 0.09), C_RED * 1.3, R_PLATE)
	_attach(_guard, _commit())
	# Eject handles: a yellow-black bar on two posts at each front seat corner.
	for side: float in [-1.0, 1.0]:
		var h := Node3D.new()
		h.position = Vector3(side * 0.42, -0.95, -0.25)
		add_child(h)
		_begin()
		_bx(Transform3D(Basis(), Vector3(0, 0.03, 0)), Vector3(0.035, 0.035, 0.15), C_YEL, R_HAZARD, {0: R_HAZARD, 1: R_HAZARD, 2: R_HAZARD, 3: R_HAZARD})
		for z in [-0.06, 0.06]:
			_bx(Transform3D(Basis(), Vector3(0, -0.01, z)), Vector3(0.02, 0.06, 0.02), C_DARK)
		_attach(h, _commit())
		_handles.append(h)
		_handle_rest.append(h.position)


# --- the pilot's arms ---

## Each arm in the pilot's suit (PilotFigure: the fortified suit, the Meshy hybrid and its gel
## variant all share it: docs/art/pilots/fortified_suit_concept.png): the navy-black sleeve, a
## charcoal pauldron edge and elbow pad, the charcoal forearm guard with the suit's blue trim line
## down it, the blue-lit wrist cuff, and a black glove (the back of the hand with its blue light,
## knuckle plate, four two-part fingers, a two-part thumb). Rounded, still very low poly: the sleeves,
## pads, guard and hand are smooth-shaded octagonal prisms (28 tris), the fingers smooth-shaded
## boxes (12); every part one instance of a shared unit mesh, as before.
func _build_arms() -> void:
	_hand_sig = [[], []]  # (new parts: pose them)
	_arm_sig = [[], []]
	_unit_oct = _prism_mesh(8)
	_unit_tube = _prism_mesh(8, false)
	_unit_box = _prism_mesh(4)
	var look := _body_look()
	var hs := _is_hardsuit(look)
	var trim := _hs_trim(look)
	var m_suit := _arm_mat(HS_SLEEVE if hs else C_SLEEVE)
	var m_hard := _arm_mat(HS_PLATE.darkened(0.15) if hs else C_ARMOUR.darkened(0.3))  # (the charcoal plates; the flood light lifts them)
	var m_shoulder := _arm_mat(HS_PLATE.darkened(0.25)) if hs else m_hard  # (the hardsuit: the sleeve's shoulder in the armour grey; the light grey plates sit on the torso)
	var m_elbow := _arm_mat(HS_SLEEVE.lightened(0.08)) if hs else m_hard  # (the hardsuit: fabric at the elbow, no pad)
	var m_cuff := _arm_mat(HS_COLLAR.darkened(0.25)) if hs else null  # (the hardsuit: a grey cuff, not lit)
	var m_lit := _arm_mat(trim * 0.6 if hs else Color(0.2, 0.4, 0.9))
	m_lit.emission_enabled = true
	m_lit.emission = trim if hs else PilotFigure.FS_LIGHT
	m_lit.emission_energy_multiplier = 0.45 if hs else 0.8
	var m_glove := _arm_mat(Color(0.1, 0.1, 0.125))
	var m_glove2 := _arm_mat(Color(0.14, 0.14, 0.17))
	var m_palm := _arm_mat(Color(0.085, 0.085, 0.105))
	var sk := _ckb != null  # (the skinned body draws the sleeves: their pivots stay, bare, for the pose code)
	if sk:  # the skinned hardsuit's gloves: one sleek near-black (the suit's gloves), the palm the same
		_unit_finger = _prism_mesh(6)
		m_glove = CockpitBody.glove_mat()
		m_glove2 = m_glove
		m_palm = m_glove
	for i in 2:
		var parts := {}
		for n in ["upper", "shoulder", "elbow", "fore", "wrist", "guard", "cuff"]:
			parts[n] = _part(self, {"upper": m_suit, "shoulder": m_shoulder, "elbow": m_elbow, "fore": m_suit,
				"wrist": m_suit, "guard": m_hard, "cuff": m_cuff if hs else m_lit}[n], _unit_tube if n == "fore" or n == "wrist" else _unit_oct, sk)
		parts["trim"] = _part(self, m_lit, null, sk)
		var hand := Node3D.new()
		add_child(hand)
		_hand_node.append(hand)
		parts["palm"] = _part(hand, m_palm, _palm_mesh() if sk else _unit_oct)
		parts["knuckle"] = _part(hand, m_hard, null, sk)
		parts["light"] = _part(hand, m_lit, null, sk)
		var fm: Mesh = _unit_finger if sk else null  # (the skinned body's gloves: rounder, six-sided fingers)
		for f in 4:
			parts["f%d0" % f] = _part(hand, m_glove, fm)
			parts["f%d1" % f] = _part(hand, m_glove2, fm)
		parts["t0"] = _part(hand, m_glove, fm)
		parts["t1"] = _part(hand, m_glove2, fm)
		_arm_mi.append(parts)


func _part(parent: Node3D, m: Material, mesh: Mesh = null, bare := false) -> Node3D:
	if bare:  # (a pivot the pose code moves, nothing drawn: the skinned body draws that part)
		var nd := Node3D.new()
		parent.add_child(nd)
		return nd
	var mi := MeshInstance3D.new()
	mi.mesh = mesh if mesh != null else _unit_box
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


var _unit_oct: ArrayMesh
var _unit_finger: ArrayMesh  # (the skinned body's glove fingers: a six-sided prism, 20 tris)


## The skinned body's glove palm: a rounded block (a low ellipsoid, 48 tris) in the palm's unit box, a little
## fuller than the box so its flat sides fill it (the knuckles' line and the wrist stay covered).
static func _palm_mesh() -> Mesh:
	var sm := SphereMesh.new()
	sm.radial_segments = 8
	sm.rings = 4
	sm.radius = 0.6
	sm.height = 1.15
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sm.get_mesh_arrays())
	return am
var _unit_tube: ArrayMesh  # (the octagon without its ends: the forearm and wrist sleeves, their ends always inside a pad or the cuff)


## The unit part mesh (it stands in for a unit box: -0.5..0.5, z along the part): an n-sided prism,
## its sides smooth-shaded (a rounded section under the per-vertex light), flat end caps. n = 4 is a
## box with rounded shading (12 tris), n = 8 an octagon (28 tris).
static func _prism_mesh(n: int, caps := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector2] = []
	for k in n:
		var th := TAU * (k + 0.5) / n
		ring.append(Vector2(cos(th), sin(th)) * (0.5 / cos(PI / n) if n == 4 else 0.53))
	for k in n:
		var a := ring[k]
		var b := ring[(k + 1) % n]
		var na := Vector3(a.x, a.y, 0).normalized()
		var nb := Vector3(b.x, b.y, 0).normalized()
		var p := [Vector3(a.x, a.y, -0.5), Vector3(b.x, b.y, -0.5), Vector3(b.x, b.y, 0.5), Vector3(a.x, a.y, 0.5)]
		var nn := [na, nb, nb, na]
		for j in [0, 2, 1, 0, 3, 2]:
			st.set_normal(nn[j])
			st.set_uv(Vector2(float(k + int(j == 1 or j == 2)) / n, 0.5 - p[j].z))
			st.add_vertex(p[j])
	for z: float in ([-0.5, 0.5] if caps else []):
		for k in range(1, n - 1):
			var t := [ring[0], ring[k], ring[k + 1]]  # (Godot's front faces wind clockwise seen from outside)
			if z > 0.0:
				t = [ring[0], ring[k + 1], ring[k]]
			for q: Vector2 in t:
				st.set_normal(Vector3(0, 0, signf(z)))
				st.set_uv(q + Vector2(0.5, 0.5))
				st.add_vertex(Vector3(q.x, q.y, z))
	return st.commit()


func _arm_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.9
	return PropDetail.std(m, "rough", 0.3)  # (the suit's weave and wear)


# --- the pilot's body and legs ---

## Torso pivot (the hips), the bone lengths, and the pedal angle.
const HIP_C := Vector3(0, -0.88, 0.12)
const THIGH := 0.46
const SHIN := 0.47
const PEDAL_TILT := 40.0  # degrees: toes forward and up
const C_SUIT := Color(0.12, 0.125, 0.16)  # the fortified suit's black (PilotFigure.FS_SUIT, a touch lifted for the cockpit's light)
const C_ARMOUR := Color(0.27, 0.28, 0.33)  # its charcoal plates (PilotFigure.FS_PLATE)
const C_CHEST := Color(0.36, 0.33, 0.9)  # the glossy blue-violet chest panel (PilotFigure.FS_PANEL)
const C_CHEST_MESHY := Color(0.28, 0.29, 0.7)  # the hybrid's chest plate (its Meshy texture's blue)
const C_CHEST_GEL := Color(0.49, 0.46, 0.87)  # the gel suit's glossy lavender gel (assets/pilots/meshy_gel_*)
const C_SLEEVE := Color(0.035, 0.038, 0.056)  # the arms' sleeves: the suit's navy black, darker than the body's (the flood light sits right by them)
const C_TRIM := Color(0.38, 0.62, 1.0)  # the suit's blue light trim (PilotFigure.FS_LIGHT, as a vertex colour)
const C_OLIVE := Color(0.32, 0.33, 0.19)  # webbing (the pedal straps)
const C_BOOT := Color(0.1, 0.1, 0.115)
# THE HARDSUIT (the Developer 2026-10-19, art-inbox/bestgirl.png; ChibiOutfits "hardsuit"): a sleek, tight
# navy fabric suit, its contours picked out in thin piping in the pilot's trim colour, subtle light grey plates
# on the shoulders, grey-blue at the knees and shins; no chest plate, no waist plates, no chest unit.
const HS_SUIT := Color("#262e40")
const HS_SLEEVE := Color("#1b2131")  # (darker by the console's flood light, as C_SLEEVE)
const HS_PLATE := Color("#56627a")
const HS_SHOULDER := Color("#8f97a6")
const HS_COLLAR := Color("#7d8596")


## The look wears the hardsuit (look "outfit"; a unit's own suit and the officers keep theirs).
static func _is_hardsuit(look: Dictionary) -> bool:
	return String(look.get("outfit", "")) == "hardsuit" and not look.has("suit_base") and not bool(look.get("officer", false))


## The hardsuit's piping colour: the wardrobe TRIM, else the pilot's own colour.
static func _hs_trim(look: Dictionary) -> Color:
	return ChibiOutfits.trim_colour(look, Chibi._col(look.get("suit"), Color("#d0302c")))
var _ofs := Vector3.ZERO  # _bx origin offset while building a moving part in its own frame
var _torso: Node3D
var _thigh: Array[Node3D] = []
var _shin: Array[Node3D] = []
var _pedal: Array[Node3D] = []
var _sway := Vector3.ZERO
var _sway_v := Vector3.ZERO
var _rud := 0.0  # rudder pedal travel, sprung (-1 left .. 1 right)
var _rud_v := 0.0
var _brace := 0.0  # knees braced against the G or a jolt, sprung
var _brace_v := 0.0
var _heading := INF
# THE PEDAL MOUNTS (the Developer 2026-11-01: "are the pedals connected physically to anything"): the old floor
# rails sat under the chin screen, out of sight. Now each rail lies on the chin screen's slope under its pedal, a
# carriage slides in it under the pedal's hinge, a strut joins them. (The rocker bar across the carriages and its
# centre slide went 2026-11-01, the Developer: "remove the T shaped cross support"; each rail now runs on down the
# screen to the floor, bolted there.)
const CHIN_O := Vector3(0, -1.0, -1.6)  # the chin screen's hinge on the sill (Cockpit: bot, fz) ...
const CHIN_U := Vector3(0, -0.53, 0.848)  # ... its slope, back and down under the feet (58 degrees) ...
const CHIN_N := Vector3(0, 0.848, 0.53)  # ... and its face's normal, up and back toward the pilot
const RAIL_END := 1.24  # the rails' foot down the slope, just past the screen's (1.2), on the floor
const FLOOR_Y := -1.65  # the cockpit floor's top (Cockpit: the floor box)
const PEDAL_HINGE := Vector3(0, -0.13, -0.06)  # the hinge block under the pedal's plate, in the pedal's frame
var _carr: Array[Node3D] = []
var _strut: Array[Node3D] = []
# THE FEET (the Developer 2026-11-01, every action its cockpit gesture): the feet work the pedals with the movement
# keys too: boost drives both pedals down, a jump stamps them, the hover holds them half down, sinking eases onto
# the heels, the hard dash kicks its side's pedal (both for forward, heels for back). Per foot (x left, y right), sprung.
var _press := Vector2.ZERO
var _press_v := Vector2.ZERO
var _feet_was := ""


## The seat pan and back, and the pedal tracks on the floor (all static, in the atlas mesh).
func _body_static() -> void:
	if not ck.lore and not _seat_model():  # (the box seat: the sculpted model's in its place; LORE: the connect seat)
		_bx(Transform3D(Basis(), Vector3(0, -0.98, 0.05)), Vector3(0.58, 0.07, 0.52), C_PAD, R_QUILT)
		_bx(Transform3D(Basis(), Vector3(0, -1.04, 0.05)), Vector3(0.62, 0.05, 0.56), C_DARK, R_PLATE_DARK)
		_bx(Transform3D(Basis(), Vector3(0, -1.35, 0.1)), Vector3(0.3, 0.6, 0.3), C_DARK, R_PLATE_DARK)  # seat pedestal
		_bx(Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, -0.55, 0.37)), Vector3(0.52, 0.8, 0.08), C_PAD, R_QUILT)
	# the pedal rails, on the chin screen's slope from under the pedals (0.707 down it) on past the screen's foot
	# (1.2) to the floor, a bolted shoe there
	var rb := Basis(Vector3.RIGHT, asin(CHIN_N.z))  # (y: the screen's normal, z: down its slope)
	var r0 := 0.707
	var r1 := RAIL_END
	var rc := CHIN_O + CHIN_U * ((r0 + r1) * 0.5)
	var rl := r1 - r0
	for x: float in [-0.18, 0.18]:
		var w := 0.1
		_bx(Transform3D(rb, rc + Vector3(x, 0, 0) + CHIN_N * 0.007), Vector3(w, 0.014, rl), C_FRAME, R_PLATE)
		_bx(Transform3D(rb, rc + Vector3(x, 0, 0) + CHIN_N * 0.0145), Vector3(w * 0.3, 0.002, rl - 0.04), C_DARK)  # the slot
		var stop := CHIN_O + CHIN_U * 1.147 + Vector3(x, 0, 0)  # (the carriage's travel's end)
		_bx(Transform3D(rb, stop + CHIN_N * 0.0145), Vector3(w, 0.003, 0.02), C_YEL, R_HAZARD)
		_label_quad("L RUD" if x < 0.0 else "R RUD", CHIN_O + CHIN_U * 0.742 + Vector3(x, 0, 0) + CHIN_N * 0.0165, Vector3.RIGHT, -CHIN_U, 0.025, C_LABEL * 0.8)
		var foot := CHIN_O + CHIN_U * r1 + Vector3(x, 0, 0)  # the shoe: the rail's end bolted to the floor
		_bx(Transform3D(Basis(), Vector3(foot.x, FLOOR_Y + 0.015, foot.z - 0.01)), Vector3(w + 0.04, 0.03, 0.09), C_DARK, R_PLATE_DARK)
		for bx: float in [-1.0, 1.0]:
			_bx(Transform3D(Basis(), Vector3(foot.x + bx * 0.055, FLOOR_Y + 0.033, foot.z - 0.01)), Vector3(0.014, 0.008, 0.014), C_FRAME)


## The pilot's torso (on a spring from the hips), thighs, shins, and boots on the pedals: each one
## merged mesh on the atlas material, seven draws in all.
func _build_body() -> void:
	var look: Dictionary = _body_look()
	var male := String(look.get("body", "female")) == "male"
	var outfit := PilotFigure.outfit_of(look)
	var hs := _is_hardsuit(look)
	var trim := _hs_trim(look)
	var meshy := outfit.begins_with("meshy") and not hs
	var acc := Color(0.85, 0.86, 0.9)
	if meshy:
		acc = C_TRIM  # (the hybrid and gel suits: no colour of the player's own, the suit's blue lights)
	elif look.has("suit"):
		acc = Color.html(String(look["suit"])).darkened(0.1)
	var chest_c := C_CHEST_GEL if outfit.begins_with("meshy_gel") else (C_CHEST_MESHY if meshy else C_CHEST)
	if outfit == "hardsuit":  # (the PILOT HARDSUIT: glossy black, the piping in the look's TRIM colour)
		chest_c = C_SUIT
		acc = ChibiOutfits.trim_colour(look, Color.html(String(look.get("suit", "#d8dce6"))))
	# the bust (PilotFigure.bust_of, as the 3D figure): 0..1 -> a soft dome 0..7.5 cm deep (the cockpit's
	# body runs ~1.3x the figure's scale); none for a man or at 0
	var bust := 0.0 if male else PilotFigure.bust_of(look)
	var bust_d := 0.075 * bust
	_bust_depth = bust_d
	var chest_w := 0.38 if male else 0.34
	var waist_w := 0.3 if male else 0.255
	var hip_w := 0.32 if male else 0.345
	var up := Vector3.UP
	var rx := Vector3.RIGHT
	var vert := Basis(rx, -PI * 0.5)  # (an _oc prism standing up: its z along y)
	_torso = Node3D.new()
	_torso.position = HIP_C
	add_child(_torso)
	_ofs = HIP_C - Vector3(0, 0, 0.05)  # built 5 cm back: the eyes sit ahead of the chest
	_begin()
	if _ckb != null:  # the skinned body (CockpitBody) draws the torso, thighs, shins and boots: only their pivots here
		_ofs = Vector3.ZERO
		for i in 2:
			for arr: Array in [_thigh, _shin]:
				var nd := Node3D.new()
				add_child(nd)
				arr.append(nd)
			_pedal.append(_pedal_mesh(false))
		return
	if hs:
		_hardsuit_torso(male, bust_d, chest_w, waist_w, hip_w, trim)
		_attach(_torso, _commit())
		_ofs = Vector3.ZERO
		_legs(male, trim, trim, true)
		return
	# Pelvis, waist, chest: the suit, plated; rounded (octagonal, smooth-shaded) sections.
	_oc(Transform3D(vert, Vector3(0, -0.87, 0.13)), Vector3(hip_w, 0.24, 0.14), C_SUIT)
	_oc(Transform3D(vert, Vector3(0, -0.7, 0.13)), Vector3(waist_w, 0.21, 0.24), C_SUIT, false)
	for k in 2:
		_bx(Transform3D(Basis(rx, -0.1), Vector3(0, -0.63 - k * 0.085, 0.025)), Vector3(waist_w * 0.72, 0.07, 0.03), C_ARMOUR * 0.92, R_PLATE)
	_oc(Transform3D(Basis(rx, 0.08) * vert, Vector3(0, -0.44, 0.11)), Vector3(chest_w, 0.25, 0.3), C_SUIT)
	_oc(Transform3D(vert, Vector3(0, -0.3, 0.11)), Vector3(chest_w * 0.9, 0.22, 0.05), C_SUIT * 1.3)
	if male:
		_bx(Transform3D(Basis(rx, 0.12), Vector3(0, -0.43, -0.025)), Vector3(chest_w * 0.8, 0.22, 0.035), chest_c, R_PLATE)
	else:
		for sd: float in [-1.0, 1.0]:
			var pb := Basis(up, -sd * 0.3) * Basis(rx, 0.15)
			var pc := Vector3(sd * 0.062, -0.43, -0.032)
			_bx(Transform3D(pb, pc), Vector3(0.13, 0.17, 0.042), chest_c, R_PLATE)
			if bust_d > 0.002:
				# the bust under the chest panel (the gel / the plate swells with it, as on the figure),
				# centred a little low on the panel's face
				_dome(pc + pb * Vector3(0, -0.012, -0.02), pb.x, pb.y, -pb.z, 0.068, 0.08, bust_d, chest_c)
		_bx(Transform3D(Basis(rx, 0.12), Vector3(0, -0.44, -0.02)), Vector3(0.05, 0.2, 0.03), chest_c * 0.85)
	# The suit's colour (the player's own on the fortified suit, the blue lights on the hybrids):
	# shoulder caps, chest flashes, the collar trim.
	for sd: float in [-1.0, 1.0]:
		_oc(Transform3D(Basis(up, PI * 0.5), Vector3(sd * (chest_w * 0.5 - 0.02), -0.3, 0.07)), Vector3(0.13, 0.05, 0.08), C_ARMOUR if meshy else acc * 0.85)
		if not meshy:  # (the chest flashes: the fortified suit's; the hybrids' blue is the yoke line and the limbs' trim)
			_bx(Transform3D(Basis(rx, 0.12), Vector3(sd * chest_w * 0.34, -0.335, -0.04)), Vector3(0.05, 0.028, 0.02), acc)
	_bx(Transform3D(Basis(), Vector3(0, -0.25, 0.2)), Vector3(0.2, 0.06, 0.04), C_ARMOUR * 0.6)  # collar, behind the neck
	_bx(Transform3D(Basis(), Vector3(0, -0.285, 0.0)), Vector3(chest_w * 0.6, 0.018 if not meshy else 0.008, 0.012), acc * 0.8)  # yoke trim
	if not meshy:
		_bx(Transform3D(Basis(rx, -0.1), Vector3(0, -0.57, -0.035)), Vector3(0.08, 0.055, 0.03), C_DARK, R_KEYS)  # chest unit
	# (No harness or seat belt: the Developer, 2026-10-13: the pilot sits in the suit alone.)
	_attach(_torso, _commit())
	_ofs = Vector3.ZERO
	_legs(male, acc, C_TRIM, false)


## Thighs (frame: z along the bone, y up off its top), shins (y forward off the shin front), and the boots on
## the pedals. acc: the accent; line: the trim lines; hs: the hardsuit's (fabric thighs with piping, slim plates).
func _legs(male: bool, acc: Color, line: Color, hs: bool) -> void:
	var suit := HS_SUIT if hs else C_SUIT
	for i in 2:
		var th := Node3D.new()
		add_child(th)
		_thigh.append(th)
		var tw := 0.17 if male else 0.162
		_begin()
		_oc(Transform3D(Basis(), Vector3(0, 0, THIGH * 0.5)), Vector3(tw, 0.145, THIGH + 0.06), suit, false)
		if hs:  # the hardsuit's thigh: fabric, its contour picked out in piping down both edges
			for ex: float in [-1.0, 1.0]:
				_bx(Transform3D(Basis(), Vector3(ex * tw * 0.36, 0.068, THIGH * 0.52)), Vector3(0.006, 0.006, THIGH * 0.85), line)
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.074, THIGH * 0.58)), Vector3(0.11, 0.02, THIGH * 0.55), C_ARMOUR, R_PLATE)
			for ex: float in [-0.052, 0.052]:  # the blue trim along the plate's edges
				_bx(Transform3D(Basis(), Vector3(ex, 0.085, THIGH * 0.58)), Vector3(0.005, 0.004, THIGH * 0.5), line)
			_bx(Transform3D(Basis(), Vector3(0, 0.083, THIGH * 0.8)), Vector3(0.11, 0.008, 0.02), acc)
		_attach(th, _commit())
		var sh := Node3D.new()
		add_child(sh)
		_shin.append(sh)
		_begin()
		_oc(Transform3D(Basis(), Vector3(0, 0, SHIN * 0.5)), Vector3(0.135, 0.13, SHIN), suit, false)
		var plate := HS_PLATE if hs else C_ARMOUR
		var pw := 0.08 if hs else 0.11  # (the hardsuit's shin plate: slimmer)
		_bx(Transform3D(Basis(), Vector3(0, 0.07 if hs else 0.072, SHIN * 0.5)), Vector3(pw, 0.016 if hs else 0.02, SHIN * 0.62), plate, R_PLATE)
		for ex: float in [-1.0, 1.0]:
			_bx(Transform3D(Basis(), Vector3(ex * (pw * 0.5 - 0.003), 0.08, SHIN * 0.5)), Vector3(0.005, 0.004, SHIN * 0.56), line)
		_bx(Transform3D(Basis(), Vector3(0, 0.035, 0.0)), Vector3(0.13 if hs else 0.145, 0.11 if hs else 0.12, 0.13 if hs else 0.14), plate * 1.05, R_PLATE)  # knee pad
		if hs:
			_bx(Transform3D(Basis(), Vector3(0, 0.092, -0.01)), Vector3(0.022, 0.006, 0.022), Color("#ff3a3a"))  # the knee light
		else:
			_bx(Transform3D(Basis(), Vector3(0, 0.097, 0.0)), Vector3(0.06, 0.008, 0.06), acc)
		_attach(sh, _commit())
		_pedal.append(_pedal_mesh(true))


## The pedal (frame: origin at the ankle, -z toward the toe, y off the sole), with the classic body's boot on it
## (boot) or bare for the skinned body's own boot (its straps then over the boot's instep).
func _pedal_mesh(boot: bool) -> Node3D:
	var pd := Node3D.new()
	add_child(pd)
	_begin()
	if boot:
		_bx(Transform3D(Basis(), Vector3(0, 0.0, 0.0)), Vector3(0.135, 0.15, 0.14), C_BOOT)
		_bx(Transform3D(Basis(), Vector3(0, 0.065, 0.0)), Vector3(0.13, 0.03, 0.14), C_ARMOUR * 0.7)  # boot cuff
		_bx(Transform3D(Basis(), Vector3(0, -0.055, -0.09)), Vector3(0.12, 0.08, 0.26), C_BOOT)
		_bx(Transform3D(Basis(), Vector3(0, -0.045, -0.2)), Vector3(0.1, 0.06, 0.07), C_ARMOUR * 0.6)  # toe cap
		_bx(Transform3D(Basis(), Vector3(0, -0.1, -0.075)), Vector3(0.115, 0.024, 0.3), Color(0.05, 0.05, 0.05))
		for z: float in [-0.06, 0.02]:
			_bx(Transform3D(Basis(), Vector3(0, -0.01, z)), Vector3(0.125, 0.018, 0.022), C_OLIVE)  # pedal strap
		_bx(Transform3D(Basis(), Vector3(0, -0.123, -0.08)), Vector3(0.16, 0.022, 0.33), C_FRAME, R_PLATE)
		_bx(Transform3D(Basis(), Vector3(0, -0.12, -0.24)), Vector3(0.16, 0.03, 0.02), C_YEL, R_HAZARD)
		_bx(Transform3D(Basis(), Vector3(0, -0.152, -0.06)), Vector3(0.09, 0.045, 0.07), C_DARK)  # the hinge block
	else:
		_rudder_pedal()
	_attach(pd, _commit())
	_pedal_mount()
	return pd


## A pedal's mount (_update_body places it): the carriage in its rail, the strut up to the pedal's hinge.
func _pedal_mount() -> void:
	var c := Node3D.new()
	add_child(c)
	_carr.append(c)
	_begin()  # (frame: y the screen's normal, z down the slope; origin on the rail's top)
	_bx(Transform3D(Basis(), Vector3(0, 0.01, 0)), Vector3(0.11, 0.02, 0.12), C_DARK, R_PLATE_DARK)
	for sx: float in [-1.0, 1.0]:  # the clevis cheeks either side of the hinge block
		_bx(Transform3D(Basis(), Vector3(sx * 0.05, 0.03, 0.0)), Vector3(0.01, 0.03, 0.05), C_FRAME)
	_attach(c, _commit())
	var st := Node3D.new()
	add_child(st)
	_strut.append(st)
	_begin()  # (unit length along +y: scaled to the gap)
	_bx(Transform3D(Basis(), Vector3(0, 0.5, 0)), Vector3(0.03, 1.0, 0.03), C_PIPE)
	_attach(st, _commit())


## The skinned body's rudder pedal (the Developer 2026-10-19: believable mech pedals, not stacked boxes), in the
## pedal's frame (the ankle; -z the toe, y off the sole, the boot's sole at y -0.112): a ribbed plate with a
## raised heel cup (back and side walls), a toe clamp arched over the boot's instep on two posts, the hazard
## edge across the toe, and under it the hinge block on its arm down to the floor rail. Atlas boxes, ~170 tris.
func _rudder_pedal() -> void:
	var y0 := -0.112  # the plate's top (the sole)
	_bx(Transform3D(Basis(), Vector3(0, y0 - 0.011, -0.075)), Vector3(0.15, 0.022, 0.34), C_FRAME, R_PLATE, {2: R_RIVET_H})
	for k in 3:  # the tread ribs under the ball of the foot
		_bx(Transform3D(Basis(), Vector3(0, y0 + 0.002, -0.12 - k * 0.035)), Vector3(0.12, 0.004, 0.01), C_DARK)
	_bx(Transform3D(Basis(), Vector3(0, y0 - 0.004, -0.25)), Vector3(0.15, 0.03, 0.022), C_YEL, R_HAZARD)  # the hazard toe edge
	# the heel cup: a back wall and low side walls round the heel
	_bx(Transform3D(Basis(Vector3.RIGHT, 0.15), Vector3(0, y0 + 0.03, 0.093)), Vector3(0.15, 0.065, 0.014), C_PANEL)
	for sx: float in [-1.0, 1.0]:
		_bx(Transform3D(Basis(), Vector3(sx * 0.07, y0 + 0.018, 0.045)), Vector3(0.012, 0.04, 0.1), C_PANEL)
		# the toe clamp's posts, and the arch over the instep
		_bx(Transform3D(Basis(), Vector3(sx * 0.068, y0 + 0.06, -0.105)), Vector3(0.012, 0.12, 0.03), C_DARK)
	_bx(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 0.01, -0.105)), Vector3(0.148, 0.014, 0.036), C_OLIVE)  # the strap
	_bx(Transform3D(Basis(), Vector3(0, 0.019, -0.105)), Vector3(0.04, 0.012, 0.03), C_PIPE)  # its buckle
	# under the plate: the hinge block (its strut down to the rail's carriage: _pedal_mount)
	_bx(Transform3D(Basis(), Vector3(0, y0 - 0.04, -0.06)), Vector3(0.09, 0.045, 0.07), C_DARK)


## The hardsuit's torso (in _torso's frame, after _begin): tight navy fabric over the same rounded sections, no
## plates on the chest or waist; the yoke and a slim collar in grey; small light grey shoulder plates; the trim's
## piping down the chest's contours (out round the bust on a woman), the yoke line and the waist seam.
func _hardsuit_torso(male: bool, bust_d: float, chest_w: float, waist_w: float, hip_w: float, trim: Color) -> void:
	var up := Vector3.UP
	var rx := Vector3.RIGHT
	var vert := Basis(rx, -PI * 0.5)
	_oc(Transform3D(vert, Vector3(0, -0.87, 0.13)), Vector3(hip_w, 0.24, 0.14), HS_SUIT)
	_oc(Transform3D(vert, Vector3(0, -0.7, 0.13)), Vector3(waist_w, 0.21, 0.24), HS_SUIT, false)
	_oc(Transform3D(Basis(rx, 0.08) * vert, Vector3(0, -0.44, 0.11)), Vector3(chest_w, 0.25, 0.3), HS_SUIT)
	_oc(Transform3D(vert, Vector3(0, -0.3, 0.11)), Vector3(chest_w * 0.9, 0.22, 0.05), HS_COLLAR.darkened(0.35))  # the yoke
	if not male and bust_d > 0.002:
		for sd: float in [-1.0, 1.0]:  # the bust, in the suit's fabric (no plate over it)
			var pb := Basis(up, -sd * 0.3) * Basis(rx, 0.15)
			var pc := Vector3(sd * 0.062, -0.43, -0.032)
			_dome(pc + pb * Vector3(0, -0.012, 0.0), pb.x, pb.y, -pb.z, 0.07, 0.085, bust_d + 0.01, HS_SUIT * 1.06)
	for sd: float in [-1.0, 1.0]:
		# the shoulder plates: small, light grey
		_oc(Transform3D(Basis(up, PI * 0.5), Vector3(sd * (chest_w * 0.5 - 0.02), -0.3, 0.07)), Vector3(0.12, 0.04, 0.075), HS_SHOULDER.darkened(0.3))  # (toned: right under the eyes)
		# the piping down the torso's sides, on the suit (the contour that frames the chest from above)
		_bx(Transform3D(Basis(Vector3.FORWARD, -sd * 0.12), Vector3(sd * (chest_w * 0.5 - 0.004), -0.5, 0.06)), Vector3(0.006, 0.32, 0.006), trim)
	_bx(Transform3D(Basis(), Vector3(0, -0.25, 0.2)), Vector3(0.18, 0.05, 0.035), HS_COLLAR)  # the collar, behind the neck
	_bx(Transform3D(Basis(), Vector3(0, -0.285, 0.0)), Vector3(chest_w * 0.5, 0.004, 0.006), trim * 0.75)  # yoke piping
	_bx(Transform3D(Basis(), Vector3(0, -0.76, -0.005)), Vector3(waist_w * 0.8, 0.006, 0.01), trim * 0.8)  # the waist seam

var _bust_depth := 0.0  # m: the bust's dome (0: none)


# --- the skinned body (CockpitBody, 2026-10-19) ---

## The pilot's body in the cockpit: "skinned" (the default: CockpitBody, the 3D pilot's hardsuit body cut down
## for the cockpit, one connected skinned mesh driven from the pose code's joints) or "classic" (the
## procedural prisms and boxes, in the look's suit). --ck-body=classic|skinned; classic too whenever the
## skinned assets are missing. docs/cockpit_body.md.
static var body_style := "skinned"
var _ckb: CockpitBody = null
var _arm_j: Array = [[], []]  # per side: [shoulder, elbow, wrist, pole] as _pose_arm last posed it
var _hip_off := Vector3.ZERO  # the hip joints' sway (_update_body)
var _ck_tests := false
var _ck_gest: Array = []  # --ck-gesture=name@s,...: [name, at] still to fire
var _ck_dump := ""  # --ckbody-dump=path: the rest frames (for tools/blender/cockpit_body.py)
var _ck_hold := "--ck-hold" in OS.get_cmdline_user_args()
var _ck_cam: Camera3D = null
var _ck_rud := INF
var _ck_press := Vector2(INF, INF)  # (captures: --ck-press=<l>[,<r>] holds the feet's press there, -1..1.3)
var _ck_fire := "--ck-fire" in OS.get_cmdline_user_args()
var _ck_seq: Array = []  # --ck-seq=<s>:<cmd>;...: [at, cmd, value] still to apply (captures)
var _ck_stick := Vector2(INF, INF)  # (captures: the right stick held there, fwd / side -1..1)


func _ckb_setup() -> void:
	var style := body_style
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ck-body="):
			style = a.substr(10)
		elif a.begins_with("--ck-gesture="):
			for g in a.substr(13).split(","):
				var v := g.split("@")
				_ck_gest.append([v[0], float(v[1]) if v.size() > 1 else 2.0])
		elif a.begins_with("--ckbody-dump="):
			_ck_dump = a.substr(14)
		elif a.begins_with("--ck-cam="):
			_ck_tests = true
		elif a.begins_with("--ck-rudder="):
			_ck_rud = float(a.substr(12))
		elif a.begins_with("--ck-press="):
			var v := a.substr(11).split_floats(",")
			_ck_press = Vector2(v[0], v[1] if v.size() > 1 else v[0])
		elif a.begins_with("--ck-stick="):
			var v := a.substr(11).split_floats(",")
			_ck_stick = Vector2(v[0], v[1] if v.size() > 1 else 0.0)
		elif a.begins_with("--ck-seq="):
			for it in a.substr(9).split(";"):
				var c := it.split(":", true, 1)
				var kv := c[1].split("=", true, 1)
				_ck_seq.append([float(c[0]), kv[0], kv[1] if kv.size() > 1 else ""])
	_ck_tests = _ck_tests or not _ck_gest.is_empty() or _ck_dump != "" or not _ck_seq.is_empty()
	if style != "skinned":
		return
	var b := CockpitBody.new()
	if not b.setup(_body_look()):
		b.free()
		return
	_ckb = b
	add_child(b)
	if _glog or "--prof" in OS.get_cmdline_user_args():
		LogBatch.out("CKBODY skinned: %d tris, one draw" % b.tris)


## The skinned body's bone frames (CockpitBody.BONES), from the posed pivots and joints: each a frame on its
## joint, z down the limb (the next joint), y the limb's front (the arms: the elbow's inside; the thighs: up;
## the shins: forward), the hands the hand nodes, the feet the pedals.
func _ckb_frames() -> Array[Transform3D]:
	var f: Array[Transform3D] = []
	f.resize(CockpitBody.BONES)
	var hips := Transform3D(Basis(), CockpitBody.HIPS + _hip_off)
	var tor: Transform3D = _torso.transform
	f[CockpitBody.B_HIPS] = hips
	f[CockpitBody.B_TORSO] = tor
	f[CockpitBody.B_MID] = hips.interpolate_with(tor, 0.5)
	for i in 2:
		var j: Array = _arm_j[i]
		if j.is_empty():
			return []
		var sh: Vector3 = j[0]
		var e: Vector3 = j[1]
		var w: Vector3 = j[2]
		var yu: Vector3 = -(j[3] as Vector3)
		var hx := _hand_node[i].transform
		f[CockpitBody.B_CLAV + i] = Transform3D(tor.basis, sh)
		f[CockpitBody.B_UPPER + i] = CockpitBody.frame(sh, e - sh, yu)
		f[CockpitBody.B_FORE + i] = CockpitBody.frame(e, w - e, hx.basis.y.normalized() * 0.6 + yu * 0.4)
		f[CockpitBody.B_HAND + i] = hx
		f[CockpitBody.B_THIGH + i] = _thigh[i].transform
		f[CockpitBody.B_SHIN + i] = _shin[i].transform
		f[CockpitBody.B_FOOT + i] = _pedal[i].transform
	return f


## Tests: --ck-gesture=<name>@<s>[,...] plays those gestures (GESTURES; or the pod switches noe, hover,
## assist, sply, wpn, sa_arms, sa_pntl, sdsw) at those seconds; --ckbody-dump=<path> writes the body's rest
## frames at 2.5 s (tools/blender/cockpit_body.py builds the mesh on them).
func _ckb_tests() -> void:
	for g: Array in _ck_gest.duplicate():
		if _t >= float(g[1]):
			_ck_gest.erase(g)
			var nm: String = g[0]
			LogBatch.out("CKBODY test gesture %s at %.2f s (game %.2f s)" % [nm, _t, Time.get_ticks_msec() / 1000.0])
			if GESTURES.has(nm) and (nm != "wpn" or ck.lore):
				gesture(nm)
			elif nm in ["noe", "hover", "assist", "sply"]:
				_start(0, {"name": nm, "t": 0.0, "dur": 0.55})
			elif nm in ["wpn"]:
				_start(1, {"name": nm, "t": 0.0, "dur": 0.6})
			elif SAFETIES.has(nm):
				_safety_job(nm, true)
			elif nm == "sdsw":
				_start(0, {"name": "sdsw", "t": 0.0, "dur": 0.95, "hit": 0.24, "snd": "sw_heavy"})
	# (captures: --ck-seq=<s>:<cmd>;... in one run: at those seconds stick=<fwd>,<side> (the right stick held
	# there, -1..1; "stick=off" lets go), rud=<-1..1>, look=<yaw>,<pitch> (the head, degrees), cam=x,y,z@tx,ty,tz
	# (an outside view, cockpit space) or cam=eye (the pilot's own))
	for q: Array in _ck_seq.duplicate():
		if _t < float(q[0]):
			continue
		_ck_seq.erase(q)
		var val: String = q[2]
		LogBatch.out("CKBODY seq %s=%s at %.2f s" % [q[1], val, _t])
		match String(q[1]):
			"stick":
				var v := val.split_floats(",")
				_ck_stick = Vector2(INF, INF) if val == "off" else Vector2(v[0], v[1] if v.size() > 1 else 0.0)
			"rud":
				_ck_rud = float(val)
			"look":
				var v := val.split_floats(",")
				ck._look_test = Vector2(v[0], v[1] if v.size() > 1 else 0.0)
			"cam":
				if val == "eye":
					if _ck_cam != null:
						_ck_cam.queue_free()
						_ck_cam = null
					ck.pilot_cam.make_current()
				else:
					var v := val.split("@")
					var p := v[0].split_floats(",")
					var tq := v[1].split_floats(",")
					if _ck_cam == null:
						_ck_cam = Camera3D.new()
						_ck_cam.fov = 60.0
						_ck_cam.near = 0.02
						ck.add_child(_ck_cam)
					_ck_cam.look_at_from_position(Vector3(p[0], p[1], p[2]), Vector3(tq[0], tq[1], tq[2]))
	# (captures: --ck-cam=x,y,z@tx,ty,tz views the cockpit from there, looking at the target, cockpit space)
	if _ck_cam == null and _ck_seq.is_empty():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ck-cam="):
				var v := a.substr(9).split("@")
				var p := v[0].split_floats(",")
				var q := v[1].split_floats(",")
				_ck_cam = Camera3D.new()
				_ck_cam.fov = 60.0
				_ck_cam.near = 0.02
				ck.add_child(_ck_cam)
				_ck_cam.look_at_from_position(Vector3(p[0], p[1], p[2]), Vector3(q[0], q[1], q[2]))
	if _ck_cam != null:
		_ck_cam.make_current()
	# (captures: --ck-hold holds every test gesture at its moment of contact)
	if _ck_hold:
		for i in 2:
			var tk: Dictionary = _task[i]
			if not tk.is_empty():
				tk["dur"] = 99.0
				tk["t"] = minf(float(tk["t"]), float(tk.get("hit", 0.26)) + 0.02)
	if _ck_dump != "" and _t >= 2.5:
		_ckb_dump(_ck_dump)
		_ck_dump = ""


func _ckb_dump(path: String) -> void:
	var fr: Array[Transform3D] = _ckb_frames()
	var out := {"frames": [], "wofs": [], "eye": [], "joints": []}
	var tf := func(x: Transform3D) -> Array:
		return [x.basis.x.x, x.basis.x.y, x.basis.x.z, x.basis.y.x, x.basis.y.y, x.basis.y.z,
			x.basis.z.x, x.basis.z.y, x.basis.z.z, x.origin.x, x.origin.y, x.origin.z]
	for x in fr:
		out["frames"].append(tf.call(x))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		out["wofs"].append([s * 0.057, -0.004, 0.072])
		var j: Array = _arm_j[i]
		var row := []
		for v: Vector3 in [j[0], j[1], j[2], _thigh[i].position, _shin[i].position, _pedal[i].position]:
			row.append([v.x, v.y, v.z])
		out["joints"].append(row)
	var eye: Vector3 = ck.pilot_cam.position
	out["eye"] = [eye.x, eye.y, eye.z]
	# the 3D figure's bust blend shape at bust 1 (PilotFigure._skin_bust_mesh), its moved vertices in the GLB
	# mesh's own space: [x, y, z, dx, dy, dz] (the Blender script matches them to its vertices)
	var ss: Dictionary = PilotFigure._skin_src(false)
	var m: ArrayMesh = ss["near_mesh"]
	var bust := []
	if m.get_blend_shape_count() > 0:
		var base: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var sh: PackedVector3Array = (m.surface_get_blend_shape_arrays(0)[0] as Array)[Mesh.ARRAY_VERTEX]
		for k in base.size():
			var d := sh[k] - base[k]
			if d.length() > 1e-6:
				bust.append([base[k].x, base[k].y, base[k].z, d.x, d.y, d.z])
	out["bust_female"] = bust
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string(JSON.stringify(out))
	fa.close()
	LogBatch.out("CKBODY rest frames -> %s (%d bust verts)" % [path, bust.size()])


## --ckbody-bench (tests): the pilot body's cost, in the run: every half second the body (arms,
## hands, torso, thighs, shins) is shown or hidden, the same frames otherwise; the cockpit view's
## (root viewport's) GPU time (median), draws and primitives per state, and the body's posing CPU.
## A CKBODY line at exit.
var _bench_on := "--ckbody-bench" in OS.get_cmdline_user_args()
var _bench_t := 0.0
var _bench_acc := [[0.0, 0.0, 0.0, 0], [0.0, 0.0, 0.0, 0]]  # per state (hidden, shown): draws, prims, pose us, frames
var _bench_gpu := [[], []]
var _bench_vis: Array[Node3D] = []


func _bench_tick(dt: float, pose_us: int) -> void:
	var rid := get_viewport().get_viewport_rid()
	if _bench_vis.is_empty():
		RenderingServer.viewport_set_measure_render_time(rid, true)
		if _ckb != null:
			_bench_vis.append(_ckb)
		for parts: Dictionary in _arm_mi:
			for k in parts:
				_bench_vis.append(parts[k])
		for nd: Node3D in [_torso] + Array(_thigh) + Array(_shin):
			for c in nd.get_children():
				if c is MeshInstance3D:
					_bench_vis.append(c)
	_bench_t += dt
	var shown := int(_bench_t * 2.0) % 2 == 0
	var st := 1 if shown else 0
	if fmod(_bench_t, 0.5) > 0.15 and _bench_t > 3.0:  # (each state settled; the first seconds not counted)
		var a: Array = _bench_acc[st]
		(_bench_gpu[st] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		a[0] += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		a[1] += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		a[2] += pose_us
		a[3] += 1
	for nd in _bench_vis:
		nd.visible = shown


func _exit_tree() -> void:
	if not _bench_on:
		return
	var r := []
	for st in 2:
		var a: Array = _bench_acc[st]
		var n := maxi(int(a[3]), 1)
		var g: Array = (_bench_gpu[st] as Array).duplicate()
		g.sort()
		r.append([g[g.size() / 2] if not g.is_empty() else 0.0, a[0] / n, a[1] / n, a[2] / n, a[3]])
	LogBatch.out("CKBODY " + ("skinned (%d tris)" % _ckb.tris if _ckb != null else "classic") + " body shown: cockpit GPU %.3f ms, %.1f draws, %.0f primitives (%d frames); hidden: %.3f ms, %.1f draws, %.0f primitives (%d frames); the body: %+.3f ms GPU, %+.1f draws, %+.0f primitives; posing %.1f us/frame; bust %.3f m" % [
		r[1][0], r[1][1], r[1][2], r[1][4], r[0][0], r[0][1], r[0][2], r[0][4],
		r[1][0] - r[0][0], r[1][1] - r[0][1], r[1][2] - r[0][2], (r[0][3] * r[0][4] + r[1][3] * r[1][4]) / maxf(r[0][4] + r[1][4], 1.0), _bust_depth])


## Whose body the cockpit wears: the flying pilot's look. Tests: --ck-look=<female|male>[:<bust 0..1>][:<outfit>]
## (e.g. female:1:meshy_gel) overrides it (cockpit captures of each build); a debug scene's "pilot_look" too.
func _body_look() -> Dictionary:
	var look: Dictionary = Pilots.flying_look()
	var dl: Dictionary = DebugScenes.preset(DebugScenes.current).get("pilot_look", {}) if DebugScenes.current != "" else {}
	if not dl.is_empty():  # (a debug scene's own pilot: the COCKPIT BODY scenes)
		look = look.duplicate()
		look.merge(dl, true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ck-look="):
			var v := a.substr(10).split(":")
			look = look.duplicate()
			look["body"] = v[0]
			if v.size() > 1 and v[1] != "":
				look["bust"] = float(v[1])
			if v.size() > 2:
				look["outfit"] = v[2]
			if v.size() > 3:  # (the pilot's own colour, e.g. d0302c: the hardsuit's piping)
				look["suit"] = "#" + v[3]
			if v.size() > 4:  # (the rank: ChibiOutfits.RANK_MARKS, e.g. ACE: the bars on the plates)
				look["rank"] = v[4]
	return look


## An octagonal prism (the rounded stand-in for a _bx box: 8 smooth-shaded sides along the local z,
## flat ends; the section's size.x by size.y, its length size.z): 28 tris.
func _oc(xf: Transform3D, size: Vector3, col: Color, caps := true) -> void:
	var c := xf.origin - _ofs
	var b := xf.basis
	var uv := (R_WHITE.position + R_WHITE.size * 0.5) / AT
	var ring: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	for k in 8:
		var th := TAU * (k + 0.5) / 8.0
		var q := Vector3(cos(th) * size.x * 0.53, sin(th) * size.y * 0.53, 0.0)
		ring.append(q)
		nrm.append(b * Vector3(cos(th) / size.x, sin(th) / size.y, 0.0).normalized())
	var hz := b.z * size.z * 0.5
	for k in 8:
		var k2 := (k + 1) % 8
		var p := [c + b * ring[k] - hz, c + b * ring[k2] - hz, c + b * ring[k2] + hz, c + b * ring[k] + hz]
		var nn := [nrm[k], nrm[k2], nrm[k2], nrm[k]]
		for j in [0, 2, 1, 0, 3, 2]:
			var n: Vector3 = nn[j]
			var fc: Color = col * (0.86 + 0.14 * n.y)  # (a little baked light, as _bx: tops lighter)
			fc.a = 1.0
			_st.set_normal(n)
			_st.set_color(fc)
			_st.set_uv(uv)
			_st.add_vertex(p[j])
	for e: float in ([-1.0, 1.0] if caps else []):
		var n := b.z * e
		var fc: Color = col * (0.86 + 0.14 * n.y)
		fc.a = 1.0
		for k in range(1, 7):
			var t := [ring[0], ring[k], ring[k + 1]] if e < 0.0 else [ring[0], ring[k + 1], ring[k]]
			for q: Vector3 in t:
				_st.set_normal(n)
				_st.set_color(fc)
				_st.set_uv(uv)
				_st.add_vertex(c + b * q + hz * e)
	tris += 28 if caps else 16


## A soft dome on a surface (the bust): base ellipse rw x rh round c in the right/up plane, `depth`
## out along `out`: round (a (1 - r^2)^0.6 profile, fuller below: ^0.45), the gentler slope above
## (^0.9) and the apex a little low (as PilotFigure's bust: a softer slope over a fuller lower
## half). 8 sides x 3 rings: 40 tris. The upper half a touch lighter (the panel's gloss).
func _dome(c: Vector3, right: Vector3, up: Vector3, out: Vector3, rw: float, rh: float, depth: float, col: Color) -> void:
	var rs := [1.0, 0.8, 0.45, 0.0]
	var uv := (R_WHITE.position + R_WHITE.size * 0.5) / AT
	var pts := []  # [ring][k] -> [pos, normal]
	for r: float in rs:
		var row := []
		for k in 8:
			var th := TAU * k / 8.0
			var cs := cos(th)
			var sn := sin(th)
			var pw := lerpf(0.6, 0.9, maxf(sn, 0.0)) if sn >= 0.0 else lerpf(0.6, 0.45, -sn)
			var h := depth * pow(1.0 - r * r, pw)
			var re := minf(r, 0.93)  # (the slope just inside the rim: the rim's own is vertical)
			var dh := -2.0 * re * pw * depth * pow(1.0 - re * re, pw - 1.0)
			var p := c - _ofs + right * cs * r * rw + up * (sn * r * rh - 0.18 * h) + out * h
			var n := (out - right * dh * cs / rw - up * dh * sn / rh).normalized()
			row.append([p, n])
		pts.append(row)
	var emit := func(a: Array, bb: Array, cc: Array) -> void:
		# (front faces wind clockwise seen from outside: (b - a) x (c - a) points in)
		var tri := [a, bb, cc]
		if ((bb[0] - a[0]) as Vector3).cross(cc[0] - a[0]).dot(out) > 0.0:
			tri = [a, cc, bb]
		for v: Array in tri:
			var n: Vector3 = v[1]
			var fc: Color = col * (0.92 + 0.14 * maxf(n.dot(up), 0.0))
			fc.a = 1.0
			_st.set_normal(n)
			_st.set_color(fc)
			_st.set_uv(uv)
			_st.add_vertex(v[0])
	for j in 3:
		for k in 8:
			var k2 := (k + 1) % 8
			if j < 2:
				emit.call(pts[j][k], pts[j][k2], pts[j + 1][k2])
				emit.call(pts[j][k], pts[j + 1][k2], pts[j + 1][k])
			else:
				emit.call(pts[j][k], pts[j][k2], pts[3][0])
	tris += 40




## A bone frame from a to b: z along it, y toward the hint.
func _bone(a: Vector3, b: Vector3, hint: Vector3) -> Transform3D:
	var zn := (b - a).normalized()
	var x := hint.cross(zn).normalized()
	return Transform3D(Basis(x, zn.cross(x), zn), a)


## The body: the torso sways and settles on a spring with the G and jolts, the feet work the
## rudder pedals with the turns, and the knees brace on hard G and landings.
func _update_body(dt: float, p: PilotMech, side: float, twist: float) -> void:
	var live := p.alive and p.phase == "mech"
	# Turn rate from the hull's heading (a right turn: the heading falls).
	var fz := p.render_basis().z
	var hd := atan2(fz.x, fz.z)
	var rate := 0.0
	if _heading != INF and dt > 0.0:
		rate = angle_difference(_heading, hd) / dt
	_heading = hd
	var rud_t := clampf(side - twist * 0.6 - rate * 0.5, -1.0, 1.0) if live else 0.0
	if _ck_rud != INF:  # (tests: --ck-rudder=<-1..1> holds the pedals there)
		rud_t = _ck_rud
	var brace_t := clampf(ck.g_load.length() / 0.045 + ck.trauma * 1.2, 0.0, 1.0) if live else 0.0
	var press_t := Vector2.ZERO
	var feet := ""
	if live:
		if p.hd_phase in [HardDash.PHASE_WIND, HardDash.PHASE_BURN] and p.hd_k >= 0:
			press_t = [Vector2(1.2, 1.2), Vector2(-0.6, -0.6), Vector2(1.3, -0.3), Vector2(-0.3, 1.3), Vector2(1.4, 1.4), Vector2(-0.7, -0.7), Vector2(1.5, 1.5)][p.hd_k]  # (UP: both stamped to the floor; DOWN: back on the heels; THE BIG JUMP: both driven through the floor)
			feet = "dash kick " + HardDash.NAMES[p.hd_k]
		elif p._held("jump", "jump"):
			press_t = Vector2(1.0, 1.0)
			feet = "stamp (jump)"
		elif p.boosting:
			press_t = Vector2(0.8, 0.8)
			feet = "both down (boost)"
		elif p._held("descend", "descend"):
			press_t = Vector2(-0.4, -0.4)
			feet = "on the heels (sink)"
		elif p.hover and not p.grounded:
			press_t = Vector2(0.4, 0.4)
			feet = "half down (hover)"
	if _ck_press.x != INF:
		press_t = _ck_press
	if _glog and feet != _feet_was and feet != "":
		LogBatch.out("GESTURE feet: %s" % feet)
	_feet_was = feet
	var n := clampi(ceili(dt / 0.008), 1, 8)
	var sdt := dt / n
	var want := (ck.g_load * 0.75 + ck.head_off * 0.3) if live else Vector3.ZERO
	for _j in n:
		_sway_v += ((want - _sway) * 160.0 - _sway_v * 13.0) * sdt
		_sway += _sway_v * sdt
		_rud_v += ((rud_t - _rud) * 120.0 - _rud_v * 14.0) * sdt
		_rud += _rud_v * sdt
		_brace_v += ((brace_t - _brace) * 220.0 - _brace_v * 18.0) * sdt
		_brace += _brace_v * sdt
		_press_v += ((press_t - _press) * 200.0 - _press_v * 16.0) * sdt
		_press += _press_v * sdt
	var sw := _sway.limit_length(0.08)
	_pos(_torso, HIP_C + Vector3(sw.x * 0.15, sw.y * 0.5, sw.z * 0.15))
	_rot(_torso, Vector3(sw.z / 0.55, 0.0, -sw.x / 0.55))
	var br := clampf(_brace, -0.3, 1.3)
	_hip_off = Vector3(sw.x * 0.1, sw.y * 0.3, 0.0)
	var rb := Basis(Vector3.RIGHT, asin(CHIN_N.z))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		# Linked pedals: the turn side's foot pushes forward, the other comes back.
		var pr := clampf(_press[i], -0.8, 1.5)
		var push := -_rud * s * 0.055 - br * 0.018 - pr * 0.035
		var ankle := Vector3(s * 0.18, -1.3 - br * 0.004, -0.7 + push)
		var pxf := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(PEDAL_TILT - _rud * s * 6.0 - br * 5.0 - pr * 9.0)), ankle)
		_xf(_pedal[i], pxf)
		# the mount: the carriage in the rail right under the hinge, the strut between
		var hinge := pxf * PEDAL_HINGE
		var sa := clampf((hinge - CHIN_O).dot(CHIN_U), 0.77, 1.1)  # (along the slope: kept in the rail)
		var cp := CHIN_O + CHIN_U * sa + CHIN_N * 0.014 + Vector3(s * 0.18, 0, 0)
		_xf(_carr[i], Transform3D(rb, cp))
		var pin := cp + CHIN_N * 0.02
		var gap := maxf((hinge - pin).length(), 0.001)
		var sy := (hinge - pin) / gap
		var sx := (Vector3.RIGHT - sy * sy.x).normalized()
		_xf(_strut[i], Transform3D(Basis(sx, sy * gap, sx.cross(sy)), pin))
		var hip := Vector3(s * 0.115, -0.87, 0.14) + Vector3(sw.x * 0.1, sw.y * 0.3, 0.0)
		var d := ankle - hip
		var L := clampf(d.length(), 0.1, THIGH + SHIN - 0.002)
		var dn := d.normalized()
		var x := (THIGH * THIGH - SHIN * SHIN + L * L) / (2.0 * L)
		var h := sqrt(maxf(THIGH * THIGH - x * x, 0.0))
		# Knees a little apart; braced, they draw in and lift.
		var pole := Vector3(s * (0.45 - br * 0.3), 1.0, -0.4)
		pole = (pole - dn * pole.dot(dn)).normalized()
		var knee := hip + dn * x + pole * h
		_thigh[i].transform = _bone(hip, knee, Vector3.UP)
		_shin[i].transform = _bone(knee, ankle, Vector3(0, 0.3, -1.0))


# --- lamps ---

var _lamp_mm_mat: Material


func _build_lamps() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
uniform sampler2D atlas : filter_nearest;
varying vec4 v_rect;
void vertex() { v_rect = INSTANCE_CUSTOM; }
void fragment() {
	float m = texture(atlas, v_rect.xy + UV * v_rect.zw).r;
	ALBEDO = COLOR.rgb * (0.25 + 0.75 * m);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_lamp_mm_mat = sm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_lamp_mm = MultiMesh.new()
	_lamp_mm.transform_format = MultiMesh.TRANSFORM_3D
	_lamp_mm.use_colors = true
	_lamp_mm.use_custom_data = true
	_lamp_mm.mesh = q
	_lamp_mm.instance_count = _lamp_defs.size()
	for i in _lamp_defs.size():
		var d: Dictionary = _lamp_defs[i]
		_lamp_mm.set_instance_transform(i, d["xf"])
		var r: Rect2 = d["rect"]
		_lamp_mm.set_instance_custom_data(i, Color(r.position.x / AT, r.position.y / AT, r.size.x / AT, r.size.y / AT))
		_lamp_mm.set_instance_color(i, Color(0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _lamp_mm
	mmi.material_override = sm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _lamp(c: Vector3, right: Vector3, up: Vector3, w: float, h: float, key: String, col: Color, rect := R_LENS) -> void:
	var n := right.cross(up).normalized()
	_lamp_defs.append({"xf": Transform3D(Basis(right.normalized() * w, up.normalized() * h, n), c + n * 0.002), "rect": rect, "key": key, "col": col, "ph": _rng.randf() * 10.0})


func _lamp_colour(key: String, base: Color, ph: float, s: Dictionary) -> Color:
	if not s["alive"]:
		return Color(0, 0, 0)
	var blink: bool = s["blink"]
	var lit := 0.0
	var col := base
	var downed: bool = s["downed"]
	match key:
		"mc":
			lit = (1.0 if blink else 0.15) if s["caution"] else 0.0
		"mw":
			lit = (1.0 if blink else 0.15) if s["warning"] else 0.0
		"sd":
			lit = (1.0 if blink else 0.2) if s["sd"] else (0.6 if s["confirm"] else 0.0)
		"eject":
			lit = (1.0 if blink else 0.3) if s["sd"] or downed else (0.7 if s["can_eject"] else 0.0)
		_:
			if downed:
				return base * 0.05  # the power's gone: dark glass
	match key:
		"link0", "link1", "link2":
			lit = 1.0 if fmod(_t * 0.7 + ph, 1.6) > 0.15 else 0.2
		"data":
			lit = 1.0 if sin(_t * 3.0 + ph * 7.0) + sin(_t * 7.3 + ph) > 0.4 else 0.15
		"pwr":
			lit = 0.9
		"pntl":
			lit = 1.0 if s["pntl"] else 0.0
		"sa_arms", "sa_pntl":
			col = RED if _levers[key]["shown"] else GREEN
			lit = 1.0
		"arms":
			lit = 0.0 if s["pntl"] else 1.0
		"boost":
			lit = 1.0 if s["boost"] else 0.0
		"sply":
			lit = (1.0 if blink else 0.35) if Game.supply_link == 2 else (1.0 if Game.supply_link == 1 else 0.0)
		"latch":
			col = RED
			lit = (1.0 if blink else 0.3) if s["latched"] > 0 else 0.0
		"fuel":
			var pr: float = s["prop"]
			col = RED if pr < 10.0 else AMBER
			lit = (1.0 if blink else 0.3) if pr < 10.0 else (1.0 if pr < 25.0 else 0.0)
		"ovht":
			col = RED if s["overheated"] else AMBER
			lit = 1.0 if s["overheated"] or s["heat"] > 75.0 else 0.0
		"laser":
			var lv: int = s["laser"]
			col = RED if lv >= 2 else AMBER
			lit = (1.0 if blink or lv == 3 else 0.3) if lv >= 2 else (0.8 if lv == 1 else 0.0)
		"hull", "ljmp", "rjmp", "larm", "rarm", "legs", "sens":
			var v: float = s["parts"][key]
			col = RED if v <= 0.0 or v < 0.3 else AMBER
			lit = (1.0 if blink else 0.3) if v <= 0.0 else (1.0 if v < 0.6 else 0.0)
			if lit <= 0.0 and String(s["servo"]).contains(key):  # (SERVO OVERLOAD: the strained joints blink: ServoStrain)
				lit = 1.0 if blink else 0.3
	if lit <= 0.0:
		return col * 0.06
	return col * lit


# --- per frame ---

func update(dt: float, p: PilotMech, lasers: LaserNet) -> void:
	_t += dt
	_kbd_tick(dt)
	var lr: LastResort = Game.last_resort
	var sd_on := lr != null and lr.sd_running()
	var confirm := lr != null and lr.confirm_t > 0.0
	var can_ej := lr != null and lr.can_eject()
	var pntl: bool = Game.weapons != null and Game.weapons.use_pintles

	# Inputs, as the mech reads them (keys or the autopilot).
	var fwd := p._axis("back", "fwd", "w")
	var side := p._axis("left", "right", "d")
	var twist := p._axis("roll_right", "roll_left", "roll")
	var jump := 1.0 if p._held("jump", "jump") else 0.0
	var desc := 1.0 if p._held("descend", "descend") else 0.0
	var boost := 1.0 if p.boosting else 0.0
	var fire_l := (p.input_enabled and Input.is_action_pressed("fire_l")) or bool(p.auto.get("fire", false))
	var fire_r := (p.input_enabled and Input.is_action_pressed("fire_r")) or bool(p.auto.get("fire", false))
	if _ck_fire:  # (tests: --ck-fire holds both thumbs down on the fire buttons)
		fire_l = true
		fire_r = true
	if _ck_stick.x != INF:  # (captures: --ck-stick=<fwd>,<side> / --ck-seq stick= hold the right stick there)
		fwd = _ck_stick.x
		side = _ck_stick.y
	if p.br_t >= 0.0:
		# THE BARREL ROLL (PilotMech.br_t; every action its cockpit gesture): the stick twisted to its stop and thrown over the roll's way
		twist = p.br_dir
		side = -p.br_dir
	if not p.alive or p.phase != "mech":
		fwd = 0.0
		side = 0.0
		twist = 0.0
		jump = 0.0
		desc = 0.0
		boost = 0.0
		fire_l = false
		fire_r = false

	# Sticks on springs: right stick flies (push/pull, deflect, twist), left is the throttle
	# (forward on boost, back to climb, down to sink).
	var want: Array[Vector3] = [
		Vector3(-0.3 * boost - 0.08 * p.throttle + 0.2 * jump - 0.12 * desc, twist * 0.15, -side * 0.1),
		Vector3(-fwd * 0.35, twist * 0.28, -side * 0.35)]
	# THE HARD DASH (PilotMech, HardDash; every action its cockpit gesture): the crouch, the left hand slams the
	# throttle through its gate to the stop, the right jinks the stick hard over the dash's way; the brake: the
	# throttle hauled back, the stick pulled to centre against it.
	# The VERTICAL one (Alt + Space / Alt + C): UP, the throttle slammed to the stop and the stick hauled back into the
	# lap; DOWN, the throttle punched forward and the stick shoved hard forward; the brake: the throttle hauled back,
	# the stick checked the other way.
	# THE LATCH (PilotMech.wl_t; every action its cockpit gesture): braced on the surface, the left hand hauls the throttle
	# right back and the right drags the stick into the lap, both held hard against the stop, ready to kick.
	if p.alive and p.phase == "mech" and p.wl_t >= 0.0:
		want[0] = Vector3(0.5, 0.0, 0.0)
		want[1] = Vector3(0.55, 0.0, 0.0)
		if _glog and p.wl_count != _wl_seen:
			_wl_seen = p.wl_count
			LogBatch.out("GESTURE latch: both hands (throttle hauled back, the stick dragged into the lap)")
	elif p.alive and p.phase == "mech" and p.hd_phase != HardDash.PHASE_NONE and p.hd_k == HardDash.K_JUMP:
		# THE BIG JUMP (Alt + Space on the legs): the crouch, both hands hauled in and braced; the launch, the throttle slammed to
		# the stop and the stick hauled back into the lap; the arc, eased off and held; the retro, the throttle hauled back and
		# the stick checked; the plant, both braced against the stops.
		match p.hd_phase:
			HardDash.PHASE_WIND:
				want[0] = Vector3(0.3, 0.0, 0.0)
				want[1] = Vector3(0.35, 0.0, 0.0)
			HardDash.PHASE_BURN:
				var launch := p._hd_t < HardDash.JUMP_LAUNCH + 0.25
				want[0] = Vector3(-0.6 if launch else -0.2, 0.0, 0.0)
				want[1] = Vector3(0.7 if launch else 0.15, 0.0, 0.0)
			HardDash.PHASE_BRAKE:
				want[0] = Vector3(0.4, 0.0, 0.0)
				want[1] = Vector3(0.3, 0.0, 0.0)
			HardDash.PHASE_RECOVER:
				want[0] = Vector3(0.3, 0.0, 0.0)
				want[1] = Vector3(0.25, 0.0, 0.0)
		if _glog and p.hd_count != _hd_seen:
			_hd_seen = p.hd_count
			LogBatch.out("GESTURE hard_dash: both hands (braced in the crouch, then the throttle slammed to the stop and the stick hauled back: THE BIG JUMP)")
	elif p.alive and p.phase == "mech" and p.hd_phase != HardDash.PHASE_NONE and HardDash.is_vert(p.hd_k):
		var up := p.hd_k == HardDash.K_UP
		match p.hd_phase:
			HardDash.PHASE_WIND, HardDash.PHASE_BURN:
				want[0] = Vector3(-0.55 if up else -0.45, 0.0, 0.0)
				want[1] = Vector3(0.65 if up else -0.75, 0.0, 0.0)
			HardDash.PHASE_BRAKE:
				want[0] = Vector3(0.35, 0.0, 0.0)
				want[1] = Vector3(-0.25 if up else 0.3, 0.0, 0.0)
		if _glog and p.hd_count != _hd_seen:
			_hd_seen = p.hd_count
			LogBatch.out("GESTURE hard_dash: both hands (%s)" % ("throttle slammed to the stop, the stick hauled back: UP" if up else "throttle punched forward, the stick shoved forward: DOWN"))
	elif p.alive and p.phase == "mech" and p.hd_phase != HardDash.PHASE_NONE and HardDash.is_level(p.hd_k):
		var hl: Vector2 = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)][p.hd_k]  # (fwd, side)
		match p.hd_phase:
			HardDash.PHASE_WIND, HardDash.PHASE_BURN:
				want[0] = Vector3(-0.55, 0.0, -hl.y * 0.12)
				want[1] = Vector3(-hl.x * 0.6, 0.0, -hl.y * 0.6)
			HardDash.PHASE_BRAKE:
				want[0] = Vector3(0.35, 0.0, 0.0)
				want[1] = Vector3(hl.x * 0.25, 0.0, hl.y * 0.25)
		if _glog and p.hd_count != _hd_seen:
			_hd_seen = p.hd_count
			LogBatch.out("GESTURE hard_dash: both hands (throttle slammed to the stop, the stick jinked %s)" % HardDash.NAMES[p.hd_k])
	for i in 2:
		# (in steps of 1/30 s at most, as the hands' below: a frame of 80 ms made it run away, and the hands on it, 2026-12-22)
		var parts := clampi(ceili(dt * 30.0 - 0.01), 1, 8)
		for _j in parts:
			var acc := (want[i] - _stick_ang[i]) * 260.0 - _stick_vel[i] * 15.0
			_stick_vel[i] += acc * dt / parts
			_stick_ang[i] += _stick_vel[i] * dt / parts
		_rot(ck.sticks[i], _stick_ang[i])

	# A new flight input on a stick takes that hand back off a soft gesture (once it has clicked).
	var hin: Array = [Vector4(boost, jump, desc, twist), Vector4(fwd, side, twist, 0.0)]
	for i in 2:
		var hv: Vector4 = hin[i]
		var hp: Vector4 = _hand_in[i]
		if (hv - hp).length() > 0.5:
			var st: Dictionary = _task[i]
			if st.get("soft", false) and float(st["t"]) > float(st["hit"]) + 0.05:
				if _glog:
					LogBatch.out("GESTURE %s cut short at %.2f s: flight input" % [st["name"], st["t"]])
				_task[i] = {}
			var tg: Dictionary = _thumb_g[i]
			if not tg.is_empty() and float(tg["t"]) > float(tg["hit"]) + 0.03:
				_thumb_g[i] = {}
		_hand_in[i] = hin[i]

	# Events that send a hand off the stick.
	var now := {"pntl": pntl, "hover": p.hover and p.hover_assist, "noe": p.noe, "assist": p.assist, "confirm": confirm, "sd": sd_on}
	if _prev.is_empty():
		_prev = now.duplicate()
		for n in ["noe", "hover", "assist"]:
			_levers[n]["shown"] = bool(now[n])
		_levers["wpn"]["shown"] = pntl
	for n in SAFETIES:
		now[n] = Game.weapons != null and not bool(Game.weapons.safe[SAFETIES[n]])  # armed
	if _prev.is_empty() or not _prev.has("sa_arms"):
		_prev.merge(now)
	if not ck.lore and pntl != bool(_prev["pntl"]):
		_start(1, {"name": "wpn", "t": 0.0, "dur": 0.6})
	for n in SAFETIES:
		if bool(now[n]) != bool(_prev[n]):
			_safety_job(n, bool(now[n]))
	for n in ["noe", "hover", "assist"]:
		if bool(now[n]) != bool(_prev[n]) and not sd_on and not (not _task[0].is_empty() and _task[0]["name"] == "units"):
			_start(0, {"name": n, "t": 0.0, "dur": 0.55})  # (not over the UNITS switch's throw: C C out of jump mode is that one)
	# The SUPPLY LINK (scripts/resupply.gd): the left hand throws it as a resupply connects and back as it lets go.
	now["sply"] = Game.supply_link > 0
	if _prev.has("sply") and bool(now["sply"]) != bool(_prev["sply"]) and not sd_on and not confirm:
		_start(0, {"name": "sply", "t": 0.0, "dur": 0.6, "hit": 0.26, "snd": "sw_detent"})
	if confirm and not bool(_prev["confirm"]):
		_start(0, {"name": "guard", "t": 0.0, "dur": 99.0, "hit": 0.22, "snd": "sw_cover"})
	if sd_on and not bool(_prev["sd"]):
		_start(0, {"name": "sdsw", "t": 0.0, "dur": 0.95, "hit": 0.24, "snd": "sw_heavy"})
	_prev = now
	for i in 2:
		if not _task[i].is_empty():
			var tk: Dictionary = _task[i]
			var t0: float = tk["t"]
			tk["t"] = t0 + dt
			_contact(tk, t0)
			if tk["name"] == "guard" and not confirm:
				tk["dur"] = 0.0
			if float(tk["t"]) > float(tk["dur"]):
				_task[i] = {}
		if not _thumb_g[i].is_empty():
			var tg: Dictionary = _thumb_g[i]
			var g0: float = tg["t"]
			tg["t"] = g0 + dt
			_contact(tg, g0)
			if float(tg["t"]) > float(tg["dur"]):
				_thumb_g[i] = {}

	# Switchgear follows the hand: a lever throws when the finger gets there.
	now["order"] = WeaponsOrder.hold
	now["blade"] = Game.sword != null and Game.sword.hand_mask() == 0 and (Game.sword.pylon_out(1) if Game.sword.dual_fitted() else Game.sword.drawn)  # (a hand-carried sword never came off the pylon: the lever stays home)
	now["blade_l"] = Game.sword != null and Game.sword.pylon_out(0)
	now["units"] = not p.units_cut  # (C C: off for the fall; C again: back on, the retro-burn)
	for n in ["noe", "hover", "assist", "wpn", "order", "sply", "blade", "blade_l", "units"]:
		if not _levers.has(n):
			continue
		var tk2: Dictionary = _task[1 if n in ["wpn", "order", "blade"] else 0]
		if tk2.is_empty() or tk2["name"] != n or float(tk2["t"]) > 0.24:
			_levers[n]["shown"] = bool(now["pntl" if n == "wpn" else n])
	for n in SAFETIES:
		var tk3: Dictionary = _task[1]
		var lever_up: bool = now[n]
		var cover_up: bool = now[n]
		if not tk3.is_empty() and tk3["name"] == n:
			var tt3: float = tk3["t"]
			if tk3["arm"]:  # lift the cover, then throw the lever
				cover_up = tt3 > 0.2
				lever_up = tt3 > 0.45
			else:  # lever down, then the cover shut over it
				cover_up = tt3 < 0.5
				lever_up = tt3 < 0.25
		_levers[n]["shown"] = lever_up
		var g: Dictionary = _sa_guard[n]
		g["ang"] = lerpf(float(g["ang"]), 1.9 if cover_up else 0.0, 1.0 - exp(-18.0 * dt))
		_rot(g["node"], Vector3(g["ang"], 0, 0))
	# The self-destruct button: driven down with the fingers and latched there while it counts.
	var sd_down := 0.0
	if sd_on:
		sd_down = 1.0
		if not _task[0].is_empty() and _task[0]["name"] == "sdsw":
			sd_down = smoothstep(0.12, 0.24, float(_task[0]["t"]))
	if not _task[0].is_empty() and _task[0]["name"] == "sdab":
		sd_down = 1.0 - smoothstep(0.2, 0.34, float(_task[0]["t"]))  # (latched till the fingers haul it up)
		if float(_task[0]["t"]) < 0.2:
			_sd_push = 1.0
	_sd_push = move_toward(_sd_push, sd_down, dt * 12.0)
	_pos_y(_sd_btn, -0.011 * _sd_push)
	# Pod buttons sink under the fingertip; the knob turns with the twist; the grip's selector and
	# hat follow the thumb.
	for n in _buttons:
		var dn := 0.0
		var tb: Dictionary = _task[1 if n in ["lcam", "haf", "feed", "radar"] else 0]  # (those are on the right pod)
		if not tb.is_empty() and tb["name"] == n:
			dn = _bump(float(tb["t"]), float(tb["hit"]), 0.07)
		_pos_y(_buttons[n], -BTN_PUSH * dn)
	var tq: Dictionary = _task[0]
	var twist_k := 0.0
	if not tq.is_empty() and tq["name"] == "scrn":
		twist_k = _knob_twist(float(tq["t"]), float(tq["hit"]))
		if float(tq["t"]) >= float(tq["hit"]):
			twist_k = 0.0  # (past the detent: the new step holds it)
	_knob_ang = lerpf(_knob_ang, -0.6 * (float(_knob_step) + twist_k), 1.0 - exp(-30.0 * dt))
	_rot(_knob, Vector3(_knob.rotation.x, _knob_ang, _knob.rotation.z))
	if Game.weapons != null:
		var want_sel: float = [0.45, 0.0, -0.45][maxi(Weapons.FIRE_MODES.find(Weapons.fire_mode), 0)]
		var ts: Dictionary = _thumb_g[1]
		if not ts.is_empty() and float(ts["t"]) < float(ts["hit"]):
			want_sel = _sel_ang  # (it turns when the thumb gets there)
		_sel_ang = lerpf(_sel_ang, want_sel, 1.0 - exp(-40.0 * dt))
		_rot(_selector, Vector3(_selector.rotation.x, _sel_ang, _selector.rotation.z))
	var th: Dictionary = _thumb_g[0]
	var th_reload: bool = not th.is_empty() and th["name"] == "reload"
	_rot(_hat, Vector3(-0.35 * (_thumb_push(th) if not th.is_empty() and not th_reload else 0.0), _hat.rotation.y, _hat.rotation.z))
	if _reload_btn != null:
		_pos_y(_reload_btn, STICK_BTN.y - 0.0032 * (_thumb_push(th) if th_reload else 0.0))
	if _alt_tab != null:
		var t1: Dictionary = _thumb_g[1]
		if t1.is_empty() or t1["name"] != "alt120" or float(t1["t"]) >= float(t1["hit"]):  # (it flips when the thumb gets there)
			_alt_ang = lerpf(_alt_ang, 0.4 if _alt_on else -0.4, 1.0 - exp(-40.0 * dt))
		_rot(_alt_tab, Vector3(_alt_ang, 0.0, 0.0))
	for n in _levers:
		var lv: Dictionary = _levers[n]
		lv["ang"] = lerpf(float(lv["ang"]), 0.5 if lv["shown"] else -0.5, 1.0 - exp(-30.0 * dt))
		_rot(lv["node"], Vector3(lv["ang"], 0, 0))
	var guard_open: bool = sd_on or (confirm and not _task[0].is_empty() and float(_task[0]["t"]) > 0.22) \
		or (not _task[0].is_empty() and _task[0]["name"] == "sdab" and float(_task[0]["t"]) < 0.58)
	_guard_ang = lerpf(_guard_ang, 1.9 if guard_open else 0.0, 1.0 - exp(-18.0 * dt))
	_rot(_guard, Vector3(_guard_ang, 0, 0))

	# Eject handles (the yellow-black bars by the seat's front corners, down at the floor in the pilot's view): yanked
	# up hard once the pilot goes (EJECTION v2: a long, visible pull, 0.12 s), sinking back slower when let go (a jam:
	# J again yanks them again).
	_pull = move_toward(_pull, 1.0 if _pulling else 0.0, dt / (0.12 if _pulling else 0.35))
	for i in 2:
		_pos(_handles[i], _handle_rest[i] + Vector3(0, 0.22, 0.07) * smoothstep(0.0, 1.0, _pull))

	var t0 := Time.get_ticks_usec() if _bench_on else 0
	_update_body(dt, p, side, twist)
	fire = [fire_l, fire_r]
	_update_hands(dt, p, sd_on, can_ej, fire_l, fire_r)
	if _ckb != null:
		_ckb.pose(_ckb_frames())
	if _ck_tests:
		_ckb_tests()
	if _bench_on:
		_bench_tick(dt, Time.get_ticks_usec() - t0)

	# Lamps: ~20 Hz is plenty for blinkers, and only changed colours are written.
	_lamp_acc += dt
	if _lamp_acc < 0.05 and not _lamp_last.is_empty():
		return
	_lamp_acc = fmod(_lamp_acc, 0.05)
	if _lamp_last.size() != _lamp_defs.size():
		_lamp_last.resize(_lamp_defs.size())
		_lamp_last.fill(Color(-1, -1, -1))
	var parts := {"hull": p.part_ratio("torso"), "ljmp": p.part_ratio("l_jump"), "rjmp": p.part_ratio("r_jump"),
		"larm": p.part_ratio("l_arm"), "rarm": p.part_ratio("r_arm"), "legs": minf(p.part_ratio("l_leg"), p.part_ratio("r_leg")),
		"sens": p.part_ratio("head")}
	var worst := 1.0
	for k in parts:
		worst = minf(worst, float(parts[k]))
	var lvl: int = lasers.level if lasers else 0
	var s := {"alive": p.alive and p.phase == "mech", "downed": p.downed, "blink": fmod(_t, 0.5) < 0.25,
		"sd": sd_on, "confirm": confirm, "can_eject": can_ej, "pntl": pntl, "boost": p.boosting,
		"latched": p.latched, "prop": p.propellant, "heat": p.heat, "overheated": p.overheated,
		"laser": lvl, "parts": parts, "servo": ("legs" if p.servo.legs else "larm rarm") if p.servo.overload else ""}
	s["warning"] = p.latched > 0 or p.downed or p.overheated or sd_on or lvl == 3 or worst <= 0.0 or p.crippled()
	s["caution"] = s["warning"] or p.propellant < 25.0 or p.heat > 75.0 or worst < 0.6 or lvl >= 1 or p.servo.overload
	for n in _sa_lamp:
		var armed: bool = _levers[n]["shown"]
		if _sa_legend.get(n, null) != armed:
			_sa_legend[n] = armed
			var r: Rect2 = _labels["ARMED" if armed else "SAFE"]
			_lamp_mm.set_instance_custom_data(int(_sa_lamp[n]), Color(r.position.x / AT, r.position.y / AT, r.size.x / AT, r.size.y / AT))
	for i in _lamp_defs.size():
		var d: Dictionary = _lamp_defs[i]
		var c := _lamp_colour(d["key"], d["col"], d["ph"], s)
		if c != _lamp_last[i]:
			_lamp_last[i] = c
			_lamp_mm.set_instance_color(i, c.srgb_to_linear())


## Switchgear and hand parts are written only when they moved: every write re-propagates the
## transform to the node's meshes and the renderer, most of them sit still most frames (2026-10-13).
static func _rot(n: Node3D, v: Vector3) -> void:
	if n.rotation != v:
		n.rotation = v


static func _pos(n: Node3D, v: Vector3) -> void:
	if n.position != v:
		n.position = v


static func _pos_y(n: Node3D, y: float) -> void:
	if n.position.y != y:
		n.position.y = y


static func _xf(n: Node3D, xf: Transform3D) -> void:
	if n.transform != xf:
		n.transform = xf


## The hands: on the sticks unless they have a job (a switch, the guard, the eject handles), on
## springs so they swing there and settle with a little overshoot.
func _update_hands(dt: float, p: PilotMech, sd_on: bool, can_ej: bool, fire_l: bool, fire_r: bool) -> void:
	var on_handles := _pulling or (p.alive and p.phase == "mech" and (sd_on or (p.downed and can_ej)))
	_tremble = move_toward(_tremble, 1.0 if (p.downed or sd_on) else 0.0, dt)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var grip_xf: Transform3D = ck.sticks[i].transform * Transform3D(Basis(), Vector3(0, 0.36, 0))
		var tgt := grip_xf
		var curl := [1.0, 1.0, 1.0, 1.0]
		var thumb := 1.0 if (fire_l if i == 0 else fire_r) else 0.0
		var k := 1400.0
		var tk: Dictionary = _task[i]
		if not tk.is_empty():
			var nm: String = tk["name"]
			var tt: float = tk["t"]
			var kind: String = tk.get("kind", "")
			var sw: Transform3D = _helmet_xf() if kind == "helmet" else _sw_pos["sd" if nm in ["guard", "sdsw", "sdab"] else nm]
			# Fingertip to the lever (or under the cover's front edge), then a short press.
			var press := 0.0
			if kind == "helmet":
				press = 0.004 * _bump(tt, float(tk["hit"]), 0.06)  # (a light tap on the visor control)
			elif nm == "sdsw":
				# Heavy and deliberate: two fingers over the cap, a beat, then the arm's weight drives
				# it home (the clunk) and holds it there before letting go.
				press = 0.016 * smoothstep(0.1, 0.24, tt) * (1.0 - smoothstep(0.62, 0.85, tt))
				sw = Transform3D(sw.basis, sw * Vector3(0, 0.034, 0))
			elif nm == "sdab":
				# The abort (G): fingers and thumb pinch the latched cap and haul it back up out of its
				# latch (the clack), then the fingertip goes up behind the open cover's front edge and
				# snaps it shut over the button (the cover's clap).
				if tt < SDAB_SWAP:
					press = 0.004 * smoothstep(0.06, 0.16, tt) - 0.02 * smoothstep(0.2, 0.34, tt)  # (on it, then pulled up)
					sw = Transform3D(sw.basis, sw * Vector3(0, 0.026, 0))
				else:
					var kc := smoothstep(0.56, SDAB_SHUT, tt)
					sw = Transform3D(sw.basis, sw * Vector3(0, 0.095, 0.1).lerp(Vector3(0, 0.05, -0.06), kc))
					press = 0.008 * _bump(tt, SDAB_SHUT, 0.08)
			elif kind == "button":
				press = (BTN_PUSH + 0.003) * _bump(tt, float(tk["hit"]), 0.07)
				sw = Transform3D(sw.basis, sw * Vector3(0, 0.02, 0))
			elif kind == "knob":
				# Fingertips round the knob from above, then a twist of the wrist (the detent).
				sw = Transform3D(sw.basis * Basis(Vector3.UP, -0.6 * _knob_twist(tt, float(tk["hit"]))), sw * Vector3(0, 0.03, 0))
				press = 0.003 * smoothstep(float(tk["hit"]) - 0.12, float(tk["hit"]) - 0.04, tt)
			elif nm == "guard":
				press = -0.03 * smoothstep(0.15, 0.3, tt)  # lifting the cover
				sw = Transform3D(sw.basis, sw * Vector3(0, 0.03, -0.05))
			elif SAFETIES.has(nm):
				var arming: bool = tk["arm"]
				if (tt >= 0.3) if arming else (tt < 0.36):  # on the lever: throw it
					var tp := 0.45 if arming else 0.25
					press = 0.012 * (1.0 - absf(clampf((tt - tp) / 0.1, -1.0, 1.0)))
					sw = Transform3D(sw.basis, sw * Vector3(0, 0.04, 0))
				elif arming:  # a fingertip under the cover's front edge, lifting it
					press = -0.025 * smoothstep(0.1, 0.24, tt)
					sw = Transform3D(sw.basis, sw * Vector3(0, 0.02, -0.045))
				else:  # pressing the cover shut
					press = 0.01 * (1.0 - absf(clampf((tt - 0.5) / 0.1, -1.0, 1.0)))
					sw = Transform3D(sw.basis, sw * Vector3(0, 0.05, -0.03))
			else:
				press = 0.012 * (1.0 - absf(clampf((tt - 0.26) / 0.1, -1.0, 1.0)))
				sw = Transform3D(sw.basis, sw * Vector3(0, 0.055 if nm in ["wpn", "order", "blade", "blade_l"] else 0.045, 0))
			tgt = _point_at(sw, s, press, REACH.get(nm, REACH_ANY))
			if kind != "helmet":
				_off_grip[i] = tgt.origin.distance_to(grip_xf.origin)
			curl = [0.0, 1.0, 1.0, 1.0]
			thumb = 0.3
			k = 260.0
			if nm == "sdsw":
				curl = [0.0, 0.0, 1.0, 1.0]  # (index and middle together, the heavy push)
				k = 380.0
			elif nm == "sdab" and tt < SDAB_SWAP:
				curl = [0.5, 0.6, 1.0, 1.0]  # (a pinch round the cap: thumb and two fingers)
				thumb = 0.8
				k = 380.0
			elif kind == "knob":
				curl = [0.45, 0.6, 1.0, 1.0]  # (a pinch: thumb and two fingers round it)
				thumb = 0.75
			elif kind == "button" and nm == "chaff":
				k = 340.0  # (a quick jab)
			elif kind == "helmet":
				curl = [0.0, 0.0, 1.0, 1.0]  # (index and middle together on the control)
				thumb = 0.6
				k = 330.0
		elif i == 0 and _kbd_want and _kbd_keys != null and p.alive:
			# THE TYPING: over the keyboard, a finger down on each keystroke, the wrist rocking from key to key; between them the fingers hover.
			var dn := _bump(_tap_t, 0.045, 0.05)
			var top_y := _kbd_keys.position.y + KBD_KEYS_Y
			var kc := _kbd_centre()
			var at := Vector3(kc.x + KBD_HAND_X + _tap_at.x, top_y + 0.003, kc.z + _tap_at.y)
			var sw2 := Transform3D(Basis(Vector3.UP, 0.12 * _tap_alt), at + Vector3(0, 0.012 * (1.0 - dn), 0))
			tgt = _point_at(sw2, s, 0.0)
			curl = [0.2, 0.42, 0.55, 0.65]
			if _tap_finger != 0 and dn > 0.0:
				curl[_tap_finger] = lerpf(float(curl[_tap_finger]), 0.0, dn)
				curl[0] = lerpf(0.2, 0.55, dn)
			thumb = 0.35
			k = 620.0
		elif not _thumb_g[i].is_empty():
			# On the grip still: the wrist turns a little with the thumb's work, so it reads.
			var tg: Dictionary = _thumb_g[i]
			var w := _bump(float(tg["t"]), float(tg["hit"]) + 0.03, 0.12)
			tgt = Transform3D(grip_xf.basis * Basis(Vector3.UP, -s * 0.18 * w) * Basis(Vector3.RIGHT, 0.08 * w), grip_xf.origin)
			thumb = 0.0
		elif on_handles:
			var hp: Vector3 = _handles[i].position + Vector3(0, 0.03, 0)
			var hb := Basis(Vector3(0, s, 0), Vector3(0, 0, -1), Vector3(-s, 0, 0)).rotated(Vector3(0, 0, 1), -s * 0.35)
			tgt = Transform3D(hb, hp + hb * Vector3(-s * 0.012, 0, 0))
			k = 900.0 if _pulling else 220.0
			thumb = 0.5
		if i == 1 and held_grip != null:
			tgt = grip_xf.interpolate_with(held_grip, smoothstep(0.0, 1.0, held_k))
			k = 2200.0
		if ck.vr != null and ck.vr.tracked(i):
			# VR (scripts/vr_rig.gd): the pilot's hands are the player's. Free, or on an eject handle: where the controller
			# is. Gripped: on its stick, whatever gesture is running (that keeps its click and the switch's travel).
			var vh: Variant = ck.vr.hand_target(i, s)
			if vh != null:
				tgt = vh
				curl = [1.0, 1.0, 1.0, 1.0] if ck.vr.hand_fist(i) else [0.0, 1.0, 1.0, 1.0]
				thumb = 0.3
				k = 6000.0
			elif not tk.is_empty() or on_handles:
				tgt = grip_xf
				curl = [1.0, 1.0, 1.0, 1.0]
				thumb = 1.0 if (fire_l if i == 0 else fire_r) else 0.0
				k = 1400.0
		if ck.vr != null or (tk.is_empty() and (on_handles or (i == 0 and _kbd_want) or (i == 1 and held_grip != null))):
			_off_grip[i] = 0.0  # (not on its way to the stick)
		if _off_grip[i] > 0.0 and tk.is_empty():
			k = minf(k, 600.0)  # (back to its stick a touch slower, so it's seen going over)
		# Spring the hand there.
		if not _hand_init:
			_hand_pos[i] = tgt.origin
			_hand_q[i] = tgt.basis.get_rotation_quaternion()
		var damp := 2.0 * 0.62 * sqrt(k)
		# Substep so the stiff spring stays stable at low frame rates (and 30 fps movie capture).
		var n := clampi(ceili(sqrt(k) * dt / 0.25), 1, 12)
		var sdt := dt / n
		for _j in n:
			_hand_vel[i] += ((tgt.origin - _hand_pos[i]) * k - _hand_vel[i] * damp) * sdt
			_hand_pos[i] += _hand_vel[i] * sdt
		_hand_q[i] = _hand_q[i].slerp(tgt.basis.get_rotation_quaternion(), 1.0 - exp(-(30.0 if k > 1000.0 else 14.0) * dt))
		var shake := Vector3(sin(_t * 37.0 + i), sin(_t * 41.0 + i * 2.0), sin(_t * 29.0)) * 0.0025 * _tremble
		var up := 0.0
		if _off_grip[i] > 0.0:  # (up over the stick's head, going to a switch and coming back; none at either end)
			var u := _hand_pos[i].distance_to(grip_xf.origin) / _off_grip[i]
			if tk.is_empty() and u < 0.03:
				_off_grip[i] = 0.0
			elif u < 1.0:
				up = OVER_STICK * sin(PI * u) * smoothstep(0.0, 0.15, u)
		_lift[i] = lerpf(_lift[i], up, 1.0 - exp(-60.0 * dt)) if absf(_lift[i] - up) > 0.0005 else up  # (settles exactly: a hand at rest isn't re-posed, _arm_sig)
		var hx := Transform3D(Basis(_hand_q[i]), _hand_pos[i] + shake + Vector3(0.0, _lift[i], 0.0))
		_xf(_hand_node[i], hx)
		for f in 4:
			_curl[i][f] = lerpf(float(_curl[i][f]), float(curl[f]), 1.0 - exp(-16.0 * dt))
		_thumb[i] = lerpf(_thumb[i], thumb, 1.0 - exp(-25.0 * dt))
		if i < _fire_btn.size():  # the button goes down with the thumb (only for a real press)
			var down := 1.0 if (fire_l if i == 0 else fire_r) and tk.is_empty() else 0.0
			_pos_y(_fire_btn[i], -BTN_TRAVEL * clampf(_thumb[i] * down, 0.0, 1.0))
			if i < ck.triggers.size():  # (the v2 stick: the index finger pulls the trigger blade back as it fires)
				_trig[i] = lerpf(_trig[i], down, 1.0 - exp(-30.0 * dt))
				_rot(ck.triggers[i], Vector3(-0.38 * _trig[i], 0.0, 0.0))
		# The fingers and thumb, and the arm, re-posed only when what they're posed from changed
		# (each part's transform write is the cost; a hand at rest on its stick is most frames).
		var tg: Dictionary = _thumb_g[i]
		if i == 1:
			_held = smoothstep(0.3, 1.0, held_k) if held_grip != null else 0.0
		var hs := [_curl[i][0], _curl[i][1], _curl[i][2], _curl[i][3], _thumb[i], tg.get("t", -1.0), tg.get("name", ""), _held if i == 1 else 0.0]
		if hs != _hand_sig[i]:
			_hand_sig[i] = hs
			_pose_hand(i, s)
		var as_ := [hx, _torso.transform if _torso else Transform3D()]
		if as_ != _arm_sig[i]:
			_arm_sig[i] = as_
			_pose_arm(i, s, hx)
	_hand_init = true


## The visor control on the helmet (the "visor" gesture: Tab, the tactical map) as a switch frame:
## on the visor's lower left edge, in front of the face (so the fingers come up into the bottom left
## of the view), following the head (the pilot camera's sway); its y out of the visor, its -z up
## it, so the hand comes up from below.
func _helmet_xf() -> Transform3D:
	var eye: Vector3 = ck.pilot_cam.position if ck != null and ck.pilot_cam != null else Vector3.ZERO
	var n := Vector3(-0.8, -0.2, -0.55).normalized()
	var z := (Vector3.DOWN - n * n.dot(Vector3.DOWN)).normalized()
	return Transform3D(Basis(n.cross(z), n, z), eye + Vector3(-0.13, -0.06, -0.09))


## Hand transform that puts the extended index fingertip on a switch (pointing down and forward).
func _point_at(sw: Transform3D, s: float, press: float, reach := REACH_ANY) -> Transform3D:
	var b := sw.basis * Basis(Vector3.UP, s * reach.x) * Basis(Vector3.RIGHT, reach.y) * Basis(Vector3.BACK, s * PI * 0.5)
	var tip := Vector3(s * 0.05, FINGER_Y[0], -0.13)
	return Transform3D(b, sw.origin - sw.basis.y * press - b * tip + sw.basis.y * 0.004)


const FINGER_Y := [0.056, 0.031, 0.006, -0.018]
const FINGER_W := [0.02, 0.021, 0.02, 0.018]


func _pose_hand(i: int, s: float) -> void:
	var parts: Dictionary = _arm_mi[i]
	_place(parts["palm"], Transform3D(Basis(), Vector3(s * 0.06, 0.018, 0.008)), Vector3(0.038, 0.105, 0.108))
	_place(parts["knuckle"], Transform3D(Basis(), Vector3(s * 0.08, 0.02, -0.012)), Vector3(0.008, 0.08, 0.058))
	_place(parts["light"], Transform3D(Basis(), Vector3(s * 0.08, 0.035, 0.034)), Vector3(0.006, 0.03, 0.014))  # (the glove's blue light, by the wrist)
	for f in 4:
		var c: float = _curl[i][f]
		var y: float = FINGER_Y[f]
		var ln := 0.85 if f == 3 else 1.0
		var kn := Vector3(s * 0.05, y, -0.04)
		var mid := Vector3(s * 0.05, y, -0.04 - 0.045 * ln).lerp(Vector3(s * 0.004, y, -0.074), c)
		var tip := Vector3(s * 0.05, y, -0.04 - 0.09 * ln).lerp(Vector3(s * -0.052, y, -0.036), c)
		var w: float = FINGER_W[f]
		if i == 1 and _held > 0.0:  # (a pistol's grip, far thinner than the stick: round its front, the tips on its left side; the first along the guard)
			mid = mid.lerp(Vector3(0.042, y - 0.004, -0.072) if f == 0 else Vector3(0.036, y, -0.05), _held)
			tip = tip.lerp(Vector3(0.018, y - 0.006, -0.064) if f == 0 else Vector3(-0.003, y, -0.028), _held)
		_seg(parts["f%d0" % f], kn, mid, w, w * 0.95, Vector3.UP)
		_seg(parts["f%d1" % f], mid, tip, w * 0.92, w * 0.85, Vector3.UP)
	var tb := Vector3(s * 0.047, 0.048, 0.016)
	var tm := Vector3(s * 0.032, 0.084, -0.004)
	# Thumb: hovers clear above the fire button, then drives down onto it (and the button sinks).
	var tt := Vector3(s * 0.002, 0.113 - _thumb[i] * 0.026, -0.026)
	tm.y += _thumb[i] * 0.006  # the knuckle lifts as the thumb pushes down
	var tg: Dictionary = _thumb_g[i]
	if not tg.is_empty():
		var gt: float = tg["t"]
		var hit: float = tg["hit"]
		var lift := smoothstep(0.0, hit * 0.7, gt) * (1.0 - smoothstep(hit + 0.1, float(tg["dur"]), gt))
		if tg["name"] == "selector":
			# Up and back onto the selector tab behind the button, flicked across it, and home.
			var sweep := smoothstep(hit - 0.01, hit + 0.05, gt)
			tt = tt.lerp(Vector3(s * (0.014 - 0.03 * sweep), 0.098, 0.012), lift)
		else:
			# Onto the hat and pushed forward on it (the radio's PTT: held down till the line's out).
			var push := _thumb_push(tg)
			tt = tt.lerp(Vector3(s * 0.0, 0.096 - 0.004 * push, 0.006 - 0.012 * push), lift)
		tm.y += 0.01 * lift
	if i == 1 and _held > 0.0:  # (behind the grip and forward along its left side)
		tm = tm.lerp(Vector3(0.014, 0.061, 0.033), _held)
		tt = tt.lerp(Vector3(0.0, 0.057, -0.02), _held)
	_seg(parts["t0"], tb, tm, 0.024, 0.022, Vector3(s, 0, 0))
	_seg(parts["t1"], tm, tt, 0.021, 0.019, Vector3(s, 0, 0))


## Two-bone arm from the shoulder to the wrist; the shoulder leans in when the reach is long.
func _pose_arm(i: int, s: float, hx: Transform3D) -> void:
	var parts: Dictionary = _arm_mi[i]
	var w := hx * Vector3(s * 0.057, -0.004, 0.072)
	var sh := Vector3(s * 0.24, -0.32, 0.06)
	if _torso:  # the shoulders ride on the swaying torso
		sh = _torso.transform * (sh - HIP_C)
	var la := 0.42
	var lb := 0.4
	var d := w - sh
	var reach := d.length()
	if reach > 0.8:
		sh += d.normalized() * minf(reach - 0.8, 0.38)
		d = w - sh
		reach = d.length()
	var dn := d / maxf(reach, 0.001)
	var L := clampf(reach, 0.1, la + lb - 0.002)
	var x := (la * la - lb * lb + L * L) / (2.0 * L)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	var pole := Vector3(s * 1.0, -0.7, 0.25)
	pole = (pole - dn * pole.dot(dn)).normalized()
	var e := sh + dn * x + pole * h
	_arm_j[i] = [sh, e, w, pole]
	if _ckb != null:
		return  # (the skinned body: its bones from these joints, _ckb_frames)
	_seg(parts["upper"], sh, e, 0.12, 0.115, Vector3.UP)
	_seg(parts["shoulder"], sh.lerp(e, 0.05) + pole * 0.03, sh.lerp(e, 0.45) + pole * 0.03, 0.13, 0.1, Vector3.UP)
	var wm := e.lerp(w, 0.55)  # the forearm tapers to the wrist
	_seg(parts["fore"], e, wm, 0.102, 0.096, Vector3.UP)
	_seg(parts["wrist"], wm - (w - e) * 0.05, w, 0.082, 0.078, Vector3.UP)
	var fd := (w - e).normalized()
	var fx := Vector3.UP.cross(fd).normalized()
	var fy := fd.cross(fx)
	_seg(parts["guard"], e.lerp(w, 0.18) + fy * 0.05, e.lerp(w, 0.62) + fy * 0.046, 0.062, 0.018, Vector3.UP)
	# the suit's blue trim line down the guard's outer edge
	var out := -fx * s * 0.027
	_seg(parts["trim"], e.lerp(w, 0.2) + fy * 0.058 + out, e.lerp(w, 0.6) + fy * 0.054 + out, 0.006, 0.006, Vector3.UP)
	_seg(parts["elbow"], e - fd * 0.04 - pole * 0.005, e + fd * 0.06, 0.115, 0.11, Vector3.UP)
	_seg(parts["cuff"], w - fd * 0.045, w + fd * 0.012, 0.108, 0.104, Vector3.UP)


func _place(mi: Node3D, xf: Transform3D, size: Vector3) -> void:
	mi.transform = Transform3D(xf.basis * Basis.from_scale(size), xf.origin)


## A unit box stretched between two points with the given cross-section.
func _seg(mi: Node3D, a: Vector3, b: Vector3, w: float, h: float, up: Vector3) -> void:
	var z := b - a
	var ln := z.length()
	var zn := z / maxf(ln, 0.0001)
	var x := up.cross(zn)
	if x.length() < 0.05:
		x = Vector3.RIGHT.cross(zn)
	x = x.normalized()
	var y := zn.cross(x)
	mi.transform = Transform3D(Basis(x * w, y * h, zn * maxf(ln, 0.001)), (a + b) * 0.5)


## A key with a gesture of its own was pressed (main.gd): see GESTURES. A new gesture replaces
## whatever soft one that hand was doing; it never takes a hand off the guard, the self-destruct
## button or the eject handles.
func gesture(name: String, dur := -1.0) -> void:
	if name == "alt120":
		_alt_on = not _alt_on  # (the guns have changed barrels whatever the hand is doing)
	var g: Dictionary = GESTURES.get(name, {})
	if g.is_empty() or _pulling:
		return
	if g.has("thumb"):
		var ti: int = g["thumb"]
		if not _task[ti].is_empty():
			return  # (that hand is off the stick on a job: the grip's not under the thumb)
		_thumb_g[ti] = {"name": name, "t": 0.0, "dur": dur if dur > 0.0 else g["dur"], "hit": g["hit"], "snd": g["snd"]}
		hand_job.emit(ti, name, _thumb_g[ti])
		if _glog:
			LogBatch.out("GESTURE %s: %s thumb (%s)" % [name, "right" if ti == 1 else "left", "fire selector flick" if name == "selector" else "throttle hat"])
		return
	var hi: int = g["hand"]
	var cur: Dictionary = _task[hi]
	if not cur.is_empty() and not cur.get("soft", false) and cur["name"] in ["guard", "sdsw", "sdab"]:
		return
	_thumb_g[hi] = {}
	_start(hi, {"name": name, "t": 0.0, "dur": g["dur"], "hit": g["hit"], "snd": g["snd"], "kind": g["kind"], "soft": true})


func _safety_job(n: String, armed: bool) -> void:
	if ck.lore:
		# Both safeties are on the left grip. Classic uses covered switches on the right.
		hand_job.emit(0, n, {"snd": "sw_button"})
	else:
		_start(1, {"name": n, "t": 0.0, "dur": 0.75, "arm": armed})


func _start(i: int, tk: Dictionary) -> void:
	_task[i] = tk
	hand_job.emit(i, String(tk["name"]), tk)
	if _glog:
		LogBatch.out("GESTURE %s: %s hand%s" % [tk["name"], "right" if i == 1 else "left", (" (%s)" % tk["kind"]) if tk.has("kind") else ""])


## A gesture's moment of contact: its click (`t0` -> its "t" this frame crossed "hit").
func _contact(tk: Dictionary, t0: float) -> void:
	if tk.has("hit2") and t0 < float(tk["hit2"]) and float(tk["t"]) >= float(tk["hit2"]):
		_contact({"name": tk["name"], "t": tk["t"], "hit": tk["hit2"], "snd": tk.get("snd2", "")}, t0)  # (a second click: the abort's cover)
	if not tk.has("hit") or t0 >= float(tk["hit"]) or float(tk["t"]) < float(tk["hit"]):
		return
	if tk["name"] == "scrn":
		_knob_step += 1  # (through the detent)
	var snd: String = tk.get("snd", "")
	if snd != "" and Game.sfx != null and not tk.get("lore", false):  # (LORE: played as the rig's finger lands, LoreControls)
		Game.sfx.play(snd, -9.0 if snd == "sw_heavy" else -13.0, 0.04)
	if _glog:
		LogBatch.out("GESTURE %s contact at %.2f s%s" % [tk["name"], tk["t"], (" (%s)" % snd) if snd != "" else ""])


## 0..1..0: a tent `w` seconds either side of `c`.
## How far a thumb gesture has the throttle hat pushed (0..1): a quick press.
func _thumb_push(tg: Dictionary) -> float:
	var gt: float = tg["t"]
	var hit: float = tg["hit"]
	return _bump(gt, hit + 0.03, 0.08)


func _bump(t: float, c: float, w: float) -> float:
	return 1.0 - absf(clampf((t - c) / w, -1.0, 1.0))


## The screen knob's twist: 0 until the fingers are on it, a quick turn through the detent at
## `hit`, held, then back to 0 as the hand lets go (the knob keeps its new step).
func _knob_twist(t: float, hit: float) -> float:
	return smoothstep(hit - 0.08, hit, t) * (1.0 - smoothstep(hit + 0.14, hit + 0.2, t))


## J: the hands yank the handles (the view switches to the pod a moment later).
func pull_eject() -> void:
	_pulling = true
	for i in 2:
		_task[i] = {}
		_thumb_g[i] = {}
	if _glog:
		LogBatch.out("GESTURE eject: both hands (the handles)")


func reset_eject() -> void:
	_pulling = false


## G with the self-destruct counting (LastResort.abort_sd): the left hand comes off the eject handle
## to the latched button, hauls it back up out of its latch (sw_heavy), then snaps the red cover shut
## over it (sw_cover).
const SDAB_SWAP := 0.46  # s: off the cap, up to the cover's edge
const SDAB_SHUT := 0.74  # s: the cover claps shut


func abort_sd() -> void:
	_pulling = false
	_thumb_g[0] = {}
	_start(0, {"name": "sdab", "t": 0.0, "dur": 1.05, "hit": 0.3, "snd": "sw_heavy", "hit2": SDAB_SHUT, "snd2": "sw_cover"})


# --- mesh building ---

func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _commit() -> ArrayMesh:
	return _st.commit()


func _attach(parent: Node3D, mesh: ArrayMesh) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _wear() -> float:
	return _rng.randf_range(0.9, 1.08)


## A quad from its centre and half-extent vectors (normal = rx x uy), textured with an atlas rect.
func _quad(c: Vector3, rx: Vector3, uy: Vector3, col: Color, r: Rect2) -> void:
	var n := rx.cross(uy).normalized()
	var p := [c - rx - uy, c + rx - uy, c + rx + uy, c - rx + uy]
	var uv := [Vector2(r.position.x, r.end.y) / AT, r.end / AT, Vector2(r.end.x, r.position.y) / AT, r.position / AT]
	_st.set_normal(n)
	_st.set_color(col)
	for k in [0, 2, 1, 0, 3, 2]:
		_st.set_uv(uv[k])
		_st.add_vertex(p[k])
	tris += 2


## THE KEYBOARD (the Developer 2026-11-09: "more recessed, dont use that keyboard image its ugly, do a side retracting panel type thing"; TsfOsConsole, O):
## plain modelled keys on a block in a 6 cm well in the left console (Cockpit._side_console), under a slatted shutter that runs in rails and retracts
## sideways into a slit in the outboard wall once the hand has reached it; then the block comes up and out of the well ("have it come up and out then
## have animation for the hand going clickity clack typing on it"): key_tap(), one keystroke each. POTATO: a flat dark panel, no shutter.
const KBD_SLIDE := 0.191
const KBD_HAND_X := 0.08  # (the hand's aim point sits inboard of where the fingers land: this centres it over the keys)
const KBD_RISE := 0.058
const KBD_KEYS_Y := -0.0495  # (the key tops, from the console's top, sunk)
var _kbd_t := 0.0  # the shutter: 0 shut .. 1 open
var _kbd_r := 0.0  # the block: 0 down .. 1 up and out
var _kbd_keys: Node3D
var _tap_t := 9.0  # seconds since the last keystroke
var _tap_at := Vector2.ZERO  # the key the finger is on (x, z from the keyboard's centre)
var _tap_finger := 0
var _tap_alt := 1.0  # (the wrist rocks the other way each key)
var _kbd_want := false
var _kbd_wait := 0.0
var _kbd_home := Vector3.ZERO


func _kbd_centre() -> Vector3:
	var r := Cockpit.KBD_HOLE
	return Vector3(r.position.x + r.size.x * 0.5, -1.025, r.position.y + r.size.y * 0.5)


func keyboard(on: bool) -> void:
	if on == _kbd_want:
		return
	_kbd_want = on
	_kbd_wait = 0.24  # (when the hand gets there)
	gesture("kbd")


func _kbd_tick(dt: float) -> void:
	if ck.kbd_cover == null:
		return
	if _kbd_wait > 0.0:
		_kbd_wait -= dt
		return
	_tap_t += dt
	if _kbd_want:
		if _kbd_t < 1.0:  # (the shutter away first, then the block up)
			_kbd_t = move_toward(_kbd_t, 1.0, dt / 0.45)
		else:
			_kbd_r = move_toward(_kbd_r, 1.0, dt / 0.4)
	else:
		if _kbd_r > 0.0:  # (the block down first, then the shutter across)
			_kbd_r = move_toward(_kbd_r, 0.0, dt / 0.32)
		else:
			_kbd_t = move_toward(_kbd_t, 0.0, dt / 0.45)
	ck.kbd_cover.position = _kbd_home + Vector3(-KBD_SLIDE * smoothstep(0.0, 1.0, _kbd_t), 0, 0)
	if _kbd_keys != null:
		_pos_y(_kbd_keys, -1.025 + KBD_RISE * smoothstep(0.0, 1.0, _kbd_r))


## One keystroke on the console: a finger comes down on another key, a click (TsfOsConsole.typed).
func key_tap() -> void:
	_tap_t = 0.0
	_tap_at = Vector2(_rng.randf_range(-0.04, 0.04), _rng.randf_range(-0.02, 0.02))
	_tap_finger = _rng.randi_range(0, 2)
	_tap_alt = -_tap_alt
	if Game.sfx != null:
		Game.sfx.play("sw_keyclack", -2.0, 0.07)


## The shutter (on Cockpit's node).
func _build_kbd_cover() -> void:
	if ck.kbd_cover == null or not _kit_on():
		return
	_kbd_home = ck.kbd_cover.position
	_begin()
	_kit("kbd_shutter", Transform3D())
	_attach(ck.kbd_cover, _commit())
	_kbd_keys = Node3D.new()
	_kbd_keys.position = _kbd_centre()
	add_child(_kbd_keys)
	_begin()
	_kit("keyboard", Transform3D())
	_attach(_kbd_keys, _commit())


func _build_keyboard() -> void:
	var c := _kbd_centre()
	var r := Cockpit.KBD_HOLE
	_sw_pos["kbd"] = Transform3D(Basis(), c + Vector3(0, 0.004, 0))
	if Cockpit.low_detail() or not _kit_on():
		_bx(Transform3D(Basis(), c + Vector3(0, 0.001, 0)), Vector3(r.size.x, 0.002, r.size.y), C_DARK * 0.7)
		return
	_kit("kbd_fit", Transform3D(Basis(), c))


## THE SWITCH KIT (the Developer 2026-11-09: "higher quality little switches for the cockpit but not crazy"; tools/blender/cockpit_switches.py):
## small vertex-coloured pieces appended to whatever batch is open, in this atlas material: no extra draw calls. --ck-switches=classic: the old boxes.
const KIT_GLB := "res://assets/cockpit/switches.glb"
const KIT_PIVOT := 0.0108  # (the levers' swivel height, cockpit_switches.py PIVOT: the lever pieces are authored about it)
const KIT_SAFE_PIVOT := 0.0165  # (the master-arm levers', SAFE_PIVOT)
var _kit_m := {}  # piece -> [vertices, normals, colours, indices]
var _kit_state := -1


func _kit_on() -> bool:
	if _kit_state >= 0:
		return _kit_state == 1
	_kit_state = 0
	if "--ck-switches=classic" in OS.get_cmdline_user_args() or Cockpit.low_detail() or not ResourceLoader.exists(KIT_GLB):
		return false
	var sc := (load(KIT_GLB) as PackedScene).instantiate()
	for mi: MeshInstance3D in sc.find_children("*", "MeshInstance3D", true, false):
		var arr := mi.mesh.surface_get_arrays(0)
		_kit_m[String(mi.name)] = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_COLOR], arr[Mesh.ARRAY_INDEX]]
	sc.free()
	_kit_state = 1 if not _kit_m.is_empty() else 0
	return _kit_state == 1


## One piece of the kit into the open batch, at xf (the switch's own frame: y up out of the panel).
func _kit(piece: String, xf: Transform3D) -> void:
	var a: Array = _kit_m[piece]
	var v: PackedVector3Array = a[0]
	var n: PackedVector3Array = a[1]
	var c: PackedColorArray = a[2]
	var idx: PackedInt32Array = a[3]
	var uv := R_WHITE.get_center() / AT
	for j in idx:
		_st.set_normal(xf.basis * n[j])
		_st.set_color(c[j])
		_st.set_uv(uv)
		_st.add_vertex(xf * v[j] - _ofs)
	tris += idx.size() / 3


## A thumb control on a stick's head: its ring fixed to the stick, the moving piece on a node of its own (returned). dir: toward the thumb.
func _stick_control(st: Node3D, dir: float, piece: String) -> Node3D:
	var at := Vector3(STICK_BTN.x * dir, STICK_BTN.y, STICK_BTN.z)
	if _kit_on():
		_begin()
		_kit("stick_bezel", Transform3D(Basis(), at))
		_attach(st, _commit())
	var nd := Node3D.new()
	nd.position = at
	st.add_child(nd)
	_begin()
	if _kit_on():
		_kit(piece, Transform3D())
	else:
		_bx(Transform3D(Basis(), Vector3(0, 0.008, 0)), Vector3(0.01, 0.008, 0.01), C_YEL if piece == "stick_cap" else C_RED * 1.4)
	_attach(nd, _commit())
	return nd


## A toggle's pad: with the kit a thin plate and the collar on it (its height: the lever's pivot is on the panel and it throws +-0.5 rad, so
## the bushing's top has to stay low); without it the old block.
func _toggle_pad(sp: Transform3D, size: Vector3, col: Color) -> void:
	if not _kit_on():
		_bx(Transform3D(sp.basis, sp.origin + sp.basis.y * 0.006), size, col)
		return
	_bx(Transform3D(sp.basis, sp.origin + sp.basis.y * 0.0015), Vector3(size.x, 0.003, size.z), col)
	_kit("toggle_collar", sp)


## A box: transform (orthonormal basis), size, colour, the atlas rect for its faces and
## per-face overrides (0 +X, 1 -X, 2 +Y, 3 -Y, 4 +Z, 5 -Z).
func _bx(xf: Transform3D, size: Vector3, col: Color, r := R_WHITE, faces := {}) -> void:
	var hx := xf.basis.x * size.x * 0.5
	var hy := xf.basis.y * size.y * 0.5
	var hz := xf.basis.z * size.z * 0.5
	var c := xf.origin - _ofs
	var shade := [0.92, 0.92, 1.0, 0.75, 0.97, 0.97]  # a little baked light: tops lighter
	var spec := [[c + hx, -hz, hy], [c - hx, hz, hy], [c + hy, hx, -hz], [c - hy, hx, hz], [c + hz, hx, hy], [c - hz, -hx, hy]]
	for f in 6:
		var fc: Color = col * shade[f]
		fc.a = 1.0
		_quad(spec[f][0], spec[f][1], spec[f][2], fc, faces.get(f, r))


## A cable or pipe: square-section boxes along a polyline.
func _pipe(pts: Array, th: float, col: Color) -> void:
	for k in pts.size() - 1:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		var z := b - a
		var zn := z.normalized()
		var x := Vector3.UP.cross(zn)
		if x.length() < 0.05:
			x = Vector3.RIGHT.cross(zn)
		x = x.normalized()
		_bx(Transform3D(Basis(x, zn.cross(x), zn), (a + b) * 0.5), Vector3(th, th, z.length() + th * 0.5), col)


## A text label quad (pixel font from the atlas), height h in metres.
func _label_quad(text: String, c: Vector3, right: Vector3, up: Vector3, h: float, col: Color) -> void:
	var r := _label_rect(text)
	var w := h * r.size.x / r.size.y
	_quad(c, right.normalized() * w * 0.5, up.normalized() * h * 0.5, col, r)


# --- the atlas ---

func _label_rect(text: String) -> Rect2:
	if _labels.has(text):
		return _labels[text]
	var w := text.length() * 4 + 1
	if _lab_x + w > int(AT):
		_lab_x = 0
		_lab_y += 7
	var r := Rect2(_lab_x, _lab_y, w, 7)
	for y in 7:
		for x in w:
			_img.set_pixel(_lab_x + x, _lab_y + y, Color(0.08, 0.08, 0.08))
	for i in text.length():
		var g: String = FONT.get(text[i], FONT[" "])
		for gy in 5:
			for gx in 3:
				if g[gy * 3 + gx] == "1":
					_img.set_pixel(_lab_x + 1 + i * 4 + gx, _lab_y + 1 + gy, Color(1, 1, 1))
	_lab_x += w + 1
	_labels[text] = r
	return r


func _make_image() -> void:
	_img = Image.create(int(AT), int(AT), false, Image.FORMAT_RGBA8)
	_img.fill(Color(1, 1, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	# Plates: seam, bevel, corner rivets, grime and scuffs (light and dark versions).
	for pass_i in 2:
		var ox := 0 if pass_i == 0 else 96
		var oy := 0 if pass_i == 0 else 32
		var base := 0.82 if pass_i == 0 else 0.6
		for y in 32:
			for x in 32:
				var v := base + rng.randf_range(-0.04, 0.04) - (0.06 if y > 24 and rng.randf() < 0.5 else 0.0)
				if x == 0 or y == 0 or x == 31 or y == 31:
					v = 0.3
				elif x == 1 or y == 1:
					v = base + 0.14
				elif x == 30 or y == 30:
					v = base - 0.2
				_img.set_pixel(ox + x, oy + y, Color(v, v, v))
		for rv in [Vector2i(4, 4), Vector2i(27, 4), Vector2i(4, 27), Vector2i(27, 27), Vector2i(15, 4), Vector2i(15, 27)]:
			_img.set_pixel(ox + rv.x, oy + rv.y, Color(1, 1, 1))
			_img.set_pixel(ox + rv.x + 1, oy + rv.y + 1, Color(0.25, 0.25, 0.25))
		for k in 14:  # scuffs near the edges
			var sx := rng.randi_range(2, 29)
			var sy: int = [rng.randi_range(2, 6), rng.randi_range(25, 29)][k % 2]
			_img.set_pixel(ox + sx, oy + sy, Color(0.97, 0.97, 0.95))
	# Lens: bright centre, darker rim.
	for y in 8:
		for x in 8:
			var dd := Vector2(x - 3.5, y - 3.5).length()
			var v := 1.0 if dd < 2.2 else (0.75 if dd < 3.3 else 0.35)
			_img.set_pixel(40 + x, y, Color(v, v, v))
	# Hazard stripes (yellow/black diagonals).
	for y in 8:
		for x in 32:
			var on := ((x + y) / 4) % 2 == 0
			_img.set_pixel(48 + x, y, Color(1.0, 0.82, 0.15) if on else Color(0.07, 0.07, 0.07))
	# Rivet strips, vertical and horizontal.
	for y in 64:
		for x in 8:
			var v := 0.78 + rng.randf_range(-0.04, 0.04)
			if x == 0 or x == 7:
				v = 0.35
			if y % 8 == 3 and x == 3:
				v = 1.0
			elif y % 8 == 4 and x == 4:
				v = 0.3
			_img.set_pixel(80 + x, y, Color(v, v, v))
			_img.set_pixel(88 + y, x, Color(v, v, v))
	# Quilted padding: diamond stitching.
	for y in 32:
		for x in 32:
			var v := 0.85 + rng.randf_range(-0.03, 0.03)
			if (x + y) % 8 == 0 or (x - y + 32) % 8 == 0:
				v = 0.55
			_img.set_pixel(x, 32 + y, Color(v, v, v))
	# Keypad: 4 x 4 square buttons.
	for y in 32:
		for x in 32:
			var bx := x % 8
			var by := y % 8
			var v := 0.25
			if bx >= 1 and bx <= 6 and by >= 1 and by <= 6:
				v = 0.85 if by == 1 or bx == 1 else 0.7
				if (y / 8) == 3 and (x / 8) == 3:
					v = 0.95
			_img.set_pixel(32 + x, 32 + y, Color(v, v, v))
	# Circuit breakers: two rows of little black knobs on a light plate.
	for y in 16:
		for x in 32:
			var v := 0.75
			if (y % 8 >= 2 and y % 8 <= 5) and (x % 4 >= 1 and x % 4 <= 2):
				v = 0.12
			if y % 8 == 7:
				v = 0.4
			_img.set_pixel(64 + x, 32 + y, Color(v, v, v))
	# Two round gauges and a vent grille.
	for gi in 2:
		for y in 16:
			for x in 16:
				var dv := Vector2(x - 7.5, y - 7.5)
				var dl := dv.length()
				var v := 0.1
				if dl < 7.5:
					v = 0.15
				if dl > 6.0 and dl < 7.2:
					v = 0.8
				var ang := atan2(dv.y, dv.x)
				if dl > 4.6 and dl < 6.0 and int(round((ang + PI) / (PI / 6.0))) % 2 == 0 and absf(fposmod(ang + PI, PI / 6.0)) < 0.25:
					v = 0.9
				var needle := Vector2(cos(-0.6 - gi * 1.9), sin(-0.6 - gi * 1.9))
				if dl < 5.6 and absf(dv.dot(Vector2(-needle.y, needle.x))) < 0.6 and dv.dot(needle) > 0.0:
					v = 1.0
				_img.set_pixel(88 + gi * 16 + x, 8 + y, Color(v, v, v))
	for y in 16:
		for x in 16:
			var v := 0.15 if y % 3 == 1 and x > 1 and x < 14 else 0.6
			_img.set_pixel(120 + x, 8 + y, Color(v, v, v))
