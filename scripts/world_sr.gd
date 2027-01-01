extends CanvasLayer
## A mission's world SubViewport owns the native upscaler. The HUD and cockpit keep their original resolution.
## The game configures its normal FSR 2 path first. Never select any camera by World3D.
## Activation is confirmed by the renderer's evaluation counter, including after a rebind.

const NAMES := ["", "DLAA", "DLSS QUALITY", "DLSS BALANCED", "DLSS PERFORMANCE", "DLSS ULTRA PERFORMANCE", "DLSS ULTRA QUALITY 75%"]
const AMD_NAMES := ["", "FSR 3.1 NATIVE AA", "FSR 3.1 QUALITY", "FSR 3.1 BALANCED", "FSR 3.1 PERFORMANCE", "FSR 3.1 ULTRA PERFORMANCE"]
const STOCK := ["", "FSR 2 NATIVE AA", "FSR 2 QUALITY", "FSR 2 BALANCED", "FSR 2 PERFORMANCE", "FSR 2 ULTRA PERFORMANCE", "FSR 2 (75%)"]
var _provider := ""
var _fg
var _fg_msg := ""
var _info := {}
var _fallback_label := ""
var _sr_version := ""
# A rebind changes Game.gfx_sel before releasing the previous world.
# Keep diagnostics attached to the settings used by this binding.
var _preset_hint := ""
var _sharpness := 0
var _api: Object
var _world: SubViewport
var _mode := 0
var _before := 0
var _last := 0
var _active := false
var _suspended := false
var _since := 0
var _idle := 0
var _next := 0
var _hide_at := 0
var _report_at := 0
var _requested_at := 0
var _confirmed_ms := -1
var _badge: Label
var _failed_provider := ""
var _driver := ""
var _last_size := Vector2i.ZERO
var _dx_target := RID()
var _dx_owner := 0
var _old_camera := 0
var _old_transform := Transform3D.IDENTITY
var _old_fov := 0.0

func _ready() -> void:
	Game.fg_failed = false  # A new mission may retry a failed runtime.
	layer = 95
	_driver = RenderingServer.get_current_rendering_driver_name()
	_badge = Label.new()
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_badge.offset_left = -310
	_badge.offset_right = 310
	_badge.offset_top = 14
	_badge.offset_bottom = 44
	_badge.add_theme_font_size_override("font_size", 15)
	_badge.add_theme_constant_override("outline_size", 5)
	_badge.add_theme_color_override("font_outline_color", Color(0.0,0.0,0.0,0.94))
	_badge.hide()
	add_child(_badge)
	Game.origin_shifted.connect(_reset_history)
	set_process(false)

func _show(message: String, warn := false) -> void:
	_badge.text = message
	_badge.modulate = Color(1.0,0.77,0.43) if warn else Color(0.68,1.0,0.85)
	# The detailed counter already reports warnings and the active mode.
	# Avoid covering its timing lines with a second rendering label.
	_badge.visible = int(Game.gfx("fps")) < 2 or not Game.sr_detail.is_valid()
	_hide_at = Time.get_ticks_msec() + (11000 if warn else 6500)
	set_process(true)

func _status() -> Dictionary:
	if _driver != "d3d12":
		return _api.get_status().get("upscaling", {})
	var dx: Dictionary = ClassDB.class_call_static("RenderingDevice", "world_temporal_sr_get_status")
	var failure := str(dx.get("error", ""))
	var mine: bool = _dx_target.is_valid() and dx.get("target", 0) == _dx_target.get_id() and dx.get("backend", "") == _provider
	var status := {"world_id": _dx_owner if mine else 0, "backend": dx.get("backend", ""),
		"active": mine and failure.is_empty(), "failed": not failure.is_empty(), "reason": failure,
		"target_size": dx.get("target_size", Vector2i.ZERO), "render_size": dx.get("render_size", Vector2i.ZERO),
		"resolved_quality": _name_for_mode(), "history_resets": {"all": dx.get("resets", 0)}}
	status[_provider + "_frames"] = {"evaluated": dx.get("evaluated", 0), "runtime": dx.get("runtime", ""),
		"failed": 0 if failure.is_empty() else 1}
	status.merge(Game.Upscale.dx_status())
	return status


func _owns() -> bool:
	if _driver == "d3d12":
		return _dx_target.is_valid() and _status().get("world_id", 0) == _dx_owner
	return is_instance_valid(_api) and is_instance_valid(_world) and _status().get("world_id", 0) == _world.get_instance_id()


func _reset_history(_offset: Vector3) -> void:
	if _owns():
		if _driver == "d3d12":
			ClassDB.class_call_static("RenderingDevice", "world_temporal_sr_reset_history")
		else:
			_api.reset_dlss_history()


func _check_camera(camera: Camera3D) -> void:
	var xf := camera.global_transform
	if _old_camera != 0 and (camera.get_instance_id() != _old_camera or xf.origin.distance_squared_to(_old_transform.origin) > 2500.0 or xf.basis.z.dot(_old_transform.basis.z) < 0.7 or absf(camera.fov - _old_fov) > 15.0):
		_reset_history(Vector3.ZERO)
	_old_camera = camera.get_instance_id()
	_old_transform = xf
	_old_fov = camera.fov


func _name_for_mode() -> String:
	return AMD_NAMES[_mode] if _provider == "fsr31" else NAMES[_mode]

func _reflex_summary(s: Dictionary) -> Dictionary:
	if _provider != "dlss" or Game.gfx_pick("fgmodel") != "dlss":
		return {}
	var r: Dictionary = s.get("reflex", {}) if _driver == "d3d12" else _api.get_status().get("reflex", {})
	var c: Dictionary = r.get("counters", {})
	# Vulkan can keep stamping frames with the low-latency mode Off.
	var mode := int(r.get("requested_mode", r.get("mode", 0)))
	if r.get("mode_raised_for_frame_generation", false):
		mode = maxi(mode, 1)
	var device := bool(r.get("active", false))
	var error := str(r.get("sleep_mode_error", ""))
	var markers := int(c.get("markers", 0))
	if _driver == "vulkan":
		for key in ["SIMULATION_START","SIMULATION_END","RENDERSUBMIT_START","RENDERSUBMIT_END","PRESENT_START","PRESENT_END"]:
			markers += int(c.get(key, 0))
	return {"supported":r.get("supported", false), "active":device and mode > 0 and error.is_empty(), "mode":mode, "sleep":r.get("sleep_enabled", false),
		"presents":c.get("presents_stamped", 0), "sleeps":c.get("sleeps", 0), "markers":markers,
		"errors":c.get("errors", 0), "mode_error":error, "timeouts":c.get("sleep_timeouts", 0)}


func update_detail(sharpness: int) -> void:
	if is_instance_valid(_world):
		_sharpness = sharpness
		update_reflex()


func update_reflex() -> void:
	if _provider != "dlss" or not is_instance_valid(_world) or not _owns():
		return
	var nvidia := Game.gfx_pick("fgmodel") == "dlss"
	var pick := int(Game.gfx("srreflex")) if nvidia else 0
	if nvidia and Game.fg_vsync_override:
		pick = maxi(1, pick)
	if _driver == "d3d12":
		if ClassDB.class_has_method("RenderingDevice", "world_present_set_reflex"):
			ClassDB.class_call_static("RenderingDevice", "world_present_set_reflex", pick)
	elif _api.has_method("set_reflex_mode") and _api.is_reflex_supported():
		_api.set_reflex_mode(pick)
	_report_at = 0


# Bind both textures for a warm-up before requesting interpolation. Passing
# empty RIDs detaches the pair before the cockpit goes back to its own view.
func set_fg_layers(scene: RID, ui: RID, multiplier := 0) -> void:
	if not _owns():
		return
	if multiplier == 0:
		_reset_history(Vector3.ZERO)
	if _driver == "d3d12":
		ClassDB.class_call_static("RenderingDevice", "world_present_set_layers", _dx_target, scene, ui, multiplier)
	elif multiplier >= 2:
		_api.set_mfg_multiplier(multiplier)
		_api.set_frame_generation_mode(1)
	else:
		_api.set_frame_generation_mode(0)
		_api.set_world_layers(scene, ui)


func apply_to(world: SubViewport, vr: bool, quality: int, provider: String) -> void:
	_provider = provider
	_preset_hint = Game.gfx_pick("srmodel") if provider == "dlss" else ""
	_sharpness = Game.Upscale.sharpness(Game.gfx_pick("res"), int(Game.gfx("srsharp")))
	Game.sr_detail = _detail
	_fallback_label = ""
	_sr_version = ""
	_fg_msg = ""
	_mode = quality
	_active = false
	_suspended = false
	_last_size = Vector2i.ZERO
	_driver = RenderingServer.get_current_rendering_driver_name()
	if quality < 1 or quality >= (NAMES.size() if provider == "dlss" else AMD_NAMES.size()):
		_mode = 0
		return
	if _failed_provider == provider:
		_fallback("native backend failed earlier this mission")
		return
	if vr or world.use_xr or not world.is_inside_tree() or world.is_queued_for_deletion():
		_fallback("VR or missing world viewport")
		return
	if _driver not in ["vulkan", "d3d12"] or RenderingServer.get_current_rendering_method() != "forward_plus":
		_fallback("requires Forward+")
		return
	if _driver == "d3d12":
		if not ClassDB.class_has_method("RenderingDevice", "world_temporal_sr_set_target"):
			_fallback("requires the NDIV D3D12 template")
			return
		_dx_target = RenderingServer.viewport_get_render_target(world.get_viewport_rid())
		if not _dx_target.is_valid() or not ClassDB.class_call_static("RenderingDevice", "world_temporal_sr_set_target", _dx_target, provider, quality, int(Game.gfx("srmodel")) if provider == "dlss" else 0):
			_dx_target = RID()
			_fallback("render target rejected")
			return
		_dx_owner = world.get_instance_id()
	else:
		if not Engine.has_singleton("LatencyUpscaling"):
			_fallback("Vulkan extension unavailable")
			return
		_api = Engine.get_singleton("LatencyUpscaling")
		if not _api.has_method("select_world_provider") or not _api.has_method("set_world_layers"):
			_fallback("incompatible Vulkan extension")
			return
		if not _api.select_world_provider(provider):
			_fallback("Vulkan %s unavailable on this GPU or runtime" % provider)
			return
	var s := _status()
	if s.get("backend") != provider or s.get("failed", false) or (_driver == "vulkan" and provider == "dlss" and not _api.is_dlss_supported()):
		_fallback(str(s.get("reason", "unsupported GPU or runtime")))
		return
	if provider == "dlss" or Game.gfx("dlssg"):
		var fg: Dictionary = s.get("frame_generation", {})
		if Game.gfx("dlssg") or Game.fg_vsync_override:
			Game.apply_sr_pacing()
		print("NDIV SR device ", JSON.stringify({"renderer":_driver, "thread":RenderThread.running(),
			"vsync":Game.gfx_pick("vsync"), "vsync_auto_off":Game.fg_vsync_override,
			"vsync_mode":DisplayServer.window_get_vsync_mode(), "reflex":Game.gfx_pick("srreflex"), "fg":Game.gfx_pick("dlssg"),
			"presentation":fg.get("presentation", _driver), "switching":Game.Upscale.fg_switching(Game.gfx_sel),
			"restart":Game.Upscale.fg_restart(Game.gfx_sel) and not Game.Upscale.fg_switching(Game.gfx_sel), "error_stage":fg.get("error_stage", 0), "api_error":fg.get("api_error", 0),
			"fg_model":Game.gfx_pick("fgmodel"), "live_model":fg.get("provider", "dlss"),
			"fg_requirement":Game.Upscale.fg_requirement(Game.gfx_sel), "fg_block":Game.Upscale.fg_reason(fg, Game.gfx_pick("dlssg")),
			"versions":Game.Upscale.versions(true),
			"supported":fg.get("supported", false), "loaded":fg.get("permitted", false),
			"available":fg.get("available", false), "max":fg.get("max_multiplier", 0),
			"status":fg.get("status", ""), "reason":fg.get("reason", fg.get("support_hint", ""))}))
	_before = int(s.get(_provider + "_frames", {}).get("evaluated", 0))
	_last = _before
	if _driver == "vulkan":
		if not _api.set_world_viewport(world):
			_fallback("world viewport rejected")
			return
		if _api.has_method("set_dlss_preset"):
			_api.set_dlss_preset(int(Game.gfx("srmodel")) if provider == "dlss" else 0)
		_api.set_dlss_quality(quality)
		_api.set_dlss_enabled(true)
	_world = world
	update_reflex()
	_old_camera = 0
	_next = 0
	_report_at = 0
	_since = 0
	_idle = 0
	_requested_at = Time.get_ticks_msec()
	_confirmed_ms = -1
	print("NDIV SR request ", _name_for_mode()," backend=",_driver," world=",world.get_instance_id()," size=",world.size," before=",_before)
	_show("%s   /   checking first frames" % _name_for_mode())
	if not Game.fg_failed and Game.gfx("dlssg") and Game.Upscale.fg_requirement(Game.gfx_sel) == "" and not Game.Upscale.fg_restart(Game.gfx_sel):
		if _driver == "vulkan":
			_api.set_frame_generation_mode(0)
		_fg = preload("res://scripts/world_fg.gd").new()
		add_child(_fg)
		_fg.start(get_parent(), _world, s.get("frame_generation", {}))

func fg_notice(msg: String, warn: bool) -> void:
	_fg_msg = msg
	if msg.is_empty():
		_badge.hide()
	elif _active:
		_show("%s   /   %s" % [_name_for_mode(), msg],warn)
	_report_at = 0

func _fallback(reason: String) -> void:
	var requested := _name_for_mode()
	var actual: String = STOCK[_mode]
	release_world()
	_fallback_label = "%s  /  fallback from %s" % [actual, requested]
	Game.sr_detail = _detail
	Game.suspend_fg()
	print("NDIV SR fallback ",requested," -> ",actual," renderer=",_driver," reason=",reason)
	var why := reason if not reason.is_empty() and reason.length() < 48 else "unavailable"
	_show("%s   /   %s   /   %s" % [requested, why, actual], true)

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if _badge.visible and now >= _hide_at:
		_badge.hide()
	if not is_instance_valid(_world):
		set_process(_badge.visible)
		return
	if _world.render_target_update_mode == SubViewport.UPDATE_DISABLED or not _world.get_camera_3d():
		_suspended = true
		_badge.hide()
		return
	if _suspended:
		_suspended = false
		_idle = 0
		_since = 0
		_next = 0
		_reset_history(Vector3.ZERO)
	if _driver == "d3d12":
		_check_camera(_world.get_camera_3d())
	if now < _next:
		return
	_next = now + (400 if _active else 90)
	var s := _status()
	var counts: Dictionary = s.get(_provider + "_frames",{})
	var n := int(counts.get("evaluated",0))
	if s.get("world_id",0) != _world.get_instance_id() or s.get("failed",false) or s.get("backend") != _provider:
		_failed_provider = _provider
		_fallback(str(s.get("reason","renderer returned the viewport")))
		return
	var target: Vector2i = s.get("target_size",Vector2i.ZERO)
	var source: Vector2i = s.get("render_size",Vector2i.ZERO)
	if n > _last and n > _before and s.get("active",false) and target == _world.size and source.x > 0 and source.y > 0:
		_idle = 0
		_since = 0
		_info = s
		if not _active or target != _last_size:
			if not _active:
				_confirmed_ms = now - _requested_at
			_active = true
			_last_size = target
			Game.Upscale.sample_owner = get_instance_id()
			Game.Upscale.sample_id = Game.gfx_pick("res")
			Game.Upscale.sample_input = source
			Game.Upscale.sample_output = target
			var dimensions := "%d x %d  >  %d x %d" % [source.x,source.y,target.x,target.y]
			_show("%s   /   %s" % [_name_for_mode(), _fg_msg if not _fg_msg.is_empty() else dimensions], _fg_msg.begins_with("FG OFF"))
			_report_at = 0
		if now >= _report_at:
			_report(s, "active")
			_report_at = now + 45000
		_last = n
		return
	if _since == 0:
		_since = now
	_idle += 1
	if now - _since > 7000 and _idle >= 18:
		_failed_provider = _provider
		_report(s,"timeout")
		_fallback("no native frames received")

# Both HUD modes share one counter interval. Read cached world data only.
func _detail(detailed: bool) -> Dictionary:
	var rates := {}
	if _active and not _suspended and not Game.fg_failed and is_instance_valid(_fg):
		rates = _fg.sample_rates(_info.get("frame_generation", {}))
	return {"rates":rates, "text":_detail_text(rates) if detailed else ""}


func _detail_text(rates: Dictionary) -> String:
	if not _fallback_label.is_empty():
		return "SR  " + _fallback_label + "    FG  OFF"
	var label := _name_for_mode()
	if not _active or _info.is_empty() or _suspended:
		return "SR  %s  /  %s    FG  OFF" % [label, "paused" if _suspended else "checking"]
	if not _sr_version.is_empty():
		label += "  v" + _sr_version
	var size := "%dx%d > %dx%d" % [Game.Upscale.sample_input.x, Game.Upscale.sample_input.y, Game.Upscale.sample_output.x, Game.Upscale.sample_output.y]
	var output := "SR  %s    %s    sharp %d%%" % [label, size, _sharpness]
	if _preset_hint not in ["", "auto"]:
		output += "    hint " + _preset_hint.to_upper()
	var model := Game.gfx_pick("fgmodel")
	var r := _reflex_summary(_info)
	var reflex := "OFF" if r.get("supported", false) else "N/A"
	if r.get("active", false):
		reflex = "ON + BOOST" if r.mode == 2 else "ON"
	elif int(r.get("mode", 0)) > 0:
		reflex = "INACTIVE"
	var fg_text := "FG  OFF"
	if is_instance_valid(_fg):
		fg_text = _fg.detail(_info.get("frame_generation", {}), rates)
	elif Game.fg_failed and Game.gfx("dlssg"):
		fg_text += " (stopped)"
	var sync := "AUTO OFF" if Game.fg_vsync_override else Game.gfx_name("vsync")
	var latency := "Reflex  " + reflex
	if model == "xess":
		latency = "XeLL  " + ("ON" if _info.get("frame_generation", {}).get("xell", false) else "OFF")
	elif model == "fsr31":
		latency = ""
	if Game.Upscale.fg_restart(Game.gfx_sel):
		fg_text = "FG  switching" if Game.Upscale.fg_switching(Game.gfx_sel) else "FG  OFF / restart"
	return output + "\n%s %s    VSync  %s    %s" % [Game.Upscale.FG_NAMES[model], fg_text, sync, latency]


func _report(s: Dictionary, event: String) -> void:
	var f: Dictionary = s.get(_provider + "_frames",{})
	var j: Dictionary = s.get("jitter",{})
	var versions := Game.Upscale.versions(true) if _provider == "dlss" or Game.gfx("dlssg") else {}
	_sr_version = str(versions.get("sr", "")) if _provider == "dlss" and versions.get("sr_loaded", false) else ""
	if _provider == "fsr31" and str(f.get("runtime", "")).begins_with("3.1."):
		_sr_version = str(f.runtime)
	print("NDIV SR ",event," ",JSON.stringify({"choice":_name_for_mode(),"provider":s.get("backend",""),
		"preset_hint":_preset_hint,
		"versions":versions,
		"sharpness":_sharpness,
		"mode":s.get("resolved_quality",""),"active":s.get("active",false),"input":str(s.get("render_size")),
		"output":str(s.get("target_size")),"evaluated":f.get("evaluated",0),"failed":f.get("failed",0),
		"session_frames":int(f.get("evaluated",0))-_before,"missing":f.get("missing_job",0),"runtime":f.get("runtime",""),
		"renderer":_driver,"confirmed_ms":_confirmed_ms,"reflex":_reflex_summary(s),"fg":_fg.summary(s) if is_instance_valid(_fg) else {},
		"world":s.get("world_id",0),"takeovers":s.get("takeovers",0),"resets":s.get("history_resets",{}),
		"jitter_errors":j.get("mismatches",0),"jitter_checks":j.get("checks",0),
		"lens_frames":j.get("frustum_frames",0),"lens_max":j.get("max_lens_pixels",0),
		"jitter_max":j.get("max_pixels",0),"unknown_samples":j.get("unknown_samples",0)}))

func release_world() -> void:
	if Game.sr_detail == _detail:
		Game.sr_detail = Callable()
	_info = {}
	if Game.Upscale.sample_owner == get_instance_id():
		Game.Upscale.sample_owner = 0
	var owned := _owns()
	if owned and is_instance_valid(_world):
		_report(_status(),"release")
	if is_instance_valid(_fg):
		_fg.stop()
	if owned:
		if _driver == "d3d12":
			ClassDB.class_call_static("RenderingDevice", "world_temporal_sr_set_target", RID(), "", 0)
		else:
			_api.set_world_viewport(null)
			_api.set_dlss_enabled(false)
			if _api.is_reflex_supported():
				_api.set_reflex_mode(0)
	_dx_target = RID()
	_dx_owner = 0
	if is_instance_valid(_fg):
		_fg.queue_free()
		_fg = null
	_world = null
	_mode = 0
	_active = false
	_suspended = false
	if is_instance_valid(_badge):
		_badge.hide()
	set_process(false)

func _exit_tree() -> void:
	release_world()
	if Game.origin_shifted.is_connected(_reset_history):
		Game.origin_shifted.disconnect(_reset_history)
