class_name AutoConfig
extends RefCounted
## AUTO-CONFIGURE GRAPHICS (the main menu, and SETTINGS > GRAPHICS): the FPS benchmark's fly-through
## (data/debug_scenes.json bench_flythrough: the full battle on rails, seed 1337) flown twice, shortened, then the
## settings picked for this PC (scripts/auto_config_logic.gd) and shown before / after (scripts/auto_config_panel.gd).
##   PASS 1  the player's own settings (the "before", measured);
##   PASS 2  a probe (AutoConfigLogic.probe_for): pass 1 GPU-bound: the light GPU settings (the CPU side measured
##           clean); otherwise the heavy ones (how this GPU scales);
##   PASS 3  the CHECK: the pick itself, flown (skipped when it changes nothing that can be tried now). It held:
##           the "after", measured. It fell short of the prediction (AutoConfigLogic.recheck): the pick steps
##           down once, and the results say so. Slower than pass 1: the player's own settings stay ("keep");
##   VERIFY  (optional, from the results) one pass at the picks: the "after", measured.
## Every pass runs uncapped (VSYNC off, FPS CAP unlimited) and never saves a thing: the settings are a trial
## (Game.gfx_trial); the player's own come back at the end, on Esc (cancel) or if anything else leaves the
## scene. Only APPLY (the results) saves, as the settings page does (Game.set_gfx_many).
## State lives here (static) across the scene changes: menu -> main.tscn (pass 1) -> reload (pass 2) -> menu.
## A weak graphics chip isn't pushed over by the test (plan()): integrated graphics, by how strong they are and the PC's
## memory, and cards with little of their own have ceilings (AutoConfigLogic.limits_for) on what passes 1 and 2 fly
## (pass 1 then isn't the player's own: the BEFORE is predicted) and on the pick. A probe that would fly pass 1's settings
## again isn't flown.
## A pass that never ended (the game crashed, froze or was killed in it: user://autoconfig_state.json "running", left
## behind) is remembered for that graphics card, whatever the renderer, until the driver or the game changes ("died"):
## later tests, and the pick, stay one tier under it, unless the card was hardly working (AutoConfigLogic.death_is_load).
## After one, and on the weaker integrated chips, the intro offers SAFE SETTINGS without a flight (safe()). 0.7.7, Sentry NDIV-24: an Iris Xe lost its device in pass 1
## at SHARP; an integrated "Arc(TM) Graphics" froze there, and froze again in the same pass after the restart.
## Tests: --autoconfig-pass=<s> (each pass's length), --autoconfig-warm=<s> (the warm-up lock's minimum),
## --autoconfig-gpu=integrated|old|mid|strong|discrete (the graphics taken as that; integrated: strong),
## --autoconfig-ram=<GB>, --autoconfig-vram=<MB>, --autoconfig-state=<file> (the record's file),
## --autoconfig-lit-short (the check with Xinba's lighting on counts as short).

const SCENE := "bench_flythrough"
const PASS_S := 45.0
const WARM_S := 3.0
const STATE_FILE := "autoconfig_state.json"

enum { IDLE, RUN, VERIFY, DONE }

static var state := IDLE
static var passes: Array = []  # [{"sel", "s", "label"}] flown so far
static var pass_n := 0  # this pass (1-based)
static var pass_of := 2
static var label := ""  # this pass's settings, in words
static var result := {}  # AutoConfigLogic.decide's
static var verified := {}  # the VERIFY pass's summary ({}: none)
static var own := {}  # the player's gfx_sel when it began
static var checking := false  # this pass is the CHECK (the pick itself)
static var stepped := {}  # the CHECK fell short: AutoConfigLogic.recheck's "stepped" (the first pick, measured) ({}: it held, or none flown)
static var first_own := true  # pass 1 flew the player's own settings (false: their GPU knobs lowered to `cap`)
static var cap := ""  # plan()'s: the heaviest GPU tier passes 1 and 2 fly ("": no ceiling)
static var died := {}  # plan()'s: a pass on this graphics card that never ended ({}: none)
static var integrated := false  # plan()'s
static var limits := {}  # plan()'s whole answer, this run's
static var _adapters_seen := {}  # adapters()'s ("read": true once it's been)
## XINBA'S LIGHTING (XinbaLighting): passes 1 and 2 fly the player's own (off under a ceiling), so its cost is in the measurements;
## the CHECK flies it as the pick's tier has it. It fell short with it on: off, and the pick is flown once more without it.
static var light := false  # what the pick has
static var light_own := false  # the player's when it began
static var light_cut := false  # the CHECK dropped it
static var _marked := ""  # the session that marked a pass running in the record's file ("": none yet)
## Tests (menu.gd --menu-test=DIR:autoconfig): a windowed run's banner shot goes here; cancel_at: Esc pressed
## (a real key event) that many s into pass 1.
static var shots_dir := ""
static var cancel_at := -1.0


static func pass_secs() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-pass="):
			return maxf(float(a.get_slice("=", 1)), 3.0)
	return PASS_S


static func warm_secs() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-warm="):
			return float(a.get_slice("=", 1))
	return WARM_S


static func active() -> bool:
	return state == RUN or state == VERIFY


## The passes' own display knobs: uncapped, whatever the player's are.
static func _uncapped(sel: Dictionary) -> Dictionary:
	var s := sel.duplicate()
	s["vsync"] = "off"
	s["fps_cap"] = "0"
	return s


## START (the explanation screen): pass 1 at the player's own settings (their GPU knobs no heavier than plan()'s
## ceiling). The caller leaves for main.tscn.
static func begin() -> void:
	Game.gfx_trial_end()
	own = Game.gfx_sel.duplicate()
	passes = []
	result = {}
	verified = {}
	checking = false
	stepped = {}
	state = RUN
	pass_n = 1
	pass_of = 3
	var p := plan()
	cap = p["cap"]
	died = p["died"]
	integrated = p["integrated"]
	limits = p
	light_own = XinbaLighting.can() and XinbaLighting.saved()
	light = light_own
	light_cut = false
	LogBatch.out("AUTOCONFIG this PC: %s / %s%s, video memory %s, RAM %.1f GB (%.1f free), %d threads; passes at most %s, probe %s, pick %s%s" % [RenderingServer.get_video_adapter_vendor(),
		RenderingServer.get_video_adapter_name(), (" (integrated, %s)" % p["cls"]) if integrated else "", ("%.0f MB" % float(p["vram_mb"])) if float(p["vram_mb"]) > 0.0 else "unknown", _ram_gb("physical"),
		_ram_gb("free"), OS.get_processor_count(), _cap_word(cap), _cap_word(p["probe"]), _cap_word(p["pick"]), ("; Windows also lists %s" % p["other_gpu"]) if p["other_gpu"] != "" else ""])
	var first := _uncapped(own)
	if cap != "":
		var c := AutoConfigLogic.capped(first, cap, Game.PRESETS)
		first_own = c == first
		first = c
	else:
		first_own = true
	var why := ""
	if integrated:
		why = "integrated graphics (%s / %s)" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]
	elif cap != "" and float(p["vram_mb"]) > 0.0:
		why = "a graphics card with %.0f MB of its own memory" % float(p["vram_mb"])
	if not died.is_empty():
		why += ("; " if why != "" else "") + "pass %d of an earlier test on this graphics card never ended (%s, %s)" % [int(died.get("pass", 0)), String(died.get("tier", "")).to_upper(), String(died.get("when", ""))]
	if first_own:
		label = "YOUR CURRENT SETTINGS (%s)" % Game.quality_label()
		LogBatch.out("AUTOCONFIG begin: pass 1 of 3 at the player's settings (%s), %.0f s a pass%s" % [Game.quality_label(), pass_secs(),
			(", passes 1 and 2 no heavier than %s's GPU settings: %s" % [cap.to_upper(), why]) if cap != "" else ""])
	else:
		label = "%s'S GPU SETTINGS AT MOST (YOURS: %s)" % [cap.to_upper(), Game.quality_label()]
		LogBatch.out("AUTOCONFIG begin: pass 1 of 3 at %s's GPU settings at most, lighter than the player's (%s): %s; %.0f s a pass" % [cap.to_upper(), Game.quality_label(), why, pass_secs()])
	_select(first, light_own and cap == "")


## RUN AGAIN TO VERIFY (the results): one pass at the picks.
static func begin_verify() -> void:
	if result.is_empty():
		return
	var sel := own.duplicate()
	sel.merge(result["sel"], true)
	state = VERIFY
	checking = false
	pass_n = 1
	pass_of = 1
	verified = {}
	label = "THE NEW SETTINGS (ONE MORE CHECK)"
	_select(_uncapped(sel), light)
	LogBatch.out("AUTOCONFIG verify: one pass at the picks")


static func _select(sel: Dictionary, lit: bool) -> void:
	Game.gfx_trial(sel)
	XinbaLighting.trial(lit)
	DebugScenes.select(SCENE)
	DebugScenes.menu_page = false
	_mark_running(sel)


## FpsBench's results, in an auto-configure pass: the next pass, or the decision and back to the menu.
static func pass_done(bench: Node, summary: Dictionary) -> void:
	var tree := bench.get_tree()
	var win := UiScale.win_px(tree.root)
	var flown := {"sel": Game.gfx_sel.duplicate(), "s": summary, "label": label, "win": win}
	LogBatch.out("AUTOCONFIG pass %d of %d done: %.1f fps, 1%% low %.1f, CPU %.2f ms (process %.2f, physics %.2f, %.2f ticks a frame), GPU %.2f ms, waiting on neither %.1f ms, video memory %.0f MB (peak %.0f), %dx%d (%s)" % [pass_n, pass_of,
		float(summary.get("fps", 0.0)), float(summary.get("low1_fps", 0.0)), float(summary.get("cpu_mean_ms", 0.0)), float(summary.get("process_ms", 0.0)),
		float(summary.get("physics_ms", 0.0)), float(summary.get("ticks", 0.0)), AutoConfigLogic.pass_gpu(summary), AutoConfigLogic.stall_ms(summary),
		float(summary.get("mem_video_mb", 0.0)), float(summary.get("mem_video_peak_mb", 0.0)), win.x, win.y, label])
	if state == VERIFY:
		verified = summary
		state = DONE
		_to_menu(tree)
		return
	var env := _run_env(tree)
	if passes.is_empty():
		flown["own"] = first_own
	if checking:
		checking = false
		var again := AutoConfigLogic.recheck(passes, flown, result, own, Game.PRESETS, env)
		if light and (not again.is_empty() or "--autoconfig-lit-short" in OS.get_cmdline_user_args()):
			light = false
			light_cut = true
			LogBatch.out("AUTOCONFIG check: the pick fell short with Xinba's lighting on (%.1f fps): flown again without it" % float(summary.get("fps", 0.0)))
			_check(tree)
			return
		if again.is_empty():
			verified = summary
			LogBatch.out("AUTOCONFIG check: the pick held (%.1f fps measured)" % float(summary.get("fps", 0.0)))
		elif again.get("keep", false):
			result = again
			light = light_own  # (theirs stays too)
			stepped = again["stepped"]
			LogBatch.out("AUTOCONFIG check: the pick flew slower than the player's own settings (%.1f fps, theirs %.1f; waiting %.1f ms a frame): theirs stay" % [
				float(stepped["fps"]), float(again["before"]["fps"]), float(stepped["stall"])])
		else:
			result = again
			stepped = again["stepped"]
			LogBatch.out("AUTOCONFIG check: the pick fell short (%.1f fps measured, %.1f predicted; GPU %.2f ms, %.2f predicted): stepped down to %s, CPU knob %s, target %d fps, predicted %.1f fps" % [
				float(stepped["fps"]), float(stepped["pred"]), float(stepped["gpu"]), float(stepped["gpu_pred"]), String(result["tier"]).to_upper(), String(result["cpufx"]).to_upper(),
				int(result["target_fps"]), float(result["after"]["fps"])])
			for r in result["reasons"]:
				LogBatch.out("AUTOCONFIG   " + r)
		state = DONE
		_to_menu(tree)
		return
	passes.append(flown)
	if passes.size() == 1:
		var probe := AutoConfigLogic.probe_for(passes[0], Game.PRESETS, env)
		if not probe["same"]:
			pass_n = 2
			label = String(probe["label"])
			_select(_uncapped(probe["sel"]), light_own and cap == "")
			tree.paused = false
			tree.reload_current_scene.call_deferred()
			return
		pass_of = 2
		LogBatch.out("AUTOCONFIG no second measuring pass: it would fly pass 1's settings again")
	result = AutoConfigLogic.decide(passes, own, Game.PRESETS, env)
	LogBatch.out("AUTOCONFIG decided: %s, CPU knob %s, target %d fps, %d change(s); measured %s, predicted for %s (%s): %.1f fps, GPU %.2f / limit %.2f ms, knobs' CPU %.2f / %.2f ms" % [
		String(result["tier"]).to_upper(), String(result["cpufx"]).to_upper(), int(result["target_fps"]), (result["changes"] as Array).size(),
		str(result["pass_window"]), str(result["play_window"]), String(result["window_note"]), float(result["after"]["fps"]), float(result["gpu_ms"]),
		float(result["gpu_limit_ms"]), float(result["cpu_ms"]), float(result["cpu_limit_ms"])])
	for r in result["reasons"]:
		LogBatch.out("AUTOCONFIG   " + r)
	# The CHECK: the pick itself (RENDER THREAD can't be tried in this run: a pick that changes nothing else was pass 1).
	light = XinbaLighting.can() and XinbaLighting.fits(String(result["tier"]))
	var tries := light != light_own
	for c in result["changes"]:
		tries = tries or String(c[0]) != "renderthread"
	if tries:
		pass_n = passes.size()
		_check(tree)
		return
	state = DONE
	_to_menu(tree)


## The CHECK's flight: the pick, with his lighting as `light` has it.
static func _check(tree: SceneTree) -> void:
	checking = true
	pass_n += 1
	pass_of = maxi(pass_of, pass_n)
	label = "THE NEW SETTINGS (CHECKING)"
	var sel := own.duplicate()
	sel.merge(result["sel"], true)
	_select(_uncapped(sel), light)
	tree.paused = false
	tree.reload_current_scene.call_deferred()


## Esc in a pass: nothing changed, back to the menu.
static func cancel(tree: SceneTree) -> void:
	LogBatch.out("AUTOCONFIG cancelled in pass %d" % pass_n)
	state = IDLE
	passes = []
	result = {}
	checking = false
	_to_menu(tree)


## The menu found a run it didn't finish (left some other way): the player's own settings back.
static func abandon() -> void:
	if active():
		LogBatch.out("AUTOCONFIG abandoned in pass %d" % pass_n)
		state = IDLE
		XinbaLighting.trial(XinbaLighting.saved())
	Game.gfx_trial_end()
	_clear_running()


static func _to_menu(tree: SceneTree) -> void:
	_clear_running()
	Game.gfx_trial_end()
	XinbaLighting.trial(XinbaLighting.saved())
	DebugScenes.clear()
	DebugScenes.menu_page = false
	tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.change_scene_to_file.call_deferred("res://menu.tscn")


## APPLY: the picks saved (the settings page's way).
static func apply() -> void:
	if not result.is_empty():
		Game.set_gfx_many(result["sel"])
		LogBatch.out("AUTOCONFIG applied: %s %s" % [Game.quality_label(), result["sel"]])
		if XinbaLighting.can():
			XinbaLighting.choose(light)
			LogBatch.out("AUTOCONFIG Xinba's lighting: %s" % ("on" if light else "off"))
	state = IDLE


## SAFE SETTINGS, NO TEST (the intro, where plan() offers it): a light pick by the kind of PC, nothing flown. The caller
## shows the results.
static func safe() -> void:
	Game.gfx_trial_end()
	own = Game.gfx_sel.duplicate()
	limits = plan()
	died = limits["died"]
	integrated = limits["integrated"]
	passes = []
	verified = {}
	stepped = {}
	checking = false
	var tier := AutoConfigLogic.lighter_of("low", String(limits["pick"]))
	light_own = XinbaLighting.can() and XinbaLighting.saved()
	light = false  # (LOW at most)
	light_cut = false
	result = AutoConfigLogic.safe_pick(own, Game.PRESETS, tier, OS.get_processor_count())
	state = DONE
	LogBatch.out("AUTOCONFIG safe settings, no test: %s, CPU knob %s, %d change(s)" % [tier.to_upper(), String(result["cpufx"]).to_upper(), (result["changes"] as Array).size()])


## The results' WHAT YOU CAN DO (AutoConfigLogic.advice).
static func advice_lines(tree: SceneTree) -> Array[String]:
	var env := env_now(tree)
	var video := 0.0
	var stall := float(stepped.get("stall", 0.0))
	for p in passes:
		video = maxf(video, float(p["s"].get("mem_video_peak_mb", 0.0)))
		stall = maxf(stall, AutoConfigLogic.stall_ms(p["s"]))
	video = maxf(video, float(verified.get("mem_video_peak_mb", 0.0)))
	var caps: Array = []
	for c in Game.GFX["fps_cap"]["choices"]:
		caps.append(int(c[2]))
	return AutoConfigLogic.advice({"limit": result.get("limit", ""), "cls": limits.get("cls", ""), "other_gpu": limits.get("other_gpu", ""), "crashed": limits.get("odd_death", false),
		"ram_free_gb": _ram_gb("free"), "vram_mb": limits.get("vram_mb", 0.0), "video_mb": video, "stall": stall,
		"target": result.get("target_fps", 0), "mission_fps": (result.get("mission", {}) as Dictionary).get("fps", 0.0), "refresh": env["refresh"] if float(env["refresh"]) > 0.0 else 60.0, "caps": caps, "fps_cap": env["fps_cap"], "window": env["window"],
		"heavy_models": String(own.get("streettrees", "light")) == "detailed" or String(own.get("armymodels", "light")) == "detailed"})


## KEEP MY CURRENT SETTINGS.
static func keep() -> void:
	Game.gfx_trial_end()
	state = IDLE
	LogBatch.out("AUTOCONFIG kept the player's settings")


## The size the player plays at, which the pick is predicted for (the passes fly in whatever window there is now;
## the GPU's work grows with the pixels, the CPU's animation detail with the picture's height): BORDERLESS /
## FULLSCREEN the screen; WINDOWED the window maximized (the most it can be: a smaller window only runs faster;
## the Developer's laptop 2026-10-23: the passes ran in a 1280x720 window, the game was played maximized at
## 1920x1009). Tests (automated runs never touch the window): this window, or --autoconfig-play=WxH.
## Returns {"size": Vector2i, "note": the words for the results}.
static func play_window(tree: SceneTree) -> Dictionary:
	var cur := UiScale.win_px(tree.root)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-play="):
			var v := a.get_slice("=", 1)
			return {"size": Vector2i(maxi(int(v.get_slice("x", 0)), 1), maxi(int(v.get_slice("x", 1)), 1)), "note": "--autoconfig-play"}
	if DisplayServer.get_name() == "headless" or Game.automated():
		return {"size": cur, "note": "this window"}
	var scr := DisplayServer.window_get_current_screen()
	var mode := String(own.get("window", Game.gfx_sel.get("window", "windowed")))
	if mode != "windowed":
		return {"size": DisplayServer.screen_get_size(scr), "note": "WINDOW MODE %s: the whole screen" % mode.to_upper()}
	var ws := DisplayServer.window_get_size()
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED:
		return {"size": ws, "note": "your window, maximized"}
	var deco := DisplayServer.window_get_size_with_decorations() - ws
	var mx := DisplayServer.screen_get_usable_rect(scr).size - Vector2i(0, maxi(deco.y, 0))
	if mx.x * mx.y > ws.x * ws.y:
		return {"size": mx, "note": "your window maximized: the most it can be, a smaller window only runs faster"}
	return {"size": ws, "note": "your window"}


static func env_now(tree: SceneTree) -> Dictionary:
	var hz := -1.0
	if DisplayServer.get_name() != "headless":
		hz = DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	var win := UiScale.win_px(tree.root)
	var play := play_window(tree)
	return {"window": play["size"], "window_note": play["note"], "pass_window": win, "refresh": hz, "fps_cap": int(String(own.get("fps_cap", "0"))),
		"render_thread": RenderThread.running()}


## env_now's, and this run's ceilings: the probe's (pass_cap, probe_cap), the pick's (pick_cap), and the reasons' lines on why.
static func _run_env(tree: SceneTree) -> Dictionary:
	var env := env_now(tree)
	var notes: Array[String] = []
	if cap != "":
		env["pass_cap"] = cap
	if String(limits.get("probe", "")) != "":
		env["probe_cap"] = limits["probe"]
	if String(limits.get("pick", "")) != "":
		env["pick_cap"] = limits["pick"]
	if cap == "" and float(limits.get("vram_mb", 0.0)) > 0.0 and String(limits.get("pick", "")) != "":
		notes.append("This card has %.0f GB of its own memory: %s's GPU settings are the most it's given." % [float(limits["vram_mb"]) / 1024.0, String(limits["pick"]).to_upper()])
	if integrated and cap != "":
		notes.append("Integrated graphics (%s): the test flies %s's GPU settings at most before it checks its pick, so the chip isn't overloaded by the test.%s" % [
			RenderingServer.get_video_adapter_name(), cap.to_upper(), "" if first_own else " Your own settings weren't flown: their BEFORE is predicted."])
	if integrated and String(limits.get("pick", "")) != "":
		notes.append("%s's GPU settings are the most this chip is given, whatever it measured: heavier ones have crashed PCs like this." % String(limits["pick"]).to_upper())
	if not died.is_empty() and cap != "" and not limits.get("odd_death", false):
		notes.append("The game crashed or froze in an earlier test on this graphics card, at %s (pass %d): this one, and the pick, stay at %s's GPU settings or lighter.%s" % [
			String(died.get("tier", "")).to_upper(), int(died.get("pass", 0)), cap.to_upper(), "" if first_own or integrated else " Your own settings weren't flown: their BEFORE is predicted."])
	env["notes"] = notes
	return env


## What this PC's test flies (the intro says it, begin() does it): {"cap": the heaviest GPU tier of passes 1 and 2,
## "probe": of pass 2 alone, "pick": of the pick ("": none), "integrated", "cls" (AutoConfigLogic.gpu_class), "vram_mb",
## "other_gpu" (a discrete card Windows lists while the game runs on integrated graphics), "died": the record of a pass
## that never ended on this graphics card ({}: none, or it was before a new driver or a new version of the game),
## "odd_death": it wasn't the graphics load, "safe": SAFE SETTINGS offered}. A pass that died: the tier under it (the
## lighter of the two); a later death under that walks it down again.
static func plan() -> Dictionary:
	var st := _load_state()
	if _fold(st):
		_save_state(st)
	var cls := _gpu_class()
	var ad := adapters()
	var mine := RenderingServer.get_video_adapter_name()
	var vram := float(ad.get(mine, 0.0)) if cls == "" else 0.0
	var ram := _ram_gb("physical")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-vram="):
			vram = float(a.get_slice("=", 1))
		elif a.begins_with("--autoconfig-ram="):
			ram = float(a.get_slice("=", 1))
	var out := AutoConfigLogic.limits_for(cls, ram, vram)
	var d: Dictionary = st.get("died", {})
	if _card_of(d) != _card() or String(d.get("game", "")) != Version.number() or String(d.get("driver", "")) != _driver():
		d = {}
	var odd := not d.is_empty() and not AutoConfigLogic.death_is_load(d, cls)
	if not d.is_empty() and not odd:
		var under := AutoConfigLogic.lighter_tier(String(d.get("tier", "potato")))
		out["pass"] = AutoConfigLogic.lighter_of(out["pass"], under)
		out["pick"] = AutoConfigLogic.lighter_of(out["pick"], under)
	return {"cap": out["pass"], "probe": out["probe"], "pick": out["pick"], "integrated": cls != "", "cls": cls, "vram_mb": vram, "died": d, "odd_death": odd,
		"other_gpu": AutoConfigLogic.other_discrete(ad.keys(), cls), "safe": cls in ["old", "mid"] or (not d.is_empty() and not odd)}


## The intro's words on pass 1.
static func pass1_words(p: Dictionary) -> String:
	var c := String(p["cap"])
	if c == "" or AutoConfigLogic.capped(Game.gfx_sel, c, Game.PRESETS) == Game.gfx_sel:
		return "FLIGHT 1 uses your current settings (%s)." % Game.quality_label()
	return "FLIGHT 1 uses %s's graphics settings, lighter than yours (%s), so the test doesn't overload your graphics." % [c.to_upper(), Game.quality_label()]


static func _cap_word(t: String) -> String:
	return t.to_upper() if t != "" else "anything"


static func _ram_gb(what: String) -> float:
	return float(OS.get_memory_info().get(what, 0)) / 1073741824.0


static func _integrated() -> bool:
	return _gpu_class() != ""


static func _gpu_class() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-gpu="):
			var v := a.get_slice("=", 1)
			return {"integrated": "strong", "discrete": ""}.get(v, v)
	return AutoConfigLogic.gpu_class(RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name())


## Windows' graphics cards and their own memory in MB (its registry: the engine only knows what's in use), read once.
static func adapters() -> Dictionary:
	if not _adapters_seen.has("read"):
		_adapters_seen = {"read": true, "list": {}}
		if OS.get_name() == "Windows":
			var key := "HKLM\\SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}"
			var mem := []
			var desc := []
			OS.execute("reg", ["query", key, "/s", "/v", "HardwareInformation.qwMemorySize"], mem)  # (its exit code: 1 when a card says none)
			OS.execute("reg", ["query", key, "/s", "/v", "DriverDesc"], desc)
			_adapters_seen["list"] = AutoConfigLogic.parse_adapters("".join(mem), "".join(desc))
	return _adapters_seen["list"]


static func _card() -> String:
	return "%s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]


## A record's card (0.7.8-0.7.11's: "vendor / name (renderer)").
static func _card_of(rec: Dictionary) -> String:
	var g := String(rec.get("gpu", ""))
	return String(rec.get("card", g.left(g.rfind(" (")) if g.contains(" (") else g))


static func _driver() -> String:
	return String(Crash._lock.get("driver", ""))  # (asked for on Crash's thread at startup: it can take seconds)


static func _state_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoconfig-state="):
			return a.get_slice("=", 1)
	return Crash.test_path(STATE_FILE) if Crash.testing else "user://" + STATE_FILE


static func _load_state() -> Dictionary:
	var path := _state_path()
	if not FileAccess.file_exists(path):
		return {}
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(path)) != OK or not js.data is Dictionary:
		return {}
	return js.data


static func _save_state(st: Dictionary) -> void:
	var f := FileAccess.open(_state_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(st, "\t"))
		f.close()


## This pass, marked running before its scene loads (a clean end, cancel, Esc or quit takes the mark off).
static func _mark_running(sel: Dictionary) -> void:
	var st := _load_state()
	_fold(st)
	st["running"] = {"session": Crash.session_id, "card": _card(), "renderer": RenderingServer.get_current_rendering_driver_name(), "driver": _driver(), "game": Version.number(),
		"pass": pass_n, "label": label, "sel": sel.duplicate(), "phase": "loading",
		"when": Time.get_datetime_string_from_system(false, true)}
	if not passes.is_empty():
		var s: Dictionary = passes[-1]["s"]
		st["running"].merge({"gpu_ms": AutoConfigLogic.pass_gpu(s), "frame_ms": AutoConfigLogic.pass_frame(s)})  # (how hard the last pass worked it: death_is_load)
	_save_state(st)
	Crash.note_test("pass %d of %d, %s, loading" % [pass_n, pass_of, label])
	if _marked == "":
		_marked = Crash.session_id
		Crash.at_quit(AutoConfig._clear_running)  # (quitting cleanly mid-pass isn't a death)


## The pass's phase ("warming up", "flying"; FpsBench), in the record and for a crash report.
static func note(phase: String) -> void:
	Crash.note_test("pass %d of %d, %s, %s" % [pass_n, pass_of, label, phase])
	var st := _load_state()
	if st.has("running"):
		st["running"]["phase"] = phase
		_save_state(st)


## (also at a clean quit, from Crash's own end: hence the session kept here)
static func _clear_running() -> void:
	if _marked == "":
		return
	var st := _load_state()
	if String((st.get("running", {}) as Dictionary).get("session", "")) == _marked:
		st.erase("running")
		_save_state(st)
	Crash.note_test("")


## A pass another session marked running and never ended: recorded as "died" (its GPU tier with it), the lightest such
## on a graphics card kept. True: st changed.
static func _fold(st: Dictionary) -> bool:
	var run: Dictionary = st.get("running", {})
	if run.is_empty() or String(run.get("session", "")) == Crash.session_id:
		return false
	st.erase("running")
	var rec := run.duplicate()
	rec["tier"] = AutoConfigLogic.tier_of(run.get("sel", {}), Game.PRESETS)
	var old: Dictionary = st.get("died", {})
	if old.is_empty() or _card_of(old) != _card_of(rec) or String(old.get("game", "")) != String(rec.get("game", "")) or String(old.get("driver", "")) != String(rec.get("driver", "")) \
			or AutoConfigLogic.TIERS.find(String(rec["tier"])) >= AutoConfigLogic.TIERS.find(String(old.get("tier", ""))):
		st["died"] = rec
	LogBatch.out("AUTOCONFIG an earlier test never ended: pass %d (%s, %s GPU settings, %s) on %s, session %s, %s; the lightest kept: %s" % [
		int(run.get("pass", 0)), String(run.get("label", "")), String(rec["tier"]).to_upper(), String(run.get("phase", "?")), _card_of(run), String(run.get("session", "")),
		String(run.get("when", "")), String(st["died"].get("tier", "")).to_upper()])
	return true
