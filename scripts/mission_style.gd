class_name MissionStyle
extends Node3D
## MISSION STYLE (SETTINGS > GRAPHICS: CLASSIC / PAINTED; Game.GFX "mstyle"; --mstyle=classic|painted
## for a run): the Developer's GPT paint-over of our NOE frame (docs/art/style/mission_style_target_gpt.webp)
## and the chibi lounge's crisp pixel art, nudged into the sorties and translated to Japan.
## docs/graphics_overhaul.md section 5.
##
## PAINTED is six parts, each its own switch for tests (--mstyle-parts=horizon,clutter,ground,grade,
## light,material; default all):
##   horizon  a ring of distant forested ridgelines round the camera, beyond the drawn ground, hazed
##            into the fog's colour and dithered into bands (shaders/horizon.gdshader); one draw.
##   clutter  ground life near the camera, all placed on the GPU (shaders/clutter.gdshader): grass,
##            susuki, reeds and wildflower tufts, bushes (a few autumn-red and yellow), young cedars,
##            rocks, bamboo groves, rice-straw stacks and hasa drying racks in the harvested plots,
##            wayside shrines at the field corners, reflector posts along the main road, and in no
##            man's land burnt stumps, snapped trunks, tank traps and rubble. Dense near, thinning
##            and shrinking out by ~120-320 m (less at a shorter VEGETATION). From the zone map, the
##            field patchwork, the road, the front; never on the buildings, the hard props, the
##            landmarks, the lanes, the airfield or the water. Cosmetic: no collision, no network;
##            every machine places the same things (hashes of world cells).
##   ground   the terrain's painted path (terrain.gdshader, style_k.x): warmer palette, pixel-art
##            hue-shifted ramps in clusters, worn earth, wildflower specks up close, crisper crop
##            rows, and the war-torn band at the front (craters, churned mud, scorch).
##   grade    a warmer, richer colour grade on top of SKY / WEATHER FX's (Weather.set_tier calls grade()),
##            restrained bloom (the sky pass's glow, scaled), the fog and the sun as tuned.
##   light    soft, slightly stepped diffuse on the TSFs, vehicles, buildings and props: the ANIME LOOK's
##            banding post with no ink (AnimeLook level 3), a faint sky rim on the machines. Only while
##            ANIME LOOK is OFF (picked, that wins).
##   material hand-painted variation on the TSFs (shaders/mech.gdshader, style_mat): per-plate hue,
##            soft gradients down each face, warmer lit tops, a soft ambient occlusion under and low
##            down, contact shading near the ground. No geometry, animation or silhouette change.
## TUNING (F10 in a sortie: sliders, saved with the settings; --mstyle-tune=key:v,... for a run):
##   stylise (light + material strength), ao (occlusion + contact), sun (the light's strength on the
##   machines and the painted ground's light contrast), fog (x the view's fog), bloom (x the sky
##   pass's glow), grade (the painted grade's strength), ssao (Godot's SSAO, 0/1: the one costly
##   extra, off by default).
## CLASSIC: nothing built, the globals at zero, the ground shader on its old path: today's look and cost.

## Every cell of a kind's grid runs its vertex shader, drawn or not: the cells are as big as each
## kind's busiest ground allows (density x: its wants scaled up to match), the reach no longer than
## it reads.
const KINDS := [  # [kind (clutter.gdshader K_*), cell m, reach m, needs farmland, needs a front, density x]
	[0, 3.0, 110.0, false, false, 1.3],  # grass, susuki, reeds, wildflowers
	[1, 8.0, 200.0, false, false, 1.3],  # bushes
	[2, 16.0, 300.0, false, false, 1.75],  # young cedars
	[3, 12.0, 200.0, false, false, 1.8],  # rocks
	[4, 12.0, 190.0, false, false, 1.6],  # bamboo
	[5, 14.0, 220.0, true, false, 1.9],  # straw stacks, hasa racks
	[6, 40.0, 420.0, false, false, 1.0],  # reflector posts (cell: the spacing along the road)
	[7, 14.0, 220.0, false, true, 1.6],  # no man's land
	[8, 30.0, 260.0, true, false, 1.0],  # wayside shrines
]
const CLUTTER_LAYER := 1 << 4  # (layer 5: the main sensor and the chase view; the small sensors skip it)
const PARTS := ["horizon", "clutter", "ground", "grade", "light", "material"]
## The tuning: [default, min, max, step, label, hint].
const TUNE := {
	"stylise": [0.6, 0.0, 1.0, 0.05, "STYLISATION", "Soft stepped light and hand-painted panels on the machines."],
	"ao": [0.6, 0.0, 1.0, 0.05, "AMBIENT OCCLUSION", "Soft shade under and low on the machines; darkening near the ground."],
	"sun": [1.0, 0.5, 1.5, 0.05, "SUNLIGHT", "The sun's strength on the machines, the painted ground's light contrast."],
	"fog": [1.0, 0.0, 2.0, 0.05, "FOG", "x the view's distance fog (the weather's fog banks too)."],
	"bloom": [0.7, 0.0, 2.0, 0.05, "BLOOM", "x the glow on thrusters, lasers, blasts (SKY / WEATHER FX MEDIUM+)."],
	"grade": [1.0, 0.0, 2.0, 0.05, "COLOUR GRADE", "The painted grade's warmth and richness."],
	"ssao": [0.0, 0.0, 1.0, 1.0, "SSAO (COSTLY)", "Screen-space ambient occlusion on the machines and buildings. GPU cost."],
}

static var level := 0  # 0 CLASSIC, 1 PAINTED (what's showing)
static var parts := {"horizon": true, "clutter": true, "ground": true, "grade": true, "light": true, "material": true}
static var tune := {}  # key -> value (TUNE's defaults, the saved settings, --mstyle-tune)
static var _tune_arg := false
var anime: AnimeLook  # (main.gd's: PAINTED's soft light is its level 3)
var _user_anime := 0

var _env: Environment
var _tv
var _weather
var _cams: Array = []
var _built := false
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _mmis: Array[MultiMeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _mask: ImageTexture
var _far := 24000.0
var _veg := 1.0
var _haze_t := 0.0
var _has_front := false
var _front_pts: Array[Vector2] = []
var _near_front := true  # (the no man's land kind is drawn only within ~4 km of the front)
var _farm := false
var _envfx_ab := false


static func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mstyle-parts="):
			var want := Array(a.get_slice("=", 1).split(","))
			for k in PARTS:
				parts[k] = k in want


## The tuning: the defaults, the settings file's [mstyle] section, then --mstyle-tune (not saved).
static func load_tune() -> void:
	tune = {}
	for k in TUNE:
		tune[k] = float(TUNE[k][0])
	var cf := ConfigFile.new()
	if cf.load(Game._settings_file) == OK:
		for k in TUNE:
			tune[k] = clampf(float(cf.get_value("mstyle", k, tune[k])), float(TUNE[k][1]), float(TUNE[k][2]))
	_tune_arg = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mstyle-tune="):
			_tune_arg = true
			for kv in a.get_slice("=", 1).split(","):
				var k := kv.get_slice(":", 0)
				if TUNE.has(k):
					tune[k] = clampf(float(kv.get_slice(":", 1)), float(TUNE[k][1]), float(TUNE[k][2]))


static func save_tune() -> void:
	if _tune_arg:
		return
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	for k in tune:
		cf.set_value("mstyle", k, tune[k])
	cf.save(Game._settings_file)


static func t(k: String) -> float:
	if tune.is_empty():
		load_tune()
	return float(tune.get(k, TUNE[k][0]))


## The sun's strength on the machines (Weather: wherever it sets the sun's energy).
static func sun_k() -> float:
	return t("sun") if level > 0 else 1.0


## main.gd, once the world, the weather and the props are up.
func setup(env: Environment, tv, weather, cams: Array) -> void:
	_env = env
	_tv = tv
	_weather = weather
	_cams = cams
	_parse_args()
	load_tune()
	_cmp_args()
	_fd_args()
	process_mode = Node.PROCESS_MODE_ALWAYS  # (the --mstyle-cmp grabs run paused)
	var host := get_parent().get_parent() if get_parent() else null  # (main: the tuner sits over the whole screen)
	if host:
		host.add_child.call_deferred(StyleTuner.new())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mstyle-bench="):
			var v := a.get_slice("=", 1)
			_bench_step = maxf(float(v.get_slice(":", 0)), 1.0)
			_bench = Array(v.get_slice(":", 1).split(",")) if v.contains(":") else ["classic", "painted"]
			_vp_rid = get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	for c in cams:
		(c as Camera3D).cull_mask |= CLUTTER_LAYER


## The quality page (main.gd _apply_quality): the style, the view distance (the ring sits inside
## the far plane) and VEGETATION (how far the clutter reaches).
## `user_anime`: the ANIME LOOK page's level (that wins over PAINTED's soft light).
func apply(lvl: int, far: float, trees_far: float, user_anime := -1) -> void:
	_far = far
	_veg = clampf(trees_far / 3500.0, 0.55, 1.0)
	if user_anime >= 0:
		_user_anime = user_anime
	level = lvl
	if level > 0 and not _built:
		_build()
	_push()
	if _weather and _weather.has_method("set_tier"):
		_weather.set_tier(_weather.tier)  # (the grade, the bloom and the sun ride on the weather's)
	if level > 0:
		_env.fog_density *= t("fog")  # (main.gd set it fresh just before: no compounding)
	EnvFx.style_ssao = level > 0 and t("ssao") > 0.5
	EnvFx.apply(_env, _weather if _weather is Weather else null)  # (CONTACT SHADING / VOLUMETRIC HAZE: scripts/env_fx.gd)
	if not _envfx_ab and EnvFx.bench_wanted():  # (tests: --envfx-ab)
		_envfx_ab = true
		var b := EnvFx.Bench.new()
		b.env = _env
		b.weather = _weather if _weather is Weather else null
		add_child(b)
	if anime:
		var soft: bool = level > 0 and parts["light"] and t("stylise") > 0.01
		AnimeLook.painted_k = t("stylise") / 0.6  # (0.6, the default, is the level's own strength)
		var al := _user_anime if _user_anime > 0 else (3 if soft else 0)
		if al != anime.level:
			LogBatch.out("MSTYLE %s: ANIME LOOK level %d" % ["PAINTED" if level > 0 else "CLASSIC", al])
		anime.set_level(al)


func _exit_tree() -> void:
	for cfg in _bench_acc:
		var a: Array = _bench_acc[cfg]
		LogBatch.out("MSBENCH %s gpu %.3f ms frame %.3f ms (%d frames) draws %.0f prims %.0fk" % [cfg, a[0] / a[2], a[1] / a[2], a[2], a[3] / a[2], a[4] / a[2] / 1000.0])
	level = 0
	EnvFx.vfog = false
	ClutterMeshes._cache.clear()
	RenderingServer.global_shader_parameter_set(&"style_k", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"style_mat", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"style_tune", Vector4(1, 1, 1, 0))
	RenderingServer.global_shader_parameter_set(&"style_front_c", Vector4(0, -1, 0, 0))


## The grade, on top of the weather's (Weather.set_tier, after it set its own). tier 0: the old
## linear look, so only a gentle saturation lift.
static func grade(env: Environment, tier: int) -> void:
	if level == 0 or not parts["grade"]:
		return
	var gk := t("grade")
	if tier == 0:
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.0 + 0.12 * gk
		env.adjustment_contrast = 1.0 + 0.03 * gk
		env.adjustment_brightness = 1.0
		return
	env.adjustment_saturation *= 1.0 + 0.14 * gk
	env.adjustment_contrast *= 1.0 + 0.03 * gk
	env.glow_intensity *= t("bloom")  # (restrained by default: the painted look wants soft lights, not halos)
	env.glow_hdr_threshold = lerpf(1.15, 0.95, clampf(t("bloom"), 0.0, 1.0))
	var gt := env.adjustment_color_correction as GradientTexture1D
	if gt and gt.gradient:
		var g := gt.gradient.duplicate() as Gradient
		var warm := [Color(0.9, 0.95, 1.2), Color(1.04, 1.0, 0.92), Color(1.03, 0.99, 0.9)]  # cool shadows, warm mids and lights
		for i in mini(g.get_point_count(), 3):
			var c := g.get_color(i)
			var w: Color = Color(1, 1, 1).lerp(warm[i], clampf(gk, 0.0, 2.0))
			g.set_color(i, Color(c.r * w.r, c.g * w.g, c.b * w.b))
		var t2 := GradientTexture1D.new()
		t2.gradient = g
		t2.width = 128
		env.adjustment_color_correction = t2


func _push() -> void:
	var on := level > 0
	RenderingServer.global_shader_parameter_set(&"style_k", Vector4(1.0 if on and parts["ground"] else 0.0, 1.0 if on else 0.0, _veg, 1.0 if on else 0.0))
	var mat: bool = on and parts["material"]
	RenderingServer.global_shader_parameter_set(&"style_mat", Vector4(t("stylise") if mat else 0.0, t("ao") if mat else 0.0, t("ao") if mat else 0.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"style_tune", Vector4(t("sun") if on else 1.0, t("fog"), t("grade"), t("stylise")))
	if _ring:
		var sky_owns_ring := Terrain.zone == "ashfall" and int(Game.gfx("skystyle")) > 0
		_ring.visible = on and parts["horizon"] and not sky_owns_ring
		_ring_mat.set_shader_parameter("radius", clampf(_far * 0.9, 6000.0, 21500.0))
	for i in _mmis.size():
		var spec: Array = KINDS[i]
		var mmi := _mmis[i]
		var show: bool = on and parts["clutter"] and (not spec[3] or _farm) and (not spec[4] or (_has_front and _near_front)) and (_only.is_empty() or int(spec[0]) in _only)
		mmi.visible = show
		if not show:
			continue
		var reach := float(spec[2]) * _veg
		var w := int(spec[0]) == 6
		var n := (2 * int(ceil(reach / float(spec[1]))) + 1)
		var count := n * 2 if w else n * n
		if mmi.multimesh.instance_count != count:
			mmi.multimesh.instance_count = count
		_mats[i].set_shader_parameter("grid", n)
		_mats[i].set_shader_parameter("reach", reach)
	_haze_t = 0.0


## Tests: --mstyle-bench=SECS[:cfg,cfg...] cycles the configs live, SECS each (after 6 s to settle),
## round and round until the run ends, and then prints the world view's GPU time and the frame time for each: "MSBENCH <cfg> gpu <ms> frame
## <ms> (<n> frames)". A cfg: classic, painted, or painted-<part> (painted without that part);
## ground_classic / ground_painterly (GROUND, MISSION STYLE CLASSIC); trees_classic / trees_painterly (TREES);
## fields_on / fields_off (GROUND PAINTERLY's FARM FIELDS and their items, the rest as set); front_on /
## front_off / front_ground / front_items (THE FRONT: the band and its war items, or one half); gwash_on /
## gwash_off (GROUND WASH: the units' dust, the contact shadows, the rush); speedfx_off / _subtle / _strong;
## crowd_off / crowd_on / crowd_<k> (the BETA's CROWD LOD: fixed x1, automatic, a fixed factor).
var _bench: Array = []
var _bench_step := 0.0
var _bench_t := -6.0
var _bench_i := -1
var _bench_acc := {}  # cfg -> [gpu sum, frame sum, n]
var _vp_rid := RID()
var _only: Array = []


func _bench_tick(dt: float) -> void:
	_bench_t += dt
	if _bench_t < 0.0:
		return
	var i := int(_bench_t / _bench_step)
	var cfg: String = _bench[i % _bench.size()]
	if i != _bench_i:
		_bench_i = i
		for k in PARTS:
			parts[k] = not cfg.ends_with("-" + k)
		tune["ssao"] = 1.0 if cfg.ends_with("_ssao") else 0.0  # (painted_ssao: with SSAO)
		cfg = cfg.trim_suffix("_ssao")
		_only = []  # (painted+k0k3: only those clutter kinds)
		if cfg.contains("+k"):
			for t in cfg.get_slice("+", 1).split("k", false):
				_only.append(int(t))
		if cfg.begins_with("trees_"):  # (trees_classic / trees_painterly: TREES, the rest as set)
			if Game.props:
				Game.props.set_tree_style(1 if cfg == "trees_painterly" else 0)
			return
		if cfg.begins_with("props_"):  # (props_classic / props_painterly: PROPS STYLE, CLASSIC style)
			for n in (Game.world_root.get_children() if Game.world_root else []):
				if n is Props:
					PropsStyle.apply(cfg == "props_painterly", n)
			apply(0, _far, _veg * 3500.0)
			return
		if cfg.begins_with("relief_"):  # (relief_on / relief_off: GROUND PAINTERLY's relief, the rest as set)
			_tv.set_relief(cfg == "relief_on")
			return
		if cfg.begins_with("gdetail_"):  # (gdetail_on / gdetail_off: GROUND DETAIL, the rest as set)
			GroundDetail.apply(Game.props, cfg == "gdetail_on")
			return
		if cfg.begins_with("ground_"):  # (ground_classic / ground_painterly: GROUND, CLASSIC style)
			_tv.set_ground(1 if cfg == "ground_painterly" else 0)
			apply(0, _far, _veg * 3500.0)
			return
		if cfg.begins_with("fields_"):  # (fields_on / fields_off: GROUND PAINTERLY's FARM FIELDS, the rest as set)
			_tv.set_fields(cfg == "fields_on")
			return
		if cfg.begins_with("front_"):  # (front_on / front_off: THE FRONT, its band and war items, the rest as set)
			_tv.set_front(cfg in ["front_on", "front_ground"])  # (front_ground / front_items: one half alone)
			GroundDetail.set_front(cfg in ["front_on", "front_items"])
			return
		if cfg.begins_with("gwash_"):  # (gwash_on / gwash_off: GROUND WASH, the contact shadows and the rush)
			_gwash(cfg == "gwash_on")
			return
		if cfg.begins_with("speedfx_"):  # (speedfx_off / _subtle / _strong: SPEED FX)
			Game.gfx_sel["speedfx"] = cfg.trim_prefix("speedfx_")
			Game.quality_changed.emit()
			return
		if cfg.begins_with("crowd_"):  # (crowd_off / crowd_on / crowd_<k>: the BETA's CROWD LOD, Swarm.crowd_set)
			if Game.swarm:
				Game.swarm.crowd_set("auto" if cfg == "crowd_on" else cfg.trim_prefix("crowd_"))
			return
		apply(0 if cfg == "classic" else 1, _far, _veg * 3500.0)
		return
	if fmod(_bench_t, _bench_step) < 0.5:
		return  # (let the switch settle)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	if not _bench_acc.has(cfg):
		_bench_acc[cfg] = [0.0, 0.0, 0, 0.0, 0.0]
	var a: Array = _bench_acc[cfg]
	a[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	a[0] += gpu
	a[1] += dt * 1000.0
	a[2] += 1
	a[3] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	a[4] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)


## Tests: --mstyle-cmp=DIR:T[,T...][:cfg+cfg...] at each time (s, from the start) the game is paused
## and the whole screen grabbed in each config (default classic+painted; also painted_light for
## PAINTED + ANIME LIGHT; ground_classic / ground_painterly: GROUND), so A and B are the same frozen moment: DIR/mstyle_<T>_<cfg>.png.
var _cmp_dir := ""
var _cmp_times: Array = []
var _cmp_cfgs: Array = ["classic", "painted"]
var _cmp_t := 0.0


func _cmp_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mstyle-cmp="):
			var parts_ := a.get_slice("=", 1).split(":")
			# (a Windows drive letter: C:/...)
			var i := 0
			_cmp_dir = parts_[0]
			if parts_[0].length() == 1 and parts_.size() > 1:
				_cmp_dir = parts_[0] + ":" + parts_[1]
				i = 1
			for s in parts_[i + 1].split(","):
				_cmp_times.append(float(s))
			if parts_.size() > i + 2:
				_cmp_cfgs = Array(parts_[i + 2].split("+"))
			DirAccess.make_dir_recursive_absolute(_cmp_dir)
	if DisplayServer.get_name() == "headless":
		_cmp_times.clear()


func _grab(t: float) -> void:
	var was: Dictionary = Game.gfx_sel.duplicate()
	get_tree().paused = true
	var ts := Engine.time_scale
	Engine.time_scale = 0.0
	if _cmp_cfgs.any(func(c: String) -> bool: return c.contains("~")):
		var names: Array = []
		for root in [Game.world_root, get_parent()]:
			for n in (root.get_children() if root else []):
				names.append("%s(%s)" % [n.name, n.get_script().get_global_name() if n.get_script() else n.get_class()])
		LogBatch.out("MSTYLE CMP world nodes: %s" % ", ".join(names))
	for cfg0: String in _cmp_cfgs:
		# (cfg~Swarm~Allies: that config with those world nodes hidden, by class or node name: hunting
		# which system draws something, e.g. the white orbs)
		var hide := Array(cfg0.split("~")).slice(1)
		var cfg := cfg0.get_slice("~", 0)
		var hidden: Array[Node3D] = []
		for root in [Game.world_root, get_parent()]:
			for n in (root.get_children() if root else []):
				var cls: String = n.get_script().get_global_name() if n.get_script() else n.get_class()
				if n is Node3D and (n.name in hide or cls in hide) and (n as Node3D).visible:
					(n as Node3D).visible = false
					hidden.append(n)
		if cfg in Game.LOOKS:  # (original / overhaul: the LOOK switch, live)
			Game._set_look(cfg)
		elif cfg.begins_with("trees_"):  # (trees_classic / trees_painterly: TREES, the rest as set)
			Game.gfx_sel["treestyle"] = cfg.trim_prefix("trees_")
		elif cfg.begins_with("ground_"):  # (ground_classic / ground_painterly: GROUND, the rest as set)
			Game.gfx_sel["ground"] = cfg.trim_prefix("ground_")
		elif cfg.begins_with("fields_"):  # (fields_on / fields_off: GROUND PAINTERLY's FARM FIELDS)
			_tv.set_fields(cfg == "fields_on")
		elif cfg.begins_with("front_"):  # (front_on / front_off: THE FRONT, its band and war items)
			_tv.set_front(cfg in ["front_on", "front_ground"])  # (front_ground / front_items: one half alone)
			GroundDetail.set_front(cfg in ["front_on", "front_items"])
		elif cfg.begins_with("gwash_"):  # (gwash_on / gwash_off: GROUND WASH, contact shadows, the rush)
			_gwash(cfg == "gwash_on")
		elif cfg.begins_with("speedfx_"):  # (speedfx_off / _subtle / _strong: SPEED FX)
			Game.gfx_sel["speedfx"] = cfg.trim_prefix("speedfx_")
		elif cfg.begins_with("relief_"):  # (relief_on / relief_off: GROUND PAINTERLY's relief)
			_tv.set_relief(cfg == "relief_on")
		elif cfg.begins_with("gdetail_"):  # (gdetail_on / gdetail_off: GROUND DETAIL)
			Game.gfx_sel["grounddetail"] = cfg.trim_prefix("gdetail_")
		elif cfg.begins_with("props_"):  # (props_classic / props_painterly: PROPS STYLE, the rest as set)
			Game.gfx_sel["propstyle"] = cfg.trim_prefix("props_")
		else:
			Game.gfx_sel["mstyle"] = "classic" if cfg == "classic" else "painted"
			Game.gfx_sel["anime"] = "light" if cfg.ends_with("_light") else "off"
		Game.quality_changed.emit()
		for f in (90 if cfg.begins_with("props_") else 6):  # (swapped shaders compile; a few frames to settle; the buildings' painterly shader is big: it compiles in the background)
			await RenderingServer.frame_post_draw
		var img := get_tree().root.get_texture().get_image()
		var tn := ("%05.1f" % t) if absf(t * 10.0 - roundf(t * 10.0)) < 0.001 else ("%07.3f" % t)  # (frame strips: 8.017 ...)
		var path := "%s/mstyle_%s_%s.png" % [_cmp_dir, tn, cfg0.replace("~", "-")]
		img.save_png(path)
		LogBatch.out("MSTYLE CMP %s" % path)
		for n in hidden:
			n.visible = true
	Game.gfx_sel = was
	Game.quality_changed.emit()
	Engine.time_scale = ts
	get_tree().paused = false


## GROUND WASH on / off live (gwash_on / gwash_off): SpeedFx's GroundWash, wherever it is.
func _gwash(on: bool) -> void:
	for n in get_tree().get_nodes_in_group(&"ground_wash"):
		(n as GroundWash).set_enabled(on)
	if get_tree().get_nodes_in_group(&"ground_wash").is_empty():
		GroundWash.enabled = on


## A test: --frame-dump=DIR:T0:T1 every frame from T0 to T1 s (from the start, as --mstyle-cmp) saved as DIR/f_00000.jpg, for a clip
## (run with --fixed-fps 60: every frame 1/60 s of game time however long it takes to draw and save; ffmpeg -framerate 60 makes it a video)
var _fd_dir := ""
var _fd_t0 := 0.0
var _fd_t1 := 0.0
var _fd_t := 0.0
var _fd_n := 0


func _fd_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--frame-dump="):
			var v := a.get_slice("=", 1).rsplit(":", true, 2)
			if v.size() == 3:
				_fd_dir = v[0]
				_fd_t0 = float(v[1])
				_fd_t1 = float(v[2])
				DirAccess.make_dir_recursive_absolute(_fd_dir)


func _fd_tick(dt: float) -> void:
	_fd_t += dt
	if _fd_t < _fd_t0:
		return
	if _fd_t > _fd_t1:
		if _fd_n >= 0:
			LogBatch.out("FRAME DUMP %d frames -> %s" % [_fd_n, _fd_dir])
			_fd_n = -1
		return
	if _fd_n < 0:
		return
	get_tree().root.get_texture().get_image().save_jpg("%s/f_%05d.jpg" % [_fd_dir, _fd_n], 0.95)
	_fd_n += 1


func _process(dt: float) -> void:
	if _fd_dir != "" and not get_tree().paused:
		_fd_tick(dt)
	if not _cmp_times.is_empty() and not get_tree().paused:
		_cmp_t += dt
		if _cmp_t >= float(_cmp_times[0]):
			_grab(float(_cmp_times.pop_front()))
	if _bench_step > 0.0:
		_bench_tick(dt)
	if level == 0 or not _built:
		return
	_haze_t -= dt
	if _haze_t > 0.0:
		return
	_haze_t = 0.5  # (the weather's fog colour drifts with the ash near the front)
	if _has_front:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var w := cam.global_position + Game.origin
			var q := Vector2(w.x, w.z)
			var best := INF
			for i in _front_pts.size():
				var b: Vector2 = _front_pts[mini(i + 1, _front_pts.size() - 1)]
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, _front_pts[i], b)))
			var near := best < 4000.0
			if near != _near_front:
				_near_front = near
				_push()
	if not _ring.visible:
		return
	_ring_mat.set_shader_parameter("haze_col", _env.fog_light_color)
	_ring_mat.set_shader_parameter("fog_density", _env.fog_density)
	var fog := float(_weather.fog) if _weather else 0.0
	var rain := float(_weather.rain) if _weather else 0.0
	_ring_mat.set_shader_parameter("haze_k", 1.0 + 2.5 * fog + 1.2 * rain)


## Weather.apply -> TerrainView.set_look -> here: the sun, the light's tint, the wet.
func set_look(sun_dir: Vector3, tint: Color, wet: float) -> void:
	for m in _mats:
		m.set_shader_parameter("sun_dir", sun_dir)
		m.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("wet", wet)
	if _ring_mat:
		_ring_mat.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))


func _build() -> void:
	_built = true
	var t0 := Time.get_ticks_msec()
	_front()
	_farm = not Terrain.zone_data.is_empty()
	_make_mask()
	_make_ring()
	var atlas := load("res://assets/props/clutter_atlas.png") as Texture2D
	var shader := load("res://shaders/clutter.gdshader") as Shader
	var zd: Dictionary = Terrain.zone_data
	for spec in KINDS:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("kind", int(spec[0]))
		m.set_shader_parameter("cell", float(spec[1]))
		m.set_shader_parameter("k_density", float(spec[5]))
		m.set_shader_parameter("atlas", atlas)
		if Terrain.has_sea():
			m.set_shader_parameter("sea_level", Terrain.sea_level)
		if zd.has("road_z"):
			m.set_shader_parameter("road_z", Vector2(float(zd["road_z"][0]), float(zd["road_z"][1])))
		if zd.has("base"):
			var rw: Dictionary = zd["base"]["runway"]
			m.set_shader_parameter("runway", Vector4(float(rw["x"]), float(rw["z0"]), float(rw["z1"]), float(rw["half_width"])))
			var ap: Array = zd["base"]["apron"]
			m.set_shader_parameter("apron", Vector4(float(ap[0]), float(ap[1]), float(ap[2]), float(ap[3])))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ClutterMeshes.mesh(int(spec[0]))
		mm.instance_count = 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-1.0e6, -1.0e5, -1.0e6), Vector3(2.0e6, 2.0e5, 2.0e6))  # (placed in its shader round the camera)
		mmi.layers = CLUTTER_LAYER
		mmi.name = "Clutter%d" % int(spec[0])
		add_child(mmi)
		_mmis.append(mmi)
		_mats.append(m)
	if _tv and _tv.has_method("add_style_look"):
		_tv.add_style_look(self)
	var vc: Array = []
	for spec in KINDS:
		vc.append(ClutterMeshes.mesh(int(spec[0])).surface_get_array_len(0))
	LogBatch.out("MSTYLE built in %d ms (front %s, farmland %s), clutter verts per kind %s" % [Time.get_ticks_msec() - t0, _has_front, _farm, vc])


## The zone's front line for the war-torn band (the same table the sorties and the weather use).
func _front() -> void:
	_has_front = false
	var c := Vector4(0, -1, 0, 0)
	if Terrain.zone != "" and Terrain.zone != Terrain.DEFAULT_ZONE:
		var fr: Dictionary = SortieGen.roles(Terrain.zone).get("front", {})
		var pts: Array = []
		for p in fr.get("line", []):
			pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.is_empty() and fr.has("c"):
			pts.append(Vector2(float(fr["c"][0]), float(fr["c"][1])))
		if pts.size() > 4:
			var keep: Array = []
			for i in 4:
				keep.append(pts[roundi(i * (pts.size() - 1) / 3.0)])
			pts = keep
		var fd = fr.get("front_dir", null)
		if not pts.is_empty() and fd is Array and fd.size() == 2:
			var dir := Vector2(float(fd[0]), float(fd[1])).normalized()
			var n := pts.size()
			_front_pts.clear()
			for p in pts:
				_front_pts.append(p)
			while pts.size() < 4:
				pts.append(pts[pts.size() - 1])
			c = Vector4(dir.x, dir.y, n, 0.0)
			RenderingServer.global_shader_parameter_set(&"style_front_a", Vector4(pts[0].x, pts[0].y, pts[1].x, pts[1].y))
			RenderingServer.global_shader_parameter_set(&"style_front_b", Vector4(pts[2].x, pts[2].y, pts[3].x, pts[3].y))
			_has_front = true
	RenderingServer.global_shader_parameter_set(&"style_front_c", c)


## The clutter's keep-out (16 m cells over the map): the buildings, the hard props, the
## landmarks' boxes, the railway, the lanes off the main road.
func _make_mask() -> void:
	const N := 2048
	const K := N / 32000.0
	var img := Image.create(N, N, false, Image.FORMAT_L8)
	var white := Color(1, 1, 1)
	var p = Game.props
	var box := func(x0: float, z0: float, x1: float, z1: float) -> void:
		var a := Vector2i(floori((x0 + 16000.0) * K), floori((z0 + 16000.0) * K))
		var b := Vector2i(ceili((x1 + 16000.0) * K), ceili((z1 + 16000.0) * K))
		img.fill_rect(Rect2i(a, (b - a).max(Vector2i.ONE)), white)
	var line := func(pts: PackedVector2Array, hw: float) -> void:
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var n := maxi(1, ceili(a.distance_to(b) / 8.0))
			for s in n + 1:
				var q := a.lerp(b, float(s) / n)
				box.call(q.x - hw, q.y - hw, q.x + hw, q.y + hw)
	if p:
		for s: AABB in p.solids:
			box.call(s.position.x - 5.0, s.position.z - 5.0, s.end.x + 5.0, s.end.z + 5.0)
		for id in p.tree_solids.size():
			if p.prop_kind[id] >= Props.KIND_FIRST_BUILDING:
				var s: AABB = p.tree_solids[id]
				box.call(s.position.x - 4.0, s.position.z - 4.0, s.end.x + 4.0, s.end.z + 4.0)
		var lm = p.landmarks
		if lm:
			for i in lm._ob_c.size():
				var c: Vector3 = lm._ob_c[i]
				var h: Vector3 = lm._ob_h[i]
				var r := Vector2(h.x, h.z).length() + 4.0
				box.call(c.x - r, c.z - r, c.x + r, c.z + r)
			line.call(lm.built["rail"], 10.0)
			for rd in lm.roads:
				if not rd.get("main", false):
					line.call(rd["pts"], float(rd["hw"]) + 3.0)
	_mask = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set(&"style_mask", _mask)


## The distant ridgelines: three rings (near, forested and dark; far, blue and tall) and an apron.
## Seeded per zone; low and flat toward the sea.
func _make_ring() -> void:
	if Terrain.zone == "ashfall":
		_ring = load("res://scripts/ashfall_horizon.gd").create(_env)
		_ring_mat = _ring.material_override as ShaderMaterial
		add_child(_ring)
		return
	var seg := 360
	var noise := FastNoiseLite.new()
	noise.seed = hash(Terrain.zone) % 10000
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 4
	noise.frequency = 1.0
	var fine := FastNoiseLite.new()
	fine.seed = noise.seed + 7
	fine.frequency = 1.0
	# The base: the low ground round the map's edge; the sea's bearings (no mountains out there).
	var lows: Array = []
	var sea := PackedFloat32Array()
	sea.resize(seg)
	for i in seg:
		var a := TAU * i / seg
		var q := Vector2(sin(a), -cos(a)) * 14500.0
		var h := Terrain.height(q.x, q.y)
		lows.append(h)
		sea[i] = 1.0 if Terrain.has_sea() and h < Terrain.sea_level + 2.0 else 0.0
	# A zone's open sea ("horizon_sea": [[from, to], ...] bearings in degrees, 0 north (-z), 90 east; THE SEAWALL's bay,
	# the Developer 2026-11-04: "no mountains if its looking out on the ocean"): no ridges, no sliver, no apron there.
	var open_sea: Array = Terrain.zone_data.get("horizon_sea", [])
	for i in seg:
		var deg := fposmod(360.0 * i / seg + 180.0, 360.0) - 180.0
		for r in open_sea:
			if deg >= float(r[0]) and deg <= float(r[1]):
				sea[i] = 1.0
	lows.sort()
	var base := float(lows[lows.size() / 5]) - 30.0
	# Smooth the sea mask so the ridges taper down to the coast.
	var sea_s := PackedFloat32Array()
	sea_s.resize(seg)
	for i in seg:
		var acc := 0.0
		for o in range(-12, 13):
			acc += sea[posmod(i + o, seg)]
		sea_s[i] = acc / 25.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sun := Vector2(0.55, 0.35).normalized()  # (roughly toward the default sun: the lit flanks)
	# [share of the radius, height lo, height hi (shares), noise scale, fine teeth, ridge index]
	var layers := [[0.80, 0.012, 0.045, 2.2, 0.004, 0.0], [0.9, 0.02, 0.07, 1.6, 0.0018, 1.0], [1.0, 0.03, 0.1, 1.1, 0.0, 2.0]]
	for L in layers:
		var r: float = L[0]
		var prev := Vector3.ZERO
		var prev_lit := 0.0
		var pts: Array = []
		for i in seg + 1:
			var a := TAU * (i % seg) / seg
			var d := Vector2(sin(a), -cos(a))
			var nz := noise.get_noise_2d(d.x * float(L[3]) + float(L[5]) * 9.0, d.y * float(L[3]))
			var hh := lerpf(float(L[1]), float(L[2]), clampf(nz * 0.5 + 0.5, 0.0, 1.0) ** 1.6)
			hh += float(L[4]) * fine.get_noise_2d(d.x * 90.0, d.y * 90.0 + float(L[5]) * 3.0)  # (tree-line teeth on the near ridge)
			hh *= 1.0 - (1.0 if not open_sea.is_empty() else 0.92) * sea_s[i % seg]
			pts.append(Vector3(d.x * r, maxf(hh, 0.002), d.y * r))
		for i in seg:
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[i + 1]
			if not open_sea.is_empty() and sea_s[i] > 0.98 and sea_s[(i + 1) % seg] > 0.98:
				continue  # (the open sea: nothing out there)
			# The flank's light: the ring's side toward the sun is lit (smooth round the ring: no stripes).
			var mid := Vector2(p0.x + p1.x, p0.z + p1.z).normalized()
			var lit := clampf(0.5 - 0.5 * mid.dot(sun), 0.0, 1.0)
			var lo0 := Vector3(p0.x, -0.01, p0.z)
			var lo1 := Vector3(p1.x, -0.01, p1.z)
			_rv(st, lo0, float(L[5]), 0.0, lit)
			_rv(st, p0, float(L[5]), 1.0, lit)
			_rv(st, p1, float(L[5]), 1.0, lit)
			_rv(st, lo0, float(L[5]), 0.0, lit)
			_rv(st, p1, float(L[5]), 1.0, lit)
			_rv(st, lo1, float(L[5]), 0.0, lit)
	# The apron: flat hazy land from inside the drawn ground's edge out to the near ridge.
	var ap := 64
	for i in ap:
		var a0 := TAU * i / ap
		var a1 := TAU * (i + 1) / ap
		if not open_sea.is_empty() and sea_s[int(seg * (i + 0.5) / ap) % seg] > 0.5:
			continue
		var i0 := Vector3(sin(a0) * 0.5, 0.0, -cos(a0) * 0.5)
		var i1 := Vector3(sin(a1) * 0.5, 0.0, -cos(a1) * 0.5)
		var o0 := Vector3(sin(a0) * 0.81, 0.0, -cos(a0) * 0.81)
		var o1 := Vector3(sin(a1) * 0.81, 0.0, -cos(a1) * 0.81)
		for v in [i0, o0, o1, i0, o1, i1]:
			_rv(st, v, 3.0, 0.0, 0.5)
	_ring = MeshInstance3D.new()
	_ring.mesh = st.commit()
	_ring.name = "HorizonRing"
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = load("res://shaders/horizon.gdshader")
	_ring_mat.set_shader_parameter("base_y", base)
	_ring_mat.set_shader_parameter("haze_col", _env.fog_light_color if _env else Color(0.64, 0.67, 0.7))
	var hc: Dictionary = Terrain.zone_data.get("horizon", {})  # (a zone's own ridgeline colours: THE HIVE's barren dust)
	for k in hc:
		if hc[k] is Array:
			_ring_mat.set_shader_parameter(k, Color(float(hc[k][0]), float(hc[k][1]), float(hc[k][2])))
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.custom_aabb = AABB(Vector3(-1.0e6, -1.0e5, -1.0e6), Vector3(2.0e6, 2.0e5, 2.0e6))
	add_child(_ring)


func _rv(st: SurfaceTool, v: Vector3, layer: float, up: float, lit: float) -> void:
	st.set_color(Color(lit, 0, 0))
	st.set_uv(Vector2(layer, up))
	st.add_vertex(v)
