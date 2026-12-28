class_name PropDetail
## Surface detail for everything that used to be a flat vertex colour or one flat albedo (props,
## vehicles, emplacements, base buildings, the cockpit's panels, the first-person arms...): the
## shared detail tiles of tools/bake_prop_detail.py over the old colour, in two flavours:
##   vc(...) / flat(...)  a cached ShaderMaterial (shaders/prop_detail.gdshader): one dominant-axis
##                        sample per pixel, fades out by detail_far
##   std(m, kind, tile)   an existing StandardMaterial3D given the tile as its albedo texture,
##                        projected triplanar in object space (keeps the material's type for code
##                        that reads or tweaks it: wrecks darkening a duplicate, flashes...)
## Kinds: "metal" (painted steel: seams, rivets, runs, chips), "rough" (concrete, earth, sandbags,
## canvas), "gravel", "wood" (boards, grain, knots). MEAN is each tile's linear mean (printed by
## the bake): colours are divided back up by it, so a prop keeps its tone on average.
## --prop-detail=off (A/B tests): every material made here is the plain old one.

const TEX := {"metal": "res://assets/props/detail_metal.png", "rough": "res://assets/props/detail_rough.png",
	"gravel": "res://assets/props/detail_gravel.png", "wood": "res://assets/props/detail_wood.png",
	# GPT's tiles at each thing's real scale (tools/make_gpt_detail.py; the Developer 2026-11-09): vehicles 3 m, hulls 20 m, aircraft 8 m
	"vehicle": "res://assets/props/detail_vehicle.png", "hull": "res://assets/props/detail_hull.png", "aircraft": "res://assets/props/detail_aircraft.png"}
const MEAN := {"metal": 0.760, "rough": 0.768, "gravel": 0.767, "wood": 0.666, "vehicle": 0.099, "hull": 0.170, "aircraft": 0.270}

static var off := "--prop-detail=off" in OS.get_cmdline_user_args()
static var _shader: Shader
static var _cache := {}


static func tex(kind: String) -> Texture2D:
	return load(TEX.get(kind, TEX["metal"]))


## Vertex-coloured: the MB / SurfaceTool meshes (cull off, per-vertex light, roughness 1 as the
## old StandardMaterial3Ds). srgb: the colours are stored sRGB (vertex_color_is_srgb).
## top: the kind up-facing faces get ("" = the same).
static func vc(kind := "metal", tile := 2.0, srgb := false, detail_far := 450.0, ground_dirt := 0.0, roughness := 1.0, top := "") -> Material:
	var key := "vc|%s|%.2f|%d|%.0f|%.2f|%.2f|%s" % [kind, tile, int(srgb), detail_far, ground_dirt, roughness, top]
	if not _cache.has(key):
		if off:
			var s := StandardMaterial3D.new()
			s.vertex_color_use_as_albedo = true
			s.vertex_color_is_srgb = srgb
			s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			s.roughness = roughness
			s.cull_mode = BaseMaterial3D.CULL_DISABLED
			_cache[key] = s
		else:
			var m := _new(kind, tile, detail_far, top)
			m.set_shader_parameter("use_vc", true)
			m.set_shader_parameter("vc_srgb", srgb)
			m.set_shader_parameter("ground_dirt", ground_dirt)
			m.set_shader_parameter("roughness_v", roughness)
			_cache[key] = m
	return _cache[key]


## A gravel lane (props.gd lane(): its vertex alpha runs across it): stones, two wheel ruts, grassy verges.
static func lane() -> Material:
	if not _cache.has("lane"):
		var m: Material = vc("gravel", 1.0, false, 350.0)
		if m is ShaderMaterial:
			m = m.duplicate()
			m.set_shader_parameter("ruts", true)
		_cache["lane"] = m
	return _cache["lane"]


## One flat colour (no vertex colours).
static func flat(c: Color, kind := "metal", tile := 2.0, roughness := 0.8, metallic := 0.0) -> Material:
	var key := "fl|%s|%s|%.2f|%.2f|%.2f" % [c.to_html(), kind, tile, roughness, metallic]
	if not _cache.has(key):
		if off:
			var s := StandardMaterial3D.new()
			s.albedo_color = c
			s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			s.roughness = roughness
			s.metallic = metallic
			_cache[key] = s
		else:
			var m := _new(kind, tile, 450.0)
			m.set_shader_parameter("use_vc", false)
			m.set_shader_parameter("albedo", c)
			m.set_shader_parameter("roughness_v", roughness)
			m.set_shader_parameter("metallic_v", metallic)
			_cache[key] = m
	return _cache[key]


## PROPS STYLE PAINTERLY (scripts/props_style.gd): the painted layer each kind takes (-1: its own
## detail tile still: the gravel lanes).
const PL_LAYER := {"metal": 10, "rough": 4, "gravel": -1, "wood": 2}
static var _shader_pl: Shader
static var painterly := false


## Every material made here (and every one made after) on its PAINTERLY or CLASSIC shader.
static func set_painterly(on: bool) -> void:
	painterly = on
	for k in _cache:
		var m = _cache[k]
		if m is ShaderMaterial and (m.shader == _shader or m.shader == _shader_pl):
			_style(m, on)


static func _style(m: ShaderMaterial, on: bool) -> void:
	if _shader == null:
		_shader = load("res://shaders/prop_detail.gdshader")
	if on and _shader_pl == null:
		_shader_pl = load("res://shaders/prop_detail_pl.gdshader")
	m.shader = _shader_pl if on else _shader
	if on:
		m.set_shader_parameter("pl_tex", load(PropsStyle.PL_TEX))


static func _new(kind: String, tile: float, detail_far: float, top := "") -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/prop_detail.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("pl_layer", PL_LAYER.get(kind, -1))
	m.set_shader_parameter("pl_layer_top", PL_LAYER.get(top, -1) if top != "" else -1)
	if painterly:
		_style(m, true)
	m.set_shader_parameter("detail_tex", tex(kind))
	m.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("mean", MEAN.get(kind, 0.75))
	var tk := top if top != "" else kind
	m.set_shader_parameter("top_tex", tex(tk))
	m.set_shader_parameter("top_mean", MEAN.get(tk, 0.75))
	m.set_shader_parameter("detail_far", detail_far)
	return m


## Give an untextured StandardMaterial3D the detail tile (object-space triplanar, `tile` m a
## repeat), its colour lifted by the tile's mean. Returns it (for chaining). A material that
## already has a texture is left alone.
static func std(m: StandardMaterial3D, kind := "metal", tile := 2.0) -> StandardMaterial3D:
	if off or m == null or m.albedo_texture != null:
		return m
	m.albedo_texture = tex(kind)
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE / tile
	var k := 1.0 / float(MEAN.get(kind, 0.75))
	var c := m.albedo_color.srgb_to_linear()  # (albedo_color is sRGB: lift it in linear)
	m.albedo_color = Color(c.r * k, c.g * k, c.b * k, m.albedo_color.a).linear_to_srgb()
	return m


## Every material made so far on a small box, for the mission's shader warm-up (Warmup.add):
## the ones props make later (a wreck's, a spawned vehicle's) are then already built.
static func warm_items() -> Array:
	var box := BoxMesh.new()
	var out := []
	for k in _cache:
		out.append([box, _cache[k]])
	return out


## The daylight seen through a torn-open hatch (a quad filling the hole): an unshaded picture
## of overcast sky, the bright haze at the horizon and the dark ground with a far treeline,
## tinted to `c` (the flat colour the hole used to be). Made once per tint, 64 x 48.
static func daylight(c: Color) -> StandardMaterial3D:
	var key := "day|" + c.to_html()
	if not _cache.has(key):
		var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 1998
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.07
		var horizon := 30
		for x in 64:
			var ridge := horizon - 2 + int(round(noise.get_noise_1d(x * 1.7) * 3.0))
			for y in 48:
				var col: Color
				if y < ridge:
					var t := float(y) / ridge
					col = c.darkened(0.25).lerp(c.lightened(0.12), t * t)  # sky, lightening to the haze
					col = col.lerp(c.darkened(0.1), clampf(noise.get_noise_2d(x * 1.0, y * 2.2) * 0.8, 0.0, 1.0) * (1.0 - t))  # cloud
				else:
					var g := float(y - ridge) / (48 - ridge)
					col = Color(0.2, 0.21, 0.17).lerp(Color(0.1, 0.1, 0.08), g)  # the ground falling away below
					if y < ridge + 2:
						col = col.lerp(c.darkened(0.3), 0.5)  # the treeline hazed by distance
					col = col.darkened(rng.randf() * 0.15)
				img.set_pixel(x, y, col)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = ImageTexture.create_from_image(img)
		_cache[key] = m
	return _cache[key]
