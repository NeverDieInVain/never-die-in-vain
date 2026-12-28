class_name Weather
extends Node3D
## Per-mission weather: the sky and light (clear, overcast, storm, dusk), fog banks lying in the
## valleys (the environment's height fog: free), and rain (one mesh of streaks that wraps round the
## camera in its vertex shader: one draw for the main sensor and the chase view, no per-frame script).
##
## Mission JSON: "weather": "rain"  (a preset), or {"preset": "dusk", "rain": 0.4, "fog": 0.6}.
## Presets: clear, overcast, rain, storm, dusk, dusk_rain, fog. Test override: --weather=dusk,rain=0.5,fog=0.3
## Extra keys (the spec or --weather=): "wind" m/s and "wind_dir" degrees (0 = from the north,
## blowing south; default per preset, the direction from the zone), "lightning" (strikes per ~12 s;
## storm 1), "ash" 0..1 (battlefield ash and smoke haze anywhere; otherwise it thickens near the
## zone's front line), "smoke" (war smoke columns on the horizon, 0..4; default 3).
## "clear" at LOW leaves the environment exactly as main.gd made it.
##
## TIME OF DAY (the Developer 2026-12-24: "support for setting a maps time of day"): the mission's "time_of_day" (TIMES), or
## "time=night" in the spec; none: the weather's own light, as ever. The hour picks the sky, the weather keeps its rain, fog,
## wind and lightning: a fair sky by that hour, or a grey one under cloud (_at_time). To look at only: nothing in play asks.
## What paints its own light (the ground, trees, grass, sea) takes the sky's light tint; painted smoke and dust take `dim`
## (the global wx_ground.z, how dark it is: 0 by day; plain unshaded materials through dims()).
##
## SKY / WEATHER FX (Game.GFX "skyfx", --skyfx=low|medium|high; live on Game.quality_changed):
##   LOW     the original: Godot's gradient sky, linear tonemap, no glow, the rain as it was.
##   MEDIUM  the sky shader (shaders/sky.gdshader: two drifting cloud layers, the sun disc and halo,
##           horizon haze in the fog's colour, war smoke columns), cloud shadows drifting over the
##           ground (shaders/weather.gdshaderinc, in the terrain) and dimming the sun on the machines
##           under them, a filmic tonemap and a colour grade per sky, a cheap glow on HDR things
##           (lasers, blasts, plumes, tracers, the sun, embers), rain drops on the sensor screens,
##           wet sheen and puddles, lightning, ash and embers near the front, the rain on the wind.
##   HIGH    three cloud layers with a domain warp, more ash, a wider glow.
##   Audio at every tier: rain drumming on the hull, thunder (LOW: heard, not seen).
## Nothing here is networked: every machine builds the same weather from the mission / sortie spec
## (the zone, preset and wind are data). Lightning is local cosmetics: its timing is seeded from the
## spec, but each machine runs its own clock (no traffic; a flash can differ between machines).

const RAIN_LAYER := 8  # render layer 4: the main sensor and the chase view see it, the small sensors don't
const STREAKS := 4500
const BOX := Vector3(90.0, 60.0, 90.0)
const ASH_BOX := Vector3(64.0, 36.0, 64.0)

const PRESETS := {
	"clear": {},
	"overcast": {"sky": "overcast", "fog": 0.12},
	"rain": {"sky": "overcast", "rain": 0.7, "fog": 0.22},
	"storm": {"sky": "storm", "rain": 1.0, "fog": 0.35, "lightning": 1.0},
	"dusk": {"sky": "dusk", "fog": 0.1},
	"dusk_rain": {"sky": "dusk", "rain": 0.5, "fog": 0.22},
	"fog": {"sky": "overcast", "fog": 1.0},
}
const WIND := {"clear": 4.0, "overcast": 6.0, "rain": 8.0, "storm": 14.0, "dusk": 3.0, "dusk_rain": 7.0, "fog": 1.5}

## Sky looks: [sky top, horizon, ground horizon, ambient, ambient energy, sun rotation (deg),
## sun colour, sun energy, fog colour, terrain light tint].
const SKIES := {
	"overcast": [Color(0.47, 0.5, 0.54), Color(0.63, 0.64, 0.66), Color(0.6, 0.61, 0.62), Color(0.62, 0.63, 0.66), 0.85,
		Vector3(-70, -30, 0), Color(0.92, 0.94, 1.0), 0.4, Color(0.6, 0.61, 0.63), Color(0.8, 0.81, 0.84)],
	"storm": [Color(0.3, 0.32, 0.36), Color(0.46, 0.47, 0.5), Color(0.42, 0.43, 0.45), Color(0.5, 0.52, 0.56), 0.75,
		Vector3(-72, -30, 0), Color(0.85, 0.88, 0.95), 0.28, Color(0.42, 0.44, 0.47), Color(0.6, 0.62, 0.66)],
	"dusk": [Color(0.17, 0.19, 0.34), Color(0.86, 0.52, 0.33), Color(0.5, 0.36, 0.3), Color(0.5, 0.44, 0.52), 0.55,
		Vector3(-9, -75, 0), Color(1.0, 0.62, 0.38), 0.85, Color(0.66, 0.47, 0.38), Color(0.95, 0.72, 0.58)],
	# (a zone's own sky, its "sky" key: THE HIVE's mined-out plain under a dusty sky, a warm sun ~30 degrees up for long
	# shadows, the haze warm tan, not milky)
	"dust": [Color(0.36, 0.47, 0.64), Color(0.76, 0.7, 0.62), Color(0.58, 0.5, 0.41), Color(0.62, 0.6, 0.58), 0.8,
		Vector3(-30, -58, 0), Color(1.0, 0.93, 0.82), 1.2, Color(0.69, 0.61, 0.52), Color(1.04, 0.97, 0.88)],
	# (THE DUSTBOWL's: a yellowed, washed-out sky, the sun high and hazy, the fog yellow-ochre)
	"dustbowl": [Color(0.52, 0.55, 0.56), Color(0.86, 0.76, 0.54), Color(0.66, 0.55, 0.36), Color(0.70, 0.64, 0.52), 0.85,
		Vector3(-38, -52, 0), Color(1.0, 0.9, 0.7), 1.15, Color(0.80, 0.69, 0.48), Color(1.06, 0.97, 0.82)],
}

const TIMES := ["dawn", "day", "dusk", "night"]
## The hours' skies (SKIES' columns). Dusk under a fair sky is SKIES' "dusk", as it always was; day is the weather's own.
const TIME_SKIES := {
	"dawn": [Color(0.3, 0.4, 0.62), Color(0.93, 0.74, 0.62), Color(0.6, 0.52, 0.5), Color(0.56, 0.59, 0.72), 0.6,
		Vector3(-11, 78, 0), Color(1.0, 0.8, 0.6), 0.85, Color(0.74, 0.68, 0.69), Color(0.92, 0.84, 0.82)],
	"grey_dawn": [Color(0.36, 0.4, 0.47), Color(0.6, 0.59, 0.62), Color(0.48, 0.48, 0.5), Color(0.55, 0.59, 0.68), 0.7,
		Vector3(-24, 78, 0), Color(1.0, 0.9, 0.82), 0.3, Color(0.54, 0.55, 0.6), Color(0.68, 0.7, 0.76)],
	"grey_dusk": [Color(0.22, 0.22, 0.28), Color(0.5, 0.42, 0.4), Color(0.36, 0.32, 0.32), Color(0.5, 0.46, 0.53), 0.58,
		Vector3(-22, -75, 0), Color(1.0, 0.74, 0.55), 0.32, Color(0.42, 0.37, 0.38), Color(0.66, 0.58, 0.56)],
	"night": [Color(0.03, 0.05, 0.115), Color(0.1, 0.13, 0.215), Color(0.06, 0.07, 0.11), Color(0.44, 0.54, 0.82), 0.34,
		Vector3(-36, -52, 0), Color(0.68, 0.8, 1.0), 0.3, Color(0.085, 0.11, 0.18), Color(0.45, 0.52, 0.68)],
	"grey_night": [Color(0.03, 0.037, 0.058), Color(0.08, 0.095, 0.135), Color(0.05, 0.057, 0.08), Color(0.44, 0.52, 0.73), 0.34,
		Vector3(-36, -52, 0), Color(0.72, 0.8, 1.0), 0.2, Color(0.07, 0.083, 0.12), Color(0.41, 0.46, 0.57)],
}
## How dark painted smoke and dust go, and the flashlight's share on the ground (painted with the sky's tint: made up for by night).
const TIME_DARK := {"dawn": 0.2, "grey_dawn": 0.35, "grey_dusk": 0.45, "night": 0.8, "grey_night": 0.86}
const TORCH := {"night": 2.0, "grey_night": 2.4}

## MEDIUM+ per sky: the clouds (cover low / mid / high, lit tops, dark bellies, how dark the thick
## parts go, the shadows on the ground), and the grade (saturation, contrast, brightness, and a
## per-channel curve: shadows, mids, highlights).
const FX := {
	"clear": {"cover": 0.4, "mid": 0.18, "high": 0.38, "lit": Color(0.97, 0.97, 0.98), "dark": Color(0.6, 0.64, 0.7), "belly": 0.35,
		"shade": 0.32, "sat": 1.04, "con": 1.03, "bri": 1.0,
		"lut": [Color(0.015, 0.02, 0.03), Color(0.5, 0.5, 0.49), Color(1.0, 0.99, 0.96)]},
	"overcast": {"cover": 0.86, "mid": 0.55, "high": 0.0, "lit": Color(0.62, 0.63, 0.66), "dark": Color(0.4, 0.42, 0.46), "belly": 0.75,
		"shade": 0.12, "sat": 0.8, "con": 1.05, "bri": 1.0,
		"lut": [Color(0.025, 0.035, 0.045), Color(0.48, 0.5, 0.53), Color(0.97, 0.99, 1.0)]},
	"storm": {"cover": 1.0, "mid": 0.8, "high": 0.0, "lit": Color(0.47, 0.49, 0.53), "dark": Color(0.27, 0.28, 0.31), "belly": 1.0,
		"shade": 0.16, "warp": 0.22, "sat": 0.66, "con": 1.12, "bri": 0.96,
		"lut": [Color(0.015, 0.025, 0.03), Color(0.46, 0.49, 0.5), Color(0.95, 0.98, 1.0)]},
	"dust": {"cover": 0.24, "mid": 0.12, "high": 0.3, "lit": Color(1.0, 0.96, 0.9), "dark": Color(0.62, 0.58, 0.56), "belly": 0.3,
		"shade": 0.3, "sat": 0.97, "con": 1.07, "bri": 1.0,
		"lut": [Color(0.025, 0.02, 0.02), Color(0.51, 0.5, 0.48), Color(1.0, 0.98, 0.94)]},
	"dustbowl": {"cover": 0.0, "mid": 0.0, "high": 0.25, "lit": Color(1.0, 0.93, 0.8), "dark": Color(0.7, 0.62, 0.5), "belly": 0.2,
		"shade": 0.26, "sat": 0.92, "con": 1.04, "bri": 1.0,
		"lut": [Color(0.03, 0.025, 0.015), Color(0.52, 0.5, 0.45), Color(1.0, 0.97, 0.88)]},
	"dusk": {"cover": 0.5, "mid": 0.3, "high": 0.5, "lit": Color(1.0, 0.66, 0.44), "dark": Color(0.33, 0.24, 0.3), "belly": 0.65,
		"shade": 0.28, "sat": 1.0, "con": 1.05, "bri": 1.0,
		"lut": [Color(0.035, 0.015, 0.045), Color(0.52, 0.49, 0.46), Color(1.0, 0.95, 0.86)]},
	"dawn": {"cover": 0.4, "mid": 0.3, "high": 0.5, "lit": Color(1.0, 0.8, 0.68), "dark": Color(0.45, 0.43, 0.54), "belly": 0.5,
		"shade": 0.24, "sat": 0.96, "con": 1.03, "bri": 1.0,
		"lut": [Color(0.025, 0.025, 0.045), Color(0.5, 0.5, 0.5), Color(1.0, 0.97, 0.92)]},
	"grey_dawn": {"cover": 0.88, "mid": 0.5, "high": 0.0, "lit": Color(0.55, 0.55, 0.59), "dark": Color(0.33, 0.35, 0.41), "belly": 0.8,
		"shade": 0.12, "sat": 0.8, "con": 1.05, "bri": 1.0,
		"lut": [Color(0.02, 0.03, 0.05), Color(0.48, 0.5, 0.54), Color(0.98, 0.99, 1.0)]},
	"grey_dusk": {"cover": 0.88, "mid": 0.5, "high": 0.0, "lit": Color(0.46, 0.38, 0.38), "dark": Color(0.22, 0.2, 0.25), "belly": 0.8,
		"shade": 0.12, "sat": 0.86, "con": 1.06, "bri": 1.0,
		"lut": [Color(0.025, 0.02, 0.04), Color(0.51, 0.49, 0.49), Color(1.0, 0.96, 0.9)]},
	"night": {"cover": 0.3, "mid": 0.16, "high": 0.2, "lit": Color(0.2, 0.24, 0.34), "dark": Color(0.06, 0.075, 0.12), "belly": 0.5,
		"shade": 0.22, "stars": 1.0, "sat": 0.9, "con": 1.0, "bri": 1.0,
		"lut": [Color(0.01, 0.015, 0.03), Color(0.49, 0.5, 0.52), Color(1.0, 1.0, 1.0)]},
	"grey_night": {"cover": 0.92, "mid": 0.5, "high": 0.0, "lit": Color(0.12, 0.14, 0.19), "dark": Color(0.045, 0.053, 0.08), "belly": 0.8,
		"shade": 0.1, "sat": 0.82, "con": 1.0, "bri": 1.0,
		"lut": [Color(0.01, 0.015, 0.025), Color(0.49, 0.5, 0.52), Color(1.0, 1.0, 1.0)]},
}

var rain := 0.0
var fog := 0.0
var preset := "clear"
var sky_name := "clear"
var time := ""  # TIME OF DAY: one of TIMES, "" the weather's own light
static var dark := 0.0  # 0 by day .. 1: painted smoke and dust this much darker (TIME_DARK)
var tier := 0  # SKY / WEATHER FX: 0 LOW, 1 MEDIUM, 2 HIGH
var wind := Vector2.ZERO  # m/s, world xz (the way it blows)
var screen_rain := 0.0  # 0..1 drops on the sensor screens (main.gd -> Cockpit.set_rain)
var ash := 0.0  # 0..1 the battlefield air here and now
var _spec := {}
var _rain_mi: MeshInstance3D
var _ash_mi: MeshInstance3D
var _env: Environment
var _sun: DirectionalLight3D
var _tv
var _floor := -9999.0
var _floor_target := 0.0
var _probe_t := 0.0
var _low := {}  # the environment as the LOW (original) look left it
var _sky_mat: ShaderMaterial
var _drift := Vector2.ZERO
var _cloud_img: Image
var _shade := 1.0  # the low deck's shadow where the camera is (smoothed)
## How much of the sun reaches the camera's place, 0-1, set by a site with a roof (SeawallSite's launch tubes): this per-frame
## write had put the sun back in the bores, so the machine there was lit by whatever the weather rolled (the Developer 2026-11-30, "white").
var sun_cover := 1.0
var _shade_t := 0.0
var _front: Array = []  # the zone's front line (world xz), for the ash
var _ash_t := 0.0
var _ash_target := 0.0
var _ash_force := 0.0
var _ash_clock := 0.0
var _ash_snap := true
# Lightning: a strike every so often (storm), a flash (a few pulses), its thunder after the sound's travel.
var _lightning := 0.0
var _rng := RandomNumberGenerator.new()
var _next_strike := 0.0
var _flash_t := -1.0
var _flash_k := 0.0
var _flash_dir := Vector3.UP
var _thunders: Array = []  # [seconds left, stream path, volume db]
var _rain_audio: AudioStreamPlayer
var _thunder_audio: Array = []


## What a mission (or --weather=) asks for, as {preset, sky, rain, fog, ...}. time_of_day: the mission's (anything but TIMES: none).
static func parse(spec, time_of_day = "") -> Dictionary:
	var out := {"preset": "clear"}
	if spec is String:
		var parts := (spec as String).split(",")
		out["preset"] = parts[0]
		for i in range(1, parts.size()):
			var kv := parts[i].split("=")
			if kv.size() == 2:
				if kv[0] == "time":
					out["time"] = kv[1]
				else:
					out[kv[0]] = float(kv[1])
	elif spec is Dictionary:
		out.merge(spec, true)
	var p: Dictionary = PRESETS.get(String(out["preset"]), {})
	for k in p:
		if not out.has(k):
			out[k] = p[k]
	if time_of_day is String and time_of_day in TIMES:
		out["time"] = time_of_day
	_at_time(out)
	return out


## The spec's hour ("time") on its sky: the weather's own by day (a DUSK preset's: the day it belongs to), "dusk" and "dawn"
## and "night" under a fair sky, their grey ones under cloud or rain.
static func _at_time(out: Dictionary) -> void:
	var t = out.get("time", "")
	if not (t is String and t in TIMES):
		out.erase("time")
		return
	var sky := str(out.get("sky", "clear"))
	var grey: bool = sky in ["overcast", "storm"] or float(out.get("rain", 0.0)) > 0.0
	if t == "day":
		if sky == "dusk":
			out["sky"] = "overcast" if grey else "clear"
	else:
		out["sky"] = ("grey_" if grey else "") + t


## Is it dark enough for a ship's deck lights?
func lamps() -> bool:
	return time in ["dusk", "night"] or (time == "" and preset in ["dusk", "night"])


## A plain unshaded material of smoke or dust: as dark as the hour, now or once the mission's light is up (the guns' are made
## before it). Called with its day colour on it; no hour set: that colour, untouched.
static var _dimmed: Array = []  # [WeakRef, its day colour]
static func dims(m: StandardMaterial3D) -> void:
	_dimmed.append([weakref(m), m.albedo_color])
	if dark > 0.0:
		_dim_all()


static func _dim_all() -> void:
	var k := pow(1.0 - dark, 0.45)  # (albedo is sRGB; the shaders' own 1 - wx_ground.z is linear)
	for e in _dimmed:
		var m = e[0].get_ref()
		if m != null:
			m.albedo_color = Color(e[1].r * k, e[1].g * k, e[1].b * k, e[1].a)


## The light a sky name stands for (SKIES' columns), or [].
static func _sky_look(n: String) -> Array:
	return SKIES[n] if SKIES.has(n) else TIME_SKIES.get(n, [])


## Set up the weather in the mission's world. `env`/`sun` are main.gd's; `tv` the terrain view.
func apply(spec: Dictionary, env: Environment, sun: DirectionalLight3D, tv, cams: Array) -> void:
	_spec = spec
	preset = String(spec.get("preset", "clear"))
	rain = clampf(float(spec.get("rain", 0.0)), 0.0, 1.0)
	fog = clampf(float(spec.get("fog", 0.0)), 0.0, 1.0)
	sky_name = String(spec.get("sky", "clear"))
	time = String(spec.get("time", ""))
	dark = float(TIME_DARK.get(sky_name, 0.0))
	if dark > 0.0:
		_dim_all()
	if sky_name == "clear" and Terrain.zone_data.get("sky") is String:
		sky_name = String(Terrain.zone_data["sky"])  # (a zone's own fair sky: THE HIVE's "dust")
	_env = env
	_sun = sun
	_tv = tv
	_cams = cams
	if _base.is_empty():
		var bs := env.sky.sky_material as ProceduralSkyMaterial
		_base = {"top": bs.sky_top_color, "hor": bs.sky_horizon_color, "gh": bs.ground_horizon_color, "gb": bs.ground_bottom_color,
			"amb": env.ambient_light_color, "amb_e": env.ambient_light_energy, "sun_rot": sun.rotation_degrees, "sun_col": sun.light_color,
			"sun_e": sun.light_energy, "fog_col": env.fog_light_color, "fog_d": env.fog_density, "fog_hd": env.fog_height_density}
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--wx-cycle="):
				var cv := a.substr(a.find("=") + 1)
				for b in OS.get_cmdline_user_args():
					if b.begins_with("--wx-shot="):
						_cycle_shot = b.substr(10)
				_cycle_step = maxf(float(cv.get_slice(":", 0)), 0.5)
				if cv.contains(":"):
					_cycle_list = Array(cv.get_slice(":", 1).split(","))
	var sky_col := Color(0.6, 0.64, 0.68)
	var s := _sky_look(sky_name)
	if not s.is_empty():
		var sm := env.sky.sky_material as ProceduralSkyMaterial
		sm.sky_top_color = s[0]
		sm.sky_horizon_color = s[1]
		sm.ground_horizon_color = s[2]
		sm.ground_bottom_color = (s[2] as Color).darkened(0.5)
		env.ambient_light_color = s[3]
		env.ambient_light_energy = s[4]
		sun.rotation_degrees = s[5]
		sun.light_color = s[6]
		sun.light_energy = s[7]
		env.fog_light_color = s[8]
		sky_col = s[1]
		if tv:
			tv.set_look(sun.global_transform.basis.z.normalized(), s[9], rain, sky_col)
	elif tv and rain > 0.0:
		tv.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), rain, sky_col)
	# (the BETA's wet sheen and back-lit flesh: swarm.gdshader fakes them from the sun)
	_sun_w = sun.light_energy * sun.light_color.get_luminance() * (1.0 - 0.6 * rain)
	_set_beta_sun()
	# Fog: thicker overall, and a bank lying in the low ground (height fog: its top follows the
	# local valley floor round the player, see follow()), the ridges standing out of it.
	if fog > 0.0:
		env.fog_density = lerpf(0.00007, 0.00026, fog)
		env.fog_height_density = 0.02 * fog
	_fog_hd = env.fog_height_density  # (BETA CLARITY thins it: _clarity)
	if rain > 0.0:
		env.fog_density = maxf(env.fog_density, lerpf(0.00009, 0.0002, rain))
		_make_rain()
		for c in cams:
			(c as Camera3D).cull_mask |= RAIN_LAYER
	elif not cams.is_empty():
		for c in cams:
			(c as Camera3D).cull_mask |= RAIN_LAYER  # (the ash shares the rain's layer)
	# The wind: per preset unless the spec says; its direction from the zone (the same everywhere).
	var wdir := float(spec.get("wind_dir", float(hash(Terrain.zone + preset) % 360)))
	var wsp := float(spec.get("wind", WIND.get(preset, 4.0)))
	wind = Vector2(sin(deg_to_rad(wdir)), cos(deg_to_rad(wdir))) * wsp  # (0 deg: from the north, toward +z)
	_lightning = float(spec.get("lightning", 0.0))
	# Burned zones can carry ash away from a front. An explicit mission value wins.
	var ambient_ash := float(Terrain.zone_data.get("ambient_ash", 0.0)) * (1.0 - 0.78 * rain)
	_ash_force = clampf(float(spec.get("ash", ambient_ash)), 0.0, 1.0)
	_ash_snap = true
	_ash_t = 0.0
	_rng.seed = hash([preset, Terrain.zone, rain, fog])
	_next_strike = 4.0 + _rng.randf() * 6.0
	_front_line()
	_low = {"sky": env.sky.sky_material, "tonemap": env.tonemap_mode, "exposure": env.tonemap_exposure, "white": env.tonemap_white,
		"glow": env.glow_enabled, "adj": env.adjustment_enabled, "fog_col": env.fog_light_color, "sun": sun.light_energy,
		"radiance": env.sky.radiance_size, "process": env.sky.process_mode}
	_wind_global()
	_make_audio()
	set_tier(_cycle_tier if _cycle_tier >= 0 else int(Game.gfx("skyfx")))
	if not Game.quality_changed.is_connected(_on_quality):
		Game.quality_changed.connect(_on_quality)
	LogBatch.out("WEATHER %s sky=%s rain=%.2f fog=%.2f wind=%.1f m/s skyfx=%d" % [preset, sky_name, rain, fog, wsp, tier])


func _exit_tree() -> void:
	if Game.quality_changed.is_connected(_on_quality):
		Game.quality_changed.disconnect(_on_quality)
	# (the globals outlive the mission: back to nothing for the lounge, the menu, the next mission)
	for g in [&"cloud_shade", &"wx_ground"]:
		RenderingServer.global_shader_parameter_set(g, Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"wx_flash", Vector4(0, 1, 0, 0))
	dark = 0.0
	_dimmed.clear()
	Clarity.reset()


## The wind's shader global (wx_wind; shaders/wind_gust.gdshaderinc): x, z the wind (m/s), its speed, and
## THE GUSTS' strength (the Developer 2026-11-14: gusts rolling visibly across the grass and trees, GPU only):
## nothing in still air (FOG), a little in a breeze, full in a storm; off at SKY / WEATHER FX LOW (the old
## sway only). Set here only (on the weather's start and a quality change): no per-frame work.
func _wind_global() -> void:
	var wsp := wind.length()
	var gust := clampf((wsp - 1.5) / 12.5, 0.0, 1.0) if tier > 0 and not "--no-gusts" in OS.get_cmdline_user_args() else 0.0  # (--no-gusts: the before shots)
	RenderingServer.global_shader_parameter_set(&"wx_wind", Vector4(wind.x, wind.y, wsp, gust))


func _on_quality() -> void:
	if _cycle_tier < 0:
		set_tier(int(Game.gfx("skyfx")))


## Tests (--wx-cycle=SECONDS): every preset at every tier in turn, SECONDS each, from the start
## (the comparison sheets: LOW against MEDIUM against HIGH). Prints "WXCYCLE <s> <preset> <tier>".
var _cycle_list: Array = ["clear", "overcast", "rain", "storm", "dusk", "fog"]  # (--wx-cycle=SECONDS:storm,rain: only those)
var _cycle_step := 0.0
var _cycle_t := 0.0
var _cycle_i := -1
var _cycle_tier := -1
var _cycle_clock := 0.0
var _cycle_ms: Array = []
var _cycle_shot := ""  # --wx-shot=DIR (with --wx-cycle): a PNG of the world view per state
var _base := {}  # main.gd's environment before any weather
var _cams: Array = []


func _cycle(dt: float) -> void:
	_cycle_clock += dt
	_cycle_t -= dt
	if _cycle_i >= 0 and _cycle_t < _cycle_step * 0.6:  # (the state's GPU and frame time, once it has settled: day against night in one run)
		_cycle_ms.append(Vector2(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), dt * 1000.0))
	if _cycle_shot != "" and _cycle_i >= 0 and DisplayServer.get_name() != "headless" and _cycle_t < _cycle_step * 0.3 and _cycle_t + dt >= _cycle_step * 0.3:
		# --wx-shot=DIR: the world view (no HUD, no cockpit) late in each state.
		var img := get_viewport().get_texture().get_image()
		if img:
			DirAccess.make_dir_recursive_absolute(_cycle_shot)
			img.save_png("%s/wx_%02d_%s_%d.png" % [_cycle_shot, _cycle_i, String(_cycle_list[_cycle_i / 3]).replace("=", "").replace("+", "_"), _cycle_tier])
	if _cycle_t > 0.0:
		return
	_cycle_t = _cycle_step
	if not _cycle_ms.is_empty():
		var gpu: Array = _cycle_ms.map(func(v): return v.x)
		var ft: Array = _cycle_ms.map(func(v): return v.y)
		gpu.sort()
		ft.sort()
		LogBatch.out("WXCYCLE MS %s %d gpu %.3f, least fifth %.3f; frame %.3f (medians of %d frames)" % [_cycle_list[_cycle_i / 3], _cycle_tier, gpu[gpu.size() / 2], gpu[gpu.size() / 5], ft[ft.size() / 2], gpu.size()])
		_cycle_ms.clear()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_cycle_i += 1
	if _cycle_i >= _cycle_list.size() * 3:
		_cycle_step = 0.0
		return
	var pr: String = _cycle_list[_cycle_i / 3]
	_cycle_tier = _cycle_i % 3
	_reset_base()
	var sp := Weather.parse(pr.replace("+", ","))  # (an entry can carry keys: dusk+ash=0.8)
	if sp["preset"] == "storm":
		sp["lightning"] = 4.0  # (strikes often enough to be caught)
	apply(sp, _env, _sun, _tv, _cams)
	LogBatch.out("WXCYCLE %.2f %s %d" % [_cycle_clock, pr, _cycle_tier])


## Back to main.gd's environment as it was before any weather (tests: --wx-cycle).
func _reset_base() -> void:
	set_tier(0)
	var sm := _env.sky.sky_material as ProceduralSkyMaterial
	sm.sky_top_color = _base["top"]
	sm.sky_horizon_color = _base["hor"]
	sm.ground_horizon_color = _base["gh"]
	sm.ground_bottom_color = _base["gb"]
	_env.ambient_light_color = _base["amb"]
	_env.ambient_light_energy = _base["amb_e"]
	_sun.rotation_degrees = _base["sun_rot"]
	_sun.light_color = _base["sun_col"]
	_sun.light_energy = _base["sun_e"]
	_env.fog_light_color = _base["fog_col"]
	_env.fog_density = _base["fog_d"]
	_env.fog_height_density = _base["fog_hd"]
	if _tv:
		_tv.set_look(Vector3(0.4, 0.75, 0.3), Color(1, 1, 1), 0.0, Color(0.6, 0.64, 0.68))
	for n in [_rain_mi, _ash_mi, _rain_audio]:
		if n:
			n.queue_free()
	_rain_mi = null
	_ash_mi = null
	_rain_audio = null
	_sky_mat = null
	ash = 0.0
	_drift = Vector2.ZERO


## SKY / WEATHER FX: build or tear down everything past LOW (live).
## The sun's own colour for this sky (before SKY STYLE's warmth).
func _sun_col0() -> Color:
	if not _sky_look(sky_name).is_empty():
		return _sky_look(sky_name)[6]
	return _base.get("sun_col", Color(1, 1, 1))


func set_tier(t: int) -> void:
	if _env == null:
		return
	tier = clampi(t, 0, 2)
	_wind_global()
	var env := _env
	var fx: Dictionary = FX.get(sky_name, FX["clear"])
	if tier == 0:
		env.sky.sky_material = _low["sky"]
		Sea.sky_from(null)  # (SEA SKY: the sea's own old sky gradient)
		env.sky.radiance_size = _low["radiance"]
		env.sky.process_mode = _low["process"]
		env.tonemap_mode = _low["tonemap"]
		env.tonemap_exposure = _low["exposure"]
		env.tonemap_white = _low["white"]
		env.glow_enabled = _low["glow"]
		env.adjustment_enabled = _low["adj"]
		env.fog_light_color = _low["fog_col"]
		_sun.light_energy = _low["sun"] * MissionStyle.sun_k()
		RenderingServer.global_shader_parameter_set(&"cloud_shade", Vector4.ZERO)
		RenderingServer.global_shader_parameter_set(&"wx_ground", Vector4(0.0, 0.0, dark, 0.0))
		RenderingServer.global_shader_parameter_set(&"wx_flash", Vector4(0, 1, 0, 0))
		screen_rain = 0.0
		if _rain_mi:
			(_rain_mi.material_override as ShaderMaterial).set_shader_parameter("wind", Vector2(1.5, 0.8))
		if _ash_mi:
			_ash_mi.visible = false
		MissionStyle.grade(env, 0)
		SkyStyle.light(env, _sun, _sun_col0(), sky_name, false)
		_cs = Vector4.ZERO
		_clarity()
		_shafts()
		return
	# The sky.
	if _sky_mat == null:
		_sky_mat = ShaderMaterial.new()
	var sky_sh: Shader = load("res://shaders/sky_vol.gdshader" if vol_on() else "res://shaders/sky.gdshader")  # (SKY QUALITY)
	if _sky_mat.shader != sky_sh:
		_sky_mat.shader = sky_sh
		_sky_mat.set_shader_parameter("clouds", load("res://assets/sky/clouds.png"))
	var low_sky := _low["sky"] as ProceduralSkyMaterial
	var m := _sky_mat
	m.set_shader_parameter("top_col", low_sky.sky_top_color)
	m.set_shader_parameter("horizon_col", _low["fog_col"])
	m.set_shader_parameter("ground_col", low_sky.ground_bottom_color)
	m.set_shader_parameter("cover", fx["cover"])
	m.set_shader_parameter("cover_mid", fx["mid"])
	m.set_shader_parameter("cover_high", fx["high"])
	m.set_shader_parameter("cloud_lit", fx["lit"])
	m.set_shader_parameter("cloud_dark", fx["dark"])
	m.set_shader_parameter("belly", fx["belly"])
	m.set_shader_parameter("layers", 3 if tier >= 2 else 2)
	m.set_shader_parameter("warp", float(fx.get("warp", 0.0)) + 0.12 if tier >= 2 else 0.0)
	m.set_shader_parameter("haze", lerpf(0.1, 0.28, fog))
	m.set_shader_parameter("sun_disc", 0.0 if sky_name == "storm" else 5.0)
	m.set_shader_parameter("stars", float(fx.get("stars", 0.0)))
	m.set_shader_parameter("smoke_col", Color(0.24, 0.22, 0.21).darkened(dark))
	m.set_shader_parameter("smoke", _smoke_columns())
	m.set_shader_parameter("smoke_lean", Vector2(wind.x, 0.0) * 0.002)
	SkyStyle.sky(m, low_sky.sky_top_color, float(fx["cover"]), fx["lit"], sky_name)  # (SKY STYLE PAINTERLY: the cumulus, the deeper blue)
	_vol_sky(m, fx)
	Sea.sky_from(m)  # (SEA SKY: the sea mirrors this sky)
	env.sky.sky_material = m
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	# The grade: a filmic curve, the sky's mood, a per-channel tint curve. (The HUD and the cockpit
	# have their own viewport and environment: none of this touches them.)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 2.5
	env.tonemap_exposure = 0.86
	env.adjustment_enabled = true
	env.adjustment_saturation = fx["sat"]
	env.adjustment_contrast = fx["con"]
	env.adjustment_brightness = fx["bri"]
	var g := Gradient.new()
	var lut: Array = fx["lut"]
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([lut[0], lut[1], lut[2]])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 128
	env.adjustment_color_correction = gt
	# Glow: only what's past the threshold (HDR: lasers, blasts, plumes, tracers, the sun, embers).
	env.glow_enabled = true
	env.glow_normalized = false
	for i in 7:
		env.set_glow_level(i, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 0.8)
	if tier >= 2:
		env.set_glow_level(3, 0.5)
	env.glow_intensity = 0.6
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# The ground: cloud shadows, and in the rain the sheen and puddles.
	var cov := float(fx["cover"])
	_cs = Vector4(1.0 - cov, 1.0 - cov + 0.3, float(fx["shade"]), 1.0 / 9000.0)
	if Clarity.on() and cov >= 0.7:
		# (BETA CLARITY: under a grey deck the shadow covered nearly all the land evenly; broken up into big drifting
		# patches instead, about half the ground under one, a little deeper)
		_cs = CLARITY_CLOUDS
	RenderingServer.global_shader_parameter_set(&"cloud_shade", _cs)
	RenderingServer.global_shader_parameter_set(&"wx_ground", Vector4(rain, rain * 0.8, dark, 0.0))
	screen_rain = rain
	if _rain_mi:
		(_rain_mi.material_override as ShaderMaterial).set_shader_parameter("wind", wind)
	if _cloud_img == null:
		_cloud_img = (load("res://assets/sky/clouds.png") as Texture2D).get_image()
		if _cloud_img.is_compressed():
			_cloud_img.decompress()
	if _ash_mi == null:
		_make_ash()
	_ash_mi.visible = ash > 0.01
	(_ash_mi.material_override as ShaderMaterial).set_shader_parameter("amount", ash * (1.0 if tier >= 2 else 0.85))
	_shade_t = 0.0
	MissionStyle.grade(env, tier)  # (PAINTED: its warmer grade on top of this one)
	SkyStyle.light(env, _sun, _sun_col0(), sky_name)  # (SKY STYLE PAINTERLY: the reference's warm sun, cool shade)
	_clarity()
	_shafts()
	if Clarity.agx():
		_agx_trial(env)


## SKY QUALITY (Game.GFX "sky"; the Developer 2026-11-14: "can we upgrade our sky/cloud box significantly, we have GPU budget
## but CPU is tight"): HIGH draws the sky with shaders/sky_vol.gdshader, the low deck as volumetric cumulus (half
## resolution, GPU only; docs/shots/sky_upgrade). STANDARD (POTATO / LOW never reach the sky shader: SKY / WEATHER FX LOW):
## shaders/sky.gdshader exactly as before. --gfx=sky:off|on for an A/B; --sky-ab=SLICE[@WARM] times both in one run.
static func vol_on() -> bool:
	return String(Game.gfx_sel.get("sky", "off")) == "on"


## The volumetric cumulus for this sky (after SkyStyle.sky, whose fair-weather deck thins for its painted cards: the
## cumulus take the cards' place, so the cards go). Fair: the weather's own cover (the ground's cloud shadows use the
## same threshold and noise: each cloud over its shadow), high cirrus; grey skies: one low, heavy, lumpy deck.
func _vol_sky(m: ShaderMaterial, fx: Dictionary) -> void:
	if not vol_on():
		return
	var cov := float(m.get_shader_parameter("cover"))
	var gloom := clampf((cov - 0.7) / 0.25, 0.0, 1.0)
	var dusk := sky_name.begins_with("dusk") or sky_name == "dawn"
	var fair := float(fx["cover"]) * (0.8 if dusk else 1.0)
	m.set_shader_parameter("vol_cover", lerpf(fair, lerpf(0.7, 0.86, clampf((cov - 0.95) / 0.05, 0.0, 1.0)) if cov < 1.0 else 0.9, gloom))  # (a deck with thin places and a few breaks, not a flat ceiling)
	m.set_shader_parameter("vol_gloom", gloom)
	m.set_shader_parameter("vol_base", lerpf(1500.0, 1100.0, gloom))
	m.set_shader_parameter("vol_depth", lerpf(1400.0, 1300.0, gloom))
	m.set_shader_parameter("vol_far", 0.00005 * (1.0 + 2.0 * fog + rain))
	if m.get_shader_parameter("billows") == null:
		m.set_shader_parameter("billows", load("res://assets/sky/billows3d.png"))
	m.set_shader_parameter("vol_billow", 0.0 if dusk else 1.0 - gloom)  # (the Developer 2026-11-14 on the fair cumulus: "maybe more billowy")
	m.set_shader_parameter("vol_cirrus", 0.0 if dusk else float(fx["high"]) * 0.7 * (1.0 - gloom))
	SkyStyle.cloud_amount = 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sky-tune="):  # tests: --sky-tune=vol_cover:0.5,vol_sigma:0.01 (any of the sky's float uniforms)
			for kv in a.get_slice("=", 1).split(","):
				m.set_shader_parameter(kv.get_slice(":", 0), float(kv.get_slice(":", 1)))
	if _sky_ab == null and "--sky-ab=" in " ".join(OS.get_cmdline_user_args()):
		_sky_ab = SkyAb.new()
		_sky_ab.w = self
		add_child(_sky_ab)


## tests: --sky-ab=SLICE[@WARM] flips SKY QUALITY STANDARD / HIGH every SLICE s (after WARM s, default 4) and prints
## SKYAB lines at the end: per setting the world view's GPU ms, its render CPU ms, the frame's script process ms, the frame's ms.
var _sky_ab: SkyAb


class SkyAb extends Node:
	var w: Weather
	var _slice := 3.0
	var _warm := 4.0
	var _t := 0.0
	var _cur := ""
	var _acc := {"off": [0.0, 0.0, 0, 0.0, 0.0], "on": [0.0, 0.0, 0, 0.0, 0.0]}
	var _skip := 0
	var _last := 0

	func _ready() -> void:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--sky-ab="):
				var v := a.get_slice("=", 1)
				_slice = float(v.get_slice("@", 0))
				if "@" in v:
					_warm = float(v.get_slice("@", 1))
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		_last = Time.get_ticks_usec()

	func _process(dt: float) -> void:
		var now := Time.get_ticks_usec()
		var fms := (now - _last) / 1000.0
		_last = now
		_t += dt
		if _t < _warm:
			return
		var want := "on" if int((_t - _warm) / _slice) % 2 == 0 else "off"
		if want != _cur:
			_cur = want
			Game.gfx_sel["sky"] = want
			w.set_tier(w.tier)
			_skip = 8
			return
		if _skip > 0:
			_skip -= 1
			return
		var a: Array = _acc[_cur]
		a[0] += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		a[1] += fms
		a[2] += 1
		a[3] += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
		a[4] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0

	func _exit_tree() -> void:
		for k in ["off", "on"]:
			var a: Array = _acc[k]
			if a[2] > 0:
				LogBatch.out("SKYAB %s: %d frames  world GPU %.3f ms  render CPU %.3f ms  process %.3f ms  frame %.2f ms" % ["HIGH" if k == "on" else "STANDARD", a[2], a[0] / a[2], a[3] / a[2], a[4] / a[2], a[1] / a[2]])


## LIGHT SHAFTS (scripts/light_shafts.gd, Game.GFX "shafts"): faint beams through breaks in a grey deck, overcast /
## storm skies only (fainter in the rain and the storm); the spec's "shafts" a strength (0: none), "shafts_at" placed ones.
var shafts: LightShafts


func _shafts() -> void:
	var k := float(_spec.get("shafts", 1.0)) * (0.7 if sky_name == "storm" else 1.0) * (1.0 - 0.5 * rain)
	if not LightShafts.on() or not sky_name in ["overcast", "storm"] or k <= 0.0 or _sun == null:
		if shafts:
			shafts.visible = false
		return
	if shafts == null:
		shafts = LightShafts.new()
		shafts.setup(self, _spec)
		add_child(shafts)
	shafts.visible = true
	shafts.refresh(k)


## BETA CLARITY (scripts/clarity.gd): under a grey sky the sun's direction ~32 degrees up and from the side (behind the cloud: its
## light stays the sky's weak one) so the bodies get a lit and a shaded side; the terrain's own light keeps the
## sky's direction (the ground's brightness is as it was). The height fog's veil over the near ground halved;
## the distance fog (the far haze on the wall and the mountains) as it was. OFF: the sky's own sun and fog.
const CLARITY_SUN := Vector2(32.0, -75.0)  # (degrees up; its yaw: from the west-south-west, across the map's north-south lines of sight)
const CLARITY_CLOUDS := Vector4(0.4, 0.74, 0.2, 1.0 / 6000.0)  # (cloud_shade: cover lo / hi, strength, 1 / tile m)
var _fog_hd := -1.0
var _sun_w := 0.0
var _cs := Vector4.ZERO  # (cloud_shade as last set: cloud_shade_at reads it)


func _clarity() -> void:
	var on := Clarity.on()
	if SKIES.has(sky_name) and sky_name in ["overcast", "storm"] and _sun != null:
		var r: Vector3 = (SKIES[sky_name] as Array)[5]
		_sun.rotation_degrees = Vector3(-CLARITY_SUN.x, CLARITY_SUN.y, r.z) if on else r
		_set_beta_sun()
	if _fog_hd >= 0.0:
		_env.fog_height_density = _fog_hd * (0.5 if on else 1.0)


func _set_beta_sun() -> void:
	var sd := _sun.global_transform.basis.z.normalized() if _sun.is_inside_tree() else Basis.from_euler(_sun.rotation).z
	RenderingServer.global_shader_parameter_set("beta_sun", Vector4(sd.x, sd.y, sd.z, _sun_w))


## TONEMAP (TRIAL) AGX: AgX in place of the filmic curve, the shadows a touch cooler and the highlights (the sand) a
## touch warmer on the grade's own curve. MEDIUM / HIGH only.
func _agx_trial(env: Environment) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	var gt := env.adjustment_color_correction as GradientTexture1D
	if gt == null or gt.gradient == null:
		return
	var g := gt.gradient.duplicate() as Gradient
	var n := g.get_point_count()
	g.set_color(0, g.get_color(0) + Color(-0.006, 0.0, 0.018))
	g.set_color(n - 1, g.get_color(n - 1) * Color(1.03, 1.0, 0.94))
	var t2 := GradientTexture1D.new()
	t2.gradient = g
	t2.width = gt.width
	env.adjustment_color_correction = t2


## Each frame: the fog bank (any tier), and past LOW the cloud drift, the cloud shadow on the sun,
## the ash, the lightning. `pos` the viewer (world), dt the frame.
func follow(pos: Vector3, dt: float) -> void:
	if _env == null:
		return
	if _cycle_step > 0.0:
		_cycle(dt)
	if fog > 0.0:
		_probe_t -= dt
		if _probe_t <= 0.0:
			_probe_t = 0.5
			var low := Terrain.height(pos.x, pos.z)
			for o in [Vector2(700, 0), Vector2(-700, 0), Vector2(0, 700), Vector2(0, -700)]:
				low = minf(low, Terrain.height(pos.x + o.x, pos.z + o.y))
			if DriftCavern.inside(pos):
				low = DriftCavern.floor_at(pos.x, pos.z, pos.y)  # (under the drift's cavern hill: its floor, not the hill's top)
			_floor_target = low
		_floor = _floor_target if _floor < -1000.0 else lerpf(_floor, _floor_target, minf(dt * 0.4, 1.0))
		_env.fog_height = _floor + 12.0 + 48.0 * fog
	_lightning_tick(dt)
	_shelter(pos)
	if shafts and shafts.visible:
		shafts.follow(pos, dt)
	if tier == 0:
		return
	# The clouds drift on the wind aloft (faster than at the ground).
	_drift += wind * 1.6 * dt
	RenderingServer.global_shader_parameter_set(&"cloud_drift", Vector4(_drift.x, _drift.y, pos.x, pos.z))
	# The sun on the machines here dims under a cloud's shadow (the terrain does its own, per pixel).
	_shade_t -= dt
	if _shade_t <= 0.0:
		_shade_t = 0.2
		_shade_target = cloud_shade_at(pos)
	_shade = lerpf(_shade, _shade_target, minf(dt * 1.5, 1.0))
	_sun.light_energy = (float(_low["sun"]) * MissionStyle.sun_k() * _shade + _flash_k * 1.6) * sun_cover
	# Battlefield air: thicker toward the front.
	_ash_t -= dt
	if _ash_t <= 0.0:
		_ash_t = 0.5
		_ash_target = maxf(_ash_force, _front_k(pos))
		if _ash_snap:  # (the first look: the air is already as it is, no fade-in at the start)
			_ash_snap = false
			ash = _ash_target
			if _cycle_step > 0.0:
				LogBatch.out("WX ash %.2f (front: %d points)" % [ash, _front.size()])
	ash = move_toward(ash, _ash_target, dt * 0.15)
	if _ash_mi:
		_ash_mi.visible = ash > 0.01 and not sheltered
		if _ash_mi.visible:
			_ash_clock += dt
			var am := _ash_mi.material_override as ShaderMaterial
			am.set_shader_parameter("amount", ash * (1.0 if tier >= 2 else 0.85))
			am.set_shader_parameter("drift_t", _ash_clock)
		# The smoke haze: the fog tinted toward smoke near the front.
		_env.fog_light_color = (_low["fog_col"] as Color).lerp(Color(0.5, 0.46, 0.41).darkened(dark), 0.3 * ash)
		if EnvFx.vfog:  # (VOLUMETRIC HAZE: thicker battlefield air near the front; scripts/env_fx.gd)
			_env.volumetric_fog_density = EnvFx.density(ash)

var _shade_target := 1.0


## The low cloud deck's shadow at a world point (1 lit .. lower in shadow): the same sum as
## shaders/weather.gdshaderinc wx_cloud_shade, on the CPU (nearest texel; smoothed by the caller).
func cloud_shade_at(pos: Vector3) -> float:
	if _cloud_img == null or tier == 0:
		return 1.0
	var sd := _sun.global_transform.basis.z.normalized()
	if _cs.z <= 0.0:
		return 1.0
	var p := (Vector2(pos.x, pos.z) + Vector2(sd.x, sd.z) / maxf(sd.y, 0.2) * 1600.0 + _drift) * _cs.w
	var w := _cloud_img.get_width()
	var c := _cloud_img.get_pixel(posmod(int(floor(p.x * w)), w), posmod(int(floor(p.y * w)), w))
	var n := c.r * 0.62 + c.b * 0.38
	return 1.0 - _cs.z * smoothstep(_cs.x, _cs.y, n)  # (as set_tier set the global: the sky's, or BETA CLARITY's)


## Under cover (THE SEAWALL's launch tubes, the Developer 2026-11-09, "its raining IN the tube"): no rain streaks, no drops on the
## sensor screens, no drumming on the hull while the viewer is inside a bore. Outside, the rain is exactly as it was.
## The same under the flight's carrier (CarrierShip.under_cover: its hangar, unless you're in a shaft open to the sky).
static var cover_ship: CarrierShip = null
var sheltered := false
func _shelter(pos: Vector3) -> void:
	if rain <= 0.0 and ash <= 0.01 and not sheltered:
		return
	var inside := SeawallSite.tunnel_at(pos.x, pos.z, pos.y) > -INF or DriftCavern.inside(pos) or (is_instance_valid(cover_ship) and cover_ship.under_cover(pos))
	if inside == sheltered:
		return
	sheltered = inside
	if _ash_mi:
		_ash_mi.visible = ash > 0.01 and not inside  # (no ash falling under the drift's cavern hill either)
	if rain <= 0.0:
		return
	if _rain_mi:
		_rain_mi.visible = not inside
	screen_rain = 0.0 if (inside or tier == 0) else rain
	if _rain_audio:
		_rain_audio.volume_db = -80.0 if inside else linear_to_db(0.12 + 0.5 * rain)


## Each frame while it rains: the streaks stretch along the rain's velocity relative to the
## viewer (straight down standing still, raking past in NOE flight).
func set_view_velocity(v: Vector3) -> void:
	if _rain_mi:
		var fall := 26.0 + 8.0 * rain
		var wv := wind if tier > 0 else Vector2(1.5, 0.8)
		(_rain_mi.material_override as ShaderMaterial).set_shader_parameter("rel_vel", Vector3(wv.x, -fall, wv.y) - v)


## War smoke on the horizon: up to 4 columns, mostly toward the enemy (the zone's front faces it),
## the same on every machine (seeded by the zone and preset).
## The zone's sortie roles (its front), or {} where there are none: the original "corridor" test
## battlefield has no role points (SortieGen.roles would push_error there).
func _zone_roles() -> Dictionary:
	if Terrain.zone == "" or Terrain.zone == Terrain.DEFAULT_ZONE:
		return {}
	return SortieGen.roles(Terrain.zone)


func _smoke_columns() -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Terrain.zone + "smoke" + preset)
	var n := clampi(int(_spec.get("smoke", 3)), 0, 4)
	var face := 0.0
	var roles: Dictionary = _zone_roles()
	var fd = roles.get("front", {}).get("front_dir", null)
	if fd is Array and fd.size() == 2:
		face = atan2(float(fd[0]), -float(fd[1]))
	else:
		face = r.randf() * TAU
	var out: Array = []
	for i in 4:
		if i >= n:
			out.append(Vector4.ZERO)
			continue
		var az := face + r.randf_range(-1.1, 1.1)
		var dark := r.randf_range(0.75, 1.0) * (1.0 - 0.6 * fog)
		out.append(Vector4(az, r.randf_range(0.012, 0.024), r.randf_range(0.12, 0.26), dark))
	return out


func _front_line() -> void:
	_front = []
	var fr: Dictionary = _zone_roles().get("front", {})
	for p in fr.get("line", []):
		_front.append(Vector2(float(p[0]), float(p[1])))
	if _front.is_empty() and fr.has("c"):
		_front.append(Vector2(float(fr["c"][0]), float(fr["c"][1])))


## 0..1 how near the front line the viewer is (full within ~700 m, none past ~3 km).
func _front_k(pos: Vector3) -> float:
	# THE FRONT's band (scripts/front_band.gd, the ground's and its items'): most in no man's land,
	# none back in the green country
	FrontBand.ensure()
	if FrontBand.has:
		return 0.9 * FrontBand.war(Vector2(pos.x, pos.z))
	if _front.is_empty():
		return 0.0
	var q := Vector2(pos.x, pos.z)
	var best := INF
	if _front.size() == 1:
		best = q.distance_to(_front[0])
	for i in _front.size() - 1:
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, _front[i], _front[i + 1])))
	return 1.0 - smoothstep(700.0, 3000.0, best)


## Rain drumming on the hull (scaled with the rain) and the thunder players.
func _make_audio() -> void:
	if rain > 0.0 and ResourceLoader.exists("res://audio/sfx/rain_hull_loop.ogg"):
		var st: AudioStream = load("res://audio/sfx/rain_hull_loop.ogg")
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_rain_audio = AudioStreamPlayer.new()
		_rain_audio.stream = st
		_rain_audio.bus = "Engine" if AudioServer.get_bus_index("Engine") != -1 else Game.sfx_bus()  # (the hull's own sounds: dip under a blast)
		_rain_audio.volume_db = linear_to_db(0.12 + 0.5 * rain)
		add_child(_rain_audio)
		_rain_audio.play()


## Storms: every so often a strike somewhere round the viewer, its flash at once (MEDIUM+: the sky,
## the ground and the sun pulse; no new lights) and its thunder after the sound has come the distance.
func _lightning_tick(dt: float) -> void:
	for i in range(_thunders.size() - 1, -1, -1):
		_thunders[i][0] -= dt
		if _thunders[i][0] <= 0.0:
			_thunder(_thunders[i][1], _thunders[i][2])
			_thunders.remove_at(i)
	if _flash_t >= 0.0:
		_flash_t += dt
		# Two or three quick pulses, then gone.
		var k := 0.0
		for pk in [[0.0, 1.0], [0.11, 0.55], [0.24, 0.8]]:
			k = maxf(k, float(pk[1]) * exp(-maxf(_flash_t - float(pk[0]), 0.0) * 22.0) * float(_flash_t >= float(pk[0])))
		_flash_k = k * _flash_amp
		if _flash_t > 0.6:
			_flash_t = -1.0
			_flash_k = 0.0
		if tier > 0:
			RenderingServer.global_shader_parameter_set(&"wx_flash", Vector4(_flash_dir.x, _flash_dir.y, _flash_dir.z, _flash_k))
	if _lightning <= 0.0:
		return
	_next_strike -= dt
	if _next_strike > 0.0:
		return
	_next_strike = _rng.randf_range(5.0, 18.0) / _lightning
	var dist := _rng.randf_range(1200.0, 9000.0)
	var az := _rng.randf() * TAU
	_flash_dir = Vector3(sin(az), 0.35, -cos(az)).normalized()
	_flash_amp = clampf(1.4 - dist / 8000.0, 0.25, 1.2)
	_flash_t = 0.0
	var near := dist < 3000.0
	var path := "res://audio/sfx/thunder_near_1.ogg" if near else ("res://audio/sfx/thunder_far_%d.ogg" % (1 + _rng.randi() % 2))
	_thunders.append([dist / 343.0, path, linear_to_db(clampf(1.3 - dist / 9000.0, 0.25, 1.0))])

var _flash_amp := 1.0


func _thunder(path: String, db: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var pl := AudioStreamPlayer.new()
	pl.stream = load(path)
	pl.bus = "World" if AudioServer.get_bus_index("World") != -1 else Game.sfx_bus()
	pl.volume_db = db - 2.0
	pl.pitch_scale = _rng.randf_range(0.9, 1.08)
	add_child(pl)
	pl.play()
	pl.finished.connect(pl.queue_free)


func _make_rain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var n := int(STREAKS * (0.35 + 0.65 * rain))
	for i in n:
		var c := Vector3(rng.randf() * BOX.x, rng.randf() * BOX.y, rng.randf() * BOX.z)
		var b := verts.size()
		for corner in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(c)
			uvs.append(corner)
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/rain.gdshader")
	mat.set_shader_parameter("box", BOX)
	mat.set_shader_parameter("alpha", 0.16 + 0.22 * rain)
	mat.set_shader_parameter("fall", 26.0 + 8.0 * rain)
	_rain_mi = _wrapped_mesh(verts, uvs, idx, mat)


## Ash and embers (MEDIUM+, near the front): the rain's trick, one draw, shown only while there's any.
func _make_ash() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in 1000:  # (fine flakes: fewer than the old blobs' 1,400)
		var c := Vector3(rng.randf() * ASH_BOX.x, rng.randf() * ASH_BOX.y, rng.randf() * ASH_BOX.z)
		var b := verts.size()
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(c)
			uvs.append(corner)
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ash.gdshader")
	if float(Terrain.zone_data.get("ambient_ash", 0.0)) > 0.0:
		mat.set_shader_parameter("ash_col", Color(0.9, 0.87, 0.82))
		mat.set_shader_parameter("ember_col", Vector3(3.0, 0.8, 0.12))
	mat.set_shader_parameter("box", ASH_BOX)
	mat.set_shader_parameter("drift", Vector3(wind.x * 0.8, -0.5, wind.y * 0.8))
	_ash_mi = _wrapped_mesh(verts, uvs, idx, mat)


func _wrapped_mesh(verts: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array, mat: ShaderMaterial) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = RAIN_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))  # it follows every camera
	add_child(mi)
	return mi
