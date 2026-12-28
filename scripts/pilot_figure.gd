class_name PilotFigure
extends Node3D
## A pilot out of the machine, in 3D, in one of two outfits (look["outfit"]):
##  - "fortified" (the default): the lore fortified suit, modelled after the authority sheet
##    docs/art/pilots/fortified_suit_concept.png: a black bodysuit, dark charcoal angular plates
##    (layered pauldrons, a yoke round the chest, flank and hip plates, forearm and shin guards,
##    big knee plates, armoured boots), black gloves, the glossy blue-violet chest panel, a high
##    collar with the blue gem, the blue-lit head units at the ears (no headband), blue lights.
##    The pilot's own colour (look["suit"]) is a thin stripe on the pauldrons (gold: officers).
##  - "harness": the generic/standby flight harness (the old navy suit, armoured vest, webbing,
##    belt and shoulder domes in the pilot's colour), minus the old headband. Not worn by default
##    anywhere: for standby / ground roles (PilotFigure.make({..., "outfit": "harness"})), and
##    --pilot-outfit=harness puts every figure in it (tests, comparisons).
## Either reads as their lounge chibi: the same hair style and colour (layered strand clumps; the
## Hotaru cast's own cuts), skin tone, eye colour, meme heads (scripts/chibi.gd's look).
## Bodies (2026-10-13, the Developer: "too tall ... skinny beanpoles"): normal human proportions,
## about 1.56 m (women) / 1.65 m (men): women an hourglass (narrower shoulders and waist, wider
## hips, a modest bust under the chest panel), men broader in the shoulders and chest with a
## straighter waist. The same head as before on the shorter body (a slightly stylised ~6.4 heads).
## PS2-era: ~3,000 smooth-shaded tris near, ~700 far (VisibilityRange swap at FAR_M), one small
## painted atlas per look (face, hair streaks, suit fabric, armour panels, the panel's gloss, the
## lights) times vertex colour, wrap-lambert soft shading; the lights glow through an emission
## mask of the same atlas layout (one material, no extra draws).
##
## Origin at the feet, facing -Z, `height` tall. Meshes and the atlas are built once per look
## and cached (static); a figure is a rig of pivots holding them.
## Animation is procedural on the pivots: anim = "auto" (idle / walk / run from how fast the
## node moves: callers just place it), or "idle", "walk", "run", "climb", "ride" (a hoist's stirrup), "sit", "squirm", "dead",
## "none" (the caller drives `parts`). "squirm": in a BETA's grip (BreachScene's drag-out,
## SoldierInCam's seat): a desperate, weighted squirm in bursts with pauses, weaker as the caller
## lowers squirm_k (never the old fast sine flail: 2026-10-09, "a bit of squirm, not a silly wiggle").
## Used by: Embark (the player boarding / getting out), HangarBase (the rookies on their lifts),
## Wingman and RemotePilot (ejected, on foot), BreachScene (the drag-out puppet), SoldierInCam.
## The default outfit (the PILOT HARDSUIT, "hardsuit", 2026-10-19: the gel suit's body repainted;
## docs/pilot_skinned.md, "The hardsuit") and the gel suit ("meshy_gel_full" / "meshy_gel") are skinned (2026-10-13):
## Meshy's clips for idle / walk / run / sit, the procedural pose above on the bones for the rest,
## `parts` on bone attachments (the "skinned body" section; docs/pilot_skinned.md).
## Meme heads (Chibi.HEADS: Pepe, Apu, Peepo, Wojak, Doomer, Doge, Chad) wear their own modelled
## head on the suit (_meme_head): the player's, a generated wingmate's, another human's (Net.looks).
## Preview: tools/preview_pilot3d.gd.

const FAR_M := 26.0  # m from the camera: the far LOD past this
const HEAD_S := 0.92  # the head (and hair) on the new bodies: ~6.9 heads tall, a touch stylised
const ATLAS := Vector2i(256, 128)
# atlas regions (px): the face decal, plain white, suit fabric, armour panel, hair streaks
const R_FACE := Rect2(0, 0, 128, 128)
const R_FACE_UV := Rect2(2, 2, 124, 124)  # (sampled a little inside: no bleed from the neighbours)
const R_WHITE := Rect2(132, 4, 24, 24)
const R_FABRIC := Rect2(161, 1, 30, 62)
const R_PANEL := Rect2(193, 1, 62, 62)
const R_HAIR := Rect2(129, 65, 126, 62)
const R_LIGHT := Rect2(134, 35, 8, 8)  # (lit: the emission mask is white round it)
const R_GLOSS := Rect2(149, 33, 9, 28)  # the chest panel's glossy ramp (top highlight)
# the fortified suit (the concept's colours)
const FS_SUIT := Color("#1b1c25")
const FS_PLATE := Color("#454857")
const FS_PLATE_DK := Color("#30333e")
const FS_LINE := Color("#3e414d")  # the lighter seams across the abdomen
const FS_PANEL := Color("#5a58dc")  # times the gloss ramp: a glossy blue-violet
const FS_LIGHT := Color("#4a8cff")
const FS_GLOVE := Color("#16161c")
# the face decal's extent in head space (m)
const FW := 0.082
const FY0 := 0.03
const FY1 := 0.215

static var _far := false  # building the far LOD: tubes keep only their ends and middle
static var _pilotcam := "--pilotcam" in OS.get_cmdline_user_args()
static var _taper := 0.85  # how far a clump narrows to its tip (1 = a point)
static var _hug_y := HC.y - 0.01  # strands hug the head's shell above this (bobs: lower, a rounded cut)
static var _cache := {}  # look key -> {"near": {part: mesh}, "far": {...}, "mat", "tris", "far_tris", "rig"}

var look: Dictionary = {}
var anim := "auto"
var height := 1.67
var tris := 0  # near LOD tris of this look
var far_tris := 0
var parts := {}  # name -> pivot (BreachScene's keys too: body, head, arm_l/r, leg_l/r)
var squirm_k := 1.0  # "squirm": the fight left in them (1 fresh .. toward 0 spent: the caller lowers it)
var squirm_seed := 0.0  # "squirm": this figure's own pattern (set at random by make)
## Footsteps (step_sound) as it walks or runs, heard by distance from the camera: set by whoever
## puts a pilot on foot in the world (Embark's own figure, Wingman's and RemotePilot's).
var footsteps := false

## Footsteps: the pilot's light boots in the fortified suit, a little suit and gear rattle, on what's
## underfoot (Terrain.ground_kind: dirt / grass / asphalt). audio/sfx/foot_<kind>_N (walking) and
## footrun_<kind>_N (running: louder, harder), tools/sfx_footsteps.py. Never the TSF's stomp.
const STEP_HEAR_M := 60.0  # m: someone else's footsteps past this aren't played at all
const STEP_DB := -13.0  # walking, your own (first person)
const STEP_RUN_DB := -8.0
const STEP_OTHER_DB := -5.0  # someone else's, on top of the distance: quieter than your own
const STEP_FALLOFF := 6.0  # m over which someone else's lose their first ~6 dB


## One footfall at `world` (world space); `dist` m from the listener (0: your own).
static func step_sound(world: Vector3, running: bool, dist: float) -> void:
	if Game.sfx == null:
		return
	var kind := Terrain.ground_kind(world.x, world.z)
	var db := STEP_RUN_DB if running else STEP_DB
	if dist > 0.0:
		db += STEP_OTHER_DB
	Game.sfx.play(("footrun_" if running else "foot_") + kind, db, 0.07, dist, 1.04 if running else 1.0, STEP_FALLOFF)

var body: Node3D
var hips: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var thigh_l: Node3D
var thigh_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var tail_a: Node3D
var tail_b: Node3D

var _rig: Dictionary
var _t := 0.0
var _ph := 0.0
var _spd := 0.0
var _last := Vector3.INF
var _mode := "idle"
var _tail_rest := Vector3.ZERO
var _tail_b_rest := Vector3.ZERO


## A figure for a look (a chibi look dictionary; {} = a plain navy pilot).
## A part bitten off (BreachScene: arm_l/r, leg_l/r): hidden.
func lose(part: String) -> void:
	if parts.has(part):
		(parts[part] as Node3D).visible = false


static func make(p_look: Dictionary = {}) -> PilotFigure:
	var f := PilotFigure.new()
	f.setup(p_look)
	f.squirm_seed = randf() * 100.0
	return f


## Smooth value noise in -1..1 with knots at the integers: an irregular wave that never repeats
## (the squirm is built from it, never from sines).
static func noise1(x: float) -> float:
	var i := floorf(x)
	var f := x - i
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(_hash1(i), _hash1(i + 1.0), f)


static func _hash1(i: float) -> float:
	var h := sin(i * 127.1 + 311.7) * 43758.5453
	return (h - floorf(h)) * 2.0 - 1.0


## How hard someone in a BETA's grip is fighting at time t, 0..1: bursts of struggle (a second or
## two) with pauses between where they only tremble, times k (the fight left in them). The
## squirm pose's own drive; callers moving the whole figure (held up, dragged) shake it by it too.
static func squirm_effort(t: float, seed: float, k := 1.0) -> float:
	var b := smoothstep(-0.4, 0.1, noise1(t * 0.85 + seed * 13.7))
	return clampf(k, 0.0, 1.0) * lerpf(0.25, 1.0, b)


func setup(p_look: Dictionary) -> void:
	look = Chibi.default_look()
	look.merge(p_look, true)
	look["head"] = Chibi.head_of(look)  # (a benched head shows as the frog)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	parts.clear()
	tail_a = null
	tail_b = null
	_skin_clear()
	var e := _entry(look)
	_rig = e["rig"]
	tris = e["tris"]
	far_tris = e["far_tris"]
	height = _rig["height"]
	_build_rig(e)
	if String(look.get("head", "human")) in MEME_HEADS:
		LogBatch.out("PILOTFIG meme head %s (%d tris near)" % [look["head"], tris])  # (tests look for it)


## Builds (and caches) a look's meshes and atlas now (~8-10 ms), not when the figure is first needed.
static func prewarm(p_look: Dictionary) -> void:
	var lk := Chibi.default_look()
	lk.merge(p_look, true)
	_entry(lk)


# --- who looks like what ---

## The chibi look of whoever a pilot node is: the player's own (a story's premade pilot too), a
## generated wingmate's, the Hotaru cast's (S1-S8), the Zero wing's three, else a suit by slot.
static func look_of(v) -> Dictionary:
	if v == null:
		return {}
	if v == Game.player:
		return Pilots.flying_look()
	return _test_wing(_look_of(v))


static func _look_of(v) -> Dictionary:
	var lk = v.get("look")
	if lk is Dictionary and not (lk as Dictionary).is_empty():
		return lk
	var slot := int(v.get("slot")) if v.get("slot") != null else 0
	if v is RemotePilot and Net.looks.has(slot) and Net.is_human(slot):
		return Net.looks[slot]  # (another human: their lounge hello's look, every machine has it)
	if PilotGen.live:
		var mem: Dictionary = PilotGen.member_for_slot(slot)
		if not mem.is_empty() and mem.get("look") is Dictionary:
			return mem["look"]
	return look_for(String(v.get("callsign")) if v.get("callsign") != null else "", slot)


static var _test_wing_head := ""  # tests: --test-wing-head=<kind> gives every wingmate that head


static func _test_wing(lk: Dictionary) -> Dictionary:
	if _test_wing_head == "":
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--test-wing-head="):
				_test_wing_head = a.substr(17)
		if _test_wing_head == "":
			_test_wing_head = "-"
	if _test_wing_head == "-":
		return lk
	var o := lk.duplicate()
	o["head"] = _test_wing_head
	return o


static func look_for(cs: String, slot := 0) -> Dictionary:
	if cs.begins_with("S"):
		for c in LoungeCast.CAST:
			if String(c["id"]) == cs.to_lower():
				return LoungeCast._look_of(c)
	if BreachScene.WING_LOOKS.has(cs):
		return BreachScene.WING_LOOKS[cs]
	return {"suit": Chibi.SUIT_COLOURS[slot % Chibi.SUIT_COLOURS.size()], "hair": "#3b2a22", "skin": 1}


## The 3D haircut: the Hotaru cast's own cuts (their pixel heads), else the chibi's style.
static func hair_kind(lk: Dictionary) -> String:
	if lk.has("hair3d"):
		return String(lk["hair3d"])
	var row := String(lk.get("head_row", ""))
	var cast := {"s1": "wavy", "s2": "bun", "s3": "spiky", "s4": "neat", "s5": "hime", "s6": "fluffy", "s7": "buzz", "s8": "shaggy"}
	if cast.has(row):
		return cast[row]
	return ["short", "long", "ponytail", "twin", "bob"][clampi(int(lk.get("hair_style", 0)), 0, 4)]


static func _key(lk: Dictionary) -> String:
	var k := []
	for f in ["body", "head", "head_row", "hair_style", "hair3d", "hair", "skin", "eyes", "suit", "suit_base", "plate", "glow", "officer", "bust"]:
		k.append(str(lk.get(f, "")))
	k.append(outfit_of(lk))
	k.append("skin" if skinned(lk) else "rigid")
	return "|".join(k)


static var _outfit_arg := ""  # --pilot-outfit=<id>: every figure in it ("-": none given)


## The look's outfit (OUTFITS; --pilot-outfit=<id> puts every figure in one). The hardsuit is the
## pilots' (ChibiOutfits.dress puts look "outfit" "hardsuit", "rank" and "trim" on them); an officer
## or a unit's own suit (look "suit_base": Hotaru Flight, the army) keeps the gel suit (UNIT_OUTFIT).
static func outfit_of(lk: Dictionary) -> String:
	if _outfit_arg == "":
		_outfit_arg = "-"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--pilot-outfit="):
				_outfit_arg = a.substr(15)
	if _outfit_arg in OUTFITS:
		return _outfit_arg
	var unit := lk.has("suit_base") or bool(lk.get("officer", false))
	var o := String(lk.get("outfit", ""))
	if unit and (o == "hardsuit" or not o in OUTFITS):
		return UNIT_OUTFIT
	return o if o in OUTFITS else DEFAULT_OUTFIT


## "meshy": the hybrid (the Meshy body and suit, assets/pilots/meshy_<sex>.glb, our procedural head,
## hair, eyes and colours); "meshy_full": the Meshy body with Meshy's own head and hair (no hair or
## face customisation; meme heads still swap in); "meshy_gel": the gel-sheath fortified suit (the
## Developer's reference: the slim figure, the glossy purple body-forming gel down the torso front,
## assets/pilots/meshy_gel_<sex>.glb), the suit ending at the neckline, our head on top, as "meshy";
## "meshy_gel_full": the gel body with the Meshy heads of "meshy_full" (_gel_head).
## docs/pilot_hybrid.md. "hardsuit": the PILOT HARDSUIT (2026-10-19): the "meshy_gel_full" figure
## (the same skinned body, rig, clips and Meshy heads) repainted: navy suit (no chest plate), grey-blue armour and spine
## plates, the piping in the look's TRIM colour, light grey shoulder plates carrying its RANK, grey
## collar, red knee lights
## (_hardsuit_mat; docs/pilot_skinned.md, "The hardsuit"). No headgear added.
const OUTFITS := ["fortified", "harness", "meshy", "meshy_full", "meshy_gel", "meshy_gel_full", "hardsuit"]
## The default outfit (the switch). "meshy_gel_full" (the v1 gel suit) is the fallback (--pilot-outfit=).
const DEFAULT_OUTFIT := "hardsuit"  # (the Developer 2026-10-19: the original portraits' hardsuit; 2026-10-13..19 the gel suit "meshy_gel_full")
## What an officer or a unit's own suit (look "suit_base") wears: the gel suit, as before the hardsuit.
const UNIT_OUTFIT := "meshy_gel_full"


static func is_meshy(lk: Dictionary) -> bool:
	return _meshy_outfit(outfit_of(lk))


## An outfit on a Meshy body (the hybrid's, the gel suit's or the hardsuit's).
static func _meshy_outfit(o: String) -> bool:
	return o.begins_with("meshy") or o == "hardsuit"


## A woman's bust, 0..1 (look["bust"] if the look sets it; else 0.45..0.75 by the look itself, so
## each generated pilot differs a little and always the same).
static func bust_of(lk: Dictionary) -> float:
	if lk.has("bust"):
		return clampf(float(lk["bust"]), 0.0, 1.0)
	var h := hash(str(lk.get("hair", "")) + str(lk.get("eyes", "")) + str(lk.get("skin", "")) + str(lk.get("hair_style", "")) + str(lk.get("head_row", "")))
	return 0.45 + 0.3 * float(absi(h) % 1000) / 999.0


static func _entry(lk: Dictionary) -> Dictionary:
	var key := _key(lk)
	if not _cache.has(key):
		_cache[key] = _build_all(lk)
	return _cache[key]


# --- the rig ---

## The skeleton (m). 2026-10-13: shorter and in normal proportions (was 1.74 / 1.67 m with long
## thin legs): the legs ~50% of the height to the hip joint, the trunk and head as before. The
## sole is 0.07 m under the shin's end (the boot), the crown 0.272 m over the neck's base.
static func _rig_for(lk: Dictionary) -> Dictionary:
	var male := String(lk.get("body", "female")) == "male"
	if is_meshy(lk):
		return _meshy_rig(male, _meshy_variant(lk))
	return _rig_of(male)


static func _rig_of(male: bool) -> Dictionary:
	if male:
		return {"male": true, "hip_y": 0.89, "thigh": 0.425, "shin": 0.395, "leg_x": 0.095, "waist": 0.11, "neck": 0.432,
			"sh_x": 0.2, "sh_y": 0.36, "upper": 0.285, "fore": 0.25, "height": 1.70}
	return {"male": false, "hip_y": 0.83, "thigh": 0.395, "shin": 0.365, "leg_x": 0.092, "waist": 0.10, "neck": 0.417,
		"sh_x": 0.145, "sh_y": 0.345, "upper": 0.255, "fore": 0.225, "height": 1.61}


func _pv(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.position = pos
	parent.add_child(p)
	parts[n] = p
	return p


func _build_rig(e: Dictionary) -> void:
	var R := _rig
	var hs: float = R.get("head_s", HEAD_S)
	var hsc := hs
	if String(look.get("head", "human")) in MEME_HEADS:
		hsc = hs * 1.12  # (a touch big, as the chibi's: it reads from the chase camera)
	elif (e["mnear"] as Dictionary).has("head"):
		hsc = 1.0  # (Meshy's own head, at its own size)
	if e.get("skin", false):
		_build_skinned(hsc)
	else:
		var at: Dictionary = R.get("at", {})  # (the Meshy bodies: each pivot where its joint is)
		var A := func(n: String, fb: Vector3) -> Vector3: return at.get(n, fb)
		body = _pv(self, "body", Vector3.ZERO)
		hips = _pv(body, "hips", A.call("hips", Vector3(0, R["hip_y"], 0)))
		torso = _pv(hips, "torso", A.call("torso", Vector3(0, R["waist"], 0)))
		head = _pv(torso, "head", A.call("head", Vector3(0, R["neck"], 0.005)))
		head.scale = Vector3.ONE * hsc
		arm_l = _pv(torso, "arm_l", A.call("arm_l", Vector3(-R["sh_x"], R["sh_y"], 0.0)))
		arm_r = _pv(torso, "arm_r", A.call("arm_r", Vector3(R["sh_x"], R["sh_y"], 0.0)))
		elbow_l = _pv(arm_l, "elbow_l", A.call("elbow_l", Vector3(0, -R["upper"], 0)))
		elbow_r = _pv(arm_r, "elbow_r", A.call("elbow_r", Vector3(0, -R["upper"], 0)))
		thigh_l = _pv(hips, "leg_l", A.call("leg_l", Vector3(-R["leg_x"], 0, 0)))
		thigh_r = _pv(hips, "leg_r", A.call("leg_r", Vector3(R["leg_x"], 0, 0)))
		knee_l = _pv(thigh_l, "knee_l", A.call("knee_l", Vector3(0, -R["thigh"], 0)))
		knee_r = _pv(thigh_r, "knee_r", A.call("knee_r", Vector3(0, -R["thigh"], 0)))
	var near: Dictionary = e["near"]
	var hp: Node3D = parts["head"]  # (the skinned figure's head pivot rides the Head bone; `head` is _pose's own)
	if near.has("tail_a"):
		tail_a = _pv(hp, "tail_a", e["tail_a_at"])
		_tail_rest = Vector3.ZERO
	if near.has("tail_b"):
		tail_b = _pv(hp, "tail_b", e["tail_b_at"])
	var mat: Material = e["mat"]
	for pn in near:
		var piv: Node3D = parts[pn]
		_mi(piv, near[pn], mat, 0.0, FAR_M)
		if (e["far"] as Dictionary).has(pn):
			_mi(piv, e["far"][pn], mat, FAR_M, 0.0)
	# the Meshy body's pieces (their own material: the Meshy texture)
	var mn: Dictionary = e["mnear"]
	for pn in mn:
		var piv: Node3D = parts[pn]
		var mm: Material = e["mmat_head"] if pn == "head" else e["mmat"]
		_mi(piv, mn[pn], mm, 0.0, FAR_M)
		if (e["mfar"] as Dictionary).has(pn):
			_mi(piv, e["mfar"][pn], mm, FAR_M, 0.0)


func _mi(parent: Node3D, mesh: Mesh, mat: Material, begin: float, end: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	parent.add_child(mi)


# --- animation ---

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		_last = Vector3.INF
		return
	_t += dt
	var gp := global_position
	var moved := 0.0
	if _last != Vector3.INF:
		moved = Vector2(gp.x - _last.x, gp.z - _last.z).length()
		if moved > 20.0 * maxf(dt, 0.001):
			moved = 0.0  # (a teleport or the origin shift)
	_last = gp
	_spd = lerpf(_spd, moved / maxf(dt, 0.001), minf(dt * 8.0, 1.0))
	var mode := anim
	if mode == "auto":
		mode = "run" if _spd > 3.4 else ("walk" if _spd > 0.35 else "idle")
	if mode == "none":
		return
	if mode == "hold":  # (Set4Figure's pole hold: the stirrup's here)
		mode = "ride"
	_mode = mode
	var ph0 := _ph
	match mode:
		"walk":
			_ph += (moved / 1.5 * TAU) if moved > 0.0 else dt * TAU * 1.7
		"run":
			_ph += (moved / 2.4 * TAU) if moved > 0.0 else dt * TAU * 2.6
		"climb":
			_ph += dt * TAU * 1.6
		_:
			_ph += dt * TAU
	# A footfall as each foot comes down (the thighs at the ends of their swing).
	if footsteps and moved > 0.0 and (mode == "walk" or mode == "run") \
			and floorf((_ph - PI * 0.5) / PI) != floorf((ph0 - PI * 0.5) / PI):
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var d := gp.distance_to(cam.global_position)
			if d < STEP_HEAR_M:
				step_sound(gp + Game.origin, mode == "run", d)
	if _sk != null:
		_skin_step(mode, dt)
	else:
		_pose(mode, minf(dt * 12.0, 1.0))
	if _pilotcam:
		# Tests (--pilotcam with --chase): the world camera close on whichever figure is out.
		var cam := get_viewport().get_camera_3d()
		if cam:
			var c := global_position + Vector3(0, height * 0.6, 0)
			cam.global_position = c + global_basis.orthonormalized() * Vector3(1.6, 0.6, -3.8)
			cam.look_at(c)


## Every joint toward its pose for `mode`, blended by k.
func _pose(mode: String, k: float) -> void:
	var t := _t
	var ph := _ph
	var s := sin(ph)
	var c := cos(ph)
	var by := 0.0
	var lean := 0.0
	var tw := 0.0
	var hd := Vector3(0, 0.22 * sin(t * 0.41) * sin(t * 0.23), 0)
	var ao: float = 0.07 if not _rig["male"] else 0.03  # (arms a little out: past her hips, his lats)
	var al := Vector3(0.05, 0, -0.1 - ao)
	var ar := Vector3(0.05, 0, 0.1 + ao)
	var el := 0.18
	var er := 0.18
	var tl := 0.0
	var tr := 0.0
	var kl := -0.03
	var kr := -0.03
	var hip_z := 0.02 * sin(t * 0.5)
	var tail := 0.0
	match mode:
		"idle":
			lean = 0.015 * sin(t * 1.6)
			al.x += 0.02 * sin(t * 1.6)
			ar.x += 0.02 * sin(t * 1.6)
		"walk":
			tl = 0.42 * s
			tr = -0.42 * s
			kl = -0.06 - 0.7 * maxf(0.0, c)
			kr = -0.06 - 0.7 * maxf(0.0, -c)
			al = Vector3(-0.32 * s, 0, -0.1 - ao)
			ar = Vector3(0.32 * s, 0, 0.1 + ao)
			el = 0.25 + 0.25 * maxf(0.0, -s)
			er = 0.25 + 0.25 * maxf(0.0, s)
			by = 0.025 * (absf(c) - 1.0)
			tw = 0.07 * s
			lean = -0.03
			hip_z = 0.0
			hd.y *= 0.3
			tail = 0.1 * sin(ph * 2.0)
		"run":
			tl = 0.75 * s - 0.1
			tr = -0.75 * s - 0.1
			kl = -0.2 - 1.3 * maxf(0.0, c)
			kr = -0.2 - 1.3 * maxf(0.0, -c)
			al = Vector3(-0.7 * s + 0.1, 0, -0.15)
			ar = Vector3(0.7 * s + 0.1, 0, 0.15)
			el = 1.25
			er = 1.25
			by = 0.05 * (absf(c) - 1.0) - 0.03
			tw = 0.12 * s
			lean = -0.22
			hip_z = 0.0
			hd = Vector3(0.15, 0, 0)
			tail = 0.35 + 0.15 * sin(ph * 2.0)
		"climb":
			al = Vector3(2.5 + 0.35 * s, 0, -0.2)
			ar = Vector3(2.5 - 0.35 * s, 0, 0.2)
			el = 0.4 + 0.5 * maxf(0.0, -s)
			er = 0.4 + 0.5 * maxf(0.0, s)
			tl = 0.15 + 0.85 * maxf(0.0, s)
			tr = 0.15 + 0.85 * maxf(0.0, -s)
			kl = -0.2 - 1.3 * maxf(0.0, s)
			kr = -0.2 - 1.3 * maxf(0.0, -s)
			lean = -0.12
			hd = Vector3(-0.35, 0, 0)
			hip_z = 0.0
		"ride":
			# On a hoist's stirrup (BOARDING B, BoardingB): the left boot on the tread, that leg straight, the right
			# a little drawn up and trailing; both hands on the grip in front of the chest, leaning in to the cable;
			# a slow sway as it rides.
			tl = 0.04
			kl = -0.04
			tr = 0.42
			kr = -0.75
			al = Vector3(1.15 + 0.03 * sin(t * 1.3), 0, -0.05)
			ar = Vector3(1.2 + 0.03 * sin(t * 1.3 + 0.6), 0, 0.05)
			el = 1.05
			er = 1.0
			lean = -0.06 + 0.02 * sin(t * 0.9)
			hd = Vector3(0.12, 0.0, 0)
			hip_z = 0.03 * sin(t * 0.9)
		"sit":
			by = -(float(_rig["hip_y"]) - float(_rig["shin"]) - 0.07)  # (the seat at the knee's height: the shin and boot)
			tl = 1.5
			tr = 1.5
			kl = -1.45
			kr = -1.45
			al = Vector3(0.5, 0, -0.12)
			ar = Vector3(0.5, 0, 0.12)
			el = 0.9
			er = 0.9
			lean = 0.05
			hip_z = 0.0
		"squirm":
			# Fighting the grip: each limb on its own slow, irregular push (about 1-2 a second, not
			# a sine), the legs drawing up and kicking out, the arms shoving at what holds them,
			# the torso twisting and arching away, the head turned from it; in bursts, with pauses
			# where they only tremble; all of it smaller as squirm_k falls. The joints still ease
			# toward it (k): weight, not snapping.
			var q := (t + squirm_seed * 3.1) * 1.5  # (the limbs' pace: about 1-2 pushes a second)
			var e := squirm_effort(t, squirm_seed, squirm_k)
			var kick_l := noise1(q * 2.3 + 11.0)
			var kick_r := noise1(q * 2.0 + 37.0)
			tl = 0.3 + 0.6 * e * kick_l
			tr = 0.3 + 0.6 * e * kick_r
			kl = -0.35 - 0.75 * e * (0.5 + 0.5 * noise1(q * 2.3 + 10.6))  # (drawn up, then driven out)
			kr = -0.35 - 0.75 * e * (0.5 + 0.5 * noise1(q * 2.0 + 36.6))
			al = Vector3(0.85 + 0.7 * e * noise1(q * 1.9 + 53.0), 0, -0.3 - 0.3 * e * (0.5 + 0.5 * noise1(q * 1.7 + 71.0)))
			ar = Vector3(0.85 + 0.7 * e * noise1(q * 2.1 + 89.0), 0, 0.3 + 0.3 * e * (0.5 + 0.5 * noise1(q * 1.6 + 97.0)))
			el = 0.45 + 0.6 * e * (0.5 + 0.5 * noise1(q * 2.2 + 113.0))  # (shoving: bent, then straightened)
			er = 0.45 + 0.6 * e * (0.5 + 0.5 * noise1(q * 2.4 + 127.0))
			tw = 0.35 * e * noise1(q * 1.3 + 131.0)
			lean = -0.1 - 0.2 * e * (0.5 + 0.5 * noise1(q * 1.1 + 151.0))  # (arching back from it)
			hip_z = 0.1 * e * noise1(q * 1.5 + 173.0)
			hd = Vector3(-0.2 + 0.2 * e * noise1(q * 1.4 + 191.0), 0.45 * e * noise1(q * 1.2 + 211.0), 0.1 * e * noise1(q * 1.7 + 223.0))
			var strain := 0.035 * e * e * noise1(q * 6.0 + 233.0)  # (a tremble, only while straining)
			al.x += strain
			ar.x -= strain
			tw += strain
			tail = 0.25 * e * noise1(q * 1.8 + 251.0)
		"dead":
			al = Vector3(0.3, 0, -1.3)
			ar = Vector3(-0.2, 0, 1.1)
			el = 0.5
			er = 0.2
			tl = 0.3
			tr = -0.1
			kl = -0.6
			kr = -0.1
			hd = Vector3(0.2, 0.6, 0)
			hip_z = 0.0
	body.position.y = lerpf(body.position.y, by, k)
	hips.rotation = hips.rotation.lerp(Vector3(0, -tw * 0.5, hip_z), k)
	torso.rotation = torso.rotation.lerp(Vector3(lean, tw, -hip_z * 0.7), k)
	head.rotation = head.rotation.lerp(hd - Vector3(lean * 0.6, tw, 0), k)
	arm_l.rotation = arm_l.rotation.lerp(al, k)
	arm_r.rotation = arm_r.rotation.lerp(ar, k)
	elbow_l.rotation.x = lerpf(elbow_l.rotation.x, el, k)
	elbow_r.rotation.x = lerpf(elbow_r.rotation.x, er, k)
	thigh_l.rotation.x = lerpf(thigh_l.rotation.x, tl, k)
	thigh_r.rotation.x = lerpf(thigh_r.rotation.x, tr, k)
	knee_l.rotation.x = lerpf(knee_l.rotation.x, kl, k)
	knee_r.rotation.x = lerpf(knee_r.rotation.x, kr, k)
	if tail_a:
		tail_a.rotation.x = lerpf(tail_a.rotation.x, tail, k * 0.5)
	if tail_b:
		tail_b.rotation.x = lerpf(tail_b.rotation.x, tail, k * 0.5)
		tail_a.rotation.z = lerpf(tail_a.rotation.z, -0.05 * sin(t * 1.3), k * 0.5)
		tail_b.rotation.z = lerpf(tail_b.rotation.z, 0.05 * sin(t * 1.3), k * 0.5)


# ================================================================ the skinned body

## The default outfit's body ("meshy_gel" / "meshy_gel_full", 2026-10-13): Meshy's auto-rig of the gel
## suit, one skinned mesh on Meshy's 24-bone skeleton (assets/pilots/rigged/gel_<sex>.glb, built by
## tools/blender/meshy_rig_pilot.py; docs/pilot_skinned.md). Two drivers on the one skeleton:
##  - Meshy's library clips for idle / walk / run / sit (the GLB's AnimationPlayer, stepped here: the
##    walk and run played at the figure's own speed, clip to clip cross-faded; past FAR_M only every
##    third frame);
##  - our procedural pose for the rest (climb, squirm, dead): _pose moves the same pivots as ever, but
##    detached ones (`hips`, `torso`, ... out of the tree), and _skin_pose turns the bones to match
##    (each bone by its pivot, the arms from Meshy's A-pose rest to our hanging-straight rest).
## A switch between the two fades over SKIN_FADE. `parts` are pivots on BoneAttachment3Ds where the
## rigid pivots were (the head's exactly: the heads and their neck join seat as before), so whatever
## is on them rides along; a limb's pivot hidden (BreachScene's bites) collapses that bone into its
## joint and caps it with a stump. The bust (women) is a blend shape on the shared mesh.
## --pilot-rigid (or force_rigid) keeps the rigid pieces (tests, the bench's "before").
const SKIN_DIR := "res://assets/pilots/rigged/gel_%s"
const PART_BONE := {"hips": "Hips", "torso": "Spine02", "head": "Head", "arm_l": "LeftArm", "arm_r": "RightArm",
	"elbow_l": "LeftForeArm", "elbow_r": "RightForeArm", "leg_l": "LeftUpLeg", "leg_r": "RightUpLeg", "knee_l": "LeftLeg", "knee_r": "RightLeg"}
const LIMB_NEXT := {"LeftArm": "LeftForeArm", "RightArm": "RightForeArm", "LeftForeArm": "LeftHand", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "RightUpLeg": "RightLeg", "LeftLeg": "LeftFoot", "RightLeg": "RightFoot"}
const LIMBS := ["arm_l", "arm_r", "elbow_l", "elbow_r", "leg_l", "leg_r", "knee_l", "knee_r"]
const CLIP_OF := {"idle": "idle_alt", "walk": "walk_quick", "run": "run", "sit": "sit"}  # (Meshy's Idle 1, Quick Walk, Run 2, Chair Sit Idle F / M)
const SKIN_FADE := 0.25  # s: from a clip into our pose and back
const SKIN_BLEND := 0.3  # s: clip to clip
const SKIN_NEAR_M := 10.0  # m from the camera: a clip stepped every frame within this (else every 2nd / 4th)
# Each bone's driver (_skin_pose): 0 the hips, 1-3 the spine (0.35, 0.7 and all of the torso's turn),
# 4 the neck (half the head's), 5 the head, 6/7 the left arm and forearm (+ hand), 8/9 the right,
# 10/11 the left thigh and shin (+ foot), 12/13 the right.
const BONE_DRIVER := {"Hips": 0, "Spine02": 1, "Spine01": 2, "Spine": 3, "neck": 4, "Head": 5, "head_end": 5, "headfront": 5,
	"LeftShoulder": 3, "LeftArm": 6, "LeftForeArm": 7, "LeftHand": 7, "RightShoulder": 3, "RightArm": 8, "RightForeArm": 9, "RightHand": 9,
	"LeftUpLeg": 10, "LeftLeg": 11, "LeftFoot": 11, "LeftToeBase": 11, "RightUpLeg": 12, "RightLeg": 13, "RightFoot": 13, "RightToeBase": 13}
static var force_rigid := "--pilot-rigid" in OS.get_cmdline_user_args()
static var skin_lod := true  # (the bench: false steps every clip every frame)
static var _cam_frame := -1
static var _cam_at := Vector3.INF
static var _cam_vp: Viewport
static var _skin := {}  # sex -> the loaded body (_skin_src)
static var _skin_have := {}  # sex -> its GLB exists
static var _skin_log := "--pilot-skin-log" in OS.get_cmdline_user_args()
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _ss: Dictionary  # this figure's _skin_src
var _virt: Node3D  # _pose's pivots, detached
var _sk_proc := false  # in our procedural pose (else a clip)
var _sk_clip := ""
var _sk_first := true
var _fade_from: Array[Quaternion] = []
var _fade_hips := Vector3.ZERO
var _fade_t := 1.0
var _bitten := {}  # bone -> true: collapsed (its limb's pivot hidden)
var _stumps := {}  # limb part -> its stump's BoneAttachment3D
var _lod_acc := 0.0


## The look wears the skinned body (the gel suit's, both heads; not --pilot-rigid).
static func skinned(lk: Dictionary) -> bool:
	if force_rigid or _meshy_variant(lk) != "gel":
		return false
	var sex := "male" if String(lk.get("body", "female")) == "male" else "female"
	if not _skin_have.has(sex):
		_skin_have[sex] = ResourceLoader.exists(SKIN_DIR % sex + ".glb")
	return _skin_have[sex]


## The skinned body for a sex, loaded once: the scene, the skeleton's rest in figure space (the
## GLB's scene -> figure space transform from its JSON: the rigid gel body's figure space, so the
## heads, the neck seal and the bust centre carry over), each bone's driver, the arms' A-pose
## correction, the parts' pivots, the shared meshes (the female's with the bust blend shape) and
## material, and the clips (looped, their root motion taken out, each one's own speed).
static func _skin_src(male: bool) -> Dictionary:
	var sex := "male" if male else "female"
	if _skin.has(sex):
		return _skin[sex]
	var path := SKIN_DIR % sex
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var R := _meshy_rig(male, "gel")
	var scene: PackedScene = load(path + ".glb")
	var n := scene.instantiate() as Node3D
	var sk := n.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ap := n.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var rb: Array = js["root_basis"]
	var ro: Array = js["root_origin"]
	var root := Transform3D(Basis(Vector3(rb[0][0], rb[0][1], rb[0][2]), Vector3(rb[1][0], rb[1][1], rb[1][2]),
		Vector3(rb[2][0], rb[2][1], rb[2][2])), Vector3(ro[0], ro[1], ro[2]))
	var rel := Transform3D.IDENTITY
	var p: Node = sk
	while p != n:
		rel = (p as Node3D).transform * rel
		p = p.get_parent()
	var skf := root * rel  # skeleton space -> figure space (the 180-degree turn, the cm, the scale)
	var W := skf.basis.orthonormalized().get_rotation_quaternion()
	var src := {"scene": scene, "root": root, "sk_path": n.get_path_to(sk), "ap_path": n.get_path_to(ap), "w": W, "wi": W.inverse(),
		"near_tris": int(js["near_tris"]), "far_tris": int(js["far_tris"])}
	var nb := sk.get_bone_count()
	var par := PackedInt32Array()
	var drv := PackedInt32Array()
	var rq: Array[Quaternion] = []
	var rpi: Array[Quaternion] = []
	var bi := {}
	for b in nb:
		bi[sk.get_bone_name(b)] = b
		par.append(sk.get_bone_parent(b))
		drv.append(int(BONE_DRIVER.get(sk.get_bone_name(b), 0)))
		rq.append(sk.get_bone_global_rest(b).basis.orthonormalized().get_rotation_quaternion())
	for b in nb:
		assert(par[b] < b, "PilotFigure: the skeleton's bones parent first")
		rpi.append(rq[par[b]].inverse() if par[b] >= 0 else Quaternion.IDENTITY)
	src["par"] = par
	src["drv"] = drv
	src["rq"] = rq
	src["rpi"] = rpi
	src["hips"] = int(bi["Hips"])
	src["hips_rest"] = sk.get_bone_rest(bi["Hips"]).origin
	var P := func(bn: String) -> Vector3: return skf * sk.get_bone_global_rest(bi[bn]).origin
	# the arms: Meshy's A-pose rest -> our pose's (hanging straight down): one turn about the shoulder
	for sd in ["l", "r"]:
		var side := "Left" if sd == "l" else "Right"
		src["c_" + sd] = Quaternion((P.call(side + "Hand") - P.call(side + "Arm")).normalized(), Vector3.DOWN)
	# the parts' pivots: where the rigid figure's are (the hips, torso and head from its rig; the limbs
	# at their joints, turned to the A-pose: -Y down the limb), in their bones' space
	var at: Dictionary = R["at"]
	var piv := {"hips": at["hips"], "torso": at["hips"] + at["torso"], "head": at["hips"] + at["torso"] + at["head"]}
	var bone := {}
	var att_inv := {}
	var pbasis := {}
	for pn in PART_BONE:
		var b: int = bi[PART_BONE[pn]]
		bone[pn] = b
		att_inv[pn] = (skf * sk.get_bone_global_rest(b)).affine_inverse()
		if not piv.has(pn):
			piv[pn] = P.call(PART_BONE[pn])
		pbasis[pn] = Basis.IDENTITY
		if pn.begins_with("arm") or pn.begins_with("elbow"):
			pbasis[pn] = Basis((src["c_" + pn.right(1)] as Quaternion).inverse())
	src["bone"] = bone
	src["piv"] = piv
	src["pbasis"] = pbasis
	src["att_inv"] = att_inv
	# the stumps (a bitten limb): at its joint, down the limb, on the parent bone
	var stump := {}
	for pn in LIMBS:
		var bn: String = PART_BONE[pn]
		var j: Vector3 = P.call(bn)
		var d: Vector3 = (P.call(LIMB_NEXT[bn]) - j).normalized()
		var y := -d
		var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var pb := sk.get_bone_parent(bi[bn])
		stump[pn] = (skf * sk.get_bone_global_rest(pb)).affine_inverse() * Transform3D(Basis(x, y, x.cross(y)), j)
	src["stump"] = stump
	# the meshes (shared by every figure of this sex) and the material
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var which := "far" if String(mi.name).ends_with("_far") else "near"
		src[which + "_path"] = n.get_path_to(mi)
		src[which + "_mesh"] = mi.mesh
		if which == "near":
			var sm := mi.mesh.surface_get_material(0) as BaseMaterial3D
			src["mat"] = _body_mat(sm.albedo_texture if sm else null, path + "_gel.png")
	# the mesh's own space -> figure space (the skin's binds: the GLB's mesh is in m, the skeleton in cm)
	var near_mi := n.get_node(src["near_path"]) as MeshInstance3D
	var skin := near_mi.skin
	src["skin"] = null
	var far_skin := (n.get_node(src["far_path"]) as MeshInstance3D).skin
	if far_skin.get_bind_count() == skin.get_bind_count():
		src["skin"] = skin
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) != far_skin.get_bind_name(i) or not skin.get_bind_pose(i).is_equal_approx(far_skin.get_bind_pose(i)):
				src["skin"] = null
	var mesh_fig :=skf * sk.get_bone_global_rest(sk.find_bone(skin.get_bind_name(0))) * skin.get_bind_pose(0)
	src["bust"] = false
	if R.has("bust"):
		src["near_mesh"] = _skin_bust_mesh(src["near_mesh"], mesh_fig, piv["torso"], R["bust"])
		src["bust"] = true
	# The boots' soles (each vertex near the ground at rest, in its main bone's rest frame): the clips
	# are set on the ground by them (Meshy's were made for its heeled feet, ours are the grafted flat
	# boots), and the in-place walk and run's speed comes from the planted foot's slide.
	var arr := (src["near_mesh"] as Mesh).surface_get_arrays(0)
	var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var BO: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var WE: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var nw := BO.size() / maxi(V.size(), 1)
	var sole := []  # [bone, point in the bone's rest frame (skeleton units), left foot]
	for i in V.size():
		if (mesh_fig * V[i]).y > 0.07:
			continue
		var bw := -1.0
		var bb := 0
		for j in nw:
			if WE[i * nw + j] > bw:
				bw = WE[i * nw + j]
				bb = BO[i * nw + j]
		var b := sk.find_bone(skin.get_bind_name(bb))
		var ps := sk.get_bone_global_rest(b) * (skin.get_bind_pose(bb) * V[i])
		sole.append([b, sk.get_bone_global_rest(b).affine_inverse() * ps, sk.get_bone_name(b).begins_with("Left")])
	var sc := skf.basis.get_scale().x
	var rest_ls: Array[Transform3D] = []
	for b in nb:
		rest_ls.append(sk.get_bone_rest(b))
	var sole_at := func(a: Animation, tr: Dictionary, t: float) -> Array:
		# [lowest y, its foot (left?), the left foot's mean ground point, the right's] at clip time t
		var G: Array[Transform3D] = []
		G.resize(nb)
		for b in nb:
			var l := rest_ls[b]
			if a != null:
				if tr.has(Vector2i(b, 0)):
					l.origin = a.position_track_interpolate(tr[Vector2i(b, 0)], t)
				if tr.has(Vector2i(b, 1)):
					l.basis = Basis(a.rotation_track_interpolate(tr[Vector2i(b, 1)], t))
			G[b] = G[par[b]] * l if par[b] >= 0 else l
		var lo := 9.0
		var left := true
		var c := [Vector3.ZERO, Vector3.ZERO]
		var cn := [0, 0]
		for s in sole:
			var q: Vector3 = skf * (G[s[0]] * s[1])
			if q.y < lo:
				lo = q.y
				left = s[2]
			var k := 0 if s[2] else 1
			c[k] += q
			cn[k] += 1
		return [lo, left, c[0] / maxi(cn[0], 1), c[1] / maxi(cn[1], 1)]
	var rest_lo: float = sole_at.call(null, {}, 0.0)[0]
	src["hips_rest"] = src["hips_rest"] + Vector3(0, -rest_lo / sc, 0)  # (our pose: the soles on the ground)
	var speed := {}
	for an in ap.get_animation_list():
		var a := ap.get_animation(an)
		a.loop_mode = Animation.LOOP_LINEAR
		# (lean clips: the tracks that only hold a bone at its rest place, and the unweighted end
		# bones' tracks, dropped: less for the mixer every frame)
		for t in range(a.get_track_count() - 1, -1, -1):
			var bn := String(a.track_get_path(t)).get_slice(":", 1)
			var b := sk.find_bone(bn)
			var drop := bn in ["head_end", "headfront"] or a.track_get_type(t) == Animation.TYPE_SCALE_3D
			if not drop and b >= 0 and b != src["hips"] and a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				drop = true
				for i in a.track_get_key_count(t):
					if (a.track_get_key_value(t, i) as Vector3).distance_to(sk.get_bone_rest(b).origin) > 0.01:
						drop = false
						break
			if drop:
				a.remove_track(t)
		var tr := {}
		var hip_t := -1
		for t in a.get_track_count():
			var tp := String(a.track_get_path(t))
			var b := sk.find_bone(tp.get_slice(":", 1))
			if b < 0:
				continue
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D:
				tr[Vector2i(b, 0)] = t
				if b == src["hips"]:
					hip_t = t
			elif a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				tr[Vector2i(b, 1)] = t
		# the clip faces the figure's way: the hips' mean turn about the vertical taken out (Meshy's
		# idles stand turned 25 degrees, or swing 80)
		var hr: int = tr.get(Vector2i(src["hips"], 1), -1)
		if hr >= 0:
			var hq0 := sk.get_bone_rest(src["hips"]).basis.get_rotation_quaternion().inverse()
			var yaw := Vector2.ZERO
			for i in a.track_get_key_count(hr):
				var fw: Vector3 = (Basis(a.track_get_key_value(hr, i) * hq0) * Vector3.BACK)
				yaw += Vector2(fw.x, fw.z).normalized()
			var fix := Quaternion(Vector3.UP, -atan2(yaw.x, yaw.y))
			for i in a.track_get_key_count(hr):
				a.track_set_key_value(hr, i, fix * a.track_get_key_value(hr, i))
			if hip_t >= 0:
				var hc: Vector3 = sk.get_bone_rest(src["hips"]).origin
				for i in a.track_get_key_count(hip_t):
					var hv: Vector3 = a.track_get_key_value(hip_t, i)
					a.track_set_key_value(hip_t, i, hc + fix * (hv - hc))
		# a cycle sampled: the lowest sole (to put on the ground), the planted foot's slide (the speed)
		var N := 48
		var lo := 9.0
		var dist := 0.0
		var dur := 0.0
		var prev := []
		var smp := []
		for i in N + 1:
			var s: Array = sole_at.call(a, tr, a.length * i / N)
			smp.append(s)
			lo = minf(lo, s[0])
		for i in N:
			var s0: Array = smp[i]
			var s1: Array = smp[i + 1]
			if s0[1] == s1[1] and s0[0] < lo + 0.025 and s1[0] < lo + 0.025:
				var k := 2 if s0[1] else 3
				dist += Vector2((s1[k] - s0[k]).x, (s1[k] - s0[k]).z).length()
				dur += a.length / N
		speed[an] = dist / dur if dur > 0.05 and (an.begins_with("walk") or an.begins_with("run")) else 0.0
		if hip_t >= 0:
			# the hips over the figure's origin (the mean of the clip), the soles on the ground
			var k := a.track_get_key_count(hip_t)
			var mean := Vector3.ZERO
			for i in k:
				mean += a.track_get_key_value(hip_t, i) / k
			var off: Vector3 = sk.get_bone_rest(src["hips"]).origin - mean
			off.y = -lo / sc
			for i in k:
				a.track_set_key_value(hip_t, i, a.track_get_key_value(hip_t, i) + off)
	src["speed"] = speed
	if _skin_log:
		LogBatch.out("PILOTFIG skinned %s: clip speeds %s, rest sole %.3f" % [sex, str(speed), rest_lo])
	n.free()
	_skin[sex] = src
	return src


## The bust (women) as a blend shape on the skinned mesh: the rigid body's _bust_mesh push at bust 1
## (the same field about the same centre, in the torso pivot's space at rest), the look's bust_of the
## weight (per figure: the mesh stays shared).
static func _skin_bust_mesh(m: Mesh, skf: Transform3D, torso: Vector3, c: Vector3) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED  # (the shape's arrays are the bust-1 positions themselves)
	out.add_blend_shape("bust")
	var inv := skf.basis.inverse()
	var dir := Vector3(0, -0.28, -1).normalized()
	for si in m.get_surface_count():
		var arr := m.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var v2 := v.duplicate()
		var n2 := nrm.duplicate()
		var moved := 0
		for i in v.size():
			var p := skf * v[i] - torso
			var w := _bust_w(p, c)
			if w <= 0.0:
				continue
			moved += 1
			v2[i] = v[i] + inv * (dir * BUST_ADD * w)
			var e := 0.006
			var gx := (_bust_w(p + Vector3(e, 0, 0), c) - _bust_w(p - Vector3(e, 0, 0), c)) / (2.0 * e)
			var gy := (_bust_w(p + Vector3(0, e, 0), c) - _bust_w(p - Vector3(0, e, 0), c)) / (2.0 * e)
			var n0 := (skf.basis * nrm[i]).normalized()
			if n0.z < 0.0:
				n2[i] = (inv * (n0 + Vector3(-gx, -gy, 0.0) * BUST_ADD * -n0.z)).normalized()
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = v2
		shape[Mesh.ARRAY_NORMAL] = n2
		if arr[Mesh.ARRAY_TANGENT] != null:
			shape[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [shape])
		out.surface_set_material(si, m.surface_get_material(si))
		if _skin_log:
			LogBatch.out("PILOTFIG bust blend shape: %d of %d verts" % [moved, v.size()])
	return out


## A detached pivot for _pose (not in the tree: nothing to draw, no transform notifications).
func _vn(parent: Node3D) -> Node3D:
	var p := Node3D.new()
	parent.add_child(p)
	return p


func _build_skinned(hsc: float) -> void:
	var S := _skin_src(_rig["male"])
	_ss = S
	body = Node3D.new()
	body.name = "body"
	add_child(body)
	parts["body"] = body
	_virt = Node3D.new()
	hips = _vn(_virt)
	torso = _vn(hips)
	head = _vn(torso)
	arm_l = _vn(torso)
	arm_r = _vn(torso)
	elbow_l = _vn(arm_l)
	elbow_r = _vn(arm_r)
	thigh_l = _vn(hips)
	thigh_r = _vn(hips)
	knee_l = _vn(thigh_l)
	knee_r = _vn(thigh_r)
	var rr := (S["scene"] as PackedScene).instantiate() as Node3D
	rr.transform = S["root"]
	body.add_child(rr)
	_sk = rr.get_node(S["sk_path"]) as Skeleton3D
	_ap = rr.get_node(S["ap_path"]) as AnimationPlayer
	_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var hard := _hardsuit_mat(_rig["male"]) if outfit_of(look) == "hardsuit" else null
	for which in ["near", "far"]:
		var mi := rr.get_node(S[which + "_path"]) as MeshInstance3D
		mi.mesh = S[which + "_mesh"]
		if S["skin"] != null:
			mi.skin = S["skin"]  # (one skin for both LODs: the skeleton feeds one set of bone matrices)
		mi.material_override = S["mat"]
		if hard != null:
			mi.material_override = hard
			_hardsuit_look(mi, look)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = FAR_M if which == "far" else 0.0
		mi.visibility_range_end = FAR_M if which == "near" else 0.0
		if which == "near" and S["bust"]:
			mi.set_blend_shape_value(0, bust_of(look))
	# The parts. The head's pivot rides its bone (a BoneAttachment3D) from the start; the others wait
	# at their rest places on the body until something is put on them (or bind_part): then they go
	# onto their bones. A BoneAttachment3D is re-placed every skeleton update (about 1.5 us a frame
	# each): eleven a figure were a third of its frame cost, and only the head carries anything today.
	for pn in PART_BONE:
		var pv := Node3D.new()
		pv.name = pn
		parts[pn] = pv
		if pn == "head":
			_part_on_bone(pn, Basis.from_scale(Vector3.ONE * hsc))
		else:
			pv.transform = Transform3D(S["pbasis"][pn], S["piv"][pn])
			body.add_child(pv)
			pv.child_entered_tree.connect(func(_c: Node) -> void: bind_part.call_deferred(pn), CONNECT_ONE_SHOT)
		if pn in LIMBS:
			pv.visibility_changed.connect(_limbs_changed)
	_ap.play(CLIP_OF["idle"])
	_ap.seek(randf() * _ap.current_animation_length, true)


## The skinned figure: puts a part's pivot on its bone now (a BoneAttachment3D: it follows the
## animation from here on). Done by itself when something is added under the pivot; callers reading a
## limb pivot's moving position call it first. The rigid figure: nothing to do.
func bind_part(pn: String) -> void:
	if _sk == null or not parts.has(pn) or (parts[pn] as Node).get_parent() is BoneAttachment3D:
		return
	_part_on_bone(pn, _ss["pbasis"][pn])


func _part_on_bone(pn: String, bs: Basis) -> void:
	var pv: Node3D = parts[pn]
	var ba := BoneAttachment3D.new()
	ba.name = "on_" + pn
	_sk.add_child(ba)
	ba.bone_name = PART_BONE[pn]
	if pv.get_parent() != null:
		pv.get_parent().remove_child(pv)
	pv.transform = (_ss["att_inv"][pn] as Transform3D) * Transform3D(bs, _ss["piv"][pn])
	ba.add_child(pv)


func _skin_clear() -> void:
	if _virt != null:
		_virt.free()
		_virt = null
	_sk = null
	_ap = null
	_sk_first = true
	_sk_clip = ""
	_bitten.clear()
	_stumps.clear()
	_fade_t = SKIN_FADE


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _virt != null:
		_virt.free()
		_virt = null


## One frame of the skinned figure: a clip (idle / walk / run / sit) or our pose (the rest).
func _skin_step(mode: String, dt: float) -> void:
	var clip: String = CLIP_OF.get(mode, "")
	var proc := clip == ""
	if proc != _sk_proc or _sk_first:
		if not _sk_first:
			_fade_capture()
		_sk_first = false
		_sk_proc = proc
		_sk_clip = ""
		_lod_acc = 0.0
		_sk.reset_bone_poses()  # (bones a clip has no track for: at rest, not left in our pose)
	var fresh := true
	if proc:
		_pose(mode, minf(dt * 12.0, 1.0))
		_skin_pose()
	else:
		body.position.y = lerpf(body.position.y, 0.0, minf(dt * 12.0, 1.0))
		if clip != _sk_clip:
			_ap.play(clip, SKIN_BLEND if _sk_clip != "" else 0.0)
			_sk_clip = clip
		var v0: float = _ss["speed"].get(clip, 0.0)
		_ap.speed_scale = clampf(_spd / v0, 0.6, 1.8) if v0 > 0.1 and _spd > 0.2 and (mode == "walk" or mode == "run") else 1.0
		# Further off, the clip is stepped less often (the frames between keep the last pose): every
		# frame within SKIN_NEAR_M, every second to FAR_M, every fourth past it (the far LOD). The
		# skeleton's update is most of a skinned figure's cost.
		_lod_acc += dt
		var every := 1
		var fr := Engine.get_process_frames()
		var vp := get_viewport()
		if fr != _cam_frame or vp != _cam_vp:  # (the camera's place, once a frame per viewport)
			_cam_frame = fr
			_cam_vp = vp
			var cam := vp.get_camera_3d()
			_cam_at = cam.global_position if cam != null else Vector3.INF
		if _cam_at != Vector3.INF and _fade_t >= SKIN_FADE and skin_lod:
			var d2 := global_position.distance_squared_to(_cam_at)
			every = 1 if d2 < SKIN_NEAR_M * SKIN_NEAR_M else (2 if d2 < FAR_M * FAR_M else 4)
		if every > 1 and (Engine.get_process_frames() + get_instance_id()) % every != 0:
			fresh = false
		else:
			_ap.advance(_lod_acc)
			_lod_acc = 0.0
	if not fresh:
		return
	for b: int in _bitten:
		_sk.set_bone_pose_scale(b, Vector3.ONE * 0.001)
	if _fade_t < SKIN_FADE:
		_fade_t += dt
		var w := smoothstep(0.0, 1.0, _fade_t / SKIN_FADE)
		for b in _fade_from.size():
			_sk.set_bone_pose_rotation(b, _fade_from[b].slerp(_sk.get_bone_pose_rotation(b), w))
		var hb: int = _ss["hips"]
		_sk.set_bone_pose_position(hb, _fade_hips.lerp(_sk.get_bone_pose_position(hb), w))


## Previews and sheets (tools/): hold the figure still in `mode` at u (0..1) of its cycle (a clip's
## time, or our pose's phase), at once (no easing, no fade). It stops animating itself.
func preview_pose(mode: String, u: float) -> void:
	set_process(false)
	anim = mode
	_ph = TAU * u
	_t = 6.0 * u
	if _sk == null:
		for i in 6:
			_pose(mode, 1.0)
		return
	_sk_first = false
	_fade_t = SKIN_FADE
	_sk.reset_bone_poses()
	var clip: String = CLIP_OF.get(mode, "")
	_sk_proc = clip == ""
	if _sk_proc:
		for i in 6:
			_pose(mode, 1.0)
		_skin_pose()
	else:
		body.position.y = 0.0
		_ap.play(clip)
		_ap.seek(_ap.current_animation_length * u, true)
		_sk_clip = clip
	for b: int in _bitten:
		_sk.set_bone_pose_scale(b, Vector3.ONE * 0.001)
	_sk.force_update_all_bone_transforms()


func _fade_capture() -> void:
	var nb := _sk.get_bone_count()
	_fade_from.resize(nb)
	for b in nb:
		_fade_from[b] = _sk.get_bone_pose_rotation(b)
	_fade_hips = _sk.get_bone_pose_position(_ss["hips"])
	_fade_t = 0.0


## Our pose on the bones: each bone turned by its pivot (_pose's, detached), in the skeleton's space;
## the arms by way of the A-pose correction (our rest hangs them straight down).
func _skin_pose() -> void:
	var S := _ss
	var W: Quaternion = S["w"]
	var Wi: Quaternion = S["wi"]
	var qh := Quaternion.from_euler(hips.rotation)
	var qtl := Quaternion.from_euler(torso.rotation)
	var qt := qh * qtl
	var qhl := Quaternion.from_euler(head.rotation)
	var qal := qt * Quaternion.from_euler(arm_l.rotation)
	var qar := qt * Quaternion.from_euler(arm_r.rotation)
	var qll := qh * Quaternion(Vector3.RIGHT, thigh_l.rotation.x)
	var qlr := qh * Quaternion(Vector3.RIGHT, thigh_r.rotation.x)
	var cl: Quaternion = S["c_l"]
	var cr: Quaternion = S["c_r"]
	var M: Array[Quaternion] = [qh, qh * Quaternion.IDENTITY.slerp(qtl, 0.35), qh * Quaternion.IDENTITY.slerp(qtl, 0.7), qt,
		qt * Quaternion.IDENTITY.slerp(qhl, 0.5), qt * qhl,
		qal * cl, qal * Quaternion(Vector3.RIGHT, elbow_l.rotation.x) * cl,
		qar * cr, qar * Quaternion(Vector3.RIGHT, elbow_r.rotation.x) * cr,
		qll, qll * Quaternion(Vector3.RIGHT, knee_l.rotation.x), qlr, qlr * Quaternion(Vector3.RIGHT, knee_r.rotation.x)]
	var A: Array[Quaternion] = []
	A.resize(M.size())
	for i in M.size():
		A[i] = Wi * M[i] * W
	var par: PackedInt32Array = S["par"]
	var drv: PackedInt32Array = S["drv"]
	var rq: Array[Quaternion] = S["rq"]
	var rpi: Array[Quaternion] = S["rpi"]
	for b in par.size():
		var g := drv[b]
		var pb := par[b]
		var q: Quaternion
		if pb < 0:
			q = A[g] * rq[b]
		elif drv[pb] == g:
			q = rpi[b] * rq[b]  # (the same driver as its parent: its rest turn)
		else:
			q = rpi[b] * (A[drv[pb]].inverse() * A[g]) * rq[b]
		_sk.set_bone_pose_rotation(b, q)
	_sk.set_bone_pose_position(S["hips"], S["hips_rest"])


## THE FEEDING's chomps on a pilot in the hands (BetaFeed; the Developer 2026-11-12: "no head, half torso etc"): 1 the
## head off, 2 the chest and arms too (half the torso left), each a red stump at the cut.
func feed_bite(n: int) -> void:
	if _sk == null:
		for pn in (["head"] if n == 1 else ["head", "torso", "arm_l", "arm_r", "elbow_l", "elbow_r"]):
			if parts.has(pn):
				(parts[pn] as Node3D).visible = false
		return
	var cut := "neck" if n == 1 else "Spine02"
	var b := _sk.find_bone(cut)
	if b < 0:
		b = _sk.find_bone("Head" if n == 1 else "Spine01")
	if b < 0 or _bitten.has(b):
		return
	_bitten[b] = true
	_sk.set_bone_pose_scale(b, Vector3.ONE * 0.001)
	var ba := BoneAttachment3D.new()
	ba.name = "feed_stump_%d" % n
	_sk.add_child(ba)
	ba.bone_name = _sk.get_bone_name(_sk.get_bone_parent(b))
	var mi := MeshInstance3D.new()
	mi.mesh = _stump_mesh(false)
	mi.material_override = _stump_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis().scaled(Vector3.ONE * (1.6 if n == 1 else 2.6)), _sk.get_bone_rest(b).origin)
	ba.add_child(mi)


## A limb's pivot hidden or shown again (BreachScene's bites): its bone collapsed into the joint (the
## pose scale, every frame) and a stump on its parent bone, or put back.
func _limbs_changed() -> void:
	if _sk == null:
		return
	for pn in LIMBS:
		var b: int = _ss["bone"][pn]
		var off := not (parts[pn] as Node3D).visible
		if off == _bitten.has(b):
			continue
		if off:
			_bitten[b] = true
			_sk.set_bone_pose_scale(b, Vector3.ONE * 0.001)
		else:
			_bitten.erase(b)
			_sk.set_bone_pose_scale(b, Vector3.ONE)
		var st: Node3D = _stumps.get(pn)
		if st == null and off:
			var ba := BoneAttachment3D.new()
			ba.name = "stump_" + pn
			_sk.add_child(ba)
			ba.bone_name = _sk.get_bone_name(_sk.get_bone_parent(b))
			var mi := MeshInstance3D.new()
			mi.mesh = _stump_mesh(pn.begins_with("leg") or pn.begins_with("knee"))
			mi.material_override = _stump_mat()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.transform = _ss["stump"][pn]
			ba.add_child(mi)
			_stumps[pn] = ba
		elif st != null:
			st.visible = off


static var _stump_meshes := {}
static var _stump_m: StandardMaterial3D


## The stumps for the mission's pipeline warm-up (BreachScene.warm_items): made at the load, not at the first bite
## (perf audit 2026-10-19: the first bitten limb built its stump and its pipeline mid-fight, 16-25 ms).
static func warm_items() -> Array:
	return [[_stump_mesh(true), _stump_mat()], [_stump_mesh(false), _stump_mat()]]


## The stump of a bitten limb: a short sleeve of the suit, torn, red at its end (along -Y from the joint).
static func _stump_mesh(leg: bool) -> Mesh:
	if _stump_meshes.has(leg):
		return _stump_meshes[leg]
	var b := FB.new()
	var r := 0.078 if leg else 0.052
	var gore := Color(0.42, 0.04, 0.04)
	tube(b, Transform3D.IDENTITY, [[-0.07, r * 0.8, r * 0.8, 0.0, 0.0, gore], [-0.058, r * 1.02, r * 1.02, 0.0, 0.0, FS_SUIT],
		[-0.03, r * 1.05, r * 1.05], [0.02, r * 0.95, r * 0.95]], 8, FS_SUIT, R_WHITE, true, true)
	_stump_meshes[leg] = b.commit()
	return _stump_meshes[leg]


static func _stump_mat() -> StandardMaterial3D:
	if _stump_m == null:
		_stump_m = StandardMaterial3D.new()
		_stump_m.vertex_color_use_as_albedo = true
		_stump_m.vertex_color_is_srgb = true
		_stump_m.roughness = 0.55
	return _stump_m


# ================================================================ mesh building

## Indexed builder: smooth normals, atlas UVs, vertex colours.
class FB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func add(p: Vector3, nn: Vector3, col: Color, t: Vector2) -> int:
		v.append(p)
		n.append(nn.normalized())
		c.append(col)
		uv.append(t / Vector2(PilotFigure.ATLAS))
		return v.size() - 1

	## A triangle facing `out` (Godot's front faces wind clockwise).
	func tri(a: int, b: int, d: int, out: Vector3) -> void:
		var fn := (v[d] - v[a]).cross(v[b] - v[a])
		if fn.length_squared() < 1e-14:
			return
		idx.append(a)
		if fn.dot(out) < 0.0:
			idx.append(d)
			idx.append(b)
		else:
			idx.append(b)
			idx.append(d)

	func quad(a: int, b: int, d: int, e: int, out: Vector3) -> void:
		tri(a, b, d, out)
		tri(a, d, e, out)

	func tri_count() -> int:
		return idx.size() / 3

	func commit() -> ArrayMesh:
		var am := ArrayMesh.new()
		if idx.is_empty():
			return am
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


static func _rp(r: Rect2, u: float, w: float) -> Vector2:
	return r.position + r.size * Vector2(u, w)


## A smooth lofted tube through elliptical sections [y, rx, rz, cx?, cz?, colour?] (ascending y),
## `segs` around (angle 0 at the front, -Z). Caps: rounded fans.
static func tube(b: FB, xf: Transform3D, secs: Array, segs: int, col: Color, reg: Rect2, cap_bot := false, cap_top := false) -> void:
	if _far and secs.size() > 3:
		secs = [secs[0], secs[secs.size() / 2], secs[secs.size() - 1]]
	var ns := secs.size()
	var rings := []
	for i in ns:
		var s: Array = secs[i]
		var y: float = s[0]
		var rx: float = s[1]
		var rz: float = s[2]
		var cx: float = s[3] if s.size() > 3 else 0.0
		var cz: float = s[4] if s.size() > 4 else 0.0
		var sc: Color = s[5] if s.size() > 5 else col
		var pa: Array = secs[maxi(i - 1, 0)]
		var pb: Array = secs[mini(i + 1, ns - 1)]
		var dy: float = float(pb[0]) - float(pa[0])
		var dr: float = ((float(pb[1]) + float(pb[2])) - (float(pa[1]) + float(pa[2]))) * 0.5
		var slope := -dr / dy if absf(dy) > 1e-5 else 0.0
		var rr := (rx + rz) * 0.5
		var ring := []
		for j in segs + 1:
			var a := TAU * j / segs
			var p := Vector3(cx + rx * sin(a), y, cz - rz * cos(a))
			var nn := Vector3(sin(a) * rr / maxf(rx, 1e-4), slope, -cos(a) * rr / maxf(rz, 1e-4))
			ring.append(b.add(xf * p, xf.basis * nn, sc, _rp(reg, float(j) / segs, float(i) / maxf(ns - 1, 1))))
		rings.append(ring)
	for i in ns - 1:
		for j in segs:
			var a0: int = rings[i][j]
			var a1: int = rings[i][j + 1]
			var b1: int = rings[i + 1][j + 1]
			var b0: int = rings[i + 1][j]
			var out := (b.n[a0] + b.n[a1] + b.n[b0] + b.n[b1])
			b.quad(a0, a1, b1, b0, out)
	for cap: int in [0, 1]:
		if (cap == 0 and not cap_bot) or (cap == 1 and not cap_top):
			continue
		var si := 0 if cap == 0 else ns - 1
		var s: Array = secs[si]
		var cx: float = s[3] if s.size() > 3 else 0.0
		var cz: float = s[4] if s.size() > 4 else 0.0
		var sc: Color = s[5] if s.size() > 5 else col
		var up := Vector3.DOWN if cap == 0 else Vector3.UP
		var ctr := b.add(xf * Vector3(cx, s[0], cz), xf.basis * up, sc, _rp(reg, 0.5, 0.5))
		var ring: Array = rings[si]
		for j in segs:
			b.tri(ctr, ring[j], ring[j + 1], xf.basis * up)


## An ellipsoid (lat/long), centre c, radii r.
static func ball(b: FB, xf: Transform3D, c: Vector3, r: Vector3, segs: int, rows: int, col: Color, reg: Rect2) -> void:
	var secs := []
	for i in rows + 1:
		var ph := PI * (1.0 - float(i) / rows)
		var sy := cos(ph)
		var sr := maxf(sin(ph), 0.04)
		secs.append([c.y + r.y * sy, r.x * sr, r.z * sr, c.x, c.z])
	tube(b, xf, secs, segs, col, reg, true, true)


## A box with softened normals and the armour-panel texture on every face.
static func box(b: FB, xf: Transform3D, size: Vector3, col: Color, reg := R_PANEL, soft := 0.35) -> void:
	var h := size * 0.5
	var faces := [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]
	for f in faces:
		var nn: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var ids := []
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p: Vector3 = (nn + u * q.x + w * q.y) * h
			var sn: Vector3 = nn + (p / h.max(Vector3.ONE * 1e-4)) * soft
			ids.append(b.add(xf * p, xf.basis * sn, col, _rp(reg, (q.x + 1) * 0.5, (1 - q.y) * 0.5)))
		b.quad(ids[0], ids[1], ids[2], ids[3], xf.basis * nn)


## A strand clump along `pts`: a flattened diamond tube `w` wide, `th` thick, tapering to a point;
## normals lean out from `oc` (the head's centre) so the hair shades as one soft mass.
static func clump(b: FB, pts: Array, w: float, th: float, c0: Color, c1: Color, oc: Vector3) -> void:
	var np := pts.size()
	if np < 2:
		return
	var rings := []
	for k in np - 1:
		var p: Vector3 = pts[k]
		var d: Vector3 = ((pts[k + 1] as Vector3) - (pts[k - 1] as Vector3 if k > 0 else p)).normalized()
		var o: Vector3 = (p - oc).normalized()
		var wd := d.cross(o)
		if wd.length_squared() < 1e-6:
			wd = d.cross(Vector3.RIGHT)
		wd = wd.normalized()
		var td := wd.cross(d).normalized()
		if td.dot(o) < 0.0:
			td = -td
		var f := float(k) / (np - 1)
		var sw := w * (1.0 - pow(f, 1.6) * _taper)
		var st := th * (1.0 - f * 0.6)
		var col := c0.lerp(c1, f)
		var ring := []
		var dirs := [wd, td, -wd, -td, wd]
		var sz := [sw, st, sw, st, sw]
		for j in 5:
			var dv: Vector3 = dirs[j]
			var nn: Vector3 = (dv * 0.45 + o * 0.9 + td * 0.3)
			ring.append(b.add(p + dv * float(sz[j]), nn, col, _rp(R_HAIR, j / 4.0, f)))
		rings.append(ring)
	for k in rings.size() - 1:
		for j in 4:
			var a0: int = rings[k][j]
			var a1: int = rings[k][j + 1]
			var b1: int = rings[k + 1][j + 1]
			var b0: int = rings[k + 1][j]
			var mid: Vector3 = ((pts[k] as Vector3) + (pts[k + 1] as Vector3)) * 0.5
			b.quad(a0, a1, b1, b0, (b.v[a0] + b.v[b0]) * 0.5 - mid)
	var tip: Vector3 = pts[np - 1]
	var tpi := b.add(tip, (tip - oc), c1, _rp(R_HAIR, 0.5, 1.0))
	var last: Array = rings[rings.size() - 1]
	for j in 4:
		b.tri(last[j], last[j + 1], tpi, (b.v[last[j]] + b.v[last[j + 1]]) * 0.5 - (pts[np - 2] as Vector3))


# --- the head shape (head space: the neck's base at the origin, the face toward -Z) ---

const HC := Vector3(0, 0.148, 0.004)  # the skull's centre

static func _skull_secs(male: bool) -> Array:
	var jw := 1.08 if male else 1.0
	# (a narrower, more angular jaw to a neat chin: the portraits', 2026-10-13)
	return [[0.026, 0.016 * jw, 0.02, 0.0, -0.054], [0.045, 0.038 * jw, 0.046, 0.0, -0.032], [0.07, 0.06 * jw, 0.072, 0.0, -0.012],
		[0.1, 0.077, 0.092, 0.0, 0.0], [0.135, 0.084, 0.1, 0.0, 0.004], [0.175, 0.085, 0.1, 0.0, 0.007],
		[0.21, 0.079, 0.094, 0.0, 0.009], [0.24, 0.064, 0.078, 0.0, 0.01], [0.262, 0.04, 0.05, 0.0, 0.01], [0.272, 0.012, 0.015, 0.0, 0.01]]


## The skull's surface point in front at (x, y) (the face decal lies on it).
static func _skull_front(secs: Array, x: float, y: float) -> Vector3:
	var a: Array = secs[0]
	var bb: Array = secs[secs.size() - 1]
	for i in secs.size() - 1:
		if y <= float(secs[i + 1][0]):
			a = secs[i]
			bb = secs[i + 1]
			break
	var t := clampf((y - float(a[0])) / maxf(float(bb[0]) - float(a[0]), 1e-4), 0.0, 1.0)
	var rx := lerpf(a[1], bb[1], t)
	var rz := lerpf(a[2], bb[2], t)
	var cz := lerpf(a[4], bb[4], t)
	var q := clampf(x / rx, -0.97, 0.97)
	return Vector3(x, y, cz - rz * sqrt(1.0 - q * q))


## The skull's normal there (as the tube's own smooth normals have it).
static func _skull_normal(secs: Array, x: float, y: float) -> Vector3:
	var k := 0
	for i in secs.size() - 1:
		if y <= float(secs[i + 1][0]):
			k = i
			break
	var a: Array = secs[k]
	var bb: Array = secs[k + 1]
	var t := clampf((y - float(a[0])) / maxf(float(bb[0]) - float(a[0]), 1e-4), 0.0, 1.0)
	var rx := lerpf(a[1], bb[1], t)
	var rz := lerpf(a[2], bb[2], t)
	var dr := ((float(bb[1]) + float(bb[2])) - (float(a[1]) + float(a[2]))) * 0.5
	var slope := -dr / maxf(float(bb[0]) - float(a[0]), 1e-4)
	var rr := (rx + rz) * 0.5
	var q := clampf(x / rx, -0.97, 0.97)
	var c := sqrt(1.0 - q * q)
	return Vector3(q * rr / rx, slope, -c * rr / rz).normalized()


## Hair shell: the ellipsoid the strands drape over.
const SHELL_R := Vector3(0.097, 0.13, 0.112)


static func _shell(p: Vector3, grow: float, hug := false) -> Vector3:
	var r := SHELL_R + Vector3.ONE * grow
	var q := (p - HC) / r
	if q.length() < 1.0 or (hug and p.y > _hug_y):
		p = HC + q.normalized() * r
	# the back and shoulders (head space: the neck's base at y 0)
	if p.y < 0.06:
		p.z = maxf(p.z, 0.085 + (0.06 - p.y) * 0.12)
		p.x = clampf(p.x, -0.15, 0.15)
	return p


## A strand from `root` heading `dir`, falling under `grav` per step, over the shell, until it
## is `length` long or below stop_y. wig = a wave across it.
static func _drape(root: Vector3, dir: Vector3, length: float, steps: int, grav: float, grow: float, stop_y := -9.0, wig := 0.0, wseed := 0.0, hug := true) -> Array:
	var pts := [root]
	var p := root
	var d := dir.normalized()
	var seg := length / steps
	for k in steps:
		d = (d + Vector3(0, -grav, 0)).normalized()
		var np := _shell(p + d * seg, grow, hug)
		if wig > 0.0 and np.y < HC.y - 0.02:
			var side := d.cross(np - HC).normalized()
			np += side * wig * sin(k * 1.9 + wseed)
		d = (np - p).normalized()
		p = np
		pts.append(p)
		if p.y < stop_y:
			break
	return pts


## A point on the hair cap: theta round from the front (+ to the figure's left... x = sin), phi down from the top.
static func _cap_pt(theta: float, phi: float, grow: float) -> Vector3:
	var r := SHELL_R + Vector3.ONE * (grow - 0.012)
	return HC + Vector3(r.x * sin(phi) * sin(theta), r.y * cos(phi), -r.z * sin(phi) * cos(theta))


## How far down the cap reaches at theta (front: the hairline; sides: past the ears; back: the nape).
static func _hairline(theta: float, kind: String) -> float:
	var f := (1.0 - cos(theta)) * 0.5
	var front := 0.92 if kind != "buzz" else 0.82
	var back := 2.25 if kind != "buzz" else 2.05
	return lerpf(front, back, smoothstep(0.0, 1.0, f))


# --- building one look ---

static func _build_all(lk: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var R := _rig_for(lk)
	var tex := _paint_atlas(lk, R["male"])
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	# The concept's semi-gloss suit (2026-10-13): a soft specular and a rim of light on the suit,
	# the plates and the glossy chest plate only (a mask of the atlas: R the rim, G its tint, B the
	# roughness; the face, hair and gloves stay matte). The same one material: no extra draws.
	if _mask_tex == null:
		_mask_tex = _paint_mask()
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.roughness = 1.0
	mat.roughness_texture = _mask_tex
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.rim_enabled = true
	mat.rim = 0.45
	mat.rim_tint = 0.35
	mat.rim_texture = _mask_tex
	# the lights: the atlas's R_LIGHT glows (the emission mask), the rest doesn't
	if _emit_tex == null:
		var em := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGB8)
		em.fill(Color.BLACK)
		em.fill_rect(Rect2i(R_LIGHT.position - Vector2(4, 4), R_LIGHT.size + Vector2(8, 8)), Color.WHITE)
		_emit_tex = ImageTexture.create_from_image(em)
	mat.emission_enabled = true
	mat.emission = FS_LIGHT
	mat.emission_energy_multiplier = 0.95
	mat.emission_texture = _emit_tex
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY  # (ADD would light it all)
	var out := {"rig": R, "mat": mat, "near": {}, "far": {}, "tris": 0, "far_tris": 0, "mnear": {}, "mfar": {}, "skin": skinned(lk)}
	for q: int in [1, 0]:
		var parts := _build_parts(lk, R, q, out)
		var dst: Dictionary = out["near"] if q == 1 else out["far"]
		var n := 0
		for pn in parts:
			var fb: FB = parts[pn]
			n += fb.tri_count()
			if fb.tri_count() > 0:
				dst[pn] = fb.commit()
		out["tris" if q == 1 else "far_tris"] = n
	if is_meshy(lk):
		_meshy_parts(lk, R, out)
	if String(lk.get("head", "human")) == "frog":
		_ace_meshy(out)
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return out


# --- the hybrid: the Meshy body (docs/pilot_hybrid.md) ---

const MESHY_DIR := "res://assets/pilots/meshy_%s"
const MESHY_GEL_DIR := "res://assets/pilots/meshy_gel_%s"
## Our procedural head on the Meshy body: larger than on the procedural bodies (the concept's and
## Meshy's anime proportions: a bigger head on long legs), its neck rising out of the Meshy collar.
const MESHY_HEAD_S := {"female": 1.12, "male": 1.06}
## ... on the gel suit's slimmer figure (its own smaller head, the neck out of the open neckline).
const MESHY_GEL_HEAD_S := {"female": 1.05, "male": 1.02}
static var _meshy := {}  # "female" / "male" (+ "_gel") -> {"near": {piece: mesh}, "far", "tex", "rig", "mat"}


## Which Meshy body a look wears: "" (the hybrid's, "meshy" / "meshy_full") or "gel" ("meshy_gel").
static func _meshy_variant(lk: Dictionary) -> String:
	var o := outfit_of(lk)
	return "gel" if o.begins_with("meshy_gel") or o == "hardsuit" else ""


## The Meshy body for a sex, loaded once: its pieces (assets/pilots/meshy_<sex>.glb, built by
## tools/blender/meshy_pilot.py, each piece already in its pivot's space) and its rig (.json).
static func _meshy_src(male: bool, variant := "") -> Dictionary:
	var sex := "male" if male else "female"
	var key := sex + ("_" + variant if variant != "" else "")
	if _meshy.has(key):
		return _meshy[key]
	var path := (MESHY_GEL_DIR if variant == "gel" else MESHY_DIR) % sex
	var src := {"rig": _meshy_rig(male, variant), "near": {}, "far": {}}
	var tex := {}  # "body" / "head" -> the GLB's own textures (the body's baked atlas, Meshy's head)
	var scene: PackedScene = load(path + ".glb")
	var root := scene.instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		var m: Mesh = (mi as MeshInstance3D).mesh
		var which := "head" if n.begins_with("head") else "body"
		if not tex.has(which) and m.get_surface_count() > 0:
			var sm := m.surface_get_material(0) as BaseMaterial3D
			if sm != null:
				tex[which] = sm.albedo_texture
		if n.ends_with("_far"):
			src["far"][n.trim_suffix("_far")] = m
		else:
			src["near"][n] = m
	root.free()
	for which in tex:
		var mat: StandardMaterial3D
		if which == "body":
			mat = _body_mat(tex[which], path + "_gel.png" if variant == "gel" else "")
		else:  # (the face and hair: matte, as the procedural head)
			mat = StandardMaterial3D.new()
			mat.albedo_texture = tex[which]
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			mat.roughness = 1.0
			mat.metallic_specular = 0.2
		src["mat_" + which] = mat
	_meshy[key] = src
	return src


## The Meshy body's rig for a sex (assets/pilots/meshy[_gel]_<sex>.json, written by
## tools/blender/meshy_pilot.py: each pivot's place, lengths, the bust's centre, the neck seal),
## loaded once. The skinned gel body (_skin_src) shares it: the same figure space.
static var _meshy_rigs := {}


static func _meshy_rig(male: bool, variant := "") -> Dictionary:
	var sex := "male" if male else "female"
	var key := sex + ("_" + variant if variant != "" else "")
	if _meshy_rigs.has(key):
		return _meshy_rigs[key]
	var path := (MESHY_GEL_DIR if variant == "gel" else MESHY_DIR) % sex
	var js = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var R := {}
	for k in js:
		R[k] = js[k]
	R["male"] = male
	var at := {}
	for k in js["at"]:
		var v: Array = js["at"][k]
		at[k] = Vector3(v[0], v[1], v[2])
	R["at"] = at
	for k in ["ankle_l", "ankle_r", "bust"]:
		if js.has(k):
			R[k] = Vector3(js[k][0], js[k][1], js[k][2])
	R["head_s"] = (MESHY_GEL_HEAD_S if variant == "gel" else MESHY_HEAD_S)[sex]
	R["variant"] = variant
	_meshy_rigs[key] = R
	return R


## The Meshy body's material: its baked texture, the suit's satin plates and the glossy chest plate
## (a soft sheen); the gel suit's sheen from its mask (`gel`, a PNG: R the gel, G the roughness factor).
static func _body_mat(tex: Texture2D, gel := "") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.roughness = 0.62
	mat.metallic_specular = 0.35
	mat.rim_enabled = true
	mat.rim = 0.25
	mat.rim_tint = 0.4
	if gel != "" and ResourceLoader.exists(gel):
		# The gel sheath: glossy, smooth, a wet clear layer over its purple (a mask baked from the
		# texture's purple: R the gel, G the roughness factor). The same material samples it: no
		# extra draw call.
		var gm: Texture2D = load(gel)
		mat.roughness_texture = gm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.08
		mat.clearcoat_texture = gm
		mat.metallic_specular = 0.5
		mat.rim = 0.35
	return mat


## The PILOT HARDSUIT's material for a sex (outfit "hardsuit"): the gel body's repaint
## (assets/pilots/rigged/hardsuit_<sex>.png, its mask _mask.png: R the piping, G the shoulder plates'
## rank coordinate, B the gloss; tools/blender/hardsuit_tex.py) in shaders/pilot_hardsuit.gdshader. One
## material a sex, shared: each figure's trim and rank are instance uniforms (_hardsuit_look), so no
## material copies and still one draw a figure. null if the textures are missing (the gel suit then).
## (--pilot-rigid: the rigid gel pieces have their own UVs; a hardsuit look wears the gel suit there.)
const HARDSUIT_TEX := "res://assets/pilots/rigged/hardsuit_%s"
static var _hs_mats := {}


static func _hardsuit_mat(male: bool) -> ShaderMaterial:
	var sex := "male" if male else "female"
	if not _hs_mats.has(sex):
		var p := HARDSUIT_TEX % sex
		var mat: ShaderMaterial = null
		if ResourceLoader.exists(p + ".png") and ResourceLoader.exists(p + "_mask.png"):
			mat = ShaderMaterial.new()
			mat.shader = load("res://shaders/pilot_hardsuit.gdshader")
			mat.set_shader_parameter("albedo_tex", load(p + ".png"))
			mat.set_shader_parameter("mask_tex", load(p + "_mask.png"))
		_hs_mats[sex] = mat
	return _hs_mats[sex]


## A hardsuit figure's own TRIM (look "trim": ChibiOutfits.TRIMS, else the pilot's colour, look "suit")
## and RANK (look "rank": ChibiOutfits.RANK_MARKS; CADET bare plates) on one of its meshes.
static func _hardsuit_look(mi: GeometryInstance3D, lk: Dictionary) -> void:
	var trim := ChibiOutfits.trim_colour(lk, _c(lk.get("suit"), Color("#d8dce6")))
	var rk: Dictionary = ChibiOutfits.RANK_MARKS.get(String(lk.get("rank", "CADET")), {})
	var lin := trim.srgb_to_linear()
	mi.set_instance_shader_parameter("trim", Vector3(lin.r, lin.g, lin.b))
	# (the plate itself is never recoloured: ACE one gold bar, KENSEI a gold bar and a red one)
	var gold: bool = rk.get("gold", false)
	var mark: bool = rk.get("mark", false)
	var n := float(rk.get("bars", 0))
	if gold:
		n = 2.0 if mark else 1.0
	mi.set_instance_shader_parameter("bars", n)
	mi.set_instance_shader_parameter("gold", 1.0 if gold else 0.0)
	mi.set_instance_shader_parameter("mark", 1.0 if mark else 0.0)


## The look's Meshy pieces: the body (the female's torso with the look's bust), Meshy's head
## only for "meshy_full" without a meme head.
static func _meshy_parts(lk: Dictionary, R: Dictionary, out: Dictionary) -> void:
	var full := _meshy_head_on(lk)
	if out.get("skin", false):
		# the skinned gel body (one mesh on the skeleton, _skin_src) and, for "meshy_gel_full", the
		# Meshy head seated on its Head bone
		var ss := _skin_src(R["male"])
		out["tris"] += int(ss["near_tris"])
		out["far_tris"] += int(ss["far_tris"])
		if full:
			var hs := _gel_head(R["male"])
			out["mmat_head"] = hs["mat"]
			for lod in ["near", "far"]:
				out["m" + lod]["head"] = hs[lod]
				out["tris" if lod == "near" else "far_tris"] += _tri_n(hs[lod])
		return
	var src := _meshy_src(R["male"], R.get("variant", ""))
	out["mmat"] = src["mat_body"]
	out["mmat_head"] = src.get("mat_head", src["mat_body"])
	if full and not src["near"].has("head"):
		# "meshy_gel_full": the hybrid's Meshy head (its face, hair and neck) seated on the gel
		# body's neck seal
		var hs := _gel_head(R["male"])
		out["mmat_head"] = hs["mat"]
		for lod in ["near", "far"]:
			out["m" + lod]["head"] = hs[lod]
			out["tris" if lod == "near" else "far_tris"] += _tri_n(hs[lod])
	for lod in ["near", "far"]:
		var dst: Dictionary = out["m" + lod]
		var n := 0
		for pn in src[lod]:
			if pn == "head" and not full:
				continue
			var m: Mesh = src[lod][pn]
			if pn == "torso" and R.has("bust"):
				m = _bust_mesh(m, R["bust"], bust_of(lk))
			dst[pn] = m
			n += _tri_n(m)
		out["tris" if lod == "near" else "far_tris"] += n


## Meshy's own head on the look (not ours): "meshy_full" / "meshy_gel_full" / "hardsuit" without a meme head.
static func _meshy_head_on(lk: Dictionary) -> bool:
	return outfit_of(lk) in ["meshy_full", "meshy_gel_full", "hardsuit"] and not String(lk.get("head", "human")) in MEME_HEADS


## "meshy_gel_full": the concept pilots' Meshy heads (the hybrid's: her red bob, his brown hair; the
## face, hair and ear units) on the gel body: assets/pilots/meshy_gel_<sex>_head.glb, built by
## tools/blender/meshy_gel_head.py from the hybrid's head (the concept's collar off, a neck of the
## face's own skin tone from inside the jaw down through the gel body's neck seal, scaled to the
## slimmer figure, already in the gel body's head pivot space). No material of its own: it wears
## the hybrid's head material (assets/pilots/meshy_<sex>_meshy_head.png). Loaded once per sex.
const MESHY_GEL_HEAD := "res://assets/pilots/meshy_gel_%s_head.glb"
static var _gel_heads := {}


static func _gel_head(male: bool) -> Dictionary:
	var sex := "male" if male else "female"
	if _gel_heads.has(sex):
		return _gel_heads[sex]
	var hyb := _meshy_src(male, "")
	var out := {"mat": hyb.get("mat_head", hyb["mat_body"])}
	var root := (load(MESHY_GEL_HEAD % sex) as PackedScene).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		out["far" if String(mi.name).ends_with("_far") else "near"] = (mi as MeshInstance3D).mesh
	root.free()
	_gel_heads[sex] = out
	return out


static func _tri_n(m: Mesh) -> int:
	var n := 0
	for i in m.get_surface_count():
		var ix: int = m.surface_get_array_index_len(i)
		n += (ix if ix > 0 else int(m.surface_get_array_len(i))) / 3
	return n


## Meshy's female bust is about the procedural figure's low end (a 4 cm swell): bust 0..1 adds up
## to 5 cm more (4.0 to 9.0 cm, as PilotFigure's), baked into this look's own copy of the torso
## (looks are cached: no per-frame cost, no blend-shape pass). Each side a broad soft dome: the
## gentle (1 - r^2)^1.5 slope above its fullest point, a fuller (1 - r^2) lower half, a wide base
## melting into the ribs and sides, no apex; the two blend by a soft max (a slight separation
## between them); pushed forward and a little down, fading out toward the back. The chest plate
## and the suit move with it (one surface): it stays covered.
const BUST_ADD := 0.05  # m at bust 1, at the fullest point
const BUST_RX := 0.085  # each dome's half width (m)
const BUST_RY_UP := 0.1
const BUST_RY_DN := 0.075


static func _bust_w(p: Vector3, c: Vector3) -> float:
	var w := 0.0
	for sx: float in [-1.0, 1.0]:
		var dx := (p.x - sx * c.x) / BUST_RX
		var dy := p.y - c.y
		dy /= BUST_RY_UP if dy > 0.0 else BUST_RY_DN
		var r2 := dx * dx + dy * dy
		if r2 < 1.0:
			var k := pow(1.0 - r2, 1.5 if dy > 0.0 else 1.0)
			w += k * k * k * k  # (a soft max: the p-norm, p = 4)
	return pow(w, 0.25) * (1.0 - smoothstep(c.z + 0.02, c.z + 0.09, p.z))  # (the front only)


static func _bust_mesh(m: Mesh, c: Vector3, bust: float) -> Mesh:
	if bust <= 0.001:
		return m
	var amt := BUST_ADD * bust
	var dir := Vector3(0, -0.28, -1).normalized()
	var out := ArrayMesh.new()
	for si in m.get_surface_count():
		var arr := m.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			var p := v[i]
			var w := _bust_w(p, c)
			if w <= 0.0:
				continue
			v[i] = p + dir * amt * w
			# the normal tilted by the push's slope (the field's gradient): a front surface z = f(x, y)
			# pushed by -a w has the normal (-a w_x, -a w_y, -1) wherever it faces forward
			var e := 0.006
			var gx := (_bust_w(p + Vector3(e, 0, 0), c) - _bust_w(p - Vector3(e, 0, 0), c)) / (2.0 * e)
			var gy := (_bust_w(p + Vector3(0, e, 0), c) - _bust_w(p - Vector3(0, e, 0), c)) / (2.0 * e)
			var n0 := nrm[i]
			if n0.z < 0.0:
				nrm[i] = (n0 + Vector3(-gx, -gy, 0.0) * amt * -n0.z).normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static func _c(v: Variant, fb: Color) -> Color:
	return Chibi._col(v, fb)


## The look's colours.
static func _palette(lk: Dictionary) -> Dictionary:
	var officer := bool(lk.get("officer", false))
	var hk := String(lk.get("head", "human"))
	var skin: Color = Chibi.SKIN_TONES[clampi(int(lk.get("skin", 1)), 0, Chibi.SKIN_TONES.size() - 1)]
	match hk:  # (the meme heads' own colours, as the chibi's head_palette has them)
		"frog": skin = Color("#5f9a3a")
		"apu": skin = Chibi.APU_GREEN
		"peepo": skin = Color("#4f9a40")
		"wojak", "doomer": skin = skin.lerp(Color("#f4efe8"), 0.6)
		"doge": skin = Color("#d9a35a")
	var accent := _c(lk.get("suit"), Color("#d8dce6"))
	var P := {
		"outfit": outfit_of(lk),
		"skin": skin,
		"hair": _c(lk.get("hair"), Color("#3b2a22")),
		"eyes": _c(lk.get("eyes"), Color("#2a5fd0")),
		"accent": Chibi.GOLD if officer else accent,
		"suit": Chibi.VET_SUIT if officer else _c(lk.get("suit_base"), Chibi.SUIT_NAVY),
		"plate": Color("#3a3d52") if officer else _c(lk.get("plate"), Chibi.PLATE_BLUE),
		"plate_dk": FS_PLATE_DK,
		"web": Chibi.WEBBING,
		"glove": Chibi.APU_GREEN if hk == "apu" else Chibi.GLOVE,  # (Apu's own little green frog hands, as the chibi's)
		"boot": Chibi.BOOT,
		"glow": _c(lk.get("glow"), accent.lightened(0.35)),
		"metal": Chibi.BUCKLE,
		"stripe": Chibi.GOLD if officer else accent,
	}
	if P["outfit"] != "harness":
		# The lore suit for everyone (the concept's black, charcoal and blue): the pilot's own
		# colour only as the pauldrons' stripe; an officer's plates a shade darker, the stripe gold.
		P["suit"] = FS_SUIT
		P["plate"] = FS_PLATE.darkened(0.12) if officer else FS_PLATE
		P["glove"] = Chibi.APU_GREEN if hk == "apu" else FS_GLOVE
		P["boot"] = FS_PLATE_DK
	return P


## The body's shape under the outfit (part spaces as the rig's pivots), per sex: section tables
## [y, rx, rz, cx, cz] for tube() / _ell_pt, and the torso's bust (or chest) swell.
static func _body_dims(R: Dictionary, bust := 0.6) -> Dictionary:
	var male: bool = R["male"]
	var up: float = R["upper"]
	var fo: float = R["fore"]
	var th: float = R["thigh"]
	var sh: float = R["shin"]
	var D := {}
	var k := 1.06 if male else 0.94  # (arm girth: slim, the concept's)
	var lk := 1.05 if male else 1.0  # (lower leg)
	var fk := 1.0 if male else 0.93  # (foot)
	# (sleek, tapered limbs, 2026-10-13: the elbow, wrist, knee and ankle narrower, the calf and
	# forearm swelling between)
	D["upper"] = [[-up - 0.01, 0.034 * k, 0.037 * k], [-up * 0.8, 0.037 * k, 0.04 * k], [-up * 0.5, 0.045 * k, 0.048 * k], [-0.03, 0.05 * k, 0.052 * k], [0.035, 0.038 * k, 0.04 * k]]
	D["fore"] = [[-fo + 0.015, 0.028 * k, 0.03 * k], [-fo * 0.7, 0.033 * k, 0.035 * k], [-fo * 0.35, 0.04 * k, 0.042 * k], [-0.04, 0.041 * k, 0.043 * k], [0.03, 0.035 * k, 0.035 * k]]
	D["glove"] = [[-fo - 0.076 * k, 0.02 * k, 0.034 * k, 0.0, -0.006], [-fo - 0.04 * k, 0.028 * k, 0.046 * k, 0.0, -0.005], [-fo + 0.0, 0.032 * k, 0.036 * k], [-fo + 0.03, 0.036 * k, 0.036 * k]]
	D["shin"] = [[-sh + 0.03, 0.035 * lk, 0.038 * lk], [-sh * 0.8, 0.039 * lk, 0.043 * lk, 0.0, 0.004], [-sh * 0.55, 0.049 * lk, 0.055 * lk, 0.0, 0.012],
		[-sh * 0.25, 0.047 * lk, 0.051 * lk, 0.0, 0.008], [-0.06, 0.041 * lk, 0.045 * lk], [0.03, 0.049 * lk, 0.051 * lk]]
	# (chunky armoured boots, the concept's: up the ankle to a flared cuff)
	D["boot"] = [[-sh - 0.07, 0.038 * fk, 0.132 * fk, 0.0, -0.052 * fk], [-sh - 0.056, 0.04 * fk, 0.13 * fk, 0.0, -0.05 * fk], [-sh - 0.005, 0.05 * lk, 0.088 * fk, 0.0, -0.018],
		[-sh + 0.055, 0.044 * lk, 0.054 * lk, 0.0, 0.002], [-sh + 0.1, 0.05 * lk, 0.058 * lk, 0.0, 0.002]]
	D["k"] = k
	D["lk"] = lk
	if male:
		D["thigh"] = [[-th - 0.01, 0.056, 0.06], [-th * 0.75, 0.066, 0.07], [-th * 0.45, 0.079, 0.083], [-0.06, 0.092, 0.096, 0.004], [0.04, 0.088, 0.09]]
		D["pelvis"] = [[-0.1, 0.11, 0.08], [-0.06, 0.14, 0.095, 0.0, 0.004], [0.0, 0.15, 0.1, 0.0, 0.006], [0.06, 0.142, 0.094, 0.0, 0.006], [0.12, 0.12, 0.084, 0.0, 0.005]]
		D["torso"] = [[-0.03, 0.134, 0.09, 0.0, 0.005], [0.0, 0.127, 0.088, 0.0, 0.005], [0.06, 0.112, 0.083, 0.0, 0.004], [0.13, 0.124, 0.088, 0.0, 0.0],
			[0.21, 0.16, 0.102, 0.0, -0.003], [0.28, 0.177, 0.106, 0.0, -0.004], [0.34, 0.183, 0.1, 0.0, 0.0], [0.38, 0.158, 0.086, 0.0, 0.006],
			[0.405, 0.088, 0.064, 0.0, 0.01], [0.445, 0.056, 0.052, 0.0, 0.012]]
		D["bust"] = [0.003, 0.285, 0.03, 0.045, 0.45, 0.4]  # (the pectorals: a gentle swell)
		D["rows"] = [-0.03, 0.06, 0.13, 0.21, 0.25, 0.28, 0.31, 0.34, 0.38, 0.405, 0.445]
		D["rows_far"] = [-0.03, 0.06, 0.21, 0.31, 0.445]
		D["dy"] = 0.012  # (the chest's plates sit this much higher than a woman's)
		D["collar"] = [[0.375, 0.086, 0.076, 0.0, 0.01], [0.482, 0.066, 0.063, 0.0, 0.012]]
	else:
		D["thigh"] = [[-th - 0.01, 0.05, 0.054], [-th * 0.75, 0.059, 0.063], [-th * 0.45, 0.074, 0.078], [-0.06, 0.092, 0.094, 0.006], [0.04, 0.088, 0.088, 0.004]]
		D["pelvis"] = [[-0.1, 0.122, 0.082], [-0.06, 0.165, 0.102, 0.0, 0.006], [0.0, 0.174, 0.106, 0.0, 0.008], [0.06, 0.16, 0.096, 0.0, 0.006], [0.11, 0.114, 0.08, 0.0, 0.005]]
		D["torso"] = [[-0.03, 0.15, 0.094, 0.0, 0.005], [0.0, 0.124, 0.088, 0.0, 0.005], [0.06, 0.09, 0.076, 0.0, 0.004], [0.13, 0.099, 0.08, 0.0, 0.0],
			[0.2, 0.12, 0.09, 0.0, -0.003], [0.27, 0.127, 0.093, 0.0, -0.002], [0.33, 0.132, 0.09, 0.0, 0.0], [0.37, 0.122, 0.08, 0.0, 0.006],
			[0.395, 0.078, 0.06, 0.0, 0.01], [0.43, 0.05, 0.048, 0.0, 0.012]]
		# The bust (2026-10-13, the Developer: "larger ... flat as pancakes"): a natural adult curve
		# under the chest panel, look["bust"] 0..1 (bust_of: the default ~0.6, varied per pilot):
		# 0.045 m swell at 0, 0.09 m at 1.
		D["bust"] = [0.04 + 0.05 * bust, 0.24, 0.055, 0.08, 0.43, 0.6]
		D["rows"] = [-0.03, 0.06, 0.13, 0.18, 0.2, 0.22, 0.24, 0.26, 0.28, 0.305, 0.335, 0.37, 0.395, 0.43]
		D["rows_far"] = [-0.03, 0.06, 0.19, 0.245, 0.3, 0.43]
		D["dy"] = 0.0
		D["collar"] = [[0.36, 0.08, 0.072, 0.0, 0.01], [0.466, 0.062, 0.059, 0.0, 0.012]]
	return D


static func _build_parts(lk: Dictionary, R: Dictionary, q: int, out: Dictionary) -> Dictionary:
	var P := _palette(lk)
	var male: bool = R["male"]
	var hq := q == 1
	var I := Transform3D.IDENTITY
	var sg := 10 if hq else 5  # segments round a limb
	var sgt := 12 if hq else 6  # ... the pelvis and head
	var D := _body_dims(R, bust_of(lk))
	var res := {}
	_far = not hq
	var b: FB
	if _meshy_outfit(String(P["outfit"])):
		# The Meshy body is its own pieces (_meshy_parts); ours here: a heeled Meshy foot's
		# replacement (the flat fortified boot), and the head unless it's Meshy's own.
		if R.get("boot", "") == "procedural":
			for side: float in [-1.0, 1.0]:
				b = FB.new()
				_meshy_boot(b, P, R, D, side, hq)
				res["knee_l" if side < 0 else "knee_r"] = b
		if _meshy_head_on(lk):
			_far = false
			return res
		return _head_parts(lk, P, R, q, res, out)
	# --- the body (the same shape under either outfit)
	b = FB.new()
	tube(b, I, D["pelvis"], 10 if hq else 6, P["suit"], R_FABRIC, true, false)
	res["hips"] = b
	b = FB.new()
	var T := {"secs": D["torso"], "bust": D["bust"]}
	var rows: Array = D["rows"] if hq else D["rows_far"]
	var y0: float = rows[0]
	var y1: float = rows[rows.size() - 1]
	var vs := rows.map(func(y: float) -> float: return (y - y0) / (y1 - y0))
	# (the front finer than the back: the chest's curves read as curves, not facets)
	var ST := func(a: float, y: float) -> Vector3: return _torso_pt(T, a, y)
	patch(b, ST, [Vector2(-1.25, y0), Vector2(1.25, y0)], [Vector2(-1.25, y1), Vector2(1.25, y1)], (12 if male else 14) if hq else 5, 1, 0.0, P["suit"], R_FABRIC, false, vs)
	patch(b, ST, [Vector2(1.25, y0), Vector2(TAU - 1.25, y0)], [Vector2(1.25, y1), Vector2(TAU - 1.25, y1)], 5 if hq else 4, 1, 0.0, P["suit"], R_FABRIC, false, vs)
	res["torso"] = b
	for side: float in [-1.0, 1.0]:
		var sfx := "_l" if side < 0 else "_r"
		b = FB.new()
		tube(b, I, D["upper"], sg, P["suit"], R_FABRIC, false, true)
		res["arm" + sfx] = b
		b = FB.new()
		tube(b, I, D["fore"], sg, P["suit"], R_FABRIC, false, true)
		tube(b, I, D["glove"], 6 if hq else 5, P["glove"], R_WHITE, true, true)
		if hq:  # (a thumb: the glove reads as a hand, not a mitten)
			var kk: float = D["k"]
			tube(b, Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, -R["fore"] - 0.018 * kk, -0.034 * kk)), [[-0.05 * kk, 0.01 * kk, 0.011 * kk], [0.0, 0.014 * kk, 0.015 * kk]], 5, P["glove"], R_WHITE, true, false)
		res["elbow" + sfx] = b
		b = FB.new()
		tube(b, I, _mirror(D["thigh"], side), sg, P["suit"], R_FABRIC, false, true)
		res["leg" + sfx] = b
		b = FB.new()
		tube(b, I, D["shin"], sg, P["suit"], R_FABRIC, false, true)
		var boot: Array = D["boot"].duplicate(true)
		boot[0].append_array([0.0, 0.0, Color("#101014")] if (boot[0] as Array).size() == 3 else [Color("#101014")])  # (the sole)
		tube(b, I, boot, sg, P["boot"], R_PANEL, true, true)
		res["knee" + sfx] = b
	if P["outfit"] == "fortified":
		_fortified(res, P, R, D, T, hq)
	else:
		_harness(res, P, R, D, T, hq)
	return _head_parts(lk, P, R, q, res, out)


## The head (neck-base space): the neck, the skull, ears, face, hair (or a meme head), the ear units.
static func _head_parts(lk: Dictionary, P: Dictionary, R: Dictionary, q: int, res: Dictionary, out: Dictionary) -> Dictionary:
	var male: bool = R["male"]
	var hq := q == 1
	var I := Transform3D.IDENTITY
	var sg := 10 if hq else 5
	var sgt := 12 if hq else 6
	var b := FB.new()
	var skin: Color = P["skin"]
	var nr := 0.045 if male else 0.041
	tube(b, I, [[-0.01, nr, nr, 0.0, 0.01], [0.075, nr - 0.004, nr - 0.004, 0.0, 0.012]], sg, skin, R_WHITE)  # neck
	var hk := String(lk.get("head", "human"))
	if hk in MEME_HEADS:
		# A meme head (the lounge chibi's own): the suit stays, the head is theirs. No hair; the
		# fortified suit's ear units at its temples.
		_meme_head(b, hk, lk, P, q)
		res["head"] = b
		_far = false
		return res
	var ss := _skull_secs(male)
	tube(b, I, ss, sgt, skin, R_WHITE, true, true)
	# the ears (just under the hair's edge)
	for sx: float in ([-1.0, 1.0] if hq else []):
		ball(b, I, Vector3(sx * 0.083, 0.135, 0.012), Vector3(0.012, 0.024, 0.016), 5, 3, skin.darkened(0.04), R_WHITE)
	_face_decal(b, ss, q)
	res["head"] = b
	_far = false
	_hair(lk, P, q, res, out)
	if hq and P["outfit"] != "harness":
		_ear_units(res["head"], Vector3(-0.112, 0.128, -0.016), 1.0)
	return res


## The flat fortified boot (the procedural figure's: the sole level heel to toe, the toe cap and its
## light, the armoured sides) under a Meshy shin whose own foot was heeled (cut off at the top of
## its cuff by tools/blender/meshy_pilot.py): at the Meshy ankle, its cuff over the cut.
static func _meshy_boot(b: FB, P: Dictionary, R: Dictionary, D: Dictionary, s: float, hq: bool) -> void:
	var sh: float = R["shin"]
	var off: Vector3 = R.get("ankle_l" if s < 0 else "ankle_r", Vector3(0, -sh, 0))
	var xf := Transform3D(Basis.IDENTITY, Vector3(off.x, 0.0, off.z))
	var plate: Color = P["plate"]
	var boot: Array = D["boot"].duplicate(true)
	boot[0].append_array([0.0, 0.0, Color("#101014")] if (boot[0] as Array).size() == 3 else [Color("#101014")])  # (the sole)
	# (the cuff a touch fuller: over the Meshy shin's cut)
	var top: Array = boot[boot.size() - 1]
	boot[boot.size() - 1] = [top[0] + 0.02, float(top[1]) * 1.12, float(top[2]) * 1.12, 0.0, 0.002]
	tube(b, xf, boot, 10 if hq else 5, P["boot"], R_PANEL, true, true)
	if not hq:
		return
	var toe := xf * _fr(Vector3(0, 0.75, -1), Vector3(0, 1, 0.6), Vector3(0, -sh - 0.028, -0.15 * (1.0 if R["male"] else 0.93)))
	slab(b, toe, _sp([[-0.03, 0.03], [0.03, 0.03], [0.022, -0.036], [-0.022, -0.036]]), 0.012, plate, R_PANEL, 0.4, false)
	slab(b, _on(toe, 0.012, 0.0, -0.014, 0.004), _sp([[-0.01, 0.004], [0.01, 0.004], [0.01, -0.004], [-0.01, -0.004]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)
	for sx: float in [-1.0, 1.0]:  # (the boot's armoured sides, a light on the outer one)
		var ank := xf * _fr(Vector3(sx, 0.1, 0), Vector3.UP, Vector3(sx * 0.05, -sh - 0.005, -0.02))
		slab(b, ank, _sp([[-0.05, 0.035], [0.045, 0.04], [0.06, -0.03], [-0.05, -0.04]], -sx), 0.01, plate.darkened(0.05), R_PANEL, 0.4, false)
		if sx == s:
			slab(b, _on(ank, 0.01, 0.0, 0.0, 0.004), _sp([[-0.018, 0.004], [0.018, 0.004], [0.018, -0.004], [-0.018, -0.004]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)


## A section table with its centres' x mirrored to `side` (a thigh's outward swell).
static func _mirror(secs: Array, side: float) -> Array:
	var o := []
	for s: Array in secs:
		var c := s.duplicate()
		if c.size() > 3:
			c[3] = float(c[3]) * side
		o.append(c)
	return o


## Polyline helper: [[a, y], ...] -> [Vector2(a, y + dy)].
static func _pl(pts: Array, dy := 0.0, sa := 1.0) -> Array:
	var o := []
	for p: Array in pts:
		o.append(Vector2(float(p[0]) * sa, float(p[1]) + dy))
	return o


## Polygon helper: [[x, y], ...] scaled (sx, sy).
static func _sp(pts: Array, sx := 1.0, sy := 1.0) -> Array:
	var o := []
	for p: Array in pts:
		o.append(Vector2(float(p[0]) * sx, float(p[1]) * sy))
	return o


# --- surfaces and plates ---

## A section table's ellipse at height y, [rx, rz, cx, cz] (linear between sections, as tube()
## lofts them; clamped at the ends).
static func _sec_at(secs: Array, y: float) -> Array:
	var n := secs.size()
	var lo: Array = secs[0]
	var hi: Array = secs[n - 1]
	var t := 0.0
	if y > float(lo[0]):
		lo = secs[n - 1]
		for i in n - 1:
			if y <= float(secs[i + 1][0]):
				lo = secs[i]
				hi = secs[i + 1]
				t = (y - float(lo[0])) / maxf(float(hi[0]) - float(lo[0]), 1e-5)
				break
	var o := []
	for j in [1, 2, 3, 4]:
		var a: float = float(lo[j]) if lo.size() > j and not (lo[j] is Color) else 0.0
		var c: float = float(hi[j]) if hi.size() > j and not (hi[j] is Color) else 0.0
		o.append(lerpf(a, c, t))
	return o


## The point on a section table's surface at angle a round from the front (-Z; x = sin a), height y.
static func _ell_pt(secs: Array, a: float, y: float) -> Vector3:
	var e := _sec_at(secs, y)
	return Vector3(e[2] + e[0] * sin(a), y, e[3] - e[1] * cos(a))


## The torso's surface: its sections, with the bust (or the pectorals) swelling forward under
## the chest panel: T.bust = [depth, y, spread below, spread above, angle off the front, spread].
static func _torso_pt(T: Dictionary, a: float, y: float) -> Vector3:
	var p := _ell_pt(T["secs"], a, y)
	# (2026-10-13, the Developer: not pointed): each side a broad, soft dome, (1 - r^2)^1.5 over an
	# ellipse in (angle, height) -- round at the front (no apex), meeting the ribs and the sides
	# with no crease (zero slope at its edge); the long gentle slope from the upper chest, the
	# fuller, shorter curve underneath; the two blended by a soft max (T.p: 3 for the body, a
	# slight cleavage between them; the chest panel lower, draping across).
	var bu: Array = T["bust"]
	var aw := wrapf(a, -PI, PI)
	var dy := y - float(bu[1])
	var ry: float = bu[2] if dy < 0.0 else bu[3]
	var pw: float = T.get("p", 3.0)
	var sum := 0.0
	var dir := Vector3.ZERO
	if T.get("bridge", false):
		# (the chest plate: one shield over both, no valley: level between the two fullest points)
		var da := maxf(absf(aw) - float(bu[4]), 0.0) / float(bu[5])
		var r2 := da * da + (dy / ry) * (dy / ry)
		if r2 < 1.0:
			var f := pow(1.0 - r2, 1.5 if dy > 0.0 else 1.0)
			p += Vector3(signf(aw) * 0.22 * clampf(absf(aw) / float(bu[4]), 0.0, 1.0), -0.06, -1.0).normalized() * float(bu[0]) * f
		return p
	for s: float in [-1.0, 1.0]:
		var da := (aw - s * float(bu[4])) / float(bu[5])
		var r2 := da * da + (dy / ry) * (dy / ry)
		if r2 < 1.0:
			var f := pow(1.0 - r2, 1.5 if dy > 0.0 else 1.0)  # (below the fullest point: rounder)
			sum += pow(f, pw)
			dir += Vector3(s * 0.22, -0.06, -1.0) * f
	if sum > 1e-6:
		p += dir.normalized() * float(bu[0]) * minf(pow(sum, 1.0 / pw), 1.0)
	return p


static func _surf_n(S: Callable, a: float, y: float, ctr := Vector3.INF) -> Vector3:
	var e := 0.003
	var da: Vector3 = S.call(a + e, y) - S.call(a - e, y)
	var dv: Vector3 = S.call(a, y + e) - S.call(a, y - e)
	var nn := da.cross(dv)
	var rad := Vector3(sin(a), 0.0, -cos(a))
	if ctr != Vector3.INF:
		rad = (S.call(a, y) as Vector3) - ctr  # (a transformed surface: outward from its centre)
	if nn.length_squared() < 1e-14:
		return rad
	nn = nn.normalized()
	return -nn if nn.dot(rad) < 0.0 else nn


## A polyline [Vector2(a, y)...] resampled to n + 1 points, evenly along it (a counted as ~0.12 m).
static func _resample(poly: Array, n: int) -> Array:
	var L := [0.0]
	for i in range(1, poly.size()):
		var d: Vector2 = (poly[i] as Vector2) - (poly[i - 1] as Vector2)
		L.append(float(L[i - 1]) + Vector2(d.x * 0.12, d.y).length())
	var tot: float = L[L.size() - 1]
	var o := []
	var k := 0
	for i in n + 1:
		var s := tot * float(i) / n
		while k < poly.size() - 2 and float(L[k + 1]) < s:
			k += 1
		var t := clampf((s - float(L[k])) / maxf(float(L[k + 1]) - float(L[k]), 1e-6), 0.0, 1.0)
		o.append((poly[k] as Vector2).lerp(poly[k + 1], t))
	return o


## A patch of the surface S(a, y) (a: angle round from the front; y: up the part) between the
## polylines `bot` and `top` (Vector2(a, y) each, resampled to nu + 1 points), nv rows (or the
## row fractions vs), `push` out along the surface's normal: a plate that follows the body (the
## chest panel over the bust, the yoke, a thigh's plate). flip: its inside (a collar's lining).
## push_top: the push at the top edge (a plate flaring toward its bottom: gauntlets, shin guards);
## ctr: for a surface not round the part's axis (a pauldron's shoulder ball), its centre.
## flat: each quad its own flat facet (the concept's crisp, faceted chest plate).
static func patch(b: FB, S: Callable, bot: Array, top: Array, nu: int, nv: int, push: float, col: Color, reg: Rect2, flip := false, vs: Array = [], push_top := INF, ctr := Vector3.INF, flat := false) -> void:
	if push_top == INF:
		push_top = push
	var B := _resample(bot, nu)
	var Tp := _resample(top, nu)
	var rows := vs.duplicate()
	if rows.is_empty():
		for j in nv + 1:
			rows.append(float(j) / nv)
	var ids := []
	for i in nu + 1:
		var colm := []
		for j in rows.size():
			var v: float = rows[j]
			var qa: Vector2 = (B[i] as Vector2).lerp(Tp[i], v)
			var nn := _surf_n(S, qa.x, qa.y, ctr)
			if flip:
				nn = -nn
			var p: Vector3 = S.call(qa.x, qa.y)
			colm.append(b.add(p + nn * lerpf(push, push_top, v), nn, col, _rp(reg, float(i) / nu, 1.0 - v)))
		ids.append(colm)
	for i in nu:
		for j in rows.size() - 1:
			var a0: int = ids[i][j]
			var a1: int = ids[i + 1][j]
			var b1: int = ids[i + 1][j + 1]
			var b0: int = ids[i][j + 1]
			var out := b.n[a0] + b.n[a1] + b.n[b0] + b.n[b1]
			if flat:
				var fn := (b.v[b1] - b.v[a0]).cross(b.v[a1] - b.v[b0])
				if fn.dot(out) < 0.0:
					fn = -fn
				var q := []
				for id: int in [a0, a1, b1, b0]:
					q.append(b.add(b.v[id], fn, b.c[id], b.uv[id] * Vector2(ATLAS)))
				b.quad(q[0], q[1], q[2], q[3], fn)
			else:
				b.quad(a0, a1, b1, b0, out)


## A plate's edge: a strip along `poly` (Vector2(a, y), resampled to n + 1 points) from `push_out`
## in to `push_in` off the surface, lit as a bevel (its normal half out of the surface, half off
## the edge: `dir` -1 for a bottom edge, +1 a top one); a shade lighter (the concept's highlighted
## bevels) or the pilot's stripe.
static func edge(b: FB, S: Callable, poly: Array, n: int, push_out: float, push_in: float, col: Color, dir := -1.0, ctr := Vector3.INF) -> void:
	var P := _resample(poly, n)
	var prev := []
	for i in n + 1:
		var q: Vector2 = P[i]
		var nn := _surf_n(S, q.x, q.y, ctr)
		var dv: Vector3 = ((S.call(q.x, q.y + 0.003) as Vector3) - (S.call(q.x, q.y - 0.003) as Vector3)).normalized()
		var en := (nn * 0.6 + dv * dir).normalized()
		var p: Vector3 = S.call(q.x, q.y)
		var o := b.add(p + nn * push_out, en, col, _rp(R_WHITE, 0.5, 0.2))
		var ii := b.add(p + nn * push_in + dv * dir * 0.002, en, col, _rp(R_WHITE, 0.5, 0.8))
		if i > 0:
			b.quad(prev[0], o, ii, prev[1], en)
		prev = [o, ii]

## A frame for a plate facing `nrm` (its face toward local -Z), local +y as near `up` as it goes.
static func _fr(nrm: Vector3, up: Vector3, at: Vector3) -> Transform3D:
	var z := -nrm.normalized()
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x, y, z), at)


## A frame on a slab's face (xf, th thick) at (x, y) on it, for a piece t thick lying on it.
static func _on(xf: Transform3D, th: float, x: float, y: float, t: float) -> Transform3D:
	return xf * Transform3D(Basis(), Vector3(x, y, -(th + t) * 0.5 - 0.0008))


## An angular armour plate: the convex polygon `poly` (Vector2, local x and y) extruded th thick,
## its face toward local -Z, the normals softened toward the rim (a bevel's read), the edges a
## shade darker. back = false leaves off its back face (the far LOD, plates against the body).
static func slab(b: FB, xf: Transform3D, poly: Array, th: float, col: Color, reg := R_PANEL, soft := 0.45, back := true) -> void:
	var n := poly.size()
	var c := Vector2.ZERO
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector2 in poly:
		c += p
		lo = lo.min(p)
		hi = hi.max(p)
	c /= n
	var ext := (hi - lo).max(Vector2(1e-4, 1e-4))
	for fz: float in ([-1.0, 1.0] if back else [-1.0]):
		var fn := Vector3(0, 0, fz)
		var z := fz * th * 0.5
		var ctr := b.add(xf * Vector3(c.x, c.y, z), xf.basis * fn, col, _rp(reg, (c.x - lo.x) / ext.x, 1.0 - (c.y - lo.y) / ext.y))
		var ids := []
		for p: Vector2 in poly:
			var d := (p - c) / (ext * 0.5)
			ids.append(b.add(xf * Vector3(p.x, p.y, z), xf.basis * (fn + Vector3(d.x, d.y, 0.0) * soft), col, _rp(reg, (p.x - lo.x) / ext.x, 1.0 - (p.y - lo.y) / ext.y)))
		for i in n:
			b.tri(ctr, ids[i], ids[(i + 1) % n], xf.basis * fn)
	if _far:
		return  # (the far LOD: the face alone)
	var dk := col.darkened(0.18)
	for i in n:
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n]
		var e := p1 - p0
		var on := Vector2(e.y, -e.x).normalized()
		if on.dot((p0 + p1) * 0.5 - c) < 0.0:
			on = -on
		var nn := xf.basis * Vector3(on.x, on.y, 0.0)
		var a0 := b.add(xf * Vector3(p0.x, p0.y, -th * 0.5), nn, dk, _rp(reg, 0.03, 0.03))
		var a1 := b.add(xf * Vector3(p1.x, p1.y, -th * 0.5), nn, dk, _rp(reg, 0.97, 0.03))
		var a2 := b.add(xf * Vector3(p1.x, p1.y, th * 0.5), nn, dk, _rp(reg, 0.97, 0.06))
		var a3 := b.add(xf * Vector3(p0.x, p0.y, th * 0.5), nn, dk, _rp(reg, 0.03, 0.06))
		b.quad(a0, a1, a2, a3, nn)


# --- the fortified suit (docs/art/pilots/fortified_suit_concept.png) ---

static func _fortified(res: Dictionary, P: Dictionary, R: Dictionary, D: Dictionary, T: Dictionary, hq: bool) -> void:
	var male: bool = R["male"]
	var plate: Color = P["plate"]
	var dk: Color = P["plate_dk"]
	var bev: Color = plate.lightened(0.32)  # (the plates' lit bevels: the concept's highlighted edges)
	var dy: float = D["dy"]
	var S := func(a: float, y: float) -> Vector3: return _torso_pt(T, a, y)
	var TD := T.duplicate()
	TD["bridge"] = true  # (the chest plate: one shield across both)
	var SD := func(a: float, y: float) -> Vector3: return _torso_pt(TD, a, y)
	# --- torso: the glossy chest plate set in its charcoal yoke and frame, its thick lower edge;
	# the segmented abdomen and flank panels, grey seams; the back plate and unit; the high collar
	var b: FB = res["torso"]
	var pbot := [[-0.86, 0.3], [-0.7, 0.214], [-0.4, 0.176], [-0.1, 0.19], [0.0, 0.203], [0.1, 0.19], [0.4, 0.176], [0.7, 0.214], [0.86, 0.3]]
	if male:  # (a broader shield, a shallow point at the sternum)
		pbot = [[-0.8, 0.3], [-0.6, 0.238], [-0.32, 0.212], [-0.11, 0.204], [0.0, 0.195], [0.11, 0.204], [0.32, 0.212], [0.6, 0.238], [0.8, 0.3]]
	var ptop := [[-0.86, 0.3], [-0.8, 0.33], [-0.64, 0.345], [-0.3, 0.336], [0.0, 0.326], [0.3, 0.336], [0.64, 0.345], [0.8, 0.33], [0.86, 0.3]]
	if male:
		ptop = [[-0.8, 0.3], [-0.77, 0.338], [-0.6, 0.362], [-0.25, 0.355], [0.0, 0.348], [0.25, 0.355], [0.6, 0.362], [0.77, 0.338], [0.8, 0.3]]
	patch(b, SD, _pl(pbot, dy), _pl(ptop, dy), (6 if male else 10) if hq else 4, (3 if male else 6) if hq else 2, 0.016 if male else 0.021, FS_PANEL, R_GLOSS, false, [], INF, Vector3.INF, hq)
	if hq:
		edge(b, SD, _pl(pbot, dy), 12, 0.016 if male else 0.021, 0.002, FS_PANEL.darkened(0.45))  # (the plate's thick lower edge)
		# the frame round the plate: a raised charcoal border under its lower edge
		var fb := []
		for p: Array in pbot:
			fb.append([float(p[0]) * 1.1, float(p[1]) - 0.02])
		patch(b, S, _pl(fb, dy), _pl(pbot, dy), 12, 1, 0.009, plate, R_PANEL)
		edge(b, S, _pl(fb, dy), 12, 0.009, 0.001, bev)
	var ybot := [[-1.7, 0.16], [-1.26, 0.2], [-1.08, 0.3], [-0.6, 0.336], [0.0, 0.34], [0.6, 0.336], [1.08, 0.3], [1.26, 0.2], [1.7, 0.16]]
	patch(b, S, _pl(ybot, dy), _pl([[-1.7, 0.352], [-1.0, 0.383], [0.0, 0.392], [1.0, 0.383], [1.7, 0.352]], dy),
		10 if hq else 6, 2 if hq else 1, 0.008, plate, R_PANEL)
	patch(b, S, _pl([[PI - 1.2, 0.13], [PI, 0.09], [PI + 1.2, 0.13]], dy), _pl([[PI - 1.7, 0.352], [PI, 0.392], [PI + 1.7, 0.352]], dy),
		6 if hq else 4, 2 if hq else 1, 0.007, plate, R_PANEL)
	if hq:
		for s: float in [-1.0, 1.0]:
			# the flank panels: from under the arm down to the hip, a lit front edge
			var fbot := _pl([[0.62, -0.02], [1.75, 0.02]], 0.0, s)
			var fside := _pl([[0.62, -0.02], [0.92, 0.2]], 0.0, s)
			patch(b, S, fbot, _pl([[0.92, 0.2], [1.8, 0.19]], 0.0, s), 3, 3, 0.007, plate.darkened(0.08), R_PANEL)
			edge(b, S, fside, 3, 0.007, 0.001, bev, 1.0)
			patch(b, S, _pl([[0.05, -0.03], [0.11, -0.03]], 0.0, s), _pl([[0.62, 0.18], [0.7, 0.18]], 0.0, s), 1, 3, 0.004, FS_LINE, R_WHITE)  # seams
		# the segmented abdomen: three low plates down the middle, each with a lit top edge
		for k in 3:
			var y0 := 0.0 + k * 0.056
			var w := 0.16 + k * 0.05
			patch(b, S, _pl([[-w, y0], [0.0, y0 - 0.008], [w, y0]]), _pl([[-w - 0.02, y0 + 0.04], [0.0, y0 + 0.036], [w + 0.02, y0 + 0.04]]), 4, 1, 0.005, dk.lightened(0.04), R_PANEL)
			edge(b, S, _pl([[-w - 0.02, y0 + 0.04], [0.0, y0 + 0.036], [w + 0.02, y0 + 0.04]]), 4, 0.005, 0.0, FS_LINE, 1.0)
	var bz := _torso_pt(T, PI, 0.27 + dy).z
	var bu := _fr(Vector3.BACK, Vector3.UP, Vector3(0, 0.26 + dy, bz + 0.03))
	slab(b, bu, _sp([[-0.07, 0.085], [0.07, 0.085], [0.08, 0.05], [0.07, -0.08], [-0.07, -0.08], [-0.08, 0.05]], 1.12 if male else 1.0), 0.04, dk, R_PANEL, 0.45, hq)
	if hq:
		for sx: float in [-1.0, 1.0]:
			slab(b, _on(bu, 0.04, sx * 0.045, -0.005, 0.004), _sp([[-0.006, 0.045], [0.006, 0.045], [0.006, -0.045], [-0.006, -0.045]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)
	var cs: Array = D["collar"]
	var cy0: float = cs[0][0]
	var cy1: float = cs[1][0]
	var SC := func(a: float, y: float) -> Vector3: return _ell_pt(cs, a, y)
	var ctop := _pl([[-PI, cy1], [-1.5, cy1 - 0.005], [-0.7, cy1 - 0.03], [0.0, cy1 - 0.042], [0.7, cy1 - 0.03], [1.5, cy1 - 0.005], [PI, cy1]])
	patch(b, SC, [Vector2(-PI, cy0), Vector2(PI, cy0)], ctop, 10 if hq else 8, 1, 0.0, dk, R_PANEL, false, [], INF, Vector3.INF, hq)
	if hq:
		patch(b, SC, [Vector2(-PI, cy0 + 0.04), Vector2(PI, cy0 + 0.04)], ctop, 10, 1, 0.006, dk, R_PANEL, true)  # (its lining)
		edge(b, SC, ctop, 12, 0.0, -0.006, bev, 1.0)  # (the collar's lit rim)
	var gy := cy0 + 0.045
	var gem := _fr(Vector3(0, 0.15, -1), Vector3.UP, _ell_pt(cs, 0.0, gy) + Vector3(0, 0, -0.003))
	slab(b, gem, _sp([[0.0, 0.024], [0.011, 0.008], [0.011, -0.014], [0.0, -0.024], [-0.011, -0.014], [-0.011, 0.008]], 0.75, 0.8), 0.008, FS_LIGHT, R_LIGHT, 0.2, false)
	if hq:
		for sx: float in [-1.0, 1.0]:  # the collar's front plates either side of the gem
			slab(b, _fr(Vector3(sx * 0.45, 0.1, -1), Vector3.UP, _ell_pt(cs, sx * 0.42, gy + 0.004) + Vector3(0, 0, -0.004)),
				_sp([[-0.022, 0.026], [0.022, 0.02], [0.022, -0.026], [-0.022, -0.03]], sx), 0.008, dk, R_PANEL, 0.4, false)
	# --- pelvis: hip plates with lit lower edges (no groin plate: the suit's black, as the concept)
	b = res["hips"]
	var pv: Array = D["pelvis"]
	var SP := func(a: float, y: float) -> Vector3: return _ell_pt(pv, a, y)
	for s: float in [-1.0, 1.0]:
		var hb := _pl([[1.15, -0.03], [1.7, -0.085], [2.15, -0.12]], 0.0, s)
		patch(b, SP, hb, _pl([[1.3, 0.11], [2.0, 0.075]], 0.0, s), 3 if hq else 2, 2 if hq else 1, 0.008, plate, R_PANEL, false, [], 0.006)
		if hq:
			edge(b, SP, hb, 4, 0.008, 0.0, bev)
	# --- arms: the pauldrons, upper-arm plates, the gauntlets
	var k2: float = D["k"]
	var pk := 1.0 if male else 0.9
	var up: float = R["upper"]
	var fo: float = R["fore"]
	var usec: Array = D["upper"]
	var fsec: Array = D["fore"]
	var SU := func(a: float, y: float) -> Vector3: return _ell_pt(usec, a, y)
	var SF := func(a: float, y: float) -> Vector3: return _ell_pt(fsec, a, y)
	for s: float in [-1.0, 1.0]:
		b = res["arm_l" if s < 0 else "arm_r"]
		# The pauldron (the concept, GPT round 1: "low, broad, outward-pointing shoulder caps with a
		# thin layered plate underneath ... two simple overlapping wedges"): two angular prisms, their
		# outline the concept's front view (from the collar out and down to a point past the arm),
		# carried front to back over the shoulder; sharp edges, lit bevels; the lower one rimmed in
		# the pilot's stripe, a light at the front.
		var cap := []
		for p: Array in [[-0.022, 0.034], [0.05, 0.054], [0.08, 0.018], [0.078, -0.034], [0.058, -0.008], [0.0, 0.02]]:
			cap.append(Vector2(s * float(p[0]), float(p[1])) * pk)
		var low := []
		for p: Array in [[0.044, -0.012], [0.066, -0.036], [0.065, -0.072], [0.053, -0.078], [0.042, -0.042]]:
			low.append(Vector2(s * float(p[0]), float(p[1])) * pk)
		var cx := _fr(Vector3(0, 0, -1), Vector3.UP, Vector3(0, 0, -0.004))
		slab(b, cx * Transform3D(Basis(Vector3.UP, s * -0.12), Vector3.ZERO), cap, 0.11 * pk, plate, R_PANEL, 0.08)
		slab(b, cx * Transform3D(Basis(Vector3.UP, s * -0.08), Vector3(0, 0, 0.004)), low, 0.09 * pk, plate.darkened(0.1), R_PANEL, 0.2, hq)
		if hq:
			var lx := cx * Transform3D(Basis(Vector3.UP, s * -0.08), Vector3(0, 0, 0.004))
			slab(b, _on(lx, 0.09 * pk, s * 0.061 * pk, -0.068 * pk, 0.004), _sp([[-0.012, 0.004], [0.012, 0.004], [0.012, -0.004], [-0.012, -0.004]], pk), 0.004, P["stripe"], R_WHITE, 0.0, false)
			var fx := cx * Transform3D(Basis(Vector3.UP, s * -0.12), Vector3.ZERO)
			slab(b, _on(fx, 0.11 * pk, s * 0.045 * pk, 0.02 * pk, 0.004), _sp([[-0.016, 0.004], [0.016, 0.004], [0.016, -0.004], [-0.016, -0.004]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)
		if hq:
			# the upper-arm plate: on the outer front, under the pauldron
			var ua := s * (PI * 0.5 - 0.35)
			var ub := _pl([[ua - 0.75, -up * 0.82], [ua, -up * 0.86], [ua + 0.75, -up * 0.82]])
			patch(b, SU, ub, _pl([[ua - 0.8, -up * 0.36], [ua + 0.8, -up * 0.36]]), 5, 2, 0.007, plate, R_PANEL)
			edge(b, SU, ub, 5, 0.007, 0.0, bev)
		b = res["elbow_l" if s < 0 else "elbow_r"]
		# the gauntlet: a big curved guard round the forearm's outer front, flaring toward the
		# wrist, its lit edge there, a long blue strip down it
		var ac := s * (PI * 0.5 - 0.75)
		var gb := _pl([[ac - s * 0.95, -fo * 0.8], [ac, -fo * 0.87], [ac + s * 0.95, -fo * 0.95]])
		patch(b, SF, gb, _pl([[ac - s * 1.2, -0.03], [ac - s * 0.4, -0.012], [ac + s * 0.4, -0.012], [ac + s * 1.2, -0.03]]),
			6 if hq else 2, 4 if hq else 1, 0.008, plate, R_PANEL, false, [], 0.016)
		if hq:
			edge(b, SF, gb, 6, 0.008, 0.0, bev)
			_surf_slab(b, SF, ac + s * 0.2, -fo * 0.62, 0.016, _sp([[-0.01, 0.03], [0.01, 0.03], [0.0, -0.036]]), FS_LIGHT, R_LIGHT)
			tube(b, Transform3D.IDENTITY, [[-fo + 0.004, 0.033 * k2, 0.035 * k2], [-fo + 0.03, 0.035 * k2, 0.037 * k2]], 10, dk, R_PANEL, false, true)  # the cuff
			slab(b, _fr(Vector3(s, 0, 0), Vector3.UP, Vector3(s * 0.034 * k2, -fo - 0.045 * k2, -0.004)), _sp([[-0.026, 0.022], [0.026, 0.022], [0.022, -0.024], [-0.022, -0.024]], k2, k2), 0.009, plate, R_PANEL, 0.4, false)
	# --- legs: thigh plates (outer and front), big knee caps, shin guards flaring into the
	# boots, toe caps, blue lights
	var th: float = R["thigh"]
	var sh: float = R["shin"]
	var ssec: Array = D["shin"]
	var SS := func(a: float, y: float) -> Vector3: return _ell_pt(ssec, a, y)
	for s: float in [-1.0, 1.0]:
		b = res["leg_l" if s < 0 else "leg_r"]
		var tsec := _mirror(D["thigh"], s)
		var ST := func(a: float, y: float) -> Vector3: return _ell_pt(tsec, a, y)
		var ob := _pl([[1.15, -th * 0.86], [2.0, -th * 0.8]], 0.0, s)
		patch(b, ST, ob, _pl([[1.05, -0.09], [2.05, -0.05]], 0.0, s), 3 if hq else 1, 3 if hq else 1, 0.008, plate, R_PANEL)
		if hq:
			edge(b, ST, ob, 3, 0.008, 0.0, bev)
			var fb2 := _pl([[-0.62, -th * 0.72], [0.0, -th * 0.78], [0.55, -th * 0.72]])
			patch(b, ST, fb2, _pl([[-0.55, -th * 0.3], [0.5, -th * 0.3]]), 4, 2, 0.007, plate.darkened(0.06), R_PANEL)
			edge(b, ST, fb2, 4, 0.007, 0.0, bev)
			patch(b, ST, _pl([[-0.55, -th + 0.005], [0.0, -th - 0.005], [0.55, -th + 0.005]]), _pl([[-0.6, -th * 0.84], [0.6, -th * 0.84]]), 4, 1, 0.008, dk, R_PANEL)
		b = res["knee_l" if s < 0 else "knee_r"]
		var kb := _pl([[-0.58, -0.04], [0.0, -0.07], [0.58, -0.04]])
		patch(b, SS, kb, _pl([[-0.6, 0.03], [-0.3, 0.05], [0.0, 0.056], [0.3, 0.05], [0.6, 0.03]]), 5 if hq else 2, 3 if hq else 1, 0.014, plate.lightened(0.1), R_PANEL)
		if hq:
			edge(b, SS, kb, 6, 0.015, 0.0, bev)
		var gc := s * 1.05  # (the outer calf: the concept's long blade down the outside)
		var gb2 := _pl([[gc - 0.3, -sh * 0.88], [gc + s * 0.1, -sh * 0.94], [gc + 0.3, -sh * 0.88]])
		patch(b, SS, gb2, _pl([[gc - 0.6, -0.1], [gc + s * 0.15, -0.07], [gc + 0.6, -0.1]]), 5 if hq else 2, 4 if hq else 1, 0.012, plate, R_PANEL, false, [], 0.016)
		if hq:
			edge(b, SS, gb2, 5, 0.018, 0.0, bev)
			_surf_slab(b, SS, gc + s * 0.2, -sh * 0.55, 0.016, _sp([[-0.004, 0.055], [0.004, 0.055], [0.004, -0.055], [-0.004, -0.055]]), FS_LIGHT, R_LIGHT)
			var toe := _fr(Vector3(0, 0.75, -1), Vector3(0, 1, 0.6), Vector3(0, -sh - 0.028, -0.15 * (1.0 if male else 0.93)))
			slab(b, toe, _sp([[-0.03, 0.03], [0.03, 0.03], [0.022, -0.036], [-0.022, -0.036]]), 0.012, plate, R_PANEL, 0.4, false)
			slab(b, _on(toe, 0.012, 0.0, -0.014, 0.004), _sp([[-0.01, 0.004], [0.01, 0.004], [0.01, -0.004], [-0.01, -0.004]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)
			for sx: float in [-1.0, 1.0]:  # the boots' armoured sides, a light on the outer one
				var ank := _fr(Vector3(sx, 0.1, 0), Vector3.UP, Vector3(sx * 0.05, -sh - 0.005, -0.02))
				slab(b, ank, _sp([[-0.05, 0.035], [0.045, 0.04], [0.06, -0.03], [-0.05, -0.04]], -sx), 0.01, plate.darkened(0.05), R_PANEL, 0.4, false)
				if sx == s:
					slab(b, _on(ank, 0.01, 0.0, 0.0, 0.004), _sp([[-0.018, 0.004], [0.018, 0.004], [0.018, -0.004], [-0.018, -0.004]]), 0.004, FS_LIGHT, R_LIGHT, 0.0, false)


## A light (or any small flat piece) lying on the surface S at (a, y), `push` off it.
static func _surf_slab(b: FB, S: Callable, a: float, y: float, push: float, poly: Array, col: Color, reg: Rect2, ctr := Vector3.INF) -> void:
	var p: Vector3 = S.call(a, y)
	var n := _surf_n(S, a, y, ctr)
	slab(b, _fr(n, Vector3.UP, p + n * push), poly, 0.004, col, reg, 0.0, false)

## The fortified suit's head units: angular charcoal pieces at the ears, slanting down toward the
## cheek, a blue light in each (they replace the old headband). at: the left one (x < 0).
static func _ear_units(b: FB, at: Vector3, sc: float) -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * absf(at.x), at.y, at.z)
		var xf := _fr(Vector3(s, 0.0, -0.22), Vector3(0, 1, 0.3), c)
		# (polygons in (forward, up): local x = -s * forward)
		var poly := []
		for p: Array in [[-0.024, 0.03], [0.006, 0.037], [0.031, -0.01], [0.024, -0.044], [-0.012, -0.032]]:
			poly.append(Vector2(-s * float(p[0]), float(p[1])) * sc)
		slab(b, xf, poly, 0.02 * sc, FS_PLATE_DK, R_PANEL, 0.4)
		var lt := []
		for p: Array in [[0.004, 0.014], [0.021, -0.012], [0.015, -0.028], [-0.002, -0.002]]:
			lt.append(Vector2(-s * float(p[0]), float(p[1])) * sc)
		slab(b, _on(xf, 0.02 * sc, 0.0, 0.0, 0.004), lt, 0.004, FS_LIGHT, R_LIGHT, 0.0, false)


# --- the generic/standby flight harness (the old outfit, on the new bodies; no headband) ---

static func _harness(res: Dictionary, P: Dictionary, R: Dictionary, D: Dictionary, T: Dictionary, hq: bool) -> void:
	var male: bool = R["male"]
	var plate: Color = P["plate"]
	var acc: Color = P["accent"]
	var dy: float = D["dy"]
	var I := Transform3D.IDENTITY
	var sg := 8 if hq else 5
	var S := func(a: float, y: float) -> Vector3: return _torso_pt(T, a, y)
	# --- pelvis: the belt and buckle, hip plates
	var b: FB = res["hips"]
	var pv: Array = D["pelvis"]
	var e0 := _sec_at(pv, 0.06)
	var e1 := _sec_at(pv, 0.1)
	tube(b, I, [[0.06, e0[0] + 0.008, e0[1] + 0.008, 0.0, e0[3], P["web"]], [0.1, e1[0] + 0.008, e1[1] + 0.008, 0.0, e1[3], P["web"]]], 12 if hq else 6, P["web"], R_WHITE)
	var hw: float = _sec_at(pv, 0.0)[0]
	if hq:
		box(b, Transform3D(Basis(), Vector3(0, 0.082, _ell_pt(pv, 0.0, 0.082).z - 0.012)), Vector3(0.05, 0.035, 0.012), P["metal"])  # buckle
		for sx: float in [-1.0, 1.0]:
			box(b, Transform3D(Basis(Vector3.FORWARD, sx * 0.12), Vector3(sx * (hw + 0.006), 0.0, 0.0)), Vector3(0.016, 0.12, 0.13), plate)
	# --- torso: the armoured vest (the pilot's colour across its top), collar, back unit, webbing
	b = res["torso"]
	var vy0 := 0.15 + dy
	if hq:
		patch(b, S, [Vector2(-PI, vy0), Vector2(PI, vy0)], [Vector2(-PI, 0.345 + dy), Vector2(PI, 0.345 + dy)], 14, 3, 0.014, plate, R_PANEL)
	var cs: Array = D["collar"]
	var cy0: float = cs[0][0]
	tube(b, I, [[cy0, float(cs[0][1]) + 0.01, float(cs[0][2]), 0.0, 0.006, plate], [cy0 + 0.055, float(cs[0][1]) - 0.004, float(cs[0][2]) - 0.006, 0.0, 0.01, plate],
		[cy0 + 0.075, float(cs[0][1]) - 0.009, float(cs[0][2]) - 0.008, 0.0, 0.012, acc]], sg + 4 if hq else 6, plate, R_PANEL, false, true)
	var bz := _torso_pt(T, PI, 0.24 + dy).z
	box(b, Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0, 0.24 + dy, bz + 0.03)), Vector3(0.19 if male else 0.17, 0.18, 0.05), plate.darkened(0.15))
	if hq:
		box(b, Transform3D(Basis(), Vector3(0, 0.3 + dy, bz + 0.06)), Vector3(0.12, 0.03, 0.02), acc)
		for sx: float in [-1.0, 1.0]:
			box(b, Transform3D(Basis(Vector3.FORWARD, sx * 0.12), Vector3(sx * 0.045, 0.08, _torso_pt(T, 0.0, 0.08).z - 0.004)), Vector3(0.024, 0.15, 0.01), P["web"], R_WHITE, 0.1)
		box(b, Transform3D(Basis(), Vector3(0, 0.3 + dy, _torso_pt(T, 0.0, 0.3 + dy).z - 0.02)), Vector3(0.05, 0.03, 0.012), P["metal"])
	# --- arms: the shoulder domes in the pilot's colour, forearm guards
	var k: float = D["k"]
	var fo: float = R["fore"]
	for side: float in [-1.0, 1.0]:
		b = res["arm_l" if side < 0 else "arm_r"]
		tube(b, Transform3D(Basis(Vector3.FORWARD, side * 0.25), Vector3(side * 0.012, 0.0, 0.0)),
			[[-0.1, 0.06 * k, 0.064 * k, 0.0, 0.0, plate], [-0.02, 0.071 * k, 0.073 * k, 0.0, 0.0, plate], [0.035, 0.062 * k, 0.066 * k, 0.0, 0.0, acc], [0.06, 0.032 * k, 0.037 * k, 0.0, 0.0, acc]],
			sg, plate, R_PANEL, false, true)
		if hq:
			b = res["elbow_l" if side < 0 else "elbow_r"]
			tube(b, I, [[-fo + 0.04, 0.04 * k, 0.042 * k], [-0.05, 0.047 * k, 0.049 * k]], sg, plate, R_PANEL, true, true)
	# --- legs: thigh plates, knee pads, shin plates
	var th: float = R["thigh"]
	var sh: float = R["shin"]
	var lk: float = D["lk"]
	for side: float in [-1.0, 1.0]:
		if hq:
			b = res["leg_l" if side < 0 else "leg_r"]
			box(b, Transform3D(Basis(Vector3.FORWARD, side * -0.04), Vector3(side * 0.079, -th * 0.45, 0.0)), Vector3(0.014, th * 0.5, 0.09), plate)
		b = res["knee_l" if side < 0 else "knee_r"]
		box(b, Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0, -0.01, -0.054 * lk)), Vector3(0.09, 0.09, 0.04), plate)
		if hq:
			box(b, Transform3D(Basis(Vector3.RIGHT, 0.05), Vector3(0, -sh * 0.45, -0.054 * lk)), Vector3(0.075, sh * 0.5, 0.02), plate.darkened(0.08))


## The painted face: a grid lying 3 mm off the skull's front, the face region of the atlas.
static func _face_decal(b: FB, ss: Array, q: int) -> void:
	var nx := 6 if q == 1 else 2
	var ny := 6 if q == 1 else 2
	var ids := []
	for j in ny + 1:
		var row := []
		var y := lerpf(FY1, FY0, float(j) / ny)
		for i in nx + 1:
			var x := lerpf(-FW, FW, float(i) / nx)
			var p := _skull_front(ss, x, y)
			var nn := _skull_normal(ss, x, y)
			p += nn * 0.003
			row.append(b.add(p, nn, Color.WHITE, _rp(R_FACE_UV, float(i) / nx, float(j) / ny)))
		ids.append(row)
	for j in ny:
		for i in nx:
			b.quad(ids[j][i], ids[j][i + 1], ids[j + 1][i + 1], ids[j + 1][i], Vector3(0, 0, -1))


# --- meme heads ---

## The lounge chibi's meme heads (Chibi.HEADS but "human"): the figure keeps the fortified suit
## and wears the head: a pilot in a suit with a frog's head, in the grimmest scene there is.
## Vertex colours on the atlas' plain white, ~700-1,300 tris near; the far LOD keeps the shell
## and the eyes. Head space as the human head's (the neck's base at y 0, the face toward -Z).
const MEME_HEADS := ["frog", "apu", "peepo", "wojak", "doomer", "doge", "chad"]


## Froge "Ace" Ribbit's head (the frog meme head, 2026-10-20): Meshy's model of the Ace portrait, cut off at
## the collar and cleaned in Blender (tools/blender/ace_meshy_head.py: the face as Meshy made it, a 512 bake)
## -> assets/pilots/ace_head_meshy.glb (head, head_far; its own textured material). In head space, on the
## head pivot as the Meshy heads are (out["mnear"]["head"] + out["mmat_head"]).
const ACE_MESHY := "res://assets/pilots/ace_head_meshy.glb"
static var _ace_m := {}


static func _ace_meshy(out: Dictionary) -> void:
	if _ace_m.is_empty():
		var root := (load(ACE_MESHY) as PackedScene).instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			_ace_m["far" if String(mi.name).ends_with("_far") else "near"] = m
			_ace_m["mat"] = m.surface_get_material(0)
		root.free()
	out["mmat_head"] = _ace_m["mat"]
	out["mnear"]["head"] = _ace_m["near"]
	out["mfar"]["head"] = _ace_m["far"]
	out["tris"] += _tri_n(_ace_m["near"])
	out["far_tris"] += _tri_n(_ace_m["far"])


## MOTHBALLED 2026-10-20 (the Developer kept the old procedural frog head in 3D): unused. Froge "Ace" Ribbit's head: assets/pilots/ace_head.glb from tools/blender/ace_head.py
## (Strike of docs/art/frog_squad_ref.webp), one mesh per colour region in head space; appended to the
## figure's head builder with each region's colour, so it stays one mesh with the rest of the head.
const ACE_HEAD := "res://assets/pilots/ace_head.glb"
const ACE_COLS := {"throat": Color("#c8cf7e"), "white": Color("#eef0e8"), "iris": Color("#808c34"),
	"pupil": Color("#121212"), "mouth": Color("#1e2014"), "nostril": Color("#2a3c1a")}
static var _ace_meshes := {}


static func _ace_head(b: FB, skin: Color, hq: bool) -> void:
	if _ace_meshes.is_empty():
		var root := (load(ACE_HEAD) as PackedScene).instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			_ace_meshes[String(mi.name)] = [(mi as MeshInstance3D).mesh, _xf_to_root(mi, root)]
		root.free()
	var t := _rp(R_WHITE, 0.5, 0.5)
	for key: String in _ace_meshes:
		if key.ends_with("_far") == hq:
			continue
		var region := key.trim_suffix("_far")
		var col: Color = skin if region == "skin" else (skin.darkened(0.14) if region == "lid" else ACE_COLS.get(region, skin))
		var mesh: Mesh = _ace_meshes[key][0]
		var xf: Transform3D = _ace_meshes[key][1]
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var base := b.v.size()
			for i in vs.size():
				b.add(xf * vs[i], xf.basis * ns[i], col, t)
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in ix:
				b.idx.append(base + i)


static func _xf_to_root(n: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


static func _meme_head(b: FB, hk: String, lk: Dictionary, P: Dictionary, q: int) -> void:
	var hq := q == 1
	var sgt := 12 if hq else 6
	var sb := 8 if hq else 5  # segments round a ball feature
	var rb := 5 if hq else 3  # ... and its rows
	var W := R_WHITE
	var I := Transform3D.IDENTITY
	var skin: Color = P["skin"]
	var white := Color("#eef0e8")
	var black := Color("#151515")
	var line := Color("#2a2622")
	var pod := Vector3(-0.13, 0.14, 0.01)  # the sensor pod (the head unit's, at the left temple)
	match hk:
		"frog":  # Froge "Ace" Ribbit (Pepe benched 2026-10-20): Meshy's head, its own textured mesh (_ace_meshy); only the ear units here
			pod = Vector3(-0.138, 0.072, 0.0)
		"apu":  # Apu: rounder and younger, big sparkly eyes under heavy sad lids, a small brown mouth
			var ss := [[0.02, 0.045, 0.045, 0.0, 0.0], [0.045, 0.095, 0.09, 0.0, -0.01], [0.09, 0.118, 0.11, 0.0, -0.015], [0.14, 0.12, 0.112, 0.0, -0.012],
				[0.185, 0.108, 0.1, 0.0, -0.005], [0.22, 0.078, 0.072, 0.0, 0.005], [0.242, 0.035, 0.032, 0.0, 0.008], [0.25, 0.008, 0.008, 0.0, 0.008]]
			tube(b, I, ss, sgt, skin, W, true, true)
			for sx: float in [-1.0, 1.0]:
				ball(b, I, Vector3(sx * 0.055, 0.19, -0.06), Vector3(0.054, 0.052, 0.05), sb, rb, skin, W)
				ball(b, I, Vector3(sx * 0.056, 0.19, -0.08), Vector3(0.046, 0.04, 0.034), sb, rb, white, W)
				ball(b, I, Vector3(sx * 0.056, 0.186, -0.104), Vector3(0.029, 0.029, 0.01), sb, rb, black, W)
				if hq:
					ball(b, I, Vector3(sx * 0.056 - 0.011, 0.197, -0.115), Vector3(0.008, 0.008, 0.004), 5, 3, Color.WHITE, W)  # sparkles
					ball(b, I, Vector3(sx * 0.056 + 0.01, 0.176, -0.114), Vector3(0.005, 0.005, 0.003), 5, 3, Color.WHITE, W)
					ball(b, Transform3D(Basis(Vector3.BACK, -sx * 0.25), Vector3(sx * 0.056, 0.219, -0.077)), Vector3.ZERO, Vector3(0.05, 0.02, 0.036), sb, rb, skin.darkened(0.14), W)  # heavy sad lid
			ball(b, I, Vector3(0.0, 0.1, -0.126), Vector3(0.026, 0.012, 0.01), sb, rb, Chibi.APU_LIP, W)
			if hq:
				ball(b, I, Vector3(0.0, 0.099, -0.134), Vector3(0.014, 0.005, 0.004), 6, 3, Color("#2a1410"), W)
			pod = Vector3(-0.122, 0.13, 0.0)
		"peepo":  # Peepo: small and cute, big white bulb eyes, a tiny red cap
			var hat := _c(lk.get("hair"), Color("#c8322e"))
			var ss := [[0.02, 0.045, 0.045, 0.0, 0.0], [0.045, 0.09, 0.085, 0.0, -0.01], [0.085, 0.11, 0.1, 0.0, -0.015], [0.13, 0.112, 0.1, 0.0, -0.012],
				[0.17, 0.1, 0.09, 0.0, -0.005], [0.2, 0.075, 0.068, 0.0, 0.004], [0.218, 0.03, 0.03, 0.0, 0.008]]
			tube(b, I, ss, sgt, skin, W, true, true)
			for sx: float in [-1.0, 1.0]:
				ball(b, I, Vector3(sx * 0.048, 0.162, -0.095), Vector3(0.045, 0.036, 0.03), sb, rb, white, W)
				ball(b, I, Vector3(sx * 0.052, 0.157, -0.119), Vector3(0.022, 0.026, 0.008), sb, rb, black, W)
				if hq:
					ball(b, I, Vector3(sx * 0.052 - 0.009, 0.168, -0.126), Vector3(0.007, 0.008, 0.003), 5, 3, Color.WHITE, W)
			ball(b, I, Vector3(0.0, 0.085, -0.116), Vector3(0.03, 0.006, 0.007), 6, 3, Color("#a83a3a"), W)
			# the cap, its peak over the eyes
			tube(b, I, [[0.188, 0.102, 0.092, 0.0, 0.0], [0.212, 0.098, 0.088, 0.0, 0.002], [0.24, 0.07, 0.064, 0.0, 0.004], [0.254, 0.02, 0.02, 0.0, 0.005]], sgt, hat, W, true, true)
			ball(b, I, Vector3(0.0, 0.2, -0.09), Vector3(0.072, 0.008, 0.052), sb, rb, hat.darkened(0.15), W)
			pod = Vector3(-0.114, 0.12, 0.005)
		"doge":  # a shiba: fox-red fur, cream muzzle, cheeks and throat, pointed ears, small sly eyes
			var fur := skin
			var cream := Color("#f4e6c8")
			var ss := [[0.02, 0.05, 0.05, 0.0, 0.0, cream], [0.045, 0.085, 0.085, 0.0, -0.005, cream], [0.09, 0.1, 0.1, 0.0, -0.005, fur], [0.14, 0.104, 0.102, 0.0, 0.0, fur],
				[0.19, 0.095, 0.094, 0.0, 0.005, fur], [0.225, 0.07, 0.07, 0.0, 0.008, fur], [0.248, 0.03, 0.03, 0.0, 0.01, fur], [0.255, 0.005, 0.005, 0.0, 0.01, fur]]
			tube(b, I, ss, sgt, fur, W, true, true)
			ball(b, I, Vector3(0.0, 0.095, -0.112), Vector3(0.05, 0.042, 0.058), sb, rb, cream, W)  # the muzzle
			ball(b, I, Vector3(0.0, 0.122, -0.098), Vector3(0.034, 0.028, 0.062), sb, rb, fur, W)  # the bridge
			ball(b, I, Vector3(0.0, 0.12, -0.166), Vector3(0.018, 0.013, 0.013), 6, 3, black, W)  # the nose
			if hq:
				ball(b, I, Vector3(0.0, 0.074, -0.163), Vector3(0.028, 0.003, 0.006), 6, 3, Color("#3a2a22"), W)  # the mouth
			for sx: float in [-1.0, 1.0]:
				if hq:
					ball(b, I, Vector3(sx * 0.064, 0.085, -0.068), Vector3(0.045, 0.04, 0.045), sb, rb, cream, W)  # cheeks
				_feat(b, ss, sx * 0.045, 0.158, Vector3(0.016, 0.011, 0.006), Color("#1a1410"), -0.002, sx * 0.3, sb, rb)  # sly eyes
				if hq:
					_feat(b, ss, sx * 0.04, 0.186, Vector3(0.012, 0.008, 0.005), cream, -0.001, 0.0, 6, 3)  # brow dots
				var ex := Transform3D(Basis.from_euler(Vector3(0.15, 0.0, -sx * 0.35)), Vector3(sx * 0.058, 0.212, 0.012))
				tube(b, ex, [[0.0, 0.036, 0.016], [0.035, 0.022, 0.012], [0.078, 0.002, 0.002]], 4, fur, W, true, false)  # ears
				if hq:
					tube(b, ex * Transform3D(Basis(), Vector3(0, 0.006, -0.011)), [[0.0, 0.022, 0.006], [0.055, 0.002, 0.002]], 4, Color("#c0805a"), W, true, false)
			pod = Vector3(-0.106, 0.14, 0.01)
		"wojak", "doomer":  # Wojak: a pale bald head, sad brows, slit eyes; the Doomer in his black beanie
			var ss := _skull_secs(true)
			for s in ss:
				s[1] = float(s[1]) * 1.05
				s[2] = float(s[2]) * 1.05
			tube(b, I, ss, sgt, skin, W, true, true)
			for sx: float in [-1.0, 1.0]:
				if hq:
					ball(b, I, Vector3(sx * 0.088, 0.135, 0.012), Vector3(0.013, 0.026, 0.017), 5, 3, skin.darkened(0.06), W)  # ears
				_feat(b, ss, sx * 0.034, 0.126, Vector3(0.017, 0.0035, 0.003), line, 0.0, 0.0, 6, 3)  # slit eyes
				if hq:
					_feat(b, ss, sx * 0.037, 0.146, Vector3(0.019, 0.003, 0.003), line, 0.0, -sx * 0.32, 6, 3)  # sad brows
					if hk == "doomer":
						_feat(b, ss, sx * 0.034, 0.114, Vector3(0.016, 0.006, 0.002), Color("#6a5a70"), 0.0, 0.0, 6, 3)  # eye bags
			_feat(b, ss, 0.0, 0.1, Vector3(0.011, 0.022, 0.015), skin.darkened(0.08), -0.004, 0.0, 6, 3)  # the nose
			_feat(b, ss, 0.0, 0.068, Vector3(0.022, 0.003, 0.003), line, 0.0, 0.0, 6, 3)  # the mouth
			if hk == "doomer":
				var bn := _c(lk.get("hair"), Color("#18181c")).darkened(0.35)
				var rim := bn.lightened(0.08)
				tube(b, I, [[0.155, 0.098, 0.114, 0.0, 0.007, rim], [0.18, 0.098, 0.114, 0.0, 0.008, rim], [0.183, 0.093, 0.109, 0.0, 0.008, bn],
					[0.22, 0.086, 0.1, 0.0, 0.009, bn], [0.252, 0.068, 0.08, 0.0, 0.01, bn], [0.275, 0.042, 0.05, 0.0, 0.01, bn], [0.289, 0.008, 0.01, 0.0, 0.01, bn]], sgt, bn, W, true, true)
				if hq:  # the cigarette
					var m := _skull_front(ss, 0.018, 0.066)
					box(b, Transform3D(Basis(Vector3.UP, 0.25), m + Vector3(0.006, 0.0, -0.022)), Vector3(0.006, 0.006, 0.045), Color("#f0ece4"), W, 0.0)
					box(b, Transform3D(Basis(Vector3.UP, 0.25), m + Vector3(0.0, 0.0, -0.047)), Vector3(0.0065, 0.0065, 0.008), Color("#ff6a1a"), W, 0.0)
			pod = Vector3(-0.1, 0.13, 0.01)
		"chad":  # Chad: the square jaw, stubble, a strong nose, slicked-back blond hair
			var hair := _c(lk.get("hair"), Color("#e0c070"))
			var stub := skin.darkened(0.22)
			var ss := [[0.02, 0.07, 0.06, 0.0, -0.03, stub], [0.045, 0.086, 0.085, 0.0, -0.02, stub], [0.08, 0.092, 0.1, 0.0, -0.008, skin], [0.12, 0.092, 0.104, 0.0, 0.0, skin],
				[0.17, 0.088, 0.104, 0.0, 0.005, skin], [0.21, 0.08, 0.096, 0.0, 0.008, skin], [0.24, 0.064, 0.08, 0.0, 0.01, skin], [0.262, 0.04, 0.05, 0.0, 0.01, skin], [0.272, 0.012, 0.015, 0.0, 0.01, skin]]
			tube(b, I, ss, 8 if hq else 6, skin, W, true, true)  # (8 round: a squarer head)
			box(b, Transform3D(Basis(), Vector3(0.0, 0.03, -0.088)), Vector3(0.07, 0.04, 0.03), stub, W, 0.3)  # the chin
			for sx: float in [-1.0, 1.0]:
				if hq:
					ball(b, I, Vector3(sx * 0.094, 0.135, 0.012), Vector3(0.013, 0.025, 0.017), 5, 3, skin.darkened(0.05), W)
				_feat(b, ss, sx * 0.034, 0.128, Vector3(0.018, 0.0045, 0.003), line, 0.0, 0.0, 6, 3)
				if hq:
					_feat(b, ss, sx * 0.036, 0.148, Vector3(0.022, 0.006, 0.004), hair.darkened(0.35), 0.0, sx * 0.08, 6, 3)  # flat brows
			_feat(b, ss, 0.0, 0.106, Vector3(0.012, 0.026, 0.02), skin.darkened(0.06), -0.006, 0.0, 6, 3)  # the nose
			_feat(b, ss, 0.0, 0.07, Vector3(0.026, 0.003, 0.003), line, 0.0, 0.0, 6, 3)
			tube(b, I, [[0.168, 0.095, 0.112, 0.0, 0.014], [0.22, 0.091, 0.108, 0.0, 0.014], [0.262, 0.072, 0.092, 0.0, 0.016], [0.29, 0.042, 0.062, 0.0, 0.02], [0.3, 0.01, 0.015, 0.0, 0.02]],
				sgt, hair, W, true, true)
			ball(b, I, Vector3(0.0, 0.262, -0.055), Vector3(0.07, 0.03, 0.05), sb, rb, hair, W)  # the quiff
			pod = Vector3(-0.102, 0.135, 0.01)
	if hq and P["outfit"] == "fortified":  # the suit's head units at its temples (as the human head's ears)
		_ear_units(b, pod + Vector3(0.006, 0.0, -0.01), 1.15)


## A small ball feature (an eye, a brow, a nose) lying on a head's surface `secs` at (x, y):
## r.z along the surface normal, `push` out along it, turned `rot` about it.
static func _feat(b: FB, secs: Array, x: float, y: float, r: Vector3, col: Color, push := 0.0, rot := 0.0, segs := 6, rows := 3) -> void:
	var n := _skull_normal(secs, x, y)
	var p := _skull_front(secs, x, y) + n * (push + r.z * 0.4)
	var zb := -n
	var xb := n.cross(Vector3.UP).normalized()
	var yb := zb.cross(xb)
	ball(b, Transform3D(Basis(xb, yb, zb) * Basis(Vector3.BACK, rot), p), Vector3.ZERO, r, segs, rows, col, R_WHITE)


## Points across the front of a head's surface `secs` at height y, from -half to +half in x,
## `push` out from it (less at the ends, which sink into the surface).
static func _front_arc(secs: Array, y: float, half: float, n: int, push: float) -> Array:
	var pts := []
	for i in n:
		var f := float(i) / maxf(n - 1, 1) * 2.0 - 1.0
		var x := f * half
		pts.append(_skull_front(secs, x, y) + _skull_normal(secs, x, y) * push * (1.0 - 0.7 * f * f))
	return pts


## A roll (lips): an elliptical tube along `pts`, rw deep and rh tall, thinner at the ends.
static func _roll(b: FB, pts: Array, rw: float, rh: float, col: Color, segs: int) -> void:
	var np := pts.size()
	var rings := []
	for k in np:
		var p: Vector3 = pts[k]
		var d: Vector3 = ((pts[mini(k + 1, np - 1)] as Vector3) - (pts[maxi(k - 1, 0)] as Vector3)).normalized()
		var out := d.cross(Vector3.UP).normalized()
		var up := out.cross(d).normalized()
		var s := 0.35 + 0.65 * sin(PI * float(k) / maxf(np - 1, 1))
		var ring := []
		for j in segs + 1:
			var a := TAU * j / segs
			var off := up * cos(a) * rh * s + out * sin(a) * rw * s
			ring.append(b.add(p + off, off, col, _rp(R_WHITE, 0.5, 0.5)))
		rings.append(ring)
	for k in np - 1:
		for j in segs:
			var a0: int = rings[k][j]
			var a1: int = rings[k][j + 1]
			var b1: int = rings[k + 1][j + 1]
			var b0: int = rings[k + 1][j]
			b.quad(a0, a1, b1, b0, b.n[a0] + b.n[a1] + b.n[b0] + b.n[b1])


# --- hair ---

## The haircut as layered clumps over a cap. Ponytails and twin tails go on their own pivots
## (they swing): out["tail_a_at"] / ["tail_b_at"].
static func _hair(lk: Dictionary, P: Dictionary, q: int, res: Dictionary, out: Dictionary) -> void:
	var kind := hair_kind(lk)
	var hb: FB = res["head"]
	var hair: Color = P["hair"]
	var lum := hair.get_luminance()
	var dk := hair.darkened(0.28)
	var lt := hair.lightened(0.18 if lum < 0.5 else 0.06)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_key(lk))
	var hq := q == 1
	# the cap: a grid down to the hairline
	var cols := 16 if hq else 8
	var rows := 5 if hq else 2
	var cap_grow := 0.021 if kind == "buzz" else 0.012
	var ids := []
	for i in cols + 1:
		var th := TAU * float(i) / cols
		var hl := _hairline(th, kind)
		var col := []
		for j in rows + 1:
			var ph := 0.02 + (hl - 0.02) * float(j) / rows
			var p := _cap_pt(th, ph, cap_grow)
			col.append(hb.add(p, p - HC, dk.lerp(hair, 0.35 if kind != "buzz" else 0.8), _rp(R_HAIR, float(i) / cols, float(j) / rows)))
		ids.append(col)
	for i in cols:
		for j in rows:
			var a: int = ids[i][j]
			hb.quad(a, ids[i + 1][j], ids[i + 1][j + 1], ids[i][j + 1], hb.v[a] - HC)
	if kind == "buzz":
		return
	var oc := HC
	var cfg := {
		"short": {"fringe": 0.168, "back": 0.075, "side": 0.115, "lock": 0.1, "spikes": 0, "ahoge": true, "wig": 0.0},
		"neat": {"fringe": 0.172, "back": 0.08, "side": 0.12, "lock": 0.11, "spikes": 0, "ahoge": false, "wig": 0.0, "sweep": 0.35},
		"spiky": {"fringe": 0.175, "back": 0.09, "side": 0.12, "lock": 0.115, "spikes": 14, "ahoge": false, "wig": 0.0},
		"shaggy": {"fringe": 0.158, "back": 0.035, "side": 0.075, "lock": 0.065, "spikes": 6, "ahoge": false, "wig": 0.006},
		"fluffy": {"fringe": 0.162, "back": 0.06, "side": 0.1, "lock": 0.09, "spikes": 0, "ahoge": true, "wig": 0.004, "flip": true},
		"long": {"fringe": 0.162, "back": -0.33, "side": -0.2, "lock": -0.12, "spikes": 0, "ahoge": false, "wig": 0.0},
		"long_m": {"fringe": 0.162, "back": 0.0, "side": 0.03, "lock": 0.02, "spikes": 0, "ahoge": false, "wig": 0.0},  # (a man's 'long': to the jaw and nape)
		"wavy": {"fringe": 0.16, "back": -0.34, "side": -0.22, "lock": -0.14, "spikes": 0, "ahoge": false, "wig": 0.009},
		"bun": {"fringe": 0.162, "back": -0.3, "side": -0.18, "lock": -0.12, "spikes": 0, "ahoge": false, "wig": 0.0, "bun": true},
		"bob": {"fringe": 0.163, "back": 0.03, "side": 0.035, "lock": 0.035, "spikes": 0, "ahoge": true, "wig": 0.0},
		"hime": {"fringe": 0.163, "back": 0.03, "side": 0.04, "lock": 0.015, "spikes": 0, "ahoge": false, "wig": 0.0, "blunt": true},
		"ponytail": {"fringe": 0.163, "back": 0.11, "side": 0.12, "lock": 0.07, "spikes": 0, "ahoge": false, "wig": 0.0, "tail": 1},
		"twin": {"fringe": 0.163, "back": 0.09, "side": 0.11, "lock": 0.09, "spikes": 0, "ahoge": true, "wig": 0.0, "tail": 2},
	}
	var male := String(lk.get("body", "female")) == "male"
	if kind == "long" and male:
		kind = "long_m"
	var C: Dictionary = cfg.get(kind, cfg["short"])
	_hug_y = 0.075 if kind in ["bob", "hime", "long_m"] else HC.y - 0.01
	var is_long := float(C["back"]) < 0.0
	var wig: float = C["wig"]
	_taper = 0.3 if kind in ["bob", "hime", "long_m"] else (0.5 if kind in ["long", "wavy", "bun"] else 0.85)
	var sweep: float = C.get("sweep", 0.0)
	# fringe: strands from the front of the crown, over the forehead to the brows
	var nf := 10 if hq else 3
	var tp := _taper
	_taper = 0.4 if C.get("blunt", false) else 0.65
	for i in nf:
		var f := (float(i) / (nf - 1)) * 2.0 - 1.0
		var th := f * 1.05 + sweep * 0.3
		var root := _cap_pt(th, 0.35 + 0.08 * absf(f), 0.012)
		var tgt := _cap_pt(th + sweep * 0.5, 1.2, 0.02)
		var stop: float = C["fringe"] + (0.0 if C.get("blunt", false) else rng.randf_range(-0.014, 0.014) + (0.006 if i % 2 == 0 else -0.004) + absf(f) * 0.012)
		var pts := _drape(root, tgt - root, 0.2, 4 if hq else 2, 0.25, 0.017, stop, wig * 0.5, rng.randf() * 6.0)
		clump(hb, pts, 0.034 if hq else 0.06, 0.01, hair, lt, oc)
	_taper = tp
	# side locks framing the face
	for sx: float in [-1.0, 1.0]:
		var nl := 2 if hq else (1 if is_long else 0)
		for k in nl:
			var th := sx * (1.2 + 0.25 * k)
			var root := _cap_pt(th, 0.55, 0.012)
			var lock_stop: float = C["lock"] - 0.02 * k
			var pts := _drape(root, Vector3(sx * 0.2, -1.0, -0.15), 0.5 if is_long else 0.2, (6 if is_long else 4) if hq else 2, 0.4, 0.016, lock_stop, wig, rng.randf() * 6.0)
			clump(hb, pts, 0.03 if hq else 0.05, 0.011, hair, lt, oc)
	# the layers round the sides and back
	var nb := 11 if hq else 5
	var layers := 2 if hq else 1
	for L in layers:
		for i in nb:
			var th := lerpf(1.45, TAU - 1.45, (float(i) + 0.5 * L) / (nb - 1 + 0.5 * L))
			var side := absf(sin(th))
			var stop: float = lerpf(float(C["back"]), float(C["side"]), side) + rng.randf_range(-0.012, 0.012)
			if is_long:
				stop = lerpf(float(C["back"]), float(C["side"]), side * side) + rng.randf_range(-0.03, 0.02)
			var root := _cap_pt(th, 0.45 + 0.35 * L, 0.012)
			var dir := (_cap_pt(th, 1.6, 0.012) - root)
			var length := 0.18 + maxf(0.0, 0.1 - stop) * 1.3
			var pts := _drape(root, dir, length, (5 if is_long else 4) if hq else 2, 0.3 if not is_long else 0.45, 0.016 + 0.006 * L, stop, wig, rng.randf() * 6.0, kind != "shaggy")
			if C.get("flip", false) and pts.size() > 2:
				var last: Vector3 = pts[pts.size() - 1]
				pts[pts.size() - 1] = last + Vector3(last.x - HC.x, 0.0, last.z - HC.z).normalized() * 0.012 + Vector3(0, 0.01, 0)  # (the ends flick out)
			clump(hb, pts, (0.05 if is_long else 0.044) if hq else 0.075, 0.012, dk.lerp(hair, 0.6 + 0.4 * L), lt if L == 1 else hair, oc)
	# spikes (short spiky / shaggy cuts): out and up from the crown
	var n_spikes: int = int(C["spikes"]) if hq else int(C["spikes"]) / 3
	for i in n_spikes:
		var th := rng.randf_range(-PI, PI)
		var ph := rng.randf_range(0.25, 0.95)
		var root := _cap_pt(th, ph, 0.01)
		var o := (root - HC).normalized()
		var dir := (o + Vector3(0, 0.6, 0) + _cap_pt(th, ph + 0.5, 0.0) - root).normalized()
		var pts := [root, root + dir * 0.03, root + dir * 0.055 + Vector3(0, -0.005, 0), root + dir * rng.randf_range(0.08, 0.115) + Vector3(0, -0.012, 0)]
		clump(hb, pts, 0.03, 0.013, hair, lt, oc)
	# the ahoge: one strand up off the crown
	if C["ahoge"] and hq:
		var r0 := _cap_pt(0.3, 0.12, 0.008)
		clump(hb, [r0, r0 + Vector3(0.004, 0.035, -0.01), r0 + Vector3(0.012, 0.06, -0.03), r0 + Vector3(0.02, 0.065, -0.055)], 0.012, 0.005, hair, lt, oc)
	# a bun at the crown (Morishita)
	if C.get("bun", false):
		var bc := HC + Vector3(0, 0.115, 0.07)
		ball(hb, I3(), bc, Vector3(0.05, 0.045, 0.05), 10 if hq else 6, 5 if hq else 3, hair, R_HAIR)
		tube(hb, I3(), [[bc.y - 0.05, 0.035, 0.035, bc.x, bc.z - 0.01], [bc.y - 0.035, 0.038, 0.038, bc.x, bc.z - 0.01]], 8, P["accent"], R_WHITE)
	# tails: their own pivots
	var nt := int(C.get("tail", 0))
	for k in nt:
		var sx := 0.0 if nt == 1 else (-1.0 if k == 0 else 1.0)
		var at := HC + (Vector3(0, 0.07, 0.115) if nt == 1 else Vector3(sx * 0.095, 0.06, 0.04))
		out["tail_a_at" if k == 0 else "tail_b_at"] = at
		var tb := FB.new()
		tube(tb, I3(), [[-0.015, 0.022, 0.022], [0.015, 0.024, 0.024]], 8 if hq else 5, P["accent"], R_WHITE, true, true)  # the tie
		var tlen := (0.42 if not male else 0.3) if nt == 1 else 0.36
		var n := 4 if hq else 1
		for i in n:
			var a := TAU * i / n
			var off := Vector3(cos(a), 0, sin(a)) * 0.012
			var d0 := (Vector3(0, -0.1, 1.0) if nt == 1 else Vector3(sx * 0.8, -0.2, 0.2)).normalized()
			var pts := [off]
			var p := off
			var d := d0
			var steps := 5 if hq else 2
			for s in steps:
				d = (d + Vector3(0, -0.5, 0)).normalized()
				p += d * (tlen / steps) + Vector3(cos(a), 0, sin(a)) * 0.004 * (1.0 - float(s) / steps)
				if nt == 1:
					p.z = maxf(p.z, 0.02 + (-p.y) * 0.05)  # (clear of the back of the head)
				pts.append(p)
			clump(tb, pts, 0.03 if hq else 0.05, 0.016, hair, lt, Vector3(0, -tlen * 0.3, -0.03))
		res["tail_a" if k == 0 else "tail_b"] = tb
	_taper = 0.85
	_hug_y = HC.y - 0.01


static func I3() -> Transform3D:
	return Transform3D.IDENTITY


# --- the atlas ---

static var _base_img: Image  # the atlas's shared regions (fabric, panel, hair), painted once
static var _emit_tex: ImageTexture  # the emission mask (white at R_LIGHT), shared
static var _mask_tex: ImageTexture  # rim (R), rim tint (G), roughness (B), shared


static func _paint_mask() -> ImageTexture:
	var img := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGB8)
	img.fill(Color(0.0, 0.0, 1.0))  # (the face, hair, plain white: no rim, fully rough)
	img.fill_rect(Rect2i(158, 0, 34, 64), Color(0.3, 0.3, 0.92))  # the suit's fabric: matte, a faint rim
	img.fill_rect(Rect2i(192, 0, 64, 64), Color(0.6, 0.35, 0.66))  # the plates: satin, not metallic
	img.fill_rect(Rect2i(146, 30, 14, 34), Color(0.9, 0.5, 0.34))  # the chest plate: glossy
	img.fill_rect(Rect2i(130, 31, 16, 16), Color(0.0, 0.0, 0.5))  # the lights
	return ImageTexture.create_from_image(img)
static var build_ms := 0.0  # the last look's build time (tools/preview_pilot3d.gd prints it)


static func _paint_atlas(lk: Dictionary, male: bool) -> ImageTexture:
	if _base_img == null:
		_base_img = _paint_base()
	var img: Image = _base_img.duplicate()
	if not String(lk.get("head", "human")) in MEME_HEADS:  # (a meme head is modelled, not painted)
		_paint_face(img, lk, male)
	return ImageTexture.create_from_image(img)


static func _paint_base() -> Image:
	var img := Image.create(ATLAS.x, ATLAS.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# fabric: fine ribs and seams
	for y in range(0, 64):
		for x in range(160, 192):
			var g := 0.93 + rng.randf_range(-0.025, 0.025)
			if (x - 160) % 15 == 0:
				g = 0.76
			elif (x - 160) % 15 == 1:
				g = 1.0
			if y % 31 == 0:
				g = 0.8
			img.set_pixel(x, y, Color(g, g, g))
	# armour panel: bevelled edges, a lit top-left lip, two rivets
	for y in range(0, 64):
		for x in range(192, 256):
			var u := x - 192
			var g := 0.9
			if u <= 2 or y <= 2:
				g = 1.0
			elif u >= 61 or y >= 61:
				g = 0.55
			elif u <= 4 or y <= 4 or u >= 59 or y >= 59:
				g = 0.78
			g += rng.randf_range(-0.015, 0.015)
			img.set_pixel(x, y, Color(g, g, g))
	for rv in [Vector2i(200, 8), Vector2i(247, 8), Vector2i(200, 55), Vector2i(247, 55)]:
		img.fill_rect(Rect2i(rv, Vector2i(2, 2)), Color(0.6, 0.6, 0.62))
	# the chest panel's gloss: a ramp, darker toward the bottom, a bright band across the top
	for y in range(30, 64):
		var v := clampf((y + 0.5 - R_GLOSS.position.y) / R_GLOSS.size.y, 0.0, 1.0)
		var g := 0.78 - 0.22 * v + 0.42 * exp(-pow((v - 0.2) / 0.09, 2.0)) + 0.12 * exp(-pow((v - 0.62) / 0.05, 2.0))
		for x in range(146, 160):
			img.set_pixel(x, y, Color(minf(g, 1.0), minf(g, 1.0), minf(g * 1.02, 1.0)))
	# hair streaks: per-column tone, an anime shine band a third of the way down
	var tone := []
	for x in 128:
		tone.append(rng.randf_range(0.72, 1.0))
	for x in 128:
		var a: float = tone[x]
		var bb: float = tone[(x + 1) % 128]
		var cc: float = tone[(x + 127) % 128]
		var t := (a * 2.0 + bb + cc) * 0.25
		for y in 64:
			var v := float(y) / 63.0
			var g := t * (0.86 + 0.14 * v)
			var band := exp(-pow((v - 0.3) / 0.06, 2.0)) * (0.5 + 0.5 * sin(x * 0.7))
			g = clampf(g + band * 0.35, 0.0, 1.0)
			img.set_pixel(128 + x, 64 + y, Color(g, g, g))
	return img


## Head space (x, y in m) -> face-region pixel.
static func _fpx(x: float, y: float) -> Vector2:
	return R_FACE_UV.position + Vector2((x + FW) / (2.0 * FW) * R_FACE_UV.size.x, (FY1 - y) / (FY1 - FY0) * R_FACE_UV.size.y)


static func _ell(img: Image, c: Vector2, r: Vector2, col: Color, clip := Rect2()) -> void:
	for y in range(int(c.y - r.y) - 1, int(c.y + r.y) + 2):
		for x in range(int(c.x - r.x) - 1, int(c.x + r.x) + 2):
			if x < 0 or y < 0 or x >= 128 or y >= 128:
				continue
			var d := Vector2((x + 0.5 - c.x) / r.x, (y + 0.5 - c.y) / r.y)
			if d.length_squared() <= 1.0 and (clip.size == Vector2.ZERO or clip.has_point(Vector2(x, y))):
				img.set_pixel(x, y, col)


static func _paint_face(img: Image, lk: Dictionary, male: bool) -> void:
	var P := _palette(lk)
	var skin: Color = P["skin"]
	var iris: Color = P["eyes"]
	var hair: Color = P["hair"]
	var line := Color("#1a1420")
	var ss := _skull_secs(male)
	# the face: skin where the skull faces forward, transparent beyond (the decal's edge)
	img.fill_rect(Rect2i(0, 0, 128, 128), Color(skin, 0.0))
	for py in range(3, 125):
		var y := lerpf(FY1, FY0, (py + 0.5 - R_FACE_UV.position.y) / R_FACE_UV.size.y)
		if y <= float(ss[0][0]) + 0.006:
			continue
		var half := 0.0
		for i in ss.size() - 1:
			if y <= float(ss[i + 1][0]):
				var t := (y - float(ss[i][0])) / (float(ss[i + 1][0]) - float(ss[i][0]))
				half = lerpf(ss[i][1], ss[i + 1][1], t)
				break
		# the row's span where |x| < half * 0.95
		var x0 := maxi(3, ceili(R_FACE_UV.position.x + (-half * 0.95 + FW) / (2.0 * FW) * R_FACE_UV.size.x - 0.5))
		var x1 := mini(125, floori(R_FACE_UV.position.x + (half * 0.95 + FW) / (2.0 * FW) * R_FACE_UV.size.x - 0.5) + 1)
		var col := skin
		if y < 0.05:  # soft shading under the chin
			col = col.darkened(0.08 * (0.05 - y) / 0.02)
		if x1 > x0:
			img.fill_rect(Rect2i(x0, py, x1 - x0, 1), Color(col, 1.0))
	# The eyes (2026-10-13, the Developer: "match the faces closer to the portrait anime style, no
	# dopey eyes"; assets/portraits/, the concept's head close-ups): narrow almond eyes, the outer
	# corner a touch higher, a heavy straight upper lid with a thick lash line and an outer flick,
	# the iris cut by both lids (never a full round eye), a small highlight; low straight brows
	# angled down toward the nose; a small nose and mouth.
	var ey := 0.122
	var ex := 0.037 if not male else 0.038
	var s := R_FACE_UV.size.x / (2.0 * FW)  # px per m
	var ew := (0.021 if not male else 0.0195) * s  # half width (px)
	var eh := (0.0108 if not male else 0.0094) * s  # half height (px)
	var tilt := 0.12  # the centreline's rise toward the outer corner (px per px)
	var white := Color("#f2eeec")
	for sx: float in [-1.0, 1.0]:
		var c := _fpx(sx * ex, ey)
		var ir := eh * 1.2  # (taller than the eye: the lids cut it)
		var ic := c + Vector2(-sx * ew * 0.1, eh * 0.2)
		for py in range(int(c.y - eh * 2.5), int(c.y + eh * 2.0) + 1):
			for px in range(int(c.x - ew - 2.0), int(c.x + ew + 3.0)):
				var u := (px + 0.5 - c.x) * sx / ew  # (-1 the inner corner .. +1 the outer)
				if absf(u) >= 1.0 or px < 0 or px >= 128 or py < 0 or py >= 128:
					continue
				var yc := c.y - tilt * u * ew
				var top := yc - eh * sqrt(1.0 - u * u) * (1.0 + 0.12 * u)
				var bot := yc + eh * 0.7 * pow(1.0 - u * u, 0.7)
				var y := py + 0.5
				if y < top or y > bot:
					continue
				var col := white
				var d := Vector2(px + 0.5, y) - ic
				if d.length() < ir:
					var f := clampf((y - (ic.y - ir)) / (2.0 * ir), 0.0, 1.0)
					col = iris.darkened(0.4).lerp(iris.lightened(0.28), f)
					if d.length() < ir * 0.36:
						col = line
				if y < top + 1.7:
					col = col.darkened(0.4)  # (the lid's shadow across the top)
				img.set_pixel(px, py, col)
		_ell(img, ic + Vector2(-sx * ir * 0.3, -ir * 0.3), Vector2(1.2, 1.2), Color.WHITE)
		# the upper lash line: thick, heaviest at the outer half, flicking out past the corner
		for k in range(-int(ew) - 1, int(ew * 1.35) + 1):
			var u := float(k) / ew
			var yy: float
			if u <= 1.0:
				var uc := clampf(u, -1.0, 1.0)
				yy = c.y - tilt * uc * ew - eh * sqrt(maxf(0.0, 1.0 - uc * uc)) * (1.0 + 0.12 * uc)
			else:
				yy = c.y - tilt * ew - (u - 1.0) * ew * 0.45
			var thick := 3 if u > -0.4 else 2
			var x := int(c.x + sx * k)
			for tt in thick:
				var py2 := int(yy) - 1 + tt
				if x >= 0 and x < 128 and py2 >= 0 and py2 < 128:
					img.set_pixel(x, py2, line)
		# the lower lid: a short thin line under the outer half
		for k in range(int(ew * 0.15), int(ew)):
			var u := float(k) / ew
			var yy := c.y - tilt * u * ew + eh * 0.7 * pow(1.0 - u * u, 0.7) + 1.0
			img.set_pixel(int(c.x + sx * k), int(yy), skin.darkened(0.38))
		# the brow: straight and low, down toward the nose (inner end lower, a touch thicker)
		var b0 := _fpx(sx * (ex - 0.017), ey + eh / s + 0.0075)
		var b1 := _fpx(sx * (ex + 0.021), ey + eh / s + 0.0125)
		var n := int(absf(b1.x - b0.x)) + 1
		for i in n + 1:
			var p := b0.lerp(b1, float(i) / n)
			var th := (3 if male else 2) if float(i) / n > 0.3 else 3
			for tt in th:
				img.set_pixel(int(p.x), int(p.y) - 1 + tt, hair.darkened(0.35))
		# the faintest blush (women)
		if not male:
			_ell(img, _fpx(sx * 0.046, 0.096), Vector2(5.0, 1.6), skin.lerp(Chibi.BLUSH, 0.16))
	# nose: a small shadow at its tip; mouth: small and level
	var nc := _fpx(0.003, 0.092)
	_ell(img, nc, Vector2(1.2, 1.6), skin.darkened(0.16))
	var mc := _fpx(0.0, 0.068)
	var lip: Color = skin.darkened(0.32).lerp(Chibi.LIP, 0.35) if not male else skin.darkened(0.42)
	_ell(img, mc, Vector2(3.4 if not male else 3.8, 0.75), lip)
	_ell(img, mc + Vector2(0, 2.0), Vector2(2.0, 0.6), skin.darkened(0.07))
