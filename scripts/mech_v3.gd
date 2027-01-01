class_name MechV3
extends MechV2
## A blank base model: no markings (no red triangles, bars or insignia decals); the livery system adds
## them (the Developer 2026-10-14).
## TSF v3: the Developer's working copy of v2 (2026-10-14: "designate a V3", small changes from here).
## Starts as an exact copy of MechV2.build / build_units; v2 stays as it was, the baseline.
## The helpers (S, loft, cbox, cyl, line, tri, strip, the axes) are MechV2's, inherited.


const TsfPaint := preload("res://scripts/tsf_paint.gd")
const TORSO_GLB := "res://assets/tsf/v3/v3_torso.glb"
## The jump units (tools/blender/v3_jump_v2.py: version 2, the pod after art-inbox/v3/jumpunit.webp,
## dual-ended; version 1, the round-casing engine, v3_jump_v1.py, has no unit parts yet): parts
## unitl / unitr, already in MechModel's unit frame (the exhaust along +z, the nozzle at NOZZLE_Z).
const JUMP_GLB := "res://assets/tsf/v3/v3_jump_v3.glb"  # (version 3; version 2 v3_jump_v2.glb swaps in the same way)
## The units' pivots on the hips (the Developer: on the hips either side of the white rear plate): on
## the hardpoints on the pelvis's back; each unit's socket is its pivot, so it pitches in place.
const UNIT_MOUNT := Vector3(1.55, -0.7, 1.0)
## The units' nozzle exit in the unit frame (the socket is the pivot, so the nozzle sits off its axis):
## tools/blender/v3_jump_v3.py prints it. MechModel.unit_nozzle: the flames, smoke and plume checks.
const UNIT_NOZZLE := Vector3(0, 0.77, 2.75)
const UNIT_RETRO_F15: Array[Vector3] = [Vector3(0, 1.87, -2.44), Vector3(0, 1.2, -2.44)]  # (its flat retro vents, outer face and body side, on the core's shoulder)
## The F-4's retro vents (the Developer 2026-11-15, two spots marked on its jump unit, both built to choose from): its intakes, the right
## unit's frame (MechModel.unit_retro / unit_retro_n / unit_retro_w; the left mirrored), read off f4_torso.glb's unitr meshes. --f4retro=1
## (the default) the louvred scoop on the engine pod's outer face, low by the thigh: its louvres are upright plates, so the jet runs up
## the channel between them and out of the scoop's open top, straight up the unit, spanning the scoop's width, its base down among the
## slats (the Developer 2026-11-15: "have it come out as per my arrows, recess the cone inside"); --f4retro=2 the open intake at the top
## of the unit's fuselage, under the pauldron: straight up the unit, its base down inside ("your option 2 angle is totally bizarre":
## it had leaned in toward the body). A facing's length is the jet's thickness, a slot axis's its width.
## The F-15's retro jets (the Developer 2026-12-03: seated in the intake slot, flat as the slot; no tilt, "should be in line with
## the whole junit"): out of the slot between
## its unit's two flaps at the intake end (tools/blender/f4_game_export.py prints its floor and its sides in the unit's frame), one
## flat jet: its base just above the slot's floor, straight up the unit (-z, the exhaust's own line the other way), as wide as the slot, 0.5 m thick.
const EAGLE_RETRO := {"pos": [Vector3(0, 0.9, -0.54)], "n": [Vector3(0, 0, -1.7)], "w": [Vector3(1.45, 0, 0)]}  # (x 0.85 with the units, tools/blender/f15_prep.py UNIT_K; (0, 1.06, -0.64), -2.0, 1.7 at their modelled size)
const T94_RETRO := {"pos": [Vector3(0, 0.87, -0.5)], "n": [Vector3(0, 0, -1.9)], "w": [Vector3(1.7, 0, 0)]}  # (the Shiranui's intake, the slot at the top of its unit: f4_game_export.py prints it)
const F4_RETRO := {
	1: {"pos": [Vector3(0.62, 0.6, 0.95)], "n": [Vector3(0, 0, -1.8)], "w": [Vector3(0, 1.3, 0)]},
	2: {"pos": [Vector3(-0.35, 1.6, -1.05)], "n": [Vector3(0, 0, -4.0)], "w": [Vector3(0, 1.3, 0)]}}
const UNIT_NOZZLE_F15 := Vector3(0, 1.5, 2.6875)  # (the Kagerou's F-15J unit, tools/blender/k89_jump_f15.py: recessed, the tails on past it)
## The Blender bare hands (jointed fingers, ~1.6k triangles a pair) in place of MechModel's box hands.
## The Developer may go back to the old ones to save triangles (2026-10-14): false restores them.
const BLENDER_HANDS := true
## V3's rifle (the Developer 2026-10-14: the Type-87 assault cannon modelled in Blender,
## tools/blender/v3_type87.py), carried whatever the hangar's pick; "" gives V3 the pilot's choice again.
const RIFLE := "type87v3"
## V3's sword (the Developer 2026-10-14: the Type-79 CQB blade, tools/blender/v3_type79.py): a 9.7 m
## curved sabre, in metres, its grip's axis along y (the pommel down) through the fist's middle at the
## origin, the edge forward (-z). Not issued yet: the Grey Room's SWORD puts it in the right hand (hold_sword).
const SWORD_GLB := "res://assets/tsf/v3/v3_type79.glb"
## The Type-65 CQB knife (tools/blender/v3_type65.py, 3.4 m; CqbKnife): the handle's middle at the origin,
## the blade up +y, the edge -z.
const KNIFE_GLB := "res://assets/tsf/v3/v3_type65.glb"
static var _knife: Array = []
## The Type-79's size (the Developer 2026-10-15: too small; their reference has it reaching about the
## pauldron from the ground): a uniform scale about its grip on the built 9.7 m sword, on every copy (in
## the hand, on the pylon, from the seat); the blade's hits and the trail follow it (sword_blade reads the
## node), so do the hands' spacing on the grip. set_sword_scale changes a model's live; the grey room's
## --swordsizes renders the candidates.
static var sword_scale := 1.4  # (the Developer 2026-10-15: x1.25, 12.1 m, from docs/art/tsf/v3_type79_sizes.png; 2026-11-19 "the sword model needs to be abit longer": x1.4)
## (SWORD_GLB: one UV-mapped mesh "sword" whose material is the baked albedo: GPT's bare-steel tile, worn
## edges, scratches, grime, AO; the Developer 2026-10-15.)
## The fist's middle below the rifle grip's top, along the raked grip (rifle units: WeaponMeshes.HAND's fingers).
const SWORD_FIST := Vector3(0, -1.08, 0)
static var _sword: Array = []  # [ArrayMesh, Material], loaded once (sword())
## The pintle mounts (weapon pylons; tools/blender/v3_pintle.py, round 2 after art-inbox/v3/mountpylon.webp:
## a base, a double knuckle, the long pylon plate, a slide on the plate carrying two locking pins), one on
## top of each shoulder just behind the white chest plate (the Developer 2026-10-14). Stowed, the plate
## hangs straight down behind the shoulder, a weapon pinned upright on its back (a gun's muzzle up, a
## sword's hilt up and blade down); deployed, the knuckles fold it flat over the shoulder, running back,
## the weapon on top (a gun pointing ahead; a sword's hilt forward for the hand); the slide then runs the
## weapon forward along the plate (presenting the hilt). A weapon sits on its slide at PINT_SEAT.
const PINTLE_GLB := "res://assets/tsf/v3/v3_pintle.glb"
## Each model on this code: its own Blender build (the Developer 2026-10-14: the Type-89 / F-15J Kagerou
## "k89" saved from V3 as a model of its own, tools/blender/k89_*.py -> assets/tsf/k89/).
const ASSETS := {
	"v3": {"torso": TORSO_GLB, "jump": JUMP_GLB, "pintle": PINTLE_GLB, "rcs": "res://assets/tsf/v3/v3_rcs.json"},
	"k89": {"torso": "res://assets/tsf/k89/k89_torso.glb", "jump": "res://assets/tsf/k89/k89_jump_f15.glb",
		"pintle": "res://assets/tsf/k89/k89_pintle.glb", "rcs": "res://assets/tsf/k89/k89_rcs.json",
		"bake": "res://assets/tsf/k89/k89_bake.png", "decals": "res://assets/tsf/k89/k89_decals.json",
		# (its surface: the A-10's GPT tiles at a machine's scale, the Developer 2026-11-08: "proper GPT mech scale textures like
		# on the A10"; the old fine tile: assets/tsf/k89/k89_surface.png, tools/k89_surface_tex.py)
		"surf": "res://assets/tsf/a10/a10_surface.png", "metal": "res://assets/tsf/a10/a10_frame.png", "shield": "yes",
		"navy": "res://assets/tsf/k89/k89_navy.png", "surf_paint": "0.55"},
	# the TSF-Type 94 Shiranui (the Developer 2026-10-20): the Kagerou's kit, its own shell (tools/blender/s94_torso.py);
	# its own finned jump units (tools/blender/s94_jump.py); the pylons and surface texture the Kagerou's
	"s94": {"torso": "res://assets/tsf/s94/s94_torso.glb", "jump": "res://assets/tsf/s94/s94_jump.glb",
		"pintle": "res://assets/tsf/k89/k89_pintle.glb", "rcs": "res://assets/tsf/s94/s94_rcs.json",
		"bake": "res://assets/tsf/s94/s94_bake.png", "surf": "res://assets/tsf/a10/a10_surface.png", "metal": "res://assets/tsf/a10/a10_frame.png", "shield": "yes", "surf_paint": "0.55"},  # (the machine-scale GPT tiles, as the Kagerou's)
	# the A-10 Thunderbolt II (the Developer 2026-11-06: tools/blender/a10_torso.py, a10_jump.py; MechModel.RIG_A10): its guns
	# on swivels in its shoulders, no pylons, no shield
	"f4": {"torso": "res://assets/tsf/f4/f4_torso.glb", "jump": "res://assets/tsf/f4/f4_jump.glb", "pintle": "res://assets/tsf/f4/f4_pylons.glb", "pylons": "jian", "rcs": "",  # (the pylons: the Jian 8's sword pylon and gun arm, build_jian; the Developer 2026-11-11)  # (EXcaliburK117's F-4: tools/blender/f4_game_export.py)
		# (its own GPT tiles at a machine's scale, the Developer 2026-11-11: "a nice shiny borderless composite material for the armor
		# panels": tools/f4_surface_tex.py; surf R the light composite, metal the frame, navy the dark composite)
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9",
		"bake": "res://assets/tsf/f4/f4_bake.png", "bake2": "res://assets/tsf/f4/f4_pylons_bake.png", "gloss": "1.0", "hot_rough": "0.55",
		"decals": "res://assets/tsf/f4/f4_decals.json", "shield": "yes"},  # (its decal spots: tools/f4_decals.py, the Developer 2026-11-11: "decals dont")  # (its baked occlusion and plate edges, as the Kagerou's: f4_game_export.py TEXTURING; bake2 the back pylons', f4_jian_pylons.py, their UVs at u + 2)
	"j16": {"torso": "res://assets/tsf/j16/j16_torso.glb", "jump": "res://assets/tsf/j16/j16_jump.glb", "pintle": "", "rcs": "",  # (EXcaliburK117's J-16: tools/blender/f4_game_export.py; the F-4's surface tiles)
		# (its own GPT tiles at a machine's scale, the Developer 2026-11-11: "a nice shiny borderless composite material for the armor
		# panels": tools/f4_surface_tex.py; surf R the light composite, metal the frame, navy the dark composite)
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9"},
	"f16": {"torso": "res://assets/tsf/f16/f16_torso.glb", "jump": "res://assets/tsf/f16/f16_jump.glb", "pintle": "res://assets/tsf/f4/f4_pylons.glb", "pylons": "jian", "rcs": "",  # (EXcaliburK117's F-16: tools/blender/f4_game_export.py; the F-4's surface tiles and Jian pylons, RIG_F16 "jian_shift")
		# (its own GPT tiles at a machine's scale, the Developer 2026-11-11: "a nice shiny borderless composite material for the armor
		# panels": tools/f4_surface_tex.py; surf R the light composite, metal the frame, navy the dark composite)
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9",
		"bake": "res://assets/tsf/f16/f16_bake.png", "bake2": "res://assets/tsf/f4/f4_pylons_bake.png", "decals": "res://assets/tsf/f16/f16_decals.json"},  # (its baked occlusion and plate edges, f4_game_export.py TEXTURING; the Jian pylons' own; its decal spots, tools/f4_decals.py f16)
	"f15": {"torso": "res://assets/tsf/f15/f15_torso.glb", "jump": "res://assets/tsf/f15/f15_jump.glb", "pintle": "res://assets/tsf/f4/f4_pylons.glb", "pylons": "jian", "rcs": "",  # (EXcaliburK117's F-15, the Type-89 Kagerou: tools/blender/f15_prep.py, f4_game_export.py; the F-4's pipeline end to end so the livery works as on it: its machine-scale tiles, its own baked occlusion and plate edges, the Jian pylons as the F-16's, RIG_F15 "jian_shift")
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9",
		"bake": "res://assets/tsf/f15/f15_bake.png", "bake2": "res://assets/tsf/f4/f4_pylons_bake.png", "gloss": "1.0", "hot_rough": "0.55", "shield": "yes",
		"decals": "res://assets/tsf/f15/f15_decals.json"},  # (its decal spots: tools/f4_decals.py f15)
	"t94": {"torso": "res://assets/tsf/t94/t94_torso.glb", "jump": "res://assets/tsf/t94/t94_jump.glb", "pintle": "res://assets/tsf/f4/f4_pylons.glb", "pylons": "jian", "rcs": "",  # (EXcaliburK117's Type-94 Shiranui: tools/blender/t94_prep.py, f4_game_export.py; the livery end to end as the F-15's, RIG_T94)
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9",
		"bake": "res://assets/tsf/t94/t94_bake.png", "bake2": "res://assets/tsf/f4/f4_pylons_bake.png", "gloss": "1.0", "hot_rough": "0.55", "shield": "yes",
		"decals": "res://assets/tsf/t94/t94_decals.json"},  # (its decal spots: tools/f4_decals.py t94)
	"a10k": {"torso": "res://assets/tsf/a10k/a10k_torso.glb", "jump": "res://assets/tsf/a10k/a10k_jump.glb", "pintle": "", "rcs": "",  # (THE A-10 from 2026-11-15: the kitbash, tools/blender/a10k_game_export.py)
		# (the F-4's pipeline end to end, so the livery works as on the F-4 (the Developer 2026-11-15: "make sure it's fully ported (e.g.
		# part of livery system)"): its baked occlusion and plate edges, the F-4's machine-scale tiles on its UVs)
		"surf": "res://assets/tsf/f4/f4_surface.png", "metal": "res://assets/tsf/f4/f4_frame.png", "navy": "res://assets/tsf/f4/f4_dark.png", "surf_paint": "0.9",
		"bake": "res://assets/tsf/a10k/a10k_bake.png", "gloss": "1.0", "hot_rough": "0.55"},  # (no Type-92: on its short forearm, hanging, the shield's top ran into the rotary housing; the hangar offers none, LoadoutEditor)
	"a10": {"torso": "res://assets/tsf/a10/a10_torso.glb", "jump": "res://assets/tsf/a10/a10_jump.glb",
		"pintle": "", "rcs": "res://assets/tsf/a10/a10_rcs.json",
		"bake": "res://assets/tsf/a10/a10_bake.png", "surf": "res://assets/tsf/a10/a10_surface.png", "metal": "res://assets/tsf/a10/a10_frame.png"},
}
## The A-10's rotaries' trunnions (a10_torso.py's GUN_X, GUN_Y, GUN_Z), from the shoulder joint (x mirrored), and its jump units.
const A10_GUN := Vector3(2.76, 1.15, -2.2425)
const A10_NOZZLE := Vector3(0, 0, 3.28)
const A10_DRUM := Vector3(-0.9775, 3.2775, 0.138)  # the right drum's middle off its shoulder joint (a10_torso.py's DRUM_C - OFFS padr, x SIZE_K)
## The kitbash's ("a10k"): its trunnion and drum off its shoulder joint (a10k_game_export.py prints them, the right's).
const A10K_GUN := Vector3(2.5597, 0.1964, -1.1911)
const A10K_DRUM := Vector3(-0.117, 1.2932, -0.2143)
const A10_CHEEK := Vector3(0.14, 1.45, 5.25)  # the jump unit's pivot in its thigh's frame (x mirrored): on the cheek, so it goes with the thigh and never into it


## The materials (the Developer 2026-10-14: "this is metal, this is some kind of plasticky material"), per
## model, by colour key, as the vertex alpha the armour shader reads (its `kind`): 1 painted armour (the
## livery's plates: matte paint, grime, chips, worn edges), MAT_METAL bare metal (the frame: joints, hands,
## mechanics: darker, cool, brushed, a sheen at grazing angles, bright edges, no paint to chip),
## MAT_RUBBER a dark composite (intakes, vent slats, recess floors: dead matte). Lit bits stay lit.
const MAT_METAL := 0.9
const MAT_RUBBER := 0.8
const MAT_HOT := 0.94  # bare metal that runs hot (the jump units' intakes and nozzles, the Developer 2026-10-20): heat tint, soot
const MAT_PAINT_CLEAN := 0.98  # painted armour without the scratches (the navy: the Developer 2026-10-14, they didn't look right there)
const MAT_KINDS := {"k89": {"dk": MAT_PAINT_CLEAN, "nose": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER, "slot": MAT_RUBBER, "bay": MAT_RUBBER}, "s94": {"dk": MAT_PAINT_CLEAN, "nose": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER, "slot": MAT_RUBBER, "bay": MAT_RUBBER}, "a10": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER, "slot": MAT_RUBBER}, "f4": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER, "bay": MAT_RUBBER}, "a10k": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER}, "j16": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER}, "f16": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER}, "f15": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER}, "t94": {"dk": MAT_PAINT_CLEAN, "fr": MAT_METAL, "groove": MAT_METAL, "intake": MAT_RUBBER}}  # (groove: the joint and hinge drums, the nozzles' floors: dark metal)


## The parts whose white plates take the livery's lower colour (P "lo": a TWO-TONE livery's main blended
## toward the trim; the main colour itself for every other pattern), per model: the Kagerou's legs and hips.
const LOWER_PARTS := {"k89": ["hips", "hipf", "hipb", "tasl", "tasr", "thighl", "thighr", "shinl", "shinr", "footl", "footr"], "s94": ["hips", "hipf", "hipb", "tasl", "tasr", "thighl", "thighr", "shinl", "shinr", "footl", "footr"], "a10": ["hips", "hipf", "hipb", "thighl", "thighr", "shinl", "shinr", "footl", "footr"],
	"f4": ["hips", "thighl", "thighr", "shinl", "shinr", "footl", "footr"], "a10k": ["hips", "thighl", "thighr", "shinl", "shinr", "footl", "footr"], "f15": ["hips", "thighl", "thighr", "shinl", "shinr", "footl", "footr", "kguardl", "kguardr"],
	"t94": ["hips", "thighl", "thighr", "shinl", "shinr", "footl", "footr", "kguardl", "kguardr"]}  # (the F-4's legs and pelvis: it has no skirt plates)


## The livery's ACCENT trims (the Developer 2026-11-11: "the accent color trim also seems to apply inconsistently"): which of a
## model's armour plates take the livery's accent colour, per model, as zones in a part's own frame: [part, colour key, box
## min, box max] and optionally [.., facing, min dot]. A triangle is accent when all three corners are in the box (and it
## faces that way): whole plates, never half a quad. Given for the left side's part ("...l") or a centre part's left half;
## mirrored in x onto the right side's part / the centre part's right half (accent_zones), so a trim is always left / right
## symmetric. A model with none (the Kagerou, V3: the accent only on its decals) keeps its look.
const ACCENT_ZONES := {"f4": [
	["head", "lt", Vector3(-1.2, 1.3, -3.0), Vector3(-0.5, 2.3, 3.0)],  # (the two horns)
	["padl", "lt", Vector3(-2.4, 1.0, -2.0), Vector3(1.6, 2.3, 1.2), Vector3.UP, 0.3],  # (the shoulder blocks' lids)
	["forel", "lt", Vector3(-1.0, -4.0, 0.6), Vector3(-0.2, 1.3, 2.1)],  # (the forearms' blades)
	["shinl", "lt", Vector3(-1.0, -0.3, -2.2), Vector3(1.0, 1.5, -1.45)],  # (the knee caps)
], "f15": [  # (the Developer 2026-12-03: "it wants full livery system implementing")
	["padl", "lt", Vector3(-2.76, -1.6, -1.49), Vector3(1.28, 2.55, 1.49), Vector3.UP, 0.5],  # (the shoulder blocks' lids: their top face and its bevels)
	["kguardl", "lt", Vector3(-1.38, 3.08, -2.98), Vector3(1.38, 4.47, 1.91)],  # (the knee guards' tips)
], "t94": [  # (the Developer 2026-12-12: "addedto livery system"; where his Shiranui art carries its darker blue: the knees, the sheaths, the shoulders' ends)
	["padl", "lt", Vector3(-3.1, 1.5, -0.75), Vector3(-1.4, 2.5, 1.015), Vector3.UP, 0.8],  # (the shoulder blocks' outer ends: the top plate, whole)
	["forel", "lt", Vector3(-2.6, -0.2, -0.9), Vector3(-0.9, 2.5, 1.3)],  # (the forearms' knife sheaths)
	["kguardl", "lt", Vector3(-1.3, -1.7, -2.7), Vector3(1.0, 1.7, -0.6)],  # (the knee caps, whole: the link behind them starts at z 0.24)
]}
static var _accent_cache := {}  # "style|part|colour" -> [[AABB, facing, min dot], ...]


## A part's accent zones (ACCENT_ZONES, mirrored): [] for none.
static func accent_zones(style: String, part: String, ck: String) -> Array:
	var key := "%s|%s|%s" % [style, part, ck]
	if _accent_cache.has(key):
		return _accent_cache[key]
	var out := []
	for z: Array in ACCENT_ZONES.get(style, []):
		if String(z[1]) != ck:
			continue
		var zp := String(z[0])
		var lo: Vector3 = z[2]
		var hi: Vector3 = z[3]
		var face: Vector3 = z[4] if z.size() > 4 else Vector3.ZERO
		var dmin: float = float(z[5]) if z.size() > 5 else -2.0
		var mir := [AABB(Vector3(-hi.x, lo.y, lo.z), Vector3(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)), Vector3(-face.x, face.y, face.z), dmin]
		var own := [AABB(lo, hi - lo), face, dmin]
		var sided := zp.ends_with("l") and zp.length() > 1
		if zp == part:
			out.append(own)
			if not sided:
				out.append(mir)  # (a centre part: its right half too)
		elif sided and part == zp.substr(0, zp.length() - 1) + "r":
			out.append(mir)
	_accent_cache[key] = out
	return out


static func _in_accent(zones: Array, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3) -> bool:
	for z: Array in zones:
		var box: AABB = (z[0] as AABB).grow(0.001)
		if not (box.has_point(a) and box.has_point(b) and box.has_point(c)):
			continue
		var face: Vector3 = z[1]
		if face == Vector3.ZERO or nrm.normalized().dot(face) >= float(z[2]):  # (the plate's facing from its normals: the import's winding is flipped)
			return true
	return false


## The Type-92 multipurpose additional armour (the Developer 2026-10-18; tools/blender/k89_shield.py): LEFT
## arm only, fitted before the sortie (too big for a pylon: never deployed or stowed in the field). On the
## left forearm's outer face, its face out to the left, its length along the forearm running on past the
## fist (SHIELD_AT: its middle, the forearm's frame; the shield's back toward the arm).
const SHIELD_AT := Vector3(-1.55, -2.1, 0.0)


## The shield as mounted on its forearm (side 0 the left: SHIELD_AT, its face out to the left; 1 the right:
## mirrored, its face out to the right; turned, not mirrored, so the honeycomb rim is on its inner edge there).
static func shield_mount(side: int) -> Transform3D:
	var base := Transform3D(Basis(Vector3.UP, PI * 0.5), SHIELD_AT) if side == 0 else 		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-SHIELD_AT.x, SHIELD_AT.y, SHIELD_AT.z))
	return base


## The shield's size (the Developer 2026-10-27: "try scaling the shield up, 10%, 20%, 30% variants", then "try 25%"); tests:
## --shieldscale=<k>.
static var SHIELD_K := _shield_k()


static func _shield_k() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shieldscale="):
			return float(a.substr(14))
	return 1.25  # (the Developer 2026-10-27: 25% up)


## The fist round the shield's handle in its forearm's frame (either side: the left fist is the right's mirror):
## the grip's middle on the bar (the shield mount's SHIELD_GRIP: the forearm's line, 3.2 below the elbow), the
## fist's channel along the bar (across the forearm, the thumb forward), its wrist up the forearm, the back of
## the hand to the shield and the palm to the machine (the Developer 2026-10-18: "palm facing the mech, the hand
## curled under and around the handle"); as big as it is on the sword's grip (sqrt of the sword's scale).
static func shield_fist_xf(side := 1) -> Transform3D:
	var g: Vector3 = shield_mount(side) * MechModel.SHIELD_GRIP
	# (the fist's x: the right fist's back (+x out to its shield), the left's palm (its mirror: its back -x, out to
	# its shield); y: the channel, along the bar, the thumb forward; z: the wrist, up the forearm)
	var b := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
	return Transform3D(b.scaled(Vector3.ONE * sqrt(maxf(sword_scale, 0.01))), g)


## The Type-92's own mesh and painted map (the Developer 2026-11-06: "an actual GPT texture"; tools/blender/k89_shield_bake.py):
## one draw of its own, on the shield's node, the livery's navy and white through the material. Its size (SHIELD_K) in the
## mesh, about the handle: the fist stays on the bar; a scaled node threw the per-vertex lighting (the honeycomb went white).
const SHIELD_GLB := "res://assets/tsf/k89/k89_shield_tex.glb"
const SHIELD_ALBEDO := "res://assets/tsf/k89/k89_shield_albedo.png"
const SHIELD_SHADER := "res://shaders/shield.gdshader"
## The shields there are, by the livery's "shield_kind" (the hangar's SHIELD): THE EQUIPMENT REGISTRY's (Equipment "shields",
## data/equipment/shields/<id>.json: "model", "albedo", "name"; modded ones too). All in the Type-92's frame (the handle at
## MechModel.SHIELD_GRIP), so the mount, the fist and the block poses are the same for each. "jian": the Jian 8 / Jian 9's
## (the Developer 2026-11-12, EXcaliburK117's fan models, CREDITS.txt; the two are one mesh): tools/blender/jian_shield.py.
static var _shield_am := {}
static var _shield_mats := {}


## The livery's shield ("t92" if it names none or one there isn't).
static func shield_kind(livery: Dictionary) -> String:
	var k := String(livery.get("shield_kind", "t92"))
	return k if Equipment.has("shields", k) else "t92"


## The shield's name for the HUD and the hangar ("TYPE-92", "JIAN").
static func shield_name(livery: Dictionary) -> String:
	return String(Equipment.shield(shield_kind(livery)).get("name", "TYPE-92"))


static func _shield_mesh(m: MechModel, P: Dictionary) -> void:
	var sh: Node3D = m.style_state.get("v3_shield")
	var kind := shield_kind(m.livery)
	var glb := String(Equipment.shield(kind).get("model", SHIELD_GLB))
	if sh == null or not ResourceLoader.exists(glb):
		return
	if not _shield_am.has(kind):
		var res = load(glb)
		var root: Node = (res as PackedScene).instantiate() if res is PackedScene else null
		var found: Array = root.find_children("*", "MeshInstance3D", true, false) if root != null else []
		if found.is_empty():  # (a modded shield's model with no mesh in it: none shown, never a crash)
			if root != null:
				root.free()
			print("EQUIPMENT: shield %s: %s has no mesh" % [kind, glb])
			return
		var src: Mesh = (found[0] as MeshInstance3D).mesh
		var g := MechModel.SHIELD_GRIP
		var am := ArrayMesh.new()
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in vs.size():
				vs[i] = g + (vs[i] - g) * SHIELD_K
			arr[Mesh.ARRAY_VERTEX] = vs
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], WeaponMeshes.surface_lods(src, si))
		root.free()
		_shield_am[kind] = am
	var key := str([kind, P["dk"], P["lt"]])
	if not _shield_mats.has(key):
		var mt := ShaderMaterial.new()
		mt.shader = load(SHIELD_SHADER)
		mt.set_shader_parameter("albedo", load(String(Equipment.shield(kind).get("albedo", SHIELD_ALBEDO))))
		mt.set_shader_parameter("dk_col", P["dk"])
		mt.set_shader_parameter("lt_col", P["lt"])
		_shield_mats[key] = mt
	var mi := sh.get_node_or_null("shield_mi") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "shield_mi"
		sh.add_child(mi)
	mi.mesh = _shield_am[kind]
	mi.material_override = _shield_mats[key]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shieldwear="):  # (tests: a render of a damage stage)
			mi.set_instance_shader_parameter(&"wear", float(arg.substr(13)))


## How shot up the Type-92 looks (shaders/shield.gdshader `wear`: 0 as new .. 1 about to go), in steps the eye can tell apart.
static func shield_wear(m: MechModel, w: float) -> void:
	var sh: Node3D = m.style_state.get("v3_shield")
	var mi := sh.get_node_or_null("shield_mi") as MeshInstance3D if sh != null else null
	if mi != null:
		mi.set_instance_shader_parameter(&"wear", snappedf(clampf(w, 0.0, 1.0), 0.05))


## The A-10's rotaries on their trunnions (the Developer 2026-11-06: "the gatlings seem to be able to swivel down and behind
## them 180"): degrees: 0 forward, 90 straight down, 180 right round behind it, through the bay's open underside.
static func set_a10_guns(m: MechModel, degrees: float) -> void:
	for g: Node3D in m.style_state.get("a10_guns", []):
		g.rotation.x = -deg_to_rad(degrees)


static func set_shield(m: MechModel, on: bool, refresh := true) -> void:
	var sh: Node3D = m.style_state.get("v3_shield")
	if sh:
		sh.visible = on
		m.shield_fitted = on
		var sf: Node3D = m.style_state.get("v3_shield_fist")
		if sf:
			sf.visible = on
		if refresh:
			m._hands_state()


## The jump units' build: the livery's "jump" (the hangar's JUMP UNITS, the Developer 2026-10-20): "detail"
## (the default: the detail pass, k89_jump.glb) or "plain" (the bare pod before it, k89_jump_plain.glb).
const JUMP_PLAIN := {"k89": "res://assets/tsf/k89/k89_jump_f15_plain.glb", "s94": "res://assets/tsf/s94/s94_jump_plain.glb", "a10": "res://assets/tsf/a10/a10_jump_plain.glb"}


static func jump_glb(m: MechModel) -> String:
	if m.style == "k89" and "--k89jump=old" in OS.get_cmdline_user_args():  # (tests: the unit before the F-15J one; the contractor pack's renders)
		return "res://assets/tsf/k89/k89_jump.glb"
	if String(m.livery.get("jump", "detail")) == "plain" and JUMP_PLAIN.has(m.style):
		return JUMP_PLAIN[m.style]
	return asset(m, "jump")


static func asset(m: MechModel, k: String) -> String:
	if m.custom != "" and k in ["bake", "bake2", "decals"] and not TsfCustom.parts_of(m.custom).is_empty():
		return ""  # (a custom machine's own shell: the base's baked map and decal spots aren't its)
	return String((ASSETS.get(m.style, ASSETS["v3"]) as Dictionary).get(k, ""))


## The model's baked map (the Kagerou's: k89_torso.py), or null (V3 has none).
static func bake_tex(m: MechModel) -> Texture2D:
	return tex(m, "bake")


## One of the model's textures by its ASSETS key ("bake", "surf"), or null if it has none.
static func tex(m: MechModel, k: String) -> Texture2D:
	if ("--k89-%s=off" % k) in OS.get_cmdline_user_args():
		return null  # (A/B shots: --k89-surf=off, --k89-bake=off)
	var p := asset(m, k)
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null
const PINT_AT := Vector3(2.15, 5.0, 0.75)  # (torso frame, x mirrored: the first hinge)
const PINT_KNUCKLE := Vector3(0, 0, 0.5)  # (v3_pintle.py's KNUCKLE_2)
const PINT_SLIDE := Vector3(0, 0.24, 1.2)  # (its SLIDE_AT: the slide's rest on the plate)
const PINT_RAIL_K89 := Vector3(0, 0.24, 0)  # (k89_pintle.py's RAIL_AT: the Kagerou's rail on its plate)
const PINT_SLIDE_K89 := Vector3(0, 0.2, 1.2)  # (and its SLIDE_AT: the slide's rest on that rail)
const PINT_TURN_K89 := Vector3(0, 0.18, 0)  # (its TURN_AT: the clamp posts' turntable on the carriage)
const PINT_PIN_DZ := 0.4  # (its PIN_DZ: the clamps either side of the seat along the gun)
## The clamp posts (the Developer 2026-10-17: "each gripper clamp can telescope up a small amount to allow for pitch /
## yaw when aiming"): the turntable turns with the gun's yaw; as it pitches the posts rise out of their sleeves, the
## one on the low side staying home and the gun lifting on the other (POST_EXT at most: ~39 degrees); past that the
## posts' heads hinge. Tests: --clampmode=1 (that), 2 (the gun's pitch held to what the posts reach), 3 (the posts
## rising as far as the gun needs).
const POST_EXT := 0.34
const POST_CLEAR := 0.15  # (the low post rises POST_CLEAR * |sin(pitch)| too: its tilted head and the jaws clear the drum)
const POST_DRUM_H := 0.28  # (k89_pintle.py's DRUM_H: the outer stages' tops at rest)
const PINT_SEAT_K89 := Vector3(0, 0.58, 0)  # (k89_pintle.py's PIN_TOP: the seat on the posts over the drum)
static func seat(m: MechModel) -> Vector3:
	return PINT_SEAT_K89 if MechModel.is_k89(m.style) else PINT_SEAT
static var _clamp_mode := -1
static func clamp_mode() -> int:
	if _clamp_mode < 0:
		_clamp_mode = 1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--clampmode="):
				_clamp_mode = int(a.substr(12))
	return _clamp_mode
const PINT_SEAT := Vector3(0, 0.42, 0)  # (its PIN_TOP: a weapon's seat on the slide, between the clamps' jaws)
const PINT_FOLD := 45.0  # degrees at each knuckle, stowed (the plate straight down)
const PINT_PRESENT := 1.15  # metres the slide runs forward to present a weapon
static var _plate_cache := {}  # palette -> {"torso": ArrayMesh, "hatch": ArrayMesh}


## The Blender-built plates (TORSO_GLB: objects "<part>_<colour>", torso frame) as one vertex-coloured
## mesh per part, in this livery's colours; recorded as ready meshes ("g") so they merge with the part.
## The Blender builds' objects ("<part>_<colour>") as one vertex-coloured mesh a part, painted from the
## livery (cols, P; the materials in the vertex alpha). suffix: added to each part's name.
static func _glb_meshes(roots: Array[Node], m: MechModel, P: Dictionary, cols: Dictionary, suffix: String) -> Dictionary:
	var by_part := {}
	var roles := {}  # part -> each triangle's colour group, for the paint by part (TsfPaint)
	var own_src := {}  # (a custom machine in its own materials) part -> where each triangle is in its own mesh (TsfCustom.load_model)
	var mis: Array[Node] = []
	for root in roots:
		mis.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for mi in mis:
		var nm := String(mi.name)
		var cut := nm.find("_")
		var part := nm.substr(0, cut)
		var col: Color = cols.get(nm.substr(cut + 1), P["dk"])
		if nm.substr(cut + 1) == "lt" and LOWER_PARTS.has(m.style) and part in LOWER_PARTS[m.style]:
			col = P["lo"]  # (the lower body's white: the livery's two-tone lower colour, the same as the main otherwise)
		if MAT_KINDS.has(m.style) and part.begins_with("unit") and (nm.substr(cut + 1) in ["fr", "groove"] or (m.style == "f4" and nm.substr(cut + 1) == "intake")):  # (the F-4's nozzle lip too, the Developer 2026-11-11: the whole nozzle evenly heat-weathered)
			col = Color(col, MAT_HOT)  # (the jump units' intake and nozzle metal: heat-weathered, the shader's hot metal)
		var zones := accent_zones(m.style, part, nm.substr(cut + 1)) if bool(m.livery.get("accent_trim", true)) and m.custom == "" else []  # (the livery's accent trims on this plate, if any; none on an AI's machine)
		var acc: Color = cols.get("red", col)
		part += suffix
		if not by_part.has(part):
			by_part[part] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array(), -1, Vector2.ZERO]  # (its points, normals, colours, UVs, corners; UVs or not: the first surface's (-1: none yet); the last corner's UV)
			roles[part] = PackedByteArray()
		var role := TsfPaint.role_of(nm.substr(cut + 1))
		var acc_role := TsfPaint.role_of("red")
		var rl: PackedByteArray = roles[part]
		var bp: Array = by_part[part]
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		var own_roles := PackedByteArray()  # (... and its colour group, by its material's name)
		if mesh.has_meta("own_src"):
			own_src[part] = mesh.get_meta("own_src")
			own_roles = mesh.get_meta("roles")
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var tuv = arr[Mesh.ARRAY_TEX_UV]  # (the Kagerou's bake UVs: k89_torso.py; none on V3's)
			var has_uv: bool = tuv != null and (tuv as PackedVector2Array).size() == v.size()
			var vcols = arr[Mesh.ARRAY_COLOR] if nm.ends_with("_own") else null  # (a custom machine in its own materials: each vertex its material's colour, TsfCustom)
			var order := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				order = arr[Mesh.ARRAY_INDEX]
			else:
				for j in v.size():
					order.append(j)
			if order.is_empty():
				continue
			# (Whole arrays at a time, 2026-12-24, as MechV2.append_mesh: the SurfaceTool below takes them in one go. The vertices are in the part's own frame.)
			var pv: PackedVector3Array = bp[0]
			var pn: PackedVector3Array = bp[1]
			var pc: PackedColorArray = bp[2]
			var pu: PackedVector2Array = bp[3]
			var pi: PackedInt32Array = bp[4]
			var cnt := v.size()
			var base := pv.size()
			for j in cnt:
				n[j] = n[j].normalized()
			if int(bp[5]) < 0:
				bp[5] = 1 if has_uv else 0
			var uvs := PackedVector2Array()
			if int(bp[5]) == 1:
				if has_uv:
					uvs = tuv
					bp[6] = uvs[order[order.size() - 1]]
				else:  # (none on this surface: the last corner's, as the SurfaceTool carries it on)
					uvs.resize(cnt)
					uvs.fill(bp[6])
			var paint := PackedColorArray()
			if vcols != null:
				paint = vcols
			else:
				paint.resize(cnt)
				paint.fill(col)
			pv.append_array(v)
			pn.append_array(n)
			pc.append_array(paint)
			pu.append_array(uvs)
			if not zones.is_empty():  # (an accent on some of its triangles: its points again in the accent's colour, and those triangles on them)
				paint.fill(acc)
				pv.append_array(v)
				pn.append_array(n)
				pc.append_array(paint)
				pu.append_array(uvs)
				for q in range(0, order.size() - 2, 3):
					var a := order[q]
					var b := order[q + 1]
					var c := order[q + 2]
					var tri_acc := _in_accent(zones, v[a], v[b], v[c], n[a] + n[b] + n[c])
					rl.append(acc_role if tri_acc else role)
					var o := base + (cnt if tri_acc else 0)
					order[q] = a + o
					order[q + 1] = b + o
					order[q + 2] = c + o
			else:
				var tr := PackedByteArray()
				if own_roles.is_empty():
					tr.resize(order.size() / 3)
					tr.fill(role)
				else:
					tr = own_roles.slice(0, order.size() / 3)
				rl.append_array(tr)
				if base > 0:
					for q in order.size():
						order[q] += base
			pi.append_array(order)
		roles[part] = rl
	for root in roots:
		root.free()
	var out := {}
	for part in by_part:
		var bp: Array = by_part[part]
		out[part] = ArrayMesh.new()
		if not (bp[4] as PackedInt32Array).is_empty():
			var arrs := []
			arrs.resize(Mesh.ARRAY_MAX)
			arrs[Mesh.ARRAY_VERTEX] = bp[0]
			arrs[Mesh.ARRAY_NORMAL] = bp[1]
			arrs[Mesh.ARRAY_COLOR] = bp[2]
			if int(bp[5]) == 1:
				arrs[Mesh.ARRAY_TEX_UV] = bp[3]
			arrs[Mesh.ARRAY_INDEX] = bp[4]
			var st := SurfaceTool.new()
			st.create_from_arrays(arrs)
			st.deindex()
			st.index()  # (append_mesh reads an index array)
			out[part] = st.commit()
		(out[part] as ArrayMesh).set_meta("roles", roles[part])
		(out[part] as ArrayMesh).set_meta("part", part)
		if m.custom != "":
			(out[part] as ArrayMesh).set_meta("puv", true)  # (its livery's pattern, projected: MechV2.append_mesh)
		if own_src.has(part):
			(out[part] as ArrayMesh).set_meta("own_src", own_src[part])
	return out


## A custom machine in its own materials (TsfCustom.own_of, the TSF BUILDER's MATERIALS, moistbobo 2026-12-18): one part on a node of
## its own on the part's. There the model's own mesh is drawn, in the file's materials and textures; beside it the painted copy (the
## material colours in its vertices) is merged as any part, so the far silhouette, the mid range, the wreck's flying pieces and the
## cockpit's arms still have it, but it's on no layer: never drawn (MechModel._merge_parts, after the merge).
static func _own_part(m: MechModel, part: String, painted: Mesh, own_mesh: Mesh, at: Array) -> void:
	var st := m.style_state
	if not st.has("v3_own"):
		st["v3_own"] = {}
	var h: Node3D = (st["v3_own"] as Dictionary).get(part)
	if h == null or not is_instance_valid(h):
		h = m._node(at[0], Vector3.ZERO)
		h.name = "own_" + part
		st["v3_own"][part] = h
	h.transform = at[1]
	m._items[h].append(["g", painted, Transform3D.IDENTITY, Color.WHITE, true])
	own_show(m, h, painted, own_mesh)


## What's seen of such a part, on its node h: its own mesh and, where the player has painted it (TsfPaint.own_split), the painted
## triangles in the armour's material (own_paint_on: once there is one). Again when the hangar paints it as it stands (MechModel.repaint).
static func own_show(m: MechModel, h: Node3D, painted: Mesh, own_mesh: Mesh, keep := true) -> void:
	for c in h.get_children():
		if c.has_meta("own_mesh"):
			for l: Array in m._dmg_mis.values():
				l.erase(c)
			h.remove_child(c)
			c.queue_free()
	var two := TsfPaint.own_split(painted, own_mesh, keep)
	for i in 2:
		if two[i] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = two[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # (as the painted parts)
		mi.set_meta("own_mesh", true)
		if i == 1:
			mi.set_meta("own_paint", true)
		h.add_child(mi)


## A custom machine registered again or gone (the TSF BUILDER's sliders): its built plates dropped, and its merged parts, silhouettes
## and pylons (MechModel._merge_parts' key has its shape_key: a new rev each time, so they'd pile up).
static func forget_custom(id: String) -> void:
	for k: String in _plate_cache.keys():
		if k.begins_with("[\"%s#" % id):
			_plate_cache.erase(k)
	var tag := "|%s#" % id
	for k: String in MechModel._part_cache.keys():
		if k.contains(tag):
			MechModel._lod_meshes.erase(MechModel._part_cache[k])
			MechModel._part_cache.erase(k)
	TsfDecals.forget(id)
	for c: Dictionary in [MechModel._sil_cache, _pyl_cache]:
		for k: String in c.keys():
			if k.contains(tag):
				c.erase(k)


## The TSF BUILDER's sliders on the machine on show, as they move (list item 89, moistbobo's request): r is its joint table worked
## out again (TsfCustom.register, the same machine), laid on the built model where MechModel._init, build_units_v3, plates and
## build_jian laid the old one: the grip and the bare hands, the ankle, the jump units, their arms and nozzles, the plumes (nozzle_fx,
## read each frame), the heel and toe (read each frame), the back pylons, the cockpit block. No mesh is built: the parts ride their
## nodes. What a build bakes in (the stances off the ankle, the bay's box, the model at another HEIGHT) waits for a rebuild.
static func rig_live(m: MechModel, r: Dictionary) -> void:
	var was: Dictionary = m.rig
	m.rig = r
	m.nozzle_fx = r.get("nozzle_fx", [])
	m._grip = r["grip"]
	m._ankle = r["ankle_h"]
	m._np_rig = PackedFloat64Array()  # (THE NATIVE POSE's copy of the heel, toe and ankle: read again, PoseNative._rig_of)
	if r.has("unit_nozzle"):
		m.unit_nozzle = r["unit_nozzle"]
	var c0 := m._cockpit
	m._cockpit = r.get("cockpit", Vector3.ZERO)
	if m.cockpit_block != null:
		m.cockpit_block.position += m._cockpit - c0  # (shut or out: "block_out" moved with it, TsfCustom.register)
	var arms_n: Array = m.style_state.get("unit_arms", [])
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if i < m.hands.size():
			m.hands[i].position = m._grip
		var up := MechModel._sx(r["unit"], side)
		m.units[i].position = up  # (on arms: _plume_clear swings it round its ball joint from here, each frame)
		m._unit_stub[i].position = up + Vector3(0, 0, 0.3)
		if arms_n.size() == 2 and r.has("unit_arm"):
			(arms_n[i] as Node3D).position = MechModel._sx(r["unit_arm"], side)
	var pms: Array = m.style_state.get("v3_pint", [])
	for i in pms.size():
		var pm: Dictionary = pms[i]
		if not pm.has("jian"):
			continue
		var sd := -1.0 if i == 0 else 1.0
		var sh0: Vector3 = was.get("jian_shift", Vector3.ZERO)
		var sh1: Vector3 = r.get("jian_shift", Vector3.ZERO)
		if pm["jian"] == "sword":
			sh0 += was.get("sword_shift", Vector3.ZERO)
			sh1 += r.get("sword_shift", Vector3.ZERO)
		var dv := Vector3((sh1.x - sh0.x) * sd, sh1.y - sh0.y, sh1.z - sh0.z)  # (build_jian's mp: x out on each side)
		if dv == Vector3.ZERO:
			continue
		(pm["base"] as Node3D).position += dv
		for k in ["a", "pre", "ct"]:  # (the gun arm's places in the torso's frame, as build_jian keeps them)
			if pm.has(k):
				pm[k] = (pm[k] as Vector3) + dv
		if pm.has("over"):
			for k in ["ct", "pre"]:
				pm["over"][k] = (pm["over"][k] as Vector3) + dv


## A custom machine (TsfCustom, MODS > TSF BUILDER): its own parts in place of its base machine's body (roots[0] the base's
## torso build, roots[1] its jump units). What stays the base's: the hands and fingers, the jump units and their arms unless
## the model has units of its own, and the pylons (roots[2]). A model that can't be read: the base's, untouched.
static func _custom_roots(m: MechModel, roots: Array[Node]) -> void:
	var own := TsfCustom.parts_of(m.custom)
	if own.is_empty():
		return
	var own_units: bool = own.has("unitl") or own.has("unitr")
	for i in mini(roots.size(), 2):
		for mi in roots[i].find_children("*", "MeshInstance3D", true, false):
			var part := String(mi.name).get_slice("_", 0)
			var keep: bool = part.begins_with("hand") or part.begins_with("fing") or part.begins_with("fist")
			if (part.begins_with("unit") or part.begins_with("uarm")) and not own_units:
				keep = true
			if not keep:
				mi.get_parent().remove_child(mi)
				mi.free()
	roots.append(TsfCustom.scene_of(m.custom))


## The jump units' detail for range (the Developer 2026-10-20): the detailed build only when the camera's within
## UNIT_LOD_NEAR (its distance scaled by the camera's zoom: zoomed in, nearer), the plain build past it. The
## player's own machine is always near. One check a frame, a swap only on a change.
const UNIT_LOD_NEAR := 60.0
const UNIT_LOD_FOV := 70.0  # (degrees, vertical: the zoom the distance is measured at)


static func unit_lod(m: MechModel) -> void:
	var nodes: Array = m.style_state.get("v3_unit_lod", [])
	if nodes.is_empty():
		return
	var cam := m.get_viewport().get_camera_3d() if m.is_inside_tree() else null
	var near := true
	if cam:
		var d := cam.global_position.distance_to(m.global_position)
		if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
			d = cam.size / (2.0 * tan(deg_to_rad(UNIT_LOD_FOV) * 0.5))  # (the distance a perspective view that wide would be at)
		else:
			d *= tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(UNIT_LOD_FOV) * 0.5)
		var r := UNIT_LOD_NEAR + (5.0 if bool(m.style_state.get("v3_unit_near", true)) else -5.0)  # (a little hysteresis)
		near = d < r
	if near == bool(m.style_state.get("v3_unit_near", true)) and m.style_state.has("v3_unit_near"):
		return
	m.style_state["v3_unit_near"] = near
	if "--unitlodlog" in OS.get_cmdline_user_args():
		var tris := []
		for k in 2:
			var mi: MeshInstance3D = null
			for c in (nodes[0][k] as Node3D).get_children():
				if c is MeshInstance3D:
					mi = c
			tris.append(mi.mesh.get_faces().size() / 3 if mi and mi.mesh else 0)
		LogBatch.out("UNITLOD near %s (cam %.1f m) detailed unit %d tris, plain %d tris" % [near, cam.global_position.distance_to(m.global_position) if cam else -1.0, tris[0], tris[1]])
	for i in 2:
		(nodes[i][0] as Node3D).visible = near
		(nodes[i][1] as Node3D).visible = not near


static func plates(m: MechModel, P: Dictionary) -> void:
	var cols := {"lt": P["lt"], "dk": P["dk"], "red": P["red"], "fr": P["fr"], "glow": P["glow"], "visor": P["visor"],
		"intake": line(P["dk"]), "slot": line(line(P["dk"])), "groove": line(P["fr"]),
		"amber": Color(1.0, 0.62, 0.12, 1.0),  # (the head's eyes, the Developer's paint-over)
		"lamp": Color(1.0, 0.96, 0.82, 0.0),  # (the head's flashlights: lit, the shader's alpha 0)
		"nose": (P["dk"] as Color).darkened(0.22),  # (the head's nose block: the navy a shade darker, matching the recessed slits)
		"hazard": Color(0.95, 0.72, 0.1, 1.0), "bay": Color(0.03, 0.035, 0.04, 1.0),
		}
	if m.style == "a10" and cols.has("fr"):  # (its frame near the black navy of its metal tile, tools/a10_surface_tex.py)
		cols["fr"] = (cols["fr"] as Color).darkened(0.35)
	if m.style == "f4":  # (its dark metal, the forearms' mechanism and the jump units' bells, near the model's own near-black steel: burnt, not pale)
		cols["groove"] = (cols["groove"] as Color).darkened(0.8)
	if MAT_KINDS.has(m.style):  # (the materials: the armour shader reads them off the vertex alpha)
		for k: String in MAT_KINDS[m.style]:
			if cols.has(k):
				cols[k] = Color(cols[k], MAT_KINDS[m.style][k])
	var jump := jump_glb(m)
	var key := str([m.shape_key(), jump, P["lt"], P["lo"], P["dk"], P["red"], P["glow"], bool(m.livery.get("accent_trim", true))])  # (the lights too: the LIVERY's LIGHTS never changed on a repaint without it)
	if not _plate_cache.has(key):
		var roots: Array[Node] = [(load(asset(m, "torso")) as PackedScene).instantiate(), (load(jump) as PackedScene).instantiate()]
		if asset(m, "pintle") != "":  # (the A-10 has none)
			roots.append((load(asset(m, "pintle")) as PackedScene).instantiate())
		if m.custom != "":
			_custom_roots(m, roots)
		var out := _glb_meshes(roots, m, P, cols, "")
		# (the detailed units' plain stand-ins for range, the Developer 2026-10-20: other TSFs' units plain until
		# you're close or zoomed in: unit_lod)
		if jump == asset(m, "jump") and JUMP_PLAIN.has(m.style):
			var pr: Array[Node] = [(load(JUMP_PLAIN[m.style]) as PackedScene).instantiate()]
			var po := _glb_meshes(pr, m, P, cols, "_far")
			for k in po:
				if String(k).begins_with("unit"):
					out[k] = po[k]
		_plate_cache[key] = out
	m.style_state["v3_base"] = [_plate_cache[key], [cols["lt"], cols["dk"], cols["red"]]]  # (as built, and the livery's three colours as it wears them: what TsfPaint paints on)
	var meshes := TsfPaint.painted(m, _plate_cache[key], m.style_state["v3_base"][1])
	m.style_state["v3_parts"] = meshes  # (the cockpit's arms take the machine's own upper arms and forearms from here, FpArms.set_palette)
	var pads: Array = m.style_state.get("v3_pads", [])
	var dest := {"torso": [m.torso, Transform3D.IDENTITY], "head": [m.head, Transform3D.IDENTITY], "hips": [m.hips, Transform3D.IDENTITY]}
	var st := m.style_state
	if st.has("v3_front"):
		dest["hipf"] = [st["v3_front"], Transform3D.IDENTITY]
		dest["hipb"] = [st["v3_rear"], Transform3D.IDENTITY]
		dest["tasl"] = [(st["v3_guards"] as Array)[0], Transform3D.IDENTITY]
		dest["tasr"] = [(st["v3_guards"] as Array)[1], Transform3D.IDENTITY]
	if m.hatch_pivot:
		dest["hatch"] = [m.hatch_pivot, Transform3D(Basis(), -m._hatch_rest)]  # (where it sits shut: a sliding hatch moves its pivot)
	else:
		dest["hatch"] = [m.torso, Transform3D.IDENTITY]
	if meshes.has("hflank"):  # (the strips either side of the F-15's prow: they slide out with it (RIG_F15 "hatch_flanks" true, the Developer 2026-12-05 "the green bit slides out with the rest of the cockpit") or stay on the chest (false: the cut at the prow's own edges, as first built))
		dest["hflank"] = dest["hatch"] if bool(m.rig.get("hatch_flanks", true)) else [m.torso, Transform3D.IDENTITY]
	if m.back_door:
		dest["door"] = [m.back_door, Transform3D.IDENTITY]  # (k89_torso.py writes it about its pivot, MechModel.DOOR_PIVOT; f4_game_export.py about RIG_F4's "door")
	if m.hatch_pivot and meshes.has("hbolt"):  # (the F-4's nose's fastening bolt: it backs out before the nose slides, MechModel.set_hatch)
		if m.hatch_bolt == null:
			m.hatch_bolt = m._node(m.hatch_pivot, Vector3.ZERO)
		dest["hbolt"] = [m.hatch_bolt, Transform3D(Basis(), -m._hatch_rest)]
	if meshes.has("cabin") and m.cockpit_block != null and not m.rig.get("cockpit_hide", false):  # (a custom TSF's "cockpit": "hide": no cabin drawn)  # (the F-15's cockpit, Giovanni Rossi's Type XX: torso frame, on the block shut)
		dest["cabin"] = [m.cockpit_block, Transform3D(Basis(), -(m._cockpit + MechModel.BLOCK_SHUT))]
	if meshes.has("hrail"):  # (the rails it slides out on: torso frame, on a node of their own that slides with it)
		if m.hatch_rail == null:
			m.hatch_rail = m._node(m.torso, Vector3.ZERO)
		dest["hrail"] = [m.hatch_rail, Transform3D.IDENTITY]
	if meshes.has("pol0") and m.lift != null and m.rig.has("ladder"):  # (the F-4's boarding pole: Blender's tubes, housing and foot in place of MechModel's boxes)
		(m._items[m.lift] as Array).clear()
		dest["polh"] = [m.lift, Transform3D.IDENTITY]
		for k in m._lift_segs.size():
			(m._items[m._lift_segs[k]] as Array).clear()
			dest["pol%d" % k] = [m._lift_segs[k], Transform3D.IDENTITY]
		if m._lift_deck != null:
			(m._items[m._lift_deck] as Array).clear()
			dest["polf"] = [m._lift_deck, Transform3D.IDENTITY]
	if m.rig.has("unit_arm"):  # (the F-4's jump unit arms, each on its own node at its ball joint on the machine: they swing out)
		if not st.has("unit_arms"):
			st["unit_arms"] = [m._node(m.hips, MechModel._sx(m.rig["unit_arm"], -1.0)), m._node(m.hips, MechModel._sx(m.rig["unit_arm"], 1.0))]
		dest["uarml"] = [st["unit_arms"][0], Transform3D.IDENTITY]
		dest["uarmr"] = [st["unit_arms"][1], Transform3D.IDENTITY]
	if st.has("v3_shield"):
		_shield_mesh(m, P)
	if st.has("v3_shield_fist") and not TsfHands.has(m):  # (a model with finger hands: no rigid fist on the handle)
		# (the hand on the Type-92's handle, the Developer 2026-10-19: "hand that holds the shield seems to have
		# disappeared in both first and third person": it was the plates' stand-in box fist (fistl / fistr, 0.9 m),
		# nearly all of it inside the forearm's cuff and behind the shield's back. Now the sword's own closed fist
		# (tools/blender/v3_sword_fist.py, the size it has on the Type-79's grip), closed round the handle bar.)
		m._items[st["v3_shield_fist"]].append(["g", sword_fist(m, m.shield_side == 0), shield_fist_xf(m.shield_side), Color.WHITE, true])
	if st.has("a10_drums"):
		dest["druml"] = [st["a10_drums"][0], Transform3D.IDENTITY]
		dest["drumr"] = [st["a10_drums"][1], Transform3D.IDENTITY]
	if pads.size() == 2:
		dest["padl"] = [pads[0], Transform3D.IDENTITY]
		dest["padr"] = [pads[1], Transform3D.IDENTITY]
	for i in 2:
		var k := "l" if i == 0 else "r"
		dest["arm" + k] = [m.arms[i], Transform3D.IDENTITY]
		dest["fore" + k] = [m.forearms[i], Transform3D.IDENTITY]
		dest["thigh" + k] = [m.legs[i], Transform3D.IDENTITY]
		dest["unit" + k] = [m.units[i], Transform3D.IDENTITY]
		if meshes.has("unit" + k + "_far"):  # (the detailed unit and its plain stand-in on their own nodes: unit_lod)
			if not st.has("v3_unit_lod"):
				st["v3_unit_lod"] = [[m._node(m.units[0], Vector3.ZERO), m._node(m.units[0], Vector3.ZERO)],
					[m._node(m.units[1], Vector3.ZERO), m._node(m.units[1], Vector3.ZERO)]]
				for pair in st["v3_unit_lod"]:
					(pair[1] as Node3D).visible = false
			dest["unit" + k] = [st["v3_unit_lod"][i][0], Transform3D.IDENTITY]
			dest["unit" + k + "_far"] = [st["v3_unit_lod"][i][1], Transform3D.IDENTITY]
		dest["shin" + k] = [m.shins[i], Transform3D.IDENTITY]
		if meshes.has("kguard" + k):  # (the F-15's knee guard on a node of its own at the knee: pose_extra turns it, RIG_F15 "knee_guard")
			if not st.has("kguards"):
				st["kguards"] = [m._node(m.shins[0], Vector3.ZERO), m._node(m.shins[1], Vector3.ZERO)]
			dest["kguard" + k] = [st["kguards"][i], Transform3D.IDENTITY]
		var ff: Vector2 = m.rig.get("foot_fix", Vector2.ZERO)  # (degrees toe up about the ankle, then m down: the F-15's model has its heels raised, the Developer 2026-12-05 "feet dont appear to actually touch the floor properly")
		dest["foot" + k] = [m.feet[i], Transform3D(Basis(Vector3.RIGHT, deg_to_rad(ff.x)), Vector3(0, -ff.y, 0))]
		if BLENDER_HANDS and m.hands.size() == 2:  # (the bare hands, shown unarmed: Blender's in place of MechModel's boxes)
			(m._items[m.hands[i]] as Array).clear()
			if not TsfHands.has(m):  # (a model with finger hands: skinned, TsfHands.build below)
				dest["hand" + k] = [m.hands[i], Transform3D.IDENTITY]
				for fp: String in meshes:  # (its finger segments, exported apart for the finger skeleton: rigid on the palm as built)
					if fp.begins_with("fing" + k):
						dest[fp] = [m.hands[i], Transform3D.IDENTITY]
		if not WeaponMeshes.has_hand(Livery.gun_of(m.livery, i)):  # (this hand's own gun: list item 40)
			dest["fist" + k] = [m.forearms[i], Transform3D.IDENTITY]  # (a rifle with no hands of its own)
	if TsfHands.has(m) and m.hands.size() == 2:  # (the finger skeleton's hands: the palm and fingers posed, holding whatever the hand holds)
		TsfHands.build(m, meshes)
	if meshes.has("bdoorr"):  # (BOARDING B: the belly doors, the hoist's cable and stirrup on their own nodes, MechModel.build_belly)
		var bn: Dictionary = m.build_belly()
		for k in bn:
			dest[k] = [bn[k], Transform3D.IDENTITY]
	if meshes.has("klidr"):  # (an F-4 export from the knife assist trial: its forearms' knife casings as parts of their own, in the forearm's frame)
		dest["klidl"] = [m.forearms[0], Transform3D.IDENTITY]
		dest["klidr"] = [m.forearms[1], Transform3D.IDENTITY]
	m.style_state["v3_dest"] = dest  # (where each part's mesh hangs: the placed decals are cut from it and ride its node, TsfDecals)
	var own := TsfCustom.own_of(m.custom) if m.custom != "" else {}
	for part in meshes:
		if dest.has(part):
			if own.has(part):
				_own_part(m, part, meshes[part], own[part], dest[part])
			else:
				m._items[dest[part][0]].append(["g", meshes[part], dest[part][1], Color.WHITE, true])  # (true: the surface detail, MechV2.append_mesh)
	if meshes.has("hrail") and bool(m.rig.get("rail_stages", false)):  # (the F-15's rails as a drawer runner, the Developer 2026-12-05 "does the thing actually slide open on some kind of rail or is it hovering": a track fixed in the chest, a middle stage out half way, the rail with the prow)
		if not st.has("hrail_mid") or not is_instance_valid(st["hrail_mid"]):
			st["hrail_mid"] = m._node(m.torso, Vector3.ZERO)
		var rs: Vector3 = m.rig.get("rail_stage_step", Vector3(0, -0.04, 0.03))  # (each stage a little under and outside the one it carries, so they don't z-fight)
		m._items[st["hrail_mid"]].append(["g", meshes["hrail"], Transform3D(Basis.from_scale(Vector3(1.04, 1.0, 1.0)), rs), Color.WHITE, true])
		m._items[m.torso].append(["g", meshes["hrail"], Transform3D(Basis.from_scale(Vector3(1.08, 1.0, 1.0)), rs * 2.0), Color.WHITE, true])
	for pm: Dictionary in st.get("v3_pint", []):  # (the pintle mounts: the same meshes on each side's pivots)
		for part in pm:
			if meshes.has(part):
				m._items[pm[part]].append(["g", meshes[part], Transform3D.IDENTITY, Color.WHITE, true])


## The pintle mounts' pivots on the torso (base <- knuckle <- plate <- slide), per side.
static func build_pintles(m: MechModel) -> Array:
	if jian(m):
		return build_jian(m)  # (the F-4's own: the Jian 8's sword pylon / gun arm)
	var out := []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var pat: Vector3 = m.rig.get("pylon_at", PINT_AT)  # (a rig's own mount for the pylons' first hinge: the F-4's)
		var base := m._node(m.torso, Vector3(side * pat.x, pat.y, pat.z))
		var knuckle := m._node(base, Vector3.ZERO)
		var carrier := m._node(knuckle, PINT_KNUCKLE)  # (folds on the second hinge; the plate slides through it: k89_pintle.py)
		var plate := m._node(carrier, Vector3.ZERO)
		# (the Kagerou's telescoping rail, k89_pintle.py's "prail": raised on the plate, the slide riding it; V3's
		# slide straight on its plate)
		var k89 := MechModel.is_k89(m.style)
		var rail := m._node(plate, PINT_RAIL_K89 if k89 else Vector3.ZERO)
		rail.set_meta("rest", rail.position)
		var slide := m._node(rail, PINT_SLIDE_K89 if k89 else PINT_SLIDE)
		slide.set_meta("rest", slide.position)
		var extra := {}
		if k89:  # (the clamp posts on their turntable: k89_pintle.py's turn / postf / postr)
			var turn := m._node(slide, PINT_TURN_K89)
			extra["turn"] = turn
			extra["stagef"] = m._node(turn, Vector3(0, POST_DRUM_H, -PINT_PIN_DZ))
			extra["stager"] = m._node(turn, Vector3(0, POST_DRUM_H, PINT_PIN_DZ))
			extra["postf"] = m._node(turn, Vector3(0, PINT_SEAT_K89.y - PINT_TURN_K89.y, -PINT_PIN_DZ))
			extra["postr"] = m._node(turn, Vector3(0, PINT_SEAT_K89.y - PINT_TURN_K89.y, PINT_PIN_DZ))
			extra["headf"] = m._node(extra["postf"], Vector3(0, -0.05, 0))  # (the crossbar on its hinge: k89_pintle.py)
			extra["headr"] = m._node(extra["postr"], Vector3(0, -0.05, 0))
			extra["pins"] = m._node(slide, Vector3.ZERO)  # (the fixed pins: a pylon with no gun, pylon_modes)
			for k in ["stagef", "stager", "postf", "postr"]:
				(extra[k] as Node3D).set_meta("rest", (extra[k] as Node3D).position)
		var jl := m._node(slide, seat(m) + Vector3(-0.3, 0, 0))
		var jr := m._node(slide, seat(m) + Vector3(0.3, 0, 0))
		var d := {"base": base, "knuckle": knuckle, "carrier": carrier, "plate": plate, "prail": rail, "slide": slide, "jawl": jl, "jawr": jr}
		d.merge(extra)
		# (perf pass 2026-10-17: the rests and the clamp posts' nodes looked up once here, not per frame)
		d["prail_rest"] = rail.position
		d["slide_rest"] = slide.position
		if k89:
			d["posts"] = [[extra["postf"], (extra["postf"] as Node3D).position, extra["stagef"], (extra["stagef"] as Node3D).position, extra["headf"]],
				[extra["postr"], (extra["postr"] as Node3D).position, extra["stager"], (extra["stager"] as Node3D).position, extra["headr"]]]
			d["small"] = [extra["stagef"], extra["stager"], extra["postf"], extra["postr"]]  # (hidden far off: under a pixel)
			d["post_key"] = Vector3.INF
		out.append(d)
	return out


## The F-4's pylons (the Developer 2026-11-11, agreed on Blender renders): EXcaliburK117's Jian 8's, tools/blender/f4_jian_pylons.py
## -> ASSETS "f4" "pintle" (f4_pylons.glb: "<part><side>_<colour>", each part about its pivot) and JIAN_JSON (the pivots and the
## gun arm's deployed solve, each kind on its own side; the other side mirrored). Two kinds, the load picking one a side
## (jian_kinds), each on either side:
## SWORD PYLON: a bracket in the back slot, a link on the hinge P1, the plate and clamps on P2. One 90 degree step on P1 takes the
## Type-79 from hilt-up on the back to lying over the shoulder, grip forward, for the hand (SwordMoves' draw: jian_take).
## GUN ARM (the "gun sweeper": two hand guns and two of these, four forward guns): a V of two telescoping links folded tight against
## the back (the Developer: "a V shaped arm segment as per the reference art ... to explain how it can kinda unfold") carrying the
## hand Type 87 (the Developer 2026-11-11: "seat the type 87 gun in the pylon, since its what the main hands hold"; the 87-P
## mothballed, a top-mounted firing variant to come), hung muzzle down on its side. Two layouts, the livery's "sweep" (jian_mode): "forward", the gun swung out, lined up
## level behind the gap between the arm and the hull, then run straight forward along its bore into it ("like a needle through a
## hole"), close in by the hull below the shoulder; "overhead", the same over the shoulder block. Out, it lays on the aim within
## JIAN_AIM (the forward's narrow: the arm and the hull either side), the plate swivelling on the arm's end knuckle (C) with the
## gun and its jaws (pose_t87). pose_t87 / t87_muzzle as any pylon 87-P.
## The shared pylon code takes a side by its pm "jian" ("sword" / "gun"): build_pylon_sword / _t87, pose_pintle, pose_t87.
const JIAN_JSON := "res://assets/tsf/f4/f4_pylons.json"
const JIAN_AIM := {"fwd": Vector3(15.0, -20.0, 20.0), "over": Vector3(18.0, -20.0, 20.0)}  # mode: the aim's arc about level (the machine's), deg yaw either side, pitch down, up
const JIAN_PLATE_MAX := 32.0  # deg the plate swivels off its deployed lie on the arm's end knuckle, at most
const JIAN_GUN_AT := Vector3(0.0, -2.1 * 0.62 - 0.3, -3.15 * 0.62)  # the hand Type 87 in the gun arm's yoke: where the Jian's own gun sat, the same way up, its receiver's and stock's top in the jaws (tools/blender/f4_jian_pylons.py JIAN_GUN_AT)
const JIAN_LEVEL_MAX := 30.0  # deg of the body's lean the plate takes back out (the rest is the aim's)
static var _jp := {}
static var _aim_log := -1
static var _lay_yoke := false


static func jian(m: MechModel) -> bool:
	return asset(m, "pylons") == "jian"


static func jian_data() -> Dictionary:
	if _jp.is_empty() and FileAccess.file_exists(JIAN_JSON):
		var d = JSON.parse_string(FileAccess.get_file_as_string(JIAN_JSON))
		if d is Dictionary:
			var src := {"sword": d["sword"], "gun": d["gun"]}
			for mk in (d.get("modes", {}) as Dictionary):
				src["mode_" + String(mk)] = d["modes"][mk]
			for k: String in src:
				var o := {}
				for f in (src[k] as Dictionary):
					var v = src[k][f]
					if v is Array and (v as Array).size() == 3 and (v[0] is float or v[0] is int):
						o[f] = Vector3(v[0], v[1], v[2])
					elif v is Array and (v as Array).size() == 4:
						o[f] = Quaternion(v[0], v[1], v[2], v[3])
					elif v is Array and not (v as Array).is_empty() and v[0] is Array:  # (a basis' columns)
						o[f] = (v as Array).map(func(c): return Vector3(c[0], c[1], c[2]))
					else:
						o[f] = v
				_jp[k] = o
	return _jp


## The gun arms' layout: the livery's "sweep" ("forward" / "overhead"), as JSON's modes ("fwd" / "over").
## A two-handed gun in the hands (the Type 87 Support) takes them overhead whatever's set: forward, they'd clip through its arms and gun (the
## Developer 2026-11-12). Not in the Pose Lab or the Cockpit Poser (livery "sweep_free", the Developer 2026-11-14: "revert that just for pose
## studio so I can try and experiment"): there the layout is what's picked.
static func jian_mode(m: MechModel) -> String:
	if WeaponMeshes.two_handed(String(m.livery.get("rifle", RIFLE))) and not bool(m.livery.get("sweep_free", false)):
		return "over"
	return "over" if String(m.livery.get("sweep", "forward")) == "overhead" else "fwd"


## Each side's kind for the load (left, right): a gun arm where build_v3 seats a pylon gun, a sword pylon elsewhere (with its Type-79
## or bare).
## An EMPTY pylon is a gun arm with nothing in its yoke (the Developer 2026-11-16: a hand's rifle can be holstered onto it, pylon_swap),
## a bare sword pylon only where nothing can ride it (the A-10, the F-16, a rig with no pylons: racks).
static func jian_kinds(m: MechModel) -> Array:
	var sd := Livery.pylon_sides(String(m.livery.get("pintle", "")))  # (each pylon on its own: Livery.pylon_sides)
	var gun := ["t87", "ac57", "none"] if racks(m) else ["t87", "ac57"]
	return ["gun" if sd[0] in gun else "sword", "gun" if sd[1] in gun else "sword"]


## THE PYLON HOLSTER (the Developer 2026-11-16: "if I have an empty pintle, but a gun in my hand e.g. type 87, pressing holster will store
## it on the empty pintle ... and same if a gun is in a pintle mount, and a hand is empty, we can unholster to that hand to pick up the
## gun, removing it from the pintle"): this machine's pylons can take a hand's rifle. Every EMPTY pylon carries a hidden gun in its yoke
## from the build (v3_t87_dormant), shown when a rifle's racked there; a pylon gun taken into a hand goes back to hidden.
static func racks(m: MechModel) -> bool:
	return not (m.style in ["a10", "a10k", "j16"]) and not bool(m.rig.get("no_pintles", false))


static func build_jian(m: MechModel) -> Array:
	var out := []
	var jd := jian_data()
	if jd.is_empty():
		return out
	var kinds := jian_kinds(m)
	for i in 2:
		var s := "l" if i == 0 else "r"
		var kind: String = kinds[i]
		var J: Dictionary = jd[kind]
		var mir: bool = int(J["side"]) != (-1 if i == 0 else 1)
		var mv := func(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, v.z) if mir else v
		var mq := func(q: Quaternion) -> Quaternion: return Quaternion(q.x, -q.y, -q.z, q.w) if mir else q
		var sd := -1.0 if i == 0 else 1.0
		var sh: Vector3 = m.rig.get("jian_shift", Vector3.ZERO)  # (another machine's back: the F-16's, RIG_F16)
		for ja in OS.get_cmdline_user_args():  # (tests: --jianshift=x,y,z, trying a place for the pylons on a back)
			if ja.begins_with("--jianshift="):
				var jp := ja.substr(12).split_floats(",")
				if jp.size() == 3:
					sh = Vector3(jp[0], jp[1], jp[2])
		if kind == "sword":
			sh += m.rig.get("sword_shift", Vector3.ZERO)  # (a custom machine's sword pylon moved on its own: TsfCustom, the TSF BUILDER)
		var mp := func(v: Vector3) -> Vector3: return mv.call(v) + Vector3(sh.x * sd, sh.y, sh.z)
		var mdv: Vector3 = (m.rig.get("jian_modes", {}) as Dictionary).get(jian_mode(m), Vector3.ZERO)
		var mdx := Vector3(mdv.x * sd, mdv.y, mdv.z)
		var pm := {"jian": kind}
		if kind == "sword":
			var p1: Vector3 = mp.call(J["p1"])
			var base := m._node(m.torso, p1)
			var link := m._node(base, Vector3.ZERO)
			var plate := m._node(link, mp.call(J["p2"]) - p1)
			var sb: Array = J["sword_basis"]
			pm.merge({"base": base, "link": link, "slide": plate, "swbase" + s: base, "swlink" + s: link, "swplate" + s: plate,
				"sword_xf": Transform3D(Basis(sb[0], sb[1], sb[2]), mv.call(J["sword_pos"]) - (sb[1] as Vector3) * JIAN_SWORD_OUT + JIAN_SWORD_NUDGE)})
		else:
			var md: Dictionary = jd.get("mode_" + jian_mode(m), {})
			var a: Vector3 = mp.call(J["a"])
			var b: Vector3 = mp.call(J["b"])
			var c: Vector3 = mp.call(J["c"])
			var base := m._node(m.torso, a)
			var l1 := m._node(base, Vector3.ZERO)
			var l1m := m._node(l1, Vector3.ZERO)
			var l1i := m._node(l1, Vector3.ZERO)
			var l2 := m._node(l1i, b - a)  # (link 2 rides link 1's inner stage: carried out by its run)
			var l2m := m._node(l2, Vector3.ZERO)
			var l2i := m._node(l2, Vector3.ZERO)
			var plate := m._node(l2i, c - b)
			pm.merge({"base": base, "l1": l1, "l1m": l1m, "l1i": l1i, "l2": l2, "l2m": l2m, "l2i": l2i, "slide": plate,
				"gabase" + s: base, "galink1o" + s: l1, "galink1m" + s: l1m, "galink1i" + s: l1i, "galink2o" + s: l2,
				"galink2m" + s: l2m, "galink2i" + s: l2i, "gaplate" + s: plate,
				"u1": mv.call(J["u1"]), "u2": mv.call(J["u2"]), "ext1": md["ext1"], "ext2": md["ext2"],
				"qp": mq.call(md.get("plate", J["plate"])), "yoke_q": mq.call(J["yoke"]), "yoke_at": mp.call(J["h"]) - c, "side": s,
				"mode": jian_mode(m), "a": a, "la": float(md["la"]), "lb": float(md["lb"]), "hint": mv.call(J["hint"]),
				"pre": mp.call(md["pre"]) + mdx, "ct": mp.call(md["ct"]) + mdx, "needle_at": float(J.get("needle_at", 0.55))})
			pm["ns"] = (pm["u1"] as Vector3).cross(pm["u2"]).normalized()  # (from the side's own links: a mirrored side's turns mirrored)
			var mo: Dictionary = jd.get("mode_over", {})
			if not mo.is_empty():  # (THE PYLON HOLSTER's swing over the shoulder, whatever the layout: the overhead's place and links, rack_deploy)
				var mov: Vector3 = (m.rig.get("jian_modes", {}) as Dictionary).get("over", Vector3.ZERO)
				var mox := Vector3(mov.x * sd, mov.y, mov.z)
				pm["over"] = {"ct": mp.call(mo["ct"]) + mox, "pre": mp.call(mo["pre"]) + mox, "la": float(mo["la"]), "lb": float(mo["lb"]),
					"ext1": mo["ext1"], "ext2": mo["ext2"]}
			pm["qf"] = _jian_solve(pm, pm["ct"])  # (the overhead's links at their place)
			var lq := _jian_solve(pm, pm["pre"])
			pm["q1"] = lq[0]
			pm["q2"] = lq[1]
		out.append(pm)
	return out


## Where the right hand closes on the Type-79 presented on the F-4's right sword pylon (torso frame): SwordMoves' TAKE for it (the
## left's mirrored there, as the Kagerou's).
static func jian_take(m: MechModel = null) -> Vector3:
	var J: Dictionary = jian_data().get("sword", {})
	if J.is_empty():
		return SwordMoves.TAKE["f"]
	var r := Basis(Vector3.RIGHT, deg_to_rad(JIAN_HINGE_DEG))
	var p1: Vector3 = (J["p1"] as Vector3) + ((m.rig.get("jian_shift", Vector3.ZERO) as Vector3) + (m.rig.get("sword_shift", Vector3.ZERO) as Vector3) if m != null else Vector3.ZERO)
	var o: Vector3 = p1 + r * ((J["p2"] as Vector3) - p1 + JIAN_PLATE_RUN + (J["sword_pos"] as Vector3) - ((J["sword_basis"] as Array)[1] as Vector3) * JIAN_SWORD_OUT + JIAN_SWORD_NUDGE)
	o += Vector3(0.0, 0.0, -JIAN_SLIDE)  # (taken at the slide's end: run forward past the shoulder, _pose_jian_sword)
	return o + r * ((J["sword_basis"] as Array)[1] as Vector3) * SWORD_UP * sword_scale  # (the fist up the grip toward the guard)


## Side i's sword pylon for deploy t (SwordMoves' pylon value: STOW_RAISE stowed, 1 presented): its one step on P1. Bare (no
## Type-79 on it), it stays stowed whatever the gun pylons do.
## present (SwordMoves' slide 0..1): the second stage, once it's turned over, the whole arm run JIAN_SLIDE m straight forward,
## the hilt out past the shoulder to the hand (the Developer 2026-11-11: "when the pylon arm has moved 90 degrees ... a second
## stage where it then slides forward"); back again before it folds down.
## (the Developer 2026-11-19: "the grey mount comes completely off the pylon base"; "try just moving the blade up so the hilt sticks
## high see if thats enough for a reach ... then we can adjust the hinge if need be": no slide; the Type-79 sits JIAN_SWORD_OUT
## further out its clamps, hilt-ward, along its blade, the hilt where the slide used to run it. Stowed, the hilt stands that much higher.)
const JIAN_SLIDE := 0.0
const JIAN_SWORD_OUT := 2.2
## The Developer's Pose Lab saves 2026-11-19 14-45/14-47 ("sword clamp pose", "its almost placed in hand should be enough for you
## to finish"): the hinge turned 85 degrees, not the Jian's 90; presenting, the clamp plate runs JIAN_PLATE_RUN along the link (its
## frame: forward once turned over), the link staying on its base; the Type-79 JIAN_SWORD_NUDGE on the plate (its frame) from before.
const JIAN_HINGE_DEG := -85.0
const JIAN_PLATE_RUN := Vector3(0.0, 1.29, -0.14)
const JIAN_SWORD_NUDGE := Vector3(0.0, -1.59, 0.62)
static func _pose_jian_sword(m: MechModel, pm: Dictionary, t: float, present := 0.0) -> void:
	var f := 0.0
	var lk := pm["link"] as Node3D
	if not pm.has("link_p0"):
		pm["link_p0"] = lk.position
	var sl := 0.0
	if pm.has("sword"):
		f = smoothstep(0.0, 1.0, clampf((t - SwordMoves.STOW_RAISE) / (1.0 - SwordMoves.STOW_RAISE), 0.0, 1.0))
		sl = smoothstep(0.0, 1.0, clampf(present, 0.0, 1.0))
	lk.basis = Basis(Vector3.RIGHT, deg_to_rad(JIAN_HINGE_DEG) * f)
	var pl := pm["slide"] as Node3D
	if not pm.has("plate_p0"):
		pm["plate_p0"] = pl.position
	pl.position = (pm["plate_p0"] as Vector3) + JIAN_PLATE_RUN * sl
	lk.position = (pm["link_p0"] as Vector3) + Vector3(0.0, 0.0, -JIAN_SLIDE * sl)


## The links' turns (link 1 in the torso's frame, link 2 in link 1's) putting the plate's pivot at T, the links at full length, the
## elbow bowed out and back (tools/blender/f4_jian_pylons.py solve(): the same).
static func _jian_solve(pm: Dictionary, t: Vector3) -> Array:
	var a: Vector3 = pm["a"]
	var la: float = pm["la"]
	var lb: float = pm["lb"]
	var hint: Vector3 = pm["hint"]
	var u1: Vector3 = pm["u1"]
	var u2: Vector3 = pm["u2"]
	var ns: Vector3 = pm["ns"]
	var dd := maxf((t - a).length(), 0.001)
	var nh := (t - a) / dd
	var w := (hint - nh * hint.dot(nh)).normalized()
	var ca := clampf((la * la + dd * dd - lb * lb) / (2.0 * la * dd), -1.0, 1.0)
	var bd := a + nh * (la * ca) + w * (la * sqrt(maxf(0.0, 1.0 - ca * ca)))
	var d1 := (bd - a).normalized()
	var d2 := (t - bd).normalized()
	var nd := d1.cross(d2).normalized()
	var r1 := Basis(d1, nd, d1.cross(nd)) * Basis(u1, ns, u1.cross(ns)).transposed()
	var r2 := r1.transposed() * Basis(d2, nd, d2.cross(nd)) * Basis(u2, ns, u2.cross(ns)).transposed()
	return [r1.get_rotation_quaternion(), r2.get_rotation_quaternion()]


## The gun arm for deploy d: to needle_at the links swing the V out (their turn) and telescope (their run), the plate pitching and
## rolling the gun upright, level, forward (held so in the torso's frame as the links turn, so it never swings through the back),
## lined up behind its place; then the arm (solved each frame) runs it straight forward along its bore into place. The body's lean
## taken back out.
## The overhead's beats (tools/blender/f4_jian_pylons.py OVER_*): the whole arm's one 90 degree step back about its root, as the
## sword pylon's (the gun level behind the head, muzzle back, upside down); then the arm opens and extends UP, JIAN_OVER_HIGH above
## its place, the gun turning 180 degrees about the vertical up there, clear of the shoulder and the head, to point forward; then it
## comes down forward onto its place over the shoulder, upside down on its clamp: "the top pintle mode" (the Developer 2026-11-11,
## "the least complicated way to deploy it"; "more of an up and over rather than swing around", so it never clips the shoulder).
const JIAN_OVER_STEP := 0.35
const JIAN_OVER_RISE := 0.65  # (up at JIAN_OVER_HIGH)
const JIAN_OVER_YAW := Vector2(0.5, 0.82)
const JIAN_OVER_SETTLE := 0.8  # (from here down onto its place)
const JIAN_OVER_HIGH := Vector3(0.0, 1.35, 0.25)  # m above (and behind) its place the arm lifts the gun to turn it


static func _pose_jian_arm(m: MechModel, pm: Dictionary, d: float) -> void:
	if pm.get("mode", "") == "over":
		_pose_jian_over(m, pm, d)
		return
	var na: float = pm["needle_at"]
	var e_rot := smoothstep(0.0, na, d)
	var e_tel := smoothstep(0.12, na, d)
	var e_pl := smoothstep(0.2, na, d)
	var e_n := smoothstep(na, 1.0, d)
	var q1: Quaternion
	var q2: Quaternion
	var po := _jian_posed(m, pm, String(pm.get("mode", "")))
	var ew := smoothstep(0.0, 1.0, d)
	if not po.is_empty():  # (a layout posed on this machine (JIAN_OWN): straight from stowed to it as the links run out, not the solved run in)
		q1 = Quaternion.IDENTITY.slerp(po[0], ew)
		q2 = Quaternion.IDENTITY.slerp(po[1], ew)
	elif e_n > 0.0:
		var lq := _jian_solve(pm, (pm["pre"] as Vector3).lerp(pm["ct"], e_n))
		q1 = lq[0]
		q2 = lq[1]
	else:
		q1 = Quaternion.IDENTITY.slerp(pm["q1"], e_rot)
		q2 = Quaternion.IDENTITY.slerp(pm["q2"], e_rot)
	var ext1: Vector3 = pm["ext1"]  # (each stage's run fully out: the outer's 0, the middle's, the inner's)
	var ext2: Vector3 = pm["ext2"]
	(pm["l1"] as Node3D).basis = Basis(q1)
	(pm["l1m"] as Node3D).position = (pm["u1"] as Vector3) * (ext1.y * e_tel)
	(pm["l1i"] as Node3D).position = (pm["u1"] as Vector3) * (ext1.z * e_tel)
	(pm["l2"] as Node3D).basis = Basis(q2)
	(pm["l2m"] as Node3D).position = (pm["u2"] as Vector3) * (ext2.y * e_tel)
	(pm["l2i"] as Node3D).position = (pm["u2"] as Vector3) * (ext2.z * e_tel)
	var lv := deg_to_rad(clampf(m.pyl_level, -10.0, JIAN_LEVEL_MAX)) * smoothstep(na, 1.0, d)
	var pw := Quaternion(Vector3.RIGHT, lv) * Quaternion.IDENTITY.slerp(pm["qp"], e_pl)
	if not po.is_empty():  # (the plate to its posed lie on the elbow, the level on top as the solved one's)
		var qa: Quaternion = po[0] * po[1]
		(pm["slide"] as Node3D).basis = Basis(Quaternion.IDENTITY.slerp(qa.inverse() * Quaternion(Vector3.RIGHT, lv) * qa * po[2], ew))
		return
	(pm["slide"] as Node3D).basis = Basis((q1 * q2).inverse() * pw)


## PINTLE AUTO's layouts for the F-4's gun arms (the Developer's Pose Lab saves 2026-11-17: SIDE 10-07-31 "pintles deployed sideways",
## REAR 10-05-00 "pintles deployed firing behind", redone 2026-11-18 22-12-29), each posed from the overhead layout: the arm's root (l1) and elbow (l2) turns, degrees
## (Basis.from_euler, YXZ), [its left, its right]. The plate keeps its overhead lie on the elbow (JIAN_OVER_HOME's turns are the overhead's,
## the plate's own taken from them), so the gun goes round with the arm; it lays on its target by the plate's swivel (pose_t87).
## A layout's "plate" (its rest turn on the elbow, as posed) overrides that (the Developer 2026-11-18, REAR: "angle should be saved as well").
const JIAN_SLOTS := {
	"side": {"l1": [Vector3(-38.69, -140.03, 111.47), Vector3(-45.88, 150.29, -112.47)], "l2": [Vector3(71.16, 164.2, -154.82), Vector3(65.96, -149.17, 157.64)]},
	"rear": {"l1": [Vector3(-23.6, -154.3, 38.34), Vector3(-23.6, 154.3, -38.34)], "l2": [Vector3(-63.33, -92.77, 59.21), Vector3(-63.33, 92.77, -59.21)],
		"plate": [Vector3(-14.6, 72.41, 172.03), Vector3(-14.6, -72.41, -172.03)]},  # (redone 2026-11-18_22-12-29: its left as posed, its right mirrored, the Developer: "mirror the lefts offsets for right")
}
const JIAN_OVER_HOME := {"l1": [Vector3(-19.95, -133.01, 89.32), Vector3(-19.95, 133.01, -89.32)], "l2": [Vector3(20.13, -0.01, -0.05), Vector3(20.13, 0.01, 0.05)]}
## A machine's own gun arm layouts, over the F-4's (JIAN_SLOTS, JIAN_OVER_HOME and the solved forward / overhead places): the
## Developer's Pose Lab saves on the F-15 2026-12-05 ("done pylon forward position for kagerou" 20-26-33 on its right; "overhead"
## 20-27-45, "overhead side" 20-28-52, "overhead rear" 20-30-01 on its left; each side's other mirrored: "one side so the other
## could be mirrored"). The same keys as JIAN_SLOTS, each with its "plate". "fwd" / "over": the deploy ends there (_jian_posed);
## "over" is also PINTLE AUTO's home on the row.
const JIAN_OWN := {"f15": {
	"fwd": {"l1": [Vector3(15.03, -8.6, -108.16), Vector3(15.03, 8.6, 108.16)], "l2": [Vector3(-27.8, 27.21, -63.75), Vector3(-27.8, -27.21, 63.75)],
		"plate": [Vector3(-42.76, 31.2, 157.04), Vector3(-42.76, -31.2, -157.04)]},
	"over": {"l1": [Vector3(-77.29, -164.65, 121.02), Vector3(-77.29, 164.65, -121.02)], "l2": [Vector3(34.78, -46.01, -1.82), Vector3(34.78, 46.01, 1.82)],
		"plate": [Vector3(-13.91, 58.45, -166.0), Vector3(-13.91, -58.45, 166.0)]},
	"side": {"l1": [Vector3(-53.88, 118.45, -125.89), Vector3(-53.88, -118.45, 125.89)], "l2": [Vector3(77.51, 149.32, -177.98), Vector3(77.51, -149.32, 177.98)],
		"plate": [Vector3(-74.86, -19.03, -72.21), Vector3(-74.86, 19.03, 72.21)]},
	"rear": {"l1": [Vector3(-54.56, -99.68, 32.28), Vector3(-54.56, 99.68, -32.28)], "l2": [Vector3(-51.33, 53.3, -105.09), Vector3(-51.33, -53.3, 105.09)],
		"plate": [Vector3(16.66, 26.77, 149.53), Vector3(16.66, -26.77, -149.53)]},
}}
## The Developer's save 2026-12-05_20-22-08 on the F-15, "kagerou arm moved out for forward pylon depoy": with its gun arms
## deployed forward, each upper arm swung out and the wrist turned back to keep the gun ahead (local turns, deg, its right's; the
## left's mirrored). The pauldron follows the arm by itself (pose_extra: its +4 degrees is what he set). jian_arm_out.
const JIAN_ARM_OUT := {"f15": {"arm": Vector3(-0.41, 2.33, 19.85), "hand": Vector3(0.0, 0.0, -20.0)}}


## Layout `name`'s table for this machine: its own (JIAN_OWN), else the F-4's ({} if none).
static func _jian_tab(m: MechModel, name: String) -> Dictionary:
	var own: Dictionary = JIAN_OWN.get(m.style, {}) if m != null else {}
	if own.has(name):
		return own[name]
	return JIAN_OVER_HOME if name == "over" else JIAN_SLOTS.get(name, {})


## The deploy's end posed on this machine for side pm's layout `mode` ("fwd" / "over"): [root turn, elbow turn, plate on the elbow],
## or [] (the solved place, the F-4's way).
static func _jian_posed(m: MechModel, pm: Dictionary, mode: String) -> Array:
	var own: Dictionary = JIAN_OWN.get(m.style, {})
	if not own.has(mode):
		return []
	var s: Dictionary = own[mode]
	var i := 0 if String(pm.get("side", "r")) == "l" else 1
	return [_qd(s["l1"][i]), _qd(s["l2"][i]), _qd(s["plate"][i])]


## MechModel._pose, after the arms (before the pauldrons follow them): JIAN_ARM_OUT laid on each arm whose gun arm is deployed forward,
## as far as it's out (all the way by a third of its travel, so the arm's clear before the gun comes through) and not swung away to a
## PINTLE AUTO layout. Undone at the next pose's start with the pose fixes (PoseOffsets.restore).
static func jian_arm_out(m: MechModel) -> void:
	var ao: Dictionary = JIAN_ARM_OUT.get(m.style, {})
	if ao.is_empty() or m.pintle_deploy.x <= 0.0:
		return
	var pms: Array = m.style_state.get("v3_pint", [])
	var d := clampf(m.servo_ease(m.pintle_deploy.x), 0.0, 1.0)
	for i in mini(pms.size(), mini(m.arms.size(), m.rifles.size())):
		var pm: Dictionary = pms[i]
		if not pm.has("l1") or String(pm.get("mode", "")) != "fwd":
			continue
		var w := smoothstep(0.0, 0.33, d) * (1.0 - smoothstep(0.0, 1.0, clampf(m.pyl_slot_k[i], 0.0, 1.0)))
		if w <= 0.0:
			continue
		var mir := Vector3(1, -1, -1) if i == 0 else Vector3.ONE
		for part in [["arm", m.arms[i]], ["hand", m.rifles[i]]]:
			var n: Node3D = part[1]
			if n == null:
				continue
			m._poff_undo.append([n, n.transform])
			n.basis = n.basis * Basis(Quaternion.IDENTITY.slerp(_qd((ao[part[0]] as Vector3) * mir), w))
const JIAN_SLOT_T := 0.7  # s to swing from its own layout to a PINTLE AUTO one (and as long back)
const JIAN_SLOT_MARGIN := 4.0  # deg inside JIAN_PLATE_MAX a target must lie of a layout's bore for it to be that layout's


static func _qd(v: Vector3) -> Quaternion:
	return Basis.from_euler(v * (PI / 180.0)).get_rotation_quaternion()


## The layouts in a row, the arm able to stop anywhere along it (u: 0 the overhead, 1 SIDE, 2 SIDE turned back, 3 REAR; between,
## the turns slerped), so its guns cover the whole way round, not three cones with gaps between (SIDE bears 92 degrees off the nose,
## REAR straight back: each only JIAN_PLATE_MAX about that). "sideback" is SIDE swung JIAN_SIDEBACK further back about the upright
## through the arm's root: slerped straight from SIDE to REAR the gun dipped 50 degrees at the ground half way.
## "swing" (the Developer 2026-11-17: "you can add an interim swing pose and ill adjust if it clips") sits between the overhead and SIDE:
## every swing out of the gun's own layout goes by way of it (home -> swing -> where it's wanted, _jian_slot), and the row passes
## through it, so the arm doesn't cut straight from forward to the side through the shoulder. Interim: half way from the overhead
## to SIDE until JIAN_SLOTS has a posed "swing" (Pose Lab: DEPLOYED: SWING).
const JIAN_CHAIN := ["over", "swing", "side", "sideback", "rear"]
const JIAN_U_REAR_GAP := Vector2(3.0, 4.0)
## The interim swing pose's root turn, deg (x, y, z about the arm root's parent, y and z mirrored for the left), and how far from the
## overhead to SIDE it's slerped (w). Tests: --jian-swing=x,y,z,w.
static var JIAN_SWING_LIFT := _swing_arg(Vector4(80.0, 0.0, 0.0, 0.5))  # (80 up: the least the --pylclipall sweep touched of the shoulder block, 2026-11-17)
static func _swing_arg(d: Vector4) -> Vector4:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jian-swing="):
			var v := a.substr(13).split(",")
			if v.size() == 4:
				return Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	return d  # (u between SIDE turned back and REAR: passed through, never stopped in)
const JIAN_SIDEBACK := 42.0  # deg
const JIAN_U_STEP := 0.125  # auto_slot_for's search along the row
const AUTO_HOME := -1.0  # (a pylon's slot: its own layout)
const AUTO_NONE := -2.0  # (none bears)


static func _slot_turns(m: MechModel, i: int, name: String) -> Array:
	if name == "swing" and _jian_tab(m, "swing").is_empty():
		var ov := _slot_turns(m, i, "over")
		var sw := _slot_turns(m, i, "side")
		var q0 := (ov[0] as Quaternion).slerp(sw[0], JIAN_SWING_LIFT.w)
		var mir := -1.0 if i == 0 else 1.0
		var lift := Quaternion.from_euler(Vector3(JIAN_SWING_LIFT.x, JIAN_SWING_LIFT.y * mir, JIAN_SWING_LIFT.z * mir) * (PI / 180.0))
		return [lift * q0, (ov[1] as Quaternion).slerp(sw[1], JIAN_SWING_LIFT.w)]
	if name == "sideback":
		var sd := _slot_turns(m, i, "side")
		return [Quaternion(Vector3.UP, deg_to_rad(JIAN_SIDEBACK * (1.0 if i == 0 else -1.0))) * (sd[0] as Quaternion), sd[1]]
	var s := _jian_tab(m, name)
	return [_qd(s["l1"][i]), _qd(s["l2"][i])]


## The turns at u along JIAN_CHAIN for side i: [the root's, the elbow's, the plate's on the elbow].
static func jian_slot_pose(m: MechModel, i: int, u: float) -> Array:
	var uu := clampf(u, 0.0, float(JIAN_CHAIN.size() - 1))
	var a := mini(int(floor(uu)), JIAN_CHAIN.size() - 2)
	var f := uu - float(a)
	var ta := _slot_turns(m, i, JIAN_CHAIN[a])
	var tb := _slot_turns(m, i, JIAN_CHAIN[a + 1])
	return [(ta[0] as Quaternion).slerp(tb[0], f), (ta[1] as Quaternion).slerp(tb[1], f),
		_slot_plate_at(m, i, JIAN_CHAIN[a]).slerp(_slot_plate_at(m, i, JIAN_CHAIN[a + 1]), f)]


## The plate's turn on the elbow in layout `name`: its posed one if saved, else the overhead's lie ("sideback": SIDE's).
static func _slot_plate_at(m: MechModel, i: int, name: String) -> Quaternion:
	if name == "over":
		return _slot_plate(m, i)
	var s := _jian_tab(m, "side" if name == "sideback" else name)
	return _qd(s["plate"][i]) if s.has("plate") else _slot_plate(m, i)


## The plate's turn on the elbow in every PINTLE AUTO layout: the overhead's (_pose_jian_over).
static func _slot_plate(m: MechModel, i: int) -> Quaternion:
	var out := -1.0 if i == 0 else 1.0
	var lv := deg_to_rad(clampf(m.pyl_level, -10.0, JIAN_LEVEL_MAX))
	var ov := _jian_tab(m, "over")
	var qa := _qd(ov["l1"][i]) * _qd(ov["l2"][i])
	if ov.has("plate"):  # (posed on this machine: that lie, the level on top)
		return qa.inverse() * Quaternion(Vector3.RIGHT, lv) * qa * _qd(ov["plate"][i])
	var pw := Quaternion(Vector3.RIGHT, lv) * Quaternion(Vector3.UP, out * PI) * Quaternion(Vector3.RIGHT, deg_to_rad(-90.0))
	return qa.inverse() * pw


## Where side i's gun points at u along the row, unlaid (world direction): the centre of what it covers there.
static func jian_slot_dir(m: MechModel, i: int, u: float) -> Vector3:
	var jpm: Dictionary = (m.style_state.get("v3_pint", [{}, {}]) as Array)[i]
	var q: Array = jian_slot_pose(m, i, u)
	var yq: Quaternion = jpm.get("yoke_q", Quaternion.IDENTITY)
	return (m.torso.global_basis.orthonormalized() * Basis((q[0] as Quaternion) * (q[1] as Quaternion) * (q[2] as Quaternion) * yq) * Vector3.FORWARD).normalized()


## PINTLE AUTO's home for side i's gun arm (the Developer 2026-11-17: "auto firing can be done first person cockpit using the overhead
## view"): the overhead layout, u 0 on the row, for the forward layout's arms (its own for the overhead's, AUTO_HOME).
static func auto_home(m: MechModel, i: int) -> float:
	var pints: Array = m.style_state.get("v3_pint", [])
	var jpm: Dictionary = pints[i] if i < pints.size() else {}
	return 0.0 if jpm.has("l1") and String(jpm.get("mode", "")) == "fwd" else AUTO_HOME


## PINTLE AUTO: can side i's gun bear on world direction `dir`, and from where: AUTO_HOME its own layout, u along JIAN_CHAIN
## (`prefer` while it bears, so a held target isn't swung about; else where it's nearest the arc's middle), or AUTO_NONE.
static func auto_slot_for(m: MechModel, i: int, dir: Vector3, prefer := AUTO_HOME) -> float:
	var mb := m.global_basis.orthonormalized() * m.lean_comp.inverse()
	var l := (mb.inverse() * dir).normalized()
	var yaw := rad_to_deg(atan2(-l.x, -l.z))
	var pitch := rad_to_deg(asin(clampf(l.y, -1.0, 1.0)))
	var pints: Array = m.style_state.get("v3_pint", [])
	var jpm: Dictionary = pints[i] if i < pints.size() else {}
	if not jpm.has("l1"):  # (another machine's pylon guns: their own yoke's arc, forward only)
		return AUTO_HOME if absf(yaw) <= PYLON_T87_YAW and pitch >= PYLON_T87_PITCH.x and pitch <= PYLON_T87_PITCH.y else AUTO_NONE
	var lim: Vector3 = JIAN_AIM.get(String(jpm.get("mode", "over")), JIAN_AIM["over"])
	if auto_home(m, i) == AUTO_HOME and absf(yaw) <= lim.x and pitch >= lim.y and pitch <= lim.z:
		return AUTO_HOME
	var best := AUTO_NONE
	var bd := INF
	var reach := deg_to_rad(JIAN_PLATE_MAX - JIAN_SLOT_MARGIN)
	# (where it is, while that still bears: the arm stays put and the gun's lay follows the target round in its arc, firing. At
	# speed, each target runs round past the side, and moving the arm a step after it each scan held the gun off it: --pintleautolog
	# 2026-11-17. Moved, it goes where the target is nearest the middle of the arc, to keep it longest)
	if prefer >= 0.0 and dir.angle_to(jian_slot_dir(m, i, prefer)) <= reach:
		return prefer
	var n := int(round(float(JIAN_CHAIN.size() - 1) / JIAN_U_STEP))
	for k in n + 1:
		var u := float(k) * JIAN_U_STEP
		if u > JIAN_U_REAR_GAP.x and u < JIAN_U_REAR_GAP.y:
			continue  # (between SIDE turned back and REAR the gun dips at the ground on the way: passed through, never stopped in)
		var a := dir.angle_to(jian_slot_dir(m, i, u))
		if a > reach:
			continue
		if a < bd:
			bd = a
			best = u
	return best


## Each tick after the arm's own pose: toward where PINTLE AUTO wants it (m.pyl_slot: AUTO_HOME, or u along JIAN_CHAIN). Out of its
## own layout onto the row and back (k, JIAN_SLOT_T each way), along the row at a layout a JIAN_SLOT_T; only once it's fully out.
## From the forward layout (PINTLE AUTO works it from the overhead, auto_home) the arm folds back in the way it came out and goes up
## over the shoulder the overhead's way (_jian_fold_over), JIAN_FOLD_T; then along the row. Straight there, or by the swing pose, the
## gun cut through the right forearm, the hand gun and the shoulder block (--pylclipall, 2026-11-17).
const JIAN_FOLD_T := 1.4


static func _jian_slot(m: MechModel, i: int, pm: Dictionary, dd: float, dt: float) -> void:
	var raw: float = m.pyl_slot[i]
	var want: float = raw if dd >= 0.98 else AUTO_HOME
	var k := m.pyl_slot_k[i]
	var fwd := String(pm.get("mode", "")) == "fwd"
	var kt := JIAN_FOLD_T if fwd else JIAN_SLOT_T
	# (the Developer 2026-11-17: "when arming the pintle, it first deployed forward, then back, then over my shoulders": with PINTLE
	# AUTO on, the forward layout's arm deploys and stows the overhead's way, straight up over the shoulder and back down, not the
	# forward deploy then the fold; stowing from a layout it's swung to, it comes home onto the overhead's stow as it goes)
	var direct := fwd and dd < 0.98 and (raw >= 0.0 or k > 0.0 or (bool(pm.get("auto_direct", false)) and dd > 0.0))
	if fwd and not direct and bool(pm.get("auto_direct", false)) and dd >= 0.98:
		k = 1.0  # (up overhead by its own deploy: on the row there)
		m.pyl_slot_u[i] = 0.0
	if fwd:
		pm["auto_direct"] = direct
	if direct:
		k = maxf(k - dt / JIAN_SLOT_T, 0.0)
		m.pyl_slot_k[i] = k
		_pose_jian_over(m, _auto_over_pm(pm), dd)
		if k <= 0.0:
			return
	else:
		if want < 0.0:
			if fwd and k >= 1.0 and m.pyl_slot_u[i] > 0.0:
				m.pyl_slot_u[i] = move_toward(m.pyl_slot_u[i], 0.0, dt / JIAN_SLOT_T)  # (back along the row to the overhead first)
			else:
				k = maxf(k - dt / kt, 0.0)
		else:
			if k <= 0.0:
				m.pyl_slot_u[i] = 0.0 if fwd else want  # (onto the row where it's wanted: the swing out is the move; from forward, at the overhead)
			k = minf(k + dt / kt, 1.0)
			if k >= 1.0 or not fwd:
				m.pyl_slot_u[i] = move_toward(m.pyl_slot_u[i], want, dt / JIAN_SLOT_T)
		m.pyl_slot_k[i] = k
		if k <= 0.0:
			return
		if fwd and k < 1.0:
			_jian_fold_over(m, pm, k)
			return
	var e := smoothstep(0.0, 1.0, k)
	var q: Array = jian_slot_pose(m, i, m.pyl_slot_u[i])
	var l1: Node3D = pm["l1"]
	var l2: Node3D = pm["l2"]
	var sl: Node3D = pm["slide"]
	var q1 := l1.basis.get_rotation_quaternion()
	var q2 := l2.basis.get_rotation_quaternion()
	var qp := sl.basis.get_rotation_quaternion()
	if k < 1.0 and m.pyl_slot_u[i] > 1.0:  # (out of its own layout and back in, to the side or behind: by way of the swing pose, home -> swing in the first half, swing -> there in the second)
		var sw := _slot_turns(m, i, "swing")
		var e1 := smoothstep(0.0, 1.0, minf(k * 2.0, 1.0))
		var e2 := smoothstep(0.0, 1.0, maxf(k * 2.0 - 1.0, 0.0))
		q1 = q1.slerp(sw[0], e1).slerp(q[0], e2)
		q2 = q2.slerp(sw[1], e1).slerp(q[1], e2)
		qp = qp.slerp(q[2], e1)
	elif k < 1.0:  # (to the overhead or short of the swing pose: straight there)
		q1 = q1.slerp(q[0], e)
		q2 = q2.slerp(q[1], e)
		qp = qp.slerp(q[2], e)
	else:
		q1 = q[0]
		q2 = q[1]
		qp = q[2]
	l1.basis = Basis(q1)
	l2.basis = Basis(q2)
	sl.basis = Basis(qp)
	var ov: Dictionary = pm.get("over", pm)  # (the links run out as far as the overhead's, which the layouts were posed from)
	var ext1: Vector3 = ov["ext1"]
	var ext2: Vector3 = ov["ext2"]
	(pm["l1m"] as Node3D).position = (pm["l1m"] as Node3D).position.lerp((pm["u1"] as Vector3) * ext1.y, e)
	(pm["l1i"] as Node3D).position = (pm["l1i"] as Node3D).position.lerp((pm["u1"] as Vector3) * ext1.z, e)
	(pm["l2m"] as Node3D).position = (pm["l2m"] as Node3D).position.lerp((pm["u2"] as Vector3) * ext2.y, e)
	(pm["l2i"] as Node3D).position = (pm["l2i"] as Node3D).position.lerp((pm["u2"] as Vector3) * ext2.z, e)


## The forward layout's arm on its way to the overhead's for PINTLE AUTO (k 0..1, and back): its own deploy run back to stowed in the
## first half, the overhead's deploy (the same nodes, the overhead's place and links, as the holster's rack_pm) in the second.
static func _jian_fold_over(m: MechModel, pm: Dictionary, k: float) -> void:
	var kk := k * 2.0
	if kk < 1.0:
		_pose_jian_arm(m, pm, 1.0 - smoothstep(0.0, 1.0, kk))
		return
	_pose_jian_over(m, _auto_over_pm(pm), smoothstep(0.0, 1.0, kk - 1.0))


## The forward layout's arm as the overhead's (the same nodes, the overhead's place and links), made once.
static func _auto_over_pm(pm: Dictionary) -> Dictionary:
	if not pm.has("auto_over_pm"):
		var rp := pm.duplicate()
		rp.merge(pm.get("over", {}), true)
		rp["mode"] = "over"
		rp.erase("qh")
		rp.erase("auto_over_pm")
		rp.erase("auto_direct")
		pm["auto_over_pm"] = rp
	return pm["auto_over_pm"]



static func _pose_jian_over(m: MechModel, pm: Dictionary, d: float) -> void:
	var e1 := smoothstep(0.0, JIAN_OVER_STEP, d)
	var e := smoothstep(JIAN_OVER_STEP, JIAN_OVER_RISE, d)
	var ey := smoothstep(JIAN_OVER_YAW.x, JIAN_OVER_YAW.y, d)
	var es := smoothstep(JIAN_OVER_SETTLE, 1.0, d)
	var step := Quaternion(Vector3.RIGHT, deg_to_rad(-90.0) * e1)
	if not pm.has("qh"):
		pm["qh"] = _jian_solve(pm, (pm["ct"] as Vector3) + JIAN_OVER_HIGH)
	var qh: Array = pm["qh"]
	var q1: Quaternion
	var q2: Quaternion
	if es > 0.0:  # (down forward onto its place, the arm solved each frame)
		var lq := _jian_solve(pm, ((pm["ct"] as Vector3) + JIAN_OVER_HIGH).lerp(pm["ct"], es))
		q1 = lq[0]
		q2 = lq[1]
	else:
		q1 = step.slerp(qh[0], e)
		q2 = Quaternion.IDENTITY.slerp(qh[1], e)
	var out := -1.0 if String(pm["side"]) == "l" else 1.0  # (the turn outboard round: the left's muzzle by the left)
	var lv := deg_to_rad(clampf(m.pyl_level, -10.0, JIAN_LEVEL_MAX)) * es
	var pw := Quaternion(Vector3.RIGHT, lv) * Quaternion(Vector3.UP, out * PI * ey) * step
	var qs := (q1 * q2).inverse() * pw
	var po := _jian_posed(m, pm, "over")
	if not po.is_empty() and es > 0.0:  # (posed on this machine (JIAN_OWN): it settles from up there into that place, not the solved one)
		var qa: Quaternion = po[0] * po[1]
		qs = qs.slerp(qa.inverse() * Quaternion(Vector3.RIGHT, lv) * qa * po[2], es)
		q1 = q1.slerp(po[0], es)
		q2 = q2.slerp(po[1], es)
	var ext1: Vector3 = pm["ext1"]
	var ext2: Vector3 = pm["ext2"]
	(pm["l1"] as Node3D).basis = Basis(q1)
	(pm["l1m"] as Node3D).position = (pm["u1"] as Vector3) * (ext1.y * e)
	(pm["l1i"] as Node3D).position = (pm["u1"] as Vector3) * (ext1.z * e)
	(pm["l2"] as Node3D).basis = Basis(q2)
	(pm["l2m"] as Node3D).position = (pm["u2"] as Vector3) * (ext2.y * e)
	(pm["l2i"] as Node3D).position = (pm["u2"] as Vector3) * (ext2.z * e)
	(pm["slide"] as Node3D).basis = Basis(qs)


## Each pylon at rest drawn as ONE mesh (perf audit 2026-10-16): stowed (the gun's tucked down its rail,
## the sword's raised off the back) a pylon's six pieces (base, knuckle, plate, slide, two jaws) never move,
## yet were six objects to cull and draw a machine a side (12 of the k89's 47). At the build each side is
## posed at its rest and its pieces' meshes (the same vertices, colours, UVs and surface-detail frames, so
## the same picture) baked into one, cached per livery; MechModel._pose_pintles shows it while that side is
## at rest (pylon_rest) and the pieces whenever it moves. The guns and the sword stay their own meshes.
## --pylon-merge=off: the pieces always (A/B).
const PYL_PIECES := ["base", "knuckle", "carrier", "plate", "prail", "slide", "pins", "turn", "stagef", "stager", "postf", "postr", "headf", "headr", "jawl", "jawr"]
static var _pyl_cache := {}  # livery key|side|rest -> ArrayMesh


## Side i's rest: the pose key MechModel._pose_pintles uses ((t, present, jaw, deploy) as it poses it).
static func pylon_rest(m: MechModel, i: int) -> Vector4:
	if pylon_sword_key(m, i) != "":
		return Vector4(SwordMoves.STOW_RAISE, 0.0, 0.12, 0.0)
	return Vector4(0.0, 0.0, 0.3, 0.0)


## The Kagerou's pylons by what's on them (the Developer 2026-10-18: the sword's pylon "should be using it as built
## previously ... it wouldn't need the big ugly circular turntable"): a gun's, the drum, telescoping posts and heads
## (it aims); the sword's or an empty one, the fixed pins and crossbars, the jaws on the old seat. At the build.
const DRUM_PARTS := ["turn", "stagef", "stager", "postf", "postr", "headf", "headr"]
static func pylon_modes(m: MechModel) -> void:
	var pms: Array = m.style_state.get("v3_pint", [])
	var guns: Array = m.style_state.get("v3_t87", [])
	for i in pms.size():
		var pm: Dictionary = pms[i]
		if not pm.has("pins"):
			continue
		var drum: bool = i < guns.size() and guns[i] != null
		pm["drum"] = drum
		(pm["pins"] as Node3D).visible = not drum
		for nm: String in DRUM_PARTS:
			(pm[nm] as Node3D).visible = drum


static func merge_pylons(m: MechModel, key: String, mat: Material) -> void:
	if jian(m):
		return  # (the F-4's Jian pylons: a few small pieces, drawn as they are)
	pylon_modes(m)
	var pms: Array = m.style_state.get("v3_pint", [])
	if pms.size() != 2 or "--pylon-merge=off" in OS.get_cmdline_user_args():
		return
	var out := []
	for i in 2:
		var pm: Dictionary = pms[i]
		var rest := pylon_rest(m, i)
		var pieces: Array[MeshInstance3D] = []
		for nm: String in PYL_PIECES:
			if not pm.has(nm) or not (pm[nm] as Node3D).visible:
				continue  # (the drum on a sword's pylon, the pins on a gun's: not built into its rest mesh)
			for c in (pm[nm] as Node3D).get_children():
				if c is MeshInstance3D and c in m._part_mis:
					pieces.append(c)
		if pieces.size() < 2:
			out.append(null)
			continue
		var gun_on: bool = i < (m.style_state.get("v3_t87", []) as Array).size() and (m.style_state["v3_t87"] as Array)[i] != null
		# (the pylon's load in the key too: a gun's rest (the drum, the slide tucked) and an empty one's (the pins) are
		# different meshes; the livery key alone shared them between machines of the same paint, 2026-10-18)
		var ck := "%s|%d|%s|%s" % [key, i, rest, "gun" if gun_on else "pins"]
		pose_pintle(m, i, rest.x, rest.y, rest.z)  # (its rest, as the game poses it)
		var guns: Array = m.style_state.get("v3_t87", [])
		if i < guns.size() and guns[i] != null:
			pose_t87(m, i, 0.0, 0.0)  # (the gun's slide tucked down the rail)
		if not _pyl_cache.has(ck):
			_pyl_cache[ck] = _bake_pieces(pm, pieces)
		var mm := _merged_mi(m, pm, _pyl_cache[ck], mat)
		# (perf pass 2026-10-17: a gun pylon fully out, its clamps run forward, is rigid from the base to the carriage:
		# those six pieces as one mesh too while it's so (the turntable, posts, heads, jaws and gun still their own))
		# (the Developer 2026-10-18, "the arm is randomly shot up": the deployed hinge isn't rigid: it leans the rail back
		# level live (pyl_level, pose_pintle's lv), and the one mesh was baked in the base's frame with whatever lean the
		# first machine of that paint had then, so the drawn plate sat off the live slide, gun and clamps by up to ~40
		# degrees. Now two meshes: base + knuckle in the base's frame (rigid deployed), carrier + plate + rail + slide in
		# the CARRIER's frame (it leans live and they ride it), baked at no lean; the key has the gun's kind (the 57's
		# plate doesn't run forward). --pintlecheck checks it. Other sessions work on the pintles / CQB: keep in step.)
		var dmi: MeshInstance3D = null
		var dmi0: MeshInstance3D = null
		var srel := Transform3D.IDENTITY
		var chain: Array[MeshInstance3D] = []
		if gun_on and rest.x == 0.0:
			var near_chain: Array[MeshInstance3D] = []
			var far_chain: Array[MeshInstance3D] = []
			for nm: String in PYL_CHAIN:
				for c in (pm[nm] as Node3D).get_children():
					if c is MeshInstance3D and c in m._part_mis:
						chain.append(c)
						(near_chain if nm in ["base", "knuckle"] else far_chain).append(c)
			var dk := "%s|%d|deployed|%s" % [key, i, (guns[i] as Node3D).get_meta("kind", "t87")]
			if not _pyl_cache.has(dk):
				var c0 := m.pyl_clamp[i]
				var lv0 := m.pyl_level
				m.pyl_clamp[i] = 1.0
				m.pyl_level = 0.0
				pose_pintle(m, i, 1.0)
				pose_t87(m, i, 1.0, 0.0, false)
				_pyl_cache[dk] = [_bake_pieces(pm, near_chain), _bake_pieces(pm, far_chain, pm["carrier"]), _rel_to(pm["slide"], pm["carrier"])]
				m.pyl_clamp[i] = c0
				m.pyl_level = lv0
				pose_pintle(m, i, rest.x, rest.y, rest.z)
				pose_t87(m, i, 0.0, 0.0)
			var bk: Array = _pyl_cache[dk]
			dmi0 = _merged_mi(m, pm, bk[0], mat)
			dmi = _merged_mi(m, pm, bk[1], mat, pm["carrier"])
			srel = bk[2]
		out.append({"mi": mm, "rest": rest, "pieces": pieces, "on": false, "dmi": dmi, "dmi0": dmi0, "chain": chain, "don": false,
			"srel": srel})
	m.style_state["v3_pmerge"] = out


const PYL_CHAIN := ["base", "knuckle", "carrier", "plate", "prail", "slide"]


## n's transform in frame's (an ancestor's) frame, from the local transforms (out of the tree too).
static func _rel_to(n: Node3D, frame: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var q: Node = n
	while q != null and q != frame:
		xf = (q as Node3D).transform * xf
		q = q.get_parent()
	return xf


## --pintlecheck (the Developer 2026-10-18: "the arm is randomly shot up"): every gun pylon of every model, each
## pose, against its joints' ranges and, while its deployed chain is drawn as one mesh, the mesh's slide against the
## live slide the gun and the clamps ride on. Outliers printed (the first 40), a tally every 10 s.
static var PINTLE_CHECK := "--pintlecheck" in OS.get_cmdline_user_args()
static var _pc := {"models": {}, "poses": 0, "chain": 0, "out": 0, "next": 10000, "printed": 0}
static func pintle_check(m: MechModel) -> void:
	if jian(m):
		return
	var pms: Array = m.style_state.get("v3_pint", [])
	var guns: Array = m.style_state.get("v3_t87", [])
	var pmg: Array = m.style_state.get("v3_pmerge", [])
	(_pc["models"] as Dictionary)[m.get_instance_id()] = true
	for i in pms.size():
		if i >= guns.size() or guns[i] == null:
			continue
		var pm: Dictionary = pms[i]
		_pc["poses"] += 1
		var bad := []
		var kn := rad_to_deg((pm["knuckle"] as Node3D).rotation.x)
		if not is_finite(kn) or kn < -0.5 or kn > PINT_FOLD + 0.5:
			bad.append("knuckle %.1f" % kn)
		var lean := rad_to_deg((pm["carrier"] as Node3D).rotation.x) - kn
		var lk := absf(MechModel.PYL_LEVEL_K)
		if not is_finite(lean) or lean < -10.5 * lk - 0.5 or lean > 70.5 * lk + 0.5:
			bad.append("hinge lean %.1f" % lean)
		var pz := (pm["plate"] as Node3D).position.z
		if pz < -PYLON_RAIL_FWD - 0.01 or pz > 0.01:
			bad.append("plate z %.2f" % pz)
		var y := guns[i] as Node3D
		var yp := rad_to_deg(y.rotation.x)
		var yy := rad_to_deg(y.rotation.y)
		if yp < PYLON_T87_PITCH.x - 0.5 or yp > PYLON_T87_PITCH.y + 0.5 or absf(yy) > PYLON_T87_YAW + 0.5 or absf(y.rotation.z) > 0.01:
			bad.append("gun lay %.1f / %.1f" % [yp, yy])
		if i < pmg.size() and pmg[i] != null:
			var d: Dictionary = pmg[i]
			var dmi = d["dmi"]
			if dmi != null and (dmi as MeshInstance3D).is_visible_in_tree():
				_pc["chain"] += 1
				var live := _rel_to(pm["slide"], m)
				var drawn := _rel_to(dmi, m) * (d["srel"] as Transform3D)
				var mis := rad_to_deg(drawn.basis.get_rotation_quaternion().angle_to(live.basis.get_rotation_quaternion()))
				var off := drawn.origin.distance_to(live.origin)
				if mis > 1.0 or off > 0.05:
					bad.append("drawn chain off the live slide %.1f deg %.2f m" % [mis, off])
		if not bad.is_empty():
			_pc["out"] += 1
			if int(_pc["printed"]) < 40:
				_pc["printed"] += 1
				LogBatch.out("PINTLECHECK OUT %s side %d deploy %.2f clamp %.2f level %.1f: %s" % [m.style, i, m.pintle_deploy.x, m.pyl_clamp[i], m.pyl_level, ", ".join(bad)])
	if Time.get_ticks_msec() >= int(_pc["next"]):
		_pc["next"] = Time.get_ticks_msec() + 10000
		LogBatch.out("PINTLECHECK models %d poses %d (drawn as one chain %d) outliers %d" % [(_pc["models"] as Dictionary).size(), _pc["poses"], _pc["chain"], _pc["out"]])


## Pieces' meshes (the same vertices, colours, UVs and surface-detail frames) baked into one, in the base's frame.
static func _bake_pieces(pm: Dictionary, pieces: Array[MeshInstance3D], frame: Node3D = null) -> Mesh:
	if frame == null:
		frame = pm["base"]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for mi in pieces:
		var xf := mi.transform
		var n: Node = mi.get_parent()
		while n != frame:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var b := verts.size()
		for j in v.size():
			verts.append(xf * v[j])
			norms.append((xf.basis * nn[j]).normalized())
		cols.append_array(arr[Mesh.ARRAY_COLOR])
		uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		var u2 = arr[Mesh.ARRAY_TEX_UV2]
		var cc = arr[Mesh.ARRAY_CUSTOM0]
		if u2 != null and (u2 as PackedVector2Array).size() == v.size() and cc != null and (cc as PackedFloat32Array).size() == v.size() * 4:
			uv2s.append_array(u2)
			c0.append_array(cc)
		else:
			for j in v.size():
				uv2s.append(Vector2.ZERO)
				c0.append_array([0.0, 0.0, 0.0, 0.0])
		for j in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
			idx.append(b + j)
	var am := MechModel._array_mesh(verts, norms, cols, uvs, idx, uv2s, c0)
	return MeshLod.with_mid(am, 0.4) if MechModel.use_mid_lod else am  # (a mid LOD as the pieces had)


static func _merged_mi(m: MechModel, pm: Dictionary, mesh: Mesh, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mm := MeshInstance3D.new()
	mm.mesh = mesh
	mm.material_override = mat  # (the pieces' armour material)
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mm.visible = false
	(pm["base"] if parent == null else parent as Node3D).add_child(mm)
	m.dmg_reg(m._zone_of(pm["base"])[0], mm)  # (the wear its pieces have: the part they hang on)
	return mm


## Side i held still at pose key: its one mesh if that's its rest, else its pieces (key INF: about to
## move, the pieces).
static func pylon_merged(m: MechModel, i: int, key: Vector4) -> void:
	var pmg: Array = m.style_state.get("v3_pmerge", [])
	if i >= pmg.size() or pmg[i] == null:
		return
	var d: Dictionary = pmg[i]
	var on: bool = key == d["rest"]
	if bool(d["on"]) == on:
		return
	d["on"] = on
	(d["mi"] as MeshInstance3D).visible = on
	for mi: MeshInstance3D in d["pieces"]:
		mi.visible = not on
	d["don"] = false  # (the deployed one off: pylon_deployed shows it again if it's so)
	if d["dmi"] != null:
		(d["dmi"] as MeshInstance3D).visible = false
		(d["dmi0"] as MeshInstance3D).visible = false


## Side i's gun pylon fully out (on) or not: its base-to-carriage chain as one mesh, or its pieces (only while its
## pieces are what's drawn: pylon_merged's at-rest mesh off).
static func pylon_deployed(m: MechModel, i: int, on: bool) -> void:
	var pmg: Array = m.style_state.get("v3_pmerge", [])
	if i >= pmg.size() or pmg[i] == null:
		return
	var d: Dictionary = pmg[i]
	if d["dmi"] == null or bool(d["on"]) or bool(d["don"]) == on:
		return
	d["don"] = on
	(d["dmi"] as MeshInstance3D).visible = on
	(d["dmi0"] as MeshInstance3D).visible = on
	for mi: MeshInstance3D in d["chain"]:
		mi.visible = not on


## Pose a pylon (side i): t 0 stowed .. 1 deployed (the plate folded flat over the shoulder); present 0 ..
## 1 the slide running the weapon forward along the plate (the sword's hilt to the hand); jaw the clamps'
## half width (0.12 a blade .. 0.45 a gun body).
static func pose_pintle(m: MechModel, i: int, t: float, present := 0.0, jaw := 0.3) -> void:
	var pm: Dictionary = (m.style_state.get("v3_pint", []) as Array)[i]
	if pm.has("jian"):  # (the F-4's: a sword pylon's one step; a gun arm is pose_t87's)
		if pm["jian"] == "sword":
			_pose_jian_sword(m, pm, t, present)
		return
	var f := deg_to_rad(PINT_FOLD * (1.0 - smoothstep(0.0, 1.0, t)))
	(pm["knuckle"] as Node3D).rotation = Vector3(f, 0, 0)
	# (2026-10-18: a gun's rail held level as the body leans into NOE: the second hinge takes the lean back out, so
	# the gun's own pitch on its posts stays within PYLON_T87_PITCH; the sword's pylons as they were)
	var lv := deg_to_rad(m.pyl_level) * smoothstep(0.6, 1.0, t) if pm.get("drum", false) else 0.0
	(pm["carrier"] as Node3D).rotation = Vector3(f + lv, 0, 0)
	(pm["prail"] as Node3D).position = pm["prail_rest"]
	(pm["slide"] as Node3D).position = (pm["slide_rest"] as Vector3) - Vector3(0, 0, PINT_PRESENT * smoothstep(0.0, 1.0, present))
	var st := seat(m) if pm.get("drum", true) else PINT_SEAT  # (no gun: the jaws on the fixed pins' crossbars)
	(pm["jawl"] as Node3D).position = st + Vector3(-jaw, 0, 0)
	(pm["jawr"] as Node3D).position = st + Vector3(jaw, 0, 0)


## The pauldrons follow the arms only partly (level on a hanging arm, no flapping); the girdle's side
## plates follow the thighs (70%) and the front / rear plates lift as a thigh swings past them, so a
## stride never cuts through them. MechModel._pose and sync_style_pose call this after posing the limbs.
const PAD_SIDE_MAX := 12.0  # degrees: the most the pauldron tips out sideways with its arm
const PAD_FOLLOW := Vector2(0.35, 0.95)  # rad of the arm's swing off hanging: the pauldron starts to go with it fully .. goes with it fully (was 0.6 .. 1.4 of the raise alone)
const PAD_REST_K := 0.4  # (of the swing it takes near the rest)
static var _pads_old := "--pads-old" in OS.get_cmdline_user_args()
const PAD_SIDE_BIG := 45.0  # degrees: the most it tips out sideways (was PAD_SIDE_MAX, 12, of a fifth of the arm's)
## THE F-15'S KNEE GUARDS (the Developer 2026-12-03: "try the variants you suggest for knee plate"): the long plate up the front
## of the thigh, hinged at the knee. RIG_F15 "knee_guard": 0 it rides the shin (as modelled: it stands out ahead of a bent knee),
## 1 it stays on the thigh (the knee bends under it), between: it follows the knee by that much less. Tests: --kneeguard=<0..1>.
static var _kguard_arg := -2.0
static func kguard_k(m: MechModel) -> float:
	if _kguard_arg < -1.0:
		_kguard_arg = _arg_f("--kneeguard=", -1.0)
	return clampf(_kguard_arg if _kguard_arg >= 0.0 else float(m.rig.get("knee_guard", 0.0)), 0.0, 1.0)


static func pose_extra(m: MechModel) -> void:
	var st := m.style_state
	if st.has("kguards"):
		var kk := kguard_k(m)
		for i in mini(2, m.shins.size()):
			# (turned about the plate's lower tip, where it sits in the kneecap socket, not about the knee: the tip stays seated as
			# the knee bends, the Developer 2026-12-03: "the plate is disconnected from the knee"; RIG_F15 "knee_guard_pivot", the left's)
			var kb := Basis(Quaternion.IDENTITY.slerp(m.shins[i].basis.orthonormalized().inverse().get_rotation_quaternion(), kk))
			var kp: Vector3 = m.rig.get("knee_guard_pivot", Vector3.ZERO) * Vector3(1.0 if i == 0 else -1.0, 1.0, 1.0)
			if "--kgpivot=0" in OS.get_cmdline_user_args():
				kp = Vector3.ZERO
			((st["kguards"] as Array)[i] as Node3D).transform = Transform3D(kb, kp - kb * kp)
	var pads: Array = st.get("v3_pads", [])
	if m.style == "a10":
		for i in mini(m.units.size(), m.legs.size()):
			m.units[i].position = m.legs[i].transform * Vector3(A10_CHEEK.x * (-1.0 if i == 0 else 1.0), A10_CHEEK.y, A10_CHEEK.z)
	if not MechModel.is_a10(m.style):  # (the A-10's shoulders are the gun housings, fixed to the hull)
		for i in pads.size():
			# THE PAULDRON ON THE ARM'S SWING (the Developer 2026-12-09: "make sure the shoulder pauldrons follow the arm correctly
			# (they arent accounted for in human skeleton anims)"): it goes where the upper arm POINTS (the swing that takes the
			# hanging arm's line to where it is now), never with the arm's roll about its own length (the twist: what turned it on
			# its side to face the sky in a two-handed hold, the Developer 2026-11-13). Damped on an arm hanging near its rest
			# (a walk's swing: no flapping), all of it once the arm's well up or out (the mocap cuts: the arm ran through it);
			# its tip out sideways capped at PAD_SIDE_BIG.
			var ab: Basis = m.arms[i].basis.orthonormalized()
			var dn: Vector3 = ab * Vector3.DOWN
			var ang := Vector3.DOWN.angle_to(dn)
			var pb := Basis.IDENTITY
			if _pads_old:  # (tests, --pads-old: the follow before 2026-12-09, for before / after shots)
				var ar: Vector3 = m.arms[i].rotation
				var w0 := smoothstep(0.6, 1.4, absf(ar.x))
				pb = Basis.from_euler(Vector3(lerpf(ar.x * 0.35, ar.x, w0), 0.0, clampf(ar.z * 0.2, -deg_to_rad(PAD_SIDE_MAX), deg_to_rad(PAD_SIDE_MAX))))
			elif ang > 0.0001:
				var ax := Vector3.DOWN.cross(dn)
				if ax.length() < 0.0001:
					ax = Vector3.RIGHT  # (straight up: over the front)
				var k := lerpf(PAD_REST_K, 1.0, smoothstep(PAD_FOLLOW.x, PAD_FOLLOW.y, ang))
				var e := Basis(ax.normalized(), ang * k).get_euler()
				e.z = clampf(e.z, -deg_to_rad(PAD_SIDE_BIG), deg_to_rad(PAD_SIDE_BIG))
				pb = Basis.from_euler(e)
			var pw := float(m._sword_pose.get("pad_w", 0.0)) if m.sword_two_hand and m._sword_pose.has("pads") else 0.0
			if pw > 0.0:  # (a sword key with its shoulder blocks posed, the Developer's Pose Lab saves 2026-11-13: SwordMoves "pads")
				pb = Basis(pb.get_rotation_quaternion().slerp((m._sword_pose["pads"] as Array)[i], clampf(pw, 0.0, 1.0)))
			(pads[i] as Node3D).basis = pb
	if not st.has("v3_guards"):
		return
	var fwd := 0.0
	var back := 0.0
	var guards: Array = st["v3_guards"]
	for i in guards.size():
		var lr: Vector3 = m.legs[i].rotation
		(guards[i] as Node3D).rotation = Vector3(lr.x * 0.7, 0.0, lr.z * 0.8)
		fwd = maxf(fwd, lr.x)
		back = maxf(back, -lr.x)
	# (the boarding kneel, MechModel._kneel_pose: the right thigh's up beside the plate, not through it; held low,
	# it stays clear of the hoist's line in front of it)
	(st["v3_front"] as Node3D).rotation.x = minf(maxf(fwd - 0.21, 0.0) * 0.9, lerpf(9.0, 0.4, m.kneel))
	(st["v3_rear"] as Node3D).rotation.x = -maxf(back - 0.17, 0.0) * 0.9


static func build_v3(m: MechModel, P: Dictionary) -> void:
	var lt: Color = P["lt"]
	var lo: Color = P["lo"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var red: Color = P["red"]
	var glow: Color = P["glow"]
	var visor: Color = P["visor"]
	var rtype := String(m.livery.get("rifle", ""))
	strip(m, false)  # (no pintle mounts: pintles are out of V3's design for now, the Developer 2026-10-14)
	m.no_pintles = true

	# --- Hips / pelvis ---------------------------------------------------------------------
	# (In Blender: TORSO_GLB's hips (the pelvis, the rack's rails), hipf / hipb (the front and rear
	# plates, hinged along their tops) and tasl / tasr (the side plates, on pivots at the hip joints);
	# pose_extra moves the plates with the thighs.)
	var h := m.hips
	var guards: Array[Node3D] = []
	for i in 2:
		guards.append(m._node(h, m.legs[i].position))
	var plate_k := 1.15 if m.style == "a10" else 1.0  # (the A-10's body scale: a10_torso.py's SIZE_K)
	var v3_front := m._node(h, Vector3(0, 0.3, -1.3) * plate_k)
	var v3_rear := m._node(h, Vector3(0, 0.25, 1.05) * plate_k)

	# --- Torso -----------------------------------------------------------------------------
	var t := m.torso
	# The whole torso is modelled in Blender (tools/blender/v3_torso.py -> TORSO_GLB, plates()): the
	# ribcage, the flanks and intakes, the V shield (its upper half on the hatch), the Y's arms, the waist,
	# the collar, the backpack and its ports, the hatch and the bay; the pauldrons on their own pivots at
	# the shoulder joints (pose_extra); the head.
	var pads: Array[Node3D] = []
	for i in 2:
		pads.append(m._node(t, m.arms[i].position))
	m.style_state = {"v3_pads": pads, "v3_guards": guards, "v3_front": v3_front, "v3_rear": v3_rear}
	if MechModel.is_a10(m.style):  # (its rotaries, each on a node of its own: they swivel)
		var gun_at := A10K_GUN if m.style == "a10k" else A10_GUN
		var drum_at := A10K_DRUM if m.style == "a10k" else A10_DRUM
		m.style_state["a10_guns"] = [m._node(pads[0], Vector3(-gun_at.x, gun_at.y, gun_at.z)), m._node(pads[1], gun_at)]
		# (its drums too, each on a node of its own: they come off, A10Reload; a10_torso.py's DRUM_C from the shoulder joint)
		m.style_state["a10_drums"] = [m._node(pads[0], Vector3(-drum_at.x, drum_at.y, drum_at.z)), m._node(pads[1], drum_at)]
	if asset(m, "shield") != "":  # (the Type-92 on its forearm (the livery's side), hidden until fitted: set_shield)
		m.shield_side = 0 if String(m.livery.get("shield_side", "right")) == "left" else 1
		var sh := m._node(m.forearms[m.shield_side], Vector3.ZERO)
		sh.transform = shield_mount(m.shield_side)
		sh.visible = false
		m.style_state["v3_shield"] = sh
		var sf := m._node(m.forearms[m.shield_side], Vector3.ZERO)  # (that fist closed round the shield's handle: the Blender fist)
		sf.visible = false
		m.style_state["v3_shield_fist"] = sf
		set_shield(m, bool(m.livery.get("shield", false)), false)  # (fitted from the livery: the player, wingmen, other players)
	m.style_state["v3_pint"] = build_pintles(m)
	m.back_door = m._node(m.torso, m.rig.get("door", MechModel.DOOR_PIVOT))  # (the eject door: TORSO_GLB's "door", blown off by MechModel.blow_back_panel)
	for i in 2:
		pose_pintle(m, i, 0.0)  # (stowed)
	var pl := "bare" if m.style in ["a10", "a10k", "j16"] else String(m.livery.get("pintle", ""))  # (the A-10: no pylons; the F-16 has the Jian's)
	# (each pylon on its own, the Developer 2026-11-16: "I want to select one pintle at a time": Livery.pylon_sides, any of
	# the 87-P / the 57 mm / a Type-79 / nothing on either side; "cannon", mothballed, the right's sword as it always built)
	var sides := Livery.pylon_sides(pl) if pl != "cannon" else ["none", "sword"]
	if sides[0] in ["t87", "ac57"] or sides[1] in ["t87", "ac57"] or (racks(m) and "none" in sides):
		build_pylon_t87(m, sides)  # (an empty pylon's hidden gun too: pylon_swap)
	if sides[1] == "sword":
		build_pylon_sword(m)  # (the Type-79 lives on the right pylon: SwordCqb draws it from there)
	if sides[0] == "sword":
		if sides[1] == "sword":
			build_pylon_sword(m, 0)  # (and a second on the left: dual swords, the Developer 2026-10-17)
		else:
			build_pylon_sword(m, 0, "pylon_sword")  # (the only one, on the left: THE sword, drawn from there: sword_home)
	m.style_state["v3_P"] = P  # (the palette: the sword fists are coloured from it, sword_fist)
	warm_fists(m)
	plates(m, P)
	A10Guns.dress(m)
	PauldronRack.fit_model(m)  # (list item 32: a mod's pauldron racks on the shoulder pivots, where the machine's data puts them)
	AuxPylons.fit_model(m)  # (THE EXTRA PYLON ARMS: a second pair of gun arms, only where the machine's data declares them)
	m.style_state["v3_rcs"] = build_rcs(m)
	# (No back fins: the Developer removed V3's two wings, 2026-10-14; the pivots stay, empty.)

	# --- Head --------------------------------------------------------------------------------
	# (In Blender with the torso: TORSO_GLB's "head" part, 15% bigger than v2's, the Developer 2026-10-14.)

	# --- Arms --------------------------------------------------------------------------------
	# (In Blender with the torso: TORSO_GLB's arml / armr (upper arms), forel / forer (forearms) and
	# fistl / fistr, the Developer 2026-10-14.)

	# --- Legs --------------------------------------------------------------------------------
	# (In Blender: TORSO_GLB's thighl / thighr, shinl / shinr and footl / footr, the Developer 2026-10-14.)

	build_units_v3(m, P)
	build_decals(m)
	build_sheathes(m)


## The livery's decals on their slots (Livery.SLOTS), where the model's Blender build has a flat plate for
## each (ASSETS "decals": tools/blender/k89_decals.py; the Kagerou's; V3 has none: a blank base). Each sits
## on its part's node, so it goes with that part (lose the arm, lose the shoulder emblem), flat on the
## plate's own facing. Never the head.
## (Since 0.7.6 TsfDecals builds them, the slots' and those placed by hand; what follows is the old way, for --decals=old.)
static func build_decals(m: MechModel) -> void:
	if not TsfDecals.old_way():
		TsfDecals.build(m)
		return
	var path := asset(m, "decals")
	if path == "" or not FileAccess.file_exists(path):
		return
	var pads: Array = m.style_state.get("v3_pads", [null, null])
	var nodes := {"torso": m.torso, "padl": pads[0], "padr": pads[1], "arml": m.arms[0], "armr": m.arms[1], "shinl": m.shins[0], "shinr": m.shins[1], "kguardl": (m.style_state.get("kguards", [null, null]) as Array)[0], "kguardr": (m.style_state.get("kguards", [null, null]) as Array)[1],
		"thighl": m.legs[0], "thighr": m.legs[1], "forel": m.forearms[0], "forer": m.forearms[1], "unitl": m.units[0], "unitr": m.units[1]}  # (thighs, forearms: the F-4's)
	for d: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(path)):
		var par: Node3D = nodes.get(String(d["part"]))
		var off := Vector3.ZERO  # (a spot given in the torso frame on a plate that moves off it: the node's place taken off)
		if String(d["part"]) in ["hatch", "door"]:  # (the F-4's chest nose and eject door, tools/f4_decals.py: the decal rides the plate)
			par = (m.hatch_pivot if String(d["part"]) == "hatch" else m.back_door)
			if par == null or par.get_parent() != m.torso:
				par = m.torso
			off = par.position if par != m.torso else Vector3.ZERO
		if par == null:
			continue
		var mat := Livery.decal_material(String(m.livery["decals"].get(String(d["slot"]), "none")), Livery.col(m.livery, "accent"), m.number)
		if mat == null:
			continue
		var n := Vector3(d["nrm"][0], d["nrm"][1], d["nrm"][2]).normalized()
		var up := Vector3(d["up"][0], d["up"][1], d["up"][2])
		var y := (up - n * up.dot(n)).normalized()
		var size := float(d["size"])
		var mi := MeshInstance3D.new()
		mi.mesh = Livery.quad()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(Basis(y.cross(n), y, n).scaled_local(Vector3(size, size, 1.0)), Vector3(d["pos"][0], d["pos"][1], d["pos"][2]) - off)
		par.add_child(mi)
		if String(d["slot"]) == "chest" and par == m.torso:
			m.chest_decal = mi  # (on the belly doors' keel: hidden while they're open, MechModel.set_board_b)


## Drop v1's boxes and decals from every part a shaped build reshapes (parts it doesn't know,


# --- RCS jets ------------------------------------------------------------------------------------
## The RCS thrusters' jets (the Developer 2026-10-14: little jets where relevant: the S S kicks, Q / E,
## that kind of thing). Every nozzle's mouth and firing direction comes from the Blender build
## (ASSETS "rcs", written by tools/blender/v3_torso.py or k89_torso.py): the pauldrons' pair fire out sideways, the chest's
## pair forward, the backpack's pair back. They fire from the machine's own motion (MechModel's _lacc,
## _roll_rate, _yaw_rate), so every machine shows them (wingmen, other players, replays) with nothing new
## sent over the network:
##   a sideways kick / blast / dash   the pauldron on the far side (its push toward the move)
##   a roll (Q / E)                   the pauldron on the rising side
##   braking, a retro kick (S)        the chest pair; a surge forward, the backpack pair
##   a pivot or spin                  one chest jet and the opposite backpack jet (a yaw couple)
## Short hard puffs: quick to light, quick to die, a flicker; nothing drawn past lod_mid.
const RCS_LAT := Vector2(10.0, 35.0)  # m/s2 of sideways kick: the jet starts .. full
const RCS_FWD := Vector2(14.0, 45.0)  # m/s2 of surge / braking
const RCS_ROLL := Vector2(0.9, 3.0)  # rad/s of roll
const RCS_YAW := Vector2(1.3, 3.5)  # rad/s of yaw (a pivot, a spin; the mouse's slow turn stays under it)
const RCS_LEN := Vector2(0.4, 2.0)  # m: a jet's length, a whisper .. full
static var _rcs_mesh: CylinderMesh
static var _rcs_mat: StandardMaterial3D


static func build_rcs(m: MechModel) -> Array:
	var rcs_json := asset(m, "rcs")
	if not FileAccess.file_exists(rcs_json):
		return []
	if _rcs_mesh == null:
		_rcs_mesh = CylinderMesh.new()  # (along +y, its base at -0.5: scaled and turned onto each nozzle)
		_rcs_mesh.height = 1.0
		_rcs_mesh.bottom_radius = 0.16
		_rcs_mesh.top_radius = 0.06
		_rcs_mesh.radial_segments = 6
		_rcs_mesh.rings = 1
		_rcs_mesh.cap_top = false
		_rcs_mesh.cap_bottom = false
		_rcs_mat = StandardMaterial3D.new()
		_rcs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rcs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rcs_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_rcs_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_rcs_mat.albedo_color = Color(0.75, 0.88, 1.0, 0.85)
	var pads: Array = m.style_state.get("v3_pads", [])
	var out := []
	for r: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(rcs_json)):
		var part := String(r["part"])
		var par: Node3D = m.torso
		if part == "padl" and pads.size() == 2:
			par = pads[0]
		elif part == "padr" and pads.size() == 2:
			par = pads[1]
		var pos := Vector3(r["pos"][0], r["pos"][1], r["pos"][2])
		var dir := Vector3(r["dir"][0], r["dir"][1], r["dir"][2]).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = _rcs_mesh
		mi.material_override = _rcs_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		par.add_child(mi)
		var kind := "pad" if part.begins_with("pad") else ("front" if dir.z < 0.0 else "rear")
		var up := Vector3.FORWARD if absf(dir.y) > 0.9 else Vector3.UP
		var x := up.cross(dir).normalized()
		out.append({"mi": mi, "kind": kind, "side": signf(pos.x), "pos": pos, "basis": Basis(x, dir, x.cross(dir).normalized() * -1.0), "k": 0.0})
	return out


## Light the RCS jets for this frame's motion (see build_rcs).
static func pose_rcs(m: MechModel, delta: float) -> void:
	var jets: Array = m.style_state.get("v3_rcs", [])
	if jets.is_empty():
		return
	var dt := clampf(delta, 0.0, 0.05)
	var live := not m.fallen and not m.no_units and m._cam_d2 < MechModel.lod_mid * MechModel.lod_mid
	var la: Vector3 = m._lacc
	var lat := _ramp(absf(la.x), RCS_LAT) * signf(la.x)  # + kicked right
	var fwd := _ramp(absf(la.z), RCS_FWD) * signf(la.z)  # + surging forward
	var roll := _ramp(absf(m._roll_rate), RCS_ROLL) * signf(m._roll_rate)  # + rolling left
	var yaw := _ramp(absf(m._yaw_rate), RCS_YAW) * signf(m._yaw_rate)  # + turning left
	var lit: bool = m.style_state.get("v3_rcs_lit", true)
	if not lit and (not live or (lat == 0.0 and fwd == 0.0 and roll == 0.0 and yaw == 0.0)):
		return  # (every jet out and none to light: most frames; perf audit 2026-10-16)
	lit = false
	var t := Time.get_ticks_msec() * 0.001
	for j: Dictionary in jets:
		var side: float = j["side"]
		var want := 0.0
		match String(j["kind"]):
			"pad":  # (out sideways: the left one pushes the body right; the rising side's for a roll)
				want = maxf(lat * -side, 0.0) + maxf(roll * side, 0.0)
			"front":  # (firing forward: braking; a yaw couple with the far backpack jet)
				want = maxf(-fwd, 0.0) + maxf(yaw * -side, 0.0)
			"rear":
				want = maxf(fwd, 0.0) + maxf(yaw * side, 0.0)
		want = minf(want, 1.0) if live else 0.0
		var k: float = j["k"]
		k = move_toward(k, want, dt * (14.0 if want > k else 7.0))
		j["k"] = k
		lit = lit or k > 0.0
		var mi: MeshInstance3D = j["mi"]
		mi.visible = k > 0.04
		if mi.visible:
			var len := lerpf(RCS_LEN.x, RCS_LEN.y, k) * (0.85 + 0.15 * sin(t * 47.0 + side * 3.0 + float(j["pos"].y)))
			var w := 0.6 + 0.6 * k
			mi.transform = Transform3D((j["basis"] as Basis).scaled_local(Vector3(w, len, w)), (j["pos"] as Vector3) + (j["basis"] as Basis).y * len * 0.5)
	m.style_state["v3_rcs_lit"] = lit


static func _ramp(v: float, r: Vector2) -> float:
	return clampf((v - r.x) / (r.y - r.x), 0.0, 1.0)


static func build_units_v3(m: MechModel, P: Dictionary) -> void:
	var lt: Color = P["lt"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var glow: Color = P["glow"]
	# --- Jump units (exhaust along local +Z) --------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var u: Node3D = m.units[i]
		u.position = Vector3(side * UNIT_MOUNT.x, UNIT_MOUNT.y, UNIT_MOUNT.z)
		m.unit_nozzle = UNIT_NOZZLE_F15 if jump_glb(m).ends_with("_f15.glb") else UNIT_NOZZLE
		m.unit_retro = UNIT_RETRO_F15 if jump_glb(m).ends_with("_f15.glb") else ([] as Array[Vector3])
		if m.style == "a10":  # (stubby, on the back of the waist: MechModel.RIG_A10)
			u.position = MechModel._sx(m.rig["unit"], side)
			m.unit_nozzle = A10_NOZZLE
		elif m.style in ["f4", "a10k", "j16", "f16", "f15", "t94"]:  # (its own units, on their ball joints: MechModel.RIG_F4's unit and unit_nozzle, f4_game_export.py)
			u.position = MechModel._sx(m.rig["unit"], side)
			m.unit_nozzle = m.rig["unit_nozzle"]
		m.unit_retro_n = [] as Array[Vector3]
		m.unit_retro_w = [] as Array[Vector3]
		if m.style == "f4":
			var r: Dictionary = F4_RETRO.get(int(_arg_f("--f4retro=", 1.0)), F4_RETRO[1])
			m.unit_retro = [] as Array[Vector3]
			m.unit_retro.assign(r["pos"])
			m.unit_retro_n.assign(r["n"])
			m.unit_retro_w.assign(r["w"])
		elif m.style == "f15":
			m.unit_retro = [] as Array[Vector3]
			m.unit_retro.assign(EAGLE_RETRO["pos"])
			m.unit_retro_n.assign(EAGLE_RETRO["n"])
			m.unit_retro_w.assign(EAGLE_RETRO["w"])
		elif m.style == "t94":
			m.unit_retro = [] as Array[Vector3]
			m.unit_retro.assign(T94_RETRO["pos"])
			m.unit_retro_n.assign(T94_RETRO["n"])
			m.unit_retro_w.assign(T94_RETRO["w"])
		m._unit_stub[i].position = u.position + Vector3(0, 0, 0.3)
		# (The unit itself is Blender's: JUMP_GLB's unitl / unitr, plates(); the old fin pivot stays empty.)
		# What's left when it's blown off: a torn, blackened mount.
		var stub: Node3D = m._unit_stub[i]
		cbox(m, stub, Vector3(1.1, 1.0, 1.0), Vector3.ZERO, Color(0.08, 0.07, 0.07, 1.0), Vector3.ZERO, 0.15)
		cbox(m, stub, Vector3(0.5, 0.4, 0.9), Vector3(side * 0.3, -0.4, 0.5), Color(0.2, 0.08, 0.04, 1.0), Vector3(0.3, 0.2, 0.1), 0.08)


## The Type-79 (SWORD_GLB): its mesh (the surfaces' materials dropped) and its baked material, loaded once.
static func sword() -> Array:
	if _sword.is_empty():
		var root := (load(SWORD_GLB) as PackedScene).instantiate()
		var src := (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var mat := (src.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.metallic = 0.55  # (bare steel: a sheen, the bake keeps its tone)
		mat.roughness = 0.5
		var am := WeaponMeshes.copy_surfaces(src)  # (with the importer's distance versions: perf audit 2026-10-16)
		if SWORD_LEN != 1.0:
			am = _stretch_blade(am, SWORD_LEN)
		root.free()
		_sword = [am, mat]
	return _sword


## The blade's length (the Developer 2026-10-27: "rather than scaling it just needs the length increasing, try 5, 10,
## 15, 20%"): everything past the guard (SWORD_GUARD_S along the blade's line from SWORD_FORTE) drawn out along the
## blade's line by this factor; the hilt and the grip as they were. Tests: --swordlen=<k>.
static var SWORD_LEN := _sword_len()
const SWORD_GUARD_S := -0.35  # (m along the blade's line from the forte: the guard's top, where the stretch starts)


static func _sword_len() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--swordlen="):
			return float(a.substr(11))
	return 1.0


## A point of the sword's frame with the blade lengthened (the hit points: SWORD_MID, SWORD_TIP).
static func blade_pt(p: Vector3) -> Vector3:
	var ax := (SWORD_TIP - SWORD_FORTE).normalized()
	var t := (p - SWORD_FORTE).dot(ax) - SWORD_GUARD_S
	return p + ax * maxf(t, 0.0) * (SWORD_LEN - 1.0)


static func _stretch_blade(src: ArrayMesh, k: float) -> ArrayMesh:
	var ax := (SWORD_TIP - SWORD_FORTE).normalized()
	var am := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			var t := (vs[i] - SWORD_FORTE).dot(ax) - SWORD_GUARD_S
			if t > 0.0:
				vs[i] += ax * t * (k - 1.0)
		arr[Mesh.ARRAY_VERTEX] = vs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], WeaponMeshes.surface_lods(src, si))
		am.surface_set_material(si, src.surface_get_material(si))
	return am


## Jian-8 CQC knife, J8-TSF.fbx, mesh 平面.001. Grip at the origin, tip at
## (0, 2.1, 0) for CqbKnife.BLADE. The mesh includes the baked steel material.
## K89 and S94 also show it on the idle forearm.
const KNIFE_MESH := "res://assets/tsf/jian/jian_knife.res"
const SHEATH_AT := Vector3(0.83, -2.2, 0.0)  # (the handle's middle, the right forearm's frame; x mirrored)
const SHEATHES := {"k89": true, "s94": true}
## The draw (t 0 .. 1): the wrist turns out (KD_TURN), the knife slides down out of the sheath into the palm,
## the wrist turns back, the knife in a reverse grip, its blade up along the forearm's outside.
const KD_TURN := 80.0  # degrees the wrist turns
const KD_HELD := Vector3(0.52, -3.15, 0.05)  # (the handle's middle in the hand: right forearm's frame, x mirrored)
const KD_TILT := 12.0  # degrees the held blade leans out from the forearm


static func build_sheathes(m: MechModel) -> void:
	if not SHEATHES.has(m.style):
		return
	var kd := knife()
	var out := []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var kn := MeshInstance3D.new()
		kn.mesh = kd[0]
		kn.material_override = kd[1]
		kn.position = Vector3(side * SHEATH_AT.x, SHEATH_AT.y, SHEATH_AT.z)
		m.forearms[i].add_child(kn)
		out.append(kn)
	m.style_state["v3_sheath"] = out


static func pose_sheathes(m: MechModel) -> void:
	var sh: Array = m.style_state.get("v3_sheath", [])
	var kd: Array = m.style_state.get("knife_draw", [-1, 0.0])
	for i in sh.size():
		var side := -1.0 if i == 0 else 1.0
		var kn := sh[i] as Node3D
		kn.visible = m.knife_hand != i
		var t := float(kd[1]) if int(kd[0]) == i else 0.0
		var turn := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.62, 0.95, t))
		var slide := smoothstep(0.22, 0.6, t)
		var hb := Basis(Vector3.UP, side * deg_to_rad(KD_TURN) * turn)  # (the wrist about the forearm's axis)
		if i < m.hands.size() and not (i == 0 and m.gun_two_hand and m._two_k > 0.0):  # (the one gun's support hand: its wrist is MechModel._support_fist's)
			m.hands[i].basis = hb * MechModel.hand_rest(i)
		var sheathed := Vector3(side * SHEATH_AT.x, SHEATH_AT.y, SHEATH_AT.z)
		var held := Vector3(side * KD_HELD.x, KD_HELD.y, KD_HELD.z)
		var tilt := Basis(Vector3.BACK, -side * deg_to_rad(KD_TILT) * slide)
		var wrist: Vector3 = m._grip
		if t <= 0.0:
			kn.transform = Transform3D(Basis.IDENTITY, sheathed)
		elif slide < 1.0:
			# (out of the sheath along the forearm, then in to the palm, the wrist turned to take it)
			var p := sheathed.lerp(Vector3(sheathed.x, held.y, sheathed.z), smoothstep(0.0, 0.7, slide)).lerp(held, smoothstep(0.6, 1.0, slide))
			kn.transform = Transform3D(hb * tilt, wrist + hb * (p - wrist)) if slide > 0.6 else Transform3D(tilt, p)
		else:
			kn.transform = Transform3D(hb * tilt, wrist + hb * (held - wrist))  # (in the hand: turning back with the wrist)


## One mesh and material for the hands, cockpit and forearm mounts.
static func knife() -> Array:
	if _knife.is_empty():
		var src := load(KNIFE_MESH) as ArrayMesh
		_knife = [WeaponMeshes.copy_surfaces(src), src.surface_get_material(0)]
	return _knife


## The Type-65's size in the hand, by machine (the EXcaliburK117 machines have larger hands,
## and their forearm knife housings hid all but its tip: the Developer 2026-11-11, the knife ready pose).
const KNIFE_K := {"f4": 1.5, "j16": 1.5, "f16": 1.5, "f15": 1.5, "t94": 1.5}


## Type-65 forward grip. The knife's +Y runs from the little finger
## through the index finger. Both the drawn model and the hit tests share it.
static func hold_knife(m: MechModel, i: int) -> void:
	for k in mini(2, m.rifles.size()):
		var rn: Node3D = m.rifles[k]
		var kn := rn.get_node_or_null("knife") as Node3D
		if k != i:
			for nm in ["knife", "knife_fist"]:
				var old := rn.get_node_or_null(nm)
				if old != null:
					rn.remove_child(old)
					old.queue_free()
			continue
		if kn != null:
			continue
		var rtype := Livery.gun_of(m.livery, k) if m.livery.has("rifle") else RIFLE  # (this hand's own gun: list item 40)
		var g0: Vector3 = WeaponMeshes.info(rtype, "grip", Vector3(0, 0.82, -0.2))
		var gb := Basis(Vector3.RIGHT, -float(WeaponMeshes.info(rtype, "rake", 0.0)))
		var mpos: Vector3 = WeaponMeshes.info(rtype, "mesh_pos", MechModel.RIFLE_MESH_POS) + TsfHands.grip_offset(m, rtype, k == 0)
		var grip := mpos + g0 * MechModel.RIFLE_MESH_SCALE
		if TsfHands.has(m):
			var side := "l" if k == 0 else "r"
			var hand := TsfHands.grip_xf(m, side, rtype)
			var fist := TsfHands.posed_fist(m, side, "knife")
			grip = hand * (fist[0] as Vector3)
			var axis := (hand.basis * (fist[4] as Vector3)).normalized()
			var back := (gb.z - axis * axis.dot(gb.z)).normalized()
			gb = Basis(axis.cross(back), axis, back)
		var mi := MeshInstance3D.new()
		mi.name = "knife"
		mi.mesh = knife()[0]
		mi.material_override = knife()[1]
		mi.transform = Transform3D(gb.scaled_local(Vector3.ONE * float(KNIFE_K.get(m.style, 1.0))), grip)
		rn.add_child(mi)
		if TsfHands.has(m):
			continue  # (its own hand closes on the handle: TsfHands)
		var f := MeshInstance3D.new()
		f.name = "knife_fist"
		f.mesh = sword_fist(m, k == 0)
		f.material_override = m.armour_material(null, true)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.transform = Transform3D(gb.scaled(Vector3.ONE * sqrt(sword_scale)), grip)
		rn.add_child(f)
	if i != m.knife_hand and not m.sword_two_hand:  # the knife fighter's stance (the Developer 2026-11-11, EXcaliburK117's Jian 8 CQC ready pose): STANCE_PRESETS "v3_knife", the knife side's foot leading
		m.stance_xf()  # (eased in and out, not snapped: MechModel.stance_xf)
		if i >= 0:
			var c := m._stance_of(MechModel.STANCE_PRESETS["v3_knife" if i == 1 else "v3_knife_l"])
			m._stc_idle = c
			m._stc_brace = c
			m._brace_set = -1.0  # (blended in on the next frame)
		else:
			m._apply_stance()
	m.knife_hand = i
	m._hands_state()


## The Type-79's mesh alone (sword()[0]; wear its baked material, sword()[1]).
static func sword_mesh() -> ArrayMesh:
	return sword()[0]


## Puts the Type-79 in the right fist in place of its rifle (on), or gives the rifle back (off). The
## fingers stay (they close round the sword's grip as round the rifle's). two_hand: the left rifle goes
## too and both fists take the grip (sword_pose: MechModel.sword_two_hand); else the left keeps its gun.
static func hold_sword(m: MechModel, on: bool, two_hand := false) -> void:
	var was := m.sword_two_hand
	m.sword_two_hand = on and two_hand
	if m.sword_two_hand and not was:  # the swordsman's stance (STANCE_PRESETS "v3_sword"), braced or not
		var c := m._stance_of(MechModel.STANCE_PRESETS["v3_sword"])
		m._stc_idle = c
		m._stc_brace = c
		m._brace_set = -1.0  # (blended in on the next frame)
	elif was and not m.sword_two_hand:
		m._apply_stance()  # (V3's own rest / brace again)
	m.sword_held = on
	if on and m.sword_node() == null:
		if m.hand_sword == 0 and not m.shield_fitted and not m.style_state.has("pylon_sword2"):
			m.sword_from = sword_home(m)  # (one sword: off its own pylon, the left's when it's the only one there; the AI's, the other players')
		m.sword_hand = m.sword_from if m.sword_draw_hand < 0 else m.sword_draw_hand  # (a fresh draw: into the hand of the pylon's side, the right unless LMB+5; or the free other hand reaching across, the Developer 2026-11-18)
	var rn: Node3D = m.rifles[m.sword_hand]
	var sw: MeshInstance3D = rn.get_node_or_null("sword")
	if on and sw == null:
		sw = MeshInstance3D.new()
		sw.name = "sword"
		sw.mesh = sword()[0]
		sw.material_override = sword()[1]
		sw.transform = _sword_in_hand(m)
		sw.scale = Vector3.ONE * sword_scale  # (about the grip's middle: the sword's origin)
		rn.add_child(sw)
		for i in (0 if TsfHands.has(m) else 2):  # the fists closed on its grip (the right under the guard, the left by the pommel; a model with finger hands closes its own, TsfHands)
			var f := MeshInstance3D.new()
			f.name = "fist_l" if i == 0 else "fist_r"
			f.mesh = sword_fist(m, i == 0)
			f.material_override = m.armour_material(null, true)
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sw.add_child(f)
		_place_fists(sw, m.sword_hand)
	m._hands_state()  # (which hand shows what: the rifles, the bare hands, the sword in hand or on its pylon)


## The SECOND sword (dual swords, the Developer 2026-10-17): on the left hand's node, "sword2", its own fists
## (the left under the guard); on: true makes it (once), false removes it.
static func hold_sword2(m: MechModel, on: bool) -> void:
	m.sword2_held = on
	var rn: Node3D = m.rifles[0]
	var sw := rn.get_node_or_null("sword2") as MeshInstance3D
	if on and sw == null:
		sw = MeshInstance3D.new()
		sw.name = "sword2"
		sw.mesh = sword()[0]
		sw.material_override = sword()[1]
		sw.transform = _sword_in_hand(m, 0)
		sw.scale = Vector3.ONE * sword_scale
		rn.add_child(sw)
		for i in (0 if TsfHands.has(m) else 2):  # (a model with finger hands closes its own, TsfHands)
			var f := MeshInstance3D.new()
			f.name = "fist_l" if i == 0 else "fist_r"
			f.mesh = sword_fist(m, i == 0)
			f.material_override = m.armour_material(null, true)
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sw.add_child(f)
		_place_fists(sw, 0)
	elif not on and sw != null:
		rn.remove_child(sw)
		sw.queue_free()
	m._hands_state()


## HAND-CARRIED Type-79s (the livery's "hand_sword", the Developer 2026-10-20): the hand mask read off the livery
## and, at the end of the model's build, the swords put in those hands at rest (the same Blender sword and fists
## as a drawn one: hold_sword / hold_sword2), nothing on the pylons touched. Every MechModel does it: the
## player's, the wing's, the other players', the hangar's.
const HAND_SWORD_MASK := {"right": 2, "left": 1, "both": 3, "two": 2}
static func hand_sword_mask(liv: Dictionary) -> int:
	return int(HAND_SWORD_MASK.get(String(liv.get("hand_sword", "none")), 0))


## EMPTY HANDS (the Developer 2026-11-16: "an option for empty hand"): the livery's "hand_empty" (Livery.empty_mask): that hand
## has no rifle from the launch, in it or on its hip; it hangs free (the pod carry's "gun let go", MechModel.gun_dropped, without
## the throw). Weapons fires no gun for it (hand_gun_out), the wing's AI neither (rifle_out). Every MechModel, every style.
static func fit_empty_hands(m: MechModel) -> void:
	var em := Livery.empty_mask(m.livery)
	for i in mini(2, m.rifles.size()):
		if em & (1 << i) and not m.gun_dropped[i]:
			m.gun_dropped[i] = true
			m.holster_hand(i, true, false)


static func fit_hand_swords(m: MechModel) -> void:
	m.hand_sword = hand_sword_mask(m.livery)
	m.hand_sword_two = String(m.livery.get("hand_sword", "")) == "two"
	if m.hand_sword != 0 and m.rifles.size() >= 2:
		hold_hand_swords(m)


## The hand-carried swords in their hands at rest (again: after a forced stow, out of the machine and back in).
## "right" / "left": that hand, one-handed (the other its gun or the Type-92); "both": one in each (dual);
## "two": the right's, both hands on the grip, the left rifle on its hip.
static func hold_hand_swords(m: MechModel) -> void:
	if m.hand_sword == 0:
		return
	m.sword_draw_hand = -1  # (into their own hands, never a reach across)
	if m.hand_sword == 3:
		m.sword_from = 1
		if m.sword_node() != null and m.sword_hand != 1:
			set_sword_hand(m, 1)  # (a second one taken with the first in the left: that hand's is sword2)
		hold_sword(m, true, true)
		hold_sword2(m, true)
		m.sword_one_hand = true
		m.sword2_act = ""
		m.sword2_u = 1.0
	else:
		m.sword_from = 0 if m.hand_sword == 1 else 1
		if m.sword_node() != null and m.sword_hand != m.sword_from:
			set_sword_hand(m, m.sword_from)
		hold_sword(m, true, true)
		m.sword_one_hand = not m.hand_sword_two
		if m.hand_sword_two and not m.holster_arm[0]:
			m.holster_hand(0, true, false)
	m.sword_act = ""
	m.sword_u = 1.0
	m._hands_state()


## WHAT'S IN HAND i (0 left, 1 right): "shield", "sword" (hand-carried), "pylon_sword" (drawn off a pylon: it goes back there), "rifle",
## "hip" (its rifle on the hip), "" nothing. For dropping it, and for what a supply container's gear takes the place of.
static func hand_item(m: MechModel, i: int) -> String:
	if i < 0 or i >= m.rifles.size():
		return ""
	if m.shield_fitted and m.shield_side == i:
		return "shield"
	if m.hand_sword & (1 << i):
		return "sword"
	if m.hand_sword == 0 and ((m.sword_held and (m.sword_hand == i or not m.sword_one_hand)) or (i == 0 and m.sword2_held)):
		return "pylon_sword"
	if m.gun_dropped[i] or (i == m.shield_side and m.shield_gone) or (i == 0 and m.gun_two_hand):
		return ""
	return "hip" if m.holster_arm[i] else "rifle"


## Hand i lets go of what it holds (the drop key, a swap at a supply container): it falls and lies there a while, the hand's empty.
## The model only, on every machine; the player's own state is SwordCqb.let_go_hand's. What went ("" nothing could).
static func let_go(m: MechModel, i: int) -> String:
	var it := hand_item(m, i)
	match it:
		"shield":
			var shn: Node3D = m.style_state.get("v3_shield")
			if shn != null and shn.is_inside_tree():
				for c in shn.get_children():
					if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
						m.set_meta("gg_husk", ShieldHusk.drop(c, m.get_parent(), m.global_basis * Vector3(-3.0 if i == 0 else 3.0, 1.0, 0.0), false))  # (GearGround's to take over)
						break
			set_shield(m, false)
			m.shield_gone = true
			m.shield_block = false
			m.shield_broken = false
			m.gun_dropped[i] = true
			m.holster_hand(i, true, false)
		"sword":
			var sw: Node3D = m.sword_node() if m.sword_hand == i else m.sword2_node()
			if sw is MeshInstance3D and m.is_inside_tree():
				var bare := MeshInstance3D.new()  # (the blade alone: its node carries the fists)
				bare.mesh = (sw as MeshInstance3D).mesh
				bare.material_override = (sw as MeshInstance3D).material_override
				sw.get_parent().add_child(bare)
				bare.global_transform = sw.global_transform
				m._throw_debris(bare, i, 90.0)
				m._pdebris[-1]["what"] = "sword"
				bare.free()
			m.hand_sword &= ~(1 << i)
			_clear_hand_swords(m)
			m.gun_dropped[i] = true
			m.holster_hand(i, true, false)
			hold_hand_swords(m)  # (the other hand's, if it has one)
		"rifle", "hip":
			m.drop_gun(i)
			if not m._pdebris.is_empty():
				m._pdebris[-1]["what"] = "rifle"  # (GearGround._adopt)
		_:
			return ""
	return it


## The hand-carried swords out of the hands (hold_hand_swords puts back what hand_sword still says).
static func _clear_hand_swords(m: MechModel) -> void:
	m.hand_sword_two = false
	if m.sword2_held:
		hold_sword2(m, false)
	hold_sword(m, false)
	var old := m.sword_node()
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()
	m.sword_act = ""
	m.sword_one_hand = false


## What the two hands hold now, set outright (the rack panel's hand-to-hand move, RackPanel; every machine): each "rifle", "sword" or
## "" for empty; "shield" / "hip" leaves that hand as it is.
static func set_hands(m: MechModel, want: Array) -> void:
	var mask := 0
	for i in 2:
		if want[i] == "sword":
			mask |= 1 << i
	if mask != m.hand_sword:
		_clear_hand_swords(m)
		m.hand_sword = mask
	for i in 2:
		if want[i] in ["shield", "hip"]:
			continue
		if want[i] == "rifle":
			if m.gun_dropped[i]:
				take_rifle(m, i)
		elif not m.gun_dropped[i]:
			m.gun_dropped[i] = true
			m.holster_hand(i, true, false)
	hold_hand_swords(m)
	m._hands_state()


## Pylon i's Type 87 off it (on false: `fall`, it drops to the ground; else it's moved) or one put on it (on: one already there falls
## first). The rack panel's and a supply rack's (every machine); a hand's own rifle goes by rack_hand.
## A mod's gun there (never taken into a hand) falls for the Type 87 too (a player 2026-12-31: a pylon with another gun couldn't be swapped).
static func pylon_rifle(m: MechModel, i: int, on: bool, fall: bool) -> void:
	if pylon_has_gun(m, i):
		if fall and m.is_inside_tree():
			m._throw_debris((m.style_state["v3_t87"] as Array)[i], i, 90.0)
			m._pdebris[-1]["what"] = "rifle" if pylon_can_give(m, i) else "gun"
		pylon_swap(m, i, false)
	if on and pylon_can_take(m, i):
		pylon_swap(m, i, true)


## A rifle off a supply container's rack into the empty hand i (every machine).
static func take_rifle(m: MechModel, i: int) -> void:
	m.gun_dropped[i] = false
	if i == m.shield_side:
		m.shield_gone = false
	m.hand_sword_two = false
	if m.sword_held:
		m.sword_one_hand = true
	m.holster_arm[i] = false
	m._holster[i] = -1.0
	m._hands_state()


## The sword moved to hand h (1 right, 0 left: NOE's one-handed holds, the Developer 2026-10-16): its node
## onto that hand's, the same grip; that hand's fist under the guard.
static func set_sword_hand(m: MechModel, h: int) -> void:
	var sw := m.sword_node()
	m.sword_hand = h
	if sw == null or m.rifles.size() <= h:
		return
	sw.get_parent().remove_child(sw)
	m.rifles[h].add_child(sw)
	sw.transform = _sword_in_hand(m)
	sw.scale = Vector3.ONE * sword_scale
	_place_fists(sw, h)
	m._hands_state()


## The Type-79 stowed on the right pylon (the Developer 2026-10-15: the sword lives there): pinned on its
## slide, hilt up and blade down the back stowed; drawn (SwordMoves "draw"), the pylon swings it up over
## the shoulder and runs the hilt forward to the right hand. Hidden while it's in the hand.
## (tilted up a touch off the plate, the Developer 2026-10-27: the longer blade cleared the legs; tests --swordtilt=<deg>)
static var PYLON_SWORD_TILT := _arg_f("--swordtilt=", -10.0)  # (- : the tip back, off the calves)
static var PYLON_SWORD := Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + deg_to_rad(PYLON_SWORD_TILT)), PINT_SEAT + Vector3(0, 0.3, -0.6))


static func _arg_f(k: String, d: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k):
			return float(a.substr(k.length()))
	return d
static func build_pylon_sword(m: MechModel, side := 1, key := "") -> void:
	var pms: Array = m.style_state.get("v3_pint", [])
	if key == "":
		key = "pylon_sword" if side == 1 else "pylon_sword2"
	if pms.size() < 2 or m.style_state.has(key):
		return
	var jpm: Dictionary = pms[side]
	if jpm.get("jian", "sword") != "sword":
		return  # (the F-4's gun arm on that side: no sword on it)
	var sw := MeshInstance3D.new()
	sw.name = "pylon_sword"
	sw.mesh = sword()[0]
	sw.material_override = sword()[1]
	sw.transform = jpm["sword_xf"] if jpm.has("jian") else PYLON_SWORD  # (the F-4's: where the Jian's own sword sits, f4_jian_pylons.py)
	if jpm.has("jian"):
		jpm["sword"] = sw
	sw.scale = Vector3.ONE * sword_scale
	((pms[side] as Dictionary)["slide"] as Node3D).add_child(sw)
	m.style_state[key] = sw
	if key == "pylon_sword":
		m.style_state["pylon_sword_side"] = side


## The pylon the (first) sword lives on: 1 the right, as always, or 0 when the left pylon has the only one (the Developer
## 2026-11-16: each pylon picked on its own). A fresh draw comes off it into that side's hand (SwordCqb.sword_side).
static func sword_home(m: MechModel) -> int:
	return int(m.style_state.get("pylon_sword_side", 1))


## The style_state key of the sword on pylon i, "" none: "pylon_sword" (THE sword, on its home pylon) or "pylon_sword2" (the
## left's second, dual swords).
static func pylon_sword_key(m: MechModel, i: int) -> String:
	if i == sword_home(m):
		return "pylon_sword" if m.style_state.has("pylon_sword") else ""
	if i == 0 and m.style_state.has("pylon_sword2"):
		return "pylon_sword2"
	return ""


## The Type-87's pintle variant seated on a pylon's slide (the Developer 2026-10-15): its rail's pin holes
## on the slide's pins (the bracket, WeaponMeshes.T87P_PINS, at PINT_SEAT), at the hand gun's size
## (RIFLE_MESH_SCALE). Built as yoke (the pins: it turns on them to lay on the aim) <- gun (slides back on
## recoil) <- the mesh, and a muzzle flash; pose_t87 poses it. The gun stays clamped at its rail's middle
## (balanced on the slide); the SLIDE carries it: deployed it runs PYLON_T87_FWD forward along the plate
## (the butt clear of the shoulder), stowed PYLON_T87_TUCK down the rail (tucked in against the back).
const PYLON_T87_K := MechModel.RIFLE_MESH_SCALE
const PYLON_T87_FWD := PINT_PRESENT  # m the slide runs forward deployed (the Developer: the rail forward, not the gun in its clamp)
static var PYLON_RAIL_FWD := 2.4  # m the plate runs forward through the carrier deployed (--rail-fwd=<m> for tests)
const PYLON_CLAMP_T := 0.5  # s the clamps take to carry the gun forward up the rail, once it's out (pose_t87)
## (the Developer 2026-10-18, cockpit view: "retracting first, and the rotation down wouldn't really be visible") A gun
## pylon's deploy in two beats on the one servo: the fold over the shoulder over the first PYLON_FOLD_END of the
## eased travel (gun_fold), then the plate's run forward over the rest (pose_t87's pk); stowing, the run back first,
## then the fold. FpArms plays the same beats from the seat. (Other sessions work on CQB / the pintles: keep in step.)
const PYLON_FOLD_END := 0.7
static func gun_fold(d: float) -> float:
	return clampf(d / PYLON_FOLD_END, 0.0, 1.0)
const PYLON_T87_TUCK := 1.1  # m the slide runs down the plate's rail stowed (the Developer: tucked in, not sticking out)
## The muzzle in the yoke's frame (the 36 mm's mouth: WeaponMeshes.POINTS "type87v3" muzzle less the pins).
const PYLON_T87_MUZZLE := (Vector3(0, 1.11, -5.39) - WeaponMeshes.T87P_GUN_PINS) * 0.62  # (2026-11-12: the rebuilt gun, t87_v2.py)
const PYLON_T87_MUZZLE2 := (Vector3(0, 1.97, -4.09) - WeaponMeshes.T87P_GUN_PINS) * 0.62  # (the 120 mm's: "muzzle2")
const PYLON_T87_YAW := 70.0  # deg either side the yoke can lay
const PYLON_T87_PITCH := Vector2(-20.0, 20.0)  # (2026-10-18: +-20 on the posts; NOE's lean is taken out by the hinge, pyl_level)  # deg down / up
static func pylon_t87() -> Node3D:
	return pylon_gun("t87", false)


## The clamp posts under pylon gun `yoke` (posed): the turntable on its yaw, each post risen to its clamp's point on
## the gun (the low one home, the gun lifted by the other's rise; POST_EXT at most in clamp mode 1, the heads hinged
## for the rest), the heads and the jaws on the gun's pitch.
static func _pose_posts(m: MechModel, pm: Dictionary, yoke: Node3D) -> void:
	var pt := yoke.rotation.x
	var e := PINT_PIN_DZ * sin(pt)  # (the front clamp's rise over the seat, the rear's fall)
	if clamp_mode() != 3:
		e = clampf(e, -POST_EXT * 0.5, POST_EXT * 0.5)
	var lift := absf(e) + POST_CLEAR * absf(sin(pt))
	yoke.position = seat(m) + Vector3(0, lift, 0)
	# (perf pass 2026-10-17: far off (the model posed crudely: small on screen) the posts, stages and heads are hidden
	# and not posed; and none of it re-posed while the gun's lay hasn't moved)
	var small := m._crude
	if small != bool(pm.get("small_hid", false)):
		pm["small_hid"] = small
		for n: Node3D in pm["small"]:
			n.visible = not small
		pm["post_key"] = Vector3.INF
	var yt := yoke.transform
	(pm["jawl"] as Node3D).transform = yt.translated_local(Vector3(-0.3, 0, 0))  # (every pose: pose_pintle sets them back on the seat each frame;
	(pm["jawr"] as Node3D).transform = yt.translated_local(Vector3(0.3, 0, 0))  # skipped with the posts they jumped about, the flicker, 2026-10-18)
	var key := Vector3(pt, yoke.rotation.y, 1.0 if small else 0.0)
	if key.is_equal_approx(pm["post_key"]):
		return
	pm["post_key"] = key
	(pm["turn"] as Node3D).rotation = Vector3(0, yoke.rotation.y, 0)
	if not small:
		for ps: Array in pm["posts"]:
			var r: Vector3 = ps[1]
			# (each head under its clamp's point on the tilted gun: up by the lift and the tilt, along its slotted gland
			# the little the tilt draws the clamps in; the outer stage rising half as far)
			var up := lift + (e if r.z < 0.0 else -e)
			var dz := r.z * cos(pt) - r.z
			(ps[0] as Node3D).position = r + Vector3(0, up, dz)  # (its tube upright in its stage)
			(ps[2] as Node3D).position = (ps[3] as Vector3) + Vector3(0, up * 0.5, dz)
			(ps[4] as Node3D).rotation = Vector3(pt, 0, 0)  # (the head on its hinge, square under the gun)


## A pylon gun on its yoke: "t87" (the AC Type 87-P) or "ac57" (the 57 mm autocannon; left: its mirror
## image, the drum outboard). yoke (turns on the pins) <- gun (the body, jolts on recoil) <- barrel (the
## 57's shroud, barrel and brake: runs out deployed, slams back into the body each round), and a flash.
## (2026-10-16, the Developer: "a very slightly longer barrel (when deployed), which allows more retraction back
## when recoiling": the run 0.6 -> 0.85 m, the bare barrel and brake out of the shroud 15% longer deployed; the
## stroke 0.75 -> 1.05 m. Stowed: unchanged. At the stroke's end it sits 0.2 m behind where it sat stowed: the
## brake's collar still clear of the shroud's, the barrel's breech end still inside the receiver.)
const AC57_RUN := 0.85  # m the 57's inner barrel pokes out of the shroud deployed (the Developer: "not too far"; the shroud stays put)
const AC57_RECOIL := 1.05  # m it slams back on a round (into the shroud, past where it sat stowed)
const PYLON_AC57_MUZZLE := (WeaponMeshes.AC57_MUZZLE - Vector3(0, -0.05, 1.98)) * 0.62
## hand: the hand Type 87 itself, not the 87-P (the Developer 2026-11-11: the pintle variant mothballed, the F-4's gun arms carry
## the normal one, its rail's pins' place the same; a top-mounted firing variant to come).
static func pylon_gun(kind: String, left: bool, hand := false) -> Node3D:
	var yoke := Node3D.new()
	yoke.name = "pylon_" + kind
	yoke.set_meta("kind", kind)
	yoke.position = PINT_SEAT
	var gun := Node3D.new()
	gun.name = "gun"
	yoke.add_child(gun)
	var barrel := Node3D.new()
	barrel.name = "barrel"
	gun.add_child(barrel)
	var place := Transform3D(Basis.from_scale(Vector3.ONE * PYLON_T87_K), JIAN_GUN_AT if hand else -(WeaponMeshes.T87P_PINS if kind == "ac57" else WeaponMeshes.T87P_GUN_PINS) * PYLON_T87_K)
	if kind == "j8":
		pass  # (the F-4's gun arm: the Jian's gun is Blender's, plates() puts it on "gun")
	elif kind == "ac57":
		var pa := WeaponMeshes.ac57_parts(left)
		for k in ["body", "barrel", "stencil"]:
			if not pa.has(k):
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = pa[k]
			mi.material_override = pa["mat"]
			mi.transform = place
			(barrel if k == "barrel" else gun).add_child(mi)
	else:
		var g := MeshInstance3D.new()
		g.name = "t87mi"  # (its barrel's heat: MechModel.heat_mesh, FpArms)
		g.mesh = WeaponMeshes.t87()[0] if hand else WeaponMeshes.t87_pintle()[0]
		g.material_override = WeaponMeshes.t87()[1] if hand else WeaponMeshes.t87_pintle()[1]
		g.transform = place
		gun.add_child(g)
	var fl := MeshInstance3D.new()  # (the muzzle flash: a hot soft blob, a blink per round)
	fl.name = "flash"
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	fl.mesh = q
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_color = Color(1.0, 0.7, 0.3, 0.9)
	fl.material_override = fm
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fl.position = _gun_muzzle(kind, false) + Vector3(0, 0, -0.9)
	if hand:  # (the hand Type 87 in the gun arm's yoke: its own muzzle there)
		yoke.set_meta("muzzle", (WeaponMeshes.info("type87v3", "muzzle") as Vector3) * PYLON_T87_K + JIAN_GUN_AT)
		fl.position = yoke.get_meta("muzzle") + Vector3(0, 0, -0.9)
	fl.visible = false
	barrel.add_child(fl)
	return yoke


## THE PYLON GUNS (list item 6, moistbobo's ask): pylon gun `yoke` (pylon_gun's "t87") dressed as a registry gun with a "pylon" block
## (Equipment._pylon): its model in the 87-P's place, where a Type 87 sits on that pylon (hand: the F-4's gun arm's, JIAN_GUN_AT; else
## the 87-P's pins), then its file's "offset" / "rot" / "scale"; its muzzle (the rounds, the flash) from its own "muzzle" point. The
## yoke keeps kind "t87" (it lays, recoils and flashes as the 87-P does) and is marked "mod" with the id (never taken down into a hand:
## pylon_can_give). id "" (or a gun that can't ride a pylon) on a dressed yoke: back to the game's gun (the seat's copy, an
## operation's refit). The machine (build_pylon_t87) and the seat (FpArms.mirror_pylons) both.
static func dress_pylon_gun(yoke: Node3D, id: String, hand: bool) -> void:
	var py: Dictionary = Equipment.gun(id).get("pylon", {}) if id != "" else {}
	var mi := yoke.get_node_or_null("gun/t87mi") as MeshInstance3D
	if mi == null or (py.is_empty() and not yoke.has_meta("mod")):
		return
	var base := Transform3D(Basis.from_scale(Vector3.ONE * PYLON_T87_K), JIAN_GUN_AT if hand else -WeaponMeshes.T87P_GUN_PINS * PYLON_T87_K)
	var place := base
	var em: Array = WeaponMeshes.t87() if hand else WeaponMeshes.t87_pintle()
	var mz: Vector3 = (WeaponMeshes.info("type87v3", "muzzle") as Vector3) * PYLON_T87_K + JIAN_GUN_AT if hand else PYLON_T87_MUZZLE
	if py.is_empty():
		yoke.remove_meta("mod")
	else:
		place = base * Transform3D(Basis.from_euler((py["rot"] as Vector3) * (PI / 180.0)).scaled(Vector3.ONE * float(py["scale"])), py["offset"])
		em = WeaponMeshes.equip_gun(id)
		mz = place * (WeaponMeshes.info(id, "muzzle", Vector3(0, 1.11, -5.39)) as Vector3)
		yoke.set_meta("mod", id)
	mi.mesh = em[0]
	mi.material_override = em[1]
	mi.transform = place
	if hand or not py.is_empty():
		yoke.set_meta("muzzle", mz)
	elif yoke.has_meta("muzzle"):
		yoke.remove_meta("muzzle")  # (the 87-P's own: _gun_muzzle)
	var fl := yoke.get_node_or_null("gun/barrel/flash") as Node3D
	if fl != null:
		fl.position = mz + Vector3(0, 0, -0.9)


## A pylon gun's muzzle in its barrel node's frame.
static func _gun_muzzle(kind: String, alt: bool) -> Vector3:
	if kind == "j8":
		return Vector3.ZERO  # (its yoke's own: _yoke_muzzle)
	if kind == "ac57":
		return PYLON_AC57_MUZZLE
	return PYLON_T87_MUZZLE2 if alt else PYLON_T87_MUZZLE


## The pylon guns on a model: sides [left, right] (Livery.pylon_sides), a gun built where a side is "t87" / "ac57".
## (tests: --pylon-kinds=<left>,<right>, e.g. t87,ac57: a different gun each side, the picture only)
static func pylon_kind(i: int, kind: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pylon-kinds="):
			var ks := a.get_slice("=", 1).split(",")
			if i < ks.size() and ks[i] in ["t87", "ac57"]:
				return ks[i]
	return kind


static func build_pylon_t87(m: MechModel, sides: Array = ["t87", "t87"]) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rail-fwd="):
			PYLON_RAIL_FWD = float(a.get_slice("=", 1))
	var out := []
	var dormant := [null, null]
	var pms: Array = m.style_state.get("v3_pint", [])
	for i in pms.size():
		var kind := String(sides[i]) if i < sides.size() else "none"
		var asleep := kind == "none" and racks(m)  # (an empty pylon: its gun built hidden, for a hand's rifle racked there)
		if not (kind in ["t87", "ac57"] or asleep) or (pms[i] as Dictionary).get("jian", "gun") != "gun":
			out.append(null)  # (a sword's pylon, or an empty one)
			continue
		var pm: Dictionary = pms[i]
		if asleep:
			kind = "t87"
		var y := pylon_gun("t87" if pm.has("jian") else pylon_kind(i, kind), i == 0, pm.has("jian"))
		if not asleep:
			dress_pylon_gun(y, Livery.pylon_gun(m.livery, i), pm.has("jian"))  # (a mod's gun in the 87-P's place: list item 6)
		(pm["slide"] as Node3D).add_child(y)
		if pm.has("jian"):  # (the F-4's gun arm: the hand Type 87, the 87-P's pins' place on the yoke, about the hex plate's hole)
			y.transform = Transform3D(Basis(pm["yoke_q"]), pm["yoke_at"])
			pm["gajaw" + String(pm["side"])] = y  # (the Jian's jaws on the yoke: they turn with the gun, it stays seated in them)
			m._items[y] = []  # (built here, not by _node: the jaws' meshes merged onto it as onto any part)
		if asleep:
			y.visible = false
			dormant[i] = y
			out.append(null)
			continue
		out.append(y)
	m.style_state["v3_t87"] = out
	m.style_state["v3_t87_dormant"] = dormant


## Can pylon i take a gun (an empty one, with its hidden gun) / give one up (its gun out on it)?
static func pylon_can_take(m: MechModel, i: int) -> bool:
	var dm: Array = m.style_state.get("v3_t87_dormant", [])
	return i < dm.size() and dm[i] != null
static func pylon_can_give(m: MechModel, i: int) -> bool:
	return pylon_has_gun(m, i) and not ((m.style_state["v3_t87"] as Array)[i] as Node3D).has_meta("mod")  # (a mod's pylon gun stays on its pylon: list item 6)


## A gun out on pylon i that a Type 87 can take the place of: a Type 87, or a mod's gun in its place (not the 57 mm).
static func pylon_has_gun(m: MechModel, i: int) -> bool:
	var ys: Array = m.style_state.get("v3_t87", [])
	return i >= 0 and i < ys.size() and ys[i] != null and String((ys[i] as Node3D).get_meta("kind", "t87")) == "t87"


## THE PYLON HOLSTER's swap on the machine: pylon i's gun shown (on: a hand's rifle racked there) or hidden (taken into a hand), the
## livery's load with it (Livery.pylon_with); the pylon drawn as its pieces from then on (its baked rest mesh was the old load's).
## The gun is the pylon's own Type 87 (the 87-P on the Kagerou / V3, the hand Type 87 itself in the F-4's gun arm): a rifle racked
## there becomes it, and it becomes the hand's rifle when taken. Returns false if there was nothing to do.
static func pylon_swap(m: MechModel, i: int, on: bool) -> bool:
	var ys: Array = m.style_state.get("v3_t87", [])
	var dm: Array = m.style_state.get("v3_t87_dormant", [null, null])
	if i < 0 or i >= ys.size():
		return false
	var y: Node3D = dm[i] if on else ys[i]
	if y == null:
		return false
	ys[i] = y if on else null
	dm[i] = null if on else y
	m.style_state["v3_t87_dormant"] = dm
	y.visible = on
	if not on and y.has_meta("mod"):  # (a mod's gun gone for good: the yoke is the game's own Type 87 again, for the next one put there)
		dress_pylon_gun(y, "", jian(m))
		var pg := Livery.pylon_guns(m.livery)
		pg[i] = ""
		if pg == ["", ""]:
			m.livery.erase("pylon_guns")
		else:
			m.livery["pylon_guns"] = pg
	m._pkick[i] = 0.0
	m._pflash[i] = 0.0
	m.livery["pintle"] = Livery.pylon_with(String(m.livery.get("pintle", Livery.PINTLE_DEFAULT)), i, "t87" if on else "none")
	_unmerge(m, i)
	pylon_modes(m)
	m._v3_pkey[i] = Vector4.INF
	m._v3_mkey[i] = Vector4.INF
	return true


## Pylon i's baked rest / deployed meshes freed, its pieces drawn live from now on (the load they baked has changed).
static func _unmerge(m: MechModel, i: int) -> void:
	var pmg: Array = m.style_state.get("v3_pmerge", [])
	if i < pmg.size() and pmg[i] != null:
		var d: Dictionary = pmg[i]
		for k in ["mi", "dmi", "dmi0"]:
			if d[k] != null:
				(d[k] as Node).queue_free()
		for mi: MeshInstance3D in d["pieces"]:
			mi.visible = true
		for mi: MeshInstance3D in d["chain"]:
			mi.visible = true
		pmg[i] = null
	m._v3_pkey[i] = Vector4.INF
	m._v3_mkey[i] = Vector4.INF


## Pylon i's gun torn off (PilotMech.pintle_state 2) or back: the gun on it hidden, its baked meshes (which have the gun in them)
## dropped for the live pieces (the Developer's playtest 2026-11-20, the F-4: "pintles lost but i actually still have them").
static func pylon_torn(m: MechModel, i: int, torn: bool) -> void:
	var ys: Array = m.style_state.get("v3_t87", [])
	if i >= ys.size() or ys[i] == null:
		return  # (no gun on it: taken into a hand, or a sword's)
	(ys[i] as Node3D).visible = not torn
	_unmerge(m, i)


## THE PYLON HOLSTER over the shoulder (the Developer 2026-11-16: "the same way the pylon sword draw works"): pylon i's deploy as a
## holster move swings it up over the shoulder (u: SwordMoves.pylon_up, 0 its own deploy d .. 1 at the hand): the Kagerou's folded
## over level (gun_fold's end, the plate not run forward); the F-4's gun arm up onto the overhead's place over the shoulder (in the
## forward layout too, _rack_over: the overhead's swing, its links; deployed forward, it's taken where it is).
static func rack_deploy(m: MechModel, i: int, d: float, u: float) -> float:
	var pm: Dictionary = (m.style_state.get("v3_pint", []) as Array)[i]
	if pm.has("jian"):
		if _rack_over(m, i):
			return u
		return maxf(d, u) if String(pm.get("mode", "")) == "over" else d
	return lerpf(d, PYLON_FOLD_END, u)


## The F-4's forward-layout gun arm stowed: the holster swings it on the overhead's way (its own runs forward under the shoulder).
static func _rack_over(m: MechModel, i: int) -> bool:
	var pm: Dictionary = (m.style_state.get("v3_pint", []) as Array)[i]
	if not pm.has("over") or String(pm.get("mode", "")) == "over" or m.pintle_deploy.x > 0.0:
		return false
	if not pm.has("rack_pm"):
		var rp := pm.duplicate()  # (the same nodes; the overhead's place and links)
		rp.merge(pm["over"], true)
		rp["mode"] = "over"
		rp.erase("qh")
		pm["rack_pm"] = rp
	return true


## Where hand h takes pylon i's gun as a holster move has it (MechModel._holster_pose): {"at": the hand's grip there (torso frame: the
## hand's own rifle laid over the pylon's, the same gun at the hand-over), "b": the gun's lie (the model's frame)}; {} none (out of the
## tree, no gun).
static func rack_grip(m: MechModel, i: int, h: int) -> Dictionary:
	var y = (m.style_state.get("v3_t87", [null, null]) as Array)[i] if i < (m.style_state.get("v3_t87", []) as Array).size() else null
	if y == null:
		y = (m.style_state.get("v3_t87_dormant", [null, null]) as Array)[i]
	if y == null or not (y as Node3D).is_inside_tree() or not m.torso.is_inside_tree():
		return {}
	var gm := (y as Node3D).get_node_or_null("gun/t87mi") as Node3D
	var gx: Transform3D = gm.global_transform if gm != null else (y as Node3D).global_transform
	var gb := gx.basis.orthonormalized()
	var at := gx.origin
	var hm := _rifle_mesh(m.rifles[h]) if h < m.rifles.size() else null
	if hm != null:  # (the hand's rifle node from its mesh: the mesh's place on it, less the finger hand's wrist)
		at -= gb * (hm.transform.origin - TsfHands.gun_wrist(m, h).origin)
	return {"at": m.torso.to_local(at), "b": m.global_basis.orthonormalized().inverse() * gb}


## Pose pylon i's gun for deploy d (after pose_pintle): stowed, the slide runs it down the rail (tucked
## in against the back); deployed, the slide runs it forward along the plate and it's laid on the aim
## (yaw / pitch off the slide, as the old pintles' yokes: MechModel._pintle_aim), with its recoil and flash;
## the 57's barrel runs out as it settles and slams back into the body on each round.
static func pose_t87(m: MechModel, i: int, d: float, dt: float, aim := true, rack := -1.0) -> void:
	var ys: Array = m.style_state.get("v3_t87", [])
	if i >= ys.size():
		return
	var yoke: Node3D = ys[i]
	if yoke == null and rack >= 0.0:  # (THE PYLON HOLSTER: an empty pylon's arm swung up for a hand's rifle, or back down without it)
		yoke = (m.style_state.get("v3_t87_dormant", [null, null]) as Array)[i]
	if yoke == null:
		return
	var kind := String(yoke.get_meta("kind", "t87"))
	var dd := clampf(d, 0.0, 1.0)
	var slide := yoke.get_parent() as Node3D
	var jpm: Dictionary = (m.style_state["v3_pint"] as Array)[i]
	if jpm.has("jian"):  # (the F-4's gun arm: the V opens out, the gun laid level forward inside the arm, then on the aim)
		if rack >= 0.0 and _rack_over(m, i):
			_pose_jian_over(m, jpm["rack_pm"], dd)  # (the holster's swing: up over the shoulder, the overhead's way)
		else:
			_pose_jian_arm(m, jpm, dd)
			if jpm.has("l1"):
				_jian_slot(m, i, jpm, dd, dt)  # (PINTLE AUTO: swung round to the side or behind the back)
		m.pyl_clamp[i] = 1.0 if dd >= 0.98 else 0.0
		m.pyl_rem[i] = 0.0
		yoke.position = jpm["yoke_at"]
		var yq := Basis(jpm["yoke_q"] as Quaternion)
		if dd > 0.0 and aim:
			jpm["lay_from"] = slide.basis  # (the arm's pose before the lay: relay() lays it again once the chest has turned)
			jpm["lay_f"] = Engine.get_process_frames()
			jpm["lay_dd"] = dd
		else:
			jpm["lay_f"] = -1
		_jian_lay(m, i, jpm, yoke, slide, yq, dd, aim)
		_pylon_gun_fx(m, i, yoke, kind, dd, dt)
		# (the clamp kicks too, a little: the Developer 2026-11-18, "pintle guns recoil but the clamp they are in doesnt, which
		# looks odd". The plate and its jaws jolt back along the bore by JIAN_CLAMP_KICK of the gun's stroke, off the arm's knuckle;
		# the gun's own stroke in the jaws is less by as much, so the muzzle's travel is unchanged)
		if not jpm.has("slide_at"):
			jpm["slide_at"] = slide.position
		var ck: float = m._pkick[i] * PYLON_T87_STROKE * JIAN_CLAMP_KICK
		slide.position = (jpm["slide_at"] as Vector3) + slide.basis * (yoke.basis * Vector3(0, 0, ck))
		if kind != "ac57":
			var g := yoke.get_node("gun") as Node3D
			g.position.z -= ck
		return
	# (the clamps on the slide hold the gun and carry it: the Developer 2026-10-17, "the clamps go forward and the
	# gun goes forward as a result". Once the rail's out, the slide runs the clamps, and the gun in them, forward
	# up it as a beat of its own, PYLON_CLAMP_T; stowing, back fast)
	m.pyl_clamp[i] = move_toward(m.pyl_clamp[i], 1.0 if dd >= 0.98 else 0.0, dt / (PYLON_CLAMP_T if dd >= 0.98 else 0.15))
	# (the Developer 2026-10-17, back to the whole white plate running forward, level, once it's folded over:
	# PYLON_RAIL_FWD m, through the carrier on the second hinge (its rollers in the plate's tracks) till the end stop
	# catches; then the clamps' carriage runs the gun forward along the rail, PYLON_T87_FWD)
	var pk := smoothstep(PYLON_FOLD_END, 1.0, dd)  # (after the fold: gun_fold)
	var run := smoothstep(0.0, 1.0, m.pyl_clamp[i])
	var plate := (slide.get_parent() as Node3D).get_parent() as Node3D
	# (the Developer 2026-10-18: "change the autocannon back to its prior position, the more forward version was just
	# to be for the machine guns": the 57's plate stays put, its clamps carry it forward along the rail as before)
	var rail_fwd := 0.0 if kind == "ac57" else PYLON_RAIL_FWD
	plate.position = Vector3(0, 0, -rail_fwd * pk)
	slide.position.z += PYLON_T87_TUCK * (1.0 - smoothstep(0.0, 0.6, dd)) - PYLON_T87_FWD * run
	m.pyl_rem[i] = PYLON_T87_FWD * (1.0 - run)  # (how far the clamps still have to carry the gun: FpArms shows it from the seat)

	yoke.position = seat(m)
	if dd > 0.0 and aim:  # (aim false: the build's bake, out of the tree: laid level)
		var want: Vector3 = m.pyl_auto_dir[i]
		if want == Vector3.ZERO:
			want = m.global_basis.orthonormalized() * (Basis(Vector3.UP, m._aim_y.x) * Basis(Vector3.RIGHT, m._aim_p.x) * Vector3.FORWARD)
		var l := (slide.global_basis.orthonormalized().inverse() * want).normalized()
		var yaw := clampf(atan2(-l.x, -l.z), -deg_to_rad(PYLON_T87_YAW), deg_to_rad(PYLON_T87_YAW))
		var pitch := clampf(asin(clampf(l.y, -1.0, 1.0)), deg_to_rad(PYLON_T87_PITCH.x), deg_to_rad(PYLON_T87_PITCH.y))
		var lay := smoothstep(0.7, 1.0, dd)  # (lays on the aim only as the swing finishes)
		if clamp_mode() == 2:
			pitch = clampf(pitch, -asin(POST_EXT * 0.5 / PINT_PIN_DZ), asin(POST_EXT * 0.5 / PINT_PIN_DZ))
		yoke.rotation = Vector3(pitch * lay, yaw * lay, 0.0)
	else:
		yoke.rotation = Vector3.ZERO
	var pm2: Dictionary = (m.style_state["v3_pint"] as Array)[i]
	if pm2.has("posts"):
		_pose_posts(m, pm2, yoke)
	_pylon_gun_fx(m, i, yoke, kind, dd, dt)


## The F-4's gun arm laid on the aim (or its own PINTLE AUTO target): the plate swivelled on the arm's end knuckle.
static func _jian_lay(m: MechModel, i: int, jpm: Dictionary, yoke: Node3D, slide: Node3D, yq: Basis, dd: float, aim: bool) -> void:
	if dd > 0.0 and aim:
		if _aim_log < 0:
			_aim_log = 1 if "--pylaimlog" in OS.get_cmdline_user_args() else 0
			_lay_yoke = "--jian-lay=yoke" in OS.get_cmdline_user_args()  # (tests: the old lay, the yoke turning in the plate, A/B)
		var mb := m.global_basis.orthonormalized() * m.lean_comp.inverse()  # (the Forefront style's drawn lean taken out: laid on the aim, not the lean)
		var auto_d: Vector3 = m.pyl_auto_dir[i]
		var in_slot := m.pyl_slot_k[i] > 0.5
		# Only yoke aiming, slot tracking and the debug log use the raw direction.
		var want := auto_d
		if auto_d == Vector3.ZERO and (_lay_yoke or in_slot or _aim_log == 1):
			want = mb * (Basis(Vector3.UP, m._aim_y.x) * Basis(Vector3.RIGHT, m._aim_p.x) * Vector3.FORWARD)
		var lim: Vector3 = JIAN_AIM.get(String(jpm.get("mode", "over")), JIAN_AIM["over"])
		var lay := smoothstep(0.96, 1.0, dd)  # (once it's home: no aiming as it runs in through the gap)
		lay *= 1.0 - sin(PI * clampf(m.pyl_slot_k[i], 0.0, 1.0))  # (PINTLE AUTO: laid level while it swings to or from a layout)
		if in_slot and auto_d == Vector3.ZERO:  # (swung to a layout with no target of its own: at rest on its posed plate, not laid on the reticle; the Pose Lab, the Developer 2026-11-18)
			lay = 0.0
		var pitch := 0.0
		var yaw := 0.0
		if _lay_yoke:
			lim = Vector3(10.0, -12.0, 12.0) if String(jpm.get("mode", "")) == "fwd" else lim  # (the old arc, about the plate)
			var l0 := ((slide.global_basis.orthonormalized() * yq).inverse() * want).normalized()
			yaw = clampf(atan2(-l0.x, -l0.z), -deg_to_rad(lim.x), deg_to_rad(lim.x))
			pitch = clampf(asin(clampf(l0.y, -1.0, 1.0)), deg_to_rad(lim.y), deg_to_rad(lim.z))
			yoke.basis = yq * Basis.from_euler(Vector3(pitch * lay, yaw * lay, 0.0))
		else:
			# (JIAN_AIM is the aim's arc about level, the machine's: the plate's deployed lie is a few degrees off it (the
			# torso's lean), which the old arc, about the plate, spent: the forward guns laid 7 degrees up just to shoot level,
			# 5 left above it (the Developer 2026-11-15: "the pintles deployed forward dont track upward at all"). The lay
			# takes that tilt out first, then the aim within the arc; the plate never more than JIAN_PLATE_MAX off its lie.)
			var ca := want
			if not in_slot:
				var ay := m._aim_y.x
				var ap := m._aim_p.x
				if auto_d != Vector3.ZERO:
					var la := (mb.inverse() * auto_d).normalized()
					ay = atan2(-la.x, -la.z)
					ap = asin(clampf(la.y, -1.0, 1.0))
				ca = mb * (Basis(Vector3.UP, clampf(ay, -deg_to_rad(lim.x), deg_to_rad(lim.x))) * Basis(Vector3.RIGHT, clampf(ap, deg_to_rad(lim.y), deg_to_rad(lim.z))) * Vector3.FORWARD)
			var l := ((slide.global_basis.orthonormalized() * yq).inverse() * ca).normalized()
			var pm_ := deg_to_rad(JIAN_PLATE_MAX)
			yaw = clampf(atan2(-l.x, -l.z), -pm_, pm_)
			pitch = clampf(asin(clampf(l.y, -1.0, 1.0)), -pm_, pm_)
			# (the lay is the plate's, swivelling on the arm's end knuckle C with the jaws and the gun, not the yoke's in the
			# plate: the jaws stay seated on the plate's rail whatever the aim (the Developer 2026-11-15: "the clamps when
			# deployed above head, they come off the rails ... rotate so the white clamps stay on their black rail"; "include
			# the tilt in your sweep"). The same bore as laying the yoke; the turn about C instead of H.)
			slide.basis = slide.basis * (yq * Basis.from_euler(Vector3(pitch * lay, yaw * lay, 0.0)) * yq.inverse())
			yoke.basis = yq
		if _aim_log == 1 and Engine.get_process_frames() % (1 if "--pylclipall" in OS.get_cmdline_user_args() else 15) == 0:  # (tests: --pylaimlog: the bore against the aim; --pylclipall every frame)
			var bore := -(yoke.get_node("gun/barrel") as Node3D).global_basis.orthonormalized().z
			var bl := mb.inverse() * bore
			LogBatch.out("PYLAIM %d %s aim p %.1f y %.1f laid p %.1f y %.1f bore p %.1f y %.1f off %.1f deg" % [i, String(jpm.get("mode", "")), rad_to_deg(m._aim_p.x), rad_to_deg(m._aim_y.x), rad_to_deg(pitch), rad_to_deg(yaw), rad_to_deg(asin(clampf(bl.y, -1.0, 1.0))), rad_to_deg(atan2(-bl.x, -bl.z)), rad_to_deg(bore.angle_to(want))])
			if "--pylclip" in OS.get_cmdline_user_args():
				_pyl_clip(m, i, yoke)
	else:
		yoke.basis = yq


## The guns laid again after the arms are posed: a two-handed sword's twist and lean, a punch's or a stab's, turn the chest
## after the pylons were laid on it, and turned the bores off the aim with it: PINTLE AUTO, firing only within
## AUTO_SPRAY of its target, held fire with the sword out (the Developer 2026-11-19: "pintles werent firing").
static func relay(m: MechModel) -> void:
	var ys: Array = m.style_state.get("v3_t87", [])
	var pms: Array = m.style_state.get("v3_pint", [])
	var f := Engine.get_process_frames()
	for i in mini(ys.size(), pms.size()):
		var jpm: Dictionary = pms[i]
		var yoke: Node3D = ys[i]
		if yoke == null or not jpm.has("jian") or int(jpm.get("lay_f", -1)) != f:
			continue
		var slide := yoke.get_parent() as Node3D
		slide.basis = jpm["lay_from"]
		_jian_lay(m, i, jpm, yoke, slide, Basis(jpm["yoke_q"] as Quaternion), float(jpm["lay_dd"]), true)


## Tests (--pylaimlog --pylclip): what the F-4's gun arm's gun (its own surface, ~240 of its vertices as 8 cm balls) touches of the
## machine (the chest, the head, the shoulder blocks, the upper arms and forearms, the hand guns: their real surfaces), logged with PYLAIM.
static func _pyl_clip(m: MechModel, i: int, yoke: Node3D) -> void:
	if not m.style_state.has("pylclip"):
		var parts: Array = [[m.torso, "chest"], [m.head, "head"]]
		for pd: Node3D in m.style_state.get("v3_pads", []):
			parts.append([pd, "pad"])
		for k in 2:
			parts.append([m.arms[k], "arm" + "lr"[k]])
			parts.append([m.forearms[k], "fore" + "lr"[k]])
			if k < m.rifles.size() and m.rifles[k] != null:
				parts.append([m.rifles[k], "rifle" + "lr"[k]])
		for pe: Array in parts:
			var par: Node3D = pe[0]
			var faces := PackedVector3Array()
			var mis: Array = chest_meshes(m) if par == m.torso else par.get_children()
			for c in mis:
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
					var xf := par.global_transform.affine_inverse() * (c as MeshInstance3D).global_transform
					for v in (c as MeshInstance3D).mesh.get_faces():
						faces.append(xf * v)
			if faces.is_empty():
				continue
			var body := StaticBody3D.new()
			body.collision_layer = 1 << 19
			body.collision_mask = 0
			body.set_meta("part", pe[1])
			var cs := CollisionShape3D.new()
			var shp := ConcavePolygonShape3D.new()
			shp.backface_collision = true
			shp.set_faces(faces)
			cs.shape = shp
			body.add_child(cs)
			par.add_child(body)
		m.style_state["pylclip"] = true
	var g := yoke.get_node_or_null("gun/t87mi") as MeshInstance3D
	if g == null:
		return
	var fv := g.mesh.get_faces()
	var space := m.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.08
	q.shape = sp
	q.collision_mask = 1 << 19
	var hits := {}
	var st := maxi(1, fv.size() / 240)
	for vi in range(0, fv.size(), st):
		q.transform = Transform3D(Basis.IDENTITY, g.global_transform * fv[vi])
		for h: Dictionary in space.intersect_shape(q, 4):
			var pn := String((h["collider"] as Object).get_meta("part", "?"))
			hits[pn] = int(hits.get(pn, 0)) + 1
	LogBatch.out("PYLCLIP %d %s  (PINTLE AUTO u %.2f k %.2f)" % [i, str(hits) if not hits.is_empty() else "clear", m.pyl_slot_u[i], m.pyl_slot_k[i]])


## A pylon 36 mm's recoil (the Developer 2026-11-11, "the pylon mount guns still arent recoiling": it rode 0.16-0.23 m back and
## never came home between rounds, a 7 cm shiver on an 18 m machine): each round the gun slams PYLON_T87_STROKE m back with its
## muzzle PYLON_T87_CLIMB degrees up, and is home again (PYLON_T87_RECOVER a second) before the next.
const PYLON_T87_STROKE := 0.6
const PYLON_T87_CLIMB := 2.5
const PYLON_T87_RECOVER := 14.0
const JIAN_CLAMP_KICK := 0.3  # of the gun's stroke the F-4's plate and jaws kick back with it


## A pylon gun's recoil and muzzle flash this frame (pose_t87; the F-4's gun arm too).
static func _pylon_gun_fx(m: MechModel, i: int, yoke: Node3D, kind: String, dd: float, dt: float) -> void:
	m._pkick[i] = move_toward(m._pkick[i], 0.0, dt * (4.5 if kind == "ac57" else PYLON_T87_RECOVER))
	m._pflash[i] = maxf(m._pflash[i] - dt, 0.0)
	var gun := yoke.get_node("gun") as Node3D
	var barrel := gun.get_node("barrel") as Node3D
	if kind == "ac57":  # (the body barely moves; the barrel runs out, and slams back into it each round)
		gun.position = Vector3(0, 0, m._pkick[i] * 0.08)
		barrel.position = Vector3(0, 0, -AC57_RUN * smoothstep(0.75, 1.0, dd) + AC57_RECOIL * minf(m._pkick[i], 1.0))
	else:  # (the 36 mm: back and the muzzle up a touch each round, home before the next)
		gun.position = Vector3(0, 0, m._pkick[i] * PYLON_T87_STROKE)
		gun.rotation.x = deg_to_rad(PYLON_T87_CLIMB) * m._pkick[i]
	var fl := barrel.get_node("flash") as MeshInstance3D
	if fl.material_override != m._spark_mat and m._spark_mat != null and not m._rflash_mi.is_empty():
		fl.mesh = m._rflash_mi[0].mesh  # (the hand guns' soft hot blob, not a flat card)
		fl.material_override = m._spark_mat
	fl.position = _yoke_muzzle(yoke, kind, m.style_state.get("t87_alt%d" % i, false)) + Vector3(0, 0, -0.9)
	fl.visible = m._pflash[i] > 0.0
	if fl.visible:
		fl.scale = Vector3.ONE * randf_range(2.2, 3.8) * (1.5 if kind == "ac57" else 1.0)


## A pylon gun's muzzle in its barrel's frame: the F-4's gun arm's from its yoke (each side its own, mirrored), the rest by kind.
static func _yoke_muzzle(yoke: Node3D, kind: String, alt: bool) -> Vector3:
	if kind == "j8" or yoke.has_meta("muzzle"):
		return yoke.get_meta("muzzle", Vector3.ZERO)
	return _gun_muzzle(kind, alt)


## Pylon i's Type-87 muzzle (world, render space) and bore (unit), as drawn.
static func t87_muzzle(m: MechModel, i: int, alt := false) -> Vector3:
	var yoke := (m.style_state["v3_t87"] as Array)[clampi(i, 0, 1)] as Node3D
	if yoke == null:  # (no gun on that pylon: the sword's)
		return ((m.style_state["v3_pint"] as Array)[clampi(i, 0, 1)]["slide"] as Node3D).global_position
	var kind := String(yoke.get_meta("kind", "t87"))
	return (yoke.get_node("gun/barrel") as Node3D).to_global(_yoke_muzzle(yoke, kind, alt and kind == "t87"))


static func t87_bore(m: MechModel, i: int) -> Vector3:
	var yoke := (m.style_state["v3_t87"] as Array)[clampi(i, 0, 1)] as Node3D
	if yoke == null:
		return -m.global_basis.z.normalized()
	return -yoke.global_basis.z.normalized()


## The rifle mesh on a rifle node (its first mesh: the fingers merged on the same node come after it).
static func _rifle_mesh(rn: Node3D) -> MeshInstance3D:
	for i: int in rn.get_child_count():
		var c := rn.get_child(i)
		if c is MeshInstance3D and c.name != "sword":
			return c
	return null


## The sword in the rifle node's frame: its grip's axis along the rifle grip's raked axis, the grip's
## middle (the sword's origin) SWORD_UP below where the right fingers close (SWORD_FIST): that hand up by
## the guard, the left one SWORD_HANDS further down by the pommel (the Developer 2026-10-15: one hand at
## the top, one near the bottom, for control of the blade).
static func _sword_in_hand(m: MechModel, hand := -1) -> Transform3D:
	if TsfHands.has(m):  # (finger hands: the Developer's own grip off the Pose Lab, each hand as set)
		return SWORD_GRIP_FH[m.sword_hand if hand < 0 else hand]
	var rtype := Livery.gun_of(m.livery, m.sword_hand if hand < 0 else hand) if m.livery.has("rifle") else RIFLE  # (the sword hand's own gun's grip: list item 40)
	var g0: Vector3 = WeaponMeshes.info(rtype, "grip", Vector3(0, 0.82, -0.2))
	var gb := Basis(Vector3.RIGHT, -float(WeaponMeshes.info(rtype, "rake", 0.0)))
	var mpos: Vector3 = WeaponMeshes.info(rtype, "mesh_pos", MechModel.RIFLE_MESH_POS) + TsfHands.grip_offset(m, rtype, false)
	# (the right fist up the grip under the guard: the sword sits SWORD_UP lower in it than its middle)
	return Transform3D(gb, mpos + (g0 + gb * SWORD_FIST) * MechModel.RIFLE_MESH_SCALE - gb.y * SWORD_UP * sword_scale)


## The two-handed hold (the Developer 2026-10-14): a middle guard, the right foot leading (the stance), the grip in front of the belly
## raked up SWORD_GUARD.y degrees, the blade up and forward, the edge down; the right fist under the
## guard (at SWORD_GUARD_AT, torso frame), the left SWORD_HANDS further down the grip by the pommel.
## Arm i's [upper arm basis, forearm basis (in the arm's frame), rifle-node basis (model frame)]:
## two-bone IK from the shoulder to the palm, the elbows out and down (MechModel._pose_arms).
const SWORD_GUARD_AT := Vector3(0.1, 0.9, -4.2)
const SWORD_GUARD := Vector2(0.0, 34.0)  # (yaw, pitch of the grip above level), degrees
const SWORD_HANDS := 1.5  # m between the fists along the grip (at sword_scale 1: it scales with the sword)
## The sword in each finger hand's rifle node (its left, its right), unscaled (sword_scale goes on after): the Developer's grips
## off the Pose Lab (docs/poses/2026-11-12_16-17-07 and _16-19-58; the Developer 2026-11-12: "I was mostly fixing how the hand
## should grip the sword/shield rather than a global pose ... that is something that wont change really, so can be used for other
## poses and animations"). The two aren't mirror images: each is as posed.
const SWORD_GRIP_FH := [
	Transform3D(Basis(Vector3(0.8033, -0.2440, -0.5432), Vector3(0.0623, 0.9416, -0.3309), Vector3(0.5923, 0.2320, 0.7716)), Vector3(0.1000, -0.4600, -0.6700)),
	Transform3D(Basis(Vector3(0.1412, 0.3156, 0.9383), Vector3(-0.0885, 0.9481, -0.3055), Vector3(-0.9860, -0.0399, 0.1618)), Vector3(0.0600, -0.4900, -0.6000)),
]
## The Type-92 in each finger hand's rifle node (its left, its right): the Developer's grips off the Pose Lab
## (docs/poses/2026-11-12_16-24-28 and _16-21-20), the shield's transform in the hand's frame. MechModel._shield_in_hand.
const SHIELD_GRIP_FH := [
	Transform3D(Basis(Vector3(0.1024, 0.6506, -0.7525), Vector3(0.0838, 0.7481, 0.6583), Vector3(0.9912, -0.1305, 0.0221)), Vector3(-0.6749, 0.0696, 0.3602)),
	Transform3D(Basis(Vector3(0.0830, -0.5200, 0.8501), Vector3(0.0069, 0.8534, 0.5213), Vector3(-0.9965, -0.0374, 0.0744)), Vector3(0.9677, 0.8720, -0.2394)),
]
const SWORD_UP := 0.5  # m the right fist sits up the grip from its middle, toward the guard (scales too)
## (the pose: SwordMoves' for this frame, torso frame; the middle guard if none)
const SWORD_FORTE := Vector3(0, 2.75, -0.28)  # the blade by the guard, the middle, the tip: the sword's frame
const SWORD_MID := Vector3(0, 6.05, 0.49)  # (the blade 15% longer, the Developer 2026-10-27)  # (tools/blender/v3_type79.py's P() of the concept's points)
const SWORD_TIP := Vector3(0, 9.04, 2.04)
## Off hand in blade space. The fingers pass around the back of the
## guard, settle over the blunt spine, and follow the blade's local curve.
static func half_sword_grip(w: float) -> Transform3D:
	var grip := Vector3(0.0, SWORD_UP - SWORD_HANDS, 0.0)
	var spine := blade_pt(SWORD_MID) + Vector3(0.0, 0.0, 0.18)
	var arc := sin(PI * w)
	var at := grip.lerp(spine, w) + Vector3(-0.46, 0.0, 0.96) * arc
	return Transform3D(Basis(Vector3.RIGHT, 0.28 * w), at)


## Exactly the same wrist target drives the arm IK and the reach limit.
static func _half_wrist(ws: Basis, hold: Transform3D, w: float) -> Transform3D:
	var grip := half_sword_grip(w)
	var wr := ws * grip.basis * hold.basis.inverse()
	var off := ws * (grip.origin - grip.basis.y * SWORD_UP) * sword_scale
	return Transform3D(wr, off - wr * hold.origin)


static func sword_pose(m: MechModel, i: int, tb: Basis, pose := {}, holder_i := -1) -> Array:
	var side := -1.0 if i == 0 else 1.0
	var hold := _sword_in_hand(m, m.sword_hand if holder_i < 0 else holder_i)
	var ws := SwordMoves.basis_of(pose) if not pose.is_empty() else (Basis(Vector3.UP, deg_to_rad(SWORD_GUARD.x)) * Basis(Vector3.RIGHT, deg_to_rad(SWORD_GUARD.y - 90.0)))
	var at: Vector3 = pose.get("f", SWORD_GUARD_AT)
	var wrn := ws * hold.basis.inverse()  # the rifle node's basis (torso frame) that puts the sword so
	var holder := i == (m.sword_hand if holder_i < 0 else holder_i)  # (the hand the sword's in: under the guard; the other by the pommel)
	if not holder and TsfHands.has(m):  # (a finger hand on the grip by the pommel: its own grip (the Developer's, SWORD_GRIP_FH), not the holder's turned onto it)
		hold = _sword_in_hand(m, i)
		wrn = ws * hold.basis.inverse()
	var fist := at - (ws.y * SWORD_HANDS * sword_scale if not holder else Vector3.ZERO)
	var palm := fist - wrn * hold.origin
	if not holder and pose.has("half"):
		var support := _half_wrist(ws, hold, pose.half)
		wrn = support.basis
		palm = at + support.origin
	var lw := float(pose.get("left", 1.0))
	if not holder and lw < 1.0:  # (the other hand off the grip: hanging free at its side, coming to it)
		palm = (SwordMoves.LEFT_FREE * Vector3(side * -1.0, 1, 1)).lerp(palm, SwordMoves.soft(lw))
		wrn = wrn.orthonormalized().slerp(Basis(Vector3.RIGHT, -0.4), 1.0 - SwordMoves.soft(lw))  # (orthonormalized: the grip constants' rounding made it fail the quaternion check every frame, the hand thrown to the identity)
	var sh := m.shoulder(side)
	var a := (m.rig["elbow"] as Vector3).length()
	var b := m._grip.length()
	var to := palm - sh
	var d := clampf(to.length(), 0.5, a + b - 0.01)
	var tn := to.normalized()
	var hint := Vector3(side * 0.8, -0.6, 0.2).normalized()  # the elbows out and down
	var perp := hint - tn * hint.dot(tn)
	perp = perp.normalized() if perp.length_squared() > 0.0001 else Vector3(side, 0, 0)
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var u := (tn * ca + perp * sqrt(1.0 - ca * ca)).normalized()
	var g := (sh + tn * d - (sh + u * a)).normalized()
	var x := u.cross(g)
	x = x.normalized() if x.length_squared() > 0.0001 else Vector3.RIGHT
	var ab := MechModel._limb(u, x)
	return [ab, ab.transposed() * MechModel._limb(g, x), tb * wrn]


## A sword pose brought into the arms' reach (finger-hand models: the F-4's arms are short, 5.7 m to the wrist, and the moves were laid
## out on longer ones, the Developer 2026-11-13: "porting the sword animations to our Gekishin, all of the attack styles"): the sword
## moved, as it is, toward the shoulders until each hand on it (the holder; the other too while it's on the grip) is within
## SWORD_REACH of its arm's full stretch. The blade's angle, the chest's turn and lean are the pose's own. Others unchanged.
const SWORD_REACH := 0.94
static var _no_sreach := "--nosreach" in OS.get_cmdline_user_args()  # (comparisons: the moves as laid out, out of reach or not)


static func sword_reach(m: MechModel, pose: Dictionary, holder_i := -1) -> Dictionary:
	if pose.is_empty() or (not pose.has("half") and not TsfHands.has(m)) or _no_sreach:
		return pose
	var posed_w := clampf(float(pose.get("posed", 0.0)), 0.0, 1.0)  # (a Developer-posed stance (SwordMoves DUAL_*_FH): as posed, in reach in the Pose Lab)
	if posed_w >= 1.0:
		return pose
	var hi := m.sword_hand if holder_i < 0 else holder_i
	var ws := SwordMoves.basis_of(pose)
	var at: Vector3 = pose.get("f", SWORD_GUARD_AT)
	var hands := [hi]
	if holder_i < 0 and m.sword_two_hand and not m.sword_one_hand and float(pose.get("left", 1.0)) > 0.5:
		hands.append(1 - hi)
	var lim := ((m.rig["elbow"] as Vector3).length() + m._grip.length()) * SWORD_REACH
	var offs := []  # (each hand's wrist from the sword's middle, torso frame: fixed by the pose's angle)
	var shs := []
	for i: int in hands:
		var hold := _sword_in_hand(m, hi if i == hi or not TsfHands.has(m) else i)
		var off: Vector3 = -((ws * hold.basis.inverse()) * hold.origin) - (ws.y * SWORD_HANDS * sword_scale if i != hi else Vector3.ZERO)
		if i != hi and pose.has("half"):
			off = _half_wrist(ws, hold, pose.half).origin
		offs.append(off)
		shs.append(m.shoulder(-1.0 if i == 0 else 1.0))
	var at0 := at
	at = _reach_at(at, hands, offs, shs, lim)
	# THE CLEARANCE (the Developer 2026-11-13, the Gekishin's 2H moves: "make sure it doesnt clip or look weird"): with its hands on
	# the grip, a forearm through the chest or the head (sword_obstacles) moves the sword out ahead of the body until both clear; held
	# by the reach there, up instead. Then the reach again.
	if not _no_sclear:
		var obs := sword_obstacles(m)
		var q0 := pose.duplicate()
		for it in SWORD_CLEAR_STEPS:
			q0["f"] = at
			if not _arms_hit(m, q0, hands, hi, holder_i, obs):
				break
			var fwd := _reach_at(at + Vector3(0, 0, -SWORD_CLEAR_STEP), hands, offs, shs, lim)
			if fwd.z > at.z - SWORD_CLEAR_STEP * 0.3:  # (the reach holds it: up over the chest instead, a little)
				if at.y - at0.y > SWORD_CLEAR_UP:
					break
				fwd = _reach_at(at + Vector3(0, SWORD_CLEAR_STEP, -SWORD_CLEAR_STEP * 0.3), hands, offs, shs, lim)
			at = fwd
		if "--sclearlog" in OS.get_cmdline_user_args():
			q0["f"] = at
			print("SCLEAR %s u%.2f obs %d f %s -> %s hit %s" % [m.sword_act, m.sword_u, obs.size(), at0, at, _arms_hit(m, q0, hands, hi, holder_i, obs)])
	if at.is_equal_approx(at0):
		return pose
	var q := pose.duplicate()
	q["f"] = at.lerp(at0, posed_w)
	return q


static func _reach_at(at: Vector3, hands: Array, offs: Array, shs: Array, lim: float) -> Vector3:
	for it in 12:
		var push := Vector3.ZERO
		var n := 0
		for k in hands.size():
			var v: Vector3 = at + (offs[k] as Vector3) - (shs[k] as Vector3)
			var l := v.length()
			if l > lim:
				push -= v / l * (l - lim)
				n += 1
		if n == 0:
			break
		at += push / float(n) * 1.05
	return at


const SWORD_CLEAR_STEP := 0.25  # m a step of the clearance's push
const SWORD_CLEAR_STEPS := 16
const SWORD_CLEAR_UP := 1.0  # m at most it lifts the sword (past it the pose itself is wrong: SwordMoves' finger-hand keys)
const SWORD_CLEAR_FORE := 0.42  # m: the forearm's round inside its armour, and the fist's (the clearance's test)
const SWORD_CLEAR_FIST := 0.36
static var _no_sclear := "--nosclear" in OS.get_cmdline_user_args()  # (comparisons: without the clearance)
static var _obs_cache := {}


## The chest and the head as boxes in the torso's frame, for the clearance: the torso's own meshes cut into slabs SWORD_SLAB deep
## (its taper, stepped), the head's as one box where it sits at rest (a little in from its outside: the armour's edges). Per style.
const SWORD_SLAB := 0.35
static func sword_obstacles(m: MechModel) -> Array:
	if _obs_cache.has(m.shape_key()):
		return _obs_cache[m.shape_key()]
	if not m.is_inside_tree():
		return []
	var slabs := {}
	for c: MeshInstance3D in chest_meshes(m):
		if true:
			var xf := m.torso.global_transform.affine_inverse() * c.global_transform
			var fs := c.mesh.get_faces()
			for t in range(0, fs.size(), 3):  # (points over each triangle, a few per slab's depth: a big face fills every slab it spans)
				var p0 := xf * fs[t]
				var p1 := xf * fs[t + 1]
				var p2 := xf * fs[t + 2]
				var ns := clampi(int(maxf(p0.distance_to(p1), maxf(p1.distance_to(p2), p2.distance_to(p0))) / (SWORD_SLAB * 0.5)) + 1, 1, 24)
				for i in ns + 1:
					for j in ns + 1 - i:
						var p := p0 + (p1 - p0) * (float(i) / ns) + (p2 - p0) * (float(j) / ns)
						var k := int(floor(p.z / SWORD_SLAB))
						slabs[k] = AABB(p, Vector3.ZERO) if not slabs.has(k) else (slabs[k] as AABB).expand(p)
	var out := []
	for k in slabs:
		out.append((slabs[k] as AABB).grow(-0.1))
	var hb := AABB()
	var first := true
	for c in m.head.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var ab := (m.torso.global_transform.affine_inverse() * (c as MeshInstance3D).global_transform) * (c as MeshInstance3D).mesh.get_aabb()
			hb = ab if first else hb.merge(ab)
			first = false
	if not first:
		out.append(hb.grow(-0.15))
	_obs_cache[m.shape_key()] = out
	return out


## Tools (pose_lab --pl-swordfit): the nearest place for the pose's sword ("f", its angle kept) where every hand on its grip is in reach
## and clear of the chest and the head; shells out from where it is. {} if none within max_r.
static func sword_fit_angles(m: MechModel, pose: Dictionary, max_r := 4.0) -> Dictionary:
	var best := {}
	var bc := INF
	for dp in [0.0, -15.0, 15.0, -30.0, 30.0]:
		for dy in [0.0, -20.0, 20.0, -40.0, 40.0]:
			var q := pose.duplicate()
			q["pitch"] = float(pose["pitch"]) + dp
			q["yaw"] = float(pose["yaw"]) + dy
			var r := sword_fit_search(m, q, max_r)
			if r.is_empty():
				continue
			var c := ((r["f"] as Vector3) - (pose["f"] as Vector3)).length() + 0.03 * (absf(dp) + absf(dy))
			if c < bc:
				bc = c
				best = r
	return best


static func sword_fit_search(m: MechModel, pose: Dictionary, max_r := 3.5) -> Dictionary:
	var hi := m.sword_hand
	var ws := SwordMoves.basis_of(pose)
	var hands := [hi]
	if m.sword_two_hand and not m.sword_one_hand and float(pose.get("left", 1.0)) > 0.5:
		hands.append(1 - hi)
	var lim := ((m.rig["elbow"] as Vector3).length() + m._grip.length()) * SWORD_REACH
	var offs := []
	var shs := []
	for i: int in hands:
		var hold := _sword_in_hand(m, hi if i == hi else i)
		offs.append(-((ws * hold.basis.inverse()) * hold.origin) - (ws.y * SWORD_HANDS * sword_scale if i != hi else Vector3.ZERO))
		shs.append(m.shoulder(-1.0 if i == 0 else 1.0))
	var obs := sword_obstacles(m)
	var f0: Vector3 = pose["f"]
	var dirs := [Vector3.ZERO]
	var n := 96
	for k in n:  # (a Fibonacci sphere)
		var y := 1.0 - 2.0 * (k + 0.5) / n
		var r := sqrt(1.0 - y * y)
		var th := PI * (3.0 - sqrt(5.0)) * k
		dirs.append(Vector3(cos(th) * r, y, sin(th) * r))
	var q := pose.duplicate()
	var rad := 0.0
	while rad <= max_r + 0.001:
		var best := Vector3.INF
		for d: Vector3 in dirs:
			if rad == 0.0 and d != Vector3.ZERO:
				continue
			if rad > 0.0 and d == Vector3.ZERO:
				continue
			var f := f0 + d * rad
			var ok := true
			for k in hands.size():
				if (f + (offs[k] as Vector3) - (shs[k] as Vector3)).length() > lim:
					ok = false
					break
			if not ok:
				continue
			q["f"] = f
			if _arms_hit(m, q, hands, hi, -1, obs):
				continue
			if not best.is_finite() or f.z < best.z:  # (of the clear ones this far out: the one furthest ahead)
				best = f
		if best.is_finite():
			q["f"] = best
			return q
		rad += 0.25
	return {}


## The chest's meshes: the torso's own and the nose hatch's (on its pivot).
static func chest_meshes(m: MechModel) -> Array:
	var out := []
	var roots: Array = [m.torso]
	if m.hatch_pivot != null:
		roots.append(m.hatch_pivot)
	for r: Node in roots:
		var stack: Array = [r]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).visible:
					out.append(c)
				if r == m.hatch_pivot and c is Node3D:
					stack.append(c)
	return out


## Any hand on the grip whose forearm (or fist) is through an obstacle, the pose as given (torso frame).
static func _arms_hit(m: MechModel, pose: Dictionary, hands: Array, hi: int, holder_i: int, obs: Array) -> bool:
	for i: int in hands:
		var sp := sword_pose(m, i, Basis.IDENTITY, pose, holder_i)
		var sd := -1.0 if i == 0 else 1.0
		var sh := m.shoulder(sd)
		var ab: Basis = sp[0]
		var el := sh + ab * (m.rig["elbow"] as Vector3)
		var wr := el + (ab * (sp[1] as Basis)) * m._grip
		var d := wr - el
		for bx: AABB in obs:
			if _seg_box(el + d * 0.18, el + d * 0.85, bx.grow(SWORD_CLEAR_FORE)) or _seg_box(wr, wr + d * 0.2, bx.grow(SWORD_CLEAR_FIST)):
				return true
	return false


## Does the segment a..b pass through the box (slabs)?
static func _seg_box(a: Vector3, b: Vector3, bx: AABB) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for ax in 3:
		var lo := bx.position[ax]
		var hi_ := bx.end[ax]
		if absf(d[ax]) < 0.00001:
			if a[ax] < lo or a[ax] > hi_:
				return false
			continue
		var ta := (lo - a[ax]) / d[ax]
		var tb := (hi_ - a[ax]) / d[ax]
		if ta > tb:
			var tt := ta
			ta = tb
			tb = tt
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return false
	return true


## The Type-79's size on this model's copies now (and every new one: sword_scale).
static func set_sword_scale(m: MechModel, k: float) -> void:
	sword_scale = k
	var sw := m.sword_node()
	if sw:
		sw.transform = _sword_in_hand(m)
		sw.scale = Vector3.ONE * k
		_place_fists(sw, m.sword_hand)
	var ps = m.style_state.get("pylon_sword")
	if ps != null:
		(ps as Node3D).scale = Vector3.ONE * k


## The sword fists (the Developer 2026-10-15: the sword was held in the rifle's hand, its trigger finger
## out): tools/blender/v3_sword_fist.py, a closed fist round the grip kept close to V3's bare hands, in
## the machine's colours (the frame, the navy plate, the joints' grooves), left or right; cached per palette.
const FIST_GLB := "res://assets/tsf/v3/v3_sword_fist.glb"
static var _fists := {}


static func sword_fist(m: MechModel, left: bool) -> ArrayMesh:
	var P: Dictionary = m.style_state.get("v3_P", {})
	var fr: Color = P.get("fr", Color(0.2, 0.22, 0.27))
	var dk: Color = P.get("dk", Color(0.17, 0.2, 0.28))
	var key := "%s|%s|%s" % [left, fr, dk]
	if not _fists.has(key):
		_fists[key] = fist_mesh(left, {"fr": fr, "dk": dk, "groove": line(fr), "lt": P.get("lt", Color(0.84, 0.83, 0.78))})
	return _fists[key]


## One fist from FIST_GLB (objects "fist<l|r>_<colour>") as a vertex-coloured mesh in those colours.
static func fist_mesh(left: bool, cols: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var want := "fistl" if left else "fistr"
	for part in _fist_parts():
		var nm: String = part[0]
		if not nm.begins_with(want):
			continue
		var col: Color = cols.get(nm.substr(nm.find("_") + 1), Color(0.2, 0.22, 0.27))
		var v: PackedVector3Array = part[1]
		var n: PackedVector3Array = part[2]
		for j in (part[3] as PackedInt32Array):
			st.set_color(col)
			st.set_normal(n[j])
			st.add_vertex(v[j])
	st.index()
	return st.commit()


## FIST_GLB's parts as plain arrays, read once a session: [name, vertices, normals, triangle order] each.
## (perf, 2026-10-20: surface_get_arrays on an imported mesh reads its buffers back off the GPU, a stall for
## every frame in flight; each new palette's fists did it at a wingmate's first sword draw, 30 ms mid-fight.
## Now once, at the first machine's build (warm_fists), and every palette after that is CPU work only.)
static var _fist_src: Array = []


static func _fist_parts() -> Array:
	if _fist_src.is_empty():
		var root := (load(FIST_GLB) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(si)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var order := PackedInt32Array()
				if arr[Mesh.ARRAY_INDEX] != null:
					order = arr[Mesh.ARRAY_INDEX]
				else:
					for j in v.size():
						order.append(j)
				_fist_src.append([String(mi.name), v, arr[Mesh.ARRAY_NORMAL] as PackedVector3Array, order])
		root.free()
	return _fist_src


## A machine's sword fists made with its build (the mission's load), not at its first draw mid-fight.
static func warm_fists(m: MechModel) -> void:
	sword_fist(m, true)
	sword_fist(m, false)


## The fists on the sword's grip (its frame): the right SWORD_UP up from the middle, the left
## SWORD_HANDS below it, both a hand's size whatever the sword's (the sword's scale undone to its root).
static func _place_fists(sw: Node3D, hand := 1, half := 0.0) -> void:
	var k := maxf(sword_scale, 0.01)
	var fs := 1.0 / sqrt(k)
	var holder := "fist_r" if hand == 1 else "fist_l"  # (the hand it's in: under the guard; the other by the pommel)
	for nm in ["fist_l", "fist_r"]:
		var f := sw.get_node_or_null(nm) as Node3D
		if f:
			var grip := half_sword_grip(half) if nm != holder and half > 0.0 else Transform3D(Basis.IDENTITY, Vector3(0, SWORD_UP - (0.0 if nm == holder else SWORD_HANDS), 0))
			f.transform = Transform3D(grip.basis.scaled(Vector3.ONE * fs), grip.origin)

