class_name EnvFx
extends RefCounted
## CONTACT SHADING + VOLUMETRIC HAZE (Game.GFX "ssao" and "vfog"; 2026-11-12, the art direction "consistent, nice,
## reasonably modern; GPU cost scaled by the preset, CPU negligible"): two of Godot's own Environment effects on the
## mission's world view. docs/shots/ssao_vfog (before / after, the cost).
##
## ssao  SSAO + SSIL: soft occlusion where things meet (under the machines, in trenches, round buildings) and a little
##       of the lit ground's colour bounced up onto the undersides. Half-size (the project's default quality); fades
##       out past ~300 m (the engine's fadeout), so the far land is untouched. Only on lit materials: the machines, the
##       BETA, the buildings and props (the ground's shader is unshaded: its contact shade is BETA CLARITY's and
##       GROUND WASH's own). Mostly the ambient, a little (0.3) of the sun so the crevices read in daylight.
## vfog  Godot's froxel volumetric fog, out to LENGTH m: a thin haze in front of the camera lit by the sun (forward
##       scattering: a glow toward it) and by the lights already in the world (the guns' muzzle lights, the carpet's
##       ground lights, the battleships' flashes, the laser kills' molten glow), no new lights or nodes. Its density
##       follows the weather (fog, rain) and Weather.follow's front ash (thicker battlefield air near the front).
##       The plain distance fog stays as it was (the far land, the sky); LIGHT SHAFTS (the fake beams under a grey
##       deck, km off) are left alone: they're far past LENGTH and the haze adds no shafts of its own (no sun shadows).
## Both are GPU only (no per-frame script work but Weather's one density set). VOLUMETRIC HAZE is OFF in every preset (the
## Developer 2026-11-12, after the trial: kept for later). OFF (POTATO, LOW): nothing set, the
## old look and cost. MissionStyle's PAINTED SSAO tune still turns SSAO on by itself (its own radius).
## --gfx=ssao:off|on,vfog:off|on for an A/B (not saved).

const LENGTH := 500.0  # m of volumetric haze in front of the camera
const DENSITY := 0.0003  # clear air (1 - exp(-DENSITY * LENGTH): ~14% at most past LENGTH)
const SUN_FOG := 0.35  # the sun's haze energy (x its light: at 1 the haze washes the view out)
const LIT_SHARE := 2.5  # LIT GROUND's ambient share (> 1: the ground's SSAO pools x that, the colour exact without them)
const ASH_K := 0.8  # x more at the front (Weather.ash 1)

static var vfog := false  # (Weather.follow: the haze's density with the front's ash)
static var _base_d := DENSITY
## Out of the machine, the pilot's own eyes (main_core.gd set_outside): both effects are off. Their reach is a machine's (metres),
## further than a standing pilot's eyes are from the ground: looking down, the picture's edges read as fully occluded, LIT
## GROUND took its share of that below zero, and SSIL fed on it into pulsing red and black (NDIV-B0; a fifth of the reach still did)
static var outside := false
static var _held := {}  # (what was on in the machine, back on with it)
static var style_ssao := false  # (MissionStyle PAINTED's SSAO tune)
## tests: --envfx-tune=key:v,... (d density, len, amb ambient inject, aniso, sun the sun's haze energy, ao, il)
static var _tune := {}


static func _t(k: String, def: float) -> float:
	if _tune.is_empty():
		_tune["_"] = 0.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--envfx-tune="):
				for kv in a.get_slice("=", 1).split(","):
					_tune[kv.get_slice(":", 0)] = float(kv.get_slice(":", 1))
	return float(_tune.get(k, def))


static func ssao_on() -> bool:
	return String(Game.gfx_sel.get("ssao", "off")) == "on"


static func vfog_on() -> bool:
	return String(Game.gfx_sel.get("vfog", "off")) == "on"


static func set_outside(env: Environment, on: bool) -> void:
	outside = on
	if env != null:
		for k in ["ssao_enabled", "ssil_enabled"]:
			if on and env.get(k):
				_held[k] = true
				env.set(k, false)
			elif not on and _held.has(k):
				env.set(k, true)
	if not on:
		_held.clear()


## main._apply_quality (after MissionStyle.apply): the two knobs onto the world view's environment.
## `weather`: the mission's Weather (its fog and rain thicken the haze); may be null.
static func apply(env: Environment, weather: Weather = null) -> void:
	if env == null:
		return
	var ao := ssao_on()
	env.ssao_enabled = ao or style_ssao
	if env.ssao_enabled:
		env.ssao_radius = _t("r", 2.5)  # m: a carapace's overlap, a machine's joints, a doorway
		env.ssao_intensity = _t("ao", 2.2) if ao else 1.6
		env.ssao_power = 1.5
		env.ssao_detail = 0.4
		env.ssao_horizon = 0.06
		env.ssao_sharpness = 0.98
		env.ssao_light_affect = _t("la", 0.3) if ao else 0.0  # (a little in the sun too: the crevices read in daylight)
		env.ssao_ao_channel_affect = 0.0
	env.ssil_enabled = ao
	if ao:
		env.ssil_radius = _t("ilr", 6.0)
		env.ssil_intensity = _t("il", 0.7)
		env.ssil_sharpness = 0.98
		env.ssil_normal_rejection = 1.0
	if outside:
		_held.clear()
		set_outside(env, true)
	vfog = vfog_on()
	env.volumetric_fog_enabled = vfog
	if vfog:
		var wf := weather.fog if weather else 0.0
		var rain := weather.rain if weather else 0.0
		_base_d = _t("d", DENSITY) * (1.0 + 1.5 * wf + 0.6 * rain)
		env.volumetric_fog_density = density(weather.ash if weather else 0.0)
		env.volumetric_fog_length = _t("len", LENGTH)
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_albedo = Color(0.92, 0.9, 0.86)  # (a dusty, slightly warm grey: the sun's colour does the rest)
		env.volumetric_fog_emission = Color.BLACK
		env.volumetric_fog_anisotropy = _t("aniso", 0.5)  # (forward scattering: the haze glows toward the sun and round a flash ahead)
		env.volumetric_fog_ambient_inject = _t("amb", 0.6)
		env.volumetric_fog_gi_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0  # (as the distance fog: the sky keeps its own horizon haze)
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = 0.75  # (less ghosting of the flashes in fast flight)
	if weather and weather._sun:
		weather._sun.light_volumetric_fog_energy = _t("sun", SUN_FOG)
	if _t("log", 0.0) > 0.0:
		print("ENVFX ssao %s ssil %s vfog %s d %.5f len %.0f sun %.2f e %.2f amb %s e %.2f" % [env.ssao_enabled, env.ssil_enabled, vfog, env.volumetric_fog_density, env.volumetric_fog_length,
			weather._sun.light_energy if weather and weather._sun else -1.0, weather._sun.light_volumetric_fog_energy if weather and weather._sun else -1.0, env.ambient_light_color, env.ambient_light_energy])


## The effect lights' share in the haze (their light_volumetric_fog_energy, set once when made; nothing while it's off),
## `k` x their light: a laser kill's small molten glow pushed up to read in the thin haze (2), the carpet's and the
## broadsides' huge lights (1300 / 260 m) turned down (0.25 / 0.6: at 2 a blast veiled the whole view orange), the guns'
## muzzle lights down most (0.25: at 4 a burst near the camera pulsed the whole foreground).
static func fx_fog(k: float) -> float:
	return k * _t("fxl", 1.0)


## LIT GROUND (TerrainView.set_lit): the share of the ground's light carried as ambient light, so what SSAO darkens
## round the feet and SSIL adds (the rest is the shader's EMISSION). --envfx-tune=share:v for a test.
static func lit_share() -> float:
	return clampf(_t("share", LIT_SHARE), 0.05, 4.0)


## Weather.follow, each frame the front's ash moves (vfog only): the haze thicker in the battlefield air.
static func density(ash: float) -> float:
	return _base_d * (1.0 + ASH_K * ash)


## tests (MissionStyle adds it): --envfx-ab=SLICE[@WARM] cycles OFF / SSAO / SSAO+LIT GROUND / LIT GROUND every SLICE s in the same run (after
## WARM s), and prints ENVFXAB lines at the end: per config the world view's GPU ms, the side / chin sensors' GPU ms (a
## sensor's time counted on the frames it drew), the world view's render CPU ms, the frame's script process ms.
static func bench_wanted() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--envfx-ab="):
			return true
	return false


class Bench extends Node:
	const CFGS := [["off", "off", "off", "off"], ["ssao", "on", "off", "off"], ["ssao+lit", "on", "off", "on"], ["lit", "off", "off", "on"]]
	var env: Environment
	var weather: Weather
	var main: Node
	var slice := 6.0
	var warm := 8.0
	var t := 0.0
	var cur := -1
	var skip := 0
	var acc := {}  # cfg -> [n, world gpu, side gpu, world cpu, process]
	var _last_side := {}

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--envfx-ab="):
				var v := a.get_slice("=", 1).split("@")
				slice = maxf(float(v[0]), 1.0)
				if v.size() > 1:
					warm = float(v[1])
		main = get_parent()
		while main and not "sensor_vps" in main:
			main = main.get_parent()
		if main == null:
			set_process(false)
			return
		RenderingServer.viewport_set_measure_render_time(main.world_vp.get_viewport_rid(), true)
		for vp in main.sensor_vps:
			RenderingServer.viewport_set_measure_render_time((vp as Viewport).get_viewport_rid(), true)

	func _process(dt: float) -> void:
		t += dt
		if t < warm:
			return
		var i := int((t - warm) / slice) % CFGS.size()
		if i != cur:
			cur = i
			Game.gfx_sel["ssao"] = CFGS[i][1]
			Game.gfx_sel["vfog"] = CFGS[i][2]
			EnvFx.apply(env, weather)
			if "terrain_view" in main and main.terrain_view:
				main.terrain_view.set_lit(CFGS[i][3] == "on")
			skip = 20  # (the timings lag a few frames; the first pictures after a flip compile)
			return
		var side := 0.0
		for vp in main.sensor_vps:
			var g := RenderingServer.viewport_get_measured_render_time_gpu((vp as Viewport).get_viewport_rid())
			if g != float(_last_side.get(vp, -1.0)):
				side += g
			_last_side[vp] = g
		if skip > 0:
			skip -= 1
			return
		var k: String = CFGS[i][0]
		if not acc.has(k):
			acc[k] = [0, 0.0, 0.0, 0.0, 0.0]
		var r: Array = acc[k]
		var rid: RID = main.world_vp.get_viewport_rid()
		r[0] += 1
		r[1] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		r[2] += side
		r[3] += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		r[4] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0

	func _exit_tree() -> void:
		for k in acc:
			var r: Array = acc[k]
			var n := maxf(float(r[0]), 1.0)
			print("ENVFXAB %s: %d frames  world GPU %.3f ms  sensors GPU %.3f ms  render CPU %.3f ms  process %.3f ms" % [k, r[0], r[1] / n, r[2] / n, r[3] / n, r[4] / n])
