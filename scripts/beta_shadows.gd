class_name BetaShadows
extends Node3D
## Contact shadows: a soft dark blob on the ground under each BETA individual near the pilot
## (Swarm._active: the ones up close, the same list on a client), sized and stretched to its
## kind, so they sit on the ground instead of floating over it. A leaping Tank-class's stays on
## the ground under it, smaller and fainter the higher it is (the leap reads).
##
## One MultiMesh of small grids (MAX of them), alpha-blended, no depth write; its shader lays
## every vertex onto the terrain (the same height function as the swarm), so a blob follows the
## slope it's on. The CPU only writes each one's transform and strength per frame (the active
## ones, nearest first up to MAX, inside RANGE). Lives in the world viewport (render space).
## --nobetashadows: off (A/B).

const MAX := 256
## EFFECTS & ANIMATION (CPU) POTATO: fewer at once (looks only).
static var cap := MAX
const RANGE := 320.0  # m: past this no blobs (they fade out from FADE_FROM in the shader)
## Per kind (Swarm.K_*): blob half-width, half-length (m) and darkness.
## BETA CLARITY (scripts/clarity.gd): the Grapplers' and Destroyers' blobs darker, wider and fuller (out past the body, so they show); a Fort-class's
## half-width, half-length (m) under its body (its legs span ~70 m; the blob under the hide, not the whole stance).
const CLARITY_DARK := 0.72
const CLARITY_GROW := 1.2
const FORT_SIZE := Vector2(20.0, 24.0)
const SIZE := [Vector3(3.4, 4.0, 0.6), Vector3(1.3, 1.5, 0.5), Vector3(10.0, 12.5, 0.6), Vector3(12.5, 17.5, 0.65), Vector3(1.8, 1.8, 0.5)]

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
#include "res://shaders/height.gdshaderinc"
varying float strength;
varying float core;
void vertex() {
	strength = COLOR.a;
	core = mix(0.3, 0.55, 1.0 - COLOR.r);  // (COLOR.r 0: BETA CLARITY's big blob, a darker middle reaching further out)
	// (MODEL_MATRIX has the instance's transform: a yaw and a flat scale, y untouched, so the
	// world height is the instance's y plus VERTEX.y)
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y = terrain_height(w.xz + origin_xz) + 0.18 - MODEL_MATRIX[3].y;
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;  // (0 middle, 1 the blob's rim)
	float a = 1.0 - smoothstep(core, 1.0, r);
	float fade = 1.0 - smoothstep(220.0, 320.0, -VERTEX.z);
	ALBEDO = vec3(0.05, 0.04, 0.035);
	ALPHA = a * strength * fade;
}
"""

var swarm: Swarm
var _mm: MultiMesh
var _off := OS.get_cmdline_user_args().has("--nobetashadows")
var _d2 := PackedFloat32Array()
var _pick: Array = []
var _log := OS.get_cmdline_user_args().has("--shadowlog")
var _log_t := 0.0
var _pf := -1  # the physics tick the blobs were last laid out for


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _off:
		return
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	pm.subdivide_width = 2  # (a 4 x 4 grid of corners: enough to follow a slope or a rise)
	pm.subdivide_depth = 2
	_mm.mesh = pm
	_mm.instance_count = MAX
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = -1  # (under the dust)
	mi.material_override = mat
	add_child(mi)


func _process(_dt: float) -> void:
	if _log and swarm != null and Game.player == null:
		LogBatch.out("SHADOWLOG no player")
	if _off or swarm == null or Game.player == null:
		return
	# Everything read here (the individuals, the pilot, the world origin) moves only in the physics
	# tick: a frame with no tick since the last layout would write the same blobs again.
	var pf := Engine.get_physics_frames()
	if pf == _pf:
		return
	_pf = pf
	var t_prof := Hitch.t()
	var me: Vector3 = Game.player.pos
	var org: Vector3 = Game.origin
	var ki := swarm._ki
	var nki := ki.size()
	var r2 := RANGE * RANGE
	var n := 0
	var big := Clarity.on()
	if big:
		# (BETA CLARITY: a blob under each Fort-class too, first: never crowded out by the swarm's)
		for f: FortClass in FortClass.all:
			if n >= cap or not is_instance_valid(f) or f.dead:
				continue
			var fd := Vector2(f.pos.x - me.x, f.pos.z - me.z)
			if fd.length_squared() > r2:
				continue
			_mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, f.yaw) * Basis.from_scale(Vector3(FORT_SIZE.x, 1.0, FORT_SIZE.y)), Vector3(f.pos.x - org.x, 0.0, f.pos.z - org.z)))
			_mm.set_instance_color(n, Color(0, 1, 1, CLARITY_DARK))
			n += 1
	var al := swarm._alive  # (the store's arrays by id, read directly: an accessor call per BETA costs ~5x the old Dictionary read, perf 2026-12-08; every record here is a real one and nothing in this loop writes the arrays)
	var fl := swarm._fl
	var pa := swarm._pos
	var yw := swarm._yaw
	for c: Dictionary in swarm._active:
		if n >= cap:
			break
		var id: int = c["id"]
		if al[id] == 0 or (fl[id] & Swarm.F_LATCHED) != 0:
			continue
		var pos: Vector3 = pa[id]
		var dx := pos.x - me.x
		var dz := pos.z - me.z
		if dx * dx + dz * dz > r2:
			continue
		var k: int = ki[id] if id < nki else 0
		var sz: Vector3 = SIZE[clampi(k, 0, 4)]
		if big and (k == Swarm.K_GRAPPLER or k == Swarm.K_DESTROYER):
			sz = Vector3(sz.x * CLARITY_GROW, sz.y * CLARITY_GROW, CLARITY_DARK)  # (BETA CLARITY: the big ones sit on the ground harder)
		var dk := sz.z
		var sc := 1.0
		if (fl[id] & Swarm.F_AIR) != 0:
			# (up in a leap: its shadow stays on the ground, smaller and fainter the higher it is)
			var agl := maxf(pos.y - Terrain.height(pos.x, pos.z), 0.0)
			sc = clampf(1.0 - agl / 40.0, 0.45, 1.0)
			dk *= sc
		var yaw: float = yw[id]
		var b := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sz.x * sc, 1.0, sz.y * sc))
		_mm.set_instance_transform(n, Transform3D(b, Vector3(pos.x - org.x, 0.0, pos.z - org.z)))
		_mm.set_instance_color(n, Color(0.0 if big and (k == Swarm.K_GRAPPLER or k == Swarm.K_DESTROYER) else 1.0, 1, 1, dk))
		n += 1
	_mm.visible_instance_count = n
	Hitch.lap("beta_shadows", t_prof)
	if _log:
		_log_t += _dt
		if _log_t > 2.0:
			_log_t = 0.0
			LogBatch.out("SHADOWLOG active %d blobs %d" % [swarm._active.size(), n])
