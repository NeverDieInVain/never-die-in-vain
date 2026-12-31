extends Node
## (tools/auto_assist_test.gd starts it: it names the game's autoloads.)
var bad := 0


func _ready() -> void:
	_run.call_deferred()


func _say(ok: bool, what: String) -> void:
	bad += 0 if ok else 1
	print("AUTOASSIST %s %s" % ["ok  " if ok else "BAD ", what])


func _key(m, act: String) -> void:
	var e := InputEventAction.new()
	e.action = act
	e.pressed = true
	m.player._unhandled_input(e)
	for i in 5:
		await get_tree().physics_frame


func _run() -> void:
	Game.mission_id = "open_kitayama"
	get_tree().change_scene_to_file("res://main.tscn")
	await get_tree().scene_changed
	var m = get_tree().current_scene
	while m.mission_t < 3.0:
		await get_tree().physics_frame
	var p: PilotMech = m.player
	p.invuln = true
	for on in [true, false]:
		Game.auto_assist = on
		p.set_noe(false)
		p.pos.y = Terrain.height(p.pos.x, p.pos.z) + 120.0
		p.vel = Vector3.ZERO
		p.grounded = false
		p.assist = true
		await _key(m, "stance")
		_say(p.noe and p.assist == on, "option %s: into NOE, terrain follow %s" % [on, p.assist])
		await _key(m, "assist")
		_say(p.assist != on, "option %s: X in NOE turns it %s" % [on, p.assist])
		var y := p.pos.y
		await _key(m, "stance")
		_say(not p.noe and p.hover and p.hover_assist == on, "option %s: out into jump mode, assist %s" % [on, p.hover_assist])
		for i in 180:
			await get_tree().physics_frame
		_say(p.hover and absf(p.pos.y - y) < 60.0, "option %s: 3 s later still up, %.0f m from where it was" % [on, p.pos.y - y])
		await _key(m, "assist")
		_say(p.hover_assist != on, "option %s: X in jump mode turns it %s" % [on, p.hover_assist])
	print("AUTOASSIST %s, %d bad" % ["PASS" if bad == 0 else "FAIL", bad])
	get_tree().quit(1 if bad else 0)
