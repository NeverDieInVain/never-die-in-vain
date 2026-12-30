extends Node
## Sword moves at a standing Destroyer-class from behind: how high and how fast each leaves the TSF (players 2026-12-29: "It will send you
## flying quite far and high", from behind, now and then). FLINGTEST lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/destroyer_fling_test.tscn -- --debug-scene=destroyer_impact

const HIGH := 45.0  # m over the ground at most (the vault's own top is 26 m, from the legs)
const FAST_UP := 30.0  # m/s upward at most once no vault is flying it

var m
var p: PilotMech
var c := {}
var cases: Array = []
var ci := -1
var t := 0.0
var st := ""
var at := Vector3.ZERO
var yaw := 0.0
var top := 0.0
var up := 0.0
var far := 0.0
var fast := 0.0
var fails := 0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	var k: Node = (get_script() as GDScript).new()
	tr.root.add_child(k)
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or Game.swarm == null or st == "done":
		return
	t += dt
	if st == "":
		if t < 3.0 or not Game.player.grounded:
			return
		m = get_tree().current_scene
		p = m.player
		at = p.pos
		yaw = p.yaw
		m.sword.draw()
		for gap in [18.0, 26.0]:
			for mv in ["cuts", "lunge", "spin", "vault", "vault_q0.1", "vault_q0.2", "vault_q0.3", "vault_q0.5", "hover_vault_q0.2", "hover_cuts", "hover_spin"]:
				cases.append([mv, gap])
		_next()
		return
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
			w.pos = at + Vector3(900 + 60 * w.slot, 200, 0)
			w.vel = Vector3.ZERO
	var mv: String = cases[ci][0]
	if st == "settle":
		p.pos = Vector3(at.x, p.pos.y, at.z)
		p.vel = Vector3(0, p.vel.y, 0)
		p.yaw = yaw
		p.yaw_target = yaw
		if t > 2.0:
			_start(mv)
		return
	Swarm.set_bv(c, 0.0)
	if mv.contains("vault_q") and t >= float(mv.get_slice("_q", 1)) and not has_meta("q"):
		set_meta("q", true)
		p.start_spin(1.0)  # (Q + E with the vault still flying)
	if mv.ends_with("cuts") and fmod(t, 0.35) < dt:
		m.sword._ground_cut()
	top = maxf(top, p.pos.y - Terrain.ground(p.pos))
	if not p.blend:
		up = maxf(up, p.vel.y)
	fast = maxf(fast, p.vel.length())
	far = maxf(far, Vector2(p.pos.x - at.x, p.pos.z - at.z).length())
	if t > 4.0:
		var ok := top <= HIGH and up <= FAST_UP
		fails += 0 if ok else 1
		print("FLINGTEST %s %-17s from %2.0f m: %3.0f m high, %3.0f m/s up, %3.0f m/s at most, %3.0f m off" % ["ok " if ok else "BAD", mv, cases[ci][1], top, up, fast, far])
		_next()


func _next() -> void:
	if not c.is_empty() and Swarm.balive(c):
		Game.swarm.hit(c, 99999.0, Vector3.ZERO)
	c = {}
	ci += 1
	if ci >= cases.size():
		st = "done"
		print("FLINGTEST %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	remove_meta("q")
	p.auto = {}
	p.parts = PilotMech.PART_MAX.duplicate()
	p.downed = false
	p.pinned = false
	p.stun_t = 0.0
	p.rise_t = 0.0
	p.jump_lost = false
	p.propellant = 100.0
	p.heat = 0.0
	p.overheated = false
	p.pivot_t = -1.0
	p._pivot_cd = 0.0
	p.servo.strain = 0.0
	m.last_resort.reset()
	p.set_hover(String(cases[ci][0]).begins_with("hover"))
	at.y = Terrain.ground(at)
	p.pos = at + Vector3(0, 6.0 if p.hover else 0.0, 0)
	p.vel = Vector3.ZERO
	st = "settle"
	t = 0.0


func _start(mv: String) -> void:
	var away := Vector3(-sin(yaw), 0, -cos(yaw))
	c = Game.swarm.story_bring("destroyer", p.pos + away * float(cases[ci][1]), away)  # (its back to you)
	Swarm.set_bv(c, 0.0)
	top = 0.0
	up = 0.0
	far = 0.0
	fast = 0.0
	st = "run"
	t = 0.0
	p.auto = {"swordbtn": true}
	if mv.contains("vault"):
		p.start_pivot(1.0)
		if not p.blend:
			print("FLINGTEST     (no vault)")
	elif mv.ends_with("spin"):
		p.start_spin(1.0)
	elif mv == "lunge":
		m.sword._lunge(0)
	if not mv.contains("vault"):
		p.auto = {}
