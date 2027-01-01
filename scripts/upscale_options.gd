extends RefCounted
## The upscaler selector is a second way to edit RENDER RESOLUTION. Keep one saved
## choice so presets, auto-configure, the main menu and the pause menu agree.
## The template prepares providers at device creation. Keep the selected startup
## preference in the existing override for old builds and renderer changes.

# Old FSR 1/2 ids remain readable in saves and retain their original cost.
# New choices cycle through the two supported temporal providers.
const FAMILIES := ["", "fsr31", "dlss"]
const LABELS := ["OFF", "FSR 3.1", "NVIDIA DLSS"]
const FG_NAMES := {"dlss":"DLSS", "xess":"XeSS", "fsr31":"FSR 3.1"}
const MODES := ["q", "b", "p", "u", "aa", "auto"]
const DLSS_MODES := ["q", "b", "p", "u", "auto", "aa", "uq"]
const LEVELS := ["QUALITY", "BALANCED", "PERFORMANCE", "ULTRA PERFORMANCE", "NATIVE AA", "AUTO"]

# The menu estimates scale until the renderer reports a matching live frame.
static var sample_owner := 0
static var sample_id := ""
static var sample_input := Vector2i.ZERO
static var sample_output := Vector2i.ZERO
static var _versions := {}
static var _versions_until := 0


# Ask the running template for file metadata, never load a DLL to display its version.
static func versions(refresh := false) -> Dictionary:
	if not ClassDB.class_has_method("RenderingDevice", "world_runtime_versions"):
		return {}
	var now := Time.get_ticks_msec()
	if refresh or now >= _versions_until:
		_versions = ClassDB.class_call_static("RenderingDevice", "world_runtime_versions")
		_versions_until = now + 1500
	return _versions


static func version_note(key: String, label: String) -> String:
	var info := versions()
	var version := str(info.get(key, ""))
	if version.is_empty():
		return ""
	return "  %s %s (%s)." % [label, version, "loaded" if info.get(key + "_loaded", false) else "on disk"]


static func effective(id: String, size: Vector2i) -> String:
	if not id.ends_with("auto"):
		return id
	# Fixed at a given output size. Never change the mode mid-frame based on FPS.
	var pixels := size.x * size.y
	var mode := "q" if pixels <= 2560 * 1440 else ("b" if pixels <= 3200 * 1800 else ("p" if pixels <= 3840 * 2160 else "u"))
	return family(id) + mode


static func scale_for(id: String, size: Vector2i) -> float:
	var alg := family(id)
	match effective(id, size).trim_prefix(alg):
		"aa": return 1.0
		"uq": return 0.75
		"u": return 1.0 / 3.0
		"p": return 0.5
		"b": return 0.58 if alg == "dlss" else 1.0 / 1.7
	return 2.0 / 3.0


static func pixels_text(id: String, size: Vector2i) -> String:
	if family(id) == "" or size.x < 1 or size.y < 1:
		return "-"
	var live := sample_owner != 0 and sample_id == id and sample_output == size
	var src := sample_input if live else Vector2i((Vector2(size) * scale_for(id, size)).floor().max(Vector2.ONE))
	return "%s%dx%d > %dx%d" % ["" if live else "~", src.x, src.y, size.x, size.y]


static func sharpness(id: String, value: int) -> int:
	# Keep the existing Godot sharpness of 0.2 (90% on the UI scale)
	# and an unfiltered vendor resolve until the user chooses a value.
	return value if value >= 0 else (90 if family(id) in ["fsr1", "fsr2"] else 0)


static func family(id: String) -> String:
	for name: String in ["fsr31", "fsr2", "fsr1", "dlss"]:
		if id.begins_with(name):
			return name
	return ""


static func next_family(id: String, step: int, previous: String) -> String:
	var old := family(id)
	var idx := FAMILIES.find(old)
	var pick: String = FAMILIES[posmod(idx + step, FAMILIES.size())] if idx >= 0 else ("fsr31" if step > 0 else "")
	if pick == "":
		return previous
	var suffix := id.trim_prefix(old)
	return pick + (suffix if suffix in MODES else "q")


static func level(id: String) -> String:
	var alg := family(id)
	if alg == "fsr1":
		return "SHARPENED 67%"
	if id == "dlssuq":
		return "ULTRA QUALITY 75%"
	var index := MODES.find(id.trim_prefix(alg))
	if index < 0:
		return ""
	if alg == "dlss" and id == "dlssaa":
		return "DLAA"
	return LEVELS[index]


static func next_level(id: String, step: int) -> String:
	var alg := family(id)
	var modes: Array = DLSS_MODES if alg == "dlss" else MODES
	var index := modes.find(id.trim_prefix(alg))
	if index < 0:
		return id
	return alg + String(modes[posmod(index + step, modes.size())])


static func provider(sel: Dictionary) -> String:
	var alg := family(str(sel.get("res", "")))
	return alg if alg in ["fsr31", "dlss"] else ""


static func fg_multiplier(id: String) -> int:
	return int({"2x":2, "3x":3, "4x":4}.get(id, 0))


static func fg_limit(status: Dictionary) -> int:
	return mini(4, int(status.get("max_multiplier", 0))) if fg_ready(status) else 0


static func fg_next(id: String, step: int, limit: int) -> String:
	var count := clampi(limit, 1, 4)
	var current := fg_multiplier(id)
	# A setting saved on a different adapter can always be cleared.
	if current > count or (id != "off" and current == 0):
		return "off"
	var index := posmod(maxi(0, current - 1) + step, count)
	return "off" if index == 0 else "%dx" % (index + 1)


static func fg_model(sel: Dictionary) -> String:
	var model := str(sel.get("fgmodel", "dlss"))
	return model if model in FG_NAMES else "dlss"


static func fg_matches(sel: Dictionary, status: Dictionary) -> bool:
	return not status.get("switching", false) and fg_model(sel) == str(status.get("provider", "dlss"))


static func fg_requirement(sel: Dictionary) -> String:
	var sr := provider(sel)
	var model := fg_model(sel)
	if sr == "":
		return "SELECT UPSCALER"
	if model == "dlss" and sr != "dlss":
		return "SELECT DLSS"
	if sel.get("renderer") not in RenderApi.IDS:
		return "USE DX12 OR VULKAN"
	return ""


static func fg_can_switch(sel: Dictionary, status: Dictionary, running: String) -> bool:
	return sel.get("renderer") == running and running in RenderApi.IDS and status.get("can_switch", false) \
			and not fg_api_missing(sel, status)


static func fg_switching(sel: Dictionary) -> bool:
	var status := fg_status()
	return fg_can_switch(sel, status, RenderApi.running()) and not fg_matches(sel, status)


static func request_fg_model(model: String) -> bool:
	if RenderApi.running() == "vulkan":
		var api := Engine.get_singleton("LatencyUpscaling") if Engine.has_singleton("LatencyUpscaling") else null
		return api != null and api.has_method("select_frame_generation_provider") and api.select_frame_generation_provider(model)
	return ClassDB.class_has_method("RenderingDevice", "world_present_request_provider") \
			and ClassDB.class_call_static("RenderingDevice", "world_present_request_provider", model)


# Check the extension's declared features before offering a provider.
static func fg_api_missing(sel: Dictionary, status: Dictionary) -> bool:
	if sel.get("renderer") != "vulkan" or fg_model(sel) == "dlss":
		return false
	var flag := "vulkan_xess" if fg_model(sel) == "xess" else "vulkan_fsr"
	return not status.get(flag, false)


static func fg_restore_boot(sel: Dictionary, status: Dictionary) -> bool:
	return sel.get("renderer") == "vulkan" and fg_model(sel) != "dlss" and fg_multiplier(str(sel.get("dlssg", "off"))) >= 2 \
			and fg_requirement(sel).is_empty() and not fg_api_missing(sel, status) and not fg_matches(sel, status)


static func fg_pending(sel: Dictionary) -> bool:
	return RenderApi.restart_due() or not fg_matches(sel, fg_status())


# Keep the player's VSync preference untouched. An eligible mode controls
# presentation only while that renderer is running and the path is healthy.
static func fg_pacing(sel: Dictionary, status: Dictionary, running: String, blocked: bool) -> bool:
	return not blocked and sel.get("renderer") == running and fg_requirement(sel).is_empty() and not fg_api_missing(sel, status) and fg_matches(sel, status) and fg_allowed(str(sel.get("dlssg", "off")), status)


static func sr_restart(sel: Dictionary) -> bool:
	return provider(sel) != "" and RenderApi.restart_due()


static func fg_restart(sel: Dictionary) -> bool:
	return fg_multiplier(str(sel.get("dlssg", "off"))) > 0 and fg_requirement(sel) == "" and fg_pending(sel)


static func dx_status() -> Dictionary:
	if not ClassDB.class_has_method("RenderingDevice", "world_present_get_status"):
		return {}
	return ClassDB.class_call_static("RenderingDevice", "world_present_get_status")


static func fg_status() -> Dictionary:
	if RenderApi.running() == "d3d12":
		return dx_status().get("frame_generation", {})
	if not Engine.has_singleton("LatencyUpscaling"):
		return {}
	var api := Engine.get_singleton("LatencyUpscaling")
	if not api.has_method("get_status"):
		return {}
	return api.get_status().get("upscaling", {}).get("frame_generation", {})


static func fg_ready(status: Dictionary) -> bool:
	return status.get("supported", false) and status.get("permitted", false) and status.get("available", false) and int(status.get("max_multiplier", 0)) >= 2


static func fg_allowed(id: String, status: Dictionary) -> bool:
	var requested := fg_multiplier(id)
	return requested >= 2 and requested <= fg_limit(status)


# Counters cover one SDK reporting interval. An accepted options call alone
# cannot confirm interpolation, and a recent mode change can leave old counts.
static func fg_observed(status: Dictionary, requested: int) -> int:
	if requested < 2 or requested > 4 or int(status.get("num_frames_to_generate", 0)) + 1 != requested:
		return 0
	for flag in ["active", "recomposition_engaged", "hudless_source_valid", "ui_layer_valid"]:
		if not status.get(flag, false):
			return 0
	return int(status.get("num_frames_presented", 0))


# Each counter advances at the SDK query rate, independently of the HUD.
# Never multiply engine FPS by the selected multiplier. Suppress stale windows.
static func fg_rates(previous: Dictionary, current: Dictionary) -> Dictionary:
	if previous.is_empty() or previous.get("provider", "dlss") != current.get("provider", "dlss"):
		return {}
	if previous.get("num_frames_to_generate", -1) != current.get("num_frames_to_generate", 0):
		return {}
	var duration := int(current.get("report_time_us", 0)) - int(previous.get("report_time_us", 0))
	var samples := int(current.get("report_count", 0)) - int(previous.get("report_count", 0))
	var frames := int(current.get("reported_frames", 0)) - int(previous.get("reported_frames", 0))
	if duration < 100000 or duration > 1800000 or samples < 2 or frames <= 0:
		return {}
	# Each backend collects one report per original frame. Use the same real
	# interval for the two numbers, including frames where interpolation dropped.
	return {"fps":roundi(frames * 1000000.0 / duration), "base_fps":roundi(samples * 1000000.0 / duration), "ratio":float(frames) / samples}


static func fps_line(game_fps: int, requested: bool, rates: Dictionary) -> String:
	if not requested:
		return "%d FPS" % game_fps
	if rates.is_empty():
		return "FG: --  FPS: %d" % game_fps
	return "FG: %d  FPS: %d" % [rates.fps, rates.base_fps]


static func fg_reason(status: Dictionary, id := "off") -> String:
	if fg_ready(status):
		return "UP TO %dx" % fg_limit(status) if fg_multiplier(id) > fg_limit(status) else ""
	var hint := str(status.get("support_hint", ""))
	if not hint.is_empty():
		return hint
	var why := (str(status.get("reason", "")) + " " + str(status.get("status", ""))).to_lower()
	if "schedul" in why or "hags" in why:
		return "ENABLE HAGS"
	if "driver" in why and ("old" in why or "minimum" in why or "newer" in why):
		return "UPDATE DRIVER"
	if status.has("supported") and not status.supported:
		return "GPU UNSUPPORTED" if "ada" in why or "rtx 40" in why or "architecture" in why else "UNAVAILABLE"
	return "CHECK RUNTIME" if status.get("supported", false) else "UNAVAILABLE"


static func save_boot(sel: Dictionary) -> Error:
	var path := RenderThread.file_path()
	var cf := ConfigFile.new()
	var err := cf.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return err
	return cf.save(path) if configure_boot(cf, sel) else OK


static func configure_boot(cf: ConfigFile, sel: Dictionary) -> bool:
	var sr := provider(sel) if sel.get("renderer") == "vulkan" else ""
	var fg := fg_multiplier(str(sel.get("dlssg", "off"))) > 0 and fg_requirement(sel).is_empty()
	var model := fg_model(sel)
	if cf.get_value("ndiv", "world_sr", "") == sr and cf.get_value("ndiv", "world_fg", false) == fg and cf.get_value("ndiv", "fg_provider", "dlss") == model:
		return false
	if model != "dlss":
		cf.set_value("ndiv", "fg_provider", model)
	elif cf.has_section_key("ndiv", "fg_provider"):
		cf.erase_section_key("ndiv", "fg_provider")
	# The launch preference is independent of the current live provider.
	# No saved choice authorizes generation without live valid layers.
	if not sr.is_empty():
		cf.set_value("ndiv", "world_sr", sr)
	elif cf.has_section_key("ndiv", "world_sr"):
		cf.erase_section_key("ndiv", "world_sr")
	if fg:
		cf.set_value("ndiv", "world_fg", true)
	elif cf.has_section_key("ndiv", "world_fg"):
		cf.erase_section_key("ndiv", "world_fg")
	return true
