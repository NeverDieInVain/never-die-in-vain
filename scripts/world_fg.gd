extends Node
## Optional two-layer presentation for NDIV's 2D monitor output. The game has
## one swapchain, one temporal world, and an independent 3D cockpit. No API
## calls enabling interpolation are made until both full-size textures resolve.

const COMPOSE := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D interface_layer : filter_nearest, repeat_disable;
void fragment() {
	vec4 layer = texture(interface_layer, UV);
	vec3 scene = texture(TEXTURE, UV).rgb;
	COLOR = vec4(layer.rgb + (1.0 - layer.a) * scene, 1.0);
}
"""
# A translucent 3D seat is blended in linear light in the stock renderer.
# The transparent viewport has already encoded its RGB for display. Recover
# that blend before 2D drawing and express its contribution as premultiplied
# display colour. Limit the transmittance so 0 <= UI.rgb <= UI.a at all
# intensities, including the emissive controls and MSAA-covered pixels.
const RETINAL_COMPOSE := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D seat_buffer : filter_nearest, repeat_disable;
uniform sampler2D display_feed : filter_nearest, repeat_disable;
vec3 to_light(vec3 s) {
	return mix(s / 12.92, pow((s + 0.055) / 1.055, vec3(2.4)), greaterThan(s,vec3(0.04045)));
}
vec3 to_display(vec3 l) {
	return mix(l * 12.92, 1.055 * pow(l,vec3(1.0 / 2.4)) - 0.055, greaterThan(l,vec3(0.0031308)));
}
void fragment() {
	vec4 seat = textureLod(seat_buffer, SCREEN_UV, 0.0);
	if (seat.a < 0.001) {
		COLOR = vec4(0.0);
	} else if (seat.a > 0.999) {
		COLOR = vec4(seat.rgb,1.0);
	} else {
		vec3 bg = texture(display_feed, SCREEN_UV).rgb;
		vec3 target = to_display(min(to_light(seat.rgb) + to_light(bg) * (1.0 - seat.a), vec3(1.0)));
		// Gamma-encoded black glass transmits approximately (1-a)^(1/2.4).
		// Cap it for each channel, so even a saturated lamp has valid alpha.
		vec3 limit = min((target + 0.00001) / (bg + 0.00001),
			(vec3(1.00001) - target) / (vec3(1.00001) - bg));
		float through = min(pow(1.0 - seat.a, 1.0 / 2.4),min(limit.r,min(limit.g,limit.b)));
		float alpha = 1.0 - through;
		COLOR = vec4(clamp(target - through * bg,vec3(0.0),vec3(alpha)),alpha);
	}
}
"""
var _seat_blend: ColorRect
var _seat: SubViewport
var _seat_cam: Camera3D
var _main
var _world: SubViewport
var _hud: CanvasLayer
var _overlay: SubViewport
var _screen: SubViewport
var _retinal: MeshInstance3D
var _pilot: Camera3D
var _front: Camera3D
var _surface: MeshInstance3D
var _composite: CanvasLayer
var _image: TextureRect
var _panels := []
var _extra_layers: Array[CanvasLayer] = []
var _debug_layer: CanvasLayer
var _debug_labels := []
var _old_chase := Color.WHITE
var _view := ""
var _state := ""
var _eligible := false
var _enabled := false
var _confirmed := false
var _checked := 0
var _bad := 0
var _since := 0
var _next := 0
var _shown := 0
var _peak := 0
var _multiplier := 0
var _matched := 0
var _last_observed := 0
var _rate_sample := {}
var _last_verified := {}
var _last_reason := ""
var _stopped := false
var _camera_before := {}
var _last_view := ""
var _run_valid := 0
var _run_invalid := 0
var _wait_since := 0
var _block := ""
var _last_confirmed := 0
var _sampled_pair := 0
var _benchmark := false

func start(m, world: SubViewport, fg: Dictionary) -> void:
	_main = m
	_world = world
	# Opt-in unattended measurement for the built-in test scenes. Never
	# force a window into the foreground or skip validation of any SDK data.
	var args := OS.get_cmdline_user_args()
	_benchmark = DebugScenes.current != "" and "--fg-benchmark" in args and args.has("--debug-scene=" + DebugScenes.current)
	if _benchmark:
		print("NDIV FG benchmark ", DebugScenes.current, " background allowed, focused=", get_window().has_focus())
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 500
	var choice := Game.gfx_pick("dlssg")
	_multiplier = Game.Upscale.fg_multiplier(choice)
	_eligible = Game.Upscale.fg_matches(Game.gfx_sel, fg) and Game.Upscale.fg_allowed(choice, fg)
	print("NDIV FG init ", JSON.stringify({"supported":fg.get("supported",false),"permitted":fg.get("permitted",false),
		"available":fg.get("available",false),"arch":fg.get("gpu_architecture",""),"driver":fg.get("driver_version",""),
		"sr":Game.Upscale.provider(Game.gfx_sel),"model":Game.gfx_pick("fgmodel"),"requested":_multiplier,"max":fg.get("max_multiplier",0),"status":fg.get("status",""),"single":not RenderThread.separate,
		"renderer":RenderApi.running(),"support_code":fg.get("support_code",0),"hint":fg.get("support_hint","")}))
	if not _eligible:
		var why := Game.Upscale.fg_reason(fg, choice)
		if why.is_empty():
			why = "GPU or runtime unavailable"
		_last_reason = why
		if Game.fg_vsync_override:
			Game.suspend_fg()
			get_parent().update_reflex()
		_notice("blocked", "FG OFF   /   " + why, true)
		set_process(false)
		return
	set_process(true)

func _notice(code: String, text: String, warn := false) -> void:
	if code == _state:
		return
	_state = code
	print("NDIV FG ",code," ",text)
	get_parent().fg_notice(text,warn)

func _want_view() -> String:
	_block = "waiting for gameplay"
	if not is_instance_valid(_main) or not is_instance_valid(_world) or _main._building or _main.is_queued_for_deletion():
		return ""
	if not _benchmark and not get_window().has_focus():
		_block = "window is not focused"
		return ""
	if get_tree().paused or _main.cinema or _main._outside or _main.dead_t > 0.0 or _main.feed_off:
		return ""
	if is_instance_valid(_main.pause_menu) and is_instance_valid(_main.pause_menu._root) and _main.pause_menu._root.visible:
		return ""
	if not is_instance_valid(_main.hud) or not is_instance_valid(_main.chase_view) or not is_instance_valid(_main.cockpit):
		return ""
	if _world.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return ""
	if _world.size != get_window().size:
		_block = "output size mismatch"
		return ""
	if get_window().mode == Window.MODE_MINIMIZED:
		return ""
	if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		_block = "VSync still enabled"
		return ""
	if _main.chase and _world.get_camera_3d() == _main.chase_cam:
		return "chase"
	var ck: Cockpit = _main.cockpit
	# The interactive range can default to LORE even when the automated
	# range chose framed panels. Only separate its fully opened feed.
	if not _main.chase and ck.lore and ck.vr == null and ck.screens == "video" and _world.get_camera_3d() == ck.sensor_cam and ck.retinal_bg != null:
		if ck.retinal_k < 0.999:
			return ""
		if not is_instance_valid(_retinal):
			for node in ck.pilot_cam.get_children():
				if node is MeshInstance3D and node.material_override == ck.retinal_bg:
					_retinal = node
					break
		if is_instance_valid(_retinal) and (_retinal.visible or _view == "retinal"):
			return "retinal"
	if not _main.chase and not ck.lore and ck.vr == null and ck.rig_new and ck.screens == "video" and _world.get_camera_3d() == ck.sensor_cam and not ck.panels.is_empty():
		return "cockpit"
	_block = "use NEW cockpit view or LORE layout"
	return ""

func _make_layers() -> void:
	_hud = _main.chase_view.get_parent() as CanvasLayer
	_overlay = SubViewport.new()
	_overlay.name = "InstrumentLayer"
	_overlay.transparent_bg = true
	_overlay.world_3d = get_viewport().find_world_3d()
	_overlay.msaa_3d = get_viewport().msaa_3d
	_overlay.physics_object_picking = false
	_overlay.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_overlay.size = _world.size
	add_child(_overlay)
	_pilot = Camera3D.new()
	_pilot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_overlay.add_child(_pilot)
	_pilot.current = true
	_debug_layer = CanvasLayer.new()
	_debug_layer.layer = 90
	_overlay.add_child(_debug_layer)
	_screen = SubViewport.new()
	_screen.name = "SensorDisplay"
	_screen.own_world_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_screen.size = _world.size
	add_child(_screen)
	_front = Camera3D.new()
	_front.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_screen.add_child(_front)
	_front.current = true
	_surface = MeshInstance3D.new()
	_surface.mesh = QuadMesh.new()
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_surface.position = Vector3(0,0,-2)
	_front.add_child(_surface)
	_composite = CanvasLayer.new()
	_composite.layer = 0
	_composite.hide()
	add_child(_composite)
	_image = TextureRect.new()
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = COMPOSE
	mat.set_shader_parameter(&"interface_layer",_overlay.get_texture())
	_image.material = mat
	_composite.add_child(_image)

func _make_seat_layer() -> void:
	# A 2D screen copy in 4.7 forces alpha to 1. Sample the actual RGBA
	# viewport instead. Allocate this additional target only for LORE.
	_seat = SubViewport.new()
	_seat.name = "RetinalSeat"
	_seat.transparent_bg = true
	_seat.world_3d = get_viewport().find_world_3d()
	_seat.msaa_3d = get_viewport().msaa_3d
	_seat.size = _world.size
	_seat.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_overlay.add_child(_seat)
	_seat_cam = Camera3D.new()
	_seat_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_seat.add_child(_seat_cam)
	_seat_cam.current = true
	_seat_blend = ColorRect.new()
	_seat_blend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seat_blend.set_anchors_preset(Control.PRESET_FULL_RECT)
	var seat_material := ShaderMaterial.new()
	seat_material.shader = Shader.new()
	seat_material.shader.code = RETINAL_COMPOSE
	seat_material.set_shader_parameter(&"display_feed",_screen.get_texture())
	seat_material.set_shader_parameter(&"seat_buffer",_seat.get_texture())
	_seat_blend.material = seat_material
	_overlay.add_child(_seat_blend)

func _join(view: String, s: Dictionary) -> void:
	if not is_instance_valid(_overlay):
		_make_layers()
	_view = view
	_last_view = view
	_since = Time.get_ticks_msec()
	_next = 0
	_confirmed = false
	_checked = int(s.get("layers_ok",0))
	_sampled_pair = _checked
	_bad = int(s.get("layers_invalid",0))
	_overlay.size = _world.size
	_screen.size = _world.size
	if is_instance_valid(_seat):
		_seat.size = _world.size
	_overlay.size_2d_override = Vector2i(get_viewport().get_visible_rect().size.round())
	_overlay.size_2d_override_stretch = true
	_overlay.disable_3d = view != "cockpit"
	if view == "retinal":
		if not is_instance_valid(_seat):
			_make_seat_layer()
		_seat.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_seat_blend.show()
	_overlay.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# The original layer's parent continues to own input.
	_hud.custom_viewport = _overlay
	get_parent().custom_viewport = _overlay
	for child in _main.get_children():
		if child is DebugScenes:
			for extra in child.get_children():
				if extra is CanvasLayer and extra.layer == 90 and extra.visible:
					# DebugScene may exit before us. Keep its own CanvasLayer
					# attached to the root, including its engine signal bindings.
					for label in extra.get_children():
						if label is Label and label.visible:
							var copy := label.duplicate() as Label
							_debug_layer.add_child(copy)
							label.hide()
							_debug_labels.append([label,copy])
	if is_instance_valid(Game.fps_counter):
		_extra_layers.append(Game.fps_counter)
	for extra in _extra_layers:
		extra.custom_viewport = _overlay
	_old_chase = _main.chase_view.self_modulate
	_main.chase_view.self_modulate = Color(1,1,1,0)
	if view == "retinal":
		_panels.append(_retinal)
		_retinal.hide()
		_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_surface.material_override = _main.cockpit.retinal_bg
		_image.texture = _screen.get_texture()
	elif view == "cockpit":
		# The normal NEW sensor covers all displays with one off-axis
		# frustum. Align that one sensor with the presentation surface.
		# Reuse the real powered display shader (scanlines, rain, damage).
		# Only the video quads move out of the transparent cockpit pass.
		# The 3D beams, consoles, pilot, instruments and HUD stay there.
		var ck: Cockpit = _main.cockpit
		for panel in ck.panels:
			if panel.visible:
				_panels.append(panel)
				panel.hide()
		_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_surface.material_override = ck.feeds[0]["mat"]
		_image.texture = _screen.get_texture()
	else:
		_image.texture = _world.get_texture()
	get_viewport().disable_3d = true
	_composite.show()
	get_parent().set_fg_layers(_image.texture.get_rid(), _overlay.get_texture().get_rid())
	print("NDIV FG layers ",view," ",_world.size," hud=",_overlay.size_2d_override,
			" window=",DisplayServer.window_get_size()," mode=",DisplayServer.window_get_mode())

func _sync_cockpit() -> void:
	var ck: Cockpit = _main.cockpit
	var eye := ck.pilot_cam
	var camera := ck.sensor_cam
	var tan_v := tan(deg_to_rad(eye.fov) * 0.5)
	var tan_h := tan_v * _world.size.x / _world.size.y
	var active_eye := _seat_cam if _view == "retinal" else _pilot
	active_eye.global_transform = eye.global_transform
	active_eye.set_perspective(eye.fov,eye.near,eye.far)
	active_eye.cull_mask = eye.cull_mask
	_front.basis = eye.basis
	_front.fov = eye.fov
	_surface.mesh.size = Vector2(tan_h,tan_v) * 4.0
	if _view == "retinal":
		# With no VR eyes there is no need to overscan the sensor at
		# presentation. Match depth and motion to every display pixel.
		camera.fov = eye.fov
		ck.retinal_bg.set_shader_parameter(&"tan_v",tan_v)
		ck.retinal_bg.set_shader_parameter(&"tan_h",tan_h)
		return
	if camera.projection == Camera3D.PROJECTION_FRUSTUM:
		_camera_before = {"size":camera.size,"offset":camera.frustum_offset,"fov":camera.fov}
	camera.set_perspective(eye.fov,camera.near,camera.far)
	var feed: Dictionary = ck.feeds[0]
	ck.feed_param(feed,&"main_tan_c",Vector2.ZERO)
	ck.feed_param(feed,&"main_tan_v",tan_v)
	ck.feed_param(feed,&"main_tan_h",tan_h)

func _leave() -> void:
	if _view.is_empty():
		return
	if is_instance_valid(get_parent()):
		get_parent().set_fg_layers(RID(), RID())
	_enabled = false
	_rate_sample = {}
	_confirmed = false
	_last_confirmed = 0
	if not _stopped and is_instance_valid(get_parent()):
		_state = ""
		get_parent().fg_notice("", false)
	if is_instance_valid(_hud) and _hud.is_inside_tree():
		_hud.custom_viewport = get_tree().root
	if get_parent() and get_parent().is_inside_tree():
		get_parent().custom_viewport = get_tree().root
	for extra in _extra_layers:
		if is_instance_valid(extra) and extra.is_inside_tree():
			extra.custom_viewport = get_tree().root
	_extra_layers.clear()
	for pair in _debug_labels:
		if is_instance_valid(pair[0]):
			pair[0].show()
		if is_instance_valid(pair[1]):
			pair[1].hide()
			pair[1].queue_free()
	_debug_labels.clear()
	for panel in _panels:
		if is_instance_valid(panel):
			panel.show()
	_panels.clear()
	if is_instance_valid(_main) and is_instance_valid(_main.chase_view):
		_main.chase_view.self_modulate = _old_chase
	if is_instance_valid(_main) and is_instance_valid(_main.cockpit) and is_inside_tree():
		var ck: Cockpit = _main.cockpit
		get_viewport().disable_3d = bool(_main.chase or _main.cinema or _main._outside)
		if _view == "retinal" and ck.lore and is_instance_valid(ck.sensor_cam) and is_instance_valid(ck.pilot_cam) and ck.retinal_bg != null:
			ck.sensor_cam.fov = minf(ck.pilot_cam.fov + Cockpit.RETINAL_MARGIN,150.0)
			var tv := tan(deg_to_rad(ck.sensor_cam.fov) * 0.5)
			ck.retinal_bg.set_shader_parameter(&"tan_v",tv)
			ck.retinal_bg.set_shader_parameter(&"tan_h",tv * _world.size.x / _world.size.y)
		if _view == "cockpit" and ck.rig_new and not _camera_before.is_empty() and is_instance_valid(ck.sensor_cam) and ck.sensor_cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
			var camera := ck.sensor_cam
			camera.fov = _camera_before.fov
			camera.set_frustum(_camera_before.size,_camera_before.offset,camera.near,camera.far)
			ck.feed_param(ck.feeds[0],&"main_tan_c",Vector2(ck._fit.x,ck._fit.y))
			ck.feed_param(ck.feeds[0],&"main_tan_v",ck._main_tv)
			ck.feed_param(ck.feeds[0],&"main_tan_h",ck._main_th)
	_camera_before.clear()
	if is_instance_valid(_seat):
		_seat.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_seat_blend.hide()
	if is_instance_valid(_composite):
		_composite.hide()
		_overlay.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("NDIV FG detached ",_view)
	_view = ""

func _abort(reason: String) -> void:
	_last_reason = reason
	_leave()
	Game.suspend_fg()
	get_parent().update_reflex()
	_notice("stopped", "FG OFF   /   " + reason, true)
	set_process(false)

func _process(_delta: float) -> void:
	if _stopped:
		return
	var wanted := _want_view()
	if wanted.is_empty():
		if _wait_since == 0:
			_wait_since = Time.get_ticks_msec()
		if not _view.is_empty():
			_leave()
			_state = ""
		if get_parent()._active and Time.get_ticks_msec() - _wait_since > 1400 and _block != "waiting for gameplay":
			if _block == "VSync still enabled":
				_abort(_block)
				return
			_last_reason = _block
			_notice("standby", "FG OFF   /   " + _block, true)
		return
	_wait_since = 0
	_last_reason = ""
	if wanted != _view or (is_instance_valid(_overlay) and _overlay.size != _world.size):
		_leave()
		var state: Dictionary = get_parent()._status()
		if not get_parent()._active or not state.get("active",false) or state.get("world_id",0) != _world.get_instance_id():
			return
		_join(wanted,state)
	if _view.is_empty():
		return
	get_viewport().disable_3d = true
	if _view == "cockpit" or _view == "retinal":
		_sync_cockpit()
	for pair in _debug_labels:
		if is_instance_valid(pair[0]):
			pair[1].text = pair[0].text
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + (350 if _confirmed else 100)
	var s: Dictionary = get_parent()._status()
	var fg: Dictionary = s.get("frame_generation",{})
	_run_valid = int(s.get("layers_ok",0))
	_run_invalid = int(s.get("layers_invalid",0))
	if _run_invalid - _bad > 4 or (_run_valid - _checked < 3 and now - _since > 3500):
		print("NDIV FG input failure ", JSON.stringify(fg), " valid=", _run_valid, " invalid=", _run_invalid)
		_abort("invalid display layers")
		return
	if _run_valid - _checked < 3:
		return
	if not _eligible or _multiplier > Game.Upscale.fg_limit(fg) or not s.get("active",false):
		print("NDIV FG unavailable ", JSON.stringify(fg))
		_abort("runtime unavailable")
		return
	if not _enabled:
		_enabled = true
		_since = now
		_sampled_pair = _run_valid
		get_parent().set_fg_layers(_image.texture.get_rid(), _overlay.get_texture().get_rid(), _multiplier)
		_notice("request","FG   /   checking presented frames")
		return
	var n := Game.Upscale.fg_observed(fg, _multiplier)
	var fresh := _run_valid > _sampled_pair
	_sampled_pair = _run_valid
	if fresh and n >= 2:
		_peak = maxi(_peak,n)
		_shown += 1
		_last_confirmed = now
		_since = now
		_last_observed = n
		# Keep the last confirmed counters for the release log. Live counters
		# are reset on pause or shutdown and must never reuse this copy.
		_last_verified = {"reports":fg.get("report_count", 0), "frames":fg.get("reported_frames", 0),
			"last":n, "presentation":fg.get("presentation", RenderApi.running())}
		if n == _multiplier:
			_matched += 1
		if not _confirmed or (_state == "partial" and n == _multiplier):
			_confirmed = true
			if n == _multiplier:
				_notice("presented","FG %dx   /   UI recomposed" % n)
			else:
				_notice("partial","FG %dx requested   /   %d presented" % [_multiplier, n])
	elif now - _since > 7500:
		print("NDIV FG no confirmation ",JSON.stringify(fg))
		_abort("no confirmed generated frames")
	elif _confirmed and now - _last_confirmed >= 1500:
		_confirmed = false
		_notice("request","FG   /   checking presented frames")

func _recent() -> bool:
	return _enabled and _confirmed and Time.get_ticks_msec() - _last_confirmed <= 1500


func sample_rates(fg: Dictionary) -> Dictionary:
	if not _recent() or not Game.Upscale.fg_matches(Game.gfx_sel, fg) or int(fg.get("num_frames_to_generate", 0)) + 1 != _multiplier:
		_rate_sample = {}
		return {}
	var rates := Game.Upscale.fg_rates(_rate_sample, fg)
	_rate_sample = fg
	return rates


func detail(fg: Dictionary, rates: Dictionary) -> String:
	var label := "FG  %dx requested" % _multiplier
	if not _eligible or _state == "stopped":
		return "FG  OFF (%s, %dx requested)" % [_last_reason, _multiplier]
	if not _recent():
		return label + (" / checking" if _enabled else " / paused")
	if rates.is_empty():
		return "%s / last %d presented" % [label, _last_observed]
	var source := "DXGI" if fg.get("provider", "") == "fsr31" else "SDK"
	if fg.get("presentation", "") == "vk":
		source = "VK"
	elif fg.get("presentation", "") == "vk_dx12":
		source = "VK>DX12"
	return "%s / %s %d FPS (%.2fx)" % [label, source, rates.fps, rates.ratio]


func summary(s: Dictionary) -> Dictionary:
	var fg: Dictionary = s.get("frame_generation",{}).duplicate()
	fg["state"] = _state
	fg["view"] = _last_view
	fg["paired_frames"] = s.get("layers_ok",0)
	fg["provider_invalid_pairs"] = fg.get("invalid_pairs", 0)
	fg["invalid_pairs"] = s.get("layers_invalid",0)
	fg["last_confirmed"] = _last_verified
	fg["confirmed_samples"] = _shown
	fg["max_presented"] = _peak
	fg["requested_multiplier"] = _multiplier
	fg["matching_samples"] = _matched
	fg["last_observed"] = _last_observed
	fg["recent_confirmation"] = _enabled and _last_confirmed > 0 and Time.get_ticks_msec() - _last_confirmed < 1500
	fg["blocked_reason"] = _last_reason
	return fg

func stop() -> void:
	if _stopped:
		return
	_stopped = true
	set_process(false)
	_leave()

func _exit_tree() -> void:
	stop()
