class_name RoomLight
extends RefCounted
## The base rooms' time of day (2026-10-24, the Developer: "some rooms are a bit dark, can you do variants e.g. a bright
## day"): DAY (bright: a warm-white overhead, a light ambient, the lamps low), EVENING (the approved look, the default) and
## NIGHT (dark blue, the lamps carrying the room). A room hands over its environment, its overhead light and its lamps
## (with their own energies) and the view materials in its glb (a window, the hangar door), whose art is swapped for
## assets/lounge/views/<view>_<preset>.png.

const PRESETS := ["day", "evening", "night", "flat"]
const NAMES := {"day": "DAY", "evening": "EVENING", "night": "NIGHT", "flat": "FLAT"}
## ambient colour / energy, the overhead light's colour / energy (x the room's own), the lamps' energy (x their own)
const P := {
	"day": {"amb": Color(0.86, 0.89, 0.95), "amb_e": 0.9, "top": Color(1.0, 0.97, 0.9), "top_k": 2.0, "lamp_k": 0.35, "fill_k": 0.7, "view_glow": 0.25},
	"evening": {"amb": Color(0.42, 0.47, 0.62), "amb_e": 0.55, "top": Color(0.82, 0.88, 1.0), "top_k": 1.0, "lamp_k": 1.0, "fill_k": 1.0, "view_glow": 1.0},
	"night": {"amb": Color(0.24, 0.29, 0.48), "amb_e": 0.32, "top": Color(0.6, 0.7, 1.0), "top_k": 0.3, "lamp_k": 1.1, "fill_k": 1.0, "view_glow": 0.8},
	# FLAT (the Developer 2026-10-26: "add some flat brighter lighting to the room so I can see it more clearly"): a strong
	# neutral ambient, a soft overhead without shadows, the lamps barely on, no SSAO: everything evenly lit, readable
	"flat": {"amb": Color(0.95, 0.96, 1.0), "amb_e": 1.45, "top": Color(1.0, 0.99, 0.96), "top_k": 1.1, "lamp_k": 0.15, "fill_k": 0.5, "view_glow": 0.2,
		"shadows": false, "ssao": false},
}


## The preset asked for on the command line (--light=day|evening|night), else evening.
static func from_args() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--light=") and a.substr(8) in PRESETS:
			return a.substr(8)
	return "evening"


static func next(p: String) -> String:
	return PRESETS[(PRESETS.find(p) + 1) % PRESETS.size()]


## Lights the room for `p`. lamps / fills: [[Light3D, its own energy]] (lamps: sconces and lanterns, dimmed by day;
## fills: screens, candles and the like, a little lower by day). top_e: the overhead light's own energy.
static func apply(p: String, env: Environment, top: DirectionalLight3D, top_e: float, lamps: Array, fills: Array) -> void:
	var c: Dictionary = P[p]
	env.ambient_light_color = c["amb"]
	env.ambient_light_energy = c["amb_e"]
	top.light_color = c["top"]
	top.light_energy = top_e * float(c["top_k"])
	top.shadow_enabled = bool(c.get("shadows", true))
	if c.has("ssao"):
		env.ssao_enabled = bool(c["ssao"])
	for l in lamps:
		(l[0] as Light3D).light_energy = float(l[1]) * float(c["lamp_k"])
	for l in fills:
		(l[0] as Light3D).light_energy = float(l[1]) * float(c["fill_k"])


## Swaps the art of the materials named `mat` under `root` for assets/lounge/views/<view>_<p>.png (albedo and glow).
static func swap_view(root: Node, mat: String, view: String, p: String) -> void:
	var path := "res://assets/lounge/views/%s_%s.png" % [view, "day" if p == "flat" else p]  # (flat: the day's views)
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null and m.resource_name == mat:
				m.albedo_texture = tex
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # (a view out shows its own art: the room's lights don't wash it out)
				m.albedo_color = Color.WHITE * (0.92 if p == "night" else 1.0)
				if m.emission_enabled:
					m.emission_texture = tex
					if not m.has_meta("glow"):
						m.set_meta("glow", m.emission_energy_multiplier)
					m.emission_energy_multiplier = float(m.get_meta("glow")) * float(P[p]["view_glow"])  # (by day the view is bright already)
