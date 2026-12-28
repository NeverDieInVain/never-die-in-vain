class_name SpeedFx
extends Node3D
## Selling speed without roadside clutter: air streaks and vapour wisps whipping past the head
## sensors, the player's blob shadow racing over the ground, pass-by whooshes (panned, with a jolt)
## when something big goes by close, and the speed numbers the cockpit (FOV kick) and the sensor
## screens (edge smear) use. The jump units' ground wash (dust, flecks, spray, the wake at speed and
## every TSF's contact shadow) and the near-ground rush are GroundWash (scripts/ground_wash.gd), driven
## from here. SPEED FX (Game.GFX "speedfx", fx_k): the rush, the extra cockpit vibration low and
## fast, the chase view's bank and buffet. Lives in the world viewport, in render space, so every
## sensor feed sees it.

const STREAKS := 380
const STREAK_BOX := 80.0  # metres: the air volume wrapped around the sensor head
const WISPS := 28
const WISP_BOX := 220.0
const SUN_EULER := Vector3(-50.0, -30.0, 0.0)  # matches main.gd's sun
const WHOOSH_RANGE := 38.0
const WHOOSH_GAP := 0.28  # seconds between whooshes at the very least

var main  # Main
var p: PilotMech
var cockpit: Cockpit

var speed := 0.0  # m/s, this frame
var speed_k := 0.0  # 0 walking .. 1 NOE cruise
var _air_k := 1.0  # the air streaks / wisps shown (0: the Forefront jump style off NOE)
var boost_k := 0.0  # 0..1, eased in and out with the burn
var _fov := 0.0
var _fov_v := 0.0

var _streak_mat: ShaderMaterial
var _wisp_mat: ShaderMaterial
var wash: GroundWash
## SPEED FX (Game.GFX "speedfx"): 0 OFF, 0.6 SUBTLE (default), 1 STRONG.
var fx_k := 0.6
## MOTION BLUR (Game.GFX "mblur"): 0 OFF, 0.45 SUBTLE, 1 FULL: scales the streaks, wisps, FOV kick and smear.
var blur := 1.0
var _bank := 0.0  # the chase view's eased roll (radians)
var _shadow: MeshInstance3D
var _sun_dir := Vector3.DOWN

var _whoosh_players: Array[AudioStreamPlayer3D] = []
var _whoosh_track: Array = []  # [player, world point, time left]
var _whooshed := {}  # key -> time it may fire again
var _whoosh_t := 0.0
var _scan_t := 0.0
var _t := 0.0
var _off := "--nospeedfx" in OS.get_cmdline_user_args()  # A/B for profiling
var _log := "--fxlog" in OS.get_cmdline_user_args()


func setup(m) -> void:
	main = m
	p = m.player
	cockpit = m.cockpit
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _off:
		return
	_sun_dir = Basis.from_euler(SUN_EULER * (PI / 180.0)) * Vector3(0, 0, -1)
	var sh := Shader.new()
	sh.code = AIR_SHADER
	_streak_mat = _air(sh, STREAKS, STREAK_BOX, 11)
	_wisp_mat = _air(sh, WISPS, WISP_BOX, 23)
	_wisp_mat.set_shader_parameter("soft", 1.0)
	_wisp_mat.set_shader_parameter("near0", 6.0)
	_wisp_mat.set_shader_parameter("near1", 30.0)

	# The jump units' ground wash, every TSF's contact shadow, the near-ground rush.
	wash = GroundWash.new()
	add_child(wash)
	wash.setup(m)

	# The TSF's blob shadow, cast along the sun onto the ground.
	_shadow = MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(1, 1)
	_shadow.mesh = pl
	var ss := Shader.new()
	ss.code = SHADOW_SHADER
	var smat := ShaderMaterial.new()
	smat.shader = ss
	_shadow.material_override = smat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)

	# Whooshes: positional players in the cockpit's own little world, so the pilot camera
	# (the listener) hears them on the side the thing went past.
	for i in 3:
		var ap := AudioStreamPlayer3D.new()
		ap.bus = Game.sfx_bus()
		ap.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		ap.panning_strength = 1.6
		ap.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		cockpit.add_child(ap)
		_whoosh_players.append(ap)


func _air(sh: Shader, count: int, box: float, seed: int) -> ShaderMaterial:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf(), rng.randf(), rng.randf()) * box))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("box", box)
	mi.material_override = mat
	add_child(mi)
	return mat


func update(dt: float) -> void:
	if _off:
		return
	_t += dt
	var in_mech: bool = p.phase == "mech" and p.alive and not main.chase
	speed = p.vel.length() if p.phase == "mech" and p.alive else 0.0
	speed_k = smoothstep(50.0, 140.0, speed)
	boost_k = move_toward(boost_k, 1.0 if (p.boosting and p.alive) else 0.0, dt * (2.5 if p.boosting else 1.2))
	# (JUMP MODE STYLE FOREFRONT: the air streaks and wisps only in NOE / HAF, none in its jump flight: the Developer 2026-11-16)
	_air_k = move_toward(_air_k, 0.0 if Game.jump_style_ff and not p.noe else 1.0, dt * 2.0)
	_air_update()
	_fov_update(dt, in_mech)
	_screens(in_mech)
	wash.fx_k = fx_k
	var cam := get_viewport().get_camera_3d()
	wash.update(dt, cam.global_position if cam else Game.to_render(p.pos))
	_rumble()
	_shadow_update()
	_whooshes(dt, in_mech)


# --- Air: streaks and wisps (all the motion is on the GPU) -------------------------------

func _air_update() -> void:
	var wind := p.vel.normalized() if p.vel.length() > 1.0 else Vector3.FORWARD
	var fast := smoothstep(150.0, 210.0, speed)
	var orig := Game.origin
	for mat in [_streak_mat, _wisp_mat]:
		var box: float = mat.get_shader_parameter("box")
		mat.set_shader_parameter("wind_dir", wind)
		mat.set_shader_parameter("orig_mod", Vector3(fposmod(orig.x, box), fposmod(orig.y, box), fposmod(orig.z, box)))
	_streak_mat.set_shader_parameter("len", speed * 0.06 + boost_k * 8.0)
	_streak_mat.set_shader_parameter("alpha", (speed_k * 0.5 + boost_k * 0.25) * blur * _air_k)
	_streak_mat.set_shader_parameter("density", 0.55 + 0.45 * maxf(fast, boost_k))
	_streak_mat.set_shader_parameter("width", 0.05)
	_wisp_mat.set_shader_parameter("len", 10.0 + speed * 0.12)
	_wisp_mat.set_shader_parameter("width", 7.0)
	_wisp_mat.set_shader_parameter("alpha", (fast * 0.09 + boost_k * 0.1) * blur * _air_k)
	_wisp_mat.set_shader_parameter("density", 0.25 + 0.5 * boost_k)


# --- FOV kick: a spring toward the target, so it eases out on boost and settles back ---------

func _fov_update(dt: float, in_mech: bool) -> void:
	var want := 0.0
	if in_mech:
		want = (boost_k * 8.5 + smoothstep(60.0, 220.0, speed) * 1.5) * blur
	var h := minf(dt, 1.0 / 30.0)
	_fov_v += ((want - _fov) * 26.0 - _fov_v * 7.5) * h  # a touch under critical damping
	_fov += _fov_v * h
	cockpit.fov_kick = _fov


## The graphics page's SPEED SMEAR (Game.GFX "smear"): 0 OFF, 0.4 SUBTLE (a softer ghost, no
## scanline tear), 1 STRONG (the original: full ghost, chroma split and the interlace tear).
var smear := 1.0


func _screens(in_mech: bool) -> void:
	var s := smoothstep(70.0, 220.0, speed) * smear * blur if in_mech else 0.0
	var b := boost_k * (1.0 if smear >= 1.0 else smear * 0.5) * blur if in_mech else 0.0
	var tear := 1.0 if smear >= 1.0 and blur >= 1.0 else 0.0
	for fd in cockpit.feeds:
		cockpit.feed_param(fd, &"speed_fx", s)
		cockpit.feed_param(fd, &"boost_fx", b)
		cockpit.feed_param(fd, &"smear_tear", tear)


# --- Vibration: low and fast the hull shudders (the cockpit's rumble; SPEED FX) ---------------

func _rumble() -> void:
	if not (p.phase == "mech" and p.alive):
		cockpit.speed_rumble = 0.0
		return
	var fast := smoothstep(90.0, 220.0, speed)
	var low := 1.0 - smoothstep(4.0, 18.0, wash.player_agl)
	cockpit.speed_rumble = fx_k * fast * (0.035 + 0.075 * low) + fx_k * boost_k * 0.025
	cockpit.wash_rumble = wash.player_wash


## The chase view (main.gd, after it framed the machine): it banks with the machine a little (the
## horizon tilting in a turn) and, low and fast, shudders. SPEED FX: nothing at OFF.
const FF_CAM_BANK := 0.35  # of the Forefront-style lean's roll the chase camera takes
const CHASE_ROLL := preload("res://scripts/chase_roll.gd")


func chase_extra(cam: Camera3D, dt: float) -> void:
	CHASE_ROLL.turn(cam, p)  # (CHASE CAMERA ROLL: FOLLOW TSF: framed level in PilotMech.cam_basis, turned with the machine here)
	var want := 0.0
	if fx_k > 0.0 and p.phase == "mech" and p.alive and not CHASE_ROLL.on():  # (FOLLOW TSF has all of the roll already)
		want = clampf(p._br_roll0 if p.br_t >= 0.0 else p.roll, -1.4, 1.4) * 0.3 * fx_k  # (THE BARREL ROLL: the bank it began at, not swung over and back)
	if p.phase == "mech" and p.alive:
		want += p.ff_lean.y * FF_CAM_BANK  # (JUMP MODE STYLE FOREFRONT: the chase view banks with the machine's lean)
	_bank = lerpf(_bank, want, 1.0 - exp(-4.0 * dt))
	if absf(_bank) > 0.0005:
		var back := p.render_basis() * Vector3.BACK  # (the machine rolls about this: PilotMech.basis)
		cam.global_basis = Basis(back.normalized(), _bank) * cam.global_basis
	if fx_k <= 0.0:
		return
	var low := 1.0 - smoothstep(4.0, 18.0, wash.player_agl)
	var amp := fx_k * smoothstep(90.0, 220.0, speed) * (0.04 + 0.1 * low) + fx_k * wash.player_wash * 0.04
	amp *= float(Game.settings.shake)  # (CAMERA SHAKE)
	if amp > 0.001:
		var t := _t
		cam.global_position += cam.global_basis * Vector3(sin(t * 61.0) + 0.6 * sin(t * 97.0 + 1.3), sin(t * 73.0 + 0.7) + 0.5 * sin(t * 131.0), 0.0) * amp


# --- The blob shadow: a dark TSF-shaped smudge cast along the sun, racing over the terrain ---

func _shadow_update() -> void:
	if p.phase != "mech" or not p.alive:
		_shadow.visible = false
		return
	var c := p.render_pos() + Game.origin + Vector3(0, 8.0, 0)  # world space, mid-height
	var tt := 0.0
	var at := c
	for i in 2:
		var g: float = Terrain.height(at.x, at.z)
		tt = (c.y - g) / maxf(-_sun_dir.y, 0.2)
		at = c + _sun_dir * tt
	var agl := c.y - Terrain.height(c.x, c.z)
	var fade := 1.0 - smoothstep(60.0, 140.0, agl)
	_shadow.visible = fade > 0.01
	if not _shadow.visible:
		return
	at.y = Terrain.height(at.x, at.z) + 0.35
	var up: Vector3 = Terrain.normal(at.x, at.z)
	var fwd := p.render_basis() * Vector3(0, 0, -1)
	fwd = (fwd - up * fwd.dot(up)).normalized()
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	var right := fwd.cross(up).normalized()
	var spread := 1.0 + clampf(agl / 80.0, 0.0, 1.0) * 0.6  # higher up, softer and larger
	_shadow.global_transform = Transform3D(Basis(right * 12.0 * spread, up, -fwd * 13.0 * spread), Game.to_render(at))
	var mat: ShaderMaterial = _shadow.material_override
	mat.set_shader_parameter("alpha", 0.5 * fade / spread)
	mat.set_shader_parameter("stance", p.stance)


# --- Pass-by whooshes ------------------------------------------------------------------------

func _whooshes(dt: float, in_mech: bool) -> void:
	# Keep each playing whoosh on the side of the thing it's for, sweeping back as it passes.
	var inv := p.render_basis().inverse()
	for i in range(_whoosh_track.size() - 1, -1, -1):
		var tr: Array = _whoosh_track[i]
		tr[2] -= dt
		var ap: AudioStreamPlayer3D = tr[0]
		var rel: Vector3 = inv * (tr[1] - p.pos)
		ap.position = Vector3(rel.x, 0.0, rel.z).normalized() * 2.0
		if tr[2] <= 0.0 or not ap.playing:
			_whoosh_track.remove_at(i)
	_whoosh_t -= dt
	_scan_t -= dt
	if not in_mech or speed < 75.0 or _whoosh_t > 0.0 or _scan_t > 0.0:
		return
	_scan_t = 0.06  # ~16 Hz is plenty: the look-ahead window is 0.24 s wide
	var hv := Vector3(p.vel.x, 0, p.vel.z)
	var hs := hv.length()
	if hs < 60.0:
		return
	var fwd := hv / hs
	var right := Vector3(-fwd.z, 0, fwd.x)
	var lead := hs * 0.24  # fire just before the pass: the take peaks ~0.25 s in
	var best := {}
	var best_lat := WHOOSH_RANGE
	var pos := p.pos
	var props: Props = Game.props
	if props:
		# Trees and the telegraph poles, by the props' own collision grid (snapped ones are gone).
		var c0 := Vector2i(floori((pos.x - 50.0) / Props.TREE_CELL), floori((pos.z - 50.0) / Props.TREE_CELL))
		for cz in range(c0.y, c0.y + 2):
			for cx in range(c0.x, c0.x + 2):
				for id in props._tree_grid.get(Vector2i(cx, cz), []):
					if props.broken[id] != 0:
						continue
					var box: AABB = props.tree_solids[id]
					if box.end.y < pos.y - 4.0:
						continue  # well below the feet
					var cand := _pass(box.get_center(), box.end.y, pos, fwd, right, lead)
					if not cand.is_empty() and absf(cand["lat"]) < best_lat:
						best_lat = absf(cand["lat"])
						best = cand
						best["key"] = box.position
						var pk := props.prop_kind[id]
						best["kind"] = "pole" if pk == Props.KIND_POLE else ("building" if pk >= Props.KIND_FIRST_BUILDING else "tree")
		# Buildings and the bridge.
		for b in props.solids:
			var box: AABB = b
			if absf(box.get_center().x - pos.x) > 120.0 or absf(box.get_center().z - pos.z) > 120.0:
				continue
			var near := Vector3(clampf(pos.x, box.position.x, box.end.x), 0.0, clampf(pos.z, box.position.z, box.end.z))
			if near.x == pos.x and near.z == pos.z:
				continue  # over or inside it
			if box.end.y < pos.y - 4.0:
				continue
			# Measured against the box's nearest point: its leading corner as you come up on it.
			var cand := _pass(Vector3(near.x, box.position.y, near.z), box.end.y, pos, fwd, right, lead)
			if not cand.is_empty() and absf(cand["lat"]) < best_lat:
				best_lat = absf(cand["lat"])
				best = cand
				best["key"] = box.position
				best["kind"] = "building"
	# The rest of the wing.
	for w in Game.wing:
		if not w.alive:
			continue
		var wp: Vector3 = w.pos
		var cand := _pass(wp, wp.y + 18.0, pos, fwd, right, lead + (w.vel as Vector3).dot(fwd) * -0.24)
		if not cand.is_empty() and absf(cand["lat"]) < best_lat:
			best_lat = absf(cand["lat"])
			best = cand
			best["key"] = w
			best["kind"] = "mech"
	if best.is_empty():
		return
	if _whooshed.get(best["key"], -1.0) > _t:
		return
	_whooshed[best["key"]] = _t + 4.0
	if _whooshed.size() > 64:
		for key in _whooshed.keys():
			if _whooshed[key] < _t:
				_whooshed.erase(key)
	_whoosh_t = WHOOSH_GAP
	_play_whoosh(best, hs)


## A candidate pass: where the thing is relative to the flight path, if it's about to go by
## within range. Empty if not.
func _pass(pt: Vector3, top: float, pos: Vector3, fwd: Vector3, right: Vector3, lead: float) -> Dictionary:
	if top < pos.y - 4.0 or pt.y > pos.y + 30.0:
		return {}
	var r := Vector3(pt.x - pos.x, 0.0, pt.z - pos.z)
	var along := r.dot(fwd)
	if along <= 0.0 or along > lead:
		return {}
	var lat := r.dot(right)
	if absf(lat) > WHOOSH_RANGE:
		return {}
	return {"lat": lat, "pt": Vector3(pt.x, pos.y, pt.z)}


## The pass-by's own sound by what it is (the Developer 2026-10-15: one artificial whoosh for everything,
## repeating): a tree's foliage thrashing in the wash, a pole's quick zip and its wires, a building's deep
## pressure whump off the wall, a wingmate's jets (pass_<kind>_N, three takes a kind; the old "whoosh"
## if a kind has none). Never the same take twice running for a kind; each started a little way in, its
## pitch and level varied, a big thing deeper.
const PASS_PITCH := {"tree": 1.0, "pole": 1.08, "building": 0.9, "mech": 1.0}
var _last_take := {}  # kind -> the take played last


func _play_whoosh(c: Dictionary, hs: float) -> void:
	if Game.sfx == null:
		return
	var kind := String(c.get("kind", "tree"))
	var takes: Array = Game.sfx._takes("pass_" + kind)
	if takes.is_empty():
		takes = Game.sfx._takes("whoosh")
	if takes.is_empty():
		return
	var ap: AudioStreamPlayer3D = null
	for a in _whoosh_players:
		if not a.playing:
			ap = a
			break
	if ap == null:
		ap = _whoosh_players[0]
	var close := 1.0 - clampf(absf(c["lat"]) / WHOOSH_RANGE, 0.0, 1.0)
	var fast := clampf((hs - 60.0) / 160.0, 0.0, 1.0)
	var pick: AudioStream = takes[randi() % takes.size()]
	if takes.size() > 1:
		while pick == _last_take.get(kind):
			pick = takes[randi() % takes.size()]
	_last_take[kind] = pick
	ap.stream = pick
	ap.pitch_scale = (0.88 + fast * 0.22 + randf_range(-0.08, 0.08)) * float(PASS_PITCH.get(kind, 1.0))
	ap.volume_db = -16.0 + close * 12.0 + fast * 5.0 + randf_range(-2.0, 1.0) + (2.0 if kind == "building" else 0.0)
	var rel: Vector3 = p.render_basis().inverse() * (c["pt"] - p.pos)
	ap.position = Vector3(rel.x, 0.0, rel.z).normalized() * 2.0
	ap.play(randf_range(0.0, 0.06))
	if _log:
		LogBatch.out("whoosh %s lat %.0f m  speed %d  vol %.1f dB" % [kind, c["lat"], hs, ap.volume_db])
	_whoosh_track.append([ap, c["pt"], 1.0])
	cockpit.jolt(0.04 + close * 0.12 * (0.5 + fast))


const AIR_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// Dust motes and wisps of air fixed in the world, wrapped in a box around whichever camera is
// drawing, each drawn as a quad stretched along the direction of travel: the parallax does the rest.
uniform vec3 wind_dir = vec3(0.0, 0.0, -1.0);
uniform vec3 orig_mod = vec3(0.0);
uniform float box = 80.0;
uniform float len = 4.0;
uniform float width = 0.05;
uniform float alpha = 0.0;
uniform float density = 1.0;
uniform float soft = 0.0;
uniform float near0 = 2.5;
uniform float near1 = 9.0;
uniform vec3 tint : source_color = vec3(0.8, 0.82, 0.85);
varying float v_a;

float h1(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float r = h1(seed);
	float r2 = h1(seed.zxy + 3.1);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float hb = box * 0.5;
	vec3 p = cam - vec3(hb) + mod(seed - cam - orig_mod + vec3(hb), vec3(box));
	vec3 rel = p - cam;
	float d = length(rel);
	vec3 a = abs(rel);
	float edge = max(a.x, max(a.y, a.z));
	float fade = smoothstep(near0, near1, d) * (1.0 - smoothstep(hb * 0.6, hb * 0.95, edge));
	vec3 view = rel / max(d, 0.001);
	vec3 side = cross(wind_dir, view);
	if (length(side) < 0.02) side = cross(vec3(0.0, 1.0, 0.0), view);
	side = normalize(side);
	float w = max(width * (0.7 + r2 * 0.6), d * 0.005);
	if (soft > 0.5) {
		w = width * (0.6 + r2 * 0.8);
	}
	float l = len * (0.55 + 0.9 * r);
	vec3 wv = p + wind_dir * l * VERTEX.y + side * w * VERTEX.x;
	VERTEX = (VIEW_MATRIX * vec4(wv, 1.0)).xyz;
	v_a = fade * alpha * step(r2, density) * (0.6 + 0.4 * r);
}

void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float a;
	if (soft > 0.5) {
		a = (1.0 - smoothstep(0.2, 1.0, length(q * vec2(1.0, 1.0)))) * (1.0 - q.y * q.y);
	} else {
		a = (1.0 - q.y) * (1.0 - q.x * q.x);
	}
	ALBEDO = tint * (1.0 - wx_ground.z);
	ALPHA = clamp(v_a * a, 0.0, 1.0);
}
"""

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
global uniform vec4 wx_ground;  // z: how dark it is (Weather.dark)
// Soft puffs, aged and drifted here from their spawn data: the CPU only writes new ones (BetaDust's;
// the jump units' own wash is GroundWash now).
uniform sampler2D dot : filter_linear;
uniform float now = 0.0;
uniform vec3 origin = vec3(0.0);
varying vec4 v_col;

void vertex() {
	float s0 = length(MODEL_MATRIX[0].xyz);
	float life = length(MODEL_MATRIX[1].xyz);
	float age = now - INSTANCE_CUSTOM.w;
	float k = age / life;
	float s = s0 * (1.0 + k * 2.6);
	vec3 at = MODEL_MATRIX[3].xyz - origin + INSTANCE_CUSTOM.xyz * (1.0 - exp(-1.8 * age)) / 1.8;
	if (k < 0.0 || k >= 1.0) s = 0.0;
	mat4 bb = mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, vec4(at, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_col = vec4(COLOR.rgb, COLOR.a * (1.0 - k) * min(k * 6.0, 1.0));
}

void fragment() {
	ALBEDO = v_col.rgb * (1.0 - wx_ground.z);
	ALPHA = clamp(v_col.a, 0.0, 1.0) * texture(dot, UV).a;
}
"""

const SHADOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A plan-view TSF: a long hull, the shoulder blocks and the jump units out back.
uniform float alpha = 0.5;
uniform float stance = 1.0;

float ell(vec2 p, vec2 c, vec2 r) { return 1.0 - smoothstep(0.75, 1.0, length((p - c) / r)); }

void fragment() {
	vec2 p = UV * 2.0 - 1.0; // x right, y back
	float s = ell(p, vec2(0.0, 0.0), vec2(0.22, mix(0.35, 0.75, stance)));
	s = max(s, ell(p, vec2(0.0, -0.15 * stance), vec2(0.62, 0.16)));
	s = max(s, ell(p, vec2(-0.33, 0.35 * stance), vec2(0.14, 0.28)));
	s = max(s, ell(p, vec2(0.33, 0.35 * stance), vec2(0.14, 0.28)));
	ALBEDO = vec3(0.06, 0.07, 0.09);
	ALPHA = s * alpha;
}
"""
