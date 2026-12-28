extends Node
## 0.7.11 native tactical map. Keep the game's map renderer, zoom, terrain
## projection and animation. Hold to open, keep flying with keyboard controls.
# In 0.7.11 the pause menu consumes Escape before autoload input handlers.
# Intercept that key only while the map has priority, on the scene's own layer.
class CancelKey extends Node:
	var receiver
	func _input(e:InputEvent)->void:
		if e is InputEventMouseMotion or (e is InputEventMouseButton and e.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]):
			receiver._pointer(e)
			return
		if e.is_action("ui_cancel") or e.is_action("pause"):
			get_viewport().set_input_as_handled()
			if e.is_pressed() and not e.is_echo():receiver._abort()

const MAP := &"tactical_map"
const INACTIVE_DEVICE:=0x7fffffff
var _mouse_bindings:Dictionary={}
var _front:CancelKey
var _tac
var _player
var _mouse_mode:=Input.MOUSE_MODE_VISIBLE
var _click:=Callable()
var _cancel:=Callable()
var _latched:=false

func _ready()->void:
	process_priority=-4000
	process_physics_priority=-4000
	set_process(false)
	set_physics_process(false)

func bind(click:Callable,cancel:Callable)->void:
	_click=click
	_cancel=cancel

func is_open()->bool:
	return _latched and is_instance_valid(_tac) and _tac.held and _tac.is_visible_in_tree()

func map_rect()->Rect2:
	if not is_open():return Rect2()
	var clip:Control=_tac._clip
	return clip.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,clip.size)

func project(world:Vector3)->Vector2:
	if not is_open():return Vector2.INF
	return _tac._clip.get_global_transform_with_canvas()*_tac._px3(world)

func unproject(pixel:Vector2):
	if not pixel.is_finite() or not map_rect().has_point(pixel):return null
	var clip:Control=_tac._clip
	var offset:=clip.get_global_transform_with_canvas().affine_inverse()*pixel-clip.size*.5
	var xz:Vector2=_tac._view+offset*float(_tac._m_px)
	var result:=Vector3(xz.x,0.,xz.y)
	var terrain:=get_node_or_null("/root/Terrain")
	if not is_instance_valid(terrain) or not result.is_finite():return null
	result.y=terrain.ground(result)
	return result if result.is_finite() else null

func _begin()->bool:
	var sc=get_tree().current_scene
	if get_tree().paused or not is_instance_valid(sc) or not sc.is_node_ready() or not sc.has_method("my_tsf"):return false
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or get_parent().board.expanded or get_parent().results:return false
	var hud=sc.get("hud")
	var t=hud.get("tac") if is_instance_valid(hud) else null
	var p=sc.get("player")
	if not is_instance_valid(t) or not t.has_method("_allowed") or not t._allowed() or t.held:return false
	if not is_instance_valid(p) or not p.input_enabled or not p.alive or p.locked_out:return false
	_mouse_mode=Input.mouse_mode
	Input.action_press(MAP)
	t._open()
	if not t.held:
		Input.action_release(MAP)
		return false
	_front=CancelKey.new()
	_front.receiver=self
	_front.process_mode=Node.PROCESS_MODE_ALWAYS
	sc.add_child(_front)
	_tac=t
	_player=p
	_latched=true
	_tac.tree_exiting.connect(_finish,CONNECT_ONE_SHOT)
	_capture_mouse()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	set_process(true)
	set_physics_process(true)
	return true

# Consuming events alone leaves just_pressed edges visible to weapons.
# Route mouse bindings to an unused device until release. Keep keyboard
# bindings, action order and the game's saved controls untouched.
func _capture_mouse()->void:
	for action in InputMap.get_actions():
		if action==MAP or action.begins_with("ui_"):continue
		for event in InputMap.action_get_events(action):
			if not event is InputEventMouseButton:continue
			if _mouse_bindings.has(event):continue
			_mouse_bindings[event]=event.device
			if Input.is_mouse_button_pressed(event.button_index) and Input.is_action_pressed(action):
				Input.action_release(action)
			event.device=INACTIVE_DEVICE

func _restore_mouse()->void:
	for event in _mouse_bindings:
		event.device=_mouse_bindings[event]
	_mouse_bindings.clear()

func _abort()->void:
	if not _cancel.is_valid() or not _cancel.call():_finish(false)

func _finish(notify:=true)->void:
	if not _latched:return
	_latched=false
	if is_instance_valid(_front):
		_front.set_process_input(false)
		_front.queue_free()
	_front=null
	set_process(false)
	set_physics_process(false)
	Input.action_release(MAP)
	if is_instance_valid(_tac):
		if _tac.tree_exiting.is_connected(_finish):_tac.tree_exiting.disconnect(_finish)
		if _tac.held:_tac._close()
	_restore_mouse()
	if Input.mouse_mode==Input.MOUSE_MODE_VISIBLE:Input.mouse_mode=_mouse_mode
	_tac=null
	_player=null
	if notify and _cancel.is_valid():_cancel.call()

func _process(_dt:float)->void:
	if not is_open() or not is_instance_valid(_player) or not _player.alive or not _tac._allowed() or get_tree().paused or get_parent().results:
		_finish()
	elif Input.mouse_mode!=Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _physics_process(dt:float)->void:
	_process(dt)

func _input(e:InputEvent)->void:
	if e.is_action(MAP):
		if e.is_action_pressed(MAP):
			if not _latched and not _begin():return
		elif _latched and e.is_action_released(MAP):
			_finish()
		elif not _latched:return
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouse:_pointer(e)

func _pointer(e:InputEvent)->void:
	if not is_open() or e.is_action(MAP):return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
		if _cancel.is_valid():_cancel.call()
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		if _click.is_valid():_click.call(e.position)
	# The scene's map handles wheel input before autoloads. Consume the rest
	# before dispatch to the native mech, camera, weapons and pause menu.
	get_viewport().set_input_as_handled()

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_finish()

func _exit_tree()->void:
	_finish()

