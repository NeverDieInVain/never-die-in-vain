class_name NavalLook
extends RefCounted
## The naval cinematics' time of day (2026-10-18; the TSF carrier's launch, scripts/carrier_scene.gd, and the
## battleships' bombardment, scripts/bombard_scene.gd): the sky (shaders/sky.gdshader), the sun, the ambient light
## and the fog for dusk (the default), dawn, day and night, and the colours the sea, the spray (Sea.splash_tint) and
## the deck lamps take.

const TODS := ["dusk", "night", "dawn", "day"]
const PRESETS := {
	"dusk": {"sun": Vector3(-0.55, 0.11, -0.83), "sun_col": Color(1.0, 0.62, 0.4), "sun_e": 1.5, "amb": Color(0.42, 0.38, 0.5), "amb_e": 0.75,
		"top": Color(0.12, 0.17, 0.38), "hor": Color(0.86, 0.56, 0.44), "glow": Color(1.0, 0.5, 0.25), "sunset": 1.0, "cover": 0.35,
		"lit": Color(1.0, 0.62, 0.4), "dark": Color(0.34, 0.24, 0.36), "fog": Color(0.66, 0.5, 0.48), "fog_d": 0.00028,
		"deep": Vector3(0.045, 0.075, 0.12), "crest": Vector3(0.085, 0.11, 0.16), "skyc": Vector3(0.66, 0.5, 0.5), "tint": Vector3(0.96, 0.82, 0.74), "lamps": true, "spray": Color(0.86, 0.74, 0.7)},
	"dawn": {"sun": Vector3(0.6, 0.13, 0.79), "sun_col": Color(1.0, 0.74, 0.62), "sun_e": 1.3, "amb": Color(0.45, 0.45, 0.58), "amb_e": 0.8,
		"top": Color(0.2, 0.3, 0.55), "hor": Color(0.9, 0.7, 0.66), "glow": Color(1.0, 0.62, 0.48), "sunset": 0.8, "cover": 0.3,
		"lit": Color(1.0, 0.75, 0.66), "dark": Color(0.45, 0.4, 0.5), "fog": Color(0.74, 0.66, 0.68), "fog_d": 0.00032,
		"deep": Vector3(0.07, 0.11, 0.16), "crest": Vector3(0.14, 0.17, 0.22), "skyc": Vector3(0.85, 0.72, 0.72), "tint": Vector3(1.0, 0.86, 0.8), "lamps": true, "spray": Color(0.92, 0.82, 0.8)},
	"day": {"sun": Vector3(0.4, 0.72, 0.35), "sun_col": Color(1.0, 0.97, 0.9), "sun_e": 1.6, "amb": Color(0.55, 0.6, 0.68), "amb_e": 0.8,
		"top": Color(0.22, 0.38, 0.64), "hor": Color(0.66, 0.7, 0.74), "glow": Color(1.0, 0.8, 0.6), "sunset": 0.0, "cover": 0.4,
		"lit": Color(0.96, 0.96, 0.97), "dark": Color(0.6, 0.63, 0.68), "fog": Color(0.68, 0.72, 0.76), "fog_d": 0.00022,
		"deep": Vector3(0.07, 0.15, 0.2), "crest": Vector3(0.13, 0.25, 0.29), "skyc": Vector3(0.62, 0.68, 0.74), "tint": Vector3(1.0, 1.0, 1.0), "lamps": false, "spray": Color(1.0, 1.0, 1.0)},
	"night": {"sun": Vector3(-0.3, 0.55, 0.2), "sun_col": Color(0.55, 0.65, 0.9), "sun_e": 0.22, "amb": Color(0.16, 0.2, 0.32), "amb_e": 0.5,
		"top": Color(0.01, 0.015, 0.04), "hor": Color(0.06, 0.08, 0.13), "glow": Color(0.2, 0.25, 0.4), "sunset": 0.0, "cover": 0.3,
		"lit": Color(0.25, 0.28, 0.36), "dark": Color(0.05, 0.06, 0.09), "fog": Color(0.05, 0.065, 0.1), "fog_d": 0.0004,
		"deep": Vector3(0.012, 0.02, 0.035), "crest": Vector3(0.025, 0.04, 0.06), "skyc": Vector3(0.08, 0.1, 0.16), "tint": Vector3(0.6, 0.66, 0.8), "lamps": true, "spray": Color(0.17, 0.19, 0.25)},
}


## The WorldEnvironment (sky shader, filmic, glow, fog) and its sun, added under `parent`: [env, sky_mat, sun].
static func build(parent: Node, shadow_dist := 520.0) -> Array:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("clouds", load("res://assets/sky/clouds.png"))
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = shadow_dist
	parent.add_child(sun)
	return [env, sky_mat, sun]


## Set the time of day on the sky, the sun, the ambient light and the fog; returns the preset (its sea colours
## "deep", "crest", "skyc", "tint" and "lamps" for the caller's water and lights).
static func apply(tod: String, env: Environment, sky_mat: ShaderMaterial, sun: DirectionalLight3D) -> Dictionary:
	var L: Dictionary = PRESETS.get(tod, PRESETS["dusk"])
	var d: Vector3 = (L["sun"] as Vector3).normalized()
	sun.look_at_from_position(Vector3.ZERO, -d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	sun.light_color = L["sun_col"]
	sun.light_energy = L["sun_e"]
	env.ambient_light_color = L["amb"]
	env.ambient_light_energy = L["amb_e"]
	env.fog_light_color = L["fog"]
	env.fog_density = L["fog_d"]
	sky_mat.set_shader_parameter("top_col", L["top"])
	sky_mat.set_shader_parameter("horizon_col", L["hor"])
	sky_mat.set_shader_parameter("ground_col", L["fog"])
	sky_mat.set_shader_parameter("glow_col", L["glow"])
	sky_mat.set_shader_parameter("sunset", L["sunset"])
	sky_mat.set_shader_parameter("cover", L["cover"])
	sky_mat.set_shader_parameter("cloud_lit", L["lit"])
	sky_mat.set_shader_parameter("cloud_dark", L["dark"])
	sky_mat.set_shader_parameter("sun_disc", 0.0 if tod == "night" else 4.0)
	var out := L.duplicate()
	out["sun_dir"] = d
	return out
