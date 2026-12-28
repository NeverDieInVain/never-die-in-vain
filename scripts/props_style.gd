class_name PropsStyle
## PROPS STYLE (graphics layer 3, Game.GFX "propstyle"): CLASSIC, or PAINTERLY toward the Developer's
## painterly reference (docs/art/style/painterly_concept_option3.png) for every building and prop:
## the village and farm buildings, the airfield's hangars and tower, the industrial district, the
## telegraph line, the landmarks (pylons, bridges, viaduct, dam, shrines and torii, the railway), the
## fences, the defences, the range's plywood targets, the rear base.
##
## PAINTERLY is a shader swap on the materials that are already there, so the meshes, the draw calls,
## collision, breakage and the network are all untouched:
## - the buildings' material (Props.building_material: shaders/building_pl.gdshader) and every
##   PropDetail.vc / flat material (shaders/prop_detail_pl.gdshader) are given their PAINTERLY twin
##   (the same source: building.gdshaderinc / prop_detail.gdshaderinc with #define PAINTERLY);
## - one shared hand-painted texture set (assets/props/painterly_props.png, a Texture2DArray: plaster,
##   shitami cedar, boards, corrugated sheet, concrete, vermilion shrine wood, kawara charcoal and blue,
##   rusty tin, thatch, painted steel, dressed stone; tools/style/make_props_textures.py from GPT's
##   sheets, calibrated to the reference) and a painted facade atlas (assets/buildings/facade_pl.png);
## - soft painted light: a softened terminator, the sun side warm, the shade cool;
## - no pop: the reach ends of these meshes (the buildings' far boxes at 9 km, fences, the telegraph
##   line, the landmarks' chunks) dissolve over a band inside their old range (a screen dither: no extra
##   draws), and a tier handing over to the next past 1 km (a group's buildings to their far box at
##   2.6 km, the pylons' near / far tiers) crossfades: both drawn over the band, the one coming in taking
##   exactly the pixels the one going out drops. The fade is set per node as instance uniforms (pl_c,
##   pl_fade; _ranges). CLASSIC puts the old ranges back. The 480 m close-up / plain swap stays a switch
##   (same silhouette; a crossfade there would cost draws in every village).
## Switching costs one walk of the props' nodes, once; nothing per frame.

const BUILDING_PL := "res://shaders/building_pl.gdshader"
const PROP_PL := "res://shaders/prop_detail_pl.gdshader"
const PL_TEX := "res://assets/props/painterly_props.png"
const FACADE_PL := "res://assets/buildings/facade_pl.png"
const FACADE := "res://assets/buildings/facade.png"

static var on := false
static var _shaders := {}  # path -> Shader


static func shader(path: String) -> Shader:
	if not _shaders.has(path):
		_shaders[path] = load(path)
	return _shaders[path]


## The dissolve band at a range boundary (m): wider further out, where the camera crosses it slower.
static func band(at: float) -> float:
	return clampf(at * 0.08, 30.0, 600.0)


## Give a building material its PAINTERLY (or CLASSIC) shader and textures.
static func style_building(m: ShaderMaterial, pl: bool) -> void:
	m.shader = shader(BUILDING_PL) if pl else shader("res://shaders/building.gdshader")
	m.set_shader_parameter("facade", load(FACADE_PL if pl else FACADE))
	if pl:
		m.set_shader_parameter("pl_tex", load(PL_TEX))


static func apply(pl: bool, props: Node) -> void:
	var was := on
	on = pl
	if not pl and props != null:
		_ranges(props, false)
	# (Props by path, not by name: naming it here pulled props.gd, and with it the Terrain autoload,
	# into everything that uses PropDetail, so the -s preview tools no longer compiled)
	for m in (load("res://scripts/props.gd") as GDScript).get("building_mats"):
		if is_instance_valid(m):
			style_building(m, pl)
	PropDetail.set_painterly(pl)
	if pl and props != null and not "--props-nofade" in OS.get_cmdline_user_args():
		_ranges(props, true)
	if was != pl:
		LogBatch.out("PROPS STYLE %s" % ("PAINTERLY" if pl else "CLASSIC"))


static func _ours(gi: GeometryInstance3D) -> bool:
	var m := gi.material_override
	if not (m is ShaderMaterial) or (m as ShaderMaterial).shader == null:
		return false
	var p := (m as ShaderMaterial).shader.resource_path
	return p.ends_with("building_pl.gdshader") or p.ends_with("prop_detail_pl.gdshader") \
		or p.ends_with("building.gdshader") or p.ends_with("prop_detail.gdshader")


## Tier boundaries nearer than this switch as before: the close-up and plain building meshes at 480 m
## share their silhouette (only balconies, gutters and aerials differ), and a crossfade there would
## draw both tiers of every group crossing it.
const CROSS_MIN := 1000.0


## Set (pl) or restore every props node's visibility range and dissolve. A boundary where one tier
## hands over to the next (an end that is also some node's begin) crossfades: both drawn over the band,
## each dithered out as the other comes in. A reach's last end fades out inside the old range (its
## draws unchanged).
static func _ranges(root: Node, pl: bool) -> void:
	zoom_reset()
	var nodes: Array[GeometryInstance3D] = []
	var begins := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is GeometryInstance3D):
			continue
		var gi := n as GeometryInstance3D
		if not gi.has_meta("pl_range"):
			if gi.visibility_range_begin <= 0.0 and gi.visibility_range_end <= 0.0:
				continue
			if not _ours(gi):
				continue
			gi.set_meta("pl_range", [gi.visibility_range_begin, gi.visibility_range_begin_margin, gi.visibility_range_end, gi.visibility_range_end_margin])
		nodes.append(gi)
		var b: float = gi.get_meta("pl_range")[0]
		if b > 0.0:
			begins[roundi(b)] = true
	for gi in nodes:
		var r: Array = gi.get_meta("pl_range")
		var b0: float = r[0]
		var e0: float = r[2]
		gi.visibility_range_begin = b0
		gi.visibility_range_begin_margin = r[1]
		gi.visibility_range_end = e0
		gi.visibility_range_end_margin = r[3]
		if not pl:
			if gi.has_meta(&"pl_fade_v"):
				gi.remove_meta(&"pl_fade_v")
			continue
		var fade := Vector4.ZERO
		if b0 >= CROSS_MIN:
			var hb := band(b0) * 0.5
			fade.x = b0 - hb
			fade.y = b0 + hb
			gi.visibility_range_begin = b0 - hb - 8.0
			gi.visibility_range_begin_margin = 0.0
		if e0 > 0.0:
			var he := band(e0) * 0.5
			if begins.has(roundi(e0)):
				if e0 >= CROSS_MIN:
					fade.z = e0 - he
					fade.w = e0 + he
					gi.visibility_range_end = e0 + he + 8.0
					gi.visibility_range_end_margin = 0.0
			else:
				fade.z = e0 - 2.0 * he
				fade.w = e0 - 4.0
		# (the engine measures the range from the node's AABB centre: the custom one if it has one)
		var box: AABB = gi.custom_aabb if gi.custom_aabb.size != Vector3.ZERO else gi.get_aabb()
		var c := box.get_center()
		gi.set_instance_shader_parameter(&"pl_c", Vector4(c.x, c.y, c.z, 0.0))
		gi.set_instance_shader_parameter(&"pl_fade", fade)
		gi.set_meta(&"pl_fade_v", fade)
	_zl_nodes = nodes
	_zl_on.resize(nodes.size())
	_zl_on.fill(0)



## THROUGH THE ZOOM (the Developer's playtest 2026-11-28 #6, "towns not loading when i zoom in quick enough": at x20 a town 2.5-3 km off
## was its far boxes, dithered half into the plain meshes, the tiers picked by the engine's range from the camera, blind to the zoom).
## While the zoom's up, a props node whose centre is in the zoom's frame has its view range (and its painterly crossfade) stretched
## by the zoom's power, up to ZL_MAX: it's drawn at the tier it would be at that near. Back as it was once it leaves the frame or the
## zoom closes. Visibility ranges are the node's own, so the main view draws those few at the nearer tier too while it lasts.
## ZL_STEP nodes are looked at a frame (round-robin); the first frame the zoom opens, all of them.
const ZL_MAX := 4.0
const ZL_STEP := 400
static var _zl_nodes: Array[GeometryInstance3D] = []
static var _zl_on := PackedByteArray()  # (lifted by this k: round(k * 10))
static var _zl_i := 0
static var _zl_was := false


static var _zl_off := "--no-zoom-lift" in OS.get_cmdline_user_args()  # (A/B: the old way)


static func zoom_tick(on: bool, mag: float, cam: Camera3D) -> void:
	if _zl_nodes.is_empty() or _zl_off:
		return
	if not on or cam == null:
		if _zl_was:
			zoom_reset()
		return
	var k := clampf(mag, 1.0, ZL_MAX)
	var kq := clampi(roundi(k * 10.0), 10, 255)
	var n := _zl_nodes.size()
	var cnt := n if not _zl_was else mini(ZL_STEP, n)
	_zl_was = true
	for j in cnt:
		_zl_i = (_zl_i + 1) % n
		var gi := _zl_nodes[_zl_i]
		if not is_instance_valid(gi):
			continue
		var box: AABB = gi.custom_aabb if gi.custom_aabb.size != Vector3.ZERO else gi.get_aabb()
		var want := kq if cam.is_position_in_frustum(gi.global_transform * box.get_center()) else 10
		if int(_zl_on[_zl_i]) == want or (want == 10 and _zl_on[_zl_i] == 0):
			continue
		_zl_set(gi, float(want) / 10.0)
		_zl_on[_zl_i] = want if want != 10 else 0


static func zoom_reset() -> void:
	_zl_was = false
	for i in _zl_nodes.size():
		if _zl_on[i] != 0 and is_instance_valid(_zl_nodes[i]):
			_zl_set(_zl_nodes[i], 1.0)
		_zl_on[i] = 0


static func _zl_set(gi: GeometryInstance3D, k: float) -> void:
	if not gi.has_meta(&"zl_base"):
		gi.set_meta(&"zl_base", [gi.visibility_range_begin, gi.visibility_range_begin_margin, gi.visibility_range_end, gi.visibility_range_end_margin])
	var b: Array = gi.get_meta(&"zl_base")
	gi.visibility_range_begin = float(b[0]) * k
	gi.visibility_range_begin_margin = float(b[1]) * k
	gi.visibility_range_end = float(b[2]) * k
	gi.visibility_range_end_margin = float(b[3]) * k
	if gi.has_meta(&"pl_fade_v"):
		gi.set_instance_shader_parameter(&"pl_fade", (gi.get_meta(&"pl_fade_v") as Vector4) * k)
	if k == 1.0:
		gi.remove_meta(&"zl_base")
