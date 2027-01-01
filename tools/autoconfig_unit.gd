extends SceneTree
## AUTO-CONFIGURE GRAPHICS' decision (scripts/auto_config_logic.gd) on synthetic machines: each machine's two
## passes simulated with the same frame model (the player's own settings, SHARP by default, then the probe
## pass 2 picks), then the pick checked against what's sensible. Prints each pick and AUTOCONFIG UNIT PASS / FAIL.
##   godot --headless --audio-driver Dummy --path . -s tools/autoconfig_unit.gd
## Machines (the frame model, auto_config_logic.gd: tick = one 60 Hz physics tick, proc = the process pass's game
## work a frame, eng = the render submit and the engine a frame, all at EFFECTS & ANIMATION STANDARD; the knobs' CPU
## costs on top, x tick / 9.3; GPU = x the reference costs, the Developer's GTX 1060 laptop = 1):
##   desktop  tick 3.0, proc 1.5, eng 1.5, GPU x0.1 (an RTX 4090), 60 Hz and 144 Hz
##   laptop   tick 9.3, proc 2.6, eng 5.4, GPU x1 (its benchmark files: ~49 fps at RETRO)
##   weak     tick 8.5, proc 14, eng 2, GPU x4.3 (a 4-core iGPU machine): POTATO
##   weakish  tick 8, proc 9, eng 2, GPU x2.5 (LOW's CPU knob holds 30: not POTATO's)
## And the laptop's real case (laptop_real): its four benchmark files of 2026-10-23, the passes in a 1280x720
## window, the game played maximized at 1920x1009 (the model predicts all four runs; the pick never FAR / FARTHEST
## MODEL DETAIL or HIGH SWARM ZOOM, at least RETRO's measured 48.6 fps, within the GPU at 1920x1009).
## RENDER THREAD: SEPARATE when one thread's CPU side can't hold the target's top rung (the laptop), never when it
## holds it (the desktop at 60 Hz) or already runs SEPARATE.
## Integrated graphics (Sentry NDIV-24): adapters told apart by name and type; passes 1 and 2 no heavier than RETRO
## and the same pick as with SHARP flown (a strong chip, and discrete cards taken for one); after a test that died at
## SHARP, the pick no heavier than RETRO (integrated_names, integrated_passes, died_cap).

var L  # AutoConfigLogic (loaded: compiled with the -s script it lacks the class names)
var G  # game.gd (its PRESETS, GFX_DISPLAY_DEFAULTS)
var fails: Array[String] = []


func _initialize() -> void:
	L = load("res://scripts/auto_config_logic.gd")
	G = load("res://scripts/game.gd")
	var desk := {"name": "desktop 4090", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}
	var lap := {"name": "laptop 1060", "tick": 9.3, "proc": 2.6, "eng": 5.4, "a": 1.0, "b": 1.0}
	var weak := {"name": "weak iGPU", "tick": 8.2, "proc": 13.0, "eng": 2.0, "a": 4.33, "b": 4.33}
	var weakish := {"name": "weakish iGPU", "tick": 8.0, "proc": 9.0, "eng": 2.0, "a": 1.5, "b": 1.5}
	var r: Dictionary
	# the strong desktop on a 60 Hz screen: everything up, the CPU knob too
	r = run(desk, 60, _defaults())
	check(r, "desktop60", r["sel"]["res"] == "native" and r["sel"]["aa"] == "msaa4", "NATIVE resolution and MSAA 4X")
	check(r, "desktop60", r["sel"]["cpufx"] == "high" and r["target_fps"] == 60, "CPU knob HIGH at 60 fps")
	check(r, "desktop60", not r["sel"].has("renderthread"), "RENDER THREAD left alone (60 fps held on one thread)")
	check(r, "desktop60", r["sel"]["treehits"] == "far", "TREE DESTRUCTION RANGE 300 M (the CPU has room)")
	# ... on a 144 Hz screen: the frame rate as high as the CPU goes; the GPU idle, but a full-window world view's
	# animation detail costs CPU (2026-10-23), so 2/3 WINDOW or FULL WINDOW, MSAA 4X either way
	r = run(desk, 144, _defaults())
	check(r, "desktop144", r["sel"]["res"] in ["sharp", "native"] and r["sel"]["aa"] == "msaa4", "SHARP or NATIVE resolution, MSAA 4X")
	check(r, "desktop144", r["target_fps"] >= 90, "a target of 90 fps or more")
	# the Developer's laptop (CPU-bound, 2026-10-23: the GPU knobs' CPU costs counted): RETRO's resolution or LOW's,
	# no FAR / FARTHEST models, the CPU knob LOW
	r = run(lap, 60, _defaults())
	check(r, "laptop", r["sel"]["res"] in ["medium", "retro", "low"] and not r["sel"]["models"] in ["sharp", "native"], "MEDIUM / RETRO / LOW resolution, MODEL DETAIL not FAR / FARTHEST")
	check(r, "laptop", r["sel"]["cpufx"] == "low", "CPU knob LOW")
	check(r, "laptop", r["sel"]["treehits"] == "near", "TREE DESTRUCTION RANGE 160 M (CPU-bound)")
	check(r, "laptop", r["target_fps"] >= 30 and r["target_fps"] <= 60, "a 30-60 fps target")
	check(r, "laptop", float(r["gpu_ms"]) <= float(r["cpu_frame_ms"]), "GPU under the CPU side")
	check(r, "laptop", r["sel"].get("renderthread", "") == "separate", "RENDER THREAD SEPARATE (CPU-bound under 60 fps)")
	# ... already running SEPARATE: nothing to change there
	r = run(lap, 60, _defaults(), false, "separate")
	check(r, "laptop separate", not r["sel"].has("renderthread"), "RENDER THREAD not changed when it's already SEPARATE")
	# ... from the LOW preset: the same pick
	var low := _defaults()
	low.merge(G.PRESETS["low"], true)
	r = run(lap, 60, low)
	check(r, "laptop from LOW", r["sel"]["res"] in ["medium", "retro", "low"] and r["sel"]["cpufx"] == "low", "MEDIUM / RETRO / LOW resolution, CPU knob LOW")
	# a weak 4-core iGPU machine: POTATO, every one of its knobs (so the pick reads POTATO), a 30 fps target
	r = run(weak, 60, _defaults())
	var pot := true
	for k in G.PRESETS["potato"]:
		if r["sel"].has(k) and r["sel"][k] != G.PRESETS["potato"][k]:
			pot = false
	check(r, "weak", r["tier"] == "potato" and pot and r["sel"]["res"] == "potato" and r["sel"].get("crowd", "") == "quarter", "POTATO (every knob it sets is POTATO's)")
	check(r, "weak", r["sel"]["cpufx"] == "potato" and r["target_fps"] == 30, "CPU knob POTATO, a 30 fps target")
	# a little stronger (LOW's CPU knob holds 30): never POTATO's CPU knob, which is the last resort
	r = run(weakish, 60, _defaults())
	check(r, "weakish", r["sel"]["cpufx"] != "potato" and r["tier"] != "potato" and r["target_fps"] == 30, "not POTATO (its CPU knob is the last resort), a 30 fps target")
	# and the laptop never goes near POTATO
	r = run(lap, 60, _defaults())
	check(r, "laptop", r["tier"] != "potato" and r["sel"]["cpufx"] != "potato" and r["sel"]["gore"] != "potato", "nothing POTATO")
	# no GPU timing (the headless dummy, the Compatibility renderer): still a complete, valid pick
	r = run(lap, 60, _defaults(), true)
	check(r, "laptop no GPU timing", not r["gpu_known"], "GPU marked unknown")
	# LOOK ORIGINAL: its SKY / WEATHER FX LOW stays
	var orig := _defaults()
	orig["look"] = "original"
	orig["skyfx"] = "low"
	r = run(desk, 60, orig)
	check(r, "desktop LOOK ORIGINAL", r["sel"]["skyfx"] == "low", "SKY / WEATHER FX left LOW")
	laptop_real()
	fsr_modes()
	tester_3050()
	testers_two_pass()
	step_down_rung()
	check_pass()
	stalled_check()
	shed_knobs()
	integrated_names()
	integrated_passes()
	died_cap()
	gpu_classes()
	class_limits()
	pick_ceiling()
	whole_presets()
	mission_room()
	one_pass()
	deaths()
	safe_picks()
	adapters()
	advice_lines()
	print("AUTOCONFIG UNIT %s %s" % ["PASS" if fails.is_empty() else "FAIL", "" if fails.is_empty() else str(fails)])
	quit()


## A manual FSR choice can be the starting point of the benchmark. Count the pixels and AA it actually draws.
func fsr_modes() -> void:
	var win := Vector2i(1920, 1080)
	var sizes := {"dlssuq": Vector2(1440, 810), "fsr1": Vector2(1280, 720), "fsr2q": Vector2(1280, 720), "fsr2b": Vector2(1129, 635),
		"fsr2p": Vector2(960, 540), "fsr2aa": Vector2(1920, 1080), "fsr2u": Vector2(640, 360), "fsr2auto": Vector2(1280, 720)}
	for provider in ["dlss", "fsr31"]:
		sizes[provider + "q"] = Vector2(1280, 720)
		sizes[provider + "b"] = Vector2(1113, 626) if provider == "dlss" else Vector2(1129, 635)
		sizes[provider + "p"] = Vector2(960, 540)
		sizes[provider + "aa"] = Vector2(win)
		sizes[provider + "u"] = Vector2(640, 360)
		sizes[provider + "auto"] = Vector2(1280, 720)
	for choice in G.GFX["res"]["choices"]:
		var id := String(choice[0])
		if not sizes.has(id):
			continue
		var res: Dictionary = choice[2]
		check({}, id, (Vector2(win) * float(res["s3d"])).floor() == sizes[id] and L.world_size(id, win) == sizes[id], "render and benchmark sizes agree at 1080p")
		var off: Vector2 = L.ref_cost({"res": id, "aa": "off"}, {"window": win})
		var msaa: Vector2 = L.ref_cost({"res": id, "aa": "msaa4"}, {"window": win})
		check({}, id, off == msaa if res["fsr"] == 2 else off.y < msaa.y, "only FSR 1 counts the selected world AA")
		sizes.erase(id)
	check({}, "FSR", sizes.is_empty(), "all choices present")
	check({}, "dlssuq", G.Upscale.next_level("dlssq", -1) == "dlssuq" and G.Upscale.next_level("dlssuq", -1) == "dlssaa", "between DLAA and Quality")
	check({}, "dlssuq", G.Upscale.next_family("dlssuq", -1, "native") == "fsr31q", "no phantom FSR Ultra Quality")
	check({}, "dlssuq", L.world_size("dlssuq", Vector2i(3440, 1440)) == Vector2(2580, 1080), "ultrawide 75%")
	check({}, "dlssuq", L.world_size("dlssuq", Vector2i(3840, 2160)) == Vector2(2880, 1620), "4K 75%")
	check({}, "dlssauto", L.world_size("dlssauto", Vector2i(3840, 2160)) == Vector2(1920, 1080), "4K auto uses Performance")
	check({}, "dlssauto", L.world_size("dlssauto", Vector2i(7680, 4320)) == Vector2(2560, 1440), "8K auto uses Ultra Performance")
	for driver in ["d3d12", "vulkan"]:
		var sel := {"res":"dlssb", "renderer":driver, "renderthread":"single", "vsync":"off"}
		check({}, driver, G.Upscale.fg_requirement(sel).is_empty(), "allow DLSS 2x with SINGLE and VSync off")
		var status := {"supported":true, "permitted":true, "available":true, "max_multiplier":4}
		for saved in ["on", "adaptive", "off"]:
			sel.vsync = saved
			for choice in ["2x", "3x", "4x"]:
				sel.dlssg = choice
				check({}, driver, G.Upscale.fg_pacing(sel, status, driver, false) and sel.vsync == saved, "temporary VSync override preserves " + saved)
				check({}, driver, not G.Upscale.fg_pacing(sel, status, driver, true), "restore on failure or VR")
				check({}, driver, not G.Upscale.fg_pacing(sel, status, "other", false), "wait for the selected renderer")
				check({}, driver, not G.Upscale.fg_pacing(sel, {}, driver, false), "leave VSync alone without support")
			sel.dlssg = "off"
			check({}, driver, not G.Upscale.fg_pacing(sel, status, driver, false) and sel.vsync == saved, "release the override on Off")
		sel.vsync = "off"
		sel.renderthread = "separate"
		check({}, driver, G.Upscale.fg_requirement(sel).is_empty(), "allow DLSS 2x with SEPARATE and VSync off")
		sel.res = "fsr31b"
		check({}, driver, G.Upscale.fg_requirement(sel) == "SELECT DLSS", "require DLSS for frame generation")
	for model in ["xess", "fsr31"]:
		var runtime := {"supported":true, "permitted":true, "available":true, "max_multiplier":2, "provider":model}
		for sr in ["dlssq", "dlssaa", "fsr31b", "fsr31aa"]:
			var pair := {"res":sr,"fgmodel":model,"renderer":"d3d12","dlssg":"2x"}
			check({}, sr, G.Upscale.fg_pacing(pair, runtime, "d3d12", false), "independent " + model + " interpolation")
			var cfg := ConfigFile.new()
			G.Upscale.configure_boot(cfg, pair)
			check({}, model, cfg.get_value("ndiv", "fg_provider", "") == model, "record DXGI owner")
			pair.fgmodel = "dlss"
			check({}, sr, not G.Upscale.fg_pacing(pair, runtime, "d3d12", false), "reject stale provider")
			pair.fgmodel = model
			pair.renderer = "vulkan"
			check({}, sr, not G.Upscale.fg_pacing(pair, runtime, "vulkan", false), "old extension cannot take over VSync")
			var vk := runtime.duplicate()
			vk["vulkan_xess" if model == "xess" else "vulkan_fsr"] = true
			check({}, sr, G.Upscale.fg_pacing(pair, vk, "vulkan", false), "Vulkan " + model + " generation")
			var earlier := vk.duplicate()
			earlier.provider = "dlss"
			check({}, sr, not G.Upscale.fg_restore_boot(pair, {}) and not G.Upscale.fg_restore_boot(pair, vk), "skip missing or already live Vulkan provider")
			check({}, sr, G.Upscale.fg_restore_boot(pair, earlier), "restore a saved Vulkan provider on upgrade")
			check({}, sr, not G.Upscale.fg_pacing(pair, earlier, "vulkan", false), "leave VSync alone while pending")
			check({}, sr, not G.Upscale.fg_can_switch(pair, earlier, "vulkan"), "cold Vulkan extension still requires a restart")
			earlier.can_switch = true
			check({}, sr, G.Upscale.fg_can_switch(pair, earlier, "vulkan"), "live Vulkan provider change")
			check({}, sr, not G.Upscale.fg_can_switch(pair, earlier, "d3d12"), "renderer change still requires a restart")
			check({}, sr, not G.Upscale.fg_can_switch(pair, {"can_switch":true}, "vulkan"), "skip a missing Vulkan provider")
			vk.switching = true
			check({}, sr, not G.Upscale.fg_matches(pair, vk) and not G.Upscale.fg_pacing(pair, vk, "vulkan", false), "ignore old provider evidence during the switch")
			cfg.erase_section("ndiv")
			cfg.set_value("custom", "keep", 42)
			G.Upscale.configure_boot(cfg, pair)
			check({}, model, cfg.get_value("ndiv", "fg_provider", "") == model and cfg.get_value("ndiv", "world_fg", false), "record Vulkan presentation owner")
			check({}, model, not G.Upscale.configure_boot(cfg, pair) and cfg.get_value("custom", "keep", 0) == 42, "idempotent migration preserves other sections")
			pair.dlssg = "off"
			check({}, sr, not G.Upscale.fg_restore_boot(pair, earlier), "never migrate an Off request")
			G.Upscale.configure_boot(cfg, pair)
			check({}, model, not cfg.get_value("ndiv", "world_fg", false), "release Vulkan presentation on next cold launch")
	check({}, "SR", G.Upscale.next_family("native", 1, "native") == "fsr31q" and G.Upscale.next_family("fsr31b", -1, "native") == "native", "two methods plus Off")
	var prepared := {"supported":true, "permitted":true, "available":true, "max_multiplier":2}
	check({}, "FG", G.Upscale.fg_ready(prepared), "check all runtime gates")
	var stale := {"renderer":"d3d12", "res":"dlssaa", "vsync":"adaptive", "dlssg":"4x"}
	check({}, "FG", not G.Upscale.fg_pacing(stale, prepared, "d3d12", false) and stale.vsync == "adaptive", "keep VSync for unsupported multipliers")
	stale.dlssg = "2x"
	check({}, "FG", G.Upscale.fg_pacing(stale, prepared, "d3d12", false), "allow DLAA")
	stale.res = "fsr31q"
	check({}, "FG", not G.Upscale.fg_pacing(stale, prepared, "d3d12", false), "restore on provider change")
	for key in ["supported","permitted","available","max_multiplier"]:
		var blocked := prepared.duplicate()
		blocked.erase(key)
		check({}, "FG", not G.Upscale.fg_ready(blocked), "require " + key)
	# Exercise both directions and stale saved values on smaller devices.
	for limit: int in [0, 1, 2, 3, 4, 6]:
		var caps := prepared.duplicate()
		caps.max_multiplier = limit
		var allowed := ["off", "2x", "3x", "4x"].slice(0, clampi(limit, 1, 4))
		var cap := int(G.Upscale.fg_limit(caps))
		for i in allowed.size():
			var id: String = allowed[i]
			check({}, "FG", G.Upscale.fg_allowed(id, caps) == (i > 0), "validate choice at runtime")
			for step: int in [-1, 1]:
				check({}, "FG", G.Upscale.fg_next(id, step, cap) == allowed[posmod(i + step, allowed.size())], "cycle available multipliers")
	check({}, "FG", G.Upscale.fg_next("4x", 1, 2) == "off" and G.Upscale.fg_reason(prepared, "4x") == "UP TO 2x", "allow clearing an unsupported saved choice")
	check({}, "FG", not G.Upscale.fg_allowed("4x", prepared) and not G.Upscale.fg_allowed("auto", prepared), "do not silently lower a multiplier")
	var observed := {"active":true, "hudless_source_valid":true, "ui_layer_valid":true, "recomposition_engaged":true, "num_frames_to_generate":3, "num_frames_presented":2}
	check({}, "FG", G.Upscale.fg_observed(observed, 4) == 2, "report dropped generated frames honestly")
	check({}, "FG", G.Upscale.fg_observed(observed, 2) == 0, "reject counters for a different multiplier")
	observed.num_frames_presented = 4
	check({}, "FG", G.Upscale.fg_observed(observed, 4) == 4, "recognise a complete sample")
	for key in observed:
		var missing := observed.duplicate()
		missing.erase(key)
		check({}, "FG", G.Upscale.fg_observed(missing, 4) == 0, "reject incomplete measurements")
	var previous := {"report_count":10, "reported_frames":40, "report_time_us":1000000, "num_frames_to_generate":3}
	var current := {"report_count":40, "reported_frames":136, "report_time_us":1500000, "num_frames_to_generate":3}
	var rates: Dictionary = G.Upscale.fg_rates(previous, current)
	check({}, "FG", rates.get("fps", 0) == 192 and is_equal_approx(float(rates.get("ratio", 0)), 3.2), "count SDK reports including drops instead of multiplying by four")
	check({}, "FG", G.Upscale.fps_line(58, true, rates) == "FG: 192  FPS: 60", "measure both rates over one interval including dropped frames")
	var end_pair := {"report_count":45, "reported_frames":110, "report_time_us":1500000, "num_frames_to_generate":1, "provider":"xess"}
	var start_pair := {"report_count":10, "reported_frames":40, "report_time_us":1000000, "num_frames_to_generate":1, "provider":"xess"}
	var measured: Dictionary = G.Upscale.fg_rates(start_pair, end_pair)
	check({}, "FG", G.Upscale.fps_line(70, true, measured) == "FG: 140  FPS: 70", "show total presented FPS first and original FPS second")
	check({}, "FG", G.Upscale.fps_line(70, false, measured) == "70 FPS" and G.Upscale.fps_line(70, true, {}) == "FG: --  FPS: 70", "hide disabled or stale generation counts")
	end_pair.provider = "fsr31"
	check({}, "FG", G.Upscale.fg_rates(start_pair, end_pair).is_empty(), "do not span a provider switch")
	check({}, "FG", G.Upscale.fg_rates({}, current).is_empty() and G.Upscale.fg_rates(previous, previous).is_empty(), "no rate without a second fresh report")
	current.num_frames_to_generate = 1
	check({}, "FG", G.Upscale.fg_rates(previous, current).is_empty(), "discard old multiplier statistics")
	# Switching APIs must keep the FG boot flag independent of the Vulkan provider.
	var boot := ConfigFile.new()
	boot.set_value("ndiv", "renderer_set", "d3d12")
	var pick := {"res":"dlssb", "renderer":"vulkan", "renderthread":"single", "vsync":"adaptive", "dlssg":"2x"}
	G.Upscale.configure_boot(boot, pick)
	check({}, "FG Vulkan", boot.get_value("ndiv", "world_sr", "") == "dlss" and boot.get_value("ndiv", "world_fg", false), "save both plugins")
	for id in ["3x", "4x"]:
		pick.dlssg = id
		check({}, "FG Vulkan", not G.Upscale.configure_boot(boot, pick) and boot.get_value("ndiv", "world_fg", false), "keep FG prepared across multiplier changes")
	pick.renderer = "d3d12"
	G.Upscale.configure_boot(boot, pick)
	check({}, "FG DX12", not boot.has_section_key("ndiv", "world_sr") and boot.get_value("ndiv", "world_fg", false), "keep FG when removing the Vulkan provider")
	check({}, "FG DX12", not G.Upscale.configure_boot(boot, pick), "do not rewrite unchanged settings")
	pick.dlssg = "off"
	G.Upscale.configure_boot(boot, pick)
	check({}, "FG OFF", not boot.has_section_key("ndiv", "world_fg") and boot.get_value("ndiv", "renderer_set", "") == "d3d12", "keep unrelated settings")
	check({}, "fsr2p", L.world_size("fsr2p", Vector2i(1365, 767)) == Vector2(682, 383), "odd window dimensions round down")


## The Developer's laptop (i7-7700HQ / GTX 1060, 0.6.8, 2026-10-23), its own benchmark files
## (F:\NDIV Backups\benchmarks\bench_2026-10-23_*): the auto-configure's two passes in a 1280x720 window
## (11-45-00 RETRO, 11-45-59 the NATIVE probe), played maximized at 1920x1009 on a 75 Hz screen. The old logic
## applied CUSTOM (FULL WINDOW, MSAA 2X, MODEL DETAIL FAR, SWARM ZOOM HIGH, BUILDINGS FAR...): 33.2 fps there
## (11-48-58); POTATO there: 52.9 fps (11-52-01).
func laptop_real() -> void:
	var cur := _preset("retro")
	cur["tsfanim"] = "far"  # (0.6.8: before TSF ANIMATION RANGE's NEAR)
	var p1 := {"sel": cur.duplicate(), "s": {"fps": 48.6, "low1_fps": 21.1, "cpu_mean_ms": 14.28, "cpu_p99_ms": 36.98, "process_ms": 2.78, "physics_ms": 11.50,
		"gpu_world_ms": 7.80, "gpu_window_ms": 0.53, "window": Vector2i(1280, 720)}}
	var env := {"window": Vector2i(1920, 1009), "window_note": "maximized", "refresh": 75.0, "fps_cap": 0, "render_thread": "single"}
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	check({}, "laptop real", not probe["light"], "pass 2 the heavy (NATIVE) probe, as it flew")
	var p2 := {"sel": probe["sel"], "s": {"fps": 46.5, "low1_fps": 21.3, "cpu_mean_ms": 14.34, "cpu_p99_ms": 37.67, "process_ms": 2.67, "physics_ms": 11.67,
		"gpu_world_ms": 13.19, "gpu_window_ms": 0.69, "window": Vector2i(1280, 720)}}
	var passes := [p1, p2]
	var m: Dictionary = L.model(passes, env)
	# the model against the four measured runs (uncapped there; the last two were played with VSYNC on at 75 Hz)
	var at720 := {"window": Vector2i(1280, 720)}
	var at1009 := {"window": Vector2i(1920, 1009)}
	var old := cur.duplicate()
	old.merge({"res": "native", "aa": "msaa2", "models": "sharp", "swarm": "high", "buildings": "high", "gore": "reduced", "particles": "reduced",
		"screens": "high", "skyfx": "high", "cpufx": "low"}, true)
	var pot := _preset("potato")
	pot["tsfanim"] = "far"
	var rows := [["RETRO 1280x720", cur, at720, 48.6, 8.33], ["NATIVE probe 1280x720", probe["sel"], at720, 46.5, 13.88],
		["the old pick 1920x1009", old, at1009, 33.2, 17.96], ["POTATO 1920x1009", pot, at1009, 52.9, 5.96]]
	for row in rows:
		var q: Dictionary = L.predict(m, row[1], row[2])
		print("  laptop model: %s predicted %.1f fps (CPU side %.1f ms, GPU %.1f ms) - measured %.1f fps (GPU %.2f ms)" % [row[0], q["fps"], q["cpu_ms"], q["gpu_ms"], row[3], row[4]])
		check({}, "laptop real", absf(float(q["gpu_ms"]) - float(row[4])) <= 0.12 * float(row[4]) + 0.3, "%s: GPU predicted within 12%% of measured" % row[0])
		check({}, "laptop real", absf(float(q["fps"]) - float(row[3])) <= 0.12 * float(row[3]), "%s: fps predicted within 12%% of measured" % row[0])
	var r: Dictionary = L.decide(passes, cur, G.PRESETS, env)
	var ch := PackedStringArray()
	for c in r["changes"]:
		ch.append("%s %s->%s" % c)
	print("laptop real (1280x720 passes, played 1920x1009 @75 Hz) -> %s, CPU knob %s, target %d fps, predicted %.1f fps; CPU side %.1f ms (knobs' CPU %.2f ms), GPU %.1f / limit %.1f ms; changes: %s" % [
		String(r["tier"]).to_upper(), String(r["cpufx"]).to_upper(), r["target_fps"], r["after"]["fps"], r["cpu_frame_ms"], r["cpu_ms"], r["gpu_ms"], r["gpu_limit_ms"], ", ".join(ch)])
	for t in r["reasons"]:
		print("    " + t)
	var sel: Dictionary = r["sel"]
	check(r, "laptop real", not sel["models"] in ["sharp", "native"], "MODEL DETAIL not FAR / FARTHEST (CPU-bound)")
	check(r, "laptop real", sel["swarm"] != "high", "SWARM ZOOM DETAIL not HIGH")
	check(r, "laptop real", float(r["after"]["fps"]) >= 48.6, "predicted at least the measured RETRO (48.6 fps)")
	var full := cur.duplicate()
	full.merge(sel, true)
	var q2: Dictionary = L.predict(m, full, at1009)
	check(r, "laptop real", float(q2["fps"]) >= 48.6 and float(q2["gpu_ms"]) * L.GPU_SAFETY <= float(r["gpu_limit_ms"]) + 0.01, "the pick, re-predicted at 1920x1009: >= 48.6 fps, GPU within its limit")
	check(r, "laptop real", r["play_window"] == Vector2i(1920, 1009) and r["pass_window"] == Vector2i(1280, 720), "measured 1280x720, predicted for 1920x1009")
	# the same passes, predicted for the window they flew in: never a lighter GPU pick than at 1920x1009 (pixels)
	var e2 := env.duplicate()
	e2["window"] = Vector2i(1280, 720)
	var r2: Dictionary = L.decide(passes, cur, G.PRESETS, e2)
	print("laptop real, predicted for 1280x720 instead: %s, GPU %.1f / limit %.1f ms, predicted %.1f fps" % [String(r2["tier"]).to_upper(), r2["gpu_ms"], r2["gpu_limit_ms"], r2["after"]["fps"]])
	check(r2, "laptop real 720", L.ref_cost(r2["sel"], e2).x + L.ref_cost(r2["sel"], e2).y >= 0.0 and TIERS_I(r2["tier"]) <= TIERS_I(r["tier"]), "at 1280x720 a GPU tier at least as rich as at 1920x1009")


## A player's laptop (Ryzen 7 170 16 threads / RTX 3050 Laptop GPU / 15.3 GB, 1920x1080 @ 144 Hz, 0.7.4, 2026-12-15),
## her own benchmark file as pass 1: NATIVE's GPU knobs, the CPU knob LOW, RENDER THREAD SEPARATE: 49.1 fps, GPU
## 19.6 ms a frame against a 12.8 ms CPU side. Pass 2 (the light probe) isn't hers: simulated from pass 1's model.
## The old logic there: the CPU holds 144 fps at the lightest settings, nothing the GPU draws fits a 6.9 ms frame:
## POTATO's picture. Now: the target steps down until RETRO or better fits.
func tester_3050() -> void:
	var cur: Dictionary = _preset("native")
	cur.merge({"cpufx": "low", "gore": "reduced", "particles": "reduced", "renderthread": "separate"}, true)
	var win := Vector2i(1920, 1080)
	var p1 := {"sel": cur.duplicate(), "s": {"fps": 49.1, "low1_fps": 24.8, "cpu_mean_ms": 12.84, "cpu_p99_ms": 27.80, "process_ms": 4.87, "physics_ms": 7.97, "ticks": 1.22,
		"gpu_world_ms": 16.85, "gpu_window_ms": 2.78, "window": win}}
	for hz in [144, 60]:
		var env := {"window": win, "refresh": float(hz), "fps_cap": 0, "render_thread": "separate"}
		var m1: Dictionary = L.model([p1], env)
		var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
		var q: Dictionary = L.predict(m1, probe["sel"], env)
		var n: float = L.ticks_in(q["frame_ms"], q["tick_ms"])
		var p2 := {"sel": probe["sel"], "s": {"fps": q["fps"], "low1_fps": 0.5 * float(q["fps"]), "cpu_mean_ms": q["cpu_ms"], "cpu_p99_ms": 2.2 * float(q["cpu_ms"]),
			"process_ms": float(q["x_ms"]) - float(m1["eng"]), "physics_ms": float(q["tick_ms"]) * n, "ticks": n, "gpu_world_ms": 0.85 * float(q["gpu_ms"]),
			"gpu_window_ms": 0.15 * float(q["gpu_ms"]), "window": win}}
		var r: Dictionary = L.decide([p1, p2], cur, G.PRESETS, env)
		var ch := PackedStringArray()
		for c in r["changes"]:
			ch.append("%s %s->%s" % c)
		var who := "3050 laptop @%d Hz" % hz
		print("%s -> %s, CPU knob %s, target %d fps, predicted %.1f fps; GPU %.1f / limit %.1f ms; changes: %s" % [who, String(r["tier"]).to_upper(), String(r["cpufx"]).to_upper(),
			r["target_fps"], r["after"]["fps"], r["gpu_ms"], r["gpu_limit_ms"], ", ".join(ch)])
		for t in r["reasons"]:
			print("    " + t)
		check({}, who, probe["light"], "pass 2 the light probe (pass 1 GPU-bound)")
		check(r, who, TIERS_I(r["tier"]) >= TIERS_I("retro"), "a picture of RETRO or better, never bought down for the frame rate")
		check(r, who, r["target_fps"] >= 60 and float(r["after"]["fps"]) > 49.1, "a target of 60 fps or more, predicted over the measured 49.1")
		check(r, who, float(r["gpu_ms"]) * L.GPU_SAFETY <= float(r["gpu_limit_ms"]) + 0.01, "the GPU within its limit")
		check(r, who, r["sel"]["cpufx"] != "potato" and not r["sel"].has("renderthread"), "CPU knob not POTATO, RENDER THREAD left SEPARATE")
		if hz == 144:
			check(r, who, int(r.get("top_fps", 0)) == 144 and r["target_fps"] < 144, "the target stepped down from the screen's 144 Hz, and says so")


## Two players' own auto-configure runs (0.7.4, 1920 wide, RENDER THREAD SEPARATE), both passes measured: the model
## within 5% of all four frame rates (at the one-thread overlap it said 39 / 66 and 27 / 63), and the picks.
##   Ryzen 5 4500 / RX 580 2048SP, 100 Hz, SHARP: 47.0 fps, the light probe 81.5. Was given POTATO.
##   Xeon E3-1240 v3 / GTX 1650, 60 Hz, NATIVE: 35.5 fps, the light probe 62.8.
## (0.7.4's probe left SKY QUALITY and CONTACT SHADING on.)
func testers_two_pass() -> void:
	var light := {"res": "low", "aa": "off", "view": "medium", "models": "low", "swarm": "off", "buildings": "low", "trees": "medium", "screens": "low", "skyfx": "low"}
	var rows := [
		{"who": "RX 580", "preset": "sharp", "win": Vector2i(1920, 1017), "hz": 100.0,
			"a": {"fps": 47.0, "low1_fps": 22.6, "cpu_mean_ms": 12.55, "cpu_p99_ms": 27.91, "process_ms": 5.02, "physics_ms": 7.53, "ticks": 1.28, "gpu_world_ms": 18.47, "gpu_window_ms": 1.58},
			"b": {"fps": 81.5, "low1_fps": 40.1, "cpu_mean_ms": 9.37, "cpu_p99_ms": 18.25, "process_ms": 5.08, "physics_ms": 4.29, "ticks": 0.74, "gpu_world_ms": 10.33, "gpu_window_ms": 1.15}},
		{"who": "GTX 1650", "preset": "native", "win": Vector2i(1920, 1080), "hz": 60.0,
			"a": {"fps": 35.5, "low1_fps": 17.9, "cpu_mean_ms": 18.89, "cpu_p99_ms": 40.08, "process_ms": 6.45, "physics_ms": 12.43, "ticks": 1.69, "gpu_world_ms": 25.66, "gpu_window_ms": 1.42},
			"b": {"fps": 62.8, "low1_fps": 33.0, "cpu_mean_ms": 13.55, "cpu_p99_ms": 25.69, "process_ms": 6.37, "physics_ms": 7.19, "ticks": 0.96, "gpu_world_ms": 6.41, "gpu_window_ms": 0.98}}]
	for w in rows:
		var who: String = w["who"]
		var cur := _preset(w["preset"])
		cur["renderthread"] = "separate"
		var probe := cur.duplicate()
		probe.merge(light, true)
		var passes := [{"sel": cur, "s": w["a"]}, {"sel": probe, "s": w["b"]}]
		var env := {"window": w["win"], "refresh": w["hz"], "fps_cap": 0, "render_thread": "separate"}
		for p in passes:
			p["s"]["window"] = w["win"]
		var m: Dictionary = L.model(passes, env)
		for p in passes:
			var q: Dictionary = L.predict(m, p["sel"], env)
			check({}, who, absf(float(q["fps"]) - float(p["s"]["fps"])) <= 0.05 * float(p["s"]["fps"]), "predicted %.1f fps, measured %.1f" % [q["fps"], p["s"]["fps"]])
		var r: Dictionary = L.decide(passes, cur, G.PRESETS, env)
		print("%s @%d Hz -> %s, CPU knob %s, target %d fps, predicted %.1f fps; GPU %.1f / limit %.1f ms; %s" % [who, w["hz"], String(r["tier"]).to_upper(), String(r["cpufx"]).to_upper(),
			r["target_fps"], r["after"]["fps"], r["gpu_ms"], r["gpu_limit_ms"], r["sel"]])
		for t in r["reasons"]:
			print("    " + t)
		check(r, who, r["tier"] != "potato" and r["sel"]["res"] != "potato", "not POTATO")
		check(r, who, float(r["after"]["fps"]) >= 60.0, "60 fps or more predicted")
		var says: bool = (r["reasons"] as Array).any(func(t): return String(t).contains("the picture kept at"))
		check(r, who, not says or TIERS_I(r["tier"]) >= TIERS_I("retro"), "\"the picture kept at RETRO or better\" only when it is")


## A fast CPU at 144 Hz over ever weaker GPUs: where RETRO doesn't fit even at 60 fps, the target isn't left at 60 if
## a higher rung keeps the same tier.
func step_down_rung() -> void:
	var env := {"window": Vector2i(1920, 1080), "refresh": 144.0, "fps_cap": 0, "render_thread": "separate"}
	var cur := _defaults()
	var over60 := 0
	for i in 60:
		var k := 0.5 + 0.05 * i
		var m := {"name": "gpu x%.2f" % k, "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": k, "b": k}
		var p1 := {"sel": cur.duplicate(), "s": sim(m, cur, env, false)}
		var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
		var p2 := {"sel": probe["sel"], "s": sim(m, probe["sel"], env, false)}
		var r: Dictionary = L.decide([p1, p2], cur, G.PRESETS, env)
		if TIERS_I(r["tier"]) < TIERS_I("retro") and int(r["target_fps"]) > 60 and int(r["target_fps"]) < 144:
			if over60 == 0:
				print("step down: GPU x%.2f @144 Hz -> %s, target %d fps, predicted %.1f fps" % [k, String(r["tier"]).to_upper(), r["target_fps"], r["after"]["fps"]])
			over60 += 1
	check({}, "step down", over60 > 0, "a tier under RETRO keeps the highest target it fits at (%d GPUs)" % over60)


## The CHECK pass (AutoConfigLogic.recheck): the desktop at 60 Hz picks NATIVE; the pick flown
##   as the model says: held, nothing changes;
##   the GPU 19 ms a frame where ~2 was predicted, 45 fps (a card out of video memory at the pick's size): a
##     lighter GPU pick, within the cap the measurement sets, the target kept;
##   45 fps with the GPU as predicted (the CPU side slower): the target lowered to a rung it held.
func check_pass() -> void:
	var desk := {"name": "desktop 4090", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}
	var cur := _defaults()
	var env := {"window": Vector2i(1920, 1080), "refresh": 60.0, "fps_cap": 0, "render_thread": "separate"}
	var p1 := {"sel": cur.duplicate(), "s": sim(desk, cur, env, false)}
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	var p2 := {"sel": probe["sel"], "s": sim(desk, probe["sel"], env, false)}
	var r: Dictionary = L.decide([p1, p2], cur, G.PRESETS, env)
	var full := cur.duplicate()
	full.merge(r["sel"], true)
	var held := {"sel": full, "s": sim(desk, full, env, false)}
	var a: Dictionary = L.recheck([p1, p2], held, r, cur, G.PRESETS, env)
	check({}, "check held", a.is_empty(), "the pick flown as predicted (%.0f fps): nothing changes" % held["s"]["fps"])
	var s2: Dictionary = (held["s"] as Dictionary).duplicate()
	s2.merge({"fps": 45.0, "low1_fps": 22.0, "gpu_world_ms": 16.5, "gpu_window_ms": 2.5}, true)
	a = L.recheck([p1, p2], {"sel": full, "s": s2}, r, cur, G.PRESETS, env)
	var ok: bool = not a.is_empty()
	check({}, "check GPU short", ok, "the pick at 45 fps, GPU 19 ms: a new pick")
	if ok:
		var f2 := cur.duplicate()
		f2.merge(a["sel"], true)
		var rc: Vector2 = L.ref_cost(f2, env)
		var r0: Vector2 = L.ref_cost(full, env)
		print("check GPU short -> %s, target %d fps, predicted %.1f fps; GPU cost %.1f of the first pick's %.1f" % [String(a["tier"]).to_upper(), a["target_fps"], a["after"]["fps"], rc.x + rc.y, r0.x + r0.y])
		print("    " + String(a["reasons"][0]))
		check(a, "check GPU short", rc.x + rc.y < 0.96 * (r0.x + r0.y) and not (a["sel"]["res"] == "native" and a["sel"]["aa"] == "msaa4"), "lighter on the GPU than the first pick, not FULL WINDOW with MSAA 4X")
		check(a, "check GPU short", a["target_fps"] == 60 and a.has("stepped") and String(a["reasons"][0]).begins_with("CHECKED IN FLIGHT"), "the 60 fps target kept, and the results say it stepped down")
	var s3: Dictionary = (held["s"] as Dictionary).duplicate()
	s3.merge({"fps": 45.0, "low1_fps": 22.0, "process_ms": 12.0, "physics_ms": 6.0, "ticks": 1.33, "cpu_mean_ms": 18.0}, true)  # (the CPU's work itself: without it, a stall)
	a = L.recheck([p1, p2], {"sel": full, "s": s3}, r, cur, G.PRESETS, env)
	check({}, "check CPU short", a.get("keep", false), "their own settings ran at %.0f fps, the pick and any step down under 60: theirs stay" % float(r["before"]["fps"]))
	var r3: Dictionary = r.duplicate()
	r3["before"] = {"fps": 40.0, "low1": 20.0}  # (... theirs slower than that: the target lowered)
	a = L.recheck([p1, p2], {"sel": full, "s": s3}, r3, cur, G.PRESETS, env)
	ok = not a.is_empty()
	check({}, "check CPU short", ok, "the pick at 45 fps, the GPU as predicted: a new pick")
	if ok:
		print("check CPU short -> %s, target %d fps" % [String(a["tier"]).to_upper(), a["target_fps"]])
		check(a, "check CPU short", a["target_fps"] <= 45 and a["target_fps"] >= 30, "the target lowered to a rung it held (45 or under)")


## A stalled pass (stall_ms) is never read as a slow CPU, and a pick slower than the player's own settings is never
## recommended. The real run (RTX 3050 laptop, 0.7.5, 2026-12-16): 83 fps at their settings, the check pass at 20.5
## (its benchmark file below), given POTATO. Pass 1's split and the whole of pass 2 weren't in what was sent (their
## fps / GPU ms were, pass 2's fps not): filled in here, pass 2 stalled in one case and healthy in the other.
func stalled_check() -> void:
	var win := Vector2i(1920, 1080)
	var env := {"window": win, "refresh": 144.0, "fps_cap": 0, "render_thread": "separate"}
	var cur: Dictionary = _preset("sharp")
	cur.merge({"models": "medium", "skyfx": "medium", "view": "medium", "buildings": "low", "swarm": "standard", "gore": "reduced", "particles": "reduced", "renderthread": "separate"}, true)
	for k in cur:
		if G.GFX.has(k) and not (G.GFX[k]["choices"] as Array).any(func(c): return c[0] == cur[k]):
			cur[k] = _preset("sharp")[k]
	var p1 := {"sel": cur, "s": {"fps": 83.0, "low1_fps": 40.0, "cpu_mean_ms": 8.6, "cpu_p99_ms": 18.0, "process_ms": 4.3, "physics_ms": 4.3, "ticks": 0.72, "render_cpu_ms": 1.5,
		"gpu_world_ms": 9.9, "gpu_window_ms": 1.5, "window": win}}
	var bad := {"fps": 20.48, "low1_fps": 12.5, "cpu_mean_ms": 20.19, "cpu_p99_ms": 36.19, "process_ms": 4.02, "physics_ms": 16.17, "ticks": 2.68, "render_cpu_ms": 1.80,
		"gpu_world_ms": 8.35, "gpu_window_ms": 6.23, "window": win}
	check({}, "stall", L.stall_ms(bad) > 20.0 and L.stall_ms(p1["s"]) == 0.0, "the check pass's %.1f ms wait seen, none in pass 1" % L.stall_ms(bad))
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	var ok2 := {"fps": 105.0, "low1_fps": 50.0, "cpu_mean_ms": 7.4, "cpu_p99_ms": 16.0, "process_ms": 4.0, "physics_ms": 3.4, "ticks": 0.57, "render_cpu_ms": 1.5,
		"gpu_world_ms": 6.9, "gpu_window_ms": 1.3, "window": win}
	var bad2 := bad.duplicate()
	bad2.merge({"fps": 30.0, "cpu_mean_ms": 16.0, "process_ms": 4.0, "physics_ms": 12.0, "ticks": 2.0, "gpu_world_ms": 6.9, "gpu_window_ms": 1.3}, true)
	for c in [["pass 2 healthy", ok2], ["pass 2 stalled", bad2]]:
		var who := "stall, " + String(c[0])
		var passes := [p1, {"sel": probe["sel"], "s": c[1]}]
		var r: Dictionary = L.decide(passes, cur, G.PRESETS, env)
		print("%s -> %s, CPU knob %s, target %d fps, predicted %.1f fps" % [who, String(r["tier"]).to_upper(), String(r["cpufx"]).to_upper(), r["target_fps"], r["after"]["fps"]])
		check(r, who, r["target_fps"] >= 60 and r["cpufx"] != "potato", "the CPU still holds 60 fps or more")
		var full := cur.duplicate()
		full.merge(r["sel"], true)
		var k: Dictionary = L.recheck(passes, {"sel": full, "s": bad}, r, cur, G.PRESETS, env)
		check(k, who, k.get("keep", false) and (k["changes"] as Array).is_empty(), "the check at 20 fps: their own settings stay")
		if k.get("keep", false):
			for t in k["reasons"]:
				print("    " + t)
			var same := true
			for key in k["sel"]:
				same = same and String(k["sel"][key]) == String(cur.get(key, k["sel"][key]))
			check(k, who, same and not (k["reasons"] as Array).any(func(t): return String(t).contains("can't hold")), "nothing in it changes a setting or blames the CPU")
		# the pick itself healthy: no stall, no keep
		var q: Dictionary = L.predict(r["model"], full, env)
		var good: Dictionary = ok2.duplicate()
		good["fps"] = q["fps"]
		check(r, who, float(q["fps"]) < 0.9 * 83.0 or L.recheck(passes, {"sel": full, "s": good}, r, cur, G.PRESETS, env).is_empty(), "flown as predicted (%.0f fps), the pick stands" % q["fps"])


## CONTACT SHADING and SKY QUALITY shed before a tier is dropped: a fast CPU at 60 Hz over GPUs from strong to weak.
## Somewhere between the GPU that fits a tier whole and the one that drops to the next, the tier is kept with
## CONTACT SHADING off; a pick that sheds stays within the GPU's limit; the strongest sheds nothing.
func shed_knobs() -> void:
	var env := {"window": Vector2i(1920, 1080), "refresh": 60.0, "fps_cap": 0, "render_thread": "separate"}
	var cur := _defaults()
	var seen := {}
	var over := 0
	var first: Dictionary = {}
	for i in 60:
		var k := 0.1 + 0.05 * i
		var m := {"name": "gpu x%.2f" % k, "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": k, "b": k}
		var p1 := {"sel": cur.duplicate(), "s": sim(m, cur, env, false)}
		var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
		var p2 := {"sel": probe["sel"], "s": sim(m, probe["sel"], env, false)}
		var r: Dictionary = L.decide([p1, p2], cur, G.PRESETS, env)
		if i == 0:
			first = r
		var tier := String(r["tier"])
		if tier in ["native", "sharp", "retro"] and r["sel"]["ssao"] == "off":
			if not seen.has(tier):
				print("shed: GPU x%.2f -> %s, CONTACT SHADING %s, SKY QUALITY %s, GPU %.1f / limit %.1f ms" % [k, tier.to_upper(), r["sel"]["ssao"], r["sel"]["sky"], r["gpu_ms"], r["gpu_limit_ms"]])
				for t in r["reasons"]:
					if t.contains(" off: "):
						print("    " + t)
			seen[tier] = true
			if float(r["gpu_ms"]) * L.GPU_SAFETY > float(r["gpu_limit_ms"]) + 0.01:
				over += 1
	check(first, "shed", first["sel"]["ssao"] == "on" and first["sel"]["sky"] == "on", "the strong GPU keeps CONTACT SHADING and SKY QUALITY")
	check({}, "shed", not seen.is_empty(), "some GPU keeps its tier with CONTACT SHADING off (%s)" % ", ".join(seen.keys()))
	check({}, "shed", over == 0, "every pick that sheds is within the GPU's limit")

## Integrated graphics told from discrete (AutoConfigLogic.integrated_gpu): the engine's device type, and the name
## (DIRECTX 12 calls Intel's and AMD's integrated chips discrete when they report dedicated memory).
func integrated_names() -> void:
	var D := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var O := RenderingDevice.DEVICE_TYPE_OTHER
	var rows := [
		[D, "Intel", "Intel(R) Iris(R) Xe Graphics", true], [D, "Intel", "Intel(R) Arc(TM) Graphics", true], [D, "Intel", "Intel(R) UHD Graphics 620", true],
		[O, "Intel", "Intel(R) HD Graphics 4000", true], [D, "Intel", "Intel(R) Arc(TM) 140V GPU (16GB)", true], [D, "Intel", "Intel(R) Arc(TM) B390 GPU", true],
		[D, "Intel", "Intel(R) Arc(TM) A770 Graphics", false], [D, "Intel", "Intel(R) Arc(TM) A370M Graphics", false], [D, "Intel", "Intel(R) Arc(TM) B580 Graphics", false],
		[D, "Intel", "Intel(R) Arc(TM) Pro A60 Graphics", false],
		[D, "AMD", "AMD Radeon(TM) Graphics", true], [D, "AMD", "AMD Radeon(TM) Vega 8 Graphics", true], [D, "AMD", "AMD Radeon(TM) RX Vega 11 Graphics", true],
		[D, "AMD", "AMD Radeon 780M Graphics", true], [D, "AMD", "AMD Radeon(TM) 8060S Graphics", true], [D, "AMD", "AMD Radeon R7 Graphics", true],
		[D, "AMD", "AMD Radeon RX 580 2048SP", false], [D, "AMD", "AMD Radeon RX 7600M XT", false], [D, "AMD", "AMD Radeon RX 9070 XT", false],
		[D, "AMD", "Radeon RX Vega", false], [D, "AMD", "AMD Radeon R9 290", false],
		[D, "NVIDIA", "NVIDIA GeForce RTX 3050 Laptop GPU", false], [D, "NVIDIA", "NVIDIA GeForce RTX 4090", false],
		[RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "NVIDIA", "NVIDIA Tegra", true], [O, "Qualcomm", "Qualcomm(R) Adreno(TM) X1-85 GPU", true],
		[RenderingDevice.DEVICE_TYPE_CPU, "Microsoft", "Microsoft Basic Render Driver", true], [O, "", "", false]]
	var wrong := PackedStringArray()
	for row in rows:
		if L.integrated_gpu(row[0], row[1], row[2]) != row[3]:
			wrong.append("%s %s" % [row[2], "integrated" if not row[3] else "discrete"])
	check({}, "integrated names", wrong.is_empty(), "%d adapters told apart right%s" % [rows.size(), (" (taken wrongly as: %s)" % ", ".join(wrong)) if not wrong.is_empty() else ""])


## Integrated graphics: passes 1 and 2 no heavier than RETRO's GPU knobs (pass 1 the player's SHARP lowered, so its
## BEFORE predicted), and the pick the same as with SHARP flown: a strong integrated chip (and a discrete card taken
## for one) still ends where it did; a weak one is never flown at SHARP before its pick. And the CHECK of a pick that
## flies slower than their predicted SHARP never "keeps" SHARP (it was never measured).
func integrated_passes() -> void:
	var igpu := {"name": "strong iGPU", "tick": 5.0, "proc": 3.0, "eng": 3.0, "a": 0.8, "b": 0.8}
	var iris := {"name": "Iris Xe class", "tick": 7.0, "proc": 6.0, "eng": 3.0, "a": 2.5, "b": 2.5}
	var desk := {"name": "desktop 4090 (taken as integrated)", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}
	var lap := {"name": "laptop 1060 (taken as integrated)", "tick": 9.3, "proc": 2.6, "eng": 5.4, "a": 1.0, "b": 1.0}
	var cur := _defaults()
	var env0 := {"window": Vector2i(1920, 1080)}
	var rc_retro: Vector2 = L.ref_cost(L.capped(cur, "retro", G.PRESETS), env0)
	for m in [igpu, iris, desk, lap]:
		for hz in [60, 144]:
			var who := "%s @%d Hz" % [m["name"], hz]
			var today := run(m, hz, cur, false, "separate")
			var r := run_capped(m, hz, cur, "retro", "separate")
			var heaviest := 0.0
			for p in r["_passes"]:
				var rc: Vector2 = L.ref_cost(p["sel"], env0)
				heaviest = maxf(heaviest, rc.x + rc.y)
			print("%s: SHARP flown -> %s, target %d, CPU knob %s; RETRO at most -> %s, target %d, CPU knob %s; BEFORE measured %.1f, predicted %.1f" % [who,
				String(today["tier"]).to_upper(), today["target_fps"], String(today["cpufx"]).to_upper(), String(r["tier"]).to_upper(), r["target_fps"], String(r["cpufx"]).to_upper(),
				float(today["before"]["fps"]), float(r["before"]["fps"])])
			check(r, who, heaviest <= rc_retro.x + rc_retro.y + 1e-3, "passes 1 and 2 no heavier than RETRO's GPU settings")
			check(r, who, bool(r["before"].get("predicted", false)) and absf(float(r["before"]["fps"]) - float(today["before"]["fps"])) <= 0.05 * float(today["before"]["fps"]), "BEFORE (SHARP) predicted within 5% of it measured")
			check(r, who, r["tier"] == today["tier"] and r["target_fps"] == today["target_fps"] and r["cpufx"] == today["cpufx"], "the same pick as with SHARP flown")
	# the CHECK: the Iris Xe class's pick flown at half its predicted rate, the GPU twice its time: a lighter pick, never SHARP kept
	var env := {"window": Vector2i(1920, 1080), "refresh": 60.0, "fps_cap": 0, "render_thread": "separate", "pass_cap": "retro"}
	var r2 := run_capped(iris, 60, cur, "retro", "separate")
	var full := cur.duplicate()
	full.merge(r2["sel"], true)
	var s: Dictionary = sim(iris, full, env, false)
	s.merge({"fps": 0.5 * float(s["fps"]), "low1_fps": 0.5 * float(s["low1_fps"]), "gpu_world_ms": 2.0 * float(s["gpu_world_ms"]), "gpu_window_ms": 2.0 * float(s["gpu_window_ms"])}, true)
	var a: Dictionary = L.recheck(r2["_passes"], {"sel": full, "s": s}, r2, cur, G.PRESETS, env)
	check(a, "Iris Xe class check", not a.get("keep", false), "a pick that flies short is never answered with their SHARP kept (it was only predicted)")


## A test that died at SHARP (AutoConfig "died"): the next one's passes no heavier than RETRO, and the pick nothing
## heavier for the GPU than RETRO's at the play size (decide's gpu_ref_cap), on the strong desktop that would pick NATIVE.
func died_cap() -> void:
	var cur := _defaults()
	check({}, "died", L.tier_of(cur, G.PRESETS) == "sharp" and L.tier_of(_preset("native"), G.PRESETS) == "native" and L.tier_of(_preset("potato"), G.PRESETS) == "potato", "SHARP, NATIVE and POTATO's settings read as their tiers")
	var probe: Dictionary = L.capped(cur, "low", G.PRESETS)
	check({}, "died", L.tier_of(probe, G.PRESETS) == "low" and L.lighter_tier("sharp") == "retro" and L.lighter_tier("medium") == "retro" and L.lighter_tier("potato") == "potato" and L.tier_of(_preset("medium"), G.PRESETS) == "medium", "the light probe reads as LOW; under SHARP is RETRO; under POTATO is POTATO")
	check({}, "died", L.lighter_of("retro", "low") == "low" and L.lighter_of("", "retro") == "retro" and L.lighter_of("sharp", "") == "sharp", "the lighter of two ceilings")
	var fsr := cur.duplicate()
	fsr.merge({"res": "fsr1", "aa": "taa"}, true)
	var c: Dictionary = L.capped(fsr, "retro", G.PRESETS)
	check({}, "died", c["res"] == "retro" and c["aa"] == "off" and c["cpufx"] == cur["cpufx"] and c["treehits"] == cur["treehits"], "FSR 1 and TAA under a RETRO ceiling: RETRO's; the CPU knobs untouched")
	var desk := {"name": "desktop 4090, died at SHARP", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}
	var top := cur.duplicate()
	for k in L.GPU_KEYS:
		top[k] = String(G.PRESETS["retro"].get(k, top.get(k, "")))
	var win := Vector2i(1920, 1080)
	var rc: Vector2 = L.ref_cost(top, {"window": win})
	var r := run_capped(desk, 60, cur, "retro", "separate", rc.x + rc.y)
	var full := cur.duplicate()
	full.merge(r["sel"], true)
	var rp: Vector2 = L.ref_cost(full, {"window": win})
	print("died at SHARP: desktop 4090 @60 Hz -> %s, target %d fps, GPU cost %.1f (RETRO's %.1f)" % [String(r["tier"]).to_upper(), r["target_fps"], rp.x + rp.y, rc.x + rc.y])
	check(r, "died", rp.x + rp.y <= rc.x + rc.y + 1e-3 and TIERS_I(r["tier"]) <= TIERS_I("medium"), "the pick (MEDIUM's resolution at most) no heavier for the GPU than RETRO's")


func TIERS_I(t: String) -> int:
	return ["potato", "low", "retro", "medium", "sharp", "native"].find(t)


## run()'s whole run with passes 1 and 2 no heavier than `cap_tier` (scripts/auto_config.gd: integrated graphics, or a
## test that died): pass 1 the player's settings lowered ("own": false when that changed them), the probe likewise.
## ref_cap > 0: the pick's GPU ceiling (gpu_ref_cap). The passes come back in "_passes".
func run_capped(m: Dictionary, hz: int, current: Dictionary, cap_tier: String, rt := "single", ref_cap := 0.0, pick_cap := "") -> Dictionary:
	var env := {"window": Vector2i(1920, 1080), "refresh": float(hz), "fps_cap": 0, "render_thread": rt, "pass_cap": cap_tier, "notes": ["(a note)"]}
	if ref_cap > 0.0:
		env["gpu_ref_cap"] = ref_cap
	if pick_cap != "":
		env["pick_cap"] = pick_cap
	var s1: Dictionary = L.capped(current, cap_tier, G.PRESETS)
	var p1 := {"sel": s1, "s": sim(m, s1, env, false), "own": s1 == current}
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	var p2 := {"sel": probe["sel"], "s": sim(m, probe["sel"], env, false)}
	var r: Dictionary = L.decide([p1, p2], current, G.PRESETS, env)
	r["_passes"] = [p1, p2]
	return r


func _preset(q: String) -> Dictionary:
	var d: Dictionary = (G.PRESETS[q] as Dictionary).duplicate()
	d.merge(G.GFX_DISPLAY_DEFAULTS)
	return d


func _defaults() -> Dictionary:
	var d: Dictionary = (G.PRESETS["sharp"] as Dictionary).duplicate()
	d.merge(G.GFX_DISPLAY_DEFAULTS)
	return d


## One machine's whole run: pass 1 at `current` (uncapped), pass 2 at the probe, the decision.
func run(m: Dictionary, hz: int, current: Dictionary, no_gpu := false, rt := "single") -> Dictionary:
	var env := {"window": Vector2i(1920, 1080), "refresh": float(hz), "fps_cap": 0, "render_thread": rt}
	var p1 := {"sel": current.duplicate(), "s": sim(m, current, env, no_gpu)}
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	var p2 := {"sel": probe["sel"], "s": sim(m, probe["sel"], env, no_gpu)}
	var r: Dictionary = L.decide([p1, p2], current, G.PRESETS, env)
	var ch := PackedStringArray()
	for c in r["changes"]:
		ch.append("%s %s->%s" % c)
	print("%s @%d Hz: pass 1 %.1f fps (GPU %.1f ms), probe %s %.1f fps (GPU %.1f ms) -> %s, CPU knob %s, target %d fps, predicted %.1f fps; CPU side %.1f ms, GPU %.1f / limit %.1f ms; changes: %s" % [
		m["name"], hz, p1["s"]["fps"], L.pass_gpu(p1["s"]), probe["label"], p2["s"]["fps"], L.pass_gpu(p2["s"]), String(r["tier"]).to_upper(), String(r["cpufx"]).to_upper(),
		r["target_fps"], r["after"]["fps"], r["cpu_frame_ms"], r["gpu_ms"], r["gpu_limit_ms"], ", ".join(ch) if not ch.is_empty() else "none"])
	for t in r["reasons"]:
		print("    " + t)
	# every key it sets is a quality knob with a real choice; never a display knob (but RENDER THREAD: it's a
	# CPU cost knob kept out of the presets, applied at the next start)
	for k in r["sel"]:
		if G.GFX[k].get("display", false) and k != "renderthread":
			fails.append("%s: set the display knob %s" % [m["name"], k])
		if not (G.GFX[k]["choices"] as Array).any(func(c): return c[0] == r["sel"][k]):
			fails.append("%s: %s = %s isn't a choice" % [m["name"], k, r["sel"][k]])
	return r


## A machine's pass at `sel`: the same frame model as the decision (frame = F + max(0, G - 0.65 F), F = X + tick x
## ticks(frame)).
func sim(m: Dictionary, sel: Dictionary, env: Dictionary, no_gpu: bool) -> Dictionary:
	var fx := String(sel.get("cpufx", "standard"))
	var tick: float = m["tick"] * float(L.TICK_K[fx]) * L._tree_k(sel)  # (TREE DESTRUCTION RANGE 300 M: a heavier tick)
	var cc: Vector2 = L.cpu_cost(sel, env) * (float(m["tick"]) / L.REF_TICK_MS)
	var proc: float = m["proc"] * float(L.CPU_K[fx]) + cc.x
	var x: float = m["eng"] + proc + cc.y
	var rc: Vector2 = L.ref_cost(sel, env)
	var g: float = m["a"] * rc.x + m["b"] * rc.y
	var op: Vector2 = L.op_frame(x, tick, g, L.overlap(env))
	var n: float = L.ticks_in(op.x, tick)
	return {"fps": 1000.0 / op.x, "low1_fps": 450.0 / op.x, "cpu_mean_ms": proc + tick * n, "cpu_p99_ms": (proc + tick * n) * 2.4,
		"process_ms": proc, "physics_ms": tick * n, "ticks": n, "window": env["window"],
		"gpu_world_ms": 0.0 if no_gpu else g * 0.85, "gpu_window_ms": 0.0 if no_gpu else g * 0.15}


func check(r: Dictionary, who: String, ok: bool, what: String) -> void:
	print("  %s %s: %s" % ["ok  " if ok else "FAIL", who, what])
	if not ok:
		fails.append("%s: %s" % [who, what])


## How strong an integrated chip is (gpu_class): the names in the crash reports and the ones beside them.
func gpu_classes() -> void:
	var D := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var rows := [["Intel", "Intel(R) UHD Graphics 620", "old"], ["Intel", "Intel(R) HD Graphics 630", "old"], ["Intel", "Intel(R) Iris(R) Plus Graphics", "old"], ["Intel", "Intel(R) Graphics", "old"],
		["Intel", "Intel(R) Iris(R) Xe Graphics", "mid"], ["Intel", "Intel(R) Arc(TM) Graphics", "mid"], ["Intel", "Intel(R) Arc(TM) 140V GPU (16GB)", "strong"], ["Intel", "Intel(R) Arc(TM) B390 GPU", "strong"],
		["Intel", "Intel(R) Arc(TM) B580 Graphics", ""], ["AMD", "AMD Radeon(TM) Graphics", "mid"], ["AMD", "AMD Radeon(TM) Vega 8 Graphics", "old"], ["AMD", "AMD Radeon 680M Graphics", "mid"],
		["AMD", "AMD Radeon 780M Graphics", "strong"], ["AMD", "AMD Radeon(TM) 890M Graphics", "strong"], ["AMD", "AMD Radeon(TM) 8060S Graphics", "strong"], ["AMD", "AMD Radeon RX 580 2048SP", ""],
		["NVIDIA", "NVIDIA GeForce RTX 4090", ""], ["Microsoft", "Microsoft Basic Render Driver", "old"]]
	var wrong := PackedStringArray()
	for row in rows:
		var got: String = L.gpu_class(D, row[0], row[1])
		if got != row[2]:
			wrong.append("%s: '%s', not '%s'" % [row[1], got, row[2]])
	check({}, "gpu class", wrong.is_empty(), "%d adapters classed right %s" % [rows.size(), ", ".join(wrong)])


func class_limits() -> void:
	var ok := true
	for row in [["old", 16.0, 0.0, "potato", "low"], ["old", 7.8, 0.0, "potato", "potato"], ["mid", 16.0, 0.0, "low", "retro"], ["mid", 7.8, 0.0, "potato", "low"], ["strong", 32.0, 0.0, "retro", ""],
			["", 32.0, 24564.0, "", ""], ["", 16.0, 2048.0, "low", "retro"], ["", 16.0, 4096.0, "", "sharp"], ["", 16.0, 0.0, "", ""]]:
		var l: Dictionary = L.limits_for(row[0], row[1], row[2])
		ok = ok and l["pass"] == row[3] and l["pick"] == row[4]
	check({}, "limits", ok, "ceilings by class, memory and video memory")


## No knob of a pick over its ceiling's preset, however fast the machine; and the target isn't stepped down for it.
func pick_ceiling() -> void:
	var desk := {"name": "a desktop under a ceiling", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}
	var cur := _defaults()
	cur.merge({"shadows": "high", "vfog": "on"}, true)
	for tier in ["potato", "low", "retro", "sharp"]:
		var r := run_capped(desk, 60 if tier == "sharp" else 144, cur, tier, "separate", 0.0, tier)
		var over := PackedStringArray()
		for k in L.GPU_KEYS:
			if (L.CHOICES[k] as Array).find(r["sel"][k]) > (L.CHOICES[k] as Array).find(G.PRESETS[tier][k]):
				over.append(k)
		check(r, "ceiling " + tier, over.is_empty() and r["tier"] == tier, "nothing over %s's (%s)" % [tier.to_upper(), ", ".join(over)])
		check(r, "ceiling " + tier, int(r["target_fps"]) == (60 if tier == "sharp" else 144), "the target still the screen's (%d)" % r["target_fps"])
		check(r, "ceiling " + tier, (r["sel"].get("shadows", "high") == "off") == (tier != "sharp"), "SHADOWS off under SHARP, the player's own at it")


## A pick on a preset's knobs is the whole preset (until 0.7.12 LIT GROUND, LIGHT SHAFTS, HEAT HAZE and BETA CLARITY stayed on under a POTATO
## pick, and TSF ANIMATION RANGE near under NATIVE): the strongest PC reads NATIVE or better, the weakest all POTATO.
func whole_presets() -> void:
	var weak := {"name": "weak iGPU", "tick": 8.2, "proc": 13.0, "eng": 2.0, "a": 4.33, "b": 4.33}
	var r := run_capped(weak, 60, _defaults(), "potato", "separate", 0.0, "potato")
	var off := PackedStringArray()
	for k in G.PRESETS["potato"]:
		if String(r["sel"].get(k, G.PRESETS["potato"][k])) != String(G.PRESETS["potato"][k]):
			off.append(k)
	check(r, "whole POTATO", off.is_empty(), "every knob of POTATO's (%s)" % ", ".join(off))
	var top := run({"name": "desktop 4090", "tick": 3.0, "proc": 1.5, "eng": 1.5, "a": 0.1, "b": 0.1}, 60, _defaults())
	check(top, "whole NATIVE", top["sel"]["tsfanim"] == "far" and top["sel"]["litground"] == "on", "TSF ANIMATION RANGE FAR and LIT GROUND on")
	check(top, "whole NATIVE", top["limit"] == "none", "nothing holds it back (%s)" % top["limit"])


## Room for the biggest missions: across CPUs and GPUs, a pick with a target holds it there too, by its own estimate; and one with
## none to spare isn't marked down for it (the target and a clear picture come first).
func mission_room() -> void:
	var short := 0
	var none := 0
	var n := 0
	for hz in [60, 144]:
		for c in 8:
			for g in 8:
				var m := {"name": "cpu %d gpu %d" % [c, g], "tick": 2.5 + c, "proc": 1.5 + 0.8 * c, "eng": 1.5 + 0.4 * c, "a": 0.1 + 0.25 * g, "b": 0.1 + 0.25 * g}
				var r := run_quiet(m, hz, _defaults(), "separate")
				n += 1
				if int(r["target_fps"]) <= 60 and not r["reserved"]:
					none += 1
				elif r["tier"] != "potato" and float(r["mission"]["fps"]) < 0.97 * minf(float(r["target_fps"]), 60.0):
					short += 1
					print("    short: %s @%d Hz -> %s, target %d, missions %.1f" % [m["name"], hz, r["tier"], r["target_fps"], r["mission"]["fps"]])
	# (a strong card behind a CPU that just holds 60 in the fly-through: RETRO at a target of 50, a run of 2026-12-23)
	var edge := {"name": "a CPU at the edge", "tick": 6.0, "proc": 2.2, "eng": 2.2, "a": 0.1, "b": 0.1}
	var e := run_quiet(edge, 60, _defaults(), "separate")
	check(e, "mission room", e["tier"] in ["native", "sharp"] and int(e["target_fps"]) == 60, "a CPU at the edge keeps its clear picture and 60 fps (%s, %d)" % [e["tier"], e["target_fps"]])
	check({}, "mission room", short == 0, "%d machines: the target holds in the biggest missions (%d short, %d with no room to keep)" % [n, short, none])


## A ceiling at the bottom: the probe is pass 1 again, so it isn't flown, and one pass still gives a pick.
func one_pass() -> void:
	var uhd := {"name": "UHD 620", "tick": 7.0, "proc": 6.0, "eng": 3.0, "a": 4.0, "b": 4.0}
	var env := {"window": Vector2i(1920, 1080), "refresh": 60.0, "fps_cap": 0, "render_thread": "separate", "pass_cap": "potato", "pick_cap": "low"}
	var s1: Dictionary = L.capped(_defaults(), "potato", G.PRESETS)
	var p1 := {"sel": s1, "s": sim(uhd, s1, env, false), "own": false}
	check({}, "one pass", L.probe_for(p1, G.PRESETS, env)["same"], "no second flight at POTATO")
	var r: Dictionary = L.decide([p1], _defaults(), G.PRESETS, env)
	print("UHD 620, one pass -> %s, CPU knob %s, target %d fps, limit %s, predicted %.1f fps" % [String(r["tier"]).to_upper(), r["cpufx"], r["target_fps"], r["limit"], r["after"]["fps"]])
	check(r, "one pass", r["tier"] in ["low", "potato"], "a pick of LOW or POTATO")
	env["pass_cap"] = "low"
	var s2: Dictionary = L.capped(_defaults(), "low", G.PRESETS)
	var pr: Dictionary = L.probe_for({"sel": s2, "s": sim(uhd, s2, env, false)}, G.PRESETS, env)
	check({}, "one pass", not pr["same"] and pr["sel"]["res"] == "potato", "GPU-bound at LOW: the probe goes to POTATO")
	check({}, "one pass", not L.probe_for({"sel": _defaults(), "s": sim(uhd, _defaults(), {"window": Vector2i(1920, 1080), "render_thread": "separate"}, false)}, G.PRESETS, {"window": Vector2i(1920, 1080)})["same"], "no ceiling: always a second flight")


func deaths() -> void:
	check({}, "deaths", not L.death_is_load({"gpu_ms": 0.71, "frame_ms": 2.06}, ""), "an RTX 4090 at 0.7 ms of a 2 ms frame: not the graphics load")
	check({}, "deaths", L.death_is_load({}, "") and L.death_is_load({"gpu_ms": 9.0, "frame_ms": 10.0}, "") and L.death_is_load({"gpu_ms": 0.7, "frame_ms": 2.0}, "mid"), "nothing measured, GPU-bound, or integrated: the load")


func safe_picks() -> void:
	for row in [["potato", 4, "potato"], ["low", 8, "low"]]:
		var r: Dictionary = L.safe_pick(_defaults(), G.PRESETS, row[0], row[1])
		var bad := PackedStringArray()
		for k in r["sel"]:
			if not (G.GFX[k]["choices"] as Array).any(func(c): return c[0] == r["sel"][k]):
				bad.append(k)
		check({}, "safe", bad.is_empty() and r["cpufx"] == row[2] and r["sel"]["res"] == row[0], "%s on %d threads (%s)" % [row[0].to_upper(), row[1], ", ".join(bad)])
	var pot: Dictionary = L.safe_pick(_preset("potato"), G.PRESETS, "potato", 4)
	check({}, "safe", (pot["changes"] as Array).is_empty(), "already on POTATO: no changes")


func adapters() -> void:
	var k := "HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}\\000"
	var mem := "\r\n%s0\r\n    HardwareInformation.qwMemorySize    REG_QWORD    0x5ff400000\r\n\r\nEnd of search: 1 match(es) found.\r\n" % k
	var desc := "\r\n%s0\r\n    DriverDesc    REG_SZ    NVIDIA GeForce RTX 4090\r\n\r\n%s1\r\n    DriverDesc    REG_SZ    Intel(R) UHD Graphics 730\r\n\r\n%s2\r\n    DriverDesc    REG_SZ    Meta Virtual Monitor\r\n" % [k, k, k]
	var a: Dictionary = L.parse_adapters(mem, desc)
	check({}, "adapters", absf(float(a.get("NVIDIA GeForce RTX 4090", 0.0)) - 24564.0) < 1.0 and a.get("Intel(R) UHD Graphics 730") == 0.0 and a.size() == 3, "the registry's text read: %s" % a)
	check({}, "adapters", L.other_discrete(a.keys(), "old") == "NVIDIA GeForce RTX 4090" and L.other_discrete(a.keys(), "") == "" and L.other_discrete(["Intel(R) UHD Graphics 730", "Meta Virtual Monitor"], "old") == "", "a discrete card pointed out only from integrated graphics")
	check({}, "adapters", L.parse_adapters("", "").is_empty(), "nothing read: nothing known")


func advice_lines() -> void:
	var quiet: Array = L.advice({"limit": "none", "cls": "", "ram_free_gb": 20.0, "vram_mb": 24564.0, "video_mb": 2469.0, "target": 60, "refresh": 60.0, "caps": [30, 60, 90, 120, 144, 0], "window": Vector2i(1920, 1080)})
	check({}, "advice", quiet.is_empty(), "a strong PC is told nothing (%s)" % [quiet])
	var a: Array = L.advice({"limit": "gpu", "cls": "", "ram_free_gb": 1.4, "vram_mb": 4096.0, "video_mb": 3246.0, "heavy_models": true, "target": 75, "mission_fps": 67.0, "refresh": 144.0, "caps": [30, 60, 90, 120, 144, 0], "window": Vector2i(3840, 2160)})
	for t in a:
		print("    " + t)
	check({}, "advice", a.size() == 4 and String(a[3]).contains("FPS CAP to 60"), "low memory, full video memory, 4K and an uneven target each get a line")
	var b: Array = L.advice({"limit": "both", "cls": "old", "other_gpu": "NVIDIA GeForce GTX 1650", "target": 60, "refresh": 60.0})
	check({}, "advice", b.size() == 1 and String(b[0]).contains("GTX 1650"), "the wrong graphics card comes first")


## run() without its printing.
func run_quiet(m: Dictionary, hz: int, current: Dictionary, rt: String) -> Dictionary:
	var env := {"window": Vector2i(1920, 1080), "refresh": float(hz), "fps_cap": 0, "render_thread": rt}
	var p1 := {"sel": current.duplicate(), "s": sim(m, current, env, false)}
	var probe: Dictionary = L.probe_for(p1, G.PRESETS, env)
	return L.decide([p1, {"sel": probe["sel"], "s": sim(m, probe["sel"], env, false)}], current, G.PRESETS, env)
