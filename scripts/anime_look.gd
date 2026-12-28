class_name AnimeLook
extends Node
## The LIGHT ANIME TREATMENT, a test the Developer compares (graphics page: ANIME LOOK, OFF / LIGHT /
## STRONG; Game.GFX "anime"; --anime=off|light|strong for a run). Thin ink lines, light snapped
## into soft bands, a crisp glint and a rim light on the machines, to tie the sortie to the lounge
## and visual-novel style without going full cel-shaded (the BETA stay wet and gross).
##
## How: the machines (shaders/mech.gdshader, gun_metal), the army's vehicles (ally_vehicle),
## buildings and props (building, prop_detail) get a stencil mark while it's on (their Shader
## resources' code swapped live: every material sharing them follows, nothing to track), and
## full-screen quads (shaders/anime_post.gdshader) multiply ink and banding into just those pixels
## from the depth and normal buffers (one per mark), plus an additive glint-and-rim quad on the
## machines. The BETA, the ground, sky, effects and the HUD carry no mark and are never touched.
## The cockpit (its own little world) gets the ink and bands on its framing, switchgear and the
## pilot's hands, keyed off its console light; its screens are not marked.
## OFF: no quads, no marks, the shaders' own code: exactly the old look and cost.
##
## Tests: --anime-cmp=<dir>:<t>[,<t>...] at each time (s, from the start): the game paused, the
## screen grabbed at OFF, LIGHT and STRONG (<dir>/anime_<t>_<level>.png), then on as before;
## --anime-cmp-dbg adds the post's normals, ink and light ratio at STRONG. --anime-debug=<1-3>:
## those views live.

const LAYER := 1 << 19  # (layer 20: only the quads live there; the cameras that show them add it)
## Shaders that carry the mark: path -> stencil reference (1 the world, 2 the machines).
const MARKED := {
	"res://shaders/mech.gdshader": 2,
	"res://shaders/gun_metal.gdshader": 2,
	"res://shaders/ally_vehicle.gdshader": 2,
	"res://shaders/building.gdshader": 1,
	"res://shaders/prop_detail.gdshader": 1,
}
const POST := "res://shaders/anime_post.gdshader"
const NAMES := ["off", "light", "strong", "painted"]
## The quads: group -> [stencil reference, variant].
const GROUPS := {"world": [1, ""], "machines": [2, ""], "gloss": [2, "GLOSS"], "cockpit": [3, ""]}
## Per level: the ink, the bands; per group the fade distances and the gloss.
const LEVELS := [
	{},
	{"ink_px": 1.0, "ink_k": 0.9, "ink_dark": 0.16, "depth_k": 0.03, "crease": 0.4, "crease_k": 0.45, "taps8": false,
		"band_k": 0.5, "band_soft": 0.12,
		"world": {"ink_near": 50.0, "ink_far": 220.0, "band_far": 900.0},
		"machines": {"ink_near": 80.0, "ink_far": 300.0, "band_far": 1200.0},
		"gloss": {"band_far": 600.0, "spec_k": 0.18, "rim_k": 0.3},
		"cockpit": {"ink_near": 2.5, "ink_far": 8.0, "band_far": 40.0, "ink_k": 0.6, "band_k": 0.35}},
	{"ink_px": 1.7, "ink_k": 1.0, "ink_dark": 0.06, "depth_k": 0.022, "crease": 0.28, "crease_k": 0.8, "taps8": true,
		"band_k": 1.0, "band_soft": 0.04,
		"world": {"ink_near": 120.0, "ink_far": 400.0, "band_far": 1600.0},
		"machines": {"ink_near": 160.0, "ink_far": 520.0, "band_far": 2000.0},
		"gloss": {"band_far": 1000.0, "spec_k": 0.4, "rim_k": 0.6},
		"cockpit": {"ink_near": 4.0, "ink_far": 10.0, "band_far": 40.0, "ink_k": 0.9, "band_k": 0.8}},
	# 3: MISSION STYLE PAINTED's soft lighting (scripts/mission_style.gd: not on the ANIME LOOK page): no
	# ink at all, broad soft light steps and a faint sky rim; its band and rim scale with STYLISATION.
	{"ink_px": 1.0, "ink_k": 0.0, "ink_dark": 1.0, "depth_k": 0.03, "crease": 0.4, "crease_k": 0.0, "taps8": false,
		"band_k": 0.7, "band_soft": 0.14,
		"world": {"ink_near": 0.0, "ink_far": 0.0, "band_far": 700.0},
		"machines": {"ink_near": 0.0, "ink_far": 0.0, "band_far": 900.0},
		"gloss": {"band_far": 500.0, "spec_k": 0.08, "rim_k": 0.22},
		"cockpit": {"ink_near": 0.0, "ink_far": 0.0, "band_far": 40.0, "ink_k": 0.0, "band_k": 0.35}},
]
static var painted_k := 1.0  # (level 3: MissionStyle's STYLISATION, 0..1, scales the band and the gloss)
const PARAMS := ["ink_px", "ink_k", "ink_dark", "ink_near", "ink_far", "depth_k", "crease", "crease_k", "taps8",
	"band_k", "band_soft", "band_far", "spec_k", "rim_k"]

static var _marked := false
static var _post_shaders := {}  # "ref/variant" -> Shader
static var debug := 0

var level := 0
var sun: DirectionalLight3D
var env: Environment
var key_light: Light3D  # the cockpit: its console light
var _quads := {}  # group -> MeshInstance3D
var _cams: Array[Camera3D] = []
var _cockpit_root: Node
var _cockpit_mats: Array[StandardMaterial3D] = []
var _cmp_dir := ""
var _cmp_times: Array[float] = []
var _cmp_dbg := false
var _t := 0.0
## --anime-ab (windowed, with --anime=light or strong): OFF, LIGHT and STRONG in turns of AB_N
## frames from 6 s in, the world view's and the cockpit's GPU time and the frame time averaged
## for each (the first frames after a flip left out: the timing lags); ANIMEAB lines at the end.
## OFF here hides the quads (no normal buffer, no post) but keeps the marks (a stencil write).
var _ab := false
var _ab_f := 0
var _ab_acc := [[0.0, 0.0, 0.0, 0], [0.0, 0.0, 0.0, 0], [0.0, 0.0, 0.0, 0]]  # per level: world ms, cockpit ms, frame ms, frames
var _ab_last := 0
const AB_N := 24


## The marked shaders' stencil writes, on or off (their code: every material sharing them follows).
static func mark_shaders(on: bool) -> void:
	if on == _marked:
		return
	_marked = on
	for path in MARKED:
		var sh := load(path) as Shader
		if sh == null:
			continue
		sh.code = marked_code(path, LitMode.code_for(path, sh))  # (its code as PER-PIXEL LIGHTING has it: LitMode)


## A shader's code with its stencil write while the marks are on (LitMode composes its code through this too).
static func marked_code(path: String, code: String) -> String:
	if not _marked or not MARKED.has(path):
		return code
	var at := code.find(";", code.find("shader_type")) + 1
	return code.substr(0, at) + "\nstencil_mode write, compare_always, %d;" % int(MARKED[path]) + code.substr(at)


## The sortie's over: the shaders' own code, and the post variants let go.
static func release() -> void:
	mark_shaders(false)
	_post_shaders.clear()


## A post variant: its stencil reference, and "" / GLOSS / DEBUG.
static func post_shader(ref: int, variant: String) -> Shader:
	var key := "%d/%s" % [ref, variant]
	if not _post_shaders.has(key):
		var code := (load(POST) as Shader).code
		code = code.replace("stencil_mode read, compare_equal, 1;", "stencil_mode read, compare_equal, %d;" % ref)
		if variant != "":
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define %s" % variant)
		var s := Shader.new()
		s.code = code
		_post_shaders[key] = s
	return _post_shaders[key]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the --anime-cmp grabs run paused)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--anime-debug="):
			debug = int(a.get_slice("=", 1))
		elif a == "--anime-ab":
			_ab = true
		elif a == "--anime-cmp-dbg":
			_cmp_dbg = true
		elif a.begins_with("--anime-cmp="):
			var v := a.get_slice("=", 1)
			var cut := v.rfind(":")
			_cmp_dir = v.substr(0, cut)
			for s in v.substr(cut + 1).split(","):
				_cmp_times.append(float(s))
			DirAccess.make_dir_recursive_absolute(_cmp_dir)
	if DisplayServer.get_name() == "headless":
		_cmp_times.clear()  # (nothing is drawn headless: no frames to grab)


## World: the quads go under `world_parent` (the world viewport); `cams` show them (their layer).
func setup_world(world_parent: Node, the_sun: DirectionalLight3D, the_env: Environment, cams: Array) -> void:
	sun = the_sun
	env = the_env
	for c in cams:
		if c and not _cams.has(c):
			_cams.append(c)
	for g in ["world", "machines", "gloss"]:
		_quads[g] = _quad(g)
		world_parent.add_child(_quads[g])


## Cockpit: its quad in the cockpit's world, its lit materials marked while on.
func setup_cockpit(cockpit_root: Node3D, light: Light3D) -> void:
	_cockpit_root = cockpit_root
	key_light = light
	var q := _quad("cockpit")
	q.layers = 1
	cockpit_root.add_child(q)
	_quads["cockpit"] = q


func _quad(g: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	mi.mesh = qm
	mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.ignore_occlusion_culling = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.layers = LAYER
	var m := ShaderMaterial.new()
	m.render_priority = Material.RENDER_PRIORITY_MIN  # (first in the transparent pass: effects and holograms go over it)
	if g == "gloss":
		m.render_priority += 1  # (after the bands it brightens)
	mi.material_override = m
	mi.visible = false
	return mi


func set_level(l: int) -> void:
	l = clampi(l, 0, 3)
	mark_shaders(l > 0)
	for c in _cams:
		if is_instance_valid(c):
			c.cull_mask = (c.cull_mask | LAYER) if l > 0 else (c.cull_mask & ~LAYER)
	_mark_cockpit(l > 0)
	level = l
	for g in _quads:
		var q: MeshInstance3D = _quads[g]
		q.visible = l > 0 and not (g == "gloss" and debug > 0)
		if l == 0:
			continue
		var p: Dictionary = LEVELS[l].duplicate()
		p.merge(LEVELS[l][g], true)
		var m := q.material_override as ShaderMaterial
		var variant: String = GROUPS[g][1]
		m.shader = post_shader(int(GROUPS[g][0]), "DEBUG" if debug > 0 and variant == "" else variant)
		for k in PARAMS:
			var v = p.get(k, 0.0)
			if l == 3 and k in ["band_k", "spec_k", "rim_k"]:
				v = float(v) * painted_k
			m.set_shader_parameter(k, v)
		m.set_shader_parameter("debug", debug)
		m.set_shader_parameter("light_point", g == "cockpit")
	_update_light()


## The cockpit's own lit materials (framing, switchgear, the hands): marked while it's on.
func _mark_cockpit(on: bool) -> void:
	if _cockpit_root == null:
		return
	if on:
		_collect(_cockpit_root, {})  # (again each time: anything built since)
	for m in _cockpit_mats:
		if on:
			m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
			m.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
			m.stencil_reference = int(GROUPS["cockpit"][0])
		else:
			m.stencil_mode = BaseMaterial3D.STENCIL_MODE_DISABLED
	if not on:
		_cockpit_mats.clear()


func _collect(n: Node, seen: Dictionary) -> void:
	if n is GeometryInstance3D:
		var mats: Array = [(n as GeometryInstance3D).material_override]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mi := n as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				mats.append(mi.get_surface_override_material(i))
				mats.append(mi.mesh.surface_get_material(i))
		for m in mats:
			var s := m as StandardMaterial3D
			if s and not seen.has(s) and not _cockpit_mats.has(s) and s.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
					and s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and s.stencil_mode == BaseMaterial3D.STENCIL_MODE_DISABLED:
				seen[s] = true
				_cockpit_mats.append(s)
	for c in n.get_children():
		_collect(c, seen)


func _update_light() -> void:
	if level == 0:
		return
	if sun and env:
		var a := _lum(env.ambient_light_color) * env.ambient_light_energy
		var s := _lum(sun.light_color) * sun.light_energy if sun.visible else 0.0
		var d := sun.global_transform.basis.z.normalized()
		for g in ["world", "machines", "gloss"]:
			var m := (_quads[g] as MeshInstance3D).material_override as ShaderMaterial
			m.set_shader_parameter("light_dir", d)
			m.set_shader_parameter("amb", a)
			m.set_shader_parameter("sun", s)
			m.set_shader_parameter("sun_col", sun.light_color)
	if _quads.has("cockpit") and is_instance_valid(key_light):
		var m := (_quads["cockpit"] as MeshInstance3D).material_override as ShaderMaterial
		m.set_shader_parameter("light_pos", key_light.global_position)
		m.set_shader_parameter("amb", 0.32)
		m.set_shader_parameter("sun", 0.6)


static func _lum(c: Color) -> float:
	var l := c.srgb_to_linear()
	return l.r * 0.2126 + l.g * 0.7152 + l.b * 0.0722


func _process(dt: float) -> void:
	_update_light()  # (weather, the cockpit's head moving: a handful of uniforms)
	if _ab:
		_ab_tick()
	if _cmp_times.is_empty() or get_tree().paused:
		return
	_t += dt
	if _t >= _cmp_times[0]:
		_grab(_cmp_times.pop_front())


## --anime-cmp: the same paused moment at every level (and the debug views), then on as before.
func _grab(t: float) -> void:
	var was := String(Game.gfx_sel.get("anime", "off"))
	get_tree().paused = true
	var ts := Engine.time_scale
	Engine.time_scale = 0.0  # (the always-processing bits too: the camera, the exhaust)
	var shots := [["off", 0], ["light", 0], ["strong", 0]]
	if _cmp_dbg:
		shots += [["strong", 1], ["strong", 2], ["strong", 3]]
	for sh in shots:
		debug = sh[1]
		Game.gfx_sel["anime"] = sh[0]
		Game.quality_changed.emit()
		for f in 4:  # (the swapped shaders compile; a few frames to settle)
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s/anime_%05.1f_%s%s.png" % [_cmp_dir, t, sh[0], "" if sh[1] == 0 else "_dbg%d" % sh[1]]
		img.save_png(path)
		LogBatch.out("ANIME CMP %s" % path)
	debug = 0
	Game.gfx_sel["anime"] = was
	Game.quality_changed.emit()
	Engine.time_scale = ts
	get_tree().paused = false


func _ab_tick() -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := (now - _ab_last) / 1000.0
	_ab_last = now
	_t += get_process_delta_time() if _cmp_times.is_empty() else 0.0
	if _t < 6.0 or _quads.is_empty() or level == 0:
		return
	var world_rid := (_quads["world"] as Node).get_viewport().get_viewport_rid()
	var root_rid := get_viewport().get_viewport_rid()
	if _ab_f == 0:
		RenderingServer.viewport_set_measure_render_time(world_rid, true)
		RenderingServer.viewport_set_measure_render_time(root_rid, true)
	_ab_f += 1
	var l := (_ab_f / AB_N) % 3
	if _ab_f % AB_N == 0:
		if l > 0:
			set_level(l)
		for q in _quads.values():
			(q as MeshInstance3D).visible = l > 0 and not (q == _quads["gloss"] and debug > 0)
	elif _ab_f % AB_N >= 5:
		var a: Array = _ab_acc[l]
		a[0] += RenderingServer.viewport_get_measured_render_time_gpu(world_rid)
		a[1] += RenderingServer.viewport_get_measured_render_time_gpu(root_rid)
		a[2] += frame_ms
		a[3] += 1


func _exit_tree() -> void:
	if not _ab:
		return
	for l in 3:
		var a: Array = _ab_acc[l]
		if a[3] > 0:
			LogBatch.out("ANIMEAB %s: %d frames  world GPU %.3f ms  cockpit GPU %.3f ms  frame %.2f ms" % [NAMES[l].to_upper(), a[3], a[0] / a[3], a[1] / a[3], a[2] / a[3]])
