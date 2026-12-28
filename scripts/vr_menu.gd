class_name VrMenu
extends Node
## VR: WHAT'S DRAWN FLAT, SHOWN IN THE HEADSET. The HUD's layer is already on VrRig's sheet; here every other flat layer of the
## sortie (the game menu and its settings, the radio wheel, the quick list, the PAUSED card, questions) is drawn on it too, so
## nothing in a sortie needs the monitor. Their input stays where it was, in the window: a controller points at the sheet and is
## the mouse there (the trigger clicks, its stick up / down is the wheel).
##
## THE SHEET hangs in front of the head while flying (its marks must line up with the world). With a menu up, or a view from
## outside the machine on it (the chase camera, the pod's, the debrief), it stands still in front of the seat instead, so the head
## can look about it: a picture that size nailed to the face is sickening and its corners can't be read.

const DIST := 3.0  # real m: the standing sheet from the seat
const TALL := 2.3  # real m
const WHEEL_S := 0.12  # s between the wheel's steps with the stick held over

var rig: VrRig
var up := false  # a menu has the controllers
var standing := false
var at := Vector2(-1, -1)  # the pointer, in the HUD's own pixels
var _hand := 1  # the one that points: the last trigger pulled
var _down := false
var _trig: Array[bool] = [true, true]
var _back := true
var _wheel_t := 0.0
var _dot: ColorRect
var _taken: Array[CanvasLayer] = []


func setup(r: VrRig) -> void:
	rig = r
	process_mode = Node.PROCESS_MODE_ALWAYS
	var top := CanvasLayer.new()
	top.layer = 127
	r.hud_vp.add_child(top)
	_dot = ColorRect.new()
	_dot.color = Color(1.0, 0.72, 0.25)
	_dot.size = Vector2(10, 10)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.visible = false
	top.add_child(_dot)


func _ready() -> void:
	_scan(get_tree().root)
	get_tree().node_added.connect(_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_added):
		get_tree().node_added.disconnect(_added)
	for l in _taken:
		if is_instance_valid(l):
			l.custom_viewport = get_tree().root  # (back on the window: null isn't taken)
	_taken.clear()


func _scan(n: Node) -> void:
	if n is SubViewport:
		return
	_added(n)
	for c in n.get_children():
		_scan(c)


func _added(n: Node) -> void:
	if n is LoadingScreen or n is CanvasLayer and n.scene_file_path == "" and n.get_script() != null and (n.get_script() as Script).resource_path == "res://scripts/dive/insertion.gd":
		return  # (whole-window pictures: they stay in the window, which VrFront shows while they're up)
	if n is CanvasLayer and n.get_viewport() == get_tree().root and (n as CanvasLayer).custom_viewport == null:
		(n as CanvasLayer).custom_viewport = rig.hud_vp
		_taken.append(n)


## Each frame, before the controls: is a menu up, and the pointer on it.
func tick(dt: float, m: Node) -> void:
	var pm = m.get("pause_menu")
	up = pm != null and (pm.is_open or pm.key_paused)
	var flat: bool = up or not rig.inside or not rig.seated()
	if flat != standing:
		standing = flat
		rig.stand(flat)
	_dot.visible = up
	if not up:
		if _down:
			_button(false)
		_trig[0] = true  # (a trigger still down from the fight isn't a click)
		_trig[1] = true
		_back = true  # (the B that opened it)
		return
	for i in 2:
		var t := rig.axis(i, &"trigger") > VrRig.PULL
		if t and not _trig[i] and not _down:
			if i != _hand:
				_hand = i  # (that hand takes the pointer over; the same pull clicks)
			_point()
			_button(true)
		elif not t and _down and i == _hand:
			_button(false)
		_trig[i] = t
		if not is_inside_tree():
			return  # (that click left the sortie)
	_point()
	var back := rig.down(0, &"by_button") or rig.down(1, &"by_button")
	if back and not _back:  # (B or Y: a page back, or shut; Esc's own way)
		if pm.key_paused:
			pm.press_pause()
		else:
			PadInput.key(KEY_ESCAPE, true)
			PadInput.key(KEY_ESCAPE, false)
	_back = back
	var y := rig.stick(_hand).y
	_wheel_t -= dt
	if absf(y) > 0.5 and _wheel_t <= 0.0:
		_wheel_t = WHEEL_S
		for d: bool in [true, false]:
			_click(MOUSE_BUTTON_WHEEL_UP if y > 0.0 else MOUSE_BUTTON_WHEEL_DOWN, d)


func _point() -> void:
	var p := rig.on_sheet(_hand)
	if p.x < 0.0 or p.distance_squared_to(at) < 0.25:
		return
	var ev := InputEventMouseMotion.new()
	ev.device = PadInput.DEVICE
	ev.position = p
	ev.global_position = p
	ev.relative = p - at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	at = p
	_dot.position = p - _dot.size * 0.5
	get_tree().root.push_input(ev, true)


func _button(down: bool) -> void:
	_down = down
	if down:
		rig.buzz(_hand, 0.3, 0.02)
	_click(MOUSE_BUTTON_LEFT, down)


func _click(b: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.device = PadInput.DEVICE
	ev.button_index = b
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down and b == MOUSE_BUTTON_LEFT else 0
	get_tree().root.push_input(ev, true)
