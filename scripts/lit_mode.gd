class_name LitMode
extends RefCounted
## PER-PIXEL LIGHTING (the Developer 2026-11-12: "in general you can see the triangles in game, but you can't in Blender"):
## the models were lit per vertex (render_mode vertex_lighting, Gouraud: a leftover from the old PS2-style cap), so a big
## plate's light was smeared across its triangles and every triangle showed. Behind MODEL DETAIL (Game.GFX "models" "lit"):
##   0 (SHORTEST, POTATO's): everything per vertex, as before (very weak PCs).
##   1 (SHORT, LOW's): the TSFs per pixel at every distance: their armour (mech.gdshader, its MECH_PP code: what the old
##     per-pixel twin near the camera drew, MechModel.pp_material, now on every machine, so nothing changes at a distance),
##     their guns (gun_metal) and shields (shield).
##   2 (STANDARD up): the army's vehicles (ally_vehicle) and the props (prop_detail) too.
## The BETA swarm and the soldiers stay per vertex at every setting.
## How: the Shader resources' own code, swapped live once on a change (as AnimeLook's marks: every material sharing a shader
## follows, no material swaps, no nodes, no draw calls); the code is the file's with its render_mode's "vertex_lighting" turned
## to "diffuse_lambert" (the vertex lighting's own diffuse: the same brightness) and LIT_PP defined; mech.gdshader: MECH_PP, the
## approved near look. AnimeLook composes its stencil mark onto this (code_for); LaserKill's holed armour follows it.
## --lit=0|1|2 overrides the setting for a run (A/B shots).

const MECH := "res://shaders/mech.gdshader"
const TSF := [MECH, "res://shaders/gun_metal.gdshader", "res://shaders/shield.gdshader"]
const WORLD := ["res://shaders/ally_vehicle.gdshader", "res://shaders/prop_detail.gdshader"]

static var level := 0
static var _orig := {}  # path -> the file's own code
static var _held := {}  # path -> the Shader (held, so a reload never brings back the file's code behind our back)


static func forced() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lit="):
			return int(a.substr(6))
	return -1


## The setting's level (MaterialDetail.apply, from MODEL DETAIL); the shaders' code changes only where it changes.
static func apply(lv: int) -> void:
	if forced() >= 0:
		lv = forced()
	if lv == level:
		return  # (0 at start: the files' own code)
	level = lv
	for path in TSF + WORLD:
		var sh := _shader(path)
		if sh == null:
			continue
		var code := AnimeLook.marked_code(path, code_for(path, sh))
		if sh.code != code:
			sh.code = code


static func per_pixel(path: String) -> bool:
	return level >= (1 if path in TSF else 2) and (path in TSF or path in WORLD)


## A shader's code at the current level (the file's, captured the first time it is asked for).
static func code_for(path: String, sh: Shader) -> String:
	if not _orig.has(path):
		_orig[path] = sh.code
		_held[path] = sh
	var code: String = _orig[path]
	if not per_pixel(path):
		return code
	if path.ends_with("mech.gdshader"):
		return code.replace("render_mode vertex_lighting;", "#define MECH_PP")  # (MechModel._pp_sync's twin, the same code)
	# (Lambert, as the vertex lighting's diffuse: the default Burley lit the same paint brighter. None of these names a diffuse.)
	code = code.replace("vertex_lighting", "diffuse_lambert")
	return code.replace("shader_type spatial;", "shader_type spatial;\n#define LIT_PP")


## The file's own code (LaserKill builds its holed armour from it: its anchors are in the vertex-lit file).
static func file_code(path: String, sh: Shader) -> String:
	code_for(path, sh)
	return _orig[path]


static func _shader(path: String) -> Shader:
	if _held.has(path):
		return _held[path]
	var sh := load(path) as Shader
	if sh != null:
		code_for(path, sh)
	return sh
