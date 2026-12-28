extends RefCounted
## THE SIDEARM IN THE POD, checked (scripts/pod_pistol.gd). With --debug-scene=pod_pistol (its own BETA at 6 s and on):
##   --pod-pistol-test=all    not offered when safe, the hatch shots, every guard and cancel, the setting off, then the death itself
##   --pod-pistol-test=plain  nothing touched: they get in. PODPISTOL END is printed for both, to compare
##   --pod-pistol-test=shots  (windowed) --pod-pistol-shots=<folder>: drawn, aimed, firing, the second step's prompt line
## PODPISTOL <check> PASS | FAIL lines.

var pp
var mode := ""
var i := 0
var t := 0.0
var _v := {}
var _dir := ""
var _dead := false


func setup(o, what: String) -> void:
	pp = o
	mode = what
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pod-pistol-shots="):
			_dir = a.get_slice("=", 1)
	pp.p.died.connect(_died)
	if mode != "plain":
		Game.pod_own_hand = true
	pp.get_tree().create_timer(3.5).timeout.connect(_safe_look)


func say(what: String, ok: bool, more := "") -> void:
	LogBatch.out("PODPISTOL %s %s %s" % [what, "PASS" if ok else "FAIL", more])


func key(a: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = down
	Input.parse_input_event(e)


func tap(a: String) -> void:
	key(a, true)
	key(a, false)


func _safe_look() -> void:
	if pp.lr._land_t < 0.0:
		pp.get_tree().create_timer(0.25).timeout.connect(_safe_look)
		return
	if int(pp.lr.pod_clingers) == 0 and pp.lr.pod_hull >= pp.lr.POD_HULL:
		pp.toggle()
		say("safe pod: asleep, no pistol", not pp.is_processing() and not pp.drawn and not pp.offered() and pp.lines() == ["", ""])


func next() -> void:
	i += 1
	t = 0.0


func step(dt: float) -> void:
	if mode == "plain" or _dead:
		return
	var lr = pp.lr
	t += dt
	pp.p.input_enabled = true  # (off in a test run: main.gd)
	if lr._land_t < 0.0 or lr._death_t >= 0.0:
		return
	if mode == "shots":
		_shots(lr)
		return
	if i < 15:
		lr.pod_hull = 70.0  # (they don't get in while the guards are gone through)
	match i:
		0:
			if pp._at > 0:
				_v["kills"] = int(pp.p.get("kills")) if pp.p.get("kills") != null else 0
				tap("holster")
				next()
		1:
			if t > 1.2:
				say("H draws", pp.drawn and pp._draw >= 1.0, "%s free %s (input %s, typing %s) usable %s, chase %s outside %s cinema %s" % [str(pp.lines()), pp._free(), pp.p.input_enabled, TypingGuard.active(), pp.usable(), pp.m.chase, pp.m._outside, pp.m.cinema])
				tap("fire_l")
				key("fire_r", true)
				next()
		2:
			if t > 0.5:
				say("LMB alone fires nothing", int(lr.sidearm.rounds) == 9)
				tap("fire_l")
				next()
		3:
			if t > 0.4:
				_v["n"] = int(lr.pod_clingers)
				tap("fire_l")
				next()
		4:
			if t > 0.4:
				say("two rounds at the hatch", int(lr.sidearm.rounds) == 7 and int(lr.pod_clingers) == int(_v["n"]) and pp.p.alive, "clingers %d, %s" % [lr.pod_clingers, str(pp.lines())])
				key("descend", true)
				next()
		5:
			if t > 2.6:
				say("aiming blocks the second step", pp._turn == 0.0)
				key("fire_r", false)
				key("descend", false)
				next()
		6:
			if t > 0.4:
				say("offered", pp.offered() and pp.lines()[1] != "", str(pp.lines()))
				key("descend", true)
				next()
		7:
			if t > 1.6:
				say("fire before the pause", not pp.live(), "turn %.2f" % pp._turn)
				key("fire_l", true)  # (and kept down through the pause)
				next()
		8:
			if t > 1.6:
				say("a held trigger does nothing", pp.p.alive and not pp.live())
				key("descend", false)
				key("fire_l", false)
				next()
		9:
			if t > 0.6:
				tap("fire_l")
				say("letting go cancels", pp._turn == 0.0 and pp.p.alive)
				key("descend", true)
				next()
		10:
			if t > 2.6:
				say("live after hold, pause and a released trigger", pp.live(), str(pp.lines()))
				pp.p.carried_by = Game.wing[0] if not Game.wing.is_empty() else pp.p
				next()
				pp.get_tree().create_timer(0.3).timeout.connect(_rescued)
		11:
			if t > 0.2 and pp.is_processing() and pp.p.carried_by == null:
				tap("holster")
				next()
		12:
			if t > 2.0:
				say("C still down from before doesn't count", pp.drawn and pp._turn == 0.0)
				Game.pod_own_hand = false
				key("descend", false)
				next()
		13:
			if t > 0.2 and t < 0.3:
				key("descend", true)
			if t > 2.8:
				say("setting off: no step, no prompt", pp._turn == 0.0 and not pp.offered() and pp.lines()[1] == "" and pp.drawn)
				key("descend", false)
				Game.pod_own_hand = true
				pp.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
				next()
		14:
			if t > 0.2 and t < 0.3:
				key("descend", true)
			if t > 2.8:
				say("live again", pp.live())
				next()
		15:
			tap("fire_l")
			next()


func _rescued() -> void:
	tap("fire_l")
	say("carried off: stops, put away", not pp.is_processing() and not pp.drawn and pp._turn == 0.0 and pp.p.alive)
	pp.p.carried_by = null


func _died(cause: String) -> void:
	_dead = true
	key("descend", false)
	var cd = CockpitDeath.inst
	LogBatch.out("PODPISTOL at the death: cause %s, CockpitDeath '%s', blacked %s, pod scenes %d" % [cause, cd.kind, CockpitDeath.blacked(), int(BreachScene.pod_log["scenes"])])
	if mode == "all":
		say("black before the sound, no scene", cd.kind == "quiet" and cd._stage < 0 and cd._black_rect.color == Color.BLACK and int(BreachScene.pod_log["scenes"]) == 0 and cause == "POD BREACHED")
	pp.get_tree().create_timer(4.0).timeout.connect(_after)


func _after() -> void:
	var fr = FlightRecorder.inst
	var c = fr.clip_for(int(pp.p.slot))
	LogBatch.out("PODPISTOL END %s: cause %s, clip %s, sound muted %s, stats %s" % [mode, pp.p.cause,
		"none" if c == null else ("unavailable, %d frames" % c.n if c.unavailable != "" else "%d frames" % c.n), AudioServer.is_bus_mute(0), _stats()])
	if mode == "all":
		say("no footage", c == null or (c.unavailable != "" and c.n == 0))


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_dir)
	pp.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, n])
	LogBatch.out("PODPISTOL SHOT %s" % n)


func _shots(lr) -> void:
	lr.pod_hull = 70.0
	match i:
		0:
			if pp._at > 0:
				tap("holster")
				next()
		1:
			if t > 1.6:
				_snap("drawn")
				key("fire_r", true)
				next()
		2:
			if t > 1.2:
				_snap("aimed_at_hatch")
				next()
		3:
			if t > 0.4:
				tap("fire_l")
				next()
		4:
			if t > 0.02:
				_snap("firing")
				next()
		5:
			if t > 0.5:
				key("fire_r", false)
				next()
				LogBatch.out("PODPISTOL SHOTS DONE")


## What the debrief and the record would count.
func _stats() -> String:
	var p = pp.p
	var out := []
	for k in ["kills", "xp", "score", "cause", "phase", "alive"]:
		if p.get(k) != null:
			out.append("%s %s" % [k, str(p.get(k))])
	return ", ".join(out)
