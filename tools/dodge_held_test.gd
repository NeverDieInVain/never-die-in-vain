extends Node
## THE HARD DASH ONLY WHILE ITS BUTTON IS DOWN (PilotMech._held; a player's report 2026-12-30, NDIV-9W: W / A / S / D alone dash).
## godot --headless --audio-driver Dummy --path . res://tools/dodge_held_test.tscn -- --debug-scene=hard_dash_range
## Made-up input events on the legs: the "dodge" action stuck with nothing down, then Left Alt, mouse 4, a controller and VR
## really holding it. DODGEHELD lines, DODGEHELD DONE last.

var p: PilotMech
var fails := 0


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()
	else:
		_run()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _ok(yes: bool, what: String) -> void:
	if not yes:
		fails += 1
	print("DODGEHELD %s  %s" % ["PASS" if yes else "FAIL", what])


func _key(k: Key, down: bool, side := KEY_LOCATION_UNSPECIFIED) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.location = side
	e.pressed = down
	Input.parse_input_event(e)


func _mouse4(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_XBUTTON1
	e.pressed = down
	Input.parse_input_event(e)


func _wait(s: float) -> void:
	for i in int(s * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


## A way pressed: a key, or KEY_NONE for the controller's left stick up (a key would take over from it: PadInput lets go).
func _way(k: Key, down: bool) -> void:
	if k == KEY_NONE:
		PadInput.feed(PadInput.AXIS + JOY_AXIS_LEFT_Y, -1.0 if down else 0.0)
	else:
		_key(k, down)


## Dashes started by a press of `k` (held 0.4 s), then everything at rest again.
func _dashes(k: Key) -> int:
	var n := p.hd_count
	_way(k, true)
	await _wait(0.4)
	_way(k, false)
	n = p.hd_count - n
	for i in 40:
		await _wait(0.25)
		if p.hd_phase == HardDash.PHASE_NONE and p.grounded:
			break
	p.heat = 0.0
	p.overheated = false
	return n


func _run() -> void:
	while Game.player == null or Swarm._cur == null or Game.player.phase != "mech":
		await get_tree().physics_frame
	await _wait(2.0)
	p = Game.player
	p.input_enabled = true  # (off in a test run: main.gd)
	_ok(p.auto.is_empty() and p.grounded, "on the legs, no autopilot: %s" % p.auto)
	_ok(await _dashes(KEY_W) == 0, "W alone: no dash")

	# As it was before the guard: a pad event bound to the action makes keys_down take the action's word for it.
	var any := InputEventJoypadButton.new()
	any.button_index = JOY_BUTTON_MISC1
	InputMap.action_add_event("dodge", any)
	Input.action_press("dodge")
	await _wait(0.1)
	_ok(await _dashes(KEY_W) == 1, "(unguarded, stuck: W alone dashes, the report)")
	Input.action_release("dodge")
	InputMap.action_erase_event("dodge", any)

	for k: Key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		Input.action_press("dodge")
		var stuck := Input.is_action_pressed("dodge")
		var n := await _dashes(k)
		_ok(stuck and n == 0 and not Input.is_action_pressed("dodge"), "stuck, nothing down: %s, %d dashes, the action let go" % [OS.get_keycode_string(k), n])

	_key(KEY_ALT, true, KEY_LOCATION_LEFT)
	await _wait(0.1)
	_ok(PilotMech.keys_down("dodge") and await _dashes(KEY_W) == 1, "Left Alt held: W dashes")
	_ok(await _dashes(KEY_D) == 1, "Left Alt still held: D dashes")
	_key(KEY_ALT, false, KEY_LOCATION_LEFT)
	await _wait(0.1)
	_ok(await _dashes(KEY_W) == 0, "Left Alt let go: W doesn't")

	_key(KEY_ALT, true, KEY_LOCATION_RIGHT)
	await _wait(0.1)
	_ok(await _dashes(KEY_W) == 0, "Right Alt (AltGr): no dash")
	_key(KEY_ALT, false, KEY_LOCATION_RIGHT)

	# Alt's release told as the other side's: the key is up, Godot keeps the action
	_key(KEY_ALT, true, KEY_LOCATION_LEFT)
	await _wait(0.1)
	_key(KEY_ALT, false, KEY_LOCATION_RIGHT)
	Input.flush_buffered_events()
	print("DODGEHELD       (Alt let go as the right one: action still pressed %s)" % Input.is_action_pressed("dodge"))
	_ok(await _dashes(KEY_W) == 0, "Left Alt down, let go as Right Alt: W doesn't dash")

	_mouse4(true)
	await _wait(0.1)
	_ok(await _dashes(KEY_W) == 1, "mouse 4 held: W dashes")
	_mouse4(false)
	await _wait(0.1)
	_ok(await _dashes(KEY_W) == 0, "mouse 4 let go: W doesn't")

	# rebound with the old key held (in memory only: KeyBinds.save isn't called)
	var was := KeyBinds.codes("dodge")
	_key(KEY_ALT, true, KEY_LOCATION_LEFT)
	await _wait(0.1)
	KeyBinds._write("dodge", [KEY_H])
	print("DODGEHELD       (rebound while held: action still pressed %s)" % Input.is_action_pressed("dodge"))
	_key(KEY_ALT, false, KEY_LOCATION_LEFT)
	Input.flush_buffered_events()
	print("DODGEHELD       (.. and the old key let go: %s)" % Input.is_action_pressed("dodge"))
	_ok(await _dashes(KEY_W) == 0, "rebound while held: W doesn't dash")
	KeyBinds._write("dodge", was)

	# the controller: the left stick's click, as PadInput's own test feeds it
	PadInput.me._test = "dodge_held"
	PadInput.me.on = true
	await _dashes(KEY_NONE)  # (its first use lets everything go once: PadInput._process)
	PadInput.feed(PadInput.code_of("dodge"), 1.0)
	await _wait(0.1)
	print("DODGEHELD       (controller: flying %s, holds %s, a key down %s, action %s)" % [PadInput.me.flying(), PadInput.holds("dodge"), PilotMech.keys_down("dodge"), Input.is_action_pressed("dodge")])
	_ok(PadInput.holds("dodge") and not PilotMech.keys_down("dodge") and await _dashes(KEY_NONE) == 1, "the controller's button held: its stick dashes")
	PadInput.feed(PadInput.code_of("dodge"), 0.0)
	await _wait(0.1)
	_ok(await _dashes(KEY_NONE) == 0, "the controller's button let go: it doesn't")

	# VR: the rig's own press (the rig not in the tree: only what it holds is asked)
	var rig := VrRig.new()
	var rig_was := VrRig.me
	rig._act(&"dodge", true)
	VrRig.me = rig
	_ok(p._held("dodge", "dodge"), "held by the VR controllers: believed")
	VrRig.me = rig_was
	_ok(not p._held("dodge", "dodge"), "the same press with no VR rig: not")
	rig.free()

	p.auto = {"dodge": true}
	_ok(p._held("dodge", "dodge"), "an autopilot's: believed")
	p.auto = {}
	print("DODGEHELD DONE  %s, %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails else 0)
