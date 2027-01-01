extends Node
## The quick turn as the TSF OS has it (PilotMech._turn_programmed): Q + D / A + E as real key actions, on the legs, in jump mode and in NOE.
## TURNTEST lines, PASS / FAIL last. Headless:
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tools/quick_turn_test.tscn -- --debug-scene=destroyer_impact

const MODES := ["legs", "hover", "noe"]
## [what's set (0 held), Q + D (1) or A + E (-1), s the keys are held, degrees wanted, give]
const CASES := [[180, 1, 0.1, 180.0, 2.0], [75, 1, 0.1, 75.0, 2.0], [75, -1, 0.5, 75.0, 2.0], [15, 1, 0.1, 15.0, 2.0], [0, 1, 0.5, 86.0, 12.0], [0, -1, 1.5, 266.0, 14.0]]

var p: PilotMech
var os
var cases: Array = []
var ci := -1
var t := 0.0
var st := ""
var prop := 0.0
var turned := 0.0
var last := 0.0
var fails := 0
var alt := 0.0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _keys(on: bool) -> void:
	for a: String in (["roll_left", "right"] if int(cases[ci][1][1]) > 0 else ["left", "roll_right"]):
		if on:
			Input.action_press(a)
		else:
			Input.action_release(a)


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or st == "done":
		return
	t += dt
	if st == "":
		if t < 3.0 or not Game.player.grounded:
			return
		p = Game.player
		os = load("res://scripts/tsf_os.gd")
		alt = p.pos.y
		for md: String in MODES:
			for c: Array in CASES:
				cases.append([md, c])
		_next()
		return
	if st == "sink" or st == "lift":
		_space(dt)
		return
	var c: Array = cases[ci][1]
	turned += wrapf(p.yaw - last, -PI, PI)
	last = p.yaw
	if st == "settle":
		p.vel = Vector3.ZERO
		if t > 0.6:
			p.input_enabled = true
			os.sys["turn"] = c[0]
			prop = p.propellant
			turned = 0.0
			st = "run"
			t = 0.0
			_keys(true)
		return
	if t >= float(c[2]) and t - dt < float(c[2]):
		_keys(false)
	if t > float(c[2]) + 0.8:
		var got := rad_to_deg(turned) * float(c[1])
		var ok := absf(got - float(c[3])) <= float(c[4]) and p.pivot_t < 0.0
		fails += 0 if ok else 1
		print("TURNTEST %s %-5s %-4s %s keys %.1f s: %6.1f deg (want %.0f), propellant %.2f, over %s" % ["ok " if ok else "BAD", cases[ci][0], "held" if c[0] == 0 else str(c[0]), "Q+D" if c[1] > 0 else "A+E",
			c[2], got, c[3], prop - p.propellant, p.pivot_t < 0.0])
		_next()


## Terrain follow bringing the TSF down, then Space held: it must stop sinking within a second and climb.
func _space(_dt: float) -> void:
	if st == "sink" and (p.vel.y < -6.0 or t > 4.0):
		last = p.vel.y
		st = "lift"
		t = 0.0
		Input.action_press("jump")
	elif st == "lift" and (p.vel.y > 1.0 or t > 3.0):
		Input.action_release("jump")
		var ok := last < -6.0 and t < 1.0
		fails += 0 if ok else 1
		print("TURNTEST %s noe  sinking at %.1f m/s, Space: climbing after %.2f s" % ["ok " if ok else "BAD", last, t])
		_next()


func _next() -> void:
	ci += 1
	if ci == cases.size():  # last: NOE, sinking to a lower height, then Space
		os.sys["turn"] = 180
		p.input_enabled = true
		p.pos.y = alt + 120.0
		p.vel = Vector3.ZERO
		p.set_noe(true)
		p.noe_agl = 20.0
		st = "sink"
		t = 0.0
		return
	if ci > cases.size():
		st = "done"
		print("TURNTEST %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	p.input_enabled = false
	p.propellant = 100.0
	p.heat = 0.0
	p.overheated = false
	p.pos.y = alt + (0.0 if cases[ci][0] == "legs" else 60.0)
	p.vel = Vector3.ZERO
	p.set_noe(cases[ci][0] == "noe")
	if cases[ci][0] != "noe":
		p.set_hover(cases[ci][0] == "hover")
	st = "settle"
	t = 0.0
