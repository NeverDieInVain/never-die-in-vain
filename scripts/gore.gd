class_name Gore
extends Node3D
## Death and destruction, cheaply. Local cosmetics only: nothing here goes over the network.
## Heavy and wet, not floaty: strong gravity (G, ~2.4 g), short flat arcs, chunks that thud down
## and stop (one small bounce at most, a short slide) and later sink away; spray that falls fast
## as droplets and streaks and is gone in well under a second; only the ground marks last.
##
## PUBLIC API (Game.gore.<call>). Every call is fire-and-forget, allocation-free, LOD'd by the
## distance from this machine's pilot (full detail inside GORE_CLOSE, thinner to GORE_NEAR, a
## token to GORE_FAR, nothing or just a pool beyond) and capped by fixed pools (oldest recycled).
##   Hits and kills on BETA (`ichor` true: dark purplish-crimson BETA fluid; false: human red):
##     spurt(at, dir, power := 1.0)      a round going in: a small directional spurt along `dir`
##                                       (36 mm rifle hit; power scales the jet).
##     burst(at, size, body, count, ichor := true)
##                                       a creature blown apart: heavy chunks (shards tinted `body`,
##                                       wet flesh, chitin spikes), a burst of streaks, a pool and
##                                       spatter. size ~ metres; count ~ how much comes off. Big
##                                       ones (size >= 5, a Destroyer) also gush().
##     chip(at, dir, body, power := 1.0) a round tearing a bite out (the Developer 2026-11-03: chunks coming
##                                       off under the machine guns): a lump or two of meat and shell
##                                       knocked back out of the hole. Close only, CHIP_BUDGET a frame.
##     erupt(at, out, size)              a 120 mm buried in a Destroyer's back: a fountain of ichor and
##                                       meat thrown up out of the hole (`out`: away from the hide), high
##                                       enough to read over its back, raining down round it.
##     punch(entry, exit, dir, through, mine)
##                                       the 120 mm AP slug: a puff back out of the entry hole and,
##                                       `through`, a long tight exit spray down the line with shards
##                                       and a line of spatter where it comes down.
##     gush(at, dir, size, ichor := true) a heavy pulsing gush out of a big wound (a Destroyer's death).
##     chomp(at, dir := Vector3.ZERO)    a Tank-class chewing a TSF: sparks, hydraulic fluid, slaver.
##     scrap(at, dir, big := false)      a Tank-class tearing a mouthful off a TSF (MechModel, FpArms
##                                       time it to each one's bite): torn metal shards, sparks and a
##                                       squirt of hydraulic fluid along `dir`; `big`: the bite (chomp).
##     splat(at, size, ichor := true)    something small crushed flat (a Soldier-class under a
##                                       foot): a low radial splash, a pool, a scrap or two.
##     crush(at, dir, size := 1.0)       a PERSON run down flat by a Destroyer / Tank-class (the Developer 2026-11-07: "the army guys
##                                       gave off huge gibs, rework their gore so they are flattened / splat by a destroyer"): no chunks
##                                       thrown, a man is pressed into the ground: a long smear dragged along `dir` (the way it was
##                                       going), a low flat squirt out to the sides, a wide pool, a scrap or two of kit. Human red.
##     blood(at, size, ichor := true)    just a pool (corpses bleeding out, kills far away).
##     mist(at, size, col)               a brief wet puff (sinks, gone in half a second).
##   Not gore: dust(at, size) a dry kill's tan dust; spark(at, vel); dirt(at, size, count) clods;
##     dirt_spike(at, dir, mine) the AP slug into the ground; crater(at, size); pit(at, kind, dir) a 3D crater
##     with debris (ImpactPits); churn(at, dir, mine)
##     a rifle round in the dirt.
##   Low level: drop(at, vel, size, life, col, drag, grow, stretch, ground, fall := 1.0,
##     delay := 0.0, wet := 0.0) one GPU-animated billboard (fall scales gravity; delay: born later).
##
## HOW: three pooled MultiMeshes, no node or allocation per particle, no per-particle CPU work:
##   Chunks: irregular low-poly flesh lumps, carapace shards, chitin spikes and clods (one mesh
##     holding all four shapes; the instance picks its shape and one of four squash variants in the
##     vertex shader). The GPU flies them: each flight is written once (start, velocity, spin, the
##     height it lands at) and the shader works out the arc and the tumble. The CPU only wakes for
##     a chunk when it lands (a timing wheel; landing predicted from the terrain at launch) to
##     bounce it once or set it sliding to a stop, falling flat; the slide and the final sinking
##     away run on the GPU too.
##   Drops: blood streaks, globs, mist and sparks as billboards in one MultiMesh that the GPU
##     animates: a drop is written once (start, velocity, birth time) and its arc, drag, stretch
##     (a tapered streak along its motion) and fade are worked out in the shader.
##   Marks: ground decals (blood pools that spread, directional spatter, smears; craters) in one
##     MultiMesh with an atlas of procedural shapes; blood darkens as it dries. Spatter is born in
##     the future (when its drops land, predicted at launch) without any queue on the CPU.
## All in world coordinates under the world root.

const MAX_GIBS := 700
const MAX_DROPS := 2048
const MAX_MARKS := 3000
## Gravity for everything thrown (m/s^2): ~2.4 g, so gore reads heavy at TSF scale.
const G := 24.0
## Drops written per frame before hits thin out to a single droplet each (a storm of rounds).
const DROP_BUDGET := 220
## Chunks a storm of rifle rounds may knock off per frame (chip): the rest just spurt.
const CHIP_BUDGET := 4
## Full death bursts per frame (burst): past it, a kill gets its pool and a couple of streaks. A whole Tank-class group mown down
## in one tick cost ~0.3 ms of gore a kill, 9-12 ms that frame: THE SEAWALL's dips under fast killing (perf pass 2026-12-04).
const BURST_BUDGET := 4
## Full round-in-flesh spurts per frame (spurt): past it, one streak and no dribble, wisp or spatter (a hosed herd, every gun
## on the wall at once: ~80 us of effects a hit, perf pass 2026-12-04).
const SPURT_BUDGET := 16
## Rifle rounds churning the ground: their own pools so they never push out blood or craters.
## Your own fire gets the big pool (you see the power you're putting down); everyone else
## shares a small one.
const MAX_CHURN_MINE := 1200
const MAX_CHURN_OTHERS := 400

## Far from this machine's pilot a hit is a few pixels: full detail close, fewer bits, then none.
const GORE_CLOSE := 300.0
const GORE_NEAR := 700.0
const GORE_FAR := 1500.0
## The graphics page's GORE & DEBRIS (gore_k: blood, ichor, chunks) and PARTICLES (fx_k: sparks,
## dust, dirt, scraps, craters, churn), set by main.gd: the share of chunks, drops and marks really
## made (the rest skipped at random), and of the drop and mark pools drawn. Cosmetic only.
## EFFECTS & ANIMATION (CPU) POTATO: chunks lie half as long before they sink (looks only).
static var life_k := 1.0
const DefenceFxS := preload("res://scripts/defence_fx.gd")
static var gore_k := 1.0
static var fx_k := 1.0
var _k := 1.0  # the share for the call being made (each public call sets it)
var _drop_n := MAX_DROPS  # the drop / mark rings' length in use (the pools drawn)
var _mark_n := MAX_MARKS

## Chunk shapes (in the one mesh) and mark atlas cells.
const FLESH := 0
const SHELL := 1
const CLOD := 2
const LIMB := 3
const CELL_POOL := 0
const CELL_SPATTER := 1
const CELL_DROPS := 2
const CELL_SMEAR := 3

## BETA ichor: dark crimson going purple (the Destroyer's veins). Human blood: plain dark red.
const BLOOD := Color(0.16, 0.006, 0.018)
## NOT OVER A TRENCH (the Developer 2026-12-16, a Delete report on foot in THE LINE's trench: "clipping in trench here"): the marks
## lie 0.2-0.35 m over the ground (the drawn ground is coarser than the height field), and a trench's floor and duckboards are
## 4 and 11 cm over it, so a dead bunker's scorch hung across the cut as a grey sheet at the shins. The trenches write this
## stencil reference (shaders/trench.gdshader; AnimeLook has 1-3), the ground writes 0, and the marks (these, the churn,
## SlideMarks) draw nowhere it is. --trenchmarks=old: as before (the A/B); --testmark=x,z,size: a crater laid there at the start.
const TRENCH_REF := 4
const _OFF_TRENCH := "\nstencil_mode read, compare_not_equal, %d;" % TRENCH_REF
const HUMAN := Color(0.3, 0.02, 0.02)
const HYDRAULIC := Color(0.05, 0.05, 0.06)

var _gib_mm: MultiMesh
var _gib_hi := MAX_GIBS  # how many of its slots are drawn: up to the highest used since they were last all gone
var _gib_cut := false
var _pits: ImpactPits  # (the army's craters)
static var _pits_off := "--pits=off" in OS.get_cmdline_user_args()
var _drop_mm: MultiMesh
var _mark_mm: MultiMesh
var _drop_mat: ShaderMaterial
var _chunk_mat: ShaderMaterial
var _mark_mat: ShaderMaterial
## Gib slots, struct-of-arrays. Nothing is stepped per frame: a chunk's flight or slide is
## written to its instance once and the GPU animates it. `_gibs` lists the ones in the air (for
## the profiler and for recycling); once sliding a chunk goes on a FIFO with its expiry time.
var _gibs := PackedInt32Array()  # slots of the chunks in the air
var _fly_at := PackedInt32Array()  # slot -> index in _gibs (-1 when not flying)
var _g_p0 := PackedVector3Array()  # this flight's start
var _g_v0 := PackedVector3Array()
var _g_t0 := PackedFloat64Array()
var _g_hl := PackedFloat32Array()  # the height its centre lands at
var _g_spin := PackedFloat32Array()
var _g_ang := PackedFloat32Array()  # tumble angle at the start of this flight
var _g_axis := PackedFloat32Array()  # tumble axis, as an angle round the vertical (it's horizontal)
var _g_yaw := PackedFloat32Array()
var _g_size := PackedFloat32Array()
var _g_shape := PackedByteArray()  # shape + 4 * squash variant
var _g_bleed := PackedByteArray()  # flesh: leaves a smear where it comes to rest
var _g_hops := PackedByteArray()
var _g_end := PackedFloat64Array()  # when the chunk disappears (on the _now clock)
var _g_gen := PackedInt32Array()  # bumped on every new event: stale wheel entries are dropped
var _g_next := PackedFloat64Array()  # when it lands
## Timing wheel: landings, bucketed by time. Entries are slot | generation << 11.
const WHEEL_DT := 0.02
const WHEEL_N := 512  # 10 s ahead; anything further is re-filed when its bucket comes round
var _wheel: Array[PackedInt32Array] = []
var _wheel_at := -1  # last bucket processed (absolute index)
var _rest_slot := PackedInt32Array()  # ring buffer of resting chunks, oldest landed first
var _rest_head := 0
var _rest_n := 0
var _free_gibs: Array[int] = []
var _now := 0.0
var _next_drop := 0
var _next_mark := 0
var _frame_drops := 0  # drops written this frame (DROP_BUDGET)
var _frame_chips := 0  # chip() chunks thrown this frame (CHIP_BUDGET)
var _frame_bursts := 0  # full burst()s this frame (BURST_BUDGET)
var _frame_spurts := 0  # full spurt()s this frame (SPURT_BUDGET)
var _churn := {}  # true (mine) / false (others) -> {mm, next, max}
var _hidden := Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0))
const _GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -9999, 0))  # chunk size 0

static var _atlas: ImageTexture  # built once per run, kept across mission reloads
static var _chunk_mesh: ArrayMesh


func _ready() -> void:
	# The army's craters (ImpactPits): made with the rest, so its shader compiles at load, not on the first shell to land
	_pits = ImpactPits.new()
	add_child(_pits)
	# Chunks.
	var cm := ShaderMaterial.new()
	cm.shader = _chunk_shader()
	_gib_mm = MultiMesh.new()
	_gib_mm.transform_format = MultiMesh.TRANSFORM_3D
	_gib_mm.use_colors = true
	_gib_mm.use_custom_data = true
	_gib_mm.mesh = _chunks()
	_gib_mm.instance_count = MAX_GIBS
	_fly_at.resize(MAX_GIBS)
	_g_p0.resize(MAX_GIBS)
	_g_v0.resize(MAX_GIBS)
	_g_t0.resize(MAX_GIBS)
	_g_hl.resize(MAX_GIBS)
	_g_spin.resize(MAX_GIBS)
	_g_ang.resize(MAX_GIBS)
	_g_axis.resize(MAX_GIBS)
	_g_yaw.resize(MAX_GIBS)
	_g_size.resize(MAX_GIBS)
	_g_shape.resize(MAX_GIBS)
	_g_bleed.resize(MAX_GIBS)
	_g_hops.resize(MAX_GIBS)
	_g_end.resize(MAX_GIBS)
	_g_gen.resize(MAX_GIBS)
	_g_next.resize(MAX_GIBS)
	_rest_slot.resize(MAX_GIBS)
	for k in WHEEL_N:
		_wheel.append(PackedInt32Array())
	_fly_at.fill(-1)
	for i in MAX_GIBS:
		_gib_mm.set_instance_transform(i, _GONE)
		_free_gibs.append(MAX_GIBS - 1 - i)
	_add(_gib_mm, cm)

	# Drops: dead until written (born long ago).
	_drop_mat = ShaderMaterial.new()
	_drop_mat.shader = _drop_shader()
	_drop_mat.set_shader_parameter("grav", G)
	cm.set_shader_parameter("grav", G)
	cm.set_shader_parameter("atlas", CHUNK_ATLAS)
	_chunk_mat = cm
	var dq := QuadMesh.new()
	dq.size = Vector2.ONE
	_drop_mm = MultiMesh.new()
	_drop_mm.transform_format = MultiMesh.TRANSFORM_3D
	_drop_mm.use_colors = true
	_drop_mm.use_custom_data = true
	_drop_mm.mesh = dq
	_drop_mm.instance_count = MAX_DROPS
	for i in MAX_DROPS:
		_drop_mm.set_instance_custom_data(i, Color(0, 0, 0, -1000.0))
	_add(_drop_mm, _drop_mat)

	# Marks.
	if _atlas == null:
		_atlas = _make_atlas()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = _mark_shader()
	_mark_mat.set_shader_parameter("atlas", _atlas)
	var quad := PlaneMesh.new()
	quad.size = Vector2(1, 1)
	_mark_mm = MultiMesh.new()
	_mark_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mark_mm.use_colors = true
	_mark_mm.use_custom_data = true
	_mark_mm.mesh = quad
	_mark_mm.instance_count = MAX_MARKS
	for i in MAX_MARKS:
		_mark_mm.set_instance_transform(i, _hidden)
	_add(_mark_mm, _mark_mat)

	# Churn (unchanged look): the old blotch quads.
	var cq := PlaneMesh.new()
	cq.size = Vector2(1, 1)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = _blotch()
	Weather.dims(bm)
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if off_trench() != "":
		bm.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		bm.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
		bm.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_NOT_EQUAL
		bm.stencil_reference = TRENCH_REF
	cq.material = bm
	for mine in [true, false]:
		var chm := MultiMesh.new()
		chm.transform_format = MultiMesh.TRANSFORM_3D
		chm.use_colors = true
		chm.mesh = cq
		chm.instance_count = MAX_CHURN_MINE if mine else MAX_CHURN_OTHERS
		for i in chm.instance_count:
			chm.set_instance_transform(i, _hidden)
		_add(chm, null)
		_churn[mine] = {"mm": chm, "next": 0}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--testmark="):
			var tm := a.substr(11).split_floats(",")
			crater.call_deferred(Vector3(tm[0], Terrain.height(tm[0], tm[1]), tm[1]), tm[2])
			LogBatch.out("TESTMARK a crater %.1f m across at (%.1f, %.1f)" % [tm[2], tm[0], tm[1]])


## The line a ground mark's shader takes after its render_mode (NOT OVER A TRENCH).
static func off_trench() -> String:
	return "" if OS.get_cmdline_user_args().has("--trenchmarks=old") else _OFF_TRENCH


func _add(mm: MultiMesh, m: Material) -> void:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if m:
		mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-20000, -1000, -20000), Vector3(40000, 3000, 40000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)


# --- what the game calls ---

## A creature blown apart: a few heavy chunks thrown out low and fast (they thud down within a
## second), a burst of streaks, a dribble of fat globs, a pool spreading beneath, spatter flung
## outward. Big creatures (size >= 5) also gush.
func burst(at: Vector3, size: float, body: Color, count: int, ichor := true) -> void:
	_k = gore_k
	var far := _far(at)
	var gh := Terrain.ground(at)
	var rich: bool = DefenceFxS.rich()
	if rich and far >= GORE_CLOSE * 0.5 and far < GORE_FAR * 1.5:
		# (PARTICLES FULL, the Developer 2026-11-11 battle effects pass 2) A kill that reads from afar: a dark, wet burst of
		# ichor spray where it died, bigger the further off (so it stays a few pixels, not a speck), hanging a moment and
		# falling (the gore setting thins it like the rest: drop())
		var rs := clampf(size * 0.9 + far * 0.006, 2.5, 12.0)
		for k in (2 if far < GORE_NEAR else 1):
			var o := Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 0.6), randf_range(-0.3, 0.3)) * size
			var wc := _ichor(ichor, randf_range(0.62, 0.78))
			drop(at + o, Vector3(randf_range(-1.5, 1.5), randf_range(1.0, 3.0), randf_range(-1.5, 1.5)), rs * randf_range(0.8, 1.1), randf_range(0.5, 0.8),
				Color(minf(wc.r * 2.6, 1.0), wc.g * 2.6, wc.b * 2.6, wc.a), 3.0, 0.9, 0.0, gh, 0.3)
	if far >= GORE_FAR:
		_pool(at, size * randf_range(3.0, 4.2), 0.0, ichor)  # just the pool: chunks would be sub-pixel
		return
	if _frame_bursts >= BURST_BUDGET and size < 5.0:  # (a mass kill: the pool and two streaks; a Destroyer-class always bursts)
		_pool(at, size * randf_range(3.0, 4.2), 1.6, ichor)
		for k in 2:
			var d := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.7), randf_range(-1, 1)).normalized()
			drop(at, d * randf_range(6.0, 16.0) * sqrt(size / 2.0), randf_range(0.18, 0.34) * sqrt(size / 2.0), randf_range(0.6, 0.9), _ichor(ichor, 0.95), 0.4, 0.0, 0.14, gh, 1.0, 0.0, 1.0)
		return
	_frame_bursts += 1
	var near := far < GORE_NEAR
	var close := far < GORE_CLOSE
	var sq := sqrt(size / 2.0)
	var rq := sqrt(sq)
	# Chunks: fewer and heavier than the count suggests (lumps, not confetti).
	var nch := maxi(count / 2, 3)
	if not near:
		nch = maxi(nch / 4, 1)
	var shell := Color(body.r, body.g, body.b).lerp(_ichor(ichor, 1.0), 0.45)
	var chunky := 1.5 if rich and not near else 1.0  # (rich: the few chunks thrown at range bigger, so they read as lumps)
	for k in nch:
		var a := randf() * TAU
		var v := Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 9.0) * sq + Vector3.UP * randf_range(2.0, 8.0) * rq
		var p := at + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.2), randf_range(-0.35, 0.35)) * size
		var kind := k % 4
		if kind == 2 and size >= 4.0:
			kind = 1  # a big one is more meat than plate
		match kind:
			0, 2:
				_gib(p, v, randf_range(0.3, 0.6) * size * chunky, shell * randf_range(0.45, 0.75), SHELL)
			1:
				_gib(p, v * 0.75, randf_range(0.22, 0.45) * size * chunky, _flesh(ichor), FLESH, true)
			3:
				_gib(p, v * 0.9, randf_range(0.3, 0.55) * size * chunky, shell * randf_range(0.45, 0.7), LIMB)
	# Streaks thrown out and down fast; they're on the ground inside a second.
	var nd := mini(count + 4, 20) if near else 3
	if _frame_drops > DROP_BUDGET:
		nd = 2
	for k in nd:
		var d := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.7), randf_range(-1, 1)).normalized()
		drop(at, d * randf_range(6.0, 16.0) * sq, randf_range(0.18, 0.34) * sq, randf_range(0.6, 0.9), _ichor(ichor, 0.95), 0.4, 0.0, 0.14, gh, 1.0, 0.0, 1.0)
	if near:
		# Fat globs pouring out of what's left: they drop nearly straight down.
		for k in (5 if close else 2):
			var o := Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), randf_range(-0.4, 0.4)) * size
			drop(at + o, Vector3(randf_range(-2.5, 2.5), randf_range(-1.0, 2.5), randf_range(-2.5, 2.5)), randf_range(0.35, 0.6) * sq, 0.9, _ichor(ichor, 1.0), 0.2, 0.15, 0.04, gh, 1.0, randf_range(0.0, 0.25), 1.0)
	if close:
		mist(at, size * 0.7, _ichor(ichor, 1.0))
	_pool(at, size * randf_range(3.0, 4.2), 1.6, ichor)
	# Spatter flung outward, landing as the streaks come down.
	for k in (6 if near else 2):
		var a := randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		_mark(at + dir * size * randf_range(1.2, 3.0), size * randf_range(0.9, 1.7), _ichor(ichor, 0.9), CELL_SPATTER, dir, 1.0, randf_range(0.2, 0.5), 0.2)
	if size >= 5.0:
		gush(at, (Vector3.UP + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))).normalized(), size, ichor)


## A round punching into a creature: a short jet of streaks along `dir` (out the far side), a
## fat glob or two dribbling from the hole, a wisp of mist, now and then spatter where it lands.
func spurt(at: Vector3, dir: Vector3, power := 1.0) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_FAR:
		return
	var gh := Terrain.ground(at)
	var n := 4 if far < GORE_NEAR else 1
	var lean := _frame_spurts >= SPURT_BUDGET
	_frame_spurts += 1
	if _frame_drops > DROP_BUDGET or lean:
		n = 1
	var col := _ichor(true, 0.95)
	var vs := Vector3.ZERO
	for k in n:
		var d := (dir + Vector3(randf_range(-0.3, 0.3), randf_range(-0.05, 0.45), randf_range(-0.3, 0.3))).normalized()
		var v := d * randf_range(7.0, 16.0) * power
		vs += v
		drop(at, v, randf_range(0.2, 0.36), randf_range(0.5, 0.75), col, 0.6, 0.0, 0.1, gh, 1.0, 0.0, 1.0)
	if lean:
		return
	if far < GORE_CLOSE and _frame_drops <= DROP_BUDGET:
		drop(at, dir * 2.0 + Vector3(0, 0.5, 0), randf_range(0.25, 0.4), 0.7, col, 0.3, 0.1, 0.04, gh, 1.0, 0.08, 1.0)  # the dribble
		drop(at, dir * 4.0, randf_range(0.7, 1.1) * power, 0.3, Color(col.r * 1.4, col.g * 1.2, col.b * 1.2, 0.35), 4.0, 1.0, 0.0, gh, 0.35)  # wisp
	if far < GORE_NEAR and randf() < 0.35:
		var v := vs / float(n)
		var tl := _drop_land_t(at.y - gh, v.y, 0.6)
		var flat := Vector3(v.x, 0, v.z)
		flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
		_mark(at + _drift(v, 0.6, tl), randf_range(1.2, 2.4) * power, _ichor(true, 0.9), CELL_SPATTER, flat, 1.0, tl, 0.15)


## A round tearing a bite out of a creature (the Developer 2026-11-03: "chunks coming off" under the
## machine guns): one or two lumps of shell and wet meat knocked back out of the hole, toward the shooter
## and up (`dir`: the round's travel), with a glob after them. Close only (they'd be sub-pixel past
## GORE_CLOSE, a coin-toss to GORE_NEAR) and CHIP_BUDGET a frame, so a hosed herd costs a few chunks.
func chip(at: Vector3, dir: Vector3, body: Color, power := 1.0) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_NEAR or _frame_chips >= CHIP_BUDGET or (far >= GORE_CLOSE and randf() < 0.6):
		return
	_frame_chips += 1
	var back := (-dir * 0.7 + Vector3.UP * 0.6).normalized()
	var shell := Color(body.r, body.g, body.b).lerp(_ichor(true, 1.0), 0.35)
	for k in (2 if power > 1.2 and far < GORE_CLOSE else 1):
		var d := (back + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.4), randf_range(-0.5, 0.5))).normalized()
		var v := d * randf_range(6.0, 12.0) * sqrt(power)
		if randf() < 0.55:
			_gib(at, v, randf_range(0.28, 0.5) * power, shell * randf_range(0.5, 0.8), SHELL)
		else:
			_gib(at, v * 0.8, randf_range(0.25, 0.42) * power, _flesh(true), FLESH, true)
	if _frame_drops <= DROP_BUDGET:
		drop(at, back * randf_range(3.0, 6.0), randf_range(0.3, 0.45) * sqrt(power), 0.8, _ichor(true, 1.0), 0.3, 0.1, 0.05, Terrain.ground(at), 1.0, 0.0, 1.0)


## A 120 mm slug buried in a Destroyer-class's back (the Developer 2026-11-03: it "doesn't really read"):
## the wound blows open upward, out of the hide (`out`), high enough to see over its back from the
## cockpit: a column of ichor streaks and fat globs thrown up 10-20 m in pulses, heavy lumps of meat
## and shell flung up and out to rain down round it, a hanging red mist, spatter where it all lands.
## `size` ~2-3. One call is ~16 chunks and ~60 drops: a slug's worth, not a rifle's.
func erupt(at: Vector3, out: Vector3, size: float) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_FAR:
		return
	var near := far < GORE_NEAR
	var close := far < GORE_CLOSE
	var gh := Terrain.ground(at)
	out = (out + Vector3.UP * 1.6).normalized()  # (mostly up: it's on its back)
	var p := at + out * 1.2  # (clear of the hide: from inside it, half of it was hidden)
	var col := _ichor(true, 1.0)
	# The column: pulses a fraction of a second apart (born in the future, no CPU queue).
	var pulses := 3 if near else 1
	for pk in pulses:
		var pw := 1.0 - pk * 0.22
		var t := pk * 0.2
		for k in (16 if close else (8 if near else 4)):
			var d := (out + Vector3(randf_range(-0.35, 0.35), randf_range(0.0, 0.3), randf_range(-0.35, 0.35))).normalized()
			var c2 := col if k % 3 else Color(0.5, 0.06, 0.07, 1.0)  # (a brighter red among the dark: it reads against the hide)
			drop(p, d * randf_range(16.0, 30.0) * pw, randf_range(0.5, 0.9) * size * 0.5, randf_range(1.4, 2.0), c2, 0.3, 0.15, 0.12, gh, 1.0, t + randf_range(0.0, 0.06), 1.0)
	if not near:
		_pool(Vector3(at.x, gh, at.z), size * 2.5, 1.0)
		return
	# Heavy lumps thrown up and out, raining down round it.
	var shell := Color(0.56, 0.44, 0.28).lerp(col, 0.4)
	for k in (18 if close else 8):
		var a := randf() * TAU
		var v := out * randf_range(12.0, 22.0) + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 10.0)
		if k % 3 == 0:
			_gib(p, v, randf_range(0.6, 1.0) * size * 0.5, shell * randf_range(0.5, 0.8), SHELL)
		else:
			_gib(p, v * 0.85, randf_range(0.5, 0.9) * size * 0.5, _flesh(true), FLESH, true)
	# The hanging cloud (what reads from a distance: a red bloom over its back) and a gush down its flank.
	for k in (5 if close else 3):
		drop(p + out * (1.5 + 2.5 * k) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), out * randf_range(3.0, 6.0), randf_range(3.5, 5.0) * size * 0.5,
			1.2 + 0.3 * k, Color(0.45, 0.05, 0.06, 0.55), 2.0, 1.6, 0.0, gh, 0.12)
	gush(p, Vector3(out.x, 0.2, out.z).normalized() if Vector2(out.x, out.z).length() > 0.05 else Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)).normalized(), size * 1.4)
	# Where the column comes down: spatter in a ring round it.
	for k in (8 if close else 4):
		var a := randf() * TAU
		var v := out * randf_range(12.0, 22.0) + Vector3(cos(a), 0, sin(a)) * randf_range(4.0, 10.0)
		var tl := _drop_land_t(p.y - gh, v.y, 0.3)
		_mark(p + _drift(v, 0.3, tl), randf_range(2.0, 4.0), _ichor(true, 0.9), CELL_SPATTER, Vector3(cos(a), 0, sin(a)), 1.0, tl, 0.2)


## The 120 mm AP slug through a creature: a puff of shards and ichor back out of the entry hole;
## if it went `through`, a long tight spray of streaks down the line out of the exit (with a mist
## cone and a couple of carapace shards), and a line of spatter where that spray comes down.
func punch(entry: Vector3, exit: Vector3, dir: Vector3, through: bool, mine: bool) -> void:
	_k = gore_k
	var far := _far(entry)
	if far >= GORE_FAR:
		return
	var near := far < GORE_NEAR
	var col := _ichor(true, 0.95)
	spurt(entry, (-dir * 0.5 + Vector3.UP * 0.4).normalized(), 0.8)
	if near:
		drop(entry, -dir * 3.0, randf_range(0.9, 1.4), 0.35, Color(col.r * 1.4, col.g * 1.2, col.b * 1.2, 0.4), 4.0, 1.0, 0.0, Terrain.ground(entry), 0.35)
	if not through:
		return
	var gh := Terrain.ground(exit)
	var n := (20 if mine else 14) if near else 4
	for k in n:
		var d := (dir + Vector3(randf_range(-0.12, 0.12), randf_range(-0.04, 0.16), randf_range(-0.12, 0.12))).normalized()
		drop(exit, d * randf_range(20.0, 48.0), randf_range(0.2, 0.38), randf_range(0.9, 1.3), col, 0.9, 0.05, 0.1, gh, 1.0, randf_range(0.0, 0.06), 1.0)
	if not near:
		return
	# Heavier globs that fall short, right under the exit hole.
	for k in 4:
		var d := (dir + Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), randf_range(-0.4, 0.4))).normalized()
		drop(exit, d * randf_range(5.0, 12.0), randf_range(0.35, 0.55), 0.9, _ichor(true, 1.0), 0.3, 0.1, 0.05, gh, 1.0, 0.0, 1.0)
	# The mist cone, carried down the line and sinking.
	for k in 3:
		drop(exit + dir * k * 1.5, dir * randf_range(12.0, 22.0), randf_range(1.0, 1.7), 0.4, Color(col.r * 1.4, col.g * 1.2, col.b * 1.2, 0.35), 3.5, 1.2, 0.0, gh, 0.3)
	# Carapace shards flung down the line.
	for k in (3 if mine else 1):
		var v := dir * randf_range(10.0, 20.0) + Vector3(randf_range(-2, 2), randf_range(1.5, 5.0), randf_range(-2, 2))
		_gib(exit, v, randf_range(0.35, 0.7), Color(0.3, 0.12, 0.13) * randf_range(0.7, 1.1), SHELL)
	# Where the spray comes down: a line of directional spatter, born as it lands.
	var flat := Vector3(dir.x, 0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	for k in (4 if mine else 2):
		var v := dir * randf_range(16.0, 44.0)
		var tl := _drop_land_t(exit.y - gh, v.y, 0.9)
		_mark(exit + _drift(v, 0.9, tl), randf_range(1.8, 3.6), _ichor(true, 0.9), CELL_SPATTER, flat, 1.0, tl, 0.15)


## A heavy gush out of a big wound: several pulses of fat globs and streaks a fraction of a
## second apart (born in the future: no CPU queue), a big pool spreading slowly beneath.
func gush(at: Vector3, dir: Vector3, size: float, ichor := true) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	var gh := Terrain.ground(at)
	var sq := sqrt(size / 2.0)
	var pulses := 4 if far < GORE_CLOSE else 2
	for pk in pulses:
		var pw := 1.0 - pk * 0.18
		var t := pk * 0.24 + randf_range(0.0, 0.05)
		for k in 6:
			var d := (dir + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.25), randf_range(-0.35, 0.35))).normalized()
			drop(at, d * randf_range(6.0, 13.0) * pw * sqrt(sq), randf_range(0.4, 0.8) * sq * 0.6, randf_range(0.9, 1.2), _ichor(ichor, 1.0), 0.25, 0.15, 0.06, gh, 1.0, t + randf_range(0.0, 0.08), 1.0)
	for k in 4:
		var v := (dir + Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))) * randf_range(6.0, 12.0) * sqrt(sq)
		var tl := _drop_land_t(at.y - gh, v.y, 0.25)
		_mark(at + _drift(v, 0.25, tl), size * randf_range(0.4, 0.7), _ichor(ichor, 0.9), CELL_DROPS, Vector3.ZERO, 1.0, tl, 0.4)
	_mark(at, size * randf_range(4.5, 6.0), _ichor(ichor, 0.85), CELL_POOL, Vector3.ZERO, 1.0, 0.3, 4.0)


## A Tank-class chewing on a TSF: sparks off the plating, a squirt of dark hydraulic fluid and a
## string of the thing's ichor-slaver. `dir`: out of the hull (zero: any way, a bit up).
func chomp(at: Vector3, dir := Vector3.ZERO) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	if dir == Vector3.ZERO:
		var a := randf() * TAU
		dir = Vector3(cos(a), 0.6, sin(a)).normalized()
	var gh := Terrain.ground(at)
	for k in 2:
		spark(at, (dir + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5))).normalized() * randf_range(12.0, 25.0))
	for k in (3 if far < GORE_CLOSE else 1):
		var d := (dir + Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.4), randf_range(-0.3, 0.3))).normalized()
		drop(at, d * randf_range(6.0, 13.0), randf_range(0.14, 0.24), randf_range(0.5, 0.8), Color(HYDRAULIC, 0.95) if k != 1 else _ichor(true, 0.95), 0.5, 0.0, 0.1, gh, 1.0, 0.0, 1.0)


## A Tank-class tearing a mouthful of plating off (the scraps flicking off the bite): a shard or
## two of torn armour, sparks and a squirt of fluid along `dir` (out of the hull, the way the head
## pulled). Pooled like the rest; nothing past GORE_NEAR, thinner past GORE_CLOSE.
func scrap(at: Vector3, dir: Vector3, big := false) -> void:
	_k = fx_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	if big:
		chomp(at, dir)
		return
	var close := far < GORE_CLOSE
	for k in (3 if close else 1):
		drop(at, (dir + Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.6), randf_range(-0.6, 0.6))).normalized() * randf_range(8.0, 20.0),
			randf_range(0.25, 0.4), randf_range(0.25, 0.45), Color(1.0, randf_range(0.7, 0.95), 0.35, 1.0), 0.5, 0.0, 0.05, Terrain.ground(at))  # (a spark, bigger)
	if close:
		for k in (1 if randf() < 0.5 else 2):
			var g := randf_range(0.45, 0.7)
			_gib(at, (dir + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.8), randf_range(-0.5, 0.5))).normalized() * randf_range(5.0, 11.0),
				randf_range(0.22, 0.4), Color(g, g * 0.98, g * 0.93), SHELL)
		var gh := Terrain.ground(at)
		drop(at, (dir + Vector3(0, 0.3, 0)).normalized() * randf_range(4.0, 8.0), randf_range(0.12, 0.2), 0.6, Color(HYDRAULIC, 0.95), 0.5, 0.0, 0.1, gh, 1.0, 0.0, 1.0)


## Something small crushed flat (a Soldier-class under a foot): a low radial splash, a pool,
## a scrap or two of it.
func splat(at: Vector3, size: float, ichor := true) -> void:
	_k = gore_k
	var far := _far(at)
	var gh := Terrain.ground(at)
	if far < GORE_NEAR:
		var col := _ichor(ichor, 0.95)
		for k in (8 if far < GORE_CLOSE else 3):
			var a := randf() * TAU
			var v := Vector3(cos(a), randf_range(0.1, 0.45), sin(a)) * randf_range(5.0, 12.0) * sqrt(maxf(size, 0.5))
			drop(Vector3(at.x, gh + 0.4, at.z), v, randf_range(0.15, 0.3), 0.5, col, 0.6, 0.0, 0.09, gh, 1.0, 0.0, 1.0)
		if far < GORE_CLOSE:
			for k in 2:
				var a := randf() * TAU
				_gib(Vector3(at.x, gh + 0.5, at.z), Vector3(cos(a) * 5.0, 3.0, sin(a) * 5.0), randf_range(0.25, 0.45) * size, _flesh(ichor), FLESH, true)
	if far < GORE_FAR * 2.0:
		_pool(Vector3(at.x, gh, at.z), size * randf_range(2.0, 3.0), 0.5, ichor)
		if far < GORE_NEAR:
			_mark(at, size * randf_range(3.0, 4.0), _ichor(ichor, 0.85), CELL_DROPS, Vector3.ZERO, 1.0, 0.1, 0.3)


func crush(at: Vector3, dir: Vector3, size := 1.0) -> void:
	_k = gore_k
	var far := _far(at)
	var gh := Terrain.ground(at)
	var g := Vector3(at.x, gh, at.z)
	var f := Vector3(dir.x, 0.0, dir.z)
	f = f.normalized() if f.length_squared() > 0.01 else Vector3(cos(randf() * TAU), 0.0, sin(randf() * TAU))
	var side := Vector3(-f.z, 0.0, f.x)
	if far >= GORE_FAR * 2.0:
		return
	_pool(g, size * randf_range(1.6, 2.2), 0.6, false)
	if far >= GORE_FAR:
		return
	# (the smear: dragged out along the way the foot or the body went, darkest where he was)
	for k in 3:
		_mark(g + f * (0.8 + k * 1.6) * size, size * randf_range(1.1, 1.6), _ichor(false, 0.9 - 0.15 * k), CELL_SMEAR, f, 1.0, 0.05 * k, 0.2)
	_mark(g, size * 1.8, _ichor(false, 0.95), CELL_DROPS, f, 1.0, 0.0, 0.3)
	if far >= GORE_NEAR:
		return
	# (squeezed out sideways: fast, low and flat, down within a few metres)
	for k in (10 if far < GORE_CLOSE else 4):
		var o := side * (1.0 if k % 2 == 0 else -1.0) + f * randf_range(-0.4, 0.6)
		drop(g + Vector3(0, 0.15, 0), o.normalized() * randf_range(5.0, 11.0) + Vector3(0, randf_range(0.3, 1.5), 0), randf_range(0.08, 0.16) * size, 0.45, _ichor(false, 0.95), 0.5, 0.0, 0.12, gh, 1.0, 0.0, 1.0)
	for k in 2:
		_mark(g + side * (1.0 if k == 0 else -1.0) * size * randf_range(1.2, 2.2), size * randf_range(0.7, 1.1), _ichor(false, 0.9), CELL_SPATTER, side * (1.0 if k == 0 else -1.0), 1.0, randf_range(0.1, 0.25), 0.2)
	if far < GORE_CLOSE:
		for k in 2:  # (a scrap of him or his kit, barely off the ground)
			var a := randf() * TAU
			_gib(g + Vector3(0, 0.2, 0), Vector3(cos(a) * 2.5, 1.2, sin(a) * 2.5) + f * 2.0, randf_range(0.1, 0.18) * size, _flesh(false) if k == 0 else Color(0.2, 0.22, 0.16), FLESH if k == 0 else SHELL, k == 0)


## A brief wet puff where a creature came apart (thin, sinking, gone in half a second: in a
## long fight hundreds of these must not pile up into a fog).
func mist(at: Vector3, size: float, col: Color) -> void:
	_k = gore_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	var gh := Terrain.ground(at)
	size = minf(size, 5.0)
	for k in (3 if far < GORE_CLOSE else 1):
		var o := Vector3(randf_range(-1, 1), randf_range(-0.5, 1.0), randf_range(-1, 1)) * size * 0.4
		var c := Color(minf(col.r * 1.4, 1.0), col.g * 1.2, minf(col.b * 1.2, 1.0), randf_range(0.3, 0.42))
		if DefenceFxS.rich():
			c = Color(minf(col.r * 1.1, 1.0), col.g, col.b, randf_range(0.4, 0.5))  # (rich: darker and wetter, not a pink haze)
		drop(at + o, o.normalized() * randf_range(3.0, 6.0), size * randf_range(0.7, 1.0), randf_range(0.35, 0.5), c, 3.5, 0.9, 0.0, gh, 0.35)


## A dry kill's tan dust: a few thin, short-lived puffs that hardly swell (a fight of hundreds of
## kills must not fill the air: a big creature's dust is capped at a few metres).
func dust(at: Vector3, size: float) -> void:
	if SimBout.live != null:
		return  # (the simulator's crude world has no dust)
	_k = fx_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	var gh := Terrain.ground(at)
	var s := minf(size, 5.0)
	for k in 3:
		var o := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.8), randf_range(-1, 1)) * s * 0.4
		drop(at + o, o.normalized() * randf_range(2.0, 4.0) + Vector3(0, 1.0, 0), s * randf_range(0.7, 1.0), randf_range(0.6, 0.9), Color(0.62, 0.55, 0.45, randf_range(0.22, 0.32)), 3.0, 0.8, 0.0, gh, _DUST_FALL)


## Dust hardly falls (the old look: 8 % of the old 14 m/s^2).
const _DUST_FALL := 0.08 * 14.0 / G


## Something small on the ground crushed under a TSF (GROUND DETAIL's smash: a boulder, a fence post,
## a wall, a jizo): a few chunks of it (its colour) kicked along the machine's way, grit, a low puff
## of dust. Pooled like the rest; nothing past GORE_NEAR, one chunk and one puff past GORE_CLOSE.
func rubble(at: Vector3, size: float, col: Color, vel: Vector3) -> void:
	_k = fx_k
	var far := _far(at)
	if far >= GORE_NEAR:
		return
	var gh := Terrain.ground(at)
	var hv := Vector3(vel.x, 0.0, vel.z)
	var push := hv.normalized() * minf(hv.length() * 0.3, 16.0) if hv.length() > 1.0 else Vector3.ZERO
	var close := far < GORE_CLOSE
	var s := clampf(size, 0.5, 3.0)
	for k in (clampi(int(2.0 + s * 1.5), 2, 6) if close else 1):
		var g := randf_range(0.8, 1.12)
		var d := Vector3(randf_range(-1, 1), randf_range(0.5, 1.6), randf_range(-1, 1)).normalized()
		var o := Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4)) * s
		_gib(at + o, d * randf_range(3.0, 8.0) + push, randf_range(0.14, 0.3) * clampf(s, 0.7, 2.6), Color(col.r * g, col.g * g, col.b * g), SHELL if k % 2 else CLOD)
	if close:
		for k in 4:
			var d := Vector3(randf_range(-1, 1), randf_range(0.6, 1.5), randf_range(-1, 1)).normalized()
			drop(at, d * randf_range(5.0, 11.0) + push * 0.5, randf_range(0.1, 0.18), randf_range(0.4, 0.7), Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 0.95), 0.6, 0.0, 0.05, gh)
	var ds := clampf(s * 1.3, 1.2, 4.0)
	for k in (3 if close else 1):
		var o := Vector3(randf_range(-1, 1), randf_range(0.0, 0.6), randf_range(-1, 1)) * ds * 0.4
		drop(Vector3(at.x, gh + 0.6, at.z) + o, o.normalized() * randf_range(1.5, 3.5) + Vector3(0, 1.2, 0) + push * 0.25, ds * randf_range(0.7, 1.0), randf_range(0.7, 1.1),
			Color(0.6, 0.55, 0.47, randf_range(0.26, 0.36)), 3.0, 0.9, 0.0, gh, _DUST_FALL)


## Sparks off armour: bright, quick, stretched.
func spark(at: Vector3, vel: Vector3) -> void:
	_k = fx_k
	drop(at, vel, randf_range(0.12, 0.22), randf_range(0.25, 0.45), Color(1.0, randf_range(0.7, 0.95), 0.35, 1.0), 0.5, 0.0, 0.05, Terrain.ground(at))


## Clods and stones thrown up by a heavy shell (or a rifle round's churn). Dirt, never blood.
func dirt(at: Vector3, size: float, count: int) -> void:
	_k = fx_k
	var far := _far(at)
	if far >= GORE_FAR:
		return
	if far >= GORE_NEAR:
		count = (count + 2) / 3
	for k in count:
		var dir := Vector3(randf_range(-1, 1), randf_range(0.8, 2.0), randf_range(-1, 1)).normalized()
		var g := randf_range(0.28, 0.42)
		_gib(at, dir * randf_range(9.0, 22.0), randf_range(0.25, 0.6) * size / 4.0, Color(g, g * 0.85, g * 0.65), CLOD)


## A heavy AP slug driving into the ground: no burst, a narrow spike of earth and stones thrown
## up and forward along its line (a dense dart digging in), a couple of clods.
func dirt_spike(at: Vector3, dir: Vector3, mine: bool) -> void:
	_k = fx_k
	var far := _far(at)
	if far >= GORE_FAR:
		return
	var gh := Terrain.ground(at)
	var flat := Vector3(dir.x, 0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var near := far < GORE_NEAR
	for k in (9 if near else 4):
		var d := (Vector3.UP * randf_range(1.6, 3.2) + flat * randf_range(0.2, 0.9) + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))).normalized()
		var g := randf_range(0.2, 0.34)
		drop(at, d * randf_range(16.0, 36.0), randf_range(0.35, 0.8), randf_range(0.7, 1.2), Color(g, g * 0.84, g * 0.64, randf_range(0.7, 0.95)), 0.9, 0.6, 0.06, gh)
	# The column of dust it throws up, hanging a moment.
	drop(at + Vector3(0, 1.0, 0), Vector3.UP * 6.0 + flat * 2.0, randf_range(1.6, 2.4), 0.9, Color(0.5, 0.44, 0.36, 0.5), 2.5, 1.6, 0.0, gh, _DUST_FALL)
	if mine or near:
		dirt(at, 2.4, 3 if mine else 1)


## A pool of blood (corpses that bleed out, kills in the distance).
func blood(at: Vector3, size: float, ichor := true) -> void:
	_k = gore_k
	if _far(at) > GORE_FAR * 2.0 and size < 8.0:
		return  # a splash kilometres away: nobody here will ever see it
	_pool(at, size, 1.2, ichor)


## A scorched crater where a round hit the ground: bigger and darker for shells.
func crater(at: Vector3, size: float) -> void:
	_k = fx_k
	var g := randf_range(0.08, 0.14)
	_mark(at, size, Color(g, g * 0.9, g * 0.8, 0.9), CELL_POOL, Vector3.ZERO, 0.0)
	if size > 3.0:
		_mark(at, size * 1.7, Color(0.25, 0.2, 0.15, 0.5), CELL_DROPS, Vector3.ZERO, 0.0)  # thrown dirt ring


## A small 3D crater with debris round it where a heavy round landed (ImpactPits: kind 1 a 155 mm shell, 2 a rocket, 3 a mortar
## bomb, 4 a 46 cm shell; `dir` the way it flew). Pooled, capped, nothing per frame.
## Returns false where it made none (too far, water, a roof): lay the flat crater() there instead.
func pit(at: Vector3, kind: int, dir := Vector3.ZERO) -> bool:
	if ShellImpact.old_look or _pits_off:
		return false  # (--impacts=old: the A/B's before; --pits=off: the new looks without the 3D craters)
	return _pits.pit(at, kind, dir)


## A 36 mm round tearing into the dirt: a long gouge along the line of fire, a lighter
## spray of thrown earth beyond it, and (for your own rounds) a couple of clods in the air.
func churn(at: Vector3, dir: Vector3, mine: bool) -> void:
	if fx_k < 1.0 and randf() > fx_k:
		return
	var flat := Vector3(dir.x, 0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var n := Terrain.normal(at.x, at.z)  # one slope for both marks: they're a few metres apart
	var e := randf_range(0.22, 0.28)
	_churn_mark(mine, at + flat * randf_range(2.0, 3.5), flat, n, Vector3(3.2, 1, 3.8) * randf_range(0.8, 1.2), Color(e, e * 0.78, e * 0.55, 0.45))  # thrown earth
	var g := randf_range(0.06, 0.11)
	_churn_mark(mine, at, flat, n, Vector3(1.6, 1, randf_range(3.5, 5.5)), Color(g, g * 0.75, g * 0.55, 0.95))  # the furrow, over it
	if mine and randf() < 0.5:
		dirt(at, 1.6, 2)


## One GPU-animated billboard. `drag` slows it, `grow` swells it over its life, `stretch` draws
## it as a tapered streak along its motion; it fades and stops at the ground. `fall` scales
## gravity (mist sinks slowly, dust hangs), `delay` holds its birth back (pulses, no queue),
## `wet` 1 gives it a glossy highlight (blood and fluids).
func drop(at: Vector3, vel: Vector3, size: float, life: float, col: Color, drag: float, grow: float, stretch: float, ground: float, fall := 1.0, delay := 0.0, wet := 0.0) -> void:
	if _k < 1.0 and randf() > _k:
		return
	var i := _next_drop
	_next_drop = (i + 1) % _drop_n
	_frame_drops += 1
	# The basis carries the drop's parameters (the shader reads them, nothing else uses them).
	var b := Basis(Vector3(size, life, drag), Vector3(ground - at.y, grow, stretch), Vector3(fall, wet, 1))
	_drop_mm.set_instance_transform(i, Transform3D(b, at))
	_drop_mm.set_instance_color(i, col)
	_drop_mm.set_instance_custom_data(i, Color(vel.x, vel.y, vel.z, _now + delay))


# --- internals ---

## BETA ichor (dark crimson, some of it purple) or human blood, `a` its alpha.
func _ichor(ichor: bool, a: float) -> Color:
	if ichor:
		var p := randf()
		return Color(randf_range(0.12, 0.2), randf_range(0.003, 0.008), lerpf(0.01, 0.026, p), a)
	return Color(randf_range(0.2, 0.3), randf_range(0.005, 0.015), randf_range(0.005, 0.012), a)


## Wet flesh: dark crimson-purple, a few paler torn bits.
func _flesh(ichor: bool) -> Color:
	if randf() < 0.8:
		return Color(randf_range(0.24, 0.36), randf_range(0.015, 0.035), randf_range(0.025, 0.05) if ichor else 0.02)
	return Color(0.45, 0.17, 0.17)


## When a drop thrown at vertical speed vy from h above the ground lands (gravity only; the drag
## barely matters over its short flight), and how far it has drifted by then.
func _drop_land_t(h: float, vy: float, _drag: float) -> float:
	return _fall_t(h, vy)


func _drift(v: Vector3, drag: float, t: float) -> Vector3:
	var e := (1.0 - exp(-drag * t)) / drag if drag > 0.001 else t
	return Vector3(v.x * e, 0, v.z * e)


## A pool: a dark wide stain spreading out, a thicker wet centre over it.
func _pool(at: Vector3, size: float, spread: float, ichor := true) -> void:
	_mark(at, size, _ichor(ichor, 0.85), CELL_POOL, Vector3.ZERO, 1.0, 0.0, spread)
	_mark(at + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)) * size, size * 0.55, _ichor(ichor, 0.9) * Color(0.8, 1, 1), CELL_DROPS if randf() < 0.3 else CELL_POOL, Vector3.ZERO, 1.0, 0.1, spread * 1.4)


func _churn_mark(mine: bool, at: Vector3, fwd: Vector3, n: Vector3, scale: Vector3, col: Color) -> void:
	var pool: Dictionary = _churn[mine]
	var cm: MultiMesh = pool["mm"]
	var z := (fwd - n * fwd.dot(n)).normalized()
	var x := n.cross(z)
	var b := Basis(x * scale.x, n, z * scale.z)
	var gh := Terrain.ground(at)
	var i: int = pool["next"]
	cm.set_instance_transform(i, Transform3D(b, Vector3(at.x, gh + 0.2 + randf() * 0.08, at.z)))
	cm.set_instance_color(i, col)
	pool["next"] = (i + 1) % cm.instance_count


## A ground decal. `dir` (flat) points along the spatter's travel (zero: any way round);
## `blood` 1 ages (darkens as it dries), 0 doesn't; `delay` holds it back until its drops
## land; `spread` is how long it takes to grow out to full size.
func _mark(at: Vector3, size: float, col: Color, cell: int, dir: Vector3, blood := 1.0, delay := 0.0, spread := 0.0) -> void:
	if _k < 1.0 and randf() > _k:
		return
	var gh := Terrain.ground(at)
	var n := Terrain.normal(at.x, at.z)
	var f := dir if dir != Vector3.ZERO else Vector3(cos(randf() * TAU), 0, sin(randf() * TAU))
	var z := (f - n * f.dot(n)).normalized()
	var x := n.cross(z)
	var stretch := 1.25 if cell == CELL_SPATTER or cell == CELL_SMEAR else 1.0
	var b := Basis(x * size, n, z * size * stretch)
	_mark_mm.set_instance_transform(_next_mark, Transform3D(b, Vector3(at.x, gh + 0.25 + randf() * 0.1, at.z)))
	_mark_mm.set_instance_color(_next_mark, col)
	_mark_mm.set_instance_custom_data(_next_mark, Color(cell, _now + delay, blood, spread))
	_next_mark = (_next_mark + 1) % _mark_n


## Horizontal distance from this machine's pilot (INF-safe when there is none yet).
func _far(at: Vector3) -> float:
	var me = Game.player
	if me == null:
		return 0.0
	var mp: Vector3 = me.pos
	return Vector2(at.x - mp.x, at.z - mp.z).length()


func _gib(pos: Vector3, vel: Vector3, size: float, col: Color, shape := CLOD, bleed := false) -> void:
	if _k < 1.0 and randf() > _k:
		return
	var i: int
	if not _free_gibs.is_empty():
		i = _free_gibs.pop_back()
	elif _rest_n > 0:  # recycle the chunk that has lain longest
		i = _rest_slot[_rest_head]
		_rest_head = (_rest_head + 1) % MAX_GIBS
		_rest_n -= 1
	else:  # everything is in the air: take one of those
		i = _gibs[0]
		_unfly(i)
	if i >= _gib_hi:
		_gib_hi = i + 1
		_gib_mm.visible_instance_count = _gib_hi
	_gib_mm.set_instance_color(i, col)
	_g_size[i] = clampf(size, 0.12, 2.6)  # even a Destroyer comes apart in pieces, not crates
	_g_shape[i] = shape + 4 * (randi() & 3)
	_g_bleed[i] = 1 if bleed else 0
	_g_hops[i] = 0
	_g_axis[i] = randf() * TAU
	_g_yaw[i] = randf() * TAU
	# Heavy pieces turn over slowly: a lump, not a flake.
	_g_spin[i] = randf_range(2.0, 6.0) / sqrt(maxf(_g_size[i], 0.3)) * (1.0 if randf() < 0.5 else -1.0)
	_g_ang[i] = randf() * TAU
	_g_end[i] = _now + randf_range(22.0, 38.0) * life_k
	_fly_at[i] = _gibs.size()
	_gibs.append(i)
	_launch(i, pos, vel, _now)


## Start a flight at time t0: find where it comes down (the ground under the start, then under
## that landing spot), write it to the instance and file the landing on the wheel.
func _launch(i: int, p: Vector3, v: Vector3, t0: float) -> void:
	var sh := _g_shape[i] & 3
	var lift := _g_size[i] * (0.26 if sh == SHELL else (0.14 if sh == LIMB else 0.32))  # centre above the ground, lying there
	var hl := Terrain.ground(p) + lift
	var t := _fall_t(p.y - hl, v.y)
	hl = Terrain.ground(Vector3(p.x + v.x * t, p.y, p.z + v.z * t)) + lift
	t = _fall_t(p.y - hl, v.y)
	_g_p0[i] = p
	_g_v0[i] = v
	_g_t0[i] = t0
	_g_hl[i] = hl
	_write(i, p, v, t0, 0, Vector3(0, 0, hl - p.y))
	_g_gen[i] = (_g_gen[i] + 1) & 0xFFFFF
	_g_next[i] = t0 + t
	_file(i)


## The instance: its basis carries the shader's parameters (size, tumble axis, yaw | start angle,
## spin, variant, shape and mode | landing height, or slope and when it's gone), custom data the
## velocity and start time.
func _write(i: int, p: Vector3, v: Vector3, t0: float, mode: int, extra: Vector3) -> void:
	var code := (_g_shape[i] >> 2) * 16 + (_g_shape[i] & 3) * 4 + mode
	var b := Basis(Vector3(_g_size[i], _g_axis[i], _g_yaw[i]), Vector3(_g_ang[i], _g_spin[i], code), extra)
	_gib_mm.set_instance_transform(i, Transform3D(b, p))
	_gib_mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, t0))


## Seconds to fall from h above the landing height, starting at vertical speed vy.
func _fall_t(h: float, vy: float) -> float:
	var disc := vy * vy + 2.0 * G * h
	if disc <= 0.0:
		return 0.0
	return maxf((vy + sqrt(disc)) / G, 0.0)


func _file(i: int) -> void:
	var b := maxi(int(_g_next[i] / WHEEL_DT), _wheel_at + 1)
	b = mini(b, _wheel_at + WHEEL_N)  # too far ahead: re-filed when this bucket comes round
	_wheel[b % WHEEL_N].append(i | (_g_gen[i] << 11))


## Down with a thud: one small hop if it hit hard, else a short slide to a stop, falling flat.
func _land(i: int) -> void:
	var tl := _g_next[i]
	var t := tl - _g_t0[i]
	var v0 := _g_v0[i]
	var p := _g_p0[i] + v0 * t
	p.y = _g_hl[i]
	var v := Vector3(v0.x, v0.y - G * t, v0.z)
	_g_ang[i] = _g_ang[i] + _g_spin[i] * t
	if v.y < -9.0 and _g_hops[i] < 1:
		_g_hops[i] += 1
		_g_spin[i] *= 0.4
		_launch(i, p, Vector3(v.x * 0.35, -v.y * 0.16, v.z * 0.35), tl)  # thud and a little hop
		return
	var n := Terrain.normal(p.x, p.z)
	var vh := Vector3(v.x, 0, v.z) * 0.45
	_write(i, p, vh, tl, 1, Vector3(-n.x / maxf(n.y, 0.3), -n.z / maxf(n.y, 0.3), _g_end[i]))
	_unfly(i)
	_g_gen[i] = (_g_gen[i] + 1) & 0xFFFFF  # nothing more to wake it for
	_rest_slot[(_rest_head + _rest_n) % MAX_GIBS] = i
	_rest_n += 1
	if _g_bleed[i] == 1 and randf() < 0.7:  # flesh leaves a smear where it stops
		var s := _g_size[i]
		var stop := p + vh / SLIDE_K
		if vh.length() > 1.5:
			_mark(stop - vh / SLIDE_K * 0.4, s * randf_range(2.0, 3.0), _ichor(true, 0.85), CELL_SMEAR, vh.normalized(), 1.0, tl + 0.1 - _now, 0.3)
		else:
			_mark(stop, s * randf_range(1.6, 2.6), _ichor(true, 0.85), CELL_DROPS, Vector3.ZERO, 1.0, tl - _now, 0.25)


const SLIDE_K := 10.0  # slide friction (1/s); the shader's too
const SINK_S := 3.0  # a resting chunk sinks into the ground over its last seconds (the shader's too)


## Take a slot off the flying list (swap the last one into its place: no shifting).
func _unfly(i: int) -> void:
	var k := _fly_at[i]
	if k < 0:
		return
	var last := _gibs[_gibs.size() - 1]
	_gibs[k] = last
	_fly_at[last] = k
	_gibs.resize(_gibs.size() - 1)
	_fly_at[i] = -1


func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_step(dt)
	if Game.player and get_parent() and get_parent().get_parent():
		var m = Game.player.get_parent()
		if m and m.has_method("_prof"):
			m._prof("gore", t0)


func _step(dt: float) -> void:
	_now += dt
	_frame_drops = 0
	_frame_chips = 0
	_frame_bursts = 0
	_frame_spurts = 0
	var dn := maxi(int(MAX_DROPS * maxf(gore_k, fx_k)), 256)
	if dn != _drop_n:  # (the graphics page changed: a shorter ring, the rest not drawn)
		_drop_n = dn
		_next_drop = 0
		_drop_mm.visible_instance_count = dn if dn < MAX_DROPS else -1
		_mark_n = maxi(int(MAX_MARKS * maxf(gore_k, fx_k)), 256)
		_next_mark = 0
		_mark_mm.visible_instance_count = _mark_n if _mark_n < MAX_MARKS else -1
	if not _gib_cut and _now > 5.0:  # (the first seconds: all of them, so the shader's ready; from here only as far as the highest in use)
		_gib_cut = true
		var free := {}
		for i in _free_gibs:
			free[i] = true
		_gib_hi = MAX_GIBS
		while _gib_hi > 0 and free.has(_gib_hi - 1):
			_gib_hi -= 1
		_gib_mm.visible_instance_count = _gib_hi
	elif _gib_hi > 0 and _gib_cut and _free_gibs.size() == MAX_GIBS:
		_gib_hi = 0
		_gib_mm.visible_instance_count = 0
	_drop_mat.set_shader_parameter("now", _now)
	_mark_mat.set_shader_parameter("now", _now)
	_chunk_mat.set_shader_parameter("now", _now)
	# (Tank-class clinging to a TSF: MechModel times their scraps to each one's bite, scrap().)
	# Resting chunks expire oldest-landed first, straight off the front of the ring (they have
	# sunk into the ground by then).
	while _rest_n > 0:
		var r := _rest_slot[_rest_head]
		if _g_end[r] > _now:
			break
		_rest_head = (_rest_head + 1) % MAX_GIBS
		_rest_n -= 1
		_gib_mm.set_instance_transform(r, _GONE)
		_free_gibs.append(r)
	# Landings due: only the chunks touching down this frame cost anything.
	var cur := int(_now / WHEEL_DT)
	if _wheel_at < 0:
		_wheel_at = cur - 1
	var from := maxi(_wheel_at + 1, cur - WHEEL_N + 1)
	_wheel_at = cur
	for b in range(from, cur + 1):
		var bucket := _wheel[b % WHEEL_N]
		if bucket.is_empty():
			continue
		_wheel[b % WHEEL_N] = PackedInt32Array()
		for e in bucket:
			var i: int = e & 2047
			if (e >> 11) != _g_gen[i]:
				continue  # rescheduled or recycled since
			if _g_next[i] > _now:
				_file(i)  # filed early (it was over the wheel's horizon)
			else:
				_land(i)


# --- meshes, shaders and the decal atlas ---

## Four irregular faceted shapes in one mesh; UV.x carries the shape id.
static func _chunks() -> ArrayMesh:
	if _chunk_mesh:
		return _chunk_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# FLESH: a lumpy icosahedron, a bit flattened.
	var t := (1.0 + sqrt(5.0)) / 2.0
	var iv := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var fi := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var lump: Array[Vector3] = []
	for v in iv:
		lump.append((v as Vector3).normalized() * rng.randf_range(0.32, 0.6) * Vector3(1.15, 0.7, 0.95))
	for k in range(0, fi.size(), 3):
		_tri(st, lump[fi[k]], lump[fi[k + 1]], lump[fi[k + 2]], FLESH)
	# SHELL: a curved, jagged plate of carapace (domed top, flat underside).
	var rim: Array[Vector3] = []
	var nr := 7
	for k in nr:
		var a := TAU * k / nr + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.34, 0.66)
		rim.append(Vector3(cos(a) * r * 1.1, -0.04 + 0.14 * r, sin(a) * r * 0.8))
	var top := Vector3(0.05, 0.3, 0.0)
	var bot := Vector3(0.0, -0.2, 0.0)
	for k in nr:
		var a0: Vector3 = rim[k]
		var a1: Vector3 = rim[(k + 1) % nr]
		var b0 := a0 + Vector3(0, -0.2, 0)
		var b1 := a1 + Vector3(0, -0.2, 0)
		_tri(st, top, a1, a0, SHELL)
		_tri(st, bot, b0, b1, SHELL)
		_tri(st, a0, a1, b1, SHELL)
		_tri(st, a0, b1, b0, SHELL)
	# CLOD: a jittered cube (stone / earth).
	var cv: Array[Vector3] = []
	for k in 8:
		var c := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1) * 0.4
		cv.append(c + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12)))
	for q in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_tri(st, cv[q[0]], cv[q[1]], cv[q[2]], CLOD)
		_tri(st, cv[q[0]], cv[q[2]], cv[q[3]], CLOD)
	# LIMB: a torn length of leg or spine, kinked, tapering to a point (a pentagonal spike).
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for k in 5:
		var a := TAU * k / 5.0
		ring0.append(Vector3(cos(a) * 0.2, sin(a) * 0.17, -0.62) * rng.randf_range(0.85, 1.15))
		ring1.append(Vector3(cos(a) * 0.13 + 0.06, sin(a) * 0.11 + 0.04, 0.1))
	var tip := Vector3(0.0, -0.05, 0.75)
	var butt := Vector3(0.0, 0.0, -0.7)
	for k in 5:
		var k1 := (k + 1) % 5
		_tri(st, ring0[k], ring0[k1], ring1[k1], LIMB)
		_tri(st, ring0[k], ring1[k1], ring1[k], LIMB)
		_tri(st, ring1[k], ring1[k1], tip, LIMB)
		_tri(st, ring0[k1], ring0[k], butt, LIMB)
	_chunk_mesh = st.commit()
	return _chunk_mesh


## One flat-shaded triangle facing out of the shape's centre (winding fixed up here).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, shape: int) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	for v in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(shape, 0))
		st.add_vertex(v)


## The chunks' textures (the Developer 2026-11-08: "can you add textures to the gore chunks that come off? from gpt"): GPT's
## 2x2 atlas (art-inbox/gore-chunk-atlas-20261108132949.png: flesh, carapace, clod, sinew, one per shape), baked by
## each tile's own mean to a detail map at mean 0.4 (tools: the scratch gore_tex.py recipe) so the creature's tint (COLOR)
## still sets the colour: ALBEDO = COLOR x tex x 2.5. Box-projected from the chunk's own shape (the sinew's fibres along
## the limb), so it tumbles with it.
const CHUNK_ATLAS := preload("res://assets/fx/gore_chunk_atlas.png")


static func _chunk_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode vertex_lighting, cull_disabled, skip_vertex_transform;
uniform float now;
uniform float grav = 24.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying float v_rough;
varying vec3 v_lp;
varying vec3 v_ln;
varying flat float v_shape;
const float TEX_K = 0.8;  // atlas tiles a unit of the chunk's own shape
const float SLIDE_K = 10.0;
const float SINK_S = 3.0;
mat3 axis_rot(vec3 a, float g) {
	float c = cos(g);
	float s = sin(g);
	float k = 1.0 - c;
	return mat3(vec3(c + a.x * a.x * k, a.y * a.x * k + a.z * s, a.z * a.x * k - a.y * s),
		vec3(a.x * a.y * k - a.z * s, c + a.y * a.y * k, a.z * a.y * k + a.x * s),
		vec3(a.x * a.z * k + a.y * s, a.y * a.z * k - a.x * s, c + a.z * a.z * k));
}
void vertex() {
	mat4 m = MODEL_MATRIX;
	float sz = m[0].x;
	float code = floor(m[1].z + 0.5);
	float variant = floor(code / 16.0);
	code -= variant * 16.0;
	float shape = floor(code / 4.0);
	float mode = code - shape * 4.0;
	float t = max(now - INSTANCE_CUSTOM.w, 0.0);
	vec3 v0 = INSTANCE_CUSTOM.xyz;
	vec3 p = m[3].xyz;
	float ang = m[1].x;
	if (mode < 0.5) {  // flying: the arc and the tumble, stopped at the landing height
		p += v0 * t;
		p.y = max(p.y - 0.5 * grav * t * t, m[3].y + m[2].z);
		ang += m[1].y * t;
	} else {  // a short slide to a stop on the slope, falling flat, lying there, then sinking away
		vec2 d = v0.xz * (1.0 - exp(-SLIDE_K * t)) / SLIDE_K;
		p.xz += d;
		p.y += dot(m[2].xy, d);
		ang = mix(ang, round(ang / PI) * PI, 1.0 - exp(-18.0 * t));
		float k = clamp((now - (m[2].z - SINK_S)) / SINK_S, 0.0, 1.0);
		p.y -= sz * 0.6 * k;
		sz *= 1.0 - 0.4 * k;
	}
	if (abs(UV.x - shape) > 0.5) {
		sz = 0.0;  // not this instance's shape: collapsed, never rasterised
	}
	// Four squashes of each shape: no two lumps alike.
	vec3 sq = variant < 0.5 ? vec3(1.0) : (variant < 1.5 ? vec3(1.35, 0.75, 0.9) : (variant < 2.5 ? vec3(0.8, 1.1, 1.3) : vec3(1.2, 0.65, 1.25)));
	float cy = cos(m[0].z);
	float sy = sin(m[0].z);
	mat3 r = mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy)) * axis_rot(vec3(cos(m[0].y), 0.0, sin(m[0].y)), ang);
	v_lp = VERTEX * sq;
	v_ln = NORMAL / sq;
	v_shape = shape;
	VERTEX = (VIEW_MATRIX * vec4(p + r * (VERTEX * sq * sz), 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(r * (NORMAL / sq), 0.0)).xyz);
	v_rough = shape < 0.5 ? 0.25 : (shape > 2.5 ? 0.45 : 0.7);
}
void fragment() {
	vec3 an = abs(v_ln);
	vec2 c = (an.x > an.y && an.x > an.z) ? v_lp.yz : (an.y > an.z ? v_lp.xz : v_lp.xy);
	c *= TEX_K;
	vec2 tile = vec2(mod(v_shape, 2.0), floor(v_shape / 2.0)) * 0.5;
	vec2 uv = tile + (fract(c) * 0.96 + 0.02) * 0.5;
	vec3 tx = textureGrad(atlas, uv, dFdx(c) * 0.48, dFdy(c) * 0.48).rgb;
	ALBEDO = COLOR.rgb * tx * 2.5;
	ROUGHNESS = v_rough;
	SPECULAR = 0.65 - v_rough * 0.4;  // flesh is wet
}
"""
	return sh


static func _drop_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, skip_vertex_transform;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
uniform float now;
uniform float grav = 24.0;
varying float v_alpha;
varying float v_hard;
varying float v_wet;
varying vec2 v_dir;
void vertex() {
	mat4 m = MODEL_MATRIX;
	float sz = m[0].x;
	float life = m[0].y;
	float drag = m[0].z;
	float ground = m[3].y + m[1].x;
	float grow = m[1].y;
	float stretch = m[1].z;
	float t = now - INSTANCE_CUSTOM.w;
	v_hard = 0.0;
	v_wet = m[2].y;
	v_dir = vec2(0.0);
	if (t < 0.0 || t > life) {
		VERTEX = vec3(0.0);
		v_alpha = 0.0;
	} else {
		vec3 v0 = INSTANCE_CUSTOM.xyz;
		float e = drag > 0.001 ? (1.0 - exp(-drag * t)) / drag : t;
		float g = grav * m[2].x;
		vec3 p = m[3].xyz + v0 * e;
		p.y -= 0.5 * g * t * t;
		vec3 vel = v0 * exp(-drag * t) - vec3(0.0, g * t, 0.0);
		float under = ground - p.y;
		p.y = max(p.y, ground + 0.12);
		float k = t / life;
		v_alpha = COLOR.a * (1.0 - k * k * k) * clamp(1.0 - under * 1.5, 0.0, 1.0);
		vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		vec2 vv = (VIEW_MATRIX * vec4(vel, 0.0)).xy;
		float s = sz * (1.0 + grow * k);
		vec2 q = VERTEX.xy * s;
		float sp = length(vv);
		if (stretch > 0.0 && sp > 0.5) {
			vec2 d = vv / sp;
			vec2 nrm = vec2(-d.y, d.x);
			q = d * dot(VERTEX.xy, d) * s * (1.0 + stretch * sp) + nrm * dot(VERTEX.xy, nrm) * s;
			v_hard = 1.0;
			v_dir = vec2(d.x, -d.y);  // in UV space (UV.y runs down)
		}
		VERTEX = vp + vec3(q, 0.0);
	}
}
void fragment() {
	vec2 c = UV - 0.5;
	float r;
	if (v_hard > 0.5) {
		// A tapered streak: a round head leading, the tail thinning behind it.
		float along = dot(c, v_dir) * 2.0;
		float side = dot(c, vec2(-v_dir.y, v_dir.x)) * 2.0;
		float w = mix(0.3, 1.0, smoothstep(-1.0, 0.4, along));
		r = length(vec2(along, side / w));
	} else {
		r = length(c) * 2.0;
	}
	float m = 1.0 - smoothstep(mix(0.15, 0.7, v_hard), 1.0, r);
	// Wet: a glossy fleck off-centre, darker at the rim.
	float hl = v_wet * smoothstep(0.45, 0.0, length(c - vec2(-0.12, -0.14)) * 2.0);
	ALBEDO = COLOR.rgb * (1.0 - v_wet * 0.35 * r) + vec3(0.07, 0.03, 0.035) * hl;
	ALBEDO *= 1.0 - wx_ground.z;
	ALPHA = v_alpha * m;
}
"""
	return sh


static func _mark_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;/*off_trench*/
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform float now;
varying vec4 v_c;
void vertex() {
	v_c = INSTANCE_CUSTOM;
}
void fragment() {
	float age = now - v_c.y;
	if (age < 0.0) {
		discard;
	}
	float cell = v_c.x;
	vec2 uv = (clamp(UV, 0.01, 0.99) + vec2(mod(cell, 2.0), floor(cell / 2.0))) * 0.5;
	vec4 tx = texture(atlas, uv);
	// Growth: the field's threshold falls, so pools spread out and spatter runs outward.
	float grow = v_c.w > 0.0 ? clamp(age / v_c.w, 0.0, 1.0) : 1.0;
	grow = 1.0 - (1.0 - grow) * (1.0 - grow);
	float th = mix(0.9, 0.1, grow);
	float a = smoothstep(th, th + 0.05, tx.r);
	if (a <= 0.01) {
		discard;
	}
	vec3 col = COLOR.rgb;
	if (v_c.z > 0.5) {
		// Blood: thicker where it pooled; wet and red at first, drying to a dark brown crust.
		float dry = smoothstep(4.0, 50.0, age);
		col *= mix(1.15, 0.7, tx.g);
		col = mix(col, col * vec3(0.5, 0.45, 0.42) + vec3(0.03, 0.02, 0.015), dry);
	}
	ALBEDO = col * (1.0 - wx_ground.z);
	ALPHA = a * COLOR.a;
}
""".replace("/*off_trench*/", off_trench())
	return sh


## The decal atlas: 2 x 2 cells of 64 px. R is a growth field (the shader shows R above a
## falling threshold), G how thick the blood lies. Cells: a lumpy pool; directional spatter
## (a blob with streaks and satellite drops running toward +z); a cluster of drops; a smear.
static func _make_atlas() -> ImageTexture:
	var cs := 64
	var img := Image.create(cs * 2, cs * 2, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.09
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	# Shapes per cell: ellipses {c: centre, r: radii (x, y), w: weight (lower: shown later)}.
	var cells := []
	# 0: pool: a few overlapping lobes.
	var pool := [{"c": Vector2(0, 0), "r": Vector2(0.62, 0.58), "w": 1.0}]
	for k in 5:
		var a := rng.randf() * TAU
		pool.append({"c": Vector2(cos(a), sin(a)) * rng.randf_range(0.3, 0.5), "r": Vector2.ONE * rng.randf_range(0.18, 0.3), "w": 0.8})
	cells.append(pool)
	# 1: spatter toward +y (the quad's +z): a blob, streaks fanning out, satellites.
	var sp := [{"c": Vector2(0, -0.5), "r": Vector2(0.32, 0.26), "w": 1.0}]
	for k in 16:
		var along := rng.randf_range(-0.3, 0.9)
		var side := rng.randf_range(-1, 1) * (0.15 + 0.5 * (along + 0.3))
		var len := rng.randf_range(0.06, 0.2) * (1.2 - along * 0.4)
		var wid := rng.randf_range(0.03, 0.07) * (1.1 - along * 0.5)
		sp.append({"c": Vector2(side, along), "r": Vector2(wid, len), "w": 0.95 - 0.35 * (along + 0.3)})
	cells.append(sp)
	# 2: drops scattered round a small centre.
	var dr := [{"c": Vector2(0, 0), "r": Vector2(0.22, 0.2), "w": 1.0}]
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.15, 0.85)
		dr.append({"c": Vector2(cos(a), sin(a)) * r, "r": Vector2.ONE * rng.randf_range(0.03, 0.09) * (1.2 - r * 0.6), "w": 1.0 - 0.4 * r})
	cells.append(dr)
	# 3: a smear: long, tapering, with a couple of drips beside it.
	var sm := []
	for k in 7:
		var y := -0.75 + k * 0.24
		sm.append({"c": Vector2(rng.randf_range(-0.04, 0.04), y), "r": Vector2(0.22 - k * 0.022, 0.2), "w": 1.0 - k * 0.05})
	for k in 4:
		sm.append({"c": Vector2(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.6, 0.7)), "r": Vector2.ONE * rng.randf_range(0.03, 0.06), "w": 0.8})
	cells.append(sm)
	for ci in 4:
		var ox := (ci % 2) * cs
		var oy := (ci / 2) * cs
		var nz := PackedFloat32Array()
		nz.resize(cs * cs)
		for py in cs:
			for px in cs:
				nz[py * cs + px] = noise.get_noise_2d(px + ci * 97, py)
		var field := PackedFloat32Array()
		field.resize(cs * cs)
		# Each shape only touches the pixels in its own box.
		for sh in cells[ci]:
			var c: Vector2 = sh["c"]
			var r: Vector2 = sh["r"]
			var w: float = sh["w"]
			var x0 := clampi(int((c.x - r.x * 1.5 + 1.0) * 0.5 * cs), 0, cs - 1)
			var x1 := clampi(int((c.x + r.x * 1.5 + 1.0) * 0.5 * cs) + 1, 0, cs - 1)
			var y0 := clampi(int((c.y - r.y * 1.5 + 1.0) * 0.5 * cs), 0, cs - 1)
			var y1 := clampi(int((c.y + r.y * 1.5 + 1.0) * 0.5 * cs) + 1, 0, cs - 1)
			for py in range(y0, y1 + 1):
				for px in range(x0, x1 + 1):
					var p := Vector2((px + 0.5) / cs * 2.0 - 1.0, (py + 0.5) / cs * 2.0 - 1.0)
					var d := ((p - c) / r).length()
					var k := py * cs + px
					field[k] = maxf(field[k], (1.0 - d * (1.0 + nz[k] * 0.35)) * w)
		for py in cs:
			for px in cs:
				var k := py * cs + px
				var p := Vector2((px + 0.5) / cs * 2.0 - 1.0, (py + 0.5) / cs * 2.0 - 1.0)
				var edge := clampf(1.0 - maxf(absf(p.x), absf(p.y)), 0.0, 1.0)  # nothing at the cell border
				var f := clampf(field[k] * 1.6, 0.0, 1.0) * minf(edge * 8.0, 1.0)
				var thick := clampf(f * 1.4 - 0.3 + nz[k] * 0.2, 0.0, 1.0)
				img.set_pixel(ox + px, oy + py, Color(f, thick, 0, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A ragged blotch (the churn's): soft-edged, a few lumps, so it doesn't read as a circle.
func _blotch() -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.18
	for y in size:
		for x in size:
			var d := Vector2(x - size * 0.5 + 0.5, y - size * 0.5 + 0.5).length() / (size * 0.5)
			var a := clampf((1.0 - d) * 2.2 + noise.get_noise_2d(x, y) * 0.9, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, roundf(a * 3.0) / 3.0))
	return ImageTexture.create_from_image(img)
