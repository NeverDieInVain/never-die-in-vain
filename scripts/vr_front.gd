class_name VrFront
extends Node
## VR: EVERYTHING OUTSIDE A COCKPIT, IN THE HEADSET (the Developer 2026-12-24: "put the main menu and lobby in as well, use your
## best judgement as its just a prototype"). One plain dark room with one big screen standing in it, and on that screen the game's
## window exactly as the monitor shows it: the main menu and its pages, the base, the briefing, loading, the intro, cutscenes.
## Nothing in those is changed or moved: the window is drawn as always (so the monitor is a true mirror) and its picture is hung
## in here.
##
## WHO HAS THE HEADSET. Made at launch, there till the game closes, whatever scenes come and go. A sortie's cockpit has its own
## rig (scripts/vr_rig.gd): it's given the headset once it's built and the loading screen is done, and hands it back when it goes, when
## a loading screen comes up over it, or while the orbital drop plays. Each frame _process asks who should have it (_mine); one
## viewport has use_xr, one XROrigin3D is current, never both. The seat (recentred) goes with it: forward stays forward.
##
## THE CONTROLLERS are the mouse and a few keys here (docs/VR_CONTROL_SCHEME.md): point, trigger = click, right stick = wheel, left
## stick = walk (or the arrow keys), A = use / next, B = back, X and Y = the base's own two keys, left grip = run. The strip under
## the screen always says what they do now. Text boxes bring up VrKeys, a keyboard for the pointer.
##
## A step of a load that takes seconds draws no frame, here as on the monitor: the headset's own software keeps the last picture
## turning with the head, or shows its own room. Between steps this draws.
##
## TEST: --vr-dry with --vr-front=<timetable> (VrFake's grammar; its clock runs only while the headset is here).

const DIST := 2.6  # m
const TALL := 1.95  # m: at 16:9 the screen is 67 degrees wide
const DARK := Color(0.012, 0.015, 0.02)
const WHEEL_S := 0.12
const HOLD_PX := 14.0  # the pointer stays put this far round a click (a trigger's pull shakes the hand)
const AFTER_NEXT_MS := 1200  # a talk just over: A pressed once too often doesn't stand you up out of the briefing
const ARROW := 0.55  # the left stick past this is an arrow key
const TAKE_BACK := 0.05  # of the screen's height: the pointer moved this far takes over again from the left stick

static var me: VrFront

var origin: XROrigin3D
var cam: XRCamera3D
var hands: Array[XRController3D] = []
var fake: VrFake
var mine := true  # the headset is here, not in a cockpit
var at := Vector2(-1, -1)  # the pointer, in the window's own (stretched) pixels
var keys: VrKeys
var _vp: SubViewport
var _room: Node3D
var _sheet: MeshInstance3D
var _dot: MeshInstance3D
var _beam: MeshInstance3D
var _strip: Label3D
var _hand := 1
var _by_stick := false  # the left stick picked last: A presses what it's on, not what's under the pointer
var _stick_at := Vector2(-1, -1)  # .. and where the pointer was then
var _down := false
var _down_at := Vector2.ZERO
var _btn := {}
var _held := {}  # a button -> the key it holds down
var _walk := false
var _wheel_t := 0.0
var _centred := false
var _live := false
var _t := 0.0
var _esc: PauseMenu
var _say := ""
var _next_ms := 0  # when something was last waiting on A to go on


static func start(parent: Node) -> void:
	if me != null or not VrRig.wanted():
		return
	me = VrFront.new()
	me.name = "VrFront"
	parent.add_child(me)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100  # (before the scenes: a press is seen the same frame)
	_live = VrRig.live()
	fake = VrFake.parse("--vr-front=")
	if fake != null:
		fake.rig = self
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.size = Vector2i(256, 256)  # (the headset sets its own)
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_room = Node3D.new()
	_vp.add_child(_room)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = DARK
	var we := WorldEnvironment.new()
	we.environment = env
	_room.add_child(we)
	origin = XROrigin3D.new()
	_room.add_child(origin)
	cam = XRCamera3D.new()
	cam.near = 0.05
	cam.far = 40.0
	origin.add_child(cam)
	for i in 2:
		var h := XRController3D.new()
		h.tracker = &"left_hand" if i == 0 else &"right_hand"
		origin.add_child(h)
		hands.append(h)
		h.add_child(_box(Vector3(0.035, 0.03, 0.11), VrPad.CYAN))
	_beam = _box(Vector3(0.003, 0.003, 1.0), Color(VrPad.CYAN, 0.35))
	_room.add_child(_beam)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = QuadMesh.new()
	var sm := _flat(Color.WHITE)
	sm.albedo_texture = get_tree().root.get_texture()
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_sheet.material_override = sm
	_sheet.position = Vector3(0, 0, -DIST)
	_room.add_child(_sheet)
	_dot = MeshInstance3D.new()
	var dm := QuadMesh.new()
	dm.size = Vector2(0.016, 0.016)
	_dot.mesh = dm
	_dot.material_override = _flat(Color(1.0, 0.72, 0.25))
	_sheet.add_child(_dot)
	var floor_mesh := MeshInstance3D.new()  # (something level underfoot: a bare void is what turns people's stomachs)
	var disc := CylinderMesh.new()
	disc.top_radius = 3.5
	disc.bottom_radius = 3.5
	disc.height = 0.01
	floor_mesh.mesh = disc
	floor_mesh.material_override = _flat(Color(0.03, 0.037, 0.047))
	floor_mesh.position = Vector3(0, -1.3, -0.5)
	_room.add_child(floor_mesh)
	_strip = Label3D.new()
	_strip.font = Game.font
	_strip.font_size = 44
	_strip.pixel_size = 0.0011
	_strip.modulate = Color(0.62, 0.78, 0.86)
	_strip.position = Vector3(0, -TALL * 0.5 - 0.09, -DIST)
	_room.add_child(_strip)
	keys = VrKeys.new()
	add_child(keys)
	if _live:
		var x := XRServer.find_interface("OpenXR")
		if x.has_signal(&"pose_recentered"):
			x.connect(&"pose_recentered", func(): if mine: recentre())
	mine = false
	_take()
	print("VR FRONT: up (%s)" % ("headset" if _live else "no headset"))


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _box(size: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _flat(c)
	return mi


# --- whose headset it is ---

func _mine() -> bool:
	var r := VrRig.me
	return r == null or not is_instance_valid(r) or LoadingScreen.active() or r.flat_show()


## Here: from a cockpit (its seat kept), or at launch.
func _take(leaving := false) -> void:
	if mine:
		return
	mine = true
	var r := VrRig.me
	if r != null and is_instance_valid(r) and r.worn:
		if r.centred():
			origin.transform = Transform3D(r.origin.transform.basis, r.origin.transform.origin / r.origin.world_scale)
			_centred = true
		r.unwear(leaving)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.use_xr = _live
	origin.current = true
	cam.make_current()
	for k: StringName in [&"a", &"b", &"x", &"y", &"t0", &"t1", &"g", &"c0", &"c1", &"rc"]:
		_btn[k] = true  # (a button still down from the fight isn't a press)
	print("VR FRONT: has the headset")


func _give(r: VrRig) -> void:
	mine = false
	_let_go()
	_vp.use_xr = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	origin.current = false
	r.wear(origin.transform if _centred else null)
	print("VR FRONT: the cockpit has the headset")


## Awaited before a long step with no frames in it (a change of scene): what the window shows now is on the screen in here too,
## which is a frame behind it, after the frame or two a hand-over takes. Nothing on a monitor.
static func shown() -> void:
	if me == null or not me._live:
		return
	for i in 3:
		await RenderingServer.frame_post_draw


## VrRig on its way out of the tree: at once, so no frame goes by with nobody drawing for the headset.
func rig_gone() -> void:
	_take(true)


func recentre() -> void:
	print("VR FRONT: recentred")
	var e := cam.transform
	var b := Basis(Vector3.UP, -e.basis.get_euler().y)
	origin.transform = Transform3D(b, -(b * e.origin))
	_centred = true


# --- the controllers, read (or the pretend ones) ---

func axis(i: int, n: StringName) -> float:
	return float(fake.val[i].get(n, 0.0)) if fake != null else hands[i].get_float(n)


func down(i: int, n: StringName) -> bool:
	return float(fake.val[i].get(n, 0.0)) > 0.5 if fake != null else hands[i].is_button_pressed(n)


func stick(i: int) -> Vector2:
	return fake.stick[i] if fake != null else hands[i].get_vector2(&"primary")


func _edge(k: StringName, now: bool) -> bool:
	var was := bool(_btn.get(k, false))
	_btn[k] = now
	return now and not was


func _process(dt: float) -> void:
	if fake != null and LoadingScreen.showing() and DisplayServer.get_name() == "headless":
		RenderingServer.frame_post_draw.emit.call_deferred()  # (--loadscreen=headless: nothing's drawn there, and every step of a load waits for a drawn frame)
	var want := _mine()
	if want != mine:
		if want:
			_take()
		else:
			_give(VrRig.me)
	keys.tick(mine or (VrRig.me != null and is_instance_valid(VrRig.me) and VrRig.me.menu.up))
	if not mine or dt <= 0.0:
		return
	if fake != null:
		_t += minf(dt, 0.1)
		_t = fake.wait(_t, get_tree())
		fake.tick(_t)
		for i in 2:
			hands[i].transform = fake.xf(i)
	if not _centred and cam.position != Vector3.ZERO:
		recentre()
	var vs := px()
	if vs.x < 16.0 or vs.y < 16.0:
		return
	(_sheet.mesh as QuadMesh).size = Vector2(TALL * vs.x / vs.y, TALL)
	var c0 := down(0, &"primary_click")
	var c1 := down(1, &"primary_click")
	if _edge(&"rc", c0 and c1):
		recentre()
		_btn[&"both"] = true
	_pointer()
	_sticks(dt)
	_buttons(c0, c1)
	_words()


## The window's size as its screens lay themselves out: what the pointer's `at` is in.
func px() -> Vector2:
	return get_tree().root.get_visible_rect().size


## Where hand i points on the screen ((-1, -1): off it).
func on_sheet(i: int) -> Vector2:
	var hx := origin.transform * hands[i].transform
	var o := hx.origin - _sheet.position
	var d := hx.basis * Vector3.FORWARD
	if d.z > -0.01:
		return Vector2(-1, -1)
	var q := o - d * (o.z / d.z)
	var z := (_sheet.mesh as QuadMesh).size
	var uv := Vector2(q.x / z.x + 0.5, 0.5 - q.y / z.y)
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return Vector2(-1, -1)
	return uv * px()


func _pointer() -> void:
	for i in 2:
		var t := axis(i, &"trigger") > VrRig.PULL
		if _edge(&"t0" if i == 0 else &"t1", t) and not _down:
			_hand = i  # (that hand takes the pointer over; the same pull clicks)
			_by_stick = false
			_point()
			_click(true)
		elif not t and _down and i == _hand:
			_click(false)
	_point()
	var on := on_sheet(_hand)
	var hx := origin.transform * hands[_hand].transform
	var z := (_sheet.mesh as QuadMesh).size
	_dot.visible = on.x >= 0.0
	_beam.visible = _dot.visible
	if not _dot.visible:
		return
	var uv := at / px()
	_dot.position = Vector3((uv.x - 0.5) * z.x, (0.5 - uv.y) * z.y, 0.004)
	var to := _sheet.transform * _dot.position
	if hx.origin.distance_to(to) > 0.1:
		_beam.transform = Transform3D(Basis.looking_at(to - hx.origin).scaled_local(Vector3(1, 1, hx.origin.distance_to(to))), (hx.origin + to) * 0.5)


func _point() -> void:
	var p := on_sheet(_hand)
	if _by_stick:  # (a resting hand's tremor would take the highlight off what the stick's on)
		if p.x < 0.0 or _stick_at.x >= 0.0 and p.distance_to(_stick_at) < px().y * TAKE_BACK:
			return
		_by_stick = false
	if p.x < 0.0 or p.distance_squared_to(at) < 0.25 or (_down and _btn.get(&"still", false) and p.distance_to(_down_at) < HOLD_PX):
		return
	_btn[&"still"] = false
	var ev := InputEventMouseMotion.new()
	ev.device = PadInput.DEVICE
	ev.position = get_tree().root.get_final_transform() * p
	ev.global_position = ev.position
	ev.relative = p - at if at.x >= 0.0 else Vector2.ZERO
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	at = p
	Input.parse_input_event(ev)
	if _live and get_window().has_focus() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.warp_mouse(p)  # (for what asks where the mouse is instead of listening; another window in front keeps its mouse)


func _click(on: bool, b := MOUSE_BUTTON_LEFT) -> void:
	if at.x < 0.0:
		return
	if b == MOUSE_BUTTON_LEFT:
		_down = on
		_down_at = at
		_btn[&"still"] = on
		if on and _live:
			hands[_hand].trigger_haptic_pulse(&"haptic", 0.0, 0.3, 0.02, 0.0)
	var ev := InputEventMouseButton.new()
	ev.device = PadInput.DEVICE
	ev.button_index = b
	ev.pressed = on
	ev.position = get_tree().root.get_final_transform() * at
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if on and b == MOUSE_BUTTON_LEFT else 0
	Input.parse_input_event(ev)


const WALKS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
const ARROWS := [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]

func _sticks(dt: float) -> void:
	var r := stick(1).y
	_wheel_t -= dt
	if absf(r) > 0.5 and _wheel_t <= 0.0:
		_wheel_t = WHEEL_S
		for d: bool in [true, false]:
			_click(d, MOUSE_BUTTON_WHEEL_UP if r > 0.0 else MOUSE_BUTTON_WHEEL_DOWN)
	var l := stick(0)
	var on_foot := _where() == "walk"
	var len := clampf((l.length() - 0.15) / 0.75, 0.0, 1.0)
	if on_foot and len > 0.0:
		_walk = true
		var v := l.normalized() * (0.5 + 0.5 * len)  # (over ui_'s own dead zone, so a small push is a slow walk)
		for w in [[&"ui_right", v.x], [&"ui_left", -v.x], [&"ui_up", v.y], [&"ui_down", -v.y]]:
			if float(w[1]) > 0.0:
				Input.action_press(w[0], w[1])
			else:
				Input.action_release(w[0])
	elif _walk:
		_walk = false
		for a in WALKS:
			Input.action_release(a)
	var way := [-l.x, l.x, l.y, -l.y]
	for i in 4:
		var k := StringName("arrow%d" % i)
		var was := _held.has(k)
		_hold(k, not on_foot and not TypingGuard.active() and float(way[i]) > ARROW and absf(float(way[i])) >= maxf(absf(l.x), absf(l.y)), ARROWS[i])
		if _held.has(k) and not was:
			_by_stick = true
			_stick_at = on_sheet(_hand)


## A button that is a key while it's down.
func _hold(k: StringName, on: bool, key: Key) -> void:
	if on and not _held.has(k):
		_held[k] = key
		PadInput.key(key, true)
	elif not on and _held.has(k):
		PadInput.key(_held[k], false)
		_held.erase(k)


func _let_go() -> void:
	if _down:
		_click(false)
	for k: StringName in _held.keys():
		PadInput.key(_held[k], false)
	_held.clear()
	_walk = false
	for a in WALKS:
		Input.action_release(a)


## What the buttons are for on this screen: "walk" (about the base), "next" (a scene or a talk that waits to go on), or "point".
func _where() -> String:
	if LoadingScreen.active():
		return "load"
	if VrRig.me != null:
		return "drop"  # (the orbital drop, over a sortie)
	if TypingGuard.active():
		return "point"
	var s := get_tree().current_scene
	if s == null or s.scene_file_path == "res://menu.tscn":
		return "point"
	if s.scene_file_path != LobbyLayout.ISO_SCENE:
		return "next"
	if s.panel != null and not s.panel is CharChat:
		return "point"
	if s._card_skip.is_valid() or s.intro_hold or s.panel is CharChat or s.get_node_or_null("AwardsCeremony") != null \
			or (s.flow != null and s.flow.phase == "briefing"):
		return "next"
	if not is_instance_valid(_esc):
		for c in s.get_children():
			if c is PauseMenu:
				_esc = c  # (the base's Esc menu)
	if is_instance_valid(_esc) and _esc.is_open or s.games != null and s.games.busy():
		return "point"
	return "walk"


func _buttons(c0: bool, c1: bool) -> void:
	var w := _where()
	var s := get_tree().current_scene
	var base := s != null and s.scene_file_path == LobbyLayout.ISO_SCENE
	if w == "next":
		_next_ms = Time.get_ticks_msec()
	var a := down(1, &"ax_button")
	if _edge(&"a", a):
		match w:
			"walk":
				if Time.get_ticks_msec() - _next_ms > AFTER_NEXT_MS:
					_hold(&"a", true, KEY_E)
			"next":
				_hold(&"a", true, KEY_SPACE)
			"drop":
				_hold(&"a", true, KEY_ENTER)
			"point":
				if _by_stick and get_tree().root.gui_get_focus_owner() != null and not TypingGuard.active():
					_hold(&"a", true, KEY_ENTER)  # (what the stick's highlight is on, as a gamepad's A)
				else:
					_hand = 1
					_by_stick = false
					_point()
					_click(true)
					_btn[&"a_click"] = true
	elif not a:
		_hold(&"a", false, KEY_NONE)
		if _btn.get(&"a_click", false):
			_btn[&"a_click"] = false
			_click(false)
	_press(&"b", down(1, &"by_button"), KEY_ESCAPE)
	var x := KEY_NONE
	if base and w == "walk":
		x = KEY_Q if s._opts.size() > 1 else (KEY_X if s.flow != null and s.flow.primed else KEY_NONE)
	_press(&"x", down(0, &"ax_button"), x)
	_press(&"y", down(0, &"by_button"), KEY_R if base and w in ["walk", "next"] else KEY_ESCAPE)
	_hold(&"run", w == "walk" and axis(0, &"grip") > VrRig.PULL, KEY_SHIFT)
	# A stick clicked by itself, as it's let go (both together: recentred).
	for i in 2:
		var c := c0 if i == 0 else c1
		var k: StringName = &"c0" if i == 0 else &"c1"
		var was := bool(_btn.get(k, false))
		_btn[k] = c
		if was and not c and not _btn.get(&"both", false) and base and w == "walk":
			if i == 1:
				PadInput.key(KEY_I, true)
				PadInput.key(KEY_I, false)
			elif Net.online():
				PadInput.key(KEY_ENTER, true)
				PadInput.key(KEY_ENTER, false)
	if not c0 and not c1:
		_btn[&"both"] = false


func _press(k: StringName, on: bool, key: Key) -> void:
	if _edge(k, on) and key != KEY_NONE:
		_hold(k, true, key)
	elif not on:
		_hold(k, false, key)


## The strip under the screen.
func _words() -> void:
	var t := ""
	match _where():
		"walk":
			var s := get_tree().current_scene
			t = "L STICK  walk    L GRIP  run    A  use / sit / talk    "
			if s._opts.size() > 1:
				t += "X  next choice    "
			elif s.flow != null and s.flow.primed:
				t += "X  cancel sortie    "
			t += "Y  ready    B  menu    R STICK  zoom    R STICK CLICK  inventory" + ("    L STICK CLICK  chat" if Net.online() else "")
		"next":
			t = "A  next / skip    TRIGGER  click    B  back"
		"drop":
			t = "A  skip the drop    B  leave"
		"point":
			t = ("A  choose    TRIGGER  click    " if _by_stick else "TRIGGER or A  click    ") + "L STICK  move    R STICK  scroll    B  back    BOTH STICKS CLICKED  recentre"
	if t != _say:
		_say = t
		_strip.text = t


## The base's own hints, written for the keys, in the hands' words while the headset's on (chibi_lobby.gd).
static func words(t: String) -> String:
	if not Game.vr_on:
		return t
	for r in [["PRESS R ", "PRESS Y "], ["R: ", "Y: "], ["SPACE: ", "A: "]]:
		t = t.replace(r[0], r[1])
	return t


static func key(k: String) -> String:
	return {"E": "A", "Q": "X", "R": "Y"}.get(k, k) if Game.vr_on else k


## TEST (VrFake's note=): how things stand.
func say() -> String:
	var s := get_tree().current_scene
	var o := "FRONT %s, %s, at %s" % [s.scene_file_path.get_file() if s != null else "no scene", _where(), at.round()]
	var hv := get_tree().root.gui_get_hovered_control()
	o += " on %s" % ((hv.text if hv is Button else hv.get_class()) if hv != null else "nothing")
	o += "; use_xr %s, origins current: front %s, rig %s" % [_vp.use_xr, origin.current, VrRig.me.origin.current if VrRig.me != null else "none"]
	if s != null and s.scene_file_path == LobbyLayout.ISO_SCENE:
		o += "; pilot at %s seat %d panel %s, choices %s, phase %s primed %s ready %s, prompt '%s'" % [s.her.position.snappedf(0.01), s.seat, s.panel != null,
			s._opts.map(func(x): return x[1]), s.flow.phase if s.flow != null else "-", s.flow.primed if s.flow != null else false,
			s.flow.is_ready if s.flow != null else false, s._prompt.text.replace("\n", " / ")]
	var f := get_tree().root.gui_get_focus_owner()
	o += "; focus %s, by stick %s" % [(f.text if f is Button else f.get_class()) if f != null else "none", _by_stick]
	return o + "; keyboard %s%s" % [keys.visible, " typing '%s'" % f.text if f is LineEdit else ""]
