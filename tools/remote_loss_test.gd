extends Node
## Another pilot's TSF as drawn under packet loss (RemotePilot): one flight, fed to a copy per loss figure, each against where it
## really was at the moment it draws. godot --headless --audio-driver Dummy --path . res://tools/remote_loss_test.tscn -- --debug-scene=seawall_beach
## (the flight is scripted: a new heading every 0.8 s, taken at ACCEL)
## REMOTELOSS lines: "jump" = a frame's step off the true one (m): what's seen as rubber-banding; "off" = m off the true path.

const SECS := 30.0
const SPEED := 150.0  # m/s (540 km/h)
const ACCEL := 60.0  # m/s2: hard turns and dashes
const CASES := [[0.0, 0.0], [15.0, 1.0], [30.0, 5.0], [30.0, 12.5], [60.0, 12.5]]  # [jitter ms, loss %]
var _rows: Array = []  # {r, q, jit, loss, last, err, jumps, offs}
var _truth: Array = []  # [t, pos]
var _t := -4.0
var _send := 0.0
var _pos := Vector3.ZERO
var _vel := Vector3(0, 0, -SPEED)
var _want := Vector3(0, 0, -SPEED)
var _turn := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	process_priority = 50  # (after the copies have moved)
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var t := get_tree()
	var k: Node = (get_script() as GDScript).new()
	t.root.add_child(k)
	t.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _true_at(t: float) -> Vector3:
	var hi := _truth.size() - 1
	if hi < 1 or t <= float(_truth[0][0]) or t >= float(_truth[hi][0]):
		return Vector3.INF
	var lo := 0
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(_truth[mid][0]) <= t:
			lo = mid
		else:
			hi = mid
	return (_truth[lo][1] as Vector3).lerp(_truth[hi][1], (t - float(_truth[lo][0])) / maxf(float(_truth[hi][0]) - float(_truth[lo][0]), 0.0001))


func _physics_process(dt: float) -> void:
	if Game.player == null or not (get_tree().current_scene and get_tree().current_scene.get("world_root")):
		return
	var p: PilotMech = Game.player
	_t += dt
	if _t < 0.0:
		return
	var now := Net.clock_ms() / 1000.0
	if _rows.is_empty():
		_pos = p.pos + Vector3(0, 300, 0)
		for c in CASES:
			var r := RemotePilot.new()
			r.setup(2, Color.WHITE, {})
			r.pos = p.pos
			get_tree().current_scene.world_root.add_child(r)
			r.visible = false
			_rows.append({"r": r, "q": [], "jit": c[0], "loss": c[1], "last": Vector3.INF, "tl": Vector3.INF, "jumps": [], "offs": []})
	_turn -= dt
	if _turn <= 0.0:
		_turn = 0.8
		_want = Vector3(0, 0, -SPEED * _rng.randf_range(0.4, 1.3)).rotated(Vector3.UP, atan2(-_vel.x, -_vel.z) + _rng.randf_range(-1.2, 1.2))
	_vel = _vel.move_toward(_want, ACCEL * dt)
	_pos += _vel * dt
	_truth.append([now, _pos])
	_send -= dt
	if _send <= 0.0:
		_send = 1.0 / 30.0
		var d := p.pack_state(now)
		for k in 3:
			d[1 + k] = _pos[k]
			d[4 + k] = _vel[k]
		d[12] = 1.0
		d[13] = 300.0
		d[15] = 0.0
		for w in _rows:
			if _rng.randf() * 100.0 >= float(w["loss"]):
				(w["q"] as Array).append([Time.get_ticks_usec() + int((50.0 + _rng.randf() * float(w["jit"])) * 1000.0), d])


func _process(_dt: float) -> void:
	for w in _rows:
		var r: RemotePilot = w["r"]
		var at := _true_at(r._clock)
		if at != Vector3.INF and _t > 3.0:
			if w["last"] != Vector3.INF:
				(w["jumps"] as Array).append(((r.pos - w["last"]) - (at - w["tl"])).length())
			(w["offs"] as Array).append(r.pos.distance_to(at))
		w["last"] = r.pos if at != Vector3.INF else Vector3.INF
		w["tl"] = at
		var left: Array = []
		for e in w["q"]:
			if Time.get_ticks_usec() >= int(e[0]):
				r.receive(e[1])
			else:
				left.append(e)
		w["q"] = left
	if _t < SECS:
		return
	for w in _rows:
		var j: Array = w["jumps"]
		var o: Array = w["offs"]
		if j.is_empty():
			print("REMOTELOSS no frames")
			continue
		j.sort()
		o.sort()
		var big := 0
		for x in j:
			big += 1 if float(x) > 1.0 else 0
		print("REMOTELOSS loss %4.1f%% jitter %2.0f ms: %d frames, jump p99 %.2f max %.2f m, over 1 m %d; off p99 %.2f max %.2f m; delay %.0f ms" % [w["loss"], w["jit"], j.size(), j[int(j.size() * 0.99)], j[-1], big, o[int(o.size() * 0.99)], o[-1], w["r"].delay * 1000.0])
	get_tree().quit()
