class_name SkyStyle
extends Node3D
## SKY STYLE (graphics layer 2, Game.GFX "skystyle"): CLASSIC, or PAINTERLY toward the Developer's
## painterly reference (docs/art/style/painterly_concept_option3.png): at SKY / WEATHER FX MEDIUM or
## HIGH the low cloud deck becomes big fair-weather cumulus, lit on the sun's side and cool blue in the
## shade, with a bank of cumulus along the horizon and a deeper blue overhead (shaders/sky.gdshader,
## "paint"); and three mountain ranges ring the map beyond the drawn ground (near forested, far tall and
## pale, blue with distance, mist at their feet: shaders/horizon_sky.gdshader, one draw, centred on the
## camera so it can't pop). Soft light, not cel-shaded. Cosmetic, per player; nothing networked.
## Ported from the paused MISSION STYLE PAINTERLY work (branch worktree-agent-a56e72355b2c49030).

static var on := false  # (weather.gd asks, building its sky)
static var afternoon := false  # PAINTERLY AFTERNOON: a low golden sun on a fair day
static var _tv_s  # (the terrain view: the ground's light follows the afternoon sun)

var _env: Environment
var _tv
var _weather
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _haze_t := 0.0
var _clouds: MeshInstance3D
var _cloud_mat: ShaderMaterial
var _drift := 0.0
static var cloud_amount := 1.0  # (weather.gd, building its sky: 1 fair .. 0 overcast)
static var cloud_lit := Color(1, 1, 1)
static var cloud_shade := Color(0.86, 0.9, 1.0)  # (the painted cumulus' shade: cool blue; dusk violet)


## The sky material's PAINTERLY settings (weather.gd set_tier, every time it builds the sky).
static func sky(m: ShaderMaterial, top: Color, cover: float, lit: Color, sky_name := "clear") -> void:
	if m == null:
		return
	m.set_shader_parameter("paint", 1.0 if on else 0.0)
	m.set_shader_parameter("paint_shade", 0.0)  # (soft shading: the painterly definition)
	m.set_shader_parameter("bank", 0.0)  # (the painted cumulus cards stand in for the horizon bank)
	cloud_amount = clampf((0.62 - cover) / 0.3, 0.0, 1.0)
	cloud_lit = lit
	cloud_shade = Color(0.86, 0.9, 1.0)
	m.set_shader_parameter("sunset", 0.0)
	if not on:
		return
	var dusk := sky_name.begins_with("dusk")
	var gloom := sky_name in ["overcast", "rain", "storm"]
	if sky_name == "dustbowl":
		# THE DUSTBOWL's yellowed sky: hardly a cloud, a pale washed-out blue-grey overhead, a yellow-ochre horizon.
		cloud_amount = 0.0  # (no puffs: a dust sky, high thin streaks only)
		cloud_lit = Color(1.0, 0.93, 0.8)
		cloud_shade = Color(0.8, 0.74, 0.64)
		m.set_shader_parameter("top_col", top.lerp(Color(0.5, 0.53, 0.55), 0.6))
		m.set_shader_parameter("horizon_col", Color(0.86, 0.75, 0.52))
		m.set_shader_parameter("cover", 0.0)
		m.set_shader_parameter("cover_mid", 0.0)
		m.set_shader_parameter("cover_high", float(m.get_shader_parameter("cover_high")) * 0.5)
		m.set_shader_parameter("sky_curve", 0.3)
		m.set_shader_parameter("shade_col", Color(0.8, 0.74, 0.64))
		m.set_shader_parameter("cloud_lit", Color(1.0, 0.93, 0.8))
		return
	if sky_name == "dust":
		# A dusty sky (THE HIVE): a few warm-lit clouds, a hazy pale blue overhead fading to a warm tan horizon.
		cloud_amount = 0.35
		cloud_lit = Color(1.0, 0.96, 0.9)
		cloud_shade = Color(0.78, 0.76, 0.78)
		m.set_shader_parameter("top_col", top.lerp(Color(0.22, 0.38, 0.62), 0.5))
		m.set_shader_parameter("horizon_col", Color(0.78, 0.71, 0.62))
		m.set_shader_parameter("cover", minf(cover, 0.14))
		m.set_shader_parameter("cover_mid", minf(float(m.get_shader_parameter("cover_mid")), 0.08))
		m.set_shader_parameter("cover_high", float(m.get_shader_parameter("cover_high")) * 0.6)
		m.set_shader_parameter("sky_curve", 0.34)
		m.set_shader_parameter("shade_col", Color(0.76, 0.74, 0.76))
		m.set_shader_parameter("cloud_lit", Color(1.0, 0.96, 0.9))
		return
	if dusk:
		# A moody sunset: the painted cumulus out (most of them), their sunlit sides burning orange
		# and gold, the shade violet; the deck behind them thinner, a deep blue-violet overhead.
		cloud_amount = 0.85 if sky_name == "dusk" else 0.45
		cloud_lit = Color(1.0, 0.66, 0.4)
		cloud_shade = Color(0.56, 0.48, 0.62)
		m.set_shader_parameter("sunset", 1.0)
		m.set_shader_parameter("cover_high", 0.0)  # (the high wisps lit orange everywhere: out)
		m.set_shader_parameter("cover_mid", minf(float(m.get_shader_parameter("cover_mid")), 0.1))
		m.set_shader_parameter("top_col", Color(0.12, 0.17, 0.38))
		m.set_shader_parameter("horizon_col", Color(0.62, 0.52, 0.6))
		m.set_shader_parameter("cover", minf(cover, 0.3))
		m.set_shader_parameter("cloud_dark", Color(0.34, 0.24, 0.36))
		m.set_shader_parameter("shade_col", Color(0.5, 0.38, 0.55))
		m.set_shader_parameter("cloud_lit", Color(1.0, 0.6, 0.38))
		return
	if Weather.TIME_SKIES.has(sky_name):  # (TIME OF DAY: the weather's own colours, few painted clouds, a sunrise's glow at dawn)
		var dawn := sky_name == "dawn"
		cloud_amount = 0.6 if dawn else (0.3 if sky_name == "night" else 0.0)
		cloud_shade = Color(0.62, 0.6, 0.74) if dawn else Color(0.45, 0.5, 0.62)
		m.set_shader_parameter("shade_col", (lit * Color(0.72, 0.74, 0.92)) if dawn else lit * 0.6)
		if dawn:
			m.set_shader_parameter("sunset", 0.75)
			m.set_shader_parameter("glow_col", Color(1.0, 0.72, 0.5))
			m.set_shader_parameter("cover", minf(cover, 0.26))
			m.set_shader_parameter("cover_mid", 0.1)
			m.set_shader_parameter("cover_high", 0.0)
		elif sky_name == "night":
			m.set_shader_parameter("cover", minf(cover, 0.2))
		return
	if gloom:
		# A dark, heavy, gloomy deck: low, thick, the bellies near black-grey, a leaden sky above it.
		var k := {"overcast": 0.0, "rain": 0.5, "storm": 1.0}[sky_name] as float
		m.set_shader_parameter("cover", maxf(cover, lerpf(0.98, 1.0, k)))
		m.set_shader_parameter("top_col", Color(0.4, 0.42, 0.46).lerp(Color(0.22, 0.23, 0.26), k))
		m.set_shader_parameter("cloud_dark", Color(0.36, 0.38, 0.42).lerp(Color(0.17, 0.18, 0.21), k))
		m.set_shader_parameter("cloud_lit", Color(0.5, 0.52, 0.56).lerp(Color(0.3, 0.32, 0.35), k))
		m.set_shader_parameter("belly", lerpf(0.42, 0.7, k))  # (an intermediate grey under the deck)
		m.set_shader_parameter("shade_col", Color(0.36, 0.39, 0.45))
		m.set_shader_parameter("cover_mid", 0.0)  # (no paler wisps over the deck: one leaden ceiling)
		m.set_shader_parameter("cover_high", 0.0)
		return
	top = top.lerp(Color(0.08, 0.27, 0.72), 0.85 * clampf(1.2 - cover, 0.0, 1.0))
	# (fair weather: separate clouds with plenty of blue between, as the reference's; overcast stays)
	# (fair weather: the painted cumulus cards are the clouds; the procedural deck thins to a few
	# wisps behind them. Overcast keeps its deck.)
	cover = lerpf(cover, minf(cover, 0.12), clampf((0.6 - cover) * 4.0, 0.0, 1.0))
	m.set_shader_parameter("cover_high", float(m.get_shader_parameter("cover_high")) * 0.5)
	m.set_shader_parameter("top_col", top)
	m.set_shader_parameter("cover", cover)
	m.set_shader_parameter("sky_curve", 0.26)
	m.set_shader_parameter("cover_mid", minf(float(m.get_shader_parameter("cover_mid")), 0.12))
	m.set_shader_parameter("shade_col", Color(0.7, 0.77, 0.9).lerp(lit * 0.75, clampf(cover - 0.5, 0.0, 1.0)))
	m.set_shader_parameter("cloud_lit", lit * 1.06 if cover < 0.5 else lit)


## The light (weather.gd set_tier, after its grade): on a fair day with PAINTERLY, the reference's
## warm golden sun and cool blue shade (the sun warmer, the ambient bluer, a touch more saturation and
## a gentle lift); otherwise the weather's own sun colour back. Everything else is the weather's.
static func light(env: Environment, sun: DirectionalLight3D, sun_col0: Color, sky_name: String, graded := true) -> void:
	if sun == null or env == null:
		return
	var fair := sky_name in ["clear", "dusk", "dust", "dustbowl"] or sky_name == ""
	sun.light_color = sun_col0
	# The sun's height: the afternoon's low sun on a fair clear day, else the weather's own (the default
	# for a clear sky; the named skies set theirs in weather.gd apply).
	if not sun.has_meta("rot0"):
		sun.set_meta("rot0", sun.rotation_degrees)
	if sky_name == "clear":
		sun.rotation_degrees = Vector3(-24.0, -52.0, 0.0) if afternoon else sun.get_meta("rot0")
		if _tv_s and _tv_s.has_method("set_look") and sun.is_inside_tree():
			var lk: Array = _tv_s._look
			_tv_s.set_look(sun.global_transform.basis.z.normalized() if afternoon else Vector3(0.4, 0.75, 0.3),
				Color(1.28, 1.1, 0.86) if afternoon else (lk[1] if lk.size() > 1 else Color(1, 1, 1)), lk[2] if lk.size() > 2 else 0.0, lk[3] if lk.size() > 3 else Color(0.6, 0.64, 0.68))
	# Atmosphere (every weather, PAINTERLY): aerial perspective, the far land taking the sky's own
	# colour as it fades, and the haze glowing warm toward the sun. Cheap, steady at speed, and it
	# hides the far LOD changes.
	env.fog_aerial_perspective = 0.6 if on else 0.0
	env.fog_sun_scatter = (0.22 if fair else 0.08) if on else 0.0
	if "--sky-log" in OS.get_cmdline_user_args() and sun.is_inside_tree():
		LogBatch.out("SKYSTYLE sun %s rot %s sky %s" % [sun.global_transform.basis.z, sun.rotation_degrees, sky_name])
	if on and graded:  # (the mood multiplies onto the weather's fresh grade: MEDIUM / HIGH only)
		_mood(env, sun, sun_col0, sky_name)
	if not (on and fair):
		return
	if sky_name.begins_with("dusk"):
		return
	if sky_name == "dustbowl":  # (THE DUSTBOWL: the yellow haze stays yellow, the shade a little cooler)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.66, 0.62, 0.58), 0.2)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.86, 0.74, 0.5), 0.5)
		env.fog_sun_scatter = 0.18 if on else 0.0
		return
	if sky_name == "dust":  # (the warm dusty haze stays warm; the shade a little cooler than the sun)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.62, 0.62, 0.66), 0.2)
		env.fog_sun_scatter = 0.14 if on else 0.0
		return
	env.fog_light_color = env.fog_light_color.lerp(Color(0.68, 0.77, 0.9), 0.4)
	if sky_name == "clear":
		sun.light_color = sun_col0 * (Color(1.12, 0.92, 0.7) if afternoon else Color(1.05, 0.97, 0.84))
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.62, 0.72, 0.92), 0.35)
	if env.adjustment_enabled:
		env.adjustment_saturation *= 1.06
	else:
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.06
		env.adjustment_contrast = 1.03


## The weather's mood (PAINTERLY): a sunset's warm red-gold sun and violet shade, richer colour;
## overcast, rain and storm darker, flatter and greyer (gloomy, not just foggy). After the weather's
## own grade, which set_tier rebuilds each time (so these multiply onto a fresh grade).
static func _mood(env: Environment, sun: DirectionalLight3D, sun_col0: Color, sky_name: String) -> void:
	if not env.adjustment_enabled:
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.0
		env.adjustment_contrast = 1.0
		env.adjustment_brightness = 1.0
	match sky_name:
		"dusk", "dusk_rain":
			sun.light_color = sun_col0 * Color(1.1, 0.8, 0.6)
			env.ambient_light_color = env.ambient_light_color.lerp(Color(0.52, 0.44, 0.66), 0.45)
			env.fog_light_color = env.fog_light_color.lerp(Color(0.72, 0.5, 0.52), 0.35)
			env.adjustment_saturation *= 1.12
			env.adjustment_contrast *= 1.05
			env.adjustment_brightness *= 1.08
			if _tv_s and _tv_s.has_method("set_look") and (_tv_s._look as Array).size() >= 4:
				var lk: Array = _tv_s._look
				_tv_s.set_look(lk[0], Color(0.92, 0.74, 0.62), lk[2], lk[3])  # (warm, not blood red)
		"overcast":
			env.adjustment_contrast *= 0.94  # (soft, almost shadowless)
			env.adjustment_saturation *= 0.78
			env.adjustment_brightness *= 0.88
			env.adjustment_contrast *= 1.05
			env.ambient_light_color = env.ambient_light_color.lerp(Color(0.48, 0.52, 0.58), 0.4)
			env.fog_light_color = env.fog_light_color.lerp(Color(0.5, 0.54, 0.58), 0.45)
		"rain":
			env.adjustment_saturation *= 0.72
			env.adjustment_brightness *= 0.8
			env.adjustment_contrast *= 1.07
			env.fog_light_color = env.fog_light_color.lerp(Color(0.42, 0.46, 0.5), 0.5)
		"storm":
			env.adjustment_saturation *= 0.68
			env.adjustment_brightness *= 0.8
			env.adjustment_contrast *= 1.12
			env.fog_light_color = env.fog_light_color.lerp(Color(0.3, 0.33, 0.37), 0.55)
		"fog":
			env.adjustment_saturation *= 0.85


func setup(env: Environment, tv, weather) -> void:
	_env = env
	_tv = tv
	_weather = weather


## main.gd _apply_quality: the style picked (true PAINTERLY). The weather rebuilds its sky with it.
func apply(painterly: bool, late := false) -> void:
	var was := on
	var was_late := afternoon
	on = painterly
	afternoon = painterly and late
	_tv_s = _tv
	if on and _env:
		# (main.gd sets the fog's density fresh from the view distance just before this: a deeper
		# haze over it, the reference's aerial depth: the middle distance softened, the far land blue)
		# (THE HIVE: less, its own dust layer is in the terrain shader (hive_ground.gdshaderinc hive_dust); at x 2.2 the
		# mined-down plain washed out to a flat grey from any height)
		_env.fog_density *= 0.8 if Terrain.zone_data.has("dustbowl") else (1.35 if Terrain.zone_data.has("hive") else 2.2)  # (THE DUSTBOWL: less still, its dust layer is in dust_ground.gdshaderinc and the tall relief has to read)
		if "--sky-log" in OS.get_cmdline_user_args():
			print("SKYSTYLE fog ", _env.fog_density)
	if on and _ring == null:
		_make_ring()
		_make_clouds()
	if _ring:
		_ring.visible = on
		_clouds.visible = on
	if (was != on or was_late != afternoon) and _weather and _weather.has_method("set_tier"):
		_weather.set_tier(_weather.tier)


func _process(dt: float) -> void:
	if not on or _ring == null:
		return
	# the painted cumulus drift slowly round with the wind (one uniform)
	var wind := 4.0
	if _weather and "wind" in _weather:
		var w = _weather.wind
		wind = w.length() if (w is Vector2 or w is Vector3) else float(w)
	_drift = fmod(_drift + dt * wind * 0.00004, TAU)
	_cloud_mat.set_shader_parameter("drift", _drift)
	_haze_t -= dt
	if _haze_t > 0.0:
		return
	_haze_t = 0.5
	if _tv and "_look" in _tv and (_tv._look as Array).size() >= 2:
		set_look(_tv._look[0], _tv._look[1])  # (the weather's sun and light, as the ground's)
	_ring_mat.set_shader_parameter("haze_col", _env.fog_light_color)
	_cloud_mat.set_shader_parameter("amount", cloud_amount if _weather == null or int(_weather.tier) > 0 else 0.0)
	_cloud_mat.set_shader_parameter("lit_col", Color(cloud_lit.r, cloud_lit.g, cloud_lit.b))
	_cloud_mat.set_shader_parameter("shade_tint", cloud_shade)
	var ss: bool = _weather != null and (String(_weather.sky_name).begins_with("dusk") or _weather.sky_name == "dawn")
	_cloud_mat.set_shader_parameter("sun_side", 1.0 if ss else 0.0)
	_cloud_mat.set_shader_parameter("away_col", Color(0.62, 0.56, 0.68))
	_cloud_mat.set_shader_parameter("haze_col", _env.fog_light_color)
	_ring_mat.set_shader_parameter("fog_density", _env.fog_density)
	var fog := float(_weather.fog) if _weather and "fog" in _weather else 0.0
	var rain := float(_weather.rain) if _weather and "rain" in _weather else 0.0
	_ring_mat.set_shader_parameter("haze_k", 1.0 + 2.5 * fog + 1.2 * rain)
	_ring_mat.set_shader_parameter("contrast", 1.0 - 0.6 * clampf(fog + rain, 0.0, 1.0))
	var sn := String(_weather.sky_name) if _weather and "sky_name" in _weather else "clear"
	_ring_mat.set_shader_parameter("range_dark", {"overcast": 0.8, "rain": 0.72, "storm": 0.62}.get(sn, 1.0))
	var hc := _env.fog_light_color
	_ring_mat.set_shader_parameter("sky_h", Vector3(hc.r, hc.g, hc.b).lerp(Vector3(0.9, 0.92, 0.96) * (1.0 - Weather.dark), 0.3))


func set_look(sun_dir: Vector3, tint: Color) -> void:
	if _cloud_mat:
		_cloud_mat.set_shader_parameter("sun_dir", sun_dir)
	if _ring_mat:
		_ring_mat.set_shader_parameter("sun_dir", sun_dir)
		_ring_mat.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))


## Three ranges (near: forested, lower, its crest ragged with trees; mid; far: tall, sharp peaks),
## seeded per zone, low toward the sea, and an apron of haze under them. Each vertex carries the
## smoothed profile's slope (COLOR.r) for the faces' light in horizon_sky.gdshader.
func _make_ring() -> void:
	if Terrain.zone == "ashfall":
		_ring = load("res://scripts/ashfall_horizon.gd").create(_env)
		_ring_mat = _ring.material_override as ShaderMaterial
		add_child(_ring)
		return
	var seg := 720
	var noise := FastNoiseLite.new()
	noise.seed = hash(Terrain.zone + "pl") % 10000
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 5
	noise.frequency = 1.0
	var fine := FastNoiseLite.new()
	fine.seed = noise.seed + 7
	fine.frequency = 1.0
	var lows: Array = []
	var sea := PackedFloat32Array()
	sea.resize(seg)
	for i in seg:
		var a := TAU * i / seg
		var q := Vector2(sin(a), -cos(a)) * 14500.0
		var h := Terrain.height(q.x, q.y)
		lows.append(h)
		sea[i] = 1.0 if Terrain.has_sea() and h < Terrain.sea_level + 2.0 else 0.0
	lows.sort()
	var base := float(lows[lows.size() / 5]) - 30.0
	var sea_s := PackedFloat32Array()
	sea_s.resize(seg)
	for i in seg:
		var acc := 0.0
		for o in range(-24, 25):
			acc += sea[posmod(i + o, seg)]
		sea_s[i] = acc / 49.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [share of the radius, height lo, height hi (shares), noise scale, peak sharpness, tree teeth, range index]
	var layers := [[0.72, 0.02, 0.075, 2.6, 1.3, 0.0035, 0.0], [0.86, 0.035, 0.13, 1.9, 1.6, 0.0, 1.0], [1.0, 0.045, 0.2, 1.35, 2.0, 0.0, 2.0]]
	for L in layers:
		var r: float = L[0]
		var hs := PackedFloat32Array()
		hs.resize(seg)
		var raw := PackedFloat32Array()
		raw.resize(seg)
		for i in seg:
			var a := TAU * i / seg
			var d := Vector2(sin(a), -cos(a))
			var nz := noise.get_noise_2d(d.x * float(L[3]) + float(L[6]) * 9.0, d.y * float(L[3]) + float(L[6]) * 4.0)
			var massif := clampf(fine.get_noise_2d(d.x * 0.9 + float(L[6]) * 2.0, d.y * 0.9 - float(L[6])) * 0.5 + 0.5, 0.0, 1.0)
			var hh := lerpf(float(L[1]), float(L[2]), clampf(nz * 0.5 + 0.5, 0.0, 1.0) ** (float(L[4]) * lerpf(0.75, 1.5, massif)))
			hh *= lerpf(0.6, 1.25, massif)  # (whole massifs and low saddles, not a row of equal peaks)
			hh *= 1.0 - 0.92 * sea_s[i]
			hs[i] = hh
			raw[i] = hh + float(L[5]) * fine.get_noise_2d(d.x * 110.0, d.y * 110.0 + float(L[6]) * 3.0)
		var sl := PackedFloat32Array()
		sl.resize(seg)
		for i in seg:
			var acc := 0.0
			for o in range(-14, 15):  # (wide: a whole face lit as one, no stripes down it)
				acc += hs[posmod(i + o + 1, seg)] - hs[posmod(i + o - 1, seg)]
			var ds := 2.0 * TAU / seg * r
			sl[i] = clampf(acc / 29.0 / ds, -1.0, 1.0)
		var hmax := 0.0001
		for i in seg:
			hmax = maxf(hmax, hs[i])
		for i in seg:
			var j := (i + 1) % seg
			var cr0 := hs[i] / hmax
			var cr1 := hs[j] / hmax
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := Vector3(sin(a0) * r, maxf(raw[i], 0.002), -cos(a0) * r)
			var p1 := Vector3(sin(a1) * r, maxf(raw[j], 0.002), -cos(a1) * r)
			var lo0 := Vector3(p0.x, -0.01, p0.z)
			var lo1 := Vector3(p1.x, -0.01, p1.z)
			var c0 := sl[i] * 0.5 + 0.5
			var c1 := sl[j] * 0.5 + 0.5
			_rv(st, lo0, float(L[6]), 0.0, c0, cr0)
			_rv(st, p0, float(L[6]), 1.0, c0, cr0)
			_rv(st, p1, float(L[6]), 1.0, c1, cr1)
			_rv(st, lo0, float(L[6]), 0.0, c0, cr0)
			_rv(st, p1, float(L[6]), 1.0, c1, cr1)
			_rv(st, lo1, float(L[6]), 0.0, c1, cr1)
	_spire_backdrop(st)
	var ap := 64
	for i in ap:
		var a0 := TAU * i / ap
		var a1 := TAU * (i + 1) / ap
		var i0 := Vector3(sin(a0) * 0.5, 0.0, -cos(a0) * 0.5)
		var i1 := Vector3(sin(a1) * 0.5, 0.0, -cos(a1) * 0.5)
		var o0 := Vector3(sin(a0) * 0.73, 0.0, -cos(a0) * 0.73)
		var o1 := Vector3(sin(a1) * 0.73, 0.0, -cos(a1) * 0.73)
		for v in [i0, o0, o1, i0, o1, i1]:
			_rv(st, v, 3.0, 0.0, 0.5)
	_ring = MeshInstance3D.new()
	_ring.mesh = st.commit()
	_ring.name = "SkyStyleMountains"
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://shaders/horizon_sky.gdshader")
	_ring_mat.set_shader_parameter("base_y", base)
	if _tv and "rings" in _tv and not _tv.rings.is_empty():
		var sw = load("res://assets/terrain/painterly_swatches.png")
		_ring_mat.set_shader_parameter("swatch", sw)
	_ring_mat.set_shader_parameter("haze_col", _env.fog_light_color if _env else Color(0.64, 0.67, 0.7))
	var rc: Dictionary = Terrain.zone_data.get("ranges", {})  # (a zone's own backdrop colours: THE HIVE's barren dust)
	for k in rc:
		if rc[k] is Array:
			_ring_mat.set_shader_parameter(k, Color(float(rc[k][0]), float(rc[k][1]), float(rc[k][2])))
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.custom_aabb = AABB(Vector3(-1.0e6, -1.0e5, -1.0e6), Vector3(2.0e6, 2.0e5, 2.0e6))
	add_child(_ring)


## A Hive spire on the backdrop (the Developer 2026-11-18, THE DUSTBOWL: "a special LOD ... the siloette of a beta
## spire", "not actualy in the map, like how most maps have mountain LOD backgrounds"): a zone's "backdrop_spire"
## {az (degrees, 0 north, clockwise), r (share of the radius), h (its top, share of the radius), w (the base's
## half-width, radians), layer (0 near .. 2 far: its colour and haze, and which ranges stand in front of it)} adds a
## spire's profile to the ring: a broad mound, buttress plates, a tower tapering to a broken tip. Part of the same
## mesh and draw; nothing in the map.
func _spire_backdrop(st: SurfaceTool) -> void:
	var sp: Dictionary = Terrain.zone_data.get("backdrop_spire", {})
	if sp.is_empty():
		return
	var az := deg_to_rad(float(sp.get("az", 0.0)))
	var r := float(sp.get("r", 0.93))
	var top := float(sp.get("h", 0.3))
	var w := float(sp.get("w", 0.05))
	var layer := float(sp.get("layer", 1.5))
	var n := 160
	var hs := PackedFloat32Array()
	hs.resize(n + 1)
	for i in n + 1:
		var x := (float(i) / n * 2.0 - 1.0)  # (-1 .. 1 across the base)
		var ax := absf(x)
		var mound := 0.22 * pow(maxf(1.0 - ax, 0.0), 1.6)  # (the spoil heaped round its foot)
		var tower := pow(maxf(1.0 - pow(ax / 0.26, 1.7), 0.0), 0.45) * (0.93 + 0.07 * sin(x * 37.0))  # (the shaft)
		var tip := 0.07 * maxf(1.0 - ax / 0.035, 0.0)  # (the broken crown, a little off-centre)
		var plates := 0.0  # (crystalline buttress plates against the shaft, uneven either side; none standing apart: they read as masts)
		for b in [[-0.24, 0.05, 0.55], [0.22, 0.05, 0.62], [-0.16, 0.035, 0.78], [0.3, 0.04, 0.38]]:
			plates = maxf(plates, float(b[2]) * maxf(1.0 - absf(x - float(b[0])) / (float(b[1]) * 2.6), 0.0))  # (broad fins, not needles)
		hs[i] = top * maxf(maxf(mound, tower * 0.93 + tip * (1.0 if x > -0.02 else 0.6)), plates)
	for i in n:
		var a0 := az + (float(i) / n * 2.0 - 1.0) * w
		var a1 := az + (float(i + 1) / n * 2.0 - 1.0) * w
		var p0 := Vector3(sin(a0) * r, maxf(hs[i], 0.002), -cos(a0) * r)
		var p1 := Vector3(sin(a1) * r, maxf(hs[i + 1], 0.002), -cos(a1) * r)
		var lo0 := Vector3(p0.x, -0.01, p0.z)
		var lo1 := Vector3(p1.x, -0.01, p1.z)
		var c0 := clampf(0.5 - (hs[i + 1] - hs[maxi(i - 1, 0)]) * 6.0, 0.15, 0.85)  # (the shaft's two faces: one lit, one in shade)
		_rv(st, lo0, layer, 0.0, c0, 1.0)
		_rv(st, p0, layer, 1.0, c0, 1.0)
		_rv(st, p1, layer, 1.0, c0, 1.0)
		_rv(st, lo0, layer, 0.0, c0, 1.0)
		_rv(st, p1, layer, 1.0, c0, 1.0)
		_rv(st, lo1, layer, 0.0, c0, 1.0)


## The painted cumulus (shaders/sky_clouds.gdshader): cards scattered round the sky dome, seeded per
## zone; more toward the horizon (perspective), a few big ones overhead, the wispy one high. One mesh,
## one draw. Each vertex: the card's direction, its corner, its half size, its atlas cell.
const CLOUD_CARDS := 64


func _make_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Terrain.zone + "clouds")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cards: Array = []
	for i in CLOUD_CARDS:
		var el := pow(rng.randf(), 1.5) * 0.75 + 0.03  # (radians above the horizon: mostly low)
		var az := rng.randf() * TAU
		var cell := rng.randi_range(0, 7)
		if cell == 5:
			cell = 1  # (the ragged one reads oddly large)
		if cell == 6 and el < 0.25:
			cell = 3  # (the wispy high cloud stays high)
		var w := rng.randf_range(0.13, 0.24) * (1.0 + el * 1.4)
		if cell == 4:
			w *= 1.5  # (the long bank)
		var asp := 0.66 if cell in [0, 3] else (0.5 if cell in [1, 5] else (0.38 if cell in [4, 6] else 0.6))
		cards.append([el, az, cell, w, asp])
	cards.sort_custom(func(a, b): return a[0] > b[0])  # (high first: the low ones drawn over them)
	for cd in cards:
		var el: float = cd[0]
		var az: float = cd[1]
		var d := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
		var cell: int = cd[2]
		var col := Color(float(cell % 4) / 4.0, float(cell / 4) / 2.0, rng.randf())
		var hw: float = cd[3]
		var hh: float = hw * float(cd[4])
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(hw, hh))
			st.add_vertex(d)
	_clouds = MeshInstance3D.new()
	_clouds.mesh = st.commit()
	_clouds.name = "SkyStyleClouds"
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = load("res://shaders/sky_clouds.gdshader")
	_cloud_mat.set_shader_parameter("clouds", load("res://assets/sky/painterly_clouds.png"))
	_clouds.material_override = _cloud_mat
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds.custom_aabb = AABB(Vector3(-1.0e6, -1.0e6, -1.0e6), Vector3(2.0e6, 2.0e6, 2.0e6))
	add_child(_clouds)


func _rv(st: SurfaceTool, v: Vector3, layer: float, up: float, lit: float, crest := 1.0) -> void:
	st.set_color(Color(lit, crest, 0))
	st.set_uv(Vector2(layer, up))
	st.add_vertex(v)
