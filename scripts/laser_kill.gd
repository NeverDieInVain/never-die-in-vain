class_name LaserKill
extends Node3D
## A TSF KILLED BY A LASER-CLASS BEAM (the Developer 2026-10-25: "maybe a visible hole punched through the
## cockpit, then it bursts into flames like now, or maybe just full-on explodes. Up to you"). Before this a
## lased machine got the small 0.6 fireball a lost limb gets and fell, whole; now the beam reads:
##
##   THE BURN-THROUGH (the beam arriving: struck()). Where it struck (the cockpit block, the reactor at the
##   back of the torso, or a jump unit's tanks) a ragged, molten-lipped hole is punched clean through the
##   machine along the beam's line: visible from both sides, the lip glowing white-hot and cooling through
##   orange to a dull red and then black char over COOL_S, the inside of the shell lit by it. A white flash at
##   the entry, a jet of sparks and molten spray out of the exit side, an orange light in the hole.
##   The hole is the machine's own armour with a discard mask (shaders/mech.gdshader with a cylinder cut out
##   of it: holed_shader(), the same code with the hole's lines added, on a copy of the part's material, only
##   for the dying machine's parts the line passes near): no new geometry. The mask lives in each part's own
##   frame (instance uniforms hole_c / hole_a / hole_heat), so it rides the falling, toppling hulk.
##
##   Then, `delay` s later (as the burn ends: 0.35 s for a wingmate, CockpitDeath.LASER_BLOW for a pilot, the
##   moment the machine went up before), ONE OF TWO OUTCOMES, picked per kill (roll()):
##     BURN   it bursts into flames (a fireball out of the hole) and the hulk falls burning: fire pouring out
##            of the hole and gouting from the hips and shoulders, smoke, for BURN_S;
##     BLAST  a catastrophic explosion tears it apart: the self-destruct's breakup (TsfDebris.breakup) at a
##            laser's scale (BLAST_SIZE; a Heavy Laser-class's beam HEAVY_BLAST_SIZE). No BETA killed, nobody
##            hurt: it's the machine going up, not a self-destruct charge.
##   The odds (SPOTS): the cockpit block 60 % of hits, 25 % its blast; the reactor 25 %, 60 %; a jump unit's
##   tanks 15 %, 75 %: about 41 % blasts in all. A Heavy Laser-class's beam: +30 % on each (to 90 % at most),
##   about 69 % in all, and a hole half again as wide (HEAVY_R).
##
## Every machine sees the same kill: the machine the pilot's death belongs to (the host for the AI wing, a
## human's own machine for them) rolls it and sends fx "lk" (Net.send_fx: a = the beam's source, b = (slot,
## code, delay)); the others play it from that on their own copy of the machine (on_fx). It replaces the
## "boom" those deaths sent (NET_PROTOCOL 78). The breakup's seed is the slot and the code: the same pieces
## everywhere. A BLAST also goes into the FLIGHT RECORDER as a self-destruct-sized event (radius 0: it kills
## nothing), so the KIA replay tears the machine apart too.
##
## Cheap (a mass volley killing several machines at once): one node for the mission (inst, under
## Game.world_root: its local frame is world coordinates); the sparks are one pooled MultiMesh (SPARK_N
## streaks, stepped on the CPU while any fly); the fire, smoke and flashes are Bombing's pooled billboards;
## at most LIGHTS lights (none at PARTICLES under REDUCED). The holed material is made once per kill per
## armour material (a handful), its shader once a run (and warmed at the mission's load: warm_items()).
## Per frame per burning machine: a few transforms and, at HEAT_HZ, the parts' heat. --lkprof prints the
## strike's cost (LASERKILL PROF); --lklog the kills (LASERKILL lines).

const HOLE_R := 1.25  # m: the hole's radius (a Laser-class's beam)
const HEAVY_R := 1.9  # (a Heavy Laser-class's)
const HOLE_DEPTH := 4.5  # m either side of the struck point the cut goes (clean through the torso, not the legs below)
const GROW_S := 0.22  # s the hole takes to open to its size
const COOL_S := 7.0  # s the lip takes to cool to black
const HEAT_HZ := 12.0
const BURN_S := 9.0  # s the BURN outcome's fire pours out
const BLAST_SIZE := 0.82  # (Bombing.explosion's size; a self-destruct's is 1.0)
const HEAVY_BLAST_SIZE := 1.05
const BURST_SIZE := 0.42  # the BURN outcome's fireball (the old laser death's was 0.6, from the machine's middle)
const SPARK_N := 320  # pooled streaks (sparks and molten spray: ~60 a kill)
const LIGHTS := 3
const MAX_LIVE := 12  # burning machines tracked at once (the oldest let go)
const OUT_BURN := 0
const OUT_BLAST := 1
## The spots a beam strikes: [name, share of hits, the blast's odds].
const SPOTS := [["cockpit", 0.6, 0.25], ["reactor", 0.25, 0.6], ["fuel", 0.15, 0.75]]
const HEAVY_BONUS := 0.3
## Every TSF a beam kills blows apart (the Developer 2026-11-20: "the TSF should probably explode into parts, at the moment they
## often just freeze in place, so it needs to explode slightly and the parts fall to the ground with their momentum"): the BURN
## outcome (the hulk standing or falling, burning) is no longer rolled; the pieces carry the machine's velocity (TsfDebris.breakup).
## The odds above stay for when it's set false.
const ALWAYS_BLAST := true

static var inst: LaserKill
static var _holed: Shader  # mech.gdshader with the hole (holed_shader)
static var _holed_failed := false
static var _holed_lit := false  # (_holed's lighting: per pixel or not, LitMode)
static var _spark_mesh: BoxMesh
static var _spark_mat: StandardMaterial3D
static var _log := "--lklog" in OS.get_cmdline_user_args()
static var _prof := "--lkprof" in OS.get_cmdline_user_args()
# (tests / logs)
static var kills := 0
static var blasts := 0
static var last_us := 0  # the last strike's cost on the frame it landed

const FxPool := preload("res://scripts/fx_pool.gd")


class Burn:
	var model: MechModel
	var slot := -1
	var dir := Vector3.FORWARD  # the beam's line (world), from its source through the machine
	var heavy := false
	var spot := 0
	var outcome := OUT_BURN
	var delay := 0.35
	var t := 0.0
	var resolved := false
	var anchor: Node3D  # what the hole rides (the torso, a jump unit)
	var a_local := Vector3.ZERO  # the struck point in the anchor's frame
	var parts: Array[MeshInstance3D] = []  # the holed parts
	var radius := HOLE_R
	var heat_t := 0.0
	var fire_t := 0.0
	var joint_t := 0.0
	var smoke_t := 0.0
	var light: OmniLight3D
	var burning := false


var _live: Array = []  # Burn
var _sparks  # FxPool
var _sp_pos := PackedVector3Array()
var _sp_vel := PackedVector3Array()
var _sp_life := PackedFloat32Array()
var _sp_max := PackedFloat32Array()
var _sp_w := PackedFloat32Array()  # (a streak's width: sparks thin, molten spray fat)
var _sp_slot := PackedInt32Array()
var _sp_n := 0
var _lights: Array[OmniLight3D] = []


## The mission's (made at the mission's warm-up: main._warmup; or with the first kill).
static func mission() -> LaserKill:
	if inst != null and is_instance_valid(inst) and inst.is_inside_tree():
		return inst
	if Game.world_root == null or not is_instance_valid(Game.world_root):
		return null
	inst = LaserKill.new()
	inst.name = "LaserKill"
	Game.world_root.add_child(inst)
	return inst


## The odds (see the top): [spot index, outcome] for a beam (heavy: a Heavy Laser-class's).
static func roll(heavy: bool, rng: RandomNumberGenerator) -> Array:
	var r := rng.randf()
	var spot := SPOTS.size() - 1
	for i in SPOTS.size():
		r -= float(SPOTS[i][1])
		if r < 0.0:
			spot = i
			break
	var p := float(SPOTS[spot][2]) + (HEAVY_BONUS if heavy else 0.0)
	if ALWAYS_BLAST:
		return [spot, OUT_BLAST]
	return [spot, OUT_BLAST if rng.randf() < minf(p, 0.9) else OUT_BURN]


## The share of kills that blow apart (the odds above, worked out: tests and the docs).
static func blast_share(heavy: bool) -> float:
	if ALWAYS_BLAST:
		return 1.0
	var s := 0.0
	for e in SPOTS:
		s += float(e[1]) * minf(float(e[2]) + (HEAVY_BONUS if heavy else 0.0), 0.9)
	return s


## The machine whose pilot this one is (the death's owner): the beam has struck `model` (slot `slot`), its
## source at `from` (world; Vector3.INF: not known, from ahead and below); `delay` s to the outcome. Rolls it,
## plays it here, tells the other machines. Returns the outcome (-1: nothing to play it on: the old boom then).
static func struck(slot: int, model: MechModel, from: Vector3, heavy: bool, delay: float) -> int:
	var lk := mission()
	if lk == null or model == null or not is_instance_valid(model) or not model.is_inside_tree() or model.blown or "--lk=off" in OS.get_cmdline_user_args():
		return -1  # (--lk=off: the old laser death, for A/B)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var r := roll(heavy, rng)
	if "--lk=blast" in OS.get_cmdline_user_args():
		r[1] = OUT_BLAST
	elif "--lk=burn" in OS.get_cmdline_user_args():
		r[1] = OUT_BURN
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lk-spot="):  # (tests / captures: cockpit | reactor | fuel)
			for i in SPOTS.size():
				if SPOTS[i][0] == a.substr(10):
					r[0] = i
	var code := int(r[0]) + 4 * int(r[1]) + (8 if heavy else 0)
	if from == Vector3.INF:
		from = lk._world(model.global_position) + model.global_basis * Vector3(0, -60, -240)
	lk._start(slot, model, from, code, delay)
	Net.send_fx("lk", from, Vector3(slot, code, delay))
	return int(r[1])


## Another machine's laser kill (fx "lk"): a = the beam's source, b = (slot, code, delay).
static func on_fx(main, a: Vector3, b: Vector3) -> void:
	var lk := mission()
	var model := _model_of(main, int(b.x))
	if lk == null or model == null or model.blown:
		if _log:
			LogBatch.out("LASERKILL fx for slot %d: no machine drawn here" % int(b.x))
		return
	lk._start(int(b.x), model, a, int(b.y), b.z, true)


## The machine of `slot` drawn on this machine: yours, a remote one (a human, or on a client the host's AI
## wingmate), the host's AI wingmate.
static func _model_of(main, slot: int) -> MechModel:
	if main != null and main.get("remotes") != null and main.remotes.has(slot):
		var rp = main.remotes[slot]
		if is_instance_valid(rp) and rp.model is MechModel:
			return rp.model
	return TsfDebris.model_of(main, slot)


## For the mission's warm-up (main._warmup): the holed armour on one of the machine's part meshes, the
## sparks' streak.
static func warm_items(model: MechModel) -> Array:
	var out: Array = []
	_statics()
	if _spark_mesh != null:
		out.append([_spark_mesh, _spark_mat, true, false, true])
	var sh := holed_shader()
	if sh == null or model == null:
		return out
	for mi in model._part_mis:
		var m := mi.material_override as ShaderMaterial
		if mi.mesh != null and m != null and MechModel.is_armour_shader(m.shader):
			out.append([mi.mesh, _holed_copy(m)])
			break
	return out


static func _statics() -> void:
	if _spark_mesh != null:
		return
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(1, 1, 1)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.vertex_color_use_as_albedo = true
	_spark_mat.disable_fog = true
	_spark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


## shaders/mech.gdshader with the burn-through (see the top) worked in: made from its code at run time, so it
## follows every change to the armour's look. null if the anchors it needs aren't there any more (then no hole:
## the rest of the kill as ever; logged once).
static func holed_shader() -> Shader:
	var lit := LitMode.per_pixel(LitMode.MECH)  # (PER-PIXEL LIGHTING: the hole lit as the machine's own armour is)
	if _holed_failed or (_holed != null and lit == _holed_lit):
		return _holed
	_holed_lit = lit
	var base := load(LitMode.MECH) as Shader
	var code := LitMode.file_code(LitMode.MECH, base).replace("\r\n", "\n") if base != null else ""  # (the file's own code, CRLF on a Windows checkout)
	var anchors := ["render_mode vertex_lighting;", "instance uniform float low = 0.0;", "void vertex() {\n", "void fragment() {\n"]
	for a in anchors:
		if code.find(a) < 0:
			_holed_failed = true
			push_warning("LaserKill: shaders/mech.gdshader has no '%s' any more: lased machines get no hole" % a.strip_edges())
			return null
	code = code.replace("render_mode vertex_lighting;", "render_mode cull_disabled;\n#define MECH_PP" if lit else "render_mode vertex_lighting, cull_disabled;")
	code = AnimeLook.marked_code(LitMode.MECH, code)  # (the ANIME LOOK's stencil mark, while it's on)
	code = code.replace("instance uniform float low = 0.0;", "instance uniform float low = 0.0;\n" + """
// LASER BURN-THROUGH (scripts/laser_kill.gd: this copy only, on a lased machine's parts). In the part's own
// frame: hole_c.xyz the struck point, .w the hole's radius (0: none); hole_a.xyz the beam's line, .w how far
// along it either side the cut reaches; hole_heat 1 white-hot .. 0 cold char.
instance uniform vec4 hole_c = vec4(0.0);
instance uniform vec4 hole_a = vec4(0.0, 0.0, 1.0, 0.0);
instance uniform float hole_heat = 0.0;
varying vec3 v_hole_r;
varying float v_hole_z;
""")
	code = code.replace("void vertex() {\n", "void vertex() {\n" + """
	vec3 h_p = VERTEX - hole_c.xyz;
	v_hole_z = dot(h_p, hole_a.xyz);
	v_hole_r = h_p - hole_a.xyz * v_hole_z;
""")
	code = code.replace("void fragment() {\n", "void fragment() {\n" + """
	float h_glow = 0.0;
	float h_char = 1.0;
	float h_r = length(v_hole_r);
	if (hole_c.w > 0.0 && abs(v_hole_z) < hole_a.w) {
		vec3 hn = v_hole_r / max(h_r, 0.0001);
		// (a ragged, melted outline: a few broad lobes and a fine tremble, round the line)
		float jag = 1.0 + 0.11 * sin(dot(hn, vec3(0.62, 0.48, 0.61)) * 3.0 + 1.7) + 0.07 * sin(dot(hn, vec3(-0.35, 0.8, 0.48)) * 5.0) + 0.03 * sin(dot(hn, vec3(0.7, -0.2, 0.68)) * 13.0);
		float e = h_r / (hole_c.w * jag);
		if (e < 1.0) {
			discard;
		}
		float lip = 1.0 - smoothstep(1.0, 1.22 + 0.18 * hole_heat, e);
		float soak = 1.0 - smoothstep(1.0, 1.9, e);
		h_glow = lip * 1.7 * pow(hole_heat, 0.7) + soak * soak * 0.35 * hole_heat;
		h_char = mix(0.05, 1.0, smoothstep(1.1, 2.4, e));
		if (!FRONT_FACING) {
			h_char *= 0.3;
			h_glow += 0.9 * hole_heat * (1.0 - smoothstep(1.0, 2.2, e));  // (the inside of the shell, lit by the lip)
		}
	} else if (!FRONT_FACING) {
		h_char = 0.12;
	}
	vec3 h_col = mix(vec3(0.75, 0.08, 0.02), mix(vec3(1.0, 0.42, 0.07), vec3(1.0, 0.9, 0.72), smoothstep(0.55, 1.0, hole_heat)), smoothstep(0.0, 0.45, hole_heat));
""")
	var end := code.rfind("}")
	code = code.substr(0, end) + """
	ALBEDO *= h_char;
	EMISSION = EMISSION * h_char + h_col * h_glow;
""" + code.substr(end)
	_holed = Shader.new()
	_holed.code = code
	return _holed


## A copy of an armour material on the holed shader (its parameters carried over).
static func _holed_copy(m: ShaderMaterial) -> ShaderMaterial:
	var h := ShaderMaterial.new()
	h.shader = holed_shader()
	for u in m.shader.get_shader_uniform_list():
		var nm := StringName(u["name"])
		var v = m.get_shader_parameter(nm)
		if v != null:
			h.set_shader_parameter(nm, v)
	h.render_priority = m.render_priority
	return h


func _ready() -> void:
	_statics()
	_sparks = FxPool.new(self, _spark_mesh, _spark_mat, SPARK_N, true)
	_sp_pos.resize(SPARK_N)
	_sp_vel.resize(SPARK_N)
	_sp_life.resize(SPARK_N)
	_sp_max.resize(SPARK_N)
	_sp_w.resize(SPARK_N)
	_sp_slot.resize(SPARK_N)
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.omni_range = 9.0
		l.omni_attenuation = 2.0
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.light_volumetric_fog_energy = EnvFx.fx_fog(2.0)  # (VOLUMETRIC HAZE: the molten glow in the haze)
		l.visible = false
		add_child(l)
		_lights.append(l)
	set_physics_process(false)


## World coordinates of a render-space point (this node sits at the world's origin: world_root's frame).
func _world(g: Vector3) -> Vector3:
	return to_local(g)


func _start(slot: int, model: MechModel, from: Vector3, code: int, delay: float, net := false) -> void:
	var t0 := Time.get_ticks_usec()
	for b: Burn in _live:
		if b.model == model:
			return  # (one beam, one kill: a second one chasing the falling hulk adds nothing)
	var b := Burn.new()
	b.model = model
	b.slot = slot
	b.spot = code & 3
	b.outcome = OUT_BLAST if code & 4 else OUT_BURN
	b.heavy = (code & 8) != 0
	b.delay = clampf(delay, 0.0, 2.0)
	b.radius = HEAVY_R if b.heavy else HOLE_R
	# Where it struck: the spot's point, on the machine as it's drawn now.
	var g_pt := _spot_point(model, b)
	var w_pt := _world(g_pt)
	b.dir = (w_pt - from).normalized() if from.distance_to(w_pt) > 1.0 else -model.global_basis.z
	b.a_local = b.anchor.global_transform.affine_inverse() * g_pt
	_cut(b, g_pt)
	_live.append(b)
	if _live.size() > MAX_LIVE:
		_end(_live[0])
		_live.remove_at(0)
	# The flash at the entry, a smaller one at the exit; the sparks and the molten spray out of the exit.
	var fx_k := clampf(Gore.fx_k, 0.2, 1.0)
	var entry := w_pt - b.dir * 2.2
	var exit := w_pt + b.dir * 2.2
	if Game.bombing != null:
		Game.bombing._add_fx(Game.bombing._core_mat, entry, 0.22, 3.0 * (1.4 if b.heavy else 1.0), 10.0, 0.0)
		Game.bombing._add_fx(Game.bombing._core_mat, exit, 0.3, 2.0, 7.0, 0.0)
	_spray(exit, b.dir, int(44 * fx_k), int(16 * fx_k), b.heavy)
	_spray(entry, -b.dir, int(10 * fx_k), 0, false)  # (a little blown back out of the entry)
	if fx_k >= 0.5:
		for l in _lights:
			if not l.visible:
				b.light = l
				l.visible = true
				break
	kills += 1
	set_physics_process(true)
	last_us = Time.get_ticks_usec() - t0
	if _log:
		LogBatch.out("LASERKILL slot %d %s %s at the %s (heavy %s), %d parts holed, the outcome in %.2f s" % [slot, "struck (fx from the net)" if net else "struck", ["BURN", "BLAST"][b.outcome],
			SPOTS[b.spot][0], b.heavy, b.parts.size(), b.delay])
	if _prof:
		LogBatch.out("LASERKILL PROF strike %.3f ms (%d parts holed, %d sparks flying)" % [last_us / 1000.0, b.parts.size(), _sp_n])


## The struck point (render space) for the burn's spot, and its anchor set.
func _spot_point(model: MechModel, b: Burn) -> Vector3:
	var tor: Node3D = model.torso if model.torso != null else model
	b.anchor = tor
	match String(SPOTS[b.spot][0]):
		"reactor":
			return tor.global_transform * Vector3(0, 2.8, 1.0)
		"fuel":
			if not model.units.is_empty():
				var u: Node3D = model.units[(b.slot + b.outcome) % model.units.size()]
				if u != null and TsfDebris._shown(u, model):
					b.anchor = u
					return u.global_position
			return tor.global_transform * Vector3(0, 2.8, 1.0)
	if model.cockpit_block != null:
		return model.cockpit_block.global_position
	return tor.global_transform * (Vector3(0, 3.0, -0.3) + model._cockpit)


## The hole cut: every armour part the beam's line passes near gets the holed copy of its material and the
## hole in its own frame (radius 0 for now: it opens over GROW_S).
func _cut(b: Burn, g_pt: Vector3) -> void:
	if holed_shader() == null:
		return
	var g_dir := b.dir  # (world and render space share their axes: only the origin moves)
	var swap := {}
	var reach := b.radius * 2.6
	for mi in b.model._part_mis:
		if mi.mesh == null or not TsfDebris._shown(mi, b.model):
			continue  # (a lost limb; far off, the hips' LOD hiding doesn't count: the parts are there)
		var m := mi.material_override as ShaderMaterial
		if m == null or m.shader == null:
			continue
		# (near the line, within the cut's depth: its box's centre and half its diagonal)
		var ab := mi.mesh.get_aabb()
		var xf := mi.global_transform
		var c := xf * ab.get_center()
		var half := (xf.basis * (ab.size * 0.5)).length()
		var rel := c - g_pt
		var along := rel.dot(g_dir)
		if absf(along) > HOLE_DEPTH + half or (rel - g_dir * along).length() > reach + half:
			continue
		if m.shader != _holed:
			if not MechModel.is_armour_shader(m.shader):
				continue
			if not swap.has(m):
				swap[m] = _holed_copy(m)
			mi.material_override = swap[m]
		var inv := xf.affine_inverse()
		var sc := xf.basis.get_scale()
		var k := 3.0 / maxf(sc.x + sc.y + sc.z, 0.001)  # (metres to the part's own units)
		var lc := inv * g_pt
		var la := (inv.basis * g_dir).normalized()
		mi.set_instance_shader_parameter(&"hole_c", Vector4(lc.x, lc.y, lc.z, 0.0))
		mi.set_instance_shader_parameter(&"hole_a", Vector4(la.x, la.y, la.z, HOLE_DEPTH * k))
		mi.set_instance_shader_parameter(&"hole_heat", 1.0)
		mi.set_meta(&"lk_k", k)
		mi.set_meta(&"lk_c", lc)  # (read back here, never off the RenderingServer: a get forces a render-thread sync each call)
		b.parts.append(mi)


## Sparks out of `at` along `dir`: n thin white-hot streaks, fat molten blobs (heavier, slower, orange).
func _spray(at: Vector3, dir: Vector3, n: int, blobs: int, heavy: bool) -> void:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(dir).normalized()
	for k in n + blobs:
		var blob := k >= n
		var i := _spark_take()
		if i < 0:
			return
		var cone := (0.45 if blob else 0.3) * (1.3 if heavy else 1.0)
		var a := randf() * TAU
		var r := sqrt(randf()) * cone
		var d := (dir + side * cos(a) * r + up * sin(a) * r).normalized()
		_sp_pos[i] = at + d * randf_range(0.0, 1.5)
		_sp_vel[i] = d * (randf_range(12.0, 30.0) if blob else randf_range(35.0, 95.0))
		_sp_max[i] = randf_range(0.9, 1.6) if blob else randf_range(0.35, 0.8)
		_sp_life[i] = _sp_max[i]
		_sp_w[i] = randf_range(0.12, 0.2) if blob else randf_range(0.05, 0.09)
		var mm: MultiMesh = _sparks.mm
		mm.set_instance_transform(_sp_slot[i], Transform3D(Basis().scaled(Vector3.ONE * 0.01), _sp_pos[i]))
		mm.reset_instance_physics_interpolation(_sp_slot[i])  # (born here: no streak in from where the slot was parked)


func _spark_take() -> int:
	var i: int = _sparks.take(Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -9999, 0)))
	if i < 0:
		return -1
	_sp_slot[_sp_n] = i
	_sp_n += 1
	return _sp_n - 1


var _pf_us := 0
var _pf_n := 0
var _pf_max := 0
var _pf_t := 0.0


func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec() if _prof else 0
	_frame(dt)
	if _prof:
		var us := Time.get_ticks_usec() - t0
		_pf_us += us
		_pf_n += 1
		_pf_max = maxi(_pf_max, us)
		_pf_t += dt
		if _pf_t >= 1.0 or not is_physics_processing():
			LogBatch.out("LASERKILL PROF frame: mean %.3f ms, worst %.3f ms over %d ticks (%d machines burning, %d sparks)" % [_pf_us / 1000.0 / maxi(_pf_n, 1), _pf_max / 1000.0, _pf_n, _live.size(), _sp_n])
			_pf_us = 0
			_pf_n = 0
			_pf_max = 0
			_pf_t = 0.0


func _frame(dt: float) -> void:
	_sparks_tick(dt)
	var i := 0
	while i < _live.size():
		var b: Burn = _live[i]
		if not _tick(b, dt):
			_end(b)
			_live.remove_at(i)
			continue
		i += 1
	if _live.is_empty() and _sp_n == 0:
		set_physics_process(false)


func _sparks_tick(dt: float) -> void:
	var i := 0
	var mm: MultiMesh = _sparks.mm
	while i < _sp_n:
		_sp_life[i] -= dt
		var slot := _sp_slot[i]
		if _sp_life[i] <= 0.0:
			_sparks.put(slot)
			_sp_n -= 1
			_sp_pos[i] = _sp_pos[_sp_n]
			_sp_vel[i] = _sp_vel[_sp_n]
			_sp_life[i] = _sp_life[_sp_n]
			_sp_max[i] = _sp_max[_sp_n]
			_sp_w[i] = _sp_w[_sp_n]
			_sp_slot[i] = _sp_slot[_sp_n]
			continue
		var v := _sp_vel[i]
		var fat := _sp_w[i] > 0.11
		v.y -= (22.0 if fat else 14.0) * dt
		v *= 1.0 - (0.9 if fat else 2.2) * dt
		_sp_vel[i] = v
		_sp_pos[i] += v * dt
		var sp := v.length()
		var z := v / maxf(sp, 0.001)
		var x := z.cross(Vector3.UP)
		if x.length() < 0.05:
			x = z.cross(Vector3.RIGHT)
		x = x.normalized()
		var y := x.cross(z)
		var w := _sp_w[i]
		var ln := clampf(sp * (0.025 if fat else 0.035), w * 1.5, 3.5)
		mm.set_instance_transform(slot, Transform3D(Basis(x * w, y * w, z * ln), _sp_pos[i]))
		var k := _sp_life[i] / _sp_max[i]  # 1 new .. 0 gone
		var c := Color(1.0, 0.45 + 0.5 * k, 0.12 + 0.6 * k * k, minf(k * 2.0, 1.0)) if not fat else Color(1.0, 0.3 + 0.4 * k, 0.05, minf(k * 1.6, 1.0))
		mm.set_instance_color(slot, c)
		i += 1


## One burning machine's frame; false: done with it.
func _tick(b: Burn, dt: float) -> bool:
	b.t += dt
	var alive_model := is_instance_valid(b.model) and b.model.is_inside_tree() and is_instance_valid(b.anchor)
	if not alive_model:
		return false
	var g_pt: Vector3 = b.anchor.global_transform * b.a_local
	var w_pt := _world(g_pt)
	var heat := pow(clampf(1.0 - b.t / COOL_S, 0.0, 1.0), 1.5)
	# The hole opening, then its heat at HEAT_HZ.
	var grow := clampf(b.t / GROW_S, 0.0, 1.0)
	b.heat_t -= dt
	if grow < 1.0 or b.heat_t <= 0.0:
		b.heat_t = 1.0 / HEAT_HZ
		for mi in b.parts:
			if not is_instance_valid(mi):
				continue
			var k := float(mi.get_meta(&"lk_k", 1.0))
			var c = mi.get_meta(&"lk_c", null)
			if c is Vector3:
				var v4 := Vector4((c as Vector3).x, (c as Vector3).y, (c as Vector3).z, 0.0)
				v4.w = b.radius * k * (1.0 - (1.0 - grow) * (1.0 - grow))
				mi.set_instance_shader_parameter(&"hole_c", v4)
			mi.set_instance_shader_parameter(&"hole_heat", heat)
	if b.light != null:
		b.light.global_position = g_pt - b.dir * 3.0  # (just off the entry: the lip and the plate round it lit)
		var flare := 1.0 - clampf(b.t / 0.25, 0.0, 1.0)
		b.light.light_energy = 1.0 * heat + 5.0 * flare + (1.2 if b.burning else 0.0) * (0.75 + 0.25 * sin(b.t * 31.0))
		b.light.light_color = Color(1.0, 0.45 + 0.4 * heat, 0.15 + 0.5 * heat * heat)
	# The beam still burning in (until the outcome): a steady jet of sparks out of the exit.
	if not b.resolved:
		if randf() < dt * 30.0:
			_spray(w_pt + b.dir * 2.2, b.dir, int(6 * clampf(Gore.fx_k, 0.2, 1.0)) + 1, 1, b.heavy)
		if b.t >= b.delay:
			b.resolved = true
			_resolve(b, w_pt)
			if b.outcome == OUT_BLAST:
				return b.t < 0.0  # (torn apart: nothing of it left to burn or to hole)
	elif b.burning:
		if b.t > b.delay + BURN_S:
			b.burning = false
		else:
			_burn_tick(b, w_pt, dt)
	if b.light != null and heat <= 0.02 and not b.burning:
		_free_light(b)
	return b.t < COOL_S + 0.5 or b.burning


## The outcome (see the top), as the burn ends.
func _resolve(b: Burn, w_pt: Vector3) -> void:
	var feet := _world(b.model.global_position)
	if b.outcome == OUT_BLAST:
		var size := HEAVY_BLAST_SIZE if b.heavy else BLAST_SIZE
		blasts += 1
		if Game.bombing != null:
			Game.bombing.explosion(feet, size)
		FlightRecorder.note(FlightRecorder.EV_SD, feet, Vector3(0.0, b.slot, size), 0)  # (the KIA replay: torn apart there too)
		var d := TsfDebris.mission()
		var n := 0
		if d != null:
			var cv: Vector3 = b.model._vel if b.model.is_inside_tree() else Vector3.ZERO
			n = d.breakup(b.model, feet, size, b.slot * 7919 + 104729 * (1 + b.spot) + (8 if b.heavy else 0), -1, cv.limit_length(120.0))
		if _log:
			LogBatch.out("LASERKILL slot %d BLAST: torn apart (%d pieces), size %.2f" % [b.slot, n, size])
		return
	# BURN: a fireball out of the hole, then the fire pours out of it.
	b.burning = true
	if Game.bombing != null:
		Game.bombing.explosion(w_pt, BURST_SIZE * (1.25 if b.heavy else 1.0))
	if _log:
		LogBatch.out("LASERKILL slot %d BURN: bursts into flames" % b.slot)


## The BURN outcome's fire: out of the hole (both sides), the hips and the shoulders; and smoke.
func _burn_tick(b: Burn, w_pt: Vector3, dt: float) -> void:
	var bm = Game.bombing
	if bm == null:
		return
	var fade := 1.0 - clampf((b.t - b.delay) / BURN_S, 0.0, 1.0)
	var fx_k := clampf(Gore.fx_k, 0.35, 1.0)
	b.fire_t -= dt
	if b.fire_t <= 0.0:
		b.fire_t = 0.07 / fx_k
		var side := 1.0 if randf() < 0.65 else -1.0  # (most out of the exit side)
		var at := w_pt + b.dir * side * 2.0 + Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.8), randf_range(-0.6, 0.6))
		bm._add_fx(bm._fire_mat, at, 0.5 + 0.3 * fade, (2.2 + 1.6 * fade) * (1.3 if b.heavy else 1.0), 3.5, 5.0)
	b.joint_t -= dt
	if b.joint_t <= 0.0:
		b.joint_t = 0.22 / fx_k
		var m := b.model
		var pts: Array = []
		if m.hips != null:
			pts.append(m.hips.global_position)
		for a in m.arms:
			if a != null:
				pts.append(a.global_position)
		if not pts.is_empty():
			var p := _world(pts[randi() % pts.size()])
			bm._add_fx(bm._fire_mat, p, 0.45, 1.6 + 1.2 * fade, 2.5, 4.0)
	b.smoke_t -= dt
	if b.smoke_t <= 0.0:
		b.smoke_t = 0.28 / fx_k
		bm._add_fx(bm._smoke_mat, w_pt + Vector3(0, 2.5, 0), 3.2, 3.0 + 2.0 * fade, 12.0, 5.0)


func _free_light(b: Burn) -> void:
	if b.light != null:
		b.light.visible = false
		b.light.light_energy = 0.0
		b.light = null


func _end(b: Burn) -> void:
	_free_light(b)
	for mi in b.parts:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter(&"hole_heat", 0.0)  # (cold char round a hole: it stays a hole)
