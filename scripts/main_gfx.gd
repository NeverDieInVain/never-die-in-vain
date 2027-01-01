extends "res://scripts/main_prof.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 3 of 9: graphics wiring: _apply_quality, the environment
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.



## In the mission's build (_ready, before it's done): the network link serviced between the slow parts of a
## stage (Net.service_link: the longest build stage, the ground detail and farm fields, ran ~3 s unserviced).
## (_building, not is_node_ready(): that is already true inside _ready itself, so the link went unserviced here)
func _build_link() -> void:
	if _building:
		Net.service_link()


## _apply_quality's parts while the mission builds (the LOAD DETAIL line); nothing after.
func _qsub(label: String) -> void:
	if _building:
		LoadingScreen.sub(label)


var _world_sr


func _update_sr_detail() -> void:
	if not is_instance_valid(world_vp):
		return
	var id := Game.gfx_pick("res")
	var sharpness := Game.Upscale.sharpness(id, int(Game.gfx("srsharp")))
	var strength := sharpness * 0.01
	var vendor := Game.Upscale.family(id) in ["dlss", "fsr31"] and not Game.vr_on and not world_vp.use_xr
	var custom := ClassDB.class_has_method("RenderingDevice", "world_temporal_sr_set_detail")
	# The vendor resolve uses a world-only tonemap filter on either renderer.
	# Avoid a second sharpen pass if Godot's FSR 2 takes over during a failure.
	if custom:
		var target := RenderingServer.viewport_get_render_target(world_vp.get_viewport_rid()) if vendor else RID()
		ClassDB.class_call_static("RenderingDevice", "world_temporal_sr_set_detail", target, strength if vendor else 0.0)
	world_vp.fsr_sharpness = 2.0 if vendor and custom else (2.0 * (1.0 - strength) if Game.Upscale.family(id) != "" else 0.2)
	if is_instance_valid(_world_sr):
		_world_sr.update_detail(sharpness)


func _apply_quality() -> void:
	var win := UiScale.win_px(self)
	var res: Dictionary = Game.gfx("res")
	if not Game.sr_detail_changed.is_connected(_update_sr_detail):
		Game.sr_detail_changed.connect(_update_sr_detail)
	var aa: Dictionary = Game.gfx("aa")
	if (int(res.get("fsr", 0)) == 2 or bool(aa.get("taa", false))) and preload("res://scripts/shader_notice.gd").hold(self, _building):
		return  # Keep drawing the previous mode until background compilation finishes.
	var scale := float(res["scale"])
	var size: Vector2i = res["size"]
	if scale > 0.0 and win.y > 0:
		var h := clampi(roundi(win.y * scale), mini(int(res.get("min_h", 720)), win.y), win.y)
		size = Vector2i(roundi(h * float(win.x) / win.y), h)
	elif res.has("div_h") and win.y > 0:
		# POTATO: the window divided by a whole number (the height nearest div_h): every world pixel the same
		# size on screen (1080p: 480x270 at 4x, 720p: 427x240 at 3x, 768p: 456x256 at 3x).
		var n := maxi(1, roundi(win.y / float(res["div_h"])))
		size = Vector2i(ceili(win.x / float(n)), ceili(win.y / float(n)))
	# (an FSR choice: the world view at the window's size, drawn inside at s3d of it and upscaled by FSR 1 / FSR 2;
	# FSR 2 is its own temporal anti-aliasing: ANTI-ALIASING's MSAA and TAA stand aside. docs/shots/image_quality)
	var fsr := int(res.get("fsr", 0))
	if fsr > 0 and win.y > 0:
		size = win
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--world-res="):  # (perf tests: the world view at a big screen's size, e.g. 2560x1440, in a small window)
			size = Vector2i(int(a.substr(12).get_slice("x", 0)), int(a.substr(12).get_slice("x", 1)))
	if Game.gfx_pick("res").ends_with("auto"):
		var resolved := Game.Upscale.effective(Game.gfx_pick("res"), size)
		for c in Game.GFX["res"]["choices"]:
			if c[0] == resolved:
				res = c[2]
				break
	if _world_sr != null:
		_world_sr.release_world()
	world_vp.size = size
	if cockpit.vr != null:
		cockpit.vr.world_size = size  # (VR: the same number of pixels, in the headset's shape while in the seat: VrRig._fit_world)
	world_vp.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2][fsr]
	world_vp.scaling_3d_scale = float(res.get("s3d", 1.0))
	_update_sr_detail()
	world_vp.msaa_3d = Viewport.MSAA_DISABLED if fsr == 2 else aa["msaa"]
	world_vp.use_taa = bool(aa.get("taa", false)) and fsr != 2
	RadarPlot.motion = fsr == 2 or world_vp.use_taa  # (after the two above: the renderer takes them in this order, so the radar's next send already knows)
	world_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if fsr == 2 else int(aa.get("ssaa", Viewport.SCREEN_SPACE_AA_FXAA if aa["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED))
	# the cockpit's own frame and screens' edges (TAA, SMAA and FSR 2 are the world view's: the cockpit keeps MSAA 2x)
	get_viewport().msaa_3d = Viewport.MSAA_2X if fsr == 2 else int(aa.get("ck_msaa", aa["msaa"]))
	if res.has("dlss") or res.has("fsr31"):
		if _world_sr == null:
			_world_sr = preload("res://scripts/world_sr.gd").new()
			add_child(_world_sr)
		var provider := "fsr31" if res.has("fsr31") else "dlss"
		_world_sr.apply_to(world_vp, cockpit.vr != null, int(res[provider]), provider)
	var smooth: bool = res["smooth"]
	chase_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth else CanvasItem.TEXTURE_FILTER_NEAREST
	cockpit.set_smooth(smooth)
	var scr: Dictionary = Game.gfx("screens")
	var k := float(scr["k"])
	for i in sensor_vps.size():
		(sensor_vps[i] as SubViewport).size = Vector2i((Vector2(SIDE_RES if i < 2 else CHIN_RES) * k).round())
	cockpit.side_hz = float(scr["hz"])
	cockpit.fov_base = float(Game.gfx("fov"))
	cockpit.set_look(int(Game.gfx("screenlook")))
	cockpit.view_rig = int(Game.gfx("cockpitview"))
	cockpit.motion = int(Game.gfx("cmotion"))  # COCKPIT MOTION (A / D easing, the NOE lean)
	speed_fx.smear = float(Game.gfx("smear"))
	Game.settings.shake = float(Game.gfx("camshake"))  # CAMERA SHAKE (every view shake reads Game.settings.shake)
	speed_fx.blur = float(Game.gfx("mblur"))  # MOTION BLUR (streaks, the FOV kick, the feeds' smear)
	speed_fx.fx_k = float(Game.gfx("speedfx"))  # SPEED FX (scripts/speed_fx.gd, ground_wash.gd)
	zoom.set_look(int(Game.gfx("screenlook")))
	# (the zoom inset: MSAA 2x at least, as before, except at the lowest resolution)
	var zmsaa := Viewport.MSAA_4X if aa["msaa"] == Viewport.MSAA_4X else Viewport.MSAA_2X
	zoom.set_quality(float(res["zoom"]), Viewport.MSAA_DISABLED if Game.gfx_sel.get("res") in ["low", "potato"] else zmsaa)
	if laser_cam != null:
		laser_cam.set_quality(String(Game.gfx_sel.get("screens", "standard")))  # (COCKPIT SCREENS: its size and rate; LOW: off)
	if pintle_cam != null:
		pintle_cam.set_quality(String(Game.gfx_sel.get("screens", "standard")))
	var md: Dictionary = Game.gfx("models")
	swarm.set_lod_ranges(float(md["beta_near"]), float(md["beta_mid"]))
	swarm.zoom_detail = float(Game.gfx("swarm"))
	MechModel.lod_mid = float(md["tsf_mid"]) if Game.mid_lod else 1e9
	MechModel.lod_far = float(md["tsf_far"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tsf-far="):
			MechModel.lod_far = float(a.substr(10))  # (tests: e.g. a far other player's machine posed, tools/mp_test.sh)
	MechModel.pp_near = 0.0  # (no near-only per-pixel twin: PER-PIXEL LIGHTING lights every machine's armour so from LOW, none at POTATO: LitMode via MaterialDetail.apply)
	MaterialDetail.apply(md)  # (MATERIAL DETAIL: the armour's and the big BETA's detail normals and roughness; STANDARD up)
	# View distance: the cameras' far plane, and at least enough fog that the edge fades out.
	var far := float(Game.gfx("view"))
	sensor_cam.far = far
	chase_cam.far = far
	if _fog_base < 0.0:
		_fog_base = env.fog_density
	env.fog_density = maxf(_fog_base, 0.0 if far >= 24000.0 else 1.6 / far)  # (~20% left at the far plane: no hard edge)
	mstyle.anime = anime  # (it sets the ANIME LOOK's level: the page's, or PAINTED's soft light under it)
	mstyle.apply(int(Game.gfx("mstyle")), far, float(Game.gfx("trees")), int(Game.gfx("anime")))
	_qsub("mission style")
	_build_link()
	skystyle.apply(int(Game.gfx("skystyle")) >= 1, int(Game.gfx("skystyle")) == 2)  # SKY STYLE (graphics layer 2)
	_qsub("sky style")
	terrain_view.set_foliage_reach(float(Game.gfx("trees")))
	terrain_view.grass_on = int(Game.gfx("grass")) == 1 and Game.gfx_sel.get("trees") != "potato"  # (VEGETATION POTATO: no grass either) GRASS (over GROUND PAINTERLY; default OFF)  # (VEGETATION: the grass and bushes' reach)
	terrain_view.set_ground(int(Game.gfx("ground")))  # GROUND (graphics layer 1)
	terrain_view.set_lit(int(Game.gfx("litground")) == 1)  # LIT GROUND (GROUND PAINTERLY through the engine's lighting: SSAO, lights, shadows)
	terrain_view.set_water_quality(Sea.quality_for_gfx())  # WATER v2's cheap path at MODEL DETAIL POTATO / LOW (scripts/sea.gd)
	_qsub("ground and farm fields")
	_build_link()
	GroundDetail.apply(props, int(Game.gfx("ground")) == 1 and int(Game.gfx("grounddetail")) == 1 and Game.gfx_sel.get("trees") != "potato")  # GROUND DETAIL (with GROUND PAINTERLY)
	_qsub("ground detail")
	_build_link()
	PropsStyle.apply(int(Game.gfx("propstyle")) == 1, props)  # PROPS STYLE (graphics layer 3: scripts/props_style.gd)
	_qsub("props style")
	var sh := float(Game.gfx("shadows"))
	sun.shadow_enabled = sh > 0.0
	sun.directional_shadow_max_distance = maxf(sh, 1.0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if sh < 300.0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	props.set_detail(float(Game.gfx("buildings")), float(Game.gfx("trees")))
	props.set_tree_style(int(Game.gfx("treestyle")))  # TREES (graphics)
	_qsub("props detail")
	if simdeck != null:
		simdeck.apply(self)  # THE SIMULATOR DECK over all of it
	Gore.gore_k = float(Game.gfx("gore"))
	Gore.fx_k = float(Game.gfx("particles"))
	Chaff.set_density(float(Game.gfx("particles")))
	BetaDust.rate_k = float(Game.gfx("particles"))
	GroundWash.rate_k = float(Game.gfx("particles"))
	var cf: Dictionary = Game.gfx("cpufx")  # EFFECTS & ANIMATION (CPU): presentation only, every BETA and decision the same
	Swarm.anim_every = float(cf["anim_every"])
	Swarm.anim_r = float(cf["anim_r"])
	Swarm.still_every = float(cf["still"])
	MechModel.anim_px_k = float(cf["px"])
	MechModel.anim_tiers_old = int(Game.gfx("tsfanim")) == 1 or "--anim-tiers=old" in OS.get_cmdline_user_args()  # TSF ANIMATION RANGE (CPU)
	if Props.set_tree_range(float(Game.gfx("treehits"))) and weapons != null:  # TREE DESTRUCTION RANGE (CPU)
		weapons.tree_range_changed()
	ExplosionAudio.voice_cap = int(cf["boom_voices"])
	Sfx.voice_n = int(cf["sfx_voices"])
	CockpitAudio.thump_cap = int(cf["thumps"])
	Hud.static_dt = float(cf["hud_dt"])  # (POTATO: the HUD's static layer ~8 Hz, the radio box's typing every 1/12 s)
	Hud.radio_gap = float(cf["radio_gap"])
	Allies.crew_every = int(cf["crew"])  # (the crews' idle motions)
	BetaShadows.cap = int(cf["shadows"])
	TargetId.near_cap = int(cf["marks"])  # (the HUD's brackets on what's near)
	Clarity.apply()  # BETA CLARITY (scripts/clarity.gd: the shaders' switch; Weather and BetaShadows ask it themselves)
	Gore.life_k = float(cf["life"])
	_prof_live = int(Game.gfx("fps")) >= 2
	if _prof_live:
		RenderingServer.viewport_set_measure_render_time(world_vp.get_viewport_rid(), true)
	if shots_dir != "" or _profiling:
		LogBatch.out("QUALITY %s: world %dx%d msaa x%d%s, sensors x%.2f @%.0f Hz, BETA mid LOD %.0f m, boxes %.0f m, TSF mid %.0f m, silhouette %.0f m, view %.0f m, shadows %.0f, gore %.2f, particles %.2f, trees %.0f m, buildings %.0f m%s" % [Game.quality,
			size.x, size.y, [1, 2, 4, 8][int(world_vp.msaa_3d)], (" fxaa" if world_vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA else "") + (" taa" if world_vp.use_taa else "") + (" smaa" if world_vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA else "") + (" fsr%d x%.2f" % [fsr, world_vp.scaling_3d_scale] if fsr > 0 else ""), k, float(scr["hz"]), float(md["beta_near"]), float(md["beta_mid"]), float(md["tsf_mid"]), float(md["tsf_far"]),
			far, sh, Gore.gore_k, Gore.fx_k, float(Game.gfx("trees")), float(Game.gfx("buildings")), "" if Game.mid_lod else " (--lod=off)"])


func _environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.38, 0.64)
	sm.sky_horizon_color = Color(0.6, 0.64, 0.68)
	sm.ground_horizon_color = Color(0.64, 0.67, 0.7)
	sm.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.67, 0.7)
	env.fog_density = 0.00007
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	world_vp.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	world_vp.add_child(sun)


func _inputs() -> void:
	Game.setup_inputs()
