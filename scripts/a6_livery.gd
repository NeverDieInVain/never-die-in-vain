class_name A6Livery
extends RefCounted
## The A-6 Intruder TSA (Japan: Type-81 Wadatsumi)'s livery (the Developer 2026-11-03: "color and texture it, with a basic livery system";
## tools/blender/a6_wadatsumi.py): its mesh has one material per colour class (a6_primary, a6_secondary, a6_dark,
## a6_glow); a livery gives each class a colour, multiplied over the shared baked detail map (assets/units/a6/
## a6_detail.png: ambient occlusion, worn edges, grime) and GPT's surface tile. apply(model, livery) dresses an instanced a6_wadatsumi.glb.

const DETAIL := "res://assets/units/a6/a6_detail.png"
const DETAIL_FAR := "res://assets/units/a6/a6_detail_far.png"  # (the far LOD's own: a6_wadatsumi_far.glb, its own UVs)
## The barrels (class "barrel"): their own gunmetal, not the livery's (a "barrel" colour in a livery tints it: the
## wreck's), heating under fire (shaders/a6_barrel.gdshader; set_heat).
const BARREL_TEX := "res://assets/units/a6/tex/a6_barrel_steel.png"
const BARREL_SHADER := preload("res://shaders/a6_barrel.gdshader")
## GPT's tile at the machine's scale, over the livery's colours (tools/a6_surface_tex.py; 2026-11-07).
const SURFACE := "res://assets/units/a6/a6_surface.png"
const ARMOUR_SHADER := preload("res://shaders/a6_armour.gdshader")
## The presets: a name -> {class: colour}. "charcoal" the default (the Developer's textured reference: dark
## charcoal-purple armour, a light cool grey frame); "imperial" the box art's navy blue.
const PRESETS := {
	"charcoal": {"primary": Color("#3a3240"), "secondary": Color("#8a8e96"), "dark": Color("#0d0e10"), "glow": Color("#ff8a20")},
	"imperial": {"primary": Color("#22385c"), "secondary": Color("#6e7278"), "dark": Color("#0d0e10"), "glow": Color("#ff8a20")},
	"un_white": {"primary": Color("#c9ccd0"), "secondary": Color("#4a5568"), "dark": Color("#101114"), "glow": Color("#ff8a20")},
	"sea_grey": {"primary": Color("#5d6a73"), "secondary": Color("#9aa1a6"), "dark": Color("#111214"), "glow": Color("#ff8a20")},
	"burnt": {"primary": Color("#1a1817"), "secondary": Color("#2b2927"), "dark": Color("#0a0a0a"), "glow": Color("#000000"), "barrel": Color("#404040")},  # (a wreck)
}
const DEFAULT := "charcoal"
static var _mats := {}  # str(livery) -> {class: Material}


## The livery's materials (cached per livery: every A-6 in one livery shares them, one material set to draw).
static func materials(livery: Dictionary, far := false) -> Dictionary:
	var key := str(livery) + ("far" if far else "")
	if _mats.has(key):
		return _mats[key]
	var path := DETAIL_FAR if far else DETAIL
	var tex := load(path) as Texture2D if ResourceLoader.exists(path) else null
	var out := {}
	for c in ["primary", "secondary", "dark", "glow"]:
		var col: Color = livery.get(c, PRESETS[DEFAULT][c])
		if c == "glow":
			var g := StandardMaterial3D.new()
			g.albedo_color = col
			g.emission_enabled = true
			g.emission = col
			g.emission_energy_multiplier = 2.5
			out[c] = g
			continue
		var m := ShaderMaterial.new()  # (armour, frame: GPT's tile at the machine's scale: shaders/a6_armour.gdshader)
		m.shader = ARMOUR_SHADER
		m.set_shader_parameter("base_color", col)  # (a Color: source_color takes it to linear)
		m.set_shader_parameter("detail_tex", tex)
		m.set_shader_parameter("surf_tex", load(SURFACE))
		m.set_shader_parameter("channel", Vector2(0.0, 1.0) if c == "secondary" else Vector2(1.0, 0.0))
		m.set_shader_parameter("tile_m", 3.0 if c == "secondary" else 8.0)
		m.set_shader_parameter("surf_k", 0.6 if c == "dark" else (0.75 if c == "secondary" else 0.85))
		m.set_shader_parameter("roughness_k", 0.9 if c == "dark" else 0.75)  # (matte dark: shiny, it flashed white and read as a hole; the joints' caps are dark too)
		out[c] = m
	var bm := ShaderMaterial.new()
	bm.shader = BARREL_SHADER
	bm.set_shader_parameter("steel_tex", load(BARREL_TEX))
	var bt: Color = livery.get("barrel", Color.WHITE)
	bm.set_shader_parameter("tint", Vector3(bt.r, bt.g, bt.b))
	out["barrel"] = bm
	_mats[key] = out
	return out


## The barrels' heat (0-1: tint, then the glow) on a dressed model: the shoulder pods' and the wrists'.
static func set_heat(model: Node, pods: float, wrists: float) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"heat_pods", pods)
		mi.set_instance_shader_parameter(&"heat_wrists", wrists)


## Its wear, 0 (fresh) .. 1 (battered): the armour scorched and scraped bare (shaders/a6_armour.gdshader; Allies._walker_wear).
static func set_damage(model: Node, d: float) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.set_instance_shader_parameter(&"damage", d)


## Dress an instanced a6_wadatsumi.glb (far: a6_wadatsumi_far.glb) in `livery` (a preset's name, or a
## {class: colour} dictionary; missing classes take the default's).
static func apply(model: Node, livery: Variant = DEFAULT, far := false) -> void:
	var liv: Dictionary = PRESETS.get(String(livery), PRESETS[DEFAULT]) if livery is String else livery
	var mats := materials(liv, far)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(si)
			var nm := String(sm.resource_name) if sm else ""
			var c := nm.trim_prefix("a6_")
			if mats.has(c):
				mi.set_surface_override_material(si, mats[c])
