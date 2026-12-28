class_name BetaMeshes
extends RefCounted
## Low-poly BETA built from vertex-coloured boxes, front facing -Z. Sizes follow the size
## chart (docs/art/concept/beta-sizes.png). Far-away stand-ins are single blocks.
##
## Corpse variants of the Soldier, Grappler, Destroyer and Laser-class (the damaged dead, drawn
## in Swarm's corpse chunks: Swarm.CORPSE_MESHES, its mesh variant mv = v + 1):
## corpse_variant(kind, v), v = 0..CORPSE_VARIANT_N[kind] - 1, and corpse_far(kind) far off (see
## Swarm.CORPSE_PICK for which variant goes with which weapon / hit direction). Each is the live
## model with whole parts LEFT OUT (fewer triangles, a ragged stump and bone at the break), the
## wounds added (bone, chitin ribs, pale exposed tissue: vertex alpha CORPSE_WOUND_A keeps them
## pale through the shader's dead darkening; no organs), then laid out low and flat (25-40 % of
## the live height): the mesh IS the pose, the shader only slumps it down and drapes it on the
## ground. Where a part is torn away the tissue at the join doesn't match (_GRAFT: the BETA are
## useful biological parts bolted onto one another). The generic pipeline: the live mesh built
## with each part's damage group recorded (_tagged; _grp set in the builder before each part),
## then _corpse_build(live, scale, drop, shell, pose, height, wounds). Another kind plugs in the
## same way: _grp in its builder, <kind>_dead(v) on _corpse_build,
## an entry in CORPSE_VARIANT_N / corpse_variant / corpse_far, and in Swarm's CORPSE_MESHES,
## _corpse_meshes and CORPSE_PICK. (The Tank-class's corpses are built its own way: tank_dead.)


## --beta-look=old: the BETA as they were before the 2026-10 overhaul (scripts/beta_meshes_old.gd,
## the gfx-beta-baseline builders kept whole), for side-by-side comparison.
const _OLD := preload("res://scripts/beta_meshes_old.gd")
static var _old := 0  # (0: not yet worked out - also what a static reads before its initializer runs, when Swarm's statics call this mid-load; 1 old, 2 new)


## The Soldier-class ("warrior") keeps its lore-accurate design (the Developer, 2026-10-12: the
## long-armed human-lower-face rebuild was reverted): the v2 below (the same lore body, rebuilt in
## Blender after docs/art/beta/refs/soldier_ref_dev.png) when its resources are in, else the
## pre-overhaul builder (beta_meshes_old.gd warrior()).
static func soldier_old() -> bool:
	return not soldier_v2_on()


## The Soldier-class v2 (2026-10-12, rebuilt from scratch after the Developer's reference
## docs/art/beta/refs/soldier_ref_dev.png, keeping the lore design): modelled, rigged and animated in
## Blender (tools/blender/soldier_v2.py, soldier_v2_anim.py; the .blend in
## docs/art/beta/blender/soldier_v2.blend), baked to a VAT pack and imported (tools/vat_import.gd) as
## assets/beta/vat/soldier_mesh.res / _pos / _nrm / _albedo, corpses soldier_dead1..4_mesh.res. A wide
## flattened mushroom / hammerhead dome with black bead eyes, a narrow chin round a wide-open mouth
## packed with orange pointed teeth, a long ribbed neck on a slim chest, long sinewy arms reaching to
## the ground, a huge bloated body of three bulging pitted lobes on six stubby legs, and on its front lobe the vertical red
## ribbed slit (lore). Pale cream-pink, red-pink creases, lavender veins, wet (a baked 1024 texture:
## tank_tex, soldier_v2 in the shader). 2.8 m to the top of the dome. UV (part: 0 body, 1 neck + head,
## 2 upper arm, 3 forearm + hand; surface: 4 the eyes, 5 teeth, 6 the mouth's inside), UV2 (VAT column,
## 1), CUSTOM0 (texture u, v, 0, vertex-colour flag). Its cycles (swarm.gdshader's SV_*: idle, walk,
## run, search, strike, climb, death, gape) are picked in the shader from each instance's state
## (Swarm._anim_step's anim_x levels: 1 reaching for a machine and biting, 2 climbing a downed one,
## 3 standing, searching); --soldier-vat=off: the plain rig-0 gait and reach on the same mesh (its
## pivots SOLDIER2_*). Its LODs (mid ~400, low ~120 triangles) are index lists on the mesh.
static func soldier_v2_on() -> bool:
	return not old_look() and not Vat.fetch("soldier").is_empty()


static func soldier_vat_on() -> bool:
	return soldier_v2_on() and not OS.get_cmdline_user_args().has("--soldier-vat=off")


## The v2's rig-0 pivots (the --soldier-vat=off fallback): the neck's base (y, z), a shoulder, an elbow.
const SOLDIER2_NECK_BASE := Vector2(1.64, -0.3)
const SOLDIER2_SHOULDER := Vector3(0.4, 1.55, -0.3)
const SOLDIER2_ELBOW := Vector3(0.86, 1.14, -0.46)
## Its mouth (where the blood runs from), and in the puppets' gape pose (cycles.json gape_mouth).
const SOLDIER2_MOUTH := Vector3(0, 2.2, -0.665)
const SOLDIER2_GAPE_MOUTH := Vector3(0, 2.15, -0.77)


## Everything a swarm-shader material drawing the Soldier-class needs for the v2 mesh. Nothing for the old look.
static func soldier_setup(m: ShaderMaterial) -> void:
	if not soldier_v2_on():
		return
	var v := Vat.fetch("soldier")
	m.set_shader_parameter("soldier_v2", 1.0)
	m.set_shader_parameter("tank_tex", load("res://assets/beta/vat/soldier_albedo.res"))
	m.set_shader_parameter("mouth_at", Vector4(SOLDIER2_MOUTH.x, SOLDIER2_MOUTH.y, SOLDIER2_MOUTH.z, 0.35))
	m.set_shader_parameter("leg_height", 0.4)
	m.set_shader_parameter("w_neck", SOLDIER2_NECK_BASE)
	m.set_shader_parameter("w_shoulder", SOLDIER2_SHOULDER)
	m.set_shader_parameter("w_elbow", SOLDIER2_ELBOW)
	if soldier_vat_on():
		Vat.apply(m, v)
		for cn in ["walk", "run"]:
			var ci := Vat.cycle_info(v, cn)
			if not ci.is_empty():
				m.set_shader_parameter("soldier_%s_stride" % cn, float(ci.get("stride", 1.0)))
		m.set_shader_parameter("soldier_feed_len", float((v["info"] as Dictionary).get("feed", {}).get("len", 4.0)))  # (THE FEEDING: BetaFeed)


## A material for a puppet Soldier-class v2 placed by its caller (BreachScene.make_beta: the
## cockpit and datalink close-ups): the swarm shader on its gape cycle (w_puppet), the mouth opened
## by w_gape (0 shut .. 1 gaping). Each puppet its own (the caller drives its w_gape).
static func soldier_puppet_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/swarm.gdshader")
	m.set_shader_parameter("skin_kind", 2)
	m.set_shader_parameter("body_h", 2.8)
	m.set_shader_parameter("gait_on", 0.0)
	soldier_setup(m)
	m.set_shader_parameter("w_puppet", 1.0)
	return m


## The far stand-in (past the swarm's mid node): the bloated body, the slim chest and neck, the dome
## as a broad pale slab. 96 triangles.
static func soldier_far() -> ArrayMesh:
	if not soldier_v2_on():
		return block(Vector3(1.6, 2.5, 2.0), Color(0.75, 0.68, 0.62))
	var st := _begin()
	_part = Vector2.ZERO
	_surf = SURF_SKIN
	# (the three lobes: the front one, the two side / rear ones)
	_cube(st, Vector3(0.06, 0.7, -0.5), Vector3(1.3, 1.25, 1.15), Color(0.9, 0.72, 0.7))
	_cube(st, Vector3(-0.8, 0.72, 0.52), Vector3(1.2, 1.3, 1.5), Color(0.86, 0.66, 0.66))
	_cube(st, Vector3(0.78, 0.68, 0.6), Vector3(1.15, 1.2, 1.45), Color(0.86, 0.66, 0.66))
	_cube(st, Vector3(0, 1.5, -0.3), Vector3(0.6, 0.9, 0.4), Color(0.88, 0.72, 0.72))
	_cube(st, Vector3(0, 2.0, -0.45), Vector3(0.3, 0.6, 0.3), Color(0.86, 0.68, 0.7))
	_cube(st, Vector3(0, 2.6, -0.38), Vector3(1.25, 0.4, 0.8), Color(0.95, 0.9, 0.84))
	for side in [-1.0, 1.0]:
		_cube(st, Vector3(side * 0.8, 0.6, -0.8), Vector3(0.18, 1.2, 0.18), Color(0.92, 0.82, 0.78))
	_surf = SURF_CHITIN
	return _end(st)


## Old or new: --beta-look=old|new, --look=original|overhaul, else the graphics page's BETA LOOK
## (Game "betalook", which the LOOK switch sets), fixed for the run: the swarm's shapes are worked
## out once, in Swarm's statics, before the autoloads are up, so this reads the settings file itself
## (the player's: test runs say what they want by flag) and a change on the page waits for the next start.
static func old_look() -> bool:
	if _old == 0:
		var args := OS.get_cmdline_user_args()
		if args.has("--beta-look=old") or (args.has("--look=original") and not args.has("--beta-look=new")):
			_old = 1
		elif args.has("--beta-look=new") or args.has("--look=overhaul"):
			_old = 2
		elif args.is_empty():
			var cf := ConfigFile.new()
			_old = 1 if cf.load("user://settings.cfg") == OK and String(cf.get_value("graphics", "betalook", "new")) == "old" else 2
		else:
			_old = 2
	return _old == 1


## The Tank-class is built at the concept sheet's 2.8 m and drawn this much bigger.
const TANK_SCALE := 1.25


## The Tank-class v2 (2026-10-12, rebuilt from scratch after the Developer's authority references
## docs/art/beta/refs/tank_ref_herd.webp / tank_ref_anime.webp): modelled, rigged and animated in
## Blender (tools/blender/tank_v2.py, tank_v2_tex.py, tank_v2_anim.py; the .blend in
## docs/art/beta/blender/tank_v2.blend), baked to a VAT pack and imported (tools/vat_import.gd) as
## assets/beta/vat/tank_mesh.res / _pos.res / _nrm.res / _albedo.res. The whole front of a low,
## broad torso-head is a scowling face: heavy V brow ridges over an enormous recessed grin of human
## teeth, cheek and masseter masses, a heavy jaw pouch; a thick stalk off the top to a big oval pod
## pitted with dark holes; two very muscular arms raised up and over framing the face, clawed hands
## at head height; six thick-rooted legs in a low ring. Flayed: crimson muscle bundles, their fibres
## running along each (a baked 1024 texture), dark fascia grooves, salmon tendons. Full size (no
## TANK_SCALE to apply: the pack is in the game's metres, 3.5 m class).
## The mesh: UV (part, surface) as before (0 body, 1 stalk + bulb, 2 jaw, 4 arm, 5 fingers, 10 + k
## leg k), UV2 (VAT column, 1), CUSTOM0 (texture u, v, the procedural rig's weight, vertex-colour
## flag). Its motion: the baked cycles (swarm.gdshader's TV_*: idle, walk, run, crouch, air, land,
## cling, death) chosen in the shader from each instance's state; --tank-vat=off (and the puppets the
## caller places: munch 0) the procedural rig on the same mesh, its pivots these:
const TANK2_HIP := Vector2(0.8, 0.85)          # tank_hip (x, y)
const TANK2_REACH := 1.25                      # tank_reach
const TANK2_SHOULDER := Vector3(1.14, 1.98, -0.3)
const TANK2_JAW := Vector2(1.22, -0.5)         # the jaw's hinge (y, z)
const TANK2_KNUCKLE := Vector2(1.7, -2.24)     # the fingers' joint line (y, z)
const TANK2_STALK := Vector2(2.0, -0.16)       # the sensor stalk's root (y, z)
## The grin's middle (where the blood runs from, the breach puppets' bite).
const TANK2_MOUTH := Vector3(0, 1.08, -1.12)
## Its right forearm, palm and fingers for HatchCam's reaching arm (<prefix><part>_mesh.res, <prefix>albedo.res).
const TANK2_HAND := "res://assets/beta/vat/tank_hand_"


## HatchCam's reaching arm for the v2 (tools/blender/tank_hand.py: closed, welded parts made for the
## close-up): [the forearm (a Node3D: its mesh from the elbow's ball at the origin to the wrist's dome
## at z -1, the caller stretches z to reach), the hand (the palm and thumb, and a pivot Node3D a
## finger on each knuckle, its child the finger on a knuckle ball round the pivot: the caller curls
## the pivots about x)]. Textured with its own albedo (the model's limb texels).
static var _reach_kept: Array = []  # (the first one's material and meshes, held for the run: let go, the next one read and
# compiled them again, on the main thread, as a Tank-class took hold of a pilot: docs/perf_audit.md 2026-12-11)


static func tank_reach(k := 1.15) -> Array:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(TANK2_HAND + "albedo.res" if ResourceLoader.exists(TANK2_HAND + "albedo.res") else "res://assets/beta/vat/tank_albedo.res")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var reach := Node3D.new()
	var fa := MeshInstance3D.new()
	fa.mesh = load(TANK2_HAND + "forearm_mesh.res")
	fa.material_override = mat
	fa.scale = Vector3(k, k, 1.0)
	fa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reach.add_child(fa)
	var hand := Node3D.new()
	var palm := MeshInstance3D.new()
	palm.mesh = load(TANK2_HAND + "palm_mesh.res")
	palm.material_override = mat
	palm.scale = Vector3.ONE * k
	palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.add_child(palm)
	for i in 4:
		var fm: Mesh = load(TANK2_HAND + "finger%d_mesh.res" % i)
		var b: Array = fm.get_meta("base", [0.0, 0.0, -0.3])
		var pivot := Node3D.new()
		pivot.position = Vector3(b[0], b[1], b[2]) * k
		pivot.scale = Vector3.ONE * k
		hand.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = fm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
	if _reach_kept.is_empty():
		for mi: MeshInstance3D in reach.find_children("*", "MeshInstance3D", true, false) + hand.find_children("*", "MeshInstance3D", true, false):
			_reach_kept.append([mi.mesh, mat])
	return [reach, hand]


## A copy of tank_reach's forearm, for the upper arm. (Not duplicate(): asking a MeshInstance3D for its properties waits for
## the render thread, up to a frame: scripts/render_thread.gd.)
static func reach_copy(fore: Node3D) -> Node3D:
	var src := fore.get_child(0) as MeshInstance3D
	var out := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.material_override = src.material_override
	mi.scale = src.scale
	mi.cast_shadow = src.cast_shadow
	out.add_child(mi)
	return out


## For the breach scene's warm-up: the hands' meshes and their material.
static func reach_items() -> Array:
	if _reach_kept.is_empty():
		for n: Node3D in tank_reach():
			n.free()
	return _reach_kept


## The v2 Tank-class is in (its resources imported) and not --beta-look=old.
static func tank_v2_on() -> bool:
	return not old_look() and not Vat.fetch("tank").is_empty()


## Its baked cycles play (--tank-vat=off: the procedural rig on the v2 mesh instead).
static func tank_vat_on() -> bool:
	return tank_v2_on() and not OS.get_cmdline_user_args().has("--tank-vat=off")


## Everything a swarm-shader material drawing the Tank-class needs for the v2 mesh (Swarm's own,
## the clingers': cling_material): its texture, the VAT, the procedural rig's refitted pivots, the
## mouth. Nothing for the old look.
static func tank_setup(m: ShaderMaterial) -> void:
	if not tank_v2_on():
		return
	var v := Vat.fetch("tank")
	m.set_shader_parameter("tank_v2", 1.0)
	m.set_shader_parameter("tank_tex", load("res://assets/beta/vat/tank_albedo.res"))
	m.set_shader_parameter("tank_hip", TANK2_HIP)
	m.set_shader_parameter("tank_reach", TANK2_REACH)
	m.set_shader_parameter("tank_shoulder", TANK2_SHOULDER)
	m.set_shader_parameter("tank_jaw", TANK2_JAW)
	m.set_shader_parameter("tank_knuckle", TANK2_KNUCKLE)
	m.set_shader_parameter("tank_stalk", TANK2_STALK)
	m.set_shader_parameter("mouth_at", Vector4(TANK2_MOUTH.x, TANK2_MOUTH.y, TANK2_MOUTH.z, 0.9))
	if tank_vat_on():
		Vat.apply(m, v)
		var run := Vat.cycle_info(v, "run")
		if not run.is_empty():
			m.set_shader_parameter("tank_run_stride", float(run.get("stride", 2.98)))
		var walk := Vat.cycle_info(v, "walk")
		if not walk.is_empty() and float(walk.get("stride", 0.0)) > 0.0:
			m.set_shader_parameter("tank_walk_stride", float(walk["stride"]))  # (Swarm TL_WALK: the walk cycle)
		m.set_shader_parameter("tank_feed_len", float((v["info"] as Dictionary).get("feed", {}).get("len", 4.0)))  # (THE FEEDING: BetaFeed)


## Tank-class (the Developer's design): a 3.5 m red spider (built at 2.8 m, scaled by TANK_SCALE:
## Swarm's KINDS h / r follow it). A big rounded abdomen, its front all mouth: a large mouth with
## a disturbingly human set of square teeth behind fleshy lips. Up from the abdomen's front a
## thick organic stalk rises upright (a slight lean and curve, bulging and pinched, in fleshy
## bands) to a faceless alien bulb, its top crowded with clusters of black sensory pits: no face,
## nothing like eyes. Three legs a side, muscular haunches tapering thin to hooves. In front, two
## big muscular arms ending in red, disturbingly human hands, knuckles down, that pull it along,
## reach and grab. Leaps on and bites. Every piece reads as useful biological equipment bolted
## onto the next: raw stitched seams (_t_collar) where the stalk, the arms, the hands and each leg
## join, and round the mouth set into the abdomen's front. Parts tagged for the swarm shader's rig
## (UV.x): 0 the abdomen, 1 the stalk and bulb, 2 the jaw (lower lip, teeth, chin), 4 an arm and
## its palm, 5 its fingers, 10 + k leg k. <= 676 triangles (TANK_SHOULDER, TANK_JAW,
## TANK_KNUCKLE: the rig's pivots, in the shader too).
static func tank() -> ArrayMesh:
	if old_look():
		return _OLD.tank()
	if tank_v2_on():
		return Vat.fetch("tank")["mesh"]
	return tank_v1()


## The first overhaul's Tank-class (2026-10-12, before the v2 rebuild; the fallback if the v2
## resources are missing).
static func tank_v1() -> ArrayMesh:
	var st := _begin()
	_part = Vector2.ZERO
	_t_abdomen(st, 1.15, 0.72, false)
	_t_mouth(st, Vector3(0, 0.98, -0.7), 1.0, 0.0, true)
	# Asymmetric growths: a swollen lump on the right of the back, a smaller one low on the left
	# flank (and a pale scar across the top: _t_sack).
	_surf = SURF_SKIN
	_d_lobe(st, Vector3(-0.55, 2.08, 1.05), Vector3(0.42, 0.26, 0.5), Basis(Vector3.UP, 0.4), 5, 301, [_T_FLESH[2], _T_MOTTLE], 2)
	_d_lobe(st, Vector3(1.22, 1.05, 1.5), Vector3(0.26, 0.24, 0.32), Basis(), 5, 307, [_T_FLESH[0], _T_FLESH[2]], 2)
	_part = Vector2(1.0, 0.0)
	_t_stalk(st, [Vector3(0, 1.45, -0.3), Vector3(0.05, 1.82, -0.35), Vector3(-0.05, 2.12, -0.28), Vector3(0.0, 2.38, -0.33)], 1.0)
	_t_collar(st, Vector3(0, 1.55, -0.31), Vector3(0.05, 1.0, -0.1), 0.42, 5)
	_t_bulb(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6.0)), Vector3(0, 2.34, -0.33)), TANK_BULB_SPOTS)
	for side in [-1.0, 1.0]:
		for k in 3:
			_part = Vector2(10.0 + k, 0.0)
			var hz: float = [0.0, 0.7, 1.4][k]
			var fz: float = [-0.4, 0.9, 2.3][k]
			var hip := Vector3(side * 1.0, 1.3, hz)
			var knee := Vector3(side * 1.95, 2.3, lerpf(hz, fz, 0.45))
			_t_leg(st, hip, knee, Vector3(side * 2.62, 0.5, fz), Vector3(side * 2.75, 0.0, fz))
			_t_collar(st, hip.lerp(knee, 0.3), knee - hip, 0.42, 3)
		_part = Vector2(4.0, 0.0)
		var sh := Vector3(side * TANK_SHOULDER.x, TANK_SHOULDER.y, TANK_SHOULDER.z)
		var el := Vector3(side * 1.65, 1.2, -1.0)
		var wr := Vector3(side * 1.2, 0.4, -1.85)
		_t_arm(st, sh, el, wr, side)
		_t_collar(st, sh.lerp(el, 0.3), el - sh, 0.45, 4)
		_t_collar(st, wr, wr - el.lerp(wr, 0.42), 0.21, 3)
		_t_hand(st, Transform3D(Basis(Vector3.UP, side * 0.25), wr + Vector3(0, -0.22, -0.05)), side, 0.0, true)
	_part = Vector2.ZERO
	return _scaled(_end(st), TANK_SCALE)


## The material for a Tank-class clinging to a TSF or a vehicle (MechModel, FpArms, Allies): the
## swarm shader's Tank-class rig in its cling mode, off the ground: legs clutching, hands
## gripping, the jaw biting hard and fast.
static func cling_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/swarm.gdshader")
	m.set_shader_parameter("rig", 1)
	m.set_shader_parameter("cling", 1.0)
	m.set_shader_parameter("scuttle_speed", 12.0)
	m.set_shader_parameter("stride_len", 0.9)
	tank_setup(m)
	m.set_shader_parameter("kind_k", float(Swarm.SIZE_K["tank"]))  # (at the Tank-class's size: Swarm.SIZE_K, as the swarm draws it)
	return m


## The clingers' materials (cling_material with its own cling_ph: each one eats on its own cycle),
## shared by every model: MechModel's and FpArms' clinger `i` on slot `slot` takes chew_mat(slot * 5 + i).
const CHEW_MATS := 16
static var _chew_mats: Array[ShaderMaterial] = []


static func chew_mat(k: int, pose := 0) -> ShaderMaterial:
	if _chew_mats.is_empty():
		for p in CLING_POSES.size():
			for i in CHEW_MATS:
				var m := cling_material()
				m.set_shader_parameter("cling_ph", chew_ph(i))
				m.set_shader_parameter("cling_pose", p)
				_chew_mats.append(m)
	return _chew_mats[clampi(pose, 0, CLING_POSES.size() - 1) * CHEW_MATS + posmod(k, CHEW_MATS)]


## Clinger k's phase (0..1): spread round the cycle (the golden ratio), so a pile never chews in step.
static func chew_ph(k: int) -> float:
	return fposmod(posmod(k, CHEW_MATS) * 0.618034 + 0.13, 1.0)


## Where a clinger with phase `ph` is in its eating cycle at swarm time `bt` (Swarm._bt, the
## shader's beta_t): the swarm shader's tank_munch s, the same sum (75..99 bites per 128 s).
static func chew_s(bt: float, ph: float) -> float:
	return fposmod(fposmod(bt, 128.0) * (75.0 + floorf(ph * 25.0)) / 128.0 + ph, 1.0)


## In its cycle, when the head wrenches back with a mouthful (the scraps fly) and when the jaw
## slams shut on the plating.
const CHEW_TEAR := 0.37
const CHEW_BITE := 0.27
## The swarm shader's animation codes (the new look's E animations, 2026-10-12), packed into a
## free INSTANCE_CUSTOM channel by Swarm (and the preview tools: they can't load Swarm).
## anim_x: a level that changed from `old` to `now` (0..7 each) at swarm time bt (Swarm._bt, the
## shader's beta_t): -(1 + bt in 1/16 s + 16384 x (old + 8 now)), exact in a float. The shader
## eases from the old level to the new over ANIM_EASE s from then: a Soldier-class reaching for
## its prey (0 / 1).
const ANIM_EASE := 0.5


static func anim_x(old: int, now: int, bt: float) -> float:
	var q := int(floorf(fposmod(bt, 1024.0) * 16.0)) % 16384
	return -(1.0 + float(q) + 16384.0 * float(clampi(old, 0, 7) + 8 * clampi(now, 0, 7)))


## The level an anim_x code is easing to (0: none).
static func anim_level(x: float) -> int:
	if x > -0.5:
		return 0
	return int(floorf((-x - 1.0 + 0.5) / 16384.0)) / 8


## The bite on the hull in a clinger's own frame (its mesh, TANK_SCALE applied, before the
## clinger's own scale): where its mouth meets the plating at the bottom of the lunge. (The v2's
## baked cling cycle bites at (0.08, -0.83, -0.76): tools/blender/tank_v2_anim.py, cycles.json
## chew_mouth; posed to land on the same spot.)
const CHEW_MOUTH := Vector3(0, -0.8, -0.75)
## The clingers' holds by where they are (the Developer 2026-10-16; tools/blender/tank_v2_anim.py,
## swarm.gdshader cling_pose): the plain cling, then flat on a broad plate, wrapped round a thin limb (an
## arm), round a thick one (a thigh, a shin), astride a head raking its visor, on a wall hooked over its
## top edge. Each hold's hull in the mesh's metres under the clinger's origin: the plate's top at y
## CLING_HULL_Y; a limb's axis CLING_LIMB_R / CLING_LEG_R under that (along z); a head's front face at z
## CLING_HEAD_E, half CLING_HEAD_W wide; a wall's top edge at z CLING_EDGE_E (the world's down +z).
enum { CLING_PLAIN, CLING_FLAT, CLING_LIMB, CLING_LEG, CLING_HEAD, CLING_EDGE }
const CLING_POSES := ["cling", "cling_flat", "cling_limb", "cling_leg", "cling_head", "cling_edge"]
const CLING_HULL_Y := -0.85
const CLING_LIMB_R := 0.6
const CLING_LEG_R := 1.0
const CLING_HEAD_W := 0.9
const CLING_HEAD_E := -0.85
const CLING_EDGE_E := -1.0
## Each hold's bite (cycles.json chew_mouths: the mouth at CHEW_BITE), at the drawn size.
const _CHEW_MOUTHS := [Vector3(0.076, -0.775, -0.804), Vector3(0.022, -1.132, -0.809), Vector3(0.072, -1.006, -0.893),
	Vector3(0.072, -1.156, -0.893), Vector3(0.076, -1.106, -0.24), Vector3(0.076, -0.917, -0.007)]


static func chew_mouth(pose: int) -> Vector3:
	return (_CHEW_MOUTHS[clampi(pose, 0, 5)] as Vector3) * float(Swarm.SIZE_K["tank"])


## A bite scar on a TSF's plating (MechModel: where a clinger chews, growing while it does): a
## ragged dark hole with torn bright metal round its lip. Flat in its xz plane, ~1 m across, +y out.
static func bite_scar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 9
	var rim: Array[Vector3] = []
	var lip: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n
		var r := 0.5 * (0.7 + 0.3 * sin(i * 2.7 + 0.4))
		rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		lip.append(Vector3(cos(a) * r * 1.3, 0.04, sin(a) * r * 1.3))
	var hole := Color(0.04, 0.03, 0.03)
	var raw := Color(0.62, 0.6, 0.56)
	var burnt := Color(0.18, 0.16, 0.15)
	st.set_normal(Vector3.UP)
	for i in n:
		var j := (i + 1) % n
		st.set_color(hole)
		st.add_vertex(Vector3(0, -0.02, 0))
		st.add_vertex(rim[j])
		st.add_vertex(rim[i])
		# The torn lip: bright where the teeth scraped it, scorched between.
		st.set_color(raw if i % 2 == 0 else burnt)
		st.add_vertex(rim[i])
		st.add_vertex(rim[j])
		st.add_vertex(lip[j])
		st.add_vertex(rim[i])
		st.add_vertex(lip[j])
		st.add_vertex(lip[i])
	return st.commit()


## The rig's pivots in the built (unscaled) mesh: a shoulder (x mirrored), the jaw's hinge (y, z)
## and the fingers' knuckle line (y, z). The swarm shader's tank_shoulder / tank_jaw / tank_knuckle
## are these x TANK_SCALE.
const TANK_SHOULDER := Vector3(0.9, 1.6, -0.4)
const TANK_JAW := Vector2(0.98, -0.35)
const TANK_KNUCKLE := Vector2(0.3, -2.43)

## Tank-class colours: red / crimson chitin (the hands too), paler raw flesh on the sensor head
## and the lips, ivory teeth.
const _T_RED := Color(0.66, 0.19, 0.16)
const _T_RED2 := Color(0.5, 0.13, 0.12)
const _T_RED3 := Color(0.6, 0.17, 0.15)
const _T_HAND := Color(0.76, 0.3, 0.26)
const _T_HAND2 := Color(0.62, 0.22, 0.19)
const _T_LIP := Color(0.66, 0.32, 0.31)
const _T_LIP_WET := Color(0.74, 0.4, 0.38)
const _T_GUM := Color(0.82, 0.54, 0.53)  # pale pink (below the teeth's tooth_glow test: green too low)
const _T_THROAT := Color(0.16, 0.02, 0.03)
## The 2026-10-12 sack: mottled flesh, sagging folds darker, paler patches.
const _T_FLESH := [Color(0.66, 0.2, 0.17), Color(0.58, 0.16, 0.15), Color(0.7, 0.26, 0.22), Color(0.61, 0.2, 0.2)]
const _T_FOLD := Color(0.36, 0.07, 0.08)
const _T_NAIL := Color(0.76, 0.54, 0.48)
const _T_MOTTLE := Color(0.76, 0.42, 0.38)
const _T_TOOTH := Color(0.93, 0.89, 0.78)
const _T_HOOF := Color(0.2, 0.12, 0.1)
const _T_SENSOR := Color(0.78, 0.4, 0.34)
const _T_SPOT := Color(0.03, 0.02, 0.02)
const _T_SPOT2 := Color(0.1, 0.04, 0.04)
## The seams where one piece is bolted onto the next: raw dark flesh and pale scar tissue, stitched.
const _T_SEAM := Color(0.24, 0.04, 0.06)
const _T_SCAR := Color(0.66, 0.42, 0.36)
## The bulb's black pits (BetaMeshes._t_bulb): fewer on a corpse's.
const TANK_BULB_SPOTS := 40
const _T_GORE := Color(0.34, 0.03, 0.03)
const _T_GORE2 := Color(0.5, 0.06, 0.05)
const _T_BONE := Color(0.88, 0.84, 0.74)


## The abdomen, centred at height y (ys: its squash). Whole: a soft, lumpy sack of flesh along z
## (_t_sack). split (a corpse): the old six-sided shell with its back torn open, the top two faces
## gone, the torn edges flared out and gory, a cavity under them.
static func _t_abdomen(st: SurfaceTool, y: float, ys: float, split: bool) -> void:
	if not split:
		_t_sack(st, y, ys)
		return
	var pts := [Vector3(0, y - 0.15, -0.6), Vector3(0, y - 0.07, -0.15), Vector3(0, y + 0.1, 0.7), Vector3(0, y + 0.12, 1.55), Vector3(0, y, 2.2)]
	var radii := [0.86, 1.05, 1.32, 1.12, 0.58]
	var angs := []
	# (corners at 30..150 degrees are the top; leave the top face pair out, flare the rim)
	for a in [150.0, 210.0, 270.0, 330.0, 390.0]:
		angs.append(Vector2(deg_to_rad(a), 1.0))
	angs[0] = Vector2(deg_to_rad(140.0), 1.25)
	angs[4] = Vector2(deg_to_rad(400.0), 1.25)
	_t_shell(st, pts, radii, angs, ys, [_T_RED, _T_RED2, _T_RED, _T_RED3], 0.0, 0.0, true)


## The abdomen whole (2026-10-12 overhaul, after docs/art/beta/tank_warrior_concept.png): a soft
## sack of flesh, no hard facets: ten corners a ring, every corner pushed about a little (lumpy),
## sagging folds across it (each fold ring pinched in and darker), its underside hanging, a bulge
## swelling off its left flank (asymmetric), nearly flat at the front (the mouth's face) and
## rounded off behind. Mottled flesh, paler patches on top. 140 triangles.
static func _t_sack(st: SurfaceTool, y: float, ys: float) -> void:
	var pts := [Vector3(0, y - 0.15, -0.6), Vector3(0, y - 0.1, -0.2), Vector3(0, y + 0.02, 0.3), Vector3(0, y + 0.1, 0.8),
		Vector3(0, y + 0.12, 1.3), Vector3(0, y + 0.06, 1.8), Vector3(0, y - 0.04, 2.2)]
	var radii := [0.88, 1.04, 1.24, 1.34, 1.28, 1.06, 0.66]
	var fold := [0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
	var n := 10
	var rings := []
	var cols := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := tng.cross(Vector3.UP).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		var rc := []
		for k in n:
			var a := TAU * k / n
			var ca := cos(a)
			var sa := sin(a)
			var r: float = float(radii[i]) * (1.0 + (_hash(i * 37 + k * 11 + 5) - 0.5) * 0.12 - float(fold[i]) * 0.07)
			# (u is -x: cos(a) > 0 is the left flank, the bulge there over the middle rings)
			r *= 1.0 + 0.1 * maxf(ca, 0.0) * float(i >= 2 and i <= 4) * (1.0 - absf(sa))
			var p: Vector3 = (pts[i] as Vector3) + (u * ca + v * sa * ys) * r
			if sa < 0.0:
				p.y += sa * 0.06  # the belly sags
			ring.append(p)
			var col: Color = _T_FLESH[(k + i * 3) % _T_FLESH.size()]
			if sa > 0.3 and _hash(i * 53 + k * 7) < 0.35:
				col = col.lerp(_T_MOTTLE, 0.55)  # pale patches on top
			if fold[i] > 0.5:
				col = col.lerp(_T_FOLD, 0.6)
			if (i == 2 and k == 2) or (i == 3 and k == 3) or (i == 4 and k == 3):
				col = _T_SCAR  # (an old wound, healed pale and puckered)
			if sa < -0.4:
				col = col.darkened(0.25)
			rc.append(col)
		rings.append(ring)
		cols.append(rc)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in n:
			var k2 := (k + 1) % n
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			_tri_c(st, q[0], q[1], q[2], o, [cols[i][k], cols[i][k2], cols[i + 1][k2]])
			_tri_c(st, q[0], q[2], q[3], o, [cols[i][k], cols[i + 1][k2], cols[i + 1][k]])
	var front: Vector3 = (pts[0] as Vector3) + Vector3(0, 0, -0.02)
	var back: Vector3 = (pts[pts.size() - 1] as Vector3) + Vector3(0, 0, 0.42)
	var e := pts.size() - 1
	for k in n:
		var k2 := (k + 1) % n
		_tri_c(st, rings[0][k], rings[0][k2], front, Vector3.FORWARD, [cols[0][k], cols[0][k2], _T_FOLD])
		_tri_c(st, rings[e][k], rings[e][k2], back, Vector3.BACK, [cols[e][k], cols[e][k2], _T_FLESH[1]])


## A shell through `pts` (rings of corners at angles angs[i].x, radius x angs[i].y; 0 = -x side,
## 90 degrees = up), squashed vertically by ys, its faces in bands of `cols`. front / back: cap
## tips that far out (x the end's radius; 0: no cap). torn: the open edges get a gory lip.
static func _t_shell(st: SurfaceTool, pts: Array, radii: Array, angs: Array, ys: float, cols: Array, front: float, back: float, torn: bool) -> void:
	var rings := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := tng.cross(Vector3.UP).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for a in angs:
			var r: float = float(radii[i]) * (a as Vector2).y
			if torn and (a == angs[0] or a == angs[angs.size() - 1]):
				r *= 1.0 + 0.18 * sin(float(i) * 2.7 + a.x)  # ragged
			ring.append((pts[i] as Vector3) + (u * cos(a.x) + v * sin(a.x) * ys) * r)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in angs.size() - 1:
			var q := [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			var col: Color = cols[(k + i) % cols.size()]
			var cs := [col, col, col, col]
			if torn and k == 0:
				cs[0] = _T_GORE
				cs[3] = _T_GORE
			if torn and k == angs.size() - 2:
				cs[1] = _T_GORE
				cs[2] = _T_GORE
			_tri_c(st, q[0], q[1], q[2], o, [cs[0], cs[1], cs[2]])
			_tri_c(st, q[0], q[2], q[3], o, [cs[0], cs[2], cs[3]])
	for e in [0, pts.size() - 1]:
		var f: float = front if e == 0 else back
		if f <= 0.0:
			continue
		var nb: Vector3 = pts[1 if e == 0 else e - 1]
		var tip: Vector3 = (pts[e] as Vector3) + ((pts[e] as Vector3) - nb).normalized() * float(radii[e]) * f
		for k in angs.size() - 1:
			_tri(st, rings[e][k], rings[e][k + 1], tip, tip - (pts[e] as Vector3), _T_RED2 if k % 2 == 0 else _T_RED3)


## The mouth on the abdomen's flat front, centred at c (its face's plane at c.z), sy tall (1: the
## live one), the jaw dropped `open` m (a corpse's slack jaw). Unmistakably human, and wrong for
## being there (the Developer, 2026-10-12): thick fleshy lips peeled back off pale pink gums, and
## a full human set along a curved arch: incisors, pointed canines, premolars and broad molars
## toward the corners, slightly uneven, crowded below, one missing above; a dark throat behind.
## jaw: tag the lower lip, gum, teeth and chin as the jaw (UV.x 2). ~230 triangles.
## _mk scales it across and in depth (the Warrior-class's: BetaMeshes.warrior), _mlite a cheaper
## build (no biting edges, fewer segments: ~110 triangles), _mchin the chin's colour.
static var _mk := 1.0
static var _mlite := false
static var _mchin := Color(0.58, 0.16, 0.15)


static func _t_mouth(st: SurfaceTool, c: Vector3, sy: float, open: float, jaw: bool) -> void:
	var s0 := _surf
	var p0 := _part
	_surf = SURF_SKIN
	var seg := 3 if _mlite else 6
	# The throat: dark and wet, set back behind the teeth.
	for k in seg:
		var a0 := _t_arch(c, -1.0 + 2.0 * k / seg) + Vector3(0, 0, 0.035 * _mk)
		var a1 := _t_arch(c, -1.0 + 2.0 * (k + 1) / seg) + Vector3(0, 0, 0.035 * _mk)
		_quad(st, Vector3(a0.x, c.y + 0.37 * sy, a0.z), Vector3(a1.x, c.y + 0.37 * sy, a1.z),
			Vector3(a1.x, c.y - 0.37 * sy - open, a1.z), Vector3(a0.x, c.y - 0.37 * sy - open, a0.z), Vector3.FORWARD, _T_THROAT)
	for up in [true, false]:
		if not up and jaw:
			_part = Vector2(2.0, 0.0)
		var sg := 1.0 if up else -1.0
		var cy := c.y if up else c.y - open
		var gum_y := cy + sg * 0.235 * sy  # the gum line (the teeth's roots)
		var lip_y := cy + sg * 0.385 * sy
		# Gums: a pale pink band along the arch, from the teeth's roots to the lip.
		_surf = SURF_GUM
		for k in seg:
			var t0 := -1.0 + 2.0 * k / seg
			var t1 := t0 + 2.0 / seg
			var a0 := _t_arch(c, t0)
			var a1 := _t_arch(c, t1)
			_quad(st, Vector3(a0.x, gum_y - sg * 0.03 * sy, a0.z + 0.02 * _mk), Vector3(a1.x, gum_y - sg * 0.03 * sy, a1.z + 0.02 * _mk),
				Vector3(a1.x, lip_y, a1.z + 0.04 * _mk), Vector3(a0.x, lip_y, a0.z + 0.04 * _mk), Vector3.FORWARD, _T_GUM if up else _T_GUM.darkened(0.08))
		# The teeth, corner to corner along the arch.
		_surf = SURF_TOOTH
		_t_teeth(st, c, gum_y, sg, sy, up)
		# The lip: a thick rolled tube along the arch, peeled back up off the gums.
		_surf = SURF_LIP
		var lp: Array = []
		var lr: Array = []
		var nl := 5 if _mlite else 7
		for k in nl:
			var t := -1.08 + k * 2.16 / (nl - 1)
			var a := _t_arch(c, t)
			var swell := 1.0 - 0.55 * pow(absf(t) / 1.08, 3.0)
			lp.append(Vector3(a.x, lip_y + sg * (0.035 - 0.03 * absf(t)) * sy, a.z - 0.07 * swell * _mk))
			lr.append((0.085 if up else 0.095) * swell * maxf(sy, 0.7 * _mk))
		_tube(st, lp, lr, 3 if _mlite else 5, [_T_LIP, _T_LIP_WET, _T_LIP.darkened(0.12), _T_LIP, _T_LIP_WET], 1.0, false)
	# The chin under it, soft flesh, human.
	_surf = SURF_HUMAN
	_cube(st, Vector3(c.x, c.y - open - 0.43 * sy, c.z + 0.18 * _mk), Vector3(0.86 * _mk, 0.16 * sy, 0.4 * _mk), _mchin)
	_surf = s0
	_part = p0


## A point on the mouth's arch (c its centre, t -1..1 corner to corner): the corners curve back.
static func _t_arch(c: Vector3, t: float) -> Vector3:
	var a := t * 1.0
	return Vector3(c.x + 0.6 * _mk * sin(a) / sin(1.0), 0.0, c.z + 0.08 * _mk * (1.0 - cos(a)) / (1.0 - cos(1.0)))


## One row of human teeth along the mouth's arch (up: the upper row, hanging from gum_y; else the
## lower, standing on it): molar, premolar, canine, two incisors a side, mirrored. Each a front
## face and its biting edge (canines pointed); each tooth a little different (length, lean, how
## yellow); the lower incisors crowded, one turned; one upper premolar missing (a dark gap).
static func _t_teeth(st: SurfaceTool, c: Vector3, gum_y: float, sg: float, sy: float, up: bool) -> void:
	# [half-width (along the arch's t), length, kind: 0 incisor, 1 canine, 2 premolar, 3 molar]
	var row: Array = [[0.11, 0.11, 3], [0.086, 0.14, 2], [0.08, 0.2, 1], [0.075, 0.17, 0], [0.092, 0.2, 0]]
	if not up:
		row = [[0.11, 0.1, 3], [0.086, 0.13, 2], [0.078, 0.18, 1], [0.063, 0.15, 0], [0.067, 0.15, 0]]
	var seq: Array = []
	for k in row.size():
		seq.append([row[k], -1.0, k])
	for k in range(row.size() - 1, -1, -1):
		seq.append([row[k], 1.0, k])
	var tot := 0.0
	for e in seq:
		tot += float(e[0][0]) * 2.0
	var t := -tot * 0.5
	var sd := 0 if up else 50
	for e in seq:
		var hw: float = e[0][0]
		var tc := t + hw
		t += hw * 2.0
		sd += 1
		if up and e[1] > 0.0 and e[2] == 1:
			continue  # (one missing: the gum shows through, the throat dark behind)
		var kind: int = e[0][2]
		var crowd := 0.0 if up or kind != 0 else 0.015
		var len: float = float(e[0][1]) * sy * (0.88 + _hash(sd * 7 + 3) * 0.24)
		var a := _t_arch(c, tc - hw * 0.92 + crowd)
		var b := _t_arch(c, tc + hw * 0.92 - crowd)
		var lean := (_hash(sd * 7 + 4) - 0.5) * 0.025
		var fwd := -0.025 * _mk if (not up and kind == 0 and _hash(sd * 7 + 5) < 0.5) else 0.0  # (crowded: pushed out of line)
		var z0 := -0.035 * _mk + fwd
		var y0 := gum_y + sg * 0.01
		var y1 := gum_y - sg * len
		var col := _T_TOOTH.darkened(_hash(sd * 7 + 6) * 0.12 + (0.08 if kind >= 2 else 0.0))
		var tip := 0.94 if kind == 0 else (0.9 if kind == 3 else 0.84)
		var pa := Vector3(a.x, y0, a.z + z0 + lean)
		var pb := Vector3(b.x, y0, b.z + z0 - lean)
		var pc := Vector3(lerpf(a.x, b.x, 0.5 + tip * 0.5), y1, lerpf(a.z, b.z, 0.5) + z0)
		var pd := Vector3(lerpf(a.x, b.x, 0.5 - tip * 0.5), y1, lerpf(a.z, b.z, 0.5) + z0)
		var depth := Vector3(0, 0, (0.06 if kind < 3 else 0.1) * _mk)
		if kind == 1:
			# a canine: tapering to a point past the others
			var pt := Vector3((a.x + b.x) * 0.5, y1 - sg * 0.04 * sy, (a.z + b.z) * 0.5 + z0)
			_tri(st, pa, pb, pc, Vector3.FORWARD, col)
			_tri(st, pa, pc, pt, Vector3.FORWARD, col)
			_tri(st, pa, pt, pd, Vector3.FORWARD, col)
			if _mlite:
				continue
			_tri(st, pd, pt, pt + depth, Vector3(0, -sg, 0), col.darkened(0.15))
			_tri(st, pt, pc, pc + depth, Vector3(0, -sg, 0), col.darkened(0.15))
		else:
			_quad(st, pa, pb, pc, pd, Vector3.FORWARD, col)
			if not _mlite:
				_quad(st, pd, pc, pc + depth, pd + depth, Vector3(0, -sg, 0), col.darkened(0.12))


## The sensor stalk: a thick, organic six-sided column through pts (upright, leaning a little),
## its girth swelling and pinching along it (x r), in fleshy bands of red.
static func _t_stalk(st: SurfaceTool, pts: Array, r: float) -> void:
	var s0 := _surf
	_surf = SURF_SKIN
	var girth := [0.36, 0.28, 0.32, 0.26, 0.3]
	var rings := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := tng.cross(Vector3.FORWARD if absf(tng.z) < 0.9 else Vector3.UP).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for k in 6:
			var a := TAU * (k + 0.5 * (i % 2)) / 6.0
			var rr: float = float(girth[i % girth.size()]) * r * (1.0 + 0.1 * sin(float(k * 3 + i)))
			ring.append((pts[i] as Vector3) + (u * cos(a) + v * sin(a)) * rr)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		var col: Color = [_T_RED2, _T_RED3, _T_RED, _T_RED3][i % 4]
		for k in 6:
			var q := [rings[i][k], rings[i][(k + 1) % 6], rings[i + 1][(k + 1) % 6], rings[i + 1][k]]
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			_tri_c(st, q[0], q[1], q[2], o, [col, col, col.darkened(0.25)])
			_tri_c(st, q[0], q[2], q[3], o, [col, col.darkened(0.25), col.darkened(0.25)])
	_surf = s0


## A fleshy lip: a four-sided bar `w` wide and `h` tall along x, centred at c (its ends hidden in
## the mouth's corners). 8 triangles.
static func _t_lip(st: SurfaceTool, c: Vector3, w: float, h: float) -> void:
	var y := h * 0.5
	var zz := 0.08
	var pts := [Vector3(0, y, 0), Vector3(0, 0, -zz), Vector3(0, -y, 0), Vector3(0, 0, zz)]
	for k in 4:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[(k + 1) % 4]
		var l := Vector3(-w * 0.5, 0, 0)
		_quad(st, c + l + a, c - l + a, c - l + b, c + l + b, a + b, _T_LIP if k < 2 else _T_LIP.darkened(0.15))


## The sensor bulb on top of the stalk, in its own frame (xf: its root at the origin, up its local
## +y): a raw stitched seam where it is grafted onto the stalk, then a faceless alien swelling
## closing to a rounded top, nothing on it but `spots` black sensory pits crowded in clusters all
## over its top and upper sides (insect ocelli: no face, nothing in a face's arrangement). One
## triangle a pit.
static func _t_bulb(st: SurfaceTool, xf: Transform3D, spots: int) -> void:
	var s0 := _surf
	_surf = SURF_SKIN
	var hs := [0.0, 0.13, 0.4]
	var rs := [0.32, 0.5, 0.48]
	var tip := Vector3(0, 0.7, 0)
	var rings := []
	for i in hs.size():
		var ring := []
		for k in 6:
			var a := TAU * (k + 0.5) / 6.0
			ring.append(Vector3(cos(a) * float(rs[i]), float(hs[i]), sin(a) * float(rs[i])))
		rings.append(ring)
	for i in hs.size() - 1:
		for k in 6:
			var k2 := (k + 1) % 6
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var o: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25 - Vector3(0, (float(hs[i]) + float(hs[i + 1])) * 0.5, 0)
			var col: Color
			if i == 0:
				col = _T_SCAR if k % 2 == 0 else _T_RED3  # (the graft: stitched scar and raw flesh)
			else:
				col = _T_SENSOR if k % 2 == 0 else _T_SENSOR.darkened(0.08)
			_quad(st, xf * q[0], xf * q[1], xf * q[2], xf * q[3], xf.basis * o, col)
	for k in 6:
		var a: Vector3 = rings[2][k]
		var b: Vector3 = rings[2][(k + 1) % 6]
		_tri(st, xf * a, xf * b, xf * tip, xf.basis * ((a + b) * 0.5 + tip - Vector3(0, 0.4, 0)), _T_SENSOR.lightened(0.06) if k % 2 == 0 else _T_SENSOR)
	# The pits: on each face of the top a big one with smaller ones crowded round it, on each face
	# of the side band a few more; each a dark triangle laid flat on its face, lifted a touch. Made biggest first round the faces, so fewer `spots` still spreads them all over.
	var made := 0
	for j in 6:
		for f in 6:
			for top in [true, false]:
				var n := (5 + f % 2) if top else (2 + (f + 1) % 2)
				if j >= n or made >= spots:
					continue
				var a0: Vector3 = rings[2 if top else 1][f]
				var a1: Vector3 = rings[2 if top else 1][(f + 1) % 6]
				var b0: Vector3 = tip if top else rings[2][f]
				var b1: Vector3 = tip if top else rings[2][(f + 1) % 6]
				var e1 := (a1 - a0).normalized()
				var nrm := e1.cross(b0.lerp(b1, 0.5) - a0.lerp(a1, 0.5)).normalized()
				if nrm.dot(a0.lerp(b1, 0.5) - Vector3(0, 0.2, 0)) < 0.0:
					nrm = -nrm
				var e2 := nrm.cross(e1)
				var hj := _hash(f * 41 + j * 17 + (0 if top else 300))
				var ang := hj * TAU + j * 2.1
				# (each face's cluster somewhere different on it: no row of matching pits, nothing like eyes)
				var uc := 0.35 + 0.3 * _hash(f * 59 + (0 if top else 7))
				var tc := (0.18 + 0.3 * _hash(f * 61 + 3)) if top else (0.35 + 0.3 * _hash(f * 67 + 5))
				var u := uc + (0.0 if j == 0 else cos(ang) * 0.24) + (_hash(f * 13 + j * 7 + 1) - 0.5) * 0.12
				var t := tc + (0.0 if j == 0 else sin(ang) * (0.17 if top else 0.28))
				u = clampf(u, 0.12, 0.88)
				t = clampf(t, 0.06, 0.78 if top else 0.95)
				var p := a0.lerp(a1, u).lerp(b0.lerp(b1, u), t)
				var sz := (0.065 + 0.02 * hj if j == 0 else 0.03 + 0.022 * hj) * (1.0 - 0.4 * t if top else 1.0)
				var r := hj * TAU
				var d1 := (e1 * cos(r) + e2 * sin(r)) * sz
				var d2 := (e2 * cos(r) - e1 * sin(r)) * sz
				var c := p + nrm * 0.008
				_tri(st, xf * (c + d1 * 1.3), xf * (c - d1 * 0.65 + d2 * 1.1), xf * (c - d1 * 0.65 - d2 * 1.1), xf.basis * nrm, _T_SPOT if j == 0 else _T_SPOT2)
				made += 1
	_surf = s0


## A seam where one piece of equipment is bolted onto the next: a short band round the join at
## `at` (along dir, r round, `sides` to match the limb's), stitched in raw dark flesh and pale scar.
static func _t_collar(st: SurfaceTool, at: Vector3, dir: Vector3, r: float, sides: int) -> void:
	var d := dir.normalized() * 0.07
	var s0 := _surf
	_surf = SURF_SKIN
	_tube(st, [at - d, at + d], [r, r], sides, [_T_SEAM, _T_SCAR] if sides % 2 == 0 else [_T_SEAM, _T_SCAR, _T_SEAM.lerp(_T_SCAR, 0.4)], 1.0, false)
	_surf = s0


## A leg: a jumper's haunch, thick bulging muscle swelling out of the hip up to the knee (it
## leaps), then the shin tapering thin to the ankle, and a dark hoof flaring from the ankle down
## to the ground. One four-sided tube, 24 triangles, and the hoof's 4.
static func _t_leg(st: SurfaceTool, hip: Vector3, knee: Vector3, ankle: Vector3, foot: Vector3) -> void:
	var thigh := hip.lerp(knee, 0.5) + Vector3(0, 0.08, 0)
	_tube(st, [hip, thigh, knee, ankle], [0.3, 0.42, 0.19, 0.07], 5, [_T_RED, _T_RED3, _T_RED2, _T_FLESH[3]], 1.0, false)
	_spike_open(st, foot, ankle + (ankle - foot) * 0.15, 0.34, _T_HOOF)


## A big muscular arm: one four-sided tube from the shoulder over a bulging upper arm, the
## elbow and a thick forearm to the wrist.
static func _t_arm(st: SurfaceTool, sh: Vector3, el: Vector3, wr: Vector3, side: float) -> void:
	var bi := (sh + el) * 0.5 + Vector3(side * 0.05, 0.1, 0)
	var fa := el.lerp(wr, 0.42) + Vector3(side * 0.06, 0, 0)
	var g := 1.0 + side * 0.06  # (the right arm a little the heavier: grown, not machined)
	_tube(st, [sh, bi, el, fa, wr], [0.36 * g, 0.44 * g, 0.28, 0.31 * g, 0.16], 5, [_T_RED, _T_RED3, _T_RED2, _T_FLESH[3]], 1.0, false)


## A human hand, in its own frame (xf): the wrist at the origin, fingers forward along -z, the
## palm down, the thumb on the inner side (-side x). curl 0: knuckles down, fingertips on the
## ground; 1: a fist. tag: the fingers are UV.x 5 (they close in the shader).
static func _t_hand(st: SurfaceTool, xf: Transform3D, side: float, curl: float, tag: bool) -> void:
	var s0 := _surf
	_surf = SURF_HUMAN
	_cube_xf(st, xf * Transform3D(Basis(), Vector3(0, 0.12, -0.28)), Vector3(0.48, 0.15, 0.56), _T_HAND2)
	var p0 := _part
	if tag:
		_part = Vector2(5.0, 0.0)
	var lens := [0.32, 0.42, 0.45, 0.4]  # little finger (outer side) to forefinger
	for i in 4:
		var x := side * (0.18 - i * 0.12)
		var l: float = lens[i]
		var a1 := 0.3 + curl * 1.2
		var a2 := a1 + 0.65 + curl * 1.3
		var k0 := Vector3(x, 0.13, -0.54)
		var k1 := k0 + Vector3(0, -sin(a1), -cos(a1)) * l * 0.55
		var k2 := k1 + Vector3(0, -sin(a2), -cos(a2)) * l * 0.5
		_tube(st, [xf * k0, xf * k1, xf * k2], [0.065, 0.058, 0.045], 3, [_T_HAND, _T_HAND2], 1.0, false)
		_t_nail(st, xf, k1, k2, 0.045)
	# The thumb, out from the inner side and forward.
	var t0 := Vector3(-side * 0.22, 0.1, -0.16)
	var t1 := t0 + Vector3(-side * 0.16, -0.06, -0.14)
	var t2 := t1 + Vector3(-side * 0.04, -0.06 - curl * 0.05, -0.16 + curl * 0.1)
	_tube(st, [xf * t0, xf * t1, xf * t2], [0.07, 0.06, 0.048], 3, [_T_HAND, _T_HAND2], 1.0, false)
	_t_nail(st, xf, t1, t2, 0.048)
	_part = p0
	_surf = s0


## A human fingernail on the back of a finger's last joint (k1 -> k2, in the hand's frame xf), r
## the finger's thickness there: a pale flat plate. 2 triangles.
static func _t_nail(st: SurfaceTool, xf: Transform3D, k1: Vector3, k2: Vector3, r: float) -> void:
	var d := (k2 - k1).normalized()
	var across := d.cross(Vector3.UP).normalized()
	if across.length_squared() < 0.5:
		across = Vector3.RIGHT
	var up := across.cross(d).normalized()
	if up.y < 0.0:
		up = -up
	var c := k1.lerp(k2, 0.75) + up * r * 0.92
	var w := across * r * 0.62
	var l := d * r * 0.8
	var s0 := _surf
	_surf = SURF_PLAIN
	_quad(st, xf * (c - w - l), xf * (c + w - l), xf * (c + w + l * 0.9), xf * (c - w + l * 0.9), xf.basis * up, _T_NAIL)
	_surf = s0


## Two triangles (a, b, c, d in order round the quad), facing `out`.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	_tri(st, a, b, c, out, col)
	_tri(st, a, c, d, out, col)


## The far stand-in (past the mid LOD): the abdomen, the legs and arms as one low wide block, the
## stalk's bulb up on top (dark with its pits). 36 triangles.
static func tank_far() -> ArrayMesh:
	if old_look():
		return _OLD.tank_far()
	if tank_v2_on():
		# (the v2's silhouette: the low broad face-body, the big pod up on its stalk, the two arms
		# raised up beside the face, the legs' low ring; full size, its own crimson. 60 triangles)
		var sv := _begin()
		_cube(sv, Vector3(0, 1.42, 0.2), Vector3(2.6, 1.9, 2.3), Color(0.6, 0.15, 0.15))
		_cube(sv, Vector3(0, 0.5, 0.25), Vector3(4.6, 0.85, 3.9), Color(0.42, 0.1, 0.1))  # (the legs +20 %, 2026-10-29: the body 0.17 up)
		_cube(sv, Vector3(0, 2.92, -0.34), Vector3(0.82, 0.92, 0.82), Color(0.7, 0.3, 0.29))
		for side in [-1.0, 1.0]:
			_cube(sv, Vector3(side * 1.55, 2.57, -0.4), Vector3(0.5, 1.0, 0.5), Color(0.58, 0.15, 0.15))
		return _end(sv)
	var st := _begin()
	_cube(st, Vector3(0, 1.35, 0.75), Vector3(2.3, 1.6, 2.9), _T_RED2)
	_cube(st, Vector3(0, 1.0, 0.3), Vector3(5.2, 0.9, 4.4), Color(0.48, 0.1, 0.08))
	_cube(st, Vector3(0, 2.3, -0.33), Vector3(0.6, 1.2, 0.6), _T_SENSOR.darkened(0.45))
	return _scaled(_end(st), TANK_SCALE)


# --- Tank-class corpses -------------------------------------------------------------------
# Prebuilt meshes, drawn in their own swarm chunks (Swarm.CORPSE_MESHES: a death moves the
# creature to its variant's chunk). Flat: sprawled and slumped at 25-40 % of the live height so
# a big fight's dead don't pile up into a wall, legs splayed flat, arms and hands flopped out,
# the sensor stalk down on the ground, its bulb lying at its end. Parts blown off are simply not in the mesh (a ragged stump
# with a bone end at the break): every variant is missing something, and is cheaper than the
# live mesh. No organs: the inside is dark gore and bone/chitin ribs.

## How many corpse meshes (tank_dead(1..n)), and which ones heavy and light kills leave.
const TANK_DEAD_VARIANTS := 8  # (5: the sword's, hacked almost in two; 6-8, 2026-11-16: spun onto its side, sat back and slumped, died reaching)
const TANK_DEAD_HEAVY := [1, 4, 6]  # 120 mm, 57 mm, blasts: limbs blown off, blown apart, spun over
const TANK_DEAD_LIGHT := [2, 3, 7, 8]  # rifle fire: split open, stalk snapped, sat back and slumped, died reaching
const TANK_DEAD_ANY := [1, 2, 3, 4, 6, 7, 8]  # (any but the sword's)


## Corpse variant v (1..TANK_DEAD_VARIANTS).
static func tank_dead(v: int) -> ArrayMesh:
	if old_look():
		return _OLD.tank_dead(v)
	if tank_v2_on() and ResourceLoader.exists("res://assets/beta/vat/tank_dead%d_mesh.res" % v):
		# (the v2's: the live model skinned into a sprawl, parts blown off: tools/blender/tank_v2_extra.py)
		return load("res://assets/beta/vat/tank_dead%d_mesh.res" % v)
	match v:
		1:
			return tank_dead_limbs()
		2:
			return tank_dead_split()
		3:
			return tank_dead_stalk()
		_:
			return tank_dead_blown()


## Limbs blown off: the left arm and the two front left legs gone (stumps), the rest sprawled.
static func tank_dead_limbs() -> ArrayMesh:
	return _tank_corpse({"lose": ["la", "l0", "l1"], "seed": 1})


## Split open: the back torn open along its length, bone ribs and the spine sticking up out of
## the dark cavity; the right hand blown off at the wrist, a middle leg gone.
static func tank_dead_split() -> ArrayMesh:
	return _tank_corpse({"split": true, "lose": ["rh", "l1"], "seed": 2})


## The sensor stalk snapped off (the bulb gone, a ragged bone-ended stump) and a hind leg gone.
static func tank_dead_stalk() -> ArrayMesh:
	return _tank_corpse({"snap": true, "lose": ["r2"], "seed": 3})


## Blown apart: split open, the stalk snapped, the right arm and both hind legs gone.
static func tank_dead_blown() -> ArrayMesh:
	return _tank_corpse({"split": true, "snap": true, "lose": ["ra", "l2", "r2"], "seed": 4})


## The corpses' far stand-in: a flat slab with the splayed legs round it. 24 triangles.
static func tank_dead_far() -> ArrayMesh:
	if old_look():
		return _OLD.tank_dead_far()
	if tank_v2_on():
		var sv := _begin()
		_cube(sv, Vector3(0, 0.55, 0.3), Vector3(2.8, 1.1, 2.6), Color(0.42, 0.1, 0.1))
		_cube(sv, Vector3(0, 0.15, 0.2), Vector3(6.4, 0.3, 5.2), Color(0.34, 0.07, 0.07))
		return _end(sv)
	var st := _begin()
	_cube(st, Vector3(0, 0.5, 0.7), Vector3(2.5, 1.0, 2.9), _T_RED2.darkened(0.2))
	_cube(st, Vector3(0, 0.15, 0.2), Vector3(5.8, 0.3, 4.6), Color(0.4, 0.08, 0.07))
	return _scaled(_end(st), TANK_SCALE)


## A corpse lying flat. o: "lose" (limbs gone: "la"/"ra" an arm, "lh"/"rh" a hand, "l0".."r2"
## a leg, front to back), "split" (the back torn open), "snap" (the stalk snapped, no bulb),
## "seed" (how the limbs lie).
static func _tank_corpse(o: Dictionary) -> ArrayMesh:
	var st := _begin()
	_part = Vector2.ZERO
	var lose: Array = o.get("lose", [])
	var sd: int = o.get("seed", 0)
	var split: bool = o.get("split", false)
	var y := 0.5
	_t_abdomen(st, y, 0.34, split)
	if split:
		# The cavity: a dark gory floor, the spine down it and broken ribs jutting up and out.
		_quad(st, Vector3(-0.8, 0.4, -0.4), Vector3(0.8, 0.4, -0.4), Vector3(0.7, 0.44, 1.9), Vector3(-0.7, 0.44, 1.9), Vector3.UP, _T_GORE)
		_limb(st, Vector3(0.05, 0.5, -0.2), Vector3(-0.05, 0.48, 1.85), 0.14, _T_BONE.darkened(0.1))
		for k in 4:
			var z := -0.05 + k * 0.55
			for side in [-1.0, 1.0]:
				var h := _hash(sd * 31 + k * 7 + int(side + 1.0))
				var tip := Vector3(side * (0.8 + 0.35 * h), 0.75 + 0.22 * h, z + (h - 0.5) * 0.3)
				_spike(st, Vector3(side * 0.18, 0.48, z), tip, 0.13, _T_BONE if h > 0.3 else _T_BONE.darkened(0.25))
	# The mouth agape on the front.
	_t_mouth(st, Vector3(0, y - 0.08, -0.68), 0.58, 0.1, false)
	# The stalk down on the ground, the bulb lying on its side; or snapped short.
	if o.get("snap", false):
		# (the thick column snapped near its base, the stub slumped forward)
		_t_stalk(st, [Vector3(0, y + 0.18, -0.3), Vector3(0.1, y + 0.34, -0.5), Vector3(0.28, y + 0.36, -0.78)], 0.85)
		_t_collar(st, Vector3(0.03, y + 0.24, -0.36), Vector3(0.1, 0.16, -0.2), 0.36, 5)
		_t_stump(st, Vector3(0.28, y + 0.36, -0.78), Vector3(0.45, 0.1, -0.88).normalized(), 0.24)
	else:
		# (the column toppled over onto the ground, the bulb lying on its side at its end)
		_t_stalk(st, [Vector3(0, y + 0.18, -0.3), Vector3(0.2, 0.42, -0.8), Vector3(0.42, 0.34, -1.25), Vector3(0.58, 0.32, -1.65)], 0.9)
		_t_collar(st, Vector3(0.06, y + 0.12, -0.45), Vector3(0.2, -0.1, -0.5), 0.36, 5)
		var dir := Vector3(0.18, 0.02, -0.5).normalized()
		var hb := Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir)) * Basis(Vector3.UP, 0.8)
		_t_bulb(st, Transform3D(hb, Vector3(0.6, 0.4, -1.62)), TANK_BULB_SPOTS * 2 / 3)
	for side in [-1.0, 1.0]:
		var sname := "l" if side < 0.0 else "r"
		# Legs splayed out flat, each a little differently.
		for k in 3:
			var hz: float = [0.0, 0.7, 1.4][k]
			var hip := Vector3(side * 0.95, y - 0.02, hz)
			var spread: float = [-0.55, 0.15, 0.8][k] + (_hash(sd * 13 + k * 5 + int(side + 1.0)) - 0.5) * 0.35
			var out := Vector3(side * cos(spread), 0, sin(spread))
			if lose.has(sname + str(k)):
				_t_stump(st, hip + out * 0.2, (out + Vector3(0, 0.25, 0)).normalized(), 0.2)
				continue
			_t_collar(st, hip + out * 0.3, out, 0.38, 3)
			var bend := (_hash(sd * 17 + k * 3 + int(side + 1.0)) - 0.5) * 0.9
			var out2 := Vector3(side * cos(spread + bend * side), 0, sin(spread + bend * side))
			var knee := hip + out * 1.05 + Vector3(0, 0.12 + 0.3 * absf(bend), 0)
			var ankle := knee + out2 * 1.1 + Vector3(0, -knee.y + 0.18, 0)
			_tube(st, [hip, hip.lerp(knee, 0.5) + Vector3(0, 0.05, 0), knee, ankle], [0.28, 0.38, 0.18, 0.07], 4, [_T_RED, _T_RED3, _T_RED2], 1.0, false)
			_spike(st, ankle + out2 * 0.32 + Vector3(0, -0.04, 0), ankle, 0.3, _T_HOOF)
		# The arm flopped out forward and to the side, the hand palm up, fingers half curled.
		var sh := Vector3(side * 0.85, y + 0.02, -0.42)
		if lose.has(sname + "a"):
			_t_stump(st, sh + Vector3(side * 0.25, 0, -0.1), Vector3(side * 0.8, 0.45, -0.4).normalized(), 0.3)
			continue
		var h2 := _hash(sd * 7 + int(side + 1.0))
		var el := Vector3(side * (1.75 + 0.2 * h2), 0.34, -1.0 - 0.3 * h2)
		var wr := Vector3(side * (1.95 + 0.3 * h2), 0.2, -1.95 + 0.2 * h2)
		_t_arm(st, sh, el, wr, side)
		_t_collar(st, sh.lerp(el, 0.3), el - sh, 0.44, 4)
		if lose.has(sname + "h"):
			_t_stump(st, wr, (wr - el).normalized(), 0.16)
			continue
		var fwd := (wr - el).normalized()
		_t_collar(st, wr, fwd, 0.21, 3)
		var hb := Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.BACK, PI)  # palm up
		_t_hand(st, Transform3D(hb, wr + Vector3(0, 0.12, 0)), -side, 0.55, false)
	_part = Vector2.ZERO
	return _scaled(_end(st), TANK_SCALE)


## A limb's ragged end where it was blown off: a short stub of the limb (r thick) out along dir, a
## jagged gory end and a splintered bone sticking out of it.
static func _t_stump(st: SurfaceTool, at: Vector3, dir: Vector3, r: float) -> void:
	var end := at + dir * r * 1.4
	_tube(st, [at, end], [r, r * 0.9], 4, [_T_RED2, _T_RED], 1.0, false)
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u).normalized()
	var ring := []
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		ring.append(end + (u * cos(a) + v * sin(a)) * r * 0.9)
	for k in 4:
		var jag := end + dir * r * (0.25 + 0.35 * float(k % 2)) + (u * cos(TAU * (k + 1) / 4.0) + v * sin(TAU * (k + 1) / 4.0)) * r * 0.3
		_tri_c(st, ring[k], ring[(k + 1) % 4], jag, dir, [_T_GORE2, _T_GORE2, _T_GORE])
	_spike(st, end - dir * r * 0.2, end + dir * r * 1.7 + u * r * 0.3, r * 0.6, _T_BONE)


## The mesh with every vertex scaled about the origin (the feet stay on the ground).
static func _scaled(m: ArrayMesh, s: float) -> ArrayMesh:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] *= s
	arr[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Warrior-class (2026-10-12 overhaul, after docs/art/beta/tank_warrior_concept.png; the game's
## "warrior", the Soldier-class's slot): 2.5 m, pale grey-lavender skin with bluish veins. Long thin
## legs bent forward at the knee, splayed long-toed feet; a thin hunched torso; two long arms
## reaching to the ground ahead, long fingers splayed on it; a long neck curving up and forward to
## a head that is nothing but a human lower face: thick lips peeled back in a grin of human teeth
## (BetaMeshes._t_mouth, small and cheap), a chin under it, no eyes. A little asymmetric (the right
## leg and arm longer). The plain swarm gait swings everything below KINDS leg (the shins, feet,
## forearms and hands). ~380 triangles.
const _W_PALE := Color(0.8, 0.76, 0.78)
const _W_PALE2 := Color(0.7, 0.66, 0.7)
const _W_SHADE := Color(0.55, 0.5, 0.56)
const _W_VEIN := Color(0.56, 0.5, 0.68)
const _W_JOINT := Color(0.68, 0.54, 0.56)
## The head's mouth: centre, scale.
const W_MOUTH := Vector3(0, 2.32, -0.99)
const W_MOUTH_K := 0.2
## The rig's pivots (the swarm shader's Soldier-class rig: w_neck, w_shoulder, w_elbow): the neck's
## base (y, z), a shoulder and an elbow (x mirrored). W_*: this long-armed body's; SOLDIER_*: the
## lore body's (beta_meshes_old.gd warrior(), soldier_old()). soldier_rig(): the ones drawn.
const W_NECK_BASE := Vector2(1.84, -0.14)
const W_SHOULDER := Vector3(0.3, 1.74, -0.12)
const W_ELBOW := Vector3(0.62, 1.22, -0.3)
const SOLDIER_NECK_BASE := Vector2(1.8, -0.05)
const SOLDIER_SHOULDER := Vector3(0.42, 1.7, -0.05)
const SOLDIER_ELBOW := Vector3(0.85, 1.2, -0.15)


## The Soldier-class's rig pivots as the swarm shader's uniforms, for the body being drawn (a
## rebuilt body plugs its own in here: the reach, strike and death animations are driven from them).
static func soldier_rig() -> Dictionary:
	if soldier_v2_on():
		return {"w_neck": SOLDIER2_NECK_BASE, "w_shoulder": SOLDIER2_SHOULDER, "w_elbow": SOLDIER2_ELBOW}
	if old_look() or soldier_old():
		return {"w_neck": SOLDIER_NECK_BASE, "w_shoulder": SOLDIER_SHOULDER, "w_elbow": SOLDIER_ELBOW}
	return {"w_neck": W_NECK_BASE, "w_shoulder": W_SHOULDER, "w_elbow": W_ELBOW}


static func warrior() -> ArrayMesh:
	if soldier_v2_on():
		return Vat.fetch("soldier")["mesh"]
	if old_look() or soldier_old():
		return _OLD.warrior()
	var st := _begin()
	var skin := [_W_PALE, _W_PALE2, _W_PALE, _W_VEIN]
	_surf = SURF_SKIN
	# Pelvis and legs. (_grp: the corpse variants' damage groups, W_*)
	_grp = W_LOWER
	_d_lobe(st, Vector3(0, 1.28, 0.32), Vector3(0.26, 0.2, 0.24), Basis(), 5, 401, [_W_PALE2, _W_PALE], 2, _W_SHADE, _W_SHADE)
	for side in [-1.0, 1.0]:
		var g: float = 1.0 + side * 0.04
		var hip := Vector3(side * 0.2, 1.25, 0.35)
		var knee := Vector3(side * 0.44, 0.84 * g, 0.1)
		var ankle := Vector3(side * 0.52, 0.13, 0.44)
		_tube(st, [hip, hip.lerp(knee, 0.45) + Vector3(side * 0.03, 0, 0), knee, ankle], [0.11, 0.115, 0.07, 0.045], 4, skin, 1.0, false)
		_d_lobe(st, knee + Vector3(0, 0.02, -0.03), Vector3(0.08, 0.08, 0.08), Basis(), 4, 410 + int(side), [_W_JOINT], 2, _W_SHADE, _W_SHADE)
		for k in 3:  # long splayed toes
			var a := deg_to_rad(-35.0 + k * 35.0)
			var dir := Vector3(side * sin(a) * 0.9, 0, -cos(a))
			_spike_open(st, ankle + Vector3(0, -0.06, 0), Vector3(ankle.x, 0.0, ankle.z) + dir * (0.32 + 0.06 * float(k == 1)), 0.07, _W_PALE2)
	# The thin hunched torso and the bony shoulders.
	_grp = W_TORSO
	_tube(st, [Vector3(0, 1.3, 0.3), Vector3(0, 1.55, 0.12), Vector3(0, 1.78, -0.12)], [0.17, 0.14, 0.2], 5, skin, 0.8, false)
	_d_lobe(st, Vector3(0, 1.76, -0.12), Vector3(0.33, 0.11, 0.16), Basis(), 5, 403, [_W_PALE, _W_PALE2], 2, _W_SHADE, _W_SHADE)
	# The long neck curving up and forward. (Rig parts, UV.x, the swarm shader's new-look reach and
	# strike: 1 the neck and head, 2 an upper arm, 3 a forearm and hand: W_NECK_BASE, W_SHOULDER, W_ELBOW.)
	_part = Vector2(1.0, 0.0)
	_grp = W_NECK
	_tube(st, [Vector3(0, 1.84, -0.14), Vector3(0, 2.1, -0.22), Vector3(0, 2.3, -0.42), Vector3(0, 2.36, -0.64)], [0.1, 0.07, 0.068, 0.085], 4, skin, 1.0, false)
	# The head: a human lower face and nothing else.
	_grp = W_HEAD
	_surf = SURF_HUMAN
	_d_lobe(st, Vector3(0, 2.37, -0.76), Vector3(0.19, 0.19, 0.18), Basis(Vector3.RIGHT, 0.2), 5, 405, [_W_PALE, _W_PALE2], 2, _W_SHADE, _W_SHADE)
	_mk = W_MOUTH_K
	_mlite = true
	_mchin = _W_PALE2
	_t_mouth(st, W_MOUTH, W_MOUTH_K, 0.0, false)
	_mk = 1.0
	_mlite = false
	_mchin = _T_FLESH[1]
	_surf = SURF_SKIN
	# Two long arms reaching down to the ground ahead, long fingers splayed on it.
	for side in [-1.0, 1.0]:
		var g: float = 1.0 + side * 0.05
		var sh := Vector3(side * W_SHOULDER.x, W_SHOULDER.y, W_SHOULDER.z)
		var el := Vector3(side * W_ELBOW.x, W_ELBOW.y, W_ELBOW.z)
		var wr := Vector3(side * 0.6, 0.36 / g, -0.72 * g)
		_grp = W_ARM_L if side < 0.0 else W_ARM_R
		_part = Vector2(2.0, 0.0)
		_tube(st, [sh, sh.lerp(el, 0.5) + Vector3(side * 0.02, 0, 0), el], [0.075, 0.07, 0.055], 4, skin, 1.0, false)
		_grp += 1  # (the forearm and hand)
		_part = Vector2(3.0, 0.0)
		_tube(st, [el, el.lerp(wr, 0.45), wr], [0.055, 0.06, 0.04], 4, skin, 1.0, false)
		for k in 4:
			var a: float = deg_to_rad(-40.0 + k * 26.0) * side
			var dir := Vector3(sin(a) * 0.8, 0, -cos(a))
			var k1 := wr + dir * 0.12 + Vector3(0, -0.12, 0)
			var tip := Vector3(wr.x, 0.02, wr.z) + dir * (0.34 if k != 0 else 0.22)
			_tube(st, [wr, k1, tip], [0.028, 0.024, 0.014], 3, [_W_PALE2, _W_PALE], 1.0, false)
	_grp = 0
	_part = Vector2.ZERO
	_surf = SURF_CHITIN
	return _end(st)


## The Grappler-class is built at 12 m and drawn this much bigger (15.6 m tall; its legs span
## about 19 m, 1.6x a TSF's width).
const GRAPPLER_SCALE := 1.3
## Its build geometry (builder units, before GRAPPLER_SCALE), shared with its corpses and kept in
## step with the swarm shader's rig (g_shoulder, g_wrist, g_waist, g_hip, g_abd: these x the scale).
const G_SHOULDER := Vector3(3.7, 6.6, -0.6)
const G_WRIST := Vector3(4.9, 5.4, -3.0)
const G_HIP_X := 3.2
const G_HIP_Y := 4.6
const G_HEAD_C := Vector3(0, 10.4, -1.1)  # the head's middle (its face looks down the -z of a 0.2 rad tilt)
const G_ABD_Z := 2.6  # where the abdomen leaves the body (it sways about here)
## The abdomen's spine (centre, half-width, half-height), body to tip; the ovipositor hangs off its end.
const G_ABD := [[Vector3(0, 5.6, 2.6), 3.4, 2.2], [Vector3(0, 5.6, 4.9), 3.7, 2.5], [Vector3(0, 5.2, 7.3), 3.3, 2.3],
	[Vector3(0, 4.6, 9.5), 2.6, 1.9], [Vector3(0, 3.9, 11.4), 1.9, 1.4], [Vector3(0, 3.2, 13.0), 1.2, 1.0]]
const G_OVI := [Vector3(0, 3.2, 13.0), Vector3(0, 2.5, 14.5), Vector3(0, 1.7, 15.6), Vector3(0, 1.0, 16.3)]


## Grappler-class (docs/art/concept/grappler-ref.png; 2026-10-09 the Developer's redesign): 15.6 m
## (built at 12, GRAPPLER_SCALE), wider than a TSF by half again. Pale flesh, a tall upright neck
## topped by a head that is almost a face and wrong: no eyes, only puckered folds where they'd be,
## deep creases over the brow, and a wide grimace of clenched square teeth, lips pulled back, the
## corners turned down. A broad ribbed torso bristling with dark spikes; two short thick arms
## ending in HUGE crude boulders of rock with long curved chitin scythes growing out of them; legs
## splayed wide; behind, a long segmented abdomen, banded with chitin, tapering and drooping to a
## wet pink ovipositor, slightly open. Smashes limbs. Parts for the swarm shader's rig (UV.x): 0
## the belly, 1 the upper body, 2 an arm, 3 its rock club and scythe (it flexes at the wrist), 4
## the abdomen (it sways), 5 the ovipositor (it sways and pulses), 10 + k leg k.
static func grappler() -> ArrayMesh:
	if old_look():
		return _OLD.grappler()
	if grappler_v2_on():
		return Vat.fetch("grappler")["mesh"]
	return grappler_v1()


## The 2026-10-09 procedural Grappler-class (before the Blender v2: no resources).
static func grappler_v1() -> ArrayMesh:
	var st := _begin()
	var skin := Color(0.86, 0.78, 0.62)
	var skin2 := Color(0.72, 0.63, 0.5)
	var rib := Color(0.55, 0.46, 0.38)
	var spike := Color(0.12, 0.13, 0.14)
	var crease := Color(0.38, 0.3, 0.24)
	var fold := Color(0.93, 0.86, 0.74)
	var lip := Color(0.62, 0.32, 0.3)
	var gum := Color(0.3, 0.06, 0.07)
	var tooth := Color(0.95, 0.92, 0.8)
	var band := Color(0.46, 0.37, 0.3)
	var flesh := Color(0.8, 0.62, 0.55)
	var pink := Color(0.86, 0.5, 0.52)
	var wet := Color(0.98, 0.78, 0.8)
	var scythe := Color(0.16, 0.14, 0.13)
	# Broad ribbed torso (the belly under it is the lower body; the rest rocks over the hips).
	_part = Vector2.ZERO
	_surf = SURF_SKIN
	_grp = G_BELLY
	_d_lobe(st, Vector3(0, 4.7, 0.6), Vector3(3.0, 0.75, 2.2), Basis(), 6, 501, [skin2, skin2.darkened(0.08)], 2, crease, crease)
	_part = Vector2(1.0, 0.0)
	_grp = G_CHEST
	_surf = SURF_HUMAN
	# (soft human-like skin in sagging creases, heavier on its left: grown, not machined)
	_d_lobe(st, Vector3(0.15, 5.9, 0.6), Vector3(4.2, 1.7, 2.7), Basis(), 8, 503, [skin, fold, skin, skin2], 3, crease, skin2)
	_d_lobe(st, Vector3(-2.3, 6.4, 1.3), Vector3(1.6, 1.3, 1.5), Basis(), 5, 505, [skin, fold], 2, crease, skin2)
	_grp = G_BACK
	_surf = SURF_SKIN
	_d_lobe(st, Vector3(0, 7.6, 0.8), Vector3(3.3, 1.0, 2.1), Basis(Vector3.UP, 0.1), 6, 507, [skin, skin2], 3, crease, skin2)
	# an old scar puckered across the chest, healed pale
	_grp = G_CHEST
	_surf = SURF_HUMAN
	for k in 3:
		var sx := -1.6 + k * 1.1
		_plate(st, Vector3(sx, 6.5 - k * 0.35, -2.05 - 0.02 * k), 1.2, 0.16, -0.3, fold.lightened(0.05))
	_grp = G_RIBS
	_surf = SURF_RIDGE
	for k in 3:
		_cube(st, Vector3(0, 5.0 + k * 0.85, -1.95), Vector3(6.4 - k * 0.6, 0.3, 0.12), rib)
	_surf = SURF_SKIN
	# Tall neck, craned forward, and the head: a lumpy mass of pale flesh that's almost a face and
	# wrong, tipped down at you. (Built in its own frame hx: face toward -z.)
	_grp = G_HEAD
	_tube(st, [Vector3(0, 7.6, 0.25), Vector3(0, 8.6, -0.2), Vector3(0, 9.5, -0.7)], [0.95, 0.8, 0.85], 6, [skin2, skin, crease.lerp(skin2, 0.5)], 1.0, false)
	var hx := Transform3D(Basis(Vector3.RIGHT, -0.2), G_HEAD_C)
	var hb := hx.basis
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, 0.35, 0)), Vector3(2.5, 2.0, 2.1), skin)  # the cranium
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -0.95, -0.05)), Vector3(2.2, 1.3, 1.9), skin2)  # the jaw
	_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0.1, 1.45, 0.2)), Vector3(1.9, 0.7, 1.7), skin)  # lumps on top,
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0.95, 1.05, 0.1)), Vector3(0.9, 0.9, 1.0), skin2)  # lopsided
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, 0.72, -1.02)), Vector3(2.6, 0.42, 0.45), fold)  # the brow, overhanging
	# The grimace: clenched square teeth (two ivory rows, their gaps not lined up), the lips pulled
	# back off them and the corners dragged down.
	var fz := -1.07
	_plate(st, hx * Vector3(0, -0.8, fz), 2.0, 0.95, 0.0, gum, hb)
	_surf = SURF_TOOTH
	_plate(st, hx * Vector3(0, -0.58, fz - 0.02), 1.8, 0.42, 0.0, tooth, hb)
	_plate(st, hx * Vector3(0, -1.02, fz - 0.02), 1.6, 0.4, 0.0, tooth, hb)
	_surf = SURF_SKIN
	for gx in [-0.6, -0.2, 0.25, 0.62]:
		_plate(st, hx * Vector3(gx, -0.58, fz - 0.04), 0.07, 0.42, 0.0, gum, hb)
	for gx in [-0.45, -0.02, 0.4]:
		_plate(st, hx * Vector3(gx, -1.02, fz - 0.04), 0.07, 0.4, 0.0, gum, hb)
	_surf = SURF_LIP
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -0.26, fz - 0.03)), Vector3(2.1, 0.22, 0.18), lip)
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -1.33, fz - 0.03)), Vector3(1.1, 0.22, 0.18), lip)
	for side in [-1.0, 1.0]:
		# (the lower lip's ends sag, and the corners are dragged down past them: the frown)
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, side * 0.32), Vector3(side * 0.72, -1.41, fz - 0.03)), Vector3(0.5, 0.2, 0.17), lip)
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, side * 1.05), Vector3(side * 1.08, -1.2, fz - 0.01)), Vector3(0.75, 0.17, 0.15), lip)
	_surf = SURF_HUMAN
	# No eyes: puckered pits where they'd be (a dark crease, a sagging fold over it and another
	# under, a sunken hole), a crease down between them and deep fold bands across the brow.
	for side in [-1.0, 1.0]:
		_plate(st, hx * Vector3(side * 0.6, 0.2, fz), 0.6, 0.16, -side * 0.1, crease, hb)
		_plate(st, hx * Vector3(side * 0.62, 0.36, fz - 0.02), 0.82, 0.15, -side * 0.28, fold, hb)
		_plate(st, hx * Vector3(side * 0.58, 0.04, fz - 0.02), 0.62, 0.12, side * 0.16, fold, hb)
		_plate(st, hx * Vector3(side * 0.66, 0.2, fz - 0.03), 0.16, 0.16, 0.0, Color(0.16, 0.08, 0.07), hb)
	_plate(st, hx * Vector3(0, 0.3, fz - 0.01), 0.12, 0.5, 0.0, crease, hb)
	for k in 3:
		var y := 1.0 + k * 0.24
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, 0.04 * (k - 1)), Vector3(0, y, fz + 0.02)), Vector3(2.2 - k * 0.35, 0.12, 0.12), fold)
		_plate(st, hx * Vector3(0, y + 0.12, fz + 0.03), 2.0 - k * 0.35, 0.07, 0.0, crease, hb)
	# Dark spikes jutting from the shoulders and back.
	var spikes := [[Vector3(4.1, 8.2, 0.0), Vector3(0, 0, -50)], [Vector3(-4.1, 8.2, 0.0), Vector3(0, 0, 50)],
		[Vector3(4.6, 7.0, 2.4), Vector3(30, 0, -70)], [Vector3(-4.6, 7.0, 2.4), Vector3(30, 0, 70)],
		[Vector3(2.2, 8.8, 2.4), Vector3(40, 0, -25)], [Vector3(-2.2, 8.8, 2.4), Vector3(40, 0, 25)]]
	_grp = G_SPIKES
	_surf = SURF_CHITIN
	for i in spikes.size():
		var sp: Array = spikes[i]
		var b := Basis.from_euler(Vector3(deg_to_rad(sp[1].x), deg_to_rad(sp[1].y), deg_to_rad(sp[1].z)))
		var ln := 1.1 if i == 2 else 2.6  # (one snapped off short)
		_spike(st, sp[0] - b.y * 0.6, sp[0] + b.y * (ln - 0.6), 0.55, spike)
	# The abdomen: long, segmented, banded with chitin (flesh and dark band in turn), tapering and
	# drooping behind it...
	_part = Vector2(4.0, 0.0)
	_grp = G_ABDOMEN
	_surf = SURF_SKIN
	var apts: Array = []
	var arad: Array = []
	for e in G_ABD:
		apts.append(e[0])
		arad.append(float(e[1]) * 0.95)
	_tube(st, apts, arad, 8, [flesh, skin2, flesh, crease.lerp(flesh, 0.5)], 0.68, false)
	for i in G_ABD.size() - 1:
		var b: Array = G_ABD[i + 1]
		var d: Vector3 = (b[0] as Vector3) - (G_ABD[i][0] as Vector3)
		var xf := Transform3D(Basis.looking_at(d, Vector3.UP), Vector3.ZERO)
		_surf = SURF_CHITIN
		_cube_xf(st, Transform3D(xf.basis, (b[0] as Vector3) - d.normalized() * 0.15), Vector3(float(b[1]) * 2.1, float(b[2]) * 2.1, 0.6), band)
		_surf = SURF_SKIN
	# ...to the ovipositor: a wet pink tube curling down, its tip slightly open (lips peeled back
	# round a dark red slit, a glistening bead at it).
	_part = Vector2(5.0, 0.0)
	_grp = G_OVI_GRP
	for i in G_OVI.size() - 1:
		_limb(st, G_OVI[i], G_OVI[i + 1], 1.1 - i * 0.2, pink if i % 2 == 0 else flesh)
	var tip: Vector3 = G_OVI[G_OVI.size() - 1]
	var ax: Vector3 = (tip - (G_OVI[G_OVI.size() - 2] as Vector3)).normalized()
	for k in 3:
		var u := Basis(ax, TAU * k / 3.0) * Vector3(1, 0, 0).slide(ax).normalized()
		_spike(st, tip + u * 0.2, tip + ax * 0.9 + u * 0.75, 0.5, pink.lightened(0.1))
	_cube_xf(st, Transform3D(Basis.looking_at(ax, Vector3.UP), tip + ax * 0.3), Vector3(0.35, 0.35, 0.5), Color(0.45, 0.05, 0.1))
	_cube(st, tip + ax * 0.55 + Vector3(0, -0.15, 0), Vector3(0.22, 0.22, 0.22), wet)
	for side in [-1.0, 1.0]:
		# Short thick arm down and forward to the wrist...
		_part = Vector2(2.0, 0.0)
		_grp = G_ARM_L if side < 0.0 else G_ARM_R
		var sh := Vector3(side * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z)
		var wr := Vector3(side * G_WRIST.x, G_WRIST.y, G_WRIST.z)
		_surf = SURF_SKIN
		var g: float = 1.0 + side * 0.06
		_tube(st, [sh, sh.lerp(wr, 0.5) + Vector3(side * 0.15, 0.2, 0), wr], [0.95 * g, 1.0 * g, 0.85], 6, [skin2, skin, crease.lerp(skin2, 0.4)], 1.0, false)
		_surf = SURF_ROCK
		# ...a HUGE boulder of a club on it (a lumpy faceted mass, widest just past the wrist,
		# tapering forward and a little inward to a blunt wedge), and growing out of its end a
		# long curved chitin scythe, hooking down and in, with a shorter talon off its outside.
		_part = Vector2(3.0, 0.0)
		_grp += 1  # (its club)
		var o: float = side * 0.5
		_rock(st, [Vector3(side * 4.4 + o, 5.4, -2.6), Vector3(side * 4.9 + o, 5.2, -4.1), Vector3(side * 4.6 + o, 5.4, -6.0),
			Vector3(side * 3.9 + o, 5.7, -7.7), Vector3(side * 3.2 + o, 5.9, -8.9)], [1.3, 2.5, 2.3, 1.6, 0.8], 6, 11 + int(side))
		for k in 3:  # crude shards of rock jutting off it
			var sb := Vector3(side * (4.7 + 0.9 * k * 0.5) + o, 6.7 - k * 0.9, -4.0 - k * 1.5)
			_spike(st, sb, sb + Vector3(side * 2.3, 1.2 - k * 0.6, -0.5), 1.1, _ROCK_EDGE.darkened(0.15 * k))
		_surf = SURF_RIDGE
		var c0 := Vector3(side * 3.2 + o, 5.9, -8.6)
		var c1 := Vector3(side * 3.0 + o, 5.4, -10.8)
		var c2 := Vector3(side * 2.5 + o, 4.1, -12.5)
		_limb(st, c0, c1, 0.95, scythe)
		_limb(st, c1, c2, 0.75, scythe.lightened(0.08))
		_spike(st, c2, Vector3(side * 1.9 + o, 2.0, -13.2), 0.6, Color(0.3, 0.27, 0.24))
		var t0 := Vector3(side * 5.6 + o, 5.0, -5.6)
		_spike(st, t0, Vector3(side * 6.2 + o, 3.4, -8.6), 0.6, scythe)
		# Grown out of the rock where a fist's would be: a row of four human knuckles, pale wrinkled
		# skin over them, each with a fingernail (wrong, and worse up close).
		_surf = SURF_HUMAN
		for k in 4:
			var kc := Vector3(side * (3.5 + k * 0.75) + o, 7.5 - absf(k - 1.5) * 0.3, -6.9 + absf(k - 1.5) * 0.35)
			_d_lobe(st, kc, Vector3(0.62, 0.55, 0.7), Basis(), 5, 520 + k + int(side * 10.0), [skin, fold], 2, crease, crease)
			var nb := Basis(Vector3.RIGHT, -0.7)
			_surf = SURF_PLAIN
			_plate(st, kc + Vector3(0, 0.3, -0.62), 0.5, 0.58, 0.0, Color(0.84, 0.74, 0.62), nb)
			_surf = SURF_HUMAN
		_surf = SURF_RIDGE
		# Legs: thigh out from the belly, splayed wide, shin down to a dark foot.
		for k in 3:
			_part = Vector2(10.0 + k, 0.0)
			_grp = (G_LEG_L if side < 0.0 else G_LEG_R) + k
			var z := -1.1 + k * 2.0
			var hip := Vector3(side * G_HIP_X, G_HIP_Y, z)
			var knee := Vector3(side * 5.8, 5.3, z * 1.15)  # (arched high, like a spider's)
			var foot := Vector3(side * 6.6, 0.7, z * 1.25)
			_surf = SURF_SKIN
			_tube(st, [hip, hip.lerp(knee, 0.5) + Vector3(0, 0.25, 0), knee], [0.55, 0.62, 0.45], 5, [skin2, skin, crease.lerp(skin2, 0.5)], 1.0, false)
			_tube(st, [knee, knee.lerp(foot, 0.5), foot], [0.45, 0.42, 0.36], 5, [skin, skin2], 1.0, false)
			_d_lobe(st, knee, Vector3(0.55, 0.5, 0.55), Basis(), 4, 540 + k + int(side * 10.0), [skin, fold], 2, crease, crease)
			_surf = SURF_CHITIN
			_cube(st, Vector3(foot.x, 0.55, foot.z), Vector3(1.2, 1.1, 1.3), spike)
	_part = Vector2.ZERO
	_grp = 0
	_surf = SURF_CHITIN
	return _scaled(_end(st), GRAPPLER_SCALE)


## A flat face detail: one quad at c facing -z (w x h, rolled by `roll` about z). Two triangles
## where a box would be twelve: the Grappler's grimace, its creases and folds.
static func _plate(st: SurfaceTool, c: Vector3, w: float, h: float, roll: float, col: Color, frame := Basis()) -> void:
	var b := frame * Basis(Vector3.BACK, roll)
	var u := b * Vector3(w * 0.5, 0, 0)
	var v := b * Vector3(0, h * 0.5, 0)
	var f := frame * Vector3.FORWARD
	_tri(st, c - u - v, c + u - v, c + u + v, f, col)
	_tri(st, c - u - v, c + u + v, c - u + v, f, col)


## Rock: dark grey-brown, lighter on the ridges between facets, a few dark cracks.
const _ROCK := Color(0.34, 0.29, 0.24)
const _ROCK_DARK := Color(0.19, 0.16, 0.13)
const _ROCK_EDGE := Color(0.66, 0.6, 0.52)
const _ROCK_CRACK := Color(0.08, 0.06, 0.05)


## A crude boulder along `pts`: rings of `sides` corners at radii `radii`, each corner pushed in
## or out at random (sd) so the faces come out irregular and faceted; corners pushed out are
## lit pale (the facet edges catch the light), and a few faces are cracks. Both ends capped, the
## last one blunt.
static func _rock(st: SurfaceTool, pts: Array, radii: Array, sides: int, sd: int) -> void:
	var rings := []
	var bumps := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var ref := Vector3.UP if absf(tng.y) < 0.9 else Vector3.BACK
		var u := tng.cross(ref).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		var bump := []
		for k in sides:
			var h := _hash(sd * 131 + i * 17 + k)
			var a := TAU * (k + 0.3 * h) / sides
			var r := float(radii[i]) * (0.7 + 0.55 * h)
			ring.append((pts[i] as Vector3) + (u * cos(a) + v * sin(a)) * r + tng * (_hash(sd * 7 + i * 29 + k * 3) - 0.5) * 0.5)
			bump.append(h)
		rings.append(ring)
		bumps.append(bump)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in sides:
			var k2 := (k + 1) % sides
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var bq := [bumps[i][k], bumps[i][k2], bumps[i + 1][k2], bumps[i + 1][k]]
			var cols := []
			var crack := _hash(sd * 53 + i * 11 + k) < 0.12
			for j in 4:
				cols.append(_ROCK_CRACK if crack else (_ROCK_EDGE if float(bq[j]) > 0.62 else (_ROCK if float(bq[j]) > 0.3 else _ROCK_DARK)))
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			_tri_c(st, q[0], q[1], q[2], o, [cols[0], cols[1], cols[2]])
			_tri_c(st, q[0], q[2], q[3], o, [cols[0], cols[2], cols[3]])
	for e in [0, pts.size() - 1]:
		var back: Vector3 = pts[1 if e == 0 else e - 1]
		var tip: Vector3 = (pts[e] as Vector3) + ((pts[e] as Vector3) - back).normalized() * float(radii[e]) * 0.5
		for k in sides:
			var a: Vector3 = rings[e][k]
			var b: Vector3 = rings[e][(k + 1) % sides]
			_tri_c(st, a, b, tip, tip - (pts[e] as Vector3), [_ROCK_EDGE if float(bumps[e][k]) > 0.6 else _ROCK, _ROCK, _ROCK_DARK])


## The far stand-in: body and neck, the two rock clubs and their scythes held out in front, the
## legs splayed wide, the abdomen trailing behind.
static func grappler_far() -> ArrayMesh:
	if old_look():
		return _OLD.grappler_far()
	if grappler_v2_on():
		return _grappler_v2_far()
	var st := _begin()
	var skin := Color(0.6, 0.55, 0.5)
	_cube(st, Vector3(0, 5.6, 0.6), Vector3(8.0, 5.0, 5.0), skin)
	_cube(st, Vector3(0, 10.4, -0.55), Vector3(2.5, 4.0, 2.1), skin)
	_cube(st, Vector3(0, 4.9, 7.0), Vector3(6.0, 4.2, 8.8), Color(0.62, 0.5, 0.44))
	_cube(st, Vector3(0, 2.8, 13.6), Vector3(2.0, 2.4, 5.0), Color(0.7, 0.45, 0.45))
	for side in [-1.0, 1.0]:
		_cube(st, Vector3(side * 4.9, 5.5, -5.6), Vector3(3.6, 3.6, 6.0), _ROCK)
		_cube(st, Vector3(side * 3.3, 5.4, -11.3), Vector3(1.0, 1.4, 5.4), Color(0.16, 0.14, 0.13))
		_cube(st, Vector3(side * 4.9, 2.4, 0.9), Vector3(3.6, 4.8, 5.2), skin)
	return _scaled(_end(st), GRAPPLER_SCALE)


## The Grappler-class v2 (2026-10-12, rebuilt from scratch after the Developer's authority art
## docs/art/beta/refs/grappler_ref_dev.png, "match GPT's art closely"): modelled, rigged and
## animated in Blender (tools/blender/grappler_v2.py; the .blend in
## docs/art/beta/blender/grappler_v2.blend), baked to a VAT pack and imported (tools/vat_import.gd,
## LODs on the same vertices: 700 / 200 triangles) as assets/beta/vat/grappler_*.res. A hunched,
## crab-like body of raw pink-red flayed muscle under bulging cream bone plates, cream horn spikes
## with black tips, black rock spikes down the back's sides; the face on the front of the body: an
## overhanging cream brow shell in two swept wings over a muscle beak, under it layered maws of
## teeth and black-tipped mandible fangs; two HUGE black cracked rock clubs held forward (they
## break off: Swarm GRAPPLER CLAWS); four splayed pillar legs on black hooves; the tall fleshy
## stalk rising from the REAR to a pale brain-like bulb with a horizontal mouth of yellow human
## teeth; the pale tusk of an ovipositor hanging BELOW MID-TORSO (the Developer's two changes to
## the art). In the game's metres (no GRAPPLER_SCALE): the bulb's top ~17 m, the body's top ~10.5 m,
## the body ~16 m long (lengthened 29 % for the Developer: the front legs stand behind the clubs),
## the clubs out to ~10.7 m either side and ~11.4 m ahead. Its parts (UV.x): 0 the lower body, 1 the
## upper body and face, 2 an arm, 3 its club, 4 the stalk and bulb, 5 the ovipositor, 10 / 11 the
## front / rear leg each side. Its motion: the baked cycles (idle, walk, charge, pin, swipe_r,
## swipe_l, slam, death; swarm.gdshader's Grappler v2 block, grappler_vat), chosen per instance
## from its state; --grappler-vat=off: the shader's procedural rig (grappler_rig) on the same mesh,
## its pivots refitted (G2_*).
## 2026-10-15 the v3 REPLACES it under the same resources (the Developer: "place it in game, replace
## the existing model"): the Developer's Meshy 'Crustacean Nightmare' (models-inbox/grappler) cut
## down in Blender to ~8k triangles (tools/blender/grappler_v3.py; docs/art/beta/blender/
## grappler_v3.blend), its own surface baked into a 1024 texture (assets/beta/vat/grappler_albedo.res:
## the veins, the head's ribbing, the wrinkles; tank_tex + CUSTOM0 uv, g_tex in the shader), on the v2
## skeleton and cycles with the joints moved to where this body has them: a hunched pale body of
## cream bone-and-muscle masses, black horn cones and black-tipped pale rods off the shoulders, a thick
## ribbed neck rising from the rear-middle to a bald pale head with a grin of yellow human teeth, two
## long black chitin pincers on short dark arms, four pillar legs on black hooves, a pale tusk under
## the belly. 16.7 m to the crown, ~20 m across, ~20 m long. Same parts, groups and cycles as the v2;
## the G2_* below are fitted to the v4 (2026-11-14: the Developer's new Meshy body with v3's long-blade claws,
## tools/blender/grappler_v4.py); the far block, corpse wounds and shadow to the v3. (The v2: in git,
## tools/blender/grappler_v2.py rebuilds it.)
const G2_SHOULDER := Vector3(3.6, 7.9, -2.0)  # (v5 2026-11-14: the shoulder's lump the claw sits on; v4 (0.7, 6.75, -4.1) the cables' roots, v3 (3.6, 6.9, -2.2))
const G2_WRIST := Vector3(6.8, 8.1, -4.1)  # (v5: the claw's root on the shoulder; v4 (5.1, 7.0, -3.8), v3 (6.3, 6.4, -1.5))
const G2_WAIST := Vector2(7.4, -1.0)  # (y, z: the upper body rocks about it)
const G2_HIP := Vector2(4.5, 7.5)  # (x, y)
const G2_HIP_Z := Vector2(2.25, 6.95)  # (the front and rear hips' z)
const G2_STALK := Vector3(9.8, 4.6, 6.9)  # (its root's y, z; its length to the crown)
const G2_OVI := Vector2(4.0, -1.0)  # (the ovipositor's root: y, z)
const G3_MOUTH := Vector4(0.1, 13.73, -0.1, 1.6)  # (the grin on the head's front: blood round it)
const G3_NECK := Vector3(0.0, 12.6, 2.4)  # (where the head's blown off the neck: a corpse)
## Its corpse damage groups (tools/blender/grappler_v2.py GV_*).
const GV_BODY := 1
const GV_PLATES := 2
const GV_FACE := 3
const GV_SPIKES := 4
const GV_STALK := 5
const GV_BULB := 6
const GV_OVI := 7
const GV_ARM_L := 8  # (-x: the game's "L" claw, Swarm.CLAW_BIT_L; GV_ARM_R +x)
const GV_ARM_R := 9
const GV_LEG := 10  # + (0 front, 1 rear) + (0 -x, 2 +x)
const GV_CLUB_L := 20
const GV_CLUB_R := 21
static var _g2_on := 0  # (0: not yet worked out, 1 on, 2 off: as _old)


## The v2 is in (its resources imported) and not --beta-look=old.
static func grappler_v2_on() -> bool:
	if _g2_on == 0:
		_g2_on = 1 if not old_look() and not Vat.fetch("grappler").is_empty() else 2
	return _g2_on == 1


## Its baked cycles play (--grappler-vat=off: the procedural rig on the v2 mesh instead).
static func grappler_vat_on() -> bool:
	return grappler_v2_on() and not OS.get_cmdline_user_args().has("--grappler-vat=off")


## The v2's VAT ({} when it isn't playing).
static func grappler_vat() -> Dictionary:
	return Vat.fetch("grappler") if grappler_vat_on() else {}


## Everything a swarm-shader material drawing the Grappler-class needs for the v2 mesh (Swarm's own,
## a swing's copy of it, the previews): the refitted rig's pivots, the mouth, and the VAT (its
## cycle slots and timings, the arms' stump anchors). Nothing for the old look.
static func grappler_setup(m: ShaderMaterial) -> void:
	if not grappler_v2_on():
		return
	m.set_shader_parameter("g_v2", 1.0)
	var tex = load("res://assets/beta/vat/grappler_albedo.res") if ResourceLoader.exists("res://assets/beta/vat/grappler_albedo.res") else null
	if tex:
		m.set_shader_parameter("g_tex", 1.0)
		m.set_shader_parameter("tex_fade", Vector2(150.0, 190.0))  # (the Developer 2026-10-16: the texture popped in close up - kept through LOD 1; LODs 2-3 smear it)
		m.set_shader_parameter("g_look_k", Vector2(0.0, 0.5))  # (the Developer 2026-10-16: the head moved too much - upright, turning a little)
		m.set_shader_parameter("tank_tex", tex)
	m.set_shader_parameter("g_shoulder", G2_SHOULDER)
	m.set_shader_parameter("g_wrist", Vector2(G2_WRIST.y, G2_WRIST.z))
	m.set_shader_parameter("g_waist", G2_WAIST)
	m.set_shader_parameter("g_hip", G2_HIP)
	m.set_shader_parameter("g_stalk", G2_STALK)
	m.set_shader_parameter("g_ovi", G2_OVI)
	m.set_shader_parameter("g_abd", Vector2(G2_STALK.y, 6.0))  # (g_knocked's thrash: the stalk)
	m.set_shader_parameter("mouth_at", G3_MOUTH)
	var vat := grappler_vat()
	if vat.is_empty():
		return
	Vat.apply(m, vat)
	m.set_shader_parameter("g_vat", 1.0)
	m.set_shader_parameter("g_vat_cyc", Vector4(Vat.cycle(vat, "idle"), Vat.cycle(vat, "walk"), Vat.cycle(vat, "charge"), Vat.cycle(vat, "pin")))
	m.set_shader_parameter("g_vat_cyc2", Vector4(Vat.cycle(vat, "swipe_r"), Vat.cycle(vat, "swipe_l"), Vat.cycle(vat, "slam"), Vat.cycle(vat, "death")))
	var ln: Dictionary = vat["info"].get("len", {})
	m.set_shader_parameter("g_vat_t", Vector4(float(ln.get("idle", 3.2)), float(ln.get("walk", 1.1)), float(ln.get("charge", 0.78)), float(ln.get("pin", 3.0))))
	var an: Array = vat["info"].get("anchors", [0, 0])
	m.set_shader_parameter("g_anchor", Vector2(float(an[0]), float(an[1])))
	# (2026-10-17: the claw shield, planted and advancing; the dash: tools/blender/grappler_v3.py)
	m.set_shader_parameter("g_vat_cyc3", Vector4(Vat.cycle(vat, "guard"), Vat.cycle(vat, "guard_walk"), Vat.cycle(vat, "dash"), -1.0))
	m.set_shader_parameter("g_vat_t2", Vector4(float(ln.get("guard", 1.6)), float(ln.get("guard_walk", 1.1)), float(ln.get("dash", 0.5)), 1.0))
	# (its death: the generic VAT death on the live mesh and its corpse, as the Destroyer's)
	m.set_shader_parameter("d_vat_cyc2", Vector4(0.0, 0.0, Vat.cycle(vat, "death"), 0.0))
	m.set_shader_parameter("d_vat_t", Vector4(0.7, float(vat["info"].get("death_t", 2.5)), 3.2, 1.0))
	# (2026-11-16: its deaths by corpse variant, G_DEATHS: 0, 1, 3, 4; 2 is d_vat_cyc2.z, v3's own)
	m.set_shader_parameter("g_dcyc", Vector4(g_death_cycle(vat, 0), g_death_cycle(vat, 1), g_death_cycle(vat, 3), g_death_cycle(vat, 4)))


## The far stand-in: the v3 itself cut to 200 flat-shaded triangles in Blender (a voxel blob of it
## decimated, each triangle its own colour: tools/blender/grappler_v3.py far_pack;
## assets/beta/vat/grappler_far_mesh.res), its silhouette and black / cream at a glance; failing
## that, boxes: the hunched pale body, its shoulder masses and black cones, the long pincers held
## forward and in, the four pillar legs on their hooves, the neck and head.
const G3_FAR := "res://assets/beta/vat/grappler_far_mesh.res"


static func _grappler_v2_far() -> ArrayMesh:
	if ResourceLoader.exists(G3_FAR):
		return load(G3_FAR)
	var st := _begin()
	var cream := Color(0.84, 0.78, 0.72)
	var bone := Color(0.9, 0.85, 0.78)
	var chitin := Color(0.13, 0.16, 0.18)
	_cube(st, Vector3(0, 7.2, 2.4), Vector3(11.0, 4.6, 10.0), cream)
	_cube(st, Vector3(0, 8.6, -1.6), Vector3(13.0, 3.2, 4.4), bone)
	_cube_xf(st, Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 11.4, 5.6)), Vector3(2.6, 4.4, 2.6), cream)
	_cube(st, Vector3(0.2, 14.9, 3.4), Vector3(3.0, 3.6, 3.2), bone)
	for side in [-1.0, 1.0]:
		_cube_xf(st, Transform3D(Basis(Vector3.UP, side * 0.6), Vector3(side * 6.2, 4.6, -4.6)), Vector3(2.6, 3.0, 9.6), chitin)
		_cube_xf(st, Transform3D(Basis(Vector3.BACK, side * 0.4), Vector3(side * 6.6, 10.4, 0.8)), Vector3(1.6, 3.0, 1.6), chitin)
		for e in [[-0.6, -1.5], [7.3, 8.9]]:
			_cube(st, Vector3(side * 6.4, 3.6, (float(e[0]) + float(e[1])) * 0.5), Vector3(2.0, 5.6, 2.2), cream)
			_cube(st, Vector3(side * 6.7, 0.8, float(e[1])), Vector3(2.0, 1.6, 2.0), Color(0.07, 0.08, 0.09))
	return _end(st)


## The Grappler v5's deaths (the Developer 2026-11-16: "a variety of different death animations ... they all look a bit
## samey dying right now"; tools/blender/grappler_v5.py DEATHS), one per corpse variant: the corpse is built from that death's
## last frame and the live mesh plays it (swarm.gdshader g_death_cyc, from the instance's pose = its variant: Swarm._corpse),
## so it lies as it fell. 0 (riddled) topples over leaning onto its side, 1 (split open) just slumps down dead, 2 (blown apart)
## v3's crash and thrash, 3 (head blown off) nose-dives, 4 (the sword's) sits back and sags, the head lolling back.
const G_DEATHS := ["death_lean", "death_slump", "death", "death_fwd", "death_loll"]
static var _dead_cyc := "death"  # (_destroyer_dead_vat's pose: the cycle whose last frame the corpse lies in)


## The VAT cycle a Grappler with corpse variant v dies in (v3's "death" in a pack without the variant's).
static func g_death_cycle(vat: Dictionary, v: int) -> int:
	var i := Vat.cycle(vat, G_DEATHS[clampi(v, 0, G_DEATHS.size() - 1)])
	return i if i >= 0 else Vat.cycle(vat, "death")


## Grappler-class v2 dead (from the VAT death's last frame, _destroyer_dead_vat): 0 riddled (the
## +x claw arm shot off, holes through the back plates); 1 split open under (the +x legs gone,
## the ovipositor torn off, ribs out of the belly); 2 blown apart (both claw arms, a front and a
## rear leg, the ovipositor gone); 3 the -x claw arm gone and the bulb blown off the stalk.
## (Swarm._corpse_variant: claws shot off pick 0 / 3 / 2, never mirrored.)
static func _grappler_dead_v2(vat: Dictionary, v: int) -> ArrayMesh:
	var gone := {}
	match v:
		0:
			gone = {GV_ARM_R: 1, GV_CLUB_R: 1}
		1:
			gone = {GV_LEG + 2: 1, GV_LEG + 3: 1, GV_OVI: 1}
		2:
			gone = {GV_ARM_L: 1, GV_CLUB_L: 1, GV_ARM_R: 1, GV_CLUB_R: 1, GV_LEG: 1, GV_LEG + 3: 1, GV_OVI: 1}
		3:
			gone = {GV_ARM_L: 1, GV_CLUB_L: 1, GV_BULB: 1}
	var gs: Array = _g_gouges(vat) if v == 4 else []
	var drop := func(g: int, c: Vector3) -> bool:
		return gone.has(g) or (v == 4 and _gouge_cut(gs, g, c))
	var shell := func(st: SurfaceTool) -> void:
		_grp = GV_BODY
		if v == 1:
			_floor(st, Vector3(0, 4.4, 1.6), 4.0, 7.5, _TISSUE2)  # (the belly's cavity)
	var wounds := func(st: SurfaceTool) -> void:
		for side in [-1.0, 1.0]:
			if gone.has(GV_ARM_R if side > 0.0 else GV_ARM_L):
				var sh := Vector3(side * G2_SHOULDER.x, G2_SHOULDER.y, G2_SHOULDER.z)
				_stump(st, _at(sh, GV_BODY), _dir(sh, Vector3(side, -0.2, -0.6), GV_BODY), 1.1, 2.4 if side > 0.0 else 1.6)
		for k in 4:
			if gone.has(GV_LEG + k):
				var side := 1.0 if k >= 2 else -1.0
				var hip := Vector3(side * G2_HIP.x, G2_HIP.y, G2_HIP_Z.x if k % 2 == 0 else G2_HIP_Z.y)
				_stump(st, _at(hip, GV_BODY), _dir(hip, Vector3(side, -0.5, 0), GV_BODY), 1.0, 1.8 if k != 1 else 0.0)
		if gone.has(GV_OVI):
			var ov := Vector3(0, G2_OVI.x, G2_OVI.y)
			_stump(st, _at(ov, GV_BODY), _dir(ov, Vector3(0, -1, -0.3), GV_BODY), 0.7, 0.6)
		if gone.has(GV_BULB):
			var nk := G3_NECK
			_stump(st, _at(nk, GV_STALK), _dir(nk, Vector3(0, 1, -0.4), GV_STALK), 0.75, 0.9)
		match v:
			0:
				_holes(st, Vector3(2.0, 9.6, 2.0), Vector3(3.0, 0.6, 4.0), GV_PLATES, 0.7, 6, 71)
			1:
				var a := _at(Vector3(0, 4.6, -3.0), GV_BODY)
				var b := _at(Vector3(0, 4.6, 4.8), GV_BODY)
				_bar(st, a + Vector3(0, 0.4, 0), b + Vector3(0, 0.4, 0), 0.7, _BONE)
				_ribs(st, a.lerp(b, 0.05), a.lerp(b, 0.95), Vector3.RIGHT, 1.8, 2.0, 4, 0.4, _CHITIN_RIB, 19)
			4:
				# The sword's: carved open, deep gouges down its front and across its back (_g_gouges).
				for e in gs:
					_gouge(st, vat, e)
			2:
				_holes(st, Vector3(0, 9.4, 1.6), Vector3(3.6, 0.8, 4.4), GV_PLATES, 0.9, 5, 43)
				var a := _at(Vector3(0, 9.0, -2.3), GV_BODY)
				var b := _at(Vector3(0, 9.0, 5.2), GV_BODY)
				_ribs(st, a, b, Vector3.RIGHT, 2.0, 1.9, 3, 0.4, _CHITIN_RIB, 7)
	_dead_cyc = G_DEATHS[clampi(v, 0, G_DEATHS.size() - 1)] if Vat.cycle(vat, G_DEATHS[clampi(v, 0, G_DEATHS.size() - 1)]) >= 0 else "death"
	var out := _destroyer_dead_vat(vat, drop, shell, wounds)
	_dead_cyc = "death"
	return out


## Destroyer-class (2026-10-12 overhaul: the Developer's design notes over
## docs/art/beta/destroyer_concept.png; the anime art the authority for its form): the heavy
## charger, about a TSF's height (17.6 m to the top of its crest), ~25 m across the crest, ~33 m
## long. The body is a yellowy-brown heap of bulging, knobbly, boulder-like lobes (dark bristles
## along the back, wet red flesh in the creases) on four short, thick, lobed legs with dark toes.
## The front is all crest, a 3D shield: a bulbous rounded central boss whose beak-like prow comes
## down low over the ground (its lip at Swarm.D_RIM_Y), and two sharper, wider crest blades a side
## fanning out sideways and forward round it, teal-green shading to bruised purple, dark spots
## ringed in magenta, wet dark-red flesh in the gaps between them. Under the boss's prow, peeking
## out of the gap: a fold of lips over a row of human teeth. Only the crest is armour: the legs low
## down and out past its lip (Swarm.D_LIP_X) and the bare back and flanks behind it are its weak
## points (Swarm.weak_point, Swarm.back_point). Swarm's D_FRILL / D_BOXES follow this envelope.
## Parts for the swarm shader's gallop (UV.x): 0 the body and crest, 1 a foreleg, 2 a hind leg.
## Leg vertices below DESTROYER_LEG_Y are the ones the plain leg swing moves (unused while bound).
const DESTROYER_LEG_Y := 2.2
## The crest's backing (the wet flesh showing in the gaps), bottom to top: left edge, middle,
## centre (the right half mirrors). Swarm's D_FRILL (the deflection surface) follows the same
## numbers: the boss and blades lie over it.
const _D_SECTIONS := [
	[Vector3(-6.0, 5.6, -11.8), Vector3(-3.0, 5.0, -15.0), Vector3(0, 4.6, -17.6)],
	[Vector3(-10.4, 9.0, -9.8), Vector3(-5.2, 9.4, -13.2), Vector3(0, 9.6, -15.8)],
	[Vector3(-12.2, 13.6, -7.6), Vector3(-6.1, 14.3, -10.6), Vector3(0, 14.6, -13.0)],
	[Vector3(-10.0, 15.8, -5.6), Vector3(-5.0, 16.8, -8.0), Vector3(0, 17.6, -10.0)],
]
const _D_CENTRE := Vector3(0, 7.0, -2.0)
## The boss: its rows from the prow's tip up and back over the top: [centre, half-width, how far
## its edges fall back from the middle (the bulge)].
const _D_BOSS := [
	[Vector3(0, 4.4, -17.9), 0.5, 0.0],
	[Vector3(0, 6.6, -18.0), 2.8, 1.3],
	[Vector3(0, 9.6, -17.2), 4.7, 2.5],
	[Vector3(0, 12.6, -15.4), 5.6, 3.0],
	[Vector3(0, 15.2, -12.8), 5.2, 2.7],
	[Vector3(0, 17.0, -9.4), 4.0, 1.9],
	[Vector3(0, 17.6, -5.6), 2.2, 0.8],
]
## The crest blades (left side; x mirrors): [root, tip, the way its face looks, half-width, bulge,
## curl (the tip bent forward), thickness at the root]. The upper pair fans up and out, the lower
## out and down, both sweeping forward to their points.
const _D_BLADES := [
	[Vector3(-3.4, 14.4, -7.6), Vector3(-13.0, 16.8, -14.6), Vector3(-0.45, 0.55, -0.8), 5.8, 1.2, 1.4, 1.2],
	[Vector3(-4.2, 9.6, -9.4), Vector3(-12.8, 5.8, -16.2), Vector3(-0.5, -0.1, -0.8), 5.2, 1.1, 1.2, 1.0],
]
## The top of the back, (z, height), from under the crest to the tail.
const _D_SPINE := [Vector2(-5.0, 12.4), Vector2(0.0, 13.0), Vector2(7.0, 12.8), Vector2(12.0, 11.4), Vector2(15.0, 8.6)]
## The legs, front then rear, left side (x mirrors): [shoulder, thigh, knee, shin, ankle] and the
## radius at each: short thick lobed stumps, the forelimbs the heaviest. (The gallop's pivots:
## the swarm shader's fore_pivot / hind_pivot sit at the shoulders.)
const _D_LEGS := [
	[[Vector3(-5.6, 9.4, -6.8), Vector3(-8.6, 7.4, -7.4), Vector3(-10.6, 4.8, -8.0), Vector3(-11.0, 2.8, -8.4), Vector3(-11.2, 1.3, -8.6)],
		[4.0, 4.6, 3.4, 2.9, 3.1]],
	[[Vector3(-5.4, 9.6, 6.0), Vector3(-7.4, 8.0, 7.0), Vector3(-9.2, 5.0, 6.2), Vector3(-9.9, 2.8, 6.8), Vector3(-10.3, 1.3, 6.6)],
		[3.4, 3.8, 2.9, 2.6, 2.8]],
]
## The body's lobes (left side and the middle; x mirrors, a little different each side):
## [centre, radii, sides]. Big bulging boulders over the back and flanks, the haunches, the rump.
const _D_LOBES := [
	[Vector3(0, 10.2, -4.2), Vector3(4.2, 2.7, 3.8), 6, 3],
	[Vector3(0, 10.6, 1.0), Vector3(4.4, 2.7, 3.8), 6, 3],
	[Vector3(0, 10.4, 6.2), Vector3(4.2, 2.7, 3.6), 6, 3],
	[Vector3(0, 9.3, 10.8), Vector3(3.6, 2.6, 3.2), 5, 3],
	[Vector3(0, 7.4, 14.0), Vector3(3.0, 2.5, 2.8), 5, 2],
	[Vector3(0, 5.4, 2.0), Vector3(4.6, 2.2, 6.6), 6, 2],
	[Vector3(-4.8, 9.0, -3.2), Vector3(3.4, 3.4, 3.6), 5, 2],
	[Vector3(-4.8, 9.4, 2.4), Vector3(3.6, 3.5, 3.6), 5, 3],
	[Vector3(-4.8, 9.0, 7.8), Vector3(3.5, 3.4, 3.4), 5, 2],
	[Vector3(-5.4, 6.2, -0.6), Vector3(3.0, 2.8, 3.4), 5, 2],
	[Vector3(-5.4, 6.3, 4.2), Vector3(3.1, 2.8, 3.4), 5, 2],
	[Vector3(-3.0, 7.4, 12.4), Vector3(2.8, 2.8, 2.8), 5, 2],
	[Vector3(-6.0, 8.8, -7.4), Vector3(3.2, 3.4, 3.2), 5, 2],
]
## Colours. The crest: teal-green chitin shading to bruised purple (alpha 0.5: the swarm shader's
## oily sheen), dark at the rims; its magenta-ringed dark spots drawn by the swarm shader on the chitin; wet dark-red flesh in the gaps.
## (2026-10-13, the Developer's paintings: sea-green washed magenta-purple, as destroyer_v2.py)
const _D_TEAL := Color(0.36, 0.56, 0.47, 0.5)
const _D_TEAL2 := Color(0.44, 0.63, 0.54, 0.5)
const _D_BRUISE := Color(0.55, 0.2, 0.56, 0.5)
const _D_BRUISE2 := Color(0.27, 0.09, 0.3, 0.5)
const _D_RIM := Color(0.15, 0.11, 0.15, 0.5)
const _D_WET := [Color(0.27, 0.025, 0.04), Color(0.2, 0.015, 0.03), Color(0.3, 0.03, 0.04), Color(0.24, 0.02, 0.045)]  # (dark by value: the new look leaves them wet red)
## The body: ochre, yellow-brown lobes, lighter on top, dark and reddish in the creases.
const _D_OCHRE := [Color(0.78, 0.56, 0.32), Color(0.68, 0.47, 0.26), Color(0.82, 0.62, 0.38), Color(0.62, 0.42, 0.23)]
const _D_OCHRE_DARK := Color(0.38, 0.23, 0.11)
const _D_CREASE := Color(0.4, 0.12, 0.08)
const _D_TOE := Color(0.22, 0.15, 0.1)
const _D_HAIR := Color(0.08, 0.06, 0.05)
## The mouth under the prow: wet lips, pale gums, human teeth.
const _D_LIP := Color(0.6, 0.27, 0.26)
const _D_GUM := Color(0.74, 0.47, 0.46)
const _D_TOOTH := Color(0.7, 0.66, 0.55)
## (The old look's colours: the corpses' far slab and wounds still use a few.)
const _D_PEARL := [Color(0.5, 0.34, 0.58, 0.5), Color(0.36, 0.44, 0.44, 0.5), Color(0.44, 0.3, 0.5, 0.5), Color(0.56, 0.4, 0.6, 0.5), Color(0.38, 0.4, 0.46, 0.5)]
const _D_SILVER := Color(0.47, 0.33, 0.55, 0.5)
const _D_EDGE := Color(0.26, 0.18, 0.28, 0.5)
const _D_CHITIN_DARK := Color(0.2, 0.13, 0.24)
const _D_CHITIN_GREEN := Color(0.3, 0.5, 0.4)
const _D_VEIN := Color(0.36, 0.07, 0.15)
const _D_PALE := Color(0.76, 0.74, 0.76)
const _D_SEAM := Color(0.24, 0.03, 0.05)
const _D_FLESH := [Color(0.44, 0.14, 0.15), Color(0.3, 0.08, 0.1), Color(0.52, 0.2, 0.2), Color(0.36, 0.11, 0.13)]
const _D_BONE := Color(0.9, 0.87, 0.82)


## The Destroyer-class rebuilt in Blender (2026-10-12, tools/blender/destroyer_v2.py): a lobed, ochre,
## six-legged hexapod under a big angular crest shell, on a real skeleton, its gaits, wind-up, skid and death baked to a vertex
## animation texture (Vat.fetch("destroyer"), assets/beta/vat/destroyer_*.res; played by the swarm
## shader's Destroyer branch). Off (--destroyer-vat=off, the old look, or the resource missing):
## the procedural model below (destroyer_proc) and its shader gallop, as before.
static var _dvat_on := 0  # (0: not yet worked out, 1 on, 2 off: as _old)


static func destroyer_vat() -> Dictionary:
	if _dvat_on == 0:
		_dvat_on = 2 if old_look() or OS.get_cmdline_user_args().has("--destroyer-vat=off") else 1
	return Vat.fetch("destroyer") if _dvat_on == 1 else {}


static func destroyer() -> ArrayMesh:
	var vat := destroyer_vat()
	if not vat.is_empty():
		return vat["mesh"]
	return destroyer_proc()


## The Destroyer's VAT (BetaMeshes.destroyer_vat: the Blender model's baked cycles) on a swarm
## material: the generic VAT uniforms and its own cycle slots (swarm.gdshader d_vat_*). No VAT
## (--destroyer-vat=off): nothing, the procedural gallop. (Swarm and the previews.)
const D3_ALBEDO := "res://assets/beta/vat/destroyer_albedo.res"
const D3_FAR := "res://assets/beta/vat/destroyer_far_mesh.res"


static func d_vat_material(m: ShaderMaterial) -> void:
	var vat := BetaMeshes.destroyer_vat()
	if vat.is_empty():
		return
	Vat.apply(m, vat)
	var mouth: Array = (vat["info"] as Dictionary).get("mouth", [])
	if mouth.size() == 3:
		# (v3, tools/blender/destroyer_v3.py: the Developer's Meshy model, its own baked texture)
		m.set_shader_parameter("mouth_at", Vector4(float(mouth[0]), float(mouth[1]), float(mouth[2]), 3.0))
	else:
		m.set_shader_parameter("mouth_at", Vector4(0, 5.5, -7.0, 3.0))  # (v12: the lips under the lens, between the lower leaves)
	var tex = load(D3_ALBEDO) if ResourceLoader.exists(D3_ALBEDO) else null
	if tex:
		m.set_shader_parameter("d_tex", 1.0)
		m.set_shader_parameter("tex_fade", Vector2(150.0, 190.0))  # (as the Grappler v3's: the texture kept through LOD 1)
		m.set_shader_parameter("tank_tex", tex)
	m.set_shader_parameter("body_pivot", Vector2(8.5, 4.5))  # (v12: the hexapod's middle: flinch, lean)
	m.set_shader_parameter("d_vat_cyc", Vector4(Vat.cycle(vat, "idle"), Vat.cycle(vat, "walk"), Vat.cycle(vat, "trot"), Vat.cycle(vat, "gallop")))
	m.set_shader_parameter("d_vat_cyc2", Vector4(Vat.cycle(vat, "windup"), Vat.cycle(vat, "skid"), Vat.cycle(vat, "death"), 0.0))
	var info: Dictionary = vat["info"]
	var idle := Vat.cycle_info(vat, "idle")
	var skid := Vat.cycle_info(vat, "skid")
	# (the wind-up played over the game's: Swarm.D_WIND_T, 0.7 s)
	m.set_shader_parameter("d_vat_t", Vector4(0.7, float(info.get("death_t", 2.5)),
		float(idle["frames"]) / maxf(float(idle["fps"]), 1.0), float(skid["frames"]) / maxf(float(skid["fps"]), 1.0)))


## The far stand-in for the Blender hexapod (~150 triangles): its faceted crest (prow, crown,
## the leaves' tips standing up at the back), the body with its hump behind the crest, six legs.
## (v12, 2026-10-14: the reference's shape at 35 m: the lens' beak 17.6 m ahead, the leaves ~20 m
## across, the crown at 20 m, the legs as the fit's columns.)
static func _destroyer_far_hex() -> ArrayMesh:
	var st := _begin()
	var tip := Vector3(0, 4.6, -17.6)
	# [z, half-width, top, bottom] (the lens, then the leaves round it)
	var secs := [[-12.5, 4.4, 13.0, 5.0], [-3.0, 9.6, 17.5, 3.0], [4.0, 9.8, 18.4, 8.3]]
	var rings := []
	for sc in secs:
		var z: float = sc[0]
		var w: float = sc[1]
		var top: float = sc[2]
		var bot: float = sc[3]
		var mid := bot + (top - bot) * 0.78
		rings.append([Vector3(-w, bot, z), Vector3(-w * 0.72, mid, z), Vector3(0, top + 1.0, z), Vector3(w * 0.72, mid, z), Vector3(w, bot, z)])
	# (the lower edges washed magenta, the upper faces sea-green: as the leaves)
	var cols := [_D_BRUISE, _D_TEAL, _D_TEAL2, _D_BRUISE]
	for j in 4:
		var a: Vector3 = rings[0][j]
		var b: Vector3 = rings[0][j + 1]
		_tri(st, tip, a, b, (a + b) * 0.5 - Vector3(0, 6, -16), cols[j])
	for r in 2:
		for j in 4:
			var a: Vector3 = rings[r][j]
			var b: Vector3 = rings[r][j + 1]
			var c: Vector3 = rings[r + 1][j + 1]
			var d: Vector3 = rings[r + 1][j]
			var out := (a + b + c + d) * 0.25 - Vector3(0, 6, (a.z + c.z) * 0.5)
			_tri(st, a, b, c, out, cols[j])
			_tri(st, a, c, d, out, cols[j])
	# the leaves' tips standing up at the back (the upper pair the highest, the lower pair out)
	for f in [[Vector3(-2.5, 17.0, 0.0), Vector3(-5.9, 20.1, 3.6), Vector3(-4.5, 16.0, 3.0)],
			[Vector3(2.5, 17.0, 0.0), Vector3(5.1, 19.8, 3.2), Vector3(4.5, 16.0, 3.0)],
			[Vector3(-8.0, 13.0, 0.0), Vector3(-9.4, 15.1, 3.0), Vector3(-8.5, 11.5, 2.5)],
			[Vector3(8.0, 13.0, 0.0), Vector3(9.4, 15.0, 2.8), Vector3(8.5, 11.5, 2.5)]]:
		_tri(st, f[0], f[1], f[2], Vector3(f[1].x, 0.3, 0.2), _D_TEAL)
	_cube(st, Vector3(0, 9.5, 4.0), Vector3(17.0, 12.0, 26.0), _D_OCHRE[1])
	_cube(st, Vector3(0, 14.0, 7.5), Vector3(9.0, 4.0, 12.0), _D_OCHRE[0])  # (the hump)
	for leg in [[-8.5, -3.8], [9.9, -2.6], [-9.6, 4.6], [9.8, 6.7], [-8.7, 12.0], [9.7, 13.8]]:  # (the fit's feet)
		_cube(st, Vector3(leg[0] * 0.9, 3.4, leg[1]), Vector3(3.8, 6.8, 3.8), _D_OCHRE[3])
	return _end(st)


## The procedural Destroyer (before the Blender model; the VAT's fallback).
static func destroyer_proc() -> ArrayMesh:
	if old_look():
		return _OLD.destroyer()
	var st := _begin()
	_part = Vector2.ZERO
	# The body: a dark wet red core (it shows in the creases) under the heap of ochre lobes.
	_grp = D_BODY
	_surf = SURF_SKIN
	_tube(st, [Vector3(0, 8.0, -9.0), Vector3(0, 8.6, -3.0), Vector3(0, 8.8, 3.0), Vector3(0, 8.4, 9.0), Vector3(0, 7.6, 14.0)],
		[4.0, 5.6, 5.8, 5.0, 2.6], 6, [_D_CREASE.darkened(0.3), _D_WET[1]], 0.8, true)
	for i in _D_LOBES.size():
		var lb: Array = _D_LOBES[i]
		var c: Vector3 = lb[0]
		for sx in ([1.0] if c.x == 0.0 else [1.0, -1.0]):
			var sd := i * 13 + (7 if sx < 0.0 else 0)
			# (each side a little different: the BETA are grown, not machined)
			var cc := Vector3(c.x * sx + (_hash(sd + 3) - 0.5) * 0.5, c.y + (_hash(sd + 5) - 0.5) * 0.6, c.z + (_hash(sd + 9) - 0.5) * 0.8)
			var r: Vector3 = lb[1] * (0.92 + _hash(sd + 11) * 0.16)
			_d_lobe(st, cc, r, Basis(Vector3.UP, (_hash(sd + 1) - 0.5) * 0.8), int(lb[2]), sd, _D_OCHRE, int(lb[3]))
	# Dark bristles out of the creases along the back.
	_grp = D_SPINE
	for k in 12:
		var z := lerpf(-4.0, 13.0, k / 11.0) + (_hash(k * 5 + 1) - 0.5) * 1.6
		var x := (_hash(k * 5 + 2) - 0.5) * 7.0
		var y := _row_y(_D_SPINE, z) - absf(x) * 0.35 - 0.3
		var lean := Vector3(x * 0.12 + (_hash(k * 5 + 3) - 0.5) * 0.5, 1.0, 0.45)
		_spike_open(st, Vector3(x, y, z), Vector3(x, y, z) + lean.normalized() * (1.6 + _hash(k * 5 + 4) * 1.6), 0.28, _D_HAIR)
	# The crest: the wet flesh behind it all (showing in the gaps), the boss, the blades.
	_grp = D_FRILL
	_surf = SURF_SKIN
	var back := _d_profiles(_D_SECTIONS)
	for row in back:
		for j in row.size():
			row[j] = row[j] + (_D_CENTRE - row[j]).normalized() * 1.4
			row[j].x *= 0.72
	_loft(st, back, _D_WET, _D_CENTRE, 0.0)
	for sx in [-1.0, 1.0]:
		# swollen wet flesh bulging out of the gap between the upper and lower blades
		_d_lobe(st, Vector3(sx * 7.4, 10.8, -10.0), Vector3(2.2, 1.7, 1.3), Basis(), 5, 61 + int(sx), _D_WET, 2)
	_surf = SURF_ROCK
	var spots: Array = []
	_d_boss(st, spots)
	for sx in [-1.0, 1.0]:
		for bi in _D_BLADES.size():
			var bl: Array = _D_BLADES[bi]
			var m := Vector3(sx, 1, 1)
			_d_blade(st, bl[0] * m, bl[1] * m, bl[2] * m, bl[3], bl[4], bl[5], bl[6], bi * 2 + int(sx > 0.0), spots)
	# (its magenta-ringed dark spots: the swarm shader's new look draws them on the crest chitin)
	# Under the prow, in the gap: a fold of wet lips peeled back over a row of human teeth.
	_grp = D_FACES
	_surf = SURF_SKIN
	_d_lobe(st, Vector3(0, 4.4, -14.6), Vector3(3.6, 1.9, 2.4), Basis(), 6, 71, _D_WET, 2)
	_surf = SURF_LIP
	_bar(st, Vector3(-2.9, 4.7, -16.4), Vector3(2.9, 4.6, -16.5), 0.8, _D_LIP)
	_bar(st, Vector3(-2.6, 2.7, -16.2), Vector3(2.7, 2.8, -16.3), 0.7, _D_LIP.darkened(0.15))
	_surf = SURF_SKIN
	_quad(st, Vector3(-2.6, 4.5, -16.35), Vector3(2.6, 4.5, -16.45), Vector3(2.6, 2.9, -16.3), Vector3(-2.6, 2.9, -16.2), Vector3.FORWARD, _T_THROAT)  # (the dark inside)
	_surf = SURF_TOOTH
	for k in 9:
		if k == 6:
			continue  # (one missing)
		var x := -2.2 + k * 0.55
		var w := 0.24 if k == 4 else 0.22 + _hash(k * 3 + 80) * 0.06
		var top := 4.25 - (0.12 if k == 2 or k == 7 else 0.0)
		var bot := 3.25 - _hash(k * 3 + 81) * 0.25
		var z := -16.62 - _hash(k * 3 + 82) * 0.1
		_quad(st, Vector3(x - w, top, z), Vector3(x + w, top, z), Vector3(x + w * 0.85, bot, z - 0.05), Vector3(x - w * 0.85, bot, z - 0.05), Vector3.FORWARD,
			_D_TOOTH.darkened(_hash(k * 3 + 83) * 0.25))
	_surf = SURF_GUM
	_quad(st, Vector3(-2.6, 4.5, -16.5), Vector3(2.6, 4.5, -16.6), Vector3(2.6, 4.2, -16.68), Vector3(-2.6, 4.2, -16.58), Vector3.FORWARD, _D_GUM)
	# Four short, thick legs: lobed muscle stacked down to a broad lobed foot and dark toes.
	for side in [-1.0, 1.0]:
		for li in _D_LEGS.size():
			_part = Vector2(1.0 + li, 0.0)
			_grp = D_LEG + li * 2 + (0 if side < 0.0 else 1)
			var lg: Array = _D_LEGS[li]
			var pts: Array = []
			for p in lg[0]:
				pts.append(Vector3(p.x * -side, p.y, p.z))
			var rr: Array = lg[1]
			var sd := 200 + li * 40 + (20 if side > 0.0 else 0)
			_surf = SURF_SKIN
			var dn: Vector3 = (pts[2] - pts[1]).normalized()
			_d_lobe(st, pts[1].lerp(pts[2], 0.3), Vector3(float(rr[1]) * 0.8, float(rr[1]) * 0.74, float(rr[1]) * 1.0), Basis.looking_at(dn, Vector3.FORWARD), 6, sd, _D_OCHRE, 3)
			var dl: Vector3 = (pts[4] - pts[2]).normalized()
			_d_lobe(st, pts[2].lerp(pts[4], 0.4) + Vector3(side * 0.2, 0, -0.3), Vector3(float(rr[2]) * 0.82, float(rr[2]) * 0.78, float(rr[2]) * 1.2),
				Basis.looking_at(dl, Vector3.FORWARD), 5, sd + 1, _D_OCHRE, 2)
			var an: Vector3 = pts[4]
			_d_lobe(st, Vector3(an.x, 1.2, an.z - 0.4), Vector3(float(rr[4]) * 0.95, 1.4, float(rr[4]) * 1.05), Basis(), 6, sd + 2, [_D_OCHRE[3], _D_OCHRE[1]], 2)
			# dark stubby toes, splayed forward
			_surf = SURF_CHITIN
			var out := Vector3(side, 0, 0)
			for k in 3:
				var a := deg_to_rad(-34.0 + k * 34.0)
				var dir := Vector3(0, 0, -1) * cos(a) + out * sin(a)
				var base := Vector3(an.x, 0.9, an.z - 0.4) + dir * float(rr[4]) * 0.75
				_spike_open(st, base, Vector3(an.x, 0.0, an.z - 0.4) + dir * (float(rr[4]) * 0.75 + 1.3), 1.0, _D_TOE.darkened(0.15 * (k % 2)))
	_part = Vector2.ZERO
	_grp = 0
	_surf = SURF_CHITIN
	return _end(st)


## A knobbly lobe of rock-like flesh: an ellipsoid (radii r along basis b's x, y, z) round c,
## `sides` round, `rn` (2..4) rings between its poles, each corner pushed in or out by a hash
## (lumpy, boulder-like), coloured from `cols` on top shading to dark, reddish crease underneath.
## 2 x rn x sides triangles.
static func _d_lobe(st: SurfaceTool, c: Vector3, r: Vector3, b: Basis, sides: int, sd: int, cols: Array, rn := 3, crease := _D_CREASE, dark := _D_OCHRE_DARK) -> void:
	var lats: Array = [[-0.55, 0.5], [-0.75, 0.05, 0.72], [-0.95, -0.42, 0.22, 0.78]][clampi(rn, 2, 4) - 2]  # (rad: the rings; the poles at -+pi/2)
	var nt := lats.size() - 1
	var rings := []
	var rcol := []
	for i in lats.size():
		var ring := []
		var rc := []
		for k in sides:
			var lon := TAU * (k + 0.5 * (i % 2)) / sides
			var lat: float = lats[i]
			var j := 1.0 + (_hash(sd * 31 + i * 7 + k) - 0.5) * 0.32
			ring.append(c + b * Vector3(cos(lat) * cos(lon) * r.x, sin(lat) * r.y, cos(lat) * sin(lon) * r.z) * j)
			var col: Color = cols[(k + i + sd) % cols.size()]
			if i == 0:
				col = col.lerp(crease, 0.7)
			elif i == nt:
				col = col.lightened(0.08)
			elif i == 1:
				col = col.lerp(dark, 0.45)
			rc.append(col.darkened(0.12 * float(j < 0.95)))
		rings.append(ring)
		rcol.append(rc)
	var bot := c + b * Vector3(0, -r.y * 0.9, 0)
	var top := c + b * Vector3(0, r.y * (0.95 + _hash(sd + 77) * 0.12), 0)
	var cb: Color = (cols[0] as Color).lerp(crease, 0.9)
	var ct: Color = (cols[sd % cols.size()] as Color).lightened(0.12)
	for k in sides:
		var k2 := (k + 1) % sides
		_tri_c(st, bot, rings[0][k2], rings[0][k], (rings[0][k] + rings[0][k2]) * 0.5 - c + (bot - c), [cb, rcol[0][k2], rcol[0][k]])
		_tri_c(st, top, rings[nt][k], rings[nt][k2], (rings[nt][k] + rings[nt][k2]) * 0.5 - c + (top - c), [ct, rcol[nt][k], rcol[nt][k2]])
	for i in lats.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			# (alternate rings are offset half a step: a zig-zag band of triangles)
			var a: Vector3 = rings[i][k]
			var bb: Vector3 = rings[i][k2]
			var u0: Vector3 = rings[i + 1][k]
			var u1: Vector3 = rings[i + 1][k2]
			if i % 2 == 0:
				_tri_c(st, a, bb, u0, (a + bb + u0) / 3.0 - c, [rcol[i][k], rcol[i][k2], rcol[i + 1][k]])
				_tri_c(st, bb, u1, u0, (bb + u1 + u0) / 3.0 - c, [rcol[i][k2], rcol[i + 1][k2], rcol[i + 1][k]])
			else:
				_tri_c(st, a, bb, u1, (a + bb + u1) / 3.0 - c, [rcol[i][k], rcol[i][k2], rcol[i + 1][k2]])
				_tri_c(st, a, u1, u0, (a + u1 + u0) / 3.0 - c, [rcol[i][k], rcol[i + 1][k2], rcol[i + 1][k]])


## The crest's central boss: rounded and bulbous, a gentle ridge down its middle to the beak-like
## prow; teal-green over the top shading to bruised purple low and at the sides, darker at the
## rims. Adds [point, normal, radius] spot sites to `spots`.
static func _d_boss(st: SurfaceTool, spots: Array) -> void:
	var cols := 7
	var rows := []
	var rcs := []
	var nrms := []
	for i in _D_BOSS.size():
		var row: Array = _D_BOSS[i]
		var c: Vector3 = row[0]
		var prv: Vector3 = _D_BOSS[maxi(i - 1, 0)][0]
		var nxt: Vector3 = _D_BOSS[mini(i + 1, _D_BOSS.size() - 1)][0]
		var t := (nxt - prv).normalized()
		var n := t.cross(Vector3.RIGHT).normalized()
		nrms.append(n)
		var w: float = row[1]
		var d: float = row[2]
		var pts := []
		var cs := []
		for j in cols:
			var a := lerpf(-PI * 0.5, PI * 0.5, j / float(cols - 1))
			var p := c + Vector3.RIGHT * w * sin(a) - n * d * (1.0 - cos(a))
			if j == cols / 2:
				p += n * 0.35 * minf(w, 1.0)  # (the ridge)
			pts.append(p)
			var up := clampf((p.y - 6.0) / 10.0, 0.0, 1.0) * (1.0 - absf(sin(a)) * 0.6)
			var col := _D_BRUISE.lerp(_D_TEAL, up)
			col = col.lerp(_D_TEAL2, clampf(up - 0.55, 0.0, 1.0) * (0.5 + _hash(i * 11 + j) * 0.8))
			col = col.lerp(_D_BRUISE2, (1.0 - up) * _hash(i * 13 + j + 5) * 0.5)
			if j == 0 or j == cols - 1:
				col = col.lerp(_D_RIM, 0.55)
			col.a = 0.5
			cs.append(col)
		rows.append(pts)
		rcs.append(cs)
	for i in rows.size() - 1:
		var out: Vector3 = (nrms[i] + nrms[i + 1]) * 0.5
		for j in cols - 1:
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][j + 1]
			var c: Vector3 = rows[i + 1][j + 1]
			var d: Vector3 = rows[i + 1][j]
			var o: Vector3 = out + ((a + b + c + d) * 0.25 - (rows[i][cols / 2] + rows[i + 1][cols / 2]) * 0.5) * 0.15
			_tri_c(st, a, b, c, o, [rcs[i][j], rcs[i][j + 1], rcs[i + 1][j + 1]])
			_tri_c(st, a, c, d, o, [rcs[i][j], rcs[i + 1][j + 1], rcs[i + 1][j]])
			if i >= 1 and i <= 4 and _hash(i * 17 + j * 5 + 3) < 0.4 and j != cols / 2 - 1:
				var g := (a + b + c + d) * 0.25
				spots.append([g + o.normalized() * 0.12, o.normalized(), 0.55 + _hash(i * 7 + j) * 0.7])
	# Its underside back from the prow's lip, so it reads as a thick shell from below.
	for j in cols - 1:
		var a: Vector3 = rows[0][j]
		var b: Vector3 = rows[0][j + 1]
		var a2: Vector3 = rows[1][j]
		var b2: Vector3 = rows[1][j + 1]
		var inn := Vector3(0, -0.2, 2.6)
		_tri(st, a, b, b2 + inn, Vector3.DOWN, _D_RIM)
		_tri(st, a, b2 + inn, a2 + inn, Vector3.DOWN, _D_RIM)


## One crest blade: a long pointed leaf from `root` to `tip`, its face looking along `face`, `w`
## its half-width, swelling `bulge` out along its middle (a lens in section: the edges sharp),
## its tip bent `curl` forward; `thick` deep at the root. Teal over its root and top, bruised
## purple toward its point and lower edge. Adds spot sites to `spots`. 40 triangles.
static func _d_blade(st: SurfaceTool, root: Vector3, tip: Vector3, face: Vector3, w: float, bulge: float, curl: float, thick: float, sd: int, spots: Array) -> void:
	var ax := tip - root
	var d := ax.normalized()
	var n := (face - d * face.dot(d)).normalized()
	var u := d.cross(n).normalized()
	var ts := [0.0, 0.17, 0.4, 0.64, 0.85, 1.0]
	var ws := [0.9, 1.0, 0.86, 0.58, 0.28, 0.0]
	var fr := []
	var bk := []
	var fc := []
	for i in ts.size():
		var t: float = ts[i]
		var c: Vector3 = root + ax * t + n * curl * t * t
		var hw: float = w * float(ws[i])
		var l := c - u * hw
		var r := c + u * hw * (1.0 + 0.1 * t)
		var f := c + n * bulge * float(ws[i]) - u * hw * 0.12
		fr.append([l, f, r])
		bk.append([l, c - n * thick * (1.0 - t) * float(ws[i]), r])
		var tl := clampf(t * 1.3 + (0.25 if face.y < 0.0 else 0.0), 0.0, 1.0)
		var mid := _D_TEAL.lerp(_D_BRUISE, tl)
		mid = mid.lerp(_D_TEAL2, clampf(0.5 - t, 0.0, 1.0) * _hash(sd * 7 + i))
		var lo := mid.lerp(_D_BRUISE2, 0.5).lerp(_D_RIM, 0.35)
		var hi := mid.lerp(_D_RIM, 0.35)
		lo.a = 0.5
		hi.a = 0.5
		mid.a = 0.5
		fc.append([lo, mid, hi] if face.x * u.x < 0.0 else [hi, mid, lo])
	for i in ts.size() - 1:
		for j in 2:
			var a: Vector3 = fr[i][j]
			var b: Vector3 = fr[i][j + 1]
			var c: Vector3 = fr[i + 1][j + 1]
			var e: Vector3 = fr[i + 1][j]
			_tri_c(st, a, b, c, n, [fc[i][j], fc[i][j + 1], fc[i + 1][j + 1]])
			_tri_c(st, a, c, e, n, [fc[i][j], fc[i + 1][j + 1], fc[i + 1][j]])
			a = bk[i][j]
			b = bk[i][j + 1]
			c = bk[i + 1][j + 1]
			e = bk[i + 1][j]
			_tri(st, a, b, c, -n, _D_BRUISE if j == 0 else _D_BRUISE2)
			_tri(st, a, c, e, -n, _D_BRUISE if j == 0 else _D_BRUISE2)
	for i in [1, 2, 3]:
		if _hash(sd * 19 + i) < 0.75:
			var side := -0.45 if _hash(sd * 23 + i) < 0.5 else 0.4
			var p: Vector3 = (fr[i][1] as Vector3).lerp(fr[i][0] if side < 0.0 else fr[i][2], absf(side))
			spots.append([p + n * 0.15, n, (0.5 + _hash(sd * 29 + i) * 0.6) * float(ws[i])])


## The far stand-in: the boss, the four blades, the lobed body and the legs in ~80 triangles.
static func destroyer_far() -> ArrayMesh:
	if old_look():
		return _OLD.destroyer_far()
	if not destroyer_vat().is_empty():
		if ResourceLoader.exists(D3_FAR):
			return load(D3_FAR)  # (v3: its own silhouette cut down in Blender, tools/blender/destroyer_v3.py far)
		return _destroyer_far_hex()
	var st := _begin()
	var secs := []
	for i in [0, 2, 3]:
		var s: Array = _D_SECTIONS[i]
		secs.append([s[0], s[2], Vector3(-s[0].x, s[0].y, s[0].z)])
	_loft(st, secs, [_D_WET[1]], _D_CENTRE, -2.0)
	var boss := []
	for i in [0, 3, 6]:
		var row: Array = _D_BOSS[i]
		var c: Vector3 = row[0]
		var w: float = row[1]
		boss.append([c + Vector3(-w, 0, row[2]), c, c + Vector3(w, 0, row[2])])
	_loft(st, boss, [_D_BRUISE, _D_TEAL], _D_CENTRE, 0.0)
	for sx in [-1.0, 1.0]:
		for bl in _D_BLADES:
			var m := Vector3(sx, 1, 1)
			var r: Vector3 = bl[0] * m
			var t: Vector3 = bl[1] * m
			var f: Vector3 = (bl[2] * m).normalized()
			var u := (t - r).normalized().cross(f).normalized() * float(bl[3])
			var mid := r.lerp(t, 0.4) + f * float(bl[4])
			_tri(st, r, mid - u, t, f, _D_TEAL)
			_tri(st, r, mid + u, t, f, _D_BRUISE)
	_cube(st, Vector3(0, 9.0, 3.0), Vector3(13.0, 7.0, 22.0), _D_OCHRE[1])
	_cube(st, Vector3(0, 11.6, 3.0), Vector3(8.0, 2.6, 18.0), _D_OCHRE[0])
	for z in [-8.0, 6.6]:
		_cube(st, Vector3(0, 3.4, z), Vector3(22.0, 6.8, 5.0), _D_OCHRE[3])
	return _end(st)


## Each section as a full profile, left edge over the centre to the right edge.
static func _d_profiles(half: Array) -> Array:
	var out := []
	for s in half:
		var p: Array = s.duplicate()
		for j in range(s.size() - 2, -1, -1):
			p.append(Vector3(-s[j].x, s[j].y, s[j].z))
		out.append(p)
	return out


## The back's height at z (_D_SPINE, for the spine's ridge).
static func _row_y(pts: Array, z: float) -> float:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if z <= b.x or i == pts.size() - 2:
			return lerpf(a.y, b.y, clampf((z - a.x) / (b.x - a.x), 0.0, 1.0))
	return 0.0


## Cracked armour over lofted profiles: each quad a big plate, some cracked across a diagonal,
## each shrunk toward its middle, lifted a touch (some more than others) with a thin dark edge,
## its corners tinted toward different pearl hues. Inner points are nudged about (`jitter`) so
## the plates come out irregular. Under them a dark red membrane fills the seams.
static func _d_shell(st: SurfaceTool, secs: Array, centre: Vector3, jitter: float, thick: float, sd: int) -> void:
	var rows := []
	for r in secs.size():
		rows.append((secs[r] as Array).duplicate())
	for r in range(1, rows.size() - 1):
		for j in range(1, rows[r].size() - 1):
			var hj := Vector3(_hash(sd + r * 41 + j * 3) - 0.5, _hash(sd + r * 43 + j * 5 + 1) - 0.5, _hash(sd + r * 47 + j * 7 + 2) - 0.5)
			rows[r][j] = rows[r][j] + hj * jitter * 2.0
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		for j in r0.size() - 1:
			var q := [r0[j], r0[j + 1], r1[j + 1], r1[j]]
			var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
			var out := (mid - centre).normalized()
			var lin := []
			for p in q:
				lin.append(p - out * 0.25)
			_tri(st, lin[0], lin[1], lin[2], out, _D_SEAM)
			_tri(st, lin[0], lin[2], lin[3], out, _D_SEAM)
			var h := _hash(sd + i * 97 + j * 7)
			var parts := [q]
			if h < 0.3:
				parts = [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
			elif h < 0.5:
				parts = [[q[0], q[1], q[3]], [q[1], q[2], q[3]]]
			for k in parts.size():
				_d_plate(st, parts[k], out, _hash(sd * 3 + i * 13 + j * 17 + k), thick)


## One plate (a triangle or quad): shrunk toward its middle, lifted, a thin dark edge.
static func _d_plate(st: SurfaceTool, t: Array, out: Vector3, h: float, thick: float) -> void:
	var m := t.size()
	var g := Vector3.ZERO
	for p in t:
		g += p
	g /= m
	var nrm: Vector3 = (t[1] - t[0]).cross(t[m - 1] - t[0])
	if m == 4:
		nrm += (t[3] - t[2]).cross(t[1] - t[2])
	nrm = nrm.normalized()
	if nrm.dot(out) < 0.0:
		nrm = -nrm
	var lift := 0.05 + h * 0.35
	var top := []
	var bot := []
	for p in t:
		var q: Vector3 = g + (p - g) * 0.93
		top.append(q + nrm * lift)
		bot.append(q - nrm * thick)
	# The face as a fan round its middle (corners, edge midpoints, centre) so the colour can be
	# mottled across it: brighter and more alive in the middle, duller and darker to the edges,
	# dark red veins creeping in from some seams.
	var ctr: Vector3 = g + nrm * lift
	var ring := []
	var rc := []
	for k in m:
		var k2 := (k + 1) % m
		ring.append(top[k])
		rc.append(_d_chitin(top[k], h, 1.0))
		var mp: Vector3 = (top[k] + top[k2]) * 0.5
		ring.append(mp)
		var mc := _d_chitin(mp, h, 0.7)
		if _hash(int(h * 9973.0) + k * 31) < 0.35:
			mc = mc.lerp(_D_VEIN, 0.7)
		rc.append(mc)
	var cc := _d_chitin(ctr, h, 0.0)
	cc = cc.lerp(Color(0.8, 0.7, 0.92, 0.5) if h < 0.6 else Color(0.62, 0.86, 0.8, 0.5), 0.4)  # the oily sheen's highlight
	for k in ring.size():
		var k2 := (k + 1) % ring.size()
		_tri_c(st, ctr, ring[k], ring[k2], nrm, [cc, rc[k], rc[k2]])
	for k in m:
		var k2 := (k + 1) % m
		var side_out: Vector3 = ((top[k] + top[k2]) * 0.5 - g)
		_tri(st, top[k], top[k2], bot[k2], side_out, _D_EDGE)
		_tri(st, top[k], bot[k2], bot[k], side_out, _D_EDGE)


## A chitin colour at p on a plate (h: the plate's own random number; edge: 0 middle .. 1 rim):
## purple with blotches of green, lighter and darker patches, duller toward the rim.
static func _d_chitin(p: Vector3, h: float, edge: float) -> Color:
	var wave := sin(p.x * 0.55 + p.y * 0.4 + h * 6.3) * cos(p.z * 0.5 - p.y * 0.35 + h * 3.1)
	var green := clampf(0.15 + 0.45 * wave + (h - 0.5) * 0.5, 0.0, 0.75)
	var c := _D_SILVER.lerp(_D_CHITIN_GREEN, green)
	var blot := _hash(int(floorf(p.x * 0.8) * 7.0 + floorf(p.y * 0.8) * 131.0 + floorf(p.z * 0.8) * 977.0) + int(h * 50.0))
	c = c * (0.9 + blot * 0.5)
	c = c.lerp(_D_CHITIN_DARK, edge * 0.4)
	c.a = 0.5
	return c


static func _hash(n: int) -> float:
	var v := sin(float(n) * 12.9898) * 43758.5453
	return v - floorf(v)


## A tube through `pts` with a ring of `sides` at each (radius `radii`), its faces in bands of
## `cols` running along it (striated muscle). `ys` squashes the rings' vertical axis; `caps`
## closes both ends.
static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, cols: Array, ys: float, caps: bool) -> void:
	var rings := []
	for i in pts.size():
		var tng: Vector3
		if i == 0:
			tng = pts[1] - pts[0]
		elif i == pts.size() - 1:
			tng = pts[i] - pts[i - 1]
		else:
			tng = (pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()
		tng = tng.normalized()
		var ref := Vector3.UP if absf(tng.y) < 0.9 else Vector3.BACK
		var u := tng.cross(ref).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			var off: Vector3 = (u * cos(a) + v * sin(a) * ys) * float(radii[i])
			ring.append(pts[i] + off)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = (pts[i] + pts[i + 1]) * 0.5
		for k in sides:
			var k2 := (k + 1) % sides
			var col: Color = cols[k % cols.size()]
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][k2]
			var cc: Vector3 = rings[i + 1][k2]
			var d: Vector3 = rings[i + 1][k]
			var o := (a + b + cc + d) * 0.25 - c
			_tri(st, a, b, cc, o, col)
			_tri(st, a, cc, d, o, col)
	if caps:
		for e in [0, pts.size() - 1]:
			var tip: Vector3 = pts[e] + (pts[e] - pts[1 if e == 0 else e - 1]).normalized() * float(radii[e]) * 0.6
			for k in sides:
				_tri(st, rings[e][k], rings[e][(k + 1) % sides], tip, tip - pts[e], cols[k % cols.size()])


## A four-sided spike from a square base (w across) at `base` to `tip`.
static func _spike(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color) -> void:
	var ax := (tip - base).normalized()
	var ref := Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK
	var u := ax.cross(ref).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		var mid := (a + b) * 0.5 - base
		_tri(st, a, b, tip, mid, col.darkened(0.12 * (k % 2)))
	_tri(st, cs[0], cs[1], cs[2], -ax, col.darkened(0.3))
	_tri(st, cs[0], cs[2], cs[3], -ax, col.darkened(0.3))


## _spike without its base (a hoof planted on the ground: never seen). 4 triangles.
static func _spike_open(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color) -> void:
	var ax := (tip - base).normalized()
	var ref := Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK
	var u := ax.cross(ref).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		_tri(st, a, b, tip, (a + b) * 0.5 - base, col.darkened(0.12 * (k % 2)))


## A flat serrated blade standing on `base`, `len` long along z, `w` thick, its point at base + tip.
static func _blade(st: SurfaceTool, base: Vector3, len: float, w: float, tip: Vector3, col: Color) -> void:
	var f := base + Vector3(0, 0, -len * 0.5)
	var b := base + Vector3(0, 0, len * 0.5)
	var l := base + Vector3(-w * 0.5, 0, 0)
	var r := base + Vector3(w * 0.5, 0, 0)
	var t := base + tip
	_tri(st, f, l, t, Vector3(-1, 0, -0.3), col)
	_tri(st, l, b, t, Vector3(-1, 0, 0.3), col.darkened(0.15))
	_tri(st, f, r, t, Vector3(1, 0, -0.3), col)
	_tri(st, r, b, t, Vector3(1, 0, 0.3), col.darkened(0.15))


## Skin between successive profiles (same point count), facing away from `centre`. `inset`
## pulls the skin toward the centre (a negative inset: a lining just inside).
static func _loft(st: SurfaceTool, secs: Array, cols: Array, centre: Vector3, inset: float) -> void:
	for i in secs.size() - 1:
		var s0: Array = secs[i]
		var s1: Array = secs[i + 1]
		for j in s0.size() - 1:
			var col: Color = cols[(i + j) % cols.size()]
			var q := [s0[j], s0[j + 1], s1[j + 1], s1[j]]
			if inset != 0.0:
				for k in 4:
					q[k] = q[k] + (centre - q[k]).normalized() * -inset
			var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
			var out: Vector3 = (mid - centre) * (1.0 if inset >= 0.0 else -1.0)
			_tri(st, q[0], q[1], q[2], out, col)
			_tri(st, q[0], q[2], q[3], out, col)


## One triangle, wound to face `out` (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color) -> void:
	_tri_c(st, a, b, c, out, [col, col, col])


## One triangle with a colour per corner.
static func _tri_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, cols: Array) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	var order := [0, 2, 1] if n.dot(out) > 0.0 else [0, 1, 2]
	var vs := [a, b, c]
	for k in order:
		st.set_color(cols[k])
		st.set_uv(Vector2(_part.x, _surf))
		st.add_vertex(vs[k])
	if _rec:
		_tags.append(_grp)
		_tags.append(_grp)
		_tags.append(_grp)


## The part the triangles (and boxes) being built belong to, in UV.x, for the swarm shader: the
## Destroyer's gallop (0 the body, 1 a foreleg, 2 a hind leg, each swinging about its own
## shoulder or hip), the Tank-class and Grappler-class rigs (see tank(), grappler()).
static var _part := Vector2.ZERO
## The surface the triangles being built are made of, in UV.y, for the swarm shader's detail
## texture (assets/beta/beta_detail.png): SURF_CHITIN plates (grain, pits, worn scuffs; the default),
## SURF_SKIN fleshy parts (mottled, veined, pores), SURF_RIDGE ridged shell (bands across it),
## SURF_ROCK cracked plates (as the Destroyer's armour, which vertex alpha 0.5 marks anyway),
## SURF_PLAIN none (teeth, eyes: kept clean).
const SURF_CHITIN := 0.0
const SURF_SKIN := 1.0
const SURF_RIDGE := 2.0
const SURF_ROCK := 3.0
const SURF_PLAIN := 4.0
## The human features (swarm.gdshader's new look shades them as human anatomy; the old look draws
## them plain): teeth, gums, lips, and the kind's own skin with human pores and creases.
const SURF_TOOTH := 5.0
const SURF_GUM := 6.0
const SURF_LIP := 7.0
const SURF_HUMAN := 8.0
static var _surf := SURF_CHITIN
## Corpse variants: the damage group the triangles being built belong to (a limb, the head...),
## recorded per vertex into _tags while _rec is on (corpse builds only: the live meshes carry
## nothing extra). Set in the builders; 0 = ungrouped. (The Tank-class's corpses are its own:
## tank_dead, _tank_corpse.)
static var _grp := 0
static var _rec := false
static var _tags := PackedInt32Array()


## The Laser-class v2 (2026-10-12, rebuilt from scratch after the Developer's chosen reference
## docs/art/beta/refs/laser_ref_dev.png): modelled, rigged and animated in Blender
## (tools/blender/laser_v2.py, laser_v2_anim.py; the .blend in docs/art/beta/blender/laser_v2.blend),
## baked to a VAT pack and imported (tools/vat_import.gd) as assets/beta/vat/laser_mesh.res / _pos /
## _nrm / _albedo, corpses laser_dead1..4_mesh.res. Two huge lidded eyes (slit pupils) in fleshy pods
## on top, a ridged two-lobed trunk hanging between them, glossy pale sac clusters on both flanks,
## bulb-tipped tendrils radiating out, a dark-red ribbed underbelly, two long thin human legs on
## red-clawed feet; pale mint, red veins, wet (a baked 1024 texture: tank_tex, laser_v2 in the
## shader). ~3.6 m to the top of the pods (Tank-class size). UV (part, surface: 4 the eyes, glassy),
## UV2 (VAT column, 1), CUSTOM0 (texture u, v, 0, vertex-colour flag). Its cycles (swarm.gdshader's
## LV_*: idle, walk, fire, death) are picked in the shader from each instance's state (Swarm._laser_anim:
## INSTANCE_CUSTOM.z walking speed, x the firing code); --laser-vat=off: the plain rig-0 leg swing on
## the same mesh. Its LODs (mid ~515, low ~106 triangles) are index lists on the mesh (MeshLod.with_mid).
static func laser_v2_on() -> bool:
	return not old_look() and not Vat.fetch("laser").is_empty()


static func laser_vat_on() -> bool:
	return laser_v2_on() and not OS.get_cmdline_user_args().has("--laser-vat=off")


## The v2's legs swing below this (the rig-0 fallback, --laser-vat=off).
const LASER2_LEG := 1.3


## Everything a swarm-shader material drawing the Laser-class needs for the v2 mesh. Nothing for the old look.
static func laser_setup(m: ShaderMaterial) -> void:
	if not laser_v2_on():
		return
	var v := Vat.fetch("laser")
	m.set_shader_parameter("laser_v2", 1.0)
	m.set_shader_parameter("tank_tex", load("res://assets/beta/vat/laser_albedo.res"))
	m.set_shader_parameter("leg_height", LASER2_LEG)
	if laser_vat_on():
		Vat.apply(m, v)
		var walk := Vat.cycle_info(v, "walk")
		if not walk.is_empty():
			m.set_shader_parameter("laser_stride", float(walk.get("stride", 1.1)))


const L3_FAR := "res://assets/beta/vat/laser_far_mesh.res"


## The far stand-in (past the swarm's mid node): the body, the two pods with their eyes as bright
## pale discs in front (what the player hunts: they stay readable to the horizon), the legs. 72 triangles.
static func laser_far() -> ArrayMesh:
	if not laser_v2_on():
		return block(Vector3(2.0, 3.0, 2.0), Color(0.8, 0.6, 0.66))
	if ResourceLoader.exists(L3_FAR):
		return load(L3_FAR)  # (v3: its own silhouette cut down in Blender, tools/blender/laser_v3.py far)
	var st := _begin()
	_part = Vector2.ZERO
	_surf = SURF_SKIN
	_cube(st, Vector3(0, 2.05, 0.0), Vector3(1.9, 1.2, 0.8), Color(0.62, 0.74, 0.64))
	_cube(st, Vector3(0, 0.8, -0.18), Vector3(0.7, 1.5, 0.22), Color(0.6, 0.72, 0.6))
	for side in [-1.0, 1.0]:
		_cube(st, Vector3(side * 0.46, 3.14, 0.05), Vector3(0.9, 0.9, 0.85), Color(0.66, 0.78, 0.68))
		_surf = SURF_PLAIN
		_cube(st, Vector3(side * 0.47, 3.14, -0.45), Vector3(0.62, 0.62, 0.1), Color(0.9, 0.9, 0.85))
		_surf = SURF_SKIN
	_surf = SURF_CHITIN
	return _end(st)


## Laser-class (docs/art/concept/laserclass-ref.png; 2026-10-12 overhaul: soft, creased flesh
## instead of boxes): 3 m. Green and hairy, a stubby upright body of sagging, creased skin, topped
## by two huge bulbous eyes side by side (the key target: kept big, white and readable, a dark
## pupil each, the right one a little the bigger), a red underside, thin legs.
## (The v2 above replaces it when its resources are in: laser_v1 is the fallback.)
static func laser() -> ArrayMesh:
	if old_look():
		return _OLD.laser()
	if laser_v2_on():
		return Vat.fetch("laser")["mesh"]
	return laser_v1()


static func laser_v1() -> ArrayMesh:
	var st := _begin()
	var green := Color(0.42, 0.7, 0.52)
	var green2 := Color(0.3, 0.55, 0.4)
	var crease := Color(0.2, 0.36, 0.27)
	var fur := Color(0.78, 0.9, 0.82)
	var red := Color(0.6, 0.1, 0.12)
	var eye := Color(0.86, 0.9, 0.88)
	var pupil := Color(0.04, 0.04, 0.06)
	# The stubby body: soft creased skin, sagging, pale fur tufts sticking out of it.
	_grp = L_BODY
	_surf = SURF_SKIN
	_surf = SURF_HUMAN  # (sagging, creased like human skin)
	_d_lobe(st, Vector3(0, 1.72, 0.05), Vector3(0.7, 0.8, 0.6), Basis(Vector3.UP, 0.2), 6, 601, [green, green2, green, green.lerp(crease, 0.4)], 3, crease, crease)
	_d_lobe(st, Vector3(0.28, 1.38, -0.18), Vector3(0.36, 0.3, 0.32), Basis(), 5, 603, [green2, green], 2, crease, crease)  # a sagging fold
	_surf = SURF_SKIN
	for p in [Vector3(-0.62, 1.95, -0.25), Vector3(0.62, 1.6, -0.2), Vector3(-0.55, 1.4, 0.3),
			Vector3(0.6, 2.1, 0.35), Vector3(0.2, 2.15, -0.6), Vector3(-0.25, 1.55, -0.62)]:
		var out: Vector3 = (p - Vector3(0, 1.75, 0.05)).normalized()
		_spike_open(st, p - out * 0.1, p + out * 0.35 + Vector3(0, 0.08, 0), 0.32, fur)
	# Red underside.
	_grp = L_UNDER
	_d_lobe(st, Vector3(0, 1.02, 0.0), Vector3(0.5, 0.24, 0.42), Basis(), 5, 605, [red, red.darkened(0.2)], 2, red.darkened(0.5), red.darkened(0.3))
	# Head with the two huge bulging eyes.
	_grp = L_HEAD
	_d_lobe(st, Vector3(0, 2.48, 0.1), Vector3(0.74, 0.26, 0.48), Basis(), 6, 607, [green, green2], 2, crease, crease)
	for side in [-1.0, 1.0]:
		_grp = L_EYE_L if side < 0.0 else L_EYE_R
		var k: float = 1.0 if side < 0.0 else 1.06
		var c := Vector3(side * 0.46, 2.55, -0.2)
		_d_lobe(st, c + Vector3(0, 0, 0.06), Vector3(0.52, 0.51, 0.48) * k, Basis(), 6, 610 + int(side), [green2, green], 2, crease, crease)  # the lids
		_surf = SURF_PLAIN
		_d_lobe(st, c + Vector3(0, 0.02, -0.08), Vector3(0.47, 0.46, 0.44) * k, Basis(), 6, 612 + int(side), [eye], 3, eye.darkened(0.3), eye.darkened(0.12))
		var pc := c + Vector3(side * -0.06, 0.0, -0.08 - 0.46 * k)
		var ring: Array = []
		for j in 6:
			var a := TAU * j / 6.0
			ring.append(pc + Vector3(cos(a) * 0.26, sin(a) * 0.27, 0.05) * k)
		for j in 6:
			_tri(st, pc - Vector3(0, 0, 0.015), ring[j], ring[(j + 1) % 6], Vector3.FORWARD, pupil)
		var hl := pc + Vector3(side * -0.09, 0.1, -0.03) * k
		_quad(st, hl + Vector3(-0.05, 0.05, 0), hl + Vector3(0.05, 0.05, 0), hl + Vector3(0.05, -0.05, 0), hl + Vector3(-0.05, -0.05, 0), Vector3.FORWARD, Color(1, 1, 1))
		_surf = SURF_SKIN
		# Long stray hairs.
		_grp = L_HAIR
		_spike_open(st, Vector3(side * 0.62, 1.8, 0.0), Vector3(side * 1.4, 2.35, 0.0), 0.06, fur)
		_spike_open(st, Vector3(side * 0.62, 1.5, 0.2), Vector3(side * 1.35, 1.2, 0.25), 0.06, fur)
		# Little arms and thin legs.
		_grp = L_ARM
		_tube(st, [Vector3(side * 0.6, 1.9, -0.3), Vector3(side * 0.7, 1.3, -0.5)], [0.08, 0.06], 4, [green, green2], 1.0, false)
		_grp = L_LEG_L if side < 0.0 else L_LEG_R
		_tube(st, [Vector3(side * 0.3, 1.0, 0.0), Vector3(side * 0.42, 0.5, -0.12), Vector3(side * 0.4, 0.08, 0.0)], [0.1, 0.09, 0.07], 4, [green, green2], 1.0, false)
		_surf = SURF_CHITIN
		_d_lobe(st, Vector3(side * 0.4, 0.08, -0.1), Vector3(0.14, 0.08, 0.2), Basis(), 4, 620 + int(side), [green2], 2, crease, crease)
		_surf = SURF_SKIN
	_grp = 0
	_surf = SURF_CHITIN
	return _end(st)


static func block(size: Vector3, col: Color) -> ArrayMesh:
	var st := _begin()
	_cube(st, Vector3(0, size.y * 0.5, 0), size, col)
	return _end(st)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


## A box spanning from a to b, t thick.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
	_cube_xf(st, Transform3D(Basis.looking_at(d, up), (a + b) * 0.5), Vector3(t, t, d.length() + t * 0.5), col)


## A box with its own rotation and position.
static func _cube_xf(st: SurfaceTool, xf: Transform3D, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var corners := []
	for i in 8:
		corners.append(xf * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var faces := [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5]]
	st.set_color(col)
	st.set_uv(Vector2(_part.x, _surf))
	for f in faces:
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.add_vertex(corners[idx])
	if _rec:
		for i in 36:
			_tags.append(_grp)


static func _cube(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var uu: Vector3 = f[1] * h
		var vv: Vector3 = f[2] * h
		var o := c + n * h
		var quad := [o - uu - vv, o + uu - vv, o + uu + vv, o - uu + vv]
		st.set_color(col)
		st.set_uv(Vector2(_part.x, _surf))
		for idx in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(quad[idx])
	if _rec:
		for i in 36:
			_tags.append(_grp)


static func soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


# --- Corpse variants -------------------------------------------------------------------------
# (See the header. The Tank-class's own variants slot in beside these: tank_dead(v) on the same
# _corpse_build, a "tank" entry in CORPSE_VARIANT_N / corpse_variant.)

## Damage groups (_grp) of each kind's parts, set in the live builders.
const W_LOWER := 1  # Soldier-class: the round lower body
const W_TORSO := 2
const W_NECK := 3
const W_HEAD := 4
const W_ARM_L := 5  # (+1: its forearm and hand)
const W_ARM_R := 7
const G_BELLY := 1  # Grappler-class
const G_CHEST := 2
const G_BACK := 3  # the carapace over the shoulders
const G_RIBS := 4
const G_HEAD := 5  # the neck and the all-mouth head
const G_SPIKES := 6
const G_ARM_L := 7  # (+1: its rock club)
const G_ARM_R := 9
const G_LEG_L := 11  # (+k: leg k, front to back)
const G_LEG_R := 14
const G_ABDOMEN := 17  # the segmented abdomen behind
const G_OVI_GRP := 18  # the ovipositor on its end
const D_BODY := 1  # Destroyer-class: the body tube and its keel
const D_FRILL := 2
const D_SPINE := 3
const D_FACES := 4
const D_LEG := 10  # + leg * 2 + side (0: -x, 1: +x): 10 / 11 the forelegs, 12 / 13 the hind legs
const L_BODY := 1  # Laser-class
const L_UNDER := 2
const L_HEAD := 3
const L_EYE_L := 4
const L_EYE_R := 5
const L_HAIR := 6
const L_ARM := 7
const L_LEG_L := 8
const L_LEG_R := 9

## How many corpse variants each of these kinds has (Swarm.CORPSE_MESHES).
const CORPSE_VARIANT_N := {"warrior": 4, "grappler": 5, "destroyer": 5, "laser": 4}  # (grappler / destroyer 4: the sword's gouges)

## Vertex alpha of exposed bone and tissue: the swarm shader keeps it pale on a corpse (the rest
## of a corpse is darkened and bloodied).
const CORPSE_WOUND_A := 0.2
const _BONE := Color(0.95, 0.92, 0.84, CORPSE_WOUND_A)
const _BONE_DARK := Color(0.78, 0.72, 0.62, CORPSE_WOUND_A)
const _TISSUE := Color(0.93, 0.74, 0.72, CORPSE_WOUND_A)
const _TISSUE2 := Color(0.8, 0.52, 0.52, CORPSE_WOUND_A)
const _RAW := Color(0.6, 0.07, 0.09, CORPSE_WOUND_A)
const _PIT := Color(0.16, 0.01, 0.02, CORPSE_WOUND_A)
const _CHITIN_RIB := Color(0.86, 0.82, 0.64, CORPSE_WOUND_A)
## Grafted tissue: the BETA look built from useful biological parts bolted onto one another, and
## where one is torn off the tissue at the join doesn't match its neighbour: a sickly olive and a
## yellow fatty one, beside the raw red.
const _GRAFT := Color(0.5, 0.56, 0.36, CORPSE_WOUND_A)
const _GRAFT2 := Color(0.82, 0.74, 0.46, CORPSE_WOUND_A)


## The far stand-in for a kind's corpses: a flat slab or two, a few dozen triangles.
static func corpse_far(kind: String) -> ArrayMesh:
	if old_look():
		return _OLD.corpse_far(kind)
	if kind == "warrior" and soldier_old():
		return _OLD.corpse_far(kind)
	var st := _begin()
	match kind:
		"warrior":
			if soldier_v2_on():
				# (the v2: the deflated lobes slumped, the dome down in front)
				_cube(st, Vector3(0, 0.35, 0.3), Vector3(2.6, 0.7, 2.6), Color(0.78, 0.58, 0.58))
				_cube(st, Vector3(0.3, 0.15, -1.2), Vector3(1.1, 0.3, 0.8), Color(0.88, 0.8, 0.74))
				return _end(st)
			_cube(st, Vector3(0, 0.25, 0.0), Vector3(2.0, 0.5, 2.2), Color(0.6, 0.52, 0.62))
			_cube(st, Vector3(0, 0.12, -1.3), Vector3(1.0, 0.24, 1.0), Color(0.7, 0.64, 0.72))
		"grappler":
			if grappler_v2_on():
				# (the v3: pale body slumped, the black pincers out in front)
				_cube(st, Vector3(0, 1.4, 2.4), Vector3(10.0, 2.8, 10.0), Color(0.8, 0.74, 0.68))
				_cube(st, Vector3(0, 2.6, 2.0), Vector3(8.0, 0.8, 8.0), Color(0.88, 0.83, 0.76))
				_cube(st, Vector3(0, 0.4, 2.0), Vector3(17.0, 0.8, 16.0), Color(0.6, 0.55, 0.5))
				_cube(st, Vector3(0, 0.9, -6.4), Vector3(15.0, 1.8, 5.0), Color(0.13, 0.16, 0.18))
				return _end(st)
			_cube(st, Vector3(0, 1.1, 0.6), Vector3(9.0, 2.2, 6.5), Color(0.62, 0.5, 0.4))
			_cube(st, Vector3(0, 0.4, 0.0), Vector3(17.0, 0.8, 9.0), Color(0.5, 0.4, 0.34))
			_cube(st, Vector3(0, 0.8, -7.5), Vector3(10.0, 1.6, 4.0), _ROCK)
		"destroyer":
			_cube(st, Vector3(0, 1.4, 2.0), Vector3(15.0, 2.8, 26.0), _D_OCHRE[1])
			_cube(st, Vector3(0, 0.5, 0.0), Vector3(30.0, 1.0, 12.0), _D_OCHRE[3])
			_cube_xf(st, Transform3D(Basis(Vector3.RIGHT, 0.95), Vector3(0, 3.4, -12.0)), Vector3(22.0, 1.2, 8.0), _D_BRUISE)
		"laser":
			if laser_v2_on():
				# (the v2 lies on its back, the pods (dull eyes) toward its back)
				_cube(st, Vector3(0, 0.4, 0.6), Vector3(1.8, 0.8, 1.8), Color(0.5, 0.62, 0.52))
				_cube(st, Vector3(0, 0.45, 1.8), Vector3(1.6, 0.8, 0.8), Color(0.6, 0.66, 0.6))
				_cube(st, Vector3(0, 0.2, -0.8), Vector3(0.8, 0.4, 1.4), Color(0.55, 0.65, 0.55))
			else:
				_cube(st, Vector3(0, 0.35, 0.4), Vector3(1.4, 0.7, 2.0), Color(0.36, 0.52, 0.4))
	return _end(st)


## Every corpse variant mesh of a kind, built once (index = variant).
static func corpse_variants(kind: String) -> Array:
	var out := []
	for v in int(CORPSE_VARIANT_N.get(kind, 0)):
		out.append(corpse_variant(kind, v))
	return out


## One variant; v = -1: the intact corpse (laid out the same, nothing missing: tools compare).
static func corpse_variant(kind: String, v: int) -> ArrayMesh:
	if old_look():
		return _OLD.corpse_variant(kind, v)
	match kind:
		"warrior":
			return warrior_dead(v)
		"grappler":
			return grappler_dead(v)
		"destroyer":
			return destroyer_dead(v)
		"laser":
			return laser_dead(v)
	return null


## The live mesh `build` makes, with each vertex's damage group: [ArrayMesh, PackedInt32Array].
static func _tagged(build: Callable) -> Array:
	_rec = true
	_tags = PackedInt32Array()
	var m: ArrayMesh = build.call()
	_rec = false
	var t := _tags
	_tags = PackedInt32Array()
	return [m, t]


## While a corpse's wounds are built: live point (and its group) -> where it lies in the corpse.
static var _lay := Callable()


## A corpse from a tagged live mesh (_tagged), worked in the builder's own units (`scale`: what
## the builder scaled by at the end):
## 1. its triangles minus the ones `drop` (group, centre) says are gone (left out of the mesh);
## 2. plus `shell` (SurfaceTool): body geometry added in the live pose (a body's split halves,
##    torn plates; set _grp so it moves with its part);
## 3. every vertex moved by `pose` (point, group) -> point, then the whole grounded and squashed
##    to at most `height`;
## 4. plus `wounds` (SurfaceTool): bone, ribs, stumps, holes, built where they lie in the corpse
##    (_at / _dir map a live point onto it) at their own size, so bone pokes up out of the mush;
## and scaled back. Normals are generated; vertex colours and UV carry over.
static func _corpse_build(live: Array, scale: float, drop: Callable, shell: Callable, pose: Callable, height: float, wounds: Callable) -> ArrayMesh:
	var arr := (live[0] as ArrayMesh).surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var tags: PackedInt32Array = live[1]
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx != null and not (idx as PackedInt32Array).is_empty():
		var dv := PackedVector3Array()
		var dc := PackedColorArray()
		var du := PackedVector2Array()
		for i in idx:
			dv.append(vs[i])
			dc.append(cs[i])
			du.append(uvs[i])
		vs = dv
		cs = dc
		uvs = du
	assert(tags.size() == vs.size(), "corpse build: the groups recorded don't match the mesh")
	var st := _begin()
	_rec = true
	_tags = PackedInt32Array()
	var inv := 1.0 / scale
	for i in range(0, vs.size(), 3):
		var g := tags[i]
		if drop.call(g, (vs[i] + vs[i + 1] + vs[i + 2]) * (inv / 3.0)):
			continue
		for k in 3:
			st.set_color(cs[i + k])
			st.set_uv(uvs[i + k])
			st.add_vertex(vs[i + k] * inv)
			_tags.append(g)
	_part = Vector2.ZERO
	shell.call(st)
	var tg := _tags
	var lo := INF
	var hi := -INF
	var arrs := st.commit_to_arrays()
	var pv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	for i in pv.size():
		var p: Vector3 = pose.call(pv[i], tg[i])
		pv[i] = p
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var k := minf(1.0, height / maxf(hi - lo, 0.001))
	var sink := height * 0.04
	# The laid-out body, then the wounds built straight into it.
	var st2 := _begin()
	var pc: PackedColorArray = arrs[Mesh.ARRAY_COLOR]
	var pu: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV]
	for i in pv.size():
		st2.set_color(pc[i])
		st2.set_uv(pu[i])
		st2.add_vertex(Vector3(pv[i].x, (pv[i].y - lo) * k - sink, pv[i].z))
	_lay = func(p: Vector3, g: int) -> Vector3:
		var q: Vector3 = pose.call(p, g)
		q.y = (q.y - lo) * k - sink
		return q
	_tags = PackedInt32Array()
	wounds.call(st2)
	_lay = Callable()
	_rec = false
	_tags = PackedInt32Array()
	_grp = 0
	var out := st2.commit_to_arrays()
	var ov: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	for i in ov.size():
		ov[i] *= scale
	out[Mesh.ARRAY_VERTEX] = ov
	var st3 := SurfaceTool.new()
	st3.create_from_arrays(out)
	st3.generate_normals()
	return st3.commit()


## Where the live point p (of group g) lies in the corpse being built (wounds only).
static func _at(p: Vector3, g: int) -> Vector3:
	return _lay.call(p, g)


## The direction d at the live point p (group g) in the corpse, tipped `up` toward the sky (so
## bone sticks up out of a flattened body rather than lying in it).
static func _dir(p: Vector3, d: Vector3, g: int, up := 0.5) -> Vector3:
	var q := _at(p + d.normalized() * 0.2, g) - _at(p, g)
	q.y = maxf(q.y, 0.0)
	return (q.normalized() + Vector3(0, up, 0)).normalized()


## p turned by `ang` about `axis` through `pivot`.
static func _rot(p: Vector3, pivot: Vector3, axis: Vector3, ang: float) -> Vector3:
	return pivot + (p - pivot).rotated(axis, ang)


## Bent down onto the ground outside the body's footprint (the half-extents `half` round `c`
## in x / z): whatever stuck out past it slumps toward `floor`, the further the more.
static func _droop(p: Vector3, c: Vector3, half: Vector2, reach: float, floor: float) -> Vector3:
	var ox := maxf(absf(p.x - c.x) - half.x, 0.0)
	var oz := maxf(absf(p.z - c.z) - half.y, 0.0)
	var t := clampf(maxf(ox, oz) / reach, 0.0, 1.0)
	p.y = lerpf(p.y, floor + (p.y - floor) * 0.3, t)
	return p


## Crumpled: every corner pushed about by a hash of where it is (shared corners move together,
## so nothing tears open): `amt` across, and its height over `base` squashed by 0.5..1.
static func _crumple(p: Vector3, amt: float, base: float, sd: int) -> Vector3:
	var q := Vector3i(roundi(p.x * 50.0), roundi(p.y * 50.0), roundi(p.z * 50.0))
	var n := q.x * 73856093 ^ q.y * 19349663 ^ q.z * 83492791 ^ sd * 2654435
	var hx := _hash(n % 1000003) - 0.5
	var hz := _hash((n / 7) % 1000003) - 0.5
	var hy := _hash((n / 13) % 1000003)
	return Vector3(p.x + hx * amt, base + (p.y - base) * (0.5 + 0.5 * hy), p.z + hz * amt)


## A ragged stump where a part was torn away (`at`, `d`: where and which way, in the corpse): a
## mound of torn raw flesh, pale tissue inside it, a splintered bone sticking out (bone: its
## length; 0 for none).
static func _stump(st: SurfaceTool, at: Vector3, d: Vector3, r: float, bone: float) -> void:
	var sd := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	# (the join of a grafted part: raw red and mismatched graft tissue round the break)
	_mound(st, at - d * r * 0.4, at + d * r * 0.7, r * 2.2, _RAW, _TISSUE, _GRAFT if absf(at.x + at.z) * 7.0 - floorf(absf(at.x + at.z) * 7.0) < 0.5 else _GRAFT2)
	if bone > 0.0:
		_bar(st, at - d * r * 0.3, at + d * bone, r * 0.42, _BONE)
		_spike(st, at + d * bone * 0.9, at + d * bone * 1.25 + sd * bone * 0.15, r * 0.36, _BONE_DARK)  # the splintered end


## A low four-sided mound from a square base (w across) to a point: raw red at the base shading
## to `top` at the point (torn flesh round pale tissue); `alt` (if given) at every other corner
## (patchy, mismatched tissue). 4 triangles: no base.
static func _mound(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color, top: Color, alt := Color(0, 0, 0, 0)) -> void:
	var ax := (tip - base).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		var cb := alt if alt.a > 0.0 else col.darkened(0.2)
		_tri_c(st, a, b, tip, (a + b) * 0.5 - base, [col if k % 2 == 0 else cb, cb if k % 2 == 0 else col, top])


## A three-sided bar (6 triangles, no caps) from a to b, w across.
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK).normalized()
	var v := u.cross(ax)
	var ca := []
	for k in 3:
		var ang := TAU * k / 3.0
		ca.append((u * cos(ang) + v * sin(ang)) * w * 0.5)
	for k in 3:
		var p: Vector3 = ca[k]
		var q: Vector3 = ca[(k + 1) % 3]
		var o := (p + q) * 0.5
		_tri(st, a + p, a + q, b + q, o, col.darkened(0.1 * k))
		_tri(st, a + p, b + q, b + p, o, col.darkened(0.1 * k))


## Broken ribs standing up out of a split-open body (in the corpse): n pairs along the spine a..b,
## each from the side (half-width w along `across`) curving up (h) and in, snapped off short of
## meeting. 12 triangles a rib.
static func _ribs(st: SurfaceTool, a: Vector3, b: Vector3, across: Vector3, w: float, h: float, n: int, t: float, col: Color, sd: int) -> void:
	for i in n:
		var c := a.lerp(b, (i + 0.5) / n)
		for s in [-1.0, 1.0]:
			var r := _hash(sd * 31 + i * 7 + int(s + 1.0))
			if r < 0.12:
				continue  # (shot away)
			var base: Vector3 = c + across * s * w
			var bend: Vector3 = c + across * s * w * (1.05 + 0.2 * r) + Vector3.UP * h * (0.55 + 0.25 * r)
			var tip: Vector3 = c + across * s * w * (0.25 + 0.4 * r) + Vector3.UP * h * (0.85 + 0.35 * r) + (b - a).normalized() * (r - 0.5) * w * 0.3
			_bar(st, base, bend, t, col)
			_spike(st, bend, tip, t * 1.2, col if r > 0.45 else _BONE)


## A torn hole or bullet wound on a surface facing `nrm` (in the corpse): a ragged raw red rim
## round a dark pit, r across. 5 triangles.
static func _hole(st: SurfaceTool, at: Vector3, nrm: Vector3, r: float, sd: int) -> void:
	var u := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.BACK).normalized()
	var v := u.cross(nrm)
	var ring := []
	for k in 5:
		var ang := TAU * (k + 0.4 * _hash(sd + k)) / 5.0
		ring.append(at + (u * cos(ang) + v * sin(ang)) * r * (0.6 + 0.6 * _hash(sd * 3 + k)) + nrm * r * 0.12)
	for k in 5:
		_tri_c(st, at - nrm * r * 0.2, ring[k], ring[(k + 1) % 5], nrm, [_PIT, _RAW, _RAW])


## n holes scattered over a part (live box centre c, half-extents half, group g), on top of it
## in the corpse.
static func _holes(st: SurfaceTool, c: Vector3, half: Vector3, g: int, r: float, n: int, sd: int) -> void:
	for i in n:
		var p := c + Vector3((_hash(sd + i * 13) - 0.5) * 2.0 * half.x, half.y, (_hash(sd + i * 29 + 5) - 0.5) * 2.0 * half.z)
		_hole(st, _at(p, g), Vector3.UP, r * (0.7 + 0.6 * _hash(sd + i * 7)), sd + i * 17)


## One half of a body split open (live pose): the shell (`col`) as a box tipped outward by `ang`
## about its inner bottom edge, its cut face lined with pale tissue.
static func _half(st: SurfaceTool, c: Vector3, size: Vector3, side: float, ang: float, col: Color) -> void:
	var pivot := Vector3(c.x - side * size.x * 0.5, c.y - size.y * 0.5, c.z)
	var b := Basis(Vector3.BACK, -side * ang)
	_cube_xf(st, Transform3D(b, pivot + b * (c - pivot)), size, col)
	# The cut face: one quad just proud of the box's inner side.
	var lc := c + Vector3(-side * size.x * 0.52, 0, 0)
	var hy := size.y * 0.45
	var hz := size.z * 0.46
	var q := []
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		q.append(pivot + b * (lc + Vector3(0, k.x * hy, k.y * hz) - pivot))
	var o := b * Vector3(-side, 0, 0)
	_tri(st, q[0], q[1], q[2], o, _TISSUE)
	_tri(st, q[0], q[2], q[3], o, _GRAFT2)  # (two tissues that don't match: a graft's join)


## A flat level quad (2 triangles) at c, size x by z, facing up: an opened body's pale floor.
## A sword's gouge carved into a corpse (the Developer 2026-10-17: "grapplers with deep carved open gouges in
## their body, destroyer the same on its rear and side"). e = [group, a, b, out, width, depth] in rest space:
## the cut runs a -> b across group's surface facing `out`. _gouge_cut (the corpse's drop) takes the hide
## off along it; this lines the opening: pale cut meat walls down from the rim to a dark raw floor `depth`
## in, lumps of tissue and a broken rib's end in it. Each sample: the group's rest vertex furthest out along
## `out` near the line, laid where it lies in the corpse (_at).
static func _gouge(st: SurfaceTool, vat: Dictionary, e: Array) -> void:
	var g := int(e[0])
	var a: Vector3 = e[1]
	var b: Vector3 = e[2]
	var o := (e[3] as Vector3).normalized()
	var w := float(e[4])
	var depth := float(e[5])
	var mesh: ArrayMesh = vat["mesh"]
	var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var groups: PackedInt32Array = mesh.get_meta("vat_groups")
	var across := (b - a).cross(o).normalized()
	var pts: Array = []
	var n := 14
	for i in n + 1:
		var c := a.lerp(b, float(i) / n)
		var best := -1
		var bd := -INF
		for j in rest.size():
			if groups[j] != g:
				continue
			var d := rest[j] - c
			if (d - o * d.dot(o)).length() > w:
				continue
			if d.dot(o) > bd:
				bd = d.dot(o)
				best = j
		if best >= 0:
			# (on the line itself, at that vertex's height out along `out`: no zig-zag)
			pts.append(c + o * (rest[best] - c).dot(o))
	if pts.size() < 2:
		return
	var rim_l: Array = []
	var rim_r: Array = []
	var fl_l: Array = []
	var fl_r: Array = []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var wob := 1.0 + 0.25 * (_hash(i * 7 + int(w * 10.0)) - 0.5)
		var dp := depth * (0.35 + 0.65 * sin(PI * float(i) / float(pts.size() - 1)))  # (deepest in the middle, shallow at its ends)
		rim_l.append(_at(p - across * w * 0.62 * wob, g))
		rim_r.append(_at(p + across * w * 0.62 * wob, g))
		fl_l.append(_at(p - across * w * 0.3 - o * dp, g))
		fl_r.append(_at(p + across * w * 0.3 - o * dp, g))
	for i in pts.size() - 1:
		var up := _dir(pts[i], o, g, 0.0)
		var raw := _RAW if i % 2 == 0 else _PIT
		# the floor
		_tri(st, fl_l[i], fl_r[i], fl_r[i + 1], up, raw)
		_tri(st, fl_l[i], fl_r[i + 1], fl_l[i + 1], up, raw)
		# the walls: the pale cut meat and fat at the rim, raw toward the floor
		var sd := ((rim_r[i] as Vector3) - (rim_l[i] as Vector3)).normalized()
		_tri_c(st, rim_l[i], fl_l[i], fl_l[i + 1], sd, [_TISSUE, _RAW, _RAW])
		_tri_c(st, rim_l[i], fl_l[i + 1], rim_l[i + 1], sd, [_TISSUE, _RAW, _TISSUE2])
		_tri_c(st, rim_r[i], fl_r[i], fl_r[i + 1], -sd, [_TISSUE2, _RAW, _RAW])
		_tri_c(st, rim_r[i], fl_r[i + 1], rim_r[i + 1], -sd, [_TISSUE2, _RAW, _TISSUE])
		if i % 4 == 2:
			var m0: Vector3 = ((fl_l[i] as Vector3) + (fl_r[i] as Vector3)) * 0.5
			_mound(st, m0, m0 + up * depth * 0.5, w * 0.35, _RAW, _TISSUE2, _GRAFT)
		if i % 5 == 3:
			var m1: Vector3 = ((fl_l[i] as Vector3) + (fl_r[i] as Vector3)) * 0.5
			_spike(st, m1, m1 + up * depth * 0.9 + sd * w * 0.2, w * 0.12, _BONE)


## Is the rest point c (a triangle's centre, group g) in one of the gouges' openings (the hide cut off)?
static func _gouge_cut(gs: Array, g: int, c: Vector3) -> bool:
	for e in gs:
		if int(e[0]) != g:
			continue
		var a: Vector3 = e[1]
		var b: Vector3 = e[2]
		var o := (e[3] as Vector3).normalized()
		var a2 := a - o * a.dot(o)
		var b2 := b - o * b.dot(o)
		var c2 := c - o * c.dot(o)
		var k := clampf((c2 - a2).dot(b2 - a2) / maxf((b2 - a2).length_squared(), 1e-6), 0.0, 1.0)
		if c2.distance_to(a2.lerp(b2, k)) < float(e[4]) * 0.55 and (c - a.lerp(b, k)).dot(o) > 0.0 and k > 0.02 and k < 0.98:
			return true
	return false


## The Grappler-class's sword gouges (corpse 4): two deep diagonal cuts down its front, two across its back
## plates (which face the sky as it lies).
static func _g_gouges(vat: Dictionary) -> Array:
	var bx := _group_box(vat, GV_BODY)
	var lo: Vector3 = bx[0]
	var hi: Vector3 = bx[1]
	var hh := hi.y - lo.y
	var zc := (lo.z + hi.z) * 0.5
	var pb := _group_box(vat, GV_PLATES)
	var plo: Vector3 = pb[0]
	var phi: Vector3 = pb[1]
	var pd := phi.z - plo.z
	return [[GV_BODY, Vector3(lo.x * 0.8, lo.y + 0.8 * hh, zc), Vector3(hi.x * 0.75, lo.y + 0.45 * hh, zc), Vector3(0, 0.25, -1), 1.8, 1.4],
		[GV_BODY, Vector3(lo.x * 0.65, lo.y + 0.6 * hh, zc), Vector3(hi.x * 0.8, lo.y + 0.28 * hh, zc), Vector3(0, 0.1, -1), 1.5, 1.2],
		[GV_PLATES, Vector3(plo.x * 0.8, phi.y, plo.z + 0.2 * pd), Vector3(phi.x * 0.75, phi.y, plo.z + 0.65 * pd), Vector3(0, 1, 0.1), 1.8, 1.4],
		[GV_PLATES, Vector3(plo.x * 0.65, phi.y, plo.z + 0.5 * pd), Vector3(phi.x * 0.6, phi.y, plo.z + 0.9 * pd), Vector3(0, 1, 0.2), 1.5, 1.2]]


## The Destroyer-class's (corpse 4): its soft flanks and rump behind the crest carved open, two deep gouges
## down each side and one across the rear.
static func _d_gouges(vat: Dictionary) -> Array:
	var bx := _group_box(vat, D_BODY)
	var lo: Vector3 = bx[0]
	var hi: Vector3 = bx[1]
	var hh := hi.y - lo.y
	var dd := hi.z - lo.z
	var out := []
	for s in [-1.0, 1.0]:
		out.append([D_BODY, Vector3(0, lo.y + 0.72 * hh, lo.z + 0.5 * dd), Vector3(0, lo.y + 0.35 * hh, lo.z + 0.78 * dd), Vector3(s, 0.25, 0.1), 2.6, 2.2])
		out.append([D_BODY, Vector3(0, lo.y + 0.8 * hh, lo.z + 0.66 * dd), Vector3(0, lo.y + 0.5 * hh, lo.z + 0.92 * dd), Vector3(s, 0.3, 0.2), 2.2, 1.8])
	out.append([D_BODY, Vector3(lo.x * 0.5, lo.y + 0.75 * hh, hi.z - 2.0), Vector3(hi.x * 0.55, lo.y + 0.45 * hh, hi.z - 2.0), Vector3(0, 0.35, 1), 2.6, 2.2])
	return out


## A group's rest bounding box in a VAT mesh: [min, max].
static func _group_box(vat: Dictionary, g: int) -> Array:
	var mesh: ArrayMesh = vat["mesh"]
	var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var groups: PackedInt32Array = mesh.get_meta("vat_groups")
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for j in rest.size():
		if groups[j] == g:
			lo = lo.min(rest[j])
			hi = hi.max(rest[j])
	return [lo, hi]


static func _floor(st: SurfaceTool, c: Vector3, sx: float, sz: float, col: Color) -> void:
	var a := c + Vector3(-sx * 0.5, 0, -sz * 0.5)
	var b := c + Vector3(sx * 0.5, 0, -sz * 0.5)
	var d := c + Vector3(-sx * 0.5, 0, sz * 0.5)
	var e := c + Vector3(sx * 0.5, 0, sz * 0.5)
	_tri(st, a, b, e, Vector3.UP, col)
	_tri(st, a, e, d, Vector3.UP, col)


## Warrior-class dead (warrior()): 0 riddled (the head shot off, a forearm gone, holes in the
## torso); 1 the torso burst open (spine and ribs out, the left arm gone); 2 blown apart (the head
## and both arms gone); 3 torn in two at the waist (the legs lying apart, an arm gone). Face down,
## sprawled, the long limbs flung out.
static func warrior_dead(v: int) -> ArrayMesh:
	if soldier_v2_on() and ResourceLoader.exists("res://assets/beta/vat/soldier_dead%d_mesh.res" % (v + 1)):
		# (the v2's: the death's last pose, parts blown off: tools/blender/soldier_v2_anim.py CORPSES;
		# 0 the dome shot off + a forearm, 1 the abdomen burst open through the front, 2 the head and
		# both arms and two legs, 3 an arm at the shoulder and a flank torn open)
		return load("res://assets/beta/vat/soldier_dead%d_mesh.res" % (v + 1))
	if old_look() or soldier_old():
		return _OLD.warrior_dead(v)
	var live := _tagged(warrior)
	var gone := {}
	match v:
		0:
			gone = {W_HEAD: 1, W_ARM_R + 1: 1}
		1:
			gone = {W_ARM_L: 1, W_ARM_L + 1: 1}
		2:
			gone = {W_HEAD: 1, W_ARM_L: 1, W_ARM_L + 1: 1, W_ARM_R: 1, W_ARM_R + 1: 1}
		3:
			gone = {W_ARM_R: 1, W_ARM_R + 1: 1}
	var drop := func(g: int, c: Vector3) -> bool:
		return gone.has(g) or (v == 1 and g == W_TORSO and c.y > 1.45 and c.z > -0.05)
	var shell := func(st: SurfaceTool) -> void:
		if v == 1:
			_grp = W_TORSO
			_floor(st, Vector3(0, 1.42, 0.08), 0.3, 0.5, _TISSUE2)  # the burst cavity's floor
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g >= W_ARM_L and g <= W_ARM_R + 1:
			# The arms flung out wide.
			var s := -1.0 if g < W_ARM_R else 1.0
			p = _rot(p, Vector3(s * 0.3, 1.74, -0.12), Vector3.BACK, s * 0.9)
		if g == W_LOWER:
			# The legs folded and splayed under it.
			var s := -1.0 if p.x < 0.0 else 1.0
			p.x += s * maxf(1.2 - p.y, 0.0) * 0.5
			p = _rot(p, Vector3(0, 1.25, 0.35), Vector3.RIGHT, -0.9)
			if v == 3:
				p += Vector3(-0.3, 0, 0.7)  # torn off: lying a step behind
				p = _rot(p, Vector3(0, 0, 0.9), Vector3.UP, -0.6)
			return _droop(p, Vector3(0, 0, 0.3), Vector2(0.6, 0.6), 0.6, 0.05)
		# The upper body pitched forward onto its face.
		p = _rot(p, Vector3(0, 1.25, 0.3), Vector3.RIGHT, -1.25)
		return _droop(p, Vector3(0, 0, -0.4), Vector2(0.7, 1.0), 0.8, 0.08)
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				var nk := Vector3(0, 2.36, -0.64)
				_stump(st, _at(nk, W_NECK), _dir(nk, Vector3(0, 0.2, -1), W_NECK), 0.09, 0.22)
				var el := Vector3(0.62, 1.22, -0.3)
				_stump(st, _at(el, W_ARM_R), _dir(el, Vector3(0, -0.6, -0.4), W_ARM_R), 0.06, 0.2)
				_holes(st, Vector3(0, 1.55, 0.1), Vector3(0.15, 0.2, 0.15), W_TORSO, 0.08, 3, 7)
			1:
				var a := _at(Vector3(0, 1.4, 0.25), W_TORSO)
				var b := _at(Vector3(0, 1.75, -0.12), W_TORSO)
				_bar(st, a + Vector3(0, 0.05, 0), b + Vector3(0, 0.05, 0), 0.06, _BONE)  # the spine
				_ribs(st, a.lerp(b, 0.2), a.lerp(b, 0.85), Vector3.RIGHT, 0.16, 0.24, 2, 0.04, _CHITIN_RIB, 5)
				var sh := Vector3(-0.3, 1.74, -0.12)
				_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(-1, -0.3, 0), W_TORSO), 0.07, 0.22)
			2:
				var nk := Vector3(0, 1.86, -0.14)
				_stump(st, _at(nk, W_NECK), _dir(nk, Vector3(0, 1, -0.3), W_NECK), 0.1, 0.25)
				for s in [-1.0, 1.0]:
					var sh := Vector3(s * 0.3, 1.74, -0.12)
					_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(s, -0.3, 0), W_TORSO), 0.08, 0.26)
				_holes(st, Vector3(0, 1.5, 0.15), Vector3(0.15, 0.2, 0.15), W_TORSO, 0.1, 2, 23)
			3:
				var sh := Vector3(0.3, 1.74, -0.12)
				_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(1, -0.3, 0), W_TORSO), 0.08, 0.22)
				var wa := Vector3(0, 1.32, 0.3)
				_stump(st, _at(wa, W_TORSO), _dir(wa, Vector3(0, -1, 0.3), W_TORSO, 0.2), 0.17, 0.3)  # the torso's torn end
				var top := _at(Vector3(0, 1.3, 0.32), W_LOWER)
				_stump(st, top, Vector3(0.1, 1, 0.35).normalized(), 0.2, 0.0)  # the pelvis torn open
	return _corpse_build(live, 1.0, drop, shell, pose, 2.5 * 0.3, wounds)


## Grappler-class dead (grappler()): 0 riddled (the carapace burst, ribs out, the right claw arm
## shot off); 1 split open down the middle (the right legs gone, the ovipositor torn off); 2 blown
## apart (both claw arms, three legs and the ovipositor gone); 3 the head blown off, the left claw
## arm gone, the carapace burst. All sprawled flat on its belly, the clubs and legs splayed out
## on the ground, the abdomen slumped behind.
static func grappler_dead(v: int) -> ArrayMesh:
	if grappler_v2_on():
		return _grappler_dead_v2(Vat.fetch("grappler"), v)
	var live := _tagged(grappler_v1)
	var gone := {}
	match v:
		0:
			gone = {G_BACK: 1, G_SPIKES: 1, G_ARM_R: 1, G_ARM_R + 1: 1}
		1:
			gone = {G_CHEST: 1, G_BACK: 1, G_SPIKES: 1, G_RIBS: 1, G_LEG_R: 1, G_LEG_R + 1: 1, G_LEG_R + 2: 1, G_OVI_GRP: 1}
		2:
			gone = {G_BACK: 1, G_SPIKES: 1, G_ARM_L: 1, G_ARM_L + 1: 1, G_ARM_R: 1, G_ARM_R + 1: 1, G_LEG_L: 1, G_LEG_L + 2: 1, G_LEG_R + 1: 1, G_OVI_GRP: 1}
		3:
			gone = {G_HEAD: 1, G_BACK: 1, G_ARM_L: 1, G_ARM_L + 1: 1}
	var skin := Color(0.86, 0.78, 0.62)
	var shell := func(st: SurfaceTool) -> void:
		if v == 0 or v == 2 or v == 3:
			# The carapace burst open: torn shell plates peeled back round a pale cavity.
			_grp = G_CHEST
			_floor(st, Vector3(0, 7.35, 0.6), 5.8, 4.2, _TISSUE2)
			for k in 4:
				var s := -1.0 if k % 2 == 0 else 1.0
				var z := -0.6 if k < 2 else 2.0
				var b := Basis(Vector3.BACK, -s * (1.1 + 0.25 * k)) * Basis(Vector3.RIGHT, (z - 0.7) * 0.25)
				_cube_xf(st, Transform3D(b, Vector3(s * 3.9, 7.6, z + 0.1)), Vector3(2.8, 0.35, 2.3), skin)
		elif v == 1:
			# Split down the middle: the two halves of the chest fallen apart, the inside open.
			_grp = G_CHEST
			for s in [-1.0, 1.0]:
				_half(st, Vector3(s * 2.1, 6.4, 0.6), Vector3(3.8, 3.6, 4.6), s, 1.0, skin)
			_floor(st, Vector3(0, 5.2, 0.6), 3.4, 4.6, _TISSUE2)
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g >= G_LEG_L and g <= G_LEG_R + 2:
			# The legs flung out flat to the sides.
			var s := -1.0 if g < G_LEG_R else 1.0
			p = _rot(p, Vector3(s * G_HIP_X, G_HIP_Y, p.z), Vector3.BACK, s * 1.25)
		elif g >= G_ARM_L and g <= G_ARM_R + 1:
			# The claw arms sprawled forward and out, the clubs lying on the ground.
			var s := -1.0 if g < G_ARM_R else 1.0
			p = _rot(p, Vector3(s * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z), Vector3.UP, s * 0.6)
			p = _rot(p, Vector3(s * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z), Vector3.RIGHT, 0.3)
		elif g == G_HEAD:
			# The neck and head flopped forward onto the ground.
			p = _rot(p, Vector3(0, 7.8, 0.2), Vector3.RIGHT, -1.45)
		elif g == G_ABDOMEN or g == G_OVI_GRP:
			# The abdomen slumped flat behind it, kinked off to one side, the tip curled.
			var k := clampf((p.z - G_ABD_Z) / 14.0, 0.0, 1.0)
			p.y = lerpf(p.y, p.y * 0.55 + 1.6, k)
			p = _rot(p, Vector3(0, p.y, G_ABD_Z), Vector3.UP, (0.35 if v % 2 == 0 else -0.4) * k)
			p = _crumple(p, 0.8, 2.0, 23 + v)
		elif g != G_SPIKES:
			p = _crumple(p, 1.8, 4.2, 11 + v)
		# The whole of it dropped onto its belly, burst and spread.
		p.y -= 4.1
		p.x *= 1.15
		p = _droop(p, Vector3(0, 0, 0.6), Vector2(3.8, 2.8), 3.0, 0.3)
		return p
	var wounds := func(st: SurfaceTool) -> void:
		if v == 0 or v == 2 or v == 3:
			# Chitin ribs standing up out of the burst carapace, the spine down its middle.
			var a := _at(Vector3(0, 7.4, -1.4), G_CHEST)
			var b := _at(Vector3(0, 7.4, 2.6), G_CHEST)
			_bar(st, a, b, 0.6, _BONE)
			_ribs(st, a.lerp(b, 0.05), a.lerp(b, 0.95), Vector3.RIGHT, 2.0, 1.9, 2 if v == 2 else 3, 0.4, _CHITIN_RIB, 3 + v)
		if v == 0:
			var sh := Vector3(3.8, 6.5, -0.7)
			_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(1, -0.6, -1.4), G_CHEST), 0.8, 2.6)
			_holes(st, Vector3(0, 5.9, 0.6), Vector3(3.2, 1.4, 2.2), G_CHEST, 0.6, 5, 31)
		elif v == 1:
			var a := _at(Vector3(0, 5.2, -1.8), G_BELLY)
			var b := _at(Vector3(0, 5.2, 3.0), G_BELLY)
			_bar(st, a + Vector3(0, 0.4, 0), b + Vector3(0, 0.4, 0), 0.7, _BONE)
			_ribs(st, a.lerp(b, 0.05), a.lerp(b, 0.95), Vector3.RIGHT, 1.5, 2.2, 4, 0.4, _CHITIN_RIB, 17)
			for k in 3:
				var hip := Vector3(G_HIP_X, G_HIP_Y, -1.1 + k * 2.0)
				_stump(st, _at(hip, G_BELLY), _dir(hip, Vector3(1, -0.3, 0), G_BELLY), 0.55, 1.8 if k != 1 else 0.0)
		elif v == 2:
			for s in [-1.0, 1.0]:
				var sh := Vector3(s * 3.9, 6.5, -0.8)
				_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(s, -0.6, -1.2), G_CHEST), 0.85, 2.4 if s > 0.0 else 1.4)
			_holes(st, Vector3(0, 7.6, 0.8), Vector3(2.4, 0.8, 1.8), G_BACK, 0.8, 4, 37)
			for e in [[-1.0, 0], [-1.0, 2], [1.0, 1]]:
				var hip := Vector3(float(e[0]) * G_HIP_X, G_HIP_Y, -1.1 + int(e[1]) * 2.0)
				_stump(st, _at(hip, G_BELLY), _dir(hip, Vector3(float(e[0]), -0.3, 0), G_BELLY), 0.55, 1.5)
		if v == 3:
			var nk := Vector3(0, 7.9, 0.1)
			_stump(st, _at(nk, G_CHEST), Vector3(0, 0.5, -1).normalized(), 0.9, 1.6)  # the neck
			var sh := Vector3(-3.8, 6.5, -0.7)
			_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(-1, -0.6, -1.4), G_CHEST), 0.8, 2.0)
		if v == 1 or v == 2:
			# The ovipositor torn off the end of the abdomen: a ragged wet stump.
			var ov: Vector3 = G_OVI[0]
			_stump(st, _at(ov, G_ABDOMEN), _dir(ov, Vector3(0, -0.45, 1), G_ABDOMEN), 0.9, 0.9)
	return _corpse_build(live, GRAPPLER_SCALE, func(g: int, _c: Vector3) -> bool: return gone.has(g), shell, pose, 12.0 * 0.3, wounds)


## Destroyer-class dead (destroyer()): 0 riddled (a corner of the frill sheared off, a foreleg
## gone); 1 the back split open, ribs standing out of the cavity, the tail gone (shot from
## behind: its bare back); 2 blown apart (a foreleg and a hind leg gone, the frill's top sheared,
## the tail gone); 3 the frill split, half of it gone, both hind legs gone. The body mushed flat,
## the legs splayed, the frill fallen back and tilted: the only thing still standing up.
static func destroyer_dead(v: int) -> ArrayMesh:
	var vat := destroyer_vat()
	if not vat.is_empty():
		var rh := _d_dead_rules_hex(v)
		return _destroyer_dead_vat(vat, rh[0], rh[1], rh[2])
	var r := _d_dead_rules(v)
	var live := _tagged(destroyer_proc)
	var drop: Callable = r[0]
	var shell: Callable = r[1]
	var wounds: Callable = r[2]
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g == D_FRILL:
			# The frill comes down with the body and falls back over it, tipped to one side.
			p.y -= 4.0
			p = _rot(p, Vector3(0, 0.6, -17.6), Vector3.RIGHT, 0.62)
			p = _rot(p, Vector3(0, 0.6, -12.0), Vector3.BACK, 0.14 if v != 3 else -0.1)
			return p
		if g >= D_LEG:
			# The legs folded out flat to the sides.
			var s := -1.0 if p.x < 0.0 else 1.0
			p.x += s * (9.5 - p.y) * 0.55
			p.y = 0.4 + p.y * 0.28
			return _crumple(p, 0.8, 0.0, 21 + g)
		# The body mushed down flat and spread.
		p = _crumple(p, 1.6, 4.0, 19 + v)
		p.y = 0.5 + maxf(p.y - 4.0, 0.0) * 0.42
		p.x *= 1.15
		return p
	return _corpse_build(live, 1.0, drop, shell, pose, 17.0 * 0.45, wounds)


static func _vcount(st: SurfaceTool) -> int:
	var a := st.commit_to_arrays()
	return 0 if a[Mesh.ARRAY_VERTEX] == null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()


## The Blender hexapod's corpse variants (its rest coordinates; groups D_LEG + pair * 2 + side,
## pair 0 front, 1 middle, 2 hind, side 1 +x): 0 riddled (the crest's upper corner sheared off, a
## front leg gone, holes); 1 the back split open behind the crest, ribs standing out of the cavity,
## a hind leg and the tail gone (shot from behind: its bare back); 2 blown apart (a front and a
## middle leg gone, the crest's top sheared, the tail gone); 3 the crest split, half of it gone,
## both hind legs gone. [drop, shell, wounds] as _d_dead_rules.
static func _d_dead_rules_hex(v: int) -> Array:
	# (v12, 2026-10-14: the reference's shape, 36 m: the body z -9 .. 17.8, its back ~12-16 m up, the
	# hips at the six columns' tops (D_HIP), the crest's lens to the beak at z -17.8)
	var dgs: Array = _d_gouges(destroyer_vat()) if v == 4 else []
	var drop := func(g: int, c: Vector3) -> bool:
		match v:
			0:
				return g == D_LEG + 1 or (g == D_FRILL and c.x > 5.0 and c.y > 12.0 and c.z > -14.0)
			1:
				return g == D_SPINE or g == D_LEG + 5 or (g == D_BODY and ((c.y > 11.0 and c.z > 5.0) or c.z > 16.6))
			2:
				return g == D_LEG or g == D_LEG + 3 or (g == D_FRILL and c.y > 16.2) or (g == D_BODY and c.z > 16.4)
			3:
				return g == D_LEG + 4 or g == D_LEG + 5 or (g == D_FRILL and c.x < -1.0 and c.y > 5.0)
			4:
				return _gouge_cut(dgs, g, c)
		return false
	var shell := func(st: SurfaceTool) -> void:
		_grp = D_BODY
		if v == 1:
			_floor(st, Vector3(0, 10.4, 10.5), 8.0, 11.0, _TISSUE2)  # the cavity's floor
			_floor(st, Vector3(0, 10.7, 10.5), 4.5, 9.5, _TISSUE)
		elif v == 3:
			_floor(st, Vector3(0, 11.0, -3.0), 5.0, 7.0, _TISSUE2)
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				for k in 4:  # the sheared edge: raw membrane and splintered chitin
					var p := _at(Vector3(5.0, 12.5 + k * 0.9, -9.0 + k * 2.6), D_FRILL)
					_spike(st, p, p + Vector3(0.5, 1.6, 0.4), 1.6, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2][k])
				var sh: Vector3 = D_HIP[1]
				_stump(st, _at(sh, D_BODY), _dir(sh, Vector3(1, -0.4, -0.2), D_BODY), 2.2, 3.6)
				_holes(st, Vector3(0, 11.5, 9.0), Vector3(5.5, 3.5, 7.0), D_BODY, 1.2, 7, 41)
			1:
				var a := _at(Vector3(0, 11.0, 5.5), D_BODY)
				var b := _at(Vector3(0, 10.5, 16.0), D_BODY)
				_bar(st, a + Vector3(0, 0.6, 0), b + Vector3(0, 0.6, 0), 1.1, _BONE)  # the spine
				_ribs(st, a.lerp(b, 0.06), a.lerp(b, 0.94), Vector3.RIGHT, 4.4, 3.2, 4, 0.7, _BONE, 29)
				var hp: Vector3 = D_HIP[5]
				_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(1, -0.4, 0.2), D_BODY), 2.1, 3.0)
				var tl := Vector3(0, 9.6, 16.4)
				_stump(st, _at(tl, D_BODY), Vector3(0, 0.45, 1).normalized(), 2.4, 2.6)  # the rump
				for k in 4:  # torn flesh along the opening
					var s := -1.0 if k % 2 == 0 else 1.0
					var p := _at(Vector3(s * 5.0, 11.5, 6.0 + k * 3.0), D_BODY)
					_mound(st, p, p + Vector3(s * 0.9, 1.4, 0.5), 2.4, _RAW, _TISSUE2, _GRAFT if k < 2 else _GRAFT2)
			2:
				for e in [[D_HIP[0], Vector3(-1, -0.4, -0.2), 2.2, 3.8], [D_HIP[3], Vector3(1, -0.4, 0.1), 2.1, 3.2],
						[Vector3(0, 9.6, 16.2), Vector3(0, 0.1, 1), 2.6, 2.4]]:
					_stump(st, _at(e[0], D_BODY), _dir(e[0], e[1], D_BODY), e[2], e[3])
				_holes(st, Vector3(0, 11.5, 8.0), Vector3(4.5, 3.5, 6.0), D_BODY, 1.6, 5, 43)
				for k in 5:  # the crest's top sheared at 16 m: its upper leaves' crown
					var p := _at(Vector3(-4.0 + k * 2.0, 16.0, -1.0 + absf(k - 2.0) * 1.2), D_FRILL)
					_spike(st, p, p + Vector3(0.3, 1.4, 0.6), 1.8, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2, _RAW][k])
			3:
				for k in 5:  # the split down the crest, from the beak to the crown
					var p := _at(Vector3(-1.0, [8.5, 13.0, 15.0, 15.8, 17.2][k], -16.0 + k * 4.0), D_FRILL)
					_spike(st, p, p + Vector3(-1.4, 0.8, 0.3), 1.8, [_RAW, _GRAFT2, _BONE_DARK, _GRAFT, _RAW][k])
				for hp in [D_HIP[4], D_HIP[5]]:
					var s := signf((hp as Vector3).x)
					_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(s, -0.4, 0.2), D_BODY), 2.1, 3.4)
				var a := _at(Vector3(0, 11.0, -5.5), D_BODY)
				var b := _at(Vector3(0, 11.0, -0.5), D_BODY)
				_ribs(st, a, b, Vector3.RIGHT, 3.2, 3.2, 2, 0.7, _BONE, 47)
			4:
				# The sword's: its soft flanks and rump behind the crest carved open (_d_gouges).
				for e in dgs:
					_gouge(st, destroyer_vat(), e)
	return [drop, shell, wounds]


## How far off the body a corpse's wound piece may start (m): see _destroyer_dead_vat's lay.
const D_WOUND_SNAP := 1.5

## (tools/destroyer_corpse_check.gd: each laid point's gap off the body it was carried with, before the cap)
static var wound_log_on := false
static var wound_log: Array = []


## The Blender Destroyer's six hips (v12: tools/blender/destroyer_v2.py LEGDEF, from the reference
## fit's leg columns), in D_LEG order: front -x, front +x, middle -x, middle +x, hind -x, hind +x.
const D_HIP := [Vector3(-6.1, 5.6, -1.7), Vector3(7.2, 7.1, -1.1), Vector3(-7.1, 7.1, 5.6), Vector3(7.6, 7.1, 7.0),
	Vector3(-7.7, 7.1, 11.0), Vector3(7.8, 7.1, 12.4)]


## Which parts each Destroyer corpse variant loses (drop: group, live centre), the body it adds
## (shell, built in the live pose) and its wounds (built with _at / _dir): [drop, shell, wounds].
static func _d_dead_rules(v: int) -> Array:
	var drop := func(g: int, c: Vector3) -> bool:
		match v:
			0:
				return g == D_LEG + 1 or (g == D_FRILL and c.x > 5.0 and c.y > 11.0)
			1:
				return g == D_SPINE or g == D_LEG + 3 or (g == D_BODY and ((c.y > 9.0 and c.z > -6.0) or c.z > 12.5))
			2:
				return g == D_LEG or g == D_LEG + 3 or (g == D_FRILL and c.y > 14.8) or (g == D_BODY and c.z > 11.0)
			3:
				return g == D_LEG + 2 or g == D_LEG + 3 or (g == D_FRILL and c.x < -0.8 and c.y > 6.5)
		return false
	var shell := func(st: SurfaceTool) -> void:
		_grp = D_BODY
		if v == 1:
			_floor(st, Vector3(0, 8.8, 4.0), 10.0, 17.5, _TISSUE2)  # the cavity's floor
			_floor(st, Vector3(0, 9.1, 4.0), 5.5, 15.0, _TISSUE)
		elif v == 3:
			_floor(st, Vector3(0, 11.0, 6.0), 6.5, 8.0, _TISSUE2)
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				for k in 4:  # the sheared edge: raw membrane and splintered chitin
					var p := _at(Vector3(5.0 + k * 1.4, 11.2 + k * 0.9, -9.8 + k * 0.6), D_FRILL)
					_spike(st, p, p + Vector3(0.5, 1.6, 0.4), 1.5, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2][k])
				var sh := Vector3(5.8, 9.0, -6.8)
				_stump(st, _at(sh, D_BODY), _dir(sh, Vector3(1, -0.4, -0.2), D_BODY), 2.6, 5.0)
				_holes(st, Vector3(0, 7.8, 4.0), Vector3(5.5, 3.7, 7.0), D_BODY, 1.2, 7, 41)
			1:
				var a := _at(Vector3(0, 9.2, -5.5), D_BODY)
				var b := _at(Vector3(0, 9.2, 12.5), D_BODY)
				_bar(st, a + Vector3(0, 0.6, 0), b + Vector3(0, 0.6, 0), 1.2, _BONE)  # the spine
				_ribs(st, a.lerp(b, 0.06), a.lerp(b, 0.94), Vector3.RIGHT, 5.0, 3.6, 4, 0.75, _BONE, 29)
				var hp := Vector3(5.4, 9.3, 6.0)
				_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(1, -0.4, 0.2), D_BODY), 2.3, 3.4)
				var tl := Vector3(0, 7.2, 12.5)
				_stump(st, _at(tl, D_BODY), Vector3(0, 0.45, 1).normalized(), 3.0, 3.4)  # the tail
				for k in 4:  # torn flesh along the opening
					var s := -1.0 if k % 2 == 0 else 1.0
					var p := _at(Vector3(s * 5.8, 9.0, -3.0 + k * 4.2), D_BODY)
					_mound(st, p, p + Vector3(s * 0.9, 1.4, 0.5), 2.6, _RAW, _TISSUE2, _GRAFT if k < 2 else _GRAFT2)
			2:
				for e in [[Vector3(-5.8, 9.0, -6.8), Vector3(-1, -0.4, -0.2), 2.6, 4.4], [Vector3(5.6, 9.2, 6.0), Vector3(1, -0.4, 0.2), 2.3, 3.6],
						[Vector3(0, 7.3, 11.0), Vector3(0, 0.1, 1), 3.6, 2.8]]:
					_stump(st, _at(e[0], D_BODY), _dir(e[0], e[1], D_BODY), e[2], e[3])
				_holes(st, Vector3(0, 7.8, 3.0), Vector3(4.0, 3.7, 6.0), D_BODY, 1.6, 5, 43)
				for k in 5:
					var p := _at(Vector3(-8.0 + k * 4.0, 14.6 - absf(k - 2.0) * 0.4, -11.5 + absf(k - 2.0) * 1.6), D_FRILL)
					_spike(st, p, p + Vector3(0.3, 1.4, 0.6), 1.8, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2, _RAW][k])
			3:
				for k in 5:  # the split down the frill
					var p := _at(Vector3(-0.6, 7.0 + k * 2.4, -15.8 + k * 1.3), D_FRILL)
					_spike(st, p, p + Vector3(-1.4, 0.8, 0.3), 1.8, [_RAW, _GRAFT2, _BONE_DARK, _GRAFT, _RAW][k])
				for s in [-1.0, 1.0]:
					var hp := Vector3(s * 5.4, 9.3, 6.0)
					_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(s, -0.4, 0.2), D_BODY), 2.3, 4.0)
				var a := _at(Vector3(0, 10.8, 3.0), D_BODY)
				var b := _at(Vector3(0, 10.8, 9.0), D_BODY)
				_ribs(st, a, b, Vector3.RIGHT, 3.2, 3.6, 2, 0.7, _BONE, 47)
	return [drop, shell, wounds]


## A Destroyer corpse from the Blender model: its vertices where the VAT's death ends (so the
## death's last frame hands over to it seamlessly: the shader plays the death on the corpse,
## swarm.gdshader corpse_kind 4), whole parts left out by `drop` (the model's corpse groups:
## vat_groups), the shell and wounds mapped onto the dead pose (each point moved as the nearest
## vertex of its group moved). UV2 = (anchor vertex, 1) on every vertex, wounds included (their
## nearest mapped anchor), so they ride the death too.
static func _destroyer_dead_vat(vat: Dictionary, drop: Callable, shell: Callable, wounds: Callable) -> ArrayMesh:
	var mesh: ArrayMesh = vat["mesh"]
	var arr := mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var groups: PackedInt32Array = mesh.get_meta("vat_groups")
	var death := Vat.cycle_info(vat, _dead_cyc)  # ("death", or the Grappler variant's own: _grappler_dead_v2)
	var last := int(death["start"]) + int(death["frames"]) - 1
	var fin := Vat.frame_positions(vat, last)
	var fnr := Vat.frame_normals(vat, last)
	var n := rest.size()
	# rest point -> dead pose, by the nearest vertex of the group
	# (an Array per group, not a PackedInt32Array: a packed array is a value, and the append went to a copy, so every
	# list stayed empty and every wound point "matched" vertex -1: each carried by the LAST vertex's death motion,
	# spine, ribs and crest spikes left near where they stood alive over a corpse lying down: the Developer's
	# LASERJAGD notes 2026-10-21 #13, "destroyers still have their ribs and bones high up from their corpses")
	var by_g := {}
	for i in n:
		if not by_g.has(groups[i]):
			by_g[groups[i]] = []
		(by_g[groups[i]] as Array).append(i)
	var used := {}
	# (the Developer's LASERJAGD notes 2026-10-21 #13, "destroyers still have their ribs and bones high up from
	# their corpses": the cause, by_g above; and the wound rules' points (_d_dead_rules_hex, D_HIP) were laid out
	# on the v12 Destroyer: on v3's body up to ~5.6 m off it, a gap each piece kept into the dead pose. Capped
	# (D_WOUND_SNAP): each piece starts on or just in the dead body where it's nearest.)
	var lay := func(p: Vector3, g: int) -> Vector3:
		var list: Array = by_g.get(g, by_g.get(D_BODY))
		var best := -1
		var bd := INF
		for i in list:
			var d := rest[i].distance_squared_to(p)
			if d < bd:
				bd = d
				best = i
		used[best] = true
		if wound_log_on:
			wound_log.append([p, g, (p - rest[best]).length(), best])
		return fin[best] + (p - rest[best]).limit_length(D_WOUND_SNAP)
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var out_u := PackedVector2Array()
	var out_u2 := PackedVector2Array()
	var out_i := PackedInt32Array()
	var remap := PackedInt32Array()
	remap.resize(n)
	remap.fill(-1)
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		if drop.call(groups[a], (rest[a] + rest[idx[t + 1]] + rest[idx[t + 2]]) / 3.0):
			continue
		for k in 3:
			var i := idx[t + k]
			if remap[i] < 0:
				remap[i] = out_v.size()
				out_v.append(fin[i])
				out_n.append(fnr[i])
				out_c.append(cols[i])
				out_u.append(uvs[i])
				out_u2.append(Vector2(float(i), 1.0))
			out_i.append(remap[i])
	# The shell (built in the live pose) and the wounds (built where they lie), then each given
	# the nearest anchor vertex.
	var st := _begin()
	_rec = false
	_part = Vector2.ZERO
	shell.call(st)
	if _vcount(st) > 0:
		st.generate_normals()
	var sa := st.commit_to_arrays()
	_lay = lay
	var st2 := _begin()
	wounds.call(st2)
	_lay = Callable()
	_grp = 0
	var anchors: Array = used.keys()
	var add_extra := func(ea: Array, posed: bool) -> void:
		if ea[Mesh.ARRAY_VERTEX] == null:
			return
		var ev: PackedVector3Array = ea[Mesh.ARRAY_VERTEX]
		if ev.is_empty():
			return
		var ec: PackedColorArray = PackedColorArray() if ea[Mesh.ARRAY_COLOR] == null else ea[Mesh.ARRAY_COLOR] as PackedColorArray
		var eu: PackedVector2Array = PackedVector2Array() if ea[Mesh.ARRAY_TEX_UV] == null else ea[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var en: PackedVector3Array = PackedVector3Array() if ea[Mesh.ARRAY_NORMAL] == null else ea[Mesh.ARRAY_NORMAL] as PackedVector3Array
		for i in ev.size():
			var p: Vector3 = ev[i] if posed else lay.call(ev[i], D_BODY)
			var best := 0
			var bd := INF
			for j in anchors:
				var d := fin[j].distance_squared_to(p)
				if d < bd:
					bd = d
					best = j
			out_i.append(out_v.size())
			out_v.append(p)
			out_n.append(en[i] if en.size() > i else Vector3.UP)
			out_c.append(ec[i] if ec.size() > i else Color(1, 1, 1))
			out_u.append(eu[i] if eu.size() > i else Vector2.ZERO)
			out_u2.append(Vector2(float(best), 1.0))
	add_extra.call(sa, false)
	anchors = used.keys()
	if _vcount(st2) > 0:
		st2.generate_normals()
	add_extra.call(st2.commit_to_arrays(), true)
	var res := []
	res.resize(Mesh.ARRAY_MAX)
	res[Mesh.ARRAY_VERTEX] = out_v
	res[Mesh.ARRAY_NORMAL] = out_n
	res[Mesh.ARRAY_COLOR] = out_c
	res[Mesh.ARRAY_TEX_UV] = out_u
	res[Mesh.ARRAY_TEX_UV2] = out_u2
	res[Mesh.ARRAY_INDEX] = out_i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, res)
	m.custom_aabb = mesh.custom_aabb
	return m



## Laser-class dead (laser()): 0 an eye burst, a leg gone, holes; 1 split open (the body in two
## halves, ribs, the fur shot away); 2 the eye stalk blown off (head and both eyes) and both
## legs gone; 3 an eye burst, the body torn open down one side, a leg gone. Over on its back
## and collapsed, low.
static func laser_dead(v: int) -> ArrayMesh:
	if laser_v2_on() and ResourceLoader.exists("res://assets/beta/vat/laser_dead%d_mesh.res" % (v + 1)):
		# (the v2's: the death's last pose, parts blown off, eyes dull: tools/blender/laser_v2_anim.py
		# CORPSES; 0 an eye burst + a leg, 1 the trunk torn away, 2 both pods + both legs, 3 the other
		# eye, a flank's sacs, the other leg)
		return load("res://assets/beta/vat/laser_dead%d_mesh.res" % (v + 1))
	var live := _tagged(laser_v1)
	var gone := {}
	match v:
		0:
			gone = {L_EYE_R: 1, L_LEG_L: 1, L_HAIR: 1}
		1:
			gone = {L_BODY: 1, L_HAIR: 1}
		2:
			gone = {L_HEAD: 1, L_EYE_L: 1, L_EYE_R: 1, L_HAIR: 1, L_LEG_L: 1, L_LEG_R: 1}
		3:
			gone = {L_EYE_L: 1, L_LEG_R: 1, L_HAIR: 1}
	var green := Color(0.42, 0.7, 0.52)
	var eye := Color(0.86, 0.9, 0.88)
	var shell := func(st: SurfaceTool) -> void:
		_grp = L_BODY
		if v == 1:
			for s in [-1.0, 1.0]:
				_half(st, Vector3(s * 0.36, 1.75, 0.05), Vector3(0.62, 1.4, 1.1), s, 0.75, green)
			_floor(st, Vector3(0, 1.35, 0.05), 0.6, 1.0, _TISSUE2)
		elif v == 3:
			_cube(st, Vector3(0.62, 1.7, 0.05), Vector3(0.14, 1.1, 0.9), _TISSUE2)  # torn open down the side
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g == L_LEG_L or g == L_LEG_R:
			# The thin legs splayed out flat.
			var s := -1.0 if g == L_LEG_L else 1.0
			p = _rot(p, Vector3(s * 0.3, 1.0, 0.0), Vector3.BACK, s * 1.2)
		elif g == L_BODY or g == L_UNDER:
			p = _crumple(p, 0.18, 0.6, 31 + v)
		# Over onto its back, the eyes to the sky, and sunk in on itself.
		p = _rot(p, Vector3(0, 0.6, 0.55), Vector3.RIGHT, 1.25)
		p = _droop(p, Vector3(0, 0, 0.6), Vector2(0.7, 1.0), 0.8, 0.1)
		return p
	var burst := func(st: SurfaceTool, c: Vector3, sd: int) -> void:
		# A burst eye: a raw socket, pale jelly, shards of the eye's white skin splayed out.
		_hole(st, c + Vector3(0, 0.05, 0), Vector3.UP, 0.42, sd)
		_spike(st, c, c + Vector3(0, 0.22, 0), 0.4, _TISSUE)
		for k in 4:
			var a := TAU * (k + _hash(sd + k)) / 4.0
			var d := Vector3(cos(a), 0.0, sin(a))
			_cube_xf(st, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, 0.5), c + d * 0.45 + Vector3(0, 0.06, 0)), Vector3(0.34, 0.05, 0.24), eye)
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				burst.call(st, _at(Vector3(0.46, 2.55, -0.2), L_HEAD), 5)
				var hip := Vector3(-0.3, 0.95, 0.0)
				_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(-0.2, -1, 0), L_UNDER), 0.1, 0.26)
				_holes(st, Vector3(0, 1.75, 0.05), Vector3(0.5, 0.65, 0.45), L_BODY, 0.12, 4, 53)
			1:
				var a := _at(Vector3(0, 1.3, -0.45), L_BODY)
				var b := _at(Vector3(0, 1.3, 0.55), L_BODY)
				_bar(st, a + Vector3(0, 0.08, 0), b + Vector3(0, 0.08, 0), 0.1, _BONE)
				_ribs(st, a.lerp(b, 0.1), a.lerp(b, 0.9), (b - a).cross(Vector3.UP).normalized(), 0.26, 0.42, 3, 0.06, _CHITIN_RIB, 59)
			2:
				var top := Vector3(0, 2.4, 0.05)
				_stump(st, _at(top, L_BODY), _dir(top, Vector3(0, 1, 0), L_BODY), 0.32, 0.5)  # the stalk's stump
				for s in [-1.0, 1.0]:
					var hip := Vector3(s * 0.3, 0.95, 0.0)
					_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(s * 0.2, -1, 0), L_UNDER), 0.1, 0.24)
			3:
				burst.call(st, _at(Vector3(-0.46, 2.55, -0.2), L_HEAD), 11)
				var hip := Vector3(0.3, 0.95, 0.0)
				_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(0.2, -1, 0), L_UNDER), 0.1, 0.26)
				var a := _at(Vector3(0.55, 1.4, -0.3), L_BODY)
				var b := _at(Vector3(0.55, 1.4, 0.4), L_BODY)
				_ribs(st, a, b, (b - a).cross(Vector3.UP).normalized(), 0.18, 0.36, 2, 0.05, _CHITIN_RIB, 67)
	return _corpse_build(live, 1.0, func(g: int, _c: Vector3) -> bool: return gone.has(g), shell, pose, 3.0 * 0.3, wounds)
