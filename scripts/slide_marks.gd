class_name SlideMarks
extends Node3D
## A TSF's landing slide leaves its track (the Developer 2026-11-13: "when a TSF lands and is sliding due to
## speed, can add 'footprints' but they are slide marks, where appropriate for material, e.g. on grass its a
## muddy type style slide track mark, on concrete just faint scuffing"). While a machine's legs are braced and
## ploughing (MechModel.sliding: the player's PilotMech.skidding, a wingman's or a remote pilot's hard-dash
## plant), each foot lays a strip behind it, segment by segment, styled by what's underfoot
## (Terrain.ground_kind, the same as the footsteps and the skid sound):
##   grass   - a churned muddy trench: wet dark mud in the groove, torn earth heaped along its edges
##   dirt    - a furrow raked into the earth (village ground, gravel, beach)
##   asphalt - faint scuffing: thin dark scrapes and a few bright scratches
## Nothing under the sea's surface (the water hides it). The marks stay a while and fade (LIFE).
## One MultiMesh of ground quads (a ring of MAX segments), a procedural shader (no texture), unshaded like
## the ground: the GPU cost is a few hundred small quads, the CPU a few lines per foot every SEG metres.
## Purely local, not networked: every machine lays the tracks of the machines it shows.
## FOOTPRINTS (the Developer 2026-11-14: "can you add cheap footprints where relevant (not on tarmac roads etc or
## concrete)"): each foot of a walking or running machine, once it's down on the ground (its ankle within
## PRINT_DOWN m of Terrain.ground) a stride (PRINT_STEP m) from its last print, presses one where it came down: on grass the turf flattened into dark earth, on dirt a darker
## pressed sole. None on asphalt / concrete, none under water. One quad per step in the same ring.
## WET (the Developer 2026-11-14, with WET PAVING): in the rain (the global wx_ground.x, Weather at SKY / WEATHER FX MEDIUM
## and up; 0 at LOW, so dry and LOW draw exactly as before) the mud goes darker and glossy, water stands in the troughs and
## in the prints' toes and heels mirroring the sky (sky_d: the weather's horizon colour, read once when the first mark is
## laid), the dirt furrows darken and hold a little, and the scuffs on wet tarmac fade under the water. Shader only.
## Tests: --noslidemarks (A/B), --slidelog (each segment and print laid).

const MAX := 720  # segments and prints in the ring (the oldest reused)
const SEG := 2.5  # m of travel per segment
const WIDTH := 2.4  # m: a foot's track
const LIFE := 150.0  # s a track stays at full strength
const FADE := 90.0  # s it then takes to fade out
const FAR := 900.0  # m: other machines further than this from the pilot leave none (never seen)
const LIFT := 0.22  # m over Terrain.ground (as Gore's marks: the drawn ground is coarser than the height field)

const KIND_MUD := 0
const KIND_DIRT := 1
const KIND_SCUFF := 2
const KIND_PRINT := 3
const PRINT_W := 2.6  # m: a footprint's width and length (the F-4's foot, a little over)
const PRINT_L := 4.6
const PRINT_DOWN := 1.75  # m: the ankle (the foot node) this near the ground is a foot down (planted it sits ~1.3 m up, the sole under it)
const PRINT_EVERY := 6  # ticks
static var prints_slow := not ("--prints-slow=0" in OS.get_cmdline_user_args())
const PRINT_STEP := 5.0  # m: a foot this far from its last print has taken a step
## (the Developer 2026-11-16: "less dramatic, a bit more subtle and blended") a print's strength: a dark tint this opaque at
## the deepest, feathering out (was 0.95 / 0.85 solid)
const PRINT_A_GRASS := 0.75
const PRINT_A_DIRT := 0.6

static var inst: SlideMarks

var _mm: MultiMesh
var _mat: ShaderMaterial
var _next := 0
var _wrapped := false
var _now := 0.0
var _trk := {}  # instance id -> [last foot points (Array of Vector3)]
var _steps := {}  # instance id -> [each foot's last print (Vector3)]
var _hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -10000, 0))
var _off := OS.get_cmdline_user_args().has("--noslidemarks")
var _log := OS.get_cmdline_user_args().has("--slidelog")
var _sky_done := false  # (WET: the weather's sky colour handed to the shader once)


func _ready() -> void:
	inst = self
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = MAX
	for i in MAX:
		_mm.set_instance_transform(i, _hidden)
		_mm.set_instance_custom_data(i, Color(0, -1e6, 0, 0))
	_mm.visible_instance_count = 0
	_mat = ShaderMaterial.new()
	_mat.shader = _shader()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _mat
	mi.custom_aabb = AABB(Vector3(-20000, -1000, -20000), Vector3(40000, 3000, 40000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _process(dt: float) -> void:
	_now += dt
	_mat.set_shader_parameter("now", _now)


## Called every frame for each machine shown (main.gd's player, Wingman, RemotePilot): `on` while its legs
## are braced and sliding on the ground, `vel` its velocity (the track's strength follows the speed).
static func feed(who: Object, model: MechModel, on: bool, vel: Vector3) -> void:
	if inst == null or inst._off or model == null:
		return
	inst._feed(who, model, on, vel)


func _feed(who: Object, model: MechModel, on: bool, vel: Vector3) -> void:
	var id := who.get_instance_id()
	if _log and who == Game.player and Engine.get_process_frames() % 15 == 0:
		LogBatch.out("SLIDE player on %s speed %.1f" % [on, Vector2(vel.x, vel.z).length()])
	if model.feet.is_empty() or not model.is_inside_tree():
		_trk.erase(id)
		_steps.erase(id)
		return
	var me = Game.player
	var wp := model.global_position + Game.origin
	if who != me and me != null and Vector2(me.pos.x - wp.x, me.pos.z - wp.z).length() > FAR:
		_trk.erase(id)
		return
	if _log and who == Game.player and Engine.get_process_frames() % 5 == 0:
		var fh := []
		for f: Node3D in model.feet:
			var fp := f.global_position + Game.origin
			fh.append(snappedf(fp.y - Terrain.ground(fp), 0.1))
		LogBatch.out("SLIDEFEET grounded %s heights %s at %s" % [model.grounded, fh, wp.round()])
	if not on and model.grounded:
		# (another machine's feet looked at every PRINT_EVERY ticks: a print is 5 m of travel from the last, and each look reads both
		# feet's places and the ground under them)
		if who == me or not prints_slow or (Engine.get_physics_frames() + id) % PRINT_EVERY < _print_span(who):
			_footprints(id, model)
	else:
		_steps.erase(id)  # (sliding or in the air: the prints start again where it walks)
	if not on:
		_trk.erase(id)
		return
	var pts: Array = []
	for f: Node3D in model.feet:
		var p := f.global_position + Game.origin  # (the world's coordinates: this node's under world_root, as Gore's marks)
		pts.append(Vector3(p.x, Terrain.ground(p), p.z))
	_track(id, pts, vel)


## The same tracks under feet that aren't a MechModel's (THE REAVER's claws): where they are now, none: not sliding.
static func feed_feet(who: Object, feet: Array, vel: Vector3) -> void:
	if inst == null or inst._off:
		return
	if feet.is_empty():
		inst._trk.erase(who.get_instance_id())
		return
	inst._track(who.get_instance_id(), feet.map(func(p: Vector3) -> Vector3: return Vector3(p.x, Terrain.ground(p), p.z)), vel)


func _track(id: int, pts: Array, vel: Vector3) -> void:
	if not _trk.has(id) or (_trk[id] as Array).size() != pts.size():
		_trk[id] = pts  # (the first frame of a slide: the track starts here)
		return
	var last: Array = _trk[id]
	var hs := Vector2(vel.x, vel.z).length()
	var k := clampf((hs - PilotMech.RUN_SPEED) / 30.0, 0.45, 1.0)  # (a hard slide digs deeper than a slow one)
	for i in pts.size():
		var a: Vector3 = last[i]
		var b: Vector3 = pts[i]
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		if d < SEG:
			continue
		if d < SEG * 6.0:  # (a jump in the foot's place - a teleport, a respawn - starts a new track instead)
			_lay(a, b, k)
		last[i] = b


## The ticks between this machine's updates (an AI TSF's on the AI LOD): one of them falls in each PRINT_EVERY.
static func _print_span(who: Object) -> int:
	return maxi(int(who.lod_every), 1) if who is Wingman else 1


func _footprints(id: int, model: MechModel) -> void:
	var last: Array = _steps.get(id, [])
	if last.size() != model.feet.size():
		last = []
		for f in model.feet:
			last.append(Vector3(INF, 0, INF))
		_steps[id] = last
	for i in model.feet.size():
		var p := model.feet[i].global_position + Game.origin
		var g := Terrain.ground(p)
		if p.y - g > PRINT_DOWN:
			continue  # (this foot's in the air: mid-stride, or on a roof, a wall, a ship)
		var lp: Vector3 = last[i]
		if Vector2(p.x - lp.x, p.z - lp.z).length() < PRINT_STEP:
			continue
		last[i] = p
		_print(p, g, model)


## One footprint where this foot came down (grass and dirt only).
func _print(p: Vector3, g: float, model: MechModel) -> void:
	if Terrain.water_depth(p.x, p.z) > 0.2:
		return
	var kind_s := Terrain.ground_kind(p.x, p.z)
	if kind_s == "asphalt":
		return
	var n := Terrain.normal(p.x, p.z)
	var f := -model.global_basis.z
	var z := (f - n * f.dot(n)).normalized()
	var x := n.cross(z)
	var col := Color(0.07, 0.055, 0.03, PRINT_A_GRASS) if kind_s == "grass" else Color(0.09, 0.065, 0.04, PRINT_A_DIRT)
	var tw := Basis(n, randf_range(-0.12, 0.12))  # (each a little turned and sized: no row of identical stamps)
	var sz := randf_range(0.92, 1.06)
	_mm.set_instance_transform(_next, Transform3D(tw * Basis(x * PRINT_W * sz, n, z * PRINT_L * sz), Vector3(p.x, g, p.z) + n * LIFT))
	_mm.set_instance_color(_next, col)
	_mm.set_instance_custom_data(_next, Color(KIND_PRINT, _now, randf() * 100.0, PRINT_L))
	_advance()
	if _log:
		LogBatch.out("SLIDEPRINT %s at %s" % [kind_s, p.round()])


## WET: the sky the wet marks mirror (the weather's horizon colour, as the ground's sky_col), once.
func _sky_once() -> void:
	_sky_done = true
	var m := get_tree().current_scene if is_inside_tree() else null
	var w = m.get("weather") if m != null else null
	if w is Weather and not Weather._sky_look(w.sky_name).is_empty():
		_mat.set_shader_parameter("sky_d", Weather._sky_look(w.sky_name)[1])


func _advance() -> void:
	if not _sky_done:
		_sky_once()
	_next = (_next + 1) % MAX
	if _next == 0:
		_wrapped = true
	_mm.visible_instance_count = -1 if _wrapped else _next


## The WEEV's tyre uses the same surface and fading pool, with a narrow tread.
static func tyre(a: Vector3, b: Vector3, k: float) -> void:
	if inst != null and not inst._off and a.distance_squared_to(b) < 4.0:
		inst._lay(a, b, k, true)


func _lay(a: Vector3, b: Vector3, k: float, tyre_track := false) -> void:
	var mid := (a + b) * 0.5
	if Terrain.water_depth(mid.x, mid.z) > 0.3:
		return
	var kind_s := Terrain.ground_kind(mid.x, mid.z)
	var kind := KIND_SCUFF if kind_s == "asphalt" else (KIND_DIRT if kind_s == "dirt" else KIND_MUD)
	var n := Terrain.normal(mid.x, mid.z)
	var along := b - a
	var ln := along.length()
	var z := (along - n * along.dot(n)).normalized()
	var x := n.cross(z)
	var w := WIDTH * (0.75 if kind == KIND_SCUFF else (1.7 if kind == KIND_MUD else 1.15)) * lerpf(0.85, 1.1, k)  # (mud: the quad takes in the heaps beside the trough)
	if tyre_track:
		w = 0.13 if kind == KIND_SCUFF else 0.19
	var bas := Basis(x * w, n, z * (ln + 0.5))  # (+0.5 m: each overlaps the last, no gaps on a curve)
	var col: Color
	match kind:
		KIND_MUD:
			col = Color(0.11, 0.07, 0.035, 0.85 * k + 0.15)
		KIND_DIRT:
			col = Color(0.27, 0.21, 0.15, 0.75 * k + 0.1)
		_:
			col = Color(0.1, 0.1, 0.1, 0.32 * k + 0.08)
	if tyre_track and kind == KIND_SCUFF:
		kind = KIND_DIRT  # continuous grooves across the rubber streak
		col = Color(0.024, 0.022, 0.02, 0.35 + 0.5 * k)
	_mm.set_instance_transform(_next, Transform3D(bas, mid + n * (0.028 if tyre_track else LIFT)))
	_mm.set_instance_color(_next, col)
	# custom: kind, laid at, seed for the noise, the length (so the pattern runs on at the world's scale)
	_mm.set_instance_custom_data(_next, Color(kind, _now, randf() * 100.0, ln + 0.5))
	_advance()
	if _log:
		LogBatch.out("SLIDEMARK %s at %s len %.1f k %.2f" % [kind_s, mid.round(), ln, k])


static func _shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;%s
uniform float now;
uniform float life = %.1f;
uniform float fade = %.1f;
uniform vec3 sky_d = vec3(0.6, 0.64, 0.68);  // (WET: the weather's horizon colour, display terms)
global uniform vec4 wx_ground;  // (WET: x the rain, 0 at SKY / WEATHER FX LOW)
varying vec4 v_c;
varying vec2 v_w;  // the world's xz (noise that runs on across segments)
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	v_c = INSTANCE_CUSTOM;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float age = now - v_c.y;
	float strength = 1.0 - clamp((age - life) / fade, 0.0, 1.0);
	if (strength <= 0.0) { discard; }
	float kind = v_c.x;
	float u = UV.x - 0.5;  // across the track (-0.5 .. 0.5)
	float wob = (vn(v_w * 0.35) - 0.5) * 0.12;  // the edges wander, continuous from segment to segment
	float au = abs(u + wob);
	float ends = smoothstep(0.0, 0.25 / v_c.w, UV.y) * smoothstep(0.0, 0.25 / v_c.w, 1.0 - UV.y);
	vec3 col = COLOR.rgb;
	float a = 0.0;
	float rain = wx_ground.x;
	float pool = 0.0;  // (WET: standing water's share here)
	if (kind < 0.5) {
		// MUD: a wet dark trough the foot ploughed (its width wandering), torn earth heaped in clumps along each
		// side with shreds of turf in it, and clods thrown out past the heap.
		float wv = 1.0 + (vn(v_w * 0.18) - 0.5) * 0.35;
		float au2 = au / wv;
		float te = 0.27 + (vn(v_w * 1.1) - 0.5) * 0.06;
		float bo = 0.43 + (vn(v_w * 0.9 + 3.0) - 0.5) * 0.12;
		float trough = 1.0 - smoothstep(te - 0.03, te + 0.02, au2);
		float patch = smoothstep(0.28, 0.5, vn(v_w * 2.3 + v_c.z));
		float berm = smoothstep(te - 0.02, te + 0.03, au2) * (1.0 - smoothstep(bo - 0.04, bo, au2)) * patch;
		float clods = step(0.8, vn(v_w * 4.5)) * step(bo - 0.05, au2) * (1.0 - step(0.5, au2));
		float rake = 0.5 + 0.5 * sin((u + wob) * 46.0 / wv + vn(v_w * 0.8) * 2.0);  // the toes' furrows along it
		float wet = smoothstep(0.55, 0.8, vn(v_w * 0.6 + 7.0)) * trough;
		vec3 mud = col * mix(0.6, 1.1, rake) * mix(0.8, 1.0, smoothstep(0.0, te, au2));
		mud = mix(mud, col * vec3(0.55, 0.55, 0.6), wet * 0.7);  // standing water in the deepest of it
		vec3 earth = vec3(0.34, 0.22, 0.11) * mix(0.75, 1.15, vn(v_w * 3.0));
		earth = mix(earth, vec3(0.24, 0.29, 0.12), step(0.72, vn(v_w * 5.0 + 11.0)) * 0.8);  // shreds of turf
		if (rain > 0.0) {
			// WET: the churned mud soaked darker, the earth heaps too; the trough filling with water as it rains harder
			mud *= mix(1.0, 0.62, rain);
			earth *= mix(1.0, 0.58, rain);
			pool = smoothstep(mix(0.66, 0.5, rain), mix(0.7, 0.55, rain), vn(v_w * 0.6 + 7.0) * 0.75 + vn(v_w * 2.1 + 1.0) * 0.25) * trough * (1.0 - smoothstep(te - 0.1, te - 0.02, au2));
		}
		col = mix(mud, earth, clamp(berm + clods, 0.0, 1.0));
		a = max(trough * 0.95, max(berm * 0.92, clods));
	} else if (kind > 2.5) {
		// FOOTPRINT (the Developer 2026-11-16: "less dramatic, a bit more subtle and blended"): the ground pressed a little
		// darker, not painted over - a rounded sole (broad toe, narrower heel) whose edge feathers out into the grass, the
		// turf showing through it in clumps, deepest under the toe and the heel. A dark tint at low alpha, so it reads as
		// the ground's own colour shaded, whatever's underfoot.
		float v = UV.y - 0.5;  // along the foot
		float hw = mix(0.33, 0.42, smoothstep(-0.35, 0.25, v)) - 0.04 * (1.0 - smoothstep(0.0, 0.16, abs(v + 0.05)));  // the arch
		float edge = (vn(v_w * 1.6 + v_c.z) - 0.5) * 0.1;
		float ru = abs(u) / max(hw + edge, 0.05);
		float rv = abs(v) / (0.42 + edge * 0.6);
		float d = pow(pow(ru, 2.6) + pow(rv, 2.6), 1.0 / 2.6);  // a rounded box: no square corners
		float sole = 1.0 - smoothstep(0.5, 1.0, d);  // a wide feathered edge
		float deep = smoothstep(0.12, 0.34, abs(v)) * (1.0 - smoothstep(0.7, 0.95, d));  // the toe and the heel
		float turf = mix(0.6, 1.0, smoothstep(0.25, 0.7, vn(v_w * 4.2 + v_c.z)));  // grass through it
		col = col * mix(0.9, 1.1, vn(v_w * 3.5));
		a = sole * turf * (0.55 + 0.45 * deep);
		ends = 1.0;
		if (rain > 0.0) {
			// WET: the pressed earth darker; water standing in the deep toe and heel
			col *= mix(1.0, 0.7, rain);
			pool = smoothstep(0.55, 0.62, deep * 0.7 + vn(v_w * 1.7 + 5.0) * 0.5 + rain * 0.25) * smoothstep(0.1, 0.35, rain) * sole * step(0.5, sole);
		}
	} else if (kind < 1.5) {
		// DIRT: a raked furrow, the earth turned paler at its edges.
		float body = 1.0 - smoothstep(0.34, 0.48, au);
		float rake = 0.5 + 0.5 * sin((u + wob) * 30.0 + vn(v_w) * 2.5);
		col = col * mix(0.75, 1.15, rake) * mix(0.85, 1.35, smoothstep(0.2, 0.45, au));
		a = body * mix(0.6, 1.0, rake) * (0.8 + 0.2 * vn(v_w * 2.0));
		if (rain > 0.0) {
			// WET: darker, a little water in the furrow's deepest runs
			col *= mix(1.0, 0.72, rain);
			pool = smoothstep(0.72, 0.8, vn(v_w * 0.7 + 3.0) * 0.6 + (1.0 - rake) * 0.4 + rain * 0.12) * (1.0 - smoothstep(0.2, 0.36, au)) * smoothstep(0.2, 0.5, rain);
		}
	} else {
		// CONCRETE: faint scuffing - thin scrapes, broken along their length, a few bright scratches.
		float lane = floor((u + 0.5) * 14.0);
		float in_lane = fract((u + 0.5) * 14.0);
		float line = 1.0 - smoothstep(0.0, 0.35, abs(in_lane - 0.5) - 0.12);
		float on = step(0.45, vn(v_w * 0.25 + lane * 7.3)) * step(0.45, vn(v_w * 1.4 + lane * 3.1));  // (broken up along their length)
		float bright = step(0.85, h21(vec2(lane, 3.0)));
		col = mix(col, vec3(0.47, 0.46, 0.44), bright);
		float body = 1.0 - smoothstep(0.35, 0.5, au);
		a = line * on * body * (bright > 0.5 ? 0.45 : 1.0) + body * 0.2;
		a *= 1.0 - 0.45 * rain;  // (WET: the scuffs half lost under the water on the tarmac)
	}
	if (rain > 0.0 && (kind < 1.5 || kind > 2.5)) {
		// WET: a glossy sheen on the soaked earth at a glancing angle, and the standing water a mirror of the sky
		// (as the ground's puddles: the horizon's colour at a glance, deeper toward the zenith looking down)
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
		float g = clamp(-vw.y, 0.0, 1.0);
		float fres = 0.03 + 0.97 * pow(1.0 - g, 5.0);
		vec3 sky = pow(mix(sky_d * 1.04 + vec3(0.02), sky_d * vec3(0.6, 0.76, 1.02), sqrt(g)), vec3(2.2)) * 0.65;
		col = mix(col, sky, fres * (kind > 2.5 ? 0.2 : 0.35) * rain);
		col = mix(col, mix(col * 0.45, sky, 0.35 + 0.55 * fres), pool);
		a = max(a, pool * 0.95);
	}
	a *= COLOR.a * strength * ends;
	if (a <= 0.01) { discard; }
	ALBEDO = col * (1.0 - wx_ground.z);
	ALPHA = a;
}
""" % [Gore.off_trench(), LIFE, FADE]  # (no track lies across a trench: Gore's NOT OVER A TRENCH)
	return sh
